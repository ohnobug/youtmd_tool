program V16SettingsTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Math,Types,Windows,Controls,Graphics,StdCtrls,
  ComCtrls,ExtCtrls,Spin,fpjson,LMessages,SettingsDialog,V16Pages,V16Style,V16ScrollBox,
  DesktopServices,WidgetModel,V16Storage,AppConfig,CursorThemes,V16DesktopPreview,TestWindowIsolation,NativeShare;
type
  TFixtureWindows=record Visible,Taskbar:Integer;end;
  PFixtureWindows=^TFixtureWindows;
  TDriver=class
    Cancelled:Integer;
    procedure Cancel(Sender:TObject);
    procedure CancelStage(Sender:TObject);
  end;
var F:TClockSettingsForm;Clock:TClockPage;Cursor:TCursorPage;Nav:TListBox;Pages:TPageControl;
  ClockTabs,CursorTabs:TV16Segments;Instances,Roles:TComboBox;Grid,ConfigGrid,CursorGrid:TScrollBox;
  NameEdit:TEdit;HotX,HotY:TSpinEdit;SaveButton,CancelButton,CopyButton,DeleteButton,AdjustButton,TimerButton:TButton;
  C,D,TimerModel,Draft,DuplicateModel:TClockInstance;Driver:TDriver;Bitmap:TBitmap;
  Base,OldBase,Before,OldID,DuplicateID:string;I,J,PPI,Checks,X,Y,OldX,OldY,OldCount,OldInk:Integer;
  StageMessageHook,StageActivationHook:HHOOK;StageWindow:HWND;StageOriginalProc:WNDPROC;
  StageCancelled:Boolean;StageError:string;
  FixtureHost:HWND;

procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create(S);WriteLn('PASS ',S);end;
procedure TDriver.Cancel(Sender:TObject);
begin Inc(Cancelled);end;
function InspectFixtureWindow(Wnd:HWND;Param:LPARAM):BOOL;stdcall;
var Ex:PtrInt;Owner:HWND;Stats:PFixtureWindows;
begin
  Result:=True;if not IsWindowVisible(Wnd)then Exit;Stats:=PFixtureWindows(Param);Inc(Stats^.Visible);
  Ex:=GetWindowLongPtrW(Wnd,GWL_EXSTYLE);Owner:=GetWindow(Wnd,GW_OWNER);
  WriteLn('INFO own fixture hwnd=',PtrUInt(Wnd),' exstyle=',IntToHex(Ex,8),' owner=',PtrUInt(Owner));
  if((Ex and WS_EX_APPWINDOW)<>0)or(((Ex and WS_EX_TOOLWINDOW)=0)and(Owner=0))then Inc(Stats^.Taskbar);
end;
// Only this test thread's fullscreen editor is moved offscreen and prevented
// from activating. The real modal and its Cancel button still execute.
function OffscreenStageProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Pos:PWindowPos;
begin
  Result:=CallWindowProcW(StageOriginalProc,Wnd,Msg,WP,LP);
  if Msg=WM_WINDOWPOSCHANGING then begin Pos:=PWindowPos(LP);Pos^.x:=20000;Pos^.y:=20000;Pos^.flags:=Pos^.flags and not SWP_NOMOVE;end;
  if Msg=WM_NCDESTROY then begin StageWindow:=0;StageOriginalProc:=nil;end;
end;
function StageMessages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;Win:TWinControl;
begin
  if Code>=0 then begin M:=PCWPSTRUCT(LP);Win:=FindControl(M^.hwnd);
    if(Win<>nil)and(Win.Name='ClockLayoutStage')and(StageWindow=0)then begin
      StageWindow:=M^.hwnd;StageOriginalProc:=WNDPROC(SetWindowLongPtrW(StageWindow,GWLP_WNDPROC,PtrInt(@OffscreenStageProc)));
      SetWindowLongPtrW(StageWindow,GWL_EXSTYLE,GetWindowLongPtrW(StageWindow,GWL_EXSTYLE)or WS_EX_NOACTIVATE);
    end;
  end;
  Result:=CallNextHookEx(StageMessageHook,Code,WP,LP);
end;
function StageActivation(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Win:TWinControl;
begin
  if Code=HCBT_ACTIVATE then begin Win:=FindControl(HWND(WP));if(Win<>nil)and(Win.Name='ClockLayoutStage')then Exit(1);end;
  Result:=CallNextHookEx(StageActivationHook,Code,WP,LP);
end;
procedure TDriver.CancelStage(Sender:TObject);
var K:Integer;Stage:TForm;B:TButton;Bounds:TRect;
begin
  for K:=0 to Screen.FormCount-1 do if(Screen.Forms[K].Name='ClockLayoutStage')and Screen.Forms[K].Visible then begin
    Stage:=Screen.Forms[K];TTimer(Sender).Enabled:=False;GetWindowRect(Stage.Handle,Bounds);
    if(Bounds.Left<9000)or(Bounds.Top<9000)then StageError:='fullscreen regression did not stay offscreen';
    B:=TButton(Stage.FindComponent('ClockLayoutCancel'));StageCancelled:=B<>nil;
    if B<>nil then SendMessageW(B.Handle,BM_CLICK,0,0)else Stage.ModalResult:=mrCancel;
    Exit;
  end;
end;
procedure CancelledAdjustment;
var Timer:TTimer;
begin
  StageCancelled:=False;StageError:='';StageWindow:=0;StageOriginalProc:=nil;
  StageMessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@StageMessages,0,GetCurrentThreadID);
  StageActivationHook:=SetWindowsHookExW(WH_CBT,@StageActivation,0,GetCurrentThreadID);
  Timer:=TTimer.Create(nil);Timer.Enabled:=False;Timer.Interval:=20;Timer.OnTimer:=@Driver.CancelStage;
  try
    Check((StageMessageHook<>0)and(StageActivationHook<>0),'settings adjustment test isolates its actual modal offscreen');
    Timer.Enabled:=True;AdjustButton.Click;
    Check(StageCancelled and(StageError=''),'settings Adjust opens the full stage and its real Cancel button discards the draft');
  finally
    Timer.Free;if(StageWindow<>0)and Assigned(StageOriginalProc)then SetWindowLongPtrW(StageWindow,GWLP_WNDPROC,PtrInt(StageOriginalProc));
    if StageActivationHook<>0 then UnhookWindowsHookEx(StageActivationHook);if StageMessageHook<>0 then UnhookWindowsHookEx(StageMessageHook);
  end;
end;
function Owned(Owner:TComponent;Kind:TClass;const Caption:string=''):TComponent;
var K:Integer;O:TComponent;Text:string;
begin
  Result:=nil;for K:=0 to Owner.ComponentCount-1 do begin
    O:=Owner.Components[K];if not O.InheritsFrom(Kind)then Continue;Text:='';
    if O is TButton then Text:=TButton(O).Caption;
    if(Caption='')or(Text=Caption)then Exit(O);
  end;
