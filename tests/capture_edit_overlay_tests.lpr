program CaptureEditOverlayTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,
 ExtCtrls,Buttons,Menus,FPImage,IntfGraphics,ScreenSelector,ActionShortcuts,CaptureIcons,V16Style,AnnotationCursor;
type
 TCommands=class
  Count:Integer;Action:TCaptureAction;Pixels:QWord;Width,Height:Integer;Sample0,Sample1:TColor;
  procedure Receive(A:TCaptureAction;Image:TBitmap);
 end;
 TMaskSearch=record Owner,Window:HWND;Count:Integer;end;
 PMaskSearch=^TMaskSearch;
var Desktop,Image:TBitmap;Commands:TCommands;Editor,Tools:TForm;Picture:TPaintBox;
 Menu:TPopupMenu;PinItem,ToolsItem:TMenuItem;PinButton:TButton;Pen,TextTool,ColorTool:TSpeedButton;
 EditorWindow,ToolsWindow,MaskWindow:HWND;Baseline,Checks,I,J:Integer;Key:Word;
 SourceHash,DesktopHash:QWord;Base,Previous:string;Origin,DesktopOrigin:TPoint;
 SavedRect:TRect;Action:TCloseAction;Settings:TActionShortcuts;
procedure Check(OK:Boolean;const Msg:string);
begin Inc(Checks);if not OK then raise Exception.Create(Msg);WriteLn('PASS ',Msg);end;
function PixelHash(B:TBitmap):QWord;
var P:TLazIntfImage;X,Y:Integer;C:TFPColor;
 procedure Mix(N:Word);begin Result:=(Result xor(N shr 8))*QWord(1099511628211);end;
begin
 Result:=QWord(14695981039346656037);P:=B.CreateIntfImage;
 try for Y:=0 to P.Height-1 do for X:=0 to P.Width-1 do begin C:=P.Colors[X,Y];Mix(C.Red);Mix(C.Green);Mix(C.Blue);end;
 finally P.Free;end;
end;
procedure TCommands.Receive(A:TCaptureAction;Image:TBitmap);
begin Inc(Count);Action:=A;Pixels:=PixelHash(Image);Width:=Image.Width;Height:=Image.Height;Sample0:=ColorToRGB(Image.Canvas.Pixels[30,30]);Sample1:=ColorToRGB(Image.Canvas.Pixels[30,60]);end;
function FindButton(Owner:TComponent;const Caption:string):TButton;
var K:Integer;
begin Result:=nil;for K:=0 to Owner.ComponentCount-1 do if(Owner.Components[K]is TButton)and(TButton(Owner.Components[K]).Caption=Caption)then Exit(TButton(Owner.Components[K]));end;
function FindMenu(Parent:TMenuItem;const Caption:string):TMenuItem;
var K:Integer;
begin Result:=nil;for K:=0 to Parent.Count-1 do begin if Parent[K].Caption=Caption then Exit(Parent[K]);Result:=FindMenu(Parent[K],Caption);if Result<>nil then Exit;end;end;
function FindMask(Wnd:HWND;Param:LPARAM):BOOL;stdcall;
var Search:PMaskSearch;
begin
 Result:=True;Search:=PMaskSearch(Param);if GetPropW(Wnd,'OffWorkCountdown.CaptureEditOverlay')=0 then Exit;
 if(Search^.Owner<>0)and(GetWindow(Wnd,GW_OWNER)<>Search^.Owner)then Exit;
 Inc(Search^.Count);Search^.Window:=Wnd;
end;
function MaskFor(Owner:HWND;out Count:Integer):HWND;
var Search:TMaskSearch;
begin FillChar(Search,SizeOf(Search),0);Search.Owner:=Owner;EnumThreadWindows(GetCurrentThreadID,@FindMask,LPARAM(@Search));Count:=Search.Count;Result:=Search.Window;end;
function RegionIncludes(const GlobalPoint:TPoint):Boolean;
var Region:HRGN;R:TRect;Kind:Integer;
begin
 Region:=CreateRectRgn(0,0,0,0);try Kind:=GetWindowRgn(MaskWindow,Region);Check(Kind<>ERROR,'editing mask has a real native clipping region');
 GetWindowRect(MaskWindow,R);Result:=PtInRegion(Region,GlobalPoint.X-R.Left,GlobalPoint.Y-R.Top);
 finally DeleteObject(Region);end;
