unit WorkClock;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses AppLanguage, SysUtils, DateUtils, Math;

type
  TWorkState = (ssBefore, ssWorking, ssFinished, ssBreak, ssRest);
  TWorkSchedule = record
    StartMinute, EndMinute, MorningMinutes, AfternoonMinutes: Integer;
    WorkDaysMask: Byte;
    DailyPayCents: Int64;
  end;
  TShiftInfo = record
    State: TWorkState;
    StartsAt, EndsAt, NextStart: TDateTime;
    RemainingSeconds: Int64;
    RemainingMilliseconds: Int64;
    PaidMilliseconds, TotalPaidMilliseconds, IncomeCents: Int64;
    Progress: Double;
  end;

function CalculateShift(AtTime: TDateTime; StartMinute, EndMinute: Integer): TShiftInfo;
function CountdownText(Seconds: Int64): string;
function CountdownMillisecondsText(Milliseconds: Int64): string;
function MinuteText(Value: Integer): string;
function ValidateSchedule(const S: TWorkSchedule; out ErrorText: string): Boolean;
function CountdownSchedule(const S:TWorkSchedule):TWorkSchedule;
function CalculateSchedule(AtTime: TDateTime; const S: TWorkSchedule): TShiftInfo;
function MoneyText(Cents: Int64): string;

implementation

function CountdownSchedule(const S:TWorkSchedule):TWorkSchedule;
begin
  Result:=S;
  Result.MorningMinutes:=(S.EndMinute-S.StartMinute+1440)mod 1440;
  Result.AfternoonMinutes:=0;Result.DailyPayCents:=0;
end;

function ValidateSchedule(const S: TWorkSchedule; out ErrorText: string): Boolean;
var Span: Integer;
begin
  ErrorText := '';
  Span := (S.EndMinute - S.StartMinute + 1440) mod 1440;
  if (S.StartMinute < 0) or (S.StartMinute > 1439) or
     (S.EndMinute < 0) or (S.EndMinute > 1439) or (Span = 0) then
    ErrorText := Tr('开始、结束时间必须不同，且处于 00:00 至 23:59。')
  else if (S.MorningMinutes < 0) or (S.AfternoonMinutes < 0) or
    (S.MorningMinutes + S.AfternoonMinutes = 0) then
    ErrorText := Tr('上午和下午的工作时长合计必须大于 0。')
  else if S.MorningMinutes + S.AfternoonMinutes > Span then
    ErrorText := Tr('上午和下午的工作时长合计，不能超过开始到结束的时间跨度。')
  else if S.WorkDaysMask = 0 then
    ErrorText := Tr('请至少选择一个工作日。')
  else if (S.DailyPayCents < 0) or (S.DailyPayCents > 100000000) then
    ErrorText := Tr('日薪范围为 0 至 1,000,000 元。');
  Result := ErrorText = '';
end;

function CalculateSchedule(AtTime: TDateTime; const S: TWorkSchedule): TShiftInfo;
var BaseDay, MorningEnd, AfternoonStart, Candidate: TDateTime;
  ErrorText: string; EndMinute, D: Integer;
  function WorkingDay(Day: TDateTime): Boolean;
  begin
    Result := (S.WorkDaysMask and (1 shl (DayOfTheWeek(Day) - 1))) <> 0;
  end;
