unit TestHolidays;

{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, DateUtils, SysUtils,
  {$ELSE}
  System.Classes, System.DateUtils, System.IOUtils, System.SysUtils,
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron.Holidays, TestEnvironment;

type
  [TestFixture]
  TTestHolidays = class
  private
    function FixtureFile(const aName: string): string;
    function ReadDates(const aName: string): TArray<TDateTime>;
    function TempFile: string;
    function Event(const aBody: string): string;
    procedure CheckProfile(const aName: string);
    procedure CheckInvalid(const aRule: TMaxCronHolidayRule; const aField: string);
    procedure CheckIcsError(const aText: string; const aLine: Integer; const aReason: string);
  public
    [Test]
    procedure Easter_MatchesReferenceTable;
    [Test]
    procedure Easter_KnownAnchors;
    [Test]
    procedure Easter_OutOfRange_Raises;
    [Test]
    procedure Profile_PL_MatchesReference;
    [Test]
    procedure Profile_DE_MatchesReference;
    [Test]
    procedure Profile_USFED_MatchesReference;
    [Test]
    procedure Profile_USFED_ThanksgivingFourthThursday;
    [Test]
    procedure Profile_Unknown_Raises;
    [Test]
    procedure Profile_NameCaseInsensitive_IdCanonical;
    [Test]
    procedure Profile_PL_Epiphany2011;
    [Test]
    procedure Profile_PL_ChristmasEve2025;
    [Test]
    procedure Profile_USFED_Juneteenth2021Observed;
    [Test]
    procedure Profile_USFED_NewYearObservedPreviousYear;
    [Test]
    procedure Profile_DE_CoincidingNamesJoined;
    [Test]
    procedure Rules_FixedOneOffEasterNthLast;
    [Test]
    procedure Rules_FifthWeekdayMissingSkipped;
    [Test]
    procedure Rules_Feb29LeapYearsOnly;
    [Test]
    procedure Rules_DurationCrossesYearEnd;
    [Test]
    procedure Rules_WindowBoundaries;
    [Test]
    procedure Rules_Invalid_Raises;
    [Test]
    procedure Rules_TooManyDays_Raises;
    [Test]
    procedure Rules_EmptyId_Raises;
    [Test]
    procedure GetHolidays_InclusiveSortedClamped;
    [Test]
    procedure GetHolidays_ReversedEmpty;
    [Test]
    procedure Ics_YearlyRRule_EveryYear;
    [Test]
    procedure Ics_TimedEvent_Rejected;
    [Test]
    procedure Ics_VTimeZone_Skipped;
    [Test]
    procedure Ics_MultiDayExclusiveEnd;
    [Test]
    procedure Ics_ExdateSplitsYears;
    [Test]
    procedure Ics_ExdateNonMatchingIgnored;
    [Test]
    procedure Ics_CountAndUntil;
    [Test]
    procedure Ics_CountFeb29;
    [Test]
    procedure Ics_CancelledSkipped;
    [Test]
    procedure Ics_AlarmAndTodoIgnored;
    [Test]
    procedure Ics_UnfoldingCrlfLfTab;
    [Test]
    procedure Ics_SummaryEscapes;
    [Test]
    procedure Ics_UnsupportedRRuleParts_Rejected;
    [Test]
    procedure Ics_Duration_RDate_RecurrenceId_Rejected;
    [Test]
    procedure Ics_DtEndNotAfterStart_Rejected;
    [Test]
    procedure Ics_SpanOver366_Rejected;
    [Test]
    procedure Ics_Structure_Rejected;
    [Test]
    procedure Ics_Limits_Rejected;
    [Test]
    procedure Ics_MalformedContentLines_Rejected;
    [Test]
    procedure Ics_OverlappingLongNames_Shared;
    [Test]
    procedure Rules_AggregateNameStorage_TooLarge;
    [Test]
    procedure Ics_Empty_Ok;
    [Test]
    procedure IcsFile_BomUtf8Names;
    [Test]
    procedure IcsFile_UnicodePath;
    [Test]
    procedure IcsFile_InvalidUtf8_Rejected;
    [Test]
    procedure IcsFile_Missing_TryFalse;
    [Test]
    procedure IcsFile_TooLarge_Rejected;
    [Test]
    procedure IcsFile_Timed_Rejected;
    [Test]
    procedure Calendar_ConcurrentReads;
  end;

implementation

{$IF Defined(MSWINDOWS) and not Defined(FPC)}
uses
  Winapi.Windows;
{$ELSEIF Defined(POSIX) and not Defined(FPC)}
uses
  Posix.Unistd;
{$ENDIF}

type
  THolidayReader = class(TThread)
  private
    fCalendar: IMaxCronHolidayCalendar;
    fFirst: Integer;
    fValues: TArray<Boolean>;
  protected
    procedure Execute; override;
  public
    constructor Create(const aCalendar: IMaxCronHolidayCalendar; const aFirst, aCount: Integer);
    property Values: TArray<Boolean> read fValues;
  end;

constructor THolidayReader.Create(const aCalendar: IMaxCronHolidayCalendar; const aFirst, aCount: Integer);
begin
  inherited Create(True);
  fCalendar := aCalendar;
  fFirst := aFirst;
  SetLength(fValues, aCount);
end;

procedure THolidayReader.Execute;
var
  i: Integer;
begin
  for i := 0 to High(fValues) do
    fValues[i] := fCalendar.IsHoliday(fFirst + i);
end;

function TTestHolidays.FixtureFile(const aName: string): string;
const
  cFixtureRoot = 'tests/data/holidays/';
var
  lRelative, lDir: string;
  i: Integer;
begin
  lRelative := StringReplace(cFixtureRoot + aName, '/', PathDelim, [rfReplaceAll]);
  lDir := GetTestEnvironmentVariable('MAXCRON_TEST_ROOT');
  if lDir <> '' then
    Exit(IncludeTrailingPathDelimiter(lDir) + lRelative);
  lDir := ExtractFileDir(ParamStr(0));
  for i := 0 to 8 do
  begin
    Result := IncludeTrailingPathDelimiter(lDir) + lRelative;
    if FileExists(Result) then
      Exit;
    lDir := ExtractFileDir(lDir);
  end;
  Result := ExpandFileName(lRelative);
end;

function TTestHolidays.ReadDates(const aName: string): TArray<TDateTime>;
var
  lLines: TStringList;
  lLine: string;
  lCount: Integer;
begin
  Result := nil;
  lLines := TStringList.Create;
  try
    lLines.LoadFromFile(FixtureFile(aName), TEncoding.UTF8);
    SetLength(Result, lLines.Count);
    lCount := 0;
    for lLine in lLines do
      if (lLine <> '') and (lLine[1] <> '#') then
      begin
        Result[lCount] := EncodeDate(StrToInt(Copy(lLine, 1, 4)), StrToInt(Copy(lLine, 6, 2)),
          StrToInt(Copy(lLine, 9, 2)));
        Inc(lCount);
      end;
    SetLength(Result, lCount);
  finally
    lLines.Free;
  end;
end;

function TTestHolidays.TempFile: string;
var
  lGuid: TGUID;
begin
  CreateGUID(lGuid);
  Result := IncludeTrailingPathDelimiter({$IFDEF FPC}string(GetTempDir(False)){$ELSE}TPath.GetTempPath{$ENDIF}) +
    GUIDToString(lGuid) + '.ics';
end;

function TTestHolidays.Event(const aBody: string): string;
begin
  Result := 'BEGIN:VCALENDAR'#10'BEGIN:VEVENT'#10 + aBody + #10'END:VEVENT'#10'END:VCALENDAR';
end;

procedure TTestHolidays.CheckProfile(const aName: string);
var
  lExpected: TArray<TDateTime>;
  lActual: TArray<TMaxCronHoliday>;
  i: Integer;
begin
  lExpected := ReadDates(aName + '.txt');
  lActual := TMaxCronHolidays.Profile(aName).GetHolidays(EncodeDate(1995, 1, 1), EncodeDate(2060, 12, 31));
  Assert.AreEqual<Integer>(Length(lExpected), Length(lActual), aName + ' holiday count');
  for i := 0 to High(lExpected) do
    Assert.AreEqual(Double(lExpected[i]), Double(lActual[i].Date), FormatDateTime('yyyy-mm-dd', lExpected[i]));
end;

procedure TTestHolidays.CheckInvalid(const aRule: TMaxCronHolidayRule; const aField: string);
begin
  try
    TMaxCronHolidays.FromRules('test', [TMaxCronHolidayRule.Fixed(1, 1, 'Valid'), aRule]);
    Assert.Fail('Expected rule validation error for ' + aField);
  except
    on E: EMaxCronHolidayError do
    begin
      Assert.IsTrue(Pos('rule 1', LowerCase(E.Message)) > 0, E.Message);
      Assert.IsTrue(Pos(aField, E.Message) > 0, E.Message);
    end;
  end;
end;

procedure TTestHolidays.CheckIcsError(const aText: string; const aLine: Integer; const aReason: string);
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError: string;
begin
  lRules := [TMaxCronHolidayRule.Fixed(1, 1, 'old')];
  Assert.IsFalse(TMaxCronHolidays.TryParseIcs(aText, lRules, lError), 'Expected rejection for ' + aReason);
  Assert.AreEqual<Integer>(0, Length(lRules), 'Import must be all or nothing');
  Assert.IsTrue(Pos(Format('ICS line %d: ', [aLine]), lError) = 1, lError);
  Assert.IsTrue(Pos(aReason, lError) > 0, lError);
end;

procedure TTestHolidays.Easter_MatchesReferenceTable;
var
  lDates: TArray<TDateTime>;
  i: Integer;
begin
  lDates := ReadDates('easter-1900-3000.txt');
  Assert.AreEqual<Integer>(1101, Length(lDates));
  for i := 0 to High(lDates) do
    Assert.AreEqual(Double(lDates[i]), Double(TMaxCronHolidays.EasterSunday(1900 + i)), IntToStr(1900 + i));
end;

procedure TTestHolidays.Easter_KnownAnchors;
begin
  Assert.AreEqual(Double(EncodeDate(1900, 4, 15)), Double(TMaxCronHolidays.EasterSunday(1900)));
  Assert.AreEqual(Double(EncodeDate(2000, 4, 23)), Double(TMaxCronHolidays.EasterSunday(2000)));
  Assert.AreEqual(Double(EncodeDate(2008, 3, 23)), Double(TMaxCronHolidays.EasterSunday(2008)));
  Assert.AreEqual(Double(EncodeDate(2027, 3, 28)), Double(TMaxCronHolidays.EasterSunday(2027)));
  Assert.AreEqual(Double(EncodeDate(2038, 4, 25)), Double(TMaxCronHolidays.EasterSunday(2038)));
  Assert.AreEqual(Double(EncodeDate(2285, 3, 22)), Double(TMaxCronHolidays.EasterSunday(2285)));
end;

procedure TTestHolidays.Easter_OutOfRange_Raises;
const
  cYears: array[0..1] of Integer = (1582, 10000);
var
  lYear: Integer;
begin
  for lYear in cYears do
  begin
    try
      TMaxCronHolidays.EasterSunday(lYear);
      Assert.Fail('Expected an Easter year error');
    except
      on E: EMaxCronHolidayError do
        Assert.IsTrue(Pos(IntToStr(lYear), E.Message) > 0, E.Message);
    end;
  end;
end;

procedure TTestHolidays.Profile_PL_MatchesReference;
begin
  CheckProfile('PL');
end;

procedure TTestHolidays.Profile_DE_MatchesReference;
begin
  CheckProfile('DE');
end;

procedure TTestHolidays.Profile_USFED_MatchesReference;
begin
  CheckProfile('US-FED');
end;

procedure TTestHolidays.Profile_USFED_ThanksgivingFourthThursday;
var
  lCalendar: IMaxCronHolidayCalendar;
  lYear, lDay, lMatches: Integer;
  lDate: TDateTime;
begin
  lCalendar := TMaxCronHolidays.Profile('US-FED');
  for lYear := 2000 to 2060 do
  begin
    lMatches := 0;
    for lDay := 22 to 28 do
    begin
      lDate := EncodeDate(lYear, 11, lDay);
      if lCalendar.IsHoliday(lDate) then
      begin
        Assert.AreEqual(4, Integer(DayOfTheWeek(lDate)));
        Inc(lMatches);
      end;
    end;
    Assert.AreEqual(1, lMatches, IntToStr(lYear));
  end;
end;

procedure TTestHolidays.Profile_Unknown_Raises;
begin
  try
    TMaxCronHolidays.Profile('XX');
    Assert.Fail('Expected an unknown profile error');
  except
    on E: EMaxCronHolidayError do
    begin
      Assert.IsTrue(Pos('PL', E.Message) > 0, E.Message);
      Assert.IsTrue(Pos('DE', E.Message) > 0, E.Message);
      Assert.IsTrue(Pos('US-FED', E.Message) > 0, E.Message);
    end;
  end;
end;

procedure TTestHolidays.Profile_NameCaseInsensitive_IdCanonical;
var
  lNames: TArray<string>;
begin
  lNames := TMaxCronHolidays.ProfileNames;
  Assert.AreEqual<Integer>(3, Length(lNames));
  Assert.AreEqual('PL', lNames[0]);
  Assert.AreEqual('DE', lNames[1]);
  Assert.AreEqual('US-FED', lNames[2]);
  Assert.AreEqual('US-FED', TMaxCronHolidays.Profile('uS-fEd').Id);
end;

procedure TTestHolidays.Profile_PL_Epiphany2011;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.Profile('PL');
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2011, 1, 6)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2010, 1, 6)));
end;

