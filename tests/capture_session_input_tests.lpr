program CaptureSessionInputTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,
 AppLanguage,ToolsConfig,DesktopTools,RegionPicker,ScreenSelector,TestWindowIsolation;
type
 TSelector=class(TScreenSelector)
 public function ShowModal:Integer;override;end;
 TTools=class(TDesktopTools)
 public Captures:Integer;
 protected function CreateScreenshotSelector:TScreenSelector;override;
  function CreateLivePicker(const Bounds:TRect):TRegionPicker;override;
  function CreateRecordingPicker(const Bounds:TRect):TRegionPicker;override;
  function InteractiveSessionWindows:Boolean;override;
 end;
var Owner,Editor:TForm;Tools:TTools;C:TDesktopToolsConfig;Previous,Base:string;
 Checks,I:Integer;Key:Word;Pin:TButton;Foreground:HWND;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);end;
function TSelector.ShowModal:Integer;
begin
 OnMouseDown(Self,mbLeft,[],40,40);OnMouseMove(Self,[ssLeft],340,240);
 OnMouseUp(Self,mbLeft,[],340,240);Result:=ModalResult;
end;
function TTools.CreateScreenshotSelector:TScreenSelector;
var B:TBitmap;
begin
 Inc(Captures);B:=TBitmap.Create;
 try B.SetSize(640,480);B.Canvas.Brush.Color:=clWhite;B.Canvas.FillRect(0,0,640,480);
  Result:=TSelector.CreateSelector(smScreenshot,B,20000,20000);
 finally B.Free;end;
end;
function TTools.CreateLivePicker(const Bounds:TRect):TRegionPicker;
begin Result:=TRegionPicker.CreatePicker(Bounds,'开始推流',True);end;
function TTools.CreateRecordingPicker(const Bounds:TRect):TRegionPicker;
begin Result:=TRegionPicker.CreatePicker(Bounds,'开始录屏',True);end;
function TTools.InteractiveSessionWindows:Boolean;begin Result:=False;end;
function FindEditor:TForm;
var J:Integer;
begin Result:=nil;for J:=0 to Screen.FormCount-1 do if Screen.Forms[J].Caption=Tr('截图编辑')then Exit(Screen.Forms[J]);end;
procedure CheckSuspended(Value:Boolean;const Detail:string);
begin Check((Tools.LivePicker.InputSuspended=Value)and(Tools.RecordPicker.InputSuspended=Value),Detail);end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\capture-session-input\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));
 ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 Owner:=nil;Tools:=nil;Editor:=nil;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;SelectApplicationLanguage('zh-CN');Foreground:=GetForegroundWindow;
   C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';
   C.SaveScreenshotHistory:=False;C.ScreenshotDir:=Base+'\shots';C.RecordDir:=Base+'\records';SaveToolsConfig(C);
   Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.HandleNeeded;Tools:=TTools.Create(Owner,nil);
   Tools.LiveVideo(nil);Tools.RecordVideo(nil);
   Check((Tools.LivePicker<>nil)and(Tools.RecordPicker<>nil),'both capture sessions use real hidden region pickers');
   Tools.Capture(nil);Editor:=FindEditor;
   Check((Editor<>nil)and ScreenshotEditingActive,'releasing a synthetic selection creates the real asynchronous screenshot editor');
   CheckSuspended(True,'both frame input owners remain suspended after modal selection has returned');
   Check(not Editor.Visible,'synthetic editor is never shown on the user desktop');
   Tools.Capture(nil);Check(Tools.Captures=1,'a second capture stays blocked while asynchronous editing is active');
   Tools.Poll;CheckSuspended(True,'normal polling preserves input suspension throughout editing');
   Key:=VK_ESCAPE;Editor.OnKeyDown(Editor,Key,[]);Editor:=nil;
   Application.ProcessMessages;Application.ProcessMessages;
   Check(not ScreenshotEditingActive,'Escape finishes the real temporary edit session');
   Tools.Poll;CheckSuspended(False,'polling restores both frame input owners only after editing ends');
   Tools.Capture(nil);Editor:=FindEditor;Check((Editor<>nil)and(Tools.Captures=2),'capture becomes available again after cancellation');
   Pin:=nil;for I:=0 to Editor.ComponentCount-1 do if(Editor.Components[I]is TButton)and(TButton(Editor.Components[I]).Tag=8)then Pin:=TButton(Editor.Components[I]);
   Check(Pin<>nil,'real screenshot editor exposes its explicit pin action');Pin.Click;
   Check(not ScreenshotEditingActive,'explicit pin ends temporary editing without destroying the image');
   Tools.Poll;CheckSuspended(False,'a pinned image no longer suspends live or recording input');
   Editor.Close;Editor:=nil;Application.ProcessMessages;Application.ProcessMessages;HideTestApplicationWindow;
   Check(not IsWindowVisible(Tools.LivePicker.Handle)and not IsWindowVisible(Tools.RecordPicker.Handle),'no synthetic frame is revealed by polling or capture completion');
   Check(GetForegroundWindow=Foreground,'asynchronous capture lifecycle preserves the user foreground');
   WriteLn('PASS ',Checks,' asynchronous capture input lifecycle checks; no desktop capture or input');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Editor.Free;Tools.Free;Owner.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
