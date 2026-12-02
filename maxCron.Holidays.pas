unit maxCron.Holidays;

{$I maxCron.inc}

interface

uses
  {$IFDEF FPC} SysUtils {$ELSE} System.SysUtils {$ENDIF};

const
  cMaxCronHolidayFirstYear = 1900;   // expansion window = cron year range
  cMaxCronHolidayLastYear = 3000;
  cMaxCronHolidayMaxDays = 1000000;  // expanded holiday days per calendar
  cMaxCronIcsMaxChars = 4194304;     // text length, or file size in bytes
  cMaxCronIcsMaxLineChars = 65536;   // one unfolded logical line
  cMaxCronIcsMaxEvents = 10000;      // VEVENT components
  cMaxCronIcsMaxRules = 20000;       // rules after EXDATE splitting
  cMaxCronIcsMaxDepth = 16;          // BEGIN/END nesting

type
  EMaxCronHolidayError = class(Exception);

  TMaxCronHolidayRuleKind = (hrkFixedDate, hrkEasterOffset, hrkNthWeekday, hrkLastWeekday);
  TMaxCronHolidayObservance = (hoNone, hoNearestWeekday); // Sat -> also Fri before, Sun -> also Mon after

  TMaxCronHolidayRule = record
    Name: string;
    Kind: TMaxCronHolidayRuleKind;
    Month: Integer;        // 1..12: fixed, nth, last
    Day: Integer;          // 1..31: fixed (must exist in some year: 2/29 ok, 2/30 invalid)
    Weekday: Integer;      // ISO 1 = Monday .. 7 = Sunday: nth, last
    Nth: Integer;          // 1..5: nth (a missing 5th weekday yields nothing that year)
    EasterOffset: Integer; // -365..365 days from Gregorian Easter Sunday
    DurationDays: Integer; // 0 or 1 = one day; up to 366 consecutive days from the rule date
    FirstYear: Integer;    // 0 = unbounded, else 1..9999
    LastYear: Integer;     // 0 = unbounded, else 1..9999, >= FirstYear
    Observance: TMaxCronHolidayObservance; // hoNearestWeekday requires DurationDays <= 1
    class function Fixed(const aMonth, aDay: Integer; const aName: string): TMaxCronHolidayRule; static;
    class function OneOff(const aYear, aMonth, aDay: Integer; const aName: string): TMaxCronHolidayRule; static; // requires a concrete year in 1900..3000
    class function Easter(const aOffsetDays: Integer; const aName: string): TMaxCronHolidayRule; static;
    class function NthWeekday(const aMonth, aWeekday, aNth: Integer; const aName: string): TMaxCronHolidayRule; static;
    class function LastWeekday(const aMonth, aWeekday: Integer; const aName: string): TMaxCronHolidayRule; static;
    function WithYears(const aFirstYear, aLastYear: Integer): TMaxCronHolidayRule;  // returns a modified copy
    function WithDays(const aDurationDays: Integer): TMaxCronHolidayRule;
    function WithObservance(const aObservance: TMaxCronHolidayObservance): TMaxCronHolidayRule;
  end;

  TMaxCronHoliday = record
    Date: TDateTime;  // whole day
    Name: string;     // names of coinciding holidays, '; '-joined in rule order, each name once
  end;

  /// Implementations shared across threads must be thread-safe. Assigning a
  /// custom calendar to an event reads Id and GetHolidays once on the assigning thread.
  /// Assign the calendar again to refresh the event's snapshot.
  IMaxCronHolidayCalendar = interface
    ['{E5E3B44B-4929-4D7D-82A0-0F6E44D5AB50}']
    /// Non-blank ID used by an event's schedule store.
    function GetId: string;
    /// Date part only. False outside 1900-01-01..3000-12-31 and for aDate < 0.
    function IsHoliday(const aDate: TDateTime): Boolean;
    /// Inclusive date range, ascending, clamped to the window; empty when aLastDate < aFirstDate.
    function GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
    property Id: string read GetId;
  end;

  /// Internal read-only handle. Only this unit can install storage, so a calendar
  /// cannot supply its own implementation of the operations used under scheduler locks.
  TMaxCronHolidayDaySet = record
  strict private
    type
      IStorage = interface
        function DayAt(const aIndex: Integer): Integer;
        function LowerBound(const aDay: Int64): Integer;
        function Contains(const aDay: Int64): Boolean;
        function TryRunLast(const aDay: Int64; out aLast: Int64): Boolean;
      end;
    var
      fStorage: IStorage;
  private
    type
      TStorage = class sealed(TInterfacedObject, IStorage)
      strict private
        fDays: TArray<Integer>;
      public
        constructor Create(const aDays: TArray<Integer>);
        function DayAt(const aIndex: Integer): Integer;
        function LowerBound(const aDay: Int64): Integer;
        function Contains(const aDay: Int64): Boolean;
        function TryRunLast(const aDay: Int64; out aLast: Int64): Boolean;
      end;
    class function Adopt(const aDays: TArray<Integer>): TMaxCronHolidayDaySet; static;
    function LowerBound(const aDay: Int64): Integer; inline;
    function DayAt(const aIndex: Integer): Integer; inline;
  public
    function IsEmpty: Boolean; inline;
    function Contains(const aDay: Int64): Boolean; inline;
    function TryRunLast(const aDay: Int64; out aLast: Int64): Boolean; inline;
  end;

  /// Internal maxCron interface for sharing a prebuilt holiday day set.
  IMaxCronHolidayDaySetSource = interface
    ['{D80568BB-07CD-4A28-AB52-DCE606854E7D}']
    function GetDaySet: TMaxCronHolidayDaySet;
  end;

  TMaxCronHolidays = class abstract
  public
    /// Raises EMaxCronHolidayError: empty Id after Trim, invalid rule (message names the rule index and field), or expansion exceeding the day or name storage limit.
    class function FromRules(const aId: string; const aRules: TArray<TMaxCronHolidayRule>): IMaxCronHolidayCalendar; static;
    /// 'PL', 'DE', 'US-FED', ASCII case-insensitive; Id is the canonical name. Unknown name raises EMaxCronHolidayError listing the known names.
    class function Profile(const aName: string): IMaxCronHolidayCalendar; static;
    class function ProfileRules(const aName: string): TArray<TMaxCronHolidayRule>; static;
    class function ProfileNames: TArray<string>; static; // ['PL', 'DE', 'US-FED']
    class function TryParseIcs(const aText: string; out aRules: TArray<TMaxCronHolidayRule>; out aError: string): Boolean; static;
    class function TryParseIcsFile(const aFileName: string; out aRules: TArray<TMaxCronHolidayRule>; out aError: string): Boolean; static;
    /// Parse, then FromRules; raises EMaxCronHolidayError(aError).
    class function FromIcs(const aId, aText: string): IMaxCronHolidayCalendar; static;
    class function FromIcsFile(const aId, aFileName: string): IMaxCronHolidayCalendar; static;
    /// Gregorian (Meeus/Jones/Butcher anonymous algorithm), years 1583..9999; raises outside.
    class function EasterSunday(const aYear: Integer): TDateTime; static;
  end;

// Internal snapshot and consecutive-run lookup for the scheduler.
function SnapshotHolidayDays(const aCalendar: IMaxCronHolidayCalendar;
  const aId: string): TMaxCronHolidayDaySet;
function DaySerialRunLast(const aDays: TArray<Integer>; const aDay: Int64; out aLast: Int64): Boolean;

implementation

uses
  {$IFDEF FPC}
  Classes, DateUtils, Generics.Collections, Math;
  {$ELSE}
  System.Classes, System.DateUtils, System.Generics.Collections, System.Math
  {$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF}
  {$IFDEF POSIX}, Posix.Unistd{$ENDIF};
  {$ENDIF}

const
  // TDateTime day serials for January 1, 1900 and December 31, 3000.
  cFirstDay = 2;
  cLastDay = 402133;
  cMaxHolidayNameChars = 4194304;
  cObservedSuffix = ' (observed)';

resourcestring
  rsInvalidRule = 'Invalid holiday rule %d: %s';
  rsEmptyId = 'Holiday calendar ID is empty';
  rsHolidaySnapshotLimit = 'Holiday calendar "%s" returned more than %d days.';
  rsTooManyDays = 'Holiday calendar expansion exceeds %d days';
  rsTooManyNameChars = 'Holiday calendar name storage exceeds %d characters';
  rsEasterYear = 'Gregorian Easter year %d is outside 1583..9999';
  rsUnknownProfile = 'Unknown holiday profile "%s". Known profiles: PL, DE, US-FED';

