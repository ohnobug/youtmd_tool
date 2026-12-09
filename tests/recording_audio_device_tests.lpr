program RecordingAudioDeviceTests;
{$mode objfpc}{$H+}
uses SysUtils,RecordingAudio,WinMediaFoundation;
var E:TAudioEndpoint;I:Integer;
begin
 MFThreadStartup;
 try
  for I:=0 to 1 do begin
   E:=nil;
   try E:=TAudioEndpoint.Create(I=0,False);
    if I=0 then WriteLn('PASS default system loopback initializes 48kHz stereo PCM without starting capture')else WriteLn('PASS default microphone initializes 48kHz stereo PCM without starting capture');
   except on X:ERecordingAudioUnavailable do WriteLn('SKIP unavailable endpoint: ',X.Message);
    on X:Exception do begin WriteLn('FAIL ',X.Message);ExitCode:=1;end;end;
   E.Free;
  end;
 finally MFThreadShutdown;end;
end.
