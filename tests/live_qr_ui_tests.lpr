program LiveQRUITests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Math,Types,Windows,Controls,StdCtrls,
 Graphics,ExtCtrls,LMessages,IntfGraphics,FPImage,SettingsDialog,ToolsConfig,
 AppConfig,ConfigStore,ShareQREncoder,QRDecoder,V16Style,TestWindowIsolation,
 AppLanguage,I18nUI,fpjson,LiveAddressUtils;
type
 TSettings=class(TClockSettingsForm)
 public Encodes:Integer;
 protected function BuildLiveQRCode(const Address:string):TShareQR;override;
 end;
 TDriver=class
 public Form:TSettings;State:TLivePageState;Endpoint,Copied:string;Copies,Starts,Stops,Changes:Integer;
  procedure Command(Sender:TObject;Action:TLivePageCommand);
 end;
var F:TSettings;Driver:TDriver;QRCode:TPaintBox;Hint,StateText,ControlLabel,PasteLabel:TLabel;
 Card,Badge:TControl;CopyButton,RandomButton:TButton;URL,Key:TEdit;NIC:TComboBox;
 Port:TV16NumberEdit;Remote,Paste:TV16CheckBox;Previous,Base,Endpoint,OldKey,BeforeJSON,AfterJSON:string;
 Checks,PPI,I,Before:Integer;L,Source:TAppLanguage;S:TLivePageState;C:TDesktopToolsConfig;
function TSettings.BuildLiveQRCode(const Address:string):TShareQR;
begin Inc(Encodes);Result:=inherited BuildLiveQRCode(Address);end;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
procedure TDriver.Command(Sender:TObject;Action:TLivePageCommand);
var Config:TDesktopToolsConfig;
begin
 case Action of
  lpcCopy:begin Inc(Copies);Copied:=Endpoint;Form.ReportLiveCopyResult(True);end;
  lpcPrepare:Inc(Starts);
  lpcStop:Inc(Stops);
  lpcInterface:begin
   Inc(Changes);
   if State<>lpsRunning then begin Config:=LoadToolsConfig;
    Endpoint:=Format('http://%s:%d',[Config.LiveAddress,Config.LivePort])+LivePublicPath(Config.LiveAccessKey);
   end;
   Form.UpdateLiveState(State,Endpoint,'');
  end;
 end;
end;
function SettingsJSON:string;
var Value:TJSONData;
begin Value:=LoadConfigValue('tools');try if Value=nil then Result:=''else Result:=Value.AsJSON;finally Value.Free;end;end;
procedure DecodeInline(const Phase,Expected:string);
var Image:TBitmap;Results:TQRCodeResults;Error:string;Pixels:TLazIntfImage;
 X,Y,MinX,MinY,MaxX,MaxY,Finder,Step:Integer;Ink:TFPColor;PNG:TPortableNetworkGraphic;
begin
 Image:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;
 try
  Image.SetSize(QRCode.Width,QRCode.Height);Image.Canvas.Brush.Color:=clFuchsia;Image.Canvas.FillRect(Types.Rect(0,0,Image.Width,Image.Height));
  QRCode.Perform(LM_PAINT,Image.Canvas.Handle,0);
  Check(DecodeQRCode(Image,Results,Error),'actual native QR paint decodes '+Phase+' '+Error);
  if Expected=''then Check(Length(Results)=0,'missing URL produces no fabricated QR '+Phase)
  else begin
   Check((Length(Results)=1)and(string(Results[0].Text)=Expected),'native QR contains the exact viewing URL '+Phase);
   Pixels:=Image.CreateIntfImage;
   try
    MinX:=Image.Width;MinY:=Image.Height;MaxX:=-1;MaxY:=-1;
    for Y:=0 to Image.Height-1 do for X:=0 to Image.Width-1 do begin Ink:=Pixels.Colors[X,Y];
     if(Ink.Red=0)and(Ink.Green=0)and(Ink.Blue=0)then begin MinX:=Min(MinX,X);MinY:=Min(MinY,Y);MaxX:=Max(MaxX,X);MaxY:=Max(MaxY,Y);end;
    end;
    Finder:=0;while(MinX+Finder<Image.Width)and(Pixels.Colors[MinX+Finder,MinY].Red=0)do Inc(Finder);
    Check((Finder>0)and(Finder mod 7=0),'finder row uses exact integer QR modules '+Phase);
    Step:=Finder div 7;
    Check((MinX>=4*Step)and(MinY>=4*Step)and(Image.Width-MaxX-1>=4*Step)and(Image.Height-MaxY-1>=4*Step),'all four quiet zones retain four modules '+Phase);
    Check(Hint.Top-QRCode.Top-MaxY-1>=4*Step,'caption remains beyond the bottom QR quiet zone '+Phase);
   finally Pixels.Free;end;
  end;
  PNG.Assign(Image);PNG.SaveToFile('lib\live-qr-ui\qr-'+Phase+'.png');
 finally PNG.Free;Image.Free;end;
