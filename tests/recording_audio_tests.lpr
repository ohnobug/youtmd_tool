program RecordingAudioTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Math,Windows,ActiveX,WinMediaFoundation,RecordingAudio,ToolsConfig,ConfigStore,fpjson;
function CreateReader(URL:PWideChar;Attributes:IMFAttributes;out Reader:IMFSourceReader):HRESULT;stdcall;external 'mfreadwrite.dll' name 'MFCreateSourceReaderFromURL';
var Writer:TMFVideoWriter;Audio:TRecordingAudio;Data:array[0..320*240-1]of DWORD;Tone:array[0..1599]of SmallInt;
 C,D:TDesktopToolsConfig;Reader:IMFSourceReader;T:IMFMediaType;Sample:IMFSample;Buffer:IMFMediaBuffer;P:Pointer;Bytes,Flags,Actual:DWORD;Time:Int64;
 Base,FileName:string;I,J,Checks:Integer;Decoded,Energy:Int64;V:TJSONData;AudioFormat:TGUID;Store:TJsonSettings;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);Flush(Output);end;
begin
 Base:=ExpandFileName('lib\tests\audio-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 try
  C:=LoadToolsConfig;Check(C.RecordAudio=rasNone,'legacy config defaults to silent recording');
  for I:=0 to 3 do begin C.RecordAudio:=TRecordingAudioSource(I);SaveToolsConfig(C);D:=LoadToolsConfig;Check(D.RecordAudio=C.RecordAudio,'all four sound choices survive JSON reload');end;
  V:=LoadConfigValue('tools');try Check((V is TJSONObject)and(TJSONObject(V).Objects['Recording'].Get('AudioSource',-1)=3),'sound selection is stored in the unified JSON document');finally V.Free;end;
  Store:=TJsonSettings.Create('tools');try Store.WriteInteger('Recording','AudioSource',257);Store.UpdateFile;finally Store.Free;end;
  D:=LoadToolsConfig;Check(D.RecordAudio=rasNone,'invalid audio source cannot wrap into microphone or system capture');
  Check(MixRecordingSample(30000,20000)=32767,'positive mixed peaks clip without wrapping');Check(MixRecordingSample(-30000,-20000)=-32768,'negative mixed peaks clip without wrapping');Check(MixRecordingSample(5000,-3000)=2000,'system and microphone samples are added');
  MFThreadStartup;
  try
   FileName:=Base+'\stereo-mix.mp4';Writer:=TMFVideoWriter.Create(FileName,320,240,30,800000,True);Audio:=TRecordingAudio.Create(rasNone,Writer);
   try
    FillChar(Data,SizeOf(Data),128);
    for I:=0 to 119 do begin
     for J:=0 to 799 do begin Tone[J*2]:=Round(Sin((I*800+J)*2*Pi*440/48000)*3000);Tone[J*2+1]:=-Tone[J*2];end;
     Audio.AddSamples(I*800,@Tone[0],800);Audio.AddSamples(I*800,@Tone[0],800);
     Audio.Pump(0,0,Int64(I+1)*10000000 div 60,False,False);
     if I mod 2=0 then Writer.WriteRGB32(@Data[0],SizeOf(Data),Int64(I div 2)*10000000 div 30,10000000 div 30);
     if I=59 then begin
      Decoded:=Audio.WrittenFrames;Audio.Pump(0,0,10000000,True,False);
      Check(Audio.WrittenFrames=Decoded,'pause does not add silence or advance audio time');
     end;
    end;
    Audio.Pump(0,0,20000000,False,True);Check(Audio.WrittenFrames=96000,'final audio contains exactly two seconds at 48 kHz');Writer.Finish;
   finally Audio.Free;Writer.Free;end;
   MFCheck(CreateReader(PWideChar(UTF8Decode(FileName)),nil,Reader),'create reader');
   MFCheck(Reader.GetNativeMediaType(DWORD($FFFFFFFD),0,T),'audio track');MFCheck(T.GetGUID(MF_MT_SUBTYPE,AudioFormat),'audio subtype');
   Check(IsEqualGUID(AudioFormat,MFAudioFormat_AAC),'MP4 includes an AAC sound track');
   MFCheck(MFCreateMediaType(T),'PCM type');MFCheck(T.SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Audio),'major');MFCheck(T.SetGUID(MF_MT_SUBTYPE,MFAudioFormat_PCM),'PCM');MFCheck(T.SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE,16),'bits');
   MFCheck(Reader.SetCurrentMediaType(DWORD($FFFFFFFD),nil,T),'decode audio');MFCheck(Reader.SetStreamSelection(DWORD($FFFFFFFE),False),'deselect');MFCheck(Reader.SetStreamSelection(DWORD($FFFFFFFD),True),'select audio');
   Decoded:=0;Energy:=0;
   repeat
    Sample:=nil;MFCheck(Reader.ReadSample(DWORD($FFFFFFFD),0,@Actual,@Flags,@Time,@Sample),'read audio');
    if Sample<>nil then begin MFCheck(Sample.ConvertToContiguousBuffer(Buffer),'PCM buffer');MFCheck(Buffer.Lock(P,nil,@Bytes),'lock');
     try for J:=0 to Bytes div 2-1 do Inc(Energy,Abs(PSmallInt(P)[J]));Inc(Decoded,Bytes div 4);finally Buffer.Unlock;end;
    end;
   until(Flags and 2)<>0;
   Check((Decoded>=96000)and(Decoded<99000),'AAC decodes with bounded encoder padding');Check(Energy>100000000,'decoded AAC contains the mixed synthetic tone');Reader:=nil;
   FileName:=Base+'\silent.mp4';Writer:=TMFVideoWriter.Create(FileName,320,240,30,800000);
   try Writer.WriteRGB32(@Data[0],SizeOf(Data),0,333333);Writer.Finish;finally Writer.Free;end;
   MFCheck(CreateReader(PWideChar(UTF8Decode(FileName)),nil,Reader),'silent reader');
   Check(Reader.GetNativeMediaType(DWORD($FFFFFFFD),0,T)<0,'default silent MP4 contains no audio track');Reader:=nil;
  finally Reader:=nil;MFThreadShutdown;end;
  WriteLn('PASS ',Checks,' JSON sound choices, mixing, pause timing and native AAC encoding/decoding checks');
 except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
end.
