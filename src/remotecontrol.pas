unit RemoteControl;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses Classes,SysUtils,Types,Windows,SyncObjs,fpjson,RemoteFiles;
type
 TRemoteInputKind=(riMove,riButton,riWheel,riKey,riText);
 TRemoteInput=record Kind:TRemoteInputKind;X,Y,Value:Integer;Down:Boolean;Text:UnicodeString;end;
 TRemoteInputSink=class
 public procedure Send(const Input:TRemoteInput);virtual;abstract;end;
 TDesktopRemoteControl=class
 private
  FGuard:TCriticalSection;FSink:TRemoteInputSink;FBounds:TRect;
  FAllowed,FRunning,FPasteAllowed:Boolean;FOwner:string;FExpires:QWord;
  FShareURL:string;FShareAvailable:Boolean;
  FFiles:TRemoteFileReceiver;FEpoch:QWord;FFileEventOwner,FFileEvent:string;
  FKeys:array[0..255]of Boolean;FButtons:array[0..2]of Boolean;
  procedure ReleaseHeldInputs;
  procedure ReleaseInputs;
  procedure Expire;
  procedure AbortFiles(const Code:string);
  function FilePermit(const ID:string):Boolean;
 protected function Clock:QWord;virtual;
 public
  constructor Create(Sink:TRemoteInputSink=nil;Targets:TRemoteFileTargetResolver=nil;FileSystem:TRemoteFileSystem=nil);
  destructor Destroy;override;
  procedure Configure(const Bounds:TRect;Allowed:Boolean);
  procedure SetAllowed(Value:Boolean);
  procedure SetPasteAllowed(Value:Boolean);
  procedure SetShareLink(const URL:string;Available:Boolean);
  procedure SetRunning(Value:Boolean);
  function Claim(const ID:string):Boolean;
  procedure Release(const ID:string);
  function Accept(const ID:string;Data:TJSONObject):Boolean;
  function Status(const ID:string):string;
  function FileMessage(const ID:string;Data:TJSONObject):string;
  function FileTick(const ID:string):string;
 end;
implementation
uses Math,URIParser;
type
 TWinInput=record
  Kind:DWORD;
  case Integer of
   0:(DX,DY:LONG;MouseData,Flags,Time:DWORD;Extra:PtrUInt);
   1:(VK,Scan:WORD;KeyFlags,KeyTime:DWORD;KeyExtra:PtrUInt);
 end;
 TWindowsInputSink=class(TRemoteInputSink)
 public procedure Send(const Input:TRemoteInput);override;end;
 TNullInputSink=class(TRemoteInputSink)
 public procedure Send(const Input:TRemoteInput);override;end;
function NativeSendInput(Count:UINT;Inputs:Pointer;Size:Integer):UINT;stdcall;external 'user32.dll' name 'SendInput';
procedure TNullInputSink.Send(const Input:TRemoteInput);begin end;
procedure TWindowsInputSink.Send(const Input:TRemoteInput);
var I:TWinInput;W,H,J:Integer;U:UnicodeString;
 procedure Submit;begin if NativeSendInput(1,@I,SizeOf(I))<>1 then raise Exception.Create('Windows rejected remote input');end;
begin
 FillChar(I,SizeOf(I),0);
 case Input.Kind of
  riMove:begin
   W:=GetSystemMetrics(SM_CXVIRTUALSCREEN);H:=GetSystemMetrics(SM_CYVIRTUALSCREEN);if(W<2)or(H<2)then Exit;
   I.DX:=Round((Input.X-GetSystemMetrics(SM_XVIRTUALSCREEN))*65535.0/(W-1));
   I.DY:=Round((Input.Y-GetSystemMetrics(SM_YVIRTUALSCREEN))*65535.0/(H-1));I.Flags:=$0001 or $8000 or $4000;Submit;
  end;
  riButton:begin
   case Input.Value of 0:if Input.Down then I.Flags:=$0002 else I.Flags:=$0004;
    1:if Input.Down then I.Flags:=$0020 else I.Flags:=$0040;
    2:if Input.Down then I.Flags:=$0008 else I.Flags:=$0010;else Exit;end;Submit;
  end;
  riWheel:begin I.Flags:=$0800;I.MouseData:=DWORD(Input.Value);Submit;end;
  riKey:begin I.Kind:=1;I.VK:=Input.Value;if not Input.Down then I.KeyFlags:=$0002;
   if Input.Value in[VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN,VK_HOME,VK_END,VK_PRIOR,VK_NEXT,VK_INSERT,VK_DELETE,VK_RCONTROL,VK_RMENU,VK_LWIN,VK_RWIN]then I.KeyFlags:=I.KeyFlags or $0001;Submit;
  end;
  riText:begin U:=Input.Text;for J:=1 to Length(U)do begin I.Kind:=1;I.VK:=0;I.Scan:=Ord(U[J]);I.KeyFlags:=$0004;Submit;I.KeyFlags:=$0006;Submit;end;end;
 end;
