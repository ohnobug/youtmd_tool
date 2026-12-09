unit NativeLivePublisher;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Windows,Types,SyncObjs,NativeH264,NativeRTMP;
type
  TNativeLivePublisher=class(TThread)
  private
    FBounds:TRect;FFPS,FBitrate,FPort:Integer;FPath,FSecret,FError,FErrorLanguage:string;
    FEncoder:TNativeH264Encoder;FPublisher:TNativeRTMP;FSPS,FPPS:RawByteString;
    FGuard:TCriticalSection;FReady:Boolean;
    procedure Packet(const Data:RawByteString;Time100NS:Int64);
    procedure ReadParameters(const Data:RawByteString);
  protected procedure Execute;override;
  public
    constructor Create(const Bounds:TRect;FPS,Quality,Port:Integer;const Path,Secret:string);
    destructor Destroy;override;
    procedure Cancel;
    function ErrorText:string;
    function ErrorLanguage:string;
    function Ready:Boolean;
  end;
function NativeLiveCaptureSource:string;
implementation
uses WinMediaFoundation,Math,VideoTiming,AppLanguage,NativeErrors;
function NativeLiveCaptureSource:string;
begin {$ifdef OWC_SYNTHETIC_CAPTURE}Result:='synthetic';{$else}Result:='desktop';{$endif}end;
constructor TNativeLivePublisher.Create(const Bounds:TRect;FPS,Quality,Port:Integer;const Path,Secret:string);
var Estimate:Int64;
begin
  inherited Create(True);FreeOnTerminate:=False;FBounds:=Bounds;FFPS:=FPS;FPort:=Port;FPath:=Path;FSecret:=Secret;FGuard:=TCriticalSection.Create;
  Estimate:=Int64(Bounds.Right-Bounds.Left)*(Bounds.Bottom-Bounds.Top)*FPS*(20+EnsureRange(Quality,30,95))div 500;
  FBitrate:=Integer(EnsureRange(Estimate,Int64(300000),Int64(20000000)));
end;
destructor TNativeLivePublisher.Destroy;
begin Cancel;WaitFor;FGuard.Free;inherited;end;
procedure TNativeLivePublisher.Cancel;
begin Terminate;FGuard.Acquire;try if FPublisher<>nil then FPublisher.Interrupt;finally FGuard.Release;end;end;
function TNativeLivePublisher.Ready:Boolean;
begin FGuard.Acquire;try Result:=FReady;finally FGuard.Release;end;end;
function TNativeLivePublisher.ErrorText:string;
begin FGuard.Acquire;try Result:=FError;finally FGuard.Release;end;end;
function TNativeLivePublisher.ErrorLanguage:string;
begin FGuard.Acquire;try Result:=FErrorLanguage;finally FGuard.Release;end;end;
procedure TNativeLivePublisher.ReadParameters(const Data:RawByteString);
var A:TNALUnits;I,Kind:Integer;
begin A:=SplitNALs(Data);for I:=0 to High(A)do if A[I]<>''then begin Kind:=Ord(A[I][1])and 31;if Kind=7 then FSPS:=A[I]else if Kind=8 then FPPS:=A[I];end;end;
procedure TNativeLivePublisher.Packet(const Data:RawByteString;Time100NS:Int64);
begin
  if not Ready then begin
    ReadParameters(Data);if(FSPS='')or(FPPS='')then Exit;
    FPublisher.Connect(FSPS,FPPS);FGuard.Acquire;try FReady:=True;finally FGuard.Release;end;
  end;
  if not Terminated then FPublisher.SendAccessUnit(Data,Time100NS);
end;
procedure TNativeLivePublisher.Execute;
var Width,Height,RequestedW,RequestedH:Integer;ScreenDC,MemoryDC:HDC;Bitmap,OldBitmap:HBITMAP;BI:TBitmapInfo;RGB:Pointer;YUV:array of Byte;
  Started,NextFrame,NowTick:QWord;Frame,Time100NS:Int64;CI:TCursorInfo;II:TIconInfo;MFActive,TimerActive:Boolean;
  {$ifdef OWC_SYNTHETIC_CAPTURE}X,Y:Integer;{$endif}
