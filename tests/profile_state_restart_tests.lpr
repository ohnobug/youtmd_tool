program ProfileStateRestartTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Process,fpjson,jsonparser,Controls,StdCtrls,
  AppConfig,ToolsConfig,V16Storage,NativeShare,DesktopServices,WidgetModel,
  WidgetManager,ClockLayoutSession,SettingsDialog,V16Pages,TestWindowIsolation;
type TArgs=array[0..1023]of PWideChar;PArgs=^TArgs;
function CommandArgs(Command:PWideChar;out Count:Integer):PArgs;stdcall;external 'shell32.dll' name 'CommandLineToArgvW';
var Checks:Integer;
const LegacyNames:array[0..5]of string=('settings.ini','tools.ini','widgets.json','cursor.json','share.json','media-library.json');
function Arg(Index:Integer):string;
var A:PArgs;N:Integer;
begin
 Result:='';A:=CommandArgs(GetCommandLineW,N);if A=nil then Exit;
 try if(Index>=0)and(Index<N)then Result:=UTF8Encode(UnicodeString(A^[Index]));finally LocalFree(HLOCAL(A));end;
end;
procedure Check(Value:Boolean;const Description:string);
begin Inc(Checks);if not Value then raise Exception.Create(Description);WriteLn('PASS ',Description);Flush(Output);end;
procedure Profile(const Value:string);
begin if not SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Value)))then RaiseLastOSError;end;
function Bytes(const Path:string):RawByteString;
var Stream:TFileStream;
begin
 Stream:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
 try SetLength(Result,Stream.Size);if Length(Result)>0 then Stream.ReadBuffer(Result[1],Length(Result));finally Stream.Free;end;
end;
function ConfigPath(const Root:string):string;
begin Result:=IncludeTrailingPathDelimiter(Root)+'OffWorkCountdown\config.json';end;
function Model(const ID:string):TClockInstance;
var I:Integer;
begin
 Result:=nil;for I:=0 to Services.Clocks.Collection.Count-1 do
  if Services.Clocks.Collection.Item(I).ID=ID then Exit(Services.Clocks.Collection.Item(I));
end;
procedure ClearClocks;
begin while Services.Clocks.Collection.Count>0 do Services.Clocks.Collection.Remove(Services.Clocks.Collection.Item(0));end;
procedure VerifyWindows(Host:HWND);
var I:Integer;C:TClockInstance;Wnd:HWND;R:Windows.TRect;
begin
 Check(TestDesktopWidgetsMatch and(TestDesktopWidgetCount=2),'exactly two enabled instances own distinct windows under the isolated host');
 for I:=0 to Services.Clocks.Collection.Count-1 do begin
  C:=Services.Clocks.Collection.Item(I);Wnd:=Services.Clocks.WindowFor(C);
  if C.Enabled then begin
   Check((Wnd<>0)and(GetParent(Wnd)=Host),'restored enabled clock uses the test host '+C.ID);
   GetWindowRect(Wnd,R);Check((R.Left=C.X)and(R.Top=C.Y),'restored native window has the saved screen coordinates '+C.ID);
  end else Check(Wnd=0,'disabled saved instance creates no desktop window '+C.ID);
 end;
 Check(TestApplicationWindowIsolated,'all service windows and the application proxy remain outside the taskbar');
end;
procedure Worker(const Mode,Root,Outside:string);
var Host:HWND;C,D,Timer,Draft:TClockInstance;Session:TClockLayoutSession;
  Tool:TDesktopToolsConfig;Share:TShareConfig;ExpectedConfig:string;Failed:Boolean;I,X,Y:Integer;O:TJSONObject;
  Settings:TClockSettingsForm;ClockPage:TClockPage;NameField:TEdit;SaveButton:TButton;
