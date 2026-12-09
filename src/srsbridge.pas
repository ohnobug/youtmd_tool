unit SRSBridge;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage,Classes,SysUtils,Windows,WinSock,SyncObjs,Contnrs,fpjson,RemoteControl,RemoteFiles;
type
  TSRSBridge=class;
  TSRSBridgeListener=class(TThread)
  private FOwner:TSRSBridge;
  protected procedure Execute;override;
  public constructor Create(Owner:TSRSBridge);
  end;
  TSRSBridgeWorker=class(TThread)
  private FOwner:TSRSBridge;FSocket:TSocket;FDone:LongInt;
    procedure Serve;
  protected procedure Execute;override;
  public constructor Create(Owner:TSRSBridge;Socket:TSocket);
  end;
  TSRSBridge=class
  private
    FSocket:TSocket;FPort,FAPIPort,FLimit:Integer;
    FToken,FPublicKey,FPublicPath,FSecret,FAPISecret,FHookSecret:string;
    FListener:TSRSBridgeListener;FWorkers:TThreadList;
    FGuard:TCriticalSection;FViewers,FLeases:TObjectList;
    FStopping:Boolean;FPublished:Boolean;FWebRoot:string;
    FRemote:TDesktopRemoteControl;
    procedure Reap;
    function Hook(const Body:string):Boolean;
    procedure WHEP(const Method,Path,Query,Body,ContentType:string;out Status:Integer;out Data,Extra:string);
  public
    constructor Create(APIPort,Limit:Integer;const Token,Secret,APISecret:string;PublicPort:Integer=0;const WebRoot:string='';Sink:TRemoteInputSink=nil;const PublicAccessKey:string='';Targets:TRemoteFileTargetResolver=nil;FileSystem:TRemoteFileSystem=nil);
    destructor Destroy;override;
    function ViewerCount:Integer;
    function Published:Boolean;
    procedure Reconcile(Clients:TJSONArray);
    property Port:Integer read FPort;
    property HookSecret:string read FHookSecret;
    property Remote:TDesktopRemoteControl read FRemote;
  end;
implementation
uses fphttpclient,jsonparser,RemoteWebSocket,LiveAddressUtils;
type
  TViewer=class public ID:string;Since:QWord;end;
  TLease=class public ID,URL,ClientID:string;end;
function RandomID:string;
var G:TGUID;
begin CreateGUID(G);Result:=GUIDToString(G);Result:=StringReplace(StringReplace(StringReplace(Result,'{','',[rfReplaceAll]),'}','',[rfReplaceAll]),'-','',[rfReplaceAll]);end;
function QueryValue(const Query,Name:string;const Missing:string=''):string;
var S,Part:string;P:Integer;Found:Boolean;
begin
  Result:=Missing;S:=Query;Found:=False;if Copy(S,1,1)='?'then Delete(S,1,1);
  while S<>''do begin P:=Pos('&',S);if P=0 then P:=Length(S)+1;Part:=Copy(S,1,P-1);Delete(S,1,P);P:=Pos('=',Part);
    if(P>0)and(Copy(Part,1,P-1)=Name)then begin if Found then Exit('!duplicate!');Found:=True;Result:=Copy(Part,P+1,MaxInt);end;
  end;
