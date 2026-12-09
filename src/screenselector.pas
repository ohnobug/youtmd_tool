unit ScreenSelector;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes, SysUtils, Math, Types, Windows, Forms, Controls, Graphics,
  StdCtrls, ExtCtrls, LCLType, LCLIntf, LMessages, Clipbrd, FPImage, IntfGraphics, PopupPlacement, DesktopHost,WindowCaptureTarget,fpjson,CopyFeedback,NativeClipboardText;
type
  TCaptureAction = (caNone, caCopy, caSave, caOcr, caPin, caRegion, caEdit, caOcrText);
  TOCRCaptureTarget=record Window:HWND;Instance,Revision:QWord;end;
  TScreenshotCommand = procedure(Action:TCaptureAction; Image:TBitmap) of object;
  TScreenshotCompletion=function(Action:TCaptureAction;Image:TBitmap):Boolean of object;
  TSelectMode = (smScreenshot, smRecording, smLive,smColor);
  TScreenSelector = class(TForm)
  private
    FDesktop, FDimmed, FScene, FSample: TBitmap;
    FPaintedImage,FPaintedChrome,FPaintedInspector,FPaintedArea:TRect;
    FPaintedPointer,FLookupPointer:TPoint;
    FFramePending,FPainted,FShownHex:Boolean;
    function SceneImage:TRect;
    function InspectorBounds:TRect;
    procedure QueueScene;
    procedure PresentScene(DC:HDC;Region:HRGN);
  private
    FBounds, FSelection, FOriginal: TRect;
    FDown, FAnchor: TPoint;
    FDragging, FSelected, FMoving: Boolean;
    FHoverTarget:TCaptureWindowTarget;FClickTarget:TRect;
    FWindowClick:Boolean;
    FCorner: Integer;
    FMode: TSelectMode;
    FAction: TCaptureAction;
    FToolbar: TPanel;
    FStartLive: TButton;
    FInspectorTimer:TTimer;
    FPointer:TPoint;
    FInspect,FHex,FShiftHeld,FCopyHeld:Boolean;
    FSelectionSession:Boolean;
    procedure PollInspector(Sender:TObject);
    procedure PaintInspector;
    procedure RenderScene;
    procedure PaintScreen(Sender: TObject);
    procedure PointerDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure PointerMove(Sender: TObject; Shift: TShiftState; X,Y: Integer);
    procedure PointerUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X,Y: Integer);
    procedure KeyPressed(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ChooseAction(Sender: TObject);
    procedure PositionTools;
    function CornerAt(X,Y: Integer): Integer;
    procedure UpdateWindowTarget(X,Y:Integer);
    procedure CopyPointerColor;
  protected
    procedure RefreshFrame;
    function QueryWindowTarget(const P:TPoint):TCaptureWindowTarget;virtual;
    function InspectorPointer:TPoint;virtual;
    procedure WriteColorValue(const ColorValue:string);virtual;
    procedure CreateWnd;override;
    procedure SetVisible(Value:Boolean);override;
    procedure WndProc(var Message:TLMessage);override;
  public
    constructor CreateSelector(Mode:TSelectMode;Source:TBitmap=nil;SourceX:Integer=0;SourceY:Integer=0);
    destructor Destroy; override;
    function Execute(out Bounds: TRect; out Image: TBitmap): TCaptureAction;
    procedure EditSelection(Image:TBitmap;Handler:TScreenshotCommand;Completion:TScreenshotCompletion=nil;ShowNow:Boolean=True;RequestOCR:Boolean=False);
  end;
  TRegionFrame = class(TForm)
  private
    FColor: TColor;
    procedure PaintFrame(Sender: TObject);
  public
    constructor CreateFrame(const Bounds: TRect; FrameColor: TColor);
  end;
function DesktopBounds: TRect;
function ScreenshotEditingActive:Boolean;
function ScreenshotOCRTarget(Image:TBitmap):TOCRCaptureTarget;
function ApplyScreenshotOCR(const Target:TOCRCaptureTarget;Data:TJSONObject):Boolean;
function FailScreenshotOCR(const Target:TOCRCaptureTarget):Boolean;
function ScreenshotRecognizedText(Image:TBitmap):string;
function CaptureRectangle(const Bounds: TRect): TBitmap;
function CaptureDCRegion(SourceDC:HDC;const Bounds:TRect):TBitmap;
function CreateSelectionShade(Image:TBitmap):TBitmap;
procedure PinImage(Image: TBitmap);
procedure ShowScreenshot(Image:TBitmap; Handler:TScreenshotCommand);
procedure ShowScreenshotAt(Image:TBitmap; const Origin:TPoint; Handler:TScreenshotCommand;ShowNow:Boolean=True);
procedure EditScreenshotAt(Image:TBitmap; const Origin:TPoint; Handler:TScreenshotCommand;ShowNow:Boolean=True);overload;
procedure EditScreenshotAt(Image:TBitmap; const Origin:TPoint; Handler:TScreenshotCommand;ShowNow:Boolean;DesktopSource:TBitmap;const DesktopOrigin:TPoint);overload;
implementation
uses Buttons, Dialogs, Menus, ImageEditor, ImageShadow, PixelInspector, CaptureIcons,ActionShortcuts,ImageToolbarPlacement,V16Style,CaptureEditOverlay,AnnotationCursor,CaptureSelectionChrome,ScreenshotQRDialog,OCRTextLayer,I18nUI,NativeErrors;

function InstallSelectorSubclass(W:HWND;Callback:Pointer;ID,Data:PtrUInt):BOOL;stdcall;
external 'comctl32.dll' name 'SetWindowSubclass';
function RemoveSelectorSubclass(W:HWND;Callback:Pointer;ID:PtrUInt):BOOL;stdcall;
external 'comctl32.dll' name 'RemoveWindowSubclass';
function DefaultSelectorSubclass(W:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
external 'comctl32.dll' name 'DefSubclassProc';
function SelectorSurfaceProc(W:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM;ID,Data:PtrUInt):LRESULT;stdcall;
var Selector:TScreenSelector;
begin
 Selector:=TScreenSelector(Pointer(Data));
 if Selector.FSelectionSession and(Selector.ModalResult=mrNone)and
   (Msg=WM_SYSCOMMAND)and((WP and $fff0)=SC_MINIMIZE)then Exit(0);
 if Msg=WM_NCDESTROY then begin RemovePropW(W,'OffWorkCountdown.CaptureHelper');RemoveSelectorSubclass(W,@SelectorSurfaceProc,ID);end;
 Result:=DefaultSelectorSubclass(W,Msg,WP,LP);
end;
procedure TScreenSelector.CreateWnd;
begin
 inherited CreateWnd;
 SetWindowLongPtrW(Handle,GWL_EXSTYLE,(GetWindowLongPtrW(Handle,GWL_EXSTYLE)or WS_EX_TOOLWINDOW)and not WS_EX_APPWINDOW);
 SetWindowLongPtrW(Handle,GWLP_HWNDPARENT,0);
 SetPropW(Handle,'OffWorkCountdown.CaptureHelper',1);
 InstallSelectorSubclass(Handle,@SelectorSurfaceProc,1,PtrUInt(Self));
end;
procedure TScreenSelector.SetVisible(Value:Boolean);
begin
 if FSelectionSession and((ModalResult=mrNone)or(FSelected and(FAction in[caEdit,caOcr])))and not Value and not(csDestroying in ComponentState)then Exit;
 inherited SetVisible(Value);
end;
procedure TScreenSelector.WndProc(var Message:TLMessage);
var DC:HDC;PS:Windows.TPaintStruct;Region:HRGN;Origin:TPoint;Clip:TRect;
begin
 if FScene<>nil then begin
  if(Message.Msg=WM_ERASEBKGND)or(Message.Msg=LM_ERASEBKGND)then begin Message.Result:=1;Exit;end;
  if Message.Msg=WM_PRINTCLIENT then begin PresentScene(HDC(Message.WParam),0);Message.Result:=0;Exit;end;
  if(Message.Msg=WM_PAINT)or(Message.Msg=LM_PAINT)then begin
   if Message.WParam<>0 then begin
    DC:=HDC(Message.WParam);Region:=CreateRectRgn(0,0,0,0);
    try
     // LCL has already called BeginPaint. Its native paint DC contains the
     // exact dirty region; mirror it into our persistent bitmap as well.
     if GetRandomRgn(DC,Region,4)=1 then begin
      Windows.GetDCOrgEx(DC,Origin);OffsetRgn(Region,-Origin.X,-Origin.Y);
     end else if GetClipRgn(DC,Region)<>1 then begin
      Windows.GetClipBox(DC,Clip);SetRectRgn(Region,Clip.Left,Clip.Top,Clip.Right,Clip.Bottom);
     end;
     PresentScene(DC,Region);
    finally DeleteObject(Region);end;
    Message.Result:=0;Exit;
   end;
   Region:=CreateRectRgn(0,0,0,0);GetUpdateRgn(Handle,Region,False);
   DC:=Windows.BeginPaint(Handle,PS);
   try PresentScene(DC,Region);finally Windows.EndPaint(Handle,PS);DeleteObject(Region);end;
   Message.Result:=0;Exit;
  end;
 end;
 if FSelectionSession and(ModalResult=mrNone)and not(csDestroying in ComponentState)then begin
  if(Message.Msg=WM_WINDOWPOSCHANGING)and(Message.LParam<>0)then
   PWindowPos(Message.LParam)^.flags:=PWindowPos(Message.LParam)^.flags and not SWP_HIDEWINDOW;
 end;
 inherited WndProc(Message);
end;

const CaptureToolbarWidth=456;CaptureToolbarHeight=112;
type
  TPinForm = class(TForm)
  private
    FEditor:TImageEditor;
    FOCR:TOCRTextLayer;FOCRInstance,FOCRRevision,FOCRRequestedRevision:QWord;
    FOCRPending,FClosed:Boolean;
    procedure RequestOCR;
    procedure UpdateOCRCommands;
    procedure SetOCRVisible(Value:Boolean);
  private
    FPicture:TPaintBox;
    FToolbar:TForm;
    FHandler:TScreenshotCommand;
    FCompletion:TScreenshotCompletion;FCompleted:Boolean;
    FCompletedRevision:QWord;
    FShadow:TImageShadow;
    FOverlay:TCaptureEditOverlay;
    FColorButton:TCaptureIconButton;
    FColorSwatches:array[0..7]of TCaptureIconButton;
    FMenu:TPopupMenu;
    FTool:TAnnotationTool;
    FDrawing,FLocked,FShowTools,FMovePending,FEditing,FInteractive:Boolean;
    FPinSelected:Boolean;FPinScaleX,FPinScaleY:Double;
    FMoveDown,FMoveOrigin:TPoint;
    FZoom:Integer;
    FFrozen:TBitmap;FSourceArea,FShownViewport,FResizeStart,FResizeWindow:TRect;
    FResizeViewport:TRect;FResizeDown:TPoint;
    FResizeHandle:Integer;FResizing,FFixedDrag:Boolean;FResizeCapture:TControl;
    FToolbarBeforeResize,FShadowBeforeResize:Boolean;
    FUndoButton,FRedoButton:TSpeedButton;
    FSizeMenu,FToolbarMenu,FShadowMenu,FLockMenu,FPinMenu: TMenuItem;
    procedure DrawImage(Sender: TObject);
    procedure DrawResizePreview(TargetCanvas:TCanvas;const TargetRect:TRect);
    function ResizeWindowBounds(const Viewport:TRect):TRect;
    procedure MoveImage(Sender: TObject; Button: TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure PaintMove(Sender:TObject; Shift:TShiftState; X,Y:Integer);
    procedure PaintUp(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure CopyDoubleClick(Sender:TObject);
    procedure PickColor;
    procedure CopyImage(CloseAfter:Boolean=False;NotifySuccess:Boolean=True);
    function CompleteCapture(CaptureAction:TCaptureAction):Boolean;
    procedure CommitPin(DeferOverlay:Boolean=False);
    function SourcePoint(X,Y:Integer):TPoint;
    procedure SelectTool(Sender:TObject);
    procedure WidthChanged(Sender:TObject);
    procedure ColorPicked(Sender:TObject);
    procedure SyncColor;
    procedure UpdateToolCursor;
    procedure BuildMenu;
    procedure SyncShortcuts;
    procedure PrepareMenu(Sender:TObject);
    procedure RefreshImage;
    procedure ClosePin(Sender:TObject; var Key:Word; Shift:TShiftState);
    procedure ReleasePin(Sender:TObject; var AAction:TCloseAction);
    procedure Command(Sender:TObject);
    procedure PositionToolbar(Sender:TObject);
    procedure CloseToolbar(Sender:TObject; var AAction:TCloseAction);
    procedure PinActivated(Sender:TObject);
    procedure PinDeactivated(Sender:TObject);
    function ResizeHit(const P:TPoint):Integer;
    procedure BeginResize(Sender:TControl;Index:Integer;const P:TPoint);
    procedure UpdateResize(const P:TPoint);
    procedure EndResize;
    function CropFrozen(const Viewport:TRect):TBitmap;
    procedure OverlayDown(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
    procedure OverlayMove(Sender:TObject;Shift:TShiftState;X,Y:Integer);
    procedure OverlayUp(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
  protected
    procedure CreateWnd;override;
    function IsShortCut(var Message:TLMKey):Boolean;override;
  public
    constructor CreatePin(Image:TBitmap; const Origin:TPoint; Handler:TScreenshotCommand;Editing,ShowNow:Boolean;DesktopSource:TBitmap;const DesktopArea:TRect;Completion:TScreenshotCompletion=nil);
    destructor Destroy; override;
  end;
var NextOCRInstance:QWord;
function FindOCRTarget(const Target:TOCRCaptureTarget):TPinForm;
var I:Integer;F:TForm;
begin
  Result:=nil;if Target.Window=0 then Exit;
  for I:=0 to Screen.FormCount-1 do begin F:=Screen.Forms[I];
    if(F is TPinForm)and F.HandleAllocated and(F.Handle=Target.Window)and
      not TPinForm(F).FClosed and(TPinForm(F).FOCRInstance=Target.Instance)and
      (TPinForm(F).FEditor.Revision=Target.Revision)then Exit(TPinForm(F));
  end;
end;
function ScreenshotOCRTarget(Image:TBitmap):TOCRCaptureTarget;
var I:Integer;F:TPinForm;
begin
  FillChar(Result,SizeOf(Result),0);
  for I:=0 to Screen.FormCount-1 do if Screen.Forms[I]is TPinForm then begin
    F:=TPinForm(Screen.Forms[I]);if not F.FClosed and(F.FEditor.Bitmap=Image)then begin
      Result.Window:=F.Handle;Result.Instance:=F.FOCRInstance;Result.Revision:=F.FEditor.Revision;Exit;
    end;
  end;
end;
function ApplyScreenshotOCR(const Target:TOCRCaptureTarget;Data:TJSONObject):Boolean;
var F:TPinForm;
begin
  Result:=False;F:=FindOCRTarget(Target);if F=nil then Exit;
  F.FOCRPending:=False;F.UpdateOCRCommands;
  if F.FResizing or F.FDrawing then Exit;
  F.FOCR.LoadResult(F.FEditor.Bitmap,Data);F.FOCRRevision:=Target.Revision;
  Result:=F.FOCR.Document.Count>0;if not Result then F.FOCR.Clear;F.SetOCRVisible(Result);
end;
function FailScreenshotOCR(const Target:TOCRCaptureTarget):Boolean;
var F:TPinForm;
begin F:=FindOCRTarget(Target);Result:=F<>nil;if Result then begin F.FOCRPending:=False;F.UpdateOCRCommands;end;end;
function ScreenshotRecognizedText(Image:TBitmap):string;
var Target:TOCRCaptureTarget;F:TPinForm;
begin
  Result:='';Target:=ScreenshotOCRTarget(Image);F:=FindOCRTarget(Target);
  if(F<>nil)and(F.FOCR.Document<>nil)and(F.FOCRRevision=F.FEditor.Revision)then Result:=UTF8Encode(F.FOCR.Document.Text);
end;
function ScreenshotEditingActive:Boolean;
var I:Integer;
begin
 Result:=False;
 // The modal selector ends before its editor does. Query the real editing
 // forms so cancel, copy, close and pin cannot leave a stale capture lock.
 for I:=0 to Screen.FormCount-1 do
  if(Screen.Forms[I]is TPinForm)and not(csDestroying in Screen.Forms[I].ComponentState)and TPinForm(Screen.Forms[I]).FEditing then Exit(True);
end;
function NativeAlphaBlend(DC:HDC; X,Y,W,H:Integer; SrcDC:HDC; SX,SY,SW,SH:Integer;
  Blend:BLENDFUNCTION):BOOL; stdcall; external 'msimg32.dll' name 'AlphaBlend';
function InspectorKeyDown(Key:Word):Boolean;
begin Result:=GetAsyncKeyState(Key)<0;end;
function DesktopBounds: TRect;
begin
  Result.Left := GetSystemMetrics(SM_XVIRTUALSCREEN);
  Result.Top := GetSystemMetrics(SM_YVIRTUALSCREEN);
  Result.Right := Result.Left + GetSystemMetrics(SM_CXVIRTUALSCREEN);
  Result.Bottom := Result.Top + GetSystemMetrics(SM_CYVIRTUALSCREEN);
end;
function CaptureDCRegion(SourceDC:HDC;const Bounds:TRect):TBitmap;
var W,H:Int64;MemoryDC:HDC;Bitmap,Previous:HBITMAP;Info:Windows.TBitmapInfo;
 Pixels:Pointer;Pixel:PCardinal;I,PixelCount:PtrUInt;
begin
  Result:=nil;W:=Int64(Bounds.Right)-Bounds.Left;H:=Int64(Bounds.Bottom)-Bounds.Top;
  // A changing display configuration can briefly report an empty desktop.
  // Skip capture before allocating a bitmap or requesting a screen DC.
  if(W<=0)or(H<=0)or(W>MaxInt)or(H>MaxInt)or(W*H>MaxInt div 4)then Exit;
  if SourceDC=0 then begin SetLastError(ERROR_INVALID_HANDLE);RaiseLastOSError;end;
  MemoryDC:=0;Bitmap:=0;Previous:=0;Pixels:=nil;
  try
    FillChar(Info,SizeOf(Info),0);Info.bmiHeader.biSize:=SizeOf(Info.bmiHeader);
    Info.bmiHeader.biWidth:=Integer(W);Info.bmiHeader.biHeight:=-Integer(H);
    Info.bmiHeader.biPlanes:=1;Info.bmiHeader.biBitCount:=32;Info.bmiHeader.biCompression:=BI_RGB;
    MemoryDC:=Windows.CreateCompatibleDC(SourceDC);
    if MemoryDC=0 then RaiseLastOSError;
    Bitmap:=Windows.CreateDIBSection(SourceDC,Info,DIB_RGB_COLORS,Pixels,0,0);
    if(Bitmap=0)or(Pixels=nil)then RaiseLastOSError;
    Previous:=Windows.SelectObject(MemoryDC,Bitmap);
    if(Previous=0)or(Previous=HBITMAP(-1))then RaiseLastOSError;
    PixelCount:=PtrUInt(W)*PtrUInt(H);
    // A virtual desktop may contain gaps between displays. Initialize pixels
    // before capture, and never let undefined BGRX bytes become image alpha.
    Windows.GdiFlush;FillChar(Pixels^,PixelCount*4,0);
    // LCLIntf.BitBlt treats 32-bpp DCs as alpha images. Screen capture needs
    // the native RGB copy, matching the recorder's explicit top-down DIB.
    if not Windows.BitBlt(MemoryDC,0,0,Integer(W),Integer(H),SourceDC,
      Bounds.Left,Bounds.Top,SRCCOPY or $40000000)then RaiseLastOSError;
    if not Windows.GdiFlush then RaiseLastOSError;
    Pixel:=PCardinal(Pixels);
    for I:=0 to PixelCount-1 do begin Pixel^:=Pixel^or $FF000000;Inc(Pixel);end;
    Windows.SelectObject(MemoryDC,Previous);Previous:=0;
    Result:=TBitmap.Create;
    try
      // Transfer a completed surface, rather than bypassing the change/cache
      // notifications of a previously materialized LCL bitmap Canvas.
      Result.Handle:=Bitmap;Bitmap:=0;Result.Transparent:=False;
    except FreeAndNil(Result);raise;end;
  finally
    if(Previous<>0)and(Previous<>HBITMAP(-1))then Windows.SelectObject(MemoryDC,Previous);
    if Bitmap<>0 then Windows.DeleteObject(Bitmap);
    if MemoryDC<>0 then Windows.DeleteDC(MemoryDC);
  end;
end;
function CaptureRectangle(const Bounds: TRect): TBitmap;
var DC:HDC;W,H:Int64;
begin
 Result:=nil;W:=Int64(Bounds.Right)-Bounds.Left;H:=Int64(Bounds.Bottom)-Bounds.Top;
 if(W<=0)or(H<=0)or(W>MaxInt)or(H>MaxInt)or(W*H>MaxInt div 4)then Exit;
 DC:=Windows.GetDC(0);
 if DC=0 then RaiseLastOSError;
 try Result:=CaptureDCRegion(DC,Bounds);
 finally Windows.ReleaseDC(0,DC);end;
end;
function CreateSelectionShade(Image:TBitmap):TBitmap;
begin Result:=DimScreenshotBackdrop(Image);end;
constructor TScreenSelector.CreateSelector(Mode:TSelectMode;Source:TBitmap;SourceX:Integer;SourceY:Integer);
var B:TButton; I:Integer;
const Captions:array[0..4] of string=('复制','保存','识别文字','贴到屏幕','取消');
begin
  inherited CreateNew(nil);
  PopupMode:=pmExplicit;PopupParent:=nil;
  FMode := Mode; FAction := caNone;FHex:=True;FInspect:=Mode in[smScreenshot,smColor];
  if Source=nil then begin FBounds:=DesktopBounds;FDesktop:=CaptureRectangle(FBounds);end
  else begin
   FBounds:=Types.Rect(SourceX,SourceY,SourceX+Source.Width,SourceY+Source.Height);
   if(Source.Width<=0)or(Source.Height<=0)then Exit;
   FDesktop:=TBitmap.Create;FDesktop.Assign(Source);
  end;
  if(FDesktop=nil)or(FDesktop.Width<=0)or(FDesktop.Height<=0)then Exit;
  FDimmed:=CreateSelectionShade(FDesktop);
  BorderStyle := bsNone; ShowInTaskbar := stNever; FormStyle := fsSystemStayOnTop;
  Scaled := False; Position := poDesigned; KeyPreview := True; DoubleBuffered := False;
  SetBounds(FBounds.Left,FBounds.Top,FDesktop.Width,FDesktop.Height);
  Cursor := crCross; Font.Name := 'Microsoft YaHei UI'; Font.Size := 10;
  OnPaint := @PaintScreen; OnMouseDown := @PointerDown; OnMouseMove := @PointerMove;
  OnMouseUp := @PointerUp; OnKeyDown := @KeyPressed;
  FToolbar := TPanel.Create(Self); FToolbar.Parent := Self;
  FToolbar.Color := $00251B11; FToolbar.BevelOuter := bvNone;
  FToolbar.SetBounds(0,0,430,44); FToolbar.Visible := False;
  for I := 0 to 4 do
  begin
    B := TButton.Create(Self); B.Parent := FToolbar; B.Caption := Captions[I];
    B.SetBounds(8+I*84,6,78,32); B.Tag := I; B.OnClick := @ChooseAction;
  end;
  FStartLive := TButton.Create(Self); FStartLive.Parent := Self;
  FStartLive.Caption := Tr('开始推流'); FStartLive.Tag := 5;
  FStartLive.OnClick := @ChooseAction; FStartLive.Visible := False;
  FPointer:=Types.Point(0,0);FLookupPointer:=Types.Point(Low(Integer),Low(Integer));
  FScene:=TBitmap.Create;FScene.SetSize(FDesktop.Width,FDesktop.Height);FScene.Canvas.Font.Assign(Font);
  FSample:=TBitmap.Create;FSample.SetSize(17,17);FFramePending:=True;
  FInspectorTimer:=TTimer.Create(Self); FInspectorTimer.Enabled:=False;
  FInspectorTimer.Interval:=16; FInspectorTimer.OnTimer:=@PollInspector;
end;
procedure TScreenSelector.UpdateWindowTarget(X,Y:Integer);
var Target:TCaptureWindowTarget;R:TRect;
begin
 if(FMode=smColor)or FDragging or FSelected then Exit;
 Target:=QueryWindowTarget(Types.Point(X+FBounds.Left,Y+FBounds.Top));
 if Target.Window<>0 then begin
  R:=Target.Bounds;OffsetRect(R,-FBounds.Left,-FBounds.Top);
  if not IntersectRect(Target.Bounds,R,Types.Rect(0,0,FDesktop.Width,FDesktop.Height))then Target.Window:=0;
 end;
 if(Target.Window<>FHoverTarget.Window)or not EqualRect(Target.Bounds,FHoverTarget.Bounds)then begin FHoverTarget:=Target;FFramePending:=True;end;
end;
destructor TScreenSelector.Destroy;
begin FreeAndNil(FSample);FreeAndNil(FScene);FreeAndNil(FDesktop);FreeAndNil(FDimmed);inherited Destroy;end;
function TScreenSelector.CornerAt(X,Y:Integer):Integer;
begin
  Result := 0;
  if not FSelected then Exit;
  if (Abs(X-FSelection.Left)<=8) and (Abs(Y-FSelection.Top)<=8) then Result:=1
  else if (Abs(X-FSelection.Right)<=8) and (Abs(Y-FSelection.Top)<=8) then Result:=2
  else if (Abs(X-FSelection.Right)<=8) and (Abs(Y-FSelection.Bottom)<=8) then Result:=3
  else if (Abs(X-FSelection.Left)<=8) and (Abs(Y-FSelection.Bottom)<=8) then Result:=4;
end;
procedure TScreenSelector.PointerDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin
  if Button=mbRight then
  begin
    if FSelected then begin FSelected:=False; FToolbar.Hide; FStartLive.Hide; Invalidate; end
    else ModalResult:=mrCancel;
    Exit;
  end;
  if Button<>mbLeft then Exit;
  if FMode=smColor then begin FPointer:=Types.Point(EnsureRange(X,0,FDesktop.Width-1),EnsureRange(Y,0,FDesktop.Height-1));Invalidate;Exit;end;
  UpdateWindowTarget(X,Y);FWindowClick:=not FSelected and(FHoverTarget.Window<>0);
  FClickTarget:=FHoverTarget.Bounds;
  FCorner:=CornerAt(X,Y);
  FMoving:=FSelected and (FCorner=0) and Types.PtInRect(FSelection,Types.Point(X,Y));
  FOriginal:=FSelection; FDown:=Types.Point(X,Y); FAnchor:=FDown;
  case FCorner of
    1:FAnchor:=Types.Point(FSelection.Right,FSelection.Bottom);
    2:FAnchor:=Types.Point(FSelection.Left,FSelection.Bottom);
    3:FAnchor:=Types.Point(FSelection.Left,FSelection.Top);
    4:FAnchor:=Types.Point(FSelection.Right,FSelection.Top);
  end;
  FDragging:=True; FToolbar.Hide; FStartLive.Hide;if Visible then MouseCapture:=True;
  if not FMoving and (FCorner=0) then begin FSelected:=False; FSelection:=Types.Rect(X,Y,X,Y); end;
end;
procedure TScreenSelector.PointerMove(Sender:TObject; Shift:TShiftState; X,Y:Integer);
var DX,DY:Integer;
begin
  FPointer:=Types.Point(EnsureRange(X,0,FDesktop.Width-1),EnsureRange(Y,0,FDesktop.Height-1));
  FFramePending:=True;
  if not FDragging then
  begin
    if CornerAt(X,Y) in [1,3] then Cursor:=crSizeNWSE
    else if CornerAt(X,Y) in [2,4] then Cursor:=crSizeNESW
    else if FSelected and PtInRect(FSelection,Types.Point(X,Y)) then Cursor:=crSizeAll
    else Cursor:=crCross;
    Exit;
  end;
  X:=EnsureRange(X,0,ClientWidth); Y:=EnsureRange(Y,0,ClientHeight);
  if FMoving then
  begin
    DX:=EnsureRange(X-FDown.X,-FOriginal.Left,ClientWidth-FOriginal.Right);
    DY:=EnsureRange(Y-FDown.Y,-FOriginal.Top,ClientHeight-FOriginal.Bottom);
    FSelection:=Types.Rect(FOriginal.Left+DX,FOriginal.Top+DY,FOriginal.Right+DX,FOriginal.Bottom+DY);
  end
  else if FWindowClick and(Abs(X-FDown.X)<GetSystemMetrics(SM_CXDRAG))and(Abs(Y-FDown.Y)<GetSystemMetrics(SM_CYDRAG))then FSelection:=FClickTarget
  else begin FWindowClick:=False;FSelection:=Types.Rect(Min(FAnchor.X,X),Min(FAnchor.Y,Y),Max(FAnchor.X,X),Max(FAnchor.Y,Y));end;
  FFramePending:=True;
end;
procedure TScreenSelector.PointerUp(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin
  if (Button<>mbLeft) or not FDragging then Exit;
  PointerMove(Sender,Shift,X,Y); FDragging:=False;if MouseCapture then MouseCapture:=False;
  FSelected:=(FSelection.Right-FSelection.Left>=2) and (FSelection.Bottom-FSelection.Top>=2);
  if FSelected and (FMode in [smRecording,smLive]) then begin FAction:=caRegion; ModalResult:=mrOK; Exit; end;
  if FSelected and (FMode=smScreenshot) then begin FAction:=caEdit; ModalResult:=mrOK; Exit; end;
  PositionTools; Invalidate;
end;
procedure TScreenSelector.PositionTools;
var R,Area:TRect; P:TPoint; W,H:Integer;
begin
  FToolbar.Hide; FStartLive.Hide;
  if not FSelected then Exit;
  if FMode=smLive then
  begin
    W:=FSelection.Right-FSelection.Left; H:=FSelection.Bottom-FSelection.Top;
    if (W>=100) and (H>=44) then
    begin
      FStartLive.SetBounds(FSelection.Left+(W-96) div 2,FSelection.Top+(H-32) div 2,96,32);
      FStartLive.Show;
    end;
    Exit;
  end;
  P:=Types.Point(FBounds.Left+FSelection.Right,FBounds.Top+FSelection.Bottom);
  Area:=WorkAreaAt(P); OffsetRect(Area,-FBounds.Left,-FBounds.Top);
  R:=PopupBounds(Types.Point(FSelection.Right,FSelection.Bottom),430,44,Area);
  FToolbar.SetBounds(R.Left,R.Top,430,44); FToolbar.Show;
end;
procedure TScreenSelector.PaintScreen(Sender:TObject);
begin PresentScene(Canvas.Handle,0);end;
procedure TScreenSelector.RenderScene;
var R,HintRect:TRect; S:string; P:TPoint;
begin
  if FMode=smColor then FScene.Canvas.Draw(0,0,FDesktop)else FScene.Canvas.Draw(0,0,FDimmed);
  if not FSelected and not FDragging and(FHoverTarget.Window<>0)then begin
    FScene.Canvas.CopyRect(FHoverTarget.Bounds,FDesktop.Canvas,FHoverTarget.Bounds);
    FScene.Canvas.Brush.Style:=bsClear;FScene.Canvas.Pen.Color:=clRed;FScene.Canvas.Pen.Width:=2;FScene.Canvas.Rectangle(FHoverTarget.Bounds);FScene.Canvas.Brush.Style:=bsSolid;
    R:=FHoverTarget.Bounds;DrawCaptureSize(FScene.Canvas,R,ClientRect,R.Right-R.Left,R.Bottom-R.Top,96);
  end;
  if FSelected or FDragging then
  begin
    FScene.Canvas.CopyRect(FSelection,FDesktop.Canvas,FSelection);
    R:=FSelection;
    DrawCaptureSelection(FScene.Canvas,R,96);DrawCaptureSize(FScene.Canvas,R,ClientRect,R.Right-R.Left,R.Bottom-R.Top,96);
  end;
  P:=Types.Point(FPointer.X+FBounds.Left,FPointer.Y+FBounds.Top); HintRect:=WorkAreaAt(P);
  OffsetRect(HintRect,-FBounds.Left,-FBounds.Top);
  case FMode of
    smScreenshot:S:=Tr('拖动框选 · 松开后编辑 · 双击复制 · ')+EditorShortcutCaption(eaPin)+Tr(' 贴到屏幕 · ')+EditorShortcutCaption(eaCancel)+Tr(' 取消');
    smRecording:S:=Tr('单击选择窗口 · 拖动框选录屏区域 · ')+EditorShortcutCaption(eaCancel)+Tr(' 取消');
    smLive:S:=Tr('单击选择窗口 · 拖动框选直播区域 · ')+EditorShortcutCaption(eaCancel)+Tr(' 取消');
    smColor:S:=Tr('移动鼠标取色 · Ctrl+C 复制色值 · Esc 返回');
  end;
  if (FMode=smLive) and FSelected and not FStartLive.Visible then S:=Tr('请框选至少 100 × 44 的区域，再点击选框内的“开始推流”');
  FScene.Canvas.Brush.Color:=$00251B11; FScene.Canvas.Font.Color:=clWhite;
  FScene.Canvas.TextOut(HintRect.Left+20,HintRect.Top+18,S);
  if FInspect then PaintInspector;
end;
procedure TScreenSelector.PollInspector(Sender:TObject);
var ShiftNow,CopyNow:Boolean;
begin
 if FSelectionSession and(ModalResult=mrNone)and HandleAllocated then begin
  if not IsWindowVisible(Handle)or IsIconic(Handle)then ShowWindow(Handle,SW_SHOWNOACTIVATE);
  if(GetWindowLongPtrW(Handle,GWL_EXSTYLE)and WS_EX_TOPMOST)=0 then
   SetWindowPos(Handle,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
 end;
 if FMode in[smScreenshot,smColor]then begin
  ShiftNow:=EditorInspectorSubkeyDown(eaColorFormat,@InspectorKeyDown);
  CopyNow:=EditorInspectorSubkeyDown(eaColorCopy,@InspectorKeyDown)or(InspectorKeyDown(VK_CONTROL)and InspectorKeyDown(Ord('C'))and not InspectorKeyDown(VK_MENU));
  if GetForegroundWindow<>Handle then begin CopyNow:=False;ShiftNow:=False;end;
  if ShiftNow and not FShiftHeld then begin FHex:=not FHex;FFramePending:=True;end;
  if CopyNow and not FCopyHeld then CopyPointerColor;
  FShiftHeld:=ShiftNow;FCopyHeld:=CopyNow;
 end;
 RefreshFrame;
end;
function TScreenSelector.QueryWindowTarget(const P:TPoint):TCaptureWindowTarget;
begin Result:=FindCaptureWindowAt(P,Handle);end;
procedure TScreenSelector.RefreshFrame;
var P:TPoint;
begin
 P:=InspectorPointer;Dec(P.X,FBounds.Left);Dec(P.Y,FBounds.Top);
 P.X:=EnsureRange(P.X,0,FDesktop.Width-1);P.Y:=EnsureRange(P.Y,0,FDesktop.Height-1);
 // Native drag events own the anchor and selection geometry. Inspector
 // samples can lag behind those events and must never rewrite an active drag.
 if not FDragging and((P.X<>FPointer.X)or(P.Y<>FPointer.Y))then PointerMove(Self,[],P.X,P.Y);
 if not FDragging and not FSelected and((FLookupPointer.X<>P.X)or(FLookupPointer.Y<>P.Y))then begin
  UpdateWindowTarget(P.X,P.Y);FLookupPointer:=P;
 end;
 if FFramePending then begin QueueScene;FFramePending:=False;end;
end;
function TScreenSelector.SceneImage:TRect;
begin
 Result:=Types.Rect(0,0,0,0);
 if FSelected or FDragging then Result:=FSelection else if FHoverTarget.Window<>0 then Result:=FHoverTarget.Bounds;
end;
function TScreenSelector.InspectorBounds:TRect;
var Area:TRect;
begin
 Area:=WorkAreaAt(Types.Point(FPointer.X+FBounds.Left,FPointer.Y+FBounds.Top));OffsetRect(Area,-FBounds.Left,-FBounds.Top);
 Result:=CaptureInspectorBounds(FPointer,SceneImage,Area,194,250);
end;
procedure TScreenSelector.QueueScene;
var Region,Other:HRGN;R,Chrome,Area:TRect;
 procedure Add(const Box:TRect);
 var Part:HRGN;
 begin Part:=CreateRectRgn(Box.Left,Box.Top,Box.Right,Box.Bottom);try CombineRgn(Region,Region,Part,RGN_OR);finally DeleteObject(Part);end;end;
 procedure AddChrome(const Image,Paint:TRect);
 var Part,Hole:HRGN;Inner:TRect;
 begin
  Part:=CreateRectRgn(Paint.Left,Paint.Top,Paint.Right,Paint.Bottom);Inner:=Image;InflateRect(Inner,-8,-8);
  try
   if not IsRectEmpty(Inner)then begin Hole:=CreateRectRgn(Inner.Left,Inner.Top,Inner.Right,Inner.Bottom);try CombineRgn(Part,Part,Hole,RGN_DIFF);finally DeleteObject(Hole);end;end;
   CombineRgn(Region,Region,Part,RGN_OR);
  finally DeleteObject(Part);end;
 end;
begin
 if not FPainted then begin Invalidate;Exit;end;
 R:=SceneImage;Chrome:=CaptureSelectionPaintBounds(FScene.Canvas,R,ClientRect,R.Right-R.Left,R.Bottom-R.Top,96);
 Region:=CreateRectRgn(R.Left,R.Top,R.Right,R.Bottom);Other:=CreateRectRgn(FPaintedImage.Left,FPaintedImage.Top,FPaintedImage.Right,FPaintedImage.Bottom);
 try
  CombineRgn(Region,Region,Other,RGN_XOR);
  if not EqualRect(R,FPaintedImage)then begin AddChrome(R,Chrome);AddChrome(FPaintedImage,FPaintedChrome);end;
  if FInspect and((FPointer.X<>FPaintedPointer.X)or(FPointer.Y<>FPaintedPointer.Y)or(FShownHex<>FHex)or not EqualRect(R,FPaintedImage))then begin Add(InspectorBounds);Add(FPaintedInspector);end;
  Area:=WorkAreaAt(Types.Point(FPointer.X+FBounds.Left,FPointer.Y+FBounds.Top));OffsetRect(Area,-FBounds.Left,-FBounds.Top);
  if not EqualRect(Area,FPaintedArea)then begin Area.Bottom:=Area.Top+70;Add(Area);Area:=FPaintedArea;Area.Bottom:=Area.Top+70;Add(Area);end;
  InvalidateRgn(Handle,Region,False);
 finally DeleteObject(Other);DeleteObject(Region);end;
end;
procedure TScreenSelector.PresentScene(DC:HDC;Region:HRGN);
var Saved:Integer;R:TRect;
begin
 Saved:=SaveDC(FScene.Canvas.Handle);
 try
  if Region<>0 then SelectClipRgn(FScene.Canvas.Handle,Region)else SelectClipRgn(FScene.Canvas.Handle,0);
  RenderScene;
 finally RestoreDC(FScene.Canvas.Handle,Saved);end;
 if Region<>0 then Windows.GetRgnBox(Region,R)else R:=ClientRect;
 BitBlt(DC,R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top,FScene.Canvas.Handle,R.Left,R.Top,SRCCOPY);
 FPaintedImage:=SceneImage;FPaintedChrome:=CaptureSelectionPaintBounds(FScene.Canvas,FPaintedImage,ClientRect,FPaintedImage.Right-FPaintedImage.Left,FPaintedImage.Bottom-FPaintedImage.Top,96);
 if FInspect then FPaintedInspector:=InspectorBounds;
 FPaintedPointer:=FPointer;FShownHex:=FHex;
 FPaintedArea:=WorkAreaAt(Types.Point(FPointer.X+FBounds.Left,FPointer.Y+FBounds.Top));OffsetRect(FPaintedArea,-FBounds.Left,-FBounds.Top);FPainted:=True;
end;
function TScreenSelector.InspectorPointer:TPoint;
begin GetCursorPos(Result);end;
procedure TScreenSelector.WriteColorValue(const ColorValue:string);
begin WriteClipboardText(Handle,ColorValue);end;
procedure TScreenSelector.CopyPointerColor;
var P:TPoint;
begin
 P:=InspectorPointer;Dec(P.X,FBounds.Left);Dec(P.Y,FBounds.Top);
 FPointer:=Types.Point(EnsureRange(P.X,0,FDesktop.Width-1),EnsureRange(P.Y,0,FDesktop.Height-1));
 FFramePending:=True;
 try WriteColorValue(PixelColorText(FDesktop.Canvas.Pixels[FPointer.X,FPointer.Y],FHex));ShowCopyFeedback(Self,True);
 except on E:Exception do ShowCopyFeedback(Self,False,NativeExceptionMessage(E));end;
end;
procedure TScreenSelector.PaintInspector;
var R,Area,Source,Target:TRect; P:TPoint;  C:TColor; X,Y:Integer;KeyHint:string;Style:TTextStyle;
begin
  FScene.Canvas.Pen.Width:=1;
  P:=Types.Point(FPointer.X+FBounds.Left,FPointer.Y+FBounds.Top); Area:=WorkAreaAt(P);
  Types.OffsetRect(Area,-FBounds.Left,-FBounds.Top);
  if FSelected or FDragging then Source:=FSelection else Source:=FHoverTarget.Bounds;
  R:=CaptureInspectorBounds(FPointer,Source,Area,194,250);
  FScene.Canvas.Brush.Color:=$00251B11; FScene.Canvas.FillRect(R); FScene.Canvas.Pen.Color:=$00807763; FScene.Canvas.Rectangle(R);
  FSample.Canvas.Brush.Color:=clBlack;FSample.Canvas.FillRect(0,0,17,17);
    Source:=Types.Rect(Max(0,FPointer.X-8),Max(0,FPointer.Y-8),Min(FDesktop.Width,FPointer.X+9),Min(FDesktop.Height,FPointer.Y+9));
    Target:=Types.Rect(Source.Left-FPointer.X+8,Source.Top-FPointer.Y+8,Source.Right-FPointer.X+8,Source.Bottom-FPointer.Y+8);
    FSample.Canvas.CopyRect(Target,FDesktop.Canvas,Source);
    FScene.Canvas.CopyRect(Types.Rect(R.Left+12,R.Top+10,R.Left+182,R.Top+180),FSample.Canvas,Types.Rect(0,0,17,17));

  X:=R.Left+12+80; Y:=R.Top+10+80; FScene.Canvas.Brush.Style:=bsClear; FScene.Canvas.Pen.Color:=clBlack;
  FScene.Canvas.Rectangle(X-1,Y-1,X+11,Y+11); FScene.Canvas.Pen.Color:=clWhite; FScene.Canvas.Rectangle(X,Y,X+10,Y+10);
  FScene.Canvas.Brush.Style:=bsSolid; FScene.Canvas.Brush.Color:=$00251B11; FScene.Canvas.Font.Color:=clWhite;
  FScene.Canvas.TextOut(R.Left+12,R.Top+184,PixelPosition(FPointer,FBounds));
  C:=FDesktop.Canvas.Pixels[FPointer.X,FPointer.Y]; FScene.Canvas.Brush.Color:=C;
  FScene.Canvas.FillRect(R.Left+12,R.Top+207,R.Left+25,R.Top+220); FScene.Canvas.Brush.Color:=$00251B11;
  FScene.Canvas.TextOut(R.Left+32,R.Top+203,PixelColorText(C,FHex));
  FScene.Canvas.Font.Size:=8; FScene.Canvas.Font.Color:=$00B9ACA0;
  KeyHint:=Tr('Ctrl+C 复制色值')+' · '+EditorShortcutCaption(eaColorFormat)+Tr(' 切换');
  Source:=Types.Rect(R.Left+12,R.Top+228,R.Right-8,R.Bottom-3);Style:=FScene.Canvas.TextStyle;Style.SingleLine:=True;Style.EndEllipsis:=True;Style.Clipping:=True;
  FScene.Canvas.TextRect(Source,Source.Left,Source.Top,KeyHint,Style);FScene.Canvas.Font.Size:=10;
end;
procedure TScreenSelector.KeyPressed(Sender:TObject; var Key:Word; Shift:TShiftState);
begin
  if(FMode=smColor)and(Key=VK_ESCAPE)then begin ModalResult:=mrCancel;Key:=0;Exit;end;
  if EditorShortcutMatches(eaCancel,Key,Shift)then begin ModalResult:=mrCancel;Key:=0;Exit;end;
  if(FMode in[smScreenshot,smColor])and not FSelected and(Key=Ord('C'))and(Shift=[ssCtrl])then begin
   if not FCopyHeld then CopyPointerColor;FCopyHeld:=True;Key:=0;Exit;
  end;
  if not FSelected then Exit;
  if FMode=smLive then Exit;
  if EditorShortcutMatches(eaConfirm,Key,Shift)or EditorShortcutMatches(eaCopy,Key,Shift)then FAction:=caCopy
  else if EditorShortcutMatches(eaSave,Key,Shift)then FAction:=caSave
  else if EditorShortcutMatches(eaOCR,Key,Shift)then FAction:=caOcr
  else if EditorShortcutMatches(eaPin,Key,Shift)then FAction:=caPin
  else Exit;
  ModalResult:=mrOK; Key:=0;
end;
procedure TScreenSelector.ChooseAction(Sender:TObject);
begin
  case TControl(Sender).Tag of
    0:FAction:=caCopy; 1:FAction:=caSave; 2:FAction:=caOcr; 3:FAction:=caPin;
    4:begin ModalResult:=mrCancel; Exit; end;
    5:FAction:=caRegion;
  end;
  ModalResult:=mrOK;
end;
function TScreenSelector.Execute(out Bounds:TRect; out Image:TBitmap):TCaptureAction;
begin
  Image:=nil;Bounds:=Types.Rect(0,0,0,0);Result:=caNone;
  if(FDesktop=nil)or(FDesktop.Width<=0)or(FDesktop.Height<=0)or(FInspectorTimer=nil)then Exit;
  FSelectionSession:=True;FInspectorTimer.Enabled:=True;
  try
    if ShowModal<>mrOK then Exit;
  finally FSelectionSession:=False;FInspectorTimer.Enabled:=False; end;
  if not(FAction in[caEdit,caOcr])then Hide;
  if(FSelection.Right<=FSelection.Left)or(FSelection.Bottom<=FSelection.Top)then Exit;
  Bounds:=FSelection; OffsetRect(Bounds,FBounds.Left,FBounds.Top);
  Result:=FAction;
  if FMode=smScreenshot then
  begin
    Image:=TBitmap.Create; Image.SetSize(FSelection.Right-FSelection.Left,FSelection.Bottom-FSelection.Top);
    Image.Canvas.CopyRect(Types.Rect(0,0,Image.Width,Image.Height),FDesktop.Canvas,FSelection);
  end;
end;
constructor TRegionFrame.CreateFrame(const Bounds:TRect; FrameColor:TColor);
var Outer,Inner:HRGN;
begin
  inherited CreateNew(nil); FColor:=FrameColor;
  BorderStyle:=bsNone; FormStyle:=fsSystemStayOnTop; ShowInTaskbar:=stNever;PopupMode:=pmExplicit;PopupParent:=nil;
  Position:=poDesigned; Scaled:=False; OnPaint:=@PaintFrame;
  SetBounds(Bounds.Left-3,Bounds.Top-3,Bounds.Right-Bounds.Left+6,Bounds.Bottom-Bounds.Top+6);
  Outer:=CreateRectRgn(0,0,Width,Height); Inner:=CreateRectRgn(3,3,Width-3,Height-3);
  CombineRgn(Outer,Outer,Inner,RGN_DIFF); DeleteObject(Inner); SetWindowRgn(Handle,Outer,False);
  SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE) or WS_EX_TRANSPARENT or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
  ShowWindow(Handle,SW_SHOWNOACTIVATE);
end;
procedure TRegionFrame.PaintFrame(Sender:TObject);
begin Canvas.Brush.Color:=FColor; Canvas.FillRect(ClientRect); end;
{$I pinform.inc}
procedure TScreenSelector.EditSelection(Image:TBitmap;Handler:TScreenshotCommand;Completion:TScreenshotCompletion;ShowNow:Boolean;RequestOCR:Boolean);
var F:TPinForm;
begin
  F:=TPinForm.CreatePin(Image,Types.Point(FBounds.Left+FSelection.Left,FBounds.Top+FSelection.Top),Handler,True,ShowNow,FDesktop,FBounds,Completion);
  try
   if ShowNow then begin
    RedrawWindow(F.FOverlay.Handle,nil,0,RDW_INVALIDATE or RDW_UPDATENOW or RDW_ALLCHILDREN or RDW_NOERASE);
    RedrawWindow(F.Handle,nil,0,RDW_INVALIDATE or RDW_UPDATENOW or RDW_ALLCHILDREN or RDW_NOERASE);
   end;
  finally Hide;end;
  if RequestOCR then F.RequestOCR;
end;
procedure PinImage(Image:TBitmap);
var P:TPoint;
begin GetCursorPos(P); TPinForm.CreatePin(Image,P,nil,False,True,nil,DesktopBounds); end;
procedure ShowScreenshot(Image:TBitmap; Handler:TScreenshotCommand);
var P:TPoint;
begin GetCursorPos(P); TPinForm.CreatePin(Image,P,Handler,False,True,nil,DesktopBounds); end;
procedure ShowScreenshotAt(Image:TBitmap; const Origin:TPoint; Handler:TScreenshotCommand;ShowNow:Boolean);
begin TPinForm.CreatePin(Image,Origin,Handler,False,ShowNow,nil,DesktopBounds);end;
procedure EditScreenshotAt(Image:TBitmap; const Origin:TPoint; Handler:TScreenshotCommand;ShowNow:Boolean);
begin TPinForm.CreatePin(Image,Origin,Handler,True,ShowNow,nil,DesktopBounds);end;
procedure EditScreenshotAt(Image:TBitmap;const Origin:TPoint;Handler:TScreenshotCommand;ShowNow:Boolean;DesktopSource:TBitmap;const DesktopOrigin:TPoint);
var Area:TRect;
begin
  if DesktopSource=nil then Area:=DesktopBounds else Area:=Types.Rect(DesktopOrigin.X,DesktopOrigin.Y,DesktopOrigin.X+DesktopSource.Width,DesktopOrigin.Y+DesktopSource.Height);
  TPinForm.CreatePin(Image,Origin,Handler,True,ShowNow,DesktopSource,Area);
end;
end.
