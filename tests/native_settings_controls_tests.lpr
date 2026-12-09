program NativeSettingsControlsTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,
  SettingsDialog,AppConfig,ToolsConfig,V16Style,DesktopServices,TestWindowIsolation;
var F:TClockSettingsForm;Base:string;Checks,I,J,N,ButtonCount,PPI:Integer;O:TComponent;
  Button:TButton;Number:TV16NumberEdit;Failed:Boolean;Saved:string;
  MinButton,CloseButton:TV16Button;AutoStart:TCheckBox;Website:TLabel;AudioChoice:TComboBox;Tools:TDesktopToolsConfig;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create(S);WriteLn('PASS ',S);end;
begin
  Application.Initialize;
  Base:=ExpandFileName('lib\tests\native-settings-controls-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);
  SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));F:=nil;
  InitializeTestDesktopServices;HideTestApplicationWindow;
  try
    try
      F:=TClockSettingsForm.CreateSettings(nil,LoadConfig);F.Position:=poDesigned;F.ShowInTaskbar:=stNever;F.SetBounds(20000,20000,F.Width,F.Height);
      AudioChoice:=TComboBox(F.FindComponent('RecordingAudioSource'));
      Check((AudioChoice<>nil)and(AudioChoice.Items.Count=4)and(AudioChoice.ItemIndex=0),'recording sound choice offers four sources and defaults to none');
      AudioChoice.ItemIndex:=3;Tools:=F.ToolsValue;Check(Tools.RecordAudio=rasSystemAndMicrophone,'settings collects the selected recording sound source');
      SaveToolsConfig(Tools);Tools:=LoadToolsConfig;Check(Tools.RecordAudio=rasSystemAndMicrophone,'settings sound choice survives JSON reload');
      AudioChoice.ItemIndex:=-1;Check(F.ToolsValue.RecordAudio=rasNone,'empty sound selection means silent recording');AudioChoice.ItemIndex:=3;
      Check(F.Caption='Youtmd','workspace uses final product name');
      Website:=TLabel(F.FindComponent('ApplicationWebsite'));
      Check((Website<>nil)and(Pos('https://youtmd.com',Website.Caption)=1)and(Website.Tag=3)and Assigned(Website.OnClick),'About exposes the complete clickable official website');
      AutoStart:=TCheckBox(F.FindComponent('ApplicationAutoStart'));Check((AutoStart<>nil)and not AutoStart.Checked,'startup setting is a real unchecked native control by default');
      for I:=0 to F.ComponentCount-1 do if F.Components[I]is TLabel then Check((TLabel(F.Components[I]).Caption<>'快速使用')and(TLabel(F.Components[I]).Caption<>'常见问题'),'removed quick-use and FAQ cards are absent');
      F.HandleNeeded;SetWindowLongPtrW(F.Handle,GWL_EXSTYLE,GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
      F.Visible:=True;ShowWindow(F.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;
      for J:=0 to 2 do begin
        PPI:=96+J*48;F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);N:=0;ButtonCount:=0;
        MinButton:=TV16Button(F.FindComponent('WindowMinimize'));CloseButton:=TV16Button(F.FindComponent('WindowClose'));
        Check((MinButton<>nil)and(CloseButton<>nil)and(MinButton.WindowGlyph=wgMinimize)and(CloseButton.WindowGlyph=wgClose),'title actions use vector glyphs at '+IntToStr(PPI));
        Check((MinButton.Width=CloseButton.Width)and(MinButton.Height=CloseButton.Height)and(MinButton.Top=CloseButton.Top),'window icons share the same box and vertical alignment');
        Check(not(biMaximize in F.BorderIcons),'fixed-size tool has no maximize action');
        F.SelectToolPage(9);Check(TButton(F.FindComponent('SettingsSave')).Visible and TButton(F.FindComponent('SettingsCancel')).Visible,'About startup setting has visible Save and Cancel at '+IntToStr(PPI));
        Check((Website.Left>=0)and(Website.Left+Website.Width<=Website.Parent.ClientWidth)and(Website.Top+Website.Height<Website.Parent.ClientHeight),'official website stays inside the About card at '+IntToStr(PPI));
        for I:=0 to F.ComponentCount-1 do begin O:=F.Components[I];
          if(O is TButton)and(TButton(O).Caption=UTF8String('安装 / 修复组件'))then begin
            Button:=TButton(O);Inc(ButtonCount);
            Check(Abs(Button.Parent.ClientWidth-Button.Left-Button.Width-MulDiv(13,PPI,96))<=1,'component button stays 13px inside its actual card at '+IntToStr(PPI));
            Check((Abs(Button.Top-MulDiv(43,PPI,96))<=1)and(Abs(Button.Width-MulDiv(110,PPI,96))<=1),'component actions share size and vertical alignment at '+IntToStr(PPI));
          end;
          if O is TV16NumberEdit then begin
            Inc(N);Number:=TV16NumberEdit(O);Number.HandleNeeded;
            Check(FindWindowExW(Number.Parent.Handle,0,'msctls_updown32',nil)=0,'live numeric field has no spinner child at '+IntToStr(PPI));
            Check(Number.Left+Number.Width<=Number.Parent.ClientWidth,'live numeric text stays inside its input frame');
          end;
        end;
        Check((ButtonCount=3)and(N=4),'three consistent component actions and four plain numeric fields');
        SendMessageW(MinButton.Handle,BM_CLICK,0,0);Application.ProcessMessages;
        Check(F.Visible and IsIconic(F.Handle)and(F.WindowState=wsMinimized),'minimize keeps the workspace as a normal minimized window at '+IntToStr(PPI));
        F.ShowRestored;Application.ProcessMessages;
        Check(F.Visible and not IsIconic(F.Handle)and(F.WindowState=wsNormal),'minimized workspace restores at its normal size');
      end;
      Number:=nil;for I:=0 to F.ComponentCount-1 do if F.Components[I]is TV16NumberEdit then begin Number:=TV16NumberEdit(F.Components[I]);Break;end;
      Saved:=Number.Text;Number.Text:='18080';Check(Number.Value=18080,'numeric entry accepts a valid port exactly');
      Number.Text:='70000';Failed:=False;try N:=Number.Value;except on EConvertError do Failed:=True;end;Check(Failed,'out-of-range input is rejected instead of silently saved');
      Number.Text:='';Failed:=False;try N:=Number.Value;except on EConvertError do Failed:=True;end;Check(Failed,'empty numeric input is rejected');Number.Text:=Saved;
      AutoStart.Checked:=True;TButton(F.FindComponent('SettingsCancel')).Click;Check(not AutoStart.Checked,'Cancel discards unsaved auto-start choice without registering it');
      WriteLn('PASS ',Checks,' native settings control checks');
    finally F.Free;StopServices;end;
  except on E:Exception do begin WriteLn('FAIL ',E.Message);Halt(1);end;end;
end.
