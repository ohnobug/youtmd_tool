unit VideoTiming;
{$mode objfpc}{$H+}
interface
uses Windows,SysUtils;
const MaxVideoFPS=240;VideoSecond=QWord(10000000);
function VideoClock100NS:QWord;
function VideoFrameTime(Index:QWord;FPS:Integer):QWord;
function VideoFrameDuration(Index:QWord;FPS:Integer):QWord;
function VideoNextDeadline(Elapsed:QWord;FPS:Integer):QWord;
function VideoWaitMS(Remaining:QWord):DWORD;
function BeginVideoTimer:Boolean;
procedure EndVideoTimer;
implementation
uses NativeErrors;
var ClockFrequency:Int64;
function NativeBeginPeriod(Period:UINT):UINT;stdcall;external 'winmm.dll' name 'timeBeginPeriod';
function NativeEndPeriod(Period:UINT):UINT;stdcall;external 'winmm.dll' name 'timeEndPeriod';
procedure CheckFPS(FPS:Integer);
begin if(FPS<1)or(FPS>MaxVideoFPS)then raise EConvertError.Create(FrameRateRangeError(FPS,MaxVideoFPS));end;
function VideoClock100NS:QWord;
var Ticks:Int64;
begin
 if(ClockFrequency<=0)or not QueryPerformanceCounter(Ticks)then Exit(GetTickCount64*10000);
 // Divide the whole seconds first; uptime never multiplies a large counter
 // by ten million. The clock is independent of the wall-clock/time zone.
 Result:=QWord(Ticks div ClockFrequency)*VideoSecond+QWord(Ticks mod ClockFrequency)*VideoSecond div QWord(ClockFrequency);
end;
function VideoFrameTime(Index:QWord;FPS:Integer):QWord;
begin CheckFPS(FPS);Result:=(Index div QWord(FPS))*VideoSecond+(Index mod QWord(FPS))*VideoSecond div QWord(FPS);end;
function VideoFrameDuration(Index:QWord;FPS:Integer):QWord;
begin Result:=VideoFrameTime(Index+1,FPS)-VideoFrameTime(Index,FPS);end;
function VideoNextDeadline(Elapsed:QWord;FPS:Integer):QWord;
var Index,Part:QWord;
begin
 CheckFPS(FPS);Index:=(Elapsed div VideoSecond)*QWord(FPS)+(Elapsed mod VideoSecond)*QWord(FPS)div VideoSecond+1;
 // Round each rational deadline up. A 240-Hz request means 240 deadlines per
 // second, not 1000 div 240 = 4 ms (which would schedule 250 captures).
 Part:=(Index mod QWord(FPS))*VideoSecond;
 Result:=(Index div QWord(FPS))*VideoSecond+(Part+QWord(FPS)-1)div QWord(FPS);
end;
function VideoWaitMS(Remaining:QWord):DWORD;
var Wait:QWord;
begin Wait:=(Remaining+9999)div 10000;if Wait<1 then Wait:=1;if Wait>5 then Wait:=5;Result:=DWORD(Wait);end;
function BeginVideoTimer:Boolean;
begin Result:=NativeBeginPeriod(1)=0;end;
procedure EndVideoTimer;
begin NativeEndPeriod(1);end;
initialization QueryPerformanceFrequency(ClockFrequency);
end.
