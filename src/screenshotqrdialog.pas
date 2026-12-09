unit ScreenshotQRDialog;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Forms,Graphics,Controls,StdCtrls,QRDecoder;
type
 TQRCodeResultForm=class(TForm)
 private
  FWorker:TThread;FClosing,FDecoding:Boolean;FResults:TQRCodeResults;
  FChoices:TListBox;FText:TMemo;FStatus:TLabel;FCopy,FOpen:TButton;
  procedure Finished(Sender:TObject);
  procedure ChooseResult(Sender:TObject);
  procedure ResultSelectionChanged(Sender:TObject;User:Boolean);
  procedure CopyResult(Sender:TObject);
  procedure OpenResult(Sender:TObject);
  procedure CloseResult(Sender:TObject);
  procedure Closing(Sender:TObject;var CloseAction:TCloseAction);
 public
  constructor CreateResults(AOwner:TComponent;Image:Graphics.TBitmap;ShowNow:Boolean=True);
  destructor Destroy;override;
  property Decoding:Boolean read FDecoding;
 end;
function QRCodeWebURL(const Text:string):string;
function ShowScreenshotQRCode(Owner:TComponent;Image:Graphics.TBitmap;ShowNow:Boolean=True):TQRCodeResultForm;
implementation
uses Windows,Math,NativeClipboardText,CopyFeedback,NativeErrors,ShellAPI,ExtCtrls,V16Style,I18nUI;
type
 TQRDecodeThread=class(TThread)
 public
  Pixels:TBytes;Width,Height:Integer;Succeeded:Boolean;Results:TQRCodeResults;Error:string;
  procedure Execute;override;
 end;
procedure TQRDecodeThread.Execute;
begin
 try
  if not Terminated then Succeeded:=DecodeQRCodeBGRA(@Pixels[0],Width,Height,Width*4,Results,Error);
 except on E:Exception do begin Succeeded:=False;Error:=E.Message;SetLength(Results,0);end;end;
end;
function QRCodeWebURL(const Text:string):string;
var Lower,Host,Normalized:string;I,Start:Integer;
begin
 Result:='';Normalized:=Trim(Text);Lower:=LowerCase(Normalized);
 if Copy(Lower,1,8)='https://'then Start:=9 else if Copy(Lower,1,7)='http://'then Start:=8 else Exit;
 for I:=1 to Length(Normalized)do if Ord(Normalized[I])<=32 then Exit;
 Host:=Copy(Normalized,Start,MaxInt);I:=Pos('/',Host);if I>0 then SetLength(Host,I-1);
 I:=Pos('?',Host);if I>0 then SetLength(Host,I-1);I:=Pos('#',Host);if I>0 then SetLength(Host,I-1);
 if(Host='')or(Pos('@',Host)>0)then Exit;
 Result:=Normalized;
end;
function SnapshotPixels(Image:Graphics.TBitmap):TBytes;
var DC:HDC;Bitmap:HBITMAP;Old:HGDIOBJ;Info:BITMAPINFO;Bits:Pointer;Bytes:SizeInt;
begin
 Result:=nil;
 if(Image=nil)or(Image.Width<1)or(Image.Height<1)or(Image.Width>MaxQRImageDimension)or(Image.Height>MaxQRImageDimension)or(Int64(Image.Width)*Image.Height>MaxQRImagePixels)then raise Exception.Create(Tr('图片尺寸无效或过大。'));
 Bytes:=SizeInt(Image.Width)*Image.Height*4;FillChar(Info,SizeOf(Info),0);Info.bmiHeader.biSize:=SizeOf(BITMAPINFOHEADER);
 Info.bmiHeader.biWidth:=Image.Width;Info.bmiHeader.biHeight:=-Image.Height;Info.bmiHeader.biPlanes:=1;Info.bmiHeader.biBitCount:=32;Info.bmiHeader.biCompression:=BI_RGB;
 DC:=CreateCompatibleDC(0);Bitmap:=0;Old:=0;
 try
  if DC=0 then RaiseLastOSError;Bitmap:=CreateDIBSection(DC,Info,DIB_RGB_COLORS,Bits,0,0);if Bitmap=0 then RaiseLastOSError;Old:=SelectObject(DC,Bitmap);
  // Read only the caller's bitmap; never acquire the screen DC.
  if not BitBlt(DC,0,0,Image.Width,Image.Height,Image.Canvas.Handle,0,0,SRCCOPY)then RaiseLastOSError;
  GdiFlush;SetLength(Result,Bytes);Move(Bits^,Result[0],Bytes);
 finally if Bitmap<>0 then begin if Old<>0 then SelectObject(DC,Old);DeleteObject(Bitmap);end;if DC<>0 then DeleteDC(DC);end;
