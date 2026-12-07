unit ClockDraftDialog;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Types,Math,Windows,Forms,Controls,Graphics,StdCtrls,ExtCtrls,
  ComCtrls,Spin,Dialogs,WidgetModel,V16Style,WorkClock;
type
  TClockDraftDialog=class(TForm)
  private
    FTarget,FEdit:TClockInstance;FPages:TPageControl;FSections:TV16Segments;FError:TLabel;
    FName,FStart,FEnd,FLunchAt,FPay,FStartLabel,FEndLabel,FIncome,FCurrency,FTitle:TEdit;
    FTheme,FFont,FZone:TComboBox;FCities:array[0..3]of TComboBox;
    FScale,FOpacity,FLunch,FMinutes,FSeconds:TSpinEdit;FDays:TCheckGroup;
    FEnabled,FLocked,FThrough,FShowSeconds,FTicks,F24:TCheckBox;
    FAccent,FHand:TButton;FHandColor:string;
    procedure ApplyClick(Sender:TObject);procedure CancelClick(Sender:TObject);
    procedure ColorClick(Sender:TObject);
    procedure SectionChanged(Sender:TObject);
  protected procedure KeyDown(var Key:Word;Shift:TShiftState);override;
  public
    constructor CreateForClock(AOwner:TComponent;Target:TClockInstance;const StyleName:string);
    destructor Destroy;override;
  end;
function EditClockDraft(Owner:TComponent;Model:TClockInstance;const StyleName:string):Boolean;
implementation
uses fpjson,WidgetRenderer,ActionShortcuts,I18nUI;
function ParseMinute(const Text:string):Integer;
var P,H,M:Integer;
begin P:=Pos(':',Text);if(P=0)or not TryStrToInt(Copy(Text,1,P-1),H)or not TryStrToInt(Copy(Text,P+1,MaxInt),M)or(H<0)or(H>23)or(M<0)or(M>59)then raise Exception.Create(Tr('时间格式应为 09:00'));Result:=H*60+M;end;
constructor TClockDraftDialog.CreateForClock(AOwner:TComponent;Target:TClockInstance;const StyleName:string);
var Tab:TTabSheet;B:TV16Button;O:TJSONObject;I,D:Integer;ParentForm:TCustomForm;
  function Page(const Title:string):TTabSheet;
  begin Result:=TTabSheet.Create(Self);Result.PageControl:=FPages;Result.Caption:=Title;Result.Color:=V16Background;FSections.Items.Add(Title);end;
  procedure LabelAt(Parent:TWinControl;const Title:string;Y:Integer);
  var L:TLabel;
  begin L:=TLabel.Create(Self);L.Parent:=Parent;L.Caption:=Title;L.SetBounds(16,Y+6,124,22);end;
  function Edit(Parent:TWinControl;const ID,Title,Text:string;Y:Integer):TEdit;
  begin LabelAt(Parent,Title,Y);Result:=V16Edit(Self,Parent,Text,146,Y,232);Result.Name:=ID;Result.Text:=Text;end;
  function Number(Parent:TWinControl;const ID,Title:string;Y,Value,Minimum,Maximum:Integer):TSpinEdit;
  begin LabelAt(Parent,Title,Y);Result:=V16Spin(Self,Parent,Value,Minimum,Maximum,146,Y,232);Result.Name:=ID;end;
  function Combo(Parent:TWinControl;const ID,Title:string;Y:Integer):TComboBox;
  begin LabelAt(Parent,Title,Y);Result:=TV16Combo.Create(Self);Result.Parent:=Parent;Result.Name:=ID;Result.SetBounds(146,Y,232,29);end;
  function Flag(Parent:TWinControl;const ID,Title:string;X,Y:Integer;Value:Boolean):TCheckBox;
  begin Result:=TV16CheckBox.Create(Self);Result.Parent:=Parent;Result.Name:=ID;Result.Caption:=Title;Result.SetBounds(X,Y,122,25);Result.Checked:=Value;end;
  function Zones(Parent:TWinControl;const ID,Title,Value:string;Y:Integer):TComboBox;
  var K:Integer;
  begin Result:=Combo(Parent,ID,Title,Y);for K:=0 to High(ZoneNames)do Result.Items.Add(ZoneNames[K]);Result.ItemIndex:=0;for K:=0 to High(ZoneKeys)do if Value=ZoneKeys[K]then Result.ItemIndex:=K;end;
