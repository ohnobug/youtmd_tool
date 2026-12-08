unit V16Scrollbars;
{$mode objfpc}{$H+}
interface
uses Classes,SysUtils,Types,Math,Windows,Controls,Forms,Graphics;

const V16ThumbWidth=3;V16ActiveThumbWidth=5;

procedure DrawV16Scrollbar(DC:HDC;const Bar,Thumb:TRect;Background:TColor;
  DPI:Integer;Hover,Dragging:Boolean);

type
  { Skins the existing native scrollbar, retaining the list's own scroll range,
    wheel handling, keyboard navigation and accessibility information. }
  TV16NativeScrollbar=class
  private
    FControl:TWinControl;
    FWindow:HWND;
    FOldProc:WNDPROC;
    FHover,FDragging:Boolean;
    FDragOffset:Integer;
    function DPI:Integer;
    function WindowPoint(LP:LPARAM;ClientCoordinates:Boolean):TPoint;
    procedure Hover(Value:Boolean);
    procedure ReleasePointer;
    procedure ScrollTo(Value:Integer);
    procedure PointerMove(const P:TPoint);
    function Message(Msg:UINT;WP:WPARAM;LP:LPARAM;out Value:LRESULT):Boolean;
    procedure Paint;
    procedure Draw(DC:HDC);
  public
    constructor Create(Control:TWinControl);
    destructor Destroy;override;
    function Geometry(out Bar,Track,Thumb:TRect):Boolean;
    property Dragging:Boolean read FDragging;
  end;

implementation
uses CommCtrl,ComCtrls;
type TControlAccess=class(TWinControl);
const SkinProperty='OWC.V16.ScrollSkin';NonClientLeave=$02A2;

procedure DrawV16Scrollbar(DC:HDC;const Bar,Thumb:TRect;Background:TColor;
  DPI:Integer;Hover,Dragging:Boolean);
var C:TCanvas;R:TRect;W,Saved:Integer;
begin
  if DC=0 then Exit;
  Saved:=SaveDC(DC);C:=TCanvas.Create;
  try
    C.Handle:=DC;C.Brush.Color:=Background;C.Pen.Style:=psClear;C.FillRect(Bar);
    W:=Max(2,MulDiv(V16ThumbWidth,DPI,96));
    if Hover or Dragging then W:=Max(2,MulDiv(V16ActiveThumbWidth,DPI,96));
    W:=Min(W,Bar.Right-Bar.Left-2);if W<=0 then Exit;
    R:=Thumb;R.Left:=(Bar.Left+Bar.Right-W)div 2;R.Right:=R.Left+W;
    C.Brush.Color:=$CEBEB1;if Hover then C.Brush.Color:=$B09683;
    if Dragging then C.Brush.Color:=$B88460;
    C.RoundRect(R.Left,R.Top,R.Right,R.Bottom,W,W);
  finally C.Handle:=0;C.Free;RestoreDC(DC,Saved);end;
end;

function ScrollInfo(Wnd:HWND;out Info:TScrollInfo):Boolean;
begin
  FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);Info.fMask:=SIF_RANGE or SIF_PAGE or SIF_POS;
  Result:=GetScrollInfo(Wnd,SB_VERT,Info);
end;

function SkinProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Skin:TV16NativeScrollbar;
begin
  Skin:=TV16NativeScrollbar(GetPropW(Wnd,SkinProperty));
  if Skin=nil then Exit(DefWindowProcW(Wnd,Msg,WP,LP));
  if Skin.Message(Msg,WP,LP,Result)then Exit;
  Result:=CallWindowProcW(Skin.FOldProc,Wnd,Msg,WP,LP);
  if(Msg=WM_PRINT)and((LP and PRF_NONCLIENT)<>0)then Skin.Draw(HDC(WP))
  else if(Msg=WM_NCPAINT)or(Msg=WM_PAINT)or(Msg=WM_NCACTIVATE)or
    (Msg=WM_SIZE)or(Msg=WM_STYLECHANGED)or(Msg=WM_VSCROLL)or
    (Msg=WM_MOUSEWHEEL)or(Msg=WM_KEYDOWN)or(Msg=WM_SETREDRAW)or
    (Msg=LVM_SCROLL)or(Msg=LVM_ENSUREVISIBLE)or(Msg=LVM_SETITEMCOUNT)or
    (Msg=LVM_INSERTITEMW)or(Msg=LVM_INSERTITEMA)or(Msg=LVM_DELETEITEM)or
    (Msg=LVM_DELETEALLITEMS)then Skin.Paint;
