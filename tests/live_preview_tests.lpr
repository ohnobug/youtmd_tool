program LivePreviewTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Types,Controls,fpjson,DesktopTools,
 RegionPicker,ToolsConfig,AppConfig,LiveAddressUtils,ConfigStore,TestWindowIsolation,SettingsDialog,StdCtrls;
type
 TPreviewTools=class(TDesktopTools)
 public Publishing:Boolean;Starts,Stops,Copies,StartedPort:Integer;Copied,StartedKey:string;
  procedure Ready(Port:Integer;const Key:string);
 protected function LivePublisherActive:Boolean;override;
  procedure GetLiveInterfaces(List:TStrings);override;
  procedure StartLivePublisher(const Bounds:TRect);override;
  procedure StopLivePublisher;override;
  procedure WriteLiveClipboard(const Text:string);override;
  function CreateLivePicker(const Bounds:TRect):TRegionPicker;override;
  function InteractiveSessionWindows:Boolean;override;
 end;
var NICs:TStringList;Owner:TForm;Flow:TPreviewTools;C:TDesktopToolsConfig;
 Base,Previous,FirstKey,URL:string;Checks:Integer;O:TJSONObject;Foreground:HWND;Store:TJsonSettings;Workspace:TClockSettingsForm;KeyEdit:TEdit;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
function TPreviewTools.LivePublisherActive:Boolean;begin Result:=Publishing;end;
function TPreviewTools.InteractiveSessionWindows:Boolean;begin Result:=False;end;
procedure TPreviewTools.GetLiveInterfaces(List:TStrings);begin List.Assign(NICs);end;
procedure TPreviewTools.StopLivePublisher;begin Publishing:=False;Inc(Stops);end;
procedure TPreviewTools.StartLivePublisher(const Bounds:TRect);
var Config:TDesktopToolsConfig;
begin Inc(Starts);Config:=LoadToolsConfig;StartedKey:=Config.LiveAccessKey;StartedPort:=Config.LivePort;Publishing:=True;end;
procedure TPreviewTools.WriteLiveClipboard(const Text:string);begin Inc(Copies);Copied:=Text;end;
function TPreviewTools.CreateLivePicker(const Bounds:TRect):TRegionPicker;
begin Result:=TRegionPicker.CreatePicker(Bounds,'开始推流',True);end;
procedure TPreviewTools.Ready(Port:Integer;const Key:string);
var Data:TJSONObject;URLs:TJSONArray;I:Integer;
begin
 Data:=TJSONObject.Create(['viewers',0,'maxViewers',10]);URLs:=TJSONArray.Create;Data.Add('urls',URLs);
 try for I:=0 to NICs.Count-1 do if NICs[I]<>'0.0.0.0'then URLs.Add('http://'+NICs[I]+':'+IntToStr(Port)+'/'+Key+'/');ApplyLiveStatus(2,Data);finally Data.Free;end;