type
  THolidayStringBuilder = {$IFDEF FPC}TUnicodeStringBuilder{$ELSE}TStringBuilder{$ENDIF};

  THolidayOccurrence = record
    Day: Integer;
    NameIndex: Integer;
  end;

  TMaxCronHolidayCalendar = class(TInterfacedObject, IMaxCronHolidayCalendar, IMaxCronHolidayDaySetSource)
  private
    fId: string;
    fDays: TMaxCronHolidayDaySet;
    fNames: TArray<string>;
    function GetDaySet: TMaxCronHolidayDaySet;
    function GetId: string;
    function IsHoliday(const aDate: TDateTime): Boolean;
    function GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
  public
    constructor Create(const aId: string; const aDays: TArray<Integer>; const aNames: TArray<string>);
  end;

class function TMaxCronHolidayRule.Fixed(const aMonth, aDay: Integer; const aName: string): TMaxCronHolidayRule;
begin
  Result := Default(TMaxCronHolidayRule);
  Result.Kind := hrkFixedDate;
  Result.Month := aMonth;
  Result.Day := aDay;
  Result.Name := aName;
end;

class function TMaxCronHolidayRule.OneOff(const aYear, aMonth, aDay: Integer;
  const aName: string): TMaxCronHolidayRule;
begin
  Result := Fixed(aMonth, aDay, aName).WithYears(aYear, aYear);
  // Defer validation so FromRules can report the failing rule index.
  if (aYear < cMaxCronHolidayFirstYear) or (aYear > cMaxCronHolidayLastYear) then
    Result.FirstYear := -1;
end;

class function TMaxCronHolidayRule.Easter(const aOffsetDays: Integer; const aName: string): TMaxCronHolidayRule;
begin
  Result := Default(TMaxCronHolidayRule);
  Result.Kind := hrkEasterOffset;
  Result.EasterOffset := aOffsetDays;
  Result.Name := aName;
end;

class function TMaxCronHolidayRule.NthWeekday(const aMonth, aWeekday, aNth: Integer;
  const aName: string): TMaxCronHolidayRule;
begin
  Result := Default(TMaxCronHolidayRule);
  Result.Kind := hrkNthWeekday;
  Result.Month := aMonth;
  Result.Weekday := aWeekday;
  Result.Nth := aNth;
  Result.Name := aName;
end;

class function TMaxCronHolidayRule.LastWeekday(const aMonth, aWeekday: Integer;
  const aName: string): TMaxCronHolidayRule;
begin
  Result := Default(TMaxCronHolidayRule);
  Result.Kind := hrkLastWeekday;
  Result.Month := aMonth;
  Result.Weekday := aWeekday;
  Result.Name := aName;
end;

function TMaxCronHolidayRule.WithYears(const aFirstYear, aLastYear: Integer): TMaxCronHolidayRule;
begin
  Result := Self;
  Result.FirstYear := aFirstYear;
  Result.LastYear := aLastYear;
end;

function TMaxCronHolidayRule.WithDays(const aDurationDays: Integer): TMaxCronHolidayRule;
begin
  Result := Self;
  Result.DurationDays := aDurationDays;
end;

function TMaxCronHolidayRule.WithObservance(const aObservance: TMaxCronHolidayObservance): TMaxCronHolidayRule;
begin
  Result := Self;
  Result.Observance := aObservance;
end;

constructor TMaxCronHolidayCalendar.Create(const aId: string; const aDays: TArray<Integer>;
  const aNames: TArray<string>);
begin
  inherited Create;
  fId := aId;
  fDays := TMaxCronHolidayDaySet.Adopt(aDays);
  fNames := aNames;
end;

function TMaxCronHolidayCalendar.GetId: string;
begin
  Result := fId;
end;

function TMaxCronHolidayCalendar.GetDaySet: TMaxCronHolidayDaySet;
begin
  Result := fDays;
end;

constructor TMaxCronHolidayDaySet.TStorage.Create(const aDays: TArray<Integer>);
begin
  inherited Create;
  fDays := aDays;
end;

function TMaxCronHolidayDaySet.TStorage.DayAt(const aIndex: Integer): Integer;
begin
  Result := fDays[aIndex];
end;

function TMaxCronHolidayDaySet.TStorage.LowerBound(const aDay: Int64): Integer;
var
  lHigh, lMid: Integer;
begin
  Result := 0;
  lHigh := Length(fDays);
  while Result < lHigh do
  begin
    lMid := Result + (lHigh - Result) div 2;
    if fDays[lMid] < aDay then
      Result := lMid + 1
    else
      lHigh := lMid;
  end;
end;

function TMaxCronHolidayDaySet.TStorage.Contains(const aDay: Int64): Boolean;
var
  i: Integer;
begin
  i := LowerBound(aDay);
  Result := (i < Length(fDays)) and (fDays[i] = aDay);
end;

function DaySerialRunLast(const aDays: TArray<Integer>; const aDay: Int64; out aLast: Int64): Boolean;
var
  lLow, lHigh, lMid: Integer;
  lKey: Int64;
begin
  lLow := 0;
  lHigh := High(aDays);
  while lLow <= lHigh do
  begin
    lMid := (lLow + lHigh) shr 1;
    if aDays[lMid] < aDay then
      lLow := lMid + 1
    else if aDays[lMid] > aDay then
      lHigh := lMid - 1
    else begin
      // Strictly increasing days make day[i] - i monotone. Equality
      // extends exactly through the last day of the consecutive run.
      lKey := aDay - lMid;
      lLow := lMid;
      lHigh := High(aDays);
      while lLow < lHigh do
      begin
        lMid := (lLow + lHigh + 1) shr 1;
        if Int64(aDays[lMid]) - lMid = lKey then
          lLow := lMid
        else
          lHigh := lMid - 1;
      end;
      aLast := aDays[lLow];
      Exit(True);
    end;
  end;
  Result := False;
end;

function TMaxCronHolidayDaySet.TStorage.TryRunLast(const aDay: Int64; out aLast: Int64): Boolean;
begin
  Result := DaySerialRunLast(fDays, aDay, aLast);
end;

class function TMaxCronHolidayDaySet.Adopt(const aDays: TArray<Integer>): TMaxCronHolidayDaySet;
begin
  // Only fresh, sorted, unique arrays built by this unit reach this point.
  Result := Default(TMaxCronHolidayDaySet);
  if Length(aDays) <> 0 then
    Result.fStorage := TStorage.Create(aDays);
end;

function TMaxCronHolidayDaySet.IsEmpty: Boolean;
begin
  Result := fStorage = nil;
end;

function TMaxCronHolidayDaySet.DayAt(const aIndex: Integer): Integer;
begin
  Result := fStorage.DayAt(aIndex);
end;

function TMaxCronHolidayDaySet.LowerBound(const aDay: Int64): Integer;
begin
  Result := fStorage.LowerBound(aDay);
end;

function TMaxCronHolidayDaySet.Contains(const aDay: Int64): Boolean;
begin
  if IsEmpty then Exit(False);
  Result := fStorage.Contains(aDay);
end;

function TMaxCronHolidayDaySet.TryRunLast(const aDay: Int64; out aLast: Int64): Boolean;
begin
  if IsEmpty then Exit(False);
  Result := fStorage.TryRunLast(aDay, aLast);
end;

function SnapshotHolidayDays(const aCalendar: IMaxCronHolidayCalendar;
  const aId: string): TMaxCronHolidayDaySet;
var
  lFirst, lLast: TDateTime;
  lDays: TArray<Integer>;
  lHolidays: TArray<TMaxCronHoliday>;
  lHoliday: TMaxCronHoliday;
  lCount, i: Integer;
