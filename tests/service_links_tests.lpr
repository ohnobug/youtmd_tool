program ServiceLinksTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Winsock,Controls,fpjson,jsonparser,
 DesktopTools,ToolsConfig,AppConfig,NativeShare,DesktopServices,TestWindowIsolation,ConfigStore;
type
 TLinkTools=class(TDesktopTools)
 public Publishing,Shared,WithoutNIC:Boolean;ShareLink,Copied:string;Stops,InterfaceCalls,LinkCalls,Copies:Integer;
  procedure Ready;
  procedure Heartbeat(Force:Boolean=False;const Key:string='current-live-key';Viewers:Integer=0);
 protected function LivePublisherActive:Boolean;override;
  procedure StopLivePublisher;override;
  procedure GetLiveInterfaces(List:TStrings);override;
  procedure PublishShareLink(const Value:string;Available:Boolean);override;
  procedure WriteLiveClipboard(const Value:string);override;
 end;
var Owner:TForm;Flow:TLinkTools;S:TNativeShare;C:TShareConfig;Tools:TDesktopToolsConfig;
 Base,OldProfile,Expected,Disk,Body:string;Checks,Code,Port:Integer;O:TJSONObject;W:TWSAData;
 Foreground:HWND;BeforeInterfaces,BeforeLinks,I:Integer;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
function TLinkTools.LivePublisherActive:Boolean;begin Result:=Publishing;end;
procedure TLinkTools.StopLivePublisher;begin Publishing:=False;Inc(Stops);end;
procedure TLinkTools.GetLiveInterfaces(List:TStrings);begin Inc(InterfaceCalls);List.Clear;if not WithoutNIC then List.Add('127.0.0.1');end;
procedure TLinkTools.PublishShareLink(const Value:string;Available:Boolean);begin Inc(LinkCalls);ShareLink:=Value;Shared:=Available;end;
procedure TLinkTools.WriteLiveClipboard(const Value:string);begin Inc(Copies);Copied:=Value;end;
procedure TLinkTools.Ready;
begin Publishing:=True;Heartbeat(True);end;
procedure TLinkTools.Heartbeat(Force:Boolean;const Key:string;Viewers:Integer);
var Data:TJSONObject;URLs:TJSONArray;
begin
 Data:=TJSONObject.Create(['viewers',Viewers,'maxViewers',10]);URLs:=TJSONArray.Create;URLs.Add('http://127.0.0.1:29001/'+Key+'/');Data.Add('urls',URLs);
 try ApplyLiveStatus(2,Data,Force);finally Data.Free;end;
