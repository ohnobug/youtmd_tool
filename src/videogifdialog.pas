unit VideoGIFDialog;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Types,SyncObjs,Forms,Controls,Graphics,StdCtrls,ExtCtrls,
 NativeVideoReader,VideoGIF,V16Style;

type
 TVideoGIFPreviewWorker=class(TThread)
 private
  FLock:TCriticalSection;FWake:TEvent;FSource,FError:string;
  FInfo:TNativeVideoInfo;FFrame:TNativeVideoFrame;
  FInfoReady,FFinished,FBusy:Boolean;FRequested,FProcessed,FPublished,FWorking:QWord;
  FTimeMS:Int64;FOptions:TVideoGIFOptions;FQuantized:Boolean;
  function Cancelled:Boolean;
 protected procedure Execute;override;
 public
  constructor Create(const Source:string);
  destructor Destroy;override;
  procedure Request(MS:Int64;const Options:TVideoGIFOptions;Quantized:Boolean);
  procedure Stop;
  procedure Snapshot(out Info:TNativeVideoInfo;out InfoReady:Boolean;
   out Frame:TNativeVideoFrame;out Serial:QWord;out Busy,IsFinished:Boolean;out Error:string);
 end;

 TVideoGIFDialog=class(TForm)
 private
  FSource:string;FWorker:TVideoGIFPreviewWorker;FJob:TVideoGIFJob;
  FInfo:TNativeVideoInfo;FFrame:TNativeVideoFrame;FSerial:QWord;
  FReady,FSync,FPlaying,FClosing,FLastJobFinished,FNativeLayoutPending:Boolean;
  FPositionMS,FPlayAnchor,FLastPreviewTime:Int64;FPlayTick:QWord;
  FTimer:TTimer;FPreview:TPaintBox;FProgress:TPaintBox;
  FSourceLabel,FTimeLabel,FRangeLabel,FStatus:TLabel;
  FStart,FEnd,FWidth,FHeight,FOutput:TEdit;FFPS,FColors:TV16Combo;
  FDither,FLoop,FGIFEffect:TV16CheckBox;FTimeline:TV16Slider;
  FPlay,FExport,FClose,FBrowse,FOpen:TV16Button;FOptionsCard:TV16Card;
  FProgressValue:Integer;
  procedure Tick(Sender:TObject);
  procedure DialogShown(Sender:TObject);procedure SyncNativeCombos;
  procedure PaintPreview(Sender:TObject);procedure PaintProgress(Sender:TObject);
  procedure PlayClick(Sender:TObject);procedure TimelineChanged(Sender:TObject);
  procedure OptionsChanged(Sender:TObject);procedure WidthChanged(Sender:TObject);procedure HeightChanged(Sender:TObject);
  procedure BrowseClick(Sender:TObject);procedure ExportClick(Sender:TObject);procedure CloseClick(Sender:TObject);procedure OpenClick(Sender:TObject);
  procedure QueryClose(Sender:TObject;var CanClose:Boolean);
  procedure DialogKey(Sender:TObject;var Key:Word;Shift:TShiftState);
  procedure SetStatus(const Value:string;Failure:Boolean=False);
  procedure InitializeSource;
  procedure RequestPreview;
  procedure UpdateTime;
  procedure SetExporting(Value:Boolean);
  function BuildOptions(out Options:TVideoGIFOptions;out Error:string):Boolean;
  function WorkersFinished:Boolean;
 public
  constructor CreateForVideo(AOwner:TComponent;const FileName:string);
  destructor Destroy;override;
  procedure AutoAdjustLayout(AMode:TLayoutAdjustmentPolicy;const AFromPPI,AToPPI,AOldFormWidth,ANewFormWidth:Integer);override;
  procedure RequestClose;
  property SourceReady:Boolean read FReady;
  property SourceInfo:TNativeVideoInfo read FInfo;
  property PreviewFrame:TNativeVideoFrame read FFrame;
  property PositionMS:Int64 read FPositionMS;
  property Playing:Boolean read FPlaying;
  property Closing:Boolean read FClosing;
  function CurrentOptions(out Options:TVideoGIFOptions;out Error:string):Boolean;
  function ExportStatus:TVideoGIFStatus;
 end;

function FormatVideoGIFTime(MS:Int64):string;
function TryVideoGIFTime(const Text:string;out MS:Int64):Boolean;
function AvailableVideoGIFPath(const FileName:string):string;
function VideoGIFPreviewTime(MS:Int64;const Options:TVideoGIFOptions):Int64;
procedure ShowVideoGIFDialog(Owner:TComponent;const FileName:string);

implementation
uses Windows,Math,Dialogs,ShellApi,LazFileUtils,LCLType,AppLanguage,I18nUI,VideoGIFConfig;
var ActiveVideoGIFDialog:TVideoGIFDialog=nil;

function VideoGIFPreviewTime(MS:Int64;const Options:TVideoGIFOptions):Int64;
var Duration,TotalCS,Total,Index:Int64;
begin
 Duration:=Options.EndMS-Options.StartMS;if(Duration<20)or(Options.FPS<1)then Exit(Options.StartMS);
 TotalCS:=(Duration+5)div 10;Total:=Max(Int64(1),Min((Duration*Options.FPS+500)div 1000,TotalCS div 2));
 Index:=EnsureRange((MS-Options.StartMS)*Total div Duration,Int64(0),Total-1);
 Result:=Options.StartMS+(Index*Duration)div Total;
