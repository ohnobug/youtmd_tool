program WorkspaceTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces, Forms, Classes, SysUtils, Windows, StdCtrls, Controls, SettingsDialog, DesktopTools, ToolsConfig, AppConfig, TestWindowIsolation, WorkspaceWindowIsolation;
type TDriver=class
  Applied:Integer;
  procedure SettingsChanged(Sender:TObject);
end;
var Owner:TForm; Tools:TDesktopTools; Workspace,Previous:TClockSettingsForm; Driver:TDriver;
    Nav:TListBox; Edit:TComboBox; SaveButton,CancelButton:TButton; Config:TDesktopToolsConfig;
    Base,OldBase:string; I,Count:Integer;
procedure Check(OK:Boolean; const Name:string);
begin Inc(Count); if not OK then begin WriteLn('FAIL: '+Name); Flush(Output); Halt(1); end; WriteLn('PASS: '+Name); end;
procedure TDriver.SettingsChanged(Sender:TObject);
begin Inc(Applied); end;
function FindWorkspace:TClockSettingsForm;
var J:Integer;
begin Result:=nil; for J:=0 to Screen.FormCount-1 do if Screen.Forms[J] is TClockSettingsForm then Exit(TClockSettingsForm(Screen.Forms[J])); end;
procedure SelectKey(const Value:string);
begin Edit.ItemIndex:=Edit.Items.IndexOf(GlobalHotkeyChoiceCaption(Value));Check(Edit.ItemIndex>=0,'requested global chord is a selectable candidate');Edit.OnChange(Edit);end;
begin
  Application.Initialize; OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  Base:=ExpandFileName('lib\tests\workspace-'+IntToStr(GetCurrentProcessId)); ForceDirectories(Base);
  SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
  InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;
  Driver:=TDriver.Create; Owner:=TForm.CreateNew(nil); Tools:=nil;
  try
    Config:=LoadToolsConfig; Config.ScreenshotKey:='Ctrl+Shift+F10'; Config.RecordKey:='Ctrl+Shift+F11';Config.RecordStopKey:=Config.RecordKey;Config.RecordPauseKey:=''; Config.LiveKey:='Ctrl+Shift+F13';Config.LiveStopKey:=Config.LiveKey;
    Config.ScreenshotDir:=Base+'\shots'; Config.RecordDir:=Base+'\recordings'; SaveToolsConfig(Config);
    Tools:=TDesktopTools.Create(Owner,nil); Tools.OnSettingsChanged:=@Driver.SettingsChanged;
    Tools.ShowLibrary(nil); Workspace:=FindWorkspace;
    Check(Assigned(Workspace)and Workspace.IsFileView,'tray action opens a file list workspace');
    Nav:=nil;
    for I:=0 to Workspace.ComponentCount-1 do if Workspace.Components[I] is TListBox then Nav:=TListBox(Workspace.Components[I]);
    Check((Nav<>nil)and(Nav.ItemIndex=0)and(Nav.Items[0]='录像列表'),'tray action defaults to recording list');
    Previous:=Workspace; Tools.ShowSettings(nil); Workspace:=FindWorkspace;
    Check((Workspace=Previous)and not Workspace.IsFileView,'settings reuse the same window and right pane');
    Edit:=nil; SaveButton:=nil; CancelButton:=nil;
    for I:=0 to Workspace.ComponentCount-1 do
    begin
      if Workspace.Components[I].Name='GlobalHotkey_0'then Edit:=TComboBox(Workspace.Components[I]);
      if (Workspace.Components[I] is TButton)and(TButton(Workspace.Components[I]).Caption='保存') then SaveButton:=TButton(Workspace.Components[I]);
      if (Workspace.Components[I] is TButton)and(TButton(Workspace.Components[I]).Caption='取消') then CancelButton:=TButton(Workspace.Components[I]);
    end;
    Check(Assigned(Edit)and Assigned(SaveButton),'configuration fields and save are available');
    SelectKey('Ctrl+Alt+F10'); SaveButton.Click; Config:=LoadToolsConfig;
    Check((Driver.Applied=1)and(Config.ScreenshotKey='Ctrl+Alt+F10'),'save persists settings and invokes host refresh');
    Check(HotkeyMenuCaption('截屏',Config.ScreenshotKey)='截屏'+#9+'Ctrl+Alt+F10','menu reflects the newly saved shortcut');
    Check(HotkeyMenuCaption('录屏','')='录屏','missing shortcut leaves a plain action name');
    Tools.ShowLibrary(nil); Check((FindWorkspace=Previous)and(Nav.ItemIndex=0),'tray double click always returns to recording list');
    Tools.ShowSettings(nil); SelectKey('Ctrl+Alt+F11'); CancelButton.Click; Application.ProcessMessages;
    Check(LoadToolsConfig.ScreenshotKey='Ctrl+Alt+F10','cancel does not overwrite saved values');
    Tools.ShowSettings(nil); Workspace:=FindWorkspace;
    Check(Workspace.ToolsValue.ScreenshotKey='Ctrl+Alt+F10','reopening configuration reloads saved values');
  finally Tools.Free; Owner.Free; Driver.Free; UninstallWorkspaceWindowIsolation; StopTestDesktopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(OldBase)); end;
  WriteLn('PASS: ',Count,' workspace workflow checks');
end.
