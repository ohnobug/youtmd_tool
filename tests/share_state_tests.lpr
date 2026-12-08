program ShareStateTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Windows,WinSock,fpjson,NativeShare,V16Storage,AppConfig;
var Base,Folder,OtherFolder,OriginalURL,OriginalDisk,PrimaryPath,PrimaryDisk,ExpectedShare,BackupDisk:string;S:TNativeShare;C,Before:TShareConfig;
  W:TWSAData;Busy:TSocket;A:TSockAddrIn;N,Count:Integer;O:TJSONObject;Files:TSearchRec;Addresses:TStringList;
type TShareArgs=array[0..1023]of PWideChar;PShareArgs=^TShareArgs;
function NativeArgs(Command:PWideChar;out ArgCount:Integer):PShareArgs;stdcall;external 'shell32.dll' name 'CommandLineToArgvW';
function WideArg(Index:Integer):string;
var Args:PShareArgs;Total:Integer;
begin
  Result:='';Args:=NativeArgs(GetCommandLineW,Total);
  if Args=nil then Exit;
  try if(Index>=0)and(Index<Total)and(Index<=High(TShareArgs))then Result:=UTF8Encode(WideString(Args^[Index]));finally LocalFree(HLOCAL(Args));end;
end;
procedure Check(OK:Boolean;const Name:string);
begin Inc(Count);if not OK then raise Exception.Create('FAIL '+Name);WriteLn('PASS ',Name);end;
function ReadText(const Path:string):string;
var L:TStringList;
begin L:=TStringList.Create;try L.LoadFromFile(Path);Result:=L.Text;finally L.Free;end;end;
function Disk:string;
begin Result:=ReadText(StatePath('share'));end;
procedure WriteText(const P,Text:string);
var L:TStringList;
begin L:=TStringList.Create;try L.Text:=Text;L.SaveToFile(P);finally L.Free;end;end;
function FreePort:Integer;
var Sock:TSocket;Addr:TSockAddrIn;Len:Integer;
begin Sock:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);try FillChar(Addr,SizeOf(Addr),0);Addr.sin_family:=AF_INET;Addr.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);if bind(Sock,Addr,SizeOf(Addr))<>0 then raise Exception.Create('bind');Len:=SizeOf(Addr);getsockname(Sock,Addr,Len);Result:=ntohs(Addr.sin_port);finally closesocket(Sock);end;end;
procedure InvalidStart(const Candidate:TShareConfig;const Name:string);
var Failed:Boolean;
begin
  Failed:=False;try S.Start(Candidate);except on Exception do Failed:=True;end;
  Check(Failed and S.Running and(S.URL=OriginalURL)and(S.Config.Root=Before.Root)and(S.Config.Port=Before.Port)and(Disk=OriginalDisk),Name);
end;
procedure InvalidAccessURL(const Value:string);
var Failed:Boolean;OldURL,OldDisk:string;OldConfig:TShareConfig;WasRunning,WasUpload:Boolean;
begin
  OldURL:=S.URL;OldDisk:=Disk;OldConfig:=S.Config;WasRunning:=S.Running;WasUpload:=S.UploadAllowed;
  Failed:=False;try S.SetAccessURL(Value);except on Exception do Failed:=True;end;
  Check(Failed and(S.URL=OldURL)and(S.Config.Address=OldConfig.Address)and(S.Config.Port=OldConfig.Port)and(Disk=OldDisk)and(S.Running=WasRunning)and(S.UploadAllowed=WasUpload),'invalid access URL preserves listener, preview, permission and JSON');
end;
procedure AddressPreferenceRegressions;
var Injected,Actual:TStringList;BeforeOrder,Expected,OldDisk:string;Probe:TNativeShare;State:TJSONObject;I:Integer;
  procedure Supply(const Values:string);
  begin Injected.DelimitedText:=Values;end;
  procedure SavedAddress(const Address:string);
  begin
    State:=TJSONObject.Create(['address',Address,'enabled',False,'chatEnabled',False]);try SaveState('share',State);finally State.Free;end;
    OldDisk:=Disk;Probe:=TNativeShare.Create;
    try
      Check(not Probe.Running and(Probe.Config.Address=Address)and(Disk=OldDisk),'explicitly saved address is preserved without writes or listening '+Address);
      Probe.Save;State:=LoadState('share');try Check(State.Get('address','')=Address,'saving retains the exact explicit address '+Address);finally State.Free;end;
    finally Probe.Free;end;
  end;
