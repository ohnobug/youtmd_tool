program LanguageTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Classes,SysUtils,Windows,fpjson,AppLanguage,ConfigStore,ToolsConfig;
var Previous,Base,Composite,Source,Discarded:string;O:TJSONObject;L:TAppLanguage;Checks:Integer;Choices:TStringList;
procedure Check(Condition:Boolean;const Detail:string);
begin Inc(Checks);if not Condition then begin WriteLn('FAIL '+Detail);Halt(1);end;WriteLn('PASS '+Detail);end;
begin
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\languages-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
 try
  Check(TranslationCount>=700,'the shipped program has a compiled offline translation catalog');
  Check(SavedLanguagePreference='system','old configurations default to the system language without writing a setting');
  Check(NormalizeLanguagePreference('zh_Hant')='zh-TW','traditional Chinese aliases normalize');
  Check(NormalizeLanguagePreference('en-US')='en','regional English normalizes');
  Check(NormalizeLanguagePreference('ar-EG')='ar','regional Arabic normalizes');
  Check(ResolveLanguage('system',$0804)=alSimplifiedChinese,'mainland system Chinese is simplified');
  Check(ResolveLanguage('system',$0404)=alTraditionalChinese,'Taiwan system Chinese is traditional');
  Check(ResolveLanguage('system',$0c04)=alTraditionalChinese,'Hong Kong system Chinese is traditional');
  Check(ResolveLanguage('system',$0419)=alRussian,'system Russian resolves');
  Check(ResolveLanguage('system',$0c0a)=alSpanish,'system Spanish resolves');
  Check(ResolveLanguage('system',$0411)=alJapanese,'system Japanese resolves');
  Check(ResolveLanguage('system',$0401)=alArabic,'system Arabic resolves');
  Check(ResolveLanguage('system',$040c)=alEnglish,'unsupported system languages fall back to English');
  O:=TJSONObject.Create;try O.Add('future','preserved');SaveConfigValue('application',O);finally O.Free;end;
  O:=TJSONObject.Create;try O.Add('sentinel',123);SaveConfigValue('otherFeature',O);finally O.Free;end;
  for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
   SaveLanguagePreference(LanguageCodes[L]);Check(SavedLanguagePreference=LanguageCodes[L],'language preference persists: '+LanguageCodes[L]);
   SelectApplicationLanguage('zh-CN');InitializeApplicationLanguage;Check(CurrentLanguage=L,'restart restores the selected language: '+LanguageCodes[L]);
   Check(RightToLeftLanguage=(L=alArabic),'only Arabic uses right-to-left reading: '+LanguageCodes[L]);
   if L in[alSimplifiedChinese,alTraditionalChinese]then Check(ProductName='妮挺萌哒','Chinese keeps the original product name')
   else Check(ProductName='YOUTMD','foreign languages display the YOUTMD brand');
   Check(Tr('保存')<>'','save action has a translation: '+LanguageCodes[L]);
   if L<>alSimplifiedChinese then Check(Tr('桌面时钟')<>'桌面时钟','desktop clocks has an independent translation: '+LanguageCodes[L]);
   Check(Tr('custom-user-file-01.png')='custom-user-file-01.png','unknown user content is never rewritten: '+LanguageCodes[L]);
   Check(TrFrom('复制失败，请重试：OpenClipboard',alSimplifiedChinese)=Tr('复制失败，请重试：')+'OpenClipboard','full-width system error prefix changes while OS error details remain intact: '+LanguageCodes[L]);
   Check(TrFrom('5 人观看',alSimplifiedChinese)=TrFormat('%d 人观看',[5]),'existing formatted viewer text relocalizes without changing its value: '+LanguageCodes[L]);
   Check(Pos('12',TrFormat('%d 人观看',[12]))>0,'formatted viewer counts retain their argument: '+LanguageCodes[L]);
   Check(Pos('100',TrFormat('工作日 %d 天 / 周',[100]))>0,'formatted clock labels retain their argument: '+LanguageCodes[L]);
   Choices:=TStringList.Create;
   try
    GlobalHotkeyChoices(Choices,'');Check(Choices[0]=Tr('停用'),'cached hotkey choices use the active language');
    Choices.Delete(0);Check(Choices.IndexOf(Tr('停用'))<0,'hotkey cache keeps exactly one Disabled option');
   finally Choices.Free;end;
  end;
  O:=LoadConfigObject('application');try Check(O.Get('future','')='preserved','saving language preserves other application preferences');finally O.Free;end;
  O:=LoadConfigObject('otherFeature');try Check(O.Get('sentinel',0)=123,'saving language preserves unrelated configuration sections');finally O.Free;end;
  SelectApplicationLanguage('en');Check(Tr('保存')='Save','reviewed English primary action is correct');
  SelectApplicationLanguage('ru');Composite:=Tr('撤销 · ')+'Ctrl+Z';Discarded:=Tr('保存');Source:=UITranslationSource(Composite,alRussian);
  Check(Source='撤销 · Ctrl+Z','source binding reverse-translates an existing foreign composite hint without changing its chord');
  SelectApplicationLanguage('en');Check(TrFrom(Source,alSimplifiedChinese)=Tr('撤销 · ')+'Ctrl+Z','a foreign-first composite hint switches to the next target language');
  SelectApplicationLanguage('ar');Check(Tr('取消')='إلغاء','reviewed Arabic primary action is correct');
 finally SelectApplicationLanguage('zh-CN');SetEnvironmentVariable('LOCALAPPDATA',PChar(Previous));end;
 WriteLn('PASS ',Checks,' language selection, fallback, catalog and unified JSON checks');
end.
