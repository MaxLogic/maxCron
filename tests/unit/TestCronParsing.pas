unit TestCronParsing;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  SysUtils,
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.Text, maxCron.Plan
  {$ELSE}
  System.SysUtils,
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.Text, maxCron.Plan
  {$ENDIF};

type
  [TestFixture]
  TTestCronParsing = class
  private
    procedure AssertParses(const aExpr: string);
    procedure AssertRaisesOnParse(const aExpr: string);
    procedure AssertParsesDialect(const aExpr: string; const aDialect: TmaxCronDialect);
    procedure AssertRaisesOnParseDialect(const aExpr: string; const aDialect: TmaxCronDialect);
    procedure AssertDescription(const aExpr, aExpected: string);
  public
    [TestCase('minute-standard', '0,0')]
    [TestCase('minute-maxcron', '0,1')]
    [TestCase('minute-quartz', '0,2')]
    [TestCase('hour-standard', '1,0')]
    [TestCase('hour-maxcron', '1,1')]
    [TestCase('hour-quartz', '1,2')]
    [TestCase('dom-standard', '2,0')]
    [TestCase('dom-maxcron', '2,1')]
    [TestCase('dom-quartz', '2,2')]
    [TestCase('month-standard', '3,0')]
    [TestCase('month-maxcron', '3,1')]
    [TestCase('month-quartz', '3,2')]
    [TestCase('dow-standard', '4,0')]
    [TestCase('dow-maxcron', '4,1')]
    [TestCase('dow-quartz', '4,2')]
    [TestCase('year-standard', '5,0')]
    [TestCase('year-maxcron', '5,1')]
    [TestCase('year-quartz', '5,2')]
    [TestCase('second-standard', '6,0')]
    [TestCase('second-maxcron', '6,1')]
    [TestCase('second-quartz', '6,2')]
    procedure Parse_LargeSteps_AllFieldPaths(const aField, aDialect: Integer);
    [Test]
    procedure Parse_AbridgedDefaults_SecondsAndLimit;

    [Test]
    procedure Parse_WithMonthAndDayNames;

    [Test]
    procedure Parse_InvalidTokens_Raise;

    [Test]
    procedure Parse_FieldCounts_5To8;

    [Test]
    procedure Parse_MixedTokenForms;

    [Test]
    procedure Parse_ExecutionLimit_Range;

    [Test]
    procedure Parse_Macros;

    [Test]
    procedure Parse_CommentsAndWhitespace;

    [Test]
    procedure Parse_QuartzModifiers;

    [Test]
    procedure Parse_RebootMacro_SetsExecutionLimit;

    [Test]
    procedure Parse_RebootMacro_DialectRestrictions;

    [Test]
    procedure Parse_Macros_QuartzSecondsFirst;

    [Test]
    procedure Parse_Dialect_Standard_Exact5;

    [Test]
    procedure Parse_Dialect_QuartzSecondsFirst_FieldOrder;

    [Test]
    procedure Parse_QuartzSecondsFirst_HashDowRange_OneBased;

    [Test]
    procedure Describe_BasicPatterns;

    [Test]
    procedure Plan_Text_RespectsDialect;
    [Test] procedure Parse_WrappedRanges_Expansion;
    [Test] procedure Parse_DowFullCycleRows;
    [Test] procedure Parse_InvalidIntegerGrammar_UsesParseException;
    [Test] procedure Parse_NumbersRequireDecimalDigits;
    [Test] procedure Parse_PaddedExecutionLimit;
    [Test] procedure Parse_NamesRequireValueAtoms;
    [Test] procedure Parse_MalformedNumberDiagnostics;
    [Test] procedure Parse_MonthEndOffsetLists_ErrorPrecedence;
    [Test] procedure Parse_MonthEndOffsets_LaterFieldDiagnostics;
    [Test] procedure Parse_MonthEndOffsets;
    [Test] procedure Describe_SyntaxAdditions;
    [Test] procedure Union_WhitespaceAndComment;
    [Test] procedure Union_EmptyOrMalformedSegment_ExistingMessages;
    [Test] procedure Union_ExecutionLimitRules;
    [Test] procedure Union_RebootRejected;
    [Test] procedure Union_IntervalRejected;
    [Test] procedure ExceptPlan_RejectionsAndAtomicity;
    [Test] procedure ExceptPlan_SegmentLimit;
    [Test] procedure Union_HashSeedSharedWithExcept;
    [Test] procedure Union_DialectChangeReparsesBoth;
  end;

implementation


procedure TTestCronParsing.Union_WhitespaceAndComment;
var
  lSegments: TArray<string>;
  lPlan: TCronSchedulePlan;
