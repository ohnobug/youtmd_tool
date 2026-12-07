program WorkspaceRefreshTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Types,Controls,StdCtrls,ComCtrls,AppConfig,ToolsConfig,
 DesktopTools,DesktopServices,SettingsDialog,RecordingListForm,RecordingLibrary,TestWindowIsolation,WorkspaceWindowIsolation,ConfigStore,fpjson;
type
 TSettingsAccess=class(TClockSettingsForm)
  procedure BeginBatch;procedure EndBatch;
 end;
 TFactoryTools=class(TDesktopTools)
 public Created,Reentries:Integer;
 protected function CreateWorkspace:TClockSettingsForm;override;
 end;
 TFirstLibraryTools=class(TDesktopTools)
 public TargetPPI:Integer;
 protected function CreateWorkspace:TClockSettingsForm;override;
 end;
 TDriver=class
  procedure FailPage(Sender:TObject);
 end;
var Tools:TFactoryTools;Owner:TForm;F,Old:TClockSettingsForm;Driver:TDriver;Config:TDesktopToolsConfig;
 Base,Previous,Shot,Movie,ActiveMovie:string;I,J,PPI,Checks,Before,Scans:Integer;List:TListView;Pages:TPageControl;Saved:TNotifyEvent;
 Hook:HHOOK;RedrawOff,RedrawOn,HiddenEnable,ClearWithoutLock,TopLevelRedraw:Integer;ListLocked:Boolean;R:TRect;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
procedure TSettingsAccess.BeginBatch;begin BeginPageUpdate;end;
procedure TSettingsAccess.EndBatch;begin EndPageUpdate;end;
function TFactoryTools.CreateWorkspace:TClockSettingsForm;
begin
 Inc(Created);if SettingsWorkspace=nil then Inc(Reentries);ShowSettings(nil);ShowLibrary(nil);ShowClocks(nil);
 Result:=inherited CreateWorkspace;
end;
function TFirstLibraryTools.CreateWorkspace:TClockSettingsForm;
begin
 Result:=inherited CreateWorkspace;Result.Scaled:=False;Result.ShowInTaskbar:=stNever;
 // Model the monitor's initial DPI before the first real opening action.
 // No page is selected, loaded, shown or laid out by this fixture factory.
 Result.AutoAdjustLayout(lapAutoAdjustForDPI,Result.PixelsPerInch,TargetPPI,1,1);
end;
procedure TDriver.FailPage(Sender:TObject);begin raise Exception.Create('expected page failure');end;
function MediaForms(Form:TClockSettingsForm):Integer;
var K:Integer;
begin Result:=0;for K:=0 to Form.ComponentCount-1 do if Form.Components[K]is TRecordingListForm then Inc(Result);end;
function WorkspaceCount(VisibleOnly:Boolean):Integer;
var K:Integer;
begin Result:=0;for K:=0 to Screen.FormCount-1 do if(Screen.Forms[K]is TClockSettingsForm)and(not VisibleOnly or IsWindowVisible(Screen.Forms[K].Handle))then Inc(Result);end;
function Watch(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;C:TWinControl;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);C:=FindControl(M^.hwnd);
  if(C is TClockSettingsForm)and(M^.message=WM_SETREDRAW)then begin Inc(TopLevelRedraw);if(M^.wParam<>0)and not TClockSettingsForm(C).Visible then Inc(HiddenEnable);end;
  if(C is TPageControl)and(GetParentForm(C)is TClockSettingsForm)and(M^.message=WM_SETREDRAW)then begin if M^.wParam=0 then Inc(RedrawOff)else Inc(RedrawOn);end;
  if(C is TListView)and not(csDestroying in C.ComponentState)then begin
   if M^.message=WM_SETREDRAW then ListLocked:=M^.wParam=0;
   if(M^.message=LVM_DELETEALLITEMS)and not ListLocked then Inc(ClearWithoutLock);
  end;
 end;Result:=CallNextHookEx(Hook,Code,WP,LP);
