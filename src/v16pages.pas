
Unit V16Pages;
{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Math,Types,Windows,Forms,Controls,Graphics,StdCtrls,ExtCtrls,Spin,Dialogs,Clipbrd,
WidgetModel,WidgetRenderer,WidgetManager,CursorThemes,NativeShare,DesktopServices,WorkClock,V16Style,V16ScrollBox,ShareQREncoder,NativeClipboardText,CopyFeedback,NativeErrors,fpjson;

Type
  TNativePage = Class(TPanel)
    Protected
      Function L(Const S:String;X,Y:Integer;P:TWinControl=Nil): TLabel;
      Function E(Const S:String;X,Y,W:Integer;P:TWinControl=Nil): TEdit;
      Function B(Const S:String;X,Y,W:Integer;Handler:TNotifyEvent;P:TWinControl=Nil): TButton;
      Function N(V,Min,Max,X,Y,W:Integer;P:TWinControl=Nil): TSpinEdit;
      Function CB(Const S:String;X,Y:Integer;P:TWinControl=Nil): TCheckBox;
      Function Combo(Const Items:String;X,Y,W:Integer;P:TWinControl=Nil): TComboBox;
    Public constructor Create(AOwner:TComponent);
      override;
  End;
  TSharePage = Class(TNativePage)
    Private FRoot,FURL,FAccessKey: TEdit;
      FAddress: TComboBox;
      FPort: TSpinEdit;
      FUpload,FChatEnabled: TCheckBox;
      FStatus,FQRHint: TLabel;
      FStatusBadge:TV16Card;
      FStart,FBrowse,FCopyRoot,FCopyURL:TButton;
      FQRCode:TPaintBox;FQRData:TShareQR;FQRURL:string;
      FAddressError:TLabel;FAddressDirty,FBindingDirty:Boolean;
      FUpdatingUpload:Boolean;
      procedure UpdateState;
      procedure RefreshQRCode;
      procedure PaintQRCode(Sender:TObject);
      procedure UploadChanged(Sender:TObject);
      procedure UploadLabelClick(Sender:TObject);
      procedure ChatEnabledChanged(Sender:TObject);
      procedure ChatLabelClick(Sender:TObject);
      procedure BindingEdited(Sender:TObject);
      procedure GenerateAccessKey(Sender:TObject);
      procedure ApplyAddress(Sender:TObject);
      procedure AddressEdited(Sender:TObject);
      procedure AddressKeyDown(Sender:TObject;var Key:Word;Shift:TShiftState);
      procedure QRCodeClick(Sender:TObject);
      Procedure Browse(Sender:TObject);
      Procedure Toggle(Sender:TObject);
      Procedure CopyURL(Sender:TObject);
      Procedure CopyRoot(Sender:TObject);
    Public constructor Create(AOwner:TComponent);
      override;
      Procedure Save;
      Procedure AttachFooter(P:TWinControl);
      Procedure SetFooterVisible(Value:Boolean);
  End;
  TCursorPage = Class(TNativePage)
    Private FGrid: TScrollBox;
      FSidebar:TV16ScrollBox;
      FPreviewCard,FStatesCard,FSettingsCard:TV16Card;
      FBackground:TButton;
      FSidebarQueued,FLayoutUpdating:Boolean;
      FRoleGrid: TPanel;
      FRoleImages: array[0..16] Of TImage;
      FPreview: TPaintBox;
      FTheme,FRole: TComboBox;
      FScale,FX,FY: TSpinEdit;
      FEnabled,FAnimated,FDark: TCheckBox;
      FLoading: Boolean;
      FPreviewHandle: HCURSOR;
      FPreviewImage:TPortableNetworkGraphic;FPreviewImagePath:string;FPreviewImageLoads:Integer;
      FFilterTabs:TV16Segments;
      FRoleCards:array[0..16] of TV16Card;
      FCursorSnapshot:TJSONObject;
      procedure QueueSidebarLayout(Sender:TObject);
      procedure LayoutSidebar(Data:PtrInt);
      procedure Snapshot;
      procedure Background(Sender:TObject);
      Procedure ThemeClick(Sender:TObject);
      Procedure Selection(Sender:TObject);
      Procedure PaintPreview(Sender:TObject);
      Procedure Restore(Sender:TObject);
      Procedure Filter(Sender:TObject);
      Procedure RoleClick(Sender:TObject);
    Public constructor Create(AOwner:TComponent);
      override;
      destructor Destroy;
      override;
      Procedure Save;
      Procedure CancelChanges;
      procedure PrepareForDisplay;
      property PreviewImageLoads:Integer read FPreviewImageLoads;
  End;
  TClockPage = Class(TNativePage)
    Private
      FGrid,FConfig: TScrollBox;
      FFilterTabs:TV16Segments;
      FEnabledCount:TLabel;
      FPreviewCard,FAppearance,FZoneCard,FDialCard,FTimeCard:TV16Card;
      FAccentButton,FHandButton:TButton;
      FOpacitySlider,FScaleSlider:TV16Slider;
      FFormat:TComboBox;
      FSnapshot:TJSONArray;FWorking:TClockCollection;FAdjusted:TStringList;
      procedure LoadWorking;
      function LiveInstance(const ID:string):TClockInstance;
      procedure Snapshot;
      procedure LayoutConfig;
      procedure SliderChanged(Sender:TObject);
      function TileModel(TagValue:Integer):TClockInstance;
      function BaseModel(TemplateIndex:Integer):TClockInstance;
    private
      FFilter,FInstances,FMonitor,FTheme,FZone,FFont,FPosition: TComboBox;
      FCities: array[0..3] Of TComboBox;
      FCityCount,FScale,FOpacity,FDuration,FLunch: TSpinEdit;
      FDays: TCheckGroup;
      FName,FStart,FEnd,FLunchAt,FPay,FStartLabel,FEndLabel,FIncome,FCurrency,FTitle: TEdit;
      FEnabled,FLocked,FThrough,FSeconds,FTicks,F24,FNormalSeconds: TCheckBox;
      FPreview: TPaintBox;
      FWork,FWorld,FTimerPanel: TPanel;
      FTimerButton,FTimerReset,FAdjust,FAddButton,FRemoveButton: TButton;
      FSelected: TClockInstance;
      FLoading,FGridRefreshQueued: Boolean;
      FAccent: TColor;
      FHandColor: string;
      FUpdate: TTimer;
      Procedure TilePaint(Sender:TObject);
      Procedure TileClick(Sender:TObject);
      Procedure ToggleTile(Sender:TObject);
      Procedure Filter(Sender:TObject);
      Procedure InstanceChanged(Sender:TObject);
      Procedure PreviewPaint(Sender:TObject);
      Procedure Duplicate(Sender:TObject);
      Procedure Remove(Sender:TObject);
      Procedure Changed(Sender:TObject);
      Procedure ChooseColor(Sender:TObject);
      Procedure TimerAction(Sender:TObject);
      Procedure Tick(Sender:TObject);
      Procedure Adjust(Sender:TObject);
      Procedure BuildGrid;
      Procedure QueueGridRefresh;
      Procedure RefreshGrid(Data:PtrInt);
      Procedure Fill;
      Procedure PopulateInstances;
      Procedure ReadControls(Target:TClockInstance=Nil);
    Public constructor Create(AOwner:TComponent);
      override;
      Procedure Save;
      Procedure SelectInstance(C:TClockInstance);
      Procedure CancelChanges;
      procedure PrepareForDisplay;
      destructor Destroy;override;
  End;

Implementation

Uses ShellAPI,ToolsConfig,V16Storage,V16DesktopPreview,ShareQRDialog,I18nUI;
Procedure ScaleNew(C:TControl);

Var F: TCustomForm;
Begin
  F := GetParentForm(C);
  If (F<>Nil)And(F.PixelsPerInch<>96)Then C.AutoAdjustLayout(lapAutoAdjustForDPI,96,F.PixelsPerInch,1,1);
End;
constructor TNativePage.Create(AOwner:TComponent);
Begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Color := V16Background;
  // Paint the page color directly; themed tab parents otherwise supply a
  // system-gray surface between the cards during normal window painting.
  ParentBackground := False;
  Font.Name := 'Microsoft YaHei UI';
  Font.Height := -13;
End;
Function TNativePage.L(Const S:String;X,Y:Integer;P:TWinControl): TLabel;
var Source:string;
Begin
  Source:=UITranslationSource(S,CurrentLanguage);
  If P=Nil Then P := Self;
  Result := TLabel.Create(Self);
  Result.Parent := P;
  Result.Caption := Tr(S);
  TrackUITranslation(Result,'Caption',Source);
  Result.SetBounds(X,Y,180,20);
  Result.Font.Color := V16Text;
End;
Function TNativePage.E(Const S:String;X,Y,W:Integer;P:TWinControl): TEdit;
Begin
  If P=Nil Then P := Self;
  Result := V16Edit(Self,P,S,X,Y,W);
End;
Function TNativePage.B(Const S:String;X,Y,W:Integer;Handler:TNotifyEvent;P:TWinControl): TButton;
var Source:string;
Begin
  Source:=UITranslationSource(S,CurrentLanguage);
  If P=Nil Then P := Self;
  Result := TV16Button.Create(Self);
  Result.Parent := P;
  Result.Caption := Tr(S);
  TrackUITranslation(Result,'Caption',Source);
  Result.SetBounds(X,Y,W,31);
  Result.OnClick := Handler;
End;
Function TNativePage.N(V,Min,Max,X,Y,W:Integer;P:TWinControl): TSpinEdit;
Begin
  If P=Nil Then P := Self;
  Result:=V16Spin(Self,P,V,Min,Max,X,Y,W);
End;
Function TNativePage.CB(Const S:String;X,Y:Integer;P:TWinControl): TCheckBox;
var Source:string;
Begin
  Source:=UITranslationSource(S,CurrentLanguage);
  If P=Nil Then P := Self;
  Result := TV16CheckBox.Create(Self);
  Result.Parent := P;
  Result.Caption := Tr(S);
  TrackUITranslation(Result,'Caption',Source);
  Result.SetBounds(X,Y,160,24);
End;
Function TNativePage.Combo(Const Items:String;X,Y,W:Integer;P:TWinControl): TComboBox;
var Source:string;
Begin
  Source:=UITranslationSource(Items,CurrentLanguage);
  If P=Nil Then P := Self;
  Result := TV16Combo.Create(Self);
  Result.Parent := P;
  Result.Style := csDropDownList;
  Result.SetBounds(X,Y,W,28);
  Result.Items.Delimiter := '|';
  Result.Items.StrictDelimiter := True;
  Result.Items.DelimitedText := Tr(Items);
  TrackUIStrings(Result,'Items',Source,Result.Items);
  Result.ItemIndex := 0;
End;
constructor TSharePage.Create(AOwner:TComponent);
var C:TShareConfig;Scroll:TV16ScrollBox;Card,Permission:TV16Card;
begin
  inherited;C:=Services.Share.Config;
  Scroll:=TV16ScrollBox.Create(Self);Scroll.Name:='ShareContent';Scroll.Parent:=Self;Scroll.SetBounds(0,0,572,409);Scroll.BorderStyle:=bsNone;Scroll.Color:=V16Background;Scroll.HorzScrollBar.Visible:=False;Scroll.BottomPadding:=6;
  Card:=V16Card(Self,Scroll,Types.Rect(0,0,555,166),Tr('共享设置'));Card.Name:='ShareSettingsCard';
  L(Tr('共享目录'),13,35,Card);FRoot:=E(C.Root,13,58,255,Card);FRoot.Name:='ShareFolder';
  FCopyRoot:=B(Tr('复制'),276,58,64,@CopyRoot,Card);FCopyRoot.Name:='ShareCopyFolder';
  FBrowse:=B(Tr('选择目录'),348,58,76,@Browse,Card);FBrowse.Name:='ShareBrowseFolder';
  with L(Tr('服务端口'),432,35,Card)do begin AutoSize:=False;Width:=110;end;
  FPort:=N(C.Port,1024,65535,432,58,110,Card);FPort.Name:='SharePort';
  Permission:=V16Card(Self,Card,Types.Rect(13,105,271,151));Permission.Name:='ShareUploadPanel';Permission.Color:=V16Background;Permission.Cursor:=crHandPoint;Permission.OnClick:=@UploadLabelClick;
  with L(Tr('允许上传'),12,13,Permission)do begin Name:='ShareUploadLabel';Cursor:=crHandPoint;OnClick:=@UploadLabelClick;end;
  FUpload:=CB('',206,10,Permission);FUpload.Name:='ShareUploadAllowed';FUpload.Width:=38;FUpload.Height:=26;TV16CheckBox(FUpload).SwitchStyle:=True;FUpload.Checked:=C.Upload;FUpload.OnChange:=@UploadChanged;
  Permission:=V16Card(Self,Card,Types.Rect(283,105,542,151));Permission.Name:='ShareChatPanel';Permission.Color:=V16Background;Permission.Cursor:=crHandPoint;Permission.OnClick:=@ChatLabelClick;
  with L(Tr('开启聊天'),12,13,Permission)do begin Name:='ShareChatLabel';Cursor:=crHandPoint;OnClick:=@ChatLabelClick;end;
  FChatEnabled:=CB('',207,10,Permission);FChatEnabled.Name:='ShareChatEnabled';FChatEnabled.Width:=38;FChatEnabled.Height:=26;TV16CheckBox(FChatEnabled).SwitchStyle:=True;FChatEnabled.Checked:=Services.Share.ChatEnabled;FChatEnabled.OnChange:=@ChatEnabledChanged;
  Card:=V16Card(Self,Scroll,Types.Rect(0,174,555,467),Tr('服务状态'));Card.Name:='ShareServiceStatus';
  FStatusBadge:=V16Card(Self,Card,Types.Rect(445,8,542,34));FStatusBadge.Name:='ShareStatusBadge';FStatusBadge.Color:=V16Background;FStatusBadge.Radius:=12;
  FStatus:=L(Tr('● 未运行'),0,3,FStatusBadge);FStatus.Name:='ShareStatusText';FStatus.AutoSize:=False;FStatus.SetBounds(0,3,97,20);FStatus.Font.Height:=-11;FStatus.Alignment:=taCenter;
  L(Tr('监听地址'),13,47,Card);FAddress:=Combo('',13,72,354,Card);FAddress.Name:='ShareListenAddress';FAddress.Style:=csDropDownList;ShareAddresses(FAddress.Items);FAddress.Text:=C.Address;
  L(Tr('访问密钥'),13,112,Card);FAccessKey:=E(C.AccessKey,13,137,252,Card);FAccessKey.Name:='ShareAccessKey';FAccessKey.MaxLength:=64;FAccessKey.Hint:=Tr('留空使用根地址');FAccessKey.ShowHint:=True;FAccessKey.OnChange:=@BindingEdited;FAccessKey.OnKeyDown:=@AddressKeyDown;
  B(Tr('随机生成'),273,137,94,@GenerateAccessKey,Card).Name:='ShareRandomAccessKey';
  L(Tr('访问地址'),13,176,Card);FURL:=E('',13,201,354,Card);FURL.Name:='ShareAccessURL';FURL.OnChange:=@AddressEdited;FURL.OnKeyDown:=@AddressKeyDown;
  FCopyURL:=B(Tr('复制'),295,244,72,@CopyURL,Card);FCopyURL.Name:='ShareCopyAddress';
  FAddressError:=L('',13,244,Card);FAddressError.Name:='ShareAddressError';FAddressError.Caption:='';FAddressError.AutoSize:=False;FAddressError.Width:=270;FAddressError.Height:=36;FAddressError.WordWrap:=True;FAddressError.Font.Height:=-11;FAddressError.Font.Color:=$4545C8;FAddressError.Visible:=False;
  FQRCode:=TPaintBox.Create(Self);FQRCode.Parent:=Card;FQRCode.Name:='ShareQRCode';FQRCode.SetBounds(388,40,154,154);FQRCode.Cursor:=crHandPoint;FQRCode.ShowHint:=True;FQRCode.OnPaint:=@PaintQRCode;FQRCode.OnClick:=@QRCodeClick;
  FQRHint:=L(Tr('手机扫码访问'),388,196,Card);FQRHint.Name:='ShareQRHint';FQRHint.AutoSize:=False;FQRHint.Width:=154;FQRHint.Height:=18;FQRHint.Alignment:=taCenter;FQRHint.Font.Height:=-11;FQRHint.Font.Color:=V16Muted;FQRHint.Cursor:=crHandPoint;FQRHint.OnClick:=@QRCodeClick;
  FAddress.OnChange:=@BindingEdited;FPort.OnChange:=@BindingEdited;
  FStart:=B(Tr('开启服务'),472,0,72,@Toggle);TV16Button(FStart).Primary:=True;
  UpdateState;
end;
procedure TSharePage.UpdateState;
var Active:Boolean;AddressValue:string;
begin
 Active:=Services.Share.Running;FRoot.Enabled:=True;FRoot.ReadOnly:=Active;FBrowse.Enabled:=not Active;FPort.Enabled:=not Active;FUpload.Enabled:=True;FAddress.Enabled:=not Active;
 FUpdatingUpload:=True;try
  FUpload.Checked:=Services.Share.UploadAllowed;FChatEnabled.Checked:=Services.Share.ChatEnabled;
  if not FAddressDirty then begin
   AddressValue:=Services.Share.URL;
   if FBindingDirty then try AddressValue:=ShareAccessURL(Trim(FAddress.Text),FPort.Value,Trim(FAccessKey.Text));except on E:Exception do AddressValue:=FURL.Text;end;
   FURL.Text:=AddressValue;
  end;
 finally FUpdatingUpload:=False;end;
 FStart.Caption:=Tr('开启服务');FStatus.Caption:=Tr('● 未运行');FStatus.Font.Color:=V16Muted;FStatusBadge.Color:=V16Background;FCopyURL.Enabled:=True;FQRCode.Enabled:=True;
 if Active then begin FStart.Caption:=Tr('停止服务');FStatus.Caption:=Tr('● 共享中');FStatus.Font.Color:=$5E8625;FStatusBadge.Color:=$F1F7EC;end;
 FStatusBadge.Invalidate;
 FURL.ReadOnly:=False;
 RefreshQRCode;
end;
procedure TSharePage.RefreshQRCode;
var AddressValue:string;
begin
 // The image always represents the applied endpoint. Editing a URL or a
 // binding is a draft and must never publish, restart or persist a listener.
 AddressValue:=Services.Share.URL;
 if AddressValue<>FQRURL then begin FQRData:=EncodeShareQRCode(AddressValue);FQRURL:=AddressValue;FQRCode.Invalidate;end;
 FQRCode.Hint:=Tr('点击放大二维码')+LineEnding+FQRURL;
 if FAddressDirty or FBindingDirty then FQRHint.Caption:=Tr('二维码为已应用地址')else FQRHint.Caption:=Tr('手机扫码访问');
end;
procedure TSharePage.PaintQRCode(Sender:TObject);
var X,Y,Step,CodeLeft,CodeTop:Integer;C:TCanvas;
begin
 C:=FQRCode.Canvas;C.Brush.Color:=clWhite;C.FillRect(FQRCode.ClientRect);if FQRData.Size=0 then Exit;
 Step:=Min(FQRCode.Width,FQRCode.Height)div(FQRData.Size+8);if Step<1 then Exit;
 CodeLeft:=(FQRCode.Width-(FQRData.Size+8)*Step)div 2+4*Step;CodeTop:=(FQRCode.Height-(FQRData.Size+8)*Step)div 2+4*Step;
 C.Brush.Color:=clBlack;
 for Y:=0 to FQRData.Size-1 do for X:=0 to FQRData.Size-1 do if FQRData.Modules[Y*FQRData.Size+X]<>0 then
  C.FillRect(Types.Rect(CodeLeft+X*Step,CodeTop+Y*Step,CodeLeft+(X+1)*Step,CodeTop+(Y+1)*Step));
end;
procedure TSharePage.QRCodeClick(Sender:TObject);
begin
 if FQRURL<>''then ShowShareQRCode(GetParentForm(Self),FQRURL);
end;
procedure TSharePage.AddressEdited(Sender:TObject);
begin if FUpdatingUpload then Exit;FAddressDirty:=True;FAddressError.Caption:='';FAddressError.Visible:=False;RefreshQRCode;end;
procedure TSharePage.AddressKeyDown(Sender:TObject;var Key:Word;Shift:TShiftState);
begin if(Key=VK_RETURN)and not FURL.ReadOnly then begin Key:=0;ApplyAddress(Sender);end;end;
procedure TSharePage.ApplyAddress(Sender:TObject);
var C:TShareConfig;
begin
 try
  if FBindingDirty and not FAddressDirty then begin
   C:=Services.Share.Config;C.Address:=Trim(FAddress.Text);C.Port:=FPort.Value;C.AccessKey:=Trim(FAccessKey.Text);Services.Share.Configure(C);
  end else Services.Share.SetAccessURL(Trim(FURL.Text));
  FUpdatingUpload:=True;try C:=Services.Share.Config;FAddress.Text:=C.Address;FPort.Value:=C.Port;FAccessKey.Text:=C.AccessKey;finally FUpdatingUpload:=False;end;
  FAddressDirty:=False;FBindingDirty:=False;FAddressError.Caption:='';FAddressError.Visible:=False;UpdateState;
 except on E:Exception do begin FAddressError.Caption:=E.Message;FAddressError.Visible:=True;end;end;
end;
procedure TSharePage.UploadLabelClick(Sender:TObject);
begin FUpload.Checked:=not FUpload.Checked;end;
procedure TSharePage.ChatLabelClick(Sender:TObject);
begin FChatEnabled.Checked:=not FChatEnabled.Checked;end;
procedure TSharePage.ChatEnabledChanged(Sender:TObject);
begin
 if FUpdatingUpload then Exit;
 try Services.Share.SetChatEnabled(FChatEnabled.Checked);UpdateState;
 except on E:Exception do begin UpdateState;MessageDlg(E.Message,mtError,[mbOK],0);end;end;
end;
procedure TSharePage.BindingEdited(Sender:TObject);
begin
 if FUpdatingUpload then Exit;
 FBindingDirty:=True;FAddressDirty:=False;FAddressError.Caption:='';FAddressError.Visible:=False;UpdateState;
end;
procedure TSharePage.GenerateAccessKey(Sender:TObject);
var G:TGUID;Value:string;
begin
 if CreateGUID(G)<>0 then raise Exception.Create(Tr('无法生成访问密钥'));
 Value:=GUIDToString(G);Value:=StringReplace(StringReplace(StringReplace(Value,'{','',[rfReplaceAll]),'}','',[rfReplaceAll]),'-','',[rfReplaceAll]);
 FAccessKey.Text:=LowerCase(Value);
end;
procedure TSharePage.UploadChanged(Sender:TObject);
begin
 if FUpdatingUpload then Exit;
 try Services.Share.SetUploadAllowed(FUpload.Checked);UpdateState;
 except on E:Exception do begin UpdateState;MessageDlg(E.Message,mtError,[mbOK],0);end;end;
end;
procedure TSharePage.SetFooterVisible(Value:Boolean);
begin FStart.Visible:=Value;end;
procedure TSharePage.AttachFooter(P:TWinControl);
begin FStart.Parent:=P;FStart.SetBounds(510,9,72,31);end;
Procedure TSharePage.Browse(Sender:TObject);

Var P: string;
Begin
  if Services.Share.Running then Exit;
  P := FRoot.Text;
  If SelectDirectory(Tr('共享文件夹'),'',P)Then FRoot.Text := P;
End;
Procedure TSharePage.Save;

Var C: TShareConfig;
Begin
  if FAddressDirty or FBindingDirty then begin ApplyAddress(nil);if FAddressDirty or FBindingDirty then raise Exception.Create(FAddressError.Caption);end;
  C:=Services.Share.Config;C.Root := Trim(FRoot.Text);
  C.Upload := FUpload.Checked;
  C.Enabled := Services.Share.Running;
  Services.Share.Configure(C);
  UpdateState;
End;
Procedure TSharePage.Toggle(Sender:TObject);

Var C: TShareConfig;
Begin
  Try
    If Services.Share.Running Then
      Begin
        // Stopping must remain available even while an address edit is invalid.
        C:=Services.Share.Config;C.Enabled:=False;C.Upload:=FUpload.Checked;
        Services.Share.Stop;
        Services.Share.Configure(C);
        FStart.Caption := Tr('开启服务');
        FStatus.Caption := Tr('● 未运行');
      End
    Else
      Begin
        if FAddressDirty or FBindingDirty then begin ApplyAddress(nil);if FAddressDirty or FBindingDirty then Exit;end;
        C:=Services.Share.Config;C.Root := Trim(FRoot.Text);
        C.Upload := FUpload.Checked;
        C.Enabled := True;
        Services.Share.Start(C);
        FStart.Caption := Tr('停止服务');
        FStatus.Caption := Tr('● 共享中');
      End;
    UpdateState;
  Except
    on E: Exception Do begin UpdateState;MessageDlg(E.Message,mtError,[mbOK],0);end;
End;
End;
Procedure TSharePage.CopyRoot(Sender:TObject);
Begin
  try WriteClipboardText(GetParentForm(Self).Handle,FRoot.Text);ShowCopyFeedback(FCopyRoot,True);
  except on E:Exception do ShowCopyFeedback(FCopyRoot,False,NativeExceptionMessage(E));end;
End;
Procedure TSharePage.CopyURL(Sender:TObject);
Begin
  if FAddressDirty or FBindingDirty then begin ApplyAddress(nil);if FAddressDirty or FBindingDirty then Exit;end;
  try WriteClipboardText(GetParentForm(Self).Handle,Services.Share.URL);FAddressError.Caption:='';FAddressError.Visible:=False;ShowCopyFeedback(Self,True);
  except on E:Exception do begin FAddressError.Caption:=Tr('复制失败，请重试：')+NativeExceptionMessage(E);FAddressError.Visible:=True;ShowCopyFeedback(Self,False,NativeExceptionMessage(E));end;end;
End;
constructor TCursorPage.Create(AOwner:TComponent);
var I:Integer;Scroll:TScrollBox;Card:TV16Card;RoleName:TLabel;
begin
  inherited;
  FTheme:=Combo(Tr('全部|萌宠|甜美自然|像素与个性'),0,0,170);FTheme.Visible:=False;
  FFilterTabs:=TV16Segments.Create(Self);FFilterTabs.Parent:=Self;FFilterTabs.SetBounds(0,0,359,31);FFilterTabs.Items.Assign(FTheme.Items);FFilterTabs.Filled:=True;FFilterTabs.OnChange:=@Filter;
  FGrid:=TV16ScrollBox.Create(Self);FGrid.Parent:=Self;FGrid.SetBounds(0,39,359,363);FGrid.BorderStyle:=bsNone;FGrid.Color:=V16Background;FGrid.HorzScrollBar.Visible:=False;
  FSidebar:=TV16ScrollBox.Create(Self);Scroll:=FSidebar;Scroll.Parent:=Self;Scroll.SetBounds(367,39,205,363);Scroll.BorderStyle:=bsNone;Scroll.Color:=V16Background;Scroll.HorzScrollBar.Visible:=False;
  Card:=V16Card(Self,Scroll,Types.Rect(0,0,173,141),'');FPreviewCard:=Card;with L(Tr('实时体验'),9,9,Card)do Font.Style:=[fsBold];
  FBackground:=B(Tr('换背景'),126,9,40,@Background,Card);with FBackground do begin Height:=20;Font.Height:=-10;end;
  FPreview:=TPaintBox.Create(Self);FPreview.Parent:=Card;FPreview.SetBounds(9,32,155,100);FPreview.OnPaint:=@PaintPreview;
  FDark:=CB('',0,0,Card);FDark.Visible:=False;
  FRole:=Combo(Tr('正常选择|帮助选择|后台运行|忙碌等待|精确选择|文本选择|手写|不可用|垂直调整|水平调整|对角调整Ⅰ|对角调整Ⅱ|移动|候选选择|链接选择|位置选择|人员选择'),0,0,120,Scroll);FRole.Visible:=False;
  Card:=V16Card(Self,Scroll,Types.Rect(0,149,173,517),'');FStatesCard:=Card;with L(Tr('光标状态 · 17种'),9,9,Card)do Font.Style:=[fsBold];
  FRoleGrid:=TPanel.Create(Self);FRoleGrid.Parent:=Card;FRoleGrid.SetBounds(9,32,155,327);FRoleGrid.BevelOuter:=bvNone;FRoleGrid.Color:=clWhite;
  for I:=0 to 16 do begin
    FRoleCards[I]:=TV16Card.Create(Self);FRoleCards[I].Parent:=FRoleGrid;FRoleCards[I].SetBounds((I mod 3)*53,(I div 3)*55,50,52);FRoleCards[I].Tag:=I;FRoleCards[I].OnClick:=@RoleClick;
    FRoleImages[I]:=TImage.Create(Self);with FRoleImages[I]do begin Parent:=FRoleCards[I];SetBounds(9,3,32,32);Stretch:=True;Proportional:=True;Tag:=I;OnClick:=@RoleClick;Picture.LoadFromFile(Services.Cursors.ImagePath(Services.Cursors.Selected,I));end;
    RoleName:=L(FRole.Items[I],0,36,FRoleCards[I]);RoleName.Font.Height:=-9;RoleName.AutoSize:=False;RoleName.Width:=50;RoleName.Alignment:=taCenter;RoleName.Tag:=I;RoleName.OnClick:=@RoleClick;
  end;
  Card:=V16Card(Self,Scroll,Types.Rect(0,525,173,770),'');FSettingsCard:=Card;with L(Tr('鼠标设置'),9,9,Card)do Font.Style:=[fsBold];
  L(Tr('启用自定义'),9,39,Card);FEnabled:=CB('',149,36,Card);FEnabled.Width:=16;FEnabled.Checked:=Services.Cursors.Enabled;
  L(Tr('大小 %'),9,72,Card);FScale:=N(Services.Cursors.Scale,75,150,91,66,73,Card);FScale.OnChange:=@Selection;
  FAnimated:=CB(Tr('等待动画'),9,108,Card);FAnimated.Checked:=Services.Cursors.Animated;FAnimated.OnChange:=@Selection;
  B(Tr('恢复默认'),9,145,72,@Restore,Card);
  L(Tr('热点 X / Y'),9,185,Card);FX:=N(2,0,39,9,208,69,Card);FY:=N(2,0,39,88,208,76,Card);FX.OnChange:=@Selection;FY.OnChange:=@Selection;
  Snapshot;Filter(nil);OnResize:=@QueueSidebarLayout;FSidebar.OnResize:=@QueueSidebarLayout;QueueSidebarLayout(nil);
end;
procedure TCursorPage.QueueSidebarLayout(Sender:TObject);
begin
 if FSidebarQueued or FLayoutUpdating or(FSettingsCard=nil)or(csDestroying in ComponentState)then Exit;
 FSidebarQueued:=True;Application.QueueAsyncCall(@LayoutSidebar,0);
end;
procedure TCursorPage.LayoutSidebar(Data:PtrInt);
var Form:TCustomForm;PPI,W,I,J,Col,CellLeft,CellRight:Integer;C:TControl;
 function D(Value:Integer):Integer;begin Result:=MulDiv(Value,PPI,96);end;
 procedure Number(Edit:TSpinEdit;X,Y,Width:Integer);
 begin Edit.Parent.SetBounds(X,Y,Width,D(31));Edit.SetBounds(D(8),D(5),Max(1,Width-D(16)),D(21));end;
begin
 if(Data=0)and not FSidebarQueued then Exit;
 FSidebarQueued:=False;if FLayoutUpdating or(csDestroying in ComponentState)then Exit;
 Form:=GetParentForm(Self);PPI:=96;if Form<>nil then PPI:=Form.PixelsPerInch;
 FLayoutUpdating:=True;
 try
  // Use the actual viewport after the native scrollbar has claimed its space;
  // a second hard-coded scrollbar allowance created the empty right gutter.
  FSidebar.SetBounds(D(367),D(39),Max(D(205),ClientWidth-D(367)),D(363));
  W:=Max(D(160),FSidebar.ClientWidth-D(8));
  FPreviewCard.Width:=W;FStatesCard.Width:=W;FSettingsCard.Width:=W;
  FBackground.SetBounds(W-D(49),D(9),D(40),D(20));FPreview.SetBounds(D(9),D(32),W-D(18),D(100));
  FRoleGrid.SetBounds(D(9),D(32),W-D(18),D(327));
  for I:=0 to 16 do begin
   Col:=I mod 3;CellLeft:=Col*(FRoleGrid.Width+D(4))div 3;CellRight:=(Col+1)*(FRoleGrid.Width+D(4))div 3-D(4);
   FRoleCards[I].SetBounds(CellLeft,D((I div 3)*55),CellRight-CellLeft,D(52));
   FRoleImages[I].SetBounds((CellRight-CellLeft-D(32))div 2,D(3),D(32),D(32));
   for J:=0 to FRoleCards[I].ControlCount-1 do begin C:=FRoleCards[I].Controls[J];if C is TLabel then C.SetBounds(0,D(36),CellRight-CellLeft,D(13));end;
  end;
  FEnabled.SetBounds(W-D(25),D(36),D(16),D(24));
  Number(FScale,W-D(82),D(66),D(73));
  CellLeft:=(W-D(28))div 2;Number(FX,D(9),D(208),CellLeft);Number(FY,D(19)+CellLeft,D(208),W-D(28)-CellLeft);
 finally FLayoutUpdating:=False;end;
 LocalizeUI(Self);
end;
procedure TCursorPage.PrepareForDisplay;
begin LayoutSidebar(1);end;
procedure TCursorPage.Snapshot;
var I,X,Y:Integer;
begin
  FreeAndNil(FCursorSnapshot);FCursorSnapshot:=TJSONObject.Create;FCursorSnapshot.Add('selected',Services.Cursors.Selected);FCursorSnapshot.Add('scale',Services.Cursors.Scale);FCursorSnapshot.Add('animated',Services.Cursors.Animated);FCursorSnapshot.Add('enabled',FEnabled.Checked);
  for I:=0 to 16 do begin Services.Cursors.GetHotspot(I,X,Y);FCursorSnapshot.Add('x'+IntToStr(I),X);FCursorSnapshot.Add('y'+IntToStr(I),Y);end;
end;
procedure TCursorPage.CancelChanges;
var I:Integer;
begin
  if FCursorSnapshot=nil then Exit;Services.Cursors.SelectTheme(FCursorSnapshot.Get('selected',0));Services.Cursors.Scale:=FCursorSnapshot.Get('scale',100);Services.Cursors.Animated:=FCursorSnapshot.Get('animated',True);
  for I:=0 to 16 do Services.Cursors.SetHotspot(I,FCursorSnapshot.Get('x'+IntToStr(I),2),FCursorSnapshot.Get('y'+IntToStr(I),2));
  FLoading:=True;FEnabled.Checked:=FCursorSnapshot.Get('enabled',False);FScale.Value:=Services.Cursors.Scale;FAnimated.Checked:=Services.Cursors.Animated;FLoading:=False;
  for I:=0 to 16 do FRoleImages[I].Picture.LoadFromFile(Services.Cursors.ImagePath(Services.Cursors.Selected,I));Selection(FRole);
  for I:=0 to FGrid.ControlCount-1 do if FGrid.Controls[I]is TV16Card then begin TV16Card(FGrid.Controls[I]).Selected:=FGrid.Controls[I].Tag=Services.Cursors.Selected;FGrid.Controls[I].Invalidate;end;
end;
procedure TCursorPage.Background(Sender:TObject);
begin FDark.Checked:=not FDark.Checked;FPreview.Invalidate;end;
Procedure TCursorPage.Filter(Sender:TObject);

Var I,J: Integer;
  Tile: TPanel;
  Img: TImage;
  Category: Integer;
Begin
  FTheme.ItemIndex:=FFilterTabs.ItemIndex;
  While FGrid.ControlCount>0 Do
    FGrid.Controls[0].Free;
  J := 0;
  For I:=0 To Services.Cursors.Count-1 Do
    Begin
      Category := 3;
      If Services.Cursors.Theme(I).ID<10 Then Category := 1
      Else If Services.Cursors.Theme(I).ID<18 Then Category := 2;
      If (FTheme.ItemIndex>0)And(FTheme.ItemIndex<>Category)Then Continue;
      Tile := TV16Card.Create(Self);
      Tile.Parent := FGrid;
      Tile.SetBounds((J Mod 3)*116,(J Div 3)*87,111,82);
      TV16Card(Tile).Selected:=I=Services.Cursors.Selected;
      Tile.BevelOuter := bvNone;
      Tile.Color := clWhite;
      Tile.Tag := I;
      Tile.OnClick := @ThemeClick;
      Img := TImage.Create(Self);
      Img.Parent := Tile;
      Img.SetBounds(28,5,55,55);
      Img.Stretch := True;
      Img.Proportional := True;
      Img.Picture.LoadFromFile(Services.Cursors.ImagePath(I,0));
      Img.Tag := I;
      Img.OnClick := @ThemeClick;
      With L(Services.Cursors.Theme(I).Name,0,62,Tile) Do
        Begin
          Font.Height:=-11;AutoSize:=False;Width:=111;Alignment:=taCenter;
          Tag := I;
          OnClick := @ThemeClick;
        End;
      ScaleNew(Tile);
      Inc(J);
    End;
  Selection(FRole);
  LocalizeUI(FGrid);
End;
Procedure TCursorPage.ThemeClick(Sender:TObject);

Var I: Integer;
Begin
  if Services.Cursors.Selected<>TControl(Sender).Tag then Services.Cursors.SelectTheme(TControl(Sender).Tag);
  FEnabled.Checked:=True;
  For I:=0 To 16 Do
    FRoleImages[I].Picture.LoadFromFile(Services.Cursors.ImagePath(Services.Cursors.Selected,I));
  Selection(FRole);
  for I:=0 to FGrid.ControlCount-1 do if FGrid.Controls[I]is TV16Card then begin TV16Card(FGrid.Controls[I]).Selected:=FGrid.Controls[I].Tag=Services.Cursors.Selected;FGrid.Controls[I].Invalidate;end;
  FPreview.Invalidate;
End;
Procedure TCursorPage.RoleClick(Sender:TObject);
Begin
  FRole.ItemIndex := TControl(Sender).Tag;
  Selection(FRole);
End;
destructor TCursorPage.Destroy;
Begin
  Application.RemoveAsyncCalls(Self);
  FPreview.Cursor := crDefault;
  Screen.Cursors[1001] := 0;
  If FPreviewHandle<>0 Then DestroyCursor(FPreviewHandle);
  FCursorSnapshot.Free;
  FPreviewImage.Free;
  inherited;
End;
Procedure TCursorPage.Selection(Sender:TObject);

Var X,Y,I: Integer;
  Old: HCURSOR;
Begin
  If FLoading Then Exit;
  FLoading := True;
  Try
    if(Sender=FScale)or(Sender=FAnimated)or(Sender=FX)or(Sender=FY)then FEnabled.Checked:=True;
    If Sender=FRole Then
      Begin
        Services.Cursors.GetHotspot(FRole.ItemIndex,X,Y);
        FX.Value := X;
        FY.Value := Y;
      End
    Else If (Sender=FX)Or(Sender=FY)Then Services.Cursors.SetHotspot(FRole.ItemIndex,FX.Value,FY.Value);
    Services.Cursors.Scale := FScale.Value;
    Services.Cursors.Animated:=FAnimated.Checked;
    Old := FPreviewHandle;
    FPreviewHandle := Services.Cursors.PreviewCursor(FRole.ItemIndex);
    Screen.Cursors[1001] := FPreviewHandle;
    FPreview.Cursor := 1001;
    If Old<>0 Then DestroyCursor(Old);
  Finally
    FLoading := False;
End;
for I:=0 to 16 do begin FRoleCards[I].Selected:=I=FRole.ItemIndex;FRoleCards[I].Invalidate;end;
FPreview.Invalidate;
End;
Procedure TCursorPage.PaintPreview(Sender:TObject);
var C:TCanvas;R:TRect;DPI:Integer;Form:TCustomForm;Path:string;
  function D(N:Integer):Integer;begin Result:=MulDiv(N,DPI,96);end;
begin
  Form:=GetParentForm(Self);DPI:=96;if Form<>nil then DPI:=Form.PixelsPerInch;
  C:=FPreview.Canvas;C.Brush.Color:=$F7F1ED;if FDark.Checked then C.Brush.Color:=$473225;C.Pen.Style:=psClear;C.RoundRect(0,0,FPreview.Width,FPreview.Height,D(10),D(10));C.Pen.Style:=psSolid;
  Path:=Services.Cursors.ImagePath(Services.Cursors.Selected,FRole.ItemIndex);
  if(FPreviewImage=nil)or not SameText(Path,FPreviewImagePath)then begin
    if FPreviewImage=nil then FPreviewImage:=TPortableNetworkGraphic.Create;
    FPreviewImage.LoadFromFile(Path);FPreviewImagePath:=Path;Inc(FPreviewImageLoads);
  end;
  R:=Types.Rect((FPreview.Width-D(55))div 2,D(10),(FPreview.Width+D(55))div 2,D(65));C.StretchDraw(R,FPreviewImage);
  C.Font.Assign(Font);C.Font.Height:=-D(10);C.Font.Color:=$806C55;if FDark.Checked then C.Font.Color:=clWhite;R:=Types.Rect(0,D(75),FPreview.Width,D(95));V16TextOut(C,FRole.Items[FRole.ItemIndex]+Tr(' · 移入体验'),R,DT_CENTER or DT_VCENTER or DT_SINGLELINE);
end;
Procedure TCursorPage.Restore(Sender:TObject);
Begin
  FEnabled.Checked := False;
End;
Procedure TCursorPage.Save;
Begin
  Services.Cursors.Scale := FScale.Value;
  Services.Cursors.Animated := FAnimated.Checked;
  If FEnabled.Checked Then Services.Cursors.Apply
  Else
    Begin
      Services.Cursors.Restore;
      Services.Cursors.Save;
    End;
  Snapshot;
End;
constructor TClockPage.Create(AOwner:TComponent);
var I:Integer;S:string;P:TV16Card;
  function C(const Title:string;H:Integer):TV16Card;
  begin Result:=V16Card(Self,FConfig,Types.Rect(0,0,185,H),'');with L(Title,8,8,Result)do Font.Style:=[fsBold];end;
  procedure Row(P:TWinControl;const Title:string;Y:Integer);
  begin with L(Title,8,Y+7,P)do Font.Height:=-12;if Y>34 then V16Rule(Self,P,Y-1,185);end;
begin
  inherited;FLoading:=True;FAdjusted:=TStringList.Create;LoadWorking;
  FFilter:=Combo(Tr('已启用|全部|圆盘时钟|普通时钟|下班倒计时|计时工具|多国时钟'),0,0,558);FFilter.Visible:=False;FFilter.ItemIndex:=2;
  FFilterTabs:=TV16Segments.Create(Self);FFilterTabs.Parent:=Self;FFilterTabs.SetBounds(0,0,572,27);FFilterTabs.Font.Height:=-11;FFilterTabs.Items.Assign(FFilter.Items);FFilterTabs.ItemIndex:=2;FFilterTabs.OnChange:=@Filter;
  FEnabledCount:=L('',0,39);FEnabledCount.Font.Height:=-11;
  FAdjust:=B(Tr('调整桌面位置'),236,34,112,@Adjust);FAdjust.Height:=25;FAdjust.Font.Height:=-11;
  FGrid:=TV16ScrollBox.Create(Self);FGrid.Parent:=Self;FGrid.SetBounds(0,64,365,338);FGrid.BorderStyle:=bsNone;FGrid.Color:=V16Background;FGrid.HorzScrollBar.Visible:=False;
  FConfig:=TV16ScrollBox.Create(Self);FConfig.Parent:=Self;FConfig.SetBounds(370,34,202,368);FConfig.BorderStyle:=bsNone;FConfig.Color:=V16Background;FConfig.HorzScrollBar.Visible:=False;
  FInstances:=Combo('',0,0,160,FConfig);FInstances.Visible:=False;FInstances.OnChange:=@InstanceChanged;
  FPreviewCard:=C('',198);FPreview:=TPaintBox.Create(Self);FPreview.Parent:=FPreviewCard;FPreview.SetBounds(8,32,169,158);FPreview.OnPaint:=@PreviewPaint;
  FTimerButton:=B(Tr('开始'),8,160,82,@TimerAction,FPreviewCard);FTimerReset:=B(Tr('复位'),96,160,81,@TimerAction,FPreviewCard);FTimerReset.Tag:=1;
  FAppearance:=C(Tr('桌面与外观'),407);
  Row(FAppearance,Tr('启用嵌入'),32);FEnabled:=CB('',162,36,FAppearance);FEnabled.Width:=16;FEnabled.OnChange:=@Changed;
  Row(FAppearance,Tr('位置锁定'),64);FLocked:=CB('',162,68,FAppearance);FLocked.Width:=16;FLocked.OnChange:=@Changed;
  Row(FAppearance,Tr('鼠标穿透'),96);FThrough:=CB('',162,100,FAppearance);FThrough.Width:=16;FThrough.OnChange:=@Changed;
  S:=Tr('主显示器');for I:=1 to Screen.MonitorCount-1 do S:=S+Tr('|显示器 ')+IntToStr(I+1);
  Row(FAppearance,Tr('显示器'),128);FMonitor:=Combo(S,91,134,86,FAppearance);FMonitor.OnChange:=@Changed;
  Row(FAppearance,Tr('位置'),169);FPosition:=Combo(Tr('自由拖动|左上角|右上角|左下角|右下角'),91,175,86,FAppearance);FPosition.OnChange:=@Changed;
  Row(FAppearance,Tr('主题'),210);FTheme:=Combo(Tr('样式默认|浅色|深色'),91,216,86,FAppearance);FTheme.OnChange:=@Changed;
  Row(FAppearance,Tr('强调色'),251);FAccentButton:=B('',91,257,86,@ChooseColor,FAppearance);FAccentButton.Height:=25;TV16Button(FAccentButton).Swatch:=True;
  Row(FAppearance,Tr('透明度'),289);FOpacity:=N(100,20,100,0,0,50,FAppearance);FOpacity.Parent.Visible:=False;FOpacitySlider:=TV16Slider.Create(Self);FOpacitySlider.Parent:=FAppearance;FOpacitySlider.SetBounds(89,295,88,18);FOpacitySlider.Min:=20;FOpacitySlider.Max:=100;FOpacitySlider.OnChange:=@SliderChanged;
  Row(FAppearance,Tr('缩放'),324);FScale:=N(100,60,200,0,0,50,FAppearance);FScale.Parent.Visible:=False;FScaleSlider:=TV16Slider.Create(Self);FScaleSlider.Parent:=FAppearance;FScaleSlider.SetBounds(89,330,88,18);FScaleSlider.Min:=60;FScaleSlider.Max:=200;FScaleSlider.OnChange:=@SliderChanged;
  Row(FAppearance,Tr('字体'),359);FFont:=Combo('Segoe UI|Microsoft YaHei UI|Consolas|Arial',91,365,86,FAppearance);FFont.OnChange:=@Changed;
  FAddButton:=B(Tr('添加同款时钟'),0,0,98,@Duplicate,FConfig);FRemoveButton:=B(Tr('删除实例'),105,0,80,@Remove,FConfig);
  S:='';for I:=0 to High(ZoneNames)do begin if I>0 then S:=S+'|';S:=S+ZoneNames[I];end;
  FZoneCard:=C(Tr('时区'),80);Row(FZoneCard,Tr('城市'),32);FZone:=Combo(S,91,38,86,FZoneCard);FZone.OnChange:=@Changed;
  FDialCard:=C(Tr('表盘设置'),172);Row(FDialCard,Tr('显示刻度'),32);FTicks:=CB('',162,36,FDialCard);FTicks.Width:=16;FTicks.OnChange:=@Changed;
  Row(FDialCard,Tr('显示秒针'),64);FSeconds:=CB('',162,68,FDialCard);FSeconds.Width:=16;FSeconds.OnChange:=@Changed;
  Row(FDialCard,Tr('指针颜色'),96);FHandButton:=B('',91,102,86,@ChooseColor,FDialCard);FHandButton.Tag:=1;FHandButton.Height:=25;TV16Button(FHandButton).Swatch:=True;
  B(Tr('恢复默认指针色'),8,133,111,@ChooseColor,FDialCard).Tag:=2;
  FTimeCard:=C(Tr('时间格式'),112);Row(FTimeCard,Tr('时间制'),32);FFormat:=Combo(Tr('24 小时制|12 小时制'),91,38,86,FTimeCard);FFormat.OnChange:=@Changed;Row(FTimeCard,Tr('显示秒数'),73);FNormalSeconds:=CB('',162,77,FTimeCard);FNormalSeconds.Width:=16;FNormalSeconds.OnChange:=@Changed;
  F24:=CB('',0,0,FTimeCard);F24.Visible:=False;
  FTimerPanel:=C(Tr('计时设置'),80);L(Tr('分钟'),8,39,FTimerPanel);FDuration:=N(25,1,10080,91,34,86,FTimerPanel);
  FWorld:=C(Tr('城市设置'),204);FCityCount:=N(2,2,4,0,0,50,FWorld);FCityCount.Parent.Visible:=False;
  for I:=0 to 3 do begin L(Tr('城市 ')+IntToStr(I+1),8,39+I*41,FWorld);FCities[I]:=Combo(S,91,34+I*41,86,FWorld);FCities[I].OnChange:=@Changed;end;
  FWork:=C(Tr('工作与收入'),594);L(Tr('开始时间'),8,39,FWork);FStart:=E('09:00',91,32,86,FWork);L(Tr('结束时间'),8,80,FWork);FEnd:=E('18:00',91,73,86,FWork);
  FStart.Name:='ClockWorkStart';FEnd.Name:='ClockWorkEnd';
  L(Tr('午休开始'),8,121,FWork);FLunchAt:=E('12:00',91,114,86,FWork);L(Tr('休息分钟'),8,162,FWork);FLunch:=N(60,0,1439,91,155,86,FWork);
  L(Tr('每日工资'),8,203,FWork);FPay:=E('0.00',91,196,86,FWork);
  FLunchAt.Name:='ClockWorkLunchAt';FLunch.Name:='ClockWorkLunch';FPay.Name:='ClockWorkPay';
  FDays:=TCheckGroup.Create(Self);FDays.Parent:=FWork;FDays.SetBounds(8,235,169,100);FDays.Caption:=Tr('工作日');FDays.Columns:=3;FDays.Items.Delimiter:='|';FDays.Items.StrictDelimiter:=True;FDays.Items.DelimitedText:=Tr('周一|周二|周三|周四|周五|周六|周日');
  L(Tr('开始标签'),8,350,FWork);FStartLabel:=E('',91,343,86,FWork);L(Tr('结束标签'),8,391,FWork);FEndLabel:=E('',91,384,86,FWork);
  L(Tr('收入标签'),8,432,FWork);FIncome:=E('',91,425,86,FWork);L(Tr('金额前缀'),8,473,FWork);FCurrency:=E('',91,466,86,FWork);L(Tr('标题'),8,514,FWork);FTitle:=E('',91,507,86,FWork);
  FName:=E('',8,548,169,FWork);FName.TextHint:=Tr('实例名称');
  if FWorking.Count=0 then FWorking.Add(24);
  FSelected:=BaseModel(24);if FSelected=nil then FSelected:=FWorking.Add(24);
  // The initial preview is a draft baseline, not a user-created instance.
  // Saving another clock must not persist an untouched fallback style.
  Snapshot;
  PopulateInstances;FLoading:=False;BuildGrid;Fill;
  FUpdate:=TTimer.Create(Self);FUpdate.Interval:=200;FUpdate.OnTimer:=@Tick;
end;
procedure TClockPage.Snapshot;
var I:Integer;
begin FreeAndNil(FSnapshot);FSnapshot:=TJSONArray.Create;for I:=0 to FWorking.Count-1 do FSnapshot.Add(FWorking.Item(I).JSON);end;
procedure TClockPage.LoadWorking;
var I:Integer;M,Dest:TClockInstance;O:TJSONObject;
begin
  FSelected:=nil;FreeAndNil(FWorking);FWorking:=TClockCollection.Create;
  while FWorking.Count>0 do FWorking.Remove(FWorking.Item(0));
  for I:=0 to Services.Clocks.Collection.Count-1 do begin M:=Services.Clocks.Collection.Item(I);Dest:=FWorking.Add(M.TemplateIndex);O:=M.JSON;try Dest.Load(O);Dest.Running:=M.Running;Dest.StartedAt:=M.StartedAt;Dest.AccumulatedMS:=M.AccumulatedMS;finally O.Free;end;end;
end;
function TClockPage.LiveInstance(const ID:string):TClockInstance;
var I:Integer;
begin Result:=nil;for I:=0 to Services.Clocks.Collection.Count-1 do if Services.Clocks.Collection.Item(I).ID=ID then Exit(Services.Clocks.Collection.Item(I));end;
procedure TClockPage.CancelChanges;
begin
 FLoading:=True;try LoadWorking;FAdjusted.Clear;Snapshot;PopulateInstances;finally FLoading:=False;end;BuildGrid;Fill;
end;
destructor TClockPage.Destroy;
begin Application.RemoveAsyncCalls(Self);if FUpdate<>nil then FUpdate.Enabled:=False;FSnapshot.Free;FAdjusted.Free;FWorking.Free;inherited;end;
function TClockPage.BaseModel(TemplateIndex:Integer):TClockInstance;
var I:Integer;
begin Result:=nil;for I:=0 to FWorking.Count-1 do if FWorking.Item(I).TemplateIndex=TemplateIndex then Exit(FWorking.Item(I));end;
function TClockPage.TileModel(TagValue:Integer):TClockInstance;
begin if TagValue>=1000 then begin if TagValue-1000<FWorking.Count then Result:=FWorking.Item(TagValue-1000)else Result:=nil;end else Result:=BaseModel(TagValue);end;
procedure TClockPage.LayoutConfig;
var Y,H,I,WorkY:Integer;RoundFace,ShowBreak,ShowPay:Boolean;Heading:TLabel;
  function D(V:Integer):Integer;var Form:TCustomForm;begin Form:=GetParentForm(Self);if Form=nil then Result:=V else Result:=MulDiv(V,Form.PixelsPerInch,96);end;
  procedure Place(P:TControl;VisibleValue:Boolean);
  begin P.Visible:=VisibleValue;if not VisibleValue then Exit;P.Top:=Y;Inc(Y,P.Height+D(8));end;
  procedure WorkRow(Control:TControl;const Caption:string;VisibleValue:Boolean);
  var Box:TControl;K:Integer;
  begin
    Box:=Control;if(Control.Parent<>FWork)and(Control.Parent<>nil)then Box:=Control.Parent;
    Box.Visible:=VisibleValue;
    for K:=0 to FWork.ControlCount-1 do if(FWork.Controls[K]is TLabel)and(TLabel(FWork.Controls[K]).Caption=Caption)then begin
      FWork.Controls[K].Visible:=VisibleValue;if VisibleValue then FWork.Controls[K].Top:=D(WorkY+7);
    end;
    if VisibleValue then begin Box.Top:=D(WorkY);Inc(WorkY,41);end;
  end;
begin
  if FSelected=nil then Exit;RoundFace:=FSelected.TemplateIndex>=24;
  H:=92;if RoundFace then H:=158;FPreview.Height:=D(H);FPreviewCard.Height:=D(H+40);
  for I:=0 to FPreviewCard.ControlCount-1 do if FPreviewCard.Controls[I]is TLabel then begin
    Heading:=TLabel(FPreviewCard.Controls[I]);Heading.Caption:=Tr(FWorking.Template(FSelected.TemplateIndex).Name);
    Heading.Hint:=Heading.Caption+Tr(' · 实时预览');Heading.ShowHint:=True;
    if CurrentLanguage in[alSimplifiedChinese,alTraditionalChinese]then Heading.Caption:=Heading.Hint;
    Heading.AutoSize:=False;Heading.Width:=D(169);
  end;
  FTimerButton.Visible:=FSelected.TemplateIndex in[14..19];FTimerReset.Visible:=FTimerButton.Visible;
  if FTimerButton.Visible then begin FTimerButton.Top:=D(H+40);FTimerReset.Top:=D(H+40);FPreviewCard.Height:=D(H+79);end;
  Y:=0;Place(FPreviewCard,True);Place(FAppearance,True);FAddButton.Top:=Y;FRemoveButton.Top:=Y;Inc(Y,D(39));
  Place(FZoneCard,not(FSelected.TemplateIndex in[8..23]));Place(FDialCard,RoundFace);Place(FTimeCard,not RoundFace and not(FSelected.TemplateIndex in[8..19]));
  Place(FTimerPanel,FSelected.TemplateIndex in[17..19]);
  FWorld.Height:=D(40+ClockCitySlots(FSelected.TemplateIndex)*41);for I:=0 to 3 do FCities[I].Visible:=I<ClockCitySlots(FSelected.TemplateIndex);FCityCount.Value:=ClockCitySlots(FSelected.TemplateIndex);
  Place(FWorld,FSelected.TemplateIndex in[20..23]);
  if FSelected.TemplateIndex in[8..13]then begin
    ShowBreak:=FSelected.TemplateIndex in[9,11,12];ShowPay:=FSelected.TemplateIndex in[11,12];WorkY:=32;
    WorkRow(FStart,Tr('开始时间'),True);WorkRow(FEnd,Tr('结束时间'),True);WorkRow(FLunchAt,Tr('午休开始'),ShowBreak);WorkRow(FLunch,Tr('休息分钟'),ShowBreak);WorkRow(FPay,Tr('每日工资'),ShowPay);
    FDays.Top:=D(WorkY);Inc(WorkY,115);
    WorkRow(FStartLabel,Tr('开始标签'),True);WorkRow(FEndLabel,Tr('结束标签'),True);WorkRow(FIncome,Tr('收入标签'),True);WorkRow(FCurrency,Tr('金额前缀'),True);WorkRow(FTitle,Tr('标题'),True);
    WorkRow(FName,'',True);FWork.Height:=D(WorkY+5);
  end;
  Place(FWork,FSelected.TemplateIndex in[8..13]);
  FConfig.VertScrollBar.Range:=Y;
  LocalizeUI(Self);
end;
procedure TClockPage.SliderChanged(Sender:TObject);
begin if FLoading then Exit;FOpacity.Value:=FOpacitySlider.Position;FScale.Value:=FScaleSlider.Position;Changed(Sender);end;
Procedure TClockPage.PopulateInstances;

Var I: Integer;
  M: TClockInstance;
  S: string;
Begin
  FInstances.Items.Clear;
  For I:=0 To FWorking.Count-1 Do
    Begin
      M := FWorking.Item(I);
      S := M.Name;
      If S=''Then S := FWorking.Template(M.TemplateIndex).Name;
      FInstances.Items.AddObject(S+' · '+Copy(M.ID,1,4),M);
    End;
  If (FSelected=Nil)And(FInstances.Items.Count>0)Then FSelected := TClockInstance(FInstances.Items.Objects[0])
  ;
  FInstances.ItemIndex := FInstances.Items.IndexOfObject(FSelected);
End;
Procedure TClockPage.BuildGrid;
var I,J,Category,Index,CountEnabled,RowY,RowH:Integer;M:TClockInstance;Tile:TV16Card;P:TPaintBox;Check:TCheckBox;CaptionLabel:TLabel;
  procedure AddTile(TagValue,TemplateIndex:Integer;M:TClockInstance);
  var H:Integer;
  begin
    Category:=3;if TemplateIndex>=24 then Category:=2 else if TemplateIndex in[8..13]then Category:=4 else if TemplateIndex in[14..19]then Category:=5 else if TemplateIndex in[20..23]then Category:=6;
    if(FFilter.ItemIndex=0)and((M=nil)or not M.Enabled)then Exit;if(FFilter.ItemIndex>=2)and(FFilter.ItemIndex<>Category)then Exit;
    H:=103;if TemplateIndex>=24 then H:=145;
    Tile:=TV16Card.Create(Self);Tile.Parent:=FGrid;Tile.SetBounds((J mod 2)*177,RowY,172,H);RowH:=Math.Max(RowH,H);Tile.Tag:=TagValue;Tile.Selected:=(M<>nil)and(M=FSelected);Tile.OnClick:=@TileClick;
    P:=TPaintBox.Create(Self);P.Parent:=Tile;P.SetBounds(5,5,162,H-33);P.Tag:=TagValue;P.OnPaint:=@TilePaint;P.OnClick:=@TileClick;
    CaptionLabel:=L(FWorking.Template(TemplateIndex).Name,5,H-28,Tile);CaptionLabel.AutoSize:=False;CaptionLabel.Width:=162;CaptionLabel.Height:=23;CaptionLabel.Alignment:=taCenter;CaptionLabel.Font.Height:=-11;CaptionLabel.Tag:=TagValue;CaptionLabel.OnClick:=@TileClick;
    Check:=CB('',149,6,Tile);Check.Width:=18;Check.Height:=18;Check.Tag:=TagValue;Check.Checked:=(M<>nil)and M.Enabled;Check.OnChange:=@ToggleTile;
    ScaleNew(Tile);Inc(J);if J mod 2=0 then begin Inc(RowY,RowH+5);RowH:=0;end;
  end;
begin
  if FGridRefreshQueued then begin Application.RemoveAsyncCalls(Self);FGridRefreshQueued:=False;end;
  FGrid.DisableAlign;try while FGrid.ControlCount>0 do FGrid.Controls[0].Free;J:=0;RowY:=0;RowH:=0;CountEnabled:=0;
    for I:=0 to FWorking.Count-1 do if FWorking.Item(I).Enabled then Inc(CountEnabled);
    FEnabledCount.Caption:=Tr('已启用 ')+IntToStr(CountEnabled)+Tr(' 个');
    TrackUITranslation(FEnabledCount,'Caption','已启用 '+IntToStr(CountEnabled)+' 个');
    FAdjust.Enabled:=CountEnabled>0;
    for I:=0 to 35 do AddTile(I,I,BaseModel(I));
    for I:=0 to FWorking.Count-1 do begin M:=FWorking.Item(I);if M<>BaseModel(M.TemplateIndex)then AddTile(1000+I,M.TemplateIndex,M);end;
  finally FGrid.EnableAlign;end;
  LocalizeUI(FGrid);
end;
Procedure TClockPage.QueueGridRefresh;
begin
  if FGridRefreshQueued or(csDestroying in ComponentState)then Exit;
  FGridRefreshQueued:=True;Application.QueueAsyncCall(@RefreshGrid,0);
end;
Procedure TClockPage.RefreshGrid(Data:PtrInt);
begin
  if not FGridRefreshQueued then Exit;
  FGridRefreshQueued:=False;
  if not(csDestroying in ComponentState)then BuildGrid;
end;
procedure TClockPage.PrepareForDisplay;
begin
  if FGridRefreshQueued then begin FGridRefreshQueued:=False;BuildGrid;end;
  LayoutConfig;
end;
Procedure TClockPage.TilePaint(Sender:TObject);
var P:TPaintBox;M:TClockInstance;Temp:Boolean;Index:Integer;F:TCustomForm;
begin
  P:=TPaintBox(Sender);M:=TileModel(P.Tag);Temp:=M=nil;Index:=P.Tag;if Index>=1000 then begin if M=nil then Exit;Index:=M.TemplateIndex;end;
  if Temp then M:=TClockInstance.Create(Index);F:=GetParentForm(Self);
  try RenderWidget(P.Canvas,P.ClientRect,M,FWorking.Template(Index),UTCNow,False,False,wcLibrary,F.PixelsPerInch);finally if Temp then M.Free;end;
end;
Procedure TClockPage.TileClick(Sender:TObject);
  var M:TClockInstance;TagValue:Integer;
begin
  TagValue:=TControl(Sender).Tag;M:=TileModel(TagValue);
  if M=nil then begin if(TagValue<0)or(TagValue>35)then Exit;M:=FWorking.Add(TagValue);end;
  SelectInstance(M);QueueGridRefresh;
end;
Procedure TClockPage.ToggleTile(Sender:TObject);
  var M:TClockInstance;C:TCheckBox;EnabledValue:Boolean;TagValue:Integer;
begin
  if FLoading then Exit;
  C:=TCheckBox(Sender);EnabledValue:=C.Checked;TagValue:=C.Tag;M:=TileModel(TagValue);
  if M=nil then begin if(TagValue<0)or(TagValue>35)then Exit;M:=FWorking.Add(TagValue);end;
  // SelectInstance first commits the previous sidebar fields to their draft.
  // Assigning Enabled before it would let that stale checkbox overwrite the
  // user's new value when the card already represents FSelected.
  SelectInstance(M);FSelected.Enabled:=EnabledValue;
  FLoading:=True;try FEnabled.Checked:=EnabledValue;finally FLoading:=False;end;
  // Keep Sender alive until its native BM_CLICK/BN_CLICKED stack has returned.
  QueueGridRefresh;
end;
Procedure TClockPage.Filter(Sender:TObject);
Begin
  FFilter.ItemIndex:=FFilterTabs.ItemIndex;FGrid.VertScrollBar.Position:=0;
  BuildGrid;
End;
Procedure TClockPage.SelectInstance(C:TClockInstance);
var I:Integer;Draft:TClockInstance;
Begin
  if C=nil then Exit;Draft:=nil;for I:=0 to FWorking.Count-1 do if FWorking.Item(I).ID=C.ID then Draft:=FWorking.Item(I);
  if Draft=nil then begin Draft:=FWorking.Add(C.TemplateIndex);Draft.ID:=C.ID;end;
  if Draft<>C then begin Draft.X:=C.X;Draft.Y:=C.Y;Draft.Monitor:=C.Monitor;end;C:=Draft;
  if FSelected<>nil then ReadControls;
  FSelected := C;
  PopulateInstances;
  Fill;
End;
Procedure TClockPage.InstanceChanged(Sender:TObject);
Begin
  If FLoading Then Exit;
  If FInstances.ItemIndex>=0 Then SelectInstance(TClockInstance(FInstances.Items.Objects[FInstances.ItemIndex]));
End;
Procedure TClockPage.Fill;

Var I,K,Y: Integer;
  M: TClockInstance;
  F: TCustomForm;
Function D(V:Integer): Integer;
Begin
  F := GetParentForm(Self);
  If F=Nil Then Result := V
  Else Result := MulDiv(V,F.PixelsPerInch,96);
End;
Procedure SetZone(C:TComboBox;Const Key:String);

Var J: Integer;
Begin
  C.ItemIndex := 0;
  For J:=0 To High(ZoneKeys) Do
    If Key=ZoneKeys[J]Then C.ItemIndex := J;
End;
Begin
  FConfig.VertScrollBar.Position := 0;
  FLoading := True;
  M := FSelected;
  FConfig.Enabled := M<>Nil;
  If M=Nil Then
    Begin
      FLoading := False;
      Exit;
    End;
  Try
    FName.Text := M.Name;
    FEnabled.Checked := M.Enabled;
    FLocked.Checked := M.Locked;
    FThrough.Checked := M.ClickThrough;
    FSeconds.Checked := M.Seconds;FNormalSeconds.Checked:=M.Seconds;
    FTicks.Checked := M.Ticks;
    F24.Checked := M.Format24;
    FMonitor.ItemIndex := Min(M.Monitor,FMonitor.Items.Count-1);
    FPosition.ItemIndex := 0;
    FTheme.ItemIndex := M.Theme;
    FFont.ItemIndex := Max(0,FFont.Items.IndexOf(M.Font));
    FOpacity.Value := M.Opacity;
    FScale.Value := M.Scale;
    FAccent := M.Accent;
    FHandColor:=M.HandColor;
    SetZone(FZone,M.Zone);
    FDuration.Value := M.DurationMS Div 60000;
    FCityCount.Value := M.CityCount;
    For I:=0 To 3 Do
      SetZone(FCities[I],M.Zones[I]);
    FStart.Text := MinuteText(M.Schedule.StartMinute);
    FEnd.Text := MinuteText(M.Schedule.EndMinute);
    FLunchAt.Text := MinuteText((M.Schedule.StartMinute+M.Schedule.MorningMinutes)Mod 1440);
    FLunch.Value := (M.Schedule.EndMinute-M.Schedule.StartMinute+1440)Mod 1440-M.Schedule.MorningMinutes-M.
                    Schedule.AfternoonMinutes;
    FPay.Text := MoneyText(M.Schedule.DailyPayCents);
    For I:=0 To 6 Do
      FDays.Checked[I] := (M.Schedule.WorkDaysMask And(1 shl I))<>0;
    FStartLabel.Text := M.StartLabel;
    FEndLabel.Text := M.EndLabel;
    FIncome.Text := M.IncomeLabel;
    FCurrency.Text := M.Currency;
    FTitle.Text := M.Title;
    FOpacitySlider.Position:=M.Opacity;FScaleSlider.Position:=M.Scale;FFormat.ItemIndex:=Ord(not M.Format24);
    FAccentButton.Color:=M.Accent;FAccentButton.Invalidate;
    if not TryStrToInt(FHandColor,K)then K:=V16Blue;FHandButton.Color:=K;FHandButton.Invalidate;
    LayoutConfig;
  Finally
    FLoading := False;
End;
FPreview.Invalidate;
End;
Function ParseMinute(Const S:String): Integer;

Var H,M: Integer;
  P: Integer;
Begin
  P := Pos(':',S);
  If (P=0)Or Not TryStrToInt(Copy(S,1,P-1),H)Or Not TryStrToInt(Copy(S,P+1,MaxInt),M)Or(H<0)Or(H>23)Or(M<0)Or(
     M>59)Then raise Exception.Create(Tr('时间格式应为 09:00'));
  Result := H*60+M;
End;
Procedure TClockPage.ReadControls(Target:TClockInstance);

Var M: TClockInstance;
  I,Span: Integer;
  Pay: Double;
  S: TWorkSchedule;
  Err: string;
Begin
  If FLoading Or(FSelected=Nil)Then Exit;
  M := Target;
  If M=Nil Then M := FSelected;
  S := M.Schedule;
  If M.TemplateIndex In[8..13]Then
    Begin
      S.StartMinute := ParseMinute(FStart.Text);
      S.EndMinute := ParseMinute(FEnd.Text);
      Span := (S.EndMinute-S.StartMinute+1440)Mod 1440;
      if M.TemplateIndex in[9,11,12]then begin
        S.MorningMinutes := (ParseMinute(FLunchAt.Text)-S.StartMinute+1440)Mod 1440;
        S.AfternoonMinutes := Span-S.MorningMinutes-FLunch.Value;
      end;
      S.WorkDaysMask := 0;
      For I:=0 To 6 Do
        If FDays.Checked[I]Then S.WorkDaysMask := S.WorkDaysMask Or(1 shl I);
      if M.TemplateIndex in[11,12]then begin
        If Not TryStrToFloat(FPay.Text,Pay)or IsNan(Pay)or IsInfinite(Pay)or(Pay<0)or(Pay>1000000)Then raise Exception.Create(Tr('请输入有效的每日工资'));S.DailyPayCents:=Round(Pay*100);
      end;
      if M.TemplateIndex in[8,10,13]then begin if not ValidateSchedule(CountdownSchedule(S),Err)then raise Exception.Create(Err);end
      else If Not ValidateSchedule(S,Err)Then raise Exception.Create(Err);
    End;
  M.Schedule := S;
  M.Name := FName.Text;
  M.Enabled := FEnabled.Checked;
  M.Locked := FLocked.Checked;
  M.ClickThrough := FThrough.Checked;
  if M.TemplateIndex>=24 then M.Seconds:=FSeconds.Checked else M.Seconds:=FNormalSeconds.Checked;
  M.Ticks := FTicks.Checked;
  M.Format24 := FFormat.ItemIndex=0;
  M.Theme := FTheme.ItemIndex;
  M.Font := FFont.Text;
  M.Opacity := FOpacity.Value;
  M.Scale := FScale.Value;
  M.Accent := FAccent;
  M.HandColor:=FHandColor;
  M.Zone := ZoneKeys[FZone.ItemIndex];
  M.CityCount := FCityCount.Value;
  For I:=0 To 3 Do
    M.Zones[I] := ZoneKeys[FCities[I].ItemIndex];
  M.DurationMS := Int64(FDuration.Value)*60000;
  M.StartLabel := FStartLabel.Text;
  M.EndLabel := FEndLabel.Text;
  M.IncomeLabel := FIncome.Text;
  M.Currency := FCurrency.Text;
  M.Title := FTitle.Text;
  If (M.Monitor<>FMonitor.ItemIndex)Or(FPosition.ItemIndex>0)Then Services.Clocks.MoveToMonitor(M,FMonitor.
                                                                                                ItemIndex,
                                                                                                FPosition.
                                                                                                ItemIndex-1);
End;
Procedure TClockPage.Save;
var I,J,K,At:Integer;M,Dest:TClockInstance;O,Base,Merged:TJSONObject;Found,Running:Boolean;Started,Elapsed:QWord;Key,SelectedID:string;
  function Original(const ID:string):TJSONObject;
  var Q:Integer;
  begin Result:=nil;for Q:=0 to FSnapshot.Count-1 do if FSnapshot.Objects[Q].Get('id','')=ID then Exit(FSnapshot.Objects[Q]);end;
begin
 ReadControls;SelectedID:='';if FSelected<>nil then SelectedID:=FSelected.ID;
 for I:=Services.Clocks.Collection.Count-1 downto 0 do begin M:=Services.Clocks.Collection.Item(I);Found:=False;for J:=0 to FWorking.Count-1 do if FWorking.Item(J).ID=M.ID then Found:=True;if not Found and(Original(M.ID)<>nil)then Services.Clocks.Collection.Remove(M);end;
 for I:=0 to FWorking.Count-1 do begin
   M:=FWorking.Item(I);Dest:=LiveInstance(M.ID);Base:=Original(M.ID);O:=M.JSON;
   try
     if Dest=nil then begin
       if(Base<>nil)and(O.AsJSON=Base.AsJSON)then Continue;
       Dest:=Services.Clocks.Collection.Add(M.TemplateIndex);Dest.Load(O);Dest.Running:=M.Running;Dest.StartedAt:=M.StartedAt;Dest.AccumulatedMS:=M.AccumulatedMS;
     end else begin
       Running:=Dest.Running;Started:=Dest.StartedAt;Elapsed:=Dest.AccumulatedMS;Merged:=Dest.JSON;
       try
         for J:=0 to O.Count-1 do begin Key:=O.Names[J];if Key='elapsed'then Continue;
           if(Base=nil)or(Base.Find(Key)=nil)or(O.Items[J].AsJSON<>Base.Find(Key).AsJSON)then begin At:=Merged.IndexOfName(Key);if At>=0 then Merged.Delete(At);Merged.Add(Key,O.Items[J].Clone);end;
         end;
         Dest.Load(Merged);Dest.Running:=Running;Dest.StartedAt:=Started;Dest.AccumulatedMS:=Elapsed;
       finally Merged.Free;end;
     end;
   finally O.Free;end;
 end;
 Services.Clocks.Save;Services.Clocks.Refresh;FAdjusted.Clear;LoadWorking;for I:=0 to FWorking.Count-1 do if FWorking.Item(I).ID=SelectedID then FSelected:=FWorking.Item(I);Snapshot;BuildGrid;PopulateInstances;Fill;
end;
Procedure TClockPage.PreviewPaint(Sender:TObject);

Var Draft: TClockInstance;
  O: TJSONObject;
Begin
  If FSelected=Nil Then Exit;
  Draft := TClockInstance.Create(FSelected.TemplateIndex);
  O := FSelected.JSON;
  Try
    Draft.Load(O);
    Try
      ReadControls(Draft);
    Except
      on Exception Do ;
End;
RenderWidget(FPreview.Canvas,FPreview.ClientRect,Draft,FWorking.Template(Draft.TemplateIndex
),UTCNow,False,False,wcConfiguration,GetParentForm(Self).PixelsPerInch);
Finally
  O.Free;
  Draft.Free;
End;
End;
Procedure TClockPage.Duplicate(Sender:TObject);

Var M: TClockInstance;
  O: fpjson.TJSONObject;
  ID: string;
Begin
  If FSelected=Nil Then Exit;
  ReadControls;
  M := FWorking.Add(FSelected.TemplateIndex);
  ID := M.ID;
  O := FSelected.JSON;
  Try
    M.Load(O);
    M.ID := ID;
    M.X := M.X+30;
    M.Y := M.Y+30;
    M.Enabled := True;
    M.Name := FSelected.Name+Tr(' 副本');
  Finally
    O.Free;
End;
SelectInstance(M);
FFilter.ItemIndex:=0;FFilterTabs.ItemIndex:=0;
BuildGrid;
End;
Procedure TClockPage.Remove(Sender:TObject);

Var M: TClockInstance;
Begin
  M := FSelected;
  If M=Nil Then Exit;
  FSelected := Nil;
  FWorking.Remove(M);
  Services.Clocks.Refresh;
  PopulateInstances;
  Fill;
  BuildGrid;
End;
Procedure TClockPage.Changed(Sender:TObject);
Begin
  If Not FLoading Then begin
    FPreview.Invalidate;
    if Sender=FEnabled then begin ReadControls;BuildGrid;end;
  end;
End;
Procedure TClockPage.ChooseColor(Sender:TObject);

Var D: TColorDialog;HandValue:Integer;
Begin
  if TControl(Sender).Tag=2 then begin FHandColor:='';FHandButton.Color:=V16Blue;FHandButton.Invalidate;FPreview.Invalidate;Exit;end;
  D := TColorDialog.Create(Self);
  Try
    D.Color := FAccent;
    if(TControl(Sender).Tag=1)and TryStrToInt(FHandColor,HandValue)then D.Color:=HandValue;
    If D.Execute Then if TControl(Sender).Tag=1 then FHandColor:=IntToStr(D.Color)else FAccent := D.Color;
  Finally
    D.Free;
End;
FAccentButton.Color:=FAccent;FAccentButton.Invalidate;if TryStrToInt(FHandColor,HandValue)then FHandButton.Color:=HandValue;FHandButton.Invalidate;FPreview.Invalidate;
End;
Procedure TClockPage.TimerAction(Sender:TObject);
var M:TClockInstance;
begin
 if FSelected=nil then Exit;ReadControls;M:=LiveInstance(FSelected.ID);if M<>nil then begin FSelected.Running:=M.Running;FSelected.StartedAt:=M.StartedAt;FSelected.AccumulatedMS:=M.AccumulatedMS;end;
 if TControl(Sender).Tag=1 then FSelected.ResetTimer else FSelected.ToggleTimer;
 M:=LiveInstance(FSelected.ID);if M<>nil then begin M.Running:=FSelected.Running;M.StartedAt:=FSelected.StartedAt;M.AccumulatedMS:=FSelected.AccumulatedMS;Services.Clocks.Save;end;
 if FSelected.Running then FTimerButton.Caption:=Tr('暂停')else FTimerButton.Caption:=Tr('开始');FPreview.Invalidate;
end;
Procedure TClockPage.Adjust(Sender:TObject);
var SelectedID:string;I:Integer;
begin
 if FSelected<>nil then ReadControls;
 SelectedID:='';if(FSelected<>nil)and FSelected.Enabled then SelectedID:=FSelected.ID;
 if SelectedID=''then for I:=0 to FWorking.Count-1 do if FWorking.Item(I).Enabled then begin SelectedID:=FWorking.Item(I).ID;Break;end;
 if SelectedID=''then Exit;
 if EditClockDesktopLayout(Self,FWorking,SelectedID)then begin
   // A stage deletion can remove the former sidebar selection.
   FSelected:=nil;for I:=0 to FWorking.Count-1 do if FWorking.Item(I).ID=SelectedID then FSelected:=FWorking.Item(I);
   if(FSelected=nil)and(FWorking.Count>0)then FSelected:=FWorking.Item(0);PopulateInstances;
   // Refresh controls before Save reads them, preserving the editor's enabled/monitor choices.
   Fill;Save;
 end;
end;
Procedure TClockPage.Tick(Sender:TObject);
var I:Integer;M,Live:TClockInstance;
Begin
  for I:=0 to FWorking.Count-1 do begin M:=FWorking.Item(I);Live:=LiveInstance(M.ID);if Live<>nil then begin M.Running:=Live.Running;M.StartedAt:=Live.StartedAt;M.AccumulatedMS:=Live.AccumulatedMS;end;end;
  if FSelected<>nil then begin if FSelected.Running then FTimerButton.Caption:=Tr('暂停') else FTimerButton.Caption:=Tr('开始');end;
  If IsVisible Then
    Begin
      FPreview.Invalidate;
      FGrid.Invalidate;
    End;
End;
End.