end;
function FindModel(Collection:TClockCollection;const ID:string):TClockInstance;
var K:Integer;
begin Result:=nil;for K:=0 to Collection.Count-1 do if Collection.Item(K).ID=ID then Exit(Collection.Item(K));end;
function Live(const ID:string):TClockInstance;
begin Result:=FindModel(Services.Clocks.Collection,ID);end;
function DiskModel(const ID:string):TClockInstance;
var List:TClockCollection;M:TClockInstance;O:TJSONObject;
begin
  Result:=nil;List:=TClockCollection.Create;
  try M:=FindModel(List,ID);if M=nil then Exit;Result:=TClockInstance.Create(M.TemplateIndex);
    O:=M.JSON;try Result.Load(O);finally O.Free;end;
  finally List.Free;end;
end;
function StateText(const Name:string):string;
var O:TJSONObject;
begin O:=LoadState(Name);try Result:=O.AsJSON;finally O.Free;end;end;
procedure Handles(P:TWinControl);
var K:Integer;
begin P.HandleNeeded;for K:=0 to P.ControlCount-1 do if P.Controls[K]is TWinControl then Handles(TWinControl(P.Controls[K]));end;
function SelectedModel:TClockInstance;
begin Result:=TClockInstance(Instances.Items.Objects[Instances.ItemIndex]);end;
function Heading(Card:TWinControl):string;
var K:Integer;
begin Result:='';for K:=0 to Card.ControlCount-1 do if Card.Controls[K]is TLabel then Exit(TLabel(Card.Controls[K]).Caption);end;
function Card(const Title:string):TV16Card;
var K:Integer;O:TComponent;
begin
  Result:=nil;for K:=0 to Clock.ComponentCount-1 do begin O:=Clock.Components[K];
    if(O is TV16Card)and(Heading(TV16Card(O))=Title)then Exit(TV16Card(O));end;
end;
function ClockPreview:TPaintBox;
var K:Integer;P:TPaintBox;
begin
  Result:=nil;for K:=0 to Clock.ComponentCount-1 do if Clock.Components[K]is TPaintBox then begin
    P:=TPaintBox(Clock.Components[K]);if(P.Parent is TV16Card)and(P.Parent.Parent=ConfigGrid)then Exit(P);
  end;
end;
procedure Gather;
var K:Integer;O:TComponent;
begin
  Nav:=TListBox(Owned(F,TListBox));Pages:=TPageControl(Owned(F,TPageControl));
  Clock:=TClockPage(Owned(F,TClockPage));Cursor:=TCursorPage(Owned(F,TCursorPage));
  SaveButton:=TButton(Owned(F,TButton,'保存'));CancelButton:=TButton(Owned(F,TButton,'取消'));
  Grid:=nil;ConfigGrid:=nil;NameEdit:=nil;Instances:=nil;ClockTabs:=nil;
  for K:=0 to Clock.ComponentCount-1 do begin O:=Clock.Components[K];
    if(O is TV16Segments)and(TV16Segments(O).Items.Count=7)then ClockTabs:=TV16Segments(O);
    if(O is TComboBox)and(TComboBox(O).Items.Count>0)and(TComboBox(O).Items.Objects[0]<>nil)then Instances:=TComboBox(O);
    if O is TScrollBox then if TScrollBox(O).Left=0 then Grid:=TScrollBox(O)else ConfigGrid:=TScrollBox(O);
    if(O is TEdit)and(TEdit(O).TextHint='实例名称')then NameEdit:=TEdit(O);
  end;
  CopyButton:=TButton(Owned(Clock,TButton,'添加同款时钟'));DeleteButton:=TButton(Owned(Clock,TButton,'删除实例'));
  AdjustButton:=TButton(Owned(Clock,TButton,'调整桌面位置'));
  Roles:=nil;CursorTabs:=nil;HotX:=nil;HotY:=nil;CursorGrid:=nil;
  for K:=0 to Cursor.ComponentCount-1 do begin O:=Cursor.Components[K];
    if(O is TComboBox)and(TComboBox(O).Items.Count=17)then Roles:=TComboBox(O);
    if(O is TV16Segments)and(TV16Segments(O).Items.Count=4)then CursorTabs:=TV16Segments(O);
    if(O is TSpinEdit)and(TSpinEdit(O).MaxValue=39)then if HotX=nil then HotX:=TSpinEdit(O)else HotY:=TSpinEdit(O);
    if(O is TScrollBox)and(TScrollBox(O).Left=0)then CursorGrid:=TScrollBox(O);
  end;
