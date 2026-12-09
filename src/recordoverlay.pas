Unit RecordOverlay;
{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Math,Types,Windows,Forms,Controls,Graphics,Buttons,StdCtrls,ComCtrls,Contnrs,Dialogs,CaptureIcons;

Type
  TRecordDrawingWindow=class(TForm)
  protected procedure DoSendShowHideToInterface;override;
  end;
  TV5Range=class(TCustomControl)
  private FPosition:Integer;FOnChange:TNotifyEvent;procedure SetPosition(V:Integer);procedure UpdateAt(X:Integer);
  protected procedure Paint;override;procedure MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;procedure MouseMove(Shift:TShiftState;X,Y:Integer);override;procedure MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);override;procedure KeyDown(var Key:Word;Shift:TShiftState);override;
  public property Position:Integer read FPosition write SetPosition;property OnChange:TNotifyEvent read FOnChange write FOnChange;
  end;
  TDrawCommand = Class
    Mode,Width: Integer;
    Color: TColor;
    Text: string;
    Points: array Of TPoint;
  End;
  TRecordOverlay = Class(TRecordDrawingWindow)
    Private
      FCommands: TObjectList;
      FRedo:TObjectList;
      FCurrent: TDrawCommand;
      FMode,FWidth,FNumber: Integer;
      FColor: TColor;
      FTools: TForm;
      FRange: TV5Range;
      FToolDPI: Integer;
      FInputSuspended,FSuspendedToolsVisible,FSuspendedTransparent:Boolean;
      FLastPixels: array Of DWORD;
      FFrozen:TBitmap;
      FOnExitDrawing:TNotifyEvent;
      Procedure Command(Sender:TObject);
      Procedure WidthChanged(Sender:TObject);
      Procedure DownAt(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
      Procedure MoveAt(Sender:TObject;Shift:TShiftState;X,Y:Integer);
      Procedure UpAt(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
      Procedure Render;
      procedure DragTools(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
      procedure KeyPressed(Sender:TObject;var Key:Word;Shift:TShiftState);
    Public
      constructor CreateOverlay;
      destructor Destroy;
      override;
      Procedure Place(Const Region:TRect;BarY:Integer);
      Procedure Toggle;
      Procedure HideTools;
      procedure BeginFrozenDrawing(Image:TBitmap);
      procedure EndFrozenDrawing;
      procedure TogglePalette;
      procedure ExitDrawing;
      function Snapshot:TBitmap;
      function FrozenActive:Boolean;
      procedure RestoreWindowOrder(AboveWindow:HWND=0);
      procedure SetInputSuspended(Value:Boolean);
      Function PixelAt(X,Y:Integer): DWORD;
      property Tools: TForm read FTools;
      property OnExitDrawing:TNotifyEvent read FOnExitDrawing write FOnExitDrawing;
    protected
      procedure CapturePointer(Value:Boolean);virtual;
  End;

Implementation

Uses V16Storage,fpjson,MultiMon,ActionShortcuts,GraphType;
procedure TRecordDrawingWindow.DoSendShowHideToInterface;
var NewVisible:Boolean;
begin
  // Keep the same visibility cache as TWinControl, while replacing the Win32
  // TForm widgetset's activating SW_SHOWNORMAL with a nonactivating show.
  NewVisible:=HandleObjectShouldBeVisible;
  if NewVisible=(wcfHandleVisible in FWinControlFlags)then Exit;
  if NewVisible then begin Include(FWinControlFlags,wcfHandleVisible);ShowWindow(Handle,SW_SHOWNOACTIVATE);end
  else begin Exclude(FWinControlFlags,wcfHandleVisible);ShowWindow(Handle,SW_HIDE);end;
end;
procedure TV5Range.SetPosition(V:Integer);begin V:=EnsureRange(V,1,15);if FPosition=V then Exit;FPosition:=V;Invalidate;if Assigned(FOnChange)then FOnChange(Self);end;
procedure TV5Range.UpdateAt(X:Integer);begin Position:=Round(1+EnsureRange((X-Width*7/58)/(Width*44/58),0.0,1.0)*14);end;
procedure TV5Range.Paint;
var S,Thumb,X,Y:Integer;
begin Canvas.Brush.Color:=$362c23;Canvas.FillRect(ClientRect);S:=Max(1,Round(Width/58));Thumb:=14*S;X:=Round(7*S+(Width-14*S)*(FPosition-1)/14);Y:=Height div 2;Canvas.Pen.Color:=$bdbdbd;Canvas.Brush.Color:=$efefef;Canvas.RoundRect(2*S,Y-4*S,Width-2*S,Y+4*S,8*S,8*S);Canvas.Pen.Style:=psClear;Canvas.Brush.Color:=$ff7500;Canvas.RoundRect(2*S,Y-4*S,X,Y+4*S,8*S,8*S);FillRecordingCircle(Canvas,Types.Rect(X-Thumb div 2,Y-Thumb div 2,X+Thumb div 2,Y+Thumb div 2),$ff7500);Canvas.Pen.Style:=psSolid;end;
procedure TV5Range.MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);begin inherited;if Button=mbLeft then begin MouseCapture:=True;UpdateAt(X);end;end;
procedure TV5Range.MouseMove(Shift:TShiftState;X,Y:Integer);begin inherited;if MouseCapture then UpdateAt(X);end;
procedure TV5Range.MouseUp(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);begin inherited;if Button=mbLeft then MouseCapture:=False;end;
procedure TV5Range.KeyDown(var Key:Word;Shift:TShiftState);begin if Key=VK_LEFT then begin Position:=FPosition-1;Key:=0;end else if Key=VK_RIGHT then begin Position:=FPosition+1;Key:=0;end;inherited;end;

Type TPixel = packed Record
  B,G,R,A: Byte;
End;
PPixels = ^TPixels;
TPixels = array[0..$7FFFFFF] Of TPixel;
Function UpdateLayer(W:HWND;Dst:HDC;P:PPoint;Size:PSize;Src:HDC;SP:PPoint;Key:COLORREF;Blend:PBlendFunction;Flags:DWORD)
: BOOL;
stdcall;
external 'user32.dll' name 'UpdateLayeredWindow';
Function GetMonitorDPI(M:HMONITOR;Kind:Integer;out X,Y:UINT): HRESULT;
stdcall;
external 'shcore.dll' name 'GetDpiForMonitor';
procedure TRecordOverlay.DragTools(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
begin if Button=mbLeft then begin Windows.ReleaseCapture;SendMessage(FTools.Handle,WM_NCLBUTTONDOWN,HTCAPTION,0);end;end;
constructor TRecordOverlay.CreateOverlay;

Const Icons: array[0..12] Of Integer = (29,4,5,26,3,1,2,27,7,8,28,9,24);
  Hints: array[0..12] Of string = ('选择 / 操作桌面','画笔','荧光笔','直线','箭头','矩形','椭圆',
                                   '编号','文字','橡皮','清空','撤销','关闭绘图');
  Colors: array[0..8] Of TColor = ($4444ef,$0b9ef5,$15ccfa,$5ec522,$eed322,$f6823b,$d84e1d,$ea3393,$f979e8);

Var I: Integer;
  B: TCaptureIconButton;
  O: TJSONObject;
Begin
  inherited CreateNew(Nil);
  BorderStyle := bsNone;
  ShowInTaskbar := stNever;
  Position := poDesigned;
  Scaled := False;
  FormStyle := fsSystemStayOnTop;
  Name:='RecordDrawingOverlay';
  Caption:='';
  FCommands := TObjectList.Create(True);
  FRedo:=TObjectList.Create(True);KeyPreview:=True;OnKeyDown:=@KeyPressed;
  FWidth := 3;
  FMode := 1;
  FNumber := 1;
  FColor := Colors[0];
  FToolDPI := 96;
  O := LoadState('draw-tools');
  Try
    FWidth := EnsureRange(O.Get('width',3),1,15);
    FColor := O.Get('color',Colors[0]);
    FMode := EnsureRange(O.Get('mode',1),0,9);
  Finally
    O.Free;
End;
SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE)or WS_EX_LAYERED or WS_EX_TOOLWINDOW);
OnMouseDown := @DownAt;
OnMouseMove := @MoveAt;
OnMouseUp := @UpAt;
FTools := TRecordDrawingWindow.CreateNew(Nil);
FTools.Name:='RecordDrawingTools';
FTools.Caption:='';
FTools.PopupMode:=pmExplicit;FTools.PopupParent:=Self;
FTools.KeyPreview:=True;FTools.OnKeyDown:=@KeyPressed;
FTools.BorderStyle := bsNone;
FTools.ShowInTaskbar := stNever;
FTools.Position := poDesigned;
FTools.Scaled := False;
FTools.FormStyle := fsSystemStayOnTop;
FTools.Color := $362c23;
FTools.ClientWidth := 66;
FTools.ClientHeight := 319;
B:=TCaptureIconButton.Create(FTools);B.Parent:=FTools;B.RecordingStyle:=True;B.SetBounds(4,4,26,26);B.Kind:=25;B.Tag:=-1;B.Hint:=Tr('绘图工具栏');B.ShowHint:=True;B.OnMouseDown:=@DragTools;
B:=TCaptureIconButton.Create(FTools);B.Parent:=FTools;B.RecordingStyle:=True;B.SetBounds(35,4,26,26);B.Kind:=24;B.Tag:=12;B.Hint:=Tr('退出绘制（Esc）');B.ShowHint:=True;B.OnClick:=@Command;
for I:=0 to 10 do begin B:=TCaptureIconButton.Create(FTools);B.Parent:=FTools;B.RecordingStyle:=True;B.SetBounds(4+Round((I mod 2)*30.5),33+(I div 2)*29,26,26);B.Kind:=Icons[I];B.Tag:=I;B.Hint:=Hints[I];B.ShowHint:=True;B.OnClick:=@Command;if I<=9 then B.GroupIndex:=1;end;
for I:=0 to 8 do begin B:=TCaptureIconButton.Create(FTools);B.Parent:=FTools;B.RecordingStyle:=True;B.SetBounds(4+Round((I mod 3)*20.667),207+(I div 3)*20,16,16);B.Kind:=11;B.Font.Color:=Colors[I];B.Tag:=100+I;B.Hint:=IntToHex(Colors[I],6);B.ShowHint:=True;B.OnClick:=@Command;end;
FRange:=TV5Range.Create(FTools);FRange.Parent:=FTools;FRange.SetBounds(4,266,58,20);FRange.Position:=FWidth;FRange.TabStop:=True;FRange.Hint:=Tr('线宽');FRange.ShowHint:=True;FRange.OnChange:=@WidthChanged;
for I:=0 to 1 do begin B:=TCaptureIconButton.Create(FTools);B.Parent:=FTools;B.RecordingStyle:=True;B.SetBounds(4+Round(I*30.5),289,26,26);if I=0 then begin B.Kind:=9;B.Tag:=11;B.Hint:=Tr('撤销');end else begin B.Kind:=24;B.Tag:=12;B.Hint:=Tr('退出绘制（Esc）');end;B.ShowHint:=True;B.OnClick:=@Command;end;End;
destructor TRecordOverlay.Destroy;

Var O: TJSONObject;
Begin
  O := TJSONObject.Create;
  Try
    O.Add('width',FWidth);
    O.Add('color',FColor);
    O.Add('mode',FMode);
    try SaveState('draw-tools',O);except on Exception do ;end;
  Finally
    O.Free;
End;
FFrozen.Free;FTools.Free;FRedo.Free;
FCommands.Free;
inherited;
End;
Procedure TRecordOverlay.Place(Const Region:TRect;BarY:Integer);

  Var R: TRect;
  X,ToolW,ToolH: Integer;
  DX,DY: UINT;
  M: HMONITOR;
Begin
  If (Width<>Region.Right-Region.Left)Or(Height<>Region.Bottom-Region.Top)Then begin FCommands.Clear;FRedo.Clear;end;
  SetBounds(Region.Left,Region.Top,Region.Right-Region.Left,Region.Bottom-Region.Top);
  R := Screen.MonitorFromRect(Region).WorkareaRect;
  M := MonitorFromRect(@Region,MONITOR_DEFAULTTONEAREST);
  DX := 96;
  DY := 96;
  GetMonitorDPI(M,0,DX,DY);
  If FToolDPI<>Integer(DX)Then
    Begin
      FTools.AutoAdjustLayout(lapAutoAdjustForDPI,FToolDPI,DX,1,1);
      FToolDPI := DX;
    End;
  ToolW := MulDiv(66,FToolDPI,96);
  ToolH := MulDiv(319,FToolDPI,96);
  X := Region.Right+MulDiv(5,FToolDPI,96);
  If X+ToolW>R.Right Then X := Max(R.Left,Region.Left-ToolW-MulDiv(5,FToolDPI,96));
  FTools.SetBounds(X,EnsureRange(BarY,R.Top,Max(R.Top,R.Bottom-ToolH)),ToolW,ToolH);
  SetWindowRgn(FTools.Handle,CreateRoundRectRgn(0,0,FTools.Width+1,FTools.Height+1,MulDiv(8,FToolDPI,96),MulDiv(8,FToolDPI,96)),True);
  Render;
End;
procedure TRecordOverlay.RestoreWindowOrder(AboveWindow:HWND);
const Flags=SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER;
var After:HWND;Style:PtrInt;
begin
  // fsStayOnTop is deliberately demoted by the Win32 LCL when the application
  // deactivates. Drawing must remain usable over another active application.
  FormStyle:=fsSystemStayOnTop;FTools.FormStyle:=fsSystemStayOnTop;
  if HandleAllocated then begin
    Style:=GetWindowLongPtrW(Handle,GWL_EXSTYLE);
    SetWindowLongPtrW(Handle,GWL_EXSTYLE,(Style or WS_EX_TOOLWINDOW)and not WS_EX_APPWINDOW);
    if(GetWindowLongPtrW(Handle,GWL_STYLE)and WS_CHILD)=0 then
      SetWindowLongPtrW(Handle,GWLP_HWNDPARENT,0);
    if IsWindowVisible(Handle)then begin
      After:=HWND_TOPMOST;
      if(AboveWindow<>0)and(AboveWindow<>Handle)and IsWindow(AboveWindow)and
        ((GetWindowLongPtrW(AboveWindow,GWL_EXSTYLE)and WS_EX_TOPMOST)<>0)then After:=AboveWindow;
      SetWindowPos(Handle,After,0,0,0,0,Flags);
    end;
  end;
  if FTools.HandleAllocated then begin
    Style:=GetWindowLongPtrW(FTools.Handle,GWL_EXSTYLE);
    SetWindowLongPtrW(FTools.Handle,GWL_EXSTYLE,(Style or WS_EX_TOOLWINDOW)and not WS_EX_APPWINDOW);
    if(GetWindowLongPtrW(FTools.Handle,GWL_STYLE)and WS_CHILD)=0 then
      SetWindowLongPtrW(FTools.Handle,GWLP_HWNDPARENT,Handle);
    // No SWP_SHOWWINDOW: ordering an active session must not reveal a palette
    // that was explicitly closed or suspended for a screenshot.
    if IsWindowVisible(FTools.Handle)then SetWindowPos(FTools.Handle,HWND_TOPMOST,0,0,0,0,Flags);
  end;
end;
procedure ShowDrawingWindow(Form:TForm);
var Previous:PtrInt;WasEnabled:Boolean;
begin
  // Keep LCL Visible in sync, while avoiding activation of the hidden main
  // application. A later deliberate click may still focus a drawing control.
  Previous:=GetWindowLongPtrW(Form.Handle,GWL_EXSTYLE);
  WasEnabled:=Form.Enabled;Form.Enabled:=False;
  SetWindowLongPtrW(Form.Handle,GWL_EXSTYLE,Previous or WS_EX_NOACTIVATE);
  try Form.Visible:=True;ShowWindow(Form.Handle,SW_SHOWNOACTIVATE);
  finally SetWindowLongPtrW(Form.Handle,GWL_EXSTYLE,Previous);Form.Enabled:=WasEnabled;end;
end;
procedure TRecordOverlay.SetInputSuspended(Value:Boolean);
begin
  if FInputSuspended=Value then Exit;
  FInputSuspended:=Value;
  if Value then begin
    FSuspendedToolsVisible:=FTools.Visible;
    FSuspendedTransparent:=(GetWindowLongPtrW(Handle,GWL_EXSTYLE)and WS_EX_TRANSPARENT)<>0;
    FCurrent:=nil;CapturePointer(False);
    FTools.Hide;
    SetWindowLongPtrW(Handle,GWL_EXSTYLE,GetWindowLongPtrW(Handle,GWL_EXSTYLE)or WS_EX_TRANSPARENT);
  end else begin
    if FSuspendedTransparent then SetWindowLongPtrW(Handle,GWL_EXSTYLE,GetWindowLongPtrW(Handle,GWL_EXSTYLE)or WS_EX_TRANSPARENT)
    else SetWindowLongPtrW(Handle,GWL_EXSTYLE,GetWindowLongPtrW(Handle,GWL_EXSTYLE)and not WS_EX_TRANSPARENT);
    if FSuspendedToolsVisible and Visible and IsWindowVisible(Handle)then ShowDrawingWindow(FTools);
    FSuspendedToolsVisible:=False;
  end;
  Render;
  RestoreWindowOrder;
end;
Procedure TRecordOverlay.Toggle;
Begin
  if FInputSuspended then Exit;
  If FTools.Visible Then HideTools
  Else
    Begin
      RestoreWindowOrder;
      If FMode>0 Then SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE)and not WS_EX_TRANSPARENT)
      else SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE)or WS_EX_TRANSPARENT);
      ShowDrawingWindow(Self);
      ShowDrawingWindow(FTools);
      Render;
      RestoreWindowOrder;
    End;
