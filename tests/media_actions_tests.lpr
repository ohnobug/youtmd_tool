program MediaActionsTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Math,Types,Windows,Graphics,Controls,StdCtrls,ComCtrls,Menus,CommCtrl,
 RecordingListForm,RecordingLibrary,ToolsConfig,AppConfig,TestWindowIsolation,V16Scrollbars;
type
 TMediaFixture=class(TRecordingListForm)
 public Confirmed,RecycleFails:Boolean;ConfirmCalls,RecycleCalls,OpenCalls,PropertyCalls,Errors,GIFCalls:Integer;
  Requested,Recycled,Opened,FailureText,Trash,AllowedRoot:string;
 protected function ConfirmDelete(const Path:string):Boolean;override;
  function RecycleFile(const Path:string;out Error:string):Boolean;override;
  function LaunchFile(const Path:string;Properties:Boolean;out Error:string):Boolean;override;
  procedure ShowActionError(const Error:string);override;
  procedure ConvertToGIF(const Path:string);override;
 end;
var F:TMediaFixture;List:TListView;OpenItem,DeleteItem,PropertiesItem,GIFItem:TMenuItem;Search:TEdit;
 Base,Previous,ShotA,ShotB,MovieA,MovieB,Neighbor:string;Config:TDesktopToolsConfig;I,J,PPI,Checks,Before,Rows,Total:Integer;
 P:TPoint;R,Overlap,Bar,Track,Thumb:TRect;Handled:Boolean;Key:Word;Hook:HHOOK;Kind:TMediaKind;L:TRecordingLibrary;Skin:TV16NativeScrollbar;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create(S);WriteLn('PASS ',S);Flush(Output);end;
