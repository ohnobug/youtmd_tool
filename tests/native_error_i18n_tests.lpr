program NativeErrorI18nTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Windows,Types,fpjson,jsonparser,AppLanguage,NativeErrors,
 VideoTiming,WinMediaFoundation,NativeH264,ToolsConfig,LiveClient,NativeClipboardText;
type
 TStart=function(Config:PWideChar):LongInt;stdcall;
 TStop=procedure;stdcall;
 TInfo=function(Buffer:PWideChar;Capacity:LongWord):LongWord;stdcall;
 TLanguage=procedure(Language:PWideChar);stdcall;
var OldProfile,Base,MessageText,Cached,Expected,Path,BeforeLanguage:string;Count,I:Integer;
 L,Source:TAppLanguage;API:TClipboardTextAPI;C:TDesktopToolsConfig;Controller:TLiveController;
 Module:HMODULE;Start:TStart;Stop:TStop;Info:TInfo;Language:TLanguage;O,Data:TJSONObject;Text:UnicodeString;Writer:TMFVideoWriter;Encoder:TNativeH264Encoder;Failure:EOSError;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Count);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
function RefuseOpen(Owner:HWND):BOOL;stdcall;
begin SetLastError(ERROR_ACCESS_DENIED);Result:=False;end;
function Snapshot:TJSONObject;
var N:LongWord;Buffer:UnicodeString;
begin N:=Info(nil,0);Check((N>=2)and(N<100000),'DLL status has a bounded UTF-16 size');SetLength(Buffer,N);Info(PWideChar(Buffer),N);SetLength(Buffer,N-1);Result:=TJSONObject(GetJSON(UTF8Encode(Buffer)));end;
begin
 SetMultiByteConversionCodePage(CP_UTF8);SetMultiByteRTLFileSystemCodePage(CP_UTF8);DefaultSystemCodePage:=CP_UTF8;
 OldProfile:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');Base:=ExpandFileName('lib\native-error-i18n\profile-'+IntToStr(GetCurrentProcessID)+'-'+IntToStr(GetTickCount64));ForceDirectories(Base);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));Controller:=nil;Module:=0;Writer:=nil;Encoder:=nil;
 try
  try
   API:=SystemClipboardTextAPI;API.Open:=@RefuseOpen;
   for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
    SelectApplicationLanguage(LanguageCodes[L]);MessageText:='';
    try VideoFrameTime(0,0);except on E:EConvertError do MessageText:=E.Message;end;
    Check(MessageText=FrameRateRangeError(0,240),'actual scheduler error uses the selected language '+LanguageCodes[L]);
    Check((Pos('0 FPS',MessageText)>0)and(Pos('240 FPS',MessageText)>0),'scheduler error preserves requested and maximum FPS '+LanguageCodes[L]);
    if L<>alSimplifiedChinese then Check(MessageText<>'帧率 0 FPS 无效，允许范围为 1 到 240 FPS。','scheduler error body is translated, not just its title '+LanguageCodes[L]);
    MessageText:='';try Writer:=TMFVideoWriter.Create(Base+'\never-created.mp4',320,240,0,1000000);except on E:Exception do MessageText:=E.Message;end;
    Check((Writer=nil)and(MessageText=Tr('请检查帧率设置。')),'actual MP4 constructor validation is localized before any encoding '+LanguageCodes[L]);
    MessageText:='';try Encoder:=TNativeH264Encoder.Create(320,240,0,1000000,nil);except on E:Exception do MessageText:=E.Message;end;
    Check((Encoder=nil)and(MessageText=Tr('请检查帧率设置。')),'actual streaming encoder validation is localized '+LanguageCodes[L]);
    MessageText:='';try MFCheck(HRESULT($C00D36B4),EncoderConfigurationError(1920,1080,240));except on E:Exception do MessageText:=E.Message;end;
    Check((Pos('1920x1080',MessageText)>0)and(Pos('240 FPS',MessageText)>0)and(Pos('0xC00D36B4',MessageText)>0),'real MFCheck preserves resolution FPS and HRESULT '+LanguageCodes[L]);
    Check(MessageText=MediaOperationError(EncoderConfigurationError(1920,1080,240),HRESULT($C00D36B4)),'codec explanation and HRESULT line use one language '+LanguageCodes[L]);
    Source:=L;Cached:=MessageText;
    for I:=Ord(Low(TAppLanguage))to Ord(High(TAppLanguage))do begin
     SelectApplicationLanguage(LanguageCodes[TAppLanguage(I)]);
     Expected:=MediaOperationError(EncoderConfigurationError(1920,1080,240),HRESULT($C00D36B4));
     Check(TranslateNativeError(Cached,LanguageCodes[Source])=Expected,'cached codec error fully follows a language change '+LanguageCodes[Source]+' to '+CurrentLanguageCode);
    end;
    SelectApplicationLanguage(LanguageCodes[L]);MessageText:='';
    try WriteClipboardTextUsing(777,'synthetic text',API);except on E:ENativeClipboardError do begin MessageText:=NativeExceptionMessage(E);Check(E.ErrorCode=ERROR_ACCESS_DENIED,'native clipboard exception preserves the actual OS error code '+LanguageCodes[L]);end;end;
    Check(MessageText=Format(Tr('剪贴板操作失败（%s，错误代码 %d）。'),['OpenClipboard',5]),'actual refused clipboard operation uses a translated explanation with its API identifier '+LanguageCodes[L]);
    Check(TranslateNativeError('NetStream.Publish.BadName'+LineEnding+'D:\資料\Save.png',LanguageCodes[L])='NetStream.Publish.BadName'+LineEnding+'D:\資料\Save.png','protocol codes and user paths stay verbatim '+LanguageCodes[L]);
    Failure:=EOSError.Create('Access is denied');try Failure.ErrorCode:=5;
     Check(NativeExceptionMessage(Failure)=TrFormat('系统操作失败（错误代码 %d）。',[5]),'system-language OS details are replaced by a localized explanation with their numeric code '+LanguageCodes[L]);
    finally Failure.Free;end;
   end;
   Path:=ExtractFilePath(ParamStr(0))+'DesktopLive.dll';Module:=LoadLibraryW(PWideChar(UTF8Decode(Path)));Check(Module<>0,'a separate real DLL RTL is loaded from the isolated test directory');
   Pointer(Start):=GetProcAddress(Module,'Live_Start');Pointer(Stop):=GetProcAddress(Module,'Live_Stop');Pointer(Info):=GetProcAddress(Module,'Live_GetInfo');Pointer(Language):=GetProcAddress(Module,'Live_SetLanguage');
   Check(Assigned(Start)and Assigned(Stop)and Assigned(Info)and Assigned(Language),'old DLL ABI remains present and optional language synchronization is exported');
   for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
    SelectApplicationLanguage(LanguageCodes[L]);Text:='zh-CN';Language(PWideChar(Text));
    O:=TJSONObject.Create(['language',LanguageCodes[L],'root',Base,'session',Base+'\never-started','width',0,'height',0]);
    try Text:=UTF8Decode(O.AsJSON);Check(Start(PWideChar(Text))=0,'invalid geometry is rejected before sockets processes or capture '+LanguageCodes[L]);finally O.Free;end;
    Data:=Snapshot;try
     Check((Data.Get('language','')=LanguageCodes[L])and(Data.Get('errorLanguage','')=LanguageCodes[L]),'Start language parameter initializes the independent DLL '+LanguageCodes[L]);
     Check(Data.Get('error','')=Tr('直播参数无效，请检查区域、帧率、端口和人数上限。'),'the actual DLL error body is localized '+LanguageCodes[L]);
     Check((Data.Get('state',0)=-1)and(TJSONArray(Data.Find('processes')).Count=0),'rejected configuration never creates a publisher or child process '+LanguageCodes[L]);
    finally Data.Free;end;
   end;
   SelectApplicationLanguage('zh-CN');C:=LoadToolsConfig;C.LiveFPS:=0;Controller:=TLiveController.Create;MessageText:='';
   try Controller.Start(Types.Rect(0,0,0,0),C);except on E:Exception do MessageText:=E.Message;end;
   Check(Pos(Tr('直播参数无效，请检查区域、帧率、端口和人数上限。'),MessageText)>0,'real client startup displays the translated DLL detail rather than only a generic heading');
   for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
    SelectApplicationLanguage(LanguageCodes[L]);Data:=Controller.Info;
    try Check((Data.Get('state',0)=-1)and(Data.Get('language','')=LanguageCodes[L])and
     (Data.Get('error','')=Tr('直播参数无效，请检查区域、帧率、端口和人数上限。')),'changing the client language relocalizes cached DLL errors without restarting it '+LanguageCodes[L]);
    finally Data.Free;end;
   end;
   Check(not DirectoryExists(Base+'\never-started'),'rejected direct DLL settings do not create a session directory');
   WriteLn('PASS ',Count,' actual native errors and independent DLL language checks');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally Writer.Free;Encoder.Free;Controller.Free;if Module<>0 then begin if Assigned(Stop)then Stop;FreeLibrary(Module);end;
  SelectApplicationLanguage('zh-CN');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(OldProfile)));
 end;
end.
