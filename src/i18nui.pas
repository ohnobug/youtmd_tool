unit I18nUI;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Controls,Forms,AppLanguage;
procedure LocalizeUI(Root:TWinControl);
procedure InitializeDialogLanguage;
function HasRTLText(const Value:string):Boolean;
implementation
uses StdCtrls,ComCtrls,Menus,TypInfo,Graphics,Translations,V16Style;
type
 TControlAccess=class(TControl);
function HasRTLText(const Value:string):Boolean;
var Text:UnicodeString;I:Integer;
begin
 Text:=UTF8Decode(Value);for I:=1 to Length(Text)do if(Ord(Text[I])>=$590)and(Ord(Text[I])<=$8ff)then Exit(True);Result:=False;
end;
procedure LocalizeUI(Root:TWinControl);
var Seen:TFPList;
 procedure TextProperty(C:TComponent;const Name:string);
 var P:PPropInfo;Value,Translated:string;
 begin
  P:=GetPropInfo(C,Name);if(P=nil)or not(P^.PropType^.Kind in[tkSString,tkLString,tkAString,tkWString,tkUString])then Exit;
  Value:=GetStrProp(C,P);Translated:=Tr(Value);if Translated<>Value then SetStrProp(C,P,Translated);
 end;
 procedure Menu(M:TMenuItem);
 var I:Integer;
 begin M.Caption:=Tr(M.Caption);M.Hint:=Tr(M.Hint);for I:=0 to M.Count-1 do Menu(M.Items[I]);end;
 procedure Visit(C:TControl);
 var I,Selected:Integer;Combo:TComboBox;Font:TFont;Rows:TStrings;S:string;Updating:Boolean;
 begin
  if Seen.IndexOf(C)>=0 then Exit;Seen.Add(C);
  TextProperty(C,'Caption');TextProperty(C,'Hint');TextProperty(C,'TextHint');
  if C is TLabel then TLabel(C).ShowAccelChar:=False;
  Font:=TControlAccess(C).Font;
  if SameText(Font.Name,'Microsoft YaHei UI')or SameText(Font.Name,'Microsoft JhengHei UI')or SameText(Font.Name,'Segoe UI')then Font.Name:=UIFontName;
  if C is TComboBox then begin
   Combo:=TComboBox(C);
   if(Pos('Font',Combo.Name)=0)and(Combo.Name<>'ApplicationLanguage')then begin
    Selected:=Combo.ItemIndex;Rows:=Combo.Items;Updating:=False;
    try for I:=0 to Rows.Count-1 do begin S:=Tr(Rows[I]);if S<>Rows[I]then begin if not Updating then begin Rows.BeginUpdate;Updating:=True;end;Rows[I]:=S;end;end;
    if Updating then Combo.ItemIndex:=Selected;finally if Updating then Rows.EndUpdate;end;
   end;
  end;
  if C is TListView then for I:=0 to TListView(C).Columns.Count-1 do TListView(C).Columns[I].Caption:=Tr(TListView(C).Columns[I].Caption);
  if C is TV16Segments then begin Rows:=TV16Segments(C).Items;for I:=0 to Rows.Count-1 do Rows[I]:=Tr(Rows[I]);end;
  if RightToLeftLanguage then begin
   TControlAccess(C).ParentBiDiMode:=False;
   if((C is TCustomEdit)and not HasRTLText(TCustomEdit(C).Text))or
     ((C is TLabel)and not HasRTLText(TLabel(C).Caption))then TControlAccess(C).BiDiMode:=bdLeftToRight
   else TControlAccess(C).BiDiMode:=bdRightToLeftReadingOnly;
   if(C is TLabel)and(TLabel(C).Alignment=taLeftJustify)then TLabel(C).Alignment:=taRightJustify;
   // Preserve the native layout coordinates. Reading direction belongs to
   // text and input controls, not a second geometry pass over live pages.
  end;
  if C is TWinControl then begin
   for I:=0 to C.ComponentCount-1 do if C.Components[I]is TMenu then Menu(TMenu(C.Components[I]).Items);
   for I:=0 to TWinControl(C).ControlCount-1 do Visit(TWinControl(C).Controls[I]);
  end;
 end;
begin
 if(Root=nil)or(CurrentLanguage=alSimplifiedChinese)then Exit;
 Seen:=TFPList.Create;try Visit(Root);finally Seen.Free;end;
end;
procedure InitializeDialogLanguage;
const Originals:array[0..17]of string=('&OK','OK','Cancel','&Cancel','&Yes','Yes','&No','No','Error','Warning','Information','Confirm','Confirmation','&Abort','&Retry','&Ignore','&Help','Close');
 Sources:array[0..17]of string=('确定','确定','取消','取消','是','是','否','否','错误','警告','信息','确认','确认','中止','重试','忽略','帮助','关闭');
var PO:TPOFile;Text:string;I:Integer;
 function Quote(const S:string):string;
 begin Result:=StringReplace(StringReplace(S,'\','\\',[rfReplaceAll]),'"','\"',[rfReplaceAll]);end;
begin
 PO:=TPOFile.Create(True);
 try
  Text:='msgid ""'+#10+'msgstr ""'+#10+'"Content-Type: text/plain; charset=UTF-8\n"'+#10#10;
  for I:=0 to High(Originals)do Text:=Text+'#: youtmd.dialog.'+IntToStr(I)+#10+'msgid "'+Quote(Originals[I])+'"'+#10+'msgstr "'+Quote(Tr(Sources[I]))+'"'+#10#10;
  PO.ReadPOText(Text);TranslateUnitResourceStrings('LCLStrConsts',PO);
 finally PO.Free;end;
end;
end.
