unit RecordingAudio;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses Windows,SysUtils,ActiveX,ToolsConfig,WinMediaFoundation;
const RecordingAudioRate=48000;RecordingAudioChannels=2;
type
 ERecordingAudioUnavailable=class(Exception);
 TAudioSamples=array of SmallInt;
 IAudioClient=interface(IUnknown)
 ['{1CB9AD4C-DBFA-4C32-B178-C2F568A703B2}']
  function Initialize(ShareMode:Integer;Flags:DWORD;Duration,Period:Int64;Format:Pointer;Session:Pointer):HRESULT;stdcall;
  function GetBufferSize(out Frames:UINT):HRESULT;stdcall;
  function GetStreamLatency(out Latency:Int64):HRESULT;stdcall;
  function GetCurrentPadding(out Frames:UINT):HRESULT;stdcall;
  function IsFormatSupported(Mode:Integer;Format,Closest:Pointer):HRESULT;stdcall;
  function GetMixFormat(out Format:Pointer):HRESULT;stdcall;
  function GetDevicePeriod(Default,Minimum:Pointer):HRESULT;stdcall;
  function Start:HRESULT;stdcall;
  function Stop:HRESULT;stdcall;
  function Reset:HRESULT;stdcall;
  function SetEventHandle(Event:THandle):HRESULT;stdcall;
  function GetService(const IID:TGUID;out Obj):HRESULT;stdcall;
 end;
 IAudioCaptureClient=interface(IUnknown)
 ['{C8ADBD64-E71E-48A0-A4DE-185C395CD317}']
  function GetBuffer(out Data:Pointer;out Frames,Flags:UINT;DevicePosition,QPCPosition:PQWord):HRESULT;stdcall;
  function ReleaseBuffer(Frames:UINT):HRESULT;stdcall;
  function GetNextPacketSize(out Frames:UINT):HRESULT;stdcall;
 end;
 TAudioEndpoint=class
 private Client:IAudioClient;Capture:IAudioCaptureClient;
 public constructor Create(Loopback:Boolean;StartCapture:Boolean=True);destructor Destroy;override;
 end;
 TRecordingAudio=class
 private
  FSystem,FMicrophone:TAudioEndpoint;
  FWriter:TMFVideoWriter;
  FWritten:Int64;
  FTags:array of Int64;FLeft,FRight:array of LongInt;
  procedure Drain(Endpoint:TAudioEndpoint;Epoch,PausedTime:QWord;Discard:Boolean);
  procedure Emit(UntilFrame:Int64);
 public
  constructor Create(Source:TRecordingAudioSource;Writer:TMFVideoWriter);
  destructor Destroy;override;
  procedure AttachWriter(Writer:TMFVideoWriter);
  procedure Pump(Epoch,PausedTime,Elapsed:QWord;Paused,Flush:Boolean);
  procedure AddSamples(StartFrame:Int64;Data:PSmallInt;Frames:Integer;Silent:Boolean=False);
  property WrittenFrames:Int64 read FWritten;
 end;
function MixRecordingSample(A,B:LongInt):SmallInt;
implementation
uses Math,AppLanguage;
type
 IMMDevice=interface(IUnknown)
 ['{D666063F-1587-4E43-81F1-B948E807363F}']
  function Activate(const IID:TGUID;Context:DWORD;Params:Pointer;out Obj):HRESULT;stdcall;
  function OpenPropertyStore(Access:DWORD;out Store:IUnknown):HRESULT;stdcall;
  function GetId(out ID:PWideChar):HRESULT;stdcall;
  function GetState(out State:DWORD):HRESULT;stdcall;
 end;
 IMMDeviceEnumerator=interface(IUnknown)
 ['{A95664D2-9614-4F35-A746-DE8DB63617E6}']
  function EnumAudioEndpoints(Flow:Integer;Mask:DWORD;out Devices:IUnknown):HRESULT;stdcall;
  function GetDefaultAudioEndpoint(Flow,Role:Integer;out Device:IMMDevice):HRESULT;stdcall;
  function GetDevice(ID:PWideChar;out Device:IMMDevice):HRESULT;stdcall;
  function RegisterEndpointNotificationCallback(Callback:IUnknown):HRESULT;stdcall;
  function UnregisterEndpointNotificationCallback(Callback:IUnknown):HRESULT;stdcall;
 end;
 TPCMFormat=packed record FormatTag,Channels:Word;SamplesPerSec,AvgBytesPerSec:DWORD;BlockAlign,BitsPerSample,Extra:Word;end;
