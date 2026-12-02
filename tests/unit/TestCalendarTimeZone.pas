unit TestCalendarTimeZone;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  DateUtils, SysUtils,
  DUnitX.TestFramework,
  maxCron
  {$ELSE}
  System.DateUtils, System.SysUtils,
  DUnitX.TestFramework,
  maxCron
  {$ENDIF};

type
  [TestFixture]
  TTestCalendarTimeZone = class
  private
    function FindNextDayOfWeek(const aStart: TDateTime; const aDow: Integer): TDateTime;
    function TryFindInvalidLocalTime(out aDateTime: TDateTime): Boolean; overload;
    function TryFindInvalidLocalTime(const aNow: TDateTime; out aDateTime: TDateTime): Boolean; overload;
    function TryFindAmbiguousLocalTime(const aNow: TDateTime; out aDateTime: TDateTime): Boolean;
    procedure ObserveExceptPlan(aSender: IMaxCronEvent);
  public
    [Test]
    procedure ExceptPlan_EventSkipsMatchedOccurrences;

    [Test]
    procedure ExceptPlan_CoversAll_NoNextSchedule;

    [Test]
    procedure ExceptPlan_IntervalRejectedBothOrders;

    [Test]
    procedure ExceptPlan_InvalidKeepsPrevious;

    [Test]
    procedure ExceptPlan_DialectChangeValidates;

    [Test]
    procedure ExceptPlan_WithWeekdaysOnlyAndBlackout;

    [Test]
    procedure ExceptPlan_NamedZone;

    [Test]
    procedure ExceptPlan_ExecutionLimitCountsEligibleRuns;

    [Test]
    procedure TransitionSelection_PreservesSchedulingMargin;

    [Test]
    procedure Exclusion_WeekdaysOnly_SkipsWeekend;

    [Test]
    procedure Exclusion_ExcludedDatesCsv_SkipsListedDays;

    [Test]
    procedure Exclusion_ExcludedDatesCsv_MatchesReference;

    [Test]
    procedure Exclusion_BlackoutWindow_SkipsBlockedHours;

    [Test]
    procedure TimeZone_Utc_UsesUtcMidnight;

    [Test]
    procedure TimeZone_FixedOffset_UsesOffsetMidnight;

    [Test]
    procedure DstSpringPolicy_SkipVsShift;

    [Test]
    procedure DstFallPolicy_RunTwice_QueuesSecondOccurrence;

    [Test]
    procedure DstFallPolicy_PreferSecond_WaitsForSecondOccurrence;
  end;

implementation

uses
  maxCron.Internal.TimeZone,
  {$IFNDEF MSWINDOWS}
  TestEnvironment,
  {$ENDIF}
  TestVirtualTimer, TestZoneFakes;

function ExceptPlanUtcUs(const aMonth, aDay, aHour: Word): Int64;
begin
  Result := CronDateTimeToInstantUs(EncodeDateTime(2027, aMonth, aDay, aHour, 0, 0, 0));
end;

function ExceptPlanHostMs(const aUtcUs: Int64): Int64;
begin
  Result := CronSystemZoneRules.UtcToLocalMs(aUtcUs div cCronUsPerMs);
end;

procedure TTestCalendarTimeZone.ObserveExceptPlan(aSender: IMaxCronEvent);
begin
  aSender.Tag := aSender.Tag + 1;
end;

