program RemoteControlTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Classes,SysUtils,Types,Windows,fpjson,jsonparser,RemoteControl;
type
 TFakeSink=class(TRemoteInputSink)
 public Events:array of TRemoteInput;procedure Send(const Input:TRemoteInput);override;end;
 TControl=class(TDesktopRemoteControl)
 public NowMS:QWord;protected function Clock:QWord;override;end;
var Sink:TFakeSink;Control:TControl;Checks,N:Integer;
procedure Check(OK:Boolean;const Description:string);
begin Inc(Checks);if not OK then raise Exception.Create('FAIL '+Description);WriteLn('PASS ',Description);end;
procedure TFakeSink.Send(const Input:TRemoteInput);
begin SetLength(Events,Length(Events)+1);Events[High(Events)]:=Input;end;
function TControl.Clock:QWord;begin Result:=NowMS;end;
function Apply(const ID,JSON:string):Boolean;
var O:TJSONData;
begin O:=GetJSON(JSON);try Result:=Control.Accept(ID,TJSONObject(O));finally O.Free;end;end;
begin
 try
  Sink:=TFakeSink.Create;Control:=TControl.Create(Sink);
  try
   Check(not Control.Claim('a'),'control is disabled by default');
   Control.Configure(Types.Rect(-1920,-200,0,880),True);Check(not Control.Claim('a'),'not publishing cannot acquire control');
   Control.SetRunning(True);Check(Control.Claim('a'),'host-enabled live session grants a controller');Check(not Control.Claim('b'),'second viewer cannot acquire an occupied session');
   Check(not Apply('b','{"type":"key","code":"Enter","down":true}'),'another viewer cannot inject input');
   Check(Apply('a','{"type":"move","x":0,"y":0}'),'normalized top-left move accepted');Check((Sink.Events[High(Sink.Events)].X=-1920)and(Sink.Events[High(Sink.Events)].Y=-200),'negative monitor coordinates are preserved');
   Check(Apply('a','{"type":"move","x":1,"y":1}'),'normalized bottom-right move accepted');Check((Sink.Events[High(Sink.Events)].X=-1)and(Sink.Events[High(Sink.Events)].Y=879),'right and bottom edges remain inside the stream');
   N:=Length(Sink.Events);Check(not Apply('a','{"type":"move","x":1.1,"y":0}'),'out-of-region mouse input rejected');Check(Length(Sink.Events)=N,'invalid position sends no native event');
   Check(Apply('a','{"type":"button","x":0.5,"y":0.5,"button":0,"down":true}'),'mouse button moves to the intended point before pressing');
   Check((Sink.Events[High(Sink.Events)-1].Kind=riMove)and(Sink.Events[High(Sink.Events)].Kind=riButton),'click ordering follows cursor placement');
   Check(Apply('a','{"type":"key","code":"ControlLeft","down":true}'),'modifier can be held');
   Check(Apply('a','{"type":"suspend"}'),'temporary page blur can release held input without ending control');
   Check((Sink.Events[High(Sink.Events)].Kind=riButton)and not Sink.Events[High(Sink.Events)].Down,'suspension releases held mouse buttons');
   Check(not Control.Claim('b'),'another viewer cannot take ownership during temporary focus loss');
   N:=Length(Sink.Events);Check(not Apply('b','{"type":"suspend"}')and(Length(Sink.Events)=N),'another viewer cannot suspend the active controller input');
   Check(Apply('a','{"type":"key","code":"ControlLeft","down":true}'),'the same controller can continue without another claim');
   Check(Apply('a','{"type":"button","x":0.5,"y":0.5,"button":0,"down":true}'),'mouse input resumes after focus returns');
   Control.Release('a');Check((Sink.Events[High(Sink.Events)].Kind=riButton)and not Sink.Events[High(Sink.Events)].Down,'disconnect releases held mouse buttons');
   Check(Control.Claim('b'),'released session can be acquired by another viewer');
   Check(Apply('b','{"type":"text","text":"中文输入 Hello"}'),'UTF-8 text input accepted');Check(Sink.Events[High(Sink.Events)].Text=UnicodeString('中文输入 Hello'),'Unicode is passed to native text input unchanged');
   Check(Apply('b','{"type":"wheel","delta":-120}'),'wheel input accepted');Check(Sink.Events[High(Sink.Events)].Value=-120,'wheel direction is retained');
   Check(not Apply('b','{"type":"key","code":"Unknown","down":true}'),'unsupported key codes are rejected');
   Check(Apply('b','{"type":"key","code":"ArrowLeft","down":true}'),'navigation key accepted');
   Control.SetAllowed(False);Check(not Control.Claim('a'),'host revocation blocks new controllers');Check(not Sink.Events[High(Sink.Events)].Down,'host revocation releases held keys immediately');
   Control.SetAllowed(True);Check(Control.Claim('a'),'host can re-enable control while publishing');Control.NowMS:=8001;
   Check(Control.Claim('b'),'expired lease permits a new controller');Check(not Apply('a','{"type":"text","text":"stale"}'),'expired owner cannot send delayed input');
   Control.SetRunning(False);Check(not Control.Claim('a'),'stopping the stream revokes all control');Check(Pos('"allowed" : false',Control.Status('b'))>0,'web status reports control unavailable after stop');
   WriteLn('PASS ',Checks,' isolated remote-control mapping and lifecycle checks');
  finally Control.Free;end;
 except on E:Exception do begin WriteLn(E.Message);DumpExceptionBackTrace(Output);Halt(1);end;end;
end.