begin
  ScreenDC:=0;MemoryDC:=0;Bitmap:=0;OldBitmap:=0;RGB:=nil;MFActive:=False;TimerActive:=False;
  try
    if(FFPS<1)or(FFPS>MaxVideoFPS)then raise EConvertError.Create(FrameRateRangeError(FFPS,MaxVideoFPS));
    MFThreadStartup;MFActive:=True;RequestedW:=FBounds.Right-FBounds.Left;RequestedH:=FBounds.Bottom-FBounds.Top;Width:=(RequestedW+1)and not 1;Height:=(RequestedH+1)and not 1;
    FEncoder:=TNativeH264Encoder.Create(Width,Height,FFPS,FBitrate,@Packet);ReadParameters(FEncoder.Header);
    FGuard.Acquire;try FPublisher:=TNativeRTMP.Create(FPort,FPath,'publisher',FSecret);finally FGuard.Release;end;
    {$ifndef OWC_SYNTHETIC_CAPTURE}
    FillChar(BI,SizeOf(BI),0);BI.bmiHeader.biSize:=SizeOf(BI.bmiHeader);BI.bmiHeader.biWidth:=Width;BI.bmiHeader.biHeight:=-Height;BI.bmiHeader.biPlanes:=1;BI.bmiHeader.biBitCount:=32;BI.bmiHeader.biCompression:=BI_RGB;
    ScreenDC:=Windows.GetDC(0);if ScreenDC=0 then RaiseLastOSError;
    MemoryDC:=Windows.CreateCompatibleDC(ScreenDC);if MemoryDC=0 then RaiseLastOSError;
    Bitmap:=Windows.CreateDIBSection(ScreenDC,BI,DIB_RGB_COLORS,RGB,0,0);if(Bitmap=0)or(RGB=nil)then RaiseLastOSError;
    OldBitmap:=Windows.SelectObject(MemoryDC,Bitmap);if(OldBitmap=0)or(OldBitmap=HBITMAP(-1))then begin OldBitmap:=0;RaiseLastOSError;end;
    FillChar(RGB^,Width*Height*4,0);SetLength(YUV,Width*Height*3 div 2);
    {$else}
    SetLength(YUV,Width*Height*3 div 2);FillChar(YUV[Width*Height],Width*Height div 2,128);
    {$endif}
    TimerActive:=BeginVideoTimer;Started:=VideoClock100NS;NextFrame:=0;Frame:=0;
    while not Terminated do begin
      NowTick:=VideoClock100NS-Started;if NowTick<NextFrame then begin Sleep(VideoWaitMS(NextFrame-NowTick));Continue;end;
      // Timestamp the actual monotonic capture time. Encoding is one producer
      // shared by every WebRTC viewer, never one encoder per connected browser.
      Time100NS:=Int64(NowTick);
      {$ifdef OWC_SYNTHETIC_CAPTURE}
      for Y:=0 to Height-1 do for X:=0 to Width-1 do YUV[Y*Width+X]:=16+((X div 8+Y div 8+Frame*3)mod 220);
      {$else}
      if not Windows.BitBlt(MemoryDC,0,0,RequestedW,RequestedH,ScreenDC,FBounds.Left,FBounds.Top,SRCCOPY or $40000000)then RaiseLastOSError;
      FillChar(CI,SizeOf(CI),0);CI.cbSize:=SizeOf(CI);
      if GetCursorInfo(CI)and((CI.flags and 1)<>0)and GetIconInfo(CI.hCursor,II)then
      try DrawIconEx(MemoryDC,CI.ptScreenPos.X-FBounds.Left-Integer(II.xHotspot),CI.ptScreenPos.Y-FBounds.Top-Integer(II.yHotspot),CI.hCursor,0,0,0,0,DI_NORMAL);
      finally if II.hbmMask<>0 then DeleteObject(II.hbmMask);if II.hbmColor<>0 then DeleteObject(II.hbmColor);end;
      // GDI may batch BitBlt/DrawIconEx. Finish those writes before the CPU
      // reads the DIB section; BGRX pixels have no other synchronization.
      if not Windows.GdiFlush then RaiseLastOSError;
      BGRAtoNV12(RGB,@YUV[0],Width,Height);
      {$endif}
      FEncoder.EncodeNV12(@YUV[0],Length(YUV),Time100NS);
      Inc(Frame);NextFrame:=VideoNextDeadline(VideoClock100NS-Started,FFPS);
    end;
  except on E:Exception do if not Terminated then begin FGuard.Acquire;try FError:=NativeExceptionMessage(E);FErrorLanguage:=CurrentLanguageCode;finally FGuard.Release;end;end;end;
  if TimerActive then EndVideoTimer;
  FGuard.Acquire;try FreeAndNil(FPublisher);FReady:=False;finally FGuard.Release;end;
  FreeAndNil(FEncoder);if OldBitmap<>0 then SelectObject(MemoryDC,OldBitmap);if Bitmap<>0 then DeleteObject(Bitmap);if MemoryDC<>0 then DeleteDC(MemoryDC);if ScreenDC<>0 then ReleaseDC(0,ScreenDC);if MFActive then MFThreadShutdown;
end;
end.
