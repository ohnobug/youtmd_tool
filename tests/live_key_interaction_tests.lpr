program LiveKeyInteractionTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,ExtCtrls,
 SettingsDialog,DesktopTools,ToolsConfig,AppConfig,RegionPicker,TestWindowIsolation;
type
 TFlow=class(TDesktopTools)
 protected
  procedure GetLiveInterfaces(List:TStrings);override;
  function InteractiveSessionWindows:Boolean;override;
 end;
var Flow:TFlow;Owner:TForm;F:TClockSettingsForm;Recording:TRegionPicker;Key:TEdit;
 Box:TScrollBox;C:TDesktopToolsConfig;Previous,Base,DesktopName,InputName:string;
 Desktop:HDESK;Checks,PPI,I:Integer;MessageHook:HHOOK;
 Startup:Windows.TStartupInfoW;ProcessInfo:Windows.TProcessInformation;
 DesktopWide,CommandWide:UnicodeString;Log:TStringList;ChildCode,WaitResult:DWORD;
const ProcProp='Youtmd.LiveKeyInteraction.Proc';
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
procedure TFlow.GetLiveInterfaces(List:TStrings);begin List.Clear;List.Add('127.0.0.1');end;
function TFlow.InteractiveSessionWindows:Boolean;begin Result:=False;end;
function DesktopObjectName(D:HDESK):string;
var Buffer:array[0..255]of WideChar;Required:DWORD;
begin Result:='';Required:=0;if GetUserObjectInformationW(D,UOI_NAME,@Buffer[0],SizeOf(Buffer),Required)then Result:=UTF8Encode(UnicodeString(PWideChar(@Buffer[0])));end;
function FixtureProc(W:HWND;M:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Old:WNDPROC;P:PWindowPos;
begin
 if M=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(LP);P^.x:=24000;P^.y:=24000;P^.flags:=P^.flags and not SWP_NOMOVE;end;
 Old:=WNDPROC(GetPropW(W,ProcProp));Result:=CallWindowProcW(Old,W,M,WP,LP);
 if M=WM_NCDESTROY then RemovePropW(W,ProcProp);
end;
function OwnMessages(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var M:PCWPSTRUCT;W:TWinControl;Old:PtrInt;P:PWindowPos;
begin
 if Code>=0 then begin M:=PCWPSTRUCT(LP);W:=FindControl(M^.hwnd);
  if W is TCustomForm then begin
   if GetPropW(M^.hwnd,ProcProp)=0 then begin Old:=GetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC);SetPropW(M^.hwnd,ProcProp,THandle(Old));SetWindowLongPtrW(M^.hwnd,GWLP_WNDPROC,PtrInt(@FixtureProc));end;
   if M^.message=WM_WINDOWPOSCHANGING then begin P:=PWindowPos(M^.lParam);P^.x:=24000;P^.y:=24000;P^.flags:=P^.flags and not SWP_NOMOVE;end;
  end;
 end;Result:=CallNextHookEx(MessageHook,Code,WP,LP);
end;
procedure Pump;
begin Application.ProcessMessages;HideTestApplicationWindow;end;
procedure CheckEditable;
var Parent:TWinControl;Point,ScreenPoint:TPoint;W,Next:HWND;R,View:TRect;
begin
 Parent:=Key;
 while Parent<>nil do begin
  Parent.HandleNeeded;
  Check(Parent.Enabled and IsWindowEnabled(Parent.Handle)and((GetWindowLongPtrW(Parent.Handle,GWL_STYLE)and WS_DISABLED)=0),
   'native editable ancestor is enabled: '+Parent.ClassName+' '+Parent.Name+' at '+IntToStr(PPI));Parent:=Parent.Parent;
 end;
 Check(not Key.ReadOnly and((GetWindowLongPtrW(Key.Handle,GWL_STYLE)and ES_READONLY)=0),'the actual key HWND has no read-only style at '+IntToStr(PPI));
 GetWindowRect(Key.Handle,R);ScreenPoint:=Types.Point((R.Left+R.Right)div 2,(R.Top+R.Bottom)div 2);
 Parent:=Key.Parent;
 while Parent<>nil do begin Windows.GetClientRect(Parent.Handle,View);Point:=ScreenPoint;Windows.ScreenToClient(Parent.Handle,Point);
  Check(IsWindowVisible(Parent.Handle)and PtInRect(View,Point),'key click is inside a visible ancestor viewport: '+Parent.ClassName+' '+Parent.Name);Parent:=Parent.Parent;
 end;
 W:=F.Handle;
 repeat Point:=ScreenPoint;Windows.ScreenToClient(W,Point);Next:=ChildWindowFromPointEx(W,Point,CWP_SKIPINVISIBLE or CWP_SKIPDISABLED or CWP_SKIPTRANSPARENT);
  if(Next=0)or(Next=W)then Break;W:=Next;
 until False;
 Check(W=Key.Handle,'a native hit-test through all child windows lands on the key edit rather than a cover or sibling at '+IntToStr(PPI));
 Point:=Key.ScreenToClient(ScreenPoint);SendMessageW(Key.Handle,WM_LBUTTONDOWN,MK_LBUTTON,LPARAM((Point.Y shl 16)or(Point.X and $FFFF)));
 SendMessageW(Key.Handle,WM_LBUTTONUP,0,LPARAM((Point.Y shl 16)or(Point.X and $FFFF)));Pump;
 Check(GetFocus=Key.Handle,'the actual native mouse-click path gives the key edit keyboard focus on the isolated desktop at '+IntToStr(PPI));
end;
procedure ChildFixture;
var Input:HDESK;
begin
 DesktopName:=DesktopObjectName(GetThreadDesktop(GetCurrentThreadID));Input:=OpenInputDesktop(0,False,DESKTOP_READOBJECTS);
 try InputName:=DesktopObjectName(Input);finally if Input<>0 then CloseDesktop(Input);end;
 WriteLn('INFO desktop=',DesktopName,' input=',InputName);Flush(Output);
 Check((Pos('YoutmdKeyTest-',DesktopName)=1)and not SameText(DesktopName,InputName),'fixture runs on a separate non-input Windows desktop, never the user desktop');
 Application.Initialize;HideTestApplicationWindow;InitializeTestDesktopServices;
 MessageHook:=SetWindowsHookExW(WH_CALLWNDPROC,@OwnMessages,0,GetCurrentThreadID);
 try
  C:=LoadToolsConfig;C.ScreenshotKey:='';C.RecordKey:='';C.RecordStopKey:='';C.RecordPauseKey:='';C.LiveKey:='';C.LiveStopKey:='';C.LiveAddress:='127.0.0.1';C.LiveAccessKey:='old-key';C.ScreenshotDir:=Base+'\shots';C.RecordDir:=Base+'\recordings';SaveToolsConfig(C);
  Application.CreateForm(TForm,Owner);Owner.ShowInTaskbar:=stNever;Owner.Hide;
  Flow:=TFlow.Create(Owner,nil);F:=Flow.SettingsWorkspace;F.SelectToolPage(4);
  Key:=TEdit(F.FindComponent('LiveAccessKey'));Box:=nil;
  Recording:=TRegionPicker.CreatePicker(Types.Rect(24000,24000,24320,24180),'开始录屏',False);
  Recording.ShowPicker;Recording.UpdateSession('录制中 00:01','暂停',True,True);
  F.ShowRestored;Pump;
  for I:=0 to F.ComponentCount-1 do if(F.Components[I]is TScrollBox)and(F.Components[I]=Key.Parent.Parent.Parent)then Box:=TScrollBox(F.Components[I]);
  if Box=nil then raise Exception.Create('live scroll body missing');
  for PPI in[96,144,192]do begin
   if F.PixelsPerInch<>PPI then F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);
   Box.VertScrollBar.Position:=F.Scale96ToForm(458);Pump;CheckEditable;
   for I:=1 to 12 do begin Recording.UpdateSession('录制中 00:02','暂停',True,True);Flow.Poll;Pump;
    Check(GetFocus=Key.Handle,'recording and live status polling preserves actual key edit focus, tick '+IntToStr(I)+' at '+IntToStr(PPI));
   end;
   SendMessageW(Key.Handle,EM_SETSEL,0,-1);SendMessageW(Key.Handle,WM_CHAR,Ord('x'),1);
   Check((Key.Text='x')and(LoadToolsConfig.LiveAccessKey='x'),'a focused enabled native key edit accepts replacement input at '+IntToStr(PPI));
   Check(GetFocus=Key.Handle,'saving a typed key and refreshing its viewing QR does not steal keyboard focus');
   SendMessageW(Key.Handle,WM_CHAR,VK_BACK,1);
   Check((Key.Text='')and(LoadToolsConfig.LiveAccessKey='')and(GetFocus=Key.Handle),'a genuinely focused enabled edit can delete the final character and keep it empty');
  end;
  Check(not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'the application proxy remains hidden and absent from taskbar');
  WriteLn('PASS ',Checks,' actual native key hit-test enablement focus and recording-poll checks');
 finally Recording.Free;Flow.Free;Owner.Free;StopTestDesktopServices;if MessageHook<>0 then UnhookWindowsHookEx(MessageHook);end;
