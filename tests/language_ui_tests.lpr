program LanguageUITests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,ComCtrls,Graphics,
 AppLanguage,I18nUI,SettingsDialog,AppConfig,ConfigStore,LCLStrConsts,V16Pages,ExtCtrls,TestWindowIsolation,WorkspaceWindowIsolation,WorkspaceSnapshot;
var Previous,Base:string;L:TAppLanguage;F:TClockSettingsForm;Nav:TListBox;Language:TComboBox;SaveButton:TButton;
 I,Page,DPI,Count,LabelCount,Locales:Integer;Bitmap:TBitmap;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Count);if not OK then begin WriteLn('FAIL '+Detail);Flush(Output);Halt(1);end;WriteLn('PASS '+Detail);Flush(Output);end;
function ContainsHan(const Text:string):Boolean;
var S:UnicodeString;J:Integer;
begin S:=UTF8Decode(Text);for J:=1 to Length(S)do if(Ord(S[J])>=$3400)and(Ord(S[J])<=$9fff)then Exit(True);Result:=False;end;
procedure CheckLabels(P:TWinControl);
var J:Integer;C:TControl;S:string;
begin
 for J:=0 to P.ControlCount-1 do begin
  C:=P.Controls[J];if not C.IsVisible then Continue;
  if C is TLabel then begin
   S:=TLabel(C).Caption;Inc(LabelCount);
   if not(L in[alSimplifiedChinese,alTraditionalChinese,alJapanese])and ContainsHan(S)then begin WriteLn('UNTRANSLATED '+LanguageCodes[L]+' '+S);Flush(Output);Check(False,'all visible interface labels use the selected language');end;
  end;
  if C is TWinControl then CheckLabels(TWinControl(C));
 end;
end;
procedure CheckStableLayout;
var J,K,N:Integer;C:TControl;Bounds:array of TRect;CursorPage:TCursorPage;
begin
 SetLength(Bounds,F.ComponentCount);
 for J:=0 to F.ComponentCount-1 do if F.Components[J]is TControl then Bounds[J]:=TControl(F.Components[J]).BoundsRect;
 for K:=1 to 3 do LocalizeUI(F);
 for J:=0 to F.ComponentCount-1 do if F.Components[J]is TControl then begin
  C:=TControl(F.Components[J]);Check(EqualRect(Bounds[J],C.BoundsRect),'language styling preserves '+C.ClassName+' coordinates');
 end;
 CursorPage:=nil;for J:=0 to F.ComponentCount-1 do if F.Components[J]is TCursorPage then CursorPage:=TCursorPage(F.Components[J]);
 Check(CursorPage<>nil,'cursor page is available');N:=0;
 for J:=0 to CursorPage.ControlCount-1 do if CursorPage.Controls[J]is TScrollBox then begin
  C:=CursorPage.Controls[J];if N=0 then Check(C.Left=0,'cursor grid remains aligned with the page edge')
  else Check(C.Left=MulDiv(367,F.PixelsPerInch,96),'cursor sidebar uses one layout coordinate system');Inc(N);
 end;
 Check(N=2,'cursor page keeps both grid and settings columns');
