program CaptureResizeCommitTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,ExtCtrls,
 ScreenSelector,CaptureSelectionChrome,CaptureEditOverlay,TestWindowIsolation;
var Desktop,Crop,Painted:TBitmap;Editor,Tools:TForm;Picture:TPaintBox;Mask:TCaptureEditOverlay;
 Original:WNDPROC;Hook:HHOOK;Committing:Boolean;RegionEvents,PrematureDrops,WrongRectangles,Checks,I,H:Integer;
 Origin,Anchor,Point,Local:TPoint;Expected,R:TRect;PixelGaps:Integer;
function NoActivate(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if Code=HCBT_ACTIVATE then Exit(1);Result:=CallNextHookEx(0,Code,WP,LP);end;
procedure InspectFrozenFrame;
var Region:HRGN;Center:TPoint;
begin
 Region:=CreateRectRgn(0,0,0,0);
 try
  GetWindowRgn(Mask.Handle,Region);Center:=Types.Point((Expected.Left+Expected.Right)div 2-Mask.Left,(Expected.Top+Expected.Bottom)div 2-Mask.Top);
  // While the overlay still owns this pixel, every synchronous redraw must
  // retain the exact final frozen preview instead of a temporary dim frame.
  if PtInRegion(Region,Center.X,Center.Y)then begin
   SendMessageW(Mask.Handle,WM_PRINTCLIENT,WPARAM(Painted.Canvas.Handle),PRF_CLIENT);
   if ColorToRGB(Painted.Canvas.Pixels[Center.X,Center.Y])<>ColorToRGB(Desktop.Canvas.Pixels[Center.X,Center.Y])then Inc(PixelGaps);
  end;
 finally DeleteObject(Region);end;
end;
function TraceMask(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin
 if Committing and(Msg=WM_WINDOWPOSCHANGING)then begin
  Inc(RegionEvents);
  if not Mask.SelectionDragging then Inc(PrematureDrops);
  if not EqualRect(Mask.DragSelection,Expected)then Inc(WrongRectangles);
  InspectFrozenFrame;
 end;
 Result:=CallWindowProcW(Original,Wnd,Msg,WP,LP);
end;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
procedure OpenEditor;
var J:Integer;
begin
 EditScreenshotAt(Crop,Types.Point(22200,22200),nil,False,Desktop,Origin);
 for J:=0 to Screen.FormCount-1 do begin
  if Screen.Forms[J].ClassName='TPinForm'then Editor:=Screen.Forms[J];
  if Screen.Forms[J]is TCaptureEditOverlay then Mask:=TCaptureEditOverlay(Screen.Forms[J]);
 end;
 for J:=0 to Editor.ComponentCount-1 do begin
  if Editor.Components[J]is TPaintBox then Picture:=TPaintBox(Editor.Components[J]);
  if(Editor.Components[J]is TButton)and(TButton(Editor.Components[J]).Caption='贴到屏幕')then Tools:=TForm(TButton(Editor.Components[J]).Parent);
 end;
 SetWindowPos(Editor.Handle,0,Editor.Left,Editor.Top,Editor.Width,Editor.Height,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
 Picture.SetBounds(0,0,Editor.ClientWidth,Editor.ClientHeight);
 SetWindowLongPtrW(Editor.Handle,GWL_EXSTYLE,GetWindowLongPtrW(Editor.Handle,GWL_EXSTYLE)or WS_EX_NOACTIVATE);
 Editor.Visible:=True;ShowWindow(Editor.Handle,SW_SHOWNOACTIVATE);Mask.Visible:=True;ShowWindow(Mask.Handle,SW_SHOWNOACTIVATE);HideTestApplicationWindow;
 Original:=WNDPROC(SetWindowLongPtrW(Mask.Handle,GWLP_WNDPROC,PtrInt(@TraceMask)));
end;
procedure ReleaseDrag;
begin
 Expected:=Mask.DragSelection;Committing:=True;RegionEvents:=0;PrematureDrops:=0;WrongRectangles:=0;PixelGaps:=0;
 try Local:=Mask.ScreenToClient(Point);Mask.OnMouseUp(Mask,mbLeft,[],Local.X,Local.Y);finally Committing:=False;end;
 Check(RegionEvents>0,'native region commit is observed during mouse release');
 Check(PrematureDrops=0,'final frozen preview remains active throughout the native region transition');
 Check(WrongRectangles=0,'native transition uses the final preview rectangle without reverting to the old size');
 Check(PixelGaps=0,'native transition retains exact frozen pixels until the final image is exposed');
 GetWindowRect(Editor.Handle,R);Check(EqualRect(R,Expected),'committed native image bounds exactly match the last visible drag preview');
 Check(not Mask.SelectionDragging,'commit returns to ordinary editing');
end;
procedure Drag(Handle,DX,DY:Integer);
begin
 Picture.SetBounds(0,0,Editor.ClientWidth,Editor.ClientHeight);
 if Handle=0 then Anchor:=Types.Point(Editor.Left+80,Editor.Top+80)else Anchor:=CaptureHandlePoint(Editor.BoundsRect,Handle);
 Local:=Picture.ScreenToClient(Anchor);Picture.OnMouseDown(Picture,mbLeft,[],Local.X,Local.Y);
 Point:=Types.Point(Anchor.X+DX,Anchor.Y+DY);
 // The first move starts whole-selection dragging; subsequent input belongs
 // to the actual full-screen capture surface, including the release event.
 Local:=Picture.ScreenToClient(Point);Picture.OnMouseMove(Picture,[ssLeft],Local.X,Local.Y);
 Local:=Mask.ScreenToClient(Point);Mask.OnMouseMove(Mask,[ssLeft],Local.X,Local.Y);
 Check(Mask.SelectionDragging,'move or resize uses the fixed frozen canvas');
 Painted.SetSize(Mask.Width,Mask.Height);SendMessageW(Mask.Handle,WM_PRINTCLIENT,WPARAM(Painted.Canvas.Handle),PRF_CLIENT);
 ReleaseDrag;
end;
begin
 Application.Initialize;HideTestApplicationWindow;Hook:=SetWindowsHookEx(WH_CBT,@NoActivate,0,GetCurrentThreadId);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(ExpandFileName('lib\tests\resize-commit-'+IntToStr(GetCurrentProcessId)))));
 Desktop:=TBitmap.Create;Crop:=TBitmap.Create;Painted:=TBitmap.Create;Editor:=nil;
 try
  try
   Desktop.SetSize(1000,800);Desktop.Canvas.Brush.Color:=RGB(40,80,120);Desktop.Canvas.FillRect(0,0,1000,800);
   Crop.SetSize(320,240);Crop.Canvas.CopyRect(Types.Rect(0,0,320,240),Desktop.Canvas,Types.Rect(200,200,520,440));Origin:=Types.Point(22000,22000);
   OpenEditor;
   Drag(0,100,30);Drag(0,-100,-30);Drag(5,120,80);Drag(1,40,30);Drag(5,-80,-60);Drag(3,40,-20);
   for H:=1 to 8 do begin Drag(H,12,9);Drag(H,-12,-9);end;
   Check((Editor.Left>=22000)and(Mask.Left>=22000)and not Tools.Visible,'regression uses only synthetic offscreen surfaces');
   WriteLn('PASS ',Checks,' repeated move, border resize and continuous final-size commit checks');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally
  if(Mask<>nil)and(Original<>nil)then SetWindowLongPtrW(Mask.Handle,GWLP_WNDPROC,PtrInt(Original));
  Editor.Free;Painted.Free;Crop.Free;Desktop.Free;if Hook<>0 then UnhookWindowsHookEx(Hook);
 end;
end.
