unit TestEventPreview;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}Classes, SyncObjs,{$ELSE}System.Classes, System.SyncObjs,{$ENDIF}
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.TimeZone, TestVirtualTimer;

type
  TCronInteractionEdit = (cieBlackoutStart, cieBlackoutEnd, cieExceptPlan, cieExcludedDates,
    cieHoliday, cieWeekdays, ciePlan, cieDialect, cieZone, cieDstFall, cieValidFrom, cieValidTo,
    cieUnrelated);

  TCronPreviewEdit = reference to procedure(const aEvent: IMaxCronEvent);

  [TestFixture]
  TTestEventPreview = class
  private
    fCron: TmaxCron;
    fTimer: TVirtualTimer;
    fFired: TArray<TMaxCronPreviewRun>;
    fCount: Integer;
    fZone: ICronZoneRules;
    fReserved, fReservedWindow: TMaxCronPreviewRuns;
    fHolidayProbeThread: TThread;
    fHolidayProbeCalls: Integer;
    fHolidayProbeDone: TEvent;
    fHolidayProbeEvent: IMaxCronEvent;
    procedure ProbeCalendarLocks;
    procedure JoinHolidayProbe;
    procedure CheckHolidaySequence(const aCalendar: IMaxCronHolidayCalendar;
      const aStartUs, aFirstUs, aSkippedUs, aLastUs: Int64);
    procedure CheckReboundHoliday(const aLegacy: Boolean);
    procedure CheckYearlyIcs(const aYear: Word);
    function AddCrossMidnightGap(const aGapUtcUs: Int64; const aNamed: Boolean = False): IMaxCronEvent;
    procedure CheckResolvedGapHoliday(const aNamed: Boolean);
    procedure FinishGapCase;
    procedure CheckGapRestore(const aLegacy: Boolean; const aNamed: Boolean = False);
    procedure StartBudgetCase(const aStartUs: Int64);
    procedure FinishBudgetCase;
    procedure CheckContinuation(const aPreview: Boolean);
    procedure CheckContinuationHostChange(const aZone: string; const aOldOffsetHours: Integer;
      const aPulse, aAtDue: Boolean);
    function AssertBudgetDue(const aEvent: IMaxCronEvent; const aBaseUs, aDueUs: Int64;
      const aStepLimit: Integer): Integer;
    procedure Start(const aUtcUs: Int64);
    procedure Finish(const aError: TObject);
    procedure Observe(aSender: IMaxCronEvent);
    procedure ObserveWithReservedFollower(aSender: IMaxCronEvent);
    procedure CheckReservedCase(const aPlan: string);
    procedure CheckCronInteraction(const aEdit: TCronInteractionEdit; const aMode: TmaxCronOverlapMode;
      const aManualFollower, aEditBeforeAdmission: Boolean);
    procedure CheckCronEditBeforeStart(const aEdit: TCronPreviewEdit; const aPlan, aZone: string;
      const aDueUs, aAllowedUs: Int64; const aAfterReservation: Boolean = False;
      const aSetup: TCronPreviewEdit = nil);
    procedure TickAt(const aUtcUs: Int64);
    function AddEvent(const aPlan, aZone: string): IMaxCronEvent;
    procedure Compare(const aEvent: IMaxCronEvent; const aStartUs, aEndUs, aStepUs: Int64;
      const aLabel: string; const aTimerStarted: Boolean = False; const aDrainUs: Int64 = 0);
  public
    [Test] procedure WeekdaysOnlyFriday;
    [Test] procedure WarsawFallBackRunTwice;
    [Test] procedure ValidToBeforeSecond;
    [Test] procedure DisabledOrUnparsedEmpty;
    [Test] procedure FixedDelayOverdue;
    [Test] procedure ReservedRunNowAtLimit;
    [Test] procedure PausedPreview;
    [Test] procedure PreviewDoesNotChangeState;
    [Test] procedure RestoredNeedsResolvePreview;
    [Test] procedure RunsBetweenBounds;
    [Test] procedure ConcurrentEditKeepsOnePlan;
    [Test] procedure ExceptPlan_EditBeforeDispatchAdmission;
    [Test] procedure ExcludedDates_EditBeforeDispatchAdmission;
    [Test] procedure HolidayCalendar_EditBeforeDispatchAdmission;
    [Test] procedure WeekdaysOnly_EditBeforeDispatchAdmission;
    [Test] procedure BlackoutStart_EditBeforeExecutionStart;
    [Test] procedure BlackoutEnd_EditBeforeExecutionStart;
    [Test] procedure ExceptPlan_EditKeepsEligibleShiftedDue;
    [Test] procedure ScheduleClockHooksOutsideLocks;
    [Test] procedure PublicClockConsumersOutsideLocks;

    [Test] procedure GeneratedScheduleClockInterleavings;
    [Test] procedure SetterResamplesClockAfterInterveningEdit;
    [Test] procedure RestoreClockRechecksDeletion;
    [Test] procedure ExceptPlan_ClockHookOutsideEventLock;
    [Test] procedure EqualExceptPlanDoesNotReadClock;
    [Test] procedure ExceptPlan_ResamplesClockAfterConcurrentEdit;
    [Test] procedure Coalesce_ExcludedReplacementKeepsScheduledFollower;
    [Test] procedure Coalesce_ExcludedReplacementKeepsManualFollower;
    [Test] procedure GeneratedCronEligibilityInteractions;
    [Test] procedure FixedRateOverdueWindow;
    [Test] procedure RangeRoundsStartToNearestMillisecond;
    [Test] procedure RangeRoundsEndToNearestMillisecond;
    [Test] procedure LargePreviewRequestsAreCapped;
    [Test] procedure GeneratedCron;
    [Test] procedure GeneratedIntervals;
    [Test] procedure GeneratedOverdue;
    [Test] procedure HolidayPolishEasterMonday;
    [Test] procedure HolidayPolishIndependenceDay;
    [Test] procedure HolidayUnitedStatesProfile;
    [Test] procedure HolidayYearlyIcsFirstYear;
    [Test] procedure HolidayYearlyIcsSecondYear;
    [Test] procedure HolidayInvalidIcsKeepsCalendar;
    [Test] procedure HolidayCombinedExclusions;
    [Test] procedure HolidayRangeAcrossHolidays;
    [Test] procedure HolidayUsesEventLocalDate;
    [Test] procedure HolidayReplacementAndClear;
    [Test] procedure HolidaySharedCalendarPreviewAndDispatch;
    [Test] procedure HolidayCalendarMutationDoesNotAffectBoundEvents;
    [Test] procedure HolidaySnapshotAndLockSafety;
    [Test] procedure HolidaySnapshotReadFailureIsAtomic;
    [Test] procedure HolidayOldReferenceReleasedOutsideLock;
    [Test] procedure HolidayPersistenceIdRoundTrip;
    [Test] procedure HolidayRestoreRevalidatesCheckpoint;
    [Test] procedure HolidayRestoreRevalidatesLegacyDue;
    [Test] procedure HolidayRestoreRejectsMissingOrWrongId;
    [Test] procedure HolidayLegacyWithoutId;
    [Test] procedure HolidayRunNowAndInterval;
    [Test] procedure HolidaySharedDoesNotClaimSkippedDue;
    [Test] procedure HolidayGapUsesResolvedDate;
    [Test] procedure HolidayGapIgnoresNominalDate;
    [Test] procedure HolidayGapFindsExcludedNominalOneShot;
    [Test] procedure HolidayGapResolvesExcludedDates;
    [Test] procedure HolidayGapResolvesWeekdays;
    [Test] procedure HolidayGapRestoreFromCheckpoint;
    [Test] procedure HolidayGapRestoreFromLegacyDue;
    [Test] procedure HolidayEmptyIdIsRejected;
    [Test] procedure HolidayRestoreChecksWarsawDate;
    [Test] procedure HolidaySundayGapWithWeekdaysOnly;
    [Test] procedure HolidayNuukPreviewAndDispatch;
    [Test] procedure HolidayNuukCheckpointRestore;
    [Test] procedure HolidayNuukLegacyRestore;
    [Test] procedure HolidayEmptyWeekdayPlanKeepsSearchLimit;
    [Test] procedure HolidayDstDifferential;
    [Test] procedure SearchBudget_R3Warsaw3900;
    [Test] procedure SearchBudget_HolidayRange4200;
    [Test] procedure SearchBudget_StepsIndependentOfRunLength;
    [Test] procedure SearchBudget_AlternatingSourcesAndWeekends;
    [Test] procedure SearchBudget_OneDayHole;
    [Test] procedure SearchBudget_RescuedGapAtRunEnd;
    [Test] procedure Continuation_EmptyScheduleReachesNotFound;
    [Test] procedure Continuation_ResumesAtCursor;
    [Test] procedure Continuation_CursorClearedByRestore;
    [Test] procedure Continuation_HostSwitchRestartsPreviewAndDispatch;
    [Test] procedure Continuation_HostRulesDifferential;
    [Test] procedure Preview_DuringContinuation;
    [Test] procedure HolidayLongRunDifferential;
  end;

implementation

uses
  {$IFDEF FPC}Generics.Collections, SysUtils, TypInfo,{$ELSE}System.Generics.Collections, System.SysUtils, System.TypInfo,{$ENDIF}
  maxCron.Holidays, TestRunCoordinatorFakes, TestZoneFakes;

const
  cSecondUs = Int64(1000000);
  cMinuteUs = Int64(60) * cSecondUs;
  cHourUs = Int64(60) * cMinuteUs;
  cDayUs = Int64(24) * cHourUs;
  cEachSecond = '* * * * * * *';

type
  TInteractionCheck = reference to procedure(const aStep: string);

  TInteractionRun = record
    UtcUs: Int64;
    Kind: TmaxCronRunKind;
  end;

  // This oracle sees only the fixture's instants, overlap policy and edit rule.
  // Pending reservations remain owned until replacement or a start decision.
  TInteractionOracle = record
    Mode: TmaxCronOverlapMode;
    Limit: Integer;
    FirstUs, SecondUs: Int64;
    EligibleInstants: set of 1..2;
    Held, CronAdmissionClosed: Boolean;
    Started, Pending: array[0..2] of TInteractionRun;
    StartedCount, PendingCount: Integer;
    function Eligible(const aRun: TInteractionRun): Boolean;
    function Admit(const aRun: TInteractionRun): Boolean;
    procedure Release;
  end;

  // Probe the former array interface by its original IID.
  ILegacyHolidayDaySerials = interface
    ['{D3ED1D8F-E880-4611-B5C8-1F870729F8CA}']
    function GetDaySerials: TArray<Integer>;
  end;

  TPreviewStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fEvents: TArray<TMaxCronPersistedEvent>;
  public
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  TProbeHolidayCalendar = class(TInterfacedObject, IMaxCronHolidayCalendar)
  private
    fOnRead: TThreadMethod;
  public
    Day: TDateTime;
    Days: TArray<TDateTime>;
    Key: string;
    ReadCount, IsHolidayCount: Integer;
    FailRead, TooManyDays: Boolean;
    OnDestroy: TThreadMethod;
    constructor Create(const aOnRead: TThreadMethod);
    destructor Destroy; override;
    function GetId: string;
    function IsHoliday(const aDate: TDateTime): Boolean;
    function GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
  end;

constructor TProbeHolidayCalendar.Create(const aOnRead: TThreadMethod);
begin
  inherited Create;
  fOnRead := aOnRead;
  Key := 'office';
end;

destructor TProbeHolidayCalendar.Destroy;
begin
  if Assigned(OnDestroy) then OnDestroy;
  inherited;
end;

function TProbeHolidayCalendar.GetId: string;
begin
  if Assigned(fOnRead) then fOnRead;
  Result := Key;
end;

function TProbeHolidayCalendar.IsHoliday(const aDate: TDateTime): Boolean;
begin
  Inc(IsHolidayCount);
  if Assigned(fOnRead) then fOnRead;
  Result := Trunc(aDate) = Trunc(Day);
end;

function TProbeHolidayCalendar.GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
var
  i: Integer;
begin
  Inc(ReadCount);
  if Assigned(fOnRead) then fOnRead;
  Assert.AreEqual<TDateTime>(EncodeDate(1900, 1, 1), aFirstDate, 'snapshot start');
  Assert.AreEqual<TDateTime>(EncodeDate(3000, 12, 31), aLastDate, 'snapshot end');
  if FailRead then raise EMaxCronHolidayError.Create('calendar read failed');
  Result := nil;
  if TooManyDays then
  begin
    SetLength(Result, cMaxCronHolidayMaxDays + 1);
    Exit;
  end;
  if Length(Days) <> 0 then
  begin
    SetLength(Result, Length(Days));
    for i := 0 to High(Days) do Result[i].Date := Days[i];
    Exit;
  end;
  SetLength(Result, 3);
  Result[0].Date := Day + 7;
  Result[1].Date := Day;
  Result[2].Date := Day;
end;

procedure TPreviewStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  fEvents := Copy(aEvents);
end;

function TPreviewStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(fEvents);
  Result := True;
end;

function UtcUs(const aYear, aMonth, aDay, aHour, aMinute: Word): Int64;
begin
  Result := maxCron.CronDateTimeToInstantUs(EncodeDate(aYear, aMonth, aDay) +
    EncodeTime(aHour, aMinute, 0, 0));
end;

function Wall(const aUtcUs: Int64): TDateTime;
begin
  Result := maxCron.CronMsToDateTime(CronSystemZoneRules.UtcToLocalMs(
    maxCron.CronFloorDiv(aUtcUs, cCronUsPerMs)));
end;

procedure AssertInstants(const aRuns: TMaxCronPreviewRuns; const aExpected: array of Int64;
  const aLabel: string);
var
  i: Integer;
begin
  Assert.AreEqual<Integer>(Length(aExpected), Length(aRuns), aLabel + ' count');
  for i := 0 to High(aExpected) do
  begin
    Assert.AreEqual<Int64>(aExpected[i], aRuns[i].UtcUs, aLabel + ' UTC instant');
    Assert.AreEqual<TDateTime>(maxCron.CronInstantUsToDateTime(aExpected[i]), aRuns[i].Utc,
      aLabel + ' UTC date-time');
  end;
end;

procedure AssertRun(const aExpected, aActual: TMaxCronPreviewRun; const aLabel: string);
begin
  Assert.AreEqual<Int64>(aExpected.UtcUs, aActual.UtcUs, aLabel + ' UTC instant');
  Assert.AreEqual<TDateTime>(aExpected.Utc, aActual.Utc, aLabel + ' UTC date-time');
  Assert.AreEqual<TDateTime>(aExpected.LocalTime, aActual.LocalTime, aLabel + ' local date-time');
end;

procedure TTestEventPreview.Start(const aUtcUs: Int64);
begin
  SetLength(fFired, 256);
  fCount := 0;
  fTimer := TVirtualTimer.Create(cVirtualStartMonoUs, aUtcUs);
  fCron := TmaxCron.Create(ctPortable);
  fCron.DefaultMisfireCatchUpLimit := 128;
end;

procedure TTestEventPreview.Finish(const aError: TObject);
begin
  try
    FinishVirtualScenario(fTimer, fCron, aError);
  finally
    fReserved := nil;
    fReservedWindow := nil;
    fFired := nil;
    fZone := nil;
  end;
end;

function TTestEventPreview.AddEvent(const aPlan, aZone: string): IMaxCronEvent;
var
  lName, lError: string;
begin
  Result := fCron.Add('preview');
  if aPlan <> '' then
    Result.EventPlan := aPlan;
  Result.TimeZoneId := aZone;
  Result.InvokeMode := imMainThread;
  Result.OnScheduleEvent := Observe;
  if (aZone = 'LOCAL') or (Copy(aPlan, 1, 6) = '@every') then
    fZone := CronSystemZoneRules
  else
    Assert.IsTrue(TryResolveCronZone(aZone, CronZoneDataRoot, fZone, lName, lError), lError);
end;

procedure TTestEventPreview.Observe(aSender: IMaxCronEvent);
var
  lRun: TMaxCronRunInfo;
begin
  if not TryGetCurrentCronRun(lRun) then
    raise Exception.Create('missing run context');
  if fCount >= Length(fFired) then
    raise Exception.Create('too many scheduled runs');
  fFired[fCount].UtcUs := lRun.ScheduledUtcUs;
  fFired[fCount].Utc := lRun.ScheduledUtc;
  fFired[fCount].LocalTime := maxCron.CronMsToDateTime(fZone.UtcToLocalMs(
    maxCron.CronFloorDiv(lRun.ScheduledUtcUs, cCronUsPerMs)));
  Inc(fCount);
end;

procedure TTestEventPreview.TickAt(const aUtcUs: Int64);
begin
  fTimer.Advance(aUtcUs - fTimer.UtcUs);
  fCron.TickAtUtcUs(aUtcUs);
end;

procedure TTestEventPreview.WeekdaysOnlyFriday;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 10, 29, 0, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.WeekdaysOnly := True;
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(3), [lBaseUs + 12 * cHourUs,
      lBaseUs + 3 * cDayUs + 12 * cHourUs, lBaseUs + 4 * cDayUs + 12 * cHourUs], 'Friday through Tuesday');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.WarsawFallBackRunTwice;
var
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
  lBaseUs: Int64;
  lLocal: TDateTime;
begin
  lBaseUs := UtcUs(2027, 10, 31, 0, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('30 2 * * *', 'Europe/Warsaw');
    lEvent.DstFallPolicy := dfpRunTwice;
    lEvent.Run;
    lRuns := lEvent.GetUpcomingRuns(2);
    AssertInstants(lRuns, [lBaseUs + 30 * cMinuteUs, lBaseUs + 90 * cMinuteUs], 'Warsaw fold');
    lLocal := EncodeDate(2027, 10, 31) + EncodeTime(2, 30, 0, 0);
    Assert.AreEqual<TDateTime>(lLocal, lRuns[0].LocalTime);
    Assert.AreEqual<TDateTime>(lLocal, lRuns[1].LocalTime);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ValidToBeforeSecond;
var
  lEvent: IMaxCronEvent;
  lBaseUs, lFirstUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  lFirstUs := lBaseUs + 12 * cHourUs;
  Start(lBaseUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.ValidTo := Wall(lFirstUs);
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(3), [lFirstUs], 'inclusive ValidTo');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.DisabledOrUnparsedEmpty;
var
  lEvent, lUnparsed: IMaxCronEvent;
  lBase: TDateTime;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  lBase := maxCron.CronInstantUsToDateTime(lBaseUs);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [lBaseUs + cSecondUs], 'enabled control');
    lEvent.Stop;
    Assert.AreEqual<Integer>(0, Length(lEvent.GetUpcomingRuns(1)), 'disabled');
    lUnparsed := fCron.Add('unparsed');
    Assert.AreEqual<Integer>(0, Length(lUnparsed.GetUpcomingRuns(1)), 'unparsed');
    lEvent.Run;
    Assert.AreEqual<Integer>(0, Length(lEvent.GetUpcomingRuns(0)), 'zero count');
    Assert.AreEqual<Integer>(0, Length(lEvent.GetRunsBetween(lBase, lBase)), 'empty range');
    Assert.AreEqual<Integer>(0, Length(lEvent.GetRunsBetween(lBase, lBase + 1, 0)), 'zero limit');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.FixedDelayOverdue;
var
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
  lBaseUs: Int64;
  lError: TObject;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  Start(lBaseUs);
  lError := nil;
  try
    try
      lEvent := AddEvent('@every 60s fixed-delay', 'LOCAL');
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.Run;
      fTimer.Advance(90 * cSecondUs);
      lRuns := lEvent.GetUpcomingRuns(3);
      AssertInstants(lRuns, [lBaseUs + 60 * cSecondUs, lBaseUs + 150 * cSecondUs,
        lBaseUs + 210 * cSecondUs], 'late fixed-delay');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 90 * cSecondUs),
        maxCron.CronInstantUsToDateTime(lBaseUs + 150 * cSecondUs)), [],
        'overdue due precedes start and the next due equals the exclusive end');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 60 * cSecondUs),
        maxCron.CronInstantUsToDateTime(lBaseUs + 150 * cSecondUs)), [lBaseUs + 60 * cSecondUs],
        'overdue due equals the inclusive start');
      fTimer.Start(fCron);
      fTimer.RunUntil(fTimer.MonoAtUtc(lBaseUs + 210 * cSecondUs));
      Assert.AreEqual<Integer>(3, fCount);
      AssertRun(fFired[0], lRuns[0], 'late fixed-delay first run');
      AssertRun(fFired[1], lRuns[1], 'late fixed-delay second run');
      AssertRun(fFired[2], lRuns[2], 'late fixed-delay third run');
    except
      lError := AcquireExceptionObject;
    end;
  finally
    Finish(lError);
  end;
end;

procedure TTestEventPreview.ObserveWithReservedFollower(aSender: IMaxCronEvent);
var
  lRun: TMaxCronRunInfo;
begin
  if not TryGetCurrentCronRun(lRun) then
    raise Exception.Create('missing run context');
  if lRun.Kind = rkScheduled then
  begin
    Observe(aSender);
    Exit;
  end;
  if not aSender.RunNow then
    raise Exception.Create('manual follower admission failed');
  fReserved := aSender.GetUpcomingRuns(1);
  fReservedWindow := aSender.GetRunsBetween(maxCron.CronInstantUsToDateTime(fTimer.UtcUs),
    maxCron.CronInstantUsToDateTime(fTimer.UtcUs + 2 * cSecondUs));
  TickAt(fTimer.UtcUs + cSecondUs);
end;

procedure TTestEventPreview.CheckReservedCase(const aPlan: string);
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  Start(lBaseUs);
  try
    SetMaxCronAdmissionHook(nil);
    lEvent := AddEvent(aPlan, 'UTC');
    lEvent.OverlapMode := omSerializeCoalesce;
    lEvent.OnScheduleEvent := ObserveWithReservedFollower;
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [lBaseUs + cSecondUs], 'capacity available before RunNow');
    Assert.IsTrue(lEvent.RunNow, 'start manual head');
    while CheckSynchronize(0) do
      ;
    Assert.AreEqual<Integer>(0, Length(fReserved), 'all capacity reserved');
    Assert.AreEqual<Integer>(0, Length(fReservedWindow), 'range capacity reserved');
    // The coordinator-approved exception is precisely this charged follower.
    Assert.AreEqual<Integer>(1, fCount, 'scheduled run may reuse the queued manual reservation');
    Assert.AreEqual<Int64>(lBaseUs + cSecondUs, fFired[0].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ReservedRunNowAtLimit;
begin
  CheckReservedCase(cEachSecond + ' 2');
end;

procedure TTestEventPreview.PausedPreview;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('@every 10s', 'LOCAL');
    lEvent.Run;
    fTimer.Advance(3 * cSecondUs);
    Assert.IsTrue(lEvent.Pause);
    fTimer.Advance(20 * cSecondUs);
    AssertInstants(lEvent.GetUpcomingRuns(2), [lBaseUs + 30 * cSecondUs,
      lBaseUs + 40 * cSecondUs], 'frozen interval countdown');
    Assert.IsTrue(lEvent.Paused);
    Assert.IsTrue(lEvent.Resume);
    lEvent.Stop;
    lEvent.EventPlan := cEachSecond;
    lEvent.Run;
    Assert.IsTrue(lEvent.Pause);
    fTimer.Advance(5 * cSecondUs);
    AssertInstants(lEvent.GetUpcomingRuns(2), [lBaseUs + 29 * cSecondUs,
      lBaseUs + 30 * cSecondUs], 'paused cron skips missed occurrences');
    Assert.IsTrue(lEvent.Paused);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.PreviewDoesNotChangeState;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
  lNext, lLast: TDateTime;
  lCalls, lAttempts, lAfterCalls, lAfterAttempts: Integer;
begin
  lBaseUs := UtcUs(2027, 10, 31, 0, 0);
  Start(lBaseUs);
  try
    SetMaxCronAdmissionHook(nil);
    lEvent := AddEvent(cEachSecond + ' 3', 'Europe/Warsaw');
    lEvent.Run;
    TickAt(lBaseUs + cSecondUs);
    lNext := lEvent.NextSchedule;
    lLast := lEvent.LastExecution;
    GetMaxCronNamedSearchForTests(lEvent, lCalls, lAttempts);
    AssertInstants(lEvent.GetUpcomingRuns(5),
      [lBaseUs + 2 * cSecondUs, lBaseUs + 3 * cSecondUs], 'two executions remain');
    AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 3 * cSecondUs),
      maxCron.CronInstantUsToDateTime(lBaseUs + 6 * cSecondUs)), [lBaseUs + 3 * cSecondUs],
      'earlier occurrences still consume capacity');
    GetMaxCronNamedSearchForTests(lEvent, lAfterCalls, lAfterAttempts);
    Assert.AreEqual(lCalls, lAfterCalls);
    Assert.AreEqual(lAttempts, lAfterAttempts);
    Assert.AreEqual<TDateTime>(lNext, lEvent.NextSchedule);
    Assert.AreEqual<TDateTime>(lLast, lEvent.LastExecution);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
    TickAt(lBaseUs + 2 * cSecondUs);
    Assert.AreEqual<Integer>(2, fCount);
    Assert.AreEqual<Int64>(lBaseUs + 2 * cSecondUs, fFired[1].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.RestoredNeedsResolvePreview;
var
  lRow: TMaxCronPersistedEvent;
  lRows: TArray<TMaxCronPersistedEvent>;
  lEvent: IMaxCronEvent;
  lStore: IMaxCronScheduleStore;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  try
    SetMaxCronAdmissionHook(nil);
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'pending resolution';
    lRow.EventPlan := cEachSecond;
    lRow.Dialect := cdMaxCron;
    lRow.TimeZoneId := 'UTC';
    lRow.InvokeMode := imMainThread;
    lRow.Enabled := True;
    lRow.NextSchedule := Wall(lBaseUs + 2 * cSecondUs);
    lRow.NextScheduleNeedsResolve := True;
    lStore := TPreviewStore.Create;
    lStore.Save([lRow]);
    fCron.ScheduleStore := lStore;
    Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState);
    lEvent := fCron.Snapshot[0];
    lEvent.OnScheduleEvent := Observe;
    fZone := CreateCronZone('test UTC projection', TCronFixedZoneSource.Create(0));
    AssertInstants(lEvent.GetUpcomingRuns(1), [lBaseUs + 3 * cSecondUs], 'resolve pass is not a run');
    fCron.SaveScheduleState;
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.IsTrue(lRows[0].NextScheduleNeedsResolve, 'preview preserves pending resolution');
    Assert.AreEqual<TDateTime>(lRow.NextSchedule, lRows[0].NextSchedule);
    TickAt(lBaseUs + 2 * cSecondUs);
    Assert.AreEqual<Integer>(0, fCount);
    TickAt(lBaseUs + 3 * cSecondUs);
    Assert.AreEqual<Integer>(1, fCount);
    Assert.AreEqual<Int64>(lBaseUs + 3 * cSecondUs, fFired[0].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.RunsBetweenBounds;
var
  lEvent: IMaxCronEvent;
  lWalked, lJumped: TMaxCronPreviewRuns;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.Run;
    lWalked := lEvent.GetUpcomingRuns(100);
    lJumped := lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 99 * cDayUs),
      maxCron.CronInstantUsToDateTime(lBaseUs + 100 * cDayUs));
    AssertInstants(lJumped, [lBaseUs + 99 * cDayUs], 'far inclusive start and exclusive end');
    Assert.AreEqual<Integer>(100, Length(lWalked), 'walked control');
    AssertRun(lWalked[98], lJumped[0], 'jump agrees with walking');
  finally
    Finish(nil);
  end;
