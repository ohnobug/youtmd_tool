program LiveToolbarTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Math,Windows,Graphics,Controls,Menus,LMessages,fpjson,
 CaptureIcons,RegionPicker,V16Storage,TestWindowIsolation;
type
 TFrame=class(TRegionPicker)
 public PositionAt:TPoint;ButtonsHeld:Boolean;Tick:QWord;Captured:Boolean;
  procedure CheckAutoHide;
 protected function PointerPosition:TPoint;override;function PointerButtonsDown:Boolean;override;
  function InteractionTick:QWord;override;procedure CapturePointer(Value:Boolean);override;
 end;
 TButtonAccess=class(TCaptureIconButton)
 public procedure Press;procedure MoveHeld;procedure Release;
 end;
 TDriver=class
 public Starts,Stops,Pauses,Copies,Cancels,Other:Integer;
  procedure Started(Sender:TObject;const Region:TRect);procedure Action(Sender:TObject;Command:TRegionCommand);
  procedure Cancelled(Sender:TObject);procedure Clicked(Sender:TObject);
 end;
var Live,Recording:TFrame;Driver:TDriver;StartButton,CopyButton,CloseButton,HideButton:TCaptureIconButton;
 OldBase,Base:string;Count,I,J,K,DPI,Edge,Before:Integer;Area,R,Overlap:TRect;O:TJSONObject;
 Foreground:HWND;Surface:TBitmap;PNG:TPortableNetworkGraphic;SavedDC:Integer;Control:TControl;
function TFrame.PointerPosition:TPoint;begin Result:=PositionAt;end;
function TFrame.PointerButtonsDown:Boolean;begin Result:=ButtonsHeld;end;
function TFrame.InteractionTick:QWord;begin Result:=Tick;end;
procedure TFrame.CapturePointer(Value:Boolean);begin Captured:=Value;end;
procedure TFrame.CheckAutoHide;begin CheckLiveAutoHide;end;
procedure TButtonAccess.Press;begin MouseDown(mbLeft,[],5,5);end;
procedure TButtonAccess.MoveHeld;begin MouseMove([ssLeft],5,5);end;
procedure TButtonAccess.Release;begin MouseUp(mbLeft,[],5,5);end;
procedure TDriver.Started(Sender:TObject;const Region:TRect);begin Inc(Starts);TRegionPicker(Sender).UpdateSession('1 人观看','',True,True);end;
procedure TDriver.Action(Sender:TObject;Command:TRegionCommand);
begin case Command of rcStop:Inc(Stops);rcPause:Inc(Pauses);rcCopyURL:Inc(Copies);else Inc(Other);end;end;
procedure TDriver.Cancelled(Sender:TObject);begin Inc(Cancels);end;
procedure TDriver.Clicked(Sender:TObject);begin Inc(Other);end;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Count);if not OK then raise Exception.Create('FAIL '+Text);WriteLn('PASS ',Text);end;
function Button(P:TRegionPicker;Kind,Tag:Integer):TCaptureIconButton;
var N:Integer;B:TCaptureIconButton;
begin Result:=nil;for N:=0 to P.Toolbar.ControlCount-1 do if P.Toolbar.Controls[N]is TCaptureIconButton then begin B:=TCaptureIconButton(P.Toolbar.Controls[N]);if(B.Kind=Kind)and(B.Tag=Tag)then Exit(B);end;end;
procedure CheckHidden;
begin
 HideTestApplicationWindow;
 Check(not IsWindowVisible(Live.Handle)and not IsWindowVisible(Live.Toolbar.Handle)and not IsWindowVisible(Live.ResizeGrip.Handle),'live test surfaces remain hidden');
 Check(not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'application proxy remains isolated');
 Check(GetForegroundWindow=Foreground,'toolbar tests never take foreground focus');
end;
procedure CheckLayout;
var A,B:TControl;X,Y:Integer;
begin
 Check((Abs((StartButton.Left+CloseButton.Left+CloseButton.Width)div 2-Live.Toolbar.Width div 2)<=2),'start/stop and close controls are grouped in the exact center');
 Check((CopyButton.Left>CloseButton.Left+CloseButton.Width)or(CopyButton.Top>CloseButton.Top),'copy URL remains to the right of the central destructive controls');
 Check(CopyButton.Left+CopyButton.Width<=Live.Toolbar.ClientWidth,'copy URL remains inside the right edge');
 Check(not Button(Live,21,0).Visible,'live toolbar never invents a pause action');
 for X:=0 to Live.Toolbar.ControlCount-1 do begin A:=Live.Toolbar.Controls[X];if not A.Visible then Continue;
  Check((A.Left>=0)and(A.Top>=0)and(A.Left+A.Width<=Live.Toolbar.ClientWidth)and(A.Top+A.Height<=Live.Toolbar.ClientHeight),'visible toolbar control fits native client bounds');
  for Y:=X+1 to Live.Toolbar.ControlCount-1 do begin B:=Live.Toolbar.Controls[Y];if not B.Visible then Continue;
   Check(not IntersectRect(Overlap,A.BoundsRect,B.BoundsRect),'toolbar controls never overlap');
  end;
 end;
