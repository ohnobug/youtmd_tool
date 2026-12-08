program RemoteTargetProbe;
{$mode objfpc}{$H+}{$codepage utf8}
// Standalone, explicitly invoked READ-ONLY probe. Not part of automated tests.
// Does not focus windows, capture input, create files, or begin a transfer.
uses SysUtils,Windows,fpjson,RemoteFiles;
var Resolver:TRemoteFileTargetResolver;Target:TRemoteFileTarget;Code:string;O:TJSONObject;OK:Boolean;
begin
 if(ParamCount<>1)or(ParamStr(1)<>'--read-only-active-target')then begin WriteLn('Explicit --read-only-active-target and user/GUI-slot authorization required');Halt(2);end;
 DefaultSystemCodePage:=CP_UTF8;SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);SetTextCodePage(Output,CP_UTF8);
 Resolver:=CreateNativeRemoteFileResolver;O:=TJSONObject.Create;
 try OK:=Resolver.Resolve(Target,Code);O.Add('readOnly',True);O.Add('success',OK);
  if OK then begin O.Add('kind',Target.Kind);O.Add('path',Target.Path);O.Add('displayName',Target.DisplayName);end else O.Add('code',Code);
  WriteLn(O.AsJSON);
 finally O.Free;Resolver.Free;end;
end.
