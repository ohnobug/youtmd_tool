function MenuUpdateLayered(W:HWND;Dst:HDC;P:PPoint;S:PSize;Src:HDC;SP:PPoint;Key:DWORD;Blend:PBlendFunction;Flags:DWORD):BOOL;stdcall;external 'user32.dll' name 'UpdateLayeredWindow';
function MenuAlphaBlend(Dst:HDC;X,Y,W,H:Integer;Src:HDC;SX,SY,SW,SH:Integer;Blend:TBlendFunction):BOOL;stdcall;external 'msimg32.dll' name 'AlphaBlend';
procedure TRegionPicker.DismissMenus;
begin if FCanvasMenu<>nil then TRecordingMenuWindow(FCanvasMenu).CloseAll;end;
procedure MenuText(C:TCanvas;const S:string;const R:TRect;PX:Integer;Ink:TColor;const Face:WideString;RightAlign:Boolean=False);
begin DrawRecordingText(C.Handle,S,R,PX,Ink,Face,RightAlign);end;
function NormalCDF(X:Double):Double;
var T,V:Double;
begin T:=1/(1+0.2316419*Abs(X));V:=1-Exp(-X*X/2)/Sqrt(2*Pi)*(0.319381530*T-0.356563782*Sqr(T)+1.781477937*Power(T,3)-1.821255978*Power(T,4)+1.330274429*Power(T,5));if X<0 then Result:=1-V else Result:=V;end;
procedure TRecordingMenuWindow.BuildShadow;
type Pixels=array[0..MaxInt div 4-1]of TRGBQuad;PPixels=^Pixels;
var Info:Windows.BITMAPINFO;Bits:Pointer;P:PPixels;M,W,H,X,Y:Integer;A,AX,AY,Sigma:Double;
begin
  if FShadowBitmap<>0 then begin SelectObject(FShadowDC,FShadowOld);DeleteObject(FShadowBitmap);end;
  M:=D(24);W:=Width+2*M;H:=Height+2*M;FillChar(Info,SizeOf(Info),0);Info.bmiHeader.biSize:=SizeOf(Info.bmiHeader);Info.bmiHeader.biWidth:=W;Info.bmiHeader.biHeight:=-H;Info.bmiHeader.biPlanes:=1;Info.bmiHeader.biBitCount:=32;Info.bmiHeader.biCompression:=BI_RGB;
  FShadowBitmap:=CreateDIBSection(FShadowDC,Info,DIB_RGB_COLORS,Bits,0,0);if FShadowBitmap=0 then RaiseLastOSError;FShadowOld:=SelectObject(FShadowDC,FShadowBitmap);P:=PPixels(Bits);Sigma:=D(9);
  for Y:=0 to H-1 do for X:=0 to W-1 do begin AX:=NormalCDF((X-M)/Sigma)-NormalCDF((X-M-Width)/Sigma);AY:=NormalCDF((Y-M-D(5))/Sigma)-NormalCDF((Y-M-D(5)-Height)/Sigma);A:=34*AX*AY;P^[Y*W+X].rgbBlue:=0;P^[Y*W+X].rgbGreen:=0;P^[Y*W+X].rgbRed:=0;P^[Y*W+X].rgbReserved:=Round(A);end;
