unit I18nUI;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Controls,Forms,Menus,AppLanguage;
procedure LocalizeUI(Root:TWinControl);
procedure RelocalizeUI(Root:TWinControl;SourceLanguage:TAppLanguage);
procedure RelocalizeMenu(Menu:TMenuItem;SourceLanguage:TAppLanguage);
procedure RelocalizeApplicationUI(SourceLanguage:TAppLanguage);
procedure TrackUITranslation(Component:TComponent;const PropertyName,Source:string);
procedure TrackUIStrings(Component:TComponent;const PropertyName,Source:string;Values:TStrings);
procedure InitializeDialogLanguage;
function HasRTLText(const Value:string):Boolean;
implementation
uses StdCtrls,ComCtrls,ExtCtrls,TypInfo,Graphics,Translations,V16Style,Contnrs;
type
 TControlAccess=class(TControl);
 TUITextBinding=class public Component:TComponent;Key,Source,LastText:string;end;
 TUITextBindings=class(TComponent)
 private Items:TObjectList;
 protected procedure Notification(AComponent:TComponent;Operation:TOperation);override;
 public constructor Create;destructor Destroy;override;
  procedure Track(C:TComponent;const Key,Source:string);
  procedure Bind(C:TComponent;const Key,Source,Value:string);
  function Translate(C:TComponent;const Key,Value:string;SourceLanguage:TAppLanguage):string;
 end;
var Bindings:TUITextBindings;
constructor TUITextBindings.Create;
begin inherited Create(nil);Items:=TObjectList.Create(True);end;
destructor TUITextBindings.Destroy;
begin FreeAndNil(Items);inherited;end;
procedure TUITextBindings.Notification(AComponent:TComponent;Operation:TOperation);
var I:Integer;
begin inherited;if(Operation=opRemove)and(Items<>nil)then for I:=Items.Count-1 downto 0 do if TUITextBinding(Items[I]).Component=AComponent then Items.Delete(I);end;
procedure TUITextBindings.Track(C:TComponent;const Key,Source:string);
var P:PPropInfo;
begin
 P:=GetPropInfo(C,Key);if P<>nil then Bind(C,Key,Source,GetStrProp(C,P));
end;
procedure TUITextBindings.Bind(C:TComponent;const Key,Source,Value:string);
var B:TUITextBinding;I:Integer;
begin
 B:=nil;
 for I:=0 to Items.Count-1 do if(TUITextBinding(Items[I]).Component=C)and(TUITextBinding(Items[I]).Key=Key)then begin B:=TUITextBinding(Items[I]);Break;end;
 if B=nil then begin B:=TUITextBinding.Create;B.Component:=C;B.Key:=Key;Items.Add(B);C.FreeNotification(Self);end;
 B.Source:=Source;B.LastText:=Value;
end;
function TUITextBindings.Translate(C:TComponent;const Key,Value:string;SourceLanguage:TAppLanguage):string;
var B:TUITextBinding;I:Integer;CanonicalLanguage:TAppLanguage;
begin
 B:=nil;for I:=0 to Items.Count-1 do if(TUITextBinding(Items[I]).Component=C)and(TUITextBinding(Items[I]).Key=Key)then begin B:=TUITextBinding(Items[I]);Break;end;
 if(B=nil)or(B.LastText<>Value)then begin
  CanonicalLanguage:=SourceLanguage;
  // Constructors already call Tr for many captions. LocalizeUI also visits
  // untranslated model labels, so recognize both without rebinding an English
  // Disabled option as a literal user value.
  if(SourceLanguage=alSimplifiedChinese)and(CurrentLanguage<>alSimplifiedChinese)then CanonicalLanguage:=CurrentLanguage;
  Bind(C,Key,UITranslationSource(Value,CanonicalLanguage),Value);B:=TUITextBinding(Items[Items.Count-1]);
  for I:=0 to Items.Count-1 do if(TUITextBinding(Items[I]).Component=C)and(TUITextBinding(Items[I]).Key=Key)then begin B:=TUITextBinding(Items[I]);Break;end;
 end;
 Result:=TrFrom(B.Source,alSimplifiedChinese);B.LastText:=Result;
end;
procedure TrackUITranslation(Component:TComponent;const PropertyName,Source:string);
begin if Bindings=nil then Bindings:=TUITextBindings.Create;Bindings.Track(Component,PropertyName,Source);end;
procedure TrackUIStrings(Component:TComponent;const PropertyName,Source:string;Values:TStrings);
var Parts:TStringList;I:Integer;
begin
 if Bindings=nil then Bindings:=TUITextBindings.Create;Parts:=TStringList.Create;
 try Parts.StrictDelimiter:=True;Parts.Delimiter:='|';Parts.DelimitedText:=Source;
  if Parts.Count=Values.Count then for I:=0 to Parts.Count-1 do if Values.Objects[I]=nil then Bindings.Bind(Component,PropertyName+'.'+IntToStr(I),Parts[I],Values[I]);
 finally Parts.Free;end;