function NoActivate(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if Code=HCBT_ACTIVATE then Exit(1);Result:=CallNextHookEx(Hook,Code,WP,LP);end;
function TMediaFixture.ConfirmDelete(const Path:string):Boolean;
begin Inc(ConfirmCalls);Requested:=Path;Result:=Confirmed;end;
function TMediaFixture.RecycleFile(const Path:string;out Error:string):Boolean;
begin
 Inc(RecycleCalls);Recycled:=Path;Error:='';if RecycleFails then begin Error:='synthetic recycle failure';Exit(False);end;
 if not SameText(Copy(ExpandFileName(Path),1,Length(AllowedRoot)),AllowedRoot)then raise Exception.Create('Fixture target escaped its root');
 Result:=RenameFile(Path,IncludeTrailingPathDelimiter(Trash)+ExtractFileName(Path));if not Result then Error:='fixture move failed';
end;
function TMediaFixture.LaunchFile(const Path:string;Properties:Boolean;out Error:string):Boolean;
begin if Properties then Inc(PropertyCalls)else Inc(OpenCalls);Opened:=Path;Error:='';Result:=True;end;
procedure TMediaFixture.ShowActionError(const Error:string);begin Inc(Errors);FailureText:=Error;end;
procedure TMediaFixture.ConvertToGIF(const Path:string);begin Inc(GIFCalls);Opened:=Path;end;
procedure CreateMedia(const Path:string);
var S:TFileStream;Data:array[0..31]of Byte;
begin FillChar(Data,SizeOf(Data),123);S:=TFileStream.Create(Path,fmCreate);try S.WriteBuffer(Data,SizeOf(Data));finally S.Free;end;F.AddCompleted(Path,125000,640,480);end;
function IndexHas(const Path:string):Boolean;
var Index:TRecordingLibrary;K:Integer;
begin Result:=False;Index:=TRecordingLibrary.Create(ConfigFileName);try for K:=0 to Index.Count-1 do if SameText(Index[K].FileName,Path)then Exit(True);finally Index.Free;end;end;
function RowFor(const Path:string):TListItem;
var K:Integer;
begin Result:=nil;for K:=0 to List.Items.Count-1 do if SameText(TRecordingEntry(List.Items[K].Data).FileName,Path)then Exit(List.Items[K]);end;
function ActionPoint(Item:TListItem):TPoint;
var K,X:Integer;Bounds:TRect;
begin X:=0;for K:=0 to List.Columns.Count-2 do Inc(X,SendMessageW(List.Handle,LVM_GETCOLUMNWIDTH,K,0));Bounds:=Item.DisplayRect(drBounds);Result:=Types.Point(X+List.Columns[List.Columns.Count-1].Width div 2,(Bounds.Top+Bounds.Bottom)div 2);end;
procedure ContextOn(Item:TListItem);
var Position:TPoint;Bounds:TRect;
begin Bounds:=Item.DisplayRect(drBounds);Position:=Types.Point(20,(Bounds.Top+Bounds.Bottom)div 2);Handled:=False;List.OnContextPopup(List,Position,Handled);end;
procedure ClickDelete(Item:TListItem);
var Position:TPoint;
begin Position:=ActionPoint(Item);SendMessageW(List.Handle,WM_LBUTTONDOWN,MK_LBUTTON,LPARAM((Position.X and $FFFF)or(Position.Y shl 16)));SendMessageW(List.Handle,WM_LBUTTONUP,0,LPARAM((Position.X and $FFFF)or(Position.Y shl 16)));end;
begin
 try
  Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\media-actions\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;Hook:=SetWindowsHookExW(WH_CBT,@NoActivate,0,GetCurrentThreadID);if Hook=0 then RaiseLastOSError;F:=nil;
  try
   Config:=LoadToolsConfig;Config.ScreenshotDir:=Base+'\files';Config.RecordDir:=Config.ScreenshotDir;ForceDirectories(Config.RecordDir);SaveToolsConfig(Config);
   F:=TMediaFixture.CreateList(nil);F.AllowedRoot:=IncludeTrailingPathDelimiter(Base);F.Trash:=Base+'\fixture-recycle';ForceDirectories(F.Trash);F.Position:=poDesigned;F.ShowInTaskbar:=stNever;F.SetBounds(22000,22000,840,520);F.HandleNeeded;
   SetWindowLongPtrW(F.Handle,GWL_EXSTYLE,(GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
   ShotA:=Config.RecordDir+'\截图甲.png';ShotB:=Config.RecordDir+'\截图乙.png';MovieA:=Config.RecordDir+'\录像甲.mp4';MovieB:=Config.RecordDir+'\录像乙.mp4';CreateMedia(ShotA);CreateMedia(ShotB);CreateMedia(MovieA);CreateMedia(MovieB);
   List:=TListView(F.FindComponent('MediaFiles'));OpenItem:=TMenuItem(F.FindComponent('MediaOpen'));DeleteItem:=TMenuItem(F.FindComponent('MediaDelete'));PropertiesItem:=TMenuItem(F.FindComponent('MediaProperties'));
   GIFItem:=TMenuItem(F.FindComponent('MediaConvertGIF'));
   Check((List<>nil)and(OpenItem<>nil)and(DeleteItem<>nil)and(PropertiesItem<>nil),'one native media list exposes actual open/delete/properties actions');
   F.SelectKind(mkScreenshot);F.Reload(Config.RecordDir,'',ShotA);F.Visible:=True;ShowWindow(F.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;HideTestApplicationWindow;GetWindowRect(F.Handle,R);for I:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Overlap,R,Screen.Monitors[I].BoundsRect),'native fixture stays outside monitor '+IntToStr(I));
   Check(not F.KeyPreview and Assigned(List.OnKeyDown),'Delete and Enter are scoped to the list rather than a form/global accelerator');
   begin
    P:=ActionPoint(List.Items[0]);PostMessageW(List.Handle,WM_LBUTTONDOWN,MK_LBUTTON,LPARAM((P.X and $FFFF)or(P.Y shl 16)));PostMessageW(List.Handle,WM_LBUTTONUP,0,LPARAM((P.X and $FFFF)or(P.Y shl 16)));Application.ProcessMessages;
    Check(F.ConfirmCalls=1,'queued native mouse gesture reaches the row delete confirmation');
   end;
   ContextOn(RowFor(ShotB));Check(F.CurrentFile=ShotB,'right click selects the actual clicked row');OpenItem.Click;Check((F.OpenCalls=1)and(F.Opened=ShotB),'Open dispatches the clicked file to the default-app shell abstraction');PropertiesItem.Click;Check((F.PropertyCalls=1)and(F.Opened=ShotB),'Properties dispatches the same clicked file through the native properties abstraction');
   Check((GIFItem<>nil)and not GIFItem.Visible,'screenshot context does not offer video conversion');GIFItem.Click;Check(F.GIFCalls=0,'a hidden stale GIF command cannot convert a screenshot');
   Before:=F.ConfirmCalls;F.Confirmed:=False;Rows:=List.Items.Count;DeleteItem.Click;Check((F.ConfirmCalls=Before+1)and(F.RecycleCalls=0)and(FileExists(ShotB))and IndexHas(ShotB)and(List.Items.Count=Rows),'Cancel leaves file, index and row intact');
   ContextOn(RowFor(ShotA));Before:=F.ConfirmCalls;Handled:=False;List.OnContextPopup(List,Types.Point(20,List.ClientHeight-2),Handled);Check((F.CurrentFile='')and not DeleteItem.Enabled and not OpenItem.Enabled and not PropertiesItem.Enabled,'blank right click clears stale selection and disables file actions');DeleteItem.Click;Check(F.ConfirmCalls=Before,'blank context cannot delete the previous row');
   F.Confirmed:=True;F.RecycleFails:=True;ContextOn(RowFor(ShotB));DeleteItem.Click;Check((F.Errors=1)and(F.FailureText='synthetic recycle failure')and FileExists(ShotB)and IndexHas(ShotB)and(List.Items.Count=Rows),'failed recycling preserves file, index and row and exposes its error');
   F.RecycleFails:=False;F.Confirmed:=False;ContextOn(RowFor(ShotA));Before:=F.ConfirmCalls;Key:=VK_DELETE;List.OnKeyDown(List,Key,[]);Check((Key=0)and(F.ConfirmCalls=Before+1)and FileExists(ShotA),'Delete key uses the same cancellable confirmation');Key:=VK_RETURN;List.OnKeyDown(List,Key,[]);Check((Key=0)and(F.OpenCalls=2),'Enter opens only through the list action handler');
   for J:=0 to 2 do begin
    PPI:=96+J*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);Application.ProcessMessages;HideTestApplicationWindow;
    for Kind:=mkScreenshot to mkRecording do begin
     F.SelectKind(Kind);F.Reload(Config.RecordDir,'','');F.RefreshViewport;Application.ProcessMessages;Total:=0;
     Check(List.Columns.Count=5+Ord(Kind=mkRecording),'screenshots/recordings include their final actions column at '+IntToStr(PPI));
     Check(List.Columns[List.Columns.Count-1].Caption='操作','action header is the last native column');for I:=0 to List.Columns.Count-1 do Inc(Total,SendMessageW(List.Handle,LVM_GETCOLUMNWIDTH,I,0));Windows.GetClientRect(List.Handle,R);
     Check(Abs(Total-(R.Right-R.Left-1))<=1,'all columns fill the actual native client at '+IntToStr(PPI));Check((GetWindowLongPtrW(List.Handle,GWL_STYLE)and WS_HSCROLL)=0,'additional actions never add a horizontal scrollbar');
     Before:=F.ConfirmCalls;ClickDelete(List.Items[0]);Check(F.ConfirmCalls=Before+1,'native row hit-testing and mouse events reach the delete button at '+IntToStr(PPI));
    end;
   end;
   F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,96,1,1);F.SelectKind(mkScreenshot);F.Reload(Config.RecordDir,'',ShotA);Application.ProcessMessages;Rows:=List.Items.Count;Neighbor:=TRecordingEntry(List.Items[1].Data).FileName;F.Confirmed:=True;Before:=F.OpenCalls;ClickDelete(List.Items[0]);
   Check((List.Items.Count=Rows-1)and not FileExists(F.Recycled)and not IndexHas(F.Recycled),'per-row delete removes the real fixture and its single-JSON entry');Check(F.CurrentFile=Neighbor,'successful delete selects the adjacent surviving row');List.OnDblClick(List);Check(F.OpenCalls=Before,'delete mouse sequence cannot accidentally open an image');
   F.SelectKind(mkRecording);F.Reload(Config.RecordDir,MovieB,MovieA);Check(RowFor(MovieB)=nil,'currently recording output is absent from actionable rows');ContextOn(RowFor(MovieA));
   Check(GIFItem.Visible and GIFItem.Enabled,'completed recording context offers the native GIF conversion dialog');GIFItem.Click;Check((F.GIFCalls=1)and(F.Opened=MovieA),'GIF command dispatches exactly the right-clicked completed recording');
   Handled:=False;List.OnContextPopup(List,Types.Point(20,List.ClientHeight-2),Handled);Before:=F.GIFCalls;GIFItem.Click;Check(not GIFItem.Enabled and(F.GIFCalls=Before),'blank recording context cannot convert the previous row');
   ContextOn(RowFor(MovieA));F.Confirmed:=True;DeleteItem.Click;Check(not FileExists(MovieA)and not IndexHas(MovieA),'recording context Delete uses the same real file/index pipeline');
   for I:=0 to 24 do CreateMedia(Config.RecordDir+'\scroll-fixture-'+IntToStr(I)+'.png');
   F.SelectKind(mkScreenshot);F.Reload(Config.RecordDir,'','');F.RefreshViewport;
   SendMessageW(List.Handle,LVM_ENSUREVISIBLE,0,0);Application.ProcessMessages;
   Skin:=TV16NativeScrollbar(GetPropW(List.Handle,'OWC.V16.ScrollSkin'));
   Check((Skin<>nil)and Skin.Geometry(Bar,Track,Thumb),'the actual owner-drawn media list uses the capsule scrollbar');
   GetWindowRect(List.Handle,R);Before:=F.ConfirmCalls;Rows:=List.TopItem.Index;
   SendMessageW(List.Handle,WM_NCLBUTTONDOWN,HTVSCROLL,
     LPARAM(Word(R.Left+(Bar.Left+Bar.Right)div 2))or(LPARAM(Word(R.Top+(Thumb.Top+Thumb.Bottom)div 2))shl 16));
   Check(Skin.Dragging,'media action subclass passes the native thumb press to scrolling');
   // Cross a real Delete cell while the thumb owns capture. Its row handlers
   // must not intercept the move or treat the release as a delete gesture.
   P:=ActionPoint(List.Items[Min(List.Items.Count-1,8)]);
   SendMessageW(List.Handle,WM_MOUSEMOVE,MK_LBUTTON,LPARAM(Word(P.X))or(LPARAM(Word(P.Y))shl 16));
   SendMessageW(List.Handle,WM_LBUTTONUP,0,LPARAM(Word(P.X))or(LPARAM(Word(P.Y))shl 16));
   Check(not Skin.Dragging and(List.TopItem.Index>Rows),'media scrollbar drag moves rows even across the Delete column');
   Check(F.ConfirmCalls=Before,'scrollbar drag and release never invoke deletion');
   Check(TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'all desktop services and application proxy remain isolated');WriteLn('PASS ',Checks,' native media action, confirmation, file/index and DPI checks');
  finally F.Free;UnhookWindowsHookEx(Hook);HideTestApplicationWindow;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
 except on E:Exception do begin WriteLn('FAIL ',E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
