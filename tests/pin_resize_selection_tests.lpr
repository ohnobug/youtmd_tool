program PinResizeSelectionTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,
 ExtCtrls,Buttons,Menus,LMessages,fpjson,jsonparser,ScreenSelector,CaptureSelectionChrome,
 OCRTextLayer,TestWindowIsolation,AppLanguage;
type
 TGraphicAccess=class(TGraphicControl)
  procedure RenderInto(DC:HDC);
 end;
 TReceiver=class
  Image,ActualImage:TBitmap;Action:TCaptureAction;Count:Integer;
  procedure Receive(A:TCaptureAction;Bitmap:TBitmap);
 end;
var Source,Render:TBitmap;Pin,Tools:TForm;Picture:TPaintBox;OCR:TOCRTextLayer;
 Receiver:TReceiver;Checks,I,Before,OldForms,ActivationRequests:Integer;
 Initial,R,Expected:TRect;Origin,P,Start,Finish:TPoint;Previous,Base:string;
 Hook:HHOOK;Data:TJSONObject;Target:TOCRCaptureTarget;K:Word;
 Pen,Eraser:TSpeedButton;
procedure TGraphicAccess.RenderInto(DC:HDC);
begin Canvas.Handle:=DC;try Canvas.Font.Assign(Font);Paint;finally Canvas.Handle:=0;end;end;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
procedure TReceiver.Receive(A:TCaptureAction;Bitmap:TBitmap);
begin Inc(Count);Action:=A;ActualImage:=Bitmap;Image.Assign(Bitmap);end;
function NoActivation(Code:Integer;W:WPARAM;L:LPARAM):LRESULT;stdcall;
begin
 if(Code=HCBT_ACTIVATE)or(Code=HCBT_SETFOCUS)then begin Inc(ActivationRequests);Exit(1);end;
 Result:=CallNextHookEx(Hook,Code,W,L);
