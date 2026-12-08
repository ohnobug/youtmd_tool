unit V16Style;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Types,Math,Windows,Graphics,Controls,StdCtrls,ExtCtrls,LMessages,LCLType,Forms,Spin,CommCtrl,ComCtrls,V16Scrollbars;
const
  V16Background=TColor($FBF8F6);V16Sidebar=TColor($F8F3F0);
  V16Border=TColor($EFE8E3);V16InputBorder=TColor($E9E1DB);
  V16Text=TColor($3B2B20);V16Muted=TColor($98877B);V16Blue=TColor($E97539);
  V16Selection=TColor($FCE9DF);V16SelectedInk=TColor($C95F24);
type
  TV16WindowGlyph=(wgNone,wgMinimize,wgClose);
  TV16SpinEdit=class(TSpinEdit)
  private FOldProc:Pointer;
  protected procedure WndProc(var M:TLMessage);override;
    procedure CreateWnd;override;procedure DestroyWnd;override;
  end;
  TV16Edit=class(TEdit)
  public constructor Create(AOwner:TComponent);override;
  end;
  TV16NumberEdit=class(TV16Edit)
  private FMinimum,FMaximum:Integer;
    function GetValue:Integer;
  public property Value:Integer read GetValue;
  end;
  TV16ListView=class(TListView)
  private FOldProc:Pointer;FScrollbar:TV16NativeScrollbar;
    function GetScrollbarDragging:Boolean;
    procedure DrawBackground(DC:HDC);
  protected procedure CreateWnd;override;procedure DestroyWnd;override;
  public property ScrollbarDragging:Boolean read GetScrollbarDragging;
  end;
  TV16PageControl=class(TPageControl)
  private FOldProc:Pointer;procedure Draw(DC:HDC);procedure DrawFrame(DC:HDC);
  protected procedure CreateWnd;override;procedure DestroyWnd;override;
  end;
  TV16Button=class(TButton)
  private FPrimary,FFlat,FSelected,FHover,FSwatch,FDark:Boolean;FOldProc:Pointer;
    FWindowGlyph:TV16WindowGlyph;
    procedure Draw(DC:HDC);
  private FTextAlign:TAlignment;
    procedure SetPrimary(Value:Boolean);procedure SetSelected(Value:Boolean);
    procedure SetWindowGlyph(Value:TV16WindowGlyph);
  protected procedure WndProc(var M:TLMessage);override;
    procedure CreateWnd;override;procedure DestroyWnd;override;
  public constructor Create(AOwner:TComponent);override;
    property Primary:Boolean read FPrimary write SetPrimary;
    property Flat:Boolean read FFlat write FFlat;
    property Selected:Boolean read FSelected write SetSelected;
    property Swatch:Boolean read FSwatch write FSwatch;
    property TextAlign:TAlignment read FTextAlign write FTextAlign;
    property Dark:Boolean read FDark write FDark;
    property WindowGlyph:TV16WindowGlyph read FWindowGlyph write SetWindowGlyph;
  end;
  TV16CheckBox=class(TCheckBox)
  private FOldProc:Pointer;FHover,FSwitchStyle:Boolean;procedure Draw(DC:HDC);
  protected procedure CreateWnd;override;procedure DestroyWnd;override;
  public constructor Create(AOwner:TComponent);override;
    property SwitchStyle:Boolean read FSwitchStyle write FSwitchStyle;
  end;
  TV16Combo=class(TComboBox)
  private FOldProc,FOldListProc:Pointer;FListWindow:HWND;FSettingHeight:Boolean;FControlDPI,FDropWheelRemainder:Integer;procedure DrawClosed(DC:HDC);procedure FitHeight;
    procedure Wheel(WP:WPARAM;LP:LPARAM);
    procedure SetLayoutDPI(Value:Integer);
  protected procedure WndProc(var M:TLMessage);override;
    procedure CreateWnd;override;procedure DestroyWnd;override;procedure Resize;override;
    procedure DropDown;override;procedure CloseUp;override;
    procedure DoAutoAdjustLayout(const AMode:TLayoutAdjustmentPolicy;const AXProportion,AYProportion:Double);override;
  public constructor Create(AOwner:TComponent);override;
    property LayoutDPI:Integer read FControlDPI write SetLayoutDPI;
  end;
  TV16Card=class(TPanel)
  private FSelected,FInputFrame:Boolean;FRadius:Integer;
    procedure FieldEnter(Sender:TObject);procedure FieldExit(Sender:TObject);
  protected procedure Paint;override;
  public constructor Create(AOwner:TComponent);override;
    property Selected:Boolean read FSelected write FSelected;
    property Radius:Integer read FRadius write FRadius;
    property InputFrame:Boolean read FInputFrame write FInputFrame;
  end;
  TV16Segments=class(TCustomControl)
  private FOldProc:Pointer;procedure Draw(DC:HDC);
    private FItems:TStringList;FIndex:Integer;FOnChange:TNotifyEvent;FFilled:Boolean;
    FRects:array of TRect;
    procedure SetIndex(Value:Integer);
  protected procedure Paint;override;
    procedure CreateWnd;override;procedure DestroyWnd;override;
    procedure WndProc(var M:TLMessage);override;
    procedure MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
    procedure KeyDown(var Key:Word;Shift:TShiftState);override;
  public constructor Create(AOwner:TComponent);override;destructor Destroy;override;
    property Items:TStringList read FItems;
    property ItemIndex:Integer read FIndex write SetIndex;
    property Filled:Boolean read FFilled write FFilled;
    property OnChange:TNotifyEvent read FOnChange write FOnChange;
  end;
  TV16Slider=class(TCustomControl)
  private FOldProc:Pointer;procedure Draw(DC:HDC);
    private FMin,FMax,FPosition:Integer;FDragging:Boolean;FOnChange:TNotifyEvent;
    procedure SetPosition(Value:Integer);procedure MoveThumb(X:Integer);
  protected procedure Paint;override;
    procedure CreateWnd;override;procedure DestroyWnd;override;
    procedure WndProc(var M:TLMessage);override;
    procedure MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
    procedure MouseMove(Shift:TShiftState;X,Y:Integer);override;
    procedure MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
    procedure KeyDown(var Key:Word;Shift:TShiftState);override;
  public constructor Create(AOwner:TComponent);override;
    property Min:Integer read FMin write FMin;property Max:Integer read FMax write FMax;
    property Position:Integer read FPosition write SetPosition;
    property OnChange:TNotifyEvent read FOnChange write FOnChange;
  end;
