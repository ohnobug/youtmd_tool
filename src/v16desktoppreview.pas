unit V16DesktopPreview;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Types,Math,Windows,Forms,Controls,Graphics,ExtCtrls,StdCtrls,
  WidgetModel,WidgetRenderer,V16Style,AlphaWidgetRaster,ClockLayoutSession,DesktopWallpaperImage,Menus;
type
  TClockLayoutStage=class(TForm)
  private
    FSession:TClockLayoutSession;FDisplays:TClockLayoutMonitors;
    FWall:TPaintBox;FBar:TPanel;FTick:TTimer;FSelected,FDragging:TClockInstance;
    FDelta:TPoint;FMonitor:TV16Combo;FSave,FCancel:TV16Button;
    FScaleText:TPanel;FResizing:Integer;FResizeStart:TClockLayoutState;FResizeDown:TPoint;
    FBackdrop:TBitmap;FWallpaper:TDesktopWallpaperImage;FVirtual:TRect;
    FChanging:Boolean;
    FContextMenu:TPopupMenu;
    procedure ContextAction(Sender:TObject);
    function HitModel(X,Y:Integer):TClockInstance;
    procedure DrawWall(Sender:TObject);
    procedure Tick(Sender:TObject);
    procedure SaveClick(Sender:TObject);
    procedure CancelClick(Sender:TObject);
    procedure MonitorChanged(Sender:TObject);
    procedure Down(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
    procedure Move(Sender:TObject;Shift:TShiftState;X,Y:Integer);
    procedure Up(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
    procedure LayoutToolbar;
    function VisibleModel(M:TClockInstance):Boolean;
    function HandleRect(Corner:Integer):TRect;
    function CornerAt(X,Y:Integer):Integer;
  protected
    procedure LayoutToolbarForDPI(DPI:Integer);
    procedure KeyDown(var Key:Word;Shift:TShiftState);override;
    procedure DoClose(var CloseAction:TCloseAction);override;
  public
    constructor CreateEditor(AOwner:TComponent;Collection:TClockCollection;const SelectedID:string='');
    destructor Destroy;override;
    procedure SelectMonitor(Index:Integer;MoveSelected:Boolean=True);
    function WidgetRect(M:TClockInstance):TRect;
    procedure RenderScene(TargetCanvas:TCanvas);
    function ContextMenuAt(X,Y:Integer):TPopupMenu;
    property Session:TClockLayoutSession read FSession;
    property SelectedClock:TClockInstance read FSelected;
  end;
function EditClockDesktopLayout(Owner:TComponent;Collection:TClockCollection;const SelectedID:string=''):Boolean;
procedure ShowClockDesktopPreview(Owner:TComponent;Collection:TClockCollection);
implementation
uses ActionShortcuts,ClockDraftDialog;
function MonitorDPI(M:HMONITOR;Kind:Integer;out X,Y:UINT):HRESULT;stdcall;
  external 'shcore.dll' name 'GetDpiForMonitor';
constructor TClockLayoutStage.CreateEditor(AOwner:TComponent;Collection:TClockCollection;const SelectedID:string);
var I,Initial:Integer;DX,DY:UINT;R:TRect;P:TPoint;S:string;Item,DisplaysMenu:TMenuItem;
begin
  inherited CreateNew(AOwner);Name:='ClockLayoutStage';Caption:=Tr('调整时钟桌面布局');
  FResizing:=-1;
  BorderStyle:=bsNone;ShowInTaskbar:=stNever;Position:=poDesigned;Scaled:=False;KeyPreview:=True;
  PopupMode:=pmExplicit;PopupParent:=nil;DoubleBuffered:=True;Color:=clBlack;
  FSession:=TClockLayoutSession.Create(Collection);
  FBackdrop:=TBitmap.Create;FWallpaper:=TDesktopWallpaperImage.Create;
  SetLength(FDisplays,Screen.MonitorCount);FVirtual:=Screen.Monitors[0].BoundsRect;
  for I:=0 to High(FDisplays)do begin
    FDisplays[I].Bounds:=Screen.Monitors[I].BoundsRect;FDisplays[I].WorkArea:=Screen.Monitors[I].WorkareaRect;
    FDisplays[I].Primary:=Screen.Monitors[I].Primary;DX:=96;DY:=96;MonitorDPI(Screen.Monitors[I].Handle,0,DX,DY);FDisplays[I].DPI:=DX;
    R:=FDisplays[I].Bounds;FVirtual.Left:=Math.Min(FVirtual.Left,R.Left);FVirtual.Top:=Math.Min(FVirtual.Top,R.Top);
    FVirtual.Right:=Math.Max(FVirtual.Right,R.Right);FVirtual.Bottom:=Math.Max(FVirtual.Bottom,R.Bottom);
  end;
  FSelected:=FSession.Find(SelectedID);if(FSelected<>nil)and not FSelected.Enabled then FSelected:=nil;
  if FSelected=nil then for I:=0 to FSession.Count-1 do if FSession.Item(I).Enabled then begin FSelected:=FSession.Item(I);Break;end;
  Initial:=0;if FSelected<>nil then Initial:=EnsureRange(FSelected.Monitor,0,High(FDisplays));
  if FSelected<>nil then begin
    FSelected.Monitor:=Initial;
    R:=ClockLayoutBounds(FSelected,FDisplays[Initial]);
    P:=ClockLayoutClamp(Types.Point(FSelected.X,FSelected.Y),R.Right-R.Left,R.Bottom-R.Top,FDisplays[Initial].WorkArea);
    FSelected.X:=P.X;FSelected.Y:=P.Y;
  end;
  FWall:=TPaintBox.Create(Self);FWall.Name:='ClockLayoutCanvas';FWall.Parent:=Self;FWall.Align:=alClient;
  FWall.OnPaint:=@DrawWall;FWall.OnMouseDown:=@Down;FWall.OnMouseMove:=@Move;FWall.OnMouseUp:=@Up;
  FBar:=TPanel.Create(Self);FBar.Name:='ClockLayoutToolbar';FBar.Caption:='';FBar.Parent:=Self;FBar.BevelOuter:=bvNone;FBar.Color:=V16Background;FBar.ParentBackground:=False;FBar.DoubleBuffered:=True;
  FMonitor:=TV16Combo.Create(Self);FMonitor.Name:='ClockLayoutMonitor';FMonitor.Parent:=FBar;
  for I:=0 to High(FDisplays)do begin
    R:=FDisplays[I].Bounds;S:=Tr('显示器 ')+IntToStr(I+1);if FDisplays[I].Primary then S:=S+Tr(' · 主屏');
    FMonitor.Items.Add(S+' · '+IntToStr(R.Right-R.Left)+' × '+IntToStr(R.Bottom-R.Top));
  end;
  FMonitor.OnChange:=@MonitorChanged;
  // Give the readout its own native paint surface. A windowless label beside
  // the HWND combo can retain stale text when the toolbar moves or changes DPI.
  FScaleText:=TPanel.Create(Self);FScaleText.Name:='ClockLayoutScale';FScaleText.Caption:='';FScaleText.BevelOuter:=bvNone;FScaleText.ParentBackground:=False;FScaleText.Color:=V16Background;FScaleText.Parent:=FBar;FScaleText.Alignment:=taCenter;FScaleText.DoubleBuffered:=True;FScaleText.TabStop:=False;
  FSave:=TV16Button.Create(Self);FSave.Name:='ClockLayoutSave';FSave.Parent:=FBar;FSave.Caption:=Tr('保存');FSave.Primary:=True;FSave.OnClick:=@SaveClick;
  FCancel:=TV16Button.Create(Self);FCancel.Name:='ClockLayoutCancel';FCancel.Parent:=FBar;FCancel.Caption:=Tr('取消');FCancel.OnClick:=@CancelClick;
  // Neither Default nor Cancel is set: disabled/remapped Enter/Esc must remain disabled.
  FContextMenu:=TPopupMenu.Create(Self);FContextMenu.Name:='ClockLayoutContext';FContextMenu.AutoPopup:=False;
  for I:=0 to 3 do begin Item:=TMenuItem.Create(FContextMenu);Item.Tag:=I;
    case I of 0:Item.Caption:=Tr('配置此时钟');1:Item.Caption:=Tr('锁定位置');2:Item.Caption:=Tr('鼠标穿透');3:Item.Caption:=Tr('删除');end;
    Item.OnClick:=@ContextAction;FContextMenu.Items.Add(Item);
  end;
  DisplaysMenu:=TMenuItem.Create(FContextMenu);DisplaysMenu.Caption:=Tr('移动到显示器');FContextMenu.Items.Add(DisplaysMenu);
  for I:=0 to High(FDisplays)do begin
    Item:=TMenuItem.Create(FContextMenu);Item.Caption:=Tr('屏 ')+IntToStr(I+1);if FDisplays[I].Primary then Item.Caption:=Item.Caption+Tr(' · 主屏');
    Item.Tag:=1000+I;Item.RadioItem:=True;Item.OnClick:=@ContextAction;DisplaysMenu.Add(Item);
  end;
  SelectMonitor(Initial,False);
  FTick:=TTimer.Create(Self);FTick.Interval:=200;FTick.OnTimer:=@Tick;
end;
destructor TClockLayoutStage.Destroy;
begin
  if FTick<>nil then FTick.Enabled:=False;if FDragging<>nil then SetCaptureControl(nil);
  FWallpaper.Free;FBackdrop.Free;FSession.Free;inherited;
end;
procedure TClockLayoutStage.LayoutToolbar;
begin LayoutToolbarForDPI(FDisplays[FMonitor.ItemIndex].DPI);end;
procedure TClockLayoutStage.LayoutToolbarForDPI(DPI:Integer);
var D,W,H,Gap,BW,CH,TopY,ScaleWidth:Integer;R:TRect;
begin
  D:=Max(48,DPI);PixelsPerInch:=D;Font.Name:=UIFontName;Font.Height:=-MulDiv(13,D,96);
  FMonitor.LayoutDPI:=D;
  Gap:=MulDiv(10,D,96);BW:=MulDiv(74,D,96);CH:=MulDiv(31,D,96);ScaleWidth:=MulDiv(54,D,96);
  W:=Math.Min(ClientWidth-2*Gap,MulDiv(540,D,96));H:=CH+2*Gap;
  TopY:=Gap;if FSelected<>nil then begin R:=WidgetRect(FSelected);
    if(R.Top<H+2*Gap)and(R.Bottom>0)then TopY:=Math.Max(Gap,ClientHeight-H-Gap);
  end;
  FBar.SetBounds((ClientWidth-W)div 2,TopY,W,H);
  FCancel.SetBounds(W-Gap-BW,Gap,BW,CH);FSave.SetBounds(FCancel.Left-Gap-BW,Gap,BW,CH);
  FScaleText.SetBounds(FSave.Left-Gap-ScaleWidth,Gap,ScaleWidth,CH);
  FMonitor.SetBounds(Gap,Gap,Math.Max(1,FScaleText.Left-2*Gap),CH);
  if FSelected<>nil then FScaleText.Caption:=IntToStr(FSelected.Scale)+'%'else FScaleText.Caption:='';
  FScaleText.Invalidate;FBar.Invalidate;
  FBar.BringToFront;
  FSave.Hint:=EditorShortcutCaption(eaConfirm);FSave.ShowHint:=FSave.Hint<>'';
  FCancel.Hint:=EditorShortcutCaption(eaCancel);FCancel.ShowHint:=FCancel.Hint<>'';
end;
procedure TClockLayoutStage.SelectMonitor(Index:Integer;MoveSelected:Boolean);
var Old:Integer;R:TRect;
begin
  if Length(FDisplays)=0 then Exit;Index:=EnsureRange(Index,0,High(FDisplays));
  if MoveSelected and(FSelected<>nil)then begin
    Old:=EnsureRange(FSelected.Monitor,0,High(FDisplays));if Old<>Index then MoveClockToLayoutMonitor(FSelected,FDisplays[Old],FDisplays[Index],Index);
  end;
  FChanging:=True;try FMonitor.ItemIndex:=Index;finally FChanging:=False;end;
  R:=FDisplays[Index].Bounds;SetBounds(R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top);
  LayoutToolbar;FWallpaper.Load(R);FBackdrop.SetSize(ClientWidth,ClientHeight);FWallpaper.Paint(FBackdrop.Canvas,R,FVirtual);FWall.Invalidate;
end;
procedure TClockLayoutStage.MonitorChanged(Sender:TObject);begin if not FChanging then SelectMonitor(FMonitor.ItemIndex);end;
function TClockLayoutStage.VisibleModel(M:TClockInstance):Boolean;
begin Result:=M.Enabled and(M.Monitor=FMonitor.ItemIndex);end;
function TClockLayoutStage.WidgetRect(M:TClockInstance):TRect;
begin Result:=ClockLayoutBounds(M,FDisplays[FMonitor.ItemIndex]);end;
function TClockLayoutStage.HandleRect(Corner:Integer):TRect;
var R:TRect;P:TPoint;Size:Integer;
begin
  Result:=Types.Rect(0,0,0,0);if FSelected=nil then Exit;R:=WidgetRect(FSelected);
  case Corner of
    0:P:=Types.Point(R.Left,R.Top);1:P:=Types.Point(R.Right,R.Top);
    2:P:=Types.Point(R.Right,R.Bottom);3:P:=Types.Point(R.Left,R.Bottom);
    4:P:=Types.Point((R.Left+R.Right)div 2,R.Top);5:P:=Types.Point(R.Right,(R.Top+R.Bottom)div 2);
    6:P:=Types.Point((R.Left+R.Right)div 2,R.Bottom);else P:=Types.Point(R.Left,(R.Top+R.Bottom)div 2);
  end;
  Size:=Math.Max(8,MulDiv(8,FDisplays[FMonitor.ItemIndex].DPI,96));
  Result:=Types.Rect(P.X-Size div 2,P.Y-Size div 2,P.X+(Size+1)div 2,P.Y+(Size+1)div 2);
end;
function TClockLayoutStage.CornerAt(X,Y:Integer):Integer;
var I:Integer;
begin
  Result:=-1;if(FSelected=nil)or not VisibleModel(FSelected)then Exit;
  for I:=0 to 7 do if PtInRect(HandleRect(I),Types.Point(X,Y))then Exit(I);
end;
function TClockLayoutStage.HitModel(X,Y:Integer):TClockInstance;
var I:Integer;M:TClockInstance;
begin Result:=nil;for I:=FSession.Count-1 downto 0 do begin M:=FSession.Item(I);if VisibleModel(M)and PtInRect(WidgetRect(M),Types.Point(X,Y))then Exit(M);end;end;
function TClockLayoutStage.ContextMenuAt(X,Y:Integer):TPopupMenu;
var I:Integer;
begin
  Result:=nil;FSelected:=HitModel(X,Y);LayoutToolbar;FWall.Invalidate;
  if FSelected=nil then Exit;
  FContextMenu.Items[1].Checked:=FSelected.Locked;FContextMenu.Items[2].Checked:=FSelected.ClickThrough;
  for I:=0 to FContextMenu.Items[4].Count-1 do FContextMenu.Items[4].Items[I].Checked:=I=FSelected.Monitor;
  Result:=FContextMenu;
end;
procedure TClockLayoutStage.ContextAction(Sender:TObject);
var M:TClockInstance;R:TRect;P:TPoint;
begin
  M:=FSelected;if M=nil then Exit;
  if TMenuItem(Sender).Tag>=1000 then begin SelectMonitor(TMenuItem(Sender).Tag-1000,True);Exit;end;
  case TMenuItem(Sender).Tag of
    0:if EditClockDraft(Self,M,FSession.Source.Template(M.TemplateIndex).Name)then begin
      if not M.Enabled then FSelected:=nil else begin
        R:=WidgetRect(M);P:=ClockLayoutClamp(Types.Point(M.X,M.Y),R.Right-R.Left,R.Bottom-R.Top,FDisplays[FMonitor.ItemIndex].WorkArea);M.X:=P.X;M.Y:=P.Y;
      end;
    end;
    1:M.Locked:=not M.Locked;
    2:M.ClickThrough:=not M.ClickThrough;
    3:begin FSelected:=nil;FDragging:=nil;FResizing:=-1;SetCaptureControl(nil);FSession.Remove(M);end;
  end;
  LayoutToolbar;FWall.Invalidate;
end;
procedure TClockLayoutStage.DrawWall(Sender:TObject);
begin RenderScene(FWall.Canvas);end;
procedure TClockLayoutStage.RenderScene(TargetCanvas:TCanvas);
var I:Integer;M:TClockInstance;R:TRect;Raster:TAlphaWidgetRaster;
begin
  TargetCanvas.Draw(0,0,FBackdrop);
  for I:=0 to FSession.Count-1 do begin
    M:=FSession.Item(I);if not VisibleModel(M)then Continue;R:=WidgetRect(M);
    if(R.Right<=0)or(R.Bottom<=0)or(R.Left>=ClientWidth)or(R.Top>=ClientHeight)then Continue;
    Raster:=TAlphaWidgetRaster.Create(R.Right-R.Left,R.Bottom-R.Top);
    try Raster.Render(M,FSession.Source.Template(M.TemplateIndex),UTCNow);Raster.PaintTo(TargetCanvas,R,M.Opacity);finally Raster.Free;end;
  end;
  if(FSelected<>nil)and VisibleModel(FSelected)then begin
    R:=WidgetRect(FSelected);TargetCanvas.Pen.Color:=V16Blue;TargetCanvas.Pen.Width:=1;TargetCanvas.Brush.Style:=bsClear;TargetCanvas.Rectangle(R);
    TargetCanvas.Brush.Style:=bsSolid;TargetCanvas.Brush.Color:=clWhite;
    for I:=0 to 7 do TargetCanvas.Rectangle(HandleRect(I));
  end;
end;
procedure TClockLayoutStage.Down(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
var I:Integer;M:TClockInstance;R:TRect;Popup:TPopupMenu;P:TPoint;
begin
  if Button=mbRight then begin Popup:=ContextMenuAt(X,Y);if Popup<>nil then begin P:=FWall.ClientToScreen(Types.Point(X,Y));Popup.PopUp(P.X,P.Y);end;Exit;end;
  if Button<>mbLeft then Exit;
  I:=CornerAt(X,Y);if I>=0 then begin
    FDragging:=FSelected;FResizing:=I;FResizeStart:=ClockLayoutSnapshot(FSelected);FResizeDown:=Types.Point(X,Y);
    SetCaptureControl(FWall);FBar.Hide;Exit;
  end;
  for I:=FSession.Count-1 downto 0 do begin M:=FSession.Item(I);if not VisibleModel(M)then Continue;
    R:=WidgetRect(M);if PtInRect(R,Types.Point(X,Y))then begin
      // Locked/ClickThrough describe the saved desktop, never the editor's hit testing.
      FSelected:=M;FDragging:=M;FResizing:=-1;FDelta:=Types.Point(X-R.Left,Y-R.Top);SetCaptureControl(FWall);FBar.Hide;FWall.Invalidate;Exit;
    end;
  end;
  FSelected:=nil;LayoutToolbar;FWall.Invalidate;
end;
procedure TClockLayoutStage.Move(Sender:TObject;Shift:TShiftState;X,Y:Integer);
var Mon:TClockLayoutMonitor;R:TRect;P:TPoint;I:Integer;Resized:TClockLayoutState;
begin
  if FDragging=nil then begin
    I:=CornerAt(X,Y);if I in[0,2]then FWall.Cursor:=crSizeNWSE else if I in[1,3]then FWall.Cursor:=crSizeNESW
    else if I in[4,6]then FWall.Cursor:=crSizeNS else if I in[5,7]then FWall.Cursor:=crSizeWE else begin
      FWall.Cursor:=crDefault;for I:=FSession.Count-1 downto 0 do if VisibleModel(FSession.Item(I))and PtInRect(WidgetRect(FSession.Item(I)),Types.Point(X,Y))then begin FWall.Cursor:=crSizeAll;Break;end;
    end;Exit;
  end;
  Mon:=FDisplays[FMonitor.ItemIndex];
  if FResizing>=0 then begin
    Resized:=ClockLayoutResize(FResizeStart,FDragging.TemplateIndex,FResizing,X-FResizeDown.X,Y-FResizeDown.Y,Mon);
    FDragging.X:=Resized.X;FDragging.Y:=Resized.Y;FDragging.Scale:=Resized.Scale;
    FScaleText.Caption:=IntToStr(FDragging.Scale)+'%';FWall.Invalidate;Exit;
  end;
  R:=WidgetRect(FDragging);
  P:=ClockLayoutClamp(Types.Point(Mon.Bounds.Left+X-FDelta.X,Mon.Bounds.Top+Y-FDelta.Y),R.Right-R.Left,R.Bottom-R.Top,Mon.WorkArea);
  FDragging.X:=P.X;FDragging.Y:=P.Y;FWall.Invalidate;
end;
procedure TClockLayoutStage.Up(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
begin if FDragging=nil then Exit;Move(Sender,Shift,X,Y);FDragging:=nil;FResizing:=-1;SetCaptureControl(nil);LayoutToolbar;FBar.Show;Move(Sender,Shift,X,Y);end;
procedure TClockLayoutStage.Tick(Sender:TObject);begin FWall.Invalidate;end;
procedure TClockLayoutStage.SaveClick(Sender:TObject);begin ModalResult:=mrOK;end;
procedure TClockLayoutStage.CancelClick(Sender:TObject);begin ModalResult:=mrCancel;end;
procedure TClockLayoutStage.KeyDown(var Key:Word;Shift:TShiftState);
begin
  if FMonitor.DroppedDown then begin inherited;Exit;end;
  if Key=VK_DELETE then begin if FSelected<>nil then ContextAction(FContextMenu.Items[3]);Key:=0;Exit;end;
  if EditorShortcutMatches(eaCancel,Key,Shift)then begin ModalResult:=mrCancel;Key:=0;Exit;end;
  if EditorShortcutMatches(eaConfirm,Key,Shift)then begin ModalResult:=mrOK;Key:=0;Exit;end;
  // Native dialog/button handling must not revive the old defaults after a
  // remap or disabling the command. An open monitor list keeps its own keys.
  if Key in[VK_RETURN,VK_ESCAPE]then begin Key:=0;Exit;end;
  inherited;
end;
procedure TClockLayoutStage.DoClose(var CloseAction:TCloseAction);
begin if ModalResult<>mrOK then ModalResult:=mrCancel;inherited;end;
function EditClockDesktopLayout(Owner:TComponent;Collection:TClockCollection;const SelectedID:string):Boolean;
var F:TClockLayoutStage;I:Integer;AnyEnabled:Boolean;
begin
  Result:=False;if(Collection=nil)or(Collection.Count=0)then Exit;
  AnyEnabled:=False;for I:=0 to Collection.Count-1 do if Collection.Item(I).Enabled then begin AnyEnabled:=True;Break;end;
  if not AnyEnabled then Exit;
  F:=TClockLayoutStage.CreateEditor(Owner,Collection,SelectedID);
  try Result:=F.ShowModal=mrOK;if Result then F.Session.Commit;finally F.Free;end;
end;
procedure ShowClockDesktopPreview(Owner:TComponent;Collection:TClockCollection);
begin EditClockDesktopLayout(Owner,Collection);end;
end.
