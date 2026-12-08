program VideoGIFTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Windows,ActiveX,Math,WinMediaFoundation,NativeVideoReader,NativeWIC,VideoGIF;
type
 TAlwaysCancel=class function Cancelled:Boolean;end;
 TGifFacts=record Frames,Width,Height,Colors,DelayCS:UINT;Loop:Boolean;First:TBytes;end;
var Count,I,X,Y:Integer;Base,Source,Error:string;RGB:array of DWORD;Writer:TMFVideoWriter;Reader:TNativeVideoReader;
 Frame,PreviewA,PreviewB:TNativeVideoFrame;Options,Bad:TVideoGIFOptions;Job,Second:TVideoGIFJob;Status,Other:TVideoGIFStatus;
 Facts:TGifFacts;BeforeHash,SentinelHash:QWord;CancelNow:TAlwaysCancel;BeforeTick:QWord;PreviousProfile:UnicodeString;EnvN:DWORD;
procedure ClearVariant(var V:TPropVariant);stdcall;external 'ole32.dll' name 'PropVariantClear';
procedure Check(OK:Boolean;const Text:string);
begin Inc(Count);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
function TAlwaysCancel.Cancelled:Boolean;begin Result:=True;end;
function Hash(const Path:string):QWord;
var S:TFileStream;B:array[0..4095]of Byte;N,I:Integer;
begin Result:=1469598103934665603;S:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);try repeat N:=S.Read(B,SizeOf(B));for I:=0 to N-1 do Result:=(Result xor B[I])*1099511628211;until N=0;finally S.Free;end;end;
procedure WriteOwn(const Path,Text:string);
var S:TFileStream;
begin S:=TFileStream.Create(Path,fmCreate);try if Text<>''then S.WriteBuffer(Text[1],Length(Text));finally S.Free;end;end;
function WaitJob(Job:TVideoGIFJob):TVideoGIFStatus;
var At:QWord;Previous:Integer;
begin
 At:=GetTickCount64;Previous:=0;
 repeat
  Job.Snapshot(Result);if Result.Progress<Previous then raise Exception.Create('job progress regressed');Previous:=Result.Progress;
  if Result.Finished then Exit;Sleep(1);
 until GetTickCount64-At>30000;
 Job.Cancel;raise Exception.Create('GIF job exceeded fixture deadline');
end;
function NoParts:Boolean;
var Search:TSearchRec;
begin Result:=FindFirst(Base+'\*.part',faAnyFile,Search)<>0;if not Result then SysUtils.FindClose(Search);end;
function ReadGIF(const Path:string):TGifFacts;
var Factory:IWICImagingFactory;Decoder:IWICBitmapDecoder;Frame:IWICBitmapFrameDecode;Meta:IWICMetadataQueryReader;
 Converter:IWICFormatConverter;Palette:IWICPalette;V:TPropVariant;I:UINT;ApplicationID:AnsiString;
begin
 Result:=Default(TGifFacts);Factory:=CreateWICFactory;
 MFCheck(Factory.CreateDecoderFromFilename(PWideChar(UTF8Decode(Path)),nil,GENERIC_READ,0,Decoder),'WIC open exported GIF');
 MFCheck(Decoder.GetFrameCount(Result.Frames),'WIC count real animated GIF frames');
 for I:=0 to Result.Frames-1 do begin
  MFCheck(Decoder.GetFrame(I,Frame),'WIC open GIF animation frame');MFCheck(Frame.GetSize(Result.Width,Result.Height),'WIC GIF dimensions');
  MFCheck(Frame.GetMetadataQueryReader(Meta),'WIC GIF frame metadata');FillChar(V,SizeOf(V),0);
  try MFCheck(Meta.GetMetadataByName('/grctlext/Delay',@V),'WIC GIF frame delay');if V.vt<>VT_UI2 then raise Exception.Create('GIF delay is not UI2');Inc(Result.DelayCS,V.uiVal);if V.uiVal<2 then raise Exception.Create('GIF frame delay below 20ms');finally ClearVariant(V);end;
  if I=0 then begin
   MFCheck(Factory.CreatePalette(Palette),'WIC GIF palette');MFCheck(Frame.CopyPalette(Palette),'WIC actual GIF colors');MFCheck(Palette.GetColorCount(Result.Colors),'WIC actual GIF color count');
   MFCheck(Factory.CreateFormatConverter(Converter),'WIC GIF decoder converter');MFCheck(Converter.Initialize(Frame,WICPixelBGRA,0,nil,0.0,0),'WIC GIF to BGRA');
   SetLength(Result.First,Result.Width*Result.Height*4);MFCheck(Converter.CopyPixels(nil,Result.Width*4,Length(Result.First),@Result.First[0]),'WIC decode exported pixels');Converter:=nil;
  end;Frame:=nil;Meta:=nil;
 end;
 MFCheck(Decoder.GetMetadataQueryReader(Meta),'WIC GIF container metadata');FillChar(V,SizeOf(V),0);
 try if Meta.GetMetadataByName('/appext/application',@V)>=0 then begin
  if V.vt=(VT_UI1 or VT_VECTOR)then begin SetString(ApplicationID,PAnsiChar(V.caub.pElems),V.caub.cElems);Result.Loop:=ApplicationID='NETSCAPE2.0';end;
 end;finally ClearVariant(V);end;
