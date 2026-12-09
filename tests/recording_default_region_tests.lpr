program RecordingDefaultRegionTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,fpjson,
 DesktopTools,RegionPicker,ScreenSelector,V16Storage,TestWindowIsolation,DesktopServices;
type
 TToolsFixture=class;
 TSelectorFixture=class(TScreenSelector)
 public Host:TToolsFixture;function ShowModal:Integer;override;
 end;
 TToolsFixture=class(TDesktopTools)
 public Pickers,Selections:Integer;AcceptSelection:Boolean;SelectedMode:TSelectMode;
  LastInitial:TRect;
 protected
  function CreateRecordingPicker(const Bounds:TRect):TRegionPicker;override;
  function CreateRegionSelector(Mode:TSelectMode):TScreenSelector;override;
  function InteractiveSessionWindows:Boolean;override;
 end;
 TCallbacks=class
 public Starts,Pauses,Stops:Integer;
  procedure Started(Sender:TObject;const Bounds:TRect);
  procedure Action(Sender:TObject;Command:TRegionCommand);
 end;
var Flow:TToolsFixture;Owner:TForm;Callbacks:TCallbacks;Original,Small:TRegionPicker;
 Count,I,Before:Integer;Host:HWND;Base,OldProfile:string;R,Area,Saved,Expected:TRect;
 O:TJSONObject;Foreground:HWND;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Count);if not OK then raise Exception.Create('FAIL '+Text);WriteLn('PASS ',Text);end;
function InArea(const Bounds,Workarea:TRect):Boolean;
begin Result:=(Bounds.Left>=Workarea.Left)and(Bounds.Top>=Workarea.Top)and(Bounds.Right<=Workarea.Right)and(Bounds.Bottom<=Workarea.Bottom);end;
procedure SaveRegion(const State:string;const Bounds:TRect);
var StateObject:TJSONObject;
begin
 StateObject:=TJSONObject.Create;
 try StateObject.Add('left',Bounds.Left);StateObject.Add('top',Bounds.Top);StateObject.Add('width',Bounds.Right-Bounds.Left);StateObject.Add('height',Bounds.Bottom-Bounds.Top);SaveState(State,StateObject);
 finally StateObject.Free;end;
end;
procedure CheckHidden(Picker:TRegionPicker);
begin
 HideTestApplicationWindow;
 Check(not Picker.Visible and not IsWindowVisible(Picker.Handle)and not IsWindowVisible(Picker.Toolbar.Handle)and not IsWindowVisible(Picker.ResizeGrip.Handle),'recording preview keeps every native surface hidden');
 Check(not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'application proxy is hidden and absent from taskbar');
 Check(GetForegroundWindow=Foreground,'default and reselect flows do not change the user foreground window');
end;
function TToolsFixture.CreateRecordingPicker(const Bounds:TRect):TRegionPicker;
begin Inc(Pickers);LastInitial:=Bounds;Result:=TRegionPicker.CreatePicker(Bounds,'开始录屏',True);end;
function TToolsFixture.InteractiveSessionWindows:Boolean;begin Result:=False;end;
function TToolsFixture.CreateRegionSelector(Mode:TSelectMode):TScreenSelector;
var Source:TBitmap;Selector:TSelectorFixture;
begin
 Inc(Selections);SelectedMode:=Mode;Source:=TBitmap.Create;
 try
  Source.SetSize(600,400);Source.Canvas.Brush.Color:=clSkyBlue;Source.Canvas.FillRect(0,0,600,400);
  Area:=Screen.PrimaryMonitor.WorkareaRect;
  Selector:=TSelectorFixture.CreateSelector(Mode,Source,Area.Left,Area.Top);Selector.Host:=Self;Result:=Selector;
 finally Source.Free;end;
end;
function TSelectorFixture.ShowModal:Integer;
begin
 Check(not Visible,'manual selection uses a hidden synthetic source, never the user desktop');
 Host.RecordVideo(nil); // Reentrant F2 must be ignored during an explicit reselect.
 if not Host.AcceptSelection then Exit(mrCancel);
 OnMouseDown(Self,mbLeft,[],40,50);OnMouseMove(Self,[ssLeft],440,280);OnMouseUp(Self,mbLeft,[],440,280);
 Check(not MouseCapture,'hidden synthetic selection never captures the system mouse');Result:=ModalResult;