procedure TTestCalendarTimeZone.Exclusion_ExcludedDatesCsv_MatchesReference;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lSeed, lCase, lCount, lOffset, i: Integer;
  lFirst: TDateTime;
  lOffsets: TArray<Integer>;
  lCsv: string;

  procedure Check(const aCsv: string; const aOffsets: array of Integer);
  var
    lExpected, lActual: TArray<Integer>;
    lOffset, lSerial, lPosition, lCount, i: Integer;
  begin
    SetLength(lExpected, Length(aOffsets));
    lCount := 0;
    for lOffset in aOffsets do
    begin
      lSerial := Trunc(lFirst) + lOffset;
      // The scheduler's existing date conversion clamps nonpositive dates.
      if lSerial < 0 then lSerial := 0;
      lPosition := 0;
      while (lPosition < lCount) and (lExpected[lPosition] < lSerial) do
        Inc(lPosition);
      if (lPosition < lCount) and (lExpected[lPosition] = lSerial) then
        Continue;
      for i := lCount downto lPosition + 1 do
        lExpected[i] := lExpected[i - 1];
      lExpected[lPosition] := lSerial;
      Inc(lCount);
    end;
    lEvent.ExcludedDatesCsv := aCsv;
    lActual := GetMaxCronExcludedDatesForTests(lEvent);
    Assert.AreEqual(Trim(aCsv), lEvent.ExcludedDatesCsv);
    Assert.AreEqual(lCount, Integer(Length(lActual)), 'Unique date count');
    for i := 0 to lCount - 1 do
      Assert.AreEqual(lExpected[i], lActual[i], 'Sorted date at index ' + IntToStr(i));
  end;

  procedure CheckInvalid(const aToken: string; const aError: TClass; const aMessage: string = '');
  var
    lActual: TArray<Integer>;
    lRaised: Boolean;
  begin
    lRaised := False;
    try
      lEvent.ExcludedDatesCsv := '1900-01-01,' + aToken;
    except
      on E: Exception do
      begin
        lRaised := True;
        Assert.IsTrue(E.ClassType = aError, 'Error class for ' + aToken);
        if aMessage <> '' then Assert.AreEqual(aMessage, E.Message);
      end;
    end;
    Assert.IsTrue(lRaised, 'Expected invalid date error for ' + aToken);
    Assert.AreEqual('1900-01-02', lEvent.ExcludedDatesCsv);
    lActual := GetMaxCronExcludedDatesForTests(lEvent);
    Assert.AreEqual(1, Integer(Length(lActual)));
    Assert.AreEqual(Integer(Trunc(lFirst)) + 1, lActual[0]);
  end;

begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('Excluded date CSV reference');
    lFirst := EncodeDate(1900, 1, 1);
    Check('', []);
    Check('  , , ', []);
    Check(' 1900-01-01 ', [0]);
    Check('1900-01-02,1900-01-02,,1900-01-02', [1, 1, 1]);
    Check('1900-01-02,1899-12-29,1900-01-01,1899-12-30', [1, -3, 0, -2]);

    lSeed := 24601;
    for lCase := 1 to 64 do
    begin
      lCount := 48 + lCase;
      SetLength(lOffsets, lCount);
      lCsv := '';
      for i := 0 to lCount - 1 do
      begin
        lSeed := (lSeed * 25173 + 13849) and $FFFF;
        lOffset := (lSeed shr 8) mod 32 - 8;
        lOffsets[i] := lOffset;
        if i <> 0 then lCsv := lCsv + ',';
        lCsv := lCsv + FormatDateTime('yyyy-mm-dd', lFirst + lOffset);
      end;
      Check(lCsv, lOffsets);
    end;

    Check('1900-01-02', [1]);
    CheckInvalid('1900-1-01', Exception, 'Invalid excluded date; expected YYYY-MM-DD');
    CheckInvalid('1900-0x-01', EConvertError);
    CheckInvalid('1900-02-29', EConvertError);
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_EventSkipsMatchedOccurrences;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, ExceptPlanUtcUs(3, 1, 0));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lEvent := lCron.Add('Daily at nine');
    lEvent.TimeZoneId := 'UTC';
    lEvent.EventPlan := '0 9 * * *';
    lEvent.Run;
    lEvent.ExceptPlan := '0 9 1 * * | 0 10 * * *';
    Assert.AreEqual(ExceptPlanHostMs(ExceptPlanUtcUs(3, 2, 9)), CronDateTimeToMs(lEvent.NextSchedule));
    lRuns := lEvent.GetUpcomingRuns(2);
    Assert.AreEqual(2, Integer(Length(lRuns)));
    Assert.AreEqual(ExceptPlanUtcUs(3, 2, 9), lRuns[0].UtcUs);
    Assert.AreEqual(ExceptPlanUtcUs(3, 3, 9), lRuns[1].UtcUs);
    lRuns := lEvent.GetRunsBetween(EncodeDate(2027, 3, 1), EncodeDate(2027, 3, 4));
    Assert.AreEqual(2, Integer(Length(lRuns)));
    Assert.AreEqual(ExceptPlanUtcUs(3, 2, 9), lRuns[0].UtcUs);
    Assert.AreEqual(ExceptPlanUtcUs(3, 3, 9), lRuns[1].UtcUs);
    lRuns := lEvent.GetRunsBetween(EncodeDate(2027, 3, 31), EncodeDate(2027, 4, 3));
    Assert.AreEqual(2, Integer(Length(lRuns)));
    Assert.AreEqual(CronDateTimeToInstantUs(EncodeDateTime(2027, 3, 31, 9, 0, 0, 0)), lRuns[0].UtcUs);
    Assert.AreEqual(CronDateTimeToInstantUs(EncodeDateTime(2027, 4, 2, 9, 0, 0, 0)), lRuns[1].UtcUs);
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_CoversAll_NoNextSchedule;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('All excluded');
    lEvent.TimeZoneId := 'UTC';
    lEvent.EventPlan := '0 9 * * *';
    lEvent.Run;
    Assert.IsTrue(lEvent.Enabled);
    Assert.IsTrue(lEvent.NextSchedule > 0);
    lEvent.ExceptPlan := '* * * * *';
    Assert.IsFalse(lEvent.Enabled);
    Assert.AreEqual(Int64(0), CronDateTimeToMs(lEvent.NextSchedule));
    Assert.AreEqual(0, Integer(Length(lEvent.GetUpcomingRuns(1))));
    lEvent.ExceptPlan := '';
    lEvent.Run;
    Assert.IsTrue(lEvent.Enabled);
    lEvent.ExceptPlan := '0 9 1-15 * * | 0 9 16-31 * *';
    Assert.IsFalse(lEvent.Enabled, 'Coverage by two segments also exhausts the schedule');
    Assert.AreEqual(Int64(0), CronDateTimeToMs(lEvent.NextSchedule));
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_IntervalRejectedBothOrders;
var
  lCron: TmaxCron;
  lCronEvent, lInterval: IMaxCronEvent;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lInterval := lCron.Add('Interval');
    lInterval.EventPlan := '@every 1s';
    try
      lInterval.ExceptPlan := '0 9 1 * *';
      Assert.Fail('An interval accepted an exclusion');
    except
      on E: Exception do Assert.AreEqual('ExceptPlan applies only to cron plans', E.Message);
    end;
    lInterval.ExceptPlan := ' ';
    Assert.AreEqual('@every 1s', lInterval.EventPlan);

    lCronEvent := lCron.Add('Cron');
    lCronEvent.ExceptPlan := '0 9 1 * *';
    lCronEvent.EventPlan := '0 9 * * *';
    try
      lCronEvent.EventPlan := '@every 1s';
      Assert.Fail('An excluded cron plan was replaced by an interval');
    except
      on E: Exception do Assert.AreEqual('ExceptPlan applies only to cron plans', E.Message);
    end;
    Assert.AreEqual('0 9 * * *', lCronEvent.EventPlan);
    Assert.AreEqual('0 9 1 * *', lCronEvent.ExceptPlan);
    lCronEvent.ExceptPlan := '';
    lCronEvent.EventPlan := '@every 1s';
    Assert.AreEqual('@every 1s', lCronEvent.EventPlan);
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_InvalidKeepsPrevious;
const
  cBadText: array[0..1] of string = ('0 9 1 * * | ', '0 9 1 * * | bogus 9 * * *');
  cError: array[0..1] of string = ('Cron plan must have at least 5 fields', 'Invalid cron token');
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lNextMs: Int64;
  i: Integer;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('Invalid exclusion');
    lEvent.Dialect := cdMaxCron;
    lEvent.EventPlan := '0 9 * * *';
    lEvent.ExceptPlan := '0 9 1 * *';
    lEvent.Run;
    lNextMs := CronDateTimeToMs(lEvent.NextSchedule);
    for i := Low(cBadText) to High(cBadText) do
    begin
      try
        lEvent.ExceptPlan := cBadText[i];
        Assert.Fail('Invalid exclusion was accepted');
      except
        on E: Exception do Assert.AreEqual(cError[i], E.Message);
      end;
      Assert.AreEqual('0 9 1 * *', lEvent.ExceptPlan);
      Assert.IsTrue(lEvent.Enabled);
      Assert.AreEqual(lNextMs, CronDateTimeToMs(lEvent.NextSchedule));
    end;
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_DialectChangeValidates;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent, lUnparsed: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, ExceptPlanUtcUs(3, 1, 0));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lEvent := lCron.Add('Change dialect');
    lEvent.TimeZoneId := 'UTC';
    lEvent.Dialect := cdMaxCron;
    lEvent.EventPlan := '0 9 * * *';
    lEvent.ExceptPlan := '0 9 1 * * *';
    lEvent.Run;
    try
      lEvent.Dialect := cdStandard;
      Assert.Fail('Dialect accepted an incompatible exclusion');
    except
      on E: Exception do Assert.AreEqual('Cron plan must have exactly 5 fields', E.Message);
    end;
    Assert.IsTrue(lEvent.Dialect = cdMaxCron);
    Assert.AreEqual('0 9 1 * * *', lEvent.ExceptPlan);

    lUnparsed := lCron.Add('Exclusion before plan');
    lUnparsed.Dialect := cdMaxCron;
    lUnparsed.ExceptPlan := '0 9 1 * * *';
    try
      lUnparsed.Dialect := cdStandard;
      Assert.Fail('Dialect skipped validation on an unparsed event');
    except
      on E: Exception do Assert.AreEqual('Cron plan must have exactly 5 fields', E.Message);
    end;
    Assert.IsTrue(lUnparsed.Dialect = cdMaxCron);
    Assert.AreEqual('0 9 1 * * *', lUnparsed.ExceptPlan);

    lEvent.ExceptPlan := '0 9 1 * *';
    lEvent.Dialect := cdStandard;
    Assert.IsTrue(lEvent.Dialect = cdStandard);
    Assert.AreEqual('0 9 1 * *', lEvent.ExceptPlan);
    lRuns := lEvent.GetUpcomingRuns(1);
    Assert.AreEqual(1, Integer(Length(lRuns)));
    Assert.AreEqual(ExceptPlanUtcUs(3, 2, 9), lRuns[0].UtcUs, 'Dialect kept the active exclusion');
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_WithWeekdaysOnlyAndBlackout;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, ExceptPlanUtcUs(2, 27, 0));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lEvent := lCron.Add('Combined exclusions');
    lEvent.TimeZoneId := 'UTC';
    lEvent.EventPlan := '0 9,10 * * *';
    lEvent.ExceptPlan := '0 9 1 * *';
    lEvent.WeekdaysOnly := True;
    lEvent.BlackoutStartTime := EncodeTime(10, 0, 0, 0);
    lEvent.BlackoutEndTime := EncodeTime(11, 0, 0, 0);
    lEvent.Run;
    lRuns := lEvent.GetUpcomingRuns(2);
    Assert.AreEqual(2, Integer(Length(lRuns)));
    Assert.AreEqual(ExceptPlanUtcUs(3, 2, 9), lRuns[0].UtcUs);
    Assert.AreEqual(ExceptPlanUtcUs(3, 3, 9), lRuns[1].UtcUs);
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_NamedZone;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, ExceptPlanUtcUs(2, 28, 22));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lEvent := lCron.Add('Warsaw exclusion');
    lEvent.TimeZoneId := 'Europe/Warsaw';
    lEvent.EventPlan := '0 0 * * *';
    lEvent.ExceptPlan := '0 0 1 * *';
    lEvent.Run;
    lRuns := lEvent.GetUpcomingRuns(1);
    Assert.AreEqual(1, Integer(Length(lRuns)));
    Assert.AreEqual(ExceptPlanUtcUs(3, 1, 23), lRuns[0].UtcUs);
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;

