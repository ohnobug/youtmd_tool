unit VideoGIF;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,SyncObjs,NativeVideoReader;
type
 TVideoGIFOptions=record StartMS,EndMS:Int64;Width,Height,FPS,Colors:Integer;Dither,Loop:Boolean;end;
 TVideoGIFState=(gsIdle,gsRunning,gsSucceeded,gsCancelled,gsFailed);
 TVideoGIFStatus=record State:TVideoGIFState;Progress:Integer;FramesDone,FramesTotal:Int64;Finished:Boolean;Error,OutputPath:string;end;
 TVideoGIFJob=class(TThread)
 private
  FGuard:TCriticalSection;FSource,FDestination:string;FOptions:TVideoGIFOptions;FStatus:TVideoGIFStatus;
  function IsCancelled:Boolean;
 protected procedure Execute;override;
 public
  constructor Create(const Source,Destination:string;const Options:TVideoGIFOptions);
  destructor Destroy;override;
  procedure Cancel;
  procedure Snapshot(out Status:TVideoGIFStatus);
 end;
function RenderGIFPreview(const Frame:TNativeVideoFrame;const Options:TVideoGIFOptions;out Preview:TNativeVideoFrame;Cancel:TVideoCancelEvent=nil):Boolean;
function ValidateVideoGIFOptions(const Info:TNativeVideoInfo;const Options:TVideoGIFOptions;out Error:string):Boolean;
implementation
uses Windows,ActiveX,Math,NativeWIC,WinMediaFoundation,AppLanguage,NativeErrors;
type TPaletteColors=array[0..255]of DWORD;
procedure CheckDimensions(Width,Height,Colors:Integer);
begin
 if(Width<1)or(Height<1)or(Width>4096)or(Height>4096)or(Int64(Width)*Height>16*1024*1024)then raise Exception.Create(Tr('GIF 尺寸超出安全处理范围。'));
 if(Colors<>64)and(Colors<>128)and(Colors<>256)then raise Exception.Create(Tr('GIF 颜色数必须为 64、128 或 256。'));
end;
function ValidateVideoGIFOptions(const Info:TNativeVideoInfo;const Options:TVideoGIFOptions;out Error:string):Boolean;
begin
 Result:=False;Error:='';
 try
  CheckDimensions(Options.Width,Options.Height,Options.Colors);
  if(Options.FPS<1)or(Options.FPS>50)then raise Exception.Create(Tr('GIF 帧率必须为 1 到 50。'));
  if(Options.StartMS<0)or(Options.EndMS>Info.DurationMS)or(Options.EndMS<=Options.StartMS)or(Options.EndMS-Options.StartMS<20)then raise Exception.Create(Tr('请选择有效的视频时段，长度至少为 20 毫秒。'));
  if((Options.EndMS-Options.StartMS)*Int64(Options.FPS)div 1000)>1000000 then raise Exception.Create(Tr('转换帧数过多，请缩短时段或降低帧率。'));
  Result:=True;
 except on E:Exception do Error:=E.Message;end;
end;
procedure Quantize(const Factory:IWICImagingFactory;const Frame:TNativeVideoFrame;const Options:TVideoGIFOptions;
 out Indexed:TBytes;out Colors:TPaletteColors;out Count:UINT;Cancel:TVideoCancelEvent);
