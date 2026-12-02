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
    [Test] procedure DeleteReleaseCanStopAnotherEvent;
    [Test] procedure ManagedReferenceReentryMatrix;
    [Test] procedure ManagedReferenceFreeMatrix;
    [Test] procedure ExceptionDuringRemovalStillDrainsRecovery;
    [Test] procedure ClearReleasesAllAfterDestructorFailure;
    [Test] procedure ReplaceReleasesAllAfterDestructorFailure;
    [Test] procedure GeneratedRemovalReleaseFailures;
  end;

implementation

uses
  {$IFDEF FPC}
  Classes, SyncObjs, SysUtils,
  {$ELSE}
  System.Classes, System.IOUtils, System.SyncObjs, System.SysUtils,
  {$IFDEF LINUX}Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron.Coordination.FileLock, maxCron.Holidays, maxCron.Internal.TimeZone, TestZoneFakes;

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

procedure TTestSharedJobs.ManagedReferenceFreeMatrix;
var
  lCron: TmaxCron;
  lOther: IMaxCronEvent;
  lOriginals, lReplacements, lImmediate: Integer;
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

procedure CheckAllRemovedEventsReleased(const aReplace: Boolean);
var
  lCron: TmaxCron;
  lEvents: array[1..4] of IMaxCronEvent;
  lRemaining: TArray<IMaxCronEvent>;
  lProbe: TRemovalReleaseProbe;
  lCaught: Boolean;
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
    try
      if aReplace then
        lCron.RestoreScheduleState(True)
      else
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
