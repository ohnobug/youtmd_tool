program CaptureDragPerformanceTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,ExtCtrls,StdCtrls,
 ScreenSelector,TestWindowIsolation;
type
 TPaintAccess=class(TPaintBox)
 public procedure RenderTo(DC:HDC);
 end;
var Desktop,Crop,Surface:TBitmap;Editor:TForm;Picture:TPaintBox;I,J:Integer;
 Origin,Start,Point,Local:TPoint;Frequency,Started,Finished:Int64;Elapsed:Double;
 Times:array[0..59]of Double;Swap:Double;BeforeForms:Integer;Profile,Previous:string;
procedure TPaintAccess.RenderTo(DC:HDC);
begin Canvas.Handle:=DC;try Paint;finally Canvas.Handle:=0;end;end;
begin
 Application.Initialize;HideTestApplicationWindow;
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Profile:=ExpandFileName('lib\capture-drag-performance\profile-'+IntToStr(GetCurrentProcessId));
 ForceDirectories(Profile);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Profile)));
 Desktop:=TBitmap.Create;Crop:=TBitmap.Create;Surface:=TBitmap.Create;Editor:=nil;
 try
  Desktop.SetSize(3840,2160);Desktop.Canvas.Brush.Color:=RGB(80,140,200);Desktop.Canvas.FillRect(Types.Rect(0,0,3840,2160));
  Desktop.Canvas.Brush.Color:=clYellow;Desktop.Canvas.FillRect(Types.Rect(300,250,500,450));
  Crop.SetSize(1920,1080);Crop.Canvas.CopyRect(Types.Rect(0,0,1920,1080),Desktop.Canvas,Types.Rect(200,200,2120,1280));Surface.SetSize(1920,1080);
  BeforeForms:=Screen.FormCount;Origin:=Types.Point(22000,22000);
  EditScreenshotAt(Crop,Types.Point(22200,22200),nil,False,Desktop,Origin);
  for I:=BeforeForms to Screen.FormCount-1 do if Screen.Forms[I].Caption='截图编辑'then Editor:=Screen.Forms[I];
  if Editor=nil then raise Exception.Create('Editor fixture was not created');
  for I:=0 to Editor.ComponentCount-1 do if Editor.Components[I]is TPaintBox then Picture:=TPaintBox(Editor.Components[I]);
  if Picture=nil then raise Exception.Create('Selection canvas was not created');
  // A never-shown form defers alClient layout. Benchmark a real 1080p preview.
  Picture.SetBounds(0,0,Editor.ClientWidth,Editor.ClientHeight);
  if(Picture.Width<>Surface.Width)or(Picture.Height<>Surface.Height)then
   raise Exception.Create('Benchmark canvas does not match the measured selection');
  Start:=Types.Point(Editor.Left+60,Editor.Top+80);Local:=Picture.ScreenToClient(Start);Picture.OnMouseDown(Picture,mbLeft,[],Local.X,Local.Y);
  QueryPerformanceFrequency(Frequency);
  for I:=0 to High(Times)do begin
   Point:=Types.Point(Start.X+I+8,Start.Y+(I mod 20)+8);Local:=Picture.ScreenToClient(Point);QueryPerformanceCounter(Started);
   Picture.OnMouseMove(Picture,[ssLeft],Local.X,Local.Y);TPaintAccess(Picture).RenderTo(Surface.Canvas.Handle);GdiFlush;QueryPerformanceCounter(Finished);
   Times[I]:=(Finished-Started)*1000/Frequency;
  end;
  Local:=Picture.ScreenToClient(Point);Picture.OnMouseUp(Picture,mbLeft,[],Local.X,Local.Y);
  Elapsed:=0;for I:=0 to High(Times)do Elapsed:=Elapsed+Times[I];
  for I:=0 to High(Times)-1 do for J:=I+1 to High(Times)do if Times[J]<Times[I]then begin Swap:=Times[I];Times[I]:=Times[J];Times[J]:=Swap;end;
  WriteLn('BENCH source=3840x2160 selection=1920x1080 samples=',Length(Times),' total_ms=',Elapsed:0:3,' median_ms=',Times[Length(Times)div 2]:0:3,' p95_ms=',Times[(Length(Times)*95)div 100]:0:3);
  if Editor.Visible then raise Exception.Create('Benchmark must never show a user-facing window');
  WriteLn('PASS benchmark uses a hidden editor, synthetic frozen pixels and no desktop capture');
 finally Editor.Free;Surface.Free;Crop.Free;Desktop.Free;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
