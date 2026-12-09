program LiveAddressTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Windows,Process,LiveAddressUtils,ToolsConfig,ConfigStore,AppConfig,AppLanguage;
var URLs,Interfaces:TStringList;C:TDesktopToolsConfig;Base,Previous,Key,Error:string;Checks,I:Integer;Rejected:Boolean;Child:TProcess;L:TAppLanguage;
const InvalidKeys:array[0..8]of string=('.','..','a/b','a?b','a#b','a%b','with space','中文','xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx');
procedure Check(Value:Boolean;const Text:string);
begin Inc(Checks);if not Value then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
begin
 SetMultiByteConversionCodePage(CP_UTF8);DefaultSystemCodePage:=CP_UTF8;
 if ParamStr(1)='--verify-empty'then begin
  C:=LoadToolsConfig;
  Check(FileExists(ConfigFileName)and(C.LiveAddress='172.20.2.1'),'a fresh process reads the actual persisted parent configuration');
  Check(C.LiveAccessKey='','a fresh process restores the intentionally empty key rather than generating one');
  Halt(0);
 end;
 URLs:=TStringList.Create;Interfaces:=TStringList.Create;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\agent-live-interface\config-'+IntToStr(GetCurrentProcessID));SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 try
  try
   Interfaces.CommaText:='192.168.20.9,172.20.2.1,10.2.3.4,0.0.0.0,127.0.0.1';
   URLs.Add('http://10.2.3.4:18765/Team.Key~_-/');URLs.Add('http://127.0.0.1:18765/Team.Key~_-/');URLs.Add('http://192.168.20.9:18765/Team.Key~_-/');
   Check(ResolveLiveURL(URLs,Interfaces,'','')=URLs[2],'auto address follows shared private-C priority rather than publisher URL order');
   Check(ResolveLiveURL(URLs,Interfaces,'0.0.0.0','')=URLs[2],'all-interface choice advertises the preferred reachable local address');
   Check(ResolveLiveURL(URLs,Interfaces,'127.0.0.1','')=URLs[1],'an explicit loopback interface selects its own live viewing URL');
   Check(ResolveLiveURL(URLs,Interfaces,'172.20.2.1','')='http://172.20.2.1:18765/Team.Key~_-/','a newly available NIC reuses the actual live port and current public key without restarting');
   Check(ResolveLiveURL(URLs,Interfaces,'192.168.99.99',URLs[2])='','unavailable selected NIC never falls back to copying the old IP');
   Check(LivePreviewURL(Interfaces,'0.0.0.0',8765,'stable-key')='http://192.168.20.9:8765/stable-key/','a wildcard preview uses the assigned preferred NIC without a running publisher');
   Check((LivePublicPath('')='/')and(LivePublicPath('Team.Key~_-')='/Team.Key~_-/'),'an empty public key has exactly the root path while custom keys retain their path');
   Check(LivePreviewURL(Interfaces,'0.0.0.0',8765,'')='http://192.168.20.9:8765/','an empty preview key produces a directly copyable root URL');
   Interfaces.CommaText:='0.0.0.0,127.0.0.1';
   Check(ResolveLiveURL(URLs,Interfaces,'0.0.0.0',URLs[2])='','losing all real NICs never revives the previous publisher IP');
   Check(LivePreviewURL(Interfaces,'',8765,'stable-key')='','automatic preview cannot pretend loopback is phone-reachable');
   Check(LivePreviewURL(Interfaces,'127.0.0.1',8765,'stable-key')='http://127.0.0.1:8765/stable-key/','an explicitly selected loopback remains available for local previews');
   Check(LiveURLAddress('javascript:alert(1)')='','non-HTTP addresses are never viewing links');
   Check(LiveURLAddress('http://user:pass@192.168.1.1/key/')='','viewing addresses with credentials are rejected');
   Check(LiveURLAddress('http://192.168.1.1/'+#10+'x')='','control characters cannot enter copied live URLs');
   Check(ValidLiveAccessKey('')and ValidLiveAccessKey('a')and ValidLiveAccessKey(StringOfChar('a',64))and ValidLiveAccessKey('A-z_0.9~'),'password-free and every URL-safe key character are supported within the requested range');
   for I:=Low(InvalidKeys)to High(InvalidKeys)do begin
    Check(not ValidLiveAccessKey(InvalidKeys[I]),'invalid public path key is rejected '+IntToStr(I));Rejected:=False;
    try LivePublicPath(InvalidKeys[I]);except on E:EConvertError do Rejected:=True;end;
    Check(Rejected,'the shared public-path builder cannot bypass key validation '+IntToStr(I));
   end;
   Key:=RandomLiveAccessKey;Check((Length(Key)=32)and ValidLiveAccessKey(Key,False),'random key is a 32-character GUID hex path');
   Check(DecodeLiveAccessKey('Team.Key%7E_-')='Team.Key~_-','browser URLSearchParams encoding of tilde resolves to the exact public key');
   Check(DecodeLiveAccessKey('%2fescape')='','encoded separators never bypass public-key validation');
   C:=LoadToolsConfig;Check((C.LiveAddress='')and(C.LiveAccessKey=''),'default configuration intentionally keeps password-free access empty');
   C.LiveAddress:='172.20.2.1';C.LiveAccessKey:='Team.Key~_-';SaveToolsConfig(C);C:=LoadToolsConfig;
   Check((C.LiveAddress='172.20.2.1')and(C.LiveAccessKey='Team.Key~_-'),'network interface and custom next-session key persist in the existing config JSON');
   C.LiveAccessKey:='';SaveToolsConfig(C);C:=LoadToolsConfig;
   Check((C.LiveAccessKey='')and ValidateToolsConfig(C,Error),'saving and reloading an empty key neither fills it nor invalidates configuration');
   Child:=TProcess.Create(nil);
   try Child.Executable:=ParamStr(0);Child.Parameters.Add('--verify-empty');Child.Options:=[poWaitOnExit];Child.Execute;
    Check(Child.ExitStatus=0,'a separate restarted process restores the saved interface and empty password-free key');
   finally Child.Free;end;
   C.LiveAccessKey:='bad/key';Check(not ValidateToolsConfig(C,Error),'the production configuration validator rejects a non-path-safe custom key');
   for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
    SelectApplicationLanguage(LanguageCodes[L]);Error:='';
    Check(not ValidateToolsConfig(C,Error)and(Error=Tr('访问密钥最多 64 位，仅支持字母、数字或 - _ . ~；留空不设密码')),
     'the real key validator explains optional password-free access in '+LanguageCodes[L]);
    try LivePublicPath('..');except on E:EConvertError do Error:=E.Message;end;
    Check(Error=Tr('访问密钥最多 64 位，仅支持字母、数字或 - _ . ~；留空不设密码'),'public-path validation uses the same localized optional-key guidance '+LanguageCodes[L]);
    Check((Tr('留空不设密码')<>'')and((L in[alSimplifiedChinese,alTraditionalChinese])or(Tr('留空不设密码')<>'留空不设密码')),
     'the empty-key hint has a reviewed translation in '+LanguageCodes[L]);
   end;
   WriteLn('PASS ',Checks,' live interface URL and access-key configuration checks');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally URLs.Free;Interfaces.Free;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