begin
 Profile(Root);ForceDirectories(Root);Host:=HWND(InitializeTestDesktopServices);ExpectedConfig:=ConfigFileName;
 Check(Pos(IncludeTrailingPathDelimiter(ExpandFileName(Root)),ExpectedConfig)=1,'child configuration resolves inside its explicit synthetic profile');
 if Mode='--leak' then begin
  ClearClocks;C:=Services.Clocks.Collection.Add(14);C.Name:='prewarm-clock';C.ID:='late-finalization';C.Enabled:=False;
  Profile(Outside); // Deliberately reproduce the formerly unsafe fixture order.
  Check(ConfigFileName<>ExpectedConfig,'late-finalization regression switches to a different synthetic outer profile');
  Exit; // The TestWindowIsolation unit must safely bind cleanup back to Root.
 end;
 if Mode='--guard' then begin
  ClearClocks;C:=Services.Clocks.Collection.Add(33);C.ID:='guard-clock';C.Name:='kept in owner profile';C.Enabled:=False;Services.Clocks.Save;
  Profile(Outside);Failed:=False;try Services.Clocks.Save;except on Exception do Failed:=True;end;
  Check(Failed,'explicit clock save rejects a changed profile rather than writing another user configuration');
  StopServices;Check(True,'manager destruction after a profile switch does not raise or crash');
  Exit;
 end;
 try
  if Mode='--seed' then begin
   ClearClocks;
   C:=Services.Clocks.Collection.Add(33);C.ID:='round';C.Name:='圆盘 中文 😀';C.Enabled:=True;
   C.X:=-1430;C.Y:=211;C.Monitor:=1;C.Scale:=125;C.Opacity:=65;C.Locked:=True;C.ClickThrough:=True;C.Zone:='Tokyo Standard Time';C.Theme:=1;
   D:=Services.Clocks.Collection.Add(8);D.ID:='countdown';D.Name:='倒计时';D.Enabled:=True;D.X:=24000;D.Y:=24100;D.Monitor:=0;D.Scale:=80;
   C:=Services.Clocks.Collection.Add(20);C.ID:='disabled';C.Name:='保留但停用';C.Enabled:=False;C.X:=-1900;C.Y:=400;C.Monitor:=1;
   Timer:=Services.Clocks.Collection.Add(14);Timer.ID:='timer';Timer.Enabled:=False;Timer.AccumulatedMS:=93000;
   Session:=TClockLayoutSession.Create(Services.Clocks.Collection);
   try
    Draft:=Session.Find('round');Draft.X:=-1327;Draft.Y:=233;Draft.Scale:=140;
    Model('countdown').X:=24567;Timer.AccumulatedMS:=171000;Timer.Running:=True;Timer.StartedAt:=GetTickCount64;
    Session.Commit;
    Check((Model('round').X=-1327)and(Model('round').Y=233)and(Model('round').Monitor=1)and(Model('round').Scale=140),'layout commit preserves saved monitor and applies changed coordinates and scale');
    Check((Model('countdown').X=24567)and Timer.Running and(Timer.AccumulatedMS=171000),'staged layout does not overwrite untouched live position or timer runtime');
   finally Session.Free;end;
   Timer.Running:=False;Services.Clocks.Save;
   Settings:=TClockSettingsForm.CreateSettings(nil,LoadConfig);
   try
    Settings.ShowInTaskbar:=stNever;Settings.Position:=poDesigned;Settings.SetBounds(20000,20000,Settings.Width,Settings.Height);
    Settings.SelectClock(Model('round'));ClockPage:=nil;NameField:=nil;SaveButton:=TButton(Settings.FindComponent('SettingsSave'));
    for I:=0 to Settings.ComponentCount-1 do if Settings.Components[I]is TClockPage then ClockPage:=TClockPage(Settings.Components[I]);
    if ClockPage<>nil then for I:=0 to ClockPage.ComponentCount-1 do
      if(ClockPage.Components[I]is TEdit)and(TEdit(ClockPage.Components[I]).Text=Model('round').Name)then NameField:=TEdit(ClockPage.Components[I]);
    Check((NameField<>nil)and(SaveButton<>nil),'restart fixture uses the real settings clock-name field and Save command');
    NameField.Text:='重启保留 中文 😀';
    // Independent live changes made after the editor opened must survive its
    // stale working copy, even while another appearance field is committed.
    Model('round').X:=-1291;Model('round').Y:=249;Model('countdown').Monitor:=1;
    Timer.AccumulatedMS:=172000;Timer.Running:=True;Timer.StartedAt:=GetTickCount64;
    SaveButton.Click;
    Check((Model('round').Name='重启保留 中文 😀')and(Model('round').X=-1291)and(Model('round').Y=249),
      'actual settings Save commits the edited field without overwriting a newer live position');
    Check((Model('countdown').Monitor=1)and Timer.Running and(Timer.AccumulatedMS=172000),
      'actual settings Save preserves a newer screen choice and timer runtime outside its draft');
    Check(not Settings.Visible,'settings persistence verification never displays a user-facing workspace');
   finally Settings.Free;end;
   Timer.Running:=False;Services.Clocks.Save;Services.Clocks.Refresh;VerifyWindows(Host);
   Tool:=LoadToolsConfig;Tool.ScreenshotKey:='Ctrl+Alt+F4';Tool.RecordKey:='Ctrl+Alt+F5';Tool.RecordStopKey:='Ctrl+Alt+F6';
   Tool.RecordPauseKey:='Ctrl+Alt+F7';Tool.LiveKey:='Ctrl+Alt+F8';Tool.LiveStopKey:='Ctrl+Alt+F9';
   Tool.ScreenshotDir:=Root+'\保存截图 中文';Tool.RecordDir:=Root+'\保存录像 中文';Tool.SaveScreenshotHistory:=False;SaveToolsConfig(Tool);
   Services.Cursors.SelectTheme(3);Services.Cursors.Scale:=125;Services.Cursors.Animated:=False;
   for I:=0 to 16 do Services.Cursors.SetHotspot(I,(I+3)mod 40,(I+7)mod 40);
   Services.Cursors.Apply; // Explicit test guard persists enabled without changing system cursors.
   Check(not Services.Cursors.SystemCursorChangesAllowed and Services.Cursors.Enabled,'cursor enabled preference is saved with system replacement prohibited');
   ForceDirectories(Root+'\共享');Share:=Services.Share.Config;Share.Root:=Root+'\共享';Share.Address:='127.0.0.1';Share.Port:=18300+(GetCurrentProcessID mod 15000);
   Share.Upload:=True;Share.Enabled:=True;Services.Share.SetChatEnabled(False);Services.Share.Start(Share);
   Check(Services.Share.Running and(Services.Share.Config.Address='127.0.0.1'),'seed starts sharing only on its synthetic loopback endpoint');
  end else if Mode='--verify' then begin
   Check(Services.Clocks.Collection.Count=4,'a fresh process restores all four saved instances');
   C:=Model('round');D:=Model('countdown');Timer:=Model('timer');
   Check((C<>nil)and(C.Name='重启保留 中文 😀')and(C.TemplateIndex=33)and C.Enabled and(C.Monitor=1)and
     (C.X=-1291)and(C.Y=249)and(C.Scale=140)and(C.Opacity=65)and C.Locked and C.ClickThrough and(C.Zone='Tokyo Standard Time')and(C.Theme=1),
     'fresh process restores exact style, enabled flag, monitor, negative coordinates and independent appearance');
   Check((D<>nil)and D.Enabled and(D.TemplateIndex=8)and(D.Monitor=1)and(D.X=24567)and(D.Y=24100)and(D.Scale=80),'second enabled clock retains its independently changed screen and position');
   Check(not Model('disabled').Enabled and(Model('disabled').Monitor=1)and(Model('disabled').X=-1900),'disabled instance remains saved without being enabled');
   Check((Timer<>nil)and not Timer.Running and(Timer.AccumulatedMS=172000),'saved timer elapsed time survives restart in a paused state');
   VerifyWindows(Host);Tool:=LoadToolsConfig;
   Check((Tool.ScreenshotKey='Ctrl+Alt+F4')and(Tool.RecordKey='Ctrl+Alt+F5')and(Tool.RecordStopKey='Ctrl+Alt+F6')and
     (Tool.RecordPauseKey='Ctrl+Alt+F7')and(Tool.LiveKey='Ctrl+Alt+F8')and(Tool.LiveStopKey='Ctrl+Alt+F9'),'all six global shortcuts restore from the same JSON');
   Check((Tool.ScreenshotDir=Root+'\保存截图 中文')and(Tool.RecordDir=Root+'\保存录像 中文')and not Tool.SaveScreenshotHistory,'media directories and screenshot history preference survive a new process');
   Check((Services.Cursors.Selected=3)and(Services.Cursors.Scale=125)and not Services.Cursors.Animated and Services.Cursors.Enabled and
     not Services.Cursors.SystemCursorChangesAllowed,'cursor theme, scale, animation and enabled state restore without replacing system cursors');
   for I:=0 to 16 do begin Services.Cursors.GetHotspot(I,X,Y);Check((X=(I+3)mod 40)and(Y=(I+7)mod 40),'fresh process restores cursor hotspot '+IntToStr(I));end;
   Check(Services.Share.Running and Services.Share.Config.Enabled and Services.Share.UploadAllowed and not Services.Share.ChatEnabled and
     (Services.Share.Config.Address='127.0.0.1')and(Services.Share.Config.Root=Root+'\共享'),'fresh service construction starts the saved loopback listener and restores directory and independent permissions');
   Check(Services.Share.URL=ShareAccessURL('127.0.0.1',Services.Share.Config.Port),'restored service advertises the saved direct root endpoint');
   O:=LoadState('share');try Check(O.Get('enabled',False)and O.Get('upload',False)and not O.Get('chatEnabled',True),'sharing runtime agrees with the persisted enabled, upload and chat values');finally O.Free;end;
  end else raise Exception.Create('Unknown child mode');
 finally StopTestDesktopServices;end;
 Check(ConfigFileName=ExpectedConfig,'normal child cleanup keeps its profile binding intact');
