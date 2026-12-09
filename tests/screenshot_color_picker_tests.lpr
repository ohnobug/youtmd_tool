program ScreenshotColorPickerTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,Buttons,
 ScreenSelector,CopyFeedback,TestWindowIsolation;
type
 TSelector=class(TScreenSelector)
 public PointerAt:TPoint;Copied:string;Writes:Integer;FailWrite,SelectAfterCopy:Boolean;
  function ShowModal:Integer;override;
 protected function InspectorPointer:TPoint;override;
  procedure WriteColorValue(const ColorValue:string);override;
 end;
 TFeedback=class
 public Successes,Failures:Integer;
  procedure ReportCopy(const Event:TCopyFeedbackEvent);
 end;
var Selector:TSelector;Source,Image:TBitmap;Feedback:TFeedback;OldSink:TCopyFeedbackSink;
 R:TRect;Action:TCaptureAction;Checks,I:Integer;Editor:TForm;PickerButton:TComponent;Key:Word;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
function TSelector.InspectorPointer:TPoint;begin Result:=PointerAt;end;
procedure TSelector.WriteColorValue(const ColorValue:string);
begin Inc(Writes);if FailWrite then raise Exception.Create('synthetic clipboard unavailable');Copied:=ColorValue;end;
procedure TFeedback.ReportCopy(const Event:TCopyFeedbackEvent);
begin if Event.Success then Inc(Successes)else Inc(Failures);end;
function TSelector.ShowModal:Integer;
var K:Word;N:Integer;
begin
 K:=Ord('C');OnKeyDown(Self,K,[ssCtrl]);Check((K=0)and(ModalResult=mrNone),'Ctrl+C copies a color without finishing the screenshot or color session');
 N:=Writes;K:=Ord('C');OnKeyDown(Self,K,[ssCtrl]);Check(Writes=N,'held copy chord cannot emit duplicate clipboard writes');
 if SelectAfterCopy then begin
  OnMouseDown(Self,mbLeft,[],10,10);OnMouseMove(Self,[ssLeft],50,50);OnMouseUp(Self,mbLeft,[],50,50);
  K:=Ord('C');OnKeyDown(Self,K,[ssCtrl]);Check(Writes=N,'copying a selected screenshot does not invoke color copying');
 end else begin
  OnMouseDown(Self,mbLeft,[],40,40);OnMouseMove(Self,[ssLeft],90,90);OnMouseUp(Self,mbLeft,[],90,90);
  K:=VK_ESCAPE;OnKeyDown(Self,K,[]);
 end;
 Result:=ModalResult;
end;
begin
 Application.Initialize;HideTestApplicationWindow;Source:=TBitmap.Create;Feedback:=TFeedback.Create;Image:=nil;Editor:=nil;
 OldSink:=SetCopyFeedbackSink(@Feedback.ReportCopy);
 try
  try
   Source.SetSize(640,480);Source.Canvas.Brush.Color:=clWhite;Source.Canvas.FillRect(0,0,640,480);Source.Canvas.Pixels[5,6]:=RGB(18,52,86);Source.Canvas.Pixels[639,479]:=clFuchsia;
   Selector:=TSelector.CreateSelector(smColor,Source,-100,200);Selector.PointerAt:=Types.Point(-95,206);
   try Action:=Selector.Execute(R,Image);
    Check((Action=caNone)and(Image=nil),'Escape returns from the dedicated color picker without creating an image action');
    Check((Selector.Writes=1)and(Selector.Copied='#123456'),'color is sampled from original frozen pixels with negative screen coordinates');
   finally Selector.Free;end;
   Selector:=TSelector.CreateSelector(smScreenshot,Source,-100,200);Selector.PointerAt:=Types.Point(-95,206);Selector.SelectAfterCopy:=True;
   try Action:=Selector.Execute(R,Image);
    Check((Selector.Copied='#123456')and(Action=caCopy)and(Image<>nil),'F1 supports color copying before selection and image copying after selection');
   finally Image.Free;Image:=nil;Selector.Free;end;
   Selector:=TSelector.CreateSelector(smColor,Source,-100,200);Selector.PointerAt:=Types.Point(99999,99999);
   try Selector.Execute(R,Image);Check(Selector.Copied='#FF00FF','pointer beyond a frozen image is clamped to its last valid source pixel');finally Selector.Free;end;
   Selector:=TSelector.CreateSelector(smColor,Source,-100,200);Selector.PointerAt:=Types.Point(-95,206);Selector.FailWrite:=True;
   try Selector.Execute(R,Image);Check((Selector.Copied='')and(Feedback.Failures=1),'clipboard failure reports failure without inventing a copied color');finally Selector.Free;end;
   Check(Feedback.Successes=3,'each successful color-copy request reports success exactly once');
   EditScreenshotAt(Source,Types.Point(20000,20000),nil,False);
   for I:=0 to Screen.FormCount-1 do if Screen.Forms[I].ClassName='TPinForm'then Editor:=Screen.Forms[I];
   Check(Editor<>nil,'synthetic screenshot editor is available for its color tool');PickerButton:=Editor.FindComponent('CaptureColorPicker');
   Check((PickerButton is TSpeedButton)and(TSpeedButton(PickerButton).Tag=15),'screenshot toolbar includes a dedicated color picker');
   Key:=Ord('I');Editor.OnKeyDown(Editor,Key,[]);Check(Key=0,'I opens the color-picker action while ordinary image-copy bindings remain separate');
   Editor.Close;Application.ProcessMessages;Application.ProcessMessages;Editor:=nil;
   WriteLn('PASS ',Checks,' cursor color, clipboard feedback, frozen source and screenshot toolbar checks; no user clipboard or capture');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);ExitCode:=1;end;end;
 finally SetCopyFeedbackSink(OldSink);Editor.Free;Source.Free;Feedback.Free;Image.Free;end;
end.
