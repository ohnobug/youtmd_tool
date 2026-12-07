unit AnnotationCursor;
{$mode objfpc}{$H+}
interface
uses Windows,Forms,Controls,Graphics,Types,Math,SysUtils;
function PenToolCursor(DPI:Integer):TCursor;
implementation
const CursorBase=24000;
var Handles:array[4..12]of HCURSOR;
type TPenShape=array[0..4]of TPoint;
 TCursorPixels=array[0..MaxInt div SizeOf(TRGBQuad)-1]of TRGBQuad;
 PCursorPixels=^TCursorPixels;
const Outline:TPenShape=((X:3;Y:29),(X:7;Y:18),(X:23;Y:2),(X:29;Y:8),(X:13;Y:24));
 Body:TPenShape=((X:5;Y:26),(X:9;Y:19),(X:23;Y:5),(X:26;Y:8),(X:12;Y:22));
function Inside(const Shape:TPenShape;X,Y:Double):Boolean;
var I,J:Integer;
begin
 Result:=False;J:=High(Shape);
 for I:=0 to High(Shape)do begin
  if((Shape[I].Y>Y)<>(Shape[J].Y>Y))then
   if X<(Shape[J].X-Shape[I].X)*(Y-Shape[I].Y)/(Shape[J].Y-Shape[I].Y)+Shape[I].X then Result:=not Result;
  J:=I;
 end;
end;
function PenToolCursor(DPI:Integer):TCursor;
var Step,Size,X,Y,SX,SY,Coverage,White,Stride:Integer;Info:TIconInfo;DIB:BITMAPINFO;
 ColorBitmap,MaskBitmap:HBITMAP;Pixels:PCursorPixels;Bits:Pointer;MaskBits:array of Byte;PX,PY:Double;P:TRGBQuad;
begin
  Step:=EnsureRange((DPI+12)div 24,4,12);Size:=Step*8;Result:=CursorBase+Step;
  if Handles[Step]<>0 then Exit;
  ColorBitmap:=0;MaskBitmap:=0;FillChar(DIB,SizeOf(DIB),0);
  DIB.bmiHeader.biSize:=SizeOf(BITMAPINFOHEADER);DIB.bmiHeader.biWidth:=Size;DIB.bmiHeader.biHeight:=-Size;
  DIB.bmiHeader.biPlanes:=1;DIB.bmiHeader.biBitCount:=32;DIB.bmiHeader.biCompression:=BI_RGB;
  ColorBitmap:=CreateDIBSection(0,DIB,DIB_RGB_COLORS,Bits,0,0);if ColorBitmap=0 then RaiseLastOSError;
  try
    Pixels:=PCursorPixels(Bits);Stride:=((Size+15)div 16)*2;SetLength(MaskBits,Stride*Size);
    // Explicit alpha and native AND bits avoid the palette-dependent 1-bit LCL
    // bitmap that turned transparent background into an opaque black square.
    // Four-by-four coverage also keeps the small pen outline smooth at any DPI.
    for Y:=0 to Size-1 do for X:=0 to Size-1 do begin
      Coverage:=0;White:=0;
      for SY:=0 to 3 do for SX:=0 to 3 do begin
        PX:=(X+(SX+0.5)/4)*32/Size;PY:=(Y+(SY+0.5)/4)*32/Size;
        if Inside(Outline,PX,PY)then begin Inc(Coverage);if not Inside(Body,PX,PY)then Inc(White);end;
      end;
      P.rgbReserved:=(Coverage*255+8)div 16;P.rgbRed:=(White*255+8)div 16;
      P.rgbGreen:=P.rgbRed;P.rgbBlue:=P.rgbRed;Pixels^[Y*Size+X]:=P;
      if Coverage=0 then MaskBits[Y*Stride+X div 8]:=MaskBits[Y*Stride+X div 8]or($80 shr(X mod 8));
    end;
    MaskBitmap:=CreateBitmap(Size,Size,1,1,@MaskBits[0]);if MaskBitmap=0 then RaiseLastOSError;
    FillChar(Info,SizeOf(Info),0);Info.fIcon:=False;Info.xHotspot:=MulDiv(3,Size,32);Info.yHotspot:=MulDiv(29,Size,32);
    Info.hbmMask:=MaskBitmap;Info.hbmColor:=ColorBitmap;
    Handles[Step]:=CreateIconIndirect(Info);if Handles[Step]=0 then RaiseLastOSError;
    Screen.Cursors[Result]:=Handles[Step];
  finally if MaskBitmap<>0 then DeleteObject(MaskBitmap);DeleteObject(ColorBitmap);end;
end;
procedure ReleaseCursors;
var I:Integer;
begin for I:=Low(Handles)to High(Handles)do if Handles[I]<>0 then begin
 // LCL owns registered handles and destroys them when the entry is removed.
 Screen.Cursors[CursorBase+I]:=0;Handles[I]:=0;
end;end;
finalization ReleaseCursors;
end.
