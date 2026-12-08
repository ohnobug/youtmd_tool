program MainformCaptureContextTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Controls,StdCtrls,ExtCtrls,Classes,SysUtils,Types,Windows,
 Graphics,Math,MainForm,AppLanguage,I18nUI,ScreenSelector,RegionPicker,
 CaptureIcons,TestWindowIsolation;
type
 TDriver=class
 public Errors,Ticks:Integer;Selector:TScreenSelector;Timer:TTimer;
  procedure CloseModal(Sender:TObject);
  procedure AppException(Sender:TObject;E:Exception);
 end;
var Driver:TDriver;Source,Paint:TBitmap;Selector:TScreenSelector;Picker:TRegionPicker;
 Base,OldBase:string;Host,Before:HWND;MessageHook,ActivationHook:HHOOK;
 ModalWnd:HWND;OriginalProc:WNDPROC;R:TRect;Image:TBitmap;A:TCaptureAction;
 I,Checks:Integer;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
function ModalProc(W:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var P:PWindowPos;
begin
 Result:=CallWindowProcW(OriginalProc,W,Msg,WP,LP);
 if Msg=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(LP);P^.x:=20000;P^.y:=20000;P^.flags:=P^.flags and not SWP_NOMOVE;end;
 if Msg=WM_NCDESTROY then begin ModalWnd:=0;OriginalProc:=nil;end;
end;
function OwnMessages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;C:TWinControl;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);C:=FindControl(M^.hwnd);
  if(C is TScreenSelector)and(ModalWnd=0)then begin ModalWnd:=M^.hwnd;OriginalProc:=WNDPROC(SetWindowLongPtrW(ModalWnd,GWLP_WNDPROC,PtrInt(@ModalProc)));SetWindowLongPtrW(ModalWnd,GWL_EXSTYLE,GetWindowLongPtrW(ModalWnd,GWL_EXSTYLE)or WS_EX_NOACTIVATE);end;
 end;
 Result:=CallNextHookEx(MessageHook,Code,WP,LP);
end;
function NoActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if Code=HCBT_ACTIVATE then Exit(1);Result:=CallNextHookEx(ActivationHook,Code,WP,LP);end;
procedure TDriver.CloseModal(Sender:TObject);
begin
 Inc(Ticks);if Selector=nil then Exit;
 WriteLn('MODAL tick ',Ticks,' ppi=',Selector.PixelsPerInch,' font=',Selector.Font.PixelsPerInch,' width=',Selector.Width);Flush(Output);
 Selector.ModalResult:=mrCancel;Timer.Enabled:=False;
