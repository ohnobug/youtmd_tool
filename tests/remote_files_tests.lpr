program RemoteFilesTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Types,Windows,fpjson,jsonparser,base64,RemoteFiles,RemoteControl;
type
 TFakeContext=class
  Target:TRemoteFileTarget;Available,FailAppend,Conflict,RevokeOnResolve:Boolean;
  Opens,Cancels,Commits,Resolves:Integer;Bytes:RawByteString;Control:TDesktopRemoteControl;
 end;
 TFakeResolver=class(TRemoteFileTargetResolver)
  C:TFakeContext;constructor Create(Context:TFakeContext);
  function Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;override;
 end;
 TFakeWriter=class(TRemoteFileWriter)
  C:TFakeContext;Closed:Boolean;constructor Create(Context:TFakeContext);
  function Append(const Bytes:RawByteString;out Code:string):Boolean;override;
  function Commit(const Current:TRemoteFileTarget;out Code:string):Boolean;override;
  procedure Cancel;override;
 end;
 TFakeSystem=class(TRemoteFileSystem)
  C:TFakeContext;constructor Create(Context:TFakeContext);
  function Open(const Target:TRemoteFileTarget;const Name:string;out Code:string):TRemoteFileWriter;override;
 end;
 TFakeInput=class(TRemoteInputSink)
  Count:Integer;procedure Send(const Input:TRemoteInput);override;
 end;
 TControl=class(TDesktopRemoteControl)
  NowMS:QWord;function Clock:QWord;override;
 end;
var Checks:Integer;Ctx:TFakeContext;Control:TControl;Sink:TFakeInput;TempRoot:string;
const TransferID='0123456789abcdef0123456789abcdef';
procedure Check(Value:Boolean;const Description:string);
begin Inc(Checks);if not Value then raise Exception.Create('FAIL '+Description);end;
constructor TFakeResolver.Create(Context:TFakeContext);begin inherited Create;C:=Context;end;
function TFakeResolver.Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;
begin Inc(C.Resolves);if C.RevokeOnResolve then begin C.RevokeOnResolve:=False;C.Control.SetPasteAllowed(False);end;Target:=C.Target;Code:='target_unavailable';Result:=C.Available;end;
constructor TFakeWriter.Create(Context:TFakeContext);begin inherited Create;C:=Context;C.Bytes:='';end;
function TFakeWriter.Append(const Bytes:RawByteString;out Code:string):Boolean;
begin Code:='io_error';Result:=not C.FailAppend;if Result then C.Bytes:=C.Bytes+Bytes;end;
function TFakeWriter.Commit(const Current:TRemoteFileTarget;out Code:string):Boolean;
begin Code:='exists';Result:=not C.Conflict;if Result then begin Inc(C.Commits);Closed:=True;end;end;
procedure TFakeWriter.Cancel;begin if not Closed then begin Closed:=True;Inc(C.Cancels);end;end;
constructor TFakeSystem.Create(Context:TFakeContext);begin inherited Create;C:=Context;end;
function TFakeSystem.Open(const Target:TRemoteFileTarget;const Name:string;out Code:string):TRemoteFileWriter;
begin Inc(C.Opens);Result:=TFakeWriter.Create(C);end;
procedure TFakeInput.Send(const Input:TRemoteInput);begin Inc(Count);end;
function TControl.Clock:QWord;begin Result:=NowMS;end;
procedure Start(RealSystem:Boolean=False);
begin
 Ctx:=TFakeContext.Create;Ctx.Available:=True;Ctx.Target.Kind:='explorer';Ctx.Target.Path:='D:\not-a-real-test-target';Ctx.Target.DisplayName:=Ctx.Target.Path;Ctx.Target.Context:='fake-explorer-view-a';
 Sink:=TFakeInput.Create;if RealSystem then Control:=TControl.Create(Sink,TFakeResolver.Create(Ctx),CreateNativeRemoteFileSystem)
 else Control:=TControl.Create(Sink,TFakeResolver.Create(Ctx),TFakeSystem.Create(Ctx));Ctx.Control:=Control;
 Control.Configure(Types.Rect(0,0,100,100),True);Control.SetRunning(True);Check(Control.Claim('owner'),'fixture claim');
