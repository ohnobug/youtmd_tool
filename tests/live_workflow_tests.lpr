program LiveWorkflowTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,
 LMessages,fpjson,ToolsConfig,AppConfig,DesktopTools,SettingsDialog,ScreenSelector,
 RegionPicker,CaptureIcons,V16Storage,TestWindowIsolation,DesktopServices;
type
 TRouteTools=class(TDesktopTools)
 public Recording,Publishing:Boolean;Hits:array[TGlobalAction]of Integer;
 protected procedure ExecuteGlobalAction(Action:TGlobalAction);override;
  function RecordingActive:Boolean;override;function LivePublisherActive:Boolean;override;
 end;
 TWorkflow=class;
 TCancelSelector=class(TScreenSelector)
 public Host:TWorkflow;function ShowModal:Integer;override;
 end;
 TRegionSelector=class(TScreenSelector)
 public function ShowModal:Integer;override;
 end;
 TWorkflow=class(TDesktopTools)
 public Publishing,Recording:Boolean;Starts,Stops,CopyAttempts,Failures:Integer;Copied:string;
  CaptureObserved:Boolean;procedure Status(Ready:Boolean);
 protected function RecordingActive:Boolean;override;function LivePublisherActive:Boolean;override;
  procedure StartLivePublisher(const Bounds:TRect);override;procedure StopLivePublisher;override;
  procedure WriteLiveClipboard(const Text:string);override;
  procedure GetLiveInterfaces(List:TStrings);override;
  function CreateLivePicker(const Bounds:TRect):TRegionPicker;override;
  function CreateRecordingPicker(const Bounds:TRect):TRegionPicker;override;
  function CreateScreenshotSelector:TScreenSelector;override;
  function CreateRegionSelector(Mode:TSelectMode):TScreenSelector;override;
  function InteractiveSessionWindows:Boolean;override;
 end;
var Count,I,J:Integer;OldBase,Base:string;Owner,Probe:TForm;Routes:TRouteTools;Flow:TWorkflow;
 Config,Saved:TDesktopToolsConfig;Chords:array[0..5]of string;Keys:array[0..5]of UINT;
 Workspace:TClockSettingsForm;StartButton,CopyButton:TButton;FrameCopy,Alpha,MenuButton:TCaptureIconButton;
 Draft:TEdit;R,Before:TRect;Key:Word;O:TJSONObject;
procedure Check(OK:Boolean;const S:string);
begin Inc(Count);if not OK then raise Exception.Create('FAIL '+S);WriteLn('PASS ',S);end;
function LegacyLivePopupExists:Boolean;
var K:Integer;
begin
 Result:=False;for K:=0 to Screen.FormCount-1 do
  if(Screen.Forms[K].ClassType=TForm)and(Screen.Forms[K].Caption='区域直播')then Exit(True);
