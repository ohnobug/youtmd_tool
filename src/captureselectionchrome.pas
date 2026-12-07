unit CaptureSelectionChrome;
{$mode objfpc}{$H+}
interface
uses Types,Windows,Graphics,Controls;
function CaptureHandlePoint(const R:TRect;Index:Integer):TPoint;
function CaptureHandleAt(const R:TRect;const P:TPoint;Radius:Integer):Integer;
function CaptureHandleCursor(Index:Integer):TCursor;
function ResizeCaptureROI(const Start,Area:TRect;Index,DX,DY:Integer):TRect;
function CaptureInspectorBounds(const Pointer:TPoint;const Selection,Area:TRect;W,H:Integer):TRect;
procedure DrawCaptureSelection(Canvas:TCanvas;const R:TRect;DPI:Integer);
procedure DrawCaptureSize(Canvas:TCanvas;const R,Area:TRect;PixelWidth,PixelHeight,DPI:Integer);
function CaptureSelectionPaintBounds(Canvas:TCanvas;const R,Area:TRect;PixelWidth,PixelHeight,DPI:Integer):TRect;
implementation
uses Math,SysUtils;
function CaptureHandlePoint(const R:TRect;Index:Integer):TPoint;
begin
 Result:=Types.Point((R.Left+R.Right-1)div 2,(R.Top+R.Bottom-1)div 2);
 case Index of 1,7,8:Result.X:=R.Left;3,4,5:Result.X:=R.Right-1;end;
 case Index of 1,2,3:Result.Y:=R.Top;5,6,7:Result.Y:=R.Bottom-1;end;
end;
function CaptureHandleAt(const R:TRect;const P:TPoint;Radius:Integer):Integer;
const Order:array[0..7]of Integer=(1,3,5,7,2,4,6,8);
var I:Integer;H:TPoint;
begin
 Result:=0;for I:=Low(Order)to High(Order)do begin H:=CaptureHandlePoint(R,Order[I]);if(Abs(H.X-P.X)<=Radius)and(Abs(H.Y-P.Y)<=Radius)then Exit(Order[I]);end;
 if(P.X>=R.Left-Radius)and(P.X<=R.Right-1+Radius)then begin
  if Abs(P.Y-R.Top)<=Radius then Exit(2);if Abs(P.Y-(R.Bottom-1))<=Radius then Exit(6);
 end;
 if(P.Y>=R.Top-Radius)and(P.Y<=R.Bottom-1+Radius)then begin
  if Abs(P.X-R.Left)<=Radius then Exit(8);if Abs(P.X-(R.Right-1))<=Radius then Exit(4);
 end;
end;
function CaptureHandleCursor(Index:Integer):TCursor;
begin case Index of 1,5:Result:=crSizeNWSE;3,7:Result:=crSizeNESW;2,6:Result:=crSizeNS;4,8:Result:=crSizeWE;else Result:=crDefault;end;end;
function ResizeCaptureROI(const Start,Area:TRect;Index,DX,DY:Integer):TRect;
begin
 Result:=Start;
 if Index in[1,7,8]then Result.Left:=EnsureRange(Start.Left+DX,Area.Left,Start.Right-2);
 if Index in[3,4,5]then Result.Right:=EnsureRange(Start.Right+DX,Start.Left+2,Area.Right);
 if Index in[1,2,3]then Result.Top:=EnsureRange(Start.Top+DY,Area.Top,Start.Bottom-2);
 if Index in[5,6,7]then Result.Bottom:=EnsureRange(Start.Bottom+DY,Start.Top+2,Area.Bottom);