procedure TTestCalendarTimeZone.ExceptPlan_ExecutionLimitCountsEligibleRuns;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, ExceptPlanUtcUs(2, 28, 0));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    SetMaxCronAdmissionHook(nil);
    lEvent := lCron.Add('Two eligible runs');
    lEvent.TimeZoneId := 'UTC';
    lEvent.EventPlan := '0 9 * * * * 0 2';
    lEvent.ExceptPlan := '0 9 1 * *';
    lEvent.InvokeMode := imMainThread;
    lEvent.MisfirePolicy := mpCatchUpAll;
    lEvent.OnScheduleEvent := ObserveExceptPlan;
    lEvent.Run;
    lRuns := lEvent.GetUpcomingRuns(3);
    Assert.AreEqual(2, Integer(Length(lRuns)));
    Assert.AreEqual(ExceptPlanUtcUs(2, 28, 9), lRuns[0].UtcUs);
    Assert.AreEqual(ExceptPlanUtcUs(3, 2, 9), lRuns[1].UtcUs);

    lTimer.Advance(ExceptPlanUtcUs(2, 28, 9) - lTimer.UtcUs);
    lCron.TickAtUtcUs(lTimer.UtcUs);
    Assert.AreEqual(1, lEvent.Tag);
    lTimer.Advance(ExceptPlanUtcUs(3, 1, 9) - lTimer.UtcUs);
    lCron.TickAtUtcUs(lTimer.UtcUs);
    Assert.AreEqual(1, lEvent.Tag, 'The excluded occurrence did not fire');
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
    lTimer.Advance(ExceptPlanUtcUs(3, 2, 9) - lTimer.UtcUs);
    lCron.TickAtUtcUs(lTimer.UtcUs);
    Assert.AreEqual(2, lEvent.Tag, 'The exclusion did not spend the second execution');
    lTimer.Advance(ExceptPlanUtcUs(3, 3, 9) - lTimer.UtcUs);
    lCron.TickAtUtcUs(lTimer.UtcUs);
    Assert.AreEqual(2, lEvent.Tag, 'The limit still applies');
    Assert.AreEqual<UInt64>(2, lEvent.NumOfExecutionsPerformed);
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;


