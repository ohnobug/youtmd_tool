unit QRDecoder;
{$mode objfpc}{$H+}{$codepage utf8}{$packrecords c}{$pointermath on}
interface
uses AppLanguage, Types,Graphics;
const
  MaxQRImagePixels=32*1024*1024;
  MaxQRImageDimension=16384;
type
  TQRCodeResult=record
    Text:UTF8String;
    Bounds:TRect;
    Corners:array[0..3]of TPoint;
  end;
  TQRCodeResults=array of TQRCodeResult;
// True means processing completed; an empty array means no readable QR code.
// False clears Results and describes a component, resource or input failure.
// Bitmap belongs to the calling UI thread. No screen/clipboard/network is read.
function DecodeQRCode(Image:Graphics.TBitmap;out Results:TQRCodeResults;out Error:string):Boolean;
// Pixels points at the visual top-left BGRA pixel. Stride is the signed byte
// distance to the next visual row. Alpha is ignored (GDI captures may use 0).
// Caller owns an immutable buffer covering all rows until this call returns.
// This entry uses no LCL objects and may run concurrently on worker threads.
function DecodeQRCodeBGRA(Pixels:Pointer;Width,Height,Stride:Integer;
  out Results:TQRCodeResults;out Error:string):Boolean;
implementation
uses Windows,SysUtils,Math,IntfGraphics,FPImage;
const
  QRLibraryName='QRCodeNative.dll';
  MaxQRInputBytes=256*1024*1024;
  MaxPayload=8896;
  MaxBitmap=3917;
type
  TQuircPoint=record X,Y:LongInt;end;
  TQuircCode=record Corners:array[0..3]of TQuircPoint;Size:LongInt;Bitmap:array[0..MaxBitmap-1]of Byte;end;
  TQuircData=record
    Version,ECC,Mask,DataType:LongInt;Payload:array[0..MaxPayload-1]of Byte;
    PayloadLength:LongInt;ECI:Cardinal;
  end;
  TNew=function:Pointer;cdecl;
  TDestroy=procedure(Q:Pointer);cdecl;
  TResize=function(Q:Pointer;W,H:LongInt):LongInt;cdecl;
  TBegin=function(Q:Pointer;W,H:PLongInt):PByte;cdecl;
  TEnd=procedure(Q:Pointer);cdecl;
  TCount=function(Q:Pointer):LongInt;cdecl;
  TExtract=procedure(Q:Pointer;Index:LongInt;out Code:TQuircCode);cdecl;
  TDecode=function(const Code:TQuircCode;out Data:TQuircData):LongInt;cdecl;
  TFlip=procedure(var Code:TQuircCode);cdecl;
  TABI=function:LongInt;cdecl;
  TQRAPI=record
    Handle:HMODULE;NewContext:TNew;DestroyContext:TDestroy;Resize:TResize;
    BeginImage:TBegin;EndImage:TEnd;Count:TCount;Extract:TExtract;Decode:TDecode;Flip:TFlip;
  end;
var API:TQRAPI;LoaderGuard:TRTLCriticalSection;

