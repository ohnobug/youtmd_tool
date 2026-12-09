unit NativeShare;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Windows,WinSock,SyncObjs,fpjson,V16Storage,NativeChat;
type
  TShareConfig=record Root,Address,AccessKey:string; Port:Integer; Upload,Enabled:Boolean; end;
  TNativeShare=class;
  TShareListener=class(TThread)
  private FOwner:TNativeShare;FGate:TEvent;
  protected procedure Execute; override;
  public constructor Create(AOwner:TNativeShare);
    destructor Destroy;override;
    procedure Activate;
  end;
  TShareClient=class(TThread)
  private FOwner:TNativeShare; FSocket:TSocket;
    procedure Serve;
    function Receive(Buffer:Pointer;Count:Integer;Deadline:QWord;Permit:QWord=0;CheckPermission:Boolean=False;
      ChatPermit:QWord=0;CheckChat:Boolean=False):Integer;
  protected procedure Execute; override;
  public constructor Create(AOwner:TNativeShare; S:TSocket);
  end;
  TNativeShare=class
  private
    FConfig:TShareConfig; FSocket:TSocket; FThread:TShareListener;
    FClients:TThreadList; FCSRF:string;
    FUploadGuard:TCriticalSection;
    FPermissionGuard:TCriticalSection;
    FChat:TNativeChat;
    FUploadGeneration:QWord;
    FChatEnabled:Boolean;FChatGeneration:QWord;
    FDesktopURL:string;FDesktopAvailable:Boolean;
    FStopping,FWinsock:Boolean; FError:string;
    procedure JournalUpload(const Path,Root:string;Add:Boolean);
    procedure RecoverUploads;
    procedure StopWorkers(KeepSocket:Boolean);
    procedure SaveConfig(const C:TShareConfig);
    procedure SaveConfigState(const C:TShareConfig;EnableChat:Boolean);
    procedure StartPrepared(const C:TShareConfig;Persist:Boolean);
    function BeginUpload(out Permit:QWord):Boolean;
    function UploadPermitValid(Permit:QWord):Boolean;
    function BeginChat(out Permit:QWord):Boolean;
    function ChatPermitValid(Permit:QWord):Boolean;
    function GetChatEnabled:Boolean;
    function DirectoryURL(const Relative,AccessKey:string):string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Start(const C:TShareConfig);
    procedure Stop;
    function Running:Boolean;
    function URL:string;
    procedure SetAccessURL(const Value:string);
    procedure Save;
    procedure Configure(const C:TShareConfig);
    procedure SetUploadAllowed(Value:Boolean);
    function UploadAllowed:Boolean;
    procedure SetChatEnabled(Value:Boolean);
    procedure SetDesktopLink(const Value:string;Available:Boolean);
    function DesktopLinkStatus:TJSONObject;
    property ChatEnabled:Boolean read GetChatEnabled;
    property Config:TShareConfig read FConfig;
    property ErrorText:string read FError;
  end;
function HTMLSafe(const S:string):string;
function URLSafe(const S:string):string;
function SafeSharePath(const Root,Relative:string; out Full:string):Boolean;
function DefaultShareRoot:string;
procedure ShareAddresses(List:TStrings);
// Stable private-LAN priority; the input may be an injected OS enumeration.
procedure OrderShareAddresses(List:TStrings);
function PreferredShareAddress(Addresses:TStrings):string;
function ShareAccessURL(const Address:string;Port:Integer;const AccessKey:string=''):string;
function ValidShareAccessKey(const Value:string):Boolean;
implementation
uses SharePage,ShareQREncoder,ToolsConfig,LiveAddressUtils;
function DefaultShareRoot:string;
begin Result:=IncludeTrailingPathDelimiter(ToolsRoot)+'share_data';end;
function ValidShareAccessKey(const Value:string):Boolean;
var C:Char;
begin
  Result:=False;
  if(Length(Value)>64)or(Value='.')or(Value='..')then Exit;
  for C in Value do if not(C in ['A'..'Z','a'..'z','0'..'9','-','_','.','~'])then Exit;
  Result:=True;
end;
procedure CheckShareAccessKey(const Value:string);
begin
  if not ValidShareAccessKey(Value)then raise EConvertError.Create(Tr('访问密钥请使用最多 64 位字母、数字或 - _ . ~，不能是 . 或 ..'));
end;
function FinalPath(h:THandle; Buffer:PWideChar; Size,Flags:DWORD):DWORD; stdcall; external 'kernel32.dll' name 'GetFinalPathNameByHandleW';
function NativeFileSize(h:THandle; out Size:Int64):BOOL; stdcall; external 'kernel32.dll' name 'GetFileSizeEx';
function NormalizeShareIPv4(const Value:string;out Address:string;out First,Second:Integer):Boolean;
var S,Part:string;I,J,N,Index:Integer;Octets:array[0..3]of Integer;
begin
  Result:=False;Address:='';First:=0;Second:=0;S:=Trim(Value);Part:='';Index:=0;
  for I:=1 to Length(S)+1 do begin
    if(I>Length(S))or(S[I]='.')then begin
      if(Index>3)or(Length(Part)<1)or(Length(Part)>3)or not TryStrToInt(Part,N)or(N>255)then Exit;
      Octets[Index]:=N;Inc(Index);Part:='';
    end else begin if not(S[I]in['0'..'9'])then Exit;Part:=Part+S[I];end;
  end;
  if(Index<>4)or(Octets[0]>=224)then Exit;
  if(Octets[0]=0)and((Octets[1]<>0)or(Octets[2]<>0)or(Octets[3]<>0))then Exit;
  First:=Octets[0];Second:=Octets[1];
  for J:=0 to 3 do begin if J>0 then Address:=Address+'.';Address:=Address+IntToStr(Octets[J]);end;
  Result:=True;
end;
function AddressPriority(const Address:string):Integer;
var Normalized:string;A,B:Integer;
begin
  if not NormalizeShareIPv4(Address,Normalized,A,B)then Exit(6);
  if(A=192)and(B=168)then Exit(0);
  if(A=172)and(B>=16)and(B<=31)then Exit(1);
  if A=10 then Exit(2);
  // Retain other assigned unicast IPv4 interfaces (including link-local) as
  // an OS-ordered fallback before wildcard and loopback choices.
  if A=0 then Exit(4);if A=127 then Exit(5);Result:=3;
end;
procedure OrderShareAddresses(List:TStrings);
var Valid:TStringList;I,Priority,A,B:Integer;Address:string;
begin
  Valid:=TStringList.Create;
  try
    for I:=0 to List.Count-1 do if NormalizeShareIPv4(List[I],Address,A,B)and(Valid.IndexOf(Address)<0)then Valid.Add(Address);
    if Valid.IndexOf('0.0.0.0')<0 then Valid.Add('0.0.0.0');
    if Valid.IndexOf('127.0.0.1')<0 then Valid.Add('127.0.0.1');
    List.BeginUpdate;
    try
      List.Clear;
      for Priority:=0 to 5 do for I:=0 to Valid.Count-1 do if AddressPriority(Valid[I])=Priority then List.Add(Valid[I]);
    finally List.EndUpdate;end;
  finally Valid.Free;end;
