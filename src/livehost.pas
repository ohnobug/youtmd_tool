unit LiveHost;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses AppLanguage, Windows;
function Live_Start(Config:PWideChar):LongInt; stdcall;
procedure Live_Stop; stdcall;
function Live_Poll:LongInt; stdcall;
function Live_GetInfo(Buffer:PWideChar; Capacity:LongWord):LongWord; stdcall;
procedure Live_SetControlAllowed(Allowed:LongBool);stdcall;
procedure Live_SetPasteAllowed(Allowed:LongBool);stdcall;
procedure Live_SetShareLink(URL:PWideChar;Available:LongBool);stdcall;
procedure Live_SetLanguage(Language:PWideChar);stdcall;
implementation
uses Classes, SysUtils, Process, fpjson, jsonparser, fphttpclient, SyncObjs, Winsock, NativeLivePublisher, Types, SRSBridge,LiveAddressUtils,NativeErrors;
type
  TLiveHost=class;
  TLiveLogPump=class(TThread)
  private FOwner:TLiveHost;
  protected procedure Execute;override;
  public constructor Create(Owner:TLiveHost);
  end;
  PPInAddr=^PInAddr;
  TBasicLimits=record
    ProcessTime,JobTime:Int64; Flags:DWORD;
    MinWork,MaxWork:PtrUInt; ActiveProcesses:DWORD; Affinity:PtrUInt; Priority,Scheduling:DWORD;
  end;
  TJobLimits=record Basic:TBasicLimits; IO:array[0..5]of QWord; ProcessMem,JobMem,PeakProcess,PeakJob:PtrUInt; end;
  TLiveHost=class
  private
    FJob:THandle;
    FProcesses:array[0..2]of TProcess;
    FPublisher:TNativeLivePublisher;
    FBridge:TSRSBridge;
    FLogPump:TLiveLogPump;FLogGuard:TCriticalSection;
    FLogs:array[0..2]of string;
    FRoot,FSession,FToken,FPublicAccessKey,FPublishSecret,FAPISecret,FError,FErrorLanguage:string;
    FState,FPort,FRTMPPort,FAPIPort,FUDPPort,FTCPPort,FViewers:Integer;
    FX,FY,FW,FH,FFPS,FQuality,FMaxViewers:Integer;
    FStarted,FNextProbe:QWord;FControlAllowed,FPasteAllowed:Boolean;
    FShareURL:string;FShareAvailable:Boolean;
    FURLs:TStringList;
    procedure Launch(Index:Integer; const Exe:string; Args:TStrings);
    procedure StartPublisher;
    procedure CreateConfigs;
    procedure Fail(const S:string;const SourceLanguageCode:string='');
    procedure Drain;
    function LogText(Index:Integer=-1):string;
    function ReadHTTP(const URL:string; out Body:string):Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function Start(const Config:string):Boolean;
    procedure Stop;
    function Poll:Integer;
    function Info:string;
  end;
function NativeCreateJob(Security:Pointer; Name:PWideChar):THandle; stdcall; external 'kernel32.dll' name 'CreateJobObjectW';
function NativeSetJob(Job:THandle; InfoClass:Integer; Info:Pointer; Length:DWORD):BOOL; stdcall; external 'kernel32.dll' name 'SetInformationJobObject';
function NativeAssignJob(Job,Process:THandle):BOOL; stdcall; external 'kernel32.dll' name 'AssignProcessToJobObject';
var Host:TLiveHost; Guard:TCriticalSection; WSA:TWSAData; WSAActive:Boolean;
function Token:string;
var G:TGUID;
begin
  CreateGUID(G); Result:=GUIDToString(G);
  Result:=StringReplace(StringReplace(StringReplace(Result,'{','',[rfReplaceAll]),'}','',[rfReplaceAll]),'-','',[rfReplaceAll]);