begin
  lSegments := maxCron.Plan.SplitCronPlanUnion(' 0 9 * * MON#2 |'#9'@daily # | ignored');
  Assert.AreEqual(2, Integer(Length(lSegments)));
  Assert.AreEqual('0 9 * * MON#2', lSegments[0]);
  Assert.AreEqual('@daily', lSegments[1]);
  lSegments := maxCron.Plan.SplitCronPlanUnion('|0 9 * * *||');
  Assert.AreEqual(4, Integer(Length(lSegments)));
  Assert.AreEqual('', lSegments[0]);
  Assert.AreEqual('', lSegments[2]);
  Assert.AreEqual('', lSegments[3]);
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *|@daily # | @reboot');
    Assert.AreEqual('Any of: Every day at 09:00; Every day at 00:00', lPlan.Describe);
    Assert.AreEqual('9', lPlan.Hour.Data);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Union_EmptyOrMalformedSegment_ExistingMessages;
const
  cValid: array[TMaxCronDialect] of string = ('0 9 * * *', '0 9 * * *', '0 0 9 * * ?');
  cInvalid: array[TMaxCronDialect] of string = ('60 9 * * *', '60 9 * * *', '60 0 9 * * ?');
var
  lPlan: TCronSchedulePlan;
  lDialect: TMaxCronDialect;
  lGood, lBad: string;

  function ParseError(const aText: string): string;
  begin
    Result := '';
    try
      lPlan.Parse(aText);
    except
      on E: Exception do
      begin
        Assert.IsTrue(E.ClassType = Exception, aText);
        Result := E.Message;
      end;
    end;
    Assert.IsTrue(Result <> '', 'Expected a parse error for "' + aText + '"');
  end;

begin
  for lDialect := Low(TMaxCronDialect) to High(TMaxCronDialect) do
  begin
    lPlan := TCronSchedulePlan.Create;
    try
      lPlan.Dialect := lDialect;
      lGood := cValid[lDialect];
      lBad := cInvalid[lDialect];
      Assert.AreEqual(ParseError(''), ParseError(lGood + '|'));
      Assert.AreEqual(ParseError(''), ParseError('|' + lGood));
      Assert.AreEqual(ParseError(''), ParseError(lGood + '||' + lGood));
      Assert.AreEqual(ParseError(lBad), ParseError(lGood + '|' + lBad));
      Assert.AreEqual(ParseError(lBad), ParseError(lBad + '|' + lGood));
    finally
      lPlan.Free;
    end;
  end;
end;

procedure TTestCronParsing.Union_ExecutionLimitRules;
var
  lPlan: TCronSchedulePlan;
  lMessage: string;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lMessage := '';
    try
      lPlan.Parse('0 9 * * * * 0 5 | 0 10 * * * * 0 6');
    except
      on E: Exception do
        lMessage := E.Message;
    end;
    Assert.AreEqual('Cron plan segments have different execution limits', lMessage);
    lPlan.Parse('0 9 * * * * 0 5 | 0 10 * * *');
    Assert.AreEqual<LongWord>(5, lPlan.ExecutionLimit);
    lPlan.Parse('0 10 * * * | 0 9 * * * * 0 5 | 0 11 * * * * 0 5');
    Assert.AreEqual<LongWord>(5, lPlan.ExecutionLimit);
    lPlan.Parse('0 10 * * *');
    Assert.AreEqual<LongWord>(0, lPlan.ExecutionLimit);
    Assert.AreEqual('Every day at 10:00', lPlan.Describe);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Union_RebootRejected;
var
  lPlan: TCronSchedulePlan;

  procedure Check(const aText: string);
  var
    lMessage: string;
  begin
    lMessage := '';
    try
      lPlan.Parse(aText);
    except
      on E: Exception do
        lMessage := E.Message;
    end;
    Assert.AreEqual('@reboot cannot be combined with other cron plans', lMessage, aText);
  end;

begin
  lPlan := TCronSchedulePlan.Create;
  try
    Check('@ReBoot | @daily');
    Check('@daily | @REBOOT');
    lPlan.Parse('@reboot');
    Assert.AreEqual<LongWord>(1, lPlan.ExecutionLimit);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Union_IntervalRejected;
  procedure Check(const aText: string);
  var
    lPlan: maxCron.Plan.TCronIntervalPlan;
    lError: string;
  begin
    Assert.IsTrue(maxCron.Plan.IsCronIntervalPlan(aText), aText);
    Assert.IsFalse(maxCron.Plan.TryParseCronIntervalPlan(aText, lPlan, lError), aText);
    Assert.AreEqual('Invalid interval plan', lError, aText);
  end;
begin
  Check('@every 1h|@daily');
  Check('@daily | @every 1h');
end;

procedure TTestCronParsing.ExceptPlan_RejectionsAndAtomicity;
var
  lPlan: TCronSchedulePlan;

  procedure Check(const aText, aExpected: string);
  var
    lMessage: string;
  begin
    lMessage := '';
    try
      lPlan.ExceptPlan := aText;
    except
      on E: Exception do
        lMessage := E.Message;
    end;
    Assert.AreEqual(aExpected, lMessage, aText);
    Assert.AreEqual('0 9 1 * *', lPlan.ExceptPlan, aText);
  end;

begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *');
    lPlan.ExceptPlan := '0 9 1 * *';
    Check('0 9 * * * | 0 9 * * * * 0 2', 'ExceptPlan cannot have an execution limit');
    Check('@reboot', '@reboot cannot be combined with other cron plans');
    Check('0 9 * * * | @reboot', '@reboot cannot be combined with other cron plans');
    Check('0 9 * * * | ', 'Cron plan must have at least 5 fields');
    Check('60 9 * * *', 'Cron value out of range');
    Assert.AreEqual('Every day at 09:00. Except: Every month on day 1 at 09:00', lPlan.Describe);
    lPlan.Clear;
    Assert.AreEqual('0 9 1 * *', lPlan.ExceptPlan);
    lPlan.Parse('0 9 * * *');
    Assert.AreEqual('Every day at 09:00. Except: Every month on day 1 at 09:00', lPlan.Describe);
    lPlan.ExceptPlan := '  '#9;
    Assert.AreEqual('Every day at 09:00', lPlan.Describe);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.ExceptPlan_SegmentLimit;
const
  cMessage = 'A cron plan with ExceptPlan can have at most 12 segments in total';
  cIncluded = '* * * * 0-2 * * | * * * * 2-4 * * | * * * * 4-6 * * | * * * * 6,0 * *';
  cEven = '* * * * * * */2';
  cOdd = '* * * * * * 1-59/2';
var
  lPlan: TCronSchedulePlan;
  lAccepted, lMany, lUnique, lSplit, lOldPlan: string;
  lBase: TDateTime;
  i: Integer;

  procedure AddSegment(var aText: string; const aSegment: string);
  begin
    if aText <> '' then
      aText := aText + ' | ';
    aText := aText + aSegment;
  end;

  function BitRanges(const aLow, aHigh, aBit: Integer): string;
  var
    lWidth, lStart, lEnd: Integer;
  begin
    Result := '';
    lWidth := 1 shl aBit;
    lStart := aLow + lWidth;
    while lStart <= aHigh do
    begin
      lEnd := lStart + lWidth - 1;
      if lEnd > aHigh then
        lEnd := aHigh;
      if Result <> '' then
        Result := Result + ',';
      Result := Result + IntToStr(lStart);
      if lEnd > lStart then
        Result := Result + '-' + IntToStr(lEnd);
      Inc(lStart, 2 * lWidth);
    end;
  end;

  procedure AddReviewBranch(const aCalendar: string; const aIndex: Integer);
  begin
    AddSegment(lUnique, '* * ' + aCalendar + ' 0-10');
    AddSegment(lSplit, '* * ' + aCalendar + ' ' + IntToStr(aIndex + 3));
  end;

  procedure CheckNext(const aExpected: TDateTime);
  var
    lNext: TDateTime;
  begin
    Assert.IsTrue(lPlan.FindNextScheduleDate(lBase, lNext));
    Assert.AreEqual(CronDateTimeToMs(aExpected), CronDateTimeToMs(lNext));
  end;

  procedure Reject(const aText, aCase: string; const aParse: Boolean;
    const aNext: TDateTime);
  var
    lExcept, lPlanDescription, lMessage: string;
  begin
    lExcept := lPlan.ExceptPlan;
    lPlanDescription := lPlan.Describe;
    lMessage := '';
    try
      if aParse then
        lPlan.Parse(aText)
      else
        lPlan.ExceptPlan := aText;
    except
      on E: Exception do
        lMessage := E.Message;
    end;
    Assert.AreEqual(cMessage, lMessage, aCase);
    Assert.AreEqual(lExcept, lPlan.ExceptPlan, aCase);
    Assert.AreEqual(lPlanDescription, lPlan.Describe, aCase);
    CheckNext(aNext);
  end;

begin
  lBase := EncodeDate(2028, 2, 1);
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *');
    lAccepted := '';
    for i := 1 to 11 do
      AddSegment(lAccepted, Format('0 9 %d * *', [i]));
    lPlan.ExceptPlan := lAccepted;
    Assert.AreEqual(lAccepted, lPlan.ExceptPlan);
    CheckNext(lBase + 11 + EncodeTime(9, 0, 0, 0));
    Reject(lAccepted + ' | 0 9 12 * *', '1 + 12 segments', False,
      lBase + 11 + EncodeTime(9, 0, 0, 0));
    Reject('a | b', 'Parse checks the limit before parsing any segment', True,
      lBase + 11 + EncodeTime(9, 0, 0, 0));
    // Changing dialect reparses the retained plan text.
    lOldPlan := lPlan.Describe;
    lPlan.Dialect := cdStandard;
    Assert.AreEqual(lOldPlan, lPlan.Describe);
    CheckNext(lBase + 11 + EncodeTime(9, 0, 0, 0));

    lPlan.ExceptPlan := '';
    lPlan.Dialect := cdMaxCron;
    lPlan.Parse('* * * * * * *');
    for i := 0 to 4 do
      AddReviewBranch(BitRanges(1, 31, i) + ' * * *', i);
    for i := 0 to 3 do
      AddReviewBranch('* ' + BitRanges(1, 12, i) + ' * *', i + 5);
    for i := 0 to 10 do
      AddReviewBranch('* * * ' + BitRanges(1900, 3000, i), i + 9);
    AddSegment(lUnique, cEven);
    AddSegment(lUnique, cOdd);
    AddSegment(lSplit, '* * 1-15 * * * */2');
    AddSegment(lSplit, '* * 1-15 * * * 1-59/2');
    AddSegment(lSplit, '* * 16-31 * * * */2');
    AddSegment(lSplit, '* * 16-31 * * * 1-59/2');
    Reject(lUnique, '22 exclusions', False, lBase + EncodeTime(0, 0, 1, 0));
    Reject(lSplit, '24 exclusions', False, lBase + EncodeTime(0, 0, 1, 0));

    lPlan.Parse(cIncluded);
    lMany := '* 0-11 * * * * * | * 12-23 * * * * *';
    for i := 1 to 31 do
      AddSegment(lMany, Format('* * %d * * * *', [i]));
    for i := 1 to 12 do
      AddSegment(lMany, Format('* * * %d * * *', [i]));
    Reject(lMany, '4 + 45 segments', False, lBase + EncodeTime(0, 0, 1, 0));

    lMany := '';
    for i := 0 to 12 do
      AddSegment(lMany, Format('%d 9 * * *', [i]));
    lPlan.Parse(lMany);
    CheckNext(lBase + EncodeTime(9, 0, 0, 0));
    Reject('0 9 * * *', '13 included segments and an exclusion', False,
      lBase + EncodeTime(9, 0, 0, 0));
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Union_HashSeedSharedWithExcept;
var
  lPlan: TCronSchedulePlan;
  lBase, lNext: TDateTime;
  h, m, s, ms: Word;
  lDates: TDates;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lBase := EncodeDate(2028, 2, 29);
    lPlan.HashSeed := 'initial-seed';
    lPlan.ExceptPlan := 'H 9 * * *';
    lPlan.HashSeed := 'plan-union-seed';
    lPlan.Parse('H 8 * * * | H 9 * * * | H 9 * * *');
    Assert.AreEqual(1, lPlan.GetOccurrencesBetween(lBase, lBase + 1, lDates));
    Assert.IsTrue(lPlan.FindNextScheduleDate(lBase, lNext));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(lDates[0]), maxCron.Plan.CronDateTimeToMs(lNext));
    DecodeTime(lNext, h, m, s, ms);
    Assert.AreEqual(8, Integer(h));
    lPlan.ExceptPlan := '';
    Assert.AreEqual(2, lPlan.GetOccurrencesBetween(lBase, lBase + 1, lDates));
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Union_DialectChangeReparsesBoth;
var
  lPlan: TCronSchedulePlan;
  lBase, lNext: TDateTime;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lBase := EncodeDate(2028, 2, 29);
    lPlan.ExceptPlan := '1 0 * * * *';
    lPlan.Dialect := cdQuartzSecondsFirst;
    lPlan.Parse('0 5 * * * * | 1,2 0 * * * *');
    Assert.IsTrue(lPlan.FindNextScheduleDate(lBase, lNext));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(lBase + EncodeTime(0, 0, 2, 0)),
      maxCron.Plan.CronDateTimeToMs(lNext));
    lPlan.Dialect := cdMaxCron;
    Assert.IsTrue(lPlan.FindNextScheduleDate(lBase, lNext));
    Assert.AreEqual(maxCron.Plan.CronDateTimeToMs(lBase + EncodeTime(0, 2, 0, 0)),
      maxCron.Plan.CronDateTimeToMs(lNext));
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Parse_LargeSteps_AllFieldPaths(const aField, aDialect: Integer);
const
  cLows: array[TPartKind] of Integer = (0, 0, 1, 1, 0, 1900, 0);
  cHighs: array[TPartKind] of Integer = (59, 23, 31, 12, 6, 3000, 59);
  cSteps: array[0..2] of Integer = (MaxInt, MaxInt - 1, MaxInt - 3000);
