unit NativeH264;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses AppLanguage, Classes,SysUtils,Windows,ActiveX,WinMediaFoundation;
type
  TH264PacketEvent=procedure(const Data:RawByteString;Time100NS:Int64) of object;
  TMFTOutputInfo=record Flags,Size,Alignment:DWORD;end;
  TMFTOutput=record StreamID:DWORD;Sample:IMFSample;Status:DWORD;Events:IUnknown;end;
  IMFTransform=interface(IUnknown)
    ['{BF94C121-5B05-4E6F-8000-BA598961414D}']
    function GetStreamLimits(out A,B,C,D:DWORD):HRESULT;stdcall;
    function GetStreamCount(out A,B:DWORD):HRESULT;stdcall;
    function GetStreamIDs(A:DWORD;B:PDWORD;C:DWORD;D:PDWORD):HRESULT;stdcall;
    function GetInputStreamInfo(ID:DWORD;Info:Pointer):HRESULT;stdcall;
    function GetOutputStreamInfo(ID:DWORD;out Info:TMFTOutputInfo):HRESULT;stdcall;
    function GetAttributes(out A:IMFAttributes):HRESULT;stdcall;
    function GetInputStreamAttributes(ID:DWORD;out A:IMFAttributes):HRESULT;stdcall;
    function GetOutputStreamAttributes(ID:DWORD;out A:IMFAttributes):HRESULT;stdcall;
    function DeleteInputStream(ID:DWORD):HRESULT;stdcall;
    function AddInputStreams(Count:DWORD;IDs:PDWORD):HRESULT;stdcall;
    function GetInputAvailableType(ID,Index:DWORD;out T:IMFMediaType):HRESULT;stdcall;
    function GetOutputAvailableType(ID,Index:DWORD;out T:IMFMediaType):HRESULT;stdcall;
    function SetInputType(ID:DWORD;T:IMFMediaType;Flags:DWORD):HRESULT;stdcall;
    function SetOutputType(ID:DWORD;T:IMFMediaType;Flags:DWORD):HRESULT;stdcall;
    function GetInputCurrentType(ID:DWORD;out T:IMFMediaType):HRESULT;stdcall;
    function GetOutputCurrentType(ID:DWORD;out T:IMFMediaType):HRESULT;stdcall;
    function GetInputStatus(ID:DWORD;out Flags:DWORD):HRESULT;stdcall;
    function GetOutputStatus(out Flags:DWORD):HRESULT;stdcall;
    function SetOutputBounds(Lower,Upper:Int64):HRESULT;stdcall;
    function ProcessEvent(ID:DWORD;Event:Pointer):HRESULT;stdcall;
    function ProcessMessage(MessageType:DWORD;Param:PtrUInt):HRESULT;stdcall;
    function ProcessInput(ID:DWORD;Sample:IMFSample;Flags:DWORD):HRESULT;stdcall;
    function ProcessOutput(Flags,Count:DWORD;var Output:TMFTOutput;out Status:DWORD):HRESULT;stdcall;
  end;
  TNativeH264Encoder=class
  private
    FTransform:IMFTransform;FWidth,FHeight,FFPS:Integer;FFrames:QWord;FOutputInfo:TMFTOutputInfo;
    FOnPacket:TH264PacketEvent;FHeader:RawByteString;
    procedure Drain;
    procedure ReadHeader;
  public
    constructor Create(Width,Height,FPS,Bitrate:Integer;Handler:TH264PacketEvent);
    destructor Destroy;override;
    procedure EncodeNV12(Data:Pointer;Bytes:DWORD;Time100NS:Int64);
    property Header:RawByteString read FHeader;
  end;
procedure BGRAtoNV12(Source,Dest:Pointer;Width,Height:Integer);
implementation
uses Math,VideoTiming;
type
  ICodecAPI=interface(IUnknown)
    ['{901DB4C7-31CE-41A2-85DC-8FA0BF41B8DA}']
    function IsSupported(const Key:TGUID):HRESULT;stdcall;
    function IsModifiable(const Key:TGUID):HRESULT;stdcall;
    function GetParameterRange(const Key:TGUID;A,B,C:Pointer):HRESULT;stdcall;
    function GetParameterValues(const Key:TGUID;A:Pointer;B:PDWORD):HRESULT;stdcall;
    function GetDefaultValue(const Key:TGUID;A:Pointer):HRESULT;stdcall;
    function GetValue(const Key:TGUID;A:Pointer):HRESULT;stdcall;
    function SetValue(const Key:TGUID;A:Pointer):HRESULT;stdcall;
  end;
