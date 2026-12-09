constructor TPinForm.CreatePin(Image:TBitmap;const Origin:TPoint;Handler:TScreenshotCommand;Editing,ShowNow:Boolean;DesktopSource:TBitmap;const DesktopArea:TRect;Completion:TScreenshotCompletion);
var I:Integer;B:TButton;S:TSpeedButton;C:TComboBox;LabelColor:TLabel;
const Names:array[0..5]of string=('收起工具栏','提取文本','二维码','保存','复制','关闭');
      Tags:array[0..5]of Integer=(4,2,9,1,0,3);
      Hints:array[0..11]of string=('移动图片','矩形','椭圆','箭头','画笔','荧光笔','马赛克','文字','橡皮擦（恢复原图）','撤销','重做','标注颜色');
      Colors:array[0..7]of TColor=($00284DFF,$0000BFFF,$004BD5F6,$0067B94C,$00EBA84C,$00CD6A9E,clWhite,clBlack);
      ColorNames:array[0..7]of string=('红色','橙色','黄色','绿色','蓝色','紫色','白色','黑色');
begin
  inherited CreateNew(nil); FEditor:=TImageEditor.Create(Image); FHandler:=Handler;FCompletion:=Completion;
  Inc(NextOCRInstance);FOCRInstance:=NextOCRInstance;
  FEditor.SetSourceOrigin(Origin);FShownViewport:=FEditor.Viewport;
  if Editing then begin
    FFrozen:=TBitmap.Create;
    if DesktopSource<>nil then begin FFrozen.SetSize(DesktopSource.Width,DesktopSource.Height);FFrozen.Canvas.Draw(0,0,DesktopSource);FSourceArea:=DesktopArea;end
    else begin FFrozen.SetSize(Image.Width,Image.Height);FFrozen.Canvas.Draw(0,0,Image);FSourceArea:=FEditor.Viewport;end;
  end;
  FZoom:=100;FPinScaleX:=1;FPinScaleY:=1; FShowTools:=True; FTool:=atMove;FEditing:=Editing;FInteractive:=ShowNow;
  BorderStyle:=bsNone;FormStyle:=fsSystemStayOnTop;
  ShowInTaskbar:=stNever;PopupMode:=pmNone;Scaled:=False;DoubleBuffered:=True;
  Caption:=Tr('截图 · 拖动图片移动'); Color:=$00251B11; Font.Name:='Microsoft YaHei UI';
  if FEditing then Caption:=Tr('截图编辑');
  Position:=poDesigned; SetBounds(Origin.X,Origin.Y,Image.Width,Image.Height);
  OnChangeBounds:=@PositionToolbar;
  FToolbar:=TForm.CreateNew(nil); FToolbar.Caption:=Tr('截图工具');
  FToolbar.BorderStyle:=bsNone;FToolbar.FormStyle:=FormStyle;FToolbar.ShowInTaskbar:=stNever;
  FToolbar.Position:=poDesigned; FToolbar.Scaled:=False; FToolbar.Color:=Color;
  FToolbar.Font.Assign(Font); FToolbar.Font.PixelsPerInch:=96; FToolbar.PopupMode:=pmExplicit; FToolbar.PopupParent:=Self;
  FToolbar.SetBounds(0,0,CaptureToolbarWidth,CaptureToolbarHeight);FToolbar.OnMouseDown:=@MoveImage;FToolbar.OnMouseMove:=@PaintMove;FToolbar.OnMouseUp:=@PaintUp;
  FToolbar.OnClose:=@CloseToolbar; FToolbar.KeyPreview:=True; FToolbar.OnKeyDown:=@ClosePin;
  FToolbar.OnActivate:=@PinActivated;FToolbar.OnDeactivate:=@PinDeactivated;
  for I:=0 to 11 do
  begin
    S:=TCaptureIconButton.Create(Self); S.Parent:=FToolbar; TCaptureIconButton(S).Kind:=I;
    S.Hint:=Tr(Hints[I]); S.ShowHint:=True;
    if(I=0)and FEditing then S.Hint:=Tr('移动选区');
    S.Font.Name:='Segoe UI Symbol'; S.Font.Size:=15; S.Font.Color:=$00E8DED2;
    S.SetBounds(8+I*32,5,30,32); S.Flat:=True;
    if I<=8 then begin S.GroupIndex:=1; S.Tag:=I; S.Down:=I=0; S.OnClick:=@SelectTool; end
    else begin S.Tag:=I+1; S.OnClick:=@Command; end;
    if I=9 then FUndoButton:=S; if I=10 then FRedoButton:=S;
    if I=11 then FColorButton:=TCaptureIconButton(S);
  end;
  C:=TV16Combo.Create(Self); C.Parent:=FToolbar; C.Style:=csDropDownList;
  C.SetBounds(397,9,51,26); C.Items.Add('2 px'); C.Items.Add('3 px'); C.Items.Add('6 px'); C.Items.Add('10 px');
  C.ItemIndex:=1;C.Font.Height:=-11;C.OnChange:=@WidthChanged;C.Hint:=Tr('线宽');C.ShowHint:=True;
  LabelColor:=TLabel.Create(Self);LabelColor.Parent:=FToolbar;LabelColor.Caption:=Tr('颜色');
  LabelColor.SetBounds(12,49,38,22);LabelColor.Font.Color:=$E8DED2;
  for I:=0 to High(FColorSwatches)do begin
    FColorSwatches[I]:=TCaptureIconButton.Create(Self);
    with FColorSwatches[I]do begin
      Name:='CaptureColor'+IntToStr(I);Parent:=FToolbar;Kind:=11;GlyphInk:=Colors[I];Tag:=I;
      Hint:=Tr(ColorNames[I]);ShowHint:=True;GroupIndex:=2;SetBounds(54+I*28,43,26,28);OnClick:=@ColorPicked;
    end;
  end;
  B:=TV16Button.Create(Self);B.Parent:=FToolbar;B.Caption:=Tr('更多颜色…');B.Tag:=12;TV16Button(B).Dark:=True;B.Font.Height:=-11;
  B.SetBounds(320,44,128,26);B.OnClick:=@Command;
  S:=TCaptureIconButton.Create(Self);S.Parent:=FToolbar;S.Name:='CaptureColorPicker';TCaptureIconButton(S).Kind:=34;S.Tag:=15;S.SetBounds(284,44,28,26);S.Hint:=Tr('取色器 · I');S.ShowHint:=True;S.OnClick:=@Command;
  for I:=0 to 5 do
  begin
    B:=TV16Button.Create(Self);B.Parent:=FToolbar;B.Caption:=Tr(Names[I]);B.Tag:=Tags[I];TV16Button(B).Dark:=True;B.Font.Height:=-11;
    if(I=0)and FEditing then begin B.Caption:=Tr('贴到屏幕');B.Tag:=8;B.Hint:=Tr('贴到屏幕');B.ShowHint:=True;TV16Button(B).Primary:=True;end;
    if I=2 then begin B.Hint:=Tr('识别二维码');B.ShowHint:=True;end;
    B.SetBounds(8+I*74,78,70,27);B.OnClick:=@Command;
  end;
  FPicture:=TPaintBox.Create(Self); FPicture.Parent:=Self; FPicture.Align:=alClient;
  FPicture.OnPaint:=@DrawImage; FPicture.OnMouseDown:=@MoveImage;
  FPicture.OnMouseMove:=@PaintMove; FPicture.OnMouseUp:=@PaintUp; FPicture.Cursor:=crSizeAll;
  FPicture.OnDblClick:=@CopyDoubleClick;
  FOCR:=TOCRTextLayer.Create(Self);FOCR.Parent:=Self;
  // Two alClient siblings compete for the remaining client rectangle. Keep
  // the OCR layer over the picture without taking space away from it.
  FOCR.Align:=alNone;FOCR.SetBounds(0,0,Width,Height);FOCR.Anchors:=[akLeft,akTop,akRight,akBottom];FOCR.Visible:=False;
  BuildMenu; FPicture.PopupMenu:=FMenu; PopupMenu:=FMenu;
  FOCR.PopupMenu:=FMenu;
  OnKeyDown:=@ClosePin;OnClose:=@ReleasePin;KeyPreview:=True;
  OnActivate:=@PinActivated;OnDeactivate:=@PinDeactivated;
  FShadow:=TImageShadow.Create(Handle);FShadow.SetVisible(False);
  if FEditing then begin
    FOverlay:=TCaptureEditOverlay.CreateOverlay(Self,DesktopSource,DesktopArea);
    FOverlay.OnMouseDown:=@OverlayDown;FOverlay.OnMouseMove:=@OverlayMove;FOverlay.OnMouseUp:=@OverlayUp;
  end;
  SyncColor;RefreshImage;PositionToolbar(nil);
  if ShowNow then begin
    if FOverlay<>nil then begin FOverlay.Visible:=True;ShowWindow(FOverlay.Handle,SW_SHOWNOACTIVATE);end;
    Show;FShadow.SetVisible(True);FToolbar.Show;BringToFront;
  end;