end;
procedure Pump;begin Application.ProcessMessages;HideTestApplicationWindow;end;
procedure GetList;
var K:Integer;
begin List:=nil;for K:=0 to F.MediaList.ComponentCount-1 do if F.MediaList.Components[K]is TListView then List:=TListView(F.MediaList.Components[K]);Check(List<>nil,'real native media list exists');end;
procedure TinyFile(const Path:string);
var S:TFileStream;B:Byte;
begin S:=TFileStream.Create(Path,fmCreate);try B:=1;S.WriteBuffer(B,1);finally S.Free;end;end;
procedure CheckColumns(Recording:Boolean);
var N,K,Total:Integer;Info:TScrollInfo;Row:TRect;
begin
 Pump;if List.Items.Count>0 then begin Row:=List.Items[0].DisplayRect(drBounds);Check((Row.Bottom-Row.Top>=MulDiv(34,PPI,96))and(Row.Bottom-Row.Top<=MulDiv(38,PPI,96)),'native media row scales without clipping its icon at '+IntToStr(PPI));end;N:=5+Ord(Recording);Check(List.Columns.Count=N,'real list has '+IntToStr(N)+' columns at '+IntToStr(PPI));
 for K:=0 to List.Columns.Count-1 do if not Recording then Check(List.Columns[K].Caption<>'时长','screenshots do not expose a duration column');
 Total:=0;for K:=0 to List.Columns.Count-1 do Inc(Total,SendMessageW(List.Handle,LVM_GETCOLUMNWIDTH,K,0));Windows.GetClientRect(List.Handle,R);
 Check(Abs(Total-(R.Right-R.Left-1))<=1,Format('columns fill actual native client at %d (sum=%d, client=%d)',[PPI,Total,R.Right-R.Left]));
 Check((GetWindowLongPtrW(List.Handle,GWL_STYLE)and WS_HSCROLL)=0,'actual media list has no horizontal scroll bar at '+IntToStr(PPI));
 FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);Info.fMask:=SIF_RANGE or SIF_PAGE;
 if GetScrollInfo(List.Handle,SB_HORZ,Info)then Check(Info.nMax<=Integer(Info.nPage),'native horizontal scroll range cannot overflow');
end;
procedure FirstLibraryRegression;
var TestTools:TFirstLibraryTools;Workspace:TClockSettingsForm;Media:TListView;CaseConfig:TDesktopToolsConfig;
 D,K,Q,Failures:Integer;Bounds:TRect;
 procedure ClearOwnMediaIndex;
 var Empty:TJSONArray;
 begin Empty:=TJSONArray.Create;try SaveConfigValue('mediaLibrary',Empty);finally Empty.Free;end;end;
 procedure Inspect(const Phase:string;Recording:Boolean;ExpectedItems:Integer);
 var C,Total,Logical,Count,Width:Integer;Widths:string;HasVertical,Pass:Boolean;
 begin
  Windows.GetClientRect(Media.Handle,Bounds);Width:=Bounds.Right-Bounds.Left;Total:=0;Logical:=0;Widths:='';
  for C:=0 to Media.Columns.Count-1 do begin
   Count:=SendMessageW(Media.Handle,LVM_GETCOLUMNWIDTH,C,0);Inc(Total,Count);Inc(Logical,Media.Columns[C].Width);if C>0 then Widths:=Widths+',';Widths:=Widths+IntToStr(Count);
  end;
  HasVertical:=(GetWindowLongPtrW(Media.Handle,GWL_STYLE)and WS_VSCROLL)<>0;
  Pass:=(Media.Columns.Count=5+Ord(Recording))and(Media.Items.Count=ExpectedItems)and(Abs(Total-(Width-1))<=1)and(Abs(Logical-Total)<=1)
    and((GetWindowLongPtrW(Media.Handle,GWL_STYLE)and WS_HSCROLL)=0)and(Recording or HasVertical);
  WriteLn(Format('FIRST-LIBRARY dpi=%d phase=%s kind=%s items=%d nativeClient=%d sum=%d logicalSum=%d widths=[%s] vscroll=%s pass=%s',
   [D,Phase,BoolToStr(Recording,True),Media.Items.Count,Width,Total,Logical,Widths,BoolToStr(HasVertical,True),BoolToStr(Pass,True)]));Flush(Output);
  if not Pass then Inc(Failures);
 end;
