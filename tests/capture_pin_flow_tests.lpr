program CapturePinFlowTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,
 ExtCtrls,Buttons,Menus,ScreenSelector,TestWindowIsolation,CopyFeedback;

type
 TSelectorFixture=class(TScreenSelector)
 public
   Choice:Integer;
   function ShowModal:Integer;override;
 end;
 TCommands=class
   Count,Notices:Integer;Action:TCaptureAction;Pixel:TColor;ImageWidth:Integer;FailCopy,LastSuccess:Boolean;
   procedure Receive(A:TCaptureAction;Image:TBitmap);
   procedure Feedback(const Event:TCopyFeedbackEvent);
 end;

var Source,Image:TBitmap;Selector:TSelectorFixture;Commands:TCommands;
 Editor,Tools:TForm;Picture:TPaintBox;PinButton:TButton;PenButton:TSpeedButton;
 Menu:TPopupMenu;PinItem:TMenuItem;R:TRect;A:TCaptureAction;I,K,Checks,Baseline:Integer;
 Key:Word;EditorHandle,ToolsHandle,ShadowHandle:HWND;

procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create('FAIL '+Text);WriteLn('PASS ',Text);end;

procedure TCommands.Receive(A:TCaptureAction;Image:TBitmap);
begin
 if(A=caCopy)and FailCopy then raise Exception.Create('mock clipboard unavailable');
 Inc(Count);Action:=A;Pixel:=Image.Canvas.Pixels[30,30];ImageWidth:=Image.Width;
end;
procedure TCommands.Feedback(const Event:TCopyFeedbackEvent);
begin Inc(Notices);LastSuccess:=Event.Success;end;

function FindButton(Owner:TComponent;const Caption:string):TButton;
var J:Integer;
begin Result:=nil;for J:=0 to Owner.ComponentCount-1 do if(Owner.Components[J]is TButton)and(TButton(Owner.Components[J]).Caption=Caption)then Exit(TButton(Owner.Components[J]));end;

function FindMenu(Parent:TMenuItem;const Caption:string):TMenuItem;
var J:Integer;
begin Result:=nil;for J:=0 to Parent.Count-1 do begin if Parent[J].Caption=Caption then Exit(Parent[J]);Result:=FindMenu(Parent[J],Caption);if Result<>nil then Exit;end;end;

function TSelectorFixture.ShowModal:Integer;
var Key:Word;B:TButton;
begin
 OnMouseDown(Self,mbLeft,[],100,100);OnMouseMove(Self,[ssLeft],300,240);OnMouseUp(Self,mbLeft,[],300,240);
 case Choice of
  1:begin Key:=VK_RETURN;OnKeyDown(Self,Key,[]);end;
  2:begin Key:=Ord('C');OnKeyDown(Self,Key,[ssCtrl]);end;
  3:begin Key:=Ord('T');OnKeyDown(Self,Key,[ssCtrl]);end;
  4:begin B:=FindButton(Self,'复制');B.Click;end;
  5:begin B:=FindButton(Self,'贴到屏幕');B.Click;end;
  6:begin Key:=VK_ESCAPE;OnKeyDown(Self,Key,[]);end;
  7:begin Key:=Ord('T');OnKeyDown(Self,Key,[]);end;
 end;
 Result:=ModalResult;
end;

function FindEditor:TForm;
var J:Integer;
begin Result:=nil;for J:=0 to Screen.FormCount-1 do if Screen.Forms[J].Caption='截图编辑'then Exit(Screen.Forms[J]);end;

function FindShadow(Wnd:HWND;Owner:LPARAM):BOOL;stdcall;
var Name:array[0..31]of WideChar;
begin
 Result:=True;if GetWindow(Wnd,GW_OWNER)<>HWND(Owner)then Exit;
 GetClassNameW(Wnd,@Name[0],Length(Name));if SameText(UTF8Encode(UnicodeString(PWideChar(@Name[0]))),'STATIC')then ShadowHandle:=Wnd;
end;

