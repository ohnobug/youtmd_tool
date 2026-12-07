program CaptureHistoryTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,StdCtrls,ExtCtrls,FPImage,IntfGraphics,
 DesktopTools,ScreenSelector,ScreenshotQRDialog,ToolsConfig,AppConfig,RecordingLibrary,TestWindowIsolation,WorkspaceWindowIsolation;
type
 TSelectorFixture=class(TScreenSelector)public Choice:Integer;function ShowModal:Integer;override;end;
 TToolsFixture=class(TDesktopTools)
 public Source:TBitmap;Copies,OCRs,Choice,Selectors:Integer;SaveAccepted:Boolean;SavePath:string;Copied:QWord;
  constructor CreateFixture(AOwner:TForm);procedure Notice(const Text:string);
 protected function CreateScreenshotSelector:TScreenSelector;override;
  function InteractiveSessionWindows:Boolean;override;
  procedure WriteScreenshotClipboard(Image:TBitmap);override;
  function ChooseScreenshotPath(out Path:string):Boolean;override;
  procedure StartOCR(Image:TBitmap);override;
 end;
var Tools:TToolsFixture;Owner,Editor,Toolbar,Mask:TForm;Picture:TPaintBox;Source,Expected:TBitmap;PNG:TPortableNetworkGraphic;
 Config:TDesktopToolsConfig;Previous,Base,Path:string;I,Before,Checks:Integer;H:HWND;P,Finish:TPoint;R:TRect;QR:TQRCodeResultForm;Deadline:QWord;Key:Word;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create(S);WriteLn('PASS ',S);end;
function PixelHash(Bitmap:TBitmap):QWord;
var P:TLazIntfImage;X,Y:Integer;C:TFPColor;
begin Result:=QWord(14695981039346656037);P:=Bitmap.CreateIntfImage;try for Y:=0 to P.Height-1 do for X:=0 to P.Width-1 do begin C:=P.Colors[X,Y];Result:=(Result xor(C.Red shr 8))*QWord(1099511628211);Result:=(Result xor(C.Green shr 8))*QWord(1099511628211);Result:=(Result xor(C.Blue shr 8))*QWord(1099511628211);end;finally P.Free;end;end;
function TSelectorFixture.ShowModal:Integer;
var Key:Word;
begin
 if Choice=1 then begin Result:=mrCancel;Exit;end;
 OnMouseDown(Self,mbLeft,[],100,100);OnMouseMove(Self,[ssLeft],300,220);OnMouseUp(Self,mbLeft,[],300,220);
 if Choice=2 then begin Key:=Ord('C');OnKeyDown(Self,Key,[ssCtrl]);end;
 if Choice=3 then begin Key:=Ord('T');OnKeyDown(Self,Key,[ssCtrl]);end;
 Result:=ModalResult;
