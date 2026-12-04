program GlobalHotkeyDropdownTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Controls,StdCtrls,CommCtrl,
 SettingsDialog,ToolsConfig,AppConfig,V16Style,TestWindowIsolation,WorkspaceWindowIsolation;
var F:TClockSettingsForm;Config,Loaded:TDesktopToolsConfig;Choices:TStringList;
 Boxes:array[0..11]of TComboBox;SaveButton,CancelButton:TButton;Nav:TListBox;
 Base,Previous,Legacy,ErrorText:string;I,J,PPI,N,Checks:Integer;M,K:UINT;Info:Windows.TComboBoxInfo;Bounds:Windows.TRect;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create('FAIL '+S);WriteLn('PASS ',S);end;
procedure SelectKey(Index:Integer;const Value:string);
var At:Integer;
begin At:=Boxes[Index].Items.IndexOf(GlobalHotkeyChoiceCaption(Value));Check(At>=0,'requested choice is offered '+Value);Boxes[Index].ItemIndex:=At;Boxes[Index].OnChange(Boxes[Index]);end;
procedure OpenSettings;
var J:Integer;
begin
 F:=TClockSettingsForm.CreateSettings(nil,LoadConfig);F.ShowInTaskbar:=stNever;F.Position:=poDesigned;F.SetBounds(20000,20000,F.Width,F.Height);
 F.SelectToolPage(8);SaveButton:=nil;CancelButton:=nil;Nav:=nil;
 for J:=0 to 11 do Boxes[J]:=TComboBox(F.FindComponent('GlobalHotkey_'+IntToStr(J)));
 for J:=0 to F.ComponentCount-1 do begin
  if F.Components[J]is TButton then begin if TButton(F.Components[J]).Caption='保存'then SaveButton:=TButton(F.Components[J]);if TButton(F.Components[J]).Caption='取消'then CancelButton:=TButton(F.Components[J]);end;
  if F.Components[J]is TListBox then Nav:=TListBox(F.Components[J]);
 end;
