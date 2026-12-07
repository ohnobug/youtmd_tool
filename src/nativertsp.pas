unit NativeRTSP;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Windows,WinSock;
type
  TNALUnits=array of RawByteString;
  TNativeRTSP=class
  private
    FSocket:TSocket;FPort,FSequence,FCSeq,FNonceCount:Integer;FSSRC,FPackets,FOctets:DWORD;
    FURL,FUser,FPassword,FSession,FRealm,FNonce,FQop:string;
    FNextKeepAlive,FNextReport:QWord;
    procedure Send(const Data:RawByteString);
    function ReceiveByte:AnsiChar;
    function Request(const Method,Target,Extra,Body:string):string;
    function Authorization(const Method,Target:string):string;
    procedure Packet(const Payload:RawByteString;Timestamp:DWORD;Marker:Boolean);
    procedure SenderReport(Timestamp:DWORD);
  public
    constructor Create(Port:Integer;const Path,User,Password:string);
    destructor Destroy;override;
    procedure Connect(const SPS,PPS:RawByteString);
    procedure SendAccessUnit(const Data:RawByteString;Time100NS:Int64);
    procedure Interrupt;
  end;
function SplitNALs(const Data:RawByteString):TNALUnits;
implementation
uses Base64,MD5,Math;
function SplitNALs(const Data:RawByteString):TNALUnits;
var I,Start,N,L:Integer;
  function Prefix(P:Integer):Integer;
  begin Result:=0;if(P+2<=Length(Data))and(Data[P]=#0)and(Data[P+1]=#0)then begin if Data[P+2]=#1 then Result:=3 else if(P+3<=Length(Data))and(Data[P+2]=#0)and(Data[P+3]=#1)then Result:=4;end;end;
  procedure Add(A,B:Integer);
  var Q:Integer;
  begin while(B>=A)and(Data[B]=#0)do Dec(B);if B<A then Exit;Q:=Length(Result);SetLength(Result,Q+1);Result[Q]:=Copy(Data,A,B-A+1);end;
begin
  Result:=nil;Start:=0;I:=1;
  while I<=Length(Data)do begin N:=Prefix(I);if N>0 then begin if Start>0 then Add(Start,I-1);Start:=I+N;Inc(I,N);end else Inc(I);end;
  if Start>0 then begin Add(Start,Length(Data));Exit;end;
  // Accept length-prefixed H.264 too, if an encoder exposes AVC samples.
  I:=1;while I+3<=Length(Data)do begin L:=(Ord(Data[I])shl 24)or(Ord(Data[I+1])shl 16)or(Ord(Data[I+2])shl 8)or Ord(Data[I+3]);Inc(I,4);if(L<1)or(I+L-1>Length(Data))then raise Exception.Create(Tr('无效的 H.264 NAL 长度'));N:=Length(Result);SetLength(Result,N+1);Result[N]:=Copy(Data,I,L);Inc(I,L);end;
end;
function Digest(const S:string):string;begin Result:=MD5Print(MD5String(S));end;
function QuotedParam(const S,Name:string):string;
var P,N:Integer;T:string;
begin
  Result:='';P:=Pos(LowerCase(Name)+'=',LowerCase(S));if P=0 then Exit;T:=Copy(S,P+Length(Name)+1,MaxInt);if Copy(T,1,1)='"'then begin Delete(T,1,1);N:=Pos('"',T);end else begin N:=Pos(',',T);if N=0 then N:=Length(T)+1;end;Result:=Copy(T,1,N-1);
end;
constructor TNativeRTSP.Create(Port:Integer;const Path,User,Password:string);
begin inherited Create;FSocket:=INVALID_SOCKET;FPort:=Port;FUser:=User;FPassword:=Password;FURL:=Format('rtsp://127.0.0.1:%d/%s',[Port,Path]);FSSRC:=GetTickCount xor DWORD(GetCurrentThreadId);FSequence:=1;end;
destructor TNativeRTSP.Destroy;
begin if FSocket<>INVALID_SOCKET then begin shutdown(FSocket,2);closesocket(FSocket);end;inherited;end;
procedure TNativeRTSP.Interrupt;begin if FSocket<>INVALID_SOCKET then shutdown(FSocket,2);end;
procedure TNativeRTSP.Send(const Data:RawByteString);
var N,P:Integer;
begin P:=1;while P<=Length(Data)do begin N:=WinSock.send(FSocket,Data[P],Length(Data)-P+1,0);if N<=0 then raise Exception.Create(Tr('本机直播发布连接已断开'));Inc(P,N);end;end;
function TNativeRTSP.ReceiveByte:AnsiChar;
begin if recv(FSocket,Result,1,0)<>1 then raise Exception.Create(Tr('本机直播服务没有响应'));end;
function TNativeRTSP.Authorization(const Method,Target:string):string;
var HA1,HA2,Response,NC,CNonce:string;
begin
  if FNonce=''then Exit('Authorization: Basic '+EncodeStringBase64(FUser+':'+FPassword)+#13#10);
  HA1:=Digest(FUser+':'+FRealm+':'+FPassword);HA2:=Digest(Method+':'+Target);Result:='';
  if FQop<>''then begin Inc(FNonceCount);NC:=LowerCase(IntToHex(FNonceCount,8));CNonce:=Digest(IntToStr(GetTickCount64));Response:=Digest(HA1+':'+FNonce+':'+NC+':'+CNonce+':auth:'+HA2);Result:=', qop=auth, nc='+NC+', cnonce="'+CNonce+'"';end else Response:=Digest(HA1+':'+FNonce+':'+HA2);
  Result:='Authorization: Digest username="'+FUser+'", realm="'+FRealm+'", nonce="'+FNonce+'", uri="'+Target+'", response="'+Response+'"'+Result+#13#10;
end;
function TNativeRTSP.Request(const Method,Target,Extra,Body:string):string;
var Attempt,P,Code,N,I:Integer;C:AnsiChar;Header,Line,Session,Challenge:string;Lines:TStringList;
begin
  for Attempt:=0 to 1 do begin
    Inc(FCSeq);Header:=Method+' '+Target+' RTSP/1.0'#13#10+'CSeq: '+IntToStr(FCSeq)+#13#10+'User-Agent: OffWorkCountdown/NativeMF'#13#10+Authorization(Method,Target);
    if FSession<>''then Header:=Header+'Session: '+FSession+#13#10;
    Header:=Header+Extra;if Body<>''then Header:=Header+'Content-Length: '+IntToStr(Length(Body))+#13#10;Send(Header+#13#10+Body);
    Header:='';
    repeat
      C:=ReceiveByte;
      if(Header='')and(C='$')then begin ReceiveByte;N:=Ord(ReceiveByte)shl 8;Inc(N,Ord(ReceiveByte));for I:=1 to N do ReceiveByte;Continue;end;
      Header:=Header+C;if Length(Header)>32768 then raise Exception.Create(Tr('直播服务响应过大'));
    until Copy(Header,Length(Header)-3,4)=#13#10#13#10;
    P:=Pos(' ',Header);Code:=StrToIntDef(Copy(Header,P+1,3),0);Lines:=TStringList.Create;
    try
      Lines.NameValueSeparator:=':';Lines.Text:=StringReplace(Header,#13,'',[rfReplaceAll]);
      Session:=Trim(Lines.Values['Session']);P:=Pos(';',Session);if P>0 then Session:=Copy(Session,1,P-1);if Session<>''then FSession:=Session;
      N:=StrToIntDef(Trim(Lines.Values['Content-Length']),0);if(N<0)or(N>1024*1024)then raise Exception.Create(Tr('直播服务响应长度无效'));for I:=1 to N do ReceiveByte;
      if Code=401 then begin Challenge:=Trim(Lines.Values['WWW-Authenticate']);if Pos('Digest',Challenge)=1 then begin FRealm:=QuotedParam(Challenge,'realm');FNonce:=QuotedParam(Challenge,'nonce');FQop:=QuotedParam(Challenge,'qop');Continue;end;end;
    finally Lines.Free;end;
    if Code<>200 then raise Exception.CreateFmt(Tr('本机直播服务拒绝 %s（%d）'),[Method,Code]);Exit(Header);
  end;
  raise Exception.Create(Tr('本机直播发布身份验证失败'));
end;
procedure TNativeRTSP.Connect(const SPS,PPS:RawByteString);
var A:TSockAddrIn;Timeout,One:Integer;SDP,Profile:string;
begin
  if(Length(SPS)<4)or(PPS='')then raise Exception.Create(Tr('Windows 编码器没有提供 H.264 参数'));
  FSocket:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);if FSocket=INVALID_SOCKET then raise Exception.Create(Tr('无法创建本机发布连接'));
  Timeout:=3000;setsockopt(FSocket,SOL_SOCKET,SO_RCVTIMEO,@Timeout,SizeOf(Timeout));setsockopt(FSocket,SOL_SOCKET,SO_SNDTIMEO,@Timeout,SizeOf(Timeout));One:=1;setsockopt(FSocket,IPPROTO_TCP,TCP_NODELAY,@One,SizeOf(One));
  FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_port:=htons(FPort);A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);
  if WinSock.connect(FSocket,A,SizeOf(A))<>0 then raise Exception.Create(Tr('无法连接本机直播服务'));
  Profile:=LowerCase(IntToHex(Ord(SPS[2]),2)+IntToHex(Ord(SPS[3]),2)+IntToHex(Ord(SPS[4]),2));
  SDP:='v=0'#13#10+'o=- 0 0 IN IP4 127.0.0.1'#13#10+'s=OffWorkCountdown Desktop'#13#10+'c=IN IP4 127.0.0.1'#13#10+'t=0 0'#13#10+'a=control:*'#13#10+'m=video 0 RTP/AVP 96'#13#10+'a=rtpmap:96 H264/90000'#13#10+'a=fmtp:96 packetization-mode=1;profile-level-id='+Profile+';sprop-parameter-sets='+EncodeStringBase64(SPS)+','+EncodeStringBase64(PPS)+#13#10+'a=control:trackID=0'#13#10;
  Request('ANNOUNCE',FURL,'Content-Type: application/sdp'#13#10,SDP);
  Request('SETUP',FURL+'/trackID=0','Transport: RTP/AVP/TCP;unicast;interleaved=0-1;mode=record'#13#10,'');Request('RECORD',FURL,'Range: npt=0.000-'#13#10,'');
  FNextKeepAlive:=GetTickCount64+15000;FNextReport:=0;
end;
procedure Write16(var S:RawByteString;P:Integer;Value:Word);
begin S[P]:=AnsiChar(Value shr 8);S[P+1]:=AnsiChar(Value and 255);end;
procedure Write32(var S:RawByteString;P:Integer;Value:DWORD);
begin S[P]:=AnsiChar(Value shr 24);S[P+1]:=AnsiChar((Value shr 16)and 255);S[P+2]:=AnsiChar((Value shr 8)and 255);S[P+3]:=AnsiChar(Value and 255);end;
procedure TNativeRTSP.Packet(const Payload:RawByteString;Timestamp:DWORD;Marker:Boolean);
var S:RawByteString;
begin
  SetLength(S,16);S[1]:='$';S[2]:=#0;Write16(S,3,12+Length(Payload));S[5]:=#$80;S[6]:=AnsiChar(96+Ord(Marker)*128);Write16(S,7,FSequence);Write32(S,9,Timestamp);Write32(S,13,FSSRC);FSequence:=(FSequence+1)and $ffff;Send(S+Payload);Inc(FPackets);Inc(FOctets,Length(Payload));
end;
procedure TNativeRTSP.SenderReport(Timestamp:DWORD);
var S:RawByteString;FT:TFileTime;Ticks,Seconds,Fraction:QWord;
begin
  GetSystemTimeAsFileTime(FT);Ticks:=(QWord(FT.dwHighDateTime)shl 32)or FT.dwLowDateTime;Ticks:=Ticks-94354848000000000;Seconds:=Ticks div 10000000;Fraction:=((Ticks mod 10000000)shl 32)div 10000000;
  SetLength(S,32);S[1]:='$';S[2]:=#1;Write16(S,3,28);S[5]:=#$80;S[6]:=AnsiChar(200);Write16(S,7,6);Write32(S,9,FSSRC);Write32(S,13,Seconds);Write32(S,17,Fraction);Write32(S,21,Timestamp);Write32(S,25,FPackets);Write32(S,29,FOctets);Send(S);
end;
procedure TNativeRTSP.SendAccessUnit(const Data:RawByteString;Time100NS:Int64);
const MaxPayload=1200;
var Units:TNALUnits;I,P,N,Header:Integer;Nal,Part:RawByteString;Timestamp:DWORD;
begin
  Timestamp:=DWORD((Time100NS*9)div 1000);Units:=SplitNALs(Data);
  for I:=0 to High(Units)do begin Nal:=Units[I];if Nal=''then Continue;
    if Length(Nal)<=MaxPayload then Packet(Nal,Timestamp,I=High(Units))else begin
      Header:=Ord(Nal[1]);P:=2;
      while P<=Length(Nal)do begin N:=Min(MaxPayload-2,Length(Nal)-P+1);SetLength(Part,2);Part[1]:=AnsiChar((Header and $e0)or 28);Part[2]:=AnsiChar((Header and 31)+Ord(P=2)*128+Ord(P+N>Length(Nal))*64);Part:=Part+Copy(Nal,P,N);Packet(Part,Timestamp,(I=High(Units))and(P+N>Length(Nal)));Inc(P,N);end;
    end;
  end;
  if GetTickCount64>=FNextReport then begin SenderReport(Timestamp);FNextReport:=GetTickCount64+1000;end;
  if GetTickCount64>=FNextKeepAlive then begin Request('OPTIONS',FURL,'','');FNextKeepAlive:=GetTickCount64+15000;end;
end;
end.
