program PinWindowIsolationTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Windows,Types,Controls,Graphics,StdCtrls,
 Menus,InterfaceBase,ScreenSelector,SettingsDialog,AppConfig,TestWindowIsolation;
type
 TFixtureMain=class(TForm)
  constructor Create(AOwner:TComponent);override;
 end;
 TCommands=class
  Count,OtherCommands:Integer;LeftPixel,RightPixel:TColor;ImageWidth,ImageHeight:Integer;
  procedure Receive(Action:TCaptureAction;Image:TBitmap);
 end;
var Main:TFixtureMain;Settings:TClockSettingsForm;Image:TBitmap;Commands:TCommands;
 Pin,Tools:TForm;Shadow:HWND;MessageHook,ActivationHook:HHOOK;
 Checks,Failures:Integer;InitialForeground:HWND;Profile,OldProfile:string;
const OriginalProcProperty='OWC.PinIsolation.OriginalProc';
constructor TFixtureMain.Create(AOwner:TComponent);
begin inherited CreateNew(AOwner);Name:='FixtureMain';Caption:='';SetBounds(20000,20000,300,200);end;
procedure TCommands.Receive(Action:TCaptureAction;Image:TBitmap);
begin
 Inc(Count);if Action<>caCopy then Inc(OtherCommands);
 LeftPixel:=ColorToRGB(Image.Canvas.Pixels[60,60]);RightPixel:=ColorToRGB(Image.Canvas.Pixels[180,60]);
 ImageWidth:=Image.Width;ImageHeight:=Image.Height;
end;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if OK then WriteLn('PASS ',Text)else begin Inc(Failures);WriteLn('FAIL ',Text);end;end;
function IsolatedProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Original:WNDPROC;P:PWindowPos;C:TWinControl;
begin
 Original:=WNDPROC(GetPropW(Wnd,OriginalProcProperty));Result:=CallWindowProcW(Original,Wnd,Msg,WP,LP);
 if Msg=WM_WINDOWPOSCHANGING then begin
  P:=PWindowPos(LP);C:=FindControl(Wnd);P^.x:=20000;P^.y:=20000;
  if(C is TClockSettingsForm)then P^.y:=21000
  else if(C is TFixtureMain)then P^.y:=22000
  else if(C is TForm)and(TForm(C).PopupParent<>nil)then P^.y:=20400;
  P^.flags:=(P^.flags and not SWP_NOMOVE)or SWP_NOACTIVATE;
 end;
 if Msg=WM_NCDESTROY then RemovePropW(Wnd,OriginalProcProperty);
end;
function Messages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;Original:PtrInt;C:TWinControl;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);C:=FindControl(M^.hwnd);
  if(C is TCustomForm)and((GetWindowLongPtrW(M^.hwnd,GWL_STYLE)and WS_CHILD)=0)and
    (GetPropW(M^.hwnd,OriginalProcProperty)=0)then begin
   Original:=GetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC);SetPropW(M^.hwnd,OriginalProcProperty,THandle(Original));
   SetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC,PtrInt(@IsolatedProc));
   SetWindowLongPtrW(M^.hwnd,GWL_EXSTYLE,GetWindowLongPtrW(M^.hwnd,GWL_EXSTYLE)or WS_EX_NOACTIVATE);
  end;
 end;Result:=CallNextHookEx(MessageHook,Code,WP,LP);
end;
function Activation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if Code=HCBT_ACTIVATE then Exit(1);Result:=CallNextHookEx(ActivationHook,Code,WP,LP);end;
procedure Pump;
begin Application.ProcessMessages;HideTestApplicationWindow;end;
function ShadowWindow(Wnd:HWND;Param:LPARAM):BOOL;stdcall;
var ClassText:array[0..63]of WideChar;
begin
 Result:=True;if GetWindow(Wnd,GW_OWNER)<>HWND(Param)then Exit;
 GetClassNameW(Wnd,ClassText,Length(ClassText));if SameText(UnicodeString(PWideChar(@ClassText[0])),'STATIC')then Shadow:=Wnd;
