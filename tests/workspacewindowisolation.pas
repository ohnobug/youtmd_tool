unit WorkspaceWindowIsolation;
{$mode objfpc}{$H+}
interface
procedure InstallWorkspaceWindowIsolation;
procedure UninstallWorkspaceWindowIsolation;
implementation
uses SysUtils,Windows,Controls,Forms,SettingsDialog,TestWindowIsolation;
var MessageHook,ActivationHook:HHOOK;
const ProcProp='OWC.TestWorkspace.OriginalProc';
function IsFixtureWindow(C:TWinControl):Boolean;
begin Result:=(C is TClockSettingsForm)or((C<>nil)and(C.ClassName='TQuestionDlg'));end;
function IsolatedProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Original:WNDPROC;P:PWindowPos;S:PStyleStruct;
begin
 Original:=WNDPROC(GetPropW(Wnd,ProcProp));Result:=CallWindowProcW(Original,Wnd,Msg,WP,LP);
 if Msg=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(LP);P^.x:=20000;P^.y:=20000;P^.flags:=P^.flags and not SWP_NOMOVE;end;
 if(Msg=WM_STYLECHANGING)and(PtrInt(WP)=GWL_EXSTYLE)then begin S:=PStyleStruct(LP);S^.styleNew:=(S^.styleNew and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;end;
 if Msg=WM_NCDESTROY then RemovePropW(Wnd,ProcProp);
end;
function Messages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;C:TWinControl;Original:PtrInt;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);C:=FindControl(M^.hwnd);
  if IsFixtureWindow(C)and(GetPropW(M^.hwnd,ProcProp)=0)then begin
   Original:=GetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC);SetPropW(M^.hwnd,ProcProp,THandle(Original));SetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC,PtrInt(@IsolatedProc));
   SetWindowLongPtrW(M^.hwnd,GWL_EXSTYLE,(GetWindowLongPtrW(M^.hwnd,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
  end;
 end;Result:=CallNextHookEx(MessageHook,Code,WP,LP);
end;
function Activation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if(Code=HCBT_ACTIVATE)and IsFixtureWindow(FindControl(HWND(WP)))then Exit(1);Result:=CallNextHookEx(ActivationHook,Code,WP,LP);end;
procedure InstallWorkspaceWindowIsolation;
begin
 HideTestApplicationWindow;if MessageHook=0 then MessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@Messages,0,GetCurrentThreadID);
 if ActivationHook=0 then ActivationHook:=SetWindowsHookExW(WH_CBT,@Activation,0,GetCurrentThreadID);
 if(MessageHook=0)or(ActivationHook=0)then RaiseLastOSError;
end;
procedure UninstallWorkspaceWindowIsolation;
begin if MessageHook<>0 then UnhookWindowsHookEx(MessageHook);if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);MessageHook:=0;ActivationHook:=0;HideTestApplicationWindow;end;
end.
