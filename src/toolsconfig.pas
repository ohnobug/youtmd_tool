unit ToolsConfig;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes, SysUtils, Windows, AppConfig, ConfigStore;
type
  TRecordingAudioSource=(rasNone,rasSystem,rasMicrophone,rasSystemAndMicrophone);
  TDesktopToolsConfig = record
    RecordAudio:TRecordingAudioSource;
    ScreenshotKey, RecordKey, RecordStopKey,RecordPauseKey,LiveKey,LiveStopKey,ScreenshotDir,RecordDir,LiveAddress,LiveAccessKey,LiveDrawingDir: string;
    RecordFPS, LiveFPS, LivePort, LiveQuality, LiveMaxViewers: Integer;
    RecordCursor,SaveScreenshotHistory,LiveRemoteControl,LivePasteAllowed,LiveDrawingAutoSave: Boolean;
  end;
function LoadToolsConfig: TDesktopToolsConfig;
procedure SaveToolsConfig(const C: TDesktopToolsConfig);
function ParseHotkey(const Text: string; out Modifiers, Key: UINT): Boolean;
function HotkeysEqual(const A,B:string):Boolean;
function HotkeyMenuCaption(const Title,Hotkey:string):string;
procedure GlobalHotkeyChoices(Items:TStrings;const Current:string='');
function GlobalHotkeyChoiceValue(const Caption:string):string;
function GlobalHotkeyChoiceCaption(const Value:string):string;
function ValidateToolsConfig(const C: TDesktopToolsConfig; out ErrorText: string): Boolean;
function ToolsRoot: string;
function OcrComponentsReady:Boolean;
implementation
uses LiveAddressUtils;
var CachedHotkeyChoices:TStringList;

function GlobalHotkeyChoiceCaption(const Value:string):string;
begin if Trim(Value)=''then Result:=Tr('停用')else Result:=Value;end;
function GlobalHotkeyChoiceValue(const Caption:string):string;
begin if Caption=Tr('停用')then Result:=''else Result:=Trim(Caption);end;
procedure GlobalHotkeyChoices(Items:TStrings;const Current:string);
const Prefixes:array[0..7]of string=('','Ctrl+','Alt+','Shift+','Ctrl+Alt+','Ctrl+Shift+','Alt+Shift+','Ctrl+Alt+Shift+');
var P,N:Integer;C:Char;M,K:UINT;Choice:string;
  procedure Add(const Value:string);
  begin if ParseHotkey(Value,M,K)then CachedHotkeyChoices.Add(Value);end;
begin
  // Only the immutable candidates are cached. Each form owns its selection and
  // any legacy custom chord, so opening another workspace cannot change it.
  if CachedHotkeyChoices=nil then begin
    CachedHotkeyChoices:=TStringList.Create;CachedHotkeyChoices.Add('');
    for P:=Low(Prefixes)to High(Prefixes)do begin
      // Offer keys present on ordinary keyboards. Keep the parser's legacy
      // F13..F24 support separate from the user-facing preset list.
      for N:=1 to 12 do if N<>12 then Add(Prefixes[P]+'F'+IntToStr(N));
      Add(Prefixes[P]+'PrintScreen');
    end;
    for P:=1 to 5 do for C:='A'to 'Z'do Add(Prefixes[P]+C);
    for P:=1 to 3 do for C:='0'to '9'do Add(Prefixes[P]+C);
  end;
  Items.BeginUpdate;
  try
    Items.Assign(CachedHotkeyChoices);Items[0]:=Tr('停用');Choice:=GlobalHotkeyChoiceCaption(Current);
    // Preserve the exact saved spelling/order, including Win combinations.
    // An invalid legacy value remains visible for the existing validation.
    if Items.IndexOf(Choice)<0 then Items.Add(Choice);
  finally Items.EndUpdate;end;
