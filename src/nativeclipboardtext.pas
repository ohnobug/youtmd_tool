unit NativeClipboardText;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Windows,SysUtils;
type
 ENativeClipboardError=class(EOSError);
 TClipboardTextAPI=record
  Open:function(Owner:HWND):BOOL;stdcall;
  Empty:function:BOOL;stdcall;
  Put:function(Format:UINT;Data:THandle):THandle;stdcall;
  Close:function:BOOL;stdcall;
  Allocate:function(Flags:UINT;Bytes:PtrUInt):THandle;stdcall;
  Lock:function(Data:THandle):Pointer;stdcall;
  Unlock:function(Data:THandle):BOOL;stdcall;
  Release:function(Data:THandle):THandle;stdcall;
 end;
function SystemClipboardTextAPI:TClipboardTextAPI;
procedure WriteClipboardText(Owner:HWND;const Text:string);
// Inject only the OS boundary in tests; this is the same allocation, UTF-16,
// ownership and failure-checking implementation used by production.
procedure WriteClipboardTextUsing(Owner:HWND;const Text:string;const API:TClipboardTextAPI);
implementation
uses AppLanguage;
function SystemClipboardTextAPI:TClipboardTextAPI;
begin
 Result.Open:=@Windows.OpenClipboard;Result.Empty:=@Windows.EmptyClipboard;
 Result.Put:=@Windows.SetClipboardData;Result.Close:=@Windows.CloseClipboard;
 Result.Allocate:=@Windows.GlobalAlloc;Result.Lock:=@Windows.GlobalLock;
 Result.Unlock:=@Windows.GlobalUnlock;Result.Release:=@Windows.GlobalFree;
end;
procedure Failed(const Operation:string);
var Code:DWORD;Error:ENativeClipboardError;
begin Code:=GetLastError;if Code=0 then Code:=ERROR_ACCESS_DENIED;
 Error:=ENativeClipboardError.CreateFmt(Tr('剪贴板操作失败（%s，错误代码 %d）。'),[Operation,Code]);Error.ErrorCode:=Code;raise Error;end;
procedure WriteClipboardTextUsing(Owner:HWND;const Text:string;const API:TClipboardTextAPI);
var Value:UnicodeString;Data:THandle;P:Pointer;Size:PtrUInt;Closed:Boolean;
begin
 if not Assigned(API.Open)or not Assigned(API.Empty)or not Assigned(API.Put)or not Assigned(API.Close)or
   not Assigned(API.Allocate)or not Assigned(API.Lock)or not Assigned(API.Unlock)or not Assigned(API.Release)then
   raise EConvertError.Create(Tr('剪贴板组件不完整。'));
 if Owner=0 then raise EConvertError.Create(Tr('复制窗口当前不可用，请重新打开设置后重试。'));
 if(Pos(#0,Text)>0)or(Length(Text)>1024*1024)then raise EConvertError.Create(Tr('复制文本无效或超过大小限制。'));
 Value:=UTF8Decode(Text);Size:=(Length(Value)+1)*SizeOf(WideChar);Data:=API.Allocate(GMEM_MOVEABLE or GMEM_ZEROINIT,Size);
 if Data=0 then Failed('GlobalAlloc');
 try
  P:=API.Lock(Data);if P=nil then Failed('GlobalLock');
  try if Length(Value)>0 then Move(Value[1],P^,Length(Value)*SizeOf(WideChar));PWideChar(P)[Length(Value)]:=#0;
  finally API.Unlock(Data);end;
  // Allocate before opening/emptying so memory failures leave old data intact.
  if not API.Open(Owner)then Failed('OpenClipboard');
  Closed:=True;
  try
   if not API.Empty()then Failed('EmptyClipboard');
   if API.Put(CF_UNICODETEXT,Data)=0 then Failed('SetClipboardData');
   Data:=0; // Ownership belongs to the clipboard only after a successful Put.
  finally Closed:=API.Close();end;
  if not Closed then Failed('CloseClipboard');
 finally if Data<>0 then API.Release(Data);end;
end;
procedure WriteClipboardText(Owner:HWND;const Text:string);
var API:TClipboardTextAPI;
begin API:=SystemClipboardTextAPI;WriteClipboardTextUsing(Owner,Text,API);end;
end.