const
  EncoderCLSID:TGUID='{6CA50344-051A-4DED-9779-A43305165E35}';
  LowLatency:TGUID='{9C27891A-ED7A-40E1-88E8-B22727A024EE}';
  Profile:TGUID='{AD76A80B-2D5C-4E0B-B375-64E520137036}';
  SequenceHeader:TGUID='{3C036DE7-3AD0-4C9E-9216-EE6D6AC21CB3}';
  GOPSize:TGUID='{95F31B26-95A4-41AA-9303-246A7FC6EEF1}';
  BFrames:TGUID='{8D390AAC-DC5C-4200-B57F-814D04BABAB2}';
  NeedInput=DWORD($C00D6D72);StreamChange=DWORD($C00D6D61);
constructor TNativeH264Encoder.Create(Width,Height,FPS,Bitrate:Integer;Handler:TH264PacketEvent);
var InputType,OutputType:IMFMediaType;A:IMFAttributes;Codec:ICodecAPI;
  procedure SetVideo(T:IMFMediaType;const Subtype:TGUID);
  begin
    MFCheck(T.SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Video),Tr('设置直播媒体类型'));
    MFCheck(T.SetGUID(MF_MT_SUBTYPE,Subtype),Tr('设置直播编码格式'));
    MFCheck(T.SetUINT64(MF_MT_FRAME_SIZE,MFPack(Width,Height)),Tr('设置直播尺寸'));
    MFCheck(T.SetUINT64(MF_MT_FRAME_RATE,MFPack(FPS,1)),Tr('设置直播帧率'));
    MFCheck(T.SetUINT64(MF_MT_PIXEL_ASPECT_RATIO,MFPack(1,1)),Tr('设置直播像素比例'));
    MFCheck(T.SetUINT32(MF_MT_INTERLACE_MODE,2),Tr('设置直播逐行扫描'));
  end;
  procedure CodecUInt(const Key:TGUID;Value:DWORD);
  var V:TVariantArg;
  begin FillChar(V,SizeOf(V),0);V.vt:=VT_UI4;V.ulVal:=Value;MFCheck(Codec.SetValue(Key,@V),Tr('配置 Windows H.264 编码器'));end;
begin
  inherited Create;FWidth:=Width;FHeight:=Height;FFPS:=FPS;FOnPacket:=Handler;
  if(FPS<1)or(FPS>MaxVideoFPS)then raise EConvertError.Create(Tr('请检查帧率设置。'));
  MFCheck(CoCreateInstance(EncoderCLSID,nil,CLSCTX_INPROC_SERVER,IMFTransform,FTransform),Tr('创建 Windows H.264 编码器'));
  if FTransform.GetAttributes(A)>=0 then A.SetUINT32(LowLatency,1);
  MFCheck(FTransform.QueryInterface(ICodecAPI,Codec),Tr('获取编码配置'));CodecUInt(GOPSize,FPS*2);CodecUInt(BFrames,0);
  MFCheck(MFCreateMediaType(OutputType),Tr('创建 H.264 输出类型'));SetVideo(OutputType,MFVideoFormat_H264);
  MFCheck(OutputType.SetUINT32(MF_MT_AVG_BITRATE,Bitrate),Tr('设置直播码率'));MFCheck(OutputType.SetUINT32(Profile,66),Tr('设置浏览器兼容编码'));
  MFCheck(FTransform.SetOutputType(0,OutputType,0),
    Format('%s (%dx%d, %d FPS). %s',[Tr('无法配置 Windows H.264 编码器'),Width,Height,FPS,
      Tr('当前编码器可能不支持此组合，请降低帧率或缩小区域。')]));
  MFCheck(MFCreateMediaType(InputType),Tr('创建 NV12 输入类型'));SetVideo(InputType,MFVideoFormat_NV12);
  MFCheck(FTransform.SetInputType(0,InputType,0),Tr('设置 NV12 输入'));
  MFCheck(FTransform.GetOutputStreamInfo(0,FOutputInfo),Tr('获取编码缓冲区'));
  MFCheck(FTransform.ProcessMessage($10000000,0),Tr('准备 H.264 编码'));
  MFCheck(FTransform.ProcessMessage($10000003,0),Tr('开始 H.264 编码'));ReadHeader;
end;
destructor TNativeH264Encoder.Destroy;
begin if FTransform<>nil then FTransform.ProcessMessage($10000001,0);FTransform:=nil;inherited;end;
procedure TNativeH264Encoder.ReadHeader;
var T:IMFMediaType;N:DWORD;
begin
  FHeader:='';if FTransform.GetOutputCurrentType(0,T)<0 then Exit;
  if(T.GetBlobSize(SequenceHeader,N)<0)or(N=0)then Exit;SetLength(FHeader,N);MFCheck(T.GetBlob(SequenceHeader,@FHeader[1],N,nil),Tr('读取编码头'));
