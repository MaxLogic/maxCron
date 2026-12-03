unit TestSharedJobs;
{$I maxCron.inc}

interface

uses
  DUnitX.TestFramework,
  maxCron, TestRunCoordinatorFakes;

type
  TRecoveryInvalidation = (riPause, riDelete, riRestoreSame, riRestoreRenamed, riCoordinator,
    riStop, riDisable, riScope, riPolicy, riClear, riCancel);
  TRecoveryInjection = (riBeforeLock, riGate, riWrite);
  TOverlappingInvalidations = (oiClearClear, oiClearRestore, oiDeleteReaddClear, oiDisableDisable, oiClearSwap);
  TManagedCronReference = (mrData, mrSchedule, mrDeadLetter, mrStore, mrCoordinator, mrError, mrAsync);
  TManagedReleasePath = (mrlGet, mrlSet, mrlSnapshot, mrlDelete, mrlClear, mrlRestore);
  [TestFixture]
  TTestSharedJobs = class
  private
    fA, fB: TmaxCron;
    fFake: ITestRunCoordinator;
    fStore: IMaxCronScheduleStore;
    fUtcUs, fMonoUs: Int64;
    fRuns: TArray<TMaxCronRunInfo>;
    fDeadRun: TMaxCronRunInfo;
    fErrors, fDeadLetters: Integer;
    fErrorEvent: IMaxCronEvent;
    fFailure: TmaxCronCoordinationFailure;
    fErrorUtcUs: Int64;
    fErrorText: string;
    procedure Start;
    procedure WorkerTick(const aCron: TmaxCron; const aSecond, aMonoSecond: Integer);
    procedure CheckRecoveryOrdering(const aInvalidation: TRecoveryInvalidation;
      const aInjection: TRecoveryInjection; const aInline: Boolean; const aPolicy: TmaxCronCrashPolicy);
    procedure CheckOverlappingInvalidations(const aScenario: TOverlappingInvalidations);
    procedure CheckShutdownRecoveryWrite(const aPolicy: TMaxCronShutdownPolicy);
    procedure CheckReferenceDestructorReentry(const aDelete: Boolean);
    procedure CheckManagedRelease(const aKind: TManagedCronReference; const aPath: TManagedReleasePath);
    procedure CheckMultipleRecoveryCommits(const aFaultFirst: Boolean; const aReverse: Boolean);
    procedure CheckConsecutiveRecovery(const aPolicy: TmaxCronCrashPolicy);
    procedure RunRecoverySequence(const aScenario: Integer; const aPolicy: TmaxCronCrashPolicy);
    procedure RunInlineRateSequence(const aOrphan: Int64;
      const aPolicy: TmaxCronCrashPolicy = cpRerun);
    procedure CheckRearmedRecoveryIdentity(const aName: string);
    function BeginContinuation(const aProvenance, aOutcome: Integer; const aZone, aDates: string;
      out aKey: string; const aUseStandardPlan: Boolean = False): IMaxCronEvent;
    procedure CheckContinuationRow(const aProvenance, aOutcome, aEdit: Integer;
      const aChange: Boolean; const aZone, aDates: string; const aDue: Int64;
      const aRoute: string = ''; const aEditInInstance: Boolean = False);
    procedure Finish;
    procedure Tick(const aCron: TmaxCron; const aSecond: Integer; const aMonoSecond: Integer = Low(Integer));
    function AddEvent(const aCron: TmaxCron; const aPlan: string = '0 2 * * *';
      const aScope: TmaxCronEventScope = esShared): IMaxCronEvent;
    function Save(const aCron: TmaxCron): TMaxCronPersistedEvent;
    function Restore(const aCron: TmaxCron; const aRow: TMaxCronPersistedEvent;
      const aReplace: Boolean = True): IMaxCronEvent;
    procedure RecordRun(aSender: IMaxCronEvent);
    procedure DeadLetter(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
    procedure AssertRun(const aIndex: Integer; const aEvent: IMaxCronEvent;
      const aInstant: Int64; const aAttempt: Integer);
    procedure AssertFailure(const aEvent: IMaxCronEvent; const aFailure: TmaxCronCoordinationFailure;
      const aInstant: Int64);
  public
    [Test] procedure RunRaisesWithoutCoordinator;
    [Test] procedure RunRaisesWithoutName;
    [Test] procedure EnableAndChangeScopeValidate;
    [Test] procedure IntervalCannotBeShared;
    [Test] procedure InstanceScopeUnchanged;
    [Test] procedure SiblingSkipsWhileHolderRuns;
    [Test] procedure FastFinishSiblingSkips;
    [Test] procedure CrashedHolderRerunAtCheck;
    [Test] procedure ExhaustedRecoveryRequiresSharedActivation;
    [Test] procedure ExhaustedEditsKeepDormantSchedulesDormant;
    [Test] procedure ExhaustedEditsPreserveSharedRecovery;
    [Test] procedure ExclusionSearchCanRearm;
    [Test] procedure UnnamedRearmedScheduleDoesNotProbeRecovery;
    [Test] procedure ExhaustedContinuationRespectsSharedActivation;
    [Test] procedure ContinuationPendingEditsAndInvalidations;
    [Test] procedure PausedExclusionEditsDoNotRearmExhaustedSharedEvent;
    [Test] procedure ContinuationEngineAndSearchVariantParity;
    [Test] procedure ContinuationSaveRestoreAndHostRefresh;
    [Test] procedure PauseResumeKeepsOnlyCommittedRecovery;
    [Test] procedure StartupRecoverySurvivesRestoreAtLimitOne;
    [Test] procedure OwnPreviouslyOrphanedInstantCountsOnce;
    [Test] procedure CrashedHolderSkipPolicy;
    [Test] procedure ClaimFailureSkipsAndReports;
    [Test] procedure CoordinatorRemovedFailsClosed;
    [Test] procedure CorruptStateReportedRunProceeds;
    [Test] procedure CompletionNotRecordedReported;
    [Test] procedure OlderOrphanRunsBeforeOwnInstant;
    [Test] procedure RetriesStayInsideHolder;
    [Test] procedure AllowOverlapFireSkipped;
    [Test] procedure SerializeKeepsHolderBacklog;
    [Test] procedure ExecutionLimitIsPerProcess;
    [Test] procedure PersistScopeAndPolicy;
    [Test] procedure RecoveryCheckCadence;
    [Test] procedure ShutdownWaitRecordsCompletion;
    [Test] procedure CatchUpSkipsInstantsDoneElsewhere;
    [Test] procedure FileCoordinatorTwoSchedulers;
    [Test] procedure PausedEventDoesNotClaimOrReplayMissedDue;
    [Test] procedure PauseBeforeCommitDeclinesSharedStart;
    [Test] procedure RunNowIsLocalAndPreviewDoesNotClaim;
    [Test] procedure StaleTicketDeclinedBeforeClaimWhenRunNowTakesLastSlot;
    [Test] procedure RechargedStaleClaimLoserRefundsSlot;
    [Test] procedure ResetAfterLocalCommitKeepsStart;
    [Test] procedure RestoreDuringSkipProbeLeavesOrphan;
    [Test] procedure PeriodicRecoveryKeepsOneQueuedTicket;
    [Test] procedure InlineRecoveryAndTargetUseSeparateRatePermits;
    [Test] procedure GeneratedRecoverySequences;
    [Test] procedure GeneratedRecoveryAfterDueSelection;
    [Test] procedure InlinePauseDeclinesUnfinishedRun;
    [Test] procedure RecoveryPauseOrdering;
    [Test] procedure RecoveryReplacementOrdering;
    [Test] procedure RecoveryCoordinatorOrdering;
    [Test] procedure RecoveryDisableOrdering;
    [Test] procedure RecoveryShutdownOrdering;
    [Test] procedure RecoveryWriteReentryAndForceShutdown;
    [Test] procedure RecoveryFailedEnterReleasesDrain;
    [Test] procedure MixedPoliciesResolveOnce;
    [Test] procedure EachSchedulerRecoversAnotherOrphan;
    [Test] procedure RestoreWaitsForWriteAfterConcurrentClear;
    [Test] procedure RepeatedDisableWaitsForWrite;
    [Test] procedure ConcurrentShutdownDrainsRecoveryWrite;
    [Test] procedure UserDataReleaseCanStopAnotherEvent;
    [Test] procedure DeleteEventRequiresExactRegistryIdentity;
    [Test] procedure DeleteReleaseCanStopAnotherEvent;
    [Test] procedure ManagedReferenceReentryMatrix;
    [Test] procedure PublicInterfaceReferenceEffectsOutsideLocks;

    [Test] procedure ManagedReferenceFreeMatrix;
    [Test] procedure ExceptionDuringRemovalStillDrainsRecovery;
    [Test] procedure ClearReleasesAllAfterDestructorFailure;
    [Test] procedure ReplaceReleasesAllAfterDestructorFailure;
    [Test] procedure DestroyReleasesDefaultsAfterEventReleaseFailure;
    [Test] procedure GeneratedRemovalReleaseFailures;
    [Test] procedure DiscardedReplacementRejectsOwningReferences;
    [Test] procedure GeneratedReplacementRollbackReleaseFailures;
  end;

implementation

uses
  {$IFDEF FPC}
  Classes, SyncObjs, SysUtils,
  {$ELSE}
  System.Classes, System.IOUtils, System.SyncObjs, System.SysUtils,
  {$IFDEF LINUX}Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron.Coordination.FileLock, maxCron.Holidays, maxCron.Internal.TimeZone, TestEnvironment, TestZoneFakes;

const
  cKey = 'nightly';
  cInstant: Int64 = 4005165600000000;
  cSecond = cCronUsPerSecond;
  cDay = 86400;
  cMonoBase = 1000000000;
  cPlan = '0 2 * * *';
  cEachSecond = '* * * * * * *';

type
  TSharedJobsStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fRows: TArray<TMaxCronPersistedEvent>;
  public
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

function KeyClaimIsHeld(const aCoordinator: IMaxCronRunCoordinator): Boolean;
begin
  Result := aCoordinator.TryLock(cKey) = nil;
end;

procedure TSharedJobsStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  fRows := Copy(aEvents);
end;

function TSharedJobsStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(fRows);
  Result := True;
end;

function ChildPath(const aParent, aName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(aParent) + aName;
end;

function NewFolder: string;
var
  lId: TGUID;
begin
  if CreateGUID(lId) <> 0 then
    raise Exception.Create('Could not allocate shared job test folder name');
  Result := ChildPath({$IFDEF FPC}string(GetTempDir(False)){$ELSE}TPath.GetTempPath{$ENDIF},
    'maxcron-sj-' + string(GUIDToString(lId)));
  if not CreateDir(Result) then RaiseLastOSError;
end;

procedure RemoveCoordFolder(const aFolder: string);
const
  cSuffixes: array[0..2] of string = ('.lock', '.state', '.state.tmp');
var
  lSuffix, lPath: string;
begin
  for lSuffix in cSuffixes do
  begin
    lPath := ChildPath(aFolder, MaxCronRunKeyFileStem(cKey) + lSuffix);
    if FileExists(lPath) and not DeleteFile(lPath) then RaiseLastOSError;
  end;
  if not RemoveDir(aFolder) then RaiseLastOSError;
end;

procedure AssertState(const aCoordinator: IMaxCronRunCoordinator; const aStarted, aCompleted: Int64;
  const aRead: TmaxCronRunStateRead = srValid);
var
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lLock := aCoordinator.TryLock(cKey);
  Assert.IsTrue(lLock <> nil, 'claim released');
  Assert.AreEqual<Integer>(Ord(aRead), Ord(lLock.ReadState(lState)), 'state read result');
  if aRead = srValid then
  begin
    Assert.AreEqual<Int64>(aStarted, lState.StartedUtcUs, 'started');
    Assert.AreEqual<Int64>(aCompleted, lState.CompletedUtcUs, 'completed');
  end;
end;

procedure TTestSharedJobs.Start;
  procedure Wire(const aCron: TmaxCron);
  begin
    aCron.RunCoordinator := fFake;
    aCron.ScheduleStore := fStore;
    aCron.OnCoordinationError :=
      procedure(const aEvent: IMaxCronEvent; const aFailure: TmaxCronCoordinationFailure;
        const aScheduledUtc: TDateTime; const aErrorText: string)
      begin
        Inc(fErrors);
        fErrorEvent := aEvent;
        fFailure := aFailure;
        fErrorUtcUs := CronDateTimeToInstantUs(aScheduledUtc);
        fErrorText := aErrorText;
      end;
  end;
begin
  fErrors := 0;
  fDeadLetters := 0;
  fUtcUs := cInstant - cSecond;
  fMonoUs := cMonoBase - cSecond;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('shared jobs UTC', TCronFixedZoneSource.Create(0))));
  SetMaxCronUtcClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMonoUs; end);
  fFake := NewTestRunCoordinator;
  fStore := TSharedJobsStore.Create;
  fA := TmaxCron.Create(ctPortable);
  fB := TmaxCron.Create(ctPortable);
  Wire(fA);
  Wire(fB);
end;

procedure TTestSharedJobs.Finish;
begin
  SetMaxCronBeforeDispatchHook(nil);
  SetMaxCronAdmissionHook(nil);
  FreeAndNil(fB);
  FreeAndNil(fA);
  while CheckSynchronize(0) do
  begin
  end;
  fRuns := nil;
  fDeadRun := Default(TMaxCronRunInfo);
  fErrorEvent := nil;
  fErrorText := '';
  fStore := nil;
  fFake := nil;
  SetMaxCronMonotonicClockHook(nil);
  SetMaxCronWallClockHook(nil);
  SetMaxCronUtcClockHook(nil);
  SetCronSystemTimeZoneForTests(nil);
end;

procedure TTestSharedJobs.Tick(const aCron: TmaxCron; const aSecond, aMonoSecond: Integer);
begin
  fUtcUs := cInstant + Int64(aSecond) * cSecond;
  if aMonoSecond = Low(Integer) then fMonoUs := cMonoBase + Int64(aSecond) * cSecond
  else fMonoUs := cMonoBase + Int64(aMonoSecond) * cSecond;
  aCron.TickAtUtcUs(fUtcUs);
end;

function TTestSharedJobs.AddEvent(const aCron: TmaxCron; const aPlan: string;
  const aScope: TmaxCronEventScope): IMaxCronEvent;
begin
  Result := aCron.Add(cKey);
  Result.TimeZoneId := 'UTC';
  Result.EventPlan := aPlan;
  Result.InvokeMode := imMainThread;
  Result.OnScheduleEvent := RecordRun;
  Result.Scope := aScope;
end;

function TTestSharedJobs.Save(const aCron: TmaxCron): TMaxCronPersistedEvent;
var
  lRows: TArray<TMaxCronPersistedEvent>;
begin
  Assert.AreEqual(1, aCron.SaveScheduleState);
  Assert.IsTrue(fStore.TryLoad(lRows));
  Assert.AreEqual(1, Integer(Length(lRows)));
  Result := lRows[0];
end;

function TTestSharedJobs.Restore(const aCron: TmaxCron; const aRow: TMaxCronPersistedEvent;
  const aReplace: Boolean): IMaxCronEvent;
var
  lEvent: IMaxCronEvent;
begin
  fStore.Save([aRow]);
  Assert.AreEqual(1, aCron.RestoreScheduleState(aReplace,
    procedure(const aBound: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
    begin
      lEvent := aBound;
      aBound.InvokeMode := imMainThread;
      aBound.OnScheduleEvent := RecordRun;
    end));
  Result := lEvent;
end;

procedure TTestSharedJobs.RecordRun(aSender: IMaxCronEvent);
var
  lRun: TMaxCronRunInfo;
begin
  TryGetCurrentCronRun(lRun);
  SetLength(fRuns, Length(fRuns) + 1);
  fRuns[High(fRuns)] := lRun;
end;

procedure TTestSharedJobs.DeadLetter(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
begin
  Inc(fDeadLetters);
  TryGetCurrentCronRun(fDeadRun);
end;

procedure TTestSharedJobs.AssertRun(const aIndex: Integer; const aEvent: IMaxCronEvent;
  const aInstant: Int64; const aAttempt: Integer);
begin
  Assert.AreEqual<Int64>(aInstant, fRuns[aIndex].ScheduledUtcUs, 'run-record instant');
  Assert.AreEqual(aAttempt, fRuns[aIndex].Attempt, 'run-record attempt');
  Assert.IsTrue(fRuns[aIndex].Event = aEvent, 'run-record event');
  Assert.IsTrue(fRuns[aIndex].Kind = TmaxCronRunKind.rkScheduled, 'run-record kind');
end;

procedure TTestSharedJobs.AssertFailure(const aEvent: IMaxCronEvent;
  const aFailure: TmaxCronCoordinationFailure; const aInstant: Int64);
begin
  Assert.AreEqual(1, fErrors, 'failure hook count');
  Assert.AreEqual<Integer>(Ord(aFailure), Ord(fFailure), 'failure hook category');
  Assert.AreEqual<Int64>(aInstant, fErrorUtcUs, 'failure hook instant');
  Assert.IsTrue(aEvent = fErrorEvent, 'failure hook event');
  Assert.IsTrue(fErrorText <> '', 'failure hook diagnostic');
end;

procedure TTestSharedJobs.RunRaisesWithoutCoordinator;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    fA.RunCoordinator := nil;
    lEvent := AddEvent(fA);
    try
      lEvent.Run;
      Assert.Fail('Run must raise for a shared event without a coordinator');
    except
      on E: Exception do Assert.AreEqual('A shared event needs TmaxCron.RunCoordinator', E.Message);
    end;
    Assert.IsFalse(lEvent.Enabled);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.RunRaisesWithoutName;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := fA.Add('');
    lEvent.EventPlan := cPlan;
    lEvent.Scope := esShared;
    try
      lEvent.Run;
      Assert.Fail('Run must raise for an unnamed shared event');
    except
      on E: Exception do Assert.AreEqual('A shared event needs a name', E.Message);
    end;
    Assert.IsFalse(lEvent.Enabled);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.EnableAndChangeScopeValidate;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    fA.RunCoordinator := nil;
    lEvent := AddEvent(fA);
    try
      lEvent.Enabled := True;
      Assert.Fail('Enabled must raise without a coordinator');
    except
      on E: Exception do Assert.AreEqual('A shared event needs TmaxCron.RunCoordinator', E.Message);
    end;
    Assert.IsFalse(lEvent.Enabled);
    lEvent.Scope := esInstance;
    lEvent.Run;
    try
      lEvent.Scope := esShared;
      Assert.Fail('Changing an enabled event must raise without a coordinator');
    except
      on E: Exception do Assert.AreEqual('A shared event needs TmaxCron.RunCoordinator', E.Message);
    end;
    Assert.IsTrue(lEvent.Scope = esInstance);
    Assert.IsTrue(lEvent.Enabled);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.IntervalCannotBeShared;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA, '@every 1m', esInstance);
    try
      lEvent.Scope := esShared;
      Assert.Fail('An interval cannot become shared');
    except
      on E: Exception do Assert.AreEqual('Only cron events can be shared', E.Message);
    end;
    Assert.IsTrue(lEvent.Scope = esInstance);
    lEvent.EventPlan := cPlan;
    lEvent.Scope := esShared;
    try
      lEvent.EventPlan := '@every 1s';
      Assert.Fail('A shared event cannot become an interval');
    except
      on E: Exception do Assert.AreEqual('Only cron events can be shared', E.Message);
    end;
    Assert.AreEqual(cPlan, lEvent.EventPlan);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.InstanceScopeUnchanged;
var
  lFirst, lSecond: IMaxCronEvent;
begin
  Start;
  try
    lFirst := AddEvent(fA, cPlan, esInstance).Run;
    lSecond := AddEvent(fB, cPlan, esInstance).Run;
    Tick(fA, 0);
    Tick(fB, 0);
    Assert.AreEqual(2, Integer(Length(fRuns)));
    Assert.AreEqual<UInt64>(1, lFirst.NumOfExecutionsPerformed);
    Assert.AreEqual<UInt64>(1, lSecond.NumOfExecutionsPerformed);
    Assert.AreEqual(0, fFake.TryLockCalls);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.SiblingSkipsWhileHolderRuns;
var
  lFirst, lSecond: IMaxCronEvent;
begin
  Start;
  try
    lFirst := AddEvent(fA).Run;
    lSecond := AddEvent(fB).Run;
    lSecond.OnDeadLetterEvent := DeadLetter;
    lFirst.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin
        Tick(fB, 1);
      end;
    Tick(fA, 0);
    Assert.AreEqual(1, Integer(Length(fRuns)), 'only holder callback');
    Assert.AreEqual<UInt64>(0, lSecond.NumOfExecutionsPerformed);
    Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lSecond));
    Assert.AreEqual<Int64>(cInstant, CronDateTimeToInstantUs(Save(fB).CompletedThrough));
    Assert.AreEqual(0, fErrors);
    Assert.AreEqual(0, fDeadLetters);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.FastFinishSiblingSkips;
var
  lSecond: IMaxCronEvent;
begin
  Start;
  try
    AddEvent(fA).Run;
    lSecond := AddEvent(fB).Run;
    Tick(fA, 0);
    Tick(fB, 4);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    Assert.AreEqual<UInt64>(0, lSecond.NumOfExecutionsPerformed);
    Assert.AreEqual(0, fErrors);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.CrashedHolderRerunAtCheck;
var
  lFirst, lSecond: IMaxCronEvent;
begin
  Start;
  try
    lFirst := AddEvent(fA).Run;
    lSecond := AddEvent(fB).Run;
    Tick(fA, -1);
    lFirst.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin
        Tick(fB, 0);
        fFake.ForceRelease(cKey);
      end;
    Tick(fA, 0);
    AssertFailure(lFirst, cfCompletionNotRecorded, cInstant);
    Tick(fB, 29);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    Tick(fB, 30);
    Assert.AreEqual(2, Integer(Length(fRuns)));
    AssertRun(1, lSecond, cInstant, 1);
    Assert.AreEqual<UInt64>(0, lSecond.NumOfExecutionsPerformed);
    Tick(fB, 60);
    Assert.AreEqual(2, Integer(Length(fRuns)));
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.GeneratedRecoveryAfterDueSelection;
const
  cPlans: array[0..2] of string = (cPlan, '0 2 30 11 * 2026', '0 2 30 11 * 2026 0 1');
type
  TCancellation = (caNone, caPause, caStop, caDisable, caDelete);
var
  lPlan, lSeed, lCases, lFailures: Integer;
  lCancel: TCancellation;
  lBeforeDue: Boolean;
  lSummary: string;

  procedure CheckCase;
  var
    lEvent: IMaxCronEvent;
    lHeld: IMaxCronRunLock;
    lOffset: Integer;

    procedure CancelRecovery;
    begin
      case lCancel of
        caPause: Assert.IsTrue(lEvent.Pause, 'Pause must suppress recovery');
        caStop: lEvent.Stop;
        caDisable: lEvent.Enabled := False;
        caDelete: Assert.IsTrue(fA.Delete(lEvent));
      end;
    end;

  begin
    Start;
    try
      Inc(lCases);
      lSeed := (lSeed * 73 + 19) mod 997;
      lOffset := 31 + lSeed mod 25;
      lEvent := AddEvent(fA, cPlans[lPlan]).Run;
      Assert.IsTrue(lEvent.Enabled, 'scheduled before due');
      fFake.Seed(cKey, cInstant, 0);
      lHeld := fFake.TryLock(cKey);
      Assert.IsTrue(lHeld <> nil, 'holder acquired key');
      if lBeforeDue then CancelRecovery;
      Tick(fA, 0);
      Assert.AreEqual(0, Integer(Length(fRuns)), 'held claim cannot run');
      if not lBeforeDue then
      begin
        Assert.IsTrue(lEvent.Enabled = (lPlan = 0), 'only finite plans exhaust at due');
        CancelRecovery;
      end;
      lHeld := nil;
      AssertState(fFake, cInstant, 0);
      Tick(fA, lOffset);
      Tick(fA, lOffset + 31);
      Assert.AreEqual<Integer>(Ord(lCancel = caNone), Integer(Length(fRuns)), 'recovery callback count');
      if lCancel = caNone then
      begin
        AssertRun(0, lEvent, cInstant, 1);
        AssertState(fFake, cInstant, cInstant);
        Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed, 'periodic recovery uses no local slot');
      end else
        AssertState(fFake, cInstant, 0);
      Assert.AreEqual(0, fErrors);
    finally
      lHeld := nil;
      Finish;
    end;
  end;

begin
  lSeed := 143;
  lCases := 0;
  lFailures := 0;
  lSummary := '';
  for lPlan := Low(cPlans) to High(cPlans) do
    for lCancel := Low(TCancellation) to High(TCancellation) do
      for lBeforeDue := False to True do
      begin
        if lBeforeDue and (lCancel = caNone) then Continue;
        try
          CheckCase;
        except
          on E: Exception do
          begin
            Inc(lFailures);
            lSummary := lSummary + Format('plan %d cancel %d before due %d seed %d: %s',
              [lPlan, Ord(lCancel), Ord(lBeforeDue), lSeed, string(E.Message)]) + sLineBreak;
          end;
        end;
      end;
  Assert.AreEqual(3 * 9, lCases, 'generated recovery cases');
  Assert.AreEqual(0, lFailures, lSummary);
end;

procedure TTestSharedJobs.ExhaustedRecoveryRequiresSharedActivation;
const
  cFinalPlan = '0 2 30 11 * 2026 0 1';
type
  TScopePath = (spInstanceExpiry, spSharedExpiry, spInlineRoundTrip);
var
  lPath: TScopePath;
  lUseRun: Boolean;
  lFailures: string;
  lCases: Integer;

  procedure CheckCase;
  var
    lEvent: IMaxCronEvent;
    lHeld: IMaxCronRunLock;
    lScope: TmaxCronEventScope;
    lInitialRuns, lWrites, lLocks: Integer;
    lChanged: Boolean;

  begin
    Inc(lCases);
    Start;
    try
      lWrites := 0;
      lChanged := False;
      lInitialRuns := Ord(lPath = spInstanceExpiry);
      lScope := esShared;
      if lPath = spInstanceExpiry then lScope := esInstance;
      fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
        procedure(const aState: TmaxCronRunState)
        begin
          Inc(lWrites);
        end);
      lEvent := AddEvent(fA, cFinalPlan, lScope).Run;
      Assert.IsTrue(lEvent.Enabled, 'finite plan must begin active');
      if lPath <> spInstanceExpiry then
      begin
        fFake.Seed(cKey, cInstant, 0);
        if lPath = spSharedExpiry then
        begin
          lHeld := fFake.TryLock(cKey);
          Assert.IsTrue(lHeld <> nil, 'peer holds the final occurrence');
        end else begin
          SetMaxCronAdmissionHook(
            procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
            begin
              if not lChanged and (aEvent = lEvent) and (aPhase = cCronRecoveryGateForTests) then
              begin
                lChanged := True;
                aEvent.Scope := esInstance;
                aEvent.Scope := esShared;
              end;
            end);
        end;
      end;
      Tick(fA, 0);
      Assert.IsFalse(lEvent.Enabled, 'finite plan must expire at due');
      if lPath = spInstanceExpiry then fFake.Seed(cKey, cInstant, 0);
      if lPath <> spInlineRoundTrip then
      begin
        lChanged := True;
        lEvent.Scope := esInstance;
        lEvent.Scope := esShared;
      end;
      lHeld := nil;
      Assert.IsTrue(lChanged and (lEvent.Scope = esShared), 'scope edit executed');
      Assert.AreEqual(lInitialRuns, Integer(Length(fRuns)), 'scope edit admitted a callback at due');
      Assert.AreEqual<UInt64>(UInt64(lInitialRuns), lEvent.NumOfExecutionsPerformed, 'local count at due');
      Assert.AreEqual(0, lWrites, 'scope edit wrote the orphan at due');
      lLocks := fFake.TryLockCalls;
      Tick(fA, 31);
      Assert.AreEqual(lLocks, fFake.TryLockCalls, 'dormant schedule probed after scope edit');
      Assert.AreEqual(lInitialRuns, Integer(Length(fRuns)), 'dormant schedule ran after scope edit');
      Assert.AreEqual(0, lWrites, 'dormant schedule wrote the orphan');
      AssertState(fFake, cInstant, 0);
      if lUseRun then lEvent.Run
      else lEvent.Enabled := True;
      Tick(fA, 32);
      Tick(fA, 63);
      Assert.AreEqual(lInitialRuns + 1, Integer(Length(fRuns)), 'activation must recover the orphan once');
      AssertRun(lInitialRuns, lEvent, cInstant, 1);
      Assert.AreEqual(2, lWrites, 'one recovery start and completion after activation');
      AssertState(fFake, cInstant, cInstant);
      Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed, 'late recovery uses no local slot');
      Assert.AreEqual(0, fErrors);
    finally
      lHeld := nil;
      Finish;
    end;
  end;

