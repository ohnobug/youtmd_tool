unit NativeOCR;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Windows,Graphics;
type
  TOCRRecognize=function(Pixels:Pointer;Width,Height,Stride:LongInt;Models:PWideChar;Cancel:PLongInt;out JSON:PAnsiChar):LongInt;cdecl;
  TOCRFree=procedure(JSON:PAnsiChar);cdecl;
  TOCRShutdown=procedure;cdecl;
  TNativeOCRRuntime=class
  private
    FLibrary:HMODULE;
    FRecognize:TOCRRecognize;
    FFree:TOCRFree;
    FShutdown:TOCRShutdown;
    FModels:UnicodeString;
  public
    constructor Create(const Root:string);
    destructor Destroy;override;
  end;
  TNativeOCRJob=class(TThread)
  private
    FRuntime:TNativeOCRRuntime;
    FPixels:TBytes;
    FWidth,FHeight,FCancelled,FDone:LongInt;
    FJSON:string;
  protected
    procedure Execute;override;
  public
    constructor Create(Runtime:TNativeOCRRuntime;Image:TBitmap);
    destructor Destroy;override;
    procedure Cancel;
    function Done:Boolean;
    property JSON:string read FJSON;
  end;
implementation
uses IntfGraphics,FPImage,fpjson;
constructor TNativeOCRRuntime.Create(const Root:string);
type TVersion=function:LongInt;cdecl;
var Path:UnicodeString;Version:TVersion;
begin
  inherited Create;
  Path:=UTF8Decode(IncludeTrailingPathDelimiter(Root)+'runtime\ocr\YoutmdOCR.dll');
  FLibrary:=LoadLibraryExW(PWideChar(Path),0,$00000100 or $00001000);
  if FLibrary=0 then raise Exception.Create('Cannot load native OCR DLL: '+SysErrorMessage(GetLastError));
  Pointer(Version):=GetProcAddress(FLibrary,'YoutmdOCRVersion');
  Pointer(FRecognize):=GetProcAddress(FLibrary,'YoutmdOCRRecognize');Pointer(FFree):=GetProcAddress(FLibrary,'YoutmdOCRFree');
  Pointer(FShutdown):=GetProcAddress(FLibrary,'YoutmdOCRShutdown');
  if not Assigned(Version)or not Assigned(FRecognize)or not Assigned(FFree)or not Assigned(FShutdown)then raise Exception.Create('Native OCR exports are missing');
  if Version()<>1 then raise Exception.Create('Incompatible native OCR ABI');
  FModels:=UTF8Decode(IncludeTrailingPathDelimiter(Root)+'runtime\ocr\models');
end;
destructor TNativeOCRRuntime.Destroy;
begin
  if Assigned(FShutdown)then FShutdown;
  if FLibrary<>0 then FreeLibrary(FLibrary);inherited Destroy;
end;
constructor TNativeOCRJob.Create(Runtime:TNativeOCRRuntime;Image:TBitmap);
var Data:TLazIntfImage;X,Y:Integer;C:TFPColor;P:PByte;
begin
  inherited Create(True);FreeOnTerminate:=False;FRuntime:=Runtime;
  FWidth:=Image.Width;FHeight:=Image.Height;
  if(FWidth<1)or(FHeight<1)or(FWidth>16384)or(FHeight>16384)or(Int64(FWidth)*FHeight>100000000)then raise Exception.Create('Invalid OCR bitmap');
  // Snapshot on the GUI thread. The worker never accesses a window or bitmap,
  // so closing/cropping the editor cannot invalidate its inference input.
  SetLength(FPixels,SizeInt(FWidth)*FHeight*4);Data:=Image.CreateIntfImage;
  try
    P:=@FPixels[0];
    for Y:=0 to FHeight-1 do for X:=0 to FWidth-1 do begin
      C:=Data.Colors[X,Y];P[0]:=C.Blue shr 8;P[1]:=C.Green shr 8;P[2]:=C.Red shr 8;P[3]:=255;Inc(P,4);
    end;
  finally Data.Free;end;
  Start;
end;
procedure TNativeOCRJob.Execute;
var ResultJSON:PAnsiChar;Error:TJSONObject;
begin
  ResultJSON:=nil;
  try
    try
      FRuntime.FRecognize(@FPixels[0],FWidth,FHeight,FWidth*4,PWideChar(FRuntime.FModels),@FCancelled,ResultJSON);
      if ResultJSON=nil then raise Exception.Create('Native OCR returned no result');
      SetString(FJSON,ResultJSON,StrLen(ResultJSON));SetCodePage(RawByteString(FJSON),CP_UTF8,False);
    except on E:Exception do begin
      Error:=TJSONObject.Create;try Error.Add('ok',False);Error.Add('error',E.Message);FJSON:=Error.AsJSON;finally Error.Free;end;
    end;end;
  finally
    if ResultJSON<>nil then FRuntime.FFree(ResultJSON);
    FPixels:=nil;InterlockedExchange(FDone,1);
  end;
end;
function TNativeOCRJob.Done:Boolean;
begin Result:=InterlockedCompareExchange(FDone,0,0)<>0;end;
procedure TNativeOCRJob.Cancel;
begin InterlockedExchange(FCancelled,1);end;
destructor TNativeOCRJob.Destroy;
begin Cancel;if not Suspended then WaitFor;inherited Destroy;end;
end.
