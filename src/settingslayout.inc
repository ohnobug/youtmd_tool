constructor TClockSettingsForm.CreateSettings(AOwner:TComponent; const Config:TClockConfig);
const
  Weekdays:array[0..6]of string=('周一','周二','周三','周四','周五','周六','周日');
  Names:array[0..6]of string=('开始标签','结束标签','收入标签','金额前缀','标题','倒计时提示','角标文字');
  Navs:array[0..6]of string=('录像列表','截屏列表','截屏设置','录屏设置','桌面直播','时钟','快捷键');
var Pages:TPageControl; Work,View,Words,Shot,RecordPage,Live,ClockPage,Keys:TTabSheet;
  Side:TPanel; B:TButton; I,X,Y,LunchMinutes:Integer; Values:array[0..6]of string;
  FixedKeys:TListView; Column:TListColumn; Item:TListItem;
  function Page(const CaptionText:string):TTabSheet;
  begin Result:=TTabSheet.Create(Self); Result.PageControl:=FCategories; Result.Caption:=CaptionText; Result.Color:=clWhite; end;
  procedure ButtonAt(ParentControl:TWinControl; const CaptionText:string; AX,AY,W:Integer; Handler:TNotifyEvent; ATag:Integer=0);
  begin B:=TButton.Create(Self); B.Parent:=ParentControl; B.Caption:=CaptionText; B.SetBounds(AX,AY,W,34); B.Tag:=ATag; B.OnClick:=Handler; end;
  procedure FixedKey(const Shortcut,ActionText:string);
  begin Item:=FixedKeys.Items.Add; Item.Caption:=Shortcut; Item.SubItems.Add(ActionText); end;
