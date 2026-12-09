program SelectorNativeDragTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,SysUtils,Classes,Types,Windows,Graphics,ScreenSelector,WindowCaptureTarget,TestWindowIsolation;
type
 TSelector=class(TScreenSelector)
 public PointerAt:TPoint;WindowTarget:TCaptureWindowTarget;DragCase:Integer;
  function ShowModal:Integer;override;
 protected function InspectorPointer:TPoint;override;
  function QueryWindowTarget(const P:TPoint):TCaptureWindowTarget;override;
 end;
var Source,Surface,Image:TBitmap;S:TSelector;R,Expected:TRect;Checks,I:Integer;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
function TSelector.InspectorPointer:TPoint;begin Result:=PointerAt;end;
function TSelector.QueryWindowTarget(const P:TPoint):TCaptureWindowTarget;begin Result:=WindowTarget;end;
function MousePoint(X,Y:Integer):LPARAM;
begin Result:=LPARAM((DWORD(Y)shl 16)or DWORD(X));end;
procedure PaintSelector(Selector:TSelector);
begin SendMessageW(Selector.Handle,WM_PRINTCLIENT,WPARAM(Surface.Canvas.Handle),PRF_CLIENT);end;
function TSelector.ShowModal:Integer;
var Anchor,Finish:TPoint;
begin
 // Use real native window messages and a synthetic frozen desktop. Keep the
 // LCL form hidden so its input handler never captures the user's mouse.
 Windows.SetWindowPos(Handle,0,20000,20000,800,600,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER);
 if DragCase=1 then begin Anchor:=Types.Point(650,500);Finish:=Types.Point(150,130);end
 else begin Anchor:=Types.Point(100,100);Finish:=Types.Point(500,400);end;
 PointerAt:=Types.Point(20000+Anchor.X,20000+Anchor.Y);RefreshFrame;PaintSelector(Self);
 SendMessageW(Handle,WM_LBUTTONDOWN,MK_LBUTTON,MousePoint(Anchor.X,Anchor.Y));
 if DragCase<>2 then begin
  SendMessageW(Handle,WM_MOUSEMOVE,MK_LBUTTON,MousePoint(Finish.X,Finish.Y));PaintSelector(Self);
  Check(ColorToRGB(Surface.Canvas.Pixels[300,250])=ColorToRGB(Source.Canvas.Pixels[300,250]),'native drag messages produce a freely selected bright area');
  // Inspector sampling can lag behind a delivered mouse message. It must
  // never replace the geometry of the active drag with an unrelated sample.
  RefreshFrame;PaintSelector(Self);
  Check(ColorToRGB(Surface.Canvas.Pixels[300,250])=ColorToRGB(Source.Canvas.Pixels[300,250]),'inspector polling preserves native drag geometry instead of collapsing it');
  PointerAt:=Types.Point(20000,20000);RefreshFrame;PaintSelector(Self);
  Check(ColorToRGB(Surface.Canvas.Pixels[300,250])=ColorToRGB(Source.Canvas.Pixels[300,250]),'out-of-order inspector coordinates cannot erase an active free selection');
  SendMessageW(Handle,WM_LBUTTONUP,0,MousePoint(Finish.X,Finish.Y));
 end else SendMessageW(Handle,WM_LBUTTONUP,0,MousePoint(Anchor.X,Anchor.Y));
 Result:=ModalResult;
end;
begin
 Application.Initialize;HideTestApplicationWindow;Source:=TBitmap.Create;Surface:=TBitmap.Create;S:=nil;Image:=nil;
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(ExpandFileName('lib\tests\native-selector-'+IntToStr(GetCurrentProcessId)))));
 try
  try
   Source.SetSize(800,600);Source.Canvas.Brush.Color:=RGB(40,80,120);Source.Canvas.FillRect(0,0,800,600);Surface.SetSize(800,600);
   for I:=0 to 2 do begin
    S:=TSelector.CreateSelector(smScreenshot,Source,20000,20000);S.DragCase:=I;S.WindowTarget.Window:=123;S.WindowTarget.Bounds:=Types.Rect(20020,20020,20760,20560);
    Check(S.Execute(R,Image)=caEdit,'native release opens screenshot editing');
    if I=0 then Expected:=Types.Rect(20100,20100,20500,20400)else if I=1 then Expected:=Types.Rect(20150,20130,20650,20500)else Expected:=S.WindowTarget.Bounds;
    Check(EqualRect(R,Expected),'native free drag and handle-based click retain their own exact bounds');
    Check((Image.Width=R.Right-R.Left)and(Image.Height=R.Bottom-R.Top),'native crop uses the final selected dimensions');
    FreeAndNil(Image);FreeAndNil(S);
   end;
   WriteLn('PASS ',Checks,' native free selection, reverse drag, inspector isolation and handle-based click checks; no desktop capture or mouse injection');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally Image.Free;S.Free;Surface.Free;Source.Free;end;
end.
