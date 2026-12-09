
Unit SettingsDialog;
{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Math,Types,Windows,Forms,Controls,Graphics,StdCtrls,ComCtrls,ExtCtrls,Spin,Dialogs,
ShellAPI,LCLType,LMessages,
AppConfig,ToolsConfig,RecordingListForm,RecordingLibrary,V16Pages,DesktopServices,WidgetModel,V16Style,V16ScrollBox,ActionShortcuts,StartupManager,ShareQREncoder;

Type
  TLivePageState=(lpsIdle,lpsPreparing,lpsStarting,lpsRunning,lpsFailed);
  TLivePageCommand=(lpcPrepare,lpcStop,lpcCopy,lpcInterface);
  TLivePageEvent=procedure(Sender:TObject;Command:TLivePageCommand)of object;
  TApplicationLanguageEvent=procedure(Sender:TObject;SourceLanguage:TAppLanguage)of object;
  TClockSettingsForm = Class(TForm)
    Private
      FValue: TClockConfig;
      FTools: TDesktopToolsConfig;
      FNavigation: TListBox;
      FPages: TPageControl;
      FMediaPage: TTabSheet;
      FMedia: TRecordingListForm;
      FInitializing,FMediaDirty,FMediaLoading:Boolean;
      FRestorePaintQueued,FNativeRestoreQueued:Boolean;
      FOriginalNativeProc:Pointer;
      procedure RestorePainting(Data:PtrInt);
      procedure SynchronizeNativeRestore(Data:PtrInt);
    private
      FMediaFolder,FMediaExcluded,FMediaSelection:string;
      FPageUpdateDepth:Integer;FPageRedrawWindow,FPendingRedrawWindow:HWND;
      FPreparingPages:Boolean;FPreparedPPI,FPrepareCount,FPreparedControls:Integer;
      FPrewarmTimer:TTimer;FWarmPages,FWarmLayouts:array of Boolean;
      FWarmPPI,FWarmWidth,FWarmHeight:Integer;FPrewarmError:string;
      procedure EnsurePreparationState;
      procedure UpdatePageVisibility;
      procedure PrepareCurrentPage;
      procedure PreparePage(Index:Integer;Budgeted:Boolean=True);
      procedure SchedulePrewarm;
      procedure PrewarmNext(Sender:TObject);
      procedure FinishPreparation;
      function PreparedPageCount:Integer;
      procedure EnsureMediaLoaded;
      procedure SelectNavigation(Index:Integer);
    private
      FTitle,FError,FHeadCount: TLabel;
      FFooter,FHeadActions:TPanel;
      FBrandWordmark:TPortableNetworkGraphic;
      procedure MeasureNavigation(Control:TWinControl;Index:Integer;var AHeight:Integer);
      procedure MediaChanged(Sender:TObject);
      procedure PaintLogo(Sender:TObject);
    private
      FSave,FCancel: TButton;
      FShotDir,FRecordDir,FLiveDrawingDir:TEdit;
      FSaveLiveDrawing:TV16CheckBox;
      FShotKey,FRecordKey,FLiveKey:TV16Combo;
      FAllShotKey,FAllRecordKey,FAllLiveKey:TV16Combo;
      FRecordStopKey,FRecordPauseKey,FLiveStopKey,FAllRecordStopKey,FAllRecordPauseKey,FAllLiveStopKey:TV16Combo;
      FSync: Boolean;
      FHotkeyEditing:Boolean;
      FHotkeyFields:array[0..11]of TV16Combo;
      FOnHotkeyEditingChanged:TNotifyEvent;
      procedure SetHotkeyEditing(Value:Boolean);
      procedure HotkeyFieldEnter(Sender:TObject);procedure HotkeyFieldExit(Sender:TObject);
      procedure HotkeyDropDown(Sender:TObject);procedure HotkeyCloseUp(Sender:TObject);
      procedure HotkeyWindowActivated(Sender:TObject);procedure HotkeyWindowDeactivated(Sender:TObject);
    private
      FRecordFPS:TSpinEdit;
      FLiveFPS,FLivePort,FLiveQuality,FLiveMaxViewers:TV16NumberEdit;
      FRecordCursor,FHistory,FLiveRemoteControl,FLivePasteAllowed: TCheckBox;
      FRecordAudioSelect:TComboBox;FRecordFPSSelect:TComboBox;FAboutScroll:TScrollBox;
      FAboutBack:TButton;
      FAutoStart:TV16CheckBox;FAutoStartOriginal:Boolean;
      FLanguage:TComboBox;FLanguageOriginal:string;
      FOnLanguageChanged:TApplicationLanguageEvent;
      procedure SelectLanguageChoice(const Preference:string);
    private
      FLiveAction,FLiveCopy:TButton;FLiveURL:TEdit;FLiveStatus:TLabel;
      FLiveStatusBadge:TV16Card;FLiveQRCode:TPaintBox;FLiveQRHint:TLabel;
      FLiveQRData:TShareQR;FLiveQRURL:string;
      FLiveInterface:TComboBox;FLiveAccessKey:TEdit;FLiveRandomKey:TButton;FLivePreferencesLoading:Boolean;
      FLivePageState:TLivePageState;FOnLiveCommand:TLivePageEvent;
      procedure LiveActionClicked(Sender:TObject);procedure LiveCopyClicked(Sender:TObject);
      procedure LiveInterfaceChanged(Sender:TObject);procedure LiveAccessKeyChanged(Sender:TObject);
      procedure LivePortChanged(Sender:TObject);
      procedure LiveRandomKeyClicked(Sender:TObject);procedure LiveAccessKeyDown(Sender:TObject;var Key:Word;Shift:TShiftState);
      procedure PaintLiveQRCode(Sender:TObject);procedure RefreshLiveQRCode(const Address:string);
      procedure LiveControlLabelClicked(Sender:TObject);
      procedure LivePasteLabelClicked(Sender:TObject);
      procedure BackToFiles(Sender:TObject);
      procedure DiscardOnClose(Sender:TObject;var CanClose:Boolean);
    private
      FShare: TSharePage;
      FCursors: TCursorPage;
      FClocks: TClockPage;
      FEditorKeys:TActionShortcuts;
      FEditorCombos:array[TEditorAction]of TV16Combo;
      FEditorLoading:Boolean;
      procedure CreateEditorKeys(Container:TWinControl;Y:Integer);
      procedure RefreshEditorKeys;
      procedure EditorKeyChanged(Sender:TObject);
      procedure ResetEditorKeys(Sender:TObject);
      procedure DiscardEditorKeys;
      procedure UpdateEditorKeyError;
      function EditorKeysValid(const C:TDesktopToolsConfig;out Error:string):Boolean;
    private
      FOnApply,FOnAdjust,FOnCancel,FOnPageChanged: TNotifyEvent;
      Function LabelAt(P:TWinControl;Const S:String;X,Y:Integer): TLabel;
      Function EditAt(P:TWinControl;Const S:String;X,Y,W:Integer): TEdit;
      function HotkeyAt(P:TWinControl;const S:string;X,Y,W:Integer):TV16Combo;
      procedure SelectHotkey(Combo:TComboBox;const Value:string);
      Function SpinAt(P:TWinControl;V,Min,Max,X,Y:Integer): TSpinEdit;
      Function ButtonAt(P:TWinControl;Const S:String;X,Y,W:Integer;Handler:TNotifyEvent;ATag:Integer=0):
                                                                                                       TButton
      ;
      Procedure NavigationChanged(Sender:TObject;User:Boolean);
      Procedure DrawNavigation(Control:TWinControl;Index:Integer;R:TRect;State:TOwnerDrawState);
      Procedure Accept(Sender:TObject);
      Procedure Cancel(Sender:TObject);
      Procedure HotkeyChanged(Sender:TObject);
      Procedure Browse(Sender:TObject);
      Procedure Install(Sender:TObject);
      Procedure OpenLink(Sender:TObject);
      Procedure MoveTitle(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
      Procedure Minimize(Sender:TObject);

    protected
      procedure CreateWnd;override;
      procedure DestroyWnd;override;
      function CanPrewarmIdlePages:Boolean;virtual;
      function BuildLiveQRCode(const Address:string):TShareQR;virtual;
      procedure BeginPageUpdate;
      procedure EndPageUpdate;
      procedure PreparePages;
      procedure SetVisible(Value:Boolean);override;
      procedure DoShow;override;
      procedure DoHide;override;
      procedure WndProc(var M:TLMessage);override;
    Public
      constructor CreateSettings(AOwner:TComponent;Const Config:TClockConfig);
      destructor Destroy;override;
      procedure AutoAdjustLayout(AMode:TLayoutAdjustmentPolicy;const AFromPPI,AToPPI,AOldFormWidth,ANewFormWidth:Integer);override;
      Function Value: TClockConfig;
      Function ToolsValue: TDesktopToolsConfig;
      function LiveValue:TDesktopToolsConfig;
      procedure UpdateLiveState(State:TLivePageState;const URL,Status:string);
      procedure ReportLiveCopyResult(Success:Boolean;const Detail:string='');
      procedure RefreshLanguage(SourceLanguage:TAppLanguage);
      property OnLanguageChanged:TApplicationLanguageEvent read FOnLanguageChanged write FOnLanguageChanged;
      procedure ShowRestored;
      Function MediaList: TRecordingListForm;
      Function IsFileView: Boolean;
      Procedure ShowFiles(Kind:TMediaKind;Const Folder,Excluded,SelectedPath:String);
      procedure SetMediaContext(const Folder,Excluded:string);
      Procedure SelectSettings;
      Procedure SelectClock(C:TClockInstance=Nil);
      Procedure SelectToolPage(Index:Integer);
      property OnApply: TNotifyEvent read FOnApply write FOnApply;
      property OnAdjust: TNotifyEvent read FOnAdjust write FOnAdjust;
      property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
      property OnPageChanged: TNotifyEvent read FOnPageChanged write FOnPageChanged;
      property EditingHotkey:Boolean read FHotkeyEditing;
      property OnHotkeyEditingChanged:TNotifyEvent read FOnHotkeyEditingChanged write FOnHotkeyEditingChanged;
      property OnLiveCommand:TLivePageEvent read FOnLiveCommand write FOnLiveCommand;
      property PreparedPPI:Integer read FPreparedPPI;
      property PrepareCount:Integer read FPrepareCount;
      property PreparedControls:Integer read FPreparedControls;
      property WarmPageCount:Integer read PreparedPageCount;
      property PrewarmError:string read FPrewarmError;
  End;

Implementation

Uses CaptureIcons,I18nUI,NativeShare,ConfigStore,LiveAddressUtils;
type
  TSettingsLastInputInfo=record cbSize,dwTime:DWORD;end;
  TV16LazyTabSheet=class(TTabSheet)
  protected
    procedure CreateWnd;override;
  public
    function IsControlVisible:Boolean;override;
  end;
function ReadSettingsLastInputInfo(var Info:TSettingsLastInputInfo):BOOL;stdcall;external 'user32.dll' name 'GetLastInputInfo';
function SettingsNativeWindowProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var C:TClockSettingsForm;Old:WNDPROC;
begin
 C:=TClockSettingsForm(GetPropW(Wnd,'Youtmd.Workspace.Native'));
 if C=nil then Exit(DefWindowProcW(Wnd,Msg,WP,LP));
 Old:=WNDPROC(C.FOriginalNativeProc);
 if(Msg=WM_SETREDRAW)and(WP<>0)and not C.Visible and not C.FInitializing and not(csDestroying in C.ComponentState)then begin
  // Defer the enable itself. Enabling and immediately hiding again causes
  // two shell/taskbar transitions and briefly exposes an empty native tree.
  C.FPendingRedrawWindow:=Wnd;

  Exit(0);
 end;
 Result:=CallWindowProcW(Old,Wnd,Msg,WP,LP);
 // Some Win32 visibility/style messages never reach the translated LCL
 // WndProc. Observe the actual HWND transition here rather than relying on
 // only LM_SHOWWINDOW, so every real shell restore also reveals graphics.
 if Msg in[WM_SHOWWINDOW,WM_WINDOWPOSCHANGED,WM_STYLECHANGED,WM_PAINT,WM_ACTIVATE,WM_SETFOCUS]then begin
  if not C.FInitializing and not C.Visible and not C.FNativeRestoreQueued and not(csDestroying in C.ComponentState)and(C.FPageUpdateDepth=0)and IsWindowVisible(Wnd)and not IsIconic(Wnd)then begin
   C.FNativeRestoreQueued:=True;

   Application.QueueAsyncCall(@C.SynchronizeNativeRestore,0);
  end;
 end;
end;
procedure TClockSettingsForm.CreateWnd;
begin
 inherited CreateWnd;SetPropW(Handle,'Youtmd.Workspace.Native',THandle(Self));SetPropW(Handle,'Youtmd.Workspace.NativeProc',THandle(@SettingsNativeWindowProc));
 FOriginalNativeProc:=Pointer(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@SettingsNativeWindowProc)));
