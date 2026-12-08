unit V16ScrollBox;
{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes,SysUtils,Types,Math,Windows,Forms,Controls,Graphics,ExtCtrls,LMessages;

type
  { The native scrollbar keeps owning range/position and scrolling the children.
    Its complete nonclient area is skinned AND hit-tested here, including the
    former arrow areas, so the visible thumb and drag mapping cannot disagree. }
  TV16ScrollBox=class(TScrollBox)
  private
    FOldProc:Pointer;
    FAnimation:TTimer;
    FBottomPadding:Integer;
    FSyncPosted,FSyncing,FApplyingPosition,FHover,FDragging:Boolean;
    FDragOffset,FStartPosition,FTargetPosition:Integer;
    FStartedAt:QWord;
    FWheelRemainder:Double;
    function D(Value:Integer):Integer;
    function ContentBottom:Integer;
    function ScrollLimit:Integer;
    procedure SetBottomPadding(Value:Integer);
    procedure QueueSync;
    procedure SyncMetrics;
    procedure PaintScrollbar;
    procedure DrawScrollbar(DC:HDC);
    procedure PrintControl(DC:HDC;Flags:LPARAM;NonClient:Boolean);
    procedure AnimationTick(Sender:TObject);
    procedure SetScrollPosition(Value:Integer);
    procedure StopAnimation;
    procedure ScrollTo(Value:Integer;Smooth:Boolean);
    procedure PointerDown(const P:TPoint);
    procedure PointerMove(const P:TPoint);
    procedure PointerUp;
    procedure SetHover(Value:Boolean);
    function WindowPoint(LParam:LPARAM;ClientCoordinates:Boolean):TPoint;
    function NativeMessage(Msg:UINT;WP:WPARAM;LP:LPARAM;out ResultValue:LRESULT):Boolean;
  protected
    procedure CreateWnd;override;
    procedure DestroyWnd;override;
    procedure WndProc(var Message:TLMessage);override;
    procedure CalculateAutoRanges;override;
    procedure AlignControls(AControl:TControl;var ARect:TRect);override;
    procedure DoOnResize;override;
    function DoMouseWheel(Shift:TShiftState;WheelDelta:Integer;MousePos:TPoint):Boolean;override;
    function SystemWheelLines:Cardinal;virtual;
    procedure CapturePointer(Value:Boolean);virtual;
  public
    constructor Create(AOwner:TComponent);override;
    destructor Destroy;override;
    procedure ScrollBy(DeltaX,DeltaY:Integer);override;
    procedure RefreshScrollMetrics;
    function ScrollbarGeometry(out Bar,Track,Thumb:TRect):Boolean;
    property Scrolling:Boolean read FDragging;
  published
    property BottomPadding:Integer read FBottomPadding write SetBottomPadding default 16;
  end;

implementation

const
  ScrollProperty='OWC.V16.ScrollBox';
  SyncMessage=WM_APP+$3A7;
  AnimationMS=110;
  NonClientLeave=$02A2;

type
  TScrollBarAccess=class(TControlScrollBar);

function ScrollWindowProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var C:TV16ScrollBox;Old:Pointer;
begin
  C:=TV16ScrollBox(GetPropW(Wnd,ScrollProperty));
  if C=nil then Exit(DefWindowProcW(Wnd,Msg,WP,LP));
  Old:=C.FOldProc;
  if C.NativeMessage(Msg,WP,LP,Result)then Exit;
  Result:=CallWindowProcW(WNDPROC(Old),Wnd,Msg,WP,LP);
  if(Msg=WM_NCPAINT)or(Msg=WM_PAINT)or(Msg=WM_NCACTIVATE)or(Msg=WM_STYLECHANGED)then begin
    C.PaintScrollbar;
    { Painting must never schedule another layout pass. In particular,
      UpdateScrollbars can itself invalidate the nonclient scrollbar. }
    if Msg=WM_STYLECHANGED then C.QueueSync;
  end;
end;

constructor TV16ScrollBox.Create(AOwner:TComponent);
begin
  inherited Create(AOwner);
  FBottomPadding:=16;
  DoubleBuffered:=True;
  VertScrollBar.Smooth:=False;
  VertScrollBar.Tracking:=True;
  FAnimation:=TTimer.Create(Self);FAnimation.Enabled:=False;
  FAnimation.Interval:=16;FAnimation.OnTimer:=@AnimationTick;
end;

destructor TV16ScrollBox.Destroy;
begin
  FAnimation.Free;FAnimation:=nil;
  inherited Destroy;
end;

function TV16ScrollBox.D(Value:Integer):Integer;
var F:TCustomForm;PPI:Integer;
begin F:=GetParentForm(Self);PPI:=96;if F<>nil then PPI:=F.PixelsPerInch;Result:=MulDiv(Value,PPI,96);end;

function TV16ScrollBox.ContentBottom:Integer;
var I:Integer;C:TControl;
begin
  Result:=0;
  for I:=0 to ControlCount-1 do begin C:=Controls[I];
    if C.Visible then Result:=Max(Result,C.Top+C.Height+C.BorderSpacing.Bottom);
  end;
end;

procedure TV16ScrollBox.CalculateAutoRanges;
var Bottom:Integer;
begin
  inherited CalculateAutoRanges;
  if not VertScrollBar.Visible then Exit;
  Bottom:=ContentBottom;
  if Bottom>0 then TScrollBarAccess(VertScrollBar).InternalSetRange(Max(VertScrollBar.Range,Bottom+D(FBottomPadding)));
end;

procedure TV16ScrollBox.SetBottomPadding(Value:Integer);
begin Value:=Max(0,Value);if Value=FBottomPadding then Exit;FBottomPadding:=Value;RefreshScrollMetrics;end;

procedure TV16ScrollBox.QueueSync;
begin
  if FSyncPosted or FSyncing or not HandleAllocated or(csDestroying in ComponentState)then Exit;
  FSyncPosted:=True;PostMessageW(Handle,SyncMessage,0,0);
end;

procedure TV16ScrollBox.SyncMetrics;
var Bottom:Integer;
begin
  if FSyncing or not HandleAllocated or(csDestroying in ComponentState)then Exit;
  FSyncing:=True;
  try
    if AutoScroll then UpdateScrollbars
    else begin
      { Setting Range explicitly turns LCL AutoScroll off. Its original Page
        can still be the constructor default (80), even in a 368px viewport. }
      VertScrollBar.Page:=Max(1,Min(ClientHeight,High(TScrollBarInc)));
      if VertScrollBar.Visible then begin Bottom:=ContentBottom;
        if Bottom>0 then TScrollBarAccess(VertScrollBar).InternalSetRange(Max(VertScrollBar.Range,Bottom+D(FBottomPadding)));
      end;
      UpdateScrollbars;
    end;
    VertScrollBar.Increment:=Max(1,D(18));
  finally FSyncing:=False;end;
  PaintScrollbar;
end;

procedure TV16ScrollBox.RefreshScrollMetrics;
begin SyncMetrics;QueueSync;end;

procedure TV16ScrollBox.AlignControls(AControl:TControl;var ARect:TRect);
begin inherited AlignControls(AControl,ARect);QueueSync;end;

procedure TV16ScrollBox.DoOnResize;
begin inherited DoOnResize;QueueSync;end;

procedure TV16ScrollBox.CreateWnd;
begin
  inherited CreateWnd;
  SetPropW(Handle,ScrollProperty,THandle(Self));
  FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@ScrollWindowProc)));
  QueueSync;
