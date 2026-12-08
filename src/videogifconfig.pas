unit VideoGIFConfig;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses SysUtils;
type
  TVideoGIFPreferences=record
    Width,FPS,Colors:Integer;
    Dither,Loop:Boolean;
    OutputDirectory:string;
  end;
function LoadVideoGIFPreferences:TVideoGIFPreferences;
procedure SaveVideoGIFPreferences(const Value:TVideoGIFPreferences);
implementation
uses Windows,ConfigStore,AppLanguage;

function AbsolutePath(const Value:string):string;
var W,Full:UnicodeString;N:DWORD;Part:PWideChar;
begin
 W:=UTF8Decode(Value);Part:=nil;N:=GetFullPathNameW(PWideChar(W),0,nil,Part);
 if N=0 then RaiseLastOSError;SetLength(Full,N);
 N:=GetFullPathNameW(PWideChar(W),Length(Full),PWideChar(Full),Part);
 if(N=0)or(N>=DWORD(Length(Full)))then RaiseLastOSError;
 SetLength(Full,N);Result:=UTF8Encode(Full);
end;
function PortableBase:string;
begin Result:=ExtractFilePath(ExtractFileDir(UnifiedConfigFileName));end;
function LoadVideoGIFPreferences:TVideoGIFPreferences;
var Settings:TJsonSettings;
begin
 Settings:=TJsonSettings.Create('videoGif');
 try
  Result.Width:=Settings.ReadInteger('Output','Width',640);
  if(Result.Width<1)or(Result.Width>4096)then Result.Width:=640;
  Result.FPS:=Settings.ReadInteger('Output','FPS',15);
  if(Result.FPS<1)or(Result.FPS>50)then Result.FPS:=15;
  Result.Colors:=Settings.ReadInteger('Output','Colors',128);
  if(Result.Colors<>64)and(Result.Colors<>128)and(Result.Colors<>256)then Result.Colors:=128;
  Result.Dither:=Settings.ReadBool('Output','Dither',True);
  Result.Loop:=Settings.ReadBool('Output','Loop',True);
  Result.OutputDirectory:=Settings.ReadString('Output','Directory','');
  if(Pos(#0,Result.OutputDirectory)>0)then Result.OutputDirectory:='';
  if PortableConfigMode and(Result.OutputDirectory<>'')and
   (Copy(Result.OutputDirectory,2,1)<>':')and(Copy(Result.OutputDirectory,1,1)<>'\')then
    Result.OutputDirectory:=AbsolutePath(PortableBase+Result.OutputDirectory);
 finally Settings.Free;end;
end;
procedure SaveVideoGIFPreferences(const Value:TVideoGIFPreferences);
var Settings:TJsonSettings;Directory,Base:string;
begin
 if(Value.Width<1)or(Value.Width>4096)or(Value.FPS<1)or(Value.FPS>50)or
  ((Value.Colors<>64)and(Value.Colors<>128)and(Value.Colors<>256))or(Pos(#0,Value.OutputDirectory)>0)then
   raise EConvertError.Create(Tr('GIF 输出参数无效。'));
 Directory:=Value.OutputDirectory;
 if PortableConfigMode and(Directory<>'')then begin
  Base:=PortableBase;
  if SameText(Copy(Directory,1,Length(Base)),Base)then
   Directory:=ExtractRelativePath(Base,Directory);
 end;
 Settings:=TJsonSettings.Create('videoGif');
 try
  Settings.WriteInteger('Output','Width',Value.Width);
  Settings.WriteInteger('Output','FPS',Value.FPS);
  Settings.WriteInteger('Output','Colors',Value.Colors);
  Settings.WriteBool('Output','Dither',Value.Dither);
  Settings.WriteBool('Output','Loop',Value.Loop);
  Settings.WriteString('Output','Directory',Directory);
  Settings.UpdateFile;
 finally Settings.Free;end;
end;
end.