begin
  inherited CreateNew(AOwner);Name:='ClockDraftDialog';Caption:=Tr('配置此时钟 · ')+Tr(StyleName);
  FTarget:=Target;FEdit:=TClockInstance.Create(Target.TemplateIndex);O:=Target.JSON;
  try FEdit.Load(O);finally O.Free;end;FHandColor:=Target.HandColor;
  BorderStyle:=bsDialog;Position:=poDesigned;ShowInTaskbar:=stNever;KeyPreview:=True;
  Font.Name:='Microsoft YaHei UI';Font.Height:=-13;Color:=V16Background;ClientWidth:=432;ClientHeight:=480;
  FSections:=TV16Segments.Create(Self);FSections.Parent:=Self;FSections.Name:='ClockDraftSections';FSections.SetBounds(12,12,408,27);FSections.Font.Height:=-12;
  FPages:=TV16PageControl.Create(Self);FPages.Parent:=Self;FPages.Name:='ClockDraftTabs';FPages.ShowTabs:=False;FPages.Style:=tsFlatButtons;FPages.SetBounds(12,47,408,359);
  Tab:=Page(Tr('常规'));
  FName:=Edit(Tab,'ClockDraftName',Tr('名称'),Target.Name,8);
  FTheme:=Combo(Tab,'ClockDraftTheme',Tr('主题'),42);FTheme.Items.Add(Tr('样式默认'));FTheme.Items.Add(Tr('浅色'));FTheme.Items.Add(Tr('深色'));FTheme.ItemIndex:=Target.Theme;
  FFont:=Combo(Tab,'ClockDraftFont',Tr('字体'),76);FFont.Items.Add('Segoe UI');FFont.Items.Add('Microsoft YaHei UI');FFont.Items.Add('Consolas');FFont.Items.Add('Arial');if FFont.Items.IndexOf(Target.Font)<0 then FFont.Items.Add(Target.Font);FFont.ItemIndex:=FFont.Items.IndexOf(Target.Font);
  FScale:=Number(Tab,'ClockDraftScale',Tr('缩放（%）'),110,Target.Scale,60,200);
  FOpacity:=Number(Tab,'ClockDraftOpacity',Tr('透明度（%）'),144,Target.Opacity,20,100);
  LabelAt(Tab,Tr('强调色'),178);B:=TV16Button.Create(Self);FAccent:=B;B.Parent:=Tab;B.Name:='ClockDraftAccent';B.SetBounds(146,178,232,29);B.Swatch:=True;B.Color:=Target.Accent;B.OnClick:=@ColorClick;
  if Target.TemplateIndex>=24 then begin
    LabelAt(Tab,Tr('指针颜色'),212);B:=TV16Button.Create(Self);FHand:=B;B.Parent:=Tab;B.Name:='ClockDraftHand';B.SetBounds(146,212,144,29);B.Swatch:=True;B.Color:=V16Muted;B.OnClick:=@ColorClick;
    if TryStrToInt(FHandColor,I)then B.Color:=I;
    B:=TV16Button.Create(Self);B.Parent:=Tab;B.Caption:=Tr('默认');B.SetBounds(298,212,80,29);B.Tag:=1;B.OnClick:=@ColorClick;
  end;
  if not(Target.TemplateIndex in[8..23])then FZone:=Zones(Tab,'ClockDraftZone',Tr('时区'),Target.Zone,246);
  FEnabled:=Flag(Tab,'ClockDraftEnabled',Tr('启用'),16,284,Target.Enabled);
  FLocked:=Flag(Tab,'ClockDraftLocked',Tr('锁定位置'),142,284,Target.Locked);
  FThrough:=Flag(Tab,'ClockDraftThrough',Tr('鼠标穿透'),268,284,Target.ClickThrough);
  FShowSeconds:=Flag(Tab,'ClockDraftShowSeconds',Tr('显示秒数'),16,316,Target.Seconds);
  FTicks:=Flag(Tab,'ClockDraftTicks',Tr('显示刻度'),142,316,Target.Ticks);FTicks.Visible:=Target.TemplateIndex>=24;
  F24:=Flag(Tab,'ClockDraft24',Tr('24 小时制'),268,316,Target.Format24);
  if Target.TemplateIndex in[8..13]then begin
    Tab:=Page(Tr('工作与收入'));
    FStart:=Edit(Tab,'ClockDraftStart',Tr('开始时间'),MinuteText(Target.Schedule.StartMinute),16);
    FEnd:=Edit(Tab,'ClockDraftEnd',Tr('结束时间'),MinuteText(Target.Schedule.EndMinute),52);
    D:=88;
    if Target.TemplateIndex in[9,11,12]then begin
      FLunchAt:=Edit(Tab,'ClockDraftLunchAt',Tr('午休开始'),MinuteText((Target.Schedule.StartMinute+Target.Schedule.MorningMinutes)mod 1440),D);Inc(D,36);
      I:=(Target.Schedule.EndMinute-Target.Schedule.StartMinute+1440)mod 1440-Target.Schedule.MorningMinutes-Target.Schedule.AfternoonMinutes;
      FLunch:=Number(Tab,'ClockDraftLunch',Tr('休息分钟'),D,I,0,1439);Inc(D,36);
    end;
    if Target.TemplateIndex in[11,12]then begin FPay:=Edit(Tab,'ClockDraftPay',Tr('每日工资'),MoneyText(Target.Schedule.DailyPayCents),D);Inc(D,36);end;
    FDays:=TCheckGroup.Create(Self);FDays.Parent:=Tab;FDays.Name:='ClockDraftDays';FDays.Caption:=Tr('工作日');FDays.SetBounds(16,D+14,362,116);FDays.Columns:=3;
    FDays.Items.Delimiter:='|';FDays.Items.StrictDelimiter:=True;FDays.Items.DelimitedText:=Tr('周一|周二|周三|周四|周五|周六|周日');
    for I:=0 to 6 do FDays.Checked[I]:=(Target.Schedule.WorkDaysMask and(1 shl I))<>0;
    Tab:=Page(Tr('文字'));
    FTitle:=Edit(Tab,'ClockDraftTitle',Tr('标题'),Target.Title,16);FStartLabel:=Edit(Tab,'ClockDraftStartLabel',Tr('开始标签'),Target.StartLabel,52);
    FEndLabel:=Edit(Tab,'ClockDraftEndLabel',Tr('结束标签'),Target.EndLabel,88);FIncome:=Edit(Tab,'ClockDraftIncome',Tr('收入标签'),Target.IncomeLabel,124);FCurrency:=Edit(Tab,'ClockDraftCurrency',Tr('金额前缀'),Target.Currency,160);
  end;
  if Target.TemplateIndex in[17..19]then begin
    Tab:=Page(Tr('计时'));FMinutes:=Number(Tab,'ClockDraftMinutes',Tr('分钟'),16,Target.DurationMS div 60000,0,10080);
    FSeconds:=Number(Tab,'ClockDraftSeconds',Tr('秒'),52,(Target.DurationMS div 1000)mod 60,0,59);
  end;
  if Target.TemplateIndex in[20..23]then begin
    Tab:=Page(Tr('城市'));for I:=0 to ClockCitySlots(Target.TemplateIndex)-1 do FCities[I]:=Zones(Tab,'ClockDraftCity'+IntToStr(I),Tr('城市 ')+IntToStr(I+1),Target.Zones[I],16+I*42);
  end;
  FPages.ActivePageIndex:=0;FSections.ItemIndex:=0;FSections.OnChange:=@SectionChanged;
  FError:=TLabel.Create(Self);FError.Parent:=Self;FError.Name:='ClockDraftError';FError.Caption:='';FError.AutoSize:=False;FError.SetBounds(16,411,400,23);FError.Font.Color:=clRed;
  B:=TV16Button.Create(Self);B.Parent:=Self;B.Name:='ClockDraftCancel';B.Caption:=Tr('取消');B.SetBounds(252,440,76,31);B.OnClick:=@CancelClick;
  B:=TV16Button.Create(Self);B.Parent:=Self;B.Name:='ClockDraftApply';B.Caption:=Tr('应用');B.Primary:=True;B.SetBounds(340,440,76,31);B.OnClick:=@ApplyClick;
  D:=96;ParentForm:=nil;if AOwner is TCustomForm then begin ParentForm:=TCustomForm(AOwner);D:=ParentForm.PixelsPerInch;end;
  AutoAdjustLayout(lapAutoAdjustForDPI,96,D,1,1);
  if ParentForm<>nil then SetBounds(ParentForm.Left+(ParentForm.Width-Width)div 2,ParentForm.Top+(ParentForm.Height-Height)div 2,Width,Height)
  else Position:=poScreenCenter;
  LocalizeUI(Self);