var Bitmap,Source:IWICBitmapSource;Scaler:IWICBitmapScaler;Palette:IWICPalette;Converter:IWICFormatConverter;Dither:Integer;
begin
 CheckVideoCancelled(Cancel);CheckDimensions(Options.Width,Options.Height,Options.Colors);
 if(Frame.Width<1)or(Frame.Height<1)or(Frame.Width>16384)or(Frame.Height>16384)or
  (Int64(Frame.Width)*Frame.Height>MaxNativeVideoPixels)or(Frame.Stride<Frame.Width*4)or
  (Int64(Frame.Stride)*Frame.Height>Length(Frame.Pixels))then raise Exception.Create(Tr('预览视频像素无效。'));
 MFCheck(Factory.CreateBitmapFromMemory(Frame.Width,Frame.Height,WICPixelBGRA,Frame.Stride,Length(Frame.Pixels),@Frame.Pixels[0],Bitmap),Tr('读取 GIF 源画面'));Source:=Bitmap;
 if(Frame.Width<>Options.Width)or(Frame.Height<>Options.Height)then begin
  MFCheck(Factory.CreateBitmapScaler(Scaler),Tr('创建 GIF 缩放器'));
  MFCheck(Scaler.Initialize(Bitmap,Options.Width,Options.Height,3),Tr('缩放 GIF 画面'));Source:=Scaler;
 end;
 CheckVideoCancelled(Cancel);MFCheck(Factory.CreatePalette(Palette),Tr('创建 GIF 色盘'));
 MFCheck(Palette.InitializeFromBitmap(Source,Options.Colors,False),Tr('计算 GIF 优化色盘'));
 CheckVideoCancelled(Cancel);MFCheck(Palette.GetColors(256,@Colors[0],Count),Tr('读取 GIF 色盘'));
 if(Count<1)or(Count>256)then raise Exception.Create(Tr('GIF 色盘无效。'));
 MFCheck(Factory.CreateFormatConverter(Converter),Tr('创建 GIF 颜色转换器'));Dither:=0;if Options.Dither then Dither:=8;
 MFCheck(Converter.Initialize(Source,WICPixelIndexed,Dither,Palette,0.0,0),Tr('量化 GIF 颜色'));
 SetLength(Indexed,Options.Width*Options.Height);MFCheck(Converter.CopyPixels(nil,Options.Width,Length(Indexed),@Indexed[0]),Tr('读取 GIF 索引像素'));CheckVideoCancelled(Cancel);
end;
function RenderGIFPreview(const Frame:TNativeVideoFrame;const Options:TVideoGIFOptions;out Preview:TNativeVideoFrame;Cancel:TVideoCancelEvent):Boolean;
var Factory:IWICImagingFactory;Indexed:TBytes;Colors:TPaletteColors;Count:UINT;I:Integer;HR:HRESULT;COMActive:Boolean;C:DWORD;
begin
 Preview:=Default(TNativeVideoFrame);CheckVideoCancelled(Cancel);HR:=CoInitializeEx(nil,COINIT_MULTITHREADED);COMActive:=HR>=0;
 if not COMActive and(DWORD(HR)<>$80010106)then MFCheck(HR,Tr('初始化 GIF 预览'));
 try
  Factory:=CreateWICFactory;Quantize(Factory,Frame,Options,Indexed,Colors,Count,Cancel);
  Preview.Width:=Options.Width;Preview.Height:=Options.Height;Preview.Stride:=Preview.Width*4;Preview.Time100NS:=Frame.Time100NS;SetLength(Preview.Pixels,Length(Indexed)*4);
  for I:=0 to High(Indexed)do begin
   if(I and $FFFF)=0 then CheckVideoCancelled(Cancel);if Indexed[I]>=Count then raise Exception.Create(Tr('GIF 色盘索引无效。'));
   C:=Colors[Indexed[I]]or $FF000000;Move(C,Preview.Pixels[I*4],4);
  end;Result:=True;
 finally Factory:=nil;if COMActive then CoUninitialize;end;
end;
procedure MetadataUInt(const Writer:IWICMetadataQueryWriter;Name:PWideChar;Kind:Word;Value:UINT);
var V:TPropVariant;
begin FillChar(V,SizeOf(V),0);V.vt:=Kind;if Kind=VT_UI2 then V.uiVal:=Value else V.bVal:=Value;MFCheck(Writer.SetMetadataByName(Name,@V),Tr('设置 GIF 帧时序'));end;
procedure MetadataBytes(const Writer:IWICMetadataQueryWriter;Name:PWideChar;Data:Pointer;Count:UINT);
var V:TPropVariant;
begin FillChar(V,SizeOf(V),0);V.vt:=VT_VECTOR or VT_UI1;V.caub.cElems:=Count;V.caub.pElems:=Data;MFCheck(Writer.SetMetadataByName(Name,@V),Tr('设置 GIF 循环播放'));end;
constructor TVideoGIFJob.Create(const Source,Destination:string;const Options:TVideoGIFOptions);
begin inherited Create(True);FreeOnTerminate:=False;FGuard:=SyncObjs.TCriticalSection.Create;FSource:=Source;FDestination:=Destination;FOptions:=Options;end;
destructor TVideoGIFJob.Destroy;
begin Cancel;if Suspended then Start;WaitFor;FGuard.Free;inherited;end;
procedure TVideoGIFJob.Cancel;begin Terminate;end;
function TVideoGIFJob.IsCancelled:Boolean;begin Result:=Terminated;end;
procedure TVideoGIFJob.Snapshot(out Status:TVideoGIFStatus);
begin
 FGuard.Acquire;
 try
  // FPC deliberately skips Execute when a suspended thread was terminated
  // before Start. Publish cancellation after that native thread has exited.
  if Finished and Terminated and not FStatus.Finished then begin FStatus.State:=gsCancelled;FStatus.Finished:=True;end;
  Status:=FStatus;
 finally FGuard.Release;end;