end;
function InCard(Control:TControl):TRect;
var Parent:TControl;
begin
 Result:=Control.BoundsRect;Parent:=Control.Parent;
 while(Parent<>nil)and(Parent<>Card)do begin OffsetRect(Result,Parent.Left,Parent.Top);Parent:=Parent.Parent;end;
end;
procedure Geometry;
var N,K,R,U,Q,H,B,CP:TRect;Scale:Integer;
begin
 Scale:=F.PixelsPerInch;N:=InCard(NIC);K:=InCard(Key);R:=InCard(RandomButton);U:=InCard(URL);
 WriteLn('FONT_METRICS ppi=',Scale,' hintHeight=',Hint.Height,' fontHeight=',Hint.Font.Height,' fontPPI=',Hint.Font.PixelsPerInch,' keyHeight=',Key.Height,' keyFont=',Key.Font.Height,' keyPPI=',Key.Font.PixelsPerInch);Flush(Output);
 Q:=QRCode.BoundsRect;H:=Hint.BoundsRect;B:=Badge.BoundsRect;CP:=CopyButton.BoundsRect;
 Check((N.Bottom<K.Top)and(K.Bottom<U.Top)and(U.Bottom<CP.Top),'interface, key, URL and copy rows stay ordered at '+IntToStr(Scale));
 Check((K.Right<=R.Left)and(R.Right<=Q.Left-MulDiv(12,Scale,96)),'key and random controls remain left of the QR at '+IntToStr(Scale));
 Check((N.Right<=Q.Left-MulDiv(12,Scale,96))and(U.Right<=Q.Left-MulDiv(12,Scale,96)),'network and viewing URL never overlap the right QR column at '+IntToStr(Scale));
 Check((Q.Left=B.Left)and(B.Bottom<=Q.Top)and(Q.Right<=Card.Width-MulDiv(12,Scale,96)),'state badge aligns above the QR within the card at '+IntToStr(Scale));
 Check((H.Top>=Q.Bottom)and(H.Top-Q.Bottom<=MulDiv(4,Scale,96))and(H.Left=Q.Left)and(H.Right=Q.Right),'scan caption stays close and aligned below the QR at '+IntToStr(Scale));
 Check((CP.Right<=Q.Left-MulDiv(12,Scale,96))and(CP.Bottom<=Card.Height-MulDiv(12,Scale,96)),'copy action remains at the lower right of the left column at '+IntToStr(Scale));
 Check(Remote.SwitchStyle and(Remote.Width=MulDiv(38,Scale,96))and(Remote.Height=MulDiv(26,Scale,96)),'host remote permission uses the native IM switch style at '+IntToStr(Scale));
 Check(Paste.SwitchStyle and(Paste.Parent=Remote.Parent)and(Paste.Left=Remote.Left)and
  (Paste.Width=Remote.Width)and(Paste.Height=Remote.Height)and(Paste.Top-Remote.Top=MulDiv(44,Scale,96)),
  'independent paste permission stays aligned below host control at '+IntToStr(Scale));
end;
procedure ExportCard(const Phase:string);
var Image:TBitmap;PNG:TPortableNetworkGraphic;
 procedure Paint(Control:TControl;X,Y:Integer);
 var Saved,I:Integer;Child:TControl;
 begin
  Saved:=SaveDC(Image.Canvas.Handle);
  try
   SetViewportOrgEx(Image.Canvas.Handle,X,Y,nil);IntersectClipRect(Image.Canvas.Handle,0,0,Control.Width,Control.Height);
   if Control is TWinControl then begin
    TWinControl(Control).HandleNeeded;
    SendMessage(TWinControl(Control).Handle,WM_PRINTCLIENT,Image.Canvas.Handle,PRF_CLIENT or PRF_ERASEBKGND);
   end else Control.Perform(LM_PAINT,Image.Canvas.Handle,0);
  finally RestoreDC(Image.Canvas.Handle,Saved);end;
  if Control is TWinControl then for I:=0 to TWinControl(Control).ControlCount-1 do begin
   Child:=TWinControl(Control).Controls[I];if Child.Visible then Paint(Child,X+Child.Left,Y+Child.Top);
  end;
 end;
begin
 Image:=TBitmap.Create;PNG:=TPortableNetworkGraphic.Create;
 try
  Image.SetSize(Card.Width,Card.Height);Image.Canvas.Brush.Color:=clWhite;Image.Canvas.FillRect(Types.Rect(0,0,Image.Width,Image.Height));Paint(Card,0,0);
  PNG.Assign(Image);PNG.SaveToFile('lib\live-qr-ui\status-'+Phase+'.png');
 finally PNG.Free;Image.Free;end;