var
  lPlan: TCronSchedulePlan;
  lPart: TCronPart;
  lKind: TPartKind;
  lLow, lHigh, lStart, lStep, lForm, lExpected, lBase, v: Integer;
  lToken: string;
  lSelected: Boolean;
begin
  lKind := TPartKind(aField);
  lLow := cLows[lKind];
  lHigh := cHighs[lKind];
  lBase := 0;
  if (lKind = ckDayOfTheWeek) and (TmaxCronDialect(aDialect) = cdQuartzSecondsFirst) then
  begin
    lBase := 1;
    Inc(lLow);
    Inc(lHigh);
  end;
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := TmaxCronDialect(aDialect);
    lPart := lPlan.parts[lKind];
    for lStep in cSteps do
    begin
      for lStart := lLow + 1 to lHigh do
      begin
        if (lKind = ckYear) and not ((lStart = 1901) or (lStart = 1902) or (lStart = 2026) or (lStart = 2999) or (lStart = 3000)) then Continue;
        for lForm := 0 to 5 do
        begin
          lExpected := lStart;
          case lForm of
            0: lToken := IntToStr(lStart) + '-' + IntToStr(lStart);
            1, 5: lToken := IntToStr(lStart) + '-' + IntToStr(lHigh);
            2: lToken := IntToStr(lStart);
            3: begin lToken := '*'; lExpected := lLow; end;
          else
            begin
              if lKind in [ckDayOfTheMonth, ckYear] then Continue;
              lToken := IntToStr(lHigh) + '-' + IntToStr(lLow + 1);
              lExpected := lHigh;
            end;
          end;
          lToken := lToken + '/' + IntToStr(lStep);
          if lForm = 5 then lToken := lToken + ',' + IntToStr(lLow);
          lPart.Data := lToken;
          for v := cLows[lKind] to cHighs[lKind] do
          begin
            lSelected := v = lExpected - lBase;
            if lForm = 5 then lSelected := lSelected or (v = lLow - lBase);
            Assert.AreEqual(lSelected, lPart.NextVal(v) = v, lToken + ' value ' + IntToStr(v));
          end;
        end;
      end;
    end;
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.AssertParses(const aExpr: string);
begin
  AssertParsesDialect(aExpr, cdMaxCron);
end;

procedure TTestCronParsing.AssertParsesDialect(const aExpr: string; const aDialect: TmaxCronDialect);
var
  Plan: TCronSchedulePlan;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Dialect := aDialect;
    Plan.Parse(aExpr);
  finally
    Plan.Free;
  end;
end;

procedure TTestCronParsing.AssertRaisesOnParse(const aExpr: string);
begin
  AssertRaisesOnParseDialect(aExpr, cdMaxCron);
end;

procedure TTestCronParsing.AssertRaisesOnParseDialect(const aExpr: string; const aDialect: TmaxCronDialect);
begin
  try
    AssertParsesDialect(aExpr, aDialect);
    Assert.Fail('Expected parse error: ' + aExpr);
  except
    on Exception do
      ; // expected
  end;
end;

procedure TTestCronParsing.AssertDescription(const aExpr, aExpected: string);
var
  Plan: TCronSchedulePlan;
  Desc: string;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse(aExpr);
    Desc := Plan.Describe;
    Assert.AreEqual(aExpected, Desc);
  finally
    Plan.Free;
  end;
end;

procedure TTestCronParsing.Parse_AbridgedDefaults_SecondsAndLimit;
begin
  // 6 fields -> second defaults to 0, execution limit defaults to 0
  AssertParses('0 0 1 * * *');
  AssertParses('* * * * * *');
end;

procedure TTestCronParsing.Parse_WithMonthAndDayNames;
begin
  AssertParses('59 23 31 DEC Fri * 0 0');
  AssertParses('0 0 * * Mon-Fri * 0 0');
end;

