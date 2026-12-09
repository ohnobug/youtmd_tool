program SelectorPerformanceTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,ExtCtrls,
 ScreenSelector,WindowCaptureTarget,TestWindowIsolation;
type
 TSelector=class(TScreenSelector)
 public PointerAt:TPoint;Queries:Integer;Target:TCaptureWindowTarget;
  procedure Frame;
 protected function InspectorPointer:TPoint;override;
  function QueryWindowTarget(const P:TPoint):TCaptureWindowTarget;override;
 end;
 TDriver=class
  Selector:TSelector;Timer:TTimer;
  procedure SelectNow(Sender:TObject);
 end;
var S:TSelector;B,Output,Image:TBitmap;R,Dirty:TRect;Count,I:Integer;Driver:TDriver;A:TCaptureAction;Started:QWord;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Count);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
function TSelector.InspectorPointer:TPoint;begin Result:=PointerAt;end;
function TSelector.QueryWindowTarget(const P:TPoint):TCaptureWindowTarget;begin Inc(Queries);Result:=Target;end;
procedure TSelector.Frame;begin RefreshFrame;end;
procedure TDriver.SelectNow(Sender:TObject);
begin Timer.Enabled:=False;Selector.OnMouseDown(Selector,mbLeft,[],300,300);Selector.OnMouseMove(Selector,[ssLeft],700,600);Selector.OnMouseUp(Selector,mbLeft,[],700,600);end;
begin
 Application.Initialize;HideTestApplicationWindow;B:=TBitmap.Create;Output:=TBitmap.Create;Image:=nil;Driver:=TDriver.Create;S:=nil;
 try
  B.SetSize(3840,2160);B.Canvas.Brush.Color:=RGB(40,80,120);B.Canvas.FillRect(0,0,3840,2160);Output.SetSize(3840,2160);
  S:=TSelector.CreateSelector(smScreenshot,B);S.SetBounds(20000,20000,3840,2160);S.PointerAt:=Types.Point(400,400);S.Target.Window:=123;S.Target.Bounds:=Types.Rect(100,100,3000,1700);
  Windows.ShowWindow(S.Handle,SW_SHOWNOACTIVATE);S.Frame;SendMessage(S.Handle,WM_PRINTCLIENT,Output.Canvas.Handle,PRF_CLIENT);Windows.ValidateRect(S.Handle,nil);
  Started:=GetTickCount64;
  for I:=1 to 10000 do S.OnMouseMove(S,[],400+(I mod 200),400+(I mod 80));
  Check(S.Queries=1,'10000 mouse events do not repeat native window enumeration');
  S.PointerAt:=Types.Point(599,479);S.Frame;
  Check(S.Queries=2,'latest pointer is hit-tested once per presentation frame');
  Check(Windows.GetUpdateRect(S.Handle,Dirty,False),'moving pointer queues a partial paint');
  Check((Dirty.Right-Dirty.Left<2000)and(Dirty.Bottom-Dirty.Top<1200),'pointer motion does not invalidate the 4K desktop');
  WriteLn('10000 input events + one frame: ',GetTickCount64-Started,' ms');
  SendMessage(S.Handle,WM_PRINTCLIENT,Output.Canvas.Handle,PRF_CLIENT);Windows.ValidateRect(S.Handle,nil);
  for I:=1 to 100 do S.Frame;
  Check(S.Queries=2,'stationary timer frames do not repeat window enumeration');
  Check(not Windows.GetUpdateRect(S.Handle,Dirty,False),'stationary timer does not redraw');
  S.Target.Bounds:=Types.Rect(900,200,3200,1700);S.PointerAt:=Types.Point(1000,500);S.Frame;
  SendMessage(S.Handle,WM_PRINTCLIENT,Output.Canvas.Handle,PRF_CLIENT);
  Check(ColorToRGB(Output.Canvas.Pixels[400,600])<>ColorToRGB(B.Canvas.Pixels[400,600]),'previous window highlight is restored to shaded frozen pixels');
  Check(ColorToRGB(Output.Canvas.Pixels[1200,600])=ColorToRGB(B.Canvas.Pixels[1200,600]),'new window highlight shows original frozen pixels');
  S.Free;S:=nil;
  S:=TSelector.CreateSelector(smScreenshot,B);S.SetBounds(20000,20000,3840,2160);S.PointerAt:=Types.Point(700,600);Driver.Selector:=S;Driver.Timer:=TTimer.Create(nil);Driver.Timer.Interval:=30;Driver.Timer.OnTimer:=@Driver.SelectNow;
  A:=S.Execute(R,Image);Driver.Timer.Free;Driver.Timer:=nil;
  Check((A=caEdit)and(Image<>nil),'release returns an editable crop');
  Check(S.Visible and IsWindowVisible(S.Handle),'frozen selector remains visible after modal completion for editor handoff');
  Check((Image.Width=400)and(Image.Height=300),'handoff retains exact source dimensions');
  S.EditSelection(Image,nil,nil,False);
  Check(not IsWindowVisible(S.Handle),'selector hides after the editor has been constructed');
  for I:=Screen.FormCount-1 downto 0 do if Screen.Forms[I].ClassName='TPinForm'then Screen.Forms[I].Free;
  WriteLn('PASS ',Count,' static-source rendering, event coalescing and continuous editor handoff checks');
 except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 Image.Free;S.Free;Driver.Free;Output.Free;B.Free;
end.