end;
procedure CheckHole(Wnd:HWND;const Msg:string);
var R,M,T,L,Box:TRect;Clear:Boolean;K:Integer;Region:HRGN;
 function RectText(const V:TRect):string;
 begin Result:=Format('(%d,%d)-(%d,%d)',[V.Left,V.Top,V.Right,V.Bottom]);end;
begin
 GetWindowRect(Wnd,R);Clear:=not RegionIncludes(Types.Point((R.Left+R.Right)div 2,(R.Top+R.Bottom)div 2));
 GetWindowRect(MaskWindow,M);Region:=CreateRectRgn(0,0,0,0);
 try GetWindowRgn(MaskWindow,Region);
  Clear:=Clear and not PtInRegion(Region,R.Left-M.Left,R.Top-M.Top)
    and not PtInRegion(Region,R.Right-1-M.Left,R.Top-M.Top)
    and not PtInRegion(Region,R.Left-M.Left,R.Bottom-1-M.Top)
    and not PtInRegion(Region,R.Right-1-M.Left,R.Bottom-1-M.Top);
 finally DeleteObject(Region);end;
 if not Clear then begin
  GetWindowRect(MaskWindow,M);GetWindowRect(ToolsWindow,T);WriteLn('INFO image native ',RectText(R),' image LCL ',RectText(Editor.BoundsRect),' toolbar native ',RectText(T),' toolbar LCL ',RectText(Tools.BoundsRect),' mask native ',RectText(M));
  for K:=0 to Screen.FormCount-1 do if Screen.Forms[K].Name='CaptureEditOverlay'then begin L:=Screen.Forms[K].BoundsRect;WriteLn('INFO mask LCL ',RectText(L));end;
  Region:=CreateRectRgn(0,0,0,0);try GetWindowRgn(MaskWindow,Region);GetRgnBox(Region,Box);WriteLn('INFO mask region extents ',RectText(Box),' image center local ',(R.Left+R.Right)div 2-M.Left,',',(R.Top+R.Bottom)div 2-M.Top);finally DeleteObject(Region);end;
 end;
 Check(Clear,Msg);