end;
function FindButton(Tag:Integer):TButton;
var I:Integer;
begin Result:=nil;for I:=0 to Pin.ComponentCount-1 do if(Pin.Components[I]is TButton)and(TButton(Pin.Components[I]).Tag=Tag)then Exit(TButton(Pin.Components[I]));end;
function FindMenu(Tag:Integer):TMenuItem;
var I:Integer;
begin Result:=nil;for I:=0 to Pin.PopupMenu.Items.Count-1 do if Pin.PopupMenu.Items[I].Tag=Tag then Exit(Pin.PopupMenu.Items[I]);end;
procedure OpenPin(Editing:Boolean);
var I:Integer;B:TButton;
begin
 Pin:=nil;Tools:=nil;Shadow:=0;
 if Editing then EditScreenshotAt(Image,Types.Point(20000,20000),@Commands.Receive,False)
 else ShowScreenshotAt(Image,Types.Point(20000,20000),@Commands.Receive,False);
 for I:=0 to Screen.FormCount-1 do if Screen.Forms[I].ClassName='TPinForm'then Pin:=Screen.Forms[I];
 if Pin=nil then raise Exception.Create('No synthetic pin form');
 B:=FindButton(0);if B=nil then raise Exception.Create('No synthetic toolbar');Tools:=TForm(B.Parent);
 Check(not Pin.Visible and not Tools.Visible,'ShowNow=False leaves image and toolbar hidden');
 if Editing then begin FindButton(8).Click;Check(not ScreenshotEditingActive,'explicit pin exits temporary editing');end;
 EnumThreadWindows(GetCurrentThreadId,@ShadowWindow,LPARAM(Pin.Handle));
 WriteLn('OBSERVE owner=',GetWindow(Pin.Handle,GW_OWNER),' proxy=',Application.Handle,
  ' main=',Main.Handle,' settings=',Settings.Handle,' pin=',Pin.Handle,' style=',Ord(Pin.FormStyle));
 Check(GetWindow(Pin.Handle,GW_OWNER)=0,'pinned image has no native settings/main/application owner');
 Check((GetWindowLongPtrW(Pin.Handle,GWL_EXSTYLE)and WS_EX_TOOLWINDOW)<>0,'pinned image is a tool window');
 Check((GetWindowLongPtrW(Pin.Handle,GWL_EXSTYLE)and WS_EX_APPWINDOW)=0,'pinned image does not add a taskbar app window');
 Check(GetWindow(Tools.Handle,GW_OWNER)=Pin.Handle,'toolbar remains owned by its own image');
 Check((Shadow<>0)and(GetWindow(Shadow,GW_OWNER)=Pin.Handle),'shadow remains owned by its own image');
 Pin.Show;Tools.Show;Windows.ShowWindow(Shadow,SW_SHOWNOACTIVATE);Pump;
end;
procedure CheckPin(const Phase:string;ToolsVisible:Boolean=True);
var R:TRect;
begin
 Pump;Windows.GetWindowRect(Pin.Handle,R);
 Check(IsWindowVisible(Pin.Handle)and not IsIconic(Pin.Handle),Phase+': image remains visible and not minimized');
 Check(IsWindowVisible(Tools.Handle)=ToolsVisible,Phase+': toolbar visibility intention is retained');
 Check(IsWindowVisible(Shadow),Phase+': image shadow stays visible');
 Check((R.Left>=20000)and(R.Top>=20000),Phase+': fixture remains offscreen');
 // The actual copy action is routed to our in-process mock writer. This
 // checks the retained image without reading the desktop or clipboard.
 FindButton(0).Click;
 Check((Commands.LeftPixel=ColorToRGB(clRed))and(Commands.RightPixel=ColorToRGB(clLime))and
   (Commands.ImageWidth=240)and(Commands.ImageHeight=140),Phase+': retained pin bitmap preserves synthetic pixels');