end;

procedure TV16ScrollBox.DestroyWnd;
begin
  StopAnimation;FSyncPosted:=False;
  if FDragging then PointerUp;
  if HandleAllocated and(FOldProc<>nil)then begin
    SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));
    RemovePropW(Handle,ScrollProperty);FOldProc:=nil;
  end;
  inherited DestroyWnd;
end;

function TV16ScrollBox.ScrollLimit:Integer;
begin Result:=Max(0,VertScrollBar.Range-VertScrollBar.Page);end;

function TV16ScrollBox.ScrollbarGeometry(out Bar,Track,Thumb:TRect):Boolean;
var W:Windows.TRect;Origin:TPoint;H,ThumbHeight,Travel,ThumbTop,Inset:Integer;
begin
  Bar:=Types.Rect(0,0,0,0);Track:=Bar;Thumb:=Bar;
  Result:=False;
  if not HandleAllocated or not VertScrollBar.Visible or(ScrollLimit=0)then Exit;
  if(GetWindowLongPtrW(Handle,GWL_STYLE)and WS_VSCROLL)=0 then Exit;
  GetWindowRect(Handle,W);Origin:=Types.Point(0,0);Windows.ClientToScreen(Handle,Origin);
  Bar:=Types.Rect(Origin.X-W.Left+ClientWidth,Origin.Y-W.Top,W.Right-W.Left-(Origin.X-W.Left),Origin.Y-W.Top+ClientHeight);
  if Bar.Right<=Bar.Left then Exit;
  Inset:=Max(1,D(2));Track:=Bar;Inc(Track.Top,Inset);Dec(Track.Bottom,Inset);
  H:=Max(1,Track.Bottom-Track.Top);
  ThumbHeight:=Min(H,Max(D(24),Round(H*VertScrollBar.Page/Max(1,VertScrollBar.Range))));
  Travel:=H-ThumbHeight;ThumbTop:=Track.Top+Round(Travel*VertScrollBar.Position/Max(1,ScrollLimit));
  Thumb:=Types.Rect(Bar.Left,ThumbTop,Bar.Right,ThumbTop+ThumbHeight);Result:=True;
