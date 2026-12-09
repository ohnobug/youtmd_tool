program WindowCaptureTargetTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,Process,
 WindowCaptureTarget,ScreenSelector,CaptureSelectionChrome,TestWindowIsolation;
type TSelectorFixture=class(TScreenSelector)
 public Mode:Integer;TargetBounds:TRect;function ShowModal:Integer;override;end;
var Bottom,Top,Helper:TForm;Source,Image:TBitmap;Selector:TSelectorFixture;Target:TCaptureWindowTarget;
 Bounds,R,Expected:TRect;Point:TPoint;I,Checks:Integer;Action:TCaptureAction;Region,Hole:HRGN;Child:TProcess;ChildWindow,Candidate:HWND;ChildTitle:UnicodeString;Deadline:QWord;ForeignPID:DWORD;RunID:TGUID;
procedure Check(OK:Boolean;const Msg:string);
begin Inc(Checks);if not OK then raise Exception.Create(Msg);WriteLn('PASS ',Msg);end;
function TSelectorFixture.ShowModal:Integer;
var P:TPoint;Style:PtrInt;WasEnabled:Boolean;Foreground:HWND;
begin
 Foreground:=GetForegroundWindow;HandleNeeded;WasEnabled:=Enabled;Enabled:=False;
 Style:=GetWindowLongPtrW(Handle,GWL_EXSTYLE);SetWindowLongPtrW(Handle,GWL_EXSTYLE,Style or WS_EX_NOACTIVATE);
 try Visible:=True;ShowWindow(Handle,SW_SHOWNOACTIVATE);
 finally SetWindowLongPtrW(Handle,GWL_EXSTYLE,Style);Enabled:=WasEnabled;end;
 Check((GetWindow(Handle,GW_OWNER)=0)and(FormStyle=fsSystemStayOnTop),'selection overlay is independent of the workspace and system topmost');
 SendMessageW(Handle,WM_SYSCOMMAND,SC_MINIMIZE,0);Hide;ShowWindow(Handle,SW_HIDE);
 Check(IsWindowVisible(Handle)and not IsIconic(Handle),'active screenshot/recording/live selection rejects native minimize and accidental hiding');
 P:=Types.Point((TargetBounds.Left+TargetBounds.Right)div 2-Left,(TargetBounds.Top+TargetBounds.Bottom)div 2-Top);
 OnMouseMove(Self,[],P.X,P.Y);OnMouseDown(Self,mbLeft,[],P.X,P.Y);
 if Mode=1 then begin Inc(P.X,45);Inc(P.Y,35);OnMouseMove(Self,[ssLeft],P.X,P.Y);end;
 OnMouseUp(Self,mbLeft,[],P.X,P.Y);Result:=ModalResult;
 Check(GetForegroundWindow=Foreground,'native window picking never changes the user foreground');
