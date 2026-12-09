program VideoGIFDialogTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Math,Windows,ActiveX,Controls,
 StdCtrls,ExtCtrls,Graphics,LMessages,LazFileUtils,LazUTF8,AppLanguage,VideoGIFDialog,
 VideoGIF,VideoGIFConfig,NativeVideoReader,NativeWIC,WinMediaFoundation,V16Style,
 TestWindowIsolation;
type
 TMovieFixture=class(TThread)
 public Path,Error:string;protected procedure Execute;override;end;
var Base,Profile,OldLocal,Source,FirstGIF:string;Checks:Integer;Form:TVideoGIFDialog;
 Fixture:TMovieFixture;Options:TVideoGIFOptions;Error:string;
 Status:TVideoGIFStatus;MS,SavedTime:Int64;Prefs:TVideoGIFPreferences;Host,Embedded:TForm;ActivationHook:HHOOK;

function NoActivate(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin
 if Code=HCBT_ACTIVATE then Exit(1);
 Result:=CallNextHookEx(ActivationHook,Code,WP,LP);
end;
function ForegroundIsExternal:Boolean;
var PID:DWORD;
begin PID:=0;GetWindowThreadProcessId(GetForegroundWindow,@PID);Result:=PID<>GetCurrentProcessId;end;

procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
procedure TMovieFixture.Execute;
var Writer:TMFVideoWriter;Data:array of DWORD;I,X,Y:Integer;
begin
 Writer:=nil;
 try
  MFThreadStartup;
  try
   SetLength(Data,160*90);Writer:=TMFVideoWriter.Create(Path,160,90,15,1000000);
   for I:=0 to 29 do begin
    for Y:=0 to 89 do for X:=0 to 159 do
     Data[Y*160+X]:=DWORD((X*255 div 159)or((Y*255 div 89)shl 8)or(((I*7+X+Y)mod 256)shl 16));
    Writer.WriteRGB32(@Data[0],Length(Data)*4,Int64(I)*10000000 div 15,10000000 div 15);
   end;Writer.Finish;
  finally Writer.Free;MFThreadShutdown;end;
 except on E:Exception do Error:=E.Message;end;
end;
function Edit(const Name:string):TEdit;
begin Result:=TEdit(Form.FindComponent(Name));if Result=nil then raise Exception.Create('Missing edit '+Name);end;
function Button(const Name:string):TV16Button;
begin Result:=TV16Button(Form.FindComponent(Name));if Result=nil then raise Exception.Create('Missing button '+Name);end;
function Combo(const Name:string):TV16Combo;
begin Result:=TV16Combo(Form.FindComponent(Name));end;
function TickFor(Milliseconds:Integer):Boolean;
var At:QWord;
begin At:=GetTickCount64;repeat Application.ProcessMessages;Sleep(3);until GetTickCount64-At>=QWord(Milliseconds);Result:=True;end;
procedure WaitReady;
var At:QWord;
begin
 At:=GetTickCount64;
 repeat Application.ProcessMessages;Sleep(3);
 until(Form.SourceReady and(Length(Form.PreviewFrame.Pixels)>0))or(GetTickCount64-At>15000);
 Check(Form.SourceReady and(Length(Form.PreviewFrame.Pixels)>0),'worker asynchronously decodes a real MP4 and publishes an actual preview');
end;
procedure WaitSize(W,H:Integer);
var At:QWord;
begin
 At:=GetTickCount64;
 repeat Application.ProcessMessages;Sleep(3);until((Form.PreviewFrame.Width=W)and(Form.PreviewFrame.Height=H))or(GetTickCount64-At>10000);
 Check((Form.PreviewFrame.Width=W)and(Form.PreviewFrame.Height=H),'preview really uses requested '+IntToStr(W)+'x'+IntToStr(H)+' output dimensions');
end;
procedure CloseForm;
var At:QWord;
begin
 Form.RequestClose;At:=GetTickCount64;
 repeat Application.ProcessMessages;Sleep(3);until(Form.ModalResult=mrClose)or(GetTickCount64-At>10000);
 Check(Form.ModalResult=mrClose,'asynchronous close finishes decoder/export cleanup without a GUI wait deadlock');
 FreeAndNil(Form);
end;
function UniqueColors(const Frame:TNativeVideoFrame):Integer;
var Values:TStringList;I:Integer;C:DWORD;
begin
 Values:=TStringList.Create;
 try Values.Sorted:=True;Values.Duplicates:=dupIgnore;
  for I:=0 to Frame.Width*Frame.Height-1 do begin Move(Frame.Pixels[I*4],C,4);Values.Add(IntToHex(C,8));end;
  Result:=Values.Count;
 finally Values.Free;end;
end;
function WaitExport:TVideoGIFStatus;
var At:QWord;Previous:Integer;
begin
 At:=GetTickCount64;Previous:=0;
 repeat
  Application.ProcessMessages;Result:=Form.ExportStatus;
  if Result.Progress<Previous then raise Exception.Create('UI export progress regressed');Previous:=Result.Progress;
  if Result.Finished then begin TickFor(40);Exit;end;Sleep(3);
 until GetTickCount64-At>20000;
 raise Exception.Create('UI export timed out');
end;
procedure WriteOwn(const Path,Value:string);
var S:TFileStream;
begin S:=TFileStream.Create(UTF8ToSys(Path),fmCreate);try if Value<>''then S.WriteBuffer(Value[1],Length(Value));finally S.Free;end;end;
function FileText(const Path:string):string;
var S:TStringList;
begin S:=TStringList.Create;try S.LoadFromFile(UTF8ToSys(Path));Result:=Trim(S.Text);finally S.Free;end;end;
procedure CheckGIF(const Path:string);
var Factory:IWICImagingFactory;Decoder:IWICBitmapDecoder;Frame:IWICBitmapFrameDecode;Count,W,H:UINT;
begin
 MFCheck(CoInitializeEx(nil,COINIT_APARTMENTTHREADED),'initialize own GIF inspection COM');
 try
  Factory:=CreateWICFactory;MFCheck(Factory.CreateDecoderFromFilename(PWideChar(UTF8Decode(Path)),nil,GENERIC_READ,0,Decoder),'open own exported GIF');
  MFCheck(Decoder.GetFrameCount(Count),'read actual GIF count');MFCheck(Decoder.GetFrame(0,Frame),'read actual GIF frame');MFCheck(Frame.GetSize(W,H),'read actual GIF size');
  Check((Count=10)and(W=80)and(H=45),'UI options produce a real ten-frame 80x45 GIF verified by independent WIC decoding');
 finally Frame:=nil;Decoder:=nil;Factory:=nil;CoUninitialize;end;
end;
procedure PaintControlTree(P:TWinControl;Bitmap:TBitmap;Origin:TPoint);
var I,Saved:Integer;Q:TControl;At:TPoint;
begin
 for I:=0 to P.ControlCount-1 do begin
  Q:=P.Controls[I];if not Q.Visible then Continue;
  At:=Q.ClientToScreen(Types.Point(0,0));Dec(At.X,Origin.X);Dec(At.Y,Origin.Y);
  Saved:=SaveDC(Bitmap.Canvas.Handle);
  try
   if Q is TGraphicControl then begin
    SetViewportOrgEx(Bitmap.Canvas.Handle,At.X,At.Y,nil);IntersectClipRect(Bitmap.Canvas.Handle,0,0,Q.Width,Q.Height);
    Q.Perform(LM_PAINT,Bitmap.Canvas.Handle,0);
   end else if Q is TWinControl then begin
    TWinControl(Q).PaintTo(Bitmap.Canvas,At.X,At.Y);PaintControlTree(TWinControl(Q),Bitmap,Origin);
   end;
  finally RestoreDC(Bitmap.Canvas.Handle,Saved);end;
 end;
end;
procedure SavePreview(const Name:string);
var Bitmap:TBitmap;PNG:TPortableNetworkGraphic;C:TWinControl;I:Integer;R,Client:TRect;
begin
 // A no-activate offscreen parent makes native child PaintTo available. Only
 // WM_PRINT/LM_PAINT of our own synthesized source is read, never the desktop.
 for I:=0 to Form.ComponentCount-1 do if Form.Components[I]is TWinControl then begin C:=TWinControl(Form.Components[I]);C.HandleNeeded;end;
 Form.Position:=poDesigned;Form.Left:=20000;Form.Top:=20000;
 SetWindowLongPtrW(Form.Handle,GWL_EXSTYLE,GetWindowLongPtrW(Form.Handle,GWL_EXSTYLE)or WS_EX_NOACTIVATE);
 Form.Visible:=True;ShowWindow(Form.Handle,SW_SHOWNOACTIVATE);TickFor(60);
 GetWindowRect(Combo('GIFFPS').Handle,R);Windows.GetClientRect(Combo('GIFFPS').Handle,Client);
 WriteLn('COMBO ',Name,' PPI=',Form.PixelsPerInch,' layout=',Combo('GIFFPS').LayoutDPI,
  ' bounds=',Combo('GIFFPS').Left,',',Combo('GIFFPS').Top,',',Combo('GIFFPS').Width,',',Combo('GIFFPS').Height,
  ' client=',Combo('GIFFPS').ClientHeight,' native=',R.Right-R.Left,',',R.Bottom-R.Top,' nativeClient=',Client.Bottom);
 Check((R.Bottom-R.Top=Combo('GIFFPS').Height)and(Client.Bottom=Combo('GIFFPS').Height),Name+' native HWND/client height matches the fully drawn dropdown');
 Bitmap:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;
 try
  Bitmap.SetSize(Form.ClientWidth,Form.ClientHeight);Bitmap.Canvas.Brush.Color:=Form.Color;Bitmap.Canvas.FillRect(Bitmap.Canvas.ClipRect);
  Form.Perform(WM_PRINTCLIENT,Bitmap.Canvas.Handle,PRF_CLIENT or PRF_ERASEBKGND);
  PaintControlTree(Form,Bitmap,Form.ClientToScreen(Types.Point(0,0)));
  PNG.Assign(Bitmap);PNG.SaveToFile(UTF8ToSys(Base+'\'+Name+'.png'));
 finally PNG.Free;Bitmap.Free;Form.Hide;end;
 HideTestApplicationWindow;
end;
procedure CheckLayout(DPI:Integer);
var I:Integer;C:TControl;
begin
 if DPI<>Form.PixelsPerInch then Form.AutoAdjustLayout(lapAutoAdjustForDPI,Form.PixelsPerInch,DPI,1,1);
 for I:=0 to Form.ComponentCount-1 do if Form.Components[I]is TControl then begin
  C:=TControl(Form.Components[I]);if(C.Parent=nil)or not C.Visible then Continue;
  Check((C.Left>=0)and(C.Top>=0)and(C.Left+C.Width<=C.Parent.ClientWidth+2)and(C.Top+C.Height<=C.Parent.ClientHeight+2),
   IntToStr(DPI)+'DPI '+C.Name+' stays inside its parent');
 end;
 Check((Combo('GIFFPS').Left=MulDiv(12,DPI,96))and(Combo('GIFFPS').Top=MulDiv(213,DPI,96))and
  (Combo('GIFFPS').Width=MulDiv(110,DPI,96))and(Combo('GIFColors').Left=MulDiv(132,DPI,96)),
  IntToStr(DPI)+'DPI native dropdowns retain their exact scaled row and columns');
 SavePreview('dialog-'+IntToStr(DPI));
end;

procedure CheckLanguages;
var Language:TAppLanguage;I:Integer;C:TControl;Measure:TBitmap;Caption:string;
begin
 Measure:=TBitmap.Create;
 try
  for Language:=Low(TAppLanguage)to High(TAppLanguage)do begin
   SelectApplicationLanguage(LanguageCodes[Language]);Form:=TVideoGIFDialog.CreateForVideo(nil,Source);WaitReady;
   for I:=0 to Form.ComponentCount-1 do if Form.Components[I]is TControl then begin
    C:=TControl(Form.Components[I]);Caption:='';
    if C is TV16Button then Caption:=TV16Button(C).Caption
    else if(C is TLabel)and(C.Name<>'GIFSource')and(C.Name<>'GIFStatus')and(C.Name<>'GIFPosition')then Caption:=TLabel(C).Caption;
    if Caption=''then Continue;Measure.Canvas.Font.Assign(C.Font);
    if C is TV16Button then
     Check(Measure.Canvas.TextWidth(Caption)<=C.Width-16,LanguageCodes[Language]+' '+C.Name+' translated caption fits without clipping')
    else Check(Measure.Canvas.TextWidth(Caption)<=C.Width-4,LanguageCodes[Language]+' '+C.Name+' translated caption fits without clipping');
   end;
   SavePreview('dialog-'+LanguageCodes[Language]);
   Edit('GIFOutput').Text:=Base+'\locale-'+LanguageCodes[Language];ForceDirectoriesUTF8(Edit('GIFOutput').Text);Button('GIFExport').Click;
   Measure.Canvas.Font.Assign(Button('GIFClose').Font);
   Check(Measure.Canvas.TextWidth(Button('GIFClose').Caption)<=Button('GIFClose').Width-16,
    LanguageCodes[Language]+' active cancel action expands into the hidden Open-folder space');
   CloseForm;
  end;
 finally Measure.Free;SelectApplicationLanguage('zh-CN');end;
end;

begin
 Form:=nil;Fixture:=nil;Host:=nil;Embedded:=nil;OldLocal:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\video-gif-ui\run-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));
 Profile:=Base+'\profile';ForceDirectoriesUTF8(Profile);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Profile)));
 try
  try
   Application.Initialize;HideTestApplicationWindow;
   ActivationHook:=SetWindowsHookEx(WH_CBT,@NoActivate,0,GetCurrentThreadId);
   Check(FormatVideoGIFTime(3723456)='01:02:03.456','time display keeps hours and exact milliseconds');
   Check(TryVideoGIFTime('01:02:03.456',MS)and(MS=3723456),'clip parser accepts exact displayed times');
   Check(TryVideoGIFTime('00:00:01.5',MS)and(MS=1500),'fractional seconds scale to milliseconds');
   Check(not TryVideoGIFTime('00:60:00.000',MS),'invalid minute values are rejected');
   Check(not TryVideoGIFTime('00:00:01.0000',MS),'unsupported fractional precision is rejected');
   Check(not TryVideoGIFTime('-00:00:01',MS),'negative or injected time input is rejected');
   Check(not TryVideoGIFTime('1e20',MS),'scientific notation cannot overflow clip parsing');
   Source:=Base+'\源 视频.mp4';Fixture:=TMovieFixture.Create(True);Fixture.Path:=Source;Fixture.Start;Fixture.WaitFor;
   Check(Fixture.Error='','fixture creates only its own synthetic MP4: '+Fixture.Error);FreeAndNil(Fixture);
   WriteOwn(Base+'\源 视频.gif','preserve existing GIF');
   Host:=TForm.CreateNew(nil);Embedded:=TForm.CreateNew(Host);Embedded.Parent:=Host;
   Form:=TVideoGIFDialog.CreateForVideo(Embedded,Source);WaitReady;
   Check(Form.PopupParent=Host,'embedded recording-page owner resolves to the actual top-level window');
   Check((Form.SourceInfo.Width=160)and(Form.SourceInfo.Height=90)and(Form.SourceInfo.DurationMS>=1999),'dialog reads actual dimensions and duration');
   Check((Edit('GIFWidth').Text='160')and(Edit('GIFHeight').Text='90'),'initial saved width never unintentionally enlarges the source');
   Check(Edit('GIFOutput').Text=Base,'default output shows only the source folder');
   Check(UniqueColors(Form.PreviewFrame)<=128,'default GIF preview really applies the persisted 128-color quantizer');
   Check((not Form.Visible)and ForegroundIsExternal,'fixture remains hidden and does not activate a user-facing window');
   Check((Combo('GIFFPS').Items.IndexOf('1')>=0)and(Combo('GIFFPS').Items.IndexOf('2')>=0),'small-file one and two FPS choices are available');
   Combo('GIFFPS').ItemIndex:=Combo('GIFFPS').Items.IndexOf('1');Combo('GIFFPS').OnChange(Combo('GIFFPS'));TickFor(100);
   Button('GIFPlay').Click;TickFor(250);SavedTime:=Form.PreviewFrame.Time100NS;
   Check(Form.Playing and(Form.PositionMS>100)and(SavedTime=0),'one-FPS GIF preview advances the playhead while holding its first actual output frame');
   TickFor(900);Check(Form.PreviewFrame.Time100NS>=9000000,'one-FPS GIF preview advances the actual source frame across the one-second boundary');
   Button('GIFPlay').Click;MS:=Form.PositionMS;TickFor(100);Check(not Form.Playing and(Form.PositionMS=MS),'pause freezes the real preview playhead');
   Edit('GIFWidth').Text:='80';Check(Edit('GIFHeight').Text='45','editing width preserves source aspect ratio');WaitSize(80,45);
   Edit('GIFHeight').Text:='36';Check(Edit('GIFWidth').Text='64','editing height preserves source aspect ratio');WaitSize(64,36);
   Edit('GIFWidth').Text:='80';WaitSize(80,45);
   Edit('GIFStart').Text:='00:00:00.500';Edit('GIFEnd').Text:='00:00:01.500';
   Check(Form.CurrentOptions(Options,Error)and(Options.StartMS=500)and(Options.EndMS=1500),'clip edits route exact start and end into backend options');
   TV16Slider(Form.FindComponent('GIFTimeline')).Position:=9900;
   Check(Form.PositionMS=1499,'timeline seek clamps into the selected clip rather than decoding past its end');
   Edit('GIFEnd').Text:='00:00:00.400';Check(not Form.CurrentOptions(Options,Error)and(Error<>''),'invalid reversed clip cannot export');
   Edit('GIFEnd').Text:='00:00:01.500';
   Combo('GIFFPS').ItemIndex:=Combo('GIFFPS').Items.IndexOf('10');Combo('GIFFPS').OnChange(Combo('GIFFPS'));
   Combo('GIFColors').ItemIndex:=0;Combo('GIFColors').OnChange(Combo('GIFColors'));
   TV16CheckBox(Form.FindComponent('GIFDither')).Checked:=False;TV16CheckBox(Form.FindComponent('GIFLoop')).Checked:=True;
   Check(Form.CurrentOptions(Options,Error)and(Options.FPS=10)and(Options.Colors=64)and not Options.Dither and Options.Loop,'FPS, real color count, dither and loop remain independent options');
   TV16CheckBox(Form.FindComponent('GIFEffect')).Checked:=False;TickFor(160);
   Check(UniqueColors(Form.PreviewFrame)>128,'original-video toggle displays actual unquantized decoded source pixels');
   TV16CheckBox(Form.FindComponent('GIFEffect')).Checked:=True;WaitSize(80,45);
   Edit('GIFOutput').Text:=Base+'\missing';Button('GIFExport').Click;
   Check(Form.ExportStatus.State=gsIdle,'invalid output folder is rejected before starting a job');
   ForceDirectoriesUTF8(Base+'\源 视频 (2).gif');
   Edit('GIFOutput').Text:=Base;Button('GIFExport').Click;
   Check(not Button('GIFExport').Enabled and Edit('GIFOutput').ReadOnly,'active export freezes output and options to keep the actual job stable');
   Status:=WaitExport;Check(Status.State=gsSucceeded,'real dialog export completes: '+Status.Error);CheckGIF(Status.OutputPath);
   Check((Status.OutputPath=Base+'\源 视频 (3).gif')and(FileText(Base+'\源 视频.gif')='preserve existing GIF'),'automatic filename skips existing files and folders without overwriting');
   FirstGIF:=FileText(Status.OutputPath);Button('GIFExport').Click;Status:=WaitExport;
   Check((Status.State=gsSucceeded)and(Status.OutputPath=Base+'\源 视频 (4).gif'),'export again in the same dialog automatically increments the sequence');CheckGIF(Status.OutputPath);
   Check((FileText(Base+'\源 视频 (3).gif')=FirstGIF)and(Edit('GIFOutput').Text=Base),'repeat export preserves the previous GIF and keeps the folder selection');
   Check(Button('GIFOpenFolder').Visible,'successful export exposes the actual output folder action');
   Prefs:=LoadVideoGIFPreferences;Check((Prefs.Width=80)and(Prefs.FPS=10)and(Prefs.Colors=64)and not Prefs.Dither and Prefs.Loop,'explicit export saves only reusable GIF preferences');
   CheckLayout(96);CheckLayout(144);CheckLayout(192);
   CloseForm;
   Form:=TVideoGIFDialog.CreateForVideo(nil,Source);WaitReady;
   Check((Edit('GIFStart').Text='00:00:00.000')and(Edit('GIFEnd').Text=FormatVideoGIFTime(Form.SourceInfo.DurationMS)),'each source resets clip bounds instead of reusing an old trim');
   Edit('GIFWidth').Text:='640';Combo('GIFFPS').ItemIndex:=Combo('GIFFPS').Items.IndexOf('50');
   Edit('GIFOutput').Text:=Base+'\cancel';ForceDirectoriesUTF8(Edit('GIFOutput').Text);Button('GIFExport').Click;Form.RequestClose;
   CloseForm;Check(not FileExistsUTF8(Base+'\cancel\源 视频.gif'),'closing immediately cancels an in-flight conversion without publishing partial output');
   Form:=TVideoGIFDialog.CreateForVideo(nil,Base+'\not-a-video.mp4');TickFor(180);
   Check(not Form.SourceReady and not Button('GIFExport').Enabled,'decoder failure leaves export unavailable and a closeable dialog');CloseForm;
   CheckLanguages;
   Check(ForegroundIsExternal,'entire GIF fixture never makes a test window the user foreground');
   WriteLn('PASS ',Checks,' native GIF dialog checks; artifacts ',Base);
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);ExitCode:=1;end;end;
 finally Form.Free;Embedded.Free;Host.Free;Fixture.Free;
  if ActivationHook<>0 then UnhookWindowsHookEx(ActivationHook);
  SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldLocal)));end;
end.
