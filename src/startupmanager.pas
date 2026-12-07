unit StartupManager;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Windows,ConfigStore;
const
  StartupRunKey='Software\Microsoft\Windows\CurrentVersion\Run';
  // Keep this internal value stable across product renames so an existing
  // startup entry is updated or disabled rather than duplicated.
  StartupValueName='办工具王';
type
  TStartupValueSnapshot=record
    Exists:Boolean;
    Kind:DWORD;
    Bytes:TBytes;
  end;
  TStartupRegistration=class
  private
    FKeyPath,FValueName:UnicodeString;
  public
    constructor Create(const KeyPath:string=StartupRunKey;const ValueName:string=StartupValueName);
    function ReadSnapshot:TStartupValueSnapshot;virtual;
    procedure WriteSnapshot(const Value:TStartupValueSnapshot);virtual;
    function ReadCommand:string;
    procedure WriteCommand(const Value:string);
    procedure SetEnabled(Value:Boolean;const ExecutablePath:string);
  end;
  // Caller owns injected dependencies. Writers expose their persisted value;
  // on failure the transaction can restore both it and the raw registry value.
  TStartupPreferenceWriter=class
  public
    function ReadValue:Boolean;virtual;abstract;
    procedure WriteValue(Value:Boolean);virtual;abstract;
  end;
  EStartupTransactionError=class(Exception);
function StartupCommand(const ExecutablePath:string):string;
function CurrentExecutablePath:string;
function LoadAutoStartPreference:Boolean;
function ApplicationAutoStartNeedsUpdate:Boolean;overload;
function ApplicationAutoStartNeedsUpdate(Registration:TStartupRegistration;const ExecutablePath:string):Boolean;overload;
procedure SaveApplicationAutoStart(Value:Boolean);overload;
procedure SaveApplicationAutoStart(Value:Boolean;Registration:TStartupRegistration;
  const ExecutablePath:string);overload;
procedure SaveApplicationAutoStart(Value:Boolean;Registration:TStartupRegistration;
  const ExecutablePath:string;Writer:TStartupPreferenceWriter);overload;
implementation
const MaxStartupValueBytes=1024*1024;
type
  TJSONStartupPreferenceWriter=class(TStartupPreferenceWriter)
    function ReadValue:Boolean;override;
    procedure WriteValue(Value:Boolean);override;
  end;
function Encoded(const W:UnicodeString):string;
var U:UTF8String;
begin U:=UTF8Encode(W);SetLength(Result,Length(U));if Length(U)>0 then Move(U[1],Result[1],Length(U));SetCodePage(RawByteString(Result),CP_UTF8,False);end;
function CurrentExecutablePath:string;
var W:UnicodeString;N:DWORD;
begin
 SetLength(W,32768);N:=GetModuleFileNameW(0,PWideChar(W),Length(W));
 if(N=0)or(N>=DWORD(Length(W)))then RaiseLastOSError;
 SetLength(W,N);Result:=Encoded(W);
