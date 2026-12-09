program CopyFeedbackTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Types,Controls,Graphics,ExtCtrls,LMessages,CopyFeedback,AppLanguage,TestWindowIsolation,ScreenSelector;
type
 TDriver=class
  Events,Writes:Integer;Written,Fail:Boolean;Last:TCopyFeedbackEvent;
  procedure WriteCopy;
  procedure CopyImage(Action:TCaptureAction;Image:TBitmap);
  procedure Feedback(const Event:TCopyFeedbackEvent);
 end;
var Driver:TDriver;OldSink:TCopyFeedbackSink;State,Before:TCopyFeedbackState;Base,OldProfile:string;Checks,I,DPI:Integer;Deadline:QWord;
 RedirectHook,ActivateHook:HHOOK;ToastHWND:HWND;OldProc:WNDPROC;Activations:Integer;Foreground,Under:HWND;
 R,Area,Anchor:TRect;Styles:PtrInt;Bitmap:TBitmap;PNG:TPortableNetworkGraphic;HasLight,HasDark:Boolean;X,Y:Integer;Color:TColor;Language:TAppLanguage;
 Pin:TForm;Picture:TPaintBox;PinImage:TBitmap;PinWindow:HWND;J:Integer;ForegroundPID:DWORD;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
procedure TDriver.WriteCopy;
begin Inc(Writes);if Fail then raise Exception.Create('fake clipboard busy');Written:=True;end;
procedure TDriver.CopyImage(Action:TCaptureAction;Image:TBitmap);
begin if Action=caCopy then WriteCopy;end;
procedure TDriver.Feedback(const Event:TCopyFeedbackEvent);
begin
 Inc(Events);Last:=Event;
 if Event.Success and not Written then raise Exception.Create('success feedback arrived before the clipboard writer returned');