end;
procedure TRecordingMenuWindow.ShowShadow;
var P,SP:TPoint;Size:TSize;Blend:TBlendFunction;
begin P:=Types.Point(Left-D(24),Top-D(24));SP:=Types.Point(0,0);Size.cx:=Width+D(48);Size.cy:=Height+D(48);Blend.BlendOp:=AC_SRC_OVER;Blend.BlendFlags:=0;Blend.SourceConstantAlpha:=255;Blend.AlphaFormat:=AC_SRC_ALPHA;MenuUpdateLayered(FShadow,0,@P,@Size,FShadowDC,@SP,0,@Blend,2);SetWindowPos(FShadow,Handle,P.X,P.Y,Size.cx,Size.cy,SWP_NOACTIVATE or SWP_SHOWWINDOW);end;
procedure TRecordingMenuWindow.PaintShadow(Target:TCanvas);
var Blend:TBlendFunction;
begin if FShadowBitmap=0 then Exit;Blend.BlendOp:=AC_SRC_OVER;Blend.BlendFlags:=0;Blend.SourceConstantAlpha:=255;Blend.AlphaFormat:=AC_SRC_ALPHA;MenuAlphaBlend(Target.Handle,Left-D(24),Top-D(24),Width+D(48),Height+D(48),FShadowDC,0,0,Width+D(48),Height+D(48),Blend);end;
procedure TRegionPicker.PaintMenuShadow(Target:TCanvas);
begin TRecordingMenuWindow(FCanvasMenu).PaintShadow(Target);end;
constructor TRecordingMenuWindow.CreatePopup;
begin
  inherited CreateNew(nil);BorderStyle:=bsNone;ShowInTaskbar:=stNever;Position:=poDesigned;Scaled:=False;FormStyle:=fsStayOnTop;Color:=$fafafa;DoubleBuffered:=True;KeyPreview:=True;FHot:=-1;
  FShadowDC:=CreateCompatibleDC(0);FShadow:=CreateWindowExW(WS_EX_LAYERED or WS_EX_NOACTIVATE or WS_EX_TRANSPARENT or WS_EX_TOOLWINDOW or WS_EX_TOPMOST,'STATIC',nil,WS_POPUP,0,0,0,0,0,0,HInstance,nil);SetCaptureAffinity(FShadow,$11);FWatch:=TTimer.Create(Self);FWatch.Enabled:=False;FWatch.Interval:=40;FWatch.OnTimer:=@Watch;
end;
destructor TRecordingMenuWindow.Destroy;
begin CloseTree;FChild.Free;if FShadow<>0 then DestroyWindow(FShadow);if FShadowBitmap<>0 then begin SelectObject(FShadowDC,FShadowOld);DeleteObject(FShadowBitmap);end;DeleteDC(FShadowDC);inherited;end;
procedure TRecordingMenuWindow.CreateParams(var Params:TCreateParams);
begin inherited;Params.ExStyle:=Params.ExStyle or WS_EX_TOOLWINDOW;end;
procedure TRecordingMenuWindow.WndProc(var M:TLMessage);
begin if M.Msg=WM_CANCELMODE then CloseAll;inherited WndProc(M);end;
procedure TRecordingMenuWindow.UserInput(Sender:TObject;Msg:Cardinal);
var C:TControl;F:TCustomForm;P:TPoint;
begin
 if not Visible then Exit;
 if(Msg<>LM_LBUTTONDOWN)and(Msg<>LM_RBUTTONDOWN)and(Msg<>LM_MBUTTONDOWN)and(Msg<>LM_NCLBUTTONDOWN)then Exit;
 if Sender is TControl then begin
  C:=TControl(Sender);F:=GetParentForm(C);if(F is TRecordingMenuWindow)then Exit;
  { Win32 reports the HWND header for windowless speed buttons. Resolve its
    actual child so a second click can toggle the existing menu closed. }
  if(F<>nil)and(F.Handle=FOwnerBar)then begin GetCursorPos(P);if OwnerTriggerAt(P)then Exit;end;
  { Trigger clicks are handled by OpenMenu itself, including same-button toggle. }
  if(C is TCaptureIconButton)and(TCaptureIconButton(C).Kind in[17,19,20])and(F<>nil)and(F.Handle=FOwnerBar)then Exit;
  CloseAll;Exit;
 end;
 GetCursorPos(P);if not ContainsPoint(P)then CloseAll;