end;
destructor TClockDraftDialog.Destroy;
begin FEdit.Free;inherited;end;
procedure TClockDraftDialog.SectionChanged(Sender:TObject);
begin FPages.ActivePageIndex:=FSections.ItemIndex;end;
procedure TClockDraftDialog.ColorClick(Sender:TObject);
var Picker:TColorDialog;B:TButton;
begin
  if TComponent(Sender).Tag=1 then begin FHandColor:='';FHand.Color:=V16Muted;Exit;end;
  B:=TButton(Sender);Picker:=TColorDialog.Create(Self);
  try Picker.Color:=B.Color;if Picker.Execute then begin B.Color:=Picker.Color;if B=FHand then FHandColor:=IntToStr(Picker.Color);end;finally Picker.Free;end;
end;
procedure TClockDraftDialog.ApplyClick(Sender:TObject);
var S:TWorkSchedule;Span,I,Seconds:Integer;Pay:Double;Err:string;O:TJSONObject;Running:Boolean;Started,Accumulated:QWord;
begin
  try
    FEdit.Name:=FName.Text;FEdit.Theme:=FTheme.ItemIndex;FEdit.Font:=FFont.Text;FEdit.Scale:=FScale.Value;FEdit.Opacity:=FOpacity.Value;FEdit.Accent:=FAccent.Color;FEdit.HandColor:=FHandColor;
    FEdit.Enabled:=FEnabled.Checked;FEdit.Locked:=FLocked.Checked;FEdit.ClickThrough:=FThrough.Checked;FEdit.Seconds:=FShowSeconds.Checked;FEdit.Ticks:=FTicks.Checked;FEdit.Format24:=F24.Checked;
    if FZone<>nil then FEdit.Zone:=ZoneKeys[FZone.ItemIndex];
    if FStart<>nil then begin
      S:=FEdit.Schedule;S.StartMinute:=ParseMinute(FStart.Text);S.EndMinute:=ParseMinute(FEnd.Text);Span:=(S.EndMinute-S.StartMinute+1440)mod 1440;
      if FLunchAt<>nil then begin S.MorningMinutes:=(ParseMinute(FLunchAt.Text)-S.StartMinute+1440)mod 1440;S.AfternoonMinutes:=Span-S.MorningMinutes-FLunch.Value;end;S.WorkDaysMask:=0;
      for I:=0 to 6 do if FDays.Checked[I]then S.WorkDaysMask:=S.WorkDaysMask or(1 shl I);
      if FPay<>nil then begin
        if not TryStrToFloat(FPay.Text,Pay)or IsNan(Pay)or IsInfinite(Pay)or(Pay<0)or(Pay>1000000)then raise Exception.Create(Tr('请输入 0 至 1,000,000 的每日工资'));S.DailyPayCents:=Round(Pay*100);
      end;
      if FEdit.TemplateIndex in[8,10,13]then begin if not ValidateSchedule(CountdownSchedule(S),Err)then raise Exception.Create(Err);end
      else if not ValidateSchedule(S,Err)then raise Exception.Create(Err);FEdit.Schedule:=S;
      FEdit.Title:=FTitle.Text;FEdit.StartLabel:=FStartLabel.Text;FEdit.EndLabel:=FEndLabel.Text;FEdit.IncomeLabel:=FIncome.Text;FEdit.Currency:=FCurrency.Text;
    end;
    if FMinutes<>nil then begin Seconds:=FMinutes.Value*60+FSeconds.Value;if(Seconds<1)or(Seconds>7*86400)then raise Exception.Create(Tr('计时范围为 1 秒至 7 天'));if QWord(Seconds)<>FTarget.DurationMS div 1000 then FEdit.DurationMS:=QWord(Seconds)*1000;end;
    for I:=0 to 3 do if FCities[I]<>nil then FEdit.Zones[I]:=ZoneKeys[FCities[I].ItemIndex];
    // Applying the nested dialog changes only the stage draft, never runtime.
    Running:=FTarget.Running;Started:=FTarget.StartedAt;Accumulated:=FTarget.AccumulatedMS;O:=FEdit.JSON;
    try FTarget.Load(O);FTarget.Running:=Running;FTarget.StartedAt:=Started;FTarget.AccumulatedMS:=Accumulated;finally O.Free;end;ModalResult:=mrOK;
  except on E:Exception do FError.Caption:=E.Message;end;
end;
procedure TClockDraftDialog.CancelClick(Sender:TObject);begin ModalResult:=mrCancel;end;
procedure TClockDraftDialog.KeyDown(var Key:Word;Shift:TShiftState);
begin
  if(ActiveControl is TComboBox)and TComboBox(ActiveControl).DroppedDown then begin inherited;Exit;end;
  if EditorShortcutMatches(eaConfirm,Key,Shift)then begin ApplyClick(nil);Key:=0;Exit;end;
  if EditorShortcutMatches(eaCancel,Key,Shift)then begin CancelClick(nil);Key:=0;Exit;end;
  if Key in[VK_RETURN,VK_ESCAPE]then begin Key:=0;Exit;end;inherited;
end;
function EditClockDraft(Owner:TComponent;Model:TClockInstance;const StyleName:string):Boolean;
var F:TClockDraftDialog;
begin F:=TClockDraftDialog.CreateForClock(Owner,Model,StyleName);try Result:=F.ShowModal=mrOK;finally F.Free;end;end;
end.