procedure TTestHolidays.Profile_PL_ChristmasEve2025;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.Profile('PL');
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2025, 12, 24)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2024, 12, 24)));
end;

procedure TTestHolidays.Profile_USFED_Juneteenth2021Observed;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.Profile('US-FED');
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2021, 6, 18)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2021, 6, 19)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2020, 6, 19)));
end;

procedure TTestHolidays.Profile_USFED_NewYearObservedPreviousYear;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.Profile('US-FED');
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2021, 12, 31)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2022, 1, 1)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2022, 12, 30)));
end;

procedure TTestHolidays.Profile_DE_CoincidingNamesJoined;
var
  lDate: TDateTime;
  lDays: TArray<TMaxCronHoliday>;
begin
  lDate := EncodeDate(2008, 5, 1);
  lDays := TMaxCronHolidays.Profile('DE').GetHolidays(lDate, lDate);
  Assert.AreEqual<Integer>(1, Length(lDays));
  Assert.AreEqual('Labour Day; Ascension Day', lDays[0].Name);
end;

procedure TTestHolidays.Rules_FixedOneOffEasterNthLast;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromRules(' Custom ', [
    TMaxCronHolidayRule.Fixed(1, 10, 'Fixed'),
    TMaxCronHolidayRule.OneOff(2026, 2, 10, 'Once'),
    TMaxCronHolidayRule.Easter(-2, 'Good Friday'),
    TMaxCronHolidayRule.NthWeekday(5, 4, 2, 'Second Thursday'),
    TMaxCronHolidayRule.LastWeekday(6, 1, 'Last Monday')]);
  Assert.AreEqual('Custom', lCalendar.Id);
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 1, 10) + 0.5));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 2, 10)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2027, 2, 10)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 4, 3)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 5, 14)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 6, 29)));
end;

