unit CopyFeedback;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Types,Windows,Controls;
type
 TCopyFeedbackEvent=record Success:Boolean;Text:string;Anchor:TRect;end;
 TCopyFeedbackSink=procedure(const Event:TCopyFeedbackEvent)of object;
 TCopyWriteAction=procedure of object;
 TCopyFeedbackState=record Window:HWND;Visible,Success:Boolean;Text:string;Bounds:TRect;DPI:Integer;ExpiresAt:QWord;end;
// Presentation only: call after the actual clipboard writer returns, or from
// its exception handler. This unit never reads or monitors the clipboard.
procedure ShowCopyFeedback(Anchor:TControl;Success:Boolean;const Detail:string='');overload;
procedure ShowCopyFeedback(const Anchor:TRect;Success:Boolean;const Detail:string='');overload;
function RunCopyWithFeedback(Anchor:TControl;Writer:TCopyWriteAction):Boolean;
function SetCopyFeedbackSink(Sink:TCopyFeedbackSink):TCopyFeedbackSink;
procedure DismissCopyFeedback;
function CopyFeedbackSnapshot:TCopyFeedbackState;
function CopyFeedbackBounds(const Anchor,WorkArea:TRect;Width,Height,DPI:Integer):TRect;
implementation
uses Math,MultiMon,AppLanguage,NativeErrors;
const ToastClassName='OWCCopyFeedbackToastV1';TimerID=1;CaptureHelperProperty='OffWorkCountdown.CaptureHelper';
var ToastWindow:HWND;ToastFont:HFONT;ToastClassRegistered:Boolean;SinkCallback:TCopyFeedbackSink;LastState:TCopyFeedbackState;
function NativeDisplayAffinity(Wnd:HWND;Affinity:DWORD):BOOL;stdcall;external 'user32.dll' name 'SetWindowDisplayAffinity';
function Scale(Value,DPI:Integer):Integer;begin Result:=MulDiv(Value,DPI,96);end;
function CopyFeedbackBounds(const Anchor,WorkArea:TRect;Width,Height,DPI:Integer):TRect;
var X,Y,Margin,AvailableW,AvailableH:Integer;
begin
 Margin:=Max(1,Scale(12,DPI));AvailableW:=Max(1,WorkArea.Right-WorkArea.Left);AvailableH:=Max(1,WorkArea.Bottom-WorkArea.Top);
 Margin:=Min(Margin,Min((AvailableW-1)div 2,(AvailableH-1)div 2));
 Width:=EnsureRange(Width,1,AvailableW-Margin*2);Height:=EnsureRange(Height,1,AvailableH-Margin*2);
 X:=Anchor.Left+(Anchor.Right-Anchor.Left-Width)div 2;Y:=Anchor.Bottom+Scale(10,DPI);
 if Y+Height>WorkArea.Bottom-Margin then Y:=Anchor.Top-Height-Scale(10,DPI);
 X:=EnsureRange(X,WorkArea.Left+Margin,WorkArea.Right-Margin-Width);Y:=EnsureRange(Y,WorkArea.Top+Margin,WorkArea.Bottom-Margin-Height);
 Result:=Types.Rect(X,Y,X+Width,Y+Height);
end;
procedure DismissCopyFeedback;
begin
 if ToastWindow<>0 then begin KillTimer(ToastWindow,TimerID);ShowWindow(ToastWindow,SW_HIDE);end;
 LastState.Visible:=False;
end;
procedure RebuildFont(DPI:Integer);
var Name:UnicodeString;NewFont:HFONT;
begin
 Name:=UTF8Decode(UIFontName);NewFont:=CreateFontW(-Scale(13,DPI),0,0,0,FW_NORMAL,0,0,0,DEFAULT_CHARSET,OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,5,DEFAULT_PITCH,PWideChar(Name));
 if NewFont<>0 then begin if ToastFont<>0 then DeleteObject(ToastFont);ToastFont:=NewFont;end;
end;
procedure PaintToast(DC:HDC;const Bounds:TRect);
var R:TRect;Brush:HBRUSH;OldFont:HGDIOBJ;Value:UnicodeString;Flags:UINT;Saved:Integer;Region:HRGN;
begin
 Saved:=SaveDC(DC);R:=Bounds;Region:=CreateRoundRectRgn(R.Left,R.Top,R.Right+1,R.Bottom+1,Scale(12,LastState.DPI),Scale(12,LastState.DPI));
 try
  if Region<>0 then ExtSelectClipRgn(DC,Region,RGN_AND);Brush:=CreateSolidBrush($003B2B20);FillRect(DC,R,Brush);DeleteObject(Brush);
  OldFont:=SelectObject(DC,ToastFont);SetTextColor(DC,$00FFFFFF);SetBkMode(DC,TRANSPARENT);
  InflateRect(R,-Scale(16,LastState.DPI),-Scale(10,LastState.DPI));Value:=UTF8Decode(LastState.Text);
  Flags:=DT_CENTER or DT_WORDBREAK or DT_NOPREFIX;if RightToLeftLanguage then Flags:=Flags or DT_RTLREADING;
  DrawTextW(DC,PWideChar(Value),Length(Value),R,Flags);SelectObject(DC,OldFont);
 finally if Region<>0 then DeleteObject(Region);if Saved<>0 then RestoreDC(DC,Saved);end;
