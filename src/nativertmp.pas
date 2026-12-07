unit NativeRTMP;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Windows,WinSock;
type
  TNALUnits=array of RawByteString;
  TRTMPChunkState=record
    ID,Timestamp,Delta,Size,StreamID:DWORD;
    Kind:Byte;Valid,Extended:Boolean;Received:Integer;Data:RawByteString;
  end;
  TNativeRTMP=class
  private
    FSocket:TSocket;FPort:Integer;FApp,FStream,FUser,FSecret:string;
    FWSAStarted,FProcessing,FConnectResult,FCreateResult,FPublished:Boolean;
    FInterrupted:LongInt;FInChunk,FOutChunk,FStreamID,FReceiveWindow:DWORD;
    FReceived,FLastAck,FLastTimestamp:QWord;
    FInput,FSPS,FPPS:RawByteString;FChannels:array of TRTMPChunkState;
    procedure CheckCancelled;
    function WaitSocket(Writing:Boolean;Milliseconds:Integer):Boolean;
    procedure SendRaw(const Data:RawByteString);
    function ReceiveExact(Bytes:Integer):RawByteString;
    procedure SendMessage(Channel:Byte;Kind:Byte;StreamID,Timestamp:DWORD;const Data:RawByteString);
    function ParseChunk(var Offset:Integer):Boolean;
    procedure ProcessMessage(Kind:Byte;StreamID:DWORD;const Data:RawByteString);
    procedure ProcessCommand(const Data:RawByteString);
    procedure Pump(WaitMS:Integer);
    procedure Await(State:Integer);
    procedure SendConfiguration(Timestamp:DWORD);
  public
    constructor Create(Port:Integer;const Path,User,Secret:string);
    destructor Destroy;override;
    procedure Connect(const SPS,PPS:RawByteString);
    procedure SendAccessUnit(const Data:RawByteString;Time100NS:Int64);
    procedure Interrupt;
  end;
