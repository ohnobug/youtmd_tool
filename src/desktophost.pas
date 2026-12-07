unit DesktopHost;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Windows, SysUtils, Types, Math, MultiMon;

const DesktopCompositionWindowStyle=$00200000; // WS_EX_NOREDIRECTIONBITMAP

function FindWallpaperHost: HWND;
function FindWidgetHost(Interactive:Boolean):HWND;
function EmbedWindow(Wnd, Host: HWND; ScreenX, ScreenY, W, H: Integer;
  OpacityPercent: Integer = 100; Interactive:Boolean=False;PixelAlpha:Boolean=False): Boolean;
procedure FloatWindow(Wnd: HWND; X, Y, W, H: Integer);
procedure KeepOnScreen(var X, Y: Integer; W, H: Integer);
function WindowClass(Wnd: HWND): string;
procedure MaintainDesktopOrder(Wnd, Host: HWND;Interactive:Boolean=False);
procedure SetWidgetOpacity(Wnd: HWND; Percent: Integer);
function WorkAreaAt(const Anchor: TPoint): TRect;

implementation

type PWindowHandle = ^HWND;

function WorkAreaAt(const Anchor: TPoint): TRect;
var Info: MONITORINFO; Mon: HMONITOR;
begin
  Mon := MonitorFromPoint(Anchor, MONITOR_DEFAULTTONEAREST);
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  if GetMonitorInfo(Mon, @Info) then Result := Info.rcWork
  else Result := Rect(0, 0, GetSystemMetrics(SM_CXSCREEN), GetSystemMetrics(SM_CYSCREEN));
end;

function WindowClass(Wnd: HWND): string;
var Buffer: array[0..255] of Char;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  GetClassName(Wnd, Buffer, Length(Buffer));
  Result := StrPas(Buffer);
end;

function FindClassicHost(Wnd: HWND; Param: LPARAM): BOOL; stdcall;
var Candidate: HWND;
begin
  Result := True;
  if FindWindowEx(Wnd, 0, 'SHELLDLL_DefView', nil) = 0 then Exit;
  Candidate := FindWindowEx(0, Wnd, 'WorkerW', nil);
  if Candidate <> 0 then
  begin
    PWindowHandle(Param)^ := Candidate;
    Result := False;
  end;
end;

function FindWallpaperHost: HWND;
var Progman: HWND; Reply: DWORD_PTR;
begin
  Result := 0;
  Progman := FindWindow('Progman', nil);
  if Progman = 0 then Exit;
  // Explorer's wallpaper protocol is undocumented. Never hide or resize its windows.
  SendMessageTimeout(Progman, $052C, $D, 0, SMTO_ABORTIFHUNG, 500, @Reply);
  SendMessageTimeout(Progman, $052C, $D, 1, SMTO_ABORTIFHUNG, 500, @Reply);
  SendMessageTimeout(Progman, $052C, 0, 0, SMTO_ABORTIFHUNG, 500, @Reply);
  // Raised desktops compose a layered child of Progman BETWEEN the icon view
  // and the system wallpaper. Parenting inside its WorkerW hides GDI content.
  if ((GetWindowLongPtr(Progman, GWL_EXSTYLE) and $00200000) <> 0) and
     (FindWindowEx(Progman, 0, 'SHELLDLL_DefView', nil) <> 0) then
    Exit(Progman);
  // Recent Windows 11 versions put WorkerW inside Progman.
  Result := FindWindowEx(Progman, 0, 'WorkerW', nil);
  if Result = 0 then EnumWindows(@FindClassicHost, LPARAM(@Result));
  if Result = 0 then
  begin
    SendMessageTimeout(Progman, $052C, 0, 0, SMTO_ABORTIFHUNG, 500, @Reply);
    Result := FindWindowEx(Progman, 0, 'WorkerW', nil);
    if Result = 0 then EnumWindows(@FindClassicHost, LPARAM(@Result));
  end;