procedure TTestHolidays.Rules_FifthWeekdayMissingSkipped;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromRules('test', [TMaxCronHolidayRule.NthWeekday(2, 4, 5, 'Fifth Thursday')]);
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2024, 2, 29)));
  Assert.AreEqual<Integer>(0, Length(lCalendar.GetHolidays(EncodeDate(2025, 2, 1), EncodeDate(2025, 3, 31))));
end;

procedure TTestHolidays.Rules_Feb29LeapYearsOnly;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromRules('test', [TMaxCronHolidayRule.Fixed(2, 29, 'Leap day')]);
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2000, 2, 29)));
  Assert.AreEqual<Integer>(0, Length(lCalendar.GetHolidays(EncodeDate(2100, 2, 1), EncodeDate(2100, 3, 31))));
end;

procedure TTestHolidays.Rules_DurationCrossesYearEnd;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromRules('test', [
    TMaxCronHolidayRule.OneOff(2025, 12, 31, 'Span').WithDays(3)]);
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2025, 12, 31)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 1, 2)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2026, 1, 3)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2027, 1, 1)));
end;

procedure TTestHolidays.Rules_WindowBoundaries;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromRules('test', [
    TMaxCronHolidayRule.Fixed(12, 31, 'Before').WithYears(1899, 1899).WithDays(2),
    TMaxCronHolidayRule.Fixed(12, 31, 'Year end')]);
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(1900, 1, 1)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(3000, 12, 31) + 0.99));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(1899, 12, 31)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(3001, 1, 1)));
  Assert.IsFalse(lCalendar.IsHoliday(-1));