end;

function InteractionRun(const aUtcUs: Int64; const aKind: TmaxCronRunKind): TInteractionRun;
begin
  Result.UtcUs := aUtcUs;
  Result.Kind := aKind;
end;

function TInteractionOracle.Eligible(const aRun: TInteractionRun): Boolean;
begin
  if aRun.Kind = rkRunNow then Exit(True);
  if aRun.UtcUs = FirstUs then Exit(1 in EligibleInstants);
  Result := (aRun.UtcUs = SecondUs) and (2 in EligibleInstants);
end;

function TInteractionOracle.Admit(const aRun: TInteractionRun): Boolean;
begin
  if CronAdmissionClosed or (Held and (Mode = omSkipIfRunning)) then Exit(False);
  if Held and (Mode = omSerializeCoalesce) and (PendingCount <> 0) then
  begin
    if aRun.Kind = rkRunNow then Exit(True);
    if not Eligible(aRun) then Exit(False);
    Pending[0] := aRun;
    Exit(True);
  end;
  if StartedCount + PendingCount = Limit then Exit(False);
  if Held and (Mode <> omAllowOverlap) then
  begin
    Pending[PendingCount] := aRun;
    Inc(PendingCount);
  end else if Eligible(aRun) then
  begin
    Started[StartedCount] := aRun;
    Inc(StartedCount);
  end;
  Result := True;
end;

procedure TInteractionOracle.Release;
var
  i: Integer;
begin
  for i := 0 to PendingCount - 1 do
    if Eligible(Pending[i]) then
    begin
      Started[StartedCount] := Pending[i];
      Inc(StartedCount);
    end;
  PendingCount := 0;
  Held := False;
end;

procedure ApplyInteractionEdit(const aEdit: TCronInteractionEdit; const aEvent: IMaxCronEvent;
  var aOracle: TInteractionOracle);
begin
  // The UTC fixture is Sunday March 7 at 09:00 and 10:00. The fold fixture
  // has two UTC mappings of 02:00 Warsaw. Expected membership comes from
  // those literal times, dates and offsets, without calling a cron query.
  case aEdit of
    cieBlackoutStart: aEvent.BlackoutStartTime := EncodeTime(10, 0, 0, 0);
    cieBlackoutEnd: aEvent.BlackoutEndTime := EncodeTime(11, 0, 0, 0);
    cieExceptPlan: aEvent.ExceptPlan := '0 10 7 3 *';
    cieExcludedDates: aEvent.ExcludedDatesCsv := '2027-03-07';
    cieHoliday: aEvent.HolidayCalendar := TMaxCronHolidays.FromRules('closure', [
      TMaxCronHolidayRule.OneOff(2027, 3, 7, 'Closed')]);
    cieWeekdays: aEvent.WeekdaysOnly := True;
    ciePlan: aEvent.EventPlan := '0 9 * * * * 0 3';
    cieDialect: aEvent.Dialect := cdQuartzSecondsFirst;
    cieZone: aEvent.TimeZoneId := 'UTC+01:00';
    cieDstFall: aEvent.DstFallPolicy := dfpRunOnce;
    cieValidFrom: aEvent.ValidFrom := Wall(aOracle.FirstUs + cHourUs div 2);
    cieValidTo: aEvent.ValidTo := Wall(aOracle.FirstUs + cHourUs div 2);
    cieUnrelated: aEvent.ExceptPlan := '0 10 8 3 *';
  end;
  case aEdit of
    cieExcludedDates, cieHoliday, cieWeekdays, cieDialect: aOracle.EligibleInstants := [];
    cieValidFrom: aOracle.EligibleInstants := [2];
    cieUnrelated: aOracle.EligibleInstants := [1, 2];
  else
    aOracle.EligibleInstants := [1];
  end;
end;

procedure TTestEventPreview.CheckCronInteraction(const aEdit: TCronInteractionEdit;
  const aMode: TmaxCronOverlapMode; const aManualFollower, aEditBeforeAdmission: Boolean);
var
  lOracle: TInteractionOracle;
  lActual: array[0..2] of TInteractionRun;
  lCount, lSelection: Integer;
  lEvent: IMaxCronEvent;
  lPlan, lZone, lFailure: string;
  lHeadUs, lManualUs: Int64;
  lSawFirst, lSawSecond, lExpectedManual, lManualAccepted: Boolean;
  lCheck: TInteractionCheck;
begin
  lOracle := Default(TInteractionOracle);
  lOracle.Mode := aMode;
  lOracle.Limit := 3;
  lOracle.EligibleInstants := [1, 2];
  lOracle.FirstUs := UtcUs(2027, 3, 7, 9, 0);
  if aManualFollower then lPlan := '0 10 * * * * 0 3'
  else lPlan := '0 9,10 * * * * 0 3';
  lZone := 'UTC';
  if aEdit = cieDstFall then
  begin
    lOracle.FirstUs := UtcUs(2027, 10, 31, 0, 0);
    lZone := 'Europe/Warsaw';
    lPlan := '0 2 * * * * 0 3';
  end else if aEdit = cieDialect then
  begin
    // A compatible text with different semantics. Quartz has no limit field.
    if aManualFollower then lPlan := '0 10 * * * *'
    else lPlan := '0 9,10 * * * *';
    lOracle.Limit := MaxInt;
  end;
  lOracle.SecondUs := lOracle.FirstUs + cHourUs;
  lHeadUs := lOracle.FirstUs - cHourUs;
  lManualUs := lHeadUs + cHourUs div 2;
  Start(lHeadUs);
  try
    SetMaxCronAdmissionHook(nil);
    lEvent := AddEvent(lPlan, lZone);
    lEvent.OverlapMode := aMode;
    lEvent.MisfirePolicy := mpCatchUpAll;
    if aEdit = cieDstFall then
    begin
      if aManualFollower then lEvent.DstFallPolicy := dfpRunOncePreferSecondInstance
      else lEvent.DstFallPolicy := dfpRunTwice;
    end;
    if aEdit = cieBlackoutStart then
    begin
      lEvent.BlackoutStartTime := EncodeTime(11, 0, 0, 0);
      lEvent.BlackoutEndTime := EncodeTime(11, 0, 0, 0);
    end else if aEdit = cieBlackoutEnd then
    begin
      lEvent.BlackoutStartTime := EncodeTime(10, 0, 0, 0);
      lEvent.BlackoutEndTime := EncodeTime(10, 0, 0, 0);
    end;
    lCount := 0;
    lSelection := 0;
    lSawFirst := False;
    lSawSecond := False;
    lCheck :=
      procedure(const aStep: string)
      var
        i: Integer;
      begin
        Assert.AreEqual(lOracle.StartedCount, lCount, aStep + ' callback count');
        for i := 0 to lCount - 1 do
        begin
          Assert.AreEqual(lOracle.Started[i].UtcUs, lActual[i].UtcUs, aStep + ' callback instant');
          Assert.AreEqual(Ord(lOracle.Started[i].Kind), Ord(lActual[i].Kind), aStep + ' callback kind');
        end;
        Assert.AreEqual<UInt64>(UInt64(lOracle.StartedCount + lOracle.PendingCount),
          GetMaxCronExecutionChargesForTests(lEvent), aStep + ' charges including reservations');
        Assert.AreEqual<UInt64>(UInt64(lOracle.StartedCount), lEvent.NumOfExecutionsPerformed,
          aStep + ' started charges');
      end;
    lEvent.OnScheduleEvent := nil;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lRun: TMaxCronRunInfo;
      begin
        Assert.IsTrue(TryGetCurrentCronRun(lRun), 'run has a public identity');
        Assert.IsTrue(lCount <= High(lActual), 'callback bound');
        lActual[lCount] := InteractionRun(lRun.ScheduledUtcUs, lRun.Kind);
        Inc(lCount);
        if lCount <> 1 then Exit;
        lCheck('head started');
        lOracle.Held := True;
        SetMaxCronAdmissionHook(
          procedure(const aSelectedEvent: IMaxCronEvent; const aPoint: Integer)
          begin
            if (aPoint <> cCronBeforeExecutionForTests) or (lSelection = 0) then Exit;
            lCheck('selected before admission');
            if lSelection = 1 then
            begin
              lSawFirst := True;
              lOracle.Admit(InteractionRun(lOracle.FirstUs, rkScheduled));
            end else begin
              lSawSecond := True;
              if aEditBeforeAdmission then
              begin
                ApplyInteractionEdit(aEdit, aSelectedEvent, lOracle);
                lOracle.CronAdmissionClosed := aEdit = cieValidTo;
                lCheck('edited with an unadmitted selection');
              end;
              lOracle.Admit(InteractionRun(lOracle.SecondUs, rkScheduled));
            end;
          end);
        try
          try
            if aManualFollower then
            begin
              fTimer.Advance(lManualUs - fTimer.UtcUs);
              lExpectedManual := lOracle.Admit(InteractionRun(lManualUs, rkRunNow));
              lManualAccepted := aSender.RunNow;
              Assert.AreEqual(lExpectedManual, lManualAccepted, 'manual request admission');
            end else begin
              lSelection := 1;
              TickAt(lOracle.FirstUs);
              Assert.IsTrue(lSawFirst, 'first due reached selection');
            end;
            lCheck('first admission');
            lSelection := 2;
            TickAt(lOracle.SecondUs);
            Assert.IsTrue(lSawSecond, 'second due reached selection');
            lCheck('second admission');
            if not aEditBeforeAdmission then
            begin
              ApplyInteractionEdit(aEdit, aSender, lOracle);
              lCheck('edited after admission');
            end;
            lOracle.Release;
          except
            on E: Exception do lFailure := E.ClassName + ' ' + E.Message;
          end;
        finally
          SetMaxCronAdmissionHook(nil);
        end;
      end;
    lEvent.Run;
    if aManualFollower then
      AssertInstants(lEvent.GetUpcomingRuns(1), [lOracle.SecondUs], 'only second due configured')
    else
      AssertInstants(lEvent.GetUpcomingRuns(2), [lOracle.FirstUs, lOracle.SecondUs], 'both dues configured');
    Assert.IsTrue(lOracle.Admit(InteractionRun(lHeadUs, rkRunNow)));
    Assert.IsTrue(lEvent.RunNow, 'start the head');
    while CheckSynchronize(0) do
    begin
      // The serialized followers start after the head's callback returns.
    end;
    Assert.AreEqual('', lFailure, 'checks inside the held callback');
    lCheck('release and drain');
  finally
    if lEvent <> nil then lEvent.OnScheduleProc := nil;
    lCheck := nil;
    Finish(nil);
  end;
end;

procedure TTestEventPreview.Coalesce_ExcludedReplacementKeepsScheduledFollower;
begin
  CheckCronInteraction(cieExceptPlan, omSerializeCoalesce, False, True);
end;

procedure TTestEventPreview.Coalesce_ExcludedReplacementKeepsManualFollower;
begin
  CheckCronInteraction(cieExceptPlan, omSerializeCoalesce, True, True);
end;

procedure TTestEventPreview.GeneratedCronEligibilityInteractions;
var
  lEdit: TCronInteractionEdit;
  lMode: TmaxCronOverlapMode;
  lManual, lBefore: Boolean;
  lCases, lFailures: Integer;
  lFirstFailure, lCase: string;
begin
  lCases := 0;
  lFailures := 0;
  for lMode := Low(TmaxCronOverlapMode) to High(TmaxCronOverlapMode) do
    for lEdit := Low(TCronInteractionEdit) to High(TCronInteractionEdit) do
      for lManual := False to True do
        for lBefore := False to True do
        begin
          Inc(lCases);
          lCase := Format('mode=%d edit=%d manual=%d before=%d',
            [Ord(lMode), Ord(lEdit), Ord(lManual), Ord(lBefore)]);
          try
            CheckCronInteraction(lEdit, lMode, lManual, lBefore);
          except
            on E: Exception do
            begin
              Inc(lFailures);
              if lFirstFailure = '' then lFirstFailure := lCase + ' ' + E.Message;
              System.WriteLn('CRON_INTERACTION_FAIL ', lCase, ' ', E.Message);
            end;
          end;
        end;
  System.WriteLn('CRON_INTERACTIONS cases=', lCases, ' failures=', lFailures);
  Assert.AreEqual(0, lFailures, lFirstFailure);
end;

procedure TTestEventPreview.EqualExceptPlanDoesNotReadClock;
var
  lEvent: IMaxCronEvent;
  lCalls: Integer;
begin
  Start(UtcUs(2027, 3, 7, 8, 0));
  try
    lEvent := AddEvent('0 9 * * *', 'UTC');
    lEvent.ExceptPlan := '0 9 8 3 *';
    lEvent.Run;
    lCalls := 0;
    SetMaxCronUtcClockHook(
      function: Int64
      begin
        Inc(lCalls);
        Result := fTimer.UtcUs;
      end);
    try
      lEvent.ExceptPlan := '0 9 8 3 *';
    finally
      SetMaxCronUtcClockHook(nil);
    end;
    Assert.AreEqual(0, lCalls, 'equal assignment exits before sampling the clock');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ExceptPlan_ResamplesClockAfterConcurrentEdit;
var
  lEvent: IMaxCronEvent;
  lEditor: TThread;
  lEdit, lEdited: TEvent;
  lCalls: Integer;
  lEditCompleted: Boolean;
begin
  Start(UtcUs(2027, 3, 7, 8, 0));
  try
    lEvent := AddEvent('0 9 * * *', 'UTC');
    lEvent.Run;
    lEdit := TEvent.Create(nil, True, False, '');
    lEdited := TEvent.Create(nil, True, False, '');
    lEditor := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          if lEdit.WaitFor(cVirtualWatchdogMs) = wrSignaled then
            lEvent.ExceptPlan := '0 9 8 3 *';
        finally
          lEdited.SetEvent;
        end;
      end);
    lEditor.FreeOnTerminate := False;
    try
      lCalls := 0;
      lEditCompleted := False;
      lEditor.Start;
      try
        SetMaxCronUtcClockHook(
          function: Int64
          begin
            Inc(lCalls);
            if lCalls = 1 then
            begin
              lEdit.SetEvent;
              lEditCompleted := lEdited.WaitFor(cVirtualWatchdogMs) = wrSignaled;
            end;
            Result := fTimer.UtcUs;
          end);
        lEvent.ExceptPlan := '0 9 7 3 *';
      finally
        SetMaxCronUtcClockHook(nil);
        lEdit.SetEvent;
        lEditor.WaitFor;
      end;
      Assert.IsTrue(lEditCompleted and (lEditor.FatalException = nil), 'the edit interleaved with sampling');
      Assert.AreEqual(3, lCalls, 'first sample, concurrent edit sample, and fresh sample');
      Assert.AreEqual('0 9 7 3 *', lEvent.ExceptPlan);
      AssertInstants(lEvent.GetUpcomingRuns(1), [UtcUs(2027, 3, 8, 9, 0)], 'latest edit changed the due');
    finally
      lEditor.Free;
      lEdited.Free;
      lEdit.Free;
    end;
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.CheckCronEditBeforeStart(const aEdit: TCronPreviewEdit;
  const aPlan, aZone: string; const aDueUs, aAllowedUs: Int64; const aAfterReservation: Boolean; const aSetup: TCronPreviewEdit);
var
  lEvent: IMaxCronEvent;
  lEditor: TThread;
  lEdit, lEdited: TEvent;
  lEditRequested: Boolean;
  lRequestEdit: TThreadProcedure;
begin
  Start(aDueUs - cHourUs);
  try
    SetMaxCronAdmissionHook(nil);
    lEvent := AddEvent(aPlan, aZone);
    if Assigned(aSetup) then aSetup(lEvent);
    lEvent.DstSpringPolicy := dspRunAtNextValidTime;
    lEvent.MisfirePolicy := mpCatchUpAll;
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [aDueUs], 'pre-edit occurrence');

    lEdit := TEvent.Create(nil, True, False, '');
    lEdited := TEvent.Create(nil, True, False, '');
    lEditor := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          if lEdit.WaitFor(cVirtualWatchdogMs) <> wrSignaled then
            raise Exception.Create('cron dispatch did not reach the edit boundary');
          aEdit(lEvent);
        finally
          lEdited.SetEvent;
        end;
      end);
    lEditor.FreeOnTerminate := False;
    try
      lEditRequested := False;
      lRequestEdit :=
        procedure
        begin
          if lEditRequested then Exit;
          lEditRequested := True;
          lEdit.SetEvent;
          Assert.IsTrue(lEdited.WaitFor(cVirtualWatchdogMs) = wrSignaled, 'editor completed before start');
        end;
      lEditor.Start;
      try
        if aAfterReservation then
          SetMaxCronBeforeDispatchHook(
            procedure(const aMode: TmaxCronInvokeMode)
            begin
              lRequestEdit();
            end)
        else
          SetMaxCronAdmissionHook(
            procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
            begin
              if aPoint = cCronBeforeExecutionForTests then lRequestEdit();
            end);
        TickAt(aDueUs);
      finally
        SetMaxCronBeforeDispatchHook(nil);
        SetMaxCronAdmissionHook(nil);
        lEdit.SetEvent;
        lEditor.WaitFor;
      end;
      Assert.IsTrue(lEditRequested, 'the edit ran while the occurrence was selected');
      Assert.IsTrue(lEditor.FatalException = nil, 'the edit succeeded');
    finally
      lRequestEdit := nil;
      lEditor.Free;
      lEdited.Free;
      lEdit.Free;
    end;

    if aAllowedUs <> aDueUs then
    begin
      Assert.AreEqual(0, fCount, 'a due excluded before start must not fire');
      Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lEvent), 'the reservation was refunded');
      TickAt(aAllowedUs);
    end;
    Assert.AreEqual(1, fCount, 'the eligible due can spend the single slot');
    Assert.AreEqual(aAllowedUs, fFired[0].UtcUs);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ExceptPlan_EditBeforeDispatchAdmission;
begin
  CheckCronEditBeforeStart(
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.ExceptPlan := '0 9 1 * *';
    end, '0 9 * * * * 0 1', 'UTC', UtcUs(2027, 3, 1, 9, 0), UtcUs(2027, 3, 2, 9, 0));
end;

procedure TTestEventPreview.ExcludedDates_EditBeforeDispatchAdmission;
begin
  CheckCronEditBeforeStart(
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.ExcludedDatesCsv := '2027-03-01';
    end, '0 9 * * * * 0 1', 'UTC', UtcUs(2027, 3, 1, 9, 0), UtcUs(2027, 3, 2, 9, 0));
end;

procedure TTestEventPreview.HolidayCalendar_EditBeforeDispatchAdmission;
begin
  CheckCronEditBeforeStart(
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.HolidayCalendar := TMaxCronHolidays.FromRules('closure', [
        TMaxCronHolidayRule.OneOff(2027, 3, 1, 'Closed')]);
    end, '0 9 * * * * 0 1', 'UTC', UtcUs(2027, 3, 1, 9, 0), UtcUs(2027, 3, 2, 9, 0));
end;

procedure TTestEventPreview.WeekdaysOnly_EditBeforeDispatchAdmission;
begin
  CheckCronEditBeforeStart(
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.WeekdaysOnly := True;
    end, '0 9 * * * * 0 1', 'UTC', UtcUs(2027, 2, 28, 9, 0), UtcUs(2027, 3, 1, 9, 0));
end;

procedure TTestEventPreview.BlackoutStart_EditBeforeExecutionStart;
begin
  CheckCronEditBeforeStart(
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.BlackoutStartTime := EncodeTime(9, 0, 0, 0);
    end, '0 9,10 * * * * 0 1', 'UTC', UtcUs(2027, 3, 1, 9, 0), UtcUs(2027, 3, 1, 10, 0), True,
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.BlackoutStartTime := EncodeTime(10, 0, 0, 0);
      aEvent.BlackoutEndTime := EncodeTime(10, 0, 0, 0);
    end);
end;

procedure TTestEventPreview.BlackoutEnd_EditBeforeExecutionStart;
begin
  CheckCronEditBeforeStart(
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.BlackoutEndTime := EncodeTime(10, 0, 0, 0);
    end, '0 9,10 * * * * 0 1', 'UTC', UtcUs(2027, 3, 1, 9, 0), UtcUs(2027, 3, 1, 10, 0), True,
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.BlackoutStartTime := EncodeTime(9, 0, 0, 0);
      aEvent.BlackoutEndTime := EncodeTime(9, 0, 0, 0);
    end);
end;

procedure TTestEventPreview.ExceptPlan_EditKeepsEligibleShiftedDue;
begin
  CheckCronEditBeforeStart(
    procedure(const aEvent: IMaxCronEvent)
    begin
      aEvent.ExceptPlan := '30 2 29 * *';
    end, '30 2 * * * * 0 1', 'Europe/Warsaw', UtcUs(2027, 3, 28, 1, 0), UtcUs(2027, 3, 28, 1, 0), True);
end;

type
  TScheduleClockEdit = (scePlan, sceEnable, sceValidFrom, sceValidTo, sceDayMatch, sceZone,
    sceDstSpring, sceDstFall, sceWeekdays, sceExcludedDates, sceHoliday, sceBlackoutStart,
    sceBlackoutEnd, sceDialect, sceRun, sceRestoreMerge, sceRestoreReplace, sceIntervalUtc,
    sceIntervalMono, sceIntervalWall, sceIntervalRestore, sceFixedDelayCompletion, sceResume, sceDefaultDayMatch, sceIntervalLegacyRestore);

procedure TTestEventPreview.ScheduleClockHooksOutsideLocks;
const
  cReadBoundMs = 1000;