end;
function HasRTLText(const Value:string):Boolean;
var Text:UnicodeString;I:Integer;
begin
 Text:=UTF8Decode(Value);for I:=1 to Length(Text)do if(Ord(Text[I])>=$590)and(Ord(Text[I])<=$8ff)then Exit(True);Result:=False;
end;
procedure LocalizeUI(Root:TWinControl);
begin RelocalizeUI(Root,alSimplifiedChinese);end;
procedure RelocalizeMenu(Menu:TMenuItem;SourceLanguage:TAppLanguage);
var I:Integer;
begin
 if Menu=nil then Exit;if Bindings=nil then Bindings:=TUITextBindings.Create;
 Menu.Caption:=Bindings.Translate(Menu,'Caption',Menu.Caption,SourceLanguage);Menu.Hint:=Bindings.Translate(Menu,'Hint',Menu.Hint,SourceLanguage);
 for I:=0 to Menu.Count-1 do RelocalizeMenu(Menu.Items[I],SourceLanguage);
end;
procedure RelocalizeApplicationUI(SourceLanguage:TAppLanguage);
var I:Integer;
begin
 Application.Title:=ProductName;
 for I:=0 to Screen.CustomFormCount-1 do RelocalizeUI(Screen.CustomForms[I],SourceLanguage);
end;
procedure RelocalizeUI(Root:TWinControl;SourceLanguage:TAppLanguage);
var Seen:TFPList;
 procedure TextProperty(C:TComponent;const Name:string);
 var P:PPropInfo;Value,Translated:string;
 begin
  P:=GetPropInfo(C,Name);if(P=nil)or not(P^.PropType^.Kind in[tkSString,tkLString,tkAString,tkWString,tkUString])then Exit;
  Value:=GetStrProp(C,P);if Bindings=nil then Bindings:=TUITextBindings.Create;
  Translated:=Bindings.Translate(C,Name,Value,SourceLanguage);if Translated<>Value then SetStrProp(C,P,Translated);
 end;
 procedure Menu(M:TMenuItem);
 var I:Integer;
  begin RelocalizeMenu(M,SourceLanguage);end;
 procedure Rows(Component:TComponent;const Key:string;R:TStrings);
 var I:Integer;S:string;
 begin
  R.BeginUpdate;try for I:=0 to R.Count-1 do begin
   if R.Objects[I]<>nil then Continue;if Bindings=nil then Bindings:=TUITextBindings.Create;
   S:=Bindings.Translate(Component,Key+'.'+IntToStr(I),R[I],SourceLanguage);if S<>R[I]then R[I]:=S;
  end;finally R.EndUpdate;end;
 end;
 procedure Visit(C:TControl);
 var I,Selected:Integer;Combo:TComboBox;Font:TFont;Change:TNotifyEvent;ListChange:TSelectionChangeEvent;
  GroupClick:TCheckGroupClicked;Checks:array of Boolean;
 begin
  if Seen.IndexOf(C)>=0 then Exit;Seen.Add(C);
  // Caption aliases Text on native edit controls. Never translate user data,
  // including clock labels, names, paths, secrets, OCR and search drafts.
  if not(C is TCustomEdit)and not(C is TComboBox)then TextProperty(C,'Caption');
  TextProperty(C,'Hint');TextProperty(C,'TextHint');
  if C is TLabel then TLabel(C).ShowAccelChar:=False;
  Font:=TControlAccess(C).Font;
  if SameText(Font.Name,'Microsoft YaHei UI')or SameText(Font.Name,'Microsoft JhengHei UI')or SameText(Font.Name,'Segoe UI')then Font.Name:=UIFontName;
  if C is TComboBox then begin
   Combo:=TComboBox(C);
   if(Pos('Font',Combo.Name)=0)and(Combo.Name<>'ApplicationLanguage')and(Combo.Items.IndexOf('Segoe UI')<0)then begin
    Selected:=Combo.ItemIndex;Change:=Combo.OnChange;Combo.OnChange:=nil;
    try
     Rows(C,'Items',Combo.Items);
     // Win32/LCL caches the selection's Text separately. Reassigning an
     // unchanged ItemIndex alone leaves e.g. the old Disabled caption behind.
     Combo.ItemIndex:=Selected;
     if(Selected>=0)and(Selected<Combo.Items.Count)and(Combo.Style=csDropDownList)then Combo.Text:=Combo.Items[Selected];
    finally Combo.OnChange:=Change;end;
   end else if Combo.Name='ApplicationLanguage'then begin
    if Combo.Items.Count>0 then Combo.Items[0]:=Tr('跟随系统');
   end;
  end;
  if C is TListBox then begin
   Selected:=TListBox(C).ItemIndex;ListChange:=TListBox(C).OnSelectionChange;TListBox(C).OnSelectionChange:=nil;
   try Rows(C,'Items',TListBox(C).Items);TListBox(C).ItemIndex:=Selected;finally TListBox(C).OnSelectionChange:=ListChange;end;
  end;
  if C is TTabControl then begin Selected:=TTabControl(C).TabIndex;Change:=TTabControl(C).OnChange;TTabControl(C).OnChange:=nil;
   try Rows(C,'Tabs',TTabControl(C).Tabs);TTabControl(C).TabIndex:=Selected;finally TTabControl(C).OnChange:=Change;end;end;
  if C is TCheckGroup then begin
   SetLength(Checks,TCheckGroup(C).Items.Count);for I:=0 to High(Checks)do Checks[I]:=TCheckGroup(C).Checked[I];
   GroupClick:=TCheckGroup(C).OnItemClick;TCheckGroup(C).OnItemClick:=nil;
   try Rows(C,'Items',TCheckGroup(C).Items);for I:=0 to High(Checks)do TCheckGroup(C).Checked[I]:=Checks[I];finally TCheckGroup(C).OnItemClick:=GroupClick;end;
  end;
  if C is TListView then for I:=0 to TListView(C).Columns.Count-1 do TListView(C).Columns[I].Caption:=TrFrom(TListView(C).Columns[I].Caption,SourceLanguage);
  if C is TV16Segments then Rows(C,'Items',TV16Segments(C).Items);
  if RightToLeftLanguage then begin
   TControlAccess(C).ParentBiDiMode:=False;
   if((C is TCustomEdit)and not HasRTLText(TCustomEdit(C).Text))or
     ((C is TLabel)and not HasRTLText(TLabel(C).Caption))then TControlAccess(C).BiDiMode:=bdLeftToRight
   else TControlAccess(C).BiDiMode:=bdRightToLeftReadingOnly;
   // Preserve the native layout coordinates. Reading direction belongs to
   // text and input controls, not a second geometry pass over live pages.
  end else begin TControlAccess(C).ParentBiDiMode:=False;TControlAccess(C).BiDiMode:=bdLeftToRight;end;
  if C is TWinControl then begin
   for I:=0 to C.ComponentCount-1 do if C.Components[I]is TMenu then Menu(TMenu(C.Components[I]).Items);
   for I:=0 to TWinControl(C).ControlCount-1 do Visit(TWinControl(C).Controls[I]);
  end;C.Invalidate;
 end;