begin
  lFailures := '';
  lCases := 0;
  for lPath := Low(TScopePath) to High(TScopePath) do
    for lUseRun := False to True do
      try
        CheckCase;
      except
        on E: Exception do
          lFailures := lFailures + Format('scope path %d Run %d: %s',
            [Ord(lPath), Ord(lUseRun), string(E.Message)]) + sLineBreak;
      end;
  Assert.AreEqual(6, lCases, 'scope and activation combinations');
  Assert.AreEqual('', lFailures);
end;

type
  TExhaustedEdit = (eeNone, eeWeekdays, eeBlackoutStart, eeBlackoutEnd, eeDates, eeHoliday,
    eeValidFrom, eeValidTo, eePlan, eeExceptPlan, eeDialect, eeTimeZone, eeCrashPolicy);

  TRecoveryObservations = class(TInterfacedObject, IMaxCronRunCoordinator)
  private
    fCoordinator: IMaxCronRunCoordinator;
  public
    Keys: TArray<string>;
    Writes: TArray<TMaxCronRunState>;
    constructor Create(const aCoordinator: IMaxCronRunCoordinator);
    function TryLock(const aKey: string): IMaxCronRunLock;
    procedure Reset;
  end;

constructor TRecoveryObservations.Create(const aCoordinator: IMaxCronRunCoordinator);
begin
  inherited Create;
  fCoordinator := TBeforeClaimCoordinator.Create(aCoordinator, nil, 1,
    procedure(const aState: TmaxCronRunState)
    begin
      SetLength(Writes, Length(Writes) + 1);
      Writes[High(Writes)] := aState;
    end);
end;

function TRecoveryObservations.TryLock(const aKey: string): IMaxCronRunLock;
begin
  SetLength(Keys, Length(Keys) + 1);
  Keys[High(Keys)] := aKey;
  Result := fCoordinator.TryLock(aKey);
end;

procedure TRecoveryObservations.Reset;
begin
  Keys := nil;
  Writes := nil;
end;

procedure EditExhaustedEvent(const aEvent: IMaxCronEvent; const aEdit: TExhaustedEdit;
  const aChange: Boolean);
begin
  if aChange then
  begin
    case aEdit of
      eeWeekdays: aEvent.WeekdaysOnly := True;
      eeBlackoutStart: aEvent.BlackoutStartTime := 1 / 24;
      eeBlackoutEnd: aEvent.BlackoutEndTime := 1 / 24;
      eeDates: aEvent.ExcludedDatesCsv := '2026-11-30';
      eeHoliday: aEvent.HolidayCalendar := TMaxCronHolidays.FromRules('expiry fixture',
        [TMaxCronHolidayRule.OneOff(2026, 11, 30, 'First due')]);
      eeValidFrom: aEvent.ValidFrom := CronInstantUsToDateTime(cInstant);
      eeValidTo: aEvent.ValidTo := CronInstantUsToDateTime(cInstant - cSecond);
      eePlan: aEvent.EventPlan := '5 2 29 11 * 2026';
      eeExceptPlan: aEvent.ExceptPlan := '0 2 * * *';
      eeDialect: aEvent.Dialect := cdStandard;
      eeTimeZone: aEvent.TimeZoneId := 'UTC+01';
      eeCrashPolicy:
        begin
          aEvent.CrashPolicy := cpSkip;
          aEvent.CrashPolicy := cpRerun;
        end;
    end;
  end else begin
    case aEdit of
      eeWeekdays: aEvent.WeekdaysOnly := aEvent.WeekdaysOnly;
      eeBlackoutStart: aEvent.BlackoutStartTime := aEvent.BlackoutStartTime;
      eeBlackoutEnd: aEvent.BlackoutEndTime := aEvent.BlackoutEndTime;
      eeDates: aEvent.ExcludedDatesCsv := aEvent.ExcludedDatesCsv;
      eeHoliday: aEvent.HolidayCalendar := aEvent.HolidayCalendar;
      eeValidFrom: aEvent.ValidFrom := aEvent.ValidFrom;
      eeValidTo: aEvent.ValidTo := aEvent.ValidTo;
      eePlan: aEvent.EventPlan := aEvent.EventPlan;
      eeExceptPlan: aEvent.ExceptPlan := aEvent.ExceptPlan;
      eeDialect: aEvent.Dialect := aEvent.Dialect;
      eeTimeZone: aEvent.TimeZoneId := aEvent.TimeZoneId;
      eeCrashPolicy: aEvent.CrashPolicy := aEvent.CrashPolicy;
    end;
  end;
end;

procedure TTestSharedJobs.ExhaustedEditsKeepDormantSchedulesDormant;
type
  TProvenance = (epInstanceExpiry, epScopeExit, epScopeRoundTrip, epHeldLimitRoundTrip,
    epUsedInstanceLimit, epUsedSharedLimitRoundTrip, epStopped, epDisabled, epUnnamed);
const
  cProvenanceNames: array[TProvenance] of string = ('instance expiry', 'scope exit', 'scope round trip',
    'held and refunded limit', 'used instance limit', 'used shared limit round trip', 'Stop',
    'explicit disable', 'unnamed');
  cEditNames: array[TExhaustedEdit] of string = ('none', 'weekdays', 'blackout start', 'blackout end',
    'excluded dates', 'holiday calendar', 'valid from', 'valid to', 'plan', 'except plan',
    'dialect', 'time zone', 'crash policy');
var
  lProvenance: TProvenance;
  lEdit: TExhaustedEdit;
  lChange: Boolean;
  lFailures: string;

  procedure CheckCase;
  var
    lEvent: IMaxCronEvent;
    lHeld, lStateLock: IMaxCronRunLock;
    lObserved: TRecoveryObservations;
    lState: TmaxCronRunState;
    lKey, lPlan, lObservedKey: string;
    lExpectedRuns, lExpireAt: Integer;
    lExpectedStarted, lCallbackUtc: Int64;
    lScope: TmaxCronEventScope;
  begin
    Start;
    try
      lObserved := TRecoveryObservations.Create(fFake);
      fA.RunCoordinator := lObserved;
      lKey := cKey;
      if lProvenance = epUnnamed then lKey := '';
      lPlan := '0 2 30 11 * 2026 0 0';
      if lProvenance = epHeldLimitRoundTrip then lPlan := '0 2 30 11 * 2026 0 1';
      lExpireAt := 0;
      if lProvenance in [epUsedInstanceLimit, epUsedSharedLimitRoundTrip] then
      begin
        lPlan := '0 2 * * * 2026 0 1';
        lExpireAt := cDay;
      end;
      if lEdit = eeDialect then lPlan := cPlan;
      lScope := esShared;
      if lProvenance in [epInstanceExpiry, epUsedInstanceLimit, epUnnamed] then lScope := esInstance;
      lEvent := fA.Add(lKey);
      lEvent.TimeZoneId := 'UTC';
      lEvent.EventPlan := lPlan;
      if lEdit = eeDialect then lEvent.ValidTo := CronInstantUsToDateTime(cInstant + cSecond);
      lEvent.InvokeMode := imMainThread;
      lEvent.Scope := lScope;
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          lCallbackUtc := fUtcUs;
          RecordRun(aSender);
        end;
      lEvent.Run;
      Assert.IsTrue(lEvent.Enabled, 'fixture begins active');
      Tick(fA, -1);

      lExpectedRuns := 1;
      lCallbackUtc := 0;
      if lProvenance in [epHeldLimitRoundTrip, epStopped, epDisabled] then
      begin
        lExpectedRuns := 0;
        fFake.Seed(lKey, cInstant, 0);
        lHeld := fFake.TryLock(lKey);
        Assert.IsTrue(lHeld <> nil, 'peer holds the scheduled instant');
      end;
      Tick(fA, 0);
      if lExpireAt <> 0 then Tick(fA, lExpireAt);
      Assert.IsFalse(lEvent.Enabled, 'fixture reaches expiry');
      Assert.AreEqual(lExpectedRuns, Integer(Length(fRuns)), 'callback count at expiry');
      Assert.AreEqual<UInt64>(UInt64(lExpectedRuns), lEvent.NumOfExecutionsPerformed, 'local count at expiry');
      Assert.AreEqual<Int64>(Int64(lExpectedRuns) * cInstant, lCallbackUtc, 'callback clock at expiry');
      if lExpectedRuns <> 0 then AssertRun(0, lEvent, cInstant, 1);

      if lProvenance in [epScopeExit, epScopeRoundTrip, epHeldLimitRoundTrip, epUsedSharedLimitRoundTrip] then
        lEvent.Scope := esInstance;
      if lProvenance <> epScopeExit then lEvent.Scope := esShared;
      if lProvenance = epStopped then lEvent.Stop;
      if lProvenance = epDisabled then lEvent.Enabled := False;
      lHeld := nil;
      lExpectedStarted := cInstant + Int64(lExpireAt) * cSecond;
      fFake.Seed(lKey, lExpectedStarted, 0);
      lObserved.Reset;
      EditExhaustedEvent(lEvent, lEdit, lChange);
      // Exercise exclusion retry after the previous configuration changed eligibility inputs.
      if lEdit > eeHoliday then
        lEvent.WeekdaysOnly := lEvent.WeekdaysOnly;
      Assert.IsFalse(lEvent.Enabled, 'edit finds no future due');
      Tick(fA, lExpireAt + 31);

      lStateLock := fFake.TryLock(lKey);
      Assert.IsTrue(lStateLock <> nil, 'peer state available for observation');
      Assert.IsTrue(lStateLock.ReadState(lState) = srValid, 'peer state remains valid');
      Assert.IsFalse(lEvent.Enabled, 'schedule remains dormant after the recovery check');
      lObservedKey := '';
      if Length(lObserved.Keys) > 0 then lObservedKey := lObserved.Keys[0];
      Assert.AreEqual(0, Integer(Length(lObserved.Keys)), Format(
        'dormant recovery lock calls, first key "%s", writes %d, started %d, completed %d, callbacks %d, clock %d, local count %d',
        [lObservedKey, Length(lObserved.Writes),
         lState.StartedUtcUs, lState.CompletedUtcUs, Length(fRuns), lCallbackUtc, lEvent.NumOfExecutionsPerformed]));
      Assert.AreEqual(0, Integer(Length(lObserved.Writes)), 'dormant edits never write peer state');
      Assert.AreEqual<Int64>(lExpectedStarted, lState.StartedUtcUs, 'peer started unchanged');
      Assert.AreEqual<Int64>(0, lState.CompletedUtcUs, 'orphan stays unfinished');
      Assert.AreEqual(lExpectedRuns, Integer(Length(fRuns)), 'edit and recovery check admit no callback');
      Assert.AreEqual<Int64>(Int64(lExpectedRuns) * cInstant, lCallbackUtc, 'callback clock unchanged');
      Assert.AreEqual<UInt64>(UInt64(lExpectedRuns), lEvent.NumOfExecutionsPerformed, 'local count unchanged');
      Assert.AreEqual(0, fErrors, 'no coordination errors');
    finally
      lHeld := nil;
      lStateLock := nil;
      Finish;
    end;
  end;

begin
  lFailures := '';
  for lProvenance := Low(TProvenance) to High(TProvenance) do
    for lEdit := Low(TExhaustedEdit) to High(TExhaustedEdit) do
      for lChange := False to True do
      begin
        // The standard dialect has no execution-limit field.
        if (lEdit = eeDialect) and
          (lProvenance in [epHeldLimitRoundTrip, epUsedInstanceLimit, epUsedSharedLimitRoundTrip]) then Continue;
        if (lEdit = eeNone) and lChange then Continue;
        try
          CheckCase;
        except
          on E: Exception do
            lFailures := lFailures + Format('%s / %s / changed %d: %s',
              [cProvenanceNames[lProvenance], cEditNames[lEdit], Ord(lChange), string(E.Message)]) + sLineBreak;
        end;
      end;
  Assert.AreEqual('', lFailures);
end;

procedure TTestSharedJobs.ExhaustedEditsPreserveSharedRecovery;
type
  TRecoveryPath = (erOwnInstant, erHeldUnlimited, erHeldLimit, erRun, erEnable, erPause, erSkip);
const
  cPaths: array[TRecoveryPath] of string = ('own instant', 'held unlimited', 'held limit 1',
    'explicit Run', 'explicit enable', 'paused then resumed', 'cpSkip then cpRerun');
var
  lPath: TRecoveryPath;
  lFailures: string;

  procedure CheckCase;
  var
    lEvent: IMaxCronEvent;
    lHeld: IMaxCronRunLock;
    lObserved: TRecoveryObservations;
    lPlan, lKey: string;
    lCallbackUtc: Int64;
    lWakeAt: Integer;
  begin
    Start;
    try
      lObserved := TRecoveryObservations.Create(fFake);
      fA.RunCoordinator := lObserved;
      lPlan := '0 2 30 11 * 2026 0 0';
      if lPath = erHeldLimit then lPlan := '0 2 30 11 * 2026 0 1';
      lEvent := AddEvent(fA, lPlan);
      lEvent.OnScheduleEvent := nil;
      lCallbackUtc := 0;
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          lCallbackUtc := fUtcUs;
          RecordRun(aSender);
        end;
      lEvent.Run;
      Assert.IsTrue(lEvent.Enabled);
      Tick(fA, -1);
      lObserved.Reset;
      fFake.Seed(cKey, cInstant, 0);
      lWakeAt := 0;
      if lPath <> erOwnInstant then
      begin
        lHeld := fFake.TryLock(cKey);
        Assert.IsTrue(lHeld <> nil);
        Tick(fA, 0);
        Assert.IsFalse(lEvent.Enabled, 'peer-held final occurrence exhausts plan');
        Assert.AreEqual(0, Integer(Length(fRuns)));
        Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed, 'peer-held slot is refunded');
        lHeld := nil;
        lObserved.Reset;
        if lPath in [erRun, erEnable] then
        begin
          lEvent.Scope := esInstance;
          lEvent.Scope := esShared;
        end;
        lEvent.BlackoutEndTime := 1 / 24;
        Assert.IsFalse(lEvent.Enabled, 'changed exclusion finds no future due');
        if lPath = erPause then Assert.IsTrue(lEvent.Pause);
        if lPath = erSkip then lEvent.CrashPolicy := cpSkip;
        lWakeAt := 31;
        if lPath in [erRun, erEnable, erPause, erSkip] then
        begin
          Tick(fA, lWakeAt);
          Assert.AreEqual(0, Integer(Length(lObserved.Keys)), 'gated check leaves the peer alone');
          Assert.AreEqual(0, Integer(Length(lObserved.Writes)));
          Assert.AreEqual(0, Integer(Length(fRuns)));
          Assert.AreEqual<Int64>(0, lCallbackUtc);
          AssertState(fFake, cInstant, 0);
          case lPath of
            erRun: lEvent.Run;
            erEnable: lEvent.Enabled := True;
            erPause: Assert.IsTrue(lEvent.Resume);
            erSkip: lEvent.CrashPolicy := cpRerun;
          end;
          lWakeAt := 62;
        end;
      end;

      Tick(fA, lWakeAt);
      Assert.IsFalse(lEvent.Enabled);
      Assert.AreEqual(2 - Ord(lPath = erOwnInstant), Integer(Length(lObserved.Keys)), 'recovery claim and optional probe');
      for lKey in lObserved.Keys do
        Assert.AreEqual(cKey, lKey, 'every recovery lock uses the event key');
      Assert.AreEqual(2, Integer(Length(lObserved.Writes)), 'exactly one start and completion');
      Assert.AreEqual<Int64>(cInstant, lObserved.Writes[0].StartedUtcUs);
      Assert.AreEqual<Int64>(0, lObserved.Writes[0].CompletedUtcUs);
      Assert.AreEqual<Int64>(cInstant, lObserved.Writes[1].StartedUtcUs);
      Assert.AreEqual<Int64>(cInstant, lObserved.Writes[1].CompletedUtcUs);
      AssertState(fFake, cInstant, cInstant);
      Assert.AreEqual(1, Integer(Length(fRuns)));
      AssertRun(0, lEvent, cInstant, 1);
      Assert.AreEqual<Int64>(cInstant + Int64(lWakeAt) * cSecond, lCallbackUtc, 'callback clock');
      Assert.AreEqual<UInt64>(UInt64(Ord(lPath = erOwnInstant)), lEvent.NumOfExecutionsPerformed,
        'only recovery at its own scheduled instant consumes a local slot');
      Assert.AreEqual(0, fErrors);
    finally
      lHeld := nil;
      Finish;
    end;
  end;

begin
  lFailures := '';
  for lPath := Low(TRecoveryPath) to High(TRecoveryPath) do
    try
      CheckCase;
    except
      on E: Exception do
        lFailures := lFailures + cPaths[lPath] + ': ' + string(E.Message) + sLineBreak;
    end;
  Assert.AreEqual('', lFailures);
end;

procedure TTestSharedJobs.CheckRearmedRecoveryIdentity(const aName: string);
var
  lEvent: IMaxCronEvent;
  lObserved: TRecoveryObservations;
  lCallbackUtc: Int64;
  lInactiveNext: TDateTime;
  lExpectedProbes: Integer;
begin
  Start;
  try
    lObserved := TRecoveryObservations.Create(fFake);
    fA.RunCoordinator := lObserved;
    lEvent := fA.Add(aName);
    lEvent.EventPlan := '0,1 2 30 11 * 2026';
    lEvent.TimeZoneId := 'UTC';
    lEvent.InvokeMode := imMainThread;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lCallbackUtc := fUtcUs;
        RecordRun(aSender);
      end;
    lEvent.BlackoutStartTime := (2 * 60 + 1) / 1440;
    lEvent.BlackoutEndTime := (2 * 60 + 2) / 1440;
    lEvent.Run;
    Tick(fA, -1);
    Tick(fA, 0);
    Assert.IsFalse(lEvent.Enabled, 'blackout excludes the remaining finite due');
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant, 1);
    Assert.AreEqual<Int64>(cInstant, lCallbackUtc);
    lEvent.Scope := esShared;
    lInactiveNext := lEvent.NextSchedule;
    lObserved.Reset;
    lEvent.BlackoutEndTime := lEvent.BlackoutStartTime;
    Assert.AreEqual(aName <> '', lEvent.Enabled, 'only a named shared event rearms for a real due');

    Tick(fA, 31);
    lExpectedProbes := Ord(aName <> '');
    Assert.AreEqual(lExpectedProbes, Integer(Length(lObserved.Keys)), 'periodic recovery requires a nonempty key');
    if lExpectedProbes <> 0 then Assert.AreEqual(aName, lObserved.Keys[0]);
    Assert.AreEqual(0, Integer(Length(lObserved.Writes)));
    Assert.AreEqual(1, Integer(Length(fRuns)));
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
    Assert.AreEqual(0, fErrors);

    if aName <> '' then
    begin
      lObserved.Reset;
      Tick(fA, 60);
      Assert.IsFalse(lEvent.Enabled);
      Assert.AreEqual(1, Integer(Length(lObserved.Keys)), 'rearmed due is claimed once');
      Assert.AreEqual(aName, lObserved.Keys[0]);
      Assert.AreEqual(2, Integer(Length(lObserved.Writes)));
      AssertState(fFake, cInstant + 60 * cSecond, cInstant + 60 * cSecond);
      Assert.AreEqual(2, Integer(Length(fRuns)));
      AssertRun(1, lEvent, cInstant + 60 * cSecond, 1);
      Assert.AreEqual<Int64>(cInstant + 60 * cSecond, lCallbackUtc);
      Assert.AreEqual<UInt64>(2, lEvent.NumOfExecutionsPerformed);
      Assert.AreEqual(0, fErrors);
    end else begin
      Tick(fA, 60);
      Assert.IsFalse(lEvent.Enabled);
      Assert.AreEqual<TDateTime>(lInactiveNext, lEvent.NextSchedule);
      Assert.AreEqual(0, Integer(Length(lObserved.Keys)), 'unnamed shared events never claim a due');
      Assert.AreEqual(0, Integer(Length(lObserved.Writes)));
      Assert.AreEqual(1, Integer(Length(fRuns)));
      Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
      Assert.AreEqual(0, fErrors);
    end;
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.ExclusionSearchCanRearm;
begin
  CheckRearmedRecoveryIdentity(cKey);
end;

procedure TTestSharedJobs.UnnamedRearmedScheduleDoesNotProbeRecovery;
begin
  CheckRearmedRecoveryIdentity('');
end;


type
  TContinuationProvenance = (bpInstance, bpExit, bpRoundTrip, bpRefunded, bpUsedInstance,
    bpUsedShared, bpStopped, bpDisabled, bpUnnamed, bpShared, bpSkip);
  TContinuationOutcome = (boOneMissing, boTwoMissing, boOneFound, boTwoFound);
  TContinuationEdit = (beWeekdays, beDates, beHoliday, beStart, beEnd);
  TContinuationAction = (baPause, baScope, baNoCoordinator, baLoseCoordinator, baEditAgain,
    baFrom, baTo, baZone, baSpring, baFall, baDayMatch, baPlan, baExcept, baDialect, baRun,
    baEnable, baDisable, baStop, baDelete, baClear, baSkip, baPreview);

function ContinuationDue(const aDay: TDateTime): Int64;
begin
  Result := CronDateTimeToInstantUs(aDay + EncodeTime(2, 0, 0, 0));
end;

function ContinuationDates(const aCount: Integer; out aDue: Int64): string;
var
  lDates: TStringBuilder;
  lDay: TDateTime;
  i: Integer;
begin
  lDates := TStringBuilder.Create;
  try
    // Monday and Wednesday are separated even when weekends are excluded.
    lDay := EncodeDate(2026, 12, 2);
    for i := 1 to aCount do
    begin
      if i <> 1 then lDates.Append(',');
      lDates.Append(FormatDateTime('yyyy-mm-dd', lDay));
      if Odd(i) then lDay := lDay + 5
      else lDay := lDay + 2;
    end;
    aDue := ContinuationDue(lDay);
    Result := lDates.ToString;
  finally
    lDates.Free;
  end;
end;

procedure ApplyContinuationEdit(const aEvent: IMaxCronEvent; const aEdit: Integer; const aChange: Boolean);
begin
  if not aChange then
  begin
    case TContinuationEdit(aEdit) of
      beWeekdays: aEvent.WeekdaysOnly := aEvent.WeekdaysOnly;
      beDates: aEvent.ExcludedDatesCsv := aEvent.ExcludedDatesCsv;
      beHoliday: aEvent.HolidayCalendar := aEvent.HolidayCalendar;
      beStart: aEvent.BlackoutStartTime := aEvent.BlackoutStartTime;
      beEnd: aEvent.BlackoutEndTime := aEvent.BlackoutEndTime;
    end;
    Exit;
  end;
  case TContinuationEdit(aEdit) of
    beWeekdays: aEvent.WeekdaysOnly := True;
    beDates:
      if aEvent.ExcludedDatesCsv = '' then aEvent.ExcludedDatesCsv := '2026-12-01'
      else aEvent.ExcludedDatesCsv := aEvent.ExcludedDatesCsv + ',2026-12-01';
    beHoliday: aEvent.HolidayCalendar := TMaxCronHolidays.FromRules('continuation edit',
      [TMaxCronHolidayRule.OneOff(2026, 12, 1, 'Excluded Tuesday')]);
    beStart: aEvent.BlackoutStartTime := 0.5 / 24;
    beEnd:
      if aEvent.BlackoutEndTime > 2 / 24 then aEvent.BlackoutEndTime := 3.5 / 24
      else aEvent.BlackoutEndTime := 1.5 / 24;
  end;
end;

function TTestSharedJobs.BeginContinuation(const aProvenance, aOutcome: Integer; const aZone, aDates: string;
  out aKey: string; const aUseStandardPlan: Boolean): IMaxCronEvent;
var
  lPlan: string;
  lHeld: IMaxCronRunLock;
  lProvenance: TContinuationProvenance;
  lOutcome: TContinuationOutcome;
  lHour: Integer;
begin
  lProvenance := TContinuationProvenance(aProvenance);
  lOutcome := TContinuationOutcome(aOutcome);
  aKey := cKey;
  if lProvenance = bpUnnamed then aKey := '';
  lHour := 2;
  if (aZone = 'UTC+01') or (aZone = 'Europe/Warsaw') then lHour := 3;
  case lOutcome of
    boOneMissing: lPlan := Format('0 %d * * * 2026-2039', [lHour]);
    boTwoMissing: lPlan := Format('0 %d * * * 2026-2055', [lHour]);
  else
    lPlan := Format('0 %d * * 1,3 2026-2120', [lHour]);
  end;
  if aUseStandardPlan then lPlan := Format('0 %d * * 1,3', [lHour]);
  if lProvenance in [bpRefunded, bpUsedInstance, bpUsedShared] then lPlan := lPlan + ' 0 1';
  Result := fA.Add(aKey);
  Result.TimeZoneId := aZone;
  Result.EventPlan := lPlan;
  Result.ValidTo := CronInstantUsToDateTime(cInstant);
  Result.OnScheduleEvent := RecordRun;
  Result.InvokeMode := imMainThread;
  if lProvenance = bpSkip then Result.CrashPolicy := cpSkip;
  if not (lProvenance in [bpInstance, bpUsedInstance, bpUnnamed]) then Result.Scope := esShared;
  if lProvenance in [bpExit, bpRoundTrip, bpRefunded, bpStopped, bpDisabled, bpShared, bpSkip] then
  begin
    fFake.Seed(aKey, cInstant, 0);
    lHeld := fFake.TryLock(aKey);
    Assert.IsTrue(lHeld <> nil, 'peer holds initial due');
  end;
  Result.Run;
  Tick(fA, -1);
  Tick(fA, 0);
  Assert.IsFalse(Result.Enabled, 'fixture exhausted at the initial due');
  Result.BlackoutStartTime := 1 / 24;
  Result.BlackoutEndTime := 1 / 24;
  if lOutcome in [boOneMissing, boTwoMissing] then Result.BlackoutEndTime := 5 / 24
  else Result.ExcludedDatesCsv := aDates;
  Result.ValidTo := 0;
  if lProvenance in [bpExit, bpRoundTrip, bpRefunded, bpUsedShared] then Result.Scope := esInstance;
  if lProvenance <> bpExit then Result.Scope := esShared;
  if lProvenance = bpStopped then Result.Stop;
  if lProvenance = bpDisabled then Result.Enabled := False;
  lHeld := nil;
  fFake.Seed(aKey, cInstant, 0);
end;

procedure TraceContinuation(const aText: string);
var
  lPath: string;
  lTrace: TextFile;
begin
  lPath := GetTestEnvironmentVariable('MAXCRON_CRON143_TRACE');
  if lPath = '' then Exit;
  AssignFile(lTrace, lPath);
  if FileExists(lPath) then Append(lTrace)
  else Rewrite(lTrace);
  try
    Writeln(lTrace, aText);
  finally
    CloseFile(lTrace);
  end;
end;

function ContinuationSnapshot(const aEvent: IMaxCronEvent): string;
begin
  Result := Format('%d,%d,%d', [Ord(aEvent.Enabled), CronDateTimeToInstantUs(aEvent.NextSchedule),
    aEvent.NumOfExecutionsPerformed]);
end;

function ContinuationObservation(const aKeys: TArray<string>; const aWrites: TArray<TMaxCronRunState>;
  const aRuns: TArray<TMaxCronRunInfo>): string;
var
  lKey: string;
  lRun: TMaxCronRunInfo;
  lWrite: TMaxCronRunState;