end;
procedure Parent;
var Root,Outside,LeakRoot,GuardRoot,RestartRoot,Previous:string;Expected,Backup:RawByteString;P:TProcess;Output:TStringStream;O:TJSONObject;I:Integer;
 procedure Run(const Mode,ProfileRoot:string);
 var Buffer:array[0..4095]of Byte;N:Integer;
 begin
  P:=TProcess.Create(nil);Output:=TStringStream.Create('');
  try
   P.Executable:=ExpandFileName(ParamStr(0));P.Parameters.Add(Mode);P.Parameters.Add(ProfileRoot);P.Parameters.Add(Outside);
   P.Options:=[poUsePipes,poNoConsole];P.ShowWindow:=swoHide;P.Execute;
   repeat
    N:=P.Output.NumBytesAvailable;
    if N>SizeOf(Buffer)then N:=SizeOf(Buffer);
    if N>0 then begin N:=P.Output.Read(Buffer[0],N);if N>0 then Output.WriteBuffer(Buffer[0],N);end
    else if P.Running then Sleep(10);
   until not P.Running and(P.Output.NumBytesAvailable=0);
   Write(Output.DataString);
   Check(P.ExitStatus=0,'isolated child exits normally '+Mode);
  finally Output.Free;P.Free;end;
  Check((Bytes(ConfigPath(Outside))=Expected)and(Bytes(ConfigPath(Outside)+'.bak')=Backup),'child and unit finalization preserve the outer synthetic configuration and backup byte-for-byte '+Mode);
 end;