end;
procedure TClockSettingsForm.DestroyWnd;
begin
 if HandleAllocated then begin
  if FOriginalNativeProc<>nil then SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(FOriginalNativeProc));
  RemovePropW(Handle,'Youtmd.Workspace.Native');
  RemovePropW(Handle,'Youtmd.Workspace.NativeProc');
 end;
 FOriginalNativeProc:=nil;inherited DestroyWnd;
end;
function TV16LazyTabSheet.IsControlVisible:Boolean;
begin
  // TCustomPage treats every page as visible during global autosizing. These
  // fixed-size workspace pages never size their notebook from hidden content.
  Result:=Visible and((PageControl=nil)or(PageControl.ActivePage=Self));
end;
procedure TV16LazyTabSheet.CreateWnd;
var Children:TList;I:Integer;C:TControl;
begin
  if IsControlVisible then begin inherited CreateWnd;Exit;end;
  // Win32 notebook AddPage needs even an inactive sheet's HWND. Cache that
  // shell without allowing its CreateWnd to recursively realize the pane.
  Children:=TList.Create;DisableAutoSizing;DisableAlign;
  try
    for I:=0 to ControlCount-1 do begin C:=Controls[I];if(C is TWinControl)and C.Visible then begin Children.Add(C);C.Visible:=False;end;end;
    try inherited CreateWnd;
    finally for I:=0 to Children.Count-1 do TControl(Children[I]).Visible:=True;end;
  finally EnableAlign;EnableAutoSizing;Children.Free;end;
end;
Function TClockSettingsForm.LabelAt(P:TWinControl;Const S:String;X,Y:Integer): TLabel;
var Source:string;
Begin
  Source:=UITranslationSource(S,CurrentLanguage);
  Result := TLabel.Create(Self);
  Result.Parent := P;
  Result.Caption := Tr(S);
  TrackUITranslation(Result,'Caption',Source);
  if P is TV16Card then Inc(X);
  Result.SetBounds(X,Y,300,20);
  Result.Font.Color := V16Text;
End;
Function TClockSettingsForm.EditAt(P:TWinControl;Const S:String;X,Y,W:Integer):TEdit;
Begin if P is TV16Card then Inc(X);Result:=V16Edit(Self,P,S,X,Y,W);End;
function TClockSettingsForm.HotkeyAt(P:TWinControl;const S:string;X,Y,W:Integer):TV16Combo;
begin
  Result:=TV16Combo.Create(Self);Result.Parent:=P;Result.Style:=csDropDownList;
  if P is TV16Card then Inc(X);Result.SetBounds(X,Y,W,31);Result.DropDownCount:=14;
  GlobalHotkeyChoices(Result.Items,S);SelectHotkey(Result,S);
end;
procedure TClockSettingsForm.SelectHotkey(Combo:TComboBox;const Value:string);
var ChoiceTitle:string;Index:Integer;
begin
  ChoiceTitle:=GlobalHotkeyChoiceCaption(Value);Index:=Combo.Items.IndexOf(ChoiceTitle);
  if Index<0 then Index:=Combo.Items.Add(ChoiceTitle);Combo.ItemIndex:=Index;
end;
Function TClockSettingsForm.SpinAt(P:TWinControl;V,Min,Max,X,Y:Integer): TSpinEdit;
Begin
  if P is TV16Card then Inc(X);Result:=V16Spin(Self,P,V,Min,Max,X,Y,150);
End;
Function TClockSettingsForm.ButtonAt(P:TWinControl;Const S:String;X,Y,W:Integer;Handler:TNotifyEvent;ATag:
                                     Integer): TButton;
var Source:string;
Begin
  Source:=UITranslationSource(S,CurrentLanguage);
  Result := TV16Button.Create(Self);
  Result.Parent := P;
  Result.Caption := Tr(S);
  TrackUITranslation(Result,'Caption',Source);
  if P is TV16Card then Inc(X);
  Result.SetBounds(X,Y,W,31);
  Result.Tag := ATag;
  Result.OnClick := Handler;
End;
procedure TClockSettingsForm.CreateEditorKeys(Container:TWinControl;Y:Integer);
var Card:TV16Card;BindingAction:TEditorAction;Row:Integer;Combo:TV16Combo;
begin
  FEditorKeys:=TActionShortcuts.Create;
  Card:=V16Card(Self,Container,Types.Rect(0,Y,555,Y+78+(Ord(High(TEditorAction))+1)*38),Tr('编辑快捷键'));
  with ButtonAt(Card,Tr('恢复默认'),457,9,87,@ResetEditorKeys)do begin Height:=24;Font.Height:=-11;end;
  for BindingAction:=Low(TEditorAction)to High(TEditorAction)do begin
    Row:=Ord(BindingAction);LabelAt(Card,EditorActionLabel(BindingAction),12,43+Row*38);
    Combo:=TV16Combo.Create(Self);Combo.Parent:=Card;Combo.Name:='EditorShortcut_'+EditorActionName(BindingAction);
    Combo.Style:=csDropDownList;Combo.SetBounds(324,36+Row*38,220,31);Combo.Tag:=Row;Combo.OnChange:=@EditorKeyChanged;FEditorCombos[BindingAction]:=Combo;
    if Row>0 then V16Rule(Self,Card,32+Row*38,555);
  end;
  with LabelAt(Card,Tr('鼠标双击复制始终独立于复制热键。'),12,43+(Ord(High(TEditorAction))+1)*38)do begin
    Font.Height:=-11;Font.Color:=V16Muted;Width:=520;
  end;
  RefreshEditorKeys;
end;
procedure TClockSettingsForm.RefreshEditorKeys;
var BindingAction:TEditorAction;I:Integer;Choice:string;
begin
  if FEditorKeys=nil then Exit;FEditorLoading:=True;
  try for BindingAction:=Low(TEditorAction)to High(TEditorAction)do if FEditorCombos[BindingAction]<>nil then begin
    FEditorKeys.Choices(BindingAction,FEditorCombos[BindingAction].Items);Choice:=FEditorKeys.Binding(BindingAction);FEditorCombos[BindingAction].ItemIndex:=0;
    for I:=0 to FEditorCombos[BindingAction].Items.Count-1 do if EditorChoiceID(BindingAction,I)=Choice then FEditorCombos[BindingAction].ItemIndex:=I;
    if FEditorCombos[BindingAction].ItemIndex>=0 then FEditorCombos[BindingAction].Text:=FEditorCombos[BindingAction].Items[FEditorCombos[BindingAction].ItemIndex];
    FEditorCombos[BindingAction].Enabled:=not(BindingAction in[eaColorFormat,eaColorCopy])or(FEditorKeys.Binding(eaInspectorHold)<>'None');
  end;finally FEditorLoading:=False;end;
  UpdateEditorKeyError;
end;
procedure TClockSettingsForm.EditorKeyChanged(Sender:TObject);
var Combo:TComboBox;BindingAction:TEditorAction;
begin
  if FEditorLoading then Exit;Combo:=TComboBox(Sender);if Combo.ItemIndex<0 then Exit;
  BindingAction:=TEditorAction(Combo.Tag);FEditorKeys.SetBinding(BindingAction,EditorChoiceID(BindingAction,Combo.ItemIndex));
  if BindingAction=eaInspectorHold then RefreshEditorKeys else UpdateEditorKeyError;
end;
procedure TClockSettingsForm.ResetEditorKeys(Sender:TObject);
begin FEditorKeys.ResetDefaults;RefreshEditorKeys;end;
procedure TClockSettingsForm.DiscardEditorKeys;
begin FreeAndNil(FEditorKeys);FEditorKeys:=TActionShortcuts.Create;RefreshEditorKeys;end;
function TClockSettingsForm.EditorKeysValid(const C:TDesktopToolsConfig;out Error:string):Boolean;
var Keys:TActionShortcuts;
begin
  Keys:=FEditorKeys;if FNavigation.ItemIndex<>8 then Keys:=TActionShortcuts.Create;
  try Result:=Keys.ValidateGlobal([C.ScreenshotKey,C.RecordKey,C.RecordStopKey,C.RecordPauseKey,C.LiveKey,C.LiveStopKey],Error);
  finally if Keys<>FEditorKeys then Keys.Free;end;
end;
procedure TClockSettingsForm.UpdateEditorKeyError;
var C:TDesktopToolsConfig;Error:string;Valid:Boolean;
begin
  if(FError=nil)or(FSave=nil)or(FEditorKeys=nil)then Exit;
  if FNavigation.ItemIndex in[0,1,5,9]then begin FSave.Enabled:=True;Exit;end;
  C:=ToolsValue;Valid:=EditorKeysValid(C,Error);
  FError.Caption:=Error;FError.Hint:=Error;FError.ShowHint:=Error<>'';FSave.Enabled:=Valid;
end;
destructor TClockSettingsForm.Destroy;
begin Application.RemoveAsyncCalls(Self);FreeAndNil(FPrewarmTimer);FEditorLoading:=True;FreeAndNil(FEditorKeys);
 FBrandWordmark.Free;inherited;end;
constructor TClockSettingsForm.CreateSettings(AOwner:TComponent;Const Config:TClockConfig);
const Navs:array[0..9]of string=('录像列表','截屏列表','截屏设置','录屏设置','桌面直播','IM文件共享','鼠标样式','桌面时钟','快捷键','帮助与关于');
var Side,Titlebar:TPanel;RecBody,LiveBody,KeysBody:TScrollBox;Logo:TPaintBox;Shot,Rec,Live,Share,Cur,Clock,Keys,About:TTabSheet;
      Basic,Options,ComponentCard:TV16Card;I:Integer;Language:TAppLanguage;
  function Page(const S:string):TTabSheet;
  begin Result:=TV16LazyTabSheet.Create(Self);Result.PageControl:=FPages;Result.Caption:=S;Result.Color:=V16Background;Result.DoubleBuffered:=True;end;
  procedure Small(P:TWinControl;const S:string;X,Y:Integer);
  begin with LabelAt(P,S,X,Y)do begin Font.Height:=-11;Font.Color:=V16Muted;end;end;
  procedure AlignAboutValue(L:TLabel);
  begin
    L.AutoSize:=False;L.Alignment:=taRightJustify;L.Left:=200;
    L.Width:=L.Parent.ClientWidth-L.Left-13;L.Anchors:=[akTop,akRight];
  end;
  procedure KeyChip(P:TWinControl;const S:string;X,Y,W:Integer);
  var Chip:TV16Card;
  begin Chip:=V16Card(Self,P,Types.Rect(X,Y,X+W,Y+23),'');Chip.Radius:=4;Chip.Color:=$FAF6F4;with LabelAt(Chip,S,0,2)do begin AutoSize:=False;Left:=0;Width:=W;Height:=19;Alignment:=taCenter;Font.Height:=-12;end;end;
  function Card(P:TWinControl;const S:string;Y,H:Integer):TV16Card;
  begin if P is TScrollBox then Result:=V16Card(Self,P,Types.Rect(0,Y,555,Y+H),S)else Result:=V16Card(Self,P,Types.Rect(0,Y,572,Y+H),S);end;