end;

procedure TPinForm.CreateWnd;
var ExStyle:PtrInt;
begin
  inherited CreateWnd;
  // LCL stNever assigns Application.Handle as the Win32 owner even when
  // CreateNew has no component owner. A pinned image must not participate
  // in that hidden proxy's minimize/ShowOwnedPopups lifecycle. Keep its
  // own toolbar and shadow owned by this independent top-level window.
  SetLastError(0);
  if(SetWindowLongPtrW(Handle,GWLP_HWNDPARENT,0)=0)and(GetLastError<>0)then RaiseLastOSError;
  ExStyle:=GetWindowLongPtrW(Handle,GWL_EXSTYLE);
  SetWindowLongPtrW(Handle,GWL_EXSTYLE,(ExStyle or WS_EX_TOOLWINDOW)and not WS_EX_APPWINDOW);
end;

destructor TPinForm.Destroy;
begin
 FClosed:=True;FreeAndNil(FOCR);
 if(FResizeCapture<>nil)and(GetCaptureControl=FResizeCapture)then SetCaptureControl(nil);
 FreeAndNil(FFrozen);FreeAndNil(FOverlay);FreeAndNil(FShadow);FreeAndNil(FToolbar);FEditor.Free;inherited Destroy;
end;
procedure TPinForm.SetOCRVisible(Value:Boolean);
begin
  FOCR.SetBounds(0,0,Width,Height);
  FOCR.Visible:=Value and(FOCR.Document<>nil);
  if FOCR.Visible then FOCR.BringToFront;
  UpdateOCRCommands;
end;
procedure TPinForm.UpdateOCRCommands;
var I:Integer;B:TButton;Item:TMenuItem;CaptionText:string;
begin
  CaptionText:=Tr('提取文本');
  if FOCRPending then CaptionText:=Tr('识别中…')
  else if FOCR.Visible then CaptionText:=Tr('退出选字')
  else if FOCR.Document<>nil then CaptionText:=Tr('选取文字');
  for I:=0 to ComponentCount-1 do if Components[I]is TButton then begin
    B:=TButton(Components[I]);
    if B.Tag=2 then begin B.Caption:=CaptionText;B.Enabled:=not FOCRPending;end;
    if B.Tag=0 then begin if FOCR.Visible then B.Caption:=Tr('复制文字')else B.Caption:=Tr('复制');end;
  end;
  if FMenu=nil then Exit;
  for I:=0 to FMenu.Items.Count-1 do begin
    Item:=FMenu.Items[I];
    if Item.Tag=2 then begin Item.Caption:=CaptionText;Item.Enabled:=not FOCRPending;end;
    if Item.Tag=0 then begin if FOCR.Visible then Item.Caption:=Tr('复制文字')else Item.Caption:=Tr('复制图像');end;
    if Item.Tag in[13,14]then Item.Visible:=FOCR.Document<>nil;
  end;
end;
procedure TPinForm.RequestOCR;
begin
  if FOCRPending then Exit;
  if(FOCR.Document<>nil)and(FOCRRevision=FEditor.Revision)then begin SetOCRVisible(not FOCR.Visible);Exit;end;
  if not Assigned(FHandler)then Exit;
  FOCRPending:=True;FOCRRequestedRevision:=FEditor.Revision;UpdateOCRCommands;
  try FHandler(caOcr,FEditor.Bitmap);
  except FOCRPending:=False;UpdateOCRCommands;raise;end;
