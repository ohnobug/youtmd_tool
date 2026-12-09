unit ScreenRecorder;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses AppLanguage, Classes, SysUtils, Types, Windows, SyncObjs, ToolsConfig;

type
  TRecordingState = (rsIdle, rsRecording, rsPausing, rsPaused, rsStopping, rsFinishing, rsError);

  TRecordingWorker = class(TThread)
  private
    FGuard:TCriticalSection;
    FState:TRecordingState;
    FError,FPath:string;
    FBounds:TRect;
    FCaptureWidth,FCaptureHeight:Integer;
    FFPS:Integer;
    FCursor:Boolean;
    FAudioSource:TRecordingAudioSource;
    FPaused,FStop:LongInt;
    FElapsed:QWord;
    procedure Update(State:TRecordingState;Elapsed:QWord;const ErrorText:string='');
  protected
    procedure Execute;override;
  public
    constructor Create(const Path:string;const Bounds:TRect;const Config:TDesktopToolsConfig);
    destructor Destroy;override;
    procedure Pause(Value:Boolean);
    procedure Stop;
    procedure Snapshot(out State:TRecordingState;out Elapsed:QWord;out ErrorText:string);
    function UpdateOrigin(X,Y:Integer):Boolean;
    function CaptureBounds:TRect;
  end;

  TScreenRecorder = class
  private
    FWorker:TRecordingWorker;
    FState:TRecordingState;
    FOutput,FError:string;
    FElapsed:QWord;
  public
    constructor Create;
    destructor Destroy;override;
    procedure Start(const Bounds:TRect;const Config:TDesktopToolsConfig);
    procedure TogglePause;
    procedure Stop;
    procedure Poll;
    function ElapsedMS:QWord;
    function Active:Boolean;
    function UpdateOrigin(X,Y:Integer):Boolean;
    function CaptureBounds:TRect;
    property State:TRecordingState read FState;
    property OutputFile:string read FOutput;
    property ErrorText:string read FError;
  end;

function NewSessionDirectory(const Prefix:string):string;
function RecorderCaptureSource:string;

implementation

uses Math,AppConfig,WinMediaFoundation,VideoTiming,NativeErrors,RecordingAudio;

function GetNativeCursorInfo(var Info:TCursorInfo):BOOL;stdcall;external 'user32.dll' name 'GetCursorInfo';
function RecorderCaptureSource:string;
begin {$ifdef OWC_SYNTHETIC_CAPTURE}Result:='synthetic';{$else}Result:='desktop';{$endif}end;

function NewSessionDirectory(const Prefix:string):string;
var G:TGUID;
begin
  CreateGUID(G);
  Result:=ExtractFilePath(ConfigFileName)+'Sessions\'+Prefix+'-'+GUIDToString(G);
  if not ForceDirectories(Result)then raise Exception.Create(Tr('无法创建临时工作目录。'));
end;

constructor TRecordingWorker.Create(const Path:string;const Bounds:TRect;const Config:TDesktopToolsConfig);
begin
  inherited Create(True);FreeOnTerminate:=False;FGuard:=TCriticalSection.Create;
  FPath:=Path;FBounds:=Bounds;FFPS:=Config.RecordFPS;FCursor:=Config.RecordCursor;FAudioSource:=Config.RecordAudio;FState:=rsRecording;
  FCaptureWidth:=Bounds.Right-Bounds.Left;FCaptureHeight:=Bounds.Bottom-Bounds.Top;
end;

destructor TRecordingWorker.Destroy;
begin FGuard.Free;inherited;end;

procedure TRecordingWorker.Update(State:TRecordingState;Elapsed:QWord;const ErrorText:string);
begin
  FGuard.Acquire;
  try FState:=State;FElapsed:=Elapsed;FError:=ErrorText;finally FGuard.Release;end;
end;

procedure TRecordingWorker.Snapshot(out State:TRecordingState;out Elapsed:QWord;out ErrorText:string);
begin
  FGuard.Acquire;
  try State:=FState;Elapsed:=FElapsed;ErrorText:=FError;finally FGuard.Release;end;
end;