begin
  inherited CreateNew(AOwner);FInitializing:=True;FMediaDirty:=True;FValue:=Config;FTools:=LoadToolsConfig;FMediaFolder:=FTools.RecordDir;Caption:=ProductName;BorderStyle:=bsNone;ShowInTaskbar:=stAlways;Position:=poScreenCenter;
  Font.Name:='Microsoft YaHei UI';Font.Height:=-13;Font.Color:=V16Text;Color:=V16Background;ClientWidth:=720;ClientHeight:=540;DoubleBuffered:=True;OnCloseQuery:=@DiscardOnClose;
  Titlebar:=TPanel.Create(Self);Titlebar.Parent:=Self;Titlebar.SetBounds(0,0,720,31);Titlebar.BevelOuter:=bvNone;Titlebar.Color:=clWhite;Titlebar.ParentBackground:=False;Titlebar.OnMouseDown:=@MoveTitle;
  with LabelAt(Titlebar,ProductName,12,7)do begin Font.Height:=-12;OnMouseDown:=@MoveTitle;end;
  BorderIcons:=[biSystemMenu,biMinimize];
  with TV16Button(ButtonAt(Titlebar,Tr('最小化'),638,1,40,@Minimize))do begin Name:='WindowMinimize';Height:=29;Flat:=True;TabStop:=False;WindowGlyph:=wgMinimize;Hint:=Tr('最小化');ShowHint:=True;end;
  with TV16Button(ButtonAt(Titlebar,Tr('关闭'),678,1,40,@Cancel))do begin Name:='WindowClose';Height:=29;Flat:=True;TabStop:=False;WindowGlyph:=wgClose;Hint:=Tr('关闭窗口');ShowHint:=True;end;

  Side:=TPanel.Create(Self);Side.Parent:=Self;Side.SetBounds(0,31,127,509);Side.BevelOuter:=bvNone;Side.Color:=V16Sidebar;Side.ParentBackground:=False;
  Logo:=TPaintBox.Create(Self);Logo.Name:='ApplicationBrandLogo';Logo.Parent:=Side;Logo.SetBounds(8,5,111,37);Logo.Hint:=ProductName;Logo.ShowHint:=True;Logo.OnPaint:=@PaintLogo;
  FNavigation:=TListBox.Create(Self);FNavigation.Parent:=Side;FNavigation.SetBounds(5,51,116,411);FNavigation.BorderStyle:=bsNone;FNavigation.Color:=Side.Color;
  FNavigation.Options:=FNavigation.Options-[lboDrawFocusRect];
  FNavigation.Style:=lbOwnerDrawVariable;FNavigation.OnMeasureItem:=@MeasureNavigation;FNavigation.OnDrawItem:=@DrawNavigation;FNavigation.OnSelectionChange:=@NavigationChanged;
  for I:=0 to 9 do FNavigation.Items.Add(Tr(Navs[I]));
  FTitle:=LabelAt(Self,Tr('录像列表'),137,43);FTitle.Font.Height:=-20;FTitle.Font.Style:=[fsBold];
  FHeadCount:=LabelAt(Self,'',235,49);FHeadCount.Font.Height:=-12;FHeadCount.Font.Color:=V16Muted;
  FHeadActions:=TPanel.Create(Self);FHeadActions.Parent:=Self;FHeadActions.SetBounds(527,40,182,32);FHeadActions.BevelOuter:=bvNone;FHeadActions.Color:=V16Background;FHeadActions.ParentBackground:=False;
  FPages:=TV16PageControl.Create(Self);FPages.Parent:=Self;FPages.SetBounds(133,78,580,413);FPages.ShowTabs:=False;FPages.Style:=tsFlatButtons;FPages.DoubleBuffered:=True;
  FMediaPage:=Page(Tr('文件'));Shot:=Page(Tr('截屏'));Rec:=Page(Tr('录屏'));Live:=Page(Tr('直播'));Share:=Page(Tr('共享'));Cur:=Page(Tr('鼠标'));Clock:=Page(Tr('时钟'));Keys:=Page(Tr('快捷键'));About:=Page(Tr('关于'));
  LiveBody:=TV16ScrollBox.Create(Self);LiveBody.Parent:=Live;LiveBody.Align:=alClient;LiveBody.BorderStyle:=bsNone;LiveBody.Color:=V16Background;LiveBody.HorzScrollBar.Visible:=False;
  KeysBody:=TV16ScrollBox.Create(Self);KeysBody.Parent:=Keys;KeysBody.Align:=alClient;KeysBody.BorderStyle:=bsNone;KeysBody.Color:=V16Background;KeysBody.HorzScrollBar.Visible:=False;
  Basic:=Card(Shot,Tr('基本设置'),0,157);LabelAt(Basic,Tr('快捷键'),12,35);Small(Basic,Tr('全局快捷键'),12,60);FShotKey:=HotkeyAt(Basic,FTools.ScreenshotKey,408,42,150);
  LabelAt(Basic,Tr('保存目录'),12,92);FShotDir:=EditAt(Basic,FTools.ScreenshotDir,12,115,492);ButtonAt(Basic,Tr('浏览'),512,115,46,@Browse);
  Options:=Card(Shot,Tr('截图选项'),165,77);LabelAt(Options,Tr('自动保存截图到列表'),12,41);FHistory:=TV16CheckBox.Create(Self);FHistory.Parent:=Options;FHistory.Caption:=Tr('启用');FHistory.SetBounds(513,39,46,24);FHistory.Checked:=FTools.SaveScreenshotHistory;
  ComponentCard:=Card(Shot,Tr('组件管理'),250,92);LabelAt(ComponentCard,Tr('识字组件'),12,35);if OcrComponentsReady then Small(ComponentCard,Tr('已安装'),12,60)else Small(ComponentCard,Tr('未安装'),12,60);ButtonAt(ComponentCard,Tr('安装 / 修复组件'),ComponentCard.Width-124,43,110,@Install);
  RecBody:=TV16ScrollBox.Create(Self);RecBody.Parent:=Rec;RecBody.Align:=alClient;RecBody.BorderStyle:=bsNone;RecBody.Color:=V16Background;RecBody.HorzScrollBar.Visible:=False;
  Basic:=Card(RecBody,Tr('基本设置'),0,246);
  LabelAt(Basic,Tr('开始录屏快捷键'),12,43);FRecordKey:=HotkeyAt(Basic,FTools.RecordKey,Basic.Width-162,36,150);V16Rule(Self,Basic,76,555);
  LabelAt(Basic,Tr('结束录屏快捷键'),12,87);FRecordStopKey:=HotkeyAt(Basic,FTools.RecordStopKey,Basic.Width-162,80,150);V16Rule(Self,Basic,120,555);
  LabelAt(Basic,Tr('暂停 / 继续快捷键'),12,131);FRecordPauseKey:=HotkeyAt(Basic,FTools.RecordPauseKey,Basic.Width-162,124,150);
  LabelAt(Basic,Tr('保存目录'),12,181);FRecordDir:=EditAt(Basic,FTools.RecordDir,12,204,467);ButtonAt(Basic,Tr('浏览'),488,204,54,@Browse,1);
  Options:=Card(RecBody,Tr('录制选项'),254,171);LabelAt(Options,Tr('录制帧率'),12,49);FRecordFPS:=SpinAt(Options,FTools.RecordFPS,1,240,408,36);FRecordFPS.Name:='RecordFrameRateLegacy';FRecordFPS.Parent.Visible:=False;
  FRecordFPSSelect:=TV16Combo.Create(Self);FRecordFPSSelect.Parent:=Options;FRecordFPSSelect.Name:='RecordFrameRate';FRecordFPSSelect.SetBounds(Options.Width-91,41,79,33);FRecordFPSSelect.Items.CommaText:='15,24,25,30,60,90,120,144,165,240';FRecordFPSSelect.ItemIndex:=FRecordFPSSelect.Items.IndexOf(IntToStr(FTools.RecordFPS));if FRecordFPSSelect.ItemIndex<0 then begin FRecordFPSSelect.Items.Add(IntToStr(FTools.RecordFPS));FRecordFPSSelect.ItemIndex:=FRecordFPSSelect.Items.Count-1;end;V16Rule(Self,Options,72,555);
  LabelAt(Options,Tr('录制鼠标光标'),12,88);FRecordCursor:=TV16CheckBox.Create(Self);FRecordCursor.Parent:=Options;FRecordCursor.Caption:=Tr('启用');FRecordCursor.SetBounds(Options.Width-59,85,46,24);FRecordCursor.Checked:=FTools.RecordCursor;
  V16Rule(Self,Options,117,555);LabelAt(Options,Tr('录制声音'),12,139);
  FRecordAudioSelect:=TV16Combo.Create(Self);FRecordAudioSelect.Parent:=Options;FRecordAudioSelect.Name:='RecordingAudioSource';FRecordAudioSelect.Style:=csDropDownList;
  FRecordAudioSelect.SetBounds(Options.Width-232,128,220,33);
  FRecordAudioSelect.Items.Add(Tr('无声'));FRecordAudioSelect.Items.Add(Tr('系统声音'));FRecordAudioSelect.Items.Add(Tr('麦克风'));FRecordAudioSelect.Items.Add(Tr('系统声音＋麦克风'));
  FRecordAudioSelect.ItemIndex:=Ord(FTools.RecordAudio);
  ComponentCard:=Card(RecBody,Tr('组件管理'),433,92);LabelAt(ComponentCard,Tr('录屏组件'),12,35);Small(ComponentCard,Tr('Windows 系统组件'),12,60);ButtonAt(ComponentCard,Tr('安装 / 修复组件'),ComponentCard.Width-124,43,110,@Install,1);
  Basic:=Card(LiveBody,Tr('直播设置'),0,221);
  LabelAt(Basic,Tr('显示直播框快捷键'),12,43);FLiveKey:=HotkeyAt(Basic,FTools.LiveKey,Basic.Width-162,36,150);V16Rule(Self,Basic,76,555);
  LabelAt(Basic,Tr('停止直播快捷键'),12,87);FLiveStopKey:=HotkeyAt(Basic,FTools.LiveStopKey,Basic.Width-162,80,150);V16Rule(Self,Basic,120,555);
  LabelAt(Basic,Tr('服务端口'),12,131);FLivePort:=V16Number(Self,Basic,FTools.LivePort,1024,65535,Basic.Width-161,124,150);FLivePort.Name:='LiveServicePort';FLivePort.OnChange:=@LivePortChanged;V16Rule(Self,Basic,164,555);
  LabelAt(Basic,Tr('观看人数上限'),12,175);FLiveMaxViewers:=V16Number(Self,Basic,FTools.LiveMaxViewers,1,100,Basic.Width-161,168,150);
  Options:=Card(LiveBody,Tr('画面参数'),229,221);LabelAt(Options,Tr('帧率'),12,43);FLiveFPS:=V16Number(Self,Options,FTools.LiveFPS,1,240,Options.Width-161,36,150);FLiveFPS.Name:='LiveFrameRate';V16Rule(Self,Options,76,555);
  LabelAt(Options,Tr('画质'),12,87);FLiveQuality:=V16Number(Self,Options,FTools.LiveQuality,30,95,Options.Width-161,80,150);
  V16Rule(Self,Options,120,555);with LabelAt(Options,Tr('允许网页控制'),12,131)do begin Name:='LiveRemoteControlLabel';Cursor:=crHandPoint;OnClick:=@LiveControlLabelClicked;end;
  FLiveRemoteControl:=TV16CheckBox.Create(Self);FLiveRemoteControl.Parent:=Options;FLiveRemoteControl.Name:='LiveRemoteControl';FLiveRemoteControl.Caption:='';FLiveRemoteControl.SetBounds(Options.Width-52,129,38,26);TV16CheckBox(FLiveRemoteControl).SwitchStyle:=True;FLiveRemoteControl.Checked:=FTools.LiveRemoteControl;
  V16Rule(Self,Options,164,555);with LabelAt(Options,Tr('允许粘贴文件'),12,175)do begin Name:='LivePasteAllowedLabel';Cursor:=crHandPoint;OnClick:=@LivePasteLabelClicked;end;
  FLivePasteAllowed:=TV16CheckBox.Create(Self);FLivePasteAllowed.Parent:=Options;FLivePasteAllowed.Name:='LivePasteAllowed';FLivePasteAllowed.Caption:='';FLivePasteAllowed.SetBounds(Options.Width-52,173,38,26);TV16CheckBox(FLivePasteAllowed).SwitchStyle:=True;FLivePasteAllowed.Checked:=FTools.LivePasteAllowed;
  Basic:=Card(LiveBody,Tr('直播状态'),458,293);Basic.Name:='LiveServiceStatus';
  FLiveStatusBadge:=V16Card(Self,Basic,Types.Rect(388,8,542,34));FLiveStatusBadge.Name:='LiveStatusBadge';FLiveStatusBadge.Color:=V16Background;FLiveStatusBadge.Radius:=12;
  FLiveStatus:=LabelAt(FLiveStatusBadge,Tr('未直播'),0,3);FLiveStatus.Name:='LiveStatusText';FLiveStatus.AutoSize:=False;FLiveStatus.SetBounds(0,3,154,20);FLiveStatus.Font.Height:=-11;FLiveStatus.Alignment:=taCenter;FLiveStatus.ShowHint:=True;
  LabelAt(Basic,Tr('网络接口'),13,47);FLiveInterface:=TV16Combo.Create(Self);FLiveInterface.Parent:=Basic;FLiveInterface.Name:='LiveNetworkInterface';FLiveInterface.Style:=csDropDownList;FLiveInterface.SetBounds(14,72,353,31);ShareAddresses(FLiveInterface.Items);
  I:=FLiveInterface.Items.IndexOf(FTools.LiveAddress);if(FTools.LiveAddress<>'')and(I<0)then I:=FLiveInterface.Items.Add(FTools.LiveAddress);FLiveInterface.ItemIndex:=Max(0,I);FLiveInterface.OnChange:=@LiveInterfaceChanged;
  LabelAt(Basic,Tr('访问密钥'),13,112);FLiveAccessKey:=EditAt(Basic,FTools.LiveAccessKey,13,137,251);FLiveAccessKey.Name:='LiveAccessKey';FLiveAccessKey.MaxLength:=64;FLiveAccessKey.OnChange:=@LiveAccessKeyChanged;FLiveAccessKey.OnKeyDown:=@LiveAccessKeyDown;
  FLiveAccessKey.TextHint:=Tr('留空不设密码');
  FLiveRandomKey:=ButtonAt(Basic,Tr('随机生成'),272,137,94,@LiveRandomKeyClicked);FLiveRandomKey.Name:='LiveRandomAccessKey';
  LabelAt(Basic,Tr('观看地址'),13,176);FLiveURL:=EditAt(Basic,'',13,201,353);FLiveURL.Name:='LiveAccessURL';FLiveURL.ReadOnly:=True;
  FLiveCopy:=ButtonAt(Basic,Tr('复制'),294,244,72,@LiveCopyClicked);FLiveCopy.Name:='LiveCopyAddress';
  FLiveQRCode:=TPaintBox.Create(Self);FLiveQRCode.Parent:=Basic;FLiveQRCode.Name:='LiveQRCode';FLiveQRCode.SetBounds(388,40,154,154);FLiveQRCode.ShowHint:=True;FLiveQRCode.OnPaint:=@PaintLiveQRCode;
  FLiveQRHint:=LabelAt(Basic,Tr('手机扫码访问'),387,196);FLiveQRHint.Name:='LiveQRHint';FLiveQRHint.AutoSize:=False;FLiveQRHint.SetBounds(388,196,154,18);FLiveQRHint.Alignment:=taCenter;FLiveQRHint.Font.Height:=-11;FLiveQRHint.Font.Color:=V16Muted;
  FLiveAction:=ButtonAt(Self,Tr('开始直播'),618,40,91,@LiveActionClicked);TV16Button(FLiveAction).Primary:=True;FLiveAction.Visible:=False;
  Basic:=Card(LiveBody,Tr('绘制截图'),759,145);Basic.Name:='LiveDrawingSettings';
  LabelAt(Basic,Tr('保存目录'),12,35);FLiveDrawingDir:=EditAt(Basic,FTools.LiveDrawingDir,12,58,467);FLiveDrawingDir.Name:='LiveDrawingDirectory';FLiveDrawingDir.Text:=FTools.LiveDrawingDir;ButtonAt(Basic,Tr('浏览'),488,58,54,@Browse,2);
  V16Rule(Self,Basic,99,555);LabelAt(Basic,Tr('退出绘制时自动保存'),12,113);
  FSaveLiveDrawing:=TV16CheckBox.Create(Self);FSaveLiveDrawing.Parent:=Basic;FSaveLiveDrawing.Name:='LiveDrawingAutoSave';FSaveLiveDrawing.Caption:='';FSaveLiveDrawing.SwitchStyle:=True;FSaveLiveDrawing.SetBounds(Basic.Width-52,111,38,26);FSaveLiveDrawing.Checked:=FTools.LiveDrawingAutoSave;
  ComponentCard:=Card(LiveBody,Tr('组件管理'),912,92);LabelAt(ComponentCard,Tr('直播组件'),12,35);ButtonAt(ComponentCard,Tr('安装 / 修复组件'),ComponentCard.Width-124,43,110,@Install,2);
  UpdateLiveState(lpsIdle,'','');
  FShare:=TSharePage.Create(Self);FShare.Parent:=Share;FShare.Align:=alClient;
  FCursors:=TCursorPage.Create(Self);FCursors.Parent:=Cur;FCursors.Align:=alClient;
  FClocks:=TClockPage.Create(Self);FClocks.Parent:=Clock;FClocks.Align:=alClient;
  Basic:=Card(KeysBody,Tr('全局快捷键'),0,309);
  LabelAt(Basic,Tr('截屏'),12,43);FAllShotKey:=HotkeyAt(Basic,FTools.ScreenshotKey,Basic.Width-162,36,150);V16Rule(Self,Basic,76,555);
  LabelAt(Basic,Tr('开始录屏'),12,87);FAllRecordKey:=HotkeyAt(Basic,FTools.RecordKey,Basic.Width-162,80,150);V16Rule(Self,Basic,120,555);
  LabelAt(Basic,Tr('结束录屏'),12,131);FAllRecordStopKey:=HotkeyAt(Basic,FTools.RecordStopKey,Basic.Width-162,124,150);V16Rule(Self,Basic,164,555);
  LabelAt(Basic,Tr('暂停 / 继续录屏'),12,175);FAllRecordPauseKey:=HotkeyAt(Basic,FTools.RecordPauseKey,Basic.Width-162,168,150);V16Rule(Self,Basic,208,555);
  LabelAt(Basic,Tr('开始直播'),12,219);FAllLiveKey:=HotkeyAt(Basic,FTools.LiveKey,Basic.Width-162,212,150);V16Rule(Self,Basic,252,555);
  LabelAt(Basic,Tr('停止直播'),12,263);FAllLiveStopKey:=HotkeyAt(Basic,FTools.LiveStopKey,Basic.Width-162,256,150);
  CreateEditorKeys(KeysBody,Basic.Top+Basic.Height+8);
  FHotkeyFields[0]:=FShotKey;FHotkeyFields[1]:=FRecordKey;FHotkeyFields[2]:=FRecordStopKey;FHotkeyFields[3]:=FRecordPauseKey;FHotkeyFields[4]:=FLiveKey;FHotkeyFields[5]:=FLiveStopKey;
  FHotkeyFields[6]:=FAllShotKey;FHotkeyFields[7]:=FAllRecordKey;FHotkeyFields[8]:=FAllRecordStopKey;FHotkeyFields[9]:=FAllRecordPauseKey;FHotkeyFields[10]:=FAllLiveKey;FHotkeyFields[11]:=FAllLiveStopKey;
  for I:=0 to High(FHotkeyFields)do begin FHotkeyFields[I].OnChange:=@HotkeyChanged;FHotkeyFields[I].Tag:=1000+(I mod 6);FHotkeyFields[I].Name:='GlobalHotkey_'+IntToStr(I);end;
  for I:=0 to High(FHotkeyFields)do begin
    FHotkeyFields[I].OnEnter:=@HotkeyFieldEnter;FHotkeyFields[I].OnExit:=@HotkeyFieldExit;
    FHotkeyFields[I].OnDropDown:=@HotkeyDropDown;FHotkeyFields[I].OnCloseUp:=@HotkeyCloseUp;
  end;
  OnActivate:=@HotkeyWindowActivated;OnDeactivate:=@HotkeyWindowDeactivated;
  FAboutScroll:=TV16ScrollBox.Create(Self);FAboutScroll.Parent:=About;FAboutScroll.Align:=alClient;FAboutScroll.BorderStyle:=bsNone;FAboutScroll.Color:=V16Background;FAboutScroll.HorzScrollBar.Visible:=False;
  Basic:=Card(FAboutScroll,'',0,64);Logo:=TPaintBox.Create(Self);Logo.Name:='AboutBrandLogo';Logo.Parent:=Basic;Logo.SetBounds(13,4,168,56);Logo.Hint:=ProductName;Logo.ShowHint:=True;Logo.OnPaint:=@PaintLogo;
  Small(Basic,Tr('原生便携版'),475,27);
  ComponentCard:=Card(FAboutScroll,Tr('项目与联系'),72,165);LabelAt(ComponentCard,Tr('作者'),12,41);with LabelAt(ComponentCard,'ohnobug ↗',468,41)do begin Font.Color:=V16Blue;Cursor:=crHandPoint;OnClick:=@OpenLink;end;
  V16Rule(Self,ComponentCard,64,555);LabelAt(ComponentCard,Tr('GitHub 项目'),12,71);with LabelAt(ComponentCard,'https://github.com/ohnobug/youtmd_tool ↗',232,71)do begin Font.Height:=-12;Font.Color:=V16Blue;Cursor:=crHandPoint;OnClick:=@OpenLink;end;
  V16Rule(Self,ComponentCard,94,555);LabelAt(ComponentCard,Tr('官方网站'),12,101);with LabelAt(ComponentCard,'https://youtmd.com ↗',405,101)do begin Name:='ApplicationWebsite';Font.Height:=-12;Font.Color:=V16Blue;Tag:=3;Cursor:=crHandPoint;OnClick:=@OpenLink;end;
  V16Rule(Self,ComponentCard,124,555);LabelAt(ComponentCard,Tr('问题反馈'),12,131);with LabelAt(ComponentCard,Tr('提交 Issue ↗'),464,131)do begin Font.Color:=V16Blue;Tag:=2;Cursor:=crHandPoint;OnClick:=@OpenLink;end;
  for I:=0 to ComponentCard.ControlCount-1 do
    if(ComponentCard.Controls[I]is TLabel)and(ComponentCard.Controls[I].Cursor=crHandPoint)then AlignAboutValue(TLabel(ComponentCard.Controls[I]));
  Options:=Card(FAboutScroll,Tr('启动设置'),245,82);
  FAutoStartOriginal:=LoadAutoStartPreference;
  FAutoStart:=TV16CheckBox.Create(Self);FAutoStart.Name:='ApplicationAutoStart';FAutoStart.Caption:=Tr('开机启动');FAutoStart.Parent:=Options;FAutoStart.SetBounds(12,35,200,30);FAutoStart.Checked:=FAutoStartOriginal;
  Options:=Card(FAboutScroll,Tr('语言设置'),335,113);
  LabelAt(Options,Tr('界面语言'),12,42);
  FLanguage:=TV16Combo.Create(Self);FLanguage.Name:='ApplicationLanguage';FLanguage.Parent:=Options;FLanguage.Style:=csDropDownList;FLanguage.SetBounds(269,35,274,31);
  FLanguage.Items.Add(Tr('跟随系统'));for Language:=Low(TAppLanguage)to High(TAppLanguage)do FLanguage.Items.Add(LanguageNames[Language]);
  FLanguageOriginal:=SavedLanguagePreference;SelectLanguageChoice(FLanguageOriginal);
  Small(Options,Tr('保存后立即生效'),12,80);
  FFooter:=TPanel.Create(Self);FFooter.Parent:=Self;FFooter.SetBounds(127,491,593,49);FFooter.BevelOuter:=bvNone;FFooter.Color:=clWhite;FFooter.ParentBackground:=False;
  FError:=LabelAt(FFooter,'',10,16);FError.Name:='SettingsStatus';FError.AutoSize:=False;FError.Width:=350;FError.Font.Color:=V16Muted;
  FCancel:=ButtonAt(FFooter,Tr('取消'),484,9,46,@Cancel);FSave:=ButtonAt(FFooter,Tr('保存'),536,9,46,@Accept);FSave.Name:='SettingsSave';FCancel.Name:='SettingsCancel';TV16Button(FSave).Primary:=True;FSave.Default:=True;FCancel.Cancel:=True;
  FAboutBack:=ButtonAt(FFooter,Tr('返回录像列表'),10,9,98,@BackToFiles);
  FShare.AttachFooter(FFooter);FNavigation.ItemIndex:=0;NavigationChanged(nil,False);
  // A borderless tool window still needs a visible edge on white desktops.
  // Thin HWND siblings remain above the title, sidebar and footer controls.
  with TPanel.Create(Self)do begin Parent:=Self;BevelOuter:=bvNone;Color:=$D6C9BF;SetBounds(0,0,720,1);Anchors:=[akLeft,akTop,akRight];end;
  with TPanel.Create(Self)do begin Parent:=Self;BevelOuter:=bvNone;Color:=$D6C9BF;SetBounds(0,539,720,1);Anchors:=[akLeft,akRight,akBottom];end;
  with TPanel.Create(Self)do begin Parent:=Self;BevelOuter:=bvNone;Color:=$D6C9BF;SetBounds(0,0,1,540);Anchors:=[akLeft,akTop,akBottom];end;
  with TPanel.Create(Self)do begin Parent:=Self;BevelOuter:=bvNone;Color:=$D6C9BF;SetBounds(719,0,1,540);Anchors:=[akRight,akTop,akBottom];end;
  AutoAdjustLayout(lapAutoAdjustForDPI,96,Screen.PixelsPerInch,1,1);
  FPrewarmTimer:=TTimer.Create(Self);FPrewarmTimer.Name:='SettingsPagePrewarm';FPrewarmTimer.Enabled:=False;FPrewarmTimer.Interval:=25;FPrewarmTimer.OnTimer:=@PrewarmNext;
  UpdatePageVisibility;
  FInitializing:=False;
  LocalizeUI(Self);