procedure OpenEditor;
var J:Integer;
begin
 Baseline:=Screen.FormCount;Commands.Count:=0;
 EditScreenshotAt(Source,Types.Point(10000,10000),@Commands.Receive,False);
 Editor:=FindEditor;Check(Editor<>nil,'captured pixels open a temporary editing window');
 PinButton:=FindButton(Editor,'贴到屏幕');Check((PinButton<>nil)and(PinButton.Tag=8)and Assigned(PinButton.OnClick),'temporary editor offers the explicit pin action');
 Tools:=TForm(PinButton.Parent);Picture:=nil;PenButton:=nil;
 for J:=0 to Editor.ComponentCount-1 do begin
  if Editor.Components[J]is TPaintBox then Picture:=TPaintBox(Editor.Components[J]);
  if(Editor.Components[J]is TSpeedButton)and(TSpeedButton(Editor.Components[J]).Hint='画笔')then PenButton:=TSpeedButton(Editor.Components[J]);
 end;
 Menu:=Editor.PopupMenu;PinItem:=FindMenu(Menu.Items,'贴到屏幕');
 Check((PinItem<>nil)and PinItem.Visible and(PinItem.ShortCut=ShortCut(Ord('T'),[ssCtrl])),'right-click pin has the same Ctrl+T shortcut');
 Check((Commands.Count=0)and not Editor.Visible and not Tools.Visible,'fixture creation never copies, OCRs or displays a user-facing window');
 EditorHandle:=Editor.Handle;ToolsHandle:=Tools.Handle;ShadowHandle:=0;
 EnumThreadWindows(GetCurrentThreadId,@FindShadow,LPARAM(EditorHandle));
 Check((ShadowHandle<>0)and not IsWindowVisible(ShadowHandle),'synthetic editor keeps its native shadow hidden');
end;

procedure CheckReleased;
begin
 Application.ProcessMessages;Application.ProcessMessages;
 Check(not IsWindow(EditorHandle)and not IsWindow(ToolsHandle)and not IsWindow(ShadowHandle),'finishing capture releases image, toolbar and shadow HWNDs');
 Check(Screen.FormCount=Baseline,'finishing capture leaves no floating form in Screen.Forms');
end;

