program ProductionPickerContextTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,ExtCtrls,Controls,
 AppLanguage,I18nUI,ToolsConfig,MainForm,ScreenSelector,RegionPicker,TestWindowIsolation;
var Main:TCountdownForm;Selector:TScreenSelector;Frame:TRegionPicker;Source,Target:TBitmap;
 C:TDesktopToolsConfig;Base,Previous:string;I,Checks:Integer;
procedure Check(OK:Boolean;const Detail:string);begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);end;
begin
 if not FindCmdLineSwitch('preview')then begin WriteLn('Use --preview to suppress the real tray icon');Halt(2);end;
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\live-hotfix\main-context-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 Main:=nil;Selector:=nil;Frame:=nil;Source:=nil;Target:=nil;
 try
  try
   Application.Scaled:=True;Application.Initialize;Application.ShowMainForm:=False;Application.MainFormOnTaskBar:=True;SelectApplicationLanguage('zh-TW');InitializeDialogLanguage;
   C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';SaveToolsConfig(C);
   InitializeTestDesktopServices;HideTestApplicationWindow;Application.CreateForm(TCountdownForm,Main);
   for I:=0 to Main.ComponentCount-1 do if Main.Components[I]is TTimer then TTimer(Main.Components[I]).Enabled:=False;
   Main.Position:=poDesigned;Main.SetBounds(20000,20000,Main.Width,Main.Height);
   Check((Application.MainForm=Main)and not Main.Visible,'real production main-form context stays hidden with no active global shortcuts');
   Source:=TBitmap.Create;Source.SetSize(320,180);Source.Canvas.Brush.Color:=clTeal;Source.Canvas.FillRect(Source.Canvas.ClipRect);Target:=TBitmap.Create;
   Selector:=TScreenSelector.CreateSelector(smScreenshot,Source,0,0);Selector.Position:=poDesigned;Selector.SetBounds(20000,20000,320,180);Selector.HandleNeeded;
   Target.SetSize(320,180);Selector.PaintTo(Target.Canvas,0,0);Check(not Selector.Visible,'F1 selector constructs and paints from synthetic pixels in real main-form context');
   Frame:=TRegionPicker.CreatePicker(Types.Rect(0,0,1920,1032),Tr('开始推流'),True);Target.SetSize(Frame.Toolbar.Width,Frame.Toolbar.Height);Frame.Toolbar.PaintTo(Target.Canvas,0,0);
   Check(not IsWindowVisible(Frame.Handle)and not IsWindowVisible(Frame.Toolbar.Handle),'F3 full-desktop frame and actual toolbar paint without display or capture');
   WriteLn('PASS ',Checks,' production-context picker construction and paint checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Frame.Free;Selector.Free;Target.Free;Source.Free;Main.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
