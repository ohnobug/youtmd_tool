unit CompositionRenderer;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses AppLanguage, Windows, SysUtils, Types;

type
  // The declarations below follow the Windows SDK 10.0.26100 dcomp.h/dxgi.h
  // ABI. Only the interface prefixes needed by this bitmap presenter are used.
  ICompositionVisual = interface;
  ICompositionSurface = interface;
  ICompositionTarget = interface;

  ICompositionDevice = interface(IUnknown)
    ['{C37EA93A-E7AA-450D-B16F-9746CB0407F3}']
    function Commit: HRESULT; stdcall;
    function WaitForCommitCompletion: HRESULT; stdcall;
    function GetFrameStatistics(Statistics: Pointer): HRESULT; stdcall;
    function CreateTargetForHwnd(Wnd: HWND; Topmost: BOOL;
      out Target: ICompositionTarget): HRESULT; stdcall;
    function CreateVisual(out Visual: ICompositionVisual): HRESULT; stdcall;
    function CreateSurface(Width, Height, PixelFormat, AlphaMode: UINT;
      out Surface: ICompositionSurface): HRESULT; stdcall;
  end;

  ICompositionTarget = interface(IUnknown)
    ['{EACDD04C-117E-4E17-88F4-D1B12B0E3D89}']
    function SetRoot(Visual: ICompositionVisual): HRESULT; stdcall;
  end;

  ICompositionVisual = interface(IUnknown)
    ['{4D93059D-097B-4651-9A60-F0F25116E2F3}']
    function SetOffsetX(Value: Single): HRESULT; stdcall;
    function SetOffsetXAnimation(Animation: IUnknown): HRESULT; stdcall;
    function SetOffsetY(Value: Single): HRESULT; stdcall;
    function SetOffsetYAnimation(Animation: IUnknown): HRESULT; stdcall;
    function SetTransformMatrix(Matrix: Pointer): HRESULT; stdcall;
    function SetTransform(Transform: IUnknown): HRESULT; stdcall;
    function SetTransformParent(Visual: ICompositionVisual): HRESULT; stdcall;
    function SetEffect(Effect: IUnknown): HRESULT; stdcall;
    function SetBitmapInterpolationMode(Mode: UINT): HRESULT; stdcall;
    function SetBorderMode(Mode: UINT): HRESULT; stdcall;
    function SetClipRect(R: Pointer): HRESULT; stdcall;
    function SetClip(Clip: IUnknown): HRESULT; stdcall;
    function SetContent(Content: IUnknown): HRESULT; stdcall;
  end;

  ICompositionSurface = interface(IUnknown)
    ['{BB8A4953-2C99-4F5A-96F5-4819027FA3AC}']
    function BeginDraw(UpdateRect: PRect; const IID: TGUID;
      out UpdateObject; out Offset: TPoint): HRESULT; stdcall;
    function EndDraw: HRESULT; stdcall;
  end;

  IDXGIBitmapSurface = interface(IUnknown)
    ['{4AE63092-6327-4C1B-80AE-BFE12EA32B86}']
    function SetPrivateData(const Name: TGUID; DataSize: UINT; Data: Pointer): HRESULT; stdcall;
    function SetPrivateDataInterface(const Name: TGUID; Data: IUnknown): HRESULT; stdcall;
    function GetPrivateData(const Name: TGUID; var DataSize: UINT; Data: Pointer): HRESULT; stdcall;
    function GetParent(const IID: TGUID; out Parent): HRESULT; stdcall;
    function GetDevice(const IID: TGUID; out Device): HRESULT; stdcall;
    function GetDesc(Desc: Pointer): HRESULT; stdcall;
    function Map(MappedRect: Pointer; Flags: UINT): HRESULT; stdcall;
    function Unmap: HRESULT; stdcall;
    function GetDC(Discard: BOOL; out DC: HDC): HRESULT; stdcall;
    function ReleaseDC(DirtyRect: PRect): HRESULT; stdcall;
  end;

  TCompositionRenderer = class
  private
    F3D, FDXGI: IUnknown;
    FDevice: ICompositionDevice;
    FTarget: ICompositionTarget;
    FVisual: ICompositionVisual;
    FSurface: ICompositionSurface;
    FWidth, FHeight: Integer;
    FAlpha:Boolean;
    FFrames: QWord;
    procedure Require(Code: HRESULT; const Operation: string);
  public
    constructor Create(Wnd: HWND; Width, Height: Integer; Alpha:Boolean=False);
    destructor Destroy; override;
    procedure Present(BitmapDC: HDC);
    procedure PresentAlpha(Pixels:Pointer;Pitch:UINT);
    property Frames: QWord read FFrames;
  end;

implementation
uses AlphaD2D;

var
  Shared3D, SharedDXGI: IUnknown;
  SharedDevice: ICompositionDevice;

const
  IID_DXGIDevice: TGUID = '{54EC77FA-1377-44E6-8C32-88FD5F44C84C}';
  IID_CompDevice: TGUID = '{C37EA93A-E7AA-450D-B16F-9746CB0407F3}';
  IID_Surface1: TGUID = '{4AE63092-6327-4C1B-80AE-BFE12EA32B86}';

