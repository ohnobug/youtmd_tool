unit RemoteFiles;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses Classes,SysUtils,fpjson;
const RemoteFileChunkBytes=4096;RemoteFileMaxBytes=104857600;RemoteFileIdleMS=30000;
type
 TRemoteFileTarget=record Kind,Path,DisplayName,Context:string;end;
 TRemoteFileTargetResolver=class
 public function Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;virtual;abstract;end;
 TRemoteFileWriter=class
 public
  function Append(const Bytes:RawByteString;out Code:string):Boolean;virtual;abstract;
  function Commit(const Current:TRemoteFileTarget;out Code:string):Boolean;virtual;abstract;
  procedure Cancel;virtual;abstract;
 end;
 TRemoteFileSystem=class
 public function Open(const Target:TRemoteFileTarget;const Name:string;out Code:string):TRemoteFileWriter;virtual;abstract;end;
 TRemoteFileReceiver=class
 private
  FResolver:TRemoteFileTargetResolver;FSystem:TRemoteFileSystem;FWriter:TRemoteFileWriter;
  FID,FName:string;FTarget:TRemoteFileTarget;FSize,FReceived,FNextSeq:Int64;FLastAt:QWord;
  procedure Clear;
 public
  // Takes ownership of injected providers. Tests must inject a fake resolver.
  constructor Create(Resolver:TRemoteFileTargetResolver=nil;FileSystem:TRemoteFileSystem=nil);
  destructor Destroy;override;
  function ResolveTarget(out Target:TRemoteFileTarget;out Code:string):Boolean;
  function Process(Data:TJSONObject;const Target:TRemoteFileTarget;TargetOK:Boolean;
    const TargetCode:string;NowMS:QWord;out Accepted:Boolean):string;
  function Cancel(const Code:string):string;
  function Tick(NowMS:QWord):string;
  function Active:Boolean;
 end;
function ValidRemoteFileName(const Name:string):Boolean;
function RemoteFileError(Data:TJSONObject;const Code:string;Received:Int64=0):string;
function CreateNativeRemoteFileResolver:TRemoteFileTargetResolver;
function CreateNativeRemoteFileSystem:TRemoteFileSystem;
implementation
uses Windows,ActiveX,Variants,ShlObj,base64;
type
 // Exact ExDisp.h vtable. In particular FindWindowSW's HWND output is a
 // 32-bit LONG*, not a VARIANT reference or a 64-bit native HWND*.
 IRemoteShellWindows=interface(IDispatch)
 ['{85CB6900-4D95-11CF-960C-0080C7F4EE85}']
  function GetCount(out Count:LongInt):HRESULT;stdcall;
  function Item(Index:OleVariant;out Folder:IDispatch):HRESULT;stdcall;
  function NewEnum(out Enumerator:IUnknown):HRESULT;stdcall;
  function RegisterWindow(Dispatch:IDispatch;Window,WindowClass:LongInt;out Cookie:LongInt):HRESULT;stdcall;
  function RegisterPending(ThreadID:LongInt;var Location,Root:OleVariant;WindowClass:LongInt;out Cookie:LongInt):HRESULT;stdcall;
  function Revoke(Cookie:LongInt):HRESULT;stdcall;
  function OnNavigate(Cookie:LongInt;var Location:OleVariant):HRESULT;stdcall;
  function OnActivated(Cookie:LongInt;Active:WordBool):HRESULT;stdcall;
  function FindWindowSW(var Location,Root:OleVariant;WindowClass:LongInt;out Window:LongInt;Options:LongInt;out Dispatch:IDispatch):HRESULT;stdcall;
  function OnCreated(Cookie:LongInt;Unknown:IUnknown):HRESULT;stdcall;
  function ProcessAttachDetach(Attach:WordBool):HRESULT;stdcall;
 end;
 IRemoteShellItem=interface(IUnknown)
 ['{43826D1E-E718-42EE-BC55-A1E261C37BFE}']
  function BindToHandler(Context:IBindCtx;const Handler,IID:TGUID;out Obj):HRESULT;stdcall;
  function GetParent(out Parent:IUnknown):HRESULT;stdcall;
  function GetDisplayName(Kind:DWORD;out Name:PWideChar):HRESULT;stdcall;
  function GetAttributes(Mask:DWORD;out Attributes:DWORD):HRESULT;stdcall;
  function Compare(Item:IUnknown;Hint:DWORD;out Order:LongInt):HRESULT;stdcall;
 end;
 TNativeTargetResolver=class(TRemoteFileTargetResolver)
 public function Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;override;end;
 TUnavailableTargetResolver=class(TRemoteFileTargetResolver)
 public function Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;override;end;
 TNativeFileSystem=class(TRemoteFileSystem)
 public function Open(const Target:TRemoteFileTarget;const Name:string;out Code:string):TRemoteFileWriter;override;end;
 TNativeFileWriter=class(TRemoteFileWriter)
 private
  FFile,FDirectory:THandle;FPath,FName,FTemp:UnicodeString;FIdentity:string;FParents:array of THandle;
  function LockDirectoryChain:Boolean;
 public
  constructor Create;destructor Destroy;override;
  function Initialize(const Target:TRemoteFileTarget;const Name:string;out Code:string):Boolean;
  function Append(const Bytes:RawByteString;out Code:string):Boolean;override;
  function Commit(const Current:TRemoteFileTarget;out Code:string):Boolean;override;
  procedure Cancel;override;
 end;
 TFileRenameData=record Replace:LongBool;Root:THandle;NameLength:DWORD;Name:array[0..0]of WideChar;end;
 PFileRenameData=^TFileRenameData;
 TFileBasicData=record Creation,Access,WriteTime,ChangeTime:Int64;Attributes:DWORD;end;