procedure TRecordingWorker.Pause(Value:Boolean);
begin InterlockedExchange(FPaused,Ord(Value));end;
procedure TRecordingWorker.Stop;
begin InterlockedExchange(FStop,1);end;
function TRecordingWorker.UpdateOrigin(X,Y:Integer):Boolean;
begin
  FGuard.Acquire;
  try
    Result:=(FState in[rsRecording,rsPaused])and(InterlockedCompareExchange(FStop,0,0)=0);
    if Result then FBounds:=Types.Rect(X,Y,X+FCaptureWidth,Y+FCaptureHeight);
  finally FGuard.Release;end;
end;
function TRecordingWorker.CaptureBounds:TRect;
begin FGuard.Acquire;try Result:=FBounds;finally FGuard.Release;end;end;

procedure TRecordingWorker.Execute;
var Writer:TMFVideoWriter;Audio:TRecordingAudio;DC,MemoryDC:HDC;Bitmap,Previous:HBITMAP;Info:TBitmapInfo;Pixels:Pointer;
    Width,Height,CaptureWidth,CaptureHeight,Bytes:Integer;StartedAt,PauseAt,PausedTotal,Elapsed,NextFrame,Elapsed100NS,Frames:QWord;
    WasPaused,Initialized,HasFrame,TimerActive:Boolean;CI:TCursorInfo;II:TIconInfo;Cursor:HCURSOR;ErrorText:string;FrameBounds:TRect;
    {$ifdef OWC_SYNTHETIC_CAPTURE}Synthetic:array of DWORD;Pixel:DWORD;I:Integer;{$endif}