procedure DrawV16Icon(C:TCanvas;const R:TRect;Kind:Integer;Ink:TColor);
function V16Card(Owner:TComponent;Parent:TWinControl;const Bounds:TRect;const Title:string=''):TV16Card;
procedure V16Rule(Owner:TComponent;Parent:TWinControl;Y,Width:Integer);
function V16Spin(Owner:TComponent;Parent:TWinControl;Value,MinValue,MaxValue,X,Y,W:Integer):TSpinEdit;
function V16Number(Owner:TComponent;Parent:TWinControl;Value,MinValue,MaxValue,X,Y,W:Integer):TV16NumberEdit;
function V16Edit(Owner:TComponent;Parent:TWinControl;const Value:string;X,Y,W:Integer):TEdit;
procedure V16TextOut(C:TCanvas;const S:string;var R:TRect;Flags:Cardinal);
implementation
uses V16IconAssets,I18nUI;
type TWheelControlAccess=class(TWinControl);
procedure ForwardSettingsWheel(Control:TControl;WP:WPARAM;LP:LPARAM);
var P:TWinControl;Shift:TShiftState;Pos:TPoint;
begin
  Shift:=[];if(WP and MK_SHIFT)<>0 then Include(Shift,ssShift);if(WP and MK_CONTROL)<>0 then Include(Shift,ssCtrl);
  Pos:=Types.Point(SmallInt(LOWORD(LP)),SmallInt(HIWORD(LP)));
  P:=Control.Parent;
  while P<>nil do begin
    // Native WM_MOUSEWHEEL re-targets itself to the hovered child. Invoke the
    // parent LCL handler directly so it cannot loop back into this dropdown.
    if P is TScrollBox then begin TWheelControlAccess(P).DoMouseWheel(Shift,SmallInt(HIWORD(WP)),Pos);Exit;end;
    P:=P.Parent;
  end;
end;
function ComboListWheelProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var C:TV16Combo;
begin
  C:=TV16Combo(GetPropW(Wnd,'OWC.V16.ComboWheel'));
  if(C<>nil)and(Msg=WM_MOUSEWHEEL)then begin C.Wheel(WP,LP);Exit(0);end;
  if(C<>nil)and(Msg=WM_MOUSEHWHEEL)then Exit(0);
  if(C<>nil)and(C.FOldListProc<>nil)then Result:=CallWindowProcW(WNDPROC(C.FOldListProc),Wnd,Msg,WP,LP)
  else Result:=DefWindowProcW(Wnd,Msg,WP,LP);
end;
procedure V16TextOut(C:TCanvas;const S:string;var R:TRect;Flags:Cardinal);
var State:Integer;DC:HDC;Text:string;
begin
  Text:=S;Flags:=Flags or DT_NOPREFIX;
  if RightToLeftLanguage and IsRTLText(Text)then begin Flags:=Flags or DT_RTLREADING;if(Flags and(DT_CENTER or DT_RIGHT))=0 then Flags:=Flags or DT_RIGHT;end;
  DC:=C.Handle;State:=SaveDC(DC);
  try SelectObject(DC,C.Font.Handle);SetTextColor(DC,ColorToRGB(C.Font.Color));SetBkMode(DC,TRANSPARENT);DrawTextW(DC,PWideChar(UTF8Decode(Text)),-1,R,Flags);
  finally RestoreDC(DC,State);end;
end;
function StyledProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var C:TObject;Old:Pointer;DC:HDC;PS:Windows.TPaintStruct;Handled:Boolean;Track:Windows.TTrackMouseEvent;
begin
  C:=TObject(GetPropW(Wnd,'OWC.V16.Style'));Old:=nil;Handled:=False;
  if C is TV16Button then Old:=TV16Button(C).FOldProc else if C is TV16Combo then Old:=TV16Combo(C).FOldProc else if C is TV16Segments then Old:=TV16Segments(C).FOldProc else if C is TV16Slider then Old:=TV16Slider(C).FOldProc else if C is TV16PageControl then Old:=TV16PageControl(C).FOldProc else if C is TV16CheckBox then Old:=TV16CheckBox(C).FOldProc else if C is TV16ListView then Old:=TV16ListView(C).FOldProc else if C is TV16SpinEdit then Old:=TV16SpinEdit(C).FOldProc;
  if C is TV16Button then begin
    if(Msg=WM_MOUSEMOVE)and not TV16Button(C).FHover then begin TV16Button(C).FHover:=True;FillChar(Track,SizeOf(Track),0);Track.cbSize:=SizeOf(Track);Track.dwFlags:=TME_LEAVE;Track.hwndTrack:=Wnd;Windows.TrackMouseEvent(Track);TV16Button(C).Invalidate;end;
    if Msg=WM_MOUSELEAVE then begin TV16Button(C).FHover:=False;TV16Button(C).Invalidate;end;
  end;
  if C is TV16CheckBox then begin
    if(Msg=WM_MOUSEMOVE)and not TV16CheckBox(C).FHover then begin TV16CheckBox(C).FHover:=True;FillChar(Track,SizeOf(Track),0);Track.cbSize:=SizeOf(Track);Track.dwFlags:=TME_LEAVE;Track.hwndTrack:=Wnd;Windows.TrackMouseEvent(Track);TV16CheckBox(C).Invalidate;end;
    if Msg=WM_MOUSELEAVE then begin TV16CheckBox(C).FHover:=False;TV16CheckBox(C).Invalidate;end;
  end;
  if(C is TV16Combo)and((Msg=WM_MOUSEWHEEL)or(Msg=WM_MOUSEHWHEEL))then begin if Msg=WM_MOUSEWHEEL then TV16Combo(C).Wheel(WP,LP);Exit(0);end;
  if((C is TV16SpinEdit)or(C is TV16Slider))and((Msg=WM_MOUSEWHEEL)or(Msg=WM_MOUSEHWHEEL))then begin if Msg=WM_MOUSEWHEEL then ForwardSettingsWheel(TControl(C),WP,LP);Exit(0);end;
  if(C is TV16PageControl)and(Msg=WM_ERASEBKGND)then begin TV16PageControl(C).Draw(HDC(WP));Exit(1);end;
  if(C is TV16ListView)and(Msg=WM_ERASEBKGND)then begin TV16ListView(C).DrawBackground(HDC(WP));Exit(1);end;
  if(C is TV16PageControl)and(Msg=WM_PRINT)then begin Result:=CallWindowProcW(WNDPROC(Old),Wnd,Msg,WP,LP);TV16PageControl(C).DrawFrame(HDC(WP));Exit;end;
  if(Msg=WM_PAINT)or(Msg=WM_PRINTCLIENT)or((C is TV16CheckBox)and(Msg=WM_PRINT))then begin
    Handled:=(C is TV16CheckBox)or(C is TV16PageControl)or(C is TV16Button)or(C is TV16Segments)or(C is TV16Slider)or((C is TV16Combo)and(TV16Combo(C).Style=csDropDownList));
    if Handled then begin
      if Msg=WM_PAINT then DC:=BeginPaint(Wnd,PS)else DC:=HDC(WP);
      try if C is TV16CheckBox then TV16CheckBox(C).Draw(DC)else if C is TV16PageControl then TV16PageControl(C).Draw(DC)else if C is TV16Button then TV16Button(C).Draw(DC)else if C is TV16Segments then TV16Segments(C).Draw(DC)else if C is TV16Slider then TV16Slider(C).Draw(DC)else TV16Combo(C).DrawClosed(DC);finally if Msg=WM_PAINT then EndPaint(Wnd,PS);end;
      Exit(0);
    end;
  end;
  if Old<>nil then Result:=CallWindowProcW(WNDPROC(Old),Wnd,Msg,WP,LP)else Result:=DefWindowProcW(Wnd,Msg,WP,LP);
  if(C is TV16Combo)and(Msg=WM_SETFONT)then TV16Combo(C).FitHeight;
  if(C is TV16CheckBox)and(Msg in[BM_SETCHECK,BM_SETSTATE,WM_ENABLE,WM_SETFOCUS,WM_KILLFOCUS])then TV16CheckBox(C).Invalidate;
