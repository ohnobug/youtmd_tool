program DrawingVisibilityTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,Graphics,InterfaceBase,
 RecordOverlay,TestWindowIsolation,ActionShortcuts;
type
 THiddenMain=class(TForm)
 public constructor Create(AOwner:TComponent);override;end;
 TOverlay=class(TRecordOverlay)
 protected procedure CapturePointer(Value:Boolean);override;end;
var Main:THiddenMain;Overlay:TOverlay;Blocker,Above:HWND;Hook,ActivationHook:HHOOK;
 WindowsFound:array[0..1]of HWND;Originals:array[0..1]of WNDPROC;
 Foreground:HWND;Base,OldBase:string;Checks,ActivationRequests:Integer;Keys:TActionShortcuts;Key:Word;
 Before,After,Overlap:TRect;OverlayWnd,ToolsWnd:HWND;Pixel:DWORD;Deactivated:Boolean;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
constructor THiddenMain.Create(AOwner:TComponent);
begin inherited CreateNew(AOwner);Name:='DrawingHiddenMain';ShowInTaskbar:=stNever;SetBounds(20000,20000,80,60);end;
procedure TOverlay.CapturePointer(Value:Boolean);begin end;
function WindowProc(W:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var K:Integer;P:PWindowPos;
begin
 K:=0;if WindowsFound[1]=W then K:=1;Result:=CallWindowProcW(Originals[K],W,Msg,WP,LP);
 if Msg=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(LP);P^.x:=20000;P^.y:=20000;P^.flags:=P^.flags and not SWP_NOMOVE;end;
 if Msg=WM_NCDESTROY then begin WindowsFound[K]:=0;Originals[K]:=nil;end;
end;
function ObserveOwnWindows(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;C:TWinControl;K:Integer;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);C:=FindControl(M^.hwnd);K:=-1;
  if C<>nil then begin if C.Name='RecordDrawingOverlay'then K:=0 else if C.Name='RecordDrawingTools'then K:=1;end;
  if(K>=0)and(WindowsFound[K]=0)then begin WindowsFound[K]:=M^.hwnd;Originals[K]:=WNDPROC(SetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC,PtrInt(@WindowProc)));end;
 end;
 Result:=CallNextHookEx(Hook,Code,WP,LP);
end;
function RejectOwnActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var C:TWinControl;
begin
 if Code=HCBT_ACTIVATE then begin
  C:=FindControl(HWND(WP));
  if C<>nil then WriteLn('ACTIVATION ',C.ClassName,' ',C.Name)else WriteLn('ACTIVATION native HWND ',WP);
  Inc(ActivationRequests);Exit(1);
 end;
 Result:=CallNextHookEx(ActivationHook,Code,WP,LP);
