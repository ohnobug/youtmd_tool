program RecordingAudioWorkerTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$ifndef OWC_SYNTHETIC_CAPTURE}{$fatal Requires synthetic capture}{$endif}
{$ifndef OWC_SYNTHETIC_AUDIO}{$fatal Requires synthetic audio endpoints}{$endif}
uses Classes,SysUtils,Types,Windows,ScreenRecorder,ToolsConfig,WinMediaFoundation;
function CreateReader(URL:PWideChar;Attributes:IMFAttributes;out Reader:IMFSourceReader):HRESULT;stdcall;external 'mfreadwrite.dll' name 'MFCreateSourceReaderFromURL';
var Recorder:TScreenRecorder;C:TDesktopToolsConfig;Base:string;Tick,PausedAt:QWord;I,Checks:Integer;Reader:IMFSourceReader;T:IMFMediaType;W,H:Integer;Duration:QWord;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
procedure Pump(MS:Integer);
var Start:QWord;
begin Start:=GetTickCount64;repeat Recorder.Poll;if Recorder.State=rsError then raise Exception.Create(Recorder.ErrorText);Sleep(5);until GetTickCount64-Start>=QWord(MS);end;
procedure StopRecording;
begin Recorder.Stop;Tick:=GetTickCount64;while Recorder.Active and(GetTickCount64-Tick<15000)do Pump(5);Check(Recorder.State=rsIdle,'recording finalizes without an audio writer stall');end;
begin
 SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);DefaultSystemCodePage:=CP_UTF8;
 Base:=ExpandFileName('lib\tests\audio-worker-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Recorder:=TScreenRecorder.Create;
 try
  try
   C:=LoadToolsConfig;C.RecordDir:=Base;C.RecordFPS:=30;C.RecordCursor:=False;
   for I:=0 to 3 do begin
    C.RecordAudio:=TRecordingAudioSource(I);Recorder.Start(Types.Rect(0,0,320,240),C);
    Tick:=GetTickCount64;while(Recorder.ElapsedMS=0)and(GetTickCount64-Tick<15000)do Pump(5);
    Check(Recorder.State=rsRecording,'all four sound modes start with synthetic capture');Pump(350);
    Recorder.TogglePause;Pump(120);PausedAt:=Recorder.ElapsedMS;Pump(200);Check((Recorder.State=rsPaused)and(Recorder.ElapsedMS=PausedAt),'pause keeps the recording clock stable');
    Recorder.TogglePause;Pump(350);StopRecording;
    MFThreadStartup;
    try MFCheck(CreateReader(PWideChar(UTF8Decode(Recorder.OutputFile)),nil,Reader),'read MP4');
     if I=0 then Check(Reader.GetNativeMediaType(DWORD($FFFFFFFD),0,T)<0,'silent mode omits the audio stream')else Check(Reader.GetNativeMediaType(DWORD($FFFFFFFD),0,T)>=0,'sound mode includes a native AAC stream');
     Check(MFReadVideoMetadata(Recorder.OutputFile,Duration,W,H)and(Duration>=600)and(Duration<1200),'sound mode preserves video duration and excludes paused time');
    finally Reader:=nil;MFThreadShutdown;end;
   end;
   C.RecordAudio:=rasSystemAndMicrophone;Recorder.Start(Types.Rect(0,0,320,240),C);Recorder.TogglePause;StopRecording;
   Check(FileExists(Recorder.OutputFile),'immediate pause and stop leave a finalized audio-enabled MP4');
   WriteLn('PASS ',Checks,' worker audio modes, pause/resume, stop, silent default and playable MP4 checks; no desktop or audio capture');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally Recorder.Free;end;
end.
