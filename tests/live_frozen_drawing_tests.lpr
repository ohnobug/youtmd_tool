program LiveFrozenDrawingTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,
 CaptureIcons,DesktopTools,RegionPicker,RecordOverlay,ToolsConfig,AppConfig,
 SettingsDialog,V16Style,TestWindowIsolation,LazFileUtils;
type
 TQuietOverlay=class(TRecordOverlay)
 protected procedure CapturePointer(Value:Boolean);override;end;
 TPicker=class(TRegionPicker)
 protected function CreateDrawingOverlay:TRecordOverlay;override;end;
 TFlow=class(TDesktopTools)
 public Captures:Integer;Backdrop:TColor;
 protected function CaptureRegionForClipboard(const R:TRect):TBitmap;override;
  function CreateLivePicker(const R:TRect):TRegionPicker;override;
  function InteractiveSessionWindows:Boolean;override;
  procedure GetLiveInterfaces(List:TStrings);override;
 end;
var Flow:TFlow;Owner,Workspace:TForm;Frame:TRegionPicker;Overlay:TRecordOverlay;
 C,Saved:TDesktopToolsConfig;OldProfile,Base:string;Checks,I:Integer;Hook,BlockHook:HHOOK;
 Image:TPortableNetworkGraphic;Files:TStringList;Key:Word;Pixel:DWORD;Button:TCaptureIconButton;
procedure TQuietOverlay.CapturePointer(Value:Boolean);begin end;
function TPicker.CreateDrawingOverlay:TRecordOverlay;begin Result:=TQuietOverlay.CreateOverlay;end;
function TFlow.InteractiveSessionWindows:Boolean;begin Result:=False;end;
procedure TFlow.GetLiveInterfaces(List:TStrings);begin List.Clear;List.Add('127.0.0.1');end;
function TFlow.CreateLivePicker(const R:TRect):TRegionPicker;
begin Result:=TPicker.CreatePicker(R,'开始推流',False);end;
function TFlow.CaptureRegionForClipboard(const R:TRect):TBitmap;
begin Inc(Captures);Result:=TBitmap.Create;Result.SetSize(R.Right-R.Left,R.Bottom-R.Top);
 Result.Canvas.Brush.Color:=Backdrop;Result.Canvas.FillRect(0,0,Result.Width,Result.Height);end;
