program NativeErrorDialogTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Windows,LCLStrConsts,AppLanguage,I18nUI,
 NativeErrors,TestWindowIsolation;
var OldProfile,Base,Expected,Payload,Rendered,Template:string;L:TAppLanguage;
 Checks,I,Placeholders:Integer;DialogType:TApplicationExceptionDlg;Failure:Exception;
const Source='%s%s点击“{ok}”将忽略错误，但可能造成数据损坏。%s点击“{abort}”将立即终止程序。';
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
begin
 Application.Initialize;OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Base:=ExpandFileName('lib\native-error-i18n\dialog-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;DialogType:=Application.ExceptionDialog;
   Payload:='HRESULT=0xC00D36B4 1920x1080 240 FPS D:\資料\name_%s.txt';
   for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
    SelectApplicationLanguage(LanguageCodes[L]);InitializeDialogLanguage;
    Template:=rsPressOkToIgnoreAndRiskDataCorruptionPressAbortToK;
    Expected:=StringReplace(StringReplace(Tr(Source),'{ok}',Tr('确定'),[rfReplaceAll]),'{abort}',Tr('中止'),[rfReplaceAll]);
    Check(Template=Expected,'actual LCL exception boilerplate is translated in '+LanguageCodes[L]);
    Placeholders:=0;for I:=1 to Length(Template)-1 do if Copy(Template,I,2)='%s'then Inc(Placeholders);
    Check(Placeholders=3,'LCL exception template retains its exact three-argument contract '+LanguageCodes[L]);
    Rendered:=Format(Template,[Payload,LineEnding+LineEnding,LineEnding]);
    WriteLn('BUTTONS ',LanguageCodes[L],' OK=',rsMbOK,' ABORT=',rsMbAbort);Flush(Output);
    Check(Pos(Payload,Rendered)>0,'HRESULT dimensions FPS paths and literal formatting text stay unchanged '+LanguageCodes[L]);
    Check((Pos(Tr('确定'),Rendered)>0)and(Pos(Tr('中止'),Rendered)>0)and
      (rsMbOK=Tr('确定'))and(rsMbAbort=Tr('中止')),'explanation names agree with the actual translated OK and Abort buttons '+LanguageCodes[L]);
    Check(Application.ExceptionDialog=DialogType,'localization does not change exception-dialog behavior '+LanguageCodes[L]);
    Failure:=EDivByZero.Create('Division by zero');try Check(NativeExceptionMessage(Failure)=Tr('计算发生除零错误，请重新启动程序。'),'runtime divide-by-zero body has a localized user explanation '+LanguageCodes[L]);finally Failure.Free;end;
    Failure:=EAccessViolation.Create('Access violation');try Check(NativeExceptionMessage(Failure)=Tr('程序访问内存失败，请重新启动程序。'),'runtime memory-access body has a localized user explanation '+LanguageCodes[L]);finally Failure.Free;end;
    if L<>alEnglish then Check(Pos('Press OK',Rendered)=0,'English boilerplate is absent from the non-English dialog '+LanguageCodes[L]);
   end;
   Check((Screen.FormCount=0)and not IsWindowVisible(Application.Handle)and TestApplicationWindowIsolated,'resource verification never opens an exception dialog or exposes a taskbar window');
   WriteLn('PASS ',Checks,' seven-language native exception-resource checks without dialogs');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally StopTestDesktopServices;SelectApplicationLanguage('zh-CN');InitializeDialogLanguage;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));end;
end.