end;

procedure TTestHolidays.Rules_Invalid_Raises;
var
  lRule: TMaxCronHolidayRule;
begin
  CheckInvalid(TMaxCronHolidayRule.OneOff(0, 2, 14, 'Invalid'), 'FirstYear');
  CheckInvalid(TMaxCronHolidayRule.OneOff(1899, 2, 14, 'Invalid'), 'FirstYear');
  CheckInvalid(TMaxCronHolidayRule.OneOff(3001, 2, 14, 'Invalid'), 'FirstYear');
  CheckInvalid(TMaxCronHolidayRule.Fixed(13, 1, 'Invalid'), 'Month');
  CheckInvalid(TMaxCronHolidayRule.Fixed(2, 30, 'Invalid'), 'Day');
  CheckInvalid(TMaxCronHolidayRule.LastWeekday(2, 8, 'Invalid'), 'Weekday');
  CheckInvalid(TMaxCronHolidayRule.NthWeekday(2, 1, 0, 'Invalid'), 'Nth');
  CheckInvalid(TMaxCronHolidayRule.Easter(366, 'Invalid'), 'EasterOffset');
  CheckInvalid(TMaxCronHolidayRule.Fixed(1, 1, 'Invalid').WithDays(367), 'DurationDays');
  CheckInvalid(TMaxCronHolidayRule.Fixed(1, 1, 'Invalid').WithYears(-1, 0), 'FirstYear');
  CheckInvalid(TMaxCronHolidayRule.Fixed(1, 1, 'Invalid').WithYears(2026, 2025), 'LastYear');
  CheckInvalid(TMaxCronHolidayRule.Fixed(1, 1, 'Invalid').WithDays(2).WithObservance(hoNearestWeekday), 'Observance');
  lRule := TMaxCronHolidayRule.Fixed(1, 1, 'Invalid');
  lRule.Kind := TMaxCronHolidayRuleKind(Byte(Length(lRule.Name) + 90));
  CheckInvalid(lRule, 'Kind');
end;

procedure TTestHolidays.Rules_TooManyDays_Raises;
begin
  try
    TMaxCronHolidays.FromRules('test', [
      TMaxCronHolidayRule.Fixed(1, 1, 'A').WithDays(366),
      TMaxCronHolidayRule.Fixed(1, 1, 'B').WithDays(366),
      TMaxCronHolidayRule.Fixed(1, 1, 'C').WithDays(366)]);
    Assert.Fail('Expected expansion limit error');
  except
    on E: EMaxCronHolidayError do
      Assert.IsTrue(Pos(IntToStr(cMaxCronHolidayMaxDays), E.Message) > 0, E.Message);
  end;
end;

procedure TTestHolidays.Rules_EmptyId_Raises;
begin
  try
    TMaxCronHolidays.FromRules('  ', []);
    Assert.Fail('Expected empty calendar ID error');
  except
    on E: EMaxCronHolidayError do
      Assert.IsTrue(Pos('id', LowerCase(E.Message)) > 0, E.Message);
  end;
end;

procedure TTestHolidays.GetHolidays_InclusiveSortedClamped;
var
  lCalendar: IMaxCronHolidayCalendar;
  lDays: TArray<TMaxCronHoliday>;
begin
  lCalendar := TMaxCronHolidays.FromRules('test', [
    TMaxCronHolidayRule.OneOff(1900, 1, 2, 'Later'),
    TMaxCronHolidayRule.OneOff(1900, 1, 1, 'A'),
    TMaxCronHolidayRule.OneOff(1900, 1, 1, 'B'),
    TMaxCronHolidayRule.OneOff(1900, 1, 1, 'A'),
    TMaxCronHolidayRule.Fixed(12, 31, 'Outside').WithYears(1899, 1899)]);
  lDays := lCalendar.GetHolidays(EncodeDate(1899, 12, 31), EncodeDate(1900, 1, 2) + 0.5);
  Assert.AreEqual<Integer>(2, Length(lDays));
  Assert.AreEqual(Double(EncodeDate(1900, 1, 1)), Double(lDays[0].Date));
  Assert.AreEqual('A; B', lDays[0].Name);
  Assert.AreEqual(Double(EncodeDate(1900, 1, 2)), Double(lDays[1].Date));
  Assert.AreEqual('Later', lDays[1].Name);
end;

procedure TTestHolidays.GetHolidays_ReversedEmpty;
var
  lCalendar: IMaxCronHolidayCalendar;
  lDate: TDateTime;
begin
  lCalendar := TMaxCronHolidays.Profile('PL');
  lDate := EncodeDate(2026, 1, 1);
  Assert.AreEqual<Integer>(0, Length(lCalendar.GetHolidays(lDate + 0.5, lDate)));
end;

procedure TTestHolidays.Ics_YearlyRRule_EveryYear;
var
  lCalendar: IMaxCronHolidayCalendar;
  lYear: Integer;
begin
  lCalendar := TMaxCronHolidays.FromIcs('yearly', Event('DTSTART;VALUE=DATE:20261224'#10 +
    'RRULE:FREQ=YEARLY;INTERVAL=1;BYMONTH=12;BYMONTHDAY=24;WKST=MO'#10 + 'SUMMARY:Christmas Eve'));
  Assert.AreEqual('yearly', lCalendar.Id);
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2025, 12, 24)));
  for lYear := 2026 to 2040 do
    Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(lYear, 12, 24)), IntToStr(lYear));
end;

