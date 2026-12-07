
Unit CursorThemes;
{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Math,Windows,fpjson,jsonparser,FPImage,FPReadPNG,FPWritePNG,V16Storage,ToolsConfig;

Const CursorRoleCount = 17;
  CursorAnimationFrames = 12;
  SystemCursorIDs: array[0..16] Of DWORD = (32512,32651,32650,32514,32515,32513,32631,32648,32645,32644,32642,
                                            32643,32646,32516,32649,32671,32672);

Type
  TCursorTheme = Record
    ID: Integer;
    Name: string;
    HotX,HotY: array[0..16] Of Integer;
  End;
  TCursorManager = Class
    Private FThemes: array Of TCursorTheme;
      FBackup: array[0..16] Of HCURSOR;
      FSelected,FScale: Integer;
      FEnabled,FAnimated,FOwnsSystem,FSystemCursorChangesAllowed: Boolean;
      FX,FY: array[0..16] Of Integer;
      Function MakeCursor(Role,Frame:Integer): TMemoryStream;
      Procedure WriteANI(Const Path:String; Role:Integer);
      Procedure MarkDirty(Value:Boolean);
    Public
      constructor Create(AllowSystemCursorChanges:Boolean=True);
      destructor Destroy;
      override;
      Function Count: Integer;
      Function Theme(Index:Integer): TCursorTheme;
      Function ImagePath(Index,Role:Integer): string;
      Procedure SelectTheme(Index:Integer);
      Procedure Apply;
      Procedure Restore(Disable:Boolean=True);
      Procedure Save;
      Procedure SetHotspot(Role,X,Y:Integer);
      Procedure GetHotspot(Role:Integer;out X,Y:Integer);
      Function PreviewCursor(Role:Integer): HCURSOR;
      property Selected: Integer read FSelected;
      property Scale: Integer read FScale write FScale;
      property Animated: Boolean read FAnimated write FAnimated;
      property Enabled: Boolean read FEnabled;
      property SystemCursorChangesAllowed:Boolean read FSystemCursorChangesAllowed;
  End;

Implementation
Function LoadCursorFile(Name:PWideChar): HCURSOR;
stdcall;
external 'user32.dll' name 'LoadCursorFromFileW';
Function ReplaceCursor(C:HCURSOR;ID:DWORD): BOOL;
stdcall;
external 'user32.dll' name 'SetSystemCursor';
Procedure U16(S:TStream;N:Word);
Begin
  S.WriteBuffer(N,2);
End;
Procedure U32(S:TStream;N:DWORD);
Begin
  S.WriteBuffer(N,4);
End;
Procedure Four(S:TStream;Const C:AnsiString);
Begin
  S.WriteBuffer(C[1],4);
End;
constructor TCursorManager.Create(AllowSystemCursorChanges:Boolean);

Const DraftHotspots:array[0..16]of Integer=(2,2,20,20,20,20,2,20,20,20,20,20,20,2,2,2,2);
Var S: TStringList;
  A: TJSONArray;
  O,Q: TJSONObject;
  I,J,X,Y: Integer;
Begin
  inherited Create;FSystemCursorChangesAllowed:=AllowSystemCursorChanges;
  FScale := 100;
  FAnimated := True;
  O := LoadState('cursor');
  Try
    If O.Get('dirty',False)and FSystemCursorChangesAllowed Then begin
      if not SystemParametersInfoW($57,0,Nil,0)then RaiseLastOSError;
      MarkDirty(False);
    end;
    FSelected := O.Get('selected',0);
    FScale := EnsureRange(O.Get('scale',100),75,150);
    FAnimated := O.Get('animated',True);
    FEnabled := O.Get('enabled',False);
    S := TStringList.Create;
    Try
      S.LoadFromFile(ToolsRoot+'\assets\cursors\manifest.json');
      A := TJSONArray(GetJSON(S.Text));
    Finally
      S.Free;
End;
Try
  SetLength(FThemes,A.Count);
  For I:=0 To A.Count-1 Do
    Begin
      Q := A.Objects[I];
      FThemes[I].ID := Q.Get('id',I);
      FThemes[I].Name := Q.Get('name','');
      For J:=0 To 16 Do
        Begin
          FThemes[I].HotX[J] := Q.Arrays['roles'].Objects[J].Arrays['hotspot'].Integers[0];
          FThemes[I].HotY[J] := Q.Arrays['roles'].Objects[J].Arrays['hotspot'].Integers[1];
        End;
    End;
Finally
  A.Free;
End;
FSelected := EnsureRange(FSelected,0,High(FThemes));
For J:=0 To 16 Do
  Begin
    FX[J] := EnsureRange(O.Get('hotx'+IntToStr(J),FThemes[FSelected].HotX[J]),0,39);
    FY[J] := EnsureRange(O.Get('hoty'+IntToStr(J),FThemes[FSelected].HotY[J]),0,39);
    if(O.Get('assetVersion',0)<2)and(FX[J]=DraftHotspots[J])and(FY[J]=DraftHotspots[J])then begin
      FX[J]:=FThemes[FSelected].HotX[J];FY[J]:=FThemes[FSelected].HotY[J];
    end;
    FBackup[J] := HCURSOR(CopyImage(LoadCursorW(0,MAKEINTRESOURCEW(SystemCursorIDs[J])),IMAGE_CURSOR,0,0,0));
  End;
Finally
  O.Free;
End;
If FEnabled Then Apply;
End;
destructor TCursorManager.Destroy;

Var I: Integer;
Begin
  // A preview-only manager must not overwrite another running instance's
  // scheme when it closes. Only restore cursors this instance actually set.
  If FOwnsSystem Then Restore(False);
  For I:=0 To 16 Do
    If FBackup[I]<>0 Then DestroyCursor(FBackup[I]);
  inherited;
End;
Function TCursorManager.Count: Integer;
Begin
  Result := Length(FThemes);
End;
Function TCursorManager.Theme(Index:Integer): TCursorTheme;
Begin
  Result := FThemes[Index];
End;
Function TCursorManager.ImagePath(Index,Role:Integer): string;
Begin
  Result := Format('%s\assets\cursors\%d\%.2d.png',[ToolsRoot,FThemes[Index].ID,Role]);
End;
Procedure TCursorManager.SelectTheme(Index:Integer);

Var I: Integer;
Begin
  FSelected := EnsureRange(Index,0,High(FThemes));
  For I:=0 To 16 Do
    Begin
      FX[I] := FThemes[FSelected].HotX[I];
      FY[I] := FThemes[FSelected].HotY[I];
    End;
End;
Procedure TCursorManager.GetHotspot(Role:Integer;out X,Y:Integer);
Begin
  X := FX[Role];
  Y := FY[Role];
End;
Function TCursorManager.PreviewCursor(Role:Integer): HCURSOR;

Var Path: string;
  S: TMemoryStream;
Begin
  Path := ExtractFilePath(StatePath('cursor'))+'cursor-preview';
  ForceDirectories(ExtractFileDir(Path));
  If FAnimated And(Role In[2,3])Then
    Begin
      Path := Path+'.ani';
      WriteANI(Path,Role);
    End
  Else
    Begin
      Path := Path+'.cur';
      S := MakeCursor(Role,-1);
      Try
        S.SaveToFile(Path);
      Finally
        S.Free;
    End;
End;
Result := HCURSOR(LoadImageW(0,PWideChar(UTF8Decode(Path)),IMAGE_CURSOR,Round(40*FScale/100),Round(40*FScale/
          100),LR_LOADFROMFILE));
End;
Procedure TCursorManager.SetHotspot(Role,X,Y:Integer);
Begin
  FX[Role] := EnsureRange(X,0,39);
  FY[Role] := EnsureRange(Y,0,39);
End;
Function TCursorManager.MakeCursor(Role,Frame:Integer): TMemoryStream;

Var Src,Dst,Symbol,Base: TFPMemoryImage;
  PNG: TMemoryStream;
  Writer: TFPWriterPNG;
  W,I,J: Integer;
  C: TFPColor;
  Angle,DX,DY,X,Y: Double;
  LayerPath: string;
  B: Byte;
  function Sample(Img:TFPMemoryImage;PX,PY:Double):TFPColor;
  var IX,IY,KX,KY:Integer;WX,WY,Weight,A,Red,Green,Blue:Double;P:TFPColor;
  begin
    IX:=Floor(PX);IY:=Floor(PY);WX:=PX-IX;WY:=PY-IY;
    A:=0;Red:=0;Green:=0;Blue:=0;
    for KY:=0 to 1 do for KX:=0 to 1 do begin
      if(IX+KX<0)or(IY+KY<0)or(IX+KX>=Img.Width)or(IY+KY>=Img.Height)then Continue;
      if KX=0 then Weight:=1-WX else Weight:=WX;
      if KY=0 then Weight:=Weight*(1-WY)else Weight:=Weight*WY;
      P:=Img.Colors[IX+KX,IY+KY];Weight:=Weight*P.Alpha/65535;
      A:=A+Weight;Red:=Red+Weight*P.Red;Green:=Green+Weight*P.Green;Blue:=Blue+Weight*P.Blue;
    end;
    FillChar(Result,SizeOf(Result),0);
    if A>0 then begin Result.Alpha:=EnsureRange(Round(A*65535),0,65535);
      Result.Red:=EnsureRange(Round(Red/A),0,65535);Result.Green:=EnsureRange(Round(Green/A),0,65535);Result.Blue:=EnsureRange(Round(Blue/A),0,65535);end;
  end;
  function Over(const Top,Bottom:TFPColor):TFPColor;
  var A,Remain:Double;
  begin
    Remain:=Bottom.Alpha*(1-Top.Alpha/65535);A:=Top.Alpha+Remain;
    FillChar(Result,SizeOf(Result),0);if A<=0 then Exit;
    Result.Alpha:=EnsureRange(Round(A),0,65535);
    Result.Red:=EnsureRange(Round((Top.Red*Double(Top.Alpha)+Bottom.Red*Remain)/A),0,65535);
    Result.Green:=EnsureRange(Round((Top.Green*Double(Top.Alpha)+Bottom.Green*Remain)/A),0,65535);
    Result.Blue:=EnsureRange(Round((Top.Blue*Double(Top.Alpha)+Bottom.Blue*Remain)/A),0,65535);
  end;
Begin
  W := Round(40*FScale/100);
  Src := TFPMemoryImage.Create(0,0);
  Dst := TFPMemoryImage.Create(W,W);
  PNG := TMemoryStream.Create;
  Symbol:=nil;Base:=nil;
  Try
    Src.LoadFromFile(ImagePath(FSelected,Role));
    // The V16 roleSVG consists of the theme image at (28,28), size 34,
    // and a 34px role symbol anchored at (22,34). Animate that symbol,
    // retaining the original theme image instead of adding an unrelated ring.
    if Frame>=0 then begin
      LayerPath:=ChangeFileExt(ImagePath(FSelected,Role),'-symbol.png');
      if FileExists(LayerPath)then begin
        Symbol:=TFPMemoryImage.Create(0,0);Symbol.LoadFromFile(LayerPath);
        Base:=TFPMemoryImage.Create(0,0);Base.LoadFromFile(ExtractFilePath(LayerPath)+'role-base.png');
      end;
    end;
    Angle:=Frame*2*Pi/CursorAnimationFrames;
    For J:=0 To W-1 Do
      For I:=0 To W-1 Do
        Begin
          X:=(I+0.5)*Src.Width/W;Y:=(J+0.5)*Src.Height/W;
          if Symbol<>nil then begin
            DX:=X-22;DY:=Y-22;
            C:=Over(Sample(Symbol,22+DX*Cos(Angle)+DY*Sin(Angle)-0.5,
              22-DX*Sin(Angle)+DY*Cos(Angle)-0.5),Sample(Base,X-0.5,Y-0.5));
          end else C:=Sample(Src,X-0.5,Y-0.5);
          Dst.Colors[I,J] := C;
        End;
    Writer := TFPWriterPNG.Create;
    Try
      Writer.UseAlpha := True;
      Dst.SaveToStream(PNG,Writer);
    Finally
      Writer.Free;
End;
Result := TMemoryStream.Create;
U16(Result,0);
U16(Result,2);
U16(Result,1);
B := W;
Result.WriteBuffer(B,1);
Result.WriteBuffer(B,1);
U16(Result,0);
U16(Result,Min(W-1,Round(FX[Role]*W/40)));
U16(Result,Min(W-1,Round(FY[Role]*W/40)));
U32(Result,PNG.Size);
U32(Result,22);
PNG.Position := 0;
Result.CopyFrom(PNG,PNG.Size);
Result.Position := 0;
Finally
  Src.Free;
  Dst.Free;
  PNG.Free;
  Symbol.Free;
  Base.Free;
End;
End;
Procedure TCursorManager.WriteANI(Const Path:String;Role:Integer);

Var S,F: TMemoryStream;
  I: Integer;
Begin
  S := TMemoryStream.Create;
  Try
    Four(S,'RIFF');
    U32(S,0);
    Four(S,'ACON');
    Four(S,'anih');
    U32(S,36);
    U32(S,36);
    U32(S,CursorAnimationFrames);
    U32(S,CursorAnimationFrames);
    U32(S,0);
    U32(S,0);
    U32(S,0);
    U32(S,0);
    U32(S,5);
    U32(S,1);
    Four(S,'LIST');
    U32(S,0);
    Four(S,'fram');
    For I:=0 To CursorAnimationFrames-1 Do
      Begin
        F := MakeCursor(Role,I);
        Try
          Four(S,'icon');
          U32(S,F.Size);
          S.CopyFrom(F,F.Size);
          If Odd(F.Size)Then S.WriteByte(0);
        Finally
          F.Free;
      End;
End;
S.Position := 4;
U32(S,S.Size-8);
S.Position := 60;
U32(S,S.Size-64);
S.SaveToFile(Path);
Finally
  S.Free;
End;
End;
Procedure TCursorManager.MarkDirty(Value:Boolean);

Var O: TJSONObject;
Begin
  O := LoadState('cursor');
  Try
    O.Booleans['dirty'] := Value;
    SaveState('cursor',O);
  Finally
    O.Free;
End;
End;
Procedure TCursorManager.Apply;

Var I: Integer;
  Path: string;
  S: TMemoryStream;
  C: array[0..16] Of HCURSOR;
Begin
  if not FSystemCursorChangesAllowed then begin FEnabled:=True;Save;Exit;end;
  FillChar(C,SizeOf(C),0);
  ForceDirectories(ExtractFilePath(StatePath('cursor'))+'cursors');
  Try
    For I:=0 To 16 Do
      Begin
        Path := ExtractFilePath(StatePath('cursor'))+'cursors\'+IntToStr(I);
        If FAnimated And(I In[2,3])Then
          Begin
            Path := Path+'.ani';
            WriteANI(Path,I);
          End
        Else
          Begin
            Path := Path+'.cur';
            S := MakeCursor(I,-1);
            Try
              S.SaveToFile(Path);
            Finally
              S.Free;
          End;
      End;
    C[I] := HCURSOR(LoadImageW(0,PWideChar(UTF8Decode(Path)),IMAGE_CURSOR,Round(40*FScale/100),Round(40*FScale
            /100),LR_LOADFROMFILE));
    If C[I]=0 Then raise Exception.CreateFmt(Tr('无法加载光标状态 %d'),[I]);
End;
MarkDirty(True);
  // Set this before replacement begins: a partial failure must also restore
  // every system role that may already have been replaced in this attempt.
  FOwnsSystem := True;
For I:=0 To 16 Do
  Begin
    If Not ReplaceCursor(C[I],SystemCursorIDs[I])Then
      Begin
        Restore(False);
        raise Exception.CreateFmt(Tr('系统不支持替换光标状态 %d'),[I]);
      End;
    C[I] := 0;
  End;
FEnabled := True;
Save;
MarkDirty(True);
Finally
  For I:=0 To 16 Do
    If C[I]<>0 Then DestroyCursor(C[I]);
End;
End;
Procedure TCursorManager.Restore(Disable:Boolean);

Var I: Integer;
  C: HCURSOR;
Begin
  if not FSystemCursorChangesAllowed then begin
    if Disable then begin FEnabled:=False;Save;end;
    Exit;
  end;
  If FOwnsSystem Then
    For I:=0 To 16 Do
      If FBackup[I]<>0 Then
        Begin
          C := HCURSOR(CopyImage(FBackup[I],IMAGE_CURSOR,0,0,0));
          If C<>0 Then ReplaceCursor(C,SystemCursorIDs[I]);
        End;
  FOwnsSystem := False;
  If Disable Then
    Begin
      FEnabled := False;
      Save;
    End;
  MarkDirty(False);
End;
Procedure TCursorManager.Save;

Var O,Previous: TJSONObject;
  I: Integer;
Begin
  O := TJSONObject.Create;
  Try
    O.Add('selected',FSelected);
    O.Add('assetVersion',2);
    O.Add('scale',FScale);
    O.Add('animated',FAnimated);
    O.Add('enabled',FEnabled);
    if FSystemCursorChangesAllowed then O.Add('dirty',FEnabled)
    else begin
      // A non-mutating manager can persist the requested enabled preference,
      // but must not claim that it changed or restored the system scheme.
      Previous:=LoadState('cursor');try O.Add('dirty',Previous.Get('dirty',False));finally Previous.Free;end;
    end;
    For I:=0 To 16 Do
      Begin
        O.Add('hotx'+IntToStr(I),FX[I]);
        O.Add('hoty'+IntToStr(I),FY[I]);
      End;
    SaveState('cursor',O);
  Finally
    O.Free;
End;
End;
End.