begin
  inherited CreateNew(AOwner); FValue:=Config; FTools:=LoadToolsConfig;
  Caption:=ProductName; BorderStyle:=bsDialog; ShowInTaskbar:=stAlways; Position:=poScreenCenter;
  Font.Name:='Microsoft YaHei UI'; Font.Size:=10; Font.Color:=$00362E27; Color:=$00F7F8F6;
  ClientWidth:=900; ClientHeight:=624;
  Side:=TPanel.Create(Self); Side.Parent:=Self; Side.SetBounds(0,0,168,624); Side.Color:=$002D2116; Side.BevelOuter:=bvNone;
  with LabelAt(Side,ProductName,20,24,16) do Font.Color:=$00F3EDE5;
  FNavigation:=TListBox.Create(Self); FNavigation.Parent:=Side; FNavigation.SetBounds(12,88,144,370);
  FNavigation.BorderStyle:=bsNone; FNavigation.Color:=Side.Color; FNavigation.Style:=lbOwnerDrawFixed; FNavigation.ItemHeight:=48;
  FNavigation.OnDrawItem:=@DrawNavigation; FNavigation.OnSelectionChange:=@NavigationChanged;
  for I:=0 to High(Navs) do FNavigation.Items.Add(Navs[I]);
  ButtonAt(Side,'帮助',20,566,124,@HelpClicked);
  FPageTitle:=LabelAt(Self,'倒计时设置',196,24,18);
  FCategories:=TPageControl.Create(Self); FCategories.Parent:=Self; FCategories.SetBounds(196,72,680,468); FCategories.Style:=tsFlatButtons; FCategories.ShowTabs:=False;
  FMediaPage:=Page('文件列表');
  Shot:=Page('截屏设置'); RecordPage:=Page('录屏设置'); Live:=Page('直播设置'); ClockPage:=Page('下班倒计时设置'); Keys:=Page('快捷键');
  LabelAt(Shot,'快捷键',24,24); FShotKey:=EditAt(Shot,FTools.ScreenshotKey,24,50,180);
  LabelAt(Shot,'保存目录',24,110); FShotDir:=EditAt(Shot,FTools.ScreenshotDir,24,136,440);
  ButtonAt(Shot,'浏览',480,134,80,@BrowseFolder,0);
  FSaveShotHistory:=CheckAt(Shot,'自动保存截图到列表',24,192,FTools.SaveScreenshotHistory); FSaveShotHistory.Width:=350;
  LabelAt(Shot,'识字组件',24,256);
  if OcrComponentsReady then LabelAt(Shot,'已安装',124,256,9) else LabelAt(Shot,'未安装',124,256,9);
  ButtonAt(Shot,'安装 / 修复组件',24,294,160,@InstallComponents);
  LabelAt(RecordPage,'快捷键',24,24); FRecordKey:=EditAt(RecordPage,FTools.RecordKey,24,50,180);
  LabelAt(RecordPage,'保存目录',24,110); FRecordDir:=EditAt(RecordPage,FTools.RecordDir,24,136,440);
  ButtonAt(RecordPage,'浏览',480,134,80,@BrowseFolder,1);
  LabelAt(RecordPage,'帧率',24,210); FRecordFPS:=HourSpin(RecordPage,24,236,240,FTools.RecordFPS); FRecordFPS.MinValue:=1; FRecordFPS.Width:=140;
  FRecordCursor:=CheckAt(RecordPage,'录制鼠标光标',240,238,FTools.RecordCursor);
  ButtonAt(RecordPage,'安装 / 修复组件',24,310,160,@InstallComponents,1);
  LabelAt(Live,'快捷键',24,24); FLiveKey:=EditAt(Live,FTools.LiveKey,24,50,180);
  LabelAt(Live,'端口',24,126); FLivePort:=HourSpin(Live,24,152,65535,FTools.LivePort); FLivePort.MinValue:=1024; FLivePort.Width:=140;
  LabelAt(Live,'帧率',216,126); FLiveFPS:=HourSpin(Live,216,152,240,FTools.LiveFPS); FLiveFPS.MinValue:=1; FLiveFPS.Width:=140;
  LabelAt(Live,'画质',408,126); FLiveQuality:=HourSpin(Live,408,152,95,FTools.LiveQuality); FLiveQuality.MinValue:=30; FLiveQuality.Width:=140;
  LabelAt(Live,'观看人数上限',24,228); FLiveMaxViewers:=HourSpin(Live,24,254,100,FTools.LiveMaxViewers); FLiveMaxViewers.MinValue:=1; FLiveMaxViewers.Width:=140;
  ButtonAt(Live,'安装 / 修复组件',24,330,160,@InstallComponents,2);
  Pages:=TPageControl.Create(Self); Pages.Parent:=ClockPage; Pages.Align:=alClient;
  Work:=TTabSheet.Create(Self); Work.PageControl:=Pages; Work.Caption:='工作与收入'; Work.Color:=clWhite;
  View:=TTabSheet.Create(Self); View.PageControl:=Pages; View.Caption:='外观'; View.Color:=clWhite;
  Words:=TTabSheet.Create(Self); Words.PageControl:=Pages; Words.Caption:='文字'; Words.Color:=clWhite;
  LabelAt(Work,'开始时间',24,20); LabelAt(Work,'结束时间',300,20);
  FStart:=EditAt(Work,MinuteText(Config.StartMinute),24,46,240); FEnd:=EditAt(Work,MinuteText(Config.EndMinute),300,46,240);
  LabelAt(Work,'午休开始时间',24,98); LabelAt(Work,'午休时长',300,98);
  FLunchStart:=EditAt(Work,MinuteText((Config.StartMinute+Config.MorningMinutes)mod 1440),24,124,240);
  LunchMinutes:=(Config.EndMinute-Config.StartMinute+1440)mod 1440-Config.MorningMinutes-Config.AfternoonMinutes;
  FLunchH:=HourSpin(Work,300,124,23,LunchMinutes div 60); FLunchM:=HourSpin(Work,420,124,59,LunchMinutes mod 60);
  LabelAt(Work,'小时',370,130,9); LabelAt(Work,'分钟',490,130,9);
  LabelAt(Work,'每日工资',24,176); FPay:=TFloatSpinEdit.Create(Self); FPay.Parent:=Work;
  FPay.SetBounds(24,202,240,32); FPay.MinValue:=0; FPay.MaxValue:=1000000; FPay.DecimalPlaces:=2;
  FPay.Increment:=10; FPay.Value:=Config.DailyPayCents/100; FPay.OnChange:=@Changed;
  FSummary:=LabelAt(Work,'',24,256,9); FSummary.AutoSize:=False; FSummary.SetBounds(24,256,520,66); FSummary.WordWrap:=True;
  LabelAt(Work,'工作日',24,340);
  for I:=0 to 6 do begin FDays[I]:=CheckAt(Work,Weekdays[I],24+I*75,366,(Config.WorkDaysMask and(1 shl I))<>0); FDays[I].Width:=70; end;
  LabelAt(View,'布局',24,24); FLayout:=TComboBox.Create(Self); FLayout.Parent:=View; FLayout.Style:=csDropDownList;
  FLayout.SetBounds(24,50,520,32); FLayout.Items.Add('极简横条'); FLayout.Items.Add('信息卡片'); FLayout.Items.Add('圆钟布局'); FLayout.ItemIndex:=Config.LayoutStyle; FLayout.OnChange:=@Changed;
  FDigital:=CheckAt(View,'数码倒计时',24,108,Config.ShowDigital); FAnalog:=CheckAt(View,'圆形指针钟',300,108,Config.ShowAnalog);
  FIncome:=CheckAt(View,'收入',24,148,Config.ShowIncome); FProgress:=CheckAt(View,'工作进度',300,148,Config.ShowProgress); FTitle:=CheckAt(View,'标题',24,188,Config.ShowTitle);
  ButtonAt(View,'调整位置',408,184,132,@RequestAdjust);
  FPreview:=TPaintBox.Create(Self); FPreview.Parent:=View; FPreview.SetBounds(24,234,520,168); FPreview.OnPaint:=@PaintPreview;
  Values[0]:=Config.StartLabel; Values[1]:=Config.EndLabel; Values[2]:=Config.IncomeLabel; Values[3]:=Config.CurrencyText; Values[4]:=Config.TitleText; Values[5]:=Config.HeadingText; Values[6]:=Config.BadgeText;
  for I:=0 to 6 do begin X:=24+(I mod 2)*276; Y:=24+(I div 2)*92; LabelAt(Words,Names[I],X,Y); FLabels[I]:=EditAt(Words,Values[I],X,Y+26,240); end;
  LabelAt(Keys,'截屏',24,24); FAllShotKey:=EditAt(Keys,FTools.ScreenshotKey,300,20,240);
  LabelAt(Keys,'录屏 / 暂停 / 继续',24,88); FAllRecordKey:=EditAt(Keys,FTools.RecordKey,300,84,240);
  LabelAt(Keys,'区域直播',24,152); FAllLiveKey:=EditAt(Keys,FTools.LiveKey,300,148,240);
  LabelAt(Keys,'编辑快捷键',24,216);
  FixedKeys:=TListView.Create(Self); FixedKeys.Parent:=Keys; FixedKeys.SetBounds(24,246,520,182); FixedKeys.ViewStyle:=vsReport; FixedKeys.ReadOnly:=True;
  Column:=FixedKeys.Columns.Add; Column.Caption:='按键'; Column.Width:=180; Column:=FixedKeys.Columns.Add; Column.Caption:='操作'; Column.Width:=310;
  FixedKey('Ctrl+C / 双击','复制截图'); FixedKey('Ctrl+S','保存截图'); FixedKey('Ctrl+Z / Ctrl+Y','撤销 / 重做');
  FixedKey('Alt','像素放大镜'); FixedKey('Alt+Shift / Alt+C','切换颜色格式 / 复制颜色'); FixedKey('Enter / Esc','保存位置 / 取消');
  FShotKey.OnChange:=@HotkeyChanged; FRecordKey.OnChange:=@HotkeyChanged; FLiveKey.OnChange:=@HotkeyChanged;
  FAllShotKey.OnChange:=@HotkeyChanged; FAllRecordKey.OnChange:=@HotkeyChanged; FAllLiveKey.OnChange:=@HotkeyChanged;
  FError:=LabelAt(Self,'',196,548,9); FError.Font.Color:=$003331B3; FError.AutoSize:=False; FError.Width:=600;
  ButtonAt(Self,'取消',650,578,90,@RequestCancel); FCancelButton:=B; B.Cancel:=True;
  ButtonAt(Self,'保存',752,578,124,@Accept); FSaveButton:=B; B.Default:=True;
  FNavigation.ItemIndex:=5; NavigationChanged(FNavigation,False); FReady:=True; Changed(nil); ActiveControl:=FStart;
