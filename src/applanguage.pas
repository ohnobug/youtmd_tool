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
// Translate existing UI text from a known previous language. Data fields must
// not call this; they retain the user's original text.
function TrFrom(const Value:string;SourceLanguage:TAppLanguage):string;
function UITranslationSource(const Value:string;SourceLanguage:TAppLanguage):string;
function TrFormat(const Source:string;const Args:array of const):string;
function TranslationCount:Integer;
implementation
uses ConfigStore,fpjson;
type TTranslationRow=record Source:string;Values:array[1..6]of string;end;
{$I translations.inc}
var ActiveLanguage:TAppLanguage=alSimplifiedChinese;PreferenceValue:string='system';Keys:TStringList;
threadvar RecentUISource,RecentUIValue:string;
procedure EnsureKeys;forward;
function TranslateBetween(const Value:string;SourceLanguage,TargetLanguage:TAppLanguage):string;forward;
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
begin
 // Publish a language only after the immutable dictionary is ready. Native
 // HTTP workers can also call Tr while the UI changes language at runtime.
 EnsureKeys;PreferenceValue:=NormalizeLanguagePreference(Preference);ActiveLanguage:=ResolveLanguage(PreferenceValue,NativeUserUILanguage);
end;
procedure InitializeApplicationLanguage;
begin SelectApplicationLanguage(SavedLanguagePreference);end;
function CurrentLanguage:TAppLanguage;begin Result:=ActiveLanguage;end;
function CurrentLanguageCode:string;begin Result:=LanguageCodes[ActiveLanguage];end;
function CurrentLanguagePreference:string;begin Result:=PreferenceValue;end;
function ProductName:string;
begin Result:='Youtmd';end;
function IsProductBrand(const Value:string):Boolean;
begin
 Result:=(Value='Youtmd')or(Value='YOUTMD')or(Value='妮挺萌哒')or
   (Value='妮挺萌嗒')or(Value='办工具王')or(Value='要你命3000');
end;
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
 try
 Result:=Source;if IsProductBrand(Source)then Exit(ProductName);
 if(ActiveLanguage=alSimplifiedChinese)or(Source='')then Exit;EnsureKeys;I:=Keys.IndexOf(Source);if I<0 then Exit;
 Row:=PtrUInt(Keys.Objects[I])-1;Result:=TranslationRows[Row].Values[Ord(ActiveLanguage)];if Result=''then Result:=Source;
 finally RecentUISource:=Source;RecentUIValue:=Result;end;
end;
function UITranslationSource(const Value:string;SourceLanguage:TAppLanguage):string;
var I,J:Integer;Parts,Originals:TStringList;OldText:string;
begin
 if IsProductBrand(Value)then Exit(ProductName);
 if Value=RecentUIValue then Exit(RecentUISource);Result:=Value;if SourceLanguage=alSimplifiedChinese then Exit;
 Parts:=TStringList.Create;Originals:=TStringList.Create;
 try
  Parts.StrictDelimiter:=True;Parts.Delimiter:='|';Originals.StrictDelimiter:=True;Originals.Delimiter:='|';
  for I:=Low(TranslationRows)to High(TranslationRows)do begin
   OldText:=TranslationRows[I].Values[Ord(SourceLanguage)];if OldText=''then OldText:=TranslationRows[I].Source;
   if Value=OldText then Exit(TranslationRows[I].Source);
   if Pos('|',TranslationRows[I].Source)>0 then begin Parts.DelimitedText:=OldText;Originals.DelimitedText:=TranslationRows[I].Source;
    if Parts.Count=Originals.Count then for J:=0 to Parts.Count-1 do if Value=Parts[J]then Exit(Originals[J]);end;
  end;
 finally Parts.Free;Originals.Free;end;
 Result:=TranslateBetween(Value,SourceLanguage,alSimplifiedChinese);