end;
procedure OpenForm;
var Stats:TFixtureWindows;
begin
  F:=TClockSettingsForm.CreateSettings(nil,LoadConfig);F.OnCancel:=@Driver.Cancel;Gather;
  F.Position:=poDesigned;F.ShowInTaskbar:=stNever;F.SetBounds(10000,10000,F.Width,F.Height);Handles(F);
  SetWindowLongPtrW(F.Handle,GWL_EXSTYLE,(GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
  F.Scaled:=False;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,96,1,1);PPI:=96;
  F.Visible:=True;ShowWindow(F.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;
  HideTestApplicationWindow;
  Check((GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and WS_EX_APPWINDOW=0)and(GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and WS_EX_TOOLWINDOW<>0),'offscreen settings fixture has TOOLWINDOW and explicitly clears APPWINDOW');
  FillChar(Stats,SizeOf(Stats),0);EnumThreadWindows(GetCurrentThreadID,@InspectFixtureWindow,LPARAM(@Stats));
  Check((Stats.Visible>=1)and(Stats.Taskbar=0),'actual visible fixture window inventory has no taskbar-eligible window');
end;
procedure ClockLayoutEntryRegression;
var K,AdjustCount,PreviewCount,HandlerCount:Integer;B:TButton;
begin
  AdjustCount:=0;PreviewCount:=0;HandlerCount:=0;
  Check((AdjustButton<>nil)and Assigned(AdjustButton.OnClick),'clock retains its functional fullscreen adjustment action');
  for K:=0 to Clock.ComponentCount-1 do if Clock.Components[K]is TButton then begin
    B:=TButton(Clock.Components[K]);
    if B.Caption='调整桌面位置'then Inc(AdjustCount);
    if B.Caption='桌面预览'then Inc(PreviewCount);
    if Assigned(B.OnClick)and(TMethod(B.OnClick).Code=TMethod(AdjustButton.OnClick).Code)then Inc(HandlerCount);
  end;
  Check((AdjustCount=1)and(HandlerCount=1)and(PreviewCount=0),'clock has one adjustment entry and no duplicate desktop-preview button at '+IntToStr(PPI)+' DPI');
  Check((AdjustButton.Parent=Clock)and AdjustButton.Visible and(Abs(AdjustButton.Top-MulDiv(34,PPI,96))<=1)and
    (AdjustButton.Left>=Grid.Left)and(AdjustButton.Left+AdjustButton.Width<=Grid.Left+Grid.Width),
    'the sole clock layout entry stays above the left clock library');
end;
procedure CheckClockGrid(const S:string);
var K,N,RowTop,RowHeight,Height,Index:Integer;Tile:TV16Card;P:TPaintBox;
begin
  N:=0;RowTop:=0;RowHeight:=0;
  for K:=0 to Grid.ControlCount-1 do if Grid.Controls[K]is TV16Card then begin
    Tile:=TV16Card(Grid.Controls[K]);P:=nil;
    for Index:=0 to Tile.ControlCount-1 do if Tile.Controls[Index]is TPaintBox then P:=TPaintBox(Tile.Controls[Index]);
    Check(P<>nil,S+' native tile has actual preview '+IntToStr(N));
    Height:=103;if P.Height>MulDiv(90,PPI,96)then Height:=145;
    Check(Abs(Tile.Width-MulDiv(172,PPI,96))<=1,S+' two-column tile width '+IntToStr(N));
    Check(Abs(Tile.Left-MulDiv((N mod 2)*177,PPI,96))<=1,S+' two-column position '+IntToStr(N));
    Check(Abs(Tile.Top-MulDiv(RowTop,PPI,96))<=1,S+' CSS grid row position '+IntToStr(N));
    Check(Abs(P.Width-MulDiv(162,PPI,96))<=1,S+' 162px face width '+IntToStr(N));
    Check(Abs(P.Height-MulDiv(Height-33,PPI,96))<=1,S+' face height '+IntToStr(N));
    RowHeight:=Math.Max(RowHeight,Height);Inc(N);if N mod 2=0 then begin Inc(RowTop,RowHeight+5);RowHeight:=0;end;
  end;
  Check(N>0,S+' contains clock styles');
end;
procedure WorkFieldsRegression;
var K:Integer;Model:TClockInstance;Input:TControl;
begin
  for K:=8 to 13 do begin Model:=TClockInstance.Create(K);
    try
      Clock.SelectInstance(Model);Input:=TControl(Clock.FindComponent('ClockWorkLunchAt'));
      Check(Input.Parent.Visible=(K in[9,11,12]),'main pane lunch start follows style '+IntToStr(K));
      Input:=TControl(Clock.FindComponent('ClockWorkLunch'));Check(Input.Parent.Visible=(K in[9,11,12]),'main pane break duration follows style '+IntToStr(K));
      Input:=TControl(Clock.FindComponent('ClockWorkPay'));Check(Input.Parent.Visible=(K in[11,12]),'main pane pay appears only in income styles '+IntToStr(K));
      Check(TControl(Clock.FindComponent('ClockWorkStart')).Parent.Visible and TControl(Clock.FindComponent('ClockWorkEnd')).Parent.Visible,'main pane always retains start and end times');
    finally Clock.SelectInstance(C);Model.Free;end;
  end;
  Clock.CancelChanges;F.SelectClock(C);
end;
procedure CheckConfiguration(Model:TClockInstance;const S:string);
var P:TPaintBox;Appearance,Work,World,Dial:TV16Card;H:Integer;
begin
  Clock.SelectInstance(Model);P:=ClockPreview;H:=92;if Model.TemplateIndex>=24 then H:=158;
  Check(Abs(ConfigGrid.Left-MulDiv(370,PPI,96))<=1,S+' right configuration column');
  Check(Abs(P.Width-MulDiv(169,PPI,96))<=1,S+' configuration preview width');
  Check(Abs(P.Height-MulDiv(H,PPI,96))<=1,S+' configuration preview height');
  Appearance:=Card('桌面与外观');Work:=Card('工作与收入');World:=Card('城市设置');Dial:=Card('表盘设置');
  Check(Appearance.Visible,S+' appearance card visible');
  Check(Abs(Appearance.Top-MulDiv(H+48,PPI,96))<=1,S+' appearance follows preview with CSS gap');
  if Model.TemplateIndex=12 then Check(Work.Visible and(Abs(Work.Top-MulDiv(594,PPI,96))<=1),S+' work card follows appearance and actions');
  if Model.TemplateIndex=20 then Check(World.Visible and(Abs(World.Top-MulDiv(714,PPI,96))<=1),S+' city card follows time format');
  if Model.TemplateIndex=24 then Check(Dial.Visible and(Abs(Dial.Top-MulDiv(748,PPI,96))<=1),S+' dial card follows time zone');
end;
function CursorInkWidth:Integer;
var P:TPaintBox;XX,YY,L,R,LeftBand,RightBand:Integer;BG:TColor;
begin
  P:=TPaintBox(Owned(Cursor,TPaintBox));Bitmap.SetSize(P.Width,P.Height);P.Perform(LM_PAINT,Bitmap.Canvas.Handle,0);
  BG:=Bitmap.Canvas.Pixels[MulDiv(5,PPI,96),MulDiv(50,PPI,96)];L:=P.Width;R:=-1;
  LeftBand:=P.Width div 2-MulDiv(40,PPI,96);RightBand:=P.Width div 2+MulDiv(40,PPI,96);
  for YY:=MulDiv(5,PPI,96)to MulDiv(70,PPI,96)do for XX:=LeftBand to RightBand do
    if Bitmap.Canvas.Pixels[XX,YY]<>BG then begin L:=Math.Min(L,XX);R:=Math.Max(R,XX);end;
  Result:=R-L+1;
end;
procedure SelectCursorRole(Index:Integer);
var K:Integer;O:TComponent;Tile:TV16Card;
begin
  for K:=0 to Cursor.ComponentCount-1 do begin O:=Cursor.Components[K];
    if(O is TV16Card)and(TV16Card(O).Tag=Index)then begin Tile:=TV16Card(O);
      if(Tile.Parent<>nil)and(Tile.Parent.ClassType=TPanel)and(Tile.Parent.Parent is TV16Card)then begin
        if Pos('光标状态',Heading(TV16Card(Tile.Parent.Parent)))=1 then begin Tile.OnClick(Tile);Exit;end;
      end;
    end;
  end;
  raise Exception.CreateFmt('Visible cursor role card %d not found',[Index]);
end;
function ClockTileCheck(TagValue:Integer):TCheckBox;
var K,J:Integer;Tile:TWinControl;
begin
  Result:=nil;for K:=0 to Grid.ControlCount-1 do if(Grid.Controls[K]is TV16Card)and(Grid.Controls[K].Tag=TagValue)then begin
    Tile:=TWinControl(Grid.Controls[K]);for J:=0 to Tile.ControlCount-1 do if Tile.Controls[J]is TCheckBox then Exit(TCheckBox(Tile.Controls[J]));
  end;
end;
function ClockEnabledBox:TCheckBox;
var K:Integer;Panel:TV16Card;
begin
  Result:=nil;Panel:=Card('桌面与外观');for K:=0 to Panel.ControlCount-1 do
    if(Panel.Controls[K]is TCheckBox)and(Abs(Panel.Controls[K].Top-MulDiv(36,PPI,96))<=1)then Exit(TCheckBox(Panel.Controls[K]));
end;
procedure ClickClockCheck(TagValue:Integer;Mouse:Boolean=False);
var Box:TCheckBox;Point:TPoint;Hit:HWND;
begin
  Box:=ClockTileCheck(TagValue);Check(Box<>nil,'clock tile exposes an actual native checkbox');Box.HandleNeeded;
  Point:=Types.Point(Box.Left+Box.Width div 2,Box.Top+Box.Height div 2);
  Hit:=ChildWindowFromPointEx(Box.Parent.Handle,Point,CWP_SKIPINVISIBLE or CWP_SKIPDISABLED or CWP_SKIPTRANSPARENT);
  Check(Hit=Box.Handle,'clock checkbox wins native hit testing over its preview');
  if Mouse then begin
    SendMessageW(Box.Handle,WM_LBUTTONDOWN,MK_LBUTTON,LPARAM((Box.Height div 2)shl 16 or(Box.Width div 2)));
    SendMessageW(Box.Handle,WM_LBUTTONUP,0,LPARAM((Box.Height div 2)shl 16 or(Box.Width div 2)));
  end else SendMessageW(Box.Handle,BM_CLICK,0,0);
  Application.ProcessMessages;
end;
procedure ClockCheckboxRegression;
var Box:TCheckBox;Tile:TV16Card;K,TagValue:Integer;SavedID,DuplicateID:string;Saved,M:TClockInstance;Window:HWND;
begin
  SavedID:='';DuplicateID:='';F.SelectToolPage(7);ClockTabs.ItemIndex:=2;Application.ProcessMessages;
  try
    Box:=ClockTileCheck(24);Check(Box<>nil,'minimal round style is available in the real clock grid');Tile:=TV16Card(Box.Parent);
    Tile.OnClick(Tile);Application.ProcessMessages;
    Check((SelectedModel.TemplateIndex=24)and not SelectedModel.Enabled,'selecting a style alone keeps it disabled');
    ClickClockCheck(24);Check(SelectedModel.Enabled and ClockEnabledBox.Checked,'selected-style checkbox enables its draft and synchronizes the sidebar');
    Check(ClockTileCheck(24).Checked,'selected-style native check stays checked after notification returns');
    ClickClockCheck(24,True);Check(not SelectedModel.Enabled and not ClockEnabledBox.Checked,'real mouse notification disables the selected clock');
    Box:=ClockTileCheck(24);SendMessageW(Box.Handle,WM_KEYDOWN,VK_SPACE,0);SendMessageW(Box.Handle,WM_KEYUP,VK_SPACE,0);Application.ProcessMessages;
    Check(SelectedModel.Enabled and ClockEnabledBox.Checked,'keyboard Space toggles the clock checkbox through LCL');
    ClickClockCheck(24);
    for K:=1 to 2 do begin
      PPI:=96+K*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);
      ClickClockCheck(24);Check(SelectedModel.Enabled and ClockEnabledBox.Checked,'clock checkbox remains interactive at DPI '+IntToStr(PPI));
      ClickClockCheck(24,True);Check(not SelectedModel.Enabled,'clock checkbox turns off at DPI '+IntToStr(PPI));
    end;
    F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,96,1,1);PPI:=96;ClickClockCheck(24);
    SavedID:=SelectedModel.ID;CancelButton.Click;Check(Live(SavedID)=nil,'cancelling a newly enabled style creates no live instance');
    Check(not ClockTileCheck(24).Checked,'cancel rebuilds the unchecked style card');SavedID:='';
    Clock.SelectInstance(C);Box:=ClockTileCheck(26);SendMessageW(Box.Handle,WM_KEYDOWN,VK_SPACE,0);SendMessageW(Box.Handle,WM_KEYUP,VK_SPACE,0);Application.ProcessMessages;
    Check((SelectedModel.TemplateIndex=26)and SelectedModel.Enabled and ClockEnabledBox.Checked,'Space on an unselected style toggles once and selects its right configuration');CancelButton.Click;
    Clock.SelectInstance(C);ClickClockCheck(25,True);
    Check((SelectedModel.TemplateIndex=25)and SelectedModel.Enabled and ClockEnabledBox.Checked,'first real mouse click on an unselected checkbox selects and enables that instance');
    SavedID:=SelectedModel.ID;SelectedModel.X:=20000;SelectedModel.Y:=20000;SaveButton.Click;
    Saved:=Live(SavedID);Check((Saved<>nil)and Saved.Enabled,'Save commits the enabled state to the live model');
    M:=DiskModel(SavedID);try Check((M<>nil)and M.Enabled,'enabled checkbox state survives JSON reload');finally M.Free;end;
    Window:=Services.Clocks.WindowFor(Saved);Check(Window<>0,'Save attaches only the offscreen test clock through the real desktop renderer');
    Check((GetParent(Window)=FixtureHost)and TestDesktopWidgetsMatch,'every committed test widget belongs to the hidden fixture host');
    F.Free;F:=nil;OpenForm;F.SelectClock(Saved);ClockTabs.ItemIndex:=2;Application.ProcessMessages;
    Check(ClockTileCheck(25).Checked and ClockEnabledBox.Checked,'reopening settings restores checked card and sidebar');
    Box:=ClockTileCheck(25);SendMessageW(Box.Handle,BM_CLICK,0,0);CancelButton.Click;Application.ProcessMessages;
    Check(ClockTileCheck(25).Checked,'cancel safely supersedes a pending checkbox grid refresh');
    Box:=ClockTileCheck(25);SendMessageW(Box.Handle,BM_CLICK,0,0);F.Free;F:=nil;OpenForm;F.SelectClock(Saved);Application.ProcessMessages;
    Check(ClockTileCheck(25).Checked,'closing with a queued refresh discards the draft without a stale callback');
    ClickClockCheck(25);CancelButton.Click;Clock.SelectInstance(Saved);
    Check(Saved.Enabled and ClockTileCheck(25).Checked,'cancel disabling preserves the saved enabled instance');
    CopyButton.Click;Application.ProcessMessages;DuplicateID:=SelectedModel.ID;TagValue:=1000+Instances.ItemIndex;
    ClickClockCheck(TagValue);Check(not SelectedModel.Enabled and Saved.Enabled,'duplicate checkbox changes only its own instance');
    ClockTabs.ItemIndex:=2;Application.ProcessMessages;ClickClockCheck(TagValue);
    Check(SelectedModel.Enabled and Saved.Enabled,'same-style instances can both be enabled independently');
    SelectedModel.X:=20200;SelectedModel.Y:=20000;SaveButton.Click;
    Check((Live(DuplicateID)<>nil)and Live(DuplicateID).Enabled and Live(SavedID).Enabled,'Save preserves two independently enabled instances of one style');
    for K:=1 to 3 do begin Services.Clocks.Refresh;Check(TestDesktopWidgetsMatch and(TestDesktopWidgetCount=2),'exactly two enabled IDs have exactly two isolated windows after Refresh '+IntToStr(K));end;
  finally
    if SavedID<>''then begin M:=Live(SavedID);if M<>nil then M.Enabled:=False;end;
    if DuplicateID<>''then begin M:=Live(DuplicateID);if M<>nil then M.Enabled:=False;end;
    Services.Clocks.Refresh;Services.Clocks.Save;Clock.CancelChanges;F.SelectClock(C);
  end;
