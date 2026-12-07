unit ShareQREncoder;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, SysUtils;
type
 TShareQR=record Size:Integer;Modules:TBytes;end;
function EncodeShareQRCode(const URL:string):TShareQR;
function ShareQRCodeSVG(const URL:string):UTF8String;
implementation
uses FPQRCodeGen;
function EncodeShareQRCode(const URL:string):TShareQR;
var QR:TQRCodeGenerator;X,Y:Integer;
begin
 Result.Size:=0;Result.Modules:=nil;
 if(URL='')or(Length(URL)>2048)or(Pos(#0,URL)>0)then raise EConvertError.Create(Tr('地址过长或无效，请复制链接打开。'));
 QR:=TQRCodeGenerator.Create;
 try
  QR.ErrorCorrectionLevel:=EccMEDIUM;QR.BoostErrorCorrectionLevel:=True;QR.Generate(UTF8String(URL));Result.Size:=QR.Size;
  if Result.Size<21 then raise EConvertError.Create(Tr('无法生成访问二维码。'));
  SetLength(Result.Modules,Result.Size*Result.Size);
  for Y:=0 to Result.Size-1 do for X:=0 to Result.Size-1 do Result.Modules[Y*Result.Size+X]:=Ord(QR.Bits[X,Y]);
 finally QR.Free;end;
end;
function ShareQRCodeSVG(const URL:string):UTF8String;
var QR:TShareQR;X,Y:Integer;Path,Side:string;
begin
 QR:=EncodeShareQRCode(URL);Path:='';Side:=IntToStr(QR.Size+8);
 for Y:=0 to QR.Size-1 do for X:=0 to QR.Size-1 do if QR.Modules[Y*QR.Size+X]<>0 then
  Path:=Path+'M'+IntToStr(X+4)+' '+IntToStr(Y+4)+'h1v1h-1z';
 // Only integer module coordinates enter the SVG; URL data is never markup.
 Result:=UTF8String('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 '+Side+' '+Side+'" shape-rendering="crispEdges"><rect width="100%" height="100%" fill="white"/><path d="'+Path+'" fill="black"/></svg>');
end;
end.
