program HotkeyRegistrationTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,AppConfig,ToolsConfig,ConfigStore,DesktopTools,TestWindowIsolation,WorkspaceWindowIsolation;

type
  THotkey=record Modifiers,Key:UINT;Caption:string;end;
  TObserver=class
    Notices:TStringList;
    constructor Create;
    destructor Destroy;override;
    procedure Notice(const Value:string);
  end;
const
  ProbeFirst=22000;ProbeLast=22199;HotkeyNoRepeat=$4000;
  ModifierSets:array[0..3]of UINT=(MOD_CONTROL or MOD_ALT or MOD_SHIFT,MOD_CONTROL or MOD_SHIFT,MOD_ALT or MOD_SHIFT,MOD_CONTROL or MOD_ALT);
var
  Owner,Probe:TForm;Tools:TDesktopTools;Observer:TObserver;
  InitialKeys,ReplacementKeys:array[0..2]of THotkey;
  Config:TDesktopToolsConfig;Settings:TJsonSettings;
  Base,PreviousBase:string;G:TGUID;I,J,Found,Checks:Integer;Candidate:THotkey;
  ErrorText:string;

constructor TObserver.Create;
begin inherited;Notices:=TStringList.Create;end;
destructor TObserver.Destroy;
begin Notices.Free;inherited;end;
procedure TObserver.Notice(const Value:string);
begin Notices.Add(Value);end;
procedure Check(OK:Boolean;const Value:string);
begin Inc(Checks);if not OK then raise Exception.Create(Value);WriteLn('PASS ',Value);end;
function CaptionFor(Modifiers,Key:UINT):string;
begin Result:='';if(Modifiers and MOD_CONTROL)<>0 then Result:=Result+'Ctrl+';if(Modifiers and MOD_ALT)<>0 then Result:=Result+'Alt+';if(Modifiers and MOD_SHIFT)<>0 then Result:=Result+'Shift+';Result:=Result+'F'+IntToStr(Key-VK_F1+1);end;
procedure ClearProbes;
var ID:Integer;
begin if Probe<>nil then for ID:=ProbeFirst to ProbeLast do Windows.UnregisterHotKey(Probe.Handle,ID);end;
procedure CheckOccupied(const Hotkey:THotkey;ID:Integer;const Phase:string);
var Registered:Boolean;ErrorCode:DWORD;
begin
 SetLastError(0);Registered:=Windows.RegisterHotKey(Probe.Handle,ID,Hotkey.Modifiers or HotkeyNoRepeat,Hotkey.Key);ErrorCode:=GetLastError;
 if Registered then Windows.UnregisterHotKey(Probe.Handle,ID);
 Check(not Registered and(ErrorCode=ERROR_HOTKEY_ALREADY_REGISTERED),Phase+' occupies '+Hotkey.Caption);
end;
procedure CheckReleased(const Hotkey:THotkey;ID:Integer;const Phase:string);
var Registered:Boolean;
begin
 Registered:=Windows.RegisterHotKey(Probe.Handle,ID,Hotkey.Modifiers or HotkeyNoRepeat,Hotkey.Key);
 try Check(Registered,Phase+' releases '+Hotkey.Caption);finally if Registered then Windows.UnregisterHotKey(Probe.Handle,ID);end;
end;
procedure WriteKeys(const A,B,C:string);
begin
 Settings:=TJsonSettings.Create('tools');try Settings.WriteString('Screenshot','Hotkey',A);Settings.WriteString('Recording','Hotkey',B);Settings.WriteString('Recording','StopHotkey',B);Settings.WriteString('Recording','PauseHotkey','');Settings.WriteString('Live','Hotkey',C);Settings.WriteString('Live','StopHotkey',C);Settings.UpdateFile;finally FreeAndNil(Settings);end;
end;