var
  lEdit: TScheduleClockEdit;
  lExpected, lActual: TDateTime;
  lReport, lName: string;

  function Exercise(const aEdit: TScheduleClockEdit; const aBlock: Boolean;
    out aWait: TWaitResult; out aCalls: Integer): TDateTime;
  var
    lEvent: IMaxCronEvent;
    lReader: TThread;
    lRead, lReadDone: TEvent;
    lClock: TmaxCronClockHook;
    lWait: TWaitResult;
    lCalls, lSnapshotCount: Integer;
    lRow: TMaxCronPersistedEvent;
    lStore: IMaxCronScheduleStore;
    lEnabled: Boolean;

    procedure ArmClock;
    begin
      case aEdit of
        sceIntervalMono: SetMaxCronMonotonicClockHook(lClock);
        sceIntervalWall: SetMaxCronWallClockHook(lClock);
      else
        SetMaxCronUtcClockHook(lClock);
      end;
    end;

  begin
    Start(UtcUs(2027, 3, 7, 8, 0));
    try
      lRead := TEvent.Create(nil, True, False, '');
      lReadDone := TEvent.Create(nil, True, False, '');
      lReader := nil;
      try
        lCalls := 0;
        lWait := wrError;
        lSnapshotCount := -1;
        lEnabled := False;
        if aBlock then
        begin
          lReader := TThread.CreateAnonymousThread(
            procedure
            begin
              if lRead.WaitFor(cVirtualWatchdogMs) = wrSignaled then
              begin
                if lEvent <> nil then lEnabled := lEvent.Enabled;
                lSnapshotCount := Length(fCron.Snapshot);
                lReadDone.SetEvent;
              end;
            end);
          lReader.FreeOnTerminate := False;
          lReader.Start;
        end;
        lClock :=
          function: Int64
          begin
            Inc(lCalls);
            if aBlock and (lCalls = 1) then
            begin
              lRead.SetEvent;
              lWait := lReadDone.WaitFor(cReadBoundMs);
            end;
            case aEdit of
              sceIntervalMono: Result := fTimer.MonoUs;
              sceIntervalWall: Result := CronDateTimeToInstantUs(Wall(fTimer.UtcUs));
            else
              Result := fTimer.UtcUs;
            end;
          end;
        try
          if aEdit in [sceRestoreMerge, sceRestoreReplace, sceIntervalRestore, sceIntervalLegacyRestore] then
          begin
            lRow := Default(TMaxCronPersistedEvent);
            lRow.Name := 'clock restore';
            lRow.Enabled := True;
            lRow.TimeZoneId := 'UTC';
            lRow.EventPlan := '0 9 * * *';
            if aEdit in [sceIntervalRestore, sceIntervalLegacyRestore] then
            begin
              lRow.EventPlan := '@every 1000ms';
              if aEdit = sceIntervalRestore then
                lRow.CompletedThrough := CronInstantUsToDateTime(fTimer.UtcUs)
              else
                lRow.NextSchedule := Wall(fTimer.UtcUs + cSecondUs);
            end;
            lStore := TPreviewStore.Create;
            lStore.Save([lRow]);
            fCron.ScheduleStore := lStore;
            Assert.AreEqual(1, fCron.RestoreScheduleState(aEdit = sceRestoreReplace,
              procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
              begin
                lEvent := aEvent;
                Assert.AreEqual('clock restore', aState.Name);
                SetMaxCronUtcClockHook(lClock);
              end));
          end else begin
            if aEdit in [sceIntervalUtc, sceIntervalMono, sceIntervalWall, sceFixedDelayCompletion] then
            begin
              if aEdit = sceFixedDelayCompletion then
                lEvent := fCron.AddInterval('clock interval', 1000, ivFixedDelay)
              else
                lEvent := fCron.AddInterval('clock interval', 1000);
            end else
              lEvent := AddEvent('0 9 * * *', 'UTC');
            if not (aEdit in [sceEnable, sceRun, sceIntervalUtc, sceIntervalMono, sceIntervalWall]) then
              lEvent.Run;
            if aEdit = sceResume then Assert.IsTrue(lEvent.Pause);
            if aEdit = sceFixedDelayCompletion then
            begin
              lEvent.InvokeMode := imMainThread;
              lEvent.OnScheduleProc :=
                procedure(aSender: IMaxCronEvent)
                begin
                  Assert.IsTrue(aSender.Enabled);
                  SetMaxCronUtcClockHook(lClock);
                end;
            end else
              ArmClock;
            case aEdit of
              scePlan: lEvent.EventPlan := '0 10 * * *';
              sceEnable: lEvent.Enabled := True;
              sceValidFrom: lEvent.ValidFrom := Wall(fTimer.UtcUs + 2 * cHourUs);
              sceValidTo: lEvent.ValidTo := Wall(fTimer.UtcUs + 2 * cHourUs);
              sceDayMatch: lEvent.DayMatchMode := dmOr;
              sceDefaultDayMatch: fCron.DefaultDayMatchMode := dmOr;
              sceZone: lEvent.TimeZoneId := 'UTC-01:00';
              sceDstSpring: lEvent.DstSpringPolicy := dspRunAtNextValidTime;
              sceDstFall: lEvent.DstFallPolicy := dfpRunTwice;
              sceWeekdays: lEvent.WeekdaysOnly := True;
              sceExcludedDates: lEvent.ExcludedDatesCsv := '2027-03-07';
              sceHoliday: lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('closure', [
                TMaxCronHolidayRule.OneOff(2027, 3, 7, 'Closed')]);
              sceBlackoutStart: lEvent.BlackoutStartTime := EncodeTime(8, 0, 0, 0);
              sceBlackoutEnd: lEvent.BlackoutEndTime := EncodeTime(10, 0, 0, 0);
              sceDialect: lEvent.Dialect := cdStandard;
              sceRun, sceIntervalUtc, sceIntervalMono, sceIntervalWall: lEvent.Run;
              sceFixedDelayCompletion:
                begin
                  fTimer.Start(fCron);
                  fTimer.RunUntil(fTimer.MonoUs + cSecondUs);
                end;
              sceResume: Assert.IsTrue(lEvent.Resume);
            end;
          end;
          aWait := lWait;
          aCalls := lCalls;
          case aEdit of
            scePlan: lEvent.EventPlan := lEvent.EventPlan;
            sceEnable: lEvent.Enabled := lEvent.Enabled;
            sceZone: lEvent.TimeZoneId := lEvent.TimeZoneId;
            sceDialect: lEvent.Dialect := lEvent.Dialect;
          end;
          Assert.AreEqual(aCalls, lCalls, 'equal assignment did not sample');
        finally
          SetMaxCronUtcClockHook(function: Int64 begin Result := fTimer.UtcUs; end);
          SetMaxCronMonotonicClockHook(function: Int64 begin Result := fTimer.MonoUs; end);
          SetMaxCronWallClockHook(function: Int64 begin Result := CronDateTimeToInstantUs(Wall(fTimer.UtcUs)); end);
          lClock := nil;
          if lReader <> nil then
          begin
            lRead.SetEvent;
            lReader.WaitFor;
          end;
        end;
        if aBlock then
        begin
          Assert.IsTrue(lSnapshotCount >= 0, 'reader finished');
          if aWait = wrSignaled then
            Assert.IsTrue(lEnabled = not (aEdit in [sceEnable, sceRun, sceRestoreMerge,
              sceRestoreReplace, sceIntervalUtc, sceIntervalMono, sceIntervalWall, sceIntervalRestore,
              sceIntervalLegacyRestore]),
              'reader observed the state before mutation');
        end;
        Result := lEvent.NextSchedule;
        Assert.IsTrue(Result > 0, 'operation produced a schedule');
      finally
        if (aEdit = sceFixedDelayCompletion) and (lEvent <> nil) then lEvent.OnScheduleProc := nil;
        lEvent := nil;
        lReader.Free;
        lReadDone.Free;
        lRead.Free;
      end;
    finally
      Finish(nil);
    end;
  end;

var
  lWait: TWaitResult;
  lCalls: Integer;
begin
  lReport := '';
  for lEdit := Low(TScheduleClockEdit) to High(TScheduleClockEdit) do
  begin
    lName := string(GetEnumName(TypeInfo(TScheduleClockEdit), Ord(lEdit)));
    try
      lExpected := Exercise(lEdit, False, lWait, lCalls);
      Assert.IsTrue(lCalls > 0, 'reference reached its clock');
      lActual := Exercise(lEdit, True, lWait, lCalls);
      if lEdit <> sceFixedDelayCompletion then Assert.AreEqual(1, lCalls, 'one clock read')
      else Assert.IsTrue(lCalls > 0, 'completion reached the clock');
      Assert.AreEqual<TDateTime>(lExpected, lActual, 'schedule agrees with the unblocked reference');
      Assert.IsTrue(lWait = wrSignaled, 'reader timed out while the hook was blocked');
      System.Writeln('SCHEDULE_CLOCK PASS ', lName, ' calls=', lCalls);
    except
      on E: Exception do
      begin
        System.Writeln('SCHEDULE_CLOCK FAIL ', lName, ' ', E.Message);
        lReport := lReport + lName + ' ' + E.Message + sLineBreak;
      end;
    end;
  end;
  Assert.AreEqual('', lReport);
end;

type
  TPublicClockRoute = (pcrUpcoming, pcrBetween, pcrIntervalUpcoming, pcrIntervalBetween,
    pcrRunNow, pcrPause, pcrNextSchedule);
  TPublicClockInterference = (pciNone, pciDisable, pciDelete, pciPause, pciEdit);
  TPublicClockSample = reference to function(const aClock: Char; const aValue: Int64): Int64;

procedure TTestEventPreview.PublicClockConsumersOutsideLocks;
const
  cExpected: array[TPublicClockRoute] of string = ('U', 'U', 'UM', 'UM', 'WU', 'M', 'WM');
var
  lRoute: TPublicClockRoute;
  lEdit: TPublicClockInterference;
  lSample: Integer;
  lReport, lName: string;

  function Exercise(const aRoute: TPublicClockRoute; const aBlockAt: Integer;
    const aEdit: TPublicClockInterference; const aShort: Boolean): string;
  var
    lEvent: IMaxCronEvent;
    lRuns: TMaxCronPreviewRuns;
    lThread: TThread;
    lEntered, lObserved: TEvent;
    lCaller: TThreadID;
    lInterfere: TThreadProcedure;
    lTrace, lExpectedTrace: string;
    lEpoch, lResult, lCallbackUs: Int64;
    lInWindow: Boolean;
    i: Integer;

    lSampleClock: TPublicClockSample;

  begin
    lEpoch := UtcUs(2027, 3, 7, 8, 0);
    Start(lEpoch);
    lThread := nil;
    lEntered := nil;
    lObserved := nil;
    lTrace := '';
    lResult := 0;
    lCallbackUs := 0;
    lInWindow := False;
    lCaller := TThread.CurrentThread.ThreadID;
    lInterfere :=
      procedure
      begin
        case aEdit of
          pciDisable: lEvent.Enabled := False;
          pciDelete: Assert.IsTrue(fCron.Delete(lEvent));
          pciPause: Assert.IsTrue(lEvent.Pause);
          pciEdit:
            if aRoute in [pcrUpcoming, pcrBetween] then
              lEvent.EventPlan := '0 10 * * *'
            else
              lEvent.EventPlan := '@every 3000ms';
        end;
      end;
    lSampleClock :=
      function(const aClock: Char; const aValue: Int64): Int64
      begin
        Result := aValue;
        if TThread.CurrentThread.ThreadID <> lCaller then Exit;
        lTrace := lTrace + aClock;
        if Length(lTrace) = aBlockAt then
        begin
          lEntered.SetEvent;
          lInWindow := lObserved.WaitFor(1000) = wrSignaled;
        end;
      end;
    try
      if aRoute in [pcrIntervalUpcoming, pcrIntervalBetween, pcrPause, pcrNextSchedule] then
        lEvent := fCron.AddInterval('interval clock', 1000)
      else
        lEvent := AddEvent('0 9 * * *', 'UTC');
      lEvent.InvokeMode := imMainThread;
      if aRoute = pcrRunNow then
      begin
        SetMaxCronAdmissionHook(nil);
        lEvent.OnScheduleEvent := nil;
        lEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lRun: TMaxCronRunInfo;
          begin
            Assert.IsTrue(TryGetCurrentCronRun(lRun));
            Inc(fCount);
            lCallbackUs := lRun.ScheduledUtcUs;
          end;
      end;
      lEvent.Tag := 123;
      if not aShort then lEvent.Run;
      if aBlockAt = 0 then lInterfere()
      else begin
        lEntered := TEvent.Create(nil, True, False, '');
        lObserved := TEvent.Create(nil, True, False, '');
        lThread := TThread.CreateAnonymousThread(
          procedure
          begin
            if lEntered.WaitFor(cVirtualWatchdogMs) <> wrSignaled then Exit;
            Assert.AreEqual(123, lEvent.Tag);
            Assert.AreEqual(1, Integer(Length(fCron.Snapshot)));
            lInterfere();
            lObserved.SetEvent;
          end);
        lThread.FreeOnTerminate := False;
        lThread.Start;
      end;
      SetMaxCronUtcClockHook(function: Int64 begin Result := lSampleClock('U', lEpoch); end);
      SetMaxCronWallClockHook(function: Int64 begin Result := lSampleClock('W', CronDateTimeToInstantUs(Wall(lEpoch))); end);
      SetMaxCronMonotonicClockHook(function: Int64 begin Result := lSampleClock('M', fTimer.MonoUs); end);
      case aRoute of
        pcrUpcoming, pcrIntervalUpcoming: lRuns := lEvent.GetUpcomingRuns(2);
        pcrBetween, pcrIntervalBetween:
          lRuns := lEvent.GetRunsBetween(CronInstantUsToDateTime(lEpoch),
            CronInstantUsToDateTime(lEpoch + 3 * cHourUs), 2);
        pcrRunNow: lResult := Ord(lEvent.RunNow);
        pcrPause: lResult := Ord(lEvent.Pause);
        pcrNextSchedule: lResult := CronDateTimeToInstantUs(lEvent.NextSchedule);
      end;
      if aRoute = pcrRunNow then
      begin
        while CheckSynchronize(0) do
          ;
        Assert.AreEqual(Int64(fCount), lResult, 'One callback per admitted request');
        if lResult <> 0 then Assert.AreEqual(lEpoch, lCallbackUs, 'RunNow uses the sampled UTC instant');
      end;
      if lThread <> nil then
      begin
        Assert.IsTrue(Pos(Copy(cExpected[aRoute], aBlockAt, 1), lTrace) > 0,
          'Requested clock was never reached');
        Assert.IsTrue(lInWindow, 'Tag, Snapshot and the edit must complete inside the clock hook');
        Assert.IsTrue(lThread.FatalException = nil, 'Reader must complete successfully');
      end;
      lExpectedTrace := cExpected[aRoute];
      if aShort or ((aRoute = pcrRunNow) and (aEdit in [pciDisable, pciDelete])) or
        ((aRoute = pcrNextSchedule) and (aEdit = pciPause)) then
        lExpectedTrace := '';
      if aBlockAt <> 0 then
        if aEdit <> pciNone then lExpectedTrace := Copy(cExpected[aRoute], 1, aBlockAt) +
          Copy(cExpected[aRoute], aBlockAt + 1, MaxInt) + lExpectedTrace;
      if (aRoute = pcrRunNow) and (aBlockAt = 1) and (aEdit <> pciNone) then lExpectedTrace := 'W';
      Assert.AreEqual(lExpectedTrace, lTrace, 'Ordered clock reads');
      Result := Format('%d %d %d %d', [lResult, Ord(lEvent.Paused), fCount, lCallbackUs]);
      if aRoute = pcrPause then
      begin
        if not aShort then Assert.IsTrue(lEvent.Resume, 'Pause keeps a resumable interval');
        Result := Result + ' ' + IntToStr(CronDateTimeToInstantUs(lEvent.NextSchedule));
      end;
      for i := 0 to High(lRuns) do
        Result := Result + Format(' %d %d', [lRuns[i].UtcUs, CronDateTimeToInstantUs(lRuns[i].LocalTime)]);
    finally
      if lThread <> nil then
      begin
        lEntered.SetEvent;
        lThread.Free;
      end;
      lEvent := nil;
      lInterfere := nil;
      lSampleClock := nil;
      lObserved.Free;
      lEntered.Free;
      Finish(nil);
    end;
  end;

  procedure Check(const aRoute: TPublicClockRoute; const aSample: Integer;
    const aEdit: TPublicClockInterference; const aShort: Boolean = False);
  var
    lExpected, lActual: string;
  begin
    lName := Format('%s sample=%d edit=%d short=%d',
      [string(GetEnumName(TypeInfo(TPublicClockRoute), Ord(aRoute))), aSample, Ord(aEdit), Ord(aShort)]);
    try
      lExpected := Exercise(aRoute, 0, aEdit, aShort);
      lActual := Exercise(aRoute, aSample, aEdit, aShort);
      Assert.AreEqual(lExpected, lActual, 'Result after interleaving agrees with edit before call');
      System.Writeln('PUBLIC_CLOCK PASS ', lName, ' result=', lActual);
    except
      on E: Exception do
      begin
        System.Writeln('PUBLIC_CLOCK FAIL ', lName, ' ', E.Message);
        lReport := lReport + lName + ' ' + E.Message + sLineBreak;
      end;
    end;
  end;

begin
  lReport := '';
  for lRoute := Low(TPublicClockRoute) to High(TPublicClockRoute) do
  begin
    Check(lRoute, 0, pciNone, True);
    for lSample := 1 to Length(cExpected[lRoute]) do Check(lRoute, lSample, pciNone);
  end;
  for lEdit := pciDisable to pciDelete do
    for lSample := 1 to Length(cExpected[pcrRunNow]) do Check(pcrRunNow, lSample, lEdit);
  for lSample := 1 to Length(cExpected[pcrNextSchedule]) do
  begin
    Check(pcrNextSchedule, lSample, pciPause);
    Check(pcrNextSchedule, lSample, pciEdit);
  end;
  Check(pcrPause, 1, pciEdit);
  Check(pcrUpcoming, 1, pciEdit);
  Check(pcrBetween, 1, pciEdit);
  Check(pcrIntervalUpcoming, 2, pciEdit);
  Check(pcrIntervalBetween, 2, pciEdit);
  Assert.AreEqual('', lReport);
end;

type

  TClockOperation = (coPlan, coInvalidPlan, coEnable, coValidFrom, coValidTo, coDayMatch, coZone,
    coDstSpring, coDstFall, coWeekdays, coExcludedDates, coHoliday, coBlackoutStart, coBlackoutEnd,
    coDialect, coExceptPlan, coDefaultDayMatch, coRun, coResume, coMerge, coReplace,
    coMergeSaved, coReplaceSaved, coIntervalCheckpoint, coFixedDelayCompletion);
  TClockInterference = (ciTick, ciDelete, ciEdit, ciPause, ciDisable, ciNone);
  TClockOrder = (cordBefore, cordAfter, cordDuring);
  TClockCase = (ccInterference, ccClockless, ccDetached, ccInapplicable, ccNoAction);

  TClockInterleaving = class
  private
    fCron: TmaxCron;
    fEvent: IMaxCronEvent;
    fCalendar: IMaxCronHolidayCalendar;
    fOperation: TClockOperation;
    fAction: TClockInterference;
    fOrder: TClockOrder;
    fCase: TClockCase;
    fActionEffect, fWindowVerified: Boolean;
    fObservedCount: Integer;
    fInterval, fRejectRead, fWindow, fEntered, fActionDone: Boolean;
    fReads, fRestored: Integer;
    fSampleReady, fReleaseSample: TEvent;
    fWaiting: Boolean;
    fNowUs: Int64;
    fFires: array[0..4] of Integer;
    fError, fActionError: string;
    procedure Observe(aSender: IMaxCronEvent);
    procedure BindRestore(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent);
    procedure Interfere;
    procedure Operate;
    procedure RunOperation;
    procedure RunInterleaved;
    function SampleUtc: Int64;
    function State: string;
  public
    constructor Create(const aOp: TClockOperation; const aAction: TClockInterference;
      const aOrder: TClockOrder; const aCase: TClockCase; const aInterval, aRejectRead, aQuiet: Boolean);
    destructor Destroy; override;
    function Execute(out aReads: Integer; out aWindowVerified: Boolean): string;
  end;

function ClockCaseFor(const aOp: TClockOperation; const aAction: TClockInterference;
  const aInterval: Boolean): TClockCase;
begin
  if (aOp = coInvalidPlan) or (not aInterval and (aOp in [coMergeSaved, coReplaceSaved])) or
    (aInterval and (aOp in [coDayMatch..coDefaultDayMatch])) then Exit(ccClockless);
  if aAction = ciNone then Exit(ccNoAction);
  if (aOp in [coReplace, coReplaceSaved]) and (aAction <> ciEdit) then Exit(ccDetached);
  if ((aOp in [coEnable, coMergeSaved, coIntervalCheckpoint]) and (aAction in [ciTick, ciPause, ciDisable])) or
    ((aOp = coResume) and (aAction in [ciTick, ciPause])) or
    ((aOp = coFixedDelayCompletion) and (aAction = ciTick)) then Exit(ccInapplicable);
  Result := ccInterference;
end;

function ClockMatrixStartUs: Int64;
begin
  Result := UtcUs(2027, 3, 7, 8, 0) + 59 * cSecondUs;
end;

constructor TClockInterleaving.Create(const aOp: TClockOperation; const aAction: TClockInterference;
  const aOrder: TClockOrder; const aCase: TClockCase; const aInterval, aRejectRead, aQuiet: Boolean);
var
  lPlan: string;
begin
  inherited Create;
  fOperation := aOp;
  fAction := aAction;
  fOrder := aOrder;
  fCase := aCase;
  fInterval := aInterval;
  fRejectRead := aRejectRead;
  fNowUs := ClockMatrixStartUs;
  fCron := TmaxCron.Create(ctPortable);
  SetMaxCronUtcClockHook(SampleUtc);
  SetMaxCronMonotonicClockHook(
    function: Int64
    begin
      Result := cVirtualStartMonoUs + fNowUs - ClockMatrixStartUs;
    end);
  SetMaxCronWallClockHook(
    function: Int64
    begin
      Result := CronDateTimeToInstantUs(Wall(fNowUs));
    end);
  fCalendar := TMaxCronHolidays.FromRules('matrix', [TMaxCronHolidayRule.OneOff(2027, 3, 8, 'Closed')]);
  if aOp in [coMerge, coReplace, coMergeSaved, coReplaceSaved, coIntervalCheckpoint] then Exit;

  if aInterval then
  begin
    lPlan := '@every 1000ms';
    if aOp = coFixedDelayCompletion then
      fEvent := fCron.AddInterval('matrix', 1000, ivFixedDelay)
    else
      fEvent := fCron.AddInterval('matrix', 1000);
  end else begin
    lPlan := cEachSecond;
    if aOp in [coDialect, coPlan] then lPlan := '* * * * *';
    fEvent := fCron.Add('matrix');
    fEvent.EventPlan := lPlan;
  end;
  fEvent.TimeZoneId := 'UTC';
  fEvent.InvokeMode := imMainThread;
  fEvent.OnScheduleEvent := Observe;
  fEvent.MisfirePolicy := mpCatchUpAll;
  if (aOp <> coEnable) and not aQuiet then fEvent.Run;
  if aOp = coResume then
    fEvent.Pause;
  if not aQuiet then Exit;

  case aOp of
    coPlan: if aInterval then fEvent.EventPlan := '@every 2000ms' else fEvent.EventPlan := '*/2 * * * * * *';
    coEnable: fEvent.Run;
    coZone: fEvent.TimeZoneId := 'UTC+01:00';
    coDialect: fEvent.Dialect := cdStandard;
    coExceptPlan: if not fInterval then fEvent.ExceptPlan := '0 12 * * *';
  end;
end;

destructor TClockInterleaving.Destroy;
begin
  SetMaxCronUtcClockHook(nil);
  SetMaxCronMonotonicClockHook(nil);
  SetMaxCronWallClockHook(nil);
  if fEvent <> nil then fEvent.OnScheduleEvent := nil;
  fEvent := nil;
  fCron.Free;
  inherited;
end;

procedure TClockInterleaving.Observe(aSender: IMaxCronEvent);
var
  lInfo: TMaxCronRunInfo;
  lOffset: Int64;
begin
  if not TryGetCurrentCronRun(lInfo) then raise Exception.Create('missing run info');
  Inc(fObservedCount);
  lOffset := lInfo.ScheduledUtcUs - ClockMatrixStartUs;
  if (lOffset >= 0) and (lOffset mod cSecondUs = 0) and (lOffset div cSecondUs < High(fFires)) then
    Inc(fFires[lOffset div cSecondUs])
  else
    Inc(fFires[High(fFires)]);
  if (fOperation = coFixedDelayCompletion) and not fActionDone then
  begin
    if fOrder = cordBefore then Interfere
    else fWindow := True;
  end;
end;

procedure TClockInterleaving.BindRestore(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent);
begin
  Assert.AreEqual('matrix', aState.Name);
  fEvent := aEvent;
  fEvent.OnScheduleEvent := Observe;
  if (fOperation = coMerge) and (fAction <> ciNone) then fEvent.Run;
  if fOrder = cordBefore then Interfere;
  fWindow := True;
end;

procedure TClockInterleaving.Interfere;
var
  lFires: Integer;
  lWasEnabled: Boolean;
  lOldFrom: TDateTime;
  lOldDialect: TmaxCronDialect;
begin
  fActionDone := True;
  case fAction of
    ciTick:
      begin
        // A paused or disabled event has no slot to fire. Still deliver a
        // tick, keeping virtual time unchanged for that control case.
        if (fOperation <> coFixedDelayCompletion) and (fEvent <> nil) and fEvent.Enabled and not fEvent.Paused and
          (fEvent.NextSchedule > 0) then
          Inc(fNowUs, cSecondUs);
        lFires := fObservedCount;
        fCron.TickAtUtcUs(fNowUs);
        fActionEffect := fObservedCount > lFires;
      end;
    ciDelete: fActionEffect := fCron.Delete(fEvent);
    ciEdit:
      try
        if (fOperation = coPlan) and not fInterval then
        begin
          lOldDialect := fEvent.Dialect;
          fEvent.Dialect := cdStandard;
          fActionEffect := (lOldDialect <> cdStandard) and (fEvent.Dialect = cdStandard);
        end else begin
          lOldFrom := fEvent.ValidFrom;
          fEvent.ValidFrom := Wall(ClockMatrixStartUs + 2 * cSecondUs);
          fActionEffect := lOldFrom <> fEvent.ValidFrom;
        end;
      except
        on E: Exception do fActionError := string(E.ClassName) + ': ' + E.Message;
      end;
    ciPause: fActionEffect := fEvent.Pause and fEvent.Paused;
    ciDisable:
      begin
        lWasEnabled := fEvent.Enabled;
        fEvent.Enabled := False;
        fActionEffect := lWasEnabled and not fEvent.Enabled;
      end;
    ciNone: fActionEffect := False;
  end;
end;

