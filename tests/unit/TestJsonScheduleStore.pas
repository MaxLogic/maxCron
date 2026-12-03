unit TestJsonScheduleStore;
{$I maxCron.inc}

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestJsonScheduleStore = class
  public
    [Test] procedure RestoresCronAndPausedInterval;
    [Test] procedure RoundTripsEveryPersistedField;
    [Test] procedure UnpublishedSiblingLeavesCommittedSchedule;
    [Test] procedure MalformedFileLeavesSchedulerUnchanged;
    [Test] procedure GeneratedStringsRoundTrip;
    [Test] procedure GeneratedMalformedDocuments;
    {$IFDEF LINUX}
    [Test] procedure SymlinkParentUsesKernelResolution;
    {$ENDIF}
    [Test] procedure MissingFileReturnsFalse;
    [Test] procedure VersionAndOptionalFields;
    [Test] procedure DetachedJournalVersioningAndValidation;
    {$IFDEF MSWINDOWS}
    [Test] procedure BlockedReplaceLeavesCommittedFile;
    {$ENDIF}
  end;

implementation

uses
  {$IFDEF FPC}
  Classes, SysUtils,
  {$ELSE}
  System.Classes, System.IOUtils, System.Rtti, System.SysUtils,
  {$ENDIF}
  {$IFDEF MSWINDOWS}
    {$IFDEF FPC}Windows,{$ELSE}Winapi.Windows,{$ENDIF}
  {$ELSE}
    {$IFNDEF FPC}Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron, maxCron.Store.Json
  {$IFDEF LINUX}, TestEnvironment{$ENDIF};

function SchedulePath: string;
var
  lId: TGUID;
begin
  if CreateGUID(lId) <> 0 then
    raise Exception.Create('Could not create fixture ID');
  Result := IncludeTrailingPathDelimiter(
    {$IFDEF FPC}string(GetTempDir(False)){$ELSE}TPath.GetTempPath{$ENDIF}) +
    GUIDToString(lId) + '-schedules-' + #$96EA + '.json';
end;

procedure WriteJson(const aPath: string; const aBytes: UTF8String);
var
  lHandle: THandle;
  lStream: THandleStream;
