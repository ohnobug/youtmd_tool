program OffWorkCountdown;

{$mode objfpc}{$H+}{$codepage utf8}
{$R app.res}

uses
  Interfaces, Forms, Windows, SysUtils, MainForm,AppLanguage,I18nUI,AppDiagnostics;

var Instance, RequestEvent: THandle; PreviewMode: Boolean;
begin
  PreviewMode := FindCmdLineSwitch('preview') or FindCmdLineSwitch('-preview');
  // A user-session mutex prevents duplicate widgets and conflicting settings writes.
  Instance := 0;
  if not PreviewMode then
    Instance := CreateMutex(nil, True, 'Local\OffWorkCountdown.SingleInstance.v1');
  if not PreviewMode and (GetLastError = ERROR_ALREADY_EXISTS) then
  begin
    RequestEvent:=0;
    if not FindCmdLineSwitch('startup')then RequestEvent := OpenEvent(EVENT_MODIFY_STATE, False,
      'Local\OffWorkCountdown.OpenSettings.v1');
    if RequestEvent <> 0 then
    begin
      SetEvent(RequestEvent);
      CloseHandle(RequestEvent);
    end;
    if Instance <> 0 then CloseHandle(Instance);
    Halt(0);
  end;
  Application.Scaled := True;
  Application.Initialize;
  InstallApplicationDiagnostics;
  InitializeApplicationLanguage;
  Application.Title := ProductName;

  InitializeDialogLanguage;
  Application.ShowMainForm := False;
  Application.MainFormOnTaskBar := True;
  Application.CreateForm(TCountdownForm, CountdownForm);
  if PreviewMode and (ParamCount >= 2) then
    CountdownForm.ExportPreview(ParamStr(2))
  else
    Application.Run;
  if Instance <> 0 then CloseHandle(Instance);
end.
