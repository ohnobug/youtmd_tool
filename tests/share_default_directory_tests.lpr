program ShareDefaultDirectoryTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses SysUtils,Classes,Windows,Winsock,fpjson,NativeShare,ToolsConfig,V16Storage,ConfigStore;
var S:TNativeShare;C:TShareConfig;Root,Data,Chosen,OldProfile:string;O:TJSONObject;Checks:Integer;WS:TWSAData;ExePath:UnicodeString;N:DWORD;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
procedure WriteText(const Path,Value:string);
var F:TFileStream;
begin F:=TFileStream.Create(Path,fmCreate);try if Value<>''then F.WriteBuffer(Value[1],Length(Value));finally F.Free;end;end;
function FreePort:Integer;
var Socket:TSocket;A:TSockAddrIn;N:Integer;
begin Socket:=Winsock.socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);try FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);if bind(Socket,A,SizeOf(A))<>0 then raise Exception.Create('bind');N:=SizeOf(A);getsockname(Socket,A,N);Result:=ntohs(A.sin_port);finally closesocket(Socket);end;end;
begin
 S:=nil;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 try
  DefaultSystemCodePage:=CP_UTF8;SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  SetLength(ExePath,32768);N:=GetModuleFileNameW(0,PWideChar(ExePath),Length(ExePath));SetLength(ExePath,N);
  Root:=ExcludeTrailingPathDelimiter(ExtractFilePath(UTF8Encode(ExePath)));
  Check(Pos(IncludeTrailingPathDelimiter(ExpandFileName('lib\share-default-fixture')),Root)=1,'fixture executable belongs to its isolated portable root');
  ForceDirectories(Root+'\assets');WriteText(Root+'\assets\clocks.json','{}');WriteText(Root+'\portable.ini','');
  SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Root+'\profile')));
  Data:=Root+'\share_data';Chosen:=Root+'\手选目录';
  Check(ToolsRoot=Root,'software root is the isolated executable directory');Check(PortableConfigMode,'portable fixture uses its own data/config.json');
  Check(not DirectoryExists(Data),'a fresh fixture has no default share_data directory');
  S:=TNativeShare.Create;
  Check((S.Config.Root=Data)and not S.Running,'new sharing configuration displays the software share_data directory without listening');
  Check(not DirectoryExists(Data)and not FileExists(UnifiedConfigFileName),'reading new settings creates neither a share directory nor a configuration file');
  C:=S.Config;C.Root:='';S.Configure(C);
  Check((S.Config.Root=Data)and not DirectoryExists(Data),'saving an empty folder selects the default without creating it');
  O:=LoadState('share');try Check(O.Get('root','')='share_data','portable JSON stores the default directory as a relative path');finally O.Free;end;
  ForceDirectories(Chosen);C:=S.Config;C.Root:=Chosen;S.Configure(C);FreeAndNil(S);S:=TNativeShare.Create;
  Check(S.Config.Root=Chosen,'an explicitly chosen persisted folder survives construction unchanged');
  Check(not DirectoryExists(Data),'loading a handpicked folder never creates the default directory');
  O:=LoadState('share');try O.Strings['root']:='';SaveState('share',O);finally O.Free;end;FreeAndNil(S);S:=TNativeShare.Create;
  Check((S.Config.Root=Data)and not DirectoryExists(Data),'legacy empty saved roots resolve to share_data without eager filesystem writes');
  if WSAStartup($202,WS)<>0 then raise Exception.Create('WSAStartup');
  try
   C:=S.Config;C.Root:='';C.Address:='127.0.0.1';C.Port:=FreePort;C.Enabled:=False;S.Start(C);
   Check(S.Running and DirectoryExists(Data)and(S.Config.Root=Data),'an explicit start creates only the missing default leaf and serves it on an own loopback port');
   O:=LoadState('share');try Check(O.Get('root','')='share_data','starting preserves the portable relative directory in JSON');finally O.Free;end;
   S.Stop;Check(not S.Running,'the own fixture listener stops cleanly');
  finally WSACleanup;end;
  WriteLn('PASS ',Checks,' default share-directory/portable/lazy-start checks; only self-owned fixture paths and loopback listener');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 S.Free;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));
end.
