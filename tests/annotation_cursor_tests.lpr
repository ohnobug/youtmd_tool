program AnnotationCursorTests;
{$mode objfpc}{$H+}
uses Interfaces,Forms,SysUtils,Windows,Graphics,Controls,AnnotationCursor,TestWindowIsolation;
var Surface:TBitmap;Info:TIconInfo;BM:Windows.TBitmap;Cursor,Copy:HCURSOR;
 I,J,Size,Checks:Integer;PPI:Integer;Ink:TColor;PNG:TPortableNetworkGraphic;
const DPIs:array[0..4]of Integer=(96,120,144,192,288);
 Backgrounds:array[0..2]of TColor=(clWhite,clBlack,$00DB9A4B);
procedure Check(OK:Boolean;const Msg:string);
begin Inc(Checks);if not OK then raise Exception.Create(Msg);WriteLn('PASS ',Msg);end;
begin
 try
  Application.Initialize;HideTestApplicationWindow;Surface:=TBitmap.Create;
  try
   ForceDirectories('lib\annotation-cursor');
   for I:=0 to High(DPIs)do begin
    PPI:=DPIs[I];Cursor:=Screen.Cursors[PenToolCursor(PPI)];FillChar(Info,SizeOf(Info),0);
    Check(GetIconInfo(Cursor,Info),'pen is a native Windows cursor at '+IntToStr(PPI)+' DPI');
    try
     Windows.GetObject(Info.hbmMask,SizeOf(BM),@BM);Size:=BM.bmWidth;
     WriteLn('INFO dpi=',PPI,' mask=',BM.bmWidth,'x',BM.bmHeight,' bpp=',BM.bmBitsPixel,' color=',Info.hbmColor);
     Check((Info.xHotspot=DWORD(MulDiv(3,Size,32)))and(Info.yHotspot=DWORD(MulDiv(29,Size,32))),'hotspot stays at the pen tip');
    finally DeleteObject(Info.hbmMask);if Info.hbmColor<>0 then DeleteObject(Info.hbmColor);end;
    for J:=0 to High(Backgrounds)do begin
     Surface.SetSize(Size+4,Size+4);Surface.Canvas.Brush.Color:=Backgrounds[J];Surface.Canvas.FillRect(0,0,Surface.Width,Surface.Height);
     Copy:=CopyIcon(Cursor);
     try Check((Copy<>0)and DrawIconEx(Surface.Canvas.Handle,2,2,Copy,0,0,0,0,DI_NORMAL),'recorder-style cursor copy renders through DrawIconEx');
     finally if Copy<>0 then DestroyIcon(Copy);end;
     GdiFlush;Ink:=ColorToRGB(Backgrounds[J]);
     WriteLn('INFO background=',IntToHex(Ink,6),' corner=',IntToHex(ColorToRGB(Surface.Canvas.Pixels[2,2]),6));
     if(I=0)and(J=0)then begin PNG:=TPortableNetworkGraphic.Create;try PNG.Assign(Surface);PNG.SaveToFile('lib\annotation-cursor\render.png');finally PNG.Free;end;end;
     Check((ColorToRGB(Surface.Canvas.Pixels[2,2])=Ink)and(ColorToRGB(Surface.Canvas.Pixels[Size+1,2])=Ink)
      and(ColorToRGB(Surface.Canvas.Pixels[2,Size+1])=Ink)and(ColorToRGB(Surface.Canvas.Pixels[Size+1,Size+1])=Ink),
      'transparent pen corners preserve background '+IntToStr(J)+' at '+IntToStr(PPI)+' DPI');
     if J=0 then Check(ColorToRGB(Surface.Canvas.Pixels[2+MulDiv(16,Size,32),2+MulDiv(15,Size,32)])=0,
      'the actual pen body remains visible on a light background');
    end;
   end;
   Check(TestApplicationWindowIsolated,'cursor tests never replace the active system pointer');
   WriteLn('PASS ',Checks,' pen cursor alpha and recorder-copy checks');
  finally Surface.Free;end;
 except on E:Exception do begin WriteLn('FAIL ',E.Message);Halt(1);end;end;
end.