end;
function Topmost(W:HWND):Boolean;
begin Result:=(GetWindowLongPtrW(W,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0;end;
function Higher(A,B:HWND):Boolean;
var W:HWND;Guard:Integer;
begin Result:=False;W:=A;Guard:=0;while(W<>0)and(Guard<10000)do begin W:=GetWindow(W,GW_HWNDNEXT);if W=B then Exit(True);Inc(Guard);end;end;
procedure CheckOffscreen(W:HWND);
var K:Integer;R:TRect;
begin GetWindowRect(W,R);for K:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Overlap,R,Screen.Monitors[K].BoundsRect),'own native drawing surface remains outside monitor '+IntToStr(K));end;
begin
 Overlay:=nil;Main:=nil;Keys:=nil;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 try
  Application.Initialize;Application.ShowMainForm:=False;Application.MainFormOnTaskBar:=True;
  Base:=ExpandFileName('lib\drawing-visibility\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;Foreground:=GetForegroundWindow;
  Application.CreateForm(THiddenMain,Main);Main.HandleNeeded;Check(Application.MainForm=Main,'fixture has a real hidden application MainForm');
  Hook:=SetWindowsHookExW(WH_CALLWNDPROC,@ObserveOwnWindows,0,GetCurrentThreadID);ActivationHook:=SetWindowsHookExW(WH_CBT,@RejectOwnActivation,0,GetCurrentThreadID);
  Check((Hook<>0)and(ActivationHook<>0),'own-thread hooks relocate drawing HWNDs and reject activation');
  Overlay:=TOverlay.CreateOverlay;Overlay.Place(Types.Rect(20000,20000,20640,20360),20000);OverlayWnd:=Overlay.Handle;ToolsWnd:=Overlay.Tools.Handle;
  CheckOffscreen(OverlayWnd);CheckOffscreen(ToolsWnd);
  Check(not IsWindowVisible(OverlayWnd)and not IsWindowVisible(ToolsWnd),'new drawing surfaces start hidden');
  // Simulate the existing record frame assigning its own ordinary form style.
  Overlay.FormStyle:=fsStayOnTop;Overlay.Tools.FormStyle:=fsStayOnTop;
  Blocker:=CreateWindowExW(WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE or WS_EX_TOPMOST,'STATIC','Own offscreen obscurer',WS_POPUP,20000,20000,700,400,0,0,HInstance,nil);
  if Blocker<>0 then ShowWindow(Blocker,SW_SHOWNOACTIVATE);
  Check(Blocker<>0,'own opaque topmost obscurer exists outside every display');
  Overlay.Toggle;
  Check(Overlay.Visible and Overlay.Tools.Visible and IsWindowVisible(OverlayWnd)and IsWindowVisible(ToolsWnd),'drawing click immediately shows both native surfaces without an application activation');
  Check((Overlay.FormStyle=fsSystemStayOnTop)and(Overlay.Tools.FormStyle=fsSystemStayOnTop),'drawing corrects inherited application-only stay-on-top styles');
  Check(Topmost(OverlayWnd)and Topmost(ToolsWnd),'canvas and drawing toolbar have native WS_EX_TOPMOST immediately');
  Check(Higher(OverlayWnd,Blocker)and Higher(ToolsWnd,OverlayWnd),'canvas rises above an existing obscurer and tools rise above canvas');
  Check(GetWindow(OverlayWnd,GW_OWNER)=0,'canvas is not owned by the hidden application or main form');
  Check(GetWindow(ToolsWnd,GW_OWNER)=OverlayWnd,'drawing tools are explicitly owned by the visible canvas');
  Check((GetWindowLongPtrW(OverlayWnd,GWL_EXSTYLE)and WS_EX_TOOLWINDOW)<>0,'canvas remains a native tool window');
  Check((GetWindowLongPtrW(ToolsWnd,GWL_EXSTYLE)and(WS_EX_APPWINDOW or WS_EX_TOOLWINDOW))=WS_EX_TOOLWINDOW,'drawing toolbar has no independent taskbar entry');
  Check((OverlayWnd=Overlay.Handle)and(ToolsWnd=Overlay.Tools.Handle),'opening drawing reuses the original native HWNDs');
  Check((GetWindowLongPtrW(OverlayWnd,GWL_EXSTYLE)and WS_EX_TRANSPARENT)=0,'open drawing canvas accepts pen input immediately');
  Check(WindowFromPoint(Types.Point(20400,20150))=OverlayWnd,'native hit testing reaches the drawable canvas before any app activation');
  Check(WidgetSet.AppRemoveStayOnTopFlags(False),'simulate LCL application deactivation for this test thread');Deactivated:=True;
  Check(Topmost(OverlayWnd)and Topmost(ToolsWnd),'LCL application deactivation cannot demote drawing canvas or tools');
  Check(IsWindowVisible(OverlayWnd)and IsWindowVisible(ToolsWnd),'deactivation leaves drawing surfaces genuinely visible');
  WidgetSet.AppRestoreStayOnTopFlags(False);Deactivated:=False;
  GetWindowRect(OverlayWnd,Before);Overlay.OnMouseDown(Overlay,mbLeft,[],100,100);Overlay.OnMouseMove(Overlay,[ssLeft],200,100);Overlay.OnMouseUp(Overlay,mbLeft,[],200,100);
  Pixel:=Overlay.PixelAt(150,100);Check(Pixel shr 24>1,'pen creates an actual opaque premultiplied-alpha stroke');
  Above:=CreateWindowExW(WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE or WS_EX_TOPMOST,'STATIC','Own thin-frame peer',WS_POPUP,21000,21000,20,20,0,0,HInstance,nil);
  if Above<>0 then ShowWindow(Above,SW_SHOWNOACTIVATE);
  Overlay.RestoreWindowOrder(Above);
  Check(Higher(Above,OverlayWnd)and Higher(ToolsWnd,Above),'order API preserves frame-above-canvas and toolbar-above-frame');
  GetWindowRect(OverlayWnd,After);Check(EqualRect(Before,After),'native ordering does not move or resize the drawing ROI');
  Overlay.SetInputSuspended(True);Overlay.SetInputSuspended(True);
  Check(IsWindowVisible(OverlayWnd)and not IsWindowVisible(ToolsWnd),'screenshot suspension keeps annotation pixels but temporarily removes its input palette');
  Check((GetWindowLongPtrW(OverlayWnd,GWL_EXSTYLE)and WS_EX_TRANSPARENT)<>0,'screenshot suspension makes the system-topmost canvas click-through');
  Check(WindowFromPoint(Types.Point(20150,20100))<>OverlayWnd,'native mouse hit testing passes even through a painted stroke while suspended');
  Overlay.OnMouseDown(Overlay,mbLeft,[],100,200);Overlay.OnMouseMove(Overlay,[ssLeft],200,200);Overlay.OnMouseUp(Overlay,mbLeft,[],200,200);
  Check(Overlay.PixelAt(150,200)=0,'suspended pen callbacks cannot add a new annotation');
  Overlay.Toggle;Overlay.RestoreWindowOrder(Above);Check(not IsWindowVisible(ToolsWnd),'drawing toggle and ordering cannot revive the palette during screenshot selection');
  Check(Overlay.PixelAt(150,100)=Pixel,'screenshot suspension retains the original stroke pixels');
  Overlay.SetInputSuspended(False);Overlay.SetInputSuspended(False);
  Check(IsWindowVisible(ToolsWnd)and((GetWindowLongPtrW(OverlayWnd,GWL_EXSTYLE)and WS_EX_TRANSPARENT)=0),'repeated suspension and resume calls preserve the original tools and drawing mode');
  Keys:=TActionShortcuts.Create;Keys.SetBinding(eaCancel,'Ctrl+Q');Keys.Save;
  Key:=VK_ESCAPE;Overlay.OnKeyDown(Overlay,Key,[]);
  Check((Key=0)and not IsWindowVisible(ToolsWnd)and((GetWindowLongPtrW(OverlayWnd,GWL_EXSTYLE)and WS_EX_TRANSPARENT)<>0),'physical Escape always exits drawing after the configurable cancel key changes');
  Check(IsWindowVisible(OverlayWnd)and(Overlay.PixelAt(150,100)=Pixel),'Escape keeps the visible annotation and all existing stroke pixels');
  Overlay.Toggle;Key:=Ord('Q');Overlay.Tools.OnKeyDown(Overlay.Tools,Key,[ssCtrl]);
  Check((Key=0)and not IsWindowVisible(ToolsWnd),'an additional configured cancel shortcut continues to exit drawing');
  Keys.SetBinding(eaCancel,'None');Keys.Save;Overlay.Toggle;Key:=VK_ESCAPE;Overlay.OnKeyDown(Overlay,Key,[]);
  Check((Key=0)and not IsWindowVisible(ToolsWnd)and(Overlay.PixelAt(150,100)=Pixel),'physical Escape remains available even when the configurable cancel shortcut is disabled');
  Keys.ResetDefaults;Keys.Save;Overlay.Toggle;
  Overlay.SetInputSuspended(True);Overlay.HideTools;Overlay.SetInputSuspended(False);
  Check(not IsWindowVisible(ToolsWnd)and((GetWindowLongPtrW(OverlayWnd,GWL_EXSTYLE)and WS_EX_TRANSPARENT)<>0),'an explicit tools close during suspension overrides the previous visibility intent');
  Overlay.Toggle;
  Overlay.HideTools;
  Check(not Overlay.Tools.Visible and not IsWindowVisible(ToolsWnd)and IsWindowVisible(OverlayWnd),'closing palette hides only tools and preserves the drawing surface');
  Check((GetWindowLongPtrW(OverlayWnd,GWL_EXSTYLE)and WS_EX_TRANSPARENT)<>0,'closed drawing switches the native canvas to mouse pass-through');
  Check(Overlay.PixelAt(150,100)=Pixel,'closing tools preserves every existing stroke pixel');
  Overlay.RestoreWindowOrder(Above);Check(not IsWindowVisible(ToolsWnd),'order maintenance never revives a closed drawing toolbar');
  Overlay.Toggle;Check(IsWindowVisible(ToolsWnd)and(Overlay.PixelAt(150,100)=Pixel),'reopening drawing immediately restores tools with the existing content');
  Overlay.HideTools;Overlay.Hide;Overlay.RestoreWindowOrder(Above);
  Check(not IsWindowVisible(OverlayWnd)and not IsWindowVisible(ToolsWnd),'a hidden session is never shown by native order maintenance');
  Overlay.Toggle;Overlay.SetInputSuspended(True);Overlay.Hide;Overlay.SetInputSuspended(False);
  Check(not IsWindowVisible(OverlayWnd)and not IsWindowVisible(ToolsWnd),'screenshot completion never reopens a session hidden during suspension');
  CheckOffscreen(OverlayWnd);CheckOffscreen(ToolsWnd);HideTestApplicationWindow;
  Check(not IsWindowVisible(Main.Handle)and not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'hidden MainForm and application proxy stay absent from the desktop and taskbar');
  Check(GetForegroundWindow=Foreground,'own drawing lifecycle preserves the user foreground window');
  Check(ActivationRequests=0,'drawing lifecycle never requests activation of its own native windows');
  Check((Overlay.Caption='')and(Overlay.Tools.Caption=''),'stable control names never leak into visible window captions');
  WriteLn('PASS ',Checks,' native drawing visibility/order/pixel checks; no desktop capture or user input');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 if Deactivated then WidgetSet.AppRestoreStayOnTopFlags(False);Overlay.Free;
 if Above<>0 then DestroyWindow(Above);if Blocker<>0 then DestroyWindow(Blocker);
 if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);if Hook<>0 then UnhookWindowsHookEx(Hook);
 Keys.Free;Main.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldBase)));
end.
