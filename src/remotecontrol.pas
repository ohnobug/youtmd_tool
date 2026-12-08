unit RemoteControl;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}
interface
uses Classes,SysUtils,Types,Windows,SyncObjs,fpjson;
type
 TRemoteInputKind=(riMove,riButton,riWheel,riKey,riText);
 TRemoteInput=record Kind:TRemoteInputKind;X,Y,Value:Integer;Down:Boolean;Text:UnicodeString;end;
 TRemoteInputSink=class
 public procedure Send(const Input:TRemoteInput);virtual;abstract;end;
 TDesktopRemoteControl=class
 private
  FGuard:TCriticalSection;FSink:TRemoteInputSink;FBounds:TRect;
  FAllowed,FRunning,FPasteAllowed:Boolean;FOwner:string;FExpires:QWord;
  FKeys:array[0..255]of Boolean;FButtons:array[0..2]of Boolean;
  procedure ReleaseInputs;
  procedure Expire;
 protected function Clock:QWord;virtual;
 public
  constructor Create(Sink:TRemoteInputSink=nil);
  destructor Destroy;override;
  procedure Configure(const Bounds:TRect;Allowed:Boolean);
  procedure SetAllowed(Value:Boolean);
  procedure SetPasteAllowed(Value:Boolean);
  procedure SetRunning(Value:Boolean);
  function Claim(const ID:string):Boolean;
  procedure Release(const ID:string);
  function Accept(const ID:string;Data:TJSONObject):Boolean;
  function Status(const ID:string):string;
 end;
implementation
uses Math;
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
constructor TDesktopRemoteControl.Create(Sink:TRemoteInputSink);
begin
 inherited Create;FPasteAllowed:=False;FGuard:=TCriticalSection.Create;FSink:=Sink;
 if FSink=nil then {$ifdef OWC_SYNTHETIC_CAPTURE}FSink:=TNullInputSink.Create{$else}FSink:=TWindowsInputSink.Create{$endif};
end;
destructor TDesktopRemoteControl.Destroy;
begin SetRunning(False);FSink.Free;FGuard.Free;inherited;end;
function TDesktopRemoteControl.Clock:QWord;begin Result:=GetTickCount64;end;
procedure TDesktopRemoteControl.ReleaseInputs;
var I:Integer;E:TRemoteInput;
begin
 FillChar(E,SizeOf(E),0);E.Kind:=riKey;E.Down:=False;
 for I:=0 to 255 do if FKeys[I]then begin E.Value:=I;try FSink.Send(E);except end;FKeys[I]:=False;end;
 E.Kind:=riButton;for I:=0 to 2 do if FButtons[I]then begin E.Value:=I;try FSink.Send(E);except end;FButtons[I]:=False;end;
 FOwner:='';FExpires:=0;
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
begin FGuard.Acquire;try FPasteAllowed:=Value;finally FGuard.Release;end;end;
procedure TDesktopRemoteControl.SetRunning(Value:Boolean);
begin FGuard.Acquire;try FRunning:=Value;if not Value then ReleaseInputs;finally FGuard.Release;end;end;
function TDesktopRemoteControl.Claim(const ID:string):Boolean;
begin
 FGuard.Acquire;try Expire;Result:=FAllowed and FRunning and(ID<>'')and(Length(ID)<=64)and((FOwner='')or(FOwner=ID))and(FBounds.Right>FBounds.Left)and(FBounds.Bottom>FBounds.Top);
 if Result then begin FOwner:=ID;FExpires:=Clock+8000;end;finally FGuard.Release;end;
end;
procedure TDesktopRemoteControl.Release(const ID:string);
begin FGuard.Acquire;try if FOwner=ID then ReleaseInputs;finally FGuard.Release;end;end;
function TDesktopRemoteControl.Status(const ID:string):string;
var O:TJSONObject;
begin
 FGuard.Acquire;try Expire;O:=TJSONObject.Create;try
  O.Add('type','status');O.Add('allowed',FAllowed and FRunning);O.Add('pasteAllowed',FAllowed and FPasteAllowed and FRunning);O.Add('busy',FOwner<>'');O.Add('owned',(FOwner<>'')and(FOwner=ID));Result:=O.AsJSON;
 finally O.Free;end;finally FGuard.Release;end;
end;
function TDesktopRemoteControl.Accept(const ID:string;Data:TJSONObject):Boolean;
var E:TRemoteInput;Kind,Code:string;X,Y:Double;N:Integer;
begin
 Result:=False;if Data=nil then Exit;FGuard.Acquire;
 try
  Expire;if not FAllowed or not FRunning or(FOwner<>ID)or(ID='')then Exit;
  Kind:=Data.Get('type','');if Kind='heartbeat'then begin FExpires:=Clock+8000;Exit(True);end;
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
