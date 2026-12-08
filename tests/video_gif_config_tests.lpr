program VideoGIFConfigTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses SysUtils,Windows,fpjson,ConfigStore,VideoGIFConfig;
var BeforeProfile,Base:string;P,Q:TVideoGIFPreferences;O,Root:TJSONObject;N:Integer;Failed:Boolean;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(N);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);end;
begin
 SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);DefaultSystemCodePage:=CP_UTF8;
 BeforeProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=IncludeTrailingPathDelimiter(GetTempDir)+'youtmd-gif-config-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64);
 ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 try
  try
   Check(not PortableConfigMode,'fixture uses its own temporary application profile');
   P:=LoadVideoGIFPreferences;
   Check((P.Width=640)and(P.FPS=15)and(P.Colors=128)and P.Dither and P.Loop and(P.OutputDirectory=''),'first export uses useful GIF defaults without assuming a source time range');
   Check(not FileExists(UnifiedConfigFileName),'reading defaults does not create a config or output file');
   O:=TJSONObject.Create(['language','ja','sentinel','keep']);try SaveConfigValue('application',O);finally O.Free;end;
   P.Width:=1280;P.FPS:=25;P.Colors:=256;P.Dither:=False;P.Loop:=False;P.OutputDirectory:=Base+'\未创建的 GIF 输出';
   SaveVideoGIFPreferences(P);Q:=LoadVideoGIFPreferences;
   Check((Q.Width=1280)and(Q.FPS=25)and(Q.Colors=256)and not Q.Dither and not Q.Loop and(Q.OutputDirectory=P.OutputDirectory),'all output preferences round-trip through the one JSON document, including a Unicode folder');
   Check(not DirectoryExists(P.OutputDirectory),'saving preferences does not create the chosen export folder');
   O:=LoadConfigObject('application');try Check((O.Get('language','')='ja')and(O.Get('sentinel','')='keep'),'GIF preferences preserve unrelated language and user configuration');finally O.Free;end;
   O:=LoadConfigObject('videoGif');try
    Check(O.Find('StartMS')=nil,'clip start is not reused across unrelated recordings');
    Check(O.Find('EndMS')=nil,'clip end is not reused across unrelated recordings');
   finally O.Free;end;
   P.FPS:=0;Failed:=False;try SaveVideoGIFPreferences(P);except on E:EConvertError do Failed:=True;end;
   Q:=LoadVideoGIFPreferences;Check(Failed and(Q.FPS=25),'invalid zero FPS is rejected without replacing saved settings');
   P:=Q;P.Colors:=255;Failed:=False;try SaveVideoGIFPreferences(P);except on E:EConvertError do Failed:=True;end;
   Check(Failed and(LoadVideoGIFPreferences.Colors=256),'invalid palette size is rejected rather than silently exported');
   P:=Q;P.OutputDirectory:='bad'+#0+'path';Failed:=False;try SaveVideoGIFPreferences(P);except on E:EConvertError do Failed:=True;end;
   Check(Failed and(LoadVideoGIFPreferences.OutputDirectory=Q.OutputDirectory),'invalid NUL path does not damage the last chosen folder');
   Root:=TJSONObject.Create;O:=TJSONObject.Create(['Width',-100,'FPS',999,'Colors',-1,'Dither',False,'Loop',False,'Directory','']);Root.Add('Output',O);
   try SaveConfigValue('videoGif',Root);finally Root.Free;end;
   Q:=LoadVideoGIFPreferences;Check((Q.Width=640)and(Q.FPS=15)and(Q.Colors=128)and not Q.Dither and not Q.Loop,'out-of-range legacy values fall back individually while valid Boolean choices survive');
   WriteLn('PASS ',N,' GIF preference persistence checks');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(BeforeProfile)));end;
end.
