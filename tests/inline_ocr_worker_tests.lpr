program InlineOCRWorkerTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,Graphics,
 DesktopTools,ScreenSelector,OCRTextLayer,ToolsConfig,TestWindowIsolation;
type
 TSelector=class(TScreenSelector)public DirectOCR:Boolean;function ShowModal:Integer;override;end;
 TTools=class(TDesktopTools)
 public Source:TBitmap;DirectOCR:Boolean;function PendingOCR:Boolean;
 protected function CreateScreenshotSelector:TScreenSelector;override;
  function InteractiveSessionWindows:Boolean;override;
 end;
var Tools:TTools;Owner,Editor,ResultForm:TForm;Layer:TOCRTextLayer;B,Rendered:TBitmap;
 I,Checks:Integer;Deadline:QWord;Key:Word;Base,Previous:string;Extract:TButton;Initial,Bounds,Overlap:TRect;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create('FAIL '+S);WriteLn('PASS ',S);Flush(Output);end;
function TSelector.ShowModal:Integer;
var K:Integer;
begin
 OnMouseDown(Self,mbLeft,[],1,1);OnMouseMove(Self,[ssLeft],898,238);OnMouseUp(Self,mbLeft,[],898,238);
 if DirectOCR then for K:=0 to ComponentCount-1 do if(Components[K]is TButton)and(TButton(Components[K]).Tag=2)then TButton(Components[K]).Click;
 Result:=ModalResult;