end;
procedure SessionRegressions;
var AID,TID:string;Loaded,M:TClockInstance;Start:QWord;
begin
  AID:=C.ID;TID:=TimerModel.ID;F.SelectClock(C);NameEdit.Text:='draft survives repeat';Clock.SelectInstance(C);
  Check(NameEdit.Text='draft survives repeat','clicking selected style again preserves unsaved fields');
  Clock.SelectInstance(D);Clock.SelectInstance(C);
  Check(NameEdit.Text='draft survives repeat','switching instances preserves the per-instance draft');
  Check(C.Name='first','switching instances never modifies the live collection');
  Services.Clocks.Save;Loaded:=DiskModel(AID);try Check((Loaded<>nil)and(Loaded.Name='first'),'runtime save cannot persist another instance draft');finally Loaded.Free;end;
  CancelButton.Click;Clock.SelectInstance(C);Check(NameEdit.Text='first','cancel restores saved fields rather than the switch draft');
  F.SelectClock(TimerModel);DeleteButton.Click;Check(Live(TID)=TimerModel,'deleting a draft never removes the live timer');CancelButton.Click;
  M:=Live(TID);Check((M<>nil)and(M.Elapsed=93000),'cancel deleted paused stopwatch preserves its 93000ms elapsed');
  Clock.SelectInstance(C);NameEdit.Text:='must not follow timer action';Clock.SelectInstance(TimerModel);
  TimerModel.AccumulatedMS:=125000;
  TimerButton:=TButton(Owned(Clock,TButton,'开始'));Check(TimerButton<>nil,'timer has a real start action');TimerButton.Click;
  Check(TimerModel.Running,'start action controls the actual timer');
  Check(TimerModel.Elapsed>=125000,'timer action preserves elapsed time changed externally after the draft opened');
  Loaded:=DiskModel(AID);try Check((Loaded<>nil)and(Loaded.Name='first'),'starting timer does not commit unrelated draft fields');finally Loaded.Free;end;
  CancelButton.Click;Check(TimerModel.Running,'cancel configuration preserves explicitly started timer');TimerModel.ToggleTimer;
  TimerModel.AccumulatedMS:=93000;Services.Clocks.Save;
  Clock.SelectInstance(C);ClockEnabledBox.Checked:=True;Application.ProcessMessages;Check(AdjustButton.Enabled,'layout entry becomes available after explicitly enabling the working clock');NameEdit.Text:='must not follow adjust';CancelledAdjustment;
  Check(C.Name='first','adjust action does not copy configuration draft to live model');
  Services.Clocks.Save;Loaded:=DiskModel(AID);try Check((Loaded<>nil)and(Loaded.Name='first'),'position save cannot persist a configuration draft');finally Loaded.Free;end;
  CancelButton.Click;Clock.SelectInstance(C);Check(NameEdit.Text='first','adjusting position does not reset the cancellation baseline');C.Enabled:=False;Services.Clocks.Refresh;
  Clock.SelectInstance(TimerModel);NameEdit.Text:='timer appearance saved';TimerModel.ToggleTimer;Start:=TimerModel.StartedAt;
  SaveButton.Click;M:=Live(TID);Check(M.Running and(M.StartedAt=Start),'saving appearance preserves desktop timer runtime updates');M.ToggleTimer;
  Clock.SelectInstance(C);C.X:=20037;C.Y:=20061;NameEdit.Text:='saved with moved position';SaveButton.Click;
  Check((C.X=20037)and(C.Y=20061),'saving appearance preserves independently moved live position');
  Clock.SelectInstance(C);NameEdit.Text:='unsaved close draft';Clock.SelectInstance(D);F.Close;
  Loaded:=DiskModel(AID);try Check((Loaded<>nil)and(Loaded.Name='saved with moved position'),'window Close discards pending configuration');finally Loaded.Free;end;
  F.Free;F:=nil;OpenForm;F.SelectClock(C);Check(NameEdit.Text='saved with moved position','reopening after Close loads the committed value');
  NameEdit.Text:='explicit save';SaveButton.Click;SaveButton.Click;Check(C.Name='explicit save','repeated save applies the requested committed state');
  Before:=StateText('widgets');F.Close;Check(StateText('widgets')=Before,'closing after save does not change saved configuration');
  F.SelectClock(C);OldCount:=Services.Clocks.Collection.Count;CopyButton.Click;DuplicateModel:=SelectedModel;DuplicateID:=DuplicateModel.ID;
  Check((Instances.Items.Count=OldCount+1)and(DuplicateModel.TemplateIndex=C.TemplateIndex)and(DuplicateID<>C.ID),'duplicate creates an independent working instance');
  Check(Services.Clocks.Collection.Count=OldCount,'duplicate remains a draft until save');DeleteButton.Click;SaveButton.Click;
  Check((Services.Clocks.Collection.Count=OldCount)and(Live(DuplicateID)=nil),'deleting duplicate then saving preserves originals');
  CopyButton.Click;DuplicateModel:=SelectedModel;DuplicateID:=DuplicateModel.ID;DuplicateModel.Enabled:=False;
  SaveButton.Click;Check((Live(DuplicateID)<>nil)and(Services.Clocks.Collection.Count=OldCount+1),'explicit save persists a same-style second instance');
  Clock.SelectInstance(Live(DuplicateID));DeleteButton.Click;CancelButton.Click;
  Check(Live(DuplicateID)<>nil,'cancel deletion preserves an already saved independent instance');
