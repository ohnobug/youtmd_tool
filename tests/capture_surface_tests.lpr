program CaptureSurfaceTests;
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Graphics,Controls,ScreenSelector,
 CaptureEditOverlay,TestWindowIsolation;
type TPixels=array[0..MaxInt div SizeOf(DWORD)-1]of DWORD;PPixels=^TPixels;
var Checks,X,Y,Mode,W,H,BaseX,BaseY,SizeIndex,I:Integer;SourceDC:HDC;SourceBitmap,OldBitmap:HBITMAP;
 Info:TBitmapInfo;Pixels:Pointer;Captured,Shade,Painted:TBitmap;Selector:TScreenSelector;
 R:TRect;Expected,Actual:COLORREF;Previous,Profile:string;Hook:HHOOK;Activations:Integer;
 BeforeGDI:DWORD;Rejected:Boolean;
procedure Check(OK:Boolean;const Detail:string);
begin Inc(Checks);if not OK then raise Exception.Create(Detail);WriteLn('PASS ',Detail);Flush(Output);end;
function NoActivate(Code:Integer;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
begin if(Code=HCBT_ACTIVATE)or(Code=HCBT_SETFOCUS)then begin Inc(Activations);Exit(1);end;Result:=CallNextHookEx(Hook,Code,WP,LP);end;
function Pattern(PX,PY:Integer):DWORD;
begin Result:=DWORD(40+(PX*3 mod 170))or(DWORD(55+(PY*5 mod 150))shl 8)or(DWORD(70+((PX+PY)*7 mod 160))shl 16);end;
function Dimmed(C:DWORD):COLORREF;
begin Result:=RGB((GetBValue(C)*140+127)div 255,(GetGValue(C)*140+127)div 255,(GetRValue(C)*140+127)div 255);end;
function Near(A,B:COLORREF):Boolean;
begin Result:=(Abs(Integer(GetRValue(A))-Integer(GetRValue(B)))<=2)and(Abs(Integer(GetGValue(A))-Integer(GetGValue(B)))<=2)and(Abs(Integer(GetBValue(A))-Integer(GetBValue(B)))<=2);end;
procedure CheckOpaque(Bitmap:TBitmap);
var Native:Windows.TBitmap;PX,PY:Integer;Row:PCardinal;OK:Boolean;
begin
 FillChar(Native,SizeOf(Native),0);
 Check((Windows.GetObject(Bitmap.Handle,SizeOf(Native),@Native)=SizeOf(Native))and(Native.bmBitsPixel=32)and(Native.bmBits<>nil),
  'capture transfers a real 32-bpp native DIB without an intermediate stale LCL canvas');
 OK:=True;
 for PY:=0 to Native.bmHeight-1 do begin
  Row:=PCardinal(PtrUInt(Native.bmBits)+PtrUInt(PY)*PtrUInt(Native.bmWidthBytes));
  for PX:=0 to Native.bmWidth-1 do begin if(Row^shr 24)<>255 then OK:=False;Inc(Row);end;
 end;
 Check(OK,'every captured pixel has explicit opaque alpha, including initialized empty areas');
end;
procedure ReleaseSource;
begin if OldBitmap<>0 then SelectObject(SourceDC,OldBitmap);if SourceBitmap<>0 then DeleteObject(SourceBitmap);if SourceDC<>0 then DeleteDC(SourceDC);OldBitmap:=0;SourceBitmap:=0;SourceDC:=0;end;
procedure MakeSource(AlphaMode:Integer);
var A:DWORD;
begin
 FillChar(Info,SizeOf(Info),0);Info.bmiHeader.biSize:=SizeOf(Info.bmiHeader);Info.bmiHeader.biWidth:=W;Info.bmiHeader.biHeight:=-H;
 Info.bmiHeader.biPlanes:=1;Info.bmiHeader.biBitCount:=32;Info.bmiHeader.biCompression:=BI_RGB;
 SourceDC:=CreateCompatibleDC(0);SourceBitmap:=CreateDIBSection(SourceDC,Info,DIB_RGB_COLORS,Pixels,0,0);
 if(SourceDC=0)or(SourceBitmap=0)or(Pixels=nil)then RaiseLastOSError;OldBitmap:=SelectObject(SourceDC,SourceBitmap);
 for Y:=0 to H-1 do for X:=0 to W-1 do begin
  case AlphaMode of 0:A:=0;1:A:=255;2:if X<W div 2 then A:=0 else A:=255;else A:=(X*17+Y*13)and 255;end;
  PPixels(Pixels)^[Y*W+X]:=Pattern(X,Y)or(A shl 24);
 end;
 SetWindowOrgEx(SourceDC,BaseX,BaseY,nil);
end;
procedure SampleBackdrop(Bitmap:TBitmap;const Stage:string);
var PX,PY,J,K:Integer;Rows:array[0..2]of Integer;Columns:array[0..3]of Integer;
begin
 Rows[0]:=10;Rows[1]:=H div 2;Rows[2]:=H-10;
 Columns[0]:=10;Columns[1]:=W div 4;Columns[2]:=W*3 div 4;Columns[3]:=W-10;
 for J:=0 to High(Rows)do for K:=0 to High(Columns)do begin PX:=Columns[K];PY:=Rows[J];
  Expected:=Dimmed(Pattern(PX,PY));Actual:=ColorToRGB(Bitmap.Canvas.Pixels[PX,PY]);
  Check(Near(Actual,Expected),Format('%s mode=%d pixel=%d,%d RGB=%6.6x expected=%6.6x',[Stage,Mode,PX,PY,Actual,Expected]));
 end;
end;
begin
 Application.Initialize;HideTestApplicationWindow;Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
 Profile:=ExpandFileName('lib\capture-surface\profile-'+IntToStr(GetCurrentProcessID));ForceDirectories(Profile);
 SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Profile)));Hook:=SetWindowsHookEx(WH_CBT,@NoActivate,0,GetCurrentThreadID);
 try
  try
   for SizeIndex:=0 to 3 do begin
   case SizeIndex of 0:begin W:=37;H:=29;end;1:begin W:=320;H:=180;end;2:begin W:=1920;H:=1080;end;3:begin W:=3840;H:=2160;end;end;
   BaseX:=-W;BaseY:=-H;
   for Mode:=0 to 3 do begin
    Captured:=nil;Shade:=nil;Painted:=nil;Selector:=nil;
    try
     MakeSource(Mode);R:=Types.Rect(BaseX,BaseY,BaseX+W,BaseY+H);
     Captured:=CaptureDCRegion(SourceDC,R);Check((Captured<>nil)and(Captured.Width=W)and(Captured.Height=H),'real capture BitBlt preserves the requested negative-origin dimensions');
     Check(ColorToRGB(Captured.Canvas.Pixels[10,10])=RGB(GetBValue(Pattern(10,10)),GetGValue(Pattern(10,10)),GetRValue(Pattern(10,10))),'captured RGB matches the self-owned DIB before any LCL compositing');
     CheckOpaque(Captured);
     Shade:=DimScreenshotBackdrop(Captured);SampleBackdrop(Shade,'dim');
     Selector:=TScreenSelector.CreateSelector(smScreenshot,Captured,22000,22000);Painted:=TBitmap.Create;Painted.SetSize(W,H);Painted.Canvas.Brush.Color:=clBlack;Painted.Canvas.FillRect(0,0,W,H);
     Selector.Canvas.Handle:=Painted.Canvas.Handle;try Selector.OnPaint(Selector);finally Selector.Canvas.Handle:=0;end;
     SampleBackdrop(Painted,'selector');Check(not Selector.Visible,'fixture never displays the selector or captures the desktop');
     if(W=320)and(Mode=3)then begin
      SetWindowPos(Selector.Handle,0,22000,22000,W,H,SWP_NOACTIVATE or SWP_NOZORDER or SWP_NOSENDCHANGING);
      SendMessageW(Selector.Handle,WM_PRINTCLIENT,WPARAM(Painted.Canvas.Handle),PRF_CLIENT);SampleBackdrop(Painted,'native-double-buffered');
      Selector.DoubleBuffered:=False;
      SendMessageW(Selector.Handle,WM_PRINTCLIENT,WPARAM(Painted.Canvas.Handle),PRF_CLIENT);SampleBackdrop(Painted,'native-unbuffered');
     end;
     if W>=320 then begin
      Selector.OnMouseDown(Selector,mbLeft,[],W div 4,H div 4);Selector.OnMouseMove(Selector,[ssLeft],W*3 div 4,H*3 div 4);
      Selector.Canvas.Handle:=Painted.Canvas.Handle;try Selector.OnPaint(Selector);finally Selector.Canvas.Handle:=0;end;
      Expected:=RGB(GetBValue(Pattern(W div 2,H div 2)),GetGValue(Pattern(W div 2,H div 2)),GetRValue(Pattern(W div 2,H div 2)));
      Check(ColorToRGB(Painted.Canvas.Pixels[W div 2,H div 2])=Expected,'while dragging, selected pixels remain the exact unshaded RGB capture');
      Check(Near(ColorToRGB(Painted.Canvas.Pixels[W-10,H-10]),Dimmed(Pattern(W-10,H-10))),'while dragging, pixels outside selection remain consistently dimmed');
     end;
    finally Selector.Free;Painted.Free;Shade.Free;Captured.Free;ReleaseSource;end;
   end;
   end;
   W:=64;H:=48;BaseX:=-64;BaseY:=-48;MakeSource(3);
   try
    Captured:=CaptureDCRegion(SourceDC,Types.Rect(BaseX-10,BaseY-10,BaseX+W+10,BaseY+H+10));
    try
     Check((Captured.Width=W+20)and(Captured.Height=H+20),'capture can include blank space around a source surface');CheckOpaque(Captured);
     Check((ColorToRGB(Captured.Canvas.Pixels[0,0])=clBlack)and(ColorToRGB(Captured.Canvas.Pixels[W+19,H+19])=clBlack),
      'uncovered source pixels remain initialized black rather than uninitialized video memory');
     Check(ColorToRGB(Captured.Canvas.Pixels[20,20])=RGB(GetBValue(Pattern(10,10)),GetGValue(Pattern(10,10)),GetRValue(Pattern(10,10))),
      'blank source borders do not shift or corrupt valid pixels');
    finally Captured.Free;end;
    R:=Types.Rect(BaseX,BaseY,BaseX+W,BaseY+H);BeforeGDI:=GetGuiResources(GetCurrentProcess,0);
    for I:=0 to 49 do begin Captured:=CaptureDCRegion(SourceDC,R);Captured.Free;end;
    Check(GetGuiResources(GetCurrentProcess,0)<=BeforeGDI+1,'fifty captures release their memory DC bitmap and selected-object resources');
   finally ReleaseSource;end;
   Rejected:=False;Captured:=nil;BeforeGDI:=GetGuiResources(GetCurrentProcess,0);
   try Captured:=CaptureDCRegion(0,Types.Rect(0,0,32,32));except on E:EOSError do Rejected:=True;end;
   Captured.Free;Check(Rejected and(GetGuiResources(GetCurrentProcess,0)<=BeforeGDI),'an invalid source fails explicitly without publishing pixels or leaking GDI objects');
   Captured:=CaptureDCRegion(0,Types.Rect(0,0,0,20));Check(Captured=nil,'empty capture remains a no-op before requesting any DC');
   Check((Screen.FormCount=0)and(Activations=0)and not IsWindowVisible(Application.Handle),'all native resources are released with no activation');
   WriteLn('PASS ',Checks,' real GDI capture-to-selector surface checks, synthetic memory DC only');
  except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);DumpExceptionBackTrace(Output);ExitCode:=1;end;end;
 finally ReleaseSource;if Hook<>0 then UnhookWindowsHookEx(Hook);SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));end;
end.
