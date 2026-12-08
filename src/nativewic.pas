unit NativeWIC;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses Windows,ActiveX;
type
 IWICPalette=interface;IWICBitmapSource=interface;IWICFormatConverter=interface;IWICBitmapScaler=interface;
 IWICBitmapEncoder=interface;IWICBitmapFrameEncode=interface;IWICMetadataQueryReader=interface;IWICMetadataQueryWriter=interface;
 IWICBitmapDecoder=interface;IWICBitmapFrameDecode=interface;
 TWICRect=record X,Y,Width,Height:LongInt;end;
 IWICPalette=interface(IUnknown)
 ['{00000040-A8F2-4877-BA0A-FD2B6645FB94}']
  function InitializePredefined(Kind:Integer;Transparent:BOOL):HRESULT;stdcall;
  function InitializeCustom(Colors:PDWORD;Count:UINT):HRESULT;stdcall;
  function InitializeFromBitmap(Source:IWICBitmapSource;Count:UINT;Transparent:BOOL):HRESULT;stdcall;
  function InitializeFromPalette(Palette:IWICPalette):HRESULT;stdcall;
  function GetType(out Kind:Integer):HRESULT;stdcall;
  function GetColorCount(out Count:UINT):HRESULT;stdcall;
  function GetColors(Capacity:UINT;Colors:PDWORD;out Count:UINT):HRESULT;stdcall;
 end;
 IWICBitmapSource=interface(IUnknown)
 ['{00000120-A8F2-4877-BA0A-FD2B6645FB94}']
  function GetSize(out Width,Height:UINT):HRESULT;stdcall;
  function GetPixelFormat(out Format:TGUID):HRESULT;stdcall;
  function GetResolution(out X,Y:Double):HRESULT;stdcall;
  function CopyPalette(Palette:IWICPalette):HRESULT;stdcall;
  function CopyPixels(Rect:Pointer;Stride,Bytes:UINT;Pixels:Pointer):HRESULT;stdcall;
 end;
 IWICFormatConverter=interface(IWICBitmapSource)
 ['{00000301-A8F2-4877-BA0A-FD2B6645FB94}']
  function Initialize(Source:IWICBitmapSource;const Format:TGUID;Dither:Integer;Palette:IWICPalette;Alpha:Double;Translate:Integer):HRESULT;stdcall;
  function CanConvert(const Source,Dest:TGUID;out Can:BOOL):HRESULT;stdcall;
 end;
 IWICBitmapScaler=interface(IWICBitmapSource)
 ['{00000302-A8F2-4877-BA0A-FD2B6645FB94}']
  function Initialize(Source:IWICBitmapSource;Width,Height:UINT;Interpolation:Integer):HRESULT;stdcall;
 end;
 IWICMetadataQueryReader=interface(IUnknown)
 ['{30989668-E1C9-4597-B395-458EEDB808DF}']
  function GetContainerFormat(out Format:TGUID):HRESULT;stdcall;
  function GetLocation(Capacity:UINT;Location:PWideChar;out Actual:UINT):HRESULT;stdcall;
  function GetMetadataByName(Name:PWideChar;Value:Pointer):HRESULT;stdcall;
  function GetEnumerator(out Enumerator:IEnumString):HRESULT;stdcall;
 end;
 IWICMetadataQueryWriter=interface(IWICMetadataQueryReader)
 ['{A721791A-0DEF-4D06-BD91-2118BF1DB10B}']
  function SetMetadataByName(Name:PWideChar;Value:Pointer):HRESULT;stdcall;
  function RemoveMetadataByName(Name:PWideChar):HRESULT;stdcall;
 end;
 IWICBitmapFrameEncode=interface(IUnknown)
 ['{00000105-A8F2-4877-BA0A-FD2B6645FB94}']
  function Initialize(Options:Pointer):HRESULT;stdcall;
  function SetSize(Width,Height:UINT):HRESULT;stdcall;
  function SetResolution(X,Y:Double):HRESULT;stdcall;
  function SetPixelFormat(var Format:TGUID):HRESULT;stdcall;
  function SetColorContexts(Count:UINT;Contexts:Pointer):HRESULT;stdcall;
  function SetPalette(Palette:IWICPalette):HRESULT;stdcall;
  function SetThumbnail(Source:IWICBitmapSource):HRESULT;stdcall;
  function WritePixels(Lines,Stride,Bytes:UINT;Pixels:Pointer):HRESULT;stdcall;
  function WriteSource(Source:IWICBitmapSource;Rect:Pointer):HRESULT;stdcall;
  function Commit:HRESULT;stdcall;
  function GetMetadataQueryWriter(out Writer:IWICMetadataQueryWriter):HRESULT;stdcall;
 end;
 IWICBitmapEncoder=interface(IUnknown)
 ['{00000103-A8F2-4877-BA0A-FD2B6645FB94}']
  function Initialize(Stream:IStream;Cache:Integer):HRESULT;stdcall;
  function GetContainerFormat(out Format:TGUID):HRESULT;stdcall;
  function GetEncoderInfo(out Info:IUnknown):HRESULT;stdcall;
  function SetColorContexts(Count:UINT;Contexts:Pointer):HRESULT;stdcall;
  function SetPalette(Palette:IWICPalette):HRESULT;stdcall;
  function SetThumbnail(Source:IWICBitmapSource):HRESULT;stdcall;
  function SetPreview(Source:IWICBitmapSource):HRESULT;stdcall;
  function CreateNewFrame(out Frame:IWICBitmapFrameEncode;Options:Pointer):HRESULT;stdcall;
  function Commit:HRESULT;stdcall;
  function GetMetadataQueryWriter(out Writer:IWICMetadataQueryWriter):HRESULT;stdcall;
 end;
 IWICBitmapFrameDecode=interface(IWICBitmapSource)
 ['{3B16811B-6A43-4EC9-A813-3D930C13B940}']
  function GetMetadataQueryReader(out Reader:IWICMetadataQueryReader):HRESULT;stdcall;
 end;
 IWICBitmapDecoder=interface(IUnknown)
 ['{9EDDE9E7-8DEE-47EA-99DF-E6FAF2ED44BF}']
  function QueryCapability(Stream:IStream;out Cap:DWORD):HRESULT;stdcall;
  function Initialize(Stream:IStream;Options:Integer):HRESULT;stdcall;
  function GetContainerFormat(out Format:TGUID):HRESULT;stdcall;
  function GetDecoderInfo(out Info:IUnknown):HRESULT;stdcall;
  function CopyPalette(Palette:IWICPalette):HRESULT;stdcall;
  function GetMetadataQueryReader(out Reader:IWICMetadataQueryReader):HRESULT;stdcall;
  function GetPreview(out Source:IWICBitmapSource):HRESULT;stdcall;
  function GetColorContexts(Count:UINT;Contexts:Pointer;out Actual:UINT):HRESULT;stdcall;
  function GetThumbnail(out Source:IWICBitmapSource):HRESULT;stdcall;
  function GetFrameCount(out Count:UINT):HRESULT;stdcall;
  function GetFrame(Index:UINT;out Frame:IWICBitmapFrameDecode):HRESULT;stdcall;
 end;
 IWICImagingFactory=interface(IUnknown)
 ['{EC5EC8A9-C395-4314-9C77-54D7A935FF70}']
  function CreateDecoderFromFilename(Name:PWideChar;Vendor:Pointer;Access:DWORD;Options:Integer;out Decoder:IWICBitmapDecoder):HRESULT;stdcall;
  function CreateDecoderFromStream(Stream:IStream;Vendor:Pointer;Options:Integer;out Decoder:IWICBitmapDecoder):HRESULT;stdcall;
  function CreateDecoderFromFileHandle(Handle:PtrUInt;Vendor:Pointer;Options:Integer;out Decoder:IWICBitmapDecoder):HRESULT;stdcall;
  function CreateComponentInfo(const CLSID:TGUID;out Info:IUnknown):HRESULT;stdcall;
  function CreateDecoder(const Format:TGUID;Vendor:Pointer;out Decoder:IWICBitmapDecoder):HRESULT;stdcall;
  function CreateEncoder(const Format:TGUID;Vendor:Pointer;out Encoder:IWICBitmapEncoder):HRESULT;stdcall;
  function CreatePalette(out Palette:IWICPalette):HRESULT;stdcall;
  function CreateFormatConverter(out Converter:IWICFormatConverter):HRESULT;stdcall;
  function CreateBitmapScaler(out Scaler:IWICBitmapScaler):HRESULT;stdcall;
  function CreateBitmapClipper(out Clipper:IUnknown):HRESULT;stdcall;
  function CreateBitmapFlipRotator(out Rotator:IUnknown):HRESULT;stdcall;
  function CreateStream(out Stream:IStream):HRESULT;stdcall;
  function CreateColorContext(out Context:IUnknown):HRESULT;stdcall;
  function CreateColorTransformer(out Transform:IUnknown):HRESULT;stdcall;
  function CreateBitmap(Width,Height:UINT;const Format:TGUID;Cache:Integer;out Bitmap:IWICBitmapSource):HRESULT;stdcall;
  function CreateBitmapFromSource(Source:IWICBitmapSource;Cache:Integer;out Bitmap:IWICBitmapSource):HRESULT;stdcall;
  function CreateBitmapFromSourceRect(Source:IWICBitmapSource;X,Y,W,H:UINT;out Bitmap:IWICBitmapSource):HRESULT;stdcall;
  function CreateBitmapFromMemory(Width,Height:UINT;const Format:TGUID;Stride,Bytes:UINT;Pixels:Pointer;out Bitmap:IWICBitmapSource):HRESULT;stdcall;
 end;
const
 CLSID_WICFactory:TGUID='{CACAF262-9370-4615-A13B-9F5539DA4C0A}';
 WICFormatGIF:TGUID='{1F8A5601-7D4D-4CBD-9C82-1BC8D4EEB9A5}';
 WICPixelBGRA:TGUID='{6FDDC324-4E03-4BFE-B185-3D77768DC90F}';
 WICPixelIndexed:TGUID='{6FDDC324-4E03-4BFE-B185-3D77768DC904}';
function CreateWICFactory:IWICImagingFactory;
implementation
uses WinMediaFoundation,AppLanguage;
function CreateWICFactory:IWICImagingFactory;
begin Result:=nil;MFCheck(CoCreateInstance(CLSID_WICFactory,nil,CLSCTX_INPROC_SERVER,IWICImagingFactory,Result),Tr('创建系统 GIF 编码器'));end;
end.