end;
procedure TNativeH264Encoder.Drain;
var O:TMFTOutput;B:IMFMediaBuffer;Status,N:DWORD;HR:HRESULT;P:Pointer;Data:RawByteString;Time:Int64;T:IMFMediaType;
begin
  repeat
    O.StreamID:=0;O.Status:=0;O.Events:=nil;O.Sample:=nil;B:=nil;
    if(FOutputInfo.Flags and $100)=0 then begin
      MFCheck(MFCreateSample(O.Sample),Tr('创建编码输出样本'));MFCheck(MFCreateMemoryBuffer(Max(FOutputInfo.Size,DWORD(FWidth*FHeight*2)),B),Tr('创建编码输出缓冲'));MFCheck(O.Sample.AddBuffer(B),Tr('绑定编码输出缓冲'));
    end;
    HR:=FTransform.ProcessOutput(0,1,O,Status);O.Events:=nil;
    if DWORD(HR)=NeedInput then Exit;
    if DWORD(HR)=StreamChange then begin MFCheck(FTransform.GetOutputAvailableType(0,0,T),Tr('更新直播编码类型'));MFCheck(FTransform.SetOutputType(0,T,0),Tr('更新直播编码格式'));MFCheck(FTransform.GetOutputStreamInfo(0,FOutputInfo),Tr('更新编码缓冲区'));ReadHeader;Continue;end;
    MFCheck(HR,Tr('获取 H.264 视频帧'));
    if O.Sample<>nil then begin
      MFCheck(O.Sample.ConvertToContiguousBuffer(B),Tr('读取 H.264 视频帧'));MFCheck(B.Lock(P,nil,@N),Tr('访问 H.264 视频帧'));try SetString(Data,PAnsiChar(P),N);finally B.Unlock;end;
      Time:=0;O.Sample.GetSampleTime(Time);if(Data<>'')and Assigned(FOnPacket)then FOnPacket(Data,Time);
    end;
  until False;
end;
procedure TNativeH264Encoder.EncodeNV12(Data:Pointer;Bytes:DWORD;Time100NS:Int64);
var S:IMFSample;B:IMFMediaBuffer;P:Pointer;
begin
  MFCheck(MFCreateSample(S),Tr('创建原始视频帧'));MFCheck(MFCreateMemoryBuffer(Bytes,B),Tr('创建原始视频缓冲'));MFCheck(B.Lock(P,nil,nil),Tr('访问原始视频缓冲'));try Move(Data^,P^,Bytes);finally B.Unlock;end;
  MFCheck(B.SetCurrentLength(Bytes),Tr('设置原始视频长度'));MFCheck(S.AddBuffer(B),Tr('绑定原始视频缓冲'));MFCheck(S.SetSampleTime(Time100NS),Tr('设置直播时间戳'));MFCheck(S.SetSampleDuration(VideoFrameDuration(FFrames,FFPS)),Tr('设置直播帧时长'));MFCheck(FTransform.ProcessInput(0,S,0),Tr('编码直播视频'));Inc(FFrames);Drain;
end;
procedure BGRAtoNV12(Source,Dest:Pointer;Width,Height:Integer);
type TBGRA=packed record B,G,R,A:Byte;end;PBGRA=^TBGRA;
var X,Y,DX,DY,R,G,B,Index:Integer;S:PBGRA;D,UV:PByte;
begin
  D:=Dest;UV:=PByte(Dest)+Width*Height;
  for Y:=0 to Height-1 do for X:=0 to Width-1 do begin S:=PBGRA(PByte(Source)+(Y*Width+X)*4);D^:=EnsureRange(((66*S^.R+129*S^.G+25*S^.B+128)shr 8)+16,0,255);Inc(D);end;
  for Y:=0 to Height div 2-1 do for X:=0 to Width div 2-1 do begin R:=0;G:=0;B:=0;
    for DY:=0 to 1 do for DX:=0 to 1 do begin S:=PBGRA(PByte(Source)+((Y*2+DY)*Width+X*2+DX)*4);Inc(R,S^.R);Inc(G,S^.G);Inc(B,S^.B);end;
    R:=R div 4;G:=G div 4;B:=B div 4;UV^:=EnsureRange(((-38*R-74*G+112*B+128)div 256)+128,0,255);Inc(UV);UV^:=EnsureRange(((112*R-94*G-18*B+128)div 256)+128,0,255);Inc(UV);
  end;
end;
end.
