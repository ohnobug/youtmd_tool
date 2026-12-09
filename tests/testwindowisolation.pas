unit TestWindowIsolation;
{$mode objfpc}{$H+}
interface
procedure HideTestApplicationWindow;
function InitializeTestDesktopServices(AllowSystemCursorChanges:Boolean=False):PtrUInt;
procedure StopTestDesktopServices;
function TestDesktopWidgetsMatch:Boolean;
function TestDesktopWidgetCount:Integer;
function TestApplicationWindowIsolated:Boolean;
implementation
uses Forms,Windows,Classes,SysUtils,DesktopServices,WidgetModel,AppConfig,ToolsConfig,CopyFeedback;
type TTestCopyFeedback=class
 procedure Ignore(const Event:TCopyFeedbackEvent);
end;
var TestCopyFeedback:TTestCopyFeedback;
procedure TTestCopyFeedback.Ignore(const Event:TCopyFeedbackEvent);
begin end;
var TestHost:HWND;TestProfile:UnicodeString;TestConfigPath:string;TestProfileBound:Boolean;
function LocalAppDataValue:UnicodeString;
var N:DWORD;
begin
  N:=GetEnvironmentVariableW('LOCALAPPDATA',nil,0);if N=0 then Exit('');SetLength(Result,N);
  N:=GetEnvironmentVariableW('LOCALAPPDATA',PWideChar(Result),Length(Result));SetLength(Result,N);
end;
procedure StopTestDesktopServices;
var Previous:UnicodeString;
begin
  if not TestProfileBound then Exit;
  Previous:=LocalAppDataValue;
  if not SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(TestProfile))then RaiseLastOSError;
  try
    if not SameText(ConfigFileName,TestConfigPath)then raise Exception.Create('Isolated desktop services changed configuration destination');
    StopServices;
  finally
    if Previous=''then SetEnvironmentVariableW('LOCALAPPDATA',nil)
    else SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(Previous));
  end;
end;
procedure HideTestApplicationWindow;
var W:HWND;Ex:PtrInt;
begin
  // LCL's application proxy can become visible when an offscreen form or
  // modal is shown. stNever on the form does not style this separate HWND.
  W:=Application.Handle;if W=0 then Exit;Ex:=GetWindowLongPtrW(W,GWL_EXSTYLE);
  SetWindowLongPtrW(W,GWL_EXSTYLE,(Ex and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
  ShowWindow(W,SW_HIDE);
end;
function TestApplicationWindowIsolated:Boolean;
var Ex:PtrInt;
begin Ex:=GetWindowLongPtrW(Application.Handle,GWL_EXSTYLE);Result:=((Ex and WS_EX_TOOLWINDOW)<>0)and((Ex and WS_EX_APPWINDOW)=0);end;
function InitializeTestDesktopServices(AllowSystemCursorChanges:Boolean):PtrUInt;
var I,X,Y:Integer;Bounds,Overlap:TRect;ProcessID:DWORD;ProfilePath,AllowedRoot:string;
begin
  if TestHost=0 then begin
    TestProfile:=LocalAppDataValue;ProfilePath:=IncludeTrailingPathDelimiter(ExpandFileName(UTF8Encode(TestProfile)));
    AllowedRoot:=IncludeTrailingPathDelimiter(ExpandFileName(ToolsRoot+'\lib'));
    if(TestProfile='')or not SameText(Copy(ProfilePath,1,Length(AllowedRoot)),AllowedRoot)then
      raise Exception.Create('Set an isolated LOCALAPPDATA directory under project lib before initializing desktop test services');
    TestConfigPath:=ConfigFileName;TestProfileBound:=True;
    X:=0;Y:=0;for I:=0 to Screen.MonitorCount-1 do begin if Screen.Monitors[I].BoundsRect.Right>X then X:=Screen.Monitors[I].BoundsRect.Right;if Screen.Monitors[I].BoundsRect.Bottom>Y then Y:=Screen.Monitors[I].BoundsRect.Bottom;end;
    TestHost:=CreateWindowExW(WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE,'STATIC','Isolated desktop test host',WS_POPUP,X+4096,Y+4096,4096,4096,0,0,HInstance,nil);
    if TestHost=0 then RaiseLastOSError;
    // EmbedWindow correctly requires a visible ancestor. Keep WS_VISIBLE for
    // real renderer validation, while its entire surface stays offscreen.
    ShowWindow(TestHost,SW_SHOWNOACTIVATE);GetWindowRect(TestHost,Bounds);GetWindowThreadProcessID(TestHost,@ProcessID);
    if ProcessID<>GetCurrentProcessID then raise Exception.Create('Test host belongs to another process');
    for I:=0 to Screen.MonitorCount-1 do if IntersectRect(Overlap,Bounds,Screen.Monitors[I].BoundsRect)then raise Exception.Create('Test host intersects a visible monitor');
    InitializeServices(TestHost,AllowSystemCursorChanges);
  end;
  Result:=TestHost;
end;
function CountWidget(Wnd:HWND;Param:LPARAM):BOOL;stdcall;
var ClassName:array[0..127]of WideChar;
begin
  Result:=True;GetClassNameW(Wnd,ClassName,Length(ClassName));
  if WideString(ClassName)='OffWorkCountdown.V16.Widget'then Inc(PInteger(Param)^);
end;
function TestDesktopWidgetCount:Integer;
begin Result:=0;if TestHost<>0 then EnumChildWindows(TestHost,@CountWidget,LPARAM(@Result));end;
function TestDesktopWidgetsMatch:Boolean;
var I,J,EnabledCount:Integer;M:TClockInstance;Wnd:HWND;
begin
  Result:=False;if TestHost=0 then Exit;EnabledCount:=0;
  for I:=0 to Services.Clocks.Collection.Count-1 do begin M:=Services.Clocks.Collection.Item(I);Wnd:=Services.Clocks.WindowFor(M);
    if M.Enabled then begin
      Inc(EnabledCount);if(Wnd=0)or(GetParent(Wnd)<>TestHost)then Exit;
      for J:=0 to I-1 do if Services.Clocks.Collection.Item(J).Enabled and(Services.Clocks.WindowFor(Services.Clocks.Collection.Item(J))=Wnd)then Exit;
    end else if Wnd<>0 then Exit;
  end;
  Result:=TestDesktopWidgetCount=EnabledCount;
end;
initialization
  TestCopyFeedback:=TTestCopyFeedback.Create;
  SetCopyFeedbackSink(@TestCopyFeedback.Ignore);
finalization
  SetCopyFeedbackSink(nil);TestCopyFeedback.Free;
  if TestHost<>0 then begin
    try StopTestDesktopServices;
    finally DestroyWindow(TestHost);TestHost:=0;end;
  end;
end.