end;

procedure TV16ScrollBox.DrawScrollbar(DC:HDC);
var C:TCanvas;Bar,Track,Thumb:TRect;W,X:Integer;
begin
  if not ScrollbarGeometry(Bar,Track,Thumb)then Exit;
  C:=TCanvas.Create;
  try
    C.Handle:=DC;C.Brush.Color:=Color;C.Pen.Style:=psClear;C.FillRect(Bar);
    // Only the visible thumb is slimmed; the full native track remains an
    // accessible hit target for dragging and page clicks.
    W:=Max(2,D(4));if FHover or FDragging then W:=Max(2,D(6));W:=Min(W,Bar.Right-Bar.Left-2);
    X:=(Bar.Left+Bar.Right-W)div 2;Thumb.Left:=X;Thumb.Right:=X+W;
    C.Brush.Color:=$DACEc5;if FHover then C.Brush.Color:=$BFAA9D;if FDragging then C.Brush.Color:=$AF917E;
    C.RoundRect(Thumb.Left,Thumb.Top,Thumb.Right,Thumb.Bottom,W,W);
    C.Handle:=0;
  finally C.Free;end;
end;

procedure TV16ScrollBox.PaintScrollbar;
var DC:HDC;
begin
  if not HandleAllocated or(csDestroying in ComponentState)then Exit;
  DC:=GetWindowDC(Handle);if DC=0 then Exit;
  try DrawScrollbar(DC);finally ReleaseDC(Handle,DC);end;
end;

procedure TV16ScrollBox.PrintControl(DC:HDC;Flags:LPARAM;NonClient:Boolean);
var C:TCanvas;R,WindowBounds,ChildBounds:Windows.TRect;Origin:TPoint;Saved,I:Integer;Child:TControl;
begin
  SyncMetrics;
  C:=TCanvas.Create;
  try
    C.Handle:=DC;C.Brush.Color:=Color;
    if NonClient then begin R:=Types.Rect(0,0,Width,Height);C.FillRect(R);DrawScrollbar(DC);end
    else begin R:=ClientRect;C.FillRect(R);end;
    C.Handle:=0;
  finally C.Free;end;
  if(Flags and PRF_CHILDREN)=0 then Exit;
  GetWindowRect(Handle,WindowBounds);Origin:=Types.Point(0,0);Windows.ClientToScreen(Handle,Origin);
  for I:=0 to ControlCount-1 do begin
    Child:=Controls[I];if not Child.Visible then Continue;
    Saved:=SaveDC(DC);
    try
      if NonClient then IntersectClipRect(DC,Origin.X-WindowBounds.Left,Origin.Y-WindowBounds.Top,Origin.X-WindowBounds.Left+ClientWidth,Origin.Y-WindowBounds.Top+ClientHeight)
      else IntersectClipRect(DC,0,0,ClientWidth,ClientHeight);
      if Child is TWinControl then begin
        TWinControl(Child).HandleNeeded;GetWindowRect(TWinControl(Child).Handle,ChildBounds);
        if NonClient then OffsetViewportOrgEx(DC,ChildBounds.Left-WindowBounds.Left,ChildBounds.Top-WindowBounds.Top,nil)
        else OffsetViewportOrgEx(DC,ChildBounds.Left-Origin.X,ChildBounds.Top-Origin.Y,nil);
        IntersectClipRect(DC,0,0,Child.Width,Child.Height);
        SendMessageW(TWinControl(Child).Handle,WM_PRINT,WPARAM(DC),Flags);
      end else begin
        if NonClient then OffsetViewportOrgEx(DC,Origin.X-WindowBounds.Left+Child.Left-HorzScrollBar.Position,Origin.Y-WindowBounds.Top+Child.Top-VertScrollBar.Position,nil)
        else OffsetViewportOrgEx(DC,Child.Left-HorzScrollBar.Position,Child.Top-VertScrollBar.Position,nil);
        IntersectClipRect(DC,0,0,Child.Width,Child.Height);Child.Perform(LM_PAINT,WPARAM(DC),0);
      end;
    finally RestoreDC(DC,Saved);end;
  end;