end;
function TRecordingMenuWindow.D(V:Integer):Integer;begin Result:=MulDiv(V,FDPI,96);end;
function TRecordingMenuWindow.RowHeight(Index:Integer):Integer;
begin if FItems[Index].Caption='-'then Result:=D(7)else Result:=D(27);end;
function TRecordingMenuWindow.RowTop(Index:Integer):Integer;
var I:Integer;
begin Result:=D(5)-FScroll;for I:=0 to Index-1 do Inc(Result,RowHeight(I));end;
function TRecordingMenuWindow.Hit(X,Y:Integer):Integer;
var I:Integer;
begin Result:=-1;if(X<D(4))or(X>=Width-D(4))then Exit;for I:=0 to High(FItems)do if(Y>=RowTop(I))and(Y<RowTop(I)+RowHeight(I))and(FItems[I].Caption<>'-')then Exit(I);end;
procedure TRecordingMenuWindow.OpenAt(Root:TMenuItem;X,Y,LogicalWidth,DPI:Integer;OwnerBar:HWND;Preview:Boolean);
var I,N,H:Integer;Area:TRect;Region:HRGN;
begin
  FRoot:=Root;FDPI:=DPI;FOwnerBar:=OwnerBar;FPreview:=Preview;FHot:=-1;FScroll:=0;SetLength(FItems,0);
  for I:=0 to Root.Count-1 do if Root.Items[I].Visible then begin N:=Length(FItems);SetLength(FItems,N+1);FItems[N]:=Root.Items[I];end;
  H:=D(12);for I:=0 to High(FItems)do Inc(H,RowHeight(I));Area:=WorkAreaAt(Types.Point(X,Y));H:=Min(H,Area.Bottom-Area.Top);
  SetBounds(EnsureRange(X,Area.Left,Area.Right-D(LogicalWidth)),EnsureRange(Y,Area.Top,Area.Bottom-H),D(LogicalWidth),H);
  Region:=CreateRoundRectRgn(0,0,Width+1,Height+1,D(10),D(10));SetWindowRgn(Handle,Region,True);SetCaptureAffinity(Handle,$11);
  FWasDown:=(GetAsyncKeyState(VK_LBUTTON)and $8000)<>0;
  if(FParentPopup=nil)and not FListening then begin Application.AddOnUserInputHandler(@UserInput);FListening:=True;end;
  if not Preview then begin if FParentPopup=nil then Show else begin Visible:=True;ShowWindow(Handle,SW_SHOWNOACTIVATE);end;FWatch.Enabled:=FParentPopup=nil;end;
  BuildShadow;if not Preview then ShowShadow;Invalidate;
end;
procedure TRecordingMenuWindow.CloseTree;
begin FWatch.Enabled:=False;if FListening then begin Application.RemoveOnUserInputHandler(@UserInput);FListening:=False;end;if FChild<>nil then FChild.CloseTree;ShowWindow(FShadow,SW_HIDE);Hide;FRoot:=nil;SetLength(FItems,0);FHot:=-1;end;
procedure TRecordingMenuWindow.CloseAll;
begin if FParentPopup<>nil then FParentPopup.CloseAll else CloseTree;end;
function TRecordingMenuWindow.ContainsPoint(P:TPoint):Boolean;
begin Result:=Visible and PtInRect(BoundsRect,P);if not Result and(FChild<>nil)then Result:=FChild.ContainsPoint(P);end;
function TRecordingMenuWindow.OwnsFocus(Wnd:HWND):Boolean;
begin Result:=Wnd=Handle;if not Result and(FChild<>nil)then Result:=FChild.OwnsFocus(Wnd);end;
function TRecordingMenuWindow.OwnerTriggerAt(P:TPoint):Boolean;
var OwnerControl:TWinControl;C:TControl;
begin
 Result:=False;OwnerControl:=FindControl(FOwnerBar);if OwnerControl=nil then Exit;
 C:=OwnerControl.ControlAtPos(OwnerControl.ScreenToClient(P),False);
 Result:=(C is TCaptureIconButton)and(TCaptureIconButton(C).Kind in[17,19,20]);
end;
procedure TRecordingMenuWindow.Watch(Sender:TObject);
var P:TPoint;DownNow:Boolean;Foreground:HWND;
begin
  GetCursorPos(P);DownNow:=((GetAsyncKeyState(VK_LBUTTON)or GetAsyncKeyState(VK_RBUTTON)or GetAsyncKeyState(VK_MBUTTON))and $8000)<>0;
  Foreground:=GetForegroundWindow;
  if(DownNow and not FWasDown and not ContainsPoint(P)and not OwnerTriggerAt(P))or(not OwnsFocus(Foreground)and(Foreground<>FOwnerBar)and(Foreground<>0))then CloseAll;
  FWasDown:=DownNow;