begin
  Writer:=nil;Audio:=nil;DC:=0;MemoryDC:=0;Bitmap:=0;Previous:=0;Initialized:=False;TimerActive:=False;Elapsed:=0;
  try
    try
      if(FFPS<1)or(FFPS>MaxVideoFPS)then raise EConvertError.Create(Tr('请检查帧率设置。'));
      MFThreadStartup;Initialized:=True;
      CaptureWidth:=FCaptureWidth;CaptureHeight:=FCaptureHeight;
      Width:=(CaptureWidth+1)and not 1;Height:=(CaptureHeight+1)and not 1;Bytes:=Width*Height*4;
      if FAudioSource<>rasNone then Audio:=TRecordingAudio.Create(FAudioSource,nil);
      Writer:=TMFVideoWriter.Create(FPath,Width,Height,FFPS,Integer(EnsureRange(Int64(Width)*Height*FFPS div 8,Int64(800000),Int64(25000000))),FAudioSource<>rasNone);
      if Audio<>nil then Audio.AttachWriter(Writer);
      FillChar(Info,SizeOf(Info),0);Info.bmiHeader.biSize:=SizeOf(Info.bmiHeader);Info.bmiHeader.biWidth:=Width;
      Info.bmiHeader.biHeight:=-Height;Info.bmiHeader.biPlanes:=1;Info.bmiHeader.biBitCount:=32;Info.bmiHeader.biCompression:=BI_RGB;
      {$ifdef OWC_SYNTHETIC_CAPTURE}
      SetLength(Synthetic,Width*Height);Pixels:=@Synthetic[0];
      {$else}
      DC:=GetDC(0);MemoryDC:=CreateCompatibleDC(DC);Bitmap:=CreateDIBSection(DC,Info,DIB_RGB_COLORS,Pixels,0,0);
      if(DC=0)or(MemoryDC=0)or(Bitmap=0)then RaiseLastOSError;Previous:=SelectObject(MemoryDC,Bitmap);
      {$endif}
      TimerActive:=BeginVideoTimer;StartedAt:=VideoClock100NS;PausedTotal:=0;PauseAt:=0;WasPaused:=False;HasFrame:=False;NextFrame:=0;Frames:=0;
      repeat
        if HasFrame and(Terminated or(InterlockedCompareExchange(FStop,0,0)<>0))then Break;
        if HasFrame and(InterlockedCompareExchange(FPaused,0,0)<>0)then
        begin
          if not WasPaused then begin PauseAt:=VideoClock100NS;Elapsed100NS:=PauseAt-StartedAt-PausedTotal;Elapsed:=Elapsed100NS div 10000;WasPaused:=True;if Audio<>nil then Audio.Pump(StartedAt,PausedTotal,Elapsed100NS,False,True);Update(rsPaused,Elapsed);end;
          if Audio<>nil then Audio.Pump(StartedAt,PausedTotal,Elapsed100NS,True,False);
          Sleep(5);Continue;
        end;
        if WasPaused then begin if Audio<>nil then Audio.Pump(StartedAt,PausedTotal,Elapsed100NS,True,False);Inc(PausedTotal,VideoClock100NS-PauseAt);WasPaused:=False;NextFrame:=Elapsed100NS;end;
        Elapsed100NS:=VideoClock100NS-StartedAt-PausedTotal;Elapsed:=Elapsed100NS div 10000;
        if Audio<>nil then Audio.Pump(StartedAt,PausedTotal,Elapsed100NS,False,False);
        if Elapsed100NS<NextFrame then begin Sleep(VideoWaitMS(NextFrame-Elapsed100NS));Continue;end;
        FillChar(Pixels^,Bytes,0);
        // One short critical-section snapshot supplies both capture and cursor
        // translation. The writer, dimensions and timestamps never change.
        FrameBounds:=CaptureBounds;
        {$ifdef OWC_SYNTHETIC_CAPTURE}
        Pixel:=DWORD((FrameBounds.Left and 255)shl 16)or DWORD((FrameBounds.Top and 255)shl 8)or DWORD((FrameBounds.Left xor FrameBounds.Top)and 255);
        for I:=0 to High(Synthetic)do Synthetic[I]:=Pixel;
        {$else}
        if not BitBlt(MemoryDC,0,0,CaptureWidth,CaptureHeight,DC,FrameBounds.Left,FrameBounds.Top,SRCCOPY or $40000000)then RaiseLastOSError;
        if FCursor then
        begin
          FillChar(CI,SizeOf(CI),0);CI.cbSize:=SizeOf(CI);
          if GetNativeCursorInfo(CI)and((CI.flags and 1)<>0)then
          begin
            Cursor:=CopyIcon(CI.hCursor);
            try
              if(Cursor<>0)and GetIconInfo(Cursor,II)then
              try DrawIconEx(MemoryDC,CI.ptScreenPos.X-FrameBounds.Left-Integer(II.xHotspot),CI.ptScreenPos.Y-FrameBounds.Top-Integer(II.yHotspot),Cursor,0,0,0,0,DI_NORMAL);
              finally if II.hbmMask<>0 then DeleteObject(II.hbmMask);if II.hbmColor<>0 then DeleteObject(II.hbmColor);end;
            finally if Cursor<>0 then DestroyIcon(Cursor);end;
          end;
        end;
        {$endif}
        // Timestamps use a monotonic clock with paused spans removed. Dropped
        // captures create a time gap instead of silently slowing the movie.
        Writer.WriteRGB32(Pixels,Bytes,Elapsed100NS,VideoFrameDuration(Frames,FFPS));Inc(Frames);HasFrame:=True;Update(rsRecording,Elapsed);
        // Advance beyond the completed frame's time. A slow encode drops
        // overdue capture slots instead of running a busy catch-up loop.
        NextFrame:=VideoNextDeadline(VideoClock100NS-StartedAt-PausedTotal,FFPS);
      until False;
      Update(rsFinishing,Elapsed);if Audio<>nil then Audio.Pump(StartedAt,PausedTotal,Elapsed100NS+VideoFrameDuration(Frames-1,FFPS),WasPaused,True);FreeAndNil(Audio);Writer.Finish;Update(rsIdle,Elapsed);
    except
      on E:Exception do
      begin
        ErrorText:=NativeExceptionMessage(E);
        // Only completed MP4 files enter the library. Preserve an interrupted
        // output under a diagnostic extension instead of presenting it as playable.
        FreeAndNil(Audio);FreeAndNil(Writer);
        if FileExists(FPath)and MoveFileW(PWideChar(UTF8Decode(FPath)),PWideChar(UTF8Decode(FPath+'.incomplete')))then
          ErrorText:=ErrorText+LineEnding+UTF8String(Tr('未完成文件已保留：'))+FPath+'.incomplete';
        Update(rsError,Elapsed,ErrorText);
      end;
    end;
  finally
    if TimerActive then EndVideoTimer;Audio.Free;Writer.Free;
    if Previous<>0 then SelectObject(MemoryDC,Previous);
    if Bitmap<>0 then DeleteObject(Bitmap);if MemoryDC<>0 then DeleteDC(MemoryDC);if DC<>0 then ReleaseDC(0,DC);
    if Initialized then MFThreadShutdown;
  end;