end;
procedure Stop;begin Control.Free;Ctx.Free;Control:=nil;Ctx:=nil;end;
function Obj(const JSON:string):TJSONObject;begin Result:=TJSONObject(GetJSON(JSON));end;
function Send(const JSON:string;const Owner:string='owner'):TJSONObject;
var D:TJSONObject;
begin D:=Obj(JSON);try Result:=Obj(Control.FileMessage(Owner,D));finally D.Free;end;end;
function BeginFile(Size:Int64;const Name:string='file.bin'):TJSONObject;
var O:TJSONObject;
begin O:=TJSONObject.Create;try O.Add('type','file_begin');O.Add('id',TransferID);O.Add('seq',0);O.Add('name',Name);O.Add('size',Size);Result:=Send(O.AsJSON);finally O.Free;end;end;
function Chunk(Seq,Offset:Int64;const Data:RawByteString):TJSONObject;
var O:TJSONObject;
begin O:=TJSONObject.Create;try O.Add('type','file_chunk');O.Add('id',TransferID);O.Add('seq',Seq);O.Add('offset',Offset);O.Add('data',EncodeStringBase64(Data));Result:=Send(O.AsJSON);finally O.Free;end;end;
function EndFile(Seq:Int64):TJSONObject;
begin Result:=Send('{"type":"file_end","id":"'+TransferID+'","seq":'+IntToStr(Seq)+'}');end;
procedure Expect(O:TJSONObject;const Status:string;const Code:string='');
begin try Check(O.Get('type','')='file_result','response fixed type');Check(O.Get('id','')=TransferID,'response transfer id');Check(O.Get('status','')=Status,'response status '+Status+' actual='+O.AsJSON);if Code<>''then Check(O.Get('code','')=Code,'response error '+Code);finally O.Free;end;end;
procedure ExpectTick(const Code:string);
var O:TJSONObject;R:string;
begin R:=Control.FileTick('owner');Check(R<>'','asynchronous event exists');O:=Obj(R);Check(O.Get('seq',0)=-1,'asynchronous seq');Expect(O,'error',Code);end;
procedure Names;
var N:string;Bad:array[0..15]of string;I:Integer;
begin
 Bad[0]:='';Bad[1]:='.';Bad[2]:='..';Bad[3]:='..\escape';Bad[4]:='a/b';Bad[5]:='C:\x';Bad[6]:='x:stream';Bad[7]:='NUL.txt';Bad[8]:='com1.bin';Bad[9]:='LPT³.txt';Bad[10]:='trailing.';Bad[11]:='trailing ';Bad[12]:='a'+#0+'b';Bad[13]:='a'+#10+'b';Bad[14]:='a?b';Bad[15]:='CONIN$';
 for I:=Low(Bad)to High(Bad)do Check(not ValidRemoteFileName(Bad[I]),'invalid basename '+IntToStr(I));
 Check(ValidRemoteFileName('报告-😀.bin'),'Unicode basename');Check(ValidRemoteFileName('.config'),'dotfile basename');
 N:=StringOfChar('a',256);Check(not ValidRemoteFileName(N),'overlong basename');
end;
procedure Matrix;
var Mask:Integer;O:TJSONObject;A,P,R,Owned:Boolean;
begin
 for Mask:=0 to 15 do begin
  Start;try A:=Mask and 1<>0;P:=Mask and 2<>0;R:=Mask and 4<>0;Owned:=Mask and 8<>0;
   Control.Release('owner');Control.SetAllowed(A);Control.SetPasteAllowed(P);Control.SetRunning(R);if Owned then Control.Claim('owner');
   O:=BeginFile(0);if A and P and R and Owned then begin Expect(O,'ready');Check(Ctx.Opens=1,'all gates permit file');end
   else begin Expect(O,'error','denied');Check((Ctx.Opens=0)and(Ctx.Resolves=0),'denied frame performs no filesystem or Shell lookup');end;
  finally Stop;end;
 end;