end;
procedure TV16ListView.CreateWnd;
begin
  inherited;
  SetPropW(Handle,'OWC.V16.Style',THandle(Self));
  FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));
  SendMessageW(Handle,LVM_SETBKCOLOR,0,ColorToRGB(Color));
  SendMessageW(Handle,LVM_SETTEXTBKCOLOR,0,ColorToRGB(Color));
  FScrollbar:=TV16NativeScrollbar.Create(Self);
end;
procedure TV16ListView.DestroyWnd;
begin
  FreeAndNil(FScrollbar);
  if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;
  FOldProc:=nil;inherited;
end;
function TV16ListView.GetScrollbarDragging:Boolean;
begin Result:=(FScrollbar<>nil)and FScrollbar.Dragging;end;
procedure TV16ListView.DrawBackground(DC:HDC);
var R:TRect;B:HBRUSH;
begin
  if DC=0 then Exit;Windows.GetClientRect(Handle,R);B:=CreateSolidBrush(ColorToRGB(Color));
  try Windows.FillRect(DC,R,B);finally DeleteObject(B);end;
end;
procedure TV16PageControl.CreateWnd;
begin inherited;SetPropW(Handle,'OWC.V16.Style',THandle(Self));FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));end;
procedure TV16PageControl.DestroyWnd;
begin if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;FOldProc:=nil;inherited;end;
procedure TV16PageControl.DrawFrame(DC:HDC);
var B:HBRUSH;R:TRect;S:Integer;
begin B:=CreateSolidBrush(ColorToRGB(V16Background));S:=MulDiv(4,GetParentForm(Self).PixelsPerInch,96);R:=Types.Rect(0,0,Width,S);Windows.FillRect(DC,R,B);R:=Types.Rect(0,0,S,Height);Windows.FillRect(DC,R,B);R:=Types.Rect(Width-S,0,Width,Height);Windows.FillRect(DC,R,B);R:=Types.Rect(0,Height-S,Width,Height);Windows.FillRect(DC,R,B);DeleteObject(B);end;
procedure TV16PageControl.Draw(DC:HDC);
var B:HBRUSH;R:TRect;
begin
  // LCL ClientRect excludes the native tab frame. Painting only that smaller
  // area leaves an 8px system-gray strip along the real HWND's right/bottom.
  Windows.GetClientRect(Handle,R);B:=CreateSolidBrush(ColorToRGB(V16Background));
  try Windows.FillRect(DC,R,B);finally DeleteObject(B);end;
end;
procedure TV16Button.CreateWnd;
begin inherited;SetPropW(Handle,'OWC.V16.Style',THandle(Self));FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));end;
procedure TV16Button.DestroyWnd;
begin if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;FOldProc:=nil;inherited;end;
procedure TV16Combo.CreateWnd;
var Info:Windows.TComboBoxInfo;
begin
  inherited;FitHeight;SetPropW(Handle,'OWC.V16.Style',THandle(Self));FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));
  FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);
  if Windows.GetComboBoxInfo(Handle,@Info)then begin
    FListWindow:=Info.hwndList;
    if FListWindow<>0 then begin SetPropW(FListWindow,'OWC.V16.ComboWheel',THandle(Self));FOldListProc:=Pointer(SetWindowLongPtrW(FListWindow,GWLP_WNDPROC,PtrInt(@ComboListWheelProc)));end;
  end;
end;
procedure TV16Combo.DestroyWnd;
begin
  if(FListWindow<>0)and IsWindow(FListWindow)and(FOldListProc<>nil)then begin SetWindowLongPtrW(FListWindow,GWLP_WNDPROC,PtrInt(FOldListProc));RemovePropW(FListWindow,'OWC.V16.ComboWheel');end;
  FListWindow:=0;FOldListProc:=nil;
  if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;FOldProc:=nil;inherited;