end;
function StartupCommand(const ExecutablePath:string):string;
begin
 if(ExecutablePath='')or(Pos('"',ExecutablePath)>0)or(Pos(#0,ExecutablePath)>0)or(Pos(#10,ExecutablePath)>0)or(Pos(#13,ExecutablePath)>0)then raise EConvertError.Create(Tr('启动程序路径无效'));
 Result:=Encoded('"'+UTF8Decode(ExecutablePath)+'" -startup');
 // Windows Run values support a command line of at most 260 characters.
 if Length(UTF8Decode(Result))>260 then raise EConvertError.Create(Tr('程序路径过长，无法设置开机启动'));
end;
constructor TStartupRegistration.Create(const KeyPath:string;const ValueName:string);
begin inherited Create;FKeyPath:=UTF8Decode(KeyPath);FValueName:=UTF8Decode(ValueName);end;
function SameSnapshot(const A,B:TStartupValueSnapshot):Boolean;
begin
 Result:=A.Exists=B.Exists;if not Result or not A.Exists then Exit;
 Result:=(A.Kind=B.Kind)and(Length(A.Bytes)=Length(B.Bytes));
 if Result and(Length(A.Bytes)>0)then Result:=CompareMem(@A.Bytes[0],@B.Bytes[0],Length(A.Bytes));
end;
function CommandSnapshot(const Command:string):TStartupValueSnapshot;
var W:UnicodeString;
begin
 Result.Exists:=Command<>'';Result.Kind:=0;SetLength(Result.Bytes,0);if not Result.Exists then Exit;
 W:=UTF8Decode(Command);Result.Kind:=REG_SZ;SetLength(Result.Bytes,(Length(W)+1)*SizeOf(WideChar));
 if Length(W)>0 then Move(W[1],Result.Bytes[0],Length(W)*SizeOf(WideChar));
 Result.Bytes[Length(Result.Bytes)-2]:=0;Result.Bytes[Length(Result.Bytes)-1]:=0;
end;
function TStartupRegistration.ReadSnapshot:TStartupValueSnapshot;
var Key:HKEY;Code:LongInt;Kind,Bytes,Actual:DWORD;Attempt:Integer;Buffer:Pointer;
begin
 Result.Exists:=False;Result.Kind:=0;SetLength(Result.Bytes,0);
 Code:=RegOpenKeyExW(HKEY_CURRENT_USER,PWideChar(FKeyPath),0,KEY_QUERY_VALUE,Key);
 if(Code=ERROR_FILE_NOT_FOUND)or(Code=ERROR_PATH_NOT_FOUND)then Exit;if Code<>ERROR_SUCCESS then RaiseLastOSError(Code);
 try
  // A value may change between size and data queries. Retry without truncating
  // its type or bytes, and never mutate anything if a safe snapshot fails.
  for Attempt:=1 to 4 do begin
   Bytes:=0;Kind:=0;Code:=RegQueryValueExW(Key,PWideChar(FValueName),nil,@Kind,nil,@Bytes);
   if Code=ERROR_FILE_NOT_FOUND then Exit;if Code<>ERROR_SUCCESS then RaiseLastOSError(Code);
   if Bytes>MaxStartupValueBytes then raise EConvertError.Create(Tr('自启动注册数据过大，未作任何修改'));
   SetLength(Result.Bytes,Bytes);Buffer:=nil;if Bytes>0 then Buffer:=@Result.Bytes[0];Actual:=Bytes;
   Code:=RegQueryValueExW(Key,PWideChar(FValueName),nil,@Kind,Buffer,@Actual);
   if Code=ERROR_FILE_NOT_FOUND then begin SetLength(Result.Bytes,0);Exit;end;
   if(Code=ERROR_MORE_DATA)or((Code=ERROR_SUCCESS)and(Actual>Bytes))then Continue;
   if Code<>ERROR_SUCCESS then RaiseLastOSError(Code);
   SetLength(Result.Bytes,Actual);Result.Exists:=True;Result.Kind:=Kind;Exit;
  end;
  raise EConvertError.Create(Tr('自启动注册数据正在变化，请稍后重试'));
 finally RegCloseKey(Key);end;
end;
function TStartupRegistration.ReadCommand:string;
var Snapshot:TStartupValueSnapshot;W:UnicodeString;
begin
 Result:='';Snapshot:=ReadSnapshot;
 if not Snapshot.Exists or(Snapshot.Kind<>REG_SZ)or(Length(Snapshot.Bytes)mod 2<>0)then Exit;
 SetLength(W,Length(Snapshot.Bytes)div 2);if Length(W)>0 then Move(Snapshot.Bytes[0],W[1],Length(Snapshot.Bytes));
 while(Length(W)>0)and(W[Length(W)]=#0)do SetLength(W,Length(W)-1);
 if Pos(#0,W)>0 then Exit;Result:=Encoded(W);
end;
procedure TStartupRegistration.WriteSnapshot(const Value:TStartupValueSnapshot);
var Key:HKEY;Code:LongInt;Disposition:DWORD;Buffer:Pointer;
begin
 if Length(Value.Bytes)>MaxStartupValueBytes then raise EConvertError.Create(Tr('自启动注册数据过大，未作任何修改'));
 if not Value.Exists then begin
  Code:=RegOpenKeyExW(HKEY_CURRENT_USER,PWideChar(FKeyPath),0,KEY_SET_VALUE,Key);
  if(Code=ERROR_FILE_NOT_FOUND)or(Code=ERROR_PATH_NOT_FOUND)then Exit;
 end else Code:=RegCreateKeyExW(HKEY_CURRENT_USER,PWideChar(FKeyPath),0,nil,0,KEY_SET_VALUE,nil,Key,@Disposition);
 if Code<>ERROR_SUCCESS then RaiseLastOSError(Code);
 try
  if not Value.Exists then Code:=RegDeleteValueW(Key,PWideChar(FValueName))
  else begin Buffer:=nil;if Length(Value.Bytes)>0 then Buffer:=@Value.Bytes[0];Code:=RegSetValueExW(Key,PWideChar(FValueName),0,Value.Kind,Buffer,Length(Value.Bytes));end;
  if(Code<>ERROR_SUCCESS)and(Code<>ERROR_FILE_NOT_FOUND)then RaiseLastOSError(Code);
 finally RegCloseKey(Key);end;
end;
procedure TStartupRegistration.WriteCommand(const Value:string);
var Target:TStartupValueSnapshot;
begin Target:=CommandSnapshot(Value);if not SameSnapshot(ReadSnapshot,Target)then WriteSnapshot(Target);end;
procedure TStartupRegistration.SetEnabled(Value:Boolean;const ExecutablePath:string);
begin if Value then WriteCommand(StartupCommand(ExecutablePath))else WriteCommand('');end;
function LoadAutoStartPreference:Boolean;
var C:TJsonSettings;
begin C:=TJsonSettings.Create('application');try Result:=C.ReadBool('General','AutoStart',False);finally C.Free;end;end;
function TJSONStartupPreferenceWriter.ReadValue:Boolean;
begin Result:=LoadAutoStartPreference;end;
procedure TJSONStartupPreferenceWriter.WriteValue(Value:Boolean);
var C:TJsonSettings;
begin
 C:=TJsonSettings.Create('application');
 try
  if C.ReadBool('General','AutoStart',False)=Value then Exit;
  C.WriteBool('General','AutoStart',Value);C.UpdateFile;
 finally C.Free;end;
end;
function ApplicationAutoStartNeedsUpdate(Registration:TStartupRegistration;const ExecutablePath:string):Boolean;
begin
 if Registration=nil then raise EConvertError.Create(Tr('缺少自启动注册对象'));
 Result:=not SameSnapshot(Registration.ReadSnapshot,CommandSnapshot(StartupCommand(ExecutablePath)));
end;
function ApplicationAutoStartNeedsUpdate:Boolean;
var R:TStartupRegistration;
begin R:=TStartupRegistration.Create;try Result:=ApplicationAutoStartNeedsUpdate(R,CurrentExecutablePath);finally R.Free;end;end;
procedure SaveApplicationAutoStart(Value:Boolean;Registration:TStartupRegistration;
 const ExecutablePath:string;Writer:TStartupPreferenceWriter);
var Previous,Target:TStartupValueSnapshot;PreviousPreference,RegistryAttempt,PreferenceAttempt:Boolean;
    Failure,Recovery:string;
begin
 if(Registration=nil)or(Writer=nil)then raise EConvertError.Create(Tr('缺少自启动保存对象'));
 if Value then Target:=CommandSnapshot(StartupCommand(ExecutablePath))else Target:=CommandSnapshot('');
 Previous:=Registration.ReadSnapshot;PreviousPreference:=Writer.ReadValue;
 RegistryAttempt:=False;PreferenceAttempt:=False;
 try
  if not SameSnapshot(Previous,Target)then begin RegistryAttempt:=True;Registration.WriteSnapshot(Target);end;
  if PreviousPreference<>Value then begin PreferenceAttempt:=True;Writer.WriteValue(Value);end;
 except on E:Exception do begin
  Failure:=E.Message;Recovery:='';
  if RegistryAttempt then try
    if not SameSnapshot(Registration.ReadSnapshot,Previous)then Registration.WriteSnapshot(Previous);
   except on RestoreError:Exception do Recovery:=Tr('注册表恢复失败：')+RestoreError.Message;end;
  if PreferenceAttempt then try
    if Writer.ReadValue<>PreviousPreference then Writer.WriteValue(PreviousPreference);
   except on RestoreError:Exception do begin if Recovery<>''then Recovery:=Recovery+'；';Recovery:=Recovery+Tr('配置恢复失败：')+RestoreError.Message;end;end;
  if Recovery<>''then raise EStartupTransactionError.Create(Failure+'；'+Recovery);
  raise;
 end;end;
end;
procedure SaveApplicationAutoStart(Value:Boolean;Registration:TStartupRegistration;const ExecutablePath:string);
var Writer:TStartupPreferenceWriter;
begin
 Writer:=TJSONStartupPreferenceWriter.Create;
 try SaveApplicationAutoStart(Value,Registration,ExecutablePath,Writer);finally Writer.Free;end;
end;
procedure SaveApplicationAutoStart(Value:Boolean);
var R:TStartupRegistration;
begin R:=TStartupRegistration.Create;try SaveApplicationAutoStart(Value,R,CurrentExecutablePath);finally R.Free;end;end;
end.
