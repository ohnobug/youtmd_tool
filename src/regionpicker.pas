Unit RegionPicker;
{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Types,Math,Windows,Forms,Controls,Graphics,StdCtrls,Menus,Dialogs,ExtCtrls,LMessages,LCLType,LCLProc,CaptureIcons,
RecordOverlay;

Type
  TRegionCommand = (rcPause,rcStop,rcReselect,rcSnapshot,rcCopyURL,rcOutputFolder,rcFileList,rcSettings,rcCopyRegion,
                    rcHideWorkspace);
  TRegionActionEvent = Procedure (Sender:TObject;Command:TRegionCommand) Of object;
  TRegionStartEvent = Procedure (Sender:TObject;Const Bounds:TRect) Of object;
  TDrawingCaptureEvent=function(const Bounds:TRect):TBitmap of object;
  TDrawingCompletedEvent=procedure(Image:TBitmap)of object;
  TRegionPicker = Class(TForm)
    Private
      FRegion,FOriginal: TRect;
      FDown: TPoint;
      FHit: Integer;
      FDragging: Boolean;
      FHeader,FGrip: TForm;
      FSize: TLabel;
      FStartButton,FCancelButton,FStopButton,FMenuButton,FRegionButton,FPresetButton,FAlphaButton,FFullButton,
      FShotButton,FDrawButton,FLiveCopyButton,FLiveAutoHideButton: TCaptureIconButton;
      FMenu,FSizeMenu,FAlphaMenu: TPopupMenu;
      FCanvasMenu:TForm;
      FStartItem,FStopItem,FResizeItem,FTopItem,FSizeItem,FShowItem,FHideItem,FDelayItem,FAdjustItem: TMenuItem;
      FActive,FIsLive,FPaused,FHeaderHidden,FHideWorkspace,FStartRequested,FOffscreenPreview: Boolean;
      FGeometryUpdating,FInputSuspended,FRefreshingLanguage,FLiveOrderUpdating:Boolean;
      FLiveAutoHide,FLiveToolbarCollapsed,FLiveButtonHeld,FSessionVisible,FLiveRunning:Boolean;
      FLiveLastInside,FLiveSuppressButtonsUntil:QWord;
      FLiveAutoHideTimer:TTimer;
      FRecordRevealTimer:TTimer;
      FLiveURL:string;
      FStartCaption,FStatus: string;
      FOpacity,FDelay,FDPI: Integer;
      FRatio: Double;
      FCountdown: QWord;
      FCountdownTimer: TTimer;
      FOverlay: TRecordOverlay;
      FOnAction: TRegionActionEvent;
      FOnStart: TRegionStartEvent;
      FOnRegionMoved:TRegionStartEvent;
      FOnCancel: TNotifyEvent;
      FOnDrawingCapture:TDrawingCaptureEvent;
      FOnDrawingCompleted:TDrawingCompletedEvent;
      procedure FinishFrozenDrawing(Sender:TObject);
      procedure SetInputSuspended(Value:Boolean);
      function ConsumeDrawingEscape(var Key:Word):Boolean;
      Procedure PaintFrame(Sender:TObject);
      Procedure PointerDown(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
      Procedure PointerMove(Sender:TObject;Shift:TShiftState;X,Y:Integer);
      Procedure PointerUp(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
      Procedure StartClicked(Sender:TObject);
      Procedure PauseClicked(Sender:TObject);
      Procedure CancelClicked(Sender:TObject);
      Procedure KeyPressed(Sender:TObject;Var Key:Word;Shift:TShiftState);
      Function GripAt(X,Y:Integer): Integer;
      Procedure BuildMenu;
      Procedure MenuClicked(Sender:TObject);
      Procedure OpenMenu(Sender:TObject);
      procedure ContextMenu(Sender:TObject;MousePos:TPoint;var Handled:Boolean);
      Procedure PrepareMenu(Sender:TObject);
      procedure SyncShortcuts;
      Procedure LayoutBar;
      procedure LayoutLiveBar;
      procedure SetLiveAutoHide(Value:Boolean);
      procedure SetRecordToolbarHidden(Value:Boolean);
      procedure RecordToolbarRevealTick(Sender:TObject);
      procedure SetLiveToolbarCollapsed(Value:Boolean);
      procedure LiveAutoHideClicked(Sender:TObject);
      procedure LiveAutoHideTick(Sender:TObject);
      procedure SuppressLiveButtons;
      function LiveButtonAllowed:Boolean;
      Procedure ExecuteStart;
      Procedure CountdownTick(Sender:TObject);
      Procedure Action(Command:TRegionCommand);
      Procedure ToggleDraw;
      Procedure SavePreferences;
      procedure CopyLiveClicked(Sender:TObject);
      Procedure ApplyOpacity;
      Function D(Value:Integer): Integer;
      Function StateName: string;
    Protected
      procedure CreateWnd;override;
      procedure DoSendShowHideToInterface;override;
      procedure SetVisible(Value:Boolean);override;
      function PointerPosition:TPoint;virtual;
      function PointerButtonsDown:Boolean;virtual;
      function InteractionTick:QWord;virtual;
      procedure CheckLiveAutoHide;
      procedure CheckRecordToolbarReveal;
      function DesktopArea:TRect;virtual;
      procedure CapturePointer(Value:Boolean);virtual;
      function CreateDrawingOverlay:TRecordOverlay;virtual;
      function IsShortCut(var Message:TLMKey):Boolean;override;
      Procedure WndProc(Var Message:TLMessage);
      override;
    Public
      constructor CreatePicker(Const Bounds:TRect;Const StartCaption:String;OffscreenPreview:Boolean=False);
      destructor Destroy;
      override;
      Procedure SetRegion(Const Bounds:TRect);
      Procedure ShowPicker;
      Procedure HidePicker;
      procedure RestoreVisibility;
      procedure RaiseForCapture;
      procedure EnsureLiveWindowOrder(ForceOrder:Boolean=False);
      procedure DismissMenus;
      procedure DrawingShortcut;
      procedure ExitDrawing;
      procedure SetLiveURL(const URL:string);
      Procedure Start;
      Procedure UpdateSession(Const StatusText,ActionCaption:String;ActionEnabled,StopEnabled:Boolean);
      procedure RefreshLanguage(SourceLanguage:TAppLanguage);
      property Active: Boolean read FActive;
      property LiveAutoHide:Boolean read FLiveAutoHide write SetLiveAutoHide;
      property LiveToolbarCollapsed:Boolean read FLiveToolbarCollapsed;
      property InputSuspended:Boolean read FInputSuspended write SetInputSuspended;
      property OnAction: TRegionActionEvent read FOnAction write FOnAction;
      property OnDrawingCapture:TDrawingCaptureEvent read FOnDrawingCapture write FOnDrawingCapture;
      property OnDrawingCompleted:TDrawingCompletedEvent read FOnDrawingCompleted write FOnDrawingCompleted;
      property Region: TRect read FRegion;
      property OnStart: TRegionStartEvent read FOnStart write FOnStart;
      property OnRegionMoved:TRegionStartEvent read FOnRegionMoved write FOnRegionMoved;
      property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
      property Toolbar: TForm read FHeader;
      property ResizeGrip:TForm read FGrip;
      property Overlay: TRecordOverlay read FOverlay;
      property MenuCanvas:TForm read FCanvasMenu;
      procedure PaintMenuShadow(Target:TCanvas);
  End;
Function AdjustRegion(Const Original,Desktop:TRect;Grip,DX,DY:Integer): TRect;
function FitFrameToArea(const Saved,Area:TRect;DefaultWidth,DefaultHeight:Integer):TRect;
function InitialLiveFrameRegion:TRect;
function InitialRecordingFrameRegion:TRect;

Implementation

Uses DesktopHost,V16Storage,fpjson,MultiMon,ActionShortcuts,I18nUI;
type
  TLiveToolbarButton=class(TCaptureIconButton)
  private
    FPicker:TRegionPicker;
    FPressed,FMoved:Boolean;
    FDownAt:TPoint;
    procedure TrackPointer;
  protected
    procedure MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
    procedure MouseMove(Shift:TShiftState;X,Y:Integer);override;
    procedure MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
  public
    procedure Click;override;
  end;
  TRegionAccessory=class(TForm)
  protected procedure CreateWnd;override;
    procedure DoSendShowHideToInterface;override;
    procedure WndProc(var M:TLMessage);override;
    function IsShortCut(var Message:TLMKey):Boolean;override;
  end;
  TRecordingMenuWindow=class(TForm)
  private
    FRoot:TMenuItem;FItems:array of TMenuItem;FHot,FDPI,FScroll:Integer;
    FParentPopup,FChild:TRecordingMenuWindow;FWatch:TTimer;FOwnerBar,FShadow:HWND;FWasDown,FPreview,FListening:Boolean;
    FShadowDC:HDC;FShadowBitmap,FShadowOld:HBITMAP;
    procedure BuildShadow;procedure ShowShadow;
    function D(V:Integer):Integer;
    function RowTop(Index:Integer):Integer;
    function RowHeight(Index:Integer):Integer;
    procedure Watch(Sender:TObject);
    procedure UserInput(Sender:TObject;Msg:Cardinal);
    procedure CloseTree;
    function Hit(X,Y:Integer):Integer;
    procedure Select(Index:Integer);
    function ContainsPoint(P:TPoint):Boolean;
    function OwnsFocus(Wnd:HWND):Boolean;
    function OwnerTriggerAt(P:TPoint):Boolean;
  protected
    procedure CreateParams(var Params:TCreateParams);override;
    procedure WndProc(var M:TLMessage);override;
    procedure Paint;override;
    procedure MouseMove(Shift:TShiftState;X,Y:Integer);override;
    procedure MouseLeave;override;
    procedure MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
    procedure KeyDown(var Key:Word;Shift:TShiftState);override;
    function DoMouseWheel(Shift:TShiftState;WheelDelta:Integer;MousePos:TPoint):Boolean;override;
  public
    constructor CreatePopup;
    destructor Destroy;override;
    procedure OpenAt(Root:TMenuItem;X,Y,LogicalWidth,DPI:Integer;OwnerBar:HWND;Preview:Boolean=False);
    procedure CloseAll;
    procedure PaintShadow(Target:TCanvas);
    property Root:TMenuItem read FRoot;
  end;

Const FrameMargin = 2;
  // The floating toolbar must never enlarge the user's selected HWND/ROI.
  // These limits match the recorder's actual capture-size validation.
  MinimumWidth = 2;
  MinimumHeight = 2;
Function SetCaptureAffinity(Wnd:HWND;Affinity:DWORD): BOOL;
stdcall;
external 'user32.dll' name 'SetWindowDisplayAffinity';
Function MonitorDPI(M:HMONITOR;Kind:Integer;out X,Y:UINT): HRESULT;
stdcall;
external 'shcore.dll' name 'GetDpiForMonitor';
function InstallWindowSubclass(W:HWND;Callback:Pointer;ID,Data:PtrUInt):BOOL;stdcall;
external 'comctl32.dll' name 'SetWindowSubclass';
function RemoveWindowSubclass(W:HWND;Callback:Pointer;ID:PtrUInt):BOOL;stdcall;
external 'comctl32.dll' name 'RemoveWindowSubclass';
function DefaultSubclassProc(W:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
external 'comctl32.dll' name 'DefSubclassProc';
function LiveSurfaceProc(W:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM;ID,Data:PtrUInt):LRESULT;stdcall;
var Surface:TForm;Picker:TRegionPicker;
begin
 Surface:=TForm(Pointer(Data));Picker:=nil;
 if Surface is TRegionPicker then Picker:=TRegionPicker(Surface)
 else if Surface.PopupParent is TRegionPicker then Picker:=TRegionPicker(Surface.PopupParent);
 if(Picker<>nil)and Picker.FSessionVisible and
   not(csDestroying in Picker.ComponentState)and(Msg=WM_SYSCOMMAND)and
   ((WP and $fff0)=SC_MINIMIZE)then Exit(0);
 // The Win32 LCL always delegates WM_SYSCOMMAND to DefWindowProc even when
 // the LCL WndProc consumed it. Intercept the native command before that path.
 if Msg=WM_NCDESTROY then RemoveWindowSubclass(W,@LiveSurfaceProc,ID);
 Result:=DefaultSubclassProc(W,Msg,WP,LP);
 if(Picker<>nil)and(Msg=WM_SIZE)and(WP=SIZE_MINIMIZED)then Picker.EnsureLiveWindowOrder;
end;
procedure TRegionPicker.CreateWnd;
begin
 inherited CreateWnd;
 // Capture outlines are independent top-level tools, never owned by settings
 // or LCL's application proxy. Accessories remain owned by this outline.
 SetWindowLongPtrW(Handle,GWL_EXSTYLE,(GetWindowLongPtrW(Handle,GWL_EXSTYLE)or WS_EX_TOOLWINDOW)and not WS_EX_APPWINDOW);
 SetWindowLongPtrW(Handle,GWLP_HWNDPARENT,0);
 SetPropW(Handle,'OffWorkCountdown.CaptureHelper',1);
 InstallWindowSubclass(Handle,@LiveSurfaceProc,1,PtrUInt(Self));
end;
procedure TRegionAccessory.CreateWnd;
begin
 inherited CreateWnd;
 if PopupParent is TRegionPicker then
  InstallWindowSubclass(Handle,@LiveSurfaceProc,1,PtrUInt(Self));
end;
procedure LiveShowHide(Surface:TForm;var Flags:TWinControlFlags);
var NewVisible:Boolean;
begin
 // Mirror LCL's handle visibility cache, replacing its activating
 // SW_SHOWNORMAL with the Win32 no-activation show operation for capture UI.
 NewVisible:=Surface.HandleObjectShouldBeVisible;
 if NewVisible=(wcfHandleVisible in Flags)then Exit;
 if NewVisible then Include(Flags,wcfHandleVisible)else Exclude(Flags,wcfHandleVisible);
 if NewVisible then ShowWindow(Surface.Handle,SW_SHOWNOACTIVATE)
 else ShowWindow(Surface.Handle,SW_HIDE);
end;
procedure TRegionPicker.DoSendShowHideToInterface;
begin
 LiveShowHide(Self,FWinControlFlags);
end;
procedure TRegionAccessory.DoSendShowHideToInterface;
begin
 if PopupParent is TRegionPicker then
  LiveShowHide(Self,FWinControlFlags)
 else inherited;
end;
Function VirtualDesktop: TRect;
Begin
  Result := Types.Rect(GetSystemMetrics(SM_XVIRTUALSCREEN),GetSystemMetrics(SM_YVIRTUALSCREEN),0,0);
  Result.Right := Result.Left+GetSystemMetrics(SM_CXVIRTUALSCREEN);
  Result.Bottom := Result.Top+GetSystemMetrics(SM_CYVIRTUALSCREEN);
End;
procedure ShowLiveSurface(Surface:TForm);
var Style:PtrInt;WasEnabled:Boolean;
begin
 WasEnabled:=Surface.Enabled;Surface.Enabled:=False;
 Style:=GetWindowLongPtr(Surface.Handle,GWL_EXSTYLE);
 SetWindowLongPtr(Surface.Handle,GWL_EXSTYLE,Style or WS_EX_NOACTIVATE);
 try
  Surface.Visible:=True;
  ShowWindow(Surface.Handle,SW_SHOWNOACTIVATE);
 finally SetWindowLongPtr(Surface.Handle,GWL_EXSTYLE,Style);Surface.Enabled:=WasEnabled;end;
end;
procedure TLiveToolbarButton.TrackPointer;
var P:TPoint;
begin
 if not FPressed then Exit;P:=FPicker.PointerPosition;
 if(Abs(P.X-FDownAt.X)>=Max(4,GetSystemMetrics(SM_CXDRAG)))or
   (Abs(P.Y-FDownAt.Y)>=Max(4,GetSystemMetrics(SM_CYDRAG)))then FMoved:=True;
 if FMoved then FPicker.SuppressLiveButtons;
end;
procedure TLiveToolbarButton.MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
begin
 if Button=mbLeft then begin
  FPressed:=True;FMoved:=False;FDownAt:=FPicker.PointerPosition;
  FPicker.FLiveButtonHeld:=True;FPicker.FLiveLastInside:=FPicker.InteractionTick;
  if not FPicker.FDragging then FPicker.FLiveSuppressButtonsUntil:=0;
 end;
 inherited MouseDown(Button,Shift,X,Y);
end;
procedure TLiveToolbarButton.MouseMove(Shift:TShiftState;X,Y:Integer);
begin TrackPointer;inherited MouseMove(Shift,X,Y);end;
procedure TLiveToolbarButton.MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
begin
 if Button=mbLeft then begin
  TrackPointer;if FMoved then FPicker.SuppressLiveButtons;
  FPressed:=False;FPicker.FLiveButtonHeld:=False;FPicker.FLiveLastInside:=FPicker.InteractionTick;
  if Self=FPicker.FLiveAutoHideButton then Down:=FPicker.FLiveAutoHide;
 end;
 inherited MouseUp(Button,Shift,X,Y);
end;
procedure TLiveToolbarButton.Click;
begin if(FPicker<>nil)and not FPicker.LiveButtonAllowed then Exit;inherited Click;end;
procedure TRegionAccessory.WndProc(var M:TLMessage);
begin
  if(PopupParent is TRegionPicker)and
    TRegionPicker(PopupParent).FSessionVisible and(M.Msg=WM_SYSCOMMAND)and
    ((M.WParam and $fff0)=SC_MINIMIZE)then begin M.Result:=0;Exit;end;
  if(M.Msg=WM_CANCELMODE)or(M.Msg=WM_CAPTURECHANGED)then
    if(PopupParent is TRegionPicker)and TRegionPicker(PopupParent).FIsLive then
      TRegionPicker(PopupParent).FLiveButtonHeld:=False;
  if(M.Msg=WM_NCHITTEST)and(PopupParent is TRegionPicker)and TRegionPicker(PopupParent).InputSuspended then begin M.Result:=HTTRANSPARENT;Exit;end;
  { All surfaces share the ROI's physical coordinates; independently accepting
    popup WM_DPICHANGED bounds would move the toolbar away from its frame. }
  if M.Msg=$02E0 then begin M.Result:=0;Exit;end;
  inherited WndProc(M);
  if(PopupParent is TRegionPicker)and(M.Msg=WM_SIZE)and(M.WParam=SIZE_MINIMIZED)then
    TRegionPicker(PopupParent).EnsureLiveWindowOrder;
end;
function TRegionAccessory.IsShortCut(var Message:TLMKey):Boolean;
begin
 if PopupParent is TRegionPicker then begin
  TRegionPicker(PopupParent).SyncShortcuts;
  if TRegionPicker(PopupParent).InputSuspended then Exit(False);
  if TRegionPicker(PopupParent).ConsumeDrawingEscape(Message.CharCode)then Exit(True);
 end;
 Result:=inherited IsShortCut(Message);
end;
function FitFrameToArea(const Saved,Area:TRect;DefaultWidth,DefaultHeight:Integer):TRect;
var W,H,L,T:Integer;
begin
 W:=Saved.Right-Saved.Left;H:=Saved.Bottom-Saved.Top;L:=Saved.Left;T:=Saved.Top;
 if(W<MinimumWidth)or(H<MinimumHeight)then begin
  W:=DefaultWidth;H:=DefaultHeight;L:=Area.Left+(Area.Right-Area.Left-W)div 2;T:=Area.Top+(Area.Bottom-Area.Top-H)div 2;
 end;
 W:=EnsureRange(W,Min(MinimumWidth,Area.Right-Area.Left),Max(1,Area.Right-Area.Left));
 H:=EnsureRange(H,Min(MinimumHeight,Area.Bottom-Area.Top),Max(1,Area.Bottom-Area.Top));
 L:=EnsureRange(L,Area.Left,Area.Right-W);T:=EnsureRange(T,Area.Top,Area.Bottom-H);
 Result:=Types.Rect(L,T,L+W,T+H);
end;
function InitialFrameRegion(const State:string):TRect;
var O:TJSONObject;P:TPoint;Area,Saved:TRect;W,H:Integer;
begin
 O:=LoadState(State);
 try
  W:=O.Get('width',0);H:=O.Get('height',0);
  Saved:=Types.Rect(EnsureRange(O.Get('left',0),-1000000,1000000),EnsureRange(O.Get('top',0),-1000000,1000000),0,0);
  Saved.Right:=Saved.Left+EnsureRange(W,0,32768);Saved.Bottom:=Saved.Top+EnsureRange(H,0,32768);
  if(W>=MinimumWidth)and(H>=MinimumHeight)then Area:=Screen.MonitorFromRect(Saved).WorkareaRect
  else begin GetCursorPos(P);Area:=WorkAreaAt(P);end;
  Result:=FitFrameToArea(Saved,Area,640,360);
 finally O.Free;end;
end;
function InitialLiveFrameRegion:TRect;
begin Result:=InitialFrameRegion('live-frame');end;
function InitialRecordingFrameRegion:TRect;
begin Result:=InitialFrameRegion('recording-frame');end;
Function AdjustRegion(Const Original,Desktop:TRect;Grip,DX,DY:Integer): TRect;

Var W,H: Integer;
Begin
  Result := Original;
  W := Min(MinimumWidth,Desktop.Right-Desktop.Left);
  H := Min(MinimumHeight,Desktop.Bottom-Desktop.Top);
  If Grip=9 Then
    Begin
      DX := EnsureRange(DX,Desktop.Left-Result.Left,Desktop.Right-Result.Right);
      DY := EnsureRange(DY,Desktop.Top-Result.Top,Desktop.Bottom-Result.Bottom);
      Types.OffsetRect(Result,DX,DY);
      Exit;
    End;
  If Grip In[1,4,8]Then Result.Left := EnsureRange(Original.Left+DX,Desktop.Left,Original.Right-W);
  If Grip In[2,3,6]Then Result.Right := EnsureRange(Original.Right+DX,Original.Left+W,Desktop.Right);
  If Grip In[1,2,5]Then Result.Top := EnsureRange(Original.Top+DY,Desktop.Top,Original.Bottom-H);
  If Grip In[3,4,7]Then Result.Bottom := EnsureRange(Original.Bottom+DY,Original.Top+H,Desktop.Bottom);
End;
Function TRegionPicker.D(Value:Integer): Integer;
Begin
  Result := MulDiv(Value,FDPI,96);
End;
Function TRegionPicker.StateName: string;
Begin
  If FIsLive Then Result := 'live-frame'
  Else Result := 'recording-frame';
End;
constructor TRegionPicker.CreatePicker(Const Bounds:TRect;Const StartCaption:String;OffscreenPreview:Boolean);

Var O: TJSONObject;
Function Icon(Kind,Tag:Integer;Const Hint:String;Handler:TNotifyEvent): TCaptureIconButton;
Begin
  if FIsLive then begin Result:=TLiveToolbarButton.Create(FHeader);TLiveToolbarButton(Result).FPicker:=Self;end
  else Result := TCaptureIconButton.Create(FHeader);
  Result.Parent := FHeader;
  Result.Kind := Kind;
  Result.Tag := Tag;
  Result.BaseColor := $362c23;
  Result.RecordingStyle:=True;
  Result.Hint := Hint;
  Result.ShowHint := True;
  Result.OnClick := Handler;
End;
Begin
  inherited CreateNew(Nil);
  Caption := Tr('区域框');
  BorderStyle := bsNone;
  FormStyle := fsSystemStayOnTop;
  PopupMode:=pmExplicit;PopupParent:=nil;
  ShowInTaskbar := stNever;
  Position := poDesigned;
  Scaled := False;
  KeyPreview := True;
  FStartCaption := Tr(StartCaption);
  // Keep the established raw constructor marker working in every locale;
  // translated display text never becomes a persisted mode identifier.
  FIsLive := (StartCaption='开始推流')or(StartCaption=Tr('开始推流'));
  FDPI := 96;
  FOpacity := 100;
  FOffscreenPreview := OffscreenPreview;
  O := LoadState(StateName);
  Try
    FOpacity := EnsureRange(O.Get('opacity',100),10,100);
    FDelay := EnsureRange(O.Get('delay',0),0,10);
    FHideWorkspace := O.Get('hideWorkspace',False);
    FLiveAutoHide:=FIsLive and O.Get('autoHideToolbar',False);
    FRatio := O.Get('ratio',0.0);
    // Legacy topmost=false cannot make an active capture outline disappear.
  Finally
    O.Free;
End;
OnPaint := @PaintFrame;
OnMouseDown := @PointerDown;
OnMouseMove := @PointerMove;
OnMouseUp := @PointerUp;
OnKeyDown := @KeyPressed;
FHeader := TRegionAccessory.CreateNew(Nil);
FHeader.BorderStyle := bsNone;
FHeader.FormStyle := FormStyle;
FHeader.ShowInTaskbar := stNever;
FHeader.Position := poDesigned;
FHeader.Scaled := False;
FHeader.PopupMode := pmExplicit;
FHeader.PopupParent := Self;
FHeader.Color := $362c23;
FHeader.Font.Name := 'Microsoft YaHei UI';
FHeader.Font.Color := $f4ede7;
FHeader.Font.Size := 9;
FHeader.KeyPreview := True;
FHeader.OnKeyDown := @KeyPressed;
FHeader.OnMouseDown := @PointerDown;
FGrip:=TRegionAccessory.CreateNew(nil);FGrip.BorderStyle:=bsNone;FGrip.ShowInTaskbar:=stNever;FGrip.FormStyle:=FormStyle;FGrip.Position:=poDesigned;FGrip.Scaled:=False;FGrip.PopupMode:=pmExplicit;FGrip.PopupParent:=Self;FGrip.KeyPreview:=True;FGrip.OnKeyDown:=@KeyPressed;FGrip.Color:=$9e7447;FGrip.Cursor:=crSizeNWSE;FGrip.OnMouseDown:=@PointerDown;FGrip.OnMouseMove:=@PointerMove;FGrip.OnMouseUp:=@PointerUp;
FMenuButton := Icon(17,0,Tr('菜单'),@OpenMenu);
FRegionButton := Icon(18,10,Tr('重新选择区域'),@MenuClicked);
FPresetButton := Icon(19,1,Tr('尺寸'),@OpenMenu);
FAlphaButton := Icon(20,2,Tr('工具条不透明度'),@OpenMenu);
FFullButton := Icon(-1,30,Tr('全屏幕'),@MenuClicked);
FFullButton.TextButton := True;
FFullButton.Caption := Tr('全屏幕');
FSize := TLabel.Create(FHeader);
FSize.Parent := FHeader;
FSize.AutoSize := False;
FSize.ShowHint := True;
FSize.OnMouseDown := @PointerDown;
FSize.Cursor := crSizeAll;
FStartButton := Icon(11,0,Tr('开始 / 停止'),@StartClicked);
FStartButton.TextButton := True;
FStartButton.GlyphInk := $504cf0;
FStartButton.Caption := 'REC';
If FIsLive Then FStartButton.Caption := Tr('开始推流');
FStopButton := Icon(21,0,Tr('暂停 / 继续'),@PauseClicked);
FLiveCopyButton:=Icon(-1,20,Tr('复制直播地址'),@CopyLiveClicked);FLiveCopyButton.TextButton:=True;FLiveCopyButton.Caption:=Tr('复制直播地址');FLiveCopyButton.Enabled:=False;FLiveCopyButton.Visible:=FIsLive;
if FIsLive then begin
 FLiveAutoHideButton:=Icon(25,35,Tr('自动隐藏工具条'),@LiveAutoHideClicked);
 FLiveAutoHideButton.Name:='LiveAutoHideToolbar';FLiveAutoHideButton.GroupIndex:=71;
 FLiveAutoHideButton.AllowAllUp:=True;FLiveAutoHideButton.Down:=FLiveAutoHide;
 if FLiveAutoHide then FLiveAutoHideButton.Hint:=Tr('自动隐藏工具条：已开启')
 else FLiveAutoHideButton.Hint:=Tr('自动隐藏工具条：已关闭');
end else begin
 FRecordRevealTimer:=TTimer.Create(Self);FRecordRevealTimer.Enabled:=False;
 FRecordRevealTimer.Interval:=100;FRecordRevealTimer.OnTimer:=@RecordToolbarRevealTick;
end;
// Both recording and live outlines keep the same no-activation visibility
// watchdog. Toolbar auto-hide remains a separate, explicit UI preference.
FLiveAutoHideTimer:=TTimer.Create(Self);FLiveAutoHideTimer.Enabled:=False;
FLiveAutoHideTimer.Interval:=100;FLiveAutoHideTimer.OnTimer:=@LiveAutoHideTick;
FShotButton := Icon(13,11,Tr('截取当前区域'),@MenuClicked);
FDrawButton := Icon(4,31,Tr('绘制模式 Ctrl+Alt+D'),@MenuClicked);
FCancelButton := Icon(24,0,Tr('关闭选框'),@CancelClicked);
FCountdownTimer := TTimer.Create(Self);
FCountdownTimer.Enabled := False;
FCountdownTimer.Interval := 100;
FCountdownTimer.OnTimer := @CountdownTick;
BuildMenu;
FCanvasMenu:=TRecordingMenuWindow.CreatePopup;
PopupMenu := FMenu;
FHeader.PopupMenu := FMenu;
OnContextPopup:=@ContextMenu;FHeader.OnContextPopup:=@ContextMenu;
SetRegion(Bounds);
End;
destructor TRegionPicker.Destroy;
Begin
  if FCountdownTimer<>nil then FCountdownTimer.Enabled := False;
  if FLiveAutoHideTimer<>nil then FLiveAutoHideTimer.Enabled:=False;
  if FRecordRevealTimer<>nil then FRecordRevealTimer.Enabled:=False;
  try SavePreferences;except on Exception do ;end;
  FOverlay.Free;
  FCanvasMenu.Free;
  FHeader.Free;
  FGrip.Free;
  inherited;
End;
Procedure TRegionPicker.SavePreferences;

Var O: TJSONObject;
Begin
  if(FRegion.Right<=FRegion.Left)or(FRegion.Bottom<=FRegion.Top)then Exit;
  O := TJSONObject.Create;
  Try
    O.Add('opacity',FOpacity);
    O.Add('delay',FDelay);
    O.Add('hideWorkspace',FHideWorkspace);
    O.Add('ratio',FRatio);
    O.Add('topmost',FormStyle in[fsStayOnTop,fsSystemStayOnTop]);
    if FIsLive then O.Add('autoHideToolbar',FLiveAutoHide);
    O.Add('left',FRegion.Left);O.Add('top',FRegion.Top);O.Add('width',FRegion.Right-FRegion.Left);O.Add('height',FRegion.Bottom-FRegion.Top);
    SaveState(StateName,O);
  Finally
    O.Free;
End;
End;
Procedure TRegionPicker.ApplyOpacity;
Begin
  SetWindowLongPtr(FHeader.Handle,GWL_EXSTYLE,GetWindowLongPtr(FHeader.Handle,GWL_EXSTYLE)or WS_EX_LAYERED);
  SetLayeredWindowAttributes(FHeader.Handle,0,Round(FOpacity*255/100),LWA_ALPHA);
  // Opacity commands may also restore the existing manual visibility state.
  if not FIsLive and not FHeaderHidden and FSessionVisible and not FOffscreenPreview and IsWindowVisible(Handle)then
    ShowWindow(FHeader.Handle,SW_SHOWNOACTIVATE);
  If FOverlay<>Nil Then
    Begin
      SetWindowLongPtr(FOverlay.Tools.Handle,GWL_EXSTYLE,GetWindowLongPtr(FOverlay.Tools.Handle,GWL_EXSTYLE)or
      WS_EX_LAYERED);
      SetLayeredWindowAttributes(FOverlay.Tools.Handle,0,Round(FOpacity*255/100),LWA_ALPHA);
    End;
End;
Procedure TRegionPicker.SetRegion(Const Bounds:TRect);

Var Outer,Inner: HRGN;
  Desktop: TRect;
  W,H,FrameL,FrameT,FrameR,FrameB: Integer;
  DX,DY: UINT;PreviousRegion:TRect;
Begin
  If FActive And Not EqualRect(FRegion,Bounds)Then
    if FIsLive or FInputSuspended or(Bounds.Right-Bounds.Left<>FRegion.Right-FRegion.Left)or(Bounds.Bottom-Bounds.Top<>FRegion.Bottom-FRegion.Top)then Exit;
  if FGeometryUpdating then Exit;
  if(FOverlay<>nil)and FOverlay.FrozenActive and not EqualRect(FRegion,Bounds)then FinishFrozenDrawing(Self);
  FGeometryUpdating:=True;
  PreviousRegion:=FRegion;
  try
  Desktop := DesktopArea;
  If FActive Then
    Begin
      W := FRegion.Right-FRegion.Left;
      H := FRegion.Bottom-FRegion.Top;
      FRegion.Left:=EnsureRange(Bounds.Left,Desktop.Left,Desktop.Right-W);
      FRegion.Top:=EnsureRange(Bounds.Top,Desktop.Top,Desktop.Bottom-H);
      FRegion.Right:=FRegion.Left+W;FRegion.Bottom:=FRegion.Top+H;
    End
  Else
    Begin
      W := EnsureRange(Bounds.Right-Bounds.Left,Min(MinimumWidth,Desktop.Right-Desktop.Left),Desktop.Right-Desktop.Left)
      ;
      H := EnsureRange(Bounds.Bottom-Bounds.Top,Min(MinimumHeight,Desktop.Bottom-Desktop.Top),Desktop.Bottom-Desktop.Top
           );
      FRegion.Left := EnsureRange(Bounds.Left,Desktop.Left,Desktop.Right-W);
      FRegion.Top := EnsureRange(Bounds.Top,Desktop.Top,Desktop.Bottom-H);
      FRegion.Right := FRegion.Left+W;
      FRegion.Bottom := FRegion.Top+H;
    End;
  FrameL:=Max(Desktop.Left,FRegion.Left-FrameMargin);FrameT:=Max(Desktop.Top,FRegion.Top-FrameMargin);
  FrameR:=Min(Desktop.Right,FRegion.Right+FrameMargin);FrameB:=Min(Desktop.Bottom,FRegion.Bottom+FrameMargin);
  // At a display edge the outline is drawn just inside the capture rectangle;
  // display-affinity excludes this UI without changing the encoder's geometry.
  SetBounds(FrameL,FrameT,Max(1,FrameR-FrameL),Max(1,FrameB-FrameT));
  Outer := CreateRectRgn(0,0,Width,Height);
  Inner := CreateRectRgn(FrameMargin,FrameMargin,Width-FrameMargin,Height-FrameMargin);
  CombineRgn(Outer,Outer,Inner,RGN_DIFF);
  DeleteObject(Inner);
  SetWindowRgn(Handle,Outer,True);
  DX := 96;
  DY := 96;
  MonitorDPI(MonitorFromPoint(Types.Point((FRegion.Left+FRegion.Right)div 2,(FRegion.Top+FRegion.Bottom)div 2),MONITOR_DEFAULTTONEAREST),0,DX,DY);
  FDPI := DX;
  LayoutBar;
  SetCaptureAffinity(Handle,$11);
  SetCaptureAffinity(FHeader.Handle,$11);
  FGrip.SetBounds(Min(FRegion.Right-D(5),Desktop.Right-D(10)),Min(FRegion.Bottom-D(5),Desktop.Bottom-D(10)),D(10),D(10));SetCaptureAffinity(FGrip.Handle,$11);
  ApplyOpacity;
  Invalidate;
  finally FGeometryUpdating:=False;end;
  if FActive and not FIsLive and not EqualRect(PreviousRegion,FRegion)and Assigned(FOnRegionMoved)then FOnRegionMoved(Self,FRegion);
End;
procedure TRegionPicker.LayoutLiveBar;
var Area:TRect;W,H,BarW,BarH,BarX,BarY,SizeW,FullW,RecW,CopyW,CenterW,CenterX,
    FullLeft,RightW,Required,L,Limit,CopyY,AutoX:Integer;TwoRows:Boolean;
  procedure LeftControl(B:TCaptureIconButton;BW:Integer);
  begin
   B.Visible:=L+BW<=Limit;
   if B.Visible then begin B.SetBounds(L,D(2),BW,D(26));Inc(L,BW+D(2));end;
  end;
begin
 W:=FRegion.Right-FRegion.Left;H:=FRegion.Bottom-FRegion.Top;
 FSize.Caption:=Format('%d×%d',[W,H]);FSize.Font.Name:='Segoe UI';FSize.Font.Height:=-D(12);
 FHeader.Canvas.Font.Name:='Segoe UI';FHeader.Canvas.Font.Height:=-D(12);
 SizeW:=FHeader.Canvas.TextWidth(FSize.Caption)+D(4);
 FHeader.Canvas.Font.Name:='Microsoft YaHei UI';FHeader.Canvas.Font.Height:=-D(13);
 RecW:=Max(D(70),FHeader.Canvas.TextWidth(FStartButton.Caption)+D(26));
 FLiveCopyButton.Caption:=Tr('复制直播地址');
 CopyW:=Max(D(92),FHeader.Canvas.TextWidth(FLiveCopyButton.Caption)+D(16));
 FullW:=Max(D(51),FHeader.Canvas.TextWidth(Tr('全屏幕'))+D(8));
 CenterW:=RecW+D(12+26);RightW:=CopyW+D(8+26);
 FullLeft:=D(28*6)+SizeW+FullW+D(4);
 Required:=CenterW+2*Max(FullLeft,RightW)+D(32);
 Area:=WorkAreaAt(Types.Point(FRegion.Left+W div 2,FRegion.Top+H div 2));
 BarW:=Min(Max(W+FrameMargin*2,Required),Area.Right-Area.Left);
 if(BarW-CenterW)div 2<RightW+D(16)then begin
  FLiveCopyButton.Caption:=Tr('复制地址');CopyW:=Max(D(54),FHeader.Canvas.TextWidth(FLiveCopyButton.Caption)+D(12));
 end;
 TwoRows:=(BarW-CenterW)div 2<CopyW+D(8+26+12);
 BarH:=D(30);if TwoRows then BarH:=D(60);
 BarX:=EnsureRange(FRegion.Left-FrameMargin,Area.Left,Area.Right-BarW);
 BarY:=FRegion.Top-FrameMargin-BarH;
 if BarY<Area.Top then BarY:=FRegion.Bottom+FrameMargin;
 if BarY+BarH>Area.Bottom then BarY:=Max(Area.Top,Min(FRegion.Top+FrameMargin,Area.Bottom-BarH));
 FHeader.SetBounds(BarX,BarY,BarW,BarH);FHeader.Font.Height:=-D(13);
 SetWindowPos(FHeader.Handle,0,BarX,BarY,BarW,BarH,SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOACTIVATE);
 // Destructive controls form one center group, away from both toolbar edges.
 CenterX:=Max(D(4),(BarW-CenterW)div 2);
 FStartButton.Visible:=True;FStartButton.SetBounds(CenterX,D(2),RecW,D(26));
 FCancelButton.Visible:=True;FCancelButton.SetBounds(CenterX+RecW+D(12),D(2),D(26),D(26));
 FStopButton.Visible:=False; // Live has no implemented pause operation.
 CopyY:=D(2);if TwoRows then CopyY:=D(32);
 FLiveCopyButton.Visible:=True;FLiveCopyButton.SetBounds(BarW-D(8)-CopyW,CopyY,CopyW,D(26));
 AutoX:=FLiveCopyButton.Left-D(8+26);if TwoRows then AutoX:=D(8);
 FLiveAutoHideButton.Visible:=True;FLiveAutoHideButton.SetBounds(AutoX,CopyY,D(26),D(26));
 L:=D(6);Limit:=CenterX-D(14);
 LeftControl(FMenuButton,D(26));LeftControl(FRegionButton,D(26));LeftControl(FPresetButton,D(26));
 FSize.Visible:=L+SizeW<=Limit;
 if FSize.Visible then begin FSize.SetBounds(L,D(7),SizeW,D(16));Inc(L,SizeW+D(4));end;
 LeftControl(FAlphaButton,D(26));LeftControl(FFullButton,FullW);
 LeftControl(FShotButton,D(26));LeftControl(FDrawButton,D(26));
 FSize.Hint:=FSize.Caption+' '+FStatus;
 FRegionButton.Enabled:=not FActive and not FStartRequested;
 FPresetButton.Enabled:=FRegionButton.Enabled;FFullButton.Enabled:=FRegionButton.Enabled;
  if FOverlay<>nil then begin FOverlay.Place(FRegion,BarY);if FOverlay.Tools.Visible and not FRefreshingLanguage then FOverlay.RestoreWindowOrder(Handle);end;
end;
procedure TRegionPicker.SuppressLiveButtons;
begin
 if not FIsLive then Exit;
 FLiveSuppressButtonsUntil:=InteractionTick+250;FLiveLastInside:=InteractionTick;
end;
function TRegionPicker.LiveButtonAllowed:Boolean;
begin Result:=not FIsLive or(not FDragging and not FInputSuspended and(InteractionTick>=FLiveSuppressButtonsUntil));end;
function TRegionPicker.PointerButtonsDown:Boolean;
begin Result:=(GetKeyState(VK_LBUTTON)<0)or(GetKeyState(VK_RBUTTON)<0)or(GetKeyState(VK_MBUTTON)<0);end;
function TRegionPicker.InteractionTick:QWord;
begin Result:=GetTickCount64;end;
procedure TRegionPicker.SetLiveToolbarCollapsed(Value:Boolean);
begin
 if not FIsLive or(FLiveToolbarCollapsed=Value)then Exit;
 FLiveToolbarCollapsed:=Value;
 // Native show/hide retains the LCL visibility preference and never activates.
 // Only the header disappears; the existing thin capture frame stays visible.
 if not FOffscreenPreview then begin
  if Value then ShowWindow(FHeader.Handle,SW_HIDE)
  else if FSessionVisible and not FHeaderHidden then ShowWindow(FHeader.Handle,SW_SHOWNOACTIVATE);
 end;
end;
procedure TRegionPicker.SetLiveAutoHide(Value:Boolean);
begin
 if not FIsLive then Exit;
 FLiveAutoHide:=Value;FLiveLastInside:=InteractionTick;
 FLiveAutoHideButton.Down:=Value;
 if Value then FLiveAutoHideButton.Hint:=Tr('自动隐藏工具条：已开启')
 else FLiveAutoHideButton.Hint:=Tr('自动隐藏工具条：已关闭');
 SetLiveToolbarCollapsed(False);
 FLiveAutoHideTimer.Enabled:=FSessionVisible and not FOffscreenPreview;
 SavePreferences;FLiveAutoHideButton.Invalidate;
end;
procedure TRegionPicker.LiveAutoHideClicked(Sender:TObject);
begin SetLiveAutoHide(not FLiveAutoHide);end;
procedure TRegionPicker.LiveAutoHideTick(Sender:TObject);
begin CheckLiveAutoHide;EnsureLiveWindowOrder;end;
procedure TRegionPicker.CheckLiveAutoHide;
var P:TPoint;Wake:TRect;Now:QWord;
begin
 if not FIsLive or not FSessionVisible or FInputSuspended or FHeaderHidden then Exit;
 if not FLiveAutoHide or not FLiveRunning then begin SetLiveToolbarCollapsed(False);Exit;end;
 Now:=InteractionTick;
 // Never hide/reveal under a held pointer or during a moving/resizing gesture.
 if FDragging or FLiveButtonHeld or PointerButtonsDown then begin FLiveLastInside:=Now;Exit;end;
 if((FCanvasMenu<>nil)and FCanvasMenu.Visible)or((FOverlay<>nil)and FOverlay.Tools.Visible)then begin FLiveLastInside:=Now;Exit;end;
 P:=PointerPosition;
 Wake:=Types.Rect(FRegion.Left-D(5),FRegion.Top-D(7),FRegion.Right+D(5),FRegion.Top+D(7));
 if FLiveToolbarCollapsed then begin
  if PtInRect(Wake,P)then begin FLiveLastInside:=Now;SetLiveToolbarCollapsed(False);end;
 end else if PtInRect(FHeader.BoundsRect,P)or PtInRect(Wake,P)then FLiveLastInside:=Now
 else if Now-FLiveLastInside>=700 then SetLiveToolbarCollapsed(True);
end;
procedure TRegionPicker.SetRecordToolbarHidden(Value:Boolean);
begin
 if FIsLive then Exit;FHeaderHidden:=Value;
 if not FOffscreenPreview then begin
  if Value then ShowWindow(FHeader.Handle,SW_HIDE)
  else if FSessionVisible then ShowWindow(FHeader.Handle,SW_SHOWNOACTIVATE);
 end;
 FRecordRevealTimer.Enabled:=Value and FSessionVisible and not FOffscreenPreview;
end;
procedure TRegionPicker.RecordToolbarRevealTick(Sender:TObject);
begin CheckRecordToolbarReveal;end;
procedure TRegionPicker.CheckRecordToolbarReveal;
var P:TPoint;Wake:TRect;
begin
 if FIsLive or not FHeaderHidden or not FSessionVisible or FInputSuspended then Exit;
 if FDragging or PointerButtonsDown then Exit;
 P:=PointerPosition;Wake:=Types.Rect(FRegion.Left-D(5),FRegion.Top-D(7),FRegion.Right+D(5),FRegion.Top+D(7));
 if PtInRect(Wake,P)then SetRecordToolbarHidden(False);
end;
Procedure TRegionPicker.LayoutBar;
var Area,ToolbarArea:TRect;W,H,BarW,BarX,BarY,L,R,SizeW,FullW,RecW,CopyW,Required:Integer;Compact:Boolean;
  procedure LeftButton(B:TCaptureIconButton;ButtonWidth:Integer);
  begin B.Visible:=True;B.SetBounds(L,D(2),ButtonWidth,D(26));Inc(L,ButtonWidth+D(2));end;
  procedure RightButton(B:TCaptureIconButton;ButtonWidth:Integer);
  begin B.Visible:=True;Dec(R,ButtonWidth);B.SetBounds(R,D(2),ButtonWidth,D(26));Dec(R,D(2));end;
begin
  if FIsLive then begin LayoutLiveBar;Exit;end;
  W:=FRegion.Right-FRegion.Left;H:=FRegion.Bottom-FRegion.Top;
  FSize.Caption:=Format('%d×%d',[W,H]);FSize.Font.Name:='Segoe UI';FSize.Font.Height:=-D(12);
  FHeader.Canvas.Font.Name:='Segoe UI';FHeader.Canvas.Font.Height:=-D(12);SizeW:=Round(((Length(IntToStr(W))+Length(IntToStr(H)))*6.46875+8.21875)*FDPI/96);
  FHeader.Canvas.Font.Height:=-D(13);FullW:=D(51);
  if FIsLive then FHeader.Canvas.Font.Name:='Microsoft YaHei UI';
  RecW:=Max(D(52),FHeader.Canvas.TextWidth(FStartButton.Caption)+D(26));
  CopyW:=Max(D(92),FHeader.Canvas.TextWidth(Tr('复制直播地址'))+D(16));
  Required:=D(4+28*3)+SizeW+D(2+28)+FullW+D(2+28*4)+RecW+D(6);
  if FIsLive then Inc(Required,CopyW-D(26));
  Area:=WorkAreaAt(Types.Point(FRegion.Left+W div 2,FRegion.Top+H div 2));
  // Recording includes its toolbar: keep it inside the unchanged capture ROI.
  // Compact layout drops optional controls instead of widening the capture.
  if not IntersectRect(ToolbarArea,FRegion,Area)then ToolbarArea:=FRegion;
  BarW:=ToolbarArea.Right-ToolbarArea.Left;BarX:=ToolbarArea.Left;BarY:=ToolbarArea.Top;
  FHeader.SetBounds(BarX,BarY,BarW,D(30));FHeader.Font.Height:=-D(13);FSize.Font.Height:=-D(12);
  SetWindowPos(FHeader.Handle,0,BarX,BarY,BarW,D(30),SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOACTIVATE);
  L:=D(4);R:=BarW-D(4);
  Compact:=Required>BarW;
  LeftButton(FMenuButton,D(26));
  FRegionButton.Visible:=not Compact;FPresetButton.Visible:=not Compact;FAlphaButton.Visible:=not Compact;FFullButton.Visible:=not Compact;FDrawButton.Visible:=not Compact;FShotButton.Visible:=not Compact;
  if not Compact then begin LeftButton(FRegionButton,D(26));LeftButton(FPresetButton,D(26));end;
  FSize.Visible:=True;FSize.SetBounds(L,D(7),SizeW,D(16));Inc(L,SizeW+D(2));
  if not Compact then begin LeftButton(FAlphaButton,D(26));LeftButton(FFullButton,FullW);end;
  RightButton(FCancelButton,D(26));if not Compact then begin RightButton(FDrawButton,D(26));RightButton(FShotButton,D(26));end;RightButton(FStartButton,RecW);
  if FIsLive then begin FStopButton.Visible:=False;RightButton(FLiveCopyButton,CopyW);end
  else begin FLiveCopyButton.Visible:=False;RightButton(FStopButton,D(26));end;
  if R<L then FSize.Visible:=False;
  FSize.Hint:=FSize.Caption+' '+FStatus;
  FRegionButton.Enabled:=not FActive and not FStartRequested;FPresetButton.Enabled:=FRegionButton.Enabled;FFullButton.Enabled:=FRegionButton.Enabled;
    if FOverlay<>nil then begin
      FOverlay.Place(FRegion,BarY);
      if FOverlay.Tools.Visible and not FRefreshingLanguage then
        SetWindowPos(FOverlay.Tools.Handle,HWND_TOP,0,0,0,0,
          SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
    end;
end;
procedure TRegionPicker.RefreshLanguage(SourceLanguage:TAppLanguage);
var P,I:Integer;Suffix,Prefix:string;Remaining,NowTick:QWord;TimeSuffix:Boolean;
  procedure RefreshMenu(Root:TMenuItem);
  var N:Integer;
  begin
   // Countdown menu entries are generated values, not dictionary keys.
   for N:=0 to Root.Count-1 do begin
    if Root[N].Tag in[201..210]then Root[N].Caption:=IntToStr(Root[N].Tag-200)+Tr(' 秒');
    if Root[N].Count>0 then RefreshMenu(Root[N]);
   end;
  end;
  procedure RepaintPopup(Popup:TRecordingMenuWindow);
  begin if Popup=nil then Exit;Popup.Invalidate;RepaintPopup(Popup.FChild);end;
begin
 // Relabel existing controls only. Do not call ShowPicker/UpdateSession or
 // recreate any HWND: a recording, drawing gesture and hidden bar stay intact.
 Caption:=Tr('区域框');FStartCaption:=TrFrom(FStartCaption,SourceLanguage);
 RelocalizeUI(FHeader,SourceLanguage);RelocalizeUI(FGrip,SourceLanguage);
 RelocalizeMenu(FMenu.Items,SourceLanguage);RelocalizeMenu(FSizeMenu.Items,SourceLanguage);RelocalizeMenu(FAlphaMenu.Items,SourceLanguage);
 RefreshMenu(FMenu.Items);RefreshMenu(FSizeMenu.Items);RefreshMenu(FAlphaMenu.Items);
 P:=LastDelimiter(' ',FStatus);TimeSuffix:=P>0;
 Suffix:=Copy(FStatus,P+1,MaxInt);
 if Pos(':',Suffix)=0 then TimeSuffix:=False;
 for I:=1 to Length(Suffix)do if not(Suffix[I]in['0'..'9',':'])then TimeSuffix:=False;
 if TimeSuffix then begin Prefix:=Copy(FStatus,1,P-1);FStatus:=TrFrom(Prefix,SourceLanguage)+' '+Suffix;end
 else FStatus:=TrFrom(FStatus,SourceLanguage);
 FMenuButton.Hint:=Tr('菜单');FRegionButton.Hint:=Tr('重新选择区域');
 FPresetButton.Hint:=Tr('尺寸');FAlphaButton.Hint:=Tr('工具条不透明度');
 FFullButton.Caption:=Tr('全屏幕');FFullButton.Hint:=Tr('全屏幕');
 FStartButton.Hint:=Tr('开始 / 停止');
 if FPaused then FStopButton.Hint:=Tr('继续')else FStopButton.Hint:=Tr('暂停');
 FLiveCopyButton.Caption:=Tr('复制直播地址');FLiveCopyButton.Hint:=Tr('复制直播地址');
 FShotButton.Hint:=Tr('截取当前区域');FDrawButton.Hint:=Tr('绘制模式 Ctrl+Alt+D');FCancelButton.Hint:=Tr('关闭选框');
 if FLiveAutoHideButton<>nil then begin
  if FLiveAutoHide then FLiveAutoHideButton.Hint:=Tr('自动隐藏工具条：已开启')
  else FLiveAutoHideButton.Hint:=Tr('自动隐藏工具条：已关闭');
 end;
 if FCountdown>0 then begin
  NowTick:=GetTickCount64;Remaining:=0;if FCountdown>NowTick then Remaining:=(FCountdown-NowTick+999)div 1000;
  FStartButton.Caption:=IntToStr(Remaining)+Tr(' 秒');
 end else if FIsLive then begin
  if FActive then FStartButton.Caption:=Tr('停止直播')else FStartButton.Caption:=Tr('开始推流');
 end else if not FActive then FStartButton.Caption:='REC';
 if FActive then begin
  if FIsLive then FStartItem.Caption:=Tr('停止直播')
  else if FPaused then FStartItem.Caption:=Tr('继续')else FStartItem.Caption:=Tr('暂停');
 end else FStartItem.Caption:=FStartCaption;
 if FOverlay<>nil then begin RelocalizeUI(FOverlay,SourceLanguage);RelocalizeUI(FOverlay.Tools,SourceLanguage);end;
 FRefreshingLanguage:=True;
 try LayoutBar;finally FRefreshingLanguage:=False;end;
 FHeader.Invalidate;Invalidate;
 if FCanvasMenu<>nil then RepaintPopup(TRecordingMenuWindow(FCanvasMenu));
end;
Procedure TRegionPicker.ShowPicker;
Begin
  FSessionVisible:=True;FLiveToolbarCollapsed:=False;FLiveRunning:=False;FLiveLastInside:=InteractionTick;
  if FLiveAutoHideTimer<>nil then FLiveAutoHideTimer.Enabled:=False;
  if FRecordRevealTimer<>nil then FRecordRevealTimer.Enabled:=False;
  FCountdownTimer.Enabled := False;
  FCountdown := 0;
  FStartRequested := False;
  FActive := False;
  FPaused := False;
  FStatus := '';
  SetLiveURL('');
  FStartButton.Kind := 11;
  FStartButton.Caption := 'REC';
  If FIsLive Then FStartButton.Caption := Tr('开始推流');
  FStartButton.Enabled := True;
  FStopButton.Enabled:=True;
  FHeaderHidden := False;
  SetRegion(FRegion);
  If Not FOffscreenPreview Then
    Begin
      // Capture surfaces must not activate the application or restore the
      // workspace merely because the user opened a recording frame.
      ShowLiveSurface(Self);ShowLiveSurface(FHeader);ShowLiveSurface(FGrip);
    End;
  if FLiveAutoHideTimer<>nil then FLiveAutoHideTimer.Enabled:=not FOffscreenPreview;
  EnsureLiveWindowOrder(True);
End;
procedure TRegionPicker.SetLiveURL(const URL:string);
begin FLiveURL:=Trim(URL);if FLiveCopyButton<>nil then begin FLiveCopyButton.Enabled:=FIsLive and(FLiveURL<>'');FLiveCopyButton.Invalidate;end;end;
procedure TRegionPicker.CopyLiveClicked(Sender:TObject);
begin if FIsLive and(FLiveURL<>'')then Action(rcCopyURL);end;
procedure TRegionPicker.RestoreVisibility;
begin
 FSessionVisible:=True;
 if FLiveAutoHideTimer<>nil then FLiveAutoHideTimer.Enabled:=not FOffscreenPreview;
 if FRecordRevealTimer<>nil then FRecordRevealTimer.Enabled:=FHeaderHidden and not FOffscreenPreview;
 if FOffscreenPreview then Exit;
 SetRegion(FRegion);ShowWindow(Handle,SW_SHOWNOACTIVATE);
 if not FHeaderHidden and not FLiveToolbarCollapsed then ShowWindow(FHeader.Handle,SW_SHOWNOACTIVATE);
 if not FActive then ShowWindow(FGrip.Handle,SW_SHOWNOACTIVATE);
 EnsureLiveWindowOrder(True);
end;
procedure TRegionPicker.SetVisible(Value:Boolean);
begin
 // Hiding the workspace, an owned popup or a parent application must not hide
 // the capture outline. HidePicker ends this visibility lease first.
 if FSessionVisible and not Value and not(csDestroying in ComponentState)then Exit;
 inherited SetVisible(Value);
end;
procedure TRegionPicker.EnsureLiveWindowOrder(ForceOrder:Boolean);
const Flags=SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER;
  function NeedsRepair(Surface:TForm;Wanted:Boolean):Boolean;
  begin
   Result:=False;if(Surface=nil)or not Surface.HandleAllocated then Exit;
   if not Wanted then Exit(IsWindowVisible(Surface.Handle));
   Result:=not IsWindowVisible(Surface.Handle)or IsIconic(Surface.Handle)or
     (Surface.WindowState=wsMinimized)or
     ((GetWindowLongPtr(Surface.Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)=0);
  end;
  procedure KeepSurface(Surface:TForm;Wanted:Boolean);
  begin
   if(Surface=nil)or not Surface.HandleAllocated then Exit;
   if not Wanted then begin
    if IsWindowVisible(Surface.Handle)then ShowWindow(Surface.Handle,SW_HIDE);
    Exit;
   end;
   if not Surface.Visible or IsIconic(Surface.Handle)or not IsWindowVisible(Surface.Handle)then
    ShowLiveSurface(Surface);
   SetWindowPos(Surface.Handle,HWND_TOPMOST,0,0,0,0,Flags);
  end;
  procedure RaiseMenu(Menu:TRecordingMenuWindow);
  begin
   if(Menu=nil)or not Menu.Visible then Exit;
   SetWindowPos(Menu.Handle,HWND_TOPMOST,0,0,0,0,Flags);
   if Menu.FShadow<>0 then SetWindowPos(Menu.FShadow,Menu.Handle,0,0,0,0,Flags);
   RaiseMenu(Menu.FChild);
  end;
begin
 if not FSessionVisible or FOffscreenPreview or FLiveOrderUpdating or
   (csDestroying in ComponentState)then Exit;
 // The timer is a repair watchdog, not a repeated BringToFront loop. Steady
 // state performs no native show, position, invalidation or activation calls.
 if not ForceOrder and not NeedsRepair(Self,True)and
   not NeedsRepair(FGrip,not FActive)and
   not NeedsRepair(FHeader,not FHeaderHidden and not FLiveToolbarCollapsed)then begin
  if FOverlay=nil then Exit;
  if not(FOverlay.HandleAllocated and IsWindowVisible(FOverlay.Handle)and
    NeedsRepair(FOverlay,True))and
    not(FOverlay.Tools.HandleAllocated and IsWindowVisible(FOverlay.Tools.Handle)and
    NeedsRepair(FOverlay.Tools,True))then Exit;
 end;
 FLiveOrderUpdating:=True;
 try
  // fsSystemStayOnTop also survives LCL's application-deactivation demotion.
  // Repair native state without activating any frame, toolbar or drawing tool.
  KeepSurface(Self,True);
  KeepSurface(FGrip,not FActive);
  KeepSurface(FHeader,not FHeaderHidden and not FLiveToolbarCollapsed);
  if FOverlay<>nil then FOverlay.RestoreWindowOrder(Handle);
  if FCanvasMenu<>nil then RaiseMenu(TRecordingMenuWindow(FCanvasMenu));
 finally FLiveOrderUpdating:=False;end;
end;
procedure TRegionPicker.RaiseForCapture;
begin
 if FOffscreenPreview then Exit;
 RestoreVisibility;
 SetWindowPos(Handle,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
 if not FHeaderHidden and not FLiveToolbarCollapsed then SetWindowPos(FHeader.Handle,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
 if not FActive then SetWindowPos(FGrip.Handle,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
end;
procedure TRegionPicker.SetInputSuspended(Value:Boolean);
begin
 if FIsLive then FLiveLastInside:=InteractionTick;
 if Value and FDragging then begin FDragging:=False;CapturePointer(False);SuppressLiveButtons;SavePreferences;end;
 FInputSuspended:=Value;
 if FOverlay<>nil then FOverlay.SetInputSuspended(Value);
 if Value then DismissMenus;
 EnsureLiveWindowOrder;
end;
Procedure TRegionPicker.WndProc(Var Message:TLMessage);
Begin
  if FSessionVisible and not(csDestroying in ComponentState)then begin
    if(Message.Msg=WM_SYSCOMMAND)and((Message.WParam and $fff0)=SC_MINIMIZE)then begin Message.Result:=0;Exit;end;
    if(Message.Msg=WM_WINDOWPOSCHANGING)and(Message.LParam<>0)then
      PWindowPos(Message.LParam)^.flags:=PWindowPos(Message.LParam)^.flags and not SWP_HIDEWINDOW;
  end;
  if FIsLive and FDragging and((Message.Msg=WM_CANCELMODE)or(Message.Msg=WM_CAPTURECHANGED))then begin
    FDragging:=False;CapturePointer(False);SuppressLiveButtons;SavePreferences;
  end;
  if(Message.Msg=WM_NCHITTEST)and FInputSuspended then begin Message.Result:=HTTRANSPARENT;Exit;end;
   If (FHeader<>Nil)And(Message.Msg=$02E0)Then
    Begin
      FDPI := EnsureRange(Message.WParam And $ffff,96,768);
      if not FGeometryUpdating then LayoutBar;
      Message.Result := 0;
      Exit;
    End;
  If (FHeader<>Nil)And(Message.Msg=WM_DISPLAYCHANGE)Then
    Begin
      LayoutBar;
      Message.Result := 0;
      Exit;
    End;
  inherited WndProc(Message);
  if(Message.Msg=WM_SIZE)and(Message.WParam=SIZE_MINIMIZED)then EnsureLiveWindowOrder;
End;
Procedure TRegionPicker.UpdateSession(Const StatusText,ActionCaption:String;ActionEnabled,StopEnabled:Boolean);

Var WasActive: Boolean;
  P,OldLength: Integer;
Begin
  OldLength:=Length(FStartButton.Caption);WasActive := FActive;
  FSessionVisible:=True;
  if not WasActive then FLiveLastInside:=InteractionTick;
  if FIsLive then begin
    if ActionEnabled and not FLiveRunning then FLiveLastInside:=InteractionTick;
    FLiveRunning:=ActionEnabled;
    if not FLiveRunning then SetLiveToolbarCollapsed(False);
  end;
  FActive := True;FGrip.Hide;
  FStatus := StatusText;
  FPaused := (Not FIsLive)And(ActionCaption=Tr('继续'));
  FStopButton.Enabled := ActionEnabled;
  FStartButton.Enabled := StopEnabled;
  FStartButton.Kind := 23;
  FStartButton.Caption := Tr('停止');
  If Not FIsLive Then
    Begin
      P := LastDelimiter(' ',StatusText);
      If P>0 Then FStartButton.Caption := Copy(StatusText,P+1,MaxInt);
    End;
  If FPaused Then FStopButton.Kind := 21
  Else FStopButton.Kind := 21;
  If FIsLive Then
    Begin
      FStartButton.Caption := Tr('停止直播');
      FStartButton.GlyphInk := $98dcaf;
    End;
  if not WasActive then SetRegion(FRegion)else if Length(FStartButton.Caption)<>OldLength then LayoutBar;
  If Not FOffscreenPreview and not FIsLive Then
    Begin
      // Poll updates this session while the user edits, minimizes or closes
      // settings. TForm.Show always calls BringToFront, even if already shown.
      // Only repair genuinely absent capture surfaces, without activation.
      If Not Visible or not IsWindowVisible(Handle)or IsIconic(Handle)Then
        ShowLiveSurface(Self);
      If Not FHeaderHidden And Not FLiveToolbarCollapsed And
        (not FHeader.Visible or not IsWindowVisible(FHeader.Handle)or IsIconic(FHeader.Handle))Then
        ShowLiveSurface(FHeader);
    End;
  FStartButton.Invalidate;
  FStopButton.Invalidate;
  if FLiveAutoHideTimer<>nil then FLiveAutoHideTimer.Enabled:=not FOffscreenPreview;
  EnsureLiveWindowOrder;
  Invalidate;
End;
Procedure TRegionPicker.HidePicker;
Begin
  if(FOverlay<>nil)and FOverlay.FrozenActive then FinishFrozenDrawing(Self);
  FSessionVisible:=False;if FLiveAutoHideTimer<>nil then FLiveAutoHideTimer.Enabled:=False;
  if FRecordRevealTimer<>nil then FRecordRevealTimer.Enabled:=False;
  if FCanvasMenu<>nil then TRecordingMenuWindow(FCanvasMenu).CloseAll;
  FCountdownTimer.Enabled := False;
  FCountdown := 0;
  FHeader.Hide;FGrip.Hide;
  if FIsLive then ShowWindow(FHeader.Handle,SW_HIDE);
  If FOverlay<>Nil Then
    Begin
      FOverlay.HideTools;
      FOverlay.Hide;
    End;
  Hide;
End;
Function TRegionPicker.GripAt(X,Y:Integer): Integer;
Begin
  If (X<16)And(Y<16)Then Exit(1);
  If (X>Width-16)And(Y<16)Then Exit(2);
  If (X>Width-16)And(Y>Height-16)Then Exit(3);
  If (X<16)And(Y>Height-16)Then Exit(4);
  If Y<FrameMargin Then Exit(5);
  If X>Width-FrameMargin Then Exit(6);
  If Y>Height-FrameMargin Then Exit(7);
  If X<FrameMargin Then Exit(8);
  Result := 9;
End;
Procedure TRegionPicker.PaintFrame(Sender:TObject);

Var X,Y: Integer;
Begin
  If FActive Then
    Begin
      If FIsLive Then Canvas.Brush.Color := $98dcaf
      Else If FPaused Then Canvas.Brush.Color := $3ba4e4
      Else Canvas.Brush.Color := $504ce6;
    End
  Else Canvas.Brush.Color := $9e7447;
  Canvas.FillRect(ClientRect);
End;
Procedure TRegionPicker.PointerDown(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
Begin
  if FIsLive then FLiveLastInside:=InteractionTick;
   DismissMenus;
   If (Button<>mbLeft)Or(FStartRequested and not FActive)Or FInputSuspended Then Exit;
   if FActive and(FIsLive or((Sender<>FHeader)and(Sender<>FSize)))then Exit;
  FOriginal := FRegion;
  FDown:=PointerPosition;
  If Sender=Self Then FHit := GripAt(X,Y)
  Else if Sender=FGrip then FHit:=3 else FHit := 9;
  FDragging := True;
  CapturePointer(True);
End;
Procedure TRegionPicker.PointerMove(Sender:TObject;Shift:TShiftState;X,Y:Integer);

Var P: TPoint;
  R: TRect;
  W: Integer;
Begin
  If Not FDragging Then
    Begin
      if FActive then begin Cursor:=crDefault;Exit;end;
      Case GripAt(X,Y) Of
        1,3: Cursor := crSizeNWSE;
        2,4: Cursor := crSizeNESW;
        5,7: Cursor := crSizeNS;
        6,8: Cursor := crSizeWE;
        Else Cursor := crSizeAll;
      End;
      Exit;
    End;
  P:=PointerPosition;
  R := AdjustRegion(FOriginal,DesktopArea,FHit,P.X-FDown.X,P.Y-FDown.Y);
  If (FRatio>0)And(FHit<>9)Then
    Begin
      W := R.Right-R.Left;
      R.Bottom := R.Top+Round(W/FRatio);
    End;
  SetRegion(R);
End;
Procedure TRegionPicker.PointerUp(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
Begin
  If (Button=mbLeft)And FDragging Then
    Begin
      PointerMove(Sender,Shift,X,Y);
      FDragging := False;
      CapturePointer(False);
      SuppressLiveButtons;
      SavePreferences;
    End;
End;
function TRegionPicker.PointerPosition:TPoint;
begin GetCursorPos(Result);end;
function TRegionPicker.DesktopArea:TRect;
begin Result:=VirtualDesktop;end;
procedure TRegionPicker.CapturePointer(Value:Boolean);
begin if not FOffscreenPreview then MouseCapture:=Value;end;
Procedure TRegionPicker.Action(Command:TRegionCommand);
Begin
  DismissMenus;
  If Assigned(FOnAction)Then FOnAction(Self,Command);
End;
Procedure TRegionPicker.ExecuteStart;
Begin
  FCountdownTimer.Enabled := False;
  FCountdown := 0;
  FStartRequested := True;
  SavePreferences;
  If FHideWorkspace Then Action(rcHideWorkspace);
  If Assigned(FOnStart)Then FOnStart(Self,FRegion);
End;
Procedure TRegionPicker.CountdownTick(Sender:TObject);

Var NowTick: QWord;
Begin
  NowTick := GetTickCount64;
  If NowTick>=FCountdown Then
    Begin
      ExecuteStart;
      Exit;
    End;
  FStartButton.Caption := IntToStr((FCountdown-NowTick+999)Div 1000)+Tr(' 秒');
  FStartButton.Invalidate;
End;
Procedure TRegionPicker.Start;
Begin
  DismissMenus;
  If FActive Then
    Begin
      If FIsLive Then Action(rcStop)
      Else Action(rcPause);
    End
  Else If Not FStartRequested And(FCountdown=0)Then
         Begin
           If FDelay>0 Then
             Begin
               FCountdown := GetTickCount64+QWord(FDelay)*1000;
               FCountdownTimer.Enabled := True;
               FStartButton.Enabled := False;
               CountdownTick(Nil);
             End
           Else ExecuteStart;
         End;
End;
Procedure TRegionPicker.StartClicked(Sender:TObject);
Begin
  If FActive Then Action(rcStop)
  Else Start;
End;
Procedure TRegionPicker.PauseClicked(Sender:TObject);
Begin
  If FActive Then Start;
End;
Procedure TRegionPicker.CancelClicked(Sender:TObject);
Begin
  DismissMenus;
  FCountdownTimer.Enabled := False;
  FCountdown := 0;
  If FActive Then Action(rcStop)
  Else If Assigned(FOnCancel)Then FOnCancel(Self)
  Else HidePicker;
End;
Procedure TRegionPicker.ToggleDraw;
var Image:TBitmap;
Begin
  If FOverlay=Nil Then
    Begin
      FOverlay := CreateDrawingOverlay;FOverlay.FormStyle:=FormStyle;FOverlay.Tools.FormStyle:=FormStyle;
      try
        FOverlay.Place(FRegion,FHeader.Top);
        SetCaptureAffinity(FOverlay.Tools.Handle,$11);
        ApplyOpacity;
      except FreeAndNil(FOverlay);raise;end;
    End;
  FOverlay.SetInputSuspended(FInputSuspended);
  if not FOffscreenPreview then begin
   if FIsLive and Assigned(FOnDrawingCapture)then begin
    if FOverlay.FrozenActive then FOverlay.TogglePalette
    else begin
     FOverlay.Place(FRegion,FHeader.Top);
     Image:=FOnDrawingCapture(FRegion);
     try FOverlay.OnExitDrawing:=@FinishFrozenDrawing;FOverlay.BeginFrozenDrawing(Image);finally Image.Free;end;
    end;
   end else FOverlay.Toggle;
  end;
  EnsureLiveWindowOrder(True);
  FDrawButton.Down := False;
End;
function TRegionPicker.CreateDrawingOverlay:TRecordOverlay;
begin Result:=TRecordOverlay.CreateOverlay;end;
procedure TRegionPicker.DrawingShortcut;
begin if FSessionVisible and not FInputSuspended then ToggleDraw;end;
procedure TRegionPicker.ExitDrawing;
begin if(FOverlay<>nil)and not FInputSuspended then FOverlay.ExitDrawing;end;
procedure TRegionPicker.FinishFrozenDrawing(Sender:TObject);
var Image:TBitmap;
begin
 if(FOverlay=nil)or not FOverlay.FrozenActive then Exit;
 Image:=nil;
 try
  try Image:=FOverlay.Snapshot;finally FOverlay.EndFrozenDrawing;end;
  if Assigned(FOnDrawingCompleted)then FOnDrawingCompleted(Image);
 finally Image.Free;end;
end;
function TRegionPicker.IsShortCut(var Message:TLMKey):Boolean;
begin
 SyncShortcuts;if FInputSuspended then Exit(False);
 if ConsumeDrawingEscape(Message.CharCode)then Exit(True);
 Result:=inherited IsShortCut(Message);
end;
function TRegionPicker.ConsumeDrawingEscape(var Key:Word):Boolean;
begin
 Result:=not FInputSuspended and(Key=VK_ESCAPE)and(FOverlay<>nil)and(FOverlay.Tools.Visible or FOverlay.FrozenActive);
 if Result then begin FOverlay.ExitDrawing;Key:=0;end;
end;
Procedure TRegionPicker.KeyPressed(Sender:TObject;Var Key:Word;Shift:TShiftState);
var Index,CommandID:Integer;
 procedure Run(ID:Integer);
 var Item:TMenuItem;
 begin Item:=TMenuItem.Create(nil);try Item.Tag:=ID;MenuClicked(Item);finally Item.Free;end;end;
begin
 if FInputSuspended then begin Key:=0;Exit;end;
 if ConsumeDrawingEscape(Key)then Exit;
 if(Key=VK_ESCAPE)and(FCanvasMenu<>nil)and FCanvasMenu.Visible then begin DismissMenus;Key:=0;Exit;end;
 if FActive and(Key=VK_ESCAPE)then begin Key:=0;Exit;end;
 if EditorShortcutMatches(eaCancel,Key,Shift)then begin
  if(FCanvasMenu<>nil)and FCanvasMenu.Visible then TRecordingMenuWindow(FCanvasMenu).CloseAll
  else if(FOverlay<>nil)and FOverlay.Tools.Visible then FOverlay.HideTools
  else if not FActive then CancelClicked(Self);
  Key:=0;Exit;
 end;
 if EditorShortcutMatches(eaFrameDraw,Key,Shift)then begin ToggleDraw;Key:=0;Exit;end;
 if EditorShortcutMatches(eaFrameToolbar,Key,Shift)then begin Run(34);Key:=0;Exit;end;
 if EditorShortcutMatches(eaCopy,Key,Shift)then begin Action(rcCopyRegion);Key:=0;Exit;end;
 if FActive or FStartRequested then Exit;
 if EditorShortcutMatches(eaFrameReselect,Key,Shift)then begin Action(rcReselect);Key:=0;Exit;end;
 if EditorShortcutMatches(eaFrameSize,Key,Shift)then begin Run(103);Key:=0;Exit;end;
 if EditorShortcutMatches(eaFrameFullscreen,Key,Shift)then begin Run(30);Key:=0;Exit;end;
 Index:=EditorShortcutIndex(eaFramePreset,Key,Shift);if Index>=0 then begin Run(110+Index);Key:=0;Exit;end;
 Index:=EditorShortcutIndex(eaFrameMove,Key,Shift);if Index>=0 then begin Run(400+Index);Key:=0;Exit;end;
 Index:=EditorShortcutIndex(eaFrameResize,Key,Shift);
 if Index>=0 then begin
  case Index of 0:CommandID:=405;1:CommandID:=404;2:CommandID:=407;else CommandID:=406;end;
  Run(CommandID);Key:=0;
 end;
end;
{$I regionmenu.inc}
End.
