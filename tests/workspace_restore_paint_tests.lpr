program WorkspaceRestorePaintTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,StdCtrls,Controls,Graphics,
 SettingsDialog,DesktopTools,ToolsConfig,TestWindowIsolation,WorkspaceWindowIsolation,WorkspaceSnapshot;
type TSettingsAccess=class(TClockSettingsForm);
function GuiResources(Process:THandle;Flags:DWORD):DWORD;stdcall;external 'user32.dll' name 'GetGuiResources';
var Owner:TForm;Tools:TDesktopTools;W:TClockSettingsForm;Nav:TListBox;B:TBitmap;
 I,J,X,Y,Ink,InitialInk,Count,BaseGDI:Integer;Base,PreviousProfile:string;C:TColor;
procedure Check(OK:Boolean;const Name:string);
begin if not OK then begin WriteLn('FAIL '+Name);Flush(Output);Halt(1);end;Inc(Count);WriteLn('PASS '+Name);end;
begin
 Application.Initialize;PreviousProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\tests\restore-paint-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);
 SetEnvironmentVariable('LOCALAPPDATA',PChar(Base));InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;
 Owner:=TForm.CreateNew(nil);Tools:=TDesktopTools.Create(Owner,nil);
 try
  W:=Tools.SettingsWorkspace;W.Show;Nav:=nil;
  for J:=0 to W.ComponentCount-1 do if W.Components[J]is TListBox then begin Nav:=TListBox(W.Components[J]);Break;end;
  Nav.ItemIndex:=6;Nav.OnSelectionChange(Nav,True);TSettingsAccess(W).PreparePages;Application.ProcessMessages;
  // Exercise the native state behind the reported empty restore. Windows
  // keeps this state independently of LCL Visible and invalidation flags.
  SendMessageW(W.Handle,WM_SETREDRAW,0,0);
  Check(GetPropW(W.Handle,'SysSetRedraw')<>0,'fixture has a suspended native paint state');
  W.Hide;
  W.Show;
  Check(GetPropW(W.Handle,'SysSetRedraw')=0,'show always resumes native painting before displaying cached pages');
  W.Hide;
  ShowWindow(W.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;
  Check(W.Visible and W.Showing,'a native shell restore synchronizes logical visibility for windowless content');
  W.Hide;SendMessageW(W.Handle,WM_SETREDRAW,1,0);
  Check(not IsWindowVisible(W.Handle)and not W.Visible,'redraw-enable cannot reveal a logically hidden workspace');
  W.Show;Application.ProcessMessages;
  Check(W.Visible and W.Showing,'the real Show restores all graphic children after hidden redraw-enable');
  W.Hide;SetWindowLongPtrW(W.Handle,GWL_STYLE,GetWindowLongPtrW(W.Handle,GWL_STYLE)or WS_VISIBLE);Application.ProcessMessages;
  Check(W.Visible and W.Showing,'a native visibility-style restore synchronizes LCL even without a show notification');
  BaseGDI:=GuiResources(GetCurrentProcess,0);InitialInk:=0;
  for I:=1 to 16 do begin
   SendMessageW(W.Handle,WM_SYSCOMMAND,SC_MINIMIZE,0);Application.ProcessMessages;
   Check(W.Visible and(W.WindowState=wsMinimized),'standard minimize preserves the native taskbar window');
   W.ShowRestored;Application.ProcessMessages;
   Check((Tools.SettingsWorkspace=W)and W.Visible,'restore reuses the same workspace and draft');
   Check(GetPropW(W.Handle,'SysSetRedraw')=0,'restore leaves redraw enabled');
   B:=TBitmap.Create;
   try
    RenderWorkspace(W,B);Ink:=0;
    for Y:=122 to 480 do for X:=138 to 476 do begin
     C:=ColorToRGB(B.Canvas.Pixels[X,Y]);if(GetRValue(C)<170)and(GetGValue(C)<170)and(GetBValue(C)<170)then Inc(Ink);
    end;
    if I=1 then InitialInk:=Ink;
    Check((Ink>1000)and(Ink<80000)and(Ink=InitialInk),'cursor images and lightweight labels survive hide and restore without a blank bitmap');
   finally B.Free;end;
   if I=1 then BaseGDI:=GuiResources(GetCurrentProcess,0);
  end;
  Check(Integer(GuiResources(GetCurrentProcess,0))<=BaseGDI+8,'restore does not accumulate GDI resources');
 finally
  Tools.Free;Owner.Free;UninstallWorkspaceWindowIsolation;StopTestDesktopServices;
  SetEnvironmentVariable('LOCALAPPDATA',PChar(PreviousProfile));
 end;
 WriteLn('PASS ',Count,' native workspace restore paint checks');
end.