begin
 if(Root=nil)or(SourceLanguage=CurrentLanguage)then Exit;
 Seen:=TFPList.Create;try Visit(Root);finally Seen.Free;end;
end;
procedure InitializeDialogLanguage;
const Originals:array[0..18]of string=('&OK','OK','Cancel','&Cancel','&Yes','Yes','&No','No','Error','Warning','Information','Confirm','Confirmation','&Abort','Abort','&Retry','&Ignore','&Help','Close');
 Sources:array[0..18]of string=('确定','确定','取消','取消','是','是','否','否','错误','警告','信息','确认','确认','中止','中止','重试','忽略','帮助','关闭');
 ExceptionOriginal='%s%sPress OK to ignore and risk data corruption.%sPress Abort to kill the program.';
 ExceptionSource='%s%s点击“{ok}”将忽略错误，但可能造成数据损坏。%s点击“{abort}”将立即终止程序。';
var PO:TPOFile;Text,Boilerplate:string;I:Integer;
 function Quote(const S:string):string;
 begin Result:=StringReplace(StringReplace(S,'\','\\',[rfReplaceAll]),'"','\"',[rfReplaceAll]);end;
begin
 PO:=TPOFile.Create(True);
 try
  Text:='msgid ""'+#10+'msgstr ""'+#10+'"Content-Type: text/plain; charset=UTF-8\n"'+#10#10;
  for I:=0 to High(Originals)do Text:=Text+'#: youtmd.dialog.'+IntToStr(I)+#10+'msgid "'+Quote(Originals[I])+'"'+#10+'msgstr "'+Quote(Tr(Sources[I]))+'"'+#10#10;
  Boilerplate:=StringReplace(StringReplace(Tr(ExceptionSource),'{ok}',Tr('确定'),[rfReplaceAll]),'{abort}',Tr('中止'),[rfReplaceAll]);
  Text:=Text+'#: youtmd.dialog.exception'+#10+'msgid "'+Quote(ExceptionOriginal)+'"'+#10+'msgstr "'+Quote(Boilerplate)+'"'+#10#10;
  PO.ReadPOText(Text);TranslateUnitResourceStrings('LCLStrConsts',PO);
 finally PO.Free;end;
end;
finalization
 Bindings.Free;
end.
