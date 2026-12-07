
Unit WidgetModel;
{$mode objfpc}{$H+}{$codepage utf8}

Interface

Uses AppLanguage, Classes,SysUtils,Math,Windows,DateUtils,Contnrs,fpjson,jsonparser,V16Storage,AppConfig,WorkClock,
ToolsConfig;

Const ZoneKeys: array[0..10] Of string = ('','China Standard Time','GMT Standard Time','Eastern Standard Time'
                                          ,'Tokyo Standard Time','Singapore Standard Time',
                                          'Romance Standard Time','E. South America Standard Time',
                                          'AUS Eastern Standard Time','Pacific Standard Time',
                                          'Arabian Standard Time');
  ZoneNames: array[0..10] Of string = ('本地时间','上海','伦敦','纽约','东京','新加坡','巴黎'
                                       ,'圣保罗','悉尼','洛杉矶','迪拜');

Type
  TClockTemplate = Record
    Group,Name,Kind: string;
  End;
  TClockInstance = Class
    Public
      ID,Name: string;
      TemplateIndex,X,Y,Monitor,Opacity,Scale,Theme,Accent: Integer;
      Enabled,Locked,ClickThrough,Seconds,Ticks,Format24: Boolean;
      Font,Zone,HandColor,StartLabel,EndLabel,IncomeLabel,Currency,Title: string;
      Zones: array[0..3] Of string;
      CityCount: Integer;
      Schedule: TWorkSchedule;
      DurationMS,AccumulatedMS,StartedAt: QWord;
      Running: Boolean;
      constructor Create(Template:Integer);
      Function Elapsed: QWord;
      Function Remaining: QWord;
      Procedure ToggleTimer;
      Procedure ResetTimer;
      Procedure Load(O:TJSONObject);
      Function JSON: TJSONObject;
  End;
  TClockCollection = Class
    Private FTemplates: array Of TClockTemplate;
      FItems: TObjectList;
      FConfigPath:string;
    Public
      constructor Create;
      destructor Destroy;
      override;
      Function Count: Integer;
      Function Item(Index:Integer): TClockInstance;
      Function Template(Index:Integer): TClockTemplate;
      Function Add(TemplateIndex:Integer): TClockInstance;
      Procedure Remove(C:TClockInstance);
      Function FirstOf(TemplateIndex:Integer): TClockInstance;
      Procedure Save;
  End;
Function ZoneTime(Const Zone:String; UTC:TDateTime): TDateTime;
Function UTCNow: TDateTime;

Implementation

Type
  TDynamicZone = Record
    Bias: LongInt;
    StandardName: array[0..31] Of WideChar;
    StandardDate: TSystemTime;
    StandardBias: LongInt;
    DaylightName: array[0..31] Of WideChar;
    DaylightDate: TSystemTime;
    DaylightBias: LongInt;
    KeyName: array[0..127] Of WideChar;
    Disabled: Byte;
  End;
Function EnumZone(Index:DWORD;out Z:TDynamicZone): DWORD;
stdcall;
external 'advapi32.dll' name 'EnumDynamicTimeZoneInformation';
Function ConvertZone(Z:Pointer;Const UTC:TSystemTime;out Local:TSystemTime): BOOL;
stdcall;
external 'kernel32.dll' name 'SystemTimeToTzSpecificLocalTimeEx';
Function UTCNow: TDateTime;

Var S: TSystemTime;
Begin
  GetSystemTime(S);
  Result := SystemTimeToDateTime(S);
End;
Function ZoneTime(Const Zone:String;UTC:TDateTime): TDateTime;

Var I: DWORD;
  Z: TDynamicZone;
  S,L: TSystemTime;
Begin
  DateTimeToSystemTime(UTC,S);
  If Zone='' Then
    Begin
      If Not ConvertZone(Nil,S,L)Then RaiseLastOSError;
      Exit(SystemTimeToDateTime(L));
    End;
  I := 0;
  While EnumZone(I,Z)=ERROR_SUCCESS Do
    Begin
      If UTF8Encode(WideString(PWideChar(@Z.KeyName[0])))=Zone Then
        Begin
          If Not ConvertZone(@Z,S,L)Then RaiseLastOSError;
          Exit(SystemTimeToDateTime(L));
        End;
      Inc(I);
    End;
  raise Exception.Create(Tr('未知时区：')+Zone);
End;
constructor TClockInstance.Create(Template:Integer);

Var C: TClockConfig;
  I: Integer;