procedure TTestCalendarTimeZone.TransitionSelection_PreservesSchedulingMargin;
var
  lTransition, lNow, lSelected: TDateTime;
  {$IFNDEF MSWINDOWS}
  lSavedTz: TTestEnvSnapshot;
  {$ENDIF}
begin
  {$IFNDEF MSWINDOWS}
  lSavedTz := SaveTestEnvironmentVariable('TZ');
  try
    SetTestEnvironmentVariable('TZ', ':' + WarsawFixturePath);
    TestLibcTzset;
    ForceCronLocalRecheckForTests;
  {$ENDIF}
    if TryFindInvalidLocalTime(EncodeDate(2027, 1, 1), lTransition) then
    begin
      lNow := IncMilliSecond(lTransition, -1);
      Assert.IsTrue(TryFindInvalidLocalTime(lNow, lSelected));
      Assert.IsTrue(lSelected >= IncHour(lNow), 'Transition needs at least one hour of scheduling margin');
      lNow := EncodeDateTime(2027, 12, 31, 23, 59, 59, 999);
      Assert.IsTrue(TryFindInvalidLocalTime(lNow, lSelected));
      Assert.IsTrue(lSelected >= IncHour(lNow), 'Year rollover must preserve the scheduling margin');
      Assert.IsTrue(YearOf(lSelected) >= 2028);
    end;
    if TryFindAmbiguousLocalTime(EncodeDate(2027, 1, 1), lTransition) then
    begin
      lNow := IncMilliSecond(lTransition, -1);
      Assert.IsTrue(TryFindAmbiguousLocalTime(lNow, lSelected));
      Assert.IsTrue(lSelected >= IncHour(lNow), 'Transition needs at least one hour of scheduling margin');
      lNow := EncodeDateTime(2027, 12, 31, 23, 59, 59, 999);
      Assert.IsTrue(TryFindAmbiguousLocalTime(lNow, lSelected));
      Assert.IsTrue(lSelected >= IncHour(lNow), 'Year rollover must preserve the scheduling margin');
      Assert.IsTrue(YearOf(lSelected) >= 2028);
    end;
  {$IFNDEF MSWINDOWS}
  finally
    RestoreTestEnvironmentVariable(lSavedTz);
    TestLibcTzset;
    ForceCronLocalRecheckForTests;
    CronSystemZoneRules;
  end;
  {$ENDIF}
end;


function TTestCalendarTimeZone.FindNextDayOfWeek(const aStart: TDateTime; const aDow: Integer): TDateTime;
var
  lDate: TDateTime;
begin
  lDate := Trunc(aStart);
  while DayOfTheWeek(lDate) <> aDow do
    lDate := IncDay(lDate);
  Result := lDate;
end;

function TTestCalendarTimeZone.TryFindInvalidLocalTime(out aDateTime: TDateTime): Boolean;
begin
  Result := TryFindInvalidLocalTime(Now, aDateTime);
end;