end;
procedure CursorSameThemeRegression;
var K,SavedX,SavedY,ExpectedX,ExpectedY:Integer;Tile:TControl;
begin
  SelectCursorRole(0);Services.Cursors.GetHotspot(0,SavedX,SavedY);
  try
    ExpectedX:=(SavedX+5)mod 40;ExpectedY:=(SavedY+7)mod 40;HotX.Value:=ExpectedX;HotY.Value:=ExpectedY;
    for K:=0 to CursorGrid.ControlCount-1 do begin Tile:=CursorGrid.Controls[K];
      if(Tile is TV16Card)and(Tile.Tag=Services.Cursors.Selected)then begin TV16Card(Tile).OnClick(Tile);Break;end;
    end;
    Services.Cursors.GetHotspot(0,X,Y);
    Check((X=ExpectedX)and(Y=ExpectedY),'clicking selected cursor theme again preserves custom hotspots');
  finally HotX.Value:=SavedX;HotY.Value:=SavedY;CancelButton.Click;end;
end;
function CursorEnabledBox:TCheckBox;
var K:Integer;O:TComponent;
begin
  Result:=nil;for K:=0 to Cursor.ComponentCount-1 do begin O:=Cursor.Components[K];
    if(O is TCheckBox)and(TCheckBox(O).Caption='')and(TCheckBox(O).Parent is TV16Card)then
      if Heading(TCheckBox(O).Parent)=UTF8String('鼠标设置')then Exit(TCheckBox(O));
  end;