end;

function AvailableVideoGIFPath(const FileName:string):string;
var I:Integer;Stem,Extension:string;
begin
 Result:=FileName;Stem:=ChangeFileExt(FileName,'');Extension:=ExtractFileExt(FileName);I:=2;
 while FileExistsUTF8(Result)do begin Result:=Stem+' ('+IntToStr(I)+')'+Extension;Inc(I);end;
end;

function FormatVideoGIFTime(MS:Int64):string;
begin
 MS:=Max(Int64(0),MS);
 Result:=Format('%.2d:%.2d:%.2d.%.3d',[MS div 3600000,(MS div 60000)mod 60,(MS div 1000)mod 60,MS mod 1000]);
end;

function TryVideoGIFTime(const Text:string;out MS:Int64):Boolean;
var Parts:TStringList;S,Fraction:string;H,M,Sec,Millis:Int64;P,I:Integer;
begin
 Result:=False;MS:=0;S:=Trim(Text);if(S='')or(Length(S)>24)then Exit;
 for I:=1 to Length(S)do if not(S[I]in['0'..'9',':','.'])then Exit;
 Parts:=TStringList.Create;
 try
  Parts.StrictDelimiter:=True;Parts.Delimiter:=':';Parts.DelimitedText:=S;
  if Parts.Count<>3 then Exit;
  if not TryStrToInt64(Parts[0],H)or not TryStrToInt64(Parts[1],M)then Exit;
  S:=Parts[2];P:=Pos('.',S);Millis:=0;
  if P>0 then begin
   Fraction:=Copy(S,P+1,Length(S));S:=Copy(S,1,P-1);
   if(Length(Fraction)<1)or(Length(Fraction)>3)then Exit;
   while Length(Fraction)<3 do Fraction:=Fraction+'0';
   if not TryStrToInt64(Fraction,Millis)then Exit;
  end;
  if not TryStrToInt64(S,Sec)or(H<0)or(H>9999)or(M<0)or(M>59)or(Sec<0)or(Sec>59)then Exit;
  MS:=((H*60+M)*60+Sec)*1000+Millis;Result:=True;
 finally Parts.Free;end;
end;

constructor TVideoGIFPreviewWorker.Create(const Source:string);
begin
 inherited Create(True);FreeOnTerminate:=False;FSource:=Source;
 FLock:=SyncObjs.TCriticalSection.Create;FWake:=TEvent.Create(nil,False,False,'');
end;
destructor TVideoGIFPreviewWorker.Destroy;
begin Stop;if Suspended then Start;WaitFor;FWake.Free;FLock.Free;inherited;end;
procedure TVideoGIFPreviewWorker.Stop;
begin Terminate;FWake.SetEvent;end;
function TVideoGIFPreviewWorker.Cancelled:Boolean;
begin
 FLock.Acquire;try Result:=Terminated or(FRequested<>FWorking);finally FLock.Release;end;
end;
procedure TVideoGIFPreviewWorker.Request(MS:Int64;const Options:TVideoGIFOptions;Quantized:Boolean);
begin
 FLock.Acquire;
 try Inc(FRequested);FTimeMS:=MS;FOptions:=Options;FQuantized:=Quantized;finally FLock.Release;end;
 FWake.SetEvent;
end;
procedure TVideoGIFPreviewWorker.Snapshot(out Info:TNativeVideoInfo;out InfoReady:Boolean;
 out Frame:TNativeVideoFrame;out Serial:QWord;out Busy,IsFinished:Boolean;out Error:string);
begin
 FLock.Acquire;
 try Info:=FInfo;InfoReady:=FInfoReady;Frame:=FFrame;Serial:=FPublished;
  IsFinished:=FFinished or Self.Finished;
  Busy:=not IsFinished and(FBusy or(FRequested<>FProcessed));Error:=FError;
 finally FLock.Release;end;
end;
procedure TVideoGIFPreviewWorker.Execute;
var Reader:TNativeVideoReader;Frame,Preview:TNativeVideoFrame;Options:TVideoGIFOptions;
 MS:Int64;Work:QWord;Quantized,Pending,OK:Boolean;