end;
function UniqueColors(const Frame:TNativeVideoFrame):Integer;
var List:TStringList;I:Integer;Color:DWORD;
begin List:=TStringList.Create;try List.Sorted:=True;List.Duplicates:=dupIgnore;for I:=0 to Frame.Width*Frame.Height-1 do begin Move(Frame.Pixels[I*4],Color,4);List.Add(IntToHex(Color,8));end;Result:=List.Count;finally List.Free;end;end;
function HasInfiniteLoopBlock(const Path:string):Boolean;
var S:TFileStream;Data,Block:RawByteString;
begin
 S:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
 try SetLength(Data,S.Size);if Length(Data)>0 then S.ReadBuffer(Data[1],Length(Data));finally S.Free;end;
 // Complete application extension, including the block length, sub-block
 // marker, zero loop count and terminating zero; not just its metadata name.
 Block:=#$21#$FF#$0B+'NETSCAPE2.0'+#$03#$01#$00#$00#$00;Result:=Pos(Block,Data)>0;
end;
procedure CheckMotion(const Path:string);
var Factory:IWICImagingFactory;Decoder:IWICBitmapDecoder;Frame:IWICBitmapFrameDecode;
 Converter:IWICFormatConverter;FrameCount,Index,W,H:UINT;Pixel:array[0..3]of Byte;Rect:TWICRect;FirstPixel:DWORD;
begin
 Factory:=CreateWICFactory;MFCheck(Factory.CreateDecoderFromFilename(PWideChar(UTF8Decode(Path)),nil,GENERIC_READ,0,Decoder),'WIC open cross-transition GIF');
 MFCheck(Decoder.GetFrameCount(FrameCount),'WIC count cross-transition frames');Check(FrameCount=4,'cross-transition GIF contains four actual 100ms frames');
 Rect.X:=10;Rect.Y:=10;Rect.Width:=1;Rect.Height:=1;FirstPixel:=0;
 for Index:=0 to FrameCount-1 do begin
  MFCheck(Decoder.GetFrame(Index,Frame),'WIC open changing animation frame');MFCheck(Frame.GetSize(W,H),'WIC changing animation dimensions');
  if(W<>80)or(H<>48)then raise Exception.Create('changing GIF frame dimensions are inconsistent');
  MFCheck(Factory.CreateFormatConverter(Converter),'WIC create per-frame BGRA converter');MFCheck(Converter.Initialize(Frame,WICPixelBGRA,0,nil,0.0,0),'WIC convert changing frame');
  MFCheck(Converter.CopyPixels(@Rect,4,4,@Pixel[0]),'WIC decode changing frame pixel');
  if Index<2 then Check((Pixel[2]>170)and(Pixel[1]<80)and(Pixel[0]<80),'animation frame '+IntToStr(Index)+' retains the earlier red source content')
  else Check((Pixel[1]>170)and(Pixel[2]<80)and(Pixel[0]<80),'animation frame '+IntToStr(Index)+' advances to the later green source content');
  if Index=0 then Move(Pixel[0],FirstPixel,4);
  if Index=FrameCount-1 then Check(not CompareMem(@FirstPixel,@Pixel[0],4),'first and final GIF frames decode to different real pixels');
  Converter:=nil;Frame:=nil;
 end;