end;
procedure TPinForm.PositionToolbar(Sender:TObject);
var Work,R:TRect;W,H,DPI:Integer;ImageMonitor:TMonitor;
begin
  if FToolbar=nil then Exit;
  // During a selection drag only its frozen pixels and outline move. Keep the
  // hidden toolbar stationary and do not leave a hole for it in the backdrop.
  if FResizing then begin
    if FFixedDrag then Exit;
    if FOverlay<>nil then begin
      ImageMonitor:=Screen.MonitorFromRect(BoundsRect);
      FOverlay.SetSelectionChrome(True,FResizeViewport.Right-FResizeViewport.Left,FResizeViewport.Bottom-FResizeViewport.Top,ImageMonitor.PixelsPerInch);
      FOverlay.UpdateExclusions(BoundsRect,FToolbar.BoundsRect,False);
    end;
    Exit;
  end;
  if Assigned(FShadow)then FShadow.Update(BoundsRect);
  ImageMonitor:=Screen.MonitorFromRect(BoundsRect);DPI:=ImageMonitor.PixelsPerInch;
  Work:=ImageMonitor.WorkareaRect;
  // On an unusually small/high-scale work area, shrink the complete toolbar
  // uniformly so its right-hand commands are not merely clipped away.
  DPI:=Min(DPI,Max(1,(Work.Right-Work.Left)*96 div CaptureToolbarWidth));
  DPI:=Min(DPI,Max(1,(Work.Bottom-Work.Top)*96 div CaptureToolbarHeight));
  if FToolbar.PixelsPerInch<>DPI then FToolbar.AutoAdjustLayout(lapAutoAdjustForDPI,FToolbar.PixelsPerInch,DPI,1,1);
  W:=MulDiv(CaptureToolbarWidth,DPI,96);H:=MulDiv(CaptureToolbarHeight,DPI,96);
  R:=ImageToolbarBounds(BoundsRect,Work,W,H,MulDiv(8,ImageMonitor.PixelsPerInch,96));
  FToolbar.SetBounds(R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top);
  if FOverlay<>nil then begin
    FOverlay.SetSelectionChrome(True,FEditor.Bitmap.Width,FEditor.Bitmap.Height,ImageMonitor.PixelsPerInch);
    FOverlay.UpdateExclusions(BoundsRect,FToolbar.BoundsRect,FShowTools);
  end;
  if FPicture<>nil then UpdateToolCursor;
end;
procedure TPinForm.CloseToolbar(Sender:TObject; var AAction:TCloseAction);
begin
  AAction:=Forms.caNone;if FEditing then begin FShowTools:=True;FToolbar.Visible:=FInteractive;Exit;end;
  FShowTools:=False;FToolbar.Hide;
end;
procedure TPinForm.PinActivated(Sender:TObject);
begin
 if FEditing or FPinSelected then Exit;
 FPinSelected:=True;if FPicture<>nil then FPicture.Invalidate;
end;
procedure TPinForm.PinDeactivated(Sender:TObject);
begin
 if FEditing or not FPinSelected then Exit;
 FPinSelected:=False;if FPicture<>nil then FPicture.Invalidate;
end;
procedure TPinForm.DrawResizePreview(TargetCanvas:TCanvas;const TargetRect:TRect);
var Source,Overlap,Target,OldViewport:TRect;W,H,TW,TH:Integer;DC:HDC;
  function DisplayRect(const R:TRect):TRect;
  begin
    Result:=Types.Rect(TargetRect.Left+MulDiv(R.Left-FResizeViewport.Left,TW,W),TargetRect.Top+MulDiv(R.Top-FResizeViewport.Top,TH,H),
      TargetRect.Left+MulDiv(R.Right-FResizeViewport.Left,TW,W),TargetRect.Top+MulDiv(R.Bottom-FResizeViewport.Top,TH,H));
  end;
  procedure Blit(Image:TBitmap;const FromRect,ToRect:TRect);
  var SW,SH,DW,DH,PreviousMode:Integer;
  begin
    SW:=FromRect.Right-FromRect.Left;SH:=FromRect.Bottom-FromRect.Top;
    DW:=ToRect.Right-ToRect.Left;DH:=ToRect.Bottom-ToRect.Top;
    if(DW<=0)or(DH<=0)then Exit;
    if(SW=DW)and(SH=DH)then
      BitBlt(DC,ToRect.Left,ToRect.Top,DW,DH,Image.Canvas.Handle,FromRect.Left,FromRect.Top,SRCCOPY)
    else begin
      PreviousMode:=SetStretchBltMode(DC,COLORONCOLOR);
      try StretchBlt(DC,ToRect.Left,ToRect.Top,DW,DH,Image.Canvas.Handle,FromRect.Left,FromRect.Top,SW,SH,SRCCOPY);
      finally SetStretchBltMode(DC,PreviousMode);end;
    end;
  end;
  procedure FrozenPart(const R:TRect);
  var Local:TRect;
  begin
    if IsRectEmpty(R)then Exit;
    Local:=R;OffsetRect(Local,-FSourceArea.Left,-FSourceArea.Top);Blit(FFrozen,Local,DisplayRect(R));
  end;
begin
  // The desktop is captured once. Mouse movement changes only source/destination
  // rectangles; materialize the crop and its undo snapshot once in EndResize.
  DC:=TargetCanvas.Handle;W:=FResizeViewport.Right-FResizeViewport.Left;H:=FResizeViewport.Bottom-FResizeViewport.Top;
  TW:=TargetRect.Right-TargetRect.Left;TH:=TargetRect.Bottom-TargetRect.Top;
  // Preserve existing annotations/processing at their frozen desktop coordinates.
  OldViewport:=FEditor.Viewport;
  if IntersectRect(Overlap,FResizeViewport,OldViewport)then begin
    // Paint only the four newly exposed strips, rather than copying the full
    // frozen selection and then overwriting most of it with the old edit.
    FrozenPart(Types.Rect(FResizeViewport.Left,FResizeViewport.Top,FResizeViewport.Right,Overlap.Top));
    FrozenPart(Types.Rect(FResizeViewport.Left,Overlap.Bottom,FResizeViewport.Right,FResizeViewport.Bottom));
    FrozenPart(Types.Rect(FResizeViewport.Left,Overlap.Top,Overlap.Left,Overlap.Bottom));
    FrozenPart(Types.Rect(Overlap.Right,Overlap.Top,FResizeViewport.Right,Overlap.Bottom));
    Target:=DisplayRect(Overlap);
    Source:=Overlap;OffsetRect(Source,-OldViewport.Left,-OldViewport.Top);Blit(FEditor.Bitmap,Source,Target);
  end else FrozenPart(FResizeViewport);
