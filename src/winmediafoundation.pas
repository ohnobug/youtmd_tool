unit WinMediaFoundation;

{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}

interface

uses AppLanguage, Windows, SysUtils, ActiveX;

type
  IMFAttributes = interface;
  IMFMediaType = interface;
  IMFMediaBuffer = interface;
  IMFSample = interface;

  { ABI follows Windows SDK 10.0.26100 mfobjects.h. PROPVARIANT parameters are
    pointers so callers can use ActiveX.TPropVariant without ABI assumptions. }
  IMFAttributes = interface(IUnknown)
    ['{2CD2D921-C447-44A7-A13C-4ADABFC247E3}']
    function GetItem(const Key:TGUID; Value:Pointer):HRESULT;stdcall;
    function GetItemType(const Key:TGUID; out Value:DWORD):HRESULT;stdcall;
    function CompareItem(const Key:TGUID; Value:Pointer; out Same:BOOL):HRESULT;stdcall;
    function Compare(Theirs:IMFAttributes; MatchType:Integer; out Same:BOOL):HRESULT;stdcall;
    function GetUINT32(const Key:TGUID; out Value:DWORD):HRESULT;stdcall;
    function GetUINT64(const Key:TGUID; out Value:QWord):HRESULT;stdcall;
    function GetDouble(const Key:TGUID; out Value:Double):HRESULT;stdcall;
    function GetGUID(const Key:TGUID; out Value:TGUID):HRESULT;stdcall;
    function GetStringLength(const Key:TGUID; out Length:DWORD):HRESULT;stdcall;
    function GetString(const Key:TGUID; Value:PWideChar; Capacity:DWORD; Length:PDWORD):HRESULT;stdcall;
    function GetAllocatedString(const Key:TGUID; out Value:PWideChar; out Length:DWORD):HRESULT;stdcall;
    function GetBlobSize(const Key:TGUID; out Size:DWORD):HRESULT;stdcall;
    function GetBlob(const Key:TGUID; Buffer:Pointer; Capacity:DWORD; Size:PDWORD):HRESULT;stdcall;
    function GetAllocatedBlob(const Key:TGUID; out Buffer:Pointer; out Size:DWORD):HRESULT;stdcall;
    function GetUnknown(const Key,IID:TGUID; out Obj):HRESULT;stdcall;
    function SetItem(const Key:TGUID; Value:Pointer):HRESULT;stdcall;
    function DeleteItem(const Key:TGUID):HRESULT;stdcall;
    function DeleteAllItems:HRESULT;stdcall;
    function SetUINT32(const Key:TGUID; Value:DWORD):HRESULT;stdcall;
    function SetUINT64(const Key:TGUID; Value:QWord):HRESULT;stdcall;
    function SetDouble(const Key:TGUID; Value:Double):HRESULT;stdcall;
    function SetGUID(const Key,Value:TGUID):HRESULT;stdcall;
    function SetString(const Key:TGUID; Value:PWideChar):HRESULT;stdcall;
    function SetBlob(const Key:TGUID; Buffer:Pointer; Size:DWORD):HRESULT;stdcall;
    function SetUnknown(const Key:TGUID; Obj:IUnknown):HRESULT;stdcall;
    function LockStore:HRESULT;stdcall;
    function UnlockStore:HRESULT;stdcall;
    function GetCount(out Count:DWORD):HRESULT;stdcall;
    function GetItemByIndex(Index:DWORD; out Key:TGUID; Value:Pointer):HRESULT;stdcall;
    function CopyAllItems(Dest:IMFAttributes):HRESULT;stdcall;
  end;

  IMFMediaType = interface(IMFAttributes)
    ['{44AE0FA8-EA31-4109-8D2E-4CAE4997C555}']
    function GetMajorType(out Major:TGUID):HRESULT;stdcall;
    function IsCompressedFormat(out Compressed:BOOL):HRESULT;stdcall;
    function IsEqual(Other:IMFMediaType; out Flags:DWORD):HRESULT;stdcall;
    function GetRepresentation(Representation:TGUID; out Data:Pointer):HRESULT;stdcall;
    function FreeRepresentation(Representation:TGUID; Data:Pointer):HRESULT;stdcall;
  end;

  IMFMediaBuffer = interface(IUnknown)
    ['{045FA593-8799-42B8-BC8D-8968C6453507}']
    function Lock(out Data:Pointer; MaxLength,CurrentLength:PDWORD):HRESULT;stdcall;
    function Unlock:HRESULT;stdcall;
    function GetCurrentLength(out Length:DWORD):HRESULT;stdcall;
    function SetCurrentLength(Length:DWORD):HRESULT;stdcall;
    function GetMaxLength(out Length:DWORD):HRESULT;stdcall;
  end;

  IMFSample = interface(IMFAttributes)
    ['{C40A00F2-B93A-4D80-AE8C-5A1C634F58E4}']
    function GetSampleFlags(out Flags:DWORD):HRESULT;stdcall;
    function SetSampleFlags(Flags:DWORD):HRESULT;stdcall;
    function GetSampleTime(out Time:Int64):HRESULT;stdcall;
    function SetSampleTime(Time:Int64):HRESULT;stdcall;
    function GetSampleDuration(out Duration:Int64):HRESULT;stdcall;
    function SetSampleDuration(Duration:Int64):HRESULT;stdcall;
    function GetBufferCount(out Count:DWORD):HRESULT;stdcall;
    function GetBufferByIndex(Index:DWORD; out Buffer:IMFMediaBuffer):HRESULT;stdcall;
    function ConvertToContiguousBuffer(out Buffer:IMFMediaBuffer):HRESULT;stdcall;
    function AddBuffer(Buffer:IMFMediaBuffer):HRESULT;stdcall;
    function RemoveBufferByIndex(Index:DWORD):HRESULT;stdcall;
    function RemoveAllBuffers:HRESULT;stdcall;
    function GetTotalLength(out Length:DWORD):HRESULT;stdcall;
    function CopyToBuffer(Buffer:IMFMediaBuffer):HRESULT;stdcall;
  end;

  IMFSinkWriter = interface(IUnknown)
    ['{3137F1CD-FE5E-4805-A5D8-FB477448CB3D}']
    function AddStream(MediaType:IMFMediaType; out Stream:DWORD):HRESULT;stdcall;
    function SetInputMediaType(Stream:DWORD; MediaType:IMFMediaType; Parameters:IMFAttributes):HRESULT;stdcall;
    function BeginWriting:HRESULT;stdcall;
    function WriteSample(Stream:DWORD; Sample:IMFSample):HRESULT;stdcall;
    function SendStreamTick(Stream:DWORD; Time:Int64):HRESULT;stdcall;
    function PlaceMarker(Stream:DWORD; Context:Pointer):HRESULT;stdcall;
    function NotifyEndOfSegment(Stream:DWORD):HRESULT;stdcall;
    function Flush(Stream:DWORD):HRESULT;stdcall;
    function FinalizeFile:HRESULT;stdcall;
    function GetServiceForStream(Stream:DWORD; const Service,IID:TGUID; out Obj):HRESULT;stdcall;
    function GetStatistics(Stream:DWORD; Statistics:Pointer):HRESULT;stdcall;
  end;

  IMFSourceReader = interface(IUnknown)
    ['{70AE66F2-C809-4E4F-8915-BDCB406B7993}']
    function GetStreamSelection(Stream:DWORD; out Selected:BOOL):HRESULT;stdcall;
    function SetStreamSelection(Stream:DWORD; Selected:BOOL):HRESULT;stdcall;
    function GetNativeMediaType(Stream,Index:DWORD; out MediaType:IMFMediaType):HRESULT;stdcall;
    function GetCurrentMediaType(Stream:DWORD; out MediaType:IMFMediaType):HRESULT;stdcall;
    function SetCurrentMediaType(Stream:DWORD; Reserved:PDWORD; MediaType:IMFMediaType):HRESULT;stdcall;
    function SetCurrentPosition(const Format:TGUID; Position:Pointer):HRESULT;stdcall;
    function ReadSample(Stream,Flags:DWORD; ActualStream,StreamFlags:PDWORD; Time:PInt64; Sample:Pointer):HRESULT;stdcall;
    function Flush(Stream:DWORD):HRESULT;stdcall;
    function GetServiceForStream(Stream:DWORD; const Service,IID:TGUID; out Obj):HRESULT;stdcall;
    function GetPresentationAttribute(Stream:DWORD; const Key:TGUID; Value:Pointer):HRESULT;stdcall;
  end;

  TMFVideoWriter = class
  private
    FWriter:IMFSinkWriter;
    FStream,FAudioStream:DWORD;
    FAudioEnabled:Boolean;
    FWidth,FHeight:Integer;
    FFinished:Boolean;
  public
    constructor Create(const Path:string; Width,Height,FPS,Bitrate:Integer;AudioEnabled:Boolean=False);
    destructor Destroy;override;
    procedure WriteRGB32(Data:Pointer; Bytes:DWORD; Timestamp,Duration:Int64);
    procedure WritePCM16(Data:Pointer;Frames:DWORD;StartFrame:Int64);
    procedure Finish;
  end;

