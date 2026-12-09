program InlineOCRTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,ExtCtrls,
 Buttons,Menus,fpjson,jsonparser,FPImage,IntfGraphics,OCRTextLayer,ScreenSelector,TestWindowIsolation,CopyFeedback;
type
 TLayer=class(TOCRTextLayer)
 public Written:string;FailCopy,LastCopySuccess:Boolean;Notices:Integer;
   procedure Down(X,Y:Integer);procedure MoveTo(X,Y:Integer);procedure Up(X,Y:Integer);procedure DoubleClick;
   procedure Feedback(const Event:TCopyFeedbackEvent);
 protected procedure WriteClipboard(const Value:string);override;
 end;
 TCommands=class
 public Count:Integer;Target:TOCRCaptureTarget;Image:TBitmap;
  procedure Receive(Action:TCaptureAction;Bitmap:TBitmap);
 end;
var F,Editor:TForm;Layer:TLayer;Image,Render,Reference:TBitmap;Data:TJSONObject;
 Doc:TOCRTextDocument;Commands:TCommands;TextLayer:TOCRTextLayer;Button:TButton;Transform:TMenuItem;
 PPI,I,J,Checks,BaseForms:Integer;Key:Word;Before:TRect;Target,OldTarget:TOCRCaptureTarget;
 OldBase,Base,Expected:string;PreviousSink:TCopyFeedbackSink;
function PixelHash(Bitmap:TBitmap):QWord;
var Pixels:TLazIntfImage;X,Y:Integer;C:TFPColor;
begin
 Result:=QWord(14695981039346656037);Pixels:=Bitmap.CreateIntfImage;
 try for Y:=0 to Pixels.Height-1 do for X:=0 to Pixels.Width-1 do begin
  C:=Pixels.Colors[X,Y];Result:=(Result xor C.Red)*QWord(1099511628211);
  Result:=(Result xor C.Green)*QWord(1099511628211);Result:=(Result xor C.Blue)*QWord(1099511628211);
 end;finally Pixels.Free;end;
end;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create('FAIL '+S);WriteLn('PASS ',S);end;
procedure TLayer.WriteClipboard(const Value:string);
begin if FailCopy then raise Exception.Create('mock clipboard busy');Written:=Value;end;
procedure TLayer.Feedback(const Event:TCopyFeedbackEvent);
begin Inc(Notices);LastCopySuccess:=Event.Success;end;
procedure TLayer.Down(X,Y:Integer);begin MouseDown(mbLeft,[],X,Y);end;
procedure TLayer.MoveTo(X,Y:Integer);begin MouseMove([ssLeft],X,Y);end;
procedure TLayer.Up(X,Y:Integer);begin MouseUp(mbLeft,[],X,Y);end;
procedure TLayer.DoubleClick;begin DblClick;end;
procedure TCommands.Receive(Action:TCaptureAction;Bitmap:TBitmap);
begin if Action=caOcr then begin Inc(Count);Target:=ScreenshotOCRTarget(Bitmap);Image:=Bitmap;end;end;
function Fixture:TJSONObject;
begin
 Result:=TJSONObject(GetJSON('{"ok":true,"text":"原位选择\nHello OCR\nS😀X","blocks":['+
  '{"text":"原位选择","box":[[20,20],[140,20],[140,48],[20,48]],"characters":['+
   '{"text":"原","start":0,"box":[[20,20],[48,20],[48,48],[20,48]]},'+
   '{"text":"位","start":1,"box":[[52,20],[80,20],[80,48],[52,48]]}]},'+
  '{"text":"Hello OCR","box":[[20,80],[200,80],[200,108],[20,108]]},'+
  '{"text":"S😀X","box":[[20,140],[100,140],[100,168],[20,168]]}]}'));
