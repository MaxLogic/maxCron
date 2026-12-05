unit maxCron.Plan;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  SysUtils
  {$ELSE}
  System.SysUtils
  {$ENDIF},
  maxCron.Plan.Language;

const
  clEnglish = maxCron.Plan.Language.clEnglish;
  clGerman = maxCron.Plan.Language.clGerman;
  clFrench = maxCron.Plan.Language.clFrench;
  clSpanish = maxCron.Plan.Language.clSpanish;
  clRussian = maxCron.Plan.Language.clRussian;
  clTurkish = maxCron.Plan.Language.clTurkish;
  clItalian = maxCron.Plan.Language.clItalian;
  clJapanese = maxCron.Plan.Language.clJapanese;
  clKorean = maxCron.Plan.Language.clKorean;
  clChineseSimplified = maxCron.Plan.Language.clChineseSimplified;
  clChineseTraditional = maxCron.Plan.Language.clChineseTraditional;
  clPortugueseBrazil = maxCron.Plan.Language.clPortugueseBrazil;
  clSpanishLatinAmerica = maxCron.Plan.Language.clSpanishLatinAmerica;
  clPolish = maxCron.Plan.Language.clPolish;
  clIndonesian = maxCron.Plan.Language.clIndonesian;
  clDutch = maxCron.Plan.Language.clDutch;

  cCronPlanUnionLimitConflict = 'Cron plan segments have different execution limits';
  cCronPlanUnionReboot = '@reboot cannot be combined with other cron plans';
  cCronExceptPlanLimit = 'ExceptPlan cannot have an execution limit';
  cCronExceptPlanMaxSegments = 12;
  cCronExceptPlanSegmentLimit = 'A cron plan with ExceptPlan can have at most 12 segments in total';
  cIntervalPlanInvalid = 'Invalid interval plan';
  cIntervalPlanOutOfRange = 'Interval plan value out of range';
  cCronUsPerMs = 1000;
  cCronUsPerSecond = 1000000;
  cCronMsPerSecond = 1000;
  cCronMsPerDay = 86400000;
  cCronSecondsPerDay = 86400;
  /// Default result limit for plan range queries.
  cCronQueryDefaultLimit = 10000;

type
  /// Microseconds since 1899-12-30 00:00 on the originating wall clock.
  TCronInstantUs = Int64;
  /// Description language for TCronSchedulePlan.Describe (re-exported from maxCron.Plan.Language).
  TCronLanguage = maxCron.Plan.Language.TCronLanguage;

  TCronIntervalPlan = record
    IntervalMs: Cardinal;
    FixedDelay: Boolean;
    ExecutionLimit: LongWord;
  end;

  TCronSchedulePlan = class;

  /// <summary>
  /// How we combine Day-of-Month (DOM) and Day-of-Week (DOW) when both are restricted (not '*').
  /// dmAnd keeps our legacy maxCron behavior; dmOr matches classic crontab OR semantics.
  /// </summary>
  TmaxCronDayMatchMode = (dmDefault, dmAnd, dmOr);

  /// <summary>
  /// Cron parsing dialect. Use cdQuartzSecondsFirst for Quartz-style seconds-first 6/7-field plans
  /// and for expressions that use Quartz-style modifiers like ?, W, LW, or # to avoid field-order surprises.
  /// </summary>
  TmaxCronDialect = (cdStandard, cdMaxCron, cdQuartzSecondsFirst);

  TDates = array of TDateTime;
  TWordArray = array of Word;
  // those are the parts as they appear in that order
  TPartKind = (
    ckMinute = 0,
    ckHour,
    ckDayOfTheMonth,
    ckMonth,
    ckDayOfTheWeek,
    ckYear,
    ckSecond
    // ckExecutionLimit  - this is not a part kind but it is a part of the schedule string
    );

  /// <summary>
  /// Day-of-Month special modifiers: L, L-n, LW, LW-n, nW and L-nW.
  /// </summary>
  TCronDomModifier = (
    cdmNone,
    cdmLastDay,
    cdmNearestWeekday,
    cdmLastWeekday,
    cdmLastDayNearestWeekday
    );

  /// <summary>
  /// Day-of-Week special modifiers (Quartz-style).
  /// </summary>
  TCronDowModifier = (
    cdwNone,
    cdwLastWeekday,
    cdwNthWeekday
    );

  TPlan = record
  private
    fDialect: TmaxCronDialect;
    function asString: String;
    procedure setText(const Value: string);
  public
    parts: array [0 .. 7] of string;

    property Minute: string read parts[0] write parts[0];
    property Hour: string read parts[1] write parts[1];
    property DayOfTheMonth: string read parts[2] write parts[2];
    property Month: string read parts[3] write parts[3];
    property DayOfTheWeek: string read parts[4] write parts[4];
    property Year: string read parts[5] write parts[5];
    property Second: string read parts[6] write parts[6];
    property ExecutionLimit: string read parts[7] write parts[7];
    /// <summary>
    /// Controls how <c>Text</c> is parsed and emitted (standard 5-field, maxCron 5-8, or Quartz seconds-first).
    /// </summary>
    property Dialect: TmaxCronDialect read fDialect write fDialect;

    /// <summary>
    /// Gets or sets the cron text, respecting the current Dialect when reading or writing.
    /// </summary>
    property text: string read asString write setText;

    // resets all values to their defaults
    procedure reset;
  end;

  TCronPart = class(TObject)
  private type
    TDomItem = record
      fModifier: TCronDomModifier;
      fValue: Word;
    end;
    TDowItem = record
      fModifier: TCronDowModifier;
      fValue, fNth: Word;
    end;
    TMonthDays = set of 1..31;
  private
    FData: string;
    FValidFrom, FValidTo: word;
    fPartKind: TPartKind;
    fFullrange: boolean;
    fRange: array of word;
    FCount: integer;
    fNeedsParse: Boolean;
    fNoSpec: Boolean;
    fDomItems: TArray<TDomItem>;
    fDowItems: TArray<TDowItem>;
    fDowOneBased: Boolean;
    fHasBareDow: Boolean;
    fGeneration: Cardinal;
    fHashSeed: string;

    procedure Parse;
    procedure SetData(const Value: string);
    procedure ParsePart(const Value: string);
    function ResolveValueName(const s: string): string;
    Procedure Add2Range(Value: word);
    function FindInRange(Value: word; out index: integer): boolean;
    function TryPrevVal(const aValue: Word; out aResult: Word): Boolean;
    function HasSpecial: Boolean;
    function TryParseSpecialToken(const aToken: string; const aIsList: Boolean): Boolean;
    procedure AddDomItem(const aModifier: TCronDomModifier; const aValue: Word);
    procedure AddDowItem(const aModifier: TCronDowModifier; const aValue, aNth: Word);
    function TryParseDomSpecial(const aToken: string): Boolean;
    function TryParseDowSpecial(const aToken: string): Boolean;
    function NormalizeDowValue(const aValue: Integer): Integer;
    function Hash32(const aValue: string): Cardinal;
    function TryParseHashedToken(const aValue: string): Boolean;
    function GetLastDayOfMonth(const aYear, aMonth: Word): Word;
    function GetLastWeekdayOffsetOfMonth(const aYear, aMonth, aOffset: Word; out aDay: Word): Boolean;
    function GetLastWeekdayOfMonth(const aYear, aMonth: Word; out aDay: Word): Boolean;
    function GetNearestWeekdayTo(const aYear, aMonth, aDay: Word; out aNearestDay: Word): Boolean;
    function GetNthWeekdayOfMonth(const aYear, aMonth, aDow, aNth: Word; out aDay: Word): Boolean;
    function GetLastDowOfMonth(const aYear, aMonth, aDow: Word; out aDay: Word): Boolean;
    function TryGetDomSpecialDay(const aYear, aMonth: Word; const aItem: TDomItem;
      out aDay: Word): Boolean;
    function TryGetDowSpecialDay(const aYear, aMonth: Word; const aItem: TDowItem;
      out aDay: Word): Boolean;
    function DaysInField(const aYear, aMonth: Word): TMonthDays;
    function PushSpecialDay(var aDate: TDateTime): Boolean;
    function PushSpecialDayFrom(var aDate: TDateTime; const y, m, d: Word;
      const aDays: TMonthDays): Boolean;
    function PushDayOfMonthFrom(var aDate: TDateTime; const y, m, d, aNextDay: Word): Boolean;
    function PushDayOfWeekFrom(var aDate: TDateTime; const aDow, aNextDow: Word): Boolean;
    function DescribeDomItem(const aItem: TDomItem; const aInList: Boolean;
      const aTable: TCronLanguageTable): string;
    function DescribeFirstDomItem(const aTable: TCronLanguageTable): string;
    function HasModifierList: Boolean;
    function TryDescribeCadence(out aStart, aStep: Word): Boolean;
    function DescribeDays(const aAsCondition: Boolean; const aTable: TCronLanguageTable): string;

    function PushYear(var NextDate: TDateTime): boolean;
    function PushMonth(var NextDate: TDateTime): boolean;
    /// <summary>
    /// Advances NextDate to the next matching DOM, including special modifiers (L/W/LW).
    /// If the month-relative target already passed, we move to the next month and recompute.
    /// </summary>
    function PushDayOfMonth(var NextDate: TDateTime): boolean;
    /// <summary>
    /// Advances NextDate to the next matching DOW, including special modifiers (nL/n#k).
    /// If the month-relative target already passed, we move to the next month and recompute.
    /// </summary>
    function PushDayOfWeek(var NextDate: TDateTime): boolean;
    function PushHour(var NextDate: TDateTime): boolean;
    function PushMinute(var NextDate: TDateTime): boolean;
    function PushSecond(var NextDate: TDateTime): boolean;
    function GetFullrange: boolean;
  public
    constructor Create(aPartKind: TPartKind);
    destructor Destroy; override;

    procedure Clear;
    function NextVal(v: word): word;
    function IsAny: Boolean;
    function IsNoSpec: Boolean;
    function HasSpecialTokens: Boolean;
    function TryGetSingleValue(out aValue: Word): Boolean;
    function TryGetStep(out aStart, aStep: Word; out aCoversFullRange: Boolean): Boolean;
    function GetValues(out aValues: TWordArray): Boolean;
    function DescribeDomSpecial: string;

    property Data: string read FData write SetData;
    property PartKind: TPartKind read fPartKind;
    property Fullrange: boolean read GetFullrange;
  end;

  // this is a helper class to calculate and parse the schedule plan
  TCronSchedulePlan = class
  private type
    TSegments = TArray<TCronSchedulePlan>;
    TPartVersion = record
      fPart: TCronPart;
      fGeneration: Cardinal;
    end;
  private
    FSecond: TCronPart;
    FMinute: TCronPart;
    FHour: TCronPart;
    FMonth: TCronPart;
    FDayOfTheMonth: TCronPart;
    FDayOfTheWeek: TCronPart;
    FYear: TCronPart;
    fExecutionLimit: LongWord;
    fDayMatchMode: TmaxCronDayMatchMode;
    fDialect: TmaxCronDialect;
    fLastPlan: string;
    fHashSeed: string;
    fSegments, fExceptSegments: TSegments;
    fExceptPlan: string;
    fSearchMask: TArray<UInt64>;
    fFirstWord, fLastWord: Integer;
    fPartVersions: array[TPartKind] of TPartVersion;
    fMaskDayMode: TmaxCronDayMatchMode;
    fCoverageValid, fFullyCovered: Boolean;
    {$IFDEF MAXCRON_TESTS}
    fDayMaskBuildCount, fExclusionKeyCount: Integer;
    fEmissionWordVisits: Int64;
    {$ENDIF}

    function GetParts(PartKind: TPartKind): TCronPart;
    procedure SetDayOfTheMonth(const Value: TCronPart);
    procedure SetDayOfTheWeek(const Value: TCronPart);
    procedure SetHour(const Value: TCronPart);
    procedure SetMinute(const Value: TCronPart);
    procedure SetMonth(const Value: TCronPart);
    procedure SetParts(PartKind: TPartKind; const Value: TCronPart);
    procedure SetSecond(const Value: TCronPart);
    procedure SetYear(const Value: TCronPart);
    procedure SetDialect(const Value: TmaxCronDialect);
    procedure SetDayMatchMode(const aValue: TmaxCronDayMatchMode);
    procedure SetExceptPlan(const aValue: string);
    procedure ClearParts;
    procedure ParseSingle(const aPlan: string);
    function ParseSegment(const aSegment: string): TCronSchedulePlan;
    class procedure FreeSegments(var aSegments: TSegments); static;
    function DescribeSingle(const aTable: TCronLanguageTable): string;
    class function DescribeSegments(const aFirst: TCronSchedulePlan; const aRest: TSegments;
      const aTable: TCronLanguageTable; const aStartIndex: Integer = 0): string; static;
    function DescribeWithTable(const aTable: TCronLanguageTable): string;
    function RefreshSearchMask: Boolean;
    function StartExclusionQuery: Boolean;
    procedure RefreshCoverage;
    function CoversSegment(const aSegment: TCronSchedulePlan): Boolean;
    function SearchUnion(const aAnchor, aValidTo: TDateTime; const aForward: Boolean;
      out aDate: TDateTime): Boolean;
    function SearchUnexcluded(const aAnchor, aValidTo: TDateTime; const aForward: Boolean;
      out aDate: TDateTime): Boolean;
    function SingleFindNextFromCandidate(const aCandidate, aValidTo: TDateTime;
      out aNextDateTime: TDateTime): Boolean;
    function SingleFindPreviousScheduleDate(const aBaseDate: TDateTime;
      out aPreviousDateTime: TDateTime): Boolean;
    function UsesDayOr: Boolean;
    function DescribeTimeText(const aPreserveFieldList: Boolean; const aTable: TCronLanguageTable;
      out aIsFieldForm: Boolean): string;
    function DescribeComposed(const aPreserveFieldList: Boolean; const aTable: TCronLanguageTable): string;
    function PushDomDow(var NextDate: TDateTime): boolean;
    procedure ApplyDialectToParts;
    function HasPossibleDayOfMonth: Boolean;
    function FindNextFromCandidate(const aCandidate, aValidTo: TDateTime;
      out aNextDateTime: TDateTime): Boolean;
    function TryFindLastMatchingDay(const aYear, aMonth, aMaxDay: Word; out aDay: Word): Boolean;
    function CollectUnexcluded(const aLower, aLast: Int64; const aLimit: Integer;
      const aStore: Boolean; out aDates: TDates): Integer;
    function CollectBetween(const aStart, aEnd: TDateTime; const aLimit: Integer;
      const aStore: Boolean; out aDates: TDates): Integer;
  public
    Constructor Create;
    Destructor Destroy; override;

    procedure Parse(const CronPlan: string);
    procedure Clear;

    function FindNextScheduleDate(const aBaseDate: TDateTime;
      out aNextDateTime: TDateTime;
      const aValidFrom: TDateTime = 0;
      const aValidTo: TDateTime = 0): boolean;
    function GetNextOccurrences(const aCount: Integer; const aFromDate: TDateTime;
      out aDates: TDates; const aValidFrom: TDateTime = 0;
      const aValidTo: TDateTime = 0): Integer;
    /// Last occurrence strictly before aBaseDate; False sets the output to zero.
    function FindPreviousScheduleDate(const aBaseDate: TDateTime;
      out aPreviousDateTime: TDateTime): Boolean;
    /// Up to aCount occurrences, newest first. Nonpositive counts return an empty array.
    function GetPreviousOccurrences(const aCount: Integer; const aFromDate: TDateTime;
      out aDates: TDates): Integer;
    /// Occurrences in [aStart, aEnd), oldest first, truncated at aLimit.
    function GetOccurrencesBetween(const aStart, aEnd: TDateTime; out aDates: TDates;
      const aLimit: Integer = cCronQueryDefaultLimit): Integer;
    /// Count in [aStart, aEnd), saturating at aLimit. Queries ignore ExecutionLimit.
    function CountBetween(const aStart, aEnd: TDateTime;
      const aLimit: Integer = cCronQueryDefaultLimit): Integer;
    function HasOccurrenceBetween(const aStart, aEnd: TDateTime): Boolean;
    /// English description; equals Describe(clEnglish).
    function Describe: string; overload;
    function Describe(const aLanguage: TCronLanguage): string; overload;
    /// Language tag such as 'de', 'pt-BR' or 'zh_TW'; an unknown or empty tag gives English.
    function Describe(const aLanguageTag: string): string; overload;
    {$IFDEF MAXCRON_TESTS}
    function DescribeWithTableForTests(const aTable: TCronLanguageTable): string;
    {$ENDIF}

    property Second: TCronPart read FSecond write SetSecond;
    property Minute: TCronPart read FMinute write SetMinute;
    property Hour: TCronPart read FHour write SetHour;
    property Day_of_the_Month: TCronPart read FDayOfTheMonth write SetDayOfTheMonth;
    property Month: TCronPart read FMonth write SetMonth;
    property Day_of_the_Week: TCronPart read FDayOfTheWeek write SetDayOfTheWeek;
    property Year: TCronPart read FYear write SetYear;
    /// Individual parts select the fields of the first segment.
    property parts[PartKind: TPartKind]: TCronPart read GetParts write SetParts;
    property ExecutionLimit: LongWord read fExecutionLimit;
    property DayMatchMode: TmaxCronDayMatchMode read fDayMatchMode write SetDayMatchMode;
    {$IFDEF MAXCRON_TESTS}
    // Number of bitmaps built during the last exclusion query, including any rebuilt for output.
    property DayMaskBuildCountForTests: Integer read fDayMaskBuildCount;
    property ExclusionKeyCountForTests: Integer read fExclusionKeyCount;
    property EmissionWordVisitsForTests: Int64 read fEmissionWordVisits;
    {$ENDIF}
    /// Removes occurrences matching any segment of this text. An invalid assignment preserves the previous text.
    property ExceptPlan: string read fExceptPlan write SetExceptPlan;
    property Dialect: TmaxCronDialect read fDialect write SetDialect;
    property HashSeed: string read fHashSeed write fHashSeed;
  end;

/// Strips the trailing comment, splits at '|' and trims each segment.
function SplitCronPlanUnion(const aPlan: string): TArray<string>;

/// Floor / ceiling division for aDivisor > 0, including negative aValue.
function CronFloorDiv(const aValue, aDivisor: Int64): Int64;
function CronCeilDiv(const aValue, aDivisor: Int64): Int64;
/// Nearest millisecond to the exact value of aValue, ties to even, computed with integer
/// arithmetic on the Double's bits. NaN/<=0 => 0; >=2958466 days saturates.
function CronDateTimeToMs(const aValue: TDateTime): Int64;
function CronDateTimeToInstantUs(const aValue: TDateTime): TCronInstantUs;
/// Builds the same Double as EncodeDateTime for the decoded fields.
function CronMsToDateTime(const aMs: Int64): TDateTime;
function CronSecondToDateTime(const aSecond: Int64): TDateTime;
function CronInstantFloorSecond(const aValue: TCronInstantUs): Int64;
/// Display/persistence only: floors to whole milliseconds.
function CronInstantUsToDateTime(const aValue: TCronInstantUs): TDateTime;