end;
procedure TClockSettingsForm.SelectLanguageChoice(const Preference:string);
var L:TAppLanguage;
begin
 FLanguage.ItemIndex:=0;for L:=Low(TAppLanguage)to High(TAppLanguage)do if LanguageCodes[L]=Preference then FLanguage.ItemIndex:=Ord(L)+1;
end;
procedure TClockSettingsForm.RefreshLanguage(SourceLanguage:TAppLanguage);
const Navs:array[0..9]of string=('录像列表','截屏列表','截屏设置','录屏设置','桌面直播','IM文件共享','鼠标样式','桌面时钟','快捷键','帮助与关于');
var I,Selected:Integer;
begin
 RelocalizeUI(Self,SourceLanguage);
 Selected:=FNavigation.ItemIndex;FNavigation.OnSelectionChange:=nil;
 try for I:=0 to High(Navs)do FNavigation.Items[I]:=Tr(Navs[I]);FNavigation.ItemIndex:=Selected;
 finally FNavigation.OnSelectionChange:=@NavigationChanged;end;
 if FNavigation.ItemIndex>=0 then FTitle.Caption:=FNavigation.Items[FNavigation.ItemIndex];
 if FMedia<>nil then FMedia.RefreshLanguage(SourceLanguage);
 RefreshEditorKeys;
 FNavigation.Invalidate;Invalidate;
