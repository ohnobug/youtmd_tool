program RecordingToolbarCaptureTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Math,Windows,Graphics,Controls,Menus,LMessages,
 RegionPicker,TestWindowIsolation;
type TFrame=class(TRegionPicker)
 public PositionAt:TPoint;Held:Boolean;Tick:QWord;
  procedure CheckReveal;procedure CheckLive;
 protected function PointerPosition:TPoint;override;function PointerButtonsDown:Boolean;override;
  function InteractionTick:QWord;override;
 end;
function NativeGetAffinity(Wnd:HWND;out Value:DWORD):BOOL;stdcall;external 'user32.dll' name 'GetWindowDisplayAffinity';
var Preview,RecordFrame,Live:TFrame;Host,Foreground:HWND;ActivationHook:HHOOK;
 Count,Activations,I,J,K,DPI,Edge,X,Y:Integer;Base,OldBase:string;Area,R,Before,Native,Overlap:TRect;Affinity:DWORD;
 Surface,Header:TBitmap;PNG:TPortableNetworkGraphic;C:TControl;SavedDC:Integer;ForegroundPID:DWORD;
procedure Check(OK:Boolean;const Text:string);begin Inc(Count);if not OK then raise Exception.Create('FAIL '+Text);WriteLn('PASS ',Text);end;
function BlockActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if Code=HCBT_ACTIVATE then begin Inc(Activations);Exit(1);end;Result:=CallNextHookEx(ActivationHook,Code,WP,LP);end;
function TFrame.PointerPosition:TPoint;begin Result:=PositionAt;end;
function TFrame.PointerButtonsDown:Boolean;begin Result:=Held;end;
function TFrame.InteractionTick:QWord;begin Result:=Tick;end;
procedure TFrame.CheckReveal;begin CheckRecordToolbarReveal;end;
procedure TFrame.CheckLive;begin CheckLiveAutoHide;end;
function Item(Root:TMenuItem;Tag:Integer):TMenuItem;
var N:Integer;Found:TMenuItem;
begin Result:=nil;for N:=0 to Root.Count-1 do begin if Root[N].Tag=Tag then Exit(Root[N]);Found:=Item(Root[N],Tag);if Found<>nil then Exit(Found);end;end;
procedure Command(P:TFrame;Tag:Integer);
var M:TMenuItem;
begin M:=Item(P.PopupMenu.Items,Tag);Check(M<>nil,'real recording menu command exists');M.Click;end;
procedure ParentOffscreen(P:TFrame);
var N:Integer;
 procedure PlaceChild(F:TForm);
 begin
  // PopupParent is kept for production keyboard routing, but this fixture
  // explicitly reparents its own HWND so no native popup can reach a monitor.
  SetParent(F.Handle,Host);
  SetWindowLongPtrW(F.Handle,GWL_STYLE,(GetWindowLongPtrW(F.Handle,GWL_STYLE)and not WS_POPUP)or WS_CHILD);
  SetWindowPos(F.Handle,0,F.Left,F.Top,F.Width,F.Height,SWP_NOZORDER or SWP_NOACTIVATE or SWP_FRAMECHANGED);
 end;
begin
 P.ParentWindow:=Host;P.Toolbar.ParentWindow:=Host;P.ResizeGrip.ParentWindow:=Host;
 PlaceChild(P);PlaceChild(P.Toolbar);PlaceChild(P.ResizeGrip);
 Check((GetParent(P.Handle)=Host)and(GetParent(P.Toolbar.Handle)=Host)and(GetParent(P.ResizeGrip.Handle)=Host),'native fixture surfaces are parented to the isolated offscreen host before showing');
 GetWindowRect(P.Toolbar.Handle,Native);
 for N:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Overlap,Native,Screen.Monitors[N].BoundsRect),'native toolbar cannot intersect user monitor '+IntToStr(N));
