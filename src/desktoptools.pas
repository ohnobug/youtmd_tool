unit DesktopTools;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes, SysUtils, Types, Windows, Forms, Controls, Graphics, StdCtrls,
  ExtCtrls, Dialogs, Clipbrd, FPImage, IntfGraphics, FPWritePNG, FPReadPNG, NativeOCR,
  fpjson, jsonparser, ToolsConfig, ScreenSelector, ScreenRecorder, LiveClient, RegionPicker, RecordingLibrary, SettingsDialog;
type
  TGlobalAction=(gaCapture,gaRecordStart,gaLiveStart,gaRecordStop,gaRecordPause,gaLiveStop);
  TGlobalActions=set of TGlobalAction;
  TToolsNotice = procedure(const AText:string) of object;
  TDesktopTools = class
  private
    FOwner:TForm;
    FConfig:TDesktopToolsConfig;
    FRecorder:TScreenRecorder;
    FSelecting:Boolean;
    FHotkeyInputActive:Boolean;
    FRegisteredHotkeyOwner:HWND;
    FDrawingHotkeyOwner:HWND;FDrawingHotkeyChord:string;
    FDrawingHotkeyWanted,FDrawingEscapeWanted:Boolean;
    FCaptureRecordVisible,FCaptureLiveVisible:Boolean;
    FPreviousSelectorShow:TNotifyEvent;
    FHotkeyRoutes:array[0..5]of TGlobalActions;
    FRecordBar,FOcrWindow:TForm;
    FRecordLabel:TLabel;
    FPause,FStop:TButton;
    FLiveURL:string;
    FLiveURLs,FLiveInterfaces:TStringList;
    FOcrMemo:TMemo;
    FRecordFrame,FLiveFrame:TRegionFrame;
    FRecordPicker,FLivePicker:TRegionPicker;
    FWorkspace:TClockSettingsForm;
    FCreatingWorkspace:Boolean;
    FOnSettingsChanged,FOnAdjustPosition:TNotifyEvent;
    procedure ScreenshotShown(Sender:TObject);
    procedure SyncDrawingHotkeys;
    procedure SaveLiveDrawing(Image:TBitmap);
    function EnsureWorkspace:Boolean;
    procedure WorkspaceApplied(Sender:TObject);
    procedure WorkspaceLanguageChanged(Sender:TObject;SourceLanguage:TAppLanguage);
    procedure WorkspaceCancelled(Sender:TObject);
    procedure WorkspaceClosed(Sender:TObject; var CloseAction:TCloseAction);
    procedure WorkspacePageChanged(Sender:TObject);
    procedure WorkspaceHotkeyEditingChanged(Sender:TObject);
    procedure WorkspaceLiveCommand(Sender:TObject;Command:TLivePageCommand);
    procedure WorkspaceAdjust(Sender:TObject);
    procedure ConfigureClock(Sender:TObject);
  private
    FRecordingBounds:TRect;
    FOcrRuntime:TNativeOCRRuntime;
    FOcrJob:TNativeOCRJob;
    FLive:TLiveController;
    FOcrTarget:TOCRCaptureTarget;
    FOcrStarted:QWord;
    FLiveReady,FClosing:Boolean;
    FNextServiceSync,FNextLiveHeartbeat:QWord;
    FServiceSharing,FServiceDesktopReady:Boolean;
    FLastLiveHeartbeat:string;
    FLivePageState:TLivePageState;FLiveStatusText:string;
    FPreviousState:TRecordingState;
    FNotice:TToolsNotice;
    procedure ScreenshotCommand(Action:TCaptureAction; Image:TBitmap);
    function FinishScreenshot(Action:TCaptureAction;Image:TBitmap):Boolean;
    procedure PauseClicked(Sender:TObject);
    procedure StopClicked(Sender:TObject);
    procedure StopLiveClicked(Sender:TObject);
    procedure CopyURL(Sender:TObject);
    procedure CopyText(Sender:TObject);
    procedure MoveBar(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure CloseBar(Sender:TObject; var Action:TCloseAction);
    procedure StartLive(const Bounds:TRect);
    procedure StartPickedRecord(Sender:TObject; const Bounds:TRect);
    procedure RecordRegionMoved(Sender:TObject;const Bounds:TRect);
    procedure StartPickedLive(Sender:TObject; const Bounds:TRect);
    procedure CancelPicker(Sender:TObject);
    procedure RegionAction(Sender:TObject; Command:TRegionCommand);
    procedure ArchiveScreenshot(Image:TBitmap; const Path:string);
    procedure Notify(const S:string);
    procedure PollOCR;
    procedure PollLive;
    procedure SyncLiveUI(State:TLivePageState;const Status:string);
    function PreviewLiveURL:string;
    procedure SyncServiceLinks(Force:Boolean=True);
    procedure ReselectLiveRegion;
    function MakeBar(const Title:string; Height:Integer):TForm;
  protected
    function OCRPending:Boolean;
    procedure StartOCR(Image:TBitmap);virtual;
    procedure PresentOCRResult(UserInitiated:Boolean);
    procedure CompleteOCRResult(const Text:string);
    procedure WriteScreenshotClipboard(Image:TBitmap);virtual;
    function CaptureRegionForClipboard(const Bounds:TRect):TBitmap;virtual;
    procedure ReportCopy(Success:Boolean;const Detail:string='';Anchor:TControl=nil);virtual;
    function ChooseScreenshotPath(out Path:string):Boolean;virtual;
    function CreateWorkspace:TClockSettingsForm;virtual;
    procedure ExecuteGlobalAction(Action:TGlobalAction);virtual;
    function RecordingActive:Boolean;virtual;
    function LivePublisherActive:Boolean;virtual;
    procedure GetLiveInterfaces(List:TStrings);virtual;
    procedure StartLivePublisher(const Bounds:TRect);virtual;
    procedure StopLivePublisher;virtual;
    procedure PublishShareLink(const URL:string;Available:Boolean);virtual;
    procedure WriteLiveClipboard(const Text:string);virtual;
    function CreateLivePicker(const Bounds:TRect):TRegionPicker;virtual;
    function CreateScreenshotSelector:TScreenSelector;virtual;
    function CreateRegionSelector(Mode:TSelectMode):TScreenSelector;virtual;
    function CreateRecordingPicker(const Bounds:TRect):TRegionPicker;virtual;
    function InteractiveSessionWindows:Boolean;virtual;
    procedure ApplyLiveStatus(State:Integer;Info:TJSONObject;Force:Boolean=True);
  public
    constructor Create(Owner:TForm; Notice:TToolsNotice);
    destructor Destroy; override;
    function RegisterKeys:string;
    procedure UnregisterKeys;
    procedure SetHotkeyInputActive(Value:Boolean);
    procedure Reload;
    procedure Capture(Sender:TObject);
    procedure OpenScreenshot(Image:TBitmap);
    procedure RecordVideo(Sender:TObject);
    procedure LiveVideo(Sender:TObject);
    procedure ShowRecordings(Sender:TObject);
    procedure ShowLibrary(Sender:TObject);
    procedure ShowSettings(Sender:TObject);
    procedure ShowClocks(Sender:TObject);
    procedure AdjustClockLayout(Sender:TObject);
    property OnSettingsChanged:TNotifyEvent read FOnSettingsChanged write FOnSettingsChanged;
    property OnAdjustPosition:TNotifyEvent read FOnAdjustPosition write FOnAdjustPosition;
    procedure Poll;
    procedure PrepareQuit;
    function BusySaving:Boolean;
    procedure HandleHotkey(ID:PtrInt);
    function CurrentLiveURL:string;
    function CopyLiveURL:Boolean;
    function SettingsWorkspace:TClockSettingsForm;
    property LivePicker:TRegionPicker read FLivePicker;
    property RecordPicker:TRegionPicker read FRecordPicker;
  end;
const HK_CAPTURE=31001;HK_RECORD=31002;HK_LIVE=31003;HK_RECORD_STOP=31004;HK_RECORD_PAUSE=31005;HK_LIVE_STOP=31006;HK_DRAWING=31007;HK_DRAWING_EXIT=31008;
implementation
uses DesktopHost, AppConfig, ShellAPI, DesktopServices,WinMediaFoundation,NativeShare,NativeClipboardText,LiveAddressUtils,I18nUI,AppDiagnostics,ConfigStore,NativeErrors,CopyFeedback,ActionShortcuts;
function NativeSetWindowDisplayAffinity(Wnd:HWND; Affinity:DWORD):BOOL;
  stdcall; external 'user32.dll' name 'SetWindowDisplayAffinity';
procedure SavePNG(Image:TBitmap; const Path:string);
var P:TPortableNetworkGraphic;
begin P:=TPortableNetworkGraphic.Create; try P.Assign(Image); P.SaveToFile(Path); finally P.Free; end; end;
constructor TDesktopTools.Create(Owner:TForm; Notice:TToolsNotice);
var B:TButton; Panel:TPanel;
begin
  inherited Create; FOwner:=Owner; FNotice:=Notice; FConfig:=LoadToolsConfig;
  FLiveURLs:=TStringList.Create;FLiveInterfaces:=TStringList.Create;GetLiveInterfaces(FLiveInterfaces);
  FRecorder:=TScreenRecorder.Create; FPreviousState:=rsIdle;
  FLive:=TLiveController.Create;
  FRecordBar:=MakeBar(Tr('录屏'),84);
  FRecordLabel:=TLabel.Create(FRecordBar); FRecordLabel.Parent:=FRecordBar;
  FRecordLabel.SetBounds(12,10,350,22); FRecordLabel.OnMouseDown:=@MoveBar;
  FPause:=TButton.Create(FRecordBar); FPause.Parent:=FRecordBar; FPause.Caption:=Tr('暂停');
  FPause.SetBounds(12,42,84,30); FPause.OnClick:=@PauseClicked;
  FStop:=TButton.Create(FRecordBar); FStop.Parent:=FRecordBar; FStop.Caption:=Tr('停止并保存');
  FStop.SetBounds(106,42,118,30); FStop.OnClick:=@StopClicked;
  B:=TButton.Create(FRecordBar); B.Parent:=FRecordBar; B.Caption:=Tr('录像列表');
  B.SetBounds(236,42,130,30); B.OnClick:=@ShowRecordings;
  FOcrWindow:=TForm.CreateNew(nil); FOcrWindow.Name:='OCRResultWindow'; FOcrWindow.Caption:=Tr('提取文本');
  FOcrWindow.FormStyle:=fsStayOnTop; FOcrWindow.PopupMode:=pmExplicit; FOcrWindow.PopupParent:=nil;
  FOcrWindow.Position:=poScreenCenter; FOcrWindow.SetBounds(0,0,600,440);
  FOcrWindow.Font.Name:='Microsoft YaHei UI'; FOcrWindow.OnClose:=@CloseBar;
  Panel:=TPanel.Create(FOcrWindow); Panel.Parent:=FOcrWindow; Panel.Align:=alBottom; Panel.Height:=46;
  B:=TButton.Create(FOcrWindow); B.Parent:=Panel; B.Caption:=Tr('复制全部文本'); B.SetBounds(12,8,140,30); B.OnClick:=@CopyText;
  FOcrMemo:=TMemo.Create(FOcrWindow); FOcrMemo.Name:='OCRResultText';FOcrMemo.Text:=''; FOcrMemo.Parent:=FOcrWindow; FOcrMemo.Align:=alClient;
  FOcrMemo.ScrollBars:=ssAutoBoth; FOcrMemo.Font.Size:=11;
  if not FindCmdLineSwitch('preview')then Services.Clocks.OnConfigure:=@ConfigureClock;
end;
function TDesktopTools.MakeBar(const Title:string; Height:Integer):TForm;
begin
  Result:=TForm.CreateNew(nil); Result.Caption:=Title; Result.BorderStyle:=bsNone;
  Result.FormStyle:=fsStayOnTop; Result.ShowInTaskbar:=stNever; Result.Position:=poDesigned;
  Result.Font.Name:='Microsoft YaHei UI'; Result.Color:=$00F8F7F4;
  Result.SetBounds(Screen.WorkAreaRect.Left+30,Screen.WorkAreaRect.Top+30,380,Height);
  Result.OnMouseDown:=@MoveBar;
  NativeSetWindowDisplayAffinity(Result.Handle,$11);
end;
destructor TDesktopTools.Destroy;
begin
  FClosing:=True; UnregisterKeys;
  StopLiveClicked(nil);
  FOcrJob.Free;FOcrRuntime.Free;
  FLive.Free; FRecorder.Free;
  FRecordFrame.Free; FLiveFrame.Free; FRecordPicker.Free; FLivePicker.Free; FWorkspace.Free;
  FRecordBar.Free; FOcrWindow.Free;FLiveURLs.Free;FLiveInterfaces.Free; StopServices;
  inherited Destroy;
end;
procedure TDesktopTools.Notify(const S:string);
begin if not FClosing and Assigned(FNotice) then FNotice(S); end;
procedure TDesktopTools.SyncDrawingHotkeys;
var Wanted,EscapeWanted:Boolean;Wnd:HWND;Chord:string;Mods,Key:UINT;
begin
 Wanted:=not FClosing and not FSelecting and not ScreenshotEditingActive and not FHotkeyInputActive and InteractiveSessionWindows and
  (((FLivePicker<>nil)and FLivePicker.Visible)or((FRecordPicker<>nil)and FRecordPicker.Visible));
 EscapeWanted:=Wanted and(FLivePicker<>nil)and(FLivePicker.Overlay<>nil)and FLivePicker.Overlay.FrozenActive;
 Chord:=EditorShortcutCaption(eaFrameDraw);if not ParseHotkey(Chord,Mods,Key)then Wanted:=False;
 Wnd:=0;if(Wanted or EscapeWanted)and FOwner.HandleAllocated then Wnd:=FOwner.Handle;
 if(Wnd=FDrawingHotkeyOwner)and(Chord=FDrawingHotkeyChord)and(Wanted=FDrawingHotkeyWanted)and(EscapeWanted=FDrawingEscapeWanted)then Exit;
 if FDrawingHotkeyOwner<>0 then begin Windows.UnregisterHotKey(FDrawingHotkeyOwner,HK_DRAWING);Windows.UnregisterHotKey(FDrawingHotkeyOwner,HK_DRAWING_EXIT);end;
 FDrawingHotkeyOwner:=Wnd;FDrawingHotkeyChord:=Chord;FDrawingHotkeyWanted:=Wanted;FDrawingEscapeWanted:=EscapeWanted;
 if Wnd=0 then Exit;
 if Wanted and not Windows.RegisterHotKey(Wnd,HK_DRAWING,Mods or $4000,Key)then Notify(Tr('绘制快捷键被占用：')+Chord);
 if EscapeWanted and not Windows.RegisterHotKey(Wnd,HK_DRAWING_EXIT,$4000,VK_ESCAPE)then Notify(Tr('退出绘制快捷键被占用，请使用工具栏退出。'));
end;
procedure TDesktopTools.UnregisterKeys;
var I:Integer;
begin
 if FDrawingHotkeyOwner<>0 then begin Windows.UnregisterHotKey(FDrawingHotkeyOwner,HK_DRAWING);Windows.UnregisterHotKey(FDrawingHotkeyOwner,HK_DRAWING_EXIT);end;
 FDrawingHotkeyOwner:=0;FDrawingHotkeyChord:='';FDrawingHotkeyWanted:=False;FDrawingEscapeWanted:=False;
 if FRegisteredHotkeyOwner=0 then Exit;
 for I:=HK_CAPTURE to HK_LIVE_STOP do Windows.UnregisterHotKey(FRegisteredHotkeyOwner,I);
 FRegisteredHotkeyOwner:=0;
end;
function TDesktopTools.RegisterKeys:string;
var Keys:array[0..5]of string;I,J,Slot:Integer;M,K:UINT;Error:string;
begin
  UnregisterKeys;Result:='';if FHotkeyInputActive then Exit;
  FRegisteredHotkeyOwner:=FOwner.Handle;
  for I:=0 to 5 do FHotkeyRoutes[I]:=[];
  if not ValidateToolsConfig(FConfig,Error)then Exit(Error);
  Keys[0]:=FConfig.ScreenshotKey;Keys[1]:=FConfig.RecordKey;Keys[2]:=FConfig.LiveKey;
  Keys[3]:=FConfig.RecordStopKey;Keys[4]:=FConfig.RecordPauseKey;Keys[5]:=FConfig.LiveStopKey;
  for I:=0 to 5 do
  begin
    if Trim(Keys[I])=''then Continue;
    Slot:=I;for J:=0 to I-1 do if(Keys[J]<>'')and HotkeysEqual(Keys[I],Keys[J])then begin Slot:=J;Break;end;
    if Slot<>I then begin Include(FHotkeyRoutes[Slot],TGlobalAction(I));Continue;end;
    Include(FHotkeyRoutes[I],TGlobalAction(I));
    if not ParseHotkey(Keys[I],M,K) or not Windows.RegisterHotKey(FRegisteredHotkeyOwner,HK_CAPTURE+I,M or $4000,K) then
      Result:=Result+Keys[I]+Tr(' 已被占用或无法注册；请在相应功能设置中更换。')+LineEnding;
  end;
end;
procedure TDesktopTools.SetHotkeyInputActive(Value:Boolean);
begin FHotkeyInputActive:=Value;if not FClosing then RegisterKeys;end;
procedure TDesktopTools.Reload;
var S:string;
begin FConfig:=LoadToolsConfig;FLive.SetControlAllowed(FConfig.LiveRemoteControl);FLive.SetPasteAllowed(FConfig.LivePasteAllowed); S:=RegisterKeys; if S<>'' then Notify(S);SyncLiveUI(FLivePageState,FLiveStatusText); end;
procedure TDesktopTools.HandleHotkey(ID:PtrInt);
var Actions:TGlobalActions;
begin
  if(ID=HK_DRAWING)or(ID=HK_DRAWING_EXIT)then begin
   if FSelecting or FClosing or FHotkeyInputActive then Exit;
   if(FLivePicker<>nil)and FLivePicker.Visible then begin
    if ID=HK_DRAWING then FLivePicker.DrawingShortcut else FLivePicker.ExitDrawing;
   end else if(FRecordPicker<>nil)and FRecordPicker.Visible then begin
    if ID=HK_DRAWING then FRecordPicker.DrawingShortcut else FRecordPicker.ExitDrawing;
   end;
   SyncDrawingHotkeys;Exit;
  end;
  if FSelecting or FClosing or FHotkeyInputActive or(ID<HK_CAPTURE)or(ID>HK_LIVE_STOP)then Exit;
  Actions:=FHotkeyRoutes[ID-HK_CAPTURE];
  if gaCapture in Actions then ExecuteGlobalAction(gaCapture)
  else if(gaRecordStart in Actions)or(gaRecordStop in Actions)then begin
    if RecordingActive then begin if gaRecordStop in Actions then ExecuteGlobalAction(gaRecordStop);end
    else if gaRecordStart in Actions then ExecuteGlobalAction(gaRecordStart);
  end else if gaRecordPause in Actions then begin if RecordingActive then ExecuteGlobalAction(gaRecordPause);end
  else if(gaLiveStart in Actions)or(gaLiveStop in Actions)then begin
    if LivePublisherActive then begin if gaLiveStop in Actions then ExecuteGlobalAction(gaLiveStop);end
    else if gaLiveStart in Actions then ExecuteGlobalAction(gaLiveStart);
  end;
end;
procedure TDesktopTools.ExecuteGlobalAction(Action:TGlobalAction);
begin
 case Action of gaCapture:Capture(nil);gaRecordStart:RecordVideo(nil);gaRecordStop:FRecorder.Stop;
  gaRecordPause:FRecorder.TogglePause;gaLiveStart:LiveVideo(nil);gaLiveStop:StopLiveClicked(nil);end;
end;
function TDesktopTools.RecordingActive:Boolean;begin Result:=FRecorder.Active;end;
function TDesktopTools.LivePublisherActive:Boolean;begin Result:=FLive.Active;end;
procedure TDesktopTools.StartLivePublisher(const Bounds:TRect);begin FLive.Start(Bounds,FConfig);end;
procedure TDesktopTools.StopLivePublisher;begin FLive.Stop;end;
procedure TDesktopTools.PublishShareLink(const URL:string;Available:Boolean);
begin FLive.SetShareLink(URL,Available);end;
procedure TDesktopTools.GetLiveInterfaces(List:TStrings);begin ShareAddresses(List);end;
procedure TDesktopTools.WriteLiveClipboard(const Text:string);begin WriteClipboardText(FOwner.Handle,Text);end;
function TDesktopTools.CreateLivePicker(const Bounds:TRect):TRegionPicker;begin Result:=TRegionPicker.CreatePicker(Bounds,Tr('开始推流'));end;
function TDesktopTools.CreateScreenshotSelector:TScreenSelector;begin Result:=TScreenSelector.CreateSelector(smScreenshot);end;
function TDesktopTools.CreateRegionSelector(Mode:TSelectMode):TScreenSelector;begin Result:=TScreenSelector.CreateSelector(Mode);end;
function TDesktopTools.CreateRecordingPicker(const Bounds:TRect):TRegionPicker;begin Result:=TRegionPicker.CreatePicker(Bounds,Tr('开始录屏'));end;
function TDesktopTools.InteractiveSessionWindows:Boolean;begin Result:=True;end;
procedure TDesktopTools.ScreenshotShown(Sender:TObject);
begin
 if Assigned(FPreviousSelectorShow)then FPreviousSelectorShow(Sender);
 if FCaptureRecordVisible and(FRecordPicker<>nil)then FRecordPicker.RaiseForCapture;
 if FCaptureLiveVisible and(FLivePicker<>nil)then FLivePicker.RaiseForCapture;
end;
procedure TDesktopTools.Capture(Sender:TObject);
var Selector:TScreenSelector;Image:TBitmap;R:TRect;Action:TCaptureAction;
 RecordBefore,LiveBefore:TRegionPicker;RecordVisible,LiveVisible:Boolean;
begin
 if FSelecting or FClosing or ScreenshotEditingActive then Exit;FSelecting:=True;
 RecordBefore:=FRecordPicker;LiveBefore:=FLivePicker;RecordVisible:=False;LiveVisible:=False;
 if RecordBefore<>nil then begin RecordVisible:=IsWindowVisible(RecordBefore.Handle);RecordBefore.InputSuspended:=True;end;
 if LiveBefore<>nil then begin LiveVisible:=IsWindowVisible(LiveBefore.Handle);LiveBefore.InputSuspended:=True;end;
 FCaptureRecordVisible:=RecordVisible;FCaptureLiveVisible:=LiveVisible;
 try
  try
   Selector:=CreateScreenshotSelector;
   if(RecordBefore<>nil)or(LiveBefore<>nil)then NativeSetWindowDisplayAffinity(Selector.Handle,$11);
   FPreviousSelectorShow:=Selector.OnShow;Selector.OnShow:=@ScreenshotShown;
   try
    Action:=Selector.Execute(R,Image);
    try
     if Action in[caEdit,caOcr]then Selector.EditSelection(Image,@ScreenshotCommand,@FinishScreenshot,InteractiveSessionWindows,Action=caOcr)
     else if Action=caPin then begin FinishScreenshot(caPin,Image);ShowScreenshotAt(Image,Types.Point(R.Left,R.Top),@ScreenshotCommand,InteractiveSessionWindows);end
     else if Action<>caNone then begin
       if Action=caCopy then begin
        try
         ScreenshotCommand(caCopy,Image);FinishScreenshot(caCopy,Image);ReportCopy(True);
        except on E:Exception do ReportCopy(False,NativeExceptionMessage(E));end;
       end else ScreenshotCommand(Action,Image);
     end;
    finally Image.Free;end;
   finally Selector.Free;FPreviousSelectorShow:=nil;end;
  except on E:Exception do begin RecordApplicationException('capture',E);Notify(Tr('截屏失败：')+NativeExceptionMessage(E));end;end;
 finally
  { A modal selector may hide an owned topmost popup. Restore visibility only,
    never ShowPicker: that method resets Active/countdown/stream state. }
  if(RecordBefore<>nil)and(FRecordPicker=RecordBefore)then begin
   RecordBefore.InputSuspended:=ScreenshotEditingActive;
   if RecordVisible and(RecordingActive or not RecordBefore.Active)then RecordBefore.RestoreVisibility;
  end;
  if(LiveBefore<>nil)and(FLivePicker=LiveBefore)then begin
   LiveBefore.InputSuspended:=ScreenshotEditingActive;
   if LiveVisible and(LivePublisherActive or not LiveBefore.Active)then LiveBefore.RestoreVisibility;
  end;
  FSelecting:=False;
  FCaptureRecordVisible:=False;FCaptureLiveVisible:=False;
 end;
end;
procedure TDesktopTools.OpenScreenshot(Image:TBitmap);
begin ShowScreenshot(Image,@ScreenshotCommand); end;
procedure TDesktopTools.ScreenshotCommand(Action:TCaptureAction; Image:TBitmap);
begin
  try
    case Action of
      caCopy:WriteScreenshotClipboard(Image);
      caSave:FinishScreenshot(caSave,Image);
      caOcr:StartOCR(Image);
      caOcrText:begin FOcrMemo.Text:=ScreenshotRecognizedText(Image);PresentOCRResult(True);end;
    end;
  except on E:Exception do begin
    // The pin editor owns its one success/failure notification and must not
    // archive or close an image whose actual clipboard write failed.
    if Action=caCopy then raise;
    if Action=caOcr then FailScreenshotOCR(ScreenshotOCRTarget(Image));
    Notify(NativeExceptionMessage(E));
  end;end;
end;
procedure TDesktopTools.WriteScreenshotClipboard(Image:TBitmap);
begin Clipboard.Assign(Image);end;
function TDesktopTools.CaptureRegionForClipboard(const Bounds:TRect):TBitmap;
begin Result:=CaptureRectangle(Bounds);end;
procedure TDesktopTools.SaveLiveDrawing(Image:TBitmap);
var Target:string;G:TGUID;
begin
 if not FConfig.LiveDrawingAutoSave then Exit;
 try
  if(Trim(FConfig.LiveDrawingDir)='')or(Pos(#0,FConfig.LiveDrawingDir)>0)then raise Exception.Create(Tr('请选择绘制截图目录。'));
  if not ForceDirectories(FConfig.LiveDrawingDir)then raise Exception.Create(Tr('无法创建绘制截图目录。'));
  CreateGUID(G);Target:=IncludeTrailingPathDelimiter(FConfig.LiveDrawingDir)+Tr('直播绘制-')+FormatDateTime('yyyymmdd-hhnnss',Now)+'-'+Copy(GUIDToString(G),2,8)+'.png';
  ArchiveScreenshot(Image,Target);
 except on E:Exception do begin RecordApplicationException('live-drawing-save',E);Notify(Tr('绘制截图保存失败：')+NativeExceptionMessage(E));end;end;
end;
procedure TDesktopTools.ReportCopy(Success:Boolean;const Detail:string;Anchor:TControl);
begin
 if not InteractiveSessionWindows then Exit;
 if Anchor=nil then begin
  if(FWorkspace<>nil)and FWorkspace.Visible then Anchor:=FWorkspace
  else if(FLivePicker<>nil)and IsWindowVisible(FLivePicker.Toolbar.Handle)then Anchor:=FLivePicker.Toolbar
  else Anchor:=FOwner;
 end;
 ShowCopyFeedback(Anchor,Success,Detail);
end;
function TDesktopTools.ChooseScreenshotPath(out Path:string):Boolean;
var D:TSaveDialog;
begin
 Path:='';ForceDirectories(FConfig.ScreenshotDir);D:=TSaveDialog.Create(nil);
 try
  D.Title:=Tr('保存截图');D.InitialDir:=FConfig.ScreenshotDir;D.FileName:=Tr('截图-')+FormatDateTime('yyyymmdd-hhnnss',Now)+'.png';
  D.DefaultExt:='png';D.Filter:='PNG 图片|*.png';D.Options:=[ofOverwritePrompt,ofPathMustExist];
  Result:=D.Execute;if Result then Path:=D.FileName;
 finally D.Free;end;
end;
function TDesktopTools.FinishScreenshot(Action:TCaptureAction;Image:TBitmap):Boolean;
var Path:string;
begin
 Result:=False;
 try
  if Action=caSave then begin
   if not ChooseScreenshotPath(Path)then Exit;ArchiveScreenshot(Image,Path);Result:=True;
  end else if Action in[caCopy,caPin]then begin
   if FConfig.SaveScreenshotHistory then ArchiveScreenshot(Image,'');Result:=True;
  end;
 except on E:Exception do Notify(Tr('截图已保留，但保存失败：')+NativeExceptionMessage(E));end;
end;
procedure TDesktopTools.ArchiveScreenshot(Image:TBitmap; const Path:string);
var Target:string; G:TGUID;LibraryIndex:TRecordingLibrary;
begin
  Target:=Path;
  if Target='' then
  begin
    ForceDirectories(FConfig.ScreenshotDir); CreateGUID(G);
    Target:=IncludeTrailingPathDelimiter(FConfig.ScreenshotDir)+Tr('截图-')+FormatDateTime('yyyymmdd-hhnnss',Now)+'-'+Copy(GUIDToString(G),2,6)+'.png';
  end;
  SavePNG(Image,Target);
  if EnsureWorkspace then FWorkspace.MediaList.AddCompleted(Target,0,Image.Width,Image.Height)
  else begin
    LibraryIndex:=TRecordingLibrary.Create(ConfigFileName);
    try LibraryIndex.Add(Target,0,Image.Width,Image.Height);finally LibraryIndex.Free;end;
  end;
end;
procedure TDesktopTools.PresentOCRResult(UserInitiated:Boolean);
begin
  if FClosing or not Assigned(FOcrWindow)then Exit;
  // Async completion must not reopen a result the user dismissed or minimized.
  if not UserInitiated and(not FOcrWindow.Visible or(FOcrWindow.WindowState=wsMinimized))then Exit;
  if UserInitiated then
  begin
    if FOcrWindow.WindowState=wsMinimized then FOcrWindow.WindowState:=wsNormal;
    FOcrWindow.Show;
  end;
  // Screenshot editors/toolbars/masks are also topmost. Raising within that
  // group fixes occlusion without moving their owner or stealing external focus.
  SetWindowPos(FOcrWindow.Handle,HWND_TOPMOST,0,0,0,0,
    SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
  if UserInitiated then FOcrWindow.BringToFront;
end;
procedure TDesktopTools.CompleteOCRResult(const Text:string);
begin
  FOcrMemo.Text:=Text;
  PresentOCRResult(False);
end;
function TDesktopTools.OCRPending:Boolean;
begin Result:=Assigned(FOcrJob);end;
procedure TDesktopTools.StartOCR(Image:TBitmap);
var Target:TOCRCaptureTarget;
begin
  Target:=ScreenshotOCRTarget(Image);
  if Assigned(FOcrJob) then begin
    if Target.Window=0 then PresentOCRResult(True)
    else if(Target.Instance<>FOcrTarget.Instance)or(Target.Revision<>FOcrTarget.Revision)then begin
      FailScreenshotOCR(Target);Notify(Tr('正在识别另一张截图，请稍候。'));
    end;
    Exit;
  end;
  if not OcrComponentsReady then raise Exception.Create(Tr('请先到截屏设置点击“安装 / 修复组件”。'));
  if FOcrRuntime=nil then FOcrRuntime:=TNativeOCRRuntime.Create(ToolsRoot);
  FOcrTarget:=Target;
  FOcrJob:=TNativeOCRJob.Create(FOcrRuntime,Image);FOcrStarted:=GetTickCount64;
  if Target.Window=0 then begin
    FOcrMemo.Text:=Tr('正在使用 PP-OCR 提取文本，请稍候…');PresentOCRResult(True);
  end;
end;
procedure TDesktopTools.PollOCR;
var Data:TJSONData; O:TJSONObject;ResultText:string;Succeeded:Boolean;
begin
  if not Assigned(FOcrJob) then Exit;
  if not FOcrJob.Done then
  begin
    if GetTickCount64-FOcrStarted>120000 then begin
      FOcrJob.Cancel;FailScreenshotOCR(FOcrTarget);
      if FOcrTarget.Window=0 then CompleteOCRResult(Tr('识别超时，请重新尝试。'));
    end;
    Exit;
  end;
  Succeeded:=False;
  try
      Data:=GetJSON(FOcrJob.JSON);
      try
        if not(Data is TJSONObject)then raise Exception.Create(Tr('识别组件未生成结果。'));
        O:=TJSONObject(Data);
        if O.Get('ok',False) then
        begin
          ResultText:=O.Get('text','');
          Succeeded:=ResultText<>'';
          if ResultText='' then ResultText:=Tr('未识别到文本。可以重新截取更清晰的区域。');
          if FOcrTarget.Window<>0 then ApplyScreenshotOCR(FOcrTarget,O);
        end
        else ResultText:=Tr('识别失败：')+O.Get('error',Tr('未知错误'));
      finally Data.Free; end;
  except on E:Exception do begin Succeeded:=False;ResultText:=Tr('读取识别结果失败：')+NativeExceptionMessage(E);end;end;
  // Inline extraction must not overwrite text the user is editing in an
  // already-open result window, or raise that unrelated window on completion.
  if FOcrTarget.Window=0 then CompleteOCRResult(ResultText);
  if FailScreenshotOCR(FOcrTarget)and not Succeeded then Notify(ResultText);
  FreeAndNil(FOcrJob);
end;
procedure TDesktopTools.RecordVideo(Sender:TObject);
var R:TRect;
begin
  if FSelecting or FClosing then Exit;
  if FRecorder.Active then begin FRecorder.Stop;Exit;end;
  if Assigned(FRecordPicker) then
  begin if FRecordPicker.Visible then FRecordPicker.Start else FRecordPicker.ShowPicker; Exit; end;
  FSelecting:=True;
  try
    R:=InitialRecordingFrameRegion;FRecordPicker:=CreateRecordingPicker(R);
    FRecordPicker.OnStart:=@StartPickedRecord;FRecordPicker.OnRegionMoved:=@RecordRegionMoved; FRecordPicker.OnCancel:=@CancelPicker; FRecordPicker.OnAction:=@RegionAction; FRecordPicker.ShowPicker;
  except on E:Exception do Notify(Tr('录屏失败：')+NativeExceptionMessage(E)); end;
  FSelecting:=False;
end;
procedure TDesktopTools.LiveVideo(Sender:TObject);
var R:TRect;
begin
 if FSelecting or FClosing then Exit;
 if LivePublisherActive then begin StopLiveClicked(nil);Exit;end;
 if Assigned(FLivePicker)then begin FLivePicker.RestoreVisibility;SyncLiveUI(lpsPreparing,'');Exit;end;
 try
  R:=InitialLiveFrameRegion;if(R.Right<=R.Left)or(R.Bottom<=R.Top)then Exit;FLivePicker:=CreateLivePicker(R);
  FLivePicker.OnStart:=@StartPickedLive;FLivePicker.OnCancel:=@CancelPicker;FLivePicker.OnAction:=@RegionAction;
  FLivePicker.OnDrawingCapture:=@CaptureRegionForClipboard;FLivePicker.OnDrawingCompleted:=@SaveLiveDrawing;
  FLivePicker.ShowPicker;SyncLiveUI(lpsPreparing,'');
 except on E:Exception do begin RecordApplicationException('live-picker',E);SyncLiveUI(lpsFailed,NativeExceptionMessage(E));Notify(Tr('直播失败：')+NativeExceptionMessage(E));end;end;
end;
procedure TDesktopTools.ReselectLiveRegion;
var Selector:TScreenSelector;Image:TBitmap;R:TRect;
begin
 if FSelecting or LivePublisherActive or(FLivePicker=nil)then Exit;FSelecting:=True;FLivePicker.HidePicker;
 try
  Selector:=CreateRegionSelector(smLive);
  try if Selector.Execute(R,Image)=caRegion then FLivePicker.SetRegion(R);Image.Free;finally Selector.Free;end;
 finally FSelecting:=False;if FLivePicker<>nil then FLivePicker.ShowPicker;end;
end;
procedure TDesktopTools.StartPickedRecord(Sender:TObject; const Bounds:TRect);
begin
  if FRecorder.Active or FClosing then Exit;
  try
    if not MediaFoundationAvailable then raise Exception.Create(Tr('系统缺少 Media Foundation，请在 Windows 可选功能中安装媒体功能包。'));
    FRecordingBounds:=Bounds; FRecorder.Start(Bounds,FConfig);
    FRecordPicker.UpdateSession('00:00',Tr('暂停'),True,True);
  except on E:Exception do begin FRecordPicker.ShowPicker; Notify(Tr('录屏失败：')+NativeExceptionMessage(E)); end; end;
end;
procedure TDesktopTools.RecordRegionMoved(Sender:TObject;const Bounds:TRect);
begin
 if(Sender=FRecordPicker)and FRecorder.UpdateOrigin(Bounds.Left,Bounds.Top)then FRecordingBounds:=Bounds;
end;
procedure TDesktopTools.StartPickedLive(Sender:TObject; const Bounds:TRect);
begin
  if FLive.Active or FClosing then Exit;
  try
    if not MediaFoundationAvailable then raise Exception.Create(Tr('系统缺少 Media Foundation，请在 Windows 可选功能中安装媒体功能包。'));
    StartLive(Bounds);
  except on E:Exception do begin FLivePicker.ShowPicker;SyncLiveUI(lpsFailed,NativeExceptionMessage(E));Notify(Tr('直播失败：')+NativeExceptionMessage(E));end;end;
end;
procedure TDesktopTools.CancelPicker(Sender:TObject);
var Picker:TRegionPicker;
begin
  Picker:=TRegionPicker(Sender);
  if Picker=FRecordPicker then FRecordPicker:=nil;
  if Picker=FLivePicker then begin FLivePicker:=nil;FLiveReady:=False;FLiveURL:='';SyncLiveUI(lpsIdle,'');end;
  Picker.HidePicker; Picker.Release;
end;
procedure TDesktopTools.RegionAction(Sender:TObject; Command:TRegionCommand);
var Picker:TRegionPicker; IsLive:Boolean; Image:TBitmap; R:TRect; Path:UnicodeString;Selector:TScreenSelector;
begin
  Picker:=TRegionPicker(Sender); IsLive:=Picker=FLivePicker;
  case Command of
    rcPause:FRecorder.TogglePause;
    rcStop:if IsLive then StopLiveClicked(nil) else FRecorder.Stop;
    rcReselect:begin
      if IsLive then begin ReselectLiveRegion;Exit;end;
      if FSelecting or FRecorder.Active or Picker.Active or(Picker<>FRecordPicker)then Exit;
      FSelecting:=True;Picker.HidePicker;
      try
        Selector:=CreateRegionSelector(smRecording);
        try if Selector.Execute(R,Image)=caRegion then Picker.SetRegion(R);Image.Free;finally Selector.Free;end;
      finally FSelecting:=False;if FRecordPicker=Picker then Picker.ShowPicker;end;
    end;
    rcSnapshot:begin
      R:=Picker.Region; Image:=CaptureRectangle(R);
      if Image=nil then Exit;
      try
        if FConfig.SaveScreenshotHistory then ArchiveScreenshot(Image,'');
        EditScreenshotAt(Image,Types.Point(R.Left,R.Top),@ScreenshotCommand);
      finally Image.Free; end;
    end;
    rcCopyURL:CopyURL(nil);
    rcOutputFolder:begin
      ForceDirectories(FConfig.RecordDir); Path:=UTF8Decode(FConfig.RecordDir);
      ShellExecuteW(0,'open',PWideChar(Path),nil,nil,SW_SHOWNORMAL);
    end;
    rcFileList:ShowLibrary(nil);
    rcSettings:begin if not EnsureWorkspace then Exit;if IsLive then FWorkspace.SelectToolPage(4)else FWorkspace.SelectToolPage(3);FWorkspace.ShowRestored;WorkspacePageChanged(nil);end;
    rcCopyRegion:begin
      try
       Image:=CaptureRegionForClipboard(Picker.Region);
       if Image=nil then begin ReportCopy(False,Tr('图片尺寸无效或过大。'),Picker.Toolbar);Exit;end;
       try WriteScreenshotClipboard(Image);ReportCopy(True,'',Picker.Toolbar);finally Image.Free;end;
      except on E:Exception do ReportCopy(False,NativeExceptionMessage(E),Picker.Toolbar);end;
    end;
    rcHideWorkspace:begin if FWorkspace<>nil then FWorkspace.Hide;RegisterKeys;end;
  end;
end;
procedure TDesktopTools.ShowRecordings(Sender:TObject);
begin
  ShowLibrary(Sender);
end;
procedure TDesktopTools.ShowLibrary(Sender:TObject);
var Excluded:string;
begin
  if not EnsureWorkspace then Exit;
  Excluded:=''; if FRecorder.Active then Excluded:=FRecorder.OutputFile;
  FWorkspace.ShowFiles(mkRecording,FConfig.RecordDir,Excluded,''); FWorkspace.ShowRestored;
  WorkspacePageChanged(nil);
end;
procedure TDesktopTools.ShowSettings(Sender:TObject);
begin if not EnsureWorkspace then Exit;FWorkspace.SelectSettings; FWorkspace.ShowRestored; WorkspacePageChanged(nil); end;
function TDesktopTools.SettingsWorkspace:TClockSettingsForm;
begin if EnsureWorkspace then Result:=FWorkspace else Result:=nil;end;
function TDesktopTools.CreateWorkspace:TClockSettingsForm;
begin Result:=TClockSettingsForm.CreateSettings(nil,LoadConfig);end;
function TDesktopTools.EnsureWorkspace:Boolean;
var Created:TClockSettingsForm;
begin
  Result:=False;if FClosing then Exit;Result:=FWorkspace<>nil;if Result or FCreatingWorkspace then Exit;
  FCreatingWorkspace:=True;Created:=nil;
  try
  // A newly constructed settings form reads its key fields immediately.
  // Prepare the same stable address first, rather than generating its key
  // only after those controls have already captured an empty configuration.
  if not LivePublisherActive then CurrentLiveURL;
  Created:=CreateWorkspace;
  if FClosing then Exit;
  FWorkspace:=Created;Created:=nil;
  FWorkspace.OnApply:=@WorkspaceApplied; FWorkspace.OnCancel:=@WorkspaceCancelled;
  FWorkspace.OnLanguageChanged:=@WorkspaceLanguageChanged;
  FWorkspace.OnAdjust:=@WorkspaceAdjust; FWorkspace.OnPageChanged:=@WorkspacePageChanged;
  FWorkspace.OnHotkeyEditingChanged:=@WorkspaceHotkeyEditingChanged;FWorkspace.OnLiveCommand:=@WorkspaceLiveCommand;
  FWorkspace.OnClose:=@WorkspaceClosed;
  FWorkspace.OnHide:=@WorkspacePageChanged;SyncLiveUI(FLivePageState,FLiveStatusText);
  Result:=True;
  finally Created.Free;FCreatingWorkspace:=False;end;
end;
procedure TDesktopTools.WorkspaceApplied(Sender:TObject);
begin
  SaveConfig(FWorkspace.Value); SaveToolsConfig(FWorkspace.ToolsValue); Reload;
  if Assigned(FOnSettingsChanged) then FOnSettingsChanged(Self);
  WorkspacePageChanged(nil);
end;
procedure TDesktopTools.WorkspaceLanguageChanged(Sender:TObject;SourceLanguage:TAppLanguage);
begin
 // All services and cached forms stay alive. Only display text/fonts change.
 FLiveStatusText:=TrFrom(FLiveStatusText,SourceLanguage);
 if FRecordPicker<>nil then FRecordPicker.RefreshLanguage(SourceLanguage);
 if FLivePicker<>nil then FLivePicker.RefreshLanguage(SourceLanguage);
 Services.Clocks.RefreshLanguage(SourceLanguage);
 // Do not call a picker session/layout update here: a language refresh must
 // not reveal a toolbar that the user hid or that is temporarily suspended.
 if FWorkspace<>nil then FWorkspace.UpdateLiveState(FLivePageState,CurrentLiveURL,FLiveStatusText);
 if Assigned(FOnSettingsChanged)then FOnSettingsChanged(Self);
end;
procedure TDesktopTools.WorkspaceCancelled(Sender:TObject);
begin FWorkspace.Close; end;
procedure TDesktopTools.WorkspaceClosed(Sender:TObject; var CloseAction:TCloseAction);
begin
  // caFree is asynchronous in LCL. Hide immediately so a rapid reopen cannot
  // leave the old native taskbar window visible until Release is processed.
  TForm(Sender).Hide;
  FWorkspace:=nil;FHotkeyInputActive:=False;CloseAction:=caFree;
  if not FClosing then RegisterKeys;
end;
procedure TDesktopTools.WorkspacePageChanged(Sender:TObject);
var Excluded:string;
begin
  if FLivePicker<>nil then FLivePicker.DismissMenus;
  if FRecordPicker<>nil then FRecordPicker.DismissMenus;
  if FClosing then Exit;
  if FWorkspace<>nil then begin
    Excluded:='';if FRecorder.Active then Excluded:=FRecorder.OutputFile;
    FWorkspace.SetMediaContext(FConfig.RecordDir,Excluded);
  end;
  if(FWorkspace=nil)or not FWorkspace.Visible then begin SetHotkeyInputActive(False);Exit;end;
  SetHotkeyInputActive(FWorkspace.EditingHotkey);
end;
procedure TDesktopTools.WorkspaceHotkeyEditingChanged(Sender:TObject);
begin SetHotkeyInputActive((FWorkspace<>nil)and FWorkspace.EditingHotkey);end;
procedure TDesktopTools.WorkspaceAdjust(Sender:TObject);
begin
  ConfigureClock(nil);
end;
procedure TDesktopTools.ConfigureClock(Sender:TObject);
begin if not EnsureWorkspace then Exit;FWorkspace.SelectClock(Services.Clocks.Selected); FWorkspace.ShowRestored; WorkspacePageChanged(nil); end;
procedure TDesktopTools.ShowClocks(Sender:TObject);
begin ConfigureClock(Sender); end;
procedure TDesktopTools.AdjustClockLayout(Sender:TObject);
var I,J:Integer;
begin
  if Services.Clocks.Collection.Count=0 then begin ConfigureClock(Sender);Exit;end;
  I:=0;
  for J:=0 to Services.Clocks.Collection.Count-1 do
    if Services.Clocks.Collection.Item(J).Enabled then begin I:=J;Break;end;
  Services.Clocks.Adjust(Services.Clocks.Collection.Item(I));
end;
procedure TDesktopTools.WorkspaceLiveCommand(Sender:TObject;Command:TLivePageCommand);
var C:TDesktopToolsConfig;Status:string;
begin
 case Command of
  lpcPrepare:begin Reload;if Assigned(FOnSettingsChanged)then FOnSettingsChanged(Self);LiveVideo(Sender);end;
  lpcStop:StopLiveClicked(Sender);lpcCopy:CopyURL(Sender);
  lpcInterface:begin
   C:=LoadToolsConfig;FConfig.LiveAddress:=C.LiveAddress;FConfig.LiveAccessKey:=C.LiveAccessKey;FConfig.LivePort:=C.LivePort;GetLiveInterfaces(FLiveInterfaces);Status:=FLiveStatusText;
   if FLiveReady and(CurrentLiveURL='')then Status:=Tr('所选网络接口当前不可用，请选择其他接口');
   SyncLiveUI(FLivePageState,Status);
  end;
 end;
end;
procedure TDesktopTools.SyncLiveUI(State:TLivePageState;const Status:string);
var URL:string;
begin
 FLivePageState:=State;FLiveStatusText:=Status;
 URL:='';if(FLivePicker<>nil)or(FWorkspace<>nil)then URL:=CurrentLiveURL;
 if FLivePicker<>nil then FLivePicker.SetLiveURL(URL);
 if FWorkspace<>nil then FWorkspace.UpdateLiveState(State,URL,Status);
 SyncServiceLinks;
end;
procedure TDesktopTools.SyncServiceLinks(Force:Boolean);
var ShareURL,DesktopURL:string;Sharing,DesktopReady:Boolean;NowTick:QWord;
begin
 if FClosing then Exit;
 Sharing:=Services.Share.Running;DesktopReady:=FLiveReady and LivePublisherActive;NowTick:=GetTickCount64;
 // Background heartbeats must not enumerate NICs/DNS ten times a second.
 // Service shutdown is cheap to detect and clears both links immediately.
 if not Force and(NowTick<FNextServiceSync)and(Sharing=FServiceSharing)and(DesktopReady=FServiceDesktopReady)then Exit;
 FNextServiceSync:=NowTick+1000;FServiceSharing:=Sharing;FServiceDesktopReady:=DesktopReady;
 ShareURL:='';if Sharing then ShareURL:=Services.Share.URL;
 Sharing:=Sharing and(LiveURLAddress(ShareURL)<>'');if not Sharing then ShareURL:='';
 PublishShareLink(ShareURL,Sharing);
 DesktopURL:='';if DesktopReady then DesktopURL:=CurrentLiveURL;
 DesktopReady:=DesktopReady and(LiveURLAddress(DesktopURL)<>'');if not DesktopReady then DesktopURL:='';
 Services.Share.SetDesktopLink(DesktopURL,DesktopReady);
end;
function TDesktopTools.PreviewLiveURL:string;
var Config:TDesktopToolsConfig;
begin
 Result:='';if FClosing then Exit;
 Config:=LoadToolsConfig;
 // Address previews are read-only. An empty key intentionally publishes '/'.
 FConfig.LiveAddress:=Config.LiveAddress;FConfig.LiveAccessKey:=Config.LiveAccessKey;FConfig.LivePort:=Config.LivePort;
 Result:=LivePreviewURL(FLiveInterfaces,Config.LiveAddress,Config.LivePort,Config.LiveAccessKey);
end;
procedure TDesktopTools.StartLive(const Bounds:TRect);
var Config:TDesktopToolsConfig;
begin
 Config:=LoadToolsConfig;
 if not ValidLiveAccessKey(Config.LiveAccessKey)then raise EConvertError.Create(Tr('访问密钥最多 64 位，仅支持字母、数字或 - _ . ~；留空不设密码'));
 FConfig.LiveAddress:=Config.LiveAddress;FConfig.LiveAccessKey:=Config.LiveAccessKey;FConfig.LivePort:=Config.LivePort;
 FLiveReady:=False;FLiveURL:='';FLiveURLs.Clear;FLastLiveHeartbeat:='';GetLiveInterfaces(FLiveInterfaces);SyncLiveUI(lpsStarting,'');
 try StartLivePublisher(Bounds);except on E:Exception do begin SyncLiveUI(lpsFailed,NativeExceptionMessage(E));raise;end;end;
 SyncLiveUI(lpsStarting,'');
 if Assigned(FLivePicker)then FLivePicker.UpdateSession(Tr('正在启动'),'',False,True);
end;
procedure TDesktopTools.PollLive;
var State:Integer;O:TJSONObject;
begin
 State:=FLive.Poll;
 if State=0 then begin if FLivePageState in[lpsStarting,lpsRunning]then StopLiveClicked(nil);Exit;end;
 O:=FLive.Info;try ApplyLiveStatus(State,O,False);finally O.Free;end;
end;
procedure TDesktopTools.ApplyLiveStatus(State:Integer;Info:TJSONObject;Force:Boolean);
var A:TJSONData;I:Integer;Before,URL,Error,Status,Heartbeat:string;CandidateURLs:TStringList;NowTick:QWord;
begin
 if State<0 then begin Error:=Info.Get('error',Tr('未知错误'));StopLiveClicked(nil);SyncLiveUI(lpsFailed,Error);Notify(Tr('直播失败：')+Error);Exit;end;
 if State<>2 then Exit;
 Before:=FLiveURL;A:=Info.Find('urls');CandidateURLs:=TStringList.Create;
 try
  if A is TJSONArray then for I:=0 to TJSONArray(A).Count-1 do begin
   URL:=Trim(TJSONArray(A).Strings[I]);if LiveURLAddress(URL)<>''then CandidateURLs.Add(URL);
  end;
  Status:=Format(Tr('直播中 · %d / %d 人观看'),[Info.Get('viewers',0),Info.Get('maxViewers',10)]);
  Heartbeat:=CandidateURLs.Text+#1+Status+#1+IntToStr(Ord(LivePublisherActive));NowTick:=GetTickCount64;
  if not Force and(Heartbeat=FLastLiveHeartbeat)and(NowTick<FNextLiveHeartbeat)then begin SyncServiceLinks(False);Exit;end;
  FLastLiveHeartbeat:=Heartbeat;FNextLiveHeartbeat:=NowTick+1000;
  if CandidateURLs.Count>0 then FLiveURLs.Assign(CandidateURLs);
 finally CandidateURLs.Free;end;
 // A partial running status is not a new session or a stop event. Once ready,
 // keep its last valid address until a replacement arrives or Start/Stop/Fail
 // explicitly resets the session; polling must not disable an in-flight copy.
 if not LivePublisherActive then begin FLiveURL:='';FLiveURLs.Clear;end
 else FLiveURL:=ResolveLiveURL(FLiveURLs,FLiveInterfaces,FConfig.LiveAddress,Before);
 FLiveReady:=(FLiveURLs.Count>0)and LivePublisherActive;
 if FLiveReady and(CurrentLiveURL='')then Status:=Tr('所选网络接口当前不可用，请选择其他接口');
 if Assigned(FLivePicker)then FLivePicker.UpdateSession(Format(Tr('%d 人观看'),[Info.Get('viewers',0)]),'',FLiveReady,True);
 if FLiveReady then SyncLiveUI(lpsRunning,Status)else SyncLiveUI(lpsStarting,Tr('正在生成观看地址…'));
end;
procedure TDesktopTools.Poll;
var S:string; Seconds:QWord;LibraryIndex:TRecordingLibrary;SuspendCaptureInputs:Boolean;
begin
  SyncDrawingHotkeys;
  // The screenshot editor outlives the modal selector. Keep a live drawing
  // canvas from intercepting its mouse until the actual edit session finishes.
  SuspendCaptureInputs:=FSelecting or ScreenshotEditingActive;
  if(FRecordPicker<>nil)and(FRecordPicker.InputSuspended<>SuspendCaptureInputs)then
    FRecordPicker.InputSuspended:=SuspendCaptureInputs;
  if(FLivePicker<>nil)and(FLivePicker.InputSuspended<>SuspendCaptureInputs)then
    FLivePicker.InputSuspended:=SuspendCaptureInputs;
  // Native HWNDs can be recreated by DPI, style or language changes. Windows
  // releases registrations with the old owner; restore them at the next tick.
  if not FClosing and not FHotkeyInputActive and FOwner.HandleAllocated and(FRegisteredHotkeyOwner<>FOwner.Handle)then begin
    S:=RegisterKeys;if S<>''then Notify(S);
  end;
  FRecorder.Poll; Seconds:=FRecorder.ElapsedMS div 1000;
  case FRecorder.State of
    rsRecording:S:=Tr('● 录制中'); rsPaused:S:=Tr('已暂停'); rsPausing:S:=Tr('正在暂停…');
    rsStopping,rsFinishing:S:=Tr('正在保存…'); else S:=Tr('录屏');
  end;
  FRecordLabel.Caption:=S+' · '+Format('%.2d:%.2d',[Seconds div 60,Seconds mod 60]);
  if FRecorder.State=rsPaused then FPause.Caption:=Tr('继续') else FPause.Caption:=Tr('暂停');
  FPause.Enabled:=FRecorder.State in [rsRecording,rsPaused];
  FStop.Enabled:=FRecorder.State in [rsRecording,rsPausing,rsPaused];
  if not FClosing and Assigned(FRecordPicker)and FRecorder.Active then
    FRecordPicker.UpdateSession(S+' '+Format('%.2d:%.2d',[Seconds div 60,Seconds mod 60]),FPause.Caption,FPause.Enabled,FStop.Enabled);
  if FRecorder.State<>FPreviousState then
  begin
    if FRecorder.State=rsIdle then
    begin
      FRecordBar.Hide; FreeAndNil(FRecordFrame); Notify(Tr('录屏已保存：')+FRecorder.OutputFile);
      if Assigned(FRecordPicker) then FRecordPicker.HidePicker;
      if EnsureWorkspace then try
        FWorkspace.MediaList.AddCompleted(FRecorder.OutputFile,FRecorder.ElapsedMS,FRecordingBounds.Right-FRecordingBounds.Left,FRecordingBounds.Bottom-FRecordingBounds.Top);
        if not FClosing then
        begin
          FWorkspace.ShowFiles(mkRecording,FConfig.RecordDir,'',FRecorder.OutputFile); FWorkspace.ShowRestored;
          WorkspacePageChanged(nil);
        end;
      except on E:Exception do Notify(Tr('录像已保存，但列表更新失败：')+NativeExceptionMessage(E));end
      else begin
        LibraryIndex:=TRecordingLibrary.Create(ConfigFileName);
        try LibraryIndex.Add(FRecorder.OutputFile,FRecorder.ElapsedMS,FRecordingBounds.Right-FRecordingBounds.Left,FRecordingBounds.Bottom-FRecordingBounds.Top);finally LibraryIndex.Free;end;
      end;
    end;
    if FRecorder.State=rsError then
    begin FRecordBar.Hide; FreeAndNil(FRecordFrame); if Assigned(FRecordPicker) then FRecordPicker.ShowPicker; Notify(FRecorder.ErrorText); end;
    FPreviousState:=FRecorder.State;
  end;
  PollOCR; PollLive;SyncServiceLinks(False);
end;
procedure TDesktopTools.PauseClicked(Sender:TObject);
begin FRecorder.TogglePause; end;
procedure TDesktopTools.StopClicked(Sender:TObject);
begin FRecorder.Stop; end;
procedure TDesktopTools.StopLiveClicked(Sender:TObject);
begin
 if(FLivePicker<>nil)and(FLivePicker.Overlay<>nil)and FLivePicker.Overlay.FrozenActive then FLivePicker.ExitDrawing;
 StopLivePublisher;FLiveReady:=False;FLiveURL:='';FLiveURLs.Clear;FreeAndNil(FLiveFrame);
 if Assigned(FLivePicker)and not FClosing then FLivePicker.ShowPicker;
 SyncLiveUI(lpsIdle,'');
end;
function TDesktopTools.CurrentLiveURL:string;
begin
 Result:='';if FClosing then Exit;GetLiveInterfaces(FLiveInterfaces);
 if LivePublisherActive then begin
  if FLiveReady then Result:=ResolveLiveURL(FLiveURLs,FLiveInterfaces,FConfig.LiveAddress,FLiveURL);
 end else Result:=PreviewLiveURL;
end;
function TDesktopTools.CopyLiveURL:Boolean;
var URL,Error:string;I:Integer;
begin
 Result:=False;URL:=CurrentLiveURL;
 if URL=''then begin
  if LivePublisherActive then Error:=Tr('直播观看地址尚未就绪，请在直播启动后重试')
  else Error:=Tr('所选网络接口当前不可用，请选择其他接口');
  if FWorkspace<>nil then FWorkspace.ReportLiveCopyResult(False,Error);
  ReportCopy(False,Error);Notify(Tr('复制失败：')+Error);Exit;
 end;
 Error:='';
 for I:=1 to 4 do begin
  try WriteLiveClipboard(URL);Result:=True;
  except on E:Exception do Error:=NativeExceptionMessage(E);end;
  if Result then Break;if I<4 then Sleep(20);
 end;
 if Result then begin
  SyncLiveUI(FLivePageState,FLiveStatusText);
  if FWorkspace<>nil then FWorkspace.ReportLiveCopyResult(True);
  ReportCopy(True);
 end else begin
  if FWorkspace<>nil then FWorkspace.ReportLiveCopyResult(False,Error);
  ReportCopy(False,Error);
  Notify(Tr('复制失败：')+Error);
 end;
end;
procedure TDesktopTools.CopyURL(Sender:TObject);
begin CopyLiveURL;end;
procedure TDesktopTools.CopyText(Sender:TObject);
begin
 try WriteLiveClipboard(FOcrMemo.Text);ReportCopy(True,'',FOcrWindow);
 except on E:Exception do ReportCopy(False,NativeExceptionMessage(E),FOcrWindow);end;
end;
procedure TDesktopTools.MoveBar(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var Form:TCustomForm;
begin
  if Button<>mbLeft then Exit; Form:=GetParentForm(TControl(Sender));
  SetCaptureControl(nil); Windows.ReleaseCapture; SendMessage(Form.Handle,WM_NCLBUTTONDOWN,HTCAPTION,0);
end;
procedure TDesktopTools.CloseBar(Sender:TObject; var Action:TCloseAction);
begin Action:=caHide; end;
procedure TDesktopTools.PrepareQuit;
begin
  FClosing:=True; if Assigned(FRecordPicker) then FRecordPicker.HidePicker;
  if Assigned(FLivePicker) then FLivePicker.HidePicker; FRecorder.Stop; StopLiveClicked(nil);
end;
function TDesktopTools.BusySaving:Boolean;
begin Result:=FRecorder.Active; end;
end.