end;
begin
 Flow:=nil;Owner:=nil;NICs:=nil;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 try
  Application.Initialize;Base:=ExpandFileName('lib\live-preview\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;Foreground:=GetForegroundWindow;NICs:=TStringList.Create;
  NICs.CommaText:='192.168.10.20,10.20.1.2,0.0.0.0,127.0.0.1';
  C:=LoadToolsConfig;Check(C.LiveAccessKey='','reading fresh settings never generates a key');
  Check(not C.LivePasteAllowed,'host file-paste permission defaults to disabled');
  C.LivePasteAllowed:=True;SaveToolsConfig(C);Check(LoadToolsConfig.LivePasteAllowed,'explicit host file-paste permission persists in the unified JSON');
  C.LivePasteAllowed:=False;SaveToolsConfig(C);Check(not LoadToolsConfig.LivePasteAllowed,'revoking host file-paste permission persists independently');
  C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';C.LivePort:=18765;SaveToolsConfig(C);
  Store:=TJsonSettings.Create('tools');try Store.WriteString('Future','Label','保留🙂');Store.UpdateFile;finally Store.Free;end;
  Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.SetBounds(20000,20000,100,80);
  Flow:=TPreviewTools.Create(Owner,nil);Check(LoadToolsConfig.LiveAccessKey='','constructing a hidden controller never generates a public address');
  Workspace:=Flow.SettingsWorkspace;KeyEdit:=TEdit(Workspace.FindComponent('LiveAccessKey'));
  URL:=Flow.CurrentLiveURL;FirstKey:=LoadToolsConfig.LiveAccessKey;
  Check((KeyEdit<>nil)and(KeyEdit.Text=FirstKey)and(FirstKey<>''),'the real first workspace key field matches the pre-generated address rather than retaining an empty constructor draft');
  Check((Length(FirstKey)=32)and ValidLiveAccessKey(FirstKey,False),'the first available preview generates and persists a URL-safe stable key');
  Check(URL='http://192.168.10.20:18765/'+FirstKey+'/','automatic preview advertises the current preferred real NIC and configured port');
  Check((Flow.CurrentLiveURL=URL)and(LoadToolsConfig.LiveAccessKey=FirstKey),'repeated previews retain the same persisted key');
  Store:=TJsonSettings.Create('tools');try Check(Store.ReadString('Future','Label','')='保留🙂','generating only the public key preserves unrelated and unknown settings');finally Store.Free;end;
  Check(Flow.CopyLiveURL and(Flow.Copied=URL)and(Flow.Copies=1),'idle copy writes the exact preview through the mock clipboard');
  Flow.Poll;Check((Flow.Starts=0)and(Flow.Stops=0)and not Flow.Publishing,'preview and idle copying neither start a listener nor fake a running state');
  Flow.Free;Flow:=TPreviewTools.Create(Owner,nil);Check(Flow.CurrentLiveURL=URL,'a new controller restores the same preview address after restart');
  C:=LoadToolsConfig;C.LiveAddress:='0.0.0.0';C.LivePort:=19000;SaveToolsConfig(C);Flow.Reload;
  Check(Flow.CurrentLiveURL='http://192.168.10.20:19000/'+FirstKey+'/','wildcard selection publishes a real NIC and updated configured port');
  C.LiveAddress:='10.20.1.2';SaveToolsConfig(C);Flow.Reload;
  Check(Flow.CurrentLiveURL='http://10.20.1.2:19000/'+FirstKey+'/','explicit interface changes immediately update the idle preview');
  Flow.LiveVideo(nil);Check((Flow.LivePicker<>nil)and not Flow.LivePicker.Visible,'preparing a mock live session keeps its frame hidden');
  Flow.LivePicker.Start;
  Check((Flow.Starts=1)and Flow.Publishing and(Flow.StartedKey=FirstKey)and(Flow.StartedPort=19000),'publication starts with the exact key and port used by its persisted preview');
  Check(Flow.CurrentLiveURL='','a starting publisher is never presented as a ready preview');
  Flow.Ready(19001,FirstKey);URL:='http://10.20.1.2:19001/'+FirstKey+'/';
  Check(Flow.CurrentLiveURL=URL,'a real publisher fallback port replaces the configured preview port');
  C:=LoadToolsConfig;C.LiveAccessKey:='next.key~_-';C.LivePort:=21000;SaveToolsConfig(C);Flow.Reload;
  Check(Flow.CurrentLiveURL=URL,'editing the next key and port cannot change an active session address');
  C.LiveAddress:='192.168.10.20';SaveToolsConfig(C);Flow.Reload;URL:='http://192.168.10.20:19001/'+FirstKey+'/';
  Check(Flow.CurrentLiveURL=URL,'changing a running NIC preserves its actual session key and fallback port');
  NICs.CommaText:='0.0.0.0,127.0.0.1';
  Check((Flow.CurrentLiveURL='')and not Flow.CopyLiveURL,'loss of every real NIC cannot copy a stale running address or pretend localhost is phone-reachable');
  NICs.CommaText:='192.168.10.20,10.20.1.2,0.0.0.0,127.0.0.1';
  Check(Flow.CurrentLiveURL=URL,'a restored interface recovers the actual ongoing session address');
  Flow.LiveVideo(nil);
  URL:='http://192.168.10.20:21000/next.key~_-/';
  Check(not Flow.Publishing and(Flow.CurrentLiveURL=URL),'stopping returns to the saved next-session preview rather than the old actual port');
  Check(Flow.CopyLiveURL and(Flow.Copied=URL),'stopped sessions may copy their next stable preview');
  NICs.CommaText:='0.0.0.0,127.0.0.1';C:=LoadToolsConfig;C.LiveAccessKey:='';SaveToolsConfig(C);Flow.Reload;
  Check((Flow.CurrentLiveURL='')and(LoadToolsConfig.LiveAccessKey=''),'an unavailable automatic NIC neither invents a stale preview nor generates a needless key');
  C.LiveAddress:='127.0.0.1';SaveToolsConfig(C);Flow.Reload;URL:=Flow.CurrentLiveURL;
  Check((Pos('http://127.0.0.1:21000/',URL)=1)and(LoadToolsConfig.LiveAccessKey<>''),'loopback preview remains an explicit local-only choice');
  Check(not Owner.Visible and not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'all preview fixtures remain hidden and outside the taskbar');
  Check(GetForegroundWindow=Foreground,'preview, copy and mock start-stop preserve the user foreground');
  WriteLn('PASS ',Checks,' live preview/config/mock publisher checks; no listener, stream, desktop capture or clipboard mutation');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 Flow.Free;Owner.Free;NICs.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));
end.