begin
  lFirst := EncodeDate(cMaxCronHolidayFirstYear, 1, 1);
  lLast := EncodeDate(cMaxCronHolidayLastYear, 12, 31);
  lHolidays := aCalendar.GetHolidays(lFirst, lLast);
  if Length(lHolidays) > cMaxCronHolidayMaxDays then
    raise EMaxCronHolidayError.CreateFmt(rsHolidaySnapshotLimit, [aId, cMaxCronHolidayMaxDays]);

  lDays := nil;
  SetLength(lDays, Length(lHolidays));
  lCount := 0;
  for lHoliday in lHolidays do
    if (lHoliday.Date >= lFirst) and (lHoliday.Date < lLast + 1) then
    begin
      lDays[lCount] := Trunc(lHoliday.Date);
      Inc(lCount);
    end;
  SetLength(lDays, lCount);
  if lCount < 2 then Exit(TMaxCronHolidayDaySet.Adopt(lDays));
  {$IFDEF FPC}TArrayHelper<Integer>.Sort(lDays);{$ELSE}TArray.Sort<Integer>(lDays);{$ENDIF}

  lCount := 1;
  for i := 1 to High(lDays) do
    if lDays[i] <> lDays[lCount - 1] then
    begin
      lDays[lCount] := lDays[i];
      Inc(lCount);
    end;
  SetLength(lDays, lCount);
  {$IFOPT C+}
  for i := 1 to High(lDays) do Assert(lDays[i - 1] < lDays[i]);
  {$ENDIF}
  Result := TMaxCronHolidayDaySet.Adopt(lDays);
end;

function TMaxCronHolidayCalendar.IsHoliday(const aDate: TDateTime): Boolean;
begin
  Result := False;
  if IsNan(aDate) or (aDate < cFirstDay) or (aDate >= cLastDay + 1) then
    Exit;
  Result := fDays.Contains(Trunc(aDate));
end;

function TMaxCronHolidayCalendar.GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
var
  lFirst, lLast, i: Integer;
begin
  Result := nil;
  if fDays.IsEmpty or IsNan(aFirstDate) or IsNan(aLastDate) or (aLastDate < aFirstDate) or
     (aLastDate < cFirstDay) or (aFirstDate >= cLastDay + 1) then
    Exit;
  lFirst := fDays.LowerBound(Trunc(Max(aFirstDate, cFirstDay)));
  lLast := fDays.LowerBound(Trunc(Min(aLastDate, cLastDay)) + 1);
  SetLength(Result, lLast - lFirst);
  for i := lFirst to lLast - 1 do
  begin
    Result[i - lFirst].Date := fDays.DayAt(i);
    Result[i - lFirst].Name := fNames[i];
  end;
end;

class function TMaxCronHolidays.EasterSunday(const aYear: Integer): TDateTime;
var
  aa, bb, cc, dd, ee, ff, gg, hh, ii, kk, ll, mm, nn: Integer;
begin
  if (aYear < 1583) or (aYear > 9999) then
    raise EMaxCronHolidayError.CreateFmt(rsEasterYear, [aYear]);

  // Meeus/Jones/Butcher Gregorian computus, with the published intermediate variables.
  aa := aYear mod 19;
  bb := aYear div 100;
  cc := aYear mod 100;
  dd := bb div 4;
  ee := bb mod 4;
  ff := (bb + 8) div 25;
  gg := (bb - ff + 1) div 3;
  hh := (19 * aa + bb - dd - gg + 15) mod 30;
  ii := cc div 4;
  kk := cc mod 4;
  ll := (32 + 2 * ee + 2 * ii - hh - kk) mod 7;
  mm := (aa + 11 * hh + 22 * ll) div 451;
  nn := hh + ll - 7 * mm + 114;
  Result := EncodeDate(aYear, nn div 31, nn mod 31 + 1);
end;

procedure ValidateRule(const aRule: TMaxCronHolidayRule; const aIndex: Integer);
  procedure Invalid(const aField: string);
  begin
    raise EMaxCronHolidayError.CreateFmt(rsInvalidRule, [aIndex, aField]);
  end;
var
  lDate: TDateTime;
begin
  if not (aRule.Kind in [hrkFixedDate, hrkEasterOffset, hrkNthWeekday, hrkLastWeekday]) then
    Invalid('Kind');
  if (aRule.FirstYear < 0) or (aRule.FirstYear > 9999) then
    Invalid('FirstYear');
  if (aRule.LastYear < 0) or (aRule.LastYear > 9999) or
     ((aRule.LastYear <> 0) and (aRule.LastYear < aRule.FirstYear)) then
    Invalid('LastYear');
  if (aRule.DurationDays < 0) or (aRule.DurationDays > 366) then
    Invalid('DurationDays');
  if not (aRule.Observance in [hoNone, hoNearestWeekday]) or
     ((aRule.Observance = hoNearestWeekday) and (aRule.DurationDays > 1)) then
    Invalid('Observance');

  if (aRule.Kind <> hrkEasterOffset) and ((aRule.Month < 1) or (aRule.Month > 12)) then
    Invalid('Month');
  case aRule.Kind of
    hrkFixedDate:
      if (aRule.Day < 1) or (aRule.Day > 31) or not TryEncodeDate(2000, aRule.Month, aRule.Day, lDate) then
        Invalid('Day');
    hrkEasterOffset:
      if (aRule.EasterOffset < -365) or (aRule.EasterOffset > 365) then
        Invalid('EasterOffset');
    hrkNthWeekday, hrkLastWeekday:
      if (aRule.Weekday < 1) or (aRule.Weekday > 7) then
        Invalid('Weekday');
  end;
  if (aRule.Kind = hrkNthWeekday) and ((aRule.Nth < 1) or (aRule.Nth > 5)) then
    Invalid('Nth');
end;

function TryRuleDate(const aRule: TMaxCronHolidayRule; const aYear: Integer; out aDate: TDateTime): Boolean;
var
  lAnchor: TDateTime;
  lDay, lMonthDays: Integer;
begin
  Result := True;
  case aRule.Kind of
    hrkFixedDate:
      Result := TryEncodeDate(aYear, aRule.Month, aRule.Day, aDate);
    hrkEasterOffset:
      aDate := TMaxCronHolidays.EasterSunday(aYear) + aRule.EasterOffset;
    hrkNthWeekday:
      begin
        lAnchor := EncodeDate(aYear, aRule.Month, 1);
        lDay := (aRule.Weekday - DayOfTheWeek(lAnchor) + 7) mod 7 + 7 * (aRule.Nth - 1) + 1;
        Result := TryEncodeDate(aYear, aRule.Month, lDay, aDate);
      end;
    hrkLastWeekday:
      begin
        lMonthDays := DaysInAMonth(aYear, aRule.Month);
        lAnchor := EncodeDate(aYear, aRule.Month, lMonthDays);
        aDate := lAnchor - (DayOfTheWeek(lAnchor) - aRule.Weekday + 7) mod 7;
      end;
  end;
end;

class function TMaxCronHolidays.FromRules(const aId: string;
  const aRules: TArray<TMaxCronHolidayRule>): IMaxCronHolidayCalendar;