end;
function Available(K:UINT):Boolean;
begin Result:=RegisterHotKey(Probe.Handle,49003,MOD_CONTROL or MOD_ALT or MOD_SHIFT,K);if Result then UnregisterHotKey(Probe.Handle,49003);end;
procedure TRouteTools.ExecuteGlobalAction(Action:TGlobalAction);begin Inc(Hits[Action]);end;
function TRouteTools.RecordingActive:Boolean;begin Result:=Recording;end;
function TRouteTools.LivePublisherActive:Boolean;begin Result:=Publishing;end;
function TWorkflow.RecordingActive:Boolean;begin Result:=Recording;end;
function TWorkflow.LivePublisherActive:Boolean;begin Result:=Publishing;end;
procedure TWorkflow.GetLiveInterfaces(List:TStrings);
begin List.Clear;List.Add('192.168.10.20');List.Add('0.0.0.0');List.Add('127.0.0.1');end;
procedure TWorkflow.StartLivePublisher(const Bounds:TRect);begin Inc(Starts);Publishing:=True;end;
procedure TWorkflow.StopLivePublisher;begin Inc(Stops);Publishing:=False;end;
procedure TWorkflow.WriteLiveClipboard(const Text:string);
begin Inc(CopyAttempts);if CopyAttempts<=Failures then raise Exception.Create('test clipboard busy');Copied:=Text;end;
function TWorkflow.CreateLivePicker(const Bounds:TRect):TRegionPicker;
begin Result:=TRegionPicker.CreatePicker(Bounds,'开始推流',True);HideTestApplicationWindow;Check(not IsWindowVisible(Result.Handle)and not IsWindowVisible(Result.Toolbar.Handle)and not IsWindowVisible(Result.ResizeGrip.Handle),'live factory creates only hidden preview windows');end;
function TWorkflow.CreateRecordingPicker(const Bounds:TRect):TRegionPicker;
begin Result:=TRegionPicker.CreatePicker(Bounds,'开始录屏',True);HideTestApplicationWindow;Check(not IsWindowVisible(Result.Handle)and not IsWindowVisible(Result.Toolbar.Handle)and not IsWindowVisible(Result.ResizeGrip.Handle),'recording factory creates only hidden preview windows');end;
function TWorkflow.InteractiveSessionWindows:Boolean;begin Result:=False;end;
function TWorkflow.CreateScreenshotSelector:TScreenSelector;
var B:TBitmap;S:TCancelSelector;
begin B:=TBitmap.Create;try B.SetSize(1000,700);S:=TCancelSelector.CreateSelector(smScreenshot,B);S.Host:=Self;Result:=S;finally B.Free;end;end;
function TWorkflow.CreateRegionSelector(Mode:TSelectMode):TScreenSelector;
var B:TBitmap;
begin B:=TBitmap.Create;try B.SetSize(1000,700);Result:=TRegionSelector.CreateSelector(Mode,B);finally B.Free;end;end;
function TRegionSelector.ShowModal:Integer;
begin OnMouseDown(Self,mbLeft,[],100,100);OnMouseMove(Self,[ssLeft],500,400);OnMouseUp(Self,mbLeft,[],500,400);Result:=ModalResult;end;
function TCancelSelector.ShowModal:Integer;
var K:Word;
begin
 Host.CaptureObserved:=(Host.LivePicker<>nil)and Host.LivePicker.InputSuspended and(Host.RecordPicker<>nil)and Host.RecordPicker.InputSuspended;
 Check(Assigned(OnShow),'capture wires shown event to keep ongoing frame surfaces above selector');if Assigned(OnShow)then OnShow(Self);
 Check((Host.LivePicker.Perform(WM_NCHITTEST,0,0)=HTTRANSPARENT)and(Host.LivePicker.Toolbar.Perform(WM_NCHITTEST,0,0)=HTTRANSPARENT),'suspended live frame and toolbar pass pointer input to screenshot selection');
 K:=VK_ESCAPE;Host.LivePicker.OnKeyDown(Host.LivePicker,K,[]);Check(K=0,'live frame consumes suspended key without stop');
 K:=VK_ESCAPE;OnKeyDown(Self,K,[]);Check(K=0,'screenshot cancellation consumes Escape');Result:=ModalResult;