end;
procedure TRecordingMenuWindow.Select(Index:Integer);
var I:Integer;Item:TMenuItem;
begin
  if FHot=Index then Exit;FHot:=Index;if FChild<>nil then FChild.CloseTree;Invalidate;
  if(Index<0)or not FItems[Index].Enabled then Exit;Item:=FItems[Index];if Item.Count=0 then Exit;
  if FChild=nil then begin FChild:=TRecordingMenuWindow.CreatePopup;FChild.FParentPopup:=Self;end;
  FChild.OpenAt(Item,Left+Width-D(5),Top+RowTop(Index)-D(4),220,FDPI,FOwnerBar,FPreview);
  if FChild.Left<Left+Width-D(10)then FChild.Left:=Max(WorkAreaAt(Types.Point(Left,Top)).Left,Left-FChild.Width+D(5));
end;
procedure TRecordingMenuWindow.MouseMove(Shift:TShiftState;X,Y:Integer);
begin inherited;Select(Hit(X,Y));end;
procedure TRecordingMenuWindow.MouseLeave;
var P:TPoint;
begin inherited;GetCursorPos(P);if(FChild<>nil)and FChild.ContainsPoint(P)then Exit;FHot:=-1;if FChild<>nil then FChild.CloseTree;Invalidate;end;
procedure TRecordingMenuWindow.MouseDown(Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
var Index:Integer;Item:TMenuItem;
begin
  inherited;if Button<>mbLeft then Exit;Index:=Hit(X,Y);if(Index<0)or not FItems[Index].Enabled then Exit;Select(Index);Item:=FItems[Index];if Item.Count>0 then Exit;CloseAll;Item.Click;
end;
procedure TRecordingMenuWindow.KeyDown(var Key:Word;Shift:TShiftState);
var I,Step,N:Integer;Item:TMenuItem;
begin
  if(FChild<>nil)and FChild.Visible and(Key<>VK_LEFT)then begin FChild.KeyDown(Key,Shift);Exit;end;
  case Key of
    VK_ESCAPE:CloseAll;
    VK_LEFT:if FParentPopup<>nil then begin CloseTree;FParentPopup.SetFocus;end;
    VK_RIGHT:if FHot>=0 then begin I:=FHot;FHot:=-1;Select(I);if(FChild<>nil)and FChild.Visible then begin FChild.Select(0);end;end;
    VK_UP,VK_DOWN:begin Step:=1;if Key=VK_UP then Step:=-1;I:=FHot;for N:=0 to High(FItems)do begin I:=(I+Step+Length(FItems))mod Length(FItems);if(FItems[I].Caption<>'-')and FItems[I].Enabled then begin Select(I);Break;end;end;end;
    VK_RETURN:if FHot>=0 then begin Item:=FItems[FHot];if Item.Enabled then if Item.Count>0 then begin I:=FHot;FHot:=-1;Select(I);end else begin CloseAll;Item.Click;end;end;
  end;Key:=0;
end;
function TRecordingMenuWindow.DoMouseWheel(Shift:TShiftState;WheelDelta:Integer;MousePos:TPoint):Boolean;
var Total,I:Integer;
begin Total:=D(10);for I:=0 to High(FItems)do Inc(Total,RowHeight(I));FScroll:=EnsureRange(FScroll-Sign(WheelDelta)*D(27),0,Max(0,Total-Height));if FChild<>nil then FChild.CloseTree;FHot:=-1;Invalidate;Result:=True;end;
procedure TRecordingMenuWindow.Paint;
var I,Y,H,X:Integer;Item:TMenuItem;CaptionText,Small:string;R:TRect;
begin
  Canvas.Brush.Color:=$fafafa;Canvas.FillRect(ClientRect);Canvas.Pen.Color:=$e6dfd9;Canvas.Brush.Style:=bsClear;Canvas.RoundRect(0,0,Width-1,Height-1,D(10),D(10));Canvas.Brush.Style:=bsSolid;Canvas.Font.Name:='Segoe UI';Canvas.Font.Style:=[];Canvas.Font.Quality:=fqAntialiased;Canvas.Font.Height:=-D(13);
  for I:=0 to High(FItems)do begin Y:=RowTop(I);H:=RowHeight(I);if(Y+H<D(4))or(Y>Height-D(4))then Continue;Item:=FItems[I];
    if Item.Caption='-'then begin Canvas.Pen.Color:=$e9e4e0;Canvas.Line(D(9),Y+D(3),Width-D(9),Y+D(3));Continue;end;
    Canvas.Pen.Style:=psClear;Canvas.Brush.Color:=$fafafa;if(I=FHot)and Item.Enabled then Canvas.Brush.Color:=$f4ede8;Canvas.RoundRect(D(5),Y,Width-D(5),Y+H,D(6),D(6));Canvas.Pen.Style:=psSolid;
    CaptionText:=StringReplace(Item.Caption,'&','',[rfReplaceAll]);Small:='';if Item.ShortCut<>0 then Small:=StringReplace(ShortCutToText(Item.ShortCut),'Shift+Ctrl+','Ctrl+Shift+',[rfReplaceAll]);if Item.Count>0 then Small:='›';
    if Item.Checked then if(Item.Tag>=510)and(Item.Tag<=600)then Small:='✓'else CaptionText:='✓ '+CaptionText;
    Canvas.Brush.Style:=bsClear;Canvas.Font.Name:='Microsoft YaHei UI';Canvas.Font.Color:=$433124;if not Item.Enabled then Canvas.Font.Color:=$a8a09a;
    MenuText(Canvas,CaptionText,Types.Rect(D(14),Y,Width-D(14),Y+H),D(13),Canvas.Font.Color,'Microsoft YaHei');MenuText(Canvas,Small,Types.Rect(D(14),Y,Width-D(14),Y+H),D(11),$8b7464,'Segoe UI',True);Canvas.Brush.Style:=bsSolid;
  end;
end;
Procedure TRegionPicker.BuildMenu;
var Sub:TMenuItem;I:Integer;
  function Item(Parent:TMenuItem;const CaptionText:string;CommandId:Integer):TMenuItem;
  begin Result:=TMenuItem.Create(Self);Result.Caption:=CaptionText;Result.Tag:=CommandId;if CommandId>=0 then Result.OnClick:=@MenuClicked;Parent.Add(Result);end;
  procedure Sizes(Root:TMenuItem);
  const W:array[0..10]of Integer=(320,480,480,640,640,848,1024,1280,1920,608,720);H:array[0..10]of Integer=(240,268,360,360,480,480,768,720,1080,1080,1280);
  var J:Integer;
  begin
    Item(Root,Tr('选择录制区域'),10).ShortCut:=EditorShortcutMenuKey(eaFrameReselect);Item(Root,Tr('全屏幕'),30).ShortCut:=EditorShortcutMenuKey(eaFrameFullscreen);Item(Root,'-',-1);
    for J:=0 to 10 do begin Item(Root,Format('%d×%d',[W[J],H[J]]),110+J);if J<9 then Root.Items[Root.Count-1].ShortCut:=EditorShortcutMenuKey(eaFramePreset,J);end;
    Item(Root,Tr('自定义尺寸'),103).ShortCut:=EditorShortcutMenuKey(eaFrameSize);Item(Root,'-',-1);Item(Root,Tr('画面比例 4:3'),131);Item(Root,Tr('画面比例 16:9'),132);
  end;
begin
  FMenu:=TPopupMenu.Create(Self);FMenu.OnPopup:=@PrepareMenu;
  FStartItem:=Item(FMenu.Items,FStartCaption,0);FStartItem.Visible:=False;FStopItem:=Item(FMenu.Items,Tr('停止'),1);FStopItem.Visible:=False;
  Item(FMenu.Items,Tr('绘制模式'),31).ShortCut:=EditorShortcutMenuKey(eaFrameDraw);Item(FMenu.Items,'-',-1);FResizeItem:=Item(FMenu.Items,Tr('选择录制区域'),10);FResizeItem.ShortCut:=EditorShortcutMenuKey(eaFrameReselect);Item(FMenu.Items,Tr('复制到剪贴板'),32).ShortCut:=EditorShortcutMenuKey(eaCopy);Item(FMenu.Items,'-',-1);
  FShowItem:=Item(FMenu.Items,Tr('显示/隐藏'),34);FShowItem.ShortCut:=EditorShortcutMenuKey(eaFrameToolbar);FTopItem:=Item(FMenu.Items,Tr('置顶'),12);FHideItem:=Item(FMenu.Items,Tr('在录制期间隐藏主窗口'),33);
  FDelayItem:=Item(FMenu.Items,Tr('倒数计时器'),-1);Item(FDelayItem,Tr('关闭'),200);for I:=1 to 10 do Item(FDelayItem,IntToStr(I)+Tr(' 秒'),200+I);
  FSizeItem:=Item(FMenu.Items,Tr('尺寸'),-1);Sizes(FSizeItem);Sub:=Item(FMenu.Items,Tr('不透明度'),-1);for I:=10 downto 1 do Item(Sub,IntToStr(I*10)+'%',500+I*10);
  FAdjustItem:=Item(FMenu.Items,Tr('调整'),-1);Item(FAdjustItem,Tr('左移'),400);Item(FAdjustItem,Tr('右移'),401);Item(FAdjustItem,Tr('上移'),402);Item(FAdjustItem,Tr('下移'),403);Item(FAdjustItem,'-',-1);Item(FAdjustItem,Tr('增加宽度'),404);Item(FAdjustItem,Tr('减少宽度'),405);Item(FAdjustItem,Tr('增加高度'),406);Item(FAdjustItem,Tr('减少高度'),407);
  Item(FMenu.Items,'-',-1);if FIsLive then Item(FMenu.Items,Tr('复制直播地址'),20)else Item(FMenu.Items,Tr('打开输出文件夹'),21);Item(FMenu.Items,Tr('输出文件列表'),22);Item(FMenu.Items,'-',-1);Item(FMenu.Items,Tr('关闭录屏框'),24);
  FSizeMenu:=TPopupMenu.Create(Self);FSizeMenu.OnPopup:=@PrepareMenu;Sizes(FSizeMenu.Items);FAlphaMenu:=TPopupMenu.Create(Self);FAlphaMenu.OnPopup:=@PrepareMenu;for I:=10 downto 1 do Item(FAlphaMenu.Items,IntToStr(I*10)+'%',500+I*10);
end;
procedure TRegionPicker.SyncShortcuts;
 procedure Apply(Root:TMenuItem);
 var I:Integer;M:TMenuItem;
 begin
  for I:=0 to Root.Count-1 do begin M:=Root.Items[I];
   case M.Tag of
    31:M.ShortCut:=EditorShortcutMenuKey(eaFrameDraw);34:M.ShortCut:=EditorShortcutMenuKey(eaFrameToolbar);
    10:M.ShortCut:=EditorShortcutMenuKey(eaFrameReselect);32:M.ShortCut:=EditorShortcutMenuKey(eaCopy);
    103:M.ShortCut:=EditorShortcutMenuKey(eaFrameSize);30:M.ShortCut:=EditorShortcutMenuKey(eaFrameFullscreen);
    110..118:M.ShortCut:=EditorShortcutMenuKey(eaFramePreset,M.Tag-110);
    400..403:M.ShortCut:=EditorShortcutMenuKey(eaFrameMove,M.Tag-400);
    404:M.ShortCut:=EditorShortcutMenuKey(eaFrameResize,1);405:M.ShortCut:=EditorShortcutMenuKey(eaFrameResize,0);
    406:M.ShortCut:=EditorShortcutMenuKey(eaFrameResize,3);407:M.ShortCut:=EditorShortcutMenuKey(eaFrameResize,2);
    20:M.Enabled:=FIsLive and(FLiveURL<>'');
   end;
   Apply(M);
  end;
 end;
begin if FMenu<>nil then Apply(FMenu.Items);if FSizeMenu<>nil then Apply(FSizeMenu.Items);end;
Procedure TRegionPicker.PrepareMenu(Sender:TObject);

Var Editable: Boolean;
Procedure Checks(Root:TMenuItem);

Var I: Integer;
  M: TMenuItem;
Begin
  For I:=0 To Root.Count-1 Do
    Begin
      M := Root.Items[I];
      If M.Tag In[200..210]Then M.Checked := (M.Tag-200)=FDelay;
      If (M.Tag>=510)And(M.Tag<=600)Then M.Checked := (M.Tag-500)=FOpacity;
      If M.Tag In[130..132]Then Case M.Tag Of
                                  130: M.Checked := FRatio=0;
                                  131: M.Checked := Abs(FRatio-4/3)<0.001;
                                  132: M.Checked := Abs(FRatio-16/9)<0.001;
        End;
      If (M.Tag In[30,103,110..120,130..132,200..210])Or((M.Tag>=400)And(M.Tag<=407))Then M.Enabled := Editable;
      If M.Count>0 Then Checks(M);
    End;
End;
Begin
  SyncShortcuts;
  Editable := Not FActive And Not FStartRequested And(FCountdown=0);
  FStartItem.Caption := FStartCaption;
  If FActive Then
    Begin
      If FIsLive Then FStartItem.Caption := Tr('停止直播')
      Else If FPaused Then FStartItem.Caption := Tr('继续')
      Else FStartItem.Caption := Tr('暂停');
    End;
  FStartItem.Enabled := (Editable Or FActive)And(Not FActive Or FStopButton.Enabled);
  FStopItem.Enabled := FActive And FStartButton.Enabled;
  FResizeItem.Enabled := Editable;
  FSizeItem.Enabled := Editable;
  FAdjustItem.Enabled := Editable;
  FDelayItem.Enabled := Editable;
  FTopItem.Checked := FormStyle in[fsStayOnTop,fsSystemStayOnTop];
  FTopItem.Enabled := not FIsLive;
  FShowItem.Checked := FHeaderHidden;
  FHideItem.Checked := FHideWorkspace;
  Checks(FMenu.Items);
  Checks(FSizeMenu.Items);
  Checks(FAlphaMenu.Items);
End;
Procedure TRegionPicker.OpenMenu(Sender:TObject);
var P:TPoint;C:TControl;Root:TMenuItem;W:Integer;
begin
  PrepareMenu(Sender);C:=TControl(Sender);P:=C.ClientToScreen(Types.Point(0,C.Height));W:=300;Root:=FMenu.Items;
  if Sender=FPresetButton then Root:=FSizeMenu.Items else if Sender=FAlphaButton then begin Root:=FAlphaMenu.Items;W:=116;end;
  if TRecordingMenuWindow(FCanvasMenu).Visible and(TRecordingMenuWindow(FCanvasMenu).Root=Root)then TRecordingMenuWindow(FCanvasMenu).CloseAll
  else begin TRecordingMenuWindow(FCanvasMenu).CloseAll;TRecordingMenuWindow(FCanvasMenu).OpenAt(Root,P.X,P.Y+D(2),W,FDPI,FHeader.Handle,FOffscreenPreview);end;
end;
procedure TRegionPicker.ContextMenu(Sender:TObject;MousePos:TPoint;var Handled:Boolean);
var P:TPoint;
begin Handled:=True;PrepareMenu(Sender);GetCursorPos(P);TRecordingMenuWindow(FCanvasMenu).OpenAt(FMenu.Items,P.X,P.Y,300,FDPI,FHeader.Handle,FOffscreenPreview);end;
Procedure TRegionPicker.MenuClicked(Sender:TObject);

Const Widths: array[0..10] Of Integer = (320,480,480,640,640,848,1024,1280,1920,608,720);
  Heights: array[0..10] Of Integer = (240,268,360,360,480,480,768,720,1080,1080,1280);

Var CommandId,W,H,Split: Integer;
  R: TRect;
  ValueText: string;
  Editable: Boolean;
Begin
  DismissMenus;
  CommandId := TComponent(Sender).Tag;
  Editable := Not FActive And Not FStartRequested And(FCountdown=0);
  If ((CommandId In[10,30,103,110..120,130..132,200..210])Or((CommandId>=400)And(CommandId<=407)))And Not Editable Then
    Exit;
  Case CommandId Of
    0: Start;
    1: Action(rcStop);
    10: Action(rcReselect);
    11: Action(rcSnapshot);
    12:
        Begin
          if FIsLive then begin EnsureLiveWindowOrder;Exit;end;
          If FormStyle=fsStayOnTop Then
            Begin
              FormStyle := fsNormal;
              FHeader.FormStyle := fsNormal;
            End
          Else
            Begin
              FormStyle := fsStayOnTop;
              FHeader.FormStyle := fsStayOnTop;
            End;
          If FOverlay<>Nil Then
            Begin
              FOverlay.FormStyle := FormStyle;
              FOverlay.Tools.FormStyle := FormStyle;
            End;
          SetRegion(FRegion);
        End;
    20: CopyLiveClicked(Self);
    21: Action(rcOutputFolder);
    22: Action(rcFileList);
    23: Action(rcSettings);
    24: CancelClicked(Self);
    30:
        Begin
          R := Screen.MonitorFromRect(FRegion).BoundsRect;
          SetRegion(R);
        End;
    31: ToggleDraw;
    32: Action(rcCopyRegion);
    33: FHideWorkspace := Not FHideWorkspace;
    34:begin
      if FIsLive then begin
        FHeaderHidden:=not FHeaderHidden;
        if not FHeaderHidden then SetLiveToolbarCollapsed(False);
        EnsureLiveWindowOrder(True);
      end
      else SetRecordToolbarHidden(not FHeaderHidden);
    end;
    103:
         Begin
           ValueText := Format('%dx%d',[FRegion.Right-FRegion.Left,FRegion.Bottom-FRegion.Top]);
           If Not InputQuery(Tr('区域尺寸'),Tr('宽 × 高'),ValueText)Then Exit;
           ValueText := StringReplace(LowerCase(ValueText),'×','x',[rfReplaceAll]);
           Split := Pos('x',ValueText);
           If (Split=0)Or Not TryStrToInt(Trim(Copy(ValueText,1,Split-1)),W)Or Not TryStrToInt(Trim(Copy(ValueText,Split
              +1,100)),H)Or(W<MinimumWidth)Or(H<MinimumHeight)Then
             Begin
               MessageDlg(Tr('请输入不小于 316x126 的尺寸。'),mtError,[mbOK],0);
               Exit;
             End;
           SetRegion(Types.Rect(FRegion.Left,FRegion.Top,FRegion.Left+W,FRegion.Top+H));
         End;
    110..120:
              Begin
                W := Widths[CommandId-110];
                H := Heights[CommandId-110];
                SetRegion(Types.Rect(FRegion.Left,FRegion.Top,FRegion.Left+W,FRegion.Top+H));
              End;
    130: FRatio := 0;
    131,132:
             Begin
               If CommandId=131 Then FRatio := 4/3
               Else FRatio := 16/9;
               W := FRegion.Right-FRegion.Left;
               SetRegion(Types.Rect(FRegion.Left,FRegion.Top,FRegion.Right,FRegion.Top+Round(W/FRatio)));
             End;
    200..210: FDelay := CommandId-200;
    400..407:
              Begin
                R := FRegion;
                Case CommandId Of
                  400: OffsetRect(R,-1,0);
                  401: OffsetRect(R,1,0);
                  402: OffsetRect(R,0,-1);
                  403: OffsetRect(R,0,1);
                  404: Inc(R.Right);
                  405: Dec(R.Right);
                  406: Inc(R.Bottom);
                  407: Dec(R.Bottom);
                End;
                SetRegion(R);
              End;
    510..600:
              Begin
                FOpacity := CommandId-500;FHeaderHidden:=False;
                ApplyOpacity;
              End;
  End;
  SavePreferences;
End;