end;
function KeyCode(const Code:string):Integer;
begin
 Result:=0;
 if(Length(Code)=4)and(Copy(Code,1,3)='Key')and(Code[4]in['A'..'Z'])then Exit(Ord(Code[4]));
 if(Length(Code)=6)and(Copy(Code,1,5)='Digit')and(Code[6]in['0'..'9'])then Exit(Ord(Code[6]));
 if(Code[1]='F')and TryStrToInt(Copy(Code,2,3),Result)and(Result>=1)and(Result<=12)then Exit(VK_F1+Result-1);
 Result:=0;
 case Code of
  'ControlLeft':Result:=VK_LCONTROL;'ControlRight':Result:=VK_RCONTROL;'ShiftLeft':Result:=VK_LSHIFT;'ShiftRight':Result:=VK_RSHIFT;
  'AltLeft':Result:=VK_LMENU;'AltRight':Result:=VK_RMENU;'MetaLeft':Result:=VK_LWIN;'MetaRight':Result:=VK_RWIN;
  'Enter','NumpadEnter':Result:=VK_RETURN;'Escape':Result:=VK_ESCAPE;'Tab':Result:=VK_TAB;'Backspace':Result:=VK_BACK;
  'Space':Result:=VK_SPACE;'Delete':Result:=VK_DELETE;'Insert':Result:=VK_INSERT;
  'Home':Result:=VK_HOME;'End':Result:=VK_END;'PageUp':Result:=VK_PRIOR;'PageDown':Result:=VK_NEXT;
  'ArrowLeft':Result:=VK_LEFT;'ArrowRight':Result:=VK_RIGHT;'ArrowUp':Result:=VK_UP;'ArrowDown':Result:=VK_DOWN;
  'CapsLock':Result:=VK_CAPITAL;'PrintScreen':Result:=VK_SNAPSHOT;
  'Minus':Result:=$BD;'Equal':Result:=$BB;'BracketLeft':Result:=$DB;'BracketRight':Result:=$DD;
  'Backslash':Result:=$DC;'Semicolon':Result:=$BA;'Quote':Result:=$DE;'Comma':Result:=$BC;'Period':Result:=$BE;'Slash':Result:=$BF;'Backquote':Result:=$C0;
 end;
end;
constructor TDesktopRemoteControl.Create(Sink:TRemoteInputSink;Targets:TRemoteFileTargetResolver;FileSystem:TRemoteFileSystem);
begin
 inherited Create;FPasteAllowed:=False;FGuard:=TCriticalSection.Create;FSink:=Sink;
 if FSink=nil then {$ifdef OWC_SYNTHETIC_CAPTURE}FSink:=TNullInputSink.Create{$else}FSink:=TWindowsInputSink.Create{$endif};
 FFiles:=TRemoteFileReceiver.Create(Targets,FileSystem);
end;
destructor TDesktopRemoteControl.Destroy;
begin SetRunning(False);FFiles.Free;FSink.Free;FGuard.Free;inherited;end;
function TDesktopRemoteControl.Clock:QWord;begin Result:=GetTickCount64;end;
procedure TDesktopRemoteControl.ReleaseHeldInputs;
var I:Integer;E:TRemoteInput;
begin
 FillChar(E,SizeOf(E),0);E.Kind:=riKey;E.Down:=False;
 for I:=0 to 255 do if FKeys[I]then begin E.Value:=I;try FSink.Send(E);except end;FKeys[I]:=False;end;
 E.Kind:=riButton;for I:=0 to 2 do if FButtons[I]then begin E.Value:=I;try FSink.Send(E);except end;FButtons[I]:=False;end;
end;
procedure TDesktopRemoteControl.ReleaseInputs;
begin
 AbortFiles('revoked');Inc(FEpoch);ReleaseHeldInputs;FOwner:='';FExpires:=0;
end;
procedure TDesktopRemoteControl.Expire;
begin if(FOwner<>'')and(Clock>=FExpires)then ReleaseInputs;end;
procedure TDesktopRemoteControl.Configure(const Bounds:TRect;Allowed:Boolean);
begin
 FGuard.Acquire;try ReleaseInputs;FBounds:=Bounds;FAllowed:=Allowed;finally FGuard.Release;end;
