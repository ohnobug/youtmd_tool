program CaptureDragPerformanceTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,ExtCtrls,
 ScreenSelector,CaptureEditOverlay,TestWindowIsolation;
var Desktop,Crop,Surface:TBitmap;Editor:TForm;Picture:TPaintBox;Mask:TCaptureEditOverlay;I,J:Integer;
 Origin,Start,Point,Local:TPoint;Frequency,Started,Finished:Int64;Elapsed:Double;
 Times:array[0..59]of Double;Swap:Double;BeforeForms:Integer;Profile,Previous:string;Rgn,AfterRgn,FullRgn:HRGN;FixedBounds,Actual:TRect;DC:HDC;
begin
 try
 Application.Initialize;HideTestApplicationWindow;
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Profile:=ExpandFileName('lib\capture-drag-performance\profile-'+IntToStr(GetCurrentProcessId));
 ForceDirectories(Profile);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Profile)));
 Desktop:=TBitmap.Create;Crop:=TBitmap.Create;Surface:=TBitmap.Create;Editor:=nil;
 try
  Desktop.SetSize(3840,2160);Desktop.Canvas.Brush.Color:=RGB(80,140,200);Desktop.Canvas.FillRect(Types.Rect(0,0,3840,2160));
  Desktop.Canvas.Brush.Color:=clYellow;Desktop.Canvas.FillRect(Types.Rect(300,250,500,450));
  Crop.SetSize(1920,1080);Crop.Canvas.CopyRect(Types.Rect(0,0,1920,1080),Desktop.Canvas,Types.Rect(200,200,2120,1280));Surface.SetSize(3840,2160);
  BeforeForms:=Screen.FormCount;Origin:=Types.Point(22000,22000);
  EditScreenshotAt(Crop,Types.Point(22200,22200),nil,False,Desktop,Origin);
  for I:=BeforeForms to Screen.FormCount-1 do if Screen.Forms[I].Caption='截图编辑'then Editor:=Screen.Forms[I];
  for I:=BeforeForms to Screen.FormCount-1 do if Screen.Forms[I]is TCaptureEditOverlay then Mask:=TCaptureEditOverlay(Screen.Forms[I]);
  if Editor=nil then raise Exception.Create('Editor fixture was not created');
  for I:=0 to Editor.ComponentCount-1 do if Editor.Components[I]is TPaintBox then Picture:=TPaintBox(Editor.Components[I]);
  if Picture=nil then raise Exception.Create('Selection canvas was not created');
  // A never-shown form defers alClient layout. Benchmark a real 1080p preview.
  Picture.SetBounds(0,0,Editor.ClientWidth,Editor.ClientHeight);
  if(Picture.Width<>1920)or(Picture.Height<>1080)or(Mask=nil)then
   raise Exception.Create('Benchmark canvas does not match the measured selection');
  GetWindowRect(Editor.Handle,FixedBounds);Rgn:=CreateRectRgn(0,0,0,0);AfterRgn:=CreateRectRgn(0,0,0,0);DC:=Surface.Canvas.Handle;
  FullRgn:=CreateRectRgn(0,0,3840,2160);
  // A self-owned native mask is made visible only at x/y=22000, outside every
  // physical display. This preserves real dirty regions without showing UI.
  ShowWindow(Mask.Handle,SW_SHOWNOACTIVATE);
  Start:=Types.Point(Editor.Left+60,Editor.Top+80);Local:=Picture.ScreenToClient(Start);Picture.OnMouseDown(Picture,mbLeft,[],Local.X,Local.Y);
  Point:=Types.Point(Start.X+8,Start.Y+8);Local:=Picture.ScreenToClient(Point);Picture.OnMouseMove(Picture,[ssLeft],Local.X,Local.Y);
  SendMessageW(Mask.Handle,WM_PRINTCLIENT,WPARAM(DC),PRF_CLIENT);ValidateRect(Mask.Handle,nil);GdiFlush;
  QueryPerformanceFrequency(Frequency);
  for I:=0 to High(Times)do begin
   Point:=Types.Point(Start.X+I+9,Start.Y+(I mod 20)+9);Local:=Picture.ScreenToClient(Point);QueryPerformanceCounter(Started);
   Picture.OnMouseMove(Picture,[ssLeft],Local.X,Local.Y);
   if not Mask.SelectionDragging then raise Exception.Create('Benchmark did not enter fixed-canvas dragging');
   if GetUpdateRgn(Mask.Handle,Rgn,False)<=NULLREGION then raise Exception.Create('Benchmark has no native dirty region to paint');
   SelectClipRgn(DC,Rgn);SendMessageW(Mask.Handle,WM_PRINTCLIENT,WPARAM(DC),PRF_CLIENT);SelectClipRgn(DC,0);ValidateRect(Mask.Handle,nil);
   GdiFlush;QueryPerformanceCounter(Finished);
   if(I=0)and(ColorToRGB(Surface.Canvas.Pixels[250,500])<>RGB(80,140,200))then
    raise Exception.Create('Benchmark did not paint the actual full-size scene');
   Actual:=Mask.DragSelection;Types.OffsetRect(Actual,-Mask.Left,-Mask.Top);
   if ColorToRGB(Surface.Canvas.Pixels[Actual.Left+20,Actual.Bottom-1])<>ColorToRGB(clRed)then
    raise Exception.Create('Benchmark did not repaint the newest selection edge');
   Times[I]:=(Finished-Started)*1000/Frequency;
   GetWindowRect(Editor.Handle,Actual);if not EqualRect(Actual,FixedBounds)then raise Exception.Create('A drag moved the image HWND');
   GetWindowRgn(Mask.Handle,AfterRgn);GetRgnBox(AfterRgn,Actual);
   if not EqualRgn(AfterRgn,FullRgn)then raise Exception.Create('A drag changed the fixed overlay region');
  end;
  Local:=Picture.ScreenToClient(Point);Picture.OnMouseUp(Picture,mbLeft,[],Local.X,Local.Y);
  DeleteObject(FullRgn);DeleteObject(AfterRgn);DeleteObject(Rgn);
  Elapsed:=0;for I:=0 to High(Times)do Elapsed:=Elapsed+Times[I];
  for I:=0 to High(Times)-1 do for J:=I+1 to High(Times)do if Times[J]<Times[I]then begin Swap:=Times[I];Times[I]:=Times[J];Times[J]:=Swap;end;
  WriteLn('BENCH fixed_canvas=3840x2160 selection=1920x1080 samples=',Length(Times),' total_ms=',Elapsed:0:3,' median_ms=',Times[Length(Times)div 2]:0:3,' p95_ms=',Times[(Length(Times)*95)div 100]:0:3,' image_hwnd_moves=0 region_changes=0');
  if Editor.Visible or(Mask.Left<22000)or(Mask.Top<22000)then raise Exception.Create('Benchmark must never show a user-facing window');
  WriteLn('PASS benchmark uses an offscreen native mask, synthetic frozen pixels and no desktop capture');
 finally Editor.Free;Surface.Free;Crop.Free;Desktop.Free;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);Halt(1);end;end;
end.