begin
 Failures:=0;
 for Q:=0 to 2 do begin
  D:=96+Q*48;CaseConfig:=Config;CaseConfig.RecordDir:=Base+'\first-library-'+IntToStr(D)+'\movies';CaseConfig.ScreenshotDir:=Base+'\first-library-'+IntToStr(D)+'\shots';
  ForceDirectories(CaseConfig.RecordDir);ForceDirectories(CaseConfig.ScreenshotDir);
  for K:=1 to 5 do TinyFile(CaseConfig.RecordDir+'\video'+IntToStr(K)+'.mp4');for K:=1 to 29 do TinyFile(CaseConfig.ScreenshotDir+'\image'+IntToStr(K)+'.png');
  SaveToolsConfig(CaseConfig);ClearOwnMediaIndex;TestTools:=TFirstLibraryTools.Create(Owner,nil);TestTools.TargetPPI:=D;
  try
   // This must be the first workspace operation, exactly like a tray double
   // click after launch. Do not prime via SettingsWorkspace or ShowSettings.
   TestTools.ShowLibrary(nil);Workspace:=nil;
   for K:=0 to Screen.FormCount-1 do if Screen.Forms[K]is TClockSettingsForm then Workspace:=TClockSettingsForm(Screen.Forms[K]);
   Check((Workspace<>nil)and Workspace.IsFileView,'first user action directly opens the recording library at '+IntToStr(D));
   Media:=nil;for K:=0 to Workspace.MediaList.ComponentCount-1 do if Workspace.MediaList.Components[K]is TListView then Media:=TListView(Workspace.MediaList.Components[K]);
   Check(Media<>nil,'first recording view owns a real native list');Inspect('first-return',True,5);Pump;Inspect('queued-settled',True,5);
   Workspace.SelectToolPage(1);Inspect('screenshot-return',False,29);Pump;Inspect('screenshot-settled',False,29);
   Windows.GetWindowRect(Workspace.Handle,Bounds);Check((Bounds.Left>=20000)and(Bounds.Top>=20000)and TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'first-library fixture stays offscreen with isolated proxy and services');
  finally TestTools.Free;Pump;end;
 end;
 SaveToolsConfig(Config);ClearOwnMediaIndex;RedrawOff:=0;RedrawOn:=0;HiddenEnable:=0;ClearWithoutLock:=0;ListLocked:=False;
 Check(Failures=0,'first direct library and screenshot columns fill native width before and after queued work at all three DPIs');