var
  lId: string;
  lOccurrences: TList<THolidayOccurrence>;
  lDays, lDayStarts, lOrderedNames: TArray<Integer>;
  lNames: TArray<string>;
  lSeen: TDictionary<string, Boolean>;
  lStoredNames: TDictionary<string, string>;
  lName: string;
  lBuilder: THolidayStringBuilder;
  lRule: TMaxCronHolidayRule;
  lDate: TDateTime;
  lFirstYear, lLastYear, lYear, lDay, lOffset, lCount, i: Integer;
  lPreviousStart, lPreviousCount, lStoredChars, lMinDay, lMaxDay: Integer;
  lStart, lEnd: Integer;

  procedure AddDay(const aDay, aNameIndex: Integer);
  var
    lOccurrence: THolidayOccurrence;
  begin
    if (aDay < cFirstDay) or (aDay > cLastDay) then
      Exit;
    if lOccurrences.Count = cMaxCronHolidayMaxDays then
      raise EMaxCronHolidayError.CreateFmt(rsTooManyDays, [cMaxCronHolidayMaxDays]);
    lOccurrence.Day := aDay;
    lOccurrence.NameIndex := aNameIndex;
    lOccurrences.Add(lOccurrence);
    lMinDay := Min(lMinDay, aDay);
    lMaxDay := Max(lMaxDay, aDay);
  end;

  procedure GroupOccurrences;
  var
    lIndex, lDayIndex, lTotal: Integer;
    lOccurrence: THolidayOccurrence;
  begin
    if lOccurrences.Count = 0 then
      Exit;
    SetLength(lDayStarts, lMaxDay - lMinDay + 2);
    SetLength(lOrderedNames, lOccurrences.Count);
    for lOccurrence in lOccurrences do
      Inc(lDayStarts[lOccurrence.Day - lMinDay]);
    lTotal := 0;
    for lDayIndex := 0 to High(lDayStarts) do
    begin
      Inc(lTotal, lDayStarts[lDayIndex]);
      lDayStarts[lDayIndex] := lTotal;
    end;
    // Filling each bucket backwards preserves the original rule order within a day.
    for lIndex := lOccurrences.Count - 1 downto 0 do
    begin
      lOccurrence := lOccurrences[lIndex];
      lDayIndex := lOccurrence.Day - lMinDay;
      Dec(lDayStarts[lDayIndex]);
      lOrderedNames[lDayStarts[lDayIndex]] := lOccurrence.NameIndex;
    end;
  end;

  function OccurrenceName(const aIndex: Integer): string;
  var
    lNameIndex: Integer;
  begin
    lNameIndex := lOrderedNames[aIndex];
    Result := aRules[lNameIndex div 2].Name;
    if Odd(lNameIndex) then
    begin
      if Length(Result) > cMaxHolidayNameChars - Length(cObservedSuffix) then
        raise EMaxCronHolidayError.CreateFmt(rsTooManyNameChars, [cMaxHolidayNameChars]);
      Result := Result + cObservedSuffix;
    end;
  end;

  function MatchesPreviousDay(const aStart, aCount: Integer): Boolean;
  var
    lIndex: Integer;
  begin
    if aCount <> lPreviousCount then
      Exit(False);
    for lIndex := 0 to aCount - 1 do
      if lOrderedNames[aStart + lIndex] <> lOrderedNames[lPreviousStart + lIndex] then
        Exit(False);
    Result := True;
  end;

  function MergeNames(const aStart, aEnd: Integer): string;
  var
    lCandidate: string;
    lIndex, lSeparatorLength: Integer;
  begin
    if aEnd = aStart + 1 then
      Exit(OccurrenceName(aStart));

    lSeen.Clear;
    lBuilder.Clear;
    for lIndex := aStart to aEnd - 1 do
    begin
      lCandidate := OccurrenceName(lIndex);
      if (lCandidate = '') or lSeen.ContainsKey(lCandidate) then
        Continue;
      lSeparatorLength := 0;
      if lBuilder.Length > 0 then
        lSeparatorLength := 2;
      if Length(lCandidate) > cMaxHolidayNameChars - lBuilder.Length - lSeparatorLength then
        raise EMaxCronHolidayError.CreateFmt(rsTooManyNameChars, [cMaxHolidayNameChars]);
      lSeen.Add(lCandidate, True);
      if lSeparatorLength <> 0 then
        lBuilder.Append('; ');
      lBuilder.Append(lCandidate);
    end;
    Result := lBuilder.ToString(0, lBuilder.Length);
  end;

  function StoreName(const aName: string): string;
  begin
    if Length(aName) > cMaxHolidayNameChars then
      raise EMaxCronHolidayError.CreateFmt(rsTooManyNameChars, [cMaxHolidayNameChars]);
    if lStoredNames.TryGetValue(aName, Result) then
      Exit;
    if Length(aName) > cMaxHolidayNameChars - lStoredChars then
      raise EMaxCronHolidayError.CreateFmt(rsTooManyNameChars, [cMaxHolidayNameChars]);
    Inc(lStoredChars, Length(aName));
    lStoredNames.Add(aName, aName);
    Result := aName;
  end;

begin
  lId := Trim(aId);
  if lId = '' then
    raise EMaxCronHolidayError.Create(rsEmptyId);

  lMinDay := cLastDay;
  lMaxDay := cFirstDay;
  lOccurrences := TList<THolidayOccurrence>.Create;
  try
    for i := 0 to High(aRules) do
    begin
      lRule := aRules[i];
      ValidateRule(lRule, i);
      lFirstYear := Max(cMaxCronHolidayFirstYear - 1, lRule.FirstYear);
      lLastYear := cMaxCronHolidayLastYear + 1;
      if lRule.LastYear <> 0 then
        lLastYear := Min(lLastYear, lRule.LastYear);
      for lYear := lFirstYear to lLastYear do
      begin
        if not TryRuleDate(lRule, lYear, lDate) then
          Continue;
        lDay := Trunc(lDate);
        for lOffset := 0 to Max(lRule.DurationDays, 1) - 1 do
          AddDay(lDay + lOffset, i * 2);
        if lRule.Observance = hoNearestWeekday then
          case DayOfTheWeek(lDate) of
            6: AddDay(lDay - 1, i * 2 + 1);
            7: AddDay(lDay + 1, i * 2 + 1);
          end;
      end;
    end;

    GroupOccurrences;
    FreeAndNil(lOccurrences);
    if Length(lOrderedNames) = 0 then
      Exit(TMaxCronHolidayCalendar.Create(lId, nil, nil));
    SetLength(lDays, Min(Length(lOrderedNames), Length(lDayStarts) - 1));
    SetLength(lNames, Length(lDays));
    lSeen := TDictionary<string, Boolean>.Create;
    try
      lStoredNames := TDictionary<string, string>.Create;
      try
        lBuilder := THolidayStringBuilder.Create;
        try
          lCount := 0;
          lPreviousStart := 0;
          lPreviousCount := 0;
          lStoredChars := 0;
          for i := 0 to High(lDayStarts) - 1 do
          begin
            lStart := lDayStarts[i];
            lEnd := lDayStarts[i + 1];
            if lStart = lEnd then
              Continue;
            // Multi-day events often produce identical successive groups.
            if not MatchesPreviousDay(lStart, lEnd - lStart) then
              lName := StoreName(MergeNames(lStart, lEnd));
            lDays[lCount] := lMinDay + i;
            lNames[lCount] := lName;
            Inc(lCount);
            lPreviousStart := lStart;
            lPreviousCount := lEnd - lStart;
          end;
        finally
          lBuilder.Free;
        end;
      finally
        lStoredNames.Free;
      end;
    finally
      lSeen.Free;
    end;
    SetLength(lDays, lCount);
    SetLength(lNames, lCount);
    Result := TMaxCronHolidayCalendar.Create(lId, lDays, lNames);
  finally
    lOccurrences.Free;
  end;
end;

function AsciiUpper(const aText: string): string;
var
  i: Integer;
begin
  Result := aText;
  for i := 1 to Length(Result) do
    if CharInSet(Result[i], ['a'..'z']) then
      Result[i] := Char(Ord(Result[i]) - (Ord('a') - Ord('A')));
end;

class function TMaxCronHolidays.ProfileNames: TArray<string>;
begin
  Result := ['PL', 'DE', 'US-FED'];
end;

class function TMaxCronHolidays.Profile(const aName: string): IMaxCronHolidayCalendar;
begin
  Result := FromRules(AsciiUpper(aName), ProfileRules(aName));
end;

class function TMaxCronHolidays.ProfileRules(const aName: string): TArray<TMaxCronHolidayRule>;
var
  lName: string;

  function Observed(const aMonth, aDay: Integer; const aTitle: string): TMaxCronHolidayRule;
  begin
    Result := TMaxCronHolidayRule.Fixed(aMonth, aDay, aTitle).WithObservance(hoNearestWeekday);
  end;

