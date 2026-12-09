program NativeChatTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses SysUtils,Windows,fpjson,JSONParser,JSONScanner,NativeChat;
var Chat:TNativeChat;Body,Response,Before,Session:UTF8String;Data:TJSONData;Checks,I:Integer;
procedure Check(Value:Boolean;const Description:string);
begin Inc(Checks);if not Value then raise Exception.Create(Description);WriteLn('PASS ',Description);end;
function Parse(const S:UTF8String):TJSONData;
var P:TJSONParser;
begin P:=TJSONParser.Create(S,[joUTF8,joStrict]);try Result:=P.Parse;finally P.Free;end;end;
begin
  try
    // The native service may be hosted without LCL's UTF8 initialization.
    SetMultiByteConversionCodePage(936);SetMultiByteRTLFileSystemCodePage(936);
    Chat:=TNativeChat.Create;
    try
      Body:='{"name":"中文 emoji 😀","text":"保留原始 UTF8 👋"}';
      Check(Chat.PostJSON(Body,Response),'literal UTF8 body is accepted while the host ANSI codepage is 936');
      Data:=Parse(Response);
      try Check(TJSONObject(Data).Objects['message'].Get('text','')=UTF8String('保留原始 UTF8 👋'),'literal Unicode is preserved in the JSON response under ACP936');Session:=TJSONObject(Data).Get('session','');finally Data.Free;end;
      Body:='{"name":"\u4e2d\u6587 \ud83d\ude00","text":"\u4f60\u597d\ud83d\udc4b"}';
      Check(Chat.PostJSON(Body,Response),'escaped CJK and a surrogate pair are accepted under ACP936');
      Data:=Parse(Response);
      try Check(TJSONObject(Data).Objects['message'].Get('text','')=UTF8String('你好👋'),'escaped Unicode is normalized without an ANSI conversion boundary');finally Data.Free;end;
      Body:='{"name":"escape","text":"literal \\ud800 and \\\"quotes\\\""}';
      Check(Chat.PostJSON(Body,Response),'escaped backslashes and quote syntax stay literal text');
      Before:=Chat.ReadSince(0);
      Body:='{"name":"deep","text":'+StringOfChar('[',3000)+'0'+StringOfChar(']',3000)+'}';
      Check(not Chat.PostJSON(Body,Response),'deeply nested containers are rejected before the recursive JSON parser');
      Check(Chat.ReadSince(0)=Before,'rejected nested content cannot append or increment an ID');
      Body:='{"name":"x","text":"'+StringOfChar('x',1000)+'"}';
      Check(Chat.PostJSON(Body,Response),'the maximum ASCII message remains valid under ACP936');
      Check(Chat.PostAttachment(UTF8String('发送者 😀'),UTF8String('报告 #1% 😀.txt'),123,Response),'server-created attachment metadata accepts Chinese and emoji under ACP936');
      Data:=Parse(Response);
      try
        Check((TJSONObject(Data).Objects['message'].Get('type','')='file')and(TJSONObject(Data).Objects['message'].Objects['attachment'].Get('name','')=UTF8String('报告 #1% 😀.txt')),'attachment names are preserved as UTF8 without an ANSI conversion');
        Check(TJSONObject(Data).Objects['message'].Objects['attachment'].Get('path','')='%E6%8A%A5%E5%91%8A%20%231%25%20%F0%9F%98%80.txt','attachment URLs are server-generated relative percent-encoded names');
        Check(TJSONObject(Data).Objects['message'].Objects['attachment'].Get('size',Int64(-1))=123,'attachment metadata keeps a native integer byte length');
      finally Data.Free;end;
      Before:=Chat.ReadSince(0);
      Check(not Chat.PostAttachment('IM','../outside.bin',1,Response)and not Chat.PostAttachment('IM','https://evil.invalid/x',1,Response),'attachment metadata cannot point outside the shared filename namespace');
      Check(not Chat.PostAttachment('IM','file.bin',-1,Response),'attachment metadata rejects negative byte counts');
      Body:='{"name":"IM","text":"","attachment":{"path":"https://evil.invalid"}}';
      Check(not Chat.PostJSON(Body,Response)and(Chat.ReadSince(0)=Before),'untrusted JSON cannot create attachments or increment chat IDs');
      Check(Chat.PostAttachment('IM','large.bin',Int64(5)*1024*1024*1024,Response),'attachment metadata accepts files beyond 100 MiB and 32-bit byte counts');
      Data:=Parse(Chat.ReadSince(0,True));
      try Check(TJSONObject(Data).Get('uploadAllowed',False),'history carries the server-supplied current upload permission');finally Data.Free;end;
      Before:=Chat.ReadSince(0,True,True);Data:=Parse(Chat.ReadSince(0,True,False));
      try Check(not TJSONObject(Data).Get('chatEnabled',True)and(TJSONObject(Data).Arrays['messages'].Count=0)and(TJSONObject(Data).Get('lastId',Int64(0))>0)and(TJSONObject(Data).Get('session','')=Session)and TJSONObject(Data).Get('uploadAllowed',False),'disabled chat returns only control metadata while preserving session, cursor and ordinary upload flag');finally Data.Free;end;
      Check(Chat.ReadSince(0,True,True)=Before,'reenabling metadata visibility restores the original in-memory history without resetting it');
      Chat.Reset;Data:=Parse(Chat.ReadSince(0));
      try Check((TJSONObject(Data).Arrays['messages'].Count=0)and(TJSONObject(Data).Get('lastId',Int64(-1))=0)and(TJSONObject(Data).Get('session','')<>Session),'reset clears history and IDs and rotates the opaque session');finally Data.Free;end;
      WriteLn('PASS ',Checks,' native chat ANSI boundary and parser checks');
    finally Chat.Free;end;
  except on E:Exception do begin WriteLn('FAIL ',E.Message);Halt(1);end;end;
end.