end;
procedure Lifecycle(Editing:Boolean);
var W,SettingsWindow:HWND;
begin
 Settings:=TClockSettingsForm.CreateSettings(nil,LoadConfig);Settings.SetBounds(20000,20000,720,540);
 try
  Settings.Show;Pump;OpenPin(Editing);CheckPin('initial');
  W:=Pin.Handle;SettingsWindow:=Settings.Handle;Pin.Close;Pump;Pin:=nil;Tools:=nil;
  Check(not IsWindow(W),'closing a pin releases its own native window');
  Check(IsWindow(SettingsWindow)and IsWindowVisible(SettingsWindow),'closing a pin leaves the settings window open');
  OpenPin(Editing);CheckPin('new pin after independent close');
  Settings.Hide;CheckPin('settings Hide');Settings.ShowRestored;CheckPin('settings restore after Hide');
  SendMessageW(Settings.Handle,WM_SYSCOMMAND,SC_MINIMIZE,0);CheckPin('settings native minimize');
  Settings.ShowRestored;CheckPin('settings restore after minimize');
  WidgetSet.AppRemoveStayOnTopFlags(False);
  try
   Check((GetWindowLongPtrW(Pin.Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0,'application deactivation does not demote the pinned image');
   Check((GetWindowLongPtrW(Tools.Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0,'application deactivation does not demote its toolbar');
  finally WidgetSet.AppRestoreStayOnTopFlags(False);end;
  ShowOwnedPopups(Application.Handle,False);CheckPin('application hides its owned popups');ShowOwnedPopups(Application.Handle,True);
  Windows.ShowWindow(Application.Handle,SW_SHOWMINNOACTIVE);CheckPin('application proxy native minimize');
  Windows.ShowWindow(Application.Handle,SW_SHOWNOACTIVATE);HideTestApplicationWindow;CheckPin('application proxy restore');
  FindMenu(4).Click;Tools.Hide;CheckPin('user folds toolbar',False);
  Settings.Hide;Settings.ShowRestored;CheckPin('settings restore with folded toolbar',False);
  Settings.Close;FreeAndNil(Settings);CheckPin('settings close and destruction',False);
  Settings:=TClockSettingsForm.CreateSettings(nil,LoadConfig);Settings.SetBounds(20000,21000,720,540);
  Settings.Show;CheckPin('new settings window after reopening',False);
  W:=Pin.Handle;Pin.Close;Pump;Check(not IsWindow(W),'pinned image can close independently');Pin:=nil;Tools:=nil;
  Check((Commands.OtherCommands=0)and(Commands.Count>0),'only explicit test copy actions reach the fake writer; no capture or OCR');
 finally if Pin<>nil then begin Pin.Free;Pin:=nil;end;FreeAndNil(Settings);end;
end;
begin
 try
  Profile:=ExpandFileName('lib/pin-window-isolation/profile-'+IntToStr(GetCurrentProcessId));ForceDirectories(Profile);
  OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Profile)));
  Application.Initialize;Application.ShowMainForm:=False;Application.MainFormOnTaskBar:=True;
  WriteLn('PHASE initialized');Flush(Output);
  InitialForeground:=GetForegroundWindow;HideTestApplicationWindow;InitializeTestDesktopServices;
  WriteLn('PHASE isolated services');Flush(Output);
  MessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@Messages,0,GetCurrentThreadId);
  ActivationHook:=SetWindowsHookExW(WH_CBT,@Activation,0,GetCurrentThreadId);
  if(MessageHook=0)or(ActivationHook=0)then RaiseLastOSError;
  Image:=TBitmap.Create;Commands:=TCommands.Create;
  try
   Application.CreateForm(TFixtureMain,Main);WriteLn('PHASE main created');Flush(Output);Image.SetSize(240,140);Image.Canvas.Brush.Color:=clRed;Image.Canvas.FillRect(0,0,120,140);
   Image.Canvas.Brush.Color:=clLime;Image.Canvas.FillRect(120,0,240,140);
   Lifecycle(False);Lifecycle(True);
   Check(GetForegroundWindow=InitialForeground,'offscreen native fixture preserves the user foreground window');
   WriteLn('RESULT ',Checks,' checks, ',Failures,' failures');
  finally Main.Free;Image.Free;Commands.Free;UnhookWindowsHookEx(MessageHook);UnhookWindowsHookEx(ActivationHook);StopTestDesktopServices;
   HideTestApplicationWindow;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));end;
  if Failures<>0 then Halt(1);
 except on E:Exception do begin WriteLn('ERROR ',E.ClassName,': ',E.Message);Halt(1);end;end;
end.