Begin
  inherited Create;
  ID := RandomSecret;
  TemplateIndex := EnsureRange(Template,0,35);
  X := 80;
  Y := 80;
  Monitor := 0;
  Opacity := 100;
  Scale := 100;
  Theme := 0;
  Accent := $e97539;
  Font := 'Segoe UI';
  Seconds := True;
  Ticks := True;
  Format24 := True;
  Enabled := False;
  CityCount := 2;
  C := LoadConfig;
  Schedule := ConfigSchedule(C);
  StartLabel := C.StartLabel;
  EndLabel := C.EndLabel;
  IncomeLabel := C.IncomeLabel;
  Currency := C.CurrencyText;
  Title := C.TitleText;
  DurationMS := 25*60000;
  For I:=0 To 3 Do
    Zones[I] := ZoneKeys[I+1];
End;
Function TClockInstance.Elapsed: QWord;
Begin
  Result := AccumulatedMS;
  If Running Then Result := Result+(GetTickCount64-StartedAt);
End;
Function TClockInstance.Remaining: QWord;

Var E: QWord;
Begin
  E := Elapsed;
  If E>=DurationMS Then Result := 0
  Else Result := DurationMS-E;
End;
Procedure TClockInstance.ToggleTimer;
Begin
  If Running Then
    Begin
      AccumulatedMS := Elapsed;
      Running := False;
    End
  Else
    Begin
      StartedAt := GetTickCount64;
      Running := True;
    End;
End;
Procedure TClockInstance.ResetTimer;
Begin
  Running := False;
  AccumulatedMS := 0;
  StartedAt := 0;
End;
Procedure TClockInstance.Load(O:TJSONObject);

Var I: Integer;
  E: string;
Begin
  ID := O.Get('id',ID);
  Name := O.Get('name','');
  TemplateIndex := EnsureRange(O.Get('template',TemplateIndex),0,35);
  X := O.Get('x',X);
  Y := O.Get('y',Y);
  Monitor := Max(0,O.Get('monitor',0));
  Opacity := EnsureRange(O.Get('opacity',100),20,100);
  Scale := EnsureRange(O.Get('scale',100),60,200);
  Theme := EnsureRange(O.Get('theme',0),0,2);
  Accent := O.Get('accent',Accent);
  Font := O.Get('font',Font);
  Zone := O.Get('zone','');
  Enabled := O.Get('enabled',False);
  Locked := O.Get('locked',False);
  ClickThrough := O.Get('through',False);
  Seconds := O.Get('seconds',True);
  Ticks := O.Get('ticks',True);
  Format24 := O.Get('format24',True);
  HandColor := O.Get('hand','');
  CityCount := EnsureRange(O.Get('cities',2),2,4);
  For I:=0 To 3 Do
    Zones[I] := O.Get('zone'+IntToStr(I),Zones[I]);
  Schedule.StartMinute := O.Get('start',Schedule.StartMinute);
  Schedule.EndMinute := O.Get('end',Schedule.EndMinute);
  Schedule.MorningMinutes := O.Get('morning',Schedule.MorningMinutes);
  Schedule.AfternoonMinutes := O.Get('afternoon',Schedule.AfternoonMinutes);
  Schedule.WorkDaysMask := O.Get('days',Schedule.WorkDaysMask);
  Schedule.DailyPayCents := O.Get('pay',Schedule.DailyPayCents);
  if TemplateIndex in[8,10,13]then begin
    if not ValidateSchedule(CountdownSchedule(Schedule),E)then Schedule:=ConfigSchedule(LoadConfig);
  end else If Not ValidateSchedule(Schedule,E)Then Schedule := ConfigSchedule(LoadConfig);
  StartLabel := O.Get('startLabel',StartLabel);
  EndLabel := O.Get('endLabel',EndLabel);
  IncomeLabel := O.Get('incomeLabel',IncomeLabel);
  Currency := O.Get('currency',Currency);
  Title := O.Get('title',Title);
  DurationMS := EnsureRange(O.Get('duration',Int64(DurationMS)),Int64(1000),Int64(7*86400000));
  AccumulatedMS := Max(Int64(0),O.Get('elapsed',Int64(0)));
  Running := False;
  // Monotonic clocks resume paused after process restart.
End;
Function TClockInstance.JSON: TJSONObject;