end;
procedure TPinForm.DrawImage(Sender:TObject);
var DPI,W,H:Integer;
begin
 if FResizing and(FFrozen<>nil)then DrawResizePreview(FPicture.Canvas,FPicture.ClientRect)
 else FPicture.Canvas.StretchDraw(FPicture.ClientRect,FEditor.Bitmap);
 if FEditing or(FPinSelected and not FLocked and not FOCR.Visible)then begin
  DPI:=Screen.MonitorFromRect(BoundsRect).PixelsPerInch;DrawCaptureSelection(FPicture.Canvas,FPicture.ClientRect,DPI);
  if FEditing and(FOverlay<>nil)and(Top-MulDiv(42,DPI,96)<FOverlay.Top)then begin
   if FResizing then begin W:=FResizeViewport.Right-FResizeViewport.Left;H:=FResizeViewport.Bottom-FResizeViewport.Top;end else begin W:=FEditor.Bitmap.Width;H:=FEditor.Bitmap.Height;end;
   DrawCaptureSize(FPicture.Canvas,FPicture.ClientRect,FPicture.ClientRect,W,H,DPI);
  end;
 end;
end;
procedure TPinForm.RefreshImage;
var NewLeft,NewTop:Integer;Viewport:TRect;
begin
  if(FOCR<>nil)and(((FOCR.Document<>nil)and(FOCRRevision<>FEditor.Revision))or
    (FOCRPending and(FOCRRequestedRevision<>FEditor.Revision)))then begin
    FOCR.Clear;FOCRPending:=False;UpdateOCRCommands;
  end;
  NewLeft:=Left;NewTop:=Top;Viewport:=FEditor.Viewport;
  if FEditing then begin Inc(NewLeft,Round((Viewport.Left-FShownViewport.Left)*FZoom/100));Inc(NewTop,Round((Viewport.Top-FShownViewport.Top)*FZoom/100));end;
  FShownViewport:=Viewport;
  if FEditing then SetBounds(NewLeft,NewTop,Max(1,Round(FEditor.Bitmap.Width*FZoom/100)),Max(1,Round(FEditor.Bitmap.Height*FZoom/100)))
  else SetBounds(NewLeft,NewTop,Max(1,Round(FEditor.Bitmap.Width*FPinScaleX)),Max(1,Round(FEditor.Bitmap.Height*FPinScaleY)));
  FUndoButton.Enabled:=FEditor.CanUndo; FRedoButton.Enabled:=FEditor.CanRedo;
  FPicture.Invalidate;
end;
function TPinForm.ResizeHit(const P:TPoint):Integer;
var DPI:Integer;
begin
 Result:=0;
 if FEditing then begin if(FFrozen=nil)or(FFrozen.Width<2)or(FFrozen.Height<2)then Exit;end
 else if not FPinSelected or FLocked or FOCR.Visible then Exit;
 DPI:=Screen.MonitorFromRect(BoundsRect).PixelsPerInch;Result:=CaptureHandleAt(BoundsRect,P,Max(5,MulDiv(6,DPI,96)));
end;
function TPinForm.CropFrozen(const Viewport:TRect):TBitmap;
var Local:TRect;
begin
 Result:=TBitmap.Create;
 try
  Result.SetSize(Viewport.Right-Viewport.Left,Viewport.Bottom-Viewport.Top);Local:=Viewport;OffsetRect(Local,-FSourceArea.Left,-FSourceArea.Top);
  Result.Canvas.CopyRect(Types.Rect(0,0,Result.Width,Result.Height),FFrozen.Canvas,Local);
 except Result.Free;raise;end;
end;
procedure TPinForm.BeginResize(Sender:TControl;Index:Integer;const P:TPoint);
var DPI:Integer;
begin
 FResizeHandle:=Index;FResizeDown:=P;FResizeStart:=FEditor.Viewport;FResizeViewport:=FResizeStart;FResizeWindow:=BoundsRect;
 FResizing:=True;FMovePending:=False;FDrawing:=False;FResizeCapture:=Sender;
 // Hiding a captured toolbar releases its mouse capture. Transfer input to the
 // selection before hiding it so a drag started on toolbar space can finish.
 if FResizeCapture=FToolbar then FResizeCapture:=FPicture;
 if FInteractive and Visible then SetCaptureControl(FResizeCapture);
 FToolbarBeforeResize:=FToolbar.Visible;FToolbar.Hide;
 FShadowBeforeResize:=(FShadow<>nil)and IsWindowVisible(FShadow.Handle);
 if FShadow<>nil then FShadow.SetVisible(False);
 if FOverlay<>nil then begin
  DPI:=Screen.MonitorFromRect(FResizeWindow).PixelsPerInch;
  FFixedDrag:=FOverlay.BeginSelectionDrag(FResizeWindow,FResizeViewport.Right-FResizeViewport.Left,FResizeViewport.Bottom-FResizeViewport.Top,DPI,@DrawResizePreview,FZoom=100);
  if FFixedDrag then begin
   FResizeCapture:=FOverlay;
   if Index=0 then FOverlay.Cursor:=crSizeAll else FOverlay.Cursor:=CaptureHandleCursor(Index);
   if FInteractive and Visible then SetCaptureControl(FResizeCapture);
  end;
 end;
 PositionToolbar(nil);