function TClockInterleaving.SampleUtc: Int64;
begin
  Result := fNowUs;
  if not fWindow or fEntered then Exit;
  Inc(fReads);
  if fRejectRead then raise Exception.Create('clock sentinel');
  if (fOrder = cordDuring) and not fActionDone then
  begin
    // Keep the captured time while the intervening action uses the live clock.
    fEntered := True;
    try
      if fSampleReady <> nil then
      begin
        fWaiting := True;
        fSampleReady.SetEvent;
        if fReleaseSample.WaitFor(cVirtualWatchdogMs) <> wrSignaled then
          raise Exception.Create('clock matrix sample release timed out');
      end else
        // Fixed-delay completion is driven by the main-thread callback.
        Interfere;
      // This witness must be observed before the sampled instant is returned.
      Assert.IsTrue(fActionDone, 'competing action completed before the clock returned');
      if fCase = ccDetached then
        Assert.AreEqual<Integer>(0, Length(fCron.Snapshot), 'replace event remains detached during sampling');
      Assert.IsTrue(fActionEffect = (fCase = ccInterference), 'competing action matched its expected effect');
      fWindowVerified := True;
    finally
      fEntered := False;
    end;
  end;
end;

procedure TClockInterleaving.Operate;
var
  lRow: TMaxCronPersistedEvent;
  lStore: IMaxCronScheduleStore;
begin
  if fOperation in [coMerge, coReplace, coMergeSaved, coReplaceSaved, coIntervalCheckpoint] then
  begin
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'matrix';
    lRow.EventPlan := cEachSecond;
    lRow.Dialect := cdMaxCron;
    if fInterval then lRow.EventPlan := '@every 1000ms';
    lRow.TimeZoneId := 'UTC';
    lRow.InvokeMode := imMainThread;
    lRow.MisfirePolicy := mpCatchUpAll;
    lRow.Enabled := True;
    if fOperation in [coMergeSaved, coReplaceSaved] then
      lRow.NextSchedule := Wall(fNowUs + 2 * cSecondUs);
    if fOperation = coIntervalCheckpoint then lRow.CompletedThrough := CronInstantUsToDateTime(fNowUs);
    lStore := TPreviewStore.Create;
    lStore.Save([lRow]);
    fCron.ScheduleStore := lStore;
    fRestored := fCron.RestoreScheduleState(fOperation in [coReplace, coReplaceSaved],
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        BindRestore(aEvent, aState);
      end);
    Exit;
  end;

  if (fOrder = cordBefore) and (fOperation <> coFixedDelayCompletion) then Interfere;
  fWindow := fOperation <> coFixedDelayCompletion;
  case fOperation of
    coPlan: if fInterval then fEvent.EventPlan := '@every 2000ms' else fEvent.EventPlan := '*/2 * * * * * *';
    coInvalidPlan: fEvent.EventPlan := 'invalid plan';
    coEnable: fEvent.Enabled := True;
    coValidFrom: fEvent.ValidFrom := Wall(ClockMatrixStartUs + 3 * cSecondUs);
    coValidTo: fEvent.ValidTo := Wall(ClockMatrixStartUs + 3 * cSecondUs);
    coDayMatch: fEvent.DayMatchMode := dmOr;
    coZone: fEvent.TimeZoneId := 'UTC+01:00';
    coDstSpring: fEvent.DstSpringPolicy := dspRunAtNextValidTime;
    coDstFall: fEvent.DstFallPolicy := dfpRunTwice;
    coWeekdays: fEvent.WeekdaysOnly := True;
    coExcludedDates: fEvent.ExcludedDatesCsv := '2027-03-08';
    coHoliday: fEvent.HolidayCalendar := fCalendar;
    coBlackoutStart: fEvent.BlackoutStartTime := EncodeTime(12, 0, 0, 0);
    coBlackoutEnd: fEvent.BlackoutEndTime := EncodeTime(13, 0, 0, 0);
    coDialect: fEvent.Dialect := cdStandard;
    coExceptPlan: if not fInterval then fEvent.ExceptPlan := '0 12 * * *' else fEvent.ExceptPlan := 'x';
    coDefaultDayMatch: fCron.DefaultDayMatchMode := dmOr;
    coRun: fEvent.Run;
    coResume: fEvent.Resume;
    coFixedDelayCompletion:
      begin
        Inc(fNowUs, cSecondUs);
        fCron.TickAtUtcUs(fNowUs);
      end;
  else
    raise Exception.Create('unknown matrix operation');
  end;
end;

function TClockInterleaving.State: string;
var
  i: Integer;
begin
  if fEvent = nil then Exit('binder failed: ' + fError);
  Result := Format('%d,%s,%s,%d,%d;%s;%s', [CronDateTimeToInstantUs(fEvent.NextSchedule),
    BoolToStr(fEvent.Enabled, True), BoolToStr(fEvent.Paused, True), Integer(Length(fCron.Snapshot)),
    fRestored, fError, fActionError]);
  for i := Low(fFires) to High(fFires) do Result := Result + ',' + IntToStr(fFires[i]);
end;

procedure TClockInterleaving.RunOperation;
begin
  try
    Operate;
  except
    on E: Exception do fError := string(E.ClassName) + ': ' + E.Message;
  end;
end;

procedure TClockInterleaving.RunInterleaved;
var
  lWorker: TThread;
begin
  fSampleReady := TEvent.Create(nil, True, False, '');
  try
    fReleaseSample := TEvent.Create(nil, True, False, '');
    try
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            RunOperation;
          finally
            fSampleReady.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      try
        lWorker.Start;
        try
          Assert.IsTrue(fSampleReady.WaitFor(cVirtualWatchdogMs) = wrSignaled, 'operation reached the sample or returned');
          if fWaiting then Interfere;
        finally
          fReleaseSample.SetEvent;
          lWorker.WaitFor;
        end;
        Assert.IsTrue(lWorker.FatalException = nil, 'interleaved operation worker finished');
      finally
        lWorker.Free;
      end;
    finally
      FreeAndNil(fReleaseSample);
    end;
  finally
    FreeAndNil(fSampleReady);
  end;
end;

function TClockInterleaving.Execute(out aReads: Integer; out aWindowVerified: Boolean): string;
begin
  if (fOrder = cordDuring) and not fRejectRead and (fOperation <> coFixedDelayCompletion) then
    RunInterleaved
  else
    RunOperation;
  fWindow := False;
  if not fActionDone then Interfere;
  aReads := fReads;
  aWindowVerified := fWindowVerified;
  Result := State;
  Inc(fNowUs, cSecondUs);
  fCron.TickAtUtcUs(fNowUs);
  Result := Result + ' / ' + State;
end;

procedure TTestEventPreview.GeneratedScheduleClockInterleavings;
var
  lOp: TClockOperation;
  lAction: TClockInterference;
  lInterval: Boolean;
  lCase: TClockCase;
  lInterferenceCount: Integer;
  lClassCounts: array[TClockCase] of Integer;
  lCases, lFailures, lReads, lUnused: Integer;
  lWindowVerified, lUnusedWindow: Boolean;
  lActual, lBefore, lAfter, lLabel, lFirst, lEntry: string;

  function Execute(const aOrder: TClockOrder; const aRejectRead, aQuiet: Boolean;
    out aReads: Integer; out aWindowVerified: Boolean): string;
  var
    lProbe: TClockInterleaving;
  begin
    lProbe := TClockInterleaving.Create(lOp, lAction, aOrder, lCase, lInterval, aRejectRead, aQuiet);
    try
      Result := lProbe.Execute(aReads, aWindowVerified);
    finally
      lProbe.Free;
    end;
  end;

  procedure CheckCase(const aPassed: Boolean);
  begin
    Inc(lCases);
    if aPassed then Exit;
    Inc(lFailures);
    if lFirst = '' then lFirst := lLabel;
    System.Writeln('CLOCK_MATRIX FAIL ', lLabel, ' reads=', lReads, ' verified=', lWindowVerified, ' actual=', lActual,
      ' before=', lBefore, ' after=', lAfter);
  end;

begin
  lCases := 0;
  lFailures := 0;
  for lCase := Low(TClockCase) to High(TClockCase) do lClassCounts[lCase] := 0;
  for lInterval := False to True do
    for lOp := Low(TClockOperation) to High(TClockOperation) do
    begin
      if not lInterval and (lOp in [coIntervalCheckpoint, coFixedDelayCompletion]) then Continue;
      lEntry := string(GetEnumName(TypeInfo(TClockOperation), Ord(lOp))) + '/' + BoolToStr(lInterval, True);
      lInterferenceCount := 0;
      for lAction := Low(TClockInterference) to High(TClockInterference) do
      begin
        lCase := ClockCaseFor(lOp, lAction, lInterval);
        Inc(lClassCounts[lCase]);
        lLabel := lEntry + '/' + string(GetEnumName(TypeInfo(TClockInterference), Ord(lAction))) +
          '/' + string(GetEnumName(TypeInfo(TClockCase), Ord(lCase)));
        lBefore := Execute(cordBefore, False, False, lUnused, lUnusedWindow);
        lAfter := Execute(cordAfter, False, False, lUnused, lUnusedWindow);
        lActual := Execute(cordDuring, False, False, lReads, lWindowVerified);
        if lCase = ccClockless then
          // The action is delivered after the operation returns when there is no sample.
          CheckCase((lReads = 0) and not lWindowVerified and (lActual = lAfter))
        else begin
          // The sample is taken before publication. Tick, Delete, edit,
          // Pause and disable therefore take effect before the operation.
          // An inapplicable or detached action must have no effect in this
          // window even if the same action after publication would succeed.
          if (lCase = ccInterference) and lWindowVerified then Inc(lInterferenceCount);
          CheckCase((lReads > 0) and lWindowVerified and (lActual = lBefore) and
            (not ((lAction = ciDelete) and (lOp in [coEnable, coRun])) or
              (Pos(',False,False,0,', lActual) > 0)));
        end;
      end;
      System.Writeln('CLOCK_MATRIX INTERFERENCE ', lEntry, ' rows=', lInterferenceCount);
      if (lOp in [coRun, coMerge, coReplace, coIntervalCheckpoint, coFixedDelayCompletion]) or
        (lInterval and (lOp in [coMergeSaved, coReplaceSaved])) then Continue;
      lAction := ciNone;
      lLabel := string(GetEnumName(TypeInfo(TClockOperation), Ord(lOp))) + '/raising/' + BoolToStr(lInterval, True);
      lCase := ccClockless;
      Inc(lClassCounts[lCase]);
      lBefore := Execute(cordBefore, False, True, lUnused, lUnusedWindow);
      lAfter := lBefore;
      lActual := Execute(cordDuring, True, True, lReads, lWindowVerified);
      CheckCase((lReads = 0) and not lWindowVerified and (lActual = lBefore));
    end;
  for lCase := Low(TClockCase) to High(TClockCase) do
    System.Writeln('CLOCK_MATRIX CLASS ', string(GetEnumName(TypeInfo(TClockCase), Ord(lCase))),
      ' rows=', lClassCounts[lCase]);
  System.Writeln('CLOCK_MATRIX cases=', lCases, ' mismatches=', lFailures);
  Assert.AreEqual(0, lFailures, lFirst);
end;

procedure TTestEventPreview.SetterResamplesClockAfterInterveningEdit;
var
  lEvent: IMaxCronEvent;
  lCalls: Integer;
  lStartUs: Int64;
begin
  lStartUs := UtcUs(2027, 3, 7, 8, 0);
  Start(lStartUs);
  try
    lEvent := AddEvent('0 9 * * *', 'UTC');
    lEvent.Run;
    lCalls := 0;
    SetMaxCronUtcClockHook(
      function: Int64
      begin
        Inc(lCalls);
        Result := fTimer.UtcUs;
        if lCalls = 1 then
        begin
          fTimer.JumpWall(3 * cDayUs);
          lEvent.DayMatchMode := dmOr;
        end;
      end);
    try
      lEvent.WeekdaysOnly := True;
    finally
      SetMaxCronUtcClockHook(nil);
    end;
    Assert.AreEqual(3, lCalls, 'first sample, intervening setter sample, fresh sample');
    Assert.AreEqual<TDateTime>(Wall(lStartUs + 3 * cDayUs + cHourUs), lEvent.NextSchedule);
    Assert.IsTrue(lEvent.WeekdaysOnly);
    Assert.IsTrue(lEvent.DayMatchMode = dmOr);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.RestoreClockRechecksDeletion;
var
  lEvent: IMaxCronEvent;
  lRow: TMaxCronPersistedEvent;
  lStore: IMaxCronScheduleStore;
  lClockCalls: Integer;
begin
  Start(UtcUs(2027, 3, 7, 8, 0));
  try
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'clock deletion';
    lRow.Enabled := True;
    lRow.EventPlan := '0 9 * * *';
    lStore := TPreviewStore.Create;
    lStore.Save([lRow]);
    fCron.ScheduleStore := lStore;
    lClockCalls := 0;
    try
      Assert.AreEqual(0, fCron.RestoreScheduleState(False,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          lEvent := aEvent;
          Assert.AreEqual('clock deletion', aState.Name);
          SetMaxCronUtcClockHook(
            function: Int64
            begin
              Inc(lClockCalls);
              fCron.Delete(lEvent);
              Result := fTimer.UtcUs;
            end);
        end));
    finally
      SetMaxCronUtcClockHook(nil);
    end;
    Assert.AreEqual(1, lClockCalls);
    Assert.AreEqual<Integer>(0, Length(fCron.Snapshot));
    Assert.IsFalse(lEvent.Enabled);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ExceptPlan_ClockHookOutsideEventLock;
var
  lEvent: IMaxCronEvent;
  lRead, lReadDone: TEvent;
  lReader: TThread;
  lCalls: Integer;
  lWait: TWaitResult;
  lText: string;
begin
  Start(UtcUs(2027, 3, 1, 0, 0));
  try
    lEvent := AddEvent('0 9 * * *', 'UTC');
    lEvent.Run;
    lRead := TEvent.Create(nil, True, False, '');
    lReadDone := TEvent.Create(nil, True, False, '');
    lReader := TThread.CreateAnonymousThread(
      procedure
      begin
        if lRead.WaitFor(cVirtualWatchdogMs) = wrSignaled then
        begin
          lText := lEvent.ExceptPlan;
          lReadDone.SetEvent;
        end;
      end);
    lReader.FreeOnTerminate := False;
    try
      lReader.Start;
      lCalls := 0;
      lWait := wrError;
      try
        SetMaxCronUtcClockHook(
          function: Int64
          begin
            Inc(lCalls);
            lRead.SetEvent;
            lWait := lReadDone.WaitFor(1500);
            Result := fTimer.UtcUs;
          end);
        lEvent.ExceptPlan := '0 9 1 * *';
      finally
        SetMaxCronUtcClockHook(nil);
        lRead.SetEvent;
        lReader.WaitFor;
      end;
      Assert.AreEqual(1, lCalls);
      Assert.IsTrue(lWait = wrSignaled, 'the clock hook must not hold the event lock');
      Assert.AreEqual('', lText, 'the reader observed the plan before the edit');
      AssertInstants(lEvent.GetUpcomingRuns(1), [UtcUs(2027, 3, 2, 9, 0)], 'the new plan was applied');
    finally
      lReader.Free;
      lReadDone.Free;
      lRead.Free;
    end;
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ConcurrentEditKeepsOnePlan;
const
  cPlanA = '* * * * * * 0-29';
  cPlanB = '* * * * * * 30-59';
var
  lEvent: IMaxCronEvent;
  lEditor: TThread;
  lEdit, lEdited: TEvent;
  lRuns: TMaxCronPreviewRuns;
  lRun: TMaxCronPreviewRun;
  lEditRequested, lFirstHalf, lSecondHalf: Boolean;
begin
  Start(UtcUs(2027, 1, 1, 12, 0));
  try
    lEvent := AddEvent(cPlanA, 'UTC');
    lEvent.Run;
    lEdit := TEvent.Create(nil, True, False, '');
    try
      lEdited := TEvent.Create(nil, True, False, '');
      try
        lEditRequested := False;
        lEditor := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              if lEdit.WaitFor(cVirtualWatchdogMs) <> wrSignaled then
                raise Exception.Create('preview never reached the step boundary');
              lEvent.EventPlan := cPlanB;
            finally
              lEdited.SetEvent;
            end;
          end);
        lEditor.FreeOnTerminate := False;
        try
          fTimer.SetScenarioAdmissionHook(
            procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
            begin
              if (aPoint <> cCronPreviewStepForTests) or lEditRequested then Exit;
              lEditRequested := True;
              lEdit.SetEvent;
              Assert.IsTrue(lEdited.WaitFor(cVirtualWatchdogMs) = wrSignaled, 'editor completed between steps');
            end);
          lEditor.Start;
          try
            lRuns := lEvent.GetUpcomingRuns(cCronQueryDefaultLimit);
          finally
            fTimer.SetScenarioAdmissionHook(nil);
            lEdit.SetEvent;
            lEditor.WaitFor;
          end;
          if lEditor.FatalException <> nil then
            raise Exception.Create(Exception(lEditor.FatalException).Message);
          Assert.IsTrue(lEditRequested, 'edit ran during the preview');
          Assert.IsTrue(Length(lRuns) > 0, 'preview returned a coherent nonempty prefix');
          lFirstHalf := False;
          lSecondHalf := False;
          for lRun in lRuns do
            if (lRun.UtcUs div cSecondUs) mod 60 < 30 then lFirstHalf := True
            else lSecondHalf := True;
          Assert.IsFalse(lFirstHalf and lSecondHalf, 'one result cannot contain both plans');
          AssertInstants(lEvent.GetUpcomingRuns(1), [fTimer.UtcUs + 30 * cSecondUs],
            'subsequent query sees the new plan');
        finally
          lEditor.Free;
        end;
      finally
        lEdited.Free;
      end;
    finally
      lEdit.Free;
    end;
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.FixedRateOverdueWindow;
var
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
  lBaseUs, lNowUs: Int64;
  lError: TObject;
  i: Integer;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  lError := nil;
  try
    try
      lEvent := AddEvent('@every 1s limit 4', 'LOCAL');
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.Run;
      fTimer.Start(fCron);
      fTimer.Advance(4 * cSecondUs + 250 * cCronUsPerMs);
      lNowUs := fTimer.UtcUs;
      lRuns := lEvent.GetUpcomingRuns(4);
      AssertInstants(lRuns, [lBaseUs + cSecondUs, lBaseUs + 2 * cSecondUs,
        lBaseUs + 3 * cSecondUs, lBaseUs + 4 * cSecondUs], 'four selected overdue dues');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lNowUs),
        maxCron.CronInstantUsToDateTime(lNowUs + 100 * cCronUsPerMs)), [],
        'overdue callbacks paced into the current window have earlier scheduled dues');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 2 * cSecondUs),
        maxCron.CronInstantUsToDateTime(lBaseUs + 2 * cSecondUs + 100 * cCronUsPerMs)),
        [lBaseUs + 2 * cSecondUs], 'a historical window selects the pending due');
      fTimer.RunUntil(fTimer.MonoAtUtc(lNowUs + 4 * cSecondUs));
      Assert.AreEqual<Integer>(Length(lRuns), fCount);
      for i := 0 to High(lRuns) do
        AssertRun(fFired[i], lRuns[i], 'paced callback identity');
    except
      lError := AcquireExceptionObject;
    end;
  finally
    Finish(lError);
  end;
end;

procedure TTestEventPreview.RangeRoundsStartToNearestMillisecond;
var
  lEvent: IMaxCronEvent;
  lBaseUs, lDueUs: Int64;
  lDue: TDateTime;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  lDueUs := lBaseUs + cSecondUs;
  lDue := maxCron.CronInstantUsToDateTime(lDueUs);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    AssertInstants(lEvent.GetRunsBetween(lDue + 250 / 86400000000.0,
      maxCron.CronInstantUsToDateTime(lDueUs + cSecondUs)), [lDueUs], 'rounded start is inclusive');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.RangeRoundsEndToNearestMillisecond;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
  lDue: TDateTime;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  lDue := maxCron.CronInstantUsToDateTime(lBaseUs + cSecondUs);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs),
      lDue + 250 / 86400000000.0), [], 'rounded end is exclusive');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.LargePreviewRequestsAreCapped;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    Assert.AreEqual<Integer>(cCronQueryDefaultLimit, Length(lEvent.GetUpcomingRuns(High(Integer))),
      'large upcoming count');
    lEvent.EventPlan := '@every 1ms';
    Assert.AreEqual<Integer>(cCronQueryDefaultLimit, Length(lEvent.GetRunsBetween(
      maxCron.CronInstantUsToDateTime(lBaseUs), maxCron.CronInstantUsToDateTime(lBaseUs + 12 * cSecondUs),
      High(Integer))), 'large interval range limit');
  finally
    Finish(nil);
  end;
end;

// The grid is independent of preview. Use exact virtual deadlines for intervals,
// and visit every possible nominal quarter-hour (including skipped candidates)
// for cron. The final pass catches extra and missing occurrences in the horizon.
procedure TTestEventPreview.Compare(const aEvent: IMaxCronEvent; const aStartUs, aEndUs, aStepUs: Int64;
  const aLabel: string; const aTimerStarted: Boolean; const aDrainUs: Int64);
var
  lAll, lWindow: TMaxCronPreviewRuns;
  lNowUs, lTickUs: Int64;
  lAllIndex, lWindowIndex: Integer;
begin
  lNowUs := fTimer.UtcUs;
  lAll := aEvent.GetUpcomingRuns(128);
  lWindow := aEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(aStartUs),
    maxCron.CronInstantUsToDateTime(aEndUs));
  if not aTimerStarted then
    fTimer.Start(fCron);
  if aStepUs = 0 then
    // A catch-up cap paces callback delivery. Flush those tickets before
    // filtering their scheduled instants by the query window.
    fTimer.RunUntil(fTimer.MonoAtUtc(aEndUs - cCronUsPerMs + aDrainUs))
  else begin
    lTickUs := lNowUs;
    while lTickUs < aEndUs do
    begin
      if lTickUs > fTimer.UtcUs then
        fTimer.Advance(lTickUs - fTimer.UtcUs);
      fTimer.Step;
      Inc(lTickUs, aStepUs);
    end;
  end;
  lAllIndex := 0;
  lWindowIndex := 0;
  while (lAllIndex < fCount) and (fFired[lAllIndex].UtcUs < aEndUs) do
  begin
    Assert.IsTrue(lAllIndex < Length(lAll), aLabel + ' missing upcoming occurrence');
    AssertRun(fFired[lAllIndex], lAll[lAllIndex], aLabel + ' upcoming');
    if fFired[lAllIndex].UtcUs >= aStartUs then
    begin
      Assert.IsTrue(lWindowIndex < Length(lWindow), aLabel + ' missing range occurrence');
      AssertRun(fFired[lAllIndex], lWindow[lWindowIndex], aLabel + ' range');
      Inc(lWindowIndex);
    end;
    Inc(lAllIndex);
  end;
  Assert.AreEqual<Integer>(lWindowIndex, Length(lWindow), aLabel + ' extra range occurrence');
  if lAllIndex < Length(lAll) then
    Assert.IsTrue(lAll[lAllIndex].UtcUs >= aEndUs, aLabel + ' extra upcoming occurrence');
end;

function NextSeed(var aSeed: Cardinal): Cardinal;
begin
  aSeed := aSeed xor (aSeed shl 13);
  aSeed := aSeed xor (aSeed shr 17);
  aSeed := aSeed xor (aSeed shl 5);
  Result := aSeed;
end;

procedure TTestEventPreview.GeneratedCron;
const
  cZones: array [0..2] of string = ('LOCAL', 'UTC', 'Europe/Warsaw');
var
  lEvent: IMaxCronEvent;
  lBaseUs, lNowUs: Int64;
  lSeed: Cardinal;
  lSeason, lZoneIndex, lFall, lSpring, lVariant, lCase, lTotalFires: Integer;
  lPlan, lLabel: string;
  lError: TObject;
begin
  lSeed := $61723B9F;
  lCase := 0;
  lTotalFires := 0;
  for lSeason := 0 to 1 do
    for lZoneIndex := 0 to High(cZones) do
      for lFall := 0 to 2 do
        for lSpring := 0 to 1 do
          for lVariant := 0 to 2 do
          begin
            Inc(lCase);
            if lSeason = 0 then
              lBaseUs := UtcUs(2027, 3, 28, 0, 0)
            else
              lBaseUs := UtcUs(2027, 10, 31, 0, 0);
            lNowUs := lBaseUs - 3 * cHourUs;
            if (lVariant = 1) and (lFall = 0) then
              lNowUs := lBaseUs - 51 * cHourUs
            else if (lVariant = 1) and (lFall = 2) then
              lNowUs := lBaseUs - 27 * cHourUs;
            Start(lNowUs);
            lError := nil;
            try
              try
                lPlan := '30 1-4 * * *';
                if lVariant = 1 then
                  lPlan := '0 1-4,22,23 * * * | 30 1-4,22,23 * * *'
                else if lVariant = 2 then
                  lPlan := '0,30 1-4 * * * * 0 ' + IntToStr(2 + NextSeed(lSeed) mod 5);
                lEvent := AddEvent(lPlan, cZones[lZoneIndex]);
                lEvent.DstFallPolicy := TmaxCronDstFallPolicy(lFall);
                lEvent.DstSpringPolicy := TmaxCronDstSpringPolicy(lSpring);
                if (lVariant = 1) and (lSpring = 1) then
                begin
                  lEvent.BlackoutStartTime := EncodeTime(23, 45, 0, 0);
                  lEvent.BlackoutEndTime := EncodeTime(3, 0, 0, 0);
                end;
                if (lVariant = 1) and (lFall = 0) then
                  lEvent.WeekdaysOnly := True;
                if (lVariant = 1) and (lFall = 2) then
                  if lSeason = 0 then
                    lEvent.ExcludedDatesCsv := '2027-03-28'
                  else
                    lEvent.ExcludedDatesCsv := '2027-10-31';
                if lVariant = 2 then
                begin
                  lEvent.ValidFrom := Wall(lBaseUs + 30 * cMinuteUs);
                  lEvent.ValidTo := Wall(lBaseUs + 3 * cHourUs);
                end;
                lEvent.MisfirePolicy := mpCatchUpAll;
                lEvent.Run;
                lLabel := Format('cron case %d (seed 61723B9F, state %x)', [lCase, lSeed]);
                Compare(lEvent, lNowUs + 15 * cMinuteUs, lBaseUs + 7 * cHourUs,
                  15 * cMinuteUs, lLabel);
                Inc(lTotalFires, fCount);
              except
                lError := AcquireExceptionObject;
              end;
            finally
              Finish(lError);
            end;
          end;
  Assert.IsTrue(lTotalFires > 100, 'generated cron exercised real firings');