begin
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Root:=ExpandFileName('lib\profile-state-restart\case-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));
 Outside:=Root+'\outer';LeakRoot:=Root+'\leak';GuardRoot:=Root+'\guard';RestartRoot:=Root+'\restart';ForceDirectories(Outside);Profile(Outside);
 try
  O:=TJSONObject.Create(['sentinel','DO NOT REPLACE','instances',TJSONArray.Create]);try SaveState('widgets',O);finally O.Free;end;
  O:=TJSONObject.Create(['selected',2,'enabled',False,'scale',150]);try SaveState('cursor',O);finally O.Free;end;
  Expected:=Bytes(ConfigPath(Outside));Backup:=Bytes(ConfigPath(Outside)+'.bak');
  Run('--leak',LeakRoot);Profile(LeakRoot);O:=LoadState('widgets');
  try Check((O.Arrays['instances'].Count=1)and(O.Arrays['instances'].Objects[0].Get('id','')='late-finalization'),'late finalization writes prewarm-like data only into its captured test profile');finally O.Free;end;
  Profile(Outside);Run('--guard',GuardRoot);Profile(GuardRoot);O:=LoadState('widgets');
  try Check((O.Arrays['instances'].Count=1)and(O.Arrays['instances'].Objects[0].Get('id','')='guard-clock'),'refused foreign save retains the previously committed owner data');finally O.Free;end;
  Profile(Outside);Run('--seed',RestartRoot);Run('--verify',RestartRoot);
  for I:=0 to 5 do Check(not FileExists(IncludeTrailingPathDelimiter(RestartRoot)+'OffWorkCountdown\'+
    LegacyNames[I]),'state restart creates no legacy side configuration '+IntToStr(I));
  WriteLn('PASS ',Checks,' parent cross-profile and fresh-process persistence checks');
 finally Profile(Previous);end;
end;
begin
 SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);DefaultSystemCodePage:=CP_UTF8;
 Application.Initialize;HideTestApplicationWindow;
 try
  if Copy(Arg(1),1,2)='--'then Worker(Arg(1),Arg(2),Arg(3))else Parent;
  if Copy(Arg(1),1,2)='--'then WriteLn('PASS ',Checks,' child checks ',Arg(1));
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
end.
