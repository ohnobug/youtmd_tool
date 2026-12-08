program LiveLanguageTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,
 ExtCtrls,ComCtrls,Menus,fpjson,fphttpclient,jsonparser,LCLStrConsts,WinSock,
 AppLanguage,I18nUI,DesktopTools,SettingsDialog,ToolsConfig,AppConfig,
 DesktopServices,WidgetModel,V16Pages,V16Style,ScreenSelector,NativeShare,ConfigStore,ActionShortcuts,
 TestWindowIsolation,WorkspaceWindowIsolation;
type
 TTools=class(TDesktopTools)
 public Stops,Changes:Integer;Publishing:Boolean;
  procedure Snapshot;procedure Changed(Sender:TObject);
 protected function LivePublisherActive:Boolean;override;
  procedure StopLivePublisher;override;procedure GetLiveInterfaces(List:TStrings);override;
  function InteractiveSessionWindows:Boolean;override;
 end;
 TEvents=class
 public Changes:Integer;procedure Changed(Sender:TObject);end;
var Owner:TForm;Tools:TTools;F,Fresh:TClockSettingsForm;LanguageCombo,PositionCombo,DataCombo:TComboBox;
 SaveButton:TButton;Navigation:TListBox;UserEdit:TEdit;DataMemo:TMemo;B:TBitmap;Pin:TForm;
 Days:TCheckGroup;Checks,Pass,I,J,K,OldRows,ScanCount,ReloadCount:Integer;L,PreviousLanguage:TAppLanguage;
 Previous,Base,BeforeConfig,Session,Status,OriginalURL,Expected,Part:string;C:TDesktopToolsConfig;
 ShareConfig:TShareConfig;M:TClockInstance;O:TJSONObject;A:TJSONArray;HTTP:TFPHTTPClient;
 Values:TStringList;Events:TEvents;Bounds:TRect;EditorKeys:TActionShortcuts;Action:TEditorAction;
const Navs:array[0..9]of string=('录像列表','截屏列表','截屏设置','录屏设置','桌面直播','IM文件共享','鼠标样式','桌面时钟','快捷键','帮助与关于');
 FreshOrder:array[0..3]of TAppLanguage=(alRussian,alTraditionalChinese,alArabic,alSimplifiedChinese);
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);end;
function TTools.LivePublisherActive:Boolean;begin Result:=Publishing;end;
procedure TTools.StopLivePublisher;begin Inc(Stops);Publishing:=False;end;
procedure TTools.GetLiveInterfaces(List:TStrings);begin List.Clear;List.Add('127.0.0.1');end;
function TTools.InteractiveSessionWindows:Boolean;begin Result:=False;end;
procedure TTools.Changed(Sender:TObject);begin Inc(Changes);end;
procedure TTools.Snapshot;
var Info:TJSONObject;
begin Info:=TJSONObject.Create(['viewers',2,'maxViewers',10]);try A:=TJSONArray.Create;A.Add('http://127.0.0.1:18765/current-key/');Info.Add('urls',A);ApplyLiveStatus(2,Info);finally Info.Free;end;end;
procedure TEvents.Changed(Sender:TObject);begin Inc(Changes);end;
function FreePort:Integer;
var W:TWSAData;S:TSocket;A:TSockAddrIn;N:Integer;
begin
 WSAStartup($202,W);S:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
 try FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);if bind(S,A,SizeOf(A))<>0 then RaiseLastOSError;N:=SizeOf(A);getsockname(S,A,N);Result:=ntohs(A.sin_port);
 finally closesocket(S);WSACleanup;end;
