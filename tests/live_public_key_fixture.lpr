program LivePublicKeyFixture;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Windows,WinSock,SRSBridge;
var S:TSRSBridge;W:TWSAData;Command:string;
begin
 try
  if WSAStartup($0202,W)<>0 then raise Exception.Create('WSAStartup');
  S:=TSRSBridge.Create(StrToInt(ParamStr(1)),2,'0123456789abcdef0123456789abcdef','fixture-publisher','fixture-api',0,ExpandFileName('web'),nil,ParamStr(2));
  try WriteLn('READY ',S.Port);Flush(Output);ReadLn(Command);finally S.Free;end;
  WSACleanup;
 except on E:Exception do begin WriteLn('ERROR ',E.Message);ExitCode:=1;end;end;
end.
