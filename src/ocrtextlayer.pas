unit OCRTextLayer;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Types,Math,Windows,Forms,Controls,Graphics,LCLType,LMessages,fpjson;
type
  TOCRCell=record Bounds:TRect;Start,Count:Integer;end;
  TOCRTextDocument=class
  private
    FText:UnicodeString;FCells:array of TOCRCell;FWidth,FHeight:Integer;
    FLines:array of TRect;
    function GetCount:Integer;
    function GetCell(Index:Integer):TOCRCell;
    procedure AddLine(const Text:UnicodeString;const Bounds:TRect;Characters:TJSONArray);
  public
    constructor Create(Data:TJSONObject;ImageWidth,ImageHeight:Integer);
    function Slice(First,Last:Integer):string;
    function Boundary(Position,Direction:Integer):Integer;
    property Text:UnicodeString read FText;
    property Count:Integer read GetCount;
    property Cells[Index:Integer]:TOCRCell read GetCell;
    property ImageWidth:Integer read FWidth;
    property ImageHeight:Integer read FHeight;
  end;
  TOCRTextLayer=class(TCustomControl)
  private
    FImage:TBitmap;FDocument:TOCRTextDocument;
    FAnchor,FCaret:Integer;FSelecting:Boolean;
    FLastPointer:TPoint;
    FLayoutWidth,FLayoutHeight:Integer;FGlyphHeights:array of Integer;
    procedure EnsureLayout;
    function DisplayBounds(Index:Integer):TRect;
    function HitPosition(const P:TPoint):Integer;
    procedure SetSelection(Anchor,Caret:Integer);
  protected
    procedure Paint;override;
    procedure Resize;override;
    procedure WndProc(var Message:TLMessage);override;
    procedure MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
    procedure MouseMove(Shift:TShiftState;X,Y:Integer);override;
    procedure MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;
    procedure DblClick;override;
    procedure KeyDown(var Key:Word;Shift:TShiftState);override;
    procedure WriteClipboard(const Value:string);virtual;
  public
    constructor Create(AOwner:TComponent);override;
    destructor Destroy;override;
    procedure LoadResult(Image:TBitmap;Data:TJSONObject);
    procedure Clear;
    procedure SelectAll;
    procedure CopyText(All:Boolean=False);
    function SelectedText:string;
    function HandleSelectionKey(var Key:Word;Shift:TShiftState):Boolean;
    property Document:TOCRTextDocument read FDocument;
    property SelectionAnchor:Integer read FAnchor;
    property SelectionCaret:Integer read FCaret;
  end;
implementation
uses Clipbrd;

function QuadBounds(Value:TJSONData;W,H:Integer;out R:TRect):Boolean;
var A,P:TJSONArray;I,X,Y:Integer;
begin
  Result:=False;R:=Types.Rect(W,H,0,0);
  if not(Value is TJSONArray)then Exit;A:=TJSONArray(Value);if A.Count<>4 then Exit;
  for I:=0 to 3 do begin
    if not(A[I]is TJSONArray)then Exit;P:=TJSONArray(A[I]);if P.Count<>2 then Exit;
    if not(P[0].JSONType in[jtNumber])or not(P[1].JSONType in[jtNumber])then Exit;
    X:=Round(EnsureRange(P[0].AsFloat,0.0,Double(W)));Y:=Round(EnsureRange(P[1].AsFloat,0.0,Double(H)));
    R.Left:=Min(R.Left,X);R.Top:=Min(R.Top,Y);R.Right:=Max(R.Right,X);R.Bottom:=Max(R.Bottom,Y);
  end;
  Result:=(R.Right>R.Left)and(R.Bottom>R.Top);
end;