end;
constructor TQRCodeResultForm.CreateResults(AOwner:TComponent;Image:Graphics.TBitmap;ShowNow:Boolean);
var Footer:TPanel;CloseButton:TButton;Worker:TQRDecodeThread;
begin
 inherited CreateNew(AOwner);Name:='ScreenshotQRCodeResults';Caption:=Tr('识别二维码')+' · '+ProductName;Position:=poScreenCenter;BorderStyle:=bsSizeable;ShowInTaskbar:=stNever;
 PopupMode:=pmExplicit;if AOwner is TCustomForm then begin PopupParent:=TCustomForm(AOwner);Position:=poOwnerFormCenter;end;
 ClientWidth:=460;ClientHeight:=320;Constraints.MinWidth:=360;Constraints.MinHeight:=240;Font.Name:='Microsoft YaHei UI';Font.Height:=-12;Color:=V16Background;
 FStatus:=TLabel.Create(Self);FStatus.Parent:=Self;FStatus.Name:='QRCodeStatus';FStatus.Align:=alTop;FStatus.BorderSpacing.Around:=12;FStatus.Height:=22;FStatus.Caption:=Tr('正在识别…');FStatus.Font.Color:=V16Muted;
 FChoices:=TListBox.Create(Self);FChoices.Parent:=Self;FChoices.Name:='QRCodeChoices';FChoices.Top:=40;FChoices.Align:=alTop;FChoices.Height:=56;FChoices.BorderSpacing.Left:=12;FChoices.BorderSpacing.Right:=12;FChoices.OnSelectionChange:=@ResultSelectionChanged;FChoices.OnClick:=@ChooseResult;FChoices.Visible:=False;
 Footer:=TPanel.Create(Self);Footer.Parent:=Self;Footer.Align:=alBottom;Footer.SetBounds(0,ClientHeight-48,ClientWidth,48);Footer.BevelOuter:=bvNone;Footer.Color:=V16Background;
 FCopy:=TV16Button.Create(Self);FCopy.Parent:=Footer;FCopy.Name:='QRCodeCopy';FCopy.Caption:=Tr('复制');FCopy.SetBounds(12,9,88,30);FCopy.Enabled:=False;FCopy.OnClick:=@CopyResult;
 FOpen:=TV16Button.Create(Self);FOpen.Parent:=Footer;FOpen.Name:='QRCodeOpenURL';FOpen.Caption:=Tr('打开链接');FOpen.SetBounds(108,9,96,30);FOpen.Enabled:=False;FOpen.OnClick:=@OpenResult;
 CloseButton:=TV16Button.Create(Self);CloseButton.Parent:=Footer;CloseButton.Caption:=Tr('关闭');CloseButton.SetBounds(360,9,88,30);CloseButton.Anchors:=[akTop,akRight];CloseButton.OnClick:=@CloseResult;CloseButton.Cancel:=True;
 FText:=TMemo.Create(Self);FText.Parent:=Self;FText.Name:='QRCodeText';FText.Text:='';FText.Align:=alClient;FText.BorderSpacing.Left:=12;FText.BorderSpacing.Right:=12;FText.BorderSpacing.Bottom:=4;FText.ReadOnly:=True;FText.ScrollBars:=ssAutoBoth;FText.WordWrap:=True;
 OnClose:=@Closing;
 try
  Worker:=TQRDecodeThread.Create(True);FWorker:=Worker;Worker.FreeOnTerminate:=False;Worker.Pixels:=SnapshotPixels(Image);Worker.Width:=Image.Width;Worker.Height:=Image.Height;
  Worker.OnTerminate:=@Finished;FDecoding:=True;Worker.Start;
 except on E:Exception do begin
  // A suspended worker cannot be waited for; release it through Start first.
  if FWorker<>nil then begin FWorker.Terminate;FWorker.Start;FWorker.WaitFor;FreeAndNil(FWorker);end;
  FDecoding:=False;FStatus.Caption:=Tr('识别失败');FText.Text:=E.Message;
 end;end;
 LocalizeUI(Self);
 if ShowNow then Show;