end;
procedure TV16Combo.Wheel(WP:WPARAM;LP:LPARAM);
var Lines:DWORD;Steps,TopIndex,VisibleRows,ItemPixels,MaxTop:Integer;R:Windows.TRect;
begin
  if not DroppedDown and(Style<>csSimple)then begin
    FDropWheelRemainder:=0;ForwardSettingsWheel(Self,WP,LP);Exit;
  end;
  if(FListWindow=0)or not IsWindow(FListWindow)then Exit;
  Lines:=3;SystemParametersInfoW($0068,0,@Lines,0); // SPI_GETWHEELSCROLLLINES, read-only.
  if Lines=0 then Exit;
  Inc(FDropWheelRemainder,SmallInt(HIWORD(WP)));Steps:=FDropWheelRemainder div 120;
  FDropWheelRemainder:=FDropWheelRemainder mod 120;if Steps=0 then Exit;
  Windows.GetClientRect(FListWindow,R);ItemPixels:=SendMessageW(FListWindow,LB_GETITEMHEIGHT,0,0);
  if ItemPixels<1 then ItemPixels:=Math.Max(1,ItemHeight);
  VisibleRows:=Math.Max(1,(R.Bottom-R.Top)div ItemPixels);
  if Lines=DWORD($FFFFFFFF)then Lines:=Math.Max(1,VisibleRows-1); // WHEEL_PAGESCROLL.
  MaxTop:=Math.Max(0,Items.Count-VisibleRows);TopIndex:=SendMessageW(Handle,CB_GETTOPINDEX,0,0);
  // Scroll the real popup viewport, without committing a hovered item or
  // notifying OnChange. Mouse clicks and keyboard selection remain native.
  TopIndex:=EnsureRange(TopIndex-Steps*Integer(Math.Min(Lines,DWORD(Items.Count))),0,MaxTop);
  SendMessageW(Handle,CB_SETTOPINDEX,TopIndex,0);
end;
procedure TV16Combo.DropDown;
begin FDropWheelRemainder:=0;inherited;end;
procedure TV16Combo.CloseUp;
begin FDropWheelRemainder:=0;inherited;end;
function ScaleFor(C:TControl;N:Integer):Integer;
var F:TCustomForm;
begin F:=GetParentForm(C);if F=nil then Result:=N else Result:=MulDiv(N,F.PixelsPerInch,96);end;
function ParentInk(C:TControl):TColor;
begin Result:=V16Background;if C.Parent is TPanel then Result:=TPanel(C.Parent).Color else if C.Parent is TForm then Result:=TForm(C.Parent).Color;end;
constructor TV16CheckBox.Create(AOwner:TComponent);
begin inherited;AutoSize:=False;Height:=24;Width:=160;ParentFont:=True;end;
procedure TV16CheckBox.CreateWnd;
begin inherited;SetPropW(Handle,'OWC.V16.Style',THandle(Self));FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));end;
procedure TV16CheckBox.DestroyWnd;
begin if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;FOldProc:=nil;inherited;end;
procedure TV16CheckBox.Draw(DC:HDC);
var C,D:TCanvas;B:TBitmap;R,Box:TRect;Size,X,Y:Integer;Back,Edge,Fill,Tick:TColor;
begin
 C:=TCanvas.Create;B:=TBitmap.Create;
 try
  C.Handle:=DC;Back:=ParentInk(Self);C.Brush.Color:=Back;C.FillRect(ClientRect);Size:=ScaleFor(Self,13);X:=0;if Caption=''then X:=(Width-Size)div 2 else if RightToLeftLanguage then X:=Width-Size;Y:=(Height-Size)div 2;Box:=Types.Rect(X,Y,X+Size,Y+Size);
  if FSwitchStyle then begin
    Box:=Types.Rect((Width-ScaleFor(Self,34))div 2,(Height-ScaleFor(Self,20))div 2,(Width+ScaleFor(Self,34))div 2,(Height+ScaleFor(Self,20))div 2);
    Fill:=$D6CDC4;if Checked then Fill:=V16Blue;if not Enabled then Fill:=$E5DED8;
    B.SetSize(136,80);D:=B.Canvas;D.Brush.Color:=Back;D.FillRect(0,0,136,80);D.Pen.Style:=psClear;D.Brush.Color:=Fill;D.RoundRect(0,0,136,80,80,80);
    X:=8;if Checked then X:=64;D.Brush.Color:=clWhite;D.Ellipse(X,8,X+64,72);
    SetStretchBltMode(DC,HALFTONE);C.StretchDraw(Box,B);
    if Focused then begin C.Brush.Style:=bsClear;C.Pen.Color:=V16Blue;C.RoundRect(Box.Left-2,Box.Top-2,Box.Right+2,Box.Bottom+2,ScaleFor(Self,22),ScaleFor(Self,22));end;
    Exit;
  end;
  Edge:=$767676;Fill:=clWhite;Tick:=clWhite;if FHover then Edge:=$4F4F4F;
  if Checked or(State=cbGrayed)then begin Fill:=V16Blue;Edge:=V16Blue;if FHover then begin Fill:=$D8672E;Edge:=Fill;end;end;
  if not Enabled then begin Edge:=$B6B6B6;Fill:=$F0F0F0;if Checked then Fill:=$D9C5B6;end;
  B.SetSize(52,52);D:=B.Canvas;D.Brush.Color:=Back;D.FillRect(0,0,52,52);D.Pen.Width:=4;D.Pen.Color:=Edge;D.Brush.Color:=Fill;D.RoundRect(2,2,50,50,8,8);
  if State=cbGrayed then begin D.Pen.Color:=Tick;D.Pen.Width:=7;D.Line(13,26,39,26);end else if Checked then begin D.Pen.Color:=Tick;D.Pen.Width:=7;D.Polyline([Types.Point(12,26),Types.Point(22,35),Types.Point(40,16)]);end;
  SetStretchBltMode(DC,HALFTONE);C.StretchDraw(Box,B);C.Font.Assign(Font);C.Font.Height:=Font.Height;C.Font.Color:=V16Text;if not Enabled then C.Font.Color:=$A59A8D;
  if Caption<>''then begin R:=ClientRect;if RightToLeftLanguage then R.Right:=X-ScaleFor(Self,6)else R.Left:=X+Size+ScaleFor(Self,6);V16TextOut(C,Caption,R,DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);end;
  if Focused and((SendMessageW(Handle,WM_QUERYUISTATE,0,0)and UISF_HIDEFOCUS)=0)then begin C.Brush.Style:=bsClear;C.Pen.Color:=V16Blue;C.Pen.Width:=1;C.RoundRect(Box.Left-2,Box.Top-2,Box.Right+2,Box.Bottom+2,6,6);end;
 finally C.Handle:=0;C.Free;B.Free;end;