const TopLevelBrowser:TGUID='{4C96BE40-915C-11CF-99D3-00AA004AE837}';
 DesktopFolderID:TGUID='{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}';
 FolderPersistID:TGUID='{1AC3D9F0-175C-11D1-95BE-00609797EA4F}';
 BrowserID:TGUID='{000214E2-0000-0000-C000-000000000046}';
 ShellWindowsClass:TGUID='{9BA05972-F6A8-11CF-A442-00A0C90A8F39}';
 ShellWindowsID:TGUID='{85CB6900-4D95-11CF-960C-0080C7F4EE85}';
 ShellItemID:TGUID='{43826D1E-E718-42EE-BC55-A1E261C37BFE}';
 RemoteOpenReparsePoint=$00200000;RemoteDeleteAccess=$00010000;
function NativeSetFileInfo(H:THandle;InfoClass:Integer;Info:Pointer;Size:DWORD):BOOL;stdcall;external 'kernel32.dll' name 'SetFileInformationByHandle';
function NativeFinalPath(H:THandle;Buffer:PWideChar;Size,Flags:DWORD):DWORD;stdcall;external 'kernel32.dll' name 'GetFinalPathNameByHandleW';
function NativeItemFromIDList(IDList:PItemIDList;const IID:TGUID;out Item:IRemoteShellItem):HRESULT;stdcall;external 'shell32.dll' name 'SHCreateItemFromIDList';

function IntegerField(O:TJSONObject;const Name:string;out N:Int64):Boolean;
var D:TJSONData;S:string;
begin
 Result:=False;N:=0;if O=nil then Exit;D:=O.Find(Name);if(D=nil)or(D.JSONType<>jtNumber)then Exit;
 S:=D.AsJSON;Result:=TryStrToInt64(S,N);
end;
function StringField(O:TJSONObject;const Name:string;out S:string):Boolean;
var D:TJSONData;
begin S:='';Result:=False;if O=nil then Exit;D:=O.Find(Name);if(D=nil)or(D.JSONType<>jtString)then Exit;S:=D.AsString;Result:=True;end;
function ValidID(const ID:string):Boolean;
var C:Char;
begin Result:=False;if Length(ID)<>32 then Exit;for C in ID do if not(C in['0'..'9','a'..'f','A'..'F'])then Exit;Result:=True;end;
function Response(const ID:string;Seq:Int64;const Status:string;Received:Int64;const Code:string=''):TJSONObject;
begin Result:=TJSONObject.Create;Result.Add('type','file_result');Result.Add('id',ID);Result.Add('seq',Seq);Result.Add('status',Status);Result.Add('received',Received);if Code<>''then Result.Add('code',Code);end;
function RemoteFileError(Data:TJSONObject;const Code:string;Received:Int64):string;
var ID:string;Seq:Int64;O:TJSONObject;
begin
 if not StringField(Data,'id',ID)or not ValidID(ID)then ID:='';if not IntegerField(Data,'seq',Seq)or(Seq<0)then Seq:=-1;
 O:=Response(ID,Seq,'error',Received,Code);try Result:=O.AsJSON;finally O.Free;end;
