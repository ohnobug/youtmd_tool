program NativeClipboardTextTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Windows,SysUtils,NativeClipboardText;
var API:TClipboardTextAPI;Failure:string;Checks,Opened,Emptied,PutCount,Closed,Allocated,Released,Locked:Integer;
 OwnerSeen:HWND;Owned:THandle;FormatSeen:UINT;FailedWrite:Boolean;Text:UnicodeString;P:Pointer;
procedure Check(Value:Boolean;const Message:string);
begin Inc(Checks);if not Value then raise Exception.Create(Message);WriteLn('PASS ',Message);end;
function OpenFake(Owner:HWND):BOOL;stdcall;
begin Inc(Opened);OwnerSeen:=Owner;Result:=Failure<>'open';if not Result then SetLastError(ERROR_ACCESS_DENIED);end;
function EmptyFake:BOOL;stdcall;
begin Inc(Emptied);Result:=Failure<>'empty';if not Result then SetLastError(ERROR_ACCESS_DENIED);end;
function PutFake(Format:UINT;Data:THandle):THandle;stdcall;
begin Inc(PutCount);FormatSeen:=Format;if Failure='put'then begin SetLastError(ERROR_ACCESS_DENIED);Exit(0);end;Owned:=Data;Result:=Data;end;
function CloseFake:BOOL;stdcall;
begin Inc(Closed);Result:=Failure<>'close';if not Result then SetLastError(ERROR_ACCESS_DENIED);end;
function AllocateFake(Flags:UINT;Bytes:PtrUInt):THandle;stdcall;
begin Inc(Allocated);if Failure='allocate'then begin SetLastError(ERROR_NOT_ENOUGH_MEMORY);Exit(0);end;Result:=Windows.GlobalAlloc(Flags,Bytes);end;
function LockFake(Data:THandle):Pointer;stdcall;
begin Inc(Locked);if Failure='lock'then begin SetLastError(ERROR_NOT_ENOUGH_MEMORY);Exit(nil);end;Result:=Windows.GlobalLock(Data);end;
function ReleaseFake(Data:THandle):THandle;stdcall;
begin Inc(Released);Result:=Windows.GlobalFree(Data);end;
procedure Reset(const Step:string);
begin
 if Owned<>0 then begin Windows.GlobalFree(Owned);Owned:=0;end;
 Failure:=Step;Opened:=0;Emptied:=0;PutCount:=0;Closed:=0;Allocated:=0;Released:=0;Locked:=0;
end;
procedure Reject(const Step:string;ExpectedOpens,ExpectedEmpty,ExpectedPut,ExpectedClose,ExpectedRelease:Integer);
begin
 Reset(Step);FailedWrite:=False;
 try WriteClipboardTextUsing(777,'http://192.168.1.5:8765/key/',API);except on E:EOSError do FailedWrite:=True;end;
 Check(FailedWrite,'false Win32 return raises a real error at '+Step);
 Check((Opened=ExpectedOpens)and(Emptied=ExpectedEmpty)and(PutCount=ExpectedPut)and(Closed=ExpectedClose),
   'clipboard calls stop at the failed stage and close only an opened clipboard '+Step);
 Check(Released=ExpectedRelease,'caller-owned HGLOBAL is released exactly once until successful transfer '+Step);
end;
begin
 SetMultiByteConversionCodePage(CP_UTF8);DefaultSystemCodePage:=CP_UTF8;API:=SystemClipboardTextAPI;
 API.Open:=@OpenFake;API.Empty:=@EmptyFake;API.Put:=@PutFake;API.Close:=@CloseFake;
 API.Allocate:=@AllocateFake;API.Lock:=@LockFake;API.Release:=@ReleaseFake;
 try
  try
   Reset('');WriteClipboardTextUsing(777,'中文 😀 http://192.168.1.5:8765/a.~_-/',API);
   Check((Opened=1)and(Emptied=1)and(PutCount=1)and(Closed=1)and(OwnerSeen=777),'native writer uses its explicit stable owner and completes checked clipboard calls');
   Check((FormatSeen=CF_UNICODETEXT)and(Owned<>0)and(Released=0),'successful eager Unicode data transfers ownership without freeing the clipboard handle');
   P:=Windows.GlobalLock(Owned);try Text:=UnicodeString(PWideChar(P));finally Windows.GlobalUnlock(Owned);end;
   Check(Text=UTF8Decode('中文 😀 http://192.168.1.5:8765/a.~_-/'),'the transferred real global memory contains complete UTF16 text and its NUL terminator');
   Reject('open',1,0,0,0,1);Reject('empty',1,1,0,1,1);Reject('put',1,1,1,1,1);
   Reject('allocate',0,0,0,0,0);Reject('lock',0,0,0,0,1);Reject('close',1,1,1,1,0);
   Reset('');FailedWrite:=False;try WriteClipboardTextUsing(0,'text',API);except on E:EConvertError do FailedWrite:=True;end;
   Check(FailedWrite and(Opened=0)and(Allocated=0),'a missing owner is rejected before touching clipboard or memory');
   FailedWrite:=False;try WriteClipboardTextUsing(777,'bad'+#0+'text',API);except on E:EConvertError do FailedWrite:=True;end;
   Check(FailedWrite and(Opened=0)and(Allocated=0),'embedded NUL cannot silently truncate the copied address');
   WriteLn('PASS ',Checks,' native Unicode clipboard backend checks; all clipboard IO is isolated fake API');
  except on E:Exception do begin WriteLn('FAIL ',E.Message);ExitCode:=1;end;end;
 finally if Owned<>0 then Windows.GlobalFree(Owned);end;
end.