function IsOwnForm(W:HWND):Boolean;begin Result:=FindControl(W)is TCustomForm;end;
function OffscreenProc(W:HWND;M:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Prev:WNDPROC;
begin
 if M=WM_WINDOWPOSCHANGING then begin PWindowPos(LP)^.x:=24000;PWindowPos(LP)^.y:=24000;PWindowPos(LP)^.flags:=PWindowPos(LP)^.flags and not SWP_NOMOVE;end;
 Prev:=WNDPROC(GetPropW(W,'OWC.FrozenTest.OldProc'));Result:=CallWindowProcW(Prev,W,M,WP,LP);
 if M=WM_NCDESTROY then RemovePropW(W,'OWC.FrozenTest.OldProc');
end;
function Observe(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Msg:PCWPSTRUCT;Prev:Pointer;
begin
 if Code>=0 then begin Msg:=PCWPSTRUCT(LP);if IsOwnForm(Msg^.hwnd)then begin
  if GetPropW(Msg^.hwnd,'OWC.FrozenTest.OldProc')=0 then begin Prev:=Pointer(GetWindowLongPtrW(Msg^.hwnd,GWLP_WNDPROC));SetPropW(Msg^.hwnd,'OWC.FrozenTest.OldProc',THandle(Prev));SetWindowLongPtrW(Msg^.hwnd,GWLP_WNDPROC,PtrInt(@OffscreenProc));end;
  if Msg^.message=WM_WINDOWPOSCHANGING then begin PWindowPos(Msg^.lParam)^.x:=24000;PWindowPos(Msg^.lParam)^.y:=24000;PWindowPos(Msg^.lParam)^.flags:=PWindowPos(Msg^.lParam)^.flags and not SWP_NOMOVE;end;
 end;end;Result:=CallNextHookEx(Hook,Code,WP,LP);
end;
function NoActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if(Code=HCBT_ACTIVATE)and IsOwnForm(HWND(WP))then Exit(1);Result:=CallNextHookEx(BlockHook,Code,WP,LP);end;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
function RawColor(Color:TColor):DWORD;
var V:DWORD;
begin V:=ColorToRGB(Color);Result:=((V and 255)shl 16)or(V and $FF00)or((V shr 16)and 255);end;
procedure ListFiles;
var Search:TSearchRec;
begin Files.Clear;if FindFirstUTF8(C.LiveDrawingDir+'\*.png',faAnyFile,Search)=0 then try repeat Files.Add(C.LiveDrawingDir+'\'+Search.Name);until FindNextUTF8(Search)<>0;finally FindCloseUTF8(Search);end;end;
begin
 Flow:=nil;Owner:=nil;Workspace:=nil;Image:=nil;Files:=TStringList.Create;
 OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\frozen-drawing\run-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 try
  try
   Application.Initialize;InitializeTestDesktopServices;HideTestApplicationWindow;
   Hook:=SetWindowsHookExW(WH_CALLWNDPROC,@Observe,0,GetCurrentThreadId);BlockHook:=SetWindowsHookExW(WH_CBT,@NoActivation,0,GetCurrentThreadId);
   Check((Hook<>0)and(BlockHook<>0),'native test surfaces stay offscreen and cannot take foreground focus');
   C:=LoadToolsConfig;Check(C.LiveDrawingAutoSave and(C.LiveDrawingDir<>''),'fresh profile offers a drawing folder and automatic save');
   C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';C.LiveDrawingDir:=Base+'\绘制 截图';C.LiveDrawingAutoSave:=True;SaveToolsConfig(C);
   Saved:=LoadToolsConfig;Check((Saved.LiveDrawingDir=C.LiveDrawingDir)and Saved.LiveDrawingAutoSave,'Unicode drawing directory and auto-save persist independently');
   Workspace:=TClockSettingsForm.CreateSettings(nil,LoadConfig);
   Check((Workspace.FindComponent('LiveDrawingDirectory')is TEdit)and(Workspace.FindComponent('LiveDrawingAutoSave')is TV16CheckBox),'live settings expose a folder and a save-on-exit switch');FreeAndNil(Workspace);
   Owner:=TForm.CreateNew(nil);Owner.HandleNeeded;Flow:=TFlow.Create(Owner,nil);Flow.Backdrop:=clNavy;Flow.LiveVideo(nil);Frame:=Flow.LivePicker;Frame.SetRegion(Types.Rect(100,100,420,300));Frame.UpdateSession('1 人观看','',True,True);
   Flow.HandleHotkey(HK_DRAWING);Overlay:=Frame.Overlay;
   Check((Flow.Captures=1)and Overlay.FrozenActive and IsWindowVisible(Overlay.Handle)and not Overlay.Tools.Visible,'first chord freezes exactly one source frame and enters drawing without the palette');
   Pixel:=Overlay.PixelAt(25,25);Flow.Backdrop:=clGreen;
   Check((Pixel and $FFFFFF)=RawColor(clNavy),'frozen drawing begins with the captured source pixels');
   Flow.HandleHotkey(HK_DRAWING);Check(Overlay.Tools.Visible and(Flow.Captures=1),'second chord reveals tools without capturing another frame');
   Key:=Ord('D');Overlay.Tools.OnKeyDown(Overlay.Tools,Key,[ssCtrl,ssAlt]);Check((Key=0)and not Overlay.Tools.Visible and Overlay.FrozenActive,'third chord from palette hides only the tools');
   Flow.HandleHotkey(HK_DRAWING);Check(Overlay.Tools.Visible and(Overlay.PixelAt(25,25)=Pixel),'fourth chord reveals tools with the original frozen pixels');
   Overlay.OnMouseDown(Overlay,mbLeft,[],50,80);Overlay.OnMouseMove(Overlay,[ssLeft],120,80);Overlay.OnMouseUp(Overlay,mbLeft,[],120,80);
   Check(Overlay.PixelAt(80,80)<>Pixel,'pen strokes are composited over the frozen screenshot');
   Flow.HandleHotkey(HK_DRAWING);Check(not Overlay.Tools.Visible and Overlay.FrozenActive,'fifth chord repeats palette hiding while keeping the drawing session active');
   Flow.HandleHotkey(HK_DRAWING_EXIT);ListFiles;
   Check(not Overlay.FrozenActive and not IsWindowVisible(Overlay.Handle)and not Overlay.Tools.Visible,'Escape route ends drawing and removes the frozen view');
   Check(Frame.Active and IsWindowVisible(Frame.Handle),'exiting drawing preserves the active live frame');
   Check(Files.Count=1,'auto-save publishes one new PNG when drawing exits');
   Image:=TPortableNetworkGraphic.Create;Image.LoadFromFile(Files[0]);
   Check((Image.Width=320)and(Image.Height=200),'saved screenshot preserves the complete drawing dimensions');
   Check((ColorToRGB(Image.Canvas.Pixels[25,25])=ColorToRGB(clNavy))and(ColorToRGB(Image.Canvas.Pixels[80,80])<>ColorToRGB(clNavy)),'saved PNG contains the frozen source and annotation pixels without UI chrome');FreeAndNil(Image);
   C.LiveDrawingAutoSave:=False;SaveToolsConfig(C);Flow.Reload;
   Flow.HandleHotkey(HK_DRAWING);Check((Flow.Captures=2)and Overlay.FrozenActive,'a new drawing session captures a fresh live frame');
   Check((Overlay.PixelAt(80,80)and $FFFFFF)=RawColor(clGreen),'new drawing starts from fresh pixels without old strokes');
   Key:=VK_ESCAPE;Frame.OnKeyDown(Frame,Key,[]);ListFiles;
   Check((Key=0)and not Overlay.FrozenActive and(Files.Count=1),'Escape exits even with tools hidden and disabled auto-save creates no file');
   Flow.HandleHotkey(HK_DRAWING);Flow.HandleHotkey(HK_DRAWING);Button:=nil;
   for I:=0 to Overlay.Tools.ComponentCount-1 do if(Overlay.Tools.Components[I]is TCaptureIconButton)and(TCaptureIconButton(Overlay.Tools.Components[I]).Tag=12)then Button:=TCaptureIconButton(Overlay.Tools.Components[I]);
   Check(Button<>nil,'drawing palette retains an explicit exit control');Button.Click;
   Check(not Overlay.FrozenActive and Frame.Active,'explicit exit also resumes live capture without ending the stream');
   C.LiveDrawingAutoSave:=True;C.LiveDrawingDir:='';Check(not ValidateToolsConfig(C,Base),'enabled auto-save requires a valid drawing folder');
   WriteLn('PASS ',Checks,' frozen live drawing, palette cycle, real PNG output and preference checks; synthetic input only');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Flow.Free;Workspace.Free;Owner.Free;Image.Free;Files.Free;
  if Hook<>0 then UnhookWindowsHookEx(Hook);if BlockHook<>0 then UnhookWindowsHookEx(BlockHook);StopTestDesktopServices;
  SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));
 end;
end.
