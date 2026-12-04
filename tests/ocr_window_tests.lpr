program OCRWindowTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,Graphics,DesktopTools,
 TestWindowIsolation;
type
 TToolsFixture=class(TDesktopTools)
 public
  procedure RequestResult;
  procedure FinishResult(const Text:string);
 end;
var Tools:TToolsFixture;Owner,Blocker,ResultForm:TForm;Memo:TMemo;
 Hook,ActivationHook:HHOOK;OffX,OffY,Checks,I:Integer;BeforeForeground,ResultHandle:HWND;
 Base,OldBase:string;Bounds,Overlap:TRect;
const OriginalProcProperty='OWC.TestOCR.OriginalProc';
procedure Check(Value:Boolean;const Text:string);
begin Inc(Checks);if not Value then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
function OwnedTestWindow(Wnd:HWND):Boolean;
var C:TWinControl;PID:DWORD;
begin
 Result:=False;GetWindowThreadProcessID(Wnd,@PID);if PID<>GetCurrentProcessID then Exit;
 C:=FindControl(Wnd);Result:=(C is TForm)and((C.Name='OCRResultWindow')or(C.Name='OCRTestOwner')or(C.Name='OCRTestBlocker'));
end;
function IsolatedProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Original:WNDPROC;P:PWindowPos;S:PStyleStruct;
begin
 Original:=WNDPROC(GetPropW(Wnd,OriginalProcProperty));Result:=CallWindowProcW(Original,Wnd,Msg,WP,LP);
 if Msg=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(LP);P^.x:=OffX;P^.y:=OffY;P^.flags:=(P^.flags and not SWP_NOMOVE)or SWP_NOACTIVATE or SWP_NOOWNERZORDER;end;
 if(Msg=WM_STYLECHANGING)and(PtrInt(WP)=GWL_EXSTYLE)then begin S:=PStyleStruct(LP);S^.styleNew:=(S^.styleNew and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;end;
 if Msg=WM_NCDESTROY then RemovePropW(Wnd,OriginalProcProperty);
end;
function WindowMessages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;Original:PtrInt;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);if OwnedTestWindow(M^.hwnd)and(GetPropW(M^.hwnd,OriginalProcProperty)=0)then begin
  Original:=GetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC);SetPropW(M^.hwnd,OriginalProcProperty,THandle(Original));SetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC,PtrInt(@IsolatedProc));
  SetWindowLongPtrW(M^.hwnd,GWL_EXSTYLE,(GetWindowLongPtrW(M^.hwnd,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
 end;end;
 Result:=CallNextHookEx(Hook,Code,WP,LP);
end;
function WindowActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if(Code=HCBT_ACTIVATE)and((HWND(WP)=Application.Handle)or OwnedTestWindow(HWND(WP)))then Exit(1);Result:=CallNextHookEx(ActivationHook,Code,WP,LP);end;
function Above(Upper,Lower:HWND):Boolean;
var W:HWND;N:Integer;
begin
 Result:=False;W:=Lower;N:=0;
 repeat W:=GetWindow(W,GW_HWNDPREV);Inc(N);if W=Upper then Exit(True);until(W=0)or(N>10000);
end;
procedure TToolsFixture.RequestResult;begin PresentOCRResult(True);end;
procedure TToolsFixture.FinishResult(const Text:string);begin CompleteOCRResult(Text);end;
function FindResult:TForm;
var J:Integer;
begin Result:=nil;for J:=0 to Screen.FormCount-1 do if Screen.Forms[J].Name='OCRResultWindow'then Exit(Screen.Forms[J]);end;
function ResultCount:Integer;
var J:Integer;
begin Result:=0;for J:=0 to Screen.FormCount-1 do if Screen.Forms[J].Name='OCRResultWindow'then Inc(Result);end;
procedure CheckOffscreen;
var J:Integer;
begin
 GetWindowRect(ResultForm.Handle,Bounds);
 for J:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Overlap,Bounds,Screen.Monitors[J].BoundsRect),'OCR native window remains outside physical monitor '+IntToStr(J));
 Check((GetWindowLongPtrW(ResultForm.Handle,GWL_EXSTYLE)and(WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW))=(WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW),'fixture OCR is no-activate and absent from taskbar');
 Check(GetForegroundWindow=BeforeForeground,'fixture and asynchronous result preserve the original foreground window');
end;
begin
 try
  Application.Initialize;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\ocr-window-fix\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;OffX:=0;OffY:=0;
  for I:=0 to Screen.MonitorCount-1 do begin if Screen.Monitors[I].BoundsRect.Right>OffX then OffX:=Screen.Monitors[I].BoundsRect.Right;if Screen.Monitors[I].BoundsRect.Bottom>OffY then OffY:=Screen.Monitors[I].BoundsRect.Bottom;end;
  Inc(OffX,8192);Inc(OffY,8192);BeforeForeground:=GetForegroundWindow;
  Hook:=SetWindowsHookExW(WH_CALLWNDPROC,@WindowMessages,0,GetCurrentThreadID);ActivationHook:=SetWindowsHookExW(WH_CBT,@WindowActivation,0,GetCurrentThreadID);
  if(Hook=0)or(ActivationHook=0)then RaiseLastOSError;
  Owner:=nil;Blocker:=nil;Tools:=nil;
  try
   Owner:=TForm.CreateNew(nil);Owner.Name:='OCRTestOwner';Owner.ShowInTaskbar:=stNever;Owner.Position:=poDesigned;Owner.SetBounds(OffX,OffY,300,200);Owner.HandleNeeded;
   Tools:=TToolsFixture.Create(Owner,nil);ResultForm:=FindResult;
   Check(ResultForm<>nil,'actual DesktopTools constructor creates a named OCR result form');
   Check(ResultForm.FormStyle=fsStayOnTop,'OCR result uses the same topmost group as capture editor surfaces');
   Check((ResultForm.PopupMode=pmExplicit)and(ResultForm.PopupParent=nil),'OCR popup has no embedded desktop owner');
   Memo:=TMemo(ResultForm.FindComponent('OCRResultText'));Check(Memo<>nil,'OCR text is a real editable native memo');
   Check(not ResultForm.Visible,'constructing tools does not open an OCR window');
   Tools.FinishResult('隐藏时完成的合成文字');Check(not ResultForm.Visible,'completion before presentation never opens the result window');
   Tools.RequestResult;HideTestApplicationWindow;
   Check(ResultForm.Visible and IsWindowVisible(ResultForm.Handle),'explicit request presents the native OCR window');
   Check((GetWindowLongPtrW(ResultForm.Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0,'initial result has native WS_EX_TOPMOST');
   Check(Trim(Memo.Text)='隐藏时完成的合成文字','presenting a result preserves recognized text');
   ResultHandle:=ResultForm.Handle;CheckOffscreen;
   Blocker:=TForm.CreateNew(nil);Blocker.Name:='OCRTestBlocker';Blocker.ShowInTaskbar:=stNever;Blocker.Position:=poDesigned;Blocker.SetBounds(OffX,OffY,600,440);Blocker.FormStyle:=fsStayOnTop;Blocker.Color:=clNavy;Blocker.Show;
   SetWindowPos(Blocker.Handle,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
   Check(Above(Blocker.Handle,ResultHandle),'self-owned synthetic capture layer can cover the OCR result before completion');
   Tools.FinishResult('合成识别结果：中文 ABC 123');
   Check(Trim(Memo.Text)='合成识别结果：中文 ABC 123','completion updates the actual result memo');
   Check(Above(ResultHandle,Blocker.Handle),'completion raises the still-visible result above the topmost capture layer');
   Check((GetWindowLongPtrW(Blocker.Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0,'completion does not lower the capture layer');CheckOffscreen;
   SetWindowPos(ResultHandle,HWND_NOTOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
   Check((GetWindowLongPtrW(ResultHandle,GWL_EXSTYLE)and WS_EX_TOPMOST)=0,'fixture can reproduce a native non-topmost result');
   Tools.FinishResult('重新置顶');Check((GetWindowLongPtrW(ResultHandle,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0,'completion reasserts native topmost status');
   Tools.RequestResult;Tools.RequestResult;
   Check((ResultCount=1)and(ResultForm.Handle=ResultHandle),'repeated requests reuse one result form and HWND');CheckOffscreen;
   ResultForm.Close;Check(not ResultForm.Visible and not IsWindowVisible(ResultHandle),'closing hides the real OCR result window');
   Tools.FinishResult('关闭后到达的结果');
   Check(not ResultForm.Visible and not IsWindowVisible(ResultHandle),'late completion never reopens a dismissed result');
   Check(Trim(Memo.Text)='关闭后到达的结果','late result remains available without reopening');
   Tools.RequestResult;Check(ResultForm.Visible and(ResultForm.Handle=ResultHandle),'a later explicit request can reopen the same result');
   ResultForm.WindowState:=wsMinimized;Tools.FinishResult('最小化后完成');
   Check(ResultForm.WindowState=wsMinimized,'completion respects user minimization');
   Tools.RequestResult;Check(ResultForm.WindowState=wsNormal,'explicit request can restore a minimized result');CheckOffscreen;
   Tools.PrepareQuit;ResultForm.Hide;Tools.FinishResult('退出后完成');
   Check(not ResultForm.Visible,'shutdown never presents a late result');
   Check(TestApplicationWindowIsolated,'application proxy remains isolated from the taskbar');
   WriteLn('PASS ',Checks,' isolated OCR native z-order and lifecycle checks');
  finally
   Tools.Free;Blocker.Free;Owner.Free;
   if Hook<>0 then UnhookWindowsHookEx(Hook);if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);HideTestApplicationWindow;
   StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldBase)));
  end;
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);Halt(1);end;end;
end.