end;
procedure TClockSettingsForm.DiscardOnClose(Sender:TObject;var CanClose:Boolean);
  begin SetHotkeyEditing(False);FCursors.CancelChanges;FClocks.CancelChanges;DiscardEditorKeys;FAutoStart.Checked:=FAutoStartOriginal;SelectLanguageChoice(FLanguageOriginal);CanClose:=True;end;
procedure TClockSettingsForm.SetHotkeyEditing(Value:Boolean);
begin
 if FHotkeyEditing=Value then Exit;FHotkeyEditing:=Value;
 if Assigned(FOnHotkeyEditingChanged)then FOnHotkeyEditingChanged(Self);
end;
procedure TClockSettingsForm.HotkeyFieldEnter(Sender:TObject);
begin
 SetHotkeyEditing(True);
end;
procedure TClockSettingsForm.HotkeyFieldExit(Sender:TObject);
begin
 SetHotkeyEditing(False);
end;
procedure TClockSettingsForm.HotkeyDropDown(Sender:TObject);
begin SetHotkeyEditing(True);end;
procedure TClockSettingsForm.HotkeyCloseUp(Sender:TObject);
begin
 // A closed list still owns keyboard navigation while its combo has focus.
 // Switching to another app is handled separately by OnDeactivate.
 SetHotkeyEditing((Sender is TComboBox)and TComboBox(Sender).Focused);
end;
procedure TClockSettingsForm.HotkeyWindowActivated(Sender:TObject);
var I:Integer;Editing:Boolean;
begin
 Editing:=False;for I:=0 to High(FHotkeyFields)do if(ActiveControl=FHotkeyFields[I])and FHotkeyFields[I].IsVisible then Editing:=True;
 SetHotkeyEditing(Editing);
end;
procedure TClockSettingsForm.HotkeyWindowDeactivated(Sender:TObject);
begin SetHotkeyEditing(False);end;
procedure TClockSettingsForm.DoHide;
begin if FPrewarmTimer<>nil then FPrewarmTimer.Enabled:=False;SetHotkeyEditing(False);inherited DoHide;end;
procedure TClockSettingsForm.BeginPageUpdate;
begin
  Inc(FPageUpdateDepth);if FPageUpdateDepth<>1 then Exit;
  DisableAlign;if FPages<>nil then FPages.DisableAlign;
  FPageRedrawWindow:=0;
  if HandleAllocated and IsWindowVisible(Handle)and(FPages<>nil)and FPages.HandleAllocated then begin
    // Only freeze the child content surface. WM_SETREDRAW on a top-level
    // window changes WS_VISIBLE and makes its taskbar button disappear.
    FPageRedrawWindow:=FPages.Handle;SendMessageW(FPageRedrawWindow,WM_SETREDRAW,0,0);
  end;
end;
procedure TClockSettingsForm.EndPageUpdate;
var W:HWND;
begin
  if FPageUpdateDepth=0 then Exit;Dec(FPageUpdateDepth);if FPageUpdateDepth<>0 then Exit;
  W:=FPageRedrawWindow;FPageRedrawWindow:=0;
  try
    try if FPages<>nil then FPages.EnableAlign;finally EnableAlign;end;
  finally
  if(W<>0)and IsWindow(W)then begin
    // A child may safely resume redraw while its top-level parent is hidden;
    // this cannot reveal the workspace or change its taskbar membership.
    SendMessageW(W,WM_SETREDRAW,1,0);
    RedrawWindow(W,nil,0,RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN or RDW_UPDATENOW);
  end;
  end;
end;
procedure TClockSettingsForm.SetVisible(Value:Boolean);
var W:HWND;WasVisible:Boolean;
begin
  WasVisible:=Visible;

  if Value then begin UpdatePageVisibility;EnsureMediaLoaded;end
  else if FPrewarmTimer<>nil then FPrewarmTimer.Enabled:=False;
  inherited SetVisible(Value);
  if not Value and HandleAllocated and IsWindowVisible(Handle)then ShowWindow(Handle,SW_HIDE);

  if Value then begin
    W:=FPendingRedrawWindow;FPendingRedrawWindow:=0;
    if(W<>0)and IsWindow(W)then begin SendMessageW(W,WM_SETREDRAW,1,0);RedrawWindow(W,nil,0,RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN);end;
    if FMedia<>nil then FMedia.RefreshViewport;
    PrepareCurrentPage;SchedulePrewarm;
    if not WasVisible and not FRestorePaintQueued then begin FRestorePaintQueued:=True;Application.QueueAsyncCall(@RestorePainting,0);end;

  end;
end;
procedure TClockSettingsForm.RestorePainting(Data:PtrInt);
begin
 FRestorePaintQueued:=False;
 if not Visible or not HandleAllocated or(csDestroying in ComponentState)or(FPageUpdateDepth<>0)then Exit;
 // TCustomForm.Show calls native ShowWindow after SetVisible returns. Paint
 // cached parents after that transition, when windowless children are visible
 // in both LCL and Win32. A synchronous redraw in SetVisible is too early.

 RedrawWindow(Handle,nil,0,RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN or RDW_UPDATENOW);

end;
procedure TClockSettingsForm.SynchronizeNativeRestore(Data:PtrInt);
begin
 FNativeRestoreQueued:=False;
 if FInitializing or(csDestroying in ComponentState)or not HandleAllocated or not IsWindowVisible(Handle)or IsIconic(Handle)then Exit;
 // A shell/taskbar restore can call Win32 ShowWindow directly. Native child
 // HWNDs reappear, but windowless labels/images consult LCL IsVisible. Bring
 // both visibility models back into agreement after the native transition.
 if not Visible then begin

  if WindowState=wsMinimized then WindowState:=wsNormal;
  Visible:=True;
 end;
end;

procedure TClockSettingsForm.DoShow;
begin EnsureMediaLoaded;inherited DoShow;end;
procedure TClockSettingsForm.UpdatePageVisibility;
var I:Integer;
begin
  if FPages=nil then Exit;
  // Keep the local flags aligned with navigation. The lazy sheet additionally
  // prevents global autosizing from treating inactive content as visible.
  for I:=0 to FPages.PageCount-1 do FPages.Pages[I].Visible:=I=FPages.ActivePageIndex;
end;
procedure TClockSettingsForm.EnsurePreparationState;
begin
  if FPages=nil then Exit;
  if(FWarmPPI=PixelsPerInch)and(FWarmWidth=ClientWidth)and(FWarmHeight=ClientHeight)and(Length(FWarmPages)=FPages.PageCount)then Exit;
  if FPrewarmTimer<>nil then FPrewarmTimer.Enabled:=False;
  FWarmPPI:=PixelsPerInch;FWarmWidth:=ClientWidth;FWarmHeight:=ClientHeight;
  SetLength(FWarmPages,FPages.PageCount);if Length(FWarmPages)>0 then FillChar(FWarmPages[0],Length(FWarmPages)*SizeOf(Boolean),0);
  SetLength(FWarmLayouts,FPages.PageCount);if Length(FWarmLayouts)>0 then FillChar(FWarmLayouts[0],Length(FWarmLayouts)*SizeOf(Boolean),0);
  FPreparedPPI:=0;FPreparedControls:=0;FPrewarmError:='';