End;
Procedure TRecordOverlay.HideTools;
Begin
  FCurrent:=nil;CapturePointer(False);
  if FInputSuspended then begin FSuspendedToolsVisible:=False;FSuspendedTransparent:=True;end;
  FTools.Hide;
  SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE)or WS_EX_TRANSPARENT);
  Render;
End;
function TRecordOverlay.FrozenActive:Boolean;
begin Result:=FFrozen<>nil;end;
procedure TRecordOverlay.BeginFrozenDrawing(Image:TBitmap);
begin
 if(Image=nil)or(Image.Width<>Width)or(Image.Height<>Height)then raise Exception.Create(Tr('绘制画面尺寸无效。'));
 FreeAndNil(FFrozen);FFrozen:=TBitmap.Create;FFrozen.Assign(Image);
 FCommands.Clear;FRedo.Clear;FCurrent:=nil;FNumber:=1;FTools.Hide;
 SetWindowLongPtrW(Handle,GWL_EXSTYLE,GetWindowLongPtrW(Handle,GWL_EXSTYLE)and not WS_EX_TRANSPARENT);
 Render;ShowDrawingWindow(Self);RestoreWindowOrder;
end;
procedure TRecordOverlay.EndFrozenDrawing;
begin
 FCurrent:=nil;CapturePointer(False);FTools.Hide;Hide;FreeAndNil(FFrozen);
