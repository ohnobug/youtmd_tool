unit MainForm;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses AppLanguage,
  Classes, SysUtils, Math, DateUtils, Windows, Types, Forms, Controls,
  Graphics, ExtCtrls, StdCtrls, Buttons, Menus, Dialogs, ComCtrls, LCLType, LCLIntf, LMessages,
  WorkClock, AppConfig, DesktopHost, CompositionRenderer, CardRenderer, SettingsDialog, PopupPlacement, DesktopTools, ToolsConfig;

type
  TCountdownForm = class(TForm)
  private
    FConfig: TClockConfig;
    FTimer: TTimer;
    FTray: TTrayIcon;
    FMenu: TPopupMenu;
    FShotMenu,FRecordMenu,FLiveMenu:TMenuItem;
    FSave, FSettings, FCancel: TButton;
    FAdjustPanel: TForm;
    FTools:TDesktopTools;
    FPendingQuit:Boolean;
    FHost: HWND;
    FRequestEvent: THandle;
    FEditing, FBoot, FQuitting, FSettingsOpen: Boolean;
    FNextHealthCheck, FNextTrayUpdate: QWord;
    FLastTrayClick:QWord;
    FUILanguage:TAppLanguage;
    procedure TrayClicked(Sender:TObject);
  private
    FEditOpacity: Integer;
    FOpacitySlider: TTrackBar;
    FOpacityLabel: TLabel;
    FInfo: TShiftInfo;
    FClockTime: TDateTime;
    FComposition: TCompositionRenderer;
    FFrame: TBitmap;
    FRenderError: string;
    procedure Tick(Sender: TObject);
    procedure PaintCard(Sender: TObject);
    procedure DrawCard(DrawCanvas: TCanvas);
    procedure PresentDesktop;
    procedure OpacityChanged(Sender: TObject);
    function ContentHeight: Integer;
    function CardWidth: Integer;
    function CardHeight: Integer;
    procedure MouseDownCard(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure ContextCard(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure ShowAdjustPanel(const Anchor: TPoint);
    procedure HideAdjustPanel(Sender: TObject);
    procedure CloseAdjustPanel(Sender: TObject; var CloseAction: TCloseAction);
    procedure PaintAdjustPanel(Sender: TObject);
    procedure MouseDownAdjustPanel(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure KeyDownCard(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure BeginEdit(Sender: TObject);
    procedure SavePosition(Sender: TObject);
    procedure CancelEdit(Sender: TObject);
    procedure OpenSettings(Sender: TObject);
    procedure QuitApp(Sender: TObject);
    procedure CloseCard(Sender: TObject; var CloseAction: TCloseAction);
    procedure ApplyRegion;
    procedure RefreshClock;
    procedure UpdateButtons;
    function AttachToDesktop: Boolean;
    procedure TrayMessage(const AText: string);
    procedure AddMenu(const AText: string; Handler: TNotifyEvent);
    procedure UpdateMenuCaptions(Sender:TObject);
    procedure SettingsApplied(Sender:TObject);
  protected
    procedure WndProc(var Message:TLMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ExportPreview(const Path: string);
  end;

var CountdownForm: TCountdownForm;

implementation
uses ActionShortcuts,I18nUI;

const
  CBackground = $00251B11;
  CBorder = $0050402D;
  CText = $00FFFAF5;
  CMuted = $00C4B5A3;
  CAccent = $00C4E89C;

constructor TCountdownForm.Create(AOwner: TComponent);
var PanelTitle: TLabel; CloseButton: TSpeedButton;
begin
  inherited CreateNew(AOwner);
  FUILanguage:=CurrentLanguage;
  Caption := ProductName;
  BorderStyle := bsNone;
  ShowInTaskBar := stNever;
  Position := poDesigned;
  Scaled := False;
  DoubleBuffered := True;
  Color := CBackground;
  Font.Name := 'Microsoft YaHei UI';
  ClientWidth := CardWidth;
  ClientHeight := CardHeight;
  KeyPreview := True;
  OnPaint := @PaintCard;
  OnMouseDown := @MouseDownCard;
  OnContextPopup := @ContextCard;
  OnKeyDown := @KeyDownCard;
  OnDblClick := @OpenSettings;
  OnClose := @CloseCard;
  FConfig := LoadConfig;
  FEditOpacity := FConfig.OpacityPercent;
  FFrame := TBitmap.Create;
  FFrame.SetSize(CardWidth, CardHeight);
  FRequestEvent := CreateEvent(nil, False, False,
    'Local\OffWorkCountdown.OpenSettings.v1');
  if not FConfig.HasPosition then
  begin
    FConfig.X := Screen.WorkAreaRect.Right - CardWidth - 48;
    FConfig.Y := Screen.WorkAreaRect.Top + 80;
  end;
  KeepOnScreen(FConfig.X, FConfig.Y, CardWidth, CardHeight);
  SetBounds(FConfig.X, FConfig.Y, CardWidth, CardHeight);
  FMenu := TPopupMenu.Create(Self);
  AddMenu(Tr('设置…'), @OpenSettings);
  AddMenu('-', nil);
  FAdjustPanel := TForm.CreateNew(Self);
  FAdjustPanel.Caption := Tr('调整位置');
  FAdjustPanel.BorderStyle := bsNone;
  FAdjustPanel.ShowInTaskbar := stNever;
  FAdjustPanel.FormStyle := fsStayOnTop;
  FAdjustPanel.PopupMode := pmExplicit;
  FAdjustPanel.PopupParent := Self;
  FAdjustPanel.Position := poDesigned;
  FAdjustPanel.Scaled := False;
  FAdjustPanel.ClientWidth := 288;
  FAdjustPanel.ClientHeight := 164;
  FAdjustPanel.Color := CBackground;
  FAdjustPanel.Font.Assign(Font);
  FAdjustPanel.KeyPreview := True;
  FAdjustPanel.OnKeyDown := @KeyDownCard;
  FAdjustPanel.OnDeactivate := @HideAdjustPanel;
  FAdjustPanel.OnClose := @CloseAdjustPanel;
  FAdjustPanel.OnPaint := @PaintAdjustPanel;
  FAdjustPanel.OnMouseDown := @MouseDownAdjustPanel;
  PanelTitle := TLabel.Create(Self);
  PanelTitle.Parent := FAdjustPanel;
  PanelTitle.Caption := Tr('调整位置');
  PanelTitle.SetBounds(16, 12, 200, 20);
  PanelTitle.Font.Color := CText;
  PanelTitle.Font.Style := [fsBold];
  PanelTitle.OnMouseDown := @MouseDownAdjustPanel;
  CloseButton := TSpeedButton.Create(Self);
  CloseButton.Parent := FAdjustPanel;
  CloseButton.SetBounds(252, 6, 28, 28);
  CloseButton.Caption := '×';
  CloseButton.Flat := True;
  CloseButton.Font.Color := CMuted;
  CloseButton.Hint := Tr('收起面板');
  CloseButton.ShowHint := True;
  CloseButton.OnClick := @HideAdjustPanel;
  FSave := TButton.Create(Self);
  FSave.Parent := FAdjustPanel;
  FSave.Caption := Tr('保存');
  FSave.Default := True;
  FSave.OnClick := @SavePosition;
  FSettings := TButton.Create(Self);
  FSettings.Parent := FAdjustPanel;
  FSettings.Caption := Tr('设置');
  FSettings.OnClick := @OpenSettings;
  FCancel := TButton.Create(Self);
  FCancel.Parent := FAdjustPanel;
  FCancel.Caption := Tr('取消');
  FCancel.Cancel := True;
  FCancel.OnClick := @CancelEdit;
  FOpacityLabel := TLabel.Create(Self);
  FOpacityLabel.Parent := FAdjustPanel;
  FOpacityLabel.Font.Color := CMuted;
  FOpacityLabel.Font.Size := 9;
  FOpacityLabel.OnMouseDown := @MouseDownAdjustPanel;
  FOpacitySlider := TTrackBar.Create(Self);
  FOpacitySlider.Parent := FAdjustPanel;
  FOpacitySlider.Min := 40;
  FOpacitySlider.Max := 100;
  FOpacitySlider.Position := FEditOpacity;
  FOpacitySlider.Frequency := 10;
  FOpacitySlider.TickStyle := tsNone;
  FOpacitySlider.LineSize := 1;
  FOpacitySlider.PageSize := 5;
  FOpacitySlider.OnChange := @OpacityChanged;
  FTray := TTrayIcon.Create(Self);
  Application.Icon.LoadFromResourceName(HInstance,'MAINICON');
  FTray.Icon.Clear;
  FTray.Icon.SetSize(GetSystemMetrics(SM_CXSMICON),GetSystemMetrics(SM_CYSMICON));
  FTray.Icon.LoadFromResourceName(HInstance,'MAINICON');
  FTray.PopupMenu := FMenu;
  FTray.Hint := Tr('单击打开截图与录像 · 右键设置');
  FTray.Visible := not (FindCmdLineSwitch('preview') or FindCmdLineSwitch('-preview'));
  FTools:=TDesktopTools.Create(Self,@TrayMessage);
  FTools.OnSettingsChanged:=@SettingsApplied; FTools.OnAdjustPosition:=@BeginEdit;
  FTray.OnClick:=@TrayClicked;FTray.OnDblClick:=nil;
  AddMenu(Tr('截屏'),@FTools.Capture); FShotMenu:=FMenu.Items[FMenu.Items.Count-1];
  AddMenu(Tr('录屏'),@FTools.RecordVideo); FRecordMenu:=FMenu.Items[FMenu.Items.Count-1];
  AddMenu(Tr('桌面直播'),@FTools.LiveVideo); FLiveMenu:=FMenu.Items[FMenu.Items.Count-1];
  AddMenu('-',nil);
  AddMenu(Tr('退出'), @QuitApp);
  FMenu.OnPopup:=@UpdateMenuCaptions; UpdateMenuCaptions(nil);
  FBoot := True;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 100;
  FTimer.OnTimer := @Tick;
  RefreshClock;
end;

destructor TCountdownForm.Destroy;
begin
  FreeAndNil(FTools);
  FTray.Visible := False;
  FreeAndNil(FComposition);
  FFrame.Free;
  if FRequestEvent <> 0 then CloseHandle(FRequestEvent);
  inherited Destroy;
end;

procedure TCountdownForm.AddMenu(const AText: string; Handler: TNotifyEvent);
var Item: TMenuItem;
begin
  Item := TMenuItem.Create(FMenu);
  Item.Caption := AText;
  Item.OnClick := Handler;
  FMenu.Items.Add(Item);
end;
procedure TCountdownForm.TrayClicked(Sender:TObject);
var NowTick:QWord;
begin
  NowTick:=GetTickCount64;
  if(FLastTrayClick<>0)and(NowTick-FLastTrayClick<=GetDoubleClickTime)then Exit;
  FLastTrayClick:=NowTick;if FTools<>nil then FTools.ShowLibrary(Sender);
end;
procedure TCountdownForm.UpdateMenuCaptions(Sender:TObject);
var Tools:TDesktopToolsConfig;
begin
  Tools:=LoadToolsConfig;
  FShotMenu.Caption:=HotkeyMenuCaption(Tr('截屏'),Tools.ScreenshotKey);
  FRecordMenu.Caption:=HotkeyMenuCaption(Tr('录屏'),Tools.RecordKey);
  FLiveMenu.Caption:=HotkeyMenuCaption(Tr('桌面直播'),Tools.LiveKey);
end;

procedure TCountdownForm.ApplyRegion;
begin
  SetWindowRgn(Handle, CreateRoundRectRgn(0, 0, CardWidth + 1,
    CardHeight + 1, 28, 28), True);
  Windows.SetProp(Handle, 'OffWorkCountdown.Widget', 1);
end;

function TCountdownForm.ContentHeight: Integer;
var W: Integer;
begin
  WidgetSize(FConfig, W, Result);
end;

function TCountdownForm.CardWidth: Integer;
var H: Integer;
begin
  WidgetSize(FConfig, Result, H);
end;

function TCountdownForm.CardHeight: Integer;
begin
  Result := ContentHeight;
end;

procedure TCountdownForm.OpacityChanged(Sender: TObject);
begin
  if not FEditing then Exit;
  FEditOpacity := FOpacitySlider.Position;
  FOpacityLabel.Caption := Format(Tr('不透明度 %d%%'), [FEditOpacity]);
  SetWidgetOpacity(Handle, FEditOpacity);
end;

procedure TCountdownForm.ContextCard(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
var Anchor: TPoint;
begin
  Handled := True;
  if not FEditing or FSettingsOpen then Exit;
  if (MousePos.X < 0) and (MousePos.Y < 0) then
    Anchor := ClientToScreen(Point(CardWidth div 2, CardHeight div 2))
  else Anchor := ClientToScreen(MousePos);
  ShowAdjustPanel(Anchor);
end;

procedure TCountdownForm.ShowAdjustPanel(const Anchor: TPoint);
var Bounds: TRect;
begin
  if not FEditing or FSettingsOpen then Exit;
  UpdateButtons;
  Bounds := PopupBounds(Anchor, 288, 164, WorkAreaAt(Anchor));
  FAdjustPanel.SetBounds(Bounds.Left, Bounds.Top, Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top);
  SetWindowRgn(FAdjustPanel.Handle, CreateRoundRectRgn(0, 0,
    FAdjustPanel.Width + 1, FAdjustPanel.Height + 1, 20, 20), True);
  FAdjustPanel.Show;
  FAdjustPanel.BringToFront;
  FOpacitySlider.SetFocus;
end;

procedure TCountdownForm.HideAdjustPanel(Sender: TObject);
begin
  FAdjustPanel.Hide;
end;

procedure TCountdownForm.CloseAdjustPanel(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caHide;
end;

procedure TCountdownForm.PaintAdjustPanel(Sender: TObject);
begin
  FAdjustPanel.Canvas.Brush.Color := CBackground;
  FAdjustPanel.Canvas.Pen.Color := CBorder;
  FAdjustPanel.Canvas.RoundRect(0, 0, FAdjustPanel.ClientWidth,
    FAdjustPanel.ClientHeight, 20, 20);
end;

procedure TCountdownForm.MouseDownAdjustPanel(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var Bounds: TRect; NX, NY: Integer;
begin
  if Button <> mbLeft then Exit;
  SetCaptureControl(nil);
  Windows.ReleaseCapture;
  Windows.SendMessage(FAdjustPanel.Handle, WM_NCLBUTTONDOWN, HTCAPTION, 0);
  if not FAdjustPanel.Visible then Exit;
  GetWindowRect(FAdjustPanel.Handle, Bounds);
  NX := Bounds.Left;
  NY := Bounds.Top;
  KeepOnScreen(NX, NY, Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top);
  FAdjustPanel.SetBounds(NX, NY, Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top);
end;

procedure TCountdownForm.UpdateButtons;
begin
  FSave.Visible := FEditing;
  FSettings.Visible := FEditing;
  FCancel.Visible := FEditing;
  FCancel.Enabled := FConfig.Docked;
  FOpacitySlider.Visible := FEditing;
  FOpacityLabel.Visible := FEditing;
  FSettings.SetBounds(16, 114, 72, 30);
  FCancel.SetBounds(104, 114, 72, 30);
  FSave.SetBounds(192, 114, 80, 30);
  FOpacityLabel.SetBounds(16, 42, 240, 22);
  FOpacitySlider.SetBounds(16, 68, 256, 30);
  FOpacityLabel.Caption := Format(Tr('不透明度 %d%%'), [FEditOpacity]);
  if FEditing then Cursor := crSizeAll else Cursor := crDefault;
  if not FEditing then FAdjustPanel.Hide;
  Invalidate;
end;

procedure TCountdownForm.Tick(Sender: TObject);
var HotkeyError:string;
begin
  if FBoot then
  begin
    FBoot := False;
    FTimer.Interval := 100;
    HotkeyError:=FTools.RegisterKeys;
    if HotkeyError<>'' then TrayMessage(HotkeyError);
    Hide;
    if FindCmdLineSwitch('library') then FTools.ShowLibrary(nil);
  end;
  FTools.Poll;
  if FPendingQuit and not FTools.BusySaving then begin QuitApp(nil); Exit; end;
  if (FRequestEvent <> 0) and
     (WaitForSingleObject(FRequestEvent, 0) = WAIT_OBJECT_0) and not FSettingsOpen then
    OpenSettings(nil);
end;

procedure TCountdownForm.WndProc(var Message:TLMessage);
begin
  if (Message.Msg=WM_HOTKEY) and Assigned(FTools) and not FSettingsOpen then
  begin FTools.HandleHotkey(Message.WParam); Message.Result:=0; Exit; end;
  inherited WndProc(Message);
end;

procedure TCountdownForm.RefreshClock;
var OldState: TWorkState;
begin
  OldState := FInfo.State;
  FClockTime := Now;
  FInfo := CalculateSchedule(FClockTime, ConfigSchedule(FConfig));
  if (OldState = ssWorking) and (FInfo.State = ssFinished) then
    TrayMessage(Tr('今天辛苦了，下班时间到！'));
  if GetTickCount64 >= FNextTrayUpdate then
  begin
    FNextTrayUpdate := GetTickCount64 + 1000;
    FTray.Hint := UTF8String(ProductName+' ') + CountdownText(FInfo.RemainingSeconds) +
      UTF8String(Tr(' · 单击打开 / 右键菜单'));
  end;
  Invalidate;
  if not FEditing and (FComposition <> nil) then
    try
      PresentDesktop;
    except
      on E: Exception do
      begin
        BeginEdit(nil);
        TrayMessage(Tr('桌面画面更新失败，已恢复为可见的调整模式。') + E.Message);
      end;
    end;
end;

procedure TCountdownForm.PaintCard(Sender: TObject);
begin
  DrawCard(Canvas);
end;

procedure TCountdownForm.PresentDesktop;
begin
  FFrame.SetSize(CardWidth, CardHeight);
  DrawCard(FFrame.Canvas);
  FComposition.Present(FFrame.Canvas.Handle);
  Windows.SetProp(Handle, 'OffWorkCountdown.CommittedFrames', THandle(FComposition.Frames));
end;

procedure TCountdownForm.ExportPreview(const Path: string);
var Png: TPortableNetworkGraphic;
begin
  FTimer.Enabled := False;
  FConfig.ShowTitle := FindCmdLineSwitch('show-title') or FindCmdLineSwitch('-show-title');
  FConfig.ShowProgress := FindCmdLineSwitch('show-progress') or FindCmdLineSwitch('-show-progress');
  if FindCmdLineSwitch('-layout0') then FConfig.LayoutStyle := 0;
  if FindCmdLineSwitch('-layout1') then FConfig.LayoutStyle := 1;
  if FindCmdLineSwitch('-layout2') then FConfig.LayoutStyle := 2;
  if FindCmdLineSwitch('-analog') then FConfig.ShowAnalog := True;
  if FindCmdLineSwitch('-sample') then
  begin
    FConfig.StartMinute := 540; FConfig.EndMinute := 1080;
    FConfig.MorningMinutes := 180; FConfig.AfternoonMinutes := 300;
    FConfig.DailyPayCents := 30000; FConfig.WorkDaysMask := 127;
    FConfig.StartLabel := Tr('上班'); FConfig.EndLabel := Tr('下班'); FConfig.IncomeLabel := Tr('收入');
    FConfig.CurrencyText := ''; FConfig.TitleText := ''; FConfig.HeadingText := ''; FConfig.BadgeText := '';
    FClockTime := EncodeDate(2026, 12, 2) + EncodeTime(15, 35, 42, 253);
    FInfo := CalculateSchedule(FClockTime, ConfigSchedule(FConfig));
  end;
  FFrame.SetSize(CardWidth, CardHeight);
  DrawCard(FFrame.Canvas);
  Png := TPortableNetworkGraphic.Create;
  try
    Png.Assign(FFrame);
    Png.SaveToFile(Path);
  finally
    Png.Free;
  end;
end;

procedure TCountdownForm.DrawCard(DrawCanvas: TCanvas);
begin
  RenderCard(DrawCanvas, FConfig, FInfo, FClockTime, FEditing);
end;

procedure TCountdownForm.MouseDownCard(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var R: TRect; NX, NY: Integer;
begin
  if (Button <> mbLeft) or not FEditing then Exit;
  FAdjustPanel.Hide;
  MouseCapture := False;
  Windows.ReleaseCapture;
  Windows.SendMessage(Handle, WM_NCLBUTTONDOWN, HTCAPTION, 0);
  if not FEditing then Exit;
  GetWindowRect(Handle, R);
  NX := R.Left;
  NY := R.Top;
  KeepOnScreen(NX, NY, CardWidth, CardHeight);
  SetBounds(NX, NY, CardWidth, CardHeight);
end;

procedure TCountdownForm.KeyDownCard(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if not FEditing then Exit;
  if EditorShortcutMatches(eaConfirm,Key,Shift)then begin SavePosition(nil);Key:=0;end
  else if EditorShortcutMatches(eaCancel,Key,Shift)then begin CancelEdit(nil);Key:=0;end;
end;

procedure TCountdownForm.BeginEdit(Sender: TObject);
begin FTools.AdjustClockLayout(Sender); end;

function TCountdownForm.AttachToDesktop: Boolean;
begin
  FRenderError := '';
  FAdjustPanel.Hide;
  FreeAndNil(FComposition);
  FEditing := False;
  FHost := FindWallpaperHost;
  KeepOnScreen(FConfig.X, FConfig.Y, CardWidth, CardHeight);
  Result := EmbedWindow(Handle, FHost, FConfig.X, FConfig.Y, CardWidth, CardHeight,
    FConfig.OpacityPercent);
  if Result then
  begin
    FEditing := False;
    ApplyRegion;
    UpdateButtons;
    Repaint;
    try
      FComposition := TCompositionRenderer.Create(Handle, CardWidth, CardHeight);
      PresentDesktop;
    except
      on E: Exception do
      begin
        FRenderError := E.Message;
        BeginEdit(nil);
        Result := False;
      end;
    end;
  end;
end;

procedure TCountdownForm.SavePosition(Sender: TObject);
var OldConfig: TClockConfig; R: TRect;
begin
  if not FEditing then Exit;
  OldConfig := FConfig;
  GetWindowRect(Handle, R);
  FConfig.X := R.Left;
  FConfig.Y := R.Top;
  FConfig.HasPosition := True;
  FConfig.Docked := True;
  FConfig.OpacityPercent := FEditOpacity;
  if not AttachToDesktop then
  begin
    FConfig := OldConfig;
    BeginEdit(nil);
    MessageDlg(Tr('暂时无法嵌入桌面'), Tr('没有找到可用的 Windows 壁纸层。') + LineEnding +
      Tr('请确认资源管理器正在运行，稍后再点“保存并嵌入桌面”。') +
      LineEnding + FRenderError, mtWarning, [mbOK], 0);
    Exit;
  end;
  try
    SaveConfig(FConfig);
  except
    on E: Exception do
    begin
      FConfig := OldConfig;
      BeginEdit(nil);
      MessageDlg(Tr('保存失败'), E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TCountdownForm.CancelEdit(Sender: TObject);
begin
  if FEditing and FConfig.Docked then
  begin
    if not AttachToDesktop then TrayMessage(Tr('桌面层暂不可用，请稍后再次保存。'));
  end;
end;

procedure TCountdownForm.OpenSettings(Sender: TObject);
begin
  FAdjustPanel.Hide; FTools.ShowSettings(Sender);
end;
procedure TCountdownForm.SettingsApplied(Sender:TObject);
begin
 FConfig:=LoadConfig;
 if FUILanguage<>CurrentLanguage then begin
  RelocalizeUI(Self,FUILanguage);FUILanguage:=CurrentLanguage;
  Caption:=ProductName;FTray.Hint:=Tr('单击打开截图与录像 · 右键设置');FTray.BalloonTitle:=ProductName;FNextTrayUpdate:=0;
 end;
 UpdateMenuCaptions(nil);
end;

procedure TCountdownForm.TrayMessage(const AText: string);
begin
  FTray.BalloonTitle := ProductName;
  FTray.BalloonHint := AText;
  FTray.BalloonFlags := bfInfo;
  FTray.ShowBalloonHint;
end;

procedure TCountdownForm.CloseCard(Sender: TObject; var CloseAction: TCloseAction);
begin
  if FQuitting then CloseAction := caFree
  else
  begin
    CloseAction := caNone;
    if FEditing then CancelEdit(nil);
  end;
end;

procedure TCountdownForm.QuitApp(Sender: TObject);
begin
  FTools.PrepareQuit;
  if FTools.BusySaving then begin FPendingQuit:=True; Exit; end;
  FQuitting := True;
  FAdjustPanel.Hide;
  FTimer.Enabled := False;
  FreeAndNil(FComposition);
  FTray.Visible := False;
  // Detach our window before shutdown; wallpaper and desktop icons are untouched.
  if FHost <> 0 then Windows.SetParent(Handle, 0);
  Application.Terminate;
end;

end.