end;
procedure TVideoGIFJob.Execute;
var Reader:TNativeVideoReader;Factory:IWICImagingFactory;Encoder:IWICBitmapEncoder;FrameEncoder:IWICBitmapFrameEncode;
 Metadata:IWICMetadataQueryWriter;Palette:IWICPalette;Stream:IStream;FileStream:THandleStream;FileHandle:THandle;
 Frame:TNativeVideoFrame;Indexed:TBytes;Colors:TPaletteColors;Count:UINT;Format:TGUID;
 Error,Partial:string;G:TGUID;I,Total,TotalCS,Delay,Target: Int64;LoopData:array[0..3]of Byte;
 Published,OwnPartial:Boolean;FinalState:TVideoGIFState;FinalError:string;Attributes:DWORD;
begin
 Reader:=nil;FileStream:=nil;FileHandle:=INVALID_HANDLE_VALUE;Published:=False;OwnPartial:=False;FinalState:=gsFailed;Partial:='';FinalError:='';
 FGuard.Acquire;try FStatus.State:=gsRunning;finally FGuard.Release;end;
 try
  try
   CheckVideoCancelled(@IsCancelled);
   if(SameText(ExpandFileName(FSource),ExpandFileName(FDestination)))or not SameText(ExtractFileExt(FDestination),'.gif')then raise Exception.Create(Tr('请选择不同于原视频的 GIF 输出文件。'));
   Attributes:=GetFileAttributesW(PWideChar(UTF8Decode(FDestination)));if Attributes<>INVALID_FILE_ATTRIBUTES then raise Exception.Create(Tr('目标文件已存在，请选择其他文件名。'));
   Reader:=TNativeVideoReader.Create(FSource);if not ValidateVideoGIFOptions(Reader.Info,FOptions,Error)then raise Exception.Create(Error);
   TotalCS:=(FOptions.EndMS-FOptions.StartMS+5)div 10;
   Total:=Max(Int64(1),Min(((FOptions.EndMS-FOptions.StartMS)*FOptions.FPS+500)div 1000,TotalCS div 2));
   FGuard.Acquire;try FStatus.FramesTotal:=Total;finally FGuard.Release;end;
   CreateGUID(G);Partial:=FDestination+'.'+Copy(GUIDToString(G),2,36)+'.part';
   FileHandle:=CreateFileW(PWideChar(UTF8Decode(Partial)),GENERIC_READ or GENERIC_WRITE,0,nil,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,0);
   if FileHandle=INVALID_HANDLE_VALUE then raise Exception.Create(TrFormat('无法创建 GIF 临时文件（错误代码 %d）。',[GetLastError]));
   OwnPartial:=True;
   FileStream:=THandleStream.Create(FileHandle);Stream:=TStreamAdapter.Create(FileStream,soReference);Factory:=CreateWICFactory;
   MFCheck(Factory.CreateEncoder(WICFormatGIF,nil,Encoder),Tr('创建 GIF 编码器'));MFCheck(Encoder.Initialize(Stream,2),Tr('初始化 GIF 输出'));
   if FOptions.Loop then begin
    MFCheck(Encoder.GetMetadataQueryWriter(Metadata),Tr('配置 GIF 循环播放'));
    MetadataBytes(Metadata,'/appext/application',PAnsiChar(AnsiString('NETSCAPE2.0')),11);
    LoopData[0]:=3;LoopData[1]:=1;LoopData[2]:=0;LoopData[3]:=0;MetadataBytes(Metadata,'/appext/data',@LoopData[0],4);Metadata:=nil;
   end;
   for I:=0 to Total-1 do begin
    CheckVideoCancelled(@IsCancelled);Target:=FOptions.StartMS+(I*(FOptions.EndMS-FOptions.StartMS))div Total;
    if not Reader.FrameAt(Target,Frame,@IsCancelled)then raise Exception.Create(Tr('所选时段没有可转换的视频画面。'));
    Quantize(Factory,Frame,FOptions,Indexed,Colors,Count,@IsCancelled);
    MFCheck(Factory.CreatePalette(Palette),Tr('创建 GIF 色盘'));MFCheck(Palette.InitializeCustom(@Colors[0],Count),Tr('设置 GIF 色盘'));
    MFCheck(Encoder.CreateNewFrame(FrameEncoder,nil),Tr('创建 GIF 动画帧'));MFCheck(FrameEncoder.Initialize(nil),Tr('初始化 GIF 动画帧'));
    MFCheck(FrameEncoder.SetSize(FOptions.Width,FOptions.Height),Tr('设置 GIF 尺寸'));Format:=WICPixelIndexed;
    MFCheck(FrameEncoder.SetPixelFormat(Format),Tr('设置 GIF 像素格式'));if not IsEqualGUID(Format,WICPixelIndexed)then raise Exception.Create(Tr('系统 GIF 编码器不支持索引颜色。'));
    MFCheck(FrameEncoder.SetPalette(Palette),Tr('设置 GIF 色盘'));MFCheck(FrameEncoder.GetMetadataQueryWriter(Metadata),Tr('设置 GIF 帧时序'));
    Delay:=((I+1)*TotalCS)div Total-(I*TotalCS)div Total;MetadataUInt(Metadata,'/grctlext/Delay',VT_UI2,Delay);MetadataUInt(Metadata,'/grctlext/Disposal',VT_UI1,1);Metadata:=nil;
    MFCheck(FrameEncoder.WritePixels(FOptions.Height,FOptions.Width,Length(Indexed),@Indexed[0]),Tr('编码 GIF 动画帧'));CheckVideoCancelled(@IsCancelled);
    MFCheck(FrameEncoder.Commit,Tr('保存 GIF 动画帧'));FrameEncoder:=nil;Palette:=nil;
    FGuard.Acquire;try FStatus.FramesDone:=I+1;FStatus.Progress:=Integer(((I+1)*99)div Total);finally FGuard.Release;end;
   end;
   CheckVideoCancelled(@IsCancelled);MFCheck(Encoder.Commit,Tr('完成 GIF 文件'));Encoder:=nil;Stream:=nil;FreeAndNil(FileStream);
   if not FlushFileBuffers(FileHandle)then raise Exception.Create(TrFormat('无法写入 GIF 文件（错误代码 %d）。',[GetLastError]));
   CloseHandle(FileHandle);FileHandle:=INVALID_HANDLE_VALUE;CheckVideoCancelled(@IsCancelled);
   // Same-directory rename without MOVEFILE_REPLACE_EXISTING is the sole
   // publication point. A racing existing destination is never overwritten.
   if not MoveFileExW(PWideChar(UTF8Decode(Partial)),PWideChar(UTF8Decode(FDestination)),$00000008)then raise Exception.Create(TrFormat('无法保存 GIF 文件（错误代码 %d），目标文件可能已存在。',[GetLastError]));
   Published:=True;FinalState:=gsSucceeded;
  except
   on E:EVideoCancelled do FinalState:=gsCancelled;
   on E:Exception do begin FinalError:=NativeExceptionMessage(E);FinalState:=gsFailed;end;
  end;
 finally
  Metadata:=nil;FrameEncoder:=nil;Palette:=nil;Encoder:=nil;Factory:=nil;Stream:=nil;FileStream.Free;
  if FileHandle<>INVALID_HANDLE_VALUE then CloseHandle(FileHandle);
  if OwnPartial and not Published then DeleteFileW(PWideChar(UTF8Decode(Partial)));
  Reader.Free;
  FGuard.Acquire;try FStatus.State:=FinalState;FStatus.Error:=FinalError;FStatus.Finished:=True;if Published then begin FStatus.Progress:=100;FStatus.OutputPath:=FDestination;end;finally FGuard.Release;end;
 end;
end;
end.
