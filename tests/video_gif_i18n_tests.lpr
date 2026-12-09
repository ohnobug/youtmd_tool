program VideoGIFI18nTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Windows,AppLanguage,NativeVideoReader,VideoGIF,
 WinMediaFoundation;
type TCancel=class function Cancelled:Boolean;end;
const UIWords:array[0..23]of string=(
 '转为 GIF','转换为 GIF…','GIF 效果','开始时间','结束时间','宽度','高度','帧率',
 '颜色（画质）','抖动','循环播放','输出文件夹','选择目录','打开文件夹','导出 GIF',
 '取消导出','再次导出','播放','暂停','就绪','正在导出…','正在取消…','导出完成','已取消导出');
var Checks,I:Integer;L:TAppLanguage;Value,Error,Expected,Source,MissingPath:string;
 Info:TNativeVideoInfo;Options:TVideoGIFOptions;Reader:TNativeVideoReader;Cancel:TCancel;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);end;
function TCancel.Cancelled:Boolean;begin Result:=True;end;
begin
 // Production LCL and DesktopLive initialize their RTL to UTF-8 as well.
 SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);DefaultSystemCodePage:=CP_UTF8;
 Cancel:=TCancel.Create;
 try
  try
   Info:=Default(TNativeVideoInfo);Info.Width:=320;Info.Height:=180;Info.DurationMS:=1000;
   Options:=Default(TVideoGIFOptions);Options.Width:=160;Options.Height:=90;Options.StartMS:=0;Options.EndMS:=1000;Options.FPS:=15;Options.Colors:=256;
   MissingPath:=IncludeTrailingPathDelimiter(GetCurrentDir)+'lib\video-gif\missing-'+IntToStr(GetCurrentProcessID)+'.mp4';
   for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
    SelectApplicationLanguage(LanguageCodes[L]);
    for I:=Low(UIWords)to High(UIWords)do begin
     Value:=Tr(UIWords[I]);Check((Value<>'')and((L=alSimplifiedChinese)or(L=alTraditionalChinese)or(Value<>UIWords[I])),
      'GIF fixed UI text is available in '+LanguageCodes[L]+': '+UIWords[I]);
    end;
    Options.FPS:=0;Check(not ValidateVideoGIFOptions(Info,Options,Error)and(Error=Tr('GIF 帧率必须为 1 到 50。')),
     'actual GIF frame-rate validation returns the selected language '+LanguageCodes[L]);Options.FPS:=15;
    Options.Colors:=63;Check(not ValidateVideoGIFOptions(Info,Options,Error)and(Error=Tr('GIF 颜色数必须为 64、128 或 256。')),
     'actual GIF palette validation returns the selected language '+LanguageCodes[L]);Options.Colors:=256;
    Options.Width:=0;Check(not ValidateVideoGIFOptions(Info,Options,Error)and(Error=Tr('GIF 尺寸超出安全处理范围。')),
     'actual GIF dimensions validation returns the selected language '+LanguageCodes[L]);Options.Width:=160;
    Options.EndMS:=10;Check(not ValidateVideoGIFOptions(Info,Options,Error)and(Error=Tr('请选择有效的视频时段，长度至少为 20 毫秒。')),
     'actual GIF range validation returns the selected language '+LanguageCodes[L]);Options.EndMS:=1000;
    Reader:=nil;Error:='';try Reader:=TNativeVideoReader.Create(MissingPath);except on E:Exception do Error:=E.Message;end;Reader.Free;
    Check(Error=Tr('无法打开视频文件。'),'actual video-reader exception returns the selected language without starting a decoder '+LanguageCodes[L]);
    Error:='';try CheckVideoCancelled(@Cancel.Cancelled);except on E:EVideoCancelled do Error:=E.Message;end;
    Check(Error=Tr('操作已取消。'),'actual cancellation exception returns the selected language '+LanguageCodes[L]);
    Source:=Tr('创建 GIF 编码器');Error:='';try MFCheck(HRESULT($80070005),Source);except on E:Exception do Error:=E.Message;end;
    Check((Pos(Source,Error)>0)and(Pos('0x80070005',Error)>0),'GIF codec operation and HRESULT remain together in the selected language '+LanguageCodes[L]);
    Expected:=TrFormat('无法写入 GIF 文件（错误代码 %d）。',[1234]);
    Check((Pos('1234',Expected)>0)and(Pos('%d',Expected)=0),'GIF output error keeps the original numeric error code '+LanguageCodes[L]);
   end;
   WriteLn('PASS ',Checks,' seven-language GIF labels and actual native exceptions; no GUI or codecs started');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Cancel.Free;end;
end.
