
Unit WidgetRenderer;

{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Math,Types,Windows,Graphics,DateUtils,WidgetModel,WorkClock;

Type TWidgetRenderContext = (wcLibrary,wcConfiguration,wcDesktop);

Procedure RenderWidget(C:TCanvas;Const R:TRect;M:TClockInstance;Const T:TClockTemplate;
                       UTC:TDateTime;Transparent:Boolean=False;Coverage:Boolean=False;
                       Context:TWidgetRenderContext=wcLibrary;DPI:Integer=96);
Procedure WidgetDimensions(TemplateIndex:Integer;out W,H:Integer);
Function ClockCitySlots(TemplateIndex:Integer): Integer;

Implementation

Uses FPImage,ClockFaceAssets,ClockZoneTime;

Const
  Supersample = 4;
  FaceBG: array[0..11] Of DWORD = ($15212b,$fdfdfb,$f7f1e5,$f8f5ed,$e9d9b6,$ffffff,$17191c,$ffffff,$18252b,$000000,$122d50,$e8eff7);
  FaceFG: array[0..11] Of DWORD = ($d7e2e8,$26374b,$493b30,$342c25,$493725,$18202a,$e4c47e,$27364a,$d7f8df,$52677d,$d8eaff,$24354b);
  FaceTick: array[0..11] Of DWORD = ($667783,$a0aab5,$b8a58a,$b0a18d,$a18a60,$56616b,$8d7448,$c0c9d3,$55746a,$9aaabd,$52769d,$8199b4);
  FaceSec: array[0..11] Of DWORD = ($83c6b4,$3975e9,$a64b3c,$a47c40,$a64b3c,$d83b36,$e4c47e,$3975e9,$8cf0b2,$3975e9,$6ed5ff,$e16d57);
  Roman: array[0..11] Of string = ('XII','I','II','III','IV','V','VI','VII','VIII','IX','X','XI');
  Chinese: array[0..11] Of string = ('十二','一','二','三','四','五','六','七','八','九','十','十一');
  Week: array[1..7] Of string = ('一','二','三','四','五','六','日');

Type
  TPixel = packed Record
    B,G,R,A: Byte;
  End;
  TPixels = array[0..$7FFFFFF] Of TPixel;
  PPixels = ^TPixels;
  TGlowMask = Class
    Key: string;
    Width,Height: Integer;
    Alpha: array Of Integer;
  End;
  TClockPainter = Class
    Private
      FDC: HDC;
      FBitmap,FOldBitmap: HBITMAP;
      FPixels: PPixels;
      FCanvas: TCanvas;
      FW,FH,FY,FFaceH,FDensity: Double;
      FPhysicalW,FPhysicalH: Integer;
      FModel: TClockInstance;
      FContext: TWidgetRenderContext;
      FTransparent,FCoverage: Boolean;
      FInk,FBack,FAccent: TColor;
      FFont: string;
      FDate,FUTC: TDateTime;
      Function Px(V:Double): Integer;
      Function Ink(Color:TColor): TColor;
      Procedure RectFill(X,Y,W,H:Double;Color:TColor;Radius:Double=0);
      Procedure Circle(X,Y,Radius:Double;Color:TColor;Fill:Boolean=True;StrokeWidth:Double=0;StrokeColor:TColor=clBlack);
      Procedure Stroke(X1,Y1,X2,Y2:Double;Color:TColor;Width:Double;RoundCap:Boolean=False);
      Procedure Font(Size:Double;Weight:Integer;Const Name:String);
      Function TextWidth(Const S:String;Size:Double;Weight:Integer=700;Const Name:String='';Tracking:Double=0): Double;
      Procedure Text(Const S:String;X,Y,Size:Double;Color:TColor;Weight:Integer=700;Const Name:String='';Tracking:Double=0);
      Function DigitsSize: Double;
      Function LineHeight(Size:Double;Weight:Integer=700;Const Family:String=''): Double;
      Procedure Stack(Const Main,Above,Below:String;MainColor:TColor;MainSize:Double=0;Weight:Integer=700;Const Family:String='');
      Procedure Ring(Progress:Double;Const Value:String;Below:String='');
      Procedure Dial(CX,CY,Size,Hour,Minute,Second:Double;ShowSeconds:Boolean);
      Procedure RoundFace(Kind:Integer);
      Procedure Flip(Const Value:String);
      Procedure Worlds;
      Procedure GlowDigits(Const Value:String);
      Procedure Hourglass(X,Y:Double);
      Function ClockText(AtTime:TDateTime;Seconds:Boolean): string;
    Public
      constructor Create(Const R:TRect;M:TClockInstance;UTC:TDateTime;Transparent,Coverage:Boolean;Context:TWidgetRenderContext;DPI:Integer);
      destructor Destroy;
      override;
      Procedure Paint;
      Procedure CopyTo(C:TCanvas;Const R:TRect);
  End;

Var LastGlow: TGlowMask;

Function CSS(V:DWORD): TColor;
Begin
  Result := ((V And $ff)shl 16)Or(V And $ff00)Or((V shr 16)And $ff);
End;

Procedure WidgetDimensions(TemplateIndex:Integer;out W,H:Integer);
Begin
  W := 125;
  If TemplateIndex>=24 Then H := 112
  Else H := 70;
End;

Function ClockCitySlots(TemplateIndex:Integer): Integer;
Begin
  Case TemplateIndex Of
    20,23: Result := 2;
    21: Result := 3;
    22: Result := 4;
    Else Result := 0;
  End;
End;

Function TClockPainter.Px(V:Double): Integer;
Begin
  Result := Round(V*FDensity*Supersample);
End;

Function TClockPainter.Ink(Color:TColor): TColor;
Begin
  If FCoverage Then Result := clWhite
  Else Result := Color;
End;

constructor TClockPainter.Create(Const R:TRect;M:TClockInstance;UTC:TDateTime;Transparent,Coverage:Boolean;Context:TWidgetRenderContext;DPI:Integer);

Var BI: TBitmapInfo;
  Outside: TColor;
Begin
  inherited Create;
  FModel := M;
  FContext := Context;
  FTransparent := Transparent;
  FCoverage := Coverage;
  FPhysicalW := R.Right-R.Left;
  FPhysicalH := R.Bottom-R.Top;
  If Context=wcDesktop Then FDensity := FPhysicalW/125
  Else FDensity := Math.Max(1,DPI)/96;
  FW := FPhysicalW/FDensity;
  FH := FPhysicalH/FDensity;
  If M.TemplateIndex>=24 Then
    Begin
      If Context=wcConfiguration Then FFaceH := 158
      Else FFaceH := 112;
    End
  Else If Context=wcConfiguration Then FFaceH := 92
  Else FFaceH := 70;
  FY := Math.Max(0,(FH-FFaceH)/2);
  FillChar(BI,SizeOf(BI),0);
  BI.bmiHeader.biSize := SizeOf(BI.bmiHeader);
  BI.bmiHeader.biWidth := FPhysicalW*Supersample;
  BI.bmiHeader.biHeight := -FPhysicalH*Supersample;
  BI.bmiHeader.biPlanes := 1;
  BI.bmiHeader.biBitCount := 32;
  BI.bmiHeader.biCompression := BI_RGB;
  FDC := CreateCompatibleDC(0);
  FBitmap := CreateDIBSection(FDC,BI,DIB_RGB_COLORS,Pointer(FPixels),0,0);
  If (FDC=0)Or(FBitmap=0)Then RaiseLastOSError;
  FOldBitmap := SelectObject(FDC,FBitmap);
  FCanvas := TCanvas.Create;
  FCanvas.Handle := FDC;
  FCanvas.Font.Quality := fqAntialiased;
  FInk := CSS($24354b);
  FBack := CSS($edf1f7);
  FAccent := M.Accent;
  FFont := 'Segoe UI';
  If Context=wcDesktop Then FFont := M.Font;
  Case M.TemplateIndex Of
    2,3:
         Begin
           FBack := CSS($172330);
           FInk := CSS($8fffc4);
         End;
    7:
       Begin
         FBack := CSS($172330);
         FInk := CSS($72e5ff);
       End;
  End;
  If M.TemplateIndex>=24 Then FBack := CSS($e8edf4);
  If M.Theme=2 Then
    Begin
      FBack := CSS($192535);
      FInk := CSS($e5efff);
    End;
  If M.Theme=1 Then
    Begin
      FBack := clWhite;
      FInk := CSS($24354b);
    End;
  If M.TemplateIndex>=24 Then FBack := CSS($e8edf4);
  If Context=wcDesktop Then FInk := clWhite;
  FUTC := UTC;
  FDate := ClockLocalTime(M.Zone,UTC);
  If Transparent Then Outside := clBlack
  Else Outside := clWhite;
  FCanvas.Brush.Color := Outside;
  FCanvas.FillRect(0,0,FPhysicalW*Supersample,FPhysicalH*Supersample);
  If Not Transparent And(Context=wcConfiguration)Then RectFill(0,0,FW,FH,CSS($e6ebf3),6);
  If Not Transparent Then RectFill(0,FY,FW,FFaceH,FBack,5);
  IntersectClipRect(FDC,0,Px(FY),FPhysicalW*Supersample,Math.Min(FPhysicalH*Supersample,Px(FY+FFaceH)));
End;

destructor TClockPainter.Destroy;
Begin
  If FCanvas<>Nil Then
    Begin
      FCanvas.Handle := 0;
      FCanvas.Free;
    End;
  If FOldBitmap<>0 Then SelectObject(FDC,FOldBitmap);
  If FBitmap<>0 Then DeleteObject(FBitmap);
  If FDC<>0 Then DeleteDC(FDC);
  inherited;
End;

Procedure TClockPainter.RectFill(X,Y,W,H:Double;Color:TColor;Radius:Double);
Begin
  Radius := Math.Min(Radius,Math.Min(W,H)/2);
  FCanvas.Pen.Style := psClear;
  FCanvas.Brush.Style := bsSolid;
  FCanvas.Brush.Color := Ink(Color);
  If Radius>0 Then FCanvas.RoundRect(Px(X),Px(Y),Px(X+W),Px(Y+H),Px(Radius*2),Px(Radius*2))
  Else FCanvas.FillRect(Px(X),Px(Y),Px(X+W),Px(Y+H));
  FCanvas.Pen.Style := psSolid;
End;

Procedure TClockPainter.Circle(X,Y,Radius:Double;Color:TColor;Fill:Boolean;StrokeWidth:Double;StrokeColor:TColor);
Begin
  FCanvas.Brush.Style := bsClear;
  If Fill Then
    Begin
      FCanvas.Brush.Style := bsSolid;
      FCanvas.Brush.Color := Ink(Color);
    End;
  FCanvas.Pen.Style := psClear;
  If StrokeWidth>0 Then
    Begin
      FCanvas.Pen.Style := psSolid;
      FCanvas.Pen.Width := Math.Max(1,Px(StrokeWidth));
      FCanvas.Pen.Color := Ink(StrokeColor);
    End;
  FCanvas.Ellipse(Px(X-Radius),Px(Y-Radius),Px(X+Radius),Px(Y+Radius));
  FCanvas.Brush.Style := bsSolid;
  FCanvas.Pen.Style := psSolid;
  FCanvas.Pen.Width := 1;
End;

Procedure TClockPainter.Stroke(X1,Y1,X2,Y2:Double;Color:TColor;Width:Double;RoundCap:Boolean);
Begin
  FCanvas.Pen.Style := psSolid;
  FCanvas.Pen.Width := Math.Max(1,Px(Width));
  FCanvas.Pen.Color := Ink(Color);
  If RoundCap Then FCanvas.Pen.EndCap := pecRound
  Else FCanvas.Pen.EndCap := pecFlat;
  FCanvas.Line(Px(X1),Px(Y1),Px(X2),Px(Y2));
  FCanvas.Pen.Width := 1;
End;

Procedure TClockPainter.Font(Size:Double;Weight:Integer;Const Name:String);

Var Family: string;
Begin
  Family := Name;
  If Family=''Then Family := FFont;
  If (Weight=300)And(Family='Segoe UI')Then Family := 'Segoe UI Light';
  If (Weight=600)And(Family='Segoe UI')Then Family := 'Segoe UI Semibold';
  FCanvas.Font.Name := Family;
  FCanvas.Font.Height := -Math.Max(1,Px(Size));
  FCanvas.Font.Style := [];
  If Weight>=700 Then FCanvas.Font.Style := [fsBold];
  FCanvas.Font.Quality := fqAntialiased;
End;

Function TClockPainter.TextWidth(Const S:String;Size:Double;Weight:Integer;Const Name:String;Tracking:Double): Double;

Var Family: string;
  U: UnicodeString;
  I: Integer;
Begin
  Family := Name;
  If Family=''Then Family:=FFont;
  U := UTF8Decode(S);
  // DirectWrite's CJK fallback in the HTML is YaHei. GDI's implicit font
  // linking otherwise selects a visibly different serif face on some PCs.
  If Family='Segoe UI'Then For I:=1 To Length(U) Do
                                            If Ord(U[I])>$2e7f Then
                                              Begin
                                                Family := 'Microsoft YaHei UI';
                                                Break;
                                              End;
  Font(Size,Weight,Family);
  Result := FCanvas.TextWidth(S)/(FDensity*Supersample)+Math.Max(0,Length(U)-1)*Tracking;
End;

Procedure TClockPainter.Text(Const S:String;X,Y,Size:Double;Color:TColor;Weight:Integer;Const Name:String;Tracking:Double);

Var W,Left: Double;
  U: UnicodeString;
  I: Integer;
  Glyph: string;
Begin
  If S=''Then Exit;
  W := TextWidth(S,Size,Weight,Name,Tracking);
  Left := X-W/2;
  FCanvas.Brush.Style := bsClear;
  FCanvas.Font.Color := Ink(Color);
  If Tracking=0 Then FCanvas.TextOut(Px(Left),Px(Y),S)
  Else
    Begin
      U := UTF8Decode(S);
      For I:=1 To Length(U) Do
        Begin
          Glyph := UTF8Encode(Copy(U,I,1));
          FCanvas.TextOut(Px(Left),Px(Y),Glyph);
          Left := Left+FCanvas.TextWidth(Glyph)/(FDensity*Supersample)+Tracking;
        End;
    End;
  FCanvas.Brush.Style := bsSolid;
End;

Function TClockPainter.DigitsSize: Double;
Begin
  If FContext=wcConfiguration Then Result := 24
  Else Result := 19;
End;

Function TClockPainter.LineHeight(Size:Double;Weight:Integer;Const Family:String): Double;
Begin
  Font(Size,Weight,Family);
  Result := Ceil(FCanvas.TextHeight('Mg')/(FDensity*Supersample));
End;

Function TClockPainter.ClockText(AtTime:TDateTime;Seconds:Boolean): string;

Var FormatText: string;
  H: Integer;
Begin
  If FModel.Format24 Then
    Begin
      FormatText := 'hh:nn';
      If Seconds Then FormatText := FormatText+':ss';
      Result := FormatDateTime(FormatText,AtTime);
    End
  Else
    Begin
      H := HourOf(AtTime)Mod 12;
      If H=0 Then H := 12;
      Result := Format('%.2d:%.2d',[H,MinuteOf(AtTime)]);
      If Seconds Then Result := Result+Format(':%.2d',[SecondOf(AtTime)]);
      If HourOf(AtTime)<12 Then Result := Result+' am'
      Else Result := Result+' pm';
    End;
End;

Procedure TClockPainter.Stack(Const Main,Above,Below:String;MainColor:TColor;MainSize:Double;Weight:Integer;Const Family:String);

Var Height,Y,MainHeight: Double;
Begin
  If MainSize=0 Then MainSize := DigitsSize;
  MainHeight := LineHeight(MainSize,Weight,Family);
  Height := MainHeight;
  If Above<>''Then Height := Height+14;
  If Below<>''Then Height := Height+14;
  Y := FY+(FFaceH-Height)/2;
  If Above<>''Then
    Begin
      Text(Above,FW/2,Y-2,10,FInk,400);
      Y := Y+14;
    End;
  Text(Main,FW/2,Y+1,MainSize,MainColor,Weight,Family,-0.6);
  Y := Y+MainHeight+3;
  If Below<>''Then Text(Below,FW/2,Y-2,10,FInk,400);
End;

Procedure TClockPainter.Ring(Progress:Double;Const Value:String;Below:String);

Var CX,CY,Y,Angle,Height: Double;
  Count,I: Integer;
  Points: array Of TPoint;
Begin
  // The prototype's flex column shrinks the 63px ring to 56px in the
  // 70px pomodoro face; its fixed 53px inner disk does not shrink.
  Height := 63;
  If Below<>''Then Height := Math.Min(63,FFaceH-14);
  Y := FY+(FFaceH-Height-Ord(Below<>'')*14)/2;
  CX := FW/2;
  CY := Y+Height/2;
  FCanvas.Pen.Style := psClear;
  FCanvas.Brush.Color := Ink(CSS($d8e1ef));
  FCanvas.Ellipse(Px(CX-31.5),Px(Y),Px(CX+31.5),Px(Y+Height));
  FCanvas.Pen.Style := psSolid;
  Progress := EnsureRange(Progress,0.0,1.0);
  If Progress>0 Then
    Begin
      Count := Math.Max(2,Ceil(Progress*360));
      SetLength(Points,Count+2);
      Points[0] := Types.Point(Px(CX),Px(CY));
      For I:=0 To Count Do
        Begin
          Angle := I/Count*Progress*2*Pi-Pi/2;
          Points[I+1] := Types.Point(Px(CX+Cos(Angle)*31.5),Px(CY+Sin(Angle)*Height/2));
        End;
      FCanvas.Brush.Color := Ink(FAccent);
      FCanvas.Pen.Style := psClear;
      FCanvas.Polygon(Points);
      FCanvas.Pen.Style := psSolid;
    End;
  Circle(CX,CY,26.5,CSS($edf1f7));
  Text(Value,CX,CY-7,10,CSS($24354b),600);
  If Below<>''Then Text(Below,CX,Y+Height+1,10,FInk,400);
End;

Procedure TClockPainter.Dial(CX,CY,Size,Hour,Minute,Second:Double;ShowSeconds:Boolean);

Var I: Integer;
  A,Rad: Double;
  Points: array[0..2] Of TPoint;
Procedure Hand(Value,Length,Width:Double;Color:TColor);
Begin
  A := Value*Pi/180-Pi/2;
  Stroke(CX,CY,CX+Cos(A)*Length,CY+Sin(A)*Length,Color,Width,True);
End;
Begin
  Rad := Size/2;
  If Not FTransparent Then Circle(CX,CY,Rad-2,FBack);
  For I:=0 To 11 Do
    Begin
      A := I*Pi/6-Pi/2;
      Points[0] := Types.Point(Px(CX),Px(CY));
      Points[1] := Types.Point(Px(CX+Cos(A)*(Rad-2)),Px(CY+Sin(A)*(Rad-2)));
      Points[2] := Types.Point(Px(CX+Cos(A+Pi/180)*(Rad-2)),Px(CY+Sin(A+Pi/180)*(Rad-2)));
      FCanvas.Brush.Color := Ink(CSS($a7b3c3));
      FCanvas.Pen.Style := psClear;
      FCanvas.Polygon(Points);
    End;
  Circle(CX,CY,Rad-4.5,clBlack,False,5,CSS($edf1f7));
  Circle(CX,CY,Rad-1,FBack,False,2,FAccent);
  Hand(Hour*30+Minute/2,Size*0.25,2,FInk);
  Hand(Minute*6,Size*0.36,2,FInk);
  If ShowSeconds Then Hand(Second*6,Size*0.40,1,FAccent);
  Circle(CX,CY,2,FAccent);
End;

Procedure TClockPainter.RoundFace(Kind:Integer);

Var BG,FG,Tick,Sec,SecondInk: TColor;
  Size,Scale,CX,CY,Angle,Outer,Inner,LabelRadius,StrokeWidth,H,M,S: Double;
  I: Integer;
  FillFace,Labels: Boolean;
  Value,Family: string;
  FontSize: Double;
Procedure Hand(Value,Length,Width:Double;Color:TColor);
Begin
  Angle := Value*Pi/30-Pi/2;
  Stroke(CX,CY,CX+Cos(Angle)*Length*Scale,CY+Sin(Angle)*Length*Scale,Color,Width*Scale,True);
End;
Begin
  If FContext=wcConfiguration Then Size := 150
  Else Size := 106;
  Scale := Size/160;
  CX := FW/2;
  CY := FY+FFaceH/2;
  BG := CSS(FaceBG[Kind]);
  FG := CSS(FaceFG[Kind]);
  Tick := CSS(FaceTick[Kind]);
  Sec := CSS(FaceSec[Kind]);
  FillFace := Kind<>9;
  If FModel.Theme=2 Then
    Begin
      BG := CSS($172330);
      FG := CSS($e5efff);
      Tick := CSS($8494a8);
      FillFace := True;
    End;
  If FModel.Theme=1 Then
    Begin
      BG := clWhite;
      FG := CSS($24354b);
      Tick := CSS($a0aab5);
      FillFace := True;
    End;
  If FModel.HandColor<>''Then If Not TryStrToInt(FModel.HandColor,FG)Then FG := CSS(FaceFG[Kind]);
  StrokeWidth := 0.8;
  If Kind=6 Then StrokeWidth := 3;
  Circle(CX,CY,77*Scale,BG,FillFace,StrokeWidth*Scale,Tick);
  If FModel.Ticks Then For I:=0 To 59 Do
                         Begin
                           Angle := I*Pi/30-Pi/2;
                           Outer := 70;
                           Inner := 67;
                           StrokeWidth := 0.55;
                           BG := Tick;
                           If I Mod 5=0 Then
                             Begin
                               Inner := 62;
                               StrokeWidth := 1.5;
                               If Kind=5 Then StrokeWidth := 3;
                               BG := FG;
                             End;
                           Stroke(CX+Cos(Angle)*Outer*Scale,CY+Sin(Angle)*Outer*Scale,CX+Cos(Angle)*Inner*Scale,CY+Sin(Angle)*Inner*Scale,BG,StrokeWidth*Scale);
                         End;
  Labels := Kind In[1,2,3,4,6,8,10];
  If Labels Then For I:=0 To 11 Do
                   Begin
                     Value := IntToStr(I);
                     If I=0 Then Value := '12';
                     If Kind=2 Then Value := Chinese[I];
                     If Kind=3 Then Value := Roman[I];
                     FontSize := 15;
                     If Kind In[2,3]Then FontSize := 12;
                     Family := FFont;
                     If Kind In[3,4]Then Family := 'Georgia';
                     Angle := I*Pi/6-Pi/2;
                     LabelRadius := 49*Scale;
                     Text(Value,CX+Cos(Angle)*LabelRadius,CY+Sin(Angle)*LabelRadius-FontSize*Scale*0.60,FontSize*Scale,FG,400,Family);
                   End;
  H := HourOf(FDate)*5+MinuteOf(FDate)/12;
  M := MinuteOf(FDate)+SecondOf(FDate)/60;
  S := SecondOf(FDate);
  StrokeWidth := 3;
  If Kind=5 Then StrokeWidth := 5;
  Hand(H,37,StrokeWidth,FG);
  StrokeWidth := 2;
  If Kind=5 Then StrokeWidth := 4;
  Hand(M,57,StrokeWidth,FG);
  SecondInk := FAccent;
  If FAccent=CSS($3975e9)Then SecondInk := Sec;
  If FModel.Seconds Then Hand(S,65,1,SecondInk);
  Circle(CX,CY,3*Scale,Sec);
End;

Procedure TClockPainter.Flip(Const Value:String);

Var Parts: TStringList;
  I: Integer;
  W,X,Y,Height: Double;
Begin
  Parts := TStringList.Create;
  Try
    Parts.StrictDelimiter := True;
    Parts.Delimiter := ':';
    Parts.DelimitedText := Value;
    W := 0;
    For I:=0 To Parts.Count-1 Do
      W := W+TextWidth(Parts[I],19,700)+8;
    If Parts.Count>1 Then W := W+(Parts.Count-1)*4;
    X := (FW-W)/2;
    Height := LineHeight(19)+12;
    Y := FY+(FFaceH-Height)/2;
    For I:=0 To Parts.Count-1 Do
      Begin
        W := TextWidth(Parts[I],19,700)+8;
        RectFill(X,Y,W,Height,CSS($354356),3);
        Text(Parts[I],X+W/2,Y+7,19,clWhite);
        X := X+W+4;
      End;
  Finally
    Parts.Free;
End;
End;

Procedure TClockPainter.Worlds;

Var Count,I,J,Col,Row,Columns: Integer;
  Times,Cities: array[0..3] Of string;
  Widths: array[0..3] Of Double;
  MaxW,TotalW,X,Y,RowH,Size: Double;
  DT: TDateTime;
Begin
  Count := ClockCitySlots(FModel.TemplateIndex);
  If Count=0 Then Exit;
  Size := 14;
  If FContext=wcConfiguration Then Size := 16;
  For I:=0 To Count-1 Do
    Begin
      DT := ClockLocalTime(FModel.Zones[I],FUTC);
      Times[I] := ClockText(DT,False);
      Cities[I] := FModel.Zones[I];
      For J:=0 To High(ZoneKeys) Do
        If FModel.Zones[I]=ZoneKeys[J]Then Cities[I] := Tr(ZoneNames[J]);
      If FModel.Zones[I]='China Standard Time'Then Cities[I] := Tr('北京');
      Widths[I] := Math.Max(TextWidth(Times[I],Size,700,'',-0.6),TextWidth(Cities[I],10,400));
      If FModel.TemplateIndex=23 Then Widths[I] := Math.Max(38,TextWidth(Cities[I],10,400));
    End;
  Columns := Count;
  RowH := 11+3+LineHeight(Size);
  If FModel.TemplateIndex=23 Then RowH := 11+3+38;
  If FModel.TemplateIndex=22 Then Columns := 2;
  MaxW := 0;
  For I:=0 To Count-1 Do
    MaxW := Math.Max(MaxW,Widths[I]);
  TotalW := 0;
  If FModel.TemplateIndex=22 Then
    Begin
      For I:=0 To Columns-1 Do
        TotalW := TotalW+MaxW;
      TotalW := TotalW+12;
    End
  Else
    Begin
      For I:=0 To Count-1 Do
        TotalW := TotalW+Widths[I];
      TotalW := TotalW+(Count-1)*8;
    End;
  Y := FY+(FFaceH-(RowH*((Count+Columns-1)Div Columns)+Ord(FModel.TemplateIndex=22)*4))/2;
  X := (FW-TotalW)/2;
  For I:=0 To Count-1 Do
    Begin
      Col := I Mod Columns;
      Row := I Div Columns;
      If FModel.TemplateIndex=22 Then X := (FW-TotalW)/2+Col*(MaxW+12)+MaxW/2
      Else X := X+Widths[I]/2;
      Text(Cities[I],X,Y+Row*(RowH+4)-2,10,FInk,400);
      If FModel.TemplateIndex=23 Then
        Begin
          DT := ClockLocalTime(FModel.Zones[I],FUTC);
          Dial(X,Y+14+19,38,HourOf(DT),MinuteOf(DT),SecondOf(DT),FModel.Seconds);
        End
      Else Text(Times[I],X,Y+Row*(RowH+4)+14,Size,FInk,700,'',-0.6);
      If FModel.TemplateIndex<>22 Then X := X+Widths[I]/2+8;
    End;
End;

Procedure TClockPainter.GlowDigits(Const Value:String);

Var MaskDC: HDC;
  MaskBitmap,Old: HBITMAP;
  Mask: TCanvas;
  BI: TBitmapInfo;
  Pixels: PPixels;
  A,B: array Of Integer;
  W,H,X,Y,I,K,Radius,Left,Right,Sum,N,Alpha,Inv: Integer;
  GX,GY,Size: Double;
  Color: TColor;
  R,G,Blue: Byte;
  Key,Glyph: string;
  U: UnicodeString;
Begin
  // A separable three-box blur approximates the CSS 8px text-shadow without
  // extra libraries. The foreground remains normal native text.
  W := FPhysicalW*Supersample;
  H := FPhysicalH*Supersample;
  N := W*H;
  Key := Value+'|'+FFont+'|'+FloatToStr(FDensity)+'|'+FloatToStr(FFaceH)+'|'+FloatToStr(FY)+'|'+FloatToStr(DigitsSize);
  If (LastGlow<>Nil)And(LastGlow.Key=Key)And(LastGlow.Width=W)And(LastGlow.Height=H)Then A := LastGlow.Alpha
  Else
    Begin
      FillChar(BI,SizeOf(BI),0);
      BI.bmiHeader.biSize := SizeOf(BI.bmiHeader);
      BI.bmiHeader.biWidth := W;
      BI.bmiHeader.biHeight := -H;
      BI.bmiHeader.biPlanes := 1;
      BI.bmiHeader.biBitCount := 32;
      MaskDC := CreateCompatibleDC(0);
      MaskBitmap := CreateDIBSection(MaskDC,BI,DIB_RGB_COLORS,Pointer(Pixels),0,0);
      Old := SelectObject(MaskDC,MaskBitmap);
      Mask := TCanvas.Create;
      Try
        Mask.Handle := MaskDC;
        Mask.Brush.Color := clBlack;
        Mask.FillRect(0,0,W,H);
        Size := DigitsSize;
        Font(Size,700,FFont);
        Mask.Font.Assign(FCanvas.Font);
        Mask.Font.Color := clWhite;
        Mask.Brush.Style := bsClear;
        GX := FW/2-TextWidth(Value,Size,700,'',-0.6)/2;
        GY := FY+(FFaceH-Size*1.2)/2;
        U := UTF8Decode(Value);
        For I:=1 To Length(U) Do
          Begin
            Glyph := UTF8Encode(Copy(U,I,1));
            Mask.TextOut(Px(GX),Px(GY),Glyph);
            GX := GX+Mask.TextWidth(Glyph)/(FDensity*Supersample)-0.6;
          End;
        GdiFlush;
        SetLength(A,N);
        SetLength(B,N);
        For I:=0 To N-1 Do
          A[I] := Pixels^[I].B;
        Radius := Math.Max(1,Px(3.2));
        For K:=0 To 2 Do
          Begin
            For Y:=0 To H-1 Do
              Begin
                Sum := 0;
                For X:=0 To Math.Min(W-1,Radius) Do
                  Inc(Sum,A[Y*W+X]);
                For X:=0 To W-1 Do
                  Begin
                    Left := Math.Max(0,X-Radius);
                    Right := Math.Min(W-1,X+Radius);
                    B[Y*W+X] := Sum Div(Right-Left+1);
                    If X-Radius>=0 Then Dec(Sum,A[Y*W+X-Radius]);
                    If X+Radius+1<W Then Inc(Sum,A[Y*W+X+Radius+1]);
                  End;
              End;
            For X:=0 To W-1 Do
              Begin
                Sum := 0;
                For Y:=0 To Math.Min(H-1,Radius) Do
                  Inc(Sum,B[Y*W+X]);
                For Y:=0 To H-1 Do
                  Begin
                    Left := Math.Max(0,Y-Radius);
                    Right := Math.Min(H-1,Y+Radius);
                    A[Y*W+X] := Sum Div(Right-Left+1);
                    If Y-Radius>=0 Then Dec(Sum,B[(Y-Radius)*W+X]);
                    If Y+Radius+1<H Then Inc(Sum,B[(Y+Radius+1)*W+X]);
                  End;
              End;
          End;
        If LastGlow=Nil Then LastGlow := TGlowMask.Create;
        LastGlow.Key := Key;
        LastGlow.Width := W;
        LastGlow.Height := H;
        LastGlow.Alpha := A;
      Finally
        Mask.Handle := 0;
        Mask.Free;
        SelectObject(MaskDC,Old);
        DeleteObject(MaskBitmap);
        DeleteDC(MaskDC);
    End;
End;
GdiFlush;
Color := CSS($00baff);
If FCoverage Then Color := clWhite;
Color := ColorToRGB(Color);
R := GetRValue(Color);
G := GetGValue(Color);
Blue := GetBValue(Color);
For I:=0 To N-1 Do
  Begin
    Alpha := A[I];
    Inv := 255-Alpha;
    FPixels^[I].R := (R*Alpha+FPixels^[I].R*Inv)Div 255;
    FPixels^[I].G := (G*Alpha+FPixels^[I].G*Inv)Div 255;
    FPixels^[I].B := (Blue*Alpha+FPixels^[I].B*Inv)Div 255;
  End;
Text(Value,FW/2,FY+(FFaceH-DigitsSize*1.2)/2,DigitsSize,FInk,700,'',-0.6);
End;

Procedure TClockPainter.Hourglass(X,Y:Double);

Var Image: TFPMemoryImage;
  Color: TFPColor;
  DX,DY,Left,Top,W,H,Index,A,Inv,R,G,B: Integer;
Begin
  Image := HourglassImage;
  Left := Px(X);
  Top := Px(Y);
  W := Px(24);
  H := Px(29);
  GdiFlush;
  For DY:=0 To H-1 Do
    For DX:=0 To W-1 Do
      Begin
        If (Left+DX<0)Or(Top+DY<0)Or(Left+DX>=FPhysicalW*Supersample)Or(Top+DY>=FPhysicalH*Supersample)Then Continue;
        Color := Image.Colors[DX*Image.Width Div W,DY*Image.Height Div H];
        A := Color.Alpha shr 8;
        If A=0 Then Continue;
        R := Color.Red shr 8;
        G := Color.Green shr 8;
        B := Color.Blue shr 8;
        If FCoverage Then
          Begin
            R := 255;
            G := 255;
            B := 255;
          End;
        Inv := 255-A;
        Index := (Top+DY)*FPhysicalW*Supersample+Left+DX;
        FPixels^[Index].R := (R*A+FPixels^[Index].R*Inv)Div 255;
        FPixels^[Index].G := (G*A+FPixels^[Index].G*Inv)Div 255;
        FPixels^[Index].B := (B*A+FPixels^[Index].B*Inv)Div 255;
      End;
End;

Procedure TClockPainter.Paint;

Var Info: TShiftInfo;
  Value,DateText,Left,LabelText,Income: string;
  Elapsed,Remaining: QWord;
  Y,Height,Size: Double;
  Count,I: Integer;
Begin
  If FModel.TemplateIndex>=24 Then
    Begin
      RoundFace(FModel.TemplateIndex-24);
      Exit;
    End;
  Value := ClockText(FDate,FModel.Seconds);
  DateText := Format(Tr('%d月%d日周%s'),[MonthOf(FDate),DayOf(FDate),Week[DayOfTheWeek(FDate)]]);
  if FModel.TemplateIndex in[8,10,13]then Info:=CalculateSchedule(FDate,CountdownSchedule(FModel.Schedule))
  else Info := CalculateSchedule(FDate,FModel.Schedule);
  Left := CountdownText(Info.RemainingMilliseconds Div 1000);
  If Info.State=ssRest Then Left := Tr('休息日');
  Income := FModel.Currency+MoneyText(Info.IncomeCents);
  Elapsed := FModel.Elapsed;
  Remaining := FModel.Remaining;
  Case FModel.TemplateIndex Of
    0: Stack(Value,'','',FInk);
    1: Dial(FW/2,FY+FFaceH/2,55,HourOf(FDate),MinuteOf(FDate),SecondOf(FDate),FModel.Seconds);
    2: Flip(Value);
    3: Stack(Value,'','',FInk,DigitsSize,700,'Consolas');
    4: Ring(SecondOf(FDate)/60,Value);
    5: Stack(Value,'',DateText,FInk);
    6:
       Begin
         Size := 25;
         If FContext=wcConfiguration Then Size := 24;
         Stack(Value,'','',FInk,Size,300);
       End;
    7: GlowDigits(Value);
    8:
       Begin
         LabelText := FModel.Title;
         If (LabelText='')And(FModel.EndLabel<>'')Then LabelText := UTF8String(Tr('距离'))+FModel.EndLabel;
         If (FContext<>wcLibrary)And FModel.Seconds And(Info.State<>ssRest)Then Left := Left+'.'+Format('%.3d',[Info.RemainingMilliseconds Mod 1000]);
         Stack(Left,LabelText,'',FInk);
       End;
    9:
       Begin
         Size := DigitsSize;
         Height := LineHeight(Size)+5+11+6;
         Y := FY+(FFaceH-Height)/2;
         Text(IntToStr(Round(Info.Progress*100))+'%',FW/2,Y+1,Size,FInk,700,'',-0.6);
         Y := Y+LineHeight(Size)+3;
         RectFill(FW*0.1,Y,FW*0.8,5,CSS($d7e1ef),8);
         If Info.Progress>0 Then RectFill(FW*0.1,Y,FW*0.8*Info.Progress,5,FAccent,8);
         Text(Tr('今日工作进度'),FW/2,Y+6,10,FInk,400);
       End;
    10: Ring(Info.Progress,Left);
    11:
        Begin
          LabelText := FModel.IncomeLabel;
          If LabelText=UTF8String(Tr('收入'))Then LabelText := UTF8String(Tr('今日收入'));
          Stack(Income,LabelText,'',CSS($23845e));
        End;
    12:
        Begin
          LabelText := FModel.IncomeLabel;
          If LabelText<>''Then LabelText := LabelText+' ';
          Stack(Left,'',LabelText+Income,FInk);
        End;
    13:
        Begin
          Count := 0;
          For I:=0 To 6 Do
            If (FModel.Schedule.WorkDaysMask And(1 shl I))<>0 Then Inc(Count);
          Stack(Left,DateText,Format(Tr('工作日 %d 天 / 周'),[Count]),FInk);
        End;
    14: Stack(CountdownText(Elapsed Div 1000),'',Tr('秒表'),FInk);
    15: Dial(FW/2,FY+FFaceH/2,55,0,(Elapsed Div 60000)mod 60,(Elapsed Mod 60000)/1000,FModel.Seconds);
    16:
        Begin
          Size := 14;
          If FContext=wcConfiguration Then Size := 24;
          Stack(CountdownText(Elapsed Div 1000)+'.'+Format('%.3d',[Elapsed Mod 1000]),'','',FInk,Size,700,'Consolas');
        End;
    17: Stack(CountdownText(Remaining Div 1000),'',Tr('倒计时'),FInk);
    18: Ring(Remaining/Math.Max(QWord(1),FModel.DurationMS),CountdownText(Remaining Div 1000),Tr('专注时间'));
    19:
        Begin
          Size := DigitsSize;
          Height := LineHeight(24,400)+LineHeight(Size)+3;
          Y := FY+(FFaceH-Height)/2;
          Hourglass(FW/2-12,Y);
          Text(CountdownText(Remaining Div 1000),FW/2,Y+LineHeight(24,400)+4,Size,FInk,700,'',-0.6);
        End;
    20..23: Worlds;
  End;
End;

Procedure TClockPainter.CopyTo(C:TCanvas;Const R:TRect);

Var Mode: Integer;
Begin
  GdiFlush;
  Mode := SetStretchBltMode(C.Handle,HALFTONE);
  SetBrushOrgEx(C.Handle,0,0,Nil);
  Try
    If Not StretchBlt(C.Handle,R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top,FDC,0,0,FPhysicalW*Supersample,FPhysicalH*Supersample,SRCCOPY)Then RaiseLastOSError;
  Finally
    SetStretchBltMode(C.Handle,Mode);
End;
End;

Procedure RenderWidget(C:TCanvas;Const R:TRect;M:TClockInstance;Const T:TClockTemplate;UTC:TDateTime;
                       Transparent:Boolean;Coverage:Boolean;Context:TWidgetRenderContext;DPI:Integer);

Var Painter: TClockPainter;
Begin
  If (R.Right<=R.Left)Or(R.Bottom<=R.Top)Then Exit;
  Painter := TClockPainter.Create(R,M,UTC,Transparent,Coverage,Context,DPI);
  Try
    Painter.Paint;
    Painter.CopyTo(C,R);
  Finally
    Painter.Free;
End;
End;
finalization
LastGlow.Free;
End.