begin
  Result := Format('%d/%d/%d', [Length(aKeys), Length(aWrites), Length(aRuns)]);
  for lKey in aKeys do Result := Result + '/"' + lKey + '"';
  for lWrite in aWrites do Result := Result + Format('/%d,%d', [lWrite.StartedUtcUs, lWrite.CompletedUtcUs]);
  for lRun in aRuns do Result := Result + Format('/%d,%d,%d',
    [CronDateTimeToInstantUs(lRun.ScheduledUtc), lRun.Attempt, Ord(lRun.Kind)]);
end;

procedure TTestSharedJobs.CheckContinuationRow(const aProvenance, aOutcome, aEdit: Integer;
  const aChange: Boolean; const aZone, aDates: string; const aDue: Int64; const aRoute: string;
  const aEditInInstance: Boolean);
var
  lEvent: IMaxCronEvent;
  lObserved: TRecoveryObservations;
  lKey, lEdit, lMid, lResolve, lBeforeDue, lBeforeObservations: string;
  lStarted, lCompleted: Int64;
  lState: TmaxCronRunState;
  lLock: IMaxCronRunLock;
  lLocal, lRecovery, lOrdinary, lBeforeLocks, lBeforeWrites, lExpectedLocks: Integer;
  lPendingDue, lRealDue: Boolean;
  lOutcome: TContinuationOutcome;
  lProvenance: TContinuationProvenance;
  lEditEnabled, lMidEnabled, lResolved: Boolean;
  lBeforeEditNext, lEditNext, lMidNext, lResolvedNext, lCheckpoint, lAfterEdit, lAfterMid: TDateTime;
begin
  Start;
  try
    lOutcome := TContinuationOutcome(aOutcome);
    lProvenance := TContinuationProvenance(aProvenance);
    lObserved := TRecoveryObservations.Create(fFake);
    fA.RunCoordinator := lObserved;
    lEvent := BeginContinuation(aProvenance, aOutcome, aZone, aDates, lKey);
    lLocal := Length(fRuns);
    lPendingDue := (lOutcome in [boOneFound, boTwoFound]) and
      not (lProvenance in [bpUsedInstance, bpUsedShared, bpStopped, bpDisabled, bpUnnamed]);
    lRecovery := Ord(lProvenance = bpShared);
    lObserved.Reset;
    lCheckpoint := 0;
    lAfterEdit := 0;
    lAfterMid := 0;
    if lKey <> '' then lCheckpoint := Save(fA).CompletedThrough;
    if aEditInInstance then lEvent.Scope := esInstance;
    lBeforeEditNext := lEvent.NextSchedule;
    ApplyContinuationEdit(lEvent, aEdit, aChange);
    if aEditInInstance then lEvent.Scope := esShared;
    lEdit := ContinuationSnapshot(lEvent);
    lEditEnabled := lEvent.Enabled;
    lEditNext := lEvent.NextSchedule;
    if lKey <> '' then lAfterEdit := Save(fA).CompletedThrough;
    // The full recovery cadence elapses while the second chunk is still pending.
    if (lOutcome = boOneFound) and (lRecovery = 0) then Tick(fA, 5)
    else Tick(fA, 35);
    lMid := ContinuationSnapshot(lEvent);
    lMidEnabled := lEvent.Enabled;
    lMidNext := lEvent.NextSchedule;
    if lKey <> '' then lAfterMid := Save(fA).CompletedThrough;
    if lOutcome = boOneFound then
    begin
      if lRecovery = 0 then Tick(fA, 6);
    end else begin
      Tick(fA, 36);
      Tick(fA, 37);
    end;
    if (lKey = '') and (aDue > 0) then Tick(fA, 68);
    lResolve := ContinuationSnapshot(lEvent);
    lResolved := lEvent.Enabled;
    lResolvedNext := lEvent.NextSchedule;
    lExpectedLocks := 2 * lRecovery;
    lBeforeLocks := Length(lObserved.Keys);
    lBeforeWrites := Length(lObserved.Writes);
    lOrdinary := 0;
    lRealDue := lPendingDue and (aDue > 0) and (lKey <> '');
    lBeforeDue := Format('%d,%d,%d', [Length(lObserved.Keys), Length(lObserved.Writes), Length(fRuns)]);
    lBeforeObservations := ContinuationObservation(lObserved.Keys, lObserved.Writes, fRuns);
    lLock := fFake.TryLock(lKey);
    Assert.IsTrue(lLock <> nil, 'shared lock released');
    Assert.AreEqual(Ord(srValid), Ord(lLock.ReadState(lState)));
    lStarted := lState.StartedUtcUs;
    lCompleted := lState.CompletedUtcUs;
    lLock := nil;
    if lRealDue then
    begin
      // Simulate the peer settling its orphan before the new scheduled occurrence.
      if lRecovery = 0 then fFake.Seed(lKey, cInstant, cInstant);
      lOrdinary := 1;
    end;
    if (lRealDue and lResolved) or ((lKey = '') and (aDue > 0)) then
    begin
      fUtcUs := aDue;
      fMonoUs := cMonoBase + aDue - cInstant;
      fA.TickAtUtcUs(fUtcUs);
    end;
    if lKey = '' then
    begin
      Assert.IsFalse(lEvent.Enabled, 'unnamed shared event stays disabled at the due');
      Assert.AreEqual(0, Integer(Length(lObserved.Keys)), 'unnamed event does not claim shared work');
    end;

      TraceContinuation(Format('CRON143 ROW %d/%d/%d/%d/%s%s edit=%s mid=%s resolve=%s before=%s ' +
        'beforeTrace=%s final=%s observed=%s state=%d,%d errors=%d',
        [aProvenance, aOutcome, aEdit, Ord(aChange), aZone, aRoute, lEdit, lMid, lResolve,
        lBeforeDue, lBeforeObservations, ContinuationSnapshot(lEvent),
        ContinuationObservation(lObserved.Keys, lObserved.Writes, fRuns), lStarted, lCompleted, fErrors]));
    Assert.IsFalse(lEditEnabled, 'exclusion edit must not activate a retry cursor');
    Assert.AreEqual<TDateTime>(lCheckpoint, lAfterEdit, 'unresolved edit must not advance the checkpoint');
    if not lMidEnabled then
      Assert.AreEqual<TDateTime>(lCheckpoint, lAfterMid, 'unresolved retry must not advance the checkpoint');
    if (lProvenance = bpUnnamed) and not aEditInInstance then
      Assert.AreEqual<TDateTime>(lBeforeEditNext, lEditNext, 'ineligible edit leaves the previous marker intact')
    else if not (lProvenance in [bpUsedInstance, bpUsedShared, bpStopped, bpDisabled]) then
      Assert.AreEqual<TDateTime>(0, lEditNext, 'a private retry has no public marker');
    if lOutcome = boTwoFound then
    begin
      Assert.IsFalse(lMidEnabled, 'the first retry is still speculative');
      if lPendingDue then Assert.AreEqual<TDateTime>(0, lMidNext);
    end;
    Assert.AreEqual(lPendingDue, lResolved, 'resolution installs only a concrete due');
    if lPendingDue then Assert.AreEqual<TDateTime>(CronInstantUsToDateTime(aDue), lResolvedNext);
    Assert.AreEqual<Int64>(cInstant, lStarted, 'speculative edit leaves durable started instant');
    Assert.AreEqual<Int64>(lRecovery * cInstant, lCompleted, 'orphan completion before real due');
    Assert.AreEqual(lExpectedLocks, lBeforeLocks, 'lock count before real due');
    Assert.AreEqual(2 * lRecovery, lBeforeWrites, 'write count before real due');
    if lRecovery <> 0 then
    begin
      Assert.AreEqual(cKey, lObserved.Keys[0]);
      Assert.AreEqual(cKey, lObserved.Keys[1]);
    end;
    Assert.AreEqual(2 * (lRecovery + lOrdinary * Ord(lEvent.Scope = esShared)),
      Integer(Length(lObserved.Writes)), 'only recovery and an ordinary due may write');
    Assert.AreEqual(lLocal + lRecovery + lOrdinary, Integer(Length(fRuns)), 'callback count');
    if lRecovery <> 0 then AssertRun(lLocal, lEvent, cInstant, 1);
    if lOrdinary <> 0 then AssertRun(lLocal + lRecovery, lEvent, aDue, 1);
    Assert.AreEqual<UInt64>(UInt64(lLocal + lOrdinary), lEvent.NumOfExecutionsPerformed, 'local count');
    Assert.AreEqual(0, fErrors);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.ExhaustedContinuationRespectsSharedActivation;
var
  lProvenance: TContinuationProvenance;
  lOutcome: TContinuationOutcome;
  lEdit: TContinuationEdit;
  lChange: Boolean;
  lDates, lFailures: string;
  lDue: Int64;
begin
  for lOutcome := Low(TContinuationOutcome) to High(TContinuationOutcome) do
  begin
    lDates := '';
    lDue := 0;
    if lOutcome = boOneFound then lDates := ContinuationDates(4290, lDue);
    if lOutcome = boTwoFound then lDates := ContinuationDates(8260, lDue);
    for lProvenance := Low(TContinuationProvenance) to High(TContinuationProvenance) do
      for lEdit := Low(TContinuationEdit) to High(TContinuationEdit) do
        for lChange := False to True do
          try
            CheckContinuationRow(Ord(lProvenance), Ord(lOutcome), Ord(lEdit), lChange, 'UTC', lDates, lDue);
          except
            on E: Exception do lFailures := lFailures +
              Format('%d/%d/%d/%d %s', [Ord(lProvenance), Ord(lOutcome), Ord(lEdit), Ord(lChange),
                string(E.Message)]) + sLineBreak;
          end;
    if lOutcome in [boOneFound, boTwoFound] then
      CheckContinuationRow(Ord(bpUnnamed), Ord(lOutcome), Ord(beWeekdays), False,
        'UTC', lDates, lDue, '/scope-during-rearm', True);
  end;
  Assert.AreEqual('', lFailures);
end;

procedure TTestSharedJobs.ContinuationEngineAndSearchVariantParity;
const
  cEngines: array[0..3] of string = ('scan', 'heap', 'shadow', 'auto');
  cZones: array[0..3] of string = ('UTC', 'LOCAL', 'UTC+01', 'Europe/Warsaw');
var
  lEngine, lZone, lDates, lFailures: string;
  lEnvironment: TTestEnvSnapshot;
  lFastPath: Boolean;
  lOutcome: TContinuationOutcome;
  lProvenance: TContinuationProvenance;
  lDue: Int64;
begin
  lEnvironment := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    for lEngine in cEngines do
    begin
      SetTestEnvironmentVariable('MAXCRON_ENGINE', lEngine);
      for lFastPath := False to True do
      begin
        SetMaxCronNamedFastPathForTests(lFastPath);
        for lZone in cZones do
          for lOutcome := Low(TContinuationOutcome) to High(TContinuationOutcome) do
          begin
            lDates := '';
            lDue := 0;
            if lOutcome = boOneFound then lDates := ContinuationDates(4290, lDue);
            if lOutcome = boTwoFound then lDates := ContinuationDates(8260, lDue);
            for lProvenance := bpExit to bpShared do
              if lProvenance in [bpExit, bpShared] then
                try
                  CheckContinuationRow(Ord(lProvenance), Ord(lOutcome), Ord(beWeekdays), False,
                    lZone, lDates, lDue, Format('/%s/%d', [lEngine, Ord(lFastPath)]));
                except
                  on E: Exception do lFailures := lFailures + Format('%s/%d/%s/%d/%d %s',
                    [lEngine, Ord(lFastPath), lZone, Ord(lOutcome), Ord(lProvenance),
                      string(E.Message)]) + sLineBreak;
                end;
          end;
      end;
    end;
  finally
    RestoreTestEnvironmentVariable(lEnvironment);
    SetMaxCronNamedFastPathForTests(True);
  end;
  Assert.AreEqual('', lFailures);
end;

procedure TTestSharedJobs.ContinuationPendingEditsAndInvalidations;
var
  lAction: TContinuationAction;
  lProvenance: TContinuationProvenance;
  lFailures: string;
  lUseRun: Boolean;

  procedure CheckActivePause;
  var
    lEvent: IMaxCronEvent;
    lKey, lDates, lBefore, lPaused, lAfter: string;
    lDue: Int64;
  begin
    Start;
    try
      lDates := ContinuationDates(8260, lDue);
      lEvent := BeginContinuation(Ord(bpExit), Ord(boTwoFound), 'UTC', lDates, lKey);
      if lUseRun then lEvent.Run
      else lEvent.Enabled := True;
      lBefore := ContinuationSnapshot(lEvent);
      Assert.IsTrue(lEvent.Enabled);
      Assert.AreEqual<TDateTime>(CronInstantUsToDateTime(cInstant + cSecond), lEvent.NextSchedule);
      Assert.IsTrue(lEvent.Pause);
      Tick(fA, 5);
      lPaused := ContinuationSnapshot(lEvent);
      Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule);
      Assert.IsTrue(lEvent.Resume);
      lAfter := ContinuationSnapshot(lEvent);
      Assert.AreEqual<TDateTime>(CronInstantUsToDateTime(cInstant + 6 * cSecond), lEvent.NextSchedule);
      Tick(fA, 6);
      Tick(fA, 7);
      TraceContinuation(Format('CRON143 ACTIVE %d edit=%s paused=%s resumed=%s final=%s errors=%d',
        [Ord(lUseRun), lBefore, lPaused, lAfter, ContinuationSnapshot(lEvent), fErrors]));
      Assert.AreEqual<TDateTime>(CronInstantUsToDateTime(lDue), lEvent.NextSchedule);
      Assert.AreEqual(0, Integer(Length(fRuns)));
    finally
      Finish;
    end;
  end;

  procedure CheckCase;
  var
    lEvent: IMaxCronEvent;
    lObserved: TRecoveryObservations;
    lCoordinator: IMaxCronRunCoordinator;
    lKey, lDates, lEdit, lResult: string;
    lDue: Int64;
    lPause, lResume, lExpectedEnabled: Boolean;
    lExpectedWrites: Integer;
  begin
    Start;
    try
      lDates := ContinuationDates(8260, lDue);
      lObserved := TRecoveryObservations.Create(fFake);
      lCoordinator := lObserved;
      fA.RunCoordinator := lCoordinator;
      lEvent := BeginContinuation(Ord(lProvenance), Ord(boTwoFound), 'UTC', lDates, lKey, lAction = baDialect);
      lEvent.WeekdaysOnly := lEvent.WeekdaysOnly;
      lEdit := ContinuationSnapshot(lEvent);
      lObserved.Reset;
      lExpectedEnabled := False;
      lPause := False;
      lResume := False;
      lResult := '';
      case lAction of
        baPause:
          begin
            lPause := lEvent.Pause;
            Tick(fA, 35);
            if lPause then
            begin
              Assert.AreEqual(0, Integer(Length(lObserved.Keys)), 'pause suppresses shared recovery');
            end;
            lResume := lEvent.Resume;
            lExpectedEnabled := True;
          end;
        baScope:
          begin
            lEvent.Scope := esInstance;
            lEvent.Scope := esShared;
            lExpectedEnabled := True;
          end;
        baNoCoordinator:
          begin
            lEvent.Scope := esInstance;
            fA.RunCoordinator := nil;
            lEvent.Scope := esShared;
          end;
        baLoseCoordinator: fA.RunCoordinator := nil;
        baEditAgain:
          begin
            lEvent.ExcludedDatesCsv := '';
            lExpectedEnabled := True;
          end;
        baFrom: lEvent.ValidFrom := CronInstantUsToDateTime(cInstant + cSecond);
        baTo: lEvent.ValidTo := CronInstantUsToDateTime(lDue + cSecond);
        baZone: lEvent.TimeZoneId := 'UTC+01';
        baSpring: lEvent.DstSpringPolicy := dspRunAtNextValidTime;
        baFall: lEvent.DstFallPolicy := dfpRunTwice;
        baDayMatch: lEvent.DayMatchMode := dmAnd;
        baPlan: lEvent.EventPlan := '0 2 * * *';
        baExcept: lEvent.ExceptPlan := '0 1 * * *';
        baDialect: lEvent.Dialect := cdStandard;
        baRun:
          begin
            lEvent.Run;
            lExpectedEnabled := True;
          end;
        baEnable:
          begin
            lEvent.Enabled := True;
            lExpectedEnabled := True;
          end;
        baDisable: lEvent.Enabled := False;
        baStop: lEvent.Stop;
        baDelete: fA.Delete(lEvent);
        baClear: fA.Clear;
        baSkip:
          begin
            lEvent.CrashPolicy := cpSkip;
            Tick(fA, 35);
            Assert.AreEqual(0, Integer(Length(lObserved.Writes)), 'cpSkip suppresses pending recovery');
            lEvent.CrashPolicy := cpRerun;
            lExpectedEnabled := True;
          end;
        baPreview:
          begin
            lResult := Format('%d/%d', [Ord(lEvent.RunNow), Length(lEvent.GetUpcomingRuns(1))]);
            lExpectedEnabled := True;
          end;
      end;
      Tick(fA, 37);
      Tick(fA, 38);
      Tick(fA, 39);
      Tick(fA, 40);
      lExpectedWrites := 0;

        TraceContinuation(Format('CRON143 EDIT %d/%d edit=%s pause=%d resume=%d immediate=%s final=%s observed=%s errors=%d',
          [Ord(lProvenance), Ord(lAction), lEdit, Ord(lPause), Ord(lResume), lResult,
            ContinuationSnapshot(lEvent), ContinuationObservation(lObserved.Keys, lObserved.Writes, fRuns), fErrors]));
      if lAction = baPause then
      begin
        Assert.AreEqual(lProvenance = bpShared, lPause, 'pause requires actual activation');
        Assert.AreEqual(lPause, lResume);
      end;
      if lAction = baPreview then Assert.AreEqual('0/0', lResult);
      Assert.AreEqual(lExpectedEnabled, lEvent.Enabled, 'invalidated cursor cannot activate');
      if not lExpectedEnabled and (lAction <> baPlan) then
        Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule);
      if (lProvenance = bpInstance) and
        (lAction in [baNoCoordinator, baLoseCoordinator, baFrom, baTo, baZone, baSpring, baFall,
          baDayMatch, baPlan, baExcept, baDialect, baDisable, baStop, baDelete, baClear]) then
      begin
        Assert.AreEqual(0, Integer(Length(lObserved.Keys)));
        Assert.AreEqual(lExpectedWrites, Integer(Length(lObserved.Writes)));
      end;
      Assert.AreEqual(0, fErrors);
    finally
      Finish;
    end;
  end;

begin
  for lProvenance := bpInstance to bpShared do
    if lProvenance in [bpInstance, bpShared] then
      for lAction := Low(TContinuationAction) to High(TContinuationAction) do
        try
          CheckCase;
        except
          on E: Exception do lFailures := lFailures +
            Format('%d/%d %s', [Ord(lProvenance), Ord(lAction), string(E.Message)]) + sLineBreak;
        end;
  for lUseRun := False to True do
    try
      CheckActivePause;
    except
      on E: Exception do lFailures := lFailures + Format('active pause %d %s',
        [Ord(lUseRun), string(E.Message)]) + sLineBreak;
    end;
  Assert.AreEqual('', lFailures);
end;

procedure TTestSharedJobs.PausedExclusionEditsDoNotRearmExhaustedSharedEvent;
var
  lEvent: IMaxCronEvent;
  lObserved: TRecoveryObservations;
  lCoordinator: IMaxCronRunCoordinator;
  lHeld: IMaxCronRunLock;
  lDates, lKey: string;
  lDue, lNextDue: Int64;
  lInactiveNext, lExpectedNext: TDateTime;
  lMode: Integer;
begin
  // Mode 0: paused exhausted shared event, immediate exclusion edit -> stays disabled on Resume
  // Mode 1: paused exhausted shared event, multi-chunk exclusion edit -> stays disabled on Resume
  // Mode 2: rearm search pending BEFORE Pause, no edit while paused -> resumes and rearms on Resume
  // Mode 3: rearm search pending BEFORE Pause, edited again DURING Pause -> stays disabled on Resume
  for lMode := 0 to 3 do
  begin
    Start;
    try
      lObserved := TRecoveryObservations.Create(fFake);
      lCoordinator := lObserved;
      fA.RunCoordinator := lCoordinator;
      lDates := ContinuationDates(8260, lDue);
      lKey := 'paused-edit-' + IntToStr(lMode);
      lEvent := fA.Add(lKey);
      lEvent.TimeZoneId := 'UTC';
      lEvent.EventPlan := '0 2 * * 1,3 2026-2120';
      lEvent.InvokeMode := imMainThread;
      lEvent.Scope := esShared;
      lEvent.CrashPolicy := cpRerun;
      lEvent.ValidTo := CronInstantUsToDateTime(cInstant);
      lEvent.OnScheduleEvent := RecordRun;
      fFake.Seed(lKey, cInstant, 0);
      lHeld := fFake.TryLock(lKey);
      lEvent.Run;
      Tick(fA, -1);
      Tick(fA, 0);
      lHeld := nil;
      Assert.IsFalse(lEvent.Enabled, Format('mode %d exhausted before edit', [lMode]));
      lEvent.ValidTo := 0;
      lInactiveNext := lEvent.NextSchedule;

      if lMode in [2, 3] then
      begin
        // Start a multi-chunk rearm search before Pause.
        lEvent.ExcludedDatesCsv := lDates;
        Assert.IsFalse(lEvent.Enabled, Format('mode %d pending rearm stays disabled', [lMode]));
        Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule, Format('mode %d pending rearm hides NextSchedule', [lMode]));
      end;

      lObserved.Reset;
      Assert.IsTrue(lEvent.Pause, Format('mode %d Pause succeeds', [lMode]));
      if lMode = 0 then
        lEvent.ExcludedDatesCsv := ''
      else if lMode = 1 then
        lEvent.ExcludedDatesCsv := lDates
      else if lMode = 3 then
        lEvent.ExcludedDatesCsv := '';

      Assert.IsFalse(lEvent.Enabled, Format('mode %d stays disabled while paused', [lMode]));
      Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule, Format('mode %d NextSchedule=0 while paused', [lMode]));

      // While paused, ticks suppress both coordinator recovery and continuation.
      Tick(fA, 35);
      Assert.AreEqual(0, Integer(Length(lObserved.Keys)), Format('mode %d Pause suppresses coordinator probes', [lMode]));
      Assert.AreEqual(0, Integer(Length(fRuns)), Format('mode %d Pause suppresses callbacks', [lMode]));

      Assert.IsTrue(lEvent.Resume, Format('mode %d Resume succeeds', [lMode]));
      // Tick across multiple resolution passes; recovery of the peer orphan at cInstant runs once.
      Tick(fA, 36);
      Tick(fA, 37);
      Tick(fA, 70);

      if lMode = 2 then
      begin
        Assert.IsTrue(lEvent.Enabled, 'already-pending rearm search resumes on Resume');
        Assert.AreEqual<TDateTime>(CronInstantUsToDateTime(lDue), lEvent.NextSchedule,
          'already-pending rearm resolves to expected due');
        Assert.AreEqual(1, Integer(Length(fRuns)), 'orphan recovered once before future due');
        AssertRun(0, lEvent, cInstant, 1);
        fUtcUs := lDue;
        fMonoUs := cMonoBase + lDue - cInstant;
        fA.TickAtUtcUs(fUtcUs);
        Assert.AreEqual(2, Integer(Length(fRuns)), 'rearmed event fires at future due');
        AssertRun(1, lEvent, lDue, 1);
      end else begin
        lExpectedNext := lInactiveNext;
        if lMode = 3 then
          lExpectedNext := 0;
        Assert.IsFalse(lEvent.Enabled, Format('mode %d paused exclusion edit must stay disabled after Resume', [lMode]));
        Assert.AreEqual<TDateTime>(lExpectedNext, lEvent.NextSchedule, Format('mode %d NextSchedule stays intact after Resume', [lMode]));
        // Recovery of the original orphan at cInstant ran once after Resume, no future dues ran.
        Assert.AreEqual(1, Integer(Length(fRuns)), Format('mode %d only original orphan recovered', [lMode]));
        AssertRun(0, lEvent, cInstant, 1);
        lObserved.Reset;
        if lMode = 1 then
          lNextDue := lDue
        else
          lNextDue := cInstant + 2 * cDay * Int64(cSecond);
        fUtcUs := lNextDue;
        fMonoUs := cMonoBase + lNextDue - cInstant;
        fA.TickAtUtcUs(fUtcUs);
        Assert.IsFalse(lEvent.Enabled, Format('mode %d stays disabled at future due', [lMode]));
        Assert.AreEqual<TDateTime>(lExpectedNext, lEvent.NextSchedule, Format('mode %d NextSchedule stays intact at future due', [lMode]));
        Assert.AreEqual(0, Integer(Length(lObserved.Writes)), Format('mode %d no coordinator writes at future due', [lMode]));
        Assert.AreEqual(1, Integer(Length(fRuns)), Format('mode %d no future run after paused edit', [lMode]));
      end;
      Assert.AreEqual(0, fErrors, Format('mode %d no coordination errors', [lMode]));
    finally
      lHeld := nil;
      lEvent := nil;
      Finish;
    end;
  end;
end;

procedure TTestSharedJobs.ContinuationSaveRestoreAndHostRefresh;
var
  lEvent, lRestored: IMaxCronEvent;
  lObserved: TRecoveryObservations;
  lSaved: TMaxCronPersistedEvent;
  lKey, lDates, lFailures, lBefore: string;
  lDue: Int64;
  lReplace, lActive, lIncoherent: Boolean;
  lOutcome: TContinuationOutcome;

  procedure CheckHostRefreshCanFindEarlierDue;
  var
    lWallDue: Int64;
  begin
    Start;
    try
      lEvent := AddEvent(fA, '0 2 * * 1,3 2026-2120 0,1 0', esInstance);
      lEvent.ValidTo := CronInstantUsToDateTime(cInstant);
      lEvent.Run;
      Tick(fA, 0);
      Assert.IsFalse(lEvent.Enabled);
      lEvent.ValidTo := 0;
      lEvent.ValidFrom := CronInstantUsToDateTime(cInstant + Int64(1800) * cSecond);
      lEvent.ExcludedDatesCsv := lDates;
      Assert.IsFalse(lEvent.Enabled, 'early nominal due is outside the initial host validity window');
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('continuation earlier due', TCronFixedZoneSource.Create(3600 * 1000))));
      Tick(fA, 0);
      lWallDue := cInstant + Int64(3601) * cSecond;
      TraceContinuation(Format('CRON143 HOST earlier final=%s errors=%d', [ContinuationSnapshot(lEvent), fErrors]));
      Assert.IsTrue(lEvent.Enabled, 'host refresh must revisit an earlier candidate before the retry wakes');
      Assert.AreEqual<Int64>(lWallDue, CronDateTimeToInstantUs(lEvent.NextSchedule));
      Tick(fA, 1);
      Assert.AreEqual(2, Integer(Length(fRuns)));
      AssertRun(1, lEvent, cInstant + cSecond, 1);
    finally
      Finish;
    end;
  end;

  procedure CheckUnsettledSave;
  var
    lClockReads: Integer;
    lCaptured: Boolean;
    lUnsettled: TMaxCronPersistedEvent;
  begin
    Start;
    try
      lEvent := AddEvent(fA, '0 2 * * 1,3 2026-2120', esInstance);
      lEvent.ValidTo := CronInstantUsToDateTime(cInstant);
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.Run;
      lCaptured := False;
      SetMaxCronBeforeDispatchHook(
        procedure(const aMode: TmaxCronInvokeMode)
        begin
          lEvent.ValidTo := 0;
          lEvent.ExcludedDatesCsv := lDates;
          if lIncoherent then
          begin
            lClockReads := 0;
            SetMaxCronUtcClockHook(
              function: Int64
              begin
                Inc(lClockReads);
                Result := fUtcUs + Ord(Odd(lClockReads)) * cSecond;
              end);
          end;
          try
            lUnsettled := Save(fA);
            lCaptured := True;
          finally
            SetMaxCronUtcClockHook(function: Int64 begin Result := fUtcUs; end);
          end;
        end);
      Tick(fA, 0);
      SetMaxCronBeforeDispatchHook(nil);
      Assert.IsTrue(lCaptured, 'save captured the open execution ticket');
      TraceContinuation(Format('CRON143 TICKET %d saved=%d,%d,%d,%d,%d', [
        Ord(lIncoherent), Ord(lUnsettled.Enabled), Ord(lUnsettled.NextScheduleNeedsResolve),
        CronDateTimeToInstantUs(lUnsettled.NextSchedule), CronDateTimeToInstantUs(lUnsettled.CompletedThrough),
        lUnsettled.NumOfExecutionsPerformed]));
      Assert.IsTrue(lUnsettled.Enabled, 'unsettled execution retains enabled intent');
      Assert.IsFalse(lUnsettled.NextScheduleNeedsResolve, 'restart must replay the ticket before the private cursor');
      Assert.AreEqual<UInt64>(0, lUnsettled.NumOfExecutionsPerformed, 'save excludes the unsettled ticket');
      if lIncoherent then
      begin
        Assert.AreEqual<TDateTime>(0, lUnsettled.CompletedThrough);
        Assert.AreEqual<Int64>(cInstant, CronDateTimeToInstantUs(lUnsettled.NextSchedule), 'legacy fallback due');
      end else
        Assert.AreEqual<Int64>(cInstant - cSecond, CronDateTimeToInstantUs(lUnsettled.CompletedThrough),
          'coherent checkpoint precedes the unfinished occurrence');
      lRestored := Restore(fB, lUnsettled);
      fRuns := nil;
      Tick(fB, 0);
      Assert.AreEqual(1, Integer(Length(fRuns)), 'restart replays the unsettled ticket');
      AssertRun(0, lRestored, cInstant, 1);
      Assert.AreEqual<UInt64>(1, lRestored.NumOfExecutionsPerformed);
    finally
      lRestored := nil;
      Finish;
    end;
  end;

