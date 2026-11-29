unit TestScheduleNext;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, DateUtils, SysUtils,
  DUnitX.TestFramework,
  maxCron, maxCron.Plan
  {$ELSE}
  System.Classes, System.DateUtils, System.SysUtils,
  DUnitX.TestFramework,
  maxCron, maxCron.Plan
  {$ENDIF};

type
  [TestFixture]
  TTestScheduleNext = class
  private
    function FindRepoRootDir: string;
    procedure AssertNext(const aExpr: string; const aBase, aExpected: TDateTime);
    procedure AssertCoveredCombinations(const aIncluded, aExcluded: string; const aExpected: Integer);
  public
    [Test]
    procedure Next_SecondDefaultsToZero;

    [Test]
    procedure Next_LeapDay;

    [Test]
    procedure Next_MonthEndClamp;

    [Test]
    procedure Next_DomDow_OrVsAnd;

    [Test]
    procedure ModifierListExamples;

    [Test]
    procedure ModifierListDescriptions;

    [Test]
    procedure GeneratedModifierListDescriptions;

    [Test]
    procedure LegacyDescriptionOmissions;

    [Test]
    procedure ModifierListOracle;

    [Test]
    procedure Next_DomDow_OrMode_Oracle_BruteForceMatrix;

    [Test]
    procedure Next_Dow_Sunday_ZeroOrSeven;

    [Test]
    procedure Next_Dow_Quartz_OneBased;

    [Test]
    procedure Next_Dom_LastDay;

    [Test]
    procedure Next_Dom_LastWeekday;

    [Test]
    procedure Next_Dom_LastWeekday_AfterMonth;

    [Test]
    procedure Next_Dom_NearestWeekday;

    [Test]
    procedure Next_Dom_NearestWeekday_OnSunday;

    [Test]
    procedure Next_Dom_NearestWeekday_AfterMonth;

    [Test]
    procedure Next_Dom_NearestWeekday_AtMonthStart;

    [Test]
    procedure Next_Dom_NearestWeekday_AtMonthEnd;

    [Test]
    procedure Next_Dow_LastInMonth;

    [Test]
    procedure Next_Dow_LastInMonth_AfterMonth;

    [Test]
    procedure Next_Dow_NthInMonth;

    [Test]
    procedure Next_Dow_NthInMonth_AfterMonth;

    [Test]
    procedure Next_Dow_NthInMonth_SkipMonthWhenMissing;

    [Test]
    procedure Next_Dow_NoSpec;

    [Test]
    procedure Next_YearRestriction_NoLeapDay;

    [Test]
    procedure Next_GetNextOccurrences_CountZero;

    [Test]
    procedure Next_GetNextOccurrences_LargeCount;

    [Test]
    procedure Next_GetNextOccurrences_InvalidPlan;
    [Test] procedure Union_WeekdayWeekendExample;
    [Test] procedure Union_NoDuplicateOccurrence;
    [Test] procedure ExceptPlan_DailyExceptFirst;
    [Test] procedure ExceptPlan_CoversAll_FastPath;
    [Test] procedure ExceptPlan_CoversAll_BoundedWalk;
    [Test] procedure ExceptPlan_Memoizes28Combinations;
    [Test] procedure ExceptPlan_LimitParity;
    [Test] procedure ExceptPlan_LimitCalendarCoverage;
    [Test] procedure ExceptPlan_LimitMaxKeysCount;
    [Test] procedure Describe_UnionAndExcept;
  end;

implementation


procedure TTestScheduleNext.Union_WeekdayWeekendExample;
var
  lPlan: TCronSchedulePlan;
  lDates: TDates;
  lMonday: TDateTime;
  i, h: Integer;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lMonday := EncodeDate(2026, 11, 30);
    lPlan.Parse('0 9 * * 1-5 | 0 11 * * 6,0');
    Assert.AreEqual(7, lPlan.GetNextOccurrences(7, lMonday, lDates));
    for i := 0 to 6 do
    begin
      h := 9;
      if i >= 5 then
        h := 11;
      Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(lMonday + i + EncodeTime(h, 0, 0, 0)),
        maxCron.Plan.CronDateTimeToMs(lDates[i]));
    end;
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.Union_NoDuplicateOccurrence;
var
  lPlan: TCronSchedulePlan;
  lDates: TDates;
  lBase: TDateTime;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lBase := EncodeDateTime(2028, 2, 29, 8, 59, 59, 0);
    lPlan.Parse('0 * * * * | 0 9 * * *');
    Assert.AreEqual(2, lPlan.GetNextOccurrences(2, lBase, lDates));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(IncSecond(lBase)), maxCron.Plan.CronDateTimeToMs(lDates[0]));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(IncSecond(lBase, 3601)), maxCron.Plan.CronDateTimeToMs(lDates[1]));
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.ExceptPlan_DailyExceptFirst;
var
  lPlan: TCronSchedulePlan;
  lNext: TDateTime;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *');
    lPlan.ExceptPlan := '0 9 1 * *';
    Assert.IsTrue(lPlan.FindNextScheduleDate(EncodeDate(2028, 3, 1), lNext));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(EncodeDateTime(2028, 3, 2, 9, 0, 0, 0)),
      maxCron.Plan.CronDateTimeToMs(lNext));
    Assert.IsTrue(lPlan.FindPreviousScheduleDate(EncodeDate(2028, 3, 2), lNext));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(EncodeDateTime(2028, 2, 29, 9, 0, 0, 0)),
      maxCron.Plan.CronDateTimeToMs(lNext));
    // A positive ValidTo still bounds the search when it rounds to zero milliseconds.
    Assert.IsFalse(lPlan.FindNextScheduleDate(EncodeDate(2028, 3, 1), lNext, 0, 1E-12),
      'A positive ValidTo is a bound');
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.ExceptPlan_CoversAll_FastPath;
var
  lPlan: TCronSchedulePlan;
  lDate: TDateTime;
  lOldHour: TCronPart;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *');
    lPlan.ExceptPlan := '* 9 * * *';
    Assert.IsFalse(lPlan.FindNextScheduleDate(EncodeDate(2028, 2, 29), lDate));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(0, lPlan.DayMaskBuildCountForTests, 'Next should use the coverage shortcut');
    {$ENDIF}
    lPlan.Hour.Data := '10';
    Assert.IsTrue(lPlan.FindNextScheduleDate(EncodeDate(2028, 2, 29), lDate));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(EncodeDateTime(2028, 2, 29, 10, 0, 0, 0)),
      maxCron.Plan.CronDateTimeToMs(lDate));
    lOldHour := lPlan.Hour;
    lPlan.Hour := TCronPart.Create(ckHour);
    lOldHour.Free;
    lPlan.Hour.Data := '9';
    Assert.IsFalse(lPlan.FindPreviousScheduleDate(EncodeDate(2028, 3, 1), lDate));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(0, lPlan.DayMaskBuildCountForTests, 'Previous should use the coverage shortcut');
    {$ENDIF}
    Assert.AreEqual(0, lPlan.CountBetween(EncodeDate(2028, 2, 1), EncodeDate(2028, 3, 1)));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(0, lPlan.DayMaskBuildCountForTests, 'Count should use the coverage shortcut');
    {$ENDIF}
    lPlan.ExceptPlan := '* * * * *';
    Assert.IsFalse(lPlan.FindNextScheduleDate(EncodeDate(2028, 2, 29), lDate));
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.ExceptPlan_CoversAll_BoundedWalk;
const
  cIncluded = '* * * * 0-2 * * | * * * * 2-4 * * | * * * * 4-6 * * | * * * * 6,0 * *';
  cExcluded = '* 0-14 1-15 * * * * | * 0-14 16-31 * * * * | * 15-23 * * 0-4 * * | * 15-23 * * 2-6 * *';
var
  lPlan: TCronSchedulePlan;
  lDate, lBase: TDateTime;

  {$IFDEF MAXCRON_TESTS}
  procedure AssertBoundedWork(const aQuery: string);
  const
    cMaxMaskBuilds = 16;
  var
    lBuilds: Integer;
  begin
    // Fourteen active branch combinations recur over the full date domain.
    lBuilds := lPlan.DayMaskBuildCountForTests;
    Assert.IsTrue((lBuilds > 0) and (lBuilds <= cMaxMaskBuilds),
      Format('%s built %d day masks, expected 1..%d', [aQuery, lBuilds, cMaxMaskBuilds]));
  end;
  {$ENDIF}