end;

procedure TTestEventPreview.GeneratedIntervals;
var
  lEvent: IMaxCronEvent;
  lBaseUs, lIntervalUs: Int64;
  lSeed: Cardinal;
  lMode, lCase: Integer;
  lPlan, lLabel: string;
  lError: TObject;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0) + 375 * cCronUsPerMs;
  lSeed := $29CA6201;
  for lMode := 0 to 1 do
    for lCase := 0 to 11 do
    begin
      Start(lBaseUs);
      lError := nil;
      try
        try
          lIntervalUs := (137 + NextSeed(lSeed) mod 2020) * cCronUsPerMs;
          lPlan := '@every ' + IntToStr(lIntervalUs div cCronUsPerMs) + 'ms';
          if lMode = 1 then
            lPlan := lPlan + ' fixed-delay';
          if lCase mod 3 = 0 then
            lPlan := lPlan + ' limit ' + IntToStr(2 + NextSeed(lSeed) mod 5);
          lEvent := AddEvent(lPlan, 'LOCAL');
          if lCase mod 2 = 0 then
            lEvent.ValidFrom := Wall(lBaseUs + 2701 * cCronUsPerMs);
          if lCase mod 4 < 2 then
            lEvent.ValidTo := Wall(lBaseUs + 2701 * cCronUsPerMs + 2 * lIntervalUs);
          lEvent.Run;
          lLabel := Format('interval %d/%d (seed 29CA6201, state %x)', [lMode, lCase, lSeed]);
          Compare(lEvent, lBaseUs + 1733 * cCronUsPerMs, lBaseUs + 8 * cSecondUs, 0, lLabel);
        except
          lError := AcquireExceptionObject;
        end;
      finally
        Finish(lError);
      end;
    end;
end;

procedure TTestEventPreview.GeneratedOverdue;
const
  cPolicies: array [0..2] of TmaxCronMisfirePolicy = (mpCatchUpAll, mpFireOnceNow, mpSkip);
  cPlans: array [0..2] of string = (cEachSecond, '@every 1s', '@every 1s fixed-delay');
var
  lEvent: IMaxCronEvent;
  lBaseUs, lNowUs, lDrainUs: Int64;
  lPlanIndex, lPolicyIndex, lCase: Integer;
  lError: TObject;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  for lPlanIndex := 0 to High(cPlans) do
    for lPolicyIndex := 0 to High(cPolicies) do
      for lCase := 0 to 1 do
      begin
        Start(lBaseUs);
        lError := nil;
        try
          try
            lEvent := AddEvent(cPlans[lPlanIndex], 'LOCAL');
            lEvent.MisfirePolicy := cPolicies[lPolicyIndex];
            lEvent.Run;
            fTimer.Start(fCron);
            lNowUs := lBaseUs + (1 + 3 * lCase) * cSecondUs + 500 * cCronUsPerMs;
            fTimer.Advance(lNowUs - lBaseUs);
            lDrainUs := 0;
            if (lPlanIndex = 1) and (cPolicies[lPolicyIndex] = mpCatchUpAll) then
              lDrainUs := lNowUs - lBaseUs + cSecondUs;
            Compare(lEvent, lNowUs, lNowUs + 12 * cSecondUs, 0,
              Format('overdue %d/%d/%d', [lPlanIndex, lPolicyIndex, lCase]), True, lDrainUs);
          except
            lError := AcquireExceptionObject;
          end;
        finally
          Finish(lError);
        end;
      end;
  CheckReservedCase(cEachSecond + ' 2');
  CheckReservedCase('@every 1s limit 2');
end;

procedure TTestEventPreview.CheckHolidaySequence(const aCalendar: IMaxCronHolidayCalendar;
  const aStartUs, aFirstUs, aSkippedUs, aLastUs: Int64);
var
  lEvent: IMaxCronEvent;
begin
  Start(aStartUs);
  try
    SetMaxCronAdmissionHook(nil);
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lEvent.MisfirePolicy := mpCatchUpAll;
    lEvent.HolidayCalendar := aCalendar;
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(2), [aFirstUs, aLastUs], 'upcoming calendar runs');
    AssertInstants(lEvent.GetRunsBetween(CronInstantUsToDateTime(aStartUs),
      CronInstantUsToDateTime(aLastUs + cSecondUs)), [aFirstUs, aLastUs], 'calendar range');
    TickAt(aFirstUs);
    Assert.AreEqual<TDateTime>(Wall(aLastUs), lEvent.NextSchedule, 'next due passes over the holiday');
    TickAt(aSkippedUs);
    Assert.AreEqual(1, fCount, 'holiday did not dispatch');
    TickAt(aLastUs);
    Assert.AreEqual(2, fCount);
    Assert.AreEqual<Int64>(aFirstUs, fFired[0].UtcUs);
    Assert.AreEqual<Int64>(aLastUs, fFired[1].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayPolishEasterMonday;
begin
  CheckHolidaySequence(TMaxCronHolidays.Profile('PL'), UtcUs(2027, 3, 26, 0, 0), UtcUs(2027, 3, 26, 9, 0),
    UtcUs(2027, 3, 29, 9, 0), UtcUs(2027, 3, 30, 9, 0));
end;

procedure TTestEventPreview.HolidayPolishIndependenceDay;
begin
  CheckHolidaySequence(TMaxCronHolidays.Profile('PL'), UtcUs(2027, 11, 10, 0, 0), UtcUs(2027, 11, 10, 9, 0),
    UtcUs(2027, 11, 11, 9, 0), UtcUs(2027, 11, 12, 9, 0));
end;

procedure TTestEventPreview.HolidayUnitedStatesProfile;
begin
  CheckHolidaySequence(TMaxCronHolidays.Profile('US-FED'), UtcUs(2027, 11, 24, 0, 0),
    UtcUs(2027, 11, 24, 9, 0), UtcUs(2027, 11, 25, 9, 0), UtcUs(2027, 11, 26, 9, 0));
end;

procedure TTestEventPreview.CheckYearlyIcs(const aYear: Word);
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  lCalendar := TMaxCronHolidays.FromIcs('annual', 'BEGIN:VCALENDAR'#10'BEGIN:VEVENT'#10 +
    'DTSTART;VALUE=DATE:20270615'#10'RRULE:FREQ=YEARLY'#10'END:VEVENT'#10'END:VCALENDAR');
  CheckHolidaySequence(lCalendar, UtcUs(aYear, 6, 14, 0, 0), UtcUs(aYear, 6, 14, 9, 0),
    UtcUs(aYear, 6, 15, 9, 0), UtcUs(aYear, 6, 16, 9, 0));
end;

procedure TTestEventPreview.HolidayYearlyIcsFirstYear;
begin
  CheckYearlyIcs(2027);
end;

procedure TTestEventPreview.HolidayYearlyIcsSecondYear;
begin
  CheckYearlyIcs(2028);
end;

procedure TTestEventPreview.HolidayInvalidIcsKeepsCalendar;
var
  lEvent: IMaxCronEvent;
  lCalendar: IMaxCronHolidayCalendar;
  lNext: TDateTime;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lCalendar := TMaxCronHolidays.Profile('PL');
    lEvent.HolidayCalendar := lCalendar;
    lEvent.Run;
    lNext := Wall(UtcUs(2027, 3, 30, 9, 0));
    Assert.AreEqual<TDateTime>(lNext, lEvent.NextSchedule);
    try
      lEvent.HolidayCalendar := TMaxCronHolidays.FromIcs('bad', 'BEGIN:VCALENDAR'#10'BEGIN:VEVENT'#10 +
        'DTSTART:20270329T120000Z'#10'END:VEVENT'#10'END:VCALENDAR');
      Assert.Fail('a timed event must be rejected');
    except
      on E: EMaxCronHolidayError do
      begin
        Assert.IsTrue(Pos('timed event', E.Message) > 0, E.Message);
      end;
    end;
    Assert.IsTrue(lEvent.HolidayCalendar = lCalendar);
    Assert.AreEqual<TDateTime>(lNext, lEvent.NextSchedule);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayCombinedExclusions;
var
  lEvent: IMaxCronEvent;
begin
  Start(UtcUs(2027, 3, 27, 0, 0));
  try
    lEvent := AddEvent('0 9,12 * * *', 'UTC');
    lEvent.WeekdaysOnly := True;
    lEvent.ExcludedDatesCsv := '2027-03-30';
    lEvent.HolidayCalendar := TMaxCronHolidays.Profile('PL');
    lEvent.BlackoutStartTime := EncodeTime(8, 0, 0, 0);
    lEvent.BlackoutEndTime := EncodeTime(10, 0, 0, 0);
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(2), [UtcUs(2027, 3, 31, 12, 0),
      UtcUs(2027, 4, 1, 12, 0)], 'weekend, holiday, explicit date and blackout');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayRangeAcrossHolidays;
var
  lEvent: IMaxCronEvent;
  lStartUs, lEndUs: Int64;
begin
  lStartUs := UtcUs(2027, 3, 26, 0, 0);
  lEndUs := UtcUs(2027, 3, 31, 0, 0);
  Start(lStartUs);
  try
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lEvent.HolidayCalendar := TMaxCronHolidays.Profile('PL');
    lEvent.Run;
    AssertInstants(lEvent.GetRunsBetween(CronInstantUsToDateTime(lStartUs),
      CronInstantUsToDateTime(lEndUs)), [UtcUs(2027, 3, 26, 9, 0),
      UtcUs(2027, 3, 30, 9, 0)], 'range skipped Easter Monday');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayUsesEventLocalDate;
var
  lEvent: IMaxCronEvent;
begin
  Start(UtcUs(2027, 3, 28, 10, 0));
  try
    lEvent := AddEvent('0 1 * * *', 'UTC');
    lEvent.TimeZoneId := 'UTC+14:00';
    lEvent.HolidayCalendar := TMaxCronHolidays.Profile('PL');
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [UtcUs(2027, 3, 29, 11, 0)],
      'the skipped March 29 local due fell on March 28 UTC');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayReplacementAndClear;
var
  lEvent: IMaxCronEvent;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lEvent.Run;
    Assert.AreEqual<TDateTime>(Wall(UtcUs(2027, 3, 29, 9, 0)), lEvent.NextSchedule);
    lEvent.HolidayCalendar := TMaxCronHolidays.Profile('PL');
    Assert.AreEqual<TDateTime>(Wall(UtcUs(2027, 3, 30, 9, 0)), lEvent.NextSchedule);
    lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('two-days', [
      TMaxCronHolidayRule.OneOff(2027, 3, 29, 'Closed').WithDays(2)]);
    Assert.AreEqual<TDateTime>(Wall(UtcUs(2027, 3, 31, 9, 0)), lEvent.NextSchedule);
    lEvent.HolidayCalendar := nil;
    Assert.IsTrue(lEvent.HolidayCalendar = nil);
    Assert.AreEqual<TDateTime>(Wall(UtcUs(2027, 3, 29, 9, 0)), lEvent.NextSchedule);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.JoinHolidayProbe;
begin
  if fHolidayProbeThread = nil then Exit;
  fHolidayProbeThread.WaitFor;
  try
    Assert.IsTrue(fHolidayProbeThread.FatalException = nil, 'lock probe thread failed');
  finally
    FreeAndNil(fHolidayProbeThread);
    FreeAndNil(fHolidayProbeDone);
  end;
end;

procedure TTestEventPreview.ProbeCalendarLocks;
begin
  Inc(fHolidayProbeCalls);
  fHolidayProbeDone := TEvent.Create(nil, True, False, '');
  fHolidayProbeThread := TThread.CreateAnonymousThread(
    procedure
    var
      lEvents: TArray<IMaxCronEvent>;
    begin
      lEvents := fCron.Snapshot;
      Assert.AreEqual<Integer>(1, Length(lEvents), 'lock probe obtained the scheduler registry');
      Assert.IsTrue(fHolidayProbeEvent.Enabled, 'lock probe obtained the event');
      fHolidayProbeDone.SetEvent;
    end);
  fHolidayProbeThread.FreeOnTerminate := False;
  fHolidayProbeThread.Start;
  // On failure the test joins this worker after unwinding the scheduler call.
  Assert.IsTrue(fHolidayProbeDone.WaitFor(5000) = wrSignaled,
    'calendar was consulted while a scheduler lock was held');
  JoinHolidayProbe;
end;

procedure TTestEventPreview.HolidaySharedCalendarPreviewAndDispatch;
var
  lCalendar: IMaxCronHolidayCalendar;
  lFirst, lSecond: IMaxCronEvent;
  lHolidayUs, lFirstDueUs, lSecondDueUs: Int64;
begin
  lHolidayUs := UtcUs(2027, 3, 29, 0, 0);
  lFirstDueUs := UtcUs(2027, 3, 30, 9, 0);
  lSecondDueUs := UtcUs(2027, 3, 30, 10, 0);
  Start(lHolidayUs);
  try
    SetMaxCronAdmissionHook(nil);
    lFirst := AddEvent('0 9 * * 1-5', 'UTC');
    lSecond := fCron.Add('second preview');
    lSecond.EventPlan := '0 10 * * 1-5';
    lSecond.TimeZoneId := 'UTC';
    lSecond.InvokeMode := imMainThread;
    lSecond.OnScheduleEvent := Observe;
    lCalendar := TMaxCronHolidays.Profile('PL');
    lFirst.HolidayCalendar := lCalendar;
    lSecond.HolidayCalendar := lCalendar;
    lFirst.Run;
    lSecond.Run;

    AssertInstants(lFirst.GetUpcomingRuns(1), [lFirstDueUs], 'first event preview');
    AssertInstants(lSecond.GetUpcomingRuns(1), [lSecondDueUs], 'second event preview');
    Assert.AreEqual<TDateTime>(Wall(lFirstDueUs), lFirst.NextSchedule, 'first event due');
    Assert.AreEqual<TDateTime>(Wall(lSecondDueUs), lSecond.NextSchedule, 'second event due');
    TickAt(UtcUs(2027, 3, 29, 10, 0));
    Assert.AreEqual(0, fCount, 'neither event dispatched on Easter Monday');
    TickAt(lFirstDueUs);
    Assert.AreEqual(1, fCount);
    TickAt(lSecondDueUs);
    Assert.AreEqual(2, fCount);
    AssertInstants(Copy(fFired, 0, fCount), [lFirstDueUs, lSecondDueUs], 'dispatch');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayCalendarMutationDoesNotAffectBoundEvents;
var
  lCalendar: IMaxCronHolidayCalendar;
  lFirst, lSecond: IMaxCronEvent;
  lPeer: TmaxCron;
  lNames: TArray<TMaxCronHoliday>;
  lLegacy: ILegacyHolidayDaySerials;
  lDays: TArray<Integer>;
  lHoliday: TDateTime;
  lFirstDueUs, lHolidayDueUs, lNextDueUs: Int64;
begin
  lHoliday := EncodeDate(2027, 6, 16);
  lFirstDueUs := UtcUs(2027, 6, 15, 9, 0);
  lHolidayDueUs := UtcUs(2027, 6, 16, 9, 0);
  lNextDueUs := UtcUs(2027, 6, 17, 9, 0);
  Start(UtcUs(2027, 6, 15, 0, 0));
  lPeer := nil;
  try
    SetMaxCronAdmissionHook(nil);
    lCalendar := TMaxCronHolidays.FromRules('one-day',
      [TMaxCronHolidayRule.OneOff(2027, 6, 16, 'Holiday')]);
    lFirst := AddEvent('0 9 * * *', 'UTC');
    lFirst.HolidayCalendar := lCalendar;
    lFirst.Run;
    lPeer := TmaxCron.Create(ctPortable);
    lSecond := lPeer.Add('peer');
    lSecond.EventPlan := '0 9 * * *';
    lSecond.TimeZoneId := 'UTC';
    lSecond.InvokeMode := imMainThread;
    lSecond.OnScheduleEvent := Observe;
    lSecond.HolidayCalendar := lCalendar;
    lSecond.Run;

    lCalendar := lFirst.HolidayCalendar;
    lNames := lCalendar.GetHolidays(lHoliday, lHoliday);
    Assert.AreEqual<Integer>(1, Length(lNames));
    lNames[0].Date := lHoliday + 1;
    lNames[0].Name := 'changed';
    if Supports(lCalendar, ILegacyHolidayDaySerials, lLegacy) then
    begin
      lDays := lLegacy.GetDaySerials;
      Assert.AreEqual<Integer>(1, Length(lDays));
      Inc(lDays[0]);
    end;

    Assert.IsTrue(lCalendar.IsHoliday(lHoliday), 'published data must not move the holiday');
    lNames := lCalendar.GetHolidays(lHoliday, lHoliday);
    Assert.AreEqual<Integer>(1, Length(lNames));
    Assert.AreEqual('Holiday', lNames[0].Name);
    AssertInstants(lFirst.GetRunsBetween(lHoliday, lHoliday + 2), [lNextDueUs], 'first range');
    AssertInstants(lSecond.GetRunsBetween(lHoliday, lHoliday + 2), [lNextDueUs], 'peer range');
    TickAt(lFirstDueUs);
    lPeer.TickAtUtcUs(lFirstDueUs);
    Assert.AreEqual<Integer>(2, fCount, 'both dispatched before the holiday');
    TickAt(lHolidayDueUs);
    lPeer.TickAtUtcUs(lHolidayDueUs);
    Assert.AreEqual<Integer>(2, fCount, 'neither dispatched on the holiday');
    TickAt(lNextDueUs);
    lPeer.TickAtUtcUs(lNextDueUs);
    AssertInstants(Copy(fFired, 0, fCount), [lFirstDueUs, lFirstDueUs, lNextDueUs, lNextDueUs],
      'both schedulers dispatch on eligible dates');
  finally
    try
      lSecond := nil;
      lPeer.Free;
    finally
      Finish(nil);
    end;
  end;
end;

procedure TTestEventPreview.HolidaySnapshotAndLockSafety;
var
  lCalendar: IMaxCronHolidayCalendar;
  lProbe: TProbeHolidayCalendar;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    SetMaxCronAdmissionHook(nil);
    fHolidayProbeEvent := AddEvent('0 9 * * 1-5', 'UTC');
    fHolidayProbeEvent.Run;
    lProbe := TProbeHolidayCalendar.Create(ProbeCalendarLocks);
    lCalendar := lProbe;
    lProbe.Day := EncodeDate(2027, 3, 29);
    fHolidayProbeEvent.HolidayCalendar := lCalendar;
    lProbe.Day := EncodeDate(2027, 3, 30);
    AssertInstants(fHolidayProbeEvent.GetUpcomingRuns(2), [UtcUs(2027, 3, 30, 9, 0),
      UtcUs(2027, 3, 31, 9, 0)], 'membership did not change without assignment');
    Assert.AreEqual(1, lProbe.ReadCount);
    fHolidayProbeEvent.HolidayCalendar := lCalendar;
    AssertInstants(fHolidayProbeEvent.GetUpcomingRuns(2), [UtcUs(2027, 3, 29, 9, 0),
      UtcUs(2027, 3, 31, 9, 0)], 'same object refreshed the snapshot');
    TickAt(UtcUs(2027, 3, 29, 9, 0));
    Assert.AreEqual<TDateTime>(Wall(UtcUs(2027, 3, 31, 9, 0)), fHolidayProbeEvent.NextSchedule);
    Assert.AreEqual(2, lProbe.ReadCount, 'calendar read only on assignment');
    Assert.AreEqual(0, lProbe.IsHolidayCount, 'live calendar did not participate in search');
  finally
    try
      JoinHolidayProbe;
    finally
      fHolidayProbeEvent := nil;
      Finish(nil);
    end;
  end;
end;

procedure TTestEventPreview.HolidaySnapshotReadFailureIsAtomic;
var
  lEvent: IMaxCronEvent;
  lOriginal, lCalendar: IMaxCronHolidayCalendar;
  lProbe: TProbeHolidayCalendar;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lOriginal := TMaxCronHolidays.Profile('PL');
    lEvent.HolidayCalendar := lOriginal;
    lEvent.Run;
    lProbe := TProbeHolidayCalendar.Create(nil);
    lCalendar := lProbe;
    lProbe.FailRead := True;
    try
      lEvent.HolidayCalendar := lCalendar;
      Assert.Fail('the calendar exception must escape the setter');
    except
      on E: EMaxCronHolidayError do
      begin
        Assert.AreEqual('calendar read failed', E.Message);
      end;
    end;
    Assert.IsTrue(lEvent.HolidayCalendar = lOriginal);
    lProbe.FailRead := False;
    lProbe.TooManyDays := True;
    try
      lEvent.HolidayCalendar := lCalendar;
      Assert.Fail('the holiday day cap must be enforced');
    except
      on E: EMaxCronHolidayError do
      begin
        Assert.IsTrue(Pos(IntToStr(cMaxCronHolidayMaxDays), E.Message) > 0, E.Message);
      end;
    end;
    Assert.IsTrue(lEvent.HolidayCalendar = lOriginal);
    Assert.AreEqual<TDateTime>(Wall(UtcUs(2027, 3, 30, 9, 0)), lEvent.NextSchedule);
    AssertInstants(lEvent.GetUpcomingRuns(2), [UtcUs(2027, 3, 30, 9, 0),
      UtcUs(2027, 3, 31, 9, 0)], 'original schedule after failed assignment');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayOldReferenceReleasedOutsideLock;
var
  lProbe: TProbeHolidayCalendar;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    fHolidayProbeEvent := AddEvent('0 9 * * 1-5', 'UTC');
    fHolidayProbeEvent.Run;
    lProbe := TProbeHolidayCalendar.Create(nil);
    fHolidayProbeEvent.HolidayCalendar := lProbe;
    lProbe.OnDestroy := ProbeCalendarLocks;
    fHolidayProbeCalls := 0;
    fHolidayProbeEvent.HolidayCalendar := nil;
    Assert.AreEqual(1, fHolidayProbeCalls, 'clearing released the old calendar');
    Assert.IsTrue(fHolidayProbeEvent.HolidayCalendar = nil);
  finally
    try
      JoinHolidayProbe;
    finally
      fHolidayProbeEvent := nil;
      Finish(nil);
    end;
  end;
end;

procedure TTestEventPreview.HolidayPersistenceIdRoundTrip;
var
  lEvent: IMaxCronEvent;
  lStates: TArray<TMaxCronPersistedEvent>;
  lCalendar: IMaxCronHolidayCalendar;
  lBinderCalls: Integer;
begin
  Start(UtcUs(2027, 3, 26, 8, 0));
  try
    fCron.ScheduleStore := TPreviewStore.Create;
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lCalendar := TMaxCronHolidays.Profile('PL');
    lEvent.HolidayCalendar := lCalendar;
    lEvent.Run;
    Assert.AreEqual(1, fCron.SaveScheduleState);
    Assert.IsTrue(fCron.ScheduleStore.TryLoad(lStates));
    Assert.AreEqual('PL', lStates[0].HolidayCalendarId, 'store gets the calendar ID');
    lBinderCalls := 0;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        Assert.AreEqual('PL', aState.HolidayCalendarId);
        Assert.IsTrue(fCron.Snapshot[0] = lEvent, 'binder sees the old registry');
        aEvent.HolidayCalendar := lCalendar;
        Inc(lBinderCalls);
      end));
    Assert.AreEqual(1, lBinderCalls);
    Assert.IsFalse(lEvent.Enabled);
    lEvent := fCron.Snapshot[0];
    Assert.IsTrue(lEvent.HolidayCalendar = lCalendar);
    AssertInstants(lEvent.GetUpcomingRuns(2), [UtcUs(2027, 3, 26, 9, 0),
      UtcUs(2027, 3, 30, 9, 0)], 'rebound calendar');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.CheckReboundHoliday(const aLegacy: Boolean);
var
  lEvent: IMaxCronEvent;
  lStates: TArray<TMaxCronPersistedEvent>;
  lStore: IMaxCronScheduleStore;
  lDueUs, lNextUs: Int64;
