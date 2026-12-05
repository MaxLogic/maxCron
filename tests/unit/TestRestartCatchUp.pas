unit TestRestartCatchUp;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, DateUtils, Generics.Collections, SyncObjs, SysUtils,
  {$ELSE}
  System.Classes, System.DateUtils, System.Generics.Collections, System.SyncObjs, System.SysUtils,
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.TimeZone, maxCron.Plan, TestZoneFakes, TestEnvironment;

type
  TRestartStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fStates: TArray<TMaxCronPersistedEvent>;
    fAfterSave: TThreadProcedure;
  public
    property AfterSave: TThreadProcedure read fAfterSave write fAfterSave;
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  TIntervalReferenceZone = record
    TransitionMs, BeforeMs, AfterMs: Int64;
  end;

  TIntervalReferenceState = record
    DeadlineMs, WakeMs, ThroughMs: Int64;
    Enabled: Boolean;
  end;

  TIntervalReferenceCase = record
    Zone: TIntervalReferenceZone;
    StartMs, FromMs, ToMs: Int64;
    FromDate, ToDate: TDateTime;
    PeriodMs, PhaseUs, Limit: Integer;
    Mode: TmaxCronIntervalMode;
    Policy: TmaxCronMisfirePolicy;
    ExplicitCatchUp: Boolean;
    Passes: TArray<Int64>;
  end;

  TIntervalSavedPosition = record
    State: TArray<TMaxCronPersistedEvent>;
    UtcUs: Int64;
    FirstUnsettled: Integer;
  end;

  TIntervalEditWait = (iewInline, iewMain, iewSerial, iewCoalesce, iewPermit, iewWorker);
  TIntervalCheckpointKind = (ickBefore, ickInFlight, ickSettled, ickLegacy);
  TIntervalBatchEdit = (ibeNone, ibeDisable, ibeValidTo, ibeValidFrom, ibeInterval, ibeCron, ibeStop, ibeDelete, ibeEnable, ibeReenable, ibeSamePlan, ibeRun, ibeInsideReset, ibeWiden);

  [TestFixture]
  TTestRestartCatchUp = class
  private
    fNow, fMono, fBase: Int64;
    fCron: TmaxCron;
    fEvent: IMaxCronEvent;
    fStore: IMaxCronScheduleStore;
    procedure Start;
    procedure Finish;
    function Saved: TMaxCronPersistedEvent;
    procedure Advance(const aDelta: Int64);
    procedure SetIntervalScenarioClock(const aCase: TIntervalReferenceCase; const aMs: Int64);
    procedure CheckSubMsCheckpoint(const aPhaseUs, aWakeOffsetUs: Integer;
      const aMode: TmaxCronIntervalMode; const aPolicy: TmaxCronMisfirePolicy; const aAfterPass: Boolean);
    procedure CheckRestoreJitter(const aSkew, aOffset: Integer; const aPosition: TIntervalCheckpointKind;
      const aMode: TmaxCronIntervalMode; const aPolicy: TmaxCronMisfirePolicy);
    procedure CheckProjectedValidityMillisecond(const aStepUs: Integer);
    function CaptureSteppedPosition(const aCron: TmaxCron; const aStore: IMaxCronScheduleStore;
      const aFirstUnsettled: Integer): TIntervalSavedPosition;
    procedure CheckIntervalBatchEdit(const aSize, aPosition: Integer; const aEdit: TIntervalBatchEdit;
      const aMode: TmaxCronIntervalMode; const aPolicy: TmaxCronMisfirePolicy; const aWait: TIntervalEditWait = iewInline;
      const aExpires: Boolean = True);
    procedure CheckRevocationCase(const aEdit: TIntervalBatchEdit; const aMode: TmaxCronIntervalMode;
      const aPolicy: TmaxCronMisfirePolicy; const aLimit: Integer; const aExpires: Boolean;
      const aExample: Integer = 0);
    procedure CheckReplayCollision(const aEngine: string; const aOffsetChange: Boolean);
    procedure CheckReservedWake(const aRefund: Boolean);
    procedure CheckStartedRevocation;
    procedure RunRevocationExamples(const aEngine: string; const aExample: Integer);
    procedure CheckSerializedFollower(const aEngine: string; const aRateLimited: Boolean);
    procedure CheckIntervalCheckpointCase(const aCase: TIntervalReferenceCase; const aContext: string);
    procedure PlainRestore(const aEngine: string);
    procedure CoherentSaveClockProperty(const aEngine: string);
    procedure SaveWideClockProperty(const aEngine: string);
    procedure SaveWideLegacyClockProperty(const aEngine: string);
    function MeasureSerializedRunNowSave(const aFollowers: Integer; const aDrainCallbacks: Boolean): Int64;
    function MeasureFixedRateUnsettledHeadTicks(const aTickCount: Integer): Int64;
    procedure MeasureSaveEligibilityRetryWork(const aInitialTicks, aRetryAppends: Integer;
      out aCounts: TMaxCronSaveEligibilityCountsForTests; out aRow: TMaxCronPersistedEvent);
    procedure MeasureFixedDelaySaveEligibilityRetryWork(const aInitialCycles, aRetryCycles: Integer;
      out aCounts: TMaxCronSaveEligibilityCountsForTests; out aRow, aFreshRow: TMaxCronPersistedEvent);
    function StartWorkerTickAt(const aTarget: TmaxCron; const aUtcUs: Int64): TThread;
    procedure RestoreCronLimitAndRun(const aCronPlan: string; const aReplaceInBinder: Boolean;
      out aRestoredCount: Integer; out aFinalPerformed: UInt64; out aFinalEnabled: Boolean);
  public
    [Test] procedure LedgerPrefixAndStaleTickets;
    [Test] procedure SavedDispatchWindow;
    [Test] procedure AutomaticDisableIntent;
    [Test] procedure RetryOutcomes;
    [Test] procedure IntervalCheckpoints;
    [Test] procedure RestoreAndBinder;
    [Test] procedure ReplacementBinderFailurePreservesEvents;
    [Test] procedure ReplacementRestoreAfterShutdownSkipsBinder;
    [TestCase('Replace', '1')]
    [TestCase('Merge', '0')]
    procedure RestoreConcurrentDelete(const aReplace: Integer);
    [Test] procedure RestoreAutomaticReplay;
    [Test] procedure GeneratedPlainRestore;
    [Test] procedure IntervalRestoreMatrix;
    [Test] procedure LegacyAndDisabledRoundTrip;
    [Test] procedure PolicyLiveDifferential;
    [Test] procedure ConcurrentAndSerializedCrashWindows;
    [Test] procedure QueuedAndAbandonedWindows;
    [Test] procedure QuiescentEquivalence;
    [Test] procedure UtcOverlapCheckpoint;
    [TestCase('Plan', '0')]
    [TestCase('Duplicate', '1')]
    [TestCase('Zone', '2')]
    procedure InvalidReplacementPreservesEvents(const aInvalidRow: Integer);
    [Test] procedure SaveSkipsUnnamedEvent;
    [TestCase('Replace', '1')]
    [TestCase('Merge', '0')]
    procedure RestoreSkipsLegacyUnnamedRow(const aReplace: Integer);
    [Test] procedure StoppedCronHistory;
    [Test] procedure ExpiredIntervalHistory;
    [TestCase('Backward', '0')]
    [TestCase('ForwardAmbiguous', '1')]
    procedure LegacyFoldNextDue(const aCase: Integer);
    [Test] procedure IntervalBatchCrashWindow;
    [Test] procedure CheckpointBoundaryRepresentations;
    [Test] procedure IntervalBatchDispatchFailure;
    [Test] procedure RunCheckpointUsesSearchBase;
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure IntervalProjectionPrefix(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure LegacyTwoRestarts(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure PositiveFiniteFold(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure PositiveIntervalOutcomes(const aEngine: string);
    [TestCase('FoldLower_scan', 'scan,1')]
    [TestCase('FoldLower_heap', 'heap,1')]
    [TestCase('FoldLower_shadow', 'shadow,1')]
    [TestCase('FoldExpiry_scan', 'scan,2')]
    [TestCase('FoldExpiry_heap', 'heap,2')]
    [TestCase('FoldExpiry_shadow', 'shadow,2')]
    [TestCase('FoldCheckpoints_scan', 'scan,3')]
    [TestCase('FoldCheckpoints_heap', 'heap,3')]
    [TestCase('FoldCheckpoints_shadow', 'shadow,3')]
    [TestCase('GapFireOnce_scan', 'scan,4')]
    [TestCase('GapFireOnce_heap', 'heap,4')]
    [TestCase('GapFireOnce_shadow', 'shadow,4')]
    [TestCase('GapCatchUp_scan', 'scan,5')]
    [TestCase('GapCatchUp_heap', 'heap,5')]
    [TestCase('GapCatchUp_shadow', 'shadow,5')]
    [TestCase('FoldLowerFireOnce_scan', 'scan,6')]
    [TestCase('FoldLowerFireOnce_heap', 'heap,6')]
    [TestCase('FoldLowerFireOnce_shadow', 'shadow,6')]
    procedure IntervalHistorical(const aEngine: string; const aExample: Integer);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ReviewEnabledFollower(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure RejectedRateFollower(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ReservedCapacityParksWake(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ReviewResetCheckpoint(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ActiveResetInsideStart(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ExpiredWidenedValidity(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ReplayCollision(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure OffsetPhaseCollision(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ReviewExpiredPlanRestore(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ReviewResetExecutionLimit(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure IntervalRevocationPositions(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure IntervalExpiryDisable(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure IntervalCheckpointPositions(const aEngine: string);
    [TestCase('scan', 'scan')]
    [TestCase('heap', 'heap')]
    [TestCase('shadow', 'shadow')]
    procedure ClockJumpRestartProperty(const aEngine: string);
    [Test] procedure DetachedJournalJsonRoundTrip;
    [Test] procedure DetachedJournalSecondSaveAndPostRestoreRevocation;
    [Test] procedure DetachedJournalValidationAndLegacyFallback;
    [Test] procedure SerializedDetachedReplayScaling;
    [Test] procedure ExpiringCoalescingJournalScaling;
    [Test] procedure SerializedRunNowSaveScaling;
    [Test] procedure FixedRateUnsettledHeadTickScaling;
    [Test] procedure LiveSerializeCoalesceReplayZeroLeak;
    [Test] procedure RetainedHandlePreservesNextScheduleAfterDeleteAndFree;
    [Test] procedure HeapContinuationRebuildInterleaving;
    [Test] procedure SaveEligibilityRetryScalingAndAlignment;
    [Test] procedure FixedDelaySaveEligibilityRetryScaling;
    [Test] procedure StageIntervalEligibilityRevalidationAndCleanup;
    [Test] procedure OccurrenceLedgerInvariantsAcrossTransitions;
    [Test] procedure AdmissionDecisionAndReserveLimitTable;
    [Test] procedure ExecutionLimitPreservedAcrossPlanReplaceAndRestart;
    [Test] procedure HeadTakeoverPreservesActiveDetachedFollowerAndIgnoresNonDetached;
    [Test] procedure PausedDetachedJournalRestoreReplaysOnResume;
  end;

implementation

uses
  System.Diagnostics,
  {$IFDEF FPC}
  Math,
  {$ELSE}
  System.IOUtils, System.Math,
  {$ENDIF}
  {$IFDEF LINUX}
    {$IFNDEF FPC}Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron.Store.Json, TestChildMain, TestChildProcess;

procedure RecordOccurrence(const aList: TList<Int64>; const aCron: Boolean);
var
  lUtcUs, lMonoUs: Int64;
begin
  Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs), 'real callback ticket identity');
  if aCron then aList.Add(lUtcUs) else aList.Add(lMonoUs);
end;

procedure AssertRecordedDelivery(const aLive, aReplay: TList<Int64>;
  const aIntervalUs: Int64; const aCron, aFixedDelay: Boolean; const aContext: string);
var
  lLiveId, lReplayId: Int64;
  lMatch: Integer;
  lFound: Boolean;
begin
  lMatch := 0;
  for lLiveId in aLive do
  begin
    lFound := False;
    while lMatch < aReplay.Count do
    begin
      lReplayId := aReplay[lMatch]; Inc(lMatch);
      // Match recorded dispatch tickets, never an inferred replay grid.
      // A restored interval can be conservatively rephased by flooring or
      // sampling latency; match each rate instance to a distinct callback
      // within its preceding interval. Fixed-delay has one outstanding run.
      if aCron then lFound := lReplayId = lLiveId
      else lFound := (lReplayId <= lLiveId) and
        (aFixedDelay or (lReplayId > lLiveId - aIntervalUs));
      if lFound then Break;
    end;
    Assert.IsTrue(lFound, aContext + ' missing callback identity ' + IntToStr(lLiveId));
  end;
  Assert.IsTrue(aReplay.Count >= aLive.Count, aContext + ' at least once');
end;

procedure TRestartStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  fStates := Copy(aEvents);
  if Assigned(fAfterSave) then fAfterSave();
end;

function TRestartStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(fStates);
  Result := True;
end;

procedure TTestRestartCatchUp.Start;
begin
  fBase := CronDateTimeToInstantUs(EncodeDateTime(2026, 11, 21, 10, 0, 0, 0));
  fNow := fBase;
  fMono := 100000000;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('restart UTC host', TCronFixedZoneSource.Create(0))));
  SetMaxCronUtcClockHook(function: Int64 begin Result := fNow; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := fNow; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMono; end);
  fStore := TRestartStore.Create;
  fCron := TmaxCron.Create(ctPortable);
  fCron.ScheduleStore := fStore;
  fEvent := fCron.Add('restart');
  fEvent.TimeZoneId := 'UTC';
  fEvent.EventPlan := '* * * * * * * 0';
  fEvent.InvokeMode := imMainThread;
end;

procedure TTestRestartCatchUp.Finish;
begin
  SetMaxCronBeforeDispatchHook(nil);
  SetMaxCronBeforeSaveEventHook(nil);
  SetMaxCronSaveEligibilityEvalHook(nil);
  fEvent := nil;
  FreeAndNil(fCron);
  fStore := nil;
  SetMaxCronUtcClockHook(nil);
  SetMaxCronWallClockHook(nil);
  SetMaxCronMonotonicClockHook(nil);
  SetCronSystemTimeZoneForTests(nil);
end;

function TTestRestartCatchUp.Saved: TMaxCronPersistedEvent;
var
  lStates: TArray<TMaxCronPersistedEvent>;
begin
  Assert.AreEqual(1, fCron.SaveScheduleState);
  Assert.IsTrue(fStore.TryLoad(lStates));
  Result := lStates[0];
end;

procedure TTestRestartCatchUp.Advance(const aDelta: Int64);
begin
  Inc(fNow, aDelta);
  Inc(fMono, aDelta);
  fCron.TickAtUtcUs(fNow);
end;

procedure TTestRestartCatchUp.LedgerPrefixAndStaleTickets;
var
  lA, lB, lOld: UInt64;
begin
  Start;
  try
    // Synthetic ledger instants precede the live unfinished occurrence.
    // R2 save bounds must not certify the fixture's unprocessed one-second due.
    fEvent.EventPlan := '0 0 1 1 * 2027 0 0';
    fEvent.Run;
    ResetMaxCronLedgerForTests(fEvent, fBase);
    lA := OpenMaxCronSettleTicketForTests(fEvent, fBase + 1000000);
    lB := OpenMaxCronSettleTicketForTests(fEvent, fBase + 2000000);
    SettleMaxCronTicketForTests(fEvent, lB);
    Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(Saved.CompletedThrough), 'B cannot cover A');
    MarkMaxCronSettledForTests(fEvent, fBase + 3000000);
    SettleMaxCronTicketForTests(fEvent, lA);
    Assert.AreEqual<Int64>(fBase + 3000000, CronDateTimeToInstantUs(Saved.CompletedThrough), 'drain prefix and mark');
    SettleMaxCronTicketForTests(fEvent, lA);
    SettleMaxCronTicketForTests(fEvent, 0);
    lOld := OpenMaxCronSettleTicketForTests(fEvent, fBase + 9000000);
    ResetMaxCronLedgerForTests(fEvent, fBase);
    SettleMaxCronTicketForTests(fEvent, lOld);
    Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(Saved.CompletedThrough), 'stale after reset');
    lA := OpenMaxCronSettleTicketForTests(fEvent, fBase + 2000000);
    lB := OpenMaxCronSettleTicketForTests(fEvent, fBase + 1000000);
    SettleMaxCronTicketForTests(fEvent, lA);
    SettleMaxCronTicketForTests(fEvent, lB);
    Assert.AreEqual<Int64>(fBase + 2000000, CronDateTimeToInstantUs(Saved.CompletedThrough), 'monotone through decrease');
    lA := OpenMaxCronSettleTicketForTests(fEvent, fBase + 3000000);
    lB := OpenMaxCronSettleTicketForTests(fEvent, fBase + 3000000);
    SettleMaxCronTicketForTests(fEvent, lB);
    Assert.AreEqual<Int64>(fBase + 2000000, CronDateTimeToInstantUs(Saved.CompletedThrough), 'equal-through open prefix');
    SettleMaxCronTicketForTests(fEvent, lA);
    Assert.AreEqual<Int64>(fBase + 3000000, CronDateTimeToInstantUs(Saved.CompletedThrough));
    lA := OpenMaxCronSettleTicketForTests(fEvent, 0, True);
    Inc(fNow, 4000123);
    SettleMaxCronTicketForTests(fEvent, lA);
    Assert.AreEqual<Int64>(fBase + 4000000, CronDateTimeToInstantUs(Saved.CompletedThrough), 'fixed-delay UTC floor ms');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.SavedDispatchWindow;
var
  lBefore, lInside: TMaxCronPersistedEvent;
  lCalls: Integer;
begin
  Start;
  try
    lCalls := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCalls);
        lInside := Saved;
      end;
    fEvent.Run;
    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode) begin lBefore := Saved; end);
    Advance(1000000);
    Assert.AreEqual(1, lCalls);
    Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(lBefore.CompletedThrough), 'W1 open');
    Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(lInside.CompletedThrough), 'W3 running');
    Assert.AreEqual<UInt64>(0, lInside.NumOfExecutionsPerformed, 'checkpoint execution count excludes running callback');
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(Saved.CompletedThrough), 'W4 settled');
    Assert.AreEqual<UInt64>(1, Saved.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.AutomaticDisableIntent;
const
  cEngines: array[0..2] of string = ('scan', 'heap', 'shadow');
var
  lEngine: string;
  lSavedEngine: TTestEnvSnapshot;
  lKind, lStop: Integer;
  lState: TMaxCronPersistedEvent;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    for lEngine in cEngines do for lKind := 0 to 2 do for lStop := 0 to 1 do
    begin
      SetTestEnvironmentVariable('MAXCRON_ENGINE', lEngine);
      Start;
      try
        case lKind of
          0: fEvent.EventPlan := '0 10 21 11 * 2026 1 0';
          1: fEvent.ValidTo := CronInstantUsToDateTime(fBase + 1000000);
          2: fEvent.EventPlan := '* * * * * * * 1';
        end;
        fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin end;
        fEvent.Run;
        SetMaxCronBeforeDispatchHook(
          procedure(const aMode: TmaxCronInvokeMode)
          begin
            if lStop = 1 then fEvent.Stop;
            lState := Saved;
          end);
        Advance(1000000);
        Assert.AreEqual(lStop = 0, lState.Enabled, lEngine + ' save intent kind=' + IntToStr(lKind));
        Assert.AreEqual<UInt64>(0, lState.NumOfExecutionsPerformed, 'W1 count');
        if lKind = 2 then Advance(1000000);
        Assert.IsFalse(Saved.Enabled, 'settled exhausted or explicit stop');
      finally
        Finish;
      end;
    end;
  finally
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

procedure TTestRestartCatchUp.RetryOutcomes;
var
  lCalls, lDead: Integer;
begin
  Start;
  try
    lCalls := 0;
    lDead := 0;
    fEvent.RetryMaxAttempts := 2;
    fEvent.RetryInitialDelayMs := 0;
    fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin Inc(lCalls); raise Exception.Create('expected retry'); end;
    fEvent.OnDeadLetterProc := procedure(aSender: IMaxCronEvent;
      const aError: string; const aAttempts: Integer) begin Inc(lDead); end;
    fEvent.Run;
    Advance(1000000);
    Assert.AreEqual(3, lCalls);
    Assert.AreEqual(1, lDead);
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(Saved.CompletedThrough), 'dead letter settles');
    fEvent.OnScheduleProc := nil;
    Advance(1000000);
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(Saved.CompletedThrough), 'no callbacks settles');
    fEvent.MisfirePolicy := mpSkip;
    Advance(10000000);
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(Saved.CompletedThrough), 'late skip marks pass');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.IntervalCheckpoints;
var
  lInside: TMaxCronPersistedEvent;
  lDelay: Integer;
begin
  for lDelay := 0 to 1 do
  begin
    Start;
    try
      if lDelay = 0 then fEvent.EventPlan := '@every 100ms'
      else fEvent.EventPlan := '@every 100ms fixed-delay';
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
        begin lInside := Saved; Inc(fNow, 200123); Inc(fMono, 200123); end;
      fEvent.Run;
      Advance(100000);
      Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(lInside.CompletedThrough), 'interval in flight');
      if lDelay = 0 then
        Assert.AreEqual<Int64>(fBase + 100000, CronDateTimeToInstantUs(Saved.CompletedThrough), 'rate due')
      else
        Assert.AreEqual<Int64>(fBase + 300000, CronDateTimeToInstantUs(Saved.CompletedThrough), 'delay completion');
    finally
      Finish;
    end;
  end;
end;

procedure TTestRestartCatchUp.RestoreAndBinder;
var
  lRestored: TmaxCron;
  lCalls, lBound: Integer;
  lStates: TArray<TMaxCronPersistedEvent>;
  lRaised: Boolean;
begin
  Start;
  lRestored := nil;
  try
    fEvent.EventPlan := '*/15 * * * *';
    fEvent.Run;
    Saved;
    fStore.TryLoad(lStates);
    lStates[0].NextSchedule := CronInstantUsToDateTime(fBase + 3600000000);
    fStore.Save(lStates);
    Inc(fNow, 2850000000);
    lCalls := 0;
    lBound := 0;
    lRestored := TmaxCron.Create(ctPortable);
    lRestored.ScheduleStore := fStore;
    lRestored.DefaultMisfireCatchUpLimit := 3;
    lRestored.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        Assert.IsFalse(aEvent.Enabled, 'binder precedes enabling');
        Inc(lBound);
        aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end;
      end);
    Assert.AreEqual(1, lBound, 'binder invoked');
    lRestored.TickAtUtcUs(fNow);
    Assert.AreEqual(3, lCalls, 'E3 ignores a later saved NextSchedule');
    Assert.AreEqual<Int64>(fBase + 3600000000,
      CronDateTimeToInstantUs(lRestored.Snapshot[0].NextSchedule));
    lRestored.Clear;
    lRaised := False;
    try
      lRestored.RestoreScheduleState(False,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin raise Exception.Create('binder failure'); end);
    except
      on E: Exception do lRaised := E.Message = 'binder failure';
    end;
    Assert.IsTrue(lRaised, 'binder exception propagates');
    Assert.IsFalse(lRestored.Snapshot[0].Enabled, 'throwing binder leaves event disabled');
    lRestored.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin aEvent.EventPlan := '0 * * * *'; end);
    Assert.AreEqual<Int64>(fBase + 3600000000,
      CronDateTimeToInstantUs(lRestored.Snapshot[0].NextSchedule), 'binder plan applies before search');
  finally
    lRestored.Free;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.ReplacementBinderFailurePreservesEvents;
var
  lOther, lFirstBound, lSecondBound: IMaxCronEvent;
  lFirst, lSecond, lThird: TMaxCronPersistedEvent;
  lEvents: TArray<IMaxCronEvent>;
  lBeforeFirst, lBeforeOther: TDateTime;
  lError: string;
  lBinderCalls, lCallbackCalls: Integer;
begin
  Start;
  try
    fEvent.Run;
    lOther := fCron.Add('other');
    lOther.EventPlan := '@every 2s';
    lOther.Run;
    lBeforeFirst := fEvent.NextSchedule;
    lBeforeOther := lOther.NextSchedule;
    lFirst := Default(TMaxCronPersistedEvent);
    lFirst.Name := 'first';
    lFirst.EventPlan := '@every 1s';
    lFirst.Enabled := True;
    lFirst.InvokeMode := imMainThread;
    lSecond := lFirst;
    lSecond.Name := 'second';
    lThird := lFirst;
    lThird.Name := 'third';
    fStore.Save([lFirst, lSecond, lThird]);
    lError := '';
    lBinderCalls := 0;
    lCallbackCalls := 0;
    try
      fCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          Inc(lBinderCalls);
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              if aSender = aEvent then Inc(lCallbackCalls);
            end;
          if aState.Name = 'second' then
          begin
            lSecondBound := aEvent;
            raise EInvalidOp.Create('second binder rejected configuration');
          end;
          lFirstBound := aEvent;
        end);
    except
      on E: EInvalidOp do lError := E.Message;
    end;
    Assert.AreEqual('second binder rejected configuration', lError);
    Assert.AreEqual(2, lBinderCalls);
    Assert.IsTrue(fEvent.Enabled and lOther.Enabled, 'both incumbents stay enabled');
    lEvents := fCron.Snapshot;
    Assert.AreEqual<NativeInt>(2, Length(lEvents));
    Assert.IsTrue((lEvents[0] = fEvent) and (lEvents[1] = lOther), 'only the incumbents are registered');
    Assert.AreEqual<TDateTime>(lBeforeFirst, fEvent.NextSchedule);
    Assert.AreEqual<TDateTime>(lBeforeOther, lOther.NextSchedule);
    Assert.IsFalse(lFirstBound.Enabled or lSecondBound.Enabled);
    Assert.IsFalse(Assigned(lFirstBound.OnScheduleProc) or Assigned(lSecondBound.OnScheduleProc),
      'discard releases callbacks even when the binder kept event handles');
    Advance(1000000);
    Assert.AreEqual(0, lCallbackCalls, 'discarded interval did not dispatch');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.ReplacementRestoreAfterShutdownSkipsBinder;
var
  lState: TMaxCronPersistedEvent;
  lError: string;
  lBinderCalls: Integer;
begin
  Start;
  try
    lState := Default(TMaxCronPersistedEvent);
    lState.Name := 'incoming';
    lState.EventPlan := '@every 1s';
    lState.Enabled := True;
    fStore.Save([lState]);
    Assert.IsTrue(fCron.Shutdown(5000));
    lError := '';
    lBinderCalls := 0;
    try
      fCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          Inc(lBinderCalls);
        end);
    except
      on E: Exception do lError := E.Message;
    end;
    Assert.AreEqual('Scheduler is shut down', lError);
    Assert.AreEqual(0, lBinderCalls, 'shutdown rejects replacement before calling the binder');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.RestoreConcurrentDelete(const aReplace: Integer);
var
  lFirst, lSecond: TMaxCronPersistedEvent;
  lDeletedEvent, lSecondBound: IMaxCronEvent;
  lThread: TThread;
  lDone: TEvent;
  lRemoved: Boolean;
  lRestoredCount: Integer;
  lEvents: TArray<IMaxCronEvent>;
begin
  Start;
  lThread := nil;
  lDone := TEvent.Create;
  try
    lFirst := Default(TMaxCronPersistedEvent);
    lFirst.Name := 'first';
    lFirst.EventPlan := '@every 1s';
    lFirst.Enabled := True;
    lSecond := lFirst;
    lSecond.Name := 'second';
    fStore.Save([lFirst, lSecond]);
    lRemoved := False;
    lRestoredCount := fCron.RestoreScheduleState(aReplace = 1,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        if aState.Name = 'second' then lSecondBound := aEvent;
        if ((aReplace = 1) and (aState.Name = 'first')) or
          ((aReplace = 0) and (aState.Name = 'second')) then
        begin
          lThread := TThread.CreateAnonymousThread(
            procedure
            var
              lEvent: IMaxCronEvent;
            begin
              try
                for lEvent in fCron.Snapshot do
                  if lEvent.Name = 'second' then lDeletedEvent := lEvent;
                lRemoved := fCron.Delete('second');
              finally
                lDone.SetEvent;
              end;
            end);
          lThread.FreeOnTerminate := False;
          lThread.Start;
          Assert.IsTrue(lDone.WaitFor(5000) = TWaitResult.wrSignaled, 'deletion completes while binder runs');
        end;
      end);
    lEvents := fCron.Snapshot;
    if lRemoved then
    begin
      Assert.IsTrue(lDeletedEvent <> nil);
      Assert.IsFalse(lDeletedEvent.Enabled, 'a successfully deleted event must stay disabled');
    end;
    if aReplace = 1 then
    begin
      Assert.IsFalse(lRemoved, 'replacement rows are invisible until publication');
      Assert.AreEqual<NativeInt>(2, Length(lEvents));
      Assert.AreEqual<NativeInt>(Length(lEvents), lRestoredCount);
      Assert.IsTrue(lEvents[1] = lSecondBound);
      Assert.IsTrue(lSecondBound.Enabled);
      Assert.IsTrue(fCron.Delete(lSecondBound), 'deletion wins after publication');
      Assert.IsFalse(lSecondBound.Enabled);
    end else begin
      Assert.IsTrue(lRemoved, 'merge binder still runs on a registered event');
      Assert.IsTrue(lDeletedEvent = lSecondBound);
      Assert.AreEqual<NativeInt>(2, Length(lEvents), 'one incumbent and one restored row');
      Assert.AreEqual(1, lRestoredCount, 'do not count a row deleted during binding');
    end;
  finally
    lThread.Free;
    lDone.Free;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.RestoreAutomaticReplay;
const
  cEngines: array[0..2] of string = ('scan', 'heap', 'shadow');
var
  lEngine: string;
  lSavedEngine: TTestEnvSnapshot;
  lKind, lStop, lWindow, lCalls: Integer;
  lCapture: IMaxCronScheduleStore;
  lRestored: TmaxCron;
  lState: TMaxCronPersistedEvent;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    for lEngine in cEngines do for lKind := 0 to 2 do
      for lStop := 0 to 1 do for lWindow := 0 to 1 do
    begin
      SetTestEnvironmentVariable('MAXCRON_ENGINE', lEngine);
      Start;
      lRestored := nil;
      try
        lCapture := TRestartStore.Create;
        case lKind of
          0: fEvent.EventPlan := '0 10 21 11 * 2026 1 0';
          1: fEvent.ValidTo := CronInstantUsToDateTime(fBase + 1000000);
          2: fEvent.EventPlan := '* * * * * * * 1';
        end;
        fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin
            if lWindow = 1 then
            begin
              if lStop = 1 then fEvent.Enabled := False;
              lState := Saved;
            end;
          end;
        fEvent.Run;
        SetMaxCronBeforeDispatchHook(procedure(const aMode: TmaxCronInvokeMode)
          begin
            if lWindow = 0 then
            begin
              if lStop = 1 then fEvent.Stop;
              lState := Saved;
            end;
          end);
        Advance(1000000);
        SetMaxCronBeforeDispatchHook(nil);
        lCapture.Save([lState]);
        Assert.AreEqual<UInt64>(0, lState.NumOfExecutionsPerformed, 'P6-01 count at both windows');
        lCalls := 0;
        lRestored := TmaxCron.Create(ctPortable);
        lRestored.ScheduleStore := lCapture;
        lRestored.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end; end);
        lRestored.TickAtUtcUs(fNow);
        Assert.AreEqual(1 - lStop, lCalls, lEngine + ' automatic replay kind=' + IntToStr(lKind));
        Inc(fNow, 1000000);
        lRestored.TickAtUtcUs(fNow);
        Assert.IsFalse(lRestored.Snapshot[0].Enabled, 'normal exhaustion after replay');
      finally
        lRestored.Free;
        lCapture := nil;
        Finish;
      end;
    end;
  finally
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

procedure TTestRestartCatchUp.GeneratedPlainRestore;
const
  cEngines: array[0..2] of string = ('scan', 'heap', 'shadow');
var
  lEngine: string;
  lSavedEngine: TTestEnvSnapshot;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    for lEngine in cEngines do
    begin
      SetTestEnvironmentVariable('MAXCRON_ENGINE', lEngine);
      PlainRestore(lEngine);
    end;
  finally
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

procedure TTestRestartCatchUp.PlainRestore(const aEngine: string);
const
  cPlans: array[0..7] of string = ('* * * * * * * 0', '* * * * *', '0 * * * *',
    '0 0 * * *', '*/15 * * * *', '0 9 * * 1-5', '0 0 L * *', '0 9 15W * *');
  cOffsets: array[0..6] of Int64 = (-1000, -1, 0, 1, 999, 1000, 1001);
var
  lPlan: TCronSchedulePlan;
  lState: TMaxCronPersistedEvent;
  lDates: TDates;
  lRestored: TmaxCron;
  lPolicy: TmaxCronMisfirePolicy;
  lExpected: TArray<Int64>;
  lActual: TList<Int64>;
  lStart, lEnd, lCheckMs, lNowMs, lNextMs, lDueMs: Int64;
  lSeed: UInt64;
  lP, lN, lLimit, lExpectedCount, lPass, i, lRows: Integer;
begin
  Start;
  lPlan := TCronSchedulePlan.Create;
  lActual := TList<Int64>.Create;
  lRows := 0;
  lSeed := 20261117;
  try
    for lP := 0 to High(cPlans) do for lPolicy := mpSkip to mpCatchUpAll do
      for lLimit := 1 to 3 do for lN := 0 to High(cOffsets) do
    begin
      if lLimit = 2 then Continue;
      lSeed := (lSeed * 1664525 + 1013904223) and $FFFFFFFF;
      lCheckMs := fBase div 1000 + Int64(lSeed mod 86400) * 1000 + cOffsets[lN];
      {$IFDEF MAXCRON_LONG_TESTS}
      lNowMs := lCheckMs + Int64(lSeed mod 259201) * 1000;
      {$ELSE}
      lNowMs := lCheckMs + Int64(lSeed mod 121) * 1000;
      {$ENDIF}
      lPlan.Parse(cPlans[lP]);
      lStart := (CronFloorDiv(lCheckMs, 1000) + 1) * 1000;
      lEnd := lNowMs + 1;
      lPlan.GetOccurrencesBetween(CronMsToDateTime(lStart),
        CronMsToDateTime(lEnd), lDates, 300000);
      lExpected := nil;
      if lPolicy = mpCatchUpAll then
      begin
        SetLength(lExpected, Length(lDates));
        for i := 0 to High(lDates) do lExpected[i] := CronDateTimeToMs(lDates[i]);
      end else if Length(lDates) > 0 then
        if (lPolicy = mpFireOnceNow) or (lNowMs - CronDateTimeToMs(lDates[0]) < 1000) then
          lExpected := [CronDateTimeToMs(lDates[0])];
      lState := Default(TMaxCronPersistedEvent);
      lState.Dialect := cdMaxCron;
      lState.Name := 'generated'; lState.EventPlan := cPlans[lP]; lState.Enabled := True;
      lState.TimeZoneId := 'UTC'; lState.InvokeMode := imMainThread; lState.MisfirePolicy := mpDefault;
      lState.CompletedThrough := CronMsToDateTime(lCheckMs);
      // An intentionally wrong future saved due makes the checkpoint path observable.
      lState.NextSchedule := CronMsToDateTime(lNowMs + 86400000);
      fStore.Save([lState]);
      fNow := lNowMs * 1000;
      lActual.Clear;
      lRestored := TmaxCron.Create(ctPortable);
      try
        lRestored.ScheduleStore := fStore;
        lRestored.DefaultMisfirePolicy := lPolicy;
        lRestored.DefaultMisfireCatchUpLimit := lLimit;
        lRestored.RestoreScheduleState;
        lRestored.Snapshot[0].OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin lActual.Add(CronDateTimeToMs(aSender.LastExecution)); end;
        // Distinct pass keys with a fixed due window; catch-up drains bounded work.
        lPass := 0;
        repeat
          lExpectedCount := lActual.Count;
          lRestored.TickAtUtcUs(fNow);
          Assert.IsTrue(lActual.Count - lExpectedCount <= lLimit, 'per-pass limit');
          Inc(lPass);
          lDueMs := CronDateTimeToMs(lRestored.Snapshot[0].NextSchedule);
          if (lDueMs > lNowMs) or (lPolicy <> mpCatchUpAll) then Break;
          // TickAtUtcUs is one explicit pass; production clock pacing is separate.
          Assert.IsTrue(lPass < 300001, 'catch-up terminates');
        until False;
        Assert.AreEqual(Length(lExpected), lActual.Count,
          Format('seed=20261117 plan=%s policy=%d L=%d C=%d now=%d',
          [cPlans[lP], Ord(lPolicy), lLimit, lCheckMs, lNowMs]));
        for i := 0 to High(lExpected) do Assert.AreEqual<Int64>(lExpected[i], lActual[i], 'fire identity');
        lNextMs := lNowMs;
        if lPolicy = mpCatchUpAll then
        begin
          lNextMs := lCheckMs;
          if Length(lExpected) > 0 then lNextMs := lExpected[High(lExpected)];
        end;
        Assert.IsTrue(lPlan.FindNextScheduleDate(CronMsToDateTime(lNextMs), lState.NextSchedule));
        Assert.AreEqual<Int64>(CronDateTimeToMs(lState.NextSchedule), lDueMs, 'next independent query');
        Inc(lRows);
      finally
        lRestored.Free;
      end;
    end;
    System.WriteLn('RESTART_REFERENCE engine=', aEngine, ' rows=', lRows, ' seed=20261117');
  finally
    lActual.Free;
    lPlan.Free;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.IntervalRestoreMatrix;
const
  cIntervals: array[0..2] of Integer = (1, 100, 5000);
  cDeltas: array[0..5] of Int64 = (-12300000, -5000000, -1, 0, 2000000, 60000000);
var
  lState: TMaxCronPersistedEvent;
  lRestored: TmaxCron;
  lInterval, lDelta, lDelay: Integer;
  lDue, lIntervalUs: Int64;
begin
  Start;
  try
    for lInterval := 0 to High(cIntervals) do for lDelta := 0 to High(cDeltas) do
      for lDelay := 0 to 1 do
    begin
      lState := Default(TMaxCronPersistedEvent);
      lState.Name := 'interval';
      lState.Enabled := True;
      lState.TimeZoneId := 'UTC';
      lState.EventPlan := '@every ' + IntToStr(cIntervals[lInterval]) + 'ms';
      if lDelay = 1 then lState.EventPlan := lState.EventPlan + ' fixed-delay';
      lState.CompletedThrough := CronInstantUsToDateTime(fNow + cDeltas[lDelta]);
      lState.NextSchedule := CronInstantUsToDateTime(fNow + 900000000);
      fStore.Save([lState]);
      lIntervalUs := Int64(cIntervals[lInterval]) * 1000;
      lDue := CronDateTimeToInstantUs(lState.CompletedThrough) + lIntervalUs;
      if lDue > fNow + lIntervalUs then lDue := fNow + lIntervalUs;
      lRestored := TmaxCron.Create(ctPortable);
      try
        lRestored.ScheduleStore := fStore;
        lRestored.RestoreScheduleState;
        Assert.AreEqual<Int64>(lDue div 1000, CronDateTimeToMs(lRestored.Snapshot[0].NextSchedule), 'R4 projection');
      finally
        lRestored.Free;
      end;
    end;
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.LegacyAndDisabledRoundTrip;
var
  lState, lSaved: TMaxCronPersistedEvent;
  lStates: TArray<TMaxCronPersistedEvent>;
  lRestored: TmaxCron;
  lVariant: Integer;
  lBits: UInt64;
begin
  Start;
  try
    for lVariant := 0 to 3 do
    begin
      lState := Default(TMaxCronPersistedEvent);
      lState.Dialect := cdMaxCron;
      lState.Name := 'legacy'; lState.TimeZoneId := 'UTC'; lState.Enabled := lVariant <> 2;
      lState.EventPlan := '* * * * * * * 0';
      lState.NextSchedule := CronInstantUsToDateTime(fBase + 1000000);
      if lVariant = 1 then lState.CompletedThrough := -1;
      if lVariant = 2 then lState.CompletedThrough := CronInstantUsToDateTime(fBase - 999000);
      if lVariant = 3 then
      begin
        lBits := $7FF8000000000000;
        Move(lBits, lState.CompletedThrough, SizeOf(lBits));
      end;
      lState.NextScheduleNeedsResolve := lVariant = 1;
      fStore.Save([lState]);
      lRestored := TmaxCron.Create(ctPortable);
      try
        lRestored.ScheduleStore := fStore;
        lRestored.RestoreScheduleState;
        if lVariant <> 2 then
          Assert.AreEqual<TDateTime>(lState.NextSchedule, lRestored.Snapshot[0].NextSchedule);
        lRestored.SaveScheduleState;
        fStore.TryLoad(lStates);
        lSaved := lStates[0];
        Assert.AreEqual(lState.NextScheduleNeedsResolve, lSaved.NextScheduleNeedsResolve, 'legacy needs-resolve state');
        if lVariant = 2 then
          Assert.AreEqual<TDateTime>(lState.CompletedThrough, lSaved.CompletedThrough, 'P3 disabled checkpoint');
      finally
        lRestored.Free;
      end;
    end;
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.PolicyLiveDifferential;
const
  cEngines: array[0..2] of string = ('scan', 'heap', 'shadow');
var
  lState: TMaxCronPersistedEvent;
  lRestored: TmaxCron;
  lPolicy: TmaxCronMisfirePolicy;
  lA, lB: TList<Int64>;
  lCallback: TmaxCronNotifyProc;
  lVariant, i: Integer;
  lEngine: string;
  lSavedEngine: TTestEnvSnapshot;
  lGap: Int64;
begin
  lA := TList<Int64>.Create;
  lB := TList<Int64>.Create;
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    for lEngine in cEngines do for lVariant := 0 to 10 do for lPolicy := mpSkip to mpCatchUpAll do
    begin
      SetTestEnvironmentVariable('MAXCRON_ENGINE', lEngine);
      Start;
      lRestored := nil;
      try
        lA.Clear; lB.Clear;
        fEvent.EventPlan := '* * * * *';
        fEvent.MisfirePolicy := lPolicy;
        lGap := 120000000;
        case lVariant of
          0: fEvent.TimeZoneId := 'UTC+05:30';
          1: fEvent.WeekdaysOnly := True;
          2: fEvent.ExcludedDatesCsv := '2026-11-21';
          3: begin fEvent.BlackoutStartTime := EncodeTime(22,0,0,0);
               fEvent.BlackoutEndTime := EncodeTime(10,2,0,0); end;
          4: begin fEvent.ValidFrom := CronInstantUsToDateTime(fBase + 60000000);
               fEvent.ValidTo := CronInstantUsToDateTime(fBase + 180000000); end;
          5: fEvent.TimeZoneId := 'UTC-08:00';
          6..9:
            begin
              SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('restart fall', FakeZoneSource(0))));
              fNow := ZoneMs(2026, 10, 25, 0, 29) * 1000;
              fEvent.TimeZoneId := 'LOCAL';
              fEvent.DstFallPolicy := TmaxCronDstFallPolicy(lVariant - 6);
              fEvent.EventPlan := '30 2 * * *';
              lGap := 7200000000;
            end;
          10:
            begin
              SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('restart spring', FakeZoneSource(0))));
              fNow := ZoneMs(2026, 3, 29, 0, 59) * 1000;
              fEvent.TimeZoneId := 'LOCAL';
              fEvent.DstSpringPolicy := dspRunAtNextValidTime;
              fEvent.EventPlan := '30 2 * * *';
              lGap := 120000000;
            end;
        end;
        fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin lA.Add(CronDateTimeToMs(aSender.LastExecution)); end;
        fEvent.Run;
        lState := Saved;
        Inc(fNow, lGap);
        lRestored := TmaxCron.Create(ctPortable);
        lRestored.ScheduleStore := fStore;
        lCallback := procedure(aSender: IMaxCronEvent)
          begin lB.Add(CronDateTimeToMs(aSender.LastExecution)); end;
        lRestored.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := lCallback; end);
        for i := 0 to 9 do
        begin
          fCron.TickAtUtcUs(fNow);
          lRestored.TickAtUtcUs(fNow);
          Assert.AreEqual<TDateTime>(fEvent.NextSchedule, lRestored.Snapshot[0].NextSchedule, 'R2 next');
          Inc(fNow, 1000000);
        end;
        Assert.AreEqual(lA.Count, lB.Count, 'R2 counts');
        for i := 0 to lA.Count - 1 do Assert.AreEqual<Int64>(lA[i], lB[i], 'R2 identities');
      finally
        lRestored.Free;
        Finish;
      end;
    end;
  finally
    // The binder captures lCallback in the callback's shared capture frame.
    // Break that reference cycle before releasing the captured lists.
    lCallback := nil;
    RestoreTestEnvironmentVariable(lSavedEngine);
    lA.Free; lB.Free;
  end;
end;

procedure TTestRestartCatchUp.ConcurrentAndSerializedCrashWindows;
var
  lStarted, lRelease, lSecond: TEvent;
  lMode: TmaxCronOverlapMode;
  lCalls: Integer;
  lState: TMaxCronPersistedEvent;
  lDeadline: UInt64;
begin
  lStarted := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lSecond := TEvent.Create(nil, True, False, '');
  try
    for lMode := omAllowOverlap to omSerializeCoalesce do
    begin
      Start;
      try
        lCalls := 0;
        lStarted.ResetEvent; lRelease.ResetEvent; lSecond.ResetEvent;
        fEvent.OverlapMode := lMode;
        fEvent.InvokeMode := imThread;
        fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin
            if TInterlocked.Increment(lCalls) = 1 then
            begin
              lStarted.SetEvent;
              if lRelease.WaitFor(5000) <> wrSignaled then raise Exception.Create('release timeout');
            end else lSecond.SetEvent;
          end;
        fEvent.Run;
        Advance(1000000);
        Assert.IsTrue(lStarted.WaitFor(2000) = wrSignaled, 'first callback entered');
        Advance(1000000);
        Advance(1000000);
        if lMode = omAllowOverlap then
          Assert.IsTrue(lSecond.WaitFor(2000) = wrSignaled, 'later callback finished before A');
        lState := Saved;
        Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(lState.CompletedThrough), 'W6-W8 prefix holds');
        Assert.AreEqual<UInt64>(0, lState.NumOfExecutionsPerformed, 'replay capacity covers unsettled suffix');
        lRelease.SetEvent;
        Assert.IsTrue(fCron.Shutdown(5000, spWait), 'callbacks drained');
        lDeadline := TThread.GetTickCount64 + 2000;
        while (CronDateTimeToInstantUs(Saved.CompletedThrough) < fBase + 3000000) and
          (TThread.GetTickCount64 < lDeadline) do TThread.Sleep(1);
        Assert.AreEqual<Int64>(fBase + 3000000, CronDateTimeToInstantUs(Saved.CompletedThrough), 'settled suffix drains');
        if lMode = omSkipIfRunning then Assert.AreEqual(1, lCalls)
        else if lMode = omSerializeCoalesce then Assert.AreEqual(2, lCalls)
        else Assert.AreEqual(3, lCalls);
      finally
        lRelease.SetEvent;
        Finish;
      end;
    end;
  finally
    lStarted.Free; lRelease.Free; lSecond.Free;
  end;
end;

procedure TTestRestartCatchUp.QueuedAndAbandonedWindows;
var
  lWorker: TThread;
  lTickDone: TEvent;
  lRaised: Boolean;
  lCalls, lVariant: Integer;
  lState: TMaxCronPersistedEvent;
  lRestored: TmaxCron;
  lCapture: IMaxCronScheduleStore;
begin
  for lVariant := 0 to 2 do
  begin
    Start;
    lRestored := nil;
    try
      lCalls := 0;
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end;
      fEvent.Run;
      Inc(fNow, 1000000); Inc(fMono, 1000000);
      lTickDone := TEvent.Create(nil, True, False, '');
      lWorker := TThread.CreateAnonymousThread(procedure
        begin
          try fCron.TickAtUtcUs(fNow); finally lTickDone.SetEvent; end;
        end);
      lWorker.FreeOnTerminate := False;
      lWorker.Start;
      Assert.IsTrue(lTickDone.WaitFor(2000) = wrSignaled, 'worker tick complete without pumping');
      Assert.AreEqual(0, lCalls, 'queued main-thread callback unpumped');
      Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(Saved.CompletedThrough), 'W2 open');
      if lVariant = 1 then
      begin
        fCron.GlobalMaxConcurrentCallbacks := 1;
        Assert.IsTrue(fCron.Shutdown(0, spWait), 'queue has not acquired event execution');
      end;
      if lVariant = 2 then
        SetMaxCronBeforeQueuedAcquireHook(procedure(const aEvent: IMaxCronEvent)
          begin raise Exception.Create('abandoned queued acquisition'); end);
      CheckSynchronize(0);
      lWorker.WaitFor;
      lWorker.Free;
      lTickDone.Free;
      SetMaxCronBeforeQueuedAcquireHook(nil);
      if lVariant = 0 then
      begin
        Assert.AreEqual(1, lCalls);
        Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(Saved.CompletedThrough));
      end else begin
        Assert.AreEqual(0, lCalls);
        lState := Saved;
        Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(lState.CompletedThrough), 'W12 abandoned stays open');
        lCapture := TRestartStore.Create;
        lCapture.Save([lState]);
        lRestored := TmaxCron.Create(ctPortable);
        lRestored.ScheduleStore := lCapture;
        lRestored.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end; end);
        lRestored.TickAtUtcUs(fNow);
        Assert.AreEqual(1, lCalls, 'abandoned callback replays');
      end;
    finally
      SetMaxCronBeforeQueuedAcquireHook(nil);
      lRestored.Free;
      lCapture := nil;
      Finish;
    end;
  end;
  Start;
  try
    fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin end;
    fEvent.Run;
    SetMaxCronBeforeDispatchHook(procedure(const aMode: TmaxCronInvokeMode)
      begin raise Exception.Create('start failure'); end);
    lRaised := False;
    try
      Advance(1000000);
    except
      on E: Exception do lRaised := E.Message = 'start failure';
    end;
    Assert.IsTrue(lRaised, 'start exception propagates');
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(Saved.CompletedThrough), 'W11 start failure settles');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.QuiescentEquivalence;
const
  cPlans: array[0..3] of string = ('*/15 * * * *', '* * * * * * * 0',
    '@every 100ms', '@every 100ms fixed-delay');
var
  lPlan: string;
  lState: TMaxCronPersistedEvent;
  lA, lB: TmaxCron;
  lStoreA, lStoreB: IMaxCronScheduleStore;
  lFiresA, lFiresB: Integer;
  i: Integer;
begin
  for lPlan in cPlans do
  begin
    Start;
    lA := nil; lB := nil;
    try
      fEvent.EventPlan := lPlan;
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin end;
      fEvent.Run;
      Advance(1000000);
      lState := Saved;
      lStoreA := TRestartStore.Create;
      lStoreB := TRestartStore.Create;
      lStoreA.Save([lState]);
      lState.CompletedThrough := 0;
      lStoreB.Save([lState]);
      lA := TmaxCron.Create(ctPortable); lB := TmaxCron.Create(ctPortable);
      lA.ScheduleStore := lStoreA; lB.ScheduleStore := lStoreB;
      lA.RestoreScheduleState; lB.RestoreScheduleState;
      lFiresA := 0; lFiresB := 0;
      lA.Snapshot[0].OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lFiresA); end;
      lB.Snapshot[0].OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lFiresB); end;
      for i := 0 to 9 do
      begin
        Assert.AreEqual<TDateTime>(lA.Snapshot[0].NextSchedule, lB.Snapshot[0].NextSchedule, 'R3 next');
        Inc(fNow, 1000000); Inc(fMono, 1000000);
        lA.TickAtUtcUs(fNow); lB.TickAtUtcUs(fNow);
        Assert.AreEqual(lFiresA, lFiresB, 'R3 fires');
      end;
    finally
      lA.Free; lB.Free;
      lStoreA := nil; lStoreB := nil;
      Finish;
    end;
  end;
end;

procedure TTestRestartCatchUp.UtcOverlapCheckpoint;
var
  lRestored: TmaxCron;
  lCalls: Integer;
  lState: TMaxCronPersistedEvent;
begin
  Start;
  lRestored := nil;
  try
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('restart Warsaw', FakeZoneSource(0))));
    fNow := ZoneMs(2026, 10, 25, 0, 29) * 1000;
    fEvent.TimeZoneId := 'LOCAL';
    fEvent.DstFallPolicy := dfpRunTwice;
    fEvent.EventPlan := '30 2 * * *';
    fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin end;
    fEvent.Run;
    fNow := ZoneMs(2026, 10, 25, 0, 30) * 1000;
    fCron.TickAtUtcUs(fNow);
    lState := Saved;
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(lState.CompletedThrough), 'checkpoint is first UTC instance');
    lRestored := TmaxCron.Create(ctPortable);
    lRestored.ScheduleStore := fStore;
    lCalls := 0;
    lRestored.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end; end);
    fNow := ZoneMs(2026, 10, 25, 1, 30) * 1000;
    lRestored.TickAtUtcUs(fNow);
    Assert.AreEqual(1, lCalls, 'second repeated-hour instance retained');
  finally
    lRestored.Free;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.InvalidReplacementPreservesEvents(const aInvalidRow: Integer);
var
  lOther: IMaxCronEvent;
  lFirst, lSecond: TMaxCronPersistedEvent;
  lBeforeFirst, lBeforeSecond: TDateTime;
  lExpectedError: string;
  lEvents: TArray<IMaxCronEvent>;
  lBinderCalls: Integer;
  lRaised: Boolean;
begin
  Start;
  try
    fEvent.Run;
    lOther := fCron.Add('other');
    lOther.EventPlan := '*/10 * * * *';
    lOther.Run;
    lBeforeFirst := fEvent.NextSchedule;
    lBeforeSecond := lOther.NextSchedule;
    lFirst := Default(TMaxCronPersistedEvent);
    lFirst.Name := 'replacement';
    lFirst.EventPlan := '* * * * *';
    lFirst.TimeZoneId := 'UTC';
    lFirst.Enabled := True;
    lSecond := lFirst;
    lSecond.Name := 'invalid';
    case aInvalidRow of
      0:
        begin
          lSecond.EventPlan := 'invalid';
          lExpectedError := 'Cron plan must have exactly 5 fields';
        end;
      1:
        begin
          lSecond.Name := ' REPLACEMENT ';
          lExpectedError := 'already exists';
        end;
    else
      begin
        lSecond.TimeZoneId := 'bad zone!';
        lExpectedError := 'Invalid timezone';
      end;
    end;
    fStore.Save([lFirst, lSecond]);
    lBinderCalls := 0;
    lRaised := False;
    try
      fCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
        begin
          Inc(lBinderCalls);
        end);
    except
      on E: Exception do
      begin
        Assert.IsTrue(Pos(lExpectedError, E.Message) > 0, E.Message);
        lRaised := True;
      end;
    end;
    lEvents := fCron.Snapshot;
    Assert.AreEqual<NativeInt>(2, Length(lEvents));
    Assert.IsTrue(lEvents[0] = fEvent, 'first original event retained');
    Assert.IsTrue(lEvents[1] = lOther, 'second original event retained');
    Assert.IsTrue(fEvent.Enabled and lOther.Enabled, 'both originals stay enabled');
    Assert.AreEqual<TDateTime>(lBeforeFirst, fEvent.NextSchedule);
    Assert.AreEqual<TDateTime>(lBeforeSecond, lOther.NextSchedule);
    Assert.IsTrue(lRaised, 'invalid replacement must raise');
    Assert.AreEqual(0, lBinderCalls, 'no binder calls for invalid replacement');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.SaveSkipsUnnamedEvent;
var
  lUnnamed: IMaxCronEvent;
  lOldRow: TMaxCronPersistedEvent;
  lRows: TArray<TMaxCronPersistedEvent>;
begin
  Start;
  try
    lOldRow := Default(TMaxCronPersistedEvent);
    lOldRow.Name := 'old stored event';
    fStore.Save([lOldRow]);
    lUnnamed := fCron.Add('');
    lUnnamed.EventPlan := '* * * * *';
    Assert.AreEqual(1, fCron.SaveScheduleState, 'only named events count as saved');
    Assert.IsTrue(fStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(1, Length(lRows), 'only the named event is saved');
    Assert.AreEqual('restart', lRows[0].Name);
    Assert.IsTrue(fCron.Delete(fEvent));
    Assert.AreEqual(0, fCron.SaveScheduleState);
    Assert.IsTrue(fStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(0, Length(lRows), 'an all-unnamed save still replaces the stored rows');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.RestoreSkipsLegacyUnnamedRow(const aReplace: Integer);
var
  lFirst, lUnnamed, lSecond: TMaxCronPersistedEvent;
  lEvents: TArray<IMaxCronEvent>;
  lBinderCalls: Integer;
begin
  Start;
  try
    fEvent.Run;
    lFirst := Default(TMaxCronPersistedEvent);
    lFirst.Name := 'first';
    lFirst.EventPlan := '* * * * *';
    lFirst.TimeZoneId := 'UTC';
    lFirst.Enabled := True;
    lSecond := lFirst;
    lSecond.Name := 'second';
    lUnnamed := lFirst;
    lUnnamed.Name := ' ';
    lUnnamed.EventPlan := 'ignored';
    fStore.Save([lFirst, lUnnamed, lSecond]);
    lBinderCalls := 0;
    Assert.AreEqual(2, fCron.RestoreScheduleState(aReplace = 1,
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin
        Inc(lBinderCalls);
      end));
    Assert.AreEqual(2, lBinderCalls);
    lEvents := fCron.Snapshot;
    Assert.AreEqual<NativeInt>(3 - aReplace, Length(lEvents));
    Assert.AreEqual('first', lEvents[1 - aReplace].Name);
    Assert.AreEqual('second', lEvents[2 - aReplace].Name);
    Assert.IsTrue(lEvents[1 - aReplace].Enabled and lEvents[2 - aReplace].Enabled);
    Assert.AreEqual(aReplace = 0, fEvent.Enabled, 'the incumbent follows the restore mode');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.StoppedCronHistory;
var
  lBefore, lAfter: TMaxCronPersistedEvent;
  lEvent: IMaxCronEvent;
  i: Integer;
begin
  Start;
  try
    fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin end;
    fEvent.Run;
    for i := 1 to 3 do
      Advance(1000000);
    fEvent.Stop;
    lBefore := Saved;
    Assert.AreEqual<UInt64>(3, lBefore.NumOfExecutionsPerformed);
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(lBefore.LastExecution));
    Assert.AreEqual(1, fCron.RestoreScheduleState(True));
    lEvent := fCron.Snapshot[0];
    Assert.IsTrue(lEvent <> fEvent, 'valid replacement installs a new event');
    Assert.IsFalse(lEvent.Enabled);
    Assert.AreEqual<UInt64>(3, lEvent.NumOfExecutionsPerformed);
    Assert.AreEqual<TDateTime>(lBefore.LastExecution, lEvent.LastExecution);
    lAfter := Saved;
    Assert.AreEqual<UInt64>(3, lAfter.NumOfExecutionsPerformed);
    Assert.AreEqual<TDateTime>(lBefore.LastExecution, lAfter.LastExecution);
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.ExpiredIntervalHistory;
var
  lBefore, lAfter: TMaxCronPersistedEvent;
  lCalls: Integer;
begin
  Start;
  try
    lCalls := 0;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fNow + 1000000);
    fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end;
    fEvent.Run;
    Advance(1000000);
    Advance(1000000);
    Assert.AreEqual(1, lCalls);
    lBefore := Saved;
    Assert.IsFalse(lBefore.Enabled, 'interval expired before save');
    Assert.AreEqual<UInt64>(1, lBefore.NumOfExecutionsPerformed);
    Assert.AreEqual<Int64>(fBase + 1000000, CronDateTimeToInstantUs(lBefore.LastExecution));
    Assert.AreEqual<Int64>(fBase + 1000000, CronDateTimeToInstantUs(lBefore.CompletedThrough));
    Assert.AreEqual(1, fCron.RestoreScheduleState(True));
    lAfter := Saved;
    Assert.IsFalse(lAfter.Enabled);
    Assert.AreEqual<UInt64>(1, lAfter.NumOfExecutionsPerformed);
    Assert.AreEqual<TDateTime>(lBefore.LastExecution, lAfter.LastExecution);
    Assert.AreEqual<TDateTime>(lBefore.CompletedThrough, lAfter.CompletedThrough);
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.LegacyFoldNextDue(const aCase: Integer);
var
  lRow: TMaxCronPersistedEvent;
  lDueUtcUs, lMonoUs, lFirstDueUtcUs: Int64;
  lCalls: Integer;
begin
  Start;
  try
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('legacy Warsaw', FakeZoneSource(0))));
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'fold';
    lRow.EventPlan := '0,30 2 * * *';
    lRow.Enabled := True;
    lRow.TimeZoneId := 'LOCAL';
    lRow.DstFallPolicy := dfpRunTwice;
    lRow.InvokeMode := imMainThread;
    lRow.MisfirePolicy := mpCatchUpAll;
    if aCase = 0 then
    begin
      lRow.LastExecution := EncodeDateTime(2026, 10, 25, 2, 30, 0, 0);
      lRow.NextSchedule := EncodeDateTime(2026, 10, 25, 2, 0, 0, 0);
      fNow := ZoneMs(2026, 10, 25, 0, 45) * cCronUsPerMs;
    end else begin
      lRow.LastExecution := EncodeDateTime(2026, 10, 25, 2, 0, 0, 0);
      lRow.NextSchedule := EncodeDateTime(2026, 10, 25, 2, 30, 0, 0);
      fNow := ZoneMs(2026, 10, 25, 1, 15) * cCronUsPerMs;
    end;
    fStore.Save([lRow]);
    lCalls := 0;
    lFirstDueUtcUs := 0;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            Inc(lCalls);
            if (lCalls = 1) and CurrentMaxCronOccurrenceForTests(lDueUtcUs, lMonoUs) then
              lFirstDueUtcUs := lDueUtcUs;
          end;
      end));
    fCron.TickAtUtcUs(fNow);
    Assert.AreEqual(0, lCalls, 'do not replay the first mapping of the saved due');
    fNow := ZoneMs(2026, 10, 25, 1, 30 * aCase) * cCronUsPerMs;
    fCron.TickAtUtcUs(fNow);
    Assert.AreEqual(1, lCalls, 'the second mapping remains due');
    Assert.AreEqual<Int64>(fNow, lFirstDueUtcUs, 'the restored UTC occurrence');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.IntervalBatchCrashWindow;
var
  lInside: TMaxCronPersistedEvent;
  lCalls: Integer;
  lRestored: TmaxCron;
  lCapture: IMaxCronScheduleStore;
begin
  Start;
  lRestored := nil;
  try
    fCron.DefaultMisfireCatchUpLimit := 3;
    fEvent.EventPlan := '@every 100ms';
    lCalls := 0;
    fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin Inc(lCalls); if lCalls = 2 then lInside := Saved; end;
    fEvent.Run;
    Advance(300000);
    Assert.AreEqual(3, lCalls);
    Assert.AreEqual<Int64>(fBase + 100000, CronDateTimeToInstantUs(lInside.CompletedThrough), 'W13 only first callback settled');
    Assert.AreEqual<UInt64>(1, lInside.NumOfExecutionsPerformed, 'only first execution covered');
    lCapture := TRestartStore.Create;
    lCapture.Save([lInside]);
    lRestored := TmaxCron.Create(ctPortable);
    lRestored.ScheduleStore := lCapture;
    lRestored.DefaultMisfireCatchUpLimit := 3;
    lCalls := 0;
    lRestored.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end; end);
    lRestored.TickAtUtcUs(fNow);
    Assert.AreEqual(2, lCalls, 'W13 replay second and third');
  finally
    lRestored.Free;
    lCapture := nil;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.CheckpointBoundaryRepresentations;
var
  lState: TMaxCronPersistedEvent;
  lRestored: TmaxCron;
  lValue: TDateTime;
  lBits: UInt64;
  lVariant, lCalls, lNowOffset: Integer;
  lDueMs: Int64;
begin
  Start;
  try
    lDueMs := fBase div 1000 + 900000;
    for lVariant := 0 to 5 do for lNowOffset := -1 to 1 do
    begin
      lValue := CronMsToDateTime(lDueMs);
      case lVariant of
        0: lValue := CronMsToDateTime(lDueMs - 1);
        1: lValue := lValue - 0.4 / cCronMsPerDay;
        2: begin Move(lValue, lBits, SizeOf(lBits)); Dec(lBits); Move(lBits, lValue, SizeOf(lValue)); end;
        4: begin Move(lValue, lBits, SizeOf(lBits)); Inc(lBits); Move(lBits, lValue, SizeOf(lValue)); end;
        5: lValue := lValue + 0.4 / cCronMsPerDay;
      end;
      lState := Default(TMaxCronPersistedEvent);
      lState.Name := 'boundaries'; lState.EventPlan := '*/15 * * * *';
      lState.TimeZoneId := 'UTC'; lState.Dialect := cdMaxCron;
      lState.Enabled := True; lState.InvokeMode := imMainThread;
      lState.CompletedThrough := lValue;
      fStore.Save([lState]);
      fNow := lDueMs * 1000 + lNowOffset;
      lCalls := 0;
      lRestored := TmaxCron.Create(ctPortable);
      try
        lRestored.ScheduleStore := fStore;
        lRestored.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end; end);
        lRestored.TickAtUtcUs(fNow);
        Assert.AreEqual<Integer>(Ord((lVariant = 0) and (lNowOffset >= 0)), lCalls, 'checkpoint neighbour and precise now');
      finally
        lRestored.Free;
      end;
    end;
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.IntervalBatchDispatchFailure;
var
  lRaised: Boolean;
begin
  Start;
  try
    fCron.DefaultMisfireCatchUpLimit := 3;
    fEvent.EventPlan := '@every 100ms';
    fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin end;
    fEvent.Run;
    SetMaxCronBeforeDispatchHook(procedure(const aMode: TmaxCronInvokeMode)
      begin raise Exception.Create('batch dispatch start failure'); end);
    lRaised := False;
    try
      Advance(300000);
    except
      on E: Exception do lRaised := E.Message = 'batch dispatch start failure';
    end;
    Assert.IsTrue(lRaised, 'batch failure remains reported');
    Assert.AreEqual<Int64>(fNow, CronDateTimeToInstantUs(Saved.CompletedThrough), 'reported batch start failure settles undispatched tickets');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.RunCheckpointUsesSearchBase;
var
  lReads: Integer;
begin
  Start;
  try
    lReads := 0;
    SetMaxCronUtcClockHook(function: Int64
      begin
        Inc(lReads);
        if lReads = 1 then Result := fBase
        else Result := fBase + 1000000;
      end);
    fEvent.Run;
    Assert.AreEqual<Int64>(fBase + 1000000, CronDateTimeToInstantUs(fEvent.NextSchedule));
    Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(Saved.CompletedThrough),
      'Run checkpoint is the search base even if the clock crosses a second');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.IntervalProjectionPrefix(const aEngine: string);
const
  cDelay: array[0..2] of Int64 = (0, 200000, 500000);
var
  lSavedEngine: TTestEnvSnapshot;
  lLater: IMaxCronEvent;
  lCapture: IMaxCronScheduleStore;
  lRestored: TmaxCron;
  lStates: TArray<TMaxCronPersistedEvent>;
  lPolicy: TmaxCronMisfirePolicy;
  lMode, lLate, lDelay, lLimit, lBefore, lAfter, lExpected, lOwed, lTaken: Integer;
  lPass, lThrough, lNext, lCursor: Int64;
  lInject: Boolean;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    for lMode := 0 to 1 do for lPolicy := mpSkip to mpCatchUpAll do
      for lLate := 0 to 1 do for lDelay := 0 to High(cDelay) do for lLimit := 1 to 3 do
    begin
      if lLimit = 2 then Continue;
      Start;
      lRestored := nil;
      try
        fCron.DefaultMisfirePolicy := lPolicy;
        fCron.DefaultMisfireCatchUpLimit := lLimit;
        fEvent.EventPlan := '@every 100ms';
        fEvent.MisfirePolicy := mpFireOnceNow;
        fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin Inc(fNow, cDelay[lDelay]); Inc(fMono, cDelay[lDelay]); end;
        lLater := fCron.Add('later');
        lLater.EventPlan := '@every 100ms';
        if lMode = 1 then lLater.EventPlan := '@every 100ms fixed-delay';
        lLater.InvokeMode := imMainThread;
        lBefore := 0; lAfter := 0;
        lLater.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lBefore); end;
        fEvent.Run; lLater.Run;
        lPass := fBase + 100000 + Int64(lLate) * 250000;
        fMono := fMono + (lPass - fNow); fNow := lPass;
        fCron.TickAtUtcUs(fNow);
        fCron.SaveScheduleState; fStore.TryLoad(lStates);
        // Independent grid enumeration for this pass, not fresh clock samples
        // after the earlier callback has delayed the rest of the due batch.
        lOwed := 0; lCursor := fBase + 100000;
        while lCursor <= lPass do
        begin
          Inc(lOwed); Inc(lCursor, 100000);
        end;
        lTaken := lOwed;
        if lTaken > lLimit then lTaken := lLimit;
        lExpected := 1;
        if (lPolicy = mpSkip) and (lOwed > 1) then lExpected := 0
        else if (lMode = 0) and (lPolicy = mpCatchUpAll) then lExpected := lTaken;
        Assert.AreEqual(lExpected, lBefore, 'same live pass outcomes');
        if lMode = 0 then
        begin
          if lPolicy = mpCatchUpAll then lThrough := fBase + Int64(lTaken) * 100000
          else lThrough := lCursor - 100000;
          lNext := lThrough + 100000;
        end else if lExpected = 0 then
        begin
          lThrough := lPass; lNext := lPass + 100000;
        end else begin
          lThrough := fNow; lNext := fNow + 100000;
        end;
        Assert.AreEqual<Int64>(lNext, CronDateTimeToInstantUs(lLater.NextSchedule), 'live next');
        Assert.IsTrue(CronDateTimeToInstantUs(lStates[1].CompletedThrough) < lNext,
          'MC-P6-R1-01: C cannot cover the earliest unfinished policy instance');
        Assert.AreEqual<Int64>(lThrough, CronDateTimeToInstantUs(lStates[1].CompletedThrough), 'settled grid prefix');
        lCapture := TRestartStore.Create; lCapture.Save([lStates[1]]);
        lRestored := TmaxCron.Create(ctPortable);
        lRestored.ScheduleStore := lCapture;
        lRestored.DefaultMisfirePolicy := lPolicy;
        lRestored.DefaultMisfireCatchUpLimit := lLimit;
        lRestored.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lAfter); end; end);
        lOwed := 0; lCursor := lNext;
        while lCursor <= fNow do
        begin
          Inc(lOwed); Inc(lCursor, 100000);
        end;
        lExpected := 0;
        if lOwed > 0 then
        begin
          lExpected := 1;
          if (lPolicy = mpSkip) and (lOwed > 1) then lExpected := 0
          else if (lMode = 0) and (lPolicy = mpCatchUpAll) then
          begin lExpected := lOwed; if lExpected > lLimit then lExpected := lLimit; end;
        end;
        lRestored.TickAtUtcUs(fNow);
        Assert.AreEqual(lExpected, lAfter, 'unprocessed delayed instances remain owed');
      finally
        lLater := nil; lRestored.Free; lCapture := nil; Finish;
      end;
    end;
    Start;
    try
      lInject := False;
      SetMaxCronUtcClockHook(function: Int64
        begin
          if lInject then
          begin
            lInject := False; Inc(fNow,500000); Inc(fMono,500000);
          end;
          Result := fNow;
        end);
      fEvent.EventPlan := '@every 100ms fixed-delay';
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin lInject := True; end;
      fEvent.Run;
      Advance(100000);
      Assert.IsTrue(CronDateTimeToInstantUs(Saved.CompletedThrough) < CronDateTimeToInstantUs(fEvent.NextSchedule),
        'completion UTC and rearm monotonic samples must share the same completion');
    finally
      Finish;
    end;
    Start;
    try
      fEvent.EventPlan := '@every 100ms fixed-delay';
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
        begin
          aSender.EventPlan := '@every 200ms fixed-delay';
          Inc(fNow,500000); Inc(fMono,500000);
        end;
      fEvent.Run;
      Advance(100000);
      Assert.IsTrue(CronDateTimeToInstantUs(Saved.CompletedThrough) < CronDateTimeToInstantUs(fEvent.NextSchedule),
        'an old completion cannot certify an unfinished replacement interval');
    finally
      Finish;
    end;
  finally
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

procedure TTestRestartCatchUp.LegacyTwoRestarts(const aEngine: string);
var
  lSavedEngine: TTestEnvSnapshot;
  lOriginal, lRoundTrip: IMaxCronScheduleStore;
  lDirect, lMigrated: TmaxCron;
  lState: TMaxCronPersistedEvent;
  lStates: TArray<TMaxCronPersistedEvent>;
  lHost: ICronZoneRules;
  lPolicy: TmaxCronMisfirePolicy;
  lKind, lFold, i, lOneCalls, lTwoCalls: Integer;
  lFirst, lDueWall: Int64;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    for lKind := 0 to 2 do for lFold := 0 to 3 do for lPolicy := mpSkip to mpCatchUpAll do
    begin
      Start;
      lDirect := nil; lMigrated := nil;
      try
        if lFold = 0 then lHost := CreateCronZone('legacy UTC', TCronFixedZoneSource.Create(0))
        else lHost := CreateCronZone('legacy fold', FakeZoneSource(0));
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(lHost));
        SetMaxCronWallClockHook(function: Int64
          begin Result := fNow + lHost.GetPeriod(fNow div 1000).OffsetMs * 1000; end);
        lState := Default(TMaxCronPersistedEvent);
        lState.Name := 'legacy'; lState.TimeZoneId := 'LOCAL'; lState.Dialect := cdMaxCron;
        lState.Enabled := True; lState.InvokeMode := imMainThread; lState.DstFallPolicy := dfpRunTwice;
        if lFold = 0 then
        begin
          lState.EventPlan := '* * * * * * * 0';
          fNow := fBase + 3000000; lDueWall := fBase + 1000000;
        end else begin
          lFirst := ZoneMs(2026, 10, 25, 0, 30) * 1000;
          lState.EventPlan := '30 2 25 10 * 2026 0 0';
          lDueWall := lFirst + 7200000000;
          if lFold = 1 then fNow := lFirst + 1200000000
          else fNow := lFirst + 4200000000;
          if lFold = 3 then lState.LastExecution := CronInstantUsToDateTime(lDueWall);
        end;
        if lKind = 1 then lState.EventPlan := '@every 1s';
        if lKind = 2 then lState.EventPlan := '@every 1s fixed-delay';
        lState.NextSchedule := CronInstantUsToDateTime(lDueWall);
        lOriginal := TRestartStore.Create; lRoundTrip := TRestartStore.Create;
        lOriginal.Save([lState]); lRoundTrip.Save([lState]);
        lDirect := TmaxCron.Create(ctPortable); lMigrated := TmaxCron.Create(ctPortable);
        lDirect.ScheduleStore := lOriginal; lMigrated.ScheduleStore := lRoundTrip;
        lDirect.DefaultMisfirePolicy := lPolicy; lDirect.DefaultMisfireCatchUpLimit := 3;
        lMigrated.RestoreScheduleState; lMigrated.SaveScheduleState;
        lRoundTrip.TryLoad(lStates);
        Assert.AreEqual<TDateTime>(0, lStates[0].CompletedThrough,
          'MC-P6-R1-02: a restore/save without a tick cannot certify the gap');
        lMigrated.Free; lMigrated := TmaxCron.Create(ctPortable);
        lMigrated.ScheduleStore := lRoundTrip;
        lMigrated.DefaultMisfirePolicy := lPolicy; lMigrated.DefaultMisfireCatchUpLimit := 3;
        lOneCalls := 0; lTwoCalls := 0;
        lDirect.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lOneCalls); end; end);
        lMigrated.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lTwoCalls); end; end);
        for i := 0 to 9 do
        begin
          Assert.AreEqual(lDirect.Snapshot[0].Enabled, lMigrated.Snapshot[0].Enabled, 'legacy enabled round-trip');
          Assert.AreEqual<TDateTime>(lDirect.Snapshot[0].NextSchedule, lMigrated.Snapshot[0].NextSchedule, 'legacy next round-trip');
          lDirect.TickAtUtcUs(fNow); lMigrated.TickAtUtcUs(fNow);
          Assert.AreEqual(lOneCalls, lTwoCalls, 'legacy owed instances survive a second restart');
          Inc(fNow, 1000000); Inc(fMono, 1000000);
        end;
      finally
        lDirect.Free; lMigrated.Free; lOriginal := nil; lRoundTrip := nil;
        Finish; lHost := nil;
      end;
    end;
  finally
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

procedure TTestRestartCatchUp.PositiveFiniteFold(const aEngine: string);
const
  cZones: array[0..3] of string = ('LOCAL', 'UTC', 'UTC+05:30', 'Test/RestartFinite');
var
  lPlan, lContext: string;
  lSavedEngine: TTestEnvSnapshot;
  lState: TMaxCronPersistedEvent;
  lStates: TArray<TMaxCronPersistedEvent>;
  lRestored: TmaxCron;
  lDues, lPasses: TArray<Int64>;
  lFirst, lSecond, lWall, lCheck, lStartNow, lExpectedC, lDue, lFloorNow: Int64;
  lZone, lFall, lPolicy, lCheckpoint, lNowCase, lBounds, lLimit, lHistory, lCap, lSavedDue: Integer;
  lRows, lCases, lIndex, lCalls, lExpectedCalls, lThisPass, i: Integer;
  lEligible, lLocal, lAllowed: Boolean;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    Start;
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('positive fold host', FakeZoneSource(0))));
    RegisterCronZoneForTests('Test/RestartFinite', FakeZoneSource(0));
    lFirst := ZoneMs(2026, 10, 25, 0, 30) * 1000;
    lSecond := lFirst + 3600000000;
    lWall := lFirst + 7200000000;
    lRows := 0; lCases := 0;
    // The reference is the two known UTC instances of this finite wall plan.
    // It does not call scheduler search, restore, or the live policy path.
    for lZone := 0 to 3 do for lFall := 0 to 3 do for lPolicy := 1 to 3 do
      for lCheckpoint := 0 to 4 do for lNowCase := 0 to 3 do for lBounds := 0 to 5 do
      for lLimit := 0 to 1 do for lHistory := 0 to 1 do for lCap := 1 to 3 do for lSavedDue := 0 to 1 do
    begin
      if (lCap = 2) or ((lCheckpoint = 0) and (lHistory = 1)) then Continue;
      Inc(lRows);
      {$IFNDEF MAXCRON_LONG_TESTS}
      if (lRows mod 383 <> 0) and not ((lCheckpoint = 0) and (lBounds = 0) and
        (lLimit = 0) and (lHistory = 0) and (lCap = 1) and (lSavedDue = 0)) then Continue;
      {$ENDIF}
      Inc(lCases);
      case lCheckpoint of
        0: lCheck := lFirst - 1000000;
        1: lCheck := lFirst;
        2: lCheck := lFirst + 1000;
        3: lCheck := lSecond - 1000;
      else lCheck := lSecond;
      end;
      case lNowCase of
        0: lStartNow := lFirst - 1;
        1: lStartNow := lFirst;
        2: lStartNow := lSecond - 1;
      else lStartNow := lSecond + 1000000;
      end;
      lState := Default(TMaxCronPersistedEvent);
      lState.Name := 'positive finite'; lState.Enabled := True;
      lState.TimeZoneId := cZones[lZone]; lState.Dialect := cdMaxCron; lState.InvokeMode := imMainThread;
      lState.DstFallPolicy := TmaxCronDstFallPolicy(lFall);
      lState.CompletedThrough := CronInstantUsToDateTime(lCheck);
      lState.NumOfExecutionsPerformed := lHistory;
      lLocal := (lZone = 0) or (lZone = 3);
      if lLocal then lPlan := '30 2' else if lZone = 1 then lPlan := '30 0,1' else lPlan := '0 6,7';
      lState.EventPlan := lPlan + ' 25 10 * 2026 0 ' + IntToStr(lLimit);
      case lBounds of
        1: lState.ValidFrom := CronInstantUsToDateTime(lWall);
        2: lState.ValidTo := CronInstantUsToDateTime(lWall);
        3: begin lState.ValidFrom := CronInstantUsToDateTime(lWall); lState.ValidTo := lState.ValidFrom; end;
        4: lState.ValidTo := CronInstantUsToDateTime(lWall - 1000);
        5: lState.ValidFrom := CronInstantUsToDateTime(lWall + 1000);
      end;
      if lSavedDue = 1 then lState.NextSchedule := CronInstantUsToDateTime(lSecond + 86400000000);
      lState.NextScheduleNeedsResolve := True; // both saved due fields must be ignored
      lDues := nil;
      lAllowed := lBounds < 4;
      if lAllowed and (lFirst > lCheck) and
        (not lLocal or (lFall <> Ord(dfpRunOncePreferSecondInstance))) then lDues := lDues + [lFirst];
      if lAllowed and (lSecond > lCheck) and
        (not lLocal or (lFall = Ord(dfpRunTwice)) or (lFall = Ord(dfpRunOncePreferSecondInstance))) then
        lDues := lDues + [lSecond];
      lEligible := (Length(lDues) > 0) and ((lLimit = 0) or (lHistory < lLimit));
      fStore.Save([lState]); fNow := lStartNow;
      lCalls := 0; lExpectedCalls := 0; lIndex := 0; lExpectedC := lCheck;
      lContext := Format('positive fold engine=%s zone=%d fall=%d policy=%d C=%d now=%d bounds=%d limit=%d history=%d L=%d saved=%d',
        [aEngine,lZone,lFall,lPolicy,lCheckpoint,lNowCase,lBounds,lLimit,lHistory,lCap,lSavedDue]);
      lRestored := TmaxCron.Create(ctPortable);
      try
        lRestored.ScheduleStore := fStore;
        lRestored.DefaultMisfirePolicy := TmaxCronMisfirePolicy(lPolicy);
        lRestored.DefaultMisfireCatchUpLimit := lCap;
        lRestored.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end; end);
        Assert.AreEqual(lEligible, lRestored.Snapshot[0].Enabled, lContext + ' enabled before pass');
        if lEligible then Assert.AreEqual<Int64>(lWall, CronDateTimeToInstantUs(lRestored.Snapshot[0].NextSchedule), lContext + ' next display');
        lPasses := [lStartNow, 0, 0, 0];
        lPasses[1] := lStartNow + 1000000; if lPasses[1] < lFirst then lPasses[1] := lFirst;
        lPasses[2] := lPasses[1] + 1000000; if lPasses[2] < lSecond then lPasses[2] := lSecond;
        lPasses[3] := lPasses[2] + 1000000;
        for i := 0 to High(lPasses) do
        begin
          fNow := lPasses[i]; lThisPass := 0;
          lFloorNow := CronFloorDiv(fNow, 1000000) * 1000000;
          if lEligible and (lIndex < Length(lDues)) and (lDues[lIndex] <= fNow) and
            ((lLimit = 0) or (lHistory + lExpectedCalls < lLimit)) then
          begin
            if lPolicy = Ord(mpCatchUpAll) then
            begin
              while (lIndex < Length(lDues)) and (lDues[lIndex] <= fNow) and (lThisPass < lCap) and
                ((lLimit = 0) or (lHistory + lExpectedCalls < lLimit)) do
              begin
                lExpectedC := lDues[lIndex]; Inc(lIndex); Inc(lThisPass); Inc(lExpectedCalls);
              end;
            end else begin
              lDue := lDues[lIndex];
              if (lPolicy = Ord(mpFireOnceNow)) or (fNow - lDue < 1000000) then Inc(lExpectedCalls);
              while (lIndex < Length(lDues)) and (lDues[lIndex] <= lFloorNow) do Inc(lIndex);
              if lFloorNow > lExpectedC then lExpectedC := lFloorNow;
            end;
          end;
          lRestored.TickAtUtcUs(fNow);
          Assert.AreEqual(lExpectedCalls, lCalls, lContext + ' occurrence outcomes pass=' + IntToStr(i));
          lRestored.SaveScheduleState; fStore.TryLoad(lStates);
          Assert.AreEqual<Int64>(lExpectedC, CronDateTimeToInstantUs(lStates[0].CompletedThrough), lContext + ' settled UTC prefix');
        end;
      finally
        lRestored.Free;
      end;
    end;
    System.WriteLn('POSITIVE_FINITE engine=',aEngine,' cases=',lCases,' full_rows=',lRows);
  finally
    Finish; ClearCronZonesForTests;
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

function CaptureIntervalPosition(const aCron: TmaxCron; const aStore: IMaxCronScheduleStore;
  const aUtcUs: Int64; const aFirstUnsettled: Integer): TIntervalSavedPosition;
begin
  Result.UtcUs := aUtcUs;
  Result.FirstUnsettled := aFirstUnsettled;
  Assert.AreEqual(1, aCron.SaveScheduleState, 'interval snapshot size');
  Assert.IsTrue(aStore.TryLoad(Result.State), 'interval snapshot read');
  Assert.AreEqual<NativeInt>(1, Length(Result.State), 'interval snapshot state');
end;

procedure CollectIntervalIdentity(var aSlots: TArray<Int64>);
var
  lUtcUs, lMonoUs: Int64;
begin
  Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs), 'interval callback identity');
  aSlots := aSlots + [lUtcUs div cCronUsPerMs];
end;

procedure AssertIntervalSlots(const aExpected, aActual: TArray<Int64>; const aContext: string;
  const aStart: Integer = 0);
var
  i: Integer;
begin
  Assert.AreEqual<NativeInt>(Length(aExpected) - aStart, Length(aActual), aContext + ' count');
  for i := 0 to High(aActual) do
    Assert.AreEqual<Int64>(aExpected[aStart + i], aActual[i], aContext + ' slot ' + IntToStr(i));
end;

procedure TTestRestartCatchUp.IntervalHistorical(const aEngine: string; const aExample: Integer);
const
  cSecond = 1000;
  cMinute = 60000;
  cHour = 3600000;
var
  lEnvironment: TTestEnvSnapshot;
  lZone: ICronZoneRules;
  lLive, lRestored: TmaxCron;
  lLiveEvent, lRestoredEvent: IMaxCronEvent;
  lStore, lReplayStore: IMaxCronScheduleStore;
  lPositions: TArray<TIntervalSavedPosition>;
  lPosition, lFinal: TIntervalSavedPosition;
  lExpected, lActual, lReplay: TArray<Int64>;
  lTransition, lStart, lWake, lFromMs, lToMs, lExpectedCheckpoint: Int64;
  lPolicy: TmaxCronMisfirePolicy;
  lIntervalMs, i: Integer;
  lContext: string;
begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  lLive := nil;
  lRestored := nil;
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    lZone := CreateCronZone('Warsaw historical interval validity', FakeZoneSource(0));
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(lZone));
    SetMaxCronUtcClockHook(function: Int64 begin Result := fNow; end);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMono; end);
    SetMaxCronWallClockHook(
      function: Int64
      begin
        Result := lZone.UtcToLocalMs(fNow div cCronUsPerMs) * cCronUsPerMs;
      end);
    lContext := Format('historical interval case=%d engine=%s', [aExample, aEngine]);
    lTransition := ZoneMs(2026, 10, 25, 1);
    lIntervalMs := cSecond;
    lPolicy := mpCatchUpAll;
    lFromMs := 0;
    case aExample of
      1, 6:
        begin
          lStart := lTransition - 3 * cSecond;
          lWake := lTransition + 2 * cSecond;
          lFromMs := lTransition + 2 * cHour - 2 * cSecond;
          lToMs := lTransition + 2 * cHour - 500;
          lExpected := [lTransition - 2 * cSecond, lTransition - cSecond];
          if aExample = 6 then
          begin
            lPolicy := mpFireOnceNow;
            lExpected := [lTransition - cSecond];
          end;
        end;
      2:
        begin
          lPolicy := mpFireOnceNow;
          lStart := lTransition - 3500;
          lWake := lTransition + 500;
          lToMs := lTransition + 2 * cHour - cSecond;
          lExpected := [lTransition - 1500];
        end;
      3:
        begin
          lIntervalMs := 7 * cMinute;
          lStart := lTransition - 17 * cMinute;
          lWake := lTransition + 53 * cMinute;
          lFromMs := lTransition + cHour + 39 * cMinute + 30 * cSecond;
          lToMs := lTransition + cHour + 62 * cMinute;
          lExpected := [lTransition - 10 * cMinute, lTransition - 3 * cMinute,
            lTransition + 46 * cMinute, lTransition + 53 * cMinute];
        end;
    else
      lTransition := ZoneMs(2026, 3, 29, 1);
      lStart := lTransition - 2 * cSecond;
      lWake := lTransition + 2 * cSecond;
      lFromMs := lTransition + cHour + 2 * cSecond;
      lToMs := lTransition + 2 * cHour + 2 * cSecond;
      if aExample = 4 then
      begin
        lPolicy := mpFireOnceNow;
        lExpected := [lWake];
      end else begin
        lExpected := [lTransition, lTransition + cSecond, lWake];
      end;
    end;

    fNow := lStart * cCronUsPerMs;
    fMono := 100000000;
    lStore := TRestartStore.Create;
    lLive := TmaxCron.Create(ctPortable);
    lLive.ScheduleStore := lStore;
    lLive.DefaultMisfirePolicy := lPolicy;
    lLive.DefaultMisfireCatchUpLimit := 10;
    lLiveEvent := lLive.AddInterval('historical interval', lIntervalMs);
    lLiveEvent.InvokeMode := imMainThread;
    lLiveEvent.ValidFrom := CronMsToDateTime(lFromMs);
    lLiveEvent.ValidTo := CronMsToDateTime(lToMs);
    lLiveEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if aExample = 3 then
          lPositions := lPositions + [CaptureIntervalPosition(lLive, lStore, fNow, Length(lActual))];
        CollectIntervalIdentity(lActual);
      end;
    lLiveEvent.Run;
    if aExample in [4, 5] then
      lPositions := [CaptureIntervalPosition(lLive, lStore, fNow, 0)];
    Inc(fMono, (lWake - lStart) * cCronUsPerMs);
    fNow := lWake * cCronUsPerMs;
    lLive.TickAtUtcUs(fNow);
    AssertIntervalSlots(lExpected, lActual, lContext + ' live');
    lFinal := CaptureIntervalPosition(lLive, lStore, fNow, Length(lActual));
    Assert.AreEqual<Int64>(lExpected[High(lExpected)],
      CronDateTimeToMs(lFinal.State[0].CompletedThrough), lContext + ' live checkpoint');
    if aExample in [2, 3] then
      lPositions := lPositions + [lFinal];

    for i := 0 to High(lPositions) do
    begin
      lPosition := lPositions[i];
      lExpectedCheckpoint := lStart;
      if lPosition.FirstUnsettled > 0 then
        lExpectedCheckpoint := lExpected[lPosition.FirstUnsettled - 1];
      Assert.AreEqual<Int64>(lExpectedCheckpoint, CronDateTimeToMs(lPosition.State[0].CompletedThrough),
        lContext + ' saved position ' + IntToStr(i));
      lReplayStore := TRestartStore.Create;
      lReplayStore.Save(lPosition.State);
      lRestored := TmaxCron.Create(ctPortable);
      lRestored.ScheduleStore := lReplayStore;
      lRestored.DefaultMisfirePolicy := lPolicy;
      lRestored.DefaultMisfireCatchUpLimit := 10;
      lReplay := nil;
      Assert.AreEqual(1, lRestored.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
        begin
          lRestoredEvent := aEvent;
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lReplay);
            end;
        end), lContext + ' restore');
      lRestored.TickAtUtcUs(fNow);
      if aExample = 2 then
      begin
        Inc(fMono, lIntervalMs * cCronUsPerMs);
        Inc(fNow, lIntervalMs * cCronUsPerMs);
        lLive.TickAtUtcUs(fNow);
        lRestored.TickAtUtcUs(fNow);
        Assert.IsFalse(lLiveEvent.Enabled, lContext + ' live expiry');
        Assert.IsFalse(lRestoredEvent.Enabled, lContext + ' restored expiry');
        AssertIntervalSlots(lExpected, lActual, lContext + ' live after expiry');
      end else
        lRestored.TickAtUtcUs(fNow);
      AssertIntervalSlots(lExpected, lReplay, lContext + ' replay position ' + IntToStr(i),
        lPosition.FirstUnsettled);
      lFinal := CaptureIntervalPosition(lRestored, lReplayStore, fNow, 0);
      Assert.AreEqual<Int64>(lExpected[High(lExpected)],
        CronDateTimeToMs(lFinal.State[0].CompletedThrough), lContext + ' replay checkpoint position ' + IntToStr(i));
      lRestoredEvent := nil;
      FreeAndNil(lRestored);
    end;
  finally
    lRestoredEvent := nil;
    lLiveEvent := nil;
    lRestored.Free;
    lLive.Free;
    SetMaxCronWallClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetMaxCronUtcClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
    RestoreTestEnvironmentVariable(lEnvironment);
  end;
end;

function IntervalReferenceWall(const aZone: TIntervalReferenceZone; const aUtcMs: Int64): Int64;
begin
  if aUtcMs < aZone.TransitionMs then
    Exit(aUtcMs + aZone.BeforeMs);
  Result := aUtcMs + aZone.AfterMs;
end;

function IntervalReferenceFirstUtc(const aZone: TIntervalReferenceZone; const aFromMs: Int64): Int64;
begin
  if aFromMs = 0 then Exit(Low(Int64));
  Result := aFromMs - aZone.BeforeMs;
  if Result < aZone.TransitionMs then Exit;
  Result := aFromMs - aZone.AfterMs;
  if Result < aZone.TransitionMs then
    Result := aZone.TransitionMs;
end;

function IntervalReferenceSaved(const aState: TIntervalReferenceState; const aPeriodMs: Int64): Int64;
begin
  Result := aState.ThroughMs;
  if aState.Enabled and (aState.DeadlineMs - aPeriodMs < Result) then
    Result := aState.DeadlineMs - aPeriodMs;
end;

function IntervalReferencePass(var aState: TIntervalReferenceState; const aCase: TIntervalReferenceCase;
  const aNow: Int64; const aLimit: Integer): TArray<Int64>;
var
  lSlot, lWall, lThrough: Int64;
  lSawEligible, lSkip: Boolean;
begin
  Result := nil;
  if not aState.Enabled or (aNow < aState.WakeMs) then Exit;
  lSlot := aState.DeadlineMs;
  lThrough := aState.ThroughMs;
  lSawEligible := False;
  lSkip := False;
  while True do
  begin
    lWall := IntervalReferenceWall(aCase.Zone, lSlot);
    if (aCase.ToMs <> 0) and ((lWall > aCase.ToMs) or (aCase.FromMs > aCase.ToMs)) then
    begin
      if lSlot <= aNow then aState.Enabled := False;
      Break;
    end;
    if (aCase.FromMs = 0) or (lWall >= aCase.FromMs) then
    begin
      if (lSlot > aNow) or ((aCase.Policy = mpCatchUpAll) and (Length(Result) = aLimit)) then Break;
      if not lSawEligible then
      begin
        lSawEligible := True;
        lSkip := (aCase.Policy = mpSkip) and (aNow - lSlot >= aCase.PeriodMs);
      end;
      if aCase.Mode = ivFixedDelay then
      begin
        if not lSkip then Result := [lSlot];
        lThrough := aNow;
        lSlot := aNow + aCase.PeriodMs;
        Break;
      end;
      if not lSkip then
      begin
        if aCase.Policy = mpFireOnceNow then
          Result := [lSlot]
        else
          Result := Result + [lSlot];
        lThrough := lSlot;
      end;
    end;
    // Suppression includes due indices below ValidFrom, up through M.
    if lSkip and (lSlot <= aNow) then lThrough := lSlot;
    Inc(lSlot, aCase.PeriodMs);
  end;
  aState.DeadlineMs := lSlot;
  aState.WakeMs := lSlot;
  if aState.Enabled and (lSlot <= aNow) then
    aState.WakeMs := aNow + aCase.PeriodMs;
  if lThrough > aState.ThroughMs then
    aState.ThroughMs := lThrough;
end;

function IntervalReferenceZone(const aIndex: Integer): TIntervalReferenceZone;
const
  cMinute = 60000;
begin
  case aIndex of
    0: Result.TransitionMs := ZoneMs(2026, 6, 12, 1);
    1: Result.TransitionMs := ZoneMs(2026, 3, 29, 1);
    2: Result.TransitionMs := ZoneMs(2026, 10, 25, 1);
    3: Result.TransitionMs := ZoneMs(2026, 10, 3, 15, 30);
  else
    Result.TransitionMs := ZoneMs(2026, 4, 4, 15);
  end;
  case aIndex of
    0: begin Result.BeforeMs := 0; Result.AfterMs := 0; end;
    1: begin Result.BeforeMs := 60 * cMinute; Result.AfterMs := 120 * cMinute; end;
    2: begin Result.BeforeMs := 120 * cMinute; Result.AfterMs := 60 * cMinute; end;
    3: begin Result.BeforeMs := 630 * cMinute; Result.AfterMs := 660 * cMinute; end;
  else
    Result.BeforeMs := 660 * cMinute;
    Result.AfterMs := 630 * cMinute;
  end;
end;

function DrawIntervalScenario(var aSeed: UInt64; const aBound: Integer): Integer;
begin
  aSeed := (aSeed * 1664525 + 1013904223) and UInt64($FFFFFFFF);
  Result := Integer((aSeed shr 3) mod UInt64(aBound));
end;

procedure MakeIntervalBound(var aBoundMs: Int64; out aBoundDate: TDateTime; const aFraction: Integer);
const
  cDayMs = 86400000;
  cTieUnit = 84375;
var
  lOdd: Int64;
begin
  if aBoundMs = 0 then
  begin
    aBoundDate := 0;
    Exit;
  end;
  if aFraction = 2 then
  begin
    // Odd multiples of 1/2048 day are exact half-millisecond ties in TDateTime.
    lOdd := (aBoundMs * 2 div cTieUnit) or 1;
    aBoundDate := lOdd / 2048;
    aBoundMs := lOdd * cTieUnit div 2;
    if Odd(aBoundMs) then Inc(aBoundMs);
  end else begin
    aBoundDate := CronMsToDateTime(aBoundMs) + aFraction / (4 * cDayMs);
    if aFraction = 3 then Inc(aBoundMs);
  end;
end;

function GeneratedIntervalCase(var aSeed: UInt64; const aZone, aMode, aPolicy, aPeriod,
  aBounds, aWake, aPhase: Integer): TIntervalReferenceCase;
const
  cHour = 3600000;
  cPeriods: array[0..3] of Integer = (37, 250, 1000, 420000);
var
  lTransition, lWall, lPass: Int64;
  lCount, i, lFromFraction, lToFraction: Integer;
begin
  Result := Default(TIntervalReferenceCase);
  Result.Zone := IntervalReferenceZone(aZone);
  lTransition := Result.Zone.TransitionMs;
  Result.Mode := TmaxCronIntervalMode(aMode);
  Result.Policy := TmaxCronMisfirePolicy(Ord(mpSkip) + aPolicy);
  Result.Limit := 1 + DrawIntervalScenario(aSeed, 5);
  if aPolicy = 3 then
  begin
    Result.ExplicitCatchUp := True;
    Result.Policy := mpCatchUpAll;
    Result.Limit := 1;
  end;
  Result.PeriodMs := cPeriods[aPeriod];
  Result.PhaseUs := aPhase * 437;
  Result.StartMs := lTransition - 2 * cHour + DrawIntervalScenario(aSeed, 4 * cHour + 1);
  if aBounds in [3, 4, 9] then
    Result.StartMs := lTransition - 2 * Result.PeriodMs - DrawIntervalScenario(aSeed, Result.PeriodMs);
  lWall := IntervalReferenceWall(Result.Zone, Result.StartMs + Result.PeriodMs);
  lFromFraction := 0;
  lToFraction := 0;
  case aBounds of
    1: Result.FromMs := lWall + DrawIntervalScenario(aSeed, 3) - 1;
    2: Result.ToMs := lWall + DrawIntervalScenario(aSeed, 3) - 1;
    3: Result.FromMs := lTransition + (Result.Zone.BeforeMs + Result.Zone.AfterMs) div 2;
    4: Result.FromMs := IntervalReferenceWall(Result.Zone,
         lTransition + (2 * DrawIntervalScenario(aSeed, 2) - 1) * 900000);
    5: begin Result.FromMs := lWall; Result.ToMs := lWall; end;
    6: begin Result.FromMs := lWall + 1; Result.ToMs := lWall; end;
    7: Result.FromMs := lWall + 240 * Int64(cHour);
    8: begin Result.FromMs := lWall - 1; Result.ToMs := lWall + 2 * Result.PeriodMs - 1;
         lFromFraction := 1; lToFraction := 3; end;
    9: begin Result.FromMs := lTransition + (Result.Zone.BeforeMs + Result.Zone.AfterMs) div 2;
         lToFraction := 2; Result.ToMs := Result.FromMs + 4 * Result.PeriodMs; end;
    10: Result.FromMs := lWall + Result.PeriodMs + 1;
    11: begin Result.FromMs := lWall - 1; Result.ToMs := lWall;
          lFromFraction := 3; lToFraction := 1; end;
  end;
  MakeIntervalBound(Result.FromMs, Result.FromDate, lFromFraction);
  MakeIntervalBound(Result.ToMs, Result.ToDate, lToFraction);

  lPass := Result.StartMs + Result.PeriodMs;
  case aWake of
    1: Dec(lPass);
    2: Inc(lPass, Result.PeriodMs div 2);
    3: Inc(lPass, (3 + DrawIntervalScenario(aSeed, 6)) * Result.PeriodMs);
  end;
  lCount := 1 + DrawIntervalScenario(aSeed, 4);
  SetLength(Result.Passes, lCount);
  for i := 0 to lCount - 1 do
  begin
    Result.Passes[i] := lPass;
    Inc(lPass, 1 + DrawIntervalScenario(aSeed, 3 * Result.PeriodMs));
  end;
end;

function LiteralIntervalCase(const aExample: Integer): TIntervalReferenceCase;
const
  cHour = 3600000;
  cMinute = 60000;
var
  lTransition: Int64;
begin
  Result := Default(TIntervalReferenceCase);
  Result.Policy := mpCatchUpAll;
  Result.PeriodMs := 1000;
  Result.Limit := 2;
  case aExample of
    0:
      begin
        Result.Zone := IntervalReferenceZone(1);
        lTransition := Result.Zone.TransitionMs;
        Result.StartMs := lTransition - 2300;
        Result.FromMs := lTransition + cHour + 2000;
        Result.ToMs := lTransition + 2 * cHour + 3000;
        Result.Passes := [lTransition, lTransition + 2000];
      end;
    1:
      begin
        Result.Zone := IntervalReferenceZone(0);
        lTransition := Result.Zone.TransitionMs;
        Result.StartMs := lTransition;
        Result.PhaseUs := 437;
        Result.ToMs := lTransition + 1000;
        Result.Passes := [lTransition + 1000];
      end;
    2, 3:
      begin
        Result.Zone := IntervalReferenceZone(2);
        lTransition := Result.Zone.TransitionMs;
        Result.StartMs := lTransition - 3000;
        Result.FromMs := lTransition + 2 * cHour - 2025;
        if aExample = 2 then
          Result.Passes := [lTransition + 5000, lTransition + cHour]
        else begin
          Result.Mode := ivFixedDelay;
          Result.Passes := [lTransition - 1000, lTransition + 2000,
            lTransition + cHour - 2010, lTransition + cHour];
        end;
      end;
    4:
      begin
        Result.Zone := IntervalReferenceZone(2);
        lTransition := Result.Zone.TransitionMs;
        Result.PeriodMs := 7 * cMinute;
        Result.StartMs := lTransition - 17 * cMinute;
        Result.FromMs := lTransition + cHour + 39 * cMinute + 30000;
        Result.Limit := 5;
        Result.Passes := [lTransition + 53 * cMinute];
      end;
  else
    Result.Zone := IntervalReferenceZone(0);
    lTransition := Result.Zone.TransitionMs;
    Result.StartMs := lTransition;
    Result.Limit := 1;
    Result.ExplicitCatchUp := True;
    Result.Passes := [lTransition + 5000, lTransition + 6000, lTransition + 7000];
  end;
  MakeIntervalBound(Result.FromMs, Result.FromDate, 0);
  MakeIntervalBound(Result.ToMs, Result.ToDate, 0);
end;

procedure SetDrainIntervalLimit(const aCron: TmaxCron; const aEvent: IMaxCronEvent;
  const aCase: TIntervalReferenceCase);
begin
  if (aCase.Policy <> mpCatchUpAll) or (aCase.Mode <> ivFixedRate) then Exit;
  aCron.DefaultMisfirePolicy := mpCatchUpAll;
  aCron.DefaultMisfireCatchUpLimit := 100000;
  if aCase.ExplicitCatchUp then aEvent.MisfirePolicy := mpDefault;
end;

procedure CheckIntervalSavedThrough(const aPosition: TIntervalSavedPosition; const aExpectedMs: Int64;
  const aContext: string);
begin
  Assert.AreEqual<Int64>(aExpectedMs, CronDateTimeToMs(aPosition.State[0].CompletedThrough),
    aContext + ' CompletedThrough');
end;

procedure TTestRestartCatchUp.SetIntervalScenarioClock(const aCase: TIntervalReferenceCase;
  const aMs: Int64);
begin
  fNow := aMs * cCronUsPerMs + aCase.PhaseUs;
  fMono := 100000000 + (aMs - aCase.StartMs) * cCronUsPerMs + aCase.PhaseUs;
end;

function TTestRestartCatchUp.CaptureSteppedPosition(const aCron: TmaxCron; const aStore: IMaxCronScheduleStore;
  const aFirstUnsettled: Integer): TIntervalSavedPosition;
const
  cStepsUs: array[0..3] of Integer = (-1, 1, 400, -400);
var
  lBaseline: TIntervalSavedPosition;
  lStep, lSkew, lMonoReads, lUtcReads: Integer;
  lContext: string;
begin
  lBaseline := CaptureIntervalPosition(aCron, aStore, fNow, aFirstUnsettled);
  try
    for lStep in cStepsUs do
    begin
      lSkew := lStep;
      lMonoReads := 0;
      lUtcReads := 0;
      SetMaxCronUtcClockHook(
        function: Int64
        begin
          Inc(lUtcReads);
          Result := fNow;
          if lSkew > 0 then Inc(Result, lSkew);
        end);
      SetMaxCronMonotonicClockHook(
        function: Int64
        begin
          Inc(lMonoReads);
          Result := fMono;
          if (lMonoReads = 2) and (lSkew < 0) then Dec(Result, lSkew);
        end);
      Result := CaptureIntervalPosition(aCron, aStore, fNow, aFirstUnsettled);
      lContext := ' save offset ' + IntToStr(lSkew);
      Assert.AreEqual(2, lMonoReads, 'accepted monotonic reads' + lContext);
      Assert.AreEqual(2, lUtcReads, 'accepted UTC reads' + lContext);
      Assert.AreEqual<TDateTime>(lBaseline.State[0].CompletedThrough, Result.State[0].CompletedThrough,
        'checkpoint' + lContext);
      Assert.AreEqual<TDateTime>(lBaseline.State[0].NextSchedule, Result.State[0].NextSchedule,
        'saved deadline' + lContext);
    end;
  finally
    SetMaxCronUtcClockHook(function: Int64 begin Result := fNow; end);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMono; end);
  end;
end;

procedure TTestRestartCatchUp.CheckIntervalCheckpointCase(const aCase: TIntervalReferenceCase;
  const aContext: string);
var
  lChange: TZoneChange;
  lLive, lRestored: TmaxCron;
  lLiveEvent, lRestoredEvent: IMaxCronEvent;
  lStore, lReplayStore: IMaxCronScheduleStore;
  lState: TIntervalReferenceState;
  lPositions: TArray<TIntervalSavedPosition>;
  lPosition: TIntervalSavedPosition;
  lActual, lExpected, lBatch, lReplay: TArray<Int64>;
  lFirst, lPriorThrough, lExpectedThrough, lNow, lDrain: Int64;
  lBefore, lBeforePositions, i, j: Integer;
  lCapture: Boolean;
begin
  lChange.UtcMs := aCase.Zone.TransitionMs;
  lChange.OffsetMs := aCase.Zone.AfterMs;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('checkpoint test',
    TFakeZoneSource.Create(aCase.Zone.BeforeMs, [lChange]))));
  // The reference wall clock is the explicit offset table, independent of product rules.
  SetMaxCronWallClockHook(
    function: Int64
    begin
      Result := IntervalReferenceWall(aCase.Zone, fNow div cCronUsPerMs) * cCronUsPerMs + aCase.PhaseUs;
    end);
  SetIntervalScenarioClock(aCase, aCase.StartMs);
  lState.ThroughMs := aCase.StartMs;
  lState.DeadlineMs := aCase.StartMs + aCase.PeriodMs;
  lFirst := IntervalReferenceFirstUtc(aCase.Zone, aCase.FromMs);
  if lFirst > lState.DeadlineMs then lState.DeadlineMs := lFirst;
  lState.WakeMs := lState.DeadlineMs;
  lState.Enabled := (aCase.ToMs = 0) or
    (IntervalReferenceWall(aCase.Zone, aCase.StartMs) * cCronUsPerMs + aCase.PhaseUs <=
      aCase.ToMs * cCronUsPerMs);

  lLive := TmaxCron.Create(ctPortable);
  lRestored := nil;
  try
    lStore := TRestartStore.Create;
    lLive.ScheduleStore := lStore;
    lLive.DefaultMisfirePolicy := aCase.Policy;
    lLive.DefaultMisfireCatchUpLimit := aCase.Limit;
    lLiveEvent := lLive.AddInterval('interval checkpoint positions', aCase.PeriodMs, aCase.Mode);
    if aCase.ExplicitCatchUp then lLiveEvent.MisfirePolicy := mpCatchUpAll;
    lLiveEvent.ValidFrom := aCase.FromDate;
    lLiveEvent.ValidTo := aCase.ToDate;
    lLiveEvent.InvokeMode := imMainThread;
    lCapture := True;
    lLiveEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if lCapture then
          lPositions := lPositions + [CaptureSteppedPosition(lLive, lStore, Length(lActual))];
        CollectIntervalIdentity(lActual);
      end;
    lLiveEvent.Run;
    lPosition := CaptureSteppedPosition(lLive, lStore, 0);
    CheckIntervalSavedThrough(lPosition, IntervalReferenceSaved(lState, aCase.PeriodMs), aContext + ' before delivery');
    lPositions := [lPosition];

    for lNow in aCase.Passes do
    begin
      SetIntervalScenarioClock(aCase, lNow);
      lBefore := Length(lActual);
      lBeforePositions := Length(lPositions);
      lPriorThrough := lState.ThroughMs;
      lBatch := IntervalReferencePass(lState, aCase, lNow, aCase.Limit);
      lLive.TickAtUtcUs(fNow);
      AssertIntervalSlots(lBatch, Copy(lActual, lBefore), aContext + ' live pass');
      Assert.AreEqual(lState.Enabled, lLiveEvent.Enabled, aContext + ' pass enabled');
      Assert.AreEqual<NativeInt>(Length(lBatch), Length(lPositions) - lBeforePositions, aContext + ' in-flight positions');
      for j := 0 to High(lBatch) do
      begin
        if j > 0 then lPriorThrough := lBatch[j - 1];
        lExpectedThrough := lBatch[j] - aCase.PeriodMs;
        if lPriorThrough < lExpectedThrough then lExpectedThrough := lPriorThrough;
        CheckIntervalSavedThrough(lPositions[lBeforePositions + j], lExpectedThrough, aContext + ' in flight');
      end;
      lExpected := lExpected + lBatch;
      lPosition := CaptureSteppedPosition(lLive, lStore, Length(lActual));
      CheckIntervalSavedThrough(lPosition, IntervalReferenceSaved(lState, aCase.PeriodMs), aContext + ' after pass');
      lPositions := lPositions + [lPosition];
    end;

    lCapture := False;
    lDrain := aCase.Passes[High(aCase.Passes)] + aCase.PeriodMs;
    SetDrainIntervalLimit(lLive, lLiveEvent, aCase);
    lExpected := lExpected + IntervalReferencePass(lState, aCase, lDrain, 100000);
    SetIntervalScenarioClock(aCase, lDrain);
    lLive.TickAtUtcUs(fNow);
    AssertIntervalSlots(lExpected, lActual, aContext + ' live with drain');
    Assert.AreEqual(lState.Enabled, lLiveEvent.Enabled, aContext + ' final live enabled');
    lExpectedThrough := IntervalReferenceSaved(lState, aCase.PeriodMs);
    CheckIntervalSavedThrough(CaptureSteppedPosition(lLive, lStore, Length(lActual)),
      lExpectedThrough, aContext + ' final live');

    for i := 0 to High(lPositions) do
    begin
      lPosition := lPositions[i];
      SetIntervalScenarioClock(aCase, lPosition.UtcUs div cCronUsPerMs);
      lReplayStore := TRestartStore.Create;
      lReplayStore.Save(lPosition.State);
      lReplay := nil;
      lRestored := TmaxCron.Create(ctPortable);
      lRestored.ScheduleStore := lReplayStore;
      lRestored.DefaultMisfirePolicy := aCase.Policy;
      lRestored.DefaultMisfireCatchUpLimit := aCase.Limit;
      Assert.AreEqual(1, lRestored.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
        begin
          lRestoredEvent := aEvent;
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lReplay);
            end;
        end), aContext + ' restored row');
      lRestored.TickAtUtcUs(fNow);
      for lNow in aCase.Passes do
        if lNow > lPosition.UtcUs div cCronUsPerMs then
        begin
          SetIntervalScenarioClock(aCase, lNow);
          lRestored.TickAtUtcUs(fNow);
        end;
      SetDrainIntervalLimit(lRestored, lRestoredEvent, aCase);
      SetIntervalScenarioClock(aCase, lDrain);
      lRestored.TickAtUtcUs(fNow);
      AssertIntervalSlots(lActual, lReplay, aContext + ' replay position ' + IntToStr(i), lPosition.FirstUnsettled);
      Assert.AreEqual(lState.Enabled, lRestoredEvent.Enabled, aContext + ' final restored enabled');
      CheckIntervalSavedThrough(CaptureSteppedPosition(lRestored, lReplayStore, 0),
        lExpectedThrough, aContext + ' final restored');
      Assert.AreEqual<UInt64>(lLiveEvent.NumOfExecutionsPerformed, lRestoredEvent.NumOfExecutionsPerformed,
        aContext + ' restored execution count');
      lRestoredEvent := nil;
      FreeAndNil(lRestored);
    end;
  finally
    lRestoredEvent := nil;
    lLiveEvent := nil;
    lRestored.Free;
    lLive.Free;
    SetMaxCronWallClockHook(nil);
  end;
end;

procedure TTestRestartCatchUp.CheckIntervalBatchEdit(const aSize, aPosition: Integer;
  const aEdit: TIntervalBatchEdit; const aMode: TmaxCronIntervalMode; const aPolicy: TmaxCronMisfirePolicy; const aWait: TIntervalEditWait;
  const aExpires: Boolean);
var
  lSelected, lExpected, lActual: TArray<Int64>;
  i, lSlot, lUpper, lLower: Integer;
  lWakeUs: Int64;
  lDidEdit: Boolean;
  lThread: TThread;
  lPublished, lEntered, lWaiting, lEdited: TEvent;
  lAdmissions: Integer;
  lStarted: UInt64;
  lContext: string;
begin
  Start;
  lEntered := TEvent.Create(nil, True, False, '');
  lWaiting := TEvent.Create(nil, True, False, '');
  lEdited := TEvent.Create(nil, True, False, '');
  try
    lAdmissions := 0;
    if aWait in [iewPermit, iewWorker] then
    begin
      fEvent.InvokeMode := imThread;
      fEvent.OverlapMode := omAllowOverlap;
      if aWait = iewPermit then fCron.GlobalMaxConcurrentCallbacks := 1;
      SetMaxCronAdmissionHook(
        procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
        begin
          // Publish ticket two only when ticket one owns the first callback.
          if (aPoint = cCronBeforeExecutionForTests) and (TInterlocked.Increment(lAdmissions) = 2) then
            if lEntered.WaitFor(10000) <> wrSignaled then raise Exception.Create('first callback timeout');
          if (aWait = iewPermit) and (aPoint = cCronPermitWaitForTests) then lWaiting.SetEvent;
          if (aWait = iewWorker) and (aPoint = cCronWorkerClaimForTests) and
            (lEntered.WaitFor(0) = wrSignaled) then
          begin
            lWaiting.SetEvent;
            // The test checks the edit and both terminal outcomes after draining.
            lEdited.WaitFor(10000);
          end;
        end);
    end;
    if aWait = iewSerial then fEvent.OverlapMode := omSerialize;
    if aWait = iewCoalesce then fEvent.OverlapMode := omSerializeCoalesce;
    fCron.DefaultMisfireCatchUpLimit := aSize + 1;
    fCron.DefaultMisfirePolicy := aPolicy;
    if aMode = ivFixedDelay then fEvent.EventPlan := '@every 1s fixed-delay'
    else fEvent.EventPlan := '@every 1s';
    lWakeUs := Int64(aSize) * 1000000 + 500000;
    if aExpires then
    begin
      fEvent.ValidTo := CronInstantUsToDateTime(fBase + aSize * 1000000);
      Inc(lWakeUs, 500000);
    end else
      fEvent.ValidTo := CronInstantUsToDateTime(fBase + (aSize + 10) * 1000000);
    // Skip delivers only when a single slot is due. Fixed delay selects the
    // first eligible slot and fixed-rate fire-once selects the last.
    if aPolicy = mpSkip then
    begin
      if (aSize = 1) and not aExpires then lSelected := [Int64(1)];
    end else if aMode = ivFixedDelay then
      lSelected := [Int64(1)]
    else if aPolicy = mpFireOnceNow then
      lSelected := [Int64(aSize)]
    else
      for i := 1 to aSize do
        lSelected := lSelected + [Int64(i)];
    lUpper := aPosition + (aSize - aPosition) div 2;
    lLower := aPosition + 2;
    for i := 0 to High(lSelected) do
    begin
      lSlot := Integer(lSelected[i]);
      if (i < aPosition) or (aEdit = ibeNone) or
        ((aEdit = ibeEnable) and not aExpires) or
        (aExpires and (((aEdit = ibeValidTo) and (lSlot <= lUpper)) or
          ((aEdit = ibeValidFrom) and (lSlot >= lLower)))) then
        lExpected := lExpected + [fBase div cCronUsPerMs + lSlot * 1000];
    end;
    lDidEdit := False;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lActual);
        if Length(lActual) <> aPosition then Exit;
        if aWait in [iewPermit, iewWorker] then
        begin
          lEntered.SetEvent;
          if lWaiting.WaitFor(10000) <> wrSignaled then Exit;
        end;
        lDidEdit := True;
        case aEdit of
          ibeDisable: aSender.Enabled := False;
          ibeValidTo: aSender.ValidTo := CronInstantUsToDateTime(fBase + lUpper * 1000000);
          ibeValidFrom: aSender.ValidFrom := CronInstantUsToDateTime(fBase + lLower * 1000000);
          ibeInterval: aSender.EventPlan := '@every 2s';
          ibeCron: aSender.EventPlan := '0 0 1 1 * 2027 0 0';
          ibeStop: aSender.Stop;
          ibeDelete: fCron.Delete(aSender);
          ibeEnable: aSender.Enabled := True;
          ibeReenable:
            begin
              aSender.Enabled := False;
              aSender.Enabled := True;
            end;
        end;
        lEdited.SetEvent;
      end;
    fEvent.Run;
    if aWait in [iewMain, iewSerial, iewCoalesce] then
    begin
      // Publish the entire batch before pumping callback k.
      Inc(fNow, lWakeUs);
      Inc(fMono, lWakeUs);
      lPublished := TEvent.Create(nil, True, False, '');
      try
        lThread := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              fCron.TickAtUtcUs(fNow);
            finally
              lPublished.SetEvent;
            end;
          end);
        lThread.FreeOnTerminate := False;
        try
          lThread.Start;
          Assert.IsTrue(lPublished.WaitFor(5000) = wrSignaled, 'expiry batch published');
          lThread.WaitFor;
          while CheckSynchronize(0) do
          begin
            // A serialized successor can be queued by the preceding callback.
          end;
        finally
          lThread.Free;
        end;
      finally
        lPublished.Free;
      end;
    end else
      Advance(lWakeUs);
    if aWait in [iewWorker, iewPermit] then
    begin
      lStarted := TThread.GetTickCount64;
      while (GetMaxCronLiveExecutionsForTests(fCron) <> 0) and (TThread.GetTickCount64 - lStarted < 12000) do
        TThread.Sleep(1);
      Assert.AreEqual(0, GetMaxCronLiveExecutionsForTests(fCron), 'both background executions finished');
    end;
    lContext := Format('size=%d callback=%d edit=%d mode=%d policy=%d wait=%d expires=%d',
      [aSize, aPosition, Ord(aEdit), Ord(aMode), Ord(aPolicy), Ord(aWait), Ord(aExpires)]);
    Assert.AreEqual(aPosition <= Length(lSelected), lDidEdit, lContext + ' callback reached');
    AssertIntervalSlots(lExpected, lActual, lContext);
    if (aEdit = ibeDisable) and lDidEdit then
    begin
      Assert.IsFalse(fEvent.Enabled);
      Assert.IsFalse(Saved.Enabled, 'explicit disable intent survives save');
    end;
    if (aWait <> iewInline) and (aEdit in [ibeNone, ibeValidFrom, ibeValidTo]) then
    begin
      Assert.AreEqual<UInt64>(Length(lExpected), fEvent.NumOfExecutionsPerformed, lContext + ' starts');
      if aExpires or (aEdit = ibeNone) then lWakeUs := aSize * 1000000;
      Assert.AreEqual<Int64>(fBase + lWakeUs, GetMaxCronCompletedThroughForTests(fEvent),
        lContext + ' settled prefix');
    end;
  finally
    lWaiting.SetEvent;
    lEdited.SetEvent;
    Finish;
    SetMaxCronAdmissionHook(nil);
    lEntered.Free;
    lWaiting.Free;
    lEdited.Free;
  end;
end;

procedure TTestRestartCatchUp.CheckRevocationCase(const aEdit: TIntervalBatchEdit; const aMode: TmaxCronIntervalMode;
  const aPolicy: TmaxCronMisfirePolicy; const aLimit: Integer; const aExpires: Boolean; const aExample: Integer);
type
  TPosition = record
    Rows: TArray<TMaxCronPersistedEvent>;
    Prefix: TArray<Int64>;
    InWindow: Boolean;
  end;
var
  lPositions: TArray<TPosition>;
  lActual, lReference, lCombined: TArray<Int64>;
  lPublished: TEvent;
  lThread: TThread;
  lReplay, lMatched: TmaxCron;
  lStore: IMaxCronScheduleStore;
  lEvent: IMaxCronEvent;
  lPlan, lContext, lCaptureError: string;
  lWake, lMono, lBaseMs, lSlotsDue: Int64;
  lReferenceEnabled, lReplayEnabled, lHorizonEnabled: Boolean;
  i, j, lCountBefore, lPublishedCount: Integer;
  lCapture: TThreadProcedure;
  lEditApplied, lInsideCallback, lInWindow: Boolean;

  procedure TickHorizon(const aCron: TmaxCron);
  var
    k: Integer;
  begin
    for k := 1 to 5 do
    begin
      fNow := lWake + Int64(k) * 1000000;
      fMono := lMono + Int64(k) * 1000000;
      aCron.TickAtUtcUs(fNow);
    end;
  end;

begin
  lCapture := procedure
  var
    lPos: TPosition;
  begin
    if (aEdit = ibeInsideReset) and not lEditApplied and (lPublishedCount > 0) then Exit;
    // A reset settles the queued followers. Only the callback making the edit is still running.
    lPos.InWindow := lInWindow and ((aEdit <> ibeInsideReset) or lInsideCallback);
    fCron.SaveScheduleState;
    Assert.IsTrue(fStore.TryLoad(lPos.Rows), lContext + ' saved');
    if Length(lPos.Rows) > 0 then
      Assert.AreEqual<UInt64>(Length(lActual) - Ord(lInsideCallback), lPos.Rows[0].NumOfExecutionsPerformed, lContext + ' saved charges');
    lPos.Prefix := Copy(lActual, 0, Length(lActual) - Ord(lInsideCallback));
    lPositions := lPositions + [lPos];
  end;
  lEditApplied := False;
  lInsideCallback := False;
  lInWindow := False;
  lPublishedCount := 0;
  lReferenceEnabled := False;
  lHorizonEnabled := False;
  Start;
  lThread := nil;
  lPublished := TEvent.Create(nil, True, False, '');
  try
    lContext := Format('edit=%d mode=%d policy=%d limit=%d expires=%d',
      [Ord(aEdit), Ord(aMode), Ord(aPolicy), aLimit, Ord(aExpires)]);
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := aPolicy;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lPlan := '@every 1s';
    if aMode = ivFixedDelay then lPlan := lPlan + ' fixed-delay';
    if not (aExample in [1, 4, 5]) then lPlan := lPlan + ' limit ' + IntToStr(aLimit);
    fEvent.EventPlan := lPlan;
    fEvent.OverlapMode := omAllowOverlap;
    if aExpires then fEvent.ValidTo := CronInstantUsToDateTime(fBase + aLimit * 1000000)
    else fEvent.ValidTo := CronInstantUsToDateTime(fBase + 20000000);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lActual);
        if (aEdit = ibeInsideReset) and (lPublishedCount > 0) and not lEditApplied then
        begin
          lEditApplied := True;
          lInWindow := True;
          lInsideCallback := True;
          try
            if aExample = 4 then aSender.ValidTo := CronInstantUsToDateTime(fBase + 10000000)
            else aSender.EventPlan := '@every 500ms limit ' + IntToStr(aLimit);
            lCapture();
          finally
            lInsideCallback := False;
          end;
        end;
      end;
    fEvent.Run;
    lSlotsDue := aLimit;
    if (aPolicy = mpSkip) and not aExpires then lSlotsDue := 1;
    fNow := fBase + lSlotsDue * 1000000 + 500000 + Ord(aExpires) * 500000;
    fMono := 100000000 + fNow - fBase;
    if aExample = 5 then
    begin
      fNow := fBase + 5500000;
      fMono := 100000000 + 5500000;
    end;
    lWake := fNow;
    lMono := fMono;
    lThread := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lPublished.SetEvent;
        end;
      end);
    lThread.FreeOnTerminate := False;
    ResetMaxCronExecutionCountsForTests;
    lThread.Start;
    Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'batch published');
    Assert.AreEqual<NativeInt>(0, Length(lActual), 'queue held before edit');
    lPublishedCount := GetMaxCronExecutionCountsForTests.Admitted;
    lInWindow := (lPublishedCount > 0) and not (aEdit in [ibeNone, ibeSamePlan, ibeInsideReset]) and
      ((aEdit <> ibeEnable) or not fEvent.Enabled);
    case aEdit of
      ibeDisable: fEvent.Enabled := False;
      ibeValidFrom: fEvent.ValidFrom := CronInstantUsToDateTime(fBase + aLimit * 1000000);
      ibeValidTo:
        if aExpires then fEvent.ValidTo := CronInstantUsToDateTime(fBase + 1000000)
        else fEvent.ValidTo := CronInstantUsToDateTime(fBase + 10000000);
      ibeInterval: fEvent.EventPlan := '@every 500ms limit ' + IntToStr(aLimit);
      ibeCron: fEvent.EventPlan := '0 0 1 1 * 2027 0 0';
      ibeStop: fEvent.Stop;
      ibeDelete: fCron.Delete(fEvent);
      ibeWiden: fEvent.ValidTo := CronInstantUsToDateTime(fBase + 10000000);
      ibeEnable: fEvent.Enabled := True;
      ibeSamePlan: fEvent.EventPlan := lPlan;
      ibeRun: fEvent.Run;
      ibeReenable:
        begin
          fEvent.Enabled := False;
          fEvent.Enabled := True;
        end;
    end;
    lCapture();
    SetMaxCronBeforeQueuedAcquireHook(
      procedure(const aEvent: IMaxCronEvent)
      begin
        try
          lCapture();
        except
          on E: Exception do lCaptureError := E.Message;
        end;
      end);
    while CheckSynchronize(0) do
    begin
      // The hook captures the boundary before each queued execution is claimed.
    end;
    SetMaxCronBeforeQueuedAcquireHook(nil);
    Assert.AreEqual('', lCaptureError, 'snapshot inside the queue hook');
    lInWindow := False;
    lCapture();
    if (aEdit = ibeInsideReset) and (lPublishedCount > 0) then
      Assert.AreEqual<NativeInt>(lPublishedCount + 1, Length(lPositions), lContext + ' all post-edit positions')
    else Assert.AreEqual<NativeInt>(lPublishedCount + 2, Length(lPositions), lContext + ' all drain positions');
    if aExample in [1, 2, 3] then
    begin
      Assert.AreEqual<NativeInt>(5, Length(lPositions), 'three physical queue entries');
      Assert.AreEqual<NativeInt>(0, Length(lActual), 'no superseded callback started');
    end;
    if aExpires and (aEdit = ibeValidFrom) and (aMode = ivFixedRate) and (aPolicy = mpCatchUpAll) then
      AssertIntervalSlots([lBaseMs + Int64(aLimit) * 1000], lActual, 'only the surviving expired slot');
    if aExample = 4 then
      AssertIntervalSlots([lBaseMs + 1000], lActual, 'only the first live callback survives the reset');
    if aExample = 5 then
    begin
      AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lActual, 'expired live batch');
      Assert.IsFalse(fEvent.Enabled, 'widened event stays expired live');
    end;
    lCountBefore := Length(lActual);
    Assert.AreEqual<UInt64>(lCountBefore, GetMaxCronExecutionChargesForTests(fEvent), lContext + ' drained charges');
    TickHorizon(fCron);
    Assert.AreEqual<UInt64>(Length(lActual), GetMaxCronExecutionChargesForTests(fEvent), lContext + ' live charges');
    if aExample = 3 then
      AssertIntervalSlots([lBaseMs + 4500, lBaseMs + 5500, lBaseMs + 6500], lActual, 'live capacity after reset');
    // Establish the reference with the fully drained snapshot first.
    for i := High(lPositions) downto 0 do
    begin
      lCombined := Copy(lPositions[i].Prefix);
      fNow := lWake;
      fMono := lMono;
      lStore := TRestartStore.Create;
      lStore.Save(lPositions[i].Rows);
      lReplay := TmaxCron.Create(ctPortable);
      try
        lReplay.ScheduleStore := lStore;
        lReplay.DefaultMisfirePolicy := aPolicy;
        lReplay.DefaultMisfireCatchUpLimit := 10;
        Assert.AreEqual<Integer>(Length(lPositions[i].Rows), lReplay.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aEvent;
            aEvent.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              begin
                CollectIntervalIdentity(lCombined);
              end;
          end), 'restored rows');
        if lEvent <> nil then
          Assert.AreEqual<UInt64>(lPositions[i].Rows[0].NumOfExecutionsPerformed, lEvent.NumOfExecutionsPerformed, 'persisted starts');
        if Length(lPositions[i].Rows) > 0 then
          Assert.AreEqual(lPositions[i].Rows[0].Enabled and
            ((aEdit = ibeCron) or (aExample in [1, 4, 5]) or (lEvent.NumOfExecutionsPerformed < UInt64(aLimit))),
            lEvent.Enabled, lContext + ' restored enabled intent');
        lReplay.TickAtUtcUs(fNow);
        if (aExample = 4) and lPositions[i].InWindow then
        begin
          Assert.AreEqual(cMaxCronDetachedJournalVersion, lPositions[i].Rows[0].DetachedIntervalJournalVersion,
            'reset inside started callback records detached journal');
          AssertIntervalSlots([lBaseMs + 1000], lPositions[i].Rows[0].DetachedIntervalDueUtcMs,
            'only the started pre-reset slot is journaled');
          AssertIntervalSlots([lBaseMs + 1000], Copy(lCombined, Length(lPositions[i].Prefix)),
            'reset at +3.5 s replays only the started pre-reset slot at first wake');
        end;
        if (aExample = 5) and (i = 0) then
        begin
          Assert.IsFalse(lPositions[i].Rows[0].Enabled, 'widened expired event stays disabled in snapshot');
          Assert.AreEqual(cMaxCronDetachedJournalVersion, lPositions[i].Rows[0].DetachedIntervalJournalVersion,
            'widened expired batch records detached journal');
          AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000],
            lPositions[i].Rows[0].DetachedIntervalDueUtcMs, 'exact expired batch is journaled');
          AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000],
            lCombined, 'widened expired replay delivers only the pre-expiry slots');
        end;
        // Compare restored intent at the same completed prefix. In particular,
        // restore enforces a reached limit even before the next live limit check.
        lReplay.SaveScheduleState;
        lMatched := TmaxCron.Create(ctPortable);
        try
          lMatched.ScheduleStore := lStore;
          lReplayEnabled := lMatched.RestoreScheduleState <> 0;
          if lReplayEnabled then lReplayEnabled := lMatched.Snapshot[0].Enabled;
        finally
          lMatched.Free;
        end;
        if i = High(lPositions) then lReferenceEnabled := lReplayEnabled
        else Assert.AreEqual(lReferenceEnabled, lReplayEnabled, lContext + ' enabled after replay');
        TickHorizon(lReplay);
        lReplayEnabled := (lEvent <> nil) and lEvent.Enabled;
        if i = High(lPositions) then lHorizonEnabled := lReplayEnabled
        else Assert.AreEqual(lHorizonEnabled, lReplayEnabled, lContext + ' enabled after common wakes');
        if aExample = 1 then
          AssertIntervalSlots([lBaseMs + 4500, lBaseMs + 5500, lBaseMs + 6500, lBaseMs + 7500, lBaseMs + 8500], lCombined, 'restored reset deadlines');
        if aExample = 2 then
        begin
          Assert.IsFalse(lPositions[i].Rows[0].Enabled, 'disabled replacement persisted');
          Assert.AreEqual<NativeInt>(0, Length(lCombined), 'disabled replacement replay');
        end;
        if lEvent <> nil then
        begin
          Assert.AreEqual<UInt64>(lPositions[i].Rows[0].NumOfExecutionsPerformed + UInt64(Length(lCombined) - Length(lPositions[i].Prefix)), lEvent.NumOfExecutionsPerformed, lContext + ' total starts');
          Assert.AreEqual<UInt64>(lPositions[i].Rows[0].NumOfExecutionsPerformed + UInt64(Length(lCombined) - Length(lPositions[i].Prefix)), GetMaxCronExecutionChargesForTests(lEvent), lContext + ' replay charges');
        end;
        if i = High(lPositions) then lReference := Copy(lCombined)
        else AssertIntervalSlots(lReference, lCombined, lContext + ' save position ' + IntToStr(i));
        Assert.AreEqual<NativeInt>(Length(lActual), Length(lCombined), lContext + ' live limit capacity');
        for j := lCountBefore to High(lActual) do
          Assert.AreEqual<Int64>(lActual[j], lCombined[j], lContext + ' live suffix');
      finally
        lEvent := nil;
        lReplay.Free;
      end;
    end;
  finally
    SetMaxCronBeforeQueuedAcquireHook(nil);
    if lThread <> nil then lThread.Free;
    while CheckSynchronize(0) do
    begin
      // Release queued references on an assertion failure.
    end;
    lCapture := nil;
    Finish;
    lPublished.Free;
  end;
end;

procedure TTestRestartCatchUp.CheckReservedWake(const aRefund: Boolean);
var
  lPublisher: TThread;
  lPublished: TEvent;
  lSlots: TArray<Int64>;
  lTicks, lSpins, lErrors, lStart: UInt64;
  lReject: Boolean;
begin
  Start;
  lPublisher := nil;
  lPublished := TEvent.Create(nil, True, False, '');
  try
    fEvent.EventPlan := '@every 1s limit 1';
    fEvent.OverlapMode := omAllowOverlap;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lSlots);
      end;
    fEvent.Run;
    Inc(fNow, 1000000);
    Inc(fMono, 1000000);
    ResetMaxCronExecutionCountsForTests;
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lPublished.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'first ticket published');
    Assert.AreEqual(1, GetMaxCronExecutionCountsForTests.Admitted, 'one reservation');

    Inc(fNow, 1250000);
    Inc(fMono, 1250000);
    fCron.StartTimerForTests(1000);
    lStart := TThread.GetTickCount64;
    repeat
      TThread.Sleep(1);
      fCron.GetTimerDiagnosticsForTests(lTicks, lSpins, lErrors);
    until (lTicks > 0) or (TThread.GetTickCount64 - lStart > 5000);
    // Keep both clocks and the queued callback fixed across the overdue wake.
    TThread.Sleep(150);
    fCron.GetTimerDiagnosticsForTests(lTicks, lSpins, lErrors);
    Assert.AreEqual<NativeInt>(0, Length(lSlots), 'queue held');
    Assert.IsTrue((lTicks > 0) and (lTicks <= 20), 'ticks during hold ' + UIntToStr(lTicks));
    Assert.AreEqual<UInt64>(0, lSpins, 'spin guards during hold');
    Assert.AreEqual<UInt64>(0, lErrors, 'timer errors');
    Assert.AreEqual<Int64>(fBase + 2000000, CronDateTimeToInstantUs(fEvent.NextSchedule), 'retained deadline');

    lReject := aRefund;
    SetMaxCronBeforeQueuedAcquireHook(
      procedure(const aEvent: IMaxCronEvent)
      begin
        if lReject then
        begin
          lReject := False;
          raise Exception.Create('release the first unstarted reservation');
        end;
      end);
    lStart := TThread.GetTickCount64;
    repeat
      CheckSynchronize(0);
      if (Length(lSlots) <> 0) and (aRefund or not fEvent.Enabled) then Break;
      TThread.Sleep(1);
    until TThread.GetTickCount64 - lStart > 5000;
    if aRefund then
      AssertIntervalSlots([fBase div cCronUsPerMs + 2000], lSlots, 'refund wakes the retained due slot')
    else begin
      AssertIntervalSlots([fBase div cCronUsPerMs + 1000], lSlots, 'reserved slot actually started');
      Assert.IsFalse(fEvent.Enabled, 'parked limit rechecked after start');
    end;
    Assert.AreEqual<UInt64>(1, GetMaxCronExecutionChargesForTests(fEvent), 'one actual start charged');
  finally
    SetMaxCronBeforeQueuedAcquireHook(nil);
    fEvent.Stop;
    lPublisher.Free;
    while CheckSynchronize(0) do
    begin
      // Drain any queued reference before releasing the fixture.
    end;
    Finish;
    lPublished.Free;
  end;
end;

procedure TTestRestartCatchUp.ReservedCapacityParksWake(const aEngine: string);
var
  lEnvironment: TTestEnvSnapshot;
begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    CheckReservedWake(False);
    CheckReservedWake(True);
  finally
    RestoreTestEnvironmentVariable(lEnvironment);
  end;
end;

procedure TTestRestartCatchUp.CheckStartedRevocation;
var
  lCalls, lReplayCalls: TArray<Int64>;
  lInside: TMaxCronPersistedEvent;
  lStore: IMaxCronScheduleStore;
  lReplay: TmaxCron;
begin
  Start;
  try
    fEvent.EventPlan := '@every 1s limit 3';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 3;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lCalls);
        aSender.ValidTo := CronInstantUsToDateTime(fBase + 1000000);
        lInside := Saved;
      end;
    fEvent.Run;
    Advance(4000000);
    AssertIntervalSlots([fBase div cCronUsPerMs + 1000], lCalls, 'started callback survives the edit');
    Assert.AreEqual<UInt64>(1, GetMaxCronExecutionChargesForTests(fEvent), 'started ticket keeps its charge');
    Assert.IsFalse(lInside.Enabled, 'expired event stays disabled while detached callback is journaled');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lInside.DetachedIntervalJournalVersion, 'detached journal version');
    AssertIntervalSlots([fBase div cCronUsPerMs + 1000], lInside.DetachedIntervalDueUtcMs, 'journaled started occurrence');
    Assert.AreEqual<UInt64>(0, lInside.NumOfExecutionsPerformed, 'in-flight start is outside the saved prefix');
    lStore := TRestartStore.Create;
    lStore.Save([lInside]);
    lReplay := TmaxCron.Create(ctPortable);
    try
      lReplay.ScheduleStore := lStore;
      lReplay.DefaultMisfirePolicy := mpCatchUpAll;
      lReplay.DefaultMisfireCatchUpLimit := 3;
      Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lReplayCalls);
            end;
        end));
      lReplay.TickAtUtcUs(fNow);
      AssertIntervalSlots(lCalls, lReplayCalls, 'only the already-started callback replays');
      Assert.IsFalse(lReplay.Snapshot[0].Enabled, 'expired event remains disabled after detached replay');
    finally
      lReplay.Free;
    end;
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.RunRevocationExamples(const aEngine: string; const aExample: Integer);
var
  lEnvironment: TTestEnvSnapshot;
  lMode: TmaxCronIntervalMode;
  lPolicy: TmaxCronMisfirePolicy;
  lEdit: TIntervalBatchEdit;
  lLimit: Integer;
  lExpires: Boolean;
begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    case aExample of
      4: CheckRevocationCase(ibeInsideReset, ivFixedRate, mpCatchUpAll, 3, False, aExample);
      5: CheckRevocationCase(ibeWiden, ivFixedRate, mpCatchUpAll, 3, True, aExample);
      1, 3: CheckRevocationCase(ibeValidTo, ivFixedRate, mpCatchUpAll, 3, False, aExample);
      2:
        begin
          CheckRevocationCase(ibeInterval, ivFixedRate, mpCatchUpAll, 3, True, aExample);
          CheckStartedRevocation;
        end;
    else
      for lMode := ivFixedRate to ivFixedDelay do
        for lPolicy := mpSkip to mpCatchUpAll do
          for lLimit := 1 to 3 do
            for lExpires := False to True do
              for lEdit := Low(TIntervalBatchEdit) to High(TIntervalBatchEdit) do
                if not (((lEdit = ibeWiden) and not lExpires) or ((lEdit = ibeInsideReset) and lExpires)) then
                  CheckRevocationCase(lEdit, lMode, lPolicy, lLimit, lExpires);
    end;
  finally
    RestoreTestEnvironmentVariable(lEnvironment);
  end;
end;

procedure TTestRestartCatchUp.ActiveResetInsideStart(const aEngine: string);
begin
  RunRevocationExamples(aEngine, 4);
end;

procedure TTestRestartCatchUp.ExpiredWidenedValidity(const aEngine: string);
begin
  RunRevocationExamples(aEngine, 5);
end;

procedure TTestRestartCatchUp.CheckReplayCollision(const aEngine: string; const aOffsetChange: Boolean);
var
  lEnvironment: TTestEnvSnapshot;
  lScale, lBatchWake, lSaveWake: Int64;
  lNormal, lReset: TMaxCronPersistedEvent;

  procedure SetClock(const aOffsetMs: Int64);
  begin
    fNow := fBase + aOffsetMs * cCronUsPerMs;
    fMono := 100000000 + aOffsetMs * cCronUsPerMs;
  end;

  procedure StartHistory;
  begin
    Start;
    if aOffsetChange then
    begin
      // Warsaw jumps from UTC+1 to UTC+2 at elapsed hour 7.5.
      fBase := (ZoneMs(2026, 3, 29, 1) - 15 * lScale div 2) * cCronUsPerMs;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone('Warsaw', FakeZoneSource(0))));
      SetMaxCronWallClockHook(
        function: Int64
        begin
          Result := CronSystemZoneRules.UtcToLocalMs(fNow div cCronUsPerMs) * cCronUsPerMs;
        end);
    end;
    SetClock(0);
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
  end;

  procedure History(const aReset: Boolean; out aRow: TMaxCronPersistedEvent);
  var
    lPublisher: TThread;
    lPublished: TEvent;
    lRows: TArray<TMaxCronPersistedEvent>;
    lSlots: TArray<Int64>;
    lOrigin: Int64;
  begin
    StartHistory;
    lPublisher := nil;
    lPublished := TEvent.Create(nil, True, False, '');
    try
      lOrigin := fBase div cCronUsPerMs;
      if aOffsetChange then
      begin
        fEvent.EventPlan := '@every 2h';
        if not aReset then fEvent.ValidTo := CronMsToDateTime(lOrigin + 24 * lScale);
      end else if aReset then fEvent.EventPlan := '@every 3s'
      else fEvent.EventPlan := '@every 1s';
      fEvent.OverlapMode := omAllowOverlap;
      fEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          CollectIntervalIdentity(lSlots);
          if aReset and (Length(lSlots) = 1) then
          begin
            if aOffsetChange then aSender.ValidTo := CronMsToDateTime(lOrigin + 24 * lScale)
            else aSender.EventPlan := '@every 1s';
            fCron.SaveScheduleState;
          end;
        end;
      fEvent.Run;
      SetClock(lBatchWake);
      lPublisher := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            fCron.TickAtUtcUs(fNow);
          finally
            lPublished.SetEvent;
          end;
        end);
      lPublisher.FreeOnTerminate := False;
      lPublisher.Start;
      Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'batch published');
      Assert.AreEqual<NativeInt>(0, Length(lSlots), 'save before drain');
      if not aReset then
      begin
        SetClock(lSaveWake);
        fCron.SaveScheduleState;
      end;
      while CheckSynchronize(0) do
      begin
        // The reset history saves from its first callback.
      end;
      Assert.IsTrue(fStore.TryLoad(lRows));
      Assert.AreEqual<NativeInt>(1, Length(lRows));
      aRow := lRows[0];
      if aOffsetChange then
      begin
        SetClock(8 * lScale);
        fCron.TickAtUtcUs(fNow);
        SetClock(9 * lScale);
        fCron.TickAtUtcUs(fNow);
        if aReset then AssertIntervalSlots([lOrigin + 2 * lScale, lOrigin + 9 * lScale], lSlots, 'reset live phase')
        else AssertIntervalSlots([lOrigin + 2 * lScale, lOrigin + 4 * lScale, lOrigin + 6 * lScale, lOrigin + 8 * lScale], lSlots, 'unedited live phase');
      end else begin
        SetClock(7 * lScale);
        fCron.TickAtUtcUs(fNow);
        if aReset then AssertIntervalSlots([lOrigin + 3 * lScale, lOrigin + 7 * lScale], lSlots, 'changed interval live')
        else AssertIntervalSlots([lOrigin + lScale, lOrigin + 2 * lScale, lOrigin + 3 * lScale, lOrigin + 4 * lScale,
          lOrigin + 5 * lScale, lOrigin + 6 * lScale, lOrigin + 7 * lScale], lSlots, 'unchanged interval live');
      end;
    finally
      lPublisher.Free;
      Finish;
      lPublished.Free;
    end;
  end;

  procedure Replay(const aRow: TMaxCronPersistedEvent; const aReset: Boolean);
  var
    lSlots, lExpected: TArray<Int64>;
    lOrigin: Int64;
    i: Integer;
  begin
    StartHistory;
    try
      lOrigin := fBase div cCronUsPerMs;
      SetClock(lSaveWake);
      fStore.Save([aRow]);
      Assert.AreEqual(1, fCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
        begin
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lSlots);
            end;
        end));
      fCron.TickAtUtcUs(fNow);
      if aOffsetChange then
      begin
        SetClock(8 * lScale);
        fCron.TickAtUtcUs(fNow);
        SetClock(9 * lScale);
        if aReset then
          lExpected := [lOrigin + 2 * lScale, lOrigin + 9 * lScale]
        else
          lExpected := [lOrigin + 2 * lScale, lOrigin + 4 * lScale, lOrigin + 6 * lScale, lOrigin + 8 * lScale];
      end else begin
        SetClock(7 * lScale);
        if aReset then
          lExpected := [lOrigin + 3 * lScale, lOrigin + 7 * lScale]
        else
          for i := 1 to 7 do lExpected := lExpected + [lOrigin + i * lScale];
      end;
      fCron.TickAtUtcUs(fNow);
      AssertIntervalSlots(lExpected, lSlots, 'exact detached-journal replay vs ordinary replay');
    finally
      Finish;
    end;
  end;

begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    lScale := 1000;
    lBatchWake := 6 * lScale;
    lSaveWake := lBatchWake;
    if aOffsetChange then
    begin
      lScale := 3600000;
      lBatchWake := 7 * lScale;
      lSaveWake := lBatchWake + 3 * lScale div 4;
    end;
    History(False, lNormal);
    History(True, lReset);
    Assert.AreEqual(0, lNormal.DetachedIntervalJournalVersion, 'unedited history has no detached journal');
    Assert.AreEqual<NativeInt>(0, Length(lNormal.DetachedIntervalDueUtcMs), 'unedited history has no detached slots');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lReset.DetachedIntervalJournalVersion,
      'edited history records detached journal');
    Assert.AreEqual<NativeInt>(1, Length(lReset.DetachedIntervalDueUtcMs), 'edited history journals the started slot');
    Replay(lNormal, False);
    Replay(lReset, True);
  finally
    RestoreTestEnvironmentVariable(lEnvironment);
  end;
end;

procedure TTestRestartCatchUp.ReplayCollision(const aEngine: string);
begin
  CheckReplayCollision(aEngine, False);
end;

procedure TTestRestartCatchUp.OffsetPhaseCollision(const aEngine: string);
begin
  CheckReplayCollision(aEngine, True);
end;

procedure TTestRestartCatchUp.ReviewResetCheckpoint(const aEngine: string);
begin
  RunRevocationExamples(aEngine, 1);
end;

procedure TTestRestartCatchUp.ReviewExpiredPlanRestore(const aEngine: string);
begin
  RunRevocationExamples(aEngine, 2);
end;

procedure TTestRestartCatchUp.ReviewResetExecutionLimit(const aEngine: string);
begin
  RunRevocationExamples(aEngine, 3);
end;

procedure TTestRestartCatchUp.IntervalRevocationPositions(const aEngine: string);
begin
  RunRevocationExamples(aEngine, 0);
end;

procedure TTestRestartCatchUp.CheckSerializedFollower(const aEngine: string; const aRateLimited: Boolean);
var
  lEnvironment: TTestEnvSnapshot;
  lRelease: TEvent;
  lActual: TArray<Int64>;
  lEdited, lThirdWaits: Integer;
  lStarted: UInt64;
  lCounts: TMaxCronExecutionCountsForTests;
begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
  Start;
  lRelease := TEvent.Create(nil, True, False, '');
  try
    lEdited := 0;
    lThirdWaits := 0;
    ResetMaxCronExecutionCountsForTests;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 3;
    fEvent.EventPlan := '@every 1s';
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omSerialize;
    if aRateLimited then
    begin
      fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
      fCron.GlobalMaxDispatchPerSecond := 1;
      SetMaxCronAdmissionHook(
        procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
        begin
          if aPoint <> cCronPermitWaitForTests then Exit;
          case GetMaxCronExecutionCountsForTests.Completed of
            1:
              if TInterlocked.CompareExchange(lEdited, 1, 0) = 0 then
                fEvent.ValidFrom := CronInstantUsToDateTime(fBase + 3000000);
            2: TInterlocked.Increment(lThirdWaits);
          end;
        end);
    end else
      fEvent.ValidTo := CronInstantUsToDateTime(fBase + 10000000);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lActual);
        if Length(lActual) <> 1 then Exit;
        if lRelease.WaitFor(10000) <> wrSignaled then Exit;
        if not aRateLimited then
        begin
          aSender.ValidFrom := CronInstantUsToDateTime(fBase + 3000000);
          TInterlocked.Increment(lEdited);
        end;
      end;
    fEvent.Run;
    if aRateLimited then Advance(4000000) else Advance(3500000);
    Assert.AreEqual(3, GetMaxCronExecutionCountsForTests.Admitted, 'all old tickets reserved');
    lRelease.SetEvent;
    lStarted := TThread.GetTickCount64;
    while (GetMaxCronLiveExecutionsForTests(fCron) <> 0) and (TThread.GetTickCount64 - lStarted < 10000) do
      TThread.Sleep(1);
    Assert.AreEqual(0, GetMaxCronLiveExecutionsForTests(fCron), 'serial chain drained');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(3, lCounts.Completed, 'three old tickets settled');
    Assert.AreEqual(1, lEdited, 'edit applied while followers outstanding');
    if aRateLimited then
    begin
      AssertIntervalSlots([fBase div 1000 + 1000, fBase div 1000 + 3000], lActual, 'eligible rate follower');
      Assert.AreEqual(0, lThirdWaits, 'eligible +3s callback shares the available rate window with rejected +2s');
      Assert.AreEqual<Int64>(fBase + 3000000, GetMaxCronCompletedThroughForTests(fEvent), 'expired prefix');
    end else begin
      AssertIntervalSlots([fBase div 1000 + 1000], lActual, 'old schedule');
      Assert.AreEqual<Int64>(fBase + 3500000, GetMaxCronCompletedThroughForTests(fEvent), 'settled to reset');
      fEvent.InvokeMode := imMainThread;
      Advance(999999);
      AssertIntervalSlots([fBase div 1000 + 1000], lActual, 'before first reset deadline');
      Advance(1);
      Advance(1000000);
      AssertIntervalSlots([fBase div 1000 + 1000, fBase div 1000 + 4500, fBase div 1000 + 5500],
        lActual, 'old callback and new schedule');
    end;
  finally
    lRelease.SetEvent;
    Finish;
    SetMaxCronAdmissionHook(nil);
    lRelease.Free;
    RestoreTestEnvironmentVariable(lEnvironment);
  end;
end;

procedure TTestRestartCatchUp.ReviewEnabledFollower(const aEngine: string);
begin
  CheckSerializedFollower(aEngine, False);
end;

procedure TTestRestartCatchUp.RejectedRateFollower(const aEngine: string);
begin
  CheckSerializedFollower(aEngine, True);
end;

procedure TTestRestartCatchUp.IntervalExpiryDisable(const aEngine: string);
var
  lEnvironment: TTestEnvSnapshot;
  lSize, lPosition: Integer;
  lMode: TmaxCronIntervalMode;
  lPolicy: TmaxCronMisfirePolicy;
  lEdit: TIntervalBatchEdit;
  lWait: TIntervalEditWait;
  lExpires: Boolean;
begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    for lSize := 1 to 5 do
      for lPosition := 1 to lSize do
        for lMode := ivFixedRate to ivFixedDelay do
          for lPolicy := mpSkip to mpCatchUpAll do
            for lEdit := Low(TIntervalBatchEdit) to ibeReenable do
              for lExpires := False to True do
                CheckIntervalBatchEdit(lSize, lPosition, lEdit, lMode, lPolicy, iewInline, lExpires);
    for lEdit := Low(TIntervalBatchEdit) to ibeReenable do
    begin
      for lWait := iewMain to iewSerial do
        for lExpires := False to True do
          CheckIntervalBatchEdit(5, 2, lEdit, ivFixedRate, mpCatchUpAll, lWait, lExpires);
      for lWait := iewCoalesce to iewWorker do
        for lExpires := False to True do
          CheckIntervalBatchEdit(2, 1, lEdit, ivFixedRate, mpCatchUpAll, lWait, lExpires);
    end;
  finally
    RestoreTestEnvironmentVariable(lEnvironment);
  end;
end;

procedure TTestRestartCatchUp.CheckSubMsCheckpoint(const aPhaseUs, aWakeOffsetUs: Integer;
  const aMode: TmaxCronIntervalMode; const aPolicy: TmaxCronMisfirePolicy; const aAfterPass: Boolean);
const
  cPeriodUs = 1000000;
var
  lRestored: TmaxCron;
  lLiveSlots, lReplaySlots, lExpected: TArray<Int64>;
  lDueUs: Int64;
  lContext: string;
begin
  Start;
  lRestored := nil;
  try
    Inc(fNow, aPhaseUs);
    Inc(fMono, aPhaseUs);
    if aMode = ivFixedDelay then fEvent.EventPlan := '@every 1s fixed-delay'
    else fEvent.EventPlan := '@every 1s';
    fEvent.MisfirePolicy := aPolicy;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lLiveSlots);
      end;
    fEvent.Run;
    lDueUs := fBase + cPeriodUs;
    if aAfterPass then
    begin
      // Complete at a fractional millisecond, or suppress a late slot with mpSkip.
      if aPolicy = mpSkip then Advance(2 * cPeriodUs)
      else Advance(cPeriodUs);
      lDueUs := (fNow - aPhaseUs) + cPeriodUs;
      lLiveSlots := nil;
    end;
    CaptureSteppedPosition(fCron, fStore, 0);
    lRestored := TmaxCron.Create(ctPortable);
    lRestored.ScheduleStore := fStore;
    Assert.AreEqual(1, lRestored.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lReplaySlots);
          end;
      end));
    lContext := Format('phase=%d wake=%d mode=%d policy=%d afterPass=%s',
      [aPhaseUs, aWakeOffsetUs, Ord(aMode), Ord(aPolicy), BoolToStr(aAfterPass, True)]);
    Advance(lDueUs + aWakeOffsetUs - fNow);
    lRestored.TickAtUtcUs(fNow);
    AssertIntervalSlots(lLiveSlots, lReplaySlots, lContext + ' live vs restored');
    if aWakeOffsetUs >= 0 then lExpected := [lDueUs div cCronUsPerMs];
    AssertIntervalSlots(lExpected, lLiveSlots, lContext + ' first wake');
  finally
    lRestored.Free;
    Finish;
  end;
end;

procedure CollectIntervalIdentityUs(var aSlots: TArray<Int64>);
var
  lUtcUs, lMonoUs: Int64;
begin
  if not CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs) then
    raise Exception.Create('Missing interval identity');
  aSlots := aSlots + [lUtcUs];
end;

procedure TTestRestartCatchUp.CheckRestoreJitter(const aSkew, aOffset: Integer;
  const aPosition: TIntervalCheckpointKind; const aMode: TmaxCronIntervalMode;
  const aPolicy: TmaxCronMisfirePolicy);
const
  cPeriodUs = 1000000;
var
  lOracle, lReplay: TmaxCron;
  lOracleEvent: IMaxCronEvent;
  lCheckpoint: TIntervalSavedPosition;
  lLiveSlots, lReplaySlots: TArray<Int64>;
  lCompareUs, lWakeUs, lDeadlineUs, lShift: Int64;
  lArmed, lSampled: Boolean;
  lContext: string;


begin
  Start;
  lOracle := TmaxCron.Create(ctPortable);
  lReplay := nil;
  try
    Inc(fNow, 437);
    Inc(fMono, 437);
    if aMode = ivFixedDelay then fEvent.EventPlan := '@every 1s fixed-delay'
    else fEvent.EventPlan := '@every 1s';
    fCron.DefaultMisfirePolicy := aPolicy;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lOracle.DefaultMisfirePolicy := aPolicy;
    lOracle.DefaultMisfireCatchUpLimit := 10;
    lOracleEvent := lOracle.AddInterval('live clock reference', 1000, aMode);
    lOracleEvent.InvokeMode := imMainThread;
    lOracleEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentityUs(lLiveSlots);
      end;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if aPosition = ickInFlight then lCheckpoint := CaptureSteppedPosition(fCron, fStore, 0);
      end;
    fEvent.Run;
    lOracleEvent.Run;
    if aPosition in [ickInFlight, ickSettled] then
    begin
      Advance(cPeriodUs);
      if aPosition = ickSettled then lOracle.TickAtUtcUs(fNow);
      lLiveSlots := nil;
    end;
    if aPosition <> ickInFlight then
    begin
      lCheckpoint := CaptureSteppedPosition(fCron, fStore, 0);
    end;
    Assert.AreEqual<NativeInt>(1, Length(lCheckpoint.State), 'checkpoint captured');
    if aPosition = ickLegacy then
    begin
      lCheckpoint.State[0].CompletedThrough := 0;
      fStore.Save(lCheckpoint.State);
    end;
    // A new process has its own monotonic origin. Skew only the UTC read of
    // the restore pair; subsequent reads use the ordinary clock mapping.
    lReplay := TmaxCron.Create(ctPortable);
    lReplay.ScheduleStore := fStore;
    lReplay.DefaultMisfirePolicy := aPolicy;
    lReplay.DefaultMisfireCatchUpLimit := 10;
    Inc(fMono, 50000000);
    lArmed := False;
    lSampled := False;
    SetMaxCronUtcClockHook(
      function: Int64
      begin
        Result := fNow;
        if lArmed then
        begin
          Inc(Result, aSkew);
          lArmed := False;
          lSampled := True;
        end;
      end);
    Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentityUs(lReplaySlots);
          end;
        lArmed := True;
      end));
    Assert.IsTrue(lSampled, 'restore sampled the skewed clock');
    lDeadlineUs := fBase + cPeriodUs;
    if aPosition in [ickInFlight, ickSettled] then Inc(lDeadlineUs, cPeriodUs);
    lWakeUs := lDeadlineUs + aOffset;
    if Abs(aOffset) >= cCronUsPerMs then lShift := 0 else lShift := aSkew;
    lCompareUs := lWakeUs + lShift;
    fNow := lCompareUs;
    fMono := 100000000 + (lCompareUs - fBase);
    lOracle.TickAtUtcUs(fNow);
    fNow := lWakeUs;
    fMono := 150000000 + (lWakeUs - fBase);
    lReplay.TickAtUtcUs(fNow);
    lContext := Format('restore skew=%d offset=%d checkpoint=%d mode=%d policy=%d',
      [aSkew, aOffset, Ord(aPosition), Ord(aMode), Ord(aPolicy)]);
    AssertIntervalSlots(lLiveSlots, lReplaySlots, lContext);
    if aMode = ivFixedRate then
    begin
      fNow := lDeadlineUs + 2 * cPeriodUs + 10000;
      fMono := 100000000 + (fNow - fBase);
      lOracle.TickAtUtcUs(fNow);
      Inc(fMono, 50000000);
      lReplay.TickAtUtcUs(fNow);
      AssertIntervalSlots(lLiveSlots, lReplaySlots, lContext + ' next pass');
    end;
  finally
    lOracleEvent := nil;
    lReplay.Free;
    lOracle.Free;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.CheckProjectedValidityMillisecond(const aStepUs: Integer);
var
  lSlots: TArray<Int64>;
  lLastMs: Int64;
begin
  Start;
  try
    lLastMs := (fBase + 1000000 + aStepUs) div cCronUsPerMs;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronMsToDateTime(lLastMs);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lSlots);
      end;
    fEvent.Run;
    // The pass projects its monotonic deadline using a different UTC sample.
    Inc(fNow, aStepUs);
    Advance(2000000);
    AssertIntervalSlots([lLastMs], lSlots, 'inclusive projected millisecond');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.IntervalCheckpointPositions(const aEngine: string);
const
  cSeed = 107109110;
  cPhases: array[0..1] of Integer = (437, 999);
var
  lEnvironment: TTestEnvSnapshot;
  lSeed: UInt64;
  lCases, i, lZone, lMode, lPolicy, lPeriod, lBounds, lWake, lPhase: Integer;
  lCase: TIntervalReferenceCase;
  lStarted: UInt64;
  lOffset, lSkew: Integer;
  lPosition: TIntervalCheckpointKind;
  lIntervalMode: TmaxCronIntervalMode;
  lMisfire: TmaxCronMisfirePolicy;
  lAfterPass: Boolean;
begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  lSeed := cSeed;
  lCases := 0;
  lStarted := TThread.GetTickCount64;
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    for lSkew in TArray<Integer>.Create(-999, -400, -1, 1, 400, 999) do
      for lOffset in TArray<Integer>.Create(-1000, -1, 0, 1, 1000) do
        for lPosition := Low(TIntervalCheckpointKind) to High(TIntervalCheckpointKind) do
          for lIntervalMode := ivFixedRate to ivFixedDelay do
            for lMisfire := mpSkip to mpCatchUpAll do
            begin
              CheckRestoreJitter(lSkew, lOffset, lPosition, lIntervalMode, lMisfire);
              Inc(lCases);
            end;
    CheckProjectedValidityMillisecond(437);
    CheckProjectedValidityMillisecond(937);
    CheckProjectedValidityMillisecond(1437);
    for lPhase in cPhases do
      for lOffset in TArray<Integer>.Create(-1, 0, 100, lPhase - 1, lPhase, 999500) do
        for lIntervalMode in [ivFixedRate, ivFixedDelay] do
          for lMisfire in [mpFireOnceNow, mpSkip, mpCatchUpAll] do
            for lAfterPass := False to True do
            begin
              CheckSubMsCheckpoint(lPhase, lOffset, lIntervalMode, lMisfire, lAfterPass);
              Inc(lCases);
            end;
    SetMaxCronUtcClockHook(function: Int64 begin Result := fNow; end);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMono; end);
    for i := 0 to 5 do
    begin
      CheckIntervalCheckpointCase(LiteralIntervalCase(i), Format('%s literal %d', [aEngine, i]));
      Inc(lCases);
    end;
    {$IFDEF MAXCRON_LONG_TESTS}
    for lZone := 0 to 4 do
      for lMode := 0 to 1 do
        for lPolicy := 0 to 3 do
          for lPeriod := 0 to 3 do
            for lBounds := 0 to 11 do
              for lWake := 0 to 3 do
                for lPhase := 0 to 1 do
                begin
    {$ELSE}
    for i := 1 to 800 do
    begin
      lZone := DrawIntervalScenario(lSeed, 5);
      lMode := DrawIntervalScenario(lSeed, 2);
      lPolicy := DrawIntervalScenario(lSeed, 4);
      lPeriod := DrawIntervalScenario(lSeed, 4);
      lBounds := DrawIntervalScenario(lSeed, 12);
      lWake := DrawIntervalScenario(lSeed, 4);
      lPhase := DrawIntervalScenario(lSeed, 2);
    {$ENDIF}
      lCase := GeneratedIntervalCase(lSeed, lZone, lMode, lPolicy, lPeriod, lBounds, lWake, lPhase);
      CheckIntervalCheckpointCase(lCase,
        Format('%s seed=%d case=%d zone=%d mode=%d policy=%d period=%d bounds=%d wake=%d phase=%d',
          [aEngine, cSeed, lCases, lZone, lMode, lPolicy, lPeriod, lBounds, lWake, lPhase]));
      Inc(lCases);
    end;
    System.WriteLn('INTERVAL_CHECKPOINT_POSITIONS engine=', aEngine, ' cases=', lCases,
      ' elapsed_ms=', TThread.GetTickCount64 - lStarted);
  finally
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
    RestoreTestEnvironmentVariable(lEnvironment);
  end;
end;

procedure TTestRestartCatchUp.PositiveIntervalOutcomes(const aEngine: string);
const
  cIntervals: array[0..2] of Int64 = (1000, 100000, 5000000);
var
  lContext: string;
  lSavedEngine: TTestEnvSnapshot;
  lState: TMaxCronPersistedEvent;
  lStates: TArray<TMaxCronPersistedEvent>;
  lRestored: TmaxCron;
  lI, lDelta, lC, lDue, lPersistedC, lFrom, lTo, lLast: Int64;
  lBatch: TArray<Int64>;
  lCase: TIntervalReferenceCase;
  lReference: TIntervalReferenceState;
  lSize, lMode, lPolicy, lOffset, lBounds, lCap, lStep, lCalls, lExpectedCalls, lCases: Integer;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    Start;
    lCases := 0;
    for lSize := 0 to 2 do for lMode := 0 to 1 do for lPolicy := 1 to 3 do
      for lOffset := 0 to 5 do for lBounds := 0 to 5 do for lCap := 1 to 3 do
    begin
      if lCap = 2 then Continue;
      Inc(lCases); lI := cIntervals[lSize];
      fNow := fBase; fMono := 100000000;
      case lOffset of
        0: lDelta := -12300000;
        1: lDelta := -lI;
        2: lDelta := -1;
        3: lDelta := 0;
        4: lDelta := 2000000;
      else lDelta := 60000000;
      end;
      lState := Default(TMaxCronPersistedEvent);
      lState.Name := 'positive interval'; lState.Enabled := True;
      lState.TimeZoneId := 'UTC'; lState.Dialect := cdMaxCron; lState.InvokeMode := imMainThread;
      lState.EventPlan := '@every ' + IntToStr(lI div 1000) + 'ms';
      if lMode = 1 then lState.EventPlan := lState.EventPlan + ' fixed-delay';
      lState.CompletedThrough := CronInstantUsToDateTime(fNow + lDelta);
      lC := CronDateTimeToInstantUs(lState.CompletedThrough);
      lState.NextSchedule := CronInstantUsToDateTime(fNow + 900000000);
      lFrom := 0; lTo := 0;
      case lBounds of
        1: lFrom := fNow;
        2: lFrom := fNow - lI;
        3: lTo := fNow;
        4: lTo := fNow - lI;
        5: begin lFrom := fNow - lI; lTo := fNow; end;
      end;
      lState.ValidFrom := CronInstantUsToDateTime(lFrom);
      lState.ValidTo := CronInstantUsToDateTime(lTo);
      fStore.Save([lState]);
      // Interval eligibility design section 7 item 2. Clamp C + I before applying the anchor floor.
      lDue := lC + lI;
      if lDue > fNow + lI then lDue := fNow + lI;
      if lDue < lFrom then lDue := lFrom;
      lReference.DeadlineMs := lDue div 1000;
      lReference.WakeMs := lReference.DeadlineMs;
      lReference.ThroughMs := lC div 1000;
      lReference.Enabled := True;
      lCase := Default(TIntervalReferenceCase);
      lCase.PeriodMs := lI div 1000;
      lCase.Mode := TmaxCronIntervalMode(lMode);
      lCase.Policy := TmaxCronMisfirePolicy(lPolicy);
      lCase.FromMs := lFrom div 1000;
      lCase.ToMs := lTo div 1000;
      lExpectedCalls := 0;
      lCalls := 0;
      lLast := 0;
      lContext := Format('positive interval engine=%s I=%d mode=%d policy=%d delta=%d bounds=%d L=%d',
        [aEngine,lI,lMode,lPolicy,lOffset,lBounds,lCap]);
      lRestored := TmaxCron.Create(ctPortable);
      try
        lRestored.ScheduleStore := fStore;
        lRestored.DefaultMisfirePolicy := TmaxCronMisfirePolicy(lPolicy);
        lRestored.DefaultMisfireCatchUpLimit := lCap;
        lRestored.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
          begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin Inc(lCalls); end; end);
        for lStep := 0 to 3 do
        begin
          // Section 7 items 1 and 6: select on the phase and end at the first
          // expired slot due in this pass. Items 4 and 5 govern skip and its ledger mark.
          lBatch := IntervalReferencePass(lReference, lCase, fNow div 1000, lCap);
          Inc(lExpectedCalls, Length(lBatch));
          if Length(lBatch) <> 0 then lLast := lBatch[High(lBatch)];
          lRestored.TickAtUtcUs(fNow);
          Assert.AreEqual(lExpectedCalls,lCalls,lContext + ' reference outcomes');
          Assert.AreEqual(lReference.Enabled,lRestored.Snapshot[0].Enabled,lContext + ' validity outcome');
          if lReference.Enabled then Assert.AreEqual<Int64>(lReference.DeadlineMs,
            CronDateTimeToMs(lRestored.Snapshot[0].NextSchedule),lContext + ' next');
          if lExpectedCalls > 0 then Assert.AreEqual<Int64>(lLast,
            CronDateTimeToMs(lRestored.Snapshot[0].LastExecution),lContext + ' last outcome');
          lRestored.SaveScheduleState; fStore.TryLoad(lStates);
          lPersistedC := IntervalReferenceSaved(lReference, lCase.PeriodMs);
          Assert.AreEqual<Int64>(lPersistedC,CronDateTimeToMs(lStates[0].CompletedThrough),lContext + ' prefix');
          Inc(fNow,lI); Inc(fMono,lI);
        end;
      finally
        lRestored.Free;
      end;
    end;
    System.WriteLn('POSITIVE_INTERVAL engine=',aEngine,' cases=',lCases);
  finally
    Finish;
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;


procedure TTestRestartCatchUp.SaveWideLegacyClockProperty(const aEngine: string);
var
  lStates, lSaved: TArray<TMaxCronPersistedEvent>;
  lChanges: array[0..0] of TZoneChange;
  lUtcReads, lWallReads, lMonoReads, lMode, i, lExpectedReads: Integer;
  lPairUtc, lPairMono, lExpectedNext, lExpectedLast, lExpectedC: Int64;
  lSaving, lStalled: Boolean;
  lContext: string;
begin
  // Six mixed records: two identical C=0 rate grids, two identical C=0
  // delay grids, UTC cron history, and a positive-checkpoint interval.
  for lMode := 0 to 3 do
  begin
    Start;
    try
      fNow := fBase+1350000; fMono := 101350000;
      lSaving := False; lStalled := False;
      SetLength(lStates,6);
      for i := 0 to 5 do
      begin
        lStates[i] := Default(TMaxCronPersistedEvent);
        lStates[i].Name := 'save legacy ' + IntToStr(i);
        lStates[i].EventPlan := '@every 100ms';
        if (i=2) or (i=3) then lStates[i].EventPlan := '@every 100ms fixed-delay';
        if i=4 then lStates[i].EventPlan := '* * * * * * * 0';
        lStates[i].Dialect := cdMaxCron; lStates[i].TimeZoneId := 'UTC';
        lStates[i].Enabled := True; lStates[i].InvokeMode := imMainThread;
        lStates[i].NumOfExecutionsPerformed := 1;
        lStates[i].LastExecution := CronInstantUsToDateTime(fBase+100000);
        lStates[i].NextSchedule := CronInstantUsToDateTime(fBase+200000);
        if i=4 then
        begin
          lStates[i].LastExecution := CronInstantUsToDateTime(fBase+1000000);
          lStates[i].NextSchedule := CronInstantUsToDateTime(fBase+2000000);
        end;
        if i=5 then lStates[i].CompletedThrough := CronInstantUsToDateTime(fBase+100000);
      end;
      fStore.Save(lStates); fEvent := nil;
      fCron.RestoreScheduleState(True);
      lUtcReads := 0; lWallReads := 0; lMonoReads := 0;
      SetMaxCronUtcClockHook(function: Int64
        begin
          if lSaving then Inc(lUtcReads);
          Result := fNow;
          if lSaving and (lMode=2) and Odd(lUtcReads) then Dec(fNow,5000);
          if lSaving and (lMode=3) and (lUtcReads=1) then
          begin
            lStalled := True; TThread.Sleep(1); Inc(fNow,750000); Inc(fMono,750000);
          end;
        end);
      SetMaxCronWallClockHook(function: Int64
        begin
          if lSaving then Inc(lWallReads);
          Result := fNow;
        end);
      SetMaxCronMonotonicClockHook(function: Int64
        begin
          if lSaving then
          begin
            Inc(lMonoReads);
            // The reviewer's original getter stall, which must be unreachable
            // once interval serialization has zero wall/monotonic getter reads.
            if (lMode=1) and (lWallReads=1) and not lStalled then
            begin
              lStalled := True; Inc(fMono,750000); Inc(fNow,750000);
            end;
          end;
          Result := fMono;
        end);
      lSaving := True;
      try fCron.SaveScheduleState; finally lSaving := False; end;
      fStore.TryLoad(lSaved);
      lContext := Format('save legacy engine=%s mode=%d',[aEngine,lMode]);
      for i := 0 to 5 do
        if i<>4 then
        begin
          Assert.AreEqual<Int64>(fNow+100200000-fMono,
            CronDateTimeToInstantUs(fCron.Snapshot[i].NextSchedule),'public next getter keeps live wall projection');
          Assert.AreEqual<Int64>(fBase+100000,
            CronDateTimeToInstantUs(fCron.Snapshot[i].LastExecution),'public historical last unchanged');
        end;
      lExpectedReads := 2; if lMode=2 then lExpectedReads := 16;
      Assert.AreEqual(lExpectedReads,lUtcReads,lContext+' one capture chain');
      Assert.AreEqual(0,lWallReads,lContext+' zero interval wall reads');
      Assert.AreEqual(lExpectedReads,lMonoReads,lContext+' zero per-event monotonic reads');
      if lMode=1 then Assert.IsFalse(lStalled,'getter stall is unreachable');
      if lMode=3 then Assert.IsTrue(lStalled,'capture stall exercised');
      for i := 0 to 3 do
        Assert.AreEqual<Int64>(0,CronDateTimeToInstantUs(lSaved[i].CompletedThrough),'legacy C stays absent before settlement');
      if lMode=2 then
      begin
        Assert.IsFalse(GetMaxCronPersistenceClockForTests(lPairUtc,lPairMono),'shared rejection');
        for i := 0 to 5 do
          if i<>4 then
          begin
            Assert.AreEqual<Int64>(1000,CronDateTimeToInstantUs(lSaved[i].NextSchedule),'shared safe legacy fallback');
            Assert.AreEqual<Int64>(0,CronDateTimeToInstantUs(lSaved[i].LastExecution),'fallback bypasses history projection');
          end;
      end else begin
        Assert.IsTrue(GetMaxCronPersistenceClockForTests(lPairUtc,lPairMono),'accepted shared pair');
        // Independently retained monotonic identities of the restored records.
        lExpectedNext := lPairUtc+100200000-lPairMono;
        // Historical LastExecution is copied unchanged under the same lock;
        // only live deadlines are projected through the shared save pair.
        lExpectedLast := fBase+100000;
        for i := 0 to 5 do
          if i<>4 then
          begin
            Assert.AreEqual<Int64>(lExpectedNext,CronDateTimeToInstantUs(lSaved[i].NextSchedule),lContext+' shared next');
            Assert.AreEqual<Int64>(lExpectedLast,CronDateTimeToInstantUs(lSaved[i].LastExecution),lContext+' shared last');
          end;
        lExpectedC := fBase+100000;
        if lExpectedC>lExpectedNext-100000 then lExpectedC := lExpectedNext-100000;
        Assert.AreEqual<Int64>(lExpectedC,CronDateTimeToInstantUs(lSaved[5].CompletedThrough),'positive checkpoint uses same frame');
      end;
      for i := 1 to 3 do
      begin
        Assert.AreEqual<Int64>(CronDateTimeToInstantUs(lSaved[0].NextSchedule),CronDateTimeToInstantUs(lSaved[i].NextSchedule),'identical legacy next');
        Assert.AreEqual<Int64>(CronDateTimeToInstantUs(lSaved[0].LastExecution),CronDateTimeToInstantUs(lSaved[i].LastExecution),'identical legacy last');
      end;
      Assert.AreEqual<Int64>(CronDateTimeToInstantUs(lStates[4].NextSchedule),CronDateTimeToInstantUs(lSaved[4].NextSchedule),'UTC cron deadline unchanged');
    finally
      lSaving := False; Finish;
    end;
  end;
  // Preserve the existing Wp(x)=Wall(sample)+(x-Mono(sample)) semantics.
  // A future offset change must not change an otherwise identical C=0 save.
  for lMode := -1 to 1 do
  begin
    if lMode=0 then Continue;
    Start;
    try
      fNow := fBase+400000;
      lChanges[0].UtcMs := (fBase+500000) div 1000;
      lChanges[0].OffsetMs := Int64(lMode)*3600000;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(CreateCronZone(
        'save legacy boundary '+IntToStr(lMode),TFakeZoneSource.Create(0,lChanges))));
      SetLength(lStates,2);
      for i := 0 to 1 do
      begin
        lStates[i] := Default(TMaxCronPersistedEvent);
        lStates[i].Name := 'legacy boundary '+IntToStr(i);
        lStates[i].EventPlan := '@every 100ms';
        if i=1 then lStates[i].EventPlan := '@every 100ms fixed-delay';
        lStates[i].Dialect := cdMaxCron; lStates[i].TimeZoneId := 'UTC';
        lStates[i].Enabled := True; lStates[i].InvokeMode := imMainThread;
        lStates[i].LastExecution := CronInstantUsToDateTime(fBase+300000);
        lStates[i].NextSchedule := CronInstantUsToDateTime(fBase+500000);
      end;
      fStore.Save(lStates); fEvent := nil; fCron.RestoreScheduleState(True);
      fCron.SaveScheduleState; fStore.TryLoad(lSaved);
      for i := 0 to 1 do
      begin
        Assert.AreEqual<Int64>(fBase+500000,CronDateTimeToInstantUs(fCron.Snapshot[i].NextSchedule),'public wall projection before transition');
        Assert.AreEqual<Int64>(fBase+500000,CronDateTimeToInstantUs(lSaved[i].NextSchedule),'saved wall projection uses sample offset');
        Assert.AreEqual<Int64>(fBase+300000,CronDateTimeToInstantUs(lSaved[i].LastExecution),'cached history before transition');
        Assert.AreEqual<Int64>(0,CronDateTimeToInstantUs(lSaved[i].CompletedThrough),'legacy absence at zone boundary');
      end;
    finally
      Finish;
    end;
  end;
  System.WriteLn('SAVE_WIDE_LEGACY engine=',aEngine,' cases=4 mixed_events=6 zone_boundaries=2');
end;

procedure TTestRestartCatchUp.SaveWideClockProperty(const aEngine: string);
const
  cJumps: array[0..4] of Int64 = (-2000000, -500000, 0, 500000, 2000000);
var
  lEvents: array[0..3] of IMaxCronEvent;
  lLiveIds, lReplayIds: array[0..3] of TList<Int64>;
  lStoreObject: TRestartStore;
  lStates: TArray<TMaxCronPersistedEvent>;
  lRestored: TmaxCron;
  lSeed, lSeeds, lPlace, lSize, lStallCase, lUtcReads, lWallReads, lMonoReads, lExpectedReads: Integer;
  lCases, lFallbacks, i, j: Integer;
  lInterval, lJump, lStall, lPairUtc, lPairMono, lDelta, lFirstMono, lExpected: Int64;
  lContext: string;
  lSaving, lArmed, lInitial, lCoherent: Boolean;
begin
  lSeeds := 1;
  if GetTestEnvironmentVariable('MAXCRON_LONG_TESTS') = '1' then lSeeds := 8;
  lCases := 0; lFallbacks := 0;
  for lSeed := 0 to lSeeds - 1 do for lPlace := 0 to 6 do
    for lSize := 0 to High(cJumps) do for lStallCase := 0 to 1 do
  begin
    // Place 6 is one all-rejected save per seed, shared by every event.
    if (lPlace = 6) and ((lSize <> 0) or (lStallCase <> 0)) then Continue;
    for i := 0 to 3 do
    begin
      lLiveIds[i] := TList<Int64>.Create; lReplayIds[i] := TList<Int64>.Create;
    end;
    Start; lRestored := nil; lStoreObject := nil; lSaving := False;
    try
      if lPlace = 6 then
      begin
        fNow := 10000; Inc(lFallbacks);
      end else Inc(lCases);
      lStoreObject := TRestartStore.Create;
      fStore := lStoreObject; fCron.ScheduleStore := fStore;
      fCron.DefaultMisfireCatchUpLimit := 100000;
      lInterval := 100000;
      if (lSeed mod 3) = 1 then lInterval := 1000;
      if (lSeed mod 3) = 2 then lInterval := 5000000;
      lJump := cJumps[lSize] + Int64(lSeed) * 137;
      lStall := Int64(lStallCase) * 750000;
      lEvents[0] := fEvent;
      for i := 1 to 3 do lEvents[i] := fCron.Add('save-wide ' + IntToStr(i));
      lInitial := True;
      for i := 0 to 3 do
      begin
        lEvents[i].Tag := i;
        lEvents[i].InvokeMode := imMainThread; lEvents[i].TimeZoneId := 'UTC';
        lEvents[i].EventPlan := Format('@every %dms', [lInterval div 1000]);
        if i = 2 then lEvents[i].EventPlan := lEvents[i].EventPlan + ' fixed-delay';
        if i = 3 then lEvents[i].EventPlan := '* * * * * * * 0';
        lEvents[i].OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin
            if lInitial then
            begin
              if aSender.Tag = 0 then
              begin Inc(fMono,1250000); Inc(fNow,1250000); end;
            end else RecordOccurrence(lLiveIds[aSender.Tag], aSender.Tag = 3);
          end;
        lEvents[i].Run;
      end;
      Advance(lInterval); lInitial := False;
      lUtcReads := 0; lWallReads := 0; lMonoReads := 0; lArmed := True;
      lStoreObject.AfterSave := procedure
        begin
          // The array has already been copied into the store at this point.
          if lSaving and lArmed and (lPlace = 5) then
          begin
            lArmed := False; Inc(fMono,lStall); Inc(fNow,lStall+lJump);
          end;
        end;
      SetMaxCronBeforeSaveEventHook(procedure(const aEvent: IMaxCronEvent; const aIndex: Integer)
        begin
          // Explicit serialization seam keeps this placement exercised even
          // when saving no longer calls any clock-reading event getter.
          if lSaving and lArmed and (lPlace = 4) and (aIndex = 1) then
          begin
            lArmed := False; Inc(fMono,lStall); Inc(fNow,lStall+lJump);
          end;
        end);
      SetMaxCronWallClockHook(function: Int64
        begin
          if lSaving then Inc(lWallReads);
          Result := fNow;
        end);
      SetMaxCronMonotonicClockHook(function: Int64
        begin
          if lSaving then Inc(lMonoReads);
          Result := fMono;
        end);
      SetMaxCronUtcClockHook(function: Int64
        begin
          if lSaving then
          begin
            Inc(lUtcReads);
            if lArmed and (((lPlace = 0) and (lUtcReads = 1)) or
              ((lPlace = 2) and (lUtcReads = 2))) then
            begin
              lArmed := False;
              if lStall > 0 then TThread.Sleep(1);
              Inc(fMono,lStall); Inc(fNow,lStall+lJump);
            end;
          end;
          Result := fNow;
          if lSaving then
          begin
            if lPlace = 6 then
            begin
              if Odd(lUtcReads) then Dec(fNow,5000) else Inc(fNow,5000);
            end else if lArmed and (((lPlace = 1) and (lUtcReads = 1)) or
              ((lPlace = 3) and (lUtcReads = 2))) then
            begin
              lArmed := False;
              if lStall > 0 then TThread.Sleep(1);
              Inc(fMono,lStall); Inc(fNow,lStall+lJump);
            end;
          end;
        end);
      lSaving := True;
      try fCron.SaveScheduleState; finally lSaving := False; end;
      fStore.TryLoad(lStates);
      lContext := Format('save-wide seed=%d place=%d jump=%d stall=%d engine=%s',
        [lSeed,lPlace,lJump,lStall,aEngine]);
      lExpectedReads := 2;
      if ((lPlace = 1) or (lPlace = 2)) and
        ((lStall+lJump < 0) or (lStall+lJump > lStall+2000)) then lExpectedReads := 4;
      if lPlace = 6 then lExpectedReads := 16;
      Assert.AreEqual(lExpectedReads,lUtcReads,lContext + ' one capture result for all four events');
      Assert.AreEqual(0,lWallReads,lContext + ' zero wall reads');
      Assert.AreEqual(lExpectedReads,lMonoReads,lContext + ' only capture-chain monotonic reads');
      if lPlace <> 6 then Assert.IsFalse(lArmed,lContext + ' correction placement exercised');
      lCoherent := GetMaxCronPersistenceClockForTests(lPairUtc,lPairMono);
      Assert.AreEqual(lPlace <> 6,lCoherent,lContext + ' shared acceptance/fallback');
      Assert.AreEqual<Int64>(CronDateTimeToInstantUs(lStates[0].CompletedThrough),
        CronDateTimeToInstantUs(lStates[1].CompletedThrough),lContext + ' same pending grid, same C');
      if lPlace = 6 then
        for i := 0 to 3 do Assert.AreEqual<Int64>(0,CronDateTimeToInstantUs(lStates[i].CompletedThrough),'shared absent checkpoint')
      else if lPlace < 3 then
        Assert.IsTrue(lPairUtc-lPairMono <= fNow-fMono,lContext + ' conservative shared offset');
      lRestored := TmaxCron.Create(ctPortable); lRestored.ScheduleStore := fStore;
      lRestored.DefaultMisfireCatchUpLimit := 100000;
      lRestored.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin RecordOccurrence(lReplayIds[aSender.Tag],aSender.Tag=3); end; end);
      fCron.TickAtUtcUs(fNow); lRestored.TickAtUtcUs(fNow);
      for i := 0 to 3 do
      begin
        if (lPlace < 3) or (lPlace = 6) or (i = 3) then
          AssertRecordedDelivery(lLiveIds[i],lReplayIds[i],lInterval,i=3,i=2,lContext+' event='+IntToStr(i))
        else begin
          // After UTC2 (including between events/after persist) preserves
          // the documented saved-UTC translation, not the old monotonic grid.
          lDelta := CronDateTimeToInstantUs(lStates[i].CompletedThrough)+lInterval-fNow;
          if lDelta > lInterval then lDelta := lInterval;
          lFirstMono := fMono+lDelta; lExpected := 0;
          if lDelta <= 0 then
          begin
            lExpected := (-lDelta) div lInterval+1;
            if i = 2 then lExpected := 1;
          end;
          Assert.AreEqual<Int64>(lExpected,lReplayIds[i].Count,lContext+' out-of-scope outcomes');
          for j := 0 to lReplayIds[i].Count-1 do
            Assert.AreEqual<Int64>(lFirstMono+Int64(j)*lInterval,lReplayIds[i][j],lContext+' actual restored identity');
        end;
      end;
      if (lSeed=0) and (lPlace=2) and (lSize=1) and (lStallCase=0) then
      begin
        for i := 0 to 1 do
        begin
          Assert.AreEqual<Int64>(12,lLiveIds[i].Count,'multi-event reviewer owed count');
          Assert.IsTrue(lReplayIds[i].Count >= 12,'multi-event reviewer in-scope replay');
          System.WriteLn('SAVE_WIDE_LITERAL event=',i,' owed=',lLiveIds[i].Count,' restored=',lReplayIds[i].Count);
        end;
      end;
    finally
      lSaving := False;
      if lStoreObject <> nil then lStoreObject.AfterSave := nil;
      lRestored.Free;
      for i := 0 to 3 do lEvents[i] := nil;
      Finish;
      for i := 0 to 3 do
      begin lLiveIds[i].Free; lReplayIds[i].Free; end;
    end;
  end;
  SaveWideLegacyClockProperty(aEngine);
  System.WriteLn('SAVE_WIDE engine=',aEngine,' cases=',lCases,' shared_fallback=',lFallbacks);
end;

procedure TTestRestartCatchUp.CoherentSaveClockProperty(const aEngine: string);
const
  cJumps: array[0..4] of Int64 = (-2000000, -500000, 0, 500000, 2000000);
var
  lLiveIds, lReplayIds: TList<Int64>;
  lRestored: TmaxCron;
  lStates: TArray<TMaxCronPersistedEvent>;
  lSeed, lSeeds, lPlace, lDirection, lDelayCase, lKind, lUtcReads, i, lCases: Integer;
  lJump, lStall, lInterval, lAdvance, lFirstMono, lDelta, lExpected, lUtc, lMono: Int64;
  lContext: string;
  lArmed, lInitial, lUnstable: Boolean;


begin
  lSeeds := 1;
  if GetTestEnvironmentVariable('MAXCRON_LONG_TESTS') = '1' then lSeeds := 8;
  lCases := 0;
  for lSeed := 0 to lSeeds - 1 do for lPlace := 0 to 3 do
    for lDirection := 0 to High(cJumps) do for lDelayCase := 0 to 1 do for lKind := 0 to 2 do
  begin
    Inc(lCases);
    lLiveIds := TList<Int64>.Create; lReplayIds := TList<Int64>.Create;
    Start; lRestored := nil;
    try
      lInterval := 100000;
      if (lSeed mod 3) = 1 then lInterval := 1000;
      if (lSeed mod 3) = 2 then lInterval := 5000000;
      lJump := cJumps[lDirection];
      if lSeed > 0 then lJump := lJump + Int64(lSeed) * 137;
      lStall := Int64(lDelayCase) * 750000;
      fCron.DefaultMisfireCatchUpLimit := 100000;
      fEvent.EventPlan := Format('@every %dms', [lInterval div 1000]);
      if lKind = 1 then fEvent.EventPlan := fEvent.EventPlan + ' fixed-delay';
      if lKind = 2 then fEvent.EventPlan := '* * * * * * * 0';
      lInitial := True;
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
        begin
          if lInitial then
          begin
            Inc(fMono, 1250000); Inc(fNow, 1250000);
          end else RecordOccurrence(lLiveIds, lKind = 2);
        end;
      fEvent.Run;
      lAdvance := lInterval;
      if lKind = 2 then lAdvance := 1000000;
      Advance(lAdvance); lInitial := False;
      lUtcReads := 0; lArmed := True;
      SetMaxCronUtcClockHook(function: Int64
        begin
          Inc(lUtcReads);
          if lArmed and (((lPlace = 0) and (lUtcReads = 1)) or
            ((lPlace = 2) and (lUtcReads = 2))) then
          begin
            lArmed := False;
            if lStall > 0 then TThread.Sleep(1);
            Inc(fMono, lStall); Inc(fNow, lStall + lJump);
          end;
          Result := fNow;
          if lArmed and (((lPlace = 1) and (lUtcReads = 1)) or
            ((lPlace = 3) and (lUtcReads = 2))) then
          begin
            lArmed := False;
            if lStall > 0 then TThread.Sleep(1);
            Inc(fMono, lStall); Inc(fNow, lStall + lJump);
          end;
        end);
      fCron.SaveScheduleState; fStore.TryLoad(lStates);
      Assert.IsFalse(lArmed, 'clock placement exercised');
      lContext := Format('coherent seed=%d place=%d jump=%d stall=%d kind=%d engine=%s',
        [lSeed,lPlace,lJump,lStall,lKind,aEngine]);
      Assert.IsTrue(GetMaxCronPersistenceClockForTests(lUtc, lMono), lContext + ' accepted pair');
      if lPlace < 3 then
        Assert.IsTrue(lUtc - lMono <= fNow - fMono,
          lContext + ' estimated offset <= actual offset after reads');
      lRestored := TmaxCron.Create(ctPortable); lRestored.ScheduleStore := fStore;
      lRestored.DefaultMisfireCatchUpLimit := 100000;
      lRestored.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
            begin RecordOccurrence(lReplayIds, lKind = 2); end;
        end);
      // The after-UTC2 placement is deliberately outside the observed save
      // sample. Assert the existing UTC-to-monotonic restore rule explicitly.
      lFirstMono := 0;
      if (lPlace = 3) and (lKind <> 2) then
      begin
        lDelta := CronDateTimeToInstantUs(lStates[0].CompletedThrough) + lInterval - fNow;
        if lDelta > lInterval then lDelta := lInterval;
        lFirstMono := fMono + lDelta;
      end;
      fCron.TickAtUtcUs(fNow); lRestored.TickAtUtcUs(fNow);
      if (lPlace < 3) or (lKind = 2) then
        AssertRecordedDelivery(lLiveIds, lReplayIds, lInterval, lKind = 2, lKind = 1, lContext)
      else begin
        lExpected := 0;
        if lFirstMono <= fMono then
        begin
          lExpected := (fMono - lFirstMono) div lInterval + 1;
          if lKind = 1 then lExpected := 1;
        end;
        Assert.AreEqual<Int64>(lExpected, lReplayIds.Count, lContext + ' after-save restore outcomes');
        for i := 0 to lReplayIds.Count - 1 do
          Assert.AreEqual<Int64>(lFirstMono + Int64(i) * lInterval, lReplayIds[i],
            lContext + ' actual after-save callback identity');
      end;
      // Literal counts remain visible in retained logs, not only assertions.
      if (lSeed = 0) and (lPlace = 1) and (lKind = 0) and
        (((lDirection = 1) and (lDelayCase = 0)) or ((lDirection = 0) and (lDelayCase = 1))) then
      begin
        System.WriteLn('SAVE_RACE_LITERAL owed=',lLiveIds.Count,' restored=',lReplayIds.Count);
      end;
      if (lSeed = 0) and (lPlace = 2) and (lDirection = 1) and
        (lDelayCase = 1) and (lKind = 0) then
      begin
        Assert.AreEqual<Int64>(20, lLiveIds.Count, 'masked rollback reference');
        Assert.IsTrue(lReplayIds.Count >= 20, 'P6-02a masked rollback replay');
        System.WriteLn('MASKED_ROLLBACK owed=',lLiveIds.Count,' restored=',lReplayIds.Count);
      end;
    finally
      lRestored.Free; Finish; lLiveIds.Free; lReplayIds.Free;
    end;
  end;
  // Eight rejected attempts must never supply a projection. A near-epoch
  // clock makes the conservative absent-checkpoint fallback executable in one
  // pass, including a positive ValidFrom, instead of billions of duplicates.
  for lKind := 0 to 2 do
  begin
    lLiveIds := TList<Int64>.Create; lReplayIds := TList<Int64>.Create;
    Start; lRestored := nil;
    try
      fNow := 10000; fCron.DefaultMisfireCatchUpLimit := 100000;
      fEvent.EventPlan := '@every 100ms';
      if lKind = 1 then fEvent.EventPlan := '@every 100ms fixed-delay';
      if lKind = 2 then fEvent.ValidFrom := CronInstantUsToDateTime(500000);
      lInitial := True;
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
        begin
          if lInitial then
          begin Inc(fMono,1250000); Inc(fNow,1250000); end
          else RecordOccurrence(lLiveIds, False);
        end;
      fEvent.Run;
      lAdvance := 100000; if lKind = 2 then lAdvance := 490000;
      Advance(lAdvance); lInitial := False;
      lUtcReads := 0; lUnstable := True;
      SetMaxCronUtcClockHook(function: Int64
        begin
          Result := fNow;
          if lUnstable then
          begin
            Inc(lUtcReads);
            if Odd(lUtcReads) then Dec(fNow,5000) else Inc(fNow,5000);
          end;
        end);
      fCron.SaveScheduleState; fStore.TryLoad(lStates); lUnstable := False;
      Assert.AreEqual(16,lUtcReads,'eight rejected UTC1/UTC2 attempts');
      Assert.IsFalse(GetMaxCronPersistenceClockForTests(lUtc, lMono), 'no incoherent pair exposed');
      Assert.AreEqual<Int64>(0,CronDateTimeToInstantUs(lStates[0].CompletedThrough),'incoherent clock checkpoint absent');
      lRestored := TmaxCron.Create(ctPortable); lRestored.ScheduleStore := fStore;
      lRestored.DefaultMisfireCatchUpLimit := 100000;
      lRestored.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin RecordOccurrence(lReplayIds,False); end; end);
      fCron.TickAtUtcUs(fNow); lRestored.TickAtUtcUs(fNow);
      AssertRecordedDelivery(lLiveIds,lReplayIds,100000,False,lKind=1,'unstable clock fallback');
      // The observer reads a ticket recorded by actual callback dispatch.
      Assert.IsFalse(CurrentMaxCronOccurrenceForTests(lUtc,lMono),'observer context restored after dispatch');
    finally
      lUnstable := False; lRestored.Free; Finish; lLiveIds.Free; lReplayIds.Free;
    end;
  end;
  System.WriteLn('COHERENT_CLOCK engine=',aEngine,' cases=',lCases,' unstable=3');
end;

procedure TTestRestartCatchUp.ClockJumpRestartProperty(const aEngine: string);
const
  cIntervals: array[0..2] of Int64 = (1000, 100000, 5000000);
var
  lContext: string;
  lSavedEngine: TTestEnvSnapshot;
  lEvents: array[0..3] of IMaxCronEvent;
  lLive, lReplay: array[0..3] of Integer;
  lLiveIds, lReplayIds: array[0..3] of TList<Int64>;
  lDue, lRestoredDue: array[0..3] of Int64;
  lStates: TArray<TMaxCronPersistedEvent>;
  lCapture: IMaxCronScheduleStore;
  lRestored: TmaxCron;
  lSeed, lSeeds, lStep, lSteps, i, j, lExpected, lKind: Integer;
  lRandom: UInt64;
  lInterval, lAdvance, lJump, lDelay, lDelayJump, lCursor: Int64;
  lOpenDue, lBound, lPrefix, lSample: Int64;
  lDelays, lSampleDelay, lCaptureOpen: Boolean;

  function Draw(const aBound: Cardinal): Cardinal;
  begin
    lRandom := (lRandom * 1664525 + 1013904223) and $FFFFFFFF;
    Result := Cardinal(lRandom mod aBound);
  end;

  procedure RestoreCapture;
  begin
    lRestored := TmaxCron.Create(ctPortable);
    lRestored.ScheduleStore := lCapture;
    lRestored.DefaultMisfireCatchUpLimit := 100000;
    lRestored.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin
            Inc(lReplay[aSender.Tag]);
            RecordOccurrence(lReplayIds[aSender.Tag], aSender.Tag = 3);
          end;
      end);
  end;

begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    lSeeds := 12; lSteps := 8;
    if GetTestEnvironmentVariable('MAXCRON_LONG_TESTS') = '1' then
    begin
      lSeeds := 256; lSteps := 32;
    end;
    for lSeed := 0 to lSeeds - 1 do
    begin
      lRandom := UInt64($50602026) + UInt64(lSeed);
      for i := 0 to 3 do
      begin
        lLiveIds[i] := TList<Int64>.Create; lReplayIds[i] := TList<Int64>.Create;
      end;
      Start;
      lRestored := nil;
      try
        fCron.DefaultMisfireCatchUpLimit := 100000;
        lInterval := cIntervals[lSeed mod Length(cIntervals)];
        lEvents[0] := fEvent;
        lEvents[0].EventPlan := Format('@every %dms fixed-delay', [lInterval div 1000]);
        for i := 1 to 3 do
        begin
          lEvents[i] := fCron.Add('clock property ' + IntToStr(i));
          lEvents[i].InvokeMode := imMainThread;
          lEvents[i].TimeZoneId := 'UTC';
          lEvents[i].EventPlan := Format('@every %dms', [lInterval div 1000]);
        end;
        lEvents[2].EventPlan := Format('@every %dms fixed-delay', [lInterval div 1000]);
        lEvents[3].EventPlan := '* * * * * * * 0';
        for i := 0 to 3 do
        begin
          lEvents[i].Tag := i;
          lEvents[i].OnScheduleProc := procedure(aSender: IMaxCronEvent)
            begin
              Inc(lLive[aSender.Tag]);
              RecordOccurrence(lLiveIds[aSender.Tag], aSender.Tag = 3);
              if lDelays and (aSender.Tag = 0) then
              begin
                Inc(fMono, lDelay); Inc(fNow, lDelay + lDelayJump);
              end;
            end;
          lEvents[i].Run;
        end;
        lSampleDelay := False;
        SetMaxCronUtcClockHook(function: Int64
          begin
            Result := fNow;
            if lSampleDelay then
            begin
              lSampleDelay := False;
              TThread.Sleep(1);
              Inc(fMono, 750000); Inc(fNow, 750000);
            end;
          end);
        for lStep := 0 to lSteps - 1 do
        begin
          lContext := Format('seed=%d step=%d engine=%s I=%d', [lSeed, lStep, aEngine, lInterval]);
          lAdvance := (1 + Int64(Draw(9))) * lInterval;
          lJump := (Int64(Draw(11)) - 5) * lInterval;
          lDelay := (1 + Int64(Draw(16))) * lInterval;
          lDelayJump := (Int64(Draw(13)) - 6) * lInterval;
          // The reviewer's exact 500 ms rollback is part of the fixed seeds.
          if (lSeed = 1) and (lStep = 0) then
          begin
            lAdvance := 100000; lJump := 0;
            lDelay := 1250000; lDelayJump := -500000;
          end;
          Inc(fMono, lAdvance); Inc(fNow, lAdvance + lJump);
          lDelays := True;
          fCron.TickAtUtcUs(fNow);
          lDelays := False;
          // Trigger a real sleep and a simulated delay between clock samples.
          lSampleDelay := (lStep = 1) and ((lSeed mod 4) = 0);
          fCron.SaveScheduleState; fStore.TryLoad(lStates);
          for i := 0 to 3 do
          begin
            lDue[i] := CronDateTimeToInstantUs(lEvents[i].NextSchedule);
            lBound := lDue[i] - lInterval;
            if i = 3 then lBound := lDue[i] - 1000;
            lPrefix := CronDateTimeToInstantUs(lStates[i].CompletedThrough);
            Assert.IsTrue(lPrefix <= lBound, lContext + ' persisted predecessor ' + IntToStr(i));
            lLive[i] := 0; lReplay[i] := 0;
            lLiveIds[i].Clear; lReplayIds[i].Clear;
          end;
          lCapture := TRestartStore.Create; lCapture.Save(lStates);
          RestoreCapture;
          // Some points include a second crash before any resumed tick.
          if (lStep mod 3) = 0 then
          begin
            lRestored.SaveScheduleState;
            FreeAndNil(lRestored);
            RestoreCapture;
          end;
          for i := 0 to 3 do
          begin
            lRestoredDue[i] := CronDateTimeToInstantUs(lRestored.Snapshot[i].NextSchedule);
            Assert.IsTrue(lRestoredDue[i] <= lDue[i], lContext + ' first unfinished ' + IntToStr(i));
          end;
          fCron.TickAtUtcUs(fNow);
          lRestored.TickAtUtcUs(fNow);
          for i := 0 to 3 do
          begin
            // Independent occurrence enumeration at the frozen comparison
            // clock. Fixed-delay has one owed instance; rate/cron have grids.
            lExpected := 0; lCursor := lDue[i];
            lSample := lInterval;
            if i = 3 then lSample := 1000000;
            while lCursor <= fNow do
            begin
              Inc(lExpected);
              if (i = 0) or (i = 2) then Break;
              Inc(lCursor, lSample);
            end;
            Assert.AreEqual(lExpected, lLive[i], lContext + ' uninterrupted reference ' + IntToStr(i));
            Assert.IsTrue(lReplay[i] >= lExpected, lContext + ' at least once ' + IntToStr(i));
            Assert.AreEqual<Int64>(lLive[i], lLiveIds[i].Count, 'every live callback recorded');
            Assert.AreEqual<Int64>(lReplay[i], lReplayIds[i].Count, 'every replay callback recorded');
            AssertRecordedDelivery(lLiveIds[i], lReplayIds[i], lInterval, i = 3,
              (i = 0) or (i = 2), lContext + ' event=' + IntToStr(i));
          end;
          FreeAndNil(lRestored);
        end;
      finally
        lDelays := False;
        lRestored.Free; lCapture := nil;
        for j := 0 to 3 do lEvents[j] := nil;
        Finish;
        for j := 0 to 3 do
        begin
          lLiveIds[j].Free; lReplayIds[j].Free;
        end;
      end;
    end;
    // Save inside the callback, while its real dispatch ticket is open.
    // The final two cases force a nonpositive safe C with a positive due,
    // exercising the legacy saved-deadline fallback without changing restore.
    for lKind := 0 to 4 do
    begin
      for i := 0 to 3 do
      begin
        lLiveIds[i] := TList<Int64>.Create; lReplayIds[i] := TList<Int64>.Create;
      end;
      Start;
      lRestored := nil;
      try
        if lKind >= 3 then fNow := 10000;
        fEvent.EventPlan := '@every 100ms';
        if (lKind = 1) or (lKind = 4) then fEvent.EventPlan := '@every 100ms fixed-delay';
        if lKind = 2 then fEvent.EventPlan := '* * * * * * * 0';
        lOpenDue := fNow + 100000;
        if lKind = 2 then lOpenDue := fNow + 1000000;
        lCaptureOpen := True;
        fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin
            if not lCaptureOpen then Exit;
            lCaptureOpen := False;
            if lKind >= 3 then Dec(fNow, 60000)
            else if lKind <> 2 then
            begin
              Inc(fMono, 1250000); Inc(fNow, 750000);
            end;
            fCron.SaveScheduleState; fStore.TryLoad(lStates);
          end;
        fEvent.Run;
        if lKind = 2 then Advance(1000000) else Advance(100000);
        lBound := lOpenDue - 1000;
        if lKind <> 2 then
        begin
          if lKind >= 3 then Dec(lOpenDue, 60000) else Dec(lOpenDue, 500000);
          lBound := lOpenDue - 100000;
        end;
        lPrefix := CronDateTimeToInstantUs(lStates[0].CompletedThrough);
        if lBound > 0 then Assert.IsTrue(lPrefix <= lBound, 'open ticket predecessor')
        else Assert.AreEqual<Int64>(0, lPrefix, 'no safe checkpoint is absent');
        lCapture := TRestartStore.Create; lCapture.Save(lStates);
        for i := 0 to 3 do lReplay[i] := 0;
        RestoreCapture;
        Assert.IsTrue(CronDateTimeToInstantUs(lRestored.Snapshot[0].NextSchedule) <= lOpenDue,
          'open occurrence must replay, including absent-C fallback');
        lRestored.TickAtUtcUs(fNow);
        Assert.IsTrue(lReplay[0] >= 1, 'open callback replayed at least once');
      finally
        lRestored.Free; lCapture := nil; Finish;
        for j := 0 to 3 do
        begin
          lLiveIds[j].Free; lReplayIds[j].Free;
        end;
      end;
    end;
    SaveWideClockProperty(aEngine);
    CoherentSaveClockProperty(aEngine);
    System.WriteLn('CLOCK_JUMP engine=', aEngine, ' seeds=', lSeeds, ' steps=', lSteps, ' open_windows=5');
  finally
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

procedure TTestRestartCatchUp.DetachedJournalJsonRoundTrip;
var
  lId: TGUID;
  lPath: string;
  lBaseMs: Int64;
  lJsonStore: IMaxCronScheduleStore;
  lReplay: TmaxCron;
  lRows: TArray<TMaxCronPersistedEvent>;
  lSlots: TArray<Int64>;
  lPublished: TEvent;
  lPublisher: TThread;
  lSavedOnce: Boolean;
  lRawBytes: UTF8String;

  procedure ReadRawFile(const aFilePath: string; out aBytes: UTF8String);
  var
    lStream: TFileStream;
    lBytes: TBytes;
  begin
    aBytes := '';
    lStream := TFileStream.Create(aFilePath, fmOpenRead or fmShareDenyNone);
    try
      SetLength(lBytes, Integer(lStream.Size));
      if Length(lBytes) <> 0 then
      begin
        lStream.ReadBuffer(lBytes[0], Length(lBytes));
        SetString(aBytes, PAnsiChar(@lBytes[0]), Length(lBytes));
      end;
    finally
      lStream.Free;
    end;
  end;

begin
  if CreateGUID(lId) <> 0 then raise Exception.Create('Could not create temp path ID');
  lPath := IncludeTrailingPathDelimiter(
    {$IFDEF FPC}string(GetTempDir(False)){$ELSE}TPath.GetTempPath{$ENDIF}) +
    GUIDToString(lId) + '-cron130-detached.json';
  try
    // Case 1: Active reset inside started callback saved via real JSON store (writes v2, drains back to v1).
    Start;
    lReplay := nil;
    try
      lBaseMs := fBase div cCronUsPerMs;
      lJsonStore := CreateMaxCronJsonScheduleStore(lPath);
      fCron.ScheduleStore := lJsonStore;
      fCron.DefaultMisfirePolicy := mpCatchUpAll;
      fCron.DefaultMisfireCatchUpLimit := 10;
      fEvent.EventPlan := '@every 3s';
      fEvent.OverlapMode := omAllowOverlap;
      lSavedOnce := False;
      fEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          if not lSavedOnce then
          begin
            lSavedOnce := True;
            aSender.EventPlan := '@every 1s';
            Assert.AreEqual(1, fCron.SaveScheduleState);
          end;
        end;
      fEvent.Run;
      Advance(6000000);
      Assert.IsTrue(lSavedOnce, 'callback performed reset and JSON save');
      ReadRawFile(lPath, lRawBytes);
      Assert.IsTrue((Pos(UTF8String('"version":2'), lRawBytes) > 0) or
        (Pos(UTF8String('"version" : 2'), lRawBytes) > 0), 'JSON store upgrades to version 2');

      lReplay := TmaxCron.Create(ctPortable);
      lReplay.ScheduleStore := CreateMaxCronJsonScheduleStore(lPath);
      lReplay.DefaultMisfirePolicy := mpCatchUpAll;
      lReplay.DefaultMisfireCatchUpLimit := 10;
      lSlots := nil;
      Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          Assert.AreEqual(cMaxCronDetachedJournalVersion, aRow.DetachedIntervalJournalVersion);
          AssertIntervalSlots([lBaseMs + 3000], aRow.DetachedIntervalDueUtcMs, 'JSON restored detached slot');
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lSlots);
            end;
        end));
      lReplay.TickAtUtcUs(fNow);
      Inc(fNow, 1000000);
      Inc(fMono, 1000000);
      lReplay.TickAtUtcUs(fNow);
      AssertIntervalSlots([lBaseMs + 3000, lBaseMs + 7000], lSlots, 'JSON round-trip matches exact live replay');
      Assert.AreEqual(1, lReplay.SaveScheduleState);
      ReadRawFile(lPath, lRawBytes);
      Assert.IsTrue((Pos(UTF8String('"version":1'), lRawBytes) > 0) or
        (Pos(UTF8String('"version" : 1'), lRawBytes) > 0),
        'Post-drain JSON save returns to version 1');
      Assert.IsTrue(lReplay.ScheduleStore.TryLoad(lRows));
      Assert.AreEqual(0, lRows[0].DetachedIntervalJournalVersion, 'Post-drain journal is cleared');
    finally
      lReplay.Free;
      Finish;
    end;

    // Case 2: Expired interval whose ValidTo was widened before draining, round-tripped via real JSON store.
    Start;
    lReplay := nil;
    lPublisher := nil;
    lPublished := TEvent.Create(nil, True, False, '');
    try
      lBaseMs := fBase div cCronUsPerMs;
      lJsonStore := CreateMaxCronJsonScheduleStore(lPath);
      fCron.ScheduleStore := lJsonStore;
      fCron.DefaultMisfirePolicy := mpCatchUpAll;
      fCron.DefaultMisfireCatchUpLimit := 10;
      fEvent.EventPlan := '@every 1s';
      fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
      fEvent.OverlapMode := omAllowOverlap;
      fEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent) begin end;
      fEvent.Run;
      Inc(fNow, 5500000);
      Inc(fMono, 5500000);
      lPublisher := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            fCron.TickAtUtcUs(fNow);
          finally
            lPublished.SetEvent;
          end;
        end);
      lPublisher.FreeOnTerminate := False;
      lPublisher.Start;
      Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'expired batch published');
      fEvent.ValidTo := CronInstantUsToDateTime(fBase + 10000000);
      Assert.AreEqual(1, fCron.SaveScheduleState);
      while CheckSynchronize(0) do
      begin
        // Drain original queue before freeing fCron.
      end;

      lReplay := TmaxCron.Create(ctPortable);
      lReplay.ScheduleStore := CreateMaxCronJsonScheduleStore(lPath);
      lReplay.DefaultMisfirePolicy := mpCatchUpAll;
      lReplay.DefaultMisfireCatchUpLimit := 10;
      lSlots := nil;
      Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          Assert.IsFalse(aRow.Enabled, 'widened expired event saved disabled');
          Assert.AreEqual(cMaxCronDetachedJournalVersion, aRow.DetachedIntervalJournalVersion);
          AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000],
            aRow.DetachedIntervalDueUtcMs, 'JSON restored expired batch');
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lSlots);
            end;
        end));
      lReplay.TickAtUtcUs(fNow);
      Inc(fNow, 2000000);
      Inc(fMono, 2000000);
      lReplay.TickAtUtcUs(fNow);
      AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSlots,
        'JSON replay delivers only pre-expiry slots');
      Assert.IsFalse(lReplay.Snapshot[0].Enabled, 'widened expired event stays disabled after JSON replay');
    finally
      lReplay.Free;
      if lPublisher <> nil then lPublisher.Free;
      while CheckSynchronize(0) do
      begin
        // Clean queued references on error.
      end;
      Finish;
      lPublished.Free;
    end;
  finally
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath);
  end;
end;

// Three alternating samples limit the effect of an isolated host scheduling pause.
procedure AssertJournalScaling(const aContext: string; const aSmall, aLarge: array of Int64;
  const aMaxRatio: Integer);
var
  lSmall, lLarge: Int64;
  i: Integer;
begin
  lSmall := aSmall[0] + aSmall[1] + aSmall[2] -
    Min(aSmall[0], Min(aSmall[1], aSmall[2])) - Max(aSmall[0], Max(aSmall[1], aSmall[2]));
  lLarge := aLarge[0] + aLarge[1] + aLarge[2] -
    Min(aLarge[0], Min(aLarge[1], aLarge[2])) - Max(aLarge[0], Max(aLarge[1], aLarge[2]));
  for i := 0 to High(aSmall) do
    WriteLn(aContext, ' sample=', i + 1, ' small_ticks=', aSmall[i], ' large_ticks=', aLarge[i]);
  Assert.IsTrue((lSmall > 0) and (lLarge < lSmall * aMaxRatio),
    Format('%s scaling ratio exceeded %d (median stopwatch ticks %d / %d)',
      [aContext, aMaxRatio, lLarge, lSmall]));
end;

procedure TTestRestartCatchUp.SerializedDetachedReplayScaling;
const
  cSmall = 4000;
  cLarge = 64000;
var
  lSmall, lLarge: array[0..2] of Int64;
  i: Integer;

  function MeasureReplay(const aCount: Integer): Int64;
  var
    lSeed: TMaxCronPersistedEvent;
    lSlots: TArray<Int64>;
    lCallbackCount, j: Integer;
    lPublisher: TThread;
    lPublished: TEvent;
    lStartTicks: Int64;
  begin
    Start;
    lPublished := TEvent.Create(nil, True, False, '');
    lPublisher := nil;
    try
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'detached-serial-perf';
      lSeed.EventPlan := '@every 1ms';
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omSerialize;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      SetLength(lSeed.DetachedIntervalDueUtcMs, aCount);
      for j := 0 to aCount - 1 do
        lSeed.DetachedIntervalDueUtcMs[j] := fBase div cCronUsPerMs + j + 1;
      fStore.Save([lSeed]);
      lCallbackCount := 0;
      SetLength(lSlots, aCount);
      Assert.AreEqual(1, fCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lRun: TMaxCronRunInfo;
            begin
              if not TryGetCurrentCronRun(lRun) then
                raise Exception.Create('Serialized replay missing run info');
              lSlots[lCallbackCount] := lRun.ScheduledUtcUs;
              Inc(lCallbackCount);
            end;
        end), 'Serialized replay restore failed');

      // Queue the head from a worker, admitting the rest before the main thread pumps.
      lPublisher := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            fCron.TickAtUtcUs(fNow);
          finally
            lPublished.SetEvent;
          end;
        end);
      lPublisher.FreeOnTerminate := False;
      lStartTicks := TStopwatch.GetTimeStamp;
      lPublisher.Start;
      Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'Serialized replay worker tick completed');
      Assert.AreEqual(0, lCallbackCount, 'Head must remain queued before CheckSynchronize');
      while lCallbackCount < aCount do
        if not CheckSynchronize(10) then Break;
      Result := TStopwatch.GetTimeStamp - lStartTicks;

      Assert.AreEqual(aCount, lCallbackCount, 'All serialized tickets must complete');
      for j := 0 to aCount - 1 do
        Assert.AreEqual<Int64>(fBase + Int64(j + 1) * cCronUsPerMs, lSlots[j],
          'Serialized replay delivery order mismatch');
      Assert.AreEqual(0, Saved.DetachedIntervalJournalVersion, 'Settled replay must clear the journal');
    finally
      if lPublisher <> nil then
      begin
        lPublisher.WaitFor;
        lPublisher.Free;
      end;
      while CheckSynchronize(0) do
      begin
        // Drain any residual queued callback before Finish.
      end;
      Finish;
      lPublished.Free;
    end;
  end;

begin
  for i := 0 to High(lSmall) do
  begin
    lSmall[i] := MeasureReplay(cSmall);
    lLarge[i] := MeasureReplay(cLarge);
  end;
  // 16x the tickets. Leave room for cache effects and scheduler noise.
  AssertJournalScaling('Serialized detached replay', lSmall, lLarge, 48);
end;

procedure TTestRestartCatchUp.ExpiringCoalescingJournalScaling;
const
  cSmall = 2000;
  cLarge = 16000;
var
  lSmall, lLarge: array[0..2] of Int64;
  i: Integer;

  function MeasureSave(const aFollowers, aSelected: Integer): Int64;
  var
    lSaved: TMaxCronPersistedEvent;
    lPublisher: TThread;
    lPublished: TEvent;
    lCaptured: Boolean;
    lCallbacks, lLastDue, lFirstFollower, j: Integer;
    lBaseMs, lSaveTicks: Int64;
  begin
    Start;
    lPublished := TEvent.Create(nil, True, False, '');
    lPublisher := nil;
    try
      lBaseMs := fBase div cCronUsPerMs;
      lLastDue := 1 + aFollowers + aSelected;
      fCron.DefaultMisfirePolicy := mpCatchUpAll;
      fCron.DefaultMisfireCatchUpLimit := Cardinal(lLastDue);
      fEvent.EventPlan := '@every 1ms';
      fEvent.ValidTo := CronInstantUsToDateTime(fBase + Int64(lLastDue) * cCronUsPerMs);
      fEvent.OverlapMode := omSerialize;
      lCallbacks := 0;
      fEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          Inc(lCallbacks);
        end;
      fEvent.Run;
      Inc(fNow, Int64(1 + aFollowers) * cCronUsPerMs);
      Inc(fMono, Int64(1 + aFollowers) * cCronUsPerMs);
      lPublisher := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            fCron.TickAtUtcUs(fNow);
          finally
            lPublished.SetEvent;
          end;
        end);
      lPublisher.FreeOnTerminate := False;
      lPublisher.Start;
      Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'Serialized backlog worker tick completed');
      Assert.AreEqual(0, lCallbacks, 'Serialized head must remain queued');

      fEvent.OverlapMode := omSerializeCoalesce;
      lCaptured := False;
      lSaveTicks := 0;
      SetMaxCronAdmissionHook(
        procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
        var
          lStart: Int64;
        begin
          if (aPoint = cCronBeforeExecutionForTests) and not lCaptured then
          begin
            lCaptured := True;
            lStart := TStopwatch.GetTimeStamp;
            lSaved := Saved;
            lSaveTicks := TStopwatch.GetTimeStamp - lStart;
            // End the scenario at the save boundary, before live coalescing.
            aEvent.Stop;
          end;
        end);
      Advance(Int64(aSelected + 1) * cCronUsPerMs);
      Result := lSaveTicks;

      Assert.IsTrue(lCaptured, 'Capture before the first admission in the expired batch');
      Assert.AreEqual(0, lCallbacks, 'Coalescing must leave the main-thread head queued');
      Assert.IsFalse(lSaved.Enabled, 'Captured batch must be expired');
      Assert.AreEqual(cMaxCronDetachedJournalVersion, lSaved.DetachedIntervalJournalVersion);
      Assert.AreEqual<NativeInt>(aFollowers + 1, Length(lSaved.DetachedIntervalDueUtcMs),
        'Journal must retain the head and all post-rotation followers');
      Assert.AreEqual<Int64>(lBaseMs + 1, lSaved.DetachedIntervalDueUtcMs[0], 'Head occurrence');
      // Each selection discards the oldest follower and appends the new slot.
      // After M rotations the survivors are the last N slots across both batches.
      lFirstFollower := lLastDue - aFollowers + 1;
      for j := 0 to aFollowers - 1 do
        Assert.AreEqual<Int64>(lBaseMs + lFirstFollower + j, lSaved.DetachedIntervalDueUtcMs[j + 1],
          'Journal follower order after coalescing');
    finally
      SetMaxCronAdmissionHook(nil);
      if lPublisher <> nil then
      begin
        lPublisher.WaitFor;
        lPublisher.Free;
      end;
      while CheckSynchronize(0) do
      begin
        // Release any queued main-thread callback before freeing the scheduler.
      end;
      Finish;
      lPublished.Free;
    end;
  end;

begin
  // Check a partial rotation too, where old and newly selected followers both survive.
  MeasureSave(5, 3);
  for i := 0 to High(lSmall) do
  begin
    lSmall[i] := MeasureSave(cSmall, cSmall + 1);
    lLarge[i] := MeasureSave(cLarge, cLarge + 1);
  end;
  // Both the pending queue and selected batch grow 8x. A whole-queue shift scales 64x.
  AssertJournalScaling('Expiring coalescing journal save', lSmall, lLarge, 24);
end;

function TTestRestartCatchUp.MeasureSerializedRunNowSave(const aFollowers: Integer;
  const aDrainCallbacks: Boolean): Int64;
var
  lSaved: TMaxCronPersistedEvent;
  lPublisher: TThread;
  lPublished: TEvent;
  lCallbacks, lQueued: Integer;
  lStartTicks: Int64;
begin
  Start;
  lPublished := TEvent.Create(nil, True, False, '');
  lPublisher := nil;
  try
    fEvent.EventPlan := '@every 1h';
    fEvent.OverlapMode := omSerialize;
    lCallbacks := 0;
    lQueued := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCallbacks);
      end;
    fEvent.Run;

    // Queue the head and aFollowers manual RunNow followers from a worker thread so the
    // main-thread head stays held before CheckSynchronize while fManualReserved holds N+1 entries.
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      var
        k: Integer;
      begin
        try
          for k := 0 to aFollowers do
          begin
            if fEvent.RunNow then
              Inc(lQueued);
          end;
        finally
          lPublished.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lPublished.WaitFor(30000) = wrSignaled, 'Serialized RunNow worker completed');
    Assert.AreEqual(aFollowers + 1, lQueued, 'Every unlimited omSerialize RunNow must be admitted');
    Assert.AreEqual(0, lCallbacks, 'Queued RunNow head must wait for main-thread pump');

    lStartTicks := TStopwatch.GetTimeStamp;
    lSaved := Saved;
    Result := TStopwatch.GetTimeStamp - lStartTicks;

    Assert.IsTrue(lSaved.Enabled, 'Saved RunNow event must remain enabled');
    Assert.AreEqual(0, lSaved.DetachedIntervalJournalVersion, 'Manual RunNow backlog must not write detached journal');

    if aDrainCallbacks then
    begin
      while lCallbacks < aFollowers + 1 do
      begin
        if not CheckSynchronize(10) then
          Break;
      end;
      Assert.AreEqual(aFollowers + 1, lCallbacks, 'Every serialized RunNow callback must complete');
    end;
  finally
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    while CheckSynchronize(0) do
    begin
      // Drain any queued main-thread callback before teardown.
    end;
    Finish;
    lPublished.Free;
  end;
end;

procedure TTestRestartCatchUp.SerializedRunNowSaveScaling;
const
  cSmall = 1000;
  cLarge = 8000;
var
  lSmall, lLarge: array[0..2] of Int64;
  i: Integer;
begin
  // Check full RunNow execution drain on a small backlog first.
  MeasureSerializedRunNowSave(5, True);
  for i := 0 to High(lSmall) do
  begin
    lSmall[i] := MeasureSerializedRunNowSave(cSmall, False);
    lLarge[i] := MeasureSerializedRunNowSave(cLarge, False);
  end;
  // 8x RunNow followers; linear membership scales ~8x while O(N^2) IndexOf scales ~64x.
  AssertJournalScaling('Serialized RunNow save', lSmall, lLarge, 24);
end;

function TTestRestartCatchUp.MeasureFixedRateUnsettledHeadTicks(const aTickCount: Integer): Int64;
var
  lPublisher: TThread;
  lPublished: TEvent;
  lCallbacks, j: Integer;
  lStartTicks: Int64;
begin
  Start;
  lPublished := TEvent.Create(nil, True, False, '');
  lPublisher := nil;
  try
    fEvent.EventPlan := '@every 1ms';
    fEvent.OverlapMode := omSkipIfRunning;
    lCallbacks := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCallbacks);
      end;
    fEvent.Run;

    // Queue the first occurrence on the main thread from a worker so it stays unsettled
    // and blocks settlement-ring prefix removal while subsequent ticks advance one by one.
    Inc(fNow, cCronUsPerMs);
    Inc(fMono, cCronUsPerMs);
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lPublished.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'Initial fixed-rate tick completed');
    Assert.AreEqual(0, lCallbacks, 'First callback must stay queued and unsettled');

    lStartTicks := TStopwatch.GetTimeStamp;
    for j := 1 to aTickCount do
      Advance(cCronUsPerMs);
    Result := TStopwatch.GetTimeStamp - lStartTicks;

    Assert.AreEqual(0, lCallbacks, 'Head callback must remain unfinished during tick loop');
    while lCallbacks < 1 do
    begin
      if not CheckSynchronize(10) then
        Break;
    end;
    Assert.AreEqual(1, lCallbacks, 'Head callback must complete once pumped');
    Assert.AreEqual<Int64>(fBase + Int64(aTickCount + 1) * cCronUsPerMs,
      GetMaxCronCompletedThroughForTests(fEvent),
      'Completing the unsettled head must drain the entire settlement prefix');
  finally
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    while CheckSynchronize(0) do
    begin
      // Drain any residual main-thread callback before Finish.
    end;
    Finish;
    lPublished.Free;
  end;
end;

procedure TTestRestartCatchUp.FixedRateUnsettledHeadTickScaling;
const
  cSmall = 2000;
  cLarge = 16000;
var
  lSmall, lLarge: array[0..2] of Int64;
  i: Integer;
begin
  MeasureFixedRateUnsettledHeadTicks(5);
  for i := 0 to High(lSmall) do
  begin
    lSmall[i] := MeasureFixedRateUnsettledHeadTicks(cSmall);
    lLarge[i] := MeasureFixedRateUnsettledHeadTicks(cLarge);
  end;
  // 8x ticks with an unsettled head; geometric reservation scales ~8x while Count+1 realloc scales ~64x.
  AssertJournalScaling('Fixed-rate unsettled-head ticks', lSmall, lLarge, 24);
end;

procedure TTestRestartCatchUp.LiveSerializeCoalesceReplayZeroLeak;
const
  cFollowers = 500;
  cSelected = 600;
var
  lPublisher: TThread;
  lPublished: TEvent;
  lSlots: TArray<Int64>;
  lCallbacks, j: Integer;
  lExpectedFirst: Int64;
begin
  Start;
  lPublished := TEvent.Create(nil, True, False, '');
  lPublisher := nil;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := Cardinal(1 + cFollowers + cSelected);
    fEvent.EventPlan := '@every 1ms';
    fEvent.OverlapMode := omSerialize;
    lCallbacks := 0;
    SetLength(lSlots, 1 + cFollowers);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lRun: TMaxCronRunInfo;
      begin
        if not TryGetCurrentCronRun(lRun) then
          raise Exception.Create('Live serialize-coalesce callback missing run info');
        if lCallbacks < Length(lSlots) then
          lSlots[lCallbacks] := lRun.ScheduledUtcUs;
        Inc(lCallbacks);
      end;
    fEvent.Run;

    Inc(fNow, Int64(1 + cFollowers) * cCronUsPerMs);
    Inc(fMono, Int64(1 + cFollowers) * cCronUsPerMs);
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lPublished.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'Initial serialized backlog worker completed');
    Assert.AreEqual(0, lCallbacks, 'Head callback must remain queued before coalescing');

    // Switch to omSerializeCoalesce and rotate live pending followers enough times to
    // trigger queue wrap/compaction, then pump every surviving execution to completion.
    fEvent.OverlapMode := omSerializeCoalesce;
    Advance(Int64(cSelected) * cCronUsPerMs);
    Assert.AreEqual(0, lCallbacks, 'Coalesced rotations must leave head queued until pumped');

    while lCallbacks < 1 + cFollowers do
    begin
      if not CheckSynchronize(10) then
        Break;
    end;
    Assert.AreEqual(1 + cFollowers, lCallbacks, 'Head and every surviving coalesced follower must complete');
    Assert.AreEqual<Int64>(fBase + cCronUsPerMs, lSlots[0], 'Head occurrence timestamp mismatch');
    lExpectedFirst := 1 + cSelected + 1;
    for j := 0 to cFollowers - 1 do
      Assert.AreEqual<Int64>(fBase + (lExpectedFirst + j) * cCronUsPerMs, lSlots[j + 1],
        'Live coalesced follower order mismatch');
  finally
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    while CheckSynchronize(0) do
    begin
      // Drain any residual main-thread callback before Finish.
    end;
    Finish;
    lPublished.Free;
  end;
end;

procedure TTestRestartCatchUp.RetainedHandlePreservesNextScheduleAfterDeleteAndFree;
var
  lCron: TmaxCron;
  lDeleteEvent, lFreeEvent, lIntervalEvent: IMaxCronEvent;
  lBeforeDelete, lBeforeFree: TDateTime;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lDeleteEvent := lCron.Add('retained-delete');
    lDeleteEvent.EventPlan := '0 * * * *';
    lDeleteEvent.Run;
    lBeforeDelete := lDeleteEvent.NextSchedule;
    Assert.IsTrue(lBeforeDelete > 0, 'Live cron event must have a positive NextSchedule before Delete');

    Assert.IsTrue(lCron.Delete(lDeleteEvent), 'Delete must remove the scheduled event');
    Assert.IsFalse(lDeleteEvent.Enabled, 'Deleted event handle must report Enabled = False');
    Assert.AreEqual(Double(lBeforeDelete), Double(lDeleteEvent.NextSchedule), Double(0),
      'Retained handle NextSchedule must keep its last scheduled value after Delete');

    lFreeEvent := lCron.Add('retained-free');
    lFreeEvent.EventPlan := '15 * * * *';
    lFreeEvent.Run;
    lBeforeFree := lFreeEvent.NextSchedule;
    Assert.IsTrue(lBeforeFree > 0, 'Live cron event must have a positive NextSchedule before Free');

    lIntervalEvent := lCron.AddInterval('retained-interval', 60000);
    lIntervalEvent.Run;
    Assert.IsTrue(lIntervalEvent.NextSchedule > 0, 'Live interval event must have a positive NextSchedule before Free');
  finally
    FreeAndNil(lCron);
  end;

  Assert.IsFalse(lFreeEvent.Enabled, 'Event handle must report Enabled = False after scheduler Free');
  Assert.AreEqual(Double(lBeforeFree), Double(lFreeEvent.NextSchedule), Double(0),
    'Retained handle NextSchedule must keep its last scheduled value after scheduler Free');
  Assert.IsFalse(lIntervalEvent.Enabled, 'Interval handle must report Enabled = False after scheduler Free');
  Assert.AreEqual(Double(0), Double(lIntervalEvent.NextSchedule), Double(0),
    'Disabled interval handle NextSchedule must return 0 after scheduler Free');
end;

procedure TTestRestartCatchUp.DetachedJournalSecondSaveAndPostRestoreRevocation;

  procedure WaitLiveDrain(const aCron: TmaxCron; const aMessage: string);
  var
    lStarted: UInt64;
  begin
    lStarted := TThread.GetTickCount64;
    while (GetMaxCronLiveExecutionsForTests(aCron) > 0) and (TThread.GetTickCount64 - lStarted < 10000) do
      TThread.Sleep(1);
    Assert.AreEqual(0, GetMaxCronLiveExecutionsForTests(aCron), aMessage);
  end;

var
  lBaseMs, lLiveUs, lReplayUs, lPerfExpectedUs: Int64;
  lPerfStartTick, lPerfElapsedMs: UInt64;
  lPerfIndex: Integer;
  lSeedRow, lSavedRow: TMaxCronPersistedEvent;
  lSlots, lMidSaveSlots, lAfterFirstSlots: TArray<Int64>;
  lRows: TArray<TMaxCronPersistedEvent>;
  lReplay: TmaxCron;
  lEvent: IMaxCronEvent;
  lPublisher: TThread;
  lPublished, lEntered1, lSlot2Held, lEntered3, lReleaseWorkers: TEvent;
  lAction, lCallbackCount, lAdmissions, lHoldSlot2, lFreshCalls, lActiveWorkers, lMaxConcurrent: Integer;
  lSlotsLock: TCriticalSection;
  {$IFNDEF FPC}
  lPrevHandleException: procedure(Sender: TObject) of object;
  {$ENDIF}
begin
  // Part 1: Second save before first tick and mid-batch during detached replay.
  Start;
  lPublisher := nil;
  lPublished := TEvent.Create(nil, True, False, '');
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-batch';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := False;
    lSeedRow.InvokeMode := imMainThread;
    lSeedRow.OverlapMode := omAllowOverlap;
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000];
    fStore.Save([lSeedRow]);

    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        lEvent := aEvent;
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lSlots);
            Inc(lCallbackCount);
            if lCallbackCount = 1 then
            begin
              Assert.AreEqual(1, fCron.SaveScheduleState);
              Assert.IsTrue(fStore.TryLoad(lRows));
              lMidSaveSlots := Copy(lRows[0].DetachedIntervalDueUtcMs);
            end;
          end;
      end));

    // Save immediately after restore before any tick fires.
    lSavedRow := Saved;
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion,
      'second save before tick preserves journal version');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000],
      lSavedRow.DetachedIntervalDueUtcMs, 'second save before tick preserves full journal');

    // Publish all three detached callbacks onto the main-thread queue, then capture mid-batch saves.
    lCallbackCount := 0;
    lSlots := nil;
    lMidSaveSlots := nil;
    lAfterFirstSlots := nil;
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lPublished.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'detached batch queued');
    SetMaxCronBeforeQueuedAcquireHook(
      procedure(const aEvent: IMaxCronEvent)
      begin
        if (lCallbackCount = 1) and (Length(lAfterFirstSlots) = 0) then
        begin
          Assert.AreEqual(1, fCron.SaveScheduleState);
          Assert.IsTrue(fStore.TryLoad(lRows));
          lAfterFirstSlots := Copy(lRows[0].DetachedIntervalDueUtcMs);
        end;
      end);
    while CheckSynchronize(0) do
    begin
      // Pump queued detached callbacks.
    end;
    SetMaxCronBeforeQueuedAcquireHook(nil);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSlots, 'all three detached slots delivered');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lMidSaveSlots,
      'save inside first detached callback keeps all three unsettled slots');
    AssertIntervalSlots([lBaseMs + 2000, lBaseMs + 3000], lAfterFirstSlots,
      'save after first detached callback settles keeps only remaining two slots');
    lSavedRow := Saved;
    Assert.AreEqual(0, lSavedRow.DetachedIntervalJournalVersion, 'drained detached journal clears');
    Assert.AreEqual<NativeInt>(0, Length(lSavedRow.DetachedIntervalDueUtcMs));
  finally
    SetMaxCronBeforeQueuedAcquireHook(nil);
    if lPublisher <> nil then lPublisher.Free;
    lEvent := nil;
    Finish;
    lPublished.Free;
  end;

  // Part 2: Non-consecutive overlapping callbacks (+1s and +3s started, +2s not started) surviving reset.
  Start;
  lReplay := nil;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lSlot2Held := TEvent.Create(nil, True, False, '');
  lEntered3 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  try
    lBaseMs := fBase div cCronUsPerMs;
    lAdmissions := 0;
    lHoldSlot2 := 0;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omAllowOverlap;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrdinal: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrdinal := TInterlocked.Increment(lAdmissions);
          if lOrdinal = 2 then
          begin
            if lEntered1.WaitFor(10000) <> wrSignaled then
              raise Exception.Create('slot +1s entry timeout');
            TInterlocked.Exchange(lHoldSlot2, 1);
          end else if lOrdinal = 3 then
          begin
            if lSlot2Held.WaitFor(10000) <> wrSignaled then
              raise Exception.Create('slot +2s hold timeout');
          end;
        end else if aPoint = cCronWorkerClaimForTests then
        begin
          if TInterlocked.CompareExchange(lHoldSlot2, 2, 1) = 1 then
          begin
            lSlot2Held.SetEvent;
            lReleaseWorkers.WaitFor(10000);
          end;
        end;
      end);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs: Int64;
        lSlotMs: Int64;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        lSlotMs := lUtcUs div cCronUsPerMs;
        if lSlotMs = lBaseMs + 1000 then
        begin
          lEntered1.SetEvent;
          lReleaseWorkers.WaitFor(10000);
        end else if lSlotMs = lBaseMs + 3000 then
        begin
          lEntered3.SetEvent;
          lReleaseWorkers.WaitFor(10000);
        end;
      end;
    fEvent.Run;
    Inc(fNow, 3500000);
    Inc(fMono, 3500000);
    fCron.TickAtUtcUs(fNow);
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'slot +1s entered');
    Assert.IsTrue(lSlot2Held.WaitFor(10000) = wrSignaled, 'slot +2s held before execution claim');
    Assert.IsTrue(lEntered3.WaitFor(10000) = wrSignaled, 'slot +3s entered while +2s waited');
    fEvent.EventPlan := '@every 10s';
    lSavedRow := Saved;
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'only non-consecutive started slots +1s and +3s survive reset');

    lReplay := TmaxCron.Create(ctPortable);
    lReplay.ScheduleStore := fStore;
    lSlots := nil;
    Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.InvokeMode := imMainThread;
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lSlots);
          end;
      end));
    lReplay.TickAtUtcUs(fNow);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSlots,
      'restored non-consecutive slots replay exactly');
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    lReplay.Free;
    Finish;
    lEntered1.Free;
    lSlot2Held.Free;
    lEntered3.Free;
    lReleaseWorkers.Free;
  end;

  // Part 3: Fixed-delay reset inside started callback does not rearm replacement fixed-delay early.
  Start;
  lReplay := nil;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fEvent.EventPlan := '@every 1s fixed-delay';
    lCallbackCount := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCallbackCount);
        if lCallbackCount = 1 then
        begin
          aSender.EventPlan := '@every 5s fixed-delay';
          lSavedRow := Saved;
        end;
      end;
    fEvent.Run;
    Advance(1500000);
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000], lSavedRow.DetachedIntervalDueUtcMs, 'fixed-delay started slot journaled');

    lReplay := TmaxCron.Create(ctPortable);
    lReplay.ScheduleStore := fStore;
    lSlots := nil;
    Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lSlots);
          end;
      end));
    lReplay.TickAtUtcUs(fNow);
    AssertIntervalSlots([lBaseMs + 1000], lSlots, 'detached fixed-delay callback replays at restore wake');
    // At +5.5s (4s after restore), replacement 5s fixed-delay must NOT be due yet.
    Inc(fNow, 4000000);
    Inc(fMono, 4000000);
    lReplay.TickAtUtcUs(fNow);
    AssertIntervalSlots([lBaseMs + 1000], lSlots, 'detached completion must not rearm replacement fixed-delay');
    // At +6.5s (5s after reset at +1.5s), replacement fixed-delay fires once.
    Inc(fNow, 1000000);
    Inc(fMono, 1000000);
    lReplay.TickAtUtcUs(fNow);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 6500], lSlots, 'replacement fixed-delay fires at its own deadline');
  finally
    lReplay.Free;
    Finish;
  end;

  // Part 4: Explicit post-restore actions on pending detached work:
  // 0=Stop, 1=Enabled:=False, 2=Run, 3=EventPlan change, 4=Delete, 5=Pause+Resume,
  // 6=Enabled:=True on an already-enabled event.
  for lAction := 0 to 6 do
  begin
    Start;
    try
      lBaseMs := fBase div cCronUsPerMs;
      lSeedRow := Default(TMaxCronPersistedEvent);
      lSeedRow.Name := 'post-restore-' + IntToStr(lAction);
      lSeedRow.EventPlan := '@every 10s';
      lSeedRow.Enabled := lAction in [5, 6];
      lSeedRow.InvokeMode := imMainThread;
      lSeedRow.CompletedThrough := CronInstantUsToDateTime(fBase);
      lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000];
      fStore.Save([lSeedRow]);
      lSlots := nil;
      Assert.AreEqual(1, fCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aEvent;
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lSlots);
            end;
        end));
      case lAction of
        0: lEvent.Stop;
        1: lEvent.Enabled := False;
        2: lEvent.Run;
        3: lEvent.EventPlan := '@every 20s';
        4: Assert.IsTrue(fCron.Delete(lEvent));
        5: Assert.IsTrue(lEvent.Pause);
        6: lEvent.Enabled := True;
      end;
      fCron.TickAtUtcUs(fNow);
      Assert.AreEqual<NativeInt>(0, Length(lSlots), 'action ' + IntToStr(lAction) + ' prevents immediate detached fire');
      if lAction = 5 then
      begin
        Assert.IsTrue(lEvent.Resume);
        fCron.TickAtUtcUs(fNow);
        AssertIntervalSlots([lBaseMs + 1000], lSlots, 'Resume delivers suspended detached occurrence');
      end;
    finally
      lEvent := nil;
      Finish;
    end;
  end;

  // Part 5a: Replacement omSkipIfRunning and limit 1 must not discard already-owed detached occurrences.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lEntered3 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-skip-limit';
    lSeedRow.EventPlan := '@every 10s limit 1';
    lSeedRow.Enabled := True;
    lSeedRow.InvokeMode := imThread;
    lSeedRow.OverlapMode := omSkipIfRunning;
    lSeedRow.CompletedThrough := CronInstantUsToDateTime(fBase + 3500000);
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 3000];
    fStore.Save([lSeedRow]);
    Inc(fNow, 3500000);
    Inc(fMono, 3500000);
    lSlots := nil;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lUtcUs, lMonoUs, lSlotMs: Int64;
          begin
            Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
            lSlotMs := lUtcUs div cCronUsPerMs;
            lSlotsLock.Acquire;
            try
              lSlots := lSlots + [lSlotMs];
            finally
              lSlotsLock.Release;
            end;
            if lSlotMs = lBaseMs + 1000 then
            begin
              lEntered1.SetEvent;
              lReleaseWorkers.WaitFor(10000);
            end else if lSlotMs = lBaseMs + 3000 then
              lEntered3.SetEvent;
          end;
      end));
    fCron.TickAtUtcUs(fNow);
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'first detached occurrence started');
    Assert.IsTrue(lEntered3.WaitFor(10000) = wrSignaled,
      'second detached occurrence ran despite omSkipIfRunning and replacement limit 1');
    lReleaseWorkers.SetEvent;
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    Assert.AreEqual<NativeInt>(2, Length(lSlots), 'both journaled occurrences delivered');
  finally
    lReleaseWorkers.SetEvent;
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lEntered3.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5b: Wall-clock shift while a started callback is running preserves its original UTC due identity.
  Start;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fEvent.EventPlan := '@every 1s';
    lCallbackCount := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCallbackCount);
        if lCallbackCount = 1 then
        begin
          // Shift UTC clock without moving monotonic clock before coherent save.
          Inc(fNow, 500000);
          aSender.EventPlan := '@every 10s';
          lSavedRow := Saved;
        end;
      end;
    fEvent.Run;
    Advance(1500000);
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000], lSavedRow.DetachedIntervalDueUtcMs,
      'started callback preserves its observed UTC due across wall-clock shift');
  finally
    Finish;
  end;

  // Part 5c: Synchronous detached callback replacing OnScheduleProc updates the ordinary pass in the same tick.
  Start;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-refresh-handler';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := True;
    lSeedRow.InvokeMode := imMainThread;
    lSeedRow.CompletedThrough := CronInstantUsToDateTime(fBase + 1000000);
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000];
    fStore.Save([lSeedRow]);
    Inc(fNow, 2500000);
    Inc(fMono, 2500000);
    lSlots := nil;
    lFreshCalls := 0;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lSlots);
            aSender.OnScheduleProc :=
              procedure(aNextSender: IMaxCronEvent)
              begin
                Inc(lFreshCalls);
                CollectIntervalIdentity(lSlots);
              end;
          end;
      end));
    fCron.TickAtUtcUs(fNow);
    Assert.AreEqual(1, lFreshCalls, 'ordinary interval due in same pass must invoke updated callback');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000], lSlots, 'detached and ordinary slots both delivered');
  finally
    Finish;
  end;

  // Part 5d: Expired omSerializeCoalesce with limit 2 saves [1s, 3s] (not [1s, 2s]) when saved before +3s admission.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s limit 2';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omSerializeCoalesce;
    lSlots := nil;
    lAdmissions := 0;
    lSavedRow := Default(TMaxCronPersistedEvent);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs: Int64;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        lSlotsLock.Acquire;
        try
          lSlots := lSlots + [lUtcUs div cCronUsPerMs];
        finally
          lSlotsLock.Release;
        end;
        if (lUtcUs div cCronUsPerMs) = lBaseMs + 1000 then
        begin
          lEntered1.SetEvent;
          lReleaseWorkers.WaitFor(10000);
        end;
      end;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 2 then
            Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'coalesce +1s entered before +2s')
          else if lOrd = 3 then
          begin
            // +1s is running, +2s holds the follower reservation, +3s is about to coalesce over +2s.
            lSavedRow := Saved;
          end;
        end;
      end);
    fEvent.Run;
    Inc(fNow, 4000000);
    Inc(fMono, 4000000);
    fCron.TickAtUtcUs(fNow);
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSlots, 'live coalescing delivered +1s and +3s');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'coalesced expired save must journal +1s and +3s, not superseded +2s');
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5e: omSerialize preserves one-at-a-time FIFO execution across detached replay.
  Start;
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-serialized';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := False;
    lSeedRow.InvokeMode := imThread;
    lSeedRow.OverlapMode := omSerialize;
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 2000];
    fStore.Save([lSeedRow]);
    lSlots := nil;
    lActiveWorkers := 0;
    lMaxConcurrent := 0;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lNowActive: Integer;
            lUtcUs, lMonoUs: Int64;
          begin
            lNowActive := TInterlocked.Increment(lActiveWorkers);
            lSlotsLock.Acquire;
            try
              if lNowActive > lMaxConcurrent then lMaxConcurrent := lNowActive;
              Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
              lSlots := lSlots + [lUtcUs div cCronUsPerMs];
            finally
              lSlotsLock.Release;
            end;
            TThread.Sleep(50);
            TInterlocked.Decrement(lActiveWorkers);
          end;
      end));
    fCron.TickAtUtcUs(fNow);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    Assert.AreEqual(1, lMaxConcurrent, 'omSerialize detached replay must execute one callback at a time');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000], lSlots, 'omSerialize detached replay keeps FIFO order');
  finally
    Finish;
    lSlotsLock.Free;
  end;

  // Part 5f: Host time-zone change moving ValidFrom past a started callback still journals it.
  Start;
  lReplay := nil;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidFrom := CronInstantUsToDateTime(fBase + 1000000);
    lCallbackCount := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCallbackCount);
        if lCallbackCount = 1 then
        begin
          // Shift host zone to UTC-2 so the same local ValidFrom moves 2h later in UTC, past +1s.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('shifted -02', TCronFixedZoneSource.Create(-2 * 3600000))));
          lSavedRow := Saved;
        end;
      end;
    fEvent.Run;
    Advance(1500000);
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion,
      'host zone shift moving ValidFrom past started callback must journal it');
    AssertIntervalSlots([lBaseMs + 1000], lSavedRow.DetachedIntervalDueUtcMs,
      'started callback before shifted ValidFrom is journaled');
    lReplay := TmaxCron.Create(ctPortable);
    lReplay.ScheduleStore := fStore;
    lSlots := nil;
    Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lSlots);
          end;
      end));
    lReplay.TickAtUtcUs(fNow);
    AssertIntervalSlots([lBaseMs + 1000], lSlots, 'journaled callback replays despite shifted ValidFrom');
  finally
    lReplay.Free;
    Finish;
  end;

  // Part 5g: Live omSerializeCoalesce due arriving while detached B is queued behind detached A must not overwrite B.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-coalesce-protect';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := True;
    lSeedRow.InvokeMode := imThread;
    lSeedRow.OverlapMode := omSerializeCoalesce;
    lSeedRow.CompletedThrough := CronInstantUsToDateTime(fBase + 2000000);
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 2000];
    fStore.Save([lSeedRow]);
    Inc(fNow, 3500000);
    Inc(fMono, 3500000);
    lSlots := nil;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lUtcUs, lMonoUs, lSlotMs: Int64;
          begin
            Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
            lSlotMs := lUtcUs div cCronUsPerMs;
            lSlotsLock.Acquire;
            try
              lSlots := lSlots + [lSlotMs];
            finally
              lSlotsLock.Release;
            end;
            if lSlotMs = lBaseMs + 1000 then
            begin
              lEntered1.SetEvent;
              lReleaseWorkers.WaitFor(10000);
            end;
          end;
      end));
    fCron.TickAtUtcUs(fNow);
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'detached A started');
    lReleaseWorkers.SetEvent;
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSlots,
      'live coalescing arrival must not overwrite queued detached occurrence B');
  finally
    lReleaseWorkers.SetEvent;
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5h: Inline main-thread unlimited omSerializeCoalesce expired batch journals all 3 slots when saved in callback 1.
  Start;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := omSerializeCoalesce;
    lSlots := nil;
    lCallbackCount := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lSlots);
        Inc(lCallbackCount);
        if lCallbackCount = 1 then
          lSavedRow := Saved;
      end;
    fEvent.Run;
    Advance(4000000);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSlots,
      'inline expired omSerializeCoalesce batch runs all 3 slots live');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'inline expired omSerializeCoalesce batch must journal all 3 slots, not drop middle slot');
  finally
    Finish;
  end;

  // Part 5i: Expired batch where callback 1 shifts host zone past ValidTo journals only started +1s, not rejected +2s/+3s.
  Start;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := omAllowOverlap;
    lSlots := nil;
    lCallbackCount := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        CollectIntervalIdentity(lSlots);
        Inc(lCallbackCount);
        if lCallbackCount = 1 then
        begin
          // Shift host zone to UTC+2 so local ValidTo moves 2h earlier in UTC, before +2s and +3s.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('shifted +02', TCronFixedZoneSource.Create(2 * 3600000))));
          lSavedRow := Saved;
        end;
      end;
    fEvent.Run;
    Advance(4000000);
    AssertIntervalSlots([lBaseMs + 1000], lSlots, 'live expired batch rejects +2s and +3s after host offset shift');
    Assert.IsFalse(lSavedRow.Enabled, 'expired event stays disabled in snapshot');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000], lSavedRow.DetachedIntervalDueUtcMs,
      'expired batch journal excludes unstarted slots made ineligible by host-zone shift');
  finally
    Finish;
  end;

  // Part 5j: Saving after head +1s is admitted and before its worker starts preserves +1s and remaining slots.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lSlot2Held := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omSerializeCoalesce;
    lSlots := nil;
    lAdmissions := 0;
    lHoldSlot2 := 1;
    lSavedRow := Default(TMaxCronPersistedEvent);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs: Int64;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        lSlotsLock.Acquire;
        try
          lSlots := lSlots + [lUtcUs div cCronUsPerMs];
        finally
          lSlotsLock.Release;
        end;
      end;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronWorkerClaimForTests then
        begin
          if TInterlocked.CompareExchange(lHoldSlot2, 2, 1) = 1 then
          begin
            lSlot2Held.SetEvent;
            lReleaseWorkers.WaitFor(10000);
          end;
        end else if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 2 then
          begin
            Assert.IsTrue(lSlot2Held.WaitFor(10000) = wrSignaled,
              'head +1s must be admitted and held at worker claim before +2s admission');
            // +1s is reserved as the admitted head (ExecutionStarted = False) and fPendingExecutions is empty.
            lSavedRow := Saved;
          end;
        end;
      end);
    fEvent.Run;
    Inc(fNow, 4000000);
    Inc(fMono, 4000000);
    fCron.TickAtUtcUs(fNow);
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSlots,
      'live execution delivers admitted head +1s and coalesced follower +3s');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'save after head admission coalesces pending +2s into +3s while preserving admitted head +1s');
    // Restore saved snapshot into a fresh scheduler and verify restored deliveries match live.
    fStore.Save([lSavedRow]);
    lAfterFirstSlots := nil;
    lReplay := TmaxCron.Create(ctPortable);
    try
      lReplay.ScheduleStore := fStore;
      Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lUtcUs, lMonoUs: Int64;
            begin
              Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
              lSlotsLock.Acquire;
              try
                lAfterFirstSlots := lAfterFirstSlots + [lUtcUs div cCronUsPerMs];
              finally
                lSlotsLock.Release;
              end;
            end;
        end));
      lReplay.TickAtUtcUs(fNow);
      WaitLiveDrain(lReplay, 'Part 5j restored executions drained');
      AssertIntervalSlots(lSlots, lAfterFirstSlots,
        'restored deliveries after head-admission save must match live deliveries');
    finally
      lReplay.Free;
    end;
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lSlot2Held.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5k: Live expired followers queued behind a detached follower are preserved in save, matching dispatch.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-behind-live-expired';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := True;
    lSeedRow.ValidTo := CronInstantUsToDateTime(fBase + 5000000);
    lSeedRow.InvokeMode := imThread;
    lSeedRow.OverlapMode := omSerializeCoalesce;
    lSeedRow.CompletedThrough := CronInstantUsToDateTime(fBase + 2000000);
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 2000];
    fStore.Save([lSeedRow]);
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    Inc(fNow, 6000000);
    Inc(fMono, 6000000);
    lSlots := nil;
    lAdmissions := 0;
    lSavedRow := Default(TMaxCronPersistedEvent);
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lUtcUs, lMonoUs, lSlotMs: Int64;
          begin
            Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
            lSlotMs := lUtcUs div cCronUsPerMs;
            lSlotsLock.Acquire;
            try
              lSlots := lSlots + [lSlotMs];
            finally
              lSlotsLock.Release;
            end;
            if lSlotMs = lBaseMs + 1000 then
            begin
              lEntered1.SetEvent;
              lReleaseWorkers.WaitFor(10000);
            end;
          end;
      end));
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 2 then
            Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'detached +1s holds head before detached +2s')
          else if lOrd = 5 then
            // Detached +1s running, detached +2s at queue front, live +3s/+4s queued behind it, +5s pending.
            lSavedRow := Saved;
        end;
      end);
    fCron.TickAtUtcUs(fNow);
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000, lBaseMs + 4000, lBaseMs + 5000], lSlots,
      'live dispatch preserves all live followers queued behind detached work');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000, lBaseMs + 4000, lBaseMs + 5000],
      lSavedRow.DetachedIntervalDueUtcMs,
      'save preserves all live followers queued behind detached work instead of coalescing them');
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5l: A queued manual RunNow under omSerializeCoalesce supplies replacement credit at execution limit 2.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s limit 2';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omSerializeCoalesce;
    lSlots := nil;
    lAdmissions := 0;
    lSavedRow := Default(TMaxCronPersistedEvent);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs, lSlotMs: Int64;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        lSlotMs := lUtcUs div cCronUsPerMs;
        lSlotsLock.Acquire;
        try
          lSlots := lSlots + [lSlotMs];
        finally
          lSlotsLock.Release;
        end;
        if lSlotMs = lBaseMs + 1000 then
        begin
          lEntered1.SetEvent;
          lReleaseWorkers.WaitFor(10000);
        end;
      end;
    fEvent.Run;
    Inc(fNow, 1000000);
    Inc(fMono, 1000000);
    fCron.TickAtUtcUs(fNow);
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, '+1s holds head before RunNow');
    fEvent.RunNow;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 1 then
            // +1s running, manual RunNow queued at limit 2, expired +2s/+3s unreserved.
            lSavedRow := Saved;
        end;
      end);
    Inc(fNow, 3000000);
    Inc(fMono, 3000000);
    fCron.TickAtUtcUs(fNow);
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSlots,
      'live dispatch transfers RunNow reservation credit to expiring +2s then coalesces to +3s');
    Assert.IsFalse(lSavedRow.Enabled, 'expired event stays disabled in snapshot');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'journal transfers queued RunNow credit at execution limit instead of dropping expiring slots');
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5m: With two live followers queued behind a running detached head, coalescing rotates the queue front.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lSlot2Held := TEvent.Create(nil, True, False, '');
  lEntered3 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'multi-live-follower-rotation';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := True;
    lSeedRow.ValidTo := CronInstantUsToDateTime(fBase + 6000000);
    lSeedRow.InvokeMode := imThread;
    lSeedRow.OverlapMode := omSerializeCoalesce;
    lSeedRow.CompletedThrough := CronInstantUsToDateTime(fBase + 2000000);
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 2000];
    fStore.Save([lSeedRow]);
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    Inc(fNow, 4000000);
    Inc(fMono, 4000000);
    lSlots := nil;
    lAdmissions := 0;
    lSavedRow := Default(TMaxCronPersistedEvent);
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lUtcUs, lMonoUs, lSlotMs: Int64;
          begin
            Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
            lSlotMs := lUtcUs div cCronUsPerMs;
            lSlotsLock.Acquire;
            try
              lSlots := lSlots + [lSlotMs];
            finally
              lSlotsLock.Release;
            end;
            if lSlotMs = lBaseMs + 1000 then
            begin
              lEntered1.SetEvent;
              lEntered3.WaitFor(10000);
            end else if lSlotMs = lBaseMs + 2000 then
            begin
              lSlot2Held.SetEvent;
              lReleaseWorkers.WaitFor(10000);
            end;
          end;
      end));
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 2 then
            Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'detached +1s holds head before detached +2s')
          else if lOrd = 5 then
            // Detached +2s running, live [+3s, +4s] queued, expired [+5s, +6s] unreserved.
            lSavedRow := Saved;
        end;
      end);
    fCron.TickAtUtcUs(fNow);
    lEntered3.SetEvent;
    Assert.IsTrue(lSlot2Held.WaitFor(10000) = wrSignaled, 'detached +2s must hold head with [+3s, +4s] queued');
    Inc(fNow, 3000000);
    Inc(fMono, 3000000);
    fCron.TickAtUtcUs(fNow);
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 5000, lBaseMs + 6000], lSlots,
      'live queue rotation replaces +3s with +5s and +4s with +6s');
    Assert.IsFalse(lSavedRow.Enabled, 'expired event stays disabled in snapshot');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 2000, lBaseMs + 5000, lBaseMs + 6000], lSavedRow.DetachedIntervalDueUtcMs,
      'journal simulates queue rotation across multiple live followers and keeps +5s and +6s');
  finally
    lEntered3.SetEvent;
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lSlot2Held.Free;
    lEntered3.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5n: Changing OverlapMode from omSerialize to omSerializeCoalesce mid-batch honors batch-captured mode.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omSerialize;
    lSlots := nil;
    lAdmissions := 0;
    lSavedRow := Default(TMaxCronPersistedEvent);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs, lSlotMs: Int64;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        lSlotMs := lUtcUs div cCronUsPerMs;
        lSlotsLock.Acquire;
        try
          lSlots := lSlots + [lSlotMs];
        finally
          lSlotsLock.Release;
        end;
        if lSlotMs = lBaseMs + 1000 then
        begin
          lEntered1.SetEvent;
          lReleaseWorkers.WaitFor(10000);
        end;
      end;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 2 then
            Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, '+1s holds head before +2s queues')
          else if lOrd = 3 then
          begin
            aEvent.OverlapMode := omSerializeCoalesce;
            lSavedRow := Saved;
          end;
        end;
      end);
    fEvent.Run;
    Inc(fNow, 4000000);
    Inc(fMono, 4000000);
    fCron.TickAtUtcUs(fNow);
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'detached journal live executions must drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSlots,
      'in-flight omSerialize batch admits +2s and +3s even after OverlapMode changes mid-batch');
    Assert.IsFalse(lSavedRow.Enabled, 'expired event stays disabled in snapshot');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'journal preserves both +2s and +3s using the batch-captured omSerialize mode');
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5o: Main-thread inline RunNow holding the slot blocks a worker-thread omSkipIfRunning expired batch.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lSlot2Held := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  lPublisher := nil;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 2000000);
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := omSkipIfRunning;
    lSlots := nil;
    lAdmissions := 0;
    lSavedRow := Default(TMaxCronPersistedEvent);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs: Int64;
      begin
        if CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs) then
        begin
          lSlotsLock.Acquire;
          try
            lSlots := lSlots + [lUtcUs div cCronUsPerMs];
          finally
            lSlotsLock.Release;
          end;
        end else begin
          // Main-thread inline RunNow holds the slot before ValidTo, then advances clock for the worker tick.
          Inc(fNow, 3000000);
          Inc(fMono, 3000000);
          lEntered1.SetEvent;
          Assert.IsTrue(lReleaseWorkers.WaitFor(10000) = wrSignaled, 'worker tick finished before RunNow returns');
        end;
      end;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 2 then
            // Worker-thread tick opened expired [+1s, +2s] while main-thread RunNow holds fRunning inline.
            lSavedRow := Saved;
        end;
      end);
    fEvent.Run;
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          if lEntered1.WaitFor(10000) = wrSignaled then
            fCron.TickAtUtcUs(fNow);
        finally
          lReleaseWorkers.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(fEvent.RunNow, 'main-thread inline RunNow must succeed before ValidTo');
    lPublisher.WaitFor;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'Part 5o live executions drained');
    Assert.AreEqual(fEvent.Name, lSavedRow.Name, 'worker admission hook must capture a real snapshot row');
    Assert.AreEqual<NativeInt>(0, Length(lSlots),
      'live omSkipIfRunning worker batch skips all slots while main-thread RunNow holds the slot');
    Assert.IsFalse(lSavedRow.Enabled, 'expired event stays disabled in snapshot');
    Assert.AreEqual(0, lSavedRow.DetachedIntervalJournalVersion);
    Assert.AreEqual<NativeInt>(0, Length(lSavedRow.DetachedIntervalDueUtcMs),
      'journal must not replay slots skipped by omSkipIfRunning during an unrelated inline RunNow');
  finally
    lReleaseWorkers.SetEvent;
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lSlot2Held.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5p: A UTC clock jump before an admitted worker starts must not shift the journaled ticket identity.
  Start;
  lSlot2Held := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 1000000);
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omSerialize;
    lSlots := nil;
    lHoldSlot2 := 1;
    lSavedRow := Default(TMaxCronPersistedEvent);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs: Int64;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        lSlotsLock.Acquire;
        try
          lSlots := lSlots + [lUtcUs div cCronUsPerMs];
        finally
          lSlotsLock.Release;
        end;
      end;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      begin
        if aPoint = cCronWorkerClaimForTests then
        begin
          if TInterlocked.CompareExchange(lHoldSlot2, 2, 1) = 1 then
          begin
            lSlot2Held.SetEvent;
            lReleaseWorkers.WaitFor(10000);
          end;
        end;
      end);
    fEvent.Run;
    Inc(fNow, 2000000);
    Inc(fMono, 2000000);
    fCron.TickAtUtcUs(fNow);
    Assert.IsTrue(lSlot2Held.WaitFor(10000) = wrSignaled, 'admitted worker paused before start');
    // Advance UTC by 500 ms without advancing monotonic time before saving.
    Inc(fNow, 500000);
    lSavedRow := Saved;
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'Part 5p live executions drained');
    AssertIntervalSlots([lBaseMs + 1000], lSlots,
      'live callback reports original ticket UTC identity despite UTC jump before start');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots(lSlots, lSavedRow.DetachedIntervalDueUtcMs,
      'journal preserves exact captured ticket UTC identity without shifting by later UTC correction');
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lSlot2Held.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5p-subms: A +1,500 us UTC correction BEFORE interval selection must establish a canonical
  // whole-ms ScheduledUtcUs so live callback and detached journal replay report the exact same microsecond.
  Start;
  lSlot2Held := TEvent.Create(nil, True, False, '');
  lReleaseWorkers := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  lReplay := nil;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 1500000);
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omSerialize;
    lLiveUs := 0;
    lReplayUs := 0;
    lHoldSlot2 := 1;
    lSavedRow := Default(TMaxCronPersistedEvent);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lRun: TMaxCronRunInfo;
      begin
        Assert.IsTrue(TryGetCurrentCronRun(lRun), 'Part 5p-subms expected live run info');
        lSlotsLock.Acquire;
        try
          lLiveUs := lRun.ScheduledUtcUs;
        finally
          lSlotsLock.Release;
        end;
      end;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      begin
        if aPoint = cCronWorkerClaimForTests then
        begin
          if TInterlocked.CompareExchange(lHoldSlot2, 2, 1) = 1 then
          begin
            lSlot2Held.SetEvent;
            lReleaseWorkers.WaitFor(10000);
          end;
        end;
      end);
    fEvent.Run;
    // Apply a +1,500 us UTC correction BEFORE interval selection, then advance 2s to expire and select.
    Inc(fNow, 2000000 + 1500);
    Inc(fMono, 2000000);
    fCron.TickAtUtcUs(fNow);
    Assert.IsTrue(lSlot2Held.WaitFor(10000) = wrSignaled, 'Part 5p-subms admitted worker paused before start');
    lSavedRow := Saved;
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'Part 5p-subms live execution drained');
    Assert.AreEqual<Int64>(fBase + 1000000 + 1000, lLiveUs,
      'Part 5p-subms live ticket must report canonical whole-ms UTC identity after +1500us UTC correction');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    Assert.AreEqual<NativeInt>(1, Length(lSavedRow.DetachedIntervalDueUtcMs),
      'Part 5p-subms expected one detached journal entry');
    lReplay := TmaxCron.Create(ctPortable);
    lReplay.ScheduleStore := fStore;
    Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
      procedure(const aTarget: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        aTarget.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lRun: TMaxCronRunInfo;
          begin
            Assert.IsTrue(TryGetCurrentCronRun(lRun), 'Part 5p-subms expected replay run info');
            lSlotsLock.Acquire;
            try
              lReplayUs := lRun.ScheduledUtcUs;
            finally
              lSlotsLock.Release;
            end;
          end;
      end), 'Part 5p-subms restore failed');
    lReplay.TickAtUtcUs(fNow);
    WaitLiveDrain(lReplay, 'Part 5p-subms replay execution drained');
    Assert.AreEqual<Int64>(lLiveUs, lReplayUs,
      'Part 5p-subms detached replay ScheduledUtcUs must match live callback to the microsecond');
  finally
    lReleaseWorkers.SetEvent;
    SetMaxCronAdmissionHook(nil);
    if lReplay <> nil then
    begin
      lReplay.Shutdown(5000, spWait);
      lReplay.Free;
    end;
    Finish;
    lSlotsLock.Free;
    lSlot2Held.Free;
    lReleaseWorkers.Free;
  end;

  // Part 5p-perf: Limited interval catch-up admission must remain O(1) even when an older
  // unsettled entry holds the settlement ledger open across thousands of admissions.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lPublisher := nil;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 20000;
    fEvent.EventPlan := '@every 1ms limit 16001';
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := omAllowOverlap;
    lCallbackCount := 0;
    SetLength(lSlots, 16001);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lRun: TMaxCronRunInfo;
      begin
        if not TryGetCurrentCronRun(lRun) then
          raise Exception.Create('Part 5p-perf missing run info');
        lSlots[lCallbackCount] := lRun.ScheduledUtcUs;
        Inc(lCallbackCount);
      end;
    fEvent.Run;
    // Queue slot 0 from a worker thread and wait on a TEvent (not TThread.WaitFor, which
    // pumps CheckSynchronize on Windows) so slot 0 remains unsettled at the head of
    // fSettleEntries while the main thread executes the 16,000-slot catch-up tick inline.
    Inc(fNow, 1000);
    Inc(fMono, 1000);
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lEntered1.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'Part 5p-perf worker tick completed');
    Assert.AreEqual(0, lCallbackCount, 'Part 5p-perf queued slot 0 should remain pending before CheckSynchronize');

    Inc(fNow, Int64(16000) * 1000);
    Inc(fMono, Int64(16000) * 1000);
    lPerfStartTick := TThread.GetTickCount64;
    fCron.TickAtUtcUs(fNow);
    lPerfElapsedMs := TThread.GetTickCount64 - lPerfStartTick;

    Assert.AreEqual(16000, lCallbackCount, 'Part 5p-perf expected 16000 inline catch-up deliveries');
    for lPerfIndex := 0 to 15999 do
    begin
      lPerfExpectedUs := fBase + Int64(lPerfIndex + 2) * 1000;
      Assert.AreEqual<Int64>(lPerfExpectedUs, lSlots[lPerfIndex],
        'Part 5p-perf inline delivery order mismatch');
    end;
    lPublisher.WaitFor;
    FreeAndNil(lPublisher);
    while CheckSynchronize(0) do
    begin
      // Drain the queued head entry so the ledger settles cleanly.
    end;
    Assert.AreEqual(16001, lCallbackCount, 'Part 5p-perf expected queued head entry after CheckSynchronize');
    Assert.AreEqual<Int64>(fBase + 1000, lSlots[16000], 'Part 5p-perf queued head slot identity');
    Inc(fNow, 1000);
    Inc(fMono, 1000);
    fCron.TickAtUtcUs(fNow);
    Assert.AreEqual(16001, lCallbackCount, 'Part 5p-perf limited interval must not exceed execution limit');
    Assert.IsFalse(fEvent.Enabled, 'Part 5p-perf limited interval must auto-disable at limit');
    Assert.IsTrue(lPerfElapsedMs < 2000,
      Format('Part 5p-perf limited interval admission regressed to non-constant time (%d ms)',
        [lPerfElapsedMs]));
  finally
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    while CheckSynchronize(0) do
    begin
      // Drain any residual queued callback before Finish.
    end;
    Finish;
    lEntered1.Free;
  end;

  // Part 5p-perf-cron: Ordinary cron ticks must reuse compiled inclusion/exclusion plans
  // instead of reparsing EventPlan and ExceptPlan on every occurrence.
  Start;
  try
    fEvent.TimeZoneId := 'UTC';
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := omAllowOverlap;
    fEvent.EventPlan :=
      '* * * * * * * 0 | */2 * * * * * * 0 | 1-59/2 * * * * * * 0 | ' +
      '*/3 * * * * * * 0 | */5 * * * * * * 0 | */7 * * * * * * 0';
    fEvent.ExceptPlan :=
      '0 0 1 1 * 2099 | 0 0 2 1 * 2099 | 0 0 3 1 * 2099 | ' +
      '0 0 4 1 * 2099 | 0 0 5 1 * 2099 | 0 0 6 1 * 2099';
    lCallbackCount := 0;
    SetLength(lSlots, 4000);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lRun: TMaxCronRunInfo;
      begin
        if not TryGetCurrentCronRun(lRun) then
          raise Exception.Create('Part 5p-perf-cron missing run info');
        lSlots[lCallbackCount] := lRun.ScheduledUtcUs;
        Inc(lCallbackCount);
      end;
    fEvent.Run;
    lPerfStartTick := TThread.GetTickCount64;
    for lPerfIndex := 0 to 3999 do
    begin
      Inc(fNow, cCronUsPerSecond);
      Inc(fMono, cCronUsPerSecond);
      fCron.TickAtUtcUs(fNow);
    end;
    lPerfElapsedMs := TThread.GetTickCount64 - lPerfStartTick;
    Assert.AreEqual(4000, lCallbackCount, 'Part 5p-perf-cron expected 4000 cron deliveries');
    for lPerfIndex := 0 to 3999 do
    begin
      lPerfExpectedUs := fBase + Int64(lPerfIndex + 1) * cCronUsPerSecond;
      Assert.AreEqual<Int64>(lPerfExpectedUs, lSlots[lPerfIndex],
        'Part 5p-perf-cron delivery order mismatch');
    end;
    Assert.IsTrue(lPerfElapsedMs < 1500,
      Format('Part 5p-perf-cron multi-clause cron ticks regressed (%d ms)', [lPerfElapsedMs]));
  finally
    Finish;
  end;

  // Part 5q: Inline omSerializeCoalesce head with a queued detached follower promotes the detached
  // follower on return so +3s coalesces over +2s; journal must match live and not emit +2s.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lSlot2Held := TEvent.Create(nil, True, False, '');
  lEntered3 := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  lPublisher := nil;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'inline-handoff-detached-coalesce';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := True;
    lSeedRow.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    lSeedRow.InvokeMode := imMainThread;
    lSeedRow.OverlapMode := omSerializeCoalesce;
    lSeedRow.CompletedThrough := CronInstantUsToDateTime(fBase);
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 500];
    fStore.Save([lSeedRow]);
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lSlots := nil;
    lAdmissions := 0;
    lSavedRow := Default(TMaxCronPersistedEvent);
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lUtcUs, lMonoUs, lSlotMs: Int64;
          begin
            Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
            lSlotMs := lUtcUs div cCronUsPerMs;
            lSlotsLock.Acquire;
            try
              lSlots := lSlots + [lSlotMs];
            finally
              lSlotsLock.Release;
            end;
            if lSlotMs = lBaseMs + 1000 then
            begin
              // Release worker thread to enqueue detached +500ms behind inline +1s, then save.
              lSlot2Held.SetEvent;
              Assert.IsTrue(lEntered3.WaitFor(10000) = wrSignaled, 'detached +500ms queued behind inline +1s');
              lSavedRow := Saved;
            end;
          end;
      end));
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      var
        lOrd: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lOrd := TInterlocked.Increment(lAdmissions);
          if lOrd = 1 then
          begin
            // Hold worker thread right after opening detached +500ms, before admission.
            lEntered1.SetEvent;
            Assert.IsTrue(lSlot2Held.WaitFor(10000) = wrSignaled, 'main thread inline +1s entered');
          end;
        end;
      end);
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lEntered3.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'worker opened detached +500ms');
    Inc(fNow, 4000000);
    Inc(fMono, 4000000);
    fCron.TickAtUtcUs(fNow);
    lPublisher.WaitFor;
    while CheckSynchronize(0) do
    begin
      // Pump promoted detached +500ms and coalesced +3s on the main thread.
    end;
    SetMaxCronAdmissionHook(nil);
    WaitLiveDrain(fCron, 'Part 5q live executions drained');
    Assert.AreEqual('inline-handoff-detached-coalesce', lSavedRow.Name, 'inline callback captured snapshot row');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 500, lBaseMs + 3000], lSlots,
      'live inline return promotes detached +500ms and coalesces +2s into +3s');
    Assert.IsFalse(lSavedRow.Enabled, 'expired event stays disabled in snapshot');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 500, lBaseMs + 1000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'journal simulates inline head handoff to detached +500ms and omits coalesced +2s');
  finally
    lSlot2Held.SetEvent;
    lEntered3.SetEvent;
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
    lSlot2Held.Free;
    lEntered3.Free;
  end;

  // Part 5r: Serialized handoff OOM on +2s preserves both +2s and +3s for save and next-tick retry.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  lPublisher := nil;
  {$IFNDEF FPC}
  lPrevHandleException := ApplicationHandleException;
  {$ENDIF}
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-handoff-oom';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := False;
    lSeedRow.InvokeMode := imMainThread;
    lSeedRow.OverlapMode := omSerialize;
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000];
    fStore.Save([lSeedRow]);
    lSlots := nil;
    lAdmissions := 0;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lUtcUs, lMonoUs: Int64;
          begin
            Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
            lSlotsLock.Acquire;
            try
              lSlots := lSlots + [lUtcUs div cCronUsPerMs];
            finally
              lSlotsLock.Release;
            end;
          end;
      end));
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lEntered1.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    // Wait via TEvent so main-thread CheckSynchronize is not pumped before installing the hook.
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'worker queued +1s and followers +2s/+3s');
    // Inject OOM when +1s finishes and hands off +2s via PublishQueued.
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint = cCronBeforePublishForTests) and (TInterlocked.Increment(lAdmissions) = 1) then
          raise EInvalidOp.Create('simulated handoff publish failure');
      end);
    // Suppress Vcl.Forms modal Application.HandleException dialog during expected ForceQueue failure.
    {$IFNDEF FPC}
    ApplicationHandleException := nil;
    {$ENDIF}
    try
      while CheckSynchronize(0) do ;
    except
      on EInvalidOp do ; // expected from StartSuccessor -> PublishQueued
    end;
    {$IFNDEF FPC}
    ApplicationHandleException := lPrevHandleException;
    {$ENDIF}
    SetMaxCronAdmissionHook(nil);
    lPublisher.WaitFor;
    WaitLiveDrain(fCron, 'Part 5r post-handoff-OOM drain');
    Assert.AreEqual(1, lAdmissions, 'handoff publish hook must have fired once');
    AssertIntervalSlots([lBaseMs + 1000], lSlots, 'only +1s ran before handoff OOM rolled back +2s and +3s');
    lSavedRow := Saved;
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 2000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'save after serialized handoff OOM must retain both rolled-back +2s and +3s');
    fCron.TickAtUtcUs(fNow);
    WaitLiveDrain(fCron, 'Part 5r post-retry drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSlots,
      'next tick retries both +2s and +3s after handoff OOM');
    Assert.AreEqual<NativeInt>(0, Length(Saved.DetachedIntervalDueUtcMs), 'journal empty after retry completes');
  finally
    {$IFNDEF FPC}
    ApplicationHandleException := lPrevHandleException;
    {$ENDIF}
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
  end;

  // Part 5s: Partial dispatch failure on +2s preserves exact [+1s, +2s, +3s] journal order atomically.
  Start;
  lEntered1 := TEvent.Create(nil, True, False, '');
  lSlotsLock := TCriticalSection.Create;
  lPublisher := nil;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-partial-order';
    lSeedRow.EventPlan := '@every 1s';
    lSeedRow.Enabled := False;
    lSeedRow.InvokeMode := imMainThread;
    lSeedRow.OverlapMode := omSerialize;
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000];
    fStore.Save([lSeedRow]);
    lSlots := nil;
    lAdmissions := 0;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lUtcUs, lMonoUs: Int64;
          begin
            Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
            lSlotsLock.Acquire;
            try
              lSlots := lSlots + [lUtcUs div cCronUsPerMs];
            finally
              lSlotsLock.Release;
            end;
          end;
      end));
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint = cCronBeforeExecutionForTests) and (TInterlocked.Increment(lAdmissions) = 2) then
          raise EInvalidOp.Create('simulated partial dispatch failure on +2s');
      end);
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          try
            fCron.TickAtUtcUs(fNow);
          except
            on EInvalidOp do ; // expected from +2s dispatch failure
          end;
        finally
          lEntered1.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    // Wait via TEvent so +1s stays queued (unpumped) when taking the intermediate snapshot.
    Assert.IsTrue(lEntered1.WaitFor(10000) = wrSignaled, 'worker finished partial dispatch failure');
    SetMaxCronAdmissionHook(nil);
    // +1s is still queued (unpumped) while +2s and +3s are pending retry; order must stay [+1s, +2s, +3s].
    lSavedRow := Saved;
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lSavedRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSavedRow.DetachedIntervalDueUtcMs,
      'save after partial dispatch failure must keep exact [+1s, +2s, +3s] order');
    lPublisher.WaitFor;
    while CheckSynchronize(0) do ;
    fCron.TickAtUtcUs(fNow);
    WaitLiveDrain(fCron, 'Part 5s post-retry drain');
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lSlots,
      'queued +1s followed by retried +2s and +3s deliver exact sequence');
  finally
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    SetMaxCronAdmissionHook(nil);
    Finish;
    lSlotsLock.Free;
    lEntered1.Free;
  end;

  // Part 5t: Replaying a detached occurrence on an enabled interval with CompletedThrough=0
  // must not advance CompletedThrough and shift the ordinary interval phase on a second restore.
  Start;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lSeedRow := Default(TMaxCronPersistedEvent);
    lSeedRow.Name := 'detached-no-phase-shift';
    lSeedRow.EventPlan := '@every 10s';
    lSeedRow.Enabled := True;
    lSeedRow.InvokeMode := imMainThread;
    lSeedRow.OverlapMode := omSerialize;
    lSeedRow.CompletedThrough := 0;
    lSeedRow.NextSchedule := CronInstantUsToDateTime(fBase + 10000000);
    lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeedRow.DetachedIntervalDueUtcMs := [lBaseMs - 5000];
    fStore.Save([lSeedRow]);
    lSlots := nil;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        lEvent := aEvent;
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lSlots);
          end;
      end));
    Assert.AreEqual<Int64>(fBase + 10000000, CronDateTimeToInstantUs(lEvent.NextSchedule),
      'first restore preserves T+10s ordinary schedule');
    fCron.TickAtUtcUs(fNow);
    AssertIntervalSlots([lBaseMs - 5000], lSlots, 'detached occurrence at T-5s replays immediately');
    lSavedRow := Saved;
    Assert.AreEqual<Double>(0.0, lSavedRow.CompletedThrough,
      'detached completion on enabled interval must not advance ordinary CompletedThrough from 0');
    Assert.AreEqual<NativeInt>(0, Length(lSavedRow.DetachedIntervalDueUtcMs), 'detached journal drained');
    Assert.AreEqual<Int64>(fBase + 10000000, CronDateTimeToInstantUs(lSavedRow.NextSchedule),
      'saved NextSchedule remains T+10s');
    // Second restore at T must still schedule ordinary run at T+10s (not T+5s).
    fStore.Save([lSavedRow]);
    lAfterFirstSlots := nil;
    lEvent := nil;
    lReplay := TmaxCron.Create(ctPortable);
    try
      lReplay.ScheduleStore := fStore;
      Assert.AreEqual(1, lReplay.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aEvent;
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              CollectIntervalIdentity(lAfterFirstSlots);
            end;
        end));
      Assert.AreEqual<Int64>(fBase + 10000000, CronDateTimeToInstantUs(lEvent.NextSchedule),
        'second restore preserves T+10s ordinary schedule instead of shifting to T+5s');
      Inc(fNow, 5000000);
      Inc(fMono, 5000000);
      lReplay.TickAtUtcUs(fNow);
      Assert.AreEqual<NativeInt>(0, Length(lAfterFirstSlots), 'ordinary run must not fire early at T+5s');
      Inc(fNow, 5000000);
      Inc(fMono, 5000000);
      lReplay.TickAtUtcUs(fNow);
      AssertIntervalSlots([lBaseMs + 10000], lAfterFirstSlots, 'ordinary run fires on phase at T+10s');
    finally
      lEvent := nil;
      lReplay.Free;
    end;
  finally
    lEvent := nil;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.DetachedJournalValidationAndLegacyFallback;
var
  lBaseMs: Int64;
  lIncumbent: IMaxCronEvent;
  lRow: TMaxCronPersistedEvent;
  lSlots: TArray<Int64>;
  lBinderCalled, lRaised: Boolean;
  lCase: Integer;
begin
  // Part 1: Invalid detached journal rows fail before binder execution and preserve incumbents.
  for lCase := 0 to 4 do
  begin
    Start;
    try
      lIncumbent := fEvent;
      lRow := Default(TMaxCronPersistedEvent);
      lRow.Name := 'bad-row';
      lRow.EventPlan := '@every 1s';
      case lCase of
        0: lRow.DetachedIntervalJournalVersion := -1;
        1: lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion + 1;
        2:
          begin
            lRow.DetachedIntervalJournalVersion := 0;
            lRow.DetachedIntervalDueUtcMs := [1000];
          end;
        3:
          begin
            lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
            lRow.DetachedIntervalDueUtcMs := [0];
          end;
        4:
          begin
            lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
            lRow.DetachedIntervalDueUtcMs := [High(Int64) div cCronUsPerMs + 1];
          end;
      end;
      fStore.Save([lRow]);
      lBinderCalled := False;
      lRaised := False;
      try
        fCron.RestoreScheduleState(True,
          procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
          begin
            lBinderCalled := True;
          end);
      except
        on E: Exception do
          lRaised := True;
      end;
      Assert.IsTrue(lRaised, 'invalid detached journal case ' + IntToStr(lCase) + ' must raise');
      Assert.IsFalse(lBinderCalled, 'invalid detached journal case ' + IntToStr(lCase) + ' must fail before binder');
      Assert.AreEqual<NativeInt>(1, Length(fCron.Snapshot), 'incumbent count preserved');
      Assert.IsTrue(fCron.Snapshot[0] = lIncumbent, 'incumbent event preserved');

      // Merge restore (aReplaceExisting = False) must also validate before registering
      // the event via Add so a corrected retry with the same name succeeds.
      lBinderCalled := False;
      lRaised := False;
      try
        fCron.RestoreScheduleState(False,
          procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
          begin
            lBinderCalled := True;
          end);
      except
        on E: Exception do
          lRaised := True;
      end;
      Assert.IsTrue(lRaised, 'merge invalid detached journal case ' + IntToStr(lCase) + ' must raise');
      Assert.IsFalse(lBinderCalled, 'merge invalid detached journal case ' + IntToStr(lCase) + ' must fail before binder');
      Assert.AreEqual<NativeInt>(1, Length(fCron.Snapshot), 'merge invalid row must not leave empty event registered');
      lRow.DetachedIntervalJournalVersion := 0;
      lRow.DetachedIntervalDueUtcMs := nil;
      fStore.Save([lRow]);
      Assert.AreEqual(1, fCron.RestoreScheduleState(False),
        'corrected merge retry should succeed for case ' + IntToStr(lCase));
      Assert.AreEqual<NativeInt>(2, Length(fCron.Snapshot), 'corrected merge retry should register row');
    finally
      lIncumbent := nil;
      Finish;
    end;
  end;

  // Part 2: Legacy/custom store row with version=0 restores cleanly via ordinary checkpoint recovery.
  Start;
  try
    lBaseMs := fBase div cCronUsPerMs;
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'legacy-v0';
    lRow.EventPlan := '@every 1s';
    lRow.Enabled := True;
    lRow.InvokeMode := imMainThread;
    lRow.MisfirePolicy := mpDefault;
    lRow.CompletedThrough := CronInstantUsToDateTime(fBase);
    lRow.DetachedIntervalJournalVersion := 0;
    lRow.DetachedIntervalDueUtcMs := nil;
    fStore.Save([lRow]);
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    Inc(fNow, 2500000);
    Inc(fMono, 2500000);
    lSlots := nil;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        Assert.AreEqual(0, aState.DetachedIntervalJournalVersion);
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            CollectIntervalIdentity(lSlots);
          end;
      end));
    fCron.TickAtUtcUs(fNow);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000], lSlots, 'legacy row uses ordinary checkpoint replay');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.HeapContinuationRebuildInterleaving;
  procedure RunBoundedChild(const aSpec: string);
  var
    lBaseTemp, lDir, lLogPath, lDiagnostic: string;
    lId: TGUID;
    lChild: TTestChildProcess;
    lExitCode: Integer;
    lLog: TStringList;
    lFailed: Boolean;
    lRec: TSearchRec;
  begin
    if CreateGUID(lId) <> 0 then
      raise Exception.Create('Could not create unique temp directory GUID');
    {$IFDEF FPC}
    lBaseTemp := GetTempDir(False);
    {$ELSE}
    lBaseTemp := TPath.GetTempPath;
    {$ENDIF}
    lDir := TestChildPath(ExcludeTrailingPathDelimiter(lBaseTemp),
      'maxcron-heap-' + StringReplace(StringReplace(GUIDToString(lId), '{', '', [rfReplaceAll]), '}', '', [rfReplaceAll]));
    if not ForceDirectories(lDir) then
      raise Exception.Create('Could not create temp directory: ' + lDir);
    lFailed := True;
    lChild := TTestChildProcess.Create(lDir);
    try
      lChild.Start(cAllocChildMode, aSpec);
      lExitCode := lChild.WaitForExit;
      lDiagnostic := '';
      lLogPath := TestChildPath(lDir, 'out.log');
      if FileExists(lLogPath) then
      begin
        lLog := TStringList.Create;
        try
          lLog.LoadFromFile(lLogPath);
          lDiagnostic := lLog.Text;
        finally
          lLog.Free;
        end;
      end;
      Assert.AreEqual(0, lExitCode, Format('Heap rebuild child %s failed (exit=%d): %s',
        [aSpec, lExitCode, lDiagnostic]));
      lFailed := False;
    finally
      try
        lChild.Free;
        if FindFirst(TestChildPath(lDir, '*'), faAnyFile, lRec) = 0 then
        try
          repeat
            if (lRec.Name <> '.') and (lRec.Name <> '..') and ((lRec.Attr and faDirectory) = 0) then
              DeleteFile(TestChildPath(lDir, lRec.Name));
          until FindNext(lRec) <> 0;
        finally
          FindClose(lRec);
        end;
        RemoveTestChildDirectory(lDir);
      except
        // Preserve the original child diagnostic or timeout exception if the probe failed.
        if not lFailed then
          raise;
      end;
    end;
  end;
begin
  RunBoundedChild('heap-cont-dedup:0');
  RunBoundedChild('heap-cont-rebuild-fail:0');
end;

procedure WaitLiveExecutionsDrain(const aCron: TmaxCron; const aMessage: string);
var
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  while (GetMaxCronLiveExecutionsForTests(aCron) > 0) and (lWatch.ElapsedMilliseconds < 10000) do
    TThread.Sleep(1);
  Assert.AreEqual(0, GetMaxCronLiveExecutionsForTests(aCron), aMessage);
end;

procedure WaitCompletedThroughAtLeast(const aEvent: IMaxCronEvent; const aTargetUs: Int64;
  const aMessage: string);
const
  cTimeoutMs = 30000;
var
  lWatch: TStopwatch;
  lActualUs: Int64;
begin
  lWatch := TStopwatch.StartNew;
  lActualUs := GetMaxCronCompletedThroughForTests(aEvent);
  while (lActualUs < aTargetUs) and (lWatch.ElapsedMilliseconds < cTimeoutMs) do
  begin
    if lWatch.ElapsedMilliseconds < 10 then
      TThread.Yield
    else
      TThread.Sleep(1);
    lActualUs := GetMaxCronCompletedThroughForTests(aEvent);
  end;
  Assert.IsTrue(lActualUs >= aTargetUs,
    Format('%s (expected >= %d, actual=%d after %d ms)',
      [aMessage, aTargetUs, lActualUs, lWatch.ElapsedMilliseconds]));
end;

procedure TTestRestartCatchUp.MeasureSaveEligibilityRetryWork(const aInitialTicks, aRetryAppends: Integer;
  out aCounts: TMaxCronSaveEligibilityCountsForTests; out aRow: TMaxCronPersistedEvent);
var
  lPublisher: TThread;
  lPublished: TEvent;
  lCallbacks, i: Integer;
begin
  aCounts := Default(TMaxCronSaveEligibilityCountsForTests);
  aRow := Default(TMaxCronPersistedEvent);
  Start;
  lPublished := TEvent.Create(nil, True, False, '');
  lPublisher := nil;
  try
    fEvent.EventPlan := '@every 1s';
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := omSerialize;
    fEvent.ValidFrom := CronInstantUsToDateTime(fBase);
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + Int64(aInitialTicks + aRetryAppends + 10) * 1000000);
    lCallbacks := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCallbacks);
      end;
    fEvent.Run;

    // Queue the first occurrence on the main thread from a worker so it stays unsettled
    // and keeps all subsequent fixed-rate tickets open in the settle ring.
    Inc(fNow, 1000000);
    Inc(fMono, 1000000);
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lPublished.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'Initial bounded-interval tick completed');
    Assert.AreEqual(0, lCallbacks, 'Head callback must stay queued and unsettled');

    for i := 2 to aInitialTicks do
      Advance(1000000);
    Assert.AreEqual(0, lCallbacks, 'Initial ticks must stay queued behind unsettled head');

    ResetMaxCronSaveEligibilityCountsForTests;
    SetMaxCronSaveEligibilityEvalHook(
      procedure(const aEvent: IMaxCronEvent; const aPass: Integer)
      begin
        if aPass < aRetryAppends then
          Advance(1000000);
      end);
    try
      aRow := Saved;
    finally
      SetMaxCronSaveEligibilityEvalHook(nil);
    end;
    aCounts := GetMaxCronSaveEligibilityCountsForTests;
    Assert.AreEqual(fEvent.Name, aRow.Name, 'Save must complete and emit event row');
    Assert.IsTrue(aRow.Enabled, 'Bounded interval with unfinished normal work stays enabled');
    Assert.AreEqual<Int64>(fBase, CronDateTimeToInstantUs(aRow.CompletedThrough),
      'Unsettled head at +1s keeps checkpoint at initial base');
    Assert.AreEqual<Int64>(aRetryAppends + 1, aCounts.EvalPasses,
      'Each retry append should trigger one incremental evaluation pass');

    while lCallbacks < aInitialTicks + aRetryAppends do
    begin
      if not CheckSynchronize(50) then
        Break;
    end;
    Assert.AreEqual(aInitialTicks + aRetryAppends, lCallbacks,
      'All queued fixed-rate occurrences must drain cleanly');
  finally
    SetMaxCronSaveEligibilityEvalHook(nil);
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    while CheckSynchronize(0) do
    begin
      // Drain any residual main-thread callbacks before Finish.
    end;
    Finish;
    lPublished.Free;
  end;
end;

procedure TTestRestartCatchUp.SaveEligibilityRetryScalingAndAlignment;
const
  cSmall = 16;
  cLarge = 128;
var
  lSmallCounts, lLargeCounts, lCounts: TMaxCronSaveEligibilityCountsForTests;
  lRow: TMaxCronPersistedEvent;
  lEntered: array[1..5] of TEvent;
  lRelease: array[1..5] of TEvent;
  lFinished: array[1..5] of TEvent;
  lBaseMs: Int64;
  lPublisher: TThread;
  lPublished: TEvent;
  lCallbacks, i: Integer;
begin
  // Part 1: Linear scaling of lock-held scans and unlocked evaluations across K retries (M vs 8M).
  MeasureSaveEligibilityRetryWork(cSmall, cSmall, lSmallCounts, lRow);
  MeasureSaveEligibilityRetryWork(cLarge, cLarge, lLargeCounts, lRow);
  Assert.IsTrue(lSmallCounts.EntriesScanned > 0, 'Small run must scan settle entries');
  Assert.IsTrue(lSmallCounts.SlotsEvaluated > 0, 'Small run must evaluate eligibility slots');
  Assert.IsTrue(lLargeCounts.EntriesScanned <= lSmallCounts.EntriesScanned * 12,
    Format('Lock-held eligibility scans must grow linearly with 8x scale (small=%d, large=%d)',
      [lSmallCounts.EntriesScanned, lLargeCounts.EntriesScanned]));
  Assert.IsTrue(lLargeCounts.SlotsEvaluated <= lSmallCounts.SlotsEvaluated * 12,
    Format('Unlocked eligibility evaluations must grow linearly with 8x scale (small=%d, large=%d)',
      [lSmallCounts.SlotsEvaluated, lLargeCounts.SlotsEvaluated]));

  // Part 2: Concurrent head advance + tail append + head-only advance keeps cache aligned
  // to (seq - fSettleHeadSeq) and produces exact detached journal and checkpoint.
  Start;
  for i := 1 to 5 do
  begin
    lEntered[i] := TEvent.Create(nil, True, False, '');
    lRelease[i] := TEvent.Create(nil, True, False, '');
    lFinished[i] := TEvent.Create(nil, True, False, '');
  end;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fEvent.EventPlan := '@every 1s';
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omAllowOverlap;
    fEvent.ValidFrom := CronInstantUsToDateTime(fBase);
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 5000000);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs: Int64;
        lSlotIndex: Integer;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        lSlotIndex := Integer((lUtcUs - fBase) div 1000000);
        Assert.IsTrue((lSlotIndex >= 1) and (lSlotIndex <= 5), 'Unexpected slot index');
        lEntered[lSlotIndex].SetEvent;
        try
          lRelease[lSlotIndex].WaitFor(10000);
        finally
          lFinished[lSlotIndex].SetEvent;
        end;
      end;
    fEvent.Run;

    for i := 1 to 3 do
    begin
      Advance(1000000);
      Assert.IsTrue(lEntered[i].WaitFor(10000) = wrSignaled, 'Slot ' + IntToStr(i) + ' entered');
    end;

    ResetMaxCronSaveEligibilityCountsForTests;
    SetMaxCronSaveEligibilityEvalHook(
      procedure(const aEvent: IMaxCronEvent; const aPass: Integer)
      begin
        if aPass = 0 then
        begin
          // Drain head slot +1s (HeadSeq 1->2) and append tail slot +4s.
          lRelease[1].SetEvent;
          Assert.IsTrue(lFinished[1].WaitFor(10000) = wrSignaled, 'Slot 1 finished');
          WaitCompletedThroughAtLeast(fEvent, fBase + 1000000, 'Slot 1 CompletedThrough advanced');
          Advance(1000000);
          Assert.IsTrue(lEntered[4].WaitFor(10000) = wrSignaled, 'Slot 4 entered');
        end else if aPass = 1 then
        begin
          // Drain head slot +2s (HeadSeq 2->3) and advance past ValidTo (+6s) to fire +5s and expire.
          lRelease[2].SetEvent;
          Assert.IsTrue(lFinished[2].WaitFor(10000) = wrSignaled, 'Slot 2 finished');
          WaitCompletedThroughAtLeast(fEvent, fBase + 2000000, 'Slot 2 CompletedThrough advanced');
          Advance(2000000);
          Assert.IsTrue(lEntered[5].WaitFor(10000) = wrSignaled, 'Slot 5 entered');
        end else if aPass = 2 then
        begin
          // Drain head slot +3s with NO tail append (HeadSeq 3->4): must finish with 0 extra scans.
          lRelease[3].SetEvent;
          Assert.IsTrue(lFinished[3].WaitFor(10000) = wrSignaled, 'Slot 3 finished');
          WaitCompletedThroughAtLeast(fEvent, fBase + 3000000, 'Slot 3 CompletedThrough advanced');
        end;
      end);
    try
      lRow := Saved;
    finally
      SetMaxCronSaveEligibilityEvalHook(nil);
    end;
    lCounts := GetMaxCronSaveEligibilityCountsForTests;
    for i := 1 to 5 do
      lRelease[i].SetEvent;
    WaitLiveExecutionsDrain(fCron, 'Part 2 live workers must drain');

    Assert.AreEqual<Int64>(3, lCounts.EvalPasses, 'Head-only drain on final pass must not trigger another eval');
    Assert.AreEqual<Int64>(5, lCounts.EntriesScanned, 'Only initial 3 + 2 appended tail entries scanned');
    Assert.AreEqual<Int64>(5, lCounts.SlotsEvaluated, 'Only initial 3 + 2 appended tail slots evaluated');
    Assert.IsFalse(lRow.Enabled, 'Auto-disabled interval with only detached work saves disabled');
    Assert.AreEqual<Int64>(fBase + 3000000, CronDateTimeToInstantUs(lRow.CompletedThrough),
      'Checkpoint reflects settled slots +1s..+3s');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 4000, lBaseMs + 5000], lRow.DetachedIntervalDueUtcMs,
      'Remaining aligned slots +4s and +5s journaled as detached');
  finally
    SetMaxCronSaveEligibilityEvalHook(nil);
    for i := 1 to 5 do
      lRelease[i].SetEvent;
    WaitLiveExecutionsDrain(fCron, 'Part 2 cleanup drain');
    Finish;
    for i := 1 to 5 do
    begin
      lEntered[i].Free;
      lRelease[i].Free;
      lFinished[i].Free;
    end;
  end;

  // Part 3: Editing ValidTo on an auto-disabled interval (same run generation, same ring bounds)
  // restarts eligibility evaluation from scratch and reflects the updated validity bound.
  Start;
  lPublished := TEvent.Create(nil, True, False, '');
  lPublisher := nil;
  try
    lBaseMs := fBase div cCronUsPerMs;
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    fEvent.EventPlan := '@every 1s';
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := omSerialize;
    fEvent.ValidFrom := CronInstantUsToDateTime(fBase);
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3000000);
    lCallbacks := 0;
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCallbacks);
      end;
    fEvent.Run;

    // Queue +1s from a worker thread, then expire at +3s so +1s, +2s, +3s sit unsettled.
    Inc(fNow, 1000000);
    Inc(fMono, 1000000);
    lPublisher := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          fCron.TickAtUtcUs(fNow);
        finally
          lPublished.SetEvent;
        end;
      end);
    lPublisher.FreeOnTerminate := False;
    lPublisher.Start;
    Assert.IsTrue(lPublished.WaitFor(10000) = wrSignaled, 'Part 3 initial tick completed');
    Advance(3000000);
    Assert.AreEqual(0, lCallbacks, 'Part 3 callbacks remain queued');

    ResetMaxCronSaveEligibilityCountsForTests;
    SetMaxCronSaveEligibilityEvalHook(
      procedure(const aEvent: IMaxCronEvent; const aPass: Integer)
      begin
        if aPass = 0 then
          // Widen ValidTo without changing run generation, head seq, or ring count.
          fEvent.ValidTo := CronInstantUsToDateTime(fBase + 5000000);
      end);
    try
      lRow := Saved;
    finally
      SetMaxCronSaveEligibilityEvalHook(nil);
    end;
    lCounts := GetMaxCronSaveEligibilityCountsForTests;
    Assert.AreEqual<Int64>(2, lCounts.EvalPasses, 'ValidTo edit must trigger full re-evaluation pass');
    Assert.AreEqual<Int64>(6, lCounts.EntriesScanned, 'Full rescan of all 3 entries after ValidTo change');
    Assert.AreEqual<Int64>(6, lCounts.SlotsEvaluated, 'Full re-evaluation of all 3 slots after ValidTo change');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, lRow.DetachedIntervalJournalVersion);
    AssertIntervalSlots([lBaseMs + 1000, lBaseMs + 2000, lBaseMs + 3000], lRow.DetachedIntervalDueUtcMs,
      'Widened ValidTo preserves all 3 selected-before-expiry slots');

    while CheckSynchronize(10) do
    begin
      // Drain queued callbacks.
    end;
  finally
    SetMaxCronSaveEligibilityEvalHook(nil);
    if lPublisher <> nil then
    begin
      lPublisher.WaitFor;
      lPublisher.Free;
    end;
    while CheckSynchronize(0) do
    begin
      // Drain any residual callbacks.
    end;
    Finish;
    lPublished.Free;
  end;
end;

procedure TTestRestartCatchUp.MeasureFixedDelaySaveEligibilityRetryWork(const aInitialCycles, aRetryCycles: Integer;
  out aCounts: TMaxCronSaveEligibilityCountsForTests; out aRow, aFreshRow: TMaxCronPersistedEvent);
const
  cTimeoutMs = 30000;
var
  lPinEntered, lPinRelease, lTickReq, lTickDone: TEvent;
  lTicker: TThread;
  lStopWorker: Boolean;
  lTickError: string;
  lTickTargetUs, lPinSlotUs, lLastCompletedUs: Int64;
  lFixedDelayCallbacks, lExpectedCallbacks, i: Integer;
  lWatch: TStopwatch;
begin
  aCounts := Default(TMaxCronSaveEligibilityCountsForTests);
  aRow := Default(TMaxCronPersistedEvent);
  aFreshRow := Default(TMaxCronPersistedEvent);
  Start;
  lPinEntered := TEvent.Create(nil, True, False, '');
  lPinRelease := TEvent.Create(nil, True, False, '');
  lTickReq := TEvent.Create(nil, False, False, '');
  lTickDone := TEvent.Create(nil, False, False, '');
  lTicker := nil;
  lStopWorker := False;
  lTickError := '';
  lTickTargetUs := 0;
  lFixedDelayCallbacks := 0;
  lPinSlotUs := fBase + 1000000;
  try
    lTicker := TThread.CreateAnonymousThread(
      procedure
      begin
        while lTickReq.WaitFor(cTimeoutMs) = wrSignaled do
        begin
          if lStopWorker then
            Break;
          try
            fCron.TickAtUtcUs(lTickTargetUs);
          except
            on E: Exception do
              lTickError := E.ClassName + ': ' + E.Message;
          end;
          lTickDone.SetEvent;
        end;
      end);
    lTicker.FreeOnTerminate := False;
    lTicker.Start;

    fEvent.EventPlan := '@every 1s';
    fEvent.InvokeMode := imThread;
    fEvent.OverlapMode := omAllowOverlap;
    fEvent.ValidFrom := CronInstantUsToDateTime(fBase);
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + Int64(aInitialCycles + aRetryCycles + 20) * 1000000);
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lUtcUs, lMonoUs: Int64;
      begin
        Assert.IsTrue(CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs));
        if lUtcUs = lPinSlotUs then
        begin
          lPinEntered.SetEvent;
          lPinRelease.WaitFor(cTimeoutMs);
        end else
          Inc(lFixedDelayCallbacks);
      end;
    fEvent.Run;

    // Pin the settle ring head with a started prior-plan callback.
    Advance(1000000);
    Assert.IsTrue(lPinEntered.WaitFor(10000) = wrSignaled, 'Prior-plan head callback entered');

    // Replace with a fixed-delay plan while keeping OverlapMode = omAllowOverlap; no further config edits.
    fEvent.EventPlan := '@every 1s fixed-delay';
    fEvent.InvokeMode := imMainThread;

    // Grow the pinned settle ring with completed fixed-delay cycles (each increments fIntervalRunGeneration).
    for i := 1 to aInitialCycles do
      Advance(1000000);
    Assert.AreEqual(aInitialCycles, lFixedDelayCallbacks, 'Initial fixed-delay cycles completed');

    // Dispatch one unsettled current-generation fixed-delay occurrence from a worker thread so it stays queued.
    Inc(fNow, 1000000);
    Inc(fMono, 1000000);
    lTickTargetUs := fNow;
    lTickError := '';
    lTickReq.SetEvent;
    Assert.IsTrue(lTickDone.WaitFor(10000) = wrSignaled, 'Initial worker fixed-delay tick completed');
    Assert.AreEqual('', lTickError, 'Initial worker fixed-delay tick succeeded');
    Assert.AreEqual(aInitialCycles, lFixedDelayCallbacks, 'Queued fixed-delay occurrence waits on main thread');

    ResetMaxCronSaveEligibilityCountsForTests;
    SetMaxCronSaveEligibilityEvalHook(
      procedure(const aEvent: IMaxCronEvent; const aPass: Integer)
      begin
        if aPass < aRetryCycles then
        begin
          // Complete the queued fixed-delay callback (rearming the timer), then dispatch the next generation.
          lExpectedCallbacks := aInitialCycles + aPass + 1;
          lWatch := TStopwatch.StartNew;
          while (lFixedDelayCallbacks < lExpectedCallbacks) and (lWatch.ElapsedMilliseconds < cTimeoutMs) do
            CheckSynchronize(10);
          Assert.AreEqual(lExpectedCallbacks, lFixedDelayCallbacks,
            'Queued fixed-delay callback must complete before next retry dispatch');
          Inc(fNow, 1000000);
          Inc(fMono, 1000000);
          lTickTargetUs := fNow;
          lTickError := '';
          lTickReq.SetEvent;
          Assert.IsTrue(lTickDone.WaitFor(10000) = wrSignaled, 'Retry worker fixed-delay tick completed');
          Assert.AreEqual('', lTickError, 'Retry worker fixed-delay tick succeeded');
        end;
      end);
    try
      aRow := Saved;
    finally
      SetMaxCronSaveEligibilityEvalHook(nil);
    end;
    aCounts := GetMaxCronSaveEligibilityCountsForTests;

    // Capture a fresh zero-retry save in the exact same live state to verify identical classification/journal.
    aFreshRow := Saved;

    lLastCompletedUs := fNow - 1000000;
    Assert.AreEqual(fEvent.Name, aRow.Name, 'Fixed-delay save must emit event row');
    Assert.IsTrue(aRow.Enabled, 'Active fixed-delay event with unsettled tail stays enabled');
    Assert.AreEqual<Int64>(lLastCompletedUs, CronDateTimeToInstantUs(aRow.CompletedThrough),
      'CompletedThrough advances past detached prior-plan head to last completed fixed-delay run');
    Assert.AreEqual(cMaxCronDetachedJournalVersion, aRow.DetachedIntervalJournalVersion,
      'Pinned prior-plan callback emits detached journal');
    AssertIntervalSlots([lPinSlotUs div cCronUsPerMs], aRow.DetachedIntervalDueUtcMs,
      'Detached journal contains only the pinned prior-plan callback');
    Assert.AreEqual<Int64>(aRetryCycles + 1, aCounts.EvalPasses,
      'Each fixed-delay retry triggers one evaluation pass');

    Assert.AreEqual(aFreshRow.Enabled, aRow.Enabled, 'Retry save Enabled matches fresh save');
    Assert.AreEqual<Int64>(CronDateTimeToInstantUs(aFreshRow.CompletedThrough),
      CronDateTimeToInstantUs(aRow.CompletedThrough), 'Retry save CompletedThrough matches fresh save');
    Assert.AreEqual<Int64>(CronDateTimeToInstantUs(aFreshRow.NextSchedule),
      CronDateTimeToInstantUs(aRow.NextSchedule), 'Retry save NextSchedule matches fresh save');
    Assert.AreEqual(aFreshRow.DetachedIntervalJournalVersion, aRow.DetachedIntervalJournalVersion,
      'Retry save journal version matches fresh save');
    AssertIntervalSlots(aFreshRow.DetachedIntervalDueUtcMs, aRow.DetachedIntervalDueUtcMs,
      'Retry save detached journal matches fresh save');

    // Drain the final queued fixed-delay occurrence before teardown.
    lExpectedCallbacks := aInitialCycles + aRetryCycles + 1;
    lWatch := TStopwatch.StartNew;
    while (lFixedDelayCallbacks < lExpectedCallbacks) and (lWatch.ElapsedMilliseconds < cTimeoutMs) do
      CheckSynchronize(10);
    Assert.AreEqual(lExpectedCallbacks, lFixedDelayCallbacks, 'Final queued fixed-delay occurrence drained');
  finally
    SetMaxCronSaveEligibilityEvalHook(nil);
    lPinRelease.SetEvent;
    if lTicker <> nil then
    begin
      lStopWorker := True;
      lTickReq.SetEvent;
      lTicker.WaitFor;
      lTicker.Free;
    end;
    while CheckSynchronize(0) do
    begin
      // Drain any residual main-thread callbacks before teardown.
    end;
    WaitLiveExecutionsDrain(fCron, 'Fixed-delay scaling cleanup drain');
    Finish;
    lPinEntered.Free;
    lPinRelease.Free;
    lTickReq.Free;
    lTickDone.Free;
  end;
end;

procedure TTestRestartCatchUp.FixedDelaySaveEligibilityRetryScaling;
const
  cSmall = 16;
  cLarge = 128;
var
  lSmallCounts, lLargeCounts: TMaxCronSaveEligibilityCountsForTests;
  lSmallRow, lSmallFresh, lLargeRow, lLargeFresh: TMaxCronPersistedEvent;
begin
  MeasureFixedDelaySaveEligibilityRetryWork(cSmall, cSmall, lSmallCounts, lSmallRow, lSmallFresh);
  MeasureFixedDelaySaveEligibilityRetryWork(cLarge, cLarge, lLargeCounts, lLargeRow, lLargeFresh);
  Assert.IsTrue(lSmallCounts.EntriesScanned > 0, 'Small fixed-delay run must scan settle entries');
  Assert.IsTrue(lSmallCounts.SlotsEvaluated > 0, 'Small fixed-delay run must evaluate eligibility slots');
  Assert.IsTrue(lLargeCounts.EntriesScanned <= lSmallCounts.EntriesScanned * 12,
    Format('Fixed-delay lock-held eligibility scans must grow linearly with 8x scale (small=%d, large=%d)',
      [lSmallCounts.EntriesScanned, lLargeCounts.EntriesScanned]));
  Assert.IsTrue(lLargeCounts.SlotsEvaluated <= lSmallCounts.SlotsEvaluated * 12,
    Format('Fixed-delay unlocked eligibility evaluations must grow linearly with 8x scale (small=%d, large=%d)',
      [lSmallCounts.SlotsEvaluated, lLargeCounts.SlotsEvaluated]));
end;

type
  EStageCleanupFailure = class(Exception);
  EStageLockHeldTimeout = class(Exception);
  TStageRawPeriodProc = reference to procedure(aUtcMs: Int64);
  TStageShouldThrowFunc = reference to function: Boolean;

  TStageProbingRuleSource = class(TInterfacedObject, ICronZoneRuleSource)
  private
    fOffsetMs, fPeriodMs: Int64;
    fOnGetRawPeriod: TStageRawPeriodProc;
  public
    constructor Create(const aOffsetMinutes: Integer; const aPeriodMs: Int64;
      const aOnGetRawPeriod: TStageRawPeriodProc);
    function GetRawPeriod(const aUtcMs: Int64): TCronZonePeriod;
  end;

  TStageThrowingReleaseZone = class(TInterfacedObject, ICronZoneRules)
  private
    fInner: ICronZoneRules;
    fShouldThrow: TStageShouldThrowFunc;
  public
    constructor Create(const aInner: ICronZoneRules; const aShouldThrow: TStageShouldThrowFunc);
    function _Release: Integer; {$IF Defined(FPC) and not Defined(MSWINDOWS)}cdecl;{$ELSE}stdcall;{$ENDIF}
    function GetName: string;
    function GetPeriod(const aUtcMs: Int64): TCronZonePeriod;
    function UtcToLocalMs(const aUtcMs: Int64): Int64;
    function MapLocal(const aLocalMs: Int64): TCronLocalMapping;
  end;

constructor TStageProbingRuleSource.Create(const aOffsetMinutes: Integer; const aPeriodMs: Int64;
  const aOnGetRawPeriod: TStageRawPeriodProc);
begin
  inherited Create;
  fOffsetMs := Int64(aOffsetMinutes) * 60000;
  fPeriodMs := aPeriodMs;
  fOnGetRawPeriod := aOnGetRawPeriod;
end;

function TStageProbingRuleSource.GetRawPeriod(const aUtcMs: Int64): TCronZonePeriod;
begin
  if Assigned(fOnGetRawPeriod) then
    fOnGetRawPeriod(aUtcMs);
  Result.StartUtcMs := CronFloorDiv(aUtcMs, fPeriodMs) * fPeriodMs;
  Result.EndUtcMs := Result.StartUtcMs + fPeriodMs;
  Result.OffsetMs := fOffsetMs;
end;

constructor TStageThrowingReleaseZone.Create(const aInner: ICronZoneRules;
  const aShouldThrow: TStageShouldThrowFunc);
begin
  inherited Create;
  fInner := aInner;
  fShouldThrow := aShouldThrow;
end;

function TStageThrowingReleaseZone._Release: Integer;
var
  lThrow: Boolean;
begin
  lThrow := Assigned(fShouldThrow) and fShouldThrow();
  Result := inherited _Release;
  if lThrow then
    raise EStageCleanupFailure.Create('stage interval cleanup boom');
end;

function TStageThrowingReleaseZone.GetName: string;
begin
  Result := fInner.GetName;
end;

function TStageThrowingReleaseZone.GetPeriod(const aUtcMs: Int64): TCronZonePeriod;
begin
  Result := fInner.GetPeriod(aUtcMs);
end;

function TStageThrowingReleaseZone.UtcToLocalMs(const aUtcMs: Int64): Int64;
begin
  Result := fInner.UtcToLocalMs(aUtcMs);
end;

function TStageThrowingReleaseZone.MapLocal(const aLocalMs: Int64): TCronLocalMapping;
begin
  Result := fInner.MapLocal(aLocalMs);
end;

function WaitStageEventLockFree(const aEvent: IMaxCronEvent): Boolean;
var
  lThread: TThread;
  lDone: TEvent;
  lFreeNow: Boolean;
begin
  lFreeNow := False;
  lDone := TEvent.Create(nil, True, False, '');
  try
    lThread := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          lFreeNow := MaxCronEventLockAvailableForTests(aEvent);
        finally
          lDone.SetEvent;
        end;
      end);
    lThread.FreeOnTerminate := False;
    try
      lThread.Start;
      Assert.IsTrue(lDone.WaitFor(5000) = TWaitResult.wrSignaled,
        'Event lock witness thread timed out');
      lThread.WaitFor;
    finally
      lThread.Free;
    end;
  finally
    lDone.Free;
  end;
  Result := lFreeNow;
end;

procedure TTestRestartCatchUp.StageIntervalEligibilityRevalidationAndCleanup;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lWorker, lRevWorker: TThread;
  lDone, lRevDone: TEvent;
  lBaseUtcUs, lUtcUs, lMonoUs, lRevBefore, lRevAfter: Int64;
  lCalls, lRunNowCalls, lScheduledCalls, lProbeHits, lThrowArmed, lModeIndex: Integer;
  lSawLockFree, lRaised, lRefreshPending, lRevTimedOut, lRunNowAdmitted: Boolean;
  lZoneName, lWorkerError, lRevErr: string;
  lMode: TmaxCronOverlapMode;
  lCountsBefore, lCountsAfter: TMaxCronExecutionCountsForTests;
begin
  lBaseUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 6, 1)) + Int64(12) * 3600 * cCronUsPerSecond;
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  try
    // Example 5 (and live-row reservation revalidation + bounded lock-regression failure):
    // host-zone revision change between capture and re-capture must invalidate the staged
    // result while the due row stays live (UTC+0 eligible -> UTC+2 ineligible because
    // 14:00:01 > 12:00:05), without admitting on the stale UTC+0 result, in both
    // TryReserveExecution (omAllowOverlap) and DispatchScheduledCallbacks (omSerialize).
    for lModeIndex := 0 to 1 do
    begin
      if lModeIndex = 0 then
        lMode := omAllowOverlap
      else
        lMode := omSerialize;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lProbeHits := 0;
      lRevBefore := 0;
      lRevAfter := 0;
      lSawLockFree := True;
      lRevTimedOut := False;
      lRevErr := '';
      lRevWorker := nil;
      lRevDone := TEvent.Create(nil, True, False, '');
      lEvent := nil;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('stage-ex5-utc0', TCronFixedZoneSource.Create(0))));
      lCron := TmaxCron.Create(ctPortable);
      try
        lEvent := lCron.AddInterval('stage-ex5-hostrev-' + IntToStr(lModeIndex), 1000,
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end, ivFixedRate);
        lEvent.InvokeMode := imMainThread;
        lEvent.OverlapMode := lMode;
        lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
        lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 5 * cCronUsPerSecond);
        lEvent.Run;
        // Prime fCronHostZone = UTC+0 at T+0s.
        lCron.TickAtUtcUs(lUtcUs);
        Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lZoneName, lRevBefore, lRefreshPending),
          'Expected host zone info before revision change');
        lCountsBefore := GetMaxCronExecutionCountsForTests;
        SetMaxCronAdmissionHook(
          procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
          begin
            if (aTarget = lEvent) and (aPoint = cCronBeforeExecutionForTests) then
            begin
              SetMaxCronAdmissionHook(nil);
              SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
                CreateCronZone('stage-ex5-probe-utc0', TStageProbingRuleSource.Create(0,
                  Int64(3600) * cCronMsPerSecond,
                  procedure(aUtcMs: Int64)
                  begin
                    if TInterlocked.Increment(lProbeHits) = 1 then
                    begin
                      if not WaitStageEventLockFree(lEvent) then
                        lSawLockFree := False;
                      // Switch system zone to UTC+2 and bump HostZoneRevision via a worker tick at T+0s.
                      // Keep lRevWorker ownership outside TickAtUtcUs so a lock regression unwinds and
                      // releases fLock before joining the worker instead of deadlocking.
                      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
                        CreateCronZone('stage-ex5-utc2', TCronFixedZoneSource.Create(Int64(120) * 60000))));
                      lRevWorker := TThread.CreateAnonymousThread(
                        procedure
                        begin
                          try
                            try
                              lCron.TickAtUtcUs(lBaseUtcUs);
                            except
                              on E: Exception do
                                lRevErr := E.ClassName + ': ' + E.Message;
                            end;
                          finally
                            lRevDone.SetEvent;
                          end;
                        end);
                      lRevWorker.FreeOnTerminate := False;
                      lRevWorker.Start;
                      if lRevDone.WaitFor(5000) <> TWaitResult.wrSignaled then
                      begin
                        lRevTimedOut := True;
                        raise EStageLockHeldTimeout.Create(
                          'Host zone refresh worker timed out during interval eligibility staging');
                      end;
                    end;
                  end))));
            end;
          end);
        try
          Inc(lUtcUs, cCronUsPerSecond);
          Inc(lMonoUs, cCronUsPerSecond);
          try
            lCron.TickAtUtcUs(lUtcUs);
          except
            on EStageLockHeldTimeout do
              lRevTimedOut := True;
          end;
        finally
          SetMaxCronAdmissionHook(nil);
          if lRevWorker <> nil then
          begin
            lRevDone.WaitFor(5000);
            lRevWorker.WaitFor;
            lRevWorker.Free;
            lRevWorker := nil;
          end;
        end;
        Assert.IsFalse(lRevTimedOut,
          'Host zone refresh worker timed out during staging (evaluation held fLock; case ' + IntToStr(lModeIndex) + ')');
        Assert.IsTrue(lSawLockFree,
          'StageIntervalEligibilityLocked evaluated host zone while holding fLock (case ' + IntToStr(lModeIndex) + ')');
        Assert.AreEqual('', lRevErr, 'Host zone refresh worker raised: ' + lRevErr);
        lCountsAfter := GetMaxCronExecutionCountsForTests;
        Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lZoneName, lRevAfter, lRefreshPending),
          'Expected host zone info after revision change');
        Assert.IsTrue(lRevAfter > lRevBefore, 'HostZoneRevision must have incremented during unlocked staging');
        Assert.IsTrue(lProbeHits >= 1, 'Expected first staging pass under UTC+0 before re-evaluating under UTC+2');
        Assert.AreEqual(lCountsBefore.Admitted, lCountsAfter.Admitted,
          'Host-zone revision change must not admit on stale UTC+0 staged result (case ' + IntToStr(lModeIndex) + ')');
        Assert.AreEqual(0, lCalls,
          'Host-zone revision change must prevent reusing stale UTC+0 eligible result (case ' + IntToStr(lModeIndex) + ')');
        Assert.IsTrue(WaitStageEventLockFree(lEvent), 'Event lock must be free after host-zone revalidation');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown after host-zone revision test');
      finally
        lEvent := nil;
        lCron.Free;
        lRevDone.Free;
      end;
    end;

    // Live-row serialized dispatch revalidation: occupy the omSkipIfRunning slot via RunNow
    // during DispatchScheduledCallbacks' unlocked staging while the scheduled due row stays live.
    // DispatchScheduledCallbacks must re-run its locked checks after StageIntervalEligibilityLocked
    // returns False and reject the original scheduled due instead of admitting on stale lSlotFree.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lRunNowCalls := 0;
    lScheduledCalls := 0;
    lProbeHits := 0;
    lSawLockFree := True;
    lRunNowAdmitted := False;
    lWorkerError := '';
    lEvent := nil;
    lDone := TEvent.Create(nil, True, False, '');
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('stage-skip-init', TCronFixedZoneSource.Create(0))));
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('stage-skip-live', 1000,
        procedure(aSender: IMaxCronEvent)
        var
          lRun: TMaxCronRunInfo;
        begin
          if TryGetCurrentCronRun(lRun) and (lRun.Kind = TmaxCronRunKind.rkRunNow) then
            TInterlocked.Increment(lRunNowCalls)
          else
            TInterlocked.Increment(lScheduledCalls);
        end, ivFixedRate);
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omSkipIfRunning;
      lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 5 * cCronUsPerSecond);
      lEvent.Run;
      lCountsBefore := GetMaxCronExecutionCountsForTests;
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aTarget = lEvent) and (aPoint = cCronBeforeExecutionForTests) then
          begin
            // Clear admission hook immediately so DispatchScheduledCallbacks takes no extra
            // hook-staging loop iteration before admission.
            SetMaxCronAdmissionHook(nil);
            SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
              CreateCronZone('stage-skip-probe', TStageProbingRuleSource.Create(0,
                Int64(3600) * cCronMsPerSecond,
                procedure(aUtcMs: Int64)
                begin
                  if TInterlocked.Increment(lProbeHits) = 1 then
                  begin
                    if not WaitStageEventLockFree(lEvent) then
                      lSawLockFree := False;
                    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
                      CreateCronZone('stage-skip-plain', TCronFixedZoneSource.Create(0))));
                    // Occupy the omSkipIfRunning slot from this worker thread (cesQueued on imMainThread)
                    // while leaving the scheduled interval due row unsettled and live.
                    lRunNowAdmitted := lEvent.RunNow;
                  end;
                end))));
          end;
        end);
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            try
              lCron.TickAtUtcUs(lUtcUs);
            except
              on E: Exception do
                lWorkerError := E.ClassName + ': ' + E.Message;
            end;
          finally
            lDone.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      try
        SetMaxCronWallClockHook(function: Int64 begin Result := lUtcUs; end);
        try
          lWorker.Start;
          Assert.IsTrue(lDone.WaitFor(5000) = TWaitResult.wrSignaled, 'Live-row skip worker tick timed out');
          lWorker.WaitFor;
        finally
          SetMaxCronAdmissionHook(nil);
          SetMaxCronWallClockHook(nil);
          lWorker.Free;
        end;
        Assert.AreEqual('', lWorkerError, 'Live-row skip worker tick raised: ' + lWorkerError);
        lCountsAfter := GetMaxCronExecutionCountsForTests;
        while CheckSynchronize(0) do
        begin
          // Drain queued RunNow (and any erroneously admitted scheduled execution).
        end;
      finally
        lDone.Free;
      end;
      Assert.IsTrue(lProbeHits >= 1, 'Expected unlocked zone evaluation during omSkipIfRunning staging');
      Assert.IsTrue(lSawLockFree, 'StageIntervalEligibilityLocked evaluated zone while holding fLock (omSkipIfRunning)');
      Assert.IsTrue(lRunNowAdmitted, 'RunNow must occupy omSkipIfRunning slot during unlocked staging');
      Assert.AreEqual(lCountsBefore.Admitted + 1, lCountsAfter.Admitted,
        'Only RunNow may be admitted; original scheduled due must be rejected when omSkipIfRunning slot is occupied during staging');
      Assert.AreEqual(1, lRunNowCalls, 'Queued RunNow callback must execute');
      Assert.AreEqual(0, lScheduledCalls,
        'Original scheduled due must not execute after omSkipIfRunning slot was occupied during staging');
      Assert.IsTrue(WaitStageEventLockFree(lEvent), 'Event lock must be free after omSkipIfRunning revalidation');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown after live-row omSkipIfRunning test');
    finally
      lEvent := nil;
      lCron.Free;
    end;

    // Example 1 (reservation & dispatch): edit ValidTo while StageIntervalEligibilityLocked
    // has released fLock in TryReserveExecution (omAllowOverlap) and DispatchScheduledCallbacks (omSerialize).
    for lModeIndex := 0 to 1 do
    begin
      if lModeIndex = 0 then
        lMode := omAllowOverlap
      else
        lMode := omSerialize;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lProbeHits := 0;
      lSawLockFree := True;
      lEvent := nil;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('stage-ex1-init', TCronFixedZoneSource.Create(0))));
      lCron := TmaxCron.Create(ctPortable);
      try
        lEvent := lCron.AddInterval('stage-ex1-' + IntToStr(lModeIndex), 1000,
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end, ivFixedRate);
        lEvent.InvokeMode := imMainThread;
        lEvent.OverlapMode := lMode;
        lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
        lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 5 * cCronUsPerSecond);
        lEvent.Run;
        SetMaxCronAdmissionHook(
          procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
          begin
            if (aTarget = lEvent) and (aPoint = cCronBeforeExecutionForTests) then
              SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
                CreateCronZone('stage-ex1-probe', TStageProbingRuleSource.Create(0,
                  Int64(3600) * cCronMsPerSecond,
                  procedure(aUtcMs: Int64)
                  begin
                    if TInterlocked.Increment(lProbeHits) = 1 then
                    begin
                      if not WaitStageEventLockFree(lEvent) then
                        lSawLockFree := False;
                      // Tighten ValidTo before slot T+1s while stage has released fLock.
                      lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs);
                    end;
                  end))));
          end);
        try
          Inc(lUtcUs, cCronUsPerSecond);
          Inc(lMonoUs, cCronUsPerSecond);
          lCron.TickAtUtcUs(lUtcUs);
        finally
          SetMaxCronAdmissionHook(nil);
        end;
        Assert.IsTrue(lProbeHits >= 1, 'Expected unlocked zone evaluation during staging');
        Assert.IsTrue(lSawLockFree, 'StageIntervalEligibilityLocked evaluated zone while holding fLock');
        Assert.AreEqual(0, lCalls, 'Tightened ValidTo during unlocked staging must suppress execution');
        Assert.IsTrue(WaitStageEventLockFree(lEvent), 'Event lock must be free after suppressed staging');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown after validity edit test');
      finally
        lEvent := nil;
        lCron.Free;
      end;
    end;

    // Example 1 (callback start: CommitLocalStart): queue an interval execution on a worker
    // thread, then edit ValidTo while CommitLocalStart's StageIntervalEligibilityLocked has released fLock.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lProbeHits := 0;
    lSawLockFree := True;
    lWorkerError := '';
    lEvent := nil;
    lDone := TEvent.Create(nil, True, False, '');
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('stage-ex1-commit-init', TCronFixedZoneSource.Create(0))));
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('stage-ex1-commit', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end, ivFixedRate);
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 5 * cCronUsPerSecond);
      lEvent.Run;
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            try
              lCron.TickAtUtcUs(lUtcUs);
            except
              on E: Exception do
                lWorkerError := E.ClassName + ': ' + E.Message;
            end;
          finally
            lDone.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      try
        lWorker.Start;
        Assert.IsTrue(lDone.WaitFor(5000) = TWaitResult.wrSignaled, 'Worker tick timed out');
        Assert.AreEqual('', lWorkerError, 'Worker tick raised: ' + lWorkerError);
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('stage-ex1-commit-probe', TStageProbingRuleSource.Create(0,
            Int64(3600) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              if TInterlocked.Increment(lProbeHits) = 1 then
              begin
                if not WaitStageEventLockFree(lEvent) then
                  lSawLockFree := False;
                lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs);
              end;
            end))));
        while CheckSynchronize(0) do
        begin
          // Drain queued CommitLocalStart.
        end;
        lWorker.WaitFor;
      finally
        lWorker.Free;
      end;
      Assert.IsTrue(lProbeHits >= 1, 'Expected unlocked zone evaluation in CommitLocalStart');
      Assert.IsTrue(lSawLockFree, 'CommitLocalStart evaluated zone while holding fLock');
      Assert.AreEqual(0, lCalls, 'Tightened ValidTo during CommitLocalStart must suppress callback');
      Assert.IsTrue(WaitStageEventLockFree(lEvent), 'Event lock must be free after CommitLocalStart suppression');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown after CommitLocalStart test');
    finally
      lEvent := nil;
      lCron.Free;
      lDone.Free;
    end;

    // Example 2: unbounded interval skips zone evaluation during dispatch and callback start.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lProbeHits := 0;
    lEvent := nil;
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('stage-ex2-init', TCronFixedZoneSource.Create(0))));
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('stage-ex2-unbounded', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end, ivFixedRate);
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aTarget = lEvent) and (aPoint = cCronBeforeExecutionForTests) then
            SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
              CreateCronZone('stage-ex2-probe', TStageProbingRuleSource.Create(0,
                Int64(3600) * cCronMsPerSecond,
                procedure(aUtcMs: Int64)
                begin
                  TInterlocked.Increment(lProbeHits);
                end))));
        end);
      try
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
      finally
        SetMaxCronAdmissionHook(nil);
      end;
      Assert.AreEqual(1, lCalls, 'Unbounded interval should execute normally');
      Assert.AreEqual(0, lProbeHits, 'Unbounded interval must not evaluate zone rules');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown after unbounded interval test');
    finally
      lEvent := nil;
      lCron.Free;
    end;

    // Example 4: zone cleanup (_Release) raising during unlocked evaluation in reservation,
    // dispatch, and CommitLocalStart propagates with fLock balanced and never releases under fLock.
    for lModeIndex := 0 to 2 do
    begin
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lThrowArmed := 0;
      lSawLockFree := True;
      lRaised := False;
      lEvent := nil;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('stage-ex4-init', TCronFixedZoneSource.Create(0))));
      lCron := TmaxCron.Create(ctPortable);
      try
        lEvent := lCron.AddInterval('stage-ex4-' + IntToStr(lModeIndex), 1000,
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end, ivFixedRate);
        lEvent.InvokeMode := imMainThread;
        if lModeIndex = 0 then
          lEvent.OverlapMode := omAllowOverlap
        else
          lEvent.OverlapMode := omSerialize;
        lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
        lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 5 * cCronUsPerSecond);
        lEvent.Run;
        SetMaxCronAdmissionHook(
          procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
          var
            lArmPoint: Integer;
          begin
            if lModeIndex = 2 then
              lArmPoint := cCronCheckGateForTests
            else
              lArmPoint := cCronBeforeExecutionForTests;
            if (aTarget = lEvent) and (aPoint = lArmPoint) then
            begin
              SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
                TStageThrowingReleaseZone.Create(
                  CreateCronZone('stage-ex4-throw', TCronFixedZoneSource.Create(0)),
                  function: Boolean
                  begin
                    Result := TInterlocked.CompareExchange(lThrowArmed, 0, 1) = 1;
                    if Result and not WaitStageEventLockFree(lEvent) then
                      lSawLockFree := False;
                  end)));
              TInterlocked.Exchange(lThrowArmed, 1);
            end;
          end);
        try
          Inc(lUtcUs, cCronUsPerSecond);
          Inc(lMonoUs, cCronUsPerSecond);
          try
            lCron.TickAtUtcUs(lUtcUs);
          except
            on E: EStageCleanupFailure do
              lRaised := E.Message = 'stage interval cleanup boom';
          end;
        finally
          TInterlocked.Exchange(lThrowArmed, 0);
          SetMaxCronAdmissionHook(nil);
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('stage-ex4-recover', TCronFixedZoneSource.Create(0))));
        end;
        Assert.IsTrue(lRaised, 'Expected throwing zone cleanup to propagate (case ' + IntToStr(lModeIndex) + ')');
        Assert.IsTrue(lSawLockFree, 'Zone _Release ran while holding fLock (case ' + IntToStr(lModeIndex) + ')');
        Assert.AreEqual(0, lCalls, 'Callback must not run when zone cleanup raises (case ' + IntToStr(lModeIndex) + ')');
        Assert.IsTrue(WaitStageEventLockFree(lEvent), 'Event lock must be balanced after cleanup exception');
        // Next slot must succeed cleanly, proving no wedged lock or stale stage state.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, lCalls, 'Subsequent slot should execute cleanly after zone cleanup exception');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown after cleanup exception test');
      finally
        lEvent := nil;
        lCron.Free;
      end;
    end;
  finally
    SetMaxCronAdmissionHook(nil);
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

procedure AssertOccurrenceLedgerValid(const aEvent: IMaxCronEvent; const aStep: string);
var
  lMsg: string;
begin
  Assert.IsTrue(CheckMaxCronOccurrenceLedgerForTests(aEvent, lMsg),
    'Ledger invariant failed at ' + aStep + ': ' + lMsg);
end;

procedure TTestRestartCatchUp.OccurrenceLedgerInvariantsAcrossTransitions;
var
  lCron, lCron2: TmaxCron;
  lEvent, lEvent2: IMaxCronEvent;
  lStore, lStore2: TRestartStore;
  lStoreRef, lStore2Ref: IMaxCronScheduleStore;
  lSaved: TArray<TMaxCronPersistedEvent>;
  lRow, lBadRow: TMaxCronPersistedEvent;
  lBaseUtcUs, lUtcUs, lMonoUs: Int64;
  lSeq1, lSeq2, lSeq3, lCbChargesAtStart, lCbChargesAfterRunNow: UInt64;
  lCalls, lCbChecks, lSawSelectHook, lSawDispatchHook: Integer;
  lRaised, lFailDispatch, lWorkerTimedOut, lCbRunNowAdmitted, lCbAfterRunNowValid: Boolean;
  lWorker: TThread;
  lDone: TEvent;
  lWorkerErr, lCbErr, lDeadLetterErr: string;
  lBinder: TmaxCronRestoreBinder;
begin
  lBaseUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 7, 1)) + Int64(12) * 3600 * cCronUsPerSecond;
  lUtcUs := lBaseUtcUs;
  lMonoUs := 20000000;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  try
    // Scenario 1: Empty ledger boundary, T1 ((new) -> Selected), T3 ((new) -> Dropped marker),
    // T9 (Selected -> Dropped via SettleTicket preserving ThroughAtSettle), T11 (prefix drain
    // including a later marker), and T12 (ResetSettleLedgerLocked).
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('ledger-t1-t3-t11-t12', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
        end, ivFixedDelay);
      AssertOccurrenceLedgerValid(lEvent, 'boundary-empty');

      MarkMaxCronSettledForTests(lEvent, lBaseUtcUs);
      AssertOccurrenceLedgerValid(lEvent, 'T3-empty-marker');
      Assert.AreEqual(Int64(lBaseUtcUs), GetMaxCronCompletedThroughForTests(lEvent),
        'T3 on empty ledger advances CompletedThrough');

      // Step 1a: T9 via SettleTicket on unstarted ThroughAtSettle row updates ThroughUs to UtcNowUs.
      lSeq1 := OpenMaxCronSettleTicketForTests(lEvent, lBaseUtcUs + cCronUsPerSecond, True);
      AssertOccurrenceLedgerValid(lEvent, 'T1-open-selected-through-at-settle');

      lUtcUs := lBaseUtcUs + 5 * cCronUsPerSecond;
      lMonoUs := 25000000;
      SettleMaxCronTicketForTests(lEvent, lSeq1);
      AssertOccurrenceLedgerValid(lEvent, 'T9-settle-through-at-settle');
      Assert.AreEqual(Int64(lBaseUtcUs + 5 * cCronUsPerSecond), GetMaxCronCompletedThroughForTests(lEvent),
        'T9 via SettleTicket on unstarted ThroughAtSettle row must update ThroughUs');

      // Step 1b: T3 marker with timestamp later than the unsettled head waits behind it,
      // then drains on T11 to advance CompletedThrough past the head's ThroughUs.
      lSeq2 := OpenMaxCronSettleTicketForTests(lEvent, lBaseUtcUs + 6 * cCronUsPerSecond, False);
      Assert.IsTrue(lSeq2 > lSeq1, 'Expected monotonic sequence');
      AssertOccurrenceLedgerValid(lEvent, 'T1-open-before-later-marker');

      MarkMaxCronSettledForTests(lEvent, lBaseUtcUs + 7 * cCronUsPerSecond);
      AssertOccurrenceLedgerValid(lEvent, 'T3-nonempty-later-marker');
      Assert.AreEqual(Int64(lBaseUtcUs + 5 * cCronUsPerSecond), GetMaxCronCompletedThroughForTests(lEvent),
        'Non-empty marker behind unsettled head must not advance CompletedThrough before drain');

      SettleMaxCronTicketForTests(lEvent, lSeq2);
      AssertOccurrenceLedgerValid(lEvent, 'T9-and-T11-drain-later-marker');
      Assert.AreEqual(Int64(lBaseUtcUs + 7 * cCronUsPerSecond), GetMaxCronCompletedThroughForTests(lEvent),
        'T11 must drain a later marker behind the settled head to advance CompletedThrough');

      // Step 1c: T12 ResetSettleLedgerLocked clears non-empty ledger and advances checkpoint.
      lSeq3 := OpenMaxCronSettleTicketForTests(lEvent, lBaseUtcUs + 8 * cCronUsPerSecond, False);
      Assert.IsTrue(lSeq3 > lSeq2, 'Expected monotonic sequence before reset');
      MarkMaxCronSettledForTests(lEvent, lBaseUtcUs + 8 * cCronUsPerSecond + 500 * cCronUsPerMs);
      AssertOccurrenceLedgerValid(lEvent, 'before-T12-reset');

      ResetMaxCronLedgerForTests(lEvent, lBaseUtcUs + 9 * cCronUsPerSecond);
      AssertOccurrenceLedgerValid(lEvent, 'T12-after-reset');
      Assert.AreEqual(Int64(lBaseUtcUs + 9 * cCronUsPerSecond), GetMaxCronCompletedThroughForTests(lEvent),
        'T12 ResetSettleLedgerLocked sets CompletedThrough');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown scenario 1');
    finally
      lEvent := nil;
      lCron.Free;
    end;

    // Scenario 2a: T1 -> T5 (Selected -> Reserved) -> T6 (Reserved -> Started, keeping credit)
    // -> T10 (Started -> Done) -> T11 (drain), plus manual RunNow credit untouched.
    // All callback observations are recorded in locals and asserted outside the callback.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 20000000;
    lCalls := 0;
    lCbChecks := 0;
    lSawSelectHook := 0;
    lSawDispatchHook := 0;
    lCbChargesAtStart := 0;
    lCbChargesAfterRunNow := 0;
    lCbRunNowAdmitted := False;
    lCbAfterRunNowValid := False;
    lCbErr := '';
    lDeadLetterErr := '';
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('ledger-t5-t6-t10', 1000,
        procedure(aSender: IMaxCronEvent)
        var
          lNum: Integer;
          lMsg: string;
        begin
          lNum := TInterlocked.Increment(lCalls);
          if CheckMaxCronOccurrenceLedgerForTests(aSender, lMsg) then
            TInterlocked.Increment(lCbChecks)
          else if lCbErr = '' then
            lCbErr := 'T6-callback-' + IntToStr(lNum) + ': ' + lMsg;
          if lNum = 1 then
          begin
            lCbChargesAtStart := GetMaxCronExecutionChargesForTests(aSender);
            lCbRunNowAdmitted := aSender.RunNow;
            lCbChargesAfterRunNow := GetMaxCronExecutionChargesForTests(aSender);
            lCbAfterRunNowValid := CheckMaxCronOccurrenceLedgerForTests(aSender, lMsg);
            if (not lCbAfterRunNowValid) and (lCbErr = '') then
              lCbErr := 'T6-after-manual-runnow: ' + lMsg;
          end;
        end, ivFixedRate);
      lEvent.OnDeadLetterProc :=
        procedure(aSender: IMaxCronEvent; const aError: string; const aAttemptCount: Integer)
        begin
          if lDeadLetterErr = '' then
            lDeadLetterErr := aError;
        end;
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      AssertOccurrenceLedgerValid(lEvent, 'T5-initial');

      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aTarget = lEvent) and (aPoint = cCronAfterIntervalSelectForTests) then
          begin
            TInterlocked.Increment(lSawSelectHook);
            AssertOccurrenceLedgerValid(aTarget, 'T1-after-select-hook');
            Assert.AreEqual(Int64(0), Int64(GetMaxCronExecutionChargesForTests(aTarget)),
              'T1 Selected row holds no credit yet');
          end;
        end);
      SetMaxCronBeforeDispatchHook(
        procedure(const aMode: TmaxCronInvokeMode)
        begin
          if (aMode = imMainThread) and (TInterlocked.Increment(lSawDispatchHook) = 1) then
          begin
            AssertOccurrenceLedgerValid(lEvent, 'T5-before-dispatch-reserved');
            Assert.AreEqual(Int64(1), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
              'T5 Selected -> Reserved charges one credit');
          end;
        end);
      try
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        while CheckSynchronize(0) do ;
      finally
        SetMaxCronAdmissionHook(nil);
        SetMaxCronBeforeDispatchHook(nil);
      end;
      Assert.AreEqual('', lDeadLetterErr, 'Callback raised unexpectedly: ' + lDeadLetterErr);
      Assert.AreEqual('', lCbErr, 'Callback ledger observation failed: ' + lCbErr);
      Assert.AreEqual(2, lCbChecks, 'Expected ledger check in both scheduled and manual callbacks');
      Assert.AreEqual(Int64(1), Int64(lCbChargesAtStart),
        'T6 Reserved -> Started must keep the reserved credit');
      Assert.IsTrue(lCbRunNowAdmitted, 'Manual RunNow inside callback should admit');
      Assert.AreEqual(Int64(2), Int64(lCbChargesAfterRunNow),
        'Manual RunNow credit must be tracked independently');
      Assert.IsTrue(lCbAfterRunNowValid, 'Ledger must remain valid after manual RunNow');
      AssertOccurrenceLedgerValid(lEvent, 'T10-T11-after-tick');
      Assert.AreEqual(1, lSawSelectHook, 'Expected T1 selection hook');
      Assert.IsTrue(lSawDispatchHook >= 1, 'Expected T5 reserved dispatch hook');
      Assert.AreEqual(2, lCalls, 'Expected scheduled + manual RunNow executions');
      Assert.AreEqual(Int64(2), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
        'Scheduled + manual RunNow credits both accounted');
      Assert.AreEqual(Int64(2), Int64(lEvent.NumOfExecutionsPerformed),
        'Expected 2 completed executions');
      Assert.AreEqual(Int64(lBaseUtcUs + cCronUsPerSecond), GetMaxCronCompletedThroughForTests(lEvent),
        'T10 Started -> Done and T11 drain must advance CompletedThrough');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown scenario 2a');
    finally
      lEvent := nil;
      lCron.Free;
    end;

    // Scenario 2b: Out-of-order T10 completion leaves a Done row behind an unsettled head,
    // then settling the head drains both rows and a later marker to advance CompletedThrough.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 20000000;
    lCalls := 0;
    lCbChecks := 0;
    lCbErr := '';
    lDeadLetterErr := '';
    lWorkerErr := '';
    lWorkerTimedOut := False;
    lDone := TEvent.Create(nil, True, False, '');
    lWorker := nil;
    lStore2 := TRestartStore.Create;
    lStore2Ref := lStore2;
    lCron := TmaxCron.Create(ctPortable);
    try
      lCron.ScheduleStore := lStore2Ref;
      lEvent := lCron.AddInterval('ledger-t10-done-behind-head', 1000,
        procedure(aSender: IMaxCronEvent)
        var
          lNum: Integer;
          lMsg: string;
        begin
          lNum := TInterlocked.Increment(lCalls);
          if CheckMaxCronOccurrenceLedgerForTests(aSender, lMsg) then
            TInterlocked.Increment(lCbChecks)
          else if lCbErr = '' then
            lCbErr := 'S2b-callback-' + IntToStr(lNum) + ': ' + lMsg;
        end, ivFixedRate);
      lEvent.OnDeadLetterProc :=
        procedure(aSender: IMaxCronEvent; const aError: string; const aAttemptCount: Integer)
        begin
          if lDeadLetterErr = '' then
            lDeadLetterErr := aError;
        end;
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omAllowOverlap;
      lEvent.Run;
      MarkMaxCronSettledForTests(lEvent, lBaseUtcUs);
      AssertOccurrenceLedgerValid(lEvent, 'S2b-initial');

      // Worker tick at T+1s queues Row 0 (Reserved, unsettled head) without pumping main thread.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            try
              lCron.TickAtUtcUs(lUtcUs);
            except
              on E: Exception do
                lWorkerErr := E.ClassName + ': ' + E.Message;
            end;
          finally
            lDone.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      lWorker.Start;
      lWorkerTimedOut := lDone.WaitFor(10000) <> TWaitResult.wrSignaled;
      Assert.IsFalse(lWorkerTimedOut, 'S2b worker tick timed out');
      Assert.AreEqual('', lWorkerErr, 'S2b worker tick failed: ' + lWorkerErr);
      AssertOccurrenceLedgerValid(lEvent, 'S2b-row0-reserved-head');

      // Main-thread tick at T+2s runs Row 1 inline to completion (T10 -> Done) behind unsettled Row 0.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual('', lDeadLetterErr, 'S2b Row 1 callback raised unexpectedly: ' + lDeadLetterErr);
      Assert.AreEqual('', lCbErr, 'S2b Row 1 callback ledger check failed: ' + lCbErr);
      Assert.AreEqual(1, lCalls, 'Expected Row 1 inline completion behind unsettled Row 0');
      Assert.AreEqual(1, lCbChecks, 'Expected Row 1 callback ledger check');
      AssertOccurrenceLedgerValid(lEvent, 'S2b-row1-done-behind-unsettled-head');
      Assert.AreEqual(Int64(lBaseUtcUs), GetMaxCronCompletedThroughForTests(lEvent),
        'Completed Row 1 behind unsettled Row 0 must remain undrained');
      Assert.AreEqual(1, lCron.SaveScheduleState, 'Save with Done Row 1 behind unsettled Row 0');
      Assert.IsTrue(lStore2Ref.TryLoad(lSaved) and (Length(lSaved) = 1), 'Expected 1 saved row in S2b');
      Assert.AreEqual(Int64(0), Int64(lSaved[0].NumOfExecutionsPerformed),
        'Done Row 1 behind unsettled Row 0 must remain uncheckpointed in the ring');

      // Append a later marker (T+4s > T+2s > T+1s) behind Row 0 and Row 1.
      MarkMaxCronSettledForTests(lEvent, lBaseUtcUs + 4 * cCronUsPerSecond);
      AssertOccurrenceLedgerValid(lEvent, 'S2b-later-marker-behind-head');
      Assert.AreEqual(Int64(lBaseUtcUs), GetMaxCronCompletedThroughForTests(lEvent),
        'Later marker behind unsettled Row 0 must not advance CompletedThrough before drain');

      // Pump main thread so Row 0 starts and settles; Row 0, Done Row 1, and T+4s marker must all drain.
      while CheckSynchronize(0) do ;
      lWorker.WaitFor;
      FreeAndNil(lWorker);
      Assert.AreEqual('', lDeadLetterErr, 'S2b Row 0 callback raised unexpectedly: ' + lDeadLetterErr);
      Assert.AreEqual('', lCbErr, 'S2b Row 0 callback ledger check failed: ' + lCbErr);
      Assert.AreEqual(2, lCalls, 'Expected both Row 1 and Row 0 callbacks to complete');
      Assert.AreEqual(2, lCbChecks, 'Expected ledger checks in both S2b callbacks');
      AssertOccurrenceLedgerValid(lEvent, 'S2b-T11-both-rows-and-marker-drained');
      Assert.AreEqual(Int64(lBaseUtcUs + 4 * cCronUsPerSecond), GetMaxCronCompletedThroughForTests(lEvent),
        'Settling Row 0 must drain Done Row 1 and the later T+4s marker to advance CompletedThrough');
      Assert.AreEqual(1, lCron.SaveScheduleState, 'Save after S2b drain');
      Assert.IsTrue(lStore2Ref.TryLoad(lSaved) and (Length(lSaved) = 1), 'Expected 1 saved row after S2b drain');
      Assert.AreEqual(Int64(2), Int64(lSaved[0].NumOfExecutionsPerformed),
        'Draining Row 0 and Done Row 1 must checkpoint both executions');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown scenario 2b');
    finally
      if not lWorkerTimedOut then
      begin
        if lWorker <> nil then
        begin
          while CheckSynchronize(0) do ;
          lWorker.WaitFor;
          lWorker.Free;
        end;
        lDone.Free;
        lEvent := nil;
        lCron.Free;
      end else
        lEvent := nil;
    end;

    // Scenario 3: T5 (worker queues Reserved) -> T9 (Reserved -> Dropped via RevokeTicketLocked
    // refunds credit and does NOT overwrite ThroughUs on ThroughAtSettle row).
    lUtcUs := lBaseUtcUs;
    lMonoUs := 20000000;
    lCalls := 0;
    lWorkerErr := '';
    lWorkerTimedOut := False;
    lDone := TEvent.Create(nil, True, False, '');
    lWorker := nil;
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('ledger-t9-revoke-reserved', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end, ivFixedDelay);
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      AssertOccurrenceLedgerValid(lEvent, 'S3-initial');

      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            try
              lCron.TickAtUtcUs(lUtcUs);
            except
              on E: Exception do
                lWorkerErr := E.ClassName + ': ' + E.Message;
            end;
          finally
            lDone.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      lWorker.Start;
      lWorkerTimedOut := lDone.WaitFor(10000) <> TWaitResult.wrSignaled;
      Assert.IsFalse(lWorkerTimedOut, 'Worker tick timed out');
      Assert.AreEqual('', lWorkerErr, 'Worker tick failed: ' + lWorkerErr);
      AssertOccurrenceLedgerValid(lEvent, 'S3-T5-reserved-queued');
      Assert.AreEqual(Int64(1), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
        'Queued reserved occurrence holds 1 credit');

      Inc(lUtcUs, 5 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * cCronUsPerSecond);
      lEvent.Enabled := False;
      AssertOccurrenceLedgerValid(lEvent, 'S3-T9-reserved-revoked');
      Assert.AreEqual(Int64(0), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
        'T9 Reserved -> Dropped must refund the credit');
      Assert.AreEqual(Int64(lBaseUtcUs + cCronUsPerSecond), GetMaxCronCompletedThroughForTests(lEvent),
        'RevokeTicketLocked(aSettle=True) must not overwrite ThroughUs with UtcNowUs');

      while CheckSynchronize(0) do ;
      lWorker.WaitFor;
      AssertOccurrenceLedgerValid(lEvent, 'S3-after-pump');
      Assert.AreEqual(0, lCalls, 'Revoked queued occurrence must not execute');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown scenario 3');
    finally
      if not lWorkerTimedOut then
      begin
        if lWorker <> nil then
        begin
          while CheckSynchronize(0) do ;
          lWorker.WaitFor;
          lWorker.Free;
        end;
        lDone.Free;
        lEvent := nil;
        lCron.Free;
      end else
        lEvent := nil;
    end;

    // Scenario 4: T2 (restore detached directly as Pending) -> T4 (Pending -> Selected)
    // -> T5 (Selected -> Reserved) -> T7 (Reserved -> Selected refund) + T8 (Selected -> Pending)
    // -> replay T4/T5/T6/T10/T11 -> T9 (Pending -> Dropped verified by empty saved journal).
    lUtcUs := lBaseUtcUs;
    lMonoUs := 20000000;
    lCalls := 0;
    lCbChecks := 0;
    lCbErr := '';
    lDeadLetterErr := '';
    lFailDispatch := True;
    lStore := TRestartStore.Create;
    lStoreRef := lStore;
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'ledger-detached';
    lRow.Enabled := True;
    lRow.EventPlan := '@every 1000ms';
    lRow.InvokeMode := imMainThread;
    lRow.OverlapMode := omSerialize;
    lRow.MisfirePolicy := mpCatchUpAll;
    lRow.TimeZoneId := 'UTC';
    lRow.CompletedThrough := CronInstantUsToDateTime(lBaseUtcUs);
    lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    SetLength(lRow.DetachedIntervalDueUtcMs, 2);
    lRow.DetachedIntervalDueUtcMs[0] := (lBaseUtcUs + cCronUsPerSecond) div cCronUsPerMs;
    lRow.DetachedIntervalDueUtcMs[1] := (lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs;
    lStore.Save([lRow]);

    lCron := TmaxCron.Create(ctPortable);
    try
      lCron.ScheduleStore := lStoreRef;
      lBinder :=
        procedure(const aTarget: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          aTarget.InvokeMode := imMainThread;
          aTarget.OnDeadLetterProc :=
            procedure(aSender: IMaxCronEvent; const aError: string; const aAttemptCount: Integer)
            begin
              if lDeadLetterErr = '' then
                lDeadLetterErr := aError;
            end;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lMsg: string;
            begin
              if CheckMaxCronOccurrenceLedgerForTests(aSender, lMsg) then
                TInterlocked.Increment(lCbChecks)
              else if lCbErr = '' then
                lCbErr := 'S4-detached-callback: ' + lMsg;
              TInterlocked.Increment(lCalls);
            end;
        end;
      Assert.AreEqual(1, lCron.RestoreScheduleState(True, lBinder), 'Expected 1 restored event');
      lEvent := lCron.Snapshot[0];
      AssertOccurrenceLedgerValid(lEvent, 'S4-T2-restored-pending');
      Assert.AreEqual(Int64(0), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
        'T2 Pending detached rows hold no fNumOfDue credit');

      lRaised := False;
      SetMaxCronBeforeDispatchHook(
        procedure(const aMode: TmaxCronInvokeMode)
        begin
          if lFailDispatch and (aMode = imMainThread) then
          begin
            lFailDispatch := False;
            AssertOccurrenceLedgerValid(lEvent, 'S4-T4-T5-before-requeue');
            Assert.AreEqual(Int64(1), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
              'Reserved detached row holds 1 credit before dispatch failure');
            raise Exception.Create('simulated detached dispatch failure');
          end;
        end);
      try
        try
          lCron.TickAtUtcUs(lUtcUs);
        except
          on E: Exception do
            lRaised := E.Message = 'simulated detached dispatch failure';
        end;
      finally
        SetMaxCronBeforeDispatchHook(nil);
      end;
      Assert.IsTrue(lRaised, 'Expected simulated detached dispatch failure');
      AssertOccurrenceLedgerValid(lEvent, 'S4-T7-T8-after-requeue');
      Assert.AreEqual(Int64(0), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
        'T7 Reserved -> Selected must refund credit during detached requeue');
      Assert.AreEqual(0, lCalls, 'Failed detached start must not invoke callback');

      Inc(lUtcUs, 100 * cCronUsPerMs);
      Inc(lMonoUs, 100 * cCronUsPerMs);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual('', lDeadLetterErr, 'Detached callback raised unexpectedly: ' + lDeadLetterErr);
      Assert.AreEqual('', lCbErr, 'Detached callback ledger check failed: ' + lCbErr);
      Assert.AreEqual(2, lCbChecks, 'Expected ledger checks in both detached callbacks');
      AssertOccurrenceLedgerValid(lEvent, 'S4-T4-T5-T6-T10-T11-replayed');
      Assert.AreEqual(2, lCalls, 'Both requeued detached occurrences must complete');
      Assert.AreEqual(Int64(2), Int64(GetMaxCronExecutionChargesForTests(lEvent)),
        'Both completed detached occurrences accounted');

      // T9 (Pending -> Dropped) on Stop of freshly restored Pending detached rows:
      // verify before and immediately after Stop via SaveScheduleState.
      lStore2 := TRestartStore.Create;
      lStore2Ref := lStore2;
      lCron2 := TmaxCron.Create(ctPortable);
      try
        lCron2.ScheduleStore := lStoreRef;
        Assert.AreEqual(1, lCron2.RestoreScheduleState(True), 'Restore for T9 Pending -> Dropped');
        lEvent2 := lCron2.Snapshot[0];
        AssertOccurrenceLedgerValid(lEvent2, 'S4-T2-before-pending-drop');
        lCron2.ScheduleStore := lStore2Ref;
        Assert.AreEqual(1, lCron2.SaveScheduleState, 'Save before Stop to confirm Pending rows');
        Assert.IsTrue(lStore2Ref.TryLoad(lSaved) and (Length(lSaved) = 1),
          'Expected 1 saved row before Stop');
        Assert.AreEqual(2, Integer(Length(lSaved[0].DetachedIntervalDueUtcMs)),
          'Expected 2 Pending detached rows before Stop');

        lEvent2.Stop;
        AssertOccurrenceLedgerValid(lEvent2, 'S4-T9-pending-dropped');
        Assert.AreEqual(Int64(0), Int64(GetMaxCronExecutionChargesForTests(lEvent2)),
          'Dropping Pending rows leaves fNumOfDue at 0');
        Assert.AreEqual(1, lCron2.SaveScheduleState, 'Save immediately after Stop');
        Assert.IsTrue(lStore2Ref.TryLoad(lSaved) and (Length(lSaved) = 1),
          'Expected 1 saved row after Stop');
        Assert.AreEqual(0, Integer(Length(lSaved[0].DetachedIntervalDueUtcMs)),
          'T9 Pending -> Dropped via Stop must empty the detached journal');
        Assert.AreEqual(0, lSaved[0].DetachedIntervalJournalVersion,
          'T9 Pending -> Dropped via Stop must clear DetachedIntervalJournalVersion');
        Assert.IsTrue(lCron2.Shutdown(5000, spWait), 'Shutdown T9 pending-drop cron');
      finally
        lEvent2 := nil;
        lCron2.Free;
      end;

      // Replacement restore validation failure preserves existing event and ledger.
      lBadRow := Default(TMaxCronPersistedEvent);
      lBadRow.Name := 'ledger-bad';
      lBadRow.Enabled := True;
      lBadRow.EventPlan := 'not a valid cron plan';
      lStore.Save([lRow, lBadRow]);
      lRaised := False;
      try
        lCron.RestoreScheduleState(True);
      except
        on E: Exception do
          lRaised := True;
      end;
      Assert.IsTrue(lRaised, 'Invalid replacement restore must raise');
      Assert.AreEqual(1, Integer(Length(lCron.Snapshot)), 'Failed restore must preserve existing events');
      AssertOccurrenceLedgerValid(lCron.Snapshot[0], 'S4-failed-restore-preserved');

      // Binder failure during replacement restore discards unpublished events.
      lStore.Save([lRow]);
      lCron2 := TmaxCron.Create(ctPortable);
      try
        lCron2.ScheduleStore := lStoreRef;
        lRaised := False;
        lBinder :=
          procedure(const aTarget: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
          begin
            AssertOccurrenceLedgerValid(aTarget, 'S4-inside-failing-binder');
            raise Exception.Create('simulated restore binder failure');
          end;
        try
          lCron2.RestoreScheduleState(True, lBinder);
        except
          on E: Exception do
            lRaised := E.Message = 'simulated restore binder failure';
        end;
        Assert.IsTrue(lRaised, 'Failing binder must raise');
        Assert.AreEqual(0, Integer(Length(lCron2.Snapshot)), 'Failed binder restore must roll back added events');
        Assert.IsTrue(lCron2.Shutdown(5000, spWait), 'Shutdown binder-rollback cron');
      finally
        lCron2.Free;
      end;

      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Shutdown scenario 4');
    finally
      lEvent := nil;
      lCron.Free;
    end;
  finally
    SetMaxCronAdmissionHook(nil);
    SetMaxCronBeforeDispatchHook(nil);
    SetMaxCronUtcClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
  end;
end;

procedure TTestRestartCatchUp.AdmissionDecisionAndReserveLimitTable;
const
  cFollowerCounts: array[0..2] of Integer = (0, 1, 2);
  cBatchIds: array[0..1] of UInt64 = (0, 42);
  cLimits: array[0..3] of LongWord = (0, 1, 5, High(LongWord));
var
  lMode: TmaxCronOverlapMode;
  lHeadBusy, lRevoked, lActiveOverlap, lFrontDetached: Boolean;
  lDetached, lTransfer, lExpectedAllow, lActualAllow: Boolean;
  lView: TCronSlotView;
  lExpected, lActual: TCronAdmitAction;
  lLimit: LongWord;
  lDueValues: array[0..4] of UInt64;
  lDueCount, i, j, k, m, lCheckedDecisions, lCheckedLimits: Integer;
  lContext: string;
begin
  // Exhaustive decision table: all 4 overlap modes x all slot-view dimensions.
  lCheckedDecisions := 0;
  for lMode := Low(TmaxCronOverlapMode) to High(TmaxCronOverlapMode) do
  begin
    for lHeadBusy := False to True do
    begin
      for lRevoked := False to True do
      begin
        for lActiveOverlap := False to True do
        begin
          for i := Low(cFollowerCounts) to High(cFollowerCounts) do
          begin
            for lFrontDetached := False to True do
            begin
              for j := Low(cBatchIds) to High(cBatchIds) do
              begin
                lView := Default(TCronSlotView);
                lView.HeadBusy := lHeadBusy;
                lView.HeadInlineBatchId := cBatchIds[j];
                lView.RevokedDetachedHead := lRevoked;
                lView.ActiveDetachedOverlap := lActiveOverlap;
                lView.FollowerCount := cFollowerCounts[i];
                lView.FrontDetached := lFrontDetached;

                case lMode of
                  TmaxCronOverlapMode.omAllowOverlap:
                    lExpected := TCronAdmitAction.caaParallel;
                  TmaxCronOverlapMode.omSkipIfRunning:
                  begin
                    if lActiveOverlap then
                      lExpected := TCronAdmitAction.caaSkip
                    else if (not lHeadBusy) or lRevoked then
                      lExpected := TCronAdmitAction.caaHead
                    else
                      lExpected := TCronAdmitAction.caaSkip;
                  end;
                  TmaxCronOverlapMode.omSerialize:
                  begin
                    if not lHeadBusy then
                      lExpected := TCronAdmitAction.caaHead
                    else
                      lExpected := TCronAdmitAction.caaFollower;
                  end;
                  TmaxCronOverlapMode.omSerializeCoalesce:
                  begin
                    if not lHeadBusy then
                      lExpected := TCronAdmitAction.caaHead
                    else if (cFollowerCounts[i] > 0) and (not lFrontDetached) then
                      lExpected := TCronAdmitAction.caaReplaceFront
                    else
                      lExpected := TCronAdmitAction.caaFollower;
                  end;
                else
                  lExpected := TCronAdmitAction.caaSkip;
                end;

                lActual := CronDecideAdmission(lView, lMode);
                lContext := Format('mode=%d busy=%d rev=%d ovl=%d fol=%d fdet=%d bid=%u',
                  [Ord(lMode), Ord(lHeadBusy), Ord(lRevoked), Ord(lActiveOverlap),
                   cFollowerCounts[i], Ord(lFrontDetached), cBatchIds[j]]);
                Assert.AreEqual(Ord(lExpected), Ord(lActual), 'CronDecideAdmission mismatch: ' + lContext);
                Inc(lCheckedDecisions);
              end;
            end;
          end;
        end;
      end;
    end;
  end;
  Assert.AreEqual(384, lCheckedDecisions, 'Expected full 4x2x2x2x3x2x2 admission decision table');

  // Explicit named checks for key skip and coalesce rows (examples 2 and 3).
  lView := Default(TCronSlotView);
  lView.HeadBusy := True;
  lView.RevokedDetachedHead := True;
  lView.ActiveDetachedOverlap := False;
  Assert.AreEqual(Ord(TCronAdmitAction.caaHead),
    Ord(CronDecideAdmission(lView, TmaxCronOverlapMode.omSkipIfRunning)),
    'Skip with revoked detached head and no active detached overlap must admit head');

  lView.ActiveDetachedOverlap := True;
  Assert.AreEqual(Ord(TCronAdmitAction.caaSkip),
    Ord(CronDecideAdmission(lView, TmaxCronOverlapMode.omSkipIfRunning)),
    'Skip with active detached overlap must skip even when head is revoked');

  lView := Default(TCronSlotView);
  lView.HeadBusy := True;
  lView.FollowerCount := 1;
  lView.FrontDetached := False;
  Assert.AreEqual(Ord(TCronAdmitAction.caaReplaceFront),
    Ord(CronDecideAdmission(lView, TmaxCronOverlapMode.omSerializeCoalesce)),
    'Coalesce with non-detached front follower must replace front');

  lView.FrontDetached := True;
  Assert.AreEqual(Ord(TCronAdmitAction.caaFollower),
    Ord(CronDecideAdmission(lView, TmaxCronOverlapMode.omSerializeCoalesce)),
    'Coalesce with detached front follower must append follower');

  // Exhaustive boundary table for CronReserveWithinLimit (example 5).
  lCheckedLimits := 0;
  for k := Low(cLimits) to High(cLimits) do
  begin
    lLimit := cLimits[k];
    if lLimit = 0 then
    begin
      lDueValues[0] := 0;
      lDueValues[1] := 1;
      lDueValues[2] := UInt64(High(LongWord));
      lDueValues[3] := High(UInt64);
      lDueCount := 4;
    end else begin
      lDueValues[0] := 0;
      lDueValues[1] := UInt64(lLimit) - 1;
      lDueValues[2] := UInt64(lLimit);
      lDueValues[3] := UInt64(lLimit) + 1;
      lDueValues[4] := High(UInt64);
      lDueCount := 5;
    end;
    for m := 0 to lDueCount - 1 do
    begin
      for lDetached := False to True do
      begin
        for lTransfer := False to True do
        begin
          lExpectedAllow := lDetached or lTransfer or (lLimit = 0) or (lDueValues[m] < UInt64(lLimit));
          lActualAllow := CronReserveWithinLimit(lLimit, lDueValues[m], lDetached, lTransfer);
          lContext := Format('limit=%u due=%u det=%d xfer=%d',
            [lLimit, lDueValues[m], Ord(lDetached), Ord(lTransfer)]);
          if lExpectedAllow then
            Assert.IsTrue(lActualAllow, 'CronReserveWithinLimit should allow: ' + lContext)
          else
            Assert.IsFalse(lActualAllow, 'CronReserveWithinLimit should reject: ' + lContext);
          Inc(lCheckedLimits);
        end;
      end;
    end;
  end;
  Assert.AreEqual(76, lCheckedLimits, 'Expected full CronReserveWithinLimit boundary table');
end;

function TTestRestartCatchUp.StartWorkerTickAt(const aTarget: TmaxCron; const aUtcUs: Int64): TThread;
const
  // Generous for a busy host; the wait ends as soon as the tick returns.
  cWorkerTickTimeoutMs = 20000;
var
  lDone: TEvent;
  lSignaled: Boolean;
begin
  lDone := TEvent.Create(nil, True, False, '');
  Result := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        aTarget.TickAtUtcUs(aUtcUs);
      finally
        lDone.SetEvent;
      end;
    end);
  Result.FreeOnTerminate := False;
  Result.Start;
  // Wait on TEvent instead of TThread.WaitFor so CheckSynchronize is not pumped yet.
  lSignaled := lDone.WaitFor(cWorkerTickTimeoutMs) = TWaitResult.wrSignaled;
  // After a timeout the worker still signals lDone, so the event must outlive it: it is
  // left allocated on that failure path instead of being freed under the running worker.
  if lSignaled then
    lDone.Free;
  Assert.IsTrue(lSignaled, 'worker tick finished');
end;

procedure TTestRestartCatchUp.RestoreCronLimitAndRun(const aCronPlan: string;
  const aReplaceInBinder: Boolean; out aRestoredCount: Integer; out aFinalPerformed: UInt64;
  out aFinalEnabled: Boolean);
var
  lCron2: TmaxCron;
  lRestored: IMaxCronEvent;
  lCount, lStep: Integer;
begin
  lCount := 0;
  lRestored := nil;
  lCron2 := TmaxCron.Create(ctPortable);
  try
    lCron2.ScheduleStore := fStore;
    lCron2.DefaultMisfirePolicy := mpCatchUpAll;
    lCron2.DefaultMisfireCatchUpLimit := 10;
    Assert.AreEqual<Integer>(1, lCron2.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        lRestored := aEvent;
        if aReplaceInBinder then
          aEvent.EventPlan := aCronPlan;
        aEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            Inc(lCount);
          end;
      end));
    lCron2.TickAtUtcUs(fNow);
    while CheckSynchronize(0) do ;
    for lStep := 1 to 6 do
    begin
      Inc(fNow, cCronUsPerSecond);
      Inc(fMono, cCronUsPerSecond);
      lCron2.TickAtUtcUs(fNow);
      while CheckSynchronize(0) do ;
    end;
    aFinalPerformed := lRestored.NumOfExecutionsPerformed;
    aFinalEnabled := lRestored.Enabled;
    Assert.IsTrue(lCron2.Shutdown(5000, spWait));
  finally
    lRestored := nil;
    FreeAndNil(lCron2);
  end;
  aRestoredCount := lCount;
end;

procedure TTestRestartCatchUp.ExecutionLimitPreservedAcrossPlanReplaceAndRestart;
const
  cLimit = 3;
  cCronPlanLimit3 = '* * * * * * * 3';
var
  lStates: TArray<TMaxCronPersistedEvent>;
  lRow: TMaxCronPersistedEvent;
  lWorker: TThread;
  lBeforeCount, lAfterCount, i: Integer;
  lPerformed: UInt64;
  lEnabled: Boolean;
begin
  // State 1: worker tick queues #3 (ocsReserved head) behind 2 completed runs (limit 3),
  // then plan is replaced by cron limit 3 before pump, saved, and restored.
  Start;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lBeforeCount := 0;
    fEvent.OverlapMode := omSerialize;
    fEvent.MisfirePolicy := mpDefault;
    fEvent.EventPlan := '@every 1s limit 3';
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lBeforeCount);
      end;
    fEvent.Run;

    Advance(cCronUsPerSecond);
    while CheckSynchronize(0) do ;
    Advance(cCronUsPerSecond);
    while CheckSynchronize(0) do ;
    Assert.AreEqual(2, lBeforeCount, 'State 1: two callbacks completed before queue');

    // Queue #3 (ocsReserved) while #4 is rejected by limit 3.
    Inc(fNow, 2 * cCronUsPerSecond);
    Inc(fMono, 2 * cCronUsPerSecond);
    lWorker := StartWorkerTickAt(fCron, fNow);
    try
      fEvent.EventPlan := cCronPlanLimit3;
      Assert.AreEqual<Integer>(1, fCron.SaveScheduleState);
      Assert.IsTrue(fStore.TryLoad(lStates));
      lRow := lStates[0];
      Assert.AreEqual<Integer>(0, Length(lRow.DetachedIntervalDueUtcMs),
        'State 1: SetEventPlan revoked unstarted interval rows');
      Assert.AreEqual<UInt64>(2, lRow.NumOfExecutionsPerformed, 'State 1: saved count');
    finally
      lWorker.WaitFor;
      FreeAndNil(lWorker);
    end;
    while CheckSynchronize(0) do ;
    Assert.AreEqual(2, lBeforeCount, 'State 1: revoked queued head did not run');

    RestoreCronLimitAndRun(cCronPlanLimit3, False, lAfterCount, lPerformed, lEnabled);
    Assert.IsTrue(lBeforeCount + lAfterCount <= cLimit,
      Format('State 1 overrun: before=%d after=%d limit=%d', [lBeforeCount, lAfterCount, cLimit]));
    Assert.AreEqual<UInt64>(cLimit, lPerformed, 'State 1: restored performed hits limit');
    Assert.IsFalse(lEnabled, 'State 1: restored event auto-disabled at limit');
  finally
    Finish;
  end;

  // State 2: worker tick queues #2 (ocsReserved head) + #3 (ocsReserved follower) behind 1 completed run,
  // then plan is replaced by cron limit 3 before pump, saved, and restored.
  Start;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lBeforeCount := 0;
    fEvent.OverlapMode := omSerialize;
    fEvent.MisfirePolicy := mpDefault;
    fEvent.EventPlan := '@every 1s limit 3';
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lBeforeCount);
      end;
    fEvent.Run;

    Advance(cCronUsPerSecond);
    while CheckSynchronize(0) do ;
    Assert.AreEqual(1, lBeforeCount, 'State 2: one callback completed');

    Inc(fNow, 3 * cCronUsPerSecond);
    Inc(fMono, 3 * cCronUsPerSecond);
    lWorker := StartWorkerTickAt(fCron, fNow);
    try
      fEvent.EventPlan := cCronPlanLimit3;
      Assert.AreEqual<Integer>(1, fCron.SaveScheduleState);
      Assert.IsTrue(fStore.TryLoad(lStates));
      lRow := lStates[0];
      Assert.AreEqual<Integer>(0, Length(lRow.DetachedIntervalDueUtcMs),
        'State 2: SetEventPlan revoked queued head and follower');
      Assert.AreEqual<UInt64>(1, lRow.NumOfExecutionsPerformed, 'State 2: saved count');
    finally
      lWorker.WaitFor;
      FreeAndNil(lWorker);
    end;
    while CheckSynchronize(0) do ;
    Assert.AreEqual(1, lBeforeCount, 'State 2: revoked queue did not run');

    RestoreCronLimitAndRun(cCronPlanLimit3, False, lAfterCount, lPerformed, lEnabled);
    Assert.IsTrue(lBeforeCount + lAfterCount <= cLimit,
      Format('State 2 overrun: before=%d after=%d limit=%d', [lBeforeCount, lAfterCount, cLimit]));
    Assert.AreEqual<UInt64>(cLimit, lPerformed, 'State 2: restored performed hits limit');
    Assert.IsFalse(lEnabled, 'State 2: restored event auto-disabled at limit');
  finally
    Finish;
  end;

  // State 3: inline batch selects #2 (running ocsStarted), #3 and #4 (ocsSelected behind it);
  // inside callback #2 replace plan with cron limit 3 and save.
  Start;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lBeforeCount := 0;
    fEvent.OverlapMode := omSerialize;
    fEvent.MisfirePolicy := mpDefault;
    fEvent.EventPlan := '@every 1s limit 3';
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lBeforeCount);
        if lBeforeCount = 2 then
        begin
          aSender.EventPlan := cCronPlanLimit3;
          fCron.SaveScheduleState;
        end;
      end;
    fEvent.Run;

    Advance(cCronUsPerSecond);
    while CheckSynchronize(0) do ;
    Assert.AreEqual(1, lBeforeCount, 'State 3: first callback completed');

    Advance(3 * cCronUsPerSecond);
    while CheckSynchronize(0) do ;
    Assert.AreEqual(2, lBeforeCount, 'State 3: unstarted #3/#4 in inline batch were revoked by SetEventPlan');
    Assert.IsTrue(fStore.TryLoad(lStates));
    lRow := lStates[0];
    Assert.AreEqual<Integer>(1, Length(lRow.DetachedIntervalDueUtcMs),
      'State 3: only in-flight callback #2 is journaled; unstarted #3/#4 were dropped');
    Assert.AreEqual<UInt64>(1, lRow.NumOfExecutionsPerformed,
      'State 3: save inside callback #2 excludes in-flight #2');

    RestoreCronLimitAndRun(cCronPlanLimit3, False, lAfterCount, lPerformed, lEnabled);
    // At-least-once replay of in-flight #2 plus one cron occurrence #3 reaches limit 3.
    Assert.AreEqual(2, lAfterCount, 'State 3: replay of in-flight #2 + one cron occurrence #3');
    Assert.AreEqual<UInt64>(cLimit, lPerformed, 'State 3: restored performed stops at limit 3');
    Assert.IsFalse(lEnabled, 'State 3: restored event auto-disabled at limit');
  finally
    Finish;
  end;

  // State 4: ValidTo expiry auto-disables interval with SelectedBeforeExpiry rows (#2 running, #3 selected);
  // inside callback #2 replace plan with cron limit 3 and save.
  Start;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lBeforeCount := 0;
    fEvent.OverlapMode := omSerialize;
    fEvent.MisfirePolicy := mpDefault;
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 3500 * cCronUsPerMs);
    fEvent.EventPlan := '@every 1s limit 3';
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lBeforeCount);
        if lBeforeCount = 2 then
        begin
          aSender.EventPlan := cCronPlanLimit3;
          fCron.SaveScheduleState;
        end;
      end;
    fEvent.Run;

    Advance(cCronUsPerSecond);
    while CheckSynchronize(0) do ;
    Assert.AreEqual(1, lBeforeCount, 'State 4: first callback completed');

    Advance(3 * cCronUsPerSecond);
    while CheckSynchronize(0) do ;
    Assert.AreEqual(2, lBeforeCount, 'State 4: SelectedBeforeExpiry #3 was revoked by SetEventPlan');
    Assert.IsTrue(fStore.TryLoad(lStates));
    lRow := lStates[0];
    Assert.AreEqual<Integer>(1, Length(lRow.DetachedIntervalDueUtcMs),
      'State 4: only in-flight callback #2 is journaled');
    Assert.AreEqual<UInt64>(1, lRow.NumOfExecutionsPerformed, 'State 4: saved count');

    RestoreCronLimitAndRun(cCronPlanLimit3, False, lAfterCount, lPerformed, lEnabled);
    // ValidTo is already past, so only the replayed in-flight #2 runs; performed stays <= limit 3.
    Assert.IsTrue(lPerformed <= cLimit, 'State 4: restored performed <= limit');
    Assert.AreEqual<Integer>(1, lAfterCount, 'State 4: only in-flight #2 replayed after ValidTo');
  finally
    Finish;
  end;

  // State 5: save while still interval (with ValidTo expiry producing detached rows) and replace
  // with cron limit 3 in the restore binder -> interval limit 3 is already enforced on save.
  Start;
  try
    fCron.DefaultMisfirePolicy := mpCatchUpAll;
    fCron.DefaultMisfireCatchUpLimit := 10;
    lBeforeCount := 0;
    fEvent.OverlapMode := omSerialize;
    fEvent.MisfirePolicy := mpDefault;
    fEvent.ValidTo := CronInstantUsToDateTime(fBase + 4500 * cCronUsPerMs);
    fEvent.EventPlan := '@every 1s limit 3';
    fEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lBeforeCount);
      end;
    fEvent.Run;

    for i := 1 to 2 do
    begin
      Advance(cCronUsPerSecond);
      while CheckSynchronize(0) do ;
    end;
    Assert.AreEqual(2, lBeforeCount, 'State 5: two callbacks completed');

    // Worker tick selects #3 and #4 while expiring at ValidTo; only #3 fits limit 3.
    Inc(fNow, 3 * cCronUsPerSecond);
    Inc(fMono, 3 * cCronUsPerSecond);
    lWorker := StartWorkerTickAt(fCron, fNow);
    try
      Assert.AreEqual<Integer>(1, fCron.SaveScheduleState);
      Assert.IsTrue(fStore.TryLoad(lStates));
      lRow := lStates[0];
      Assert.AreEqual<Integer>(1, Length(lRow.DetachedIntervalDueUtcMs),
        'State 5: save enforces interval limit 3 and journals only #3');
      Assert.AreEqual<UInt64>(2, lRow.NumOfExecutionsPerformed, 'State 5: saved count');
    finally
      lWorker.WaitFor;
      FreeAndNil(lWorker);
    end;
    while CheckSynchronize(0) do ;

    RestoreCronLimitAndRun(cCronPlanLimit3, True, lAfterCount, lPerformed, lEnabled);
    Assert.AreEqual(1, lAfterCount, 'State 5: only the one journaled occurrence replayed');
    Assert.AreEqual<UInt64>(cLimit, lPerformed, 'State 5: restored performed hits limit 3');
  finally
    Finish;
  end;
end;

procedure TTestRestartCatchUp.HeadTakeoverPreservesActiveDetachedFollowerAndIgnoresNonDetached;
var
  lRow: TMaxCronPersistedEvent;
  lEvent: IMaxCronEvent;
  lWorker1, lWorker2: TThread;
  lSeen: TList<Int64>;
  lMsg: string;
  lRunNowOk: Boolean;
begin
  // Case 1: revoked detached head with an active detached replay follower behind it.
  // CaptureSlotViewLocked must keep RevokedDetachedHead = False so omSkipIfRunning does
  // not take over the head and discard the active detached follower.
  Start;
  lSeen := TList<Int64>.Create;
  try
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'restart';
    lRow.EventPlan := '@every 10s';
    lRow.Dialect := cdMaxCron;
    lRow.Enabled := True;
    lRow.InvokeMode := imMainThread;
    lRow.OverlapMode := omSerialize;
    lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lRow.DetachedIntervalDueUtcMs := [
      (fBase + 1000 * cCronUsPerMs) div cCronUsPerMs,
      (fBase + 2000 * cCronUsPerMs) div cCronUsPerMs];
    fStore.Save([lRow]);

    lEvent := nil;
    Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState(True,
      TmaxCronRestoreBinder(
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          lEvent := aEvent;
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lUtcUs, lMonoUs: Int64;
            begin
              if CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs) then
                lSeen.Add(lUtcUs)
              else
                lSeen.Add(0);
            end;
        end)));

    // Worker tick queues detached #1 (SettleSeq=1) as fSerializedHead and detached #2
    // (SettleSeq=2) as an active detached follower in fPendingExecutions (both unpumped).
    lWorker1 := StartWorkerTickAt(fCron, fNow);
    try
      // Settle only head #1 so IsSerializedHeadRevokedDetachedLocked is True while
      // detached follower #2 remains eligible and reserved (HasActivePendingFollowerLocked).
      SettleMaxCronTicketForTests(lEvent, 1);
      lEvent.OverlapMode := omSkipIfRunning;
      lRunNowOk := lEvent.RunNow;
      Assert.IsTrue(CheckMaxCronOccurrenceLedgerForTests(lEvent, lMsg),
        'Case 1 ledger check after skip-mode attempt: ' + lMsg);
      Assert.IsFalse(lRunNowOk,
        'Case 1: skip-mode RunNow must not take over revoked head while active detached follower is queued');
    finally
      lWorker1.WaitFor;
      FreeAndNil(lWorker1);
    end;
    while CheckSynchronize(0) do ;

    Assert.IsTrue(CheckMaxCronOccurrenceLedgerForTests(lEvent, lMsg),
      'Case 1 ledger check after drain: ' + lMsg);
    Assert.AreEqual<Integer>(1, Integer(lSeen.Count), 'Case 1: active detached follower #2 must be delivered');
    Assert.AreEqual(fBase + 2000 * cCronUsPerMs, lSeen[0],
      'Case 1: delivered occurrence must be detached #2');
  finally
    lEvent := nil;
    lSeen.Free;
    Finish;
  end;

  // Case 2: non-detached follower discarded by head takeover must NOT report a violation.
  Start;
  lSeen := TList<Int64>.Create;
  try
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'restart';
    lRow.EventPlan := '@every 1s';
    lRow.Dialect := cdMaxCron;
    lRow.Enabled := True;
    lRow.InvokeMode := imMainThread;
    lRow.OverlapMode := omSerialize;
    lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lRow.DetachedIntervalDueUtcMs := [(fBase + 500 * cCronUsPerMs) div cCronUsPerMs];
    fStore.Save([lRow]);

    lEvent := nil;
    Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState(True,
      TmaxCronRestoreBinder(
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          lEvent := aEvent;
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              lSeen.Add(1);
            end;
        end)));

    // Worker tick 1 queues detached #1 as head (unpumped).
    lWorker1 := StartWorkerTickAt(fCron, fNow);
    try
      // Worker tick 2 queues a regular (non-detached) interval occurrence as follower.
      Inc(fNow, cCronUsPerSecond);
      Inc(fMono, cCronUsPerSecond);
      lWorker2 := StartWorkerTickAt(fCron, fNow);
      try
        // Disable revokes both detached head #1 and non-detached follower #2.
        lEvent.Enabled := False;
        lEvent.OverlapMode := omSkipIfRunning;
        lEvent.Enabled := True;
        // Head takeover discards the revoked non-detached follower via TakePendingChainLocked.
        lRunNowOk := lEvent.RunNow;
        Assert.IsTrue(lRunNowOk, 'Case 2: takeover with only inactive non-detached follower succeeds');
        Assert.IsTrue(CheckMaxCronOccurrenceLedgerForTests(lEvent, lMsg),
          'Case 2: non-detached follower discarded by takeover must not violate check: ' + lMsg);
      finally
        lWorker2.WaitFor;
        FreeAndNil(lWorker2);
      end;
    finally
      lWorker1.WaitFor;
      FreeAndNil(lWorker1);
    end;
    while CheckSynchronize(0) do ;
    Assert.IsTrue(CheckMaxCronOccurrenceLedgerForTests(lEvent, lMsg),
      'Case 2 ledger check after drain: ' + lMsg);
    Assert.AreEqual<Integer>(1, Integer(lSeen.Count), 'Case 2: only the takeover RunNow callback ran');
  finally
    lEvent := nil;
    lSeen.Free;
    Finish;
  end;

  // Case 3: already-revoked detached follower discarded by head takeover must NOT report a violation.
  Start;
  lSeen := TList<Int64>.Create;
  try
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'restart';
    lRow.EventPlan := '@every 10s';
    lRow.Dialect := cdMaxCron;
    lRow.Enabled := True;
    lRow.InvokeMode := imMainThread;
    lRow.OverlapMode := omSerialize;
    lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lRow.DetachedIntervalDueUtcMs := [
      (fBase + 1000 * cCronUsPerMs) div cCronUsPerMs,
      (fBase + 2000 * cCronUsPerMs) div cCronUsPerMs];
    fStore.Save([lRow]);

    lEvent := nil;
    Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState(True,
      TmaxCronRestoreBinder(
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          lEvent := aEvent;
          aEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              lSeen.Add(1);
            end;
        end)));

    // Worker tick queues detached #1 as head and detached #2 as detached follower (both unpumped).
    lWorker1 := StartWorkerTickAt(fCron, fNow);
    try
      // Disable revokes both detached #1 and detached #2 (ocsDropped).
      lEvent.Enabled := False;
      lEvent.OverlapMode := omSkipIfRunning;
      lEvent.Enabled := True;
      lRunNowOk := lEvent.RunNow;
      Assert.IsTrue(lRunNowOk, 'Case 3: takeover with already-revoked detached follower succeeds');
      Assert.IsTrue(CheckMaxCronOccurrenceLedgerForTests(lEvent, lMsg),
        'Case 3: already-revoked detached follower must not trigger violation: ' + lMsg);
    finally
      lWorker1.WaitFor;
      FreeAndNil(lWorker1);
    end;
    while CheckSynchronize(0) do ;
    Assert.IsTrue(CheckMaxCronOccurrenceLedgerForTests(lEvent, lMsg),
      'Case 3 ledger check after drain: ' + lMsg);
    Assert.AreEqual<Integer>(1, Integer(lSeen.Count), 'Case 3: only the takeover RunNow callback ran');
  finally
    lEvent := nil;
    lSeen.Free;
    Finish;
  end;
end;

procedure TTestRestartCatchUp.PausedDetachedJournalRestoreReplaysOnResume;
var
  lRow: TMaxCronPersistedEvent;
  lEvent: IMaxCronEvent;
  lCount, lCase: Integer;
begin
  // Case 0: disabled + paused row with DetachedIntervalDueUtcMs stays pending while paused,
  // then replays on the next tick after Resume even though the event stays disabled.
  // Cases 1..3: Stop, Enabled := False, or replacing EventPlan before Resume revokes it.
  for lCase := 0 to 3 do
  begin
    Start;
    try
      lRow := Default(TMaxCronPersistedEvent);
      lRow.Name := 'restart';
      lRow.EventPlan := '@every 1s';
      lRow.Dialect := cdMaxCron;
      lRow.Enabled := False;
      lRow.Paused := True;
      lRow.PausedRemainingMs := 500;
      lRow.InvokeMode := imMainThread;
      lRow.OverlapMode := omSerialize;
      lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lRow.DetachedIntervalDueUtcMs := [(fBase + 1000 * cCronUsPerMs) div cCronUsPerMs];
      fStore.Save([lRow]);

      lCount := 0;
      lEvent := nil;
      Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState(True,
        TmaxCronRestoreBinder(
          procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
          begin
            lEvent := aEvent;
            aEvent.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              begin
                Inc(lCount);
              end;
          end)));

      Assert.IsTrue(lEvent.Paused, 'restored event is paused');
      Assert.IsFalse(lEvent.Enabled, 'restored event stays disabled');
      Advance(2 * cCronUsPerSecond);
      while CheckSynchronize(0) do ;
      Assert.AreEqual(0, lCount, 'journaled detached occurrence does not run while paused');

      case lCase of
        0:
        begin
          Assert.IsTrue(lEvent.Resume, 'Resume clears pause on disabled event');
          Assert.IsFalse(lEvent.Enabled, 'Resume keeps disabled event disabled');
          Advance(cCronUsPerSecond);
          while CheckSynchronize(0) do ;
          Assert.AreEqual(1, lCount, 'Resume replays pending detached occurrence on next tick');
        end;
        1:
        begin
          lEvent.Stop;
          Advance(cCronUsPerSecond);
          while CheckSynchronize(0) do ;
          Assert.AreEqual(0, lCount, 'Stop revokes pending detached occurrence');
        end;
        2:
        begin
          lEvent.Enabled := False;
          Advance(cCronUsPerSecond);
          while CheckSynchronize(0) do ;
          Assert.AreEqual(0, lCount, 'Enabled := False revokes pending detached occurrence');
        end;
        3:
        begin
          lEvent.EventPlan := '@every 2s';
          Assert.IsTrue(lEvent.Resume, 'Resume after plan change');
          Advance(cCronUsPerSecond);
          while CheckSynchronize(0) do ;
          Assert.AreEqual(0, lCount, 'EventPlan replacement revokes pending detached occurrence');
        end;
      end;
    finally
      lEvent := nil;
      Finish;
    end;
  end;
end;

end.
