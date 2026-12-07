unit V16Storage;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Windows,fpjson,AppConfig,ConfigStore;
function StatePath(const Name:string):string;
function LoadState(const Name:string):TJSONObject;
procedure SaveState(const Name:string; O:TJSONObject);
function RandomSecret:string;
function SavePortablePath(const Path:string):string;
function ReadPortablePath(const Path:string):string;
implementation
function AbsoluteUTF8Path(const Path:string):string;
var W,Full:UnicodeString;N:DWORD;Part:PWideChar;Encoded:UTF8String;
begin
 W:=UTF8Decode(Path);Part:=nil;N:=GetFullPathNameW(PWideChar(W),0,nil,Part);if N=0 then RaiseLastOSError;
 SetLength(Full,N);N:=GetFullPathNameW(PWideChar(W),Length(Full),PWideChar(Full),Part);if N=0 then RaiseLastOSError;SetLength(Full,N);
 Encoded:=UTF8Encode(Full);SetLength(Result,Length(Encoded));if Length(Encoded)>0 then Move(Encoded[1],Result[1],Length(Encoded));SetCodePage(RawByteString(Result),CP_UTF8,False);
end;
function SavePortablePath(const Path:string):string;
var Base:string;
begin Base:=ExtractFilePath(ExtractFileDir(ConfigFileName));Result:=Path;if IsPortableMode and SameText(Copy(Path,1,Length(Base)),Base)then Result:=ExtractRelativePath(Base,Path);end;
function ReadPortablePath(const Path:string):string;
var Base:string;
begin Result:=Path;if IsPortableMode and(Path<>'')and(Copy(Path,2,1)<>':')and(Copy(Path,1,1)<>'\')then begin Base:=ExtractFilePath(ExtractFileDir(ConfigFileName));Result:=AbsoluteUTF8Path(Base+Path);end;end;
function StatePath(const Name:string):string;
begin Result:=UnifiedConfigFileName;end;
function LoadState(const Name:string):TJSONObject;
begin Result:=LoadConfigObject(Name);end;
procedure SaveState(const Name:string;O:TJSONObject);
begin SaveConfigValue(Name,O);end;
function RandomSecret:string;
var G:TGUID;
begin
  if CreateGUID(G)<>0 then raise Exception.Create(Tr('无法生成访问令牌'));
  Result:=LowerCase(GUIDToString(G)); Result:=StringReplace(Result,'-','',[rfReplaceAll]);
  Result:=Copy(Result,2,32);
end;
end.
