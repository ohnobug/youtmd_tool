unit NativeVideoReader;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses Classes,SysUtils,Windows,WinMediaFoundation;
type
 TVideoCancelEvent=function:Boolean of object;
 EVideoCancelled=class(Exception);
 TNativeVideoInfo=record Width,Height:Integer;DurationMS:Int64;FPSNum,FPSDen:Cardinal;end;
 TNativeVideoFrame=record Width,Height,Stride:Integer;Time100NS:Int64;Pixels:TBytes;end;
 TNativeVideoReader=class
 private
  FReader:IMFSourceReader;FInfo:TNativeVideoInfo;FModule:HMODULE;FStarted,FEOF:Boolean;FThread:DWORD;FStride:LongInt;
  FPrevious,FNext:TNativeVideoFrame;FHavePrevious,FHaveNext:Boolean;
  procedure ReadType;
  procedure CheckThread;
 public
  constructor Create(const Path:string);
  destructor Destroy;override;
  procedure Seek(MS:Int64);
  function ReadFrame(out Frame:TNativeVideoFrame;Cancel:TVideoCancelEvent=nil):Boolean;
  function FrameAt(MS:Int64;out Frame:TNativeVideoFrame;Cancel:TVideoCancelEvent=nil):Boolean;
  property Info:TNativeVideoInfo read FInfo;
 end;
procedure CheckVideoCancelled(Cancel:TVideoCancelEvent);
const MaxNativeVideoPixels=QWord(32)*1024*1024;
implementation
uses ActiveX,AppLanguage;
type
 IMF2DBuffer=interface(IUnknown)
 ['{7DC9D5F9-9ED9-44EC-9BBF-0600BB589FBB}']
  function Lock2D(out Scanline:Pointer;out Pitch:LongInt):HRESULT;stdcall;
  function Unlock2D:HRESULT;stdcall;
 end;
const VideoProcessing:TGUID='{FB394F3D-CCF1-42EE-BBB3-F9B845D5681D}';
procedure ClearVariant(var V:TPropVariant);stdcall;external 'ole32.dll' name 'PropVariantClear';
procedure CheckVideoCancelled(Cancel:TVideoCancelEvent);
begin if Assigned(Cancel)and Cancel()then raise EVideoCancelled.Create(Tr('操作已取消。'));end;
procedure TNativeVideoReader.CheckThread;
begin if GetCurrentThreadID<>FThread then raise Exception.Create(Tr('视频解码器不能跨线程使用。'));end;
constructor TNativeVideoReader.Create(const Path:string);
var OpenReader:function(URL:PWideChar;Attributes:IMFAttributes;out Reader:IMFSourceReader):HRESULT;stdcall;
 A:IMFAttributes;T:IMFMediaType;V:TPropVariant;Attr:DWORD;
begin
 inherited Create;FThread:=GetCurrentThreadID;
 Attr:=GetFileAttributesW(PWideChar(UTF8Decode(Path)));
 if(Attr=INVALID_FILE_ATTRIBUTES)or((Attr and FILE_ATTRIBUTE_DIRECTORY)<>0)then raise Exception.Create(Tr('无法打开视频文件。'));
 MFThreadStartup;FStarted:=True;FModule:=LoadLibraryExW('mfreadwrite.dll',0,$800);
 Pointer(OpenReader):=GetProcAddress(FModule,'MFCreateSourceReaderFromURL');
 if not Assigned(OpenReader)then raise Exception.Create(Tr('系统视频解码组件不可用。'));
 MFCheck(MFCreateAttributes(A,1),Tr('创建视频解码参数'));MFCheck(A.SetUINT32(VideoProcessing,1),Tr('设置视频颜色转换'));
 MFCheck(OpenReader(PWideChar(UTF8Decode(Path)),A,FReader),Tr('打开视频文件'));
 MFCheck(FReader.SetStreamSelection(DWORD($FFFFFFFE),False),Tr('选择视频轨道'));
 MFCheck(FReader.SetStreamSelection(MF_SOURCE_READER_FIRST_VIDEO_STREAM,True),Tr('选择视频轨道'));
 FillChar(V,SizeOf(V),0);
 try MFCheck(FReader.GetPresentationAttribute(MF_SOURCE_READER_MEDIASOURCE,MF_PD_DURATION,@V),Tr('读取视频时长'));if V.vt=VT_UI8 then FInfo.DurationMS:=V.uhVal.QuadPart div 10000;
 finally ClearVariant(V);end;
 MFCheck(MFCreateMediaType(T),Tr('创建视频解码格式'));MFCheck(T.SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Video),Tr('设置视频解码格式'));
 MFCheck(T.SetGUID(MF_MT_SUBTYPE,MFVideoFormat_RGB32),Tr('设置视频解码格式'));
 MFCheck(FReader.SetCurrentMediaType(MF_SOURCE_READER_FIRST_VIDEO_STREAM,nil,T),Tr('配置视频解码器'));ReadType;
 if FInfo.DurationMS<=0 then raise Exception.Create(Tr('无法读取有效的视频时长。'));
end;
destructor TNativeVideoReader.Destroy;
begin
 FReader:=nil;FPrevious.Pixels:=nil;FNext.Pixels:=nil;
 if FModule<>0 then FreeLibrary(FModule);if FStarted then MFThreadShutdown;inherited;
