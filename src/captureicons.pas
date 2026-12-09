Unit CaptureIcons;
{$mode objfpc}{$H+}

Interface

Uses Classes, SysUtils, Types, Windows, Math, Graphics, Buttons;

Type
  TCaptureIconButton = Class(TSpeedButton)
    Private
      FKind: Integer;
      FBaseColor,FGlyphInk: TColor;
      FTextButton,FRecordingStyle: Boolean;
    Protected
      Procedure Paint;
      override;
    Public
      constructor Create(AOwner:TComponent);
      override;
      property Kind: Integer read FKind write FKind;
      property BaseColor: TColor read FBaseColor write FBaseColor;
      property GlyphInk: TColor read FGlyphInk write FGlyphInk;
      property TextButton: Boolean read FTextButton write FTextButton;
      property RecordingStyle:Boolean read FRecordingStyle write FRecordingStyle;
  End;
Procedure DrawCaptureIcon(Target:TCanvas; Const Bounds:TRect; Kind:Integer; Ink,Background:TColor);
procedure DrawRecordingIcon(Target:TCanvas;const Bounds:TRect;Kind:Integer;Ink:TColor);
procedure FillRecordingCircle(Target:TCanvas;const Bounds:TRect;Ink:TColor);
procedure DrawRecordingStroke(DC:HDC;Mode,Width:Integer;const Points:array of TPoint);
procedure DrawRecordingText(DC:HDC;const S:string;const Bounds:TRect;Size:Single;Ink:TColor;const Face:WideString;RightAlign:Boolean=False);