begin
  lDates := ContinuationDates(8260, lDue);
  for lOutcome := boTwoMissing to boTwoFound do
    if lOutcome <> boOneFound then
      for lActive := False to True do
        for lReplace := False to True do
        begin
          Start;
          try
            try
              lObserved := TRecoveryObservations.Create(fFake);
              fA.RunCoordinator := lObserved;
              lEvent := BeginContinuation(Ord(bpExit), Ord(lOutcome), 'UTC', lDates, lKey);
              lObserved.Reset;
              if lActive then lEvent.Run else lEvent.WeekdaysOnly := False;
              lBefore := ContinuationSnapshot(lEvent);
              lSaved := Save(fA);
              lRestored := Restore(fB, lSaved, lReplace);
              Tick(fB, 5);
              SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
                CreateCronZone('continuation host changed', TCronFixedZoneSource.Create(3600 * 1000))));
              Tick(fA, 5);
              Tick(fA, 6);
              Tick(fA, 7);

                TraceContinuation(Format('CRON143 SAVE %d/%d/%d edit=%s saved=%d,%d,%d,%d restored=%s final=%s',
                  [Ord(lOutcome), Ord(lActive), Ord(lReplace), lBefore, Ord(lSaved.Enabled),
                   Ord(lSaved.NextScheduleNeedsResolve), CronDateTimeToInstantUs(lSaved.NextSchedule),
                   CronDateTimeToInstantUs(lSaved.CompletedThrough), ContinuationSnapshot(lRestored),
                   ContinuationSnapshot(lEvent)]));
              Assert.AreEqual(lActive, lSaved.Enabled, 'save preserves actual activation');
              Assert.AreEqual(lActive, lSaved.NextScheduleNeedsResolve, 'save preserves only an active retry');
              if not lActive then
              begin
                Assert.AreEqual<TDateTime>(0, lSaved.NextSchedule);
                Assert.IsFalse(lRestored.Enabled, 'restore must not promote a speculative retry');
              end;
              Assert.AreEqual(lOutcome = boTwoFound, lEvent.Enabled, 'host refresh completes the pending search');
              if lOutcome = boTwoFound then
                Assert.AreEqual<TDateTime>(CronInstantUsToDateTime(lDue + Int64(3600) * cSecond), lEvent.NextSchedule)
              else Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule);
              Assert.AreEqual(0, Integer(Length(lObserved.Keys)));
              Assert.AreEqual(0, Integer(Length(lObserved.Writes)));
              Assert.AreEqual(0, fErrors);
            except
              on E: Exception do lFailures := lFailures + Format('%d/%d/%d %s',
                [Ord(lOutcome), Ord(lActive), Ord(lReplace), string(E.Message)]) + sLineBreak;
            end;
          finally
            lRestored := nil;
            Finish;
          end;
        end;
  try
    CheckHostRefreshCanFindEarlierDue;
  except
    on E: Exception do lFailures := lFailures + 'host finds earlier due: ' + string(E.Message) + sLineBreak;
  end;
  for lIncoherent := False to True do
    try
      CheckUnsettledSave;
    except
      on E: Exception do lFailures := lFailures +
        Format('unsettled %d: %s', [Ord(lIncoherent), string(E.Message)]) + sLineBreak;
    end;
  Assert.AreEqual('', lFailures);
end;


procedure TTestSharedJobs.PauseResumeKeepsOnlyCommittedRecovery;
const
  cPlans: array[0..1] of string = (cPlan, '0 2 30 11 * 2026 0 1');
var
  lPlan: Integer;
  lInline, lResume: Boolean;

  procedure CheckCase;
  var
    lEvent: IMaxCronEvent;
    lHeld: IMaxCronRunLock;
    lPauseOk, lResumeOk: Boolean;
    lAdmissions, lWrites, lImmediate, lNextCheck: Integer;
  begin
    Start;
    try
      lPauseOk := False;
      lResumeOk := False;
      lAdmissions := 0;
      lWrites := 0;
      fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
        procedure(const aState: TmaxCronRunState)
        begin
          Inc(lWrites);
        end);
      lEvent := AddEvent(fA, cPlans[lPlan]).Run;
      fFake.Seed(cKey, cInstant, 0);
      lHeld := fFake.TryLock(cKey);
      Assert.IsTrue(lHeld <> nil);
      Tick(fA, -1);
      if lInline then lHeld := nil
      else begin
        Tick(fA, 0);
        Assert.AreEqual(0, Integer(Length(fRuns)), 'peer still holds the due occurrence');
        lHeld := nil;
      end;
      SetMaxCronAdmissionHook(
        procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
        begin
          if (aEvent = lEvent) and (aPhase = cCronRecoveryGateForTests) then
          begin
            Inc(lAdmissions);
            if lAdmissions = 1 then
            begin
              lPauseOk := aEvent.Pause;
              if lResume then lResumeOk := aEvent.Resume;
            end;
          end;
        end);
      if lInline then Tick(fA, 0)
      else Tick(fA, 31);
      Assert.AreEqual(1, lAdmissions, 'first recovery gate reached once');
      Assert.IsTrue(lPauseOk and (lResumeOk = lResume), 'requested admission transition completed');
      lImmediate := Ord(lInline and lResume);
      Assert.AreEqual(lImmediate, Integer(Length(fRuns)), 'only the resumed inline ticket can recover');
      Assert.AreEqual(2 * lImmediate, lWrites, 'immediate recovery writes');
      Assert.AreEqual<UInt64>(UInt64(lImmediate), lEvent.NumOfExecutionsPerformed, 'local count');
      if lImmediate = 0 then AssertState(fFake, cInstant, 0);
      lNextCheck := 62;
      if not lResume then
      begin
        Tick(fA, lNextCheck);
        Assert.AreEqual(1, lAdmissions, 'paused check must not reach admission');
        Assert.AreEqual(0, lWrites, 'paused check must not write');
        Assert.IsTrue(lEvent.Resume);
        Inc(lNextCheck, 31);
      end;
      Tick(fA, lNextCheck);
      Assert.AreEqual(1, Integer(Length(fRuns)), 'a fresh check recovers at most once');
      Assert.AreEqual(2, lWrites);
      AssertRun(0, lEvent, cInstant, 1);
      AssertState(fFake, cInstant, cInstant);
      Assert.AreEqual<UInt64>(UInt64(lImmediate), lEvent.NumOfExecutionsPerformed, 'late recovery uses no slot');
      Assert.AreEqual(0, fErrors);
    finally
      lHeld := nil;
      Finish;
    end;
  end;

begin
  for lPlan := Low(cPlans) to High(cPlans) do
    for lInline := False to True do
      for lResume := False to True do
        CheckCase;
end;

procedure TTestSharedJobs.StartupRecoverySurvivesRestoreAtLimitOne;
var
  lEvent, lRestored: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond + ' 1').Run;
    fFake.Seed(cKey, cInstant - 60 * cSecond, 0);
    Tick(fA, -1);
    Assert.AreEqual(1, Integer(Length(fRuns)), 'startup recovers the orphan');
    AssertRun(0, lEvent, cInstant - 60 * cSecond, 1);
    lState := Save(fA);
    lRestored := Restore(fA, lState);
    Assert.IsTrue(lRestored.Enabled, 'recovery must leave the restored event enabled');
    Assert.AreEqual<UInt64>(0, lState.NumOfExecutionsPerformed, 'recovery must not be persisted as performed');
    Tick(fA, 0);
    Assert.AreEqual(2, Integer(Length(fRuns)), 'first local scheduled occurrence still runs');
    AssertRun(1, lRestored, cInstant, 1);
    Assert.AreEqual<UInt64>(1, lRestored.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.OwnPreviouslyOrphanedInstantCountsOnce;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond + ' 1').Run;
    fFake.Seed(cKey, cInstant, 0);
    Tick(fA, 0);
    Tick(fA, 1);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant, 1);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
    Assert.AreEqual<UInt64>(1, GetMaxCronExecutionChargesForTests(lEvent));
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.CrashedHolderSkipPolicy;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA);
    lEvent.CrashPolicy := cpSkip;
    lEvent.Run;
    fFake.Seed(cKey, cInstant - Int64(cDay) * cSecond, 0);
    Tick(fA, -1);
    Assert.AreEqual(0, Integer(Length(fRuns)));
    AssertState(fFake, cInstant - Int64(cDay) * cSecond, cInstant - Int64(cDay) * cSecond);
    Tick(fA, 0);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant, 1);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.ClaimFailureSkipsAndReports;
var
  lFolder, lFile: string;
  lStream: TFileStream;
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lFolder := NewFolder;
    lFile := ChildPath(lFolder, 'folder-is-file');
    try
      lStream := TFileStream.Create(lFile, fmCreate);
      lStream.Free;
      fA.RunCoordinator := TmaxCronFileRunCoordinator.Create(lFile);
      lEvent := AddEvent(fA).Run;
      // Consume the startup request before the due so the assertion observes
      // the scheduled claim and its exact instant, independent of probe errors.
      Tick(fA, -1);
      fErrors := 0;
      Tick(fA, 0);
      Assert.AreEqual(0, Integer(Length(fRuns)));
      Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed);
      AssertFailure(lEvent, cfClaimFailed, cInstant);
    finally
      Assert.IsTrue(DeleteFile(lFile));
      Assert.IsTrue(RemoveDir(lFolder));
    end;
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.CoordinatorRemovedFailsClosed;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA).Run;
    fA.RunCoordinator := nil;
    Tick(fA, 0);
    Assert.AreEqual(0, Integer(Length(fRuns)));
    AssertFailure(lEvent, cfClaimFailed, cInstant);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.CorruptStateReportedRunProceeds;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA).Run;
    fFake.Seed(cKey, 0, 0, srCorrupt);
    Tick(fA, 0);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertFailure(lEvent, cfStateCorrupt, cInstant);
    AssertState(fFake, cInstant, cInstant);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.CompletionNotRecordedReported;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA).Run;
    lEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin
        fFake.SetFault(rfWrite);
      end;
    Tick(fA, -1);
    Tick(fA, 0);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertFailure(lEvent, cfCompletionNotRecorded, cInstant);
    fFake.SetFault(rfNone);
    AssertState(fFake, cInstant, 0);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.OlderOrphanRunsBeforeOwnInstant;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond + ' 1').Run;
    fFake.Seed(cKey, cInstant - cSecond, 0);
    Tick(fA, 0);
    Assert.AreEqual(2, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant - cSecond, 1);
    AssertRun(1, lEvent, cInstant, 1);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
    AssertState(fFake, cInstant, cInstant);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.RetriesStayInsideHolder;
var
  lFirst, lSecond: IMaxCronEvent;
  lFirstHeld, lRetryHeld: Boolean;
begin
  Start;
  try
    lFirst := AddEvent(fA).Run;
    lSecond := AddEvent(fB).Run;
    lFirst.RetryMaxAttempts := 1;
    lFirst.RetryInitialDelayMs := 0;
    lFirst.OnDeadLetterEvent := DeadLetter;
    lSecond.OnDeadLetterEvent := DeadLetter;
    lFirst.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin
        if Length(fRuns) = 1 then
        begin
          lFirstHeld := KeyClaimIsHeld(fFake);
          Tick(fB, 1);
        end else begin
          lRetryHeld := KeyClaimIsHeld(fFake);
        end;
        raise Exception.Create('retry this callback');
      end;
    Tick(fA, 0);
    Assert.AreEqual(2, Integer(Length(fRuns)));
    Assert.IsTrue(lFirstHeld and lRetryHeld, 'both attempts execute with the key locked');
    AssertRun(0, lFirst, cInstant, 1);
    AssertRun(1, lFirst, cInstant, 2);
    Assert.AreEqual(1, fDeadLetters);
    Assert.IsTrue(fDeadRun.Event = lFirst);
    Assert.AreEqual(2, fDeadRun.Attempt);
    Assert.AreEqual<UInt64>(0, lSecond.NumOfExecutionsPerformed);
    AssertState(fFake, cInstant, cInstant);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.AllowOverlapFireSkipped;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond);
    lEvent.OverlapMode := omAllowOverlap;
    lEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin
        if Length(fRuns) = 1 then Tick(fA, 1);
      end;
    lEvent.Run;
    Tick(fA, 0);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    Tick(fA, 2);
    Assert.AreEqual(2, Integer(Length(fRuns)));
    AssertRun(1, lEvent, cInstant + 2 * cSecond, 1);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.SerializeKeepsHolderBacklog;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond);
    lEvent.OverlapMode := omSerialize;
    lEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
      begin
        if Length(fRuns) = 1 then
        begin
          Tick(fA, 1);
          Assert.AreEqual(1, Integer(Length(fRuns)), 'follower must await holder');
        end;
      end;
    lEvent.Run;
    Tick(fA, 0);
    CheckSynchronize;
    Assert.AreEqual(2, Integer(Length(fRuns)));
    AssertRun(1, lEvent, cInstant + cSecond, 1);
    AssertState(fFake, cInstant + cSecond, cInstant + cSecond);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.ExecutionLimitIsPerProcess;
var
  lFirst, lSecond: IMaxCronEvent;
begin
  Start;
  try
    lFirst := AddEvent(fA, cEachSecond + ' 1').Run;
    lSecond := AddEvent(fB, cEachSecond + ' 1').Run;
    Tick(fA, 0);
    Tick(fB, 0);
    Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lSecond), 'losing due refunded');
    Tick(fA, 1);
    Tick(fB, 1);
    Assert.AreEqual(2, Integer(Length(fRuns)));
    AssertRun(0, lFirst, cInstant, 1);
    AssertRun(1, lSecond, cInstant + cSecond, 1);
    Assert.AreEqual<UInt64>(1, lSecond.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.PersistScopeAndPolicy;
var
  lEvent, lCopy: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA);
    lEvent.CrashPolicy := cpSkip;
    lEvent.Run;
    lState := Save(fA);
    Assert.IsTrue(lState.Scope = esShared);
    Assert.IsTrue(lState.CrashPolicy = cpSkip);
    lCopy := Restore(fB, lState);
    Assert.IsTrue(lCopy.Scope = esShared);
    Assert.IsTrue(lCopy.CrashPolicy = cpSkip);
    fB.RunCoordinator := nil;
    try
      Restore(fB, lState);
      Assert.Fail('enabled shared restore needs a coordinator');
    except
      on E: Exception do Assert.AreEqual('A shared event needs TmaxCron.RunCoordinator', E.Message);
    end;
    Assert.IsTrue(fB.Snapshot[0] = lCopy, 'replace validation preserves live events');
    lState.Scope := Default(TMaxCronPersistedEvent).Scope;
    lState.CrashPolicy := Default(TMaxCronPersistedEvent).CrashPolicy;
    lCopy := Restore(fB, lState);
    Assert.IsTrue(lCopy.Scope = esInstance);
    Assert.IsTrue(lCopy.CrashPolicy = cpRerun);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.RecoveryCheckCadence;
var
  lStartup: Integer;
begin
  Start;
  try
    AddEvent(fA).Run;
    Tick(fA, -1);
    lStartup := fFake.TryLockCalls;
    Assert.AreEqual(1, lStartup, 'startup probe');
    Tick(fA, -1 - cDay, 28);
    Assert.AreEqual(lStartup, fFake.TryLockCalls, 'wall jumped without a probe');
    Tick(fA, -1 - cDay, 29);
    Assert.AreEqual(lStartup + 1, fFake.TryLockCalls, 'deadline reached at startup + 30s');
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.ShutdownWaitRecordsCompletion;
var
  lEvent: IMaxCronEvent;
  lEntered, lRelease: TEvent;
begin
  Start;
  try
    lEntered := nil;
    lRelease := nil;
    try
      lEntered := TEvent.Create(nil, True, False, '');
      lRelease := TEvent.Create(nil, True, False, '');
      lEvent := AddEvent(fA);
      lEvent.InvokeMode := imThread;
      lEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
        begin
          lEntered.SetEvent;
          if lRelease.WaitFor(5000) <> wrSignaled then
            raise Exception.Create('test release was not signalled');
        end;
      lEvent.Run;
      Tick(fA, 0);
      Assert.IsTrue(lEntered.WaitFor(5000) = wrSignaled, 'worker entered');
      Assert.IsFalse(fA.Shutdown(0, spWait), 'shutdown waits for the holder');
      lRelease.SetEvent;
      Assert.IsTrue(fA.Shutdown(5000, spWait));
      AssertState(fFake, cInstant, cInstant);
    finally
      if lRelease <> nil then lRelease.SetEvent;
      fA.Shutdown(5000, spWait);
      FreeAndNil(lRelease);
      FreeAndNil(lEntered);
    end;
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.CatchUpSkipsInstantsDoneElsewhere;
var
  lFirst, lSecond: IMaxCronEvent;
begin
  Start;
  try
    lFirst := AddEvent(fA, cEachSecond);
    lSecond := AddEvent(fB, cEachSecond);
    fA.DefaultMisfireCatchUpLimit := 8;
    fB.DefaultMisfireCatchUpLimit := 8;
    lFirst.MisfirePolicy := mpCatchUpAll;
    lSecond.MisfirePolicy := mpCatchUpAll;
    lFirst.Run;
    lSecond.Run;
    Tick(fA, 2);
    Tick(fB, 4);
    Assert.AreEqual(5, Integer(Length(fRuns)));
    Assert.AreEqual<UInt64>(3, lFirst.NumOfExecutionsPerformed);
    Assert.AreEqual<UInt64>(2, lSecond.NumOfExecutionsPerformed);
    AssertRun(3, lSecond, cInstant + 3 * cSecond, 1);
    AssertRun(4, lSecond, cInstant + 4 * cSecond, 1);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.FileCoordinatorTwoSchedulers;
var
  lFirst, lSecond: IMaxCronEvent;
  lFolder: string;
  lHeld: Boolean;
begin
  Start;
  try
    lFolder := NewFolder;
    try
      fA.RunCoordinator := TmaxCronFileRunCoordinator.Create(lFolder);
      fB.RunCoordinator := TmaxCronFileRunCoordinator.Create(lFolder);
      lFirst := AddEvent(fA, cEachSecond).Run;
      lSecond := AddEvent(fB, cEachSecond).Run;
      lSecond.MisfirePolicy := mpCatchUpAll;
      lFirst.OnScheduleProc := procedure(aSender: IMaxCronEvent)
        begin
          if Length(fRuns) = 1 then
          begin
            lHeld := KeyClaimIsHeld(fB.RunCoordinator);
            Tick(fB, 0);
          end;
        end;
      Tick(fA, 0);
      Tick(fA, 1);
      Tick(fB, 1);
      Assert.AreEqual(2, Integer(Length(fRuns)));
      Assert.IsTrue(lHeld, 'the other file coordinator cannot lock while the callback runs');
      Assert.AreEqual<UInt64>(0, lSecond.NumOfExecutionsPerformed);
      Assert.AreEqual(0, fErrors);
      AssertState(fB.RunCoordinator, cInstant + cSecond, cInstant + cSecond);
    finally
      RemoveCoordFolder(lFolder);
    end;
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.PausedEventDoesNotClaimOrReplayMissedDue;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA).Run;
    Assert.IsTrue(lEvent.Pause);
    Tick(fA, 0);
    Tick(fA, 31);
    Assert.AreEqual(0, fFake.TryLockCalls);
    Assert.IsTrue(lEvent.Resume);
    Tick(fA, 31);
    Assert.AreEqual(0, Integer(Length(fRuns)));
    Tick(fA, cDay);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant + Int64(cDay) * cSecond, 1);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.PauseBeforeCommitDeclinesSharedStart;
var
  lEvent: IMaxCronEvent;
  lPaused: Boolean;
begin
  Start;
  try
    lEvent := AddEvent(fA).Run;
    Tick(fA, -1);
    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        lPaused := lEvent.Pause;
      end);
    Tick(fA, 0);
    SetMaxCronBeforeDispatchHook(nil);
    Assert.IsTrue(lPaused);
    Assert.AreEqual(0, Integer(Length(fRuns)));
    Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lEvent));
    AssertState(fFake, 0, 0, srMissing);
    Assert.IsTrue(lEvent.Resume);
    Tick(fA, cDay);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant + Int64(cDay) * cSecond, 1);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.RunNowIsLocalAndPreviewDoesNotClaim;
var
  lEvent: IMaxCronEvent;
  lPreview: TMaxCronPreviewRuns;
begin
  Start;
  try
    lEvent := AddEvent(fA).Run;
    fFake.Seed(cKey, cInstant, cInstant);
    lPreview := lEvent.GetUpcomingRuns(1);
    Assert.AreEqual(1, Integer(Length(lPreview)));
    Assert.AreEqual<Int64>(cInstant, lPreview[0].UtcUs);
    Assert.IsTrue(lEvent.RunNow);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkRunNow);
    Assert.AreEqual(0, fFake.TryLockCalls);
    AssertState(fFake, cInstant, cInstant);
    Tick(fA, 0);
    Assert.AreEqual(1, Integer(Length(fRuns)));
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.StaleTicketDeclinedBeforeClaimWhenRunNowTakesLastSlot;
var
  lEvent: IMaxCronEvent;
  lReset, lManual: Boolean;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond + ' 1').Run;
    Tick(fA, -1);
    lReset := False;
    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        if lReset then Exit;
        lReset := True;
        lEvent.Run;
        lManual := lEvent.RunNow;
      end);
    Tick(fA, 0);
    SetMaxCronBeforeDispatchHook(nil);
    Assert.IsTrue(lReset and lManual, 'new generation slot went to RunNow');
    Assert.AreEqual(1, Integer(Length(fRuns)), 'stale scheduled start suppressed');
    Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkRunNow);
    AssertState(fFake, 0, 0, srMissing);
    Assert.IsTrue(lEvent.Enabled, 'no disable before the recovery probe');
    Tick(fA, 0, 30);
    Assert.AreEqual(1, Integer(Length(fRuns)), 'no orphan to recover');
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.RechargedStaleClaimLoserRefundsSlot;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond + ' 1').Run;
    Tick(fA, -1);
    fFake.Seed(cKey, cInstant, cInstant);
    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        lEvent.Run;
      end);
    Tick(fA, 0);
    SetMaxCronBeforeDispatchHook(nil);
    Assert.AreEqual(0, Integer(Length(fRuns)));
    Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lEvent));
    Tick(fA, 1);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant + cSecond, 1);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.ResetAfterLocalCommitKeepsStart;
var
  lEvent: IMaxCronEvent;
  lBeforeReset, lAfterReset: Boolean;
begin
  Start;
  try
    lEvent := AddEvent(fA, cEachSecond + ' 1').Run;
    Tick(fA, -1);
    // TryLock runs after the start has committed but before the count is
    // recorded. RunNow must see that charge in the current generation.
    fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake,
      procedure
      begin
        lBeforeReset := lEvent.RunNow;
        lEvent.Run;
        lAfterReset := lEvent.RunNow;
      end);
    Tick(fA, 0);
    Assert.IsFalse(lBeforeReset, 'the committed start holds the current slot');
    Assert.IsTrue(lAfterReset, 'Run reset the committed start out of the counters');
    Assert.AreEqual(2, Integer(Length(fRuns)));
    Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkRunNow);
    AssertRun(1, lEvent, cInstant, 1);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed, 'old commit never increments the replacement generation');
    Assert.AreEqual<UInt64>(1, GetMaxCronExecutionChargesForTests(lEvent));
    AssertState(fFake, cInstant, cInstant);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.WorkerTick(const aCron: TmaxCron; const aSecond, aMonoSecond: Integer);
var
  lWorker: TThread;
  lUntil: UInt64;
begin
  lWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      Tick(aCron, aSecond, aMonoSecond);
    end);
  lWorker.FreeOnTerminate := False;
  lWorker.Start;
  try
    lUntil := TThread.GetTickCount64 + 5000;
    while not lWorker.Finished and (TThread.GetTickCount64 < lUntil) do
      TThread.Sleep(1);
    Assert.IsTrue(lWorker.Finished, 'tick finishes while the main queue is held');
    Assert.IsTrue(lWorker.FatalException = nil, 'worker tick succeeded');
  finally
    lWorker.Free;
  end;
end;

procedure TTestSharedJobs.RestoreDuringSkipProbeLeavesOrphan;
var
  lOld, lReplacement, lSibling: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
  lOrphan: Int64;
begin
  Start;
  try
    lOrphan := cInstant - 5 * cSecond;
    lOld := AddEvent(fA);
    lOld.CrashPolicy := cpSkip;
    lOld.Run;
    lSibling := AddEvent(fB).Run;
    lState := Save(fA);
    lState.Name := 'replacement';
    fFake.Seed(cKey, lOrphan, 0);
    fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake,
      procedure
      begin
        lReplacement := Restore(fA, lState);
      end);
    Tick(fA, -1);
    Assert.IsTrue((lReplacement <> nil) and (lReplacement <> lOld), 'replaced the old event');
    Assert.AreEqual(0, Integer(Length(fRuns)));
    AssertState(fFake, lOrphan, 0);
    Tick(fB, -1);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lSibling, lOrphan, 1);
    Assert.AreEqual<UInt64>(0, lSibling.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.PeriodicRecoveryKeepsOneQueuedTicket;
var
  lEvent: IMaxCronEvent;
  lCounts: TMaxCronExecutionCountsForTests;
  i: Integer;
  lOrphan: Int64;
begin
  Start;
  try
    lOrphan := cInstant - 5 * cSecond;
    fFake.Seed(cKey, lOrphan, 0);
    lEvent := AddEvent(fA).Run;
    ResetMaxCronExecutionCountsForTests;
    for i := 0 to 4 do
    begin
      WorkerTick(fA, -1, 30 * i);
      lCounts := GetMaxCronExecutionCountsForTests;
      Assert.AreEqual(0, Integer(Length(fRuns)), 'main queue held');
      Assert.AreEqual<Integer>(1, lCounts.Admitted, 'one admitted recovery while the queue is held');
      AssertState(fFake, lOrphan, 0);
    end;
    while CheckSynchronize(0) do
    begin
    end;
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, lOrphan, 1);
    // A terminal ticket must free the slot for the next orphan.
    fFake.Seed(cKey, lOrphan + cSecond, lOrphan);
    WorkerTick(fA, -1, 150);
    CheckSynchronize(0);
    Assert.AreEqual(2, Integer(Length(fRuns)));
    AssertRun(1, lEvent, lOrphan + cSecond, 1);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.RunInlineRateSequence(const aOrphan: Int64; const aPolicy: TmaxCronCrashPolicy);