begin
  Injected:=TStringList.Create;Actual:=TStringList.Create;
  try
    Injected.Delimiter:='|';Injected.StrictDelimiter:=True;Injected.QuoteChar:=#0;
    Supply('127.0.0.1|10.90.1.2|192.168.10.90|172.20.9.3|0.0.0.0|192.168.1.2|172.16.3.4|10.1.2.3|169.254.2.7|203.0.113.4|192.168.001.002|192.168.999.1|not-an-ip|::1|224.0.0.1|255.255.255.255|0.1.2.3|1.2.3.4.5');
    BeforeOrder:=Injected.DelimitedText;
    Check(PreferredShareAddress(Injected)='192.168.10.90','injected private C address wins without lexicographic reordering');
    Check(Injected.DelimitedText=BeforeOrder,'selecting a preferred address never mutates the injected enumeration');
    OrderShareAddresses(Injected);
    Expected:='192.168.10.90|192.168.1.2|172.20.9.3|172.16.3.4|10.90.1.2|10.1.2.3|169.254.2.7|203.0.113.4|0.0.0.0|127.0.0.1';
    Check(Injected.DelimitedText=Expected,'C B A private groups retain OS order, other unicast precedes wildcard and loopback, invalid and duplicate fields disappear');
    OrderShareAddresses(Injected);Check(Injected.DelimitedText=Expected,'normalizing and ordering addresses is idempotent');
    Supply('172.15.1.1|172.31.7.8|172.32.1.1|172.16.9.1|10.99.2.1|192.168.33.1');OrderShareAddresses(Injected);
    Check(Injected.DelimitedText='192.168.33.1|172.31.7.8|172.16.9.1|10.99.2.1|172.15.1.1|172.32.1.1|0.0.0.0|127.0.0.1','only 172.16 through 172.31 use private B priority; neighboring ranges remain available');
    Supply('10.90.1.2|172.31.4.7|0.0.0.0|127.0.0.1');Check(PreferredShareAddress(Injected)='172.31.4.7','B is preferred when no private C interface exists');
    Supply('127.0.0.1|0.0.0.0|10.90.1.2');Check(PreferredShareAddress(Injected)='10.90.1.2','A is preferred when C and B are unavailable');
    Supply('169.254.2.7|203.0.113.4');Check(PreferredShareAddress(Injected)='169.254.2.7','other usable unicast options stay in OS order before wildcard fallback');
    Supply('127.0.0.2|127.0.0.1|0.0.0.0');OrderShareAddresses(Injected);
    Check(Injected.DelimitedText='0.0.0.0|127.0.0.2|127.0.0.1','wildcard precedes all loopback choices without changing their enumeration order');
    Injected.Clear;OrderShareAddresses(Injected);Check(Injected.DelimitedText='0.0.0.0|127.0.0.1','no usable interfaces still provides wildcard and loopback fallbacks');
    Check(PreferredShareAddress(Injected)='0.0.0.0','a machine with no concrete interface defaults to all interfaces before loopback');
    ShareAddresses(Actual);Check((Actual.Count>=2)and(Actual.IndexOf('0.0.0.0')>=0)and(Actual.IndexOf('127.0.0.1')>=0),'actual enumeration retains both fallback choices');
    for I:=0 to Actual.Count-1 do Check(Actual.IndexOf(Actual[I])=I,'actual enumeration has no duplicate option '+IntToStr(I));
    Expected:=Actual[0];if Expected='0.0.0.0'then Expected:='127.0.0.1';
    Check(ShareAccessURL('0.0.0.0',8080)=ShareAccessURL(Expected,8080),'wildcard advertisement selects the same highest-priority usable local address');
    State:=TJSONObject.Create;try SaveState('share',State);finally State.Free;end;OldDisk:=Disk;
    Probe:=TNativeShare.Create;
    try
      Check(not Probe.Running and(Probe.Config.Address=Actual[0]),'a missing saved address adopts the highest-priority available interface without listening');
      Check(Disk=OldDisk,'reading a new default address does not rewrite the configuration');
      Probe.Save;State:=LoadState('share');try Check(State.Get('address','')=Actual[0],'an explicit save persists the selected new default');finally State.Free;end;
    finally Probe.Free;end;
    SavedAddress('0.0.0.0');SavedAddress('127.0.0.1');SavedAddress('10.254.250.199');
  finally Actual.Free;Injected.Free;end;
