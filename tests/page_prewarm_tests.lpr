program PagePrewarmTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Types,Controls,Graphics,StdCtrls,ExtCtrls,ComCtrls,
 SettingsDialog,V16Pages,V16Style,DesktopServices,WidgetModel,AppConfig,ToolsConfig,TestWindowIsolation,WorkspaceWindowIsolation;
type
 TSettingsAccess=class(TClockSettingsForm)
  protected function CanPrewarmIdlePages:Boolean;override;
  public IdleAllowed:Boolean;procedure Prime;
 end;
 TGraphicAccess=class(TGraphicControl)public procedure Render(DC:HDC);end;
 TDriver=class
  Pages,Editing,Queued:Integer;
  TilePaints:Integer;OriginalTilePaint:TNotifyEvent;
  procedure Page(Sender:TObject);procedure Edit(Sender:TObject);procedure Wake(Data:PtrInt);
  procedure FailPaint(Sender:TObject);
  procedure TilePaint(Sender:TObject);
 end;
var F:TSettingsAccess;Driver:TDriver;Config:TDesktopToolsConfig;C:TClockInstance;Clock:TClockPage;Cursor:TCursorPage;
 Nav:TListBox;NameEdit:TEdit;KeyEdit:TComboBox;ClockPreview,CursorPreview:TPaintBox;Timer:TTimer;
 Base,Previous,BeforeHandles,DiskBefore:string;I,J,PPI,Checks,BeforePages,BeforeEdit,BeforeWarm,BeforeImages:Integer;
 BeforeCursor,HotX,HotY,AfterX,AfterY,BeforeEnabled:Integer;ModelJSON:string;H1,H2:QWord;NativeCreations:Integer;CBTHook:HHOOK;
 Role:TComboBox;RoleImage:TImage;LiveURL:TEdit;SavedPaint:TNotifyEvent;Failed:Boolean;