end;
procedure Logic;
var O:TJSONObject;D:TJSONData;Bytes:RawByteString;I,N:Integer;
begin
 Start;try
  D:=GetJSON(Control.Status('owner'));try Check(not TJSONObject(D).Booleans['pasteAllowed'],'paste defaults false');finally D.Free;end;
  Expect(BeginFile(1),'error','denied');Control.SetPasteAllowed(True);
  Expect(BeginFile(0,'空文件.txt'),'ready');Expect(EndFile(1),'done');Check((Ctx.Commits=1)and(Ctx.Bytes=''),'empty file completed');
  SetLength(Bytes,4097);for I:=1 to Length(Bytes)do Bytes[I]:=Chr((I*37)mod 256);
  Expect(BeginFile(Length(Bytes),'二进制.bin'),'ready');O:=Chunk(1,0,Copy(Bytes,1,4096));Check(O.Get('received',Int64(-1))=4096,'ACK cumulative bytes');Expect(O,'ack');
  D:=GetJSON('{"type":"suspend"}');try Check(Control.Accept('owner',TJSONObject(D)),'focus suspension retains the active owner');finally D.Free;end;
  Check(Ctx.Cancels=0,'focus suspension does not cancel an authorized file transfer');
  Expect(Chunk(2,4096,Copy(Bytes,4097,1)),'ack');Expect(EndFile(3),'done');Check(Ctx.Bytes=Bytes,'binary exact including zero bytes after focus suspension');
  Expect(BeginFile(1),'ready');Expect(Chunk(2,0,'x'),'error','invalid_seq');Check(Ctx.Cancels=1,'bad seq cleans temp');
  Expect(BeginFile(1),'ready');Expect(Chunk(1,1,'x'),'error','invalid_seq');
  Expect(BeginFile(1),'ready');Expect(Send('{"type":"file_chunk","id":"'+TransferID+'","seq":1,"offset":0,"data":"eA==\n"}'),'error','invalid_chunk');
  Expect(BeginFile(4097),'ready');Expect(Chunk(1,0,'x'),'error','invalid_chunk');
  Expect(BeginFile(1),'ready');Expect(EndFile(1),'error','size_mismatch');
  Expect(BeginFile(0),'ready');Ctx.Target.Context:='another-tab';Expect(EndFile(1),'error','target_changed');Ctx.Target.Context:='fake-explorer-view-a';
  Expect(BeginFile(0),'ready');Ctx.Available:=False;Expect(EndFile(1),'error','target_changed');Ctx.Available:=True;
  Ctx.Conflict:=True;Expect(BeginFile(0),'ready');Expect(EndFile(1),'error','exists');Ctx.Conflict:=False;
  Ctx.FailAppend:=True;Expect(BeginFile(1),'ready');Expect(Chunk(1,0,'x'),'error','io_error');Ctx.FailAppend:=False;
  Expect(BeginFile(RemoteFileMaxBytes),'ready');Expect(Send('{"type":"file_abort","id":"'+TransferID+'","seq":1}'),'aborted');
  N:=Ctx.Opens;Expect(BeginFile(RemoteFileMaxBytes+1),'error','invalid_size');Expect(BeginFile(-1),'error','invalid_size');Check(Ctx.Opens=N,'invalid sizes create no file');
  Expect(Send('{"type":"file_begin","id":"'+TransferID+'","seq":0,"name":"x","size":0,"path":"D:\\"}'),'error','invalid_seq');
  Expect(BeginFile(0),'ready');Expect(Send('{"type":"file_begin","id":"0123456789abcdef0123456789abcdef","seq":0,"name":"x","size":0}'),'error','busy');
 except on E:Exception do begin Stop;raise;end;end;Stop;