begin
  lName := AsciiUpper(aName);
  if lName = 'PL' then
  begin
    // Act of 18 Jan 1951, art. 1 (Dz.U. 2025 poz. 296), and its amendments:
    // Epiphany 2010 nr 224 poz. 1459; Constitution Day 1990 nr 28 poz. 160;
    // Assumption 1989 nr 29 poz. 154; Independence Day 1989 nr 6 poz. 34;
    // Christmas Eve 2024 poz. 1965; centenary holiday 2018 poz. 2117.
    Result := [
      TMaxCronHolidayRule.Fixed(1, 1, 'New Year''s Day'),
      TMaxCronHolidayRule.Fixed(1, 6, 'Epiphany').WithYears(2011, 0),
      TMaxCronHolidayRule.Easter(0, 'Easter Sunday'),
      TMaxCronHolidayRule.Easter(1, 'Easter Monday'),
      TMaxCronHolidayRule.Fixed(5, 1, 'State Holiday'),
      TMaxCronHolidayRule.Fixed(5, 3, 'Constitution Day').WithYears(1990, 0),
      TMaxCronHolidayRule.Easter(49, 'Pentecost Sunday'),
      TMaxCronHolidayRule.Easter(60, 'Corpus Christi'),
      TMaxCronHolidayRule.Fixed(8, 15, 'Assumption').WithYears(1989, 0),
      TMaxCronHolidayRule.Fixed(11, 1, 'All Saints'' Day'),
      TMaxCronHolidayRule.Fixed(11, 11, 'Independence Day').WithYears(1989, 0),
      TMaxCronHolidayRule.OneOff(2018, 11, 12, 'Centenary of Independence'),
      TMaxCronHolidayRule.Fixed(12, 24, 'Christmas Eve').WithYears(2025, 0),
      TMaxCronHolidayRule.Fixed(12, 25, 'Christmas Day'),
      TMaxCronHolidayRule.Fixed(12, 26, 'Second Day of Christmas')];
  end else if lName = 'DE' then
  begin
    // Common dates in the public holiday acts of the 16 Laender (including
    // their one-off 2017 Reformation Day provisions); Einigungsvertrag art. 2(2).
    Result := [
      TMaxCronHolidayRule.Fixed(1, 1, 'New Year''s Day'),
      TMaxCronHolidayRule.Easter(-2, 'Good Friday'),
      TMaxCronHolidayRule.Easter(1, 'Easter Monday'),
      TMaxCronHolidayRule.Fixed(5, 1, 'Labour Day'),
      TMaxCronHolidayRule.Easter(39, 'Ascension Day'),
      TMaxCronHolidayRule.Easter(50, 'Whit Monday'),
      TMaxCronHolidayRule.Fixed(10, 3, 'German Unity Day').WithYears(1990, 0),
      TMaxCronHolidayRule.OneOff(2017, 10, 31, 'Reformation Day'),
      TMaxCronHolidayRule.Fixed(12, 25, 'Christmas Day'),
      TMaxCronHolidayRule.Fixed(12, 26, 'Second Day of Christmas')];
  end else if lName = 'US-FED' then
  begin
    // 5 U.S.C. 6103(a)-(b) and Executive Order 11582 (observed days).
    // Pub. L. 98-144 (MLK), 90-363 (uniform Monday holidays),
    // 117-17 (Juneteenth), and 94-97 (Veterans Day).
    Result := [
      Observed(1, 1, 'New Year''s Day'),
      TMaxCronHolidayRule.NthWeekday(1, 1, 3, 'Birthday of Martin Luther King, Jr.').WithYears(1986, 0),
      TMaxCronHolidayRule.NthWeekday(2, 1, 3, 'Washington''s Birthday').WithYears(1971, 0),
      TMaxCronHolidayRule.LastWeekday(5, 1, 'Memorial Day').WithYears(1971, 0),
      Observed(6, 19, 'Juneteenth National Independence Day').WithYears(2021, 0),
      Observed(7, 4, 'Independence Day'),
      TMaxCronHolidayRule.NthWeekday(9, 1, 1, 'Labor Day'),
      TMaxCronHolidayRule.NthWeekday(10, 1, 2, 'Columbus Day').WithYears(1971, 0),
      Observed(11, 11, 'Veterans Day').WithYears(1978, 0),
      TMaxCronHolidayRule.NthWeekday(11, 4, 4, 'Thanksgiving Day'),
      Observed(12, 25, 'Christmas Day')];
  end else begin
    raise EMaxCronHolidayError.CreateFmt(rsUnknownProfile, [aName]);
  end;
end;

resourcestring
  rsIcsLine = 'ICS line %d: %s';
  rsIcsSize = 'input exceeds %d characters';
  rsIcsLineSize = 'unfolded line exceeds %d characters';
  rsIcsEvents = 'event count exceeds %d';
  rsIcsRules = 'rule count exceeds %d';
  rsIcsDepth = 'component depth exceeds %d';
  rsIcsContentLine = 'invalid content line';
  rsIcsCalendar = 'expected BEGIN:VCALENDAR';
  rsIcsMissingEnd = 'missing END component';
  rsIcsMismatch = 'mismatched END component';
  rsIcsAfterEnd = 'content after END:VCALENDAR';
  rsIcsCalscale = 'CALSCALE must be GREGORIAN';
  rsIcsMissingStart = 'missing DTSTART';
  rsIcsDuplicate = 'repeated %s is not supported';
  rsIcsUnsupported = '%s is not supported';
  rsIcsTimed = 'timed event in %s; use an all-day date';
  rsIcsDate = 'invalid %s date; expected YYYYMMDD';
  rsIcsSpan = 'DTEND must be 1..366 days after DTSTART';
  rsIcsRRule = 'unsupported or invalid RRULE part %s';
  rsIcsFreq = 'RRULE requires FREQ=YEARLY';
  rsIcsCountUntil = 'RRULE COUNT and UNTIL cannot be combined';
  rsIcsFileSize = 'file exceeds %d bytes';
  rsIcsFileUtf8 = 'invalid UTF-8';
  rsIcsRead = 'cannot read %s: %s';

type
  TIcsProperty = record
    Name, Parameters, Value: string;
    Line: Integer;
  end;

  TIcsParser = class
  private
    fText: string;
    fNext, fPhysicalLine, fLastLine, fDepth, fEventCount: Integer;
    fError: string;
    fStack: array[1..cMaxCronIcsMaxDepth] of string;
    fEvent: TList<TIcsProperty>;
    fRules: TList<TMaxCronHolidayRule>;
    fExcluded: TList<Integer>;
    function Fail(const aLine: Integer; const aReason: string): Boolean;
    function TryReadLine(out aText: string; out aLine: Integer): Boolean;
    function TryReadProperty(const aText: string; const aLine: Integer; out aProperty: TIcsProperty): Boolean;
    function TryProcess(const aProperty: TIcsProperty): Boolean;
    function TryProcessEvent(const aEndLine: Integer): Boolean;
    function TryDateParameters(const aProperty: TIcsProperty): Boolean;
    function TryAllDayValue(const aProperty: TIcsProperty; const aValue: string; out aDate: TDateTime): Boolean;
    function TryLastYear(const aProperty: TIcsProperty; const aYear, aMonth, aDay: Word;
      out aLastYear: Integer): Boolean;
    function TryAddRule(const aLine, aStartYear, aLastYear: Integer; const aRule: TMaxCronHolidayRule): Boolean;
  public
    function TryParse(const aText: string; out aRules: TArray<TMaxCronHolidayRule>; out aError: string): Boolean;
  end;

// Return the first delimiter outside a quoted parameter value.
function Separator(const aText: string; const aStart: Integer; const aDelimiter: Char): Integer;
var
  lQuoted: Boolean;
  i: Integer;
begin
  lQuoted := False;
  for i := aStart to Length(aText) do
    if aText[i] = '"' then
      lQuoted := not lQuoted
    else if (aText[i] = aDelimiter) and not lQuoted then
      Exit(i);
  Result := 0;
end;

function NextToken(const aText: string; var aStart: Integer; const aDelimiter: Char): string;
var
  lEnd: Integer;
begin
  lEnd := Separator(aText, aStart, aDelimiter);
  if lEnd = 0 then
    lEnd := Length(aText) + 1;
  Result := Copy(aText, aStart, lEnd - aStart);
  aStart := lEnd + 1;
end;

function TryDigits(const aText: string; const aStart, aCount: Integer; out aNumber: Integer): Boolean;
var
  i, lDigit: Integer;
begin
  aNumber := 0;
  if (aCount <= 0) or (aStart + aCount - 1 > Length(aText)) then
    Exit(False);
  for i := aStart to aStart + aCount - 1 do
  begin
    lDigit := Ord(aText[i]) - Ord('0');
    if (lDigit < 0) or (lDigit > 9) or (aNumber > (High(Integer) - lDigit) div 10) then
      Exit(False);
    aNumber := aNumber * 10 + lDigit;
  end;
  Result := True;
end;

function TryIcsDate(const aText: string; out aDate: TDateTime): Boolean;
var
  yy, mm, dd: Integer;
begin
  Result := (Length(aText) = 8) and TryDigits(aText, 1, 4, yy) and TryDigits(aText, 5, 2, mm) and
    TryDigits(aText, 7, 2, dd) and TryEncodeDate(yy, mm, dd, aDate);