const
  MFMediaType_Audio:TGUID='{73647561-0000-0010-8000-00AA00389B71}';
  MFAudioFormat_AAC:TGUID='{00001610-0000-0010-8000-00AA00389B71}';
  MFAudioFormat_PCM:TGUID='{00000001-0000-0010-8000-00AA00389B71}';
  MF_MT_AUDIO_NUM_CHANNELS:TGUID='{37E48BF5-645E-4C5B-89DE-ADA9E29B696A}';
  MF_MT_AUDIO_SAMPLES_PER_SECOND:TGUID='{5FAEEAE7-0290-4C31-9E8A-C534F68D9DBA}';
  MF_MT_AUDIO_BLOCK_ALIGNMENT:TGUID='{322DE230-9EEB-43BD-AB7A-FF412251541D}';
  MF_MT_AUDIO_AVG_BYTES_PER_SECOND:TGUID='{1AAB75C8-CFEF-451C-AB95-AC034B8E1731}';
  MF_MT_AUDIO_BITS_PER_SAMPLE:TGUID='{F2DEB57F-40FA-4764-AA33-ED4F2D1FF669}';
  MF_MT_MAJOR_TYPE:TGUID='{48EBA18E-F8C9-4687-BF11-0A74C9F96A8F}';
  MF_MT_SUBTYPE:TGUID='{F7E34C9A-42E8-4714-B74B-CB29D72C35E5}';
  MF_MT_FRAME_SIZE:TGUID='{1652C33D-D6B2-4012-B834-72030849A37D}';
  MF_MT_FRAME_RATE:TGUID='{C459A2E8-3D2C-4E44-B132-FEE5156C7BB0}';
  MF_MT_PIXEL_ASPECT_RATIO:TGUID='{C6376A1E-8D0A-4027-BE45-6D9A0AD39BB6}';
  MF_MT_INTERLACE_MODE:TGUID='{E2724BB8-E676-4806-B4B2-A8D6EFB44CCD}';
  MF_MT_AVG_BITRATE:TGUID='{20332624-FB0D-4D9E-BD0D-CBF6786C102E}';
  MF_MT_DEFAULT_STRIDE:TGUID='{644B4E48-1E02-4516-B0EB-C01CA9D49AC6}';
  MFMediaType_Video:TGUID='{73646976-0000-0010-8000-00AA00389B71}';
  MFVideoFormat_RGB32:TGUID='{00000016-0000-0010-8000-00AA00389B71}';
  MFVideoFormat_NV12:TGUID='{3231564E-0000-0010-8000-00AA00389B71}';
  MFVideoFormat_H264:TGUID='{34363248-0000-0010-8000-00AA00389B71}';
  MF_READWRITE_ENABLE_HARDWARE_TRANSFORMS:TGUID='{A634A91C-822B-41B9-A494-4DE4643612B0}';
  MF_PD_DURATION:TGUID='{6C990D33-BB8E-477A-8598-0D5D96FCD88A}';
  MF_SOURCE_READER_FIRST_VIDEO_STREAM=DWORD($FFFFFFFC);
  MF_SOURCE_READER_MEDIASOURCE=DWORD($FFFFFFFF);