end;
function FreePort:Integer;
var Socket:TSocket;A:TSockAddrIn;N:Integer;
begin Socket:=Winsock.socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);try FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);if bind(Socket,A,SizeOf(A))<>0 then raise Exception.Create('bind');N:=SizeOf(A);getsockname(Socket,A,N);Result:=ntohs(A.sin_port);finally closesocket(Socket);end;end;
function Request(const Method,Path:string;out Status:Integer):string;
var Socket:TSocket;A:TSockAddrIn;Text,Response:RawByteString;Buffer:array[0..4095]of AnsiChar;N,Sent,At,Timeout:Integer;
begin
 Socket:=Winsock.socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
 try
  Timeout:=2000;setsockopt(Socket,SOL_SOCKET,SO_RCVTIMEO,@Timeout,SizeOf(Timeout));FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);A.sin_port:=htons(Port);
  if connect(Socket,A,SizeOf(A))<>0 then raise Exception.Create('own fixture connect');
  Text:=Method+' '+Path+' HTTP/1.1'#13#10+'Host: 127.0.0.1:'+IntToStr(Port)+#13#10+'Connection: close'#13#10#13#10;At:=1;
  while At<=Length(Text)do begin Sent:=send(Socket,Text[At],Length(Text)-At+1,0);if Sent<=0 then raise Exception.Create('send');Inc(At,Sent);end;
  Response:='';repeat N:=recv(Socket,Buffer,SizeOf(Buffer),0);if N>0 then begin SetString(Text,PAnsiChar(@Buffer[0]),N);Response:=Response+Text;end;until N<=0;
  Status:=StrToIntDef(Copy(Response,10,3),0);At:=Pos(#13#10#13#10,Response);Result:=Copy(Response,At+4,MaxInt);
 finally closesocket(Socket);end;
end;
procedure CheckState(const Path:string;Available:Boolean;const URL:string);
var Response:string;Data:TJSONObject;Status:Integer;
begin
 Response:=Request('GET',Path,Status);Check(Status=200,'authenticated directory metadata responds with HTTP 200');Data:=TJSONObject(GetJSON(Response));
 try Check((Data.Get('desktopAvailable',not Available)=Available)and(Data.Get('desktopURL','wrong')=URL),'desktop metadata carries only the actual availability and exact current URL');finally Data.Free;end;
end;
function ShareDisk:string;
var Data:TJSONObject;
begin Data:=LoadConfigObject('share');try Result:=Data.AsJSON;finally Data.Free;end;end;
begin
 Flow:=nil;Owner:=nil;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 try
  Application.Initialize;Base:=ExpandFileName('lib\service-links\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base+'\files\sub');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;Foreground:=GetForegroundWindow;
  Tools:=LoadToolsConfig;Tools.ScreenshotKey:='';Tools.RecordKey:='';Tools.RecordStopKey:='';Tools.RecordPauseKey:='';Tools.LiveKey:='';Tools.LiveStopKey:='';Tools.LiveAddress:='127.0.0.1';Tools.LiveAccessKey:='next-live-key';SaveToolsConfig(Tools);
  Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.SetBounds(20000,20000,100,80);Flow:=TLinkTools.Create(Owner,nil);Flow.Reload;S:=Services.Share;
  Check(not Flow.Shared and(Flow.ShareLink=''),'a stopped IM share never exposes its configured preview to the live viewer');
  Check(Flow.CurrentLiveURL<>'','an idle live preview exists independently of actual availability');
  O:=S.DesktopLinkStatus;try Check(not O.Get('desktopAvailable',True)and(O.Get('desktopURL','x')=''),'idle live preview never appears as an available desktop service');finally O.Free;end;
  if WSAStartup($202,W)<>0 then raise Exception.Create('WSAStartup');
  try
   C:=S.Config;C.Root:=Base+'\files';C.Address:='127.0.0.1';C.Port:=FreePort;C.AccessKey:='IM-key';C.Enabled:=False;C.Upload:=False;S.Start(C);Port:=S.Config.Port;Flow.Reload;
   Check(Flow.Shared and(Flow.ShareLink=S.URL),'starting IM forwards its actual bound port and current access key to the live controller');
   BeforeInterfaces:=Flow.InterfaceCalls;BeforeLinks:=Flow.LinkCalls;
   for I:=1 to 100 do Flow.Poll;
   Check((Flow.InterfaceCalls=BeforeInterfaces)and(Flow.LinkCalls=BeforeLinks),'one hundred unchanged idle Poll calls do not enumerate NICs or resynchronize service links');
   CheckState('/IM-key/?services=1',False,'');
   Flow.Ready;Expected:='http://127.0.0.1:29001/current-live-key/';CheckState('/IM-key/?services=1',True,Expected);CheckState('/IM-key/sub/?services=1',True,Expected);
   Check(Flow.ShareLink=S.URL,'live readiness retains the same running IM address');
   Flow.Ready;BeforeInterfaces:=Flow.InterfaceCalls;BeforeLinks:=Flow.LinkCalls;
   for I:=1 to 100 do Flow.Heartbeat;
   Check((Flow.InterfaceCalls=BeforeInterfaces)and(Flow.LinkCalls=BeforeLinks),'one hundred identical running heartbeats do not bypass the background NIC/service-sync deadline');
   Flow.Heartbeat(False,'replaced-live-key');CheckState('/IM-key/?services=1',True,'http://127.0.0.1:29001/replaced-live-key/');
   Check(Flow.InterfaceCalls>BeforeInterfaces,'a changed actual publisher URL bypasses throttling immediately');
   Flow.Ready;BeforeInterfaces:=Flow.InterfaceCalls;Flow.WithoutNIC:=True;
   Check(not Flow.CopyLiveURL and(Flow.Copies=0)and(Flow.InterfaceCalls>BeforeInterfaces),'copy resolves interfaces immediately and rejects a vanished NIC rather than reusing a throttled address');
   Flow.WithoutNIC:=False;Check(Flow.CopyLiveURL and(Flow.Copied=Expected),'explicit copy immediately resolves the restored NIC and actual current session');
   Tools:=LoadToolsConfig;Tools.LiveAccessKey:='future-key';Tools.LivePort:=30000;SaveToolsConfig(Tools);Flow.Reload;CheckState('/IM-key/?services=1',True,Expected);
   Disk:=ShareDisk;CheckState('/IM-key/?services=1',True,Expected);Check(ShareDisk=Disk,'read-only services GET never writes config, rotates a key or changes the share session');
   O:=LoadConfigObject('share');try Check((O.Find('desktopAvailable')=nil)and(O.Find('desktopURL')=nil),'desktop service links are runtime-only and never persisted');finally O.Free;end;
   Body:=Request('GET','/?services=1',Code);Check((Code=404)and(Pos('current-live-key',Body)=0),'missing share authentication cannot disclose the live URL');
   Request('GET','/IM-key/?services=1&services=1',Code);Check(Code=400,'duplicate services selectors are rejected');
   Request('GET','/IM-key/?x=1&services=1',Code);Check(Code=400,'metadata selectors cannot mix arbitrary query parameters');
   Request('GET','/IM-key/?services=2',Code);Check(Code=400,'unknown metadata selector values are rejected');
   Request('GET','/IM-key/?services',Code);Check(Code=400,'a metadata selector without its exact value is rejected');
   Request('POST','/IM-key/?services=1',Code);Check(Code=405,'metadata does not accept state-changing HTTP methods');
   with TStringList.Create do try Text:='own file payload';SaveToFile(Base+'\files\payload.txt');finally Free;end;
   Body:=Request('GET','/IM-key/payload.txt?services=1',Code);Check((Code=200)and(Pos('own file payload',Body)>0)and(Pos('desktopAvailable',Body)=0),'a real file keeps its download content rather than being overwritten by a services endpoint');
   S.SetAccessURL('http://127.0.0.1:'+IntToStr(Port)+'/IM-next/');Flow.Reload;Check(Flow.Shared and(Flow.ShareLink=S.URL)and(Pos('/IM-next/',Flow.ShareLink)>0),'editing the running IM key immediately updates the forwarded link');
   Request('GET','/IM-key/?services=1',Code);Check(Code=404,'the old IM key cannot query metadata after a same-listener key change');CheckState('/IM-next/?services=1',True,Expected);
   S.SetDesktopLink('javascript:alert(1)',True);CheckState('/IM-next/?services=1',False,'');Flow.Reload;CheckState('/IM-next/?services=1',True,Expected);
   Flow.LiveVideo(nil);Check(not Flow.Publishing and(Flow.Stops=1),'stopping the fake publisher does not touch the running IM listener');CheckState('/IM-next/?services=1',False,'');
   Check(S.Running and(Flow.CurrentLiveURL<>''),'an idle next-session preview never re-enables the unavailable desktop service');
   S.Stop;Flow.Poll;Check(not Flow.Shared and(Flow.ShareLink=''),'stopping IM immediately clears the viewer-side service target even before the next background deadline');
   O:=S.DesktopLinkStatus;try Check(not O.Get('desktopAvailable',True)and(O.Get('desktopURL','x')=''),'a stopped share reports no runtime desktop target');finally O.Free;end;
  finally WSACleanup;end;
  HideTestApplicationWindow;Check(not Owner.Visible and not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'all native service-link fixtures remain hidden');Check(GetForegroundWindow=Foreground,'service-link synchronization never changes the user foreground');
  WriteLn('PASS ',Checks,' bidirectional runtime/authenticated metadata checks; own loopback share, fake publisher, no user capture or input');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 Flow.Free;Owner.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));
end.