end;
procedure CheckOutside;
begin Check(RegionIncludes(Types.Point(DesktopOrigin.X+10,DesktopOrigin.Y+10)),'the outside desktop remains covered by the edit mask');end;
procedure ProcessRelease;
begin Application.ProcessMessages;Application.ProcessMessages;end;
procedure SyncHiddenGeometry;
begin
 // LCL caches SetBounds while a form has never been shown. Drive the native
 // move explicitly without SWP_SHOWWINDOW, preserving a fully hidden fixture.
 SetWindowPos(EditorWindow,0,Editor.Left,Editor.Top,Editor.Width,Editor.Height,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
 ProcessRelease;
 SetWindowPos(ToolsWindow,0,Tools.Left,Tools.Top,Tools.Width,Tools.Height,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
 ProcessRelease;
end;
procedure CheckReleased;
var Count:Integer;
begin
 ProcessRelease;Check(not IsWindow(EditorWindow)and not IsWindow(ToolsWindow),'finishing temporary capture releases image and toolbar HWNDs');
 Check(not IsWindow(MaskWindow),'finishing temporary capture releases its mask HWND');MaskFor(0,Count);Check(Count=0,'no capture editing mask remains in the test thread');
 Check(Screen.FormCount=Baseline,'finishing capture restores the original native form count');Editor:=nil;Tools:=nil;Picture:=nil;
end;
procedure LocateEditor(Editing:Boolean);
var K,Count:Integer;ExpectedCaption:string;
begin
 if Editing then ExpectedCaption:='截图编辑'else ExpectedCaption:='截图 · 拖动图片移动';Editor:=nil;
 for K:=0 to Screen.FormCount-1 do if Screen.Forms[K].Caption=ExpectedCaption then Editor:=Screen.Forms[K];
 Check(Editor<>nil,'synthetic capture opens its actual image editor');EditorWindow:=Editor.Handle;
 if Editing then PinButton:=FindButton(Editor,'贴到屏幕')else PinButton:=FindButton(Editor,'收起工具栏');
 Check(PinButton<>nil,'image state exposes its real toolbar command');Tools:=TForm(PinButton.Parent);ToolsWindow:=Tools.Handle;
 Picture:=nil;Pen:=nil;TextTool:=nil;ColorTool:=nil;
 for K:=0 to Editor.ComponentCount-1 do begin
  if Editor.Components[K]is TPaintBox then Picture:=TPaintBox(Editor.Components[K]);
  if Editor.Components[K]is TSpeedButton then begin
   if TSpeedButton(Editor.Components[K]).Hint='画笔'then Pen:=TSpeedButton(Editor.Components[K]);
   if TSpeedButton(Editor.Components[K]).Hint='文字'then TextTool:=TSpeedButton(Editor.Components[K]);
   if TSpeedButton(Editor.Components[K]).Hint='标注颜色'then ColorTool:=TSpeedButton(Editor.Components[K]);
  end;
 end;
 Check((Picture<>nil)and(Pen<>nil)and(TextTool<>nil)and(ColorTool<>nil),'drawing, text and color are actual native annotation controls');
 Check(Pen.Visible and TextTool.Visible and ColorTool.Visible and Assigned(Pen.OnClick)and Assigned(TextTool.OnClick)and Assigned(ColorTool.OnClick),'temporary annotation controls remain present and wired');
 Menu:=Editor.PopupMenu;PinItem:=FindMenu(Menu.Items,'贴到屏幕');ToolsItem:=FindMenu(Menu.Items,'显示工具栏');
 Check((ToolsItem<>nil)and Assigned(Menu.OnPopup),'toolbar state can be checked through the real context menu');Menu.OnPopup(Menu);
 MaskWindow:=MaskFor(EditorWindow,Count);
 if Editing then begin
  Check((Count=1)and(MaskWindow<>0),'temporary editing owns exactly one native outside mask');
  Check(GetWindow(MaskWindow,GW_OWNER)=EditorWindow,'mask belongs to the exact temporary image window');
  Check(not IsWindowVisible(MaskWindow),'ShowNow=False never displays the editing mask');
 end else Check((Count=0)and(MaskWindow=0),'an existing pinned image never creates an editing mask');
 Check(not Editor.Visible and not Tools.Visible,'the synthetic fixture never displays an image or toolbar');
 Check(Commands.Count=0,'creating a temporary editor never copies or starts OCR');
end;
procedure OpenEditor(Editing:Boolean=True);
begin
 Baseline:=Screen.FormCount;Commands.Count:=0;Origin:=Types.Point(DesktopOrigin.X+100,DesktopOrigin.Y+100);
 if Editing then EditScreenshotAt(Image,Origin,@Commands.Receive,False,Desktop,DesktopOrigin)
 else ShowScreenshotAt(Image,Origin,@Commands.Receive,False);
 LocateEditor(Editing);
 SyncHiddenGeometry;
end;
procedure CopyPixelsUnchanged(A:TCaptureAction);
var ActualImage,ActualDesktop:QWord;
begin
 Check((Commands.Action=A)and(Commands.Pixels=SourceHash)and(Commands.Width=180)and(Commands.Height=120),'mask and window scaling never modify exported source pixels');
 ActualImage:=PixelHash(Image);ActualDesktop:=PixelHash(Desktop);
 Check((ActualImage=SourceHash)and(ActualDesktop=DesktopHash),'editing mask never darkens either caller-owned bitmap (image '+IntToHex(ActualImage,16)+'/'+IntToHex(SourceHash,16)+', desktop '+IntToHex(ActualDesktop,16)+'/'+IntToHex(DesktopHash,16)+')');
end;
procedure ColorRegression;
var K,N:Integer;Swatch:TCaptureIconButton;More:TButton;Red,Blue:TColor;
begin
 OpenEditor;
 for K:=0 to 7 do begin
  Swatch:=TCaptureIconButton(Editor.FindComponent('CaptureColor'+IntToStr(K)));
  Check((Swatch<>nil)and Swatch.Visible and Assigned(Swatch.OnClick),'persistent color '+IntToStr(K)+' is a real native swatch');
  Swatch.Click;Check(Swatch.Down and(TCaptureIconButton(ColorTool).GlyphInk=Swatch.GlyphInk),'color '+IntToStr(K)+' updates the existing top color icon');
  for N:=0 to 7 do Check(TCaptureIconButton(Editor.FindComponent('CaptureColor'+IntToStr(N))).Down=(N=K),'color selection stays synchronized '+IntToStr(K)+'/'+IntToStr(N));
 end;
 More:=FindButton(Editor,'更多颜色…');Check((More<>nil)and Assigned(More.OnClick)and(More.Tag=ColorTool.Tag),'top color icon and More Colors invoke the same real color command');
 Swatch:=TCaptureIconButton(Editor.FindComponent('CaptureColor0'));Red:=ColorToRGB(Swatch.GlyphInk);Swatch.Click;Pen.Click;
 Picture.OnMouseDown(Picture,mbLeft,[],10,30);Picture.OnMouseMove(Picture,[ssLeft],70,30);Picture.OnMouseUp(Picture,mbLeft,[],70,30);FindButton(Editor,'提取文本').Click;
 Check((Commands.Count=1)and(Commands.Action=caOcr)and(Commands.Sample0=Red),'red swatch actually changes pen pixels exported through the real image callback');
 Swatch:=TCaptureIconButton(Editor.FindComponent('CaptureColor4'));Blue:=ColorToRGB(Swatch.GlyphInk);Swatch.Click;
 Picture.OnMouseDown(Picture,mbLeft,[],10,60);Picture.OnMouseMove(Picture,[ssLeft],70,60);Picture.OnMouseUp(Picture,mbLeft,[],70,60);FindButton(Editor,'提取文本').Click;
 Check((Commands.Count=2)and(Commands.Sample0=Red)and(Commands.Sample1=Blue)and(Red<>Blue),'a second swatch changes subsequent strokes while retaining the first color');
 Check(IsWindow(MaskWindow)and ToolsItem.Checked,'changing colors preserves the temporary mask and required toolbar');
 Picture.OnDblClick(Picture);Check((Commands.Count=3)and(Commands.Action=caCopy),'colored annotations complete through the same double click copy action');CheckReleased;
end;
procedure ToolCursorAndButtonRegression;
const Captions:array[0..4]of string=('贴到屏幕','提取文本','保存','复制','关闭');
var K,PPI:Integer;B:TButton;Info:TIconInfo;Mask:Windows.TBitmap;Cursor:HCURSOR;
begin
 OpenEditor;
 for K:=0 to High(Captions)do begin
  B:=FindButton(Editor,Captions[K]);Check((B is TV16Button)and TV16Button(B).Dark,'capture action uses the dark rounded native button');
  Check((Abs(B.Font.Height)=MulDiv(11,Tools.PixelsPerInch,96))and(B.Height=MulDiv(27,Tools.PixelsPerInch,96)),'capture action uses compact 11px text and consistent 27px height');
 end;
 Check(TV16Button(PinButton).Primary,'explicit pin is visually highlighted');
 Pen.Click;Check(Picture.Cursor>=24000,'selecting the pen changes the actual image control cursor');
 TextTool.Click;Check(Picture.Cursor=crIBeam,'selecting text uses the text caret cursor');
 for K:=0 to Editor.ComponentCount-1 do if(Editor.Components[K]is TSpeedButton)and(TSpeedButton(Editor.Components[K]).Hint='移动选区')then TSpeedButton(Editor.Components[K]).Click;
 Check(Picture.Cursor=crSizeAll,'move tool restores the move cursor');
 for K:=0 to 2 do begin
  PPI:=96+K*48;Cursor:=Screen.Cursors[PenToolCursor(PPI)];FillChar(Info,SizeOf(Info),0);
  Check(GetIconInfo(Cursor,Info),'pen cursor is a real Windows cursor at '+IntToStr(PPI)+' DPI');
  try
   FillChar(Mask,SizeOf(Mask),0);Windows.GetObject(Info.hbmMask,SizeOf(Mask),@Mask);
   Check((Info.hbmColor<>0)and(Mask.bmWidth=MulDiv(32,PPI,96))and(Mask.bmHeight=MulDiv(32,PPI,96)),'pen cursor scales its native alpha image and mask rather than drawing a crosshair');
   Check((Info.xHotspot=DWORD(MulDiv(3,PPI,96)))and(Info.yHotspot=DWORD(MulDiv(29,PPI,96))),'pen hotspot stays at the actual tip');
  finally if Info.hbmMask<>0 then DeleteObject(Info.hbmMask);if Info.hbmColor<>0 then DeleteObject(Info.hbmColor);end;
 end;
 Editor.Close;CheckReleased;
end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\capture-edit-overlay-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 Desktop:=TBitmap.Create;Image:=TBitmap.Create;Commands:=TCommands.Create;Editor:=nil;Settings:=nil;
 try
  try
   Settings:=TActionShortcuts.Create;Settings.ResetDefaults;Settings.Save;FreeAndNil(Settings);ReloadEditorShortcuts;
   Desktop.SetSize(640,480);for I:=0 to 479 do begin Desktop.Canvas.Pen.Color:=RGB((I*3)and 255,(I*7)and 255,(I*13)and 255);Desktop.Canvas.Line(0,I,640,I);end;
   Desktop.Canvas.Brush.Color:=clYellow;Desktop.Canvas.FillRect(140,120,190,160);Image.SetSize(180,120);Image.Canvas.CopyRect(Types.Rect(0,0,180,120),Desktop.Canvas,Types.Rect(100,100,280,220));
   SourceHash:=PixelHash(Image);DesktopHash:=PixelHash(Desktop);DesktopOrigin:=Types.Point(0,0);
   OpenEditor;GetWindowRect(MaskWindow,SavedRect);Check(EqualRect(SavedRect,Types.Rect(0,0,640,480)),'frozen synthetic desktop sets exact mask bounds');CheckOutside;CheckHole(EditorWindow,'the selected image is a transparent hole in the mask');CheckHole(ToolsWindow,'the annotation toolbar is a transparent hole in the mask');
   FindButton(Editor,'提取文本').Click;Check((Commands.Count=1)and IsWindow(MaskWindow),'explicit OCR keeps temporary editing and outside mask alive');CopyPixelsUnchanged(caOcr);
   FindMenu(Menu.Items,'200%').Click;SyncHiddenGeometry;Check((Editor.Width=360)and(Editor.Height=240),'native image zoom changes presentation dimensions');CheckHole(EditorWindow,'mask hole follows the actual zoomed image bounds');CheckHole(ToolsWindow,'mask hole follows toolbar reflow after zoom');
   FindButton(Editor,'保存').Click;Check((Commands.Count=2)and IsWindow(MaskWindow),'saving a file keeps the unfinished edit mask alive');CopyPixelsUnchanged(caSave);
   FindMenu(Menu.Items,'100%').Click;SyncHiddenGeometry;GetWindowRect(EditorWindow,SavedRect);Editor.SetBounds(180,200,Editor.Width,Editor.Height);SyncHiddenGeometry;
   CheckHole(EditorWindow,'mask hole follows a moved temporary image');CheckHole(ToolsWindow,'toolbar remains excluded after image movement');Check(RegionIncludes(Types.Point(110,110)),'old image area is shaded again after movement');
   Menu.OnPopup(Menu);Check(ToolsItem.Checked,'temporary annotation toolbar starts required');ToolsItem.Click;Menu.OnPopup(Menu);Check(ToolsItem.Checked,'temporary context command cannot hide the annotation toolbar');
   Action:=caFree;Tools.OnClose(Tools,Action);Menu.OnPopup(Menu);Check((Action=Forms.caNone)and ToolsItem.Checked,'closing the toolbar is rejected while capture remains temporary');CheckHole(ToolsWindow,'a rejected toolbar close preserves its mask hole');
   Pen.Click;Picture.OnMouseDown(Picture,mbLeft,[],10,30);Picture.OnMouseMove(Picture,[ssLeft],70,30);Picture.OnMouseUp(Picture,mbLeft,[],70,30);Check(IsWindow(MaskWindow),'annotation keeps the outside mask alive');
   Picture.OnDblClick(Picture);Check((Commands.Count=3)and(Commands.Action=caCopy)and(Commands.Pixels<>SourceHash),'double click copies the annotated image exactly once and finishes editing');CheckReleased;
   ColorRegression;ToolCursorAndButtonRegression;
   OpenEditor;GetWindowRect(EditorWindow,SavedRect);PinButton.Click;
   Check((Editor.Caption='截图 · 拖动图片移动')and not IsWindow(MaskWindow),'explicit pin commits the image and destroys the outside mask');Check(not Tools.Visible,'explicit pin folds the annotation toolbar');
   Check(EqualRect(Editor.BoundsRect,SavedRect),'explicit pin preserves the image position and dimensions');Menu.OnPopup(Menu);Check(not PinItem.Visible and not ToolsItem.Checked,'committed pin exposes the resting image menu');
   Picture.OnDblClick(Picture);Check((Commands.Count=1)and IsWindow(EditorWindow),'double click on a committed pin copies without closing it');CopyPixelsUnchanged(caCopy);
   ToolsItem.Click;Menu.OnPopup(Menu);Check(ToolsItem.Checked,'committed pin may show its toolbar again');MaskFor(EditorWindow,J);Check(J=0,'showing a committed pin toolbar never recreates the edit mask');ToolsItem.Click;Menu.OnPopup(Menu);Check(not ToolsItem.Checked,'committed pin may hide its toolbar again');Editor.Close;CheckReleased;
   for I:=0 to 6 do begin
    OpenEditor;
    case I of
     0:Picture.OnDblClick(Picture);
     1:FindButton(Editor,'复制').Click;
     2:FindMenu(Menu.Items,'复制图像').Click;
     3:begin Key:=Ord('C');Editor.OnKeyDown(Editor,Key,[ssCtrl]);Check(Key=0,'temporary copy shortcut is consumed');end;
     4:begin Key:=VK_RETURN;Editor.OnKeyDown(Editor,Key,[]);Check(Key=0,'temporary confirm shortcut is consumed');end;
     5:begin Key:=VK_ESCAPE;Editor.OnKeyDown(Editor,Key,[]);Check(Key=0,'temporary cancellation shortcut is consumed');end;
     6:FindButton(Editor,'关闭').Click;
    end;
    if I<=4 then begin Check(Commands.Count=1,'copy/confirm finish exports exactly once');CopyPixelsUnchanged(caCopy);end else Check(Commands.Count=0,'cancel/close never exports or recognizes the capture');CheckReleased;
   end;
   Settings:=TActionShortcuts.Create;Settings.SetBinding(eaCopy,'None');Settings.Save;FreeAndNil(Settings);
   OpenEditor;Picture.OnDblClick(Picture);Check((Commands.Count=1)and(Commands.Action=caCopy),'disabling copy hotkey does not disable double click completion');CheckReleased;
   DesktopOrigin:=Types.Point(-640,-480);OpenEditor;GetWindowRect(MaskWindow,SavedRect);Check(EqualRect(SavedRect,Types.Rect(-640,-480,0,0)),'synthetic negative-coordinate desktop retains its screen origin');CheckHole(EditorWindow,'negative-coordinate image uses the correct local mask hole');CheckOutside;Editor.Close;CheckReleased;
   DesktopOrigin:=Types.Point(0,0);OpenEditor(False);Picture.OnDblClick(Picture);Check((Commands.Count=1)and IsWindow(EditorWindow),'existing direct-pin double click behavior stays persistent');CopyPixelsUnchanged(caCopy);Editor.Close;CheckReleased;
   WriteLn('PASS ',Checks,' synthetic capture edit mask, persistent controls and pin lifecycle checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally
  Settings.Free;if(Editor<>nil)and IsWindow(EditorWindow)then Editor.Free;Desktop.Free;Image.Free;Commands.Free;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));ReloadEditorShortcuts;
 end;
end.
