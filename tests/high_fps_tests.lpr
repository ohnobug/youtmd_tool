program HighFPSTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$ifndef OWC_SYNTHETIC_CAPTURE}{$fatal This test must exclude desktop capture}{$endif}
uses Classes,SysUtils,Math,Windows,Types,fpjson,ToolsConfig,ScreenRecorder,
 WinMediaFoundation,NativeH264,VideoTiming,ConfigStore;
type
 TVideoFacts=record N,D:QWord;Frames,W,H:Integer;Duration:QWord;First,Last,Ending:Int64;end;
 TReceiver=class
 public Stream:TFileStream;Frames:Integer;Last:Int64;
  procedure Packet(const Data:RawByteString;Timestamp:Int64);
 end;
var Checks,FPS,I,J:Integer;Base,Path,Error:string;Config:TDesktopToolsConfig;
 RGB:array of DWORD;YUV:array of Byte;Writer:TMFVideoWriter;Encoder:TNativeH264Encoder;
 Receiver:TReceiver;Recorder:TScreenRecorder;Facts:TVideoFacts;At,Elapsed,Sum,Previous,Q:QWord;
 Module:HMODULE;OpenReader:function(URL:PWideChar;Attributes:IMFAttributes;out Reader:IMFSourceReader):HRESULT;stdcall;
 Manifest:TJSONArray;Row:TJSONObject;Log:TStringList;Failed:Boolean;BeforeIndex,AfterIndex:TJSONData;IndexJSON:string;
const Rates:array[0..3]of Integer=(120,144,165,240);Width=160;Height=96;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
function MatchesRate(const Facts:TVideoFacts;FPS:Integer):Boolean;
begin
 Result:=(Facts.N>0)and(Facts.D>0);if not Result then Exit;
 // MF reports e.g. 10,000,000/83,333 for 120 Hz: the MP4's first
 // 100-nanosecond sample duration is quantized, not an integer FPS fallback.
 Result:=Abs((10000000.0*Facts.D/Facts.N)-(10000000.0/FPS))<=1.0;
end;
procedure TReceiver.Packet(const Data:RawByteString;Timestamp:Int64);
begin if Length(Data)>0 then Stream.WriteBuffer(Data[1],Length(Data));if(Frames>0)and(Timestamp<=Last)then raise Exception.Create('Nonmonotonic H264 packet timestamp');Last:=Timestamp;Inc(Frames);end;
function ReadFacts(const FileName:string):TVideoFacts;
var Reader:IMFSourceReader;Media:IMFMediaType;Sample:IMFSample;Value:QWord;Stream,Flags:DWORD;Time,Duration:Int64;
begin
 FillChar(Result,SizeOf(Result),0);MFCheck(OpenReader(PWideChar(UTF8Decode(FileName)),nil,Reader),'Open actual high-FPS MP4');
 try
  MFCheck(Reader.GetNativeMediaType(MF_SOURCE_READER_FIRST_VIDEO_STREAM,0,Media),'Read native encoded video type');
  MFCheck(Media.GetUINT64(MF_MT_FRAME_RATE,Value),'Read actual encoded media frame rate');Result.N:=Value shr 32;Result.D:=Value and $FFFFFFFF;
  MFCheck(Media.GetUINT64(MF_MT_FRAME_SIZE,Value),'Read actual encoded dimensions');Result.W:=Value shr 32;Result.H:=Value and $FFFFFFFF;
  repeat
   Sample:=nil;Flags:=0;MFCheck(Reader.ReadSample(MF_SOURCE_READER_FIRST_VIDEO_STREAM,0,@Stream,@Flags,@Time,@Sample),'Read actual encoded MP4 sample');
   if Sample<>nil then begin if Result.Frames=0 then Result.First:=Time;Result.Last:=Time;Duration:=0;Sample.GetSampleDuration(Duration);Result.Ending:=Time+Duration;Inc(Result.Frames);end;
   if(Flags and 2)<>0 then Break;
  until False;
 finally Sample:=nil;Media:=nil;Reader:=nil;end;
 Check(MFReadVideoMetadata(FileName,Result.Duration,Result.W,Result.H),'native metadata opens the finalized high-FPS movie');
end;
procedure Pump(Milliseconds:Integer);
var Started:QWord;
begin Started:=GetTickCount64;repeat Recorder.Poll;if Recorder.State=rsError then raise Exception.Create(Recorder.ErrorText);Sleep(2);until GetTickCount64-Started>=QWord(Milliseconds);end;
function Unsupported240(const MessageText:string;const HResult:string):Boolean;
begin Result:=(FPS=240)and(Pos('240 FPS',MessageText)>0)and(Pos(HResult,MessageText)>0);end;
procedure SaveManifest;
begin
 if(Manifest=nil)or(Base='')then Exit;
 Log:=TStringList.Create;try Log.Text:=Manifest.AsJSON;Log.SaveToFile(Base+'\manifest.json');finally Log.Free;end;