end;
procedure TCallbacks.Started(Sender:TObject;const Bounds:TRect);begin Inc(Starts);end;
procedure TCallbacks.Action(Sender:TObject;Command:TRegionCommand);
begin if Command=rcPause then Inc(Pauses);if Command=rcStop then Inc(Stops);end;
begin
 try
  Application.Initialize;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  Base:=ExpandFileName('lib\agent-recorder-default\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  Host:=HWND(InitializeTestDesktopServices);HideTestApplicationWindow;Foreground:=GetForegroundWindow;
  Flow:=nil;Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Callbacks:=TCallbacks.Create;
  try
   SaveRegion('recording-frame',Types.Rect(0,0,0,0));SaveRegion('live-frame',Types.Rect(0,0,900,500));
   Flow:=TToolsFixture.Create(Owner,nil);Flow.RecordVideo(nil);
   Check((Flow.RecordPicker<>nil)and(Flow.Pickers=1)and(Flow.Selections=0),'first recording entry directly creates one adjustable frame without a full-screen selector');
   R:=Flow.RecordPicker.Region;Area:=Screen.MonitorFromRect(R).WorkareaRect;
   Check((R.Right-R.Left=640)and(R.Bottom-R.Top=360),'fresh recording uses a 640 by 360 capture region');
   Check(InArea(R,Area),'fresh default region lies completely inside its monitor work area');
   Check(not Flow.RecordPicker.Active,'preparing the default frame does not start a recorder');
   Check(Assigned(Flow.RecordPicker.OnStart)and Assigned(Flow.RecordPicker.OnAction)and Assigned(Flow.RecordPicker.OnCancel)and Assigned(Flow.RecordPicker.OnRegionMoved),'default frame wires start, pause, stop, cancel and origin callbacks');CheckHidden(Flow.RecordPicker);
   Flow.RecordVideo(nil);Check((Flow.Pickers=1)and(Flow.Selections=0),'hidden prepared frame reopens without creating another frame or selector');CheckHidden(Flow.RecordPicker);
   Flow.AcceptSelection:=True;Original:=Flow.RecordPicker;Flow.RecordPicker.OnAction(Flow.RecordPicker,rcReselect);
   Area:=Screen.PrimaryMonitor.WorkareaRect;Expected:=Types.Rect(Area.Left+40,Area.Top+50,Area.Left+440,Area.Top+280);
   Check((Flow.Selections=1)and(Flow.SelectedMode=smRecording),'explicit reselect still invokes the actual recording region selector');
   Check((Flow.RecordPicker=Original)and EqualRect(Flow.RecordPicker.Region,Expected),'manual selection updates the existing recording frame to the exact selected rectangle');
   Check((Flow.Pickers=1)and not Flow.RecordPicker.Active,'reentrant F2 during reselect cannot create a frame or start recording');CheckHidden(Flow.RecordPicker);
   Flow.AcceptSelection:=False;Saved:=Flow.RecordPicker.Region;Flow.RecordPicker.OnAction(Flow.RecordPicker,rcReselect);
   Check((Flow.Selections=2)and(Flow.RecordPicker=Original)and EqualRect(Flow.RecordPicker.Region,Saved),'cancelling manual reselect preserves the existing frame and rectangle');CheckHidden(Flow.RecordPicker);
   Before:=Flow.Selections;Flow.RecordPicker.UpdateSession('录制中','暂停',True,True);Flow.RecordPicker.OnAction(Flow.RecordPicker,rcReselect);
   Check((Flow.Selections=Before)and EqualRect(Flow.RecordPicker.Region,Saved),'active recording rejects reselect and retains fixed capture dimensions');Flow.RecordPicker.ShowPicker;
   Area:=Screen.PrimaryMonitor.WorkareaRect;Saved:=FitFrameToArea(Types.Rect(Area.Left+90,Area.Top+75,Area.Left+890,Area.Top+525),Area,640,360);Flow.RecordPicker.SetRegion(Saved);
   Flow.Free;Flow:=nil;O:=LoadState('recording-frame');
   try Check((O.Get('left',0)=Saved.Left)and(O.Get('top',0)=Saved.Top)and(O.Get('width',0)=Saved.Right-Saved.Left)and(O.Get('height',0)=Saved.Bottom-Saved.Top),'normal close persists all four recording geometry fields in unified config');finally O.Free;end;
   Check(EqualRect(InitialRecordingFrameRegion,Saved),'recording frame restores the exact saved position and dimensions after close');
   Check(not EqualRect(InitialLiveFrameRegion,Saved),'recording preferences remain separate from live preferences');
   InitializeServices(Host);Flow:=TToolsFixture.Create(Owner,nil);Flow.RecordVideo(nil);
   Check(EqualRect(Flow.LastInitial,Saved)and EqualRect(Flow.RecordPicker.Region,Saved)and(Flow.Selections=0),'new tools instance reuses the saved recording frame instead of forcing a selection');CheckHidden(Flow.RecordPicker);
   Flow.RecordPicker.OnCancel(Flow.RecordPicker);Application.ProcessMessages;HideTestApplicationWindow;
   Check(Flow.RecordPicker=nil,'cancelling the prepared frame releases its controller reference');
   Flow.RecordVideo(nil);Check(EqualRect(Flow.RecordPicker.Region,Saved)and(Flow.Selections=0),'opening after cancel still restores remembered capture geometry');CheckHidden(Flow.RecordPicker);
   Flow.RecordPicker.OnStart:=@Callbacks.Started;Flow.RecordPicker.OnAction:=@Callbacks.Action;Flow.RecordPicker.Start;
   Check(Callbacks.Starts=1,'prepared frame retains the explicit start callback without real recording');Flow.RecordPicker.UpdateSession('已暂停','继续',True,True);Flow.RecordPicker.Start;
   Flow.RecordPicker.OnAction(Flow.RecordPicker,rcStop);Check((Callbacks.Pauses=1)and(Callbacks.Stops=1),'pause/resume and stop commands retain their existing callback routing');
   Flow.Free;Flow:=nil;
   for I:=0 to Screen.MonitorCount-1 do begin
    Area:=Screen.Monitors[I].WorkareaRect;Saved:=FitFrameToArea(Types.Rect(Area.Left+30,Area.Top+25,Area.Left+670,Area.Top+385),Area,640,360);SaveRegion('recording-frame',Saved);
    Check(EqualRect(InitialRecordingFrameRegion,Saved),'saved recording ROI is restored on monitor '+IntToStr(I));
   end;
   SaveRegion('recording-frame',Types.Rect(999999,999999,1000799,1000449));R:=InitialRecordingFrameRegion;Area:=Screen.MonitorFromRect(R).WorkareaRect;
   Check(InArea(R,Area),'a removed or moved monitor cannot leave the restored recording frame offscreen');
   Area:=Screen.PrimaryMonitor.WorkareaRect;Saved:=Types.Rect(Area.Left+40,Area.Top+40,Area.Left+240,Area.Top+140);
   Small:=TRegionPicker.CreatePicker(Saved,'开始录屏',True);
   try Check(EqualRect(Small.Region,Saved),'a selected 200x100 window is not enlarged to fit toolbar dimensions');finally Small.Free;end;
   Check(EqualRect(FitFrameToArea(Saved,Area,640,360),Saved),'small HWND dimensions survive saved-region restoration exactly');
   R:=FitFrameToArea(Types.Rect(0,0,0,0),Types.Rect(-1920,-1080,0,0),640,360);Check(EqualRect(R,Types.Rect(-1280,-720,-640,-360)),'default geometry centers correctly on a synthetic negative-coordinate monitor');
   R:=FitFrameToArea(Types.Rect(-3000,200,-2200,650),Types.Rect(-1920,0,0,1040),640,360);Check(EqualRect(R,Types.Rect(-1920,200,-1120,650)),'saved size is retained while position clamps to a negative-coordinate monitor');
   R:=FitFrameToArea(Types.Rect(-10000,-10000,20000,20000),Types.Rect(100,50,900,650),640,360);Check(EqualRect(R,Types.Rect(100,50,900,650)),'oversized remembered region shrinks to the available work area');
   R:=FitFrameToArea(Types.Rect(0,0,0,0),Types.Rect(40,20,280,140),640,360);Check(EqualRect(R,Types.Rect(40,20,280,140)),'small monitor work area still receives a fully visible default region');
   Check(GetForegroundWindow=Foreground,'all synthetic geometry and lifecycle checks preserve foreground focus');
   WriteLn('PASS ',Count,' recording default-region checks (hidden frames, synthetic reselect, no desktop capture or recording)');
  finally Flow.Free;Callbacks.Free;Owner.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));end;
 except on E:Exception do begin WriteLn(E.ClassName+': '+E.Message);Halt(1);end;end;
end.