constructor TOCRTextDocument.Create(Data:TJSONObject;ImageWidth,ImageHeight:Integer);
var A,Chars:TJSONArray;D:TJSONData;O:TJSONObject;I:Integer;R:TRect;S:UnicodeString;
begin
  inherited Create;FWidth:=Max(1,ImageWidth);FHeight:=Max(1,ImageHeight);
  D:=Data.Find('blocks');if not(D is TJSONArray)then Exit;A:=TJSONArray(D);
  for I:=0 to Min(A.Count,3000)-1 do begin
    if Length(FText)>200000 then Break;
    if not(A[I]is TJSONObject)then Continue;O:=TJSONObject(A[I]);
    S:=UTF8Decode(O.Get('text',''));if S=''then Continue;
    if not QuadBounds(O.Find('box'),FWidth,FHeight,R)then Continue;
    Chars:=nil;D:=O.Find('characters');if D is TJSONArray then Chars:=TJSONArray(D);
    AddLine(S,R,Chars);
  end;
end;

procedure TOCRTextDocument.AddLine(const Text:UnicodeString;const Bounds:TRect;Characters:TJSONArray);
var Offset,I,N,CharCount,J,Start,Len:Integer;Cell:TOCRCell;O:TJSONObject;R:TRect;S:UnicodeString;
begin
  if FText<>''then FText:=FText+#10;Offset:=Length(FText);FText:=FText+Text;I:=1;N:=Length(FCells);
  SetLength(FLines,Length(FLines)+1);FLines[High(FLines)]:=Bounds;
  while I<=Length(Text)do begin
    CharCount:=1;if(Ord(Text[I])>=$D800)and(Ord(Text[I])<=$DBFF)and(I<Length(Text))and
      (Ord(Text[I+1])>=$DC00)and(Ord(Text[I+1])<=$DFFF)then CharCount:=2;
    Cell.Start:=Offset+I-1;Cell.Count:=CharCount;
    Cell.Bounds:=Types.Rect(Bounds.Left+MulDiv(I-1,Bounds.Right-Bounds.Left,Length(Text)),Bounds.Top,
      Bounds.Left+MulDiv(I-1+CharCount,Bounds.Right-Bounds.Left,Length(Text)),Bounds.Bottom);
    // Prefer the recognizer's actual character coordinates. Older workers
    // can still provide line boxes, with proportional placement as fallback.
    if Characters<>nil then for J:=0 to Min(Characters.Count,Length(Text)*2)-1 do begin
      if not(Characters[J]is TJSONObject)then Continue;O:=TJSONObject(Characters[J]);
      Start:=O.Get('start',-1);S:=UTF8Decode(O.Get('text',''));Len:=Length(S);
      if(Start=I-1)and(Len=CharCount)and(S=Copy(Text,I,CharCount))and
        QuadBounds(O.Find('box'),FWidth,FHeight,R)then begin Cell.Bounds:=R;Break;end;
    end;
    SetLength(FCells,N+1);FCells[N]:=Cell;Inc(N);Inc(I,CharCount);
  end;
end;
function TOCRTextDocument.GetCount:Integer;begin Result:=Length(FCells);end;
function TOCRTextDocument.GetCell(Index:Integer):TOCRCell;begin Result:=FCells[Index];end;
function TOCRTextDocument.Boundary(Position,Direction:Integer):Integer;
begin
  Result:=EnsureRange(Position,0,Length(FText));
  if(Result>0)and(Result<Length(FText))and(Ord(FText[Result])>=$D800)and(Ord(FText[Result])<=$DBFF)and
    (Ord(FText[Result+1])>=$DC00)and(Ord(FText[Result+1])<=$DFFF)then Inc(Result,Direction);
end;
function TOCRTextDocument.Slice(First,Last:Integer):string;
var A,B:Integer;
begin A:=Boundary(Min(First,Last),-1);B:=Boundary(Max(First,Last),1);Result:=UTF8Encode(Copy(FText,A+1,B-A));end;

constructor TOCRTextLayer.Create(AOwner:TComponent);
begin
  inherited;Name:='ScreenshotOCRText';ControlStyle:=ControlStyle+[csOpaque,csDoubleClicks];
  DoubleBuffered:=True;TabStop:=True;Cursor:=crIBeam;Font.Name:='Microsoft YaHei UI';