const
 CLSID_MMDeviceEnumerator:TGUID='{BCDE0395-E52F-467C-8E3D-C4579291692E}';
 IID_MMDeviceEnumerator:TGUID='{A95664D2-9614-4F35-A746-DE8DB63617E6}';
 IID_AudioClient:TGUID='{1CB9AD4C-DBFA-4C32-B178-C2F568A703B2}';
 IID_AudioCapture:TGUID='{C8ADBD64-E71E-48A0-A4DE-185C395CD317}';
 AudioRingFrames=RecordingAudioRate*4;
function MixRecordingSample(A,B:LongInt):SmallInt;
begin Result:=EnsureRange(Int64(A)+B,Int64(Low(SmallInt)),Int64(High(SmallInt)));end;
procedure AudioCheck(HR:HRESULT;const Operation:string);
begin if HR<0 then raise Exception.Create(TrFormat('无法打开录屏声音：%s（0x%s）',[Operation,IntToHex(DWORD(HR),8)]));end;
constructor TAudioEndpoint.Create(Loopback:Boolean;StartCapture:Boolean);
var Enumerator:IMMDeviceEnumerator;Device:IMMDevice;Format:TPCMFormat;Flags:DWORD;Flow:Integer;Operation:string;HR:HRESULT;
begin
 inherited Create;
 if Loopback then begin Flow:=0;Operation:=Tr('系统声音');end else begin Flow:=1;Operation:=Tr('麦克风');end;
 AudioCheck(CoCreateInstance(CLSID_MMDeviceEnumerator,nil,CLSCTX_INPROC_SERVER,IID_MMDeviceEnumerator,Enumerator),Operation);
 HR:=Enumerator.GetDefaultAudioEndpoint(Flow,1,Device);
 if DWORD(HR)=$80070490 then begin
  if Loopback then raise ERecordingAudioUnavailable.Create(Tr('未找到可用的系统声音设备，请连接设备后重试。'))
  else raise ERecordingAudioUnavailable.Create(Tr('未找到可用的麦克风，请连接设备后重试。'));
 end;
 AudioCheck(HR,Operation);
 AudioCheck(Device.Activate(IID_AudioClient,CLSCTX_INPROC_SERVER,nil,Client),Operation);
 FillChar(Format,SizeOf(Format),0);Format.FormatTag:=1;Format.Channels:=RecordingAudioChannels;Format.SamplesPerSec:=RecordingAudioRate;
 Format.BitsPerSample:=16;Format.BlockAlign:=4;Format.AvgBytesPerSec:=RecordingAudioRate*4;
 Flags:=$80000000 or $08000000;{AUTOCONVERTPCM | SRC_DEFAULT_QUALITY}
 if Loopback then Flags:=Flags or $00020000;
 AudioCheck(Client.Initialize(0,Flags,10000000,0,@Format,nil),Operation);
 AudioCheck(Client.GetService(IID_AudioCapture,Capture),Operation);
 if StartCapture then AudioCheck(Client.Start,Operation);
end;
destructor TAudioEndpoint.Destroy;
begin if Client<>nil then Client.Stop;Capture:=nil;Client:=nil;inherited;end;
constructor TRecordingAudio.Create(Source:TRecordingAudioSource;Writer:TMFVideoWriter);
var I:Integer;
begin
 inherited Create;FWriter:=Writer;
 SetLength(FTags,AudioRingFrames);SetLength(FLeft,AudioRingFrames);SetLength(FRight,AudioRingFrames);
 for I:=0 to High(FTags)do FTags[I]:=-1;
 {$ifndef OWC_SYNTHETIC_AUDIO}
 if Source in[rasSystem,rasSystemAndMicrophone]then FSystem:=TAudioEndpoint.Create(True);
 if Source in[rasMicrophone,rasSystemAndMicrophone]then FMicrophone:=TAudioEndpoint.Create(False);
 {$endif}
