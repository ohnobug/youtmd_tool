program LiveFrameVisibilityTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,Menus,LMessages,
 ExtCtrls,fpjson,RegionPicker,V16Storage,TestWindowIsolation;
type
 TFrame=class(TRegionPicker)
 public Tick:QWord;PointerAt:TPoint;
  procedure CheckHeader;
 protected function PointerPosition:TPoint;override;
  function PointerButtonsDown:Boolean;override;
  function InteractionTick:QWord;override;
 end;
 TDriver=class
 public Stops,Cancels:Integer;
  procedure Action(Sender:TObject;Command:TRegionCommand);
  procedure Cancelled(Sender:TObject);
 end;
var Frame,Recording:TFrame;Main:TForm;Previous,Base:string;Checks,I,NativePositions:Integer;
 MessageHook,ActivationHook:HHOOK;Origin:TPoint;Foreground:HWND;O:TJSONObject;ActivationRequests:Integer;
 Driver:TDriver;ForcedActivationRequests,BeforeForced:Integer;ForegroundPID:DWORD;
const ProcName='OWC.LiveFrameIsolation.NativeProc';
function TFrame.PointerPosition:TPoint;begin Result:=PointerAt;end;
function TFrame.PointerButtonsDown:Boolean;begin Result:=False;end;
function TFrame.InteractionTick:QWord;begin Result:=Tick;end;
procedure TFrame.CheckHeader;begin CheckLiveAutoHide;end;
procedure TDriver.Action(Sender:TObject;Command:TRegionCommand);
begin if Command=rcStop then Inc(Stops);end;
procedure TDriver.Cancelled(Sender:TObject);begin Inc(Cancels);end;
function OwnForm(W:HWND):Boolean;
var C:TWinControl;
begin C:=FindControl(W);Result:=C is TCustomForm;end;
function FixtureProc(W:HWND;M:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Old:WNDPROC;P:PWindowPos;
begin
 if M=WM_WINDOWPOSCHANGING then begin
  P:=PWindowPos(LP);P^.x:=Origin.X;P^.y:=Origin.Y;P^.flags:=P^.flags and not SWP_NOMOVE;Inc(NativePositions);
 end;
 Old:=WNDPROC(GetPropW(W,ProcName));Result:=CallWindowProcW(Old,W,M,WP,LP);
 if M=WM_NCDESTROY then RemovePropW(W,ProcName);
end;
function OwnMessages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;Old:Pointer;P:PWindowPos;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);if OwnForm(M^.hwnd)then begin
  if GetPropW(M^.hwnd,ProcName)=0 then begin
   Old:=Pointer(GetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC));
   SetPropW(M^.hwnd,ProcName,THandle(Old));SetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC,PtrInt(@FixtureProc));
  end;
  if M^.message=WM_WINDOWPOSCHANGING then begin
   P:=PWindowPos(M^.lParam);P^.x:=Origin.X;P^.y:=Origin.Y;P^.flags:=P^.flags and not SWP_NOMOVE;
  end;
 end;end;
 Result:=CallNextHookEx(MessageHook,Code,WP,LP);
end;
function NoActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if(Code=HCBT_ACTIVATE)and OwnForm(HWND(WP))then begin
 if(Main=nil)or not Main.HandleAllocated or(HWND(WP)<>Main.Handle)then Inc(ActivationRequests);
 WriteLn('ACTIVATE ',FindControl(HWND(WP)).ClassName,' ',HWND(WP));Flush(Output);
 Exit(1);
