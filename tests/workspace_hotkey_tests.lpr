program WorkspaceHotkeyTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Controls,StdCtrls,AppConfig,ToolsConfig,
 SettingsDialog,DesktopTools,V16Style,TestWindowIsolation,WorkspaceWindowIsolation;
type
 TSettingsFixture=class(TClockSettingsForm)
 public procedure Hidden;
 end;
 TDriver=class
 public Tools:TDesktopTools;Settings:TSettingsFixture;
  procedure Editing(Sender:TObject);procedure Page(Sender:TObject);
 end;
var Owner,Probe:TForm;Tools:TDesktopTools;Settings:TSettingsFixture;Driver:TDriver;
 Config:TDesktopToolsConfig;Keys:array[0..5]of UINT;KeyNames:array[0..5]of string;
 Fields:array[0..11]of TComboBox;I,N,Found,Count:Integer;Base,Previous:string;CanClose:Boolean;

procedure Check(OK:Boolean;const S:string);
begin Inc(Count);if not OK then raise Exception.Create('FAIL '+S);WriteLn('PASS ',S);end;
procedure TSettingsFixture.Hidden;begin DoHide;end;
procedure TDriver.Editing(Sender:TObject);begin Tools.SetHotkeyInputActive(Settings.EditingHotkey);end;
procedure TDriver.Page(Sender:TObject);begin Editing(Sender);end;

function Available(K:UINT):Boolean;
begin
 Result:=RegisterHotKey(Probe.Handle,49001,MOD_CONTROL or MOD_ALT or MOD_SHIFT,K);
 if Result then UnregisterHotKey(Probe.Handle,49001);
end;
procedure CheckAll(Free:Boolean;const S:string);
var K:Integer;
begin for K:=0 to 5 do Check(Available(Keys[K])=Free,S+' action '+IntToStr(K+1));end;

begin
 try
  Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  Base:=ExpandFileName('lib\live-frame-fix\profile-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
  InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;
  Owner:=TForm.CreateNew(nil);Probe:=TForm.CreateNew(nil);Tools:=nil;Settings:=nil;Driver:=TDriver.Create;
  try
   Owner.ShowInTaskbar:=stNever;Probe.ShowInTaskbar:=stNever;Owner.HandleNeeded;Probe.HandleNeeded;
   N:=0;for I:=VK_F13 to VK_F24 do if Available(I)then begin Keys[N]:=I;KeyNames[N]:='Ctrl+Alt+Shift+F'+IntToStr(I-VK_F1+1);Inc(N);if N=6 then Break;end;
   Check(N=6,'six unused test chords are available without touching configured F1/F2/F3');
   Config:=LoadToolsConfig;Config.ScreenshotKey:=KeyNames[0];Config.RecordKey:=KeyNames[1];Config.LiveKey:=KeyNames[2];Config.RecordStopKey:=KeyNames[3];Config.RecordPauseKey:=KeyNames[4];Config.LiveStopKey:=KeyNames[5];Config.ScreenshotDir:=Base+'\shots';Config.RecordDir:=Base+'\recordings';SaveToolsConfig(Config);
   Tools:=TDesktopTools.Create(Owner,nil);Check(Tools.RegisterKeys='','the configured test hotkeys register successfully');CheckAll(False,'initial registration owns the real OS hotkey');
   Settings:=TSettingsFixture.CreateSettings(nil,LoadConfig);Driver.Tools:=Tools;Driver.Settings:=Settings;
   Settings.OnHotkeyEditingChanged:=@Driver.Editing;Settings.OnPageChanged:=@Driver.Page;
   for I:=0 to 9 do begin Settings.SelectToolPage(I);CheckAll(False,'ordinary workspace page '+IntToStr(I)+' keeps hotkeys registered');end;
   Found:=0;
   for I:=0 to 11 do begin Fields[I]:=TComboBox(Settings.FindComponent('GlobalHotkey_'+IntToStr(I)));if Fields[I]<>nil then Inc(Found);end;
   Check(Found=12,'local and central hotkey pages share twelve native choice fields');
   for I:=0 to 11 do begin
    Check(Assigned(Fields[I].OnEnter)and Assigned(Fields[I].OnExit),'hotkey field has focused-input lifecycle '+IntToStr(I));
    Fields[I].OnEnter(Fields[I]);Check(Settings.EditingHotkey,'entering the hotkey field suspends its host');CheckAll(True,'typing a chord temporarily frees hotkeys');
    Check((Fields[I]is TV16Combo)and(Fields[I].Style=csDropDownList),'the field uses the native combo with its own focused border');
    Tools.Reload;CheckAll(True,'reloading settings cannot reactivate hotkeys during chord entry');
    Fields[I].OnExit(Fields[I]);Check(not Settings.EditingHotkey,'leaving the hotkey field restores its host');CheckAll(False,'field exit restores registered hotkeys');
    Check(not TV16Card(Fields[I].Parent).Selected,'focus does not select the containing settings card');
    Fields[I].OnDropDown(Fields[I]);CheckAll(True,'opening a choice list temporarily frees registered chords');
    Fields[I].OnCloseUp(Fields[I]);CheckAll(False,'closing an unfocused choice list restores registration');
   end;
   Fields[0].OnEnter(Fields[0]);Settings.OnDeactivate(Settings);CheckAll(False,'deactivating settings restores desktop shortcuts');
   Fields[0].OnEnter(Fields[0]);Settings.Hidden;CheckAll(False,'hiding settings restores desktop shortcuts');
   Fields[0].OnEnter(Fields[0]);Settings.SelectToolPage(0);CheckAll(False,'navigating away from chord entry restores shortcuts');
   Fields[0].OnEnter(Fields[0]);CanClose:=False;Settings.OnCloseQuery(Settings,CanClose);Check(CanClose,'normal close remains permitted');CheckAll(False,'normal close query restores shortcuts before disposal');
   Settings.Free;Settings:=nil;Tools.Free;Tools:=nil;CheckAll(True,'shutdown releases only this fixture hotkeys');
   WriteLn('PASS ',Count,' settings hotkey lifecycle checks');
  finally Settings.Free;Tools.Free;Driver.Free;Probe.Free;Owner.Free;UninstallWorkspaceWindowIsolation;StopTestDesktopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(Previous));end;
 except on E:Exception do begin WriteLn(E.Message);Halt(1);end;end;
end.