procedure TTestCronParsing.Parse_InvalidTokens_Raise;
begin
  AssertRaisesOnParse('x * * * * *');
  AssertRaisesOnParse('0 0 0 * * *'); // invalid day-of-month
  AssertRaisesOnParse('1,2, * * * * *'); // empty token (trailing comma)
  AssertRaisesOnParse('0 0 * * * * -1 0'); // invalid seconds
  AssertRaisesOnParse('0 0 1 * * * * * *'); // too many fields
  AssertRaisesOnParse('@nope');
  AssertRaisesOnParse('0 0 * * 5#0'); // invalid nth
end;

procedure TTestCronParsing.Parse_FieldCounts_5To8;
begin
  AssertParses('* * * * *');
  AssertParses('* * * * * *');
  AssertParses('* * * * * * *');
  AssertParses('* * * * * * * 5');
  AssertRaisesOnParse('0 0 1 *');
end;

procedure TTestCronParsing.Parse_MixedTokenForms;
begin
  AssertParses('1,2-5/2,*/3 * * * *');
  AssertParses('0-10/2 1,5,10 * * *');
  AssertRaisesOnParse('1,2-5//2 * * * *');
  AssertRaisesOnParse('1-5/0 * * * *');
end;

procedure TTestCronParsing.Parse_ExecutionLimit_Range;
const
  cMaxExecutionLimit = Int64(4294967295);
var
  lPlan: TCronSchedulePlan;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 0 * * * * 0 0');
    Assert.AreEqual<LongWord>(0, lPlan.ExecutionLimit);
    lPlan.Parse('0 0 * * * * 0 1');
    Assert.AreEqual<LongWord>(1, lPlan.ExecutionLimit);
    lPlan.Parse('0 0 * * * * 0 ' + IntToStr(Int64(MaxInt) + 1));
    Assert.AreEqual<LongWord>(LongWord(Int64(MaxInt) + 1), lPlan.ExecutionLimit);
    lPlan.Parse('0 0 * * * * 0 ' + IntToStr(cMaxExecutionLimit));
    Assert.AreEqual<LongWord>(LongWord(cMaxExecutionLimit), lPlan.ExecutionLimit);
  finally
    lPlan.Free;
  end;

  AssertRaisesOnParse('0 0 * * * * 0 -1');
  AssertRaisesOnParse('0 0 * * * * 0 ' + IntToStr(cMaxExecutionLimit + 1));
end;

procedure TTestCronParsing.Parse_Macros;
begin
  AssertParses('@yearly');
  AssertParses('@annually');
  AssertParses('@monthly');
  AssertParses('@weekly');
  AssertParses('@daily');
  AssertParses('@midnight');
  AssertParses('@hourly');
  AssertParses('@reboot');
end;