end;
procedure CursorApplicationDraftRegression;
var EnabledBox,AnimatedBox:TCheckBox;Size:TSpinEdit;K,Panda,Original,SelectedIndex,SelectedCount:Integer;SavedState:string;Theme:TV16Card;
begin
  EnabledBox:=CursorEnabledBox;Check(EnabledBox<>nil,'cursor activation has a real checkbox in its settings card');
  CancelButton.Click;Original:=Services.Cursors.Selected;SavedState:=StateText('cursor');
  Check(not EnabledBox.Checked and not Services.Cursors.Enabled,'fresh cursor selection starts disabled without applying a system scheme');
  SelectCursorRole(3);Check(not EnabledBox.Checked,'browsing cursor roles does not enable the scheme');
  TButton(Owned(Cursor,TButton,'换背景')).Click;Check(not EnabledBox.Checked,'changing preview background does not enable the scheme');
  Panda:=-1;for K:=0 to Services.Cursors.Count-1 do if Services.Cursors.Theme(K).Name=UTF8String('熊猫国宝')then Panda:=K;
  Check(Panda>=0,'panda theme from the reported user flow exists');Theme:=nil;
  for K:=0 to CursorGrid.ControlCount-1 do if(CursorGrid.Controls[K]is TV16Card)and(CursorGrid.Controls[K].Tag=Panda)then Theme:=TV16Card(CursorGrid.Controls[K]);
  Check(Theme<>nil,'panda is selected through its actual visible theme card');Theme.OnClick(Theme);
  Check((Services.Cursors.Selected=Panda)and EnabledBox.Checked,'choosing panda explicitly arms application on Save');
  Check(not Services.Cursors.Enabled and(StateText('cursor')=SavedState),'theme selection stays an uncommitted draft with no system Apply');
  CancelButton.Click;Check((Services.Cursors.Selected=Original)and not EnabledBox.Checked and not Services.Cursors.Enabled,'cancel restores the previous selected theme and disabled state');
  SelectedIndex:=-1;SelectedCount:=0;
  for K:=0 to CursorGrid.ControlCount-1 do if(CursorGrid.Controls[K]is TV16Card)and TV16Card(CursorGrid.Controls[K]).Selected then begin
    SelectedIndex:=CursorGrid.Controls[K].Tag;Inc(SelectedCount);
  end;
  Check((SelectedCount=1)and(SelectedIndex=Original),'cancel restores the original highlighted theme card');
  Size:=nil;AnimatedBox:=nil;
  for K:=0 to Cursor.ComponentCount-1 do begin
    if(Cursor.Components[K]is TSpinEdit)and(TSpinEdit(Cursor.Components[K]).MinValue=75)and(TSpinEdit(Cursor.Components[K]).MaxValue=150)then Size:=TSpinEdit(Cursor.Components[K]);
    if(Cursor.Components[K]is TCheckBox)and(TCheckBox(Cursor.Components[K]).Caption=UTF8String('等待动画'))then AnimatedBox:=TCheckBox(Cursor.Components[K]);
  end;
  Check((Size<>nil)and(AnimatedBox<>nil),'cursor size and animation use real editable controls');
  Size.Value:=125;Check(EnabledBox.Checked and not Services.Cursors.Enabled,'editing size arms a draft without applying it');CancelButton.Click;
  AnimatedBox.Checked:=not AnimatedBox.Checked;Check(EnabledBox.Checked and not Services.Cursors.Enabled,'editing animation arms a draft without applying it');CancelButton.Click;
  SelectCursorRole(0);HotX.Value:=(HotX.Value+1)mod 40;
  Check(EnabledBox.Checked and not Services.Cursors.Enabled,'editing a hotspot arms a draft without applying it');CancelButton.Click;
  Theme.OnClick(Theme);TButton(Owned(Cursor,TButton,'恢复默认')).Click;
  Check(not EnabledBox.Checked and not Services.Cursors.Enabled,'restore default explicitly disarms the pending application');CancelButton.Click;
  Check(StateText('cursor')=SavedState,'all cancelled cursor actions leave the saved configuration untouched');
end;
procedure ShareLayoutRegression;
var Share:TSharePage;URL:TEdit;CopyURL:TButton;Listen:TComboBox;K:Integer;Frame,Status,SettingsCard:TWinControl;
  Scroll:TV16ScrollBox;QRCode:TPaintBox;Badge:TControl;Upload,Chat:TCheckBox;UploadLabel,ChatLabel,QRHint:TLabel;
begin
  F.SelectToolPage(5);Share:=TSharePage(Owned(F,TSharePage));
  Check(Share<>nil,'share page remains a real native pane');
  Check((Share.FindComponent('ShareAccessURL')is TEdit)and(Share.FindComponent('ShareCopyAddress')is TButton)and
    (Share.FindComponent('ShareApplyAddress')=nil)and(Share.FindComponent('ShareListenAddress')is TComboBox)and
    (Share.FindComponent('ShareServiceStatus')is TV16Card)and(Share.FindComponent('ShareSettingsCard')is TV16Card),
    'share editing controls and both compact cards retain stable native component names');
  URL:=TEdit(Share.FindComponent('ShareAccessURL'));CopyURL:=TButton(Share.FindComponent('ShareCopyAddress'));
  Listen:=TComboBox(Share.FindComponent('ShareListenAddress'));
  Status:=TWinControl(Share.FindComponent('ShareServiceStatus'));SettingsCard:=TWinControl(Share.FindComponent('ShareSettingsCard'));Frame:=URL.Parent;
  Check(URL.Visible and CopyURL.Visible and not URL.ReadOnly and Assigned(URL.OnChange)and Assigned(URL.OnKeyDown)and
    Assigned(CopyURL.OnClick),'editable share URL retains Enter submission and sole real Copy action');
  Check((Frame.Parent=Status)and(Listen.Parent=Status)and(Listen.Style=csDropDownList),'service status contains both the editable URL and native listen-address selector');
  Check((Abs(SettingsCard.Height-MulDiv(166,PPI,96))<=1)and(Abs(Status.Top-MulDiv(174,PPI,96))<=1)and
    (Abs(Status.Height-MulDiv(229,PPI,96))<=1),'two compact share cards retain 166 plus gap 8 plus 229 geometry at '+IntToStr(PPI));
  Check((Abs(Frame.Left-MulDiv(13,PPI,96))<=1)and(Abs(Frame.Top-MulDiv(137,PPI,96))<=1)and
    (Abs(Frame.Width-MulDiv(354,PPI,96))<=1),'editable root address has a separate full-width left column at '+IntToStr(PPI));
  Check((Abs(CopyURL.Left-MulDiv(295,PPI,96))<=1)and(Abs(CopyURL.Top-MulDiv(180,PPI,96))<=1)and
    (Frame.Top+Frame.Height<CopyURL.Top),'only Copy occupies the action row below the URL at '+IntToStr(PPI));
  Check(not Services.Share.Running and CopyURL.Enabled and Listen.Enabled and
    (URL.Text=ShareAccessURL(Services.Share.Config.Address,Services.Share.Config.Port))and(URL.Text=Services.Share.URL),
    'inactive share previews the configured root URL with usable copy, apply and listener controls');
  Check((Share.FindComponent('ShareFixedAddress')=nil)and(URL.Text[Length(URL.Text)]='/'),
    'the removed random/fixed address switch is absent and the preview ends at service root');
  Check(Share.FindComponent('ShareQRCode')is TPaintBox,'the service status shows an actual inline QR instead of a scan button');
  QRCode:=TPaintBox(Share.FindComponent('ShareQRCode'));Badge:=TControl(Share.FindComponent('ShareStatusBadge'));
  QRHint:=TLabel(Share.FindComponent('ShareQRHint'));
  Check((QRHint<>nil)and(Abs(QRHint.Top-MulDiv(196,PPI,96))<=1),'inline QR caption keeps its closer position at '+IntToStr(PPI));
  Check((QRCode.Parent=Status)and QRCode.Visible and Assigned(QRCode.OnPaint)and Assigned(QRCode.OnClick)and
    (Abs(QRCode.Left-MulDiv(388,PPI,96))<=1)and(Abs(QRCode.Top-MulDiv(40,PPI,96))<=1)and
    (Abs(QRCode.Width-MulDiv(154,PPI,96))<=1)and(QRCode.Width=QRCode.Height),
    'inline QR keeps an actual square paint surface and explicit enlarge action at '+IntToStr(PPI));
  Check((Badge<>nil)and(Badge.Parent=Status)and(Badge.Top+Badge.Height<QRCode.Top)and
    (QRCode.Left>CopyURL.Left+CopyURL.Width)and(QRCode.Left+QRCode.Width<=Status.ClientWidth),
    'simple status badge and inline QR never overlap address actions at '+IntToStr(PPI));
  Upload:=TCheckBox(Share.FindComponent('ShareUploadAllowed'));Chat:=TCheckBox(Share.FindComponent('ShareChatEnabled'));
  UploadLabel:=TLabel(Share.FindComponent('ShareUploadLabel'));ChatLabel:=TLabel(Share.FindComponent('ShareChatLabel'));
  Check((Upload<>nil)and(Chat<>nil)and(UploadLabel<>nil)and(ChatLabel<>nil)and
    (Upload.Parent=UploadLabel.Parent)and(Chat.Parent=ChatLabel.Parent)and(Upload.Parent<>Chat.Parent),
    'upload and chat use separate switch panels with their clickable labels');
  Check((Upload.Parent.Top=Chat.Parent.Top)and(Upload.Parent.Height=Chat.Parent.Height)and
    (Abs(Upload.Parent.Top-MulDiv(105,PPI,96))<=1)and(Abs(Upload.Parent.Height-MulDiv(46,PPI,96))<=1)and
    (Upload.Parent.Left+Upload.Parent.Width<Chat.Parent.Left)and(UploadLabel.Left+UploadLabel.Width<Upload.Left)and
    (ChatLabel.Left+ChatLabel.Width<Chat.Left),'permission switches form one aligned nonoverlapping row at '+IntToStr(PPI));
  Scroll:=nil;for K:=0 to Share.ComponentCount-1 do if Share.Components[K]is TV16ScrollBox then Scroll:=TV16ScrollBox(Share.Components[K]);
  Check((Scroll<>nil)and(Scroll.BottomPadding=6),'compact page uses only the necessary six-pixel bottom spacing');
  Application.ProcessMessages;Scroll.RefreshScrollMetrics;
  Check((Scroll.VertScrollBar.Position=0)and(Status.Top+Status.Height<=Scroll.ClientHeight)and
    (Scroll.VertScrollBar.Range<=Scroll.VertScrollBar.Page),
    'both share cards are completely visible without an unnecessary scrollbar at '+IntToStr(PPI));