begin
  lPlan := TCronSchedulePlan.Create;
  try
    lBase := EncodeDate(2026, 1, 1);
    lPlan.Parse('0 9 * * *');
    lPlan.ExceptPlan := '0 9 1-15 * * | 0 9 16-31 * *';
    Assert.IsFalse(lPlan.FindNextScheduleDate(lBase, lDate));
    Assert.IsFalse(lPlan.FindPreviousScheduleDate(lBase, lDate));
    Assert.AreEqual(0, lPlan.CountBetween(lBase, EncodeDate(3001, 1, 1)));

    lPlan.Dialect := cdMaxCron;
    lPlan.DayMatchMode := dmAnd;
    lPlan.HashSeed := 'review-seed';
    lPlan.Parse(cIncluded);
    lPlan.ExceptPlan := cExcluded;
    lBase := EncodeDate(1900, 1, 1);
    Assert.IsFalse(lPlan.FindNextScheduleDate(lBase - OneSecond, lDate));
    {$IFDEF MAXCRON_TESTS}
    AssertBoundedWork('Next');
    {$ENDIF}
    Assert.IsFalse(lPlan.FindPreviousScheduleDate(EncodeDate(3001, 1, 1), lDate));
    {$IFDEF MAXCRON_TESTS}
    AssertBoundedWork('Previous');
    {$ENDIF}
    Assert.AreEqual(0, lPlan.CountBetween(lBase, EncodeDate(3001, 1, 1)));
    {$IFDEF MAXCRON_TESTS}
    AssertBoundedWork('Count');
    {$ENDIF}
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.AssertCoveredCombinations(const aIncluded, aExcluded: string;
  const aExpected: Integer);
var
  lPlan: TCronSchedulePlan;
  lDate, lStart, lEnd: TDateTime;
  lDates: TDates;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := cdMaxCron;
    lPlan.DayMatchMode := dmAnd;
    lPlan.Parse(aIncluded);
    lPlan.ExceptPlan := aExcluded;
    lStart := EncodeDate(1900, 1, 1);
    lEnd := EncodeDate(3001, 1, 1);

    Assert.IsFalse(lPlan.FindNextScheduleDate(lStart - OneSecond, lDate));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(aExpected, lPlan.DayMaskBuildCountForTests, 'Next bitmap builds');
    Assert.AreEqual(aExpected, lPlan.ExclusionKeyCountForTests, 'Next keys');
    {$ENDIF}
    Assert.IsFalse(lPlan.FindPreviousScheduleDate(lEnd, lDate));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(aExpected, lPlan.DayMaskBuildCountForTests, 'Previous bitmap builds');
    Assert.AreEqual(aExpected, lPlan.ExclusionKeyCountForTests, 'Previous keys');
    {$ENDIF}
    Assert.AreEqual(0, lPlan.CountBetween(lStart, lEnd));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(aExpected, lPlan.DayMaskBuildCountForTests, 'Count bitmap builds');
    Assert.AreEqual(aExpected, lPlan.ExclusionKeyCountForTests, 'Count keys');
    {$ENDIF}
    Assert.AreEqual(0, lPlan.GetOccurrencesBetween(lStart, lEnd, lDates));
    Assert.AreEqual(0, Integer(Length(lDates)));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(aExpected, lPlan.DayMaskBuildCountForTests, 'Range bitmap builds');
    Assert.AreEqual(aExpected, lPlan.ExclusionKeyCountForTests, 'Range keys');
    {$ENDIF}
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.ExceptPlan_Memoizes28Combinations;
const
  cIncluded = '* * * * 0-2 * * | * * * * 2-4 * * | * * * * 4-6 * * | * * * * 6,0 * *';
  cExcluded = '* 0-11 * * * * * | * 12-23 * * * * * | ' +
    '* 0-11 1,3,5,7,9,11,13,15,17,19,21,23,25,27,29,31 * * * * | ' +
    '* 12-23 3,4,7,8,11,12,15,16,19,20,23,24,27,28,31 * * * *';
begin
  // Every one of the seven weekday signatures occurs with each of the four DOM signatures.
  AssertCoveredCombinations(cIncluded, cExcluded, 28);
end;

