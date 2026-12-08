unit LiveAddressUtils;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils;
function ValidLiveAccessKey(const Value:string;AllowEmpty:Boolean=True):Boolean;
function RandomLiveAccessKey:string;
function DecodeLiveAccessKey(const Value:string):string;
function LiveURLAddress(const URL:string):string;
function ResolveLiveURL(URLs,Interfaces:TStrings;const Selected,Previous:string):string;
implementation
uses URIParser;
function ValidLiveAccessKey(const Value:string;AllowEmpty:Boolean):Boolean;
var C:Char;
begin
 if Value=''then Exit(AllowEmpty);Result:=False;
 if(Length(Value)>64)or(Value='.')or(Value='..')then Exit;
 for C in Value do if not(C in['A'..'Z','a'..'z','0'..'9','-','_','.','~'])then Exit;
 Result:=True;
end;
function RandomLiveAccessKey:string;
var G:TGUID;
begin
 if CreateGUID(G)<>0 then raise EOSError.Create('Unable to generate a random live access key');
 Result:=StringReplace(StringReplace(StringReplace(GUIDToString(G),'{','',[rfReplaceAll]),'}','',[rfReplaceAll]),'-','',[rfReplaceAll]);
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
var I,J:Integer;Address,Template,Host:string;U:TURI;
 function ForAddress(const Wanted:string):string;
 var K:Integer;
 begin Result:='';for K:=0 to URLs.Count-1 do if SameText(LiveURLAddress(URLs[K]),Wanted)then Exit(URLs[K]);end;
begin
 Result:='';Template:='';for I:=0 to URLs.Count-1 do if LiveURLAddress(URLs[I])<>''then begin Template:=URLs[I];Break;end;
 if Template=''then Exit;
 Address:=Trim(Selected);if(Address='')or(Address='0.0.0.0')then begin
  for I:=0 to Interfaces.Count-1 do if Interfaces[I]<>'0.0.0.0'then begin Result:=ForAddress(Interfaces[I]);if Result<>''then Exit;end;
  // Preserve a valid previous URL while a partial interface enumeration is
  // unavailable. The authoritative publisher URL list remains the fallback.
  for J:=0 to URLs.Count-1 do if(URLs[J]=Previous)and(LiveURLAddress(Previous)<>'')then Exit(Previous);
  Exit(Template);
 end;
 if Interfaces.IndexOf(Address)<0 then Exit; // Never copy an unavailable saved NIC.
 Result:=ForAddress(Address);if Result<>''then Exit;
 // The HTTP listener serves all local interfaces. A newly added local NIC can
 // use the running session's actual port/key without restarting publication.
 Host:=LiveURLAddress(Template);if Host=''then Exit;
 U:=ParseURI(Template);U.Host:=Address;Result:=EncodeURI(U);
end;
end.
