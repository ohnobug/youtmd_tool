program LiveCopyTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Windows,Controls,StdCtrls,fpjson,
  DesktopTools,SettingsDialog,ToolsConfig,AppConfig,TestWindowIsolation,NativeClipboardText,LiveAddressUtils;
type
 TCopyTools=class(TDesktopTools)
 public Publishing:Boolean;Attempts,FailThrough:Integer;Copied,LastNotice:string;
  procedure Snapshot(Kind:Integer);procedure Notice(const Text:string);
 protected function LivePublisherActive:Boolean;override;
  procedure StopLivePublisher;override;
  procedure WriteLiveClipboard(const Text:string);override;
  procedure GetLiveInterfaces(List:TStrings);override;
  function InteractiveSessionWindows:Boolean;override;
 end;
var Owner:TForm;Tools:TCopyTools;Workspace:TClockSettingsForm;CopyButton,StopButton:TButton;
 Address,Draft:TEdit;Hotkey:TComboBox;Feedback:TLabel;C:TDesktopToolsConfig;
 Previous,Base,URL,OldKey:string;Checks,I,Before,PPI:Integer;NativeStart,NativeEnd:DWORD;NR,UR,KR,RR,CR:TRect;
 NIC:TComboBox;AccessKey:TEdit;RandomKey:TButton;API:TClipboardTextAPI;
 FakeOpens,FakeFailThrough:Integer;PutText:string;LastOwner:HWND;
procedure Check(Value:Boolean;const Text:string);
begin Inc(Checks);if not Value then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
function TCopyTools.LivePublisherActive:Boolean;begin Result:=Publishing;end;
function TCopyTools.InteractiveSessionWindows:Boolean;begin Result:=False;end;
procedure TCopyTools.StopLivePublisher;begin Publishing:=False;end;
procedure TCopyTools.GetLiveInterfaces(List:TStrings);
begin List.Clear;List.Add('192.168.10.20');List.Add('192.168.10.21');List.Add('172.20.2.1');List.Add('10.2.3.4');List.Add('0.0.0.0');List.Add('127.0.0.1');end;
function FakeOpen(AOwner:HWND):BOOL;stdcall;
begin Inc(FakeOpens);LastOwner:=AOwner;Result:=FakeOpens>FakeFailThrough;if not Result then SetLastError(ERROR_ACCESS_DENIED);end;
function FakeEmpty:BOOL;stdcall;begin Result:=True;end;
function FakeClose:BOOL;stdcall;begin Result:=True;end;
function FakePut(Format:UINT;Data:THandle):THandle;stdcall;
var P:Pointer;
begin
 if Format<>CF_UNICODETEXT then raise Exception.Create('unexpected native clipboard format');
 P:=GlobalLock(Data);try PutText:=UTF8Encode(UnicodeString(PWideChar(P)));finally GlobalUnlock(Data);end;
 GlobalFree(Data);Result:=Data; // Emulate system ownership without using the actual clipboard.
end;
procedure TCopyTools.WriteLiveClipboard(const Text:string);
begin Inc(Attempts);FakeFailThrough:=FailThrough;WriteClipboardTextUsing(Owner.Handle,Text,API);Copied:=PutText;end;
procedure TCopyTools.Notice(const Text:string);begin LastNotice:=Text;end;
procedure TCopyTools.Snapshot(Kind:Integer);
var O:TJSONObject;A:TJSONArray;
begin
 O:=TJSONObject.Create(['viewers',2,'maxViewers',10]);
 try
  if Kind<>2 then begin
   A:=TJSONArray.Create;O.Add('urls',A);
   if Kind=0 then begin A.Add('http://192.168.10.20:8765/session-one/');A.Add('http://172.20.2.1:8765/session-one/');A.Add('http://10.2.3.4:8765/session-one/');A.Add('http://127.0.0.1:8765/session-one/');end;
   if Kind=3 then begin A.Add('');A.Add('javascript:invalid');end;
   if Kind=4 then A.Add('http://192.168.10.21:9876/session-two/');
  end;
  ApplyLiveStatus(2,O);
 finally O.Free;end;
