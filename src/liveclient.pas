unit LiveClient;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Windows, Classes, SysUtils, Types, fpjson, jsonparser, ToolsConfig;
type
  TLiveController=class
  private
    FLibrary:HMODULE;
    FState:Integer;
    FStart:function(Config:PWideChar):LongInt; stdcall;
    FStop:procedure; stdcall;
    FPoll:function:LongInt; stdcall;
    FInfo:function(Buffer:PWideChar; Capacity:LongWord):LongWord; stdcall;
    FControl:procedure(Allowed:LongBool);stdcall;
    FPaste:procedure(Allowed:LongBool);stdcall;
    FShareLink:procedure(URL:PWideChar;Available:LongBool);stdcall;
    FLanguage:procedure(Language:PWideChar);stdcall;
    FLastLanguage:string;
    FShareURL:string;FShareAvailable:Boolean;
    procedure Load;
    procedure SyncLanguage;
  public
    destructor Destroy; override;
    procedure Start(const Bounds:TRect; const Config:TDesktopToolsConfig);
    procedure Stop;
    function Poll:Integer;
    function Info:TJSONObject;
    function Active:Boolean;
    procedure SetControlAllowed(Allowed:Boolean);
    procedure SetPasteAllowed(Allowed:Boolean);
    procedure SetShareLink(const URL:string;Available:Boolean);
  end;
implementation
uses ScreenRecorder,LiveAddressUtils,NativeErrors;
procedure TLiveController.Load;
var Path:string;
begin
  if FLibrary<>0 then Exit;
  Path:=ExtractFilePath(ExpandFileName(ParamStr(0)))+'DesktopLive.dll';
  FLibrary:=LoadLibraryW(PWideChar(UTF8Decode(Path)));
  if FLibrary=0 then raise Exception.Create(Tr('找不到直播控制组件，请完整解压 Windows ZIP。'));
  Pointer(FStart):=GetProcAddress(FLibrary,'Live_Start'); Pointer(FStop):=GetProcAddress(FLibrary,'Live_Stop');
  Pointer(FPoll):=GetProcAddress(FLibrary,'Live_Poll'); Pointer(FInfo):=GetProcAddress(FLibrary,'Live_GetInfo');
  Pointer(FControl):=GetProcAddress(FLibrary,'Live_SetControlAllowed');
  Pointer(FPaste):=GetProcAddress(FLibrary,'Live_SetPasteAllowed');
  Pointer(FShareLink):=GetProcAddress(FLibrary,'Live_SetShareLink');
  Pointer(FLanguage):=GetProcAddress(FLibrary,'Live_SetLanguage');
  if not Assigned(FStart)or not Assigned(FStop)or not Assigned(FPoll)or not Assigned(FInfo) then
  begin FreeLibrary(FLibrary); FLibrary:=0; raise Exception.Create(Tr('直播控制组件版本不兼容。')); end;
  SyncLanguage;
end;
procedure TLiveController.SyncLanguage;
var Code:string;Text:UnicodeString;
begin
 Code:=CurrentLanguageCode;
 if(FLibrary=0)or not Assigned(FLanguage)or(Code=FLastLanguage)then Exit;
 Text:=UTF8Decode(Code);FLanguage(PWideChar(Text));FLastLanguage:=Code;
end;
destructor TLiveController.Destroy;
begin Stop; if FLibrary<>0 then FreeLibrary(FLibrary); inherited Destroy; end;
procedure TLiveController.Start(const Bounds:TRect; const Config:TDesktopToolsConfig);
var O,Status:TJSONObject; Text:UnicodeString;
begin
  Load;SyncLanguage; O:=TJSONObject.Create;
  try
    O.Add('root',ToolsRoot); O.Add('session',NewSessionDirectory('live-native'));
    O.Add('left',Bounds.Left); O.Add('top',Bounds.Top); O.Add('width',Bounds.Right-Bounds.Left); O.Add('height',Bounds.Bottom-Bounds.Top);
    O.Add('fps',Config.LiveFPS); O.Add('quality',Config.LiveQuality); O.Add('port',Config.LivePort); O.Add('maxViewers',Config.LiveMaxViewers);
    O.Add('remoteControl',Config.LiveRemoteControl);
    O.Add('allowPasteFiles',Config.LivePasteAllowed);
    O.Add('shareURL',FShareURL);O.Add('shareAvailable',FShareAvailable);
    O.Add('accessKey',Config.LiveAccessKey);
    O.Add('language',CurrentLanguageCode);
    Text:=UTF8Decode(O.AsJSON);
    if FStart(PWideChar(Text))=0 then
    begin
      Status:=Info;
      try raise Exception.Create(Tr('直播启动失败：')+Status.Get('error',Tr('请检查组件安装。'))); finally Status.Free; end;
    end;
    FState:=1;
  finally O.Free; end;
end;
procedure TLiveController.Stop;
begin if FLibrary<>0 then FStop; FState:=0; end;
function TLiveController.Poll:Integer;
begin if FLibrary=0 then Exit(0);SyncLanguage; FState:=FPoll(); Result:=FState; end;
function TLiveController.Active:Boolean;
begin Result:=FState>0; end;
procedure TLiveController.SetControlAllowed(Allowed:Boolean);
begin if(FLibrary<>0)and Assigned(FControl)then FControl(Allowed);end;
procedure TLiveController.SetPasteAllowed(Allowed:Boolean);
begin if(FLibrary<>0)and Assigned(FPaste)then FPaste(Allowed);end;
procedure TLiveController.SetShareLink(const URL:string;Available:Boolean);
var Next:string;Text:UnicodeString;
begin
 Next:=Trim(URL);Available:=Available and(LiveURLAddress(Next)<>'');if not Available then Next:='';
 if(Next=FShareURL)and(Available=FShareAvailable)then Exit;
 FShareURL:=Next;FShareAvailable:=Available;
 if(FLibrary<>0)and Assigned(FShareLink)then begin Text:=UTF8Decode(Next);FShareLink(PWideChar(Text),Available);end;
end;
function TLiveController.Info:TJSONObject;
var N,Actual:LongWord;Text:UnicodeString;Data:TJSONData;Attempt:Integer;MessageText:string;
begin
  if FLibrary=0 then Exit(TJSONObject.Create);
  SyncLanguage;Data:=nil;
  // GetInfo's buffer-size query and fill are separate ABI calls. A changed
  // viewer count or translated error can grow between them; retry that bounded
  // snapshot instead of parsing a truncated UTF-16 JSON response.
  for Attempt:=0 to 2 do begin
   N:=FInfo(nil,0);if(N<2)or(N>100000)then Break;
   SetLength(Text,N);Actual:=FInfo(PWideChar(Text),N);if Actual>N then Continue;
   if Actual<2 then Break;SetLength(Text,Actual-1);
   try Data:=GetJSON(UTF8Encode(Text));except on E:Exception do Data:=nil;end;
   if(Data<>nil)and(Data.JSONType=jtObject)then begin
    try
     Result:=TJSONObject(Data);MessageText:=Result.Get('error','');
     if MessageText<>''then Result.Strings['error']:=TranslateNativeError(MessageText,Result.Get('errorLanguage','zh-CN'));
    except on E:Exception do begin Data.Free;raise Exception.Create(Tr('直播状态返回异常。'));end;end;
    Exit;
   end;
   FreeAndNil(Data);Break;
  end;
  raise Exception.Create(Tr('直播状态返回异常。'));
end;
end.
