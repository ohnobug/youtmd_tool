program ToolsUITests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces, Forms, Classes, SysUtils, Types, Windows, Graphics, Controls,
  StdCtrls, ComCtrls, RegionPicker, RecordingLibrary, RecordingListForm, SettingsDialog, V16Pages,
  AppConfig, ToolsConfig, CaptureIcons, LMessages,Menus,CommCtrl,V16Style,TestWindowIsolation;
type TDriver=class
  Starts:Integer; Bounds:TRect;
  LastCommand:TRegionCommand;
  procedure Start(Sender:TObject; const Region:TRect);
  procedure Action(Sender:TObject; Command:TRegionCommand);
end;
var Count,I,J:Integer; Base,OldBase,OldProfile,Movie,Shot:string; L:TRecordingLibrary;
    F:TFileStream; Picker:TRegionPicker; Driver:TDriver; R,D:TRect; Region:HRGN;
    Settings:TClockSettingsForm; Nav:TListBox; Pages:TPageControl; KeyMain,KeyAll:TComboBox;
    Adjust:TButton; Bitmap:Graphics.TBitmap; PNG:TPortableNetworkGraphic; C:TClockConfig;
    Media:TRecordingListForm; Tabs:TTabControl; List:TListView;
    ReselectItem:TMenuItem;
function CommandItem(Root:TMenuItem;TagValue:Integer):TMenuItem;
var K:Integer;Found:TMenuItem;
begin
 Result:=nil;for K:=0 to Root.Count-1 do begin
   if Root.Items[K].Tag=TagValue then Exit(Root.Items[K]);
   Found:=CommandItem(Root.Items[K],TagValue);if Found<>nil then Exit(Found);
 end;
end;
function PageCaption(Control:TControl):string;
var P:TWinControl;
begin Result:='';P:=Control.Parent;while P<>nil do begin if P is TTabSheet then Exit(TTabSheet(P).Caption);P:=P.Parent;end;end;
procedure Check(OK:Boolean; const Name:string);
begin Inc(Count); if not OK then begin WriteLn('FAIL: '+Name); Flush(Output); Halt(1); end; WriteLn('PASS: '+Name); end;
procedure SelectKey(Combo:TComboBox;const Value:string);
begin Combo.ItemIndex:=Combo.Items.IndexOf(GlobalHotkeyChoiceCaption(Value));Check(Combo.ItemIndex>=0,'global chord can be selected');Combo.OnChange(Combo);end;
procedure TDriver.Start(Sender:TObject; const Region:TRect);
begin Inc(Starts); Bounds:=Region; end;
procedure TDriver.Action(Sender:TObject; Command:TRegionCommand);
begin LastCommand:=Command; end;
procedure Touch(const Path:string);
var V:Byte;
begin F:=TFileStream.Create(Path,fmCreate); try V:=0; F.WriteBuffer(V,1); finally F.Free; end; end;
procedure CheckMediaBackground(MediaForm:TRecordingListForm;const Context:string);
var K:Integer;Surface:TListView;R:TRect;B:Graphics.TBitmap;EraseResult:LRESULT;
begin
  Surface:=nil;
  for K:=0 to MediaForm.ComponentCount-1 do if MediaForm.Components[K]is TListView then Surface:=TListView(MediaForm.Components[K]);
  Check(Surface<>nil,Context+' has a native media list');Surface.HandleNeeded;
  Check(SendMessageW(Surface.Handle,LVM_GETBKCOLOR,0,0)=ColorToRGB(V16Background),Context+' native empty background matches the workspace');
  Windows.GetClientRect(Surface.Handle,R);B:=Graphics.TBitmap.Create;
  try
    B.SetSize(R.Right,R.Bottom);B.Canvas.Brush.Color:=clFuchsia;B.Canvas.FillRect(R);
    EraseResult:=SendMessageW(Surface.Handle,WM_ERASEBKGND,WPARAM(B.Canvas.Handle),0);
    Check((EraseResult<>0)and(B.Canvas.Pixels[R.Right div 2,R.Bottom-2]=V16Background),Context+' normal background erase cannot leave a gray empty area');
    B.Canvas.Brush.Color:=clFuchsia;B.Canvas.FillRect(R);
    SendMessageW(Surface.Handle,WM_PRINTCLIENT,WPARAM(B.Canvas.Handle),PRF_CLIENT or PRF_ERASEBKGND);
    Check(B.Canvas.Pixels[R.Right div 2,R.Bottom-2]=V16Background,Context+' full repaint preserves the empty-area color');
  finally B.Free;end;
