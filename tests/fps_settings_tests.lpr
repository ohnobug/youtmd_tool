program FPSSettingsTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,Spin,
 SettingsDialog,AppConfig,ToolsConfig,V16Style,TestWindowIsolation;
var F:TClockSettingsForm;RecordRate:TV16Combo;LiveRate:TV16NumberEdit;Legacy:TSpinEdit;
 C,Loaded:TDesktopToolsConfig;OldProfile,Base,Error,Before:string;Checks,Rate,PPI:Integer;Failed:Boolean;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
procedure OpenSettings;
begin
 F:=TClockSettingsForm.CreateSettings(nil,LoadConfig);F.ShowInTaskbar:=stNever;F.Position:=poDesigned;F.SetBounds(24000,24000,F.Width,F.Height);
 RecordRate:=TV16Combo(F.FindComponent('RecordFrameRate'));LiveRate:=TV16NumberEdit(F.FindComponent('LiveFrameRate'));Legacy:=TSpinEdit(F.FindComponent('RecordFrameRateLegacy'));
end;
procedure Fits(Control:TWinControl);
var DC:HDC;Old:HGDIOBJ;Size:TSize;R:TRect;
begin
 Control.HandleNeeded;DC:=GetDC(Control.Handle);
 try
  Old:=SelectObject(DC,HGDIOBJ(SendMessage(Control.Handle,WM_GETFONT,0,0)));
  try GetTextExtentPoint32W(DC,'240',3,Size);finally SelectObject(DC,Old);end;
  GetClientRect(Control.Handle,R);
  Check(Size.cx+4<R.Right-R.Left,'three-digit FPS fits the real native text viewport at '+IntToStr(F.PixelsPerInch));
  Check((Control.Left>=0)and(Control.Top>=0)and(Control.Left+Control.Width<=Control.Parent.ClientWidth)and(Control.Top+Control.Height<=Control.Parent.ClientHeight),'FPS field remains inside its existing input/card geometry at '+IntToStr(F.PixelsPerInch));
 finally ReleaseDC(Control.Handle,DC);end;
end;
begin
 Application.Initialize;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\fps-settings\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));F:=nil;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;C:=LoadToolsConfig;
   Check((C.RecordFPS=30)and(C.LiveFPS=15),'raising upper limits preserves the original recording/live defaults');
   C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';SaveToolsConfig(C);OpenSettings;
   Check((RecordRate<>nil)and(LiveRate<>nil)and(Legacy<>nil),'recording and live FPS are real existing native fields');
   Check((Legacy.MinValue=1)and(Legacy.MaxValue=240),'recording numeric backing field permits the full 1 through 240 range');
   Check((RecordRate.Text='30')and(LiveRate.Text='15'),'opening settings leaves existing default choices unchanged');
   for Rate in[90,120,144,165,240]do begin
    Check(RecordRate.Items.IndexOf(IntToStr(Rate))>=0,'recording exposes the '+IntToStr(Rate)+' FPS preset');
    RecordRate.ItemIndex:=RecordRate.Items.IndexOf(IntToStr(Rate));LiveRate.Text:=IntToStr(Rate);
    C:=F.ToolsValue;Check((C.RecordFPS=Rate)and(C.LiveFPS=Rate)and ValidateToolsConfig(C,Error),'native fields and shared validation accept target '+IntToStr(Rate)+' FPS');
    SaveToolsConfig(C);Loaded:=LoadToolsConfig;Check((Loaded.RecordFPS=Rate)and(Loaded.LiveFPS=Rate),'high FPS survives actual JSON persistence and reload '+IntToStr(Rate));
   end;
   RecordRate.Text:='1';LiveRate.Text:='1';C:=F.ToolsValue;Check((C.RecordFPS=1)and(C.LiveFPS=1)and ValidateToolsConfig(C,Error),'the existing one-FPS lower bound remains supported');
   LiveRate.Text:='0';Failed:=False;try Rate:=LiveRate.Value;except on EConvertError do Failed:=True;end;Check(Failed,'zero live FPS is rejected by the native input');
   LiveRate.Text:='241';Failed:=False;try Rate:=LiveRate.Value;except on EConvertError do Failed:=True;end;Check(Failed,'live FPS above 240 is rejected by the native input');
   LiveRate.Text:='240';RecordRate.Text:='241';C:=F.ToolsValue;Check(not ValidateToolsConfig(C,Error),'recording text above 240 cannot pass shared save validation');
   RecordRate.Text:='59';LiveRate.Text:='27';SaveToolsConfig(F.ToolsValue);FreeAndNil(F);OpenSettings;
   Check((RecordRate.Text='59')and(RecordRate.Items.IndexOf('59')>=0)and(LiveRate.Text='27'),'old non-preset recording/live choices survive reopening without clearing');
   RecordRate.ItemIndex:=RecordRate.Items.IndexOf('240');LiveRate.Text:='240';
   for PPI in[96,144,192]do begin
    if F.PixelsPerInch<>PPI then F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);
    F.SelectToolPage(3);Fits(RecordRate);Before:=RecordRate.Text;
    SendMessage(RecordRate.Handle,WM_MOUSEWHEEL,WPARAM(120 shl 16),0);
    Check(RecordRate.Text=Before,'closed recording FPS dropdown ignores selection changes from the wheel at '+IntToStr(PPI));
    F.SelectToolPage(4);Fits(LiveRate);Before:=LiveRate.Text;
    SendMessage(LiveRate.Handle,WM_MOUSEWHEEL,WPARAM(120 shl 16),0);
    Check(LiveRate.Text=Before,'plain live FPS input is not altered by the wheel at '+IntToStr(PPI));
   end;
   Check(not F.Visible and not IsWindowVisible(F.Handle)and TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'FPS tests keep every surface and clock host isolated from the user desktop');
   WriteLn('PASS ',Checks,' high-FPS native UI, validation, persistence and geometry checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally F.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));end;
end.