end;
procedure TRecordOverlay.TogglePalette;
begin
 if FInputSuspended then Exit;
 if not FrozenActive then begin Toggle;Exit;end;
 if FTools.Visible then FTools.Hide else ShowDrawingWindow(FTools);
 Render;RestoreWindowOrder;
end;
procedure TRecordOverlay.ExitDrawing;
begin
 if Assigned(FOnExitDrawing)and FrozenActive then FOnExitDrawing(Self)else HideTools;
end;
function TRecordOverlay.Snapshot:TBitmap;
var Raw:TRawImage;
begin
 Render;Result:=TBitmap.Create;
 try
  Raw.Init;Raw.Description.Init_BPP32_B8G8R8A8_BIO_TTB(Width,Height);Raw.CreateData(False);
  try Move(FLastPixels[0],Raw.Data^,Width*Height*4);Result.LoadFromRawImage(Raw,False);finally Raw.FreeData;end;
 except Result.Free;raise;end;
end;
procedure TRecordOverlay.KeyPressed(Sender:TObject;var Key:Word;Shift:TShiftState);
begin
 if FInputSuspended then Exit;
 if EditorShortcutMatches(eaFrameDraw,Key,Shift)then begin TogglePalette;Key:=0;Exit;end;
 if(Key=VK_ESCAPE)or EditorShortcutMatches(eaCancel,Key,Shift)then begin ExitDrawing;Key:=0;Exit;end;
 if EditorShortcutMatches(eaUndo,Key,Shift)then begin
  if FCommands.Count>0 then FRedo.Add(FCommands.Extract(FCommands[FCommands.Count-1]));FCurrent:=nil;Render;Key:=0;Exit;
 end;
 if EditorShortcutMatches(eaRedo,Key,Shift)then begin
  if FRedo.Count>0 then FCommands.Add(FRedo.Extract(FRedo[FRedo.Count-1]));FCurrent:=nil;Render;Key:=0;
 end;