end;
procedure DrawV16Icon(C:TCanvas;const R:TRect;Kind:Integer;Ink:TColor);
var B:TBitmap;D:TCanvas;I:Integer;
  procedure L(X,Y,XX,YY:Integer);begin D.Line(X*4,Y*4,XX*4,YY*4);end;
  procedure Box(X,Y,XX,YY:Integer);begin D.Rectangle(X*4,Y*4,XX*4,YY*4);end;
begin
  if TryDrawV16Icon(C,R,Kind,Ink)then Exit;
  B:=TBitmap.Create;try B.SetSize(96,96);D:=B.Canvas;D.Brush.Color:=C.Brush.Color;D.FillRect(0,0,96,96);D.Pen.Color:=Ink;D.Pen.Width:=6;D.Brush.Style:=bsClear;
    case Kind of
      0:begin Box(3,5,16,19);L(16,10,21,7);L(21,7,21,17);L(21,17,16,14);end;
      1:begin D.RoundRect(3*4,6*4,21*4,20*4,6,6);D.Ellipse(9*4,10*4,15*4,16*4);L(8,6,10,3);L(10,3,14,3);L(14,3,16,6);end;
      2:begin D.Ellipse(8*4,8*4,16*4,16*4);for I:=0 to 7 do begin D.MoveTo(48+Round(Cos(I*Pi/4)*29),48+Round(Sin(I*Pi/4)*29));D.LineTo(48+Round(Cos(I*Pi/4)*43),48+Round(Sin(I*Pi/4)*43));end;end;
      3:begin D.Ellipse(3*4,3*4,21*4,21*4);D.Ellipse(8*4,8*4,16*4,16*4);end;
      4:begin D.Ellipse(10*4,10*4,14*4,14*4);D.Arc(6*4,5*4,18*4,19*4,17*4,6*4,17*4,18*4);D.Arc(2*4,1*4,22*4,23*4,20*4,3*4,20*4,21*4);L(6,5,4,8);L(6,19,4,16);end;
      5:begin D.Polyline([Types.Point(12,24),Types.Point(40,24),Types.Point(48,32),Types.Point(84,32),Types.Point(84,80),Types.Point(12,80),Types.Point(12,24)]);end;
      6:D.Polygon([Types.Point(16,12),Types.Point(80,60),Types.Point(52,64),Types.Point(40,88)]);
      7:begin D.Ellipse(3*4,3*4,21*4,21*4);L(12,6,12,12);L(12,12,16,14);end;
      8:begin D.RoundRect(2*4,5*4,22*4,19*4,6,6);for I:=0 to 3 do begin L(6+I*4,9,7+I*4,9);L(6+I*4,13,7+I*4,13);end;L(8,16,16,16);end;
      9:begin D.Ellipse(4*4,4*4,20*4,20*4);L(12,10,12,16);L(12,6,12,7);end;
    end;
    SetStretchBltMode(C.Handle,HALFTONE);C.StretchDraw(R,B);
  finally B.Free;end;
end;
constructor TV16Button.Create(AOwner:TComponent);
begin inherited;FTextAlign:=taCenter;AutoSize:=False;Color:=clWhite;ParentFont:=True;DoubleBuffered:=True;end;
procedure TV16Button.SetPrimary(Value:Boolean);begin FPrimary:=Value;Invalidate;end;
procedure TV16Button.SetSelected(Value:Boolean);begin FSelected:=Value;Invalidate;end;
procedure TV16Button.SetWindowGlyph(Value:TV16WindowGlyph);begin FWindowGlyph:=Value;Invalidate;end;
procedure TV16Button.Draw(DC:HDC);
var C:TCanvas;R:TRect;Back,Border,Ink:TColor;Rad,GX,GY,Half:Integer;Flags:Cardinal;
begin
  C:=TCanvas.Create;try C.Handle:=DC;R:=ClientRect;Back:=clWhite;Border:=V16InputBorder;Ink:=$6A5040;
    if FFlat then begin Back:=ParentInk(Self);Border:=Back;end;
    if FDark then begin Back:=$372A1B;Border:=$584834;Ink:=$F8F0E8;end;
    if FSelected then begin Back:=V16Selection;Border:=$F6C3A9;Ink:=V16SelectedInk;end;
    if FHover then Back:=$FFF3ED;
    if FDark and FHover then Back:=$493824;
    if(FWindowGlyph=wgClose)and FHover and Enabled then begin Back:=$3937DE;Border:=Back;Ink:=clWhite;end;
    if FPrimary then begin Back:=V16Blue;Border:=V16Blue;Ink:=clWhite;if FHover then begin Back:=$D86428;Border:=Back;end;end;
    if not Enabled then begin Back:=$FAF8F5;Ink:=$A59A8D;Border:=V16Border;if FFlat then begin Back:=ParentInk(Self);Border:=Back;end;end;
    C.Brush.Color:=ParentInk(Self);C.FillRect(R);C.Brush.Color:=Back;C.Pen.Color:=Border;Rad:=ScaleFor(Self,5);C.RoundRect(0,0,Width-1,Height-1,Rad*2,Rad*2);
    if Focused then begin C.Brush.Style:=bsClear;C.Pen.Color:=V16Blue;C.RoundRect(2,2,Width-3,Height-3,Rad*2,Rad*2);C.Brush.Style:=bsSolid;end;
    if FWindowGlyph<>wgNone then begin
      C.Pen.Color:=Ink;C.Pen.Width:=ScaleFor(Self,1);GX:=Width div 2;GY:=Height div 2;Half:=ScaleFor(Self,5);
      if FWindowGlyph=wgMinimize then begin C.MoveTo(GX-Half,GY);C.LineTo(GX+Half+1,GY);end
      else begin
        C.MoveTo(GX-Half,GY-Half);C.LineTo(GX+Half+1,GY+Half+1);
        C.MoveTo(GX-Half,GY+Half);C.LineTo(GX+Half+1,GY-Half-1);
      end;
    end else begin
      C.Font.Assign(Font);C.Font.Height:=Font.Height;C.Font.Color:=Ink;Flags:=DT_CENTER;if FTextAlign=taLeftJustify then begin Flags:=DT_LEFT;Inc(R.Left,ScaleFor(Self,8));end else if FTextAlign=taRightJustify then begin Flags:=DT_RIGHT;Dec(R.Right,ScaleFor(Self,8));end;
      if CurrentLanguage<>alSimplifiedChinese then while(C.TextWidth(Caption)>R.Right-R.Left-ScaleFor(Self,8))and(C.Font.Height< -ScaleFor(Self,9))do C.Font.Height:=C.Font.Height+1;
      V16TextOut(C,Caption,R,Flags or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);
    end;
    if FSwatch then begin C.Brush.Color:=Color;C.Pen.Color:=$C2B7AA;C.Rectangle(4,4,Width-4,Height-4);end;
  finally C.Handle:=0;C.Free;end;