var
  MFCreateMediaType:function(out MediaType:IMFMediaType):HRESULT;stdcall;
  MFCreateAttributes:function(out Attributes:IMFAttributes; InitialSize:DWORD):HRESULT;stdcall;
  MFCreateMemoryBuffer:function(Size:DWORD; out Buffer:IMFMediaBuffer):HRESULT;stdcall;
  MFCreateSample:function(out Sample:IMFSample):HRESULT;stdcall;

procedure MFCheck(HR:HRESULT;const Operation:string);
function MediaFoundationAvailable:Boolean;
procedure MFThreadStartup;
procedure MFThreadShutdown;
function MFPack(HighValue,LowValue:DWORD):QWord;
function MFReadVideoMetadata(const Path:string;out DurationMS:QWord;out Width,Height:Integer):Boolean;

implementation
uses NativeErrors;

function ClearPropVariant(var V:TPropVariant):HRESULT;stdcall;external 'ole32.dll' name 'PropVariantClear';

var
  Platform,ReadWrite:HMODULE;
  InitGuard:TRTLCriticalSection;
  Startup:function(Version,Flags:DWORD):HRESULT;stdcall;
  Shutdown:function:HRESULT;stdcall;
  CreateWriter:function(URL:PWideChar; ByteStream:Pointer; Attributes:IMFAttributes;out Writer:IMFSinkWriter):HRESULT;stdcall;
  CreateReader:function(URL:PWideChar; Attributes:IMFAttributes;out Reader:IMFSourceReader):HRESULT;stdcall;