end;
destructor TOCRTextLayer.Destroy;
begin FSelecting:=False;FImage:=nil;FreeAndNil(FDocument);inherited;end;
procedure TOCRTextLayer.LoadResult(Image:TBitmap;Data:TJSONObject);
var Doc:TOCRTextDocument;
begin
  Doc:=TOCRTextDocument.Create(Data,Image.Width,Image.Height);
  FDocument.Free;FDocument:=Doc;FImage:=Image;FAnchor:=0;FCaret:=0;FLayoutWidth:=0;Invalidate;
end;
procedure TOCRTextLayer.Clear;
begin
  FSelecting:=False;if HandleAllocated and(GetCapture=Handle)then Windows.ReleaseCapture;
  FreeAndNil(FDocument);FImage:=nil;FAnchor:=0;FCaret:=0;Visible:=False;
end;
procedure TOCRTextLayer.Resize;
begin FLayoutWidth:=0;inherited;end;
procedure TOCRTextLayer.WndProc(var Message:TLMessage);
begin
  if Message.Msg in[WM_CAPTURECHANGED,WM_CANCELMODE]then FSelecting:=False;
  inherited;
  if Message.Msg=LM_GETDLGCODE then Message.Result:=Message.Result or DLGC_WANTARROWS or DLGC_WANTCHARS;
end;
function TOCRTextLayer.DisplayBounds(Index:Integer):TRect;
var R:TRect;
begin
  R:=FDocument.Cells[Index].Bounds;
  Result:=Types.Rect(MulDiv(R.Left,ClientWidth,FDocument.ImageWidth),MulDiv(R.Top,ClientHeight,FDocument.ImageHeight),
    MulDiv(R.Right,ClientWidth,FDocument.ImageWidth),MulDiv(R.Bottom,ClientHeight,FDocument.ImageHeight));
end;
procedure TOCRTextLayer.EnsureLayout;
var I,H:Integer;R:TRect;Cell:TOCRCell;S:UnicodeString;
begin
  if(FDocument=nil)or((FLayoutWidth=ClientWidth)and(FLayoutHeight=ClientHeight))then Exit;
  SetLength(FGlyphHeights,FDocument.Count);Canvas.Font.Assign(Font);
  for I:=0 to FDocument.Count-1 do begin
    Cell:=FDocument.Cells[I];R:=DisplayBounds(I);H:=Max(1,R.Bottom-R.Top-1);
    S:=Copy(FDocument.Text,Cell.Start+1,Cell.Count);Canvas.Font.Height:=-H;
    while(Canvas.TextWidth(UTF8Encode(S))>R.Right-R.Left)and(H>6)do begin Dec(H);Canvas.Font.Height:=-H;end;
    FGlyphHeights[I]:=H;
  end;
  FLayoutWidth:=ClientWidth;FLayoutHeight:=ClientHeight;