end;
function TClockSettingsForm.PreparedPageCount:Integer;
var I:Integer;
begin Result:=0;for I:=0 to High(FWarmPages)do if FWarmPages[I]then Inc(Result);end;
procedure TClockSettingsForm.FinishPreparation;
begin
  if(FPages=nil)or(PreparedPageCount<>FPages.PageCount)then Exit;
  if FPreparedPPI<>PixelsPerInch then begin FPreparedPPI:=PixelsPerInch;Inc(FPrepareCount);end;
  if FPrewarmTimer<>nil then FPrewarmTimer.Enabled:=False;
end;
procedure TClockSettingsForm.PrepareCurrentPage;
var Index:Integer;Page:TTabSheet;
begin
  if FInitializing or FPreparingPages or(FPages=nil)then Exit;EnsurePreparationState;
  Index:=FPages.ActivePageIndex;if(Index<0)or(Index>=Length(FWarmPages))or FWarmPages[Index]then Exit;
  // Let the visible page use normal LCL layout and its normal first paint.
  // Do not measure hidden native DisplayRect or write tab bounds here.
  FPreparingPages:=True;
  try
    Page:=FPages.Pages[Index];Page.HandleNeeded;Page.Realign;
    if FCursors.Parent=Page then FCursors.PrepareForDisplay;
    if FClocks.Parent=Page then FClocks.PrepareForDisplay;
    FWarmLayouts[Index]:=True;FWarmPages[Index]:=True;FinishPreparation;
  finally FPreparingPages:=False;end;
end;
procedure TClockSettingsForm.PreparePage(Index:Integer;Budgeted:Boolean);
var Page:TTabSheet;Started,Frequency:Int64;I:Integer;ChromeReady:Boolean;
  function CreateHandleSlice(P:TWinControl):Boolean;
  var K:Integer;NowCounter:Int64;Children:TList;C:TControl;
  begin
    Result:=False;
    if not P.HandleAllocated then begin
      QueryPerformanceCounter(NowCounter);if Budgeted and((NowCounter-Started)*1000>=Frequency*8)then Exit;
      // CreateWnd normally calls HandleNeeded on every visible child before
      // returning, defeating a budget around the recursive traversal. While
      // this inactive page is hidden, suppress only those child flags around
      // this one HWND creation, restoring them before yielding to the UI.
      Children:=TList.Create;P.DisableAutoSizing;P.DisableAlign;
      try
        for K:=0 to P.ControlCount-1 do begin
          C:=P.Controls[K];if(C is TWinControl)and C.Visible then begin Children.Add(C);C.Visible:=False;end;
        end;
        try P.HandleNeeded;Inc(FPreparedControls);
        finally for K:=0 to Children.Count-1 do TControl(Children[K]).Visible:=True;end;
      finally
        P.EnableAlign;P.EnableAutoSizing;Children.Free;
      end;
    end;
    for K:=0 to P.ControlCount-1 do if(P.Controls[K]is TWinControl)and not CreateHandleSlice(TWinControl(P.Controls[K]))then Exit;
    Result:=True;
  end;
begin
  if FInitializing or FPreparingPages or(FPages=nil)then Exit;EnsurePreparationState;
  if(Index<0)or(Index>=Length(FWarmPages))or FWarmPages[Index]then Exit;
  FPreparingPages:=True;
  try
    QueryPerformanceCounter(Started);QueryPerformanceFrequency(Frequency);Page:=FPages.Pages[Index];
    // Only reusable native layout and HWNDs are cached. Normal WM_PAINT draws
    // current content when a page is visible; no throwaway page image exists.
    if not FWarmLayouts[Index]then begin
      if Page=FMediaPage then MediaList;
      Page.Realign;
      if FCursors.Parent=Page then FCursors.PrepareForDisplay;
      if FClocks.Parent=Page then FClocks.PrepareForDisplay;
      FWarmLayouts[Index]:=True;
    end;
    // Header file actions and footer buttons also have hidden native shells.
    // Cache them within the same budget rather than on a later first visit.
    ChromeReady:=True;
    for I:=0 to ControlCount-1 do if(Controls[I]is TWinControl)and(Controls[I]<>FPages)then
      if not CreateHandleSlice(TWinControl(Controls[I]))then begin ChromeReady:=False;Break;end;
    if ChromeReady then FWarmPages[Index]:=CreateHandleSlice(Page);FinishPreparation;
  finally FPreparingPages:=False;end;
end;
procedure TClockSettingsForm.SchedulePrewarm;
begin
  if FInitializing or(FPrewarmTimer=nil)or not Visible then Exit;EnsurePreparationState;
  FPrewarmError:='';FPrewarmTimer.Enabled:=PreparedPageCount<FPages.PageCount;
end;
function TClockSettingsForm.CanPrewarmIdlePages:Boolean;
var Info:TSettingsLastInputInfo;Elapsed:QWord;
begin
  Info.cbSize:=SizeOf(Info);Info.dwTime:=0;
  Result:=False;if not ReadSettingsLastInputInfo(Info)then Exit;
  Elapsed:=(QWord(Windows.GetTickCount)+QWord($100000000)-Info.dwTime)and QWord($FFFFFFFF);
  Result:=(Elapsed>=2000)and((GetQueueStatus(QS_INPUT)shr 16)and QS_INPUT=0);
end;
procedure TClockSettingsForm.PrewarmNext(Sender:TObject);
var I:Integer;
begin
  FPrewarmTimer.Enabled:=False;if not Visible or FPreparingPages or(csDestroying in ComponentState)then Exit;
  if not CanPrewarmIdlePages then begin FPrewarmTimer.Interval:=250;FPrewarmTimer.Enabled:=True;Exit;end;
  FPrewarmTimer.Interval:=25;
  EnsurePreparationState;
  try
    for I:=0 to High(FWarmPages)do if not FWarmPages[I]then begin PreparePage(I);Break;end;
  except on E:Exception do begin FPrewarmError:=E.Message;Exit;end;end;
  if Visible and(PreparedPageCount<FPages.PageCount)then FPrewarmTimer.Enabled:=True;
end;
procedure TClockSettingsForm.PreparePages;
var I:Integer;
begin
  // Explicit synchronous HWND preparation for diagnostics; Show never calls it.
  if FInitializing or FPreparingPages or(FPages=nil)then Exit;EnsurePreparationState;
  if FPreparedPPI=PixelsPerInch then Exit;if FPrewarmTimer<>nil then FPrewarmTimer.Enabled:=False;
  for I:=0 to FPages.PageCount-1 do PreparePage(I,False);FinishPreparation;
end;
procedure TClockSettingsForm.SetMediaContext(const Folder,Excluded:string);
begin
  if not SameText(FMediaFolder,Folder)or not SameText(FMediaExcluded,Excluded)then FMediaDirty:=True;
  FMediaFolder:=Folder;FMediaExcluded:=Excluded;
end;
procedure TClockSettingsForm.EnsureMediaLoaded;
begin
  if FInitializing or(FNavigation=nil)or not IsFileView or not FMediaDirty or FMediaLoading then Exit;
  FMediaLoading:=True;
  try
    MediaList.SelectKind(TMediaKind(1-FNavigation.ItemIndex));
    FMedia.Reload(FMediaFolder,FMediaExcluded,FMediaSelection);FMediaDirty:=False;FMediaSelection:='';
  finally FMediaLoading:=False;end;
end;
procedure TClockSettingsForm.SelectNavigation(Index:Integer);
begin
  FNavigation.OnSelectionChange:=nil;
  try FNavigation.ItemIndex:=Index;finally FNavigation.OnSelectionChange:=@NavigationChanged;end;
end;
procedure TClockSettingsForm.BackToFiles(Sender:TObject);
begin SelectToolPage(0);end;
procedure TClockSettingsForm.AutoAdjustLayout(AMode:TLayoutAdjustmentPolicy;const AFromPPI,AToPPI,AOldFormWidth,ANewFormWidth:Integer);
var I,H,PreviousPPI,PreviousWidth,PreviousHeight:Integer;
begin
  PreviousPPI:=PixelsPerInch;PreviousWidth:=ClientWidth;PreviousHeight:=ClientHeight;
  inherited AutoAdjustLayout(AMode,AFromPPI,AToPPI,AOldFormWidth,ANewFormWidth);
  // Win32 caches owner-drawn variable item heights independently of the font.
  if(FNavigation<>nil)and FNavigation.HandleAllocated then begin
    for I:=0 to FNavigation.Items.Count-1 do begin
      MeasureNavigation(FNavigation,I,H);SendMessageW(FNavigation.Handle,LB_SETITEMHEIGHT,I,H);
    end;
    FNavigation.Invalidate;
  end;
  if(PreviousPPI<>PixelsPerInch)or(PreviousWidth<>ClientWidth)or(PreviousHeight<>ClientHeight)then EnsurePreparationState;
  if not FInitializing and not FPreparingPages and Visible then begin PrepareCurrentPage;SchedulePrewarm;end;
  if not FInitializing then LocalizeUI(Self);
end;
procedure TClockSettingsForm.PaintLogo(Sender:TObject);
var Box:TPaintBox;Stream:TResourceStream;W,H,X,Y:Integer;Scale:Double;
begin
 Box:=TPaintBox(Sender);if(Box.Width<1)or(Box.Height<1)then Exit;
 if FBrandWordmark=nil then begin
  FBrandWordmark:=TPortableNetworkGraphic.Create;
  try
   Stream:=TResourceStream.Create(HInstance,'YOUTMD_WORDMARK',RT_RCDATA);
   try FBrandWordmark.LoadFromStream(Stream);finally Stream.Free;end;
  except FreeAndNil(FBrandWordmark);Exit;end;
 end;
 Scale:=Math.Min(Box.Width/FBrandWordmark.Width,Box.Height/FBrandWordmark.Height);
 W:=Math.Max(1,Round(FBrandWordmark.Width*Scale));H:=Math.Max(1,Round(FBrandWordmark.Height*Scale));
 X:=(Box.Width-W)div 2;Y:=(Box.Height-H)div 2;
 Box.Canvas.StretchDraw(Types.Rect(X,Y,X+W,Y+H),FBrandWordmark);
end;
procedure TClockSettingsForm.MeasureNavigation(Control:TWinControl;Index:Integer;var AHeight:Integer);
begin AHeight:=Scale96ToForm(32);if Index in[0,2,6]then Inc(AHeight,Scale96ToForm(23));if Index=9 then Inc(AHeight,Scale96ToForm(16));end;
procedure TClockSettingsForm.MediaChanged(Sender:TObject);
begin if FMedia<>nil then FHeadCount.Caption:=FMedia.CountCaption;end;
Procedure TClockSettingsForm.NavigationChanged(Sender:TObject;User:Boolean);
Begin
  If FNavigation.ItemIndex<0 Then Exit;
  BeginPageUpdate;
  try
  SetHotkeyEditing(False);
  If IsFileView Then
    Begin
      FPages.ActivePage := FMediaPage;
      FMediaDirty:=True;
    End
  Else FPages.ActivePageIndex := FNavigation.ItemIndex-1;
  UpdatePageVisibility;
  FTitle.Caption := FNavigation.Items[FNavigation.ItemIndex];
  FHeadActions.Visible:=IsFileView;FHeadCount.Visible:=IsFileView;
  if FLiveAction<>nil then FLiveAction.Visible:=False;
  if FMedia<>nil then FMedia.ShowChrome(IsFileView);
  If FSave<>Nil Then
    Begin
      FSave.Visible := Not IsFileView And(FNavigation.ItemIndex<>5);
      FCancel.Visible := FSave.Visible;
      FError.Visible := FSave.Visible;
    End;
  FShare.SetFooterVisible(FNavigation.ItemIndex=5);FAboutBack.Visible:=FNavigation.ItemIndex=9;
  if FAboutBack.Visible then FError.Left:=Scale96ToForm(120)else FError.Left:=Scale96ToForm(10);
  If Assigned(FOnPageChanged)Then FOnPageChanged(Self);
      EnsureMediaLoaded;
      UpdateEditorKeyError;
      if Visible and not FInitializing then PrepareCurrentPage;
  finally EndPageUpdate;end;
  if Visible and not FInitializing then SchedulePrewarm;