begin
 try
  Application.Initialize;Source:=TBitmap.Create;Commands:=TCommands.Create;SetCopyFeedbackSink(@Commands.Feedback);
  try
   Source.SetSize(640,480);Source.Canvas.Brush.Color:=clWhite;Source.Canvas.FillRect(0,0,640,480);
   for I:=0 to 7 do begin
    Selector:=TSelectorFixture.CreateSelector(smScreenshot,Source);Selector.Choice:=I;
    try A:=Selector.Execute(R,Image);
     try
      case I of
       0,7:Check((A=caEdit)and(Image<>nil),'selection release/plain T returns editing instead of an automatic pin');
       1,2,4:Check((A=caCopy)and(Image<>nil),'selector Enter/Ctrl+C/copy exports a copy action');
       3,5:Check((A=caPin)and(Image<>nil),'selector explicit Ctrl+T/pin exports a pin action');
       6:Check((A=caNone)and(Image=nil),'selector cancel exports neither a pin nor pixels');
      end;
     finally Image.Free;end;
    finally Selector.Free;end;
   end;
   for I:=1 to 2 do begin
    Selector:=TSelectorFixture.CreateSelector(TSelectMode(I),Source);
    try A:=Selector.Execute(R,Image);Check((A=caRegion)and(Image=nil),'recording/live selection retains its region-only contract');finally Image.Free;Selector.Free;end;
   end;
   OpenEditor;
   Editor.SetBounds(10100,10080,Editor.Width,Editor.Height);
   PenButton.Click;Picture.OnMouseDown(Picture,mbLeft,[],10,30);Picture.OnMouseMove(Picture,[ssLeft],80,30);Picture.OnMouseUp(Picture,mbLeft,[],80,30);
   Check(Commands.Count=0,'temporary annotation and movement never commit a pin or run OCR');
   Picture.OnDblClick(Picture);
   Check((Commands.Count=1)and(Commands.Action=caCopy)and(Commands.Pixel=$00284DFF),'double click copies the annotated temporary image exactly once');
   Check((Commands.Notices=1)and Commands.LastSuccess,'successful double click reports exactly one successful copy after the writer returns');
   CheckReleased;
   OpenEditor;Commands.FailCopy:=True;K:=Commands.Notices;FindButton(Editor,'复制').Click;
   Check((Commands.Count=0)and(Commands.Notices=K+1)and not Commands.LastSuccess,'a failed clipboard write reports one failure without a false success');
   Application.ProcessMessages;
   Check(IsWindow(EditorHandle)and ScreenshotEditingActive,'failed copying preserves the unfinished screenshot for retry');
   Commands.FailCopy:=False;FindButton(Editor,'复制').Click;
   Check((Commands.Count=1)and(Commands.Notices=K+2)and Commands.LastSuccess,'retry replaces copy failure with success exactly once');CheckReleased;
   OpenEditor;FindButton(Editor,'复制').Click;
   Check((Commands.Count=1)and(Commands.Action=caCopy),'temporary toolbar copy copies exactly once');CheckReleased;
   OpenEditor;FindMenu(Menu.Items,'复制图像').Click;
   Check((Commands.Count=1)and(Commands.Action=caCopy),'temporary context copy copies exactly once');CheckReleased;
   OpenEditor;Key:=Ord('C');Editor.OnKeyDown(Editor,Key,[ssCtrl]);
   Check((Commands.Count=1)and(Commands.Action=caCopy)and(Key=0),'temporary Ctrl+C copies and consumes the key');CheckReleased;
   OpenEditor;Key:=VK_RETURN;Editor.OnKeyDown(Editor,Key,[]);
   Check((Commands.Count=1)and(Commands.Action=caCopy),'temporary Enter copies instead of pinning');CheckReleased;
   for I:=0 to 2 do begin
    OpenEditor;Editor.SetBounds(10100,10080,Editor.Width,Editor.Height);
    case I of 0:PinButton.Click;1:begin Key:=Ord('T');Editor.OnKeyDown(Editor,Key,[ssCtrl]);end;2:PinItem.Click;end;
    Check(Editor.Caption='截图 · 拖动图片移动','toolbar/Ctrl+T/context pin commits the same fixed-image state');
    Check((Editor.Left=10100)and(Editor.Top=10080)and not Tools.Visible,'committing a pin preserves position and folds the capture toolbar');
    Menu.OnPopup(Menu);Check(not PinItem.Visible and not FindMenu(Menu.Items,'显示工具栏').Checked,'fixed image exposes its resting menu rather than a second pin action');
    Check(Commands.Count=0,'pinning never copies or calls OCR');
    Commands.FailCopy:=True;K:=Commands.Notices;Picture.OnDblClick(Picture);Application.ProcessMessages;
    Check((Commands.Count=0)and(Commands.Notices=K+1)and not Commands.LastSuccess and IsWindow(EditorHandle),'failed double click keeps the pinned image available for retry');
    Commands.FailCopy:=False;
    Picture.OnDblClick(Picture);
    Check((Commands.Count=1)and(Commands.Action=caCopy),'double click on an already pinned image copies exactly once');
    CheckReleased;
   end;
   OpenEditor;FindButton(Editor,'提取文本').Click;
   Check((Commands.Count=1)and(Commands.Action=caOcr)and IsWindow(EditorHandle),'OCR is explicit and keeps the temporary edit available');
   Key:=VK_ESCAPE;Editor.OnKeyDown(Editor,Key,[]);CheckReleased;
   WriteLn('PASS ',Checks,' explicit capture/pin flow checks');
  finally SetCopyFeedbackSink(nil);Source.Free;Commands.Free;end;
 except on E:Exception do begin WriteLn(E.Message);Halt(1);end;end;
end.
