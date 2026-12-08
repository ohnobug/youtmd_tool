program EmptyCaptureTests;
{$mode objfpc}{$H+}
uses Interfaces,Forms,Controls,SysUtils,Types,Graphics,ScreenSelector;
type TSelector=class(TScreenSelector)
 public Calls:Integer;function ShowModal:Integer;override;end;
function TSelector.ShowModal:Integer;
begin Inc(Calls);Result:=mrOK;end;
var Source,Image:TBitmap;Selector:TSelector;R:TRect;Mode:TSelectMode;Checks:Integer;
procedure Check(OK:Boolean;const Name:string);
begin Inc(Checks);if not OK then raise Exception.Create(Name);WriteLn('PASS ',Name);end;
begin
 try
  Application.Initialize;
  for R in[Rect(1,2,1,8),Rect(1,2,8,2),Rect(5,5,2,2),Rect(-MaxInt,0,MaxInt,100)]do begin
   Image:=CaptureRectangle(R);try Check(Image=nil,'invalid capture bounds skip bitmap and screen capture');finally Image.Free;end;
  end;
  Source:=TBitmap.Create;
  try
   for Mode:=Low(TSelectMode)to High(TSelectMode)do begin
    Selector:=TSelector.CreateSelector(Mode,Source,0,0);
    try
     Check(Selector.Execute(R,Image)=caNone,'empty desktop cancels selection');
     Check((Selector.Calls=0)and(Image=nil)and IsRectEmpty(R),'empty desktop never opens modal UI or returns an image');
    finally Selector.Free;end;
   end;
   Source.SetSize(64,48);Selector:=TSelector.CreateSelector(smScreenshot,Source,0,0);
   try
    Check(Selector.Execute(R,Image)=caNone,'zero-size selection cancels despite an OK modal result');
    Check((Selector.Calls=1)and(Image=nil),'zero-size selection never creates an editor bitmap');
   finally Selector.Free;end;
  finally Source.Free;end;
  WriteLn('PASS ',Checks,' empty capture checks; no desktop capture or user input');
 except on E:Exception do begin WriteLn('FAIL ',E.Message);Halt(1);end;end;
end.
