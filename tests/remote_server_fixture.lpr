program RemoteServerFixture;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Types,Windows,Winsock,fpjson,SRSBridge,RemoteControl;
type TFixtureSink=class(TRemoteInputSink)
 public procedure Send(const Input:TRemoteInput);override;end;
procedure TFixtureSink.Send(const Input:TRemoteInput);
var O:TJSONObject;S:RawByteString;Written:DWORD;
begin O:=TJSONObject.Create;try O.Add('kind',Ord(Input.Kind));O.Add('x',Input.X);O.Add('y',Input.Y);O.Add('value',Input.Value);O.Add('down',Input.Down);O.Add('text',UTF8Encode(Input.Text));O.Add('firstCodepoint',0);if Length(Input.Text)>0 then O.Integers['firstCodepoint']:=Ord(Input.Text[1]);S:=O.AsJSON;SetCodePage(S,CP_UTF8,False);S:='EVENT '+S+#10;WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),S[1],Length(S),Written,nil);finally O.Free;end;end;
var Server:TSRSBridge;WSA:TWSAData;Command:string;
begin
 try
  DefaultSystemCodePage:=CP_UTF8;SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  SetTextCodePage(Output,CP_UTF8);
  if WSAStartup($0202,WSA)<>0 then raise Exception.Create('WSAStartup');
  Server:=TSRSBridge.Create(0,10,'0123456789abcdef0123456789abcdef','test-publisher','test-api',0,ExpandFileName('web'),TFixtureSink.Create,'0123456789abcdef0123456789abcdef');
  try
   Server.Remote.Configure(Types.Rect(-1000,300,0,900),True);Server.Remote.SetRunning(True);
   WriteLn('READY http://127.0.0.1:',Server.Port,'/0123456789abcdef0123456789abcdef/');Flush(Output);
   repeat ReadLn(Command);if Command='disable'then Server.Remote.SetAllowed(False)else if Command='enable'then Server.Remote.SetAllowed(True)else if Command='stop'then Server.Remote.SetRunning(False);until Command='quit';
  finally Server.Free;WSACleanup;end;
 except on E:Exception do begin WriteLn('ERROR ',E.Message);Halt(1);end;end;
end.