end;
procedure Serve;
var Line:string;State:TJSONObject;
begin
  Folder:=ExpandFileName(WideArg(2));ForceDirectories(Folder);Base:=Folder+'\state';ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  S:=TNativeShare.Create;
  try
    C.Root:=Folder;C.Address:='127.0.0.1';C.Port:=FreePort;C.Upload:=True;C.Enabled:=True;S.Start(C);WriteLn(S.URL);Flush(Output);
    repeat ReadLn(Line);
      if Line='upload-off'then begin S.SetUploadAllowed(False);C:=S.Config;WriteLn(S.URL);Flush(Output);end
      else if Line='upload-on'then begin S.SetUploadAllowed(True);C:=S.Config;WriteLn(S.URL);Flush(Output);end
      else if Line='configure-upload-off'then begin C:=S.Config;C.Upload:=False;S.Configure(C);WriteLn(S.URL);Flush(Output);end
      else if Line='chat-off'then begin S.SetChatEnabled(False);C:=S.Config;WriteLn(S.URL);Flush(Output);end
      else if Line='chat-on'then begin S.SetChatEnabled(True);C:=S.Config;WriteLn(S.URL);Flush(Output);end
      else if Line='desktop-on'then begin S.SetDesktopLink(S.URL+'synthetic-viewer/',True);WriteLn(S.URL);Flush(Output);end
      else if Line='desktop-off'then begin S.SetDesktopLink('',False);WriteLn(S.URL);Flush(Output);end
      else if Copy(Line,1,13)='desktop-link='then begin S.SetDesktopLink(Copy(Line,14,MaxInt),True);WriteLn(S.URL);Flush(Output);end
      else if Copy(Line,1,11)='access-url='then begin
        try S.SetAccessURL(Copy(Line,12,MaxInt));C:=S.Config;WriteLn(S.URL);
        except on E:Exception do WriteLn('REJECTED ',StringReplace(StringReplace(E.Message,#13,' ',[rfReplaceAll]),#10,' ',[rfReplaceAll]));end;Flush(Output);
      end
      else if Line='state'then begin
        State:=TJSONObject.Create(['url',S.URL,
          'running',S.Running,'upload',S.UploadAllowed,'chatEnabled',S.ChatEnabled,'address',S.Config.Address,'port',S.Config.Port]);
        try WriteLn(State.AsJSON);Flush(Output);finally State.Free;end;
      end
      else if Line='recreate'then begin FreeAndNil(S);S:=TNativeShare.Create;C:=S.Config;WriteLn(S.URL);Flush(Output);end
      else if Line='restart'then begin S.Stop;S.Start(C);WriteLn(S.URL);Flush(Output);end
      else if Line='stop'then begin S.Stop;WriteLn(S.URL);Flush(Output);end
      else if Line='start'then begin S.Start(C);WriteLn(S.URL);Flush(Output);end;
      if Line='root-link'then begin
        C:=S.Config;C.Root:=Folder+'\junction';
        try S.Start(C);WriteLn('UNEXPECTED root-link accepted');except on E:Exception do WriteLn('REJECTED ',E.Message);end;
        C:=S.Config;Flush(Output);
      end;
    until(Line='quit')or EOF(Input);
  finally S.Free;end;
end;
begin
  try
    SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);
    WSAStartup($202,W);
    try
      if ParamStr(1)='serve'then begin Serve;Halt(0);end;
      Base:=ExpandFileName('lib\tests\share-state-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
      Folder:=Base+'\files';OtherFolder:=Base+'\other';ForceDirectories(Folder);ForceDirectories(OtherFolder);
      AddressPreferenceRegressions;
      if ParamStr(1)='addresses'then begin WriteLn('PASS ',Count,' address ordering, defaults and persistence checks');Halt(0);end;
      // Legacy address-mode keys must not restore a hidden URL prefix.
      O:=TJSONObject.Create(['fixedAddress',True,'fixedToken','Old-Shared-Token']);try SaveState('share',O);finally O.Free;end;
      S:=TNativeShare.Create;
      try
        Addresses:=TStringList.Create;try ShareAddresses(Addresses);Check(S.Config.Address=Addresses[0],'fresh sharing configuration uses the preferred available local interface');finally Addresses.Free;end;
        Check(not S.Running and(S.URL=ShareAccessURL(S.Config.Address,8080))and(Copy(S.URL,Length(S.URL),1)='/'),'stopped service previews a direct root URL and ignores legacy mode/token keys');
        Check(S.ChatEnabled,'legacy or fresh configurations default to enabled chat');
        Addresses:=TStringList.Create;
        try ShareAddresses(Addresses);Check((Addresses.Count>0)and(Addresses.IndexOf('0.0.0.0')<Addresses.IndexOf('127.0.0.1')),'all interfaces precedes the loopback listening-address choice');finally Addresses.Free;end;
        N:=FreePort;S.SetAccessURL('http://localhost:'+IntToStr(N)+'/');
        Check(not S.Running and(S.Config.Address='127.0.0.1')and(S.Config.Port=N)and(S.URL=ShareAccessURL('127.0.0.1',N)),'a stopped service atomically saves localhost URL without starting a listener');
        OriginalDisk:=Disk;S.SetAccessURL(S.URL);Check(Disk=OriginalDisk,'unchanged URL performs no persistence');
        C:=S.Config;C.Root:=Folder;C.Upload:=True;C.Enabled:=True;S.Start(C);
        Check(S.URL=Format('http://127.0.0.1:%d/',[C.Port]),'the listener exposes the directory directly at root');
        O:=LoadState('share');try Check((O.Find('fixedAddress')=nil)and(O.Find('fixedToken')=nil),'saving direct sharing removes obsolete mode and token keys');finally O.Free;end;
        OriginalURL:=S.URL;S.SetChatEnabled(False);OriginalDisk:=Disk;
        Check(not S.ChatEnabled and S.Running and S.UploadAllowed and(S.URL=OriginalURL),'disabling chat preserves the listener, URL and ordinary upload permission');
        S.SetChatEnabled(False);Check(Disk=OriginalDisk,'unchanged chat permission is an idempotent no-op');
        ForceDirectories(StatePath('share')+'.tmp');
        try
          N:=0;try S.SetChatEnabled(True);except on Exception do N:=1;end;
          Check((N=1)and not S.ChatEnabled and(S.URL=OriginalURL)and(Disk=OriginalDisk),'failed chat persistence leaves the active flag and exact JSON unchanged');
        finally RemoveDir(StatePath('share')+'.tmp');end;
        S.Save;S.SetUploadAllowed(False);S.SetUploadAllowed(True);
        O:=LoadState('share');try Check(not O.Get('chatEnabled',True),'ordinary save and upload toggles retain the independent disabled chat flag');finally O.Free;end;
        S.Free;S:=nil;S:=TNativeShare.Create;C:=S.Config;
        Check(S.Running and not S.ChatEnabled and(S.URL=OriginalURL),'chat permission restores from JSON without changing the direct address');
        S.SetChatEnabled(True);Check(S.ChatEnabled and S.UploadAllowed and(S.URL=OriginalURL),'reenabling chat does not change ordinary file policy or access URL');
        S.Stop;OriginalURL:=S.URL;Check(not S.Running and(S.URL=OriginalURL),'Stop preserves a nonempty editable root preview');
        N:=FreePort;S.SetAccessURL(Format('http://127.0.0.1:%d/',[N]));C:=S.Config;
        Check(not S.Running and(C.Port=N),'editing a stopped URL persists the next listening endpoint');
        S.Start(C);Check(S.URL=ShareAccessURL(C.Address,C.Port),'Start uses the exact configured root address');
        OriginalURL:=S.URL;OriginalDisk:=Disk;
        S.SetAccessURL(S.URL);Check(S.Running and(S.URL=OriginalURL)and(Disk=OriginalDisk),'identical active URL preserves listener and disk');
        InvalidAccessURL('');InvalidAccessURL('/');InvalidAccessURL('https://127.0.0.1:8080/');InvalidAccessURL('http://127.0.0.1:80/');
        InvalidAccessURL('http://user@127.0.0.1:8080/');InvalidAccessURL('http://127.0.0.1:8080/path/nested');InvalidAccessURL('http://127.0.0.1:8080/?x=1');
        InvalidAccessURL('http://127.0.0.1:8080/#fragment');InvalidAccessURL('http://example.com:8080/');InvalidAccessURL('http://203.0.113.99:8080/');
        InvalidAccessURL('http://127.0.0.1:65536/');InvalidAccessURL('http://127.0.0.1:-1/');InvalidAccessURL('http://127.0.0.1:8080\path');
        InvalidAccessURL('http://127.0.0.1:8080/%2f');InvalidAccessURL('http://127.0.0.1:8080//');InvalidAccessURL('http://127.0.0.1:8080'+#0+'/');
        ForceDirectories(StatePath('share')+'.tmp');
        try
          N:=0;try S.SetAccessURL(Format('http://127.0.0.1:%d/',[FreePort]));except on Exception do N:=1;end;
          Check((N=1)and(S.URL=OriginalURL)and S.Running and(Disk=OriginalDisk),'failed URL persistence preserves the active listener, root address and exact JSON');
        finally RemoveDir(StatePath('share')+'.tmp');end;
        N:=FreePort;S.SetAccessURL(Format('http://127.0.0.1:%d/',[N]));C:=S.Config;OriginalURL:=S.URL;
        Check(S.Running and(C.Port=N)and(S.URL=ShareAccessURL('127.0.0.1',N)),'valid active URL switches to a committed listener');
        S.Free;S:=nil;S:=TNativeShare.Create;C:=S.Config;
        Check(S.Running and(S.URL=OriginalURL),'direct access address survives service reconstruction');
        S.Stop;S.Start(C);Check(S.URL=OriginalURL,'service restart keeps the configured root URL');
        OriginalURL:=S.URL;S.SetUploadAllowed(False);
        Check(S.Running and not S.UploadAllowed and not S.Config.Upload and(S.URL=OriginalURL),'live permission revocation preserves listener and exact URL');
        O:=LoadState('share');try Check(not O.Get('upload',True)and O.Get('enabled',False),'live permission change persists without disabling the service');finally O.Free;end;
        S.SetUploadAllowed(True);Check(S.Running and S.UploadAllowed and(S.URL=OriginalURL),'live re-enable preserves the same viewing address');
        OriginalDisk:=Disk;S.SetUploadAllowed(True);Check(Disk=OriginalDisk,'unchanged live permission is an idempotent no-op');
        ForceDirectories(StatePath('share')+'.tmp');
        try
          N:=0;try S.SetUploadAllowed(False);except on Exception do N:=1;end;
          Check((N=1)and S.UploadAllowed and(S.URL=OriginalURL)and(Disk=OriginalDisk),'failed permission persistence leaves active policy and URL intact');
        finally RemoveDir(StatePath('share')+'.tmp');end;
        C:=S.Config;C.Upload:=False;S.Configure(C);Check(S.Running and not S.UploadAllowed and(S.URL=OriginalURL),'settings Configure changes only live permission at the same endpoint');
        C.Upload:=True;S.Configure(C);Check(S.UploadAllowed and(S.URL=OriginalURL),'saving unchanged endpoint keeps its direct address');
        Before:=S.Config;OriginalURL:=S.URL;OriginalDisk:=Disk;
        Check(S.Running and S.Config.Enabled,'start commits running configuration');
        C:=Before;C.Port:=80;InvalidStart(C,'invalid port preserves active URL and disk');
        C:=Before;C.Root:=Base+'\missing-handpicked';InvalidStart(C,'a missing handpicked folder is never created or shared as the current directory');
        C:=Before;C.Root:=Base+'\missing';InvalidStart(C,'missing folder preserves active listener');
        C:=Before;C.Address:='not-an-ip';InvalidStart(C,'invalid IPv4 preserves active listener');
        Busy:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
        try
          FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);Check(bind(Busy,A,SizeOf(A))=0,'prepare occupied port');listen(Busy,1);N:=SizeOf(A);getsockname(Busy,A,N);
          C:=Before;C.Port:=ntohs(A.sin_port);InvalidStart(C,'bind failure preserves old listener and disk');
        finally closesocket(Busy);end;
        ForceDirectories(StatePath('share')+'.tmp');
        try
          C:=Before;C.Root:=OtherFolder;InvalidStart(C,'save failure preserves same-endpoint listener');
          C.Port:=FreePort;InvalidStart(C,'save failure releases candidate port and preserves old listener');
          Busy:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
          try FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);A.sin_port:=htons(C.Port);Check(bind(Busy,A,SizeOf(A))=0,'failed save leaves no candidate listener');finally closesocket(Busy);end;
        finally RemoveDir(StatePath('share')+'.tmp');end;
        C:=Before;C.Root:=OtherFolder;C.Upload:=False;S.Start(C);
        Check(S.Running and(S.Config.Root=OtherFolder)and not S.Config.Upload and(S.URL=OriginalURL),'same-endpoint commit reuses socket and keeps the direct address');
        O:=LoadState('share');try Check((ReadPortablePath(O.Get('root',''))=OtherFolder)and not O.Get('upload',True)and O.Get('enabled',False),'same-endpoint commit persists exact state');finally O.Free;end;
        Before:=S.Config;OriginalURL:=S.URL;OriginalDisk:=Disk;
        ForceDirectories(StatePath('share')+'.tmp');
        try C:=Before;C.Address:='0.0.0.0';InvalidStart(C,'overlapping interface save failure restores original listener and address');finally RemoveDir(StatePath('share')+'.tmp');end;
        C:=Before;C.Address:='0.0.0.0';S.Start(C);Check(S.Running and(S.Config.Address='0.0.0.0'),'same-port switch to wildcard succeeds');
        Check((Pos('http://0.0.0.0:',S.URL)=0)and(Pos('http://',S.URL)=1),'wildcard listener advertises a usable host address');
        OriginalDisk:=Disk;S.SetAccessURL(S.URL);Check((S.Config.Address='0.0.0.0')and(Disk=OriginalDisk),'editing the advertised wildcard URL retains all-NIC binding without persistence');
        C.Address:='127.0.0.1';S.Start(C);Check(S.Running and(S.Config.Address='127.0.0.1'),'same-port switch back to selected interface succeeds');
        S.Stop;Check(not S.Running,'stop terminates listener');
        C.Port:=FreePort;S.Start(C);Check(S.Running,'restart creates a fresh listener');
      finally S.Free;end;
      PrimaryPath:=StatePath('share');
      Check((StatePath('audit')=PrimaryPath)and(ExtractFileName(PrimaryPath)='config.json'),'all state sections use the single config.json file');
      O:=LoadState('share');try ExpectedShare:=O.AsJSON;finally O.Free;end;
      O:=TJSONObject.Create(['value',42]);try SaveState('guard',O);finally O.Free;end;
      O:=TJSONObject.Create(['version',1]);try SaveState('audit',O);O.Integers['version']:=2;SaveState('audit',O);finally O.Free;end;
      BackupDisk:=ReadText(PrimaryPath+'.bak');
      WriteText(PrimaryPath,'{');O:=LoadState('audit');try Check(O.Get('version',0)=1,'corrupt unified JSON recovers the audit section from its last valid backup');finally O.Free;end;
      O:=LoadState('share');try Check(O.AsJSON=ExpectedShare,'corrupt root recovery preserves the independent shared-folder configuration');finally O.Free;end;
      O:=LoadState('guard');try Check(O.Get('value',0)=42,'corrupt root recovery preserves unrelated configuration sections');finally O.Free;end;
      N:=FindFirst(PrimaryPath+'.corrupt-*',faAnyFile,Files);Check(N=0,'corrupt unified JSON evidence is preserved');if N=0 then SysUtils.FindClose(Files);
      O:=TJSONObject.Create(['version',3]);try SaveState('audit',O);finally O.Free;end;
      Check(ReadText(PrimaryPath+'.bak')=BackupDisk,'repair never replaces the last valid backup with the corrupt root');
      O:=LoadState('audit');try Check(O.Get('version',0)=3,'a repaired root accepts the updated audit section');finally O.Free;end;
      O:=LoadState('share');try Check(O.AsJSON=ExpectedShare,'repair updates one section without discarding the share configuration');finally O.Free;end;
      Check(not FileExists(ExtractFilePath(PrimaryPath)+'audit.json')and not FileExists(ExtractFilePath(PrimaryPath)+'guard.json'),'section saves do not create additional JSON configuration files');
      PrimaryDisk:=ReadText(PrimaryPath);
      SetEnvironmentVariable('LOCALAPPDATA',PChar(Base+'\no-backup'));
      Check(StatePath('new-bad')<>PrimaryPath,'missing-backup case uses an independent configuration root');
      ForceDirectories(ExtractFileDir(StatePath('new-bad')));WriteText(StatePath('new-bad'),'{');
      O:=LoadState('new-bad');try Check(O.Count=0,'corrupt JSON without backup returns safe defaults');finally O.Free;end;
      Check(ReadText(PrimaryPath)=PrimaryDisk,'missing-backup recovery does not overwrite another profile');
      WriteLn('PASS ',Count,' share state checks');
    finally WSACleanup;end;
  except on E:Exception do begin WriteLn(E.Message);Halt(1);end;end;
end.
