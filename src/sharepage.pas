unit SharePage;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,StrUtils;
type
 TSharePageEntry=record Name,RelativePath:string;Size:Int64;Modified:TDateTime;Directory:Boolean;end;
 TSharePageEntries=array of TSharePageEntry;
function RenderSharePage(const Token,RelativeDirectory,CSRF:string;const Entries:TSharePageEntries;AllowUpload:Boolean;ChatEnabled:Boolean=True):string;
function ShareImageMIME(const Path:string):string;
implementation
{$I sharepage_html.inc}
function H(const Value:string):string;
begin Result:=StringReplace(Value,'&','&amp;',[rfReplaceAll]);Result:=StringReplace(Result,'<','&lt;',[rfReplaceAll]);Result:=StringReplace(Result,'>','&gt;',[rfReplaceAll]);Result:=StringReplace(Result,'"','&quot;',[rfReplaceAll]);Result:=StringReplace(Result,'''','&#39;',[rfReplaceAll]);end;
function U(const Value:string):string;
var C:Char;
begin Result:='';for C in Value do if C in['A'..'Z','a'..'z','0'..'9','-','_','.','~','/']then Result:=Result+C else Result:=Result+'%'+IntToHex(Ord(C),2);end;
function JSString(const Value:string):string;
var C:Char;
begin Result:='';for C in Value do case C of
  #0:Result:=Result+'\x00';#10:Result:=Result+'\n';#13:Result:=Result+'\r';
  #39:Result:=Result+'\x27';#92:Result:=Result+'\\';'<':Result:=Result+'\x3c';'>':Result:=Result+'\x3e';
  else Result:=Result+C;end;
end;
function Icon(const Name:string):string;
begin Result:='<svg class="icon" aria-hidden="true"><use href="#i-'+Name+'"/></svg>';end;
function ShareImageMIME(const Path:string):string;
var Ext:string;
begin
 Ext:=LowerCase(ExtractFileExt(Path));Result:='';
 if(Ext='.jpg')or(Ext='.jpeg')or(Ext='.jpe')or(Ext='.jfif')then Result:='image/jpeg'
 else if Ext='.png'then Result:='image/png'else if Ext='.gif'then Result:='image/gif'else if Ext='.bmp'then Result:='image/bmp'
 else if Ext='.webp'then Result:='image/webp'else if Ext='.avif'then Result:='image/avif'else if Ext='.ico'then Result:='image/x-icon';
end;
function Kind(const E:TSharePageEntry):string;
var Ext:string;
begin
 if E.Directory then Exit('folder');Ext:=LowerCase(ExtractFileExt(E.Name));if ShareImageMIME(E.Name)<>''then Exit('image');
 if Pos('|'+Ext+'|','|.mp4|.mkv|.avi|.mov|.wmv|.webm|.m4v|.flv|')>0 then Exit('video');
 if Pos('|'+Ext+'|','|.mp3|.wav|.flac|.aac|.ogg|.m4a|.wma|.opus|')>0 then Exit('audio');
 if Ext='.pdf'then Exit('pdf');
 if Pos('|'+Ext+'|','|.xls|.xlsx|.csv|.ods|.numbers|')>0 then Exit('sheet');
 if Pos('|'+Ext+'|','|.zip|.7z|.rar|.tar|.gz|.bz2|.xz|.zst|')>0 then Exit('archive');
 if Pos('|'+Ext+'|','|.doc|.docx|.txt|.md|.rtf|.odt|.ppt|.pptx|.log|')>0 then Exit('doc');Result:='file';
end;
function KindLabel(const E:TSharePageEntry;const Category:string):string;
var Ext:string;
begin
 if E.Directory then Exit('文件夹');Ext:=UpperCase(Copy(ExtractFileExt(E.Name),2,20));
 if Category='image'then Result:='图片'else if Category='video'then Result:='视频'else if Category='audio'then Result:='音频'
 else if Category='pdf'then Result:='PDF 文档'else if Category='sheet'then Result:='表格'else if Category='archive'then Result:='压缩文件'
 else if Category='doc'then Result:='文档'else Result:='文件';
 if(Ext<>'')and(Category<>'pdf')then Result:=Ext+' · '+Result;
end;
function ReadableSize(Value:Int64):string;
const Units:array[0..4]of string=('B','KB','MB','GB','TB');
var I:Integer;Size:Double;FS:TFormatSettings;
begin I:=0;Size:=Value;while(Size>=1024)and(I<High(Units))do begin Size:=Size/1024;Inc(I);end;FS:=DefaultFormatSettings;FS.DecimalSeparator:='.';if I=0 then Result:=IntToStr(Value)+' B'else Result:=FormatFloat('0.#',Size,FS)+' '+Units[I];end;
function ExpandTemplate(const Template:string;Values:TStrings):string;
var P,A,B:SizeInt;Key:string;
begin
 Result:='';P:=1;while P<=Length(Template)do begin A:=PosEx('{{',Template,P);if A=0 then begin Result:=Result+Copy(Template,P,MaxInt);Break;end;Result:=Result+Copy(Template,P,A-P);B:=PosEx('}}',Template,A+2);if B=0 then begin Result:=Result+Copy(Template,A,MaxInt);Break;end;Key:=Copy(Template,A+2,B-A-2);Result:=Result+Values.Values[Key];P:=B+2;end;
end;
function RenderSharePage(const Token,RelativeDirectory,CSRF:string;const Entries:TSharePageEntries;AllowUpload:Boolean;ChatEnabled:Boolean):string;
var Root,Relative,Path,Crumbs,Rows,Category,Href,PreviewHref,Name,Attributes,Title,Panel,DefaultView,Summary:string;
    V,Order,Parts:TStringList;I,J,Files,Folders,Images:Integer;E:TSharePageEntry;TimeText,ISOTime:string;
begin
 Root:='/';if Token<>''then Root:=Root+Token+'/';Relative:=RelativeDirectory;while(Relative<>'')and(Relative[Length(Relative)]='/')do Delete(Relative,Length(Relative),1);
 V:=TStringList.Create;Order:=TStringList.Create;Parts:=TStringList.Create;
 try
  V.NameValueSeparator:='=';Files:=0;Folders:=0;Images:=0;Order.Sorted:=True;Order.Duplicates:=dupAccept;
  for I:=0 to High(Entries)do begin E:=Entries[I];if E.Directory then begin Inc(Folders);Order.AddObject('0'+E.Name,TObject(PtrInt(I)));end else begin Inc(Files);if ShareImageMIME(E.Name)<>''then Inc(Images);Order.AddObject('1'+E.Name,TObject(PtrInt(I)));end;end;
  Crumbs:='<a href="'+H(Root)+'">'+Icon('folder')+'共享根目录</a>';Title:='IM文件共享';
  Parts.StrictDelimiter:=True;Parts.Delimiter:='/';Parts.DelimitedText:=Relative;Path:='';
  for I:=0 to Parts.Count-1 do begin if Parts[I]=''then Continue;Path:=Path+Parts[I]+'/';Crumbs:=Crumbs+Icon('chevron');if I=Parts.Count-1 then begin Title:=Parts[I];Crumbs:=Crumbs+'<span aria-current="page">'+H(Parts[I])+'</span>';end else Crumbs:=Crumbs+'<a href="'+H(Root+U(Path))+'">'+H(Parts[I])+'</a>';end;
  Rows:='';
  for J:=0 to Order.Count-1 do begin
   I:=PtrInt(Order.Objects[J]);E:=Entries[I];Category:=Kind(E);Name:=H(E.Name);Href:=Root+U(E.RelativePath);if E.Directory and(Href[Length(Href)]<>'/')then Href:=Href+'/';
   Attributes:='';if Category='image'then begin PreviewHref:=Href+'?preview=1';Attributes:=' data-preview="'+H(PreviewHref)+'" data-download="'+H(Href)+'" data-title="'+Name+'"';end;
   if E.Directory then Rows:=Rows+'<a class="file-row folder-row" href="'+H(Href)+'" data-folder="'+H(Href)+'" data-name="'+Name+'" data-kind="folder" aria-label="打开文件夹 '+Name+'"><div class="file-main">'
   else Rows:=Rows+'<article class="file-row" data-name="'+Name+'" data-kind="'+Category+'"><div class="file-main">';
   if Category='image'then Rows:=Rows+'<button type="button" class="thumbnail"'+Attributes+' aria-label="预览 '+Name+'"><img loading="lazy" decoding="async" src="'+H(PreviewHref)+'" alt=""><span class="thumb-fallback">'+Icon('image')+'</span></button>'
   else Rows:=Rows+'<span class="kind-icon kind-'+Category+'">'+Icon(Category)+'</span>';
   if Category='image'then Rows:=Rows+'<button type="button" class="file-name"'+Attributes+' title="预览 '+Name+'">'
   else if E.Directory then Rows:=Rows+'<span class="file-name" title="'+Name+'">'
   else Rows:=Rows+'<a class="file-name" href="'+H(Href)+'" title="'+Name+'">';
   Rows:=Rows+'<b>'+Name+'</b><small>'+H(KindLabel(E,Category))+'</small>';if Category='image'then Rows:=Rows+'</button>'else if E.Directory then Rows:=Rows+'</span>'else Rows:=Rows+'</a>';
   Rows:=Rows+'</div><span class="file-size">';if not E.Directory then Rows:=Rows+ReadableSize(E.Size);Rows:=Rows+'</span>';
   TimeText:='—';ISOTime:='';if E.Modified>0 then begin TimeText:=FormatDateTime('yyyy-mm-dd hh:nn',E.Modified);ISOTime:=FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss',E.Modified);end;
   Rows:=Rows+'<time datetime="'+ISOTime+'">'+TimeText+'</time>';
   if E.Directory then Rows:=Rows+'<span class="folder-spacer" aria-hidden="true"></span>'
   else Rows:=Rows+'<a class="download" href="'+H(Href)+'" download="'+Name+'" aria-label="下载 '+Name+'">'+Icon('download')+'<span class="button-label">下载</span></a>';
   if E.Directory then Rows:=Rows+'</a>'else Rows:=Rows+'</article>';
  end;
  DefaultView:='list';if(Images>=4)and(Images*2>=Files)then DefaultView:='grid';Summary:=IntToStr(Files)+' 个文件';if Folders>0 then Summary:=Summary+' · '+IntToStr(Folders)+' 个文件夹';
  if AllowUpload and(Relative='')then Panel:='<section class="upload" id="drop" data-upload-root="'+H(Root)+'" aria-busy="false" aria-label="上传文件"><div class="upload-top"><span class="upload-icon">'+Icon('upload')+'</span><div class="upload-copy"><h2>把文件拖到这里，轻松发送</h2><p>支持选择多个文件，上传到当前共享文件夹</p></div><button type="button" class="primary" id="choose-files">'+Icon('upload')+'选择文件</button><input type="file" id="file-picker" multiple hidden></div><div class="upload-note">'+Icon('lock')+'单个文件不超过 100 MB · 同名文件不会覆盖</div><div class="upload-results" id="upload-results" role="log" aria-label="上传结果" hidden></div><p class="upload-summary" id="upload-summary" role="status" aria-live="polite" hidden></p></section>'
  else if AllowUpload then Panel:='<div class="read-note">'+Icon('upload')+'<span class="read-note-label">需要发送文件？</span><a href="'+H(Root)+'">返回共享根目录上传</a></div>'
  else Panel:='<div class="read-note">'+Icon('lock')+'<span class="read-note-label">当前共享仅允许浏览和下载文件。</span></div>';
  V.Values['ROOT_URL']:=H(Root);V.Values['CURRENT_PATH']:=H('/'+Relative);V.Values['TITLE']:=H(Title);V.Values['BREADCRUMBS']:=Crumbs;V.Values['ROWS']:=Rows;V.Values['SUMMARY']:=Summary;V.Values['DEFAULT_VIEW']:=DefaultView;V.Values['UPLOAD_PANEL']:=Panel;V.Values['CSRF']:=JSString(CSRF);
  V.Values['UPLOAD_ALLOWED']:='false';if AllowUpload then V.Values['UPLOAD_ALLOWED']:='true';
  V.Values['CHAT_ENABLED']:='false';if ChatEnabled then V.Values['CHAT_ENABLED']:='true';
  V.Values['UPLOAD_ACTION']:='';if AllowUpload and(Relative='')then V.Values['UPLOAD_ACTION']:='<button type="button" class="primary" id="upload-shortcut" title="上传文件" aria-label="上传文件">'+Icon('upload')+'<span class="upload-label">上传文件</span></button>';
  V.Values['INTRO']:='传送文件，也能即时交流。';V.Values['EMPTY_HINT']:='文件添加到共享文件夹后，会出现在这里。';
  V.Values['PERMISSION_CLASS']:='readonly';V.Values['PERMISSION_ICON']:='i-lock';V.Values['PERMISSION_TEXT']:='仅浏览与下载';
  if AllowUpload then begin V.Values['PERMISSION_CLASS']:='';V.Values['PERMISSION_ICON']:='i-upload';V.Values['PERMISSION_TEXT']:='可接收文件';if Relative=''then V.Values['EMPTY_HINT']:='也可以把文件拖到下方，上传到这个文件夹。';end;
  V.Values['GRID_CLASS']:='';V.Values['LIST_PRESSED']:='true';V.Values['GRID_PRESSED']:='false';if DefaultView='grid'then begin V.Values['GRID_CLASS']:='grid-mode';V.Values['GRID_PRESSED']:='true';V.Values['LIST_PRESSED']:='false';end;
  V.Values['EMPTY_HIDDEN']:='';if Length(Entries)>0 then V.Values['EMPTY_HIDDEN']:='hidden';Result:=ExpandTemplate(SharePageTemplate,V);
 finally Parts.Free;Order.Free;V.Free;end;
end;
end.