end;
Procedure TRecordOverlay.WidthChanged(Sender:TObject);
Begin
  FWidth := FRange.Position;
End;
Function TRecordOverlay.PixelAt(X,Y:Integer): DWORD;
Begin
  If (X<0)Or(Y<0)Or(X>=Width)Or(Y>=Height)Or(Length(FLastPixels)<>Width*Height)Then Exit(0);
  Result := FLastPixels[Y*Width+X];
End;
Procedure TRecordOverlay.Command(Sender:TObject);

Const Colors: array[0..8] Of TColor = ($4444ef,$0b9ef5,$15ccfa,$5ec522,$eed322,$f6823b,$d84e1d,$ea3393,$f979e8);

Var I: Integer;
  C: TDrawCommand;
Begin
  I := TComponent(Sender).Tag;
  if FInputSuspended then begin if I=12 then HideTools;Exit;end;
  If I>=100 Then
    Begin
      FColor := Colors[I-100];
      Exit;
    End;
  Case I Of
    0..9:
          Begin
            FMode := I;
            If(I=0)and not FrozenActive Then SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE)or WS_EX_TRANSPARENT)
            Else SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE)and not WS_EX_TRANSPARENT);
            Render;
          End;
    10:
        Begin
          FRedo.Clear;
          C := TDrawCommand.Create;
          C.Mode := 10;
          FCommands.Add(C);
          Render;
        End;
    11:
        Begin
          If FCommands.Count>0 Then FRedo.Add(FCommands.Extract(FCommands[FCommands.Count-1]));
          FCurrent := Nil;
          Render;
        End;
    12: ExitDrawing;
  End;