end;
procedure NativeCopy;
begin CopyButton.HandleNeeded;SendMessageW(CopyButton.Handle,BM_CLICK,0,0);end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 API:=SystemClipboardTextAPI;API.Open:=@FakeOpen;API.Empty:=@FakeEmpty;API.Put:=@FakePut;API.Close:=@FakeClose;
 Base:=ExpandFileName('lib\agent-live-interface\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Owner:=nil;Tools:=nil;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;
   C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';
   C.ScreenshotDir:=Base+'\shots';C.RecordDir:=Base+'\records';SaveToolsConfig(C);
   Owner:=TForm.CreateNew(nil);Owner.ShowInTaskbar:=stNever;Owner.Position:=poDesigned;Owner.SetBounds(20000,20000,200,100);
   Tools:=TCopyTools.Create(Owner,nil);Tools.Publishing:=True;Tools.Snapshot(0);URL:=Tools.CurrentLiveURL;
   Workspace:=Tools.SettingsWorkspace;Workspace.ShowInTaskbar:=stNever;Workspace.Position:=poDesigned;Workspace.SetBounds(20000,20000,Workspace.Width,Workspace.Height);
   Workspace.SelectToolPage(4);CopyButton:=nil;StopButton:=nil;Address:=nil;Draft:=nil;
   for I:=0 to Workspace.ComponentCount-1 do begin
    if(Workspace.Components[I]is TButton)and(TButton(Workspace.Components[I]).Caption='复制')then CopyButton:=TButton(Workspace.Components[I]);
    if(Workspace.Components[I]is TButton)and(TButton(Workspace.Components[I]).Caption='停止直播')then StopButton:=TButton(Workspace.Components[I]);
    if(Workspace.Components[I]is TEdit)and TEdit(Workspace.Components[I]).ReadOnly then Address:=TEdit(Workspace.Components[I]);
    if(Workspace.Components[I]is TEdit)and(TEdit(Workspace.Components[I]).Text=C.ScreenshotDir)then Draft:=TEdit(Workspace.Components[I]);
   end;
   Check((CopyButton<>nil)and(CopyButton.Enabled)and(Address<>nil)and(StopButton<>nil),'opening settings during an already-ready stream exposes the actual enabled copy command');
   Check((Address.Text=URL)and(URL='http://192.168.10.20:8765/session-one/'),'the hot-live workspace receives the current controller address');
   Address.SelStart:=7;Address.SelLength:=8;Tools.Snapshot(0);
   Check((Address.SelStart=7)and(Address.SelLength=8),'routine status polling preserves the address selection instead of clearing and rewriting its text');
   SendMessageW(Address.Handle,EM_GETSEL,WPARAM(@NativeStart),LPARAM(@NativeEnd));
   Check((NativeStart=7)and(NativeEnd=15),'the actual native address edit retains the selected range across polling');
   Tools.Snapshot(1);Check((Tools.CurrentLiveURL=URL)and(Address.Text=URL)and CopyButton.Enabled,'an empty running snapshot preserves the same session ready address');
   Tools.Snapshot(2);Check((Tools.CurrentLiveURL=URL)and(Address.Text=URL)and CopyButton.Enabled,'an omitted URL list cannot disable copying an already-ready stream');
   Tools.Snapshot(3);Check((Tools.CurrentLiveURL=URL)and(Address.Text=URL),'invalid entries never erase the current valid address');
   Check(Draft<>nil,'an unrelated settings draft exists');Draft.Text:=Base+'\not-saved';
   Hotkey:=TComboBox(Workspace.FindComponent('GlobalHotkey_0'));Hotkey.OnEnter(Hotkey);
   Check(Workspace.EditingHotkey,'the fixture enters the real global-hotkey editing lifecycle');
   Before:=Tools.Attempts;NativeCopy;
   Check((Tools.Attempts=Before+1)and(Tools.Copied=URL),'real settings HWND click writes the controller URL while another field is being edited');
   Check((LoadToolsConfig.ScreenshotDir=C.ScreenshotDir)and(Draft.Text=Base+'\not-saved'),'copying neither saves nor discards unrelated settings drafts');
   Feedback:=TLabel(Workspace.FindComponent('SettingsStatus'));
   Check((Feedback<>nil)and(Pos('已复制',Feedback.Caption)>0),'successful copying has explicit settings-page feedback');
   Hotkey.OnExit(Hotkey);
   Address.Text:='';Before:=Tools.Attempts;NativeCopy;
   Check((Tools.Attempts=Before+1)and(Tools.Copied=URL)and(Address.Text=URL),'copy resolves the current controller address even when a display field was stale');
   Tools.Snapshot(4);URL:='http://192.168.10.21:9876/session-two/';Before:=Tools.Attempts;NativeCopy;
   Check((Tools.CurrentLiveURL=URL)and(Tools.Copied=URL)and(Tools.Attempts=Before+1),'a changed valid publisher address replaces the old value for the next click');
   Tools.FailThrough:=Tools.Attempts+2;Before:=Tools.Attempts;NativeCopy;
   Check((Tools.Attempts=Before+3)and(Tools.Copied=URL),'the actual settings click retries a temporarily busy mock clipboard');
   Tools.FailThrough:=Tools.Attempts+4;Before:=Tools.Attempts;NativeCopy;
   Check((Tools.Attempts=Before+4)and(Pos('复制失败',Feedback.Caption)>0)and(Pos('OpenClipboard',Feedback.Hint)>0),'silent native OpenClipboard refusal is bounded and reported in the settings page');
   Check((Address.Text=URL)and CopyButton.Enabled and(Tools.CurrentLiveURL=URL),'a clipboard failure leaves the running address available for retry');
   Tools.FailThrough:=0;NativeCopy;Check(Pos('已复制',Feedback.Caption)>0,'a successful explicit retry replaces the previous failure feedback');
   Check((LastOwner=Owner.Handle)and(PutText=URL),'real eager CF_UNICODETEXT backend uses the controller owner and transfers the full address');
   Tools.Snapshot(0);NIC:=TComboBox(Workspace.FindComponent('LiveNetworkInterface'));AccessKey:=TEdit(Workspace.FindComponent('LiveAccessKey'));RandomKey:=TButton(Workspace.FindComponent('LiveRandomAccessKey'));
   Check((NIC<>nil)and(AccessKey<>nil)and(RandomKey<>nil),'live settings expose the actual network and public-key controls');
   NIC.Items.Clear;Tools.GetLiveInterfaces(NIC.Items);NIC.ItemIndex:=NIC.Items.IndexOf('172.20.2.1');NIC.OnChange(NIC);URL:='http://172.20.2.1:8765/session-one/';NativeCopy;
   Check(Tools.Publishing and(Tools.CurrentLiveURL=URL)and(Address.Text=URL)and(Tools.Copied=URL),'changing the actual NIC control immediately changes both display and native copy without stopping publication');
   Check(LoadToolsConfig.LiveAddress='172.20.2.1','interface selection persists independently in config JSON');
   NIC.ItemIndex:=NIC.Items.IndexOf('127.0.0.1');NIC.OnChange(NIC);URL:='http://127.0.0.1:8765/session-one/';NativeCopy;
   Check((Tools.CurrentLiveURL=URL)and(Tools.Copied=URL),'loopback is an explicit valid selectable viewing address');
   AccessKey.Text:='Team.Key~_-';
   Check((LoadToolsConfig.LiveAccessKey='Team.Key~_-')and(Tools.CurrentLiveURL=URL)and Tools.Publishing and(Pos('下次开播',Feedback.Caption)>0),'key edits persist for next publication and never replace the current session public path');
   OldKey:=LoadToolsConfig.LiveAccessKey;AccessKey.Text:='bad/key';NativeCopy;
   Check((LoadToolsConfig.LiveAccessKey=OldKey)and(Tools.Copied=URL),'an invalid next-session key neither saves nor prevents copying the active stream');
   RandomKey.HandleNeeded;SendMessageW(RandomKey.Handle,BM_CLICK,0,0);
   Check((Length(AccessKey.Text)=32)and ValidLiveAccessKey(AccessKey.Text,False)and(LoadToolsConfig.LiveAccessKey=AccessKey.Text)and(Tools.CurrentLiveURL=URL),'random-key native button saves a GUID path exclusively for next start');
   NIC.Items.Add('192.0.2.199');NIC.ItemIndex:=NIC.Items.Count-1;NIC.OnChange(NIC);Before:=Tools.Attempts;
   Check((Tools.CurrentLiveURL='')and not Tools.CopyLiveURL and(Tools.Attempts=Before),'unavailable saved interface refuses to copy a stale address from another NIC');
   NIC.ItemIndex:=NIC.Items.IndexOf('172.20.2.1');NIC.OnChange(NIC);URL:='http://172.20.2.1:8765/session-one/';
   for PPI in[96,144,192]do begin
    Workspace.AutoAdjustLayout(lapAutoAdjustForDPI,Workspace.PixelsPerInch,PPI,1,1);
    NIC.HandleNeeded;AccessKey.HandleNeeded;RandomKey.HandleNeeded;Address.HandleNeeded;CopyButton.HandleNeeded;
    GetWindowRect(NIC.Handle,NR);GetWindowRect(Address.Handle,UR);GetWindowRect(AccessKey.Handle,KR);GetWindowRect(RandomKey.Handle,RR);GetWindowRect(RandomKey.Parent.Handle,CR);
    Check((NR.Bottom<UR.Top)and(KR.Right<=RR.Left)and(RR.Right<=CR.Right),
     'network, view URL and key rows remain separated inside the status card at '+IntToStr(PPI)+' DPI');
    Before:=Tools.Attempts;NativeCopy;
    Check((Tools.Attempts=Before+1)and(Tools.Copied=URL),'native copy command still uses the selected interface at '+IntToStr(PPI)+' DPI');
   end;
   Workspace.Close;Application.ProcessMessages;
   Workspace:=Tools.SettingsWorkspace;Workspace.ShowInTaskbar:=stNever;Workspace.Position:=poDesigned;Workspace.SetBounds(20000,20000,Workspace.Width,Workspace.Height);Workspace.SelectToolPage(4);
   CopyButton:=TButton(Workspace.FindComponent('LiveCopyAddress'));Address:=TEdit(Workspace.FindComponent('LiveAccessURL'));Feedback:=TLabel(Workspace.FindComponent('SettingsStatus'));
   StopButton:=nil;for I:=0 to Workspace.ComponentCount-1 do if(Workspace.Components[I]is TButton)and(TButton(Workspace.Components[I]).Caption='停止直播')then StopButton:=TButton(Workspace.Components[I]);
   Check(Tools.Publishing and(CopyButton<>nil)and CopyButton.Enabled and(Address.Text=URL),'closing and reopening settings preserves the ongoing stream address');
   Before:=Tools.Attempts;NativeCopy;Check((Tools.Attempts=Before+1)and(Tools.Copied=URL),'the newly recreated settings copy command stays connected to the live controller');
   StopButton.HandleNeeded;SendMessageW(StopButton.Handle,BM_CLICK,0,0);
   URL:=Tools.CurrentLiveURL;
   Check(not Tools.Publishing and(URL='http://172.20.2.1:'+IntToStr(LoadToolsConfig.LivePort)+'/'+LoadToolsConfig.LiveAccessKey+'/')and(Address.Text=URL)and CopyButton.Enabled,'explicit stop restores the persisted next-session preview and enables copying');
   Before:=Tools.Attempts;Check(Tools.CopyLiveURL and(Tools.Attempts=Before+1)and(Tools.Copied=URL),'a stopped stream copies its next preview rather than the previous session port and path');
   Check(Pos('已复制',Feedback.Caption)>0,'copying an idle preview reports successful feedback');
   Tools.Publishing:=True;Tools.Snapshot(1);
   Check((Tools.CurrentLiveURL='')and not CopyButton.Enabled,'a fresh session without readiness cannot reuse the previous session address');
   Check(not Workspace.Visible and TestApplicationWindowIsolated and TestDesktopWidgetsMatch,'all windows and services remain in the isolated fixture');
   WriteLn('PASS ',Checks,' live settings copy, status and mock clipboard checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Tools.Free;Owner.Free;StopTestDesktopServices;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