end;

procedure TV16ScrollBox.WndProc(var Message:TLMessage);
begin
  if(Message.Msg=WM_PRINT)or(Message.Msg=WM_PRINTCLIENT)then begin
    PrintControl(HDC(Message.WParam),Message.LParam,Message.Msg=WM_PRINT);Message.Result:=1;Exit;
  end;
  inherited WndProc(Message);
end;

procedure TV16ScrollBox.SetHover(Value:Boolean);
begin if FHover=Value then Exit;FHover:=Value;PaintScrollbar;end;

function TV16ScrollBox.WindowPoint(LParam:LPARAM;ClientCoordinates:Boolean):TPoint;
var W:Windows.TRect;
begin
  Result:=Types.Point(SmallInt(LOWORD(LParam)),SmallInt(HIWORD(LParam)));
  if ClientCoordinates then Windows.ClientToScreen(Handle,Result);
  GetWindowRect(Handle,W);Dec(Result.X,W.Left);Dec(Result.Y,W.Top);
end;

procedure TV16ScrollBox.CapturePointer(Value:Boolean);
begin if Value then Windows.SetCapture(Handle)else if Windows.GetCapture=Handle then Windows.ReleaseCapture;end;

procedure TV16ScrollBox.PointerDown(const P:TPoint);
var Bar,Track,Thumb:TRect;
begin
  if not ScrollbarGeometry(Bar,Track,Thumb)then Exit;
  StopAnimation;
  if(P.Y>=Thumb.Top)and(P.Y<Thumb.Bottom)then begin FDragging:=True;FDragOffset:=P.Y-Thumb.Top;CapturePointer(True);PaintScrollbar;end
  else if P.Y<Thumb.Top then ScrollTo(VertScrollBar.Position-Max(D(18),ClientHeight-D(32)),True)
  else ScrollTo(VertScrollBar.Position+Max(D(18),ClientHeight-D(32)),True);
end;

procedure TV16ScrollBox.PointerMove(const P:TPoint);
var Bar,Track,Thumb:TRect;Travel:Integer;
begin
  if not ScrollbarGeometry(Bar,Track,Thumb)then Exit;
  if FDragging then begin Travel:=Track.Bottom-Track.Top-(Thumb.Bottom-Thumb.Top);
    if Travel>0 then SetScrollPosition(Round(EnsureRange((P.Y-FDragOffset-Track.Top)/Travel,0.0,1.0)*ScrollLimit));
  end else SetHover(PtInRect(Bar,P));
end;

procedure TV16ScrollBox.PointerUp;
begin if not FDragging then Exit;FDragging:=False;CapturePointer(False);PaintScrollbar;end;

function TV16ScrollBox.NativeMessage(Msg:UINT;WP:WPARAM;LP:LPARAM;out ResultValue:LRESULT):Boolean;
var P:TPoint;Bar,Track,Thumb:TRect;Event:TTrackMouseEvent;
begin
  Result:=True;ResultValue:=0;
  case Msg of
    SyncMessage:begin FSyncPosted:=False;SyncMetrics;end;
    WM_PRINT,WM_PRINTCLIENT:begin PrintControl(HDC(WP),LP,Msg=WM_PRINT);ResultValue:=1;end;
    WM_NCHITTEST:begin P:=WindowPoint(LP,False);if ScrollbarGeometry(Bar,Track,Thumb)and PtInRect(Bar,P)then ResultValue:=HTVSCROLL else Result:=False;end;
    WM_NCLBUTTONDOWN,WM_NCLBUTTONDBLCLK:begin P:=WindowPoint(LP,False);if ScrollbarGeometry(Bar,Track,Thumb)and PtInRect(Bar,P)then PointerDown(P)else Result:=False;end;
    WM_NCMOUSEMOVE:begin
      P:=WindowPoint(LP,False);PointerMove(P);
      if ScrollbarGeometry(Bar,Track,Thumb)and PtInRect(Bar,P)then begin
        FillChar(Event,SizeOf(Event),0);Event.cbSize:=SizeOf(Event);
        Event.dwFlags:=TME_LEAVE or $10;Event.hwndTrack:=Handle;TrackMouseEvent(Event);
        // DefWindowProc paints its themed scrollbar on hover. The custom
        // track owns this region, so do not let native arrows paint over it.
      end else Result:=False;
    end;
    NonClientLeave:begin SetHover(False);end;
    WM_MOUSEMOVE:if FDragging then PointerMove(WindowPoint(LP,True))else Result:=False;
    WM_LBUTTONUP,WM_NCLBUTTONUP:if FDragging then PointerUp else Result:=False;
    WM_CAPTURECHANGED:begin if FDragging then begin FDragging:=False;PaintScrollbar;end;Result:=False;end;
    WM_CANCELMODE:begin PointerUp;StopAnimation;Result:=False;end;
  else Result:=False;end;