end;
procedure TV16Button.WndProc(var M:TLMessage);
var DC:HDC;PS:Windows.TPaintStruct;
begin
  if M.Msg=CM_MOUSEENTER then begin FHover:=True;Invalidate;end else if M.Msg=CM_MOUSELEAVE then begin FHover:=False;Invalidate;end;
  if M.Msg=LM_ERASEBKGND then begin M.Result:=1;Exit;end;
  if(M.Msg=WM_PRINTCLIENT)or(M.Msg=WM_PRINT)then begin Draw(HDC(M.WParam));M.Result:=1;Exit;end;
  if M.Msg=LM_PAINT then begin DC:=BeginPaint(Handle,PS);try Draw(DC);finally EndPaint(Handle,PS);end;M.Result:=0;Exit;end;
  inherited WndProc(M);
end;
procedure TV16Combo.FitHeight;
var TargetHeight:Integer;
begin
 if FSettingHeight or not HandleAllocated then Exit;
 FSettingHeight:=True;
 try
  // CB_SETITEMHEIGHT controls only the selection field. Win32 adds its
  // six physical non-client pixels; scaling that gap shrinks the HWND.
  TargetHeight:=MulDiv(31,FControlDPI,96);
  SendMessageW(Handle,CB_SETITEMHEIGHT,WPARAM(-1),Math.Max(10,TargetHeight-6));
  // LCL also caches a fixed native height after WM_SETFONT. Update that
  // constraint when moving between monitors, including a DPI decrease.
  Constraints.SetInterfaceConstraints(0,TargetHeight,0,TargetHeight);
  InvalidatePreferredSize;
  if Height<>TargetHeight then SetBounds(Left,Top,Width,TargetHeight);
 finally FSettingHeight:=False;end;
end;
procedure TV16Combo.Resize;begin inherited;FitHeight;end;
procedure TV16Combo.SetLayoutDPI(Value:Integer);
begin FControlDPI:=Math.Max(48,Value);Height:=MulDiv(31,FControlDPI,96);FitHeight;end;
procedure TV16Combo.DoAutoAdjustLayout(const AMode:TLayoutAdjustmentPolicy;const AXProportion,AYProportion:Double);
begin
 if AMode in[lapAutoAdjustWithoutHorizontalScrolling,lapAutoAdjustForDPI]then FControlDPI:=Round(FControlDPI*AYProportion);
 inherited;FitHeight;
end;
constructor TV16Combo.Create(AOwner:TComponent);
begin inherited;FControlDPI:=96;AutoSize:=False;Style:=csDropDownList;Color:=clWhite;ItemHeight:=22;end;
procedure TV16Combo.DrawClosed(DC:HDC);
var C:TCanvas;R:TRect;X,Y,S:Integer;
begin
  C:=TCanvas.Create;try C.Handle:=DC;R:=ClientRect;C.Brush.Color:=ParentInk(Self);C.FillRect(R);C.Pen.Color:=V16InputBorder;if Focused then C.Pen.Color:=V16Blue;C.Brush.Color:=clWhite;S:=ScaleFor(Self,5);C.RoundRect(0,0,Width-1,Height-1,S*2,S*2);C.Font.Assign(Font);C.Font.Height:=Font.Height;C.Font.Color:=$544134;R.Left:=ScaleFor(Self,7);R.Right:=Width-ScaleFor(Self,22);X:=Width-ScaleFor(Self,12);if RightToLeftLanguage then begin R.Left:=ScaleFor(Self,22);R.Right:=Width-ScaleFor(Self,7);X:=ScaleFor(Self,12);end;V16TextOut(C,Text,R,DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);Y:=Height div 2;C.Pen.Color:=$977D64;C.Line(X-3,Y-2,X,Y+1);C.Line(X,Y+1,X+3,Y-2);
  finally C.Handle:=0;C.Free;end;
end;
procedure TV16Combo.WndProc(var M:TLMessage);
var DC:HDC;PS:Windows.TPaintStruct;
begin
 if M.Msg=WM_MOUSEWHEEL then begin Wheel(M.WParam,M.LParam);M.Result:=1;Exit;end;
  if Style=csDropDownList then begin
    if M.Msg=LM_ERASEBKGND then begin M.Result:=1;Exit;end;
    if(M.Msg=WM_PRINTCLIENT)or(M.Msg=WM_PRINT)then begin DrawClosed(HDC(M.WParam));M.Result:=1;Exit;end;
    if M.Msg=LM_PAINT then begin DC:=BeginPaint(Handle,PS);try DrawClosed(DC);finally EndPaint(Handle,PS);end;M.Result:=0;Exit;end;
  end;
  inherited WndProc(M);
