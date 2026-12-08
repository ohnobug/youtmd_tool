program V16ScrollBoxTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Math,Windows,Controls,ExtCtrls,StdCtrls,
  Graphics,LMessages,V16ScrollBox,TestWindowIsolation;

type
 TTestScrollBox=class(TV16ScrollBox)
 public Lines:Cardinal;function Wheel(Delta:Integer):Boolean;
 protected function SystemWheelLines:Cardinal;override;procedure CapturePointer(Value:Boolean);override;
 end;

var F:TForm;Box,Manual:TTestScrollBox;Panels:array[0..5]of TPanel;
 Tail:TPanel;B,Track,Thumb:TRect;WindowBounds,ChildBounds:Windows.TRect;
 I,N,InitialRange,Limit,Target,PPI,Gap:Integer;P:TPoint;Bitmap:TBitmap;PNG:TPortableNetworkGraphic;
 Created,Exited,KernelBefore,UserBefore,KernelAfter,UserAfter:TFileTime;CPUTimeBefore,CPUTimeAfter:QWord;Pending:Windows.TMsg;

procedure Check(OK:Boolean;const Name:string);
begin Inc(N);if not OK then raise Exception.Create('FAIL '+Name);WriteLn('PASS ',Name);end;

function TTestScrollBox.SystemWheelLines:Cardinal;begin Result:=Lines;end;
procedure TTestScrollBox.CapturePointer(Value:Boolean);begin { Tests never capture the user's mouse. }end;
function TTestScrollBox.Wheel(Delta:Integer):Boolean;begin Result:=DoMouseWheel([],Delta,Types.Point(10,10));end;

procedure Pump(MS:Integer);
var UntilTick:QWord;
begin UntilTick:=GetTickCount64+QWord(MS);repeat Application.ProcessMessages;Sleep(2);until GetTickCount64>=UntilTick;end;

function PointParam(X,Y:Integer):LPARAM;
begin Result:=LPARAM(Word(X))or(LPARAM(Word(Y))shl 16);end;

procedure PrintBox(C:TTestScrollBox;const Name:string);
begin
 Bitmap.SetSize(C.Width,C.Height);Bitmap.Canvas.Brush.Color:=clFuchsia;Bitmap.Canvas.FillRect(Bitmap.Canvas.ClipRect);
 C.Perform(WM_PRINT,WPARAM(Bitmap.Canvas.Handle),PRF_NONCLIENT or PRF_CLIENT or PRF_ERASEBKGND or PRF_CHILDREN);
 PNG.Assign(Bitmap);PNG.SaveToFile('lib\scroll-ui-fix\'+Name);
end;

procedure CheckScrollbarSkin(C:TTestScrollBox;DPI:Integer);
var Bar,Track,Thumb:TRect;Bounds:Windows.TRect;X,Y,Ink:Integer;
begin
 Check(C.ScrollbarGeometry(Bar,Track,Thumb),'skin fixture has scrollable content');
 GetWindowRect(C.Handle,Bounds);
 SendMessageW(C.Handle,$02A2,0,0);
 PrintBox(C,'scroll-idle-'+IntToStr(DPI)+'.png');
 Y:=(Thumb.Top+Thumb.Bottom)div 2;Ink:=0;
 for X:=Bar.Left to Bar.Right-1 do if Bitmap.Canvas.Pixels[X,Y]<>C.Color then Inc(Ink);
 Check((Ink>0)and(Ink<=MulDiv(3,DPI,96)),'idle thumb stays within three logical pixels at '+IntToStr(DPI));
 SendMessageW(C.Handle,WM_NCMOUSEMOVE,HTVSCROLL,PointParam(Bounds.Left+(Bar.Left+Bar.Right)div 2,Bounds.Top+Y));
 PrintBox(C,'scroll-hover-'+IntToStr(DPI)+'.png');Ink:=0;
 for X:=Bar.Left to Bar.Right-1 do if Bitmap.Canvas.Pixels[X,Y]<>C.Color then Inc(Ink);
 Check((Ink>0)and(Ink<=MulDiv(5,DPI,96)),'hover thumb stays within five logical pixels at '+IntToStr(DPI));
 for X:=Bar.Left to Bar.Right-1 do
  Check((Bitmap.Canvas.Pixels[X,Bar.Top]=C.Color)and(Bitmap.Canvas.Pixels[X,Bar.Bottom-1]=C.Color),
   'track ends retain page color without native arrows at '+IntToStr(DPI));
 SendMessageW(C.Handle,$02A2,0,0);
end;

begin
 try
  Application.Initialize;HideTestApplicationWindow;F:=TForm.CreateNew(nil);Bitmap:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;
  try
   F.BorderStyle:=bsNone;F.Position:=poDesigned;F.SetBounds(10000,10000,660,440);
   F.ShowInTaskbar:=stNever;F.Color:=$FBF8F6;F.Font.Name:='Microsoft YaHei UI';F.Font.Height:=-13;
   Box:=TTestScrollBox.Create(F);Box.Parent:=F;Box.SetBounds(15,20,310,380);Box.BorderStyle:=bsNone;Box.Color:=$FBF8F6;Box.HorzScrollBar.Visible:=False;Box.Lines:=3;
   for I:=0 to High(Panels)do begin
    Panels[I]:=TPanel.Create(F);with Panels[I]do begin Parent:=Box;SetBounds(2,I*104,282,94);BevelOuter:=bvNone;Color:=clWhite;Caption:='设置分组 '+IntToStr(I+1);end;
   end;
   Manual:=TTestScrollBox.Create(F);Manual.Parent:=F;Manual.SetBounds(340,20,300,380);Manual.BorderStyle:=bsNone;Manual.Color:=$FBF8F6;Manual.HorzScrollBar.Visible:=False;Manual.Lines:=3;
   Tail:=TPanel.Create(F);Tail.Parent:=Manual;Tail.SetBounds(2,420,270,40);Tail.Caption:='最后一项';Tail.BevelOuter:=bvNone;Tail.Color:=clWhite;
   Manual.VertScrollBar.Range:=460;
   F.HandleNeeded;Box.HandleNeeded;Manual.HandleNeeded;for I:=0 to High(Panels)do Panels[I].HandleNeeded;Tail.HandleNeeded;
   SetWindowLongPtrW(F.Handle,GWL_EXSTYLE,GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
   F.Visible:=True;ShowWindow(F.Handle,SW_SHOWNOACTIVATE);Pump(30);Box.RefreshScrollMetrics;Manual.RefreshScrollMetrics;
   Check(Box is TScrollBox,'the component keeps TScrollBox type compatibility');
   Check(Box.AutoScroll,'automatic range calculation remains enabled');
   InitialRange:=Panels[High(Panels)].Top+Panels[High(Panels)].Height+16;
   Check(Box.VertScrollBar.Range=InitialRange,'automatic content range includes exactly 16px bottom padding');
   Check(not Manual.AutoScroll,'explicit Range keeps the original manual-range semantics');
   Check(Manual.VertScrollBar.Page=Manual.ClientHeight,'manual ranges use the real viewport rather than the default 80px page');
   Check(Manual.VertScrollBar.Range=Tail.Top+Tail.Height+16,'manual range also includes the final 16px padding');
   Limit:=Box.VertScrollBar.Range-Box.VertScrollBar.Page;Box.VertScrollBar.Position:=High(LongInt);Pump(10);
   Check(Box.VertScrollBar.Position=Limit,'direct Position assignment retains its native clamp');
   Check(Box.VertScrollBar.Range=InitialRange,'scrolling never compounds content range or padding');
   GetWindowRect(Panels[High(Panels)].Handle,ChildBounds);P:=Types.Point(0,0);Windows.ClientToScreen(Box.Handle,P);
   Gap:=Box.ClientHeight-(ChildBounds.Bottom-P.Y);
   Check(Gap=16,'the real final child window leaves 16px visible at the bottom');
   Check(Box.ScrollbarGeometry(B,Track,Thumb),'overflow has a native-area custom thumb');
   Check((Thumb.Bottom=Track.Bottom)and(Thumb.Top>=Track.Top),'thumb geometry reaches the same bottom as Position');
   CheckScrollbarSkin(Box,96);
   PrintBox(Box,'scroll-bottom-96.png');
   GetWindowRect(Box.Handle,WindowBounds);
   P:=Types.Point((B.Left+B.Right)div 2,(Thumb.Top+Thumb.Bottom)div 2);
   SendMessageW(Box.Handle,WM_NCLBUTTONDOWN,HTVSCROLL,PointParam(WindowBounds.Left+P.X,WindowBounds.Top+P.Y));
   Check(Box.Scrolling,'thumb hit testing accepts the full accessible track width');
   SendMessageW(Box.Handle,WM_MOUSEMOVE,MK_LBUTTON,PointParam(P.X,Track.Top+(Thumb.Bottom-Thumb.Top)div 2));
   SendMessageW(Box.Handle,WM_LBUTTONUP,0,0);
   Check((Box.VertScrollBar.Position=0)and not Box.Scrolling,'dragging the painted thumb to the top scrolls to exactly zero');
   Box.ScrollbarGeometry(B,Track,Thumb);
   SendMessageW(Box.Handle,WM_NCLBUTTONDBLCLK,HTVSCROLL,PointParam(WindowBounds.Left+(B.Left+B.Right)div 2,WindowBounds.Top+(Thumb.Top+Thumb.Bottom)div 2));
   Check(Box.Scrolling,'nonclient double click keeps the custom thumb hit map');SendMessageW(Box.Handle,WM_LBUTTONUP,0,0);
   Box.ScrollbarGeometry(B,Track,Thumb);
   SendMessageW(Box.Handle,WM_NCLBUTTONDOWN,HTVSCROLL,PointParam(WindowBounds.Left+(B.Left+B.Right)div 2,WindowBounds.Top+Track.Bottom-1));
   Pump(150);Check(Box.VertScrollBar.Position=Limit,'clicking below the thumb pages using the same track geometry');
   Box.VertScrollBar.Position:=0;Box.Wheel(-120);
   Check((Box.VertScrollBar.Position>0)and(Box.VertScrollBar.Position<54),'a wheel notch moves immediately before the short animation');
   Pump(150);Check(Box.VertScrollBar.Position=54,'default system lines produce 54 logical pixels per notch');
   Pump(150);Check(Box.VertScrollBar.Position=54,'the wheel has no long inertia tail');
   Box.Wheel(-120);Box.Wheel(-120);Pump(150);Check(Box.VertScrollBar.Position=162,'successive wheel notches accumulate without losing distance');
   Box.VertScrollBar.Position:=0;for I:=1 to 8 do Box.Wheel(-15);
   Check(Box.VertScrollBar.Position=54,'small touchpad deltas preserve their proportional distance');
   Pump(150);Check(Box.VertScrollBar.Position=54,'touchpad deltas do not acquire artificial inertia');
   Box.VertScrollBar.Position:=0;for I:=1 to 120 do Box.Wheel(-1);
   Check(Box.VertScrollBar.Position=54,'sub-line high-resolution deltas retain their fractional remainder');
   Box.VertScrollBar.Position:=0;Box.Lines:=1;Box.Wheel(-120);Pump(150);Check(Box.VertScrollBar.Position=18,'one system scroll line is respected');
   Box.Lines:=0;Box.Wheel(-120);Pump(150);Check(Box.VertScrollBar.Position=18,'the system disabled-wheel setting is respected');
   Box.VertScrollBar.Position:=0;Box.Lines:=High(Cardinal);Box.Wheel(-120);Pump(150);
   Check(Box.VertScrollBar.Position=Min(Limit,Box.ClientHeight-32),'the system scroll-one-page setting is respected');
   Box.Lines:=3;Box.VertScrollBar.Position:=0;Box.Wheel(-120);Box.VertScrollBar.Position:=10;Pump(150);
   Check(Box.VertScrollBar.Position=10,'external Position changes cancel a pending wheel animation');
   for I:=1 to 2 do begin
    PPI:=96+I*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);Pump(30);Box.RefreshScrollMetrics;Manual.RefreshScrollMetrics;
    Box.VertScrollBar.Position:=High(LongInt);Pump(10);GetWindowRect(Panels[High(Panels)].Handle,ChildBounds);P:=Types.Point(0,0);Windows.ClientToScreen(Box.Handle,P);
    Gap:=Box.ClientHeight-(ChildBounds.Bottom-P.Y);Check(Gap=MulDiv(16,PPI,96),'physical bottom padding scales at '+IntToStr(PPI)+' DPI');
    Box.VertScrollBar.Position:=0;Box.Wheel(-120);Pump(150);Target:=MulDiv(54,PPI,96);
    Check(Box.VertScrollBar.Position=Target,'wheel distance scales at '+IntToStr(PPI)+' DPI');
    Check(Box.ScrollbarGeometry(B,Track,Thumb)and(Thumb.Bottom-Thumb.Top>=MulDiv(24,PPI,96)),'thumb minimum hit size scales at '+IntToStr(PPI)+' DPI');
    CheckScrollbarSkin(Box,PPI);
    PrintBox(Box,'scroll-middle-'+IntToStr(PPI)+'.png');
   end;
   F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,96,1,1);Pump(20);Box.RefreshScrollMetrics;Box.VertScrollBar.Position:=0;
   PrintBox(Box,'scroll-top-96.png');PrintBox(Manual,'scroll-manual-96.png');
   Tail.Height:=10;Manual.VertScrollBar.Range:=Tail.Top+Tail.Height;Manual.RefreshScrollMetrics;
   Check(Manual.VertScrollBar.Range=Tail.Top+Tail.Height+16,'manual content shrink recomputes padding without retaining an old range');
   Pump(30);GetProcessTimes(GetCurrentProcess,Created,Exited,KernelBefore,UserBefore);
   Pump(500);GetProcessTimes(GetCurrentProcess,Created,Exited,KernelAfter,UserAfter);
   CPUTimeBefore:=(QWord(KernelBefore.dwHighDateTime)shl 32)+KernelBefore.dwLowDateTime+(QWord(UserBefore.dwHighDateTime)shl 32)+UserBefore.dwLowDateTime;
   CPUTimeAfter:=(QWord(KernelAfter.dwHighDateTime)shl 32)+KernelAfter.dwLowDateTime+(QWord(UserAfter.dwHighDateTime)shl 32)+UserAfter.dwLowDateTime;
   Check(CPUTimeAfter-CPUTimeBefore<1500000,'idle controls do not spin a paint/layout message loop');
   Check(not PeekMessageW(Pending,0,WM_APP+$3A7,WM_APP+$3A7,PM_NOREMOVE),'idle scroll metric messages drain completely');
   WriteLn('PASS ',N,' native scrollbox checks');
  finally F.Free;PNG.Free;Bitmap.Free;end;
 except on E:Exception do begin WriteLn(E.Message);Halt(1);end;end;
end.