procedure MFCheck(HR:HRESULT;const Operation:string);
begin if HR<0 then raise Exception.Create(MediaOperationError(Operation,HR));end;

function MediaFoundationAvailable:Boolean;
begin
  EnterCriticalSection(InitGuard);
  try
    if Platform=0 then Platform:=LoadLibraryExW('mfplat.dll',0,$800);
    if ReadWrite=0 then ReadWrite:=LoadLibraryExW('mfreadwrite.dll',0,$800);
    if(Platform=0)or(ReadWrite=0)then Exit(False);
    Pointer(Startup):=GetProcAddress(Platform,'MFStartup');Pointer(Shutdown):=GetProcAddress(Platform,'MFShutdown');
    Pointer(MFCreateMediaType):=GetProcAddress(Platform,'MFCreateMediaType');Pointer(MFCreateAttributes):=GetProcAddress(Platform,'MFCreateAttributes');
    Pointer(MFCreateMemoryBuffer):=GetProcAddress(Platform,'MFCreateMemoryBuffer');Pointer(MFCreateSample):=GetProcAddress(Platform,'MFCreateSample');
    Pointer(CreateWriter):=GetProcAddress(ReadWrite,'MFCreateSinkWriterFromURL');Pointer(CreateReader):=GetProcAddress(ReadWrite,'MFCreateSourceReaderFromURL');
    Result:=Assigned(Startup)and Assigned(Shutdown)and Assigned(MFCreateMediaType)and Assigned(MFCreateAttributes)and Assigned(MFCreateMemoryBuffer)and Assigned(MFCreateSample)and Assigned(CreateWriter)and Assigned(CreateReader);
  finally LeaveCriticalSection(InitGuard);end;
end;

procedure MFThreadStartup;
var HR:HRESULT;
begin
  if not MediaFoundationAvailable then raise Exception.Create(Tr('系统未安装 Media Foundation；Windows N 版请先在可选功能中安装 Media Feature Pack。'));
  MFCheck(CoInitializeEx(nil,COINIT_MULTITHREADED),Tr('初始化录屏 COM'));
  HR:=Startup($00020070,0);if HR<0 then begin CoUninitialize;MFCheck(HR,Tr('初始化 Windows 媒体平台'));end;
end;
procedure MFThreadShutdown;
begin if Assigned(Shutdown)then Shutdown();CoUninitialize;end;
function MFPack(HighValue,LowValue:DWORD):QWord;
begin Result:=(QWord(HighValue)shl 32)or LowValue;end;