end;
function SectionText(const Name:string):string;
var Data:TJSONObject;
begin Data:=LoadConfigObject(Name);try Result:=Data.AsJSON;finally Data.Free;end;end;
function ChatState:string;
var Data:TJSONData;
begin Data:=GetJSON(HTTP.Get(Services.Share.URL+'?im=chat&since=0'));try Result:=TJSONObject(Data).Get('session','');finally Data.Free;end;end;
function FindLabel(const Text:string):TLabel;
var N:Integer;
begin Result:=nil;for N:=0 to F.ComponentCount-1 do if(F.Components[N]is TLabel)and(TLabel(F.Components[N]).Caption=Text)then Exit(TLabel(F.Components[N]));end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');PreviousLanguage:=CurrentLanguage;
 Base:=ExpandFileName('lib\live-language\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Owner:=nil;Tools:=nil;Pin:=nil;HTTP:=nil;Events:=nil;Values:=nil;B:=nil;
 try
  try
   SelectApplicationLanguage('zh-CN');SaveLanguagePreference('zh-CN');
   C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';C.LiveAddress:='127.0.0.1';C.LiveAccessKey:='next-key';
   C.ScreenshotDir:=Base+'\保存';C.RecordDir:=Base+'\录像';SaveToolsConfig(C);
   InitializeTestDesktopServices;HideTestApplicationWindow;InstallWorkspaceWindowIsolation;
   ShareConfig:=Services.Share.Config;ShareConfig.Root:=Base;ShareConfig.Address:='127.0.0.1';ShareConfig.Port:=FreePort;ShareConfig.AccessKey:='fixture-key';ShareConfig.Enabled:=True;Services.Share.Start(ShareConfig);
   HTTP:=TFPHTTPClient.Create(nil);HTTP.ConnectTimeout:=1000;HTTP.IOTimeout:=1000;Session:=ChatState;
   Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.Position:=poDesigned;Owner.SetBounds(20000,20000,100,100);
   Tools:=TTools.Create(Owner,nil);Tools.OnSettingsChanged:=@Tools.Changed;Tools.Publishing:=True;Tools.Snapshot;
   F:=Tools.SettingsWorkspace;F.Position:=poDesigned;F.ShowInTaskbar:=stNever;F.SetBounds(20000,20000,F.Width,F.Height);F.SelectToolPage(9);F.HandleNeeded;
   LanguageCombo:=TComboBox(F.FindComponent('ApplicationLanguage'));SaveButton:=TButton(F.FindComponent('SettingsSave'));
   Navigation:=nil;PositionCombo:=nil;Days:=nil;
   for I:=0 to F.ComponentCount-1 do if F.Components[I]is TListBox then Navigation:=TListBox(F.Components[I]);
   // Nested clock controls are owned by the clock page, not by the workspace.
   for I:=0 to F.ComponentCount-1 do if F.Components[I]is TClockPage then begin
    with TClockPage(F.Components[I])do for J:=0 to ComponentCount-1 do begin
     if(Components[J]is TComboBox)and(TComboBox(Components[J]).Items.Count=5)and(TComboBox(Components[J]).Items[0]='自由拖动')then PositionCombo:=TComboBox(Components[J]);
     if Components[J]is TCheckGroup then Days:=TCheckGroup(Components[J]);
    end;
   end;
   Check((Navigation<>nil)and(PositionCombo<>nil)and(Days<>nil),'actual cached ten-page navigation and nested clock controls exist');
   UserEdit:=TEdit.Create(F);UserEdit.Parent:=F;UserEdit.Text:='保存';UserEdit.TextHint:='实例名称';UserEdit.Visible:=False;
   DataMemo:=TMemo.Create(F);DataMemo.Parent:=F;DataMemo.Text:='开始'+LineEnding+'复制';DataMemo.Visible:=False;
   Events:=TEvents.Create;DataCombo:=TComboBox.Create(F);DataCombo.Parent:=F;DataCombo.Style:=csDropDownList;DataCombo.Items.AddObject('保存',Events);DataCombo.ItemIndex:=0;DataCombo.OnChange:=@Events.Changed;DataCombo.Visible:=False;
   Days.Checked[0]:=True;Days.Checked[1]:=False;PositionCombo.ItemIndex:=3;Days.Visible:=False;
   B:=TBitmap.Create;B.SetSize(32,24);B.Canvas.Brush.Color:=clTeal;B.Canvas.FillRect(B.Canvas.ClipRect);
   ShowScreenshotAt(B,Types.Point(20000,20000),nil,False);for I:=0 to Screen.FormCount-1 do if Screen.Forms[I].ClassName='TPinForm'then Pin:=Screen.Forms[I];
   Check((Pin<>nil)and not Pin.Visible,'synthetic pin stays hidden and never captures desktop pixels');
   F.SelectToolPage(0);OldRows:=F.MediaList.ScanCount;F.SelectToolPage(9);SaveButton.Click;
   BeforeConfig:=SectionText('tools');OriginalURL:=Tools.CurrentLiveURL;Bounds:=F.BoundsRect;Values:=TStringList.Create;
   for Pass:=0 to 1 do for L:=alTraditionalChinese to alArabic do begin
    F.SelectToolPage(9);C:=F.ToolsValue;if not ValidateToolsConfig(C,Status)then raise Exception.Create('before save '+LanguageCodes[L]+': '+Status+' keys='+C.ScreenshotKey+'|'+C.RecordKey+'|'+C.LiveKey);
    LanguageCombo.ItemIndex:=Ord(L)+1;SaveButton.HandleNeeded;SendMessageW(SaveButton.Handle,BM_CLICK,0,0);
    Check((CurrentLanguage=L)and(SavedLanguagePreference=LanguageCodes[L]),'native Save applies and persists language immediately '+LanguageCodes[L]);
    Check((Tools.SettingsWorkspace=F)and(F.BoundsRect=Bounds),'language refresh preserves the same workspace and bounds '+LanguageCodes[L]);
    Check((TButton(F.FindComponent('SettingsSave')).Caption=Tr('保存'))and(F.Caption=ProductName),'cached title and footer use current language '+LanguageCodes[L]);
    for I:=0 to 9 do begin F.SelectToolPage(I);Check(Navigation.Items[I]=Tr(Navs[I]),'cached page '+IntToStr(I)+' navigation is current '+LanguageCodes[L]);end;
    Check((FindLabel(Tr('界面语言'))<>nil)and(FindLabel(Tr('直播设置'))<>nil)and(FindLabel(Tr('语言设置'))<>nil),'About and live labels relocalize throughout hidden pages '+LanguageCodes[L]);
    Values.StrictDelimiter:=True;Values.Delimiter:='|';Values.DelimitedText:=Tr('自由拖动|左上角|右上角|左下角|右下角');
    Check((PositionCombo.Items.Text=Values.Text)and(PositionCombo.ItemIndex=3),'catalog composite options translate while selection is retained '+LanguageCodes[L]);
    EditorKeys:=TActionShortcuts.Create;
    try for Action:=Low(TEditorAction)to High(TEditorAction)do begin
     EditorKeys.Choices(Action,Values);
     Check(TComboBox(F.FindComponent('EditorShortcut_'+EditorActionName(Action))).Items.Text=Values.Text,'all local shortcut alternatives are rebuilt from their stable binding IDs '+EditorActionName(Action)+' '+LanguageCodes[L]);
    end;finally EditorKeys.Free;end;
    Check(Days.Checked[0]and not Days.Checked[1],'weekday choices retain their checked state '+LanguageCodes[L]);
    Check((UserEdit.Text='保存')and(TrimRight(DataMemo.Text)='开始'+LineEnding+'复制')and(DataCombo.Text='保存')and(Events.Changes=0),'user labels OCR text and object-backed names never translate or fire changes '+LanguageCodes[L]);
    Check((SectionText('tools')=BeforeConfig)and(Tools.CurrentLiveURL=OriginalURL)and Tools.Publishing and(Tools.Stops=0),'language save preserves configuration, live URL and active publisher '+LanguageCodes[L]);
    Check(Services.Share.Running and(ChatState=Session),'the real loopback file-share listener and IM session stay alive '+LanguageCodes[L]);
    Check((F.MediaList.ScanCount>=OldRows)and(TMenuItem(F.MediaList.FindComponent('MediaDelete')).Caption=Tr('删除')),'cached media menu uses the selected language '+LanguageCodes[L]);
    Check(Pin.Caption=Tr('截图 · 拖动图片移动'),'an already-open pin relocalizes without re-creating its image '+LanguageCodes[L]);
   end;
   F.SelectToolPage(9);LanguageCombo.ItemIndex:=1;SaveButton.Click;
   Check((CurrentLanguage=alSimplifiedChinese)and(Navigation.Items[0]='录像列表')and(PositionCombo.Items[0]='自由拖动'),'returning from Arabic restores simplified Chinese in all cached controls');
   Check(rsmbCancel=Tr('取消'),'new native standard dialogs use the active language immediately');
   SelectApplicationLanguage('en');SaveLanguagePreference('en');Fresh:=TClockSettingsForm.CreateSettings(nil,LoadConfig);
   try
    Fresh.ShowInTaskbar:=stNever;Fresh.Position:=poDesigned;Fresh.SetBounds(20000,20000,Fresh.Width,Fresh.Height);Fresh.SelectToolPage(9);
    for J:=Low(FreshOrder)to High(FreshOrder)do begin
     L:=FreshOrder[J];C:=Fresh.ToolsValue;if not ValidateToolsConfig(C,Status)then raise Exception.Create('fresh before save: '+Status);
     TComboBox(Fresh.FindComponent('ApplicationLanguage')).ItemIndex:=Ord(L)+1;TButton(Fresh.FindComponent('SettingsSave')).Click;
     Check(CurrentLanguage=L,'a workspace constructed in English switches immediately to '+LanguageCodes[L]);
     Expected:=Tr('界面语言');Part:=Tr('语言设置');K:=0;
     for I:=0 to Fresh.ComponentCount-1 do if Fresh.Components[I]is TLabel then begin
      if TLabel(Fresh.Components[I]).Caption=Expected then K:=K or 1;
      if TLabel(Fresh.Components[I]).Caption=Part then K:=K or 2;
     end;
     Check(K=3,'distinct source labels keep identity after an ambiguous English translation '+LanguageCodes[L]);
    end;
   finally Fresh.Free;end;
   F.Hide;Check((Tools.SettingsWorkspace=F)and(UserEdit.Text='保存'),'closing to cache and reopening preserves the same localized workspace and user draft');
   Check(TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'all native desktop children stay isolated and system cursors remain protected');
   WriteLn('PASS ',Checks,' immediate language, cached UI and active-session checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);if Tools<>nil then WriteLn('STATUS ',TLabel(F.FindComponent('SettingsStatus')).Caption);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally
  Pin.Free;B.Free;Values.Free;Tools.Free;Events.Free;Owner.Free;HTTP.Free;StopTestDesktopServices;UninstallWorkspaceWindowIsolation;
  SelectApplicationLanguage(LanguageCodes[PreviousLanguage]);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));
 end;
end.