end;
procedure Revocation;
var Mode,I:Integer;J:TJSONObject;
begin
 for Mode:=0 to 5 do begin Start;try Control.SetPasteAllowed(True);Expect(BeginFile(4096),'ready');
  case Mode of 0:Control.SetPasteAllowed(False);1:Control.SetAllowed(False);2:Control.SetRunning(False);3:Control.Release('owner');4:Control.Configure(Types.Rect(0,0,200,200),True);5:Control.NowMS:=8001;end;
  Check(Control.FileTick('other')='','other connection cannot see transfer event');ExpectTick('revoked');Check(Ctx.Cancels=1,'revocation deletes temporary file');Check(Ctx.Commits=0,'revocation publishes nothing');
 finally Stop;end;end;
 Start;try Control.SetPasteAllowed(True);Expect(BeginFile(1),'ready');for I:=1 to 4 do begin Control.NowMS:=I*7000;J:=Obj('{"type":"heartbeat"}');try Check(Control.Accept('owner',J),'heartbeat while upload idle');finally J.Free;end;end;Control.NowMS:=30001;ExpectTick('timeout');finally Stop;end;
 Start;try Control.SetPasteAllowed(True);Ctx.RevokeOnResolve:=True;Expect(BeginFile(0),'error','denied');Check(Ctx.Opens=0,'revocation during Shell resolve prevents late file creation');finally Stop;end;
 Start;try Control.SetPasteAllowed(True);Expect(BeginFile(0),'ready');Control.SetPasteAllowed(False);J:=Obj('{"type":"text","text":"still controlling"}');try Check(Control.Accept('owner',J),'paste revocation retains ordinary control');finally J.Free;end;finally Stop;end;
end;
procedure Links;
var Bad:array[0..7]of string;I:Integer;O:TJSONObject;
begin
 Start;try
  Bad[0]:='javascript:alert(1)';Bad[1]:='//evil/';Bad[2]:='http://user:pass@host/';Bad[3]:='http://host/#x';Bad[4]:='http://host:0/';Bad[5]:='http://host:65536/';Bad[6]:='http://host\evil/';Bad[7]:='http://host/'+#13+'secret';
  for I:=Low(Bad)to High(Bad)do begin Control.SetShareLink(Bad[I],True);O:=Obj(Control.Status('viewer'));try Check(not O.Booleans['shareAvailable']and(O.Strings['shareURL']=''),'invalid share URL not disclosed '+IntToStr(I));finally O.Free;end;end;
  Control.SetShareLink('http://127.0.0.1:1234/access-key/',True);O:=Obj(Control.Status('viewer'));try Check(O.Booleans['shareAvailable']and(O.Strings['shareURL']='http://127.0.0.1:1234/access-key/'),'share URL native-provided to authenticated viewers');finally O.Free;end;
  Control.SetShareLink('http://127.0.0.1:1234/access-key/',False);O:=Obj(Control.Status('viewer'));try Check(not O.Booleans['shareAvailable']and(O.Strings['shareURL']=''),'unavailable clears secret URL');finally O.Free;end;
 finally Stop;end;