end;
begin
 Application.Initialize;HideTestApplicationWindow;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\workspace-refresh-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Tools:=nil;Driver:=TDriver.Create;Hook:=SetWindowsHookExW(WH_CALLWNDPROC,@Watch,0,GetCurrentThreadID);
 try
  try
   Config:=LoadToolsConfig;Config.ScreenshotKey:='';Config.RecordKey:='';Config.RecordStopKey:='';Config.RecordPauseKey:='';Config.LiveKey:='';Config.LiveStopKey:='';Config.RecordDir:=Base+'\movies';Config.ScreenshotDir:=Base+'\shots';ForceDirectories(Config.RecordDir);ForceDirectories(Config.ScreenshotDir);SaveToolsConfig(Config);
   for I:=1 to 29 do TinyFile(Config.ScreenshotDir+'\shot'+IntToStr(I)+'.png');Shot:=Config.ScreenshotDir+'\shot7.png';Movie:=Config.RecordDir+'\movie.mp4';ActiveMovie:=Config.RecordDir+'\active.mp4';TinyFile(Movie);TinyFile(ActiveMovie);
   FirstLibraryRegression;
   Tools:=TFactoryTools.Create(Owner,nil);F:=Tools.SettingsWorkspace;Check((F<>nil)and(Tools.Created=1)and(Tools.Reentries=1),'factory reentry returns safely without constructing another workspace');
   Check((WorkspaceCount(False)=1)and(MediaForms(F)=0),'hidden default constructor creates one workspace and does not scan or create media');
   Check(not IsWindowVisible(F.Handle),'constructing a default file-page window never shows its native HWND');F.Scaled:=False;F.ShowInTaskbar:=stNever;
   Tools.ShowSettings(nil);Pump;Check((MediaForms(F)<=1)and not F.IsFileView,'opening screenshot settings retains at most one lazy media shell');if MediaForms(F)>0 then Check((F.MediaList.ReloadCount=0)and(F.MediaList.ScanCount=0),'idle media preparation never scans files');
   Check(WorkspaceCount(True)=1,'one actual workspace is visible after settings open');Check(TestApplicationWindowIsolated,'application proxy cannot create a taskbar thumbnail');
   Windows.GetWindowRect(F.Handle,R);Check((R.Left>=20000)and(R.Top>=20000),'visible native workspace remains entirely offscreen');
   Tools.ShowLibrary(nil);GetList;Check(F.MediaList.ReloadCount=1,'ShowLibrary performs exactly one reload across navigation, host callback and Show');
   Before:=F.MediaList.ReloadCount;Tools.ShowLibrary(nil);Check(F.MediaList.ReloadCount=Before+1,'repeated tray action refreshes once and reuses the existing window');Check(Tools.Created=1,'repeated settings/library actions never create extra workspaces');
   Before:=F.MediaList.ReloadCount;Tools.ShowSettings(nil);Check(F.MediaList.ReloadCount=Before,'switching to configuration does not rescan media');
   Saved:=F.OnPageChanged;F.OnPageChanged:=nil;
   try F.ShowFiles(mkRecording,Config.RecordDir,ActiveMovie,Movie);GetList;Check((List.Items.Count=1)and SameText(F.MediaList.CurrentFile,Movie),'running recording is excluded and explicit selection is retained');finally F.OnPageChanged:=Saved;end;
   F.MediaList.AddCompleted(Movie,125000,640,480);F.MediaList.AddCompleted(Shot,61000,800,600);
   for J:=0 to 2 do begin
    PPI:=96+J*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);F.ShowFiles(mkScreenshot,Config.RecordDir,'',Shot);GetList;
    Check(List.Items.Count=29,'all 29 temporary screenshots remain present');CheckColumns(False);Check(SameText(F.MediaList.CurrentFile,Shot),'screenshot selection survives navigation and DPI');
    Check((List.Selected.SubItems.Count=4)and(List.Selected.SubItems[2]='800 × 600')and(List.Columns[4].Caption='操作'),'screenshot metadata maps to five-column geometry with a separate action column');
    F.ShowFiles(mkRecording,Config.RecordDir,'',Movie);CheckColumns(True);Check((List.Selected.SubItems.Count=5)and(List.Selected.SubItems[1]='02:05')and(List.Selected.SubItems[3]='640 × 480')and(List.Columns[5].Caption='操作'),'recording metadata retains duration, size, dimensions and separate actions in six columns');
    Pages:=nil;for I:=0 to F.ComponentCount-1 do if F.Components[I]is TPageControl then Pages:=TPageControl(F.Components[I]);Check((Pages<>nil)and(Abs(Pages.Width-MulDiv(580,PPI,96))<=1),'final page geometry keeps the reference width at '+IntToStr(PPI));
   end;
   Scans:=F.MediaList.ScanCount;Config.ScreenshotDir:=Config.RecordDir;SaveToolsConfig(Config);F.MediaList.Reload(Config.RecordDir,'',Movie);Check(F.MediaList.ScanCount=Scans+1,'identical media directories are scanned only once');
   Before:=RedrawOff;TopLevelRedraw:=0;TSettingsAccess(F).BeginBatch;try F.SelectToolPage(2);F.SelectToolPage(3);finally TSettingsAccess(F).EndBatch;end;
   Check((RedrawOff=Before+1)and(RedrawOn=RedrawOff),'nested navigation freezes the content once with balanced restore');
   Check(TopLevelRedraw=0,'navigation never suspends top-level visibility or its taskbar button');
   Saved:=F.OnPageChanged;F.OnPageChanged:=@Driver.FailPage;Before:=RedrawOn;
   try try F.SelectToolPage(2);except on E:Exception do Check(E.Message='expected page failure','fixture receives the real navigation exception');end;finally F.OnPageChanged:=Saved;end;
   Check((RedrawOn=Before+1)and IsWindowVisible(F.Handle),'navigation failure restores native redraw in finally');
   TSettingsAccess(F).BeginBatch;F.Hide;Before:=RedrawOn;TSettingsAccess(F).EndBatch;Check((RedrawOn=Before+1)and not IsWindowVisible(F.Handle),'a hidden batch resumes its child without revealing the workspace');
   F.Visible:=True;Pump;Check((RedrawOn=Before+1)and IsWindowVisible(F.Handle),'explicit Show reuses the already restored child surface');Check(HiddenEnable=0,'no native redraw-enable message is sent to a logically hidden workspace');Check(ClearWithoutLock=0,'native list clearing always happens inside BeginUpdate redraw protection');
   Old:=F;F.Close;Tools.ShowSettings(nil);F:=Tools.SettingsWorkspace;Check((F<>Old)and(Tools.Created=2)and(WorkspaceCount(True)=1),'close then immediate reopen hides the pending-release window and creates exactly one replacement');Pump;Check(WorkspaceCount(False)=1,'processing asynchronous release leaves only the replacement workspace');
   Check(TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'application proxy and all native clock children remain isolated');
   WriteLn('PASS ',Checks,' workspace factory, redraw and real five/six-column checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Tools.Free;Owner.Free;Driver.Free;if Hook<>0 then UnhookWindowsHookEx(Hook);UninstallWorkspaceWindowIsolation;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