end;
function JSONText(O:TJSONObject;const Name:string):string;
var D:TJSONData;
begin D:=O.Find(Name);if D=nil then Result:=''else Result:=D.AsString;end;
function HeaderValue(Headers:TStrings;const Name:string):string;
var I,P:Integer;S:string;
begin Result:='';for I:=0 to Headers.Count-1 do begin S:=Headers[I];P:=Pos(':',S);if(P>0)and SameText(Copy(S,1,P-1),Name)then Exit(Trim(Copy(S,P+1,MaxInt)));end;end;
function SendBytes(Socket:TSocket;const S:RawByteString):Boolean;
var N,P,Chunk:Integer;Ready:TFDSet;Timeout:TTimeVal;Deadline:QWord;
begin
  Result:=False;P:=1;Deadline:=GetTickCount64+2000;
  while P<=Length(S)do begin
    if GetTickCount64>=Deadline then Exit;FD_ZERO(Ready);FD_SET(Socket,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;
    N:=select(0,nil,@Ready,nil,@Timeout);if N<0 then Exit;if N=0 then Continue;
    Chunk:=Length(S)-P+1;if Chunk>16384 then Chunk:=16384;
    N:=WinSock.send(Socket,S[P],Chunk,0);if N<=0 then begin if WSAGetLastError=WSAEWOULDBLOCK then Continue;Exit;end;Inc(P,N);
  end;Result:=True;
end;
procedure Reply(Socket:TSocket;Status:Integer;const Data,Extra:string);
var Reason,Header:string;Packet:RawByteString;Ready:TFDSet;Timeout:TTimeVal;Deadline:QWord;Buffer:array[0..4095]of Byte;N:Integer;
begin
  case Status of 200:Reason:='OK';201:Reason:='Created';204:Reason:='No Content';400:Reason:='Bad Request';401:Reason:='Unauthorized';403:Reason:='Forbidden';404:Reason:='Not Found';405:Reason:='Method Not Allowed';408:Reason:='Request Timeout';413:Reason:='Content Too Large';415:Reason:='Unsupported Media Type';429:Reason:='Too Many Requests';503:Reason:='Service Unavailable';else Reason:='Bad Gateway';end;
  Header:='HTTP/1.1 '+IntToStr(Status)+' '+Reason+#13#10+'Connection: close'#13#10+'Cache-Control: no-store'#13#10+'X-Content-Type-Options: nosniff'#13#10+'Content-Length: '+IntToStr(Length(Data))+#13#10+Extra+#13#10;
  SetLength(Packet,Length(Header)+Length(Data));Move(Header[1],Packet[1],Length(Header));if Length(Data)>0 then Move(Data[1],Packet[Length(Header)+1],Length(Data));
  if not SendBytes(Socket,Packet)then Exit;
  // Preserve an error response when a timed-out/oversized request still has
  // unread bytes. Closing it immediately produces a reset on Windows.
  WinSock.shutdown(Socket,1);Deadline:=GetTickCount64+200;
  while GetTickCount64<Deadline do begin
    FD_ZERO(Ready);FD_SET(Socket,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=50000;N:=select(0,@Ready,nil,nil,@Timeout);
    if N<0 then Break;if N=0 then Continue;N:=recv(Socket,Buffer,SizeOf(Buffer),0);if N<=0 then Break;
  end;
end;
constructor TSRSBridge.Create(APIPort,Limit:Integer;const Token,Secret,APISecret:string;PublicPort:Integer;const WebRoot:string;Sink:TRemoteInputSink;const PublicAccessKey:string;Targets:TRemoteFileTargetResolver;FileSystem:TRemoteFileSystem);
var A:TSockAddrIn;N,Exclusive:Integer;
begin
  inherited Create;FSocket:=INVALID_SOCKET;FAPIPort:=APIPort;FLimit:=Limit;FToken:=Token;FSecret:=Secret;FAPISecret:=APISecret;FHookSecret:=RandomID;FWebRoot:=WebRoot;
  FPublicKey:=PublicAccessKey;
  if not ValidLiveAccessKey(FPublicKey)then raise EConvertError.Create(Tr('直播访问密钥无效。'));
  FPublicPath:=LivePublicPath(FPublicKey);
  FRemote:=TDesktopRemoteControl.Create(Sink,Targets,FileSystem);
  FWorkers:=TThreadList.Create;FGuard:=TCriticalSection.Create;FViewers:=TObjectList.Create(True);FLeases:=TObjectList.Create(True);
  FSocket:=WinSock.socket(AF_INET,SOCK_STREAM,0);if FSocket=INVALID_SOCKET then RaiseLastOSError;
  Exclusive:=1;setsockopt(FSocket,SOL_SOCKET,LongInt($FFFFFFFB),PChar(@Exclusive),SizeOf(Exclusive));
  FillChar(A,SizeOf(A),0);A.sin_family:=AF_INET;A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);
  if PublicPort>0 then begin A.sin_addr.S_addr:=INADDR_ANY;A.sin_port:=htons(PublicPort);end;
  if WinSock.bind(FSocket,A,SizeOf(A))<>0 then raise Exception.CreateFmt(Tr('无法绑定直播服务端口（错误代码 %d）。'),[WSAGetLastError]);
  N:=SizeOf(A);if getsockname(FSocket,A,N)<>0 then raise Exception.CreateFmt(Tr('无法读取直播服务端口（错误代码 %d）。'),[WSAGetLastError]);FPort:=ntohs(A.sin_port);
  if WinSock.listen(FSocket,64)<>0 then raise Exception.CreateFmt(Tr('无法监听直播服务端口（错误代码 %d）。'),[WSAGetLastError]);
  FListener:=TSRSBridgeListener.Create(Self);FListener.Start;
end;
destructor TSRSBridge.Destroy;
var L:TList;I:Integer;W:TSRSBridgeWorker;
begin
  FStopping:=True;
  if FSocket<>INVALID_SOCKET then begin WinSock.shutdown(FSocket,2);closesocket(FSocket);FSocket:=INVALID_SOCKET;end;
  if FListener<>nil then begin FListener.Terminate;FListener.WaitFor;FreeAndNil(FListener);end;
  if FWorkers<>nil then begin
    L:=FWorkers.LockList;try
      for I:=0 to L.Count-1 do begin W:=TSRSBridgeWorker(L[I]);if W.FSocket<>INVALID_SOCKET then WinSock.shutdown(W.FSocket,2);end;
      for I:=0 to L.Count-1 do begin W:=TSRSBridgeWorker(L[I]);W.WaitFor;W.Free;end;L.Clear;
    finally FWorkers.UnlockList;end;
  end;
  FRemote.Free;FWorkers.Free;FViewers.Free;FLeases.Free;FGuard.Free;inherited;
end;
procedure TSRSBridge.Reap;
var L:TList;I:Integer;W:TSRSBridgeWorker;
begin L:=FWorkers.LockList;try for I:=L.Count-1 downto 0 do begin W:=TSRSBridgeWorker(L[I]);if InterlockedCompareExchange(W.FDone,0,0)<>0 then begin L.Delete(I);W.WaitFor;W.Free;end;end;finally FWorkers.UnlockList;end;end;
constructor TSRSBridgeListener.Create(Owner:TSRSBridge);
begin inherited Create(True);FreeOnTerminate:=False;FOwner:=Owner;end;
procedure TSRSBridgeListener.Execute;
var Ready:TFDSet;Timeout:TTimeVal;N:Integer;S:TSocket;L:TList;W:TSRSBridgeWorker;Nonblocking:u_long;
begin
  while not Terminated and not FOwner.FStopping do begin
    FD_ZERO(Ready);FD_SET(FOwner.FSocket,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;N:=select(0,@Ready,nil,nil,@Timeout);
    if N<0 then Exit;if N=0 then Continue;
    S:=accept(FOwner.FSocket,nil,nil);if S=INVALID_SOCKET then Continue;Nonblocking:=1;ioctlsocket(S,LongInt(FIONBIO),Nonblocking);FOwner.Reap;
    L:=FOwner.FWorkers.LockList;try
      if FOwner.FStopping or(L.Count>=256)then begin closesocket(S);Continue;end;
      W:=TSRSBridgeWorker.Create(FOwner,S);L.Add(W);W.Start;
    finally FOwner.FWorkers.UnlockList;end;
  end;
end;
constructor TSRSBridgeWorker.Create(Owner:TSRSBridge;Socket:TSocket);
begin inherited Create(True);FreeOnTerminate:=False;FOwner:=Owner;FSocket:=Socket;end;
procedure TSRSBridgeWorker.Execute;
begin
  try try Serve;except Reply(FSocket,400,'Invalid request','Content-Type: text/plain; charset=utf-8'#13#10);end;
  finally WinSock.shutdown(FSocket,2);closesocket(FSocket);FSocket:=INVALID_SOCKET;InterlockedExchange(FDone,1);end;
end;
procedure TSRSBridgeWorker.Serve;
var Buffer:array[0..4095]of Char;Raw,Header,Body,Line,Method,Target,Path,Query,CT,Data,Extra:string;
    N,P,EndHeader,LengthBody,ContentLengths,Status,PeerSize:Integer;Deadline:QWord;Ready:TFDSet;Timeout:TTimeVal;Headers:TStringList;Peer:TSockAddrIn;Stream:TFileStream;
  function Receive:Boolean;
  begin
    Result:=False;
    while not FOwner.FStopping and(GetTickCount64<Deadline)do begin
      FD_ZERO(Ready);FD_SET(FSocket,Ready);Timeout.tv_sec:=0;Timeout.tv_usec:=100000;N:=select(0,@Ready,nil,nil,@Timeout);
      if N<0 then Exit;if N=0 then Continue;N:=recv(FSocket,Buffer,SizeOf(Buffer),0);
      if N=0 then Exit;if N<0 then begin if WSAGetLastError=WSAEWOULDBLOCK then Continue;Exit;end;
      SetString(Line,PChar(@Buffer[0]),N);Raw:=Raw+Line;Exit(True);
    end;
  end;
begin
  Raw:='';Deadline:=GetTickCount64+3000;
  repeat EndHeader:=Pos(#13#10#13#10,Raw);if EndHeader>0 then Break;if Length(Raw)>16384 then begin Reply(FSocket,413,'','');Exit;end;
    if not Receive then begin Reply(FSocket,408,'','');Exit;end;
  until False;
  if EndHeader>16384 then begin Reply(FSocket,413,'','');Exit;end;
  Header:=Copy(Raw,1,EndHeader-1);Body:=Copy(Raw,EndHeader+4,MaxInt);Headers:=TStringList.Create;
  try
    Headers.Text:=StringReplace(Header,#13#10,#10,[rfReplaceAll]);if Headers.Count<1 then Exit;Line:=Headers[0];P:=Pos(' ',Line);if P=0 then Exit;
    Method:=Copy(Line,1,P-1);Delete(Line,1,P);P:=Pos(' ',Line);if P=0 then Exit;Target:=Copy(Line,1,P-1);
    if(Pos(#0,Target)>0)or(Pos(#13,Target)>0)or(Pos(#10,Target)>0)then Exit;
    Path:=Target;Query:='';P:=Pos('?',Path);if P>0 then begin Query:=Copy(Path,P+1,MaxInt);Delete(Path,P,MaxInt);end;
    if(Path=FOwner.FPublicPath+'control')and(Method='GET')then begin
      ServeRemoteWebSocket(FSocket,Headers,FOwner.FRemote,@FOwner.FStopping);Exit;
    end;
    // Exact routes only: the native server exposes no directory listing or
    // arbitrary filesystem paths. WHEP and session deletion remain below.
    if(FOwner.FWebRoot<>'')and(Method='GET')and((Path=FOwner.FPublicPath)or(Path=FOwner.FPublicPath+'index.html')or
      (Path=FOwner.FPublicPath+'reader.js')or(Path=FOwner.FPublicPath+'control.js')or
      (Path=FOwner.FPublicPath+'newviewer-canvas.js')or
      (Path=FOwner.FPublicPath+'remote-files.js')or(Path=FOwner.FPublicPath+'viewer-dock.js')or
      (Path=FOwner.FPublicPath+'viewer-i18n.js'))then begin
      if(Path=FOwner.FPublicPath)or(Path=FOwner.FPublicPath+'index.html')then begin Line:='viewer.html';CT:='text/html';end
      else begin Line:=Copy(Path,Length(FOwner.FPublicPath)+1,MaxInt);CT:='application/javascript';end;
      Stream:=TFileStream.Create(IncludeTrailingPathDelimiter(FOwner.FWebRoot)+Line,fmOpenRead or fmShareDenyNone);
      try if Stream.Size>1048576 then raise Exception.Create(Tr('直播观看页面文件过大。'));SetLength(Data,Stream.Size);if Length(Data)>0 then Stream.ReadBuffer(Data[1],Length(Data));finally Stream.Free;end;
      Reply(FSocket,200,Data,'Content-Type: '+CT+'; charset=utf-8'#13#10'Referrer-Policy: no-referrer'#13#10);Exit;
    end;
    LengthBody:=0;ContentLengths:=0;for P:=1 to Headers.Count-1 do if SameText(Copy(Headers[P],1,15),'Content-Length:')then Inc(ContentLengths);
    if ContentLengths>1 then begin Reply(FSocket,400,'','');Exit;end;
    if HeaderValue(Headers,'Transfer-Encoding')<>''then begin Reply(FSocket,400,'','');Exit;end;
    Line:=HeaderValue(Headers,'Content-Length');if(Line<>'')and(not TryStrToInt(Line,LengthBody))then begin Reply(FSocket,400,'','');Exit;end;
    if(LengthBody<0)or(LengthBody>262144)then begin Reply(FSocket,413,'','');Exit;end;
    CT:=HeaderValue(Headers,'Content-Type');Raw:=Body;
    while Length(Raw)<LengthBody do if not Receive then begin Reply(FSocket,408,'','');Exit;end;
    Body:=Copy(Raw,1,LengthBody);
    if Path='/hooks/'+FOwner.FHookSecret then begin
      FillChar(Peer,SizeOf(Peer),0);PeerSize:=SizeOf(Peer);
      if(getpeername(FSocket,Peer,PeerSize)<>0)or(Peer.sin_addr.S_addr<>htonl(INADDR_LOOPBACK))then Reply(FSocket,403,'','')
      else if Method<>'POST'then Reply(FSocket,404,'','')else if FOwner.Hook(Body)then Reply(FSocket,200,'0','Content-Type: application/json'#13#10)else Reply(FSocket,403,'1','Content-Type: application/json'#13#10);
    end else begin FOwner.WHEP(Method,Path,Query,Body,CT,Status,Data,Extra);Reply(FSocket,Status,Data,Extra);end;
  finally Headers.Free;end;
end;
function TSRSBridge.Hook(const Body:string):Boolean;
var D:TJSONData;O:TJSONObject;Action,ID,Param,Kind,LeaseID:string;I:Integer;V:TViewer;L:TLease;
begin
  Result:=False;if Length(Body)>65536 then Exit;D:=nil;
  try try
    D:=GetJSON(Body);if D.JSONType<>jtObject then Exit;O:=TJSONObject(D);
    if(JSONText(O,'app')<>'live')or(JSONText(O,'stream')<>FToken)then Exit;
    Action:=JSONText(O,'action');ID:=JSONText(O,'client_id');Kind:=JSONText(O,'type');Param:=JSONText(O,'param');
    if(ID='')or(Length(ID)>128)then Exit;
    FGuard.Acquire;try
      if FStopping then Exit;
      if Action='on_publish'then begin
        Result:=(JSONText(O,'ip')='127.0.0.1')and(QueryValue(Param,'user')='publisher')and(QueryValue(Param,'secret')=FSecret)and((Kind='')or(Kind='flash-publish')or(Kind='fmle-publish'));
        if Result then begin FPublished:=True;FRemote.SetRunning(True);end;
      end else if Action='on_unpublish'then begin FPublished:=False;FRemote.SetRunning(False);Result:=True;end
      else if Action='on_play'then begin
        if(Kind<>'')and(Kind<>'rtc-play')then Exit;
        LeaseID:=QueryValue(Param,'lease');L:=nil;
        for I:=0 to FLeases.Count-1 do if TLease(FLeases[I]).ID=LeaseID then begin L:=TLease(FLeases[I]);Break;end;
        if L=nil then Exit;
        for I:=0 to FViewers.Count-1 do if TViewer(FViewers[I]).ID=ID then Exit(True);
        if FViewers.Count>=FLimit then Exit;V:=TViewer.Create;V.ID:=ID;V.Since:=GetTickCount64;FViewers.Add(V);L.ClientID:=ID;Result:=True;
      end else if Action='on_stop'then begin
        for I:=FViewers.Count-1 downto 0 do if TViewer(FViewers[I]).ID=ID then FViewers.Delete(I);Result:=True;
        for I:=FLeases.Count-1 downto 0 do if TLease(FLeases[I]).ClientID=ID then FLeases.Delete(I);
      end;
    finally FGuard.Release;end;
  except Result:=False;end;finally D.Free;end;
end;
function TSRSBridge.ViewerCount:Integer;
begin FGuard.Acquire;try Result:=FViewers.Count;finally FGuard.Release;end;end;
function TSRSBridge.Published:Boolean;
begin FGuard.Acquire;try Result:=FPublished;finally FGuard.Release;end;end;
procedure TSRSBridge.Reconcile(Clients:TJSONArray);
var I,J:Integer;Found:Boolean;V:TViewer;
begin
  if Clients=nil then Exit;FGuard.Acquire;try
    for I:=FViewers.Count-1 downto 0 do begin V:=TViewer(FViewers[I]);if GetTickCount64-V.Since<5000 then Continue;Found:=False;
      for J:=0 to Clients.Count-1 do if(Clients.Items[J].JSONType=jtObject)and(JSONText(TJSONObject(Clients.Items[J]),'id')=V.ID)then begin Found:=True;Break;end;
      if not Found then begin
        for J:=FLeases.Count-1 downto 0 do if TLease(FLeases[J]).ClientID=V.ID then FLeases.Delete(J);
        FViewers.Delete(I);
      end;
    end;
  finally FGuard.Release;end;
end;
procedure TSRSBridge.WHEP(const Method,Path,Query,Body,ContentType:string;out Status:Integer;out Data,Extra:string);
var C:TFPHTTPClient;Input,Output:TStringStream;URL,Location,ID,PublicStream,SessionPrefix:string;L:TLease;I:Integer;IsPost:Boolean;
begin
  Status:=404;Data:='';Extra:='Content-Type: text/plain; charset=utf-8'#13#10;if FStopping then begin Status:=503;Exit;end;
  IsPost:=Path=FPublicPath+'whep';URL:='';ID:='';SessionPrefix:=FPublicPath+'session/';
  if IsPost then begin
    if Method<>'POST'then begin Status:=405;Exit;end;
    PublicStream:=QueryValue(Query,'stream','!missing!');
    // DecodeLiveAccessKey returns empty for malformed encodings as well as an
    // empty key. Root publication accepts only the explicitly empty value.
    if(QueryValue(Query,'app')<>'live')or
      ((FPublicKey='')and(PublicStream<>''))or
      ((FPublicKey<>'')and(DecodeLiveAccessKey(PublicStream)<>FPublicKey))then begin Status:=403;Exit;end;
    if Pos('application/sdp',LowerCase(ContentType))<>1 then begin Status:=415;Exit;end;
    if(Body='')or(Length(Body)>262144)then begin Status:=400;Exit;end;
    ID:=RandomID;L:=TLease.Create;L.ID:=ID;FGuard.Acquire;try FLeases.Add(L);finally FGuard.Release;end;
    URL:='/rtc/v1/whep/?app=live&stream='+FToken+'&lease='+ID;
  end else if Copy(Path,1,Length(SessionPrefix))=SessionPrefix then begin
    if Method<>'DELETE'then begin Status:=405;Exit;end;
    ID:=Copy(Path,Length(SessionPrefix)+1,MaxInt);if Length(ID)<>32 then Exit;
    FGuard.Acquire;try for I:=0 to FLeases.Count-1 do if TLease(FLeases[I]).ID=ID then begin URL:=TLease(FLeases[I]).URL;Break;end;finally FGuard.Release;end;
    if URL=''then Exit;
  end else Exit;
  C:=TFPHTTPClient.Create(nil);Input:=TStringStream.Create(Body);Output:=TStringStream.Create('');
  try
    C.ConnectTimeout:=500;C.IOTimeout:=3000;C.AllowRedirect:=False;C.AddHeader('Authorization','Bearer '+FAPISecret);C.AddHeader('Content-Type','application/sdp');C.RequestBody:=Input;
    try C.HTTPMethod(Method,'http://127.0.0.1:'+IntToStr(FAPIPort)+URL,Output,[200,201,204,400,401,403,404,405,409,429,500,503]);Status:=C.ResponseStatusCode;
    except Status:=502;end;
    if IsPost and(Status=201)then begin
      Location:=HeaderValue(C.ResponseHeaders,'Location');
      if(Copy(Location,1,14)<>'/rtc/v1/whip/?')and(Copy(Location,1,14)<>'/rtc/v1/whep/?')then begin Status:=502;Exit;end;
      if(Pos(#13,Location)>0)or(Pos(#10,Location)>0)or(QueryValue(Copy(Location,Pos('?',Location)+1,MaxInt),'app')<>'live')or(QueryValue(Copy(Location,Pos('?',Location)+1,MaxInt),'stream')<>FToken)then begin Status:=502;Exit;end;
      FGuard.Acquire;try for I:=0 to FLeases.Count-1 do if TLease(FLeases[I]).ID=ID then begin TLease(FLeases[I]).URL:=Location;Break;end;finally FGuard.Release;end;
      Extra:='Content-Type: application/sdp'#13#10+'Location: '+SessionPrefix+ID+#13#10;Data:=Output.DataString;
    end else if not IsPost and((Status=200)or(Status=204)or(Status=404))then begin
      FGuard.Acquire;try for I:=FLeases.Count-1 downto 0 do if TLease(FLeases[I]).ID=ID then FLeases.Delete(I);finally FGuard.Release;end;Status:=204;
    end else begin
      // Never return internal API URLs, authentication material or server logs.
      if(Status=401)or(Status=403)or(Status=429)then Data:='Viewer limit reached or access denied'else Data:='Unable to establish the stream';
    end;
  finally
    if IsPost and(Status<>201)then begin
      FGuard.Acquire;try for I:=FLeases.Count-1 downto 0 do if TLease(FLeases[I]).ID=ID then begin
        Location:=TLease(FLeases[I]).ClientID;FLeases.Delete(I);Break;end;
        for I:=FViewers.Count-1 downto 0 do if TViewer(FViewers[I]).ID=Location then FViewers.Delete(I);
      finally FGuard.Release;end;
    end;
    C.RequestBody:=nil;C.Free;Input.Free;Output.Free;
  end;
end;
end.