end;Result:=CallNextHookEx(ActivationHook,Code,WP,LP);end;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
function Topmost(F:TForm):Boolean;
begin Result:=(GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0;end;
function Above(A,B:HWND):Boolean;
var J:Integer;
begin Result:=False;for J:=0 to 2047 do begin A:=GetWindow(A,GW_HWNDNEXT);if A=0 then Exit;if A=B then Exit(True);end;end;
function Item(Root:TMenuItem;Tag:Integer):TMenuItem;
var J:Integer;M:TMenuItem;
begin Result:=nil;for J:=0 to Root.Count-1 do begin if Root[J].Tag=Tag then Exit(Root[J]);M:=Item(Root[J],Tag);if M<>nil then Exit(M);end;end;
procedure Outline(const Detail:string);
var R,Overlap:TRect;J:Integer;
begin
 Check(IsWindowVisible(Frame.Handle)and not IsIconic(Frame.Handle)and Topmost(Frame),Detail);
 GetWindowRect(Frame.Handle,R);Check((R.Right>R.Left)and(R.Bottom>R.Top),'outline retains nonzero physical dimensions');
 for J:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Overlap,R,Screen.Monitors[J].BoundsRect),'fixture outline never intersects monitor '+IntToStr(J));
end;
procedure Pump(Milliseconds:Integer);
var UntilAt:QWord;
begin UntilAt:=GetTickCount64+QWord(Milliseconds);repeat Application.ProcessMessages;Sleep(1);until GetTickCount64>=UntilAt;HideTestApplicationWindow;end;
procedure EscapeDrawing(FromHeader,ExpectedActive:Boolean);
var Key:Word;Place,State:string;
begin
 if FromHeader then Place:='header'else Place:='frame';
 if ExpectedActive then State:='running'else State:='prepared';
 Item(Frame.PopupMenu.Items,31).Click;
 Check(Frame.Overlay.Tools.Visible,'drawing palette is actually open for '+State+' '+Place+' Escape');
 Key:=VK_ESCAPE;
 if FromHeader then Frame.Toolbar.OnKeyDown(Frame.Toolbar,Key,[])
 else Frame.OnKeyDown(Frame,Key,[]);
 Check((Key=0)and not Frame.Overlay.Tools.Visible,'Escape from '+State+' '+Place+' consumes the key and closes drawing only');
 Check((Frame.Active=ExpectedActive)and IsWindowVisible(Frame.Handle),'Escape from '+State+' '+Place+' preserves the session and native outline');
 Check((Driver.Stops=0)and(Driver.Cancels=0),'Escape from '+State+' '+Place+' never dispatches stop or cancel');
