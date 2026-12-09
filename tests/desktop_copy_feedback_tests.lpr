program DesktopCopyFeedbackTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,ExtCtrls,Graphics,
 DesktopTools,ScreenSelector,RegionPicker,ToolsConfig,AppConfig,RecordingLibrary,
 TestWindowIsolation,CopyFeedback;
type
 TSelector=class(TScreenSelector)
 public Direct:Boolean;function ShowModal:Integer;override;
 end;
 TFlow=class(TDesktopTools)
 public Source:TBitmap;FailWrites,Direct:Boolean;Reports,Successes,Failures,ImageWrites,TextWrites,RegionCaptures,PinReports:Integer;
  LastSuccess:Boolean;LastDetail,LastText:string;HistoryAtReport:Integer;
  procedure Feedback(const Event:TCopyFeedbackEvent);
 protected
  procedure GetLiveInterfaces(List:TStrings);override;
  function InteractiveSessionWindows:Boolean;override;
  function CreateScreenshotSelector:TScreenSelector;override;
  function CreateRecordingPicker(const Bounds:TRect):TRegionPicker;override;
  function CaptureRegionForClipboard(const Bounds:TRect):TBitmap;override;
  procedure WriteScreenshotClipboard(Image:TBitmap);override;
  procedure WriteLiveClipboard(const Text:string);override;
  procedure ReportCopy(Success:Boolean;const Detail:string='';Anchor:TControl=nil);override;
 end;
var Flow:TFlow;Owner,Editor,OCRForm:TForm;Picture:TPaintBox;Memo:TMemo;CopyTextButton:TButton;
 Config:TDesktopToolsConfig;OldProfile,Base:string;Checks,I,Before,Images,Failures,History,Reports:Integer;
 OldSink:TCopyFeedbackSink;EditorWindow:HWND;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
function HistoryCount:Integer;
var L:TRecordingLibrary;
begin L:=TRecordingLibrary.Create(ConfigFileName);try Result:=L.Count;finally L.Free;end;end;
function TSelector.ShowModal:Integer;
var K:Word;
begin
 OnMouseDown(Self,mbLeft,[],20,20);OnMouseMove(Self,[ssLeft],80,70);OnMouseUp(Self,mbLeft,[],80,70);
 if Direct then begin K:=Ord('C');OnKeyDown(Self,K,[ssCtrl]);end;Result:=ModalResult;
end;
procedure TFlow.GetLiveInterfaces(List:TStrings);begin List.Clear;List.Add('127.0.0.1');end;
function TFlow.InteractiveSessionWindows:Boolean;begin Result:=False;end;
function TFlow.CreateScreenshotSelector:TScreenSelector;
var S:TSelector;
begin S:=TSelector.CreateSelector(smScreenshot,Source,24000,24000);S.Direct:=Direct;Result:=S;end;
function TFlow.CreateRecordingPicker(const Bounds:TRect):TRegionPicker;
begin Result:=TRegionPicker.CreatePicker(Bounds,'开始录屏',True);end;
function TFlow.CaptureRegionForClipboard(const Bounds:TRect):TBitmap;
begin Inc(RegionCaptures);Result:=TBitmap.Create;Result.Assign(Source);end;
procedure TFlow.WriteScreenshotClipboard(Image:TBitmap);
begin Inc(ImageWrites);if FailWrites then raise Exception.Create('isolated image writer refusal');end;
procedure TFlow.WriteLiveClipboard(const Text:string);
begin Inc(TextWrites);if FailWrites then raise Exception.Create('isolated text writer refusal');LastText:=Text;end;
procedure TFlow.ReportCopy(Success:Boolean;const Detail:string;Anchor:TControl);
begin Inc(Reports);LastSuccess:=Success;LastDetail:=Detail;if Success then Inc(Successes)else Inc(Failures);HistoryAtReport:=HistoryCount;end;
procedure TFlow.Feedback(const Event:TCopyFeedbackEvent);
begin Inc(PinReports);LastSuccess:=Event.Success;LastDetail:=Event.Text;end;
procedure OpenEditor;
var J:Integer;
begin
 Flow.Direct:=False;Flow.Capture(nil);Editor:=nil;Picture:=nil;
 for J:=0 to Screen.FormCount-1 do if Screen.Forms[J].ClassName='TPinForm'then Editor:=Screen.Forms[J];
 if Editor=nil then raise Exception.Create('capture editor missing');EditorWindow:=Editor.Handle;
 for J:=0 to Editor.ComponentCount-1 do if Editor.Components[J]is TPaintBox then Picture:=TPaintBox(Editor.Components[J]);
 Check((Picture<>nil)and not Editor.Visible,'pin failure test uses its real hidden editing window');