constructor TMFVideoWriter.Create(const Path:string;Width,Height,FPS,Bitrate:Integer;AudioEnabled:Boolean);
var OutputType,InputType:IMFMediaType;A:IMFAttributes;
  procedure VideoType(T:IMFMediaType;const Subtype:TGUID);
  begin
    MFCheck(T.SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Video),Tr('设置视频类型'));
    MFCheck(T.SetGUID(MF_MT_SUBTYPE,Subtype),Tr('设置视频格式'));
    MFCheck(T.SetUINT32(MF_MT_INTERLACE_MODE,2),Tr('设置逐行扫描'));
    MFCheck(T.SetUINT64(MF_MT_FRAME_SIZE,MFPack(Width,Height)),Tr('设置视频尺寸'));
    MFCheck(T.SetUINT64(MF_MT_FRAME_RATE,MFPack(FPS,1)),Tr('设置视频帧率'));
    MFCheck(T.SetUINT64(MF_MT_PIXEL_ASPECT_RATIO,MFPack(1,1)),Tr('设置像素比例'));
  end;
begin
  inherited Create;FWidth:=Width;FHeight:=Height;
  if(FPS<1)or(FPS>240)then raise EConvertError.Create(Tr('请检查帧率设置。'));
  MFCheck(MFCreateAttributes(A,1),Tr('创建编码参数'));
  // The inbox software H.264 encoder is available independently of GPU vendor
  // drivers. Keep the portable tool deterministic across normal Win11 machines.
  MFCheck(A.SetUINT32(MF_READWRITE_ENABLE_HARDWARE_TRANSFORMS,0),Tr('设置系统 H.264 编码'));
  MFCheck(CreateWriter(PWideChar(UTF8Decode(Path)),nil,A,FWriter),Tr('创建 MP4 文件'));
  MFCheck(MFCreateMediaType(OutputType),Tr('创建 H.264 类型'));VideoType(OutputType,MFVideoFormat_H264);
  MFCheck(OutputType.SetUINT32(MF_MT_AVG_BITRATE,Bitrate),Tr('设置视频码率'));
  MFCheck(FWriter.AddStream(OutputType,FStream),Tr('添加 H.264 视频轨'));
  MFCheck(MFCreateMediaType(InputType),Tr('创建 RGB 类型'));VideoType(InputType,MFVideoFormat_RGB32);
  // RGB32 is bottom-up by default; our GDI DIB is explicitly top-down.
  MFCheck(InputType.SetUINT32(MF_MT_DEFAULT_STRIDE,DWORD(Width*4)),Tr('设置 RGB 行距'));
  MFCheck(FWriter.SetInputMediaType(FStream,InputType,nil),
    EncoderConfigurationError(Width,Height,FPS));
  FAudioEnabled:=AudioEnabled;
  if FAudioEnabled then begin
   MFCheck(MFCreateMediaType(OutputType),Tr('录制声音'));
   MFCheck(OutputType.SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Audio),Tr('录制声音'));
   MFCheck(OutputType.SetGUID(MF_MT_SUBTYPE,MFAudioFormat_AAC),Tr('录制声音'));
   MFCheck(OutputType.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS,2),Tr('录制声音'));
   MFCheck(OutputType.SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND,48000),Tr('录制声音'));
   MFCheck(OutputType.SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE,16),Tr('录制声音'));
   MFCheck(OutputType.SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND,20000),Tr('录制声音'));
   MFCheck(FWriter.AddStream(OutputType,FAudioStream),Tr('录制声音'));
   MFCheck(MFCreateMediaType(InputType),Tr('录制声音'));
   MFCheck(InputType.SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Audio),Tr('录制声音'));
   MFCheck(InputType.SetGUID(MF_MT_SUBTYPE,MFAudioFormat_PCM),Tr('录制声音'));
   MFCheck(InputType.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS,2),Tr('录制声音'));
   MFCheck(InputType.SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND,48000),Tr('录制声音'));
   MFCheck(InputType.SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE,16),Tr('录制声音'));
   MFCheck(InputType.SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT,4),Tr('录制声音'));
   MFCheck(InputType.SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND,192000),Tr('录制声音'));
   MFCheck(FWriter.SetInputMediaType(FAudioStream,InputType,nil),Tr('录制声音'));
  end;
  MFCheck(FWriter.BeginWriting,Tr('开始 MP4 录制'));
