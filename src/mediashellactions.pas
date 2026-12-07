unit MediaShellActions;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Windows;
// IFileOperation::SetOperationFlags (Microsoft Win32 documentation):
// RECYCLEONDELETE | ADDUNDORECORD | EARLYFAILURE | ALLOWUNDO | NOERRORUI |
// NOCONFIRMATION (our own confirmation) | SILENT | WANTNUKEWARNING.
// https://learn.microsoft.com/windows/win32/api/shobjidl_core/nf-shobjidl_core-ifileoperation-setoperationflags
const MediaRecycleFlags=$00080000 or $20000000 or $00100000 or $00000040 or $00000400 or $00000010 or $00000004 or $00004000;
function RecycleMediaFile(OwnerWindow:HWND;const Path:string;out Error:string):Boolean;
function OpenMediaFile(OwnerWindow:HWND;const Path:string;Properties:Boolean;out Error:string):Boolean;
implementation
uses SysUtils,ActiveX,ShellAPI,ShlObj;
type
 IMediaFileOperation=interface(IUnknown)
 ['{947AAB5F-0A5C-4C13-B4D6-4BF7836FC9F8}']
  function Advise(Sink:Pointer;out Cookie:DWORD):HRESULT;stdcall;
  function Unadvise(Cookie:DWORD):HRESULT;stdcall;
  function SetOperationFlags(Flags:DWORD):HRESULT;stdcall;
  function SetProgressMessage(MessageText:PWideChar):HRESULT;stdcall;
  function SetProgressDialog(Dialog:Pointer):HRESULT;stdcall;
  function SetProperties(Properties:Pointer):HRESULT;stdcall;
  function SetOwnerWindow(Window:HWND):HRESULT;stdcall;
  function ApplyPropertiesToItem(Item:IShellItem):HRESULT;stdcall;
  function ApplyPropertiesToItems(Items:IUnknown):HRESULT;stdcall;
  function RenameItem(Item:IShellItem;Name:PWideChar;Sink:Pointer):HRESULT;stdcall;
  function RenameItems(Items:IUnknown;Name:PWideChar):HRESULT;stdcall;
  function MoveItem(Item,Destination:IShellItem;Name:PWideChar;Sink:Pointer):HRESULT;stdcall;
  function MoveItems(Items:IUnknown;Destination:IShellItem):HRESULT;stdcall;
  function CopyItem(Item,Destination:IShellItem;Name:PWideChar;Sink:Pointer):HRESULT;stdcall;
  function CopyItems(Items:IUnknown;Destination:IShellItem):HRESULT;stdcall;
  function DeleteItem(Item:IShellItem;Sink:Pointer):HRESULT;stdcall;
  function DeleteItems(Items:IUnknown):HRESULT;stdcall;
  function NewItem(Destination:IShellItem;Attributes:DWORD;Name,Template:PWideChar;Sink:Pointer):HRESULT;stdcall;
  function PerformOperations:HRESULT;stdcall;
  function GetAnyOperationsAborted(out Aborted:BOOL):HRESULT;stdcall;
 end;
const CLSID_MediaFileOperation:TGUID='{3AD05575-8857-4850-9277-11B85BDB8E09}';
 IID_MediaFileOperation:TGUID='{947AAB5F-0A5C-4C13-B4D6-4BF7836FC9F8}';
 IID_MediaShellItem:TGUID='{43826D1E-E718-42EE-BC55-A1E261C37BFE}';
function CreateShellItem(Path:PWideChar;Context:Pointer;const IID:TGUID;out Item:IShellItem):HRESULT;stdcall;external 'shell32.dll' name 'SHCreateItemFromParsingName';
function MediaVolumePathName(Path,Volume:PWideChar;Size:DWORD):BOOL;stdcall;external 'kernel32.dll' name 'GetVolumePathNameW';
function RecycleMediaFile(OwnerWindow:HWND;const Path:string;out Error:string):Boolean;
var WidePath:UnicodeString;Root:array[0..32767]of WideChar;Operation:IMediaFileOperation;Item:IShellItem;
 InitResult,Performed,AbortResult:HRESULT;Aborted:BOOL;
 procedure Require(S:HRESULT);
 begin if S<0 then begin
  if(LongWord(S)and $FFFF0000)=$80070000 then raise Exception.Create(Tr('无法移入回收站：')+SysErrorMessage(LongWord(S)and $FFFF));
  raise Exception.CreateFmt(Tr('Windows 回收站操作失败（0x%.8x）。'),[LongWord(S)]);
 end;end;
begin
 Result:=False;Error:='';Operation:=nil;Item:=nil;WidePath:=UTF8Decode(ExpandFileName(Path));
 try
  if GetFileAttributesW(PWideChar(WidePath))=INVALID_FILE_ATTRIBUTES then raise Exception.Create(Tr('文件已不存在。'));
  if(GetFileAttributesW(PWideChar(WidePath))and FILE_ATTRIBUTE_DIRECTORY)<>0 then raise Exception.Create(Tr('只能删除列表中的媒体文件。'));
  // Network/removable locations do not promise a local Recycle Bin. Refuse
  // instead of falling back to a permanent delete operation.
  if not MediaVolumePathName(PWideChar(WidePath),Root,Length(Root))or(GetDriveTypeW(Root)<>DRIVE_FIXED)then raise Exception.Create(Tr('此位置不支持安全回收，文件未删除。'));
  InitResult:=OleInitialize(nil);Require(InitResult);
  try
   Require(CoCreateInstance(CLSID_MediaFileOperation,nil,CLSCTX_INPROC_SERVER,IID_MediaFileOperation,Operation));
   Require(Operation.SetOwnerWindow(OwnerWindow));Require(Operation.SetOperationFlags(MediaRecycleFlags));
   Require(CreateShellItem(PWideChar(WidePath),nil,IID_MediaShellItem,Item));Require(Operation.DeleteItem(Item,nil));
   Performed:=Operation.PerformOperations;Aborted:=True;AbortResult:=Operation.GetAnyOperationsAborted(Aborted);
   Require(Performed);Require(AbortResult);if Aborted then raise Exception.Create(Tr('删除已取消，文件未移入回收站。'));
   if GetFileAttributesW(PWideChar(WidePath))<>INVALID_FILE_ATTRIBUTES then raise Exception.Create(Tr('文件未移入回收站，请重试。'));
   Result:=True;
  finally Item:=nil;Operation:=nil;OleUninitialize;end;
 except on E:Exception do Error:=E.Message;end;
end;
function OpenMediaFile(OwnerWindow:HWND;const Path:string;Properties:Boolean;out Error:string):Boolean;
var Info:SHELLEXECUTEINFOW;WidePath:UnicodeString;
begin
 Error:='';WidePath:=UTF8Decode(ExpandFileName(Path));FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);Info.Wnd:=OwnerWindow;
 Info.fMask:=SEE_MASK_FLAG_NO_UI;Info.lpVerb:='open';if Properties then begin Info.lpVerb:='properties';Info.fMask:=Info.fMask or SEE_MASK_INVOKEIDLIST;end;
 Info.lpFile:=PWideChar(WidePath);Info.nShow:=SW_SHOWNORMAL;Result:=ShellExecuteExW(@Info);
 if not Result then Error:=Tr('无法打开文件：')+SysErrorMessage(GetLastError);
end;
end.