end;
procedure NavigationDPIRegression;
var K,H:Integer;R:TRect;
begin
  for K:=0 to Nav.Items.Count-1 do begin
    H:=32;if K in[0,2,6]then Inc(H,23);if K=9 then Inc(H,16);
    R:=Nav.ItemRect(K);
    Check(Abs((R.Bottom-R.Top)-MulDiv(H,PPI,96))<=1,'native navigation row '+IntToStr(K)+' scales without text overlap at '+IntToStr(PPI));
  end;
end;
procedure PageSurfaceRegression;
var R:TRect;
begin
  Windows.GetClientRect(Pages.Handle,R);Bitmap.SetSize(R.Right,R.Bottom);
  Bitmap.Canvas.Brush.Color:=clFuchsia;Bitmap.Canvas.FillRect(R);
  SendMessageW(Pages.Handle,WM_PRINTCLIENT,WPARAM(Bitmap.Canvas.Handle),PRF_CLIENT);
  Check((Bitmap.Canvas.Pixels[R.Right-2,R.Bottom div 2]=V16Background)and(Bitmap.Canvas.Pixels[R.Right div 2,R.Bottom-2]=V16Background),'full native page surface has no gray right/bottom gutter at '+IntToStr(PPI));
  F.SelectToolPage(7);Application.ProcessMessages;
  Bitmap.SetSize(Clock.ClientWidth,Clock.ClientHeight);
  Bitmap.Canvas.Brush.Color:=clFuchsia;Bitmap.Canvas.FillRect(Clock.ClientRect);
  SendMessageW(Clock.Handle,WM_PRINTCLIENT,WPARAM(Bitmap.Canvas.Handle),PRF_CLIENT or PRF_ERASEBKGND);
  Check(Bitmap.Canvas.Pixels[MulDiv(200,PPI,96),MulDiv(42,PPI,96)]=V16Background,
    'clock enabled-count row matches the workspace background under native themes at '+IntToStr(PPI));
  Bitmap.SetSize(Nav.Parent.ClientWidth,Nav.Parent.ClientHeight);
  Bitmap.Canvas.Brush.Color:=clFuchsia;Bitmap.Canvas.FillRect(Nav.Parent.ClientRect);
  SendMessageW(Nav.Parent.Handle,WM_PRINTCLIENT,WPARAM(Bitmap.Canvas.Handle),PRF_CLIENT or PRF_ERASEBKGND);
  Check(Bitmap.Canvas.Pixels[MulDiv(20,PPI,96),Bitmap.Height-MulDiv(18,PPI,96)]=V16Sidebar,
    'sidebar bottom matches its navigation background at '+IntToStr(PPI));
end;
function SystemCursorSignature:QWord;
var K,I:Integer;Info:TIconInfo;BI:TBitmapInfo;B:Windows.BITMAP;DC:HDC;Data:array of Byte;H:HCURSOR;
  procedure Mix(Value:Byte);
  begin Result:=(Result xor Value)*QWord(1099511628211);end;
  procedure Pixels(Handle:HBITMAP);
  var N,J:Integer;
  begin
    if Handle=0 then begin Mix(0);Exit;end;
    FillChar(B,SizeOf(B),0);if GetObject(Handle,SizeOf(B),@B)=0 then RaiseLastOSError;
    N:=B.bmWidth*Abs(B.bmHeight)*4;SetLength(Data,N);if N=0 then Exit;FillChar(Data[0],N,0);
    FillChar(BI,SizeOf(BI),0);BI.bmiHeader.biSize:=SizeOf(BI.bmiHeader);BI.bmiHeader.biWidth:=B.bmWidth;
    BI.bmiHeader.biHeight:=-Abs(B.bmHeight);BI.bmiHeader.biPlanes:=1;BI.bmiHeader.biBitCount:=32;
    if GetDIBits(DC,Handle,0,Abs(B.bmHeight),@Data[0],BI,DIB_RGB_COLORS)=0 then RaiseLastOSError;
    for J:=0 to N-1 do Mix(Data[J]);
  end;
begin
  Result:=QWord(14695981039346656037);DC:=CreateCompatibleDC(0);
  try for K:=0 to 16 do begin
    H:=LoadCursorW(0,MAKEINTRESOURCEW(SystemCursorIDs[K]));if not GetIconInfo(H,Info)then RaiseLastOSError;
    try for I:=0 to 3 do begin Mix((Info.xHotspot shr(I*8))and $ff);Mix((Info.yHotspot shr(I*8))and $ff);end;
      Pixels(Info.hbmColor);Pixels(Info.hbmMask);
    finally if Info.hbmColor<>0 then DeleteObject(Info.hbmColor);if Info.hbmMask<>0 then DeleteObject(Info.hbmMask);end;
  end;finally DeleteDC(DC);end;