procedure Check(OK:Boolean;const Msg:string);
begin Inc(Checks);if not OK then raise Exception.Create(Msg);WriteLn('PASS ',Msg);Flush(Output);end;
procedure TSettingsAccess.Prime;begin PreparePages;end;
function TSettingsAccess.CanPrewarmIdlePages:Boolean;begin Result:=IdleAllowed;end;
procedure TGraphicAccess.Render(DC:HDC);begin Canvas.Handle:=DC;try Canvas.Font.Assign(Font);Paint;finally Canvas.Handle:=0;end;end;
procedure TDriver.Page(Sender:TObject);begin Inc(Pages);end;
procedure TDriver.Edit(Sender:TObject);begin Inc(Editing);end;
procedure TDriver.Wake(Data:PtrInt);begin Inc(Queued);end;
procedure TDriver.FailPaint(Sender:TObject);begin raise Exception.Create('expected warm paint failure');end;
procedure TDriver.TilePaint(Sender:TObject);begin Inc(TilePaints);if Assigned(OriginalTilePaint)then OriginalTilePaint(Sender);end;
function NativeCreate(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if Code=HCBT_CREATEWND then Inc(NativeCreations);Result:=CallNextHookEx(CBTHook,Code,WP,LP);end;
function Handles:TStringList;
var S:TStringList;
 procedure Walk(P:TWinControl);
 var K:Integer;
 begin Check(P.HandleAllocated,'prewarmed native control retains its HWND '+P.ClassName);S.Add(IntToHex(P.Handle,16));for K:=0 to P.ControlCount-1 do if P.Controls[K]is TWinControl then Walk(TWinControl(P.Controls[K]));end;
begin S:=TStringList.Create;Walk(F);S.Sort;Result:=S;end;
function HandleText:string;
var S:TStringList;
begin S:=Handles;try Result:=S.Text;finally S.Free;end;end;
function ConfigText:string;
var S:TStringList;
begin S:=TStringList.Create;try S.LoadFromFile(ConfigFileName);Result:=S.Text;finally S.Free;end;end;
function ImageHash(P:TPaintBox):QWord;
var B:Graphics.TBitmap;X,Y:Integer;
begin
 B:=Graphics.TBitmap.Create;try B.SetSize(P.Width,P.Height);B.Canvas.Brush.Color:=clWhite;B.Canvas.FillRect(0,0,B.Width,B.Height);TGraphicAccess(P).Render(B.Canvas.Handle);
 Result:=0;for Y:=0 to B.Height-1 do for X:=0 to B.Width-1 do Result:=Result*QWord(1099511628211)xor QWord(ColorToRGB(B.Canvas.Pixels[X,Y]));
 finally B.Free;end;
end;
function EnabledClocks:Integer;
var K:Integer;
begin Result:=0;for K:=0 to Services.Clocks.Collection.Count-1 do if Services.Clocks.Collection.Item(K).Enabled then Inc(Result);end;
procedure IncrementalRegression;
var Lazy:TSettingsAccess;Idle:TTimer;N,K,BeforeReady,Visits,BeforeEvents,BeforeQueued:Integer;
    PageClock:TClockPage;Sections:TV16Segments;P:TPaintBox;Field:TEdit;Started:QWord;Tabs:TPageControl;BeforeNative:Integer;
begin
  Lazy:=TSettingsAccess.CreateSettings(nil,LoadConfig);
  try
    Lazy.Scaled:=False;Lazy.ShowInTaskbar:=stNever;Lazy.SetBounds(12000,12000,Lazy.Width,Lazy.Height);Lazy.OnPageChanged:=@Driver.Page;
    Lazy.SelectClock(C);PageClock:=nil;Field:=nil;Sections:=nil;
    for K:=0 to Lazy.ComponentCount-1 do if Lazy.Components[K]is TClockPage then PageClock:=TClockPage(Lazy.Components[K]);
    for K:=0 to PageClock.ComponentCount-1 do begin
      if(PageClock.Components[K]is TV16Segments)and(TV16Segments(PageClock.Components[K]).Items.Count=7)then Sections:=TV16Segments(PageClock.Components[K]);
      if(PageClock.Components[K]is TEdit)and(TEdit(PageClock.Components[K]).Text=C.Name)then Field:=TEdit(PageClock.Components[K]);
    end;
    Check((Sections<>nil)and(Field<>nil),'incremental fixture uses the actual clock draft and all-style filter');Field.Text:='async unsaved name';Sections.ItemIndex:=1;PageClock.PrepareForDisplay;
    Driver.TilePaints:=0;Driver.OriginalTilePaint:=nil;
    for K:=0 to PageClock.ComponentCount-1 do if PageClock.Components[K]is TPaintBox then begin
      P:=TPaintBox(PageClock.Components[K]);if(P.Parent<>nil)and(P.Parent.Parent is TScrollBox)and(P.Parent.Parent.Left=0)then begin
        Driver.OriginalTilePaint:=P.OnPaint;P.OnPaint:=@Driver.TilePaint;
      end;
    end;
    Lazy.SelectToolPage(2);BeforeEvents:=Driver.Pages;BeforeQueued:=Driver.Queued;Application.QueueAsyncCall(@Driver.Wake,0);
    Tabs:=nil;for K:=0 to Lazy.ComponentCount-1 do if Lazy.Components[K]is TPageControl then Tabs:=TPageControl(Lazy.Components[K]);
    Check(Tabs<>nil,'incremental fixture uses the real native page container');
    for K:=0 to Tabs.PageCount-1 do Check(Tabs.Pages[K].Visible=(K=Tabs.ActivePageIndex),'only the selected page has its local Visible flag set before Show');
    BeforeNative:=NativeCreations;Started:=GetTickCount64;Lazy.Visible:=True;HideTestApplicationWindow;
    WriteLn('INFO incremental first Show ms=',GetTickCount64-Started,' new HWND=',NativeCreations-BeforeNative);
    Check((NativeCreations-BeforeNative)<100,'first Show creates the current pane and window chrome rather than every hidden subtree');
    Idle:=TTimer(Lazy.FindComponent('SettingsPagePrewarm'));
    Check(Lazy.Visible and IsWindowVisible(Lazy.Handle)and(Idle<>nil)and Idle.Enabled,'first Show returns a visible current page and schedules actual native timer work');
    Check((Lazy.WarmPageCount=1)and(Lazy.PrepareCount=0),'first Show prepares only its current page instead of synchronously completing all pages');
    Check((Driver.TilePaints=0)and(Driver.Queued=BeforeQueued),'first Show paints no hidden clock tiles and pumps no unrelated queued work');
    BeforeReady:=Lazy.WarmPageCount;BeforeNative:=NativeCreations;Idle.OnTimer(Idle);
    Check((Lazy.WarmPageCount=BeforeReady)and(NativeCreations=BeforeNative)and Idle.Enabled and(Idle.Interval=250),'busy user input postpones background cache work without creating any native window');
    Lazy.IdleAllowed:=True;
    Visits:=0;
    while(Lazy.WarmPageCount<3)and(Visits<300)do begin BeforeReady:=Lazy.WarmPageCount;Idle.OnTimer(Idle);Check(Lazy.WarmPageCount<=BeforeReady+1,'each timer slice completes at most one page');Inc(Visits);end;
    Check(Lazy.WarmPageCount>=3,'real handle preparation progresses across separate timer slices');
    Lazy.Hide;BeforeReady:=Lazy.WarmPageCount;Idle.OnTimer(Idle);Check((Lazy.WarmPageCount=BeforeReady)and not Idle.Enabled,'hidden workspace pauses queued preparation without changing its ready pages');
    Lazy.Visible:=True;HideTestApplicationWindow;Check((Lazy.WarmPageCount=BeforeReady)and Idle.Enabled,'showing again resumes remaining pages without discarding prepared instances');
    while(Lazy.PreparedPPI<>Lazy.PixelsPerInch)and(Visits<600)do begin BeforeReady:=Lazy.WarmPageCount;Idle.OnTimer(Idle);Check(Lazy.WarmPageCount<=BeforeReady+1,'resumed slices still complete at most one page');Inc(Visits);end;
    Check((Lazy.WarmPageCount=9)and(Lazy.PrepareCount=1)and not Idle.Enabled,'idle slices finish all nine native page panes exactly once');
    Check((Driver.TilePaints=0)and(Driver.Pages=BeforeEvents)and(Driver.Queued=BeforeQueued),'background preparation uses real handles without discarded page painting, navigation or message pumping');
    Check(Field.Text='async unsaved name','idle handle preparation preserves uncommitted configuration fields');
    N:=Lazy.PrepareCount;Lazy.Hide;Lazy.Visible:=True;HideTestApplicationWindow;Check((Lazy.PrepareCount=N)and not Idle.Enabled,'same-DPI reopening reuses the completed handle cache');
    Lazy.Hide;Lazy.AutoAdjustLayout(lapAutoAdjustForDPI,Lazy.PixelsPerInch,144,1,1);Driver.TilePaints:=0;Lazy.Prime;
    Check(Driver.TilePaints=0,'explicit synchronous handle preparation performs no discarded page or thumbnail painting');
    Check((Lazy.PreparedPPI=144)and(Lazy.PrepareCount=N+1),'explicit synchronous handle preparation remains available after DPI invalidation');
    Check((Driver.Queued=BeforeQueued)and not Lazy.Visible,'diagnostic preparation stays hidden and never drains queued application work');
  finally Lazy.Free;end;
end;
begin
 Application.Initialize;HideTestApplicationWindow;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\page-prewarm-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;Driver:=TDriver.Create;F:=nil;CBTHook:=SetWindowsHookExW(WH_CBT,@NativeCreate,0,GetCurrentThreadID);
 try
  try
   Config:=LoadToolsConfig;Config.ScreenshotDir:=Base+'\shots';Config.RecordDir:=Base+'\movies';Config.ScreenshotKey:='';Config.RecordKey:='';Config.RecordStopKey:='';Config.RecordPauseKey:='';Config.LiveKey:='';Config.LiveStopKey:='';SaveToolsConfig(Config);
   C:=Services.Clocks.Collection.Add(14);C.Name:='prewarm-clock';C.Enabled:=False;C.Running:=False;C.AccumulatedMS:=1000;
   if ParamStr(1)='--incremental-only' then begin
     IncrementalRegression;WriteLn('PASS ',Checks,' incremental native page preparation checks');
   end else begin
   F:=TSettingsAccess.CreateSettings(nil,LoadConfig);F.Scaled:=False;F.ShowInTaskbar:=stNever;F.OnPageChanged:=@Driver.Page;F.OnHotkeyEditingChanged:=@Driver.Edit;F.SelectClock(C);
   Clock:=nil;Cursor:=nil;Nav:=nil;KeyEdit:=nil;
   for I:=0 to F.ComponentCount-1 do begin
    if F.Components[I]is TClockPage then Clock:=TClockPage(F.Components[I]);if F.Components[I]is TCursorPage then Cursor:=TCursorPage(F.Components[I]);if F.Components[I]is TListBox then Nav:=TListBox(F.Components[I]);
    if F.Components[I].Name='GlobalHotkey_0'then KeyEdit:=TComboBox(F.Components[I]);
   end;
   Check((Clock<>nil)and(Cursor<>nil)and(Nav<>nil)and(KeyEdit<>nil),'prewarm fixture uses real settings pages and hotkey input');
   NameEdit:=nil;ClockPreview:=nil;CursorPreview:=nil;Timer:=nil;
   for I:=0 to Clock.ComponentCount-1 do begin if(Clock.Components[I]is TEdit)and(TEdit(Clock.Components[I]).Text=C.Name)then NameEdit:=TEdit(Clock.Components[I]);if(ClockPreview=nil)and(Clock.Components[I]is TPaintBox)then ClockPreview:=TPaintBox(Clock.Components[I]);if Clock.Components[I]is TTimer then Timer:=TTimer(Clock.Components[I]);end;
   for I:=0 to Cursor.ComponentCount-1 do if Cursor.Components[I]is TPaintBox then CursorPreview:=TPaintBox(Cursor.Components[I]);
   Check((NameEdit<>nil)and(ClockPreview<>nil)and(CursorPreview<>nil)and(Timer<>nil),'clock draft and both live previews exist');NameEdit.Text:='keep unsaved name';F.SelectToolPage(6);KeyEdit.OnEnter(KeyEdit);Check(F.EditingHotkey,'fixture holds a real hotkey-editing draft');
   BeforePages:=Driver.Pages;BeforeEdit:=Driver.Editing;BeforeCursor:=Services.Cursors.Selected;Services.Cursors.GetHotspot(0,HotX,HotY);BeforeEnabled:=EnabledClocks;ModelJSON:=C.JSON.AsJSON;DiskBefore:=ConfigText;
   Application.QueueAsyncCall(@Driver.Wake,0);F.Prime;
   Check((F.PrepareCount=1)and(F.PreparedPPI=F.PixelsPerInch)and(F.PreparedControls>40),Format('explicit preparation caches native handles without painting (count=%d ppi=%d controls=%d)',[F.PrepareCount,F.PreparedPPI,F.PreparedControls]));
   Check(not F.Visible and not IsWindowVisible(F.Handle),'preparing all pages cannot display the hidden workspace');
   Check((Nav.ItemIndex=6)and(Driver.Pages=BeforePages),'prewarm does not navigate or emit page-change events');
   Check(F.EditingHotkey and(Driver.Editing=BeforeEdit),'prewarm preserves active hotkey edit state and callbacks');
   Check(NameEdit.Text='keep unsaved name','prewarm preserves an unsaved clock field');Services.Cursors.GetHotspot(0,AfterX,AfterY);
   Check((Services.Cursors.Selected=BeforeCursor)and(HotX=AfterX)and(HotY=AfterY),'prewarm preserves selected cursor and hotspot drafts');
   Check((EnabledClocks=BeforeEnabled)and(C.JSON.AsJSON=ModelJSON),'prewarm neither enables clocks nor mutates formal clock configuration');
   Check(not Services.Share.Running and not Services.Cursors.Enabled,'prewarm starts neither file sharing nor a system cursor scheme');
   Check((F.MediaList.ReloadCount=0)and(F.MediaList.ScanCount=0)and not DirectoryExists(Config.RecordDir)and not DirectoryExists(Config.ScreenshotDir),'empty file page UI is prepared without scanning or creating media directories');
   Check(ConfigText=DiskBefore,'prewarm writes no configuration or media index');Check(Driver.Queued=0,'prewarm never pumps unrelated queued application work');
   ImageHash(CursorPreview);BeforeImages:=Cursor.PreviewImageLoads;Check(BeforeImages=1,'normal cursor preview painting decodes its PNG into the owned cache');F.Prime;ImageHash(CursorPreview);ImageHash(CursorPreview);
   Check((F.PrepareCount=1)and(Cursor.PreviewImageLoads=BeforeImages),'repeated preparation and paints reuse the same cursor PNG');
   KeyEdit.OnExit(KeyEdit);F.Visible:=True;Application.ProcessMessages;HideTestApplicationWindow;Check(Driver.Queued=1,'unrelated queued work remains intact for the normal message loop');
   BeforeHandles:=HandleText;BeforeWarm:=F.PrepareCount;NativeCreations:=0;
   for I:=0 to 9 do F.SelectToolPage(I);
   Check(NativeCreations=0,'switching every page after preparation creates no additional native HWND');
   Check(HandleText=BeforeHandles,'all settings controls reuse exactly the prepared HWNDs');Check(F.PrepareCount=BeforeWarm,'menu switching never reprimes every page');
   Check(F.MediaList.ReloadCount=2,'only the two explicit file-page visits refresh the media library');
   F.Hide;F.Visible:=True;F.SelectToolPage(2);F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,F.PixelsPerInch,1,1);F.Prime;
   Check(F.PrepareCount=BeforeWarm,'same-DPI layout and repeated Show reuse prior preparation');
   for J:=1 to 2 do begin PPI:=96+J*48;BeforeWarm:=F.PrepareCount;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);F.Prime;Check((F.PreparedPPI=PPI)and(F.PrepareCount=BeforeWarm+1),'actual DPI change reprimes exactly once at '+IntToStr(PPI));BeforeWarm:=F.PrepareCount;F.Prime;F.SelectToolPage(6);F.SelectToolPage(7);Check(F.PrepareCount=BeforeWarm,'DPI '+IntToStr(PPI)+' menu reuse stays warm');Check(Abs(F.ClientWidth-MulDiv(720,PPI,96))<=1,'native page preparation preserves compact window proportions at '+IntToStr(PPI));end;
   F.SelectClock(C);H1:=ImageHash(ClockPreview);C.AccumulatedMS:=121000;Timer.OnTimer(Timer);H2:=ImageHash(ClockPreview);Check(H1<>H2,'clock preview still renders current timer state instead of a cached page bitmap');
   Role:=nil;for I:=0 to Cursor.ComponentCount-1 do if(Cursor.Components[I]is TComboBox)and(TComboBox(Cursor.Components[I]).Items.Count=17)then Role:=TComboBox(Cursor.Components[I]);
   RoleImage:=nil;for I:=0 to Cursor.ComponentCount-1 do if(Cursor.Components[I]is TImage)and(TImage(Cursor.Components[I]).Tag=1)and(TImage(Cursor.Components[I]).Parent.Parent is TPanel)then RoleImage:=TImage(Cursor.Components[I]);
   Check((Role<>nil)and(RoleImage<>nil)and Assigned(RoleImage.OnClick),'cursor role card is a real reusable control');BeforeImages:=Cursor.PreviewImageLoads;RoleImage.OnClick(RoleImage);ImageHash(CursorPreview);
   Check(Cursor.PreviewImageLoads=BeforeImages+1,'changing cursor PNG path refreshes its cached image exactly once');ImageHash(CursorPreview);Check(Cursor.PreviewImageLoads=BeforeImages+1,'subsequent paints reuse the newly selected cursor image');
   BeforeWarm:=F.PrepareCount;F.UpdateLiveState(lpsRunning,'http://127.0.0.1/test-view','test running');LiveURL:=nil;
   for I:=0 to F.ComponentCount-1 do if(F.Components[I]is TEdit)and(TEdit(F.Components[I]).Text='http://127.0.0.1/test-view')then LiveURL:=TEdit(F.Components[I]);
   Check((LiveURL<>nil)and LiveURL.ReadOnly,'prewarmed live page still accepts current viewing addresses');F.UpdateLiveState(lpsIdle,'','test idle');Check(LiveURL.Text='','returning to idle clears the real live address control');Check(F.PrepareCount=BeforeWarm,'live state changes never reprepare all pages');
   Check(TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'proxy and clock host remain isolated during all preparation and native paints');
   IncrementalRegression;
   WriteLn('PASS ',Checks,' native page preparation, handle reuse, cache and draft checks');
   end;
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally F.Free;Driver.Free;if CBTHook<>0 then UnhookWindowsHookEx(CBTHook);UninstallWorkspaceWindowIsolation;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