end;
destructor TRecordingAudio.Destroy;
begin FMicrophone.Free;FSystem.Free;inherited;end;
procedure TRecordingAudio.AttachWriter(Writer:TMFVideoWriter);
begin FWriter:=Writer;end;
procedure TRecordingAudio.AddSamples(StartFrame:Int64;Data:PSmallInt;Frames:Integer;Silent:Boolean);
var I,Slot:Integer;Frame:Int64;
begin
 for I:=0 to Frames-1 do begin
  Frame:=StartFrame+I;
  if(Frame>=FWritten)and(Frame<FWritten+AudioRingFrames)then begin
   Slot:=Frame mod AudioRingFrames;
   if FTags[Slot]<>Frame then begin FTags[Slot]:=Frame;FLeft[Slot]:=0;FRight[Slot]:=0;end;
   if not Silent then begin Inc(FLeft[Slot],Data[I*2]);Inc(FRight[Slot],Data[I*2+1]);end;
  end;
 end;
end;
procedure TRecordingAudio.Drain(Endpoint:TAudioEndpoint;Epoch,PausedTime:QWord;Discard:Boolean);
var Data:Pointer;Frames,Flags,Pending:UINT;DeviceTime,QPC:QWord;StartFrame:Int64;
begin
 if Endpoint=nil then Exit;
 AudioCheck(Endpoint.Capture.GetNextPacketSize(Pending),Tr('读取录屏声音'));
 while Pending<>0 do begin
  AudioCheck(Endpoint.Capture.GetBuffer(Data,Frames,Flags,@DeviceTime,@QPC),Tr('读取录屏声音'));
  try
   if not Discard then begin
    if(Flags and 4)<>0 then raise Exception.Create(Tr('录屏音频时间戳无效'));
    StartFrame:=(Int64(QPC)-Int64(Epoch)-Int64(PausedTime))*RecordingAudioRate div 10000000;
    AddSamples(StartFrame,PSmallInt(Data),Frames,(Flags and 2)<>0);
   end;
  finally Endpoint.Capture.ReleaseBuffer(Frames);end;
  AudioCheck(Endpoint.Capture.GetNextPacketSize(Pending),Tr('读取录屏声音'));
 end;
end;
procedure TRecordingAudio.Emit(UntilFrame:Int64);
var Samples:TAudioSamples;Frames,I,Slot:Integer;
begin
 SetLength(Samples,2048*2);
 while FWritten<UntilFrame do begin
  Frames:=Min(Int64(2048),UntilFrame-FWritten);
  for I:=0 to Frames-1 do begin
   Slot:=(FWritten+I)mod AudioRingFrames;
   if FTags[Slot]=FWritten+I then begin Samples[I*2]:=MixRecordingSample(FLeft[Slot],0);Samples[I*2+1]:=MixRecordingSample(FRight[Slot],0);end
   else begin Samples[I*2]:=0;Samples[I*2+1]:=0;end;
  end;
  FWriter.WritePCM16(@Samples[0],Frames,FWritten);Inc(FWritten,Frames);
 end;
end;
procedure TRecordingAudio.Pump(Epoch,PausedTime,Elapsed:QWord;Paused,Flush:Boolean);
var UntilTime:QWord;I:Integer;
begin
 Drain(FSystem,Epoch,PausedTime,Paused);Drain(FMicrophone,Epoch,PausedTime,Paused);
 if Paused and not Flush then Exit;
 UntilTime:=Elapsed;
 if not Flush then begin if UntilTime<=1000000 then Exit;Dec(UntilTime,1000000);end;
 Emit(Int64(UntilTime div 10000000)*RecordingAudioRate+Int64(UntilTime mod 10000000)*RecordingAudioRate div 10000000);
 if Flush then for I:=0 to High(FTags)do FTags[I]:=-1;
end;
end.
