unit WorkspaceSnapshot;
{$mode objfpc}{$H+}
interface
uses Controls,Graphics;
procedure RenderWorkspace(Root:TWinControl;Bitmap:Graphics.TBitmap);
implementation
uses Types,Windows,LMessages;
procedure RenderWorkspace(Root:TWinControl;Bitmap:Graphics.TBitmap);
var Origin:TPoint;
 procedure ClipParents(C:TControl);
 var P:TWinControl;A:TPoint;
 begin
  P:=C.Parent;
  while P<>nil do begin
   A:=P.ClientToScreen(Types.Point(0,0));IntersectClipRect(Bitmap.Canvas.Handle,A.X-Origin.X,A.Y-Origin.Y,A.X-Origin.X+P.ClientWidth,A.Y-Origin.Y+P.ClientHeight);
   if P=Root then Break;P:=P.Parent;
  end;
 end;
 procedure PaintChildren(P:TWinControl);
 var I,Saved:Integer;C:TControl;A:TPoint;
 begin
  for I:=0 to P.ControlCount-1 do begin
   C:=P.Controls[I];if not C.IsVisible or not(C is TGraphicControl)then Continue;
   Saved:=SaveDC(Bitmap.Canvas.Handle);
   try
    ClipParents(C);A:=C.ClientToScreen(Types.Point(0,0));SetViewportOrgEx(Bitmap.Canvas.Handle,A.X-Origin.X,A.Y-Origin.Y,nil);
    IntersectClipRect(Bitmap.Canvas.Handle,0,0,C.Width,C.Height);C.Perform(LM_PAINT,Bitmap.Canvas.Handle,0);
   finally RestoreDC(Bitmap.Canvas.Handle,Saved);end;
  end;
  for I:=0 to P.ControlCount-1 do begin
   C:=P.Controls[I];if not C.IsVisible or not(C is TWinControl)then Continue;
   Saved:=SaveDC(Bitmap.Canvas.Handle);
   try
    ClipParents(C);A:=C.ClientToScreen(Types.Point(0,0));TWinControl(C).PaintTo(Bitmap.Canvas,A.X-Origin.X,A.Y-Origin.Y);
    PaintChildren(TWinControl(C));
   finally RestoreDC(Bitmap.Canvas.Handle,Saved);end;
  end;
 end;
begin
 Bitmap.SetSize(Root.ClientWidth,Root.ClientHeight);Bitmap.Canvas.Brush.Color:=clFuchsia;Bitmap.Canvas.FillRect(0,0,Bitmap.Width,Bitmap.Height);
 Origin:=Root.ClientToScreen(Types.Point(0,0));Root.PaintTo(Bitmap.Canvas,0,0);PaintChildren(Root);
end;
end.