end;
function ToastProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Paint:TPaintStruct;DC:HDC;R:TRect;DPI:Integer;
begin
 case Msg of
  WM_MOUSEACTIVATE:Exit(MA_NOACTIVATE);
  WM_NCHITTEST:Exit(HTTRANSPARENT);
  WM_ERASEBKGND:Exit(1);
  WM_TIMER:if WP=TimerID then begin if GetTickCount64>=LastState.ExpiresAt then DismissCopyFeedback;Exit(0);end;
  WM_PRINT,WM_PRINTCLIENT:begin GetClientRect(Wnd,R);PaintToast(HDC(WP),R);Exit(0);end;
  $02E0:begin // WM_DPICHANGED, including display-scale changes while visible.
   DPI:=WP and $FFFF;
   if(DPI>=48)and(DPI<=768)and(DPI<>LastState.DPI)then begin
    LastState.DPI:=DPI;RebuildFont(DPI);
    if LP<>0 then begin R:=PRect(LP)^;LastState.Bounds:=R;SetWindowPos(Wnd,HWND_TOPMOST,R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top,SWP_NOACTIVATE or SWP_NOOWNERZORDER);end;
    InvalidateRect(Wnd,nil,False);
   end;Exit(0);
  end;
  WM_PAINT:begin
   DC:=BeginPaint(Wnd,Paint);
   try GetClientRect(Wnd,R);PaintToast(DC,R);
   finally EndPaint(Wnd,Paint);end;Exit(0);
  end;
  WM_NCDESTROY:begin RemovePropW(Wnd,CaptureHelperProperty);if ToastWindow=Wnd then ToastWindow:=0;LastState.Visible:=False;end;
 end;
 Result:=DefWindowProcW(Wnd,Msg,WP,LP);
end;
function EnsureWindow:Boolean;
var C:TWndClassW;
begin
 if ToastWindow<>0 then Exit(True);
 if not ToastClassRegistered then begin
  FillChar(C,SizeOf(C),0);C.lpfnWndProc:=@ToastProc;C.hInstance:=HInstance;C.lpszClassName:=ToastClassName;
  ToastClassRegistered:=(RegisterClassW(C)<>0)or(GetLastError=ERROR_CLASS_ALREADY_EXISTS);
 end;
 if not ToastClassRegistered then Exit(False);
 ToastWindow:=CreateWindowExW(WS_EX_TOPMOST or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE or WS_EX_TRANSPARENT or WS_EX_LAYERED,
  ToastClassName,'',WS_POPUP,0,0,1,1,0,0,HInstance,nil);
 Result:=ToastWindow<>0;if not Result then Exit;
 SetPropW(ToastWindow,CaptureHelperProperty,1);SetLayeredWindowAttributes(ToastWindow,0,255,LWA_ALPHA);
 NativeDisplayAffinity(ToastWindow,$11);
end;
function MonitorDPI(Monitor:HMONITOR):Integer;
type TDPI=function(Monitor:HMONITOR;Kind:Integer;out X,Y:UINT):HRESULT;stdcall;
var Module:HMODULE;GetDPI:TDPI;X,Y:UINT;
begin
 Result:=96;Module:=LoadLibraryExW('shcore.dll',0,$800);if Module=0 then Exit;
 try Pointer(GetDPI):=GetProcAddress(Module,'GetDpiForMonitor');if Assigned(GetDPI)and(GetDPI(Monitor,0,X,Y)>=0)and(X>=48)and(X<=768)then Result:=X;
 finally FreeLibrary(Module);end;
end;
procedure Present;
var Monitor:HMONITOR;Info:TMonitorInfo;Area,TextBounds,R:TRect;DC:HDC;OldFont:HGDIOBJ;Value:UnicodeString;
 Width,Height,DPI,MaxWidth,Duration:Integer;Region:HRGN;
