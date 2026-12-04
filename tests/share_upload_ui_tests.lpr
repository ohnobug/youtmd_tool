program ShareUploadUITests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,WinSock,Controls,StdCtrls,Spin,
 NativeShare,V16Pages,DesktopServices,V16Storage,fpjson,TestWindowIsolation;
var Base,Folder,OldProfile,OriginalURL,EditedURL:string;Owner:TForm;Page:TSharePage;
 Upload,Chat:TCheckBox;UploadLabel,ChatLabel,AddressError:TLabel;URL:TEdit;Listen:TComboBox;Port:TSpinEdit;
 Toggle,ApplyButton,CopyButton,QRButton:TButton;Status:TComponent;EnterKey:Word;
 C:TShareConfig;W:TWSAData;K,Count,PPI,NewPort:Integer;O:TJSONObject;Reloaded:TNativeShare;
procedure Check(OK:Boolean;const Text:string);
begin Inc(Count);if not OK then raise Exception.Create('FAIL '+Text);WriteLn('PASS ',Text);end;
function FreePort:Integer;
var S:TSocket;A:TSockAddrIn;N:Integer;
begin
 S:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
 try FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);
  if bind(S,A,SizeOf(A))<>0 then raise Exception.Create('bind');N:=SizeOf(A);getsockname(S,A,N);Result:=ntohs(A.sin_port);
 finally closesocket(S);end;
