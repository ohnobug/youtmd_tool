
Unit WidgetManager;
{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Math,Types,Windows,Forms,Graphics,ExtCtrls,Contnrs,Menus,MultiMon,WidgetModel,WidgetRenderer,
DesktopHost,CompositionRenderer,AlphaWidgetRaster;

Type
  TWidgetManager = Class;
    TDesktopWidget = Class
      Private
        FManager: TWidgetManager;
        FWindow,FHost: HWND;
        FRenderer: TCompositionRenderer;
        FBitmap: TBitmap;
        FAlphaRaster:TAlphaWidgetRaster;
        FWidth,FHeight: Integer;
        FDragging,FAdjusting,FPhysicalDrag:Boolean;
        FDragStart,FOrigin: TPoint;
        FNextFrame: QWord;
        procedure MoveDragTo(const ScreenPoint:TPoint);
        procedure FinishDrag;
        Procedure Attach;
        Procedure CreateNativeWindow;
      Public
        Model: TClockInstance;
        constructor Create(Manager:TWidgetManager;C:TClockInstance);
        destructor Destroy;
        override;
        Procedure Update(Force:Boolean=False);
        Procedure Draw;
    End;
    TWidgetManager = Class
      Private
        FCollection: TClockCollection;
        FWindows: TObjectList;
        FTimer: TTimer;
        FNextHealth: QWord;
        FOnConfigure: TNotifyEvent;
        FSelected: TClockInstance;
        FMenu: TPopupMenu;
        FError: string;
        FHostOverride:HWND;
        FRefreshing,FRefreshPending:Boolean;
        Procedure Tick(Sender:TObject);
        Procedure MenuClick(Sender:TObject);
        Procedure Popup(W:TDesktopWidget);
        function Contains(Model:TClockInstance):Boolean;
      Public
        constructor Create(HostOverride:HWND=0);
        destructor Destroy;
        override;
        Procedure Refresh(Force:Boolean=True);
        Procedure Save;
        Procedure MoveToMonitor(C:TClockInstance;Index,Corner:Integer);
        Procedure Configure(C:TClockInstance);
        procedure RefreshLanguage(SourceLanguage:TAppLanguage);
        Function WindowFor(C:TClockInstance): HWND;
        Procedure Adjust(C:TClockInstance);
        procedure DeleteInstance(C:TClockInstance);
        property Collection: TClockCollection read FCollection;
        property Selected: TClockInstance read FSelected;
        property OnConfigure: TNotifyEvent read FOnConfigure write FOnConfigure;
        property ErrorText: string read FError;
    End;

    Implementation
    uses V16DesktopPreview,I18nUI;
    Function MonitorDPI(M:HMONITOR;Kind:Integer;out X,Y:UINT): HRESULT;
    stdcall;
    external 'shcore.dll' name 'GetDpiForMonitor';
    Function WidgetProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM): LRESULT;
    stdcall;

    Var W: TDesktopWidget;
      P: TPoint;
      R: TRect;
    Begin
      W := TDesktopWidget(GetWindowLongPtr(Wnd,GWLP_USERDATA));
      if(W<>nil)and not W.FManager.Contains(W.Model)then begin
        if Msg=WM_NCDESTROY then begin SetWindowLongPtr(Wnd,GWLP_USERDATA,0);W.FWindow:=0;end;
        Exit(DefWindowProcW(Wnd,Msg,WP,LP));
      end;
      If W<>Nil Then Case Msg Of
                       WM_PAINT:
                                 Begin
                                   ValidateRect(Wnd,Nil);
                                   Exit(0);
                                 End;
                       WM_ERASEBKGND: Exit(1);
                       WM_MOUSEACTIVATE:Exit(MA_NOACTIVATE);
                       WM_NCHITTEST:If W.Model.ClickThrough And Not W.FAdjusting Then Exit(HTTRANSPARENT)Else Exit(HTCLIENT);
                       WM_LBUTTONDOWN:If W.FAdjusting Or(Not W.Model.Locked And Not W.Model.ClickThrough)Then
                         begin
                           P:=Types.Point(SmallInt(Word(PtrUInt(LP)and $FFFF)),SmallInt(Word((PtrUInt(LP)shr 16)and $FFFF)));Windows.ClientToScreen(Wnd,P);W.FDragStart:=P;
                           GetWindowRect(Wnd,R);W.FOrigin:=Types.Point(R.Left,R.Top);W.FDragging:=True;
                           W.FPhysicalDrag:=(GetAsyncKeyState(VK_LBUTTON)and $8000)<>0;SetCapture(Wnd);Exit(0);
                         end;
                       WM_MOUSEMOVE:If W.FDragging Then
                         begin P:=Types.Point(SmallInt(Word(PtrUInt(LP)and $FFFF)),SmallInt(Word((PtrUInt(LP)shr 16)and $FFFF)));Windows.ClientToScreen(Wnd,P);W.MoveDragTo(P);Exit(0);end;
                       WM_LBUTTONUP:If W.FDragging Then
                         begin P:=Types.Point(SmallInt(Word(PtrUInt(LP)and $FFFF)),SmallInt(Word((PtrUInt(LP)shr 16)and $FFFF)));Windows.ClientToScreen(Wnd,P);W.MoveDragTo(P);W.FinishDrag;Exit(0);end;
                       WM_CAPTURECHANGED,WM_CANCELMODE:If W.FDragging Then W.FinishDrag;
                       WM_LBUTTONDBLCLK: If W.Model.TemplateIndex In[14..19]Then
                                           Begin
                                             W.Model.ToggleTimer;
                                             W.FManager.Save;
                                             Exit(0);
                                           End;
                       WM_RBUTTONUP:
                                     Begin
                                       W.FManager.Popup(W);
                                       Exit(0);
                                     End;
                       WM_NCDESTROY:
                                     Begin
                                       SetWindowLongPtr(Wnd,GWLP_USERDATA,0);
                                       W.FWindow := 0;
                                     End;
                       WM_DISPLAYCHANGE,$02E0:
                                               Begin
                                                 if W.FDragging then Exit(0);
                                                 W.FManager.MoveToMonitor(W.Model,W.Model.Monitor,-1);
                                                 W.Update(True);
                                                 Exit(0);
                                               End;
        End;
      Result := DefWindowProcW(Wnd,Msg,WP,LP);
    End;
    procedure TDesktopWidget.MoveDragTo(const ScreenPoint:TPoint);
    var P:TPoint;
    begin
      if not FDragging then Exit;Model.X:=FOrigin.X+ScreenPoint.X-FDragStart.X;Model.Y:=FOrigin.Y+ScreenPoint.Y-FDragStart.Y;
      P:=Types.Point(Model.X,Model.Y);if FHost<>0 then Windows.ScreenToClient(FHost,P);
      SetWindowPos(FWindow,0,P.X,P.Y,0,0,SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
    end;
    procedure TDesktopWidget.FinishDrag;
    var Mon:HMONITOR;R:TRect;I:Integer;
    begin
      if not FDragging then Exit;FDragging:=False;FPhysicalDrag:=False;
      if GetCapture=FWindow then Windows.ReleaseCapture;
      R:=Types.Rect(Model.X,Model.Y,Model.X+FWidth,Model.Y+FHeight);Mon:=MultiMon.MonitorFromRect(@R,MONITOR_DEFAULTTONEAREST);
      for I:=0 to Screen.MonitorCount-1 do if Screen.Monitors[I].Handle=Mon then Model.Monitor:=I;
      FAdjusting:=False;
      try Update(True);FManager.Save;except on E:Exception do FManager.FError:=E.Message;end;
    end;
    constructor TDesktopWidget.Create(Manager:TWidgetManager;C:TClockInstance);
    Begin
      inherited Create;
      FManager := Manager;
      Model := C;
      FBitmap := TBitmap.Create;
      CreateNativeWindow;
      Update(True);
    End;
    Procedure TDesktopWidget.CreateNativeWindow;

    Var WC: TWNDCLASSW;
    Begin
      FillChar(WC,SizeOf(WC),0);
      WC.lpfnWndProc := @WidgetProc;
      WC.hInstance := HInstance;
      WC.lpszClassName := 'OffWorkCountdown.V16.Widget';
      WC.style := CS_DBLCLKS;
      WC.hCursor := LoadCursor(0,IDC_ARROW);
      RegisterClassW(WC);
      FWindow := CreateWindowExW(WS_EX_TOOLWINDOW Or WS_EX_NOACTIVATE Or DesktopCompositionWindowStyle,WC.lpszClassName,PWideChar(UTF8Decode(
                 Model.ID)),WS_POPUP,Model.X,Model.Y,10,10,0,0,HInstance,Nil);
      If FWindow=0 Then RaiseLastOSError;
      SetWindowLongPtr(FWindow,GWLP_USERDATA,PtrInt(Self));
    End;
    destructor TDesktopWidget.Destroy;
    Begin
      FRenderer.Free;
      FAlphaRaster.Free;
      If FWindow<>0 Then
        Begin
          SetWindowLongPtr(FWindow,GWLP_USERDATA,0);
          DestroyWindow(FWindow);
        End;
      FBitmap.Free;
      inherited;
    End;
    Procedure TDesktopWidget.Attach;

    Var E: PtrInt;
      R: HRGN;
    Begin
      if FManager.FHostOverride<>0 then FHost:=FManager.FHostOverride else FHost:=FindWidgetHost(not Model.ClickThrough or FAdjusting);
      If Not EmbedWindow(FWindow,FHost,Model.X,Model.Y,FWidth,FHeight,Model.Opacity,not Model.ClickThrough or FAdjusting,True)Then
        raise Exception.Create(Tr('桌面层暂不可用，请等待 Explorer 恢复'));
      E := GetWindowLongPtr(FWindow,GWL_EXSTYLE);
      If Model.ClickThrough And Not FAdjusting Then E := E Or WS_EX_TRANSPARENT
      Else E := E And Not WS_EX_TRANSPARENT;
      SetWindowLongPtr(FWindow,GWL_EXSTYLE,E);
      If (Model.TemplateIndex=1)Or(Model.TemplateIndex>=24)Or(Model.TemplateIndex=15)Then R :=
                                                                                             CreateEllipticRgn
                                                                                               (3,3,FWidth-3,
                                                                                               FHeight-3)
      Else R := CreateRoundRectRgn(0,0,FWidth,FHeight,12,12);
      SetWindowRgn(FWindow,R,True);
    End;
    Procedure TDesktopWidget.Update(Force:Boolean);

    Var W,H: Integer;
      DX,DY: UINT;
      M: TMonitor;
      ResizeNeeded: Boolean;
    Begin
      If Not IsWindow(FWindow)Then
        Begin
          FreeAndNil(FRenderer);
          CreateNativeWindow;
          Force := True;
        End;
      M := Screen.Monitors[EnsureRange(Model.Monitor,0,Screen.MonitorCount-1)];
      DX := 96;
      DY := 96;
      MonitorDPI(M.Handle,0,DX,DY);
      WidgetDimensions(Model.TemplateIndex,W,H);
      W := Round(W*Model.Scale/100*DX/96);
      H := Round(H*Model.Scale/100*DY/96);
      ResizeNeeded := (W<>FWidth)Or(H<>FHeight);
      FWidth := W;
      FHeight := H;
      If ResizeNeeded Or Force Or(FRenderer=Nil)Or Not IsWindow(FHost)Or(GetParent(FWindow)<>FHost)Then
        Begin
          if FManager.FHostOverride=0 then KeepOnScreen(Model.X,Model.Y,FWidth,FHeight);
          FreeAndNil(FRenderer);
          Attach;
          FBitmap.SetSize(FWidth,FHeight);
          FreeAndNil(FAlphaRaster);
          FAlphaRaster:=TAlphaWidgetRaster.Create(FWidth,FHeight);
          FRenderer := TCompositionRenderer.Create(FWindow,FWidth,FHeight,True);
        End;
      Draw;
      MaintainDesktopOrder(FWindow,FHost,not Model.ClickThrough or FAdjusting);
    End;
    Procedure TDesktopWidget.Draw;
    Begin
      If (FRenderer=Nil)Or Not Model.Enabled Then Exit;
      if FAlphaRaster<>nil then begin
        FAlphaRaster.Render(Model,FManager.Collection.Template(Model.TemplateIndex),UTCNow,FAdjusting,Model.Opacity);
        FRenderer.PresentAlpha(FAlphaRaster.Pixels,FWidth*4);
        Windows.SetProp(FWindow,'OffWorkCountdown.CommittedFrames',THandle(FRenderer.Frames));
        Windows.SetProp(FWindow,'OffWorkCountdown.AlphaSurface',1);
        Exit;
      end;
      RenderWidget(FBitmap.Canvas,Types.Rect(0,0,FWidth,FHeight),Model,FManager.Collection.Template(Model.
                                                                                                 TemplateIndex
      ),UTCNow);
      If FAdjusting Then
        Begin
          FBitmap.Canvas.Brush.Style := bsClear;
          FBitmap.Canvas.Pen.Color := $e97539;
          FBitmap.Canvas.Pen.Width := 3;
          FBitmap.Canvas.Rectangle(2,2,FWidth-2,FHeight-2);
          FBitmap.Canvas.Brush.Style := bsSolid;
        End;
      FRenderer.Present(FBitmap.Canvas.Handle);
      Windows.SetProp(FWindow,'OffWorkCountdown.CommittedFrames',THandle(FRenderer.Frames));
    End;
    constructor TWidgetManager.Create(HostOverride:HWND);

    Const Names: array[0..5] Of string = ('配置此时钟','锁定位置','鼠标穿透','开始 / 暂停',
                                          '复位','删除');

    Var I: Integer;
      MI,DisplaysMenu: TMenuItem;
    Begin
      inherited Create;
      FHostOverride:=HostOverride;
      FCollection := TClockCollection.Create;
      FWindows := TObjectList.Create(True);
      FMenu := TPopupMenu.Create(Nil);
      For I:=0 To High(Names) Do
        Begin
          MI := TMenuItem.Create(FMenu);
          MI.Caption := Tr(Names[I]);
          MI.Tag := I;
          MI.OnClick := @MenuClick;
          FMenu.Items.Add(MI);
        End;
      DisplaysMenu:=TMenuItem.Create(FMenu);DisplaysMenu.Caption:=Tr('移动到显示器');FMenu.Items.Add(DisplaysMenu);
      for I:=0 to Screen.MonitorCount-1 do begin
        MI:=TMenuItem.Create(FMenu);MI.Caption:=Tr('屏 ')+IntToStr(I+1);if Screen.Monitors[I].Primary then MI.Caption:=MI.Caption+Tr(' · 主屏');
        MI.Tag:=1000+I;MI.RadioItem:=True;MI.OnClick:=@MenuClick;DisplaysMenu.Add(MI);
      end;
      FTimer := TTimer.Create(Nil);
      FTimer.Interval := 33;
      FTimer.OnTimer := @Tick;
      Refresh;
    End;
    destructor TWidgetManager.Destroy;
    Begin
      FTimer.Free;
      // Explicit Save still reports failures to its caller. Shutdown cannot
      // redirect a collection or crash unit finalization after a profile move.
      try Save;except on E:Exception do FError:=E.Message;end;
      FWindows.Free;
      FCollection.Free;
      FMenu.Free;
      inherited;
    End;
    Procedure TWidgetManager.Refresh(Force:Boolean);

    Var I,J: Integer;
      Found: Boolean;
      C: TClockInstance;
    Begin
      if FRefreshing then begin FRefreshPending:=True;Exit;end;
      FRefreshing:=True;FRefreshPending:=False;
      try
      FError := '';
      Found := False;
      For I:=0 To FCollection.Count-1 Do
        If FCollection.Item(I)=FSelected Then
          Begin
            Found := True;
            Break;
          End;
      If Not Found Then FSelected := Nil;
      For I:=FWindows.Count-1 Downto 0 Do
        Begin
          Found := False;
          For J:=0 To FCollection.Count-1 Do
            If FCollection.Item(J)=TDesktopWidget(FWindows[I]).Model Then
              Begin
                Found := FCollection.Item(J).Enabled;
                Break;
              End;
          if Found then for J:=0 to I-1 do if TDesktopWidget(FWindows[J]).Model=TDesktopWidget(FWindows[I]).Model then begin Found:=False;Break;end;
          If Not Found Then FWindows.Delete(I);
        End;
      For I:=0 To FCollection.Count-1 Do
        Begin
          C := FCollection.Item(I);
          If Not C.Enabled Then Continue;
          Found := False;
          For J:=0 To FWindows.Count-1 Do
            If TDesktopWidget(FWindows[J]).Model=C Then
              Begin
                Found := True;
                Try
                  TDesktopWidget(FWindows[J]).Update(Force);
                Except
                  on E: Exception Do FError := E.Message;
              End;
          Break;
        End;
      If Not Found Then
        Try
          FWindows.Add(TDesktopWidget.Create(Self,C));
        Except
          on E: Exception Do FError := E.Message;
    End;
  End;
      finally FRefreshing:=False;end;
      if FRefreshPending then Refresh(Force);
End;
Procedure TWidgetManager.Tick(Sender:TObject);

Var I: Integer;
  W: TDesktopWidget;
  Health: Boolean;
  Interval: QWord;
  PointerPosition:TPoint;
Begin
  if FRefreshing then Exit;
  // Rendering must not keep a WM_TIMER continuously pending. In particular,
  // high-DPI supersampling can take longer than one nominal 33ms frame.
  FTimer.Enabled:=False;
  try
  Health := GetTickCount64>=FNextHealth;
  If Health Then
    Begin
      FNextHealth := GetTickCount64+5000;
      Refresh(False);
    End;
  For I:=0 To FWindows.Count-1 Do
    Begin
      W := TDesktopWidget(FWindows[I]);
      // A nonactivating desktop child may lose normal capture outside its
      // visible region. Poll only during a real physical drag so movement and
      // mouse-up still finish correctly across monitor/Explorer boundaries.
      if W.FDragging and W.FPhysicalDrag then begin GetCursorPos(PointerPosition);W.MoveDragTo(PointerPosition);if(GetAsyncKeyState(VK_LBUTTON)and $8000)=0 then W.FinishDrag;end;
      If W.Model.Running And(W.Model.TemplateIndex>=17)And(W.Model.Remaining=0)Then
        Begin
          W.Model.ToggleTimer;
          MessageBeep(MB_ICONINFORMATION);
          Save;
        End;
      If GetTickCount64<W.FNextFrame Then Continue;
      If (W.Model.TemplateIndex In[8,14..19])Then Interval:=33
      Else If W.Model.Seconds Then Interval:=100
      Else Interval:=1000;
      Try
        If Health Then W.Update
        Else W.Draw;
      Except
        on E: Exception Do
              Begin
                FError := E.Message;
                FreeAndNil(W.FRenderer);
              End;
    End;
      W.FNextFrame:=GetTickCount64+Interval;
End;
  finally
    FTimer.Enabled:=True;
  end;
End;
Procedure TWidgetManager.Save;
Begin
  FCollection.Save;
End;
Function TWidgetManager.WindowFor(C:TClockInstance): HWND;

Var I: Integer;
Begin
  Result := 0;
  For I:=0 To FWindows.Count-1 Do
    If TDesktopWidget(FWindows[I]).Model=C Then Exit(TDesktopWidget(FWindows[I]).FWindow);
End;
Procedure TWidgetManager.Adjust(C:TClockInstance);
begin
  if C=nil then Exit;
  // The fullscreen editor owns a draft. Only an explicit save updates the
  // live collection; cancel leaves desktop windows and persisted layout alone.
  if EditClockDesktopLayout(nil,FCollection,C.ID)then begin Save;Refresh;end;
end;
function TWidgetManager.Contains(Model:TClockInstance):Boolean;
var I:Integer;
begin Result:=False;if Model=nil then Exit;for I:=0 to FCollection.Count-1 do if FCollection.Item(I)=Model then Exit(True);end;
procedure TWidgetManager.DeleteInstance(C:TClockInstance);
var I:Integer;
begin
  if not Contains(C)then Exit;
  if FSelected=C then FSelected:=nil;
  // Destroy its window while Model is still valid; do not leave a child
  // window holding a pointer to an instance already freed by the collection.
  for I:=FWindows.Count-1 downto 0 do if TDesktopWidget(FWindows[I]).Model=C then FWindows.Delete(I);
  FCollection.Remove(C);Save;Refresh;
end;
Procedure TWidgetManager.MoveToMonitor(C:TClockInstance;Index,Corner:Integer);

Var R: TRect;
  W,H: Integer;
  DX,DY: UINT;
  M: TMonitor;
Begin
  C.Monitor := EnsureRange(Index,0,Screen.MonitorCount-1);
  M := Screen.Monitors[C.Monitor];
  R := M.WorkareaRect;
  DX := 96;
  DY := 96;
  MonitorDPI(M.Handle,0,DX,DY);
  WidgetDimensions(C.TemplateIndex,W,H);
  W := Round(W*C.Scale/100*DX/96);
  H := Round(H*C.Scale/100*DY/96);
  Case Corner Of
    0:
       Begin
         C.X := R.Left+20;
         C.Y := R.Top+20;
       End;
    1:
       Begin
         C.X := R.Right-W-20;
         C.Y := R.Top+20;
       End;
    2:
       Begin
         C.X := R.Left+20;
         C.Y := R.Bottom-H-20;
       End;
    3:
       Begin
         C.X := R.Right-W-20;
         C.Y := R.Bottom-H-20;
       End;
  End;
  C.X := EnsureRange(C.X,R.Left,Max(R.Left,R.Right-W));
  C.Y := EnsureRange(C.Y,R.Top,Max(R.Top,R.Bottom-H));
End;
Procedure TWidgetManager.Configure(C:TClockInstance);
Begin
  FSelected := C;
  If Assigned(FOnConfigure)Then FOnConfigure(Self);
End;
procedure TWidgetManager.RefreshLanguage(SourceLanguage:TAppLanguage);
begin RelocalizeMenu(FMenu.Items,SourceLanguage);end;
Procedure TWidgetManager.Popup(W:TDesktopWidget);

Var P: TPoint;I:Integer;
Begin
  FSelected := W.Model;
  FMenu.Items[1].Checked := FSelected.Locked;
  FMenu.Items[2].Checked := FSelected.ClickThrough;
  FMenu.Items[3].Visible := FSelected.TemplateIndex In[14..19];
  FMenu.Items[4].Visible := FMenu.Items[3].Visible;
  for I:=0 to FMenu.Items[6].Count-1 do FMenu.Items[6].Items[I].Checked:=I=FSelected.Monitor;
  GetCursorPos(P);
  FMenu.PopUp(P.X,P.Y);
End;
Procedure TWidgetManager.MenuClick(Sender:TObject);
Begin
  If FSelected=Nil Then Exit;
  if TMenuItem(Sender).Tag>=1000 then begin
    MoveToMonitor(FSelected,TMenuItem(Sender).Tag-1000,0);Save;Refresh;Exit;
  end;
  Case TMenuItem(Sender).Tag Of
    0: Configure(FSelected);
    1: FSelected.Locked := Not FSelected.Locked;
    2: FSelected.ClickThrough := Not FSelected.ClickThrough;
    3: FSelected.ToggleTimer;
    4: FSelected.ResetTimer;
    5:begin DeleteInstance(FSelected);Exit;end;
  End;
  Save;
  Refresh;
End;
End.