begin
 Reader:=nil;
 try
  try
   Reader:=TNativeVideoReader.Create(FSource);
   FLock.Acquire;try FInfo:=Reader.Info;FInfoReady:=True;finally FLock.Release;end;
   while not Terminated do begin
    FWake.WaitFor(100);if Terminated then Break;
    FLock.Acquire;
    try Pending:=FRequested<>FProcessed;Work:=FRequested;FWorking:=Work;
     MS:=FTimeMS;Options:=FOptions;Quantized:=FQuantized;FBusy:=Pending;
    finally FLock.Release;end;
    if not Pending then Continue;
    try
     Frame:=Default(TNativeVideoFrame);Preview:=Default(TNativeVideoFrame);
     OK:=Reader.FrameAt(Min(MS,Reader.Info.DurationMS-1),Frame,@Cancelled);
     if OK and Quantized then OK:=RenderGIFPreview(Frame,Options,Preview,@Cancelled)
     else if OK then Preview:=Frame;
     if not Cancelled then begin
      FLock.Acquire;
      try
       if Work=FRequested then begin
        if OK then begin FFrame:=Preview;FPublished:=Work;FError:='';end
        else FError:=Tr('无法读取此时刻的画面。');
       end;
      finally FLock.Release;end;
     end;
    except
     on E:EVideoCancelled do ;
     on E:Exception do begin FLock.Acquire;try if Work=FRequested then FError:=E.Message;finally FLock.Release;end;end;
    end;
    FLock.Acquire;try FProcessed:=Work;FBusy:=False;finally FLock.Release;end;
    // A request can arrive while the previous frame is being decoded. Events
    // coalesce, so explicitly wake again if that newer request remains pending.
    FLock.Acquire;try Pending:=FRequested<>FProcessed;finally FLock.Release;end;
    if Pending then FWake.SetEvent;
   end;
  except on E:Exception do begin FLock.Acquire;try FError:=E.Message;finally FLock.Release;end;end;
  end;
 finally
  Reader.Free;FLock.Acquire;try FFinished:=True;FBusy:=False;finally FLock.Release;end;
 end;
end;

function AddLabel(Owner:TComponent;Parent:TWinControl;const Name,Text:string;X,Y,W,H:Integer;Muted:Boolean=False):TLabel;
begin
 Result:=TLabel.Create(Owner);Result.Parent:=Parent;Result.Name:=Name;Result.AutoSize:=False;
 Result.Caption:=Tr(Text);Result.SetBounds(X,Y,W,H);Result.Font.Color:=V16Text;
 if Muted then Result.Font.Color:=V16Muted;
 Result.Layout:=tlCenter;Result.ShowAccelChar:=False;
end;
function AddButton(Owner:TComponent;Parent:TWinControl;const Name,Text:string;X,Y,W,H:Integer;Handler:TNotifyEvent):TV16Button;
begin
 Result:=TV16Button.Create(Owner);Result.Parent:=Parent;Result.Name:=Name;
 Result.Caption:=Tr(Text);Result.SetBounds(X,Y,W,H);Result.OnClick:=Handler;
end;
function AddCheck(Owner:TComponent;Parent:TWinControl;const Name,Text:string;X,Y,W:Integer;Handler:TNotifyEvent):TV16CheckBox;
begin
 Result:=TV16CheckBox.Create(Owner);Result.Parent:=Parent;Result.Name:=Name;
 Result.Caption:=Tr(Text);Result.SetBounds(X,Y,W,24);Result.OnChange:=Handler;
end;