end;
function ValidRemoteFileName(const Name:string):Boolean;
var W:UnicodeString;I,P:Integer;Base:string;C:WideChar;
begin
 Result:=False;if(Name='')or(Length(Name)>1024)then Exit;W:=UTF8Decode(Name);
 if(UTF8Encode(W)<>Name)or(Length(W)>255)or(W='.')or(W='..')then Exit;
 if(Ord(W[Length(W)])<128)and(W[Length(W)]in[' ','.'])then Exit;
 I:=1;while I<=Length(W)do begin
  C:=W[I];if(Ord(C)<32)or(Ord(C)=127)or((Ord(C)<128)and(C in['<','>',':','"','/','\','|','?','*']))then Exit;
  if(Ord(C)>=$D800)and(Ord(C)<=$DBFF)then begin Inc(I);if(I>Length(W))or(Ord(W[I])<$DC00)or(Ord(W[I])>$DFFF)then Exit;end
  else if(Ord(C)>=$DC00)and(Ord(C)<=$DFFF)then Exit;Inc(I);
 end;
 Base:=UpperCase(Name);P:=Pos('.',Base);if P>0 then Base:=Copy(Base,1,P-1);
 if(Base='CON')or(Base='PRN')or(Base='AUX')or(Base='NUL')or(Base='CONIN$')or(Base='CONOUT$')or(Base='CLOCK$')then Exit;
 if(Copy(Base,1,3)='COM')or(Copy(Base,1,3)='LPT')then begin
  Base:=Copy(Base,4,MaxInt);if(Length(Base)=1)and(Base[1]in['1'..'9'])then Exit;
  if(UTF8Decode(Base)=UnicodeString('¹'))or(UTF8Decode(Base)=UnicodeString('²'))or(UTF8Decode(Base)=UnicodeString('³'))then Exit;
 end;Result:=True;
end;
function SameTarget(const A,B:TRemoteFileTarget):Boolean;
begin Result:=(A.Kind=B.Kind)and(A.Context=B.Context)and SameText(A.Path,B.Path);end;
constructor TRemoteFileReceiver.Create(Resolver:TRemoteFileTargetResolver;FileSystem:TRemoteFileSystem);
begin
 inherited Create;FResolver:=Resolver;FSystem:=FileSystem;
 if FResolver=nil then FResolver:=CreateNativeRemoteFileResolver;if FSystem=nil then FSystem:=CreateNativeRemoteFileSystem;
end;
destructor TRemoteFileReceiver.Destroy;
begin Clear;FResolver.Free;FSystem.Free;inherited;end;
procedure TRemoteFileReceiver.Clear;
begin if FWriter<>nil then begin FWriter.Cancel;FreeAndNil(FWriter);end;FID:='';FName:='';FSize:=0;FReceived:=0;FNextSeq:=0;FLastAt:=0;FTarget:=Default(TRemoteFileTarget);end;
function TRemoteFileReceiver.Active:Boolean;begin Result:=FWriter<>nil;end;
function TRemoteFileReceiver.ResolveTarget(out Target:TRemoteFileTarget;out Code:string):Boolean;
begin
 Target:=Default(TRemoteFileTarget);Code:='target_unavailable';try Result:=FResolver.Resolve(Target,Code);except Result:=False;Code:='target_unavailable';end;
end;
function TRemoteFileReceiver.Cancel(const Code:string):string;
var O:TJSONObject;
begin Result:='';if not Active then Exit;O:=Response(FID,-1,'error',FReceived,Code);try Result:=O.AsJSON;finally O.Free;Clear;end;end;
function TRemoteFileReceiver.Tick(NowMS:QWord):string;
begin Result:='';if Active and(NowMS-FLastAt>=RemoteFileIdleMS)then Result:=Cancel('timeout');end;
function TRemoteFileReceiver.Process(Data:TJSONObject;const Target:TRemoteFileTarget;TargetOK:Boolean;
 const TargetCode:string;NowMS:QWord;out Accepted:Boolean):string;
var Kind,ID,Name,Encoded,Code:string;Seq,Size,Offset:Int64;Decoded:RawByteString;O,Dest:TJSONObject;I,Want:Integer;
 function Fail(const Reason:string;AbortCurrent:Boolean=True):string;
 begin Result:=RemoteFileError(Data,Reason,FReceived);if AbortCurrent and(ID=FID)then Clear;end;
 function KeysOK(const Keys:array of string):Boolean;
 var K,J:Integer;Found:Boolean;
 begin Result:=False;for K:=0 to Data.Count-1 do begin
  for J:=0 to K-1 do if Data.Names[K]=Data.Names[J]then Exit;
  Found:=False;for J:=Low(Keys)to High(Keys)do if Data.Names[K]=Keys[J]then Found:=True;if not Found then Exit;
 end;Result:=True;end;
begin
 Accepted:=False;ID:='';Seq:=-1;
 if not StringField(Data,'id',ID)or not ValidID(ID)then Exit(RemoteFileError(Data,'invalid_id'));
 if not IntegerField(Data,'seq',Seq)or(Seq<0)or(Seq>2147483647)then Exit(Fail('invalid_seq'));
 if not StringField(Data,'type',Kind)then Exit(Fail('invalid_type'));
 if Kind='file_begin'then begin
  if Active then Exit(Fail('busy',False));
  if not KeysOK(['type','id','seq','name','size'])or(Seq<>0)then Exit(Fail('invalid_seq'));
  if not StringField(Data,'name',Name)or not ValidRemoteFileName(Name)then Exit(Fail('invalid_name'));
  if not IntegerField(Data,'size',Size)or(Size<0)or(Size>RemoteFileMaxBytes)then Exit(Fail('invalid_size'));
  if not TargetOK or((Target.Kind<>'explorer')and(Target.Kind<>'desktop'))then Exit(Fail('target_unavailable'));
  Code:='io_error';try FWriter:=FSystem.Open(Target,Name,Code);except FWriter:=nil;end;
  if FWriter=nil then Exit(Fail(Code));
  FID:=ID;FName:=Name;FTarget:=Target;FSize:=Size;FReceived:=0;FNextSeq:=1;FLastAt:=NowMS;Accepted:=True;
  O:=Response(ID,Seq,'ready',0);try O.Add('chunkBytes',RemoteFileChunkBytes);O.Add('maxBytes',RemoteFileMaxBytes);
   Dest:=TJSONObject.Create;Dest.Add('kind',Target.Kind);Dest.Add('displayName',Target.DisplayName);O.Add('target',Dest);Result:=O.AsJSON;
  finally O.Free;end;Exit;
 end;
 if not Active or(ID<>FID)then Exit(Fail('invalid_seq',False));
 if Kind='file_abort'then begin
  if not KeysOK(['type','id','seq'])then Exit(Fail('invalid_seq'));
  O:=Response(ID,Seq,'aborted',FReceived);try Result:=O.AsJSON;finally O.Free;Clear;end;Accepted:=True;Exit;
 end;
 if Seq<>FNextSeq then Exit(Fail('invalid_seq'));
 if Kind='file_chunk'then begin
  if not KeysOK(['type','id','seq','offset','data'])or not IntegerField(Data,'offset',Offset)or(Offset<>FReceived)then Exit(Fail('invalid_seq'));
  if not StringField(Data,'data',Encoded)or(Length(Encoded)=0)or(Length(Encoded)>5464)or(Length(Encoded)mod 4<>0)then Exit(Fail('invalid_chunk'));
  for I:=1 to Length(Encoded)do if not(Encoded[I]in['A'..'Z','a'..'z','0'..'9','+','/','='])then Exit(Fail('invalid_chunk'));
  try Decoded:=DecodeStringBase64(Encoded);except Exit(Fail('invalid_chunk'));end;
  Want:=RemoteFileChunkBytes;if FSize-FReceived<Want then Want:=FSize-FReceived;
  if(Want<=0)or(Length(Decoded)<>Want)or(EncodeStringBase64(Decoded)<>Encoded)then Exit(Fail('invalid_chunk'));
  Code:='io_error';try if not FWriter.Append(Decoded,Code)then Exit(Fail(Code));except Exit(Fail('io_error'));end;
  Inc(FReceived,Length(Decoded));Inc(FNextSeq);FLastAt:=NowMS;Accepted:=True;O:=Response(ID,Seq,'ack',FReceived);
  try Result:=O.AsJSON;finally O.Free;end;Exit;
 end;
 if Kind='file_end'then begin
  if not KeysOK(['type','id','seq'])then Exit(Fail('invalid_seq'));
  if FReceived<>FSize then Exit(Fail('size_mismatch'));
  if not TargetOK or not SameTarget(FTarget,Target)then Exit(Fail('target_changed'));
  Code:='io_error';try if not FWriter.Commit(Target,Code)then Exit(Fail(Code));except Exit(Fail('io_error'));end;
  O:=Response(ID,Seq,'done',FReceived);try O.Add('name',FName);O.Add('size',FSize);Result:=O.AsJSON;finally O.Free;Clear;end;Accepted:=True;Exit;
 end;
 Result:=Fail('invalid_type');
end;

function ClassOfWindow(W:HWND):string;
var B:array[0..255]of WideChar;N:Integer;
begin N:=GetClassNameW(W,B,Length(B));if N>0 then Result:=UTF8Encode(UnicodeString(PWideChar(@B[0])))else Result:='';end;
function WindowRoot(W:HWND):HWND;
begin Result:=GetAncestor(W,GA_ROOT);if Result=0 then Result:=W;end;
function WindowHasCurrentUser(W:HWND):Boolean;
var PID,Needed,OtherSize:DWORD;ProcessHandle,OwnToken,OtherToken:THandle;OwnInfo,OtherInfo:Pointer;
begin
 Result:=False;OwnToken:=0;OtherToken:=0;OwnInfo:=nil;OtherInfo:=nil;PID:=0;GetWindowThreadProcessId(W,@PID);if PID=0 then Exit;
 ProcessHandle:=OpenProcess($1000,False,PID);if ProcessHandle=0 then Exit;
 try
  if not OpenProcessToken(GetCurrentProcess,TOKEN_QUERY,OwnToken)or not OpenProcessToken(ProcessHandle,TOKEN_QUERY,OtherToken)then Exit;
  Needed:=0;OtherSize:=0;GetTokenInformation(OwnToken,TokenUser,nil,0,Needed);GetTokenInformation(OtherToken,TokenUser,nil,0,OtherSize);
  if(Needed=0)or(OtherSize=0)then Exit;GetMem(OwnInfo,Needed);GetMem(OtherInfo,OtherSize);
  if not GetTokenInformation(OwnToken,TokenUser,OwnInfo,Needed,Needed)or not GetTokenInformation(OtherToken,TokenUser,OtherInfo,OtherSize,OtherSize)then Exit;
  Result:=EqualSid(PSID(PPointer(OwnInfo)^),PSID(PPointer(OtherInfo)^));
 finally
  if OwnInfo<>nil then FreeMem(OwnInfo);if OtherInfo<>nil then FreeMem(OtherInfo);
  if OwnToken<>0 then CloseHandle(OwnToken);if OtherToken<>0 then CloseHandle(OtherToken);CloseHandle(ProcessHandle);
 end;
end;
function TUnavailableTargetResolver.Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;
begin Target:=Default(TRemoteFileTarget);Code:='target_unavailable';Result:=False;end;
function TNativeTargetResolver.Resolve(out Target:TRemoteFileTarget;out Code:string):Boolean;
var Foreground,Root,ViewWindow,BrowserWindow:HWND;Init:HRESULT;List:IRemoteShellWindows;Location,Empty,Index:OleVariant;WindowID:LongInt;
 Disp:IDispatch;Service:IServiceProvider;Browser:IShellBrowser;View:IShellView;Folder:IFolderView;Persist:IPersistFolder2;ShellItem:IRemoteShellItem;
 PIDL:PItemIDList;DesktopPath,ResolvedPath:PWideChar;Candidate:TRemoteFileTarget;I,Count,Found:LongInt;Attributes:DWORD;FolderResult:HRESULT;Desktop:Boolean;
 function ReadView(const D:IDispatch;IsDesktop:Boolean;out T:TRemoteFileTarget):Boolean;
 begin
  Result:=False;T:=Default(TRemoteFileTarget);Service:=nil;Browser:=nil;View:=nil;Folder:=nil;Persist:=nil;ShellItem:=nil;PIDL:=nil;
  if not Supports(D,IServiceProvider,Service)then Exit;
  if Service.QueryService(TopLevelBrowser,BrowserID,Browser)<0 then Exit;
  if Browser.GetWindow(BrowserWindow)<0 then Exit;
  if not IsDesktop and(WindowRoot(BrowserWindow)<>Root)then Exit;
  if Browser.QueryActiveShellView(View)<0 then Exit;if View.GetWindow(ViewWindow)<0 then Exit;
  if not IsWindowVisible(ViewWindow)then Exit;
  if IsDesktop then begin
   if(Root<>GetShellWindow)and(Root<>WindowRoot(ViewWindow))then Exit;
   DesktopPath:=nil;try if SHGetKnownFolderPath(DesktopFolderID,0,0,DesktopPath)<0 then Exit;T.Path:=UTF8Encode(UnicodeString(DesktopPath));finally if DesktopPath<>nil then CoTaskMemFree(DesktopPath);end;
   T.Kind:='desktop';
  end else begin
   if WindowRoot(ViewWindow)<>Root then Exit;if not Supports(View,IFolderView,Folder)then Exit;
   if Folder.GetFolder(FolderPersistID,@Persist)<0 then Exit;if Persist=nil then Exit;FolderResult:=Persist.GetCurFolder(PIDL);
   try
    if(FolderResult<>S_OK)or(PIDL=nil)then Exit;if NativeItemFromIDList(PIDL,ShellItemID,ShellItem)<0 then Exit;
    Attributes:=0;if ShellItem.GetAttributes(SFGAO_FILESYSTEM or SFGAO_FOLDER,Attributes)<0 then Exit;
    if Attributes and(SFGAO_FILESYSTEM or SFGAO_FOLDER)<>(SFGAO_FILESYSTEM or SFGAO_FOLDER)then Exit;
    ResolvedPath:=nil;try if ShellItem.GetDisplayName(SIGDN_FILESYSPATH,ResolvedPath)<0 then Exit;if ResolvedPath=nil then Exit;T.Path:=UTF8Encode(UnicodeString(ResolvedPath));finally if ResolvedPath<>nil then CoTaskMemFree(ResolvedPath);end;
   finally ShellItem:=nil;if PIDL<>nil then CoTaskMemFree(PIDL);PIDL:=nil;end;
   T.Kind:='explorer';
  end;
  if T.Path=''then Exit;Attributes:=GetFileAttributesW(PWideChar(UTF8Decode(T.Path)));
  if(Attributes=INVALID_FILE_ATTRIBUTES)or(Attributes and FILE_ATTRIBUTE_DIRECTORY=0)then Exit;
  T.DisplayName:=T.Path;T.Context:=IntToHex(PtrUInt(Root),16)+':'+IntToHex(PtrUInt(ViewWindow),16)+':'+T.Path;Result:=True;
 end;
begin
 Result:=False;Target:=Default(TRemoteFileTarget);Code:='target_unavailable';Foreground:=GetForegroundWindow;if Foreground=0 then Exit;Root:=WindowRoot(Foreground);
 Desktop:=(ClassOfWindow(Root)='Progman')or(ClassOfWindow(Root)='WorkerW');
 if not Desktop and(ClassOfWindow(Root)<>'CabinetWClass')and(ClassOfWindow(Root)<>'ExploreWClass')then Exit;
 if not WindowHasCurrentUser(Root)then Exit;
 Init:=CoInitializeEx(nil,COINIT_APARTMENTTHREADED);if Init<0 then Exit;
 try try
  if CoCreateInstance(ShellWindowsClass,nil,CLSCTX_ALL,ShellWindowsID,List)<0 then Exit;Found:=0;
  if Desktop then begin
   Location:=LongInt(0);Empty:=Unassigned;WindowID:=0;if List.FindWindowSW(Location,Empty,8,WindowID,1,Disp)<>S_OK then Exit;
   if ReadView(Disp,True,Candidate)then begin Target:=Candidate;Found:=1;end;
  end else begin
   if List.GetCount(Count)<0 then Exit;if(Count<0)or(Count>512)then Exit;
   for I:=0 to Count-1 do begin
    Index:=LongInt(I);Disp:=nil;if List.Item(Index,Disp)<0 then Continue;if Disp=nil then Continue;
    if ReadView(Disp,False,Candidate)then begin if(Found>0)and not SameTarget(Target,Candidate)then Exit;Target:=Candidate;Inc(Found);end;
   end;
  end;
  Result:=(Found>0)and(GetForegroundWindow=Foreground);if not Result then Target:=Default(TRemoteFileTarget);
 except Result:=False;Target:=Default(TRemoteFileTarget);end;
 finally
  ShellItem:=nil;Persist:=nil;Folder:=nil;View:=nil;Browser:=nil;Service:=nil;Disp:=nil;List:=nil;CoUninitialize;
 end;
end;
function CreateNativeRemoteFileResolver:TRemoteFileTargetResolver;
begin {$ifdef OWC_SYNTHETIC_CAPTURE}Result:=TUnavailableTargetResolver.Create{$else}Result:=TNativeTargetResolver.Create{$endif};end;

function DirectoryIdentity(H:THandle):string;
var I:BY_HANDLE_FILE_INFORMATION;
begin Result:='';if GetFileInformationByHandle(H,I)then Result:=IntToHex(I.dwVolumeSerialNumber,8)+':'+IntToHex(I.nFileIndexHigh,8)+IntToHex(I.nFileIndexLow,8);end;
function FinalPath(H:THandle):UnicodeString;
var B:array[0..32767]of WideChar;N:DWORD;
begin Result:='';N:=NativeFinalPath(H,@B[0],Length(B),0);if(N>0)and(N<Length(B))then SetString(Result,PWideChar(@B[0]),N);end;
function SafeDirectory(const Path:UnicodeString):Boolean;
var Root,Part:UnicodeString;I:Integer;A:DWORD;
begin
 Result:=False;if(Length(Path)<3)or not(Path[1]in['A'..'Z','a'..'z'])or(Path[2]<>':')or(Path[3]<>'\')then Exit;
 Root:=Copy(Path,1,3);if not(GetDriveTypeW(PWideChar(Root))in[DRIVE_FIXED,DRIVE_REMOVABLE])then Exit;
 Part:=Root;for I:=4 to Length(Path)+1 do if(I>Length(Path))or(Path[I]='\')then begin
  Part:=Copy(Path,1,I-1);A:=GetFileAttributesW(PWideChar(Part));if(A=INVALID_FILE_ATTRIBUTES)or(A and FILE_ATTRIBUTE_DIRECTORY=0)or(A and FILE_ATTRIBUTE_REPARSE_POINT<>0)then Exit;
 end;Result:=True;
end;
constructor TNativeFileWriter.Create;
begin inherited;FFile:=INVALID_HANDLE_VALUE;FDirectory:=INVALID_HANDLE_VALUE;end;
destructor TNativeFileWriter.Destroy;
begin Cancel;inherited;end;
procedure TNativeFileWriter.Cancel;
var DeleteFile:LongBool;I:Integer;
begin
 if FFile<>INVALID_HANDLE_VALUE then begin DeleteFile:=True;NativeSetFileInfo(FFile,4,@DeleteFile,SizeOf(DeleteFile));CloseHandle(FFile);FFile:=INVALID_HANDLE_VALUE;end;
 if FDirectory<>INVALID_HANDLE_VALUE then begin CloseHandle(FDirectory);FDirectory:=INVALID_HANDLE_VALUE;end;
 for I:=High(FParents)downto 0 do CloseHandle(FParents[I]);SetLength(FParents,0);FTemp:='';
end;
function TNativeFileWriter.LockDirectoryChain:Boolean;
var Plain,Part:UnicodeString;I:Integer;H:THandle;Info:BY_HANDLE_FILE_INFORMATION;
 function LockPart(const P:UnicodeString):Boolean;
 begin
  Result:=False;H:=CreateFileW(PWideChar(P),FILE_READ_ATTRIBUTES,FILE_SHARE_READ or FILE_SHARE_WRITE,nil,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS or RemoteOpenReparsePoint,0);
  if H=INVALID_HANDLE_VALUE then Exit;
  if not GetFileInformationByHandle(H,Info)or(Info.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY=0)or(Info.dwFileAttributes and FILE_ATTRIBUTE_REPARSE_POINT<>0)then begin CloseHandle(H);Exit;end;
  SetLength(FParents,Length(FParents)+1);FParents[High(FParents)]:=H;Result:=True;
 end;
begin
 Result:=False;Plain:=FPath;
 if(Length(Plain)>4)and(Plain[1]=#92)and(Plain[2]=#92)and(Plain[3]='?')and(Plain[4]=#92)then Delete(Plain,1,4);
 if not SafeDirectory(Plain)then Exit;if not LockPart(Copy(Plain,1,3))then Exit;
 for I:=4 to Length(Plain)+1 do if(I>Length(Plain))or(Plain[I]=#92)then begin Part:=Copy(Plain,1,I-1);if not LockPart(Part)then Exit;end;
 // Each physical ancestor is held without FILE_SHARE_DELETE. The absolute
 // Win32 rename cannot be redirected by renaming/replacing an ancestor.
 Result:=True;
end;
function TNativeFileWriter.Initialize(const Target:TRemoteFileTarget;const Name:string;out Code:string):Boolean;
var G:TGUID;TempName:string;I:Integer;Actual:UnicodeString;
begin
 Result:=False;Code:='target_unavailable';FPath:=UTF8Decode(Target.Path);FName:=UTF8Decode(Name);
 if not ValidRemoteFileName(Name)then begin Code:='invalid_name';Exit;end;
 while(Length(FPath)>3)and(FPath[Length(FPath)]='\')do Delete(FPath,Length(FPath),1);
 if not SafeDirectory(FPath)then Exit;
 FDirectory:=CreateFileW(PWideChar(FPath),FILE_READ_ATTRIBUTES,FILE_SHARE_READ or FILE_SHARE_WRITE,nil,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS or RemoteOpenReparsePoint,0);
 if FDirectory=INVALID_HANDLE_VALUE then Exit;FIdentity:=DirectoryIdentity(FDirectory);FPath:=FinalPath(FDirectory);
 if(FIdentity='')or(FPath='')or not LockDirectoryChain then Exit;
 Actual:=FPath;if Actual[Length(Actual)]<>'\'then Actual:=Actual+'\';
 if GetFileAttributesW(PWideChar(Actual+FName))<>INVALID_FILE_ATTRIBUTES then begin Code:='exists';Exit;end;
 Code:='io_error';for I:=1 to 4 do begin
  if CreateGUID(G)<>0 then Exit;TempName:=GUIDToString(G);TempName:=StringReplace(StringReplace(TempName,'{','',[rfReplaceAll]),'}','',[rfReplaceAll]);
  FTemp:=Actual+'.youtmd-remote-'+UTF8Decode(TempName)+'.part';
  FFile:=CreateFileW(PWideChar(FTemp),GENERIC_WRITE or RemoteDeleteAccess or FILE_READ_ATTRIBUTES,0,nil,CREATE_NEW,FILE_ATTRIBUTE_HIDDEN or FILE_ATTRIBUTE_TEMPORARY or RemoteOpenReparsePoint,0);
  if FFile<>INVALID_HANDLE_VALUE then Break;if GetLastError<>ERROR_FILE_EXISTS then Exit;
 end;
 if FFile=INVALID_HANDLE_VALUE then Exit;
 // No bytes are accepted before confirming the created object's physical parent.
 if not SameText(UTF8Encode(ExcludeTrailingPathDelimiter(ExtractFileDir(FinalPath(FFile)))),UTF8Encode(ExcludeTrailingPathDelimiter(FPath)))then begin Code:='target_changed';Exit;end;
 Result:=True;
end;
function TNativeFileWriter.Append(const Bytes:RawByteString;out Code:string):Boolean;
var Written:DWORD;
begin Code:='io_error';Result:=(FFile<>INVALID_HANDLE_VALUE)and(Length(Bytes)>0);if Result then Result:=WriteFile(FFile,Bytes[1],Length(Bytes),Written,nil)and(Written=DWORD(Length(Bytes)));end;
function TNativeFileWriter.Commit(const Current:TRemoteFileTarget;out Code:string):Boolean;
var CurrentDir:THandle;B:TFileBasicData;Info:PFileRenameData;Offset,Size:SizeUInt;E:DWORD;Destination:UnicodeString;
begin
 Result:=False;Code:='target_changed';if FFile=INVALID_HANDLE_VALUE then Exit;
 if not SafeDirectory(UTF8Decode(Current.Path))then Exit;
 CurrentDir:=CreateFileW(PWideChar(UTF8Decode(Current.Path)),FILE_READ_ATTRIBUTES,FILE_SHARE_READ or FILE_SHARE_WRITE,nil,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS or RemoteOpenReparsePoint,0);
 if CurrentDir=INVALID_HANDLE_VALUE then Exit;try if DirectoryIdentity(CurrentDir)<>FIdentity then Exit;finally CloseHandle(CurrentDir);end;
 Code:='io_error';if not FlushFileBuffers(FFile)then Exit;
 FillChar(B,SizeOf(B),0);B.Attributes:=FILE_ATTRIBUTE_NORMAL;if not NativeSetFileInfo(FFile,0,@B,SizeOf(B))then Exit;
 Destination:=FPath;if Destination[Length(Destination)]<>#92 then Destination:=Destination+#92;Destination:=Destination+FName;
 Info:=nil;Offset:=PtrUInt(@Info^.Name[0]);Size:=Offset+Length(Destination)*SizeOf(WideChar)+SizeOf(WideChar);GetMem(Info,Size);
 try
  FillChar(Info^,Size,0);Info^.Replace:=False;Info^.Root:=0;Info^.NameLength:=Length(Destination)*SizeOf(WideChar);Move(Destination[1],Info^.Name[0],Info^.NameLength);
  if not NativeSetFileInfo(FFile,3,Info,Size)then begin E:=GetLastError;if(E=ERROR_ALREADY_EXISTS)or(E=ERROR_FILE_EXISTS)then Code:='exists';Exit;end;
 finally FreeMem(Info);end;
 // Successful rename is the commit point. Never delete a delivered file.
 CloseHandle(FFile);FFile:=INVALID_HANDLE_VALUE;Cancel;Result:=True;
end;
function TNativeFileSystem.Open(const Target:TRemoteFileTarget;const Name:string;out Code:string):TRemoteFileWriter;
var W:TNativeFileWriter;
begin W:=TNativeFileWriter.Create;try if W.Initialize(Target,Name,Code)then begin Result:=W;W:=nil;end else Result:=nil;finally W.Free;end;end;
function CreateNativeRemoteFileSystem:TRemoteFileSystem;
begin Result:=TNativeFileSystem.Create;end;
end.