end;
procedure TWorkflow.Status(Ready:Boolean);
var Info:TJSONObject;URLs:TJSONArray;
begin Info:=TJSONObject.Create;try URLs:=TJSONArray.Create;Info.Add('urls',URLs);if Ready then begin URLs.Add('http://192.168.10.20:8765/view/fixture');URLs.Add('http://127.0.0.1:8765/view/fixture');URLs.Add('http://192.168.10.20:8765/view/fixture');end;Info.Add('viewers',2);Info.Add('maxViewers',10);ApplyLiveStatus(2,Info);finally Info.Free;end;end;
function FindButton(Owner:TComponent;const Caption:string):TButton;
var K:Integer;
begin Result:=nil;for K:=0 to Owner.ComponentCount-1 do if(Owner.Components[K]is TButton)and(TButton(Owner.Components[K]).Caption=Caption)then Exit(TButton(Owner.Components[K]));end;
function FrameButton(P:TRegionPicker;Kind,Tag:Integer):TCaptureIconButton;
var K:Integer;
begin Result:=nil;for K:=0 to P.Toolbar.ComponentCount-1 do if P.Toolbar.Components[K]is TCaptureIconButton then begin Result:=TCaptureIconButton(P.Toolbar.Components[K]);if(Result.Kind=Kind)and(Result.Tag=Tag)then Exit;end;Result:=nil;end;
procedure OpenMenuOffscreen(B:TCaptureIconButton;P:TRegionPicker);
var Area,Overlap:TRect;K:Integer;
begin
 // Keep the real menu HWND inside the isolated host as well as offscreen;
 // LCL popup positioning can otherwise clamp a top-level menu back onscreen.
 P.MenuCanvas.ParentWindow:=HWND(InitializeTestDesktopServices);
 B.Click;P.MenuCanvas.SetBounds(0,0,P.MenuCanvas.Width,P.MenuCanvas.Height);
 GetWindowRect(P.MenuCanvas.Handle,Area);
 for K:=0 to Screen.MonitorCount-1 do if IntersectRect(Overlap,Area,Screen.Monitors[K].BoundsRect)then raise Exception.Create('Menu fixture intersects a visible monitor');
 SetWindowLongPtrW(P.MenuCanvas.Handle,GWL_EXSTYLE,GetWindowLongPtrW(P.MenuCanvas.Handle,GWL_EXSTYLE)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
 P.MenuCanvas.Show;HideTestApplicationWindow;
 GetWindowRect(P.MenuCanvas.Handle,Area);
 for K:=0 to Screen.MonitorCount-1 do if IntersectRect(Overlap,Area,Screen.Monitors[K].BoundsRect)then raise Exception.Create('Shown menu fixture intersects a visible monitor');
 Check((GetParent(P.MenuCanvas.Handle)=HWND(InitializeTestDesktopServices))and TestApplicationWindowIsolated,'real visible menu remains inside the isolated offscreen host');
end;
begin
 try
  Application.Initialize;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\live-frame-fix\workflow-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
  InitializeTestDesktopServices;HideTestApplicationWindow;
  Owner:=TForm.CreateNew(nil);Probe:=TForm.CreateNew(nil);Routes:=nil;Flow:=nil;
  try
   Owner.ShowInTaskbar:=stNever;Probe.ShowInTaskbar:=stNever;Owner.HandleNeeded;Probe.HandleNeeded;
   J:=0;for I:=VK_F13 to VK_F24 do if Available(I)then begin Keys[J]:=I;Chords[J]:='Ctrl+Alt+Shift+F'+IntToStr(I-VK_F1+1);Inc(J);if J=6 then Break;end;Check(J=6,'six isolated global test chords are free');
   Config:=LoadToolsConfig;Config.ScreenshotKey:=Chords[0];Config.RecordKey:=Chords[1];Config.LiveKey:=Chords[2];Config.RecordStopKey:=Chords[3];Config.RecordPauseKey:=Chords[4];Config.LiveStopKey:=Chords[5];Config.ScreenshotDir:=Base+'\shots';Config.RecordDir:=Base+'\records';SaveToolsConfig(Config);
   Routes:=TRouteTools.Create(Owner,nil);Check(Routes.RegisterKeys='','separate start stop pause bindings register');
   Routes.HandleHotkey(HK_RECORD_STOP);Routes.HandleHotkey(HK_LIVE_STOP);Routes.HandleHotkey(HK_RECORD_PAUSE);Check((Routes.Hits[gaRecordStart]=0)and(Routes.Hits[gaLiveStart]=0)and(Routes.Hits[gaRecordPause]=0),'stop and pause keys do not start idle sessions');
   Routes.HandleHotkey(HK_RECORD);Routes.HandleHotkey(HK_LIVE);Check((Routes.Hits[gaRecordStart]=1)and(Routes.Hits[gaLiveStart]=1),'start keys route to their own actions');
   Routes.Recording:=True;Routes.Publishing:=True;Routes.HandleHotkey(HK_RECORD);Routes.HandleHotkey(HK_LIVE);Check((Routes.Hits[gaRecordStop]=0)and(Routes.Hits[gaLiveStop]=0),'distinct start keys never stop active sessions');
   Routes.HandleHotkey(HK_RECORD_STOP);Routes.HandleHotkey(HK_LIVE_STOP);Routes.HandleHotkey(HK_RECORD_PAUSE);Check((Routes.Hits[gaRecordStop]=1)and(Routes.Hits[gaLiveStop]=1)and(Routes.Hits[gaRecordPause]=1),'distinct stop and pause keys route active sessions');
   Config.RecordStopKey:=Config.RecordKey;Config.LiveStopKey:=Config.LiveKey;SaveToolsConfig(Config);Routes.Reload;Check(Routes.RegisterKeys='','same-function duplicate chord registers only once');
   Routes.HandleHotkey(HK_RECORD);Routes.HandleHotkey(HK_LIVE);Check((Routes.Hits[gaRecordStop]=2)and(Routes.Hits[gaLiveStop]=2),'shared start stop chord stops when active');
   Routes.Recording:=False;Routes.Publishing:=False;Routes.HandleHotkey(HK_RECORD);Routes.HandleHotkey(HK_LIVE);Check((Routes.Hits[gaRecordStart]=2)and(Routes.Hits[gaLiveStart]=2),'shared start stop chord starts when idle');
   Routes.HandleHotkey(HK_RECORD_STOP);Routes.HandleHotkey(HK_LIVE_STOP);Check((Routes.Hits[gaRecordStart]=2)and(Routes.Hits[gaLiveStart]=2),'deduplicated unused IDs cannot trigger actions');
   Routes.Free;Routes:=nil;
   for I:=0 to 5 do Check(Available(Keys[I]),'test routing cleanup releases chord '+IntToStr(I));
   Config.LiveAddress:='192.168.10.20';SaveToolsConfig(Config);
   Flow:=TWorkflow.Create(Owner,nil);Check(not LegacyLivePopupExists,'no redundant live control popup is created');Workspace:=Flow.SettingsWorkspace;Workspace.SelectToolPage(4);StartButton:=FindButton(Workspace,'开始直播');CopyButton:=FindButton(Workspace,'复制');
   Check((StartButton<>nil)and(CopyButton<>nil),'live page exposes actual start and copy controls');Check(CopyButton.Enabled and(Flow.CurrentLiveURL<>''),'idle live page copy exposes a stable preview without starting publication');
   Draft:=nil;for I:=0 to Workspace.ComponentCount-1 do if(Workspace.Components[I]is TEdit)and(TEdit(Workspace.Components[I]).Text=Config.ScreenshotDir)then Draft:=TEdit(Workspace.Components[I]);Check(Draft<>nil,'unrelated screenshot directory draft exists');Draft.Text:=Base+'\unsaved-other-page';
   StartButton.Click;Check((Flow.LivePicker<>nil)and(Flow.Starts=0),'settings start opens real prepared frame without pretending publisher is running');Check(StartButton.Caption='显示直播框','settings reflects prepared frame state');Saved:=LoadToolsConfig;Check(Saved.ScreenshotDir=Config.ScreenshotDir,'live-specific save does not commit unrelated page draft');
   FrameCopy:=FrameButton(Flow.LivePicker,-1,20);Check((FrameCopy<>nil)and(FrameCopy.Caption='复制直播地址')and FrameCopy.Enabled,'prepared frame exposes the same stable preview copy command before publication');
   Before:=Flow.LivePicker.Region;Flow.LivePicker.Start;Check((Flow.Starts=1)and Flow.LivePicker.Active,'frame start invokes publisher adapter and enters starting state');Check((StartButton.Caption='停止直播')and not CopyButton.Enabled,'starting state offers real stop but no premature copy');
   Check(not LegacyLivePopupExists,'starting a stream keeps controls on the frame and settings page');
   Flow.Status(False);Check((Flow.CurrentLiveURL='')and not FrameCopy.Enabled and not CopyButton.Enabled,'empty readiness event cannot enable address copying');
   Flow.Status(True);Check((Flow.CurrentLiveURL='http://192.168.10.20:8765/view/fixture')and FrameCopy.Enabled and CopyButton.Enabled,'publisher URL event selects valid address and enables both copy controls');
   Flow.Failures:=2;Check(Flow.CopyLiveURL and(Flow.CopyAttempts=3)and(Flow.Copied=Flow.CurrentLiveURL),'copy retries busy mock clipboard and writes exact ready URL');Flow.Failures:=0;FrameCopy.Click;Check(Flow.CopyAttempts=4,'frame copy button routes to the same clipboard adapter');CopyButton.Click;Check(Flow.CopyAttempts=5,'live settings copy button routes to the same clipboard adapter');
   Flow.RecordVideo(nil);Check(Flow.RecordPicker<>nil,'recording prepares its default frame without mandatory selection');Flow.Recording:=True;Flow.RecordPicker.UpdateSession('录制中','暂停',True,True);
   Key:=VK_ESCAPE;Flow.LivePicker.OnKeyDown(Flow.LivePicker,Key,[]);Check((Key=0)and(Flow.Stops=0)and Flow.Publishing,'Escape on active live frame never stops publisher');
   Flow.Capture(nil);Check(Flow.CaptureObserved,'capture suspends both frame key owners during synthetic screenshot');Check(Flow.Publishing and Flow.LivePicker.Active and Flow.RecordPicker.Active,'screenshot cancellation preserves live and recording session state');Check(EqualRect(Flow.LivePicker.Region,Before),'screenshot does not change active live rectangle');Check(not Flow.LivePicker.InputSuspended and not Flow.RecordPicker.InputSuspended,'capture finally restores both frame input owners');
   Alpha:=FrameButton(Flow.LivePicker,20,2);MenuButton:=FrameButton(Flow.LivePicker,17,0);Check((Alpha<>nil)and(MenuButton<>nil),'V5 menu triggers exist');
   OpenMenuOffscreen(Alpha,Flow.LivePicker);Check(Flow.LivePicker.MenuCanvas.Visible,'opacity menu opens in isolated offscreen surface');Alpha.Click;Check(not Flow.LivePicker.MenuCanvas.Visible,'same menu trigger toggles menu closed');
   OpenMenuOffscreen(Alpha,Flow.LivePicker);Application.NotifyUserInputHandler(CopyButton,LM_LBUTTONDOWN);Check(not Flow.LivePicker.MenuCanvas.Visible,'application outside click dismisses opacity menu');
   OpenMenuOffscreen(MenuButton,Flow.LivePicker);Key:=VK_ESCAPE;Flow.LivePicker.OnKeyDown(Flow.LivePicker,Key,[]);Check((Key=0)and not Flow.LivePicker.MenuCanvas.Visible and Flow.Publishing,'Escape closes menu without stopping active stream');
   OpenMenuOffscreen(Alpha,Flow.LivePicker);Workspace.SelectToolPage(3);Check(not Flow.LivePicker.MenuCanvas.Visible,'workspace page navigation dismisses frame menu');Workspace.SelectToolPage(4);
   OpenMenuOffscreen(Alpha,Flow.LivePicker);FrameCopy.Click;Check(not Flow.LivePicker.MenuCanvas.Visible,'toolbar action dismisses menu before dispatch');
   OpenMenuOffscreen(Alpha,Flow.LivePicker);Flow.LivePicker.MenuCanvas.Perform(WM_CANCELMODE,0,0);Check(not Flow.LivePicker.MenuCanvas.Visible,'Windows cancel mode closes menu without touching publisher');
   Flow.Failures:=Flow.CopyAttempts+4;I:=Flow.CopyAttempts;Check(not Flow.CopyLiveURL and(Flow.CopyAttempts=I+4),'permanently busy clipboard reports failure after bounded retries');Flow.Failures:=0;
   StartButton.Click;Check((Flow.Stops=1)and not Flow.Publishing and(Flow.CurrentLiveURL<>'')and CopyButton.Enabled and FrameCopy.Enabled,'explicit settings stop restores a copyable next-session preview without restarting publication');
   I:=Flow.CopyAttempts;Check(Flow.CopyLiveURL and(Flow.CopyAttempts=I+1)and(Flow.Copied=Flow.CurrentLiveURL),'stopped session copies the stable upcoming preview through the mock clipboard');
   R:=FitFrameToArea(Types.Rect(-9999,-9999,-9359,-9639),Types.Rect(-1920,0,0,1080),640,360);Check((R.Left=-1920)and(R.Top=0)and(R.Right=-1280),'remembered region clamps correctly to negative monitor coordinates');
   R:=FitFrameToArea(Types.Rect(0,0,0,0),Types.Rect(0,0,1920,1080),640,360);Check((R.Right-R.Left=640)and(R.Bottom-R.Top=360),'first live frame uses useful default dimensions');
   Flow.LivePicker.SetRegion(Types.Rect(220,160,860,520));Flow.Free;Flow:=nil;O:=LoadState('live-frame');try Check((O.Get('left',-1)=220)and(O.Get('top',-1)=160)and(O.Get('width',0)=640)and(O.Get('height',0)=360),'live region persists all four geometry fields on discrete close');finally O.Free;end;
   R:=InitialLiveFrameRegion;Check((R.Right-R.Left=640)and(R.Bottom-R.Top=360),'next live preparation restores remembered dimensions');
   WriteLn('PASS ',Count,' live workflow and global routing checks (mock publisher, synthetic screen, mock clipboard)');
  finally Flow.Free;Routes.Free;Probe.Free;Owner.Free;StopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(OldBase));end;
 except on E:Exception do begin WriteLn(E.Message);Halt(1);end;end;
end.
