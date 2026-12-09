program RecordingWorkspaceVisibilityTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,Menus,
 SettingsDialog,AppConfig,ToolsConfig,RegionPicker,RecordOverlay,CaptureIcons,
 TestWindowIsolation;
type
 TQuietFrame=class(TRegionPicker)
 protected function PointerPosition:TPoint;override;function PointerButtonsDown:Boolean;override;
 end;
 TDriver=class
 public Starts,Stops,Cancels:Integer;
  procedure Started(Sender:TObject;const Bounds:TRect);
  procedure Action(Sender:TObject;Command:TRegionCommand);
  procedure Cancelled(Sender:TObject);
  procedure Closed(Sender:TObject;var CloseAction:TCloseAction);
 end;
var Main:TForm;Workspace:TClockSettingsForm;Frame:TQuietFrame;Driver:TDriver;
 Base,Previous:string;Config:TDesktopToolsConfig;Checks,ActivationRequests,I:Integer;
 MessageHook,ActivationHook:HHOOK;Origin:TPoint;Before:TRect;OldWorkspace:HWND;
 Drawing:TRecordOverlay;Pixel:DWORD;StartedRequests:Integer;
const NativeProcName='OWC.RecordWorkspaceIsolation.NativeProc';
function TQuietFrame.PointerPosition:TPoint;begin Result:=Types.Point(-100000,-100000);end;
function TQuietFrame.PointerButtonsDown:Boolean;begin Result:=False;end;
procedure TDriver.Started(Sender:TObject;const Bounds:TRect);begin Inc(Starts);end;
procedure TDriver.Action(Sender:TObject;Command:TRegionCommand);begin if Command=rcStop then Inc(Stops);end;
procedure TDriver.Cancelled(Sender:TObject);begin Inc(Cancels);end;
procedure TDriver.Closed(Sender:TObject;var CloseAction:TCloseAction);begin Workspace:=nil;CloseAction:=caFree;end;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
function OwnForm(W:HWND):Boolean;begin Result:=FindControl(W)is TCustomForm;end;
function FixtureProc(W:HWND;M:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Old:WNDPROC;P:PWindowPos;
begin
 if M=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(LP);P^.x:=Origin.X;P^.y:=Origin.Y;P^.flags:=P^.flags and not SWP_NOMOVE;end;
 Old:=WNDPROC(GetPropW(W,NativeProcName));Result:=CallWindowProcW(Old,W,M,WP,LP);
 if M=WM_NCDESTROY then RemovePropW(W,NativeProcName);
end;
function OwnMessages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;Old:Pointer;P:PWindowPos;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);if OwnForm(M^.hwnd)then begin
  if GetPropW(M^.hwnd,NativeProcName)=0 then begin
   Old:=Pointer(GetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC));SetPropW(M^.hwnd,NativeProcName,THandle(Old));
   SetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC,PtrInt(@FixtureProc));
  end;
  if M^.message=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(M^.lParam);P^.x:=Origin.X;P^.y:=Origin.Y;P^.flags:=P^.flags and not SWP_NOMOVE;end;
 end;end;
 Result:=CallNextHookEx(MessageHook,Code,WP,LP);
end;
function NoActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin
 if(Code=HCBT_ACTIVATE)and OwnForm(HWND(WP))then begin Inc(ActivationRequests);Exit(1);end;
 Result:=CallNextHookEx(ActivationHook,Code,WP,LP);
end;
procedure Pump(Milliseconds:Integer);
var At:QWord;
begin At:=GetTickCount64;repeat Application.ProcessMessages;Sleep(1);until GetTickCount64-At>=QWord(Milliseconds);HideTestApplicationWindow;end;
function Item(Root:TMenuItem;Tag:Integer):TMenuItem;
var N:Integer;Found:TMenuItem;
begin Result:=nil;for N:=0 to Root.Count-1 do begin if Root[N].Tag=Tag then Exit(Root[N]);Found:=Item(Root[N],Tag);if Found<>nil then Exit(Found);end;end;
procedure SessionTicks(const Caption:string);
var N:Integer;
begin
 for N:=1 to 30 do Frame.UpdateSession('录制中 '+Format('%.2d:%.2d',[N div 60,N mod 60]),Caption,True,True);
 Pump(30);