begin
  lHandle := {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.FileCreate(aPath);
  if lHandle = THandle(-1) then
    RaiseLastOSError;
  lStream := THandleStream.Create(lHandle);
  try
    if Length(aBytes) <> 0 then
      lStream.WriteBuffer(aBytes[1], Length(aBytes));
  finally
    lStream.Free;
    FileClose(lHandle);
  end;
end;

procedure CheckJsonBytes(const aPath: string; const aExpected: UTF8String; const aMessage: string);
var
  lHandle: THandle;
  lStream: THandleStream;
  lBytes: TBytes;
begin
  lHandle := FileOpen(aPath, fmOpenRead or fmShareDenyNone);
  if lHandle = THandle(-1) then
    RaiseLastOSError;
  lStream := THandleStream.Create(lHandle);
  try
    Assert.AreEqual(Int64(Length(aExpected)), lStream.Size, aMessage);
    SetLength(lBytes, Length(aExpected));
    if Length(lBytes) <> 0 then
    begin
      lStream.ReadBuffer(lBytes[0], Length(lBytes));
      Assert.IsTrue(CompareMem(@lBytes[0], @aExpected[1], Length(lBytes)), aMessage);
    end;
  finally
    lStream.Free;
    FileClose(lHandle);
  end;
end;

procedure ReadJsonBytes(const aPath: string; out aBytes: UTF8String);
var
  lHandle: THandle;
  lStream: THandleStream;
  lBytes: TBytes;
begin
  aBytes := '';
  lHandle := FileOpen(aPath, fmOpenRead or fmShareDenyNone);
  if lHandle = THandle(-1) then
    RaiseLastOSError;
  lStream := THandleStream.Create(lHandle);
  try
    SetLength(lBytes, Integer(lStream.Size));
    if Length(lBytes) <> 0 then
    begin
      lStream.ReadBuffer(lBytes[0], Length(lBytes));
      SetString(aBytes, PAnsiChar(@lBytes[0]), Length(lBytes));
    end;
  finally
    lStream.Free;
    FileClose(lHandle);
  end;
end;

function HasJsonVersion(const aBytes: UTF8String; const aVersion: Integer): Boolean;
var
  lCompact: UTF8String;
begin
  lCompact := UTF8String(IntToStr(aVersion));
  Result := (Pos(UTF8String('"version":') + lCompact, aBytes) > 0) or
    (Pos(UTF8String('"version" : ') + lCompact, aBytes) > 0);
end;

procedure TTestJsonScheduleStore.RestoresCronAndPausedInterval;
var
  lPath: string;
  lCron: TmaxCron;
  lEvent, lInterval: IMaxCronEvent;
  lIntervalInfo: IMaxCronIntervalEvent;
  lStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
  lCronBinds, lIntervalBinds: Integer;
begin
  lPath := SchedulePath;
  try
    lCron := TmaxCron.Create(ctPortable);
    try
      lCron.ScheduleStore := CreateMaxCronJsonScheduleStore(lPath);
      lEvent := lCron.Add('Daily ' + #$96EA);
      lEvent.EventPlan := '0 7 * * *';
      lEvent.ExceptPlan := '0 7 1 * * | 0 7 15 * *';
      lEvent.Tag := 123;
      lInterval := lCron.AddInterval('Interval', 1234567, ivFixedDelay);
      lInterval.Run;
      Assert.IsTrue(lInterval.Pause, 'The interval is paused before saving');
      Assert.AreEqual(2, lCron.SaveScheduleState);
    finally
      lCron.Free;
    end;

    lStore := CreateMaxCronJsonScheduleStore(lPath);
    Assert.IsTrue(lStore.TryLoad(lRows), 'A second store instance opens the saved file');
    Assert.AreEqual<NativeInt>(2, Length(lRows));
    lCron := TmaxCron.Create(ctPortable);
    try
      lCron.ScheduleStore := lStore;
      lCronBinds := 0;
      lIntervalBinds := 0;
      Assert.AreEqual(2, lCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          if aState.Name = 'Daily ' + #$96EA then
          begin
            Inc(lCronBinds);
            lEvent := aEvent;
          end else if aState.Name = 'Interval' then
          begin
            Inc(lIntervalBinds);
            lInterval := aEvent;
            Assert.IsTrue(aState.Paused, 'The file contains the pause flag');
            Assert.IsTrue((aState.PausedRemainingMs > 0) and (aState.PausedRemainingMs <= 1234567),
              'The file contains the remaining interval countdown');
          end;
        end));
      Assert.AreEqual(1, lCronBinds);
      Assert.AreEqual(1, lIntervalBinds);
      Assert.AreEqual('0 7 * * *', lEvent.EventPlan);
      Assert.AreEqual('0 7 1 * * | 0 7 15 * *', lEvent.ExceptPlan);
      Assert.AreEqual(123, lEvent.Tag);
      Assert.IsFalse(lEvent.Enabled);
      Assert.IsTrue(lInterval.Enabled, 'Restoring preserves enabled');
      Assert.IsTrue(lInterval.Paused, 'Restoring preserves paused');
      Assert.IsTrue(Supports(lInterval, IMaxCronIntervalEvent, lIntervalInfo), 'Restoring preserves the interval kind');
      Assert.AreEqual(Cardinal(1234567), lIntervalInfo.IntervalMs);
      Assert.AreEqual(Ord(ivFixedDelay), Ord(lIntervalInfo.IntervalMode));
    finally
      lCron.Free;
    end;
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

procedure SetBinary64(const aBits: Int64; out aValue);
begin
  Move(aBits, aValue, SizeOf(aBits));
end;

function Binary64Bits(const aValue): Int64;
begin
  Move(aValue, Result, SizeOf(Result));
end;

procedure TTestJsonScheduleStore.RoundTripsEveryPersistedField;
var
  lPath: string;
  lStore: IMaxCronScheduleStore;
  lInput, lRows: TArray<TMaxCronPersistedEvent>;
  lExpected, lActual: TMaxCronPersistedEvent;
  lBytes: UTF8String;
  {$IFNDEF FPC}
  lContext: TRttiContext;
  lField: TRttiField;
  lFields: TStringList;
  {$ENDIF}

  procedure CheckField(const aName: string; aMatches: Boolean);
  {$IFNDEF FPC}
  var
    lIndex: Integer;
  {$ENDIF}
  begin
    Assert.IsTrue(aMatches, aName + ' did not round-trip');
    {$IFNDEF FPC}
    lIndex := lFields.IndexOf(aName);
    Assert.IsTrue(lIndex >= 0, 'Unknown or duplicate assertion: ' + aName);
    lFields.Delete(lIndex);
    {$ENDIF}
  end;

begin
  lExpected := Default(TMaxCronPersistedEvent);
  lExpected.Name := 'Job ' + #$96EA + ' ' + #$D83D#$DE80 + ' "quoted"';
  lExpected.EventPlan := '@every 12345ms fixed-delay';
  lExpected.Enabled := True;
  lExpected.InvokeMode := imThread;
  lExpected.OverlapMode := omSerializeCoalesce;
  lExpected.DayMatchMode := dmOr;
  lExpected.Dialect := cdQuartzSecondsFirst;
  lExpected.MisfirePolicy := mpCatchUpAll;
  lExpected.TimeZoneId := 'Zone\' + #$0105 + #9 + #10;
  lExpected.DstSpringPolicy := dspRunAtNextValidTime;
  lExpected.DstFallPolicy := dfpRunTwice;
  lExpected.WeekdaysOnly := True;
  lExpected.ExcludedDatesCsv := '2026-12-01,2026-12-02';
  SetBinary64($3FC5555555555557, lExpected.BlackoutStartTime);
  SetBinary64($3FE5555555555557, lExpected.BlackoutEndTime);
  SetBinary64($40E5C00000000001, lExpected.ValidFrom);
  SetBinary64($40E6C00000000003, lExpected.ValidTo);
  lExpected.Tag := Low(Integer);
  lExpected.NumOfExecutionsPerformed := High(UInt64);
  SetBinary64(Int64($BFF8000000000001), lExpected.LastExecution);
  SetBinary64($40E5C00000000007, lExpected.NextSchedule);
  lExpected.NextScheduleNeedsResolve := True;
  lExpected.RetryMaxAttempts := 17;
  lExpected.RetryInitialDelayMs := High(Cardinal);
  SetBinary64($3FF0000000000001, lExpected.RetryBackoffMultiplier);
  lExpected.RetryMaxDelayMs := High(Cardinal) - 1;
  SetBinary64($40E5C00000000009, lExpected.CompletedThrough);
  lExpected.Paused := True;
  lExpected.PausedRemainingMs := High(Int64) - 2;
  lExpected.Scope := esShared;
  lExpected.CrashPolicy := cpSkip;
  lExpected.HolidayCalendarId := 'holiday-' + #$96EA;
  lExpected.ExceptPlan := '0 7 1 * * | 0 7 15 * *';
  lExpected.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
  SetLength(lExpected.DetachedIntervalDueUtcMs, 3);
  lExpected.DetachedIntervalDueUtcMs[0] := 1000;
  lExpected.DetachedIntervalDueUtcMs[1] := 2500000;
  lExpected.DetachedIntervalDueUtcMs[2] := High(Int64) div 1000;

  lPath := SchedulePath;
  try
    lStore := CreateMaxCronJsonScheduleStore(lPath);
    SetLength(lInput, 1);
    lInput[0] := lExpected;
    lStore.Save(lInput);
    ReadJsonBytes(lPath, lBytes);
    Assert.IsTrue(HasJsonVersion(lBytes, 2),
      'Rows with a detached journal must write JSON format version 2');
    lStore := CreateMaxCronJsonScheduleStore(lPath);
    Assert.IsTrue(lStore.TryLoad(lRows), 'Expected saved rows');
    Assert.AreEqual<NativeInt>(1, Length(lRows));
    lActual := lRows[0];

    {$IFNDEF FPC}
    lContext := TRttiContext.Create;
    lFields := TStringList.Create;
    try
      for lField in lContext.GetType(TypeInfo(TMaxCronPersistedEvent)).GetFields do
        lFields.Add(lField.Name);
    {$ENDIF}
    CheckField('Name', lActual.Name = lExpected.Name);
    CheckField('EventPlan', lActual.EventPlan = lExpected.EventPlan);
    CheckField('Enabled', lActual.Enabled = lExpected.Enabled);
    CheckField('InvokeMode', lActual.InvokeMode = lExpected.InvokeMode);
    CheckField('OverlapMode', lActual.OverlapMode = lExpected.OverlapMode);
    CheckField('DayMatchMode', lActual.DayMatchMode = lExpected.DayMatchMode);
    CheckField('Dialect', lActual.Dialect = lExpected.Dialect);
    CheckField('MisfirePolicy', lActual.MisfirePolicy = lExpected.MisfirePolicy);
    CheckField('TimeZoneId', lActual.TimeZoneId = lExpected.TimeZoneId);
    CheckField('DstSpringPolicy', lActual.DstSpringPolicy = lExpected.DstSpringPolicy);
    CheckField('DstFallPolicy', lActual.DstFallPolicy = lExpected.DstFallPolicy);
    CheckField('WeekdaysOnly', lActual.WeekdaysOnly = lExpected.WeekdaysOnly);
    CheckField('ExcludedDatesCsv', lActual.ExcludedDatesCsv = lExpected.ExcludedDatesCsv);
    CheckField('BlackoutStartTime', Binary64Bits(lActual.BlackoutStartTime) = Binary64Bits(lExpected.BlackoutStartTime));
    CheckField('BlackoutEndTime', Binary64Bits(lActual.BlackoutEndTime) = Binary64Bits(lExpected.BlackoutEndTime));
    CheckField('ValidFrom', Binary64Bits(lActual.ValidFrom) = Binary64Bits(lExpected.ValidFrom));
    CheckField('ValidTo', Binary64Bits(lActual.ValidTo) = Binary64Bits(lExpected.ValidTo));
    CheckField('Tag', lActual.Tag = lExpected.Tag);
    CheckField('NumOfExecutionsPerformed', lActual.NumOfExecutionsPerformed = lExpected.NumOfExecutionsPerformed);
    CheckField('LastExecution', Binary64Bits(lActual.LastExecution) = Binary64Bits(lExpected.LastExecution));
    CheckField('NextSchedule', Binary64Bits(lActual.NextSchedule) = Binary64Bits(lExpected.NextSchedule));
    CheckField('NextScheduleNeedsResolve', lActual.NextScheduleNeedsResolve = lExpected.NextScheduleNeedsResolve);
    CheckField('RetryMaxAttempts', lActual.RetryMaxAttempts = lExpected.RetryMaxAttempts);
    CheckField('RetryInitialDelayMs', lActual.RetryInitialDelayMs = lExpected.RetryInitialDelayMs);
    CheckField('RetryBackoffMultiplier', Binary64Bits(lActual.RetryBackoffMultiplier) = Binary64Bits(lExpected.RetryBackoffMultiplier));
    CheckField('RetryMaxDelayMs', lActual.RetryMaxDelayMs = lExpected.RetryMaxDelayMs);
    CheckField('CompletedThrough', Binary64Bits(lActual.CompletedThrough) = Binary64Bits(lExpected.CompletedThrough));
    CheckField('Paused', lActual.Paused = lExpected.Paused);
    CheckField('PausedRemainingMs', lActual.PausedRemainingMs = lExpected.PausedRemainingMs);
    CheckField('Scope', lActual.Scope = lExpected.Scope);
    CheckField('CrashPolicy', lActual.CrashPolicy = lExpected.CrashPolicy);
    CheckField('HolidayCalendarId', lActual.HolidayCalendarId = lExpected.HolidayCalendarId);
    CheckField('ExceptPlan', lActual.ExceptPlan = lExpected.ExceptPlan);
    CheckField('DetachedIntervalJournalVersion',
      lActual.DetachedIntervalJournalVersion = lExpected.DetachedIntervalJournalVersion);
    CheckField('DetachedIntervalDueUtcMs',
      (Length(lActual.DetachedIntervalDueUtcMs) = Length(lExpected.DetachedIntervalDueUtcMs)) and
      (lActual.DetachedIntervalDueUtcMs[0] = lExpected.DetachedIntervalDueUtcMs[0]) and
      (lActual.DetachedIntervalDueUtcMs[1] = lExpected.DetachedIntervalDueUtcMs[1]) and
      (lActual.DetachedIntervalDueUtcMs[2] = lExpected.DetachedIntervalDueUtcMs[2]));
    {$IFNDEF FPC}
      Assert.AreEqual('', Trim(lFields.Text), 'Every persisted record field needs an assertion');
    finally
      lFields.Free;
      lContext.Free;
    end;
    {$ENDIF}
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

type
  EPublishInterrupted = class(Exception);

const
  cCommitted: UTF8String = '{"version":1,"events":[{"Name":"old","EventPlan":"0 7 * * *"}]}';

procedure InterruptBeforePublish(const aTempPath, aFileName: string);
var
  lTemporaryStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
begin
  CheckJsonBytes(aFileName, cCommitted, 'The live save leaves the old bytes intact before publication');
  Assert.IsTrue(aTempPath <> aFileName, 'The live save writes to a separate file');
  Assert.AreEqual(ExtractFilePath(aFileName), ExtractFilePath(aTempPath), 'The temporary file is a sibling');
  lTemporaryStore := CreateMaxCronJsonScheduleStore(aTempPath);
  Assert.IsTrue(lTemporaryStore.TryLoad(lRows), 'The live save wrote a readable temporary file');
  Assert.AreEqual<NativeInt>(1, Length(lRows));
  Assert.AreEqual('new', lRows[0].Name);
  Assert.AreEqual('0 8 * * *', lRows[0].EventPlan);
  raise EPublishInterrupted.Create('Interrupted before rename');
end;

procedure TTestJsonScheduleStore.UnpublishedSiblingLeavesCommittedSchedule;
var
  lPath: string;
  lStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
  lInterrupted: Boolean;
  lPreviousHook: TMaxCronJsonBeforePublish;
begin
  lPath := SchedulePath;
  try
    WriteJson(lPath, cCommitted);
    lStore := CreateMaxCronJsonScheduleStore(lPath);
    SetLength(lRows, 1);
    lRows[0].Name := 'new';
    lRows[0].EventPlan := '0 8 * * *';
    lInterrupted := False;
    lPreviousHook := gMaxCronJsonBeforePublish;
    gMaxCronJsonBeforePublish := InterruptBeforePublish;
    try
      try
        lStore.Save(lRows);
      except
        on E: EPublishInterrupted do
          lInterrupted := True;
      end;
    finally
      gMaxCronJsonBeforePublish := lPreviousHook;
    end;
    Assert.IsTrue(lInterrupted, 'Save must reach the interruption before rename');
    CheckJsonBytes(lPath, cCommitted, 'An interrupted save preserves all committed bytes');
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(1, Length(lRows));
    Assert.AreEqual('old', lRows[0].Name);
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

procedure TTestJsonScheduleStore.MalformedFileLeavesSchedulerUnchanged;
const
  cMalformed: array[0..10] of UTF8String = (
    '{"version":1,"events":[{"Name":"new","EventPlan":"0 7 * * *"},',
    '{"version":1,"events":[{"Name":"new","EventPlan":"0 7 * * *"},{"Name":true}]}',
    '{"version":1,"events":[]} trailing',
    '{"version":1,"events":[{"Name":"new","EventPlan":"0 7 * * *","Paused":null}]}',
    '{"version":1,"events":[{"Name":"new","EventPlan":"0 7 * * *","Scope":256}]}',
    '{"version":1,"events":[{"Name":"new","EventPlan":"0 7 * * *","PausedRemainingMs":"9223372036854775808"}]}',
    '{"version":1,"events":[{"Name":"new"}]}',
    '{"version":1,"events":[],"unknown":"raw' + #31 + 'control"}',
    '{"version":1,"events":[],"unknown":-e2}',
    '{"version":1,"events":[],"unknown":"broken~"}',
    '{"version":1,"events":[]}' + #0 + 'ignored');
var
  i: Integer;
  lPath: string;
  lCron: TmaxCron;
  lPrevious: IMaxCronEvent;
  lEvents: TArray<IMaxCronEvent>;
  lBytes: UTF8String;
  lMarker: Integer;
  lRaised: Boolean;
begin
  lPath := SchedulePath;
  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.ScheduleStore := CreateMaxCronJsonScheduleStore(lPath);
    lPrevious := lCron.Add('live');
    for i := Low(cMalformed) to High(cMalformed) do
    begin
      lBytes := cMalformed[i];
      lMarker := Pos(UTF8String('~'), lBytes);
      if lMarker > 0 then
        lBytes[lMarker] := AnsiChar($C3); // Truncated UTF-8 sequence before a closing quote.
      WriteJson(lPath, lBytes);
      lRaised := False;
      try
        lCron.RestoreScheduleState(True);
      except
        on E: EMaxCronJsonStoreError do
        begin
          lRaised := True;
          Assert.IsTrue(Pos(lPath, string(E.Message)) > 0, E.Message);
          Assert.IsTrue(Pos('Invalid schedule JSON', E.Message) > 0, E.Message);
        end;
      end;
      Assert.IsTrue(lRaised, 'Expected invalid JSON in case ' + IntToStr(i));
      lEvents := lCron.Snapshot;
      Assert.AreEqual<NativeInt>(1, Length(lEvents));
      Assert.IsTrue(lEvents[0] = lPrevious);
    end;
  finally
    lCron.Free;
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

procedure TTestJsonScheduleStore.GeneratedStringsRoundTrip;
const
  cAtoms: array[0..9] of string = ('"', '\', '\\', '"-tail', '"]-tail', '"}-tail',
    #0#8#9#10#12#13#31, #$96EA, #$D83D#$DE80, '\\"');
var
  i, j, lIndex: Integer;
  lCases, lRead: TArray<TMaxCronPersistedEvent>;
  lPath, lValue, lCase: string;
  lStore: IMaxCronScheduleStore;
begin
  lPath := SchedulePath;
  try
    lStore := CreateMaxCronJsonScheduleStore(lPath);
    SetLength(lCases, Length(cAtoms) * Length(cAtoms));
    lIndex := 0;
    for i := Low(cAtoms) to High(cAtoms) do
      for j := Low(cAtoms) to High(cAtoms) do
      begin
        lValue := 'left' + cAtoms[i] + cAtoms[j] + 'right';
        lCases[lIndex].Name := 'name ' + lValue;
        lCases[lIndex].EventPlan := 'plan ' + lValue;
        lCases[lIndex].TimeZoneId := 'zone ' + lValue;
        lCases[lIndex].ExcludedDatesCsv := 'dates ' + lValue;
        lCases[lIndex].HolidayCalendarId := 'holiday ' + lValue;
        lCases[lIndex].ExceptPlan := 'except ' + lValue;
        Inc(lIndex);
      end;
    lStore.Save(lCases);
    Assert.IsTrue(lStore.TryLoad(lRead));
    Assert.AreEqual<NativeInt>(Length(lCases), Length(lRead));
    for i := 0 to High(lCases) do
    begin
      lCase := 'Generated string pair ' + IntToStr(i);
      Assert.IsTrue(lCases[i].Name = lRead[i].Name, lCase + ' in Name');
      Assert.IsTrue(lCases[i].EventPlan = lRead[i].EventPlan, lCase + ' in EventPlan');
      Assert.IsTrue(lCases[i].TimeZoneId = lRead[i].TimeZoneId, lCase + ' in TimeZoneId');
      Assert.IsTrue(lCases[i].ExcludedDatesCsv = lRead[i].ExcludedDatesCsv, lCase + ' in ExcludedDatesCsv');
      Assert.IsTrue(lCases[i].HolidayCalendarId = lRead[i].HolidayCalendarId, lCase + ' in HolidayCalendarId');
      Assert.IsTrue(lCases[i].ExceptPlan = lRead[i].ExceptPlan, lCase + ' in ExceptPlan');
    end;
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

procedure TTestJsonScheduleStore.GeneratedMalformedDocuments;
const
  cStart: UTF8String = '{"version":1,"events":[{"Name":"candidate","EventPlan":"0 7 * * *"';
  cEnd: UTF8String = '}]}';
  cBadRows: array[0..9] of UTF8String = (
    '{"Name":true,"EventPlan":""}', '{"Name":"second","EventPlan":null}',
    '{"Name":"second","EventPlan":"","Enabled":1}', '{"Name":"second","EventPlan":"","Tag":2147483648}',
    '{"Name":"second","EventPlan":"","Scope":-1}', '{"Name":"second","EventPlan":"","PausedRemainingMs":"9223372036854775808"}',
    '{"Name":"second","EventPlan":"","NumOfExecutionsPerformed":"18446744073709551616"}',
    '{"Name":"second","EventPlan":"","NextSchedule":"1e0"}',
    '{"Name":"second","EventPlan":"","Tag":1.0}', '{"Name":"second","EventPlan":"","Tag":1e0}');
  cDuplicateKeys: array[0..1] of UTF8String = ('"x"', '"\u0078"');
var
  i: Integer;
  lPath: string;
  lCron: TmaxCron;
  lPrevious: IMaxCronEvent;
  lEvents: TArray<IMaxCronEvent>;
  lSmall, lBom, lSupplementaryKey: UTF8String;

  procedure CheckRejected(const aLabel: string; const aBytes: UTF8String);
  var
    lRaised: Boolean;
  begin
    WriteJson(lPath, aBytes);
    lRaised := False;
    try
      lCron.RestoreScheduleState(True);
    except
      on E: EMaxCronJsonStoreError do
      begin
        lRaised := True;
        Assert.IsTrue(Pos(lPath, string(E.Message)) > 0, aLabel + ' must name the file');
      end;
      on E: Exception do
        Assert.IsTrue(False, aLabel + ' raised ' + string(E.ClassName));
    end;
    Assert.IsTrue(lRaised, aLabel + ' must raise EMaxCronJsonStoreError');
    lEvents := lCron.Snapshot;
    Assert.AreEqual<NativeInt>(1, Length(lEvents), aLabel + ' changed the event count');
    Assert.IsTrue(lEvents[0] = lPrevious, aLabel + ' replaced a live event');
  end;

begin
  lPath := SchedulePath;
  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.ScheduleStore := CreateMaxCronJsonScheduleStore(lPath);
    lPrevious := lCron.Add('already-live');
    CheckRejected('non-JSON apostrophe escape in an ignored member',
      cStart + ',"future":"left\''right"' + cEnd);
    CheckRejected('isolated low surrogate in an ignored member',
      cStart + ',"future":"left\uDFFFright"' + cEnd);
    CheckRejected('duplicate root version', cStart + '}],"version":2}');
    CheckRejected('duplicate escaped root version', cStart + '}],"ver\u0073ion":2}');
    CheckRejected('duplicate required event name', cStart + ',"Name":"shadow"' + cEnd);
    CheckRejected('duplicate escaped event name', cStart + ',"N\u0061me":"shadow"' + cEnd);
    for i := Low(cDuplicateKeys) to High(cDuplicateKeys) do
      CheckRejected('duplicate in an ignored object ' + IntToStr(i),
        cStart + ',"future":[{"x":1,' + cDuplicateKeys[i] + ':2}]' + cEnd);
    lSupplementaryKey := UTF8Encode('"' + #$D83D#$DE80 + '"');
    CheckRejected('duplicate supplementary key in an ignored object',
      cStart + ',"future":[{' + lSupplementaryKey + ':1,"\uD83D\uDE80":2}]' + cEnd);

    SetLength(lBom, 3);
    lBom[1] := AnsiChar($EF);
    lBom[2] := AnsiChar($BB);
    lBom[3] := AnsiChar($BF);
    CheckRejected('UTF-8 BOM', lBom + cStart + cEnd);

    lSmall := UTF8Encode('{"version":1,"events":[{"Name":"' + #$D83D#$DE80 +
      '","EventPlan":"0 7 * * *"}]}');
    for i := 0 to Length(lSmall) - 1 do
      CheckRejected('truncated at byte ' + IntToStr(i), Copy(lSmall, 1, i));
    for i := Low(cBadRows) to High(cBadRows) do
      CheckRejected('invalid field ' + IntToStr(i),
        cStart + '},' + cBadRows[i] + ']}');
    CheckRejected('missing required plan', '{"version":1,"events":[{"Name":"candidate"}]}');
    CheckRejected('missing required version', '{"events":[]}');
    CheckRejected('missing required events', '{"version":1}');

    WriteJson(lPath, cStart + ',"Tag":-0,"future":[{"x":null,"X":1e999999,"\u0058x":true}]' + cEnd);
    Assert.AreEqual(1, lCron.RestoreScheduleState(True), 'Unique unknown members and absent optional fields');
    lEvents := lCron.Snapshot;
    Assert.AreEqual<NativeInt>(1, Length(lEvents));
    Assert.AreEqual('candidate', lEvents[0].Name);
    Assert.AreEqual('0 7 * * *', lEvents[0].EventPlan);
    Assert.AreEqual(0, lEvents[0].Tag, 'JSON signed zero is integer zero');
    Assert.IsFalse(lEvents[0].Enabled);
    Assert.IsFalse(lEvents[0].Paused);
  finally
    lCron.Free;
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

{$IFDEF LINUX}
procedure TTestJsonScheduleStore.SymlinkParentUsesKernelResolution;
const
  cResolved: UTF8String = '{"version":1,"events":[{"Name":"resolved","EventPlan":""}]}';
  cLexical: UTF8String = '{"version":1,"events":[{"Name":"lexical","EventPlan":""}]}';
var
  lRoot, lReal, lChild, lLink, lRealFile, lLexicalFile, lSpelled: string;
  lRows: TArray<TMaxCronPersistedEvent>;
  lStore: IMaxCronScheduleStore;
begin
  lRoot := SchedulePath;
  lReal := lRoot + '/real';
  lChild := lReal + '/child';
  lLink := lRoot + '/link';
  lRealFile := lReal + '/schedule.json';
  lLexicalFile := lRoot + '/schedule.json';
  lSpelled := lLink + '/../schedule.json';
  Assert.IsTrue(CreateDir(lRoot));
  try
    Assert.IsTrue(CreateDir(lReal));
    Assert.IsTrue(CreateDir(lChild));
    TestLibcSymlink(lChild, lLink);
    WriteJson(lRealFile, cResolved);
    WriteJson(lLexicalFile, cLexical);

    lStore := CreateMaxCronJsonScheduleStore(lSpelled);
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(1, Length(lRows));
    Assert.AreEqual('resolved', lRows[0].Name, 'Load must follow the kernel through link/..');
    lRows[0].Name := 'saved';
    lStore.Save(lRows);
    CheckJsonBytes(lLexicalFile, cLexical, 'The lexical sibling must stay intact');
    lStore := CreateMaxCronJsonScheduleStore(lRealFile);
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(1, Length(lRows));
    Assert.AreEqual('saved', lRows[0].Name, 'Save must publish in the resolved directory');
  finally
    DeleteFile(lLexicalFile);
    DeleteFile(lRealFile);
    DeleteFile(lLink);
    RemoveDir(lChild);
    RemoveDir(lReal);
    RemoveDir(lRoot);
  end;
end;
{$ENDIF}

procedure TTestJsonScheduleStore.MissingFileReturnsFalse;
var
  lStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
begin
  lStore := CreateMaxCronJsonScheduleStore(SchedulePath);
  SetLength(lRows, 1);
  Assert.IsFalse(lStore.TryLoad(lRows));
  Assert.AreEqual<NativeInt>(0, Length(lRows));
end;

procedure TTestJsonScheduleStore.VersionAndOptionalFields;
const
  cOptional: UTF8String = '{"future":{"extension":[null,42]},"version":1,' +
    '"events":[{"Name":"old","future":true,"EventPlan":""}]}';
var
  lPath: string;
  lStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
  lBytes: UTF8String;
  lRaised: Boolean;
begin
  lPath := SchedulePath;
  try
    lStore := CreateMaxCronJsonScheduleStore(lPath);
    WriteJson(lPath, cOptional);
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(1, Length(lRows));
    Assert.IsFalse(lRows[0].Paused);
    Assert.AreEqual(Int64(0), lRows[0].PausedRemainingMs);
    Assert.AreEqual(Ord(esInstance), Ord(lRows[0].Scope));
    Assert.AreEqual(Ord(cpRerun), Ord(lRows[0].CrashPolicy));
    Assert.AreEqual('', lRows[0].HolidayCalendarId);
    Assert.AreEqual('', lRows[0].ExceptPlan, 'Older rows have no exclusion');
    Assert.AreEqual(0, lRows[0].DetachedIntervalJournalVersion, 'Older v1 rows have no detached journal');
    Assert.AreEqual<NativeInt>(0, Length(lRows[0].DetachedIntervalDueUtcMs), 'Older v1 rows have no detached slots');

    WriteJson(lPath, '{"version":2,"events":[]}');
    Assert.IsTrue(lStore.TryLoad(lRows), 'Format version 2 loads cleanly');
    Assert.AreEqual<NativeInt>(0, Length(lRows));

    WriteJson(lPath, '{"version":3,"events":[]}');
    lRaised := False;
    try
      lStore.TryLoad(lRows);
    except
      on E: EMaxCronJsonStoreError do
      begin
        lRaised := True;
        Assert.IsTrue(Pos('unsupported version', E.Message) > 0, E.Message);
      end;
    end;
    Assert.IsTrue(lRaised);
    Assert.AreEqual<NativeInt>(0, Length(lRows));

    WriteJson(lPath, '{"version":0,"events":[]}');
    lRaised := False;
    try
      lStore.TryLoad(lRows);
    except
      on E: EMaxCronJsonStoreError do
      begin
        lRaised := True;
        Assert.IsTrue(Pos('unsupported version', E.Message) > 0, E.Message);
      end;
    end;
    Assert.IsTrue(lRaised);
    Assert.AreEqual<NativeInt>(0, Length(lRows));

    lStore.Save(lRows);
    ReadJsonBytes(lPath, lBytes);
    Assert.IsTrue(HasJsonVersion(lBytes, 1),
      'Snapshots without detached journals stay on version 1');
    Assert.IsTrue(lStore.TryLoad(lRows), 'An empty schedule file exists and loads');
    Assert.AreEqual<NativeInt>(0, Length(lRows));
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

procedure TTestJsonScheduleStore.DetachedJournalVersioningAndValidation;
const
  cBadV2: array[0..12] of UTF8String = (
    '{"version":1,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1}]}',
    '{"version":1,"events":[{"Name":"a","EventPlan":"","DetachedIntervalDueUtcMs":["1000"]}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":-1}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":2}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":"1"}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":0,"DetachedIntervalDueUtcMs":[]}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalDueUtcMs":["1000"]}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1,"DetachedIntervalDueUtcMs":123}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1,"DetachedIntervalDueUtcMs":[1000]}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1,"DetachedIntervalDueUtcMs":["0"]}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1,"DetachedIntervalDueUtcMs":["-1000"]}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1,"DetachedIntervalDueUtcMs":["01000"]}]}',
    '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1,"DetachedIntervalDueUtcMs":["9223372036854776"]}]}');
var
  i: Integer;
  lPath: string;
  lStore: IMaxCronScheduleStore;
  lInput, lRows: TArray<TMaxCronPersistedEvent>;
  lBytes, lCommitted: UTF8String;
  lRaised: Boolean;

  procedure CheckInvalidSave(const aLabel: string; const aRow: TMaxCronPersistedEvent);
  var
    lFailed: Boolean;
    lSaveRows: TArray<TMaxCronPersistedEvent>;
  begin
    SetLength(lSaveRows, 1);
    lSaveRows[0] := aRow;
    lFailed := False;
    try
      lStore.Save(lSaveRows);
    except
      on E: EMaxCronJsonStoreError do
        lFailed := True;
    end;
    Assert.IsTrue(lFailed, aLabel + ' must raise EMaxCronJsonStoreError');
    CheckJsonBytes(lPath, lCommitted, aLabel + ' must leave committed file unchanged');
  end;

begin
  lPath := SchedulePath;
  try
    lStore := CreateMaxCronJsonScheduleStore(lPath);
    SetLength(lInput, 2);
    lInput[0] := Default(TMaxCronPersistedEvent);
    lInput[0].Name := 'plain';
    lInput[0].EventPlan := '@every 1s';
    lInput[1] := Default(TMaxCronPersistedEvent);
    lInput[1].Name := 'detached';
    lInput[1].EventPlan := '@every 2s';

    // Without detached work, Save emits version 1 and omits detached fields.
    lStore.Save(lInput);
    ReadJsonBytes(lPath, lBytes);
    Assert.IsTrue(HasJsonVersion(lBytes, 1), 'Ordinary snapshot emits version 1');
    Assert.AreEqual(0, Pos(UTF8String('DetachedInterval'), lBytes), 'Version 1 omits detached fields');
    lCommitted := lBytes;

    // With detached work on one row, Save upgrades the document to version 2.
    lInput[1].DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    SetLength(lInput[1].DetachedIntervalDueUtcMs, 2);
    lInput[1].DetachedIntervalDueUtcMs[0] := 1795168801000;
    lInput[1].DetachedIntervalDueUtcMs[1] := 1795168803000;
    lStore.Save(lInput);
    ReadJsonBytes(lPath, lBytes);
    Assert.IsTrue(HasJsonVersion(lBytes, 2), 'Detached journal snapshot emits version 2');
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(2, Length(lRows));
    Assert.AreEqual(0, lRows[0].DetachedIntervalJournalVersion);
    Assert.AreEqual<NativeInt>(0, Length(lRows[0].DetachedIntervalDueUtcMs));
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lRows[1].DetachedIntervalJournalVersion);
    Assert.AreEqual<NativeInt>(2, Length(lRows[1].DetachedIntervalDueUtcMs));
    Assert.AreEqual(Int64(1795168801000), lRows[1].DetachedIntervalDueUtcMs[0]);
    Assert.AreEqual(Int64(1795168803000), lRows[1].DetachedIntervalDueUtcMs[1]);

    // Clearing the detached journal returns future saves to version 1.
    lInput[1].DetachedIntervalJournalVersion := 0;
    lInput[1].DetachedIntervalDueUtcMs := nil;
    lStore.Save(lInput);
    ReadJsonBytes(lPath, lCommitted);
    Assert.IsTrue(HasJsonVersion(lCommitted, 1), 'Cleared journal returns to version 1');

    // Invalid Save inputs are rejected before overwriting the file.
    lInput[0].DetachedIntervalJournalVersion := 2;
    CheckInvalidSave('unsupported journal version on save', lInput[0]);
    lInput[0].DetachedIntervalJournalVersion := -1;
    CheckInvalidSave('negative journal version on save', lInput[0]);
    lInput[0].DetachedIntervalJournalVersion := 0;
    SetLength(lInput[0].DetachedIntervalDueUtcMs, 1);
    lInput[0].DetachedIntervalDueUtcMs[0] := 1000;
    CheckInvalidSave('version 0 with detached slots on save', lInput[0]);
    lInput[0].DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lInput[0].DetachedIntervalDueUtcMs[0] := 0;
    CheckInvalidSave('zero detached timestamp on save', lInput[0]);
    lInput[0].DetachedIntervalDueUtcMs[0] := High(Int64) div 1000 + 1;
    CheckInvalidSave('overflow detached timestamp on save', lInput[0]);

    // Valid v2 edge cases: explicit empty array and omitted array with version 1.
    WriteJson(lPath, '{"version":2,"events":[{"Name":"a","EventPlan":"","DetachedIntervalJournalVersion":1,"DetachedIntervalDueUtcMs":[]},' +
      '{"Name":"b","EventPlan":"","DetachedIntervalJournalVersion":1}]}');
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(2, Length(lRows));
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lRows[0].DetachedIntervalJournalVersion);
    Assert.AreEqual<NativeInt>(0, Length(lRows[0].DetachedIntervalDueUtcMs));
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lRows[1].DetachedIntervalJournalVersion);
    Assert.AreEqual<NativeInt>(0, Length(lRows[1].DetachedIntervalDueUtcMs));

    // Malformed v2 documents raise EMaxCronJsonStoreError naming the file.
    for i := Low(cBadV2) to High(cBadV2) do
    begin
      WriteJson(lPath, cBadV2[i]);
      lRaised := False;
      try
        lStore.TryLoad(lRows);
      except
        on E: EMaxCronJsonStoreError do
        begin
          lRaised := True;
          Assert.IsTrue(Pos(lPath, string(E.Message)) > 0, 'v2 bad case ' + IntToStr(i) + ': ' + string(E.Message));
        end;
      end;
      Assert.IsTrue(lRaised, 'Expected EMaxCronJsonStoreError for v2 bad case ' + IntToStr(i));
    end;
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

{$IFDEF MSWINDOWS}
procedure TTestJsonScheduleStore.BlockedReplaceLeavesCommittedFile;
const
  cCommitted: UTF8String = '{"version":1,"events":[{"Name":"old","EventPlan":"0 7 * * *"}]}';
var
  lPath: string;
  lStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
  lHandle: THandle;
  lRaised: Boolean;
begin
  lPath := SchedulePath;
  try
    WriteJson(lPath, cCommitted);
    lHandle := CreateFileW(PWideChar(lPath), GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE, nil,
      OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
    if lHandle = INVALID_HANDLE_VALUE then
      RaiseLastOSError;
    try
      lStore := CreateMaxCronJsonScheduleStore(lPath);
      SetLength(lRows, 1);
      lRows[0].Name := 'new';
      lRows[0].EventPlan := '0 8 * * *';
      lRaised := False;
      try
        lStore.Save(lRows);
      except
        on E: EMaxCronJsonStoreError do
        begin
          lRaised := True;
          Assert.IsTrue(Pos('MoveFileExW', E.Message) > 0, E.Message);
          Assert.IsTrue(Pos(lPath, string(E.Message)) > 0, E.Message);
          Assert.IsTrue((Pos('OS error 5)', E.Message) > 0) or (Pos('OS error 32)', E.Message) > 0), E.Message);
        end;
      end;
      Assert.IsTrue(lRaised, 'Overwrite must require delete sharing, unlike writing in place');
      CheckJsonBytes(lPath, cCommitted, 'A failed replacement leaves every old byte intact');
    finally
      CloseHandle(lHandle);
    end;

    lStore.Save(lRows);
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(1, Length(lRows));
    Assert.AreEqual('new', lRows[0].Name);
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;
{$ENDIF}

end.