constructor TVideoGIFDialog.CreateForVideo(AOwner:TComponent;const FileName:string);
var PreviewCard:TV16Card;Title:TLabel;I:Integer;Prefs:TVideoGIFPreferences;ParentControl:TWinControl;
begin
 inherited CreateNew(AOwner);Name:='VideoGIFDialog';FSource:=FileName;
 Caption:=Tr('转为 GIF')+' · '+ProductName;BorderStyle:=bsDialog;ShowInTaskbar:=stNever;
 PopupMode:=pmExplicit;Position:=poScreenCenter;
 if AOwner is TWinControl then begin
  ParentControl:=TWinControl(AOwner);
  while ParentControl.Parent<>nil do ParentControl:=ParentControl.Parent;
  if ParentControl is TCustomForm then begin PopupParent:=TCustomForm(ParentControl);Position:=poOwnerFormCenter;end;
 end;
 ClientWidth:=704;ClientHeight:=500;Color:=V16Background;Font.Name:=UIFontName;Font.Height:=-13;
 KeyPreview:=True;OnKeyDown:=@DialogKey;OnCloseQuery:=@QueryClose;OnShow:=@DialogShown;
 Title:=AddLabel(Self,Self,'GIFTitle','转为 GIF',14,9,250,26);Title.Font.Style:=[fsBold];Title.Font.Height:=-17;
 FSourceLabel:=AddLabel(Self,Self,'GIFSource',ExtractFileName(FileName),276,11,414,24,True);
 FSourceLabel.Hint:=FileName;FSourceLabel.ShowHint:=True;
 PreviewCard:=V16Card(Self,Self,Types.Rect(12,46,426,379));PreviewCard.Name:='GIFPreviewCard';
 FPreview:=TPaintBox.Create(Self);FPreview.Parent:=PreviewCard;FPreview.Name:='GIFPreview';
 FPreview.SetBounds(12,12,390,220);FPreview.OnPaint:=@PaintPreview;
 FPlay:=AddButton(Self,PreviewCard,'GIFPlay','播放',12,242,120,29,@PlayClick);FPlay.Enabled:=False;
 FTimeLabel:=AddLabel(Self,PreviewCard,'GIFPosition','00:00:00.000 / 00:00:00.000',140,243,262,27,True);
 FTimeline:=TV16Slider.Create(Self);FTimeline.Parent:=PreviewCard;FTimeline.Name:='GIFTimeline';
 FTimeline.Min:=0;FTimeline.Max:=10000;FTimeline.SetBounds(12,276,390,20);FTimeline.OnChange:=@TimelineChanged;FTimeline.Enabled:=False;
 FGIFEffect:=AddCheck(Self,PreviewCard,'GIFEffect','GIF 效果',12,302,142,@OptionsChanged);FGIFEffect.Checked:=True;
 FRangeLabel:=AddLabel(Self,PreviewCard,'GIFRange','正在读取视频…',162,302,240,24,True);
 FRangeLabel.Alignment:=taRightJustify;
 FOptionsCard:=V16Card(Self,Self,Types.Rect(438,46,692,379));FOptionsCard.Name:='GIFOptions';
 AddLabel(Self,FOptionsCard,'GIFStartLabel','开始时间',12,8,226,23);
 FStart:=V16Edit(Self,FOptionsCard,'00:00:00.000',12,33,230);FStart.Name:='GIFStart';FStart.OnChange:=@OptionsChanged;
 AddLabel(Self,FOptionsCard,'GIFEndLabel','结束时间',12,66,226,23);
 FEnd:=V16Edit(Self,FOptionsCard,'00:00:00.000',12,91,230);FEnd.Name:='GIFEnd';FEnd.OnChange:=@OptionsChanged;
 AddLabel(Self,FOptionsCard,'GIFWidthLabel','宽度',12,128,106,20);
 AddLabel(Self,FOptionsCard,'GIFHeightLabel','高度',132,128,110,20);
 FWidth:=V16Edit(Self,FOptionsCard,'640',12,150,110);FWidth.Name:='GIFWidth';FWidth.NumbersOnly:=True;FWidth.OnChange:=@WidthChanged;
 FHeight:=V16Edit(Self,FOptionsCard,'360',132,150,110);FHeight.Name:='GIFHeight';FHeight.NumbersOnly:=True;FHeight.OnChange:=@HeightChanged;
 Title:=AddLabel(Self,FOptionsCard,'GIFFPSLabel','FPS',12,190,106,20);Title.Hint:=Tr('帧率');Title.ShowHint:=True;
 AddLabel(Self,FOptionsCard,'GIFColorsLabel','颜色（画质）',132,190,110,20);
 FFPS:=TV16Combo.Create(Self);FFPS.Parent:=FOptionsCard;FFPS.Name:='GIFFPS';FFPS.Style:=csDropDownList;
 FFPS.SetBounds(12,213,110,31);FFPS.Items.CommaText:='1,2,5,10,12,15,20,24,25,30,50';FFPS.OnChange:=@OptionsChanged;
 FColors:=TV16Combo.Create(Self);FColors.Parent:=FOptionsCard;FColors.Name:='GIFColors';FColors.Style:=csDropDownList;
 FColors.SetBounds(132,213,110,31);FColors.Items.CommaText:='64,128,256';FColors.OnChange:=@OptionsChanged;
 FDither:=AddCheck(Self,FOptionsCard,'GIFDither','抖动',12,254,230,@OptionsChanged);
 FDither.Hint:=Tr('减少渐变色带，可能增加文件大小。');FDither.ShowHint:=True;
 FLoop:=AddCheck(Self,FOptionsCard,'GIFLoop','循环播放',12,289,230,@OptionsChanged);
 AddLabel(Self,Self,'GIFOutputLabel','输出文件',14,389,200,22);
 FOutput:=V16Edit(Self,Self,'',12,414,494);FOutput.Name:='GIFOutput';
 FBrowse:=AddButton(Self,Self,'GIFBrowse','另存为…',516,414,176,31,@BrowseClick);
 FProgress:=TPaintBox.Create(Self);FProgress.Parent:=Self;FProgress.Name:='GIFProgress';FProgress.SetBounds(14,454,246,4);FProgress.OnPaint:=@PaintProgress;
 FStatus:=AddLabel(Self,Self,'GIFStatus','正在读取视频…',14,464,246,26,True);
 FOpen:=AddButton(Self,Self,'GIFOpenFolder','打开文件夹',272,460,150,30,@OpenClick);FOpen.Visible:=False;
 FClose:=AddButton(Self,Self,'GIFClose','关闭',432,460,100,30,@CloseClick);
 FExport:=AddButton(Self,Self,'GIFExport','导出 GIF',542,460,150,30,@ExportClick);FExport.Primary:=True;FExport.Enabled:=False;
 FSync:=True;
 try
  Prefs:=LoadVideoGIFPreferences;
  FWidth.Text:=IntToStr(Prefs.Width);FDither.Checked:=Prefs.Dither;FLoop.Checked:=Prefs.Loop;
  I:=FFPS.Items.IndexOf(IntToStr(Prefs.FPS));if I<0 then I:=FFPS.Items.Add(IntToStr(Prefs.FPS));FFPS.ItemIndex:=I;
  FColors.ItemIndex:=FColors.Items.IndexOf(IntToStr(Prefs.Colors));
  if(Prefs.OutputDirectory='')or not DirectoryExistsUTF8(Prefs.OutputDirectory)then Prefs.OutputDirectory:=ExtractFileDir(FileName);
  FOutput.Text:=AvailableVideoGIFPath(IncludeTrailingPathDelimiter(Prefs.OutputDirectory)+ChangeFileExt(ExtractFileName(FileName),'.gif'));
 finally FSync:=False;end;
 AutoAdjustLayout(lapAutoAdjustForDPI,96,Screen.PixelsPerInch,1,1);LocalizeUI(Self);
 FTimer:=TTimer.Create(Self);FTimer.Enabled:=False;FTimer.Interval:=30;FTimer.OnTimer:=@Tick;
 FWorker:=TVideoGIFPreviewWorker.Create(FileName);FWorker.Start;FTimer.Enabled:=True;
