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
var K:Integer;AssetIcon:HICON;Asset:TBitmap;AssetPath:UnicodeString;
begin
 for K:=0 to High(LogoNames)do begin
  Box:=TPaintBox(F.FindComponent(LogoNames[K]));Check((Box<>nil)and Assigned(Box.OnPaint),'real '+LogoNames[K]+' has a paint handler');
  N:=Math.Min(Box.Width,Box.Height);Check((N>=27)and(N<=54),'brand mark follows physical DPI size '+IntToStr(PPI));
  Actual.SetSize(Box.Width,Box.Height);Actual.Canvas.Brush.Color:=clWhite;Actual.Canvas.FillRect(0,0,Actual.Width,Actual.Height);
  Reference.SetSize(Box.Width,Box.Height);Reference.Canvas.Brush.Color:=clWhite;Reference.Canvas.FillRect(0,0,Reference.Width,Reference.Height);
  Icon:=HICON(LoadImageW(HInstance,'MAINICON',IMAGE_ICON,N,N,0));Check(Icon<>0,'MAINICON loads at '+IntToStr(N)+' pixels');
  try
   Check(DrawIconEx(Reference.Canvas.Handle,(Box.Width-N)div 2,(Box.Height-N)div 2,Icon,N,N,0,0,DI_NORMAL),'reference Y resource draws');
   TPaintAccess(Box).RenderInto(Actual.Canvas.Handle);GdiFlush;EqualPixels:=True;
   for Y:=0 to Actual.Height-1 do for X:=0 to Actual.Width-1 do
    if ColorToRGB(Actual.Canvas.Pixels[X,Y])<>ColorToRGB(Reference.Canvas.Pixels[X,Y])then EqualPixels:=False;
   Check(EqualPixels,'settings '+LogoNames[K]+' matches executable MAINICON exactly at '+IntToStr(PPI));
   AssetPath:=UTF8Decode(ExpandFileName('assets/youtmd.ico'));
   AssetIcon:=HICON(LoadImageW(0,PWideChar(AssetPath),IMAGE_ICON,N,N,LR_LOADFROMFILE));
   Check(AssetIcon<>0,'new Y icon asset loads independently');Asset:=TBitmap.Create;
   try
    Asset.SetSize(Box.Width,Box.Height);Asset.Canvas.Brush.Color:=clWhite;Asset.Canvas.FillRect(0,0,Asset.Width,Asset.Height);
    DrawIconEx(Asset.Canvas.Handle,(Box.Width-N)div 2,(Box.Height-N)div 2,AssetIcon,N,N,0,0,DI_NORMAL);GdiFlush;
    EqualPixels:=True;for Y:=0 to Asset.Height-1 do for X:=0 to Asset.Width-1 do
     if ColorToRGB(Asset.Canvas.Pixels[X,Y])<>ColorToRGB(Reference.Canvas.Pixels[X,Y])then EqualPixels:=False;
    Check(EqualPixels,'compiled MAINICON contains the new Y asset, not the old clock');
   finally Asset.Free;DestroyIcon(AssetIcon);end;
   if ExportImage then with TPortableNetworkGraphic.Create do try Assign(Actual);SaveToFile(Base+'/'+LogoNames[K]+'-'+IntToStr(PPI)+'.png');finally Free;end;
  finally DestroyIcon(Icon);end;
 end;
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
   F.Position:=poDesigned;F.SetBounds(20000,20000,F.Width,F.Height);Check(F.Caption='Youtmd','settings title uses exact product brand');
   for J:=0 to High(Sizes)do begin PPI:=Sizes[J];if F.PixelsPerInch<>PPI then F.AutoAdjustLayout(lapAutoAdjustForDPI,F.PixelsPerInch,PPI,1,1);RenderLogo(True);end;
   UsersBefore:=NativeGetGuiResources(GetCurrentProcess,1);
   for I:=0 to 29 do begin
    Box:=TPaintBox(F.FindComponent('ApplicationBrandLogo'));
    Box.SetBounds(Box.Left,Box.Top,27+(I mod 3)*13,27+(I mod 3)*13);
    Actual.SetSize(Box.Width,Box.Height);TPaintAccess(Box).RenderInto(Actual.Canvas.Handle);
   end;
   UsersAfter:=NativeGetGuiResources(GetCurrentProcess,1);
   Check(UsersAfter<=UsersBefore+1,'repeated target-size changes release old native icon handles');
   Check(not F.Visible and not IsWindowVisible(F.Handle),'all settings/logo fixtures remain hidden');
  finally Actual.Free;Reference.Free;F.Free;end;
  StopTestDesktopServices;HideTestApplicationWindow;SetEnvironmentVariableW('LOCALAPPDATA',PWideChar(UTF8Decode(Previous)));
  WriteLn('PASS ',Checks,' Youtmd brand, preserved data and native resource-logo checks');
 except on E:Exception do begin WriteLn('FAIL ',E.ClassName,': ',E.Message);Halt(1);end;end;
end.