end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\tests\language-ui-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
 InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;
 try
  for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
   if(ParamCount>0)and(ParamStr(1)<>LanguageCodes[L])then Continue;Inc(Locales);
   SelectApplicationLanguage(LanguageCodes[L]);InitializeDialogLanguage;
   Check(LCLStrConsts.rsMbCancel=Tr('取消'),'standard dialog actions are translated: '+LanguageCodes[L]);
   F:=TClockSettingsForm.CreateSettings(nil,LoadConfig);
   try
    Nav:=nil;Language:=nil;SaveButton:=nil;
    for I:=0 to F.ComponentCount-1 do begin
     if F.Components[I]is TListBox then Nav:=TListBox(F.Components[I]);
     if F.Components[I].Name='ApplicationLanguage'then Language:=TComboBox(F.Components[I]);
     if F.Components[I].Name='SettingsSave'then SaveButton:=TButton(F.Components[I]);
    end;
    Check((Nav<>nil)and(Nav.Items.Count=10),'ten pages remain available: '+LanguageCodes[L]);
    Check(F.Caption=ProductName,'native title uses the correct language brand: '+LanguageCodes[L]);
    Check((Language<>nil)and(Language.Items.Count=8),'language selector has system plus seven named languages: '+LanguageCodes[L]);
    Check(Language.Items[1]='简体中文','language names retain their native spelling: '+LanguageCodes[L]);
    Check(Nav.Items[6]=Tr('鼠标样式'),'navigation uses the selected language: '+LanguageCodes[L]);
    F.Show;Application.ProcessMessages;
    for DPI:=0 to 2 do begin
     if F.PixelsPerInch<>96+DPI*48 then F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,96+DPI*48,1,1);
     Check((Abs(F.ClientWidth-MulDiv(720,F.PixelsPerInch,96))<=2)and(Abs(F.ClientHeight-MulDiv(540,F.PixelsPerInch,96))<=2),'compact layout scales at '+IntToStr(F.PixelsPerInch)+' DPI: '+LanguageCodes[L]);
     for Page:=0 to 9 do begin
      F.SelectToolPage(Page);Application.ProcessMessages;LabelCount:=0;CheckLabels(F);
      if DPI=0 then begin
       if Page=9 then Language.ItemIndex:=Ord(L)+1;
       Bitmap:=TBitmap.Create;
       try RenderWorkspace(F,Bitmap);
        with TPortableNetworkGraphic.Create do try Assign(Bitmap);SaveToFile(Base+'\'+LanguageCodes[L]+'-'+IntToStr(Page)+'.png');finally Free;end;
       finally Bitmap.Free;end;
      end;
      if Page=6 then CheckStableLayout;
      if Page=9 then begin
       for I:=0 to F.ComponentCount-1 do if(F.Components[I]is TLabel)and(TLabel(F.Components[I]).Cursor=crHandPoint)and
        ((Pos('ohnobug',TLabel(F.Components[I]).Caption)=1)or(Pos('https://github.com/ohnobug/youtmd_tool',TLabel(F.Components[I]).Caption)=1)or
         (F.Components[I].Name='ApplicationWebsite')or(TLabel(F.Components[I]).Caption=Tr('提交 Issue ↗')))then begin
        with TLabel(F.Components[I])do Check((Alignment=taRightJustify)and(Abs(Parent.ClientWidth-Left-Width-MulDiv(13,F.PixelsPerInch,96))<=1),'About value aligns to the shared right inset: '+LanguageCodes[L]+' '+Name+' '+Caption+' right='+IntToStr(Parent.ClientWidth-Left-Width));
        if(L=alArabic)and not HasRTLText(TLabel(F.Components[I]).Caption)then Check(TLabel(F.Components[I]).BiDiMode=bdLeftToRight,'Latin contact values retain left-to-right reading within right alignment');
       end;
      end;
      Check(LabelCount>0,'page '+IntToStr(Page)+' paints its live labels: '+LanguageCodes[L]+' '+IntToStr(F.PixelsPerInch));
     end;
    end;
    F.SelectToolPage(9);Language.ItemIndex:=Ord(L)+1;SaveButton.Click;
    Check(SavedLanguagePreference=LanguageCodes[L],'real Save stores the selected language in unified JSON: '+LanguageCodes[L]);
    Check(CurrentLanguage=L,'saving language does not restart or interrupt current sessions: '+LanguageCodes[L]);
   finally F.Free;Application.ProcessMessages;end;
  end;
 finally
  SelectApplicationLanguage('zh-CN');UninstallWorkspaceWindowIsolation;StopTestDesktopServices;SetEnvironmentVariable('LOCALAPPDATA',PChar(Previous));
 end;
 Check(Locales>0,'requested language fixtures were exercised');
 WriteLn('PASS ',Count,' native multilingual pages, dialog, save and DPI checks');
 WriteLn('IMAGES '+Base);
end.