end;

destructor TVideoGIFDialog.Destroy;
begin
 if FTimer<>nil then FTimer.Enabled:=False;
 // Normal window closing first polls completion without blocking the UI. A
 // caller that frees a still-hidden form directly must also release its workers.
 if FWorker<>nil then FWorker.Stop;
 if FJob<>nil then FJob.Cancel;
 FreeAndNil(FWorker);FreeAndNil(FJob);inherited;
end;
procedure TVideoGIFDialog.AutoAdjustLayout(AMode:TLayoutAdjustmentPolicy;const AFromPPI,AToPPI,AOldFormWidth,ANewFormWidth:Integer);
begin
 inherited AutoAdjustLayout(AMode,AFromPPI,AToPPI,AOldFormWidth,ANewFormWidth);
 if(AMode=lapAutoAdjustForDPI)and(FFPS<>nil)and(FColors<>nil)then begin
  // Win32 dropdowns can restore their cached pre-scale bounds when their
  // native fixed height changes. Reapply the logical bounds after LCL scaling.
  FFPS.LayoutDPI:=AToPPI;FColors.LayoutDPI:=AToPPI;
  FFPS.SetBounds(MulDiv(12,AToPPI,96),MulDiv(213,AToPPI,96),MulDiv(110,AToPPI,96),MulDiv(31,AToPPI,96));
  FColors.SetBounds(MulDiv(132,AToPPI,96),MulDiv(213,AToPPI,96),MulDiv(110,AToPPI,96),MulDiv(31,AToPPI,96));
  SyncNativeCombos;FNativeLayoutPending:=True;
 end;
end;
procedure TVideoGIFDialog.SyncNativeCombos;
 procedure Sync(C:TV16Combo);
 begin
  if(C=nil)or not C.HandleAllocated then Exit;
  // WM_SETFONT can restore Win32's shorter default selection field even when
  // the LCL bounds are already correct. Update both the selection and HWND.
  SendMessageW(C.Handle,CB_SETITEMHEIGHT,WPARAM(-1),Max(10,C.Height-6));
  SetWindowPos(C.Handle,0,C.Left,C.Top,C.Width,C.Height,SWP_NOACTIVATE or SWP_NOZORDER);
 end;
begin Sync(FFPS);Sync(FColors);end;
procedure TVideoGIFDialog.DialogShown(Sender:TObject);
begin SyncNativeCombos;FNativeLayoutPending:=True;end;
procedure TVideoGIFDialog.SetStatus(const Value:string;Failure:Boolean);
begin
 FStatus.Caption:=Value;FStatus.Hint:=Value;FStatus.ShowHint:=True;
 if Failure then FStatus.Font.Color:=TColor($4544EF)else FStatus.Font.Color:=V16Muted;
end;
procedure TVideoGIFDialog.InitializeSource;
var W,H:Integer;
begin
 FReady:=True;FSync:=True;FLastPreviewTime:=-1;
 try
  W:=EnsureRange(StrToIntDef(FWidth.Text,640),1,Min(4096,FInfo.Width));
  H:=Max(1,Round(W*Double(FInfo.Height)/FInfo.Width));
  if H>4096 then begin H:=4096;W:=Max(1,Round(H*Double(FInfo.Width)/FInfo.Height));end;
  FWidth.Text:=IntToStr(W);FHeight.Text:=IntToStr(H);
  FStart.Text:=FormatVideoGIFTime(0);FEnd.Text:=FormatVideoGIFTime(FInfo.DurationMS);
 finally FSync:=False;end;
 FPlay.Enabled:=True;FTimeline.Enabled:=True;FExport.Enabled:=True;
 FSourceLabel.Caption:=ExtractFileName(FSource)+' · '+IntToStr(FInfo.Width)+' × '+IntToStr(FInfo.Height);
 FRangeLabel.Caption:=Tr('保持原始比例');SetStatus(Tr('就绪'));UpdateTime;RequestPreview;
end;
function TVideoGIFDialog.BuildOptions(out Options:TVideoGIFOptions;out Error:string):Boolean;
begin
 Options:=Default(TVideoGIFOptions);Error:='';Result:=False;
 if not FReady then begin Error:=Tr('正在读取视频…');Exit;end;
 if not TryVideoGIFTime(FStart.Text,Options.StartMS)or not TryVideoGIFTime(FEnd.Text,Options.EndMS)then begin Error:=Tr('时间格式为 时:分:秒.毫秒。');Exit;end;
 if(Options.StartMS<0)or(Options.EndMS>FInfo.DurationMS)or(Options.EndMS<=Options.StartMS)then begin Error:=Tr('结束时间需晚于开始时间，且不超过视频时长。');Exit;end;
 Options.Width:=StrToIntDef(FWidth.Text,0);Options.Height:=StrToIntDef(FHeight.Text,0);
 Options.FPS:=StrToIntDef(FFPS.Text,0);Options.Colors:=StrToIntDef(FColors.Text,0);
 Options.Dither:=FDither.Checked;Options.Loop:=FLoop.Checked;
 if(Options.Width<1)or(Options.Width>4096)or(Options.Height<1)or(Options.Height>4096)then begin Error:=Tr('宽度和高度需在 1–4096 像素之间。');Exit;end;
 if Abs(Int64(Options.Width)*FInfo.Height-Int64(Options.Height)*FInfo.Width)>Max(FInfo.Width,FInfo.Height)then begin Error:=Tr('尺寸需保持原始比例。');Exit;end;
 if(Options.FPS<1)or(Options.FPS>50)or((Options.Colors<>64)and(Options.Colors<>128)and(Options.Colors<>256))then begin Error:=Tr('GIF 输出参数无效。');Exit;end;
 Result:=ValidateVideoGIFOptions(FInfo,Options,Error);