procedure TTestHolidays.Ics_TimedEvent_Rejected;
begin
  CheckIcsError(Event('DTSTART:20261224T120000Z'), 3, 'timed event');
  CheckIcsError(Event('DTSTART;TZID="zone:offset":20261224'), 3, 'timed event');
  CheckIcsError(Event('DTSTART:20261224'#10'EXDATE:20271224T010000'), 4, 'timed event');
end;

procedure TTestHolidays.Ics_VTimeZone_Skipped;
const
  cZone = 'BEGIN:VCALENDAR'#10'BEGIN:VTIMEZONE'#10'TZID:Europe/Warsaw'#10 +
    'BEGIN:STANDARD'#10'DTSTART:19961027T030000'#10'END:STANDARD'#10'END:VTIMEZONE'#10 +
    'BEGIN:VEVENT'#10;
  cEnd = #10'END:VEVENT'#10'END:VCALENDAR';
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromIcs('zone', cZone + 'DTSTART;VALUE=DATE:20261224' + cEnd);
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 12, 24)));
  CheckIcsError(cZone + 'DTSTART;TZID=Europe/Warsaw:20261224T120000' + cEnd, 9, 'timed event');
end;

procedure TTestHolidays.Ics_MultiDayExclusiveEnd;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromIcs('span', Event('DTSTART:20261231'#10'DTEND;VALUE=DATE:20270103'));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 12, 31)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2027, 1, 2)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2027, 1, 3)));
end;

procedure TTestHolidays.Ics_ExdateSplitsYears;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lCalendar: IMaxCronHolidayCalendar;
  lError: string;
begin
  Assert.IsTrue(TMaxCronHolidays.TryParseIcs(Event('DTSTART:20261231'#10'DTEND:20270102'#10 +
    'RRULE:FREQ=YEARLY;COUNT=5'#10'EXDATE;VALUE=DATE:20281231,20281231'#10'EXDATE:20261231'), lRules, lError), lError);
  Assert.AreEqual<Integer>(2, Length(lRules));
  Assert.AreEqual(2027, lRules[0].FirstYear);
  Assert.AreEqual(2027, lRules[0].LastYear);
  Assert.AreEqual(2029, lRules[1].FirstYear);
  Assert.AreEqual(2030, lRules[1].LastYear);
  lCalendar := TMaxCronHolidays.FromRules('split', lRules);
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2027, 1, 1)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2028, 1, 1)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2029, 1, 1)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2030, 1, 1)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2031, 12, 31)));
end;

