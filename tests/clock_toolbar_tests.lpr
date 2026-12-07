program ClockToolbarTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,ExtCtrls,
 AppLanguage,WidgetModel,V16DesktopPreview,V16Style;
type TStageAccess=class(TClockLayoutStage)
 public procedure LayoutAt(DPI:Integer);
end;
procedure TStageAccess.LayoutAt(DPI:Integer);begin LayoutToolbarForDPI(DPI);end;
var Stage:TStageAccess;Collection:TClockCollection;Clock:TClockInstance;
 Bar,ScaleText:TPanel;Monitor:TComboBox;Save,Cancel:TButton;
 L:TAppLanguage;DPI,Zoom,J,Checks:Integer;Base,Previous:string;R:TRect;
procedure Check(OK:Boolean;const Detail:string);
begin if not OK then begin WriteLn('FAIL '+Detail);Halt(1);end;Inc(Checks);end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\clock-toolbar-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
 Collection:=TClockCollection.Create;
 try
  while Collection.Count>0 do Collection.Remove(Collection.Item(0));Clock:=Collection.Add(24);Clock.Enabled:=True;Clock.Monitor:=0;
  for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
   SelectApplicationLanguage(LanguageCodes[L]);Stage:=TStageAccess.CreateEditor(nil,Collection,Clock.ID);
   try
    Stage.SetBounds(20000,20000,1920,1080);
    Bar:=TPanel(Stage.FindComponent('ClockLayoutToolbar'));ScaleText:=TPanel(Stage.FindComponent('ClockLayoutScale'));
    Monitor:=TComboBox(Stage.FindComponent('ClockLayoutMonitor'));Save:=TButton(Stage.FindComponent('ClockLayoutSave'));Cancel:=TButton(Stage.FindComponent('ClockLayoutCancel'));
    if Bar.Caption<>''then WriteLn('Unexpected toolbar caption: ',Bar.Caption);
    Check(Bar.Caption='','toolbar never paints its internal component name in the gaps');
    Check(ScaleText is TWinControl,'percentage is an isolated native readout');
    for DPI:=0 to 2 do begin
     Stage.LayoutAt(96+DPI*48);ScaleText.HandleNeeded;Monitor.HandleNeeded;Bar.HandleNeeded;
     Check(GetWindowTextLengthW(Bar.Handle)=0,'native toolbar caption remains empty after DPI layout');
     Check(IsWindow(ScaleText.Handle),'percentage has a real HWND');
     Check((Monitor.Left+Monitor.Width<ScaleText.Left)and(ScaleText.Left+ScaleText.Width<Save.Left)and(Save.Left+Save.Width<Cancel.Left),'toolbar controls never overlap');
     Check((Monitor.Top=ScaleText.Top)and(ScaleText.Top=Save.Top)and(Save.Top=Cancel.Top),'toolbar controls share one baseline');
     Check(Cancel.Left+Cancel.Width<Bar.Width,'actions stay inside the toolbar');
     for Zoom:=0 to 2 do begin
      Stage.SelectedClock.Scale:=60+Zoom*70;Stage.LayoutAt(96+DPI*48);
      Check(ScaleText.Caption=IntToStr(60+Zoom*70)+'%','readout contains only the actual percentage');
      for J:=1 to Length(ScaleText.Caption)do Check(Ord(ScaleText.Caption[J])<128,'readout contains no locale-dependent bytes');
      R:=ScaleText.BoundsRect;Stage.LayoutAt(96+DPI*48);Check(EqualRect(R,ScaleText.BoundsRect),'repeated layout keeps the readout stable');
     end;
    end;
    Check(Clock.Scale=100,'toolbar changes remain in the editor draft');
   finally Stage.Free;end;
  end;
 finally Collection.Free;SelectApplicationLanguage('zh-CN');SetEnvironmentVariable('LOCALAPPDATA',PChar(Previous));end;
 WriteLn('PASS ',Checks,' clock toolbar native readout, DPI, language and geometry checks');
end.
