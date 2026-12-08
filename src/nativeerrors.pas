unit NativeErrors;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Windows;
function FrameRateRangeError(FPS,Maximum:Integer):string;
function EncoderConfigurationError(Width,Height,FPS:Integer):string;
function MediaOperationError(const Operation:string;HR:HRESULT):string;
function TranslateNativeError(const MessageText,SourceLanguageCode:string):string;
function NativeExceptionMessage(E:Exception):string;
implementation
uses AppLanguage;
function FrameRateRangeError(FPS,Maximum:Integer):string;
begin Result:=TrFormat('帧率 %d FPS 无效，允许范围为 1 到 %d FPS。',[FPS,Maximum]);end;
function EncoderConfigurationError(Width,Height,FPS:Integer):string;
begin Result:=TrFormat('无法配置 Windows H.264 编码器（%dx%d，%d FPS）。当前编码器可能不支持此组合，请降低帧率或缩小区域。',[Width,Height,FPS]);end;
function MediaOperationError(const Operation:string;HR:HRESULT):string;
begin
 // Independent lines keep the operation and HRESULT translatable even when a
 // worker's captured error is displayed after the user changes UI language.
 Result:=Operation+LineEnding+TrFormat('视频处理失败（错误代码 0x%s）。',[IntToHex(DWORD(HR),8)]);
end;
function TranslateNativeError(const MessageText,SourceLanguageCode:string):string;
var Lines:TStringList;Source,L:TAppLanguage;I:Integer;Original,Translated:string;
begin
 Result:='';if MessageText=''then Exit;
 Source:=ResolveLanguage(SourceLanguageCode,$0804);Lines:=TStringList.Create;
 try
  Lines.Text:=MessageText;
  for I:=0 to Lines.Count-1 do begin
   Original:=Lines[I];Translated:=TrFrom(Original,Source);
   // An error can span a language switch between two independent Tr calls.
   // Resolve known system fragments only; unknown paths/codes stay verbatim.
   if(Translated=Original)and(Source<>CurrentLanguage)then for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
    Translated:=TrFrom(Original,L);if Translated<>Original then Break;
   end;
   if I>0 then Result:=Result+LineEnding;Result:=Result+Translated;
  end;
 finally Lines.Free;end;
end;
function NativeExceptionMessage(E:Exception):string;
begin
 if SameText(E.ClassName,'ENativeClipboardError')then Exit(TranslateNativeError(E.Message,CurrentLanguageCode));
 if E is EOSError then Exit(TrFormat('系统操作失败（错误代码 %d）。',[EOSError(E).ErrorCode]));
 if E is EInOutError then Exit(TrFormat('文件读写失败（错误代码 %d），请检查路径和访问权限。',[EInOutError(E).ErrorCode]));
 if E is EStreamError then Exit(Tr('文件读写失败，请检查文件和可用空间。'));
 if E is EAccessViolation then Exit(Tr('程序访问内存失败，请重新启动程序。'));
 if E is EDivByZero then Exit(Tr('计算发生除零错误，请重新启动程序。'));
 if E is EOutOfMemory then Exit(Tr('内存不足，请关闭部分程序后重试。'));
 if E is EInvalidOp then Exit(Tr('计算结果无效，请重新启动程序。'));
 if SameText(E.ClassName,'EProcess')then Exit(Tr('无法启动直播组件，请检查组件文件和访问权限。'));
 Result:=TranslateNativeError(E.Message,CurrentLanguageCode);
end;
end.
