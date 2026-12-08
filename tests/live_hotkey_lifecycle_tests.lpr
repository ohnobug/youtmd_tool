program LiveHotkeyLifecycleTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Controls,LMessages,AppLanguage,
 AppConfig,ToolsConfig,DesktopTools,TestWindowIsolation;
type TTools=class(TDesktopTools)
 public Hits:array[TGlobalAction]of Integer;
 protected procedure ExecuteGlobalAction(Action:TGlobalAction);override;
 end;
var Owner,Probe:TForm;Tools:TTools;C:TDesktopToolsConfig;Base,Previous,Chord,Error:string;
 Checks,I:Integer;Key:UINT;OldOwner,Target:HWND;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);end;
procedure TTools.ExecuteGlobalAction(Action:TGlobalAction);begin Inc(Hits[Action]);end;
function Available(K:UINT):Boolean;
begin Result:=RegisterHotKey(Probe.Handle,24001,MOD_CONTROL or MOD_ALT or MOD_SHIFT or $4000,K);if Result then UnregisterHotKey(Probe.Handle,24001);end;
procedure Occupied(const Phase:string);
var Registered:Boolean;
begin Registered:=RegisterHotKey(Probe.Handle,24001,MOD_CONTROL or MOD_ALT or MOD_SHIFT or $4000,Key);if Registered then UnregisterHotKey(Probe.Handle,24001);Check(not Registered,Phase);end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\live-hotfix\hotkeys-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Owner:=nil;Probe:=nil;Tools:=nil;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;SelectApplicationLanguage('zh-TW');
   Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.Position:=poDesigned;Owner.SetBounds(20000,20000,100,100);Owner.HandleNeeded;
   Probe:=TForm.CreateNew(nil);Probe.ShowInTaskbar:=stNever;Probe.HandleNeeded;Key:=0;
   for I:=VK_F13 to VK_F24 do if Available(I)then begin Key:=I;Break;end;Check(Key<>0,'isolated modified high-F key is available without touching user F1/F2/F3');
   Chord:='Ctrl+Alt+Shift+F'+IntToStr(Key-VK_F1+1);C:=LoadToolsConfig;
   C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:=Chord;C.LiveStopKey:=Chord;C.LiveAccessKey:='';C.ScreenshotDir:=Base+'\shots';C.RecordDir:=Base+'\records';SaveToolsConfig(C);
   Tools:=TTools.Create(Owner,nil);Error:=Tools.RegisterKeys;Check(Error='','the production router registers a shared live start/stop shortcut in traditional Chinese');Occupied('a second owner cannot register the active live chord');
   OldOwner:=Owner.Handle;RecreateWnd(Owner);Owner.HandleNeeded;Check(not IsWindow(OldOwner)and(Owner.Handle<>0),'the fixture recreates its own native owner HWND');
   Tools.Poll;
   Occupied('owner recreation does not release the registered live shortcut');
   Tools.HandleHotkey(HK_LIVE);Check(Tools.Hits[gaLiveStart]=1,'the shared live chord still routes to start after owner recreation');
   Tools.SetHotkeyInputActive(True);Check(Available(Key),'editing a hotkey deliberately releases the shortcut');
   Tools.SetHotkeyInputActive(False);Occupied('ending hotkey editing restores the registration');
   Tools.Free;Tools:=nil;Check(Available(Key),'destruction releases the real native hotkey');
   Check(TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'all fixture windows and desktop services remain isolated');
   WriteLn('PASS ',Checks,' live hotkey HWND lifecycle checks');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally Tools.Free;Owner.Free;Probe.Free;StopTestDesktopServices;SelectApplicationLanguage('zh-CN');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
