
Unit AlphaWidgetRaster;
{$mode objfpc}{$H+}

Interface

Uses Classes,SysUtils,Windows,Types,Graphics,WidgetModel,WidgetRenderer;

Type
  TAlphaWidgetRaster = Class
    Private
      FColorDC,FMaskDC: HDC;
      FColorBitmap,FMaskBitmap,FOldColor,FOldMask: HBITMAP;
      FColorCanvas,FMaskCanvas: TCanvas;
      FColor,FMask: Pointer;
      FWidth,FHeight: Integer;
    Public
      constructor Create(Width,Height:Integer);
      destructor Destroy;
      override;
      Procedure Render(M:TClockInstance;Const Template:TClockTemplate;UTC:TDateTime;Adjusting:Boolean=False;Opacity:Integer=100);
      Procedure PaintTo(Canvas:TCanvas;Const Bounds:TRect;Opacity:Integer=100);
      property Pixels: Pointer read FColor;
      property Width: Integer read FWidth;
      property Height: Integer read FHeight;
  End;

Implementation

Type TNativeBlend=packed record Operation,Flags,ConstantAlpha,AlphaFormat:Byte;end;
Function BlendRaster(Dest:HDC;X,Y,W,H:Integer;Source:HDC;SX,SY,SW,SH:Integer;Blend:TNativeBlend):BOOL;stdcall;
  external 'msimg32.dll' name 'AlphaBlend';

Type TPixel = packed Record
  B,G,R,A: Byte;
End;
TPixels = array[0..$7FFFFFF] Of TPixel;
PPixels = ^TPixels;
constructor TAlphaWidgetRaster.Create(Width,Height:Integer);

Var Info: TBitmapInfo;
Begin
  inherited Create;
  FWidth := Width;
  FHeight := Height;
  FillChar(Info,SizeOf(Info),0);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := Width;
  Info.bmiHeader.biHeight := -Height;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;
  FColorDC := CreateCompatibleDC(0);
  FMaskDC := CreateCompatibleDC(0);
  FColorBitmap := CreateDIBSection(FColorDC,Info,DIB_RGB_COLORS,FColor,0,0);
  FMaskBitmap := CreateDIBSection(FMaskDC,Info,DIB_RGB_COLORS,FMask,0,0);
  If (FColorDC=0)Or(FMaskDC=0)Or(FColorBitmap=0)Or(FMaskBitmap=0)Then RaiseLastOSError;
  FOldColor := SelectObject(FColorDC,FColorBitmap);
  FOldMask := SelectObject(FMaskDC,FMaskBitmap);
  FColorCanvas := TCanvas.Create;
  FColorCanvas.Handle := FColorDC;
  FMaskCanvas := TCanvas.Create;
  FMaskCanvas.Handle := FMaskDC;
End;
destructor TAlphaWidgetRaster.Destroy;
Begin
  If FColorCanvas<>Nil Then
    Begin
      FColorCanvas.Handle := 0;
      FColorCanvas.Free;
    End;
  If FMaskCanvas<>Nil Then
    Begin
      FMaskCanvas.Handle := 0;
      FMaskCanvas.Free;
    End;
  If FOldColor<>0 Then SelectObject(FColorDC,FOldColor);
  If FOldMask<>0 Then SelectObject(FMaskDC,FOldMask);
  If FColorBitmap<>0 Then DeleteObject(FColorBitmap);
  If FMaskBitmap<>0 Then DeleteObject(FMaskBitmap);
  If FColorDC<>0 Then DeleteDC(FColorDC);
  If FMaskDC<>0 Then DeleteDC(FMaskDC);
  inherited;
End;
Procedure TAlphaWidgetRaster.Render(M:TClockInstance;Const Template:TClockTemplate;UTC:TDateTime;Adjusting:Boolean;Opacity:Integer);

Var I: Integer;
  C,A: PPixels;
Begin
  if Opacity<0 then Opacity:=0 else if Opacity>100 then Opacity:=100;
  RenderWidget(FColorCanvas,Types.Rect(0,0,FWidth,FHeight),M,Template,UTC,True,False,wcDesktop);
  RenderWidget(FMaskCanvas,Types.Rect(0,0,FWidth,FHeight),M,Template,UTC,True,True,wcDesktop);
  If Adjusting Then
    Begin
      FColorCanvas.Brush.Style := bsClear;
      FColorCanvas.Pen.Color := $e97539;
      FColorCanvas.Pen.Width := 3;
      FColorCanvas.Rectangle(2,2,FWidth-2,FHeight-2);
      FColorCanvas.Brush.Style := bsSolid;
      FMaskCanvas.Brush.Style := bsClear;
      FMaskCanvas.Pen.Color := clWhite;
      FMaskCanvas.Pen.Width := 3;
      FMaskCanvas.Rectangle(2,2,FWidth-2,FHeight-2);
      FMaskCanvas.Brush.Style := bsSolid;
    End;
  GdiFlush;
  C := PPixels(FColor);
  A := PPixels(FMask);
  For I:=0 To FWidth*FHeight-1 Do
    Begin
      C^[I].A := A^[I].B;
      // Drawing over black already premultiplies GDI's edge coverage. The
      // separate white mask keeps genuinely black configured hands opaque.
      If C^[I].A=0 Then
        Begin
          C^[I].R := 0;
          C^[I].G := 0;
          C^[I].B := 0;
        End;
      // HALFTONE resampling can round a colour edge slightly above the separately
      // resampled coverage. Direct2D requires every premultiplied channel <= A.
      If C^[I].R>C^[I].A Then C^[I].R := C^[I].A;
      If C^[I].G>C^[I].A Then C^[I].G := C^[I].A;
      If C^[I].B>C^[I].A Then C^[I].B := C^[I].A;
      // Apply opacity to the premultiplied surface itself. A global HWND
      // alpha bitmap would composite the text over a black window rectangle.
      if Opacity<>100 then begin
        C^[I].A:=(Integer(C^[I].A)*Opacity+50)div 100;
        C^[I].R:=(Integer(C^[I].R)*Opacity+50)div 100;
        C^[I].G:=(Integer(C^[I].G)*Opacity+50)div 100;
        C^[I].B:=(Integer(C^[I].B)*Opacity+50)div 100;
      end;
    End;
End;
Procedure TAlphaWidgetRaster.PaintTo(Canvas:TCanvas;Const Bounds:TRect;Opacity:Integer);
Var Blend:TNativeBlend;
Begin
  If Opacity<0 Then Opacity:=0 Else If Opacity>100 Then Opacity:=100;
  FillChar(Blend,SizeOf(Blend),0);Blend.ConstantAlpha:=Round(Opacity*255/100);Blend.AlphaFormat:=1;
  If Not BlendRaster(Canvas.Handle,Bounds.Left,Bounds.Top,Bounds.Right-Bounds.Left,
    Bounds.Bottom-Bounds.Top,FColorDC,0,0,FWidth,FHeight,Blend)Then RaiseLastOSError;
End;
End.