end;
procedure GlobalCursorRegression;
var Original,Applied:QWord;
begin
  Original:=SystemCursorSignature;
  try
    Services.Cursors.Animated:=False;Services.Cursors.Apply;
    Applied:=SystemCursorSignature;Check(Services.Cursors.Enabled,'controlled global cursor test starts with a truly enabled scheme');
    F.Free;F:=nil;OpenForm;F.SelectToolPage(6);TButton(Owned(Cursor,TButton,'恢复默认')).Click;
    Check(Services.Cursors.Enabled,'restore-default remains a draft until explicit save');
    Check(SystemCursorSignature=Applied,'restore-default does not immediately replace any of the 17 system cursor images');
    CancelButton.Click;
    Check(Services.Cursors.Enabled,'cancel restoration keeps the enabled scheme enabled');
    Check(SystemCursorSignature=Applied,'cancel restoration preserves all 17 actual cursor images and hotspots');
  finally Services.Cursors.Restore;end;
  Check(SystemCursorSignature=Original,'finally restores all 17 original system cursor images and hotspots');
end;

begin
  Application.Initialize;HideTestApplicationWindow;OldBase:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  Base:=ExpandFileName('lib\tests\v16-settings-parity-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
  FixtureHost:=InitializeTestDesktopServices(FindCmdLineSwitch('global-cursor')or(ParamStr(1)='--global-cursor'));
  Driver:=TDriver.Create;Bitmap:=TBitmap.Create;F:=nil;
  try
    try
      Check(not IsPortableMode,'test configuration is isolated from portable user data');
      C:=Services.Clocks.Collection.Add(12);C.Name:='first';C.Enabled:=False;C.X:=20000;C.Y:=20000;
      D:=Services.Clocks.Collection.Add(20);D.Name:='second';D.Enabled:=False;D.X:=20000;D.Y:=20000;
      TimerModel:=Services.Clocks.Collection.Add(14);TimerModel.Name:='paused timer';TimerModel.Enabled:=False;TimerModel.AccumulatedMS:=93000;TimerModel.X:=20000;TimerModel.Y:=20000;
      Services.Clocks.Save;OpenForm;
      Check((Nav<>nil)and(Nav.Items.Count=10)and(Pages.PageCount=9),'ten navigation destinations share nine native panes');
      Check((F.ClientWidth=720)and(F.ClientHeight=540),'720x540 logical native window');
      Check(Assigned(ClockTabs)and Assigned(Instances)and Assigned(Grid)and Assigned(ConfigGrid)and Assigned(NameEdit),'real clock editor, segmented filter and per-instance controls exist');
      for I:=0 to 9 do begin F.SelectToolPage(I);Check((Nav.ItemIndex=I)and((I<2)or(Pages.ActivePageIndex=I-1)),'navigation '+IntToStr(I));end;
      for J:=0 to 2 do begin
        PPI:=96+J*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);
        Check((Abs(F.ClientWidth-MulDiv(720,PPI,96))<=1)and(Abs(F.ClientHeight-MulDiv(540,PPI,96))<=1),'window scales to '+IntToStr(PPI));
        NavigationDPIRegression;
        PageSurfaceRegression;
        F.SelectClock(C);ClockLayoutEntryRegression;ClockTabs.ItemIndex:=4;CheckClockGrid('work filter '+IntToStr(PPI));CheckConfiguration(C,'work '+IntToStr(PPI));
        ClockTabs.ItemIndex:=2;CheckClockGrid('round filter '+IntToStr(PPI));Draft:=TClockInstance.Create(24);
        try CheckConfiguration(Draft,'round '+IntToStr(PPI));finally Clock.SelectInstance(C);Draft.Free;end;
        ClockTabs.ItemIndex:=1;CheckClockGrid('mixed filter '+IntToStr(PPI));CheckConfiguration(D,'world '+IntToStr(PPI));
        Check(SaveButton.Top+SaveButton.Height<=F.ClientHeight,'save button remains inside window at '+IntToStr(PPI));
        ShareLayoutRegression;
        WorkFieldsRegression;
      end;
      F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,96,1,1);PPI:=96;F.SelectClock(C);
      Before:=StateText('widgets');NameEdit.Text:='preview only';ClockPreview.OnPaint(ClockPreview);
      Check((C.Name='first')and(StateText('widgets')=Before),'painting preview changes neither live model nor disk');CancelButton.Click;
      ClockCheckboxRegression;
      SessionRegressions;
      F.SelectToolPage(6);Check(Assigned(Roles)and Assigned(HotX)and Assigned(HotY),'all 17 cursor states retain real editable hotspot controls');
      Check((Services.Cursors.Count=25)and(Services.Cursors.Theme(0).Name='爱坤'),'25 cursor themes place Aikun first');
      SelectCursorRole(0);OldInk:=CursorInkWidth;Check(OldInk>15,'cursor picture has visible pixels in native offscreen paint');
      for J:=1 to 2 do begin
        PPI:=96+J*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);X:=CursorInkWidth;
        Check(Abs(X*96-OldInk*PPI)<=4*PPI,Format('actual cursor image scales proportionally at %d (96px ink=%d, actual=%d)',[PPI,OldInk,X]));
        CursorTabs.ItemIndex:=1;CursorTabs.ItemIndex:=0;
        Check((CursorGrid.ControlCount>0)and(Abs(CursorGrid.Controls[0].Width-MulDiv(111,PPI,96))<=1),'rebuilt cursor tile follows 111px reference width at '+IntToStr(PPI));
      end;
      F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,96,1,1);PPI:=96;
      CursorApplicationDraftRegression;
      CursorSameThemeRegression;
      for I:=0 to 16 do begin SelectCursorRole(I);Services.Cursors.GetHotspot(I,X,Y);
        Check((HotX.Value=X)and(HotY.Value=Y),'cursor role '+IntToStr(I)+' loads its hotspot');OldX:=X;OldY:=Y;
        HotX.Value:=(X+1)mod 40;HotY.Value:=(Y+2)mod 40;Services.Cursors.GetHotspot(I,X,Y);
        Check((X=HotX.Value)and(Y=HotY.Value),'cursor role '+IntToStr(I)+' edits the selected hotspot');HotX.Value:=OldX;HotY.Value:=OldY;
      end;
      Before:=StateText('cursor');TButton(Owned(Cursor,TButton,'恢复默认')).Click;
      Check(not Services.Cursors.Enabled,'restore-default draft does not apply a system cursor scheme');CancelButton.Click;
      Check(StateText('cursor')=Before,'cancel cursor restoration does not write the system-scheme configuration');
      Check(not Services.Cursors.Enabled,'ordinary UI regression never applies global cursors');
      F.SelectToolPage(7);for I:=14 to 19 do begin Draft:=TClockInstance.Create(I);
        try Clock.SelectInstance(Draft);Check(AdjustButton.Visible,'timer '+IntToStr(I)+' keeps an adjust-position action');
          Check((AdjustButton.Parent=Clock)and(AdjustButton.Left+AdjustButton.Width<ConfigGrid.Left),'timer adjustment stays outside the preview and start/reset controls');
        finally Clock.SelectInstance(C);Draft.Free;end;
      end;
      if FindCmdLineSwitch('global-cursor')or(ParamStr(1)='--global-cursor')then GlobalCursorRegression;
      WriteLn('PASS ',Checks,' V16 settings, reference DPI and session checks');
    except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
  finally F.Free;Bitmap.Free;Driver.Free;StopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(OldBase));end;
end.