begin
  if not ValidateSchedule(S, ErrorText) then raise EArgumentException.Create(ErrorText);
  EndMinute := S.EndMinute;
  if EndMinute < S.StartMinute then Inc(EndMinute, 1440);
  BaseDay := Trunc(AtTime);
  if (EndMinute >= 1440) and (AtTime < BaseDay + S.StartMinute / 1440) then
    BaseDay := BaseDay - 1;
  Result.StartsAt := BaseDay + S.StartMinute / 1440;
  Result.EndsAt := BaseDay + EndMinute / 1440;
  Result.NextStart := Result.StartsAt;
  Result.TotalPaidMilliseconds := Int64(S.MorningMinutes + S.AfternoonMinutes) * 60000;
  Result.PaidMilliseconds := 0;
  Result.RemainingMilliseconds := 0;
  Result.Progress := 0;
  MorningEnd := Result.StartsAt + S.MorningMinutes / 1440;
  AfternoonStart := Result.EndsAt - S.AfternoonMinutes / 1440;
  if not WorkingDay(BaseDay) then Result.State := ssRest
  else if AtTime < Result.StartsAt then Result.State := ssBefore
  else if AtTime >= Result.EndsAt then Result.State := ssFinished
  else if (AtTime >= MorningEnd) and (AtTime < AfternoonStart) then Result.State := ssBreak
  else Result.State := ssWorking;
  if WorkingDay(BaseDay) then
  begin
    Result.PaidMilliseconds := EnsureRange(Round((AtTime - Result.StartsAt) * MSecsPerDay),
      Int64(0), Int64(S.MorningMinutes) * 60000) +
      EnsureRange(Round((AtTime - AfternoonStart) * MSecsPerDay),
      Int64(0), Int64(S.AfternoonMinutes) * 60000);
    Result.Progress := Result.PaidMilliseconds / Result.TotalPaidMilliseconds;
    if Result.State in [ssBefore, ssWorking, ssBreak] then
      Result.RemainingMilliseconds := Max(Int64(0), Round((Result.EndsAt - AtTime) * MSecsPerDay));
  end;
  Result.RemainingSeconds := (Result.RemainingMilliseconds + 999) div 1000;
  // All monetary arithmetic stays in integer cents, including the final payout.
  Result.IncomeCents := S.DailyPayCents * Result.PaidMilliseconds div Result.TotalPaidMilliseconds;
  for D := 0 to 8 do
  begin
    Candidate := Trunc(AtTime) + D + S.StartMinute / 1440;
    if (Candidate > AtTime) and WorkingDay(Trunc(Candidate)) then
    begin
      Result.NextStart := Candidate;
      Break;
    end;
  end;
end;

function MoneyText(Cents: Int64): string;
begin
  Cents := Max(Int64(0), Cents);
  Result := Format('%d.%.2d', [Cents div 100, Cents mod 100]);
end;

function CalculateShift(AtTime: TDateTime; StartMinute, EndMinute: Integer): TShiftInfo;
var
  DayStart: TDateTime;
begin
  if (StartMinute < 0) or (StartMinute > 1439) or
     (EndMinute < 0) or (EndMinute > 1439) or (StartMinute = EndMinute) then
    raise EArgumentException.Create(Tr('上下班时间必须不同，且处于 00:00 至 23:59。'));
  DayStart := Trunc(AtTime);
  Result.PaidMilliseconds := 0;
  Result.TotalPaidMilliseconds := 0;
  Result.IncomeCents := 0;
  Result.StartsAt := DayStart + StartMinute / 1440;
  Result.EndsAt := DayStart + EndMinute / 1440;
  if EndMinute < StartMinute then
  begin
    // After midnight, the active shift started on the previous calendar day.
    if AtTime < Result.EndsAt then
      Result.StartsAt := Result.StartsAt - 1
    else if AtTime < Result.StartsAt then
      Result.StartsAt := Result.StartsAt - 1
    else
      Result.EndsAt := Result.EndsAt + 1;
  end;
  Result.NextStart := Result.StartsAt;
  if AtTime < Result.StartsAt then
  begin
    Result.State := ssBefore;
    Result.Progress := 0;
  end
  else if AtTime < Result.EndsAt then
  begin
    Result.State := ssWorking;
    Result.Progress := EnsureRange((AtTime - Result.StartsAt) /
      (Result.EndsAt - Result.StartsAt), 0.0, 1.0);
    Result.NextStart := Result.StartsAt + 1;
  end
  else
  begin
    Result.State := ssFinished;
    Result.Progress := 1;
    Result.NextStart := Result.StartsAt + 1;
  end;
  if Result.State = ssFinished then Result.RemainingMilliseconds := 0
  else Result.RemainingMilliseconds := Max(Int64(0), Round(
    (Result.EndsAt - AtTime) * MSecsPerDay));
  Result.RemainingSeconds := (Result.RemainingMilliseconds + 999) div 1000;
end;

function CountdownText(Seconds: Int64): string;
begin
  Seconds := Max(Int64(0), Seconds);
  Result := Format('%.2d:%.2d:%.2d', [Seconds div 3600,
    (Seconds mod 3600) div 60, Seconds mod 60]);
end;

function CountdownMillisecondsText(Milliseconds: Int64): string;
begin
  Milliseconds := Max(Int64(0), Milliseconds);
  Result := CountdownText(Milliseconds div 1000) +
    Format('.%.3d', [Milliseconds mod 1000]);
end;

function MinuteText(Value: Integer): string;
begin
  Result := Format('%.2d:%.2d', [Value div 60, Value mod 60]);
end;

end.
