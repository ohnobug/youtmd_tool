unit LiveAddressUtils;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils;
function ValidLiveAccessKey(const Value:string;AllowEmpty:Boolean=True):Boolean;
function RandomLiveAccessKey:string;
function LivePublicPath(const Key:string):string;
function DecodeLiveAccessKey(const Value:string):string;
function LiveURLAddress(const URL:string):string;
function ResolveLiveURL(URLs,Interfaces:TStrings;const Selected,Previous:string):string;
function LivePreviewURL(Interfaces:TStrings;const Selected:string;Port:Integer;const AccessKey:string):string;
implementation
uses URIParser,AppLanguage;
function ValidLiveAccessKey(const Value:string;AllowEmpty:Boolean):Boolean;
var C:Char;
begin
 if Value=''then Exit(AllowEmpty);Result:=False;
 if(Length(Value)>64)or(Value='.')or(Value='..')then Exit;
 for C in Value do if not(C in['A'..'Z','a'..'z','0'..'9','-','_','.','~'])then Exit;
 Result:=True;
end;
function RandomLiveAccessKey:string;
var G:TGUID;Code:LongInt;
begin
 Code:=CreateGUID(G);if Code<>0 then raise Exception.CreateFmt(Tr('无法生成随机直播访问密钥（错误代码 0x%s）。'),[IntToHex(Cardinal(Code),8)]);
 Result:=StringReplace(StringReplace(StringReplace(GUIDToString(G),'{','',[rfReplaceAll]),'}','',[rfReplaceAll]),'-','',[rfReplaceAll]);
end;
function LivePublicPath(const Key:string):string;
begin
 if not ValidLiveAccessKey(Key)then raise EConvertError.Create(Tr('访问密钥最多 64 位，仅支持字母、数字或 - _ . ~；留空不设密码'));
 Result:='/';if Key<>''then Result:=Result+Key+'/';
end;
function DecodeLiveAccessKey(const Value:string):string;
var I,N:Integer;
begin
 Result:='';I:=1;
 while I<=Length(Value)do begin
  if Value[I]='%'then begin
   if(I+2>Length(Value))or not TryStrToInt('$'+Copy(Value,I+1,2),N)then Exit('');
   Result:=Result+Chr(N);Inc(I,3);
  end else begin Result:=Result+Value[I];Inc(I);end;
 end;
 if not ValidLiveAccessKey(Result,False)then Result:='';
end;
function LiveURLAddress(const URL:string):string;
var U:TURI;C:Char;
begin
 Result:='';for C in URL do if(Ord(C)<=32)or(Ord(C)=127)then Exit;
 try
  U:=ParseURI(URL);if not SameText(U.Protocol,'http')and not SameText(U.Protocol,'https')then Exit;
  if(U.Host='')or(U.UserName<>'')or(U.Password<>'')or(U.Bookmark<>'')then Exit;
  Result:=U.Host;
 except Result:='';end;
end;
function ResolveLiveURL(URLs,Interfaces:TStrings;const Selected,Previous:string):string;
var I:Integer;Address,Template,Host,Preferred:string;U:TURI;
 function ExistingAddress(const Wanted:string):string;
 var K:Integer;
 begin Result:='';for K:=0 to URLs.Count-1 do if SameText(LiveURLAddress(URLs[K]),Wanted)then Exit(URLs[K]);end;
 function ForAddress(const Wanted:string):string;
 begin
  Result:=ExistingAddress(Wanted);if Result<>''then Exit;
  // A current assigned NIC may be absent from the publisher's startup list.
  // Change only the host; the running session's real port/key stay intact.
  U:=ParseURI(Template);U.Host:=Wanted;Result:=EncodeURI(U);
 end;
begin
 Result:='';Template:='';for I:=0 to URLs.Count-1 do if LiveURLAddress(URLs[I])<>''then begin Template:=URLs[I];Break;end;
 if Template=''then Exit;
 Address:=Trim(Selected);if(Address='')or(Address='0.0.0.0')then begin
  Preferred:='';
  for I:=0 to Interfaces.Count-1 do if(Interfaces[I]<>'0.0.0.0')and
   (Copy(Interfaces[I],1,4)<>'127.')and(LiveURLAddress('http://'+Interfaces[I]+'/')=Interfaces[I])then begin
    if Preferred=''then Preferred:=Interfaces[I];Result:=ExistingAddress(Interfaces[I]);if Result<>''then Exit;
   end;
  // An absent network is not an invitation to advertise a stale startup IP
  // or an unusable phone link to localhost. Loopback remains explicit-only.
  if Preferred<>''then Result:=ForAddress(Preferred);Exit;
 end;
 if Interfaces.IndexOf(Address)<0 then Exit; // Never copy an unavailable saved NIC.
 Host:=LiveURLAddress(Template);if Host=''then Exit;
 Result:=ForAddress(Address);
end;
function LivePreviewURL(Interfaces:TStrings;const Selected:string;Port:Integer;const AccessKey:string):string;
var URLs:TStringList;
begin
 Result:='';if(Port<1024)or(Port>65535)or not ValidLiveAccessKey(AccessKey)then Exit;
 URLs:=TStringList.Create;
 try URLs.Add('http://127.0.0.1:'+IntToStr(Port)+LivePublicPath(AccessKey));Result:=ResolveLiveURL(URLs,Interfaces,Selected,'');
 finally URLs.Free;end;
end;
end.