begin
  Start(UtcUs(2027, 4, 6, 0, 0));
  try
    SetMaxCronAdmissionHook(nil);
    lStore := TPreviewStore.Create;
    fCron.ScheduleStore := lStore;
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('office', []);
    lEvent.Run;
    lDueUs := UtcUs(2027, 4, 6, 9, 0);
    lNextUs := UtcUs(2027, 4, 7, 9, 0);
    Assert.AreEqual<TDateTime>(Wall(lDueUs), lEvent.NextSchedule);
    Assert.AreEqual(1, fCron.SaveScheduleState);
    Assert.IsTrue(lStore.TryLoad(lStates));
    Assert.AreEqual<TDateTime>(Wall(lDueUs), lStates[0].NextSchedule);
    if aLegacy then
    begin
      lStates[0].CompletedThrough := 0;
      lStore.Save(lStates);
    end else
      Assert.IsTrue(lStates[0].CompletedThrough > 0, 'test requires a checkpointed row');
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        aEvent.HolidayCalendar := TMaxCronHolidays.FromRules('office', [
          TMaxCronHolidayRule.OneOff(2027, 4, 6, 'New closure')]);
        aEvent.OnScheduleEvent := Observe;
      end));
    lEvent := fCron.Snapshot[0];
    Assert.AreEqual<TDateTime>(Wall(lNextUs), lEvent.NextSchedule, 'new calendar excludes the saved due');
    TickAt(lDueUs);
    Assert.AreEqual(0, fCount, 'restore must not replay the excluded due');
    TickAt(lNextUs);
    Assert.AreEqual(1, fCount);
    Assert.AreEqual<Int64>(lNextUs, fFired[0].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayRestoreRevalidatesCheckpoint;
begin
  CheckReboundHoliday(False);
end;

procedure TTestEventPreview.HolidayRestoreRevalidatesLegacyDue;
begin
  CheckReboundHoliday(True);
end;

procedure TTestEventPreview.HolidayRestoreRejectsMissingOrWrongId;
var
  lEvent: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
  lMode: Integer;
  lBinder: TmaxCronRestoreBinder;
  lStore: IMaxCronScheduleStore;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    lStore := TPreviewStore.Create;
    fCron.ScheduleStore := lStore;
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lEvent.Run;
    lState := Default(TMaxCronPersistedEvent);
    lState.Name := 'restored';
    lState.EventPlan := '0 9 * * 1-5';
    lState.Enabled := True;
    lState.TimeZoneId := 'UTC';
    lState.HolidayCalendarId := 'office';
    lStore.Save([lState]);
    for lMode := 0 to 2 do
    begin
      lBinder := nil;
      if lMode = 1 then
        lBinder := procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
          begin
            aEvent.HolidayCalendar := TMaxCronHolidays.Profile('PL');
          end;
      try
        fCron.RestoreScheduleState(lMode <> 2, lBinder);
        Assert.Fail('restore must decline an unbound calendar ID');
      except
        on E: EMaxCronHolidayError do
        begin
          Assert.IsTrue(Pos('restored', E.Message) > 0, E.Message);
          Assert.IsTrue(Pos('office', E.Message) > 0, E.Message);
        end;
      end;
      Assert.IsTrue(lEvent.Enabled);
      Assert.IsTrue(fCron.Snapshot[0] = lEvent);
      if lMode <> 2 then
        Assert.AreEqual<Integer>(1, Length(fCron.Snapshot), 'replacement published no new rows')
      else begin
        Assert.AreEqual<Integer>(2, Length(fCron.Snapshot), 'merge registered its row');
        Assert.IsFalse(fCron.Snapshot[1].Enabled, 'failed merge row stopped');
      end;
    end;
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayLegacyWithoutId;
var
  lEvent: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
  lStore: IMaxCronScheduleStore;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    lStore := TPreviewStore.Create;
    fCron.ScheduleStore := lStore;
    lState := Default(TMaxCronPersistedEvent);
    lState.Name := 'legacy';
    lState.EventPlan := '0 9 * * 1-5';
    lState.Enabled := True;
    lState.TimeZoneId := 'UTC';
    lStore.Save([lState]);
    Assert.AreEqual(1, fCron.RestoreScheduleState);
    lEvent := fCron.Snapshot[0];
    Assert.IsTrue(lEvent.HolidayCalendar = nil);
    AssertInstants(lEvent.GetUpcomingRuns(1), [UtcUs(2027, 3, 29, 9, 0)], 'legacy row');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayRunNowAndInterval;
var
  lCronEvent, lInterval: IMaxCronEvent;
  lCalendar: IMaxCronHolidayCalendar;
  lStartUs: Int64;
begin
  lStartUs := UtcUs(2027, 3, 29, 8, 0);
  Start(lStartUs);
  try
    SetMaxCronAdmissionHook(nil);
    lCalendar := TMaxCronHolidays.Profile('PL');
    lCronEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lCronEvent.HolidayCalendar := lCalendar;
    lCronEvent.Run;
    Assert.IsTrue(lCronEvent.RunNow, 'manual request on a holiday');
    Assert.AreEqual(1, fCount);
    Assert.AreEqual<Int64>(lStartUs, fFired[0].UtcUs);
    lInterval := fCron.AddInterval('interval', 2000, ivFixedRate);
    lInterval.InvokeMode := imMainThread;
    lInterval.OnScheduleEvent := Observe;
    lInterval.Run;
    TickAt(lStartUs + cSecondUs);
    lInterval.HolidayCalendar := lCalendar;
    AssertInstants(lInterval.GetUpcomingRuns(1), [lStartUs + 2 * cSecondUs], 'interval phase');
    TickAt(lStartUs + 2 * cSecondUs);
    Assert.AreEqual(2, fCount);
    Assert.AreEqual<Int64>(lStartUs + 2 * cSecondUs, fFired[1].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidaySharedDoesNotClaimSkippedDue;
var
  lEvent: IMaxCronEvent;
  lCoordinator: ITestRunCoordinator;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
  lSkippedUs, lNextUs: Int64;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    SetMaxCronAdmissionHook(nil);
    lCoordinator := NewTestRunCoordinator;
    fCron.RunCoordinator := lCoordinator;
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lEvent.Scope := esShared;
    lEvent.HolidayCalendar := TMaxCronHolidays.Profile('PL');
    lEvent.Run;
    lSkippedUs := UtcUs(2027, 3, 29, 9, 0);
    lNextUs := UtcUs(2027, 3, 30, 9, 0);
    TickAt(lSkippedUs);
    lLock := lCoordinator.TryLock(lEvent.Name);
    Assert.IsTrue(lLock.ReadState(lState) = srMissing, 'no claim for the excluded due');
    Assert.AreEqual(0, fCount);
    lLock := nil;
    TickAt(lNextUs);
    Assert.AreEqual(1, fCount);
    lLock := lCoordinator.TryLock(lEvent.Name);
    Assert.IsTrue(lLock.ReadState(lState) = srValid);
    Assert.AreEqual<Int64>(lNextUs, lState.StartedUtcUs);
    Assert.AreEqual<Int64>(lNextUs, lState.CompletedUtcUs);
  finally
    Finish(nil);
  end;
end;

function TTestEventPreview.AddCrossMidnightGap(const aGapUtcUs: Int64; const aNamed: Boolean): IMaxCronEvent;
var
  lChange: TZoneChange;
begin
  SetMaxCronAdmissionHook(nil);
  if aNamed then
    Result := AddEvent('1 23 * * *', 'America/Nuuk')
  else begin
    // Reproduce Nuuk's March 2024 shift from 23:00 to midnight.
    lChange.UtcMs := aGapUtcUs div cCronUsPerMs;
    lChange.OffsetMs := -cHourUs div cCronUsPerMs;
    RegisterCronZoneForTests('Test/NuukCrossMidnight',
      TFakeZoneSource.Create(-2 * cHourUs div cCronUsPerMs, [lChange]));
    Result := AddEvent('1 23 * * *', 'Test/NuukCrossMidnight');
  end;
  Result.DstSpringPolicy := dspRunAtNextValidTime;
  Result.MisfirePolicy := mpCatchUpAll;
end;

procedure TTestEventPreview.FinishGapCase;
begin
  try
    Finish(nil);
  finally
    ClearCronZonesForTests;
  end;
end;

procedure TTestEventPreview.CheckResolvedGapHoliday(const aNamed: Boolean);
var
  lEvent: IMaxCronEvent;
  lStartUs, lGapUs, lNextUs: Int64;
  lRuns: TMaxCronPreviewRuns;
begin
  lGapUs := UtcUs(2024, 3, 31, 1, 0);
  lStartUs := lGapUs - cHourUs;
  lNextUs := UtcUs(2024, 4, 2, 0, 1);
  Start(lStartUs);
  try
    lEvent := AddCrossMidnightGap(lGapUs, aNamed);
    lEvent.Run;
    lRuns := lEvent.GetUpcomingRuns(1);
    AssertInstants(lRuns, [lGapUs], 'positive control shifts the gap occurrence');
    Assert.AreEqual<TDateTime>(EncodeDate(2024, 3, 31), lRuns[0].LocalTime);
    lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('nuuk', [
      TMaxCronHolidayRule.OneOff(2024, 3, 31, 'Resolved day')]);
    lRuns := lEvent.GetRunsBetween(CronInstantUsToDateTime(lStartUs), CronInstantUsToDateTime(lNextUs + cSecondUs));
    TickAt(lGapUs);
    Assert.AreEqual(0, fCount, 'gap occurrence on the resolved holiday must not fire');
    AssertInstants(lRuns, [lNextUs], 'range preview uses the resolved holiday');
    AssertInstants(lEvent.GetUpcomingRuns(1), [lNextUs], 'upcoming preview uses the resolved holiday');
    TickAt(lNextUs);
    Assert.AreEqual(1, fCount);
    Assert.AreEqual<Int64>(lNextUs, fFired[0].UtcUs);
  finally
    FinishGapCase;
  end;
end;

procedure TTestEventPreview.HolidayGapUsesResolvedDate;
begin
  CheckResolvedGapHoliday(False);
end;

procedure TTestEventPreview.HolidayNuukPreviewAndDispatch;
begin
  CheckResolvedGapHoliday(True);
end;

procedure TTestEventPreview.HolidayGapIgnoresNominalDate;
var
  lEvent: IMaxCronEvent;
  lGapUs: Int64;
begin
  lGapUs := UtcUs(2024, 3, 31, 1, 0);
  Start(lGapUs - cHourUs);
  try
    lEvent := AddCrossMidnightGap(lGapUs);
    lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('nuuk', [
      TMaxCronHolidayRule.OneOff(2024, 3, 30, 'Nominal day')]);
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [lGapUs], 'nominal holiday with eligible resolved date');
    TickAt(lGapUs);
    Assert.AreEqual(1, fCount);
    Assert.AreEqual<Int64>(lGapUs, fFired[0].UtcUs);
  finally
    FinishGapCase;
  end;
end;

procedure TTestEventPreview.HolidayGapFindsExcludedNominalOneShot;
var
  lEvent: IMaxCronEvent;
  lGapUs: Int64;
begin
  lGapUs := UtcUs(2024, 3, 31, 1, 0);
  Start(lGapUs - 3 * cDayUs);
  try
    lEvent := AddCrossMidnightGap(lGapUs);
    lEvent.EventPlan := '1 23 30 3 * 2024';
    lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('nuuk', [
      TMaxCronHolidayRule.OneOff(2024, 3, 30, 'Nominal day')]);
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [lGapUs], 'regular search exhaustion cannot hide a shifted one-shot');
    TickAt(lGapUs);
    Assert.AreEqual(1, fCount);
    Assert.AreEqual<Int64>(lGapUs, fFired[0].UtcUs);
    Assert.IsFalse(lEvent.Enabled, 'one-shot expired');
  finally
    FinishGapCase;
  end;
end;

procedure TTestEventPreview.HolidayGapResolvesExcludedDates;
var
  lEvent: IMaxCronEvent;
  lGapUs: Int64;
begin
  lGapUs := UtcUs(2024, 3, 31, 1, 0);
  Start(lGapUs - cHourUs);
  try
    lEvent := AddCrossMidnightGap(lGapUs);
    lEvent.ExcludedDatesCsv := '2024-03-31';
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [UtcUs(2024, 4, 2, 0, 1)], 'resolved excluded date');
  finally
    FinishGapCase;
  end;
end;

procedure TTestEventPreview.HolidayGapResolvesWeekdays;
var
  lEvent: IMaxCronEvent;
  lGapUs: Int64;
begin
  lGapUs := UtcUs(2024, 4, 6, 1, 0);
  Start(lGapUs - cHourUs);
  try
    lEvent := AddCrossMidnightGap(lGapUs);
    lEvent.WeekdaysOnly := True;
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [UtcUs(2024, 4, 9, 0, 1)], 'Friday shifts into Saturday');
  finally
    FinishGapCase;
  end;
end;

procedure TTestEventPreview.CheckGapRestore(const aLegacy, aNamed: Boolean);
var
  lEvent: IMaxCronEvent;
  lStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
  lGapUs, lNextUs: Int64;
begin
  lGapUs := UtcUs(2024, 3, 31, 1, 0);
  lNextUs := UtcUs(2024, 4, 2, 0, 1);
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('UTC',
    TCronFixedZoneSource.Create(0))));
  try
    Start(lGapUs - cHourUs);
    try
      lStore := TPreviewStore.Create;
      fCron.ScheduleStore := lStore;
      lEvent := AddCrossMidnightGap(lGapUs, aNamed);
      lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('nuuk', []);
      lEvent.Run;
      Assert.AreEqual(1, fCron.SaveScheduleState);
      Assert.IsTrue(lStore.TryLoad(lRows));
      Assert.AreEqual<TDateTime>(Wall(lGapUs), lRows[0].NextSchedule, 'saved shifted due');
      if aLegacy then
      begin
        lRows[0].CompletedThrough := 0;
        lStore.Save(lRows);
      end else
        Assert.IsTrue(lRows[0].CompletedThrough > 0, 'test requires a checkpointed row');
      Assert.AreEqual(1, fCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          aEvent.HolidayCalendar := TMaxCronHolidays.FromRules('nuuk', [
            TMaxCronHolidayRule.OneOff(2024, 3, 31, 'New closure')]);
          aEvent.OnScheduleEvent := Observe;
        end));
      lEvent := fCron.Snapshot[0];
      AssertInstants(lEvent.GetUpcomingRuns(1), [lNextUs], 'restore skips the shifted holiday');
      TickAt(lGapUs);
      Assert.AreEqual(0, fCount);
      TickAt(lNextUs);
      Assert.AreEqual(1, fCount);
      Assert.AreEqual<Int64>(lNextUs, fFired[0].UtcUs);
    finally
      FinishGapCase;
    end;
  finally
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

procedure TTestEventPreview.HolidayGapRestoreFromCheckpoint;
begin
  CheckGapRestore(False);
end;

procedure TTestEventPreview.HolidayGapRestoreFromLegacyDue;
begin
  CheckGapRestore(True);
end;

procedure TTestEventPreview.HolidayNuukCheckpointRestore;
begin
  CheckGapRestore(False, True);
end;

procedure TTestEventPreview.HolidayNuukLegacyRestore;
begin
  CheckGapRestore(True, True);
end;

procedure TTestEventPreview.HolidayEmptyIdIsRejected;
const
  cInvalidKeys: array[0..1] of string = ('', ' '#9' ');
var
  lEvent: IMaxCronEvent;
  lOriginal, lInvalid: IMaxCronHolidayCalendar;
  lProbe: TProbeHolidayCalendar;
  lKey: string;
begin
  Start(UtcUs(2027, 3, 29, 0, 0));
  try
    lEvent := AddEvent('0 9 * * 1-5', 'UTC');
    lOriginal := TMaxCronHolidays.Profile('PL');
    lEvent.HolidayCalendar := lOriginal;
    lEvent.Run;
    lProbe := TProbeHolidayCalendar.Create(nil);
    lInvalid := lProbe;
    lProbe.Day := EncodeDate(2027, 3, 30);
    for lKey in cInvalidKeys do
    begin
      lProbe.Key := lKey;
      try
        lEvent.HolidayCalendar := lInvalid;
        Assert.Fail('blank ID must be rejected');
      except
        on E: EMaxCronHolidayError do
        begin
          Assert.IsTrue(Pos('ID', E.Message) <> 0, E.Message);
        end;
      end;
      Assert.AreEqual(0, lProbe.ReadCount, 'invalid ID rejected before reading dates');
      Assert.IsTrue(lEvent.HolidayCalendar = lOriginal);
      Assert.AreEqual<TDateTime>(Wall(UtcUs(2027, 3, 30, 9, 0)), lEvent.NextSchedule);
    end;
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.HolidayRestoreChecksWarsawDate;
var
  lEvent: IMaxCronEvent;
  lStore: IMaxCronScheduleStore;
  lRows: TArray<TMaxCronPersistedEvent>;
  lStartUs, lSavedUs, lNextUs: Int64;
begin
  lStartUs := UtcUs(2027, 3, 27, 21, 0);
  lSavedUs := UtcUs(2027, 3, 27, 23, 30);
  lNextUs := UtcUs(2027, 3, 28, 22, 30);
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('UTC',
    TCronFixedZoneSource.Create(0))));
  try
    Start(lStartUs);
    try
      SetMaxCronAdmissionHook(nil);
      lStore := TPreviewStore.Create;
      fCron.ScheduleStore := lStore;
      lEvent := AddEvent('30 0 * * *', 'Europe/Warsaw');
      lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('office', []);
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.Run;
      Assert.AreEqual(1, fCron.SaveScheduleState);
      Assert.IsTrue(lStore.TryLoad(lRows));
      Assert.AreEqual<TDateTime>(Wall(lSavedUs), lRows[0].NextSchedule, 'saved due falls on March 27 UTC');
      lRows[0].CompletedThrough := 0;
      lStore.Save(lRows);
      Assert.AreEqual(1, fCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          aEvent.HolidayCalendar := TMaxCronHolidays.FromRules('office', [
            TMaxCronHolidayRule.OneOff(2027, 3, 28, 'Warsaw DST day')]);
          aEvent.OnScheduleEvent := Observe;
        end));
      lEvent := fCron.Snapshot[0];
      AssertInstants(lEvent.GetRunsBetween(CronInstantUsToDateTime(lStartUs), CronInstantUsToDateTime(lNextUs + cSecondUs)),
        [lNextUs], 'restore checks March 28 in Warsaw instead of March 27 UTC');
      TickAt(lSavedUs);
      Assert.AreEqual(0, fCount);
      TickAt(lNextUs);
      Assert.AreEqual(1, fCount);
      Assert.AreEqual<Int64>(lNextUs, fFired[0].UtcUs);
    finally
      Finish(nil);
    end;
  finally
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

procedure TTestEventPreview.HolidaySundayGapWithWeekdaysOnly;
var
  lEvent: IMaxCronEvent;
  lGapUs: Int64;
begin
  lGapUs := UtcUs(2024, 4, 1, 1, 0);
  Start(lGapUs - cHourUs);
  try
    lEvent := AddCrossMidnightGap(lGapUs);
    lEvent.EventPlan := '1 23 * * 0';
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [lGapUs], 'positive control shifts Sunday into Monday');
    lEvent.WeekdaysOnly := True;
    AssertInstants(lEvent.GetRunsBetween(CronInstantUsToDateTime(lGapUs - cHourUs),
      CronInstantUsToDateTime(lGapUs + cSecondUs)), [lGapUs], 'Monday passes WeekdaysOnly');
    AssertInstants(lEvent.GetUpcomingRuns(1), [lGapUs], 'next occurrence is the shifted Sunday plan');
    TickAt(lGapUs);
    Assert.AreEqual(1, fCount);
    Assert.AreEqual<Int64>(lGapUs, fFired[0].UtcUs);
  finally
    FinishGapCase;
  end;
end;

procedure TTestEventPreview.HolidayEmptyWeekdayPlanKeepsSearchLimit;
var
  lEvent: IMaxCronEvent;
  lBaseMs, lNextMs, lProvenMs: Int64;
  lSteps: Integer;
begin
  Start(UtcUs(2024, 4, 1, 1, 0));
  try
    lEvent := AddEvent('1 23 * * 0', 'UTC');
    lEvent.DstSpringPolicy := dspRunAtNextValidTime;
    lEvent.WeekdaysOnly := True;
    lBaseMs := fTimer.UtcUs div cCronUsPerMs;
    Assert.AreEqual(Ord(TFindNextScheduleResult.fnsSearchLimitReached),
      FindMaxCronNamedSearchForTests(lEvent, lBaseMs, lNextMs, lProvenMs, lSteps));
    Assert.IsTrue(lProvenMs > lBaseMs, 'empty schedule proves progress within its budget');
  finally
    Finish(nil);
  end;
end;

type
  THolidayDstTransition = record
    UtcUs, BeforeOffsetUs, AfterOffsetUs: Int64;
  end;

  THolidayDstPlanKind = (hpkDaily, hpkWeekly, hpkDated, hpkTwoHours);

  THolidayDstPlan = record
    Text: string;
    Kind: THolidayDstPlanKind;
    AnchorDay: Int64;
    AnchorMinute, SecondMinute, Weekday: Integer;
  end;

  THolidayDstFilters = record
    Weekdays: Boolean;
    Listed, Holidays: Integer;
    NominalDay, ResolvedDay: Int64;
  end;

function HolidayDstDayOfWeek(const aDay: Int64): Integer;
begin
  Result := DayOfWeek(CronInstantUsToDateTime(aDay * cDayUs)) - 1;
end;

function HolidayDstPlan(const aAnchor: Int64; const aKind: THolidayDstPlanKind): THolidayDstPlan;
var
  lHour, lMinute: Integer;
  lYear, lMonth, lDay: Word;
begin
  Result.Kind := aKind;
  Result.AnchorDay := aAnchor div cDayUs;
  Result.AnchorMinute := (aAnchor mod cDayUs) div cMinuteUs;
  Result.SecondMinute := (Result.AnchorMinute + 60) mod (24 * 60);
  Result.Weekday := HolidayDstDayOfWeek(Result.AnchorDay);
  lHour := Result.AnchorMinute div 60;
  lMinute := Result.AnchorMinute mod 60;
  case aKind of
    hpkDaily: Result.Text := Format('%d %d * * *', [lMinute, lHour]);
    hpkWeekly: Result.Text := Format('%d %d * * %d', [lMinute, lHour, Result.Weekday]);
    hpkDated:
      begin
        DecodeDate(CronInstantUsToDateTime(aAnchor), lYear, lMonth, lDay);
        Result.Text := Format('%d %d %d %d * %d', [lMinute, lHour, lDay, lMonth, lYear]);
      end;
    hpkTwoHours:
      Result.Text := Format('%d %d,%d * * *', [lMinute, lHour, Result.SecondMinute div 60]);
  end;
end;

function HolidayDstReference(const aChange: THolidayDstTransition; const aPlan: THolidayDstPlan;
  const aFilters: THolidayDstFilters; const aSpring: TmaxCronDstSpringPolicy;
  const aFall: TmaxCronDstFallPolicy; const aStart, aEnd: Int64; const aLimit: Integer): TArray<Int64>;
var
  lLocal, lDay, lUtcBefore, lUtcAfter, lFirstLocal, lLastLocal: Int64;
  lMinute, i, lCount: Integer;
  lBeforeValid, lAfterValid, lPlanMatch: Boolean;
  lInstants: TList<Int64>;

  procedure Emit(const aUtc, aActualLocal: Int64);
  var
    lActualDay: Int64;
    lDow: Integer;
  begin
    if (aUtc <= aStart) or (aUtc >= aEnd) then Exit;
    lActualDay := aActualLocal div cDayUs;
    lDow := HolidayDstDayOfWeek(lActualDay);
    if aFilters.Weekdays and ((lDow = 0) or (lDow = 6)) then Exit;
    if (((aFilters.Listed or aFilters.Holidays) and 1) <> 0) and (lActualDay = aFilters.NominalDay) then Exit;
    if (((aFilters.Listed or aFilters.Holidays) and 2) <> 0) and (lActualDay = aFilters.ResolvedDay) then Exit;
    lInstants.Add(aUtc);
  end;

begin
  lFirstLocal := aStart + aChange.BeforeOffsetUs;
  lLastLocal := aEnd + aChange.BeforeOffsetUs;
  if aChange.AfterOffsetUs < aChange.BeforeOffsetUs then
    lFirstLocal := aStart + aChange.AfterOffsetUs
  else
    lLastLocal := aEnd + aChange.AfterOffsetUs;
  lLocal := (lFirstLocal div cMinuteUs) * cMinuteUs;
  lInstants := TList<Int64>.Create;
  try
    while lLocal <= lLastLocal do
    begin
      lDay := lLocal div cDayUs;
      lMinute := (lLocal mod cDayUs) div cMinuteUs;
      lPlanMatch := lMinute = aPlan.AnchorMinute;
      case aPlan.Kind of
        hpkWeekly: lPlanMatch := lPlanMatch and (HolidayDstDayOfWeek(lDay) = aPlan.Weekday);
        hpkDated: lPlanMatch := lPlanMatch and (lDay = aPlan.AnchorDay);
        hpkTwoHours: lPlanMatch := lPlanMatch or (lMinute = aPlan.SecondMinute);
      end;
      if lPlanMatch then
      begin
        // Invert the two observed period offsets independently of MapLocal
        // and the production range walker. Membership in each half decides
        // whether that nominal minute has zero, one, or two real instances.
        lUtcBefore := lLocal - aChange.BeforeOffsetUs;
        lUtcAfter := lLocal - aChange.AfterOffsetUs;
        lBeforeValid := lUtcBefore < aChange.UtcUs;
        lAfterValid := lUtcAfter >= aChange.UtcUs;
        if lBeforeValid or lAfterValid then
        begin
          if lBeforeValid and (not lAfterValid or (aFall <> dfpRunOncePreferSecondInstance)) then
            Emit(lUtcBefore, lLocal);
          if lAfterValid and (not lBeforeValid or (aFall in [dfpRunTwice, dfpRunOncePreferSecondInstance])) then
            Emit(lUtcAfter, lLocal);
        end else if aSpring = dspRunAtNextValidTime then
          Emit(aChange.UtcUs, aChange.UtcUs + aChange.AfterOffsetUs);
      end;
      Inc(lLocal, cMinuteUs);
    end;
    lInstants.Sort;
    Result := nil;
    SetLength(Result, aLimit);
    lCount := 0;
    for i := 0 to lInstants.Count - 1 do
      if (i = 0) or (lInstants[i] <> lInstants[i - 1]) then
      begin
        Result[lCount] := lInstants[i];
        Inc(lCount);
        if lCount = aLimit then Break;
      end;
    SetLength(Result, lCount);
  finally
    lInstants.Free;
  end;
