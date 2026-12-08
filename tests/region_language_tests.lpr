program RegionLanguageTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,Menus,CaptureIcons,
 AppLanguage,I18nUI,RegionPicker,RecordOverlay,TestWindowIsolation;
type
 TFrame=class(TRegionPicker)
 public Tick:QWord;procedure Collapse;
 protected function PointerPosition:TPoint;override;function InteractionTick:QWord;override;
  function PointerButtonsDown:Boolean;override;
 end;
 TDriver=class
 public Starts,Actions:Integer;
  procedure Started(Sender:TObject;const R:TRect);procedure Action(Sender:TObject;Command:TRegionCommand);
 end;
var Live,RecordFrame,Countdown:TFrame;Driver:TDriver;Count,I:Integer;Base,OldBase,OldLanguage:string;
 L,Source:TAppLanguage;LH,RH,CH,Header,Grip:HWND;LiveROI,RecordROI,CountdownROI:TRect;
 LiveStart,RecordStart,CountStart,CopyButton,HideButton:TCaptureIconButton;
 Tool:TControl;ToolDown:Boolean;StatusLabel:TLabel;
procedure Check(OK:Boolean;const Text:string);begin Inc(Count);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
function TFrame.PointerPosition:TPoint;begin Result:=Types.Point(-100000,-100000);end;
function TFrame.InteractionTick:QWord;begin Result:=Tick;end;
function TFrame.PointerButtonsDown:Boolean;begin Result:=False;end;
procedure TFrame.Collapse;begin CheckLiveAutoHide;end;
procedure TDriver.Started(Sender:TObject;const R:TRect);begin Inc(Starts);end;
procedure TDriver.Action(Sender:TObject;Command:TRegionCommand);begin Inc(Actions);end;
function Button(P:TRegionPicker;Tag:Integer):TCaptureIconButton;
var K:Integer;B:TCaptureIconButton;
begin Result:=nil;for K:=0 to P.Toolbar.ControlCount-1 do if P.Toolbar.Controls[K]is TCaptureIconButton then begin B:=TCaptureIconButton(P.Toolbar.Controls[K]);if(B.Tag=Tag)and((Tag<>0)or(B.Kind in[11,23]))then Exit(B);end;end;
function Item(Root:TMenuItem;Tag:Integer):TMenuItem;
var K:Integer;M:TMenuItem;
begin Result:=nil;for K:=0 to Root.Count-1 do begin if Root[K].Tag=Tag then Exit(Root[K]);M:=Item(Root[K],Tag);if M<>nil then Exit(M);end;end;
begin
 try
  Application.Initialize;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');OldLanguage:=CurrentLanguagePreference;
  Base:=ExpandFileName('lib\agent-live-toolbar\language-profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;SelectApplicationLanguage('zh-CN');Live:=nil;RecordFrame:=nil;Countdown:=nil;Driver:=TDriver.Create;
  try
   Live:=TFrame.CreatePicker(Types.Rect(100,100,740,460),'开始推流',True);Live.OnAction:=@Driver.Action;Live.OnStart:=@Driver.Started;Live.Tick:=1000;Live.ShowPicker;Live.LiveAutoHide:=True;Live.UpdateSession('7 人观看','',True,True);Live.SetLiveURL('http://127.0.0.1:8765/fixture');Live.Tick:=2000;Live.Collapse;
   RecordFrame:=TFrame.CreatePicker(Types.Rect(150,150,790,510),'开始录屏',True);RecordFrame.OnAction:=@Driver.Action;RecordFrame.OnStart:=@Driver.Started;RecordFrame.ShowPicker;RecordFrame.UpdateSession('已暂停 12:34','继续',True,True);Item(RecordFrame.PopupMenu.Items,31).Click;
   Tool:=nil;for I:=0 to RecordFrame.Overlay.Tools.ControlCount-1 do if(RecordFrame.Overlay.Tools.Controls[I]is TCaptureIconButton)and(RecordFrame.Overlay.Tools.Controls[I].Tag=2)then Tool:=RecordFrame.Overlay.Tools.Controls[I];
   Check(Tool<>nil,'drawing tool exists for language-preservation check');TCaptureIconButton(Tool).Click;ToolDown:=TCaptureIconButton(Tool).Down;
   Countdown:=TFrame.CreatePicker(Types.Rect(200,200,840,560),'开始录屏',True);Countdown.ShowPicker;Countdown.OnStart:=@Driver.Started;Countdown.OnAction:=@Driver.Action;Item(Countdown.PopupMenu.Items,210).Click;Countdown.Start;
   LH:=Live.Handle;Header:=Live.Toolbar.Handle;Grip:=Live.ResizeGrip.Handle;RH:=RecordFrame.Handle;CH:=Countdown.Handle;LiveROI:=Live.Region;RecordROI:=RecordFrame.Region;CountdownROI:=Countdown.Region;
   LiveStart:=Button(Live,0);RecordStart:=Button(RecordFrame,0);CountStart:=Button(Countdown,0);CopyButton:=Button(Live,20);HideButton:=TCaptureIconButton(Live.Toolbar.FindComponent('LiveAutoHideToolbar'));
   StatusLabel:=nil;for I:=0 to Live.Toolbar.ControlCount-1 do if Live.Toolbar.Controls[I]is TLabel then StatusLabel:=TLabel(Live.Toolbar.Controls[I]);
   Check(StatusLabel<>nil,'live status label exists for formatted viewer data');Driver.Starts:=0;Driver.Actions:=0;
   Source:=CurrentLanguage;
   for L:=alTraditionalChinese to alArabic do begin
    SelectApplicationLanguage(LanguageCodes[L]);RelocalizeApplicationUI(Source);
    Live.RefreshLanguage(Source);RecordFrame.RefreshLanguage(Source);Countdown.RefreshLanguage(Source);
    Check((Live.Handle=LH)and(Live.Toolbar.Handle=Header)and(Live.ResizeGrip.Handle=Grip)and(RecordFrame.Handle=RH)and(Countdown.Handle=CH),'language refresh preserves native frame/header/grip HWNDs');
    Check(Live.Active and Live.LiveAutoHide and Live.LiveToolbarCollapsed and RecordFrame.Active,'language refresh preserves running, paused and auto-hidden session state');
    Check(EqualRect(Live.Region,LiveROI)and EqualRect(RecordFrame.Region,RecordROI)and EqualRect(Countdown.Region,CountdownROI),'language refresh preserves all capture rectangles');
    Check(LiveStart.Caption=Tr('停止直播'),'running live caption changes immediately');
    Check((CopyButton.Caption=Tr('复制直播地址'))or(CopyButton.Caption=Tr('复制地址')),'copy label immediately follows the selected language');
    Check(HideButton.Hint=Tr('自动隐藏工具条：已开启'),'auto-hide hint immediately follows the selected language');
    Check(RecordStart.Caption='12:34','paused recording keeps its measured timer text');
    Check(Item(RecordFrame.PopupMenu.Items,0).Caption=Tr('继续'),'paused action relabels without changing the pause state');
    Check(Item(Countdown.PopupMenu.Items,210).Caption='10'+Tr(' 秒'),'generated countdown menu entries relabel immediately');
    Check(Copy(CountStart.Caption,Length(CountStart.Caption)-Length(Tr(' 秒'))+1,MaxInt)=Tr(' 秒'),'in-flight countdown suffix relabels without starting the recorder');
    Check(Pos(Format(Tr('%d 人观看'),[7]),StatusLabel.Hint)>0,'formatted viewer status relabels while retaining the actual viewer count');
    Check(TCaptureIconButton(Tool).Down=ToolDown,'selected drawing tool remains selected');
    Check((Driver.Starts=0)and(Driver.Actions=0),'language refresh invokes no start, pause, stop or capture callbacks');
    Check(not IsWindowVisible(Live.Handle)and not IsWindowVisible(Live.Toolbar.Handle)and not IsWindowVisible(RecordFrame.Toolbar.Handle),'language refresh never shows hidden fixture surfaces');
    Source:=L;
   end;
   SelectApplicationLanguage('zh-CN');RelocalizeApplicationUI(Source);Live.RefreshLanguage(Source);RecordFrame.RefreshLanguage(Source);Countdown.RefreshLanguage(Source);
   Check(LiveStart.Caption='停止直播','switching back to Chinese updates the same live window');
   Check(Item(RecordFrame.PopupMenu.Items,0).Caption='继续','switching back restores the same paused command');
   Check((Live.Handle=LH)and Live.LiveToolbarCollapsed and(TCaptureIconButton(Tool).Down=ToolDown),'round-trip language changes retain live and drawing state');
   HideTestApplicationWindow;Check(not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'language fixture application proxy stays hidden');
   WriteLn('PASS ',Count,' hidden region-language component/state checks; no stream or screen capture');
  finally Countdown.Free;RecordFrame.Free;Live.Free;Driver.Free;StopTestDesktopServices;SelectApplicationLanguage(OldLanguage);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldBase)));end;
 except on E:Exception do begin WriteLn(E.ClassName,': ',E.Message);Halt(1);end;end;
end.