end;
constructor TV16Card.Create(AOwner:TComponent);begin inherited;FRadius:=7;BevelOuter:=bvNone;Color:=clWhite;ParentBackground:=False;end;
procedure TV16Card.Paint;
var R:Integer;
begin Canvas.Brush.Color:=ParentInk(Self);Canvas.FillRect(ClientRect);Canvas.Pen.Color:=V16Border;if FInputFrame then Canvas.Pen.Color:=V16InputBorder;Canvas.Brush.Color:=Color;if FSelected then begin Canvas.Pen.Color:=V16Blue;if not FInputFrame then Canvas.Brush.Color:=$FFF3ED;end;R:=ScaleFor(Self,FRadius);Canvas.RoundRect(0,0,Width-1,Height-1,R*2,R*2);end;
procedure TV16Card.FieldEnter(Sender:TObject);begin FSelected:=True;Invalidate;end;
procedure TV16Card.FieldExit(Sender:TObject);begin FSelected:=False;Invalidate;end;
function V16Card(Owner:TComponent;Parent:TWinControl;const Bounds:TRect;const Title:string):TV16Card;
var L:TLabel;Source:string;
begin Source:=UITranslationSource(Title,CurrentLanguage);Result:=TV16Card.Create(Owner);Result.Parent:=Parent;Result.SetBounds(Bounds.Left,Bounds.Top,Bounds.Right-Bounds.Left,Bounds.Bottom-Bounds.Top);if Title<>''then begin L:=TLabel.Create(Owner);L.Parent:=Result;L.Caption:=Tr(Title);TrackUITranslation(L,'Caption',Source);L.SetBounds(13,11,Bounds.Right-Bounds.Left-24,20);L.Font.Style:=[fsBold];L.Font.Color:=V16Text;end;end;
procedure V16Rule(Owner:TComponent;Parent:TWinControl;Y,Width:Integer);
var Line:TShape;
begin Line:=TShape.Create(Owner);Line.Parent:=Parent;Line.SetBounds(12,Y,Width-24,1);Line.Brush.Color:=$F5F2F0;Line.Pen.Style:=psClear;end;
type TSpinAccess=class(TSpinEdit)public property BorderStyle;end;
function V16Spin(Owner:TComponent;Parent:TWinControl;Value,MinValue,MaxValue,X,Y,W:Integer):TSpinEdit;
var Frame:TV16Card;
begin
 Frame:=TV16Card.Create(Owner);Frame.Parent:=Parent;Frame.InputFrame:=True;Frame.Radius:=5;Frame.SetBounds(X,Y,W,31);
 Result:=TV16SpinEdit.Create(Owner);Result.Parent:=Frame;Result.AutoSize:=False;TSpinAccess(Result).BorderStyle:=bsNone;Result.SetBounds(8,5,W-16,21);Result.MinValue:=MinValue;Result.MaxValue:=MaxValue;Result.Value:=Value;Result.Color:=clWhite;Result.OnEnter:=@Frame.FieldEnter;Result.OnExit:=@Frame.FieldExit;
end;
procedure TV16SpinEdit.WndProc(var M:TLMessage);
begin
  if M.Msg=WM_MOUSEWHEEL then begin ForwardSettingsWheel(Self,M.WParam,M.LParam);M.Result:=1;Exit;end;
  inherited;
end;
procedure TV16SpinEdit.CreateWnd;
begin inherited;SetPropW(Handle,'OWC.V16.Style',THandle(Self));FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));end;
procedure TV16SpinEdit.DestroyWnd;
begin if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;FOldProc:=nil;inherited;end;
constructor TV16Edit.Create(AOwner:TComponent);
begin
 inherited Create(AOwner);
 // An edit holds user data, never the component identifier. LCL's default
 // csSetCaption copies Name into Text whenever both previous values are empty.
 ControlStyle:=ControlStyle-[csSetCaption];
end;
function V16Edit(Owner:TComponent;Parent:TWinControl;const Value:string;X,Y,W:Integer):TEdit;
var Frame:TV16Card;
begin
  Frame:=TV16Card.Create(Owner);Frame.Parent:=Parent;Frame.InputFrame:=True;Frame.Radius:=5;Frame.SetBounds(X,Y,W,31);
  Result:=TV16Edit.Create(Owner);Result.Parent:=Frame;Result.BorderStyle:=bsNone;Result.AutoSize:=False;Result.SetBounds(9,6,W-18,19);Result.Text:=Value;Result.Color:=clWhite;Result.OnEnter:=@Frame.FieldEnter;Result.OnExit:=@Frame.FieldExit;
end;
function TV16NumberEdit.GetValue:Integer;
begin
  if not TryStrToInt(Trim(Text),Result)then raise EConvertError.Create(Tr('请输入整数'));
  if(Result<FMinimum)or(Result>FMaximum)then raise EConvertError.CreateFmt(Tr('数值范围为 %d 到 %d'),[FMinimum,FMaximum]);
end;
function V16Number(Owner:TComponent;Parent:TWinControl;Value,MinValue,MaxValue,X,Y,W:Integer):TV16NumberEdit;
var Frame:TV16Card;
begin
  Frame:=TV16Card.Create(Owner);Frame.Parent:=Parent;Frame.InputFrame:=True;Frame.Radius:=5;Frame.SetBounds(X,Y,W,31);
  Result:=TV16NumberEdit.Create(Owner);Result.Parent:=Frame;Result.BorderStyle:=bsNone;Result.AutoSize:=False;
  Result.SetBounds(9,6,W-18,19);Result.Color:=clWhite;Result.NumbersOnly:=True;Result.FMinimum:=MinValue;Result.FMaximum:=MaxValue;
  Result.Text:=IntToStr(Value);Result.OnEnter:=@Frame.FieldEnter;Result.OnExit:=@Frame.FieldExit;