function SplitNALs(const Data:RawByteString):TNALUnits;
implementation
uses Math,fpjson;
const MaxMessage=$ffffff;IOTimeout=5000;
// RawByteString still carries a code page in FPC. Keep every opaque buffer
// tagged alike: mixed literal/ACP936 concatenation otherwise transcodes bytes.
function Binary(const Value:RawByteString):RawByteString;
begin Result:=Value;SetCodePage(Result,CP_UTF8,False);end;
function Bytes(const Values:array of Byte):RawByteString;
var I:Integer;
begin SetLength(Result,Length(Values));SetCodePage(Result,CP_UTF8,False);for I:=0 to High(Values)do Result[I+1]:=AnsiChar(Values[I]);end;
function Join(const Parts:array of RawByteString):RawByteString;
var I,P,N:Integer;
begin N:=0;for I:=0 to High(Parts)do Inc(N,Length(Parts[I]));SetLength(Result,N);SetCodePage(Result,CP_UTF8,False);P:=1;for I:=0 to High(Parts)do if Parts[I]<>''then begin Move(Parts[I][1],Result[P],Length(Parts[I]));Inc(P,Length(Parts[I]));end;end;
function BE16(Value:Word):RawByteString;
begin Result:=Bytes([Value shr 8,Value and 255]);end;
function BE24(Value:DWORD):RawByteString;
begin Result:=Bytes([(Value shr 16)and 255,(Value shr 8)and 255,Value and 255]);end;
function BE32(Value:DWORD):RawByteString;
begin Result:=Bytes([Value shr 24,(Value shr 16)and 255,(Value shr 8)and 255,Value and 255]);end;
function LE32(Value:DWORD):RawByteString;
begin Result:=Bytes([Value and 255,(Value shr 8)and 255,(Value shr 16)and 255,Value shr 24]);end;
function U16(const S:RawByteString;P:Integer):DWORD;
begin Result:=(Ord(S[P])shl 8)or Ord(S[P+1]);end;
function U24(const S:RawByteString;P:Integer):DWORD;
begin Result:=(Ord(S[P])shl 16)or(Ord(S[P+1])shl 8)or Ord(S[P+2]);end;
function U32(const S:RawByteString;P:Integer):DWORD;
begin Result:=(DWORD(Ord(S[P]))shl 24)or U24(S,P+1);end;
function L32(const S:RawByteString;P:Integer):DWORD;
begin Result:=Ord(S[P])or(Ord(S[P+1])shl 8)or(Ord(S[P+2])shl 16)or(DWORD(Ord(S[P+3]))shl 24);end;
function AMFString(const Value:RawByteString):RawByteString;
begin if Length(Value)>65535 then raise Exception.Create(Tr('RTMP 字符串过长'));Result:=Join([Bytes([2]),BE16(Length(Value)),Value]);end;
function AMFNumber(Value:Double):RawByteString;
var Bits:QWord;I:Integer;
begin Move(Value,Bits,8);SetLength(Result,9);SetCodePage(Result,CP_UTF8,False);Result[1]:=#0;for I:=0 to 7 do Result[I+2]:=AnsiChar((Bits shr(56-I*8))and 255);end;
function AMFProperty(const Name:RawByteString;const Value:RawByteString):RawByteString;
begin Result:=Join([BE16(Length(Name)),Name,Value]);end;
function URLValue(const Value:string):string;
const Hex:array[0..15]of Char='0123456789ABCDEF';
var I,N:Integer;
begin Result:='';for I:=1 to Length(Value)do begin N:=Ord(Value[I]);if Value[I]in['a'..'z','A'..'Z','0'..'9','-','_','.','~']then Result:=Result+Value[I]else Result:=Result+'%'+Hex[N shr 4]+Hex[N and 15];end;end;
function SplitNALs(const Data:RawByteString):TNALUnits;
var I,Start,N,L:Integer;
  function Prefix(P:Integer):Integer;
  begin Result:=0;if(P+2<=Length(Data))and(Data[P]=#0)and(Data[P+1]=#0)then begin if Data[P+2]=#1 then Result:=3 else if(P+3<=Length(Data))and(Data[P+2]=#0)and(Data[P+3]=#1)then Result:=4;end;end;
  procedure Add(A,B:Integer;TrimZero:Boolean);
  var Q:Integer;
  begin if TrimZero then while(B>=A)and(Data[B]=#0)do Dec(B);if B<A then Exit;Q:=Length(Result);SetLength(Result,Q+1);Result[Q]:=Copy(Data,A,B-A+1);end;
begin
  Result:=nil;Start:=0;I:=1;
  while I<=Length(Data)do begin N:=Prefix(I);if N>0 then begin if Start>0 then Add(Start,I-1,True);Start:=I+N;Inc(I,N);end else Inc(I);end;
  if Start>0 then begin Add(Start,Length(Data),True);Exit;end;
  I:=1;while I<=Length(Data)do begin
    if I+3>Length(Data)then raise Exception.Create(Tr('H.264 NAL 长度不完整'));
    if U32(Data,I)>DWORD(Length(Data))then raise Exception.Create(Tr('H.264 NAL 长度无效'));L:=U32(Data,I);Inc(I,4);
    if(L<1)or(L>Length(Data)-I+1)then raise Exception.Create(Tr('H.264 NAL 长度无效'));Add(I,I+L-1,False);Inc(I,L);
  end;
end;
function ReadAMF(const Data:RawByteString;var P:Integer;Depth:Integer):TJSONData;
var Marker,N,I,L:Integer;Bits:QWord;D:Double;Name,Value:RawByteString;O:TJSONObject;A:TJSONArray;V:TJSONData;
  procedure Need(Bytes:Integer);begin if(Bytes<0)or(P>Length(Data)-Bytes+1)then raise Exception.Create(Tr('RTMP AMF 数据不完整'));end;
  function Text(Bytes:Integer):RawByteString;begin Need(Bytes);Result:=Copy(Data,P,Bytes);Inc(P,Bytes);end;
  function ObjectValue:TJSONObject;
  var Count:Integer;
  begin
    Result:=TJSONObject.Create;Count:=0;try
      while True do begin Need(2);L:=U16(Data,P);Inc(P,2);Need(L+1);
        if(L=0)and(Data[P]=#9)then begin Inc(P);Break;end;
        Name:=Text(L);Inc(Count);if Count>4096 then raise Exception.Create(Tr('RTMP AMF 对象过大'));
        V:=ReadAMF(Data,P,Depth+1);Result.Add(string(Name),V);
      end;
    except Result.Free;raise;end;
  end;
begin
  Result:=nil;if Depth>16 then raise Exception.Create(Tr('RTMP AMF 嵌套过深'));Need(1);Marker:=Ord(Data[P]);Inc(P);
  case Marker of
    0:begin Need(8);Bits:=0;for I:=0 to 7 do Bits:=(Bits shl 8)or Ord(Data[P+I]);Inc(P,8);Move(Bits,D,8);if IsNan(D)or IsInfinite(D)then raise Exception.Create(Tr('RTMP AMF 数字无效'));Result:=TJSONFloatNumber.Create(D);end;
    1:begin Need(1);Result:=TJSONBoolean.Create(Data[P]<>#0);Inc(P);end;
    2:begin Need(2);N:=U16(Data,P);Inc(P,2);Value:=Text(N);Result:=TJSONString.Create(string(Value));end;
    3:begin O:=ObjectValue;Result:=O;end;
    5,6:Result:=TJSONNull.Create;
    8:begin Need(4);Inc(P,4);Result:=ObjectValue;end;
    10:begin Need(4);if U32(Data,P)>4096 then raise Exception.Create(Tr('RTMP AMF 数组过大'));N:=U32(Data,P);Inc(P,4);A:=TJSONArray.Create;try for I:=1 to N do A.Add(ReadAMF(Data,P,Depth+1));except A.Free;raise;end;Result:=A;end;
    11:begin Need(10);Inc(P,10);Result:=TJSONNull.Create;end;
    12:begin Need(4);if U32(Data,P)>1024*1024 then raise Exception.Create(Tr('RTMP AMF 字符串过长'));N:=U32(Data,P);Inc(P,4);Value:=Text(N);Result:=TJSONString.Create(string(Value));end;
    else raise Exception.Create(Tr('RTMP AMF 类型不支持'));
  end;
end;
constructor TNativeRTMP.Create(Port:Integer;const Path,User,Secret:string);
var I:Integer;S:string;WSA:TWSAData;
begin
  inherited Create;FSocket:=INVALID_SOCKET;FPort:=Port;FUser:=User;FSecret:=Secret;FInChunk:=128;FOutChunk:=128;
  if(Port<1)or(Port>65535)then raise Exception.Create(Tr('本机 RTMP 端口无效'));
  S:=Path;while Copy(S,1,1)='/'do Delete(S,1,1);I:=Pos('/',S);
  if I=0 then begin FApp:='live';FStream:=S;end else begin FApp:=Copy(S,1,I-1);FStream:=Copy(S,I+1,MaxInt);end;
  if(FApp='')or(FStream='')or(Pos('?',FApp)>0)or(Pos('?',FStream)>0)then raise Exception.Create(Tr('RTMP 发布路径无效'));
  if WSAStartup($0202,WSA)<>0 then raise Exception.Create(Tr('无法初始化本机 RTMP 网络'));FWSAStarted:=True;
end;
destructor TNativeRTMP.Destroy;
begin Interrupt;if FSocket<>INVALID_SOCKET then closesocket(FSocket);if FWSAStarted then WSACleanup;inherited;end;
procedure TNativeRTMP.Interrupt;
begin InterlockedExchange(FInterrupted,1);if FSocket<>INVALID_SOCKET then shutdown(FSocket,2);end;
procedure TNativeRTMP.CheckCancelled;
begin if InterlockedCompareExchange(FInterrupted,0,0)<>0 then raise Exception.Create(Tr('RTMP 发布已停止'));end;
function TNativeRTMP.WaitSocket(Writing:Boolean;Milliseconds:Integer):Boolean;
var F,Errors:TFDSet;T:TTimeVal;N:Integer;
begin
  CheckCancelled;FillChar(F,SizeOf(F),0);F.fd_count:=1;F.fd_array[0]:=FSocket;T.tv_sec:=Milliseconds div 1000;T.tv_usec:=(Milliseconds mod 1000)*1000;
  Errors:=F;if Writing then N:=select(0,nil,@F,@Errors,@T)else N:=select(0,@F,nil,@Errors,@T);CheckCancelled;
  if Errors.fd_count>0 then raise Exception.Create(Tr('本机 RTMP 连接失败'));
  if N<0 then raise Exception.Create(Tr('本机 RTMP 连接已断开'));Result:=N>0;
end;
procedure TNativeRTMP.SendRaw(const Data:RawByteString);
var P,N,E:Integer;Deadline:QWord;
begin
  P:=1;Deadline:=GetTickCount64+IOTimeout;
  while P<=Length(Data)do begin
    CheckCancelled;N:=WinSock.send(FSocket,Data[P],Length(Data)-P+1,0);
    if N>0 then begin Inc(P,N);Continue;end;
    E:=WSAGetLastError;if(N=0)or(E<>WSAEWOULDBLOCK)then raise Exception.Create(Tr('本机 RTMP 发布连接已断开'));
    if GetTickCount64>=Deadline then raise Exception.Create(Tr('本机 RTMP 发送超时'));WaitSocket(True,100);
  end;
end;
function TNativeRTMP.ReceiveExact(Bytes:Integer):RawByteString;
var P,N,E:Integer;Deadline:QWord;
begin
  SetLength(Result,Bytes);SetCodePage(Result,CP_UTF8,False);P:=1;Deadline:=GetTickCount64+IOTimeout;
  while P<=Bytes do begin
    CheckCancelled;N:=recv(FSocket,Result[P],Bytes-P+1,0);
    if N>0 then begin Inc(P,N);Inc(FReceived,N);Continue;end;
    E:=WSAGetLastError;if(N=0)or(E<>WSAEWOULDBLOCK)then raise Exception.Create(Tr('本机 RTMP 握手连接已断开'));
    if GetTickCount64>=Deadline then raise Exception.Create(Tr('本机 RTMP 握手超时'));WaitSocket(False,100);
  end;
end;
procedure TNativeRTMP.SendMessage(Channel:Byte;Kind:Byte;StreamID,Timestamp:DWORD;const Data:RawByteString);
var Header,Extended:RawByteString;P,N:Integer;
begin
  if Length(Data)>MaxMessage then raise Exception.Create(Tr('RTMP 消息过大'));
  Extended:='';if Timestamp>=$ffffff then Extended:=BE32(Timestamp);
  Header:=Join([Bytes([Channel]),BE24(Math.Min(Timestamp,DWORD($ffffff))),BE24(Length(Data)),Bytes([Kind]),LE32(StreamID),Extended]);
  P:=1;repeat
    N:=Math.Min(Integer(FOutChunk),Length(Data)-P+1);SendRaw(Join([Header,Copy(Data,P,N)]));Inc(P,N);
    if not FProcessing then Pump(0);
    Header:=Join([Bytes([$c0 or Channel]),Extended]);
  until P>Length(Data);
end;
function TNativeRTMP.ParseChunk(var Offset:Integer):Boolean;
var P,Format,ID,I,Count,Available,HeaderSize,Needed:Integer;Stamp,Delta,Size,StreamID:DWORD;Kind:Byte;Extended,NewMessage:Boolean;Data:RawByteString;
begin
  Result:=False;P:=Offset;Available:=Length(FInput);if P>Available then Exit;
  Format:=Ord(FInput[P])shr 6;ID:=Ord(FInput[P])and 63;Inc(P);
  if ID=0 then begin if P>Available then Exit;ID:=64+Ord(FInput[P]);Inc(P);end
  else if ID=1 then begin if P+1>Available then Exit;ID:=64+Ord(FInput[P])+256*Ord(FInput[P+1]);Inc(P,2);end;
  I:=0;while(I<Length(FChannels))and(FChannels[I].ID<>DWORD(ID))do Inc(I);
  if I=Length(FChannels)then begin
    if Format<>0 then raise Exception.CreateFmt(Tr('RTMP 通道 %d 缺少初始消息头（格式 %d）'),[ID,Format]);if I>=64 then raise Exception.Create(Tr('RTMP 分块通道过多'));
    SetLength(FChannels,I+1);FChannels[I].ID:=ID;
  end;
  case Format of 0:HeaderSize:=11;1:HeaderSize:=7;2:HeaderSize:=3;else HeaderSize:=0;end;
  if P+HeaderSize-1>Available then Exit;
  if(Format<>0)and not FChannels[I].Valid then raise Exception.Create(Tr('RTMP 缺少初始消息头'));
  NewMessage:=not FChannels[I].Valid or(FChannels[I].Received=Integer(FChannels[I].Size));
  if not NewMessage and(Format<>3)then raise Exception.Create(Tr('RTMP 分块消息被截断'));
  Stamp:=FChannels[I].Timestamp;Delta:=FChannels[I].Delta;Size:=FChannels[I].Size;Kind:=FChannels[I].Kind;StreamID:=FChannels[I].StreamID;Extended:=FChannels[I].Extended;
  if Format<>3 then begin
    Delta:=U24(FInput,P);Extended:=Delta=$ffffff;
    if Format<=1 then begin Size:=U24(FInput,P+3);Kind:=Ord(FInput[P+6]);end;
    if Format=0 then StreamID:=L32(FInput,P+7);
    Inc(P,HeaderSize);
  end;
  if Extended then begin if P+3>Available then Exit;if Format<>3 then Delta:=U32(FInput,P);Inc(P,4);end;
  if Format=0 then Stamp:=Delta else if(Format<>3)or NewMessage then Stamp:=Stamp+Delta;
  if Size>MaxMessage then raise Exception.Create(Tr('RTMP 接收消息过大'));
  Count:=0;if not NewMessage then Count:=FChannels[I].Received;
  Needed:=Math.Min(Integer(FInChunk),Integer(Size)-Count);if P+Needed-1>Available then Exit;
  FChannels[I].Timestamp:=Stamp;FChannels[I].Delta:=Delta;FChannels[I].Size:=Size;FChannels[I].Kind:=Kind;FChannels[I].StreamID:=StreamID;
  FChannels[I].Extended:=Extended;FChannels[I].Valid:=True;
  if NewMessage then begin SetLength(FChannels[I].Data,Size);SetCodePage(FChannels[I].Data,CP_UTF8,False);FChannels[I].Received:=0;end;
  if Needed>0 then Move(FInput[P],FChannels[I].Data[FChannels[I].Received+1],Needed);Inc(FChannels[I].Received,Needed);
  Offset:=P+Needed;Result:=True;
  {$ifdef OWC_RTMP_TRACE}WriteLn('RTMP chunk ',ID,' fmt=',Format,' size=',Size,' received=',FChannels[I].Received,' payload=',Needed,' next=',Offset);{$endif}
  if FChannels[I].Received=Integer(Size)then begin Data:=FChannels[I].Data;ProcessMessage(Kind,StreamID,Data);end;
end;
procedure TNativeRTMP.ProcessCommand(const Data:RawByteString);
var P,I:Integer;Values:TJSONArray;V:TJSONData;Name,Code,Level:string;Transaction:Double;
begin
  if Length(Data)>1024*1024 then raise Exception.Create(Tr('RTMP 命令过大'));P:=1;Values:=TJSONArray.Create;
  try
    while P<=Length(Data)do begin if Values.Count>=64 then raise Exception.Create(Tr('RTMP 命令参数过多'));Values.Add(ReadAMF(Data,P,0));end;
    if Values.Count<2 then Exit;Name:=Values.Items[0].AsString;Transaction:=0;
    if Values.Items[1].JSONType=jtNumber then Transaction:=Values.Items[1].AsFloat;
    Code:='';Level:='';for I:=2 to Values.Count-1 do if Values.Items[I]is TJSONObject then begin
      V:=TJSONObject(Values.Items[I]).Find('code');if V<>nil then Code:=V.AsString;
      V:=TJSONObject(Values.Items[I]).Find('level');if V<>nil then Level:=V.AsString;
    end;
    if(Name='_error')or(Level='error')then raise Exception.Create(Tr('SRS 拒绝 RTMP 发布：')+Code);
    if Name='_result'then begin
      if Transaction=1 then FConnectResult:=True;
      if Transaction=2 then begin
        V:=Values.Items[Values.Count-1];if(V.JSONType<>jtNumber)or(V.AsFloat<1)or(V.AsFloat>65535)then raise Exception.Create(Tr('SRS 返回无效的 RTMP 流编号'));
        FStreamID:=Trunc(V.AsFloat);FCreateResult:=True;
      end;
    end;
    if Name='onStatus'then begin
      if Code='NetStream.Publish.Start'then FPublished:=True
      else if(Code='NetStream.Unpublish.Success')or(Code='NetStream.Publish.BadName')or(Code='NetStream.Publish.Failed')then raise Exception.Create(Tr('SRS 已结束 RTMP 发布：')+Code);
    end;
    if Name='close'then raise Exception.Create(Tr('SRS 已关闭 RTMP 发布'));
  finally Values.Free;end;
end;
procedure TNativeRTMP.ProcessMessage(Kind:Byte;StreamID:DWORD;const Data:RawByteString);
var N,I:Integer;Value:DWORD;
begin
  case Kind of
    1:begin if Length(Data)<>4 then raise Exception.Create(Tr('RTMP 分块大小消息无效'));Value:=U32(Data,1);if(Value<1)or(Value>1024*1024)then raise Exception.Create(Tr('RTMP 分块大小无效'));FInChunk:=Value;end;
    2:if Length(Data)=4 then begin Value:=U32(Data,1);for I:=0 to High(FChannels)do if FChannels[I].ID=Value then begin FChannels[I].Received:=FChannels[I].Size;FChannels[I].Data:='';end;end;
    4:if Length(Data)>=6 then begin
      N:=U16(Data,1);if N=6 then SendMessage(2,4,0,0,Join([BE16(7),Copy(Data,3,4)]))
      else if(N=1)and FPublished and(U32(Data,3)=FStreamID)then raise Exception.Create(Tr('SRS 已停止 RTMP 流'));
    end;
    5:if Length(Data)=4 then FReceiveWindow:=U32(Data,1);
    6:if Length(Data)=5 then SendMessage(2,5,0,0,Copy(Data,1,4));
    17:if(Length(Data)>0)and(Data[1]=#0)then ProcessCommand(Copy(Data,2,MaxInt));
    20:ProcessCommand(Data);
  end;
end;
procedure TNativeRTMP.Pump(WaitMS:Integer);
var Buffer:array[0..65535]of AnsiChar;N,E,P,Reads,Parsed:Integer;Ready:Boolean;
begin
  if FProcessing then Exit;FProcessing:=True;
  try
    P:=1;Parsed:=0;while ParseChunk(P)do begin Inc(Parsed);if Parsed>=4096 then Break;end;if P>1 then Delete(FInput,1,P-1);
    for Reads:=0 to 15 do begin
      Ready:=WaitSocket(False,WaitMS);WaitMS:=0;if not Ready then Break;
      N:=recv(FSocket,Buffer,SizeOf(Buffer),0);if N=0 then raise Exception.Create(Tr('本机 SRS 已断开 RTMP 连接'));
      if N<0 then begin E:=WSAGetLastError;if E=WSAEWOULDBLOCK then Break;raise Exception.Create(Tr('本机 RTMP 接收失败'));end;
      Inc(FReceived,N);if Length(FInput)+N>2*1024*1024 then raise Exception.Create(Tr('RTMP 接收缓冲区过大'));
      E:=Length(FInput);SetLength(FInput,E+N);SetCodePage(FInput,CP_UTF8,False);Move(Buffer,FInput[E+1],N);
      P:=1;while ParseChunk(P)do begin Inc(Parsed);if Parsed>=4096 then Break;end;if P>1 then Delete(FInput,1,P-1);
      if Parsed>=4096 then Break;
    end;
    if(FReceiveWindow>0)and(FReceived-FLastAck>=FReceiveWindow)then begin SendMessage(2,3,0,0,BE32(DWORD(FReceived)));FLastAck:=FReceived;end;
  finally FProcessing:=False;end;
end;
procedure TNativeRTMP.Await(State:Integer);
var Deadline:QWord;
begin
  Deadline:=GetTickCount64+IOTimeout;
  repeat
    CheckCancelled;if((State=1)and FConnectResult)or((State=2)and FCreateResult)or((State=3)and FPublished)then Exit;
    if GetTickCount64>=Deadline then raise Exception.Create(Tr('SRS RTMP 发布握手超时'));Pump(100);
  until False;
end;
procedure TNativeRTMP.Connect(const SPS,PPS:RawByteString);
var Address:TSockAddrIn;Blocking,One,N,Err,ErrLen,I:Integer;Deadline:QWord;C1,Reply,Command,StreamName:RawByteString;Seed:DWORD;
begin
  CheckCancelled;if FSocket<>INVALID_SOCKET then raise Exception.Create(Tr('RTMP 连接已建立'));
  if(Length(SPS)<4)or(PPS='')or((Ord(SPS[1])and 31)<>7)or((Ord(PPS[1])and 31)<>8)or(Length(SPS)>65535)or(Length(PPS)>65535)then raise Exception.Create(Tr('Windows 编码器未提供有效的 H.264 参数'));
  FSPS:=Binary(SPS);FPPS:=Binary(PPS);FSocket:=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);if FSocket=INVALID_SOCKET then raise Exception.Create(Tr('无法创建本机 RTMP 连接'));
  Blocking:=1;if ioctlsocket(FSocket,LongInt(FIONBIO),Blocking)<>0 then raise Exception.Create(Tr('无法配置 RTMP 非阻塞连接'));
  One:=1;setsockopt(FSocket,IPPROTO_TCP,TCP_NODELAY,@One,SizeOf(One));
  FillChar(Address,SizeOf(Address),0);Address.sin_family:=AF_INET;Address.sin_port:=htons(FPort);Address.sin_addr.S_addr:=htonl(INADDR_LOOPBACK);
  N:=WinSock.connect(FSocket,Address,SizeOf(Address));if N<>0 then begin
    if WSAGetLastError<>WSAEWOULDBLOCK then raise Exception.Create(Tr('无法连接本机 SRS 服务'));Deadline:=GetTickCount64+IOTimeout;
    repeat CheckCancelled;if GetTickCount64>=Deadline then raise Exception.Create(Tr('连接本机 SRS 超时'));until WaitSocket(True,100);
    Err:=0;ErrLen:=SizeOf(Err);if(getsockopt(FSocket,SOL_SOCKET,SO_ERROR,@Err,ErrLen)<>0)or(Err<>0)then raise Exception.Create(Tr('无法连接本机 SRS 服务'));
  end;
  // RTMP 1.0 simple handshake: C0/C1, S0/S1/S2, then C2 echoes S1.
  SetLength(C1,1536);SetCodePage(C1,CP_UTF8,False);Seed:=GetTickCount xor GetCurrentThreadID;for I:=1 to Length(C1)do begin Seed:=Seed*1664525+1013904223;C1[I]:=AnsiChar(Seed shr 24);end;
  Command:=Join([BE32(GetTickCount),Bytes([0,0,0,0])]);Move(Command[1],C1[1],8);SendRaw(Join([Bytes([3]),C1]));Reply:=ReceiveExact(3073);
  if Reply[1]<>#3 then raise Exception.Create(Tr('SRS 不支持 RTMP 版本 3'));SendRaw(Copy(Reply,2,1536));
  SendMessage(2,1,0,0,BE32(4096));FOutChunk:=4096;
  Command:=Join([AMFString('connect'),AMFNumber(1),Bytes([3]),
    AMFProperty('app',AMFString(FApp)),AMFProperty('flashVer',AMFString('FMLE/3.0 (compatible; OffWorkCountdown)')),
    AMFProperty('tcUrl',AMFString('rtmp://127.0.0.1:'+IntToStr(FPort)+'/'+FApp)),
    AMFProperty('fpad',Bytes([1,0])),AMFProperty('capabilities',AMFNumber(15)),AMFProperty('audioCodecs',AMFNumber(0)),
    AMFProperty('videoCodecs',AMFNumber(128)),AMFProperty('videoFunction',AMFNumber(1)),AMFProperty('objectEncoding',AMFNumber(0)),Bytes([0,0,9])]);
  SendMessage(3,20,0,0,Command);Await(1);
  SendMessage(3,20,0,0,Join([AMFString('createStream'),AMFNumber(2),Bytes([5])]));Await(2);
  StreamName:=FStream+'?user='+URLValue(FUser)+'&secret='+URLValue(FSecret);
  SendMessage(3,20,FStreamID,0,Join([AMFString('publish'),AMFNumber(0),Bytes([5]),AMFString(StreamName),AMFString('live')]));Await(3);
  SendConfiguration(0);
end;
procedure TNativeRTMP.SendConfiguration(Timestamp:DWORD);
var Body:RawByteString;
begin
  Body:=Join([Bytes([$17,0,0,0,0,1,Ord(FSPS[2]),Ord(FSPS[3]),Ord(FSPS[4]),$ff,$e1]),BE16(Length(FSPS)),FSPS,Bytes([1]),BE16(Length(FPPS)),FPPS]);
  SendMessage(6,9,FStreamID,Timestamp,Body);
end;
procedure TNativeRTMP.SendAccessUnit(const Data:RawByteString;Time100NS:Int64);
var Units:TNALUnits;I,Kind:Integer;Nal,Body:RawByteString;KeyFrame,HasVideo,Changed:Boolean;Timestamp:QWord;
begin
  CheckCancelled;if not FPublished then raise Exception.Create(Tr('RTMP 发布尚未连接'));Pump(0);
  if Time100NS<0 then Timestamp:=0 else Timestamp:=QWord(Time100NS)div 10000;
  if Timestamp<FLastTimestamp then Timestamp:=FLastTimestamp;FLastTimestamp:=Timestamp;
  Units:=SplitNALs(Data);KeyFrame:=False;HasVideo:=False;Changed:=False;Body:='';
  for I:=0 to High(Units)do begin Nal:=Binary(Units[I]);if Nal=''then Continue;Kind:=Ord(Nal[1])and 31;
    if Kind=7 then begin if(Length(Nal)>=4)and(Length(Nal)<=65535)and(Nal<>FSPS)then begin FSPS:=Nal;Changed:=True;end;Continue;end;
    if Kind=8 then begin if(Length(Nal)<=65535)and(Nal<>FPPS)then begin FPPS:=Nal;Changed:=True;end;Continue;end;
    if Kind=9 then Continue;if Kind in[1..5]then HasVideo:=True;if Kind=5 then KeyFrame:=True;
    if Length(Body)+Length(Nal)+9>MaxMessage then raise Exception.Create(Tr('H.264 视频帧过大'));Body:=Join([Body,BE32(Length(Nal)),Nal]);
  end;
  if Changed then SendConfiguration(DWORD(Timestamp));
  if HasVideo then begin
    if KeyFrame then Body:=Join([Bytes([$17,1,0,0,0]),Body])else Body:=Join([Bytes([$27,1,0,0,0]),Body]);
    SendMessage(6,9,FStreamID,DWORD(Timestamp),Body);
  end;
end;
end.