function IsCronIntervalPlan(const aPlan: string): Boolean;
function TryParseCronIntervalPlan(const aPlan: string; out aResult: TCronIntervalPlan;
  out aError: string): Boolean;
function FormatCronIntervalPlan(const aPlan: TCronIntervalPlan): string;
function DescribeCronIntervalPlan(const aPlan: TCronIntervalPlan): string;

/// Canonical tag of a description language (re-exported from maxCron.Plan.Language).
function CronLanguageTag(const aLanguage: TCronLanguage): string;
/// Maps a language tag to a description language (re-exported from maxCron.Plan.Language).
function TryCronLanguageFromTag(const aTag: string; out aLanguage: TCronLanguage): Boolean;

implementation

uses
  {$IFDEF FPC}
  Classes, DateUtils, Math, StrUtils
  {$ELSE}
  System.Classes, System.DateUtils, System.Math, System.StrUtils
  {$ENDIF},
  maxCron.Internal.Text;

const
  cCronMaxLastDayOffset = 30;
  cCronMaskWordBits = 64;
  cCronMaskWords = cCronSecondsPerDay div cCronMaskWordBits;
  // Describe phrases live in maxCron.Plan.Language; clock lists of 2..6 times use these texts.
  cDescribeClockLists: array[2..6] of TCronText = (
    ctClockList2, ctClockList3, ctClockList4, ctClockList5, ctClockList6);

function CronLanguageTag(const aLanguage: TCronLanguage): string;
begin
  Result := maxCron.Plan.Language.CronLanguageTag(aLanguage);
end;

function TryCronLanguageFromTag(const aTag: string; out aLanguage: TCronLanguage): Boolean;
begin
  Result := maxCron.Plan.Language.TryCronLanguageFromTag(aTag, aLanguage);
end;

function FormatCountText(const aTable: TCronLanguageTable; const aText: TCronCountText; const aCount: Word;
  const aArg1, aArg2: string): string;
begin
  Result := Format(aTable.Counts[aText][CronPluralCategory(aTable.PluralRule, aCount)],
    [CronIntToStr(aCount), aArg1, aArg2]);
end;

function FormatDayNumber(const aTable: TCronLanguageTable; const aDay: Word): string;
begin
  if aDay = 1 then
    Result := Format(aTable.Texts[ctDayNumberFirst], [CronIntToStr(aDay)])
  else
    Result := Format(aTable.Texts[ctDayNumber], [CronIntToStr(aDay)]);
end;

function ParseCronInteger(const s: string): Integer;
begin
  if not CronTryStrToInt(s, Result) then
    raise Exception.Create('Invalid cron token');
end;

// Preserve the diagnostics for negative operands that were already invalid.
function IsNegativeDecimalInRange(const s: string; const aMin, aMax: UInt64): Boolean;
var
  i: Integer;
  lDigit, lMagnitude: UInt64;
begin
  if (Length(s) < 2) or (s[1] <> '-') then
    Exit(False);

  lMagnitude := 0;
  for i := 2 to Length(s) do
  begin
    if not CharInSet(s[i], ['0'..'9']) then
      Exit(False);
    lDigit := Ord(s[i]) - Ord('0');
    if lMagnitude > (aMax - lDigit) div 10 then
      Exit(False);
    lMagnitude := lMagnitude * 10 + lDigit;
  end;
  Result := lMagnitude >= aMin;
end;

function ParseCronStep(const s: string): Integer;
begin
  if IsNegativeDecimalInRange(s, 0, UInt64(High(Integer)) + 1) then
    raise Exception.Create('Invalid cron step');
  Result := ParseCronInteger(s);
  if Result = 0 then
    raise Exception.Create('Invalid cron step');
end;

function CronFloorDiv(const aValue, aDivisor: Int64): Int64;
begin
  Result := aValue div aDivisor;
  if (aValue < 0) and (aValue mod aDivisor <> 0) then
    Dec(Result);
end;

function CronCeilDiv(const aValue, aDivisor: Int64): Int64;
begin
  Result := aValue div aDivisor;
  if (aValue > 0) and (aValue mod aDivisor <> 0) then
    Inc(Result);
end;

function CronDateTimeToMs(const aValue: TDateTime): Int64;
const
  cMantissaMask: UInt64 = $000FFFFFFFFFFFFF;
  cHiddenBit: UInt64 = $0010000000000000;
  // 86400000 = 84375 * 2^10; the power of two is folded into the binary exponent.
  cMsPerDayOddFactor = 84375;
  cLowBits = 20;
  cLowMask: UInt64 = $FFFFF;
var
  lBits, lMantissa, lHigh, lLow, lQuotient, lRemainder, lHalf: UInt64;
  lExponent, lShift: Integer;
begin
  // IsNan first: an ordered comparison with NaN raises EInvalidOp under default FPC float masks.
  if IsNan(aValue) or not (aValue > 0) then
    Exit(0);
  if aValue >= 2958466 then
    Exit(Int64(2958466) * cCronMsPerDay);
  // Exact by construction: aValue = lMantissa * 2^(lExponent - 1075), so
  // aValue * 86400000 = lMantissa * 84375 / 2^lShift with lShift = 1065 - lExponent.
  // Below 2^22 days lExponent <= 1044, hence lShift >= 21. No Double rounding takes part.
  Move(aValue, lBits, SizeOf(lBits));
  lExponent := Integer((lBits shr 52) and $7FF);
  lMantissa := lBits and cMantissaMask;
  if lExponent = 0 then
    lExponent := 1
  else
    lMantissa := lMantissa or cHiddenBit;
  lShift := 1065 - lExponent;
  // Product P = lMantissa * 84375 < 2^70, split as P = lHigh * 2^20 + lLow with lLow < 2^20.
  lHigh := (lMantissa shr cLowBits) * cMsPerDayOddFactor;
  lLow := (lMantissa and cLowMask) * cMsPerDayOddFactor;
  lHigh := lHigh + (lLow shr cLowBits);
  lLow := lLow and cLowMask;
  lShift := lShift - cLowBits;
  // lHigh < 2^51: from lShift > 52 on, P < 2^70 < 2^(lShift + 19) = half a millisecond.
  if lShift > 52 then
    Exit(0);
  lQuotient := lHigh shr lShift;
  // Exact remainder P - lQuotient * 2^(lShift + 20) = lRemainder * 2^20 + lLow; half = lHalf * 2^20.
  lRemainder := lHigh and ((UInt64(1) shl lShift) - 1);
  lHalf := UInt64(1) shl (lShift - 1);
  if (lRemainder > lHalf) or ((lRemainder = lHalf) and ((lLow <> 0) or ((lQuotient and 1) <> 0))) then
    Inc(lQuotient);
  Result := Int64(lQuotient);
end;

function CronDateTimeToInstantUs(const aValue: TDateTime): TCronInstantUs;
begin
  Result := CronDateTimeToMs(aValue) * cCronUsPerMs;
end;

function CronMsToDateTime(const aMs: Int64): TDateTime;
var
  lDay, lMsOfDay: Int64;
  lTime: Double;
begin
  lDay := CronFloorDiv(aMs, cCronMsPerDay);
  lMsOfDay := aMs - lDay * cCronMsPerDay;
  lTime := lMsOfDay / 86400000.0;
  Result := lDay + lTime;
end;

function CronSecondToDateTime(const aSecond: Int64): TDateTime;
begin
  Result := CronMsToDateTime(aSecond * cCronMsPerSecond);
end;

function CronInstantFloorSecond(const aValue: TCronInstantUs): Int64;
begin
  Result := CronFloorDiv(aValue, cCronUsPerSecond);
end;

function CronInstantUsToDateTime(const aValue: TCronInstantUs): TDateTime;
begin
  Result := CronMsToDateTime(CronFloorDiv(aValue, cCronUsPerMs));
end;

const
  // 3000-12-31 as a TDateTime day number; the year field accepts 1900..3000.
  cLastSearchDay = 402133;

const
  OneMinute = 1 / 24 / 60;
  OneSecond = OneMinute / 60;
  OneHour = 1 / 24;