end;
begin
 Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 try
  try
   if ParamStr(1)='--private'then begin
    Base:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');AssignFile(Output,Base+'\child.log');Rewrite(Output);ChildFixture;
   end
   else begin
    Base:=ExpandFileName('lib\live-key-interaction\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
    SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));DesktopName:='YoutmdKeyTest-'+IntToStr(GetCurrentProcessID);
    Desktop:=CreateDesktopW(PWideChar(UTF8Decode(DesktopName)),nil,nil,0,GENERIC_ALL,nil);if Desktop=0 then RaiseLastOSError;
    try
     FillChar(Startup,SizeOf(Startup),0);Startup.cb:=SizeOf(Startup);DesktopWide:=UTF8Decode(DesktopName);Startup.lpDesktop:=PWideChar(DesktopWide);
     CommandWide:=UTF8Decode('"'+ParamStr(0)+'" --private');FillChar(ProcessInfo,SizeOf(ProcessInfo),0);
     // FPC 3.2.2 TProcess exposes Desktop but does not populate lpDesktop on
     // Windows. Use the explicit Unicode Win32 startup field instead.
     if not CreateProcessW(nil,PWideChar(CommandWide),nil,nil,False,CREATE_NO_WINDOW,nil,nil,Startup,ProcessInfo)then RaiseLastOSError;
     try
      WaitResult:=WaitForSingleObject(ProcessInfo.hProcess,60000);
      if WaitResult<>WAIT_OBJECT_0 then begin TerminateProcess(ProcessInfo.hProcess,2);WaitForSingleObject(ProcessInfo.hProcess,5000);raise Exception.Create('Own isolated child exceeded its timeout');end;
      if not GetExitCodeProcess(ProcessInfo.hProcess,ChildCode)then RaiseLastOSError;ExitCode:=ChildCode;
      Log:=TStringList.Create;try if FileExists(Base+'\child.log')then begin Log.LoadFromFile(Base+'\child.log');WriteLn(Log.Text);end;finally Log.Free;end;
     finally CloseHandle(ProcessInfo.hThread);CloseHandle(ProcessInfo.hProcess);end;
    finally CloseDesktop(Desktop);end;
   end;
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