end;
begin
 try
  Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  Base:=ExpandFileName('lib\hotkey-dropdowns\profile-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  InitializeTestDesktopServices;HideTestApplicationWindow;InstallWorkspaceWindowIsolation;F:=nil;Choices:=TStringList.Create;
  try
   GlobalHotkeyChoices(Choices);Check(Choices[0]='停用','disabled is a distinct visible choice');Check(GlobalHotkeyChoiceValue(Choices[0])='','disabled maps to an empty persisted chord');
   for I:=1 to Choices.Count-1 do begin
    Check(ParseHotkey(Choices[I],M,K),'candidate is supported by actual global parser '+Choices[I]);
    Check(not((K>=VK_F13)and(K<=VK_F24)),'candidate uses an ordinary keyboard key '+Choices[I]);
   end;
   Check(Choices.IndexOf('F12')<0,'reserved F12 is never an offered candidate');
   for I:=1 to 11 do Check(Choices.IndexOf('F'+IntToStr(I))>=0,'ordinary function key is offered F'+IntToStr(I));
   Check(not ParseHotkey('Ctrl+F12',M,K),'reserved F12 remains rejected with modifiers');
   Check(ParseHotkey('Ctrl+Alt+F16',M,K)and(K=VK_F16),'legacy high function keys remain readable without becoming presets');
   Legacy:='Win+Alt+Shift+Q';N:=Choices.Count;GlobalHotkeyChoices(Choices,Legacy);Check((Choices.Count=N+1)and(Choices[Choices.Count-1]=Legacy),'valid custom Win chord is appended without normalization loss');
   GlobalHotkeyChoices(Choices);Check((Choices.Count=N)and(Choices.IndexOf(Legacy)<0),'custom chord does not contaminate cached base candidates');
   Config:=LoadToolsConfig;
   Check((Config.ScreenshotKey='F1')and(Config.RecordKey='F2')and(Config.LiveKey='F3'),'fresh configuration keeps the F1 F2 F3 defaults');
   OpenSettings;
   Check((Boxes[0].Text='F1')and(Boxes[1].Text='F2')and(Boxes[4].Text='F3')and(Boxes[6].Text='F1')and(Boxes[7].Text='F2')and(Boxes[10].Text='F3'),'feature and central dropdowns show the same defaults');
   F.Free;F:=nil;
   Config.ScreenshotDir:=Base+'\shots';Config.RecordDir:=Base+'\movies';Config.ScreenshotKey:=Legacy;
   Config.RecordKey:='Alt+F4';Config.RecordStopKey:='Alt+F5';Config.RecordPauseKey:='Alt+F6';Config.LiveKey:='Alt+F7';Config.LiveStopKey:='Alt+F8';SaveToolsConfig(Config);
   OpenSettings;
   Check((Nav<>nil)and(Nav.Items[5]='IM文件共享'),'native navigation uses the requested sharing name');
   Check((SaveButton<>nil)and(CancelButton<>nil),'real save and cancel commands exist');
   Check((Boxes[0].Text=Legacy)and(Boxes[6].Text=Legacy),'both selectors preserve the old custom key');
   Check(F.ToolsValue.ScreenshotKey=Legacy,'opening settings does not replace a custom key with a default');
   SaveButton.Click;Check(LoadToolsConfig.ScreenshotKey=Legacy,'Save preserves the exact previously customized key');
   for I:=0 to 11 do begin
    Check((Boxes[I]is TV16Combo)and(Boxes[I].Style=csDropDownList),'global field is a real readonly native dropdown '+IntToStr(I));
    Check(Assigned(Boxes[I].OnChange)and Assigned(Boxes[I].OnEnter)and Assigned(Boxes[I].OnExit)and Assigned(Boxes[I].OnDropDown)and Assigned(Boxes[I].OnCloseUp),'global field retains complete choice/focus lifecycle '+IntToStr(I));
    for J:=1 to Boxes[I].Items.Count-1 do begin
     if not ParseHotkey(Boxes[I].Items[J],M,K)then raise Exception.Create('invalid dropdown choice');
     if(K>=VK_F13)and(K<=VK_F24)then raise Exception.Create('high function key exposed by dropdown '+IntToStr(I));
     if K=VK_F12 then raise Exception.Create('reserved F12 exposed by dropdown '+IntToStr(I));
    end;
    Check(True,'feature or central dropdown has no F12 or F13 F24 choice '+IntToStr(I));
   end;
   for I:=0 to 5 do begin SelectKey(I,'Ctrl+Alt+F'+IntToStr(4+I));Check(Boxes[I].Text=Boxes[I+6].Text,'feature choice updates its central peer '+IntToStr(I));SelectKey(I+6,'Shift+F'+IntToStr(4+I));Check(Boxes[I].Text=Boxes[I+6].Text,'central choice updates its feature peer '+IntToStr(I));end;
   SelectKey(0,'Shift+F8');Check(not ValidateToolsConfig(F.ToolsValue,ErrorText)and(Pos('冲突',ErrorText)>0),'ordinary preset conflicts retain production validation');
   SelectKey(0,'Shift+F4');Check(ValidateToolsConfig(F.ToolsValue,ErrorText),'distinct ordinary presets remain valid');
   for J:=0 to 2 do begin
    PPI:=96+J*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);
    for I:=0 to 11 do begin
     Check(Abs(Boxes[I].Width-MulDiv(150,PPI,96))<=1,'global dropdown retains logical width at '+IntToStr(PPI)+' field '+IntToStr(I));
     Boxes[I].HandleNeeded;N:=Boxes[I].ItemIndex;SendMessageW(Boxes[I].Handle,WM_MOUSEWHEEL,WPARAM(Word(SmallInt(-120)))shl 16,0);
     if I=0 then begin Windows.GetWindowRect(Boxes[I].Handle,Bounds);WriteLn('INFO global combo dpi=',PPI,' LCLHeight=',Boxes[I].Height,' nativeHeight=',Bounds.Bottom-Bounds.Top,' selectionHeight=',SendMessageW(Boxes[I].Handle,CB_GETITEMHEIGHT,WPARAM(-1),0));end;
     Windows.GetWindowRect(Boxes[I].Handle,Bounds);Check((Abs(Boxes[I].Height-MulDiv(31,PPI,96))<=1)and(Abs((Bounds.Bottom-Bounds.Top)-Boxes[I].Height)<=1),'logical and native dropdown heights match at '+IntToStr(PPI));
     Check(Boxes[I].ItemIndex=N,'wheel cannot modify a closed hotkey selection at '+IntToStr(PPI)+' field '+IntToStr(I));
     FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);Check(Windows.GetComboBoxInfo(Boxes[I].Handle,@Info),'global combo owns a native dropdown list');
     SendMessageW(Info.hwndList,WM_MOUSEWHEEL,WPARAM(Word(SmallInt(-120)))shl 16,0);Check(Boxes[I].ItemIndex=N,'wheel cannot modify the native list choice');
    end;
   end;
   for J:=0 to 2 do begin
    N:=96+J*48;Boxes[0].Font.Height:=-MulDiv(13,N,96);TV16Combo(Boxes[0]).LayoutDPI:=N;Windows.GetWindowRect(Boxes[0].Handle,Bounds);
    Check((Boxes[0].Height=MulDiv(31,N,96))and(Bounds.Bottom-Bounds.Top=Boxes[0].Height),Format('manual monitor DPI %d, layoutDPI=%d LCL=%d native=%d font=%d',[N,TV16Combo(Boxes[0]).LayoutDPI,Boxes[0].Height,Bounds.Bottom-Bounds.Top,Boxes[0].Font.Height]));
   end;
   Boxes[0].ParentFont:=True;TV16Combo(Boxes[0]).LayoutDPI:=PPI;
   for I:=0 to 5 do SelectKey(I,'');Check(F.LiveValue.LiveKey='','live action also consumes disabled as empty');Check(SaveButton.Enabled,'six disabled actions remain a valid savable configuration');SaveButton.Click;
   Loaded:=LoadToolsConfig;Check((Loaded.ScreenshotKey='')and(Loaded.RecordKey='')and(Loaded.RecordStopKey='')and(Loaded.RecordPauseKey='')and(Loaded.LiveKey='')and(Loaded.LiveStopKey=''),'Save persists all six disabled actions as empty strings');
   F.Free;F:=nil;OpenSettings;for I:=0 to 11 do Check((Boxes[I].ItemIndex=0)and(Boxes[I].Text='停用'),'new settings restores disabled selection '+IntToStr(I));
   SelectKey(0,'Ctrl+Alt+F4');CancelButton.Click;Check(LoadToolsConfig.ScreenshotKey='','Cancel never persists an unsaved chosen global key');
   F.Free;F:=nil;OpenSettings;Check(Boxes[0].Text='停用','reopen after Cancel restores the saved choice');
   SelectKey(0,'Ctrl+Alt+F4');
   SaveButton.Click;Loaded:=LoadToolsConfig;Check(Loaded.ScreenshotKey='Ctrl+Alt+F4','the chosen chord is saved through the actual settings action');
   F.Free;F:=nil;OpenSettings;Check((Boxes[0].Text='Ctrl+Alt+F4')and(Boxes[6].Text='Ctrl+Alt+F4'),'reopening restores the chosen chord in both locations');
   Check(TestApplicationWindowIsolated,'the fixture never exposes an application taskbar proxy');Check(TestDesktopWidgetsMatch,'all potential clock windows stay under the isolated test host');
   WriteLn('PASS ',Checks,' native global hotkey dropdown checks');
  finally F.Free;Choices.Free;UninstallWorkspaceWindowIsolation;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
 except on E:Exception do begin WriteLn(E.Message);Halt(1);end;end;
end.