end;

function MatchesHolidayDstRuns(const aRuns: TMaxCronPreviewRuns; const aExpected: TArray<Int64>;
  const aEnd: Int64): Boolean;
var
  i: Integer;
begin
  i := 0;
  while (i < Length(aRuns)) and (aRuns[i].UtcUs < aEnd) do
  begin
    if (i >= Length(aExpected)) or (aRuns[i].UtcUs <> aExpected[i]) then Exit(False);
    Inc(i);
  end;
  Result := i = Length(aExpected);
end;

function MatchesHolidayDstSearch(const aEvent: IMaxCronEvent; const aExpected: TArray<Int64>;
  const aStart, aEnd: Int64; const aLimit: Integer): Boolean;
var
  i: Integer;
  lBaseMs, lDueMs: Int64;
begin
  lBaseMs := aStart div cCronUsPerMs;
  for i := 0 to aLimit - 1 do
  begin
    if FindMaxCronNamedInstantForTests(aEvent, lBaseMs, lDueMs) <> Ord(TFindNextScheduleResult.fnsFound) then
      Exit(i = Length(aExpected));
    if lDueMs >= aEnd div cCronUsPerMs then Exit(i = Length(aExpected));
    if (i >= Length(aExpected)) or (lDueMs * cCronUsPerMs <> aExpected[i]) then Exit(False);
    lBaseMs := lDueMs;
  end;
  Result := Length(aExpected) = aLimit;
end;

function HolidayDstDateText(const aDay: Int64): string;
var
  lYear, lMonth, lDay: Word;
begin
  DecodeDate(CronInstantUsToDateTime(aDay * cDayUs), lYear, lMonth, lDay);
  Result := Format('%.4d-%.2d-%.2d', [lYear, lMonth, lDay]);
end;

function HolidayDstRule(const aDay: Int64): TMaxCronHolidayRule;
var
  lYear, lMonth, lDay: Word;
begin
  DecodeDate(CronInstantUsToDateTime(aDay * cDayUs), lYear, lMonth, lDay);
  Result := TMaxCronHolidayRule.OneOff(lYear, lMonth, lDay, 'DST case');
end;

procedure TTestEventPreview.HolidayDstDifferential;
const
  cZones: array[0..4] of string =
    ('America/Nuuk', 'Europe/Warsaw', 'Australia/Sydney', 'Australia/Lord_Howe', 'Test/SundayGap');
  cLimit = 8;
var
  lZoneName: string;
  lRules: ICronZoneRules;
  lCanonical, lError: string;
  lBefore, lAfter: TCronZonePeriod;
  lChange: THolidayDstTransition;
  lSynthetic: array[0..1] of TZoneChange;
  lCases, lFailures, lInstants, lGapCount, lOverlapCount, lZoneCases: Integer;
  lYearStart, lYearEnd: Int64;

  procedure CheckTransition;
  var
    lEvent: IMaxCronEvent;
    lStart, lEnd, lAnchor: Int64;
    lPlanKind: THolidayDstPlanKind;
    lPlan: THolidayDstPlan;
    lFilters: THolidayDstFilters;
    lSpring: TmaxCronDstSpringPolicy;
    lFall: TmaxCronDstFallPolicy;
    lWeekdays, lListed, lHolidays: Integer;
    lCsv: array[0..3] of string;
    lCalendars: array[0..3] of IMaxCronHolidayCalendar;
    lExpected: TArray<Int64>;
    lUpcoming, lRange: TMaxCronPreviewRuns;
    lUpcomingOk, lRangeOk, lSharedOk: Boolean;
  begin
    lStart := lChange.UtcUs - 12 * cHourUs;
    lEnd := lChange.UtcUs + 8 * cDayUs;
    Assert.IsTrue((lBefore.StartUtcMs < lStart div cCronUsPerMs) and
      (lAfter.EndUtcMs >= lEnd div cCronUsPerMs), 'reference window contains one transition');
    lAnchor := lChange.UtcUs + lChange.BeforeOffsetUs + cMinuteUs;
    if lChange.AfterOffsetUs < lChange.BeforeOffsetUs then
      lAnchor := lChange.UtcUs + lChange.AfterOffsetUs + cMinuteUs;
    lFilters.NominalDay := lAnchor div cDayUs;
    lFilters.ResolvedDay := (lChange.UtcUs + lChange.AfterOffsetUs) div cDayUs;
    lCsv[0] := '';
    lCsv[1] := HolidayDstDateText(lFilters.NominalDay);
    lCsv[2] := HolidayDstDateText(lFilters.ResolvedDay);
    lCsv[3] := lCsv[1] + ',' + lCsv[2];
    lCalendars[1] := TMaxCronHolidays.FromRules('nominal', [HolidayDstRule(lFilters.NominalDay)]);
    lCalendars[2] := TMaxCronHolidays.FromRules('resolved', [HolidayDstRule(lFilters.ResolvedDay)]);
    lCalendars[3] := TMaxCronHolidays.FromRules('both',
      [HolidayDstRule(lFilters.NominalDay), HolidayDstRule(lFilters.ResolvedDay)]);
    Start(lStart);
    try
      lEvent := AddEvent('', lZoneName);
      lEvent.MisfirePolicy := mpCatchUpAll;
      for lPlanKind := Low(THolidayDstPlanKind) to High(THolidayDstPlanKind) do
      begin
        lPlan := HolidayDstPlan(lAnchor, lPlanKind);
        lEvent.Stop;
        lEvent.EventPlan := lPlan.Text;
        for lSpring := Low(TmaxCronDstSpringPolicy) to High(TmaxCronDstSpringPolicy) do
          for lFall := Low(TmaxCronDstFallPolicy) to High(TmaxCronDstFallPolicy) do
            for lWeekdays := 0 to 1 do
              for lListed := 0 to High(lCsv) do
                for lHolidays := 0 to High(lCalendars) do
                begin
                  lFilters.Weekdays := lWeekdays <> 0;
                  lFilters.Listed := lListed;
                  lFilters.Holidays := lHolidays;
                  lExpected := HolidayDstReference(lChange, lPlan, lFilters, lSpring, lFall,
                    lStart, lEnd, cLimit);
                  lEvent.Stop;
                  lEvent.WeekdaysOnly := lFilters.Weekdays;
                  lEvent.ExcludedDatesCsv := lCsv[lListed];
                  lEvent.HolidayCalendar := lCalendars[lHolidays];
                  lEvent.DstSpringPolicy := lSpring;
                  lEvent.DstFallPolicy := lFall;
                  lEvent.Run;
                  lUpcoming := lEvent.GetUpcomingRuns(cLimit);
                  lRange := lEvent.GetRunsBetween(CronInstantUsToDateTime(lStart),
                    CronInstantUsToDateTime(lEnd), cLimit);
                  lUpcomingOk := MatchesHolidayDstRuns(lUpcoming, lExpected, lEnd);
                  lRangeOk := (Length(lRange) = Length(lExpected)) and
                    MatchesHolidayDstRuns(lRange, lExpected, lEnd);
                  lSharedOk := MatchesHolidayDstSearch(lEvent, lExpected, lStart, lEnd, cLimit);
                  Inc(lCases);
                  Inc(lInstants, Length(lExpected));
                  if not (lUpcomingOk and lRangeOk and lSharedOk) then
                  begin
                    Inc(lFailures);
                    if lFailures <= 12 then
                      System.Writeln('HOLIDAY_DST_MISMATCH zone=', lZoneName, ' transition=', lChange.UtcUs,
                        ' plan=', lPlan.Text, ' spring=', Ord(lSpring), ' fall=', Ord(lFall),
                        ' weekdays=', lWeekdays, ' listed=', lListed, ' holidays=', lHolidays,
                        ' expected=', Length(lExpected), ' upcoming=', lUpcomingOk,
                        ' range=', lRangeOk, ' search=', lSharedOk);
                  end;
                end;
      end;
    finally
      Finish(nil);
    end;
  end;

begin
  lCases := 0;
  lFailures := 0;
  lInstants := 0;
  lGapCount := 0;
  lOverlapCount := 0;
  lYearStart := UtcUs(2024, 1, 1, 0, 0) div cCronUsPerMs;
  lYearEnd := UtcUs(2025, 1, 1, 0, 0) div cCronUsPerMs;
  lSynthetic[0].UtcMs := UtcUs(2024, 4, 1, 1, 0) div cCronUsPerMs;
  lSynthetic[0].OffsetMs := -cHourUs div cCronUsPerMs;
  lSynthetic[1].UtcMs := UtcUs(2024, 10, 28, 1, 0) div cCronUsPerMs;
  lSynthetic[1].OffsetMs := -2 * cHourUs div cCronUsPerMs;
  RegisterCronZoneForTests('Test/SundayGap',
    TFakeZoneSource.Create(-2 * cHourUs div cCronUsPerMs, lSynthetic));
  try
    for lZoneName in cZones do
    begin
      Assert.IsTrue(TryResolveCronZone(lZoneName, CronZoneDataRoot, lRules, lCanonical, lError), lError);
      lZoneCases := lCases;
      lBefore := lRules.GetPeriod(lYearStart);
      while lBefore.EndUtcMs < lYearEnd do
      begin
        lAfter := lRules.GetPeriod(lBefore.EndUtcMs);
        Assert.IsTrue(lAfter.EndUtcMs > lBefore.EndUtcMs, 'timezone transition progresses');
        lChange.UtcUs := lBefore.EndUtcMs * cCronUsPerMs;
        lChange.BeforeOffsetUs := lBefore.OffsetMs * cCronUsPerMs;
        lChange.AfterOffsetUs := lAfter.OffsetMs * cCronUsPerMs;
        if lChange.AfterOffsetUs <> lChange.BeforeOffsetUs then
        begin
          if lChange.AfterOffsetUs > lChange.BeforeOffsetUs then Inc(lGapCount)
          else Inc(lOverlapCount);
          CheckTransition;
        end;
        lBefore := lAfter;
      end;
      System.Writeln('HOLIDAY_DST_ZONE ', lZoneName, ' cases=', lCases - lZoneCases);
      Assert.IsTrue(lCases > lZoneCases, 'zone supplied a transition');
    end;
  finally
    ClearCronZonesForTests;
  end;
  System.Writeln('HOLIDAY_DST_CORPUS cases=', lCases, ' gaps=', lGapCount, ' overlaps=', lOverlapCount,
    ' reference_instants=', lInstants, ' mismatches=', lFailures);
  Assert.AreEqual(Length(cZones), lGapCount, 'one spring gap per named or synthetic zone');
  Assert.AreEqual(Length(cZones), lOverlapCount, 'one fall overlap per named or synthetic zone');
  Assert.AreEqual(0, lFailures, 'generated cases disagree with the minute-walking oracle');
end;

function BudgetDay(const aYear, aMonth, aDay: Word): Int64;
begin
  Result := UtcUs(aYear, aMonth, aDay, 0, 0) div cDayUs;
end;

function BudgetCsv(const aFirstDay: Int64; const aCount: Integer; const aStride: Integer = 1): string;
var
  lBuilder: TStringBuilder;
  i: Integer;
begin
  lBuilder := TStringBuilder.Create(aCount * 11);
  try
    for i := 0 to aCount - 1 do
    begin
      if i <> 0 then lBuilder.Append(',');
      lBuilder.Append(HolidayDstDateText(aFirstDay + Int64(i) * aStride));
    end;
    Result := lBuilder.ToString;
  finally
    lBuilder.Free;
  end;
end;

procedure AddBudgetRun(var aRules: TArray<TMaxCronHolidayRule>; const aFirstDay: Int64;
  const aDays: Integer);
var
  lDay: Int64;
  lLeft, lSpan, i: Integer;
begin
  lDay := aFirstDay;
  lLeft := aDays;
  while lLeft > 0 do
  begin
    lSpan := lLeft;
    if lSpan > 366 then lSpan := 366;
    i := Length(aRules);
    SetLength(aRules, i + 1);
    aRules[i] := HolidayDstRule(lDay).WithDays(lSpan);
    Inc(lDay, lSpan);
    Dec(lLeft, lSpan);
  end;
end;

function BudgetCalendar(const aFirstDay: Int64; const aDays: Integer): IMaxCronHolidayCalendar;
var
  lRules: TArray<TMaxCronHolidayRule>;
begin
  AddBudgetRun(lRules, aFirstDay, aDays);
  Result := TMaxCronHolidays.FromRules('budget', lRules);
end;

function BudgetNoonUtc(const aZone: ICronZoneRules; const aDay: Int64): Int64;
var
  lMapping: TCronLocalMapping;
begin
  lMapping := aZone.MapLocal(aDay * cCronMsPerDay + 12 * cHourUs div cCronUsPerMs);
  Assert.IsTrue(lMapping.Kind = clkUnique, 'noon anchor has one UTC instant');
  Result := lMapping.FirstUtcMs * cCronUsPerMs;
end;

procedure TTestEventPreview.StartBudgetCase(const aStartUs: Int64);
begin
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('UTC',
    TCronFixedZoneSource.Create(0))));
  Start(aStartUs);
  SetMaxCronAdmissionHook(nil);
end;

procedure TTestEventPreview.FinishBudgetCase;
begin
  try
    FinishGapCase;
  finally
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

function TTestEventPreview.AssertBudgetDue(const aEvent: IMaxCronEvent; const aBaseUs, aDueUs: Int64;
  const aStepLimit: Integer): Integer;
var
  lDueMs, lProvenMs: Int64;
begin
  Assert.AreEqual(Ord(fnsFound), FindMaxCronNamedSearchForTests(aEvent, aBaseUs div cCronUsPerMs,
    lDueMs, lProvenMs, Result), 'bounded shared search found an eligible due');
  Assert.AreEqual<Int64>(aDueUs, lDueMs * cCronUsPerMs);
  Assert.IsTrue(Result <= aStepLimit, Format('used %d steps, cap %d', [Result, aStepLimit]));
  aEvent.Run;
  Assert.AreEqual<TDateTime>(Wall(aDueUs), aEvent.NextSchedule);
  AssertInstants(aEvent.GetUpcomingRuns(1), [aDueUs], 'upcoming after the excluded run');
  AssertInstants(aEvent.GetRunsBetween(CronInstantUsToDateTime(aBaseUs),
    CronInstantUsToDateTime(aDueUs + cSecondUs)), [aDueUs], 'range after the excluded run');
end;

procedure TTestEventPreview.SearchBudget_R3Warsaw3900;
var
  lEvent: IMaxCronEvent;
  lStartUs: Int64;
begin
  lStartUs := UtcUs(2024, 1, 1, 0, 0);
  StartBudgetCase(lStartUs);
  try
    lEvent := AddEvent('0 12 * * *', 'Europe/Warsaw');
    lEvent.DstSpringPolicy := dspRunAtNextValidTime;
    lEvent.ExcludedDatesCsv := BudgetCsv(lStartUs div cDayUs, 3900);
    AssertBudgetDue(lEvent, lStartUs, UtcUs(2034, 9, 5, 10, 0), 16);
  finally
    FinishBudgetCase;
  end;
end;

procedure TTestEventPreview.SearchBudget_HolidayRange4200;
var
  lEvent: IMaxCronEvent;
  lStartUs: Int64;
begin
  lStartUs := UtcUs(2024, 1, 1, 0, 0);
  StartBudgetCase(lStartUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.HolidayCalendar := BudgetCalendar(lStartUs div cDayUs, 4200);
    AssertBudgetDue(lEvent, lStartUs, lStartUs + 4200 * cDayUs + 12 * cHourUs, 16);
  finally
    FinishBudgetCase;
  end;
end;

procedure TTestEventPreview.SearchBudget_StepsIndependentOfRunLength;
const
  cZones: array[0..1] of string = ('UTC', 'Europe/Warsaw');
  cLengths: array[0..2] of Integer = (100, 4096, 10000);
var
  lZoneName: string;
  lLength, lMinSteps, lMaxSteps, lSteps: Integer;
  lStartUs, lFirstDay: Int64;
  lEvent: IMaxCronEvent;
begin
  lStartUs := UtcUs(2024, 1, 1, 0, 0);
  lFirstDay := lStartUs div cDayUs;
  for lZoneName in cZones do
  begin
    StartBudgetCase(lStartUs);
    try
      lEvent := AddEvent('0 12 * * *', lZoneName);
      lEvent.DstSpringPolicy := dspRunAtNextValidTime;
      lMinSteps := MaxInt;
      lMaxSteps := 0;
      for lLength in cLengths do
      begin
        lEvent.Stop;
        lEvent.HolidayCalendar := BudgetCalendar(lFirstDay, lLength);
        lSteps := AssertBudgetDue(lEvent, lStartUs, BudgetNoonUtc(fZone, lFirstDay + lLength), 16);
        if lSteps < lMinSteps then lMinSteps := lSteps;
        if lSteps > lMaxSteps then lMaxSteps := lSteps;
      end;
      Assert.IsTrue(lMaxSteps - lMinSteps <= 4, 'work stays bounded when the run grows');
    finally
      FinishBudgetCase;
    end;
  end;
end;

procedure TTestEventPreview.SearchBudget_AlternatingSourcesAndWeekends;
const
  cWeeks = 600;
var
  lEvent: IMaxCronEvent;
  lStartUs, lFirstDay: Int64;
  lBuilder: TStringBuilder;
  lRules: TArray<TMaxCronHolidayRule>;
  i, j: Integer;
begin
  lStartUs := UtcUs(2024, 1, 1, 0, 0);
  lFirstDay := lStartUs div cDayUs;
  StartBudgetCase(lStartUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.WeekdaysOnly := True;
    lBuilder := TStringBuilder.Create;
    try
      for i := 0 to cWeeks - 1 do
        if Odd(i) then
          AddBudgetRun(lRules, lFirstDay + i * 7, 5)
        else
          for j := 0 to 4 do
          begin
            if lBuilder.Length <> 0 then lBuilder.Append(',');
            lBuilder.Append(HolidayDstDateText(lFirstDay + i * 7 + j));
          end;
      lEvent.ExcludedDatesCsv := lBuilder.ToString;
    finally
      lBuilder.Free;
    end;
    lEvent.HolidayCalendar := TMaxCronHolidays.FromRules('alternate', lRules);
    AssertBudgetDue(lEvent, lStartUs, lStartUs + cWeeks * 7 * cDayUs + 12 * cHourUs, 16);
  finally
    FinishBudgetCase;
  end;
end;

procedure TTestEventPreview.SearchBudget_OneDayHole;
var
  lEvent: IMaxCronEvent;
  lCalendar: IMaxCronHolidayCalendar;
  lProbe: TProbeHolidayCalendar;
  lStartUs, lHoleUs: Int64;
  lDay: TDateTime;
begin
  lStartUs := UtcUs(2024, 1, 1, 0, 0);
  lHoleUs := UtcUs(2024, 1, 3, 12, 0);
  StartBudgetCase(lStartUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.ExcludedDatesCsv := '2024-01-06,2024-01-02,2024-01-01,2024-01-02,2024-01-04,2024-01-04';
    AssertBudgetDue(lEvent, lStartUs, lHoleUs, 16);

    lEvent.Stop;
    lEvent.ExcludedDatesCsv := '';
    lProbe := TProbeHolidayCalendar.Create(nil);
    lCalendar := lProbe;
    lDay := EncodeDate(2024, 1, 1);
    lProbe.Days := [lDay + 5, lDay + 3, lDay + 3, lDay + 1, lDay, lDay + 1];
    lEvent.HolidayCalendar := lCalendar;
    AssertBudgetDue(lEvent, lStartUs, lHoleUs, 16);
  finally
    FinishBudgetCase;
  end;
end;

procedure TTestEventPreview.SearchBudget_RescuedGapAtRunEnd;
var
  lEvent: IMaxCronEvent;
  lGapUs, lStartUs, lSunday: Int64;
begin
  lGapUs := UtcUs(2024, 4, 1, 1, 0);
  lSunday := BudgetDay(2024, 3, 31);
  lStartUs := (lSunday - 3999) * cDayUs + 2 * cHourUs;
  StartBudgetCase(lStartUs);
  try
    lEvent := AddCrossMidnightGap(lGapUs);
    lEvent.EventPlan := '1 23 * * 0';
    lEvent.WeekdaysOnly := True;
    lEvent.ExcludedDatesCsv := BudgetCsv(lSunday - 3999, 4000);
    AssertBudgetDue(lEvent, lStartUs, lGapUs, 16);
  finally
    FinishBudgetCase;
  end;
end;

procedure TTestEventPreview.Continuation_EmptyScheduleReachesNotFound;
var
  lEvent: IMaxCronEvent;
  lBaseMs, lDueMs, lProvenMs, lStartUs: Int64;
  lStatus, lSteps, i: Integer;
begin
  lStartUs := UtcUs(2024, 1, 1, 0, 0);
  StartBudgetCase(lStartUs);
  try
    lEvent := AddEvent('1 23 * * 0', 'UTC');
    lEvent.WeekdaysOnly := True;
    lBaseMs := lStartUs div cCronUsPerMs;
    for i := 1 to 20 do
    begin
      lStatus := FindMaxCronNamedSearchForTests(lEvent, lBaseMs, lDueMs, lProvenMs, lSteps);
      if lStatus <> Ord(fnsSearchLimitReached) then Break;
      Assert.IsTrue(lProvenMs > lBaseMs, 'each bounded search proves a later point');
      Assert.IsTrue(lSteps <= 8192, 'walk plus speculative budgets stay bounded');
      lBaseMs := lProvenMs;
    end;
    Assert.AreEqual(Ord(fnsNotFound), lStatus, 'finite plan range exhausted');
    lEvent.Run;
    Assert.IsTrue(lEvent.Enabled, 'search limit is not exhaustion');
    for i := 1 to 20 do
    begin
      TickAt(lStartUs + i * cSecondUs);
      if not lEvent.Enabled then Break;
    end;
    Assert.IsFalse(lEvent.Enabled, 'event disabled only after its search finishes');
    Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule, 'exhausted event has no retry marker');
    Assert.AreEqual(0, fCount);
    lEvent.WeekdaysOnly := False;
    Assert.IsTrue(lEvent.Enabled, 'changing exclusions reopens an exhausted event');
    AssertInstants(lEvent.GetUpcomingRuns(1), [UtcUs(2024, 1, 7, 23, 1)], 'new search after changing exclusions');
    lEvent.Stop;
    lEvent.WeekdaysOnly := True;
    Assert.IsFalse(lEvent.Enabled, 'changing exclusions preserves an explicit stop');
    lEvent.ValidTo := Wall(UtcUs(2025, 1, 1, 0, 0));
    Assert.AreEqual(Ord(fnsNotFound), FindMaxCronNamedSearchForTests(lEvent,
      lStartUs div cCronUsPerMs, lDueMs, lProvenMs, lSteps), 'no eligible run before ValidTo');
  finally
    FinishBudgetCase;
  end;
end;

procedure TTestEventPreview.CheckContinuation(const aPreview: Boolean);
const
  cZones: array[0..1] of string = ('UTC', 'Europe/Warsaw');
  cWeeks = 4100;
var
  lZoneName: string;
  lEvent: IMaxCronEvent;
  lFirstDay, lStartUs, lDueUs, lDueMs, lProvenMs, lResumeMs: Int64;
  lSteps: Integer;
begin
  lFirstDay := BudgetDay(2024, 1, 3);
  lStartUs := lFirstDay * cDayUs;
  for lZoneName in cZones do
  begin
    StartBudgetCase(lStartUs);
    try
      lEvent := AddEvent('0 12 * * 3', lZoneName);
      lEvent.DstSpringPolicy := dspRunAtNextValidTime;
      lEvent.ExcludedDatesCsv := BudgetCsv(lFirstDay, cWeeks, 7);
      lDueUs := BudgetNoonUtc(fZone, lFirstDay + cWeeks * 7);
      Assert.AreEqual(Ord(fnsSearchLimitReached),
        FindMaxCronNamedSearchForTests(lEvent, lStartUs div cCronUsPerMs, lDueMs, lProvenMs, lSteps));
      Assert.IsTrue((lProvenMs > lStartUs div cCronUsPerMs) and (lProvenMs < lDueUs div cCronUsPerMs),
        'proven point precedes the eligible Wednesday');
      lResumeMs := lProvenMs;
      Assert.AreEqual(Ord(fnsFound), FindMaxCronNamedSearchForTests(lEvent, lResumeMs, lDueMs, lProvenMs, lSteps));
      Assert.AreEqual<Int64>(lDueUs, lDueMs * cCronUsPerMs);
      lEvent.Run;
      Assert.AreEqual<TDateTime>(Wall(lStartUs + cSecondUs), lEvent.NextSchedule, 'first retry one second later');
      if aPreview then
      begin
        AssertInstants(lEvent.GetUpcomingRuns(1), [lDueUs], 'resolving preview starts at the proven cursor');
        AssertInstants(lEvent.GetRunsBetween(CronInstantUsToDateTime(lStartUs),
          CronInstantUsToDateTime(lDueUs + cSecondUs)), [lDueUs], 'resolving range starts at the proven cursor');
        Assert.AreEqual<TDateTime>(Wall(lStartUs + cSecondUs), lEvent.NextSchedule, 'preview does not move the retry');
      end;
      TickAt(lStartUs + cSecondUs);
      Assert.AreEqual<TDateTime>(Wall(lDueUs), lEvent.NextSchedule, 'scheduler resumes from its stored cursor');
      TickAt(lDueUs);
      Assert.AreEqual(1, fCount);
      Assert.AreEqual<Int64>(lDueUs, fFired[0].UtcUs);
    finally
      FinishBudgetCase;
    end;
  end;
end;

procedure TTestEventPreview.Continuation_ResumesAtCursor;
begin
  CheckContinuation(False);
end;

procedure TTestEventPreview.Preview_DuringContinuation;
begin
  CheckContinuation(True);
end;

procedure TTestEventPreview.CheckContinuationHostChange(const aZone: string;
  const aOldOffsetHours: Integer; const aPulse, aAtDue: Boolean);
const
  cWeeks = 4100;
  cHostId = 'Test/ContinuationHost';
var
  lEvent: IMaxCronEvent;
  lHostSource: ICronZoneRuleSource;
  lChanges: array[0..1] of TZoneChange;
  lDueUs, lStartUs, lDay, lOldOffsetMs, lDueMs, lProvenMs: Int64;
  lRetryWall: TDateTime;
  lSteps: Integer;
begin
  lDay := BudgetDay(2024, 1, 3);
  lStartUs := (lDay - 2) * cDayUs;
  lOldOffsetMs := Int64(aOldOffsetHours) * cHourUs div cCronUsPerMs;
  StartBudgetCase(lStartUs);
  try
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone(cHostId,
      TCronFixedZoneSource.Create(lOldOffsetMs))));
    lEvent := AddEvent('0 12 * * 3', aZone);
    lDueUs := BudgetNoonUtc(fZone, lDay);
    lEvent.ValidFrom := CronInstantUsToDateTime(lDueUs);
    lEvent.ExcludedDatesCsv := BudgetCsv(lDay + 7, cWeeks, 7);
    Assert.AreEqual(Ord(fnsSearchLimitReached), FindMaxCronNamedSearchForTests(lEvent,
      lStartUs div cCronUsPerMs, lDueMs, lProvenMs, lSteps));
    Assert.IsTrue(lProvenMs > lDueUs div cCronUsPerMs, 'old host ruled out the first due');
    lEvent.Run;
    lRetryWall := Wall(lStartUs + cSecondUs);
    Assert.AreEqual<TDateTime>(lRetryWall, lEvent.NextSchedule, 'resolving in the old host');

    if aPulse then
    begin
      lChanges[0].UtcMs := lDueUs div cCronUsPerMs;
      lChanges[0].OffsetMs := 0;
      lChanges[1].UtcMs := lChanges[0].UtcMs + cCronMsPerSecond;
      lChanges[1].OffsetMs := lOldOffsetMs;
      lHostSource := TFakeZoneSource.Create(lOldOffsetMs, lChanges);
    end else
      lHostSource := TCronFixedZoneSource.Create(0);
    // The host can replace its rules while keeping the same ID.
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone(cHostId, lHostSource)));
    Assert.AreEqual(Ord(fnsFound), FindMaxCronNamedSearchForTests(lEvent,
      lStartUs div cCronUsPerMs, lDueMs, lProvenMs, lSteps));
    Assert.AreEqual<Int64>(lDueUs, lDueMs * cCronUsPerMs, 'fresh search in the new host');

    AssertInstants(lEvent.GetUpcomingRuns(1), [lDueUs], 'upcoming preview after host change');
    AssertInstants(lEvent.GetRunsBetween(CronInstantUsToDateTime(lStartUs),
      CronInstantUsToDateTime(lDueUs + cSecondUs)), [lDueUs], 'range preview after host change');
    Assert.AreEqual<TDateTime>(lRetryWall, lEvent.NextSchedule, 'preview leaves the old retry marker');
    if not aAtDue then
    begin
      TickAt(lStartUs + cSecondUs);
      Assert.AreEqual<TDateTime>(Wall(lDueUs), lEvent.NextSchedule, 'retry restarts from the saved base');
    end;
    TickAt(lDueUs);
    Assert.AreEqual(1, fCount, 'first eligible occurrence dispatched');
    Assert.AreEqual<Int64>(lDueUs, fFired[0].UtcUs);
  finally
    FinishBudgetCase;
  end;