end;
function PreferredShareAddress(Addresses:TStrings):string;
var Ordered:TStringList;
begin
  Ordered:=TStringList.Create;
  try Ordered.Assign(Addresses);OrderShareAddresses(Ordered);Result:=Ordered[0];finally Ordered.Free;end;
end;
procedure ShareAddresses(List:TStrings);
type PPInAddr=^PInAddr;
var W:TWSAData;Name:array[0..255]of AnsiChar;Host:PHostEnt;A:PPInAddr;IP:string;
begin
  List.Clear;if WSAStartup($202,W)<>0 then begin OrderShareAddresses(List);Exit;end;
  try if gethostname(Name,SizeOf(Name)-1)=0 then begin Host:=gethostbyname(Name);if Host<>nil then begin A:=PPInAddr(Host^.h_addr_list);while A^<>nil do begin IP:=string(inet_ntoa(A^^));if(IP<>'127.0.0.1')and(List.IndexOf(IP)<0)then List.Add(IP);Inc(A);end;end;end;
  finally WSACleanup;end;OrderShareAddresses(List);
end;
function HTMLSafe(const S:string):string;
begin Result:=StringReplace(S,'&','&amp;',[rfReplaceAll]); Result:=StringReplace(Result,'<','&lt;',[rfReplaceAll]); Result:=StringReplace(Result,'>','&gt;',[rfReplaceAll]); Result:=StringReplace(Result,'"','&quot;',[rfReplaceAll]); Result:=StringReplace(Result,'''','&#39;',[rfReplaceAll]); end;
function URLSafe(const S:string):string;
var C:Char;
begin Result:=''; for C in S do if C in ['A'..'Z','a'..'z','0'..'9','-','_','.','~','/'] then Result:=Result+C else Result:=Result+'%'+IntToHex(Ord(C),2); end;
function DecodeURL(const S:string):string;
var I,N:Integer;
begin Result:=''; I:=1; while I<=Length(S) do begin if S[I]='%' then begin if (I+2>Length(S))or not TryStrToInt('$'+Copy(S,I+1,2),N) then raise Exception.Create('Bad URL'); Result:=Result+Chr(N); Inc(I,3); end else begin Result:=Result+S[I]; Inc(I); end; end; end;
function IsAttachmentQuery(const Query:string):Boolean;
begin Result:=Pos('&im=attachment&','&'+Query+'&')>0;end;
function IsServicesQuery(const Query:string):Boolean;
begin Result:=(Pos('&services=','&'+Query)>0)or(Pos('&services&','&'+Query+'&')>0);end;
function AttachmentNickname(const Query:string;out Nickname:UTF8String):Boolean;
var Parts:TStringList;I,P:Integer;Key,Value:string;HasIM,HasName:Boolean;
begin
  Nickname:='';Result:=False;HasIM:=False;HasName:=False;Parts:=TStringList.Create;
  try
    Parts.StrictDelimiter:=True;Parts.Delimiter:='&';Parts.QuoteChar:=#0;Parts.DelimitedText:=Query;
    for I:=0 to Parts.Count-1 do begin
      P:=Pos('=',Parts[I]);if P=0 then Exit;Key:=Copy(Parts[I],1,P-1);Value:=Copy(Parts[I],P+1,MaxInt);
      if Key='im'then begin if HasIM or(Value<>'attachment')then Exit;HasIM:=True;end
      else if Key='name'then begin if HasName then Exit;Nickname:=UTF8String(DecodeURL(StringReplace(Value,'+',' ',[rfReplaceAll])));HasName:=True;end
      else Exit;
    end;
    Result:=HasIM and HasName and ValidChatNickname(Nickname);
  finally Parts.Free;end;
end;
function SafeSharePath(const Root,Relative:string; out Full:string):Boolean;
var Part,Base,R:string; I:Integer; A:DWORD;
begin
  Result:=False; Full:='';
  if (Pos(#0,Relative)>0)or(Pos(':',Relative)>0)or(Pos('\',Relative)>0) then Exit;
  R:=StringReplace(Relative,'/','\',[rfReplaceAll]);
  Base:=IncludeTrailingPathDelimiter(ExpandFileName(Root));
  Full:=ExpandFileName(Base+R);
  if not SameText(Full,ExcludeTrailingPathDelimiter(Base)) and not SameText(Copy(Full,1,Length(Base)),Base) then Exit;
  // Reject every reparse component, including a chosen root containing a junction.
  Part:=''; for I:=1 to Length(Full) do begin Part:=Part+Full[I]; if (Full[I]='\')or(I=Length(Full)) then begin A:=GetFileAttributesW(PWideChar(UTF8Decode(Part))); if (A<>INVALID_FILE_ATTRIBUTES)and((A and FILE_ATTRIBUTE_REPARSE_POINT)<>0) then Exit; end; end;
  Result:=True;
end;
function SendAll(S:TSocket;const Data:RawByteString;Stopping:PBoolean=nil):Boolean;
var P,N:Integer;Ready:TFDSet;Timeout:TTimeVal;Deadline:QWord;
begin
  P:=1;Deadline:=GetTickCount64+5000;
  while P<=Length(Data)do begin
    if((Stopping<>nil)and Stopping^)or(GetTickCount64>=Deadline)then Exit(False);
    FD_ZERO(Ready);FD_SET(S,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;
    N:=select(0,nil,@Ready,nil,@Timeout);if N<0 then Exit(False);if N=0 then Continue;
    N:=WinSock.send(S,Data[P],Length(Data)-P+1,0);
    if N<=0 then begin if WSAGetLastError=WSAEWOULDBLOCK then Continue;Exit(False);end;
    Inc(P,N);Deadline:=GetTickCount64+5000;
  end;Result:=True;
end;
procedure Reply(S:TSocket;Code:Integer;const Body,Extra:string;Stopping:PBoolean=nil);
var Reason:string;Buf:array[0..4095]of Byte;N,Total:Integer;Deadline:QWord;Ready:TFDSet;Timeout:TTimeVal;
begin
  case Code of 200:Reason:='OK';201:Reason:='Created';400:Reason:='Bad Request';403:Reason:='Forbidden';404:Reason:='Not Found';405:Reason:='Method Not Allowed';408:Reason:='Request Timeout';409:Reason:='Conflict';413:Reason:='Content Too Large';503:Reason:='Service Unavailable';else Reason:='Server Error';end;
  if not SendAll(S,Format('HTTP/1.1 %d %s'#13#10,[Code,Reason])+'Connection: close'#13#10+'X-Content-Type-Options: nosniff'#13#10+'Referrer-Policy: no-referrer'#13#10+'Cache-Control: no-store'#13#10+Extra+'Content-Length: '+IntToStr(Length(Body))+#13#10#13#10+Body,Stopping)then Exit;
  // A response to a rejected PUT must reach the browser before closing an
  // unread request body; an immediate closesocket would reset the TCP stream.
  shutdown(S,1);Total:=0;Deadline:=GetTickCount64+1000;
  repeat
    if(Stopping<>nil)and Stopping^ then Break;
    FD_ZERO(Ready);FD_SET(S,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=200000;
    if select(0,@Ready,nil,nil,@Timeout)<=0 then Break;
    N:=recv(S,Buf[0],SizeOf(Buf),0);if N>0 then Inc(Total,N);
  until(N<=0)or(Total>=1024*1024)or(GetTickCount64>=Deadline);
end;
constructor TShareClient.Create(AOwner:TNativeShare; S:TSocket);
begin inherited Create(True); FreeOnTerminate:=False; FOwner:=AOwner; FSocket:=S; end;
procedure TShareClient.Execute;
begin try Serve; except on E:Exception do Reply(FSocket,400,'Invalid request','',@FOwner.FStopping); end; shutdown(FSocket,2); closesocket(FSocket); FSocket:=INVALID_SOCKET; end;
function TShareClient.Receive(Buffer:Pointer;Count:Integer;Deadline:QWord;Permit:QWord;CheckPermission:Boolean;ChatPermit:QWord;CheckChat:Boolean):Integer;
var Ready:TFDSet;Timeout:TTimeVal;N:Integer;Idle:QWord;
begin
  Idle:=GetTickCount64+5000;
  while not FOwner.FStopping do begin
    if CheckPermission and not FOwner.UploadPermitValid(Permit)then Exit(-2);
    if CheckChat and not FOwner.ChatPermitValid(ChatPermit)then Exit(-3);
    if(GetTickCount64>=Deadline)or(GetTickCount64>=Idle)then Exit(-1);
    FD_ZERO(Ready);FD_SET(FSocket,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;
    N:=select(0,@Ready,nil,nil,@Timeout);if N<0 then Exit(0);if N=0 then Continue;
    if FOwner.FStopping then Exit(0);
    if CheckPermission and not FOwner.UploadPermitValid(Permit)then Exit(-2);
    if CheckChat and not FOwner.ChatPermitValid(ChatPermit)then Exit(-3);
    N:=recv(FSocket,Buffer^,Count,0);if(N<0)and(WSAGetLastError=WSAEWOULDBLOCK)then Continue;
    Exit(N);
  end;Result:=0;
end;
procedure TShareClient.Serve;
var H,Tail,Line,Method,Target,Rel,Full,Body,Name,Temp,FinalRoot,RealFile,Query,MIME,Disposition,AccessKey,KeyPrefix:string; Headers:TStringList;
    Buf:array[0..65535]of Byte; P,N,I:Integer; Size,Left:Int64; F:THandle; SR:TSearchRec;
    Entries:TSharePageEntries;EntryCount,ChatOffset:Integer;InlinePreview,AttachmentUpload:Boolean;
    ChatBody,ChatResponse,ChatNickname:UTF8String;ChatSince:Int64;ContentType:string;
    Data:RawByteString; WB:array[0..32767]of WideChar; Written:DWORD;Deadline,Permit,ChatPermit:QWord;Timeout,UploadStatus:Integer;
  procedure Fail(Code:Integer); begin Reply(FSocket,Code,Tr('请求无法完成'),'Content-Type: text/plain; charset=utf-8'#13#10,@FOwner.FStopping); end;
begin
  H:='';ChatPermit:=0;Deadline:=GetTickCount64+3000;Timeout:=1000;setsockopt(FSocket,SOL_SOCKET,SO_RCVTIMEO,@Timeout,SizeOf(Timeout));
  // Read only headers here. No unauthenticated request body is allocated.
  repeat
    if GetTickCount64>=Deadline then begin Fail(408);Exit;end;
    N:=Receive(@Buf[0],1,Deadline);if N<=0 then begin if N<0 then Fail(408);Exit;end;H:=H+Chr(Buf[0]);
    if Length(H)>16384 then begin Fail(400); Exit; end;
  until Copy(H,Length(H)-3,4)=#13#10#13#10;
  Timeout:=5000;setsockopt(FSocket,SOL_SOCKET,SO_RCVTIMEO,@Timeout,SizeOf(Timeout));
  Headers:=TStringList.Create;
  try
    P:=Pos(#13#10,H); Line:=Copy(H,1,P-1); Delete(H,1,P+1);
    P:=Pos(' ',Line); Method:=Copy(Line,1,P-1); Delete(Line,1,P); P:=Pos(' ',Line); Target:=Copy(Line,1,P-1);
    Headers.NameValueSeparator:=':'; Headers.Text:=StringReplace(H,#13,'',[rfReplaceAll]);
    for I:=0 to Headers.Count-1 do begin P:=Pos(':',Headers[I]); if P>0 then Headers[I]:=LowerCase(Copy(Headers[I],1,P-1))+':'+Trim(Copy(Headers[I],P+1,MaxInt)); end;
    Query:='';InlinePreview:=False;if(Method='GET')or(Method='HEAD')or(Method='POST')or(Method='PUT')then begin P:=Pos('?',Target);if P>0 then begin Query:=Copy(Target,P+1,MaxInt);SetLength(Target,P-1);end;InlinePreview:=Query='preview=1';end;
    // Only origin-form paths are accepted. The share is rooted at '/', while
    // the selected directory and each opened file remain separately checked.
    if(Target='')or(Target[1]<>'/')or(Copy(Target,1,2)='//')or(Pos('#',Target)>0)then begin Fail(400);Exit;end;
    FOwner.FPermissionGuard.Acquire;
    try AccessKey:=FOwner.FConfig.AccessKey;finally FOwner.FPermissionGuard.Release;end;
    if AccessKey<>''then begin
      KeyPrefix:='/'+AccessKey;
      if Target=KeyPrefix then Target:='/'
      else if Copy(Target,1,Length(KeyPrefix)+1)=KeyPrefix+'/'then Delete(Target,1,Length(KeyPrefix))
      else begin Fail(404);Exit;end;
    end;
    if IsChatQuery(Query)then begin
      // Chat has one fixed service-root endpoint, never an arbitrary file path.
      if Target<>'/'then begin Fail(404);Exit;end;
      if not ChatQuery(Query,ChatSince)then begin Fail(400);Exit;end;
      if Method='GET'then begin
        ChatResponse:=FOwner.FChat.ReadSince(ChatSince,FOwner.UploadAllowed,FOwner.ChatEnabled);
        Reply(FSocket,200,ChatResponse,'Content-Type: application/json; charset=utf-8'#13#10,@FOwner.FStopping);Exit;
      end;
      if Method<>'POST'then begin Fail(405);Exit;end;
      // File upload permissions are separate from chat participation.
      if(Headers.Values['x-csrf-token']<>FOwner.FCSRF)or(Headers.Values['origin']<>'http://'+Headers.Values['host'])then begin Fail(403);Exit;end;
      if not FOwner.BeginChat(ChatPermit)then begin Fail(403);Exit;end;
      ContentType:=Headers.Values['content-type'];P:=Pos(';',ContentType);if P>0 then SetLength(ContentType,P-1);
      if(LowerCase(Trim(ContentType))<>'application/json')or(Headers.Values['transfer-encoding']<>'')then begin Fail(400);Exit;end;
      if not TryStrToInt64(Headers.Values['content-length'],Size)or(Size<=0)then begin Fail(400);Exit;end;
      if Size>ChatBodyLimit then begin Fail(413);Exit;end;
      SetLength(ChatBody,Size);ChatOffset:=1;Deadline:=GetTickCount64+10000;
      while ChatOffset<=Length(ChatBody)do begin
        N:=Receive(@ChatBody[ChatOffset],Length(ChatBody)-ChatOffset+1,Deadline,0,False,ChatPermit,True);
        if N<=0 then begin if N=-3 then Fail(403)else if N<0 then Fail(408);Exit;end;Inc(ChatOffset,N);
      end;
      UploadStatus:=0;FOwner.FPermissionGuard.Acquire;
      try
        if not FOwner.FChatEnabled or(ChatPermit<>FOwner.FChatGeneration)then UploadStatus:=403
        else if not FOwner.FChat.PostJSON(ChatBody,ChatResponse)then UploadStatus:=400;
      finally FOwner.FPermissionGuard.Release;end;
      if UploadStatus<>0 then begin Fail(UploadStatus);Exit;end;
      Reply(FSocket,201,ChatResponse,'Content-Type: application/json; charset=utf-8'#13#10,@FOwner.FStopping);Exit;
    end;
    AttachmentUpload:=IsAttachmentQuery(Query);
    if AttachmentUpload and(Method<>'PUT')then begin Fail(405);Exit;end;
    Rel:=DecodeURL(Copy(Target,2,MaxInt));
    if not SafeSharePath(FOwner.FConfig.Root,Rel,Full) then begin Fail(403); Exit; end;
    // A metadata query belongs to a real, already authenticated directory.
    // Files with this query retain their ordinary download/HEAD semantics.
    if DirectoryExists(Full)and IsServicesQuery(Query)then begin
      if Query<>'services=1'then begin Fail(400);Exit;end;
      if Method<>'GET'then begin Fail(405);Exit;end;
      with FOwner.DesktopLinkStatus do try ChatResponse:=AsJSON;finally Free;end;
      Reply(FSocket,200,ChatResponse,'Content-Type: application/json; charset=utf-8'#13#10+'Cache-Control: no-store'#13#10,@FOwner.FStopping);Exit;
    end;
    if Pos('&im=qrcode&','&'+Query+'&')>0 then begin
      if Query<>'im=qrcode'then begin Fail(400);Exit;end;
      if Method<>'GET'then begin Fail(405);Exit;end;
      if not DirectoryExists(Full)then begin Fail(404);Exit;end;
      try ChatResponse:=ShareQRCodeSVG(FOwner.DirectoryURL(Rel,AccessKey));
      except on Exception do begin Fail(500);Exit;end;end;
      Reply(FSocket,200,ChatResponse,'Content-Type: image/svg+xml; charset=utf-8'#13#10+
        'Content-Security-Policy: default-src ''none''; sandbox'#13#10,@FOwner.FStopping);Exit;
    end;
    if (Method='PUT') then
    begin
      if(Headers.Values['x-csrf-token']<>FOwner.FCSRF)or(Headers.Values['origin']<>'http://'+Headers.Values['host'])or not FOwner.BeginUpload(Permit)then begin Fail(403); Exit; end;
      if AttachmentUpload then begin
        if not FOwner.BeginChat(ChatPermit)then begin Fail(403);Exit;end;
        if not AttachmentNickname(Query,ChatNickname)then begin Fail(400);Exit;end;
      end else if Query<>''then begin Fail(400);Exit;end;
      Name:=ExtractFileName(Full);
      if (Name='')or(Name[1]='.')or(Pos('/',Rel)>0)or(Pos('..',Name)>0)or(Pos('?',Name)>0)or(Pos('*',Name)>0)or(Pos('|',Name)>0)or(Pos('"',Name)>0)or(Pos('<',Name)>0)or(Pos('>',Name)>0)or(Name[Length(Name)] in [' ','.']) then begin Fail(400); Exit; end;
      if AttachmentUpload and not ValidChatFileName(UTF8String(Name))then begin Fail(400);Exit;end;
      if not TryStrToInt64(Headers.Values['content-length'],Size)or(Size<0)then begin Fail(400);Exit;end;
      if Headers.Values['transfer-encoding']<>'' then begin Fail(400); Exit; end;
      if FileExists(Full)or DirectoryExists(Full) then begin Fail(409); Exit; end;
      Temp:=IncludeTrailingPathDelimiter(FOwner.FConfig.Root)+'.upload-'+RandomSecret+'.part';
      FOwner.JournalUpload(Temp,FOwner.FConfig.Root,True);
      F:=CreateFileW(PWideChar(UTF8Decode(Temp)),GENERIC_WRITE,0,nil,CREATE_NEW,FILE_ATTRIBUTE_TEMPORARY,0);
      if F=INVALID_HANDLE_VALUE then begin FOwner.JournalUpload(Temp,FOwner.FConfig.Root,False);Fail(500); Exit; end;
      try
        // Stream fixed-size chunks to disk. Receive still enforces idle and
        // permission checks; a progressing large transfer has no total timer.
        Left:=Size;Deadline:=High(QWord);
        while Left>0 do begin
          if GetTickCount64>=Deadline then begin Fail(408);Exit;end;
          N:=SizeOf(Buf);if Left<N then N:=Left;N:=Receive(@Buf[0],N,Deadline,Permit,True,ChatPermit,AttachmentUpload);
          if N<=0 then begin if(N=-2)or(N=-3)then Fail(403)else if N<0 then Fail(408);Exit;end;
          UploadStatus:=0;FOwner.FPermissionGuard.Acquire;
          try
            if not FOwner.FConfig.Upload or(Permit<>FOwner.FUploadGeneration)then UploadStatus:=403
            else if AttachmentUpload and(not FOwner.FChatEnabled or(ChatPermit<>FOwner.FChatGeneration))then UploadStatus:=403
            else if not WriteFile(F,Buf[0],N,Written,nil)or(Written<>DWORD(N))then UploadStatus:=500;
          finally FOwner.FPermissionGuard.Release;end;
          if UploadStatus<>0 then begin Fail(UploadStatus);Exit;end;Dec(Left,N);
        end;
        if not FlushFileBuffers(F)then begin Fail(500);Exit;end;
        CloseHandle(F); F:=INVALID_HANDLE_VALUE;
        // MoveFile refuses to overwrite a concurrent upload's completed file.
        UploadStatus:=0;FOwner.FPermissionGuard.Acquire;
        try
          // Revocation and the atomic final rename share one lock: once the
          // host switches uploads off, no old permit can publish a file, even
          // if uploads are enabled again before that request resumes.
          if not FOwner.FConfig.Upload or(Permit<>FOwner.FUploadGeneration)then UploadStatus:=403
          else if AttachmentUpload and(not FOwner.FChatEnabled or(ChatPermit<>FOwner.FChatGeneration))then UploadStatus:=403
          else if not SafeSharePath(FOwner.FConfig.Root,Rel,Full)or not MoveFileW(PWideChar(UTF8Decode(Temp)),PWideChar(UTF8Decode(Full)))then UploadStatus:=409
          else if AttachmentUpload and not FOwner.FChat.PostAttachment(ChatNickname,UTF8String(Name),Size,ChatResponse)then UploadStatus:=500;
        finally FOwner.FPermissionGuard.Release;end;
        if UploadStatus<>0 then begin Fail(UploadStatus);Exit;end;
        if AttachmentUpload then begin
          Reply(FSocket,201,ChatResponse,'Content-Type: application/json; charset=utf-8'#13#10,@FOwner.FStopping);
        end else Reply(FSocket,201,Tr('已上传'),'Content-Type: text/plain; charset=utf-8'#13#10,@FOwner.FStopping);
      finally if F<>INVALID_HANDLE_VALUE then CloseHandle(F); DeleteFileW(PWideChar(UTF8Decode(Temp)));FOwner.JournalUpload(Temp,FOwner.FConfig.Root,False);end;
      Exit;
    end;
    if (Method<>'GET')and(Method<>'HEAD') then begin Fail(405); Exit; end;
    if DirectoryExists(Full) then
    begin
      if InlinePreview then begin Fail(403);Exit;end;
      SetLength(Entries,0);EntryCount:=0;
      if FindFirst(IncludeTrailingPathDelimiter(Full)+'*',faAnyFile,SR)=0 then
      try repeat if(SR.Name='')or(SR.Name[1]='.')then Continue;
        Tail:=Rel;if(Tail<>'')and(Tail[Length(Tail)]<>'/')then Tail:=Tail+'/';
        if not SafeSharePath(FOwner.FConfig.Root,Tail+SR.Name,Temp)then Continue;
        SetLength(Entries,EntryCount+1);Entries[EntryCount].Name:=SR.Name;Entries[EntryCount].RelativePath:=Tail+SR.Name;
        Entries[EntryCount].Size:=SR.Size;Entries[EntryCount].Directory:=(SR.Attr and faDirectory)<>0;
        Entries[EntryCount].Modified:=0;try Entries[EntryCount].Modified:=FileDateToDateTime(SR.Time);except on Exception do ;end;
        Inc(EntryCount);
      until FindNext(SR)<>0;finally SysUtils.FindClose(SR);end;
      Body:=RenderSharePage(AccessKey,Rel,FOwner.FCSRF,Entries,FOwner.UploadAllowed,FOwner.ChatEnabled);
      Reply(FSocket,200,Body,'Content-Type: text/html; charset=utf-8'#13#10+'Content-Security-Policy: default-src ''none''; script-src ''unsafe-inline''; style-src ''unsafe-inline''; img-src ''self''; connect-src ''self'''#13#10,@FOwner.FStopping); Exit;
    end;
    F:=CreateFileW(PWideChar(UTF8Decode(Full)),GENERIC_READ,FILE_SHARE_READ,nil,OPEN_EXISTING,$00200000 or FILE_FLAG_SEQUENTIAL_SCAN,0);
    if F=INVALID_HANDLE_VALUE then begin Fail(404); Exit; end;
    try
      // Validate the opened handle against the canonical root, closing TOCTOU escapes.
      P:=FinalPath(F,@WB[0],Length(WB),0); if(P=0)or(P>=Length(WB))then begin Fail(403); Exit; end; RealFile:=UTF8Encode(WideString(PWideChar(@WB[0])));
      FinalRoot:='\\?\'+IncludeTrailingPathDelimiter(ExpandFileName(FOwner.FConfig.Root));
      if Copy(FinalRoot,5,2)='\\' then FinalRoot:='\\?\UNC\'+Copy(FinalRoot,7,MaxInt);
      if not SameText(Copy(RealFile,1,Length(FinalRoot)),FinalRoot) then begin Fail(403); Exit; end;
      if not NativeFileSize(F,Size) then begin Fail(500); Exit; end;
      MIME:='application/octet-stream';Disposition:='attachment';
      if InlinePreview then begin MIME:=ShareImageMIME(Full);if MIME=''then begin Fail(403);Exit;end;Disposition:='inline';end;
      SendAll(FSocket,'HTTP/1.1 200 OK'#13#10+'Connection: close'#13#10+'Content-Type: '+MIME+#13#10+'X-Content-Type-Options: nosniff'#13#10+'Referrer-Policy: no-referrer'#13#10+'Content-Disposition: '+Disposition+'; filename*=UTF-8'''''+URLSafe(ExtractFileName(Full))+#13#10+'Content-Length: '+IntToStr(Size)+#13#10#13#10,@FOwner.FStopping);
      if Method='HEAD' then Exit;
      while not FOwner.FStopping and ReadFile(F,Buf[0],SizeOf(Buf),Written,nil)and(Written>0)do begin SetString(Data,PAnsiChar(@Buf[0]),Written);if not SendAll(FSocket,Data,@FOwner.FStopping)then Break;end;
    finally CloseHandle(F); end;
  finally Headers.Free; end;
end;
constructor TShareListener.Create(AOwner:TNativeShare);
begin
  inherited Create(True);FreeOnTerminate:=False;FOwner:=AOwner;
  FGate:=TEvent.Create(nil,True,False,'');Start;
end;
destructor TShareListener.Destroy;
begin Terminate;if FGate<>nil then FGate.SetEvent;inherited Destroy;FGate.Free;end;
procedure TShareListener.Activate;
begin FGate.SetEvent;end;
procedure TShareListener.Execute;
var S:TSocket; C:TShareClient; L:TList; I,Blocking:Integer;Reads:TFDSet;Timeout:TTimeVal;
begin
  if FGate=nil then Exit;
  while not Terminated do if FGate.WaitFor(100)=wrSignaled then Break;
  while not Terminated do begin
    FD_ZERO(Reads);FD_SET(FOwner.FSocket,Reads);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;
    if select(0,@Reads,nil,nil,@Timeout)<=0 then Continue;
    if Terminated then Break;
    S:=accept(FOwner.FSocket,nil,nil);if S=INVALID_SOCKET then Continue;
    Blocking:=1;ioctlsocket(S,LongInt(FIONBIO),Blocking);
    I:=5000; setsockopt(S,SOL_SOCKET,SO_RCVTIMEO,@I,SizeOf(I)); setsockopt(S,SOL_SOCKET,SO_SNDTIMEO,@I,SizeOf(I));
    L:=FOwner.FClients.LockList;
    try
      for I:=L.Count-1 downto 0 do if TShareClient(L[I]).Finished then begin TObject(L[I]).Free; L.Delete(I); end;
      if L.Count>=8 then begin Reply(S,503,Tr('共享繁忙，请稍后重试'),'Content-Type: text/plain; charset=utf-8'#13#10,@FOwner.FStopping);closesocket(S);end else begin C:=TShareClient.Create(FOwner,S); L.Add(C); C.Start; end;
    finally FOwner.FClients.UnlockList; end;
  end;
end;
constructor TNativeShare.Create;
var O:TJSONObject;Addresses:TStringList;
begin
  inherited; FSocket:=INVALID_SOCKET; FClients:=TThreadList.Create;FUploadGuard:=TCriticalSection.Create;FPermissionGuard:=TCriticalSection.Create;FChat:=TNativeChat.Create;
  try RecoverUploads;except on E:Exception do FError:=Tr('无法恢复上传记录：')+E.Message;end;
  O:=LoadState('share'); try
    FConfig.Root:=ReadPortablePath(O.Get('root',''));
    if Trim(FConfig.Root)=''then FConfig.Root:=DefaultShareRoot;
    if O.Find('address')<>nil then FConfig.Address:=O.Get('address','0.0.0.0')
    else begin
      Addresses:=TStringList.Create;
      try ShareAddresses(Addresses);FConfig.Address:=PreferredShareAddress(Addresses);finally Addresses.Free;end;
    end;
    FConfig.Port:=O.Get('port',8080);FConfig.Upload:=O.Get('upload',False);FConfig.Enabled:=O.Get('enabled',False);
    FConfig.AccessKey:=O.Get('accessKey','');CheckShareAccessKey(FConfig.AccessKey);
    FChatEnabled:=O.Get('chatEnabled',True);
  finally O.Free;end;
  if FConfig.Enabled then try Start(FConfig); except on E:Exception do FError:=E.Message; end;
end;
destructor TNativeShare.Destroy;
begin Stop; FClients.Free;FUploadGuard.Free;FPermissionGuard.Free;FChat.Free;inherited; end;
procedure TNativeShare.JournalUpload(const Path,Root:string;Add:Boolean);
var O:TJSONObject;D:TJSONData;A:TJSONArray;I:Integer;
begin
  FUploadGuard.Acquire;
  try O:=LoadState('share-uploads');try D:=O.Find('files');if not(D is TJSONArray)then begin O.Delete('files');A:=TJSONArray.Create;O.Add('files',A);end else A:=TJSONArray(D);
    for I:=A.Count-1 downto 0 do if (A[I]is TJSONObject)and SameText(ReadPortablePath(A.Objects[I].Get('path','')),Path)then A.Delete(I);
    if Add then A.Add(TJSONObject.Create(['path',SavePortablePath(Path),'root',SavePortablePath(Root)]));SaveState('share-uploads',O);
  finally O.Free;end;finally FUploadGuard.Release;end;
end;
procedure TNativeShare.RecoverUploads;
var O:TJSONObject;D:TJSONData;A,Remaining:TJSONArray;I,J:Integer;Path,Root,Name,Full:string;Valid:Boolean;
begin
  O:=LoadState('share-uploads');try D:=O.Find('files');if D is TJSONArray then begin A:=TJSONArray(D);Remaining:=TJSONArray.Create;
    for I:=0 to A.Count-1 do begin
      if not(A[I]is TJSONObject)then Continue;
      Path:=ReadPortablePath(A.Objects[I].Get('path',''));Root:=ReadPortablePath(A.Objects[I].Get('root',''));Name:=ExtractFileName(Path);Valid:=(Length(Name)=45)and(Copy(Name,1,8)='.upload-')and(Copy(Name,41,5)='.part');
      if Valid then for J:=9 to 40 do if not(Name[J]in['0'..'9','a'..'f'])then Valid:=False;
      if Valid and SafeSharePath(Root,Name,Full)and SameText(Full,Path)then
        if not DeleteFileW(PWideChar(UTF8Decode(Path)))and FileExists(Path)then Remaining.Add(A[I].Clone);
    end;O.Delete('files');O.Add('files',Remaining);SaveState('share-uploads',O);
  end;finally O.Free;end;
end;
procedure TNativeShare.Save;
begin SaveConfig(FConfig);end;
procedure TNativeShare.SetDesktopLink(const Value:string;Available:Boolean);
var Next:string;
begin
  Next:=Trim(Value);Available:=Available and(LiveURLAddress(Next)<>'');if not Available then Next:='';
  FPermissionGuard.Acquire;
  try FDesktopURL:=Next;FDesktopAvailable:=Available;finally FPermissionGuard.Release;end;
end;
function TNativeShare.DesktopLinkStatus:TJSONObject;
var Available:Boolean;Link:string;
begin
 FPermissionGuard.Acquire;
 try
  Available:=FDesktopAvailable and Running and not FStopping;Link:='';if Available then Link:=FDesktopURL;
  Result:=TJSONObject.Create(['desktopAvailable',Available,'desktopURL',Link]);
 finally FPermissionGuard.Release;end;
end;
procedure TNativeShare.SaveConfig(const C:TShareConfig);
begin
  FPermissionGuard.Acquire;
  try SaveConfigState(C,FChatEnabled);finally FPermissionGuard.Release;end;
end;
procedure TNativeShare.SaveConfigState(const C:TShareConfig;EnableChat:Boolean);
var O:TJSONObject;
begin O:=TJSONObject.Create; try O.Add('root',SavePortablePath(C.Root));O.Add('address',C.Address);O.Add('accessKey',C.AccessKey);O.Add('port',C.Port);O.Add('upload',C.Upload);O.Add('enabled',C.Enabled);O.Add('chatEnabled',EnableChat);SaveState('share',O);finally O.Free;end;end;
function TNativeShare.GetChatEnabled:Boolean;
begin FPermissionGuard.Acquire;try Result:=FChatEnabled;finally FPermissionGuard.Release;end;end;
function TNativeShare.BeginChat(out Permit:QWord):Boolean;
begin FPermissionGuard.Acquire;try Permit:=FChatGeneration;Result:=FChatEnabled;finally FPermissionGuard.Release;end;end;
function TNativeShare.ChatPermitValid(Permit:QWord):Boolean;
begin FPermissionGuard.Acquire;try Result:=FChatEnabled and(Permit=FChatGeneration);finally FPermissionGuard.Release;end;end;
procedure TNativeShare.SetChatEnabled(Value:Boolean);
begin
  FPermissionGuard.Acquire;
  try
    if FChatEnabled=Value then Exit;
    SaveConfigState(FConfig,Value);
    FChatEnabled:=Value;Inc(FChatGeneration);
  finally FPermissionGuard.Release;end;
end;
procedure TNativeShare.Configure(const C:TShareConfig);
var Candidate:TShareConfig;
begin
  CheckShareAccessKey(C.AccessKey);
  Candidate:=C;if Trim(Candidate.Root)=''then Candidate.Root:=DefaultShareRoot;
  if Running then begin
    if SameText(ExpandFileName(Trim(Candidate.Root)),FConfig.Root)and(Trim(C.Address)=FConfig.Address)and(C.Port=FConfig.Port)then begin
      FPermissionGuard.Acquire;
      try
        Candidate:=FConfig;Candidate.Upload:=C.Upload;Candidate.AccessKey:=C.AccessKey;Candidate.Enabled:=True;
        if(Candidate.Upload=FConfig.Upload)and(Candidate.AccessKey=FConfig.AccessKey)then Exit;
        SaveConfigState(Candidate,FChatEnabled);
        if Candidate.Upload<>FConfig.Upload then Inc(FUploadGeneration);
        FConfig:=Candidate;
      finally FPermissionGuard.Release;end;
    end
    else Start(Candidate);
  end else begin Candidate.Enabled:=False;SaveConfig(Candidate);FConfig:=Candidate;end;
end;
function TNativeShare.UploadAllowed:Boolean;
begin FPermissionGuard.Acquire;try Result:=FConfig.Upload;finally FPermissionGuard.Release;end;end;
function TNativeShare.BeginUpload(out Permit:QWord):Boolean;
begin FPermissionGuard.Acquire;try Permit:=FUploadGeneration;Result:=FConfig.Upload;finally FPermissionGuard.Release;end;end;
function TNativeShare.UploadPermitValid(Permit:QWord):Boolean;
begin FPermissionGuard.Acquire;try Result:=FConfig.Upload and(Permit=FUploadGeneration);finally FPermissionGuard.Release;end;end;
procedure TNativeShare.SetUploadAllowed(Value:Boolean);
var Candidate:TShareConfig;
begin
  FPermissionGuard.Acquire;
  try
    if FConfig.Upload=Value then Exit;
    Candidate:=FConfig;Candidate.Upload:=Value;Candidate.Enabled:=Running;
    SaveConfig(Candidate); // Failed persistence leaves the old permission intact.
    FConfig.Upload:=Value;FConfig.Enabled:=Candidate.Enabled;Inc(FUploadGeneration);
  finally FPermissionGuard.Release;end;
end;
procedure TNativeShare.Start(const C:TShareConfig);
begin StartPrepared(C,True);end;
function OpenShareSocket(const C:TShareConfig):TSocket;
var A:TSockAddrIn;One:Integer;
begin
  Result:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);if Result=INVALID_SOCKET then raise Exception.Create(Tr('无法创建监听套接字'));
  try
    FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_port:=htons(C.Port);A.sin_addr.S_addr:=inet_addr(PChar(C.Address));
    One:=1;if setsockopt(Result,SOL_SOCKET,LongInt(not SO_REUSEADDR),@One,SizeOf(One))<>0 then raise Exception.Create(Tr('无法设置独占监听'));
    if(bind(Result,A,SizeOf(A))<>0)or(listen(Result,8)<>0)then raise Exception.Create(Tr('端口已占用或监听失败'));
    One:=1;if ioctlsocket(Result,LongInt(FIONBIO),One)<>0 then raise Exception.Create(Tr('无法配置监听套接字'));
  except closesocket(Result);raise;end;
end;
procedure TNativeShare.StartPrepared(const C:TShareConfig;Persist:Boolean);
var W:TWSAData;P,NewCSRF:string;I,V:Integer;
    Candidate,Previous,Probe:TShareConfig;NewSocket:TSocket;NewThread:TShareListener;
    ReuseSocket,NewWinsock,Overlap:Boolean;Parts:TStringList;Failure:string;
begin
  // Prepare every fallible operation while the existing listener and clients
  // still see their original immutable configuration. Reuse our own bound
  // socket for same-endpoint edits instead of preflighting against ourselves.
  Candidate:=C;CheckShareAccessKey(Candidate.AccessKey);if Trim(Candidate.Root)=''then Candidate.Root:=DefaultShareRoot;
  Candidate.Root:=ExpandFileName(Trim(Candidate.Root));
  if not SafeSharePath(Candidate.Root,'',P)then raise Exception.Create(Tr('请选择普通文件夹，不能包含目录链接'));
  if not DirectoryExists(Candidate.Root)and not SameText(Candidate.Root,DefaultShareRoot)then raise Exception.Create(Tr('请选择普通文件夹，不能包含目录链接'));
  if(Candidate.Port<1024)or(Candidate.Port>65535)then raise Exception.Create(Tr('端口范围 1024–65535'));
  Parts:=TStringList.Create;
  try
    Parts.StrictDelimiter:=True;Parts.Delimiter:='.';Parts.DelimitedText:=Trim(Candidate.Address);
    if Parts.Count<>4 then raise Exception.Create(Tr('监听地址应为本机 IPv4 地址'));
    Candidate.Address:='';
    for I:=0 to 3 do begin
      if not TryStrToInt(Parts[I],V)or(V<0)or(V>255)then raise Exception.Create(Tr('监听地址应为本机 IPv4 地址'));
      if I>0 then Candidate.Address:=Candidate.Address+'.';Candidate.Address:=Candidate.Address+IntToStr(V);
    end;
  finally Parts.Free;end;
  if Candidate.Address='255.255.255.255'then raise Exception.Create(Tr('监听地址应为本机 IPv4 地址'));
  if not DirectoryExists(Candidate.Root)then begin
    // Only the default single leaf is created, after validating an explicit
    // Start request. Settings construction must never create user folders.
    if not DirectoryExists(ToolsRoot)or not SafeSharePath(ToolsRoot,'',P)then raise Exception.Create(Tr('请选择普通文件夹，不能包含目录链接'));
    if not CreateDirectoryW(PWideChar(UTF8Decode(Candidate.Root)),nil)and not DirectoryExists(Candidate.Root)then RaiseLastOSError;
    if not SafeSharePath(Candidate.Root,'',P)then raise Exception.Create(Tr('请选择普通文件夹，不能包含目录链接'));
  end;
  Candidate.Enabled:=True;NewSocket:=INVALID_SOCKET;NewThread:=nil;NewWinsock:=False;
  ReuseSocket:=Running and(FConfig.Port=Candidate.Port)and(FConfig.Address=Candidate.Address);
  Overlap:=Running and(FConfig.Port=Candidate.Port)and not ReuseSocket and((FConfig.Address='0.0.0.0')or(Candidate.Address='0.0.0.0'));
  if Overlap then begin
    // Exclusive wildcard and specific-IP listeners cannot coexist. Validate
    // the interface on an ephemeral port first, then restore the old listener
    // if the real bind or persisted candidate fails.
    if WSAStartup($202,W)<>0 then raise Exception.Create(Tr('网络初始化失败'));
    try Probe:=Candidate;Probe.Port:=0;NewSocket:=OpenShareSocket(Probe);closesocket(NewSocket);NewSocket:=INVALID_SOCKET;finally WSACleanup;end;
    Previous:=FConfig;Stop;
    try StartPrepared(Candidate,Persist);
    except on E:Exception do begin
      Failure:=E.Message;
      try StartPrepared(Previous,False);
      except on RestoreError:Exception do begin FError:=Failure+Tr('；原共享恢复失败：')+RestoreError.Message;raise Exception.Create(FError);end;end;
      raise Exception.Create(Failure+Tr('（原共享已恢复）'));
    end;end;
    Exit;
  end;
  NewCSRF:=RandomSecret;
  try
    if not ReuseSocket then begin
      if WSAStartup($202,W)<>0 then raise Exception.Create(Tr('网络初始化失败'));NewWinsock:=True;
      NewSocket:=OpenShareSocket(Candidate);
    end;
    NewThread:=TShareListener.Create(Self); // Already running, waiting at its gate.
    if Persist then SaveConfig(Candidate); // Failure leaves the old state intact.
    StopWorkers(ReuseSocket);
    if not ReuseSocket then begin FSocket:=NewSocket;NewSocket:=INVALID_SOCKET;FWinsock:=True;NewWinsock:=False;end;
    FPermissionGuard.Acquire;
    try FConfig:=Candidate;FCSRF:=NewCSRF;FStopping:=False;FError:='';
    finally FPermissionGuard.Release;end;
    FThread:=NewThread;NewThread:=nil;FThread.Activate;
  finally
    NewThread.Free;if NewSocket<>INVALID_SOCKET then closesocket(NewSocket);if NewWinsock then WSACleanup;
  end;
end;
procedure TNativeShare.Stop;
begin StopWorkers(False);end;
procedure TNativeShare.StopWorkers(KeepSocket:Boolean);
var L:TList; I:Integer;
begin
  FStopping:=True;
  if FThread<>nil then FThread.Terminate;
  if not KeepSocket and(FSocket<>INVALID_SOCKET)then begin shutdown(FSocket,2);closesocket(FSocket);FSocket:=INVALID_SOCKET;end;
  if FThread<>nil then begin FThread.WaitFor;FreeAndNil(FThread);end;
  L:=FClients.LockList;
  try
    for I:=0 to L.Count-1 do if TShareClient(L[I]).FSocket<>INVALID_SOCKET then shutdown(TShareClient(L[I]).FSocket,2);
    for I:=0 to L.Count-1 do begin TShareClient(L[I]).WaitFor;TObject(L[I]).Free;end;L.Clear;
  finally FClients.UnlockList;end;
  FChat.Reset;
  if not KeepSocket and FWinsock then begin WSACleanup;FWinsock:=False;end;
end;
function TNativeShare.Running:Boolean;
begin Result:=(FThread<>nil)and not FThread.Finished;end;
function ShareAccessURL(const Address:string;Port:Integer;const AccessKey:string):string;
var A:string;L:TStringList;
begin
  CheckShareAccessKey(AccessKey);
  A:=Address;if SameText(A,'localhost')then A:='127.0.0.1';
  if A='0.0.0.0' then begin
    L:=TStringList.Create;
    try
      ShareAddresses(L);A:=PreferredShareAddress(L);if A='0.0.0.0'then A:='127.0.0.1';
    finally L.Free;end;
  end;
  Result:=Format('http://%s:%d/',[A,Port]);
  if AccessKey<>''then Result:=Result+AccessKey+'/';
end;
function TNativeShare.URL:string;
var Address,AccessKey:string;Port:Integer;
begin
  FPermissionGuard.Acquire;try Address:=FConfig.Address;Port:=FConfig.Port;AccessKey:=FConfig.AccessKey;finally FPermissionGuard.Release;end;
  Result:=ShareAccessURL(Address,Port,AccessKey);
end;
procedure TNativeShare.SetAccessURL(const Value:string);
var Text,Authority,Host,PortText,Normalized,Part,AccessKey:string;P,I,N,Port:Integer;Candidate:TShareConfig;Local,Parts:TStringList;
begin
  Text:=Trim(Value);
  for I:=1 to Length(Text)do if(Ord(Text[I])<=32)or(Ord(Text[I])>=127)then raise EConvertError.Create(Tr('共享地址须为本机 HTTP 根地址'));
  if not SameText(Copy(Text,1,7),'http://')then raise EConvertError.Create(Tr('共享地址仅支持 http://'));
  Authority:=Copy(Text,8,MaxInt);P:=Pos('/',Authority);AccessKey:='';
  if P>0 then begin
    AccessKey:=Copy(Authority,P+1,MaxInt);
    if AccessKey='/'then raise EConvertError.Create(Tr('访问地址只能包含一个密钥路径'));
    if(AccessKey<>'')and(AccessKey[Length(AccessKey)]='/')then SetLength(AccessKey,Length(AccessKey)-1);
    CheckShareAccessKey(AccessKey);
    SetLength(Authority,P-1);
  end;
  if(Authority='')or(Pos('@',Authority)>0)or(Pos('?',Authority)>0)or(Pos('#',Authority)>0)or(Pos('\',Authority)>0)or(Pos('%',Authority)>0)then
    raise EConvertError.Create(Tr('共享地址须为本机 IP 和端口'));
  P:=Pos(':',Authority);if(P=0)or(Pos(':',Copy(Authority,P+1,MaxInt))>0)then raise EConvertError.Create(Tr('请输入共享端口'));
  Host:=Copy(Authority,1,P-1);PortText:=Copy(Authority,P+1,MaxInt);
  for I:=1 to Length(PortText)do if not(PortText[I]in['0'..'9'])then raise EConvertError.Create(Tr('共享端口范围 1024–65535'));
  if not TryStrToInt(PortText,Port)or(Port<1024)or(Port>65535)then raise EConvertError.Create(Tr('共享端口范围 1024–65535'));
  if SameText(Host,'localhost')then Host:='127.0.0.1';
  Parts:=TStringList.Create;Local:=TStringList.Create;
  try
    Parts.StrictDelimiter:=True;Parts.Delimiter:='.';Parts.QuoteChar:=#0;Parts.DelimitedText:=Host;
    if Parts.Count<>4 then raise EConvertError.Create(Tr('只能使用本机 IPv4 地址或 localhost'));
    Normalized:='';
    for I:=0 to 3 do begin
      Part:=Parts[I];if Part=''then raise EConvertError.Create(Tr('本机 IPv4 地址无效'));
      for P:=1 to Length(Part)do if not(Part[P]in['0'..'9'])then raise EConvertError.Create(Tr('本机 IPv4 地址无效'));
      if not TryStrToInt(Part,N)or(N>255)then raise EConvertError.Create(Tr('本机 IPv4 地址无效'));
      if I>0 then Normalized:=Normalized+'.';Normalized:=Normalized+IntToStr(N);
    end;
    ShareAddresses(Local);if Local.IndexOf(Normalized)<0 then raise EConvertError.Create(Tr('只能监听本机的 IP 地址'));
  finally Parts.Free;Local.Free;end;
  FPermissionGuard.Acquire;
  try
    Candidate:=FConfig;
    // Editing the advertised wildcard IP does not narrow an existing all-NIC
    // listener unless a different local interface was explicitly requested.
    if(Candidate.Address='0.0.0.0')and(ShareAccessURL(Normalized,Port)=ShareAccessURL(Candidate.Address,Port))then Normalized:='0.0.0.0';
    if(Candidate.Address=Normalized)and(Candidate.Port=Port)and(Candidate.AccessKey=AccessKey)then Exit;
    Candidate.Address:=Normalized;Candidate.Port:=Port;Candidate.AccessKey:=AccessKey;
  finally FPermissionGuard.Release;end;
  Configure(Candidate); // Transactional bind + persistence before replacement.
end;
function TNativeShare.DirectoryURL(const Relative,AccessKey:string):string;
var Tail,Address:string;Port:Integer;
begin
  Tail:=Relative;if(Tail<>'')and(Tail[Length(Tail)]<>'/')then Tail:=Tail+'/';
  FPermissionGuard.Acquire;try Address:=FConfig.Address;Port:=FConfig.Port;finally FPermissionGuard.Release;end;
  // A request admitted before a key rotation must never disclose the new key.
  Result:=ShareAccessURL(Address,Port,AccessKey)+URLSafe(Tail);
end;
end.
