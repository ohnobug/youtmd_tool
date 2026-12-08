program WorkAreaRuntimeTests;
{$mode objfpc}{$H+}
uses SysUtils,Types,Windows,MultiMon,DesktopHost;
var Info:MONITORINFO;R:TRect;I,Checks:Integer;P:TPoint;
const Points:array[0..2]of TPoint=((X:960;Y:516),(X:0;Y:0),(X:-960;Y:516));
begin
 Checks:=0;
 try
  for I:=0 to High(Points)do begin
   P:=Points[I];FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);
   if not GetMonitorInfo(MonitorFromPoint(P,MONITOR_DEFAULTTONEAREST),@Info)then raise Exception.Create('native query failed');
   R:=WorkAreaAt(P);WriteLn('anchor=',P.X,',',P.Y,' sizeof=',SizeOf(Info),' native=',Info.rcWork.Left,',',Info.rcWork.Top,',',Info.rcWork.Right,',',Info.rcWork.Bottom,' WorkAreaAt=',R.Left,',',R.Top,',',R.Right,',',R.Bottom);
   if(R.Right<=R.Left)or(R.Bottom<=R.Top)or not EqualRect(R,Info.rcWork)then raise Exception.Create('invalid provider result');Inc(Checks);
  end;WriteLn('PASS ',Checks,' native dual-monitor workarea reads; no window/input/config operations');
 except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
end.