end;
procedure TNativeVideoReader.ReadType;
var T:IMFMediaType;V:QWord;S:DWORD;
begin
 MFCheck(FReader.GetCurrentMediaType(MF_SOURCE_READER_FIRST_VIDEO_STREAM,T),Tr('读取视频解码格式'));
 MFCheck(T.GetUINT64(MF_MT_FRAME_SIZE,V),Tr('读取视频尺寸'));FInfo.Width:=V shr 32;FInfo.Height:=V and $FFFFFFFF;
 if(FInfo.Width<1)or(FInfo.Height<1)or(FInfo.Width>16384)or(FInfo.Height>16384)or(QWord(FInfo.Width)*QWord(FInfo.Height)>MaxNativeVideoPixels)then raise Exception.Create(Tr('视频尺寸超出安全处理范围。'));
 if T.GetUINT64(MF_MT_FRAME_RATE,V)>=0 then begin FInfo.FPSNum:=V shr 32;FInfo.FPSDen:=V and $FFFFFFFF;end;
 if T.GetUINT32(MF_MT_DEFAULT_STRIDE,S)>=0 then FStride:=LongInt(S)else FStride:=FInfo.Width*4;
 if Abs(Int64(FStride))<FInfo.Width*4 then raise Exception.Create(Tr('视频帧行距无效。'));
end;
procedure TNativeVideoReader.Seek(MS:Int64);
var V:TPropVariant;NullGUID:TGUID;
begin
 CheckThread;if(MS<0)or(MS>FInfo.DurationMS)then raise Exception.Create(Tr('视频定位时间无效。'));
 if(MS=FInfo.DurationMS)and(MS>0)then Dec(MS);
 FillChar(V,SizeOf(V),0);FillChar(NullGUID,SizeOf(NullGUID),0);V.vt:=VT_I8;V.hVal.QuadPart:=MS*10000;
 MFCheck(FReader.SetCurrentPosition(NullGUID,@V),Tr('定位视频画面'));FEOF:=False;FHavePrevious:=False;FHaveNext:=False;FPrevious.Pixels:=nil;FNext.Pixels:=nil;
end;
function TNativeVideoReader.ReadFrame(out Frame:TNativeVideoFrame;Cancel:TVideoCancelEvent):Boolean;
var Sample:IMFSample;Buffer:IMFMediaBuffer;Plane:IMF2DBuffer;Flags,Stream,N:DWORD;Time:Int64;Raw,Scan:Pointer;Pitch:LongInt;Y,X:Integer;TwoD:Boolean;
begin
 CheckThread;Frame:=Default(TNativeVideoFrame);Result:=False;if FEOF then Exit;
 repeat
  CheckVideoCancelled(Cancel);Sample:=nil;Flags:=0;MFCheck(FReader.ReadSample(MF_SOURCE_READER_FIRST_VIDEO_STREAM,0,@Stream,@Flags,@Time,@Sample),Tr('解码视频画面'));
  CheckVideoCancelled(Cancel);if(Flags and $20)<>0 then ReadType;
  if(Flags and 2)<>0 then FEOF:=True;
  if Sample<>nil then Break;if FEOF then Exit;
 until False;
 MFCheck(Sample.ConvertToContiguousBuffer(Buffer),Tr('读取视频像素'));TwoD:=(Buffer.QueryInterface(IMF2DBuffer,Plane)>=0);
 if TwoD then MFCheck(Plane.Lock2D(Scan,Pitch),Tr('锁定视频像素'))else begin
  MFCheck(Buffer.Lock(Raw,nil,@N),Tr('锁定视频像素'));Pitch:=FStride;Scan:=Raw;
  if Int64(N)<Abs(Int64(Pitch))*(FInfo.Height-1)+FInfo.Width*4 then begin Buffer.Unlock;raise Exception.Create(Tr('视频像素缓冲区无效。'));end;
  if Pitch<0 then Scan:=PByte(Raw)+Abs(Int64(Pitch))*(FInfo.Height-1);
 end;
 try
  if Abs(Int64(Pitch))<FInfo.Width*4 then raise Exception.Create(Tr('视频帧行距无效。'));
  Frame.Width:=FInfo.Width;Frame.Height:=FInfo.Height;Frame.Stride:=Frame.Width*4;Frame.Time100NS:=Time;SetLength(Frame.Pixels,Frame.Stride*Frame.Height);
  for Y:=0 to Frame.Height-1 do begin
   CheckVideoCancelled(Cancel);Move((PByte(Scan)+PtrInt(Y)*Pitch)^,Frame.Pixels[Y*Frame.Stride],Frame.Stride);
   for X:=0 to Frame.Width-1 do Frame.Pixels[Y*Frame.Stride+X*4+3]:=255;
  end;
 finally if TwoD then Plane.Unlock2D else Buffer.Unlock;end;
 Result:=True;
end;
function TNativeVideoReader.FrameAt(MS:Int64;out Frame:TNativeVideoFrame;Cancel:TVideoCancelEvent):Boolean;
var Target:Int64;
begin
 CheckThread;CheckVideoCancelled(Cancel);Frame:=Default(TNativeVideoFrame);
 if(MS<0)or(MS>FInfo.DurationMS)then raise Exception.Create(Tr('视频定位时间无效。'));Target:=MS*10000;
 // Sequential GIF sampling reuses lookahead, while a large preview scrub
 // seeks to a nearby keyframe rather than decoding minutes of discarded data.
 if not FHavePrevious or(Target<FPrevious.Time100NS)or(Target-FPrevious.Time100NS>50000000)then Seek(MS);
 if not FHavePrevious then begin FHavePrevious:=ReadFrame(FPrevious,Cancel);if not FHavePrevious then Exit(False);end;
 repeat
  if not FHaveNext then FHaveNext:=ReadFrame(FNext,Cancel);
  if not FHaveNext or(FNext.Time100NS>Target)then Break;
  FPrevious:=FNext;FHaveNext:=False;
 until False;
 Frame:=FPrevious;Frame.Pixels:=Copy(FPrevious.Pixels);Result:=True;
end;
end.