end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\live-qr-ui\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));
 ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));F:=nil;Driver:=TDriver.Create;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;SelectApplicationLanguage('zh-CN');
   C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';
   C.LiveAddress:='127.0.0.1';C.LiveAccessKey:='preview-qr_1.~';C.LivePort:=18765;C.LiveRemoteControl:=False;C.LivePasteAllowed:=False;SaveToolsConfig(C);
   F:=TSettings.CreateSettings(nil,LoadConfig);Driver.Form:=F;F.OnLiveCommand:=@Driver.Command;
   F.ShowInTaskbar:=stNever;F.Position:=poDesigned;F.SetBounds(24000,24000,F.Width,F.Height);F.SelectToolPage(4);HideTestApplicationWindow;
   QRCode:=TPaintBox(F.FindComponent('LiveQRCode'));Hint:=TLabel(F.FindComponent('LiveQRHint'));Card:=TControl(F.FindComponent('LiveServiceStatus'));Badge:=TControl(F.FindComponent('LiveStatusBadge'));
   URL:=TEdit(F.FindComponent('LiveAccessURL'));Key:=TEdit(F.FindComponent('LiveAccessKey'));NIC:=TComboBox(F.FindComponent('LiveNetworkInterface'));Port:=TV16NumberEdit(F.FindComponent('LiveServicePort'));
   CopyButton:=TButton(F.FindComponent('LiveCopyAddress'));RandomButton:=TButton(F.FindComponent('LiveRandomAccessKey'));StateText:=TLabel(F.FindComponent('LiveStatusText'));Remote:=TV16CheckBox(F.FindComponent('LiveRemoteControl'));ControlLabel:=TLabel(F.FindComponent('LiveRemoteControlLabel'));
   Paste:=TV16CheckBox(F.FindComponent('LivePasteAllowed'));PasteLabel:=TLabel(F.FindComponent('LivePasteAllowedLabel'));
   Check((QRCode<>nil)and(Card<>nil)and(Badge<>nil)and(URL<>nil)and(CopyButton<>nil),'live status exposes real card, badge, inline QR and copy controls');
   Check(not CopyButton.Enabled and not QRCode.Enabled and(F.Encodes=0),'missing controller URL does not enable a fake copy target or QR');DecodeInline('empty','');
   Check(not Remote.Checked,'browser remote control remains off by default');ControlLabel.OnClick(ControlLabel);Check(Remote.Checked and F.LiveValue.LiveRemoteControl,'permission label toggles the real host configuration switch');
   ControlLabel.OnClick(ControlLabel);Check(not Remote.Checked and not F.LiveValue.LiveRemoteControl,'host permission switch can be disabled without changing its default');
   Check((Paste<>nil)and not Paste.Checked and not LoadToolsConfig.LivePasteAllowed,'file pasting is an independent default-off host permission');
   PasteLabel.OnClick(PasteLabel);Check(Paste.Checked and F.LiveValue.LivePasteAllowed and not Remote.Checked,'paste label changes its own real draft without granting browser control');
   Check(not LoadToolsConfig.LivePasteAllowed,'editing paste permission does not silently persist before Save');PasteLabel.OnClick(PasteLabel);
   Driver.State:=lpsIdle;Driver.Endpoint:='http://127.0.0.1:18765/preview-qr_1.~/';Endpoint:=Driver.Endpoint;
   BeforeJSON:=SettingsJSON;
   for S:=Low(TLivePageState)to High(TLivePageState)do begin
    F.UpdateLiveState(S,Endpoint,'synthetic status detail');Check(CopyButton.Enabled and QRCode.Enabled and(URL.Text=Endpoint),'every live lifecycle state displays and enables its actual preview URL '+IntToStr(Ord(S)));
    Before:=Driver.Copies;CopyButton.HandleNeeded;SendMessageW(CopyButton.Handle,BM_CLICK,0,0);Check((Driver.Copies=Before+1)and(Driver.Copied=Endpoint),'native copy HWND dispatches the preview address in state '+IntToStr(Ord(S)));
   end;
   Check(F.Encodes=1,'state polling reuses one QR encoding while the address is unchanged');AfterJSON:=SettingsJSON;Check(BeforeJSON=AfterJSON,'state display and QR painting do not persist unrelated settings');
   for PPI in[96,144,192]do begin
    if F.PixelsPerInch<>PPI then F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);
    Geometry;DecodeInline('dpi-'+IntToStr(PPI),Endpoint);ExportCard('dpi-'+IntToStr(PPI));
   end;
   Before:=Driver.Changes;Port.Text:='18766';Check((LoadToolsConfig.LivePort=18766)and(Driver.Changes=Before+1),'legal live port edits persist and request the real controller preview refresh');Endpoint:=Driver.Endpoint;DecodeInline('port-preview',Endpoint);
   Before:=Driver.Changes;Port.Text:='0';Check((LoadToolsConfig.LivePort=18766)and(Driver.Changes=Before),'an incomplete invalid port cannot persist or publish a viewing URL');Port.Text:='18766';
   I:=NIC.Items.IndexOf('127.0.0.1');NIC.ItemIndex:=I;NIC.OnChange(NIC);Check((Driver.Changes>Before)and(URL.Text=Driver.Endpoint),'network interface selection uses the existing immediate controller callback');
   Driver.State:=lpsRunning;Endpoint:=Driver.Endpoint;F.UpdateLiveState(lpsRunning,Endpoint,'');OldKey:=Key.Text;Key.Text:='next-broadcast';
   Check((LoadToolsConfig.LiveAccessKey='next-broadcast')and(URL.Text=Endpoint),'editing a running key saves the next key without replacing the current URL');DecodeInline('running-original-key',Endpoint);
   Driver.State:=lpsIdle;Driver.Command(F,lpcInterface);Endpoint:=Driver.Endpoint;Check(Pos('/next-broadcast/',Endpoint)>0,'stopped preview adopts the saved next-broadcast key');DecodeInline('next-preview',Endpoint);
   Before:=F.Encodes;Key.Text:='invalid key';F.UpdateLiveState(lpsIdle,Endpoint,'');Check((Key.Text='invalid key')and(F.Encodes=Before),'routine preview updates preserve a nonempty invalid key draft');Key.Text:='next-broadcast';
   RandomButton.Click;C:=LoadToolsConfig;Check((Length(C.LiveAccessKey)=32)and(Key.Text=C.LiveAccessKey),'random button still persists and displays a real 32-character key');Endpoint:=Driver.Endpoint;DecodeInline('random-preview',Endpoint);
   Key.Text:='';C:=LoadToolsConfig;Endpoint:=Driver.Endpoint;
   Check((C.LiveAccessKey='')and(Key.Text='')and(Endpoint='http://127.0.0.1:18766/'),'clearing the key gives a root viewing URL without an automatic replacement');
   DecodeInline('password-free-root',Endpoint);CopyButton.Click;
   Check((Driver.Copied=Endpoint)and(LoadToolsConfig.LiveAccessKey=''),'copying the root viewing URL does not generate a key');
   Source:=CurrentLanguage;
   for L:=alTraditionalChinese to alArabic do begin SelectApplicationLanguage(LanguageCodes[L]);F.RefreshLanguage(Source);Source:=L;
    Check(Hint.Caption=Tr('手机扫码访问'),'scan label updates in '+LanguageCodes[L]);Check(Key.Text=C.LiveAccessKey,'language changes preserve the access key in '+LanguageCodes[L]);
    Check(PasteLabel.Caption=Tr('允许粘贴文件'),'paste permission label updates in '+LanguageCodes[L]);
    Check(Key.TextHint=Tr('留空不设密码'),'password-free guidance follows the selected UI language '+LanguageCodes[L]);
   end;
   SelectApplicationLanguage('zh-CN');F.RefreshLanguage(Source);
   Check(not F.Visible and TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'all GUI surfaces and services remain hidden and isolated');
   Check((Driver.Starts=0)and(Driver.Stops=0),'preview, copy, QR, permissions and preferences never start or stop a broadcast');
   Check(not TCheckBox(F.FindComponent('ApplicationAutoStart')).Checked,'save fixture cannot enter the Windows startup registration branch');
   PasteLabel.OnClick(PasteLabel);TButton(F.FindComponent('SettingsSave')).Click;
   Check(LoadToolsConfig.LivePasteAllowed and F.ToolsValue.LivePasteAllowed,'real Save action persists the independent paste permission');
   PasteLabel.OnClick(PasteLabel);TButton(F.FindComponent('SettingsCancel')).Click;
   Check(LoadToolsConfig.LivePasteAllowed,'real Cancel action preserves the previously committed paste permission');
   FreeAndNil(F);F:=TSettings.CreateSettings(nil,LoadConfig);F.ShowInTaskbar:=stNever;F.Position:=poDesigned;F.SetBounds(24000,24000,F.Width,F.Height);
   Check(TCheckBox(F.FindComponent('LivePasteAllowed')).Checked,'reopening settings restores the saved paste permission after a cancelled draft');
   WriteLn('PASS ',Checks,' live status QR, preview, switch and DPI checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally F.Free;Driver.Free;StopTestDesktopServices;SelectApplicationLanguage('zh-CN');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