end;
function TTools.CreateScreenshotSelector:TScreenSelector;
var S:TSelector;
begin S:=TSelector.CreateSelector(smScreenshot,Source,24000,24000);S.DirectOCR:=DirectOCR;Result:=S;end;
function TTools.InteractiveSessionWindows:Boolean;begin Result:=False;end;
function TTools.PendingOCR:Boolean;begin Result:=OCRPending;end;
begin
 try
  Application.Initialize;HideTestApplicationWindow;
  if not OcrComponentsReady then begin WriteLn('SKIP optional offline OCR runtime is not installed');Halt(0);end;
  Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\inline-ocr-worker-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);
  SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));InitializeTestDesktopServices;
  Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.Position:=poDesigned;Owner.SetBounds(24000,24000,300,200);
  B:=TBitmap.Create;Rendered:=TBitmap.Create;Tools:=nil;Editor:=nil;
  try
   B.SetSize(900,240);B.Canvas.Brush.Color:=clWhite;B.Canvas.FillRect(0,0,900,240);
   B.Canvas.Font.Name:='Microsoft YaHei UI';B.Canvas.Font.Height:=-32;B.Canvas.Font.Color:=clBlack;
   B.Canvas.TextOut(28,24,'原位选择与复制 OCR');B.Canvas.TextOut(28,94,'Hello OCR 12345');B.Canvas.TextOut(28,164,'跨行拖选，Ctrl+C 复制文字。');
   Tools:=TTools.Create(Owner,nil);Tools.Source:=B;Tools.Capture(nil);Extract:=nil;ResultForm:=nil;
   for I:=0 to Screen.FormCount-1 do begin
    if Screen.Forms[I].Caption='截图编辑'then Editor:=Screen.Forms[I];
    if Screen.Forms[I].Name='OCRResultWindow'then ResultForm:=Screen.Forms[I];
   end;
   Check((Editor<>nil)and(ResultForm<>nil),'real capture flow creates the editor and dormant text window');
   Check(not Editor.Visible,'full OCR pipeline fixture never displays on the user desktop');Initial:=Editor.BoundsRect;
   for I:=0 to Editor.ComponentCount-1 do if(Editor.Components[I]is TButton)and(TButton(Editor.Components[I]).Tag=2)then Extract:=TButton(Editor.Components[I]);
   Check(Extract<>nil,'real capture toolbar exposes extraction');Extract.Click;
   Check(not Extract.Enabled and not ResultForm.Visible,'recognition stays in place without opening a separate result popup');
   Layer:=TOCRTextLayer(Editor.FindComponent('ScreenshotOCRText'));Deadline:=GetTickCount64+45000;
   repeat Tools.Poll;Application.ProcessMessages;Sleep(10);until(Layer.Document<>nil)or(GetTickCount64>=Deadline);
   Check((Layer.Document<>nil)and(Layer.Document.Count>0),'actual PP-OCR worker publishes positioned characters through DesktopTools.Poll');
   Check(Pos('Hello',UTF8Encode(Layer.Document.Text))>0,'native overlay contains the actual recognized English result');
   Check(Pos('复制',UTF8Encode(Layer.Document.Text))>0,'native overlay contains actual recognized Chinese');
   Check(Extract.Enabled and Layer.Visible,'completed OCR enables cached text/image switching');
   Check((Layer.Width=Editor.Width)and(Layer.Height=Editor.Height)and(Layer.Width>100),
     'actual text overlay covers the original image at its full native size');
   Check(not ResultForm.Visible,'async completion never substitutes a floating text window for the inline layer');
   Check(EqualRect(Initial,Editor.BoundsRect),'full inference preserves the original screenshot coordinates');
   Key:=Ord('A');Layer.HandleSelectionKey(Key,[ssCtrl]);Check(Pos('Hello',Layer.SelectedText)>0,'actual recognized text is selectable without another inference');
   // PaintTo skips hidden HWNDs. Show only this own offscreen fixture so the
   // visual assertion tests real native painting rather than an empty bitmap.
   SetWindowLongPtrW(Editor.Handle,GWL_EXSTYLE,(GetWindowLongPtrW(Editor.Handle,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
   SetWindowPos(Editor.Handle,0,Initial.Left,Initial.Top,Initial.Right-Initial.Left,Initial.Bottom-Initial.Top,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
   Editor.Visible:=True;ShowWindow(Editor.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;HideTestApplicationWindow;
   GetWindowRect(Editor.Handle,Bounds);
   for I:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Overlap,Bounds,Screen.Monitors[I].BoundsRect),'render fixture remains outside monitor '+IntToStr(I));
   Rendered.SetSize(Layer.Width,Layer.Height);Layer.PaintTo(Rendered.Canvas,0,0);
   Check(ColorToRGB(Rendered.Canvas.Pixels[1,1])=$FFFFFF,'native text layer actually paints its original white image background');
   with TPortableNetworkGraphic.Create do try Assign(Rendered);SaveToFile(Base+'\selected.png');finally Free;end;
   Extract.Click;Check(not Layer.Visible,'actual inference can switch back to the source image');Extract.Click;
   Check(Layer.Visible,'cached actual result restores selectable text');
   Editor.Free;Editor:=nil;TMemo(ResultForm.FindComponent('OCRResultText')).Text:='用户保留的文本';Tools.DirectOCR:=True;Tools.Capture(nil);
   for I:=0 to Screen.FormCount-1 do if Screen.Forms[I].Caption='截图编辑'then Editor:=Screen.Forms[I];
   Check(Editor<>nil,'direct OCR from the initial selector retains an inline source editor');
   Extract:=nil;for I:=0 to Editor.ComponentCount-1 do if(Editor.Components[I]is TButton)and(TButton(Editor.Components[I]).Tag=2)then Extract:=TButton(Editor.Components[I]);
   Check((Extract<>nil)and not Extract.Enabled,'direct selector OCR starts one real recognition job');
   Check(TMemo(ResultForm.FindComponent('OCRResultText')).Text='用户保留的文本','inline recognition does not replace text retained in the separate result editor');
   Editor.Free;Editor:=nil;Deadline:=GetTickCount64+45000;
   repeat Tools.Poll;Application.ProcessMessages;Sleep(10);until not Tools.PendingOCR or(GetTickCount64>=Deadline);
   Check(not Tools.PendingOCR,'a closed source can finish background inference without dereferencing its old image');
   Check(TMemo(ResultForm.FindComponent('OCRResultText')).Text='用户保留的文本','late inline completion preserves independently edited result text');
   Check(not ResultForm.Visible,'late inference never opens a dismissed screenshot or its text popup');
   Tools.PrepareQuit;Check(not ResultForm.Visible,'shutdown keeps the dormant text window closed');
   WriteLn('PASS ',Checks,' real PP-OCR native capture-to-selection checks');WriteLn('IMAGE '+Base+'\selected.png');
  finally Editor.Free;Tools.Free;Rendered.Free;B.Free;Owner.Free;StopTestDesktopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(Previous));HideTestApplicationWindow;end;
 except on E:Exception do begin WriteLn(E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
