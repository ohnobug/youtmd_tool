unit RemoteWebSocket;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,Windows,Winsock,RemoteControl;
procedure ServeRemoteWebSocket(Socket:TSocket;Headers:TStrings;Control:TDesktopRemoteControl;Stopping:PBoolean);
implementation
uses SysUtils,fpjson,jsonparser,sha1,base64;
function Header(Headers:TStrings;const Key:string):string;
var I,P:Integer;
begin Result:='';for I:=1 to Headers.Count-1 do begin P:=Pos(':',Headers[I]);if(P>0)and SameText(Copy(Headers[I],1,P-1),Key)then Exit(Trim(Copy(Headers[I],P+1,MaxInt)));end;end;
procedure ServeRemoteWebSocket(Socket:TSocket;Headers:TStrings;Control:TDesktopRemoteControl;Stopping:PBoolean);
var Key,Decoded,AcceptKey,Raw,ID,Payload,MessageType,FileReply,PendingPing:string;Digest:TSHA1Digest;G:TGUID;
 Opcode,State:Integer;LastSeen,NextStatus,NextPing:QWord;D:TJSONData;Heartbeat:TJSONObject;
 function Send(const Bytes:RawByteString):Boolean;
 var At,Count:Integer;Ready:TFDSet;Timeout:TTimeVal;Deadline:QWord;
 begin
  Result:=False;At:=1;Deadline:=GetTickCount64+2000;
  while(At<=Length(Bytes))and not Stopping^and(GetTickCount64<Deadline)do begin
   FD_ZERO(Ready);FD_SET(Socket,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;
   Count:=select(0,nil,@Ready,nil,@Timeout);if Count<0 then Exit;if Count=0 then Continue;
   Count:=WinSock.send(Socket,Bytes[At],Length(Bytes)-At+1,0);if Count<=0 then Exit;Inc(At,Count);
  end;Result:=At>Length(Bytes);
 end;
 function Frame(const Text:string;Code:Byte=1):Boolean;
 var Packet:RawByteString;Start:Integer;
 begin
  if Length(Text)<126 then Start:=2 else Start:=4;SetLength(Packet,Start+Length(Text));Packet[1]:=Chr($80 or Code);
  if Start=2 then Packet[2]:=Chr(Length(Text))else begin Packet[2]:=#126;Packet[3]:=Chr(Length(Text)shr 8);Packet[4]:=Chr(Length(Text)and 255);end;
  if Length(Text)>0 then Move(Text[1],Packet[Start+1],Length(Text));Result:=Send(Packet);
 end;
 procedure Reject;
 begin Send('HTTP/1.1 403 Forbidden'#13#10'Connection: close'#13#10'Content-Length: 0'#13#10#13#10);end;
 function ReadFrame(out Text:string;out Code:Integer):Integer;
 var Ready:TFDSet;Timeout:TTimeVal;B:array[0..4095]of Byte;K,L,Start,Count:Integer;Mask:array[0..3]of Byte;
 begin
  Result:=0;Text:='';Code:=0;FD_ZERO(Ready);FD_SET(Socket,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;
  Count:=select(0,@Ready,nil,nil,@Timeout);if Count<0 then Exit(-1);
  if Count>0 then begin Count:=recv(Socket,B,SizeOf(B),0);if Count<=0 then Exit(-1);SetString(Text,PAnsiChar(@B[0]),Count);Raw:=Raw+Text;end;
  Text:='';if Length(Raw)>32768 then Exit(-1);if Length(Raw)<2 then Exit;
  if(Ord(Raw[1])and $F0<>$80)or(Ord(Raw[2])and $80=0)then Exit(-1);
  Code:=Ord(Raw[1])and 15;L:=Ord(Raw[2])and 127;Start:=3;
  if L=127 then Exit(-1);if L=126 then begin if Length(Raw)<4 then Exit;L:=Ord(Raw[3])*256+Ord(Raw[4]);Start:=5;end;
  if(L>8192)or((Code>=8)and(L>125))then Exit(-1);
  if Length(Raw)<Start+3+L then Exit;
  for K:=0 to 3 do Mask[K]:=Ord(Raw[Start+K]);Inc(Start,4);SetLength(Text,L);
  for K:=1 to L do Text[K]:=Chr(Ord(Raw[Start+K-1])xor Mask[(K-1)mod 4]);Delete(Raw,1,Start+L-1);Result:=1;
 end;
begin
 if(Control=nil)or(Stopping=nil)then Exit;
 Key:=Header(Headers,'Sec-WebSocket-Key');
 if not SameText(Header(Headers,'Upgrade'),'websocket')or(Pos('upgrade',LowerCase(Header(Headers,'Connection')))=0)or
   (Header(Headers,'Sec-WebSocket-Version')<>'13')or
   (Header(Headers,'Origin')<>'http://'+Header(Headers,'Host'))then begin Reject;Exit;end;
 try Decoded:=DecodeStringBase64(Key);except Reject;Exit;end;
 if(Length(Decoded)<>16)or(EncodeStringBase64(Decoded)<>Key)then begin Reject;Exit;end;
 Digest:=SHA1String(Key+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11');SetString(Decoded,PAnsiChar(@Digest[0]),SizeOf(Digest));AcceptKey:=EncodeStringBase64(Decoded);
 if not Send('HTTP/1.1 101 Switching Protocols'#13#10'Upgrade: websocket'#13#10'Connection: Upgrade'#13#10'Sec-WebSocket-Accept: '+AcceptKey+#13#10#13#10)then Exit;
 CreateGUID(G);ID:=GUIDToString(G);Raw:='';PendingPing:='';LastSeen:=GetTickCount64;NextStatus:=0;NextPing:=LastSeen+2000;
 Heartbeat:=TJSONObject.Create(['type','heartbeat']);
 try
  while not Stopping^and(GetTickCount64-LastSeen<8000)do begin
   if GetTickCount64>=NextPing then begin
    // Browser networking answers Ping independently of throttled JS timers.
    // Retain one outstanding challenge until its matching Pong arrives.
    if PendingPing=''then begin if CreateGUID(G)<>0 then Break;PendingPing:=GUIDToString(G);end;
    if not Frame(PendingPing,9)then Break;NextPing:=GetTickCount64+2000;
   end;
   FileReply:=Control.FileTick(ID);if(FileReply<>'')and not Frame(FileReply)then Break;
   if GetTickCount64>=NextStatus then begin if not Frame(Control.Status(ID))then Break;NextStatus:=GetTickCount64+1000;end;
   State:=ReadFrame(Payload,Opcode);if State<0 then Break;if State=0 then Continue;
   if Opcode=10 then begin
    // Unsolicited/replayed/mismatched Pongs neither keep the socket alive nor
    // extend its input lease. Accept renews only an allowed current owner;
    // it never claims a released, revoked or another client's lease.
    if(PendingPing<>'')and(Payload=PendingPing)then begin
     PendingPing:='';LastSeen:=GetTickCount64;Control.Accept(ID,Heartbeat);
    end;
    Continue;
   end;
   LastSeen:=GetTickCount64;
   if Opcode=8 then begin Frame('',8);Break;end;
   if Opcode=9 then begin if not Frame(Payload,10)then Break;Continue;end;
   if Opcode<>1 then Break;
   D:=nil;
   try
    try
     D:=GetJSON(Payload);if D.JSONType<>jtObject then Break;MessageType:=TJSONObject(D).Get('type','');
     if MessageType='claim'then Control.Claim(ID)
     else if MessageType='release'then Control.Release(ID)
     else if Copy(MessageType,1,5)='file_'then begin FileReply:=Control.FileMessage(ID,TJSONObject(D));if not Frame(FileReply)then Break;end
     else Control.Accept(ID,TJSONObject(D));
     if(MessageType='claim')or(MessageType='release')or(MessageType='reset')then begin if not Frame(Control.Status(ID))then Break;end;
    except
     Control.Release(ID);Frame('{"type":"error","message":"Input could not be applied"}');Break;
    end;
   finally D.Free;end;
  end;
 finally Heartbeat.Free;Control.Release(ID);end;
end;
end.