end;
procedure SuppressedButtonGesture(P:TFrame;OnGrip:Boolean);
var N,Clicks:Integer;B:TCaptureIconButton;Handler:TNotifyEvent;
begin
 P.PositionAt:=Types.Point(0,0);
 if OnGrip then P.ResizeGrip.OnMouseDown(P.ResizeGrip,mbLeft,[],1,1)
 else P.Toolbar.OnMouseDown(P.Toolbar,mbLeft,[],10,10);
 P.PositionAt:=Types.Point(80,40);P.OnMouseMove(P,[ssLeft],0,0);P.OnMouseUp(P,mbLeft,[],0,0);
 Check(not P.Captured,'finishing a frame move or resize releases only synthetic pointer capture');
 Clicks:=Driver.Other;
 for N:=0 to P.Toolbar.ControlCount-1 do if P.Toolbar.Controls[N]is TCaptureIconButton then begin
  B:=TCaptureIconButton(P.Toolbar.Controls[N]);if not B.Visible then Continue;
  Handler:=B.OnClick;B.OnClick:=@Driver.Clicked;
  try B.Click;finally B.OnClick:=Handler;end;
 end;
 Check(Driver.Other=Clicks,'releasing a frame move or resize cannot click any live toolbar action');
 P.Tick:=P.Tick+300;