begin
 if not EnsureWindow then Exit;
 Monitor:=MonitorFromRect(@LastState.Bounds,MONITOR_DEFAULTTONEAREST);FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);
 if GetMonitorInfo(Monitor,@Info)then Area:=Info.rcWork else Area:=Types.Rect(0,0,GetSystemMetrics(SM_CXSCREEN),GetSystemMetrics(SM_CYSCREEN));
 DPI:=MonitorDPI(Monitor);LastState.DPI:=DPI;RebuildFont(DPI);
 DC:=GetDC(ToastWindow);
 try
  OldFont:=SelectObject(DC,ToastFont);Value:=UTF8Decode(LastState.Text);
  MaxWidth:=Max(1,Min(Scale(440,DPI),Area.Right-Area.Left-Scale(56,DPI)));
  TextBounds:=Types.Rect(0,0,MaxWidth,0);DrawTextW(DC,PWideChar(Value),Length(Value),TextBounds,DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
  // Leave a small glyph/word-break allowance: a tightly measured last word
  // can otherwise wrap only during the actual DrawText pass and be clipped.
  Width:=Max(Scale(112,DPI),TextBounds.Right+Scale(40,DPI));
  TextBounds:=Types.Rect(0,0,Max(1,Width-Scale(32,DPI)),0);DrawTextW(DC,PWideChar(Value),Length(Value),TextBounds,DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
  Height:=Max(Scale(40,DPI),TextBounds.Bottom+Scale(22,DPI));SelectObject(DC,OldFont);
 finally ReleaseDC(ToastWindow,DC);end;
 R:=CopyFeedbackBounds(LastState.Bounds,Area,Width,Height,DPI);LastState.Bounds:=R;
 Region:=CreateRoundRectRgn(0,0,R.Right-R.Left+1,R.Bottom-R.Top+1,Scale(12,DPI),Scale(12,DPI));
 if(Region<>0)and(SetWindowRgn(ToastWindow,Region,False)=0)then DeleteObject(Region);
 SetWindowPos(ToastWindow,HWND_TOPMOST,R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top,SWP_NOACTIVATE or SWP_SHOWWINDOW or SWP_NOOWNERZORDER);
 InvalidateRect(ToastWindow,nil,False);UpdateWindow(ToastWindow);LastState.Visible:=IsWindowVisible(ToastWindow);
 if LastState.Success then Duration:=2000 else Duration:=4000;
 LastState.ExpiresAt:=GetTickCount64+QWord(Duration);KillTimer(ToastWindow,TimerID);SetTimer(ToastWindow,TimerID,Duration,nil);
end;
procedure ShowCopyFeedback(const Anchor:TRect;Success:Boolean;const Detail:string);
var Event:TCopyFeedbackEvent;S:string;
begin
 Event.Success:=Success;Event.Anchor:=Anchor;
 if Success then Event.Text:=Tr('复制成功')else begin
  S:=Copy(StringReplace(Detail,#0,'',[rfReplaceAll]),1,512);
  if S=''then Event.Text:=Tr('复制失败，请重试。')else Event.Text:=Tr('复制失败：')+S;
 end;
 LastState.Success:=Success;LastState.Text:=Event.Text;LastState.Bounds:=Anchor;LastState.ExpiresAt:=0;
 if Assigned(SinkCallback)then begin SinkCallback(Event);Exit;end;
 Present;
end;
procedure ShowCopyFeedback(Anchor:TControl;Success:Boolean;const Detail:string);
var R:TRect;P:TPoint;
begin
 if Anchor<>nil then begin P:=Anchor.ClientToScreen(Types.Point(0,0));R:=Types.Rect(P.X,P.Y,P.X+Anchor.Width,P.Y+Anchor.Height);end
 else begin GetCursorPos(P);R:=Types.Rect(P.X,P.Y,P.X+1,P.Y+1);end;
 ShowCopyFeedback(R,Success,Detail);
end;
function RunCopyWithFeedback(Anchor:TControl;Writer:TCopyWriteAction):Boolean;
begin
 Result:=False;
 if not Assigned(Writer)then begin ShowCopyFeedback(Anchor,False);Exit;end;
 try Writer();Result:=True;except on E:Exception do begin ShowCopyFeedback(Anchor,False,NativeExceptionMessage(E));Exit;end;end;
 ShowCopyFeedback(Anchor,True);
end;
function SetCopyFeedbackSink(Sink:TCopyFeedbackSink):TCopyFeedbackSink;
begin Result:=SinkCallback;DismissCopyFeedback;SinkCallback:=Sink;end;
function CopyFeedbackSnapshot:TCopyFeedbackState;
begin Result:=LastState;Result.Window:=ToastWindow;Result.Visible:=(ToastWindow<>0)and IsWindowVisible(ToastWindow);end;
finalization
 DismissCopyFeedback;if ToastWindow<>0 then DestroyWindow(ToastWindow);if ToastFont<>0 then DeleteObject(ToastFont);
 if ToastClassRegistered then UnregisterClassW(ToastClassName,HInstance);
end.