end;
function Scale(N:Integer):Integer;begin Result:=MulDiv(N,PPI,96);end;
function FindButton(AOwner:TComponent;Tag:Integer):TButton;
var K:Integer;
begin Result:=nil;for K:=0 to AOwner.ComponentCount-1 do if(AOwner.Components[K]is TButton)and(TButton(AOwner.Components[K]).Tag=Tag)then Exit(TButton(AOwner.Components[K]));end;
function FindEditor:TForm;
var K:Integer;
begin Result:=nil;for K:=0 to Screen.FormCount-1 do if Screen.Forms[K].Caption='截图编辑'then Exit(Screen.Forms[K]);end;
begin
 try
  Application.Initialize;HideTestApplicationWindow;
  OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\inline-ocr-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);
  SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));ForceDirectories('lib\inline-ocr');
  Data:=Fixture;Image:=TBitmap.Create;Render:=TBitmap.Create;Reference:=TBitmap.Create;Commands:=TCommands.Create;
  try
   Image.SetSize(500,200);Image.Canvas.Brush.Color:=clNavy;Image.Canvas.FillRect(0,0,500,200);
   Image.Canvas.Font.Name:='KaiTi';Image.Canvas.Font.Height:=-26;Image.Canvas.Font.Color:=clYellow;
   Image.Canvas.TextOut(20,20,'原位选择');Image.Canvas.TextOut(20,80,'Hello OCR');
   Doc:=TOCRTextDocument.Create(Data,500,200);
   try
    Check(Doc.Count=16,'document keeps codepoints and line boundaries');
    Check(UTF8Encode(Doc.Text)='原位选择'+#10+'Hello OCR'+#10+'S😀X','all text stays in OCR reading order');
    Check(EqualRect(Doc.Cells[0].Bounds,Types.Rect(20,20,48,48)),'recognizer character coordinates take priority over interpolation');
    Check(Doc.Slice(16,17)='😀','selection never returns a broken UTF-16 surrogate pair');
   finally Doc.Free;end;
   for J:=0 to 2 do begin
    PPI:=96+J*48;F:=TForm.CreateNew(nil);
    try
     F.BorderStyle:=bsNone;F.Position:=poDesigned;F.SetBounds(22000,22000,Scale(500),Scale(200));F.ShowInTaskbar:=stNever;
     Layer:=TLayer.Create(F);Layer.Parent:=F;Layer.Align:=alClient;Layer.LoadResult(Image,Data);
     PreviousSink:=SetCopyFeedbackSink(@Layer.Feedback);
     F.HandleNeeded;SetWindowLongPtrW(F.Handle,GWL_EXSTYLE,(GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
     F.Visible:=True;ShowWindow(F.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;HideTestApplicationWindow;
     Render.SetSize(Layer.Width,Layer.Height);Reference.SetSize(Layer.Width,Layer.Height);
     Reference.Canvas.Brush.Color:=clWhite;Reference.Canvas.FillRect(0,0,Reference.Width,Reference.Height);
     Reference.Canvas.StretchDraw(Reference.Canvas.ClipRect,Image);Layer.PaintTo(Render.Canvas,0,0);
     Check(PixelHash(Render)=PixelHash(Reference),'OCR without selection preserves every displayed image pixel at '+IntToStr(PPI));
     Layer.Down(Scale(21),Scale(30));Layer.MoveTo(Scale(79),Scale(30));Layer.Up(Scale(79),Scale(30));
     Check(Layer.SelectedText='原位','native pointer drag selects characters at the original image coordinates at '+IntToStr(PPI));
     Layer.CopyText;Check(Layer.Written='原位','copy emits text through the clipboard abstraction');
     Check((Layer.Notices=1)and Layer.LastCopySuccess,'OCR text copy reports success after the mocked clipboard writer');
     Layer.FailCopy:=True;Layer.CopyText;
     Check((Layer.Notices=2)and not Layer.LastCopySuccess and(Layer.SelectedText='原位'),'OCR copy failure reports failure and preserves selected text');
     Layer.FailCopy:=False;Layer.CopyText;
     Check((Layer.Notices=3)and Layer.LastCopySuccess,'OCR copy retry reports success');
     Layer.PaintTo(Render.Canvas,0,0);
     Check(Render.Canvas.Pixels[Scale(21),Scale(21)]<>Reference.Canvas.Pixels[Scale(21),Scale(21)],'selection tints original image pixels');
     Check((Render.Canvas.Pixels[Scale(21),Scale(21)]<>$E2904A)and(Render.Canvas.Pixels[Scale(21),Scale(21)]<>$DE763A),
       'selection is translucent rather than replacing the original area');
     Check(Render.Canvas.Pixels[Scale(110),Scale(30)]=Reference.Canvas.Pixels[Scale(110),Scale(30)],'unselected text retains its original pixels');
     Layer.Down(Scale(450),Scale(180));Layer.Up(Scale(450),Scale(180));Layer.PaintTo(Render.Canvas,0,0);
     Check((Layer.SelectedText='')and(PixelHash(Render)=PixelHash(Reference)),'clicking image whitespace clears selection and restores original pixels');
     Layer.MoveTo(Scale(21),Scale(30));Check(Layer.Cursor=crIBeam,'text areas expose a selection cursor');
     Layer.MoveTo(Scale(450),Scale(180));Check(Layer.Cursor=crDefault,'ordinary image areas keep the normal cursor');
     Layer.Down(Scale(139),Scale(30));Layer.MoveTo(Scale(21),Scale(30));Layer.Up(Scale(21),Scale(30));
     Check(Layer.SelectedText='原位选择','reverse drag preserves reading order');
     Layer.Down(Scale(21),Scale(30));Layer.MoveTo(Scale(199),Scale(90));Layer.Up(Scale(199),Scale(90));
     Check(Layer.SelectedText='原位选择'+#10+'Hello OCR','selection can span multiple original image lines');
     Key:=Ord('A');Check(Layer.HandleSelectionKey(Key,[ssCtrl])and(Key=0),'Ctrl+A is a native text-selection action');
     Layer.CopyText;Check(Layer.Written=UTF8Encode(Layer.Document.Text),'Ctrl+A followed by copy retains all lines');
     Key:=VK_LEFT;Layer.HandleSelectionKey(Key,[]);Check(Layer.SelectionCaret=0,'Left collapses selection to its start');
     Key:=VK_END;Layer.HandleSelectionKey(Key,[ssCtrl]);Check(Layer.SelectionCaret=Length(Layer.Document.Text),'Ctrl+End reaches the document end');
     Key:=VK_LEFT;Layer.HandleSelectionKey(Key,[ssShift]);Check(Layer.SelectedText='X','Shift+Left selects text from the caret');
     Key:=VK_LEFT;Layer.HandleSelectionKey(Key,[ssShift]);Check(Layer.SelectedText='😀X','keyboard movement preserves supplementary Unicode characters');
     Layer.Down(Scale(21),Scale(30));Layer.DoubleClick;Check(Layer.SelectedText='原','double click selects the actual CJK character under the pointer');
     Render.SetSize(Layer.Width,Layer.Height);Layer.PaintTo(Render.Canvas,0,0);
     with TPortableNetworkGraphic.Create do try Assign(Render);SaveToFile('lib\inline-ocr\selection-'+IntToStr(PPI)+'.png');finally Free;end;
     Check(Image.Canvas.Pixels[450,180]=clNavy,'recognition and text selection never modify original screenshot pixels');
     Check(GetCapture<>Layer.Handle,'offscreen native text tests never capture the user mouse');
     Layer.Clear;Check(not Layer.Visible and(Layer.Document=nil),'returning to an empty layer releases result data');
    finally SetCopyFeedbackSink(PreviousSink);F.Free;end;
   end;
   BaseForms:=Screen.FormCount;
   EditScreenshotAt(Image,Types.Point(-800,300),@Commands.Receive,False);
   Editor:=FindEditor;Check(Editor<>nil,'actual screenshot editor exposes the inline OCR action');
   Before:=Editor.BoundsRect;Button:=FindButton(Editor,2);Check(Button<>nil,'toolbar keeps its original OCR entry');Button.Click;
   Check((Commands.Count=1)and(Commands.Target.Window=Editor.Handle)and(Commands.Target.Instance<>0),'OCR request captures the source editor identity');
   Check(not Button.Enabled,'pending OCR prevents duplicate inference requests');
   Check(ApplyScreenshotOCR(Commands.Target,Data),'async recognition applies to the actual source editor');
   TextLayer:=TOCRTextLayer(Editor.FindComponent('ScreenshotOCRText'));
   Check((TextLayer<>nil)and TextLayer.Visible and(TextLayer.Document.Count>0),'recognized text appears inside the original screenshot window');
   Check((TextLayer.Left=0)and(TextLayer.Top=0)and(TextLayer.Width=Editor.Width)and(TextLayer.Height=Editor.Height),
     'text overlay occupies the image rather than an empty sibling layout slot');
   Check(EqualRect(Before,Editor.BoundsRect),'recognition never moves or resizes the source screenshot');
   Check(ScreenshotRecognizedText(Commands.Image)=UTF8Encode(TextLayer.Document.Text),'separate text-result entry reads this screenshot rather than another session');
   Button.Click;Check(not TextLayer.Visible,'return to original leaves pixels editable');Button.Click;
   Check(TextLayer.Visible and(Commands.Count=1),'returning to text mode reuses recognized data without running OCR');
   Target:=Commands.Target;Transform:=nil;
   for I:=0 to Editor.ComponentCount-1 do if(Editor.Components[I]is TMenuItem)and(TMenuItem(Editor.Components[I]).Tag=100)then Transform:=TMenuItem(Editor.Components[I]);
   Check(Transform<>nil,'actual image transformation action remains available');Transform.Click;
   Check((TextLayer.Document=nil)and not TextLayer.Visible,'changing screenshot pixels invalidates old text geometry');
   Check(not ApplyScreenshotOCR(Target,Data),'late results cannot overwrite a changed screenshot revision');
   Editor.Close;Application.ProcessMessages;
   Check(not ApplyScreenshotOCR(Target,Data),'late results never recreate or show a closed screenshot');
   OldTarget:=Target;
   EditScreenshotAt(Image,Types.Point(-600,300),@Commands.Receive,False);Editor:=FindEditor;
   FindButton(Editor,2).Click;Check(Commands.Target.Instance<>OldTarget.Instance,'each screenshot has an independent async identity');
   Check(not ApplyScreenshotOCR(OldTarget,Data),'a previous screenshot result cannot attach to a new window');
   Editor.Close;Application.ProcessMessages;Check(Screen.FormCount=BaseForms,'closing screenshots releases their toolbar, layer and mask');
   WriteLn('PASS ',Checks,' inline OCR selection, native editor and async lifecycle checks');
  finally Commands.Free;Reference.Free;Render.Free;Image.Free;Data.Free;SetEnvironmentVariable('LOCALAPPDATA',PChar(OldBase));HideTestApplicationWindow;end;
 except on E:Exception do begin WriteLn(E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