end;
begin
 try
  Application.Initialize;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  Base:=ExpandFileName('lib\share-live-permission\ui-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));
  Folder:=Base+'\synthetic-files';ForceDirectories(Folder);SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));
  InitializeTestDesktopServices;HideTestApplicationWindow;WSAStartup($202,W);Owner:=nil;Page:=nil;Reloaded:=nil;
  try
   C.Root:=Folder;C.Address:='127.0.0.1';C.Port:=FreePort;C.Upload:=True;C.Enabled:=False;
   Services.Share.Configure(C);OriginalURL:=Services.Share.URL;
   Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Page:=TSharePage.Create(Owner);Page.Parent:=Owner;HideTestApplicationWindow;
   Upload:=TCheckBox(Page.FindComponent('ShareUploadAllowed'));Chat:=TCheckBox(Page.FindComponent('ShareChatEnabled'));
   UploadLabel:=TLabel(Page.FindComponent('ShareUploadLabel'));ChatLabel:=TLabel(Page.FindComponent('ShareChatLabel'));
   URL:=TEdit(Page.FindComponent('ShareAccessURL'));Listen:=TComboBox(Page.FindComponent('ShareListenAddress'));Port:=TSpinEdit(Page.FindComponent('SharePort'));
   ApplyButton:=TButton(Page.FindComponent('ShareApplyAddress'));AddressError:=TLabel(Page.FindComponent('ShareAddressError'));
   CopyButton:=TButton(Page.FindComponent('ShareCopyAddress'));QRButton:=TButton(Page.FindComponent('ShareQRCode'));Status:=Page.FindComponent('ShareServiceStatus');Toggle:=nil;
   for K:=0 to Page.ComponentCount-1 do begin
    if Page.Components[K]is TLabel then Check((TLabel(Page.Components[K]).Caption<>'地址模式')and(TLabel(Page.Components[K]).Caption<>'访问权限'),'removed address mode and permission rows stay absent');
    if(Page.Components[K]is TButton)and(TButton(Page.Components[K]).Caption='开启服务')then Toggle:=TButton(Page.Components[K]);
   end;
   Check((Upload<>nil)and(Chat<>nil)and(URL<>nil)and(Listen<>nil)and(Port<>nil)and(Toggle<>nil),'sharing settings expose real native controls');
   Check((Page.FindComponent('ShareFixedAddress')=nil)and(Status<>nil)and(Listen.Parent=Status),'listen address belongs to service status and random/fixed switch is absent');
   Check(not Services.Share.Running and not URL.ReadOnly and(URL.Text=OriginalURL)and(OriginalURL=Format('http://127.0.0.1:%d/',[C.Port])),'idle service previews an editable root address without a token');
   Check(CopyButton.Enabled and QRButton.Enabled and ApplyButton.Visible,'preview offers copy and QR before starting');
   NewPort:=FreePort;URL.Text:=Format('http://localhost:%d/',[NewPort]);ApplyButton.Click;
   Check(not Services.Share.Running and(Services.Share.Config.Port=NewPort)and(Services.Share.Config.Address='127.0.0.1'),'idle address editing persists local host and port without starting');
   Check((URL.Text=Services.Share.URL)and(Port.Value=NewPort)and not AddressError.Visible,'Apply synchronizes port and normalized preview');
   Listen.Text:='0.0.0.0';Listen.OnChange(Listen);NewPort:=FreePort;Port.Value:=NewPort;
   Check(URL.Text=ShareAccessURL('0.0.0.0',NewPort),'listen address and port edits update the stopped preview');
   ApplyButton.Click;Check((Services.Share.Config.Address='0.0.0.0')and not Services.Share.Running,'all-interface selection is not replaced by its displayed IP');
   URL.Text:=Format('http://127.0.0.1:%d/',[NewPort]);ApplyButton.Click;OriginalURL:=Services.Share.URL;
   Toggle.Click;Check(Services.Share.Running and(URL.Text=OriginalURL),'start opens the prefilled root address');
   Check(not Port.Enabled and not Listen.Enabled and not URL.ReadOnly,'live URL remains editable while separate binding controls are read only');
   Upload.Checked:=False;
   Check(Services.Share.Running and not Services.Share.UploadAllowed and(URL.Text=OriginalURL),'upload checkbox revokes upload without changing URL or listener');
   O:=LoadState('share');try Check(not O.Get('upload',True)and O.Get('enabled',False),'upload permission persists while sharing stays enabled');finally O.Free;end;
   UploadLabel.OnClick(UploadLabel);Check(Upload.Checked and Services.Share.UploadAllowed,'upload label restores actual permission');
   Check(Chat.Checked and Services.Share.ChatEnabled,'fresh sharing enables chat by default');Chat.Checked:=False;
   Check(Services.Share.Running and not Services.Share.ChatEnabled and Services.Share.UploadAllowed,'chat checkbox disables chat independently of ordinary uploads');
   O:=LoadState('share');try Check(not O.Get('chatEnabled',True)and O.Get('enabled',False),'chat setting persists immediately');finally O.Free;end;
   ChatLabel.OnClick(ChatLabel);Check(Chat.Checked and Services.Share.ChatEnabled and(Services.Share.URL=OriginalURL),'chat label restores chat without replacing the root address');
   URL.Text:='http://example.invalid:8080/';ApplyButton.Click;
   Check(AddressError.Visible and(Services.Share.URL=OriginalURL)and Services.Share.Running,'external host edit fails inline and preserves the running service');
   URL.Text:=OriginalURL+'old-token/';ApplyButton.Click;
   Check(AddressError.Visible and(Services.Share.URL=OriginalURL),'token or arbitrary path suffixes are not published');
   NewPort:=FreePort;EditedURL:=Format('http://127.0.0.1:%d/',[NewPort]);URL.Text:=EditedURL;EnterKey:=VK_RETURN;URL.OnKeyDown(URL,EnterKey,[]);
   Check((EnterKey=0)and(Services.Share.URL=EditedURL)and Services.Share.Running and(Port.Value=NewPort),'Enter applies a new listening port and consumes the default form key');
   OriginalURL:=Services.Share.URL;URL.Text:='http://invalid-draft/';Upload.Checked:=False;Chat.Checked:=False;
   Check(URL.Text='http://invalid-draft/','permission changes preserve an unfinished address draft');
   URL.Text:=OriginalURL;ApplyButton.Click;Page.Save;
   Check(Services.Share.Running and(Services.Share.URL=OriginalURL),'Save preserves the committed listener and permissions');
   for PPI in[96,144,192]do begin
    Owner.AutoAdjustLayout(lapAutoAdjustForDPI,Owner.PixelsPerInch,PPI,1,1);
    Check((URL.Parent.Left+URL.Parent.Width<ApplyButton.Left)and(ApplyButton.Left+ApplyButton.Width<CopyButton.Left)and(CopyButton.Left+CopyButton.Width<CopyButton.Parent.ClientWidth),'editor and actions stay separate at DPI '+IntToStr(PPI));
    Check((Listen.Parent=Status)and(Listen.Left+Listen.Width<=Listen.Parent.ClientWidth)and(AddressError.Left+AddressError.Width<=AddressError.Parent.ClientWidth),'status card contains listen address and error at DPI '+IntToStr(PPI));
    Check((Upload.Left+Upload.Width<ChatLabel.Left)and(ChatLabel.Left+ChatLabel.Width<Chat.Left)and(Chat.Left+Chat.Width<=Chat.Parent.ClientWidth),'upload and chat remain separate at DPI '+IntToStr(PPI));
   end;
   URL.Text:='http://bad/unfinished';Toggle.Click;
   Check(not Services.Share.Running and not Services.Share.Config.Enabled,'invalid draft cannot prevent stopping the service');
   URL.Text:=OriginalURL;ApplyButton.Click;
   Check((URL.Text=OriginalURL)and CopyButton.Enabled and QRButton.Enabled,'stop preserves the editable copyable address');
   O:=LoadState('share');try Check(not O.Get('upload',True)and not O.Get('chatEnabled',True)and not O.Get('enabled',True),'stop preserves both chosen permissions');finally O.Free;end;
   Page.Free;Page:=nil;StopServices;Reloaded:=TNativeShare.Create;
   Check(not Reloaded.Running and(Reloaded.URL=OriginalURL),'recreation restores the address without starting a listener');
   Check(not Reloaded.ChatEnabled and not Reloaded.UploadAllowed,'recreation restores independent permissions');
   Reloaded.SetUploadAllowed(True);Reloaded.SetChatEnabled(True);Reloaded.Free;Reloaded:=TNativeShare.Create;
   Check(Reloaded.ChatEnabled and Reloaded.UploadAllowed and not Reloaded.Running,'idle permissions persist independently of listener state');
   Check(not Owner.Visible,'fixture never displays a user-facing settings window');WriteLn('PASS ',Count,' native root address and permission UI checks');
  finally Reloaded.Free;Page.Free;Owner.Free;StopServices;WSACleanup;SetEnvironmentVariable('LOCALAPPDATA',PChar(OldProfile));end;
 except on E:Exception do begin WriteLn(E.ClassName+': '+E.Message);Halt(1);end;end;
end.