function ActiveBitValues(const aLow, aHigh, aBit: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := aLow to aHigh do
    if ((i - aLow) and (1 shl aBit)) <> 0 then
    begin
      if Result <> '' then
        Result := Result + ',';
      Result := Result + IntToStr(i);
    end;
end;

procedure TTestScheduleNext.ExceptPlan_LimitParity;
var
  lExcluded: string;
  i: Integer;
begin
  lExcluded := '* * * * * * */2 | * * * * * * 1-59/2';
  for i := 0 to 8 do
    lExcluded := lExcluded + ' | * * * * * ' + ActiveBitValues(1900, 3000, i) + ' 0-10';
  AssertCoveredCombinations('* * * * * * *', lExcluded, 512);
end;

procedure TTestScheduleNext.ExceptPlan_LimitCalendarCoverage;
var
  lExcluded: string;
  i: Integer;
begin
  lExcluded := '* * 1-15 * * * */2 | * * 1-15 * * * 1-59/2 | ' +
    '* * 16-31 * * * */2 | * * 16-31 * * * 1-59/2';
  for i := 0 to 6 do
    lExcluded := lExcluded + Format(' | * * * * * %s %d', [ActiveBitValues(1900, 3000, i), i + 3]);
  AssertCoveredCombinations('* * * * * * *', lExcluded, 256);
end;

procedure TTestScheduleNext.ExceptPlan_LimitMaxKeysCount;
var
  lPlan: TCronSchedulePlan;
  lExcluded: string;
  lDate, lStart, lEnd: TDateTime;
  i: Integer;
begin
  lExcluded := '* * ' + ActiveBitValues(1, 31, 0) + ' * * * 0-10';
  for i := 1 to 4 do
    lExcluded := lExcluded + ' | * * ' + ActiveBitValues(1, 31, i) + ' * * * 0-10';
  for i := 0 to 5 do
    lExcluded := lExcluded + ' | * * * * * ' + ActiveBitValues(1900, 3000, i) + ' 0-10';
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 0 * * * * *');
    lPlan.ExceptPlan := lExcluded;
    lStart := EncodeDate(1900, 1, 1);
    lEnd := EncodeDate(3001, 1, 1);
    Assert.AreEqual(19706844, lPlan.CountBetween(lStart, lEnd, MaxInt));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(1984, lPlan.DayMaskBuildCountForTests, 'Count bitmap builds');
    Assert.AreEqual(1984, lPlan.ExclusionKeyCountForTests, 'Count keys');
    {$ENDIF}
    Assert.IsTrue(lPlan.FindNextScheduleDate(lStart - OneSecond, lDate));
    Assert.AreEqual(CronDateTimeToMs(lStart), CronDateTimeToMs(lDate));
    {$IFDEF MAXCRON_TESTS}
    Assert.AreEqual(1, lPlan.DayMaskBuildCountForTests, 'Next bitmap builds');
    Assert.AreEqual(1, lPlan.ExclusionKeyCountForTests, 'Next keys');
    {$ENDIF}
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.Describe_UnionAndExcept;
var
  lPlan: TCronSchedulePlan;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * 1-5 | 0 11 * * 6,0');
    Assert.AreEqual('Any of: Every week on Mon,Tue,Wed,Thu,Fri at 09:00; Every week on Sun,Sat at 11:00',
      lPlan.Describe);
    lPlan.ExceptPlan := '0 9 1 * * | 0 11 L * *';
    Assert.AreEqual('Any of: Every week on Mon,Tue,Wed,Thu,Fri at 09:00; Every week on Sun,Sat at 11:00' +
      '. Except: Any of: Every month on day 1 at 09:00; Every month on the last day at 11:00',
      lPlan.Describe);
  finally
    lPlan.Free;
  end;
end;

function TTestScheduleNext.FindRepoRootDir: string;
var
  lDir: string;
  i: Integer;
begin
  lDir := ExcludeTrailingPathDelimiter({$IFDEF FPC}SysUtils.{$ENDIF}GetEnvironmentVariable('MAXCRON_TEST_ROOT'));
  if lDir <> '' then
  begin
    if not FileExists(lDir + PathDelim + 'maxCron.pas') or not FileExists(lDir + PathDelim + 'README.md') then
      raise Exception.Create('Invalid MAXCRON_TEST_ROOT (expected maxCron.pas + README.md).');
    Exit(lDir);
  end;
  lDir := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  for i := 0 to 8 do
  begin
    if FileExists(lDir + PathDelim + 'maxCron.pas') and FileExists(lDir + PathDelim + 'README.md') then
      Exit(lDir);
    lDir := ExcludeTrailingPathDelimiter(ExtractFileDir(lDir));
  end;

  lDir := ExcludeTrailingPathDelimiter(GetCurrentDir);
  for i := 0 to 8 do
  begin
    if FileExists(lDir + PathDelim + 'maxCron.pas') and FileExists(lDir + PathDelim + 'README.md') then
      Exit(lDir);
    lDir := ExcludeTrailingPathDelimiter(ExtractFileDir(lDir));
  end;

  raise Exception.Create('Unable to locate repo root (expected maxCron.pas + README.md).');
end;

procedure TTestScheduleNext.AssertNext(const aExpr: string; const aBase, aExpected: TDateTime);
var
  Plan: TCronSchedulePlan;
  NextDt: TDateTime;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse(aExpr);
    Assert.IsTrue(Plan.FindNextScheduleDate(aBase, NextDt));
    Assert.AreEqual(aExpected, NextDt, 0.0);
  finally
    Plan.Free;
  end;
end;

procedure TTestScheduleNext.ModifierListExamples;
var
  lPlan: TCronSchedulePlan;
  lDialect: TmaxCronDialect;
  lNth, lExpr: string;

  function Expr(const aDom, aDow, aMonth: string): string;
  begin
    Result := '0 9 ' + aDom + ' ' + aMonth + ' ' + aDow;
    if lDialect = cdQuartzSecondsFirst then
      Result := '0 ' + Result;
  end;

  procedure Check(const aDom, aDow: string; const aFrom, aThrough: TDateTime;
    const aDays: array of Word; const aMonth: string = '*');
  var
    lDates: TDates;
    i: Integer;
  begin
    lExpr := Expr(aDom, aDow, aMonth);
    lPlan.Parse(lExpr);
    lPlan.GetOccurrencesBetween(aFrom, aThrough, lDates);
    Assert.AreEqual(Length(aDays), Length(lDates), lExpr);
    for i := 0 to High(aDays) do
      Assert.AreEqual(CronDateTimeToMs(IncHour(IncDay(aFrom, aDays[i] - 1), 9)),
        CronDateTimeToMs(lDates[i]), lExpr);
  end;

begin
  for lDialect := Low(TMaxCronDialect) to High(TMaxCronDialect) do
  begin
    lPlan := TCronSchedulePlan.Create;
    try
      lPlan.Dialect := lDialect;
      Check('1W,15W', '*', EncodeDate(2026, 8, 1), EncodeDate(2026, 9, 1), [3, 14]);
      Assert.IsTrue(Pos('the weekday nearest day 1 and the weekday nearest day 15',
        lPlan.Describe) > 0, lPlan.Describe);
      Check('LW,15', '*', EncodeDate(2026, 8, 1), EncodeDate(2026, 9, 1), [15, 31]);
      // Last day minus three is Saturday in March and Sunday in September.
      Check('L-3W,5', '*', EncodeDate(2026, 3, 1), EncodeDate(2026, 4, 1), [5, 27]);
      Check('L-3W,5', '*', EncodeDate(2026, 9, 1), EncodeDate(2026, 10, 1), [5, 28]);
      Check('L-2,LW-1', '*', EncodeDate(2026, 5, 1), EncodeDate(2026, 6, 1), [28, 29]);
      if lDialect = cdQuartzSecondsFirst then
        lNth := '2#2,4#1'
      else
        lNth := '1#2,3#1';
      Check('*', lNth, EncodeDate(2026, 8, 1), EncodeDate(2026, 9, 1), [5, 10]);
      Assert.IsTrue(Pos('the second Mon of each month and the first Wed of each month',
        lPlan.Describe) > 0, lPlan.Describe);
      Check('*', 'L', EncodeDate(2026, 8, 1), EncodeDate(2026, 9, 1), [1, 8, 15, 22, 29]);
      Check('*', 'L,MONL', EncodeDate(2026, 8, 1), EncodeDate(2026, 9, 1), [1, 8, 15, 22, 29, 31]);
      Check('15W,15W', '*', EncodeDate(2026, 8, 1), EncodeDate(2026, 9, 1), [14]);
      Check('*', 'MON#2,MON#2', EncodeDate(2026, 8, 1), EncodeDate(2026, 9, 1), [10]);
      if lDialect = cdMaxCron then
      begin
        lPlan.DayMatchMode := dmDefault;
        Check('15,16', 'L,MON', EncodeDate(2026, 2, 1), EncodeDate(2026, 3, 1), [16], 'FEB');
        lPlan.DayMatchMode := dmAnd;
        Check('15,16', 'L,MON', EncodeDate(2026, 2, 1), EncodeDate(2026, 3, 1), [16], 'FEB');
        lPlan.DayMatchMode := dmOr;
        Check('15,16', 'L,MON', EncodeDate(2026, 2, 1), EncodeDate(2026, 3, 1),
          [2, 7, 9, 14, 15, 16, 21, 23, 28], 'FEB');
      end;
    finally
      lPlan.Free;
    end;
  end;
end;

procedure TTestScheduleNext.ModifierListDescriptions;
var
  lPlan: TCronSchedulePlan;
  lDialect: TmaxCronDialect;
  lMode: TMaxCronDayMatchMode;
  lPrefix, lTime, lComplexPrefix, lComplexTime, lConnector, lDow, lComplexDow, lFailures: string;

  procedure Check(const aExpr, aExpected: string);
  var
    lActual: string;
  begin
    lPlan.Parse(aExpr);
    lActual := lPlan.Describe;
    if lActual <> aExpected then
      lFailures := lFailures + sLineBreak + Format('Dialect %d mode %d, %s: expected "%s", got "%s"',
        [Ord(lDialect), Ord(lMode), aExpr, aExpected, lActual]);
  end;

begin
  lFailures := '';
  for lDialect := Low(TMaxCronDialect) to High(TMaxCronDialect) do
  begin
    lPlan := TCronSchedulePlan.Create;
    try
      lPlan.Dialect := lDialect;
      lPrefix := '0 9 ';
      lTime := '09:00';
      lComplexPrefix := '10,40 8-10/2 ';
      lComplexTime := 'hours 8,10, minutes 10,40, seconds 0';
      if lDialect = cdQuartzSecondsFirst then
      begin
        lPrefix := '0 ' + lPrefix;
        lTime := lTime + ':00';
        lComplexPrefix := '0 ' + lComplexPrefix;
      end;
      for lMode := Low(TMaxCronDayMatchMode) to High(TMaxCronDayMatchMode) do
      begin
        lPlan.DayMatchMode := lMode;
        Check(lPrefix + '* FEB L,MON', 'At ' + lTime + ' in Feb on every Mon and every Sat');
        Check(lPrefix + '* * L,MONL', 'At ' + lTime + ' on every Sat and the last Mon of each month');
        Check(lPrefix + '* * TUE,MON#2,FRIL',
          'At ' + lTime + ' on every Tue, the second Mon of each month and the last Fri of each month');
        if lMode = dmOr then
        begin
          lConnector := ', and also on ';
          lDow := 'every Mon and every Sat';
          lComplexDow := 'every Sat and the fifth Mon of each month';
        end else begin
          lConnector := ', but only when it is ';
          lDow := 'a Mon or a Sat';
          lComplexDow := 'a Sat or the fifth Mon of the month';
        end;
        Check(lPrefix + '15 FEB L,MON', 'At ' + lTime + ' in Feb on day 15' + lConnector + lDow);
        Check(lPrefix + '15,16 FEB L,MON',
          'At ' + lTime + ' in Feb on day 15 and day 16' + lConnector + lDow);
        Check(lComplexPrefix + '5,LW-2 APR MON#5,L', 'At ' + lComplexTime +
          ' in Apr on day 5 and the last weekday minus 2 weekdays' + lConnector + lComplexDow);
        Check(lPrefix + '* FEB MON,SAT', 'At ' + lTime + ' in Feb on every Mon and every Sat');
      end;
    finally
      lPlan.Free;
    end;
  end;
  Assert.AreEqual('', lFailures);
end;

// Decode the English time clause independently of the formatter, then compare
// its value sets with the fields selected by the parsed plan.
procedure CheckDescribedTime(const aPlan: TCronSchedulePlan; const aText, aExpr: string);
type
  TValues = set of 0..59;
var
  lHours, lMinutes, lSeconds, lCadence: TValues;
  lClause, lToken, lUnit: string;
  lStart, lStep, lLast, i: Integer;
  lSecondSuffix: Boolean;

  function TakeBefore(var s: string; const aDelimiter: string): string;
  var
    p: Integer;
  begin
    p := Pos(aDelimiter, s);
    if p = 0 then
    begin
      Result := s;
      s := '';
    end else begin
      Result := Copy(s, 1, p - 1);
      Delete(s, 1, p - 1 + Length(aDelimiter));
    end;
  end;

  function Number(const s: string; const aMax: Integer): Integer;
  begin
    Result := StrToIntDef(s, -1);
    Assert.IsTrue((Result >= 0) and (Result <= aMax), aExpr + ' invalid time in ' + aText);
  end;

  function Values(const s: string; const aMax: Integer): TValues;
  var
    lValue: string;
  begin
    if s = 'any' then
      Exit([0..aMax]);
    Result := [];
    for lValue in s.Split([',']) do
      Include(Result, Number(lValue, aMax));
  end;

  function SelectedValues(const aPart: TCronPart; const aMax: Integer): TValues;
  var
    lValues: TWordArray;
    lValue: Word;
  begin
    if aPart.IsAny then
      Exit([0..aMax]);
    Assert.IsTrue(aPart.GetValues(lValues), aExpr + ' missing time field');
    Result := [];
    for lValue in lValues do
      Include(Result, lValue);
  end;

  procedure CheckField(const aPart: TCronPart; const aClaim: TValues; const aMax: Integer;
    const aName: string);
  var
    lExpected: TValues;
    lValue: Word;
  begin
    lExpected := SelectedValues(aPart, aMax);
    for lValue := 0 to aMax do
      if (lValue in aClaim) <> (lValue in lExpected) then
        Assert.Fail(Format('%s: "%s" claims %s=%d is %s; selected=%s',
          [aExpr, aText, aName, lValue, BoolToStr(lValue in aClaim, True), BoolToStr(lValue in lExpected, True)]));
  end;

  procedure CheckClockList(const aClause: string);
  var
    lClaimed: array[0..23, 0..59] of TValues;
    lParts, lTimes: TArray<string>;
    lTime, lList: string;
    h, m, s, lCount: Integer;
    lSelectedHours, lSelectedMinutes, lSelectedSeconds: TValues;
  begin
    FillChar(lClaimed, SizeOf(lClaimed), 0);
    lList := StringReplace(aClause, ' and ', ', ', [rfReplaceAll]);
    lTimes := lList.Split([',']);
    for lTime in lTimes do
    begin
      lParts := Trim(lTime).Split([':']);
      Assert.IsTrue((Length(lParts) = 2) or (Length(lParts) = 3), aText);
      h := Number(lParts[0], 23);
      m := Number(lParts[1], 59);
      s := 0;
      if Length(lParts) = 3 then
        s := Number(lParts[2], 59)
      else
        Assert.IsTrue(aPlan.Dialect <> cdQuartzSecondsFirst, aExpr + ' missing seconds: ' + aText);
      Include(lClaimed[h, m], s);
    end;

    lSelectedHours := SelectedValues(aPlan.Hour, 23);
    lSelectedMinutes := SelectedValues(aPlan.Minute, 59);
    lSelectedSeconds := SelectedValues(aPlan.Second, 59);
    lCount := 0;
    for h in lSelectedHours do
      for m in lSelectedMinutes do
        for s in lSelectedSeconds do
        begin
          if not (s in lClaimed[h, m]) then
            Assert.Fail(Format('%s: "%s" omits selected clock %.2d:%.2d:%.2d', [aExpr, aText, h, m, s]));
          Inc(lCount);
        end;
    Assert.IsTrue(lCount = Length(lTimes), aExpr + ' extra or repeated clock in ' + aText);
  end;

begin
  lHours := [];
  lMinutes := [];
  lSeconds := [];
  if aText.StartsWith('At ') then
  begin
    lClause := Copy(aText, 4, MaxInt);
    // Scope and day clauses follow the complete time slot.
    i := Pos(' every day', lClause);
    if i > 0 then SetLength(lClause, i - 1);
    i := Pos(' in ', lClause);
    if i > 0 then SetLength(lClause, i - 1);
    i := Pos(' on ', lClause);
    if i > 0 then SetLength(lClause, i - 1);
  end else if aText.StartsWith('Every ') and (Pos(' at ', aText) > 0) and
    (Pos(' at second ', aText) = 0) and (Pos(' starting at ', aText) = 0) then
    lClause := Copy(aText, Pos(' at ', aText) + 4, MaxInt)
  else
    lClause := aText;

  if lClause.StartsWith('Every ') then
  begin
    Delete(lClause, 1, Length('Every '));
    lSecondSuffix := lClause.EndsWith(' at second 00');
    if lSecondSuffix then
      SetLength(lClause, Length(lClause) - Length(' at second 00'));
    lToken := TakeBefore(lClause, ' ');
    lStep := StrToIntDef(lToken, 0);
    if lStep > 0 then
      lUnit := TakeBefore(lClause, ' ')
    else begin
      lStep := 1;
      lUnit := lToken;
    end;
    lLast := 59;
    if (lUnit = 'hour') or (lUnit = 'hours') then
      lLast := 23;
    lStart := 0;
    if lClause <> '' then
    begin
      if lUnit = 'seconds' then lToken := 'starting at '
      else if lUnit = 'minutes' then lToken := 'starting at minute '
      else lToken := 'starting at hour ';
      Assert.IsTrue(lClause.StartsWith(lToken), aText);
      lStart := Number(Copy(lClause, Length(lToken) + 1, MaxInt), lLast);
    end;
    lCadence := [];
    i := lStart;
    while i <= lLast do
    begin
      Include(lCadence, i);
      Inc(i, lStep);
    end;
    lHours := [0..23];
    lMinutes := [0..59];
    lSeconds := [0];
    if (lUnit = 'second') or (lUnit = 'seconds') then
      lSeconds := lCadence
    else begin
      Assert.IsTrue((aPlan.Dialect <> cdQuartzSecondsFirst) or lSecondSuffix, aExpr + ' missing seconds: ' + aText);
      if (lUnit = 'minute') or (lUnit = 'minutes') then
        lMinutes := lCadence
      else begin
        Assert.IsTrue((lUnit = 'hour') or (lUnit = 'hours'), aText);
        lHours := lCadence;
        lMinutes := [0];
      end;
    end;
  end else if lClause.StartsWith('hours ') then
  begin
    Delete(lClause, 1, Length('hours '));
    Assert.IsTrue(Pos(', minutes ', lClause) > 0, aText);
    lHours := Values(TakeBefore(lClause, ', minutes '), 23);
    lMinutes := Values(TakeBefore(lClause, ', seconds '), 59);
    if lClause <> '' then
      lSeconds := Values(lClause, 59)
    else begin
      Assert.IsTrue(aPlan.Dialect <> cdQuartzSecondsFirst, aExpr + ' missing seconds: ' + aText);
      lSeconds := [0];
    end;
  end else begin
    CheckClockList(lClause);
    Exit;
  end;
  CheckField(aPlan.Hour, lHours, 23, 'hour');
  CheckField(aPlan.Minute, lMinutes, 59, 'minute');
  CheckField(aPlan.Second, lSeconds, 59, 'second');
end;

procedure CheckGeneratedTimeFields(const aPlan: TCronSchedulePlan);
const
  cHours: array[0..7] of string = ('*', '0', '8', '8-10', '8-14/2', '6,19', '3/5', '21-23');
  cMinutes: array[0..8] of string = ('*', '0', '7', '55-59', '50-54/2', '12,47', '*/5', '3/5', '1-7/2');
  cSeconds: array[0..7] of string = ('0', '*', '7', '55-59', '20-24/2', '0,5', '*/5', '3/5');
var
  lHour, lMinute, lSecond, lExpr: string;
begin
  for lHour in cHours do
    for lMinute in cMinutes do
      for lSecond in cSeconds do
      begin
        if (aPlan.Dialect = cdStandard) and (lSecond <> '0') then
          Continue;
        lExpr := lMinute + ' ' + lHour + ' * * *';
        case aPlan.Dialect of
          cdStandard: ;
          cdMaxCron: lExpr := lExpr + ' * ' + lSecond;
          cdQuartzSecondsFirst: lExpr := lSecond + ' ' + lExpr;
        end;
        aPlan.Parse(lExpr);
        CheckDescribedTime(aPlan, aPlan.Describe, lExpr);
      end;
end;


procedure TTestScheduleNext.GeneratedModifierListDescriptions;
const
  cSeed = 118;
  cDialects: array[TMaxCronDialect] of string = ('standard', 'maxcron', 'quartz');
  cModes: array[TMaxCronDayMatchMode] of string = ('default', 'and', 'or');
  cMonths: array[0..2] of string = ('*', 'FEB', 'FEB,SEP');
  cMonthScopes: array[0..2] of string = ('', ' in Feb', ' in Feb,Sep');
  cDoms: array[0..3] of string = ('*', '15', '15,16', '7W,LW,L-3');
  cDows: array[0..6] of string = ('*', 'MON,THU', 'L', 'MON#2', 'FRIL', 'L,MON', 'TUE,WED#1,FRIL');
  // Expected clauses for the corresponding input fields above, in display order.
  cDomClauses: array[0..3] of string = ('', 'day 15', 'day 15 and day 16',
    'the weekday nearest day 7, the last weekday and the last day minus 3 days');
  cDowClauses: array[0..6] of string = ('', 'every Mon and every Thu', 'every Sat',
    'the second Mon of each month', 'the last Fri of each month', 'every Mon and every Sat',
    'every Tue, the first Wed of each month and the last Fri of each month');
  cDowConditions: array[0..6] of string = ('', 'a Mon or a Thu', 'a Sat',
    'the second Mon of the month', 'the last Fri of the month', 'a Mon or a Sat',
    'a Tue, the first Wed of the month or the last Fri of the month');
  cAnd = ', but only when it is ';
  cOr = ', and also on ';
var
  lPlan: TCronSchedulePlan;
  lFixture, lColumns: TStringList;
  lDialect: TMaxCronDialect;
  lMode: TMaxCronDayMatchMode;
  lExpr, lPrefix, lTimeText, lScope, lText, lFailures: string;
  lTexts: array[TMaxCronDayMatchMode] of string;
  lMonth, lDom, lDow, lTime, lYear, lMinute, lSecond, lRow, lFailureCount: Integer;
  lBothDays, lBaseRejected, lCheckDayModes: Boolean;

  procedure Expect(const aCondition: Boolean; const aProperty: string);
  begin
    if aCondition then
      Exit;
    Inc(lFailureCount);
    if lFailureCount <= 12 then
      lFailures := lFailures + sLineBreak + Format('%s/%s/%s/%s: "%s"',
        [cDialects[lDialect], cModes[lMode], lExpr, aProperty, lText]);
  end;

  function ExpectedComposition(const aLegacyFallback: Boolean): string;
  var
    lDayClause, lClock: string;
  begin
    if lBothDays then
    begin
      if lMode = dmOr then
        lDayClause := cDomClauses[lDom] + cOr + cDowClauses[lDow]
      else
        lDayClause := cDomClauses[lDom] + cAnd + cDowConditions[lDow];
    end else
      lDayClause := cDomClauses[lDom] + cDowClauses[lDow];

    lClock := lTimeText;
    if aLegacyFallback and (lTime <> 0) then
    begin
      if lDialect = cdQuartzSecondsFirst then
        lClock := Format('08:10:%.2d, 08:40:%.2d, 10:10:%.2d and 10:40:%.2d',
          [lSecond, lSecond, lSecond, lSecond])
      else
        lClock := '08:10, 08:40, 10:10 and 10:40';
    end;
    if (lDom = 0) and (lDow = 0) then
      Result := 'At ' + lClock + ' every day' + lScope
    else
      Result := 'At ' + lClock + lScope + ' on ' + lDayClause;
  end;

  function ExpectedLegacyText: string;
  begin
    if (lTime <> 0) or (lYear <> 0) then
      Exit('');
    if (lDom = 0) and (lMonth = 0) and (lDow = 0) then
      Exit('Every day at ' + lTimeText);
    if (lDom = 0) and (lMonth = 0) and (lDow = 1) then
      Exit('Every week on Mon,Thu at ' + lTimeText);
    if (lDom = 1) and (lMonth = 0) and (lDow = 0) then
      Exit('Every month on day 15 at ' + lTimeText);
    if (lDom = 1) and (lMonth = 1) and (lDow = 0) then
      Exit('Every year on Feb 15 at ' + lTimeText);
    Result := '';
  end;

  procedure CheckAcceptedRow;
  var
    lOld, lExpected: string;
    lNeedsChange: Boolean;
  begin
    // Column 5 holds the old text. A sixth column records an approved correction.
    lOld := lColumns[4];
    if lOld = 'Custom schedule' then
    begin
      lExpected := ExpectedComposition(True);
      lNeedsChange := True;
      lCheckDayModes := True;
    end else begin
      lExpected := ExpectedLegacyText;
      Expect(lExpected <> '', 'no expected faithful legacy wording');
      lNeedsChange := (lDialect = cdQuartzSecondsFirst) and (lSecond = 0) and
        (lOld + ':00' = lExpected);
      Expect(lNeedsChange or (lOld = lExpected), 'old text differs for a reason other than omitted Quartz seconds');
    end;
    Expect(lNeedsChange = (lColumns.Count = 6), 'fixture correction must match the old omission');
    if lColumns.Count = 6 then
    begin
      Expect(lColumns[5] <> lOld, 'fixture correction must change the old text');
      Expect(lColumns[5] = lExpected, 'fixture correction differs from expected wording');
    end;
    Expect(lText = lExpected, 'expected "' + lExpected + '"');
  end;

  procedure CheckFullrangeOr;
  var
    lDate: TDateTime;
  begin
    // A full-range DOM must leave the Saturday rule active even in OR mode.
    lPlan.Dialect := cdStandard;
    lPlan.DayMatchMode := dmOr;
    lPlan.Parse('0 9 * FEB L');
    Assert.IsTrue(lPlan.FindNextScheduleDate(EncodeDate(2026, 2, 1), lDate));
    Assert.AreEqual(CronDateTimeToMs(EncodeDateTime(2026, 2, 7, 9, 0, 0, 0)),
      CronDateTimeToMs(lDate), 'OR with full-range DOM must still wait for Saturday');
  end;

  procedure CheckUnionRow;
  var
    lUnion, lOther: TCronSchedulePlan;
    lOtherExpr, lOtherText, lActual: string;
    lDescriptions: TArray<string>;
  begin
    if lDialect = cdQuartzSecondsFirst then
    begin
      lOtherExpr := '17 20 12 7W,LW FEB ?';
      lOtherText := 'At 12:20:17';
    end else begin
      lOtherExpr := '20 12 7W,LW FEB *';
      lOtherText := 'At 12:20';
    end;
    lOtherText := lOtherText + ' in Feb on the weekday nearest day 7 and the last weekday';
    lUnion := TCronSchedulePlan.Create;
    lOther := nil;
    try
      lOther := TCronSchedulePlan.Create;
      lOther.Dialect := lDialect;
      lOther.Parse(lOtherExpr);
      lUnion.Dialect := lDialect;
      lUnion.DayMatchMode := lMode;
      lUnion.Parse(lExpr + ' | ' + lOtherExpr);
      lUnion.ExceptPlan := lOtherExpr + ' | ' + lExpr;
      lActual := lUnion.Describe;
      // The entire composition also checks the label count and each day/scope clause.
      Assert.AreEqual('Any of: ' + ExpectedComposition(False) + '; ' + lOtherText +
        '. Except: Any of: ' + lOtherText + '; ' + ExpectedComposition(False), lActual, lExpr);
      lDescriptions := lActual.Split([';']);
      CheckDescribedTime(lPlan, Copy(lDescriptions[0], Length('Any of: ') + 1, MaxInt), lExpr);
      CheckDescribedTime(lOther, Trim(Copy(lDescriptions[1], 1, Pos('. Except: ', lDescriptions[1]) - 1)),
        lOtherExpr);
      CheckDescribedTime(lOther, Copy(lDescriptions[1], Pos('Any of: ', lDescriptions[1]) +
        Length('Any of: '), MaxInt), lOtherExpr);
      CheckDescribedTime(lPlan, Trim(lDescriptions[2]), lExpr);
    finally
      lOther.Free;
      lUnion.Free;
    end;
  end;

  procedure CheckRows;
  var
    lRowMode: TMaxCronDayMatchMode;
  begin
    lBothDays := (lDom > 0) and (lDow > 0);
    lCheckDayModes := False;
    lPlan.Parse(lExpr);
    for lRowMode := Low(TMaxCronDayMatchMode) to High(TMaxCronDayMatchMode) do
    begin
      lMode := lRowMode;
      while (lRow < lFixture.Count) and (Pos('#', lFixture[lRow]) = 1) do
        Inc(lRow);
      Assert.IsTrue(lRow < lFixture.Count, 'Missing fixture row for ' + lExpr);
      lColumns.DelimitedText := lFixture[lRow];
      Inc(lRow);
      Assert.IsTrue((lColumns.Count = 5) or (lColumns.Count = 6), lExpr);
      Assert.AreEqual(cDialects[lDialect], lColumns[0], lExpr);
      Assert.AreEqual(cModes[lMode], lColumns[1], lExpr);
      Assert.AreEqual(lExpr, lColumns[2], 'Fixture expression at line ' + IntToStr(lRow));

      lPlan.DayMatchMode := lMode;
      lText := lPlan.Describe;
      CheckDescribedTime(lPlan, lText, lExpr);
      lTexts[lMode] := lText;
      if lMode = dmDefault then
        lBaseRejected := lColumns[3] = 'REJECTED';
      Assert.IsTrue(lBaseRejected = (lColumns[3] = 'REJECTED'), 'Base parse status differs by mode: ' + lExpr);
      if lColumns[3] = 'OK' then
        CheckAcceptedRow
      else
      begin
        Assert.AreEqual('REJECTED', lColumns[3], lExpr);
        Assert.AreEqual(5, lColumns.Count, lExpr);
        Assert.AreEqual('', lColumns[4], lExpr);
        Expect(lText = ExpectedComposition(False), 'expected "' + ExpectedComposition(False) + '"');
        CheckUnionRow;
        lCheckDayModes := True;
      end;
    end;
    if lCheckDayModes then
    begin
      Expect(lTexts[dmDefault] = lTexts[dmAnd], 'default and AND text differ');
      Expect((lTexts[dmAnd] <> lTexts[dmOr]) = lBothDays, 'AND/OR text distinction');
    end;
  end;

begin
  lFailures := '';
  lFailureCount := 0;
  lRow := 0;
  lFixture := TStringList.Create;
  lColumns := TStringList.Create;
  try
    lFixture.LoadFromFile(FindRepoRootDir + PathDelim + 'tests' + PathDelim + 'data' +
      PathDelim + 'describe' + PathDelim + 'modifier-matrix-base.txt', TEncoding.UTF8);
    lColumns.Delimiter := #9;
    lColumns.QuoteChar := #0;
    lColumns.StrictDelimiter := True;
    for lDialect := Low(TMaxCronDialect) to High(TMaxCronDialect) do
    begin
      lPlan := TCronSchedulePlan.Create;
      try
        lPlan.Dialect := lDialect;
        CheckGeneratedTimeFields(lPlan);
        for lMonth := Low(cMonths) to High(cMonths) do
          for lDom := Low(cDoms) to High(cDoms) do
            for lDow := Low(cDows) to High(cDows) do
              for lTime := 0 to 1 do
                for lYear := 0 to Ord(lDialect <> cdStandard) do
                begin
                  lMinute := (cSeed + 17 * lMonth + 11 * lDom + 7 * lDow) mod 60;
                  lSecond := 0;
                  if lDialect = cdQuartzSecondsFirst then
                    lSecond := (lMinute mod 3) * 17;
                  if lTime = 0 then
                  begin
                    lPrefix := Format('%d 9 ', [lMinute]);
                    lTimeText := Format('09:%.2d', [lMinute]);
                    if lDialect = cdQuartzSecondsFirst then
                      lTimeText := lTimeText + Format(':%.2d', [lSecond]);
                  end else begin
                    lPrefix := '10,40 8-10/2 ';
                    lTimeText := Format('hours 8,10, minutes 10,40, seconds %d', [lSecond]);
                  end;
                  if lDialect = cdQuartzSecondsFirst then
                    lPrefix := Format('%d ', [lSecond]) + lPrefix;

                  lExpr := lPrefix + cDoms[lDom] + ' ' + cMonths[lMonth] + ' ' + cDows[lDow];
                  lScope := cMonthScopes[lMonth];
                  if lYear = 1 then
                  begin
                    lExpr := lExpr + ' 2027';
                    lScope := lScope + ' in 2027';
                  end;
                  CheckRows;
                end;
      finally
        lPlan.Free;
      end;
    end;
    while (lRow < lFixture.Count) and (Pos('#', lFixture[lRow]) = 1) do
      Inc(lRow);
    Assert.AreEqual(lFixture.Count, lRow, 'Unexpected trailing fixture rows');
    Assert.AreEqual(0, lFailureCount, lFailures);

    lPlan := TCronSchedulePlan.Create;
    try
      CheckFullrangeOr;
    finally
      lPlan.Free;
    end;
  finally
    lColumns.Free;
    lFixture.Free;
  end;
end;

procedure TTestScheduleNext.LegacyDescriptionOmissions;
var
  lPlan: TCronSchedulePlan;
  lDialect: TMaxCronDialect;
  lPrefix, lTime, lFailures, lText: string;

  procedure Check(const aExpr, aExpected: string; const aMode: TMaxCronDayMatchMode = dmAnd);
  begin
    lPlan.DayMatchMode := aMode;
    lPlan.Parse(aExpr);
    lText := lPlan.Describe;
    if lText <> aExpected then
      lFailures := lFailures + sLineBreak + Format('Dialect %d mode %d, %s: expected "%s", got "%s"',
        [Ord(lPlan.Dialect), Ord(aMode), aExpr, aExpected, lText]);
  end;

  procedure SetTime(const aMinute, aSecond: Integer);
  begin
    lPrefix := Format('%d 9 ', [aMinute]);
    lTime := Format('09:%.2d', [aMinute]);
    if lDialect = cdQuartzSecondsFirst then
    begin
      lPrefix := Format('%d ', [aSecond]) + lPrefix;
      lTime := lTime + Format(':%.2d', [aSecond]);
    end;
  end;

begin
  lFailures := '';
  for lDialect := Low(TMaxCronDialect) to High(TMaxCronDialect) do
  begin
    lPlan := TCronSchedulePlan.Create;
    try
      lPlan.Dialect := lDialect;
      SetTime(20, 34);
      Check(lPrefix + '11,23 * *', 'At ' + lTime + ' on day 11 and day 23');
      SetTime(1, 17);
      Check(lPrefix + '11,23 FEB,SEP MON,THU',
        'At ' + lTime + ' in Feb,Sep on day 11 and day 23, but only when it is a Mon or a Thu');
      SetTime(15, 0);
      Check(lPrefix + '11,23 FEB,SEP MON#2',
        'At ' + lTime + ' in Feb,Sep on day 11 and day 23, and also on the second Mon of each month', dmOr);
      SetTime(48, 0);
      Check(lPrefix + '11,23 * FRIL',
        'At ' + lTime + ' on day 11 and day 23, but only when it is the last Fri of the month');

      case lDialect of
        cdStandard:
          begin
            Check('0 9 * * *', 'Every day at 09:00');
            Check('*/5 * * * *', 'Every 5 minutes');
            Check('0 8-10 * * *', 'At 08:00, 09:00 and 10:00 every day');
            Check('12,47 6,19 * * *', 'At 06:12, 06:47, 19:12 and 19:47 every day');
          end;
        cdQuartzSecondsFirst:
          begin
            Check('0 0 9 * * *', 'Every day at 09:00:00');
            Check('0 0 9 * * MON', 'Every week on Mon at 09:00:00');
            Check('0 0 9 15 * *', 'Every month on day 15 at 09:00:00');
            Check('0 0 9 15 FEB *', 'Every year on Feb 15 at 09:00:00');
            Check('0 55-59 * * * *', 'At hours any, minutes 55,56,57,58,59, seconds 0 every day');
            Check('0 50-54/2 * * * *', 'At hours any, minutes 50,52,54, seconds 0 every day');
            Check('20-24/2 * * * * *', 'At hours any, minutes any, seconds 20,22,24 every day');
            Check('0 0 8-10 * * *', 'At 08:00:00, 09:00:00 and 10:00:00 every day');
            Check('0,5 0 1-3 * * *', 'At 01:00:00, 01:00:05, 02:00:00, 02:00:05, 03:00:00 and 03:00:05 every day');
            Check('0 */5 * * * *', 'Every 5 minutes at second 00');
            Check('0 0 */2 * * *', 'Every 2 hours at second 00');
          end;
        cdMaxCron:
          begin
            Check('10,40 8-10/2 * * * * 5,35', 'At hours 8,10, minutes 10,40, seconds 5,35 every day');
            Check('0 9 * * *', 'Every day at 09:00');
            Check('*/5 * * * *', 'Every 5 minutes');
            Check('0 8-10 * * *', 'At 08:00, 09:00 and 10:00 every day');
            Check('12,47 6,19 * * *', 'At 06:12, 06:47, 19:12 and 19:47 every day');
          end;
      end;
    finally
      lPlan.Free;
    end;
  end;
  Assert.AreEqual('', lFailures);
end;

procedure TTestScheduleNext.ModifierListOracle;
const
  cDom: array[0..7] of string = ('', '1W', '15W', '31W', 'LW', 'L', 'L-3', 'LW-2');
  cDow: array[0..4] of string = ('MON#2', 'WED#1', 'SUN#5', 'FRIL', 'L');
  cSeed = 118;
var
  lPlan: TCronSchedulePlan;
  lDialect: TmaxCronDialect;
  lMode: TmaxCronDayMatchMode;
  lSeed: Cardinal;
  lDom, lDow, lExpr: string;
  lDomSet: set of 0..7;
  lPlainDay: Integer;
  lDowSet: set of 0..4;
  i, j, k, y: Integer;
  lStart, lEnd, lDay, lActual, lCursor, lExpected: TDateTime;

  function Pick(const aCount: Cardinal): Integer;
  begin
    lSeed := Cardinal((UInt64(lSeed) * 1664525 + 1013904223) and $FFFFFFFF);
    Result := (lSeed shr 16) mod aCount;
  end;

  function DomMatch(const aDate: TDateTime): Boolean;
  var
    lDayNumber, lMonthLength, lWeekdaysAfter, lTarget, lDistance, lClosest, n: Integer;
  begin
    lDayNumber := DayOf(aDate);
    lMonthLength := DaysInMonth(aDate);
    if ((0 in lDomSet) and (lDayNumber = lPlainDay)) or
       ((5 in lDomSet) and (lDayNumber = lMonthLength)) or
       ((6 in lDomSet) and (lDayNumber = lMonthLength - 3)) then
      Exit(True);
    if DayOfTheWeek(aDate) > 5 then
      Exit(False);

    lWeekdaysAfter := 0;
    for n := 1 to lMonthLength - lDayNumber do
      if DayOfTheWeek(IncDay(aDate, n)) <= 5 then
        Inc(lWeekdaysAfter);
    if ((4 in lDomSet) and (lWeekdaysAfter = 0)) or
       ((7 in lDomSet) and (lWeekdaysAfter = 2)) then
      Exit(True);

    for n := 1 to 3 do
    begin
      if not (n in lDomSet) then
        Continue;
      case n of
        1: lTarget := 1;
        2: lTarget := 15;
      else
        lTarget := 31;
      end;
      if lTarget > lMonthLength then
        Continue;
      lClosest := lMonthLength;
      for lDistance := 1 - lDayNumber to lMonthLength - lDayNumber do
        if DayOfTheWeek(IncDay(aDate, lDistance)) <= 5 then
          if Abs(lDayNumber + lDistance - lTarget) < lClosest then
            lClosest := Abs(lDayNumber + lDistance - lTarget);
      if Abs(lDayNumber - lTarget) = lClosest then
        Exit(True);
    end;
    Result := False;
  end;

  function DowMatch(const aDate: TDateTime): Boolean;
  var
    lWeekday, lOrdinal: Integer;
  begin
    lWeekday := DayOfTheWeek(aDate);
    lOrdinal := (DayOf(aDate) - 1) div 7 + 1;
    Result := ((0 in lDowSet) and (lWeekday = 1) and (lOrdinal = 2)) or
      ((1 in lDowSet) and (lWeekday = 3) and (lOrdinal = 1)) or
      ((2 in lDowSet) and (lWeekday = 7) and (lOrdinal = 5)) or
      ((3 in lDowSet) and (lWeekday = 5) and (DayOf(aDate) + 7 > DaysInMonth(aDate))) or
      ((4 in lDowSet) and (lWeekday = 6));
  end;

  function Matches(const aDate: TDateTime): Boolean;
  begin
    if lMode = dmAnd then
      Result := DomMatch(aDate) and DowMatch(aDate)
    else
      Result := DomMatch(aDate) or DowMatch(aDate);
  end;

begin
  lSeed := cSeed;
  for lDialect := Low(TMaxCronDialect) to High(TMaxCronDialect) do
  begin
    lPlan := TCronSchedulePlan.Create;
    try
      lPlan.Dialect := lDialect;
      for i := 1 to 16 do
      begin
        lDomSet := [];
        lDowSet := [];
        lPlainDay := 1 + Pick(31);
        lDom := '';
        lDow := '';
        for j := 1 to 2 + Pick(3) do
        begin
          k := Pick(Length(cDom));
          Include(lDomSet, k);
          if j > 1 then
            lDom := lDom + ',';
          if k = 0 then
            lDom := lDom + IntToStr(lPlainDay)
          else
            lDom := lDom + cDom[k];
        end;
        for j := 1 to 2 + Pick(3) do
        begin
          k := Pick(Length(cDow));
          Include(lDowSet, k);
          if j > 1 then
            lDow := lDow + ',';
          lDow := lDow + cDow[k];
        end;
        lExpr := '0 9 ' + lDom + ' * ' + lDow;
        if lDialect = cdQuartzSecondsFirst then
          lExpr := '0 ' + lExpr;
        lPlan.Parse(lExpr);
        for lMode := dmAnd to dmOr do
        begin
          lPlan.DayMatchMode := lMode;
          for y := 2023 to 2026 do
          begin
            if y = 2024 then
              lStart := EncodeDate(y, 2, 1)
            else
              lStart := EncodeDate(y, 1 + Pick(12), 1);
            lEnd := IncMonth(lStart, 2);
            lCursor := lStart;
            lDay := lStart;
            while lDay < lEnd do
            begin
              if Matches(lDay) then
              begin
                lExpected := IncHour(lDay, 9);
                Assert.IsTrue(lPlan.FindNextScheduleDate(lCursor, lActual), lExpr);
                Assert.AreEqual(CronDateTimeToMs(lExpected), CronDateTimeToMs(lActual), lExpr);
                lCursor := lActual;
              end;
              lDay := IncDay(lDay);
            end;
            if lPlan.FindNextScheduleDate(lCursor, lActual, 0, lEnd) then
              Assert.IsTrue(lActual >= lEnd, lExpr);
            lCursor := lEnd;
            lDay := IncDay(lEnd, -1);
            while lDay >= lStart do
            begin
              if Matches(lDay) then
              begin
                lExpected := IncHour(lDay, 9);
                Assert.IsTrue(lPlan.FindPreviousScheduleDate(lCursor, lActual), lExpr);
                Assert.AreEqual(CronDateTimeToMs(lExpected), CronDateTimeToMs(lActual), lExpr);
                lCursor := lActual;
              end;
              lDay := IncDay(lDay, -1);
            end;
            if lPlan.FindPreviousScheduleDate(lCursor, lActual) then
              Assert.IsTrue(lActual < lStart, lExpr);
          end;
        end;
      end;
    finally
      lPlan.Free;
    end;
  end;
end;

procedure TTestScheduleNext.Next_SecondDefaultsToZero;
var
  Base: TDateTime;
  Expected: TDateTime;
begin
  // Abridged: minute hour dom month dow year => second defaults to 0
  Base := EncodeDateTime(2025, 1, 1, 0, 0, 0, 0);
  Expected := EncodeDateTime(2025, 1, 1, 0, 1, 0, 0);
  AssertNext('* * * * * *', Base, Expected);
end;

procedure TTestScheduleNext.Next_LeapDay;
var
  Base: TDateTime;
  Expected: TDateTime;
begin
  Base := EncodeDateTime(2023, 12, 31, 23, 59, 59, 0);
  Expected := EncodeDateTime(2024, 2, 29, 0, 0, 0, 0);
  AssertNext('0 0 29 2 * * 0 0', Base, Expected);
end;

procedure TTestScheduleNext.Next_MonthEndClamp;
var
  Plan: TCronSchedulePlan;
  NextDt: TDateTime;
  Base: TDateTime;
begin
  // 31st in February should skip to next month that has 31 days
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('0 0 31 * * * 0 0');
    Base := EncodeDateTime(2025, 2, 1, 0, 0, 0, 0);
    Assert.IsTrue(Plan.FindNextScheduleDate(Base, NextDt));
    Assert.IsTrue(DayOf(NextDt) = 31);
    Assert.IsTrue(MonthOf(NextDt) <> 2);
  finally
    Plan.Free;
  end;
end;

procedure TTestScheduleNext.Next_DomDow_OrVsAnd;
var
  Plan: TCronSchedulePlan;
  NextDt: TDateTime;
  Base: TDateTime;
begin
  // DOM=1 and DOW=Mon (1). In OR mode we should get next Monday; in AND mode we need the next month where 1st is Monday.
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('0 0 1 * 1 * 0 0');
    Base := EncodeDateTime(2025, 1, 1, 23, 59, 59, 0); // next search starts at 2025-01-02 00:00:00

    Plan.DayMatchMode := dmOr;
    Assert.IsTrue(Plan.FindNextScheduleDate(Base, NextDt));
    Assert.AreEqual(EncodeDateTime(2025, 1, 6, 0, 0, 0, 0), NextDt, 0.0);

    Plan.DayMatchMode := dmAnd;
    Assert.IsTrue(Plan.FindNextScheduleDate(Base, NextDt));
    Assert.AreEqual(EncodeDateTime(2025, 9, 1, 0, 0, 0, 0), NextDt, 0.0);
  finally
    Plan.Free;
  end;
end;

procedure TTestScheduleNext.Next_DomDow_OrMode_Oracle_BruteForceMatrix;
const
  cDomValues: array [0 .. 4] of Word = (1, 2, 15, 28, 31);
  cDowValues: array [0 .. 6] of Word = (0, 1, 2, 3, 4, 5, 6);
var
  lPlan: TCronSchedulePlan;
  lBaseDates: array [0 .. 7] of TDateTime;
  lDomIndex: Integer;
  lDowIndex: Integer;
  lBaseIndex: Integer;
  lDayScan: Integer;
  lDomValue: Word;
  lDowValue: Word;
  lExpr: string;
  lBase: TDateTime;
  lActual: TDateTime;
  lExpected: TDateTime;
  lCandidate: TDateTime;
  lFound: Boolean;
  lCandidateDow: Integer;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lBaseDates[0] := EncodeDateTime(2024, 2, 29, 23, 59, 59, 0);
    lBaseDates[1] := EncodeDateTime(2025, 1, 1, 23, 59, 59, 0);
    lBaseDates[2] := EncodeDateTime(2025, 2, 28, 23, 59, 59, 0);
    lBaseDates[3] := EncodeDateTime(2025, 3, 1, 12, 0, 0, 0);
    lBaseDates[4] := EncodeDateTime(2025, 6, 15, 8, 30, 0, 0);
    lBaseDates[5] := EncodeDateTime(2025, 12, 31, 23, 59, 59, 0);
    lBaseDates[6] := EncodeDateTime(2026, 1, 31, 23, 59, 59, 0);
    lBaseDates[7] := EncodeDateTime(2026, 2, 1, 0, 0, 0, 0);

    for lDomIndex := Low(cDomValues) to High(cDomValues) do
    begin
      lDomValue := cDomValues[lDomIndex];
      for lDowIndex := Low(cDowValues) to High(cDowValues) do
      begin
        lDowValue := cDowValues[lDowIndex];
        lExpr := Format('0 0 %d * %d * 0 0', [lDomValue, lDowValue]);
        lPlan.Parse(lExpr);
        lPlan.DayMatchMode := TmaxCronDayMatchMode.dmOr;

        for lBaseIndex := Low(lBaseDates) to High(lBaseDates) do
        begin
          lBase := lBaseDates[lBaseIndex];
          lExpected := 0;
          Assert.IsTrue(lPlan.FindNextScheduleDate(lBase, lActual),
            Format('Scheduler did not find next date for expr=%s base=%s',
              [lExpr, DateTimeToStr(lBase)]));

          lCandidate := Trunc(lBase);
          if lCandidate <= lBase then
            lCandidate := IncDay(lCandidate);

          lFound := False;
          for lDayScan := 0 to 3660 do
          begin
            lCandidateDow := DayOfTheWeek(lCandidate) mod 7;
            if (DayOf(lCandidate) = lDomValue) or (lCandidateDow = lDowValue) then
            begin
              lExpected := lCandidate;
              lFound := True;
              Break;
            end;
            lCandidate := IncDay(lCandidate);
          end;

          Assert.IsTrue(lFound,
            Format('Oracle did not find next date for expr=%s base=%s', [lExpr, DateTimeToStr(lBase)]));
          Assert.AreEqual(lExpected, lActual, 0.0,
            Format('Oracle mismatch for expr=%s base=%s', [lExpr, DateTimeToStr(lBase)]));
        end;
      end;
    end;
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.Next_Dow_Sunday_ZeroOrSeven;
var
  Plan: TCronSchedulePlan;
  Next0: TDateTime;
  Next7: TDateTime;
  NextName: TDateTime;
  Base: TDateTime;
begin
  Base := EncodeDateTime(2025, 1, 1, 0, 0, 0, 0); // Wednesday

  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('0 0 * * 0 * 0 0'); // Sunday = 0
    Assert.IsTrue(Plan.FindNextScheduleDate(Base, Next0));

    Plan.Parse('0 0 * * 7 * 0 0'); // Sunday = 7 (alias)
    Assert.IsTrue(Plan.FindNextScheduleDate(Base, Next7));

    Plan.Parse('0 0 * * Sun * 0 0'); // Sunday by name
    Assert.IsTrue(Plan.FindNextScheduleDate(Base, NextName));

    Assert.AreEqual(Next0, Next7, 0.0);
    Assert.AreEqual(Next0, NextName, 0.0);
    Assert.AreEqual(EncodeDateTime(2025, 1, 5, 0, 0, 0, 0), Next0, 0.0); // next Sunday
  finally
    Plan.Free;
  end;
end;

procedure TTestScheduleNext.Next_Dow_Quartz_OneBased;
var
  lPlan: TCronSchedulePlan;
  lNext: TDateTime;
  lBase: TDateTime;
begin
  lBase := EncodeDateTime(2025, 1, 1, 0, 0, 0, 0); // Wednesday

  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := cdQuartzSecondsFirst;
    lPlan.Parse('0 0 0 ? * 2'); // Monday (Quartz 1=Sun, 2=Mon)
    Assert.IsTrue(lPlan.FindNextScheduleDate(lBase, lNext));
    Assert.AreEqual(EncodeDateTime(2025, 1, 6, 0, 0, 0, 0), lNext, 0.0);
  finally
    lPlan.Free;
  end;
end;

procedure TTestScheduleNext.Next_Dom_LastDay;
var
  Base: TDateTime;
  Expected: TDateTime;
begin
  Base := EncodeDateTime(2025, 1, 10, 0, 0, 0, 0);
  Expected := EncodeDateTime(2025, 1, 31, 0, 0, 0, 0);
  AssertNext('0 0 L 1 *', Base, Expected);
end;

procedure TTestScheduleNext.Next_Dom_LastWeekday;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 5, 1, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 5, 30, 0, 0, 0, 0);
  AssertNext('0 0 LW 5 *', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dom_LastWeekday_AfterMonth;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 8, 31, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 9, 30, 0, 0, 0, 0);
  AssertNext('0 0 LW * *', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dom_NearestWeekday;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 3, 1, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 3, 14, 0, 0, 0, 0);
  AssertNext('0 0 15W 3 *', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dom_NearestWeekday_OnSunday;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 6, 1, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 6, 16, 0, 0, 0, 0);
  AssertNext('0 0 15W 6 *', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dom_NearestWeekday_AfterMonth;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 3, 20, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 4, 15, 0, 0, 0, 0);
  AssertNext('0 0 15W * *', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dom_NearestWeekday_AtMonthStart;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 1, 31, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 2, 3, 0, 0, 0, 0);
  AssertNext('0 0 1W 2 *', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dom_NearestWeekday_AtMonthEnd;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 8, 1, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 8, 29, 0, 0, 0, 0);
  AssertNext('0 0 31W 8 *', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dow_LastInMonth;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 4, 1, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 4, 25, 0, 0, 0, 0);
  AssertNext('0 0 * 4 5L', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dow_LastInMonth_AfterMonth;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 4, 30, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 5, 30, 0, 0, 0, 0);
  AssertNext('0 0 * * 5L', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dow_NthInMonth;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 6, 1, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 6, 17, 0, 0, 0, 0);
  AssertNext('0 0 * 6 2#3', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dow_NthInMonth_AfterMonth;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 6, 20, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 7, 15, 0, 0, 0, 0);
  AssertNext('0 0 * * 2#3', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dow_NthInMonth_SkipMonthWhenMissing;
var
  lBase: TDateTime;
  lExpected: TDateTime;
begin
  lBase := EncodeDateTime(2025, 2, 1, 0, 0, 0, 0);
  lExpected := EncodeDateTime(2025, 3, 31, 0, 0, 0, 0);
  AssertNext('0 0 * * 1#5', lBase, lExpected);
end;

procedure TTestScheduleNext.Next_Dow_NoSpec;
var
  Base: TDateTime;
  Expected: TDateTime;
begin
  Base := EncodeDateTime(2025, 6, 1, 0, 0, 0, 0);
  Expected := EncodeDateTime(2025, 7, 10, 0, 0, 0, 0);
  AssertNext('0 0 10 7 ?', Base, Expected);
end;

procedure TTestScheduleNext.Next_YearRestriction_NoLeapDay;
var
  Plan: TCronSchedulePlan;
  NextDt: TDateTime;
  Base: TDateTime;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('0 0 29 2 * 2025 0 0');
    Base := EncodeDateTime(2025, 1, 1, 0, 0, 0, 0);
    Assert.IsFalse(Plan.FindNextScheduleDate(Base, NextDt));
  finally
    Plan.Free;
  end;
end;

procedure TTestScheduleNext.Next_GetNextOccurrences_CountZero;
var
  Plan: TCronSchedulePlan;
  Dates: TDates;
  Base: TDateTime;
  Count: Integer;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('* * * * * *');
    Base := EncodeDateTime(2025, 1, 1, 0, 0, 0, 0);
    Count := Plan.GetNextOccurrences(0, Base, Dates);
    Assert.AreEqual(0, Count);
    Assert.AreEqual<Integer>(0, Length(Dates));
  finally
    Plan.Free;
  end;
end;

procedure TTestScheduleNext.Next_GetNextOccurrences_LargeCount;
const
  ExpectedCount = 20;
var
  Plan: TCronSchedulePlan;
  Dates: TDates;
  Base: TDateTime;
  Count: Integer;
  i: Integer;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('*/5 * * * * * 0 0');
    Base := EncodeDateTime(2025, 1, 1, 0, 0, 0, 0);
    Count := Plan.GetNextOccurrences(ExpectedCount, Base, Dates);
    Assert.AreEqual(ExpectedCount, Count);
    Assert.AreEqual<Integer>(ExpectedCount, Length(Dates));
    for i := 1 to Length(Dates) - 1 do
    begin
      Assert.IsTrue(Dates[i] > Dates[i - 1]);
      Assert.AreEqual<Int64>(5, MinutesBetween(Dates[i - 1], Dates[i]));
    end;
  finally
    Plan.Free;
  end;
end;

procedure TTestScheduleNext.Next_GetNextOccurrences_InvalidPlan;
var
  Plan: TCronSchedulePlan;
  Dates: TDates;
  Base: TDateTime;
  Count: Integer;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('0 0 29 2 * 2025 0 0');
    Base := EncodeDateTime(2025, 1, 1, 0, 0, 0, 0);
    Count := Plan.GetNextOccurrences(5, Base, Dates);
    Assert.AreEqual(0, Count);
    Assert.AreEqual<Integer>(0, Length(Dates));
  finally
    Plan.Free;
  end;
end;

end.