var
  lEvent: IMaxCronEvent;
  lBefore, lFirst, lSecond: UInt64;
  lWaited, lOrphanCompleted, lKeyAvailable: Boolean;
begin
  lEvent := AddEvent(fA);
  lEvent.CrashPolicy := aPolicy;
  lEvent.Run;
  Tick(fA, -1);
  fFake.Seed(cKey, aOrphan, 0);
  fA.GlobalMaxDispatchPerSecond := 1;
  fA.GlobalMaxConcurrentCallbacks := 1;
  SetMaxCronAdmissionHook(
    procedure(const aSender: IMaxCronEvent; const aPhase: Integer)
    begin
      if aPhase = cCronPermitWaitForTests then
      begin
        lWaited := True;
        lKeyAvailable := not KeyClaimIsHeld(fFake);
        if lKeyAvailable then
        begin
          AssertState(fFake, aOrphan, aOrphan);
          lOrphanCompleted := True;
        end;
      end;
    end);
  lEvent.OnScheduleProc :=
    procedure(aSender: IMaxCronEvent)
    begin
      if Length(fRuns) = 1 then lFirst := TThread.GetTickCount64
      else lSecond := TThread.GetTickCount64;
    end;
  lBefore := TThread.GetTickCount64;
  Tick(fA, 0);
  SetMaxCronAdmissionHook(nil);

  if aPolicy = cpSkip then
  begin
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, cInstant, 1);
    Assert.IsFalse(lWaited, 'settling an orphan does not consume a callback permit');
  end else begin
    Assert.AreEqual(2, Integer(Length(fRuns)));
    AssertRun(0, lEvent, aOrphan, 1);
    AssertRun(1, lEvent, cInstant, 1);
    Assert.IsTrue((lFirst >= lBefore) and (lSecond - lBefore >= 1000), 'starts occupy separate rate windows');
    Assert.IsTrue(lWaited, 'second occurrence reached rate admission');
    Assert.IsTrue(lKeyAvailable and lOrphanCompleted, 'rate wait owns no lock and sees the orphan completed');
  end;
  Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
  AssertState(fFake, cInstant, cInstant);
end;

procedure TTestSharedJobs.InlineRecoveryAndTargetUseSeparateRatePermits;
begin
  Start;
  try
    RunInlineRateSequence(cInstant - 5 * cSecond);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.RunRecoverySequence(const aScenario: Integer; const aPolicy: TmaxCronCrashPolicy);
var
  lEvent, lSibling, lOld: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
  lCounts: TMaxCronExecutionCountsForTests;
  lOrphan, lCompleted: Int64;
  lRunCount, lStep, lVary, lWrites, lExpectedWrites: Integer;
  lContext: string;
  lMutate: TThreadProcedure;
  lOnWrite: TRunStateWriteHook;

  procedure CheckModel;
  begin
    AssertState(fFake, lOrphan, lCompleted);
    Assert.AreEqual(lExpectedWrites, lWrites, 'observed writes by scheduler A ' + lContext);
    Assert.AreEqual(lRunCount, Integer(Length(fRuns)), lContext);
    if lEvent <> nil then
    begin
      Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed, lContext);
      Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lEvent), lContext);
    end;
    Assert.AreEqual<UInt64>(0, lSibling.NumOfExecutionsPerformed, lContext);
    Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lSibling), lContext);
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.IsTrue((lCounts.Admitted - lCounts.Completed - lCounts.Discarded -
      lCounts.RolledBack) <= 1, 'outstanding recovery ticket ' + lContext);
  end;

  procedure ProbeWhileHeld;
  var
    lHeld: IMaxCronRunLock;
  begin
    lHeld := fFake.TryLock(cKey);
    Assert.IsTrue(lHeld <> nil);
    WorkerTick(fA, -1, 0);
  end;

begin
  lMutate := procedure
  begin
    case aScenario mod 6 of
      0: Assert.IsTrue(lEvent.Pause);
      1: begin
           Assert.IsTrue(fA.Delete(lEvent));
           lEvent := nil;
         end;
      2: begin
           // Merge accepts new names. Remove the old binding before merging.
           Assert.IsTrue(fA.Delete(lEvent));
           lEvent := Restore(fA, lState, False);
         end;
      3: begin
           lState.Name := 'replacement';
           lEvent := Restore(fA, lState);
         end;
      4: lEvent.Run;
    end;
  end;
  Start;
  try
    lContext := Format('scenario %d policy %d', [aScenario, Ord(aPolicy)]);
    lVary := aScenario div 12;
    lOrphan := cInstant - Int64(5 + lVary) * cSecond;
    lCompleted := 0;
    lRunCount := 0;
    lWrites := 0;
    lExpectedWrites := 0;
    lOnWrite :=
      procedure(const aState: TmaxCronRunState)
      begin
        Inc(lWrites);
      end;
    if aScenario mod 12 = 11 then
    begin
      RunInlineRateSequence(lOrphan, aPolicy);
      Exit;
    end;
    lEvent := AddEvent(fA, '0 2 * * *').Run;
    lEvent.CrashPolicy := aPolicy;
    lOld := lEvent;
    lSibling := AddEvent(fB).Run;
    lState := Save(fA);
    fFake.Seed(cKey, lOrphan, 0);
    ResetMaxCronExecutionCountsForTests;
    CheckModel;

    if aScenario mod 12 < 5 then
    begin
      // Lifecycle change inside the first lock acquisition invalidates the probe.
      fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, lMutate, 1 + lVary mod 2, lOnWrite);
      Tick(fA, -1, 0);
      CheckModel;
      Assert.AreEqual(lVary mod 2, GetMaxCronExecutionCountsForTests.Admitted,
        'only the probe invalidated during its second acquisition admitted a ticket ' + lContext);
    end else begin
      fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1, lOnWrite);
      if aScenario mod 12 = 10 then
      begin
        ProbeWhileHeld;
        CheckModel;
      end;
      // The main queue stays held across startup and periodic checks.
      for lStep := 1 to 3 + lVary do
      begin
        WorkerTick(fA, -1, 30 * lStep);
        CheckModel;
      end;
      lMutate();
      CheckModel;
      while CheckSynchronize(0) do
      begin
      end;
      if aScenario mod 6 = 5 then
      begin
        lCompleted := lOrphan;
        lExpectedWrites := 1;
        if aPolicy = cpRerun then
        begin
          Inc(lRunCount);
          Inc(lExpectedWrites);
          AssertRun(lRunCount - 1, lEvent, lOrphan, 1);
        end;
      end;
      CheckModel;
    end;

    Tick(fB, -1, 120 + 30 * lVary);
    if lCompleted = 0 then
    begin
      Inc(lRunCount);
      lCompleted := lOrphan;
      AssertRun(lRunCount - 1, lSibling, lOrphan, 1);
    end;
    CheckModel;

    // A different orphan can be handled after any terminal outcome.
    Inc(lOrphan, cSecond);
    fFake.Seed(cKey, lOrphan, lCompleted);
    if (lEvent = lOld) and lEvent.Paused then Assert.IsTrue(lEvent.Resume);
    Tick(fB, -1, 150 + 30 * lVary);
    Inc(lRunCount);
    lCompleted := lOrphan;
    AssertRun(lRunCount - 1, lSibling, lOrphan, 1);
    CheckModel;
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.GeneratedRecoverySequences;
var
  i: Integer;
  lPolicy: TmaxCronCrashPolicy;
  lInvalidation: TRecoveryInvalidation;
  lInjection: TRecoveryInjection;
  lInline, lFault, lReverse: Boolean;
  lOverlap: TOverlappingInvalidations;
begin
  for lPolicy := Low(TmaxCronCrashPolicy) to High(TmaxCronCrashPolicy) do
  begin
    for i := 0 to 35 do
    begin
      RunRecoverySequence(i, lPolicy);
    end;
  end;
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
  begin
    CheckConsecutiveRecovery(lPolicy);
    for lInvalidation := Low(TRecoveryInvalidation) to High(TRecoveryInvalidation) do
      for lInjection := Low(TRecoveryInjection) to High(TRecoveryInjection) do
        for lInline := False to True do
        begin
          CheckRecoveryOrdering(lInvalidation, lInjection, lInline, lPolicy);
        end;
  end;
  for lOverlap := Low(TOverlappingInvalidations) to High(TOverlappingInvalidations) do
  begin
    CheckOverlappingInvalidations(lOverlap);
  end;
  for lFault := False to True do
    for lReverse := False to True do
    begin
      CheckMultipleRecoveryCommits(lFault, lReverse);
    end;
end;

procedure TTestSharedJobs.InlinePauseDeclinesUnfinishedRun;
var
  lEvent, lSibling: IMaxCronEvent;
  lPaused: Boolean;
  lOrphan: Int64;
begin
  Start;
  try
    lEvent := AddEvent(fA).Run;
    lSibling := AddEvent(fB).Run;
    Tick(fA, -1);
    lOrphan := cInstant - 5 * cSecond;
    fFake.Seed(cKey, lOrphan, 0);
    fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake,
      procedure
      begin
        lPaused := lEvent.Pause;
      end);
    Tick(fA, 0);
    Assert.IsTrue(lPaused);
    Assert.AreEqual(0, Integer(Length(fRuns)), 'paused inline claim starts neither the orphan nor the target');
    AssertState(fFake, lOrphan, 0);
    Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lEvent));
    Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed);
    Assert.AreEqual(0, fErrors);
    Tick(fB, -1);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lSibling, lOrphan, 1);
    Assert.AreEqual<UInt64>(0, lSibling.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.CheckRecoveryOrdering(const aInvalidation: TRecoveryInvalidation;
  const aInjection: TRecoveryInjection; const aInline: Boolean; const aPolicy: TmaxCronCrashPolicy);
var
  lEvent, lSibling, lReplacement, lResolver: IMaxCronEvent;
  lRow: TMaxCronPersistedEvent;
  lNewCoordinator: ITestRunCoordinator;
  lWorker: TThread;
  lAllowBackend, lReturned: TEvent;
  lContext: string;
  lOrphan, lExpectedCompleted, lExpectedStarted: Int64;
  lSequence, lWriteOrder, lReturnOrder, lWriteCount, lRunsBeforeCheck, lDueSecond, lExpectedRuns, lExpectedWrites: Integer;
  lWaitObserved, lChangeSucceeded, lInjected, lExpectedTarget, lPolicyChangedBeforeAdmission: Boolean;
  lInvalidate, lInject, lBeforeLock: TThreadProcedure;
  lBeforeWrite, lAfterWrite: TRunStateWriteHook;

begin
  Start;
  lWorker := nil;
  lAllowBackend := nil;
  lReturned := nil;
  try
    lContext := Format('invalidation=%d injection=%d inline=%d policy=%d',
      [Ord(aInvalidation), Ord(aInjection), Ord(aInline), Ord(aPolicy)]);
    lAllowBackend := TEvent.Create(nil, True, False, '');
    lReturned := TEvent.Create(nil, True, False, '');
    lOrphan := cInstant - 5 * cSecond;
    lEvent := AddEvent(fA);
    lEvent.CrashPolicy := aPolicy;
    lEvent.Run;
    lSibling := AddEvent(fB).Run;
    if aInline then Tick(fA, -1);
    lRow := Save(fA);
    if aInvalidation = riRestoreRenamed then lRow.Name := 'replacement';
    if aPolicy = cpRerun then lRow.CrashPolicy := cpSkip
    else lRow.CrashPolicy := cpRerun;
    lNewCoordinator := NewTestRunCoordinator;

    lInvalidate := procedure
      begin
        try
          case aInvalidation of
            riPause: lChangeSucceeded := lEvent.Pause;
            riDelete:
              begin
                lChangeSucceeded := fA.Delete(lEvent);
                lReplacement := AddEvent(fA);
                lReplacement.CrashPolicy := lRow.CrashPolicy;
                lReplacement.OnScheduleEvent := nil;
                lReplacement.Run;
              end;
            riRestoreSame, riRestoreRenamed:
              begin
                fStore.Save([lRow]);
                Assert.AreEqual(1, fA.RestoreScheduleState(True));
                lReplacement := fA.Snapshot[0];
                lReplacement.InvokeMode := imMainThread;
              end;
            riCoordinator: fA.RunCoordinator := lNewCoordinator;
            riStop: lEvent.Stop;
            riDisable: lEvent.Enabled := False;
            riScope: lEvent.Scope := esInstance;
            riPolicy: lEvent.CrashPolicy := lRow.CrashPolicy;
            riClear: fA.Clear;
            riCancel: lChangeSucceeded := fA.Shutdown(5000, spCancel);
          end;
          lReturnOrder := TInterlocked.Increment(lSequence);
        finally
          lReturned.SetEvent;
          lAllowBackend.SetEvent;
        end;
      end;

    lInject := procedure
      var
        lDeadline: UInt64;
      begin
        if lInjected then Exit;
        lInjected := True;
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            lInvalidate();
          end);
        lWorker.FreeOnTerminate := False;
        lWorker.Start;
        if (aInvalidation = riCancel) and (aInjection = riBeforeLock) then
        begin
          // The shutdown flag precedes the wait for this execution's callback depth.
          lDeadline := TThread.GetTickCount64 + 5000;
          while (Length(fA.Snapshot) > 0) and (TThread.GetTickCount64 < lDeadline) do TThread.Sleep(1);
          if Length(fA.Snapshot) > 0 then raise Exception.Create('shutdown never cleared the event');
          Exit;
        end;
        if lAllowBackend.WaitFor(5000) <> wrSignaled then
          raise Exception.Create('invalidation neither reached its drain nor returned: ' + lContext);
      end;

    lBeforeLock := nil;
    if aInjection = riBeforeLock then lBeforeLock := lInject;
    lBeforeWrite := procedure(const aState: TmaxCronRunState)
      begin
        if (aInjection = riWrite) and (aState.StartedUtcUs = lOrphan) then lInject();
      end;
    lAfterWrite := procedure(const aState: TmaxCronRunState)
      begin
        if aState.StartedUtcUs <> lOrphan then Exit;
        Inc(lWriteCount);
        lWriteOrder := TInterlocked.Increment(lSequence);
      end;
    if aInline then lDueSecond := 0 else lDueSecond := -1;
    fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, lBeforeLock,
      2, lBeforeWrite, lAfterWrite);
    if aInline then Tick(fA, -1); // Consume startup request while no orphan exists.
    fFake.Seed(cKey, lOrphan, 0);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        if (aEvent <> nil) and (aEvent <> lEvent) then Exit;
        if aPhase = cCronRecoveryDrainWaitForTests then
        begin
          lWaitObserved := True;
          lAllowBackend.SetEvent;
        end else if (aPhase = cCronRecoveryGateForTests) and (aInjection = riGate) then
          lInject();
      end);
    Tick(fA, lDueSecond, 0);
    Assert.IsTrue(lInjected and (lWorker <> nil), 'expected injection ' + lContext);
    Assert.IsTrue(lReturned.WaitFor(5000) = wrSignaled, 'invalidation returned ' + lContext);
    lWorker.WaitFor;
    Assert.IsTrue(lWorker.FatalException = nil, 'invalidation succeeded ' + lContext);
    SetMaxCronAdmissionHook(nil);
    if aInvalidation in [riPause, riDelete, riCancel] then Assert.IsTrue(lChangeSucceeded, lContext);
    Assert.IsTrue(lReturnOrder > 0, lContext);
    Assert.IsTrue(lWaitObserved = (aInjection <> riBeforeLock), 'drain boundary ' + lContext);
    lPolicyChangedBeforeAdmission := aInline and (aInvalidation = riPolicy) and (aInjection <> riWrite);
    lExpectedTarget := (aInline and (aInjection = riWrite) and (aPolicy = cpSkip)) or
      lPolicyChangedBeforeAdmission;
    lExpectedWrites := Ord(aInjection = riWrite);
    lExpectedRuns := Ord(lExpectedTarget);
    if lPolicyChangedBeforeAdmission then
    begin
      // An inline gate admits a later claim using the event's current policy.
      lExpectedWrites := 1;
      if lRow.CrashPolicy = cpRerun then
      begin
        lExpectedWrites := 2;
        Inc(lExpectedRuns);
        AssertRun(0, lEvent, lOrphan, 1);
      end;
    end;
    Assert.AreEqual(lExpectedWrites, lWriteCount, 'orphan writes ' + lContext);
    if aInjection = riWrite then
      Assert.IsTrue(lWriteOrder < lReturnOrder, 'backend write preceded invalidation return ' + lContext);
    Assert.AreEqual(lExpectedRuns, Integer(Length(fRuns)), 'no stale rerun started ' + lContext);
    if lExpectedTarget then AssertRun(lExpectedRuns - 1, lEvent, cInstant, 1);
    Assert.AreEqual<UInt64>(UInt64(Ord(lExpectedTarget)), lEvent.NumOfExecutionsPerformed, lContext);
    Assert.AreEqual<UInt64>(UInt64(Ord(lExpectedTarget)), GetMaxCronExecutionChargesForTests(lEvent), lContext);
    Assert.AreEqual(0, fErrors, 'gate declined silently ' + lContext);
    lExpectedStarted := lOrphan;
    lExpectedCompleted := 0;
    if lExpectedTarget then
    begin
      lExpectedStarted := cInstant;
      lExpectedCompleted := cInstant;
    end else if (aInjection = riWrite) and (aPolicy = cpSkip) then
      lExpectedCompleted := lOrphan;
    AssertState(fFake, lExpectedStarted, lExpectedCompleted);

    lRunsBeforeCheck := Length(fRuns);
    if aInvalidation in [riDelete, riRestoreSame] then
    begin
      lResolver := lReplacement;
      lResolver.OnScheduleEvent := RecordRun;
      Tick(fA, -1, 120);
    end else begin
      lResolver := lSibling;
      Tick(fB, -1, 120);
    end;
    if (lExpectedCompleted = 0) and (lResolver.CrashPolicy = cpRerun) then
    begin
      AssertRun(lRunsBeforeCheck, lResolver, lOrphan, 1);
      Inc(lRunsBeforeCheck);
    end;
    Assert.AreEqual(lRunsBeforeCheck, Integer(Length(fRuns)), 'one resolution ' + lContext);
    Assert.AreEqual<UInt64>(0, lResolver.NumOfExecutionsPerformed, lContext);
    Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lResolver), lContext);
    AssertState(fFake, lExpectedStarted, lExpectedStarted);
    Assert.AreEqual(0, fErrors, lContext);
  finally
    SetMaxCronAdmissionHook(nil);
    lWorker.Free;
    lBeforeLock := nil;
    lBeforeWrite := nil;
    lAfterWrite := nil;
    lInject := nil;
    lInvalidate := nil;
    lAllowBackend.Free;
    lReturned.Free;
    Finish;
  end;
end;

procedure TTestSharedJobs.RecoveryPauseOrdering;
var
  lPolicy: TmaxCronCrashPolicy;
  lInline: Boolean;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
    for lInline := False to True do
    begin
      CheckRecoveryOrdering(riPause, riBeforeLock, lInline, lPolicy);
      CheckRecoveryOrdering(riPause, riWrite, lInline, lPolicy);
    end;
end;

procedure TTestSharedJobs.RecoveryReplacementOrdering;
var
  lPolicy: TmaxCronCrashPolicy;
  lInvalidation: TRecoveryInvalidation;
  lInline: Boolean;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
    for lInvalidation := riDelete to riRestoreRenamed do
      for lInline := False to True do
      begin
        CheckRecoveryOrdering(lInvalidation, riBeforeLock, lInline, lPolicy);
        CheckRecoveryOrdering(lInvalidation, riWrite, lInline, lPolicy);
      end;
end;

procedure TTestSharedJobs.RecoveryCoordinatorOrdering;
var
  lPolicy: TmaxCronCrashPolicy;
  lInjection: TRecoveryInjection;
  lInline: Boolean;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
    for lInjection := Low(TRecoveryInjection) to High(TRecoveryInjection) do
      for lInline := False to True do
      begin
        CheckRecoveryOrdering(riCoordinator, lInjection, lInline, lPolicy);
      end;
end;

procedure TTestSharedJobs.RecoveryDisableOrdering;
var
  lPolicy: TmaxCronCrashPolicy;
  lInvalidation: TRecoveryInvalidation;
  lInline: Boolean;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
    for lInvalidation := riStop to riClear do
      for lInline := False to True do
      begin
        CheckRecoveryOrdering(lInvalidation, riBeforeLock, lInline, lPolicy);
        CheckRecoveryOrdering(lInvalidation, riWrite, lInline, lPolicy);
      end;
end;

procedure TTestSharedJobs.RecoveryShutdownOrdering;
var
  lPolicy: TmaxCronCrashPolicy;
  lInline: Boolean;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
    for lInline := False to True do
    begin
      CheckRecoveryOrdering(riCancel, riBeforeLock, lInline, lPolicy);
      CheckRecoveryOrdering(riCancel, riWrite, lInline, lPolicy);
    end;
end;

procedure TTestSharedJobs.RecoveryWriteReentryAndForceShutdown;
var
  lPolicy: TmaxCronCrashPolicy;
  lEvent: IMaxCronEvent;
  lPaused, lForce, lForceResult: Boolean;
  lOrphan: Int64;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
    for lForce := False to True do
    begin
      Start;
      try
        lPaused := False;
        lForceResult := True;
        lOrphan := cInstant - 5 * cSecond;
        lEvent := AddEvent(fA);
        lEvent.CrashPolicy := lPolicy;
        lEvent.Run;
        fFake.Seed(cKey, lOrphan, 0);
        SetMaxCronAdmissionHook(
          procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
          begin
            if aPhase = cCronRecoveryDrainWaitForTests then
              raise Exception.Create('same-thread invalidation waited on its own write');
          end);
        fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
          procedure(const aState: TmaxCronRunState)
          begin
            if lForce then lForceResult := fA.Shutdown(0, spForce)
            else lPaused := lEvent.Pause;
          end);
        Tick(fA, -1);
        Assert.IsTrue(lPaused or (lForce and not lForceResult));
        Assert.AreEqual(0, fErrors);
        Assert.AreEqual(0, Integer(Length(fRuns)));
        if lPolicy = cpSkip then AssertState(fFake, lOrphan, lOrphan)
        else AssertState(fFake, lOrphan, 0);
      finally
        Finish;
      end;
    end;
end;

procedure TTestSharedJobs.RecoveryFailedEnterReleasesDrain;
var
  lEvent: IMaxCronEvent;
  lFailOnce, lWaited: Boolean;
  lOrphan: Int64;
begin
  Start;
  try
    lOrphan := cInstant - 5 * cSecond;
    lEvent := AddEvent(fA).Run;
    fFake.Seed(cKey, lOrphan, 0);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        if (aPhase = cCronRecoveryGateForTests) and not lFailOnce then
        begin
          lFailOnce := True;
          raise Exception.Create('injected gate hook fault');
        end;
        if aPhase = cCronRecoveryDrainWaitForTests then
        begin
          lWaited := True;
          raise Exception.Create('failed gate entry leaked its counter');
        end;
      end);
    Tick(fA, -1);
    Assert.IsTrue(lFailOnce);
    AssertFailure(lEvent, cfClaimFailed, 0);
    AssertState(fFake, lOrphan, 0);
    lEvent.Stop;
    Assert.IsFalse(lWaited);
    lEvent.Run;
    Tick(fA, -1);
    Assert.AreEqual(1, Integer(Length(fRuns)));
    AssertRun(0, lEvent, lOrphan, 1);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.MixedPoliciesResolveOnce;
var
  lSkipFirst: Boolean;
  lSkip, lRerun: IMaxCronEvent;
  lOrphan: Int64;
begin
  for lSkipFirst := False to True do
  begin
    Start;
    try
      lOrphan := cInstant - 5 * cSecond;
      lSkip := AddEvent(fA);
      lSkip.CrashPolicy := cpSkip;
      lSkip.Run;
      lRerun := AddEvent(fB).Run;
      fFake.Seed(cKey, lOrphan, 0);
      if lSkipFirst then
      begin
        Tick(fA, -1);
        Tick(fB, -1);
      end else begin
        Tick(fB, -1);
        Tick(fA, -1);
        AssertRun(0, lRerun, lOrphan, 1);
      end;
      Assert.AreEqual<Integer>(Ord(not lSkipFirst), Integer(Length(fRuns)));
      Assert.AreEqual(0, fErrors);
      AssertState(fFake, lOrphan, lOrphan);
      Assert.AreEqual<UInt64>(0, lSkip.NumOfExecutionsPerformed);
      Assert.AreEqual<UInt64>(0, lRerun.NumOfExecutionsPerformed);
    finally
      Finish;
    end;
  end;
end;

procedure TTestSharedJobs.CheckConsecutiveRecovery(const aPolicy: TmaxCronCrashPolicy);
var
  lOrphan, lPrevious: Int64;
  lRunCount, i, lIndex: Integer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lPrevious := 0;
    lRunCount := 0;
    lOrphan := cInstant - 5 * cSecond;
    for lIndex := 0 to 1 do
    begin
      if lIndex = 0 then lCron := fA else lCron := fB;
      lEvent := AddEvent(lCron, '0 2 * * *');
      lEvent.CrashPolicy := aPolicy;
      lEvent.Run;
      for i := 0 to 1 do
      begin
        fFake.Seed(cKey, lOrphan, lPrevious);
        lCron.RunCoordinator := TBeforeClaimCoordinator.Create(fFake,
          procedure
          begin
            lEvent.Pause;
          end, 2);
        Tick(lCron, -1, 120 * lIndex + 60 * i);
        Assert.IsTrue(lEvent.Paused, 'pause between probe and recovery admission');
        AssertState(fFake, lOrphan, lPrevious);
        Assert.AreEqual(lRunCount, Integer(Length(fRuns)));
        Assert.IsTrue(lEvent.Resume);
        Tick(lCron, -1, 120 * lIndex + 60 * i + 30);
        if aPolicy = cpRerun then
        begin
          AssertRun(lRunCount, lEvent, lOrphan, 1);
          Inc(lRunCount);
        end;
        Assert.AreEqual(lRunCount, Integer(Length(fRuns)));
        AssertState(fFake, lOrphan, lOrphan);
        Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed);
        Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lEvent));
        lPrevious := lOrphan;
        Inc(lOrphan, cSecond);
      end;
    end;
    Assert.AreEqual(0, fErrors);
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.EachSchedulerRecoversAnotherOrphan;
var
  lPolicy: TmaxCronCrashPolicy;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
  begin
    CheckConsecutiveRecovery(lPolicy);
  end;
end;

procedure TTestSharedJobs.CheckOverlappingInvalidations(const aScenario: TOverlappingInvalidations);
var
  lEvent, lOther, lReplacement: IMaxCronEvent;
  lNewCoordinator: ITestRunCoordinator;
  lRow: TMaxCronPersistedEvent;
  lFirst, lSecond: TThread;
  lFirstReady, lSecondReady: TEvent;
  lSequence, lFirstOrder, lSecondOrder, lWriteOrder, lDrainCount: Integer;
  lOrphan: Int64;
  lBothReached, lSecondReturnedEarly: Boolean;
  lContext: string;