begin
 Owner:=nil;Probe:=nil;Tools:=nil;Observer:=nil;Settings:=nil;Checks:=0;
 Application.Initialize;PreviousBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 CreateGUID(G);Base:=ExpandFileName('lib\tests\hotkey-registration-'+GUIDToString(G));
 Windows.SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 try
  InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;
  Check(not IsPortableMode,'test uses an isolated nonportable config');
  Check(ConfigFileName=Base+'\OffWorkCountdown\config.json','hotkeys persist in isolated config.json');
  Owner:=TForm.CreateNew(nil);Owner.Caption:='Hotkey registration owner';Owner.ShowInTaskbar:=stNever;Owner.HandleNeeded;
  Probe:=TForm.CreateNew(nil);Probe.Caption:='Hotkey collision probe';Probe.ShowInTaskbar:=stNever;Probe.HandleNeeded;
  Check(not Owner.Visible and not Probe.Visible,'both registration owners remain hidden');
  // Reserve six currently idle combinations before testing. No key is sent,
  // and neither owner dispatches WM_HOTKEY to the capture/recording actions.
  Found:=0;
  for I:=0 to High(ModifierSets)do begin
   for J:=13 to 24 do begin
    Candidate.Modifiers:=ModifierSets[I];Candidate.Key:=VK_F1+J-1;Candidate.Caption:=CaptionFor(Candidate.Modifiers,Candidate.Key);
    if Windows.RegisterHotKey(Probe.Handle,ProbeFirst+Found,Candidate.Modifiers or HotkeyNoRepeat,Candidate.Key)then begin
     if Found<3 then InitialKeys[Found]:=Candidate else ReplacementKeys[Found-3]:=Candidate;Inc(Found);if Found=6 then Break;
    end;
   end;if Found=6 then Break;
  end;
  Check(Found=6,'six unused custom combinations are reserved without changing other apps');
  for I:=0 to 5 do Windows.UnregisterHotKey(Probe.Handle,ProbeFirst+I);
  // Hold any available unmodified F1/F2/F3. If another app already owns one,
  // leave it alone. Either case prevents an accidental default-key fallback.
  for I:=0 to 2 do Windows.RegisterHotKey(Probe.Handle,ProbeFirst+20+I,HotkeyNoRepeat,VK_F1+I);
  Config:=LoadToolsConfig;Config.ScreenshotKey:=InitialKeys[0].Caption;Config.RecordKey:=InitialKeys[1].Caption;Config.RecordStopKey:=Config.RecordKey;Config.RecordPauseKey:='';Config.LiveKey:=InitialKeys[2].Caption;Config.LiveStopKey:=Config.LiveKey;
  Config.ScreenshotDir:=Base+'\shots';Config.RecordDir:=Base+'\recordings';SaveToolsConfig(Config);
  Check(ValidateToolsConfig(Config,ErrorText),'configured custom combinations pass production validation');
  Observer:=TObserver.Create;Tools:=TDesktopTools.Create(Owner,@Observer.Notice);
  Check(Tools.RegisterKeys='','production RegisterKeys accepts custom keys without F1/F2/F3');
  for I:=0 to 2 do CheckOccupied(InitialKeys[I],ProbeFirst+40+I,'initial config');
  WriteKeys(ReplacementKeys[0].Caption,ReplacementKeys[1].Caption,ReplacementKeys[2].Caption);Tools.Reload;
  Check(Observer.Notices.Count=0,'config.json Reload registers replacement keys without errors');
  for I:=0 to 2 do CheckReleased(InitialKeys[I],ProbeFirst+50+I,'Reload');
  for I:=0 to 2 do CheckOccupied(ReplacementKeys[I],ProbeFirst+60+I,'replacement config');
  WriteKeys('','','');Tools.Reload;Config:=LoadToolsConfig;
  Check((Config.ScreenshotKey='')and(Config.RecordKey='')and(Config.LiveKey=''),'empty shortcut strings remain empty after loading config.json');
  Check((Observer.Notices.Count=0)and(Tools.RegisterKeys=''),'clearing keys does not fall back to F1/F2/F3');
  for I:=0 to 2 do CheckReleased(ReplacementKeys[I],ProbeFirst+70+I,'cleared config');
  Check(not DirectoryExists(Config.ScreenshotDir)and not DirectoryExists(Config.RecordDir),'registration checks do not invoke screenshot or recording actions');
  // Also verify the production destructor releases an actively registered set.
  WriteKeys(ReplacementKeys[0].Caption,ReplacementKeys[1].Caption,ReplacementKeys[2].Caption);Tools.Reload;
  for I:=0 to 2 do CheckOccupied(ReplacementKeys[I],ProbeFirst+80+I,'before destruction');
  FreeAndNil(Tools);
  for I:=0 to 2 do CheckReleased(ReplacementKeys[I],ProbeFirst+90+I,'Tools.Free');
  WriteLn('PASS ',Checks,' real Windows hotkey registration checks');
 finally
  try ClearProbes;FreeAndNil(Tools);
  finally Settings.Free;Observer.Free;Owner.Free;Probe.Free;UninstallWorkspaceWindowIsolation;
   StopTestDesktopServices;if PreviousBase=''then Windows.SetEnvironmentVariableW('LOCALAPPDATA',nil)else Windows.SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(PreviousBase)));
  end;
 end;
end.