end;
function FreePort(SocketType:Integer; Preferred:Integer=0; PublicListener:Boolean=False):Integer;
var S:TSocket; A:TSockAddrIn; N,Exclusive:Integer;
begin
  S:=Winsock.socket(AF_INET,SocketType,0); if S=INVALID_SOCKET then raise Exception.CreateFmt(Tr('无法创建直播监听套接字（错误代码 %d）。'),[WSAGetLastError]);
  try
    FillChar(A,SizeOf(A),0); A.sin_family:=AF_INET; A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);
    if PublicListener then A.sin_addr.S_addr:=INADDR_ANY;
    Exclusive:=1; setsockopt(S,SOL_SOCKET,LongInt($FFFFFFFB),PChar(@Exclusive),SizeOf(Exclusive));
    A.sin_port:=htons(Preferred);
    if Winsock.bind(S,A,SizeOf(A))<>0 then
    begin A.sin_port:=0; if Winsock.bind(S,A,SizeOf(A))<>0 then raise Exception.CreateFmt(Tr('无法分配直播端口（错误代码 %d）。'),[WSAGetLastError]); end;
    N:=SizeOf(A); getsockname(S,A,N); Result:=ntohs(A.sin_port);
  finally closesocket(S); end;
end;
function Slash(const Path:string):string;
begin Result:=StringReplace(Path,'\','/',[rfReplaceAll]); end;
function NormalizeUnicodeEscapes(const S:string):string;
// FPC 3.2's precompiled JSON scanner can convert escaped Unicode through the
// host ANSI codepage. Emit non-ASCII escapes as UTF-8 bytes before parsing.
// ASCII escapes remain escaped, so quotes/backslashes cannot alter JSON syntax.
var I,U,L:Integer;Quoted:Boolean;
  procedure AddCodepoint(C:Integer);
  begin
    if C<$800 then Result:=Result+Chr($C0 or(C shr 6))+Chr($80 or(C and $3F))
    else if C<$10000 then Result:=Result+Chr($E0 or(C shr 12))+Chr($80 or((C shr 6)and $3F))+Chr($80 or(C and $3F))
    else Result:=Result+Chr($F0 or(C shr 18))+Chr($80 or((C shr 12)and $3F))+Chr($80 or((C shr 6)and $3F))+Chr($80 or(C and $3F));
  end;
begin
  Result:='';I:=1;Quoted:=False;
  while I<=Length(S)do begin
    if S[I]='"'then begin Quoted:=not Quoted;Result:=Result+S[I];Inc(I);Continue;end;
    if Quoted and(S[I]='\')and(I<Length(S))then begin
      if(S[I+1]='u')and(I+5<=Length(S))and TryStrToInt('$'+Copy(S,I+2,4),U)then begin
        if U>=$80 then begin
          if(U>=$D800)and(U<=$DBFF)then begin
            if(I+11>Length(S))or(Copy(S,I+6,2)<>'\u')or not TryStrToInt('$'+Copy(S,I+8,4),L)or(L<$DC00)or(L>$DFFF)then raise Exception.Create(Tr('直播路径含无效的 Unicode 转义。'));
            U:=$10000+((U-$D800)shl 10)+(L-$DC00);Inc(I,6);
          end else if(U>=$DC00)and(U<=$DFFF)then raise Exception.Create(Tr('直播路径含无效的 Unicode 转义。'));
          AddCodepoint(U);Inc(I,6);Continue;
        end;
        Result:=Result+Copy(S,I,6);Inc(I,6);Continue;
      end;
      Result:=Result+Copy(S,I,2);Inc(I,2);Continue;
    end;
    Result:=Result+S[I];Inc(I);
  end;
end;
procedure SaveText(const Path,Text:string);
var S:TStringList;
begin S:=TStringList.Create; try S.Text:=Text; S.SaveToFile(Path); finally S.Free; end; end;
constructor TLiveHost.Create;
begin inherited Create;FURLs:=TStringList.Create;FLogGuard:=TCriticalSection.Create;end;
destructor TLiveHost.Destroy;
begin Stop;FLogGuard.Free;FURLs.Free;inherited Destroy;end;
constructor TLiveLogPump.Create(Owner:TLiveHost);
begin inherited Create(True);FreeOnTerminate:=False;FOwner:=Owner;end;
procedure TLiveLogPump.Execute;
begin
  while not Terminated do begin
    try FOwner.Drain;except end;
    Sleep(20);
  end;
end;
procedure TLiveHost.Stop;
var I:Integer;
begin
  if FBridge<>nil then FBridge.Remote.SetRunning(False);
  if FPublisher<>nil then begin FPublisher.Cancel;FPublisher.WaitFor;FreeAndNil(FPublisher);end;
  if FLogPump<>nil then begin FLogPump.Terminate;FLogPump.WaitFor;FreeAndNil(FLogPump);end;
  if FJob<>0 then begin CloseHandle(FJob); FJob:=0; end;
  for I:=0 to 2 do
  begin
    if Assigned(FProcesses[I]) and FProcesses[I].Running then
    begin FProcesses[I].Terminate(0); FProcesses[I].WaitOnExit(1000); end;
    FreeAndNil(FProcesses[I]);
  end;
  FreeAndNil(FBridge);
  FState:=0; FViewers:=0; FURLs.Clear;
end;
procedure TLiveHost.Fail(const S:string;const SourceLanguageCode:string);
var MessageText:string;
begin
  MessageText:=S;if FPublishSecret<>''then MessageText:=StringReplace(MessageText,FPublishSecret,'[redacted]',[rfReplaceAll]);
  if FAPISecret<>''then MessageText:=StringReplace(MessageText,FAPISecret,'[redacted]',[rfReplaceAll]);
  if FBridge<>nil then MessageText:=StringReplace(MessageText,FBridge.HookSecret,'[redacted]',[rfReplaceAll]);
  FErrorLanguage:=SourceLanguageCode;if FErrorLanguage=''then FErrorLanguage:=CurrentLanguageCode;
  Stop;FError:=MessageText;FState:=-1;
end;
procedure TLiveHost.Launch(Index:Integer; const Exe:string; Args:TStrings);
var I:Integer;Entry:string;
begin
  if not FileExists(Exe) then raise Exception.CreateFmt(Tr('缺少直播组件：%s'),[Exe]);
  FProcesses[Index]:=TProcess.Create(nil); FProcesses[Index].Executable:=Exe;
  FProcesses[Index].CurrentDirectory:=FSession; FProcesses[Index].Parameters.Assign(Args);
  if Index=0 then begin
    // SRS environment variables override its configuration file, including
    // API binding/auth and ENV_ONLY. A portable helper must not inherit an
    // unrelated SRS installation's settings or expose its private listeners.
    for I:=1 to GetEnvironmentVariableCount do begin Entry:=GetEnvironmentString(I);
      if Copy(UpperCase(Entry),1,4)<>'SRS_'then FProcesses[Index].Environment.Add(Entry);
    end;
  end;
  FProcesses[Index].Options:=[poUsePipes,poStderrToOutPut,poNoConsole,poRunSuspended];
  FProcesses[Index].Execute;
  if not NativeAssignJob(FJob,FProcesses[Index].ProcessHandle) then
  begin FProcesses[Index].Terminate(1); RaiseLastOSError; end;
  FProcesses[Index].Resume;
end;
procedure TLiveHost.Drain;
var I,N:Integer; Buffer:array[0..4095]of Byte; S:RawByteString;
begin
  FLogGuard.Acquire;try
  for I:=0 to 2 do if Assigned(FProcesses[I]) then
    while FProcesses[I].Output.NumBytesAvailable>0 do
    begin
      N:=FProcesses[I].Output.Read(Buffer,SizeOf(Buffer)); if N<=0 then Break;
      SetString(S,PAnsiChar(@Buffer[0]),N); FLogs[I]:=FLogs[I]+string(S);
      if Length(FLogs[I])>6000 then Delete(FLogs[I],1,Length(FLogs[I])-6000);
    end;
  finally FLogGuard.Release;end;
end;
function TLiveHost.LogText(Index:Integer):string;
var I:Integer;
begin FLogGuard.Acquire;try Result:='';for I:=0 to 2 do if(Index<0)or(Index=I)then Result:=Result+FLogs[I];finally FLogGuard.Release;end;end;
procedure TLiveHost.CreateConfigs;
var Config,HookURL:string;
begin
  HookURL:='http://127.0.0.1:'+IntToStr(FBridge.Port)+'/hooks/'+FBridge.HookSecret;
  Config:='daemon off;'+LineEnding+'pid ./srs.pid;'+LineEnding+'srs_log_tank console;'+LineEnding+
    {$ifdef OWC_SYNTHETIC_CAPTURE}'srs_log_level trace;'+LineEnding+{$else}'srs_log_level warn;'+LineEnding+{$endif}
    'max_connections 512;'+LineEnding+'rtmp { listen 127.0.0.1:'+IntToStr(FRTMPPort)+'; }'+LineEnding+
    'http_server { enabled off; }'+LineEnding+'srt_server { enabled off; }'+LineEnding+'rtsp_server { enabled off; }'+LineEnding+
    'http_api {'+LineEnding+'  enabled on; listen 127.0.0.1:'+IntToStr(FAPIPort)+'; crossdomain off;'+LineEnding+
    '  raw_api { enabled off; }'+LineEnding+
    '  auth { enabled on; type bearer; token '+FAPISecret+'; rtc_bearer_enabled on; }'+LineEnding+'}'+LineEnding+
    'rtc_server {'+LineEnding+'  enabled on; listen '+IntToStr(FUDPPort)+'; candidate *;'+LineEnding+
    '  tcp { enabled on; listen '+IntToStr(FTCPPort)+'; }'+LineEnding+
    '  protocol all; ip_family ipv4; api_as_candidates off;'+LineEnding+'}'+LineEnding+
    'vhost __defaultVhost__ {'+LineEnding+
    '  rtc { enabled on; rtmp_to_rtc on; rtc_to_rtmp off; stun_timeout 15; }'+LineEnding+
    '  hls { enabled off; }'+LineEnding+'  http_remux { enabled off; }'+LineEnding+
    '  http_hooks {'+LineEnding+'    enabled on;'+LineEnding+
    '    on_publish '+HookURL+';'+LineEnding+'    on_unpublish '+HookURL+';'+LineEnding+
    '    on_play '+HookURL+';'+LineEnding+'    on_stop '+HookURL+';'+LineEnding+'  }'+LineEnding+'}'+LineEnding;
  SaveText(FSession+'\srs.conf',Config);
end;
function TLiveHost.Start(const Config:string):Boolean;
var Data:TJSONData; O:TJSONObject; Limits:TJobLimits; Args:TStringList;
    Name:array[0..255]of AnsiChar; H:PHostEnt; Address:PPInAddr; IP:string; I,NetworkCode:Integer;
begin
  Stop; FError:=''; FPublishSecret:=''; FAPISecret:=''; Result:=False;
  try
    try Data:=GetJSON(NormalizeUnicodeEscapes(Config));
    except on E:Exception do raise Exception.Create(Tr('直播配置数据无效。'));end;
    try
     try
      if Data.JSONType<>jtObject then raise Exception.Create(Tr('直播配置数据无效。'));
      SelectApplicationLanguage(TJSONObject(Data).Get('language',CurrentLanguageCode));
      O:=TJSONObject(Data); FRoot:=O.Get('root',''); FSession:=O.Get('session','');
      FX:=O.Get('left',0); FY:=O.Get('top',0); FW:=O.Get('width',0); FH:=O.Get('height',0);
      FFPS:=O.Get('fps',15); FQuality:=O.Get('quality',75); FPort:=O.Get('port',8765); FMaxViewers:=O.Get('maxViewers',10);FControlAllowed:=O.Get('remoteControl',False);
      FPasteAllowed:=O.Get('allowPasteFiles',False);
      FShareURL:=O.Get('shareURL','');FShareAvailable:=O.Get('shareAvailable',False)and(LiveURLAddress(FShareURL)<>'');
      if not FShareAvailable then FShareURL:='';
      FPublicAccessKey:=O.Get('accessKey','');
     except on E:Exception do raise Exception.Create(Tr('直播配置数据无效。'));end;
    finally Data.Free; end;
    if (FW<2)or(FH<2)or(Int64(FW)*FH>100000000)or(FFPS<1)or(FFPS>240)or
      (FPort<1024)or(FPort>65535)or(FMaxViewers<1)or(FMaxViewers>100)or(FQuality<30)or(FQuality>95) then
      raise Exception.Create(Tr('直播参数无效，请检查区域、帧率、端口和人数上限。'));
    if not ValidLiveAccessKey(FPublicAccessKey)then raise Exception.Create(Tr('直播访问密钥无效。'));
    if (FRoot='')or(FSession='') then raise Exception.Create(Tr('直播组件或会话目录未设置。'));
    if not ForceDirectories(FSession) then raise Exception.CreateFmt(Tr('无法创建直播会话目录：%s'),[FSession]);
    if not WSAActive then begin NetworkCode:=WSAStartup($0202,WSA);
      if NetworkCode<>0 then raise Exception.CreateFmt(Tr('无法初始化直播网络（错误代码 %d）。'),[NetworkCode]);WSAActive:=True;end;
    FToken:=Token;FPublishSecret:=Token;FAPISecret:=Token;
    if FPublicAccessKey=''then FPublicAccessKey:=Token;
    FPort:=FreePort(SOCK_STREAM,FPort,True);
    FRTMPPort:=FreePort(SOCK_STREAM);FAPIPort:=FreePort(SOCK_STREAM);
    FUDPPort:=FreePort(SOCK_DGRAM,8189,True);FTCPPort:=FreePort(SOCK_STREAM,FUDPPort,True);
    FJob:=NativeCreateJob(nil,nil); if FJob=0 then RaiseLastOSError;
    FillChar(Limits,SizeOf(Limits),0); Limits.Basic.Flags:=$00002000;
    if not NativeSetJob(FJob,9,@Limits,SizeOf(Limits)) then RaiseLastOSError;
    for I:=0 to 2 do FLogs[I]:='';
    FBridge:=TSRSBridge.Create(FAPIPort,FMaxViewers,FToken,FPublishSecret,FAPISecret,FPort,FRoot+'\web',nil,FPublicAccessKey);
    FBridge.Remote.Configure(Types.Rect(FX,FY,FX+FW,FY+FH),FControlAllowed);
    FBridge.Remote.SetPasteAllowed(FPasteAllowed);
    FBridge.Remote.SetShareLink(FShareURL,FShareAvailable);
    CreateConfigs;
    Args:=TStringList.Create;
    try
      Args.Add('-c');Args.Add('srs.conf');Launch(0,FRoot+'\runtime\live\srs.exe',Args);
    finally Args.Free; end;
    // SRS can log a multi-kilobyte diagnostic inside an HTTP/DTLS operation.
    // Its stdout must never depend on UI polling (or on the same HTTP call
    // completing), otherwise a full anonymous pipe deadlocks the media server.
    FLogPump:=TLiveLogPump.Create(Self);FLogPump.Start;
    FillChar(Name,SizeOf(Name),0);
    if gethostname(Name,SizeOf(Name)-1)=0 then
    begin
      H:=gethostbyname(Name);
      if H<>nil then
      begin
        Address:=PPInAddr(H^.h_addr_list);
        while Address^<>nil do
        begin
          IP:=string(inet_ntoa(Address^^));
          if (IP<>'127.0.0.1')and(FURLs.IndexOf('http://'+IP+':'+IntToStr(FPort)+'/'+FPublicAccessKey+'/')<0) then
          begin
            if Pos('192.168.',IP)=1 then FURLs.Insert(0,'http://'+IP+':'+IntToStr(FPort)+'/'+FPublicAccessKey+'/')
            else FURLs.Add('http://'+IP+':'+IntToStr(FPort)+'/'+FPublicAccessKey+'/');
          end;
          Inc(Address);
        end;
      end;
    end;
    FURLs.Add('http://127.0.0.1:'+IntToStr(FPort)+'/'+FPublicAccessKey+'/');
    FStarted:=GetTickCount64; FNextProbe:=0; FState:=1; Result:=True;
  except on E:Exception do Fail(NativeExceptionMessage(E)); end;
end;
function TLiveHost.ReadHTTP(const URL:string; out Body:string):Boolean;
var C:TFPHTTPClient;
begin
  Result:=False; Body:=''; C:=TFPHTTPClient.Create(nil);
  try
    C.ConnectTimeout:=250;C.IOTimeout:=500;C.AllowRedirect:=False;
    if Copy(URL,1,Length('http://127.0.0.1:'+IntToStr(FAPIPort)+'/'))='http://127.0.0.1:'+IntToStr(FAPIPort)+'/'then C.AddHeader('Authorization','Bearer '+FAPISecret);
    try Body:=C.Get(URL); Result:=C.ResponseStatusCode=200; except Result:=False; end;
  finally C.Free; end;
end;
procedure TLiveHost.StartPublisher;
begin
  FPublisher:=TNativeLivePublisher.Create(Types.Rect(FX,FY,FX+FW,FY+FH),FFPS,FQuality,FRTMPPort,'live/'+FToken,FPublishSecret);FPublisher.Start;
end;
function ServiceStatusJSON(const Body:string):TJSONData;
begin
 try Result:=GetJSON(Body);
 except on E:Exception do raise Exception.Create(Tr('直播状态返回异常。'));end;
end;
function TLiveHost.Poll:Integer;
var I:Integer;Body:string;Data,D:TJSONData;O,S:TJSONObject;A:TJSONArray;
begin
  Result:=FState;if FState<=0 then Exit;Drain;
  if(FPublisher<>nil)and(FPublisher.ErrorText<>'')then begin Fail(Tr('Windows 原生直播编码失败：')+LineEnding+FPublisher.ErrorText,FPublisher.ErrorLanguage);Exit(FState);end;
  for I:=0 to 2 do if Assigned(FProcesses[I])and not FProcesses[I].Running then begin Fail(Format(Tr('直播组件意外退出（组件 %d，退出代码 %d）。请重新启动直播。'),[I,FProcesses[I].ExitStatus]));Exit(FState);end;
  if GetTickCount64<FNextProbe then Exit;FNextProbe:=GetTickCount64+500;
  if FState=1 then begin
    if(FPublisher=nil)and ReadHTTP('http://127.0.0.1:'+IntToStr(FAPIPort)+'/api/v1/versions',Body)
      and ReadHTTP('http://127.0.0.1:'+IntToStr(FPort)+'/'+FPublicAccessKey+'/',Body)and(Pos('DesktopWHEPReader',Body)>0)then
      try StartPublisher;except on E:Exception do begin Fail(NativeExceptionMessage(E));Exit(FState);end;end;
    if GetTickCount64-FStarted>30000 then begin Fail(Tr('直播启动超时，请检查组件后重试。'));Exit(FState);end;
  end;
  if ReadHTTP('http://127.0.0.1:'+IntToStr(FAPIPort)+'/api/v1/streams/',Body)then begin
    Data:=ServiceStatusJSON(Body);try
      if Data.JSONType=jtObject then begin O:=TJSONObject(Data);D:=O.Find('streams');if(D<>nil)and(D.JSONType=jtArray)then begin A:=TJSONArray(D);
        for I:=0 to A.Count-1 do if A.Items[I].JSONType=jtObject then begin S:=TJSONObject(A.Items[I]);
          if(S.Get('app','')='live')and(S.Get('name','')=FToken)and(S.Find('publish')<>nil)and(S.Find('publish').JSONType=jtObject)and TJSONObject(S.Find('publish')).Get('active',False)and(FPublisher<>nil)and FPublisher.Ready and FBridge.Published then FState:=2;
        end;
      end;end;
    finally Data.Free;end;
  end;
  if ReadHTTP('http://127.0.0.1:'+IntToStr(FAPIPort)+'/api/v1/clients/?start=0&count=1000',Body)then begin
    Data:=ServiceStatusJSON(Body);try if Data.JSONType=jtObject then begin D:=TJSONObject(Data).Find('clients');if(D<>nil)and(D.JSONType=jtArray)then FBridge.Reconcile(TJSONArray(D));end;finally Data.Free;end;
  end;
  FViewers:=FBridge.ViewerCount;Result:=FState;
end;
function TLiveHost.Info:string;
var O:TJSONObject; A,P:TJSONArray; I:Integer;
begin
  O:=TJSONObject.Create; A:=TJSONArray.Create; P:=TJSONArray.Create;
  try
    O.Add('state',FState); O.Add('error',TranslateNativeError(FError,FErrorLanguage));O.Add('errorLanguage',CurrentLanguageCode);O.Add('language',CurrentLanguageCode); O.Add('viewers',FViewers); O.Add('maxViewers',FMaxViewers);
    O.Add('port',FPort); O.Add('mediaUDPPort',FUDPPort); O.Add('mediaTCPPort',FTCPPort);
    O.Add('encoder','Windows Media Foundation');O.Add('server','SRS');O.Add('httpServer','Free Pascal native');O.Add('remoteControlAllowed',FControlAllowed);O.Add('pasteFilesAllowed',FPasteAllowed);O.Add('captureSource',NativeLiveCaptureSource);
    {$ifdef OWC_SYNTHETIC_CAPTURE}
    O.Add('testDiagnostics',StringReplace(StringReplace(LogText,FPublishSecret,'[redacted]',[rfReplaceAll]),FAPISecret,'[redacted]',[rfReplaceAll]));
    {$endif}
    for I:=0 to FURLs.Count-1 do A.Add(FURLs[I]); O.Add('urls',A);
    for I:=0 to 2 do if Assigned(FProcesses[I]) then P.Add(FProcesses[I].ProcessID); O.Add('processes',P);
    Result:=O.AsJSON;
  finally O.Free; end;
end;
function Live_Start(Config:PWideChar):LongInt; stdcall;
begin
  Guard.Acquire;
  try
    try
      if Config=nil then begin Host.Fail(Tr('直播配置数据无效。'));Result:=0;end
      else Result:=Ord(Host.Start(UTF8Encode(WideString(Config))));
    except on E:Exception do begin Host.Fail(NativeExceptionMessage(E)); Result:=0; end; end;
  finally Guard.Release; end;
end;
procedure Live_Stop; stdcall;
begin Guard.Acquire; try Host.Stop; if WSAActive then begin WSACleanup; WSAActive:=False; end; finally Guard.Release; end; end;
procedure Live_SetControlAllowed(Allowed:LongBool);stdcall;
begin Guard.Acquire;try Host.FControlAllowed:=Allowed;if Host.FBridge<>nil then Host.FBridge.Remote.SetAllowed(Allowed);finally Guard.Release;end;end;
procedure Live_SetPasteAllowed(Allowed:LongBool);stdcall;
begin Guard.Acquire;try Host.FPasteAllowed:=Allowed;if Host.FBridge<>nil then Host.FBridge.Remote.SetPasteAllowed(Allowed);finally Guard.Release;end;end;
procedure Live_SetShareLink(URL:PWideChar;Available:LongBool);stdcall;
var Link:string;
begin
 Link:='';if URL<>nil then Link:=UTF8Encode(WideString(URL));Available:=Available and(LiveURLAddress(Link)<>'');if not Available then Link:='';
 Guard.Acquire;
 try Host.FShareURL:=Link;Host.FShareAvailable:=Available;if Host.FBridge<>nil then Host.FBridge.Remote.SetShareLink(Link,Available);finally Guard.Release;end;
end;
function Live_Poll:LongInt; stdcall;
begin
  Guard.Acquire;
  try try Result:=Host.Poll; except on E:Exception do begin Host.Fail(NativeExceptionMessage(E)); Result:=-1; end; end;
  finally Guard.Release; end;
end;
procedure Live_SetLanguage(Language:PWideChar);stdcall;
begin
 Guard.Acquire;
 try if Language<>nil then SelectApplicationLanguage(UTF8Encode(UnicodeString(Language)));
 finally Guard.Release;end;
end;
function Live_GetInfo(Buffer:PWideChar; Capacity:LongWord):LongWord; stdcall;
var Text:UnicodeString; N:LongWord;
begin
  Guard.Acquire;
  try
    Text:=UTF8Decode(Host.Info); Result:=Length(Text)+1;
    if (Buffer=nil)or(Capacity=0) then Exit;
    N:=Length(Text); if N>=Capacity then N:=Capacity-1;
    if N>0 then Move(Text[1],Buffer^,N*SizeOf(WideChar)); Buffer[N]:=#0;
  finally Guard.Release; end;
end;
initialization
  // This DLL owns a separate FPC RTL from the LCL executable. Its JSON ABI
  // carries UTF-8 paths; configure both Win32 conversions before file/process IO.
  DefaultSystemCodePage:=CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  InitializeApplicationLanguage;
  Guard:=TCriticalSection.Create; Host:=TLiveHost.Create;
finalization
  Host.Free; Guard.Free;
end.