end;
procedure RenderSettings(const Name:string);
var WindowBounds,ClientBounds:TRect;
  procedure CreateHandles(Parent:TWinControl);
  var K:Integer;
  begin Parent.HandleNeeded; for K:=0 to Parent.ControlCount-1 do if Parent.Controls[K] is TWinControl then CreateHandles(TWinControl(Parent.Controls[K])); end;
  procedure PaintGraphics(Parent:TWinControl);
  var K,Saved:Integer; Control:TControl; P:TPoint;
  begin
    for K:=0 to Parent.ControlCount-1 do
    begin
      Control:=Parent.Controls[K]; if not Control.IsVisible then Continue;
      if Control is TWinControl then PaintGraphics(TWinControl(Control))
      else if Control is TGraphicControl then
      begin
        P:=Control.ClientToScreen(Types.Point(0,0)); Saved:=SaveDC(Bitmap.Canvas.Handle);
        try
          SetViewportOrgEx(Bitmap.Canvas.Handle,P.X-Settings.Left,P.Y-Settings.Top,nil);
          IntersectClipRect(Bitmap.Canvas.Handle,0,0,Control.Width,Control.Height);
          Control.Perform(LM_PAINT,Bitmap.Canvas.Handle,0);
        finally RestoreDC(Bitmap.Canvas.Handle,Saved); end;
      end;
    end;
  end;
