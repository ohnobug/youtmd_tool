program CaptureDragPreviewTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,ExtCtrls,StdCtrls,
 Buttons,Menus,ScreenSelector,CaptureSelectionChrome,CaptureEditOverlay,TestWindowIsolation;
type
 TPaintAccess=class(TPaintBox)
 public procedure RenderTo(DC:HDC);
 end;
var Desktop,Crop,Surface,Scene,Dimmed:TBitmap;Editor,Tools:TForm;Mask:TCaptureEditOverlay;Picture:TPaintBox;Pen:TSpeedButton;
 Origin,Anchor,CursorPoint,Local:TPoint;Initial,HeldTools,PreviewArea,FixedImage,FixedMask:TRect;Checks,I:Integer;
 Profile,Previous:string;
procedure TPaintAccess.RenderTo(DC:HDC);
begin Canvas.Handle:=DC;try Paint;finally Canvas.Handle:=0;end;end;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create(S);WriteLn('PASS ',S);end;
procedure SyncGeometry;
begin
 SetWindowPos(Editor.Handle,0,Editor.Left,Editor.Top,Editor.Width,Editor.Height,
  SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
 // Never-shown forms defer LCL alignment; use the real client dimensions.
 Picture.SetBounds(0,0,Editor.ClientWidth,Editor.ClientHeight);
end;
procedure OpenEditor;
var K:Integer;
begin
 EditScreenshotAt(Crop,Types.Point(Initial.Left,Initial.Top),nil,False,Desktop,Origin);
 Editor:=nil;Tools:=nil;Mask:=nil;Picture:=nil;Pen:=nil;
 for K:=0 to Screen.FormCount-1 do begin
  if Screen.Forms[K].Caption='截图编辑'then Editor:=Screen.Forms[K];
  if Screen.Forms[K]is TCaptureEditOverlay then Mask:=TCaptureEditOverlay(Screen.Forms[K]);
 end;
 if Editor=nil then raise Exception.Create('Missing synthetic editor');
 for K:=0 to Editor.ComponentCount-1 do begin
  if Editor.Components[K]is TPaintBox then Picture:=TPaintBox(Editor.Components[K]);
  if(Editor.Components[K]is TSpeedButton)and(TSpeedButton(Editor.Components[K]).Hint='画笔')then Pen:=TSpeedButton(Editor.Components[K]);
  if(Editor.Components[K]is TButton)and(TButton(Editor.Components[K]).Caption='贴到屏幕')then Tools:=TForm(TButton(Editor.Components[K]).Parent);
 end;
 if(Picture=nil)or(Pen=nil)or(Tools=nil)or(Mask=nil)then raise Exception.Create('Missing selection canvas, pen, toolbar or mask');
 SyncGeometry;
end;
procedure CloseEditor;
begin Editor.Free;Editor:=nil;Application.ProcessMessages;end;
procedure BeginDrag(Handle:Integer);
begin
 if Handle=0 then Anchor:=Types.Point(Editor.Left+60,Editor.Top+80)
 else Anchor:=CaptureHandlePoint(Editor.BoundsRect,Handle);
 Local:=Picture.ScreenToClient(Anchor);Picture.OnMouseDown(Picture,mbLeft,[],Local.X,Local.Y);
end;
procedure MoveDrag(DX,DY:Integer);
begin
 CursorPoint:=Types.Point(Anchor.X+DX,Anchor.Y+DY);Local:=Picture.ScreenToClient(CursorPoint);
 Picture.OnMouseMove(Picture,[ssLeft],Local.X,Local.Y);SyncGeometry;
 if Mask.SelectionDragging then begin
  Scene.SetSize(Mask.Width,Mask.Height);SendMessageW(Mask.Handle,WM_PRINTCLIENT,WPARAM(Scene.Canvas.Handle),PRF_CLIENT);
  PreviewArea:=Mask.DragSelection;Types.OffsetRect(PreviewArea,-Mask.Left,-Mask.Top);
  Surface.SetSize(PreviewArea.Right-PreviewArea.Left,PreviewArea.Bottom-PreviewArea.Top);
  Surface.Canvas.CopyRect(Types.Rect(0,0,Surface.Width,Surface.Height),Scene.Canvas,PreviewArea);
 end else begin
  Surface.SetSize(Picture.Width,Picture.Height);TPaintAccess(Picture).RenderTo(Surface.Canvas.Handle);
 end;
 GdiFlush;
end;
procedure EndDrag;
begin Local:=Picture.ScreenToClient(CursorPoint);Picture.OnMouseUp(Picture,mbLeft,[],Local.X,Local.Y);end;
function PreviewPixel(X,Y:Integer):TColor;
begin Result:=ColorToRGB(Surface.Canvas.Pixels[X,Y]);end;
function DesktopPixel(X,Y:Integer):TColor;
begin Result:=ColorToRGB(Desktop.Canvas.Pixels[X,Y]);end;
function ToolsBackdropCovered:Boolean;
var Rgn:HRGN;P:TPoint;
begin
 Rgn:=CreateRectRgn(0,0,0,0);
 try
  GetWindowRgn(Mask.Handle,Rgn);P:=Types.Point((HeldTools.Left+HeldTools.Right)div 2-Mask.Left,(HeldTools.Top+HeldTools.Bottom)div 2-Mask.Top);
  Result:=PtInRegion(Rgn,P.X,P.Y);
 finally DeleteObject(Rgn);end;
end;
procedure MenuClick(Parent:TMenuItem;const Caption:string);
var K:Integer;
begin
 for K:=0 to Parent.Count-1 do begin
  if Parent[K].Caption=Caption then begin Parent[K].Click;Exit;end;
  MenuClick(Parent[K],Caption);
 end;
end;
begin
 try
  Application.Initialize;HideTestApplicationWindow;
  Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Profile:=ExpandFileName('lib\capture-drag-preview\profile-'+IntToStr(GetCurrentProcessId));
  ForceDirectories(Profile);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Profile)));
  Desktop:=TBitmap.Create;Crop:=TBitmap.Create;Surface:=TBitmap.Create;Scene:=TBitmap.Create;Dimmed:=nil;Editor:=nil;
  try
   Desktop.SetSize(800,600);
   for I:=0 to 599 do begin Desktop.Canvas.Pen.Color:=RGB((I*7)mod 256,(I*3)mod 256,I mod 256);Desktop.Canvas.Line(0,I,800,I);end;
   Desktop.Canvas.Brush.Color:=clYellow;Desktop.Canvas.FillRect(Types.Rect(350,170,600,300));
   Dimmed:=DimScreenshotBackdrop(Desktop);
   Crop.SetSize(200,140);Crop.Canvas.CopyRect(Types.Rect(0,0,200,140),Desktop.Canvas,Types.Rect(150,120,350,260));
   Origin:=Types.Point(22000,22000);Initial:=Types.Rect(22150,22120,22350,22260);
   OpenEditor;
   // Move only our never-shown toolbar into the synthetic desktop to verify
   // that hiding it closes its old native hole and suspends all its layout.
   Tools.SetBounds(Origin.X+500,Origin.Y+300,200,100);HeldTools:=Tools.BoundsRect;
   Mask.UpdateExclusions(Editor.BoundsRect,HeldTools,True);
   FixedImage:=Editor.BoundsRect;FixedMask:=Mask.BoundsRect;
   Check(not ToolsBackdropCovered,'the pre-drag toolbar has its own backdrop exclusion');
   BeginDrag(0);MoveDrag(40,25);
   Check(Mask.SelectionDragging,'a fixed full-desktop canvas owns the complete drag scene');
   Check(EqualRect(Editor.BoundsRect,FixedImage)and EqualRect(Mask.BoundsRect,FixedMask),'drag input moves neither the image HWND nor the full-desktop HWND');
   Check(EqualRect(Tools.BoundsRect,HeldTools),'selection dragging keeps the hidden toolbar stationary');
   Check(ToolsBackdropCovered,'dragging covers the old toolbar area with the frozen shaded background');
   Check(not Tools.Visible,'selection dragging keeps the noninteractive toolbar hidden');
   Check(PreviewPixel(180,60)=DesktopPixel(370,205),'moving a pending ROI reveals new frozen pixels before releasing the mouse');
   Check(PreviewPixel(40,60)=DesktopPixel(230,205),'overlapping source pixels remain aligned during a live move');
   Check(ColorToRGB(Scene.Canvas.Pixels[160,170])=ColorToRGB(Dimmed.Canvas.Pixels[160,170]),'the area exposed behind a moving selection is restored from the same frozen shaded image');
   for I:=1 to 3 do begin
    CursorPoint:=Types.Point(Anchor.X+40+I*20,Anchor.Y+10+I*5);Local:=Picture.ScreenToClient(CursorPoint);
    Picture.OnMouseMove(Picture,[ssLeft],Local.X,Local.Y);
   end;
   MoveDrag(100,25);
   Check(PreviewPixel(180,60)=DesktopPixel(430,205),'queued pointer moves paint the latest selection without replaying intermediate frames');
   MoveDrag(300,30);
   Check(EqualRect(Editor.BoundsRect,FixedImage)and EqualRect(Mask.BoundsRect,FixedMask),'subsequent selection updates leave both native window bounds unchanged');
   Check(EqualRect(Tools.BoundsRect,HeldTools),'subsequent mouse moves skip toolbar follow layout');
   Check(PreviewPixel(70,70)=DesktopPixel(520,220),'a pending ROI with no old-image overlap still renders the frozen source');
   Check(ColorToRGB(Scene.Canvas.Pixels[190,145])=ColorToRGB(Dimmed.Canvas.Pixels[190,145]),'the old red selection edge leaves no trail on the fixed canvas');
   Check(ColorToRGB(Scene.Canvas.Pixels[250,145])=ColorToRGB(Dimmed.Canvas.Pixels[250,145]),'coalesced selection edges leave no stale pixels after the next frame');
   Check(ColorToRGB(Scene.Canvas.Pixels[270,225])=ColorToRGB(Dimmed.Canvas.Pixels[270,225]),'the old highlighted rectangle is cleared when the selection moves elsewhere');
   EndDrag;
   Check(not Mask.SelectionDragging,'mouse release exits the fixed scene and restores normal editing');
   Check(not EqualRect(Tools.BoundsRect,HeldTools),'mouse release resumes toolbar layout beside the final selection');
   Check(not Tools.Visible,'mouse release does not accidentally display a hidden test fixture');
   CloseEditor;

   for I:=1 to 8 do begin
    OpenEditor;BeginDrag(I);MoveDrag(-20,-15);
    Check(PreviewPixel(20,50)=DesktopPixel(Mask.DragSelection.Left-Origin.X+20,Mask.DragSelection.Top-Origin.Y+50),
     'handle '+IntToStr(I)+' keeps source pixels aligned before mouse release');
    Check(PreviewPixel(Surface.Width-20,Surface.Height-20)=DesktopPixel(Mask.DragSelection.Left-Origin.X+Surface.Width-20,Mask.DragSelection.Top-Origin.Y+Surface.Height-20),
     'handle '+IntToStr(I)+' fills its lower preview without stale strips');
    EndDrag;CloseEditor;
   end;

   OpenEditor;Pen.Click;Picture.OnMouseDown(Picture,mbLeft,[],40,50);
   Picture.OnMouseMove(Picture,[ssLeft],80,50);Picture.OnMouseUp(Picture,mbLeft,[],80,50);
   BeginDrag(1);MoveDrag(-20,-15);
   Check((Surface.Width=220)and(Surface.Height=155),'expanding a pending capture immediately resizes its live preview');
   Check(PreviewPixel(80,65)=ColorToRGB($00284DFF),'pen strokes stay anchored to frozen desktop coordinates during resizing');
   Check(PreviewPixel(10,45)=DesktopPixel(140,150),'newly exposed areas come from the clean frozen desktop');
   EndDrag;CloseEditor;

   OpenEditor;MenuClick(Editor.PopupMenu.Items,'灰度');BeginDrag(5);MoveDrag(30,20);
   Check((GetRValue(PreviewPixel(80,80))=GetGValue(PreviewPixel(80,80)))and
    (GetGValue(PreviewPixel(80,80))=GetBValue(PreviewPixel(80,80))),'processed grayscale pixels survive a live preview resize');
   Check(PreviewPixel(215,60)=DesktopPixel(365,180),'new pixels outside the processed crop retain the frozen desktop colors');
   EndDrag;CloseEditor;

   OpenEditor;MenuClick(Editor.PopupMenu.Items,'200%');SyncGeometry;BeginDrag(0);MoveDrag(80,50);
   Check((Surface.Width=400)and(Surface.Height=280),'zoomed selection preview retains its display scale');
   Check(PreviewPixel(360,120)=DesktopPixel(370,205),'zoomed dragging maps preview pixels back to the correct source coordinates');
   EndDrag;Check(not Editor.Visible,'preview regression fixture stays hidden');CloseEditor;
   Origin:=Types.Point(-800,-600);Initial:=Types.Rect(-650,-480,-450,-340);
   OpenEditor;BeginDrag(0);MoveDrag(40,25);
   Check(Mask.SelectionDragging and(PreviewPixel(180,60)=DesktopPixel(370,205)),'fixed-canvas dragging maps negative monitor coordinates to the correct frozen pixels');
   EndDrag;Check(EqualRect(Editor.BoundsRect,Types.Rect(-610,-455,-410,-315)),'mouse release commits the final selection on a negative-coordinate monitor');CloseEditor;
   Check(TestApplicationWindowIsolated,'preview regression keeps the application proxy isolated');
   WriteLn('PASS ',Checks,' frozen selection preview checks');
  finally Editor.Free;Dimmed.Free;Scene.Free;Surface.Free;Crop.Free;Desktop.Free;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
 except on E:Exception do begin WriteLn('FAIL ',E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