end;
procedure TDesktopRemoteControl.SetAllowed(Value:Boolean);
begin FGuard.Acquire;try FAllowed:=Value;if not Value then ReleaseInputs;finally FGuard.Release;end;end;
procedure TDesktopRemoteControl.SetPasteAllowed(Value:Boolean);
begin FGuard.Acquire;try FPasteAllowed:=Value;if not Value then begin Inc(FEpoch);AbortFiles('revoked');end;finally FGuard.Release;end;end;
procedure TDesktopRemoteControl.SetShareLink(const URL:string;Available:Boolean);
var U:TURI;C:Char;Valid:Boolean;Port,P,J:Integer;Authority,PortText,HostText:string;
begin
 Valid:=Available and(Length(URL)>0)and(Length(URL)<=4096);
 for C in URL do if(Ord(C)<=32)or(Ord(C)=127)or(C in['\','"','<','>'])then Valid:=False;
 try
  U:=ParseURI(URL);Valid:=Valid and((Copy(LowerCase(URL),1,7)='http://')or(Copy(LowerCase(URL),1,8)='https://'))and
   ((LowerCase(U.Protocol)='http')or(LowerCase(U.Protocol)='https'))and(U.Host<>'')and(U.UserName='')and(U.Password='')and(U.Bookmark='');
  Authority:=Copy(URL,Pos('://',URL)+3,MaxInt);J:=Length(Authority)+1;
  for P:=1 to Length(Authority)do if Authority[P]in['/','?','#']then begin J:=P;Break;end;Authority:=Copy(Authority,1,J-1);
  PortText:='';HostText:=Authority;
  if(Authority<>'')and(Authority[1]='[')then begin P:=Pos(']',Authority);if P<3 then Valid:=False else begin HostText:=Copy(Authority,2,P-2);PortText:=Copy(Authority,P+1,MaxInt);end;end
  else begin P:=Pos(':',Authority);if P>0 then begin HostText:=Copy(Authority,1,P-1);PortText:=Copy(Authority,P,MaxInt);end;end;
  if HostText=''then Valid:=False;
  for C in U.Host do if not(C in['A'..'Z','a'..'z','0'..'9','-','.','[',']',':','%','_'])then Valid:=False;
  if PortText<>''then begin
   if(PortText[1]<>':')or(Length(PortText)<2)then Valid:=False else begin
    Delete(PortText,1,1);for C in PortText do if not(C in['0'..'9'])then Valid:=False;
    Valid:=Valid and TryStrToInt(PortText,Port)and(Port>=1)and(Port<=65535);
   end;
  end;
 except Valid:=False;end;
 FGuard.Acquire;try FShareAvailable:=Valid;if Valid then FShareURL:=URL else FShareURL:='';finally FGuard.Release;end;
end;
procedure TDesktopRemoteControl.SetRunning(Value:Boolean);
begin FGuard.Acquire;try FRunning:=Value;if not Value then ReleaseInputs;finally FGuard.Release;end;end;
function TDesktopRemoteControl.Claim(const ID:string):Boolean;
begin
 FGuard.Acquire;try Expire;Result:=FAllowed and FRunning and(ID<>'')and(Length(ID)<=64)and((FOwner='')or(FOwner=ID))and(FBounds.Right>FBounds.Left)and(FBounds.Bottom>FBounds.Top);
 if Result then begin if FOwner<>ID then Inc(FEpoch);FOwner:=ID;FExpires:=Clock+8000;end;finally FGuard.Release;end;
end;
procedure TDesktopRemoteControl.Release(const ID:string);
begin FGuard.Acquire;try if FOwner=ID then ReleaseInputs;finally FGuard.Release;end;end;
function TDesktopRemoteControl.Status(const ID:string):string;
var O:TJSONObject;
begin
 FGuard.Acquire;try Expire;O:=TJSONObject.Create;try
  O.Add('type','status');O.Add('allowed',FAllowed and FRunning);O.Add('pasteAllowed',FAllowed and FPasteAllowed and FRunning);O.Add('shareAvailable',FShareAvailable);O.Add('shareURL',FShareURL);O.Add('busy',FOwner<>'');O.Add('owned',(FOwner<>'')and(FOwner=ID));Result:=O.AsJSON;
 finally O.Free;end;finally FGuard.Release;end;
end;
procedure TDesktopRemoteControl.AbortFiles(const Code:string);
var Notice:string;
begin
 if FFiles=nil then Exit;Notice:=FFiles.Cancel(Code);
 if Notice<>''then begin FFileEventOwner:=FOwner;FFileEvent:=Notice;end;
end;
function TDesktopRemoteControl.FilePermit(const ID:string):Boolean;
begin Result:=FAllowed and FPasteAllowed and FRunning and(ID<>'')and(FOwner=ID);end;
function TDesktopRemoteControl.FileTick(const ID:string):string;
var Notice:string;
begin
 Result:='';FGuard.Acquire;try
  Expire;Notice:=FFiles.Tick(Clock);if Notice<>''then begin FFileEventOwner:=FOwner;FFileEvent:=Notice;end;
  if(FFileEvent<>'')and(FFileEventOwner=ID)then begin Result:=FFileEvent;FFileEvent:='';FFileEventOwner:='';end;
 finally FGuard.Release;end;
end;
function TDesktopRemoteControl.FileMessage(const ID:string;Data:TJSONObject):string;
var Generation:QWord;Kind,TargetCode:string;Target:TRemoteFileTarget;TargetOK,Accepted,NeedTarget:Boolean;
begin
 if Data=nil then Exit(RemoteFileError(Data,'invalid_type'));
 FGuard.Acquire;try
  Expire;if not FilePermit(ID)then Exit(RemoteFileError(Data,'denied'));
  Generation:=FEpoch;Kind:=Data.Get('type','');NeedTarget:=(Kind='file_begin')or(Kind='file_end');
 finally FGuard.Release;end;
 // Shell COM may block. Never hold the input/revocation guard while querying it.
 Target:=Default(TRemoteFileTarget);TargetCode:='target_unavailable';TargetOK:=False;
 if NeedTarget then TargetOK:=FFiles.ResolveTarget(Target,TargetCode);
 FGuard.Acquire;try
  Expire;if not FilePermit(ID)or(Generation<>FEpoch)then Exit(RemoteFileError(Data,'denied'));
  try Result:=FFiles.Process(Data,Target,TargetOK,TargetCode,Clock,Accepted);
  except AbortFiles('io_error');Exit(RemoteFileError(Data,'io_error'));end;
  if Accepted then FExpires:=Clock+8000;
 finally FGuard.Release;end;
end;
function TDesktopRemoteControl.Accept(const ID:string;Data:TJSONObject):Boolean;
var E:TRemoteInput;Kind,Code:string;X,Y:Double;N:Integer;
begin
 Result:=False;if Data=nil then Exit;FGuard.Acquire;
 try
  Expire;if not FAllowed or not FRunning or(FOwner<>ID)or(ID='')then Exit;
  Kind:=Data.Get('type','');if Kind='heartbeat'then begin FExpires:=Clock+8000;Exit(True);end;
  if Kind='suspend'then begin ReleaseHeldInputs;FExpires:=Clock+8000;Exit(True);end;
  if Kind='reset'then begin ReleaseInputs;Exit(True);end;
  E:=Default(TRemoteInput);
  if(Kind='move')or(Kind='button')then begin
   if(Data.Find('x')=nil)or(Data.Find('y')=nil)then Exit;
   X:=Data.Get('x',-1.0);Y:=Data.Get('y',-1.0);if IsNan(X)or IsNan(Y)or IsInfinite(X)or IsInfinite(Y)or(X<0)or(X>1)or(Y<0)or(Y>1)then Exit;
   E.Kind:=riMove;E.X:=FBounds.Left+Round(X*(FBounds.Right-FBounds.Left-1));E.Y:=FBounds.Top+Round(Y*(FBounds.Bottom-FBounds.Top-1));
   if Kind='button'then begin N:=Data.Get('button',-1);if(N<0)or(N>2)then Exit;E.Value:=N;E.Down:=Data.Get('down',False);end;
   FSink.Send(E);
   if Kind='button'then begin E.Kind:=riButton;FSink.Send(E);FButtons[E.Value]:=E.Down;end;
  end else if Kind='wheel'then begin
   N:=Data.Get('delta',0);if(N=0)or(Abs(Int64(N))>1200)then Exit;E.Kind:=riWheel;E.Value:=N;FSink.Send(E);
  end else if Kind='key'then begin
   Code:=Data.Get('code','');if Code=''then Exit;N:=KeyCode(Code);if(N<1)or(N>255)then Exit;E.Kind:=riKey;E.Value:=N;E.Down:=Data.Get('down',False);
   if E.Down or FKeys[N]then FSink.Send(E);FKeys[N]:=E.Down;
  end else if Kind='text'then begin
   E.Text:=UTF8Decode(Data.Get('text',''));if(Length(E.Text)<1)or(Length(E.Text)>512)or(Pos(#0,E.Text)>0)then Exit;
   E.Kind:=riText;FSink.Send(E);
  end else Exit;
  FExpires:=Clock+8000;Result:=True;
 finally FGuard.Release;end;
end;
end.