function EnsureLibrary(out Error:string):Boolean;
var Path,Folder:UnicodeString;N:DWORD;A:TQRAPI;ABI,CodeSize,DataSize:TABI;Attempt:Integer;
begin
  Result:=False;Error:='';EnterCriticalSection(LoaderGuard);
  try
    if API.Handle<>0 then Exit(True);
    SetLength(Folder,32768);N:=GetModuleFileNameW(0,PWideChar(Folder),Length(Folder));
    if(N=0)or(N>=DWORD(Length(Folder)))then begin Error:=Tr('无法定位离线二维码组件。');Exit;end;
    SetLength(Folder,N);N:=Length(Folder);while(N>0)and(Folder[N]<>'\')do Dec(N);SetLength(Folder,N);
    FillChar(A,SizeOf(A),0);
    for Attempt:=0 to 1 do begin
      if Attempt=0 then Path:=Folder+UnicodeString(QRLibraryName)
      else Path:=Folder+UnicodeString('runtime\qr\'+QRLibraryName);
      // Absolute own-installation paths only; neither CWD nor PATH is searched.
      A.Handle:=LoadLibraryExW(PWideChar(Path),0,$00000100 or $00000800);
      if A.Handle<>0 then Break;
    end;
    if A.Handle=0 then begin Error:=Tr('缺少离线二维码组件 QRCodeNative.dll，请重新解压完整程序。');Exit;end;
    Pointer(A.NewContext):=GetProcAddress(A.Handle,'quirc_new');Pointer(A.DestroyContext):=GetProcAddress(A.Handle,'quirc_destroy');
    Pointer(A.Resize):=GetProcAddress(A.Handle,'quirc_resize');Pointer(A.BeginImage):=GetProcAddress(A.Handle,'quirc_begin');
    Pointer(A.EndImage):=GetProcAddress(A.Handle,'quirc_end');Pointer(A.Count):=GetProcAddress(A.Handle,'quirc_count');
    Pointer(A.Extract):=GetProcAddress(A.Handle,'quirc_extract');Pointer(A.Decode):=GetProcAddress(A.Handle,'quirc_decode');Pointer(A.Flip):=GetProcAddress(A.Handle,'quirc_flip');
    Pointer(ABI):=GetProcAddress(A.Handle,'owc_qr_abi_version');Pointer(CodeSize):=GetProcAddress(A.Handle,'owc_qr_code_size');Pointer(DataSize):=GetProcAddress(A.Handle,'owc_qr_data_size');
    if not Assigned(A.NewContext)or not Assigned(A.DestroyContext)or not Assigned(A.Resize)
      or not Assigned(A.BeginImage)or not Assigned(A.EndImage)or not Assigned(A.Count)
      or not Assigned(A.Extract)or not Assigned(A.Decode)or not Assigned(A.Flip)
      or not Assigned(ABI)or not Assigned(CodeSize)or not Assigned(DataSize)then begin
      FreeLibrary(A.Handle);Error:=Tr('离线二维码组件不完整，请重新解压完整程序。');Exit;
    end;
    if(ABI()<>1)or(CodeSize()<>SizeOf(TQuircCode))or(DataSize()<>SizeOf(TQuircData))then begin
      FreeLibrary(A.Handle);Error:=Tr('离线二维码组件版本不匹配，请重新解压完整程序。');Exit;
    end;
    API:=A;Result:=True;
  finally LeaveCriticalSection(LoaderGuard);end;
end;
function ValidDimensions(W,H:Integer;out Error:string):Boolean;
begin
  Error:='';Result:=False;
  if(W<=0)or(H<=0)then begin Error:=Tr('没有可识别的图像。');Exit;end;
  if(W>MaxQRImageDimension)or(H>MaxQRImageDimension)or(Int64(W)*H>MaxQRImagePixels)then begin
    Error:=Tr('图像过大，请先裁剪到二维码附近再识别。');Exit;
  end;Result:=True;
end;
function BeginRecognition(W,H:Integer;out Q:Pointer;out Gray:PByte;out Error:string):Boolean;
begin
  Q:=nil;Gray:=nil;Result:=False;if not EnsureLibrary(Error)then Exit;
  Q:=API.NewContext();if Q=nil then begin Error:=Tr('内存不足，无法识别二维码。');Exit;end;
  if API.Resize(Q,W,H)<>0 then begin API.DestroyContext(Q);Q:=nil;Error:=Tr('内存不足，无法处理这张图像。');Exit;end;
  Gray:=API.BeginImage(Q,nil,nil);if Gray=nil then begin API.DestroyContext(Q);Q:=nil;Error:=Tr('无法准备二维码图像。');Exit;end;
  Result:=True;
end;
function ConvertBytes(const Bytes:RawByteString;Codepage:Cardinal;out Text:UTF8String):Boolean;
var Wide:UnicodeString;N:Integer;Flags:DWORD;
begin
  Text:='';if Length(Bytes)=0 then Exit(True);Flags:=MB_ERR_INVALID_CHARS;
  N:=MultiByteToWideChar(Codepage,Flags,PAnsiChar(Bytes),Length(Bytes),nil,0);
  if(N=0)and(GetLastError=ERROR_INVALID_FLAGS)then begin Flags:=0;N:=MultiByteToWideChar(Codepage,Flags,PAnsiChar(Bytes),Length(Bytes),nil,0);end;
  Result:=N>0;if not Result then Exit;SetLength(Wide,N);
  Result:=MultiByteToWideChar(Codepage,Flags,PAnsiChar(Bytes),Length(Bytes),PWideChar(Wide),N)=N;
  if Result then Text:=UTF8Encode(Wide);
end;
function PayloadText(const Data:TQuircData):UTF8String;
var Bytes:RawByteString;CP:Cardinal;I,U,L:Integer;Wide:UnicodeString;Valid:Boolean;
begin
  SetString(Bytes,PAnsiChar(@Data.Payload[0]),Data.PayloadLength);CP:=0;Valid:=False;
  if(Data.ECI=0)and(Data.DataType=8)then CP:=932
  else case Data.ECI of
    1,3:CP:=28591;2:CP:=437;4..11:CP:=28590+Data.ECI-2;
    13:CP:=874;15:CP:=28603;17:CP:=28605;20:CP:=932;
    21:CP:=1250;22:CP:=1251;23:CP:=1252;24:CP:=1256;
    26:CP:=CP_UTF8;27,170:CP:=20127;28:CP:=950;29:CP:=54936;30:CP:=51949;
  end;
  if Data.ECI=25 then begin
    Valid:=Length(Bytes)mod 2=0;SetLength(Wide,Length(Bytes)div 2);I:=1;
    while Valid and(I<=Length(Wide))do begin
      U:=(Byte(Bytes[I*2-1])shl 8)or Byte(Bytes[I*2]);Wide[I]:=WideChar(U);
      if(U>=$D800)and(U<=$DBFF)then begin
        if I=Length(Wide)then begin Valid:=False;Break;end;
        L:=(Byte(Bytes[I*2+1])shl 8)or Byte(Bytes[I*2+2]);if(L<$DC00)or(L>$DFFF)then begin Valid:=False;Break;end;
        Inc(I);Wide[I]:=WideChar(L);
      end else if(U>=$DC00)and(U<=$DFFF)then Valid:=False;
      Inc(I);
    end;
    if Valid then Result:=UTF8Encode(Wide);
  end else if CP<>0 then Valid:=ConvertBytes(Bytes,CP,Result)
  else if Data.ECI=0 then begin
    // Common Chinese QR encoders omit ECI: prefer valid UTF8, then GB18030.
    Valid:=ConvertBytes(Bytes,CP_UTF8,Result);if not Valid then Valid:=ConvertBytes(Bytes,54936,Result);
    if not Valid then Valid:=ConvertBytes(Bytes,28591,Result);
  end;
  if Valid then for I:=1 to Length(Result)do if(Byte(Result[I])<32)and not(Result[I]in[#9,#10,#13])then begin Valid:=False;Break;end;
  if not Valid then begin
    // QR payloads may be binary. Display their complete bytes as explicit hex,
    // never a lossy ANSI replacement or a truncated NUL-terminated string.
    Result:='HEX: ';for I:=1 to Length(Bytes)do begin if I>1 then Result:=Result+' ';Result:=Result+UTF8String(IntToHex(Byte(Bytes[I]),2));end;
  end;
end;
procedure CollectResults(Q:Pointer;W,H:Integer;out Results:TQRCodeResults);
var Count,I,J,N,Err:Integer;Code:TQuircCode;Data:TQuircData;R:TQRCodeResult;Temp:TQRCodeResult;
begin
  SetLength(Results,0);Count:=API.Count(Q);if Count<0 then raise Exception.Create(Tr('无效的二维码识别结果'));
  for I:=0 to Math.Min(Count,64)-1 do begin
    FillChar(Code,SizeOf(Code),0);FillChar(Data,SizeOf(Data),0);API.Extract(Q,I,Code);Err:=API.Decode(Code,Data);
    if Err<>0 then begin API.Flip(Code);Err:=API.Decode(Code,Data);end;
    if(Err<>0)or(Data.PayloadLength<0)or(Data.PayloadLength>MaxPayload)then Continue;
    R.Text:=PayloadText(Data);R.Bounds:=Types.Rect(W,H,0,0);
    for J:=0 to 3 do begin
      R.Corners[J]:=Types.Point(Math.EnsureRange(Code.Corners[J].X,0,W-1),Math.EnsureRange(Code.Corners[J].Y,0,H-1));
      R.Bounds.Left:=Math.Min(R.Bounds.Left,R.Corners[J].X);R.Bounds.Top:=Math.Min(R.Bounds.Top,R.Corners[J].Y);
      R.Bounds.Right:=Math.Max(R.Bounds.Right,R.Corners[J].X+1);R.Bounds.Bottom:=Math.Max(R.Bounds.Bottom,R.Corners[J].Y+1);
    end;
    N:=Length(Results);SetLength(Results,N+1);Results[N]:=R;
  end;
  // Stable visual order; identical texts in different places remain distinct.
  for I:=1 to High(Results)do begin Temp:=Results[I];J:=I-1;
    while(J>=0)and((Results[J].Bounds.Top>Temp.Bounds.Top)or((Results[J].Bounds.Top=Temp.Bounds.Top)and(Results[J].Bounds.Left>Temp.Bounds.Left)))do begin Results[J+1]:=Results[J];Dec(J);end;
    Results[J+1]:=Temp;
  end;
end;
procedure FinishRecognition(Q:Pointer;W,H:Integer;out Results:TQRCodeResults);
var Gray:PByte;I,Total:Integer;
begin
  API.EndImage(Q);CollectResults(Q,W,H,Results);
  if Length(Results)=0 then begin
    Gray:=API.BeginImage(Q,nil,nil);Total:=W*H;for I:=0 to Total-1 do Gray[I]:=255-Gray[I];
    API.EndImage(Q);CollectResults(Q,W,H,Results);
  end;
end;
function DecodeQRCodeBGRA(Pixels:Pointer;Width,Height,Stride:Integer;
  out Results:TQRCodeResults;out Error:string):Boolean;
var Q:Pointer;Gray,Row:PByte;X,Y,Offset:Integer;
begin
  SetLength(Results,0);Error:='';Result:=False;Q:=nil;
  if not ValidDimensions(Width,Height,Error)then Exit;
  if(Pixels=nil)or(Abs(Int64(Stride))<Int64(Width)*4)or(Abs(Int64(Stride))*Height>MaxQRInputBytes)then begin Error:=Tr('图像像素缓冲区无效。');Exit;end;
  try
    try
      if not BeginRecognition(Width,Height,Q,Gray,Error)then Exit;
      for Y:=0 to Height-1 do begin Row:=PByte(Pixels);
        if Stride>=0 then Inc(Row,PtrUInt(Y)*PtrUInt(Stride))else Dec(Row,PtrUInt(Y)*PtrUInt(-Int64(Stride)));Offset:=Y*Width;
        for X:=0 to Width-1 do begin Gray[Offset+X]:=(77*Row[2]+150*Row[1]+29*Row[0])shr 8;Inc(Row,4);end;
      end;
      FinishRecognition(Q,Width,Height,Results);Result:=True;
    except on E:Exception do begin SetLength(Results,0);Error:=Tr('二维码识别失败：')+E.Message;end;end;
  finally if Q<>nil then API.DestroyContext(Q);end;
end;
function DecodeQRCode(Image:Graphics.TBitmap;out Results:TQRCodeResults;out Error:string):Boolean;
var Intf:TLazIntfImage;Color:TFPColor;Q:Pointer;Gray:PByte;X,Y,V:Integer;
begin
  SetLength(Results,0);Result:=False;Error:='';Q:=nil;Intf:=nil;
  if Image=nil then begin Error:=Tr('没有可识别的图像。');Exit;end;
  if not ValidDimensions(Image.Width,Image.Height,Error)then Exit;
  try
    try
      if not BeginRecognition(Image.Width,Image.Height,Q,Gray,Error)then Exit;
      Intf:=Image.CreateIntfImage;
      for Y:=0 to Image.Height-1 do for X:=0 to Image.Width-1 do begin
        Color:=Intf.Colors[X,Y];V:=(77*Color.Red+150*Color.Green+29*Color.Blue)shr 16;
        V:=(V*Color.Alpha+255*(65535-Color.Alpha)+32767)div 65535;
        if Intf.Masked[X,Y]then V:=255;Gray[Y*Image.Width+X]:=V;
      end;
      FinishRecognition(Q,Image.Width,Image.Height,Results);Result:=True;
    except on E:Exception do begin SetLength(Results,0);Error:=Tr('二维码识别失败：')+E.Message;end;end;
  finally Intf.Free;if Q<>nil then API.DestroyContext(Q);end;
end;
initialization
  InitCriticalSection(LoaderGuard);
finalization
  // Keep the cached DLL loaded until process teardown. Every invocation owns
  // and destroys its own context; there is no mutable decoder shared by jobs.
  DoneCriticalSection(LoaderGuard);
end.