function D3D11CreateDevice(Adapter: Pointer; DriverType: UINT;
  Software: HMODULE; Flags: UINT; FeatureLevels: Pointer; FeatureLevelCount,
  SDKVersion: UINT; out Device: IUnknown; FeatureLevel: Pointer;
  ImmediateContext: Pointer): HRESULT; stdcall; external 'd3d11.dll';

function DCompositionCreateDevice(DXGIDevice: IUnknown; const IID: TGUID;
  out Device): HRESULT; stdcall; external 'dcomp.dll';

procedure TCompositionRenderer.Require(Code: HRESULT; const Operation: string);
begin
  if Code < 0 then
    raise Exception.CreateFmt(Tr('%s失败（0x%s）'), [Operation, IntToHex(LongWord(Code), 8)]);
end;

constructor TCompositionRenderer.Create(Wnd: HWND; Width, Height: Integer; Alpha:Boolean);
var Code: HRESULT;
begin
  inherited Create;
  FWidth := Width;
  FHeight := Height;
  FAlpha:=Alpha;
  // All presenters run on the LCL thread. Share one device across widgets;
  // each window still owns an independent target, visual and surface.
  if SharedDevice = nil then
  begin
    Code := D3D11CreateDevice(nil, 1 {hardware}, 0, $20 {BGRA}, nil, 0,
      7, Shared3D, nil, nil);
    if Code < 0 then
      Code := D3D11CreateDevice(nil, 5 {WARP}, 0, $20, nil, 0, 7, Shared3D, nil, nil);
    Require(Code, Tr('创建图形设备'));
    Require(Shared3D.QueryInterface(IID_DXGIDevice, SharedDXGI), Tr('获取 DXGI 设备'));
    Require(DCompositionCreateDevice(SharedDXGI, IID_CompDevice, SharedDevice), Tr('创建桌面合成设备'));
  end;
  F3D := Shared3D; FDXGI := SharedDXGI; FDevice := SharedDevice;
  Require(FDevice.CreateTargetForHwnd(Wnd, True, FTarget), Tr('绑定桌面合成窗口'));
  Require(FDevice.CreateVisual(FVisual), Tr('创建合成画面'));
  // BGRA + IGNORE alpha is the documented GDI-compatible DComp surface format.
  if Alpha then Require(FDevice.CreateSurface(Width, Height, 87, 1, FSurface), Tr('创建透明画布'))
  else Require(FDevice.CreateSurface(Width, Height, 87, 3, FSurface), Tr('创建卡片画布'));
  Require(FVisual.SetContent(FSurface), Tr('设置卡片画面'));
  Require(FTarget.SetRoot(FVisual), Tr('设置合成根节点'));
end;

destructor TCompositionRenderer.Destroy;
begin
  if FTarget <> nil then FTarget.SetRoot(nil);
  if FDevice <> nil then FDevice.Commit;
  FSurface := nil;
  FVisual := nil;
  FTarget := nil;
  FDevice := nil;
  FDXGI := nil;
  F3D := nil;
  inherited Destroy;
end;

procedure TCompositionRenderer.Present(BitmapDC: HDC);
var Surface: IDXGIBitmapSurface; Offset: TPoint; SurfaceDC: HDC;
begin
  if FAlpha then raise Exception.Create('Alpha surface requires premultiplied pixel data');
  Require(FSurface.BeginDraw(nil, IID_Surface1, Surface, Offset), Tr('开始更新卡片画面'));
  try
    Require(Surface.GetDC(False, SurfaceDC), Tr('获取合成画布'));
    try
      if not BitBlt(SurfaceDC, Offset.X, Offset.Y, FWidth, FHeight,
        BitmapDC, 0, 0, SRCCOPY) then RaiseLastOSError;
    finally
      Require(Surface.ReleaseDC(nil), Tr('提交画布像素'));
    end;
  finally
    Surface := nil;
    Require(FSurface.EndDraw, Tr('结束卡片更新'));
  end;
  Require(FDevice.Commit, Tr('提交桌面画面'));
  if FFrames = 0 then
    Require(FDevice.WaitForCommitCompletion, Tr('等待首次桌面画面提交'));
  Inc(FFrames);
end;

procedure TCompositionRenderer.PresentAlpha(Pixels:Pointer;Pitch:UINT);
const IID_Surface:TGUID='{CAFCB56C-6AC3-4889-BF47-9E23BBD260EC}';
var Surface:IUnknown;Offset:TPoint;
begin
  if not FAlpha then raise Exception.Create('Opaque surface cannot present alpha data');
  if(Pixels=nil)or(Pitch<UINT(FWidth*4))then raise Exception.Create('Invalid alpha frame');
  Require(FSurface.BeginDraw(nil,IID_Surface,Surface,Offset),'Begin transparent frame');
  try UploadAlphaSurface(Surface,Pixels,FWidth,FHeight,Pitch,Offset);
  finally Surface:=nil;Require(FSurface.EndDraw,'End transparent frame');end;
  Require(FDevice.Commit,'Commit transparent frame');
  if FFrames=0 then Require(FDevice.WaitForCommitCompletion,'Wait for transparent frame');
  Inc(FFrames);
end;

end.