end;
function MenuItem(Tag:Integer):TMenuItem;
var J:Integer;
begin Result:=nil;for J:=0 to Pin.PopupMenu.Items.Count-1 do if Pin.PopupMenu.Items[J].Tag=Tag then Exit(Pin.PopupMenu.Items[J]);end;
function Button(Tag:Integer):TButton;
var J:Integer;
begin Result:=nil;for J:=0 to Pin.ComponentCount-1 do if(Pin.Components[J]is TButton)and(TButton(Pin.Components[J]).Tag=Tag)then Exit(TButton(Pin.Components[J]));end;
procedure SyncGeometry;
begin
 SetWindowPos(Pin.Handle,0,Pin.Left,Pin.Top,Pin.Width,Pin.Height,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
 Pin.Realign;
 // An intentionally never-shown LCL form retains its initial cached client
 // size. Supply its borderless display geometry without showing/activating it.
 if Picture<>nil then Picture.SetBounds(0,0,Pin.Width,Pin.Height);
 if OCR<>nil then OCR.SetBounds(0,0,Pin.Width,Pin.Height);
end;
procedure OpenPin(Editing:Boolean=False);
var J:Integer;
begin
 OldForms:=Screen.FormCount;Pin:=nil;Tools:=nil;Picture:=nil;OCR:=nil;Pen:=nil;Eraser:=nil;
 if Editing then EditScreenshotAt(Source,Origin,@Receiver.Receive,False)
 else ShowScreenshotAt(Source,Origin,@Receiver.Receive,False);
 for J:=0 to Screen.FormCount-1 do if(Screen.Forms[J].ClassName='TPinForm')then Pin:=Screen.Forms[J];
 if Pin=nil then raise Exception.Create('real pin form missing');
 for J:=0 to Pin.ComponentCount-1 do begin
  if Pin.Components[J]is TPaintBox then Picture:=TPaintBox(Pin.Components[J]);
  if Pin.Components[J]is TOCRTextLayer then OCR:=TOCRTextLayer(Pin.Components[J]);
  if(Pin.Components[J]is TSpeedButton)and(TSpeedButton(Pin.Components[J]).GroupIndex=1)then begin
   if TSpeedButton(Pin.Components[J]).Tag=4 then Pen:=TSpeedButton(Pin.Components[J]);
   if TSpeedButton(Pin.Components[J]).Tag=8 then Eraser:=TSpeedButton(Pin.Components[J]);
  end;
 end;
 Tools:=TForm(Button(2).Parent);SyncGeometry;
 Check((Picture<>nil)and(OCR<>nil)and not Pin.Visible and not Tools.Visible,'fixture uses only hidden offscreen native pin and toolbar');
 Check(not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'application proxy cannot appear on the taskbar');
end;
procedure ClosePin;
var W:HWND;
begin
 W:=Pin.Handle;Pin.Free;Pin:=nil;Tools:=nil;Picture:=nil;OCR:=nil;Application.ProcessMessages;
 Check(not IsWindow(W)and(Screen.FormCount=OldForms),'pin toolbar overlay and native windows are released');
end;
procedure NativeFocus(Active:Boolean;Toolbar:Boolean=False);
var F:TForm;
begin
 F:=Pin;if Toolbar then F:=Tools;
 // Hidden forms cannot become Screen.FocusedForm. Dispatch the same LCL
 // notification its normal focus transition sends, without activating an app.
 if Active then F.Perform(CM_ACTIVATE,0,0)else F.Perform(CM_DEACTIVATE,0,0);
end;
function RedEdgePixels:Integer;
var X,Y:Integer;C:COLORREF;
begin
 Render.SetSize(Pin.Width,Pin.Height);Render.Canvas.Brush.Color:=clBlack;
 Render.Canvas.FillRect(0,0,Render.Width,Render.Height);TGraphicAccess(Picture).RenderInto(Render.Canvas.Handle);
 Result:=0;for Y:=0 to Render.Height-1 do for X:=0 to Render.Width-1 do
  if(X<7)or(Y<7)or(X>=Render.Width-7)or(Y>=Render.Height-7)then begin
   C:=ColorToRGB(Render.Canvas.Pixels[X,Y]);if(GetRValue(C)>230)and(GetGValue(C)<35)and(GetBValue(C)<35)then Inc(Result);
  end;
end;
procedure Click(X,Y:Integer);
begin Picture.OnMouseDown(Picture,mbLeft,[],X,Y);Picture.OnMouseUp(Picture,mbLeft,[],X,Y);end;
procedure DragHandle(Index,DX,DY:Integer);
begin
 Start:=CaptureHandlePoint(Pin.BoundsRect,Index);Finish:=Types.Point(Start.X+DX,Start.Y+DY);
 P:=Picture.ScreenToClient(Start);Picture.OnMouseDown(Picture,mbLeft,[],P.X,P.Y);
 P:=Picture.ScreenToClient(Finish);Picture.OnMouseMove(Picture,[ssLeft],P.X,P.Y);SyncGeometry;
 P:=Picture.ScreenToClient(Finish);Picture.OnMouseUp(Picture,mbLeft,[],P.X,P.Y);SyncGeometry;
end;
procedure CopyPixels;
begin MenuItem(0).Click;end;
procedure CheckSourcePixels;
begin
 CopyPixels;Check((Receiver.Action=caCopy)and(Receiver.Image.Width=200)and(Receiver.Image.Height=140),'resizing exports the original bitmap dimensions, never a recropped desktop');
 Check((ColorToRGB(Receiver.Image.Canvas.Pixels[40,30])=ColorToRGB(clYellow))and
  (ColorToRGB(Receiver.Image.Canvas.Pixels[160,110])=ColorToRGB(clAqua)),'original synthetic image landmarks survive display resizing exactly');
end;
begin
 Application.Initialize;HideTestApplicationWindow;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\pin-resize-selection\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));
 ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));SelectApplicationLanguage('zh-CN');
 Source:=TBitmap.Create;Render:=TBitmap.Create;Receiver:=TReceiver.Create;Receiver.Image:=TBitmap.Create;
 Hook:=SetWindowsHookEx(WH_CBT,@NoActivation,0,GetCurrentThreadId);
 try
  try
   Source.SetSize(200,140);Source.Canvas.Brush.Color:=clNavy;Source.Canvas.FillRect(0,0,200,140);
   Source.Canvas.Brush.Color:=clYellow;Source.Canvas.FillRect(20,20,70,50);
   Source.Canvas.Brush.Color:=clAqua;Source.Canvas.FillRect(140,90,180,125);
   Origin:=Types.Point(22000,22000);Initial:=Types.Rect(Origin.X,Origin.Y,Origin.X+200,Origin.Y+140);
   OpenPin;Check(not ScreenshotEditingActive,'a resting pin never re-enters the screenshot mask');
   Check(RedEdgePixels=0,'a new unselected pin has no resize selection chrome');
   NativeFocus(True);Check(RedEdgePixels>200,'LCL activation notification shows resize handles for a focused pin');
   NativeFocus(False);Check(RedEdgePixels=0,'LCL deactivation notification removes all resize handles');
   Click(80,65);Check(RedEdgePixels>200,'a single image click restores selection and all eight handles');
   NativeFocus(False);NativeFocus(True,True);Check(RedEdgePixels>200,'owned toolbar activation keeps its pin selection available');
   NativeFocus(False,True);Check(RedEdgePixels=0,'losing focus from the owned toolbar hides pin handles');
   ClosePin;
   for I:=1 to 8 do begin
    OpenPin;Click(80,65);Expected:=ResizeCaptureROI(Initial,Types.Rect(21000,21000,25000,25000),I,24,18);
    DragHandle(I,24,18);Check(EqualRect(Pin.BoundsRect,Expected),'pin handle '+IntToStr(I)+' changes only its corresponding edges');
    Check(not ScreenshotEditingActive and(Screen.FormCount=OldForms+2),'pin resizing creates no frozen-desktop mask or editor');
    CheckSourcePixels;R:=Pin.BoundsRect;K:=Ord('Z');Pin.OnKeyDown(Pin,K,[ssCtrl]);SyncGeometry;
    Check(EqualRect(Pin.BoundsRect,R),'display resizing does not insert a destructive crop into image undo history');
    ClosePin;
   end;
   OpenPin;Click(80,65);DragHandle(4,100,0);DragHandle(6,0,-20);
   Check((Pin.Width=300)and(Pin.Height=120),'width and height can be resized independently without cropping');
   Pen.Click;Picture.OnMouseDown(Picture,mbLeft,[],90,60);Picture.OnMouseMove(Picture,[ssLeft],150,60);Picture.OnMouseUp(Picture,mbLeft,[],150,60);SyncGeometry;
   Check((Pin.Width=300)and(Pin.Height=120),'annotation refresh preserves the pin display scale on both axes');CopyPixels;
   Check(ColorToRGB(Receiver.Image.Canvas.Pixels[80,70])=ColorToRGB($00284DFF),'drawing after nonuniform resize maps back to the correct original image pixels');
   Eraser.Click;Picture.OnMouseDown(Picture,mbLeft,[],120,60);Picture.OnMouseMove(Picture,[ssLeft],120,60);Picture.OnMouseUp(Picture,mbLeft,[],120,60);CopyPixels;
   Check(ColorToRGB(Receiver.Image.Canvas.Pixels[80,70])=ColorToRGB(clNavy),'eraser after display resizing restores the original source pixels');
   R:=Pin.BoundsRect;MenuItem(6).Click;Check(RedEdgePixels=0,'locked pins do not advertise draggable resize handles');
   DragHandle(5,30,20);Check(EqualRect(Pin.BoundsRect,R),'locked pin ignores resize attempts');
   Click(80,65);P:=Picture.ClientToScreen(Types.Point(80,65));Picture.OnMouseDown(Picture,mbLeft,[],80,65);Picture.OnMouseMove(Picture,[ssLeft],110,85);Picture.OnMouseUp(Picture,mbLeft,[],110,85);
   Check(EqualRect(Pin.BoundsRect,R),'locked pin ignores interior movement');MenuItem(6).Click;
   Button(2).Click;Target:=ScreenshotOCRTarget(Receiver.ActualImage);
   Data:=TJSONObject(GetJSON('{"blocks":[{"text":"Hello测试","box":[[20,20],[120,20],[120,40],[20,40]]}]}'));
   try Check(ApplyScreenshotOCR(Target,Data),'explicit OCR result attaches to the resized pin without invalidating its source revision');OCR.SelectAll;
    Check(OCR.SelectedText='Hello测试','OCR selection retains Unicode text after display resizing');
    Check((OCR.Width=Pin.Width)and(OCR.Height=Pin.Height),'OCR text layer follows the resized pin without stealing image dimensions');
   finally Data.Free;end;
   Button(2).Click;Before:=Receiver.Count;Picture.OnDblClick(Picture);
   Pin:=nil;Tools:=nil;Picture:=nil;OCR:=nil;Application.ProcessMessages;Application.ProcessMessages;
   Check((Receiver.Count=Before+1)and(Screen.FormCount=OldForms),'double click copies exactly once and releases the resized pin and toolbar');
   OpenPin;Click(80,65);Picture.OnMouseDown(Picture,mbLeft,[],80,65);Picture.OnMouseMove(Picture,[ssLeft],115,90);Picture.OnMouseUp(Picture,mbLeft,[],115,90);SyncGeometry;
   Check((Pin.Left=Initial.Left+35)and(Pin.Top=Initial.Top+25)and(Pin.Width=200)and(Pin.Height=140),'interior drag moves the entire pin rather than resizing or recropping');CheckSourcePixels;ClosePin;
   OpenPin(True);Check(ScreenshotEditingActive,'the existing screenshot-editing mode remains distinct');
   Before:=RedEdgePixels;NativeFocus(False);Check((Before>200)and(RedEdgePixels>200),'unfinished capture keeps its existing always-visible ROI chrome');ClosePin;
   Check(ActivationRequests=0,'all hidden tests request no native activation or keyboard focus');
   WriteLn('PASS ',Checks,' pin selection focus resize and pixel-preservation checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally
  if Pin<>nil then Pin.Free;if Hook<>0 then UnhookWindowsHookEx(Hook);
  Receiver.Image.Free;Receiver.Free;Render.Free;Source.Free;
  SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));
 end;
end.