end;
function UTF8Value(const Value:UnicodeString):string;
var Encoded:UTF8String;
begin Encoded:=UTF8Encode(Value);SetLength(Result,Length(Encoded));if Length(Encoded)>0 then Move(Encoded[1],Result[1],Length(Encoded));SetCodePage(RawByteString(Result),CP_UTF8,False);end;
function ExecutableDirectory:string;
var Path:UnicodeString;N:DWORD;
begin
  SetLength(Path,32768);N:=GetModuleFileNameW(0,PWideChar(Path),Length(Path));
  if(N=0)or(N>=DWORD(Length(Path)))then RaiseLastOSError;SetLength(Path,N);
  Result:=ExtractFilePath(UTF8Value(Path));
end;
function UTF8FileExists(const Path:string):Boolean;
var W:UnicodeString;A:DWORD;
begin W:=UTF8Decode(Path);A:=GetFileAttributesW(PWideChar(W));Result:=(A<>INVALID_FILE_ATTRIBUTES)and((A and FILE_ATTRIBUTE_DIRECTORY)=0);end;
function UserProfileDirectory:string;
var Value:UnicodeString;N:DWORD;
begin N:=GetEnvironmentVariableW('USERPROFILE',nil,0);if N=0 then Exit('');SetLength(Value,N);N:=GetEnvironmentVariableW('USERPROFILE',PWideChar(Value),Length(Value));SetLength(Value,N);Result:=UTF8Value(Value);end;
function AbsoluteUTF8Path(const Path:string):string;
var W,Full:UnicodeString;N:DWORD;Part:PWideChar;
begin W:=UTF8Decode(Path);Part:=nil;N:=GetFullPathNameW(PWideChar(W),0,nil,Part);if N=0 then RaiseLastOSError;SetLength(Full,N);N:=GetFullPathNameW(PWideChar(W),Length(Full),PWideChar(Full),Part);if N=0 then RaiseLastOSError;SetLength(Full,N);Result:=UTF8Value(Full);end;
function ToolsRoot: string;
var Candidate,Parent:string; I:Integer;
begin
  Result := ExcludeTrailingPathDelimiter(ExecutableDirectory);
  Candidate:=Result;
  for I:=0 to 3 do
  begin
    if UTF8FileExists(Candidate+'\tools\setup-runtime.ps1')or
      UTF8FileExists(Candidate+'\assets\clocks.json')then Exit(Candidate);
    Parent:=ExtractFileDir(Candidate); if Parent=Candidate then Break; Candidate:=Parent;
  end;
end;
function OcrComponentsReady:Boolean;
begin
  Result:=UTF8FileExists(ToolsRoot+'\runtime\ocr\YoutmdOCR.dll')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\onnxruntime.dll')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\msvcp140.dll')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\msvcp140_1.dll')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\vcruntime140.dll')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\vcruntime140_1.dll')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\models\ch_PP-OCRv4_det_infer.onnx')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\models\ch_ppocr_mobile_v2.0_cls_infer.onnx')and
    UTF8FileExists(ToolsRoot+'\runtime\ocr\models\ch_PP-OCRv4_rec_infer.onnx');