end;
function TPinForm.ResizeWindowBounds(const Viewport:TRect):TRect;
begin
 Result.Left:=FResizeWindow.Left+Round((Viewport.Left-FResizeStart.Left)*FZoom/100);
 Result.Top:=FResizeWindow.Top+Round((Viewport.Top-FResizeStart.Top)*FZoom/100);
 Result.Right:=Result.Left+Max(1,Round((Viewport.Right-Viewport.Left)*FZoom/100));
 Result.Bottom:=Result.Top+Max(1,Round((Viewport.Bottom-Viewport.Top)*FZoom/100));
end;
procedure TPinForm.UpdateResize(const P:TPoint);
var Viewport,R:TRect;DX,DY:Integer;
begin
 if not FResizing then Exit;
 if not FEditing then begin
  // A pinned image changes only its displayed rectangle. Never re-enter the
  // frozen desktop crop/history path used by an unfinished screenshot.
  DX:=P.X-FResizeDown.X;DY:=P.Y-FResizeDown.Y;R:=FResizeWindow;
  if FResizeHandle in[1,7,8]then R.Left:=EnsureRange(FResizeWindow.Left+DX,FResizeWindow.Right-32760,FResizeWindow.Right-16);
  if FResizeHandle in[3,4,5]then R.Right:=EnsureRange(FResizeWindow.Right+DX,FResizeWindow.Left+16,FResizeWindow.Left+32760);
  if FResizeHandle in[1,2,3]then R.Top:=EnsureRange(FResizeWindow.Top+DY,FResizeWindow.Bottom-32760,FResizeWindow.Bottom-16);
  if FResizeHandle in[5,6,7]then R.Bottom:=EnsureRange(FResizeWindow.Bottom+DY,FResizeWindow.Top+16,FResizeWindow.Top+32760);
  if not EqualRect(R,BoundsRect)then begin SetBounds(R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top);FPicture.Invalidate;end;
  Exit;
 end;
 DX:=Round((P.X-FResizeDown.X)*100/FZoom);DY:=Round((P.Y-FResizeDown.Y)*100/FZoom);
 if FResizeHandle=0 then begin
   DX:=EnsureRange(DX,FSourceArea.Left-FResizeStart.Left,FSourceArea.Right-FResizeStart.Right);DY:=EnsureRange(DY,FSourceArea.Top-FResizeStart.Top,FSourceArea.Bottom-FResizeStart.Bottom);
   Viewport:=FResizeStart;OffsetRect(Viewport,DX,DY);
 end else Viewport:=ResizeCaptureROI(FResizeStart,FSourceArea,FResizeHandle,DX,DY);
 if EqualRect(Viewport,FResizeViewport)then Exit;
 FResizeViewport:=Viewport;
 R:=ResizeWindowBounds(Viewport);
 if FFixedDrag then FOverlay.UpdateSelectionDrag(R,Viewport.Right-Viewport.Left,Viewport.Bottom-Viewport.Top,Screen.MonitorFromRect(R).PixelsPerInch)
 else begin SetBounds(R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top);FPicture.Invalidate;end;
end;
procedure TPinForm.EndResize;
var Base:TBitmap;R:TRect;
begin
 if not FResizing then Exit;
 if(FResizeCapture<>nil)and(GetCaptureControl=FResizeCapture)then SetCaptureControl(nil);FResizeCapture:=nil;
 try
  if not FEditing then begin
   FPinScaleX:=Width/Max(1,FEditor.Bitmap.Width);FPinScaleY:=Height/Max(1,FEditor.Bitmap.Height);
   FZoom:=Max(1,Round(FPinScaleX*100));
  end else if not EqualRect(FResizeStart,FResizeViewport)then begin Base:=CropFrozen(FResizeViewport);try FEditor.Reframe(Base,FResizeViewport);finally Base.Free;end;end;
  FShownViewport:=FEditor.Viewport;
  if FFixedDrag then begin R:=ResizeWindowBounds(FEditor.Viewport);SetBounds(R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top);end;
 finally
  FResizing:=False;
  try
   // Prepare the final image HWND and tools under the still-complete frozen
   // preview. Only then switch its region to the final editor exclusions.
   RefreshImage;PositionToolbar(nil);
   if Visible then Repaint;
   if FToolbarBeforeResize and FShowTools then begin FToolbar.Show;FToolbar.Repaint;end;
   if FShadow<>nil then FShadow.SetVisible(FShadowBeforeResize);
  finally
   try if FFixedDrag then FOverlay.EndSelectionDrag(BoundsRect,FToolbar.BoundsRect,FShowTools);
   finally FFixedDrag:=False;FToolbarBeforeResize:=False;end;
  end;
 end;