end;
procedure TOCRTextLayer.Paint;
var I,Saved,GlyphHeight:Integer;R:TRect;Cell:TOCRCell;GlyphText:UnicodeString;Selected:Boolean;
begin
  Canvas.Brush.Color:=clWhite;Canvas.FillRect(ClientRect);
  if FImage<>nil then Canvas.StretchDraw(ClientRect,FImage);
  if FDocument=nil then Exit;
  EnsureLayout;
  Canvas.Font.Assign(Font);Canvas.Pen.Style:=psClear;
  // Cover the complete detected line first, including spaces between its
  // character boxes, so original glyph fragments cannot show through.
  Canvas.Brush.Color:=$FFFCF8;
  for I:=0 to High(FDocument.FLines)do begin
    R:=FDocument.FLines[I];
    R:=Types.Rect(MulDiv(R.Left,ClientWidth,FDocument.ImageWidth),MulDiv(R.Top,ClientHeight,FDocument.ImageHeight),
      MulDiv(R.Right,ClientWidth,FDocument.ImageWidth),MulDiv(R.Bottom,ClientHeight,FDocument.ImageHeight));
    InflateRect(R,1,1);Canvas.FillRect(R);
  end;
  for I:=0 to FDocument.Count-1 do begin
    Cell:=FDocument.Cells[I];R:=DisplayBounds(I);
    Selected:=(Cell.Start<Max(FAnchor,FCaret))and(Cell.Start+Cell.Count>Min(FAnchor,FCaret));
    Canvas.Brush.Color:=$FFFCF8;Canvas.Font.Color:=$3B2B20;
    if Selected then begin Canvas.Brush.Color:=$DE763A;Canvas.Font.Color:=clWhite;end;
    Canvas.FillRect(R);GlyphHeight:=FGlyphHeights[I];Canvas.Font.Height:=-GlyphHeight;
    GlyphText:=Copy(FDocument.Text,Cell.Start+1,Cell.Count);
    Saved:=SaveDC(Canvas.Handle);
    try
      SetBkMode(Canvas.Handle,TRANSPARENT);SetTextColor(Canvas.Handle,ColorToRGB(Canvas.Font.Color));
      DrawTextW(Canvas.Handle,PWideChar(GlyphText),Length(GlyphText),R,DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    finally RestoreDC(Canvas.Handle,Saved);end;
  end;
end;
function TOCRTextLayer.HitPosition(const P:TPoint):Integer;
var I,DX,DY:Integer;R:TRect;Distance,Best:Int64;Cell:TOCRCell;
begin
  Result:=0;Best:=High(Int64);if FDocument=nil then Exit;
  for I:=0 to FDocument.Count-1 do begin
    R:=DisplayBounds(I);DX:=Max(0,Max(R.Left-P.X,P.X-R.Right));DY:=Max(0,Max(R.Top-P.Y,P.Y-R.Bottom));
    Distance:=Int64(DX)*DX+Int64(DY)*DY*4;
    if Distance<Best then begin
      Best:=Distance;Cell:=FDocument.Cells[I];Result:=Cell.Start;
      if P.X>(R.Left+R.Right)div 2 then Inc(Result,Cell.Count);
    end;
  end;
end;
procedure TOCRTextLayer.SetSelection(Anchor,Caret:Integer);
begin
  if FDocument=nil then Exit;
  Anchor:=FDocument.Boundary(Anchor,-1);Caret:=FDocument.Boundary(Caret,1);
  if(FAnchor=Anchor)and(FCaret=Caret)then Exit;FAnchor:=Anchor;FCaret:=Caret;Invalidate;
end;
procedure TOCRTextLayer.MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
var P:Integer;
begin
  inherited;if(Button<>mbLeft)or(FDocument=nil)then Exit;
  FLastPointer:=Types.Point(X,Y);P:=HitPosition(FLastPointer);if ssShift in Shift then SetSelection(FAnchor,P)else SetSelection(P,P);
  FSelecting:=True;
  if IsVisible and(GetForegroundWindow=GetAncestor(Handle,2))then begin SetFocus;Windows.SetCapture(Handle);end;
end;
procedure TOCRTextLayer.MouseMove(Shift:TShiftState;X,Y:Integer);
begin inherited;if FSelecting then SetSelection(FAnchor,HitPosition(Types.Point(X,Y)));end;
procedure TOCRTextLayer.MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
begin
  inherited;if(Button<>mbLeft)or not FSelecting then Exit;
  SetSelection(FAnchor,HitPosition(Types.Point(X,Y)));FSelecting:=False;
  if GetCapture=Handle then Windows.ReleaseCapture;
end;
procedure TOCRTextLayer.DblClick;
var A,B,I:Integer;Cell:TOCRCell;
begin
  inherited;if FDocument=nil then Exit;A:=FCaret;B:=FCaret;
  for I:=0 to FDocument.Count-1 do if PtInRect(DisplayBounds(I),FLastPointer)then begin A:=FDocument.Cells[I].Start;B:=A;Break;end;
  // Double-click selects a readable word, or one CJK character.
  if(A<Length(FDocument.Text))and(Ord(FDocument.Text[A+1])>$2E7F)then Inc(B)
  else begin
    while(A>0)and(FDocument.Text[A]>' ')and(Ord(FDocument.Text[A])<$2E80)do Dec(A);
    while(B<Length(FDocument.Text))and(FDocument.Text[B+1]>' ')and(Ord(FDocument.Text[B+1])<$2E80)do Inc(B);
  end;
  SetSelection(A,B);FSelecting:=False;if GetCapture=Handle then Windows.ReleaseCapture;
end;
procedure TOCRTextLayer.SelectAll;
begin if FDocument<>nil then SetSelection(0,Length(FDocument.Text));end;
function TOCRTextLayer.SelectedText:string;
begin Result:='';if FDocument<>nil then Result:=FDocument.Slice(FAnchor,FCaret);end;
procedure TOCRTextLayer.WriteClipboard(const Value:string);
begin Clipboard.AsText:=Value;end;
procedure TOCRTextLayer.CopyText(All:Boolean);
var S:string;
begin
  if FDocument=nil then Exit;
  if All or(FAnchor=FCaret)then S:=UTF8Encode(FDocument.Text)else S:=SelectedText;
  if S<>''then WriteClipboard(S);
end;
function TOCRTextLayer.HandleSelectionKey(var Key:Word;Shift:TShiftState):Boolean;
var Position,Anchor,LineStart,LineEnd,Column:Integer;
begin
  Result:=False;if FDocument=nil then Exit;
  if(ssCtrl in Shift)and(Key=Ord('A'))then SelectAll
  else if(ssCtrl in Shift)and(Key=Ord('C'))then CopyText
  else if Key in[VK_LEFT,VK_RIGHT,VK_HOME,VK_END,VK_UP,VK_DOWN]then begin
    Position:=FCaret;case Key of
      VK_LEFT:if not(ssShift in Shift)and(FAnchor<>FCaret)then Position:=Min(FAnchor,FCaret)else Position:=FDocument.Boundary(Position-1,-1);
      VK_RIGHT:if not(ssShift in Shift)and(FAnchor<>FCaret)then Position:=Max(FAnchor,FCaret)else Position:=FDocument.Boundary(Position+1,1);
      VK_HOME:begin while(Position>0)and(FDocument.Text[Position]<>#10)do Dec(Position);if ssCtrl in Shift then Position:=0;end;
      VK_END:begin while(Position<Length(FDocument.Text))and(FDocument.Text[Position+1]<>#10)do Inc(Position);if ssCtrl in Shift then Position:=Length(FDocument.Text);end;
      VK_UP,VK_DOWN:begin
        LineStart:=Position;while(LineStart>0)and(FDocument.Text[LineStart]<>#10)do Dec(LineStart);Column:=Position-LineStart;
        if Key=VK_UP then begin
          LineEnd:=Max(0,LineStart-1);LineStart:=LineEnd;while(LineStart>0)and(FDocument.Text[LineStart]<>#10)do Dec(LineStart);
        end else begin
          LineStart:=Position;while(LineStart<Length(FDocument.Text))and(FDocument.Text[LineStart+1]<>#10)do Inc(LineStart);
          LineStart:=Min(Length(FDocument.Text),LineStart+1);LineEnd:=LineStart;
          while(LineEnd<Length(FDocument.Text))and(FDocument.Text[LineEnd+1]<>#10)do Inc(LineEnd);
        end;
        Position:=Min(LineEnd,LineStart+Column);
      end;
    end;
    Anchor:=Position;if ssShift in Shift then Anchor:=FAnchor;SetSelection(Anchor,Position);
  end else Exit;
  Key:=0;Result:=True;
end;
procedure TOCRTextLayer.KeyDown(var Key:Word;Shift:TShiftState);
begin if not HandleSelectionKey(Key,Shift)then inherited;end;
end.