end;
begin
 Job:=nil;Second:=nil;Reader:=nil;Writer:=nil;CancelNow:=nil;
 try
  DefaultSystemCodePage:=CP_UTF8;SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  Base:=ExpandFileName('lib\video-gif\合成 中文 '+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);Source:=Base+'\源 视频.mp4';
  EnvN:=GetEnvironmentVariableW('LOCALAPPDATA',nil,0);SetLength(PreviousProfile,EnvN);if EnvN>0 then begin EnvN:=GetEnvironmentVariableW('LOCALAPPDATA',PWideChar(PreviousProfile),EnvN);SetLength(PreviousProfile,EnvN);end;
  SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  MFThreadStartup;
  try
   SetLength(RGB,160*96);Writer:=TMFVideoWriter.Create(Source,160,96,30,1000000);
   try
    for I:=0 to 59 do begin
     for Y:=0 to 95 do for X:=0 to 159 do if I<30 then begin if Y<48 then RGB[Y*160+X]:=$00FF0000 else RGB[Y*160+X]:=$000000FF;end
      else begin if Y<48 then RGB[Y*160+X]:=$0000FF00 else RGB[Y*160+X]:=$00FFFF00;end;
     Writer.WriteRGB32(@RGB[0],Length(RGB)*4,Int64(I)*10000000 div 30,10000000 div 30);
    end;Writer.Finish;
   finally FreeAndNil(Writer);end;BeforeHash:=Hash(Source);
   Reader:=TNativeVideoReader.Create(Source);
   Check((Reader.Info.Width=160)and(Reader.Info.Height=96)and(Reader.Info.DurationMS>=1999),'native reader opens a real synthesized MP4 and reports its metadata');
   Check(Reader.FrameAt(100,Frame)and(Frame.Stride=640)and(Frame.Pixels[2]>180)and(Frame.Pixels[0]<70),'decoded source is top-down BGRA with the correct red top');
   Check((Frame.Pixels[80*640]>180)and(Frame.Pixels[80*640+2]<70)and(Frame.Pixels[3]=255),'decoded source retains the blue bottom and opaque alpha');
   Check(Reader.FrameAt(1300,Frame)and(Frame.Pixels[1]>180)and(Frame.Pixels[2]<70),'forward seek reads the actual later green source segment');
   Check(Reader.FrameAt(100,Frame)and(Frame.Pixels[2]>180),'backwards seek returns the correct earlier video segment');
   Frame.Pixels[2]:=0;Check(Reader.FrameAt(100,Frame)and(Frame.Pixels[2]>180),'caller frame bytes are independent of the reusable reader cache');
   Check(Reader.FrameAt(Reader.Info.DurationMS,Frame)and(Frame.Pixels[1]>180),'preview at the exact video endpoint returns the final actual frame');
   CancelNow:=TAlwaysCancel.Create;I:=0;try Reader.FrameAt(100,Frame,@CancelNow.Cancelled);except on E:EVideoCancelled do I:=1;end;Check(I=1,'preview decoding observes cooperative cancellation');
   Options:=Default(TVideoGIFOptions);Options.StartMS:=1200;Options.EndMS:=1800;Options.Width:=80;Options.Height:=48;Options.FPS:=10;Options.Colors:=64;Options.Dither:=False;Options.Loop:=True;
   Check(ValidateVideoGIFOptions(Reader.Info,Options,Error),'valid clip, size, frame rate and color options are accepted');
   Bad:=Options;Bad.StartMS:=-1;Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'negative clip start is rejected');
   Bad:=Options;Bad.EndMS:=2200;Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'clip end beyond the actual movie is rejected');
   Bad:=Options;Bad.EndMS:=Bad.StartMS;Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'empty or reversed clips are rejected');
   Bad:=Options;Bad.EndMS:=Low(Int64);Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'extreme reversed time values are rejected without overflowing subtraction');
   Bad:=Options;Bad.FPS:=0;Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'zero output frame rate is rejected before division');
   Bad:=Options;Bad.FPS:=51;Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'unsupported GIF frame rate is rejected');
   Bad:=Options;Bad.Width:=High(Integer);Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'unsafe output dimensions are rejected without multiplication overflow');
   Bad:=Options;Bad.Colors:=63;Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'invalid palette size is rejected');
   Bad:=Options;Bad.Width:=0;Check(not ValidateVideoGIFOptions(Reader.Info,Bad,Error),'empty output dimensions are rejected');
   Frame.Width:=160;Frame.Height:=96;Frame.Stride:=640;SetLength(Frame.Pixels,640*96);
   for Y:=0 to 95 do for X:=0 to 159 do begin Frame.Pixels[Y*640+X*4]:=X*255 div 159;Frame.Pixels[Y*640+X*4+1]:=Y*255 div 95;Frame.Pixels[Y*640+X*4+2]:=(X+Y)and 255;Frame.Pixels[Y*640+X*4+3]:=255;end;
   Check(RenderGIFPreview(Frame,Options,PreviewA)and(PreviewA.Width=80)and(PreviewA.Height=48),'target preview uses the real scaled GIF quantization pipeline');
   Check(UniqueColors(PreviewA)<=64,'64-color target preview actually contains no more than 64 colors');
   Bad:=Options;Bad.Colors:=256;Check(RenderGIFPreview(Frame,Bad,PreviewB)and(UniqueColors(PreviewB)>64)and(UniqueColors(PreviewB)<=256),'256-color quality preserves a measurably richer real palette');
   Bad:=Options;Bad.Dither:=True;RenderGIFPreview(Frame,Bad,PreviewB);Check(not CompareMem(@PreviewA.Pixels[0],@PreviewB.Pixels[0],Length(PreviewA.Pixels)),'dithering is a real independent pixel conversion rather than a simulated switch');
   FreeAndNil(Reader);
   Job:=TVideoGIFJob.Create(Source,Base+'\截取 动画.gif',Options);Job.Start;Status:=WaitJob(Job);Check(Status.State=gsSucceeded,'native WIC export completes a real animated GIF: '+Status.Error);
   Check((Status.Progress=100)and(Status.FramesDone=6)and(Status.FramesTotal=6)and(Status.OutputPath=Base+'\截取 动画.gif'),'finished job reports real progress, frame count and published path');
   Facts:=ReadGIF(Status.OutputPath);Check((Facts.Frames=6)and(Facts.Width=80)and(Facts.Height=48),'independent Windows GIF decoder finds all six resized animation frames');
   Check((Facts.DelayCS=60)and Facts.Loop,'actual GIF delays total the selected 600ms and looping metadata exists');
   Check(HasInfiniteLoopBlock(Status.OutputPath),'raw GIF contains the exact NETSCAPE2.0 infinite-loop block 03 01 00 00 00');
   Check(Facts.Colors<=64,'encoded GIF really uses the selected reduced color palette');
   Check((Facts.First[1]>170)and(Facts.First[2]<80)and(Facts.First[0]<80),'export starts inside the requested later green segment rather than at video zero');
   Check((Facts.First[40*80*4]<80)and(Facts.First[40*80*4+1]>170)and(Facts.First[40*80*4+2]>170),'exported lower band retains yellow and correct image orientation');
   FreeAndNil(Job);Check(NoParts,'successful atomic publication leaves no partial files');
   Bad:=Options;Bad.StartMS:=800;Bad.EndMS:=1200;Bad.FPS:=10;Job:=TVideoGIFJob.Create(Source,Base+'\changing-frames.gif',Bad);Job.Start;Status:=WaitJob(Job);
   Check(Status.State=gsSucceeded,'a clip spanning the real source color transition exports successfully');CheckMotion(Status.OutputPath);
   Facts:=ReadGIF(Status.OutputPath);Check(Facts.DelayCS=40,'changing animation keeps the complete selected 400ms timeline');FreeAndNil(Job);
   Bad:=Options;Bad.FPS:=50;Bad.EndMS:=1600;Job:=TVideoGIFJob.Create(Source,Base+'\fifty.gif',Bad);Job.Start;Status:=WaitJob(Job);Check(Status.State=gsSucceeded,'50 FPS GIF boundary exports using the system encoder');Facts:=ReadGIF(Status.OutputPath);Check((Facts.Frames=20)and(Facts.DelayCS=40),'50 FPS GIF contains twenty real 20ms frames over the selected 400ms');FreeAndNil(Job);
   Bad:=Options;Bad.FPS:=1;Job:=TVideoGIFJob.Create(Source,Base+'\one.gif',Bad);Job.Start;Status:=WaitJob(Job);Check(Status.State=gsSucceeded,'one FPS short clip exports at least one frame');Facts:=ReadGIF(Status.OutputPath);Check((Facts.Frames=1)and(Facts.DelayCS=60),'one-frame short GIF keeps the full clip duration');FreeAndNil(Job);
   Bad:=Options;Bad.Loop:=False;Bad.FPS:=12;Bad.EndMS:=1830;Job:=TVideoGIFJob.Create(Source,Base+'\non-loop.gif',Bad);Job.Start;Status:=WaitJob(Job);Check(Status.State=gsSucceeded,'non-integer GIF time division can export');Facts:=ReadGIF(Status.OutputPath);Check((Facts.DelayCS=63)and not Facts.Loop,'centisecond delays preserve the total clip length without forced looping');Check(not HasInfiniteLoopBlock(Status.OutputPath),'disabled looping omits the raw infinite-loop application extension');FreeAndNil(Job);
   WriteOwn(Base+'\existing.gif','existing sentinel');SentinelHash:=Hash(Base+'\existing.gif');Job:=TVideoGIFJob.Create(Source,Base+'\existing.gif',Options);Job.Start;Status:=WaitJob(Job);Check((Status.State=gsFailed)and(Status.Error<>''),'existing output is rejected with a readable error');Check(Hash(Base+'\existing.gif')=SentinelHash,'existing target survives failed conversion');FreeAndNil(Job);
   Job:=TVideoGIFJob.Create(Source,Base+'\cancel-before.gif',Options);Job.Cancel;Job.Start;Status:=WaitJob(Job);Check((Status.State=gsCancelled)and not FileExists(Base+'\cancel-before.gif')and NoParts,'cancel before start leaves no output or partial file');FreeAndNil(Job);
   Bad:=Options;Bad.StartMS:=0;Bad.EndMS:=2000;Bad.Width:=640;Bad.Height:=384;Bad.FPS:=50;Bad.Dither:=True;
   Job:=TVideoGIFJob.Create(Source,Base+'\cancel-active.gif',Bad);Job.Start;BeforeTick:=GetTickCount64;
   repeat Job.Snapshot(Status);if Status.FramesDone>=1 then Break;Sleep(1);until Status.Finished or(GetTickCount64-BeforeTick>15000);
   Check((Status.FramesDone>=1)and not Status.Finished,'active cancellation fixture observes a genuinely encoded frame');Job.Cancel;Status:=WaitJob(Job);
   Check((Status.State=gsCancelled)and not FileExists(Base+'\cancel-active.gif')and NoParts,'cancel during encoding removes only its unpublished partial output');FreeAndNil(Job);
   Job:=TVideoGIFJob.Create(Source,Base+'\racing.gif',Bad);Job.Start;BeforeTick:=GetTickCount64;
   repeat Job.Snapshot(Status);if Status.FramesDone>=1 then Break;Sleep(1);until Status.Finished or(GetTickCount64-BeforeTick>15000);
   Check(not Status.Finished and(Status.FramesDone>=1),'race fixture creates a destination only after encoding has begun');WriteOwn(Base+'\racing.gif','race sentinel');Status:=WaitJob(Job);
   Check((Status.State=gsFailed)and(Status.Error<>'')and NoParts,'atomic publication refuses an output created concurrently and cleans its own partial');
   FreeAndNil(Job);WriteOwn(Base+'\race-sentinel.txt','race sentinel');Check(Hash(Base+'\racing.gif')=Hash(Base+'\race-sentinel.txt'),'concurrent output is never overwritten by a completed GIF');
   Job:=TVideoGIFJob.Create(Source,Base+'\parallel-a.gif',Options);Second:=TVideoGIFJob.Create(Source,Base+'\parallel-b.gif',Options);Job.Start;Second.Start;Status:=WaitJob(Job);Other:=WaitJob(Second);
   Check((Status.State=gsSucceeded)and(Other.State=gsSucceeded),'independent concurrent jobs retain their own COM, decoder and encoder state');FreeAndNil(Job);FreeAndNil(Second);
   Check(Hash(Source)=BeforeHash,'preview, export, cancellation and conflicts never modify the source video');Check(NoParts,'all conversion paths leave no orphan partials');
   WriteOwn(Base+'\invalid.mp4','not a video');Job:=TVideoGIFJob.Create(Base+'\invalid.mp4',Base+'\invalid.gif',Options);Job.Start;Status:=WaitJob(Job);Check((Status.State=gsFailed)and(Status.Error<>'')and not FileExists(Base+'\invalid.gif')and NoParts,'invalid video fails readably without publishing an incomplete GIF');FreeAndNil(Job);
  finally MFThreadShutdown;end;
  WriteLn('OUTPUT ',Base);WriteLn('PASS ',Count,' native video/GIF decode, palette, timing, cancellation and atomic-output checks; synthetic input only');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 Job.Free;Second.Free;Reader.Free;Writer.Free;CancelNow.Free;if PreviousProfile=''then SetEnvironmentVariableW('LOCALAPPDATA',nil)else SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(PreviousProfile));
end.