function TTestCalendarTimeZone.TryFindInvalidLocalTime(const aNow: TDateTime; out aDateTime: TDateTime): Boolean;
var
  lStart: TDateTime;
  lCursor: TDateTime;
  lLimit: TDateTime;
begin
  // Leave at least one hour before Run, then round upward to a whole cron minute.
  lStart := RecodeSecond(RecodeMilliSecond(IncMinute(IncHour(aNow)), 0), 0);
  lLimit := IncYear(lStart, 2);
  lCursor := lStart;
  while lCursor < lLimit do
  begin
    if CronSystemTimeZone.IsInvalidTime(lCursor) then
    begin
      aDateTime := lCursor;
      Exit(True);
    end;
    lCursor := IncMinute(lCursor, 1);
  end;
  Result := False;
  Assert.Fail('No LOCAL transition found in the two-year search window');
end;

function TTestCalendarTimeZone.TryFindAmbiguousLocalTime(const aNow: TDateTime; out aDateTime: TDateTime): Boolean;
var
  lStart: TDateTime;
  lCursor: TDateTime;
  lLimit: TDateTime;
begin
  // Leave at least one hour before Run, then round upward to a whole cron minute.
  lStart := RecodeSecond(RecodeMilliSecond(IncMinute(IncHour(aNow)), 0), 0);
  lLimit := IncYear(lStart, 2);
  lCursor := lStart;
  while lCursor < lLimit do
  begin
    if CronSystemTimeZone.IsAmbiguousTime(lCursor) then
    begin
      aDateTime := lCursor;
      Exit(True);
    end;
    lCursor := IncMinute(lCursor, 1);
  end;
  Result := False;
  Assert.Fail('No LOCAL transition found in the two-year search window');
end;

procedure TTestCalendarTimeZone.Exclusion_WeekdaysOnly_SkipsWeekend;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lSaturday: TDateTime;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('WeekdaysOnly');
    lEvent.EventPlan := '0 0 * * * * 0 0';
    lEvent.WeekdaysOnly := True;
    lSaturday := FindNextDayOfWeek(EncodeDate(2030, 1, 1), 6);
    lEvent.ValidFrom := lSaturday;
    lEvent.Run;

    Assert.AreEqual(IncDay(lSaturday, 2), lEvent.NextSchedule, 0.0,
      'Saturday must advance to the following Monday');
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.Exclusion_ExcludedDatesCsv_SkipsListedDays;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('HolidayList');
    lEvent.EventPlan := '0 0 * * * * 0 0';
    lEvent.ExcludedDatesCsv := '2031-01-02,2031-01-03';
    lEvent.ValidFrom := EncodeDate(2031, 1, 1);
    lEvent.Run;

    Assert.AreEqual(EncodeDateTime(2031, 1, 1, 0, 0, 0, 0), lEvent.NextSchedule, 0.0,
      'ValidFrom is inclusive before the excluded dates');
    lCron.TickAt(lEvent.NextSchedule);
    Assert.AreEqual(EncodeDateTime(2031, 1, 4, 0, 0, 0, 0), lEvent.NextSchedule, 0.0);
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.Exclusion_BlackoutWindow_SkipsBlockedHours;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('BlackoutHours');
    lEvent.EventPlan := '0 * * * * * 0 0';
    lEvent.BlackoutStartTime := EncodeTime(9, 0, 0, 0);
    lEvent.BlackoutEndTime := EncodeTime(17, 0, 0, 0);
    lEvent.ValidFrom := EncodeDateTime(2032, 2, 10, 8, 30, 0, 0);
    lEvent.Run;

    Assert.AreEqual(EncodeDateTime(2032, 2, 10, 17, 0, 0, 0), lEvent.NextSchedule, 0.0);
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.TimeZone_Utc_UsesUtcMidnight;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStartAt: TDateTime;
  lUtcBase: TDateTime;
  lUtcMidnight: TDateTime;
  lExpected: TDateTime;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lStartAt := EncodeDateTime(2033, 1, 15, 12, 34, 0, 0);
    lEvent := lCron.Add('UtcEvent');
    lEvent.EventPlan := '0 0 * * * * 0 1';
    lEvent.TimeZoneId := 'UTC';
    lEvent.ValidFrom := lStartAt;
    lEvent.Run;

    lUtcBase := CronSystemTimeZone.ToUniversalTime(lStartAt, False);
    lUtcMidnight := EncodeDateTime(YearOf(lUtcBase), MonthOf(lUtcBase), DayOf(lUtcBase), 0, 0, 0, 0);
    if lUtcMidnight <= lUtcBase then
      lUtcMidnight := IncDay(lUtcMidnight);
    lExpected := CronSystemTimeZone.ToLocalTime(lUtcMidnight);

    Assert.AreEqual(lExpected, lEvent.NextSchedule, 0.0);
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.TimeZone_FixedOffset_UsesOffsetMidnight;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStartAt: TDateTime;
  lUtcBase: TDateTime;
  lOffsetMinutes: Integer;
  lEventBase: TDateTime;
  lEventMidnight: TDateTime;
  lExpected: TDateTime;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lStartAt := EncodeDateTime(2033, 1, 15, 12, 34, 0, 0);
    lOffsetMinutes := 150; // UTC+02:30
    lEvent := lCron.Add('OffsetEvent');
    lEvent.EventPlan := '0 0 * * * * 0 1';
    lEvent.TimeZoneId := 'UTC+02:30';
    lEvent.ValidFrom := lStartAt;
    lEvent.Run;

    lUtcBase := CronSystemTimeZone.ToUniversalTime(lStartAt, False);
    lEventBase := lUtcBase + (lOffsetMinutes / (24 * 60));
    lEventMidnight := EncodeDateTime(YearOf(lEventBase), MonthOf(lEventBase), DayOf(lEventBase), 0, 0, 0, 0);
    if lEventMidnight <= lEventBase then
      lEventMidnight := IncDay(lEventMidnight);
    lExpected := CronSystemTimeZone.ToLocalTime(lEventMidnight - (lOffsetMinutes / (24 * 60)));

    Assert.AreEqual(lExpected, lEvent.NextSchedule, 0.0);
  finally
    lCron.Free;
  end;