end;
procedure StateSurvives(const Detail:string);
var R,Overlap:TRect;N:Integer;
begin
 Check(Frame.Active and EqualRect(Frame.Region,Before),Detail+' preserves active recording and the exact ROI');
 Check((Driver.Starts=1)and(Driver.Stops=0)and(Driver.Cancels=0),Detail+' dispatches no restart, stop or cancel');
 Check(IsWindowVisible(Frame.Handle)and not IsIconic(Frame.Handle),Detail+' leaves the real capture outline visible');
 Check((GetWindowLongPtrW(Frame.Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0,Detail+' keeps the capture outline system topmost');
 GetWindowRect(Frame.Handle,R);for N:=0 to Screen.MonitorCount-1 do
  Check(not IntersectRect(Overlap,R,Screen.Monitors[N].BoundsRect),Detail+' fixture remains wholly outside monitor '+IntToStr(N));
 if Drawing<>nil then Check((Frame.Overlay=Drawing)and(Drawing.PixelAt(2,2)=Pixel),Detail+' retains the same annotation canvas and pixels');
end;
function DisplayedElapsed(const Text:string):Boolean;
var N:Integer;
begin
 Result:=False;for N:=0 to Frame.Toolbar.ControlCount-1 do if Frame.Toolbar.Controls[N]is TCaptureIconButton then
  if TCaptureIconButton(Frame.Toolbar.Controls[N]).Caption=Text then Exit(True);
end;
begin
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\recording-workspace-fix\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));
 ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 Main:=nil;Workspace:=nil;Frame:=nil;Driver:=TDriver.Create;
 try
  try
   Application.Initialize;Application.ShowMainForm:=False;Application.MainFormOnTaskBar:=True;
   InitializeTestDesktopServices;HideTestApplicationWindow;
   Config:=LoadToolsConfig;Config.RecordDir:=Base+'\recordings';Config.ScreenshotDir:=Base+'\screenshots';
   ForceDirectories(Config.RecordDir);ForceDirectories(Config.ScreenshotDir);SaveToolsConfig(Config);
   Origin:=Types.Point(24000,24000);for I:=0 to Screen.MonitorCount-1 do begin
    if Origin.X<Screen.Monitors[I].BoundsRect.Right+8192 then Origin.X:=Screen.Monitors[I].BoundsRect.Right+8192;
    if Origin.Y<Screen.Monitors[I].BoundsRect.Bottom+8192 then Origin.Y:=Screen.Monitors[I].BoundsRect.Bottom+8192;
   end;
   MessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@OwnMessages,0,GetCurrentThreadID);
   ActivationHook:=SetWindowsHookExW(WH_CBT,@NoActivation,0,GetCurrentThreadID);
   Check((MessageHook<>0)and(ActivationHook<>0),'own-thread isolation enforces offscreen native windows and blocks foreground activation');
   Application.CreateForm(TForm,Main);Main.ShowInTaskbar:=stNever;Main.HandleNeeded;
   Workspace:=TClockSettingsForm.CreateSettings(nil,LoadConfig);Workspace.Position:=poDesigned;Workspace.ShowInTaskbar:=stNever;
   Workspace.SetBounds(Origin.X,Origin.Y,Workspace.Width,Workspace.Height);Workspace.OnClose:=@Driver.Closed;
   Workspace.HandleNeeded;SetWindowLongPtrW(Workspace.Handle,GWL_EXSTYLE,
    (GetWindowLongPtrW(Workspace.Handle,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
   Workspace.Visible:=True;ShowWindow(Workspace.Handle,SW_SHOWNOACTIVATE);Pump(50);
   Frame:=TQuietFrame.CreatePicker(Types.Rect(100,100,740,460),'开始录屏',False);
   Frame.OnStart:=@Driver.Started;Frame.OnAction:=@Driver.Action;Frame.OnCancel:=@Driver.Cancelled;
   ActivationRequests:=0;Frame.ShowPicker;StartedRequests:=ActivationRequests;
   Check(Frame.FormStyle=fsSystemStayOnTop,'recording uses system topmost rather than application-scoped topmost');
   Check(GetWindow(Frame.Handle,GW_OWNER)=0,'recording outline has no workspace or application owner');
   WriteLn('INITIAL_FRAME_ACTIVATION_REQUESTS=',StartedRequests);Flush(Output);
   Frame.Start;Frame.UpdateSession('录制中 00:00','暂停',True,True);Before:=Frame.Region;
   Frame.Hide;StateSurvives('unexpected LCL hide during recording');
   ShowWindow(Frame.Handle,SW_HIDE);StateSurvives('unexpected native hide during recording');
   SendMessageW(Frame.Handle,WM_SYSCOMMAND,SC_MINIMIZE,0);StateSurvives('native minimize request for capture outline');
   ShowOwnedPopups(Workspace.Handle,False);ShowOwnedPopups(Application.Handle,False);
   StateSurvives('native workspace and application popup hiding before recorder polling');
   ActivationRequests:=0;SetWindowPos(Frame.Handle,HWND_NOTOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);Pump(140);
   StateSurvives('automatic recovery from native topmost loss');
   Check(ActivationRequests=0,'visibility repair never activates capture UI or restores settings');
   ActivationRequests:=0;SessionTicks('暂停');WriteLn('POLL_ACTIVATION_REQUESTS=',ActivationRequests);Flush(Output);
   Check(ActivationRequests=0,'steady recording status polling makes zero native activation or foreground requests');
   Check(StartedRequests=0,'first capture-frame presentation also makes zero activation requests');
   Check(DisplayedElapsed('00:30'),'status polling continues to advance the recording elapsed display');
   Check(GetWindow(Frame.Toolbar.Handle,GW_OWNER)=Frame.Handle,'recording toolbar is owned only by its capture outline');
   Item(Frame.PopupMenu.Items,31).Click;Drawing:=Frame.Overlay;Pixel:=Drawing.PixelAt(2,2);
   Check(IsWindowVisible(Drawing.Handle)and IsWindowVisible(Drawing.Tools.Handle),'actual annotation canvas and palette remain available during recording');
   ActivationRequests:=0;Frame.UpdateSession('录制中 100:00','暂停',True,True);Pump(20);
   Check(DisplayedElapsed('100:00')and(ActivationRequests=0),'elapsed-width layout changes preserve drawing tools without activating them');
   SendMessageW(TButton(Workspace.FindComponent('WindowMinimize')).Handle,BM_CLICK,0,0);Pump(20);
   Check(Workspace.Visible and IsIconic(Workspace.Handle)and(Workspace.WindowState=wsMinimized),'the real titlebar minus action minimizes the active workspace');
   StateSurvives('immediate workspace minimize before recorder status polling');
   ActivationRequests:=0;SessionTicks('暂停');
   Check(IsIconic(Workspace.Handle)and(Workspace.WindowState=wsMinimized),'recording polling leaves the settings window minimized');
   Check(ActivationRequests=0,'minimized workspace receives no repeated recording-toolbar activation');StateSurvives('titlebar minimize');
   ShowWindow(Workspace.Handle,SW_SHOWNOACTIVATE);Pump(20);
   Check(IsWindowVisible(Workspace.Handle)and not IsIconic(Workspace.Handle),'a native taskbar-style restore can show the settings window normally');
   Frame.UpdateSession('已暂停 00:31','继续',True,True);SendMessageW(Workspace.Handle,WM_SYSCOMMAND,SC_MINIMIZE,0);Pump(20);
   Check(IsIconic(Workspace.Handle),'native/taskbar minimize also works while recording is paused');
   StateSurvives('immediate paused workspace minimize before recorder status polling');
   ActivationRequests:=0;SessionTicks('继续');Check(IsIconic(Workspace.Handle)and(ActivationRequests=0),'paused recording polling respects native/taskbar minimization');StateSurvives('paused taskbar minimize');
   Workspace.ShowRestored;Pump(20);OldWorkspace:=Workspace.Handle;
   SendMessageW(TButton(Workspace.FindComponent('WindowClose')).Handle,BM_CLICK,0,0);Pump(70);
   Check((Workspace=nil)and not IsWindow(OldWorkspace),'the real titlebar close releases only the settings window');
   StateSurvives('immediate workspace close before recorder status polling');
   ActivationRequests:=0;SessionTicks('暂停');Check(ActivationRequests=0,'recording polling does not reopen a closed settings window');StateSurvives('titlebar close');
   Item(Frame.PopupMenu.Items,34).Click;Check(not IsWindowVisible(Frame.Toolbar.Handle),'manual hide still hides only the capture toolbar');
   SessionTicks('暂停');Check(not IsWindowVisible(Frame.Toolbar.Handle),'status polling does not revive a manually hidden toolbar');StateSurvives('manual toolbar hide');
   Frame.HidePicker;Check(not IsWindowVisible(Frame.Handle),'explicit recording teardown can still hide its own frame');
   Check(TestApplicationWindowIsolated,'fixture application proxy has no taskbar eligibility');
   WriteLn('PASS ',Checks,' recording/workspace visibility and no-activation checks; no actual capture or user configuration');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally
  Frame.Free;Workspace.Free;Main.Free;Driver.Free;
  if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);
  if MessageHook<>0 then UnhookWindowsHookEx(MessageHook);
  StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));
 end;
end.