begin
  Start;
  lFirst := nil;
  lSecond := nil;
  lFirstReady := nil;
  lSecondReady := nil;
  try
    lContext := Format('overlapping invalidations %d', [Ord(aScenario)]);
    lFirstReady := TEvent.Create(nil, True, False, '');
    lSecondReady := TEvent.Create(nil, True, False, '');
    lEvent := AddEvent(fA);
    lEvent.CrashPolicy := cpSkip;
    lEvent.Run;
    lOther := AddEvent(fB).Run;
    lNewCoordinator := NewTestRunCoordinator;
    lRow := Save(fA);
    lRow.CrashPolicy := cpRerun;
    lOrphan := cInstant - 5 * cSecond;
    fFake.Seed(cKey, lOrphan, 0);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        if aPhase <> cCronRecoveryDrainWaitForTests then Exit;
        if TInterlocked.Increment(lDrainCount) = 1 then lFirstReady.SetEvent
        else lSecondReady.SetEvent;
      end);
    fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
      procedure(const aState: TmaxCronRunState)
      begin
        lFirst := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              case aScenario of
                oiDeleteReaddClear: Assert.IsTrue(fA.Delete(lEvent.Id));
                oiDisableDisable: lEvent.Enabled := False;
              else
                fA.Clear;
              end;
              lFirstOrder := TInterlocked.Increment(lSequence);
            finally
              lFirstReady.SetEvent;
            end;
          end);
        lFirst.FreeOnTerminate := False;
        lFirst.Start;
        if lFirstReady.WaitFor(5000) <> wrSignaled then Exit;

        lSecond := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              case aScenario of
                oiClearClear: fA.Clear;
                oiClearRestore: lReplacement := Restore(fA, lRow);
                oiDeleteReaddClear:
                  begin
                    // Re-add without a scope setter, which would itself drain.
                    lReplacement := fA.Add(cKey);
                    lReplacement.EventPlan := cPlan;
                    lReplacement.Run;
                    fA.Clear;
                  end;
                oiDisableDisable: lEvent.Enabled := False;
                oiClearSwap: fA.RunCoordinator := lNewCoordinator;
              end;
              lSecondOrder := TInterlocked.Increment(lSequence);
            finally
              lSecondReady.SetEvent;
            end;
          end);
        lSecond.FreeOnTerminate := False;
        lSecond.Start;
        lBothReached := lSecondReady.WaitFor(5000) = wrSignaled;
        lSecondReturnedEarly := lBothReached and (TInterlocked.CompareExchange(lSecondOrder, 0, 0) <> 0);
      end,
      procedure(const aState: TmaxCronRunState)
      begin
        lWriteOrder := TInterlocked.Increment(lSequence);
      end);
    Tick(fA, -1);
    Assert.IsTrue((lFirst <> nil) and (lSecond <> nil), lContext);
    lFirst.WaitFor;
    lSecond.WaitFor;
    Assert.IsTrue((lFirst.FatalException = nil) and (lSecond.FatalException = nil), lContext);
    Assert.IsTrue(lBothReached and not lSecondReturnedEarly, 'second invalidation did not return early ' + lContext);
    Assert.IsTrue((lWriteOrder > 0) and (lWriteOrder < lFirstOrder) and
      (lWriteOrder < lSecondOrder), 'both invalidations returned after the backend write ' + lContext);
    Assert.AreEqual(2, lDrainCount, 'both invalidations reached the drain ' + lContext);
    AssertState(fFake, lOrphan, lOrphan);
    if aScenario = oiClearRestore then
    begin
      Assert.IsTrue((lReplacement <> nil) and (lReplacement <> lEvent) and
        (lReplacement.Name = cKey) and (lReplacement.CrashPolicy = cpRerun), lContext);
      Tick(fA, -1, 60);
      Assert.AreEqual<UInt64>(0, lReplacement.NumOfExecutionsPerformed, lContext);
    end;
    Tick(fB, -1, 60);
    Assert.AreEqual(0, Integer(Length(fRuns)), 'completed while both invalidations were pending ' + lContext);
    Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed, lContext);
    Assert.AreEqual<UInt64>(0, lOther.NumOfExecutionsPerformed, lContext);
    Assert.AreEqual(0, fErrors, lContext);
  finally
    SetMaxCronAdmissionHook(nil);
    lSecond.Free;
    lFirst.Free;
    lSecondReady.Free;
    lFirstReady.Free;
    Finish;
  end;
end;

procedure TTestSharedJobs.RestoreWaitsForWriteAfterConcurrentClear;
begin
  CheckOverlappingInvalidations(oiClearRestore);
end;

procedure TTestSharedJobs.RepeatedDisableWaitsForWrite;
begin
  CheckOverlappingInvalidations(oiDisableDisable);
end;

procedure TTestSharedJobs.CheckShutdownRecoveryWrite(const aPolicy: TMaxCronShutdownPolicy);
var
  lEvent: IMaxCronEvent;
  lWorker: TThread;
  lDrained, lRetired: TEvent;
  lSequence, lWriteOrder, lReturnOrder: Integer;
  lOrphan: Int64;
  lHasReachedDrain, lDone: Boolean;
begin
  Start;
  lWorker := nil;
  lDrained := nil;
  lRetired := nil;
  try
    lSequence := 0;
    lWriteOrder := 0;
    lReturnOrder := 0;
    lDone := False;
    lHasReachedDrain := False;
    lDrained := TEvent.Create(nil, True, False, '');
    lRetired := TEvent.Create(nil, True, False, '');
    lEvent := AddEvent(fA);
    lEvent.CrashPolicy := cpSkip;
    lEvent.Run;
    lOrphan := cInstant - 5 * cSecond;
    fFake.Seed(cKey, lOrphan, 0);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        if aPhase <> cCronRecoveryDrainWaitForTests then Exit;
        lDrained.SetEvent;
        if lRetired.WaitFor(5000) <> wrSignaled then
          raise Exception.Create('writer did not retire');
      end);
    fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
      procedure(const aState: TmaxCronRunState)
      begin
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              lDone := fA.Shutdown(0, aPolicy);
              lReturnOrder := TInterlocked.Increment(lSequence);
            finally
              lDrained.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker.Start;
        lHasReachedDrain := lDrained.WaitFor(5000) = wrSignaled;
      end,
      procedure(const aState: TmaxCronRunState)
      begin
        lWriteOrder := TInterlocked.Increment(lSequence);
      end);
    Tick(fA, -1);
    lRetired.SetEvent;
    Assert.IsTrue(lHasReachedDrain and (lWorker <> nil));
    lWorker.WaitFor;
    Assert.IsTrue(lWorker.FatalException = nil);
    Assert.IsTrue((lWriteOrder > 0) and (lWriteOrder < lReturnOrder), 'shutdown returned after the write');
    Assert.IsTrue(lDone, 'zero-timeout shutdown succeeded once the writer retired');
    Assert.AreEqual(0, Integer(Length(fRuns)));
    Assert.AreEqual(0, fErrors);
    AssertState(fFake, lOrphan, lOrphan);
  finally
    SetMaxCronAdmissionHook(nil);
    if lRetired <> nil then lRetired.SetEvent;
    lWorker.Free;
    lRetired.Free;
    lDrained.Free;
    Finish;
  end;
end;

procedure TTestSharedJobs.ConcurrentShutdownDrainsRecoveryWrite;
begin
  CheckShutdownRecoveryWrite(spWait);
  CheckShutdownRecoveryWrite(spCancel);
  CheckShutdownRecoveryWrite(spForce);
end;

type
  TStopOnDataRelease = class(TInterfacedObject)
  private
    fOther: IMaxCronEvent;
    fReturned: PBoolean;
  public
    constructor Create(const aOther: IMaxCronEvent; var aReturned: Boolean);
    destructor Destroy; override;
  end;

constructor TStopOnDataRelease.Create(const aOther: IMaxCronEvent; var aReturned: Boolean);
begin
  inherited Create;
  fOther := aOther;
  fReturned := @aReturned;
end;

destructor TStopOnDataRelease.Destroy;
begin
  try
    fOther.Stop;
    fReturned^ := True;
  except
    // A reverted lock order times out at the fixture hook. Let the writer
    // retire so the test reports an assertion rather than hanging the runner.
    on E: Exception do fReturned^ := False;
  end;
  inherited;
end;

procedure SetReentrantData(const aEvent, aOther: IMaxCronEvent; var aReturned: Boolean);
begin
  aEvent.UserDataInterface := TStopOnDataRelease.Create(aOther, aReturned);
end;

procedure TTestSharedJobs.CheckReferenceDestructorReentry(const aDelete: Boolean);
var
  lEvent, lOther: IMaxCronEvent;
  lWorker: TThread;
  lDrain, lTickReturned: TEvent;
  lReachedDrain, lStopped: Boolean;
  lOrphan: Int64;
begin
  Start;
  lWorker := nil;
  lDrain := nil;
  lTickReturned := nil;
  try
    lReachedDrain := False;
    lStopped := False;
    lDrain := TEvent.Create(nil, True, False, '');
    lTickReturned := TEvent.Create(nil, True, False, '');
    lOther := fA.Add('other event').Run;
    lEvent := AddEvent(fA);
    lEvent.CrashPolicy := cpSkip;
    lEvent.Run;
    SetReentrantData(lEvent, lOther, lStopped);
    lOrphan := cInstant - 5 * cSecond;
    fFake.Seed(cKey, lOrphan, 0);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        if (aEvent <> lOther) or (aPhase <> cCronRecoveryDrainWaitForTests) then Exit;
        lDrain.SetEvent;
        if lTickReturned.WaitFor(1500) <> wrSignaled then
          raise Exception.Create('recovery could not retire during the destructor');
      end);
    fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
      procedure(const aState: TmaxCronRunState)
      begin
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            if aDelete then Assert.IsTrue(fA.Delete(lEvent))
            else lEvent.UserDataInterface := nil;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker.Start;
        lReachedDrain := lDrain.WaitFor(5000) = wrSignaled;
      end);
    Tick(fA, -1);
    lTickReturned.SetEvent;
    Assert.IsTrue(lReachedDrain and (lWorker <> nil), 'destructor reached Stop during the recovery write');
    lWorker.WaitFor;
    Assert.IsTrue(lWorker.FatalException = nil);
    Assert.IsTrue(lStopped, 'destructor Stop returned without holding an event or collection lock');
    Assert.IsFalse(lOther.Enabled);
    AssertState(fFake, lOrphan, lOrphan);
    Assert.AreEqual(0, Integer(Length(fRuns)));
    Assert.AreEqual(0, fErrors);
  finally
    if lTickReturned <> nil then lTickReturned.SetEvent;
    lWorker.Free;
    SetMaxCronAdmissionHook(nil);
    lDrain.Free;
    lTickReturned.Free;
    Finish;
  end;
end;

procedure TTestSharedJobs.UserDataReleaseCanStopAnotherEvent;
begin
  CheckReferenceDestructorReentry(False);
end;

procedure TTestSharedJobs.DeleteEventRequiresExactRegistryIdentity;
var
  lIncumbent, lSameId, lSibling: IMaxCronEvent;
  lSnapshot: TArray<IMaxCronEvent>;
begin
  Start;
  try
    lIncumbent := fA.Add('incumbent');
    lSibling := fA.Add('sibling');
    lSameId := fB.Add('same id');
    Assert.AreEqual(lIncumbent.Id, lSameId.Id, 'Control needs the same ID in both registries');
    Assert.IsFalse(fA.Delete(IMaxCronEvent(nil)));
    Assert.IsFalse(fA.Delete(lSameId), 'An ID match alone must not remove the occupied slot');
    lSnapshot := fA.Snapshot;
    Assert.AreEqual(2, Integer(Length(lSnapshot)));
    Assert.IsTrue(lSnapshot[0] = lIncumbent);
    Assert.IsTrue(lSnapshot[1] = lSibling);
    Assert.IsTrue(fA.Delete(lIncumbent));
    Assert.IsFalse(fA.Delete(lIncumbent), 'A detached handle must not remove a second slot');
    lSnapshot := fA.Snapshot;
    Assert.AreEqual(1, Integer(Length(lSnapshot)));
    Assert.IsTrue(lSnapshot[0] = lSibling);
    Assert.IsTrue(fB.Delete(lSameId), 'The owner can still remove the matching handle');
  finally
    Finish;
  end;
end;

procedure TTestSharedJobs.DeleteReleaseCanStopAnotherEvent;
begin
  CheckReferenceDestructorReentry(True);
end;

type
  TReentrantCronReference = class(TInterfacedObject, IMaxCronScheduleStore, IMaxCronRunCoordinator)
  private
    fOnRelease: TThreadProcedure;
  public
    constructor Create(const aOnRelease: TThreadProcedure);
    destructor Destroy; override;
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
    function TryLock(const aJobKey: string): IMaxCronRunLock;
  end;

constructor TReentrantCronReference.Create(const aOnRelease: TThreadProcedure);
begin
  inherited Create;
  fOnRelease := aOnRelease;
end;

destructor TReentrantCronReference.Destroy;
begin
  try
    if Assigned(fOnRelease) then fOnRelease;
  finally
    inherited;
  end;
end;

procedure TReentrantCronReference.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
end;

function TReentrantCronReference.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := nil;
  Result := False;
end;

function TReentrantCronReference.TryLock(const aJobKey: string): IMaxCronRunLock;
begin
  Result := nil;
end;

function ReentrantScheduleProc(const aAnchor: IInterface): TmaxCronNotifyProc;
var
  lAnchor: IInterface;
begin
  lAnchor := aAnchor;
  Result := procedure(aEvent: IMaxCronEvent)
    begin
      Assert.IsTrue(lAnchor <> nil);
    end;
end;

function ReentrantDeadLetterProc(const aAnchor: IInterface): TmaxCronDeadLetterProc;
var
  lAnchor: IInterface;
begin
  lAnchor := aAnchor;
  Result := procedure(aEvent: IMaxCronEvent; const aError: string; const aAttempts: Integer)
    begin
      Assert.IsTrue(lAnchor <> nil);
    end;
end;

function ReentrantErrorProc(const aAnchor: IInterface): TmaxCronCoordinationErrorProc;
var
  lAnchor: IInterface;
begin
  lAnchor := aAnchor;
  Result := procedure(const aEvent: IMaxCronEvent; const aFailure: TmaxCronCoordinationFailure;
    const aScheduledUtc: TDateTime; const aErrorText: string)
    begin
      Assert.IsTrue(lAnchor <> nil);
    end;
end;

procedure InstallReentrantReference(const aCron: TmaxCron; const aEvent: IMaxCronEvent;
  const aKind: TManagedCronReference; const aOnRelease: TThreadProcedure);
begin
  case aKind of
    mrData: aEvent.UserDataInterface := TReentrantCronReference.Create(aOnRelease);
    mrSchedule: aEvent.OnScheduleProc := ReentrantScheduleProc(TReentrantCronReference.Create(aOnRelease));
    mrDeadLetter: aEvent.OnDeadLetterProc := ReentrantDeadLetterProc(TReentrantCronReference.Create(aOnRelease));
    mrStore: aCron.ScheduleStore := TReentrantCronReference.Create(aOnRelease);
    mrCoordinator: aCron.RunCoordinator := TReentrantCronReference.Create(aOnRelease);
    mrError: aCron.OnCoordinationError := ReentrantErrorProc(TReentrantCronReference.Create(aOnRelease));
    mrAsync: KeepMaxCronAsyncAliveForTests(aCron, TReentrantCronReference.Create(aOnRelease));
  end;
end;

procedure ReadReentrantReference(const aCron: TmaxCron; const aTarget: IMaxCronEvent;
  const aKind: TManagedCronReference; const aReleased: PBoolean);
var
  lData: IInterface;
  lSchedule: TmaxCronNotifyProc;
  lDeadLetter: TmaxCronDeadLetterProc;
  lStore: IMaxCronScheduleStore;
  lCoordinator: IMaxCronRunCoordinator;
  lErrorProc: TmaxCronCoordinationErrorProc;
  i: Integer;
begin
  // Reuse the same destination on the second read. Delphi may pass its
  // existing managed value as the hidden function result.
  for i := 1 to 2 do
  begin
    case aKind of
      mrData:
        begin
          lData := aTarget.UserDataInterface;
          if i = 1 then aTarget.UserDataInterface := nil;
        end;
      mrSchedule:
        begin
          lSchedule := aTarget.OnScheduleProc;
          if i = 1 then aTarget.OnScheduleProc := nil;
        end;
      mrDeadLetter:
        begin
          lDeadLetter := aTarget.OnDeadLetterProc;
          if i = 1 then aTarget.OnDeadLetterProc := nil;
        end;
      mrStore:
        begin
          lStore := aCron.ScheduleStore;
          if i = 1 then aCron.ScheduleStore := nil;
        end;
      mrCoordinator:
        begin
          lCoordinator := aCron.RunCoordinator;
          if i = 1 then aCron.RunCoordinator := nil;
        end;
      mrError:
        begin
          lErrorProc := aCron.OnCoordinationError;
          if i = 1 then aCron.OnCoordinationError := nil;
        end;
    end;
    Assert.IsTrue(aReleased^ = (i = 2), 'Getter must release the previous destination on the second read');
  end;
  Assert.IsTrue((lData = nil) and not Assigned(lSchedule) and not Assigned(lDeadLetter) and
    (lStore = nil) and (lCoordinator = nil) and not Assigned(lErrorProc));
end;

procedure AddReentrantRemovalTarget(const aCron: TmaxCron; const aKind: TManagedCronReference;
  const aOnRelease: TThreadProcedure; out aId: Int64);
var
  lTarget: IMaxCronEvent;
begin
  lTarget := aCron.Add('release target');
  aId := lTarget.Id;
  InstallReentrantReference(aCron, lTarget, aKind, aOnRelease);
end;

procedure ReplaceReentrantSnapshot(const aCron: TmaxCron; const aTargetId: Int64;
  const aReleased: PBoolean);
var
  lSnapshot: TArray<IMaxCronEvent>;
  i: Integer;
begin
  for i := 1 to 2 do
  begin
    lSnapshot := aCron.Snapshot;
    if i = 1 then
    begin
      Assert.AreEqual(1, Integer(Length(lSnapshot)));
      Assert.IsTrue(aCron.Delete(aTargetId));
      Assert.IsFalse(aReleased^, 'The previous snapshot must keep the removed event alive');
    end;
  end;
  Assert.AreEqual(0, Integer(Length(lSnapshot)));
  Assert.IsTrue(aReleased^, 'Snapshot must release its previous result');
end;

procedure TTestSharedJobs.CheckManagedRelease(const aKind: TManagedCronReference;
  const aPath: TManagedReleasePath);
var
  lTarget, lWriter, lOther: IMaxCronEvent;
  lTargetId: Int64;
  lWorker, lWitness: TThread;
  lWitnessDone, lAtDrain: TEvent;
  lReleased, lLockWasFree, lStopped, lReachedDrain: Boolean;
  lOnRelease: TThreadProcedure;


begin

  Start;
  lWorker := nil;
  lWitness := nil;
  lWitnessDone := nil;
  lAtDrain := nil;
  lReleased := False;
  lLockWasFree := False;
  lStopped := False;
  lReachedDrain := False;
  try
    lWitnessDone := TEvent.Create(nil, True, False, '');
    lAtDrain := TEvent.Create(nil, True, False, '');
    lWriter := AddEvent(fB);
    lWriter.CrashPolicy := cpSkip;
    lWriter.Run;
    lOther := fB.Add('other event').Run;
    lOnRelease := procedure
      begin
        lReleased := True;
        lWitness := TThread.CreateAnonymousThread(
          procedure
          begin
            // Check the event lock for event properties and both collection
            // and defaults locks for scheduler properties and removal paths.
            if lTarget <> nil then
              if lTarget.Enabled then raise Exception.Create('Unexpected enabled target');
            if not fA.Delete(fA.Add('added by released reference')) then
              raise Exception.Create('Could not delete the event added during release');
            lWitnessDone.SetEvent;
          end);
        lWitness.FreeOnTerminate := False;
        lWitness.Start;
        lLockWasFree := lWitnessDone.WaitFor(1500) = wrSignaled;
        lOther.Stop;
        lStopped := True;
      end;
    if aPath in [mrlGet, mrlSet] then
    begin
      lTarget := fA.Add('release target');
      InstallReentrantReference(fA, lTarget, aKind, lOnRelease);
    end else begin
      AddReentrantRemovalTarget(fA, aKind, lOnRelease, lTargetId);
      if aPath = mrlRestore then Assert.AreEqual(1, fA.SaveScheduleState);
    end;

    fFake.Seed(cKey, cInstant - 5 * cSecond, 0);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        if (aEvent = lOther) and (aPhase = cCronRecoveryDrainWaitForTests) then lAtDrain.SetEvent;
      end);
    fB.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
      procedure(const aState: TmaxCronRunState)
      begin
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            case aPath of
              mrlGet: ReadReentrantReference(fA, lTarget, aKind, @lReleased);
              mrlSet:
                InstallReentrantReference(fA, lTarget, aKind, nil);
              mrlSnapshot: ReplaceReentrantSnapshot(fA, lTargetId, @lReleased);
              mrlDelete:
                Assert.IsTrue(fA.Delete(lTargetId));
              mrlClear: fA.Clear;
              mrlRestore: Assert.AreEqual(1, fA.RestoreScheduleState(True));
            end;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker.Start;
        lReachedDrain := lAtDrain.WaitFor(8000) = wrSignaled;
      end);
    Tick(fB, -1);
    Assert.IsTrue(lWorker <> nil, 'Recovery must start the release operation');
    lWorker.WaitFor;
    if lWorker.FatalException <> nil then
      Assert.Fail(Exception(lWorker.FatalException).Message);
    Assert.IsTrue(lReachedDrain and lReleased and lStopped and (lWitness <> nil),
      'Released object must re-enter Stop during the recovery write');
    lWitness.WaitFor;
    Assert.IsTrue(lLockWasFree and (lWitness.FatalException = nil),
      Format('A scheduler lock was held during destructor re-entry for reference %d, path %d',
        [Ord(aKind), Ord(aPath)]));
    Assert.IsFalse(lOther.Enabled, 'Stop must disable other event');
    AssertState(fFake, cInstant - 5 * cSecond, cInstant - 5 * cSecond);
  finally
    lWorker.Free;
    lWitness.Free;
    SetMaxCronAdmissionHook(nil);
    lWitnessDone.Free;
    lAtDrain.Free;
    Finish;
  end;
end;

procedure TTestSharedJobs.ManagedReferenceReentryMatrix;
var
  lKind: TManagedCronReference;
  lPath: TManagedReleasePath;
begin
  for lKind := mrData to mrError do
  begin
    CheckManagedRelease(lKind, mrlGet);
    CheckManagedRelease(lKind, mrlSet);
  end;
  CheckManagedRelease(mrDeadLetter, mrlSnapshot);
  for lPath := mrlDelete to mrlRestore do
    for lKind := mrData to mrDeadLetter do
      CheckManagedRelease(lKind, lPath);
end;

type
  TInterfaceEffectRoute = (ierCoordinatorClear, ierCoordinatorReplace, ierCoordinatorSame,
    ierCoordinatorResult, ierCoordinatorGet, ierCoordinatorFree, ierStoreGet, ierStoreSet,
    ierDataGet, ierDataSet, ierDataDelete, ierDataClear, ierDataRestore, ierDataFree);
  TInterfaceEffect = reference to procedure(const aAdd: Boolean);

  TInterfaceEffectProbe = class(TObject, IInterface, IMaxCronRunCoordinator, IMaxCronScheduleStore)
  private
    fReferenceCount: Integer;
  public
    OnEffect: TInterfaceEffect;
    Effects, Blocked: Integer;
    SawAdd, SawRelease: Boolean;
    function QueryInterface({$IFDEF FPC}constref{$ELSE}const{$ENDIF} aId: TGUID; out aObject): HResult;
      {$IF Defined(FPC) and not Defined(MSWINDOWS)}cdecl;{$ELSE}stdcall;{$ENDIF}
    function _AddRef: Integer; {$IF Defined(FPC) and not Defined(MSWINDOWS)}cdecl;{$ELSE}stdcall;{$ENDIF}
    function _Release: Integer; {$IF Defined(FPC) and not Defined(MSWINDOWS)}cdecl;{$ELSE}stdcall;{$ENDIF}
    function TryLock(const aJobKey: string): IMaxCronRunLock;
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

function TInterfaceEffectProbe.QueryInterface({$IFDEF FPC}constref{$ELSE}const{$ENDIF} aId: TGUID;
  out aObject): HResult;
begin
  if GetInterface(aId, aObject) then Result := 0
  else Result := HResult($80004002);
end;

function TInterfaceEffectProbe._AddRef: Integer;
begin
  if Assigned(OnEffect) then OnEffect(True);
  Result := TInterlocked.Increment(fReferenceCount);
end;

function TInterfaceEffectProbe._Release: Integer;
begin
  if Assigned(OnEffect) then OnEffect(False);
  Result := TInterlocked.Decrement(fReferenceCount);
  if Result = 0 then Free;
end;

function TInterfaceEffectProbe.TryLock(const aJobKey: string): IMaxCronRunLock;
begin
  Result := nil;
end;

procedure TInterfaceEffectProbe.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
end;

function TInterfaceEffectProbe.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := nil;
  Result := False;
end;

procedure TTestSharedJobs.PublicInterfaceReferenceEffectsOutsideLocks;
var
  lRoute: TInterfaceEffectRoute;
  lReport, lName: string;

  procedure Check(const aRoute: TInterfaceEffectRoute);
  var
    lCron: TmaxCron;
    lEvent: IMaxCronEvent;
    lProbe: TInterfaceEffectProbe;
    lCoordinator, lReplacement, lResult: IMaxCronRunCoordinator;
    lStore, lStoreResult: IMaxCronScheduleStore;
    lData, lDataResult: IInterface;
    lEntered, lObserved, lStop: TEvent;
    lThread: TThread;
    lCaller: TThreadID;
  begin
    lCron := TmaxCron.Create(ctPortable);
    lThread := nil;
    lEntered := nil;
    lObserved := nil;
    lStop := nil;
    lCaller := TThread.CurrentThread.ThreadID;
    try
      lEvent := lCron.Add('managed effect target');
      lEvent.Tag := 123;
      lProbe := TInterfaceEffectProbe.Create;
      lCoordinator := lProbe;
      lStore := lProbe;
      lData := lProbe;
      lReplacement := NewTestRunCoordinator;
      case aRoute of
        ierCoordinatorClear..ierCoordinatorSame, ierCoordinatorGet, ierCoordinatorFree:
          lCron.RunCoordinator := lCoordinator;
        ierCoordinatorResult:
          begin
            lCron.RunCoordinator := lReplacement;
            lResult := lCoordinator;
          end;
        ierStoreGet, ierStoreSet: lCron.ScheduleStore := lStore;
      else
        lEvent.UserDataInterface := lData;
      end;
      if aRoute = ierDataRestore then
      begin
        lCron.ScheduleStore := TSharedJobsStore.Create;
        Assert.AreEqual(1, lCron.SaveScheduleState);
      end;
      lEntered := TEvent.Create(nil, False, False, '');
      lObserved := TEvent.Create(nil, False, False, '');
      lStop := TEvent.Create(nil, True, False, '');
      lThread := TThread.CreateAnonymousThread(
        procedure
        var
          lEvents: TArray<IMaxCronEvent>;
          lDefault: IMaxCronScheduleStore;
        begin
          while lEntered.WaitFor(30000) = wrSignaled do
          begin
            if lStop.WaitFor(0) = wrSignaled then Exit;
            Assert.AreEqual(123, lEvent.Tag);
            lEvents := lCron.Snapshot;
            if not (aRoute in [ierCoordinatorFree, ierDataDelete..ierDataFree]) then
              Assert.AreEqual(1, Integer(Length(lEvents)));
            lDefault := lCron.ScheduleStore;
            lObserved.SetEvent;
          end;
        end);
      lThread.FreeOnTerminate := False;
      lThread.Start;
      if aRoute in [ierCoordinatorFree, ierDataFree] then
        InstallReentrantReference(lCron, nil, mrAsync,
          procedure
          begin
            // Join any reader delayed by a regression while the destroyed
            // scheduler's registry and defaults lock are still valid.
            lStop.SetEvent;
            lEntered.SetEvent;
            lThread.WaitFor;
          end);
      lProbe.OnEffect :=
        procedure(const aAdd: Boolean)
        begin
          if TThread.CurrentThread.ThreadID <> lCaller then Exit;
          lProbe.SawAdd := lProbe.SawAdd or aAdd;
          lProbe.SawRelease := lProbe.SawRelease or not aAdd;
          Inc(lProbe.Effects);
          lEntered.SetEvent;
          if lObserved.WaitFor(750) <> wrSignaled then Inc(lProbe.Blocked);
        end;
      try
        case aRoute of
          ierCoordinatorClear: lCron.RunCoordinator := nil;
          ierCoordinatorReplace: lCron.RunCoordinator := lReplacement;
          ierCoordinatorSame: lCron.RunCoordinator := lCoordinator;
          ierCoordinatorResult, ierCoordinatorGet: lResult := lCron.RunCoordinator;
          ierStoreGet: lStoreResult := lCron.ScheduleStore;
          ierStoreSet: lCron.ScheduleStore := nil;
          ierDataGet: lDataResult := lEvent.UserDataInterface;
          ierDataSet: lEvent.UserDataInterface := nil;
          ierDataDelete: Assert.IsTrue(lCron.Delete(lEvent));
          ierDataClear: lCron.Clear;
          ierDataRestore: Assert.AreEqual(1, lCron.RestoreScheduleState(True));
          ierCoordinatorFree, ierDataFree:
            try
              lCron.Free;
            finally
              lCron := nil;
            end;
        end;
      finally
        lProbe.OnEffect := nil;
      end;
      if aRoute in [ierCoordinatorGet, ierStoreGet, ierDataGet] then
        Assert.IsTrue(lProbe.SawAdd, 'Getter invoked the user AddRef')
      else
        Assert.IsTrue(lProbe.SawRelease, 'Route invoked the user Release');
      Assert.AreEqual(0, lProbe.Blocked, 'Tag, Snapshot and ScheduleStore during every user refcount effect');
      Assert.IsTrue(lThread.FatalException = nil, 'Reader must complete successfully');
      if aRoute in [ierDataSet, ierDataDelete..ierDataFree] then
        Assert.IsTrue(lEvent.UserDataInterface = nil, 'Detached event user data');
      case aRoute of
        ierCoordinatorClear: Assert.IsTrue(lCron.RunCoordinator = nil);
        ierCoordinatorReplace: Assert.IsTrue(lCron.RunCoordinator = lReplacement);
        ierCoordinatorSame, ierCoordinatorGet: Assert.IsTrue(lCron.RunCoordinator = lCoordinator);
        ierCoordinatorResult: Assert.IsTrue(lResult = lReplacement);
        ierStoreGet: Assert.IsTrue(lStoreResult = lStore);
        ierStoreSet: Assert.IsTrue(lCron.ScheduleStore = nil);
        ierDataGet: Assert.IsTrue(lDataResult = lData);
      end;
      System.Writeln('INTERFACE_EFFECT PASS ', lName, ' effects=', lProbe.Effects);
    finally
      if lThread <> nil then
      begin
        lStop.SetEvent;
        lEntered.SetEvent;
        lThread.WaitFor;
      end;
      try
        lCron.Free;
      finally
        lThread.Free;
        lObserved.Free;
        lEntered.Free;
        lStop.Free;
      end;
    end;
  end;