end;
destructor TQRCodeResultForm.Destroy;
begin
 FClosing:=True;
 if FWorker<>nil then begin FWorker.Terminate;FWorker.WaitFor;FreeAndNil(FWorker);end;
 inherited;
end;
procedure TQRCodeResultForm.Finished(Sender:TObject);
var Worker:TQRDecodeThread;I:Integer;
begin
 if FClosing then Exit;FDecoding:=False;Worker:=TQRDecodeThread(Sender);
 if not Worker.Succeeded then begin FStatus.Caption:=Tr('识别失败');FText.Text:=Worker.Error;Exit;end;
 FResults:=Worker.Results;
 if Length(FResults)=0 then begin FStatus.Caption:=Tr('未识别到二维码');FText.Text:=Tr('请确认选区包含清晰、完整的二维码。');Exit;end;
 FStatus.Caption:=Format(Tr('识别到 %d 个二维码'),[Length(FResults)]);
 for I:=0 to High(FResults)do FChoices.Items.Add(Tr('二维码 ')+IntToStr(I+1));FChoices.Visible:=Length(FResults)>1;FChoices.ItemIndex:=0;ChooseResult(nil);
end;
procedure TQRCodeResultForm.ChooseResult(Sender:TObject);
var Index:Integer;
begin
 Index:=FChoices.ItemIndex;if(Index<0)or(Index>=Length(FResults))then Exit;
 FText.Text:=string(FResults[Index].Text);FCopy.Enabled:=FText.Text<>'';FOpen.Enabled:=QRCodeWebURL(string(FResults[Index].Text))<>'';
end;
procedure TQRCodeResultForm.ResultSelectionChanged(Sender:TObject;User:Boolean);
begin ChooseResult(Sender);end;
procedure TQRCodeResultForm.CopyResult(Sender:TObject);
var Index:Integer;
begin
 Index:=FChoices.ItemIndex;if(Index<0)or(Index>=Length(FResults))then Exit;
 try WriteClipboardText(Handle,string(FResults[Index].Text));ShowCopyFeedback(Self,True);
 except on E:Exception do ShowCopyFeedback(Self,False,NativeExceptionMessage(E));end;
end;
procedure TQRCodeResultForm.OpenResult(Sender:TObject);
var Index:Integer;URL:string;WideURL:UnicodeString;
begin
 Index:=FChoices.ItemIndex;if(Index<0)or(Index>=Length(FResults))then Exit;URL:=QRCodeWebURL(string(FResults[Index].Text));if URL=''then Exit;
 WideURL:=UTF8Decode(URL);ShellExecuteW(Handle,'open',PWideChar(WideURL),nil,nil,SW_SHOWNORMAL);
end;
procedure TQRCodeResultForm.CloseResult(Sender:TObject);begin Close;end;
procedure TQRCodeResultForm.Closing(Sender:TObject;var CloseAction:TCloseAction);begin CloseAction:=caFree;end;
function ShowScreenshotQRCode(Owner:TComponent;Image:Graphics.TBitmap;ShowNow:Boolean):TQRCodeResultForm;
begin Result:=TQRCodeResultForm.CreateResults(Owner,Image,ShowNow);end;
procedure CloseOutstandingResults;
var I:Integer;
begin
 // Join decoders before QRDecoder releases its native library during shutdown.
 for I:=Screen.FormCount-1 downto 0 do if Screen.Forms[I]is TQRCodeResultForm then Screen.Forms[I].Free;
end;
finalization
 CloseOutstandingResults;
end.
