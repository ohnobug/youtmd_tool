program WidgetTransparencyTests;
{$mode objfpc}{$H+}
uses Interfaces,Forms,SysUtils,Classes,Types,Windows,WidgetModel,WidgetManager,
 DesktopServices,AlphaWidgetRaster,TestWindowIsolation;
type TPixel=packed record B,G,R,A:Byte;end;
 TPixelArray=array[0..$7ffffff]of TPixel;PPixelArray=^TPixelArray;
var Previous,Base:string;Host,W:HWND;Model:TClockInstance;Raster:TAlphaWidgetRaster;
 P,Full:PPixelArray;I,Clear,Ink,Checks:Integer;Style:PtrInt;Through,Scaled:Boolean;Snapshot:TBytes;
procedure Check(OK:Boolean;const Detail:string);
begin if not OK then begin WriteLn('FAIL '+Detail);Halt(1);end;Inc(Checks);WriteLn('PASS '+Detail);end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\widget-transparency-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
 Host:=InitializeTestDesktopServices;
 try
  Model:=Services.Clocks.Collection.Add(12);Model.Enabled:=False;Model.Opacity:=53;Model.Scale:=110;
  Raster:=TAlphaWidgetRaster.Create(138,77);
  try
   Raster.Render(Model,Services.Clocks.Collection.Template(12),EncodeDate(2026,12,7)+EncodeTime(15,20,0,0));
   P:=PPixelArray(Raster.Pixels);Clear:=0;Ink:=0;
   for I:=0 to 138*77-1 do begin if P^[I].A=0 then Inc(Clear)else Inc(Ink);end;
   Check((Clear>138*77*3 div 4)and(Ink>100),'income countdown pixels contain transparent background and visible text');
   SetLength(Snapshot,138*77*4);Move(P^,Snapshot[0],Length(Snapshot));Full:=PPixelArray(@Snapshot[0]);
   Raster.Render(Model,Services.Clocks.Collection.Template(12),EncodeDate(2026,12,7)+EncodeTime(15,20,0,0),False,53);P:=PPixelArray(Raster.Pixels);Scaled:=True;
   for I:=0 to 138*77-1 do begin
    Scaled:=Scaled and(P^[I].A=(Integer(Full^[I].A)*53+50)div 100)and(P^[I].R=(Integer(Full^[I].R)*53+50)div 100)and
      (P^[I].G=(Integer(Full^[I].G)*53+50)div 100)and(P^[I].B=(Integer(Full^[I].B)*53+50)div 100);
    Scaled:=Scaled and(P^[I].R<=P^[I].A)and(P^[I].G<=P^[I].A)and(P^[I].B<=P^[I].A);
   end;
   Check(Scaled,'53 percent scales premultiplied text once and keeps zero-alpha background zero');
  finally Raster.Free;end;
  Model.Enabled:=True;
  for Through:=False to True do begin
   Model.ClickThrough:=Through;Services.Clocks.Refresh(True);W:=Services.Clocks.WindowFor(Model);
   Check((W<>0)and(GetParent(W)=Host)and(Services.Clocks.ErrorText=''),'clock stays inside the isolated offscreen composition host');
   Style:=GetWindowLongPtrW(W,GWL_EXSTYLE);
   Check((Style and $00200000)<>0,'transparent composition does not allocate an opaque HWND redirection background');
   Check((Style and WS_EX_LAYERED)=0,'pixel-alpha presentation is not flattened through a global layered-window bitmap');
   Check(((Style and WS_EX_TRANSPARENT)<>0)=Through,'click-through preference remains independent of transparency');
   Check(GetPropW(W,'OffWorkCountdown.AlphaSurface')=1,'clock presents the real premultiplied alpha surface');
  end;
  Check(Model.Opacity=53,'saved opacity is preserved');Model.Enabled:=False;Services.Clocks.Refresh;
 finally StopTestDesktopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(Previous));end;
 WriteLn('PASS ',Checks,' desktop pixel-alpha and background isolation checks');
end.
