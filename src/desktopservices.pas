
Unit DesktopServices;
{$mode objfpc}{$H+}

Interface

Uses Windows,SysUtils,NativeShare,CursorThemes,WidgetManager;

Type TDesktopServices = Class
  Public Share: TNativeShare;
    Cursors: TCursorManager;
    Clocks: TWidgetManager;
    constructor Create(ClockHost:HWND=0;AllowSystemCursorChanges:Boolean=True);
    destructor Destroy;
    override;
End;
Function Services: TDesktopServices;
Procedure StopServices;
procedure InitializeServices(ClockHost:HWND;AllowSystemCursorChanges:Boolean=True);

Implementation

Var Instance: TDesktopServices;ServiceClockHost:HWND;ServiceCursorChangesAllowed:Boolean=True;
  constructor TDesktopServices.Create(ClockHost:HWND;AllowSystemCursorChanges:Boolean);
Begin
  inherited Create;
  Share := TNativeShare.Create;
  Cursors := TCursorManager.Create(AllowSystemCursorChanges);
  Clocks := TWidgetManager.Create(ClockHost);
End;
destructor TDesktopServices.Destroy;
Begin
  Clocks.Free;
  Cursors.Free;
  Share.Free;
  inherited;
End;
Function Services: TDesktopServices;
Begin
  If Instance=Nil Then Instance := TDesktopServices.Create(ServiceClockHost,ServiceCursorChangesAllowed);
  Result := Instance;
End;
procedure InitializeServices(ClockHost:HWND;AllowSystemCursorChanges:Boolean);
begin
  if Instance<>nil then raise Exception.Create('Desktop services are already initialized');
  if(ClockHost<>0)and not IsWindow(ClockHost)then raise Exception.Create('Desktop clock host is not a valid window');
  ServiceClockHost:=ClockHost;ServiceCursorChangesAllowed:=AllowSystemCursorChanges;
  Instance:=TDesktopServices.Create(ServiceClockHost,ServiceCursorChangesAllowed);
end;
Procedure StopServices;
Begin
  FreeAndNil(Instance);
End;
finalization StopServices;
End.