end;
begin
 try
  Application.Initialize;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\agent-live-toolbar\capture-profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  Host:=HWND(InitializeTestDesktopServices);HideTestApplicationWindow;Foreground:=GetForegroundWindow;
  ActivationHook:=SetWindowsHookExW(WH_CBT,@BlockActivation,0,GetCurrentThreadID);if ActivationHook=0 then RaiseLastOSError;
  Preview:=nil;RecordFrame:=nil;Live:=nil;Surface:=nil;Header:=nil;PNG:=nil;
  try
   Preview:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始录屏',True);
   Check(NativeGetAffinity(Preview.Toolbar.Handle,Affinity)and(Affinity=$11),'recording toolbar is excluded from captured video while remaining usable');
   Check(NativeGetAffinity(Preview.Handle,Affinity)and(Affinity=$11),'recording frame remains excluded from capture');
   Check(NativeGetAffinity(Preview.ResizeGrip.Handle,Affinity)and(Affinity=$11),'recording resize grip remains excluded from capture');
   for I:=0 to Screen.MonitorCount-1 do begin Area:=Screen.Monitors[I].WorkareaRect;
    for J:=0 to 2 do begin DPI:=96+J*48;
     for Edge:=0 to 3 do begin
      X:=Area.Left;Y:=Area.Top;if(Edge and 1)<>0 then X:=Area.Right-316;if(Edge and 2)<>0 then Y:=Area.Bottom-200;
      R:=Types.Rect(X,Y,X+316,Y+200);Preview.SetRegion(R);Preview.Perform($02E0,DPI or(DPI shl 16),0);Before:=Preview.Region;
      Check((Preview.Toolbar.Left>=Before.Left)and(Preview.Toolbar.Top>=Before.Top)and(Preview.Toolbar.Left+Preview.Toolbar.Width<=Before.Right)and(Preview.Toolbar.Top+Preview.Toolbar.Height<=Before.Bottom),'narrow recording toolbar stays wholly inside the unchanged ROI at every edge and DPI');
      Check(EqualRect(Before,R),'inclusion never changes the selected encoder dimensions');
      Check(NativeGetAffinity(Preview.Toolbar.Handle,Affinity)and(Affinity=$11),'DPI and geometry updates preserve recording toolbar capture exclusion');
      for K:=0 to Preview.Toolbar.ControlCount-1 do begin C:=Preview.Toolbar.Controls[K];if not C.Visible then Continue;
       Check((C.Left>=0)and(C.Left+C.Width<=Preview.Toolbar.Width),'compact recording control fits the narrow captured toolbar');
      end;
     end;
    end;
   end;
   RecordFrame:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始录屏',False);ParentOffscreen(RecordFrame);RecordFrame.ShowPicker;HideTestApplicationWindow;
   Check(IsWindowVisible(RecordFrame.Handle)and IsWindowVisible(RecordFrame.Toolbar.Handle),'recording fixture has genuinely visible native windows only inside the offscreen host');
   Before:=RecordFrame.Region;Command(RecordFrame,34);
   Check(not IsWindowVisible(RecordFrame.Toolbar.Handle)and IsWindowVisible(RecordFrame.Handle),'hide menu really removes the bar while leaving the thin frame visible');
   Check(EqualRect(Before,RecordFrame.Region),'hiding the toolbar never changes the recording ROI');
   RecordFrame.PositionAt:=Types.Point(Before.Left+50,Before.Top+1);RecordFrame.Held:=True;RecordFrame.CheckReveal;
   Check(not IsWindowVisible(RecordFrame.Toolbar.Handle),'holding a mouse button prevents hidden recording bar from appearing under the release');
   RecordFrame.Held:=False;I:=Activations;RecordFrame.CheckReveal;
   Check(IsWindowVisible(RecordFrame.Toolbar.Handle),'recording bar reappears when hovering the ROI top edge');
   Check(Activations=I,'native recording hover reveal never requests activation');
   Command(RecordFrame,34);RecordFrame.InputSuspended:=True;RecordFrame.CheckReveal;
   Check(not IsWindowVisible(RecordFrame.Toolbar.Handle),'screenshot input suspension freezes recording hover reveal');RecordFrame.InputSuspended:=False;RecordFrame.CheckReveal;
   Check(IsWindowVisible(RecordFrame.Toolbar.Handle),'recording top-edge reveal resumes after input suspension');
   Command(RecordFrame,34);Command(RecordFrame,510);
   Check(IsWindowVisible(RecordFrame.Toolbar.Handle),'changing opacity can recover a manually hidden recording bar');
   Header:=TBitmap.Create;Surface:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;Header.SetSize(RecordFrame.Toolbar.Width,RecordFrame.Toolbar.Height);Header.Canvas.Brush.Color:=RecordFrame.Toolbar.Color;Header.Canvas.FillRect(0,0,Header.Width,Header.Height);
   for K:=0 to RecordFrame.Toolbar.ControlCount-1 do begin C:=RecordFrame.Toolbar.Controls[K];if not C.Visible then Continue;SavedDC:=SaveDC(Header.Canvas.Handle);try SetViewportOrgEx(Header.Canvas.Handle,C.Left,C.Top,nil);IntersectClipRect(Header.Canvas.Handle,0,0,C.Width,C.Height);C.Perform(LM_PAINT,Header.Canvas.Handle,0);finally RestoreDC(Header.Canvas.Handle,SavedDC);end;end;
   Surface.SetSize(640,360);Surface.Canvas.Brush.Color:=RGB(80,140,200);Surface.Canvas.FillRect(0,0,640,360);Surface.Canvas.Draw(0,0,Header);
   PNG.Assign(Header);PNG.SaveToFile('lib\agent-live-toolbar\recording-toolbar-ui.png');
   Command(RecordFrame,34);Surface.Canvas.Brush.Color:=RGB(80,140,200);Surface.Canvas.FillRect(0,0,640,360);
   Preview.SetRegion(Screen.PrimaryMonitor.BoundsRect);
   Check(NativeGetAffinity(Preview.Toolbar.Handle,Affinity)and(Affinity=$11),'full-desktop recording toolbar remains excluded from capture');
   RecordFrame.HidePicker;RecordFrame.CheckReveal;Check(not IsWindowVisible(RecordFrame.Toolbar.Handle),'hidden session cannot be reopened by the record reveal timer');
   Live:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始推流',False);Check(NativeGetAffinity(Live.Toolbar.Handle,Affinity)and(Affinity=$11),'live toolbar remains capture-excluded');ParentOffscreen(Live);Live.ShowPicker;Live.LiveAutoHide:=True;Live.UpdateSession('2 人观看','',True,True);Live.Tick:=1000;Live.PositionAt:=Types.Point(-100000,-100000);Live.CheckLive;
   Check(Live.LiveToolbarCollapsed and not IsWindowVisible(Live.Toolbar.Handle)and IsWindowVisible(Live.Handle),'live auto-hide hides only the real native header, preserving the frame');
   Live.UpdateSession('3 人观看','',True,True);Check(not IsWindowVisible(Live.Toolbar.Handle),'native publisher polling cannot redisplay an auto-hidden live bar');
   Live.PositionAt:=Types.Point(Live.Region.Left+50,Live.Region.Top);Live.Held:=True;Live.CheckLive;Check(not IsWindowVisible(Live.Toolbar.Handle),'held pointer freezes hidden native live toolbar');
   Live.Held:=False;I:=Activations;Live.CheckLive;
   Check(IsWindowVisible(Live.Toolbar.Handle)and not Live.LiveToolbarCollapsed,'hovering the top edge restores the real native live toolbar');Check(Activations=I,'native live hover reveal never requests activation');
   ForegroundPID:=0;GetWindowThreadProcessId(GetForegroundWindow,@ForegroundPID);
   // Each hover reveal above checks activation counts independently. The
   // foreground app may legitimately change through concurrent user input.
   Check(ForegroundPID<>GetCurrentProcessID,'native hide/reveal leaves foreground focus outside the isolated fixture');HideTestApplicationWindow;
   Check(not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'application proxy stays hidden during native offscreen checks');
   WriteLn('PASS ',Count,' native capture-affinity, in-ROI geometry and offscreen reveal checks; no desktop capture or actual recording');
  finally PNG.Free;Header.Free;Surface.Free;Live.Free;RecordFrame.Free;Preview.Free;if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldBase)));end;
 except on E:Exception do begin WriteLn(E.ClassName,': ',E.Message);Halt(1);end;end;
end.