End;
Procedure TRecordOverlay.DownAt(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);

Var S: string;
Begin
  If FInputSuspended Or(Button<>mbLeft)Or(FMode=0)Then Exit;
  FRedo.Clear;
  S := '';
  If FMode=8 Then If Not InputQuery(Tr('文字标注'),Tr('文字'),S)Or(S='')Then Exit;
  FCurrent := TDrawCommand.Create;
  FCurrent.Mode := FMode;
  FCurrent.Width := FWidth;
  FCurrent.Color := FColor;
  SetLength(FCurrent.Points,2);
  FCurrent.Points[0] := Types.Point(X,Y);
  FCurrent.Points[1] := FCurrent.Points[0];
  FCurrent.Text := S;
  If FMode=7 Then
    Begin
      FCurrent.Text := IntToStr(FNumber);
      Inc(FNumber);
    End;
  If FCommands.Count>=200 Then FCommands.Delete(0);
  FCommands.Add(FCurrent);
  CapturePointer(True);
  Render;
End;
Procedure TRecordOverlay.MoveAt(Sender:TObject;Shift:TShiftState;X,Y:Integer);

Var N: Integer;
Begin
  if FInputSuspended then Exit;
  If FCurrent=Nil Then Exit;
  If FMode In[1,2,9]Then
    Begin
      N := Length(FCurrent.Points);
      If N>=20000 Then Exit;
      SetLength(FCurrent.Points,N+1);
      FCurrent.Points[N] := Types.Point(X,Y);
    End
  Else FCurrent.Points[1] := Types.Point(X,Y);
  Render;