procedure TTestHolidays.Ics_ExdateNonMatchingIgnored;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromIcs('yearly', Event('DTSTART:20261231'#10'DTEND:20270102'#10 +
    'RRULE:FREQ=YEARLY'#10'EXDATE:20251231,20270101'));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 12, 31)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2027, 1, 1)));
  lCalendar := TMaxCronHolidays.FromIcs('once', Event('DTSTART:20261231'#10'EXDATE:20261231'));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2026, 12, 31)));
end;

procedure TTestHolidays.Ics_CountAndUntil;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromIcs('count', Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY;COUNT=2'));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2027, 12, 24)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2028, 12, 24)));
  lCalendar := TMaxCronHolidays.FromIcs('until', Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY;UNTIL=20281223T123456Z'));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2027, 12, 24)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2028, 12, 24)));
  lCalendar := TMaxCronHolidays.FromIcs('inclusive', Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY;UNTIL=20261224'));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 12, 24)));
  CheckIcsError(Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY;COUNT=1;UNTIL=20261224'), 4, 'COUNT');
end;

procedure TTestHolidays.Ics_CountFeb29;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromIcs('leap', Event('DTSTART:20960229'#10'RRULE:FREQ=YEARLY;COUNT=2'));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2096, 2, 29)));
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2104, 2, 29)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2108, 2, 29)));
end;

procedure TTestHolidays.Ics_CancelledSkipped;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError: string;
begin
  Assert.IsTrue(TMaxCronHolidays.TryParseIcs(Event('DTSTART:20261224T120000Z'#10'STATUS:cancelled'), lRules, lError), lError);
  Assert.AreEqual<Integer>(0, Length(lRules));
end;

procedure TTestHolidays.Ics_AlarmAndTodoIgnored;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromIcs('components', 'BEGIN:VCALENDAR'#10 +
    'BEGIN:VTODO'#10'DTSTART:20261223T120000Z'#10'END:VTODO'#10 +
    'BEGIN:VEVENT'#10'DTSTART:20261224'#10'BEGIN:VALARM'#10'DURATION:PT15M'#10 +
    'END:VALARM'#10'END:VEVENT'#10'END:VCALENDAR');
  Assert.IsTrue(lCalendar.IsHoliday(EncodeDate(2026, 12, 24)));
  Assert.IsFalse(lCalendar.IsHoliday(EncodeDate(2026, 12, 23)));
end;

procedure TTestHolidays.Ics_UnfoldingCrlfLfTab;
var
  lCalendar: IMaxCronHolidayCalendar;
  lDays: TArray<TMaxCronHoliday>;
  lDate: TDateTime;
begin
  lCalendar := TMaxCronHolidays.FromIcs('folded', 'begin:vcalendar'#13#10#13#10'BEGIN:VEVENT'#13 +
    'dtstart;value=date:202612'#10#9'24'#10'SUMMARY:Day'#13#10'  off'#10'END:VEVENT'#13'END:VCALENDAR');
  lDate := EncodeDate(2026, 12, 24);
  lDays := lCalendar.GetHolidays(lDate, lDate);
  Assert.AreEqual<Integer>(1, Length(lDays));
  Assert.AreEqual('Day off', lDays[0].Name);
end;

procedure TTestHolidays.Ics_SummaryEscapes;
var
  lCalendar: IMaxCronHolidayCalendar;
  lDays: TArray<TMaxCronHoliday>;
  lDate: TDateTime;
begin
  lCalendar := TMaxCronHolidays.FromIcs('escape', Event('DTSTART:20261224'#10 +
    'SUMMARY;ALTREP="https://x:81/a;b":A\\B\;C\,D\nE\NF'));
  lDate := EncodeDate(2026, 12, 24);
  lDays := lCalendar.GetHolidays(lDate, lDate);
  Assert.AreEqual<Integer>(1, Length(lDays));
  Assert.AreEqual('A\B;C,D'#10'E'#10'F', lDays[0].Name);
end;

procedure TTestHolidays.Ics_UnsupportedRRuleParts_Rejected;
begin
  CheckIcsError(Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY;BYDAY=MO'), 4, 'BYDAY');
  CheckIcsError(Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY;INTERVAL=2'), 4, 'INTERVAL');
  CheckIcsError(Event('DTSTART:20261224'#10'RRULE:FREQ=MONTHLY'), 4, 'FREQ');
  CheckIcsError(Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY;BYMONTH=11'), 4, 'BYMONTH');
  CheckIcsError(Event('DTSTART:20261224'#10'RRULE:FREQ=YEARLY'#10'RRULE:FREQ=YEARLY'), 5, 'RRULE');
end;

procedure TTestHolidays.Ics_Duration_RDate_RecurrenceId_Rejected;
begin
  CheckIcsError(Event('DTSTART:20261224'#10'DURATION:P1D'), 4, 'DURATION');
  CheckIcsError(Event('DTSTART:20261224'#10'RDATE:20261225'), 4, 'RDATE');
  CheckIcsError(Event('DTSTART:20261224'#10'RECURRENCE-ID:20261225'), 4, 'RECURRENCE-ID');
end;

procedure TTestHolidays.Ics_DtEndNotAfterStart_Rejected;
begin
  CheckIcsError(Event('DTSTART:20261224'#10'DTEND:20261224'), 4, 'DTEND');
  CheckIcsError(Event('DTSTART:20261224'#10'DTEND:20261223'), 4, 'DTEND');
end;

procedure TTestHolidays.Ics_SpanOver366_Rejected;
begin
  CheckIcsError(Event('DTSTART:20260101'#10'DTEND:20270103'), 4, '366');
end;

procedure TTestHolidays.Ics_Structure_Rejected;
begin
  CheckIcsError('BEGIN:VCALENDAR'#10'BEGIN:VEVENT'#10'DTSTART:20261224'#10'END:VEVENT', 4, 'missing');
  CheckIcsError('BEGIN:VCALENDAR'#10'BEGIN:VEVENT'#10'END:VCALENDAR', 3, 'mismatched');
  CheckIcsError('BEGIN:VCALENDAR'#10'END:VCALENDAR'#10'X-TRAILING:no', 3, 'after');
  CheckIcsError('BEGIN:VEVENT'#10'END:VEVENT', 1, 'VCALENDAR');
  CheckIcsError(Event('SUMMARY:Missing'), 4, 'DTSTART');
  CheckIcsError(Event('DTSTART:20260230'), 3, 'DTSTART');
  CheckIcsError(Event('DTSTART:20261224'#10'DTSTART:20261225'), 4, 'DTSTART');
  CheckIcsError('BEGIN:VCALENDAR'#10'CALSCALE:JULIAN'#10'END:VCALENDAR', 2, 'CALSCALE');
  CheckIcsError('BEGIN:VCALENDAR'#10'BEGIN:VEVENT'#10'DTSTART:20261224'#10'END:VEVENT'#10 +
    'BEGIN:VEVENT'#10'DTSTART:20260230'#10'END:VEVENT'#10'END:VCALENDAR', 6, 'DTSTART');
end;

procedure TTestHolidays.Ics_MalformedContentLines_Rejected;
const
  cMalformedSuffixes: array[0..7] of string = (' :', ' ;X-PARAM=x:', ';:', ';X-PARAM:',
    ';X-PARAM="unterminated:', ';X-PARAM="value"trailing:', ';X-PARAM=x;:', ';X-PARAM =x:');
var
  lSuffix: string;
  lError: string;
  lRules: TArray<TMaxCronHolidayRule>;
begin
  CheckIcsError(Event('DTSTART:20260202'#10'DTEND :20260204'), 4, 'invalid content line');
  CheckIcsError(Event('DTSTART;:20260202'), 3, 'invalid content line');
  CheckIcsError('BEGIN;:VCALENDAR'#10'END:VCALENDAR', 1, 'invalid content line');
  CheckIcsError(Event('DTSTART:20260202'#10':empty name'), 4, 'invalid content line');
  for lSuffix in cMalformedSuffixes do
    CheckIcsError(Event('DTSTART:20260202'#10'X-UNKNOWN' + lSuffix + 'ignored'), 4, 'invalid content line');

  CheckIcsError('BEGIN:VCALENDAR'#10'BEGIN:VEVENT'#10'DTSTART:20260202'#10'END:VEVENT'#10 +
    'X-UNKNOWN;X-PARAM:'#10'END:VCALENDAR', 5, 'invalid content line');

  Assert.IsTrue(TMaxCronHolidays.TryParseIcs(Event(
    'DTSTART;X-PARAM="a:b;c","d,e",other;VALUE=DATE:20260202'#10 +
    'X-UNKNOWN;X-PARAM=:ignored'), lRules, lError), lError);
  Assert.AreEqual<Integer>(1, Length(lRules));
end;

procedure TTestHolidays.Ics_OverlappingLongNames_Shared;
var
  lFirstName, lSecondName, lExpected: string;

  function Calendar(const aRecurrenceEnd: string): IMaxCronHolidayCalendar;
  begin
    Result := TMaxCronHolidays.FromIcs('long names', 'BEGIN:VCALENDAR'#10'VERSION:2.0'#10 +
      'BEGIN:VEVENT'#10'DTSTART:20000101'#10'DTEND:20010101'#10'RRULE:FREQ=YEARLY' + aRecurrenceEnd +
      #10'SUMMARY:' + lFirstName + #10'END:VEVENT'#10 +
      'BEGIN:VEVENT'#10'DTSTART:20000101'#10'DTEND:20010101'#10'RRULE:FREQ=YEARLY' + aRecurrenceEnd +
      #10'SUMMARY:' + lSecondName + #10'END:VEVENT'#10'END:VCALENDAR');
  end;

  procedure CheckNames(const aCalendar: IMaxCronHolidayCalendar);
  var
    lDays: TArray<TMaxCronHoliday>;
  begin
    lDays := aCalendar.GetHolidays(EncodeDate(2000, 1, 1), EncodeDate(2000, 12, 31));
    Assert.AreEqual<Integer>(366, Length(lDays));
    Assert.IsTrue(lDays[0].Name = lExpected, 'Both labels must be present in rule order');
    Assert.IsTrue(Pointer(lDays[0].Name) = Pointer(lDays[365].Name),
      'Identical 120002-character names must share storage across dates');
  end;

var
  lCalendar: IMaxCronHolidayCalendar;
  lFirst, lLater: TArray<TMaxCronHoliday>;
begin
  lFirstName := StringOfChar('x', 60000);
  lSecondName := StringOfChar('y', 60000);
  lExpected := lFirstName + '; ' + lSecondName;
  CheckNames(Calendar(';COUNT=1'));
  lCalendar := Calendar('');
  CheckNames(lCalendar);
  lFirst := lCalendar.GetHolidays(EncodeDate(2000, 7, 1), EncodeDate(2000, 7, 1));
  lLater := lCalendar.GetHolidays(EncodeDate(2999, 7, 1), EncodeDate(2999, 7, 1));
  Assert.AreEqual<Integer>(1, Length(lLater));
  Assert.IsTrue(Pointer(lFirst[0].Name) = Pointer(lLater[0].Name),
    'Repeated merged labels must share storage across nonconsecutive dates');
end;

procedure TTestHolidays.Rules_AggregateNameStorage_TooLarge;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lDate: TDateTime;
  lYear, lMonth, lDay: Word;
  i: Integer;
begin
  SetLength(lRules, 71);
  lRules[0] := TMaxCronHolidayRule.OneOff(2000, 1, 1, StringOfChar('x', 60000)).WithDays(70);
  lDate := EncodeDate(2000, 1, 1);
  for i := 1 to High(lRules) do
  begin
    DecodeDate(lDate + i - 1, lYear, lMonth, lDay);
    lRules[i] := TMaxCronHolidayRule.OneOff(lYear, lMonth, lDay, IntToStr(i));
  end;

  try
    TMaxCronHolidays.FromRules('too many name characters', lRules);
    Assert.Fail('Expected the 4194304-character name storage limit');
  except
    on E: EMaxCronHolidayError do
    begin
      Assert.IsTrue(Pos('name storage', E.Message) > 0, E.Message);
      Assert.IsTrue(Pos('4194304', E.Message) > 0, E.Message);
    end;
  end;
end;

procedure TTestHolidays.Ics_Limits_Rejected;
var
  lBuilder: TStringBuilder;
  i: Integer;
begin
  CheckIcsError(Event('DTSTART:20261224'#10'SUMMARY:' + StringOfChar('x', cMaxCronIcsMaxLineChars)), 4,
    IntToStr(cMaxCronIcsMaxLineChars));
  CheckIcsError(Event('DTSTART:20261224'#10'SUMMARY:x'#10' ' + StringOfChar('x', cMaxCronIcsMaxLineChars)), 4,
    IntToStr(cMaxCronIcsMaxLineChars));
  CheckIcsError(StringOfChar('x', cMaxCronIcsMaxChars + 1), 1, IntToStr(cMaxCronIcsMaxChars));

  lBuilder := TStringBuilder.Create;
  try
    lBuilder.Append('BEGIN:VCALENDAR'#10);
    for i := 1 to cMaxCronIcsMaxEvents do
      lBuilder.Append('BEGIN:VEVENT'#10'DTSTART:20261224'#10'END:VEVENT'#10);
    lBuilder.Append('BEGIN:VEVENT'#10'DTSTART:20261224'#10'END:VEVENT'#10'END:VCALENDAR');
    CheckIcsError(lBuilder.ToString, 2 + 3 * cMaxCronIcsMaxEvents, IntToStr(cMaxCronIcsMaxEvents));

    lBuilder.Clear;
    lBuilder.Append('BEGIN:VCALENDAR'#10);
    for i := 1 to cMaxCronIcsMaxDepth do
      lBuilder.Append('BEGIN:X-COMPONENT'#10);
    CheckIcsError(lBuilder.ToString, cMaxCronIcsMaxDepth + 1, IntToStr(cMaxCronIcsMaxDepth));

    lBuilder.Clear;
    lBuilder.Append('BEGIN:VCALENDAR'#10);
    // Three disjoint runs per event, even though all events happen on the same dates.
    for i := 1 to cMaxCronIcsMaxRules div 3 + 1 do
      lBuilder.Append('BEGIN:VEVENT'#10'DTSTART:20261224'#10'RRULE:FREQ=YEARLY'#10 +
        'EXDATE:20271224,20291224'#10'END:VEVENT'#10);
    lBuilder.Append('END:VCALENDAR');
    CheckIcsError(lBuilder.ToString, 6 + 5 * (cMaxCronIcsMaxRules div 3), IntToStr(cMaxCronIcsMaxRules));
  finally
    lBuilder.Free;
  end;
end;

procedure TTestHolidays.Ics_Empty_Ok;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError: string;
begin
  lRules := [TMaxCronHolidayRule.Fixed(1, 1, 'old')];
  lError := 'old';
  Assert.IsTrue(TMaxCronHolidays.TryParseIcs(#10'BEGIN:VCALENDAR'#10'END:VCALENDAR'#10, lRules, lError), lError);
  Assert.AreEqual<Integer>(0, Length(lRules));
  Assert.AreEqual('', lError);
end;

procedure TTestHolidays.IcsFile_BomUtf8Names;
var
  lCalendar: IMaxCronHolidayCalendar;
  lDays: TArray<TMaxCronHoliday>;
  lDate: TDateTime;
begin
  lCalendar := TMaxCronHolidays.FromIcsFile('bom', FixtureFile('ics/yearly-bom-crlf.ics'));
  lDate := EncodeDate(2040, 12, 24);
  lDays := lCalendar.GetHolidays(lDate, lDate);
  Assert.AreEqual<Integer>(1, Length(lDays));
  Assert.AreEqual(#$015A'wi'#$0119'to narodowe', lDays[0].Name);
end;

procedure TTestHolidays.IcsFile_UnicodePath;
var
  lFile, lError: string;
  lHandle: THandle;
  lData: TBytes;
  lRules: TArray<TMaxCronHolidayRule>;
begin
  lFile := ChangeFileExt(TempFile, #$D83C#$DF32'.ics');
  lData := TEncoding.UTF8.GetBytes(Event('DTSTART:20260202'#10'SUMMARY:Unicode path'));
  lHandle := FileCreate(lFile);
  Assert.IsTrue(lHandle <> THandle(-1), 'Could not create the Unicode test file');
  try
    try
      Assert.AreEqual<Integer>(Length(lData), FileWrite(lHandle, lData[0], Length(lData)));
    finally
      FileClose(lHandle);
    end;
    Assert.IsTrue(TMaxCronHolidays.TryParseIcsFile(lFile, lRules, lError), lError);
    Assert.AreEqual<Integer>(1, Length(lRules));
    Assert.AreEqual('Unicode path', lRules[0].Name);
  finally
    Assert.IsTrue({$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lFile), lFile);
  end;
end;

procedure TTestHolidays.IcsFile_InvalidUtf8_Rejected;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError: string;
begin
  Assert.IsFalse(TMaxCronHolidays.TryParseIcsFile(FixtureFile('ics/invalid-utf8.ics'), lRules, lError));
  Assert.AreEqual<Integer>(0, Length(lRules));
  Assert.IsTrue(Pos('UTF-8', lError) > 0, lError);
end;

procedure TTestHolidays.IcsFile_Missing_TryFalse;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError, lFile: string;
begin
  lFile := TempFile;
  Assert.IsFalse(TMaxCronHolidays.TryParseIcsFile(lFile, lRules, lError));
  Assert.AreEqual<Integer>(0, Length(lRules));
  Assert.IsTrue(Pos('cannot read ' + lFile, lError) = 1, lError);
end;

procedure TTestHolidays.IcsFile_TooLarge_Rejected;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lStream: TFileStream;
  lError, lFile: string;
begin
  lFile := TempFile;
  lStream := TFileStream.Create(lFile, fmCreate);
  try
    try
      lStream.Size := cMaxCronIcsMaxChars + 1;
    finally
      lStream.Free;
    end;
    Assert.IsFalse(TMaxCronHolidays.TryParseIcsFile(lFile, lRules, lError));
    Assert.AreEqual<Integer>(0, Length(lRules));
    Assert.IsTrue(Pos(IntToStr(cMaxCronIcsMaxChars), lError) > 0, lError);
  finally
    Assert.IsTrue({$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lFile), lFile);
  end;
end;

procedure TTestHolidays.IcsFile_Timed_Rejected;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError: string;
begin
  Assert.IsFalse(TMaxCronHolidays.TryParseIcsFile(FixtureFile('ics/timed.ics'), lRules, lError));
  Assert.AreEqual<Integer>(0, Length(lRules));
  Assert.IsTrue(Pos('ICS line 4: ', lError) = 1, lError);
  Assert.IsTrue(Pos('timed event', lError) > 0, lError);
end;

procedure TTestHolidays.Calendar_ConcurrentReads;
var
  lCalendar: IMaxCronHolidayCalendar;
  lReaders: array[0..3] of THolidayReader;
  lExpected: TArray<Boolean>;
  lFirst: Integer;
  i, j: Integer;
begin
  lCalendar := TMaxCronHolidays.Profile('PL');
  lFirst := Trunc(EncodeDate(1995, 1, 1));
  SetLength(lExpected, 20000);
  for i := 0 to High(lExpected) do
    lExpected[i] := lCalendar.IsHoliday(lFirst + i);
  Assert.IsTrue(lExpected[0], 'January 1 must be present in the baseline');
  Assert.IsFalse(lExpected[1], 'January 2 must be absent from the baseline');

  for i := Low(lReaders) to High(lReaders) do
    lReaders[i] := nil;
  try
    for i := Low(lReaders) to High(lReaders) do
    begin
      lReaders[i] := THolidayReader.Create(lCalendar, lFirst, Length(lExpected));
      lReaders[i].Start;
    end;
    for i := Low(lReaders) to High(lReaders) do
    begin
      lReaders[i].WaitFor;
      Assert.IsTrue(lReaders[i].FatalException = nil, 'Worker raised during holiday lookup');
      for j := 0 to High(lExpected) do
        if lReaders[i].Values[j] <> lExpected[j] then
          Assert.Fail(Format('Reader %d differs at day %d', [i, lFirst + j]));
    end;
  finally
    for i := Low(lReaders) to High(lReaders) do
      lReaders[i].Free;
  end;
end;

end.