const
  DayNames: array [1 .. 7] of string = (
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun');

const
  MonthNames: array [1 .. 12] of string = (
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec');


function StripCronComment(const aValue: string): string;
var
  i: Integer;
begin
  Result := aValue;
  for i := 1 to Length(Result) do
    if (Result[i] = '#') and ((i = 1) or (Result[i - 1] <= ' ')) then
    begin
      Result := Copy(Result, 1, i - 1);
      Break;
    end;
  Result := TrimRight(Result);
end;

function SplitStrippedCronPlan(const aText: string): TArray<string>;
var
  i, lCount, lStart, lIndex: Integer;
begin
  lCount := 1;
  for i := 1 to Length(aText) do
    if aText[i] = '|' then
      Inc(lCount);
  Result := nil;
  SetLength(Result, lCount);
  lStart := 1;
  lIndex := 0;
  for i := 1 to Length(aText) do
    if aText[i] = '|' then
    begin
      Result[lIndex] := Trim(Copy(aText, lStart, i - lStart));
      Inc(lIndex);
      lStart := i + 1;
    end;
  Result[lIndex] := Trim(Copy(aText, lStart, MaxInt));
end;

function SplitCronPlanUnion(const aPlan: string): TArray<string>;
begin
  Result := SplitStrippedCronPlan(StripCronComment(aPlan));
end;

function IsCronIntervalSegment(const s: string): Boolean;
begin
  Result := CronSameTextAscii(Copy(s, 1, 6), '@every') and
    ((Length(s) = 6) or ((Length(s) > 6) and (s[7] <= ' ')));
end;

function IsCronIntervalPlan(const aPlan: string): Boolean;
var
  s, lSegment: string;
begin
  s := Trim(StripCronComment(aPlan));
  if Pos('|', s) = 0 then
    Exit(IsCronIntervalSegment(s));
  for lSegment in SplitStrippedCronPlan(s) do
    if IsCronIntervalSegment(lSegment) then
      Exit(True);
  Result := False;
end;

function ReadIntervalNumber(const aText: string; var aPosition: Integer;
  out aValue: Int64; out aOverflow: Boolean): Boolean;
var
  lStart, lDigit: Integer;
begin
  lStart := aPosition;
  aValue := 0;
  aOverflow := False;
  while (aPosition <= Length(aText)) and CharInSet(aText[aPosition], ['0'..'9']) do
  begin
    lDigit := Ord(aText[aPosition]) - Ord('0');
    if aValue > (Int64(High(Cardinal)) - lDigit) div 10 then
      aOverflow := True
    else if not aOverflow then
      aValue := aValue * 10 + lDigit;
    Inc(aPosition);
  end;
  Result := aPosition > lStart;
end;

procedure SkipIntervalWhitespace(const aText: string; var aPosition: Integer);
begin
  while (aPosition <= Length(aText)) and (aText[aPosition] <= ' ') do
    Inc(aPosition);
end;

function ReadIntervalWord(const aText: string; var aPosition: Integer): string;
var
  lStart: Integer;
begin
  lStart := aPosition;
  while (aPosition <= Length(aText)) and (aText[aPosition] > ' ') do
    Inc(aPosition);
  Result := Copy(aText, lStart, aPosition - lStart);
end;

function TryParseCronIntervalPlan(const aPlan: string; out aResult: TCronIntervalPlan;
  out aError: string): Boolean;
var
  s, lWord: string;
  lPosition: Integer;
  lValue, lFactor, lLimit: Int64;
  lOverflow, lLimitOverflow: Boolean;
begin
  aResult := Default(TCronIntervalPlan);
  aError := cIntervalPlanInvalid;
  Result := False;
  if not IsCronIntervalPlan(aPlan) then Exit;
  s := CronLowerAscii(Trim(StripCronComment(aPlan)));
  if Pos('|', s) > 0 then
    Exit;
  lPosition := 7;
  SkipIntervalWhitespace(s, lPosition);
  if not ReadIntervalNumber(s, lPosition, lValue, lOverflow) then Exit;
  SkipIntervalWhitespace(s, lPosition);
  lWord := ReadIntervalWord(s, lPosition);
  if lWord = 'ms' then lFactor := 1
  else if lWord = 's' then lFactor := 1000
  else if lWord = 'm' then lFactor := 60000
  else if lWord = 'h' then lFactor := 3600000
  else Exit;
  SkipIntervalWhitespace(s, lPosition);
  lWord := ReadIntervalWord(s, lPosition);
  if (lWord = 'fixed-rate') or (lWord = 'fixed-delay') then
  begin
    aResult.FixedDelay := lWord = 'fixed-delay';
    SkipIntervalWhitespace(s, lPosition);
    lWord := ReadIntervalWord(s, lPosition);
  end;
  lLimit := 0;
  lLimitOverflow := False;
  if lWord = 'limit' then
  begin
    SkipIntervalWhitespace(s, lPosition);
    if not ReadIntervalNumber(s, lPosition, lLimit, lLimitOverflow) then Exit;
    // Require whitespace or end after the numeric limit.
    if (lPosition <= Length(s)) and (s[lPosition] > ' ') then Exit;
    SkipIntervalWhitespace(s, lPosition);
    lWord := ReadIntervalWord(s, lPosition);
  end;
  if lWord <> '' then Exit;
  if lOverflow or lLimitOverflow or (lValue = 0) or
    (lValue > Int64(High(Cardinal)) div lFactor) then
  begin
    aResult := Default(TCronIntervalPlan);
    aError := cIntervalPlanOutOfRange;
    Exit;
  end;
  aResult.IntervalMs := Cardinal(lValue * lFactor);
  aResult.ExecutionLimit := LongWord(lLimit);
  aError := '';
  Result := True;
end;

function IntervalUnit(const aIntervalMs: Cardinal; out aValue: Cardinal): string;
begin
  if aIntervalMs = 0 then
    raise Exception.Create(cIntervalPlanOutOfRange);
  if aIntervalMs mod 3600000 = 0 then
  begin
    aValue := aIntervalMs div 3600000; Result := 'h';
  end else if aIntervalMs mod 60000 = 0 then
  begin
    aValue := aIntervalMs div 60000; Result := 'm';
  end else if aIntervalMs mod 1000 = 0 then
  begin
    aValue := aIntervalMs div 1000; Result := 's';
  end else begin
    aValue := aIntervalMs; Result := 'ms';
  end;
end;

function FormatCronIntervalPlan(const aPlan: TCronIntervalPlan): string;
var
  lValue: Cardinal;
  lUnit: string;
begin
  lUnit := IntervalUnit(aPlan.IntervalMs, lValue);
  Result := '@every ' + CronUIntToStr(lValue) + lUnit;
  if aPlan.FixedDelay then Result := Result + ' fixed-delay';
  if aPlan.ExecutionLimit <> 0 then Result := Result + ' limit ' + CronUIntToStr(aPlan.ExecutionLimit);
end;

function DescribeCronIntervalPlan(const aPlan: TCronIntervalPlan): string;
var
  lValue: Cardinal;
  lUnit: string;
begin
  lUnit := IntervalUnit(aPlan.IntervalMs, lValue);
  if lUnit = 'ms' then lUnit := 'millisecond'
  else if lUnit = 's' then lUnit := 'second'
  else if lUnit = 'm' then lUnit := 'minute'
  else lUnit := 'hour';
  if lValue = 1 then Result := 'Every ' + lUnit
  else Result := 'Every ' + CronUIntToStr(lValue) + ' ' + lUnit + 's';
  if aPlan.FixedDelay then Result := Result + ' (fixed delay)';
end;


function NormalizeCommaWhitespace(const aValue: string): string;
var
  i: Integer;
  lResult: string;
  c: Char;
  lSkipWhitespace: Boolean;
begin
  lResult := '';
  lSkipWhitespace := False;
  for i := 1 to Length(aValue) do
  begin
    c := aValue[i];
    if lSkipWhitespace and (c <= ' ') then
      Continue;

    if c = ',' then
    begin
      while (Length(lResult) > 0) and (lResult[Length(lResult)] <= ' ') do
        Delete(lResult, Length(lResult), 1);
      lResult := lResult + c;
      lSkipWhitespace := True;
      Continue;
    end;

    lSkipWhitespace := False;
    lResult := lResult + c;
  end;
  Result := lResult;
end;

function TryApplyCronMacro(const aValue: string; var aPlan: TPlan): Boolean;
var
  lMacro: string;
begin
  lMacro := Trim(CronLowerAscii(aValue));
  if (lMacro = '@yearly') or (lMacro = '@annually') then
  begin
    aPlan.Minute := '0';
    aPlan.Hour := '0';
    aPlan.DayOfTheMonth := '1';
    aPlan.Month := '1';
    aPlan.DayOfTheWeek := '*';
    Exit(True);
  end;

  if lMacro = '@monthly' then
  begin
    aPlan.Minute := '0';
    aPlan.Hour := '0';
    aPlan.DayOfTheMonth := '1';
    aPlan.Month := '*';
    aPlan.DayOfTheWeek := '*';
    Exit(True);
  end;

  if lMacro = '@weekly' then
  begin
    aPlan.Minute := '0';
    aPlan.Hour := '0';
    aPlan.DayOfTheMonth := '*';
    aPlan.Month := '*';
    if aPlan.Dialect = cdQuartzSecondsFirst then
      aPlan.DayOfTheWeek := '1'
    else
      aPlan.DayOfTheWeek := '0';
    Exit(True);
  end;

  if (lMacro = '@daily') or (lMacro = '@midnight') then
  begin
    aPlan.Minute := '0';
    aPlan.Hour := '0';
    aPlan.DayOfTheMonth := '*';
    aPlan.Month := '*';
    aPlan.DayOfTheWeek := '*';
    Exit(True);
  end;

  if lMacro = '@hourly' then
  begin
    aPlan.Minute := '0';
    aPlan.Hour := '*';
    aPlan.DayOfTheMonth := '*';
    aPlan.Month := '*';
    aPlan.DayOfTheWeek := '*';
    Exit(True);
  end;

  if lMacro = '@reboot' then
  begin
    if aPlan.Dialect <> cdMaxCron then
      Exit(False);
    aPlan.Minute := '*';
    aPlan.Hour := '*';
    aPlan.DayOfTheMonth := '*';
    aPlan.Month := '*';
    aPlan.DayOfTheWeek := '*';
    aPlan.Year := '*';
    aPlan.Second := '*';
    aPlan.ExecutionLimit := '1';
    Exit(True);
  end;

  Result := False;
end;

{ TCronSchedulePlan }

class procedure TCronSchedulePlan.FreeSegments(var aSegments: TSegments);
var
  lSegment: TCronSchedulePlan;
begin
  for lSegment in aSegments do
    lSegment.Free;
  aSegments := nil;
end;

procedure TCronSchedulePlan.Clear;
begin
  FreeSegments(fSegments);
  ClearParts;
end;

procedure TCronSchedulePlan.ClearParts;
var
  pk: TPartKind;
begin
  fExecutionLimit := 0;
  for pk := Low(TPartKind) to High(TPartKind) do
    parts[pk].Clear;
end;

constructor TCronSchedulePlan.Create;
var
  pk: TPartKind;
begin
  inherited;

  fDayMatchMode := TmaxCronDayMatchMode.dmAnd;
  fDialect := cdMaxCron;
  fLastPlan := '';
  fHashSeed := '';
  for pk := Low(TPartKind) to High(TPartKind) do
    parts[pk] := TCronPart.Create(pk);
  ApplyDialectToParts;
end;

destructor TCronSchedulePlan.Destroy;
var
  pk: TPartKind;
begin
  FreeSegments(fSegments);
  FreeSegments(fExceptSegments);
  for pk := Low(TPartKind) to High(TPartKind) do
    parts[pk].Free;
  inherited;
end;

function TCronSchedulePlan.HasPossibleDayOfMonth: Boolean;
var
  lMode: TmaxCronDayMatchMode;

  function HasLeapYearInRange: Boolean;
  var
    i: Integer;
    y: Word;
  begin
    if FYear.Fullrange then
      Exit(True);
    Result := False;
    for i := 0 to FYear.FCount - 1 do
    begin
      y := FYear.fRange[i];
      if IsLeapYear(y) then
        Exit(True);
    end;
  end;

  function MaxDaysForMonth(const aMonth: Word): Word;
  begin
    case aMonth of
      2:
        if HasLeapYearInRange then
          Result := 29
        else
          Result := 28;
      4, 6, 9, 11:
        Result := 30;
    else
      Result := 31;
    end;
  end;

  function HasValidDomForMonth(const aMonth: Word): Boolean;
  var
    i: Integer;
    lMax: Word;
    lVal: Word;
  begin
    if FDayOfTheMonth.fFullrange then
      Exit(True);
    if FDayOfTheMonth.FCount = 0 then
      Exit(False);
    lMax := MaxDaysForMonth(aMonth);
    for i := 0 to FDayOfTheMonth.FCount - 1 do
    begin
      lVal := FDayOfTheMonth.fRange[i];
      if (lVal >= 1) and (lVal <= lMax) then
        Exit(True);
    end;
    Result := False;
  end;

  function HasDomInAllowedMonths: Boolean;
  var
    i: Integer;
    lMonth: Word;
  begin
    if FDayOfTheMonth.fFullrange then
      Exit(True);
    if FMonth.fFullrange then
    begin
      for lMonth := 1 to 12 do
        if HasValidDomForMonth(lMonth) then
          Exit(True);
      Exit(False);
    end;
    if FMonth.FCount = 0 then
      Exit(False);
    for i := 0 to FMonth.FCount - 1 do
    begin
      lMonth := FMonth.fRange[i];
      if HasValidDomForMonth(lMonth) then
        Exit(True);
    end;
    Result := False;
  end;
begin
  lMode := fDayMatchMode;
  if lMode = TmaxCronDayMatchMode.dmDefault then
    lMode := TmaxCronDayMatchMode.dmAnd;
  if (not FDayOfTheMonth.Fullrange) and (not FDayOfTheMonth.HasSpecial) and
    ((lMode = TmaxCronDayMatchMode.dmAnd) or FDayOfTheWeek.Fullrange) then
    if not HasDomInAllowedMonths then
      Exit(False);

  Result := True;
end;

function TCronSchedulePlan.SingleFindNextFromCandidate(const aCandidate, aValidTo: TDateTime;
  out aNextDateTime: TDateTime): Boolean;
var
  lValidToMs: Int64;
begin
  Result := False;
  aNextDateTime := aCandidate;
  lValidToMs := CronDateTimeToMs(aValidTo);
  if not HasPossibleDayOfMonth then
    Exit(False);

  while True do
  begin
    if (aValidTo > 0) and (CronDateTimeToMs(aNextDateTime) > lValidToMs) then
      Exit(false);



    // year
    if not FYear.PushYear(aNextDateTime) then
      Exit;

    if FMonth.PushMonth(aNextDateTime) then
      if PushDomDow(aNextDateTime) then
        if FHour.PushHour(aNextDateTime) then
          if FMinute.PushMinute(aNextDateTime) then
            if FSecond.PushSecond(aNextDateTime) then
            begin
              Exit((aValidTo <= 0) or (CronDateTimeToMs(aNextDateTime) <= lValidToMs));
            end;

  end;
end;

procedure DecodeSearchClock(const aStamp: TTimeStamp; out h, m, s, ms: Word);
var
  lSeconds: Integer;
begin
  // Date and clock must come from the same RTL millisecond normalization.
  lSeconds := aStamp.Time div MSecsPerSec;
  h := lSeconds div SecsPerHour;
  m := (lSeconds div SecsPerMin) mod MinsPerHour;
  s := lSeconds mod SecsPerMin;
  ms := aStamp.Time mod MSecsPerSec;
end;

procedure DecodeSearchClockMs(const aMs: Int64; out h, m, s, ms: Word);
var
  lSeconds: Integer;
begin
  // Date and clock must come from the same canonical millisecond normalization.
  lSeconds := (aMs mod cCronMsPerDay) div MSecsPerSec;
  h := lSeconds div SecsPerHour;
  m := (lSeconds div SecsPerMin) mod MinsPerHour;
  s := lSeconds mod SecsPerMin;
  ms := aMs mod MSecsPerSec;
end;

function TCronSchedulePlan.FindNextScheduleDate(const aBaseDate: TDateTime;
  out aNextDateTime: TDateTime;
  const aValidFrom,
  aValidTo: TDateTime): boolean;
var
  lStartDate: TDateTime;
  lStartMs, lValidFromMs: Int64;
  h, m, s, ms: word;
begin
  lStartMs := CronDateTimeToMs(aBaseDate);
  lValidFromMs := CronDateTimeToMs(aValidFrom);
  if (lValidFromMs > lStartMs) and (lValidFromMs mod cCronMsPerSecond = 0) then
    // ValidFrom is inclusive; the original base remains strictly exclusive.
    lStartDate := CronSecondToDateTime(lValidFromMs div cCronMsPerSecond)
  else begin
    lStartMs := Max(lStartMs, lValidFromMs);
    DecodeSearchClockMs(lStartMs, h, m, s, ms);
    lStartDate := CronFloorDiv(lStartMs, cCronMsPerDay);
    // Keep ordinary result bytes, but carry midnight as an integer day first.
    if (h = 23) and (m = 59) and (s = 59) then
      lStartDate := lStartDate + 1
    else
      lStartDate := lStartDate + EncodeTime(h, m, s, 0) + OneSecond;
  end;

  Result := FindNextFromCandidate(lStartDate, aValidTo, aNextDateTime);
end;

function QuerySerial(const aDate: TDateTime): Int64;
begin
  Result := CronFloorDiv(CronDateTimeToMs(aDate), cCronMsPerSecond);
end;

function TCronSchedulePlan.RefreshSearchMask: Boolean;
var
  pk: TPartKind;
  lPart: TCronPart;
  h, m, s: Word;
  lHours: set of 0..23;
  lMinutes, lSeconds: set of 0..59;
  lSecondOfDay, lWord: Integer;
begin
  Result := (Length(fSearchMask) = 0) or (fMaskDayMode <> fDayMatchMode);
  for pk := Low(TPartKind) to High(TPartKind) do
  begin
    lPart := parts[pk];
    if (fPartVersions[pk].fPart <> lPart) or (fPartVersions[pk].fGeneration <> lPart.fGeneration) then
      Result := True;
  end;
  if not Result then
    Exit;

  lHours := [];
  lMinutes := [];
  lSeconds := [];
  for h := 0 to 23 do
    if Hour.NextVal(h) = h then
      Include(lHours, h);
  for m := 0 to 59 do
    if Minute.NextVal(m) = m then
      Include(lMinutes, m);
  for s := 0 to 59 do
    if Second.NextVal(s) = s then
      Include(lSeconds, s);

  SetLength(fSearchMask, cCronMaskWords);
  FillChar(fSearchMask[0], cCronMaskWords * SizeOf(UInt64), 0);
  for h in lHours do
    for m in lMinutes do
      for s in lSeconds do
      begin
        lSecondOfDay := h * SecsPerHour + m * SecsPerMin + s;
        lWord := lSecondOfDay div cCronMaskWordBits;
        fSearchMask[lWord] := fSearchMask[lWord] or (UInt64(1) shl (lSecondOfDay mod cCronMaskWordBits));
      end;
  fFirstWord := 0;
  while (fFirstWord < cCronMaskWords) and (fSearchMask[fFirstWord] = 0) do
    Inc(fFirstWord);
  fLastWord := cCronMaskWords - 1;
  while (fLastWord >= fFirstWord) and (fSearchMask[fLastWord] = 0) do
    Dec(fLastWord);

  for pk := Low(TPartKind) to High(TPartKind) do
  begin
    lPart := parts[pk];
    fPartVersions[pk].fPart := lPart;
    fPartVersions[pk].fGeneration := lPart.fGeneration;
  end;
  fMaskDayMode := fDayMatchMode;
end;

function TCronSchedulePlan.CoversSegment(const aSegment: TCronSchedulePlan): Boolean;

  function CoversPart(const aKind: TPartKind; const aLow, aHigh: Word): Boolean;
  var
    lIncluded, lExcluded: TCronPart;
    v: Word;
  begin
    lIncluded := aSegment.parts[aKind];
    lExcluded := parts[aKind];
    if lExcluded.IsAny then
      Exit(True);
    for v := aLow to aHigh do
      if (lIncluded.NextVal(v) = v) and (lExcluded.NextVal(v) <> v) then
        Exit(False);
    Result := True;
  end;

var
  i: Integer;
begin
  for i := aSegment.fFirstWord to aSegment.fLastWord do
    if (aSegment.fSearchMask[i] and not fSearchMask[i]) <> 0 then
      Exit(False);
  if not CoversPart(ckYear, 1900, 3000) or not CoversPart(ckMonth, 1, 12) then
    Exit(False);
  if Day_of_the_Month.IsAny and Day_of_the_Week.IsAny then
    Exit(True);
  Result := (fDayMatchMode <> dmOr) and
    not Day_of_the_Month.HasSpecial and not Day_of_the_Week.HasSpecial and
    not aSegment.Day_of_the_Month.HasSpecial and not aSegment.Day_of_the_Week.HasSpecial and
    CoversPart(ckDayOfTheMonth, 1, 31) and CoversPart(ckDayOfTheWeek, 0, 6);
end;

procedure TCronSchedulePlan.RefreshCoverage;
var
  lChanged: Boolean;
  lSegment: TCronSchedulePlan;

  function IsCovered(const aIncluded: TCronSchedulePlan): Boolean;
  var
    lExcluded: TCronSchedulePlan;
  begin
    for lExcluded in fExceptSegments do
      if lExcluded.CoversSegment(aIncluded) then
        Exit(True);
    Result := False;
  end;

begin
  lChanged := RefreshSearchMask;
  for lSegment in fSegments do
    if lSegment.RefreshSearchMask then
      lChanged := True;
  for lSegment in fExceptSegments do
    if lSegment.RefreshSearchMask then
      lChanged := True;
  if fCoverageValid and not lChanged then
    Exit;
  fFullyCovered := IsCovered(Self);
  if fFullyCovered then
    for lSegment in fSegments do
      if not IsCovered(lSegment) then
      begin
        fFullyCovered := False;
        Break;
      end;
  fCoverageValid := True;
end;

function TCronSchedulePlan.SearchUnion(const aAnchor, aValidTo: TDateTime; const aForward: Boolean;
  out aDate: TDateTime): Boolean;
var
  lSegment: TCronSchedulePlan;
  lBestMs: Int64;
  lFound: Boolean;

  procedure Consider(const aSegment: TCronSchedulePlan);
  var
    lCandidate: TDateTime;
    lCandidateMs: Int64;
  begin
    if aForward then
    begin
      if not aSegment.SingleFindNextFromCandidate(aAnchor, aValidTo, lCandidate) then
        Exit;
    end else if not aSegment.SingleFindPreviousScheduleDate(aAnchor, lCandidate) then
      Exit;
    lCandidateMs := CronDateTimeToMs(lCandidate);
    if not lFound or (aForward and (lCandidateMs < lBestMs)) or
      (not aForward and (lCandidateMs > lBestMs)) then
    begin
      lFound := True;
      lBestMs := lCandidateMs;
      aDate := lCandidate;
    end;
  end;

begin
  lFound := False;
  lBestMs := 0;
  aDate := 0;
  Consider(Self);
  for lSegment in fSegments do
    Consider(lSegment);
  Result := lFound;
end;

type
  TDaySummary = record
    fFirst, fLast, fCount: Integer;
  end;

  TEmission = record
    fDayStart: Int64;
    fFirst, fLast, fTake, fOffset: Integer;
    fKey: Word;
  end;

  TExclusionQuery = class
  private type
    TBranch = record
      fPlan: TCronSchedulePlan;
      fDays: TCronPart.TMonthDays;
    end;
  private
    {$IFDEF MAXCRON_TESTS}
    fOwner: TCronSchedulePlan;
    {$ENDIF}
    fBranches: TArray<TBranch>;
    fIncludedCount: Integer;
    fMonthStart, fMonthEnd: Integer;
    fIncludedDays: TCronPart.TMonthDays;
    fKey: Word;
    fBitmapKey: Integer;
    fSummaries: TArray<TDaySummary>;
    fBitmap: array[0..cCronMaskWords - 1] of UInt64;
    fFirstWord, fLastWord: Integer;
    fEmissionWords: array[0..cCronMaskWords - 1] of Word;
    fEmissionWordCount: Integer;
    procedure PrepareMonth(const aDay: Integer);
    function BranchActive(const aIndex: Integer): Boolean;
    procedure EnsureBitmap;
    function SummarizeBitmap: TDaySummary;
    function ClippedWord(const aWord, aFirst, aLast: Integer): UInt64;
  public
    constructor Create(const aOwner: TCronSchedulePlan);
    function SelectDay(const aDay: Integer): TDaySummary;
    function FindSecond(const aSummary: TDaySummary; const aFirst, aLast: Integer;
      const aForward: Boolean; out aSecond: Integer): Boolean;
    function CountDay(const aSummary: TDaySummary; const aFirst, aLast: Integer): Integer;
    procedure AppendDay(const aDayStart: Int64; const aFirst, aLast, aCount: Integer;
      var aDates: TDates; var aOffset: Integer);
    procedure WriteEmissions(const aEmissions: TArray<TEmission>; const aCount: Integer;
      var aDates: TDates);
  end;

function FirstSetBit(aWord: UInt64): Integer;
begin
  Result := 0;
  if Cardinal(aWord) = 0 then
  begin
    Inc(Result, 32);
    aWord := aWord shr 32;
  end;
  if Word(aWord) = 0 then
  begin
    Inc(Result, 16);
    aWord := aWord shr 16;
  end;
  if Byte(aWord) = 0 then
  begin
    Inc(Result, 8);
    aWord := aWord shr 8;
  end;
  while (aWord and 1) = 0 do
  begin
    Inc(Result);
    aWord := aWord shr 1;
  end;
end;

function LastSetBit(aWord: UInt64): Integer;
begin
  Result := 0;
  if (aWord shr 32) <> 0 then
  begin
    Inc(Result, 32);
    aWord := aWord shr 32;
  end;
  if (aWord shr 16) <> 0 then
  begin
    Inc(Result, 16);
    aWord := aWord shr 16;
  end;
  if (aWord shr 8) <> 0 then
  begin
    Inc(Result, 8);
    aWord := aWord shr 8;
  end;
  while aWord > 1 do
  begin
    Inc(Result);
    aWord := aWord shr 1;
  end;
end;

function CountSetBits(aWord: UInt64): Integer;
begin
  // Add bit counts in parallel within each pair, nibble and byte.
  aWord := aWord - ((aWord shr 1) and UInt64($5555555555555555));
  aWord := (aWord and UInt64($3333333333333333)) + ((aWord shr 2) and UInt64($3333333333333333));
  aWord := (aWord + (aWord shr 4)) and UInt64($0F0F0F0F0F0F0F0F);
  aWord := aWord + (aWord shr 8);
  aWord := aWord + (aWord shr 16);
  aWord := aWord + (aWord shr 32);
  Result := Integer(aWord and $7F);
end;

constructor TExclusionQuery.Create(const aOwner: TCronSchedulePlan);
var
  i: Integer;
begin
  inherited Create;
  {$IFDEF MAXCRON_TESTS}
  fOwner := aOwner;
  {$ENDIF}
  fIncludedCount := Length(aOwner.fSegments) + 1;
  SetLength(fBranches, fIncludedCount + Length(aOwner.fExceptSegments));
  fBranches[0].fPlan := aOwner;
  for i := 0 to High(aOwner.fSegments) do
    fBranches[i + 1].fPlan := aOwner.fSegments[i];
  for i := 0 to High(aOwner.fExceptSegments) do
    fBranches[i + fIncludedCount].fPlan := aOwner.fExceptSegments[i];
  Assert(Length(fBranches) <= cCronExceptPlanMaxSegments);
  SetLength(fSummaries, 1 shl Length(fBranches));
  for i := 0 to High(fSummaries) do
    fSummaries[i].fCount := -1;
  fBitmapKey := -1;
end;

procedure TExclusionQuery.PrepareMonth(const aDay: Integer);
var
  y, m, d: Word;
  lPlan: TCronSchedulePlan;
  lDom, lDow: TCronPart.TMonthDays;
  i: Integer;
begin
  DecodeDate(aDay, y, m, d);
  fMonthStart := aDay - d + 1;
  fMonthEnd := fMonthStart + DaysInAMonth(y, m) - 1;
  fIncludedDays := [];
  for i := 0 to High(fBranches) do
  begin
    lPlan := fBranches[i].fPlan;
    fBranches[i].fDays := [];
    if (lPlan.fFirstWord > lPlan.fLastWord) or (lPlan.FYear.NextVal(y) <> y) or
      (lPlan.FMonth.NextVal(m) <> m) then
      Continue;
    // Use the same calendar field membership as the single-segment searches.
    // Evaluate calendar fields once per branch and month, then test the day bit.
    lDom := lPlan.FDayOfTheMonth.DaysInField(y, m);
    lDow := lPlan.FDayOfTheWeek.DaysInField(y, m);
    if lPlan.UsesDayOr then
      fBranches[i].fDays := lDom + lDow
    else
      fBranches[i].fDays := lDom * lDow;
    if i < fIncludedCount then
      fIncludedDays := fIncludedDays + fBranches[i].fDays;
  end;
end;

function TExclusionQuery.BranchActive(const aIndex: Integer): Boolean;
begin
  Result := (fKey and (1 shl aIndex)) <> 0;
end;

procedure TExclusionQuery.EnsureBitmap;
var
  lPlan: TCronSchedulePlan;
  i, j: Integer;
begin
  if fBitmapKey = fKey then
    Exit;
  {$IFDEF MAXCRON_TESTS}
  Inc(fOwner.fDayMaskBuildCount);
  {$ENDIF}
  fBitmapKey := fKey;
  FillChar(fBitmap, SizeOf(fBitmap), 0);
  fFirstWord := cCronMaskWords;
  fLastWord := -1;
  for i := 0 to fIncludedCount - 1 do
    if BranchActive(i) then
    begin
      lPlan := fBranches[i].fPlan;
      fFirstWord := Min(fFirstWord, lPlan.fFirstWord);
      fLastWord := Max(fLastWord, lPlan.fLastWord);
      for j := lPlan.fFirstWord to lPlan.fLastWord do
        fBitmap[j] := fBitmap[j] or lPlan.fSearchMask[j];
    end;
  for i := fIncludedCount to High(fBranches) do
    if BranchActive(i) then
    begin
      lPlan := fBranches[i].fPlan;
      for j := Max(fFirstWord, lPlan.fFirstWord) to Min(fLastWord, lPlan.fLastWord) do
        fBitmap[j] := fBitmap[j] and not lPlan.fSearchMask[j];
    end;
end;

function TExclusionQuery.SummarizeBitmap: TDaySummary;
var
  lWord: UInt64;
  i, lFirst, lLast: Integer;
begin
  Result := Default(TDaySummary);
  lFirst := -1;
  lLast := -1;
  for i := fFirstWord to fLastWord do
  begin
    lWord := fBitmap[i];
    if lWord <> 0 then
    begin
      Inc(Result.fCount, CountSetBits(lWord));
      if lFirst < 0 then
        lFirst := i;
      lLast := i;
    end;
  end;
  if lFirst >= 0 then
  begin
    Result.fFirst := lFirst * cCronMaskWordBits + FirstSetBit(fBitmap[lFirst]);
    Result.fLast := lLast * cCronMaskWordBits + LastSetBit(fBitmap[lLast]);
  end;
end;

function TExclusionQuery.SelectDay(const aDay: Integer): TDaySummary;
var
  lDay, i: Integer;
begin
  if (aDay < fMonthStart) or (aDay > fMonthEnd) then
    PrepareMonth(aDay);
  lDay := aDay - fMonthStart + 1;
  if not (lDay in fIncludedDays) then
    Exit(Default(TDaySummary));

  fKey := 0;
  for i := 0 to High(fBranches) do
    if lDay in fBranches[i].fDays then
      fKey := fKey or (1 shl i);
  if fSummaries[fKey].fCount = -1 then
  begin
    EnsureBitmap;
    fSummaries[fKey] := SummarizeBitmap;
    {$IFDEF MAXCRON_TESTS}
    Inc(fOwner.fExclusionKeyCount);
    {$ENDIF}
  end;
  Result := fSummaries[fKey];
end;

function TExclusionQuery.ClippedWord(const aWord, aFirst, aLast: Integer): UInt64;
const
  cAllBits = not UInt64(0);
var
  lBase: Integer;
begin
  Result := fBitmap[aWord];
  lBase := aWord * cCronMaskWordBits;
  if aFirst > lBase then
    Result := Result and (cAllBits shl (aFirst - lBase));
  if aLast < lBase + cCronMaskWordBits - 1 then
    Result := Result and (cAllBits shr (lBase + cCronMaskWordBits - 1 - aLast));
end;

function TExclusionQuery.FindSecond(const aSummary: TDaySummary; const aFirst, aLast: Integer;
  const aForward: Boolean; out aSecond: Integer): Boolean;
var
  lWord: UInt64;
  lFirst, lLast, lStep, i: Integer;
begin
  if (aSummary.fCount = 0) or (aSummary.fLast < aFirst) or (aSummary.fFirst > aLast) then
    Exit(False);
  if aForward and (aSummary.fFirst >= aFirst) then
  begin
    aSecond := aSummary.fFirst;
    Exit(True);
  end;
  if not aForward and (aSummary.fLast <= aLast) then
  begin
    aSecond := aSummary.fLast;
    Exit(True);
  end;

  EnsureBitmap;
  lFirst := Max(aFirst, aSummary.fFirst) div cCronMaskWordBits;
  lLast := Min(aLast, aSummary.fLast) div cCronMaskWordBits;
  if aForward then
  begin
    i := lFirst;
    lStep := 1;
  end else begin
    i := lLast;
    lStep := -1;
  end;
  while (i >= lFirst) and (i <= lLast) do
  begin
    lWord := ClippedWord(i, aFirst, aLast);
    if lWord <> 0 then
    begin
      if aForward then
        aSecond := i * cCronMaskWordBits + FirstSetBit(lWord)
      else
        aSecond := i * cCronMaskWordBits + LastSetBit(lWord);
      Exit(True);
    end;
    Inc(i, lStep);
  end;
  Result := False;
end;

function TExclusionQuery.CountDay(const aSummary: TDaySummary; const aFirst, aLast: Integer): Integer;
var
  i: Integer;
begin
  if (aSummary.fCount = 0) or (aSummary.fLast < aFirst) or (aSummary.fFirst > aLast) then
    Exit(0);
  if (aSummary.fFirst >= aFirst) and (aSummary.fLast <= aLast) then
    Exit(aSummary.fCount);

  EnsureBitmap;
  Result := 0;
  for i := Max(aFirst, aSummary.fFirst) div cCronMaskWordBits to
    Min(aLast, aSummary.fLast) div cCronMaskWordBits do
    Inc(Result, CountSetBits(ClippedWord(i, aFirst, aLast)));
end;

procedure TExclusionQuery.AppendDay(const aDayStart: Int64; const aFirst, aLast, aCount: Integer;
  var aDates: TDates; var aOffset: Integer);
var
  lEnd, lFirstWord, lLastWord, i, j: Integer;
  lWord: UInt64;
begin
  lEnd := aOffset + aCount;
  lFirstWord := aFirst div cCronMaskWordBits;
  lLastWord := aLast div cCronMaskWordBits;
  for j := 0 to fEmissionWordCount - 1 do
  begin
    i := fEmissionWords[j];
    if i < lFirstWord then
      Continue;
    if i > lLastWord then
      Break;
    {$IFDEF MAXCRON_TESTS}
    Inc(fOwner.fEmissionWordVisits);
    {$ENDIF}
    lWord := ClippedWord(i, aFirst, aLast);
    while lWord <> 0 do
    begin
      aDates[aOffset] := CronSecondToDateTime(aDayStart + i * cCronMaskWordBits + FirstSetBit(lWord));
      Inc(aOffset);
      if aOffset = lEnd then
        Exit;
      lWord := lWord and (lWord - 1);
    end;
  end;
end;

procedure TExclusionQuery.WriteEmissions(const aEmissions: TArray<TEmission>; const aCount: Integer;
  var aDates: TDates);
var
  lOffsets, lByKey: TArray<Integer>;
  lIndex, lKey, lNext, lOffset, i: Integer;
  lEmission: TEmission;
begin
  // Bucket the days by key. Each day retains its chronological output offset.
  SetLength(lOffsets, Length(fSummaries));
  SetLength(lByKey, aCount);
  for lIndex := 0 to aCount - 1 do
    Inc(lOffsets[aEmissions[lIndex].fKey]);
  lNext := 0;
  for lKey := 0 to High(lOffsets) do
  begin
    lOffset := lNext;
    Inc(lNext, lOffsets[lKey]);
    lOffsets[lKey] := lOffset;
  end;
  for lIndex := 0 to aCount - 1 do
  begin
    lKey := aEmissions[lIndex].fKey;
    lByKey[lOffsets[lKey]] := lIndex;
    Inc(lOffsets[lKey]);
  end;

  fBitmapKey := -1;
  lIndex := 0;
  for lKey := 0 to High(lOffsets) do
    if lIndex < lOffsets[lKey] then
    begin
      fKey := lKey;
      EnsureBitmap;
      fEmissionWordCount := 0;
      for i := fFirstWord to fLastWord do
        if fBitmap[i] <> 0 then
        begin
          fEmissionWords[fEmissionWordCount] := i;
          Inc(fEmissionWordCount);
        end;
      while lIndex < lOffsets[lKey] do
      begin
        lEmission := aEmissions[lByKey[lIndex]];
        lOffset := lEmission.fOffset;
        AppendDay(lEmission.fDayStart, lEmission.fFirst, lEmission.fLast, lEmission.fTake,
          aDates, lOffset);
        Inc(lIndex);
      end;
    end;
end;

function TCronSchedulePlan.StartExclusionQuery: Boolean;
begin
  {$IFDEF MAXCRON_TESTS}
  fDayMaskBuildCount := 0;
  fExclusionKeyCount := 0;
  fEmissionWordVisits := 0;
  {$ENDIF}
  RefreshCoverage;
  Result := not fFullyCovered;
end;

function TCronSchedulePlan.SearchUnexcluded(const aAnchor, aValidTo: TDateTime; const aForward: Boolean;
  out aDate: TDateTime): Boolean;
var
  lQuery: TExclusionQuery;
  lSummary: TDaySummary;
  lFirst, lLast, lStep, lDay, lFirstDay, lLastDay, lSecond: Integer;
  lDayStart, lLower, lUpper, lAnchorMs: Int64;
begin
  aDate := 0;
  if not StartExclusionQuery then
    Exit(False);
  lLower := Trunc(EncodeDate(1900, 1, 1)) * Int64(cCronSecondsPerDay);
  lUpper := Trunc(EncodeDate(3001, 1, 1)) * Int64(cCronSecondsPerDay) - 1;
  lAnchorMs := CronDateTimeToMs(aAnchor);
  if aForward then
  begin
    lLower := Max(lLower, CronCeilDiv(lAnchorMs, cCronMsPerSecond));
    if aValidTo > 0 then
      lUpper := Min(lUpper, CronFloorDiv(CronDateTimeToMs(aValidTo), cCronMsPerSecond));
    lStep := 1;
  end else begin
    lUpper := Min(lUpper, CronCeilDiv(lAnchorMs, cCronMsPerSecond) - 1);
    lStep := -1;
  end;
  if lUpper < lLower then
    Exit(False);

  lFirstDay := lLower div cCronSecondsPerDay;
  lLastDay := lUpper div cCronSecondsPerDay;
  if aForward then
    lDay := lFirstDay
  else
    lDay := lLastDay;
  lQuery := TExclusionQuery.Create(Self);
  try
    while (lDay >= lFirstDay) and (lDay <= lLastDay) do
    begin
      lSummary := lQuery.SelectDay(lDay);
      if lSummary.fCount <> 0 then
      begin
        lDayStart := Int64(lDay) * cCronSecondsPerDay;
        lFirst := Max(Int64(0), lLower - lDayStart);
        lLast := Min(Int64(cCronSecondsPerDay - 1), lUpper - lDayStart);
        if lQuery.FindSecond(lSummary, lFirst, lLast, aForward, lSecond) then
        begin
          aDate := CronSecondToDateTime(lDayStart + lSecond);
          Exit(True);
        end;
      end;
      Inc(lDay, lStep);
    end;
  finally
    lQuery.Free;
  end;
  Result := False;
end;

function TCronSchedulePlan.CollectUnexcluded(const aLower, aLast: Int64; const aLimit: Integer;
  const aStore: Boolean; out aDates: TDates): Integer;
var
  lQuery: TExclusionQuery;
  lSummary: TDaySummary;
  lEmissions: TArray<TEmission>;
  lDayStart: Int64;
  lDay, lFirst, lLast, lTake, lEmissionCount: Integer;
begin
  Result := 0;
  aDates := nil;
  if not StartExclusionQuery then
    Exit;
  lEmissions := nil;
  lEmissionCount := 0;
  lQuery := TExclusionQuery.Create(Self);
  try
    for lDay := aLower div cCronSecondsPerDay to aLast div cCronSecondsPerDay do
    begin
      lSummary := lQuery.SelectDay(lDay);
      if lSummary.fCount = 0 then
        Continue;
      lDayStart := Int64(lDay) * cCronSecondsPerDay;
      lFirst := Max(Int64(lSummary.fFirst), aLower - lDayStart);
      lLast := Min(Int64(lSummary.fLast), aLast - lDayStart);
      lTake := Min(lQuery.CountDay(lSummary, lFirst, lLast), aLimit - Result);
      if lTake = 0 then
        Continue;
      if aStore then
      begin
        if lEmissionCount = Length(lEmissions) then
          SetLength(lEmissions, Max(64, lEmissionCount * 2));
        lEmissions[lEmissionCount].fDayStart := lDayStart;
        lEmissions[lEmissionCount].fFirst := lFirst;
        lEmissions[lEmissionCount].fLast := lLast;
        lEmissions[lEmissionCount].fTake := lTake;
        lEmissions[lEmissionCount].fOffset := Result;
        lEmissions[lEmissionCount].fKey := lQuery.fKey;
        Inc(lEmissionCount);
      end;
      Inc(Result, lTake);
      if Result = aLimit then
        Break;
    end;

    if aStore then
    begin
      SetLength(aDates, Result);
      if lEmissionCount > 0 then
        lQuery.WriteEmissions(lEmissions, lEmissionCount, aDates);
    end;
  finally
    lQuery.Free;
  end;
end;



function TCronSchedulePlan.FindNextFromCandidate(const aCandidate, aValidTo: TDateTime;
  out aNextDateTime: TDateTime): Boolean;
var
  lCandidate: TDateTime;
  lFloorMs: Int64;
begin
  if (Length(fSegments) = 0) and (Length(fExceptSegments) = 0) then
    Exit(SingleFindNextFromCandidate(aCandidate, aValidTo, aNextDateTime));

  lCandidate := aCandidate;
  lFloorMs := CronDateTimeToMs(EncodeDate(1900, 1, 1));
  if CronDateTimeToMs(lCandidate) < lFloorMs then
    lCandidate := CronMsToDateTime(lFloorMs);
  if Length(fExceptSegments) = 0 then
    Result := SearchUnion(lCandidate, aValidTo, True, aNextDateTime)
  else
    Result := SearchUnexcluded(lCandidate, aValidTo, True, aNextDateTime);
end;

function TCronSchedulePlan.FindPreviousScheduleDate(const aBaseDate: TDateTime;
  out aPreviousDateTime: TDateTime): Boolean;
begin
  if Length(fExceptSegments) > 0 then
    Exit(SearchUnexcluded(aBaseDate, 0, False, aPreviousDateTime));
  if Length(fSegments) > 0 then
    Exit(SearchUnion(aBaseDate, 0, False, aPreviousDateTime));
  Result := SingleFindPreviousScheduleDate(aBaseDate, aPreviousDateTime);
end;

function TCronPart.TryPrevVal(const aValue: Word; out aResult: Word): Boolean;
var
  i: Integer;
begin
  aResult := aValue;
  if Fullrange or FindInRange(aValue, i) then
    Exit(True);
  Result := i > 0;
  if Result then
    aResult := fRange[i - 1];
end;

function TCronSchedulePlan.TryFindLastMatchingDay(const aYear, aMonth, aMaxDay: Word;
  out aDay: Word): Boolean;
var
  lFirstDow, lDow: Word;
  lDomDays, lDowDays: TCronPart.TMonthDays;
  lDomSpecial, lDowSpecial, lDomMatch, lDowMatch, lUseAnd: Boolean;
  d: Integer;
begin
  if FDayOfTheMonth.Fullrange and FDayOfTheWeek.Fullrange then
  begin
    aDay := aMaxDay;
    Exit(True);
  end;
  lUseAnd := not UsesDayOr;
  lDomSpecial := FDayOfTheMonth.HasSpecial;
  lDowSpecial := FDayOfTheWeek.HasSpecial;
  lDomDays := [];
  lDowDays := [];
  if lDomSpecial then
    lDomDays := FDayOfTheMonth.DaysInField(aYear, aMonth);
  if lDowSpecial then
    lDowDays := FDayOfTheWeek.DaysInField(aYear, aMonth);
  lFirstDow := DayOfTheWeek(EncodeDate(aYear, aMonth, 1)) mod 7;
  for d := aMaxDay downto 1 do
  begin
    if lDomSpecial then
      lDomMatch := d in lDomDays
    else
      lDomMatch := FDayOfTheMonth.NextVal(d) = d;
    lDow := (lFirstDow + d - 1) mod 7;
    if lDowSpecial then
      lDowMatch := d in lDowDays
    else
      lDowMatch := FDayOfTheWeek.NextVal(lDow) = lDow;
    if (lUseAnd and lDomMatch and lDowMatch) or (not lUseAnd and (lDomMatch or lDowMatch)) then
    begin
      aDay := d;
      Exit(True);
    end;
  end;
  Result := False;
end;

function TCronSchedulePlan.SingleFindPreviousScheduleDate(const aBaseDate: TDateTime;
  out aPreviousDateTime: TDateTime): Boolean;
var
  y, mo, d, h, mi, s: Integer;
  lBaseMs: Int64;
  lYear, lMonth, lDay, lHour, lMinute, lSecond, lMilli, v: Word;

  procedure EndOfPreviousYear;
  begin
    Dec(y);
    mo := 12;
    d := 31;
    h := 23;
    mi := 59;
    s := 59;
  end;

  procedure EndOfPreviousMonth;
  begin
    if mo = 1 then
      EndOfPreviousYear
    else
    begin
      Dec(mo);
      d := 31;
      h := 23;
      mi := 59;
      s := 59;
    end;
  end;

  procedure EndOfPreviousDay;
  begin
    if d = 1 then
      EndOfPreviousMonth
    else
    begin
      Dec(d);
      h := 23;
      mi := 59;
      s := 59;
    end;
  end;

  procedure EndOfPreviousHour;
  begin
    if h = 0 then
      EndOfPreviousDay
    else
    begin
      Dec(h);
      mi := 59;
      s := 59;
    end;
  end;

  procedure EndOfPreviousMinute;
  begin
    if mi = 0 then
      EndOfPreviousHour
    else
    begin
      Dec(mi);
      s := 59;
    end;
  end;

begin
  aPreviousDateTime := 0;
  if not HasPossibleDayOfMonth then
    Exit(False);
  lBaseMs := CronDateTimeToMs(aBaseDate);
  if lBaseMs <= CronDateTimeToMs(EncodeDate(1900, 1, 1)) then
    Exit(False);
  if lBaseMs >= CronDateTimeToMs(EncodeDate(3001, 1, 1)) then
  begin
    y := 3000;
    mo := 12;
    d := 31;
    h := 23;
    mi := 59;
    s := 59;
  end else begin
    DecodeDate(CronFloorDiv(lBaseMs, cCronMsPerDay), lYear, lMonth, lDay);
    DecodeSearchClockMs(lBaseMs, lHour, lMinute, lSecond, lMilli);
    y := lYear;
    mo := lMonth;
    d := lDay;
    h := lHour;
    mi := lMinute;
    s := lSecond;
    if lMilli = 0 then
    begin
      if s = 0 then
        EndOfPreviousMinute
      else
        Dec(s);
    end;
  end;
  while y >= 1900 do
  begin
    if not FYear.TryPrevVal(y, v) then
      Exit(False);
    if v < y then
    begin
      y := v;
      mo := 12;
      d := 31;
      h := 23;
      mi := 59;
      s := 59;
    end;
    if not FMonth.TryPrevVal(mo, v) then
    begin
      EndOfPreviousYear;
      Continue;
    end;
    if v < mo then
    begin
      mo := v;
      d := 31;
      h := 23;
      mi := 59;
      s := 59;
    end;
    d := Min(d, DaysInAMonth(y, mo));
    if not TryFindLastMatchingDay(y, mo, d, v) then
    begin
      EndOfPreviousMonth;
      Continue;
    end;
    if v < d then
    begin
      d := v;
      h := 23;
      mi := 59;
      s := 59;
    end;
    if not FHour.TryPrevVal(h, v) then
    begin
      EndOfPreviousDay;
      Continue;
    end;
    if v < h then
    begin
      h := v;
      mi := 59;
      s := 59;
    end;
    if not FMinute.TryPrevVal(mi, v) then
    begin
      EndOfPreviousHour;
      Continue;
    end;
    if v < mi then
    begin
      mi := v;
      s := 59;
    end;
    if not FSecond.TryPrevVal(s, v) then
    begin
      EndOfPreviousMinute;
      Continue;
    end;
    aPreviousDateTime := EncodeDateTime(y, mo, d, h, mi, v, 0);
    Exit(True);
  end;
  Result := False;
end;

function TCronSchedulePlan.GetPreviousOccurrences(const aCount: Integer; const aFromDate: TDateTime;
  out aDates: TDates): Integer;
var
  lCursor, lPrevious: TDateTime;
begin
  Result := 0;
  aDates := nil;
  if aCount <= 0 then
    Exit;
  SetLength(aDates, aCount);
  lCursor := aFromDate;
  while Result < aCount do
  begin
    if not FindPreviousScheduleDate(lCursor, lPrevious) then
      Break;
    if (Result > 0) and (QuerySerial(lPrevious) >= QuerySerial(lCursor)) then
      Break;
    aDates[Result] := lPrevious;
    Inc(Result);
    lCursor := lPrevious;
  end;
  SetLength(aDates, Result);
end;

function TCronSchedulePlan.CollectBetween(const aStart, aEnd: TDateTime; const aLimit: Integer;
  const aStore: Boolean; out aDates: TDates): Integer;
var
  lEnd, lCandidate, lNext, lPrevious: TDateTime;
  lStartMs, lEndMs, lFloorMs, lCeilingMs, lLast, lLower, lSerial: Int64;
  lCapacity: Integer;
begin
  Result := 0;
  aDates := nil;
  if aLimit <= 0 then
    Exit;
  lFloorMs := CronDateTimeToMs(EncodeDate(1900, 1, 1));
  lCeilingMs := CronDateTimeToMs(EncodeDate(3001, 1, 1));
  lStartMs := Max(CronDateTimeToMs(aStart), lFloorMs);
  lEndMs := Min(CronDateTimeToMs(aEnd), lCeilingMs);
  // Clamp before decoding; the conversion helper also handles out-of-domain carriers.
  if (lStartMs >= lCeilingMs) or (lEndMs <= lFloorMs) then
    Exit;
  lLower := CronCeilDiv(lStartMs, cCronMsPerSecond);
  lLast := CronCeilDiv(lEndMs, cCronMsPerSecond) - 1;
  lCandidate := CronSecondToDateTime(lLower);
  lEnd := CronMsToDateTime(lEndMs);
  if lLast < lLower then
    Exit;
  if Length(fExceptSegments) > 0 then
    Exit(CollectUnexcluded(lLower, lLast, aLimit, aStore, aDates));
  if not FindNextFromCandidate(lCandidate, lEnd, lNext) then
    Exit;
  lCapacity := 0;
  while Result < aLimit do
  begin
    lSerial := QuerySerial(lNext);
    // Fail closed if a future search regression violates the inclusive lower bound.
    // Assertions expose the broken invariant in checked builds; release builds stop
    // with the valid prefix already collected, as required for non-progress below.
    Assert(lSerial >= lLower, 'Range search returned an occurrence before its lower bound');
    if (lSerial < lLower) or (lSerial > lLast) then
      Break;
    if aStore then
    begin
      if Result = lCapacity then
      begin
        if lCapacity = 0 then
          lCapacity := Min(aLimit, 64)
        else if lCapacity > aLimit div 2 then
          lCapacity := aLimit
        else
          lCapacity := lCapacity * 2;
        SetLength(aDates, lCapacity);
      end;
      aDates[Result] := lNext;
    end;
    Inc(Result);
    if Result = aLimit then
      Break;
    lPrevious := lNext;
    if not FindNextScheduleDate(lPrevious, lNext, 0, lEnd) then
      Break;
    Assert(QuerySerial(lNext) > lSerial, 'Range search did not advance');
    if QuerySerial(lNext) <= lSerial then
      Break;
  end;
  if aStore then
    SetLength(aDates, Result);
end;

function TCronSchedulePlan.GetOccurrencesBetween(const aStart, aEnd: TDateTime; out aDates: TDates;
  const aLimit: Integer): Integer;
begin
  Result := CollectBetween(aStart, aEnd, aLimit, True, aDates);
end;

function TCronSchedulePlan.CountBetween(const aStart, aEnd: TDateTime; const aLimit: Integer): Integer;
var
  lUnused: TDates;
begin
  Result := CollectBetween(aStart, aEnd, aLimit, False, lUnused);
end;

function TCronSchedulePlan.HasOccurrenceBetween(const aStart, aEnd: TDateTime): Boolean;
var
  lUnused: TDates;
begin
  Result := CollectBetween(aStart, aEnd, 1, False, lUnused) > 0;
end;

function FormatTwo(const aValue: Word): string;
begin
  Result := Format('%.2d', [aValue]);
end;

function FormatTime(const aHour, aMinute, aSecond: Word; const aIncludeSeconds: Boolean): string;
begin
  if aIncludeSeconds then
    Result := FormatTwo(aHour) + ':' + FormatTwo(aMinute) + ':' + FormatTwo(aSecond)
  else
    Result := FormatTwo(aHour) + ':' + FormatTwo(aMinute);
end;

// Maps a stored day-of-week value (0 or 7 = Sunday) to the table index 1..7 (Mon..Sun).
function TryDowTableIndex(const aDow: Word; out aIndex: Word): Boolean;
begin
  if aDow = 0 then
    aIndex := 7
  else
    aIndex := aDow;
  Result := (aIndex >= 1) and (aIndex <= 7);
end;

function FormatDowName(const aDow: Word; const aTable: TCronLanguageTable): string;
var
  lIndex: Word;
begin
  if TryDowTableIndex(aDow, lIndex) then
    Result := aTable.Weekdays[lIndex]
  else
    Result := CronIntToStr(aDow);
end;

function FormatMonthAlone(const aMonth: Word; const aTable: TCronLanguageTable): string;
begin
  if (aMonth >= 1) and (aMonth <= 12) then
    Result := aTable.MonthsAlone[aMonth]
  else
    Result := CronIntToStr(aMonth);
end;

function FormatMonthWithDay(const aMonth: Word; const aTable: TCronLanguageTable): string;
begin
  if (aMonth >= 1) and (aMonth <= 12) then
    Result := aTable.MonthsWithDay[aMonth]
  else
    Result := CronIntToStr(aMonth);
end;

function JoinValues(const aValues: TWordArray; const aKind: TPartKind; const aTable: TCronLanguageTable): string;
var
  i: Integer;
  s, lSeparator: string;
begin
  s := '';
  if aKind in [TPartKind.ckDayOfTheWeek, TPartKind.ckMonth] then
    lSeparator := aTable.Texts[ctNameSeparator]
  else
    lSeparator := aTable.Texts[ctNumberSeparator];
  for i := 0 to Length(aValues) - 1 do
  begin
    if i > 0 then
      s := s + lSeparator;
    case aKind of
      TPartKind.ckDayOfTheWeek:
        s := s + FormatDowName(aValues[i], aTable);
      TPartKind.ckMonth:
        s := s + FormatMonthAlone(aValues[i], aTable);
    else
      s := s + CronIntToStr(aValues[i]);
    end;
  end;
  Result := s;
end;

function TCronSchedulePlan.GetNextOccurrences(const aCount: Integer; const aFromDate: TDateTime;
  out aDates: TDates; const aValidFrom: TDateTime; const aValidTo: TDateTime): Integer;
var
  lCursor: TDateTime;
  lNext: TDateTime;
  lStall: Integer;
  lMaxStall: Integer;
begin
  Result := 0;
  SetLength(aDates, 0);
  if aCount <= 0 then
    Exit;

  SetLength(aDates, aCount);
  lCursor := aFromDate;
  lStall := 0;
  lMaxStall := Max(8, aCount * 4);

  while Result < aCount do
  begin
    if not FindNextScheduleDate(lCursor, lNext, aValidFrom, aValidTo) then
      Break;

    if CronDateTimeToMs(lNext) <= CronDateTimeToMs(lCursor) then
    begin
      Inc(lStall);
      if lStall > lMaxStall then
        Break;
      lCursor := lCursor + OneSecond;
      Continue;
    end;

    aDates[Result] := lNext;
    Inc(Result);
    lCursor := lNext;
    lStall := 0;
  end;

  SetLength(aDates, Result);
end;

function TCronSchedulePlan.UsesDayOr: Boolean;
begin
  Result := (fDayMatchMode = dmOr) and not FDayOfTheMonth.Fullrange and not FDayOfTheWeek.Fullrange;
end;

function TCronSchedulePlan.DescribeTimeText(const aPreserveFieldList: Boolean;
  const aTable: TCronLanguageTable; out aIsFieldForm: Boolean): string;
var
  lHour, lMinute, lSecond: Word;

  function ShortClockList: string;
  var
    lHours, lMinutes, lSeconds: TWordArray;
    lClocks: array[0..High(cDescribeClockLists) - 1] of string;
    h, m, s: Word;
    lCount: Integer;
    lShowSeconds: Boolean;
  begin
    Result := '';
    if not Hour.GetValues(lHours) or not Minute.GetValues(lMinutes) or not Second.GetValues(lSeconds) then
      Exit;
    lCount := Length(lHours) * Length(lMinutes) * Length(lSeconds);
    if (lCount < Low(cDescribeClockLists)) or (lCount > High(cDescribeClockLists)) then
      Exit;
    lShowSeconds := (fDialect = cdQuartzSecondsFirst) or (Length(lSeconds) > 1) or (lSeconds[0] <> 0);
    lCount := 0;
    for h in lHours do
      for m in lMinutes do
        for s in lSeconds do
        begin
          lClocks[lCount] := FormatTime(h, m, s, lShowSeconds);
          Inc(lCount);
        end;
    Result := Format(aTable.Texts[cDescribeClockLists[lCount]],
      [lClocks[0], lClocks[1], lClocks[2], lClocks[3], lClocks[4], lClocks[5]]);
  end;

  function TimeFieldValues(const aPart: TCronPart): string;
  var
    lPartValues: TWordArray;
  begin
    if aPart.GetValues(lPartValues) then
      Result := JoinValues(lPartValues, aPart.fPartKind, aTable)
    else
      Result := aTable.Texts[ctAnyValue];
  end;

begin
  aIsFieldForm := False;
  if Hour.TryGetSingleValue(lHour) and Minute.TryGetSingleValue(lMinute) and
    Second.TryGetSingleValue(lSecond) then
    Exit(FormatTime(lHour, lMinute, lSecond, (lSecond <> 0) or (fDialect = cdQuartzSecondsFirst)));
  if not aPreserveFieldList then
  begin
    Result := ShortClockList;
    if Result <> '' then
      Exit;
  end;
  aIsFieldForm := True;
  if not aPreserveFieldList and (fDialect <> cdQuartzSecondsFirst) and
    Second.TryGetSingleValue(lSecond) and (lSecond = 0) then
    Exit(Format(aTable.Texts[ctTimeFieldsWithoutSeconds], [TimeFieldValues(Hour), TimeFieldValues(Minute)]));
  Result := Format(aTable.Texts[ctTimeFields],
    [TimeFieldValues(Hour), TimeFieldValues(Minute), TimeFieldValues(Second)]);
end;

function TCronSchedulePlan.DescribeComposed(const aPreserveFieldList: Boolean;
  const aTable: TCronLanguageTable): string;
const
  // Clock frames and their variants for the field form ("hours 8,10, minutes 10,40").
  cDaily: array[Boolean] of TCronText = (ctComposedDaily, ctComposedDailyFields);
  cDays: array[Boolean] of TCronText = (ctComposedDays, ctComposedDaysFields);
  cAnd: array[Boolean] of TCronText = (ctComposedAnd, ctComposedAndFields);
  cOr: array[Boolean] of TCronText = (ctComposedOr, ctComposedOrFields);
  // Day-of-month items without and with a month scope.
  cDomDays: array[Boolean] of TCronText = (ctMonthDays, ctMonthDaysInMonths);
  // One month name or a list of them (the month noun can differ, as in Turkish "ayında" and "aylarında").
  cMonthScope: array[Boolean] of TCronText = (ctMonthScopeOne, ctMonthScopeList);
var
  lTime, lScope, lMonths, lYears: string;
  lValues: TWordArray;
  lDom, lDow, lHasMonths, lHasYears, lYearList, lFields: Boolean;
begin
  lTime := DescribeTimeText(aPreserveFieldList, aTable, lFields);
  lHasMonths := Month.GetValues(lValues);
  if lHasMonths then
    lMonths := Format(aTable.Texts[cMonthScope[Length(lValues) > 1]], [JoinValues(lValues, ckMonth, aTable)]);
  lHasYears := Year.GetValues(lValues);
  lYearList := lHasYears and (Length(lValues) > 1);
  if lHasYears then
    lYears := JoinValues(lValues, ckYear, aTable);
  if lHasMonths and lHasYears then
  begin
    if lYearList then
      lScope := Format(aTable.Texts[ctScopeMonthsYearList], [lMonths, lYears])
    else
      lScope := Format(aTable.Texts[ctScopeMonthsYears], [lMonths, lYears]);
  end else if lHasMonths then
    lScope := Format(aTable.Texts[ctScopeMonths], [lMonths])
  else if lYearList then
    lScope := Format(aTable.Texts[ctScopeYearList], [lYears])
  else if lHasYears then
    lScope := Format(aTable.Texts[ctScopeYears], [lYears])
  else
    lScope := '';

  lDom := not Day_of_the_Month.Fullrange;
  lDow := not Day_of_the_Week.Fullrange;
  if lDom and lDow then
  begin
    if UsesDayOr then
      Result := Format(aTable.Texts[cOr[lFields]],
        [lTime, lScope, Format(aTable.Texts[cDomDays[lHasMonths]], [Day_of_the_Month.DescribeDays(False, aTable)]),
        Day_of_the_Week.DescribeDays(False, aTable)])
    else
      Result := Format(aTable.Texts[cAnd[lFields]],
        [lTime, lScope, Format(aTable.Texts[cDomDays[lHasMonths]], [Day_of_the_Month.DescribeDays(False, aTable)]),
        Day_of_the_Week.DescribeDays(True, aTable)]);
  end else if lDom then
    Result := Format(aTable.Texts[cDays[lFields]],
      [lTime, lScope, Format(aTable.Texts[cDomDays[lHasMonths]], [Day_of_the_Month.DescribeDays(False, aTable)])])
  else if lDow then
    Result := Format(aTable.Texts[cDays[lFields]], [lTime, lScope, Day_of_the_Week.DescribeDays(False, aTable)])
  else
    Result := Format(aTable.Texts[cDaily[lFields]], [lTime, lScope]);
end;

class function TCronSchedulePlan.DescribeSegments(const aFirst: TCronSchedulePlan;
  const aRest: TSegments; const aTable: TCronLanguageTable; const aStartIndex: Integer): string;
var
  i: Integer;
begin
  Result := aFirst.DescribeSingle(aTable);
  if aStartIndex < Length(aRest) then
  begin
    for i := aStartIndex to High(aRest) do
      Result := Result + aTable.Texts[ctUnionSeparator] + aRest[i].DescribeSingle(aTable);
    Result := Format(aTable.Texts[ctAnyOf], [Result]);
  end;
end;

function TCronSchedulePlan.DescribeWithTable(const aTable: TCronLanguageTable): string;
var
  lExcept: string;
begin
  Result := DescribeSegments(Self, fSegments, aTable);
  if Length(fExceptSegments) > 0 then
  begin
    lExcept := DescribeSegments(fExceptSegments[0], fExceptSegments, aTable, 1);
    Result := Format(aTable.Texts[ctExcept], [Result, lExcept]);
  end;
end;

function TCronSchedulePlan.Describe: string;
begin
  Result := DescribeWithTable(CronLanguageTable(clEnglish));
end;

function TCronSchedulePlan.Describe(const aLanguage: TCronLanguage): string;
begin
  Result := DescribeWithTable(CronLanguageTable(aLanguage));
end;

function TCronSchedulePlan.Describe(const aLanguageTag: string): string;
var
  lLanguage: TCronLanguage;
begin
  if not TryCronLanguageFromTag(aLanguageTag, lLanguage) then
    lLanguage := clEnglish;
  Result := DescribeWithTable(CronLanguageTable(lLanguage));
end;

{$IFDEF MAXCRON_TESTS}
function TCronSchedulePlan.DescribeWithTableForTests(const aTable: TCronLanguageTable): string;
begin
  Result := DescribeWithTable(aTable);
end;
{$ENDIF}

function TCronSchedulePlan.DescribeSingle(const aTable: TCronLanguageTable): string;
var
  lHour: Word;
  lMinute: Word;
  lSecond: Word;
  lMonth: Word;
  lDom: Word;
  lHasHour: Boolean;
  lHasMinute: Boolean;
  lHasSecond: Boolean;
  lHasMonth: Boolean;
  lHasDom: Boolean;
  lTime: string;
  lSecondSuffix: string;
  lValues: TWordArray;
  lStepStart: Word;
  lStep: Word;
  lDomText: string;
begin
  lHasHour := Hour.TryGetSingleValue(lHour);
  lHasMinute := Minute.TryGetSingleValue(lMinute);
  lHasSecond := Second.TryGetSingleValue(lSecond);
  lHasMonth := Month.TryGetSingleValue(lMonth);
  lHasDom := Day_of_the_Month.TryGetSingleValue(lDom);
  // Every branch below that returns a fixed phrase requires Year.IsAny, so no year text is needed here;
  // a restricted year reaches DescribeComposed, which names it in the scope.

  lSecondSuffix := '';
  if fDialect = cdQuartzSecondsFirst then
    lSecondSuffix := aTable.Texts[ctZeroSecondSuffix];

  if Second.TryDescribeCadence(lStepStart, lStep) and
    (Minute.IsAny) and (Hour.IsAny) and (Day_of_the_Month.IsAny) and (Month.IsAny) and
    (Day_of_the_Week.IsAny) and (Year.IsAny) then
  begin
    if lStep = 1 then
      Exit(aTable.Texts[ctEverySecond]);
    if lStepStart = 0 then
      Exit(FormatCountText(aTable, ccEverySeconds, lStep, '', ''));
    Exit(FormatCountText(aTable, ccEverySecondsFrom, lStep, CronIntToStr(lStepStart), ''));
  end;

  if Minute.TryDescribeCadence(lStepStart, lStep) and
    (Hour.IsAny) and (Day_of_the_Month.IsAny) and (Month.IsAny) and (Day_of_the_Week.IsAny) and
    (Year.IsAny) and lHasSecond then
  begin
    if lSecond = 0 then
    begin
      if lStep = 1 then
        Exit(Format(aTable.Texts[ctEveryMinute], [lSecondSuffix]));
      if lStepStart = 0 then
        Exit(FormatCountText(aTable, ccEveryMinutes, lStep, lSecondSuffix, ''));
      Exit(FormatCountText(aTable, ccEveryMinutesFrom, lStep, CronIntToStr(lStepStart), lSecondSuffix));
    end;
  end;

  if Hour.TryDescribeCadence(lStepStart, lStep) and
    (Day_of_the_Month.IsAny) and (Month.IsAny) and (Day_of_the_Week.IsAny) and (Year.IsAny) and
    lHasMinute and lHasSecond then
  begin
    if (lMinute = 0) and (lSecond = 0) then
    begin
      if lStep = 1 then
        Exit(Format(aTable.Texts[ctEveryHour], [lSecondSuffix]));
      if lStepStart = 0 then
        Exit(FormatCountText(aTable, ccEveryHours, lStep, lSecondSuffix, ''));
      Exit(FormatCountText(aTable, ccEveryHoursFrom, lStep, CronIntToStr(lStepStart), lSecondSuffix));
    end;
  end;

  lTime := '';
  if lHasHour and lHasMinute and lHasSecond then
    lTime := FormatTime(lHour, lMinute, lSecond, (fDialect = cdQuartzSecondsFirst) or (lSecond <> 0));

  if (lTime <> '') and (Day_of_the_Month.IsAny) and (Month.IsAny) and (Day_of_the_Week.IsAny) and (Year.IsAny) then
    Exit(Format(aTable.Texts[ctEveryDayAt], [lTime]));

  if Day_of_the_Month.HasModifierList or Day_of_the_Week.HasModifierList or
    Day_of_the_Week.fHasBareDow then
    Exit(DescribeComposed(True, aTable));

  if (lTime <> '') and (Day_of_the_Month.IsAny) and (Month.IsAny) and (Year.IsAny) and
    (not Day_of_the_Week.IsAny) and (not Day_of_the_Week.HasSpecialTokens) then
  begin
    if Day_of_the_Week.GetValues(lValues) then
      Exit(Format(aTable.Texts[ctEveryWeekOn], [JoinValues(lValues, TPartKind.ckDayOfTheWeek, aTable), lTime]));
  end;

  if (lTime <> '') and (Month.IsAny) and (Year.IsAny) and (Day_of_the_Week.IsAny) then
  begin
    lDomText := Day_of_the_Month.DescribeFirstDomItem(aTable);
    if lDomText <> '' then
      Exit(Format(aTable.Texts[ctEveryMonthOnPhrase], [lDomText, lTime]));
    if lHasDom then
      Exit(Format(aTable.Texts[ctEveryMonthOnDay], [FormatDayNumber(aTable, lDom), lTime]));
  end;

  if (lTime <> '') and lHasMonth and (Year.IsAny) and (Day_of_the_Week.IsAny) then
  begin
    lDomText := Day_of_the_Month.DescribeFirstDomItem(aTable);
    if lDomText <> '' then
      Exit(Format(aTable.Texts[ctEveryYearOnPhrase], [FormatMonthAlone(lMonth, aTable), lDomText, lTime]));
    if lHasDom then
      Exit(Format(aTable.Texts[ctEveryYearOnDay],
        [FormatMonthWithDay(lMonth, aTable), FormatDayNumber(aTable, lDom), lTime]));
  end;

  Result := DescribeComposed(False, aTable);
end;

function TCronSchedulePlan.PushDomDow(var NextDate: TDateTime): boolean;
var
  y, m, d: Word;
  lDow, lNextDom, lNextDow: Word;
  lDomOk, lDowOk: Boolean;
  lDomDays, lDowDays: TCronPart.TMonthDays;
  lDomCandidate, lDowCandidate: TDateTime;
begin
  // If either part is full range, "OR" reduces to the other constraint.
  if not UsesDayOr then
  begin
    Result := FDayOfTheMonth.PushDayOfMonth(NextDate);
    if Result then
      Result := FDayOfTheWeek.PushDayOfWeek(NextDate);
    Exit;
  end;

  DecodeDateFully(NextDate, y, m, d, lDow);
  // DecodeDateFully numbers Sunday as 1, or returns zero for an invalid day in Delphi.
  if lDow = 0 then
    lDow := DayOfTheWeek(NextDate) mod 7
  else
    Dec(lDow);

  lDomDays := [];
  lNextDom := d;
  if FDayOfTheMonth.HasSpecial then
  begin
    lDomDays := FDayOfTheMonth.DaysInField(y, m);
    lDomOk := d in lDomDays;
  end else begin
    lNextDom := FDayOfTheMonth.NextVal(d);
    lDomOk := lNextDom = d;
  end;

  lDowDays := [];
  lNextDow := lDow;
  if FDayOfTheWeek.HasSpecial then
  begin
    lDowDays := FDayOfTheWeek.DaysInField(y, m);
    lDowOk := d in lDowDays;
  end else begin
    lNextDow := FDayOfTheWeek.NextVal(lDow);
    lDowOk := lNextDow = lDow;
  end;

  if lDomOk or lDowOk then
    Exit(True);

  // Advance both candidates with the same decoded fields and matching results.
  lDomCandidate := NextDate;
  lDowCandidate := NextDate;
  if FDayOfTheMonth.HasSpecial then
    FDayOfTheMonth.PushSpecialDayFrom(lDomCandidate, y, m, d, lDomDays)
  else
    FDayOfTheMonth.PushDayOfMonthFrom(lDomCandidate, y, m, d, lNextDom);
  if FDayOfTheWeek.HasSpecial then
    FDayOfTheWeek.PushSpecialDayFrom(lDowCandidate, y, m, d, lDowDays)
  else
    FDayOfTheWeek.PushDayOfWeekFrom(lDowCandidate, lDow, lNextDow);

  if lDomCandidate <= lDowCandidate then
    NextDate := lDomCandidate
  else
    NextDate := lDowCandidate;

  Result := False;
end;

function TCronSchedulePlan.GetParts(PartKind: TPartKind): TCronPart;
begin
  case PartKind of
    ckSecond:
      Result := FSecond;
    ckMinute:
      Result := FMinute;
    ckHour:
      Result := FHour;
    ckDayOfTheMonth:
      Result := FDayOfTheMonth;
    ckMonth:
      Result := FMonth;
    ckDayOfTheWeek:
      Result := FDayOfTheWeek;
  else
    // ckyear:
    Result := FYear;
  end;
end;

function TCronSchedulePlan.ParseSegment(const aSegment: string): TCronSchedulePlan;
begin
  Result := TCronSchedulePlan.Create;
  try
    Result.Dialect := fDialect;
    Result.HashSeed := fHashSeed;
    Result.DayMatchMode := fDayMatchMode;
    Result.ParseSingle(aSegment);
    if CronSameTextAscii(aSegment, '@reboot') then
      raise Exception.Create(cCronPlanUnionReboot);
  except
    Result.Free;
    raise;
  end;
end;

procedure CheckExceptSegmentLimit(const aPlanSegments, aExceptSegments: Integer);
begin
  if (aExceptSegments > 0) and (aPlanSegments + aExceptSegments > cCronExceptPlanMaxSegments) then
    raise Exception.Create(cCronExceptPlanSegmentLimit);
end;

procedure TCronSchedulePlan.Parse(const CronPlan: string);
var
  lTexts: TArray<string>;
  lNew: TSegments;
  lSegment: TCronSchedulePlan;
  lLimit: LongWord;
  i: Integer;
begin
  lTexts := nil;
  if Pos('|', CronPlan) <> 0 then
    lTexts := SplitCronPlanUnion(CronPlan);
  CheckExceptSegmentLimit(Max(1, Length(lTexts)), Length(fExceptSegments));
  if Length(lTexts) <= 1 then
  begin
    ParseSingle(CronPlan);
    FreeSegments(fSegments);
  end else begin
    SetLength(lNew, Length(lTexts) - 1);
    try
      for i := 1 to High(lTexts) do
        lNew[i - 1] := ParseSegment(lTexts[i]);
      ParseSingle(lTexts[0]);
      if CronSameTextAscii(lTexts[0], '@reboot') then
        raise Exception.Create(cCronPlanUnionReboot);
      lLimit := fExecutionLimit;
      for lSegment in lNew do
        if lSegment.ExecutionLimit <> 0 then
        begin
          if (lLimit <> 0) and (lLimit <> lSegment.ExecutionLimit) then
            raise Exception.Create(cCronPlanUnionLimitConflict);
          lLimit := lSegment.ExecutionLimit;
        end;
      fExecutionLimit := lLimit;
      FreeSegments(fSegments);
      fSegments := lNew;
      lNew := nil;
    finally
      FreeSegments(lNew);
    end;
  end;
  fCoverageValid := False;
  fLastPlan := CronPlan;
  if Length(fExceptSegments) > 0 then
    SetExceptPlan(fExceptPlan);
end;

procedure TCronSchedulePlan.SetExceptPlan(const aValue: string);
var
  lTexts: TArray<string>;
  lNew: TSegments;
  i: Integer;
begin
  lNew := nil;
  if Trim(aValue) <> '' then
  begin
    lTexts := SplitCronPlanUnion(aValue);
    CheckExceptSegmentLimit(1 + Length(fSegments), Length(lTexts));
    SetLength(lNew, Length(lTexts));
  end;
  try
    for i := 0 to High(lNew) do
    begin
      lNew[i] := ParseSegment(lTexts[i]);
      if lNew[i].ExecutionLimit <> 0 then
        raise Exception.Create(cCronExceptPlanLimit);
    end;
    fExceptPlan := aValue;
    FreeSegments(fExceptSegments);
    fExceptSegments := lNew;
    lNew := nil;
    fCoverageValid := False;
  finally
    FreeSegments(lNew);
  end;
end;

procedure TCronSchedulePlan.ParseSingle(const aPlan: string);
var
  plan: TPlan;
  pk: TPartKind;
  lText: string;
  lNum: Int64;
begin
  ClearParts;
  plan.Dialect := fDialect;
  plan.text := aPlan;

  for pk := Low(TPartKind) to High(TPartKind) do
  begin
    parts[pk].fHashSeed := fHashSeed;
    parts[pk].Data := plan.parts[integer(pk)];
  end;

  fExecutionLimit := 0;
  lText := Trim(plan.ExecutionLimit);
  if (lText <> '') and (lText <> '*') then
  begin
    if not CronTryStrToInt64(lText, lNum) then
    begin
      if IsNegativeDecimalInRange(lText, 1, UInt64(High(Int64)) + 1) then
        raise Exception.Create('Cron value out of range');
      raise Exception.Create('Invalid cron token');
    end;
    if (lNum < 0) or (lNum > Int64(High(Cardinal))) then
      raise Exception.Create('Cron value out of range');
    fExecutionLimit := LongWord(lNum);
  end;
end;

procedure TCronSchedulePlan.SetDayOfTheMonth(const Value: TCronPart);
begin
  fSearchMask := nil;
  FDayOfTheMonth := Value;
end;

procedure TCronSchedulePlan.SetDayOfTheWeek(const Value: TCronPart);
begin
  fSearchMask := nil;
  FDayOfTheWeek := Value;
end;

procedure TCronSchedulePlan.SetHour(const Value: TCronPart);
begin
  fSearchMask := nil;
  FHour := Value;
end;

procedure TCronSchedulePlan.SetMinute(const Value: TCronPart);
begin
  fSearchMask := nil;
  FMinute := Value;
end;

procedure TCronSchedulePlan.SetMonth(const Value: TCronPart);
begin
  fSearchMask := nil;
  FMonth := Value;
end;

procedure TCronSchedulePlan.SetParts(PartKind: TPartKind; const Value: TCronPart);
begin
  fSearchMask := nil;
  case PartKind of
    ckSecond:
      FSecond := Value;
    ckMinute:
      FMinute := Value;
    ckHour:
      FHour := Value;
    ckDayOfTheMonth:
      FDayOfTheMonth := Value;
    ckMonth:
      FMonth := Value;
    ckDayOfTheWeek:
      FDayOfTheWeek := Value;
    ckYear:
      FYear := Value;
  end;
end;

procedure TCronSchedulePlan.SetSecond(const Value: TCronPart);
begin
  fSearchMask := nil;
  FSecond := Value;
end;

procedure TCronSchedulePlan.SetYear(const Value: TCronPart);
begin
  fSearchMask := nil;
  FYear := Value;
end;

procedure TCronSchedulePlan.ApplyDialectToParts;
begin
  if FDayOfTheWeek <> nil then
    FDayOfTheWeek.fDowOneBased := (fDialect = cdQuartzSecondsFirst);
end;

procedure TCronSchedulePlan.SetDialect(const Value: TmaxCronDialect);
begin
  if fDialect = Value then
    Exit;
  fDialect := Value;
  ApplyDialectToParts;
  if fLastPlan <> '' then
    Parse(fLastPlan)
  else if Length(fExceptSegments) > 0 then
    SetExceptPlan(fExceptPlan);
end;

procedure TCronSchedulePlan.SetDayMatchMode(const aValue: TmaxCronDayMatchMode);
var
  lSegment: TCronSchedulePlan;
begin
  fDayMatchMode := aValue;
  for lSegment in fSegments do
    lSegment.fDayMatchMode := aValue;
  for lSegment in fExceptSegments do
    lSegment.fDayMatchMode := aValue;
end;

{ TCronPart }

procedure TCronPart.Add2Range(Value: word);
var
  i: integer;
begin
  if Value >= FValidFrom then
    if Value <= FValidTo then
      if not self.FindInRange(Value, i) then
      begin
        SetLength(fRange, FCount + 1);
        if i < FCount then
          Move(fRange[i], fRange[i + 1], Sizeof(fRange[0]) * (FCount - i));
        fRange[i] := Value;
        inc(FCount);
      end;
end;

procedure TCronPart.Clear;
begin
  // Parse also clears the parsed state before decoding new data.
  if fGeneration = High(Cardinal) then
    fGeneration := 0
  else
    Inc(fGeneration);
  fFullrange := false;
  FCount := 0;
  fRange := NIL;
  fNeedsParse := True;
  fNoSpec := False;
  fDomItems := nil;
  fDowItems := nil;
  fHasBareDow := False;
end;

constructor TCronPart.Create;
begin
  inherited Create;
  FCount := 0;
  fRange := NIL;
  fPartKind := aPartKind;
  fNeedsParse := False;
  fDowOneBased := False;

  Data := '*';

  case fPartKind of

    ckSecond,
      ckMinute:
      begin
        FValidFrom := 0;
        FValidTo := 59;
      end;
    ckHour:
      begin
        FValidFrom := 0;
        FValidTo := 23;
      end;
    ckDayOfTheMonth:
      begin
        FValidFrom := 1;
        FValidTo := 31;
      end;
    ckMonth:
      begin
        FValidFrom := 1;
        FValidTo := 12;
      end;
    ckDayOfTheWeek:
      begin
        // Internal DOW range: 0 = Sunday, 1 = Monday, ... 6 = Saturday (Quartz 1..7 is normalized when dialect is set).
        FValidFrom := 0;
        FValidTo := 6;
      end;
    ckYear:
      begin
        FValidFrom := 1900;
        FValidTo := 3000;
      end;

  end;
end;

destructor TCronPart.Destroy;
begin
  Clear;
  inherited;
end;

function TCronPart.FindInRange(Value: word; out index: integer): boolean;
var
  C, l, h, i: integer;
begin
  Result := false;
  l := 0;
  h := FCount - 1;
  while l <= h do
  begin
    i := (l + h) shr 1;

    IF fRange[i] > Value then
      C := 1
    else if fRange[i] < Value then
      C := -1
    else
      C := 0;

    if C < 0 then
      l := i + 1
    else
    begin
      h := i - 1;
      if C = 0 then
      Begin
        Result := True;
        Index := i;
        Exit;
      end;
    end;
  end;
  Index := l;
end;

function TCronPart.HasSpecial: Boolean;
begin
  Result := (Length(fDomItems) <> 0) or (Length(fDowItems) <> 0);
end;

function TCronPart.NormalizeDowValue(const aValue: Integer): Integer;
begin
  if fPartKind <> ckDayOfTheWeek then
    Exit(aValue);
  if fDowOneBased then
  begin
    if aValue = 0 then
      Exit(-1);
    if (aValue >= 1) and (aValue <= 7) then
    begin
      if aValue = 7 then
        Exit(6);
      Exit(aValue - 1);
    end;
    Exit(aValue);
  end;
  if aValue = 7 then
    Exit(0);
  Result := aValue;
end;

function TCronPart.Hash32(const aValue: string): Cardinal;
var
  lIndex: Integer;
  lHash: Cardinal;
  lWork: UInt64;
begin
  lHash := 2166136261;
  for lIndex := 1 to Length(aValue) do
  begin
    lWork := UInt64(lHash xor Cardinal(Ord(aValue[lIndex])));
    lWork := (lWork * UInt64(16777619)) and UInt64($FFFFFFFF);
    lHash := Cardinal(lWork);
  end;
  Result := lHash;
end;

function TCronPart.TryParseHashedToken(const aValue: string): Boolean;
var
  lText: string;
  lRangeFrom: Integer;
  lRangeTo: Integer;
  lStep: Integer;
  lSlashPos: Integer;
  lOpenPos: Integer;
  lClosePos: Integer;
  lRangeText: string;
  lDashPos: Integer;
  lHashValue: Cardinal;
  lStart: Integer;
  lValue: Integer;
  lSeed: string;
  lHasExplicitRange: Boolean;
begin
  lText := Trim(aValue);
  if lText = '' then
    Exit(False);
  if UpCase(lText[1]) <> 'H' then
    Exit(False);

  lRangeFrom := FValidFrom;
  lRangeTo := FValidTo;
  lStep := 0;
  lHasExplicitRange := False;

  lOpenPos := Pos('(', lText);
  lClosePos := Pos(')', lText);
  if (lOpenPos > 0) or (lClosePos > 0) then
  begin
    if (lOpenPos <> 2) or (lClosePos <= lOpenPos + 1) then
      raise Exception.Create('Invalid cron token');
    lRangeText := Copy(lText, lOpenPos + 1, lClosePos - lOpenPos - 1);
    lDashPos := Pos('-', lRangeText);
    if lDashPos <= 1 then
      raise Exception.Create('Invalid cron token');
    lRangeFrom := ParseCronInteger(Copy(lRangeText, 1, lDashPos - 1));
    lRangeTo := ParseCronInteger(Copy(lRangeText, lDashPos + 1, MaxInt));
    lHasExplicitRange := True;
    Delete(lText, lOpenPos, lClosePos - lOpenPos + 1);
  end;

  lSlashPos := Pos('/', lText);
  if lSlashPos > 0 then
  begin
    lStep := ParseCronStep(Copy(lText, lSlashPos + 1, MaxInt));
    lText := Copy(lText, 1, lSlashPos - 1);
  end;

  if (lText <> 'H') and (lText <> 'h') then
    raise Exception.Create('Invalid cron token');

  if (fPartKind = ckDayOfTheWeek) and fDowOneBased then
  begin
    if not lHasExplicitRange then
    begin
      lRangeFrom := 1;
      lRangeTo := 7;
    end;

    if (lRangeFrom < 1) or (lRangeFrom > 7) then
      raise Exception.Create('Cron value out of range');
    if (lRangeTo < 1) or (lRangeTo > 7) or (lRangeTo < lRangeFrom) then
      raise Exception.Create('Cron value out of range');

    lRangeFrom := NormalizeDowValue(lRangeFrom);
    lRangeTo := NormalizeDowValue(lRangeTo);
  end else begin
    if (lRangeFrom < FValidFrom) or (lRangeFrom > FValidTo) then
      raise Exception.Create('Cron value out of range');
    if (lRangeTo < FValidFrom) or (lRangeTo > FValidTo) or (lRangeTo < lRangeFrom) then
      raise Exception.Create('Cron value out of range');
  end;

  lSeed := fHashSeed + '|' + CronIntToStr(Ord(fPartKind)) + '|' + aValue;
  lHashValue := Hash32(lSeed);
  lStart := lRangeFrom + Integer(lHashValue mod Cardinal(lRangeTo - lRangeFrom + 1));

  if lStep = 0 then
    Add2Range(lStart)
  else
  begin
    lValue := lStart;
    while lValue <= lRangeTo do
    begin
      Add2Range(lValue);
      // Do not increment past the endpoint: an unused final step can overflow.
      if lStep > lRangeTo - lValue then
        Break;
      Inc(lValue, lStep);
    end;
  end;

  Result := True;
end;

procedure TCronPart.AddDomItem(const aModifier: TCronDomModifier; const aValue: Word);
var
  lItem: TDomItem;
  i: Integer;
begin
  for lItem in fDomItems do
    if (lItem.fModifier = aModifier) and (lItem.fValue = aValue) then
      Exit;
  i := Length(fDomItems);
  SetLength(fDomItems, i + 1);
  fDomItems[i].fModifier := aModifier;
  fDomItems[i].fValue := aValue;
end;

procedure TCronPart.AddDowItem(const aModifier: TCronDowModifier; const aValue, aNth: Word);
var
  lItem: TDowItem;
  i: Integer;
begin
  for lItem in fDowItems do
    if (lItem.fModifier = aModifier) and (lItem.fValue = aValue) and (lItem.fNth = aNth) then
      Exit;
  i := Length(fDowItems);
  SetLength(fDowItems, i + 1);
  fDowItems[i].fModifier := aModifier;
  fDowItems[i].fValue := aValue;
  fDowItems[i].fNth := aNth;
end;

function TCronPart.TryParseSpecialToken(const aToken: string; const aIsList: Boolean): Boolean;
var
  s: string;
begin
  if not (fPartKind in [ckDayOfTheMonth, ckDayOfTheWeek]) then
    Exit(False);

  s := Trim(aToken);
  if s = '' then
    Exit(False);

  if s = '?' then
  begin
    if aIsList then
      raise Exception.Create('Invalid cron token');
    fNoSpec := True;
    fFullrange := True;
    fRange := NIL;
    FCount := 0;
    Exit(True);
  end;

  if fPartKind = ckDayOfTheMonth then
    Result := TryParseDomSpecial(s)
  else
    Result := TryParseDowSpecial(s);
end;

function TCronPart.TryParseDomSpecial(const aToken: string): Boolean;
var
  s, lOffset: string;
  lNum, i: Integer;
  lModifier: TCronDomModifier;
begin
  s := CronUpperAscii(Trim(aToken));
  if (Pos('L', s) = 0) and (Pos('W', s) = 0) then
    Exit(False);
  if (Pos('#', s) > 0) or (Pos('/', s) > 0) then
    raise Exception.Create('Invalid cron token');
  if s = 'L' then
  begin
    AddDomItem(TCronDomModifier.cdmLastDay, 0);
    Exit(True);
  end;
  if s = 'LW' then
  begin
    AddDomItem(TCronDomModifier.cdmLastWeekday, 0);
    Exit(True);
  end;
  if (Copy(s, 1, 3) = 'LW-') or (Copy(s, 1, 2) = 'L-') then
  begin
    if Copy(s, 1, 3) = 'LW-' then
    begin
      lOffset := Copy(s, 4, MaxInt);
      lModifier := TCronDomModifier.cdmLastWeekday;
    end else begin
      lOffset := Copy(s, 3, MaxInt);
      lModifier := TCronDomModifier.cdmLastDay;
      if (lOffset <> '') and (lOffset[Length(lOffset)] = 'W') then
      begin
        Delete(lOffset, Length(lOffset), 1);
        lModifier := TCronDomModifier.cdmLastDayNearestWeekday;
      end;
    end;
    if lOffset = '' then
      raise Exception.Create('Invalid cron token');
    for i := 1 to Length(lOffset) do
    begin
      if not CharInSet(lOffset[i], ['0'..'9']) then
        raise Exception.Create('Invalid cron token');
    end;
    lNum := CronStrToIntDef(lOffset, MaxInt);
    if lNum > cCronMaxLastDayOffset then
      raise Exception.Create('Cron value out of range');
    AddDomItem(lModifier, lNum);
    Exit(True);
  end;
  if Pos('-', s) > 0 then
    raise Exception.Create('Invalid cron token');
  if s[Length(s)] = 'W' then
  begin
    lNum := CronStrToIntDef(Copy(s, 1, Length(s) - 1), -1);
    if (lNum < FValidFrom) or (lNum > FValidTo) then
      raise Exception.Create('Cron value out of range');
    AddDomItem(TCronDomModifier.cdmNearestWeekday, lNum);
    Exit(True);
  end;
  raise Exception.Create('Invalid cron token');
end;

function TCronPart.TryParseDowSpecial(const aToken: string): Boolean;
var
  s: string;
  i, lHashPos: Integer;
  lLeft: string;
  lRight: string;
  lNum: Integer;
  lNth: Integer;
begin
  Result := False;
  s := CronUpperAscii(Trim(aToken));

  // The W in a weekday name does not trigger the invalid-modifier diagnostic.
  for i := 1 to Length(s) do
    if (s[i] = 'W') and (Copy(s, i, 3) <> 'WED') then
      raise Exception.Create('Invalid cron token');

  lHashPos := Pos('#', s);
  if lHashPos > 0 then
  begin
    if (Pos('L', s) > 0) or (Pos('/', s) > 0) or (Pos('-', s) > 0) then
      raise Exception.Create('Invalid cron token');
    lLeft := ResolveValueName(Copy(s, 1, lHashPos - 1));
    lRight := Copy(s, lHashPos + 1, MaxInt);
    if (lLeft = '') or (lRight = '') then
      raise Exception.Create('Invalid cron token');
    lNum := CronStrToIntDef(lLeft, -1);
    lNum := NormalizeDowValue(lNum);
    if (lNum < FValidFrom) or (lNum > FValidTo) then
      raise Exception.Create('Cron value out of range');
    lNth := CronStrToIntDef(lRight, 0);
    if (lNth < 1) or (lNth > 5) then
      raise Exception.Create('Invalid cron token');
    AddDowItem(TCronDowModifier.cdwNthWeekday, lNum, lNth);
    Exit(True);
  end;

  if (Length(s) > 1) and (s[Length(s)] = 'L') then
  begin
    if (Pos('/', s) > 0) or (Pos('-', s) > 0) then
      raise Exception.Create('Invalid cron token');
    lLeft := ResolveValueName(Copy(s, 1, Length(s) - 1));
    lNum := CronStrToIntDef(lLeft, -1);
    lNum := NormalizeDowValue(lNum);
    if (lNum < FValidFrom) or (lNum > FValidTo) then
      raise Exception.Create('Cron value out of range');
    AddDowItem(TCronDowModifier.cdwLastWeekday, lNum, 0);
    Exit(True);
  end;

  if s = 'L' then
  begin
    Add2Range(6); // Internal weekday numbering uses 6 for Saturday in every dialect.
    fHasBareDow := True;
    Exit(True);
  end;
end;

function TCronPart.GetLastDayOfMonth(const aYear, aMonth: Word): Word;
begin
  Result := DaysInMonth(EncodeDate(aYear, aMonth, 1));
end;

function TCronPart.GetLastWeekdayOfMonth(const aYear, aMonth: Word; out aDay: Word): Boolean;
var
  lLastDay: Word;
  lDow: Word;
begin
  lLastDay := GetLastDayOfMonth(aYear, aMonth);
  lDow := DayOfTheWeek(EncodeDate(aYear, aMonth, lLastDay)) mod 7;
  case lDow of
    0:
      aDay := lLastDay - 2; // Sunday -> Friday
    6:
      aDay := lLastDay - 1; // Saturday -> Friday
  else
    aDay := lLastDay;
  end;
  Result := aDay >= 1;
end;

function TCronPart.GetLastWeekdayOffsetOfMonth(const aYear, aMonth, aOffset: Word;
  out aDay: Word): Boolean;
var
  i: Integer;
begin
  Result := GetLastWeekdayOfMonth(aYear, aMonth, aDay);
  if not Result then Exit;
  for i := 1 to aOffset do
  begin
    repeat
      if aDay <= 1 then Exit(False);
      Dec(aDay);
    until not ((DayOfTheWeek(EncodeDate(aYear, aMonth, aDay)) mod 7) in [0, 6]);
  end;
end;

function TCronPart.GetNearestWeekdayTo(const aYear, aMonth, aDay: Word; out aNearestDay: Word): Boolean;
var
  lLastDay: Word;
  lDow: Word;
begin
  lLastDay := GetLastDayOfMonth(aYear, aMonth);
  if (aDay < 1) or (aDay > lLastDay) then
    Exit(False);

  lDow := DayOfTheWeek(EncodeDate(aYear, aMonth, aDay)) mod 7;
  case lDow of
    0:
      if aDay = lLastDay then
        aNearestDay := aDay - 2
      else
        aNearestDay := aDay + 1;
    6:
      if aDay = 1 then
        aNearestDay := aDay + 2
      else
        aNearestDay := aDay - 1;
  else
    aNearestDay := aDay;
  end;

  Result := (aNearestDay >= 1) and (aNearestDay <= lLastDay);
end;

function TCronPart.GetNthWeekdayOfMonth(const aYear, aMonth, aDow, aNth: Word; out aDay: Word): Boolean;
var
  lFirstDow: Word;
  lDelta: Integer;
  lDay: Integer;
  lLastDay: Word;
begin
  lLastDay := GetLastDayOfMonth(aYear, aMonth);
  lFirstDow := DayOfTheWeek(EncodeDate(aYear, aMonth, 1)) mod 7;
  lDelta := (7 + aDow - lFirstDow) mod 7;
  lDay := 1 + lDelta + (Integer(aNth) - 1) * 7;
  if lDay > lLastDay then
    Exit(False);
  aDay := lDay;
  Result := True;
end;

function TCronPart.GetLastDowOfMonth(const aYear, aMonth, aDow: Word; out aDay: Word): Boolean;
var
  lLastDay: Word;
  lLastDow: Word;
  lDelta: Integer;
begin
  lLastDay := GetLastDayOfMonth(aYear, aMonth);
  lLastDow := DayOfTheWeek(EncodeDate(aYear, aMonth, lLastDay)) mod 7;
  lDelta := (7 + lLastDow - aDow) mod 7;
  aDay := lLastDay - lDelta;
  Result := aDay >= 1;
end;

function TCronPart.TryGetDomSpecialDay(const aYear, aMonth: Word;
  const aItem: TDomItem; out aDay: Word): Boolean;
var
  lLast: Word;
begin
  Result := False;
  case aItem.fModifier of
    TCronDomModifier.cdmLastDay, TCronDomModifier.cdmLastDayNearestWeekday:
      begin
        lLast := GetLastDayOfMonth(aYear, aMonth);
        if aItem.fValue >= lLast then Exit;
        if aItem.fModifier = TCronDomModifier.cdmLastDay then
        begin
          aDay := lLast - aItem.fValue;
          Result := True;
        end else
          Result := GetNearestWeekdayTo(aYear, aMonth, lLast - aItem.fValue, aDay);
      end;
    TCronDomModifier.cdmLastWeekday:
      Result := GetLastWeekdayOffsetOfMonth(aYear, aMonth, aItem.fValue, aDay);
    TCronDomModifier.cdmNearestWeekday:
      Result := GetNearestWeekdayTo(aYear, aMonth, aItem.fValue, aDay);
  else
    Result := False;
  end;
end;

function TCronPart.TryGetDowSpecialDay(const aYear, aMonth: Word;
  const aItem: TDowItem; out aDay: Word): Boolean;
begin
  case aItem.fModifier of
    TCronDowModifier.cdwLastWeekday:
      Result := GetLastDowOfMonth(aYear, aMonth, aItem.fValue, aDay);
    TCronDowModifier.cdwNthWeekday:
      Result := GetNthWeekdayOfMonth(aYear, aMonth, aItem.fValue, aItem.fNth, aDay);
  else
    Result := False;
  end;
end;

function TCronPart.DaysInField(const aYear, aMonth: Word): TMonthDays;
var
  lDom: TDomItem;
  lDow: TDowItem;
  lDay, lLast, lFirstDow: Word;
  i: Integer;
begin
  if Fullrange then
    Exit([1..31]);
  Result := [];
  if fPartKind = ckDayOfTheMonth then
  begin
    for lDom in fDomItems do
      if TryGetDomSpecialDay(aYear, aMonth, lDom, lDay) then
        Include(Result, lDay);
    if FCount > 0 then
    begin
      lLast := GetLastDayOfMonth(aYear, aMonth);
      for i := 0 to FCount - 1 do
        if fRange[i] <= lLast then
          Include(Result, fRange[i]);
    end;
  end else begin
    for lDow in fDowItems do
      if TryGetDowSpecialDay(aYear, aMonth, lDow, lDay) then
        Include(Result, lDay);
    if FCount > 0 then
    begin
      lLast := GetLastDayOfMonth(aYear, aMonth);
      lFirstDow := DayOfTheWeek(EncodeDate(aYear, aMonth, 1)) mod 7;
      for i := 0 to FCount - 1 do
      begin
        lDay := 1 + (7 + fRange[i] - lFirstDow) mod 7;
        while lDay <= lLast do
        begin
          Include(Result, lDay);
          Inc(lDay, 7);
        end;
      end;
    end;
  end;
end;

function TCronPart.PushSpecialDay(var aDate: TDateTime): Boolean;
var
  y, m, d: Word;
begin
  DecodeDate(aDate, y, m, d);
  Result := PushSpecialDayFrom(aDate, y, m, d, DaysInField(y, m));
end;

function TCronPart.PushSpecialDayFrom(var aDate: TDateTime; const y, m, d: Word;
  const aDays: TMonthDays): Boolean;
var
  i: Integer;
begin
  for i := d to 31 do
    if i in aDays then
    begin
      if i = d then
        Exit(True);
      aDate := EncodeDate(y, m, i);
      Exit(fPartKind = ckDayOfTheMonth);
    end;
  aDate := IncMonth(EncodeDate(y, m, 1));
  Result := False;
end;

function TCronPart.GetFullrange: boolean;
begin
  if fNoSpec then
    Exit(True);
  if HasSpecial then
    Exit(False);
  Result := fFullrange OR (FCount = 0)
end;

function TCronPart.NextVal(v: word): word;
var
  i: integer;
begin
  if Fullrange then
    Result := v
  else
  begin
    if FindInRange(v, i) then
      Result := v
    else
    begin
      if i < FCount then
        Result := fRange[i]
      else
        Result := fRange[0];
    end;
  end;

end;

function TCronPart.IsAny: Boolean;
begin
  Result := Fullrange or fNoSpec;
end;

function TCronPart.IsNoSpec: Boolean;
begin
  Result := fNoSpec;
end;

function TCronPart.HasSpecialTokens: Boolean;
begin
  Result := HasSpecial;
end;

function TCronPart.TryGetSingleValue(out aValue: Word): Boolean;
begin
  if fNoSpec then
    Exit(False);
  if HasSpecial then
    Exit(False);
  if (not fFullrange) and (FCount = 1) then
  begin
    aValue := fRange[0];
    Exit(True);
  end;
  Result := False;
end;

function TCronPart.TryGetStep(out aStart, aStep: Word; out aCoversFullRange: Boolean): Boolean;
var
  i: Integer;
  lStep: Integer;
begin
  aStart := 0;
  aStep := 0;
  aCoversFullRange := False;

  if fNoSpec then
    Exit(False);
  if HasSpecial then
    Exit(False);

  if fFullrange then
  begin
    aStart := FValidFrom;
    aStep := 1;
    aCoversFullRange := True;
    Exit(True);
  end;

  if FCount = 0 then
    Exit(False);

  aStart := fRange[0];
  if FCount = 1 then
  begin
    aStep := 0;
    Exit(True);
  end;

  lStep := fRange[1] - fRange[0];
  if lStep <= 0 then
    Exit(False);

  for i := 2 to FCount - 1 do
    if (fRange[i] - fRange[i - 1]) <> lStep then
      Exit(False);

  aStep := lStep;
  if (aStart = FValidFrom) and (fRange[FCount - 1] = FValidTo) then
    aCoversFullRange := ((FValidTo - FValidFrom) div aStep + 1) = FCount;

  Result := True;
end;

function TCronPart.TryDescribeCadence(out aStart, aStep: Word): Boolean;
var
  lFull: Boolean;
begin
  Result := TryGetStep(aStart, aStep, lFull) and (aStep > 0);
  if Result and not lFull then
    // The step-one phrase has no starting offset. Other steps name their
    // start and imply every remaining value up to the field maximum.
    Result := ((aStep > 1) or (aStart = FValidFrom)) and
      (FCount = (FValidTo - aStart) div aStep + 1);
end;

function TCronPart.GetValues(out aValues: TWordArray): Boolean;
begin
  SetLength(aValues, 0);
  if fNoSpec then
    Exit(False);
  if HasSpecial then
    Exit(False);
  if fFullrange then
    Exit(False);
  if FCount = 0 then
    Exit(False);

  SetLength(aValues, FCount);
  if FCount > 0 then
    Move(fRange[0], aValues[0], SizeOf(fRange[0]) * FCount);
  Result := True;
end;

function TCronPart.DescribeDomItem(const aItem: TDomItem; const aInList: Boolean;
  const aTable: TCronLanguageTable): string;
begin
  // The counted templates hold the singular for n = 1 ("minus 1 day").
  case aItem.fModifier of
    TCronDomModifier.cdmLastDay:
      if aItem.fValue = 0 then Result := aTable.Texts[ctLastDay]
      else Result := FormatCountText(aTable, ccLastDayMinus, aItem.fValue, '', '');
    TCronDomModifier.cdmLastWeekday:
      if aItem.fValue = 0 then Result := aTable.Texts[ctLastWeekday]
      else Result := FormatCountText(aTable, ccLastWeekdayMinus, aItem.fValue, '', '');
    TCronDomModifier.cdmLastDayNearestWeekday:
      if aItem.fValue = 0 then Result := aTable.Texts[ctNearestToLastDay]
      else Result := FormatCountText(aTable, ccNearestToLastDayMinus, aItem.fValue, '', '');
    TCronDomModifier.cdmNearestWeekday:
      if aInList then
        Result := Format(aTable.Texts[ctWeekdayNearestDay], [FormatDayNumber(aTable, aItem.fValue)])
      else
        Result := Format(aTable.Texts[ctNearestWeekdayTo], [FormatDayNumber(aTable, aItem.fValue)]);
  else
    Result := '';
  end;
end;

function TCronPart.DescribeFirstDomItem(const aTable: TCronLanguageTable): string;
begin
  if Length(fDomItems) = 0 then
    Exit('');
  Result := DescribeDomItem(fDomItems[0], False, aTable);
end;

function TCronPart.DescribeDomSpecial: string;
begin
  Result := DescribeFirstDomItem(CronLanguageTable(clEnglish));
end;

function TCronPart.HasModifierList: Boolean;
begin
  Result := HasSpecial and (Pos(',', FData) > 0);
end;

function TCronPart.DescribeDays(const aAsCondition: Boolean; const aTable: TCronLanguageTable): string;
var
  lDom: TDomItem;
  lDow: TDowItem;
  lText, lMonthRelativeFormat, lJoiner: string;
  lValues: TArray<string>;
  i, lCount: Integer;
  lIndex: Word;

  procedure Add(const aText: string);
  begin
    lValues[lCount] := aText;
    Inc(lCount);
  end;

begin
  Result := '';
  if IsAny then
    Exit;

  lJoiner := aTable.Texts[ctListAnd];
  if aAsCondition then
    lJoiner := aTable.Texts[ctListOr];
  SetLength(lValues, FCount + Length(fDomItems) + Length(fDowItems));
  lCount := 0;
  if fPartKind = ckDayOfTheMonth then
  begin
    for i := 0 to FCount - 1 do
      Add(Format(aTable.Texts[ctDay], [FormatDayNumber(aTable, fRange[i])]));
    for lDom in fDomItems do
      Add(DescribeDomItem(lDom, True, aTable));
  end else begin
    if aAsCondition then
      lMonthRelativeFormat := aTable.Texts[ctConditionMonthRelativeDay]
    else
      lMonthRelativeFormat := aTable.Texts[ctMonthRelativeDay];
    for i := 0 to FCount - 1 do
      if aAsCondition then
        Add(Format(aTable.Texts[ctConditionWeekday], [FormatDowName(fRange[i], aTable)]))
      else if TryDowTableIndex(fRange[i], lIndex) then
        Add(aTable.EveryWeekdays[lIndex])
      else
        Add(Format(aTable.Texts[ctEveryWeekdayNumber], [CronIntToStr(fRange[i])]));
    for lDow in fDowItems do
    begin
      // Stored weekday values are 0..7, so the table index is always valid here.
      if not TryDowTableIndex(lDow.fValue, lIndex) then
        lText := CronIntToStr(lDow.fValue)
      else if lDow.fModifier = TCronDowModifier.cdwLastWeekday then
        lText := aTable.LastWeekdays[lIndex]
      else
        lText := aTable.NthWeekdays[lDow.fNth, lIndex];
      Add(Format(lMonthRelativeFormat, [lText]));
    end;
  end;

  Result := lValues[0];
  for i := 1 to lCount - 1 do
    if i = lCount - 1 then
      Result := Result + lJoiner + lValues[i]
    else
      Result := Result + aTable.Texts[ctListComma] + lValues[i];
end;

procedure TCronPart.Parse;
var
  x: integer;
  l: TArray<string>;
  lToken: string;
  lIsList: Boolean;
begin
  Clear;

  if Trim(FData) = '' then
  begin
    fFullrange := True;
    fRange := NIL;
    FCount := 0;
    Exit;
  end;

  if FData = '*' then
  begin
    fFullrange := True;
    fRange := NIL;
    FCount := 0;
  end
  else
  begin
    if (Length(FData) > 0) and ((FData[1] = ',') or (FData[Length(FData)] = ',') or (Pos(',,', FData) > 0)) then
      raise Exception.Create('Invalid cron token');

    l := CronSplitChar(FData, ',');
    lIsList := Length(l) > 1;
    if lIsList then
      for x := 0 to High(l) do
        if Trim(l[x]) = '*' then
          raise Exception.Create('Invalid cron token');

    for x := 0 to High(l) do
    begin
      lToken := Trim(l[x]);
      if lToken = '' then
        raise Exception.Create('Invalid cron token');
      if TryParseSpecialToken(lToken, lIsList) then
        l[x] := '';
    end;

    for lToken in l do
      if lToken <> '' then
        ParsePart(lToken);
  end;
end;

procedure TCronPart.ParsePart(const Value: string);
var
  iR: integer;
  RangeTo: Integer;
  RangeFrom: Integer;
  s: string;
  Repeater: integer;
  iSlash: Integer;
  lIsStar: Boolean;

  procedure AddRange(const aFrom, aTo, aStep: Integer);
  var
    v: Integer;
  begin
    v := aFrom;
    while v <= aTo do
    begin
      Add2Range(v);
      // The remaining distance is bounded by the validated field range.
      if aStep > aTo - v then
        Break;
      Inc(v, aStep);
    end;
  end;

  procedure AddWrappedRange(const aFrom, aTo, aStep: Integer);
  var
    lWidth, lSpan, i: Integer;
  begin
    lWidth := FValidTo - FValidFrom + 1;
    lSpan := FValidTo - aFrom + 1 + aTo - FValidFrom + 1;
    // The iteration bound keeps i * aStep below the span, even for MaxInt steps.
    for i := 0 to (lSpan - 1) div aStep do
      Add2Range(FValidFrom + ((aFrom - FValidFrom + i * aStep) mod lWidth));
  end;
begin

  s := Trim(Value);
  if s = '' then
    raise Exception.Create('Invalid cron token');
  if TryParseHashedToken(s) then
    Exit;
  if Pos('?', s) > 0 then
    raise Exception.Create('Invalid cron token');
  iSlash := Pos('/', s);
  if iSlash > 0 then
  begin
    Repeater := ParseCronStep(Copy(s, iSlash + 1, MaxInt));
    s := Copy(s, 1, iSlash - 1);
  end else
    Repeater := 1;

  iR := Pos('-', s);
  lIsStar := (s = '*');
  if lIsStar then
  begin
    RangeFrom := FValidFrom;
    RangeTo := FValidTo;
  end else if iR > 0 then
  begin
    RangeFrom := ParseCronInteger(ResolveValueName(Copy(s, 1, iR - 1)));
    RangeTo := ParseCronInteger(ResolveValueName(Copy(s, iR + 1, MaxInt)));
  end else
  begin
    RangeFrom := ParseCronInteger(ResolveValueName(s));
    if iSlash > 0 then
    begin
      if (fPartKind = ckDayOfTheWeek) and fDowOneBased then
        RangeTo := 7
      else
        RangeTo := FValidTo; // n/k => n..max
    end
    else
      RangeTo := RangeFrom;
  end;

  // In zero-based numbering, 0-7 spans the week, not the singleton Sunday.
  // Drop the duplicate endpoint before normalization; stepping still starts at 0.
  if (fPartKind = ckDayOfTheWeek) and not fDowOneBased and
    (iR > 0) and (RangeFrom = 0) and (RangeTo = 7) then
    RangeTo := FValidTo;

  if not (lIsStar and (fPartKind = ckDayOfTheWeek) and fDowOneBased) then
  begin
    RangeFrom := NormalizeDowValue(RangeFrom);
    RangeTo := NormalizeDowValue(RangeTo);
  end;

  if (RangeFrom < FValidFrom) or (RangeFrom > FValidTo) then
    raise Exception.Create('Cron value out of range');
  if (RangeTo < FValidFrom) or (RangeTo > FValidTo) then
    raise Exception.Create('Cron value out of range');

  if (iR > 0) and (RangeTo < RangeFrom) then
  begin
    if fPartKind in [ckDayOfTheMonth, ckYear] then
      raise Exception.Create('Invalid cron range');
    AddWrappedRange(RangeFrom, RangeTo, Repeater);
    Exit;
  end;

  AddRange(RangeFrom, RangeTo, Repeater);
end;

function TCronPart.PushDayOfMonth(var NextDate: TDateTime): boolean;
var
  y, m, d: Word;
begin
  if fNoSpec then
    Exit(True);

  if HasSpecial then
    Exit(PushSpecialDay(NextDate));

  if Fullrange then
    Exit(True);

  DecodeDate(NextDate, y, m, d);
  Result := PushDayOfMonthFrom(NextDate, y, m, d, NextVal(d));
end;

function TCronPart.PushDayOfMonthFrom(var aDate: TDateTime; const y, m, d, aNextDay: Word): Boolean;
begin
  Result := True;
  if aNextDay < d then
  begin
    aDate := EncodeDateTime(y, m, aNextDay, 0, 0, 0, 0);
    aDate := IncMonth(aDate);
    Result := False;
  end else if aNextDay > d then
  begin
    if aNextDay <= DaysInAMonth(y, m) then
      aDate := EncodeDateTime(y, m, aNextDay, 0, 0, 0, 0)
    else begin
      aDate := EncodeDateTime(y, m, 1, 0, 0, 0, 0);
      aDate := IncMonth(aDate);
      Result := False;
    end;
  end;
end;

function TCronPart.PushDayOfWeek(var NextDate: TDateTime): boolean;
var
  lDow: Word;
begin
  if fNoSpec then
    Exit(True);

  if HasSpecial then
    Exit(PushSpecialDay(NextDate));

  if Fullrange then
    Exit(True);

  // Internal DOW: 0 = Sunday, 1 = Monday, ... 6 = Saturday.
  lDow := DayOfTheWeek(NextDate) mod 7;
  Result := PushDayOfWeekFrom(NextDate, lDow, NextVal(lDow));
end;

function TCronPart.PushDayOfWeekFrom(var aDate: TDateTime; const aDow, aNextDow: Word): Boolean;
var
  lStamp: TTimeStamp;
begin
  Result := aNextDow = aDow;
  if Result then
    Exit;

  // Keep the RTL-normalized midnight independent of the weekday (FPC truncates it).
  lStamp := DateTimeToTimeStamp(aDate);
  aDate := lStamp.Date - DateDelta;
  if aNextDow > aDow then
    aDate := aDate + (aNextDow - aDow)
  else
    aDate := aDate + (7 - aDow) + aNextDow;
end;

function TCronPart.PushHour(var NextDate: TDateTime): boolean;
var
  v, i, h, m, s, ms: Word;
  lStamp: TTimeStamp;
  lDate: TDateTime;
begin
  Result := True;
  if not Fullrange then
  begin
    lStamp := DateTimeToTimeStamp(NextDate);
    DecodeSearchClock(lStamp, h, m, s, ms);
    lDate := lStamp.Date - DateDelta;
    v := h;
    i := NextVal(v);
    if i < v then
    begin
      Result := false;
      NextDate := lDate + 1 + i * OneHour;
    end
    else if i > v then
      NextDate := lDate + i * OneHour;
  end;
end;

function TCronPart.PushMinute(var NextDate: TDateTime): boolean;
var
  h, m, s, ms, v, i: Word;
  lStamp: TTimeStamp;
  lDate: TDateTime;
begin
  Result := True;
  if not Fullrange then
  begin
    lStamp := DateTimeToTimeStamp(NextDate);
    DecodeSearchClock(lStamp, h, m, s, ms);
    lDate := lStamp.Date - DateDelta;
    v := m;
    i := NextVal(v);
    if i < v then
    begin
      Result := false;
      if h = 23 then
        NextDate := lDate + 1 + i * OneMinute
      else
        NextDate := lDate + (h + 1) * OneHour + i * OneMinute;
    end
    else if i > v then
    begin
      NextDate := lDate + h * OneHour + i * OneMinute;
    end;
  end;
end;

function TCronPart.PushMonth(var NextDate: TDateTime): boolean;
var
  y, d, v, i: word;
begin
  Result := True;
  if not Fullrange then
  begin
    DecodeDate(NextDate, y, v, d);
    i := NextVal(v);
    if i < v then
    begin
      NextDate := EncodeDateTime(y + 1, i, 1, 0, 0, 0, 0);
      Result := false;
    end
    else if i > v then
    begin
      NextDate := EncodeDateTime(y, i, 1, 0, 0, 0, 0)
    end;
  end;

end;

function TCronPart.PushSecond(var NextDate: TDateTime): boolean;
var
  h, m, s, ms, v, i: Word;
  lStamp: TTimeStamp;
  lDate: TDateTime;
begin
  Result := True;
  if not Fullrange then
  begin
    lStamp := DateTimeToTimeStamp(NextDate);
    DecodeSearchClock(lStamp, h, m, s, ms);
    lDate := lStamp.Date - DateDelta;
    v := s;
    i := NextVal(v);
    if i < v then
    begin
      Result := false;
      // Carry an integer day before adding the fractional clock.
      if (h = 23) and (m = 59) then
        NextDate := lDate + 1 + i * OneSecond
      else
        NextDate := lDate + h * OneHour + (m + 1) * OneMinute + i * OneSecond;
    end
    else if i > v then
    begin
      NextDate := lDate + h * OneHour + m * OneMinute + i * OneSecond;
    end;
  end;

end;

function TCronPart.PushYear(var NextDate: TDateTime): boolean;
var
  v, i: word;
begin
  Result := True;
  // Every year matches and the date is at least a day inside 1900..3000: skip the calendar decode.
  // FValidTo guards a part of another kind installed through the Year property.
  if (NextDate >= 2.0) and (NextDate < cLastSearchDay) and (FValidTo >= 3000) and Fullrange then
    Exit;
  v := YearOf(NextDate);
  if v > FValidTo then
  begin
    Result := false;
    Exit;
  end;

  if not Fullrange then
  begin
    i := self.NextVal(v);
    if i < v then
      Result := false
    else if i > v then
    begin
      NextDate := EncodeDateTime(i, 1, 1, 0, 0, 0, 0)
    end;
  end;
end;

function TCronPart.ResolveValueName(const s: string): string;
var
  i: Integer;
begin
  Result := s;
  if Length(s) <> 3 then
    Exit;

  case fPartKind of
    ckMonth:
      for i := Low(MonthNames) to High(MonthNames) do
        if CronSameTextAscii(s, MonthNames[i]) then
          Exit(CronIntToStr(i));
    ckDayOfTheWeek:
      for i := Low(DayNames) to High(DayNames) do
        if CronSameTextAscii(s, DayNames[i]) then
        begin
          // Sunday wraps to 0, or 1 in Quartz.
          if fDowOneBased then
            Exit(CronIntToStr(i mod 7 + 1));
          Exit(CronIntToStr(i mod 7));
        end;
  else
    Exit;
  end;
end;

procedure TCronPart.SetData(const Value: string);
begin
  if (FData <> Value) or fNeedsParse then
  begin
    FData := Value;
    Parse;
    fNeedsParse := False;
  end;
end;

{ TPlan }

function TPlan.asString: String;
const
  sep = ' ';

  function process(const s: string; aDefault: char = '*'): string;
  begin
    Result := Trim(s);
    if Result = '' then
      Result := aDefault;
  end;

var
  lYear: string;
begin
  case fDialect of
    cdStandard:
      Result :=
        process(Minute) + sep +
        process(Hour) + sep +
        process(DayOfTheMonth) + sep +
        process(Month) + sep +
        process(DayOfTheWeek);
    cdQuartzSecondsFirst:
      begin
        lYear := Trim(Year);
        Result :=
          process(Second, '0') + sep +
          process(Minute) + sep +
          process(Hour) + sep +
          process(DayOfTheMonth) + sep +
          process(Month) + sep +
          process(DayOfTheWeek);
        if (lYear <> '') and (lYear <> '*') then
          Result := Result + sep + lYear;
      end;
  else
    Result :=
      process(Minute) + sep +
      process(Hour) + sep +
      process(DayOfTheMonth) + sep +
      process(Month) + sep +
      process(DayOfTheWeek) + sep +
      process(Year) + sep +
      process(Second, '0') + sep +
      process(ExecutionLimit, '0');
  end;
end;

procedure TPlan.reset;
begin
  fDialect := cdMaxCron;
  Minute := '';
  Hour := '';
  DayOfTheMonth := '';
  Month := '';
  DayOfTheWeek := '';
  Year := '';
  Second := '0';
  ExecutionLimit := '0';
end;

procedure TPlan.setText(const Value: string);
var
  l: TArray<string>;
  s: string;
  x: integer;
  lDialect: TmaxCronDialect;
begin
  lDialect := fDialect;
  reset;
  fDialect := lDialect;

  s := StripCronComment(Value);
  s := NormalizeCommaWhitespace(s);
  s := Trim(s);
  if s = '' then
  begin
    case fDialect of
      cdStandard:
        raise Exception.Create('Cron plan must have exactly 5 fields');
      cdQuartzSecondsFirst:
        raise Exception.Create('Cron plan must have 6 or 7 fields');
    else
      raise Exception.Create('Cron plan must have at least 5 fields');
    end;
  end;
  if s[1] = '@' then
  begin
    if not TryApplyCronMacro(s, Self) then
      raise Exception.Create('Unknown cron macro');
    Exit;
  end;

  l := CronSplitWhitespace(s);
  begin

    case fDialect of
      cdStandard:
        if Length(l) <> 5 then
          raise Exception.Create('Cron plan must have exactly 5 fields');
      cdQuartzSecondsFirst:
        if (Length(l) < 6) or (Length(l) > 7) then
          raise Exception.Create('Cron plan must have 6 or 7 fields');
    else
      begin
        if Length(l) < 5 then
          raise Exception.Create('Cron plan must have at least 5 fields');
        if Length(l) > Length(parts) then
          raise Exception.Create('Cron plan has too many fields');
      end;
    end;

    for x := 0 to Length(l) - 1 do
      if (Length(l[x]) > 0) and ((l[x][1] = ',') or (l[x][Length(l[x])] = ',') or (Pos(',,', l[x]) > 0)) then
        raise Exception.Create('Invalid cron token');

    case fDialect of
      cdStandard:
        begin
          Minute := l[0];
          Hour := l[1];
          DayOfTheMonth := l[2];
          Month := l[3];
          DayOfTheWeek := l[4];
        end;
      cdQuartzSecondsFirst:
        begin
          Second := l[0];
          Minute := l[1];
          Hour := l[2];
          DayOfTheMonth := l[3];
          Month := l[4];
          DayOfTheWeek := l[5];
          if Length(l) > 6 then
            Year := l[6];
        end;
    else
      for x := 0 to Min(Length(parts), Length(l)) - 1 do
        parts[x] := l[x];
    end;
  end;

end;

end.