end;
function OwnToast(W:HWND):Boolean;
var Name:array[0..127]of WideChar;
begin Name[0]:=#0;GetClassNameW(W,Name,Length(Name));Result:=UnicodeString(Name)='OWCCopyFeedbackToastV1';end;
function RedirectProc(W:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin
 Result:=CallWindowProcW(OldProc,W,Msg,WP,LP);
 if Msg=WM_WINDOWPOSCHANGING then begin PWindowPos(LP)^.x:=20000;PWindowPos(LP)^.y:=20000;PWindowPos(LP)^.flags:=PWindowPos(LP)^.flags and not SWP_NOMOVE;end;
 if Msg=WM_NCDESTROY then begin ToastHWND:=0;OldProc:=nil;end;
end;
function Observe(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);if(ToastHWND=0)and OwnToast(M^.hwnd)then begin ToastHWND:=M^.hwnd;OldProc:=WNDPROC(SetWindowLongPtrW(ToastHWND,GWLP_WNDPROC,PtrInt(@RedirectProc)));end;end;
 Result:=CallNextHookEx(RedirectHook,Code,WP,LP);
end;
function ObserveActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin
 if(Code in[HCBT_ACTIVATE,HCBT_SETFOCUS])and OwnToast(HWND(WP))then Inc(Activations);
 Result:=CallNextHookEx(ActivateHook,Code,WP,LP);
end;
procedure Render(const Name:string;Success:Boolean;Scale:Integer);
var Native:TRect;OriginalDPI,W,H:Integer;
begin
 ShowCopyFeedback(Types.Rect(20020,20020,20120,20060),Success,'fake clipboard busy');State:=CopyFeedbackSnapshot;
 GetWindowRect(State.Window,Native);OriginalDPI:=State.DPI;W:=MulDiv(Native.Right-Native.Left,Scale,OriginalDPI);H:=MulDiv(Native.Bottom-Native.Top,Scale,OriginalDPI);
 Native:=Types.Rect(20000,20000,20000+W,20000+H);SendMessageW(State.Window,$02E0,Scale or(Scale shl 16),LPARAM(@Native));
 State:=CopyFeedbackSnapshot;GetClientRect(State.Window,Native);Check((State.DPI=Scale)and(Native.Right=W)and(Native.Bottom=H),'native toast DPI and HWND dimensions scale to '+IntToStr(Scale));
 Bitmap:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;
 try
  Bitmap.PixelFormat:=pf24bit;Bitmap.SetSize(W,H);Bitmap.Canvas.Brush.Color:=clWhite;Bitmap.Canvas.FillRect(0,0,W,H);
  SendMessageW(State.Window,WM_PRINT,Bitmap.Canvas.Handle,PRF_CLIENT);Windows.GdiFlush;
  HasLight:=False;HasDark:=False;
  for Y:=H div 4 to H*3 div 4 do for X:=W div 5 to W*4 div 5 do begin Color:=ColorToRGB(Bitmap.Canvas.Pixels[X,Y]);
   if((Color and 255)>200)and((Color shr 8 and 255)>200)and((Color shr 16 and 255)>200)then HasLight:=True;
   if Color=$003B2B20 then HasDark:=True;
  end;
  Check(HasLight and HasDark,'WM_PRINT contains actual light native text on the dark toast background');PNG.Assign(Bitmap);PNG.SaveToFile(Base+'\'+Name+'-'+IntToStr(Scale)+'.png');
 finally PNG.Free;Bitmap.Free;end;
end;
begin
 Driver:=nil;Under:=0;RedirectHook:=0;ActivateHook:=0;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 try
  Base:=ExpandFileName('lib\copy-feedback\fixture-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  Application.Initialize;HideTestApplicationWindow;Foreground:=GetForegroundWindow;Driver:=TDriver.Create;OldSink:=SetCopyFeedbackSink(@Driver.Feedback);
  Driver.Fail:=False;Check(RunCopyWithFeedback(nil,@Driver.WriteCopy),'successful fake writer returns success');
  Check(Driver.Written and(Driver.Events=1)and Driver.Last.Success,'success notification runs only after a completed clipboard writer');
  State:=CopyFeedbackSnapshot;Check((State.Window=0)and not State.Visible,'test sink suppresses creation and display of every native toast');
  Driver.Fail:=True;Driver.Written:=False;Check(not RunCopyWithFeedback(nil,@Driver.WriteCopy),'failed fake writer does not return successful copying');
  Check((Driver.Events=2)and not Driver.Last.Success and(Pos('fake clipboard busy',Driver.Last.Text)>0),'failed copy has explicit feedback and never claims success');
  Check(not RunCopyWithFeedback(nil,nil)and not Driver.Last.Success,'missing writer produces a failure without changing the clipboard');
  Driver.Written:=True;ShowCopyFeedback(Types.Rect(0,0,20,20),True,'private clipboard payload');Check(Pos('private clipboard payload',Driver.Last.Text)=0,'success feedback never echoes clipboard contents');
  for Language:=alSimplifiedChinese to alArabic do begin
   SelectApplicationLanguage(LanguageCodes[Language]);ShowCopyFeedback(Types.Rect(0,0,20,20),True);Check(Driver.Last.Text=Tr('复制成功'),'success feedback follows current UI language '+LanguageCodes[Language]);
   ShowCopyFeedback(Types.Rect(0,0,20,20),False);Check(Driver.Last.Text=Tr('复制失败，请重试。'),'failure feedback follows current UI language '+LanguageCodes[Language]);
  end;
  SelectApplicationLanguage('zh-CN');
  Area:=Types.Rect(-1600,-200,-320,820);
  for I:=0 to 2 do begin DPI:=96+I*48;
   Anchor:=Types.Rect(-400,760,-321,819);R:=CopyFeedbackBounds(Anchor,Area,MulDiv(220,DPI,96),MulDiv(60,DPI,96),DPI);
   Check((R.Left>=Area.Left)and(R.Top>=Area.Top)and(R.Right<=Area.Right)and(R.Bottom<=Area.Bottom),'bottom/right edge toast remains on its negative-coordinate display at '+IntToStr(DPI));
   Check(R.Bottom<=Anchor.Top,'toast moves above an anchor at the bottom edge');
   Anchor:=Types.Rect(-1700,-300,-1690,-290);R:=CopyFeedbackBounds(Anchor,Area,9999,9999,DPI);
   Check((R.Left>=Area.Left)and(R.Top>=Area.Top)and(R.Right<=Area.Right)and(R.Bottom<=Area.Bottom),'oversized/offscreen anchor is safely clamped at '+IntToStr(DPI));
  end;
  SetCopyFeedbackSink(nil);RedirectHook:=SetWindowsHookExW(WH_CALLWNDPROC,@Observe,0,GetCurrentThreadID);ActivateHook:=SetWindowsHookExW(WH_CBT,@ObserveActivation,0,GetCurrentThreadID);
  Check((RedirectHook<>0)and(ActivateHook<>0),'owned native-window observation hooks are installed');
  Under:=CreateWindowExW(WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE,'STATIC','Own click-through target',WS_POPUP,20000,20000,1200,800,0,0,HInstance,nil);ShowWindow(Under,SW_SHOWNOACTIVATE);
  ShowCopyFeedback(Types.Rect(20020,20020,20120,20060),True);State:=CopyFeedbackSnapshot;
  Check((State.Window<>0)and State.Visible and IsWindowVisible(State.Window),'successful copy creates a genuinely visible native feedback window');
  GetWindowRect(State.Window,R);Check((R.Left=20000)and(R.Top=20000),'native feedback fixture is redirected outside the user desktop');
  Styles:=GetWindowLongPtrW(State.Window,GWL_EXSTYLE);
  Check((Styles and(WS_EX_TOPMOST or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or WS_EX_TRANSPARENT or WS_EX_LAYERED))=(WS_EX_TOPMOST or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or WS_EX_TRANSPARENT or WS_EX_LAYERED),'toast is topmost, nonactivating, click-through and absent from taskbar');
  Check(((Styles and WS_EX_APPWINDOW)=0)and(GetWindow(State.Window,GW_OWNER)=0),'toast has no app/taskbar style and no owner to restore');
  Check((GetPropW(State.Window,'OffWorkCountdown.CaptureHelper')<>0)and(SendMessageW(State.Window,WM_NCHITTEST,0,0)=HTTRANSPARENT),'feedback is excluded from window preselection and native hit testing');
  Check(WindowFromPoint(Types.Point(20010,20010))<>State.Window,'native hit testing passes through the toast to the owned underlying window');
  PinImage:=TBitmap.Create;
  try
   PinImage.SetSize(200,140);PinImage.Canvas.Brush.Color:=clNavy;PinImage.Canvas.FillRect(0,0,200,140);
   ShowScreenshotAt(PinImage,Types.Point(20000,20000),@Driver.CopyImage,False);Pin:=nil;Picture:=nil;
   for J:=0 to Screen.FormCount-1 do if Screen.Forms[J].ClassName='TPinForm'then Pin:=Screen.Forms[J];
   Check(Pin<>nil,'synthetic pinned image is created hidden for its real double-click path');
   for J:=0 to Pin.ComponentCount-1 do if Pin.Components[J]is TPaintBox then Picture:=TPaintBox(Pin.Components[J]);
   Check(Picture<>nil,'pinned image exposes its actual double-click handler');PinWindow:=Pin.Handle;Driver.Fail:=False;
   ShowCopyFeedback(Types.Rect(20020,20020,20120,20060),False,'previous failed attempt');Picture.OnDblClick(Picture);Application.ProcessMessages;Application.ProcessMessages;State:=CopyFeedbackSnapshot;
   Check(not IsWindow(PinWindow),'successful double click releases the pinned image');
   Check(not State.Visible,'successful double click closes the pinned image without a success toast or a stale failure toast');
  finally PinImage.Free;end;
  Before:=State;ShowCopyFeedback(Types.Rect(20020,20020,20120,20060),False,'fake clipboard busy');State:=CopyFeedbackSnapshot;
  Check((State.Window=Before.Window)and not State.Success and(State.ExpiresAt>=GetTickCount64+3900),'failed copy reuses one window with a longer explicit error notification');
  SendMessageW(State.Window,WM_TIMER,1,0);Check(CopyFeedbackSnapshot.Visible,'a queued old timer cannot immediately hide newly refreshed feedback');
  for I:=0 to 2 do begin Render('success',True,96+I*48);Render('failure',False,96+I*48);end;
  ShowCopyFeedback(Types.Rect(20020,20020,20120,20060),True);State:=CopyFeedbackSnapshot;Deadline:=GetTickCount64+3500;
  repeat Application.ProcessMessages;Sleep(5);until not CopyFeedbackSnapshot.Visible or(GetTickCount64>=Deadline);
  Check(not CopyFeedbackSnapshot.Visible and(GetTickCount64>=State.ExpiresAt),'the real native success timer automatically dismisses feedback after its display deadline');
  DismissCopyFeedback;Check(not CopyFeedbackSnapshot.Visible,'explicit dismissal hides the toast without restoring an owner');
  // The user may switch between their own apps while this hidden test runs.
  // Require zero toast activation and ensure our process never owns focus.
  ForegroundPID:=0;GetWindowThreadProcessId(GetForegroundWindow,@ForegroundPID);
  Check((Activations=0)and(ForegroundPID<>GetCurrentProcessID),'all feedback paths request zero native activation/focus changes and leave focus outside the test process');
  WriteLn('ARTIFACTS ',Base);WriteLn('PASS ',Checks,' clipboard-feedback mock sequencing/native visibility/DPI/render checks; no real clipboard');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 DismissCopyFeedback;SetCopyFeedbackSink(OldSink);if Under<>0 then DestroyWindow(Under);
 if(ToastHWND<>0)and(OldProc<>nil)then SetWindowLongPtrW(ToastHWND,GWLP_WNDPROC,PtrInt(OldProc));
 if RedirectHook<>0 then UnhookWindowsHookEx(RedirectHook);if ActivateHook<>0 then UnhookWindowsHookEx(ActivateHook);Driver.Free;
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));
end.
