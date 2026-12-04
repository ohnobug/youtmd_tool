program MediaConfirmDialogTests;
{$mode objfpc}{$H+}{$codepage utf8}
// Deliberately omit the v6 common-controls manifest: the real LCL fallback
// renderer lets the modal stay inside our offscreen form isolation. The
// production QuestionDlg argument parser is shared with the native renderer.
uses Interfaces,Forms,Classes,SysUtils,Windows,Controls,StdCtrls,ExtCtrls,Buttons,
 RecordingListForm,DesktopServices,TestWindowIsolation,WorkspaceWindowIsolation;
type
 TMediaAccess=class(TRecordingListForm)
 public function Ask(const Path:string):Boolean;
 end;
 TDialogDriver=class
 public Answer:Integer;Started:QWord;Seen,CancelDefault,LabelsOK,Offscreen:Boolean;Failure:string;
  procedure Tick(Sender:TObject);
 end;
var Base,Previous:string;Media:TMediaAccess;Driver:TDialogDriver;Timer:TTimer;
 Checks:Integer;Before:HWND;Accepted:Boolean;
function TMediaAccess.Ask(const Path:string):Boolean;
begin Result:=ConfirmDelete(Path);end;
procedure Check(OK:Boolean;const MessageText:string);
begin Inc(Checks);if not OK then raise Exception.Create(MessageText);WriteLn('PASS ',MessageText);end;
procedure TDialogDriver.Tick(Sender:TObject);
var I,J:Integer;Dialog:TCustomForm;Button,Chosen:TBitBtn;R,Overlap:TRect;
begin
 Dialog:=nil;
 for I:=0 to Screen.CustomFormCount-1 do if Screen.CustomForms[I].ClassName='TQuestionDlg'then begin Dialog:=Screen.CustomForms[I];Break;end;
 if Dialog=nil then begin if GetTickCount64-Started>3000 then begin Failure:='confirmation did not appear';Application.Terminate;end;Exit;end;
 Timer.Enabled:=False;Seen:=True;Chosen:=nil;LabelsOK:=True;CancelDefault:=False;
 try
  GetWindowRect(Dialog.Handle,R);Offscreen:=True;
  for I:=0 to Screen.MonitorCount-1 do if IntersectRect(Overlap,R,Screen.Monitors[I].BoundsRect)then Offscreen:=False;
  for J:=0 to Dialog.ComponentCount-1 do if Dialog.Components[J]is TBitBtn then begin
   Button:=TBitBtn(Dialog.Components[J]);
   if Button.ModalResult=mrYes then LabelsOK:=LabelsOK and(Button.Caption=UTF8String('删除'));
   if Button.ModalResult=mrCancel then begin LabelsOK:=LabelsOK and(Button.Caption=UTF8String('取消'));CancelDefault:=Button.Default and Button.Cancel;end;
   if Button.ModalResult=Answer then Chosen:=Button;
  end;
  if Chosen=nil then begin Failure:='production confirmation has no requested answer button';Dialog.ModalResult:=mrCancel;end
  else Chosen.Click;
  HideTestApplicationWindow;
 except on E:Exception do begin Failure:=E.Message;Dialog.ModalResult:=mrCancel;end;end;
end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\media-confirm-native\profile-'+IntToStr(GetCurrentProcessId)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Media:=nil;Driver:=nil;Timer:=nil;
 try
  try
   InitializeTestDesktopServices;InstallWorkspaceWindowIsolation;HideTestApplicationWindow;
   Media:=TMediaAccess.CreateList(nil);Media.ShowInTaskbar:=stNever;Media.Position:=poDesigned;Media.SetBounds(20000,20000,Media.Width,Media.Height);
   Driver:=TDialogDriver.Create;Timer:=TTimer.Create(nil);Timer.Enabled:=False;Timer.Interval:=15;Timer.OnTimer:=@Driver.Tick;
   Before:=GetForegroundWindow;
   Driver.Answer:=mrCancel;Driver.Started:=GetTickCount64;Timer.Enabled:=True;Accepted:=Media.Ask(Base+'\中文截图.png');
   Check(Driver.Seen and(Driver.Failure=''),'real production confirmation opens without a variant type exception');
   Check(Driver.LabelsOK,'confirmation preserves both Chinese button labels');
   Check(Driver.CancelDefault,'cancel is the default and Escape action');
   Check(not Accepted,'real native Cancel returns false without recycling');
   Check(Driver.Offscreen and(GetForegroundWindow=Before),'modal fixture remains offscreen without taking the user foreground');
   Driver.Seen:=False;Driver.Started:=GetTickCount64;Driver.Answer:=mrYes;Timer.Enabled:=True;Accepted:=Media.Ask(Base+'\中文录像.mp4');
   Check(Driver.Seen and(Driver.Failure='')and Driver.LabelsOK,'recording uses the same valid production confirmation');
   Check(Accepted,'real native Delete returns true to the caller');
   Check(Driver.Offscreen and(GetForegroundWindow=Before),'confirming does not activate a user-facing test window');
   Check(not FileExists(Base+'\中文截图.png')and not FileExists(Base+'\中文录像.mp4'),'dialog-only regression never creates or deletes user media');
   WriteLn('PASS ',Checks,' real media confirmation dialog checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);ExitCode:=1;end;end;
 finally Timer.Free;Driver.Free;Media.Free;StopServices;UninstallWorkspaceWindowIsolation;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