end;
begin
 try
  Application.Initialize;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\agent-live-toolbar\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;Foreground:=GetForegroundWindow;Driver:=TDriver.Create;Live:=nil;Recording:=nil;Surface:=nil;PNG:=nil;
  try
   Live:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始推流',True);Live.Tick:=1000;Live.ShowPicker;
   Live.OnStart:=@Driver.Started;Live.OnAction:=@Driver.Action;Live.OnCancel:=@Driver.Cancelled;
   StartButton:=Button(Live,11,0);CopyButton:=Button(Live,-1,20);CloseButton:=Button(Live,24,0);HideButton:=TCaptureIconButton(Live.Toolbar.FindComponent('LiveAutoHideToolbar'));
   Check((StartButton<>nil)and(CopyButton<>nil)and(CloseButton<>nil)and(HideButton<>nil),'live toolbar has genuine start, close, copy and auto-hide controls');
   Check(not Live.LiveAutoHide and not HideButton.Down,'auto-hide is disabled by default');CheckLayout;CheckHidden;
   SuppressedButtonGesture(Live,False);SuppressedButtonGesture(Live,True);
   HideButton.Click;Check(Live.LiveAutoHide and HideButton.Down,'auto-hide icon toggles actual persistent preference');
   Live.PositionAt:=Types.Point(-100000,-100000);Inc(Live.Tick,1500);Live.CheckAutoHide;
   Check(not Live.LiveToolbarCollapsed,'prepared frame never auto-hides before a real start action');
   Live.UpdateSession('正在启动','',False,True);Inc(Live.Tick,1500);Live.CheckAutoHide;
   Check(not Live.LiveToolbarCollapsed,'starting publisher does not hide controls before it reports running');Live.ShowPicker;
   StartButton.Click;Check((Driver.Starts=1)and Live.Active,'central start invokes its actual session callback');Live.SetLiveURL('http://127.0.0.1:8765/test-only');
   Inc(Live.Tick,701);Live.CheckAutoHide;Check(Live.LiveToolbarCollapsed,'running live toolbar collapses after the pointer leaves');
   Live.UpdateSession('2 人观看','',True,True);Check(Live.LiveToolbarCollapsed,'publisher polling never expands an automatically hidden toolbar');
   Live.PositionAt:=Types.Point(Live.Region.Left+50,Live.Region.Top+1);Live.ButtonsHeld:=True;Inc(Live.Tick,1000);Live.CheckAutoHide;
   Check(Live.LiveToolbarCollapsed,'held mouse freezes the hidden state even over the wake edge');
   Live.ButtonsHeld:=False;Inc(Live.Tick,1);Live.CheckAutoHide;Check(not Live.LiveToolbarCollapsed,'hovering the thin top frame edge reveals the toolbar');
   Live.PositionAt:=Types.Point(-100000,-100000);Live.ButtonsHeld:=True;Inc(Live.Tick,5000);Live.CheckAutoHide;
   Check(not Live.LiveToolbarCollapsed,'held mouse freezes the visible state while away from the toolbar');
   Live.ButtonsHeld:=False;Inc(Live.Tick,600);Live.CheckAutoHide;Check(not Live.LiveToolbarCollapsed,'release retains a grace interval instead of instantly hiding');
   Inc(Live.Tick,101);Live.CheckAutoHide;Check(Live.LiveToolbarCollapsed,'idle pointer can collapse the header after release grace');
   Live.PositionAt:=Types.Point(Live.Region.Left+50,Live.Region.Top+1);Inc(Live.Tick,1);Live.CheckAutoHide;
   TButtonAccess(CopyButton).Press;Live.PositionAt:=Types.Point(5000,5000);TButtonAccess(CopyButton).MoveHeld;Inc(Live.Tick,2000);Live.CheckAutoHide;
   Check(not Live.LiveToolbarCollapsed,'pressing and dragging a toolbar button freezes auto-hide');
   Before:=Driver.Copies;TButtonAccess(CopyButton).Release;CopyButton.Click;CloseButton.Click;StartButton.Click;
   Check((Driver.Copies=Before)and(Driver.Stops=0)and(Driver.Cancels=0),'dragged button release cannot copy, stop or close the running session');
   Live.PositionAt:=Types.Point(20,20);TButtonAccess(CopyButton).Press;TButtonAccess(CopyButton).Release;CopyButton.Click;
   Check(Driver.Copies=Before+1,'a fresh intentional click remains usable after a drag gesture');
   Live.InputSuspended:=True;Inc(Live.Tick,2000);Live.CheckAutoHide;Check(not Live.LiveToolbarCollapsed,'capture input suspension freezes toolbar visibility');Live.InputSuspended:=False;
   Live.LiveAutoHide:=False;Check(not Live.LiveToolbarCollapsed and not HideButton.Down,'disabling auto-hide restores and pins the toolbar');
   CloseButton.Click;Check((Driver.Stops=1)and(Driver.Pauses=0),'active close retains the actual stop action without a fake pause');
   Live.LiveAutoHide:=True;Live.HidePicker;Inc(Live.Tick,3000);Live.CheckAutoHide;Check(not Live.LiveToolbarCollapsed,'hidden picker cannot be resurrected by auto-hide polling');
   Live.ShowPicker;
   for I:=0 to Screen.MonitorCount-1 do begin Area:=Screen.Monitors[I].WorkareaRect;
    for J:=0 to 2 do begin DPI:=96+J*48;
     for Edge:=0 to 3 do begin
      K:=Area.Left;if(Edge and 1)<>0 then K:=Area.Right-640;
      Before:=Area.Top;if(Edge and 2)<>0 then Before:=Area.Bottom-360;
      Live.SetRegion(Types.Rect(K,Before,K+640,Before+360));Live.Perform($02E0,DPI or(DPI shl 16),0);
      Check(InRange(Live.Toolbar.Left,Area.Left,Area.Right-Live.Toolbar.Width)and InRange(Live.Toolbar.Top,Area.Top,Area.Bottom-Live.Toolbar.Height),'live toolbar remains in monitor work area at every edge and DPI');CheckLayout;
     end;
    end;
   end;
   Surface:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;Surface.SetSize(Live.Toolbar.Width,Live.Toolbar.Height);Surface.Canvas.Brush.Color:=Live.Toolbar.Color;Surface.Canvas.FillRect(0,0,Surface.Width,Surface.Height);
   for I:=0 to Live.Toolbar.ControlCount-1 do begin Control:=Live.Toolbar.Controls[I];if not Control.Visible then Continue;SavedDC:=SaveDC(Surface.Canvas.Handle);try SetViewportOrgEx(Surface.Canvas.Handle,Control.Left,Control.Top,nil);IntersectClipRect(Surface.Canvas.Handle,0,0,Control.Width,Control.Height);Control.Perform(LM_PAINT,Surface.Canvas.Handle,0);finally RestoreDC(Surface.Canvas.Handle,SavedDC);end;end;
   PNG.Assign(Surface);PNG.SaveToFile('lib\agent-live-toolbar\toolbar.png');CheckHidden;
   Live.Free;Live:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始推流',True);
   Check(Live.LiveAutoHide,'auto-hide preference restores on a new live frame');O:=LoadState('live-frame');try Check(O.Get('autoHideToolbar',False),'auto-hide uses the existing live-frame JSON namespace');finally O.Free;end;
   Recording:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始录屏',True);Recording.LiveAutoHide:=True;
   Check(not Recording.LiveAutoHide and(Recording.Toolbar.FindComponent('LiveAutoHideToolbar')=nil),'recording toolbar never gains live-only auto-hide state or control');
   Check((Recording.Toolbar.Height=30)and Button(Recording,21,0).Visible,'recording height and real pause control remain unchanged');
   CheckHidden;WriteLn('PASS ',Count,' hidden live toolbar checks; no stream, clipboard, screen capture or system input');
  finally PNG.Free;Surface.Free;Recording.Free;Live.Free;Driver.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldBase)));end;
 except on E:Exception do begin WriteLn(E.ClassName,': ',E.Message);Halt(1);end;end;
end.