end;
procedure TClockSettingsForm.NavigationChanged(Sender:TObject; User:Boolean);
begin
  if FCategories=nil then Exit;
  if FNavigation.ItemIndex<0 then Exit;
  if IsFileView then
  begin
    FCategories.ActivePage:=FMediaPage; FCategories.Height:=528;
    MediaList.SelectKind(TMediaKind(1-FNavigation.ItemIndex));
    MediaList.Reload(FTools.RecordDir,'','');
  end
  else begin FCategories.ActivePageIndex:=FNavigation.ItemIndex-1; FCategories.Height:=468; end;
  FPageTitle.Caption:=FNavigation.Items[FNavigation.ItemIndex];
  FSaveButton.Visible:=not IsFileView; FCancelButton.Visible:=not IsFileView; FError.Visible:=not IsFileView;
  if Assigned(FOnPageChanged) then FOnPageChanged(Self);
end;
function TClockSettingsForm.MediaList:TRecordingListForm;
begin
  if FMedia=nil then
  begin FMedia:=TRecordingListForm.CreateList(Self); FMedia.EmbedIn(FMediaPage); end;
  Result:=FMedia;
end;
function TClockSettingsForm.IsFileView:Boolean;
begin Result:=(FNavigation.ItemIndex>=0)and(FNavigation.ItemIndex<=1); end;
procedure TClockSettingsForm.ShowFiles(Kind:TMediaKind; const Folder,Excluded,SelectedPath:string);
begin
  FNavigation.OnSelectionChange:=nil; FNavigation.ItemIndex:=1-Ord(Kind); FNavigation.OnSelectionChange:=@NavigationChanged;
  NavigationChanged(FNavigation,False); MediaList.Reload(Folder,Excluded,SelectedPath);
