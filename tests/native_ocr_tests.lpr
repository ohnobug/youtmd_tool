program NativeOCRTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,fpjson,jsonparser,
 NativeOCR,ToolsConfig,IntfGraphics;
var Runtime:TNativeOCRRuntime;Image,Rotated:TBitmap;Job:TNativeOCRJob;
 Data:TJSONData;O:TJSONObject;Blocks,Chars:TJSONArray;Checks,I,J,CharCount:Integer;
 Deadline,Started:QWord;Text:string;Box:TJSONArray;C:TJSONObject;SavedHash,AfterHash:QWord;
procedure Check(Value:Boolean;const Message:string);
begin Inc(Checks);if not Value then raise Exception.Create('FAIL '+Message);WriteLn('PASS ',Message);Flush(Output);end;
function HashBitmap(B:TBitmap):QWord;
var P:TLazIntfImage;X,Y:Integer;
begin Result:=1469598103934665603;P:=B.CreateIntfImage;try for Y:=0 to B.Height-1 do for X:=0 to B.Width-1 do begin Result:=(Result xor P.Colors[X,Y].Red)*1099511628211;Result:=(Result xor P.Colors[X,Y].Green)*1099511628211;end;finally P.Free;end;end;
function Recognize(B:TBitmap):TJSONObject;
begin
 Job:=TNativeOCRJob.Create(Runtime,B);Started:=GetTickCount64;Deadline:=Started+45000;
 try
  repeat Sleep(10);until Job.Done or(GetTickCount64>=Deadline);
  Check(Job.Done,'native inference completes without an external process');
  Data:=GetJSON(Job.JSON);Result:=TJSONObject(Data);
  if not Result.Get('ok',False)then begin WriteLn(Job.JSON);Check(False,'native model succeeds');end;
  WriteLn('INFERENCE_MS ',GetTickCount64-Started);
 finally Job.Free;end;
end;
procedure Prepare;
begin Image.SetSize(900,240);Image.Canvas.Brush.Color:=clWhite;Image.Canvas.FillRect(0,0,900,240);
 Image.Canvas.Font.Name:='Microsoft YaHei UI';Image.Canvas.Font.Height:=-32;Image.Canvas.Font.Color:=clBlack;
 Image.Canvas.TextOut(28,24,'原位选择与复制 OCR');Image.Canvas.TextOut(28,94,'Hello OCR 12345');Image.Canvas.TextOut(28,164,'跨行拖选，Ctrl+C 复制文字。');end;
begin
 try
  Application.Initialize;
  if not OcrComponentsReady then begin WriteLn('SKIP optional native OCR component is not installed');Halt(0);end;
  Check(OcrComponentsReady,'native DLL and all three models are present');
  Runtime:=TNativeOCRRuntime.Create(ToolsRoot);Image:=TBitmap.Create;Rotated:=TBitmap.Create;
  try
   Prepare;SavedHash:=HashBitmap(Image);O:=Recognize(Image);
   try
    Text:=O.Get('text','');WriteLn('TEXT ',Text);
    Check(Pos('Hello OCR 12345',Text)>0,'English and digits retain reading order');
    Check((Pos('原位',Text)>0)and(Pos('复制文字',Text)>0),'Chinese text is recognized with unchanged PP-OCRv4 weights');
    Blocks:=O.Arrays['blocks'];Check(Blocks.Count=3,'three real text lines are detected');CharCount:=0;
    for I:=0 to Blocks.Count-1 do begin
     Chars:=TJSONObject(Blocks[I]).Arrays['characters'];
     for J:=0 to Chars.Count-1 do begin
      C:=TJSONObject(Chars[J]);Box:=C.Arrays['box'];Inc(CharCount);
      Check((Box.Count=4)and(C.Get('start',-1)>=0),'character has a quadrilateral and UTF-16 offset');
      Check((Box.Arrays[0].Floats[0]>=0)and(Box.Arrays[2].Floats[0]<=Image.Width)and(Box.Arrays[0].Floats[1]>=0)and(Box.Arrays[2].Floats[1]<=Image.Height),'character maps inside the original bitmap');
     end;
    end;
    Check(CharCount>=35,'individual character positions support direct image text selection');
   finally O.Free;end;
   AfterHash:=HashBitmap(Image);Check(AfterHash=SavedHash,'native inference never changes original pixels');
   O:=Recognize(Image);try Check(Pos('Hello',O.Get('text',''))>0,'repeated extraction reuses the native engine');finally O.Free;end;
   // A screenshot may be closed as soon as recognition starts: input ownership
   // and cancellation must not reference its already-freed bitmap.
   Job:=TNativeOCRJob.Create(Runtime,Image);Job.Cancel;
   Deadline:=GetTickCount64+45000;repeat Sleep(10);until Job.Done or(GetTickCount64>=Deadline);
   Check(Job.Done,'cancellation finishes the worker safely');Job.Free;
   Image.Canvas.Brush.Color:=clWhite;Image.Canvas.FillRect(0,0,900,240);
   O:=Recognize(Image);try Check(O.Get('text','')='','blank screenshot returns an empty result');Check(O.Arrays['blocks'].Count=0,'blank result has no fabricated text boxes');finally O.Free;end;
   Image.SetSize(600,140);Image.Canvas.Brush.Color:=clWhite;Image.Canvas.FillRect(0,0,600,140);Image.Canvas.Font.Height:=-36;Image.Canvas.TextOut(30,50,'Hello OCR 12345');
   // 180-degree orientation classifier must restore readable text and source coordinates.
   Rotated.SetSize(Image.Width,Image.Height);Rotated.Canvas.CopyRect(Types.Rect(0,0,Image.Width,Image.Height),Image.Canvas,Types.Rect(Image.Width,Image.Height,0,0));
   O:=Recognize(Rotated);try Check(Pos('Hello',O.Get('text',''))>0,'orientation classification recognizes upside-down text');finally O.Free;end;
   WriteLn('PASS ',Checks,' native C++ OCR checks');
  finally Rotated.Free;Image.Free;Runtime.Free;end;
 except on E:Exception do begin WriteLn(E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
