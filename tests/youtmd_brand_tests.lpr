program YoutmdBrandTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Math,Windows,Types,Controls,Graphics,ExtCtrls,
 AppLanguage,AppConfig,SettingsDialog,TestWindowIsolation;
type TPaintAccess=class(TPaintBox)
 procedure RenderInto(DC:HDC);
end;
const Aliases:array[0..5]of string=('Youtmd','YOUTMD','妮挺萌哒','妮挺萌嗒','办工具王','要你命3000');
 Sizes:array[0..2]of Integer=(96,144,192);
 LogoNames:array[0..1]of string=('ApplicationBrandLogo','AboutBrandLogo');
var Base,Previous:string;L,OldLanguage:TAppLanguage;Config,Restored:TClockConfig;
 F:TClockSettingsForm;Box:TPaintBox;Actual,Reference:TBitmap;Icon:HICON;
 Checks,I,J,X,Y,N,PPI,UsersBefore,UsersAfter:Integer;EqualPixels:Boolean;
function NativeGetGuiResources(Process:THandle;Flags:DWORD):DWORD;stdcall;external 'user32.dll' name 'GetGuiResources';
procedure Check(OK:Boolean;const Text:string);
begin Inc(Checks);if not OK then raise Exception.Create(Text);WriteLn('PASS ',Text);end;
procedure TPaintAccess.RenderInto(DC:HDC);
begin Canvas.Handle:=DC;try Paint;finally Canvas.Handle:=0;end;end;
procedure RenderLogo(ExportImage:Boolean);
var K,W,H:Integer;Image:TPortableNetworkGraphic;Stream:TResourceStream;Dest:TRect;
begin
 Image:=TPortableNetworkGraphic.Create;
 try
  Stream:=TResourceStream.Create(HInstance,'YOUTMD_WORDMARK',RT_RCDATA);
  try Image.LoadFromStream(Stream);finally Stream.Free;end;
  Check(Image.Width>Image.Height*2,'image-gen horizontal wordmark is embedded as a PNG image');
  for K:=0 to High(LogoNames)do begin
   Box:=TPaintBox(F.FindComponent(LogoNames[K]));Check((Box<>nil)and Assigned(Box.OnPaint),'real '+LogoNames[K]+' has a paint handler');
   Check((Box.Width>Box.Height*2)and(Box.Width<Box.Height*5),'app wordmark stays horizontal at DPI '+IntToStr(PPI));
   Actual.SetSize(Box.Width,Box.Height);Actual.Canvas.Brush.Color:=clWhite;Actual.Canvas.FillRect(0,0,Actual.Width,Actual.Height);
   Reference.SetSize(Box.Width,Box.Height);Reference.Canvas.Brush.Color:=clWhite;Reference.Canvas.FillRect(0,0,Reference.Width,Reference.Height);
   W:=Box.Width;H:=Round(W*Image.Height/Image.Width);if H>Box.Height then begin H:=Box.Height;W:=Round(H*Image.Width/Image.Height);end;Dest:=Types.Rect((Box.Width-W)div 2,(Box.Height-H)div 2,(Box.Width-W)div 2+W,(Box.Height-H)div 2+H);Reference.Canvas.StretchDraw(Dest,Image);
   TPaintAccess(Box).RenderInto(Actual.Canvas.Handle);GdiFlush;EqualPixels:=True;
   for Y:=0 to Actual.Height-1 do for X:=0 to Actual.Width-1 do
    if ColorToRGB(Actual.Canvas.Pixels[X,Y])<>ColorToRGB(Reference.Canvas.Pixels[X,Y])then EqualPixels:=False;
   Check(EqualPixels,'native '+LogoNames[K]+' displays the actual rectangular PNG at DPI '+IntToStr(PPI));
   Check(ColorToRGB(Actual.Canvas.Pixels[0,0])=clWhite,'generated image keeps a clean transparent outer margin');
   if ExportImage then with TPortableNetworkGraphic.Create do try Assign(Actual);SaveToFile(Base+'/'+LogoNames[K]+'-'+IntToStr(PPI)+'.png');finally Free;end;
  end;
 finally Image.Free;end;
end;

begin
 try
  Base:=ExpandFileName('lib/youtmd-brand/profile-'+IntToStr(GetCurrentProcessId));ForceDirectories(Base);
  Previous:=SysUtils.GetEnvironmentVariable('LOCALAPPDATA');SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Base)));
  Application.Initialize;Application.ShowMainForm:=False;HideTestApplicationWindow;InitializeTestDesktopServices;
  Config:=LoadConfig;Config.TitleText:='妮挺萌哒';Config.HeadingText:='YOUTMD';Config.BadgeText:='办工具王';
  Config.StartLabel:='用户自定 上班';Config.EndLabel:='用户自定 下班';SaveConfig(Config);
  Check(Pos('OffWorkCountdown',ConfigFileName)>0,'existing configuration folder identity is preserved');
  for L:=Low(TAppLanguage)to High(TAppLanguage)do begin
   SelectApplicationLanguage(LanguageCodes[L]);Check(ProductName='Youtmd','exact product name in '+LanguageCodes[L]);
   for I:=Low(Aliases)to High(Aliases)do begin
    Check(Tr(Aliases[I])='Youtmd','complete legacy UI brand normalizes in '+LanguageCodes[L]);
    for OldLanguage:=Low(TAppLanguage)to High(TAppLanguage)do
     Check(TrFrom(Aliases[I],OldLanguage)='Youtmd','legacy UI brand source language '+LanguageCodes[OldLanguage]+' → '+LanguageCodes[L]);
   end;
   Restored:=LoadConfig;Check((Restored.TitleText=Config.TitleText)and(Restored.HeadingText=Config.HeadingText)and
     (Restored.BadgeText=Config.BadgeText)and(Restored.StartLabel=Config.StartLabel)and(Restored.EndLabel=Config.EndLabel),
     'user clock text is never renamed in '+LanguageCodes[L]);
  end;
  SelectApplicationLanguage('zh-CN');F:=TClockSettingsForm.CreateSettings(nil,Config);Actual:=TBitmap.Create;Reference:=TBitmap.Create;
  try
   F.Position:=poDesigned;F.SetBounds(20000,20000,F.Width,F.Height);Check(F.Caption='Youtmd','settings title uses exact product brand');Check(F.FindComponent('ApplicationBrandTagline')=nil,'app has no advertising subtitle');
   for J:=0 to High(Sizes)do begin PPI:=Sizes[J];if F.PixelsPerInch<>PPI then F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);RenderLogo(True);end;
   UsersBefore:=NativeGetGuiResources(GetCurrentProcess,1);
   for I:=0 to 29 do begin
    Box:=TPaintBox(F.FindComponent('ApplicationBrandLogo'));
    Box.SetBounds(Box.Left,Box.Top,111+(I mod 3)*24,28+(I mod 3)*6);
    Actual.SetSize(Box.Width,Box.Height);TPaintAccess(Box).RenderInto(Actual.Canvas.Handle);
   end;
   UsersAfter:=NativeGetGuiResources(GetCurrentProcess,1);
   Check(UsersAfter<=UsersBefore+1,'repeated image repaint and size changes do not leak native handles');
   Check(not F.Visible and not IsWindowVisible(F.Handle),'all settings/logo fixtures remain hidden');
  finally Actual.Free;Reference.Free;F.Free;end;
  StopTestDesktopServices;HideTestApplicationWindow;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));
  WriteLn('PASS ',Checks,' Youtmd brand, preserved data and native resource-logo checks');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);Halt(1);end;end;
end.