end;

function TryUntilDate(const aText: string; out aDate: TDateTime): Boolean;
var
  hh, mm, ss: Integer;
begin
  if Length(aText) = 8 then
    Exit(TryIcsDate(aText, aDate));
  Result := (Length(aText) in [15, 16]) and (aText[9] = 'T') and
    ((Length(aText) = 15) or (aText[16] = 'Z')) and
    TryDigits(aText, 10, 2, hh) and (hh <= 23) and
    TryDigits(aText, 12, 2, mm) and (mm <= 59) and
    TryDigits(aText, 14, 2, ss) and (ss <= 60) and TryIcsDate(Copy(aText, 1, 8), aDate);
end;

function UnescapeSummary(const aText: string): string;
var
  i, lWrite: Integer;
begin
  SetLength(Result, Length(aText));
  i := 1;
  lWrite := 0;
  while i <= Length(aText) do
  begin
    Inc(lWrite);
    Result[lWrite] := aText[i];
    if (aText[i] = '\') and (i < Length(aText)) then
      case aText[i + 1] of
        '\', ';', ',':
          begin
            Inc(i);
            Result[lWrite] := aText[i];
          end;
        'n', 'N':
          begin
            Inc(i);
            Result[lWrite] := #10;
          end;
      end;
    Inc(i);
  end;
  SetLength(Result, lWrite);
end;

function TIcsParser.Fail(const aLine: Integer; const aReason: string): Boolean;
begin
  fError := Format(rsIcsLine, [aLine, aReason]);
  Result := False;
end;

function TIcsParser.TryReadLine(out aText: string; out aLine: Integer): Boolean;
var
  lStart, lLineLength, lTotal: Integer;
  lBuilder: THolidayStringBuilder;

  procedure ScanPhysicalLine;
  begin
    Inc(fPhysicalLine);
    lStart := fNext;
    while (fNext <= Length(fText)) and not (CharInSet(fText[fNext], [#13, #10])) do
      Inc(fNext);
    lLineLength := fNext - lStart;
    if fNext <= Length(fText) then
    begin
      if (fText[fNext] = #13) and (fNext < Length(fText)) and (fText[fNext + 1] = #10) then
        Inc(fNext);
      Inc(fNext);
    end;
  end;

begin
  ScanPhysicalLine;
  aLine := fPhysicalLine;
  lTotal := lLineLength;
  if lTotal > cMaxCronIcsMaxLineChars then
    Exit(Fail(aLine, Format(rsIcsLineSize, [cMaxCronIcsMaxLineChars])));
  aText := Copy(fText, lStart, lLineLength);

  if (lTotal <> 0) and (fNext <= Length(fText)) and (CharInSet(fText[fNext], [' ', #9])) then
  begin
    lBuilder := THolidayStringBuilder.Create;
    try
      lBuilder.Append(aText);
      repeat
        ScanPhysicalLine;
        Inc(lTotal, lLineLength - 1);
        if lTotal > cMaxCronIcsMaxLineChars then
          Exit(Fail(aLine, Format(rsIcsLineSize, [cMaxCronIcsMaxLineChars])));
        lBuilder.Append(Copy(fText, lStart + 1, lLineLength - 1));
      until (fNext > Length(fText)) or not (CharInSet(fText[fNext], [' ', #9]));
      aText := lBuilder.ToString(0, lBuilder.Length);
    finally
      lBuilder.Free;
    end;
  end;
  Result := True;
end;

function TIcsParser.TryReadProperty(const aText: string; const aLine: Integer;
  out aProperty: TIcsProperty): Boolean;
var
  lPos, lNameEnd, lLength: Integer;

  function ReadName: Boolean;
  var
    lStart: Integer;
  begin
    lStart := lPos;
    while (lPos <= lLength) and CharInSet(aText[lPos], ['A'..'Z', 'a'..'z', '0'..'9', '-']) do
      Inc(lPos);
    Result := lPos > lStart;
  end;

  function IsValueChar(const aChar: Char): Boolean;
  begin
    Result := (aChar = #9) or ((aChar >= ' ') and (aChar <> #127));
  end;

  function ReadParameterValue: Boolean;
  begin
    if (lPos <= lLength) and (aText[lPos] = '"') then
    begin
      Inc(lPos);
      while (lPos <= lLength) and (aText[lPos] <> '"') and IsValueChar(aText[lPos]) do
        Inc(lPos);
      if (lPos > lLength) or (aText[lPos] <> '"') then
        Exit(False);
      Inc(lPos);
    end else begin
      while (lPos <= lLength) and not CharInSet(aText[lPos], ['"', ',', ';', ':']) and
        IsValueChar(aText[lPos]) do
        Inc(lPos);
    end;
    Result := True;
  end;

begin
  lLength := Length(aText);
  lPos := 1;
  if not ReadName then
    Exit(Fail(aLine, rsIcsContentLine));
  lNameEnd := lPos;
  while (lPos <= lLength) and (aText[lPos] = ';') do
  begin
    Inc(lPos);
    if not ReadName or (lPos > lLength) or (aText[lPos] <> '=') then
      Exit(Fail(aLine, rsIcsContentLine));
    repeat
      Inc(lPos);
      if not ReadParameterValue then
        Exit(Fail(aLine, rsIcsContentLine));
    until (lPos > lLength) or (aText[lPos] <> ',');
  end;
  if (lPos > lLength) or (aText[lPos] <> ':') then
    Exit(Fail(aLine, rsIcsContentLine));

  aProperty.Name := AsciiUpper(Copy(aText, 1, lNameEnd - 1));
  aProperty.Parameters := '';
  if lPos > lNameEnd then
    aProperty.Parameters := Copy(aText, lNameEnd + 1, lPos - lNameEnd - 1);
  aProperty.Value := Copy(aText, lPos + 1, MaxInt);
  aProperty.Line := aLine;
  Inc(lPos);
  while lPos <= lLength do
  begin
    if not IsValueChar(aText[lPos]) then
      Exit(Fail(aLine, rsIcsContentLine));
    Inc(lPos);
  end;
  Result := True;
end;

function TIcsParser.TryDateParameters(const aProperty: TIcsProperty): Boolean;
var
  lStart, lEquals: Integer;
  lParam, lName, lValue: string;
  lDateType: Boolean;
begin
  lDateType := True;
  lStart := 1;
  while lStart <= Length(aProperty.Parameters) do
  begin
    lParam := NextToken(aProperty.Parameters, lStart, ';');
    lEquals := Pos('=', lParam);
    if lEquals <= 1 then
      Exit(Fail(aProperty.Line, Format(rsIcsDate, [aProperty.Name])));
    lName := AsciiUpper(Copy(lParam, 1, lEquals - 1));
    if lName = 'TZID' then
      Exit(Fail(aProperty.Line, Format(rsIcsTimed, [aProperty.Name])));
    if lName = 'VALUE' then
    begin
      lValue := AsciiUpper(Copy(lParam, lEquals + 1, MaxInt));
      lDateType := lDateType and ((lValue = 'DATE') or (lValue = '"DATE"'));
    end;
  end;
  if not lDateType then
  begin
    if Pos('T', AsciiUpper(aProperty.Value)) > 0 then
      Exit(Fail(aProperty.Line, Format(rsIcsTimed, [aProperty.Name])));
    Exit(Fail(aProperty.Line, Format(rsIcsDate, [aProperty.Name])));
  end;
  Result := True;
end;

function TIcsParser.TryAllDayValue(const aProperty: TIcsProperty; const aValue: string;
  out aDate: TDateTime): Boolean;
begin
  if Pos('T', AsciiUpper(aValue)) > 0 then
    Exit(Fail(aProperty.Line, Format(rsIcsTimed, [aProperty.Name])));
  if not TryIcsDate(aValue, aDate) then
    Exit(Fail(aProperty.Line, Format(rsIcsDate, [aProperty.Name])));
  Result := True;
end;

function TIcsParser.TryLastYear(const aProperty: TIcsProperty; const aYear, aMonth, aDay: Word;
  out aLastYear: Integer): Boolean;
const
  cParts: array[0..6] of string = ('FREQ', 'INTERVAL', 'BYMONTH', 'BYMONTHDAY', 'UNTIL', 'COUNT', 'WKST');
var
  lSeen: set of 0..6;
  lStart, lEquals, lPart, lNumber, lCount, lYear: Integer;
  lToken, lKey, lValue: string;
  lUntil: TDateTime;
  yy, mm, dd: Word;
begin
  lSeen := [];
  lCount := 0;
  lUntil := 0;
  aLastYear := 0;
  lStart := 1;
  repeat
    lToken := AsciiUpper(NextToken(aProperty.Value, lStart, ';'));
    lEquals := Pos('=', lToken);
    lKey := Copy(lToken, 1, lEquals - 1);
    lValue := Copy(lToken, lEquals + 1, MaxInt);
    lPart := Low(cParts);
    while (lPart <= High(cParts)) and (cParts[lPart] <> lKey) do
      Inc(lPart);
    if (lPart > High(cParts)) or (lPart in lSeen) then
      Exit(Fail(aProperty.Line, Format(rsIcsRRule, [lToken])));
    Include(lSeen, lPart);
    case lPart of
      0:
        if lValue <> 'YEARLY' then
          Exit(Fail(aProperty.Line, Format(rsIcsRRule, [lToken])));
      1, 2, 3:
        begin
          if not TryDigits(lValue, 1, Length(lValue), lNumber) or
             ((lPart = 1) and (lNumber <> 1)) or ((lPart = 2) and (lNumber <> aMonth)) or
             ((lPart = 3) and (lNumber <> aDay)) then
            Exit(Fail(aProperty.Line, Format(rsIcsRRule, [lToken])));
        end;
      4:
        if not TryUntilDate(lValue, lUntil) then
          Exit(Fail(aProperty.Line, Format(rsIcsRRule, [lToken])));
      5:
        if not TryDigits(lValue, 1, Length(lValue), lCount) or (lCount < 1) or (lCount > 10000) then
          Exit(Fail(aProperty.Line, Format(rsIcsRRule, [lToken])));
    end;
  until lStart > Length(aProperty.Value) + 1;
  if not (0 in lSeen) then
    Exit(Fail(aProperty.Line, rsIcsFreq));
  if (4 in lSeen) and (5 in lSeen) then
    Exit(Fail(aProperty.Line, rsIcsCountUntil));

  if 4 in lSeen then
  begin
    DecodeDate(lUntil, yy, mm, dd);
    aLastYear := yy;
    if (mm < aMonth) or ((mm = aMonth) and (dd < aDay)) then
      Dec(aLastYear);
    if (aMonth = 2) and (aDay = 29) then
      while (aLastYear >= aYear) and not IsLeapYear(aLastYear) do
        Dec(aLastYear);
    // Zero also denotes an unbounded recurrence. Use a sentinel for an empty span.
    if aLastYear = 0 then
      aLastYear := -1;
  end else if lCount > 0 then
  begin
    aLastYear := Min(9999, Integer(aYear) + lCount - 1);
    if (aMonth = 2) and (aDay = 29) then
    begin
      lYear := aYear;
      while (lCount > 1) and (lYear < 9999) do
      begin
        Inc(lYear);
        if IsLeapYear(lYear) then
          Dec(lCount);
      end;
      aLastYear := lYear;
    end;
  end;
  Result := True;
end;

function TIcsParser.TryAddRule(const aLine, aStartYear, aLastYear: Integer;
  const aRule: TMaxCronHolidayRule): Boolean;
begin
  if fRules.Count = cMaxCronIcsMaxRules then
    Exit(Fail(aLine, Format(rsIcsRules, [cMaxCronIcsMaxRules])));
  fRules.Add(aRule.WithYears(aStartYear, aLastYear));
  Result := True;
end;

function TIcsParser.TryProcessEvent(const aEndLine: Integer): Boolean;
var
  lProperty, lFirstStart: TIcsProperty;
  lStart, lEnd, lDate: TDateTime;
  lStartYear, lMonth, lDay, yy, mm, dd: Word;
  lEndLine, lRRuleLine, lSpan, lLastYear, lFirstYear, lExcludedDay, lPos: Integer;
  lName, lStartError: string;
  lRule: TMaxCronHolidayRule;
  lHasStart: Boolean;
begin
  lFirstStart := Default(TIcsProperty);
  for lProperty in fEvent do
  begin
    if (lProperty.Name = 'STATUS') and (AsciiUpper(lProperty.Value) = 'CANCELLED') then
      Exit(True);
    if (lProperty.Name = 'DTSTART') and (lFirstStart.Line = 0) then
      lFirstStart := lProperty;
  end;

  // DTSTART may follow DTEND or RRULE. Decode it first, but report validation
  // errors in property order once cancellation has been ruled out.
  lStart := 0;
  lStartYear := 0;
  lMonth := 0;
  lDay := 0;
  lHasStart := (lFirstStart.Line <> 0) and TryDateParameters(lFirstStart) and
    TryAllDayValue(lFirstStart, lFirstStart.Value, lStart);
  if lHasStart then
    DecodeDate(lStart, lStartYear, lMonth, lDay);
  lStartError := fError;
  fError := '';

  lEndLine := 0;
  lRRuleLine := 0;
  lSpan := 1;
  lLastYear := lStartYear;
  lName := '';
  fExcluded.Clear;
  for lProperty in fEvent do
  begin
    if lProperty.Name = 'DTSTART' then
    begin
      if not lHasStart then
      begin
        fError := lStartError;
        Exit(False);
      end;
      if lProperty.Line <> lFirstStart.Line then
        Exit(Fail(lProperty.Line, Format(rsIcsDuplicate, [lProperty.Name])));
    end else if lProperty.Name = 'DTEND' then
    begin
      if lEndLine <> 0 then
        Exit(Fail(lProperty.Line, Format(rsIcsDuplicate, [lProperty.Name])));
      if not TryDateParameters(lProperty) or not TryAllDayValue(lProperty, lProperty.Value, lEnd) then
        Exit(False);
      lEndLine := lProperty.Line;
      if lHasStart then
      begin
        lSpan := Trunc(lEnd) - Trunc(lStart);
        if (lSpan < 1) or (lSpan > 366) then
          Exit(Fail(lEndLine, rsIcsSpan));
      end;
    end else if lProperty.Name = 'RRULE' then
    begin
      if lRRuleLine <> 0 then
        Exit(Fail(lProperty.Line, Format(rsIcsDuplicate, [lProperty.Name])));
      lRRuleLine := lProperty.Line;
      if lHasStart and not TryLastYear(lProperty, lStartYear, lMonth, lDay, lLastYear) then
        Exit(False);
    end else if lProperty.Name = 'EXDATE' then
    begin
      if not TryDateParameters(lProperty) then
        Exit(False);
      lPos := 1;
      repeat
        if not TryAllDayValue(lProperty, NextToken(lProperty.Value, lPos, ','), lDate) then
          Exit(False);
        fExcluded.Add(Trunc(lDate));
      until lPos > Length(lProperty.Value) + 1;
    end else if lProperty.Name = 'SUMMARY' then
    begin
      lName := UnescapeSummary(lProperty.Value);
    end else if (lProperty.Name = 'DURATION') or (lProperty.Name = 'RDATE') or
      (lProperty.Name = 'RECURRENCE-ID') then
    begin
      Exit(Fail(lProperty.Line, Format(rsIcsUnsupported, [lProperty.Name])));
    end;
  end;

  if not lHasStart then
    Exit(Fail(aEndLine, rsIcsMissingStart));
  if (lLastYear <> 0) and (lLastYear < lStartYear) then
    Exit(True);

  lRule := TMaxCronHolidayRule.Fixed(lMonth, lDay, lName).WithDays(lSpan);
  lFirstYear := lStartYear;
  fExcluded.Sort;
  for lExcludedDay in fExcluded do
  begin
    DecodeDate(lExcludedDay, yy, mm, dd);
    if (yy < lFirstYear) or (mm <> lMonth) or (dd <> lDay) then
      Continue;
    if (lLastYear <> 0) and (yy > lLastYear) then
      Break;
    if (yy > lFirstYear) and not TryAddRule(aEndLine, lFirstYear, yy - 1, lRule) then
      Exit(False);
    lFirstYear := yy + 1;
  end;
  Result := ((lLastYear <> 0) and (lFirstYear > lLastYear)) or (lFirstYear > 9999) or
    TryAddRule(aEndLine, lFirstYear, lLastYear, lRule);
end;

function TIcsParser.TryProcess(const aProperty: TIcsProperty): Boolean;
var
  lComponent: string;
  lLine: Integer;
begin
  lLine := aProperty.Line;
  if fDepth = 0 then
  begin
    if (aProperty.Name <> 'BEGIN') or (AsciiUpper(aProperty.Value) <> 'VCALENDAR') or
       (aProperty.Parameters <> '') then
      Exit(Fail(lLine, rsIcsCalendar));
  end;

  if aProperty.Name = 'BEGIN' then
  begin
    lComponent := AsciiUpper(aProperty.Value);
    if (lComponent = '') or ((fDepth > 0) and (lComponent = 'VCALENDAR')) or
       (aProperty.Parameters <> '') then
      Exit(Fail(lLine, rsIcsContentLine));
    if fDepth = cMaxCronIcsMaxDepth then
      Exit(Fail(lLine, Format(rsIcsDepth, [cMaxCronIcsMaxDepth])));
    Inc(fDepth);
    fStack[fDepth] := lComponent;
    if lComponent = 'VEVENT' then
    begin
      Inc(fEventCount);
      if fEventCount > cMaxCronIcsMaxEvents then
        Exit(Fail(lLine, Format(rsIcsEvents, [cMaxCronIcsMaxEvents])));
    end;
  end else if aProperty.Name = 'END' then
  begin
    if (fStack[fDepth] <> AsciiUpper(aProperty.Value)) or (aProperty.Parameters <> '') then
      Exit(Fail(lLine, rsIcsMismatch));
    if (fDepth = 2) and (fStack[2] = 'VEVENT') then
    begin
      if not TryProcessEvent(lLine) then
        Exit(False);
      fEvent.Clear;
    end;
    Dec(fDepth);
  end else if fDepth = 1 then
  begin
    if (aProperty.Name = 'CALSCALE') and (AsciiUpper(aProperty.Value) <> 'GREGORIAN') then
      Exit(Fail(lLine, rsIcsCalscale));
  end else if (fDepth = 2) and (fStack[2] = 'VEVENT') then
  begin
    fEvent.Add(aProperty);
  end;
  Result := True;
end;

function TIcsParser.TryParse(const aText: string; out aRules: TArray<TMaxCronHolidayRule>;
  out aError: string): Boolean;
var
  lLine: Integer;
  lText: string;
  lProperty: TIcsProperty;
  lStarted: Boolean;
begin
  aRules := nil;
  aError := '';
  if Length(aText) > cMaxCronIcsMaxChars then
  begin
    aError := Format(rsIcsLine, [1, Format(rsIcsSize, [cMaxCronIcsMaxChars])]);
    Exit(False);
  end;

  fText := aText;
  fNext := 1;
  lStarted := False;
  fEvent := TList<TIcsProperty>.Create;
  try
    fRules := TList<TMaxCronHolidayRule>.Create;
    try
      fExcluded := TList<Integer>.Create;
      try
        while fNext <= Length(fText) do
        begin
          if not TryReadLine(lText, lLine) then
            Break;
          if lText = '' then
            Continue;
          if lStarted and (fDepth = 0) then
          begin
            Fail(lLine, rsIcsAfterEnd);
            Break;
          end;
          fLastLine := lLine;
          if not TryReadProperty(lText, lLine, lProperty) or not TryProcess(lProperty) then
            Break;
          lStarted := True;
        end;
        if fError = '' then
        begin
          if not lStarted then
            Fail(1, rsIcsCalendar)
          else if fDepth <> 0 then
            Fail(fLastLine, rsIcsMissingEnd);
        end;
        aError := fError;
        Result := aError = '';
        if Result then
          aRules := fRules.ToArray;
      finally
        fExcluded.Free;
      end;
    finally
      fRules.Free;
    end;
  finally
    fEvent.Free;
  end;
end;

function IsStrictUtf8(const aBytes: TBytes; const aStart: Integer): Boolean;
var
  i, j, lExtra, lLead, lLow, lHigh: Integer;
begin
  i := aStart;
  while i < Length(aBytes) do
  begin
    lLead := aBytes[i];
    Inc(i);
    if lLead < $80 then
      Continue;
    lLow := $80;
    lHigh := $BF;
    case lLead of
      $C2..$DF: lExtra := 1;
      $E0..$EF: lExtra := 2;
      $F0..$F4: lExtra := 3;
    else
      Exit(False);
    end;
    case lLead of
      $E0: lLow := $A0;  // Reject overlong sequences.
      $ED: lHigh := $9F; // Reject UTF-16 surrogate values.
      $F0: lLow := $90;
      $F4: lHigh := $8F; // U+10FFFF is the final Unicode code point.
    end;
    if (i + lExtra > Length(aBytes)) or (aBytes[i] < lLow) or (aBytes[i] > lHigh) then
      Exit(False);
    for j := i + 1 to i + lExtra - 1 do
      if (aBytes[j] < $80) or (aBytes[j] > $BF) then
        Exit(False);
    Inc(i, lExtra);
  end;
  Result := True;
end;

class function TMaxCronHolidays.TryParseIcs(const aText: string; out aRules: TArray<TMaxCronHolidayRule>;
  out aError: string): Boolean;
var
  lParser: TIcsParser;
begin
  lParser := TIcsParser.Create;
  try
    Result := lParser.TryParse(aText, aRules, aError);
  finally
    lParser.Free;
  end;
end;

class function TMaxCronHolidays.TryParseIcsFile(const aFileName: string;
  out aRules: TArray<TMaxCronHolidayRule>; out aError: string): Boolean;
var
  lHandle: THandle;
  lStream: THandleStream;
  lBytes: TBytes;
  lStart: Integer;
  lSize: Int64;
  lText: string;
begin
  aRules := nil;
  aError := '';
  try
    lHandle := FileOpen(aFileName, fmOpenRead or fmShareDenyWrite);
    if lHandle = THandle(-1) then
      RaiseLastOSError;
    try
      lStream := THandleStream.Create(lHandle);
      try
        lSize := lStream.Size;
        if lSize < 0 then
          RaiseLastOSError;
        if lSize > cMaxCronIcsMaxChars then
        begin
          aError := Format(rsIcsRead, [aFileName, Format(rsIcsFileSize, [cMaxCronIcsMaxChars])]);
          Exit(False);
        end;
        SetLength(lBytes, lSize);
        if lSize > 0 then
          lStream.ReadBuffer(lBytes[0], Length(lBytes));
      finally
        lStream.Free;
      end;
    finally
      FileClose(lHandle);
    end;
    lStart := 0;
    if (Length(lBytes) >= 3) and (lBytes[0] = $EF) and (lBytes[1] = $BB) and (lBytes[2] = $BF) then
      lStart := 3;
    if not IsStrictUtf8(lBytes, lStart) then
    begin
      aError := Format(rsIcsRead, [aFileName, rsIcsFileUtf8]);
      Exit(False);
    end;
    lText := '';
    if lStart < Length(lBytes) then
      lText := TEncoding.UTF8.GetString(lBytes, lStart, Length(lBytes) - lStart);
  except
    on E: EOSError do
    begin
      aError := Format(rsIcsRead, [aFileName, E.Message]);
      Exit(False);
    end;
    on E: EStreamError do
    begin
      aError := Format(rsIcsRead, [aFileName, E.Message]);
      Exit(False);
    end;
    on E: EInOutError do
    begin
      aError := Format(rsIcsRead, [aFileName, E.Message]);
      Exit(False);
    end;
  end;
  Result := TryParseIcs(lText, aRules, aError);
end;

class function TMaxCronHolidays.FromIcs(const aId, aText: string): IMaxCronHolidayCalendar;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError: string;
begin
  if not TryParseIcs(aText, lRules, lError) then
    raise EMaxCronHolidayError.Create(lError);
  Result := FromRules(aId, lRules);
end;

class function TMaxCronHolidays.FromIcsFile(const aId, aFileName: string): IMaxCronHolidayCalendar;
var
  lRules: TArray<TMaxCronHolidayRule>;
  lError: string;
begin
  if not TryParseIcsFile(aFileName, lRules, lError) then
    raise EMaxCronHolidayError.Create(lError);
  Result := FromRules(aId, lRules);
end;

end.