end;

function FindIconDesktopHost(Wnd:HWND;Param:LPARAM):BOOL;stdcall;
begin
 Result:=True;if IsWindowVisible(Wnd)and((WindowClass(Wnd)='Progman')or(WindowClass(Wnd)='WorkerW'))and(FindWindowEx(Wnd,0,'SHELLDLL_DefView',nil)<>0)then begin PWindowHandle(Param)^:=Wnd;Result:=False;end;
end;
function FindWidgetHost(Interactive:Boolean):HWND;
var InputHost:HWND;
begin
 Result:=FindWallpaperHost;if not Interactive then Exit;
 // A wallpaper WorkerW can be behind a separate, full-screen icon view.
 // Interactive widgets must be siblings above that view inside its desktop
 // container, rather than top-level windows above ordinary applications.
 if(Result<>0)and(FindWindowEx(Result,0,'SHELLDLL_DefView',nil)<>0)then Exit;
 InputHost:=0;EnumWindows(@FindIconDesktopHost,LPARAM(@InputHost));if InputHost<>0 then Result:=InputHost;
end;
procedure MaintainDesktopOrder(Wnd,Host:HWND;Interactive:Boolean);
var Icons:HWND;
begin
 if(Host=0)or not IsWindow(Host)or(GetParent(Wnd)<>Host)then Exit;
 Icons:=FindWindowEx(Host,0,'SHELLDLL_DefView',nil);
 if Interactive then SetWindowPos(Wnd,HWND_TOP,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE)
 else if Icons<>0 then SetWindowPos(Wnd,Icons,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
end;

function EmbedWindow(Wnd, Host: HWND; ScreenX, ScreenY, W, H: Integer;
  OpacityPercent: Integer;Interactive:Boolean;PixelAlpha:Boolean): Boolean;
var Style, ExStyle, NewEx: PtrInt; P: TPoint; R: TRect;
  OldParent, InsertAfter, Icons: HWND; Raised: Boolean;
begin
  Result := False;
  if (Host = 0) or not IsWindow(Host) then Exit;
  Style := GetWindowLongPtr(Wnd, GWL_STYLE);
  ExStyle := GetWindowLongPtr(Wnd, GWL_EXSTYLE);
  OldParent := GetParent(Wnd);
  Raised := WindowClass(Host) = 'Progman';
  Icons := FindWindowEx(Host, 0, 'SHELLDLL_DefView', nil);
  if Raised and (Icons = 0) then Exit;
  ShowWindow(Wnd, SW_HIDE);
  SetWindowPos(Wnd, HWND_NOTOPMOST, 0, 0, 0, 0,
    SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  SetWindowLongPtr(Wnd, GWL_STYLE,
    (Style and not WS_POPUP) or WS_CHILD or WS_CLIPSIBLINGS);
  NewEx := (ExStyle and not (WS_EX_APPWINDOW or WS_EX_TOPMOST)) or
    WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
  if Interactive then NewEx:=NewEx and not WS_EX_TRANSPARENT else NewEx:=NewEx or WS_EX_TRANSPARENT;
  if PixelAlpha then NewEx:=(NewEx and not WS_EX_LAYERED)or DesktopCompositionWindowStyle
  else if Raised or Interactive or (OpacityPercent < 100) then NewEx := NewEx or WS_EX_LAYERED;
  SetWindowLongPtr(Wnd, GWL_EXSTYLE, NewEx);
  Windows.SetParent(Wnd, Host);
  if GetParent(Wnd) <> Host then
  begin
    SetWindowLongPtr(Wnd, GWL_STYLE, Style);
    SetWindowLongPtr(Wnd, GWL_EXSTYLE, ExStyle);
    ShowWindow(Wnd, SW_SHOWNOACTIVATE);
    Exit;
  end;
  P := Point(ScreenX, ScreenY);
  ScreenToClient(Host, P);
  if Raised then
  begin
    if not PixelAlpha and not SetLayeredWindowAttributes(Wnd, 0,
      Round(EnsureRange(OpacityPercent, 40, 100) * 255 / 100), LWA_ALPHA) then
    begin
      Windows.SetParent(Wnd, OldParent);
      SetWindowLongPtr(Wnd, GWL_STYLE, Style);
      SetWindowLongPtr(Wnd, GWL_EXSTYLE, ExStyle);
      ShowWindow(Wnd, SW_SHOWNOACTIVATE);
      Exit;
    end;
    if Interactive then InsertAfter:=HWND_TOP else InsertAfter:=Icons;
  end
  else
  begin
    InsertAfter := HWND_TOP;
    if not PixelAlpha and(OpacityPercent < 100)then SetWidgetOpacity(Wnd, OpacityPercent);
  end;
  SetWindowPos(Wnd, InsertAfter, P.X, P.Y, W, H,
    SWP_NOACTIVATE or SWP_FRAMECHANGED or SWP_SHOWWINDOW);
  RedrawWindow(Wnd, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW or RDW_ALLCHILDREN);
  // A successful SetParent alone does not prove that position was preserved.
  GetWindowRect(Wnd, R);
  Result := IsWindowVisible(Wnd) and (GetParent(Wnd) = Host) and
    (R.Left = ScreenX) and (R.Top = ScreenY) and
    (R.Right - R.Left = W) and (R.Bottom - R.Top = H);
  if not Result then
  begin
    Windows.SetParent(Wnd, OldParent);
    SetWindowLongPtr(Wnd, GWL_STYLE, Style);
    SetWindowLongPtr(Wnd, GWL_EXSTYLE, ExStyle);
    SetWindowPos(Wnd, HWND_TOP, ScreenX, ScreenY, W, H,
      SWP_NOACTIVATE or SWP_FRAMECHANGED or SWP_SHOWWINDOW);
  end;
end;

procedure SetWidgetOpacity(Wnd: HWND; Percent: Integer);
begin
  SetWindowLongPtr(Wnd, GWL_EXSTYLE,
    GetWindowLongPtr(Wnd, GWL_EXSTYLE) or WS_EX_LAYERED);
  if not SetLayeredWindowAttributes(Wnd, 0,
    Round(EnsureRange(Percent, 40, 100) * 255 / 100), LWA_ALPHA) then
    RaiseLastOSError;
end;

procedure FloatWindow(Wnd: HWND; X, Y, W, H: Integer);
begin
  ShowWindow(Wnd, SW_HIDE);
  Windows.SetParent(Wnd, 0);
  SetWindowLongPtr(Wnd, GWL_STYLE,
    (GetWindowLongPtr(Wnd, GWL_STYLE) and not WS_CHILD) or WS_POPUP);
  SetWindowLongPtr(Wnd, GWL_EXSTYLE,
    (GetWindowLongPtr(Wnd, GWL_EXSTYLE) and not
      (WS_EX_LAYERED or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or
       WS_EX_TRANSPARENT)) or WS_EX_APPWINDOW);
  SetWindowLongPtr(Wnd, GWLP_HWNDPARENT, 0);
  SetWindowPos(Wnd, HWND_TOPMOST, X, Y, W, H,
    SWP_FRAMECHANGED or SWP_SHOWWINDOW);
end;

procedure KeepOnScreen(var X, Y: Integer; W, H: Integer);
var R: TRect; Info: MONITORINFO; Mon: HMONITOR;
begin
  R := Rect(X, Y, X + W, Y + H);
  Mon := MonitorFromRect(@R, MONITOR_DEFAULTTONEAREST);
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  if GetMonitorInfo(Mon, @Info) then
  begin
    X := Max(Info.rcWork.Left, Min(X, Info.rcWork.Right - W));
    Y := Max(Info.rcWork.Top, Min(Y, Info.rcWork.Bottom - H));
  end;
end;

end.
