unit AppDiagnostics;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses SysUtils;
procedure RecordApplicationException(const Context:string;E:Exception);
procedure InstallApplicationDiagnostics;
implementation
uses Classes,Windows,Forms,ConfigStore,NativeErrors;
type
 TExceptionReporter=class
  Previous:TExceptionEvent;
  procedure Report(Sender:TObject;E:Exception);
 end;
var Reporter:TExceptionReporter;
procedure RecordApplicationException(const Context:string;E:Exception);
var F:TextFile;Path:string;
begin
 try
  Path:=ExtractFilePath(UnifiedConfigFileName)+'last-error.log';
  ForceDirectories(ExtractFileDir(Path));AssignFile(F,Path);Rewrite(F);
  try
   WriteLn(F,FormatDateTime('yyyy-mm-dd hh:nn:ss',Now),' context=',Context);
   WriteLn(F,E.ClassName,': ',E.Message);
   WriteLn(F,'FPU=',Get8087CW,' screenPPI=',Screen.PixelsPerInch);
   WriteLn(F,'desktop=',GetSystemMetrics(SM_CXVIRTUALSCREEN),'x',GetSystemMetrics(SM_CYVIRTUALSCREEN));
   if Application.MainForm<>nil then WriteLn(F,'mainPPI=',Application.MainForm.PixelsPerInch,
    ' fontPPI=',Application.MainForm.Font.PixelsPerInch,' fontHeight=',Application.MainForm.Font.Height);
   DumpExceptionBackTrace(F);
  finally CloseFile(F);end;
 except
  // Reporting must never replace the original failure.
 end;
end;
procedure TExceptionReporter.Report(Sender:TObject;E:Exception);
var Original:string;
begin
 RecordApplicationException('application',E);
 Original:=E.Message;E.Message:=NativeExceptionMessage(E);
 try if Assigned(Previous)then Previous(Sender,E)else Application.ShowException(E);
 finally E.Message:=Original;end;
end;
procedure InstallApplicationDiagnostics;
begin
 if Reporter<>nil then Exit;Reporter:=TExceptionReporter.Create;
 Reporter.Previous:=Application.OnException;Application.OnException:=@Reporter.Report;
end;
finalization
 if Reporter<>nil then begin if Application<>nil then Application.OnException:=Reporter.Previous;Reporter.Free;end;
end.