end;

procedure TV16ScrollBox.SetScrollPosition(Value:Integer);
begin
  FApplyingPosition:=True;
  try VertScrollBar.Position:=EnsureRange(Value,0,ScrollLimit);finally FApplyingPosition:=False;end;
  PaintScrollbar;
end;

procedure TV16ScrollBox.StopAnimation;
begin if FAnimation<>nil then FAnimation.Enabled:=False;FTargetPosition:=VertScrollBar.Position;end;

procedure TV16ScrollBox.ScrollBy(DeltaX,DeltaY:Integer);
begin
  if not FApplyingPosition then StopAnimation;
  inherited ScrollBy(DeltaX,DeltaY);PaintScrollbar;
end;

procedure TV16ScrollBox.ScrollTo(Value:Integer;Smooth:Boolean);
begin
  Value:=EnsureRange(Value,0,ScrollLimit);
  if not Smooth or(Value=VertScrollBar.Position)then begin StopAnimation;SetScrollPosition(Value);Exit;end;
  FTargetPosition:=Value;
  SetScrollPosition(VertScrollBar.Position+Round((Value-VertScrollBar.Position)*0.25));
  FStartPosition:=VertScrollBar.Position;FStartedAt:=GetTickCount64;FAnimation.Enabled:=True;
end;

procedure TV16ScrollBox.AnimationTick(Sender:TObject);
var T,E:Double;
begin
  T:=Math.Min(1.0,(GetTickCount64-FStartedAt)/AnimationMS);E:=1-Sqr(1-T)*(1-T);
  SetScrollPosition(FStartPosition+Round((FTargetPosition-FStartPosition)*E));
  if T>=1 then FAnimation.Enabled:=False;
end;

function TV16ScrollBox.SystemWheelLines:Cardinal;
begin Result:=3;SystemParametersInfoW(SPI_GETWHEELSCROLLLINES,0,@Result,0);end;

function TV16ScrollBox.DoMouseWheel(Shift:TShiftState;WheelDelta:Integer;MousePos:TPoint):Boolean;
var Lines:Cardinal;Step,Pixels,Base:Integer;Amount:Double;
begin
  Result:=inherited DoMouseWheel(Shift,WheelDelta,MousePos);if Result then Exit;
  SyncMetrics;
  if(WheelDelta=0)or(ScrollLimit=0)then Exit(False);
  Lines:=SystemWheelLines;if Lines=0 then Exit(True);
  if Lines=High(Cardinal)then Step:=Max(D(18),ClientHeight-D(32))
  else Step:=Max(1,D(18))*Min(Lines,1000);
  Amount:=-WheelDelta/120*Step+FWheelRemainder;
  if Amount>=0 then Pixels:=Floor(Amount+1e-8)else Pixels:=Ceil(Amount-1e-8);
  FWheelRemainder:=Amount-Pixels;
  if Pixels=0 then Exit(True);
  Base:=VertScrollBar.Position;if FAnimation.Enabled and(Abs(WheelDelta)>=120)then Base:=FTargetPosition;
  if((Base<=0)and(Pixels<0))or((Base>=ScrollLimit)and(Pixels>0))then begin FWheelRemainder:=0;Exit(False);end;
  ScrollTo(Base+Pixels,Abs(WheelDelta)>=120);Result:=True;
end;

end.