begin
  lReport := '';
  for lRoute := Low(TInterfaceEffectRoute) to High(TInterfaceEffectRoute) do
  begin
    lName := IntToStr(Ord(lRoute));
    try
      Check(lRoute);
    except
      on E: Exception do
      begin
        System.Writeln('INTERFACE_EFFECT FAIL ', lName, ' ', E.Message);
        lReport := lReport + lName + ' ' + E.Message + sLineBreak;
      end;
    end;
  end;
  Assert.AreEqual('', lReport);
end;

function LocksAvailableFromAnotherThread(const aCron: TmaxCron): Boolean;
var
  lWitness: TThread;
  lAvailable: Boolean;
begin
  lAvailable := False;
  lWitness := TThread.CreateAnonymousThread(
    procedure
    begin
      lAvailable := MaxCronLocksAvailableForTests(aCron);
    end);
  try
    lWitness.FreeOnTerminate := False;
    lWitness.Start;
    // The witness only tries locks. It cannot wait for this release to return.
    lWitness.WaitFor;
    Assert.IsTrue(lWitness.FatalException = nil, 'Lock witness must complete');
    Result := lAvailable;
  finally
    lWitness.Free;
  end;
end;

procedure TTestSharedJobs.ManagedReferenceFreeMatrix;
var
  lCron: TmaxCron;
  lOther: IMaxCronEvent;
  lOriginals, lReplacements, lImmediate, lUnlockedReplacements: Integer;
  lOffset, lIndex: Integer;

  procedure InstallOriginal(const aSlot, aReplacement: TManagedCronReference);
  begin
    InstallReentrantReference(lCron, nil, aSlot,
      procedure
      var
        lBefore: Integer;
      begin
        Inc(lOriginals);
        Assert.IsTrue((lCron.ScheduleStore = nil) and (lCron.RunCoordinator = nil) and
          not Assigned(lCron.OnCoordinationError), 'All scheduler properties must be detached before release');

        lBefore := lReplacements;
        InstallReentrantReference(lCron, nil, aReplacement,
          procedure
          begin
            Assert.AreEqual(0, Integer(Length(lCron.Snapshot)));
            Assert.IsFalse(lCron.Delete(lOther));
            Inc(lReplacements);
            if LocksAvailableFromAnotherThread(lCron) then Inc(lUnlockedReplacements);
          end);
        if lReplacements = lBefore + 1 then Inc(lImmediate);
      end);
  end;

begin
  for lOffset := 0 to 3 do
  begin
    lOriginals := 0;
    lReplacements := 0;
    lImmediate := 0;
    lUnlockedReplacements := 0;
    lCron := TmaxCron.Create(ctPortable);
    try
      lOther := lCron.Add('already removed during free');
      for lIndex := 0 to 3 do
        InstallOriginal(TManagedCronReference(Ord(mrStore) + lIndex),
          TManagedCronReference(Ord(mrStore) + ((lIndex + lOffset) mod 4)));
    finally
      lCron.Free;
    end;
    lOther := nil;
    Assert.AreEqual(4, lOriginals, 'Original releases');
    Assert.AreEqual(4, lReplacements, 'Replacement releases');
    Assert.AreEqual(4, lImmediate, 'Each replacement must be refused and released while the scheduler is alive');
    Assert.AreEqual(4, lUnlockedReplacements, 'Refused replacements must release outside scheduler locks');
  end;
end;

type
  EManagedRemovalFailure = class(Exception);

  TThrowOnFinalRelease = class(TInterfacedObject, IInterface)
  protected
    function _Release: Integer; {$IF Defined(FPC) and not Defined(MSWINDOWS)}cdecl;{$ELSE}stdcall;{$ENDIF}
  end;

function TThrowOnFinalRelease._Release: Integer;
begin
  Result := inherited _Release;
  // Raise after releasing memory. Raising directly from a destructor can
  // prevent the compiler from freeing the instance under test.
  if Result = 0 then raise EManagedRemovalFailure.Create('expected destructor failure');
end;

type
  TRemovalReleaseProbe = record
    Order: Integer;
    FirstError: Pointer;
    Cleaning: Boolean;
  end;
  PRemovalReleaseProbe = ^TRemovalReleaseProbe;

  TRemovalReleaseObject = class(TInterfacedObject)
  private
    fProbe: PRemovalReleaseProbe;
    fIndex: Integer;
  public
    constructor Create(const aProbe: PRemovalReleaseProbe; const aIndex: Integer);
    destructor Destroy; override;
    procedure FreeInstance; override;
  end;

constructor TRemovalReleaseObject.Create(const aProbe: PRemovalReleaseProbe; const aIndex: Integer);
begin
  inherited Create;
  fProbe := aProbe;
  fIndex := aIndex;
end;

destructor TRemovalReleaseObject.Destroy;
begin
  fProbe^.Order := fProbe^.Order * 10 + fIndex;
  inherited;
end;

procedure TRemovalReleaseObject.FreeInstance;
var
  lError: EManagedRemovalFailure;
  lProbe: PRemovalReleaseProbe;
  lIndex: Integer;
begin
  lProbe := fProbe;
  lIndex := fIndex;
  inherited;
  // Raise from destructor cleanup after the instance itself has been freed.
  if not lProbe^.Cleaning and ((lIndex = 2) or (lIndex = 3)) then
  begin
    lError := EManagedRemovalFailure.CreateFmt('release %d', [lIndex]);
    if lIndex = 2 then lProbe^.FirstError := Pointer(lError);
    raise lError;
  end;
end;

procedure CheckAllRemovedEventsReleased(const aReplace: Boolean; const aDestroy: Boolean = False);
var
  lCron: TmaxCron;
  lEvents: array[1..4] of IMaxCronEvent;
  lRemaining: TArray<IMaxCronEvent>;
  lProbe: TRemovalReleaseProbe;
  lCaught, lCoordinatorReleased: Boolean;
  lOwner: TmaxCron;
  i: Integer;
begin
  lProbe := Default(TRemovalReleaseProbe);
  lCron := TmaxCron.Create(ctPortable);
  try
    if aReplace then
    begin
      lCron.ScheduleStore := TSharedJobsStore.Create;
      lCron.Add('replacement');
      Assert.AreEqual(1, lCron.SaveScheduleState);
      lCron.Clear;
    end;
    for i := Low(lEvents) to High(lEvents) do
    begin
      lEvents[i] := lCron.Add('removed ' + IntToStr(i));
      lEvents[i].UserDataInterface := TRemovalReleaseObject.Create(@lProbe, i);
    end;

    lCaught := False;
    lCoordinatorReleased := False;
    if aDestroy then
    begin
      lOwner := lCron;
      InstallReentrantReference(lCron, nil, mrCoordinator,
        procedure
        begin
          Assert.AreEqual(0, Integer(Length(lOwner.Snapshot)), 'No published event during defaults release');
          lCoordinatorReleased := True;
        end);
    end;
    try
      if aReplace then
        lCron.RestoreScheduleState(True)
      else if aDestroy then
      begin
        lCron := nil;
        lOwner.Free;
      end else
        lCron.Clear;
    except
      on E: EManagedRemovalFailure do
      begin
        lCaught := True;
        Assert.AreEqual('release 2', string(E.Message));
        Assert.IsTrue(Pointer(E) = lProbe.FirstError, 'Must re-raise the original exception');
      end;
    end;
    Assert.IsTrue(lCaught, 'Must propagate the middle destructor failure');
    // Keep references to the removed events so their eventual destruction
    // cannot mask a skipped explicit release by Clear or replacement restore.
    Assert.AreEqual(1234, lProbe.Order, 'All removed events must release their user data in order');
    if aDestroy then
    begin
      Assert.IsTrue(lCoordinatorReleased, 'Exception from Clear must not skip the rest of scheduler cleanup');
      for i := Low(lEvents) to High(lEvents) do
        Assert.IsTrue(lEvents[i].UserDataInterface = nil, 'Retained event must be detached');
      Exit;
    end;
    lRemaining := lCron.Snapshot;
    if aReplace then
    begin
      Assert.AreEqual(1, Integer(Length(lRemaining)));
      Assert.AreEqual('replacement', lRemaining[0].Name);
    end else begin
      Assert.AreEqual(0, Integer(Length(lRemaining)));
    end;
  finally
    // RED and the stop-on-first-error mutant leave the later references
    // attached. Release them explicitly without masking the assertion.
    lProbe.Cleaning := True;
    for i := Low(lEvents) to High(lEvents) do
      if lEvents[i] <> nil then
      begin
        lEvents[i].UserDataInterface := nil;
        lEvents[i] := nil;
      end;
    lCron.Free;
  end;
end;

procedure TTestSharedJobs.ClearReleasesAllAfterDestructorFailure;
begin
  CheckAllRemovedEventsReleased(False);
end;

procedure TTestSharedJobs.ReplaceReleasesAllAfterDestructorFailure;
begin
  CheckAllRemovedEventsReleased(True);
end;

procedure TTestSharedJobs.DestroyReleasesDefaultsAfterEventReleaseFailure;
begin
  CheckAllRemovedEventsReleased(False, True);
end;

type
  TRemovalPath = (rpClear, rpDeleteId, rpDeleteName, rpDeleteEvent, rpReplace);
  TRemovedResource = (rrSchedule, rrData, rrHoliday, rrFollower);

  PRemovalMatrixProbe = ^TRemovalMatrixProbe;
  TRemovalMatrixProbe = record
    ReleaseOrder: array[1..3 * (Ord(High(TRemovedResource)) + 1)] of Integer;
    Released, Raised, ErrorsFreed, Invoked: Integer;
    FirstError: Pointer;
    Cleaning: Boolean;
  end;

  TRemovalMatrixError = class(Exception)
  private
    fProbe: PRemovalMatrixProbe;
  public
    constructor Create(const aProbe: PRemovalMatrixProbe; const aNumber: Integer);
    destructor Destroy; override;
  end;

  TRemovalMatrixValue = class(TInterfacedObject)
  private
    fProbe: PRemovalMatrixProbe;
    fNumber: Integer;
    fRaises: Boolean;
  public
    constructor Create(const aProbe: PRemovalMatrixProbe; const aNumber: Integer; const aRaises: Boolean);
    procedure FreeInstance; override;
  end;

  TRemovalMatrixCalendar = class(TRemovalMatrixValue, IMaxCronHolidayCalendar)
  public
    function GetId: string;
    function IsHoliday(const aDate: TDateTime): Boolean;
    function GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
  end;

  IRemovalMatrixClosure = interface(IInterface)
    procedure Invoke(aSender: IMaxCronEvent);
  end;

  TRemovalMatrixClosure = class(TRemovalMatrixValue, IRemovalMatrixClosure)
  public
    procedure Invoke(aSender: IMaxCronEvent);
  end;

procedure RaiseScheduleReleaseError(const aError: TRemovalMatrixError);
begin
  raise aError at @RaiseScheduleReleaseError;
end;

procedure RaiseDataReleaseError(const aError: TRemovalMatrixError);
begin
  raise aError at @RaiseDataReleaseError;
end;

procedure RaiseHolidayReleaseError(const aError: TRemovalMatrixError);
begin
  raise aError at @RaiseHolidayReleaseError;
end;

procedure RaiseFollowerReleaseError(const aError: TRemovalMatrixError);
begin
  raise aError at @RaiseFollowerReleaseError;
end;

const
  cResourcesPerRemovedEvent = Ord(High(TRemovedResource)) + 1;

function RemovalResourceKind(const aNumber: Integer): TRemovedResource;
begin
  Result := TRemovedResource((aNumber - 1) mod cResourcesPerRemovedEvent);
end;

constructor TRemovalMatrixError.Create(const aProbe: PRemovalMatrixProbe; const aNumber: Integer);
begin
  inherited Create('removed resource ' + IntToStr(aNumber));
  fProbe := aProbe;
end;

destructor TRemovalMatrixError.Destroy;
begin
  Inc(fProbe^.ErrorsFreed);
  inherited;
end;

constructor TRemovalMatrixValue.Create(const aProbe: PRemovalMatrixProbe;
  const aNumber: Integer; const aRaises: Boolean);
begin
  inherited Create;
  fProbe := aProbe;
  fNumber := aNumber;
  fRaises := aRaises;
end;

procedure TRemovalMatrixValue.FreeInstance;
var
  lProbe: PRemovalMatrixProbe;
  lNumber: Integer;
  lRaises: Boolean;
  lError: TRemovalMatrixError;
begin
  lProbe := fProbe;
  lNumber := fNumber;
  lRaises := fRaises;
  inherited;
  Inc(lProbe^.Released);
  if lProbe^.Released <= High(lProbe^.ReleaseOrder) then
    lProbe^.ReleaseOrder[lProbe^.Released] := lNumber;
  if lRaises and not lProbe^.Cleaning then
  begin
    Inc(lProbe^.Raised);
    lError := TRemovalMatrixError.Create(lProbe, lNumber);
    if lProbe^.Raised = 1 then lProbe^.FirstError := Pointer(lError);
    case RemovalResourceKind(lNumber) of
      rrSchedule: RaiseScheduleReleaseError(lError);
      rrData: RaiseDataReleaseError(lError);
      rrHoliday: RaiseHolidayReleaseError(lError);
      rrFollower: RaiseFollowerReleaseError(lError);
    end;
  end;
end;

function TRemovalMatrixCalendar.GetId: string;
begin
  Result := 'removal matrix';
end;

function TRemovalMatrixCalendar.IsHoliday(const aDate: TDateTime): Boolean;
begin
  Result := False;
end;

function TRemovalMatrixCalendar.GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
begin
  Result := nil;
end;

procedure TRemovalMatrixClosure.Invoke(aSender: IMaxCronEvent);
begin
  Inc(fProbe^.Invoked);
end;

procedure AttachRemovalMatrixClosure(const aEvent: IMaxCronEvent; const aProbe: PRemovalMatrixProbe;
  const aNumber: Integer; const aRaises: Boolean);
var
  lOwner: IRemovalMatrixClosure;
  lProc: TmaxCronNotifyProc;
begin
  lOwner := TRemovalMatrixClosure.Create(aProbe, aNumber, aRaises);
  // Both compilers represent a method reference as an interface. Use an
  // explicit owner so a throwing final release cannot leak a synthetic
  // compiler-generated capture object before the scheduler can handle it.
  lOwner._AddRef;
  Move(lOwner, lProc, SizeOf(Pointer));
  aEvent.OnScheduleProc := lProc;
end;

procedure AttachRemovalMatrixResources(const aEvent: IMaxCronEvent; const aProbe: PRemovalMatrixProbe;
  const aBase, aFirst, aSecond: Integer);
  function Raises(const aResource: TRemovedResource): Boolean;
  begin
    Result := (aBase + Ord(aResource) = aFirst) or (aBase + Ord(aResource) = aSecond);
  end;
begin
  aEvent.OverlapMode := omSerialize;
  Assert.IsTrue(aEvent.RunNow, 'Queue the nonthrowing main-thread head');
  AttachRemovalMatrixClosure(aEvent, aProbe, aBase + Ord(rrFollower), Raises(rrFollower));
  Assert.IsTrue(aEvent.RunNow, 'Queue a serialized follower');
  AttachRemovalMatrixClosure(aEvent, aProbe, aBase + Ord(rrSchedule), Raises(rrSchedule));
  aEvent.UserDataInterface := TRemovalMatrixValue.Create(aProbe, aBase + Ord(rrData), Raises(rrData));
  aEvent.HolidayCalendar := TRemovalMatrixCalendar.Create(aProbe, aBase + Ord(rrHoliday), Raises(rrHoliday));
end;

type
  TRemovalMatrixCase = class
  private
    fFixture: TTestSharedJobs;
    fPath: TRemovalPath;
    fEventCount, fTarget, fFirst, fSecond: Integer;
    fEvents: array[1..3] of IMaxCronEvent;
    fProbe: TRemovalMatrixProbe;
    fDrain, fCaught: TEvent;
    fWorker: TThread;
    fErrorCount, fPublished, fPendingAtDrain: Integer;
    fWasDrained, fEarlyError, fIdentity: Boolean;
    fAddress: Pointer;
    fExceptionClass: TClass;
    fMessage: string;
    function IsRemoved(const aIndex: Integer): Boolean;
    procedure AtAdmission(const aEvent: IMaxCronEvent; const aPhase: Integer);
    procedure Remove;
    procedure HoldRecoveryWrite;
    function Check: string;
  public
    constructor Create(const aFixture: TTestSharedJobs; const aPath: TRemovalPath;
      const aEventCount, aTarget, aFirst, aSecond: Integer);
    function Run: string;
  end;

constructor TRemovalMatrixCase.Create(const aFixture: TTestSharedJobs; const aPath: TRemovalPath;
  const aEventCount, aTarget, aFirst, aSecond: Integer);
begin
  inherited Create;
  fFixture := aFixture;
  fPath := aPath;
  fEventCount := aEventCount;
  fTarget := aTarget;
  fFirst := aFirst;
  fSecond := aSecond;
end;

function TRemovalMatrixCase.IsRemoved(const aIndex: Integer): Boolean;
begin
  Result := (fTarget = 0) or (aIndex = fTarget);
end;

procedure TRemovalMatrixCase.AtAdmission(const aEvent: IMaxCronEvent; const aPhase: Integer);
begin
  if aPhase = cCronBeforePendingPublishForTests then Inc(fPublished);
  if (aEvent = nil) and (aPhase = cCronRecoveryDrainWaitForTests) then
  begin
    fPendingAtDrain := GetMaxCronPendingFreeCountForTests(fFixture.fA);
    fDrain.SetEvent;
  end;
end;

procedure TRemovalMatrixCase.Remove;
var
  i: Integer;
  lCron: TmaxCron;
begin
  lCron := fFixture.fA;
  for i := 1 to fEventCount do
    if IsRemoved(i) then
      AttachRemovalMatrixResources(fEvents[i], @fProbe, (i - 1) * cResourcesPerRemovedEvent + 1, fFirst, fSecond);
  try
    case fPath of
      rpClear: lCron.Clear;
      rpDeleteId: lCron.Delete(fEvents[fTarget].Id);
      rpDeleteName: lCron.Delete(fEvents[fTarget].Name);
      rpDeleteEvent: lCron.Delete(fEvents[fTarget]);
      rpReplace: lCron.RestoreScheduleState(True);
    end;
  except
    on E: Exception do
    begin
      Inc(fErrorCount);
      fExceptionClass := E.ClassType;
      fMessage := E.Message;
      fIdentity := Pointer(E) = fProbe.FirstError;
      fAddress := ExceptAddr;
      fCaught.SetEvent;
    end;
  end;
end;

procedure TRemovalMatrixCase.HoldRecoveryWrite;
begin
  fWorker := TThread.CreateAnonymousThread(procedure begin Remove; end);
  fWorker.FreeOnTerminate := False;
  fWorker.Start;
  fWasDrained := fDrain.WaitFor(1500) = wrSignaled;
  fEarlyError := fCaught.WaitFor(0) = wrSignaled;
end;

function TRemovalMatrixCase.Check: string;
const
  cRaiseSites: array[TRemovedResource] of Pointer = (
    @RaiseScheduleReleaseError, @RaiseDataReleaseError,
    @RaiseHolidayReleaseError, @RaiseFollowerReleaseError);
var
  lRemaining: TArray<IMaxCronEvent>;
  lExpected, lFirstResource, i, j: Integer;
  lOrder: Boolean;
begin
  Result := '';
  if not fWasDrained or fEarlyError then Result := Result + ' drain';
  AssertState(fFixture.fFake, cInstant - 5 * cSecond, cInstant - 5 * cSecond);
  lExpected := 0;
  lOrder := True;
  for i := 1 to fEventCount do
    if IsRemoved(i) then
    begin
      lFirstResource := (i - 1) * cResourcesPerRemovedEvent + 1;
      for j := lFirstResource to lFirstResource + cResourcesPerRemovedEvent - 1 do
      begin
        Inc(lExpected);
        lOrder := lOrder and (fProbe.ReleaseOrder[lExpected] = j);
      end;
    end;
  if not lOrder or (fProbe.Released <> lExpected) then Result := Result + ' releases';
  if fProbe.Invoked <> 0 then Result := Result + ' invocation';
  if (fErrorCount <> 1) or not fIdentity or (fExceptionClass <> TRemovalMatrixError) or
    (fMessage <> 'removed resource ' + IntToStr(fFirst)) then Result := Result + ' first';
  if fAddress <> cRaiseSites[RemovalResourceKind(fFirst)] then Result := Result + ' address';
  lExpected := 1 + Ord(fSecond <> 0);
  if (fProbe.Raised <> lExpected) or (fProbe.ErrorsFreed <> lExpected) then Result := Result + ' errors';
  // Only the writer can remain pinned when the drain begins. Its normal
  // completion must empty the remaining pending-free entry.
  if (fPendingAtDrain <> Ord(IsRemoved(1))) or
    (GetMaxCronPendingFreeCountForTests(fFixture.fA) <> 0) then
    Result := Result + ' flush';
  lRemaining := fFixture.fA.Snapshot;
  case fPath of
    rpClear: if Length(lRemaining) <> 0 then Result := Result + ' registry';
    rpReplace: if (Length(lRemaining) <> 1) or (lRemaining[0].Name <> 'replacement') then
      Result := Result + ' registry';
  else
    if Length(lRemaining) <> fEventCount - 1 then Result := Result + ' registry';
    for i := 0 to High(lRemaining) do
      if lRemaining[i] = fEvents[fTarget] then Result := Result + ' deleted target';
  end;
end;

function TRemovalMatrixCase.Run: string;
var
  lCron: TmaxCron;
  lExpected, i: Integer;
begin
  fFixture.Start;
  try
    fPendingAtDrain := -1;
    fDrain := TEvent.Create(nil, True, False, '');
    fCaught := TEvent.Create(nil, True, False, '');
    lCron := fFixture.fA;
    if fPath = rpReplace then
    begin
      lCron.Add('replacement');
      Assert.AreEqual(1, lCron.SaveScheduleState);
      lCron.Clear;
    end;
    fEvents[1] := fFixture.AddEvent(lCron);
    fEvents[1].CrashPolicy := cpSkip;
    fEvents[1].Run;
    for i := 2 to fEventCount do
    begin
      fEvents[i] := lCron.Add('removed ' + IntToStr(i));
      fEvents[i].EventPlan := cPlan;
      fEvents[i].InvokeMode := imMainThread;
      fEvents[i].OnScheduleEvent := fFixture.RecordRun;
      fEvents[i].Run;
    end;
    fFixture.fFake.Seed(cKey, cInstant - 5 * cSecond, 0);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        AtAdmission(aEvent, aPhase);
      end);
    lCron.RunCoordinator := TBeforeClaimCoordinator.Create(fFixture.fFake, nil, 1,
      procedure(const aState: TmaxCronRunState)
      begin
        HoldRecoveryWrite;
      end);
    fFixture.Tick(lCron, -1);
    Assert.IsTrue(fWorker <> nil, 'Recovery must hold an active write');
    fWorker.WaitFor;
    if fWorker.FatalException <> nil then Assert.Fail(Exception(fWorker.FatalException).Message);
    lExpected := fEventCount;
    if fTarget <> 0 then lExpected := 1;
    Assert.AreEqual(lExpected, fPublished, 'One follower must be queued for each removed event');
    FreeAndNil(fWorker);
    while CheckSynchronize(0) do
    begin
    end;
    Result := Check;
  finally
    fProbe.Cleaning := True;
    fWorker.Free;
    fFixture.Finish;
    for i := 1 to fEventCount do fEvents[i] := nil;
    fCaught.Free;
    fDrain.Free;
  end;
end;

procedure TTestSharedJobs.GeneratedRemovalReleaseFailures;
var
  lPath: TRemovalPath;
  lEventCount, lTarget, lFirst, lIndex, lCases, lFailures: Integer;
  lLow, lHigh: Integer;
  lFailureSummary: string;

  procedure RunCase(const aSecond: Integer);
  var
    lCase: TRemovalMatrixCase;
    lResult: string;
  begin
    Inc(lCases);
    lCase := TRemovalMatrixCase.Create(Self, lPath, lEventCount, lTarget, lFirst, aSecond);
    try
      lResult := lCase.Run;
    finally
      lCase.Free;
    end;
    if lResult <> '' then
    begin
      Inc(lFailures);
      lFailureSummary := lFailureSummary + Format('%d %d/%d/%d %d+%d:%s',
        [lCases, Ord(lPath), lEventCount, lTarget, lFirst, aSecond, lResult]) + sLineBreak;
    end;
  end;

begin
  lCases := 0;
  lFailures := 0;
  lFailureSummary := '';
  for lPath := Low(TRemovalPath) to High(TRemovalPath) do
    for lEventCount := 2 to 3 do
      for lTarget := 0 to lEventCount do
      begin
        if (lTarget = 0) <> (lPath in [rpClear, rpReplace]) then Continue;
        if lTarget = 0 then
        begin
          lLow := 1;
          lHigh := lEventCount * cResourcesPerRemovedEvent;
        end else begin
          lLow := (lTarget - 1) * cResourcesPerRemovedEvent + 1;
          lHigh := lTarget * cResourcesPerRemovedEvent;
        end;
        for lFirst := lLow to lHigh do
        begin
          RunCase(0);
          for lIndex := lFirst + 1 to lHigh do RunCase(lIndex);
        end;
      end;
  Assert.AreEqual(378, lCases, 'Generated cleanup cases');
  Assert.AreEqual(0, lFailures, lFailureSummary);
end;


