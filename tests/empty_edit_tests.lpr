program EmptyEditTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,StdCtrls,AppLanguage,AppConfig,
 ToolsConfig,SettingsDialog,V16Pages,V16Style,DesktopServices,NativeShare,TestWindowIsolation;
var Owner:TForm;F:TClockSettingsForm;Share:TSharePage;E:TEdit;C:TDesktopToolsConfig;
 Base,Previous:string;Checks:Integer;
procedure Check(OK:Boolean;const Detail:string);begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\live-hotfix\edits-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Owner:=nil;F:=nil;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;SelectApplicationLanguage('zh-TW');
   Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.Position:=poDesigned;Owner.SetBounds(20000,20000,720,540);
   E:=V16Edit(Owner,Owner,'',0,0,200);E.Name:='EmptyNamedField';Check(E.Text='','naming an empty native data edit does not turn its component ID into user text');
   E.Text:='個人標籤';E.Name:='RenamedField';Check(E.Text='個人標籤','renaming preserves nonempty user text');
   E.Text:='';E.Name:='EmptyAgain';Check(E.Text='','renaming after clearing also keeps the data field empty');
   C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';C.LiveAccessKey:='';SaveToolsConfig(C);
   F:=TClockSettingsForm.CreateSettings(nil,LoadConfig);F.ShowInTaskbar:=stNever;F.Position:=poDesigned;F.SetBounds(20000,20000,F.Width,F.Height);F.SelectToolPage(4);
   E:=TEdit(F.FindComponent('LiveAccessKey'));Check((E<>nil)and(E.Text=''),'fresh live settings show a genuinely empty password-free key');
   Check(F.ToolsValue.LiveAccessKey='','reading a fresh settings form does not invent a live key');
   F.SelectToolPage(9);TButton(F.FindComponent('SettingsSave')).Click;Check(LoadToolsConfig.LiveAccessKey='','saving another page cannot persist the LiveAccessKey component name');
   Share:=TSharePage.Create(Owner);Share.Parent:=Owner;
   Check(TEdit(Share.FindComponent('ShareAccessKey')).Text='','fresh IM settings keep the optional access key empty');
   Check(TEdit(Share.FindComponent('ShareFolder')).Text=DefaultShareRoot,'the default shared directory is the real share_data path rather than the ShareFolder component name');
   Check(Services.Share.Config.AccessKey='','constructing settings does not alter the share key in memory or JSON');
   WriteLn('PASS ',Checks,' empty named edit and optional key checks');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally F.Free;Owner.Free;StopTestDesktopServices;SelectApplicationLanguage('zh-CN');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
