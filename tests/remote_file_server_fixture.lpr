program RemoteFileServerFixture;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Types,Windows,Winsock,SyncObjs,fpjson,SRSBridge,RemoteControl,RemoteFiles;
type
 TFakeTarget=class(TRemoteFileTargetResolver)
 private Guard:TCriticalSection;Path:string;Version:Integer;
 public
  constructor Create(const Root:string);destructor Destroy;override;
  procedure Change;
  function Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;override;
 end;
 TFakeSink=class(TRemoteInputSink)
 public procedure Send(const Input:TRemoteInput);override;end;
constructor TFakeTarget.Create(const Root:string);begin inherited Create;Guard:=TCriticalSection.Create;Path:=Root;end;
destructor TFakeTarget.Destroy;begin Guard.Free;inherited;end;
procedure TFakeTarget.Change;begin Guard.Acquire;try Inc(Version);finally Guard.Release;end;end;
function TFakeTarget.Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;
begin
 Guard.Acquire;try Target:=Default(TRemoteFileTarget);Target.Kind:='explorer';Target.Path:=Path;Target.DisplayName:=Path;Target.Context:='injected-temp-target-'+IntToStr(Version);Result:=True;Code:='';finally Guard.Release;end;
end;
procedure TFakeSink.Send(const Input:TRemoteInput);
var O:TJSONObject;
begin O:=TJSONObject.Create;try O.Add('kind',Ord(Input.Kind));O.Add('x',Input.X);O.Add('y',Input.Y);O.Add('value',Input.Value);O.Add('down',Input.Down);O.Add('text',UTF8Encode(Input.Text));WriteLn('EVENT ',O.AsJSON);Flush(Output);finally O.Free;end;end;
var WSA:TWSAData;Server:TSRSBridge;Target:TFakeTarget;Root,Base,Command:string;
begin
 try
  DefaultSystemCodePage:=CP_UTF8;SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);SetTextCodePage(Output,CP_UTF8);
  if ParamCount<1 then raise Exception.Create('Pass an existing isolated system-Temp directory');Root:=ExpandFileName(ParamStr(1));Base:=IncludeTrailingPathDelimiter(ExpandFileName(GetTempDir(False)));
  if not SameText(Copy(Root,1,Length(Base)),Base)or not DirectoryExists(Root)or(Length(Root)<=Length(Base))then raise Exception.Create('Fixture target must be an existing child of system Temp');
  if WSAStartup($0202,WSA)<>0 then raise Exception.Create('WSAStartup');Target:=TFakeTarget.Create(Root);
  Server:=TSRSBridge.Create(0,10,'0123456789abcdef0123456789abcdef','test-publisher','test-api',0,ExpandFileName('web'),TFakeSink.Create,'0123456789abcdef0123456789abcdef',Target);
  try
   Server.Remote.Configure(Types.Rect(0,0,1000,600),True);Server.Remote.SetRunning(True);Server.Remote.SetPasteAllowed(True);
   WriteLn('READY http://127.0.0.1:',Server.Port,'/0123456789abcdef0123456789abcdef/');Flush(Output);
   repeat
    ReadLn(Command);
    case Command of
     'disable':Server.Remote.SetAllowed(False);'enable':Server.Remote.SetAllowed(True);
     'paste-disable':Server.Remote.SetPasteAllowed(False);'paste-enable':Server.Remote.SetPasteAllowed(True);
     'stop':Server.Remote.SetRunning(False);'start':Server.Remote.SetRunning(True);
     'target-change':Target.Change;
     'share-on':if ParamCount>1 then Server.Remote.SetShareLink(ParamStr(2),True);
     'share-off':Server.Remote.SetShareLink('',False);
    end;
    WriteLn('STATE ',Command);Flush(Output);
   until Command='quit';
  finally Server.Free;WSACleanup;end;
 except on E:Exception do begin WriteLn('ERROR ',E.Message);Halt(1);end;end;
end.