procedure TTestCronParsing.Parse_CommentsAndWhitespace;
begin
  AssertParses('0 0 * * * # trailing comment');
  AssertParses(#9 + '0' + #9 + '0' + #9 + '* * *');
  AssertParses('0 0 1, 2,3 * *');
end;

procedure TTestCronParsing.Parse_QuartzModifiers;
begin
  AssertParses('0 0 L * *');
  AssertParses('0 0 LW * *');
  AssertParses('0 0 15W * *');
  AssertParses('0 0 * * 5L');
  AssertParses('0 0 * * 2#3');
  AssertParses('0 0 10 7 ?');
  AssertParses('0 0 ? 7 2#3');
end;

procedure TTestCronParsing.Parse_RebootMacro_SetsExecutionLimit;
var
  Plan: TCronSchedulePlan;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('@reboot');
    Assert.AreEqual(1, Integer(Plan.ExecutionLimit));
  finally
    Plan.Free;
  end;
end;

procedure TTestCronParsing.Parse_RebootMacro_DialectRestrictions;
begin
  AssertRaisesOnParseDialect('@reboot', cdStandard);
  AssertRaisesOnParseDialect('@reboot', cdQuartzSecondsFirst);
end;

procedure TTestCronParsing.Parse_Macros_QuartzSecondsFirst;
begin
  AssertParsesDialect('@yearly', cdQuartzSecondsFirst);
  AssertParsesDialect('@monthly', cdQuartzSecondsFirst);
  AssertParsesDialect('@weekly', cdQuartzSecondsFirst);
  AssertParsesDialect('@daily', cdQuartzSecondsFirst);
  AssertParsesDialect('@hourly', cdQuartzSecondsFirst);
end;

procedure TTestCronParsing.Parse_Dialect_Standard_Exact5;
var
  Plan: TCronSchedulePlan;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Dialect := cdStandard;
    Plan.Parse('0 0 * * *');
    Assert.AreEqual('0', Plan.Second.Data);
    Assert.IsTrue(Plan.Year.Fullrange);
    Assert.AreEqual(0, Integer(Plan.ExecutionLimit));
    AssertRaisesOnParseDialect('0 0 * * * *', cdStandard);
  finally
    Plan.Free;
  end;
end;

procedure TTestCronParsing.Parse_Dialect_QuartzSecondsFirst_FieldOrder;
var
  Plan: TCronSchedulePlan;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Dialect := cdQuartzSecondsFirst;
    Plan.Parse('5 10 11 12 1 2 2025');
    Assert.AreEqual('5', Plan.Second.Data);
    Assert.AreEqual('10', Plan.Minute.Data);
    Assert.AreEqual('11', Plan.Hour.Data);
    Assert.AreEqual('12', Plan.Day_of_the_Month.Data);
    Assert.AreEqual('1', Plan.Month.Data);
    Assert.AreEqual('2', Plan.Day_of_the_Week.Data);
    Assert.AreEqual('2025', Plan.Year.Data);

    Plan.Parse('5 10 11 12 1 2');
    Assert.IsTrue(Plan.Year.Fullrange);
    AssertRaisesOnParseDialect('0 0 0 ? * 0', cdQuartzSecondsFirst);
    AssertRaisesOnParseDialect('0 0 * * *', cdQuartzSecondsFirst);
    AssertRaisesOnParseDialect('0 0 1 2 3 4 5 6', cdQuartzSecondsFirst);
  finally
    Plan.Free;
  end;
end;

procedure TTestCronParsing.Parse_QuartzSecondsFirst_HashDowRange_OneBased;
begin
  AssertParsesDialect('0 0 12 ? * H(1-7)', cdQuartzSecondsFirst);
  AssertParsesDialect('0 0 12 ? * H(1-7)/2', cdQuartzSecondsFirst);
end;

procedure TTestCronParsing.Describe_BasicPatterns;
begin
  AssertDescription('* * * * * *', 'Every minute');
  AssertDescription('*/5 * * * * * 0 0', 'Every 5 minutes');
  AssertDescription('0 0 * * * * 0 0', 'Every day at 00:00');
  AssertDescription('30 9 * * 1 * 0 0', 'Every week on Mon at 09:30');
  AssertDescription('0 10 15 * * * 0 0', 'Every month on day 15 at 10:00');
  AssertDescription('0 10 1 1 * * 0 0', 'Every year on Jan 1 at 10:00');
end;

procedure TTestCronParsing.Plan_Text_RespectsDialect;
var
  lPlan: TPlan;
begin
  lPlan.reset;
  lPlan.Dialect := cdStandard;
  lPlan.Minute := '5';
  lPlan.Hour := '6';
  lPlan.DayOfTheMonth := '7';
  lPlan.Month := '8';
  lPlan.DayOfTheWeek := '2';
  lPlan.Year := '2025';
  lPlan.Second := '30';
  lPlan.ExecutionLimit := '9';
  Assert.AreEqual('5 6 7 8 2', lPlan.Text);

  lPlan.reset;
  lPlan.Dialect := cdQuartzSecondsFirst;
  lPlan.Second := '1';
  lPlan.Minute := '2';
  lPlan.Hour := '3';
  lPlan.DayOfTheMonth := '4';
  lPlan.Month := '5';
  lPlan.DayOfTheWeek := '6';
  lPlan.Year := '*';
  Assert.AreEqual('1 2 3 4 5 6', lPlan.Text);
  lPlan.Year := '2026';
  Assert.AreEqual('1 2 3 4 5 6 2026', lPlan.Text);

  lPlan.reset;
  lPlan.Dialect := cdMaxCron;
  lPlan.Minute := '10';
  lPlan.Hour := '11';
  lPlan.DayOfTheMonth := '12';
  lPlan.Month := '1';
  lPlan.DayOfTheWeek := '2';
  lPlan.Year := '2027';
  lPlan.Second := '7';
  lPlan.ExecutionLimit := '3';
  Assert.AreEqual('10 11 12 1 2 2027 7 3', lPlan.Text);
end;


procedure TTestCronParsing.Parse_MonthEndOffsets;
const
  cForms: array[0..13] of string = ('L-0', 'L-2', 'L-30', 'LW-0', 'LW-2', 'lw-19',
    'L-0W', 'L-3W', 'l-30w', 'L-05', 'LW-30', 'L-2,15', '15,L-2', 'L-2,L-3');
  cInvalid: array[0..12] of string = ('L-', 'L-W', 'L-x', 'L--1', 'L-+1', 'L-$1',
    'L-2/2', 'LW-2W', 'L-2L', '1-5W', '15W-2', 'L-1-2', 'LW-');
  cOutOfRange: array[0..3] of string = ('L-31', 'LW-31', 'L-31W', 'L-99999999999');
var
  lDialect: TmaxCronDialect;
  lToken, lText: string;
  lPlan: TCronSchedulePlan;
  lDate: TDateTime;

  procedure CheckError(const aToken, aMessage: string);
  var
    lRaised: Boolean;
  begin
    lRaised := False;
    try
      AssertParses('0 0 ' + aToken + ' * *');
    except
      on E: Exception do
      begin
        lRaised := True;
        Assert.AreEqual('Exception', E.ClassName, aToken);
        Assert.AreEqual(aMessage, E.Message, aToken);
      end;
    end;
    Assert.IsTrue(lRaised, aToken);
  end;

begin
  for lDialect := Low(TmaxCronDialect) to High(TmaxCronDialect) do
  begin
    for lToken in cForms do
    begin
      if lDialect = cdQuartzSecondsFirst then
        lText := '0 0 0 ' + lToken + ' * ?'
      else
        lText := '0 0 ' + lToken + ' * *';
      AssertParsesDialect(lText, lDialect);
    end;
  end;
  for lToken in cInvalid do CheckError(lToken, 'Invalid cron token');
  for lToken in cOutOfRange do CheckError(lToken, 'Cron value out of range');
  lPlan := TCronSchedulePlan.Create;
  try
    // Large offsets can parse but never match the selected month or any month.
    for lToken in ['L-30', 'L-30W', 'LW-30'] do
    begin
      lPlan.Parse('0 0 ' + lToken + ' 2 *');
      Assert.IsFalse(lPlan.FindNextScheduleDate(EncodeDate(2026, 1, 1), lDate));
    end;
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Describe_SyntaxAdditions;
begin
  AssertDescription('0 22-2 * * *', 'At 00:00, 01:00, 02:00, 22:00 and 23:00 every day');
  AssertDescription('30-0/30 * * * *', 'Every 30 minutes');
  AssertDescription('0 8 * * FRI-MON', 'Every week on Sun,Mon,Fri,Sat at 08:00');
  AssertDescription('0 9 * NOV-FEB *', 'At 09:00 every day in Jan,Feb,Nov,Dec');
  AssertDescription('0 8 * * 4-2/2', 'Every week on Mon,Thu,Sat at 08:00');
  AssertDescription('0 8 * * 1-7/4', 'Every week on Mon,Fri at 08:00');
  AssertDescription('0 10 L-2 * *', 'Every month on the last day minus 2 days at 10:00');
  AssertDescription('0 10 L-1 * *', 'Every month on the last day minus 1 day at 10:00');
  AssertDescription('0 10 LW-2 * *', 'Every month on the last weekday minus 2 weekdays at 10:00');
  AssertDescription('0 10 LW-1 * *', 'Every month on the last weekday minus 1 weekday at 10:00');
  AssertDescription('0 10 L-3W * *', 'Every month on the nearest weekday to the last day minus 3 days at 10:00');
  AssertDescription('0 10 L-1W * *', 'Every month on the nearest weekday to the last day minus 1 day at 10:00');
  AssertDescription('0 10 L-0W * *', 'Every month on the nearest weekday to the last day at 10:00');
  AssertDescription('0 10 L-0 * *', 'Every month on the last day at 10:00');
  AssertDescription('0 10 LW-0 * *', 'Every month on the last weekday at 10:00');
  AssertDescription('0 10 L-2 2 *', 'Every year on Feb the last day minus 2 days at 10:00');
end;

procedure TTestCronParsing.Parse_DowFullCycleRows;
const
  cTokens: array[0..12] of string = ('0-7', '0-7/1', '0-7/2', '0-7/3', '0-7/4',
    '0-7/5', '0-7/6', '0-7/7', '0-7/8', '0-7/2147483647', 'SUN-7/2', '00-07/2', '0-7/2,1');
  cValues: array[0..12] of string = ('0123456', '0123456', '0246', '036', '04',
    '05', '06', '0', '0', '0', '0246', '0246', '01246');
var
  lPlan: TCronSchedulePlan;
  lDialect: TmaxCronDialect;
  lRaised: Boolean;
  i, v: Integer;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    for lDialect in [cdMaxCron, cdStandard] do
    begin
      lPlan.Dialect := lDialect;
      for i := Low(cTokens) to High(cTokens) do
      begin
        lPlan.Parse('0 0 * * ' + cTokens[i]);
        for v := 0 to 6 do
          Assert.AreEqual(Pos(IntToStr(v), cValues[i]) > 0,
            lPlan.Day_of_the_Week.NextVal(v) = v, cTokens[i] + ' value ' + IntToStr(v));
      end;
    end;
    FreeAndNil(lPlan);
    lPlan := TCronSchedulePlan.Create;
    lPlan.Dialect := cdQuartzSecondsFirst;
    lRaised := False;
    try
      lPlan.Parse('0 0 0 ? * 0-7');
    except
      on E: Exception do
      begin
        lRaised := True;
        Assert.AreEqual('Cron value out of range', E.Message);
      end;
    end;
    Assert.IsTrue(lRaised, 'Quartz rejects 0-7');
    lPlan.Parse('0 0 0 ? * 1-7/2');
    for v := 0 to 6 do
      Assert.AreEqual(v in [0, 2, 4, 6], lPlan.Day_of_the_Week.NextVal(v) = v, 'Quartz 1-7/2');
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Parse_WrappedRanges_Expansion;
const
  cSteps: array[0..11] of Integer = (1, 2, 3, 4, 5, 6, 7, 10, 15, 30, 59, 61);
  cMonths: array[1..12] of string = ('JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC');
var
  lPlan: TCronSchedulePlan;
  lPart: TCronPart;
  lKind, lLow, lHigh, lWidth, lFrom, lTo, lStep, lSpan, lOffset, lValue, lName, lDialect: Integer;
  lExpected: array[0..59] of Boolean;
  lToken, lLeft, lRight: string;

  procedure CheckError(const aText, aMessage: string);
  var
    lRaised: Boolean;
  begin
    lRaised := False;
    try
      lPlan.Parse(aText);
    except
      on E: Exception do
      begin
        lRaised := True;
        Assert.AreEqual('Exception', E.ClassName, aText);
        Assert.AreEqual(aMessage, E.Message, aText);
      end;
    end;
    Assert.IsTrue(lRaised, aText);
  end;

begin
  lPlan := TCronSchedulePlan.Create;
  try
    for lKind := 0 to 4 do
    begin
      case lKind of
        0: begin lPart := lPlan.Second; lLow := 0; lHigh := 59; end;
        1: begin lPart := lPlan.Minute; lLow := 0; lHigh := 59; end;
        2: begin lPart := lPlan.Hour; lLow := 0; lHigh := 23; end;
        3: begin lPart := lPlan.Month; lLow := 1; lHigh := 12; end;
      else
        begin lPart := lPlan.Day_of_the_Week; lLow := 0; lHigh := 6; end;
      end;
      lWidth := lHigh - lLow + 1;
      for lFrom := lLow + 1 to lHigh do
      begin
        for lTo := lLow to lFrom - 1 do
        begin
          for lStep in cSteps do
          begin
            // Month names and both weekday numberings exercise replacement/normalization.
            for lName := 0 to Ord(lKind = 3) do
            begin
              for lDialect := 0 to Ord(lKind = 4) do
              begin
                lLeft := IntToStr(lFrom + lDialect);
                lRight := IntToStr(lTo + lDialect);
                if lName = 1 then
                begin
                  lLeft := cMonths[lFrom];
                  lRight := cMonths[lTo];
                end;
                lToken := lLeft + '-' + lRight + '/' + IntToStr(lStep);
                if lDialect = 1 then
                  lPlan.Dialect := cdQuartzSecondsFirst
                else
                  lPlan.Dialect := cdMaxCron;
                // Data parses through the public setter using the configured numbering.
                lPart.Data := lToken;
                for lValue := lLow to lHigh do lExpected[lValue] := False;
                lSpan := lHigh - lFrom + 1 + lTo - lLow + 1;
                lOffset := 0;
                while lOffset < lSpan do
                begin
                  lExpected[lLow + ((lFrom - lLow + lOffset) mod lWidth)] := True;
                  Inc(lOffset, lStep);
                end;
                for lValue := lLow to lHigh do
                  Assert.AreEqual(lExpected[lValue], lPart.NextVal(lValue) = lValue, lToken + ' value ' + IntToStr(lValue));
                if (lKind = 4) and (lDialect = 0) and (lTo = 0) then
                begin
                  lPart.Data := IntToStr(lFrom) + '-7/' + IntToStr(lStep);
                  for lValue := lLow to lHigh do
                    Assert.AreEqual(lExpected[lValue], lPart.NextVal(lValue) = lValue, 'Sunday alias ' + lToken);
                end;
              end;
            end;
          end;
          lPlan.Dialect := cdMaxCron;
          lPart.Data := IntToStr(lFrom) + '-' + IntToStr(lTo) + '/' + IntToStr(lWidth + 1);
          for lValue := lLow to lHigh do
            Assert.AreEqual(lValue = lFrom,
              lPart.NextVal(lValue) = lValue, 'width+1');
        end;
      end;
    end;
    lPlan.Parse('0 22-2/2147483647 * * *');
    for lValue := 0 to 23 do Assert.AreEqual(lValue = 22, lPlan.Hour.NextVal(lValue) = lValue);
    CheckError('0 0 25-5 * *', 'Invalid cron range');
    CheckError('0 0 1 * * 2030-2026', 'Invalid cron range');
    CheckError('0 H(22-2) * * *', 'Cron value out of range');
    // Both Sunday aliases bound a full cycle when written as 0-7.
    lPlan.Parse('0 0 * * 0-7');
    for lValue := 0 to 6 do Assert.AreEqual(True, lPlan.Day_of_the_Week.NextVal(lValue) = lValue);
    lPlan.Parse('0 0 * * 1-7/4');
    for lValue := 0 to 6 do Assert.AreEqual(lValue in [1, 5], lPlan.Day_of_the_Week.NextVal(lValue) = lValue);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Parse_InvalidIntegerGrammar_UsesParseException;
const
  cAtoms: array[0..11] of string = ('1', 'W', 'BAD', '2147483648', 'L-2', 'LW',
    '15W', 'MON', 'H(1-5)', '?', '*', '');
var
  lDialect: TmaxCronDialect;
  lPlan: TCronSchedulePlan;
  lFields: TArray<string>;
  lLeft, lRight, lToken, lText, lClass, lMessage, lFailures: string;
  lField, lForm, lIndex, lLeaks, lRejected: Integer;
begin
  lLeaks := 0;
  lRejected := 0;
  lFailures := '';
  for lDialect := Low(TmaxCronDialect) to High(TmaxCronDialect) do
  begin
    case lDialect of
      cdStandard: lFields := ['0', '0', '1', '1', '1'];
      cdMaxCron: lFields := ['0', '0', '1', '1', '1', '2025', '0', '0'];
    else
      lFields := ['0', '0', '0', '1', '1', '1', '2025'];
    end;
    for lField := 0 to Length(lFields) - 1 do
      for lLeft in cAtoms do
        for lRight in cAtoms do
          for lForm := 0 to 4 do
          begin
            case lForm of
              0: lToken := lLeft + ',' + lRight;
              1: lToken := lLeft + '-' + lRight;
              2: lToken := lLeft + '/' + lRight;
              3: lToken := 'H(' + lLeft + '-' + lRight + ')';
            else
              lToken := lLeft + ',15,' + lRight;
            end;
            lText := '';
            for lIndex := 0 to Length(lFields) - 1 do
            begin
              if lIndex > 0 then lText := lText + ' ';
              if lIndex = lField then lText := lText + lToken
              else lText := lText + lFields[lIndex];
            end;
            lClass := '';
            lMessage := '';
            lPlan := TCronSchedulePlan.Create;
            try
              lPlan.Dialect := lDialect;
              try
                lPlan.Parse(lText);
              except
                on E: Exception do
                begin
                  lClass := E.ClassName;
                  lMessage := E.Message;
                end;
              end;
            finally
              lPlan.Free;
            end;
            if lClass <> '' then
            begin
              Inc(lRejected);
              if lClass <> 'Exception' then
              begin
                Inc(lLeaks);
                if lLeaks <= 10 then
                  lFailures := lFailures + lText + ': ' + lClass + '|' + lMessage + sLineBreak;
              end;
            end;
          end;
  end;
  Assert.IsTrue(lRejected > 0, 'Generated invalid expressions must reach the parser');
  Assert.AreEqual(0, lLeaks, lFailures);
end;

procedure TTestCronParsing.Parse_NumbersRequireDecimalDigits;
var
  lFailures, s: string;

  procedure Check(const aText, aExpected: string);
  var
    lActual: string;
  begin
    lActual := 'accepted';
    try
      AssertParses(aText);
    except
      on E: Exception do lActual := E.ClassName + ': ' + E.Message;
    end;
    if lActual <> 'Exception: ' + aExpected then
      lFailures := lFailures + aText + ': ' + lActual + sLineBreak;
  end;

begin
  for s in ['$AW', '0xAW', 'xAW', '+10W', 'x10W', 'ZZW'] do
    Check('0 0 ' + s + ' * *', 'Cron value out of range');
  for s in ['$1#2', '$5L', 'ZZ#2', 'ZZL'] do
    Check('0 0 * * ' + s, 'Cron value out of range');
  for s in ['$A 0 * * *', '0xA 0 * * *', '+5 0 * * *', '0 0 * $A *',
    '0 0 * * * * 0 $10', '0 0 * * * * 0 +10', '0 0 * * * * 0 -0',
    '0 0 * * * * 0 -9223372036854775809', '0/-2147483649 * * * * *',
    '999999999999999999999999 0 * * *'] do
    Check(s, 'Invalid cron token');
  Check('0/-1 * * * * *', 'Invalid cron step');
  Check('H/-2147483648 * * * * *', 'Invalid cron step');
  Check('0 0 * * * * 0 -9223372036854775808', 'Cron value out of range');
  Assert.AreEqual<string>('', lFailures, lFailures);
end;

procedure TTestCronParsing.Parse_PaddedExecutionLimit;
const
  cPlan = '0 0 * * * * 0 ';
var
  lPlan: TCronSchedulePlan;
  lPlain, lPadded: string;

  function Diagnostic(const s: string): string;
  begin
    Result := '';
    try
      lPlan.Parse(cPlan + s);
    except
      on E: Exception do Result := E.ClassName + ': ' + E.Message;
    end;
  end;

begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlain := Diagnostic('4294967296');
    lPadded := Diagnostic(StringOfChar('0', 256) + '4294967296');
    Assert.AreEqual<string>('Exception: Cron value out of range', lPlain);
    Assert.AreEqual<string>(lPlain, lPadded);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Parse_NamesRequireValueAtoms;
var
  lPlan: TCronSchedulePlan;
  lFailures: string;

  function Diagnostic(const s: string): string;
  begin
    Result := 'accepted';
    try
      lPlan.Parse(s);
    except
      on E: Exception do Result := E.ClassName + ': ' + E.Message;
    end;
  end;

  procedure Check(const aText, aControl: string);
  var
    lExpected, lActual: string;
  begin
    lExpected := Diagnostic(aControl);
    Assert.AreEqual<string>('Exception: Invalid cron token', lExpected, aControl);
    lActual := Diagnostic(aText);
    if lActual <> lExpected then
      lFailures := lFailures + aText + ': ' + lActual + sLineBreak;
  end;

begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := cdMaxCron;
    lPlan.Parse('0 0 * JAN-MAR MON-FRI');
    lPlan.Parse('0 0 * jan,feb SUN-SAT');
    lPlan.Parse('0 0 * JAN-MAR/2 WED/2');
    lPlan.Parse('0 0 * * MON#2');
    lPlan.Parse('0 0 * * FRI#5');
    lPlan.Parse('0 0 * * WED#2');
    lPlan.Parse('0 0 * * 5L');
    lPlan.Parse('0 0 * * FRIL');
    lPlan.Parse('0 0 * * WEDL');
    Check('0 0 * * MON#TUE', '0 0 * * MON#X');
    Check('0 0 * JAN-MAR/FEB *', '0 0 * JAN-MAR/X *');
    Check('0 0 * JANJAN *', '0 0 * XYZ *');
    Check('0 0 * * MONMON', '0 0 * * XYZ');
    Check('0 0 * 1-MAR/JAN *', '0 0 * 1-MAR/X *');
    Check('0 0 * * MON-FRI/SUN', '0 0 * * MON-FRI/X');
    FreeAndNil(lPlan);
    lPlan := TCronSchedulePlan.Create;
    lPlan.Dialect := cdQuartzSecondsFirst;
    lPlan.Parse('00 07 08 ? feb MON#2 02026');
    Check('00 07 08 ? feb MON#TUE 02026', '00 07 08 ? feb MON#X 02026');
    Assert.AreEqual<string>('', lFailures, lFailures);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronParsing.Parse_MalformedNumberDiagnostics;
const
  cFields: array[0..6] of string = (
    '%s 0 * * * * 0 0', '0 %s * * * * 0 0', '0 0 %s * * * 0 0',
    '0 0 * %s * * 0 0', '0 0 * * %s * 0 0', '0 0 * * * %s 0 0',
    '0 0 * * * * %s 0');
  cForms: array[0..7] of string = (
    '%s,2', '%s-3', '1-%s', '*/%s', '%s/2', 'H(%s-3)', 'H(1-%s)', 'H/%s');
  cYearForms: array[0..7] of string = (
    '%s,2026', '%s-2030', '2000-%s', '*/%s', '%s/2',
    'H(%s-2030)', 'H(2000-%s)', 'H/%s');
  cOtherPositions: array[0..7] of string = (
    '0 0 %sW * *', '0 0 * * %s#2', '0 0 * * 3#%s', '0 0 * * %sL',
    '0 0 L-%s * *', '0 0 LW-%s * *', '0 0 L-%sW * *', '0 0 * * * * 0 %s');
  cMalformed: array[0..4] of string = ('$2', '0x2', 'x2', '+2', 'XJAN');
  cMalformedDow: array[0..4] of string = ('$2', '0x2', 'x2', '+2', 'WEDWED');
  cDateParts: array[0..2] of string = ('%s-12-01', '2026-%s-01', '2026-12-%s');
  cMalformedYear: array[0..4] of string = ('$7EA', '0x7E', 'x7EA', '+026', 'XJAN');
  cMalformedDatePart: array[0..4] of string = ('$1', '0x1', 'x1', '+1', 'XJAN');
var
  lPlan: TCronSchedulePlan;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFailures, lValue, lForm, lTemplate, lControl, lActual, lExpected: string;
  i, j, k: Integer;

  function PlanDiagnostic(const s: string): string;
  begin
    Result := 'accepted';
    try
      lPlan.Parse(s);
    except
      on E: Exception do Result := E.ClassName + ': ' + E.Message;
    end;
  end;

  function DateDiagnostic(const aText, aPart: string): string;
  begin
    Result := 'accepted';
    try
      lEvent.ExcludedDatesCsv := aText;
    except
      on E: Exception do
        // Conversion errors can echo the offending part.
        Result := E.ClassName + ': ' + StringReplace(CronExceptionText(E), aPart, '<part>', []);
    end;
  end;

  procedure Compare(const aText, aActual, aExpected: string);
  begin
    if (aExpected = 'accepted') or (aActual <> aExpected) then
      lFailures := lFailures + aText + ': expected ' + aExpected + ', got ' + aActual + sLineBreak;
  end;

  procedure CheckPlan(const aText, aControl: string);
  begin
    Compare(aText + ' vs ' + aControl, PlanDiagnostic(aText), PlanDiagnostic(aControl));
  end;

begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := cdMaxCron;
    for i := Low(cFields) to High(cFields) do
      for j := Low(cForms) to High(cForms) do
      begin
        lForm := cForms[j];
        if i = Ord(ckYear) then
          lForm := cYearForms[j];
        for k := Low(cMalformed) to High(cMalformed) do
        begin
          lValue := cMalformed[k];
          if i = Ord(ckDayOfTheWeek) then
            lValue := cMalformedDow[k];
          CheckPlan(Format(cFields[i], [Format(lForm, [lValue])]),
            Format(cFields[i], [Format(lForm, ['QQQ'])]));
        end;
      end;
    for lTemplate in cOtherPositions do
      for k := Low(cMalformed) to High(cMalformed) do
      begin
        lValue := cMalformed[k];
        if Pos('0 0 * * ', lTemplate) = 1 then
          lValue := cMalformedDow[k];
        CheckPlan(Format(lTemplate, [lValue]), Format(lTemplate, ['QQQ']));
      end;
    for lValue in ['$WED#2', 'xWED#2', 'WEDWED#2'] do
      CheckPlan('0 0 * * ' + lValue, '0 0 * * $QQQ#2');
    for lValue in ['$WEDL', 'xWEDL'] do
      CheckPlan('0 0 * * ' + lValue, '0 0 * * xQQQL');
    for lValue in ['WED#2', '3#2', 'WEDL', '5L'] do
      lPlan.Parse('0 0 * * ' + lValue);
  finally
    lPlan.Free;
  end;

  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('MalformedDateDiagnostics');
    for i := Low(cDateParts) to High(cDateParts) do
      for k := Low(cMalformedYear) to High(cMalformedYear) do
      begin
        lValue := cMalformedDatePart[k];
        if i = 0 then
          lValue := cMalformedYear[k];
        lControl := StringOfChar('Q', Length(lValue));
        lTemplate := cDateParts[i];
        lActual := DateDiagnostic(Format(lTemplate, [lValue]), lValue);
        lExpected := DateDiagnostic(Format(lTemplate, [lControl]), lControl);
        Compare(Format(lTemplate, [lValue]), lActual, lExpected);
      end;
  finally
    lCron.Free;
  end;
  Assert.AreEqual<string>('', lFailures, lFailures);
end;

procedure TTestCronParsing.Parse_MonthEndOffsetLists_ErrorPrecedence;
const
  cOffsets: array[0..2] of string = ('31', '2147483648', '99999999999');
var
  lDialect: TmaxCronDialect;
  lOffset, lToken, lFailures: string;
  lForm, lChecked: Integer;

  procedure Check(const aToken, aExpected: string);
  var
    lPlan: TCronSchedulePlan;
    lText, lClass, lMessage: string;
  begin
    Inc(lChecked);
    if lDialect = cdQuartzSecondsFirst then lText := '0 0 0 ' + aToken + ' * ?'
    else lText := '0 0 ' + aToken + ' * *';
    lClass := '';
    lMessage := '';
    lPlan := TCronSchedulePlan.Create;
    try
      lPlan.Dialect := lDialect;
      try
        lPlan.Parse(lText);
      except
        on E: Exception do
        begin
          lClass := E.ClassName;
          lMessage := E.Message;
        end;
      end;
    finally
      lPlan.Free;
    end;
    if (lClass <> 'Exception') or (lMessage <> aExpected) then
      lFailures := lFailures + IntToStr(Ord(lDialect)) + '|' + lText + ': expected Exception|' +
        aExpected + ', got ' + lClass + '|' + lMessage + sLineBreak;
  end;

begin
  lChecked := 0;
  lFailures := '';
  for lDialect := Low(TmaxCronDialect) to High(TmaxCronDialect) do
  begin
    for lForm := 0 to 2 do
    begin
      for lOffset in cOffsets do
      begin
        case lForm of
          0: lToken := 'L-' + lOffset;
          1: lToken := 'LW-' + lOffset;
        else lToken := 'L-' + lOffset + 'W';
        end;
        Check(lToken + ',15', 'Cron value out of range');
        Check('15,' + lToken, 'Cron value out of range');
      end;
      case lForm of
        0: lToken := 'L-31';
        1: lToken := 'LW-31';
      else lToken := 'L-31W';
      end;
      // Existing nW validation still wins when it appears before the new token.
      Check('0W,' + lToken, 'Cron value out of range');
      Check(lToken + ',0W', 'Cron value out of range');
    end;
    Check('0W,15', 'Cron value out of range');
    Check('15,0W', 'Cron value out of range');
    Check('32W,15', 'Cron value out of range');
    Check('15,32W', 'Cron value out of range');
    Check('L-3W-2,5', 'Invalid cron token');
    Check('1W-5,10', 'Invalid cron token');
    Check('LW,32', 'Cron value out of range');
    Check('1W,,15W', 'Invalid cron token');
    Check('?,1W', 'Invalid cron token');
    Check('1W,*', 'Invalid cron token');
  end;
  Assert.AreEqual((Length(cOffsets) * 6 + 16) * (Ord(High(TMaxCronDialect)) + 1),
    lChecked, 'All forms, offsets, orders and dialects must be exercised');
  Assert.AreEqual('', lFailures, lFailures);
end;

procedure TTestCronParsing.Parse_MonthEndOffsets_LaterFieldDiagnostics;
const
  cForms: array[0..5] of string = ('L-2', 'LW-2', 'L-2W', 'l-0', 'lw-30', 'l-030w');
var
  lDialect: TmaxCronDialect;
  lToken, lLater, lText, lExpectedClass, lExpectedMessage: string;
  lChecked: Integer;

  procedure Diagnostic(const aText: string; out aClass, aMessage: string);
  var
    lPlan: TCronSchedulePlan;
  begin
    aClass := '';
    aMessage := '';
    lPlan := TCronSchedulePlan.Create;
    try
      lPlan.Dialect := lDialect;
      try
        lPlan.Parse(aText);
      except
        on E: Exception do
        begin
          aClass := E.ClassName;
          aMessage := E.Message;
        end;
      end;
    finally
      lPlan.Free;
    end;
  end;

  procedure Check(const aText, aClass, aMessage: string);
  var
    lClass, lMessage: string;
  begin
    Inc(lChecked);
    Diagnostic(aText, lClass, lMessage);
    Assert.AreEqual(aClass, lClass, aText);
    Assert.AreEqual(aMessage, lMessage, aText);
  end;

begin
  lChecked := 0;
  for lDialect := Low(TmaxCronDialect) to High(TmaxCronDialect) do
  begin
    for lToken in cForms do
    begin
      for lLater in ['13,15', 'W,15', 'BAD,15', '13-15', 'JAN-GARBAGE', 'nov,13', '2/0'] do
      begin
        if lDialect = cdQuartzSecondsFirst then lText := '0 0 0 1 ' + lLater + ' ?'
        else lText := '0 0 1 ' + lLater + ' *';
        Diagnostic(lText, lExpectedClass, lExpectedMessage);
        Assert.IsTrue(lExpectedClass <> '', 'Legacy-valid DOM must expose invalid month');
        if lDialect = cdQuartzSecondsFirst then lText := '0 0 0 ' + lToken + ' ' + lLater + ' ?'
        else lText := '0 0 ' + lToken + ' ' + lLater + ' *';
        Check(lText, lExpectedClass, lExpectedMessage);
      end;
      if lDialect = cdQuartzSecondsFirst then
      begin
        Check('0 0 0 ' + lToken + ' 13,15 ?', 'Exception', 'Cron value out of range');
        Check('0 0 0 ' + lToken + ' * 8', 'Exception', 'Cron value out of range');
        Check('0 0 0 ' + lToken + ' * ? 2030-2026', 'Exception', 'Invalid cron range');
      end else begin
        Check('0 0 ' + lToken + ' 13,15 *', 'Exception', 'Cron value out of range');
        Check('0 0 ' + lToken + ' * 8', 'Exception', 'Cron value out of range');
        if lDialect = cdMaxCron then
        begin
          Check('0 0 ' + lToken + ' * * 2030-2026', 'Exception', 'Invalid cron range');
          Check('0 0 ' + lToken + ' * * * 60', 'Exception', 'Cron value out of range');
          Check('0 0 ' + lToken + ' * * * 0 -1', 'Exception', 'Cron value out of range');
        end;
      end;
    end;
  end;
  Assert.AreEqual(186, lChecked, 'All dialects/forms/month errors and later fields');
end;

end.