end;

procedure TTestCalendarTimeZone.DstSpringPolicy_SkipVsShift;
var
  lInvalid: TDateTime;
  lPlan: string;
  lCron: TmaxCron;
  lSkipEvent: IMaxCronEvent;
  lShiftEvent: IMaxCronEvent;
  {$IFNDEF MSWINDOWS}
  lSavedTz: TTestEnvSnapshot;
  {$ENDIF}
begin
  {$IFNDEF MSWINDOWS}
  lSavedTz := SaveTestEnvironmentVariable('TZ');
  try
    SetTestEnvironmentVariable('TZ', ':' + WarsawFixturePath);
    TestLibcTzset;
    ForceCronLocalRecheckForTests;
  {$ENDIF}
    if not TryFindInvalidLocalTime(lInvalid) then
      Exit;

    lPlan := Format('%d %d %d %d * %d 0 1',
      [MinuteOf(lInvalid), HourOf(lInvalid), DayOf(lInvalid), MonthOf(lInvalid), YearOf(lInvalid)]);

    lCron := TmaxCron.Create(ctPortable);
    try
      lSkipEvent := lCron.Add('SpringSkip');
      lSkipEvent.EventPlan := lPlan;
      lSkipEvent.TimeZoneId := 'LOCAL';
      lSkipEvent.DstSpringPolicy := TmaxCronDstSpringPolicy.dspSkip;
      lSkipEvent.ValidFrom := IncSecond(lInvalid, -1);
      lSkipEvent.Run;
      Assert.IsFalse(lSkipEvent.Enabled);

      lShiftEvent := lCron.Add('SpringShift');
      lShiftEvent.EventPlan := lPlan;
      lShiftEvent.TimeZoneId := 'LOCAL';
      lShiftEvent.DstSpringPolicy := TmaxCronDstSpringPolicy.dspRunAtNextValidTime;
      lShiftEvent.ValidFrom := IncSecond(lInvalid, -1);
      lShiftEvent.Run;
      Assert.IsTrue(lShiftEvent.Enabled);
      Assert.IsTrue(lShiftEvent.NextSchedule > lInvalid);
    finally
      lCron.Free;
    end;
  {$IFNDEF MSWINDOWS}
  finally
    RestoreTestEnvironmentVariable(lSavedTz);
    TestLibcTzset;
    ForceCronLocalRecheckForTests;
    CronSystemZoneRules;
  end;
  {$ENDIF}