end;
function TVideoGIFDialog.CurrentOptions(out Options:TVideoGIFOptions;out Error:string):Boolean;
begin Result:=BuildOptions(Options,Error);end;
procedure TVideoGIFDialog.RequestPreview;
var Options:TVideoGIFOptions;Error:string;Time:Int64;
begin
 if FSync or FClosing or not FReady then Exit;
 if not BuildOptions(Options,Error)then begin SetStatus(Error,True);Exit;end;
 if(FJob<>nil)and not FLastJobFinished then Exit;
 FPositionMS:=EnsureRange(FPositionMS,Options.StartMS,Options.EndMS-1);
 Time:=FPositionMS;if FGIFEffect.Checked then Time:=VideoGIFPreviewTime(Time,Options);
 FLastPreviewTime:=Time;FWorker.Request(Time,Options,FGIFEffect.Checked);UpdateTime;
 if FJob=nil then SetStatus(Tr('就绪'));
end;
procedure TVideoGIFDialog.UpdateTime;
begin
 FSync:=True;
 try
  if FInfo.DurationMS>0 then FTimeline.Position:=Round(FPositionMS*10000.0/FInfo.DurationMS);
  FTimeLabel.Caption:=FormatVideoGIFTime(FPositionMS)+' / '+FormatVideoGIFTime(FInfo.DurationMS);
 finally FSync:=False;end;
end;
procedure TVideoGIFDialog.PlayClick(Sender:TObject);
var Options:TVideoGIFOptions;Error:string;
begin
 if not BuildOptions(Options,Error)then begin SetStatus(Error,True);Exit;end;
 FPlaying:=not FPlaying;
 if FPlaying then begin
  if(FPositionMS<Options.StartMS)or(FPositionMS>=Options.EndMS-1)then FPositionMS:=Options.StartMS;
  FPlayAnchor:=FPositionMS;FPlayTick:=GetTickCount64;FPlay.Caption:=Tr('暂停');RequestPreview;
 end else FPlay.Caption:=Tr('播放');
end;
procedure TVideoGIFDialog.TimelineChanged(Sender:TObject);
begin
 if FSync or not FReady then Exit;
 FPositionMS:=Round(FTimeline.Position*Double(FInfo.DurationMS)/10000);
 FPlayAnchor:=FPositionMS;FPlayTick:=GetTickCount64;RequestPreview;
end;
procedure TVideoGIFDialog.OptionsChanged(Sender:TObject);
begin
 if FSync then Exit;
 FPlaying:=False;FPlay.Caption:=Tr('播放');RequestPreview;
end;
procedure TVideoGIFDialog.WidthChanged(Sender:TObject);
var W,H:Integer;
begin
 if FSync or not FReady then Exit;W:=StrToIntDef(FWidth.Text,0);
 if(W>=1)and(W<=4096)then begin
  H:=Max(1,Round(W*Double(FInfo.Height)/FInfo.Width));
  if H<=4096 then begin FSync:=True;try FHeight.Text:=IntToStr(H);finally FSync:=False;end;end;
 end;OptionsChanged(Sender);
end;
procedure TVideoGIFDialog.HeightChanged(Sender:TObject);
var W,H:Integer;
begin
 if FSync or not FReady then Exit;H:=StrToIntDef(FHeight.Text,0);
 if(H>=1)and(H<=4096)then begin
  W:=Max(1,Round(H*Double(FInfo.Width)/FInfo.Height));
  if W<=4096 then begin FSync:=True;try FWidth.Text:=IntToStr(W);finally FSync:=False;end;end;
 end;OptionsChanged(Sender);
end;
procedure TVideoGIFDialog.BrowseClick(Sender:TObject);
var D:TSaveDialog;
begin
 D:=TSaveDialog.Create(Self);
 try D.Title:=Tr('另存为 GIF');D.Filter:='GIF (*.gif)|*.gif';D.DefaultExt:='gif';
  D.FileName:=FOutput.Text;D.Options:=[ofPathMustExist,ofEnableSizing];
  if D.Execute then FOutput.Text:=AvailableVideoGIFPath(D.FileName);
 finally D.Free;end;
end;
procedure TVideoGIFDialog.SetExporting(Value:Boolean);
begin
 FOptionsCard.Enabled:=not Value;FBrowse.Enabled:=not Value;FOutput.ReadOnly:=Value;
 FPlay.Enabled:=not Value and FReady;FTimeline.Enabled:=not Value and FReady;FGIFEffect.Enabled:=not Value;
 FExport.Enabled:=not Value and FReady;
 if Value then begin FClose.Caption:=Tr('取消导出');FOpen.Visible:=False;
  FClose.SetBounds(Scale96ToForm(272),Scale96ToForm(460),Scale96ToForm(260),Scale96ToForm(30));end
 else begin FClose.Caption:=Tr('关闭');
  FClose.SetBounds(Scale96ToForm(432),Scale96ToForm(460),Scale96ToForm(100),Scale96ToForm(30));end;