End;
procedure TClockSettingsForm.DrawNavigation(Control:TWinControl;Index:Integer;R:TRect;State:TOwnerDrawState);
var C:TCanvas;Ink,Back:TColor;Y,S:Integer;Group:string;TextBox,IconBox:TRect;
begin
  C:=FNavigation.Canvas;C.Brush.Color:=V16Sidebar;C.FillRect(R);Group:='';
  case Index of 0:Group:=Tr('文件管理');2:Group:=Tr('功能设置');6:Group:=Tr('通用');end;
  if Group<>''then begin C.Font.Assign(Font);C.Font.Height:=-Scale96ToForm(11);C.Font.Color:=$A49389;
   if RightToLeftLanguage then begin TextBox:=Types.Rect(R.Left+Scale96ToForm(7),R.Top+Scale96ToForm(2),R.Right-Scale96ToForm(7),R.Top+Scale96ToForm(20));V16TextOut(C,Group,TextBox,DT_RIGHT or DT_SINGLELINE);end
   else C.TextOut(R.Left+Scale96ToForm(7),R.Top+Scale96ToForm(2),Group);Inc(R.Top,Scale96ToForm(23));end;
  if Index=9 then begin C.Pen.Color:=V16Border;C.Line(R.Left,R.Top+Scale96ToForm(7),R.Right,R.Top+Scale96ToForm(7));Inc(R.Top,Scale96ToForm(16));end;
  Back:=V16Sidebar;Ink:=$756153;if LCLType.odSelected in State then begin Back:=V16Selection;Ink:=V16SelectedInk;end;
  C.Brush.Color:=Back;C.Pen.Style:=psClear;C.RoundRect(R.Left+1,R.Top+1,R.Right-1,R.Bottom-1,10,10);C.Pen.Style:=psSolid;S:=Scale96ToForm(17);Y:=R.Top+(R.Bottom-R.Top-S)div 2;
  IconBox:=Types.Rect(R.Left+Scale96ToForm(5),Y,R.Left+Scale96ToForm(5)+S,Y+S);if RightToLeftLanguage then IconBox:=Types.Rect(R.Right-Scale96ToForm(5)-S,Y,R.Right-Scale96ToForm(5),Y+S);
  DrawV16Icon(C,IconBox,Index,Ink);
  C.Font.Assign(Font);C.Font.Height:=-Scale96ToForm(12);C.Font.Color:=Ink;if LCLType.odSelected in State then C.Font.Style:=[fsBold];
  TextBox:=Types.Rect(R.Left+Scale96ToForm(27),R.Top,R.Right-Scale96ToForm(5),R.Bottom);
  if RightToLeftLanguage then TextBox:=Types.Rect(R.Left+Scale96ToForm(5),R.Top,R.Right-Scale96ToForm(27),R.Bottom);
  if CurrentLanguage<>alSimplifiedChinese then while(C.TextWidth(FNavigation.Items[Index])>TextBox.Right-TextBox.Left)and(C.Font.Height< -Scale96ToForm(10))do C.Font.Height:=C.Font.Height+1;
  V16TextOut(C,FNavigation.Items[Index],TextBox,DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);

end;
Procedure TClockSettingsForm.Accept(Sender:TObject);

Var C: TDesktopToolsConfig;
  Err,LanguagePreference:string;LanguageChanged:Boolean;SourceLanguage:TAppLanguage;
Begin
  Try
    C := ToolsValue;
    If Not ValidateToolsConfig(C,Err)Then raise Exception.Create(Err);
      if not EditorKeysValid(C,Err)then raise Exception.Create(Err);
    Case FNavigation.ItemIndex Of
      5: FShare.Save;
      6: FCursors.Save;
      7: FClocks.Save;
        8: FEditorKeys.Save;
    End;
    FTools := C;
    if(FAutoStart.Checked<>FAutoStartOriginal)or(FAutoStart.Checked and ApplicationAutoStartNeedsUpdate)then begin SaveApplicationAutoStart(FAutoStart.Checked);FAutoStartOriginal:=FAutoStart.Checked;end;
    If Assigned(FOnApply)Then FOnApply(Self)
    Else SaveToolsConfig(C);
    LanguagePreference:='system';if(FLanguage.ItemIndex>=1)and(FLanguage.ItemIndex<=Length(LanguageCodes))then LanguagePreference:=LanguageCodes[TAppLanguage(FLanguage.ItemIndex-1)];
    LanguageChanged:=LanguagePreference<>FLanguageOriginal;
    if LanguageChanged then begin
      SaveLanguagePreference(LanguagePreference);FLanguageOriginal:=LanguagePreference;SourceLanguage:=CurrentLanguage;
      SelectApplicationLanguage(LanguagePreference);InitializeDialogLanguage;
      RelocalizeApplicationUI(SourceLanguage);RefreshLanguage(SourceLanguage);
      if Assigned(FOnLanguageChanged)then FOnLanguageChanged(Self,SourceLanguage);
    end;
    FError.Caption := Tr('已保存');
    FError.Hint:=FError.Caption;FError.ShowHint:=True;
  Except
    on E: Exception Do
          Begin
            FError.Caption := E.Message;
            MessageDlg(E.Message,mtError,[mbOK],0);
          End;
End;
End;
Procedure TClockSettingsForm.Cancel(Sender:TObject);
Begin
    FAutoStart.Checked:=FAutoStartOriginal;
    SelectLanguageChoice(FLanguageOriginal);
    FCursors.CancelChanges;FClocks.CancelChanges;DiscardEditorKeys;
  If Assigned(FOnCancel)Then FOnCancel(Self)
  Else Close;
End;
Procedure TClockSettingsForm.HotkeyChanged(Sender:TObject);
var I:Integer;
begin
 if FSync then Exit;FSync:=True;
 try
  for I:=0 to 5 do begin
   if Sender=FHotkeyFields[I]then SelectHotkey(FHotkeyFields[I+6],GlobalHotkeyChoiceValue(FHotkeyFields[I].Text))
   else if Sender=FHotkeyFields[I+6]then SelectHotkey(FHotkeyFields[I],GlobalHotkeyChoiceValue(FHotkeyFields[I+6].Text));
  end;
 finally FSync:=False;end;
 UpdateEditorKeyError;
end;
Function TClockSettingsForm.Value: TClockConfig;
Begin
  Result := FValue;
End;
Function TClockSettingsForm.ToolsValue: TDesktopToolsConfig;
Begin
  Result := FTools;
  Result.ScreenshotKey := GlobalHotkeyChoiceValue(FShotKey.Text);
  Result.RecordKey := GlobalHotkeyChoiceValue(FRecordKey.Text);
  Result.RecordStopKey:=GlobalHotkeyChoiceValue(FRecordStopKey.Text);Result.RecordPauseKey:=GlobalHotkeyChoiceValue(FRecordPauseKey.Text);
  Result.LiveKey := GlobalHotkeyChoiceValue(FLiveKey.Text);Result.LiveStopKey:=GlobalHotkeyChoiceValue(FLiveStopKey.Text);
  Result.ScreenshotDir := Trim(FShotDir.Text);
  Result.RecordDir := Trim(FRecordDir.Text);
  Result.LiveDrawingDir:=Trim(FLiveDrawingDir.Text);Result.LiveDrawingAutoSave:=FSaveLiveDrawing.Checked;
  Result.RecordFPS := StrToIntDef(FRecordFPSSelect.Text,FRecordFPS.Value);
  Result.RecordCursor := FRecordCursor.Checked;
  if FRecordAudioSelect.ItemIndex in[0..3]then Result.RecordAudio:=TRecordingAudioSource(FRecordAudioSelect.ItemIndex)else Result.RecordAudio:=rasNone;
  Result.SaveScreenshotHistory := FHistory.Checked;
  Result.LivePort := FLivePort.Value;
  Result.LiveFPS := FLiveFPS.Value;
  Result.LiveQuality := FLiveQuality.Value;
  Result.LiveMaxViewers := FLiveMaxViewers.Value;
  Result.LiveRemoteControl:=FLiveRemoteControl.Checked;Result.LivePasteAllowed:=FLivePasteAllowed.Checked;
  Result.LiveAddress:=FLiveInterface.Text;Result.LiveAccessKey:=FLiveAccessKey.Text;
End;
function TClockSettingsForm.LiveValue:TDesktopToolsConfig;
begin
 Result:=LoadToolsConfig;Result.LiveKey:=GlobalHotkeyChoiceValue(FLiveKey.Text);Result.LiveStopKey:=GlobalHotkeyChoiceValue(FLiveStopKey.Text);
 Result.LivePort:=FLivePort.Value;Result.LiveFPS:=FLiveFPS.Value;Result.LiveQuality:=FLiveQuality.Value;Result.LiveMaxViewers:=FLiveMaxViewers.Value;
 Result.LiveRemoteControl:=FLiveRemoteControl.Checked;Result.LivePasteAllowed:=FLivePasteAllowed.Checked;
 Result.LiveAddress:=FLiveInterface.Text;Result.LiveAccessKey:=FLiveAccessKey.Text;
 Result.LiveDrawingDir:=Trim(FLiveDrawingDir.Text);Result.LiveDrawingAutoSave:=FSaveLiveDrawing.Checked;
end;
procedure TClockSettingsForm.LiveActionClicked(Sender:TObject);
var C:TDesktopToolsConfig;Error:string;
begin
 try
  if not Assigned(FOnLiveCommand)then raise Exception.Create(Tr('直播控制尚未连接'));
  if FLivePageState in[lpsStarting,lpsRunning]then begin FOnLiveCommand(Self,lpcStop);Exit;end;
  C:=LiveValue;if not ValidateToolsConfig(C,Error)then raise Exception.Create(Error);
  if not EditorKeysValid(C,Error)then raise Exception.Create(Error);SaveToolsConfig(C);
  FTools.LiveKey:=C.LiveKey;FTools.LiveStopKey:=C.LiveStopKey;FTools.LivePort:=C.LivePort;FTools.LiveFPS:=C.LiveFPS;FTools.LiveQuality:=C.LiveQuality;FTools.LiveMaxViewers:=C.LiveMaxViewers;
  FTools.LiveRemoteControl:=C.LiveRemoteControl;FTools.LivePasteAllowed:=C.LivePasteAllowed;
  FTools.LiveAddress:=C.LiveAddress;FTools.LiveAccessKey:=C.LiveAccessKey;
  FOnLiveCommand(Self,lpcPrepare);
 except on E:Exception do begin FError.Caption:=E.Message;UpdateLiveState(lpsFailed,'',E.Message);end;end;
end;
procedure TClockSettingsForm.LiveCopyClicked(Sender:TObject);
begin
 if not FLiveCopy.Enabled then Exit;
 if not Assigned(FOnLiveCommand)then begin ReportLiveCopyResult(False,Tr('直播控制尚未连接'));Exit;end;
 // The controller owns the current session address. A display field or an
 // unrelated settings draft must not suppress the actual copy command.
 try FOnLiveCommand(Self,lpcCopy);
 except on E:Exception do ReportLiveCopyResult(False,E.Message);end;
end;
procedure TClockSettingsForm.LiveInterfaceChanged(Sender:TObject);
var Store:TJsonSettings;Preference:string;
begin
 if FInitializing or FLivePreferencesLoading or(FLiveInterface.ItemIndex<0)then Exit;Preference:=FLiveInterface.Text;
 try
  Store:=TJsonSettings.Create('tools');try Store.WriteString('Live','Address',Preference);Store.UpdateFile;finally Store.Free;end;
  FTools.LiveAddress:=Preference;
  if Assigned(FOnLiveCommand)then FOnLiveCommand(Self,lpcInterface);
 except on E:Exception do begin
  FLivePreferencesLoading:=True;try FLiveInterface.ItemIndex:=FLiveInterface.Items.IndexOf(FTools.LiveAddress);finally FLivePreferencesLoading:=False;end;
  FError.Caption:=E.Message;FError.Hint:=E.Message;FError.ShowHint:=True;
 end;end;