end;
function CaptureInspectorBounds(const Pointer:TPoint;const Selection,Area:TRect;W,H:Integer):TRect;
var Candidates:array[0..3]of TPoint;I:Integer;R,Overlap:TRect;Score,Best:Int64;
begin
 W:=Min(W,Area.Right-Area.Left);H:=Min(H,Area.Bottom-Area.Top);
 Candidates[0]:=Types.Point(Selection.Right+12,Pointer.Y+12);Candidates[1]:=Types.Point(Selection.Left-W-12,Pointer.Y+12);
 Candidates[2]:=Types.Point(Pointer.X+12,Selection.Bottom+12);Candidates[3]:=Types.Point(Pointer.X+12,Selection.Top-H-12);
 if(Selection.Right<=Selection.Left)or(Selection.Bottom<=Selection.Top)then for I:=0 to 3 do Candidates[I]:=Types.Point(Pointer.X+12,Pointer.Y+12);
 Best:=High(Int64);Result:=Types.Rect(Area.Left,Area.Top,Area.Left+W,Area.Top+H);
 for I:=0 to 3 do begin
  R.Left:=EnsureRange(Candidates[I].X,Area.Left,Area.Right-W);R.Top:=EnsureRange(Candidates[I].Y,Area.Top,Area.Bottom-H);R.Right:=R.Left+W;R.Bottom:=R.Top+H;
  Score:=Abs(Int64(R.Left-Pointer.X))+Abs(Int64(R.Top-Pointer.Y));
  if IntersectRect(Overlap,R,Selection)then Inc(Score,Int64(Overlap.Right-Overlap.Left)*(Overlap.Bottom-Overlap.Top)*100000);
  if Score<Best then begin Best:=Score;Result:=R;end;
 end;
end;
procedure DrawCaptureSelection(Canvas:TCanvas;const R:TRect;DPI:Integer);
var I,Radius:Integer;P:TPoint;
begin
 Canvas.Brush.Style:=bsClear;Canvas.Pen.Width:=Max(1,MulDiv(2,DPI,96));Canvas.Pen.Color:=clRed;Canvas.Rectangle(R);
 Canvas.Pen.Width:=1;Canvas.Brush.Style:=bsSolid;Canvas.Brush.Color:=clRed;Canvas.Pen.Color:=clWhite;Radius:=Max(3,MulDiv(4,DPI,96));
 for I:=1 to 8 do begin P:=CaptureHandlePoint(R,I);Canvas.Rectangle(P.X-Radius,P.Y-Radius,P.X+Radius+1,P.Y+Radius+1);end;
end;
function CaptureSizeBounds(Canvas:TCanvas;const R,Area:TRect;PixelWidth,PixelHeight,DPI:Integer):TRect;
var S:string;W,H,Pad:Integer;
begin
 S:=Format('%d × %d',[PixelWidth,PixelHeight]);Canvas.Font.Name:='Segoe UI';Canvas.Font.Height:=-Max(10,MulDiv(12,DPI,96));
 Canvas.Font.Color:=clWhite;Canvas.Font.Style:=[];Pad:=Max(3,MulDiv(5,DPI,96));W:=Canvas.TextWidth(S)+Pad*2;H:=Canvas.TextHeight(S)+Pad*2;
 Result.Left:=EnsureRange(R.Left,Area.Left,Max(Area.Left,Area.Right-W));Result.Top:=R.Top-H-MulDiv(8,DPI,96);
 if Result.Top<Area.Top then Result.Top:=R.Top+MulDiv(8,DPI,96);
 Result.Top:=EnsureRange(Result.Top,Area.Top,Max(Area.Top,Area.Bottom-H));Result.Right:=Result.Left+W;Result.Bottom:=Result.Top+H;
end;
function CaptureSelectionPaintBounds(Canvas:TCanvas;const R,Area:TRect;PixelWidth,PixelHeight,DPI:Integer):TRect;
var Box,Border:TRect;Radius:Integer;
begin
 Border:=R;Radius:=Max(3,MulDiv(4,DPI,96))+2;InflateRect(Border,Radius,Radius);
 Box:=CaptureSizeBounds(Canvas,R,Area,PixelWidth,PixelHeight,DPI);UnionRect(Result,Border,Box);IntersectRect(Result,Result,Area);
end;
procedure DrawCaptureSize(Canvas:TCanvas;const R,Area:TRect;PixelWidth,PixelHeight,DPI:Integer);
var S:string;Box:TRect;Pad:Integer;
begin
 Box:=CaptureSizeBounds(Canvas,R,Area,PixelWidth,PixelHeight,DPI);S:=Format('%d × %d',[PixelWidth,PixelHeight]);Pad:=Max(3,MulDiv(5,DPI,96));
 Canvas.Pen.Width:=1;Canvas.Pen.Color:=$00534B44;Canvas.Brush.Style:=bsSolid;Canvas.Brush.Color:=$00251B11;Canvas.RoundRect(Box,6,6);Canvas.TextOut(Box.Left+Pad,Box.Top+Pad,S);
end;
end.