end;
procedure TClockSettingsForm.SelectSettings;
begin FNavigation.ItemIndex:=2; NavigationChanged(FNavigation,False); end;
procedure TClockSettingsForm.RequestCancel(Sender:TObject);
begin if Assigned(FOnCancel) then FOnCancel(Self) else ModalResult:=mrCancel; end;
procedure TClockSettingsForm.RequestAdjust(Sender:TObject);
begin if Assigned(FOnAdjust) then FOnAdjust(Self) else ModalResult:=mrRetry; end;
procedure TClockSettingsForm.DrawNavigation(Control:TWinControl; Index:Integer; ARect:TRect; State:TOwnerDrawState);
var C:TCanvas; Background,Ink:TColor; Kind:Integer;
begin
  C:=FNavigation.Canvas; C.Brush.Color:=FNavigation.Color; C.FillRect(ARect);
  Background:=FNavigation.Color; Ink:=$00C4B2A2;
  if odSelected in State then
  begin
    Background:=$00543D2B; Ink:=$00F4EDE4; C.Brush.Color:=Background; C.Pen.Style:=psClear;
    C.RoundRect(ARect.Left+2,ARect.Top+3,ARect.Right-2,ARect.Bottom-3,12,12);
    C.Brush.Color:=$00B1E08D; C.FillRect(ARect.Left+2,ARect.Top+15,ARect.Left+5,ARect.Bottom-15); C.Font.Style:=[fsBold];
  end
  else C.Font.Style:=[];
  case Index of 0,3:Kind:=12; 1,2:Kind:=13; 4:Kind:=14; 5:Kind:=15; else Kind:=16; end;
  DrawCaptureIcon(C,Types.Rect(ARect.Left+15,ARect.Top+15,ARect.Left+33,ARect.Top+33),Kind,Ink,Background);
  C.Brush.Color:=Background; C.Font.Color:=Ink; C.TextOut(ARect.Left+44,ARect.Top+14,FNavigation.Items[Index]);
end;
procedure TClockSettingsForm.HotkeyChanged(Sender:TObject);
begin
  if FSyncHotkeys then Exit; FSyncHotkeys:=True;
  try
    if Sender=FAllShotKey then FShotKey.Text:=FAllShotKey.Text else if Sender=FShotKey then FAllShotKey.Text:=FShotKey.Text;
    if Sender=FAllRecordKey then FRecordKey.Text:=FAllRecordKey.Text else if Sender=FRecordKey then FAllRecordKey.Text:=FRecordKey.Text;
    if Sender=FAllLiveKey then FLiveKey.Text:=FAllLiveKey.Text else if Sender=FLiveKey then FAllLiveKey.Text:=FLiveKey.Text;
  finally FSyncHotkeys:=False; end;
end;
procedure TClockSettingsForm.HelpClicked(Sender:TObject);
var Path:UnicodeString;
begin Path:=UTF8Decode(ToolsRoot+'\Start-Here.html'); ShellExecuteW(Handle,'open',PWideChar(Path),nil,nil,SW_SHOWNORMAL); end;