Var I: Integer;
Begin
  Result := TJSONObject.Create;
  With Result Do
    Begin
      Add('id',ID);
      Add('name',Name);
      Add('template',TemplateIndex);
      Add('x',X);
      Add('y',Y);
      Add('monitor',Monitor);
      Add('opacity',Opacity);
      Add('scale',Scale);
      Add('theme',Theme);
      Add('accent',Accent);
      Add('font',Font);
      Add('zone',Zone);
      Add('enabled',Enabled);
      Add('locked',Locked);
      Add('through',ClickThrough);
      Add('seconds',Seconds);
      Add('ticks',Ticks);
      Add('format24',Format24);
      Add('hand',HandColor);
      Add('cities',CityCount);
      For I:=0 To 3 Do
        Add('zone'+IntToStr(I),Zones[I]);
      Add('start',Schedule.StartMinute);
      Add('end',Schedule.EndMinute);
      Add('morning',Schedule.MorningMinutes);
      Add('afternoon',Schedule.AfternoonMinutes);
      Add('days',Schedule.WorkDaysMask);
      Add('pay',Schedule.DailyPayCents);
      Add('startLabel',StartLabel);
      Add('endLabel',EndLabel);
      Add('incomeLabel',IncomeLabel);
      Add('currency',Currency);
      Add('title',Title);
      Add('duration',Int64(DurationMS));
      Add('elapsed',Int64(Elapsed));
    End;
End;
constructor TClockCollection.Create;

Var O: TJSONObject;
  D: TJSONData;
  A: TJSONArray;
  S: TStringList;
  I: Integer;
  C: TClockInstance;
  Old: TClockConfig;
Begin
  inherited;
  FConfigPath:=StatePath('widgets');
  FItems := TObjectList.Create(True);
  S := TStringList.Create;
  Try
    S.LoadFromFile(ToolsRoot+'\assets\clocks.json');
    D := GetJSON(S.Text);
    Try
      A := TJSONArray(D);
      SetLength(FTemplates,A.Count);
      For I:=0 To A.Count-1 Do
        Begin
          FTemplates[I].Group := A.Arrays[I].Strings[0];
          FTemplates[I].Name := A.Arrays[I].Strings[1];
          FTemplates[I].Kind := A.Arrays[I].Strings[2];
        End;
    Finally
      D.Free;
End;
Finally
  S.Free;
End;
If Length(FTemplates)<>36 Then raise Exception.Create(Tr('时钟目录应包含 36 种样式'));
O := LoadState('widgets');
Try
  D := O.Find('instances');
  If D is TJSONArray Then
    Begin
      A := TJSONArray(D);
      For I:=0 To Min(A.Count,128)-1 Do
        Begin
          C := TClockInstance.Create(0);
          Try
            C.Load(A.Objects[I]);
            FItems.Add(C);
          Except
            C.Free;
            raise;
        End;
    End;
End
Else
  Begin
    Old := LoadConfig;
    If Old.HasPosition Then
      Begin
        C := Add(12);
        C.Enabled := True;
        C.X := Old.X;
        C.Y := Old.Y;
        C.Opacity := Old.OpacityPercent;
      End;
  End;
Finally
  O.Free;
End;
End;
destructor TClockCollection.Destroy;
Begin
  FItems.Free;
  inherited;
End;
Function TClockCollection.Count: Integer;
Begin
  Result := FItems.Count;
End;
Function TClockCollection.Item(Index:Integer): TClockInstance;
Begin
  Result := TClockInstance(FItems[Index]);
End;
Function TClockCollection.Template(Index:Integer): TClockTemplate;
Begin
  Result := FTemplates[Index];
End;
Function TClockCollection.Add(TemplateIndex:Integer): TClockInstance;
Begin
  If Count>=128 Then raise Exception.Create(Tr('最多显示 128 个时钟实例'));
  Result := TClockInstance.Create(TemplateIndex);
  FItems.Add(Result);
End;
Procedure TClockCollection.Remove(C:TClockInstance);
Begin
  FItems.Remove(C);
End;
Function TClockCollection.FirstOf(TemplateIndex:Integer): TClockInstance;

Var I: Integer;
Begin
  Result := Nil;
  For I:=0 To Count-1 Do
    If Item(I).TemplateIndex=TemplateIndex Then begin if Result=nil then Result:=Item(I);if Item(I).Enabled then Exit(Item(I));end;
End;
Procedure TClockCollection.Save;

Var O: TJSONObject;
  A: TJSONArray;
  I: Integer;
Begin
  // A collection belongs to the configuration it was loaded from. In
  // particular, an environment switch during test cleanup must never redirect
  // this instance's final save into somebody else's profile.
  if not SameText(FConfigPath,StatePath('widgets'))then
    raise Exception.Create(Tr('配置目录在运行期间发生变化，已阻止跨目录保存，请重启程序。'));
  O := TJSONObject.Create;
  A := TJSONArray.Create;
  O.Add('instances',A);
  Try
    For I:=0 To Count-1 Do
      A.Add(Item(I).JSON);
    SaveState('widgets',O);
  Finally
    O.Free;
End;
End;
End.