end;
procedure TVideoGIFDialog.ExportClick(Sender:TObject);
var Options:TVideoGIFOptions;Error,Path:string;Prefs:TVideoGIFPreferences;
begin
 if FClosing or((FJob<>nil)and not FLastJobFinished)then Exit;
 if not BuildOptions(Options,Error)then begin SetStatus(Error,True);Exit;end;
 Path:=Trim(FOutput.Text);
 if(Path='')or(Pos(#0,Path)>0)or not SameText(ExtractFileExt(Path),'.gif')then begin SetStatus(Tr('请选择 .gif 输出文件。'),True);Exit;end;
 if SameFileName(ExpandFileNameUTF8(Path),ExpandFileNameUTF8(FSource))then begin SetStatus(Tr('输出文件不能覆盖原视频。'),True);Exit;end;
 if not DirectoryExistsUTF8(ExtractFileDir(Path))then begin SetStatus(Tr('输出文件夹不存在。'),True);Exit;end;
 if FileExistsUTF8(Path)then begin SetStatus(Tr('目标文件已存在，请选择新的文件名。'),True);Exit;end;
 FPlaying:=False;FPlay.Caption:=Tr('播放');FreeAndNil(FJob);
 try
  FJob:=TVideoGIFJob.Create(FSource,Path,Options);FLastJobFinished:=False;
  FProgressValue:=0;FProgress.Invalidate;SetExporting(True);SetStatus(Tr('正在导出…'));FJob.Start;
  Prefs.Width:=Options.Width;Prefs.FPS:=Options.FPS;Prefs.Colors:=Options.Colors;
  Prefs.Dither:=Options.Dither;Prefs.Loop:=Options.Loop;Prefs.OutputDirectory:=ExtractFileDir(Path);
  try SaveVideoGIFPreferences(Prefs);except on E:Exception do SetStatus(Tr('正在导出…')+' '+E.Message,True);end;
 except on E:Exception do begin FreeAndNil(FJob);FLastJobFinished:=True;SetExporting(False);SetStatus(E.Message,True);end;end;
end;
procedure TVideoGIFDialog.CloseClick(Sender:TObject);
begin
 if(FJob<>nil)and not FLastJobFinished then begin FJob.Cancel;FClose.Enabled:=False;SetStatus(Tr('正在取消…'));end
 else RequestClose;
end;
procedure TVideoGIFDialog.OpenClick(Sender:TObject);
var Status:TVideoGIFStatus;Directory:string;
begin
 Status:=ExportStatus;if Status.State<>gsSucceeded then Exit;Directory:=ExtractFileDir(Status.OutputPath);
 if Directory<>'' then ShellExecuteW(Handle,'open',PWideChar(UTF8Decode(Directory)),nil,nil,SW_SHOWNORMAL);
end;
function TVideoGIFDialog.ExportStatus:TVideoGIFStatus;
begin
 Result:=Default(TVideoGIFStatus);if FJob<>nil then FJob.Snapshot(Result);
end;
function TVideoGIFDialog.WorkersFinished:Boolean;
var Info:TNativeVideoInfo;Frame:TNativeVideoFrame;Ready,Busy,Done:Boolean;Serial:QWord;Error:string;Status:TVideoGIFStatus;
begin
 Done:=True;if FWorker<>nil then FWorker.Snapshot(Info,Ready,Frame,Serial,Busy,Done,Error);
 Status:=ExportStatus;Result:=Done and((FJob=nil)or Status.Finished);
end;
procedure TVideoGIFDialog.RequestClose;
begin
 FClosing:=True;FPlaying:=False;FPlay.Enabled:=False;FExport.Enabled:=False;FClose.Enabled:=False;
 if FWorker<>nil then FWorker.Stop;if FJob<>nil then FJob.Cancel;
 SetStatus(Tr('正在关闭…'));
 if WorkersFinished then begin ModalResult:=mrClose;Close;end;
end;
procedure TVideoGIFDialog.QueryClose(Sender:TObject;var CanClose:Boolean);
begin
 CanClose:=WorkersFinished;
 if not CanClose then RequestClose;
end;
procedure TVideoGIFDialog.DialogKey(Sender:TObject;var Key:Word;Shift:TShiftState);
begin
 if(Key=VK_ESCAPE)and(Shift=[])then begin RequestClose;Key:=0;end;
end;
procedure TVideoGIFDialog.Tick(Sender:TObject);
var Info:TNativeVideoInfo;Frame:TNativeVideoFrame;Ready,Busy,Done:Boolean;Serial:QWord;
 Error:string;Status:TVideoGIFStatus;Options:TVideoGIFOptions;Time:Int64;
begin
 if FNativeLayoutPending and Visible then begin FNativeLayoutPending:=False;SyncNativeCombos;end;
 FWorker.Snapshot(Info,Ready,Frame,Serial,Busy,Done,Error);
 if FClosing then begin if WorkersFinished then begin FTimer.Enabled:=False;ModalResult:=mrClose;Close;end;Exit;end;
 if Ready and not FReady then begin FInfo:=Info;InitializeSource;end;
 if Serial<>FSerial then begin FSerial:=Serial;FFrame:=Frame;FPreview.Invalidate;end;
 if(Error<>'')and not FPlaying and((FJob=nil)or FLastJobFinished)then SetStatus(Error,True);
 if Done and not Ready then begin FRangeLabel.Caption:=Tr('无法读取视频');FExport.Enabled:=False;FPlay.Enabled:=False;end;
 if FPlaying and FReady and BuildOptions(Options,Error)then begin
  Time:=FPlayAnchor+Int64(GetTickCount64-FPlayTick);
  if Time>=Options.EndMS then begin
   if FLoop.Checked then begin Time:=Options.StartMS+(Time-Options.StartMS)mod(Options.EndMS-Options.StartMS);FPlayAnchor:=Time;FPlayTick:=GetTickCount64;end
   else begin Time:=Options.EndMS-1;FPlaying:=False;FPlay.Caption:=Tr('播放');end;
  end;
  FPositionMS:=Time;UpdateTime;
  if FGIFEffect.Checked then Time:=VideoGIFPreviewTime(Time,Options);
  if not Busy and(Time<>FLastPreviewTime)then begin FLastPreviewTime:=Time;FWorker.Request(Time,Options,FGIFEffect.Checked);end;
 end;
 if FJob<>nil then begin
  FJob.Snapshot(Status);
  if FProgressValue<>EnsureRange(Status.Progress,0,100)then begin FProgressValue:=EnsureRange(Status.Progress,0,100);FProgress.Invalidate;end;
  if Status.Finished and not FLastJobFinished then begin
   FLastJobFinished:=True;SetExporting(False);FClose.Enabled:=True;
   case Status.State of
    gsSucceeded:begin SetStatus(Tr('导出完成'));FOpen.Visible:=True;FExport.Caption:=Tr('再次导出');end;
    gsCancelled:SetStatus(Tr('已取消导出'));
    gsFailed:SetStatus(Status.Error,True);
   end;
  end else if not Status.Finished and FClose.Enabled then SetStatus(Tr('正在导出…')+' '+IntToStr(Status.Progress)+'%');
 end;
end;
procedure TVideoGIFDialog.PaintProgress(Sender:TObject);
var R:TRect;
begin
 R:=FProgress.ClientRect;FProgress.Canvas.Brush.Color:=V16Border;FProgress.Canvas.FillRect(R);
 R.Right:=Round(R.Right*FProgressValue/100);FProgress.Canvas.Brush.Color:=V16Blue;FProgress.Canvas.FillRect(R);
end;
procedure TVideoGIFDialog.PaintPreview(Sender:TObject);
var C:TCanvas;R:TRect;B:Windows.TBitmapInfo;W,H,X,Y,Mode:Integer;
begin
 C:=FPreview.Canvas;R:=FPreview.ClientRect;C.Brush.Color:=TColor($241D18);C.FillRect(R);
 if(FFrame.Width>0)and(FFrame.Height>0)and(FFrame.Stride=FFrame.Width*4)and
  (Length(FFrame.Pixels)>=Int64(FFrame.Stride)*FFrame.Height)then begin
  W:=FPreview.Width;H:=Round(W*Double(FFrame.Height)/FFrame.Width);
  if H>FPreview.Height then begin H:=FPreview.Height;W:=Round(H*Double(FFrame.Width)/FFrame.Height);end;
  X:=(FPreview.Width-W)div 2;Y:=(FPreview.Height-H)div 2;
  FillChar(B,SizeOf(B),0);B.bmiHeader.biSize:=SizeOf(Windows.TBitmapInfoHeader);
  B.bmiHeader.biWidth:=FFrame.Width;B.bmiHeader.biHeight:=-FFrame.Height;B.bmiHeader.biPlanes:=1;B.bmiHeader.biBitCount:=32;B.bmiHeader.biCompression:=BI_RGB;
  Mode:=SetStretchBltMode(C.Handle,HALFTONE);SetBrushOrgEx(C.Handle,0,0,nil);
  Windows.StretchDIBits(C.Handle,X,Y,W,H,0,0,FFrame.Width,FFrame.Height,@FFrame.Pixels[0],B,DIB_RGB_COLORS,SRCCOPY);SetStretchBltMode(C.Handle,Mode);
 end else begin
  C.Font.Assign(Font);C.Font.Color:=clWhite;
  if FReady then V16TextOut(C,Tr('正在准备预览…'),R,DT_CENTER or DT_VCENTER or DT_SINGLELINE)
  else V16TextOut(C,Tr('正在读取视频…'),R,DT_CENTER or DT_VCENTER or DT_SINGLELINE);
 end;
end;
procedure ShowVideoGIFDialog(Owner:TComponent;const FileName:string);
var Form:TVideoGIFDialog;
begin
 if ActiveVideoGIFDialog<>nil then begin ActiveVideoGIFDialog.BringToFront;Exit;end;
 Form:=TVideoGIFDialog.CreateForVideo(Owner,FileName);ActiveVideoGIFDialog:=Form;
 try Form.ShowModal;finally ActiveVideoGIFDialog:=nil;Form.Free;end;
end;
end.
