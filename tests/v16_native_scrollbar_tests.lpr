program V16NativeScrollbarTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Math,Windows,Controls,Graphics,
 ComCtrls,CommCtrl,V16Style,V16Scrollbars,TestWindowIsolation;
var F:TForm;List:TV16ListView;Skin:TV16NativeScrollbar;Bitmap:TBitmap;
 Bar,Track,Thumb,Bounds:TRect;Info:TScrollInfo;P:TPoint;I,J,K,PPI,Count,Ink,Before:Integer;
procedure Check(OK:Boolean;const S:string);
begin Inc(Count);if not OK then raise Exception.Create('FAIL '+S);WriteLn('PASS ',S);end;
function PointParam(X,Y:Integer):LPARAM;
begin Result:=LPARAM(Word(X))or(LPARAM(Word(Y))shl 16);end;
procedure PrintList(const Name:string);
begin
 Bitmap.SetSize(List.Width,List.Height);Bitmap.Canvas.Brush.Color:=clFuchsia;
 Bitmap.Canvas.FillRect(0,0,Bitmap.Width,Bitmap.Height);
 SendMessageW(List.Handle,WM_PRINT,WPARAM(Bitmap.Canvas.Handle),PRF_NONCLIENT or PRF_CLIENT or PRF_ERASEBKGND);
 with TPortableNetworkGraphic.Create do try Assign(Bitmap);SaveToFile('lib\scroll-ui-fix\'+Name);finally Free;end;
end;
procedure SkinWidth(MaxWidth:Integer;const State:string);
var X,Y:Integer;
begin
 Y:=(Thumb.Top+Thumb.Bottom)div 2;Ink:=0;
 for X:=Bar.Left to Bar.Right-1 do if Bitmap.Canvas.Pixels[X,Y]<>List.Color then Inc(Ink);
 Check((Ink>0)and(Ink<=MulDiv(MaxWidth,PPI,96)),State+' thumb is a narrow capsule at '+IntToStr(PPI));
 for X:=Bar.Left to Bar.Right-1 do
  Check((Bitmap.Canvas.Pixels[X,Bar.Top]=List.Color)and(Bitmap.Canvas.Pixels[X,Bar.Bottom-1]=List.Color),
   State+' track has no gray arrows at '+IntToStr(PPI));
end;
begin
 try
  Application.Initialize;HideTestApplicationWindow;Bitmap:=TBitmap.Create;
  ForceDirectories('lib\scroll-ui-fix');
  try
   for J:=0 to 2 do begin
    F:=TForm.CreateNew(nil);
    try
     F.BorderStyle:=bsNone;F.Position:=poDesigned;F.SetBounds(22000,22000,520,340);
     F.ShowInTaskbar:=stNever;F.Color:=V16Background;
     List:=TV16ListView.Create(F);List.Parent:=F;List.SetBounds(10,10,480,300);
     List.BorderStyle:=bsNone;List.Color:=V16Background;List.Font.Height:=-12;
     List.ViewStyle:=vsReport;List.ShowColumnHeaders:=False;List.RowSelect:=True;List.ReadOnly:=True;
     List.Columns.Add.Width:=300;List.Columns.Add.Width:=100;
     List.Items.BeginUpdate;
     try for I:=0 to 79 do with List.Items.Add do begin Caption:='File '+IntToStr(I);SubItems.Add('32 KB');end;
     finally List.Items.EndUpdate;end;
     PPI:=96+J*48;if PPI<>96 then F.AutoAdjustLayout(lapAutoAdjustForDPI,96,PPI,1,1);
     F.HandleNeeded;SetWindowLongPtrW(F.Handle,GWL_EXSTYLE,(GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
     F.Visible:=True;ShowWindow(F.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;HideTestApplicationWindow;
     Skin:=TV16NativeScrollbar(GetPropW(List.Handle,'OWC.V16.ScrollSkin'));
     Check(Skin<>nil,'native list creates its scrollbar skin');
     Check(Skin.Geometry(Bar,Track,Thumb),'overflow uses the real native scroll range');
     GetWindowRect(List.Handle,Bounds);PrintList('list-idle-'+IntToStr(PPI)+'.png');SkinWidth(3,'idle');
     P:=Types.Point((Bar.Left+Bar.Right)div 2,(Thumb.Top+Thumb.Bottom)div 2);
     Check(SendMessageW(List.Handle,WM_NCHITTEST,0,PointParam(Bounds.Left+P.X,Bounds.Top+P.Y))=HTVSCROLL,'full track remains an accessible hit target');
     SendMessageW(List.Handle,WM_NCMOUSEMOVE,HTVSCROLL,PointParam(Bounds.Left+P.X,Bounds.Top+P.Y));
     PrintList('list-hover-'+IntToStr(PPI)+'.png');SkinWidth(5,'hover');
     SendMessageW(List.Handle,WM_NCLBUTTONDOWN,HTVSCROLL,PointParam(Bounds.Left+Bar.Left+1,Bounds.Top+P.Y));
     Check(List.ScrollbarDragging,'drag can begin outside the narrow visible capsule');
     Check(GetCapture<>List.Handle,'offscreen fixture never captures the user mouse');
     SendMessageW(List.Handle,WM_MOUSEMOVE,MK_LBUTTON,PointParam(P.X,Track.Bottom+100));
     SendMessageW(List.Handle,WM_LBUTTONUP,0,PointParam(P.X,Track.Bottom+100));
     Check(not List.ScrollbarDragging,'mouse release ends dragging');
     Check(List.TopItem.Index>0,'capsule drag scrolls actual file rows rather than only moving its paint');
     Check(Skin.Geometry(Bar,Track,Thumb)and(Thumb.Bottom=Track.Bottom),'thumb reaches the actual end of the native list');
     PrintList('list-bottom-'+IntToStr(PPI)+'.png');
     Before:=List.TopItem.Index;
     SendMessageW(List.Handle,WM_NCLBUTTONDOWN,HTVSCROLL,PointParam(Bounds.Left+P.X,Bounds.Top+Track.Top));
     Check(List.TopItem.Index<Before,'clicking the invisible track pages the real rows');
     Before:=List.TopItem.Index;
     SendMessageW(List.Handle,WM_MOUSEWHEEL,WPARAM(Word(-120))shl 16,
       PointParam(Bounds.Left+MulDiv(10,PPI,96),Bounds.Top+MulDiv(10,PPI,96)));
     Check(List.TopItem.Index>Before,'native wheel scrolling remains available');
     List.Items[0].Selected:=True;List.Items[0].Focused:=True;
     SendMessageW(List.Handle,WM_KEYDOWN,VK_END,0);
     Check((List.Selected<>nil)and(List.Selected.Index=List.Items.Count-1),'keyboard End still selects the last native row');
     SendMessageW(List.Handle,$02A2,0,0);PrintList('list-leave-'+IntToStr(PPI)+'.png');
     Check(Skin.Geometry(Bar,Track,Thumb),'leaving hover retains accurate geometry');SkinWidth(3,'leave');
     List.Items.BeginUpdate;
     try for K:=List.Items.Count-1 downto 1 do List.Items.Delete(K);finally List.Items.EndUpdate;end;
     Application.ProcessMessages;
     Check(not Skin.Geometry(Bar,Track,Thumb),'short lists remove the scrollbar and recover client space');
     FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);Info.fMask:=SIF_POS;
     GetScrollInfo(List.Handle,SB_VERT,Info);Check(Info.nPos=0,'shrinking a list resets its native scroll position');
    finally F.Free;end;
   end;
  finally Bitmap.Free;HideTestApplicationWindow;end;
  WriteLn('PASS ',Count,' native list scrollbar, input and DPI checks');
 except on E:Exception do begin WriteLn(E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