end;
function TranslateBetween(const Value:string;SourceLanguage,TargetLanguage:TAppLanguage):string;
var I,J,N:Integer;OldText,NewText,BestOld,BestNew:string;OldParts,NewParts:TStringList;ASCIIOnly:Boolean;
 function TextFor(Row:Integer;Language:TAppLanguage):string;
 begin if Language=alSimplifiedChinese then Result:=TranslationRows[Row].Source
  else begin Result:=TranslationRows[Row].Values[Ord(Language)];if Result=''then Result:=TranslationRows[Row].Source;end;end;
 function Formatted(const Pattern,Target,Text:string;out Answer:string):Boolean;
 var Parts,Args:TStringList;Specs:string;P,K,Start,Count,AtPos,NextAt,LiteralSize:Integer;Literal,Argument:string;Number:Int64;Spec:Char;
  function Token(const S:string;var At:Integer;out Kind:Char):Boolean;
  begin
   Inc(At);while(At<=Length(S))and(S[At]in['0'..'9','-','.'])do Inc(At);
   Result:=(At<=Length(S))and(S[At]in['d','u','s']);if Result then begin Kind:=S[At];Inc(At);end;
  end;
 begin
  Result:=False;if(Pos('%',Pattern)=0)or(Length(Text)>8192)then Exit;
  Parts:=TStringList.Create;Args:=TStringList.Create;
  try
   P:=1;Literal:='';Specs:='';LiteralSize:=0;
   while P<=Length(Pattern)do begin
    if Pattern[P]<>'%'then begin Literal:=Literal+Pattern[P];Inc(P);Continue;end;
    if(P<Length(Pattern))and(Pattern[P+1]='%')then begin Literal:=Literal+'%';Inc(P,2);Continue;end;
    if not Token(Pattern,P,Spec)then Exit;Parts.Add(Literal);Inc(LiteralSize,Length(Literal));Literal:='';Specs:=Specs+Spec;
   end;
   Parts.Add(Literal);Inc(LiteralSize,Length(Literal));Count:=Length(Specs);if(Count=0)or(Count>12)or(LiteralSize<3)then Exit;
   AtPos:=1;
   for K:=0 to Count-1 do begin
    Literal:=Parts[K];if Copy(Text,AtPos,Length(Literal))<>Literal then Exit;Inc(AtPos,Length(Literal));
    Start:=AtPos;Literal:=Parts[K+1];
    if Literal=''then begin if K<>Count-1 then Exit;NextAt:=Length(Text)+1;end
    else begin NextAt:=Pos(Literal,Copy(Text,AtPos,MaxInt));if NextAt=0 then Exit;Inc(NextAt,AtPos-1);end;
    Argument:=Copy(Text,Start,NextAt-Start);if(Specs[K+1]in['d','u'])and not TryStrToInt64(Argument,Number)then Exit;
    Args.Add(Argument);AtPos:=NextAt;
   end;
   if Copy(Text,AtPos,MaxInt)<>Parts[Count]then Exit;
   Answer:='';P:=1;K:=0;
   while P<=Length(Target)do begin
    if Target[P]<>'%'then begin Answer:=Answer+Target[P];Inc(P);Continue;end;
    if(P<Length(Target))and(Target[P+1]='%')then begin Answer:=Answer+'%';Inc(P,2);Continue;end;
    if not Token(Target,P,Spec)or(K>=Args.Count)then Exit;Answer:=Answer+Args[K];Inc(K);
   end;
   Result:=K=Args.Count;
  finally Parts.Free;Args.Free;end;
 end;
begin
 Result:=Value;if IsProductBrand(Value)then Exit(ProductName);
 if(Value='')or(SourceLanguage=TargetLanguage)then Exit;
 if SourceLanguage=alSimplifiedChinese then begin
  EnsureKeys;I:=Keys.IndexOf(Value);if I>=0 then Exit(TextFor(PtrUInt(Keys.Objects[I])-1,TargetLanguage));
  // Raw hotkeys, addresses and numeric readouts have no Chinese source text.
  ASCIIOnly:=True;for I:=1 to Length(Value)do if Ord(Value[I])>=128 then begin ASCIIOnly:=False;Break;end;
  if ASCIIOnly then Exit;
 end;
 // Exact messages and individual items from catalog entries such as A|B|C.
 OldParts:=TStringList.Create;NewParts:=TStringList.Create;
 try
  OldParts.StrictDelimiter:=True;OldParts.Delimiter:='|';NewParts.StrictDelimiter:=True;NewParts.Delimiter:='|';
  for I:=Low(TranslationRows)to High(TranslationRows)do begin
   OldText:=TextFor(I,SourceLanguage);NewText:=TextFor(I,TargetLanguage);
   if Value=OldText then Exit(NewText);
   if Pos('|',TranslationRows[I].Source)>0 then begin
    OldParts.DelimitedText:=OldText;NewParts.DelimitedText:=NewText;
    if OldParts.Count=NewParts.Count then for J:=0 to OldParts.Count-1 do if Value=OldParts[J]then Exit(NewParts[J]);
   end;
  end;
  for I:=Low(TranslationRows)to High(TranslationRows)do
   if Formatted(TextFor(I,SourceLanguage),TextFor(I,TargetLanguage),Value,NewText)then Exit(NewText);
  // Composite hints and counters concatenate translated fragments with data.
  // Only explicit separator-ending prefixes qualify; never rewrite user text.
  BestOld:='';BestNew:='';
  for I:=Low(TranslationRows)to High(TranslationRows)do begin
   OldText:=TextFor(I,SourceLanguage);N:=Length(OldText);
   if(N>Length(BestOld))and(N<Length(Value))and(N>1)and
    ((OldText[N]in[' ',':',#10])or((N>=3)and(Copy(OldText,N-2,3)='：'))or(Value[N+1]in[' ',#9,#10,#13]))and(Copy(Value,1,N)=OldText)then begin BestOld:=OldText;BestNew:=TextFor(I,TargetLanguage);end;
  end;
  if BestOld<>''then Exit(BestNew+TranslateBetween(Copy(Value,Length(BestOld)+1,MaxInt),SourceLanguage,TargetLanguage));
  for I:=Low(TranslationRows)to High(TranslationRows)do begin
   OldText:=TextFor(I,SourceLanguage);N:=Length(OldText);
   if(N>Length(BestOld))and(N<Length(Value))and(N>1)and(OldText[1]in[' ',#10])and(Copy(Value,Length(Value)-N+1,MaxInt)=OldText)then begin BestOld:=OldText;BestNew:=TextFor(I,TargetLanguage);end;
  end;
  if BestOld<>''then Result:=TranslateBetween(Copy(Value,1,Length(Value)-Length(BestOld)),SourceLanguage,TargetLanguage)+BestNew;
 finally OldParts.Free;NewParts.Free;end;
end;
function TrFrom(const Value:string;SourceLanguage:TAppLanguage):string;
begin Result:=TranslateBetween(Value,SourceLanguage,CurrentLanguage);end;
function TrFormat(const Source:string;const Args:array of const):string;
begin Result:=Format(Tr(Source),Args);RecentUIValue:=Result;RecentUISource:=Format(Source,Args);end;
finalization
 Keys.Free;
end.