type
  ERollbackBinderError = class(TRemovalMatrixError);

  IRollbackDeadLetter = interface(IInterface)
    procedure Invoke(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
  end;

  TRollbackDeadLetter = class(TRemovalMatrixValue, IRollbackDeadLetter)
    procedure Invoke(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
  end;

procedure TRollbackDeadLetter.Invoke(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
begin
  Inc(fProbe^.Invoked);
end;

procedure AttachRollbackDeadLetter(const aEvent: IMaxCronEvent; const aProbe: PRemovalMatrixProbe;
  const aNumber: Integer; const aRaises: Boolean);
var
  lOwner: IRollbackDeadLetter;
  lProc: TmaxCronDeadLetterProc;
begin
  lOwner := TRollbackDeadLetter.Create(aProbe, aNumber, aRaises);
  lOwner._AddRef;
  Move(lOwner, lProc, SizeOf(Pointer));
  aEvent.OnDeadLetterProc := lProc;
end;

procedure RaiseRollbackBinderError(const aError: ERollbackBinderError);
begin
  raise aError at @RaiseRollbackBinderError;
end;

type
  TRollbackReentryProbe = class
  private
    fTarget: IMaxCronEvent;
    fAttempts, fDestroyed, fCalendarReads, fInvoked, fCleanupRaised, fUnreleased: Integer;
    fAttached: Boolean;
    procedure Attempt;
  end;

  TRollbackReattachment = class(TInterfacedObject, IInterface, IRemovalMatrixClosure, IRollbackDeadLetter,
    IMaxCronHolidayCalendar)
  private
    fProbe: TRollbackReentryProbe;
    fTarget: IMaxCronEvent;
  public
    constructor Create(const aProbe: TRollbackReentryProbe);
    destructor Destroy; override;
    procedure Invoke(aSender: IMaxCronEvent); overload;
    procedure Invoke(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer); overload;
    function GetId: string;
    function IsHoliday(const aDate: TDateTime): Boolean;
    function GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
  end;

  TRollbackReentryTrigger = class(TInterfacedObject, IInterface, IRollbackDeadLetter)
  private
    fProbe: TRollbackReentryProbe;
    fRaises: Boolean;
  public
    constructor Create(const aProbe: TRollbackReentryProbe; const aRaises: Boolean);
    procedure FreeInstance; override;
    procedure Invoke(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
  end;

constructor TRollbackReattachment.Create(const aProbe: TRollbackReentryProbe);
begin
  inherited Create;
  fProbe := aProbe;
  fTarget := aProbe.fTarget;
end;

destructor TRollbackReattachment.Destroy;
begin
  Inc(fProbe.fDestroyed);
  inherited;
end;

procedure TRollbackReattachment.Invoke(aSender: IMaxCronEvent);
begin
  Inc(fProbe.fInvoked);
end;

procedure TRollbackReattachment.Invoke(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
begin
  Inc(fProbe.fInvoked);
end;

function TRollbackReattachment.GetId: string;
begin
  Inc(fProbe.fCalendarReads);
  Result := 'rollback reattachment';
end;

function TRollbackReattachment.IsHoliday(const aDate: TDateTime): Boolean;
begin
  Result := False;
end;

function TRollbackReattachment.GetHolidays(const aFirstDate, aLastDate: TDateTime): TArray<TMaxCronHoliday>;
begin
  Result := nil;
end;

procedure TRollbackReentryProbe.Attempt;
var
  lValue: TRollbackReattachment;
  lOwner: IInterface;
  lScheduleOwner: IRemovalMatrixClosure;
  lDeadLetterOwner: IRollbackDeadLetter;
  lScheduleProc: TmaxCronNotifyProc;
  lDeadLetterProc: TmaxCronDeadLetterProc;
  lCalendar: IMaxCronHolidayCalendar;
  lBefore: Integer;
begin
  Inc(fAttempts);
  lValue := TRollbackReattachment.Create(Self);
  lOwner := lValue;
  lScheduleOwner := lValue;
  lScheduleOwner._AddRef;
  Move(lScheduleOwner, lScheduleProc, SizeOf(Pointer));
  lDeadLetterOwner := lValue;
  lDeadLetterOwner._AddRef;
  Move(lDeadLetterOwner, lDeadLetterProc, SizeOf(Pointer));
  lCalendar := lValue;
  fTarget.OnScheduleProc := lScheduleProc;
  fTarget.OnDeadLetterProc := lDeadLetterProc;
  fTarget.UserDataInterface := lOwner;
  fTarget.HolidayCalendar := lCalendar;
  fAttached := fAttached or Assigned(fTarget.OnScheduleProc) or Assigned(fTarget.OnDeadLetterProc) or
    (fTarget.UserDataInterface <> nil) or (fTarget.HolidayCalendar <> nil);

  // A class passed directly to a const interface setter can arrive with no owner.
  lBefore := fDestroyed;
  lValue := TRollbackReattachment.Create(Self);
  fTarget.UserDataInterface := lValue;
  if fDestroyed = lBefore then
  begin
    Inc(fUnreleased);
    if fTarget.UserDataInterface = nil then lValue.Free;
  end;
  lBefore := fDestroyed;
  lValue := TRollbackReattachment.Create(Self);
  fTarget.HolidayCalendar := lValue;
  if fDestroyed = lBefore then
  begin
    Inc(fUnreleased);
    if fTarget.HolidayCalendar = nil then lValue.Free;
  end;
end;

constructor TRollbackReentryTrigger.Create(const aProbe: TRollbackReentryProbe; const aRaises: Boolean);
begin
  inherited Create;
  fProbe := aProbe;
  fRaises := aRaises;
end;

procedure TRollbackReentryTrigger.FreeInstance;
var
  lProbe: TRollbackReentryProbe;
  lRaises: Boolean;
begin
  lProbe := fProbe;
  lRaises := fRaises;
  inherited;
  lProbe.Attempt;
  if lRaises then
  begin
    Inc(lProbe.fCleanupRaised);
    raise EManagedRemovalFailure.Create('reentrant rollback release');
  end;
end;

procedure TRollbackReentryTrigger.Invoke(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
begin
  Inc(fProbe.fInvoked);
end;

procedure AttachRollbackReentryTrigger(const aEvent: IMaxCronEvent; const aProbe: TRollbackReentryProbe;
  const aDeadLetter, aRaises: Boolean);
var
  lValue: TRollbackReentryTrigger;
  lOwner: IRollbackDeadLetter;
  lProc: TmaxCronDeadLetterProc;
begin
  lValue := TRollbackReentryTrigger.Create(aProbe, aRaises);
  lOwner := lValue;
  if aDeadLetter then
  begin
    lOwner._AddRef;
    Move(lOwner, lProc, SizeOf(Pointer));
    aEvent.OnDeadLetterProc := lProc;
  end else
    aEvent.UserDataInterface := lOwner;
end;

procedure TTestSharedJobs.DiscardedReplacementRejectsOwningReferences;
var
  lCases: Integer;
  lLater, lDeadLetter, lRaises: Boolean;
  lFailures: string;

  procedure CheckCase;
  var
    lProbe: TRollbackReentryProbe;
    lBinderProbe: TRemovalMatrixProbe;
    lRows: TArray<TMaxCronPersistedEvent>;
    lCandidates: array[1..3] of IMaxCronEvent;
    lIncumbent: IMaxCronEvent;
    lRemaining: TArray<IMaxCronEvent>;
    lBinder: TmaxCronRestoreBinder;
    lBound, lTriggerRow, i: Integer;
    lOriginal: Boolean;
    lBinderError: Pointer;
  begin
    Inc(lCases);
    Start;
    lProbe := TRollbackReentryProbe.Create;
    try
      lBound := 0;
      lOriginal := False;
      lBinderError := nil;
      lBinderProbe := Default(TRemovalMatrixProbe);
      lTriggerRow := 1 + Ord(lLater);
      lIncumbent := AddEvent(fA, cPlan, esInstance).Run;
      SetLength(lRows, Length(lCandidates));
      for i := 0 to High(lRows) do
      begin
        lRows[i].Name := 'reentry candidate ' + IntToStr(i + 1);
        lRows[i].EventPlan := cPlan;
        lRows[i].TimeZoneId := 'UTC';
        lRows[i].Enabled := True;
      end;
      fStore.Save(lRows);
      lBinder := procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      var
        lError: ERollbackBinderError;
      begin
        Inc(lBound);
        lCandidates[lBound] := aEvent;
        if lBound = 1 then lProbe.fTarget := aEvent;
        if lBound = lTriggerRow then
        begin
          AttachRollbackReentryTrigger(aEvent, lProbe, lDeadLetter, lRaises);
          if lDeadLetter then Assert.IsTrue(Assigned(aEvent.OnDeadLetterProc), 'binder can configure dead letter')
          else Assert.IsTrue(aEvent.UserDataInterface <> nil, 'binder can configure user data');
        end;
        if lBound = Length(lCandidates) then
        begin
          AttachRemovalMatrixClosure(aEvent, @lBinderProbe, 1, False);
          lError := ERollbackBinderError.Create(@lBinderProbe, lBound);
          lBinderError := Pointer(lError);
          RaiseRollbackBinderError(lError);
        end;
      end;
      try
        fA.RestoreScheduleState(True, lBinder);
      except
        on E: ERollbackBinderError do
          lOriginal := (Pointer(E) = lBinderError) and (ExceptAddr = @RaiseRollbackBinderError) and
            (E.ClassType = ERollbackBinderError) and (E.Message = 'removed resource 3');
      end;
      Assert.IsTrue(lOriginal, 'original binder exception, address and message');
      Assert.AreEqual(1, lBinderProbe.ErrorsFreed, 'original exception freed');
      Assert.AreEqual<Integer>(Length(lCandidates), lBound, 'bound candidates');
      Assert.AreEqual(1, lBinderProbe.Released, 'last candidate cleaned after re-entry');
      Assert.AreEqual(1, lProbe.fAttempts, 'one cleanup re-entry');
      Assert.AreEqual<Integer>(Ord(lRaises), lProbe.fCleanupRaised, 'secondary release error raised');
      lRemaining := fA.Snapshot;
      Assert.IsTrue((Length(lRemaining) = 1) and (lRemaining[0] = lIncumbent), 'incumbent preserved');
      Assert.AreEqual(0, GetMaxCronPendingFreeCountForTests(fA));
      for i := Low(lCandidates) to High(lCandidates) do
      begin
        Assert.IsFalse(lCandidates[i].Enabled, 'discarded candidate is disabled');
        Assert.IsFalse(lCandidates[i].RunNow, 'discarded candidate cannot run');
      end;
      lProbe.Attempt;
      Assert.IsFalse(lProbe.fAttached, 'discarded row accepted an owning reference');
      Assert.AreEqual(0, lProbe.fUnreleased, 'directly supplied interface implementations must be released');
      Assert.AreEqual(6, lProbe.fDestroyed, 'attempted cycle owners released with handles retained');
      Assert.AreEqual(0, lProbe.fCalendarReads, 'sealed row did not call the supplied calendar');
      Assert.AreEqual(0, lProbe.fInvoked);
      Tick(fA, 0);
      Assert.AreEqual(1, Integer(Length(fRuns)), 'incumbent still runs');
      AssertRun(0, lIncumbent, cInstant, 1);
    finally
      // Break a cycle if the regression recurs so other cases can still run.
      if lProbe.fTarget <> nil then
      begin
        lProbe.fTarget.OnScheduleProc := nil;
        lProbe.fTarget.OnDeadLetterProc := nil;
        lProbe.fTarget.UserDataInterface := nil;
        lProbe.fTarget.HolidayCalendar := nil;
      end;
      lBinder := nil;
      for i := Low(lCandidates) to High(lCandidates) do
        lCandidates[i] := nil;
      lProbe.Free;
      Finish;
    end;
  end;

begin
  lCases := 0;
  lFailures := '';
  for lLater := False to True do
    for lDeadLetter := False to True do
      for lRaises := False to True do
        try
          CheckCase;
        except
          on E: Exception do
            lFailures := lFailures + Format('later %d dead letter %d raises %d: %s',
              [Ord(lLater), Ord(lDeadLetter), Ord(lRaises), string(E.Message)]) + sLineBreak;
        end;
  Assert.AreEqual(8, lCases, 'release source, target and fault combinations');
  Assert.AreEqual('', lFailures);
end;

procedure TTestSharedJobs.GeneratedReplacementRollbackReleaseFailures;
const
  cResourcesPerCandidate = cResourcesPerRemovedEvent;
var
  lRowCount, lFailRow, lFirst, lSecond, lLast, lCases, lFailures: Integer;
  lSummary: string;

  procedure CheckCase;
  var
    lRows: TArray<TMaxCronPersistedEvent>;
    lCandidates: array[1..3] of IMaxCronEvent;
    lIncumbent: IMaxCronEvent;
    lRemaining: TArray<IMaxCronEvent>;
    lProbe: TRemovalMatrixProbe;
    lBinder: TmaxCronRestoreBinder;
    lBinderError: Pointer;
    lBound, lExpectedRaises, i: Integer;
    lOriginal: Boolean;
    lThrow: set of 0..(3 * cResourcesPerCandidate);

  begin
    Inc(lCases);
    Start;
    try
      lProbe := Default(TRemovalMatrixProbe);
      lBound := 0;
      lBinderError := nil;
      lOriginal := False;
      lThrow := [lFirst, lSecond];
      lIncumbent := AddEvent(fA, cPlan, esInstance).Run;
      SetLength(lRows, lRowCount);
      for i := 0 to High(lRows) do
      begin
        lRows[i].Name := 'candidate ' + IntToStr(i + 1);
        lRows[i].EventPlan := cPlan;
        lRows[i].TimeZoneId := 'UTC';
        lRows[i].Enabled := True;
      end;
      fStore.Save(lRows);
      lBinder := procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      var
        lBase: Integer;
        lError: ERollbackBinderError;
      begin
        Inc(lBound);
        lCandidates[lBound] := aEvent;
        lBase := (lBound - 1) * cResourcesPerCandidate + 1;
        AttachRemovalMatrixClosure(aEvent, @lProbe, lBase, (lBase in lThrow));
        aEvent.UserDataInterface := TRemovalMatrixValue.Create(@lProbe, lBase + 1, (lBase + 1 in lThrow));
        aEvent.HolidayCalendar := TRemovalMatrixCalendar.Create(@lProbe, lBase + 2, (lBase + 2 in lThrow));
        AttachRollbackDeadLetter(aEvent, @lProbe, lBase + 3, (lBase + 3 in lThrow));
        if lBound = lFailRow then
        begin
          lError := ERollbackBinderError.Create(@lProbe, lFailRow);
          lBinderError := Pointer(lError);
          RaiseRollbackBinderError(lError);
        end;
      end;
      try
        fA.RestoreScheduleState(True, lBinder);
      except
        on E: ERollbackBinderError do
          lOriginal := (Pointer(E) = lBinderError) and (ExceptAddr = @RaiseRollbackBinderError) and
            (string(E.Message) = 'removed resource ' + IntToStr(lFailRow));
        on E: TRemovalMatrixError do
          lOriginal := False; // Diagnose a cleanup exception replacing the binder error below.
      end;
      Assert.AreEqual(lFailRow, lBound, 'bound through the failed row only');
      Assert.IsTrue(lOriginal and (lProbe.Released = lLast),
        Format('original binder error %d, released %d of %d candidate references',
          [Ord(lOriginal), lProbe.Released, lLast]));
      lExpectedRaises := Ord(lFirst <> 0) + Ord(lSecond <> 0);
      Assert.AreEqual(lExpectedRaises, lProbe.Raised, 'injected cleanup failures');
      Assert.AreEqual(lExpectedRaises + 1, lProbe.ErrorsFreed, 'cleanup and binder exceptions destroyed');
      Assert.AreEqual(0, lProbe.Invoked, 'no detached callback executed');
      for i := 1 to lLast do
        Assert.AreEqual(i, lProbe.ReleaseOrder[i], 'each candidate resource is released once in order');
      for i := 1 to lBound do
      begin
        Assert.IsTrue(lCandidates[i].UserDataInterface = nil, 'candidate data detached');
        Assert.IsFalse(Assigned(lCandidates[i].OnScheduleProc), 'candidate callback detached');
        Assert.IsTrue(lCandidates[i].HolidayCalendar = nil, 'candidate calendar detached');
        Assert.IsFalse(Assigned(lCandidates[i].OnDeadLetterProc), 'candidate dead-letter callback detached');
        Assert.IsFalse(lCandidates[i].Enabled, 'candidate disabled');
        Assert.IsFalse(lCandidates[i].RunNow, 'candidate cannot be run after rollback');
      end;
      Assert.AreEqual(0, GetMaxCronPendingFreeCountForTests(fA));
      lRemaining := fA.Snapshot;
      Assert.AreEqual(1, Integer(Length(lRemaining)));
      Assert.IsTrue(lRemaining[0] = lIncumbent, 'incumbent identity preserved');
      Assert.IsTrue(lIncumbent.Enabled, 'incumbent remains enabled');
      Tick(fA, 0);
      Assert.AreEqual(1, Integer(Length(fRuns)), 'incumbent still runs on time');
      AssertRun(0, lIncumbent, cInstant, 1);
    finally
      // Retained handles make early release observable and allow RED to clean up
      // after a failure, even when the baseline stopped at a release exception.
      lProbe.Cleaning := True;
      for i := 1 to lBound do
      begin
        lCandidates[i].OnScheduleProc := nil;
        lCandidates[i].UserDataInterface := nil;
        lCandidates[i].HolidayCalendar := nil;
        lCandidates[i].OnDeadLetterProc := nil;
        lCandidates[i] := nil;
      end;
      Finish;
    end;
  end;

  procedure RunCase;
  begin
    try
      CheckCase;
    except
      on E: Exception do
      begin
        Inc(lFailures);
        lSummary := lSummary + Format('rows %d binder %d release %d+%d: %s',
          [lRowCount, lFailRow, lFirst, lSecond, string(E.Message)]) + sLineBreak;
      end;
    end;
  end;

begin
  lCases := 0;
  lFailures := 0;
  lSummary := '';
  for lRowCount := 2 to 3 do
    for lFailRow := 1 to lRowCount do
    begin
      lLast := lFailRow * cResourcesPerCandidate;
      lFirst := 0;
      lSecond := 0;
      RunCase;
      for lFirst := 1 to lLast do
      begin
        lSecond := 0;
        RunCase;
        for lSecond := lFirst + 1 to lLast do RunCase;
      end;
    end;
  Assert.AreEqual(11 + 37 + 11 + 37 + 79, lCases, 'generated replacement rollback cases');
  Assert.AreEqual(0, lFailures, lSummary);
end;

procedure TTestSharedJobs.ExceptionDuringRemovalStillDrainsRecovery;
var
  lWriter, lRemoved: IMaxCronEvent;
  lWorker: TThread;
  lDrain, lFailed: TEvent;
  lPath, lCase: Integer;
  lReachedDrain, lRaisedBeforeCommit, lRaisedAfterCommit: Boolean;
begin
  for lCase := 0 to 5 do
  begin
    Start;
    lWorker := nil;
    lDrain := nil;
    lFailed := nil;
    lReachedDrain := False;
    lRaisedBeforeCommit := False;
    lRaisedAfterCommit := False;
    lPath := lCase;
    try
      lDrain := TEvent.Create(nil, True, False, '');
      lFailed := TEvent.Create(nil, True, False, '');
      lWriter := AddEvent(fA);
      lWriter.CrashPolicy := cpSkip;
      lWriter.Run;
      lRemoved := fA.Add('release failure');
      Assert.AreEqual(2, fA.SaveScheduleState);
      lRemoved.UserDataInterface := TThrowOnFinalRelease.Create;
      fFake.Seed(cKey, cInstant - 5 * cSecond, 0);
      SetMaxCronAdmissionHook(
        procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
        begin
          if (aEvent = nil) and (aPhase = cCronRecoveryDrainWaitForTests) then lDrain.SetEvent;
        end);
      fA.RunCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
        procedure(const aState: TmaxCronRunState)
        begin
          lWorker := TThread.CreateAnonymousThread(
            procedure
            begin
              try
                case lPath of
                  0: fA.Delete(lRemoved.Id);
                  1: fA.Delete('release failure');
                  2: fA.Delete(lRemoved);
                  3: fA.Clear;
                  4: fA.RestoreScheduleState(True);
                  5: fA.Shutdown(0, spForce);
                end;
              except
                on E: EManagedRemovalFailure do
                begin
                  lRaisedAfterCommit := True;
                  lFailed.SetEvent;
                end;
              end;
            end);
          lWorker.FreeOnTerminate := False;
          lWorker.Start;
          lReachedDrain := lDrain.WaitFor(1500) = wrSignaled;
          lRaisedBeforeCommit := lFailed.WaitFor(0) = wrSignaled;
        end);
      Tick(fA, -1);
      Assert.IsTrue(lWorker <> nil, 'Recovery must start the failing invalidation');
      lWorker.WaitFor;
      if lWorker.FatalException <> nil then
        Assert.Fail(Exception(lWorker.FatalException).Message);
      Assert.IsTrue(lReachedDrain and not lRaisedBeforeCommit and lRaisedAfterCommit,
        Format('Invalidation %d must drain the write before propagating the destructor error', [lPath]));
      AssertState(fFake, cInstant - 5 * cSecond, cInstant - 5 * cSecond);
    finally
      lWorker.Free;
      SetMaxCronAdmissionHook(nil);
      lDrain.Free;
      lFailed.Free;
      lRemoved := nil;
      lWriter := nil;
      Finish;
    end;
  end;
end;

procedure TTestSharedJobs.CheckMultipleRecoveryCommits(const aFaultFirst, aReverse: Boolean);
const
  cKeys: array[0..2] of string = ('first recovery', 'second recovery', 'other scheduler recovery');
var
  lEvents: array[0..2] of IMaxCronEvent;
  lEntered, lRelease: array[0..2] of TEvent;
  lDrained, lStopDone, lDisableDone: TEvent;
  lCoordinator: IMaxCronRunCoordinator;
  lStopper, lDisabler: TThread;
  lCron: TmaxCron;
  lOrphan: Int64;
  lDrains, lEarly, lFirst, lLast, i: Integer;
  lProbe: IMaxCronRunLock;

  function ReadCompleted(const aIndex: Integer): Int64;
  var
    lLock: IMaxCronRunLock;
    lState: TmaxCronRunState;
    lDeadline: UInt64;
  begin
    lDeadline := TThread.GetTickCount64 + 5000;
    repeat
      lLock := fFake.TryLock(cKeys[aIndex]);
      if lLock <> nil then
      begin
        Assert.IsTrue(lLock.ReadState(lState) = srValid);
        Exit(lState.CompletedUtcUs);
      end;
      TThread.Sleep(1);
    until TThread.GetTickCount64 >= lDeadline;
    raise Exception.Create('recovery failed to release ' + cKeys[aIndex]);
  end;

begin
  Start;
  lStopper := nil;
  lDisabler := nil;
  lDrained := nil;
  lStopDone := nil;
  lDisableDone := nil;
  for i := Low(lEntered) to High(lEntered) do
  begin
    lEntered[i] := nil;
    lRelease[i] := nil;
  end;
  try
    lDrains := 0;
    lEarly := 0;
    lFirst := Ord(aReverse);
    lLast := 1 - lFirst;
    lOrphan := cInstant - 5 * cSecond;
    lDrained := TEvent.Create(nil, True, False, '');
    lStopDone := TEvent.Create(nil, True, False, '');
    lDisableDone := TEvent.Create(nil, True, False, '');
    for i := Low(lEntered) to High(lEntered) do
    begin
      lEntered[i] := TEvent.Create(nil, True, False, '');
      lRelease[i] := TEvent.Create(nil, True, False, '');
    end;
    lCoordinator := TBeforeClaimCoordinator.Create(fFake, nil, 1,
      procedure(const aState: TmaxCronRunState)
      var
        lIndex: Integer;
      begin
        lIndex := Integer((lOrphan - aState.StartedUtcUs) div cSecond);
        lEntered[lIndex].SetEvent;
        if lRelease[lIndex].WaitFor(5000) <> wrSignaled then
          raise Exception.Create('timed out waiting for write release');
        if aFaultFirst and (lIndex = lFirst) then
          raise EMaxCronCoordinationError.Create('first recovery write failed');
      end);
    fA.RunCoordinator := lCoordinator;
    fB.RunCoordinator := lCoordinator;
    for i := Low(lEvents) to High(lEvents) do
    begin
      if i < 2 then lCron := fA else lCron := fB;
      lEvents[i] := lCron.Add(cKeys[i]);
      lEvents[i].EventPlan := cPlan;
      lEvents[i].TimeZoneId := 'UTC';
      lEvents[i].InvokeMode := imThread;
      lEvents[i].Scope := esShared;
      lEvents[i].CrashPolicy := cpSkip;
      lEvents[i].OnScheduleEvent := RecordRun;
      lEvents[i].Run;
      fFake.Seed(cKeys[i], lOrphan - Int64(i) * cSecond, 0);
    end;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPhase: Integer)
      begin
        if (aPhase = cCronRecoveryDrainWaitForTests) and (TInterlocked.Increment(lDrains) = 2) then
          lDrained.SetEvent;
      end);
    Tick(fA, -1);
    Tick(fB, -1);
    for i := Low(lEntered) to High(lEntered) do
    begin
      Assert.IsTrue(lEntered[i].WaitFor(5000) = wrSignaled, 'writer entered ' + cKeys[i]);
    end;
    lStopper := TThread.CreateAnonymousThread(
      procedure
      begin
        lEvents[0].Stop;
        lStopDone.SetEvent;
      end);
    lStopper.FreeOnTerminate := False;
    lStopper.Start;
    lDisabler := TThread.CreateAnonymousThread(
      procedure
      begin
        lEvents[1].Enabled := False;
        lDisableDone.SetEvent;
      end);
    lDisabler.FreeOnTerminate := False;
    lDisabler.Start;
    Assert.IsTrue(lDrained.WaitFor(5000) = wrSignaled, 'both invalidations started waiting');
    lRelease[lFirst].SetEvent;
    Assert.AreEqual<Int64>((lOrphan - Int64(lFirst) * cSecond) * Ord(not aFaultFirst), ReadCompleted(lFirst));
    if lStopDone.WaitFor(150) = wrSignaled then Inc(lEarly);
    if lDisableDone.WaitFor(150) = wrSignaled then Inc(lEarly);
    Assert.AreEqual(0, lEarly, 'the first gate exit must not release either waiter');
    lRelease[lLast].SetEvent;
    Assert.IsTrue(lStopDone.WaitFor(5000) = wrSignaled, 'stop returned after both A writes');
    Assert.IsTrue(lDisableDone.WaitFor(5000) = wrSignaled, 'disable returned after both A writes');
    lProbe := fFake.TryLock(cKeys[2]);
    Assert.IsTrue(lProbe = nil, 'A drained while B still owned its coordinator key');
    lRelease[2].SetEvent;
    Assert.IsTrue(fA.Shutdown(5000, spWait) and fB.Shutdown(5000, spWait));
    Assert.AreEqual<Int64>(lOrphan - Int64(lLast) * cSecond, ReadCompleted(lLast));
    Assert.AreEqual<Int64>(lOrphan - 2 * cSecond, ReadCompleted(2));
    Assert.AreEqual<Integer>(Ord(aFaultFirst), fErrors);
    Assert.AreEqual(0, Integer(Length(fRuns)));
    for i := Low(lEvents) to High(lEvents) do
    begin
      Assert.AreEqual<UInt64>(0, lEvents[i].NumOfExecutionsPerformed);
      Assert.AreEqual<UInt64>(0, GetMaxCronExecutionChargesForTests(lEvents[i]));
    end;
  finally
    for i := Low(lRelease) to High(lRelease) do
    begin
      if lRelease[i] <> nil then lRelease[i].SetEvent;
    end;
    lDisabler.Free;
    lStopper.Free;
    fA.Shutdown(5000, spWait);
    fB.Shutdown(5000, spWait);
    Finish;
    lStopDone.Free;
    lDisableDone.Free;
    lDrained.Free;
    for i := Low(lRelease) to High(lRelease) do
    begin
      lRelease[i].Free;
      lEntered[i].Free;
    end;
  end;
end;

end.