end;

procedure TTestCalendarTimeZone.DstFallPolicy_RunTwice_QueuesSecondOccurrence;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lZone: ICronZoneRules;
  lFirstUs, lSecondUs, lUtcUs: Int64;
  lDisplay: TDateTime;
  lCount: Integer;
begin
  lZone := CreateCronZone('calendar overlap host', FakeZoneSource(0));
  lFirstUs := ZoneMs(2026, 10, 25, 0) * 1000;
  lSecondUs := ZoneMs(2026, 10, 25, 1) * 1000;
  lUtcUs := lFirstUs - 1000000;
  lDisplay := CronMsToDateTime(ZoneMs(2026, 10, 25, 2));
  lCount := 0;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(lZone));
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := lUtcUs + lZone.GetPeriod(lUtcUs div 1000).OffsetMs * 1000; end);
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lEvent := lCron.Add('calendar overlap');
    lEvent.EventPlan := '0 2 25 10 * 2026 0 2';
    lEvent.TimeZoneId := 'LOCAL';
    lEvent.DstFallPolicy := TmaxCronDstFallPolicy.dfpRunTwice;
    lEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCount); end;
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    Assert.AreEqual(lDisplay, lEvent.NextSchedule, 0.0);
    lCron.TickAtUtcUs(lFirstUs - 1000000);
    Assert.AreEqual(0, lCount);
    lCron.TickAtUtcUs(lFirstUs);
    Assert.AreEqual(1, lCount, 'first UTC instance');
    Assert.AreEqual(lDisplay, lEvent.NextSchedule, 0.0, 'next display still identifies the second instance');
    lCron.TickAtUtcUs(lFirstUs + 1000000);
    lCron.TickAtUtcUs(lSecondUs - 1);
    Assert.AreEqual(1, lCount, 'the second instance cannot run early');
    lCron.TickAtUtcUs(lSecondUs);
    Assert.AreEqual(2, lCount, 'second UTC instance');
    lCron.TickAtUtcUs(lSecondUs + 1000000);
    Assert.AreEqual(2, lCount, 'each policy instance runs once');
  finally
    lEvent := nil;
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

procedure TTestCalendarTimeZone.DstFallPolicy_PreferSecond_WaitsForSecondOccurrence;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lZone: ICronZoneRules;
  lFirstUs, lSecondUs, lUtcUs: Int64;
  lDisplay: TDateTime;
  lCount: Integer;
begin
  lZone := CreateCronZone('calendar overlap host', FakeZoneSource(0));
  lFirstUs := ZoneMs(2026, 10, 25, 0) * 1000;
  lSecondUs := ZoneMs(2026, 10, 25, 1) * 1000;
  lUtcUs := lFirstUs - 1000000;
  lDisplay := CronMsToDateTime(ZoneMs(2026, 10, 25, 2));
  lCount := 0;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(lZone));
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := lUtcUs + lZone.GetPeriod(lUtcUs div 1000).OffsetMs * 1000; end);
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lEvent := lCron.Add('calendar overlap');
    lEvent.EventPlan := '0 2 25 10 * 2026 0 1';
    lEvent.TimeZoneId := 'LOCAL';
    lEvent.DstFallPolicy := TmaxCronDstFallPolicy.dfpRunOncePreferSecondInstance;
    lEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCount); end;
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    Assert.AreEqual(lDisplay, lEvent.NextSchedule, 0.0);
    lCron.TickAtUtcUs(lFirstUs - 1000000);
    Assert.AreEqual(0, lCount);
    lCron.TickAtUtcUs(lFirstUs);
    Assert.AreEqual(0, lCount, 'first UTC instance');
    Assert.AreEqual(lDisplay, lEvent.NextSchedule, 0.0, 'next display still identifies the second instance');
    lCron.TickAtUtcUs(lFirstUs + 1000000);
    lCron.TickAtUtcUs(lSecondUs - 1);
    Assert.AreEqual(0, lCount, 'the second instance cannot run early');
    lCron.TickAtUtcUs(lSecondUs);
    Assert.AreEqual(1, lCount, 'second UTC instance');
    lCron.TickAtUtcUs(lSecondUs + 1000000);
    Assert.AreEqual(1, lCount, 'each policy instance runs once');
  finally
    lEvent := nil;
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

end.