end;

procedure TTestEventPreview.Continuation_HostSwitchRestartsPreviewAndDispatch;
begin
  CheckContinuationHostChange('UTC', -1, False, False);
end;

procedure TTestEventPreview.Continuation_HostRulesDifferential;
const
  cZones: array[0..1] of string = ('UTC', 'Europe/Warsaw');
var
  lZone, lFirstFailure: string;
  lHours, lCount, lFailures: Integer;
  lPulse, lAtDue: Boolean;
begin
  lCount := 0;
  lFailures := 0;
  for lZone in cZones do
    for lHours := -2 to -1 do
      for lPulse := False to True do
        for lAtDue := False to True do
        begin
          Inc(lCount);
          try
            CheckContinuationHostChange(lZone, lHours, lPulse, lAtDue);
          except
            on E: Exception do
            begin
              Inc(lFailures);
              if lFirstFailure = '' then
                lFirstFailure := Format('%s, offset %d, pulse %s, direct tick %s. %s',
                  [lZone, lHours, BoolToStr(lPulse, True), BoolToStr(lAtDue, True), E.Message]);
            end;
          end;
        end;
  System.Writeln('CONTINUATION_HOST_CORPUS cases=', lCount, ' mismatches=', lFailures);
  Assert.AreEqual(0, lFailures, lFirstFailure);
end;

procedure TTestEventPreview.Continuation_CursorClearedByRestore;
var
  lEvent: IMaxCronEvent;
  lRow: TMaxCronPersistedEvent;
  lStore: IMaxCronScheduleStore;
  lStartUs, lLateUs, lEarlyDueUs: Int64;
begin
  lStartUs := UtcUs(2024, 1, 1, 0, 0);
  lLateUs := UtcUs(2024, 1, 10, 0, 0);
  lEarlyDueUs := UtcUs(2024, 1, 3, 12, 0);
  StartBudgetCase(lStartUs);
  try
    lStore := TPreviewStore.Create;
    fCron.ScheduleStore := lStore;
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'continuation-restore';
    lRow.Enabled := True;
    lRow.TimeZoneId := 'UTC';
    lRow.EventPlan := '0 12 * * 3';
    lRow.ExcludedDatesCsv := BudgetCsv(lLateUs div cDayUs, 4100, 7);
    lRow.NextSchedule := Wall(lStartUs + cSecondUs);
    lRow.NextScheduleNeedsResolve := True;
    lStore.Save([lRow]);
    Assert.AreEqual(1, fCron.RestoreScheduleState(False,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        // Merge registers a new event before the binder. A later virtual clock
        // here gives that same event a real stale cursor without changing its plan.
        fTimer.JumpWall(lLateUs - lStartUs);
        try
          aEvent.Run;
          Assert.AreEqual<TDateTime>(Wall(lLateUs + cSecondUs), aEvent.NextSchedule, 'binder left a retry');
        finally
          fTimer.JumpWall(lStartUs - lLateUs);
        end;
        aEvent.OnScheduleEvent := Observe;
      end));
    lEvent := fCron.Snapshot[0];
    fZone := CronSystemZoneRules;
    TickAt(lStartUs + cSecondUs);
    Assert.AreEqual<TDateTime>(Wall(lEarlyDueUs), lEvent.NextSchedule, 'restore discarded the binder cursor');
    TickAt(lEarlyDueUs);
    Assert.AreEqual(1, fCount);
    Assert.AreEqual<Int64>(lEarlyDueUs, fFired[0].UtcUs);
  finally
    FinishBudgetCase;
  end;
end;

type
  THolidayRunDates = record
    First: Int64;
    Listed, Holidays: TArray<Boolean>;
    Weekdays: Boolean;
  end;

function HolidayRunReference(const aZone: ICronZoneRules; const aPlan: THolidayDstPlan;
  const aDates: THolidayRunDates; const aSpring: TmaxCronDstSpringPolicy;
  const aFall: TmaxCronDstFallPolicy; const aStart, aEnd: Int64; const aLimit: Integer): TArray<Int64>;
var
  lPeriods: TList<TCronZonePeriod>;
  lPeriod: TCronZonePeriod;
  lInstants: TList<Int64>;
  lDay, lLastDay, lFromMs, lToMs: Int64;
  i, lCount: Integer;

  procedure Emit(const aUtcUs, aLocalUs: Int64);
  var
    lActualDay, lIndex: Int64;
    lWeekday: Integer;
  begin
    if (aUtcUs <= aStart) or (aUtcUs >= aEnd) then Exit;
    lActualDay := aLocalUs div cDayUs;
    lWeekday := HolidayDstDayOfWeek(lActualDay);
    if aDates.Weekdays and ((lWeekday = 0) or (lWeekday = 6)) then Exit;
    lIndex := lActualDay - aDates.First;
    if (lIndex >= 0) and (lIndex < Length(aDates.Listed)) and
      (aDates.Listed[lIndex] or aDates.Holidays[lIndex]) then Exit;
    lInstants.Add(aUtcUs);
  end;

  procedure ResolveMinute(const aLocalUs: Int64);
  var
    lLocalMs, lCandidateMs, lFirstMs, lLastMs, lBoundaryMs, lOffsetMs: Int64;
    lZonePeriod: TCronZonePeriod;
    j: Integer;
  begin
    lLocalMs := aLocalUs div cCronUsPerMs;
    lFirstMs := High(Int64);
    lLastMs := Low(Int64);
    for lZonePeriod in lPeriods do
    begin
      lCandidateMs := lLocalMs - lZonePeriod.OffsetMs;
      if (lCandidateMs < lZonePeriod.StartUtcMs) or (lCandidateMs >= lZonePeriod.EndUtcMs) then Continue;
      if lCandidateMs < lFirstMs then lFirstMs := lCandidateMs;
      if lCandidateMs > lLastMs then lLastMs := lCandidateMs;
    end;
    if lFirstMs <> High(Int64) then
    begin
      if (lFirstMs = lLastMs) or (aFall <> dfpRunOncePreferSecondInstance) then
        Emit(lFirstMs * cCronUsPerMs, aLocalUs);
      if (lFirstMs <> lLastMs) and (aFall in [dfpRunTwice, dfpRunOncePreferSecondInstance]) then
        Emit(lLastMs * cCronUsPerMs, aLocalUs);
    end else if aSpring = dspRunAtNextValidTime then
      for j := lPeriods.Count - 1 downto 1 do
      begin
        lBoundaryMs := lPeriods[j].StartUtcMs;
        lOffsetMs := lPeriods[j].OffsetMs;
        if (lLocalMs - lPeriods[j - 1].OffsetMs >= lBoundaryMs) and
          (lLocalMs - lOffsetMs < lBoundaryMs) then
        begin
          Emit(lBoundaryMs * cCronUsPerMs, (lBoundaryMs + lOffsetMs) * cCronUsPerMs);
          Break;
        end;
      end;
  end;

begin
  lFromMs := aStart div cCronUsPerMs - 2 * cCronZoneMaxAbsOffsetMs;
  lToMs := aEnd div cCronUsPerMs + 2 * cCronZoneMaxAbsOffsetMs;
  lPeriods := TList<TCronZonePeriod>.Create;
  try
    lInstants := TList<Int64>.Create;
    try
      lPeriod := aZone.GetPeriod(lFromMs);
      lPeriods.Add(lPeriod);
      while lPeriod.EndUtcMs < lToMs do
      begin
        lPeriod := aZone.GetPeriod(lPeriod.EndUtcMs);
        lPeriods.Add(lPeriod);
      end;
      lDay := lFromMs div cCronMsPerDay;
      lLastDay := lToMs div cCronMsPerDay;
      while lDay <= lLastDay do
      begin
        if (aPlan.Kind <> hpkWeekly) or (HolidayDstDayOfWeek(lDay) = aPlan.Weekday) then
        begin
          ResolveMinute(lDay * cDayUs + aPlan.AnchorMinute * cMinuteUs);
          if aPlan.Kind = hpkTwoHours then
            ResolveMinute(lDay * cDayUs + aPlan.SecondMinute * cMinuteUs);
        end;
        Inc(lDay);
      end;
      lInstants.Sort;
      Result := nil;
      SetLength(Result, aLimit);
      lCount := 0;
      for i := 0 to lInstants.Count - 1 do
        if (i = 0) or (lInstants[i] <> lInstants[i - 1]) then
        begin
          Result[lCount] := lInstants[i];
          Inc(lCount);
          if lCount = aLimit then Break;
        end;
      SetLength(Result, lCount);
    finally
      lInstants.Free;
    end;
  finally
    lPeriods.Free;
  end;
end;

procedure BuildHolidayRunInputs(var aDates: THolidayRunDates; const aLength, aSource: Integer;
  const aHole: Boolean; out aCsv: string; out aCalendar: IMaxCronHolidayCalendar);
var
  i, lRunStart: Integer;
  lBuilder: TStringBuilder;
  lRules: TArray<TMaxCronHolidayRule>;
begin
  SetLength(aDates.Listed, aLength);
  SetLength(aDates.Holidays, aLength);
  for i := 0 to aLength - 1 do
  begin
    aDates.Listed[i] := (aSource = 0) or ((aSource = 2) and (i < aLength div 2 + 3)) or
      ((aSource = 3) and not Odd(i));
    aDates.Holidays[i] := (aSource = 1) or ((aSource = 2) and (i >= aLength div 2)) or
      ((aSource = 3) and Odd(i));
  end;
  if aHole then
  begin
    aDates.Listed[aLength div 2] := False;
    aDates.Holidays[aLength div 2] := False;
  end;
  lBuilder := TStringBuilder.Create(aLength * 11);
  try
    for i := aLength - 1 downto 0 do
      if aDates.Listed[i] then
      begin
        if lBuilder.Length <> 0 then lBuilder.Append(',');
        lBuilder.Append(HolidayDstDateText(aDates.First + i));
      end;
    aCsv := lBuilder.ToString;
  finally
    lBuilder.Free;
  end;
  lRunStart := -1;
  for i := 0 to aLength do
    if (i < aLength) and aDates.Holidays[i] then
    begin
      if lRunStart < 0 then lRunStart := i;
    end else if lRunStart >= 0 then
    begin
      AddBudgetRun(lRules, aDates.First + lRunStart, i - lRunStart);
      lRunStart := -1;
    end;
  aCalendar := nil;
  if Length(lRules) <> 0 then aCalendar := TMaxCronHolidays.FromRules('long-run', lRules);
end;

procedure TTestEventPreview.HolidayLongRunDifferential;
const
  cZones: array[0..4] of string =
    ('UTC', 'Europe/Warsaw', 'America/Nuuk', 'Australia/Lord_Howe', 'Test/SundayGap');
  cLengths: array[0..7] of Integer = (1, 3900, 4094, 4095, 4096, 4097, 4200, 10000);
  cLimit = 8;
var
  lZoneName, lCanonical, lError: string;
  lRules: ICronZoneRules;
  lTransitions: array[0..1] of TZoneChange;
  lBefore, lAfter: TCronZonePeriod;
  lGap, lFold, lStartMs, lEndMs, lEndDay, lFriday, lOther: Int64;
  lZoneIndex, i, lSource, lCases, lFailures, lInstants, lFound, lLimits, lTerminal, lMaxSteps: Integer;
  lPlanKind: THolidayDstPlanKind;
  lFoldCase: Boolean;
  lBoundedCases, lBoundedTerminal: Integer;

  procedure CheckCase(const aLength: Integer);
  var
    lEvent: IMaxCronEvent;
    lDates: THolidayRunDates;
    lPlan: THolidayDstPlan;
    lSpring: TmaxCronDstSpringPolicy;
    lFall, lLastFall: TmaxCronDstFallPolicy;
    lCalendar: IMaxCronHolidayCalendar;
    lCsv: string;
    lExpected: TArray<Int64>;
    lUpcoming, lRange: TMaxCronPreviewRuns;
    lBaseUs, lEndUs, lAnchor, lDueMs, lProvenMs: Int64;
    lSteps, lStatus: Integer;
    lOk, lHookOk: Boolean;
  begin
    lDates.First := lEndDay - aLength;
    lDates.Weekdays := Odd(i + lZoneIndex);
    BuildHolidayRunInputs(lDates, aLength, lSource, i in [3, 7], lCsv, lCalendar);
    lBaseUs := lDates.First * cDayUs - cSecondUs -
      lRules.GetPeriod(lDates.First * cCronMsPerDay).OffsetMs * cCronUsPerMs;
    lEndUs := (lEndDay + 21) * cDayUs;
    lAnchor := lGap;
    if lFoldCase then
    begin
      lAnchor := lFold;
      if (lZoneName = 'Test/SundayGap') and (i = 6) then Inc(lAnchor, 30 * cMinuteUs);
    end;
    case lPlanKind of
      hpkDated: lPlan := HolidayDstPlan(lEndDay * cDayUs + 12 * cHourUs, hpkDaily);
      hpkWeekly: lPlan := HolidayDstPlan(lEndDay * cDayUs + (lAnchor mod cDayUs), hpkWeekly);
    else
      lPlan := HolidayDstPlan(lAnchor, lPlanKind);
    end;

    StartBudgetCase(lBaseUs);
    try
      lEvent := AddEvent(lPlan.Text, lZoneName);
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.WeekdaysOnly := lDates.Weekdays;
      lEvent.ExcludedDatesCsv := lCsv;
      lEvent.HolidayCalendar := lCalendar;
      lLastFall := dfpRunOnce;
      if lFoldCase then lLastFall := High(TmaxCronDstFallPolicy);
      for lSpring := Low(TmaxCronDstSpringPolicy) to High(TmaxCronDstSpringPolicy) do
        for lFall := Low(TmaxCronDstFallPolicy) to lLastFall do
        begin
          lEvent.Stop;
          lEvent.DstSpringPolicy := lSpring;
          lEvent.DstFallPolicy := lFall;
          lExpected := HolidayRunReference(lRules, lPlan, lDates, lSpring, lFall, lBaseUs, lEndUs, cLimit);
          lStatus := FindMaxCronNamedSearchForTests(lEvent, lBaseUs div cCronUsPerMs, lDueMs, lProvenMs, lSteps);
          case lStatus of
            Ord(fnsFound): Inc(lFound);
            Ord(fnsNotFound): Inc(lTerminal);
            Ord(fnsSearchLimitReached): Inc(lLimits);
          end;
          if lSteps > lMaxSteps then lMaxSteps := lSteps;
          if Length(lExpected) <> 0 then
            lHookOk := (lStatus = Ord(fnsFound)) and (lDueMs * cCronUsPerMs = lExpected[0]) and (lSteps <= 64)
          else
            case lStatus of
              Ord(fnsFound): lHookOk := lDueMs * cCronUsPerMs >= lEndUs;
              Ord(fnsSearchLimitReached): lHookOk := lProvenMs > lBaseUs div cCronUsPerMs;
              Ord(fnsNotFound): lHookOk := True;
            else
              lHookOk := False;
            end;
          lEvent.Run;
          lUpcoming := lEvent.GetUpcomingRuns(cLimit);
          lRange := lEvent.GetRunsBetween(CronInstantUsToDateTime(lBaseUs), CronInstantUsToDateTime(lEndUs), cLimit);
          lOk := lHookOk and MatchesHolidayDstRuns(lUpcoming, lExpected, lEndUs) and
            (Length(lRange) = Length(lExpected)) and MatchesHolidayDstRuns(lRange, lExpected, lEndUs) and
            MatchesHolidayDstSearch(lEvent, lExpected, lBaseUs, lEndUs, cLimit);
          if Length(lExpected) = 0 then
          begin
            // The same finite window with an explicit end must prove exhaustion.
            Inc(lBoundedCases);
            lEvent.Stop;
            lEvent.ValidTo := CronMsToDateTime(lEndUs div cCronUsPerMs - 1);
            if FindMaxCronNamedSearchForTests(lEvent, lBaseUs div cCronUsPerMs,
              lDueMs, lProvenMs, lSteps) = Ord(fnsNotFound) then
              Inc(lBoundedTerminal)
            else
              lOk := False;
            lEvent.ValidTo := 0;
          end;
          Inc(lCases);
          Inc(lInstants, Length(lExpected));
          if not lOk then
          begin
            Inc(lFailures);
            System.Writeln('HOLIDAY_LONG_MISMATCH zone=', lZoneName, ' days=', aLength, ' plan=', lPlan.Text,
              ' source=', lSource, ' spring=', Ord(lSpring), ' fall=', Ord(lFall), ' weekdays=', lDates.Weekdays,
              ' end=', lEndDay, ' found_status=', lStatus, ' steps=', lSteps, ' expected=', Length(lExpected));
          end;
        end;
    finally
      try
        Finish(nil);
      finally
        SetCronSystemTimeZoneForTests(nil);
      end;
    end;
  end;

begin
  lCases := 0;
  lFailures := 0;
  lInstants := 0;
  lFound := 0;
  lTerminal := 0;
  lLimits := 0;
  lBoundedCases := 0;
  lBoundedTerminal := 0;
  lMaxSteps := 0;
  lStartMs := UtcUs(2024, 1, 1, 0, 0) div cCronUsPerMs;
  lEndMs := UtcUs(2025, 1, 1, 0, 0) div cCronUsPerMs;
  lFriday := BudgetDay(2035, 5, 4);
  lOther := BudgetDay(2035, 6, 13);
  lTransitions[0].UtcMs := UtcUs(2024, 4, 1, 1, 0) div cCronUsPerMs;
  lTransitions[0].OffsetMs := -cHourUs div cCronUsPerMs;
  lTransitions[1].UtcMs := UtcUs(2024, 10, 28, 1, 30) div cCronUsPerMs;
  lTransitions[1].OffsetMs := -2 * cHourUs div cCronUsPerMs;
  for lZoneIndex := Low(cZones) to High(cZones) do
  begin
    lZoneName := cZones[lZoneIndex];
    if lZoneName = 'Test/SundayGap' then
      RegisterCronZoneForTests(lZoneName, TFakeZoneSource.Create(-2 * cHourUs div cCronUsPerMs, lTransitions));
    try
      Assert.IsTrue(TryResolveCronZone(lZoneName, CronZoneDataRoot, lRules, lCanonical, lError), lError);
      lGap := UtcUs(2035, 5, 4, 12, 0);
      lFold := lGap;
      lBefore := lRules.GetPeriod(lStartMs);
      while lBefore.EndUtcMs < lEndMs do
      begin
        lAfter := lRules.GetPeriod(lBefore.EndUtcMs);
        if lAfter.OffsetMs > lBefore.OffsetMs then
          lGap := (lBefore.EndUtcMs + lBefore.OffsetMs) * cCronUsPerMs + cMinuteUs
        else
          lFold := (lBefore.EndUtcMs + lAfter.OffsetMs) * cCronUsPerMs + cMinuteUs;
        lBefore := lAfter;
      end;
      for i := Low(cLengths) to High(cLengths) do
      begin
        lSource := (i + lZoneIndex) mod 4;
        if cLengths[i] = 10000 then lSource := 1;
        lPlanKind := THolidayDstPlanKind((i + lZoneIndex) mod 4);
        lFoldCase := (i mod 4 = 2) and (lZoneIndex <> 0);
        case i mod 4 of
          0: lEndDay := lGap div cDayUs;
          1: lEndDay := lFriday;
          2: lEndDay := lFold div cDayUs;
        else
          lEndDay := lOther;
        end;
        if (lZoneName = 'Test/SundayGap') and lFoldCase then
        begin
          lPlanKind := hpkTwoHours;
          if i = 6 then Inc(lEndDay);
        end;
        if (i mod 4 = 0) and ((lZoneName = 'America/Nuuk') or (lZoneName = 'Test/SundayGap')) then
          Inc(lEndDay);
        CheckCase(cLengths[i]);
      end;
    finally
      ClearCronZonesForTests;
    end;
  end;
  System.Writeln('HOLIDAY_LONG_CORPUS cases=', lCases, ' reference_instants=', lInstants,
    ' found=', lFound, ' limits=', lLimits, ' terminal=', lTerminal, ' max_steps=', lMaxSteps,
    ' mismatches=', lFailures);
  System.Writeln('HOLIDAY_LONG_BOUNDED cases=', lBoundedCases, ' terminal=', lBoundedTerminal);
  Assert.IsTrue(lCases > 0);
  Assert.IsTrue(lBoundedCases > 0);
  Assert.AreEqual(0, lFailures, 'multi-year exclusion corpus disagrees with the day-walking oracle');
end;


end.