end;
procedure TV16Segments.CreateWnd;
begin inherited;SetPropW(Handle,'OWC.V16.Style',THandle(Self));FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));end;
procedure TV16Segments.DestroyWnd;
begin if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;FOldProc:=nil;inherited;end;
procedure TV16Segments.Draw(DC:HDC);
var Old:HDC;
begin Old:=Canvas.Handle;try Canvas.Handle:=DC;Paint;finally Canvas.Handle:=Old;end;end;
constructor TV16Segments.Create(AOwner:TComponent);begin inherited;FItems:=TStringList.Create;FIndex:=0;TabStop:=True;Height:=29;end;
destructor TV16Segments.Destroy;begin FItems.Free;inherited;end;
procedure TV16Segments.SetIndex(Value:Integer);begin if FIndex=Value then Exit;FIndex:=Value;Invalidate;if Assigned(FOnChange)then FOnChange(Self);end;
procedure TV16Segments.Paint;
var I,X,W,Pad:Integer;R:TRect;
begin
  Canvas.Font.Assign(Font);Canvas.Font.Height:=Font.Height;Canvas.Brush.Color:=V16Background;Canvas.FillRect(ClientRect);X:=0;SetLength(FRects,FItems.Count);Pad:=ScaleFor(Self,8);
  for I:=0 to FItems.Count-1 do begin W:=Canvas.TextWidth(FItems[I])+Pad*2+2;if CurrentLanguage in[alSimplifiedChinese,alTraditionalChinese]then begin if FFilled and(FItems.Count=4)then case I of 0,1:W:=ScaleFor(Self,46);2:W:=ScaleFor(Self,72);3:W:=ScaleFor(Self,85);end else if(FItems.Count=7)then case I of 0:W:=ScaleFor(Self,51);1:W:=ScaleFor(Self,40);2,3,5,6:W:=ScaleFor(Self,62);4:W:=ScaleFor(Self,73);end;end;R:=Types.Rect(X,0,X+W,Height-1);if RightToLeftLanguage then R:=Types.Rect(Width-X-W,0,Width-X,Height-1);FRects[I]:=R;Canvas.Pen.Color:=V16InputBorder;Canvas.Brush.Color:=clWhite;Canvas.Font.Color:=$756153;
    if I=FIndex then begin Canvas.Pen.Color:=$F6C3A9;Canvas.Brush.Color:=$FFEDE4;Canvas.Font.Color:=V16SelectedInk;if FFilled then begin Canvas.Pen.Color:=V16Blue;Canvas.Brush.Color:=V16Blue;Canvas.Font.Color:=clWhite;end;end;
    Canvas.RoundRect(R.Left,R.Top,R.Right,R.Bottom,8,8);V16TextOut(Canvas,FItems[I],R,DT_CENTER or DT_VCENTER or DT_SINGLELINE);if FFilled then Inc(X,W+ScaleFor(Self,4))else Inc(X,W+ScaleFor(Self,5));
  end;
end;
procedure TV16Segments.WndProc(var M:TLMessage);
var Old:HDC;
begin
 if(M.Msg=WM_PRINTCLIENT)or((M.Msg=LM_PAINT)and(M.WParam<>0))then begin Old:=Canvas.Handle;try Canvas.Handle:=HDC(M.WParam);Paint;finally Canvas.Handle:=Old;end;M.Result:=1;Exit;end;inherited;
end;
procedure TV16Segments.MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
var I:Integer;
begin inherited;if Button<>mbLeft then Exit;SetFocus;for I:=0 to High(FRects)do if PtInRect(FRects[I],Types.Point(X,Y))then begin ItemIndex:=I;Break;end;end;
procedure TV16Segments.KeyDown(var Key:Word;Shift:TShiftState);
begin inherited;if Key=VK_LEFT then ItemIndex:=Math.Max(0,FIndex-1)else if Key=VK_RIGHT then ItemIndex:=Math.Min(FItems.Count-1,FIndex+1);end;
procedure TV16Slider.CreateWnd;
begin inherited;SetPropW(Handle,'OWC.V16.Style',THandle(Self));FOldProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@StyledProc)));end;
procedure TV16Slider.DestroyWnd;
begin if HandleAllocated then begin SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOldProc));RemovePropW(Handle,'OWC.V16.Style');end;FOldProc:=nil;inherited;end;
procedure TV16Slider.Draw(DC:HDC);
var Old:HDC;
begin Old:=Canvas.Handle;try Canvas.Handle:=DC;Paint;finally Canvas.Handle:=Old;end;end;
constructor TV16Slider.Create(AOwner:TComponent);begin inherited;FMin:=0;FMax:=100;FPosition:=50;Height:=24;TabStop:=True;end;
procedure TV16Slider.WndProc(var M:TLMessage);
var Old:HDC;
begin
 if M.Msg=WM_MOUSEWHEEL then begin ForwardSettingsWheel(Self,M.WParam,M.LParam);M.Result:=1;Exit;end;
 if(M.Msg=WM_PRINTCLIENT)or((M.Msg=LM_PAINT)and(M.WParam<>0))then begin Old:=Canvas.Handle;try Canvas.Handle:=HDC(M.WParam);Paint;finally Canvas.Handle:=Old;end;M.Result:=1;Exit;end;inherited;
end;
procedure TV16Slider.SetPosition(Value:Integer);begin Value:=EnsureRange(Value,FMin,FMax);if Value=FPosition then Exit;FPosition:=Value;Invalidate;if Assigned(FOnChange)then FOnChange(Self);end;
procedure TV16Slider.MoveThumb(X:Integer);begin Position:=FMin+Round(EnsureRange((X-6)/Math.Max(1,Width-12),0.0,1.0)*(FMax-FMin));end;
procedure TV16Slider.Paint;
var X,Y,R:Integer;
begin Canvas.Brush.Color:=ParentInk(Self);Canvas.FillRect(ClientRect);Y:=Height div 2;R:=ScaleFor(Self,6);X:=R+Round((Width-R*2)*(FPosition-FMin)/Math.Max(1,FMax-FMin));Canvas.Pen.Width:=3;Canvas.Pen.Color:=$D7D7D7;Canvas.Line(R,Y,Width-R,Y);Canvas.Pen.Color:=V16Blue;Canvas.Line(R,Y,X,Y);Canvas.Pen.Width:=1;Canvas.Brush.Color:=V16Blue;Canvas.Pen.Color:=V16Blue;Canvas.Ellipse(X-R,Y-R,X+R,Y+R);end;
procedure TV16Slider.MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);begin inherited;if Button=mbLeft then begin SetFocus;FDragging:=True;MouseCapture:=True;MoveThumb(X);end;end;
procedure TV16Slider.MouseMove(Shift:TShiftState;X,Y:Integer);begin inherited;if FDragging then MoveThumb(X);end;
procedure TV16Slider.MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);begin inherited;if Button=mbLeft then begin FDragging:=False;MouseCapture:=False;end;end;
procedure TV16Slider.KeyDown(var Key:Word;Shift:TShiftState);begin inherited;if Key=VK_LEFT then Position:=FPosition-1 else if Key=VK_RIGHT then Position:=FPosition+1;end;
end.