end;

constructor TScreenRecorder.Create;
begin inherited;FState:=rsIdle;end;
destructor TScreenRecorder.Destroy;
begin
  if FWorker<>nil then begin FWorker.Stop;FWorker.WaitFor;FreeAndNil(FWorker);end;
  inherited;
end;
procedure TScreenRecorder.Start(const Bounds:TRect;const Config:TDesktopToolsConfig);
var G:TGUID;
begin
  Poll;if Active then raise Exception.Create(Tr('已有录屏正在进行。'));
  if not MediaFoundationAvailable then raise Exception.Create(Tr('系统未安装 Media Foundation；Windows N 版请安装 Media Feature Pack。'));
  if(Config.RecordFPS<1)or(Config.RecordFPS>MaxVideoFPS)then raise EConvertError.Create(Tr('请检查帧率设置。'));
  if(Bounds.Right-Bounds.Left<2)or(Bounds.Bottom-Bounds.Top<2)or(Bounds.Right-Bounds.Left>16384)or(Bounds.Bottom-Bounds.Top>16384)then raise Exception.Create(Tr('录屏区域尺寸无效。'));
  if not ForceDirectories(Config.RecordDir)then raise Exception.Create(Tr('无法创建录屏保存目录。'));
  if FWorker<>nil then begin FWorker.WaitFor;FreeAndNil(FWorker);end;
  CreateGUID(G);FOutput:=IncludeTrailingPathDelimiter(Config.RecordDir)+UTF8String(Tr('录屏-'))+FormatDateTime('yyyymmdd-hhnnss',Now)+'-'+Copy(GUIDToString(G),2,6)+'.mp4';
  FElapsed:=0;FError:='';FState:=rsRecording;FWorker:=TRecordingWorker.Create(FOutput,Bounds,Config);FWorker.Start;
end;
procedure TScreenRecorder.TogglePause;
begin
  Poll;
  if FWorker=nil then Exit;
  if FState=rsRecording then begin FWorker.Pause(True);FState:=rsPausing;end
  else if FState=rsPaused then begin FWorker.Pause(False);FState:=rsRecording;end;
end;
procedure TScreenRecorder.Stop;
begin if Active and(FWorker<>nil)then begin FWorker.Stop;FState:=rsStopping;end;end;
procedure TScreenRecorder.Poll;
var WorkerState:TRecordingState;Elapsed:QWord;WorkerError:string;
begin
  if FWorker=nil then Exit;FWorker.Snapshot(WorkerState,Elapsed,WorkerError);
  // Keep a pending request visible until the worker acknowledges it.
  if not((FState=rsPausing)and(WorkerState=rsRecording))and not((FState=rsStopping)and(WorkerState in[rsRecording,rsPaused]))then FState:=WorkerState;
  FElapsed:=Elapsed;FError:=TranslateNativeError(WorkerError,'zh-CN');
end;
function TScreenRecorder.ElapsedMS:QWord;
begin Poll;Result:=FElapsed;end;
function TScreenRecorder.Active:Boolean;
begin Result:=FState in[rsRecording,rsPausing,rsPaused,rsStopping,rsFinishing];end;
function TScreenRecorder.UpdateOrigin(X,Y:Integer):Boolean;
begin Result:=(FWorker<>nil)and Active;if Result then Result:=FWorker.UpdateOrigin(X,Y);end;
function TScreenRecorder.CaptureBounds:TRect;
begin FillChar(Result,SizeOf(Result),0);if FWorker<>nil then Result:=FWorker.CaptureBounds;end;
end.