end;
function LoadToolsConfig: TDesktopToolsConfig;
var I: TJsonSettings; Base,PauseDefault: string;AudioSource:Integer;
begin
  Base := UserProfileDirectory;
  I := TJsonSettings.Create('tools');
  try
    Result.ScreenshotKey := I.ReadString('Screenshot','Hotkey','F1');
    Result.SaveScreenshotHistory:=I.ReadBool('Screenshot','SaveHistory',True);
    Result.RecordKey := I.ReadString('Recording','Hotkey','F2');
    Result.LiveKey := I.ReadString('Live','Hotkey','F3');
    Result.RecordStopKey:=I.ReadString('Recording','StopHotkey',Result.RecordKey);
    Result.LiveStopKey:=I.ReadString('Live','StopHotkey',Result.LiveKey);
    PauseDefault:='Ctrl+F2';
    if HotkeysEqual(PauseDefault,Result.ScreenshotKey)or HotkeysEqual(PauseDefault,Result.RecordKey)or
      HotkeysEqual(PauseDefault,Result.RecordStopKey)or HotkeysEqual(PauseDefault,Result.LiveKey)or HotkeysEqual(PauseDefault,Result.LiveStopKey)then PauseDefault:='';
    Result.RecordPauseKey:=I.ReadString('Recording','PauseHotkey',PauseDefault);
    Result.ScreenshotDir := I.ReadString('Screenshot','Directory',Base + '\Pictures\OffWorkCountdown');
    Result.RecordDir := I.ReadString('Recording','Directory',Base + '\Videos\OffWorkCountdown');
    if IsPortableMode then
    begin
      Base:=ExtractFilePath(ExtractFileDir(ConfigFileName));
      Result.ScreenshotDir:=I.ReadString('Screenshot','Directory',Base+'screenshots');
      Result.RecordDir:=I.ReadString('Recording','Directory',Base+'recordings');
      if (Copy(Result.ScreenshotDir,2,1)<>':')and(Copy(Result.ScreenshotDir,1,1)<>'\') then Result.ScreenshotDir:=AbsoluteUTF8Path(Base+Result.ScreenshotDir);
      if (Copy(Result.RecordDir,2,1)<>':')and(Copy(Result.RecordDir,1,1)<>'\') then Result.RecordDir:=AbsoluteUTF8Path(Base+Result.RecordDir);
    end;
    Result.LiveDrawingDir:=I.ReadString('Live','DrawingDirectory',IncludeTrailingPathDelimiter(Result.ScreenshotDir)+'live-drawings');
    if IsPortableMode and(Result.LiveDrawingDir<>'')and(Copy(Result.LiveDrawingDir,2,1)<>':')and(Copy(Result.LiveDrawingDir,1,1)<>'\')then Result.LiveDrawingDir:=AbsoluteUTF8Path(Base+Result.LiveDrawingDir);
    Result.LiveDrawingAutoSave:=I.ReadBool('Live','DrawingAutoSave',True);
    Result.RecordFPS := I.ReadInteger('Recording','FPS',30);
    if (Result.RecordFPS < 1) or (Result.RecordFPS > 240) then Result.RecordFPS := 30;
    Result.RecordCursor := I.ReadBool('Recording','Cursor',True);
    AudioSource:=I.ReadInteger('Recording','AudioSource',0);
    if AudioSource in[0..3]then Result.RecordAudio:=TRecordingAudioSource(AudioSource)else Result.RecordAudio:=rasNone;
    Result.LiveFPS := I.ReadInteger('Live','FPS',15);
    if (Result.LiveFPS < 1) or (Result.LiveFPS > 240) then Result.LiveFPS := 15;
    Result.LivePort := I.ReadInteger('Live','Port',8765);
    if (Result.LivePort < 1024) or (Result.LivePort > 65535) then Result.LivePort := 8765;
    Result.LiveQuality := I.ReadInteger('Live','Quality',75);
    if (Result.LiveQuality < 30) or (Result.LiveQuality > 95) then Result.LiveQuality := 75;
    Result.LiveMaxViewers:=I.ReadInteger('Live','MaxViewers',10);
    Result.LiveRemoteControl:=I.ReadBool('Live','RemoteControl',False);
    Result.LivePasteAllowed:=I.ReadBool('Live','PasteAllowed',False);
    Result.LiveAddress:=I.ReadString('Live','Address','');
    Result.LiveAccessKey:=I.ReadString('Live','AccessKey','');
    if (Result.LiveMaxViewers<1)or(Result.LiveMaxViewers>100) then Result.LiveMaxViewers:=10;
  finally I.Free; end;
end;
procedure SaveToolsConfig(const C: TDesktopToolsConfig);
var I: TJsonSettings; ShotDir,RecordDir,DrawDir,Base: string;
begin
  ShotDir:=C.ScreenshotDir; RecordDir:=C.RecordDir;DrawDir:=C.LiveDrawingDir; Base:=ExtractFilePath(ExtractFileDir(ConfigFileName));
  if IsPortableMode then
  begin
    if SameText(Copy(ShotDir,1,Length(Base)),Base) then ShotDir:=ExtractRelativePath(Base,ShotDir);
    if SameText(Copy(RecordDir,1,Length(Base)),Base) then RecordDir:=ExtractRelativePath(Base,RecordDir);
    if SameText(Copy(DrawDir,1,Length(Base)),Base)then DrawDir:=ExtractRelativePath(Base,DrawDir);
  end;
  I := TJsonSettings.Create('tools');
  try
    I.WriteString('Screenshot','Hotkey',C.ScreenshotKey);
    I.WriteBool('Screenshot','SaveHistory',C.SaveScreenshotHistory);
    I.WriteString('Screenshot','Directory',ShotDir);
    I.WriteString('Recording','Hotkey',C.RecordKey);
    I.WriteString('Recording','StopHotkey',C.RecordStopKey);
    I.WriteString('Recording','PauseHotkey',C.RecordPauseKey);
    I.WriteString('Recording','Directory',RecordDir);
    I.WriteInteger('Recording','FPS',C.RecordFPS);
    I.WriteBool('Recording','Cursor',C.RecordCursor);
    I.WriteInteger('Recording','AudioSource',Ord(C.RecordAudio));
    I.WriteString('Live','Hotkey',C.LiveKey);
    I.WriteString('Live','StopHotkey',C.LiveStopKey);
    I.WriteInteger('Live','FPS',C.LiveFPS);
    I.WriteInteger('Live','Port',C.LivePort);
    I.WriteInteger('Live','Quality',C.LiveQuality);
    I.WriteInteger('Live','MaxViewers',C.LiveMaxViewers);
    I.WriteBool('Live','RemoteControl',C.LiveRemoteControl);
    I.WriteBool('Live','PasteAllowed',C.LivePasteAllowed);
    I.WriteString('Live','Address',C.LiveAddress);
    I.WriteString('Live','AccessKey',C.LiveAccessKey);
    I.WriteString('Live','DrawingDirectory',DrawDir);
    I.WriteBool('Live','DrawingAutoSave',C.LiveDrawingAutoSave);
    I.UpdateFile;
  finally I.Free; end;
end;
function ParseHotkey(const Text: string; out Modifiers, Key: UINT): Boolean;
var Parts: TStringList; S: string; I, N: Integer; Flag: UINT;
begin
  Modifiers := 0; Key := 0; Result := False;
  Parts := TStringList.Create;
  try
    Parts.StrictDelimiter := True; Parts.Delimiter := '+';
    Parts.DelimitedText := UpperCase(StringReplace(Trim(Text),' ','',[rfReplaceAll]));
    for I := 0 to Parts.Count - 1 do
    begin
      S := Parts[I]; Flag := 0;
      if (S = 'CTRL') or (S = 'CONTROL') then Flag := MOD_CONTROL
      else if S = 'ALT' then Flag := MOD_ALT
      else if S = 'SHIFT' then Flag := MOD_SHIFT
      else if S = 'WIN' then Flag := MOD_WIN;
      if Flag <> 0 then
      begin if (Modifiers and Flag) <> 0 then Exit; Modifiers := Modifiers or Flag; Continue; end;
      if Key <> 0 then Exit;
      if (Length(S) = 1) and (S[1] in ['A'..'Z','0'..'9']) then Key := Ord(S[1])
      else if (Length(S) >= 2) and (S[1] = 'F') and
        TryStrToInt(Copy(S,2,Length(S)),N) and (N >= 1) and (N <= 24) and (N <> 12) then Key := VK_F1 + N - 1
      else if (S = 'PRINTSCREEN') or (S = 'PRTSC') then Key := VK_SNAPSHOT
      else Exit;
    end;
    Result := Key <> 0;
  finally Parts.Free; end;
end;
function HotkeyMenuCaption(const Title,Hotkey:string):string;
var Modifiers,Key:UINT; DisplayKey:string;
begin
  Result:=Title;
  if not ParseHotkey(Hotkey,Modifiers,Key) then Exit;
  DisplayKey:='';
  if (Modifiers and MOD_CONTROL)<>0 then DisplayKey:=DisplayKey+'Ctrl+';
  if (Modifiers and MOD_ALT)<>0 then DisplayKey:=DisplayKey+'Alt+';
  if (Modifiers and MOD_SHIFT)<>0 then DisplayKey:=DisplayKey+'Shift+';
  if (Modifiers and MOD_WIN)<>0 then DisplayKey:=DisplayKey+'Win+';
  if (Key>=VK_F1)and(Key<=VK_F24) then DisplayKey:=DisplayKey+'F'+IntToStr(Key-VK_F1+1)
  else if Key=VK_SNAPSHOT then DisplayKey:=DisplayKey+'PrintScreen'
  else DisplayKey:=DisplayKey+Chr(Key);
  Result:=Title+#9+DisplayKey;
end;
function HotkeysEqual(const A,B:string):Boolean;
var AM,AK,BM,BK:UINT;
begin Result:=ParseHotkey(A,AM,AK)and ParseHotkey(B,BM,BK)and(AM=BM)and(AK=BK);end;
function ValidateToolsConfig(const C: TDesktopToolsConfig; out ErrorText: string): Boolean;
const Names:array[0..5]of string=('截屏','开始录屏','停止录屏','暂停 / 继续录屏','开始直播','停止直播');
var M, K: array[0..5] of UINT; I, J: Integer; Keys: array[0..5] of string;
begin
  Result := False; ErrorText := ''; Keys[0] := C.ScreenshotKey; Keys[1] := C.RecordKey;Keys[2]:=C.RecordStopKey;Keys[3]:=C.RecordPauseKey;Keys[4]:=C.LiveKey;Keys[5]:=C.LiveStopKey;
  for I := 0 to 5 do
  begin
    M[I]:=0;K[I]:=0;if Trim(Keys[I])=''then Continue;
    if not ParseHotkey(Keys[I],M[I],K[I]) then
    begin ErrorText := Tr('快捷键请填写 F1、F2、F3 或 Ctrl+Alt+A 等形式；F12 为系统保留键。'); Exit; end;
    for J := 0 to I - 1 do if (K[J]<>0)and(M[I] = M[J]) and (K[I] = K[J]) then
    begin
      if((I=2)and(J=1))or((I=5)and(J=4))then Continue;
      ErrorText:=Format(Tr('快捷键冲突：%s 与 %s。只有同一功能的开始和停止可以共用快捷键。'),[Tr(Names[J]),Tr(Names[I])]);Exit;
    end;
  end;
  if (Trim(C.ScreenshotDir) = '') or (Trim(C.RecordDir) = '') then
  begin ErrorText := Tr('请选择截图和录屏保存目录。'); Exit; end;
  if C.LiveDrawingAutoSave and((Trim(C.LiveDrawingDir)='')or(Pos(#0,C.LiveDrawingDir)>0))then begin ErrorText:=Tr('请选择绘制截图目录。');Exit;end;
  if (C.RecordFPS < 1) or (C.RecordFPS > 240) or (C.LiveFPS < 1) or (C.LiveFPS > 240) then
  begin ErrorText := Tr('请检查帧率设置。'); Exit; end;
  if (C.LivePort < 1024) or (C.LivePort > 65535) then
  begin ErrorText := Tr('直播端口需要在 1024 到 65535 之间。'); Exit; end;
  if (C.LiveQuality < 30) or (C.LiveQuality > 95) then
  begin ErrorText := Tr('直播画质需要在 30 到 95 之间。'); Exit; end;
  if (C.LiveMaxViewers<1)or(C.LiveMaxViewers>100) then
  begin ErrorText:=Tr('观看人数上限需要在 1 到 100 之间。'); Exit; end;
  if not ValidLiveAccessKey(C.LiveAccessKey)then
  begin ErrorText:=Tr('访问密钥最多 64 位，仅支持字母、数字或 - _ . ~；留空不设密码');Exit;end;
  Result := True;
end;
finalization
  CachedHotkeyChoices.Free;
end.