begin
  Settings.Position:=poDesigned; CreateHandles(Settings);
  Settings.SetBounds(GetSystemMetrics(SM_XVIRTUALSCREEN)+GetSystemMetrics(SM_CXVIRTUALSCREEN)+1000,1000,Settings.Width,Settings.Height);
  Settings.ShowInTaskbar:=stNever;
  SetWindowLongPtr(Settings.Handle,GWL_EXSTYLE,GetWindowLongPtr(Settings.Handle,GWL_EXSTYLE)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
  Settings.Visible:=True; ShowWindow(Settings.Handle,SW_SHOWNOACTIVATE); Application.ProcessMessages; UpdateWindow(Settings.Handle);
  Bitmap:=Graphics.TBitmap.Create; PNG:=TPortableNetworkGraphic.Create;
  try
    GetWindowRect(Settings.Handle,WindowBounds); GetClientRect(Settings.Handle,ClientBounds);
    WriteLn('LAYOUT: ',Settings.Width,'x',Settings.Height,' client ',Settings.ClientWidth,'x',Settings.ClientHeight,' native ',WindowBounds.Right-WindowBounds.Left,'x',WindowBounds.Bottom-WindowBounds.Top,' client ',ClientBounds.Right,'x',ClientBounds.Bottom);
    Check(ClientBounds.Bottom>=540,'settings footer fits native client area');
    Bitmap.SetSize(WindowBounds.Right-WindowBounds.Left,WindowBounds.Bottom-WindowBounds.Top); Settings.PaintTo(Bitmap.Canvas,0,0); PaintGraphics(Settings);
    PNG.Assign(Bitmap);ForceDirectories('lib\tests\tools-ui');PNG.SaveToFile('lib\tests\tools-ui\'+Name);
  finally Settings.Visible:=False; PNG.Free; Bitmap.Free; end;
end;
begin
  Application.Initialize; Base:=ExpandFileName('lib\tests\ui-'+IntToStr(GetCurrentProcessId)); ForceDirectories(Base);
  OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA'); OldProfile:=SysUtils.GetEnvironmentVariable('USERPROFILE');
  SetEnvironmentVariable('LOCALAPPDATA',PChar(Base)); SetEnvironmentVariable('USERPROFILE','C:\Users\Example');
  InitializeTestDesktopServices;HideTestApplicationWindow;
  try
    Movie:=Base+'\录像.mp4'; Shot:=Base+'\截图.png'; Touch(Movie); Touch(Shot); Touch(Base+'\saving.mp4'); Touch(Base+'\ignore.txt');
    L:=TRecordingLibrary.Create(Base+'\index.json');
    try
      L.Add(Movie,5123,320,180); L.Add(Movie,5123,320,180); L.Add(Shot,0,200,100);
      Check(L.Count=2,'library deduplicates saved media');
      L.Refresh(Base,Base+'\saving.mp4'); Check(L.Count=2,'library excludes active output and unrelated files');
    finally L.Free; end;
    L:=TRecordingLibrary.Create(Base+'\index.json');
    try
      L.Refresh(Base,Base+'\saving.mp4'); Check(L.Count=2,'media index survives restart');
      for I:=0 to L.Count-1 do if L[I].Kind=mkRecording then Check((L[I].DurationMS=5123)and(L[I].Width=320),'recording metadata survives restart');
      SysUtils.DeleteFile(Shot); L.Refresh(Base,Base+'\saving.mp4'); Check(L.Count=1,'missing files leave list without deleting other media');
    finally L.Free; end;
    Driver:=TDriver.Create;Picker:=TRegionPicker.CreatePicker(Types.Rect(100,100,500,400),'开始推流',True);
    try
      Picker.OnStart:=@Driver.Start; Region:=CreateRectRgn(0,0,0,0); GetWindowRgn(Picker.Handle,Region);
      Check(not PtInRegion(Region,100,100),'region frame has a real input hole for live desktop'); DeleteObject(Region);
      Check(Driver.Starts=0,'preparing region does not start streaming'); Picker.Start;
      Check((Driver.Starts=1)and(Driver.Bounds.Left=100)and(Driver.Bounds.Right=500),'start uses selected screen coordinates');
      Picker.OnAction:=@Driver.Action; Picker.UpdateSession('直播中','复制地址',True,True);
      Check(Picker.Active and not Picker.Visible and not Picker.Toolbar.Visible,'active offscreen fixture retains session without showing a user-facing outline');
      Picker.OnMouseDown(Picker,mbLeft,[],1,1); Picker.OnMouseMove(Picker,[ssLeft],30,30);
      Check((Picker.Region.Left=100)and(Picker.Region.Right=500),'active region stays fixed to encoder coordinates');
      Picker.Start; Check((Driver.Starts=1)and(Driver.LastCommand=rcStop),'live primary control stops an active session without restarting it');
      Picker.PopupMenu.OnPopup(Picker.PopupMenu);
      ReselectItem:=CommandItem(Picker.PopupMenu.Items,10);
      Check((ReselectItem<>nil)and not ReselectItem.Enabled,'region reselection is disabled during active streaming');
      Picker.HidePicker;
      D:=Types.Rect(-1920,-1080,1920,1080); R:=AdjustRegion(Types.Rect(-500,100,-100,400),D,9,-4000,4000);
      Check((R.Left=-1920)and(R.Bottom=1080)and(R.Right-R.Left=400),'moving clamps region across negative-coordinate desktop');
      for I:=1 to 8 do
      begin
        R:=AdjustRegion(Types.Rect(-500,100,-100,400),D,I,4000,-4000);
        Check((R.Right-R.Left>=2)and(R.Bottom-R.Top>=2)and(R.Left>=D.Left)and(R.Top>=D.Top)and(R.Right<=D.Right)and(R.Bottom<=D.Bottom),'resize grip '+IntToStr(I)+' respects recorder minimum size and desktop bounds');
      end;
    finally Picker.Free; Driver.Free; end;
    C:=LoadConfig; Settings:=TClockSettingsForm.CreateSettings(nil,C);
    try
      Nav:=nil; Pages:=nil; KeyMain:=nil; KeyAll:=nil; Adjust:=nil;
      for I:=0 to Settings.ComponentCount-1 do
      begin
        if Settings.Components[I] is TListBox then Nav:=TListBox(Settings.Components[I]);
        if (Settings.Components[I] is TPageControl)and(TPageControl(Settings.Components[I]).PageCount=9) then Pages:=TPageControl(Settings.Components[I]);
        if Settings.Components[I] is TComboBox then
        begin
          if Settings.Components[I].Name='GlobalHotkey_0'then KeyMain:=TComboBox(Settings.Components[I]);
          if Settings.Components[I].Name='GlobalHotkey_6'then KeyAll:=TComboBox(Settings.Components[I]);
        end;
        if (Settings.Components[I] is TButton)and(TButton(Settings.Components[I]).Caption='调整位置') then Adjust:=TButton(Settings.Components[I]);
      end;
      Check(Assigned(Nav)and Assigned(Pages)and not Pages.ShowTabs,'settings use sidebar without misaligned top tabs');
      Check((Nav.Items.Count=10)and(Nav.Items[0]='录像列表')and(Nav.Items[5]='IM文件共享')and(Nav.Items[8]='快捷键'),'one sidebar includes recordings, screenshots, IM file sharing and configuration');
      Check(Assigned(KeyMain)and Assigned(KeyAll),'screenshot shortcut exists in both pages');
      SelectKey(KeyAll,'Ctrl+Alt+A'); Check(KeyMain.Text=KeyAll.Text,'central shortcut change updates feature page');
      SelectKey(KeyMain,'Ctrl+Alt+B'); Check(KeyAll.Text=KeyMain.Text,'feature shortcut change updates central page');
      Check(Settings.ToolsValue.ScreenshotKey='Ctrl+Alt+B','saving uses synchronized shortcut');
      SelectKey(KeyMain,'F1');
      Settings.SelectClock; Check(Nav.ItemIndex=7,'adjustment belongs to desktop clock page');
      for I:=2 to 9 do
      begin
        Nav.ItemIndex:=I; Nav.OnSelectionChange(Nav,True); Check(Pages.ActivePageIndex=I-1,'sidebar changes category '+IntToStr(I));
      end;
      Settings.MediaList.AddCompleted(Movie,5123,320,180);
      Settings.ShowFiles(mkRecording,Base,Base+'\saving.mp4',Movie);
      WriteLn('MEDIA: nav=',Nav.ItemIndex,' page=',Pages.ActivePageIndex,' selected=',Settings.MediaList.CurrentFile,' wanted=',Movie);
      Check((Nav.ItemIndex=0)and(Pages.ActivePageIndex=0)and SameText(Settings.MediaList.CurrentFile,Movie),'tray destination is recording list in the same right pane');
      for J:=0 to 2 do begin
        Settings.AutoAdjustLayout(lapAutoAdjustForDPI,Settings.PixelsPerInch,96+J*48,1,1);
        CheckMediaBackground(Settings.MediaList,'recordings at '+IntToStr(96+J*48));
      end;
      Settings.AutoAdjustLayout(lapAutoAdjustForDPI,Settings.PixelsPerInch,96,1,1);
      RenderSettings('workspace-recordings.png');
      Settings.ShowFiles(mkScreenshot,Base,Base+'\saving.mp4',''); Check((Nav.ItemIndex=1)and(Settings.MediaList.Parent=Pages.ActivePage),'screenshot list shares the embedded media pane');
      for J:=0 to 2 do begin
        Settings.AutoAdjustLayout(lapAutoAdjustForDPI,Settings.PixelsPerInch,96+J*48,1,1);
        CheckMediaBackground(Settings.MediaList,'screenshots at '+IntToStr(96+J*48));
      end;
      Settings.AutoAdjustLayout(lapAutoAdjustForDPI,Settings.PixelsPerInch,96,1,1);
      Settings.SelectSettings; Check((Nav.ItemIndex=2)and not Settings.IsFileView,'settings entry selects configuration in the same window');
      Nav.ItemIndex:=2; Nav.OnSelectionChange(Nav,True); RenderSettings('settings-screenshot.png');
      Nav.ItemIndex:=4; Nav.OnSelectionChange(Nav,True); RenderSettings('settings-live.png');
      Nav.ItemIndex:=8; Nav.OnSelectionChange(Nav,True); RenderSettings('settings-hotkeys.png');
    finally Settings.Free; end;
    Touch(Shot); Media:=TRecordingListForm.CreateList;
    try
      Media.AddCompleted(Movie,5123,320,180); Media.AddCompleted(Shot,0,200,100);
      Tabs:=nil; List:=nil;
      for I:=0 to Media.ComponentCount-1 do
      begin if Media.Components[I] is TTabControl then Tabs:=TTabControl(Media.Components[I]); if Media.Components[I] is TListView then List:=TListView(Media.Components[I]); end;
      Media.SelectKind(mkScreenshot); Media.Reload(Base,Base+'\saving.mp4',Shot);
      Check(Assigned(Tabs)and(Tabs.Tabs.Count=2)and(List.Items.Count=1),'media library has separate screenshot and recording lists');
      CheckMediaBackground(Media,'populated screenshot library');
      Media.SelectKind(mkRecording); Media.Reload(Base,Base+'\saving.mp4',Movie);
      Check((List.Items.Count=1)and(List.Selected<>nil)and(List.Selected.Caption='录像.mp4'),'saved recording is selected in video list');
    finally Media.Free; end;
    Bitmap:=Graphics.TBitmap.Create; PNG:=TPortableNetworkGraphic.Create;
    try
      Bitmap.SetSize(576,56); Bitmap.Canvas.Brush.Color:=$00251B11; Bitmap.Canvas.FillRect(0,0,576,56);
      for I:=0 to 11 do DrawCaptureIcon(Bitmap.Canvas,Types.Rect(I*48+12,16,I*48+36,40),I,$00E8DED2,$00251B11);
      PNG.Assign(Bitmap); PNG.SaveToFile('docs\screenshots\capture-icons.png');
    finally PNG.Free; Bitmap.Free; end;
  finally StopTestDesktopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(OldBase)); SetEnvironmentVariable('USERPROFILE',PChar(OldProfile)); end;
  WriteLn('PASS: ',Count,' region, library and settings UI checks');
end.