end;
procedure TClockSettingsForm.LivePortChanged(Sender:TObject);
var Store:TJsonSettings;Preference:Integer;
begin
 if FInitializing or FLivePreferencesLoading or not TryStrToInt(FLivePort.Text,Preference)or
   (Preference<1024)or(Preference>65535)or(Preference=FTools.LivePort)then Exit;
 try
  Store:=TJsonSettings.Create('tools');try Store.WriteInteger('Live','Port',Preference);Store.UpdateFile;finally Store.Free;end;
  FTools.LivePort:=Preference;if Assigned(FOnLiveCommand)then FOnLiveCommand(Self,lpcInterface);
 except on E:Exception do begin FError.Caption:=E.Message;FError.Hint:=E.Message;FError.ShowHint:=True;end;end;
end;
procedure TClockSettingsForm.LiveAccessKeyChanged(Sender:TObject);
var Store:TJsonSettings;Preference:string;
begin
 if FInitializing or FLivePreferencesLoading then Exit;Preference:=FLiveAccessKey.Text;
 if not ValidLiveAccessKey(Preference)then begin FError.Caption:=Tr('访问密钥最多 64 位，仅支持字母、数字或 - _ . ~；留空不设密码');FError.Hint:=FError.Caption;FError.ShowHint:=True;Exit;end;
 if Preference=FTools.LiveAccessKey then Exit;
 try
  Store:=TJsonSettings.Create('tools');try Store.WriteString('Live','AccessKey',Preference);Store.UpdateFile;finally Store.Free;end;
  FTools.LiveAccessKey:=Preference;if Assigned(FOnLiveCommand)then FOnLiveCommand(Self,lpcInterface);
  FError.Caption:=Tr('密钥下次开播生效');FError.Hint:=FError.Caption;FError.ShowHint:=True;
 except on E:Exception do begin FError.Caption:=E.Message;FError.Hint:=E.Message;FError.ShowHint:=True;end;end;
end;
procedure TClockSettingsForm.LiveRandomKeyClicked(Sender:TObject);
begin
 FLivePreferencesLoading:=True;try FLiveAccessKey.Text:=RandomLiveAccessKey;finally FLivePreferencesLoading:=False;end;
 LiveAccessKeyChanged(FLiveAccessKey);
end;
procedure TClockSettingsForm.LiveAccessKeyDown(Sender:TObject;var Key:Word;Shift:TShiftState);
begin if Key=VK_RETURN then begin LiveAccessKeyChanged(Sender);Key:=0;end;end;
procedure TClockSettingsForm.ReportLiveCopyResult(Success:Boolean;const Detail:string);
begin
 if FError=nil then Exit;
 if Success then begin FError.Caption:=Tr('观看地址已复制');FError.Font.Color:=V16Muted;end
 else begin FError.Caption:=Tr('复制失败：')+Detail;FError.Font.Color:=$4545C8;end;
 FError.Hint:=FError.Caption;FError.ShowHint:=True;
end;
procedure TClockSettingsForm.LiveControlLabelClicked(Sender:TObject);
begin FLiveRemoteControl.Checked:=not FLiveRemoteControl.Checked;end;
procedure TClockSettingsForm.LivePasteLabelClicked(Sender:TObject);
begin FLivePasteAllowed.Checked:=not FLivePasteAllowed.Checked;end;
function TClockSettingsForm.BuildLiveQRCode(const Address:string):TShareQR;
begin Result:=EncodeShareQRCode(Address);end;
procedure TClockSettingsForm.RefreshLiveQRCode(const Address:string);
begin
 if Address<>FLiveQRURL then begin
  FLiveQRURL:=Address;FLiveQRData.Size:=0;FLiveQRData.Modules:=nil;
  if Address<>''then try FLiveQRData:=BuildLiveQRCode(Address);
   except on E:Exception do FLiveQRCode.Hint:=E.Message;end;
  FLiveQRCode.Invalidate;
 end;
 FLiveQRCode.Enabled:=FLiveQRData.Size>0;
 FLiveQRHint.Enabled:=FLiveQRCode.Enabled;
 if FLiveQRCode.Enabled then FLiveQRCode.Hint:=Tr('观看地址')+LineEnding+Address
 else if Address=''then FLiveQRCode.Hint:='';
end;
procedure TClockSettingsForm.PaintLiveQRCode(Sender:TObject);
var X,Y,Step,CodeLeft,CodeTop:Integer;C:TCanvas;
begin
 C:=FLiveQRCode.Canvas;C.Brush.Color:=clWhite;C.FillRect(FLiveQRCode.ClientRect);
 if FLiveQRData.Size=0 then Exit;
 Step:=Min(FLiveQRCode.Width,FLiveQRCode.Height)div(FLiveQRData.Size+8);if Step<1 then Exit;
 CodeLeft:=(FLiveQRCode.Width-(FLiveQRData.Size+8)*Step)div 2+4*Step;
 CodeTop:=(FLiveQRCode.Height-(FLiveQRData.Size+8)*Step)div 2+4*Step;
 C.Brush.Color:=clBlack;
 for Y:=0 to FLiveQRData.Size-1 do for X:=0 to FLiveQRData.Size-1 do if FLiveQRData.Modules[Y*FLiveQRData.Size+X]<>0 then
  C.FillRect(Types.Rect(CodeLeft+X*Step,CodeTop+Y*Step,CodeLeft+(X+1)*Step,CodeTop+(Y+1)*Step));
end;
procedure TClockSettingsForm.UpdateLiveState(State:TLivePageState;const URL,Status:string);
const Names:array[TLivePageState]of string=('未直播','已就绪','正在启动','直播中','未直播');
var Address:string;
begin
 FLivePageState:=State;FLiveStatus.Caption:=Tr(Names[State]);FLiveStatus.Hint:=Tr(Status);
 FLiveStatus.Font.Color:=V16Muted;FLiveStatusBadge.Color:=V16Background;
 if State in[lpsPreparing,lpsStarting]then begin FLiveStatus.Font.Color:=V16Blue;FLiveStatusBadge.Color:=$FFF3ED;end
 else if State=lpsRunning then begin FLiveStatus.Font.Color:=$5E8625;FLiveStatusBadge.Color:=$F1F7EC;end
 else if State=lpsFailed then begin FLiveStatus.Font.Color:=$4545C8;FLiveStatusBadge.Color:=$F1F1FF;end;
 FLiveStatusBadge.Invalidate;
 FLiveAction.Caption:=Tr('开始直播');if State=lpsPreparing then FLiveAction.Caption:=Tr('显示直播框')else if State in[lpsStarting,lpsRunning]then FLiveAction.Caption:=Tr('停止直播');
 Address:=Trim(URL);
 if FLiveURL.Text<>Address then FLiveURL.Text:=Address;
 FLiveCopy.Enabled:=Address<>'';
 RefreshLiveQRCode(Address);
end;
Function TClockSettingsForm.MediaList: TRecordingListForm;
Begin
  If FMedia=Nil Then
    Begin
      FMedia := TRecordingListForm.CreateList(Self);
      FMedia.AutoAdjustLayout(lapAutoAdjustForDPI,FMedia.PixelsPerInch,PixelsPerInch,1,1);
      FMedia.EmbedIn(FMediaPage);
      FMedia.AttachChrome(FHeadActions,FFooter);FMedia.OnCountChanged:=@MediaChanged;
      FMedia.ShowChrome(IsFileView);
    End;
  Result := FMedia;
End;
Function TClockSettingsForm.IsFileView: Boolean;
Begin
  Result := FNavigation.ItemIndex In[0,1];
End;
Procedure TClockSettingsForm.ShowFiles(Kind:TMediaKind;Const Folder,Excluded,SelectedPath:String);
Begin
  BeginPageUpdate;
  try
    SetMediaContext(Folder,Excluded);FMediaSelection:=SelectedPath;FMediaDirty:=True;
    SelectNavigation(1-Ord(Kind));NavigationChanged(Nil,False);
  finally EndPageUpdate;end;
End;
Procedure TClockSettingsForm.SelectSettings;
Begin
  SelectNavigation(2);
  NavigationChanged(Nil,False);
End;
Procedure TClockSettingsForm.SelectToolPage(Index:Integer);
Begin
  SelectNavigation(EnsureRange(Index,0,9));
  NavigationChanged(Nil,False);
End;
Procedure TClockSettingsForm.SelectClock(C:TClockInstance);
Begin
  BeginPageUpdate;
  try SelectNavigation(7);NavigationChanged(Nil,False);If C<>Nil Then FClocks.SelectInstance(C);
  finally EndPageUpdate;end;
End;
Procedure TClockSettingsForm.Browse(Sender:TObject);

Var P: string;
Begin
  case TControl(Sender).Tag of 0:P:=FShotDir.Text;1:P:=FRecordDir.Text;else P:=FLiveDrawingDir.Text;end;
  if SelectDirectory(Tr('保存目录'),'',P)then case TControl(Sender).Tag of 0:FShotDir.Text:=P;1:FRecordDir.Text:=P;else FLiveDrawingDir.Text:=P;end;
End;
Procedure TClockSettingsForm.Install(Sender:TObject);

Var Arg: UnicodeString;
Begin
  Case TComponent(Sender).Tag Of
    1: Arg := 'Recording';
    2: Arg := 'Live';
    Else Arg := 'OCR';
  End;
  ShellExecuteW(Handle,'open',PWideChar(UTF8Decode(ToolsRoot+'\Install-Components.cmd')),PWideChar(Arg),
  PWideChar(UTF8Decode(ToolsRoot)),SW_SHOWNORMAL);
End;
Procedure TClockSettingsForm.OpenLink(Sender:TObject);

Var S: string;
Begin
  S := 'https://github.com/ohnobug/youtmd_tool';
  If TComponent(Sender).Tag=1 Then S := ToolsRoot+'\Start-Here.html'
  Else If TComponent(Sender).Tag=2 Then S := S+'/issues'
  Else If TComponent(Sender).Tag=3 Then S := 'https://youtmd.com';
  ShellExecuteW(Handle,'open',PWideChar(UTF8Decode(S)),nil,nil,SW_SHOWNORMAL);
End;
Procedure TClockSettingsForm.MoveTitle(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
Begin
  If Button=mbLeft Then
    Begin
      Windows.ReleaseCapture;
      SendMessage(Handle,WM_NCLBUTTONDOWN,HTCAPTION,0);
    End;
End;
Procedure TClockSettingsForm.Minimize(Sender:TObject);
Begin
  if FPrewarmTimer<>nil then FPrewarmTimer.Enabled:=False;
  SetHotkeyEditing(False);WindowState:=wsMinimized;
End;
procedure TClockSettingsForm.ShowRestored;
begin
 if WindowState=wsMinimized then WindowState:=wsNormal;
 Show;
end;
procedure TClockSettingsForm.WndProc(var M:TLMessage);
begin
  if M.Msg=WM_SYSCOMMAND then case M.WParam and $FFF0 of
    SC_MINIMIZE:begin Minimize(nil);M.Result:=0;Exit;end;
    SC_MAXIMIZE:begin M.Result:=0;Exit;end;
  end;
  inherited WndProc(M);
  if(M.Msg=WM_SHOWWINDOW)and(M.WParam<>0)and not FInitializing and not Visible and not FNativeRestoreQueued and not(csDestroying in ComponentState)then begin
    FNativeRestoreQueued:=True;Application.QueueAsyncCall(@SynchronizeNativeRestore,0);
  end;
End;
End.
