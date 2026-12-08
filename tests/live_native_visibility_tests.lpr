program LiveNativeVisibilityTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,ExtCtrls,Graphics,
 MainForm,AppLanguage,I18nUI,ToolsConfig,RegionPicker,TestWindowIsolation;
function GetWindowDisplayAffinity(W:HWND;out Affinity:DWORD):BOOL;stdcall;external 'user32.dll';
function DwmGetWindowAttribute(W:HWND;Attribute:DWORD;Value:Pointer;Size:DWORD):HRESULT;stdcall;external 'dwmapi.dll';
var Main:TCountdownForm;Frame:TRegionPicker;C:TDesktopToolsConfig;Previous,Base:string;
 Checks,I,Mode:Integer;MessageHook,ActivationHook:HHOOK;Origin:TPoint;Foreground:HWND;
const ProcName='OWC.VisibilityFixture.NativeProc';
function IsTestForm(W:HWND):Boolean;
var Control:TWinControl;
begin Control:=FindControl(W);Result:=(Control is TCountdownForm)or(Control is TRegionPicker)or((Control<>nil)and(Control.ClassName='TRegionAccessory'));end;
function FixtureProc(W:HWND;M:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var PreviousProc:WNDPROC;Pos:PWindowPos;
begin
 if M=WM_WINDOWPOSCHANGING then begin Pos:=PWindowPos(LP);Pos^.x:=Origin.X;Pos^.y:=Origin.Y;Pos^.flags:=Pos^.flags and not SWP_NOMOVE;end;
 PreviousProc:=WNDPROC(GetPropW(W,ProcName));Result:=CallWindowProcW(PreviousProc,W,M,WP,LP);
 if M=WM_NCDESTROY then RemovePropW(W,ProcName);
end;
function OwnMessages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Msg:PCWPSTRUCT;Old:Pointer;Pos:PWindowPos;
begin
 if Code>=0 then begin Msg:=PCWPSTRUCT(LP);
  if IsTestForm(Msg^.hwnd)then begin
   if GetPropW(Msg^.hwnd,ProcName)=0 then begin Old:=Pointer(GetWindowLongPtrW(Msg^.hwnd,GWLP_WNDPROC));SetPropW(Msg^.hwnd,ProcName,THandle(Old));SetWindowLongPtrW(Msg^.hwnd,GWLP_WNDPROC,PtrInt(@FixtureProc));end;
   if Msg^.message=WM_WINDOWPOSCHANGING then begin Pos:=PWindowPos(Msg^.lParam);Pos^.x:=Origin.X;Pos^.y:=Origin.Y;Pos^.flags:=Pos^.flags and not SWP_NOMOVE;end;
  end;
 end;Result:=CallNextHookEx(MessageHook,Code,WP,LP);
end;
function NoActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if(Code=HCBT_ACTIVATE)and IsTestForm(HWND(WP))then Exit(1);Result:=CallNextHookEx(ActivationHook,Code,WP,LP);end;
procedure Check(OK:Boolean;const Detail:string);begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
procedure CheckNative(const Name:string;Form:TForm);
var R,Overlap:TRect;J:Integer;Affinity,Cloaked:DWORD;W:HWND;AffinityOK:BOOL;HR:HRESULT;
begin
 W:=Form.Handle;GetWindowRect(W,R);Cloaked:=0;HR:=DwmGetWindowAttribute(W,14,@Cloaked,SizeOf(Cloaked));Affinity:=0;AffinityOK:=GetWindowDisplayAffinity(W,Affinity);
 WriteLn('NATIVE ',Name,' visible=',Form.Visible,' WS_VISIBLE=',((GetWindowLongPtrW(W,GWL_STYLE)and WS_VISIBLE)<>0),' IsVisible=',IsWindowVisible(W),' owner=',GetWindow(W,GW_OWNER),' rootOwner=',GetAncestor(W,GA_ROOTOWNER),' affinity=',Affinity,' affinityOK=',AffinityOK,' cloaked=',Cloaked,' hr=',HR,' xy=',R.Left,',',R.Top,' size=',Form.Width,'x',Form.Height);Flush(Output);
 Check(IsWindowVisible(W),Name+' is actually native-visible after hidden MainForm and proxy');
 Check((R.Right>R.Left)and(R.Bottom>R.Top)and(Form.Width>0)and(Form.Height>0),Name+' retains nonzero logical and native dimensions');
 Check((HR<>0)or(Cloaked=0),Name+' is not DWM-cloaked');
 for J:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Overlap,R,Screen.Monitors[J].BoundsRect),Name+' never intersects monitor '+IntToStr(J));
end;
begin
 if not FindCmdLineSwitch('preview')then Halt(2);
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\live-hotfix\visibility-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 Main:=nil;Frame:=nil;
 try
  try
   Application.Scaled:=True;Application.Initialize;Application.ShowMainForm:=False;Application.MainFormOnTaskBar:=True;SelectApplicationLanguage('zh-TW');InitializeDialogLanguage;
   C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';SaveToolsConfig(C);
   InitializeTestDesktopServices;
   Origin:=Types.Point(24000,24000);HideTestApplicationWindow;Foreground:=GetForegroundWindow;
   MessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@OwnMessages,0,GetCurrentThreadID);ActivationHook:=SetWindowsHookExW(WH_CBT,@NoActivation,0,GetCurrentThreadID);
   Check((MessageHook<>0)and(ActivationHook<>0),'own-thread window hooks prevent activation and keep all surfaces offscreen');
   Application.CreateForm(TCountdownForm,Main);
   for I:=0 to Main.ComponentCount-1 do if Main.Components[I]is TTimer then TTimer(Main.Components[I]).Enabled:=False;
   Main.HandleNeeded;Main.Show;Main.Hide;HideTestApplicationWindow;Application.ProcessMessages;
   Check(not Main.Visible and not IsWindowVisible(Main.Handle)and not IsWindowVisible(Application.Handle),'real main window and LCL proxy are both natively hidden like Boot Hide');
   for Mode:=0 to 1 do begin
    Frame:=TRegionPicker.CreatePicker(Types.Rect(0,0,1920,1032),Tr('开始推流'),False);
    try
     if Mode=1 then begin Frame.PopupMode:=pmExplicit;Frame.PopupParent:=nil;end;
     Frame.ShowPicker;HideTestApplicationWindow;Application.ProcessMessages;
     WriteLn('MODE ',Mode,' main=',Main.Handle,' app=',Application.Handle,' popupMode=',Ord(Frame.PopupMode));
     CheckNative('frame-'+IntToStr(Mode),Frame);CheckNative('header-'+IntToStr(Mode),Frame.Toolbar);
     Frame.HidePicker;Check(not IsWindowVisible(Frame.Handle)and not IsWindowVisible(Frame.Toolbar.Handle),'explicit hide clears native visibility');
     Frame.RestoreVisibility;HideTestApplicationWindow;Application.ProcessMessages;
     CheckNative('restored-'+IntToStr(Mode),Frame);CheckNative('restored-header-'+IntToStr(Mode),Frame.Toolbar);
    finally FreeAndNil(Frame);end;
   end;
   Check(GetForegroundWindow=Foreground,'the entire visibility fixture leaves user foreground unchanged');
   WriteLn('PASS ',Checks,' real native visibility and popup-owner checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Frame.Free;Main.Free;if MessageHook<>0 then UnhookWindowsHookEx(MessageHook);if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