end;
begin
 Recorder:=nil;Writer:=nil;Encoder:=nil;Receiver:=nil;Manifest:=nil;Module:=0;
 try
  DefaultSystemCodePage:=CP_UTF8;SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  Base:=ExpandFileName('lib\high-fps\run-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  Check(RecorderCaptureSource='synthetic','test executable cannot acquire user desktop pixels');Config:=LoadToolsConfig;
  Check((Config.RecordFPS=30)and(Config.LiveFPS=15),'legacy default frame rates remain 30 and 15');Manifest:=TJSONArray.Create;
  for FPS in Rates do begin
   Config.RecordFPS:=FPS;Config.LiveFPS:=FPS;Check(ValidateToolsConfig(Config,Error),'configuration accepts the requested high frame rate');SaveToolsConfig(Config);Config:=LoadToolsConfig;
   Check((Config.RecordFPS=FPS)and(Config.LiveFPS=FPS),'high frame-rate settings survive JSON reload');
   Sum:=0;Previous:=0;
   for I:=0 to FPS*2-1 do begin Inc(Sum,VideoFrameDuration(I,FPS));Q:=VideoFrameTime(I+1,FPS);if Q<=Previous then raise Exception.Create('nonmonotonic rational deadline');Previous:=Q;end;
   Check(Sum=VideoSecond*2,'rational frame durations cover exactly two seconds without integer-millisecond drift');
   Q:=VideoNextDeadline(VideoSecond+123,FPS);Check((Q>VideoSecond+123)and(Q<=VideoSecond+123+VideoSecond div QWord(FPS)+1),'a late frame skips directly to a future rational deadline');
  end;
  Failed:=False;try VideoNextDeadline(0,0);except on E:EConvertError do Failed:=True;end;Check(Failed,'invalid zero FPS is rejected before division');
  MFThreadStartup;
  try
   Module:=LoadLibraryExW('mfreadwrite.dll',0,$800);Pointer(OpenReader):=GetProcAddress(Module,'MFCreateSourceReaderFromURL');Check(Assigned(OpenReader),'system source reader is available for actual media-type/sample verification');
   SetLength(RGB,Width*Height);SetLength(YUV,Width*Height*3 div 2);
   for FPS in Rates do begin
    Path:=Base+'\offline-'+IntToStr(FPS)+'.mp4';Failed:=False;
    try Writer:=TMFVideoWriter.Create(Path,Width,Height,FPS,2000000);
    except on E:Exception do begin
     Check(Unsupported240(E.Message,'0xC00D36B4'),'only an explicit system media-type rejection is accepted as unsupported 240 FPS');
     Failed:=True;Manifest.Add(TJSONObject.Create(['fps',FPS,'kind','RGB32 MP4','supported',False,'error',E.Message]));WriteLn('UNSUPPORTED ',E.Message);
    end;end;
    if not Failed then begin
     try for I:=0 to FPS*2-1 do begin for J:=0 to High(RGB)do RGB[J]:=DWORD((I*5)and 255)or DWORD(((J div Width)and 255)shl 8)or $00300000;Writer.WriteRGB32(@RGB[0],Length(RGB)*4,VideoFrameTime(I,FPS),VideoFrameDuration(I,FPS));end;Writer.Finish;finally FreeAndNil(Writer);end;
     Facts:=ReadFacts(Path);WriteLn('MEDIA target=',FPS,' rate=',Facts.N,'/',Facts.D,' samples=',Facts.Frames,' duration=',Facts.Duration);Check(MatchesRate(Facts,FPS),'finalized MP4 native media type preserves requested '+IntToStr(FPS)+' FPS within one 100ns tick');
     Check((Facts.Frames=FPS*2)and(Facts.W=Width)and(Facts.H=Height),'actual MP4 sample count and dimensions match the complete synthetic input');
     Check((Facts.Duration>=1999)and(Facts.Duration<=2001),'offline high-FPS MP4 has a real two-second timeline');
     Manifest.Add(TJSONObject.Create(['fps',FPS,'kind','RGB32 MP4','supported',True,'path',Path,'frames',Facts.Frames,'durationMS',Int64(Facts.Duration),'nativeNumerator',Int64(Facts.N),'nativeDenominator',Int64(Facts.D)]));
    end;
    Path:=Base+'\nv12-'+IntToStr(FPS)+'.h264';Receiver:=TReceiver.Create;Receiver.Stream:=TFileStream.Create(Path,fmCreate);
    try
     Failed:=False;try Encoder:=TNativeH264Encoder.Create(Width,Height,FPS,2000000,@Receiver.Packet);
     except on E:Exception do begin
      Check(Unsupported240(E.Message,'0x80004005'),'direct NV12 240 FPS failure is explicit and cannot masquerade as a successful fallback');
      Failed:=True;Manifest.Add(TJSONObject.Create(['fps',FPS,'kind','NV12 H264','supported',False,'error',E.Message]));WriteLn('UNSUPPORTED ',E.Message);
     end;end;
     if not Failed then begin try
      if Encoder.Header<>''then Receiver.Stream.WriteBuffer(Encoder.Header[1],Length(Encoder.Header));
      for I:=0 to FPS*2-1 do begin FillChar(YUV[0],Width*Height,16+(I mod 220));FillChar(YUV[Width*Height],Width*Height div 2,128);Encoder.EncodeNV12(@YUV[0],Length(YUV),VideoFrameTime(I,FPS));end;
     finally FreeAndNil(Encoder);end;
     Check((Receiver.Frames>=FPS*2-1)and(Receiver.Stream.Size>100),'native NV12 H264 encoder emits a complete real high-FPS bitstream');
     Row:=TJSONObject.Create(['fps',FPS,'kind','NV12 H264','supported',True,'h264',Path,'h264Frames',Receiver.Frames,'h264Last100NS',Receiver.Last]);Manifest.Add(Row);end;
    finally Receiver.Stream.Free;FreeAndNil(Receiver);end;
   end;
  finally if Module<>0 then FreeLibrary(Module);MFThreadShutdown;end;
  for FPS in Rates do begin
   Config:=LoadToolsConfig;Config.RecordDir:=Base;Config.RecordFPS:=FPS;Config.RecordCursor:=False;Recorder:=TScreenRecorder.Create;
   try
    BeforeIndex:=LoadConfigValue('mediaLibrary');try if BeforeIndex=nil then IndexJSON:=''else IndexJSON:=BeforeIndex.AsJSON;finally BeforeIndex.Free;end;
    Recorder.Start(Types.Rect(0,0,Width,Height),Config);At:=GetTickCount64;
    while(Recorder.ElapsedMS=0)and Recorder.Active and(GetTickCount64-At<15000)do begin Recorder.Poll;Sleep(2);end;
    if Recorder.State=rsError then begin
     Check(Unsupported240(Recorder.ErrorText,'0xC00D36B4'),'unsupported real-time recording fails explicitly without silently lowering requested FPS');
     Check(not FileExists(Recorder.OutputFile),'unsupported recording leaves no zero-frame completed MP4');
     AfterIndex:=LoadConfigValue('mediaLibrary');try if AfterIndex=nil then Error:=''else Error:=AfterIndex.AsJSON;finally AfterIndex.Free;end;
     Check(IndexJSON=Error,'unsupported recording cannot insert an unfinished movie into the media index');
     Manifest.Add(TJSONObject.Create(['fps',FPS,'kind','synthetic worker','supported',False,'error',Recorder.ErrorText]));Continue;
    end;
    Check(Recorder.ElapsedMS>0,'synthetic worker actually starts its high-resolution recording clock');Pump(1150);Recorder.Stop;At:=GetTickCount64;
    while Recorder.Active and(GetTickCount64-At<15000)do Pump(2);Check(Recorder.State=rsIdle,'high-FPS synthetic worker finalizes MP4 without a fallback or stall');Elapsed:=Recorder.ElapsedMS;
    MFThreadStartup;try Facts:=ReadFacts(Recorder.OutputFile);finally MFThreadShutdown;end;
    WriteLn('WORKER_MEDIA target=',FPS,' rate=',Facts.N,'/',Facts.D,' samples=',Facts.Frames,' duration=',Facts.Duration);
    Check(MatchesRate(Facts,FPS),'real-time worker writes the requested rate into its actual MP4 media type');
    Check((Facts.Duration>0)and(Abs(Int64(Facts.Duration)-Int64(Elapsed))<=Int64((1000+FPS-1)div FPS+2)),'worker movie duration follows measured monotonic elapsed time');
    Check((Facts.Frames>1)and(QWord(Facts.Frames)<=((Elapsed+1000 div FPS+2)*QWord(FPS)div 1000)+2),'worker capture count never exceeds its requested rational FPS');
    Row:=TJSONObject.Create(['fps',FPS,'mp4',Recorder.OutputFile,'frames',Facts.Frames,'durationMS',Int64(Facts.Duration),'elapsedMS',Int64(Elapsed),'nativeNumerator',Int64(Facts.N),'nativeDenominator',Int64(Facts.D)]);Manifest.Add(Row);
    WriteLn('OBSERVED target=',FPS,' captured=',Facts.Frames,' durationMS=',Facts.Duration,' elapsedMS=',Elapsed);
   finally FreeAndNil(Recorder);end;
  end;
  SaveManifest;
  WriteLn('MANIFEST ',Base+'\manifest.json');WriteLn('PASS ',Checks,' synthetic rational-cadence/native H264/MP4 checks; no user desktop or live server');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 SaveManifest;Manifest.Free;
end.