End;
Procedure TRecordOverlay.UpAt(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
Begin
  if FInputSuspended then Exit;
  If FCurrent<>Nil Then MoveAt(Sender,Shift,X,Y);
  FCurrent := Nil;
  CapturePointer(False);
End;
procedure TRecordOverlay.CapturePointer(Value:Boolean);
begin MouseCapture:=Value;end;
Procedure TRecordOverlay.Render;

Var BI: TBitmapInfo;
  MaskDC,DestDC,ScreenDC: HDC;
  MaskBmp,DestBmp,OldMask,OldDest: HBITMAP;
  Mask,Dest: PPixels;
  I,J,K,Row,Column,Alpha,Inv,R,G,B,LineWidth,Margin: Integer;
  C: TDrawCommand;
  Pen,OldPen: HPEN;
  OldBrush: HBRUSH;
  A,Z,Pt: TPoint;
  Angle: Double;
  P: TPoint;
  Size: TSize;
  Blend: TBlendFunction;
  NativeFont,OldFont: HFONT;
  Bounds: TRect;
  TextSize: TSize;
Begin
  If (Width<1)Or(Height<1)Then Exit;
  FillChar(BI,SizeOf(BI),0);
  BI.bmiHeader.biSize := SizeOf(BI.bmiHeader);
  BI.bmiHeader.biWidth := Width;
  BI.bmiHeader.biHeight := -Height;
  BI.bmiHeader.biPlanes := 1;
  BI.bmiHeader.biBitCount := 32;
  BI.bmiHeader.biCompression := BI_RGB;
  ScreenDC := GetDC(0);
  MaskDC := CreateCompatibleDC(ScreenDC);
  DestDC := CreateCompatibleDC(ScreenDC);
  MaskBmp := CreateDIBSection(ScreenDC,BI,DIB_RGB_COLORS,Pointer(Mask),0,0);
  DestBmp := CreateDIBSection(ScreenDC,BI,DIB_RGB_COLORS,Pointer(Dest),0,0);
  OldMask := SelectObject(MaskDC,MaskBmp);
  OldDest := SelectObject(DestDC,DestBmp);
  Try
    If (Mask=Nil)Or(Dest=Nil)Then raise Exception.Create(Tr('无法分配绘图画布，请缩小录制区域'));
    FillChar(Dest^[0],Width*Height*4,0);
    If(FFrozen=nil)And FTools.Visible And(FMode>0)Then For J:=0 To Width*Height-1 Do
                                         Dest^[J].A := 1;
    SetBkMode(MaskDC,TRANSPARENT);
    SetTextColor(MaskDC,$FFFFFF);
    NativeFont := CreateFontW(-20,0,0,0,FW_NORMAL,0,0,0,DEFAULT_CHARSET,0,0,ANTIALIASED_QUALITY,0,'Arial');
    OldFont := SelectObject(MaskDC,NativeFont);
    OldBrush := SelectObject(MaskDC,GetStockObject(NULL_BRUSH));
    Try
      For I:=0 To FCommands.Count-1 Do
        Begin
          C := TDrawCommand(FCommands[I]);
          If C.Mode=10 Then
            Begin
              FillChar(Dest^[0],Width*Height*4,0);
              Continue;
            End;
          FillChar(Mask^[0],Width*Height*4,0);
          LineWidth := C.Width;


          Pen := CreatePen(PS_SOLID,LineWidth,$FFFFFF);
          OldPen := SelectObject(MaskDC,Pen);
          A := C.Points[0];
          Z := C.Points[High(C.Points)];
          MoveToEx(MaskDC,A.X,A.Y,Nil);
          Bounds := Types.Rect(A.X,A.Y,A.X,A.Y);
          For K:=0 To High(C.Points) Do
            Begin
              Bounds.Left := Min(Bounds.Left,C.Points[K].X);
              Bounds.Top := Min(Bounds.Top,C.Points[K].Y);
              Bounds.Right := Max(Bounds.Right,C.Points[K].X);
              Bounds.Bottom := Max(Bounds.Bottom,C.Points[K].Y);
            End;
          Margin := Max(LineWidth+3,18);
          InflateRect(Bounds,Margin,Margin);
          If C.Mode=8 Then
            Begin
              GetTextExtentPoint32W(MaskDC,PWideChar(UTF8Decode(C.Text)),Length(UTF8Decode(C.Text)),TextSize);
              Bounds.Right := Max(Bounds.Right,A.X+TextSize.cx+2);
              Bounds.Bottom := Max(Bounds.Bottom,A.Y+TextSize.cy+2);
            End;
          Bounds.Left := EnsureRange(Bounds.Left,0,Width);
          Bounds.Right := EnsureRange(Bounds.Right,0,Width);
          Bounds.Top := EnsureRange(Bounds.Top,0,Height);
          Bounds.Bottom := EnsureRange(Bounds.Bottom,0,Height);
          if C.Mode in[1..6,9]then DrawRecordingStroke(MaskDC,C.Mode,LineWidth,C.Points)
          else if C.Mode in[7,8]then TextOutW(MaskDC,A.X,A.Y-18,PWideChar(UTF8Decode(C.Text)),Length(UTF8Decode(C.Text)));
          GdiFlush;
          SelectObject(MaskDC,OldPen);
          DeleteObject(Pen);
          R := GetRValue(ColorToRGB(C.Color));
          G := GetGValue(ColorToRGB(C.Color));
          B := GetBValue(ColorToRGB(C.Color));
          For Row:=Bounds.Top To Bounds.Bottom-1 Do
            For Column:=Bounds.Left To Bounds.Right-1 Do
              Begin
                J := Row*Width+Column;
                If Mask^[J].B=0 Then Continue;
                If C.Mode=9 Then
                  Begin
                    FillChar(Dest^[J],4,0);
                    Continue;
                  End;
                Alpha := Mask^[J].B;
                If C.Mode=2 Then Alpha := Alpha*89 Div 255;
                Inv := 255-Alpha;
                Dest^[J].R := (R*Alpha+Dest^[J].R*Inv)Div 255;
                Dest^[J].G := (G*Alpha+Dest^[J].G*Inv)Div 255;
                Dest^[J].B := (B*Alpha+Dest^[J].B*Inv)Div 255;
                Dest^[J].A := Alpha+Dest^[J].A*Inv Div 255;
              End;
        End;
    Finally
      SelectObject(MaskDC,OldFont);
      DeleteObject(NativeFont);
      SelectObject(MaskDC,OldBrush);
End;
If(FFrozen=nil)And FTools.Visible And(FMode>0)Then For J:=0 To Width*Height-1 Do
                                     If Dest^[J].A=0 Then Dest^[J].A := 1;
// Composite the annotation layer over an immutable screenshot. Erasing and
// clearing affect annotations only; the frozen source is never modified.
if FFrozen<>nil then begin
 BitBlt(MaskDC,0,0,Width,Height,FFrozen.Canvas.Handle,0,0,SRCCOPY);GdiFlush;
 for J:=0 to Width*Height-1 do begin
  Inv:=255-Dest^[J].A;
  Dest^[J].R:=Dest^[J].R+Mask^[J].R*Inv div 255;
  Dest^[J].G:=Dest^[J].G+Mask^[J].G*Inv div 255;
  Dest^[J].B:=Dest^[J].B+Mask^[J].B*Inv div 255;
  Dest^[J].A:=255;
 end;
end;
SetLength(FLastPixels,Width*Height);
Move(Dest^[0],FLastPixels[0],Width*Height*4);
P := Types.Point(Left,Top);
Pt := Types.Point(0,0);
Size.cx := Width;
Size.cy := Height;
Blend.BlendOp := AC_SRC_OVER;
Blend.BlendFlags := 0;
Blend.SourceConstantAlpha := 255;
Blend.AlphaFormat := AC_SRC_ALPHA;
UpdateLayer(Handle,ScreenDC,@P,@Size,DestDC,@Pt,0,@Blend,2);
Finally
  SelectObject(MaskDC,OldMask);
  SelectObject(DestDC,OldDest);
  DeleteObject(MaskBmp);
  DeleteObject(DestBmp);
  DeleteDC(MaskDC);
  DeleteDC(DestDC);
  ReleaseDC(0,ScreenDC);
End;
End;
End.