end;
function OwnWindow(const Caption:string;const Area:TRect):TForm;
begin
 Result:=TForm.CreateNew(nil);Result.Caption:=Caption;Result.BorderStyle:=bsNone;Result.Position:=poDesigned;Result.ShowInTaskbar:=stNever;
 Result.SetBounds(Area.Left,Area.Top,Area.Right-Area.Left,Area.Bottom-Area.Top);Result.HandleNeeded;
 SetWindowLongPtrW(Result.Handle,GWL_EXSTYLE,GetWindowLongPtrW(Result.Handle,GWL_EXSTYLE)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
 ShowWindow(Result.Handle,SW_SHOWNOACTIVATE);SetWindowPos(Result.Handle,HWND_TOPMOST,Area.Left,Area.Top,Area.Right-Area.Left,Area.Bottom-Area.Top,SWP_NOACTIVATE);
end;
begin
 try
  Application.Initialize;HideTestApplicationWindow;
  if ParamStr(1)='--foreign'then begin
   ChildTitle:=UTF8Decode(ParamStr(2));ChildWindow:=CreateWindowExW(WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE,'STATIC',PWideChar(ChildTitle),WS_POPUP,26000,26000,240,160,0,0,HInstance,nil);
   if ChildWindow=0 then RaiseLastOSError;
   // HWND discovery alone is not a readiness signal: CreateWindowEx publishes
   // the title before these process-local properties are initialized. Keep a
   // deliberate delay so this ordering is exercised on every regression run.
   Sleep(StrToIntDef(ParamStr(3),0));
   if not SetPropW(ChildWindow,'WinControl',1)then RaiseLastOSError;
   ShowWindow(ChildWindow,SW_SHOWNOACTIVATE);
   if not SetPropW(ChildWindow,'OWC.Test.Ready',GetCurrentProcessID)then RaiseLastOSError;
   Deadline:=GetTickCount64+15000;
   while(GetPropW(ChildWindow,'OWC.Test.Stop')=0)and(GetTickCount64<Deadline)do Sleep(10);
   RemovePropW(ChildWindow,'OWC.Test.Ready');RemovePropW(ChildWindow,'WinControl');DestroyWindow(ChildWindow);Halt(0);
  end;
  Bottom:=nil;Top:=nil;Helper:=nil;Source:=TBitmap.Create;Image:=nil;
  try
   Child:=TProcess.Create(nil);ChildWindow:=0;
   try
    CreateGUID(RunID);ChildTitle:='OWC.ForeignCaptureFixture.'+UnicodeString(IntToStr(GetCurrentProcessID)+GUIDToString(RunID));Child.Executable:=ExpandFileName(ParamStr(0));Child.Parameters.Add('--foreign');Child.Parameters.Add(UTF8Encode(ChildTitle));Child.Parameters.Add('125');Child.Options:=[poNoConsole];Child.Execute;Deadline:=GetTickCount64+5000;
    repeat
     Candidate:=FindWindowW('STATIC',PWideChar(ChildTitle));ForeignPID:=0;
     if Candidate<>0 then GetWindowThreadProcessID(Candidate,@ForeignPID);
     if ForeignPID=Child.ProcessID then ChildWindow:=Candidate;
     if(ChildWindow<>0)and(GetPropW(ChildWindow,'OWC.Test.Ready')=Child.ProcessID)and IsWindowVisible(ChildWindow)then Break;
     if not Child.Running then Break;Sleep(10);
    until GetTickCount64>=Deadline;
    Check((ChildWindow<>0)and GetWindowRect(ChildWindow,R),'separate-process window fixture appears entirely offscreen');
    for I:=0 to Screen.MonitorCount-1 do Check(not IntersectRect(Expected,R,Screen.Monitors[I].BoundsRect),'foreign fixture does not intersect visible monitor '+IntToStr(I));
    GetWindowThreadProcessID(ChildWindow,@ForeignPID);
    Check((ForeignPID=Child.ProcessID)and(GetPropW(ChildWindow,'OWC.Test.Ready')=Child.ProcessID),'this run waits for its exact child process to publish initialized window state');
    Check((ForeignPID<>GetCurrentProcessID)and(GetPropW(ChildWindow,'WinControl')=1),'foreign LCL property is an intentionally non-dereferenceable process-local pointer');
    Check(CaptureWindowEligible(ChildWindow,0),'foreign LCL applications remain eligible without dereferencing their object pointers');Target:=FindCaptureWindowAt(Types.Point(26120,26080));Check(Target.Window=ChildWindow,'foreign HWND is still selected normally through Win32 bounds');
   finally
    ForeignPID:=0;if ChildWindow<>0 then GetWindowThreadProcessID(ChildWindow,@ForeignPID);
    if(ChildWindow<>0)and(ForeignPID=Child.ProcessID)then SetPropW(ChildWindow,'OWC.Test.Stop',1);
    if Child.Running and not Child.WaitOnExit(5000)then Child.Terminate(1);Child.Free;
   end;
   Bounds:=Types.Rect(22000,22000,22340,22260);Bottom:=OwnWindow('要你命3000 — 设置',Bounds);Point:=Types.Point(22170,22130);
   Check(CaptureWindowBounds(Bottom.Handle,R)and EqualRect(R,Bounds),'DWM/native visible bounds preserve physical offscreen coordinates');
   Check(CaptureWindowEligible(Bottom.Handle,0),'the normal application settings window remains eligible');
   Target:=FindCaptureWindowAt(Point);Check(Target.Window=Bottom.Handle,'actual HWND under the point is identified without reading screen pixels');
   Top:=OwnWindow('Own upper target',Types.Rect(22080,22060,22280,22200));Target:=FindCaptureWindowAt(Point);Check(Target.Window=Top.Handle,'topmost eligible window wins overlapping bounds');
   Target:=FindCaptureWindowAt(Point,Top.Handle);Check(Target.Window=Bottom.Handle,'selector/excluded HWND is ignored while the underlying window remains selectable');
   SetPropW(Top.Handle,'OffWorkCountdown.CaptureHelper',1);Target:=FindCaptureWindowAt(Point);Check(Target.Window=Bottom.Handle,'capture helper surfaces are skipped');RemovePropW(Top.Handle,'OffWorkCountdown.CaptureHelper');
   Helper:=OwnWindow('Helper owned popup',Types.Rect(22090,22070,22270,22190));SetWindowLongPtrW(Helper.Handle,GWLP_HWNDPARENT,Top.Handle);SetPropW(Top.Handle,'OffWorkCountdown.CaptureHelper',1);
   Target:=FindCaptureWindowAt(Point);Check(Target.Window=Bottom.Handle,'owned recording/live accessories are excluded with their helper owner');RemovePropW(Top.Handle,'OffWorkCountdown.CaptureHelper');Helper.Free;Helper:=nil;
   Region:=CreateRectRgn(0,0,200,140);Hole:=CreateRectRgn(20,20,180,120);CombineRgn(Region,Region,Hole,RGN_DIFF);DeleteObject(Hole);SetWindowRgn(Top.Handle,Region,False);
   Target:=FindCaptureWindowAt(Point);Check(Target.Window=Bottom.Handle,'a native frame hole does not cover the real target underneath');Top.Free;Top:=nil;
   Source.SetSize(900,700);Source.Canvas.Brush.Color:=clAqua;Source.Canvas.FillRect(0,0,900,700);
   for I:=0 to 1 do begin
    Selector:=TSelectorFixture.CreateSelector(smScreenshot,Source,21800,21800);Selector.Mode:=I;Selector.TargetBounds:=Bounds;
    try Action:=Selector.Execute(R,Image);
     try
      Check(Action=caEdit,'F1 release enters temporary editing');
      if I=0 then Expected:=Bounds else Expected:=Types.Rect(Point.X,Point.Y,Point.X+45,Point.Y+35);
      Check(EqualRect(R,Expected),'single click selects native bounds while deliberate drag remains a free rectangle '+IntToStr(I));
      Check((Image<>nil)and(Image.Width=Expected.Right-Expected.Left)and(Image.Height=Expected.Bottom-Expected.Top),'selection exports the actual ROI pixel dimensions');
      Check(ColorToRGB(Image.Canvas.Pixels[0,0])=ColorToRGB(clAqua),'hover selection never composites frame pixels into the frozen capture');
     finally Image.Free;Image:=nil;end;
    finally Selector.Free;end;
   end;
   for I:=1 to 2 do begin
    Selector:=TSelectorFixture.CreateSelector(TSelectMode(I),Source,21800,21800);Selector.Mode:=0;Selector.TargetBounds:=Bounds;
    try
     Action:=Selector.Execute(R,Image);
     Check((Action=caRegion)and(Image=nil)and EqualRect(R,Bounds),'recording/live single click selects exact native HWND bounds without creating screenshot bytes');
     Check(Selector.FormStyle=fsSystemStayOnTop,'recording/live free-selection overlay is system topmost');
    finally Image.Free;Image:=nil;Selector.Free;end;
    Selector:=TSelectorFixture.CreateSelector(TSelectMode(I),Source,21800,21800);Selector.Mode:=1;Selector.TargetBounds:=Bounds;
    try Action:=Selector.Execute(R,Image);Check((Action=caRegion)and(Image=nil),'recording/live keep their independent manual region-only contract');finally Image.Free;Image:=nil;Selector.Free;end;
   end;
   R:=CaptureInspectorBounds(Types.Point(300,200),Types.Rect(200,100,600,400),Types.Rect(0,0,1200,800),194,250);
   Check(not IntersectRect(Expected,R,Types.Rect(200,100,600,400)),'magnifier chooses an available position outside the selected ROI');
   Check(TestApplicationWindowIsolated,'all synthetic native windows retain isolated application proxy styling');
   WriteLn('PASS ',Checks,' native HWND targeting and frozen selection checks');
  finally Helper.Free;Top.Free;Bottom.Free;Image.Free;Source.Free;end;
 except on E:Exception do begin WriteLn('FAIL ',E.Message);Halt(1);end;end;
end.
