unit AppLanguage;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Windows;
type TAppLanguage=(alSimplifiedChinese,alTraditionalChinese,alEnglish,alRussian,alSpanish,alJapanese,alArabic);
const
 LanguageCodes:array[TAppLanguage]of string=('zh-CN','zh-TW','en','ru','es','ja','ar');
 LanguageNames:array[TAppLanguage]of string=('简体中文','繁體中文','English','Русский','Español','日本語','العربية');
function NormalizeLanguagePreference(const Value:string):string;
function ResolveLanguage(const Preference:string;SystemLanguage:LANGID):TAppLanguage;
procedure InitializeApplicationLanguage;
procedure SelectApplicationLanguage(const Preference:string);
function CurrentLanguage:TAppLanguage;
function CurrentLanguageCode:string;
function CurrentLanguagePreference:string;
function ProductName:string;
function SavedLanguagePreference:string;
procedure SaveLanguagePreference(const Value:string);
function RightToLeftLanguage:Boolean;
function IsRTLText(const Value:string):Boolean;
function UIFontName:string;
function Tr(const Source:string):string;
function TrFormat(const Source:string;const Args:array of const):string;
function TranslationCount:Integer;
implementation
uses ConfigStore,fpjson;
type TTranslationRow=record Source:string;Values:array[1..6]of string;end;
{$I translations.inc}
var ActiveLanguage:TAppLanguage=alSimplifiedChinese;PreferenceValue:string='system';Keys:TStringList;
function NativeUserUILanguage:LANGID;stdcall;external 'kernel32.dll' name 'GetUserDefaultUILanguage';
function NormalizeLanguagePreference(const Value:string):string;
var L:TAppLanguage;S,Base:string;Separator:Integer;
begin
 S:=StringReplace(Trim(Value),'_','-',[rfReplaceAll]);
 for L:=Low(TAppLanguage)to High(TAppLanguage)do if SameText(S,LanguageCodes[L])then Exit(LanguageCodes[L]);
 if SameText(S,'zh-Hant')or SameText(S,'zh-HK')or SameText(S,'zh-MO')then Exit('zh-TW');
 if SameText(S,'zh-Hans')or SameText(S,'zh-SG')or SameText(S,'zh')then Exit('zh-CN');
 Separator:=Pos('-',S);if Separator>0 then begin Base:=Copy(S,1,Separator-1);for L:=alEnglish to alArabic do if SameText(Base,LanguageCodes[L])then Exit(LanguageCodes[L]);end;
 Result:='system';
end;
function ResolveLanguage(const Preference:string;SystemLanguage:LANGID):TAppLanguage;
var L:TAppLanguage;S:string;Primary:Word;
begin
 S:=NormalizeLanguagePreference(Preference);
 for L:=Low(TAppLanguage)to High(TAppLanguage)do if S=LanguageCodes[L]then Exit(L);
 Primary:=SystemLanguage and $3ff;
 case Primary of
  $04:if(SystemLanguage=$0404)or(SystemLanguage=$0c04)or(SystemLanguage=$1404)then Result:=alTraditionalChinese else Result:=alSimplifiedChinese;
  $19:Result:=alRussian;$0a:Result:=alSpanish;$11:Result:=alJapanese;$01:Result:=alArabic;
  else Result:=alEnglish;
 end;
end;
function SavedLanguagePreference:string;
var O:TJSONObject;
begin O:=LoadConfigObject('application');try Result:=NormalizeLanguagePreference(O.Get('language','system'));finally O.Free;end;end;
procedure SaveLanguagePreference(const Value:string);
var O:TJSONObject;N:Integer;
begin
 O:=LoadConfigObject('application');
 try N:=O.IndexOfName('language');if N>=0 then O.Delete(N);O.Add('language',NormalizeLanguagePreference(Value));SaveConfigValue('application',O);finally O.Free;end;
end;
procedure SelectApplicationLanguage(const Preference:string);
begin PreferenceValue:=NormalizeLanguagePreference(Preference);ActiveLanguage:=ResolveLanguage(PreferenceValue,NativeUserUILanguage);end;
procedure InitializeApplicationLanguage;
begin SelectApplicationLanguage(SavedLanguagePreference);end;
function CurrentLanguage:TAppLanguage;begin Result:=ActiveLanguage;end;
function CurrentLanguageCode:string;begin Result:=LanguageCodes[ActiveLanguage];end;
function CurrentLanguagePreference:string;begin Result:=PreferenceValue;end;
function ProductName:string;
begin if CurrentLanguage in[alSimplifiedChinese,alTraditionalChinese]then Result:='妮挺萌哒'else Result:='YOUTMD';end;
function RightToLeftLanguage:Boolean;begin Result:=ActiveLanguage=alArabic;end;
function IsRTLText(const Value:string):Boolean;
var Text:UnicodeString;I:Integer;
begin Text:=UTF8Decode(Value);for I:=1 to Length(Text)do if(Ord(Text[I])>=$590)and(Ord(Text[I])<=$8ff)then Exit(True);Result:=False;end;
function UIFontName:string;
begin case ActiveLanguage of alSimplifiedChinese:Result:='Microsoft YaHei UI';alTraditionalChinese:Result:='Microsoft JhengHei UI';else Result:='Segoe UI';end;end;
function TranslationCount:Integer;begin Result:=Length(TranslationRows);end;
procedure EnsureKeys;
var I:Integer;
begin
 if Keys<>nil then Exit;Keys:=TStringList.Create;Keys.CaseSensitive:=True;Keys.Sorted:=True;
 for I:=Low(TranslationRows)to High(TranslationRows)do Keys.AddObject(TranslationRows[I].Source,TObject(PtrUInt(I+1)));
end;
function Tr(const Source:string):string;
var I,Row:Integer;
begin
 Result:=Source;if(ActiveLanguage=alSimplifiedChinese)or(Source='')then Exit;EnsureKeys;I:=Keys.IndexOf(Source);if I<0 then Exit;
 Row:=PtrUInt(Keys.Objects[I])-1;Result:=TranslationRows[Row].Values[Ord(ActiveLanguage)];if Result=''then Result:=Source;
end;
function TrFormat(const Source:string;const Args:array of const):string;
begin Result:=Format(Tr(Source),Args);end;
finalization
 Keys.Free;
end.