end;
begin
 Application.Initialize;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\desktop-copy-feedback\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Owner:=nil;Flow:=nil;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;
   Config:=LoadToolsConfig;Config.ScreenshotKey:='';Config.RecordKey:='';Config.RecordStopKey:='';Config.RecordPauseKey:='';Config.LiveKey:='';Config.LiveStopKey:='';
   Config.ScreenshotDir:=Base+'\shots';Config.RecordDir:=Base+'\movies';Config.SaveScreenshotHistory:=True;Config.LiveAddress:='127.0.0.1';Config.LiveAccessKey:='';SaveToolsConfig(Config);
   Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.SetBounds(24000,24000,100,80);
   Flow:=TFlow.Create(Owner,nil);Flow.Source:=TBitmap.Create;Flow.Source.SetSize(100,90);Flow.Source.Canvas.Brush.Color:=clLime;Flow.Source.Canvas.FillRect(0,0,100,90);
   OldSink:=SetCopyFeedbackSink(@Flow.Feedback);
   Flow.FailWrites:=False;Before:=Flow.Reports;
   Check(Flow.CopyLiveURL and(Flow.Reports=Before+1)and Flow.LastSuccess and(Flow.LastText='http://127.0.0.1:8765/'),'live root URL success reports exactly once after the fake writer succeeds');
   Flow.FailWrites:=True;Before:=Flow.Reports;
   Check(not Flow.CopyLiveURL and(Flow.Reports=Before+1)and not Flow.LastSuccess and(Flow.LastDetail<>''),'live clipboard refusal reports exactly one visible failure and no success');
   OCRForm:=nil;for I:=0 to Screen.FormCount-1 do if Screen.Forms[I].Name='OCRResultWindow'then OCRForm:=Screen.Forms[I];
   if OCRForm=nil then raise Exception.Create('legacy OCR form missing');Memo:=nil;CopyTextButton:=nil;
   for I:=0 to OCRForm.ComponentCount-1 do begin if OCRForm.Components[I]is TMemo then Memo:=TMemo(OCRForm.Components[I]);if OCRForm.Components[I]is TButton then CopyTextButton:=TButton(OCRForm.Components[I]);end;
   if(Memo=nil)or(CopyTextButton=nil)then raise Exception.Create('legacy OCR controls missing');Memo.Text:='合成识别文本 🙂';
   Flow.FailWrites:=False;Before:=Flow.Reports;CopyTextButton.Click;
   Check((Flow.Reports=Before+1)and Flow.LastSuccess and(Flow.LastText=Memo.Text),'legacy OCR text copy reports success after writing the exact text');
   Flow.FailWrites:=True;Before:=Flow.Reports;CopyTextButton.Click;
   Check((Flow.Reports=Before+1)and not Flow.LastSuccess,'legacy OCR copy failure cannot present a success feedback');
   Flow.RecordVideo(nil);Check((Flow.RecordPicker<>nil)and not Flow.RecordPicker.Visible,'region-copy fixture never displays a recording frame');
   Flow.FailWrites:=False;Before:=Flow.Reports;Flow.RecordPicker.OnAction(Flow.RecordPicker,rcCopyRegion);
   Check((Flow.RegionCaptures=1)and(Flow.Reports=Before+1)and Flow.LastSuccess,'copy region uses the synthetic capture seam and reports one successful image write');
   Flow.FailWrites:=True;Before:=Flow.Reports;Flow.RecordPicker.OnAction(Flow.RecordPicker,rcCopyRegion);
   Check((Flow.RegionCaptures=2)and(Flow.Reports=Before+1)and not Flow.LastSuccess,'copy region failure is reported without success or real desktop capture');
   Flow.Direct:=True;Flow.FailWrites:=True;History:=HistoryCount;Before:=Flow.Reports;Images:=Flow.ImageWrites;Flow.Capture(nil);
   Check((Flow.ImageWrites=Images+1)and(Flow.Reports=Before+1)and not Flow.LastSuccess,'direct selector copy dispatches one clipboard write and one failure feedback');
   Check(HistoryCount=History,'failed direct selector copy does not create a screenshot history record');
   Flow.FailWrites:=False;Before:=Flow.Reports;Flow.Capture(nil);
   Check((Flow.Reports=Before+1)and Flow.LastSuccess and(HistoryCount=History+1)and(Flow.HistoryAtReport=History+1),'direct selector success archives only after copying and then reports success once');
   OpenEditor;History:=HistoryCount;Before:=Flow.PinReports;Reports:=Flow.Reports;Flow.FailWrites:=True;Picture.OnDblClick(Picture);
   Check((Flow.PinReports=Before+1)and not Flow.LastSuccess and(Flow.Reports=Reports),'pin receives the rethrown write failure and owns its one failure notification');
   Check(IsWindow(EditorWindow)and(HistoryCount=History),'failed pin copy preserves the editing window and does not archive unfinished pixels');
   Flow.FailWrites:=False;Before:=Flow.PinReports;Picture.OnDblClick(Picture);Application.ProcessMessages;Editor:=nil;
   Check((Flow.PinReports=Before+1)and Flow.LastSuccess and(Flow.Reports=Reports)and not IsWindow(EditorWindow),'pin success emits its own single notification without a duplicate controller toast');
   Check(HistoryCount=History+1,'retrying a failed pin copy archives exactly the successful final image');
   Check(TestApplicationWindowIsolated and TestDesktopWidgetsMatch and not CopyFeedbackSnapshot.Visible,'all feedback is isolated; no user clipboard, toast or desktop pixels are accessed');
   WriteLn('PASS ',Checks,' real copy-command success failure ordering and feedback checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally
  if Flow<>nil then begin Flow.Source.Free;Flow.Free;end;SetCopyFeedbackSink(OldSink);Owner.Free;StopTestDesktopServices;
  SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));
 end;
end.