end;
function TToolsFixture.CreateScreenshotSelector:TScreenSelector;
var S:TSelectorFixture;
begin Inc(Selectors);S:=TSelectorFixture.CreateSelector(smScreenshot,Source,24000,24000);S.Choice:=Choice;Result:=S;end;
constructor TToolsFixture.CreateFixture(AOwner:TForm);begin inherited Create(AOwner,@Notice);end;
procedure TToolsFixture.Notice(const Text:string);begin WriteLn('INFO ',Text);DumpExceptionBackTrace(Output);end;
function TToolsFixture.InteractiveSessionWindows:Boolean;begin Result:=False;end;
procedure TToolsFixture.WriteScreenshotClipboard(Image:TBitmap);begin Inc(Copies);Copied:=PixelHash(Image);end;
function TToolsFixture.ChooseScreenshotPath(out Path:string):Boolean;begin Path:=SavePath;Result:=SaveAccepted;end;
procedure TToolsFixture.StartOCR(Image:TBitmap);begin Inc(OCRs);end;
function HistoryCount:Integer;
var L:TRecordingLibrary;
begin L:=TRecordingLibrary.Create(ConfigFileName);try Result:=L.Count;finally L.Free;end;end;
function LastHistoryPath:string;
var L:TRecordingLibrary;
begin L:=TRecordingLibrary.Create(ConfigFileName);try Result:=L[0].FileName;finally L.Free;end;end;
function Button(const Caption:string):TButton;
var J:Integer;
begin Result:=nil;for J:=0 to Editor.ComponentCount-1 do if(Editor.Components[J]is TButton)and(TButton(Editor.Components[J]).Caption=Caption)then Exit(TButton(Editor.Components[J]));end;
procedure SyncGeometry;
begin
 SetWindowPos(Editor.Handle,0,Editor.Left,Editor.Top,Editor.Width,Editor.Height,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
 if Toolbar<>nil then SetWindowPos(Toolbar.Handle,0,Toolbar.Left,Toolbar.Top,Toolbar.Width,Toolbar.Height,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
 if Mask<>nil then SetWindowPos(Mask.Handle,0,Mask.Left,Mask.Top,Mask.Width,Mask.Height,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOOWNERZORDER or SWP_NOSENDCHANGING);
end;
procedure OpenCapture;
var J:Integer;
begin
 Tools.Choice:=0;Tools.Capture(nil);Editor:=nil;Mask:=nil;
 for J:=0 to Screen.FormCount-1 do begin if Screen.Forms[J].Caption='截图编辑'then Editor:=Screen.Forms[J];if Screen.Forms[J].Name='CaptureEditOverlay'then Mask:=Screen.Forms[J];end;
 Check((Editor<>nil)and(Mask<>nil),'real DesktopTools capture remains unfinished after selection release');Toolbar:=TForm(Button('贴到屏幕').Parent);Picture:=nil;
 for J:=0 to Editor.ComponentCount-1 do if Editor.Components[J]is TPaintBox then Picture:=TPaintBox(Editor.Components[J]);H:=Editor.Handle;SyncGeometry;
 Check(not Editor.Visible and not Toolbar.Visible and not Mask.Visible,'integration fixture never shows capture surfaces on a user display');
end;
procedure DisposeCapture;
begin if(Editor<>nil)and IsWindow(H)then Editor.Free;Editor:=nil;Mask:=nil;Toolbar:=nil;Picture:=nil;Application.ProcessMessages;end;
procedure CheckCaptureBlocked(const Context:string);
var SelectorsBefore,FormsBefore,J:Integer;
begin
 SelectorsBefore:=Tools.Selectors;FormsBefore:=Screen.FormCount;
 for J:=1 to 5 do Tools.Capture(nil);
 Check((Tools.Selectors=SelectorsBefore)and(Screen.FormCount=FormsBefore),Context+' suppresses repeated screenshot requests without creating another selector or editor');
end;
procedure AdjustFinalROI;
begin
 P:=Types.Point(Editor.Left+Editor.Width-1,Editor.Top+Editor.Height-1);Finish:=Types.Point(P.X+40,P.Y+20);P:=Picture.ScreenToClient(P);Picture.OnMouseDown(Picture,mbLeft,[],P.X,P.Y);P:=Picture.ScreenToClient(Finish);Picture.OnMouseMove(Picture,[ssLeft],P.X,P.Y);SyncGeometry;P:=Picture.ScreenToClient(Finish);Picture.OnMouseUp(Picture,mbLeft,[],P.X,P.Y);SyncGeometry;
 P:=Types.Point(Editor.Left+60,Editor.Top+70);Finish:=Types.Point(P.X+25,P.Y+30);P:=Picture.ScreenToClient(P);Picture.OnMouseDown(Picture,mbLeft,[],P.X,P.Y);P:=Picture.ScreenToClient(Finish);Picture.OnMouseMove(Picture,[ssLeft],P.X,P.Y);SyncGeometry;P:=Picture.ScreenToClient(Finish);Picture.OnMouseUp(Picture,mbLeft,[],P.X,P.Y);SyncGeometry;
 Expected.SetSize(240,140);Expected.Canvas.CopyRect(Types.Rect(0,0,240,140),Source.Canvas,Types.Rect(125,130,365,270));
 Check(EqualRect(Editor.BoundsRect,Types.Rect(24125,24130,24365,24270)),Format('completion sees resized and moved final ROI (actual %d,%d,%d,%d)',[Editor.Left,Editor.Top,Editor.Left+Editor.Width,Editor.Top+Editor.Height]));
end;
procedure CheckSaved(const FileName:string);
var Bitmap:TBitmap;
begin PNG.LoadFromFile(FileName);Bitmap:=TBitmap.Create;try Bitmap.Assign(PNG);Check((PNG.Width=240)and(PNG.Height=140),'history PNG uses final ROI dimensions');Check(PixelHash(Bitmap)=PixelHash(Expected),'history PNG contains exact final frozen source pixels');finally Bitmap.Free;end;end;
begin
 try
  Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\capture-roi\history-profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;InstallWorkspaceWindowIsolation;Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Tools:=nil;Source:=TBitmap.Create;Expected:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;Editor:=nil;
  try
   Config:=LoadToolsConfig;Config.ScreenshotDir:=Base+'\shots';Config.RecordDir:=Base+'\movies';ForceDirectories(Config.ScreenshotDir);ForceDirectories(Config.RecordDir);Config.ScreenshotKey:='';Config.RecordKey:='';Config.RecordStopKey:='';Config.RecordPauseKey:='';Config.LiveKey:='';Config.LiveStopKey:='';Config.SaveScreenshotHistory:=True;SaveToolsConfig(Config);
   Source.SetSize(600,400);for I:=0 to 399 do begin Source.Canvas.Pen.Color:=RGB(I mod 256,(I*3)mod 256,(I*7)mod 256);Source.Canvas.Line(0,I,600,I);end;Tools:=TToolsFixture.CreateFixture(Owner);Tools.Source:=Source;
   Before:=HistoryCount;OpenCapture;Check(HistoryCount=Before,'selection release never archives an unfinished crop');CheckCaptureBlocked('unfinished editing');AdjustFinalROI;CheckCaptureBlocked('moved and resized capture');
   Button('提取文本').Click;Check((Tools.OCRs=1)and(HistoryCount=Before),'explicit OCR never commits an unfinished capture');CheckCaptureBlocked('OCR from an unfinished capture');Button('二维码').Click;QR:=nil;for I:=0 to Screen.FormCount-1 do if Screen.Forms[I]is TQRCodeResultForm then QR:=TQRCodeResultForm(Screen.Forms[I]);Check(QR<>nil,'QR opens its independent recognition result');Deadline:=GetTickCount64+15000;while QR.Decoding and(GetTickCount64<Deadline)do begin Application.ProcessMessages;Sleep(1);end;QR.Free;Check(HistoryCount=Before,'explicit QR recognition never commits capture history');CheckCaptureBlocked('QR recognition from an unfinished capture');
   Picture.OnDblClick(Picture);Application.ProcessMessages;Editor:=nil;Check((HistoryCount=Before+1)and(Tools.Copies=1)and(Tools.Copied=PixelHash(Expected)),'final double click copies and archives exactly one final image');CheckSaved(LastHistoryPath);
   Before:=HistoryCount;OpenCapture;AdjustFinalROI;Editor.Close;Application.ProcessMessages;Editor:=nil;Check(HistoryCount=Before,'cancelling an edited ROI leaves no unfinished screenshot in the list');
   OpenCapture;AdjustFinalROI;Button('贴到屏幕').Click;Check((HistoryCount=Before+1)and(Editor.Caption='截图 · 拖动图片移动'),'explicit pin commits one final image without creating another pin window');CheckSaved(LastHistoryPath);Picture.OnDblClick(Picture);Check(HistoryCount=Before+1,'copying an already confirmed pin never creates duplicate history');DisposeCapture;Check(HistoryCount=Before+1,'closing a confirmed pin never archives again');
   Before:=HistoryCount;OpenCapture;AdjustFinalROI;Tools.SaveAccepted:=False;Button('保存').Click;Check(HistoryCount=Before,'cancelling Save As does not mark the capture completed');CheckCaptureBlocked('cancelled Save As');Button('贴到屏幕').Click;Check(HistoryCount=Before+1,'a later final pin can still save after cancelled Save As');I:=Tools.Selectors;Tools.Choice:=1;Tools.Capture(nil);Check(Tools.Selectors=I+1,'a confirmed floating pin allows the next screenshot session');DisposeCapture;
   Before:=HistoryCount;OpenCapture;AdjustFinalROI;Tools.SaveAccepted:=True;Tools.SavePath:=Base+'\shots\explicit-final.png';Button('保存').Click;Check((HistoryCount=Before+1)and(LastHistoryPath=Tools.SavePath),'explicit Save As retains its chosen archive path');CheckSaved(Tools.SavePath);CheckCaptureBlocked('saved but still editable capture');Picture.OnDblClick(Picture);Application.ProcessMessages;Editor:=nil;Check(HistoryCount=Before+1,'copy after successful Save As does not create a duplicate anonymous archive');
   Before:=HistoryCount;OpenCapture;AdjustFinalROI;Tools.SavePath:=Base+'\shots\before-further-edits.png';Button('保存').Click;Key:=Ord('Z');Editor.OnKeyDown(Editor,Key,[ssCtrl]);SyncGeometry;Expected.Canvas.CopyRect(Types.Rect(0,0,240,140),Source.Canvas,Types.Rect(100,100,340,240));Picture.OnDblClick(Picture);Application.ProcessMessages;Editor:=nil;
   Check(HistoryCount=Before+2,'editing after a named snapshot archives the changed final image instead of dropping it');CheckSaved(LastHistoryPath);
   Config.SaveScreenshotHistory:=False;SaveToolsConfig(Config);Tools.Reload;Before:=HistoryCount;OpenCapture;AdjustFinalROI;Button('贴到屏幕').Click;Picture.OnDblClick(Picture);Check(HistoryCount=Before,'disabled history suppresses both final pin and later copy archives');DisposeCapture;
   OpenCapture;AdjustFinalROI;Tools.SavePath:=Base+'\shots\explicit-history-disabled.png';Button('保存').Click;Check(HistoryCount=Before+1,'explicit Save As remains available while automatic history is disabled');CheckSaved(Tools.SavePath);DisposeCapture;
   Before:=HistoryCount;Config.SaveScreenshotHistory:=True;SaveToolsConfig(Config);Tools.Reload;Tools.Choice:=1;Tools.Capture(nil);Check(HistoryCount=Before,'cancelling the initial selector also produces no history');
   Check(TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'all integration windows and desktop services remain isolated');WriteLn('PASS ',Checks,' final screenshot history and completion checks');
  finally DisposeCapture;Tools.Free;Owner.Free;PNG.Free;Expected.Free;Source.Free;UninstallWorkspaceWindowIsolation;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
 except on E:Exception do begin WriteLn('FAIL ',E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