end;
begin
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\live-persistent-frame\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));
 ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 Frame:=nil;Recording:=nil;Main:=nil;Driver:=TDriver.Create;
 try
  try
   Application.Initialize;Application.ShowMainForm:=False;Application.MainFormOnTaskBar:=True;
   InitializeTestDesktopServices;HideTestApplicationWindow;Foreground:=GetForegroundWindow;
   Origin:=Types.Point(24000,24000);
   for I:=0 to Screen.MonitorCount-1 do begin
    if Origin.X<Screen.Monitors[I].BoundsRect.Right+8192 then Origin.X:=Screen.Monitors[I].BoundsRect.Right+8192;
    if Origin.Y<Screen.Monitors[I].BoundsRect.Bottom+8192 then Origin.Y:=Screen.Monitors[I].BoundsRect.Bottom+8192;
   end;
   MessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@OwnMessages,0,GetCurrentThreadID);
   ActivationHook:=SetWindowsHookExW(WH_CBT,@NoActivation,0,GetCurrentThreadID);
   Check((MessageHook<>0)and(ActivationHook<>0),'own-thread hooks prevent activation and enforce offscreen native bounds');
   Application.CreateForm(TForm,Main);Main.ShowInTaskbar:=stNever;Main.Show;Main.Hide;HideTestApplicationWindow;
   O:=TJSONObject.Create;try O.Add('topmost',False);SaveState('live-frame',O);SaveState('recording-frame',O);finally O.Free;end;
   Frame:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始推流',False);Frame.Tick:=1000;Frame.PointerAt:=Types.Point(-100000,-100000);
   Frame.OnAction:=@Driver.Action;Frame.OnCancel:=@Driver.Cancelled;
   Check((Frame.FormStyle=fsSystemStayOnTop)and(Frame.Toolbar.FormStyle=fsSystemStayOnTop)and(Frame.ResizeGrip.FormStyle=fsSystemStayOnTop),'live frame and accessories ignore legacy topmost=false and use system-wide topmost');
   ActivationRequests:=0;Frame.ShowPicker;Pump(20);Outline('prepared live outline is natively visible and topmost');
   WriteLn('INITIAL_SHOW_ACTIVATION_REQUESTS=',ActivationRequests);ActivationRequests:=0;
   Check(IsWindowVisible(Frame.Toolbar.Handle)and Topmost(Frame.Toolbar),'prepared live toolbar is natively visible and topmost');
   Frame.PopupMenu.OnPopup(Frame.PopupMenu);
   Check(Item(Frame.PopupMenu.Items,12).Checked and not Item(Frame.PopupMenu.Items,12).Enabled,'live topmost menu is visibly checked and cannot be disabled');
   Item(Frame.PopupMenu.Items,12).Click;Check(Frame.FormStyle=fsSystemStayOnTop,'direct menu dispatch cannot demote the live frame');
   Application.RemoveStayOnTop(False);try Outline('LCL application deactivation does not demote the live outline');finally Application.RestoreStayOnTop(False);end;
   Frame.Hide;Outline('unintentional LCL Hide does not remove an active live outline');
   ShowWindow(Frame.Handle,SW_HIDE);Outline('unintentional native hide cannot remove the live outline');
   SendMessage(Frame.Handle,WM_SYSCOMMAND,SC_MINIMIZE,0);Outline('native minimize command is refused for the live outline');
   SendMessage(Frame.Toolbar.Handle,WM_SYSCOMMAND,SC_MINIMIZE,0);
   Check(not IsIconic(Frame.Toolbar.Handle),'live toolbar refuses a native minimize command');
   // Windows itself may request activation while forcibly minimizing a tool
   // window. Count that injected action separately from our recovery path.
   BeforeForced:=ActivationRequests;ShowWindow(Frame.Handle,SW_SHOWMINNOACTIVE);
   ForcedActivationRequests:=ActivationRequests-BeforeForced;
   BeforeForced:=ActivationRequests;Frame.EnsureLiveWindowOrder;
   Check(ActivationRequests=BeforeForced,'repairing externally forced minimization requests no activation');
   Outline('direct nonactivating native minimization is repaired without replacing the frame');
   SetWindowPos(Frame.Handle,HWND_NOTOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
   Check(not Topmost(Frame),'fixture can reproduce external native topmost loss');
   Pump(140);Outline('the live watchdog repairs actual topmost loss even when auto-hide is off');
   NativePositions:=0;for I:=1 to 100 do Frame.EnsureLiveWindowOrder;
   Check(NativePositions=0,'steady-state watchdog performs zero native positioning or repeated BringToFront calls');
   Frame.InputSuspended:=True;Check(SendMessage(Frame.Handle,WM_NCHITTEST,0,0)=HTTRANSPARENT,'F1 input suspension leaves the outline transparent to selection input');
   Outline('F1 input suspension preserves the live outline');Frame.InputSuspended:=False;Check(Topmost(Frame),'ending F1 input suspension does not demote system topmost');
   Item(Frame.PopupMenu.Items,34).Click;Check(not IsWindowVisible(Frame.Toolbar.Handle),'manual hide affects only the live toolbar');Outline('manual toolbar hide leaves the live outline intact');
   Pump(140);Check(not IsWindowVisible(Frame.Toolbar.Handle),'watchdog does not revive a manually hidden toolbar');
   Item(Frame.PopupMenu.Items,34).Click;Check(IsWindowVisible(Frame.Toolbar.Handle),'manual toolbar toggle reveals only the intended toolbar');
   EscapeDrawing(True,False);EscapeDrawing(False,False);
   Frame.LiveAutoHide:=True;Frame.UpdateSession('2 人观看','',True,True);Inc(Frame.Tick,701);Frame.CheckHeader;
   Check(Frame.LiveToolbarCollapsed and not IsWindowVisible(Frame.Toolbar.Handle),'running auto-hide collapses the toolbar alone');Outline('automatic toolbar collapse leaves the live outline intact');
   Frame.UpdateSession('已暂停','',False,True);Check(not Frame.LiveToolbarCollapsed,'paused/starting status can restore toolbar without collapsing the outline');Outline('session state updates retain the same persistent outline');
   EscapeDrawing(True,True);EscapeDrawing(False,True);
   Item(Frame.PopupMenu.Items,31).Click;
   Check((Frame.Overlay<>nil)and IsWindowVisible(Frame.Overlay.Handle)and IsWindowVisible(Frame.Overlay.Tools.Handle),'drawing action opens its actual native canvas and palette');
   Check(Above(Frame.Handle,Frame.Overlay.Handle)and Above(Frame.Overlay.Tools.Handle,Frame.Handle),'drawing canvas remains below the thin frame while its tools remain above it');
   Frame.InputSuspended:=True;
   Check((GetWindowLongPtrW(Frame.Overlay.Handle,GWL_EXSTYLE)and WS_EX_TRANSPARENT)<>0,'F1 suspends the actual drawing canvas hit testing');
   Check(not IsWindowVisible(Frame.Overlay.Tools.Handle),'F1 temporarily hides the drawing palette from selection input');
   Outline('F1 keeps the thin outline visible while drawing input is suspended');
   Frame.InputSuspended:=False;
   Check(IsWindowVisible(Frame.Overlay.Tools.Handle)and((GetWindowLongPtrW(Frame.Overlay.Handle,GWL_EXSTYLE)and WS_EX_TRANSPARENT)=0),'ending F1 restores the previous drawing mode and palette visibility');
   Frame.Overlay.HideTools;
   SetWindowPos(Frame.Handle,HWND_NOTOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);Frame.EnsureLiveWindowOrder;
   Check(not IsWindowVisible(Frame.Overlay.Tools.Handle),'frame recovery never revives explicitly closed drawing tools');
   NativePositions:=0;for I:=1 to 100 do Frame.EnsureLiveWindowOrder;
   Check(NativePositions=0,'steady state with a visible annotation canvas also performs zero native positioning');
   Main.Show;Main.Hide;ShowWindow(Application.Handle,SW_HIDE);Pump(140);Outline('hiding the workspace and application proxy cannot hide the live outline');
   Check(ActivationRequests=ForcedActivationRequests,'live display and all visibility/minimize recovery make zero native activation requests');
   Frame.HidePicker;Pump(140);Frame.EnsureLiveWindowOrder;
   Check(not IsWindowVisible(Frame.Handle)and not IsWindowVisible(Frame.Toolbar.Handle)and not IsWindowVisible(Frame.ResizeGrip.Handle),'explicit HidePicker disables protection and remains hidden after watchdog intervals');
   Check(not IsWindowVisible(Frame.Overlay.Handle)and not IsWindowVisible(Frame.Overlay.Tools.Handle),'explicit session hide also removes the canvas and never revives its tools');
   Frame.RestoreVisibility;Outline('explicit restoration starts a fresh live visibility lease');Frame.HidePicker;
   Recording:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始录屏',False);Recording.ShowPicker;
   Check(Recording.FormStyle=fsSystemStayOnTop,'recording ignores legacy topmost=false and uses the same system-topmost protection');
   Recording.PopupMenu.OnPopup(Recording.PopupMenu);Check(not Item(Recording.PopupMenu.Items,12).Enabled,'recording cannot disable its persistent capture outline topmost state');
   Recording.Hide;Check(IsWindowVisible(Recording.Handle),'recording capture outline rejects unintended Hide during its visibility lease');
   Recording.HidePicker;Check(not IsWindowVisible(Recording.Handle),'explicit recording teardown releases the visibility lease');
   // Users can change their foreground app during an isolated background test.
   // The native activation hook separately verifies our recovery requests.
   ForegroundPID:=0;GetWindowThreadProcessId(GetForegroundWindow,@ForegroundPID);
   Check(ForegroundPID<>GetCurrentProcessID,'all native recovery paths leave foreground focus outside the test process');
   Check(TestApplicationWindowIsolated,'test application proxy has no taskbar eligibility');
   WriteLn('PASS ',Checks,' live-frame system-topmost and lifecycle checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally
  Recording.Free;Frame.Free;Main.Free;Driver.Free;
  if MessageHook<>0 then UnhookWindowsHookEx(MessageHook);if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);
  StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));
 end;
end.