end;
function ReadBytes(const Path:string):RawByteString;
var S:TFileStream;
begin S:=TFileStream.Create(Path,fmOpenRead);try SetLength(Result,S.Size);if S.Size>0 then S.ReadBuffer(Result[1],S.Size);finally S.Free;end;end;
procedure WriteBytes(const Path:string;const Data:RawByteString);
var S:TFileStream;
begin S:=TFileStream.Create(Path,fmCreate);try if Data<>''then S.WriteBuffer(Data[1],Length(Data));finally S.Free;end;end;
function PartCount:Integer;
var Search:TSearchRec;
begin Result:=0;if FindFirst(IncludeTrailingPathDelimiter(TempRoot)+'*.part',faAnyFile,Search)=0 then try repeat Inc(Result);until FindNext(Search)<>0;finally SysUtils.FindClose(Search);end;end;
procedure NativeIO;
var G:TGUID;Path,ConflictPath:string;Bytes:RawByteString;I:Integer;Search:TSearchRec;
begin
 CreateGUID(G);TempRoot:=IncludeTrailingPathDelimiter(GetTempDir(False))+'youtmd-remote-files-'+StringReplace(StringReplace(GUIDToString(G),'{','',[rfReplaceAll]),'}','',[rfReplaceAll]);
 Check(Pos(IncludeTrailingPathDelimiter(ExpandFileName(GetTempDir(False))),ExpandFileName(TempRoot))=1,'real IO confined to unique system Temp child');Check(CreateDir(TempRoot),'create isolated directory');
 Start(True);try
  Ctx.Target.Path:=TempRoot;Ctx.Target.DisplayName:=TempRoot;Control.SetPasteAllowed(True);
  Path:=IncludeTrailingPathDelimiter(TempRoot)+UTF8Encode(UnicodeString('原样-😀.bin'));SetLength(Bytes,4097);for I:=1 to Length(Bytes)do Bytes[I]:=Chr(I mod 256);
  Expect(BeginFile(Length(Bytes),'原样-😀.bin'),'ready');Check(PartCount=1,'temporary file staged in isolated target');Expect(Chunk(1,0,Copy(Bytes,1,4096)),'ack');Expect(Chunk(2,4096,Copy(Bytes,4097,1)),'ack');Expect(EndFile(3),'done');Check(ReadBytes(Path)=Bytes,'native write and directory-handle no-replace rename');Check(PartCount=0,'successful rename leaves no temp');
  Expect(BeginFile(0,'原样-😀.bin'),'error','exists');Check(ReadBytes(Path)=Bytes,'existing file never overwritten');
  ConflictPath:=IncludeTrailingPathDelimiter(TempRoot)+'race.txt';Expect(BeginFile(0,'race.txt'),'ready');WriteBytes(ConflictPath,'keep');Expect(EndFile(1),'error','exists');Check(ReadBytes(ConflictPath)='keep','same-name race never overwrites');Check(PartCount=0,'conflict cleans temp');
  Expect(BeginFile(4096,'cancel.bin'),'ready');Control.SetPasteAllowed(False);ExpectTick('revoked');Check(PartCount=0,'native revocation deletes own temp');Check(not FileExists(IncludeTrailingPathDelimiter(TempRoot)+'cancel.bin'),'cancelled file not published');
  Control.SetPasteAllowed(True);Expect(BeginFile(0,'changed.bin'),'ready');Ctx.Target.Context:='changed';Expect(EndFile(1),'error','target_changed');Check(PartCount=0,'target change cleans temp');
 finally
  Stop;
  // Only enumerate this freshly created GUID directory, never user Desktop or drive roots.
  if FindFirst(IncludeTrailingPathDelimiter(TempRoot)+'*',faAnyFile,Search)=0 then try repeat if(Search.Name<>'.')and(Search.Name<>'..')then begin Check(Search.Attr and faDirectory=0,'test cleanup contains no subdirectories');Check(SysUtils.DeleteFile(IncludeTrailingPathDelimiter(TempRoot)+Search.Name),'remove owned test file');end;until FindNext(Search)<>0;finally SysUtils.FindClose(Search);end;
  Check(RemoveDir(TempRoot),'remove isolated directory');
 end;
end;
begin
 try
  DefaultSystemCodePage:=CP_UTF8;SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);SetTextCodePage(Output,CP_UTF8);
  Names;Matrix;Logic;Revocation;Links;NativeIO;WriteLn('PASS ',Checks,' remote file protocol, authorization, cancellation, target and isolated filesystem checks');
 except on E:Exception do begin WriteLn(E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
