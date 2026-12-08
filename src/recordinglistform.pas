unit RecordingListForm;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls,
  LCLIntf, Windows, ShellAPI, Dialogs, Menus,RecordingLibrary, MediaMetadata, Types, LCLType, LMessages, V16Style;
type
  TRecordingListForm=class(TForm)
  private
    FLibrary:TRecordingLibrary;
    FList:TListView;
    FFolder,FExcluded:string;
    FSubtitle,FEmpty:TLabel;
    FPlay,FShowFile:TButton;
    FTabs:TTabControl;
    FHeader:TPanel;
    FBottom:TPanel;FRefresh:TButton;FTableHeader:TPaintBox;FRowImages:TImageList;
    FCountCaption:string;FOnCountChanged:TNotifyEvent;
    FReloadCount,FScanCount:Integer;
    FLayoutColumns:Boolean;
    FColumnsClientWidth,FColumnsPPI:Integer;
    FMenu:TPopupMenu;FOpenMenu,FShowFileMenu,FDeleteMenu,FPropertiesMenu,FGIFMenu:TMenuItem;
    FDeletePressed:string;FDeleteHover:Integer;FLastPointer:TPoint;FSuppressOpenUntil:QWord;FDeleting:Boolean;
    function CanUseFile(const Path:string):Boolean;
    function ItemAtPoint(const P:TPoint):TListItem;
    function DeleteBounds(Item:TListItem):TRect;
    function DeleteItemAt(const P:TPoint):TListItem;
    function HitDelete(const P:TPoint):Boolean;
    procedure ListMouseDown(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
    procedure ListMouseUp(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
    procedure ListMouseMove(Sender:TObject;Shift:TShiftState;X,Y:Integer);
    procedure ListDoubleClick(Sender:TObject);
    procedure ListKeyDown(Sender:TObject;var Key:Word;Shift:TShiftState);
    procedure ListContext(Sender:TObject;MousePos:TPoint;var Handled:Boolean);
    procedure PrepareActions(Sender:TObject);
    procedure DeleteSelected(Sender:TObject);
    procedure PropertiesClicked(Sender:TObject);
    procedure GIFClicked(Sender:TObject);
    procedure EnsureColumns(Sender:TObject);
    procedure LayoutColumns(Sender:TObject);
    procedure PaintTableHeader(Sender:TObject);
    procedure DrawRow(Sender:TCustomListView;Item:TListItem;R:TRect;State:TOwnerDrawState);
  private
    FSearch:TEdit;FSearchPanel:TPanel;FMeta:TMetadataThread;FMetaTimer:TTimer;
    procedure SearchChanged(Sender:TObject);
    procedure MetadataReady(Sender:TObject);
    procedure RefreshClicked(Sender:TObject);
    procedure PlayClicked(Sender:TObject);
    procedure ShowFileClicked(Sender:TObject);
    procedure SelectionChanged(Sender:TObject; Item:TListItem; Selected:Boolean);
    procedure CloseList(Sender:TObject; var CloseAction:TCloseAction);
    procedure TabChanged(Sender:TObject);
    function SelectedFile:string;
  protected
    function ConfirmDelete(const Path:string):Boolean;virtual;
    function RecycleFile(const Path:string;out Error:string):Boolean;virtual;
    function LaunchFile(const Path:string;Properties:Boolean;out Error:string):Boolean;virtual;
    procedure ShowActionError(const Error:string);virtual;
    procedure ConvertToGIF(const Path:string);virtual;
  public
    constructor CreateList(AOwner:TComponent=nil);
    destructor Destroy; override;
    procedure Reload(const Folder,ExcludedFile,SelectedPath:string);
    procedure AddCompleted(const Path:string; DurationMS:QWord; ImageWidth,ImageHeight:Integer);
    procedure SelectKind(Kind:TMediaKind);
    procedure EmbedIn(Host:TWinControl);
    procedure AttachChrome(Head,Footer:TWinControl);
    procedure ShowChrome(Value:Boolean);
    procedure RefreshViewport;
    procedure RefreshLanguage(SourceLanguage:TAppLanguage);
    property CountCaption:string read FCountCaption;
    property OnCountChanged:TNotifyEvent read FOnCountChanged write FOnCountChanged;
    property CurrentFile:string read SelectedFile;
    property ReloadCount:Integer read FReloadCount;
    property ScanCount:Integer read FScanCount;
  end;
implementation
uses AppConfig, ToolsConfig,CommCtrl,MediaShellActions,I18nUI,VideoGIFDialog;
type
  TMediaHitTest=function(const P:TPoint):Boolean of object;
  TMediaListView=class(TV16ListView)
  public OnViewportReady:TNotifyEvent;OnActionHit:TMediaHitTest;NativeProcedure:WNDPROC;ActionDown:Boolean;
  protected procedure WndProc(var M:TLMessage);override;
    procedure CreateWnd;override;procedure DestroyWnd;override;
  end;
function MediaListProcedure(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var View:TMediaListView;P:TPoint;Hit:Boolean;Root:HWND;
begin
 View:=TMediaListView(GetPropW(Wnd,'OWC.MediaActionList'));if View=nil then Exit(DefWindowProcW(Wnd,Msg,WP,LP));
 if View.ScrollbarDragging then Exit(CallWindowProcW(View.NativeProcedure,Wnd,Msg,WP,LP));
 P:=Types.Point(SmallInt(Word(LP and $FFFF)),SmallInt(Word((LP shr 16)and $FFFF)));
 Hit:=False;if(Msg=WM_LBUTTONDOWN)or(Msg=WM_LBUTTONUP)or(Msg=WM_LBUTTONDBLCLK)or(Msg=WM_MOUSEMOVE)then if Assigned(View.OnActionHit)then Hit:=View.OnActionHit(P);
 if(Msg=WM_LBUTTONDOWN)and Hit then begin
  View.ActionDown:=True;
  // Real gestures in the active workspace capture normally. Offscreen posted
  // regression messages never take the user's focus or mouse capture.
  Root:=GetAncestor(Wnd,2);if GetForegroundWindow=Root then begin Windows.SetFocus(Wnd);Windows.SetCapture(Wnd);end;
  if Assigned(View.OnMouseDown)then View.OnMouseDown(View,mbLeft,[],P.X,P.Y);Exit(0);
 end;
 if(Msg=WM_LBUTTONUP)and View.ActionDown then begin
  View.ActionDown:=False;if Windows.GetCapture=Wnd then Windows.ReleaseCapture;
  if Assigned(View.OnMouseUp)then View.OnMouseUp(View,mbLeft,[],P.X,P.Y);Exit(0);
 end;
 if(Msg=WM_LBUTTONDBLCLK)and Hit then Exit(0);
 if(Msg=WM_MOUSEMOVE)and(View.ActionDown or Hit)then begin
  if Assigned(View.OnMouseMove)then begin if View.ActionDown then View.OnMouseMove(View,[ssLeft],P.X,P.Y)else View.OnMouseMove(View,[],P.X,P.Y);end;Exit(0);
 end;
 if(Msg=WM_CAPTURECHANGED)and View.ActionDown then begin
  View.ActionDown:=False;if Assigned(View.OnMouseUp)then View.OnMouseUp(View,mbLeft,[],-32768,-32768);
 end;
 Result:=CallWindowProcW(View.NativeProcedure,Wnd,Msg,WP,LP);
end;
procedure TMediaListView.CreateWnd;
begin inherited;SetPropW(Handle,'OWC.MediaActionList',THandle(Self));NativeProcedure:=Windows.WNDPROC(SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(@MediaListProcedure)));end;
procedure TMediaListView.DestroyWnd;
begin
 if HandleAllocated then begin if Assigned(NativeProcedure)then SetWindowLongPtrW(Handle,GWLP_WNDPROC,PtrInt(NativeProcedure));RemovePropW(Handle,'OWC.MediaActionList');end;
 NativeProcedure:=nil;ActionDown:=False;inherited;
end;
procedure TMediaListView.WndProc(var M:TLMessage);
begin
  if(M.Msg=LM_PAINT)and Assigned(OnViewportReady)then OnViewportReady(Self);
  inherited WndProc(M);
end;
constructor TRecordingListForm.CreateList(AOwner:TComponent);
var L:TLabel; Panel:TPanel; B:TButton;
  procedure Column(const Caption:string; Width:Integer);
  var C:TListColumn;
  begin C:=FList.Columns.Add; C.Caption:=Caption; C.Width:=Width; end;
begin
  inherited CreateNew(AOwner); Caption:=Tr('截图与录像'); Position:=poScreenCenter;FDeleteHover:=-1;
  ClientWidth:=840; ClientHeight:=520; Color:=V16Background; Font.Name:='Microsoft YaHei UI'; Font.Size:=10;
  Constraints.MinWidth:=720; Constraints.MinHeight:=400; OnClose:=@CloseList;
  FLibrary:=TRecordingLibrary.Create(ConfigFileName);
  Panel:=TPanel.Create(Self); Panel.Parent:=Self; Panel.Align:=alTop; Panel.Height:=100; Panel.BevelOuter:=bvNone;Panel.ParentBackground:=False;
  FHeader:=Panel;
  L:=TLabel.Create(Self); L.Parent:=Panel; L.Caption:=Tr('截图与录像'); L.Font.Size:=20; L.Font.Style:=[fsBold]; L.SetBounds(24,16,280,32);
  FSubtitle:=TLabel.Create(Self); FSubtitle.Parent:=Panel; FSubtitle.SetBounds(24,60,680,24); FSubtitle.Font.Color:=$00675B51; FSubtitle.AutoSize:=False;
  FSearchPanel:=TPanel.Create(Self);FSearchPanel.Parent:=Self;FSearchPanel.Align:=alTop;FSearchPanel.Height:=38;FSearchPanel.BevelOuter:=bvNone;FSearchPanel.ParentBackground:=False;
  FSearch:=V16Edit(Self,FSearchPanel,'',8,4,290);FSearch.TextHint:=Tr('搜索文件名');FSearch.OnChange:=@SearchChanged;
  Panel:=TPanel.Create(Self); Panel.Parent:=Self; Panel.Align:=alBottom; Panel.Height:=48; Panel.BevelOuter:=bvNone;FBottom:=Panel;Panel.Color:=clWhite;Panel.ParentBackground:=False;
  FPlay:=TV16Button.Create(Self); FPlay.Parent:=Panel; FPlay.Caption:=Tr('播放录像'); FPlay.SetBounds(510,9,72,31); FPlay.OnClick:=@PlayClicked;TV16Button(FPlay).Primary:=True;
  FShowFile:=TV16Button.Create(Self); FShowFile.Parent:=Panel; FShowFile.Caption:=Tr('在文件夹中显示'); FShowFile.SetBounds(393,9,111,31); FShowFile.OnClick:=@ShowFileClicked;
  B:=TV16Button.Create(Self); B.Parent:=Panel; B.Caption:=Tr('刷新'); B.SetBounds(258,10,51,31); B.OnClick:=@RefreshClicked;FRefresh:=B;
  FTabs:=TTabControl.Create(Self); FTabs.Parent:=Self; FTabs.Align:=alTop; FTabs.Height:=38;
  FTabs.Tabs.Add(Tr('截图')); FTabs.Tabs.Add(Tr('录像')); FTabs.TabIndex:=0; FTabs.OnChange:=@TabChanged;
  FList:=TMediaListView.Create(Self);FList.Name:='MediaFiles'; FList.Parent:=Self; FList.Align:=alClient; FList.BorderSpacing.Around:=0;FList.Color:=V16Background;FList.BorderStyle:=bsNone;FList.Font.Name:='Microsoft YaHei UI';FList.Font.Height:=-12;
  FList.ShowColumnHeaders:=False;FList.OwnerDraw:=True;FList.OnDrawItem:=@DrawRow;
  FRowImages:=TImageList.Create(Self);FRowImages.Width:=1;FRowImages.Height:=34;FList.SmallImages:=FRowImages;
  FTableHeader:=TPaintBox.Create(Self);FTableHeader.Parent:=Self;FTableHeader.Align:=alTop;FTableHeader.Height:=35;FTableHeader.OnPaint:=@PaintTableHeader;
  FList.ViewStyle:=vsReport; FList.RowSelect:=True; FList.ReadOnly:=True; FList.HideSelection:=False;
  FList.OnDblClick:=@ListDoubleClick; FList.OnSelectItem:=@SelectionChanged;
  FList.OnMouseDown:=@ListMouseDown;FList.OnMouseUp:=@ListMouseUp;FList.OnMouseMove:=@ListMouseMove;FList.OnContextPopup:=@ListContext;FList.OnKeyDown:=@ListKeyDown;
  FMenu:=TPopupMenu.Create(Self);FMenu.Name:='MediaActions';FMenu.OnPopup:=@PrepareActions;FList.PopupMenu:=FMenu;
  FOpenMenu:=TMenuItem.Create(Self);FOpenMenu.Name:='MediaOpen';FOpenMenu.Caption:=Tr('打开');FOpenMenu.OnClick:=@PlayClicked;FMenu.Items.Add(FOpenMenu);
  FShowFileMenu:=TMenuItem.Create(Self);FShowFileMenu.Name:='MediaShowFile';FShowFileMenu.Caption:=Tr('打开文件目录');FShowFileMenu.OnClick:=@ShowFileClicked;FMenu.Items.Add(FShowFileMenu);
  FGIFMenu:=TMenuItem.Create(Self);FGIFMenu.Name:='MediaConvertGIF';FGIFMenu.Caption:=Tr('转换为 GIF…');FGIFMenu.OnClick:=@GIFClicked;FGIFMenu.Visible:=False;FMenu.Items.Add(FGIFMenu);
  FDeleteMenu:=TMenuItem.Create(Self);FDeleteMenu.Name:='MediaDelete';FDeleteMenu.Caption:=Tr('删除');FDeleteMenu.OnClick:=@DeleteSelected;FMenu.Items.Add(FDeleteMenu);
  FPropertiesMenu:=TMenuItem.Create(Self);FPropertiesMenu.Name:='MediaProperties';FPropertiesMenu.Caption:=Tr('属性');FPropertiesMenu.OnClick:=@PropertiesClicked;FMenu.Items.Add(FPropertiesMenu);
  Column(Tr('文件名'),285);Column(Tr('保存时间'),118);Column(Tr('大小'),78);Column(Tr('画面'),85);Column(Tr('操作'),64);FList.OnResize:=@EnsureColumns;
  TMediaListView(FList).OnViewportReady:=@EnsureColumns;
  TMediaListView(FList).OnActionHit:=@HitDelete;
  FEmpty:=TLabel.Create(Self); FEmpty.Parent:=FList;
  FEmpty.SetBounds(24,72,600,30); FEmpty.Font.Color:=$00675B51;
  FMetaTimer:=TTimer.Create(Self);FMetaTimer.Interval:=250;FMetaTimer.OnTimer:=@MetadataReady;
end;
procedure TRecordingListForm.EnsureColumns(Sender:TObject);
var R:TRect;I,Total,N:Integer;
begin
  if FLayoutColumns or(FList=nil)or(csDestroying in ComponentState)or not FList.HandleAllocated then Exit;
  if not Windows.GetClientRect(FList.Handle,R)or(R.Right<=1)then Exit;
  N:=5+Ord(FTabs.TabIndex=1);Total:=0;
  for I:=0 to FList.Columns.Count-1 do Inc(Total,FList.Columns[I].Width);
  // LCL OnResize can run before Win32 has applied its final child bounds.
  // Reconcile again after native sizing and before painting, without a reload.
  if(FColumnsClientWidth<>R.Right)or(FColumnsPPI<>PixelsPerInch)or(FList.Columns.Count<>N)or(Abs(Total-(R.Right-1))>1)then LayoutColumns(nil);
end;
procedure TRecordingListForm.LayoutColumns(Sender:TObject);
var R:TRect;I,W,Fixed,NameWidth,N:Integer;Widths:array[0..5]of Integer;Recording:Boolean;
  procedure Column(const Caption:string);
  begin FList.Columns.Add.Caption:=Caption;end;
begin
  if FLayoutColumns or(FList=nil)then Exit;FLayoutColumns:=True;
  try
    if FRowImages.Height<>Scale96ToForm(34)then FRowImages.Height:=Scale96ToForm(34);
    Recording:=FTabs.TabIndex=1;N:=5+Ord(Recording);
    FList.Columns.BeginUpdate;
    try
      if FList.Columns.Count<>N then begin
        FList.Columns.Clear;Column(Tr('文件名'));Column(Tr('保存时间'));if Recording then Column(Tr('时长'));Column(Tr('大小'));Column(Tr('画面'));Column(Tr('操作'));
      end;
      W:=FList.ClientWidth;if FList.HandleAllocated and Windows.GetClientRect(FList.Handle,R)then W:=R.Right-R.Left;
      FColumnsClientWidth:=W;FColumnsPPI:=PixelsPerInch;
      W:=Max(1,W-1);Widths[1]:=Scale96ToForm(118);
      if Recording then begin Widths[2]:=Scale96ToForm(59);Widths[3]:=Scale96ToForm(78);Widths[4]:=Scale96ToForm(85);end
      else begin Widths[2]:=Scale96ToForm(78);Widths[3]:=Scale96ToForm(85);end;
      Widths[N-1]:=Scale96ToForm(64);
      Fixed:=0;for I:=1 to N-1 do Inc(Fixed,Widths[I]);NameWidth:=Max(1,W-Fixed);
      if NameWidth<Scale96ToForm(100)then begin
        NameWidth:=Min(W,Scale96ToForm(100));for I:=1 to N-1 do Widths[I]:=Max(0,Int64(Widths[I])*(W-NameWidth)div Max(1,Fixed));
      end;
      Fixed:=0;for I:=1 to N-1 do Inc(Fixed,Widths[I]);NameWidth:=Max(1,W-Fixed);
      FList.Columns[0].Width:=NameWidth;for I:=1 to N-1 do FList.Columns[I].Width:=Widths[I];
    finally FList.Columns.EndUpdate;end;
    if FTableHeader<>nil then FTableHeader.Invalidate;
  finally FLayoutColumns:=False;end;
end;
procedure TRecordingListForm.AttachChrome(Head,Footer:TWinControl);
begin
  FSearchPanel.Parent:=Head;FSearchPanel.Align:=alClient;FSearchPanel.Color:=V16Background;
  FSearch.Parent.SetBounds(0,0,Scale96ToForm(125),Scale96ToForm(31));FSearch.SetBounds(Scale96ToForm(9),Scale96ToForm(6),Scale96ToForm(107),Scale96ToForm(19));FSearch.Font.Name:='Microsoft YaHei UI';FSearch.Font.Height:=-Scale96ToForm(13);
  FRefresh.Parent:=FSearchPanel;FRefresh.SetBounds(Scale96ToForm(131),0,Scale96ToForm(51),Scale96ToForm(31));FRefresh.Font.Assign(FSearch.Font);
  FBottom.Parent:=Footer;FBottom.Align:=alClient;Font.Name:='Microsoft YaHei UI';Font.Height:=-Scale96ToForm(13);
  FBottom.SendToBack;
end;
procedure TRecordingListForm.ShowChrome(Value:Boolean);
begin FBottom.Visible:=Value;end;
procedure TRecordingListForm.RefreshViewport;
begin Realign;EnsureColumns(nil);end;
procedure TRecordingListForm.RefreshLanguage(SourceLanguage:TAppLanguage);
begin
 RelocalizeUI(Self,SourceLanguage);
 FCountCaption:=IntToStr(FList.Items.Count)+Tr(' 个文件');
 if FTabs.TabIndex=0 then begin
  FEmpty.Caption:=Tr('暂无截屏文件');FPlay.Caption:=Tr('打开图片');
  FSubtitle.Caption:=Format(Tr('%d 张截图  ·  %s'),[FList.Items.Count,LoadToolsConfig.ScreenshotDir]);
 end else begin
  FEmpty.Caption:=Tr('暂无录像文件');FPlay.Caption:=Tr('播放录像');
  FSubtitle.Caption:=Format(Tr('%d 个录像  ·  %s'),[FList.Items.Count,FFolder]);
 end;
 if Assigned(FOnCountChanged)then FOnCountChanged(Self);FTableHeader.Invalidate;FList.Invalidate;
end;
procedure TRecordingListForm.PaintTableHeader(Sender:TObject);
var I,X,W:Integer;R:TRect;C:TCanvas;
begin
  EnsureColumns(nil);
  C:=FTableHeader.Canvas;C.Brush.Color:=$FCF9F8;C.FillRect(FTableHeader.ClientRect);C.Font.Name:=UIFontName;C.Font.Height:=-Scale96ToForm(12);C.Font.Color:=$978377;X:=0;
  for I:=0 to FList.ColumnCount-1 do begin W:=FList.Column[I].Width;R:=Types.Rect(X+Scale96ToForm(10),0,X+W-5,FTableHeader.Height);V16TextOut(C,FList.Column[I].Caption,R,DT_LEFT or DT_VCENTER or DT_SINGLELINE);Inc(X,W);end;
  C.Pen.Color:=$F5F0ED;C.Line(0,FTableHeader.Height-1,FTableHeader.Width,FTableHeader.Height-1);
end;
procedure TRecordingListForm.DrawRow(Sender:TCustomListView;Item:TListItem;R:TRect;State:TOwnerDrawState);
var C:TCanvas;X,W,I,IconSize,IconY:Integer;CellText:string;TextR:TRect;
begin
  C:=FList.Canvas;C.Brush.Color:=clWhite;if Item.Selected then C.Brush.Color:=$FFF3ED;C.FillRect(R);C.Font.Assign(FList.Font);C.Font.Height:=FList.Font.Height;C.Font.Color:=V16Text;X:=0;
  for I:=0 to FList.ColumnCount-1 do begin
    W:=FList.Column[I].Width;TextR:=Types.Rect(X+Scale96ToForm(10),R.Top,X+W-Scale96ToForm(8),R.Bottom);
    if I=0 then begin CellText:=Item.Caption;IconSize:=Min(Scale96ToForm(16),Max(1,R.Bottom-R.Top-4));IconY:=R.Top+(R.Bottom-R.Top-IconSize)div 2;
      DrawV16Icon(C,Types.Rect(TextR.Left,IconY,TextR.Left+IconSize,IconY+IconSize),Ord(FTabs.TabIndex=0),V16Blue);Inc(TextR.Left,Scale96ToForm(24));end
    else if I-1<Item.SubItems.Count then CellText:=Item.SubItems[I-1]else CellText:='';
    if I=FList.ColumnCount-1 then begin
      TextR:=DeleteBounds(Item);C.Brush.Color:=$FAF6F4;C.Pen.Color:=$E8DEDA;if Item.Index=FDeleteHover then C.Brush.Color:=$EAE6FF;
      C.RoundRect(TextR,Scale96ToForm(5),Scale96ToForm(5));C.Font.Color:=$4541CA;V16TextOut(C,Tr('删除'),TextR,DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);C.Font.Color:=V16Text;
    end else V16TextOut(C,CellText,TextR,DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);Inc(X,W);
  end;C.Pen.Color:=$F5F0ED;C.Line(0,R.Bottom-1,FList.Width,R.Bottom-1);
end;
destructor TRecordingListForm.Destroy;
begin if FMeta<>nil then begin FMeta.Terminate;FMeta.WaitFor;FMeta.Free;end;FList.OnSelectItem:=nil; FList.Items.Clear; FLibrary.Free; inherited Destroy; end;
procedure TRecordingListForm.EmbedIn(Host:TWinControl);
begin
  BorderStyle:=bsNone; Constraints.MinWidth:=0; Constraints.MinHeight:=0;
  Position:=poDesigned; Parent:=Host; Align:=alClient; ShowInTaskbar:=stNever;
  FHeader.Hide; FTabs.Hide; Show;
end;
function TRecordingListForm.SelectedFile:string;
begin Result:=''; if(FList.Selected<>nil)and(FList.Selected.Data<>nil)then Result:=TRecordingEntry(FList.Selected.Data).FileName;end;
procedure TRecordingListForm.SelectionChanged(Sender:TObject; Item:TListItem; Selected:Boolean);
begin FPlay.Enabled:=CanUseFile(SelectedFile); FShowFile.Enabled:=FPlay.Enabled;end;
procedure TRecordingListForm.CloseList(Sender:TObject; var CloseAction:TCloseAction);
begin CloseAction:=caHide; end;
procedure TRecordingListForm.AddCompleted(const Path:string; DurationMS:QWord; ImageWidth,ImageHeight:Integer);
begin FLibrary.Add(Path,DurationMS,ImageWidth,ImageHeight); end;
procedure TRecordingListForm.SelectKind(Kind:TMediaKind);
begin FTabs.OnChange:=nil; FTabs.TabIndex:=Ord(Kind); FTabs.OnChange:=@TabChanged;FGIFMenu.Visible:=Kind=mkRecording;LayoutColumns(nil);end;
procedure TRecordingListForm.TabChanged(Sender:TObject);
begin if FFolder<>'' then Reload(FFolder,FExcluded,''); end;
procedure TRecordingListForm.Reload(const Folder,ExcludedFile,SelectedPath:string);
var I:Integer; E:TRecordingEntry; Item:TListItem; Seconds:QWord; Config:TDesktopToolsConfig;Selection:string;
begin
  FList.HandleNeeded;
  Inc(FReloadCount);Selection:=SelectedPath;if Selection=''then Selection:=SelectedFile;
  FFolder:=Folder; FExcluded:=ExcludedFile;
  FList.Items.BeginUpdate;
  FList.OnSelectItem:=nil;
  try
    // Clear only after redraw is suspended, before Refresh can remove entries
    // that the previous native rows referenced through Data.
    FList.Items.Clear;
    Inc(FScanCount);FLibrary.Refresh(Folder,ExcludedFile);
    Config:=LoadToolsConfig;
    if not SameText(ExcludeTrailingPathDelimiter(ExpandFileName(Folder)),ExcludeTrailingPathDelimiter(ExpandFileName(Config.ScreenshotDir)))then begin
      Inc(FScanCount);FLibrary.Refresh(Config.ScreenshotDir,ExcludedFile);
    end;
    for I:=0 to FLibrary.Count-1 do
    begin
      E:=FLibrary[I];if Ord(E.Kind)<>FTabs.TabIndex then Continue;
      if(FSearch.Text<>'')and(Pos(LowerCase(FSearch.Text),LowerCase(ExtractFileName(E.FileName)))=0)then Continue;
      Item:=FList.Items.Add; Item.Caption:=ExtractFileName(E.FileName); Item.Data:=E;
      Item.SubItems.Add(FormatDateTime('mm-dd hh:nn',E.Modified)); Seconds:=E.DurationMS div 1000;
      if E.Kind=mkRecording then begin if E.DurationMS>0 then Item.SubItems.Add(Format('%.2d:%.2d',[Seconds div 60,Seconds mod 60]))else Item.SubItems.Add('—');end;
      Item.SubItems.Add(FormatFloat('0.0',E.Size/1024/1024)+' MB');
      if E.Width>0 then Item.SubItems.Add(Format('%d × %d',[E.Width,E.Height])) else Item.SubItems.Add('—');
      Item.SubItems.Add('');
      if SameText(E.FileName,Selection) then Item.Selected:=True;
    end;
    if (FList.Selected=nil)and(FList.Items.Count>0) then FList.Items[0].Selected:=True;
  if FTabs.TabIndex=0 then
  begin FEmpty.Caption:=Tr('暂无截屏文件'); FPlay.Caption:=Tr('打开图片'); FSubtitle.Caption:=Format(Tr('%d 张截图  ·  %s'),[FList.Items.Count,Config.ScreenshotDir]); end
  else begin FEmpty.Caption:=Tr('暂无录像文件'); FPlay.Caption:=Tr('播放录像'); FSubtitle.Caption:=Format(Tr('%d 个录像  ·  %s'),[FList.Items.Count,Folder]); end;
  FCountCaption:=IntToStr(FList.Items.Count)+Tr(' 个文件');if Assigned(FOnCountChanged)then FOnCountChanged(Self);
  FEmpty.Visible:=FList.Items.Count=0; FPlay.Enabled:=SelectedFile<>''; FShowFile.Enabled:=FPlay.Enabled;
  finally FList.OnSelectItem:=@SelectionChanged;FList.Items.EndUpdate;LayoutColumns(nil);end;
  if FMeta=nil then begin
    FMeta:=TMetadataThread.Create;
    for I:=0 to FLibrary.Count-1 do if(FLibrary[I].Width=0)and(FLibrary[I].Size>100)then begin
      SetLength(FMeta.Items,Length(FMeta.Items)+1);FMeta.Items[High(FMeta.Items)].Path:=FLibrary[I].FileName;
    end;
    if Length(FMeta.Items)=0 then FreeAndNil(FMeta)else FMeta.Start;
  end;
end;
procedure TRecordingListForm.SearchChanged(Sender:TObject);
begin if FFolder<>'' then Reload(FFolder,FExcluded,CurrentFile);end;
procedure TRecordingListForm.MetadataReady(Sender:TObject);
var I:Integer;HasData:Boolean;Path:string;
begin
  if(FMeta=nil)or not FMeta.Finished then Exit;HasData:=False;Path:=CurrentFile;
  for I:=0 to High(FMeta.Items)do with FMeta.Items[I]do if Width>0 then begin FLibrary.Add(Path,Duration,Width,Height);HasData:=True;end;
  FreeAndNil(FMeta);if HasData then Reload(FFolder,FExcluded,Path);
end;
procedure TRecordingListForm.RefreshClicked(Sender:TObject);
begin Reload(FFolder,FExcluded,SelectedFile); end;
procedure TRecordingListForm.PlayClicked(Sender:TObject);
var Error:string;
begin if CanUseFile(SelectedFile)and not LaunchFile(SelectedFile,False,Error)then ShowActionError(Error);end;
procedure TRecordingListForm.ShowFileClicked(Sender:TObject);
var P:UnicodeString;
begin
  if not CanUseFile(SelectedFile)then Exit; P:=UTF8Decode('/select,"'+SelectedFile+'"');
  ShellExecuteW(Handle,'open','explorer.exe',PWideChar(P),nil,SW_SHOWNORMAL);
end;
function TRecordingListForm.CanUseFile(const Path:string):Boolean;
var Attributes:DWORD;WidePath:UnicodeString;
begin
 Result:=False;if Path=''then Exit;
 if(FExcluded<>'')and SameText(ExpandFileName(Path),ExpandFileName(FExcluded))then Exit;
 WidePath:=UTF8Decode(Path);Attributes:=GetFileAttributesW(PWideChar(WidePath));
 Result:=(Attributes<>INVALID_FILE_ATTRIBUTES)and((Attributes and FILE_ATTRIBUTE_DIRECTORY)=0);
end;
function TRecordingListForm.ItemAtPoint(const P:TPoint):TListItem;
var Hit:TLVHitTestInfo;Index:Integer;
begin
 Result:=nil;if not FList.HandleAllocated then Exit;FillChar(Hit,SizeOf(Hit),0);Hit.pt:=P;
 Index:=SendMessageW(FList.Handle,LVM_SUBITEMHITTEST,0,LPARAM(@Hit));if(Index>=0)and(Index<FList.Items.Count)then Result:=FList.Items[Index];
end;
function TRecordingListForm.DeleteBounds(Item:TListItem):TRect;
var I,X,H:Integer;
begin
 Result:=Item.DisplayRect(drBounds);X:=0;for I:=0 to FList.Columns.Count-2 do Inc(X,FList.Columns[I].Width);
 H:=Scale96ToForm(23);Result.Top:=Result.Top+Max(0,(Result.Bottom-Result.Top-H)div 2);Result.Bottom:=Result.Top+H;
 Result.Left:=X+Scale96ToForm(6);Result.Right:=X+FList.Columns[FList.Columns.Count-1].Width-Scale96ToForm(7);
end;
function TRecordingListForm.DeleteItemAt(const P:TPoint):TListItem;
var Item:TListItem;
begin Result:=nil;Item:=ItemAtPoint(P);if(Item<>nil)and PtInRect(DeleteBounds(Item),P)then Result:=Item;end;
function TRecordingListForm.HitDelete(const P:TPoint):Boolean;
begin Result:=DeleteItemAt(P)<>nil;end;
procedure TRecordingListForm.ListMouseDown(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
var Item:TListItem;
begin
 FLastPointer:=Types.Point(X,Y);FDeletePressed:='';if Button<>mbLeft then Exit;
 Item:=DeleteItemAt(FLastPointer);if(Item=nil)or(Item.Data=nil)then Exit;
 Item.Selected:=True;Item.Focused:=True;FDeletePressed:=TRecordingEntry(Item.Data).FileName;
 FSuppressOpenUntil:=GetTickCount64+GetDoubleClickTime;
end;
procedure TRecordingListForm.ListMouseUp(Sender:TObject;Button:TMouseButton;Shift:TShiftState;X,Y:Integer);
var Item:TListItem;Pressed:string;
begin
 FLastPointer:=Types.Point(X,Y);Pressed:=FDeletePressed;FDeletePressed:='';if(Button<>mbLeft)or(Pressed='')then Exit;
 Item:=DeleteItemAt(FLastPointer);if(Item=nil)or(Item.Data=nil)or not SameText(TRecordingEntry(Item.Data).FileName,Pressed)then Exit;
 Item.Selected:=True;DeleteSelected(Sender);
end;
procedure TRecordingListForm.ListMouseMove(Sender:TObject;Shift:TShiftState;X,Y:Integer);
var Item:TListItem;Index:Integer;
begin
 FLastPointer:=Types.Point(X,Y);Item:=DeleteItemAt(FLastPointer);Index:=-1;if Item<>nil then Index:=Item.Index;
 if Index<>FDeleteHover then begin FDeleteHover:=Index;FList.Invalidate;end;
 if Index>=0 then FList.Cursor:=crHandPoint else FList.Cursor:=crDefault;
end;
procedure TRecordingListForm.ListDoubleClick(Sender:TObject);
begin if(GetTickCount64<FSuppressOpenUntil)or(DeleteItemAt(FLastPointer)<>nil)then Exit;PlayClicked(Sender);end;
procedure TRecordingListForm.ListKeyDown(Sender:TObject;var Key:Word;Shift:TShiftState);
begin
 // This handler belongs only to the list. Search fields and the containing
 // workspace have no Delete accelerator or form-level key preview.
 if Shift<>[]then Exit;
 if Key=VK_DELETE then begin DeleteSelected(Sender);Key:=0;end
 else if Key=VK_RETURN then begin PlayClicked(Sender);Key:=0;end;
end;
procedure TRecordingListForm.ListContext(Sender:TObject;MousePos:TPoint;var Handled:Boolean);
var Item:TListItem;
begin
 if(MousePos.X>=0)and(MousePos.Y>=0)then begin
  Item:=ItemAtPoint(MousePos);if FList.Selected<>nil then FList.Selected.Selected:=False;
  if Item<>nil then begin Item.Selected:=True;Item.Focused:=True;end;
 end;
 PrepareActions(Sender);Handled:=False;
end;
procedure TRecordingListForm.PrepareActions(Sender:TObject);
var Allowed:Boolean;
begin
 Allowed:=CanUseFile(SelectedFile);FOpenMenu.Enabled:=Allowed;FShowFileMenu.Enabled:=Allowed;
 FDeleteMenu.Enabled:=Allowed;FPropertiesMenu.Enabled:=Allowed;
 FGIFMenu.Visible:=FTabs.TabIndex=Ord(mkRecording);FGIFMenu.Enabled:=Allowed and FGIFMenu.Visible;
end;
procedure TRecordingListForm.ConvertToGIF(const Path:string);
begin ShowVideoGIFDialog(Self,Path);end;
procedure TRecordingListForm.GIFClicked(Sender:TObject);
var Path:string;
begin
 Path:=SelectedFile;
 if(FTabs.TabIndex<>Ord(mkRecording))or not CanUseFile(Path)then Exit;
 try ConvertToGIF(Path);except on E:Exception do ShowActionError(E.Message);end;
end;
function TRecordingListForm.ConfirmDelete(const Path:string):Boolean;
begin
 // LCL's open-array parser accepts vtAnsiString captions, not the
 // vtUnicodeString emitted for untyped UTF-8 literals by current FPC.
 Result:=QuestionDlg(Tr('删除文件'),Tr('确认删除“')+ExtractFileName(Path)+'”？'+LineEnding+Tr('文件将移入回收站。'),mtConfirmation,
   [mrYes,AnsiString(Tr('删除')),mrCancel,AnsiString(Tr('取消')),AnsiString('IsCancel'),AnsiString('IsDefault')],0)=mrYes;
end;
function TRecordingListForm.RecycleFile(const Path:string;out Error:string):Boolean;
begin Result:=RecycleMediaFile(Handle,Path,Error);end;
function TRecordingListForm.LaunchFile(const Path:string;Properties:Boolean;out Error:string):Boolean;
begin Result:=OpenMediaFile(Handle,Path,Properties,Error);end;
procedure TRecordingListForm.ShowActionError(const Error:string);
begin MessageDlg(Error,mtError,[mbOK],0);end;
procedure TRecordingListForm.PropertiesClicked(Sender:TObject);
var Error:string;
begin if CanUseFile(SelectedFile)and not LaunchFile(SelectedFile,True,Error)then ShowActionError(Error);end;
procedure TRecordingListForm.DeleteSelected(Sender:TObject);
var Path,Neighbor,Error:string;Index:Integer;Item:TListItem;Entry:TRecordingEntry;
begin
 if FDeleting then Exit;Path:=SelectedFile;if not CanUseFile(Path)then Exit;FDeleting:=True;
 try
 try
  if not ConfirmDelete(Path)or not CanUseFile(Path)then Exit;
  Item:=FList.Selected;Index:=Item.Index;Neighbor:='';
  if Index+1<FList.Items.Count then Neighbor:=TRecordingEntry(FList.Items[Index+1].Data).FileName
  else if Index>0 then Neighbor:=TRecordingEntry(FList.Items[Index-1].Data).FileName;
  if not RecycleFile(Path,Error)then begin ShowActionError(Error);Exit;end;
  // The row cannot retain a pointer to an entry that Remove will release.
  Entry:=TRecordingEntry(Item.Data);Item.Data:=nil;
  try FLibrary.Remove(Path);
  except on E:Exception do begin Item.Data:=Entry;ShowActionError(Tr('文件已移入回收站，但列表记录更新失败：')+E.Message);Exit;end;end;
  Reload(FFolder,FExcluded,Neighbor);
 except on E:Exception do ShowActionError(E.Message);end;
 finally FDeleting:=False;end;
end;
end.