end;
destructor TMFVideoWriter.Destroy;
begin FWriter:=nil;inherited;end;
procedure TMFVideoWriter.WriteRGB32(Data:Pointer;Bytes:DWORD;Timestamp,Duration:Int64);
var Buffer:IMFMediaBuffer;Sample:IMFSample;P:Pointer;
begin
  if FFinished then raise Exception.Create(Tr('录像文件已结束'));
  if Bytes<>DWORD(FWidth*FHeight*4)then raise Exception.Create(Tr('录像帧尺寸错误'));
  MFCheck(MFCreateMemoryBuffer(Bytes,Buffer),Tr('分配视频帧'));MFCheck(Buffer.Lock(P,nil,nil),Tr('写入视频帧'));
  try Move(Data^,P^,Bytes);finally Buffer.Unlock;end;
  MFCheck(Buffer.SetCurrentLength(Bytes),Tr('设置帧长度'));MFCheck(MFCreateSample(Sample),Tr('创建视频帧'));
  MFCheck(Sample.AddBuffer(Buffer),Tr('添加视频帧'));MFCheck(Sample.SetSampleTime(Timestamp),Tr('设置视频时间戳'));MFCheck(Sample.SetSampleDuration(Duration),Tr('设置帧时长'));
  MFCheck(FWriter.WriteSample(FStream,Sample),Tr('编码视频帧'));
end;
procedure TMFVideoWriter.WritePCM16(Data:Pointer;Frames:DWORD;StartFrame:Int64);
var Buffer:IMFMediaBuffer;Sample:IMFSample;P:Pointer;Bytes:DWORD;
begin
 if not FAudioEnabled or FFinished then raise Exception.Create(Tr('录制声音'));
 if Frames=0 then Exit;
 Bytes:=Frames*4;
 MFCheck(MFCreateMemoryBuffer(Bytes,Buffer),Tr('录制声音'));MFCheck(Buffer.Lock(P,nil,nil),Tr('录制声音'));
 try Move(Data^,P^,Bytes);finally Buffer.Unlock;end;
 MFCheck(Buffer.SetCurrentLength(Bytes),Tr('录制声音'));MFCheck(MFCreateSample(Sample),Tr('录制声音'));
 MFCheck(Sample.AddBuffer(Buffer),Tr('录制声音'));
 MFCheck(Sample.SetSampleTime(StartFrame*10000000 div 48000),Tr('录制声音'));
 MFCheck(Sample.SetSampleDuration((StartFrame+Frames)*10000000 div 48000-StartFrame*10000000 div 48000),Tr('录制声音'));
 MFCheck(FWriter.WriteSample(FAudioStream,Sample),Tr('录制声音'));
end;
procedure TMFVideoWriter.Finish;
begin if not FFinished then begin MFCheck(FWriter.FinalizeFile,Tr('保存 MP4 录像'));FFinished:=True;end;FWriter:=nil;end;
function MFReadVideoMetadata(const Path:string;out DurationMS:QWord;out Width,Height:Integer):Boolean;
var Reader:IMFSourceReader;T:IMFMediaType;Size:QWord;V:TPropVariant;
begin
  Result:=False;DurationMS:=0;Width:=0;Height:=0;
  if CreateReader(PWideChar(UTF8Decode(Path)),nil,Reader)<0 then Exit;
  if Reader.GetNativeMediaType(MF_SOURCE_READER_FIRST_VIDEO_STREAM,0,T)<0 then Exit;
  if T.GetUINT64(MF_MT_FRAME_SIZE,Size)<0 then Exit;Width:=Size shr 32;Height:=Size and $FFFFFFFF;
  FillChar(V,SizeOf(V),0);
  if Reader.GetPresentationAttribute(MF_SOURCE_READER_MEDIASOURCE,MF_PD_DURATION,@V)>=0 then
  begin if V.vt=VT_UI8 then DurationMS:=V.uhVal.QuadPart div 10000;ClearPropVariant(V);end;
  Result:=(Width>0)and(Height>0);
end;
initialization InitializeCriticalSection(InitGuard);
finalization DeleteCriticalSection(InitGuard);
end.