end;
procedure TPinForm.OverlayDown(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
var P:TPoint;Index:Integer;
begin
 if(Button<>mbLeft)or not FEditing then Exit;P:=FOverlay.ClientToScreen(Types.Point(X,Y));Index:=ResizeHit(P);
 if Index<>0 then BeginResize(FOverlay,Index,P)else CommitPin(True);
end;
procedure TPinForm.OverlayMove(Sender:TObject;Shift:TShiftState;X,Y:Integer);
var P:TPoint;Index:Integer;
begin
 if not FEditing or(FOverlay=nil)then Exit;
 P:=FOverlay.ClientToScreen(Types.Point(X,Y));
 if FResizing then UpdateResize(P)else begin Index:=ResizeHit(P);FOverlay.Cursor:=CaptureHandleCursor(Index);end;
end;
procedure TPinForm.OverlayUp(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
begin if(Button=mbLeft)and FResizing then begin UpdateResize(FOverlay.ClientToScreen(Types.Point(X,Y)));EndResize;end;end;
function TPinForm.SourcePoint(X,Y:Integer):TPoint;
begin
  if FEditing then Result:=Types.Point(EnsureRange(Round(X*100/FZoom),0,FEditor.Bitmap.Width-1),
    EnsureRange(Round(Y*100/FZoom),0,FEditor.Bitmap.Height-1))
  else Result:=Types.Point(EnsureRange(Round(X/FPinScaleX),0,FEditor.Bitmap.Width-1),
    EnsureRange(Round(Y/FPinScaleY),0,FEditor.Bitmap.Height-1));
end;
procedure TPinForm.WidthChanged(Sender:TObject);
const Widths:array[0..3]of Integer=(2,3,6,10);
begin FEditor.LineWidth:=Widths[TComboBox(Sender).ItemIndex]; end;
procedure TPinForm.ColorPicked(Sender:TObject);
begin FEditor.Color:=TCaptureIconButton(Sender).GlyphInk;SyncColor;end;
procedure TPinForm.SyncColor;
var I:Integer;
begin
  FColorButton.GlyphInk:=FEditor.Color;FColorButton.Invalidate;
  for I:=0 to High(FColorSwatches)do begin FColorSwatches[I].Down:=FColorSwatches[I].GlyphInk=FEditor.Color;FColorSwatches[I].Invalidate;end;
end;
procedure TPinForm.SelectTool(Sender:TObject);
begin
  FTool:=TAnnotationTool(TComponent(Sender).Tag);
  SetOCRVisible(False);
  UpdateToolCursor;
end;
procedure TPinForm.UpdateToolCursor;
begin
  case FTool of
    atMove:FPicture.Cursor:=crSizeAll;
    atText:FPicture.Cursor:=crIBeam;
    atPen,atHighlight:FPicture.Cursor:=PenToolCursor(Screen.MonitorFromRect(BoundsRect).PixelsPerInch);
    else FPicture.Cursor:=crCross;
  end;
end;
procedure TPinForm.BuildMenu;
var Sub:TMenuItem; I:Integer;
const Zooms:array[0..6]of Integer=(25,50,75,100,150,200,400);
      Opacities:array[0..4]of Integer=(100,90,75,50,25);
  function Item(Parent:TMenuItem; const Text:string; Tag:Integer):TMenuItem;
  var Source:string;
  begin Source:=UITranslationSource(Text,CurrentLanguage);Result:=TMenuItem.Create(Self); Result.Caption:=Text;TrackUITranslation(Result,'Caption',Source); Result.Tag:=Tag; Result.OnClick:=@Command; Parent.Add(Result); end;
begin
  FMenu:=TPopupMenu.Create(Self); FMenu.OnPopup:=@PrepareMenu;
  FPinMenu:=Item(FMenu.Items,Tr('贴到屏幕'),8);FPinMenu.Visible:=FEditing;
  Item(FMenu.Items,Tr('复制图像'),0); Item(FMenu.Items,Tr('图像另存为…'),1); Item(FMenu.Items,Tr('提取文本'),2);Item(FMenu.Items,Tr('识别二维码'),9);
  Item(FMenu.Items,Tr('取色器'),15).ShortCut:=ShortCut(Ord('I'),[]);
  Item(FMenu.Items,Tr('复制全部文字'),14);Item(FMenu.Items,Tr('查看文本结果'),13);
  Item(FMenu.Items,'-',-1);
  FToolbarMenu:=Item(FMenu.Items,Tr('显示工具栏'),4); FShadowMenu:=Item(FMenu.Items,Tr('窗口阴影'),5);
  Sub:=Item(FMenu.Items,Tr('缩放'),-1);
  for I:=0 to High(Zooms) do Item(Sub,IntToStr(Zooms[I])+'%',500+Zooms[I]);
  Sub:=Item(FMenu.Items,Tr('不透明度'),-1);
  for I:=0 to High(Opacities) do Item(Sub,IntToStr(Opacities[I])+'%',1000+Opacities[I]);
  Sub:=Item(FMenu.Items,Tr('图像处理'),-1);
  Item(Sub,Tr('顺时针旋转 90°'),100); Item(Sub,Tr('水平翻转'),101); Item(Sub,Tr('垂直翻转'),102); Item(Sub,Tr('灰度'),103);
  Item(FMenu.Items,Tr('粘贴图像替换'),7); Item(FMenu.Items,'-',-1);
  FLockMenu:=Item(FMenu.Items,Tr('锁定位置'),6); Item(FMenu.Items,Tr('关闭'),3);
  FSizeMenu:=Item(FMenu.Items,'',-1); FSizeMenu.Enabled:=False;
  SyncShortcuts;
  UpdateOCRCommands;
end;
procedure TPinForm.SyncShortcuts;
var I:Integer;Item:TMenuItem;Button:TButton;
begin
  if FMenu=nil then Exit;
  for I:=0 to FMenu.Items.Count-1 do begin Item:=FMenu.Items[I];case Item.Tag of
    0:Item.ShortCut:=EditorShortcutMenuKey(eaCopy);1:Item.ShortCut:=EditorShortcutMenuKey(eaSave);
    2:Item.ShortCut:=EditorShortcutMenuKey(eaOCR);3:Item.ShortCut:=EditorShortcutMenuKey(eaCancel);
    8:if FEditing then Item.ShortCut:=EditorShortcutMenuKey(eaPin)else Item.ShortCut:=0;
  end;end;
  FUndoButton.Hint:=Tr('撤销 · ')+EditorShortcutCaption(eaUndo);FRedoButton.Hint:=Tr('重做 · ')+EditorShortcutCaption(eaRedo);
  for I:=0 to ComponentCount-1 do if(Components[I]is TButton)and(TButton(Components[I]).Tag=8)then begin
    Button:=TButton(Components[I]);Button.Hint:=Tr('贴到屏幕 · ')+EditorShortcutCaption(eaPin);
  end;
end;
function TPinForm.IsShortCut(var Message:TLMKey):Boolean;
begin
  // Synchronize before LCL searches popup accelerators, including after the
  // settings change while an existing pinned image remains open.
  SyncShortcuts;Result:=inherited IsShortCut(Message);
end;
procedure TPinForm.PrepareMenu(Sender:TObject);
begin
  SyncShortcuts;
  FPinMenu.Visible:=FEditing;
  FToolbarMenu.Checked:=FShowTools;FToolbarMenu.Enabled:=not FEditing;FShadowMenu.Checked:=IsWindowVisible(FShadow.Handle);FLockMenu.Checked:=FLocked;
  FSizeMenu.Caption:=Format('%d × %d · %d%%',[FEditor.Bitmap.Width,FEditor.Bitmap.Height,FZoom]);
end;
procedure TPinForm.Command(Sender:TObject);
var CaptureAction:TCaptureAction; CommandId,I:Integer; D:TColorDialog; B:TBitmap;
begin
  CommandId:=TComponent(Sender).Tag;
  case CommandId of
    0:begin CopyImage;Exit;end;
    1:begin if Assigned(FCompletion)then begin CompleteCapture(caSave);Exit;end;CaptureAction:=caSave;end;
    2:begin RequestOCR;Exit;end;
    3:begin Close; Exit; end;
    4:begin
      if FEditing then begin FShowTools:=True;FToolbar.Visible:=FInteractive;PositionToolbar(nil);Exit;end;
      FShowTools:=not FShowTools; FToolbar.Visible:=FShowTools and FInteractive;
      if not FShowTools then
      begin
        FTool:=atMove; FPicture.Cursor:=crSizeAll;
        for I:=0 to ComponentCount-1 do
          if(Components[I]is TSpeedButton)and(TSpeedButton(Components[I]).GroupIndex=1)and(TSpeedButton(Components[I]).Tag=0)then TSpeedButton(Components[I]).Down:=True;
      end;
      PositionToolbar(nil); Exit;
    end;
    5:begin if FInteractive then FShadow.SetVisible(not IsWindowVisible(FShadow.Handle));Exit;end;
    6:begin FLocked:=not FLocked;FPicture.Invalidate; Exit; end;
    7:begin
      if Clipboard.HasFormat(CF_BITMAP) then
      begin B:=TBitmap.Create; try B.Assign(Clipboard); FEditor.Replace(B); RefreshImage; finally B.Free; end; end;
      Exit;
    end;
    8:begin CommitPin;Exit;end;
    9:begin ShowScreenshotQRCode(Self,FEditor.Bitmap,FInteractive);Exit;end;
    15:begin PickColor;Exit;end;
    10:begin FEditor.Undo; RefreshImage; Exit; end;
    11:begin FEditor.Redo; RefreshImage; Exit; end;
    12:begin
      D:=TColorDialog.Create(Self);try D.Color:=FEditor.Color;if D.Execute then begin FEditor.Color:=D.Color;SyncColor;end;finally D.Free;end;Exit;
    end;
    13:begin if Assigned(FHandler)then FHandler(caOcrText,FEditor.Bitmap);Exit;end;
    14:begin FOCR.CopyText(True);Exit;end;
    100..103:begin FEditor.Transform(CommandId-100); RefreshImage; Exit; end;
    525..900:begin FZoom:=CommandId-500;FPinScaleX:=FZoom/100;FPinScaleY:=FPinScaleX; RefreshImage; Exit; end;
    1025..1100:begin
      SetWindowLongPtr(Handle,GWL_EXSTYLE,GetWindowLongPtr(Handle,GWL_EXSTYLE)or WS_EX_LAYERED);
      SetLayeredWindowAttributes(Handle,0,Round((CommandId-1000)*255/100),LWA_ALPHA); Exit;
    end;
    else Exit;
  end;
  if Assigned(FHandler) then FHandler(CaptureAction,FEditor.Bitmap)
  else if CaptureAction=caCopy then Clipboard.Assign(FEditor.Bitmap);
end;
procedure TPinForm.MoveImage(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var AnnotationText:string;Index:Integer;P:TPoint;
begin
  if Button<>mbLeft then Exit;
  if Sender=FToolbar then
  begin
    if FLocked then Exit;
    if FEditing then begin FMoveDown:=FToolbar.ClientToScreen(Types.Point(X,Y));FMoveOrigin:=Types.Point(Left,Top);FMovePending:=True;if FInteractive and Visible then SetCaptureControl(FToolbar);Exit;end;
    SetCaptureControl(nil); Windows.ReleaseCapture; SendMessage(Handle,WM_NCLBUTTONDOWN,HTCAPTION,0); Exit;
  end;
  PinActivated(Self);
  P:=FPicture.ClientToScreen(Types.Point(X,Y));Index:=ResizeHit(P);
  if Index<>0 then begin BeginResize(FPicture,Index,P);Exit;end;
  if FTool=atMove then
  begin
    if FLocked then Exit;
    FMoveDown:=FPicture.ClientToScreen(Types.Point(X,Y)); FMoveOrigin:=Types.Point(Left,Top);
    FMovePending:=True;if Visible then SetCaptureControl(FPicture);Exit;
  end;
  if FTool=atText then
  begin
    AnnotationText:=''; if InputQuery(Tr('文字标注'),Tr('输入文字'),AnnotationText) then FEditor.AddText(SourcePoint(X,Y),AnnotationText);
    RefreshImage; Exit;
  end;
  FDrawing:=True;if Visible then SetCaptureControl(FPicture);FEditor.BeginStroke(FTool,SourcePoint(X,Y));
end;
procedure TPinForm.PaintMove(Sender:TObject; Shift:TShiftState; X,Y:Integer);
var P:TPoint; DX,DY,Index:Integer;Input:TControl;
begin
  Input:=FPicture;if Sender is TControl then Input:=TControl(Sender);P:=Input.ClientToScreen(Types.Point(X,Y));
  if FResizing then begin UpdateResize(P);Exit;end;
  if FMovePending then
  begin
    DX:=P.X-FMoveDown.X; DY:=P.Y-FMoveDown.Y;
    if (Abs(DX)>=GetSystemMetrics(SM_CXDRAG))or(Abs(DY)>=GetSystemMetrics(SM_CYDRAG))then begin
      if FEditing then begin FMovePending:=False;BeginResize(Input,0,FMoveDown);UpdateResize(P);end
      else SetBounds(FMoveOrigin.X+DX,FMoveOrigin.Y+DY,Width,Height);
    end;
  end
  else if FDrawing then begin FEditor.MoveStroke(SourcePoint(X,Y)); FPicture.Invalidate;end
  else begin Index:=ResizeHit(P);if Index<>0 then FPicture.Cursor:=CaptureHandleCursor(Index)else UpdateToolCursor;end;
end;
procedure TPinForm.PaintUp(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var Input:TControl;
begin
  Input:=FPicture;if Sender is TControl then Input:=TControl(Sender);
  if(Button=mbLeft)and FResizing then begin UpdateResize(Input.ClientToScreen(Types.Point(X,Y)));EndResize;Exit;end;
  if (Button=mbLeft)and FMovePending then begin FMovePending:=False;if(GetCaptureControl=FPicture)or(GetCaptureControl=FToolbar)then SetCaptureControl(nil);Exit;end;
  if (Button<>mbLeft)or not FDrawing then Exit;
  FDrawing:=False;if GetCaptureControl=FPicture then SetCaptureControl(nil);FEditor.EndStroke(SourcePoint(X,Y));RefreshImage;
end;
procedure TPinForm.CopyDoubleClick(Sender:TObject);
begin
  CopyImage(True,False);
end;
procedure TPinForm.PickColor;
var Picker:TScreenSelector;Source,Image:TBitmap;Area,Selection:TRect;
begin
 if not FInteractive then Exit;
 if FEditing and(FFrozen<>nil)then begin
  Source:=FFrozen;Area:=FSourceArea;Picker:=TScreenSelector.CreateSelector(smColor,Source,Area.Left,Area.Top);
 end else Picker:=TScreenSelector.CreateSelector(smColor);
 try Picker.Execute(Selection,Image);Image.Free;finally Picker.Free;end;
end;
procedure TPinForm.CopyImage(CloseAfter:Boolean;NotifySuccess:Boolean);
begin
  if FOCR.Visible and not CloseAfter then begin FOCR.CopyText;Exit;end;
  if FResizing then EndResize;
  FMovePending:=False;if GetCaptureControl=FPicture then SetCaptureControl(nil);
  try
    if Assigned(FHandler) then FHandler(caCopy,FEditor.Bitmap) else Clipboard.Assign(FEditor.Bitmap);
  except on E:Exception do begin ShowCopyFeedback(Self,False,NativeExceptionMessage(E));Exit;end;end;
  if NotifySuccess then ShowCopyFeedback(Self,True)else DismissCopyFeedback;
  CompleteCapture(caCopy);
  if FEditing or CloseAfter then Close;
end;
function TPinForm.CompleteCapture(CaptureAction:TCaptureAction):Boolean;
begin
 Result:=False;if not Assigned(FCompletion)then Exit;
 if FResizing then EndResize;
 if FCompleted and(CaptureAction<>caSave)and(not FEditing or(FCompletedRevision=FEditor.Revision))then Exit(True);
 Result:=FCompletion(CaptureAction,FEditor.Bitmap);if Result then begin FCompleted:=True;FCompletedRevision:=FEditor.Revision;end;
end;
procedure TPinForm.CommitPin(DeferOverlay:Boolean);
var I:Integer;Overlay:TCaptureEditOverlay;
begin
  if not FEditing then Exit;
  if FResizing then EndResize;
  CompleteCapture(caPin);
  if DeferOverlay and(FOverlay<>nil)then begin
    // A mask click is dispatched by this very form. Hide immediately, then
    // let LCL release it after the current native mouse message has returned.
    Overlay:=FOverlay;FOverlay:=nil;Overlay.Hide;Overlay.Release;
  end else FreeAndNil(FOverlay);
  FreeAndNil(FFrozen);
  FEditing:=False;Caption:=Tr('截图 · 拖动图片移动');FTool:=atMove;FPicture.Cursor:=crSizeAll;
  // Both values are stay-on-top styles, so LCL updates the policy without
  // recreating the HWND and invalidating the toolbar/shadow owner handles.
  FormStyle:=fsSystemStayOnTop;FToolbar.FormStyle:=fsSystemStayOnTop;
  FPinSelected:=False;FPinScaleX:=FZoom/100;FPinScaleY:=FPinScaleX;
  FMovePending:=False;FDrawing:=False;if GetCaptureControl=FPicture then SetCaptureControl(nil);
  FShowTools:=False;FToolbar.Hide;FPinMenu.Visible:=False;
  FPicture.Invalidate;
  for I:=0 to ComponentCount-1 do
    if(Components[I]is TSpeedButton)and(TSpeedButton(Components[I]).GroupIndex=1)then begin TSpeedButton(Components[I]).Down:=TSpeedButton(Components[I]).Tag=0;if TSpeedButton(Components[I]).Tag=0 then TSpeedButton(Components[I]).Hint:=Tr('移动图片');end;
  for I:=0 to ComponentCount-1 do
    if(Components[I]is TButton)and(TButton(Components[I]).Tag=8)then begin TButton(Components[I]).Tag:=4;TButton(Components[I]).Caption:=Tr('收起工具栏');TButton(Components[I]).Hint:='';if Components[I]is TV16Button then TV16Button(Components[I]).Primary:=False;end;
end;
procedure TPinForm.ClosePin(Sender:TObject; var Key:Word; Shift:TShiftState);
begin
  if EditorShortcutMatches(eaCancel,Key,Shift)then begin Close;Key:=0;Exit;end;
  if FEditing and EditorShortcutMatches(eaConfirm,Key,Shift)then begin CopyImage;Key:=0;Exit;end;
  if(Key=Ord('I'))and(Shift=[])then begin PickColor;Key:=0;Exit;end;
  if EditorShortcutMatches(eaCopy,Key,Shift)then begin CopyImage;Key:=0;Exit;end;
  if FOCR.Visible and FOCR.HandleSelectionKey(Key,Shift)then Exit;
  if EditorShortcutMatches(eaPin,Key,Shift)then begin CommitPin;Key:=0;Exit;end;
  if EditorShortcutMatches(eaUndo,Key,Shift)then begin FEditor.Undo;RefreshImage;Key:=0;Exit;end;
  if EditorShortcutMatches(eaRedo,Key,Shift)then begin FEditor.Redo;RefreshImage;Key:=0;Exit;end;
  if EditorShortcutMatches(eaSave,Key,Shift)then begin if Assigned(FCompletion)then CompleteCapture(caSave)else if Assigned(FHandler)then FHandler(caSave,FEditor.Bitmap);Key:=0;Exit;end;
  if EditorShortcutMatches(eaOCR,Key,Shift)then begin RequestOCR;Key:=0;Exit;end;
end;
procedure TPinForm.ReleasePin(Sender:TObject; var AAction:TCloseAction);
begin
  FClosed:=True;
  FreeAndNil(FOverlay);
  if FToolbar<>nil then FToolbar.Hide;if FShadow<>nil then FShadow.SetVisible(False);
  AAction:=caFree;
end;