Implementation
type TGdiStartup=record Version:UINT;Debug:Pointer;SuppressThread,SuppressCodecs:BOOL;end;
function GdiplusStartup(out Token:PtrUInt;Input:Pointer;Output:Pointer):Integer;stdcall;external 'gdiplus.dll';
procedure GdiplusShutdown(Token:PtrUInt);stdcall;external 'gdiplus.dll';
function GdipCreateFromHDC(DC:HDC;out G:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipDeleteGraphics(G:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipSetSmoothingMode(G:Pointer;Mode:Integer):Integer;stdcall;external 'gdiplus.dll';
function GdipCreatePen1(Color:DWORD;Width:Single;UnitID:Integer;out Pen:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipSetPenLineCap197819(Pen:Pointer;StartCap,EndCap,DashCap:Integer):Integer;stdcall;external 'gdiplus.dll';
function GdipSetPenLineJoin(Pen:Pointer;Join:Integer):Integer;stdcall;external 'gdiplus.dll';
function GdipDeletePen(Pen:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipCreatePath(FillMode:Integer;out Path:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipDeletePath(Path:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipStartPathFigure(Path:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipClosePathFigure(Path:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipAddPathLine(Path:Pointer;X1,Y1,X2,Y2:Single):Integer;stdcall;external 'gdiplus.dll';
function GdipAddPathBezier(Path:Pointer;X1,Y1,X2,Y2,X3,Y3,X4,Y4:Single):Integer;stdcall;external 'gdiplus.dll';
function GdipAddPathArc(Path:Pointer;X,Y,W,H,Start,Sweep:Single):Integer;stdcall;external 'gdiplus.dll';
function GdipDrawPath(G,Pen,Path:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipCreateMatrix2(A,B,C,D,X,Y:Single;out Matrix:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipSetWorldTransform(G,Matrix:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipDeleteMatrix(Matrix:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipCreateSolidFill(Color:DWORD;out Brush:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipFillEllipse(G,Brush:Pointer;X,Y,W,H:Single):Integer;stdcall;external 'gdiplus.dll';
function GdipDeleteBrush(Brush:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipAddPathEllipse(Path:Pointer;X,Y,W,H:Single):Integer;stdcall;external 'gdiplus.dll';
function GdipAddPathRectangle(Path:Pointer;X,Y,W,H:Single):Integer;stdcall;external 'gdiplus.dll';
function GdipCreateFontFamilyFromName(Name:PWideChar;Collection:Pointer;out Family:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipDeleteFontFamily(Family:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipCreateFont(Family:Pointer;Size:Single;Style,UnitID:Integer;out Font:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipDeleteFont(Font:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipStringFormatGetGenericTypographic(out Format:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipSetStringFormatAlign(Format:Pointer;Align:Integer):Integer;stdcall;external 'gdiplus.dll';
function GdipSetStringFormatLineAlign(Format:Pointer;Align:Integer):Integer;stdcall;external 'gdiplus.dll';
function GdipDeleteStringFormat(Format:Pointer):Integer;stdcall;external 'gdiplus.dll';
function GdipSetTextRenderingHint(G:Pointer;Hint:Integer):Integer;stdcall;external 'gdiplus.dll';
function GdipDrawString(G:Pointer;S:PWideChar;Len:Integer;Font,Bounds,Format,Brush:Pointer):Integer;stdcall;external 'gdiplus.dll';
var GdiToken:PtrUInt;
procedure DrawRecordingText(DC:HDC;const S:string;const Bounds:TRect;Size:Single;Ink:TColor;const Face:WideString;RightAlign:Boolean);
type TRectF=record X,Y,W,H:Single;end;
var G,Family,Font,Format,Brush:Pointer;R:TRectF;U:UnicodeString;
begin
  G:=nil;Family:=nil;Font:=nil;Format:=nil;Brush:=nil;GdipCreateFromHDC(DC,G);if G=nil then Exit;
  try GdipSetTextRenderingHint(G,3);GdipCreateFontFamilyFromName(PWideChar(Face),nil,Family);if Family=nil then Exit;GdipCreateFont(Family,Size,0,2,Font);GdipStringFormatGetGenericTypographic(Format);GdipSetStringFormatLineAlign(Format,1);if RightAlign then GdipSetStringFormatAlign(Format,2)else GdipSetStringFormatAlign(Format,0);
    GdipCreateSolidFill($ff000000 or(GetRValue(ColorToRGB(Ink))shl 16)or(GetGValue(ColorToRGB(Ink))shl 8)or GetBValue(ColorToRGB(Ink)),Brush);R.X:=Bounds.Left;R.Y:=Bounds.Top;R.W:=Bounds.Right-Bounds.Left;R.H:=Bounds.Bottom-Bounds.Top;U:=UTF8Decode(S);GdipDrawString(G,PWideChar(U),Length(U),Font,@R,Format,Brush);
  finally if Brush<>nil then GdipDeleteBrush(Brush);if Format<>nil then GdipDeleteStringFormat(Format);if Font<>nil then GdipDeleteFont(Font);if Family<>nil then GdipDeleteFontFamily(Family);GdipDeleteGraphics(G);end;
end;
procedure FillRecordingCircle(Target:TCanvas;const Bounds:TRect;Ink:TColor);
var G,Brush:Pointer;
begin G:=nil;Brush:=nil;GdipCreateFromHDC(Target.Handle,G);if G=nil then Exit;try GdipSetSmoothingMode(G,4);GdipCreateSolidFill($ff000000 or(GetRValue(ColorToRGB(Ink))shl 16)or(GetGValue(ColorToRGB(Ink))shl 8)or GetBValue(ColorToRGB(Ink)),Brush);GdipFillEllipse(G,Brush,Bounds.Left,Bounds.Top,Bounds.Right-Bounds.Left,Bounds.Bottom-Bounds.Top);finally if Brush<>nil then GdipDeleteBrush(Brush);GdipDeleteGraphics(G);end;end;
procedure DrawRecordingStroke(DC:HDC;Mode,Width:Integer;const Points:array of TPoint);
var G,Pen,Path:Pointer;I,J:Integer;A,B:TPoint;Angle:Double;
begin
  if Length(Points)<2 then Exit;A:=Points[0];B:=Points[High(Points)];G:=nil;Pen:=nil;Path:=nil;GdipCreateFromHDC(DC,G);if G=nil then Exit;
  try GdipSetSmoothingMode(G,4);GdipCreatePen1($ffffffff,Width,0,Pen);GdipSetPenLineCap197819(Pen,2,2,2);GdipSetPenLineJoin(Pen,2);GdipCreatePath(0,Path);
    case Mode of
      1,2,9:for I:=1 to High(Points)do GdipAddPathLine(Path,Points[I-1].X,Points[I-1].Y,Points[I].X,Points[I].Y);
      3,4:begin GdipAddPathLine(Path,A.X,A.Y,B.X,B.Y);if Mode=4 then begin Angle:=ArcTan2(B.Y-A.Y,B.X-A.X);for J:=0 to 1 do begin GdipStartPathFigure(Path);GdipAddPathLine(Path,B.X,B.Y,B.X-12*Cos(Angle-0.5+J),B.Y-12*Sin(Angle-0.5+J));end;end;end;
      5:GdipAddPathRectangle(Path,Min(A.X,B.X),Min(A.Y,B.Y),Abs(A.X-B.X),Abs(A.Y-B.Y));
      6:GdipAddPathEllipse(Path,Min(A.X,B.X),Min(A.Y,B.Y),Abs(A.X-B.X),Abs(A.Y-B.Y));
    end;GdipDrawPath(G,Pen,Path);
  finally if Path<>nil then GdipDeletePath(Path);if Pen<>nil then GdipDeletePen(Pen);GdipDeleteGraphics(G);end;
end;

procedure DrawRecordingIcon(Target:TCanvas;const Bounds:TRect;Kind:Integer;Ink:TColor);
var S:string;G,Pen,Path,Matrix:Pointer;P,StartP:Integer;Cmd:Char;X,Y,SX,SY,A,B,C,D,E,F,RX,RY,Rotation,Large,Sweep,CX,CY,DX,DY,K,Angle,Delta:Double;Relative:Boolean;FS:TFormatSettings;
  function Number:Double;
  var First:Integer;
  begin
    while(P<=Length(S))and(S[P]in[' ',#9,','])do Inc(P);First:=P;
    if(P<=Length(S))and(S[P]in['+','-'])then Inc(P);
    while(P<=Length(S))and(S[P]in['0'..'9','.'])do Inc(P);
    if P=First then raise Exception.Create('Invalid recording SVG path');
    Result:=StrToFloat(Copy(S,First,P-First),FS);
  end;
  procedure LineToPoint(NX,NY:Double);
  begin GdipAddPathLine(Path,X,Y,NX,NY);X:=NX;Y:=NY;end;
begin
  case Kind of
    17:S:='M4 6h16M4 12h16M4 18h16';
    18:S:='M9 3H3v6m12-6h6v6M3 15v6h6m12-6v6h-6';
    19:S:='M3 5h18v14H3zM8 9h8v6H8z';
    20:S:='M12 3C9 8 5 12 5 15a7 7 0 0 0 14 0c0-3-4-7-7-12z';
    21:S:='M9 5v14M15 5v14';
    22:S:='M8 5l11 7-11 7z';
    13:S:='M3 7h5l2-3h4l2 3h5v13H3zM15 13a3 3 0 1 1-6 0 3 3 0 0 1 6 0';
    4:S:='M4 20l4-1L20 7l-4-4L4 15zM13 6l4 4';
    24:S:='M6 6l12 12M18 6L6 18';
    25:S:='M3 4h18v13H3zM8 21l4-4 4 4';
    29:S:='M5 3l14 10-7 1-3 7z';
    5:S:='M4 15l11-11 5 5-11 11H4zM12 7l5 5';
    26:S:='M5 19L19 5';
    3:S:='M4 20L20 4M10 4h10v10';
    1:S:='M4 4h16v16H4z';
    2:S:='M20 12a8 8 0 1 1-16 0 8 8 0 0 1 16 0';
    27:S:='M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0M10 9l2-2v10';
    7:S:='M4 5h16M12 5v14M8 19h8';
    8:S:='M3 14L13 4l8 8-8 8H9zM8 9l9 9';
    28:S:='M4 6h16M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7';
    9:S:='M9 5L3 11l6 6M3 11h11a6 6 0 0 1 6 6';
    else Exit;
  end;
  FS:=DefaultFormatSettings;FS.DecimalSeparator:='.';G:=nil;Pen:=nil;Path:=nil;Matrix:=nil;
  GdipCreateFromHDC(Target.Handle,G);if G=nil then Exit;
  try
    GdipSetSmoothingMode(G,4);GdipCreateMatrix2((Bounds.Right-Bounds.Left)/24,0,0,(Bounds.Bottom-Bounds.Top)/24,Bounds.Left,Bounds.Top,Matrix);GdipSetWorldTransform(G,Matrix);
    GdipCreatePen1($ff000000 or(GetRValue(ColorToRGB(Ink))shl 16)or(GetGValue(ColorToRGB(Ink))shl 8)or GetBValue(ColorToRGB(Ink)),1.7,0,Pen);
    GdipSetPenLineCap197819(Pen,2,2,2);GdipSetPenLineJoin(Pen,2);GdipCreatePath(0,Path);
    P:=1;X:=0;Y:=0;SX:=0;SY:=0;Cmd:=#0;
    while P<=Length(S)do begin
      if S[P]in[' ',#9,',']then begin Inc(P);Continue;end;
      if S[P]in['A'..'Z','a'..'z']then begin Cmd:=S[P];Inc(P);end;
      Relative:=Cmd in['a'..'z'];
      case UpCase(Cmd)of
        'M':begin A:=Number;B:=Number;if Relative then begin A:=A+X;B:=B+Y;end;GdipStartPathFigure(Path);X:=A;Y:=B;SX:=X;SY:=Y;if Relative then Cmd:='l'else Cmd:='L';end;
        'L':begin A:=Number;B:=Number;if Relative then begin A:=A+X;B:=B+Y;end;LineToPoint(A,B);end;
        'H':begin A:=Number;if Relative then A:=A+X;LineToPoint(A,Y);end;
        'V':begin B:=Number;if Relative then B:=B+Y;LineToPoint(X,B);end;
        'C':begin A:=Number;B:=Number;C:=Number;D:=Number;E:=Number;F:=Number;if Relative then begin A:=A+X;B:=B+Y;C:=C+X;D:=D+Y;E:=E+X;F:=F+Y;end;GdipAddPathBezier(Path,X,Y,A,B,C,D,E,F);X:=E;Y:=F;end;
        'A':begin RX:=Abs(Number);RY:=Abs(Number);Rotation:=Number;Large:=Number;Sweep:=Number;A:=Number;B:=Number;if Relative then begin A:=A+X;B:=B+Y;end;
          DX:=(X-A)/2;DY:=(Y-B)/2;K:=DX*DX/(RX*RX)+DY*DY/(RY*RY);if K>1 then begin RX:=RX*Sqrt(K);RY:=RY*Sqrt(K);end;
          K:=Sqrt(Max(0.0,(RX*RX*RY*RY-RX*RX*DY*DY-RY*RY*DX*DX)/(RX*RX*DY*DY+RY*RY*DX*DX)));if Large=Sweep then K:=-K;
          CX:=K*RX*DY/RY+(X+A)/2;CY:=-K*RY*DX/RX+(Y+B)/2;Angle:=ArcTan2((Y-CY)/RY,(X-CX)/RX);Delta:=ArcTan2((B-CY)/RY,(A-CX)/RX)-Angle;
          if(Sweep=0)and(Delta>0)then Delta:=Delta-2*Pi;if(Sweep<>0)and(Delta<0)then Delta:=Delta+2*Pi;GdipAddPathArc(Path,CX-RX,CY-RY,2*RX,2*RY,Angle*180/Pi,Delta*180/Pi);X:=A;Y:=B;
        end;
        'Z':begin GdipClosePathFigure(Path);X:=SX;Y:=SY;Cmd:=#0;end;
        else raise Exception.Create('Unknown recording SVG command');
      end;
    end;
    GdipDrawPath(G,Pen,Path);
  finally if Path<>nil then GdipDeletePath(Path);if Pen<>nil then GdipDeletePen(Pen);if Matrix<>nil then GdipDeleteMatrix(Matrix);GdipDeleteGraphics(G);end;
end;
Procedure DrawCaptureIcon(Target:TCanvas; Const Bounds:TRect; Kind:Integer; Ink,Background:TColor);

Var B: TBitmap;
  C: TCanvas;
  I,J,OldMode: Integer;
Procedure Line(X,Y,EX,EY:Integer);
Begin
  C.Line(X*4,Y*4,EX*4,EY*4);
End;
Procedure Box(L,T,R,D:Integer);
Begin
  C.Rectangle(L*4,T*4,R*4,D*4);
End;
Begin
  B := TBitmap.Create;
  Try
    B.SetSize(96,96);
    C := B.Canvas;
    C.Brush.Color := Background;
    C.FillRect(0,0,96,96);
    C.Pen.Color := Ink;
    C.Pen.Width := 7;
    C.Brush.Style := bsClear;
    Case Kind Of
      0:
         Begin
           Line(4,12,20,12);
           Line(12,4,12,20);
           Line(4,12,8,8);
           Line(4,12,8,16);
           Line(20,12,16,8);
           Line(20,12,16,16);
           Line(12,4,8,8);
           Line(12,4,16,8);
           Line(12,20,8,16);
           Line(12,20,16,16);
         End;
      1: C.RoundRect(4*4,5*4,20*4,19*4,8,8);
      2: C.Ellipse(4*4,4*4,20*4,20*4);
      3:
         Begin
           Line(5,19,19,5);
           Line(10,5,19,5);
           Line(19,5,19,14);
         End;
      4:
         Begin
           C.Polygon([Types.Point(80,16),Types.Point(68,8),Types.Point(20,56),Types.Point(12,80),Types.Point(36,72)]);
           Line(7,13,12,18);
           Line(3,21,21,21);
         End;
      5:
         Begin
           C.Polygon([Types.Point(48,16),Types.Point(80,48),Types.Point(48,80),Types.Point(16,48)]);
           Line(7,18,12,21);
           C.Pen.Color := $00BDE9A6;
           C.Pen.Width := 12;
           Line(3,22,20,22);
         End;
      6:
         Begin
           For I:=0 To 2 Do
             For J:=0 To 2 Do
               Begin
                 C.Brush.Style := bsSolid;
                 If (I+J)Mod 2=0 Then C.Brush.Color := Ink
                 Else C.Brush.Color := $00837463;
                 C.Pen.Style := psClear;
                 Box(4+I*6,4+J*6,9+I*6,9+J*6);
               End;
         End;
      7:
         Begin
           Line(4,5,20,5);
           Line(12,5,12,20);
           Line(8,20,16,20);
         End;
      8:
         Begin
           C.Polygon([Types.Point(12,56),Types.Point(52,16),Types.Point(84,48),Types.Point(52,80),Types.Point(36,80)]);
           Line(8,11,16,19);
           Line(10,21,21,21);
         End;
      9:
         Begin
           C.Arc(5*4,7*4,21*4,21*4,20*4,18*4,6*4,9*4);
           Line(5,4,5,11);
           Line(5,11,12,11);
         End;
      10:
          Begin
            C.Arc(3*4,7*4,19*4,21*4,18*4,9*4,4*4,18*4);
            Line(19,4,19,11);
            Line(19,11,12,11);
          End;
      11:
          Begin
            C.Brush.Style := bsSolid;
            C.Brush.Color := Ink;
            C.Ellipse(4*4,4*4,20*4,20*4);
          End;
      12:
          Begin
            Box(3,5,17,19);
            Line(17,9,22,6);
            Line(22,6,22,18);
            Line(22,18,17,15);
          End;
      13:
          Begin
            Box(3,6,21,19);
            C.Ellipse(8*4,8*4,16*4,16*4);
            Line(6,6,8,3);
            Line(8,3,16,3);
            Line(16,3,18,6);
          End;
      34:
          Begin
            Line(14,3,21,10);Line(17,2,22,7);
            Line(15,6,5,16);Line(18,9,8,19);
            Line(5,16,5,20);Line(5,20,8,19);
          End;
      14:
          Begin
            C.Ellipse(9*4,9*4,15*4,15*4);
            C.Arc(4*4,4*4,20*4,20*4,17*4,5*4,17*4,19*4);
            C.Arc(1*4,1*4,23*4,23*4,19*4,2*4,19*4,22*4);
          End;
      15:
          Begin
            C.Ellipse(3*4,3*4,21*4,21*4);
            Line(12,6,12,12);
            Line(12,12,17,15);
          End;
      16:
          Begin
            Box(2,5,22,19);
            Line(6,9,8,9);
            Line(11,9,13,9);
            Line(16,9,18,9);
            Line(6,13,8,13);
            Line(11,13,13,13);
            Line(16,13,18,13);
            Line(7,16,17,16);
          End;
      17:
          Begin
            Line(4,6,20,6);
            Line(4,12,20,12);
            Line(4,18,20,18);
          End;
      18:
          Begin
            Line(3,9,3,3);
            Line(3,3,9,3);
            Line(15,3,21,3);
            Line(21,3,21,9);
            Line(21,15,21,21);
            Line(21,21,15,21);
            Line(9,21,3,21);
            Line(3,21,3,15);
          End;
      19:
          Begin
            Box(3,5,21,19);
            Box(8,9,16,15);
          End;
      20:
          Begin
            C.Polygon([Types.Point(48,12),Types.Point(20,52),Types.Point(20,72),Types.Point(48,88),Types.Point(76,72),
            Types.Point(76,52)]);
          End;
      21:
          Begin
            Line(9,5,9,19);
            Line(15,5,15,19);
          End;
      22: C.Polygon([Types.Point(28,16),Types.Point(80,48),Types.Point(28,80)]);
      23: Box(6,6,18,18);
      24:
          Begin
            Line(6,6,18,18);
            Line(18,6,6,18);
          End;
      25:
          Begin
            Box(3,4,21,17);
            Line(8,21,16,21);
            Line(12,17,12,21);
          End;
      26: Line(5,19,19,5);
      27:
          Begin
            C.Ellipse(3*4,3*4,21*4,21*4);
            Line(10,10,12,8);
            Line(12,8,12,17);
          End;
      28:
          Begin
            Line(4,6,20,6);
            Box(7,6,17,21);
            Line(9,3,15,3);
            Line(10,10,10,17);
            Line(14,10,14,17);
          End;
      29: C.Polygon([Types.Point(20,12),Types.Point(76,52),Types.Point(48,56),Types.Point(36,84)]);
    End;
    OldMode := SetStretchBltMode(Target.Handle,HALFTONE);
    Try
      Target.CopyRect(Bounds,C,Types.Rect(0,0,96,96));
    Finally
      SetStretchBltMode(Target.Handle,OldMode);
End;
Finally
  B.Free;
End;
End;
Procedure TCaptureIconButton.Paint;

Var Background,Ink: TColor;
  S,I: Integer;
Begin
  if FRecordingStyle then
  begin
    Background:=$362c23;Ink:=$f4ede7;
    if not Enabled then Ink:=$92867B;
    if Down or MouseInControl then begin Background:=$ba7c47;if(FKind=24)and(MouseInControl)then Background:=$453cc4;end;
    Canvas.Brush.Color:=$362c23;Canvas.FillRect(ClientRect);Canvas.Pen.Style:=psClear;Canvas.Brush.Color:=Background;
    Canvas.RoundRect(0,0,Width,Height,Max(2,Round(Height*6/26)),Max(2,Round(Height*6/26)));Canvas.Pen.Style:=psSolid;
    S:=Round(Height*17/26);Canvas.Font.Name:='Segoe UI';Canvas.Font.Style:=[];Canvas.Font.Quality:=fqAntialiased;Canvas.Font.Height:=-Round(Height*13/26);Canvas.Font.Color:=Ink;Canvas.Brush.Style:=bsClear;
    if Tag>=100 then begin FillRecordingCircle(Canvas,ClientRect,Font.Color);Exit;end;
    if FTextButton then
    begin
      for I:=1 to Length(Caption)do if Ord(Caption[I])>127 then begin Canvas.Font.Name:='Microsoft YaHei UI';Break;end;
      if FKind=-1 then begin Canvas.Font.Name:='Microsoft YaHei UI';Canvas.TextOut((Width-Canvas.TextWidth(Caption))div 2,(Height-Canvas.TextHeight(Caption))div 2,Caption);end
      else begin
        if FKind in[11,23]then begin S:=Round(Height*9/26);Canvas.Brush.Style:=bsSolid;Canvas.Brush.Color:=$504cf0;Canvas.Pen.Style:=psClear;
          if FKind=11 then FillRecordingCircle(Canvas,Types.Rect(Round(Height*6/26),(Height-S)div 2,Round(Height*6/26)+S,(Height+S)div 2),$504cf0)
          else Canvas.Rectangle(Round(Height*6/26),(Height-S)div 2,Round(Height*6/26)+S,(Height+S)div 2);Canvas.Pen.Style:=psSolid;Canvas.Brush.Style:=bsClear;
        end else DrawRecordingIcon(Canvas,Types.Rect(Round(Height*6/26),(Height-S)div 2,Round(Height*6/26)+S,(Height+S)div 2),FKind,Ink);
        Canvas.TextOut(Round(Height*6/26)+S+Round(Height*5/26),(Height-Canvas.TextHeight(Caption))div 2,Caption);
      end;
    end else DrawRecordingIcon(Canvas,Types.Rect((Width-S)div 2,(Height-S)div 2,(Width+S)div 2,(Height+S)div 2),FKind,Ink);
    Canvas.Brush.Style:=bsSolid;Exit;
  end;
  Background := FBaseColor;
  Ink := $00E8DED2;
  If Down Then
    Begin
      Background := $00BA7C47;
      Ink := $00F4EDE7;
    End
  Else If MouseInControl Then
         Begin
           Background := $00BA7C47;
           If FKind=24 Then Background := $00453CC4;
         End;
  If Not Enabled Then Ink := $00756857;
  If Tag>=100 Then Ink := Font.Color;
  If FGlyphInk<>clNone Then Ink := FGlyphInk;
  Canvas.Brush.Color := FBaseColor;
  Canvas.FillRect(ClientRect);
  Canvas.Pen.Style := psClear;
  Canvas.Brush.Color := Background;
  Canvas.RoundRect(1,1,Width-1,Height-1,10,10);
  S := Max(10,Round(Height*0.68));
  If FTextButton Then
    Begin
      DrawCaptureIcon(Canvas,Types.Rect(Max(2,Height Div 7),(Height-S)div 2,Max(2,Height Div 7)+S,(Height+S)div 2),FKind
      ,Ink,Background);
      Canvas.Font.Assign(Font);
      Canvas.Font.Color := $f4ede7;
      Canvas.Brush.Style := bsClear;
      Canvas.TextOut(S+Max(6,Height Div 3),(Height-Canvas.TextHeight(Caption))div 2,Caption);
      Canvas.Brush.Style := bsSolid;
    End
  Else DrawCaptureIcon(Canvas,Types.Rect((Width-S)div 2,(Height-S)div 2,(Width+S)div 2,(Height+S)div 2),FKind,Ink,
    Background);
End;
constructor TCaptureIconButton.Create(AOwner:TComponent);
Begin
  inherited;
  FBaseColor := $00251B11;
  FGlyphInk := clNone;
  Flat := True;
End;
var Startup:TGdiStartup;
initialization
  FillChar(Startup,SizeOf(Startup),0);Startup.Version:=1;GdiplusStartup(GdiToken,@Startup,nil);
finalization
  if GdiToken<>0 then GdiplusShutdown(GdiToken);
End.