end;
procedure TDriver.AppException(Sender:TObject;E:Exception);
begin
 Inc(Errors);WriteLn('APP_EXCEPTION ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);Flush(Output);
 if Selector<>nil then Selector.ModalResult:=mrCancel;
end;
procedure LogFont(const Title:string;F:TCustomForm);
begin WriteLn(Title,' ppi=',F.PixelsPerInch,' fontPPI=',F.Font.PixelsPerInch,' size=',F.Font.Size,' height=',F.Font.Height,' handle=',F.Handle);Flush(Output);end;
begin
 Driver:=nil;Selector:=nil;Picker:=nil;Source:=nil;Paint:=nil;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 try
  Check(FindCmdLineSwitch('preview'),'fixture requires -preview to suppress tray and production configuration callback');
  Base:=ExpandFileName('lib\mainform-capture-context\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  Application.Scaled:=True;Application.Initialize;InitializeApplicationLanguage;InitializeDialogLanguage;
  Application.ShowMainForm:=False;Application.MainFormOnTaskBar:=True;
  Host:=HWND(InitializeTestDesktopServices);HideTestApplicationWindow;Before:=GetForegroundWindow;
  WriteLn('APPLICATION ppi=',Screen.PixelsPerInch,' FPU=',Get8087CW,' SSE=',GetSSECSR);Flush(Output);
  Application.CreateForm(TCountdownForm,CountdownForm);CountdownForm.SetBounds(20000,20000,CountdownForm.Width,CountdownForm.Height);
  for I:=0 to CountdownForm.ComponentCount-1 do if CountdownForm.Components[I]is TTimer then TTimer(CountdownForm.Components[I]).Enabled:=False;
  Check(Application.MainForm=CountdownForm,'real countdown form is Application.MainForm');LogFont('MAIN',CountdownForm);HideTestApplicationWindow;
  // Explicit diagnostic fault injection only; the ordinary run never changes
  // either PPI. This distinguishes a suspected zero-PPI cause from UPX.
  if FindCmdLineSwitch('zero-font-ppi')then begin CountdownForm.Font.PixelsPerInch:=0;LogFont('FORCED_ZERO_FONT',CountdownForm);end;
  if FindCmdLineSwitch('zero-main-ppi')then begin CountdownForm.PixelsPerInch:=0;LogFont('FORCED_ZERO_FORM',CountdownForm);end;
  Driver:=TDriver.Create;Driver.Timer:=TTimer.Create(nil);Driver.Timer.Enabled:=False;Driver.Timer.Interval:=30;Driver.Timer.OnTimer:=@Driver.CloseModal;Application.OnException:=@Driver.AppException;
  Source:=TBitmap.Create;Source.SetSize(640,360);Source.Canvas.Brush.Color:=clSkyBlue;Source.Canvas.FillRect(0,0,640,360);
  Paint:=TBitmap.Create;Paint.SetSize(640,360);
  MessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@OwnMessages,0,GetCurrentThreadID);ActivationHook:=SetWindowsHookExW(WH_CBT,@NoActivation,0,GetCurrentThreadID);
  Check((MessageHook<>0)and(ActivationHook<>0),'thread-local hooks isolate own modal positioning and activation');
  for I:=0 to 2 do begin
   WriteLn('CREATE_SELECTOR mode=',I);Flush(Output);Selector:=TScreenSelector.CreateSelector(TSelectMode(I),Source,20000,20000);Driver.Selector:=Selector;LogFont('SELECTOR',Selector);
   try
    Selector.PaintTo(Paint.Canvas,0,0);Check(True,'synthetic selector paints without a desktop capture');
    // Call the same LCL modal mechanism directly. Execute would enable the
    // real pointer/Alt inspector timer; this diagnostic must not read inputs.
    Driver.Timer.Enabled:=True;
    Check(Selector.ShowModal=mrCancel,'actual LCL ShowModal returns Cancel');Check(not Selector.Visible,'modal selector is hidden after Cancel');
   finally Driver.Timer.Enabled:=False;Driver.Selector:=nil;FreeAndNil(Selector);end;
  end;
  for I:=0 to 1 do begin
   WriteLn('CREATE_PICKER mode=',I);Flush(Output);
   if I=0 then Picker:=TRegionPicker.CreatePicker(Types.Rect(20000,20000,20640,20360),'开始录屏',True)
   else Picker:=TRegionPicker.CreatePicker(Types.Rect(20000,20000,21920,21032),'开始推流',True);
   try LogFont('PICKER',Picker);LogFont('HEADER',Picker.Toolbar);Picker.ShowPicker;Picker.Toolbar.PaintTo(Paint.Canvas,0,0);Check(not Picker.Visible and not IsWindowVisible(Picker.Toolbar.Handle),'offscreen recording and live frame construction/paint remain hidden');finally FreeAndNil(Picker);end;
  end;
  for I:=0 to 29 do DrawCaptureIcon(Paint.Canvas,Types.Rect(4+I*20,4,20+I*20,24),I,clBlack,clWhite);
  Check(Driver.Errors=0,'no LCL application exception in real MainForm context');HideTestApplicationWindow;
  Check(not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'application proxy remains hidden');Check(GetForegroundWindow=Before,'own fixture never changes user foreground');
  WriteLn('PASS ',Checks,' real MainForm synthetic capture/modal/context checks');
 except on E:Exception do begin WriteLn('EXCEPTION ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);if MessageHook<>0 then UnhookWindowsHookEx(MessageHook);
 Application.OnException:=nil;if Driver<>nil then Driver.Timer.Free;Driver.Free;Picker.Free;Selector.Free;Paint.Free;Source.Free;
 FreeAndNil(CountdownForm);StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldBase)));
end.