end;

constructor TV16NativeScrollbar.Create(Control:TWinControl);
begin
  inherited Create;FControl:=Control;FWindow:=Control.Handle;
  SetPropW(FWindow,SkinProperty,THandle(Self));
  FOldProc:=WNDPROC(SetWindowLongPtrW(FWindow,GWLP_WNDPROC,PtrInt(@SkinProc)));
end;

destructor TV16NativeScrollbar.Destroy;
begin
  ReleasePointer;
  if IsWindow(FWindow)then begin
    SetWindowLongPtrW(FWindow,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(FWindow,SkinProperty);
  end;
  inherited;
end;

function TV16NativeScrollbar.DPI:Integer;
var F:TCustomForm;
begin F:=GetParentForm(FControl);Result:=96;if F<>nil then Result:=F.PixelsPerInch;end;

function TV16NativeScrollbar.Geometry(out Bar,Track,Thumb:TRect):Boolean;
var W:TRect;Origin:TPoint;Info:TScrollInfo;H,Size,Travel,Limit,Inset:Integer;
begin
  Bar:=Types.Rect(0,0,0,0);Track:=Bar;Thumb:=Bar;Result:=False;
  if not IsWindow(FWindow)or((GetWindowLongPtrW(FWindow,GWL_STYLE)and WS_VSCROLL)=0)or
    not ScrollInfo(FWindow,Info)then Exit;
  Limit:=Info.nMax-Integer(Info.nPage)+1-Info.nMin;if Limit<=0 then Exit;
  GetWindowRect(FWindow,W);Origin:=Types.Point(0,0);Windows.ClientToScreen(FWindow,Origin);
  Bar:=Types.Rect(Origin.X-W.Left+FControl.ClientWidth,Origin.Y-W.Top,
    W.Right-W.Left-(Origin.X-W.Left),Origin.Y-W.Top+FControl.ClientHeight);
  if Bar.Right<=Bar.Left then Exit;
  Track:=Bar;Inset:=Max(1,MulDiv(2,DPI,96));Inc(Track.Top,Inset);Dec(Track.Bottom,Inset);
  H:=Max(1,Track.Bottom-Track.Top);
  Size:=Min(H,Max(MulDiv(24,DPI,96),Round(H*Info.nPage/Max(1,Info.nMax-Info.nMin+1))));
  Travel:=H-Size;Thumb:=Bar;Thumb.Top:=Track.Top+Round(Travel*(Info.nPos-Info.nMin)/Limit);
  Thumb.Bottom:=Thumb.Top+Size;Result:=True;
end;

procedure TV16NativeScrollbar.Draw(DC:HDC);
var Bar,Track,Thumb:TRect;
begin
  if Geometry(Bar,Track,Thumb)then
    DrawV16Scrollbar(DC,Bar,Thumb,TControlAccess(FControl).Color,DPI,FHover,FDragging);
end;

procedure TV16NativeScrollbar.Paint;
var DC:HDC;
begin
  if not IsWindow(FWindow)or not IsWindowVisible(FWindow)then Exit;
  DC:=GetWindowDC(FWindow);if DC=0 then Exit;
  try Draw(DC);finally ReleaseDC(FWindow,DC);end;
end;

function TV16NativeScrollbar.WindowPoint(LP:LPARAM;ClientCoordinates:Boolean):TPoint;
var W:TRect;
begin
  Result:=Types.Point(SmallInt(LOWORD(LP)),SmallInt(HIWORD(LP)));
  if ClientCoordinates then Windows.ClientToScreen(FWindow,Result);
  GetWindowRect(FWindow,W);Dec(Result.X,W.Left);Dec(Result.Y,W.Top);
end;

procedure TV16NativeScrollbar.Hover(Value:Boolean);
begin if FHover=Value then Exit;FHover:=Value;Paint;end;

procedure TV16NativeScrollbar.ReleasePointer;
begin FDragging:=False;if GetCapture=FWindow then Windows.ReleaseCapture;end;

procedure TV16NativeScrollbar.ScrollTo(Value:Integer);
var Info:TScrollInfo;R:TRect;Top,RowHeight:Integer;
begin
  if not ScrollInfo(FWindow,Info)then Exit;
  Value:=EnsureRange(Value,Info.nMin,Max(Info.nMin,Info.nMax-Integer(Info.nPage)+1));
  if(FControl is TListView)and(TListView(FControl).ViewStyle=vsReport)then begin
    // Report views scroll whole rows through LVM_SCROLL. Setting the native
    // scrollbar position alone does not move the list's actual file rows.
    Top:=SendMessageW(FWindow,LVM_GETTOPINDEX,0,0);R:=Types.Rect(LVIR_BOUNDS,0,0,0);
    if SendMessageW(FWindow,LVM_GETITEMRECT,Top,LPARAM(@R))<>0 then begin
      RowHeight:=Max(1,R.Bottom-R.Top);
      SendMessageW(FWindow,LVM_SCROLL,0,LPARAM((Value-Info.nPos)*RowHeight));
    end;
  end else SendMessageW(FWindow,WM_VSCROLL,WPARAM(SB_THUMBPOSITION)or(WPARAM(Word(Value))shl 16),0);
  Paint;
end;

procedure TV16NativeScrollbar.PointerMove(const P:TPoint);
var Bar,Track,Thumb:TRect;Info:TScrollInfo;Travel,Limit:Integer;
begin
  if not Geometry(Bar,Track,Thumb)then Exit;
  if FDragging then begin
    if not ScrollInfo(FWindow,Info)then Exit;
    Travel:=Track.Bottom-Track.Top-(Thumb.Bottom-Thumb.Top);
    Limit:=Info.nMax-Integer(Info.nPage)+1-Info.nMin;
    if Travel>0 then ScrollTo(Info.nMin+Round(EnsureRange((P.Y-FDragOffset-Track.Top)/Travel,0.0,1.0)*Limit));
  end else Hover(PtInRect(Bar,P));
end;

function TV16NativeScrollbar.Message(Msg:UINT;WP:WPARAM;LP:LPARAM;out Value:LRESULT):Boolean;
var P:TPoint;Bar,Track,Thumb:TRect;Info:TScrollInfo;Event:TTrackMouseEvent;
begin
  Result:=True;Value:=0;
  case Msg of
    WM_NCHITTEST:begin
      P:=WindowPoint(LP,False);
      if Geometry(Bar,Track,Thumb)and PtInRect(Bar,P)then Value:=HTVSCROLL else Result:=False;
    end;
    WM_NCMOUSEMOVE:begin
      P:=WindowPoint(LP,False);PointerMove(P);
      if Geometry(Bar,Track,Thumb)and PtInRect(Bar,P)then begin
        FillChar(Event,SizeOf(Event),0);Event.cbSize:=SizeOf(Event);
        Event.dwFlags:=TME_LEAVE or $10;Event.hwndTrack:=FWindow;Windows.TrackMouseEvent(@Event);
      end else Result:=False;
    end;
    NonClientLeave:Hover(False);
    WM_NCLBUTTONDOWN,WM_NCLBUTTONDBLCLK:begin
      P:=WindowPoint(LP,False);
      if not Geometry(Bar,Track,Thumb)or not PtInRect(Bar,P)then Exit(False);
      if(P.Y>=Thumb.Top)and(P.Y<Thumb.Bottom)then begin
        FDragging:=True;FDragOffset:=P.Y-Thumb.Top;FHover:=True;
        if GetForegroundWindow=GetAncestor(FWindow,2)then Windows.SetCapture(FWindow);
        Paint;
      end else if ScrollInfo(FWindow,Info)then begin
        if P.Y<Thumb.Top then ScrollTo(Info.nPos-Max(1,Integer(Info.nPage)))
        else ScrollTo(Info.nPos+Max(1,Integer(Info.nPage)));
      end;
    end;
    WM_MOUSEMOVE:if FDragging then PointerMove(WindowPoint(LP,True))else Result:=False;
    WM_LBUTTONUP,WM_NCLBUTTONUP:if FDragging then begin ReleasePointer;Paint;end else Result:=False;
    WM_CAPTURECHANGED,WM_CANCELMODE:begin ReleasePointer;Hover(False);Paint;Result:=False;end;
  else Result:=False;end;
end;
end.
