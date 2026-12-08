program LiveLayoutRegisterTests;
{$mode objfpc}{$H+}{$codepage utf8}{$asmmode intel}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,AppLanguage,RegionPicker,
 TestWindowIsolation;
// The compiler emits this ordinary instance-method entry with Self in RCX.
// This test bypasses the incidental register values of constructor callers.
procedure NativeLiveLayout(Self:Pointer);external name 'REGIONPICKER$_$TREGIONPICKER_$__$$_LAYOUTLIVEBAR';
procedure LayoutWithR14(Self,Entry:Pointer;Poison:PtrUInt);assembler;nostackframe;
asm
 push r14
 sub rsp,32
 mov r14,r8
 call rdx
 add rsp,32
 pop r14
end;
var Frame:TRegionPicker;Previous,Base:string;I,Checks:Integer;ExpectedWidth:Integer;
const Values:array[0..3]of PtrUInt=(0,$80000022,$7fffffff,13);
procedure Check(OK:Boolean;const Detail:string);begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
begin
 Application.Initialize;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\live-hotfix\register-poison-'+IntToStr(GetCurrentProcessID));ForceDirectories(Base);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Frame:=nil;
 try
  try
   InitializeTestDesktopServices;HideTestApplicationWindow;SelectApplicationLanguage('zh-TW');
   Frame:=TRegionPicker.CreatePicker(Types.Rect(0,0,1920,1032),Tr('开始推流'),True);
   for I:=0 to High(Values)do begin
    LayoutWithR14(Frame,@NativeLiveLayout,Values[I]);
    WriteLn('R14=',IntToHex(Values[I],16),' toolbar=',Frame.Toolbar.Width,'x',Frame.Toolbar.Height);Flush(Output);
    Check((Frame.Toolbar.Width>=640)and(Frame.Toolbar.Height>0),'calculated toolbar bounds do not depend on caller R14 '+IntToStr(I));
    if I=0 then ExpectedWidth:=Frame.Toolbar.Width else Check(Frame.Toolbar.Width=ExpectedWidth,'the same ROI produces the same width for every caller register value '+IntToStr(I));
   end;
   Check(not IsWindowVisible(Frame.Handle)and not IsWindowVisible(Frame.Toolbar.Handle),'no test frame is shown and no desktop image is captured');
   WriteLn('PASS ',Checks,' deterministic live-layout caller-register checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Frame.Free;StopTestDesktopServices;SelectApplicationLanguage('zh-CN');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
