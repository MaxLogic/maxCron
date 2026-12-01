unit TestPauseResume;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, SyncObjs,
  {$ELSE}
  System.Classes, System.SyncObjs,
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron;

type
  [TestFixture]
  TTestPauseResume = class
  private
    fCron: TmaxCron;
    fStore: IMaxCronScheduleStore;
    fBaseUs, fUtcUs, fMonoUs: Int64;
    fEntered, fRelease: TEvent;
    fRuns, fAttempts: TArray<TMaxCronRunInfo>;
    fDead: TMaxCronRunInfo;
    fCount, fAttemptCount: Integer;
    procedure Start;
    procedure Finish;
    procedure AtSecond(const aSecond: Integer; const aTick: Boolean = True);
    function AddEvent(const aPlan: string): IMaxCronEvent;
    function Save: TMaxCronPersistedEvent;
    procedure Load(const aState: TMaxCronPersistedEvent);
    function Restore(const aReplace: Boolean): IMaxCronEvent;
    procedure RecordRun(aSender: IMaxCronEvent);
    procedure BlockFirst(aSender: IMaxCronEvent);
    procedure BlockManual(aSender: IMaxCronEvent);
    procedure Retry(aSender: IMaxCronEvent);
    procedure DeadLetter(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
    procedure WaitForHead;
    function QueueMixedStarts(const aEvent: IMaxCronEvent; out aThread: TThread): Boolean;
    procedure Drain;
    function Due(const aSecond: Integer): TDateTime;
    procedure CheckCharges(const aEvent: IMaxCronEvent; const aExpected: UInt64);
    procedure CheckFollower(const aKind: TmaxCronRunKind; const aSecond: Integer);
  public
    [TestCase('rate', '0')]
    [TestCase('delay', '1')]
    procedure IntervalKeepsRemaining(const aDelay: Integer);
    [TestCase('scan_all', 'scan,0')]
    [TestCase('scan_once', 'scan,1')]
    [TestCase('scan_skip', 'scan,2')]
    [TestCase('heap_all', 'heap,0')]
    [TestCase('heap_once', 'heap,1')]
    [TestCase('heap_skip', 'heap,2')]
    procedure CronSkipsMissed(const aEngine: string; const aPolicy: Integer);
    [Test] procedure PauseTwiceNoChange;
    [Test] procedure RunNowSkipIfRunning;
    [Test] procedure RunNowCountsTowardLimit;
    [Test] procedure RunNowAtLimitRefused;
    [Test] procedure RunNowStartFailureRollsBack;
    [Test] procedure RunNowDiscardRefundsOnce;
    [Test] procedure RunNowPendingAcrossRun;
    [Test] procedure SaveDuringRunNow;
    [Test] procedure CoalesceRunNowIntoScheduled;
    [TestCase('cron', '0')]
    [TestCase('interval', '1')]
    procedure CoalesceScheduledOverRunNow(const aInterval: Integer);
    [Test] procedure CoalesceRunNowOverRevoked;
    [TestCase('cron', '0')]
    [TestCase('fixed_delay', '1')]
    procedure RunNowKeepsSchedule(const aDelay: Integer);
    [Test] procedure RunNowRunContext;
    [Test] procedure RunNowValidityWindow;
    [Test] procedure RunNowDetachedOrDeleted;
    [TestCase('pause', '0')]
    [TestCase('stop', '1')]
    [TestCase('disable', '2')]
    [TestCase('delete', '3')]
    procedure QueuedRunNowAcrossPauseStopDelete(const aAction: Integer);
    [Test] procedure SaveRestorePausedBeyondInterval;
    [TestCase('negative', '-5')]
    [TestCase('overflow', '1')]
    procedure RestorePausedRemainingOutOfRange(const aCase: Integer);
    [Test] procedure RunNowCases;
    [Test] procedure NestedRunContext;
    [Test] procedure SettersWhilePaused;
    [Test] procedure StopAndRunClearPaused;
    [Test] procedure ResumeExpired;
    [TestCase('cron_merge', '0,0')]
    [TestCase('cron_replace', '0,1')]
    [TestCase('interval_merge', '1,0')]
    [TestCase('interval_replace', '1,1')]
    procedure SaveRestorePaused(const aInterval, aReplace: Integer);
    [Test] procedure RestoreLegacyRecordNotPaused;
    [Test] procedure PauseFixedDelayUntilCompletion;
    [Test] procedure PausePreservesScheduledFollower;
    [Test] procedure PauseDuringCronCatchUp;
    [TestCase('pause', '0')]
    [TestCase('stop', '1')]
    [TestCase('delete', '2')]
    procedure MainThreadQueuedRunNow(const aAction: Integer);
    [Test] procedure PauseRearmsPortableTimer;
    [TestCase('cron_overlap', '0,0')]
    [TestCase('cron_skip', '1,0')]
    [TestCase('cron_serialize', '2,0')]
    [TestCase('cron_coalesce', '3,0')]
    [TestCase('interval_overlap', '0,1')]
    [TestCase('interval_skip', '1,1')]
    [TestCase('interval_serialize', '2,1')]
    [TestCase('interval_coalesce', '3,1')]
    procedure ReviewManualStartFailsAtDue(const aMode, aInterval: Integer);
    [Test] procedure ReviewManualStartAfterRunReset;
    [Test] procedure ReviewResetManualCannotOverbook;
    [Test] procedure ReviewerQueuedMixedReset;
    [Test] procedure ReviewManualCannotTakeSelectedCronSlot;
    [TestCase('pause', '0')]
    [TestCase('pause_resume', '1')]
    procedure ReviewPauseDuringIntervalCatchUp(const aResumeImmediately: Integer);
    [TestCase('merge', '0')]
    [TestCase('replace', '1')]
    procedure ReviewPausedIntervalExpiresViaSetter(const aReplace: Integer);
    [TestCase('cron', '0')]
    [TestCase('fixed_rate', '1')]
    [TestCase('fixed_delay', '2')]
    procedure GeneratedLifecycleInteractions(const aKind: Integer);
  end;

implementation

uses
  {$IFDEF FPC}
  SysUtils,
  {$ELSE}
  System.SysUtils,
  {$ENDIF}
  maxCron.Internal.TimeZone, TestEnvironment, TestVirtualTimer, TestZoneFakes;

const
  cSecond = cCronUsPerSecond;
  cTimeoutMs = 5000;
  cName = 'pause test';
  cEachSecond = '* * * * * * *';
  cEachMinute = '* * * * *';

type
  TPauseStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fRows: TArray<TMaxCronPersistedEvent>;
  public
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  EStartFailure = class(Exception);

procedure TPauseStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  fRows := Copy(aEvents);
end;

function TPauseStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(fRows);
  Result := True;
end;

procedure TTestPauseResume.Start;
begin
  fCount := 0;
  fAttemptCount := 0;
  SetLength(fRuns, 8);
  SetLength(fAttempts, 4);
  fBaseUs := ZoneMs(2027, 1, 1, 0) * cCronUsPerMs;
  AtSecond(0, False);
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('pause UTC', TCronFixedZoneSource.Create(0))));
  SetMaxCronUtcClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMonoUs; end);
  fEntered := TEvent.Create(nil, True, False, '');
  fRelease := TEvent.Create(nil, True, False, '');
  fCron := TmaxCron.Create(ctPortable);
  fStore := TPauseStore.Create;
  fCron.ScheduleStore := fStore;
end;

procedure TTestPauseResume.Finish;
begin
  fRelease.SetEvent;
  try
    FreeAndNil(fCron);
  finally
    FreeAndNil(fRelease);
    FreeAndNil(fEntered);
    fStore := nil;
    fRuns := nil;
    fAttempts := nil;
    fDead := Default(TMaxCronRunInfo);
    SetMaxCronBeforeDispatchHook(nil);
    SetMaxCronAdmissionHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetMaxCronUtcClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

procedure TTestPauseResume.AtSecond(const aSecond: Integer; const aTick: Boolean);
begin
  fUtcUs := fBaseUs + Int64(aSecond) * cSecond;
  fMonoUs := Int64(10000 + aSecond) * cSecond;
  if aTick then fCron.TickAtUtcUs(fUtcUs);
end;

function TTestPauseResume.AddEvent(const aPlan: string): IMaxCronEvent;
begin
  Result := fCron.Add(cName);
  Result.EventPlan := aPlan;
  Result.TimeZoneId := 'UTC';
  Result.InvokeMode := imMainThread;
  Result.OnScheduleEvent := RecordRun;
end;

function TTestPauseResume.Save: TMaxCronPersistedEvent;
var
  lRows: TArray<TMaxCronPersistedEvent>;
begin
  fCron.SaveScheduleState;
  Assert.IsTrue(fStore.TryLoad(lRows));
  Assert.AreEqual<NativeInt>(1, Length(lRows), 'saved rows');
  Result := lRows[0];
end;

procedure TTestPauseResume.Load(const aState: TMaxCronPersistedEvent);
begin
  fStore.Save([aState]);
end;

function TTestPauseResume.Restore(const aReplace: Boolean): IMaxCronEvent;
var
  lEvent: IMaxCronEvent;
begin
  Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState(aReplace,
    procedure(const aBound: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
    begin
      lEvent := aBound;
      aBound.InvokeMode := imMainThread;
      aBound.OnScheduleEvent := RecordRun;
    end), 'restored rows');
  Result := lEvent;
end;

procedure TTestPauseResume.RecordRun(aSender: IMaxCronEvent);
begin
  if fCount <= High(fRuns) then
    TryGetCurrentCronRun(fRuns[fCount]);
  Inc(fCount);
end;

procedure TTestPauseResume.BlockFirst(aSender: IMaxCronEvent);
begin
  RecordRun(aSender);
  if fCount = 1 then
  begin
    fEntered.SetEvent;
    fRelease.WaitFor(3 * cTimeoutMs);
  end;
end;

procedure TTestPauseResume.BlockManual(aSender: IMaxCronEvent);
var
  lRun: TMaxCronRunInfo;
begin
  if TryGetCurrentCronRun(lRun) and (lRun.Kind = TmaxCronRunKind.rkRunNow) then
  begin
    fEntered.SetEvent;
    fRelease.WaitFor(3 * cTimeoutMs);
  end;
end;

procedure TTestPauseResume.Retry(aSender: IMaxCronEvent);
begin
  Inc(fAttemptCount);
  if fAttemptCount <= High(fAttempts) then
    TryGetCurrentCronRun(fAttempts[fAttemptCount]);
  raise EStartFailure.Create('retry this callback');
end;

procedure TTestPauseResume.DeadLetter(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
begin
  TryGetCurrentCronRun(fDead);
end;

procedure TTestPauseResume.WaitForHead;
begin
  Assert.IsTrue(fEntered.WaitFor(cTimeoutMs) = wrSignaled, 'head callback active');
end;

function TTestPauseResume.QueueMixedStarts(const aEvent: IMaxCronEvent; out aThread: TThread): Boolean;
var
  lAdmitted: Boolean;
begin
  fEntered.ResetEvent;
  lAdmitted := False;
  aThread := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        fCron.TickAtUtcUs(fUtcUs);
        lAdmitted := aEvent.RunNow;
      finally
        fEntered.SetEvent;
      end;
    end);
  aThread.FreeOnTerminate := False;
  aThread.Start;
  // TThread.WaitFor on the main thread may service the queue before the reset.
  Assert.IsTrue(fEntered.WaitFor(cTimeoutMs) = wrSignaled, 'mixed queue published');
  Result := lAdmitted;
end;

procedure TTestPauseResume.Drain;
begin
  fRelease.SetEvent;
  Assert.IsTrue(fCron.Shutdown(cTimeoutMs, spWait), 'callbacks drained');
end;

function TTestPauseResume.Due(const aSecond: Integer): TDateTime;
begin
  Result := CronInstantUsToDateTime(fBaseUs + Int64(aSecond) * cSecond);
end;

procedure TTestPauseResume.CheckCharges(const aEvent: IMaxCronEvent; const aExpected: UInt64);
begin
  Assert.AreEqual<UInt64>(aExpected, GetMaxCronExecutionChargesForTests(aEvent), 'execution charges');
end;

procedure TTestPauseResume.CheckFollower(const aKind: TmaxCronRunKind; const aSecond: Integer);
begin
  Assert.AreEqual(2, fCount, 'head and one follower');
  Assert.IsTrue(fRuns[1].Kind = aKind, 'follower kind');
  Assert.AreEqual(fBaseUs + Int64(aSecond) * cSecond, fRuns[1].ScheduledUtcUs, 'follower instant');
end;

procedure TTestPauseResume.IntervalKeepsRemaining(const aDelay: Integer);
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    if aDelay = 0 then lEvent := AddEvent('@every 60s')
    else lEvent := AddEvent('@every 60s fixed-delay');
    lEvent.Run;
    AtSecond(60);
    Assert.AreEqual(1, fCount);
    AtSecond(80);
    Assert.IsTrue(lEvent.Pause);
    Assert.IsTrue(lEvent.Paused and lEvent.Enabled);
    Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule);
    AtSecond(380);
    Assert.AreEqual(1, fCount, 'no interval while paused');
    Assert.IsTrue(lEvent.Resume);
    AtSecond(419);
    Assert.AreEqual(1, fCount, 'countdown has one second left');
    AtSecond(420);
    Assert.AreEqual(2, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.CronSkipsMissed(const aEngine: string; const aPolicy: Integer);
var
  lEvent: IMaxCronEvent;
  lPrevious: TTestEnvSnapshot;
begin
  lPrevious := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
  try
    Start;
    try
      lEvent := AddEvent(cEachMinute);
      case aPolicy of
        0: lEvent.MisfirePolicy := mpCatchUpAll;
        1: lEvent.MisfirePolicy := mpFireOnceNow;
        2: lEvent.MisfirePolicy := mpSkip;
      end;
      lEvent.Run;
      Assert.IsTrue(lEvent.Pause);
      AtSecond(60);
      AtSecond(120);
      Assert.IsTrue(lEvent.Resume);
      AtSecond(120);
      Assert.AreEqual(0, fCount, 'missed and resume-second occurrences skipped');
      Assert.AreEqual<TDateTime>(Due(180), lEvent.NextSchedule);
      AtSecond(180);
      Assert.AreEqual(1, fCount);
    finally
      Finish;
    end;
  finally
    RestoreTestEnvironmentVariable(lPrevious);
  end;
end;

procedure TTestPauseResume.PauseTwiceNoChange;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent('@every 60s').Run;
    AtSecond(20);
    Assert.IsTrue(lEvent.Pause);
    AtSecond(30);
    Assert.IsFalse(lEvent.Pause);
    lEvent.Enabled := True;
    Assert.IsTrue(lEvent.Paused, 'enabling an enabled event is a no-op');
    AtSecond(40);
    Assert.IsTrue(lEvent.Resume);
    Assert.IsFalse(lEvent.Resume);
    Assert.AreEqual<TDateTime>(Due(80), lEvent.NextSchedule);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowSkipIfRunning;
var
  lEvent: IMaxCronEvent;
  lAccepted: Boolean;
  lBefore, lAfter: TDateTime;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond);
    lEvent.OverlapMode := omSkipIfRunning;
    lAccepted := True;
    lBefore := 0;
    lAfter := 0;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if fCount = 1 then
        begin
          lBefore := aSender.NextSchedule;
          lAccepted := aSender.RunNow;
          lAfter := aSender.NextSchedule;
        end;
      end;
    lEvent.Run;
    AtSecond(1);
    Assert.IsFalse(lAccepted, 'running skip slot rejects RunNow');
    Assert.AreEqual<TDateTime>(Due(2), lBefore);
    Assert.AreEqual<TDateTime>(lBefore, lAfter);
    AtSecond(2);
    Assert.AreEqual(2, fCount);
    Assert.AreEqual<UInt64>(2, lEvent.NumOfExecutionsPerformed);
    Assert.IsTrue(fRuns[1].Kind = TmaxCronRunKind.rkScheduled);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowCountsTowardLimit;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent('@every 1s limit 2').Run;
    Assert.IsTrue(lEvent.RunNow, 'first charge is manual');
    AtSecond(1);
    AtSecond(2);
    Assert.AreEqual(2, fCount, 'exactly one scheduled run remains');
    CheckCharges(lEvent, 2);
    Assert.IsFalse(lEvent.Enabled);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowAtLimitRefused;
var
  lEvent: IMaxCronEvent;
  lAccepted, lInserted: Boolean;
begin
  Start;
  try
    lEvent := AddEvent('@every 1s limit 1');
    lInserted := False;
    // Insert a grandfathered scheduled charge after RunNow's initial limit check.
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aStage: Integer)
      begin
        if (aStage = cCronBeforeExecutionForTests) and not lInserted then
        begin
          lInserted := True;
          AtSecond(1);
        end;
      end);
    lEvent.Run;
    lAccepted := lEvent.RunNow;
    Assert.IsFalse(lAccepted, 'reservation rechecks the limit');
    Assert.AreEqual(1, fCount);
    Assert.IsFalse(lEvent.RunNow, 'already at the limit');
    Assert.IsTrue(lEvent.Enabled, 'manual refusal must not disable');
    CheckCharges(lEvent, 1);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowStartFailureRollsBack;
var
  lEvent: IMaxCronEvent;
  lRaised: Boolean;
begin
  Start;
  try
    lEvent := AddEvent('@every 1m limit 1');
    lEvent.InvokeMode := imThread;
    lEvent.Run;
    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        raise EStartFailure.Create('injected start failure');
      end);
    lRaised := False;
    try
      lEvent.RunNow;
    except
      on EStartFailure do lRaised := True;
    end;
    Assert.IsTrue(lRaised, 'start failure propagated');
    CheckCharges(lEvent, 0);
    SetMaxCronBeforeDispatchHook(nil);
    lEvent.InvokeMode := imMainThread;
    Assert.IsTrue(lEvent.RunNow, 'refunded capacity is usable');
    Assert.AreEqual(1, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowDiscardRefundsOnce;
begin
  QueuedRunNowAcrossPauseStopDelete(3);
end;

procedure TTestPauseResume.RunNowPendingAcrossRun;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond);
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.OnScheduleEvent := BlockFirst;
    lEvent.Run;
    AtSecond(1);
    WaitForHead;
    Assert.IsTrue(lEvent.RunNow);
    CheckCharges(lEvent, 2);
    lEvent.Run;
    Assert.IsTrue(fCron.Delete(lEvent));
    CheckCharges(lEvent, 0);
    Drain;
    Assert.AreEqual(1, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.SaveDuringRunNow;
var
  lEvent: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond);
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omAllowOverlap;
    lEvent.OnScheduleEvent := BlockManual;
    lEvent.Run;
    Assert.IsTrue(lEvent.RunNow);
    WaitForHead;
    lEvent.InvokeMode := imMainThread;
    AtSecond(1);
    lState := Save;
    Assert.AreEqual<TDateTime>(Due(1), lState.CompletedThrough, 'manual run cannot hold back checkpoint');
    Assert.AreEqual<UInt64>(2, lState.NumOfExecutionsPerformed, 'in-flight manual run is already durable');
    fRelease.SetEvent;
    lEvent := Restore(True);
    AtSecond(1);
    Assert.AreEqual(0, fCount, 'no replay at the checkpoint');
    AtSecond(2);
    Assert.AreEqual(1, fCount, 'next scheduled due still runs');
    Assert.AreEqual<UInt64>(3, lEvent.NumOfExecutionsPerformed);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.CoalesceRunNowIntoScheduled;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond);
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerializeCoalesce;
    lEvent.OnScheduleEvent := BlockFirst;
    lEvent.Run;
    AtSecond(1);
    WaitForHead;
    AtSecond(2);
    AtSecond(3, False);
    Assert.IsTrue(lEvent.RunNow, 'manual request merges');
    CheckCharges(lEvent, 2);
    Drain;
    CheckFollower(TMaxCronRunKind.rkScheduled, 2);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.CoalesceScheduledOverRunNow(const aInterval: Integer);
var
  lEvent: IMaxCronEvent;
  lRows: TArray<TMaxCronPersistedEvent>;
  lOtherCron: TmaxCron;
  lFollower: TMaxCronRunInfo;
  lReplayed: Boolean;
begin
  Start;
  try
    if aInterval = 0 then lEvent := AddEvent(cEachSecond + ' 2')
    else lEvent := AddEvent('@every 1s limit 2');
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerializeCoalesce;
    lEvent.OnScheduleEvent := BlockFirst;
    lEvent.Run;
    AtSecond(1, False);
    Assert.IsTrue(lEvent.RunNow, 'start the manual head');
    WaitForHead;
    Assert.IsTrue(lEvent.RunNow, 'reserve the manual follower');
    AtSecond(1);
    CheckCharges(lEvent, 2);
    fCron.SaveScheduleState;
    Assert.IsTrue(fStore.TryLoad(lRows));
    Assert.AreEqual<NativeInt>(1, Length(lRows));
    Assert.AreEqual<UInt64>(1, lRows[0].NumOfExecutionsPerformed, 'pending forecast excludes follower');
    lOtherCron := TmaxCron.Create(ctPortable);
    try
      lOtherCron.ScheduleStore := fStore;
      lReplayed := False;
      Assert.AreEqual<Integer>(1, lOtherCron.RestoreScheduleState(True,
        procedure(const aBound: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          aBound.InvokeMode := imMainThread;
          aBound.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              lReplayed := TryGetCurrentCronRun(lFollower);
            end;
        end));
      lOtherCron.TickAtUtcUs(fUtcUs);
      Assert.IsTrue(lReplayed, 'scheduled follower replays from save');
      Assert.AreEqual(fUtcUs, lFollower.ScheduledUtcUs);
      Assert.IsTrue(lFollower.Kind = TmaxCronRunKind.rkScheduled);
    finally
      lOtherCron.Free;
    end;
    Drain;
    CheckFollower(TMaxCronRunKind.rkScheduled, 1);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.CoalesceRunNowOverRevoked;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent('@every 1s');
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerializeCoalesce;
    lEvent.OnScheduleEvent := BlockFirst;
    lEvent.Run;
    AtSecond(1);
    WaitForHead;
    AtSecond(2);
    CheckCharges(lEvent, 2);
    lEvent.EventPlan := '@every 5s';
    CheckCharges(lEvent, 1);
    AtSecond(3, False);
    Assert.IsTrue(lEvent.RunNow, 'replace revoked pending ticket');
    Drain;
    CheckFollower(TMaxCronRunKind.rkRunNow, 3);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowKeepsSchedule(const aDelay: Integer);
var
  lEvent: IMaxCronEvent;
  lNext, lLast: TDateTime;
  lManualRan: Boolean;
begin
  Start;
  try
    if aDelay = 0 then
    begin
      lEvent := AddEvent(cEachMinute).Run;
      AtSecond(60);
      AtSecond(61, False);
      lNext := lEvent.NextSchedule;
      lLast := lEvent.LastExecution;
      Assert.IsTrue(lEvent.RunNow);
      Assert.AreEqual<TDateTime>(lNext, lEvent.NextSchedule);
      Assert.AreEqual<TDateTime>(lLast, lEvent.LastExecution);
      AtSecond(120);
      Assert.AreEqual(3, fCount, 'scheduled, manual, scheduled');
    end else begin
      lEvent := AddEvent('@every 60s fixed-delay');
      lEvent.OverlapMode := omAllowOverlap;
      lManualRan := False;
      lEvent.OnScheduleEvent := nil;
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        var
          lRun: TMaxCronRunInfo;
        begin
          if not TryGetCurrentCronRun(lRun) then Exit;
          if lRun.Kind = TmaxCronRunKind.rkRunNow then lManualRan := True
          else if lRun.ScheduledUtcUs = fBaseUs + 60 * cSecond then
          begin
            AtSecond(61, False);
            aSender.RunNow;
            lNext := aSender.NextSchedule;
            lLast := aSender.LastExecution;
            AtSecond(65, False);
          end;
        end;
      lNext := -1;
      lLast := -1;
      lEvent.Run;
      AtSecond(60);
      Assert.IsTrue(lManualRan);
      Assert.AreEqual<TDateTime>(0, lNext, 'in-flight fixed delay was not rearmed by manual run');
      Assert.AreEqual<TDateTime>(Due(60), lLast);
      Assert.AreEqual<TDateTime>(Due(125), lEvent.NextSchedule, 'outer completion owns rearm');
      AtSecond(124);
      Assert.AreEqual<UInt64>(2, lEvent.NumOfExecutionsPerformed);
      AtSecond(125);
      Assert.AreEqual<UInt64>(3, lEvent.NumOfExecutionsPerformed);
    end;
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowRunContext;
var
  lEvent: IMaxCronEvent;
  lRun: TMaxCronRunInfo;
  i: Integer;
begin
  Start;
  try
    lEvent := AddEvent(cEachMinute);
    lEvent.OnScheduleEvent := Retry;
    lEvent.OnDeadLetterEvent := DeadLetter;
    lEvent.RetryMaxAttempts := 2;
    lEvent.Run;
    AtSecond(10, False);
    Inc(fUtcUs, 123);
    Assert.IsTrue(lEvent.RunNow);
    Assert.AreEqual(3, fAttemptCount);
    for i := 1 to 3 do
    begin
      Assert.IsTrue(fAttempts[i].Event = lEvent);
      Assert.IsTrue(fAttempts[i].Kind = TmaxCronRunKind.rkRunNow);
      Assert.AreEqual(fUtcUs, fAttempts[i].ScheduledUtcUs);
      Assert.AreEqual<TDateTime>(Due(10), fAttempts[i].ScheduledUtc);
      Assert.AreEqual(i, fAttempts[i].Attempt);
    end;
    Assert.IsTrue(fDead.Event = lEvent);
    Assert.IsTrue(fDead.Kind = TmaxCronRunKind.rkRunNow);
    Assert.AreEqual(fUtcUs, fDead.ScheduledUtcUs);
    Assert.AreEqual(3, fDead.Attempt);
    CheckCharges(lEvent, 1);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
    Assert.IsFalse(TryGetCurrentCronRun(lRun));
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowValidityWindow;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond);
    lEvent.ValidFrom := Due(10);
    lEvent.ValidTo := Due(20);
    lEvent.Run;
    AtSecond(9, False);
    Assert.IsFalse(lEvent.RunNow, 'before ValidFrom');
    AtSecond(10, False);
    Assert.IsTrue(lEvent.RunNow, 'at ValidFrom');
    AtSecond(20, False);
    Assert.IsTrue(lEvent.RunNow, 'at ValidTo');
    AtSecond(21, False);
    Assert.IsFalse(lEvent.RunNow, 'after ValidTo');
    Assert.AreEqual(2, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowDetachedOrDeleted;
var
  lEvent: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
  lAccepted: Boolean;
begin
  Start;
  try
    lEvent := AddEvent(cEachMinute).Run;
    lState := Save;
    Assert.IsTrue(lState.Enabled);
    lAccepted := True;
    Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState(True,
      procedure(const aBound: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin
        lEvent := aBound;
        aBound.InvokeMode := imMainThread;
        aBound.OnScheduleEvent := RecordRun;
        aBound.Run;
        lAccepted := aBound.RunNow;
      end));
    Assert.IsFalse(lAccepted, 'prepared event is unpublished even when enabled by binder');
    Assert.AreEqual(0, fCount);
    Assert.IsTrue(fCron.Delete(lEvent));
    Assert.IsFalse(lEvent.RunNow);
    Assert.AreEqual(0, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.QueuedRunNowAcrossPauseStopDelete(const aAction: Integer);
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond);
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.OnScheduleEvent := BlockFirst;
    lEvent.Run;
    AtSecond(1);
    WaitForHead;
    Assert.IsTrue(lEvent.RunNow, 'serialized request admitted');
    CheckCharges(lEvent, 2);
    Assert.IsTrue(lEvent.Pause);
    case aAction of
      1: lEvent.Stop;
      2: lEvent.Enabled := False;
      3: Assert.IsTrue(fCron.Delete(lEvent));
    end;
    if aAction <> 0 then
    begin
      Assert.IsFalse(lEvent.Paused);
      Assert.IsFalse(lEvent.Resume, 'disabled or deleted event cannot resume');
    end;
    if aAction = 3 then CheckCharges(lEvent, 1);
    Drain;
    if aAction = 3 then
      Assert.AreEqual(1, fCount, 'delete discarded manual follower')
    else
      CheckFollower(TMaxCronRunKind.rkRunNow, 1);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.SaveRestorePausedBeyondInterval;
var
  lEvent, lRestored: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
  lOtherCron: TmaxCron;
begin
  Start;
  try
    lEvent := AddEvent('@every 60s');
    lEvent.ValidFrom := Due(600);
    lEvent.Run;
    AtSecond(20, False);
    Assert.IsTrue(lEvent.Pause);
    lState := Save;
    Assert.AreEqual<Int64>(580000, lState.PausedRemainingMs, 'full delay before ValidFrom');
    AtSecond(900);
    lOtherCron := TmaxCron.Create(ctPortable);
    try
      lOtherCron.ScheduleStore := fStore;
      Assert.AreEqual<Integer>(1, lOtherCron.RestoreScheduleState(True,
        procedure(const aBound: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
        begin
          lRestored := aBound;
          aBound.InvokeMode := imMainThread;
          aBound.OnScheduleEvent := RecordRun;
        end));
      Assert.IsTrue(lEvent.Resume);
      Assert.IsTrue(lRestored.Resume);
      Assert.AreEqual<TDateTime>(Due(1480), lEvent.NextSchedule);
      Assert.AreEqual<TDateTime>(lEvent.NextSchedule, lRestored.NextSchedule);
      AtSecond(1479);
      lOtherCron.TickAtUtcUs(fUtcUs);
      Assert.AreEqual(0, fCount);
      AtSecond(1480);
      lOtherCron.TickAtUtcUs(fUtcUs);
      Assert.AreEqual(2, fCount, 'same deadline on live and restored schedulers');
    finally
      lOtherCron.Free;
    end;
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RestorePausedRemainingOutOfRange(const aCase: Integer);
var
  lState: TMaxCronPersistedEvent;
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lState := Default(TMaxCronPersistedEvent);
    lState.Name := cName;
    lState.EventPlan := '@every 60s';
    lState.Enabled := True;
    lState.Paused := True;
    if aCase < 0 then lState.PausedRemainingMs := aCase
    else lState.PausedRemainingMs := High(Int64);
    Load(lState);
    lEvent := Restore(True);
    Assert.IsTrue(lEvent.Paused);
    lState := Save;
    if aCase < 0 then
      Assert.AreEqual<Int64>(0, lState.PausedRemainingMs)
    else
      Assert.AreEqual<Int64>(3652500 * Int64(cCronMsPerDay), lState.PausedRemainingMs, 'corrupt delay is bounded');
    Assert.IsTrue(lEvent.Resume);
    AtSecond(0);
    if aCase < 0 then Assert.AreEqual(1, fCount)
    else Assert.AreEqual(0, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RunNowCases;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(cEachMinute).Run;
    Assert.IsTrue(lEvent.Pause);
    Assert.IsTrue(lEvent.RunNow, 'paused event may run manually');
    Assert.IsTrue(lEvent.Paused);
    Assert.AreEqual(1, fCount);
    lEvent.Enabled := False;
    Assert.IsFalse(lEvent.RunNow);
    lEvent.OnScheduleEvent := nil;
    lEvent.Run;
    Assert.IsFalse(lEvent.RunNow, 'no callback');
    lEvent.OnScheduleEvent := RecordRun;
    Drain;
    Assert.IsFalse(lEvent.RunNow, 'scheduler closed admission');
    Assert.AreEqual(1, fCount);
    CheckCharges(lEvent, 0);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.NestedRunContext;
var
  lOuter, lInner: IMaxCronEvent;
  lBefore, lAfter: TMaxCronRunInfo;
  lAccepted: Boolean;
begin
  Start;
  try
    lOuter := AddEvent(cEachMinute);
    lInner := fCron.Add('nested manual');
    lInner.EventPlan := cEachMinute;
    lInner.TimeZoneId := 'UTC';
    lInner.InvokeMode := imMainThread;
    lInner.OnScheduleEvent := RecordRun;
    lInner.Run;
    lInner.Pause;
    lAccepted := False;
    lOuter.OnScheduleEvent := nil;
    lOuter.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        TryGetCurrentCronRun(lBefore);
        lAccepted := lInner.RunNow;
        TryGetCurrentCronRun(lAfter);
      end;
    lOuter.Run;
    AtSecond(60);
    Assert.IsTrue(lAccepted);
    Assert.IsTrue(lBefore.Event = lOuter);
    Assert.IsTrue(lAfter.Event = lOuter);
    Assert.AreEqual(lBefore.ScheduledUtcUs, lAfter.ScheduledUtcUs);
    Assert.IsTrue(fRuns[0].Event = lInner);
    Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkRunNow);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.SettersWhilePaused;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent('@every 60s').Run;
    AtSecond(20);
    Assert.IsTrue(lEvent.Pause);
    lEvent.EventPlan := '@every 10s';
    AtSecond(90);
    Assert.IsTrue(lEvent.Paused);
    Assert.AreEqual(0, fCount);
    Assert.IsTrue(lEvent.Resume);
    AtSecond(99);
    Assert.AreEqual(0, fCount);
    AtSecond(100);
    Assert.AreEqual(1, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.StopAndRunClearPaused;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent('@every 60s').Run;
    AtSecond(20);
    Assert.IsTrue(lEvent.Pause);
    lEvent.Stop;
    Assert.IsFalse(lEvent.Paused);
    Assert.IsFalse(lEvent.Resume);
    lEvent.Run;
    Assert.AreEqual<TDateTime>(Due(80), lEvent.NextSchedule);
    Assert.IsTrue(lEvent.Pause);
    lEvent.Run;
    Assert.IsFalse(lEvent.Paused);
    AtSecond(80);
    Assert.AreEqual(1, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.ResumeExpired;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond);
    lEvent.ValidTo := Due(2);
    lEvent.Run;
    Assert.IsTrue(lEvent.Pause);
    AtSecond(3);
    Assert.IsTrue(lEvent.Resume, 'resume transitions even when cron is now expired');
    Assert.IsFalse(lEvent.Enabled);
    Assert.IsFalse(lEvent.Paused);
    Assert.AreEqual(0, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.SaveRestorePaused(const aInterval, aReplace: Integer);
var
  lEvent: IMaxCronEvent;
  lSaved: TMaxCronPersistedEvent;
begin
  Start;
  try
    if aInterval = 0 then lEvent := AddEvent(cEachMinute).Run
    else lEvent := AddEvent('@every 60s').Run;
    AtSecond(20);
    Assert.IsTrue(lEvent.Pause);
    lSaved := Save;
    Assert.IsTrue(lSaved.Paused and lSaved.Enabled);
    AtSecond(125);
    if aReplace = 0 then Assert.IsTrue(fCron.Delete(lEvent));
    lEvent := Restore(aReplace <> 0);
    Assert.IsTrue(lEvent.Paused);
    Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule);
    AtSecond(240);
    Assert.AreEqual(0, fCount);
    Assert.AreEqual<TDateTime>(lSaved.CompletedThrough, Save.CompletedThrough, 'save before resume preserves checkpoint');
    Assert.IsTrue(lEvent.Resume);
    if aInterval = 0 then
    begin
      AtSecond(299);
      Assert.AreEqual(0, fCount);
      AtSecond(300);
    end else begin
      AtSecond(279);
      Assert.AreEqual(0, fCount);
      AtSecond(280);
    end;
    Assert.AreEqual(1, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.RestoreLegacyRecordNotPaused;
var
  lState: TMaxCronPersistedEvent;
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lState := Default(TMaxCronPersistedEvent);
    lState.Name := cName;
    lState.EventPlan := cEachMinute;
    lState.TimeZoneId := 'UTC';
    lState.Enabled := True;
    lState.NextSchedule := Due(60);
    Load(lState);
    lEvent := Restore(True);
    Assert.IsFalse(lEvent.Paused);
    Assert.AreEqual<TDateTime>(Due(60), lEvent.NextSchedule);
    AtSecond(60);
    Assert.AreEqual(1, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.PauseFixedDelayUntilCompletion;
var
  lEvent: IMaxCronEvent;
  lPaused, lResumed: Boolean;
begin
  Start;
  try
    lEvent := AddEvent('@every 60s fixed-delay');
    lPaused := False;
    lResumed := False;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if fCount = 1 then
        begin
          lPaused := aSender.Pause;
          AtSecond(100, False);
        end else if fCount = 2 then
        begin
          aSender.Pause;
          AtSecond(400, False);
          lResumed := aSender.Resume;
        end;
      end;
    lEvent.Run;
    AtSecond(60);
    Assert.IsTrue(lPaused);
    Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule);
    Assert.AreEqual<Int64>(60000, Save.PausedRemainingMs, 'completion supplied full fixed delay');
    AtSecond(200);
    Assert.IsTrue(lEvent.Resume);
    AtSecond(260);
    Assert.IsTrue(lResumed, 'resume while awaiting completion');
    Assert.AreEqual<TDateTime>(Due(460), lEvent.NextSchedule);
    AtSecond(459);
    Assert.AreEqual(2, fCount);
    AtSecond(460);
    Assert.AreEqual(3, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.PausePreservesScheduledFollower;
var
  lEvent: IMaxCronEvent;
begin
  Start;
  try
    lEvent := AddEvent('@every 1s');
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.OnScheduleEvent := BlockFirst;
    lEvent.Run;
    AtSecond(1);
    WaitForHead;
    AtSecond(2);
    Assert.IsTrue(lEvent.Pause);
    AtSecond(3);
    CheckCharges(lEvent, 2);
    Drain;
    CheckFollower(TMaxCronRunKind.rkScheduled, 2);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.PauseDuringCronCatchUp;
var
  lEvent: IMaxCronEvent;
  lPaused: Boolean;
begin
  Start;
  try
    fCron.DefaultMisfireCatchUpLimit := 10;
    lEvent := AddEvent(cEachSecond);
    lEvent.MisfirePolicy := mpCatchUpAll;
    lPaused := False;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if fCount = 1 then lPaused := aSender.Pause;
      end;
    lEvent.Run;
    AtSecond(3);
    Assert.IsTrue(lPaused);
    Assert.AreEqual(1, fCount, 'pause stops the rest of the catch-up pass');
    Assert.AreEqual<TDateTime>(Due(1), Save.CompletedThrough, 'paused cron keeps the selected prefix');
    Assert.IsTrue(lEvent.Resume);
    AtSecond(4);
    Assert.AreEqual(2, fCount);
    Assert.AreEqual(fUtcUs, fRuns[1].ScheduledUtcUs);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.MainThreadQueuedRunNow(const aAction: Integer);
var
  lEvent: IMaxCronEvent;
  lProducer: TThread;
  lAccepted: Boolean;
begin
  Start;
  try
    lEvent := AddEvent(cEachMinute).Run;
    lAccepted := False;
    lProducer := TThread.CreateAnonymousThread(
      procedure
      begin
        lAccepted := lEvent.RunNow;
        fEntered.SetEvent;
      end);
    lProducer.FreeOnTerminate := False;
    try
      lProducer.Start;
      WaitForHead;
      Assert.IsTrue(lAccepted);
      Assert.AreEqual(0, fCount, 'callback is still queued on the main thread');
      case aAction of
        0: Assert.IsTrue(lEvent.Pause);
        1: lEvent.Stop;
        2: Assert.IsTrue(fCron.Delete(lEvent));
      end;
      CheckSynchronize(0);
      if aAction = 2 then
      begin
        Assert.AreEqual(0, fCount);
        CheckCharges(lEvent, 0);
      end else begin
        Assert.AreEqual(1, fCount);
        Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkRunNow);
        CheckCharges(lEvent, 1);
      end;
    finally
      lProducer.Free;
    end;
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.PauseRearmsPortableTimer;
var
  lCron: TmaxCron;
  lTimer: TVirtualTimer;
  lEvent: IMaxCronEvent;
  lError: TObject;
begin
  fCount := 0;
  SetLength(fRuns, 1);
  lCron := nil;
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cVirtualStartUtcUs);
  lError := nil;
  try
    try
      lCron := TmaxCron.Create(ctPortable);
      lEvent := lCron.Add('portable pause');
      lEvent.EventPlan := '@every 3s';
      lEvent.InvokeMode := imMainThread;
      lEvent.OnScheduleEvent := RecordRun;
      lEvent.Run;
      lTimer.Start(lCron);
      lTimer.RunUntil(cVirtualStartMonoUs + cSecond);
      Assert.IsTrue(lEvent.Pause);
      lTimer.RunUntil(cVirtualStartMonoUs + 5 * cSecond);
      Assert.AreEqual(0, lTimer.TimerAdmissions, 'no admissions while paused');
      Assert.IsTrue(lEvent.Resume);
      lTimer.RunUntil(cVirtualStartMonoUs + 7 * cSecond - 1);
      Assert.AreEqual(0, fCount, 'frozen two-second countdown');
      lTimer.RunUntil(cVirtualStartMonoUs + 7 * cSecond + cCronUsPerMs);
      Assert.AreEqual(1, fCount);
      Assert.AreEqual<Int64>(cVirtualStartUtcUs + 7 * cSecond, fRuns[0].ScheduledUtcUs);
    except
      lError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    try
      FinishVirtualScenario(lTimer, lCron, lError);
    finally
      fRuns := nil;
    end;
  end;
end;

procedure TTestPauseResume.ReviewManualStartFailsAtDue(const aMode, aInterval: Integer);
var
  lEvent: IMaxCronEvent;
  lStartedHook, lRaised, lEnabledAfterRefund: Boolean;
  lState: TMaxCronPersistedEvent;
  lRestoredCount: Integer;
begin
  Start;
  try
    if aInterval = 0 then lEvent := AddEvent(cEachSecond + ' 2')
    else lEvent := AddEvent('@every 1s limit 2');
    lEvent.OverlapMode := TmaxCronOverlapMode(aMode);
    lEvent.Run;
    AtSecond(1);
    CheckCharges(lEvent, 1);
    lEvent.InvokeMode := imThread;
    lStartedHook := False;
    lRaised := False;
    SetMaxCronBeforeDispatchHook(
      procedure(const aModeValue: TmaxCronInvokeMode)
      begin
        if lStartedHook then Exit;
        lStartedHook := True;
        AtSecond(2);
        raise EStartFailure.Create('manual launch failed after the regular due check');
      end);
    try
      lEvent.RunNow;
    except
      on EStartFailure do lRaised := True;
    end;
    SetMaxCronBeforeDispatchHook(nil);
    Assert.IsTrue(lRaised, 'injected manual launch failed');
    CheckCharges(lEvent, 1);
    Assert.AreEqual(1, fCount, 'the manual callback never started');
    lEnabledAfterRefund := lEvent.Enabled;
    lState := Save;
    lEvent := Restore(True);
    AtSecond(3);
    lRestoredCount := fCount - 1;
    Assert.IsTrue(lEnabledAfterRefund, 'a provisional last charge cannot permanently disable the event');
    Assert.IsTrue(lState.Enabled, 'rollback must not persist a spurious disable');
    Assert.AreEqual(1, lRestoredCount, 'remaining scheduled execution survives restore');
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.ReviewManualStartAfterRunReset;
var
  lEvent: IMaxCronEvent;
  lManualEntered: TEvent;
begin
  Start;
  lManualEntered := TEvent.Create(nil, True, False, '');
  try
    lEvent := AddEvent(cEachSecond + ' 2');
    lEvent.OverlapMode := omSerialize;
    lEvent.InvokeMode := imThread;
    lEvent.OnScheduleEvent := BlockFirst;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lRun: TMaxCronRunInfo;
      begin
        if TryGetCurrentCronRun(lRun) and (lRun.Kind = TmaxCronRunKind.rkRunNow) then
          lManualEntered.SetEvent;
      end;
    lEvent.Run;
    AtSecond(1);
    WaitForHead;
    Assert.IsTrue(lEvent.RunNow, 'manual request pending behind old run');
    lEvent.EventPlan := cEachSecond + ' 1';
    lEvent.Run;
    CheckCharges(lEvent, 0);
    fRelease.SetEvent;
    Assert.IsTrue(lManualEntered.WaitFor(cTimeoutMs) = wrSignaled, 'old manual request started after reset');
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed, 'old manual counts as performed');
    CheckCharges(lEvent, 1);
    Assert.AreEqual(2, fCount);
    lEvent.OverlapMode := omAllowOverlap;
    lEvent.InvokeMode := imMainThread;
    AtSecond(2);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed, 'old manual consumes the new generation limit');
  finally
    Finish;
    lManualEntered.Free;
  end;
end;

procedure TTestPauseResume.ReviewResetManualCannotOverbook;
var
  lEvent: IMaxCronEvent;
  lReset: Boolean;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond + ' 1').Run;
    lReset := False;
    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        if lReset then Exit;
        lReset := True;
        lEvent.Run;
        AtSecond(1);
      end);
    Assert.IsTrue(lEvent.RunNow, 'initial generation admitted the request');
    Assert.IsTrue(lReset);
    Assert.AreEqual(1, fCount, 'stale manual request cannot exceed the new limit');
    Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkScheduled);
    CheckCharges(lEvent, 1);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.ReviewerQueuedMixedReset;
var
  lEvent: IMaxCronEvent;
  lThread: TThread;
begin
  Start;
  lThread := nil;
  try
    lEvent := AddEvent(cEachSecond + ' 2');
    lEvent.OverlapMode := omAllowOverlap;
    lEvent.Run;
    AtSecond(1, False);
    Assert.IsTrue(QueueMixedStarts(lEvent, lThread), 'manual callback queued after cron');
    Assert.AreEqual(0, fCount, 'neither old callback has started');
    CheckCharges(lEvent, 2);
    lEvent.EventPlan := cEachSecond + ' 1';
    lEvent.Run;
    CheckCharges(lEvent, 0);
    while CheckSynchronize(0) do
    begin
      // Service the queued starts in their original order.
    end;
    Assert.IsTrue(lThread.FatalException = nil, 'publication thread exit');
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed, 'old cron start consumed the new limit');
    Assert.AreEqual(1, fCount);
    Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkScheduled, 'already queued cron callback survives reset');
    CheckCharges(lEvent, 1);
  finally
    lThread.Free;
    Finish;
  end;
end;

procedure TTestPauseResume.ReviewManualCannotTakeSelectedCronSlot;
var
  lEvent: IMaxCronEvent;
  lRaced, lAccepted: Boolean;
begin
  Start;
  try
    lEvent := AddEvent(cEachSecond + ' 1').Run;
    lRaced := False;
    lAccepted := True;
    SetMaxCronAdmissionHook(
      procedure(const aSender: IMaxCronEvent; const aStage: Integer)
      begin
        if lRaced or (aStage <> cCronBeforeExecutionForTests) then Exit;
        lRaced := True;
        lAccepted := aSender.RunNow;
      end);
    AtSecond(1);
    Assert.IsTrue(lRaced, 'manual request arrived between cron selection and admission');
    Assert.IsFalse(lAccepted, 'the selected cron due keeps the last slot');
    Assert.AreEqual(1, fCount);
    Assert.IsTrue(fRuns[0].Kind = TmaxCronRunKind.rkScheduled);
    CheckCharges(lEvent, 1);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.ReviewPauseDuringIntervalCatchUp(const aResumeImmediately: Integer);
var
  lEvent: IMaxCronEvent;
  lPaused: Boolean;
begin
  Start;
  try
    fCron.DefaultMisfireCatchUpLimit := 10;
    lEvent := AddEvent('@every 1s').Run;
    lEvent.MisfirePolicy := mpDefault;
    lPaused := False;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if fCount = 1 then
        begin
          lPaused := aSender.Pause;
          if aResumeImmediately <> 0 then aSender.Resume;
        end;
      end;
    AtSecond(3);
    Assert.IsTrue(lPaused);
    Assert.AreEqual(1, fCount, 'pause stops the rest of the as-yet unadmitted interval catch-up batch');
    if aResumeImmediately = 0 then
    begin
      Assert.AreEqual<Int64>(1000, Save.PausedRemainingMs, 'countdown stays on the next unselected slot');
      AtSecond(8);
      Assert.IsTrue(lEvent.Resume);
      AtSecond(8);
      Assert.AreEqual(1, fCount, 'no replay of the reconciled batch');
      AtSecond(9);
    end else begin
      Assert.IsFalse(lEvent.Paused);
      AtSecond(4);
    end;
    Assert.AreEqual(2, fCount);
    Assert.AreEqual(fUtcUs, fRuns[1].ScheduledUtcUs);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.ReviewPausedIntervalExpiresViaSetter(const aReplace: Integer);
var
  lEvent, lOther: IMaxCronEvent;
  lState: TMaxCronPersistedEvent;
begin
  Start;
  try
    lEvent := AddEvent('@every 60s').Run;
    AtSecond(20, False);
    Assert.IsTrue(lEvent.Pause);
    lEvent.ValidTo := Due(10);
    lState := Save;
    if aReplace = 0 then Assert.IsTrue(fCron.Delete(lEvent));
    lOther := Restore(aReplace <> 0);
    Assert.IsTrue(lState.Paused, 'setter preserves pause in live event');
    Assert.IsFalse(lState.Enabled, 'expired interval was disabled');
    Assert.IsTrue(lOther.Paused, 'restore preserves stored pause');
    Assert.IsFalse(lOther.Enabled, 'restore keeps the expired event disabled');
    Assert.AreEqual<Int64>(40000, lState.PausedRemainingMs, 'live disabled pause keeps its countdown');
    Assert.AreEqual<Int64>(lState.PausedRemainingMs, Save.PausedRemainingMs, 'disabled pause round trip');
    Assert.IsTrue(lOther.Resume);
    Assert.IsFalse(lOther.Enabled, 'resuming clears pause without re-enabling');
    AtSecond(61);
    Assert.AreEqual(0, fCount);
  finally
    Finish;
  end;
end;

procedure TTestPauseResume.GeneratedLifecycleInteractions(const aKind: Integer);
type
  TAction = (acTick, acPause, acResume, acRunNow, acReset, acToggleEnabled, acExpire,
    acClearBounds, acRoundTrip, acFailLaunch, acResetDuringLaunch, acPauseInCatchUp,
    acMixedQueueReset, acRoundTripResume);
const
  cLimit = 3;
  cGeneratedSteps = 24;
var
  lMode: TmaxCronOverlapMode;
  lReplace: Boolean;
  lEvent: IMaxCronEvent;
  lSecond, lSeed, lStep, lState, lLastStep: Integer;
  lExecutionLimit: Cardinal;
  lPauseAtCallback, lPauseAccepted, lScheduledWhilePaused: Boolean;
  lLiveDues: TArray<Int64>;

  function PlanAtLimit(const aLimit: Cardinal): string;
  begin
    case aKind of
      0: Result := cEachSecond + ' ' + IntToStr(aLimit);
      1: Result := '@every 1s limit ' + IntToStr(aLimit);
    else
      Result := '@every 1s fixed-delay limit ' + IntToStr(aLimit);
    end;
  end;

  function Context(const aAction: TAction): string;
  begin
    Result := Format('kind=%d mode=%d replace=%d seed=%d step=%d action=%d',
      [aKind, Ord(lMode), Ord(lReplace), lSeed, lStep, Ord(aAction)]);
  end;

  procedure CheckState(const aContext: string);
  var
    lPerformed, lCharges: UInt64;
  begin
    lPerformed := lEvent.NumOfExecutionsPerformed;
    lCharges := GetMaxCronExecutionChargesForTests(lEvent);
    Assert.IsTrue(lPerformed <= lExecutionLimit, 'executions since reset at current limit ' + aContext);
    Assert.IsTrue(lPerformed <= lCharges, 'every start owns a current charge ' + aContext);
    Assert.IsTrue(lCharges <= lExecutionLimit, 'reservation limit ' + aContext);
    Assert.IsFalse(lScheduledWhilePaused, 'scheduled admission while paused ' + aContext);
    if lEvent.Paused then Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule, aContext);
  end;

  procedure CompareRestore(const aContext: string; const aResumePaused: Boolean);
  var
    lOther: TmaxCron;
    lOtherEvent: IMaxCronEvent;
    lOriginal: TMaxCronPersistedEvent;
    lRows: TArray<TMaxCronPersistedEvent>;
    lOtherDues: TArray<Int64>;
    lBefore, i, lOtherCalls: Integer;
  begin
    lOriginal := Save;
    lOtherCalls := 0;
    lOther := TmaxCron.Create(ctPortable);
    try
      lOther.ScheduleStore := fStore;
      Assert.AreEqual<Integer>(1, lOther.RestoreScheduleState(lReplace,
        procedure(const aBound: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
        var
          lDueBefore, lValidTo: TDateTime;
          lCountBefore, lChargesBefore: UInt64;
        begin
          lOtherEvent := aBound;
          aBound.InvokeMode := imMainThread;
          aBound.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lRun: TMaxCronRunInfo;
            begin
              Inc(lOtherCalls);
              if TryGetCurrentCronRun(lRun) and (lRun.Kind = TmaxCronRunKind.rkScheduled) then
                lOtherDues := lOtherDues + [lRun.ScheduledUtcUs];
            end;
          if lReplace then
          begin
            lValidTo := aBound.ValidTo;
            aBound.ValidTo := 0;
            aBound.Run;
            Assert.IsTrue(aBound.Enabled, 'prepared binder event reached runnable state ' + aContext);
            lDueBefore := aBound.NextSchedule;
            lCountBefore := aBound.NumOfExecutionsPerformed;
            lChargesBefore := GetMaxCronExecutionChargesForTests(aBound);
            Assert.IsFalse(aBound.RunNow, 'unpublished binder RunNow refused ' + aContext);
            Assert.AreEqual(0, lOtherCalls, 'binder did not invoke callback ' + aContext);
            Assert.AreEqual<UInt64>(lCountBefore, aBound.NumOfExecutionsPerformed, aContext);
            CheckCharges(aBound, lChargesBefore);
            Assert.AreEqual<TDateTime>(lDueBefore, aBound.NextSchedule, aContext);
            Assert.IsTrue(aBound.Enabled and not aBound.Paused, aContext);
            aBound.ValidTo := lValidTo;
          end;
        end), aContext);
      Assert.IsTrue(lOtherEvent.Paused = lOriginal.Paused, 'pause round trip ' + aContext);
      lOther.SaveScheduleState;
      Assert.IsTrue(fStore.TryLoad(lRows));
      Assert.AreEqual<NativeInt>(1, Length(lRows), aContext);
      Assert.AreEqual<Int64>(lOriginal.PausedRemainingMs, lRows[0].PausedRemainingMs,
        'countdown round trip ' + aContext);
      if aResumePaused then
      begin
        Assert.IsTrue(lOtherEvent.Resume, 'restored copy resumed ' + aContext);
        Assert.IsTrue(lEvent.Resume, 'live copy resumed ' + aContext);
        Assert.AreEqual<TDateTime>(lEvent.NextSchedule, lOtherEvent.NextSchedule,
          'resumed due after paused round trip ' + aContext);
      end;
      lBefore := Length(lLiveDues);
      Inc(lSecond);
      AtSecond(lSecond);
      lOther.TickAtUtcUs(fUtcUs);
      Assert.IsTrue(lOtherEvent.NumOfExecutionsPerformed <= lExecutionLimit, 'restored execution limit ' + aContext);
      Assert.AreEqual<NativeInt>(Length(lOtherDues), lOtherCalls, 'restored callbacks are scheduled ' + aContext);
      if aResumePaused then Assert.AreEqual<NativeInt>(1, Length(lOtherDues), 'resumed callbacks ran ' + aContext);
      Assert.AreEqual<NativeInt>(Length(lLiveDues) - lBefore, Length(lOtherDues),
        'next pass after restore ' + aContext);
      for i := 0 to High(lOtherDues) do
        Assert.AreEqual(lLiveDues[lBefore + i], lOtherDues[i], 'restored due ' + aContext);
    finally
      lOther.Free;
    end;
  end;

  procedure QueueAndReset(const aContext: string);
  var
    lThread: TThread;
    lAdmitted: Boolean;
    lBefore: Integer;
  begin
    lExecutionLimit := 2;
    lEvent.EventPlan := PlanAtLimit(lExecutionLimit);
    lEvent.Run;
    CheckState(aContext);
    lBefore := fCount;
    Inc(lSecond);
    AtSecond(lSecond, False);
    lThread := nil;
    try
      lAdmitted := QueueMixedStarts(lEvent, lThread);
      Assert.IsTrue(lAdmitted = (lMode <> omSkipIfRunning), 'mixed queue admission ' + aContext);
      CheckCharges(lEvent, 1 + Ord(lAdmitted));
      Assert.AreEqual(lBefore, fCount, 'queued work waits for drain ' + aContext);
      CheckState(aContext);
      lExecutionLimit := 1;
      lEvent.EventPlan := PlanAtLimit(lExecutionLimit);
      Assert.AreEqual<UInt64>(0, lEvent.NumOfExecutionsPerformed, 'limit lowered before any start ' + aContext);
      lEvent.Run;
      CheckState(aContext);
      while CheckSynchronize(0) do
      begin
        // Start the queued head and follower after the new generation begins.
      end;
      Assert.IsTrue(lThread.FatalException = nil, 'publication thread exit ' + aContext);
      CheckState(aContext);
      Assert.AreEqual(lBefore + Ord((aKind = 0) or lAdmitted), fCount, 'mixed queue drain ' + aContext);
      lExecutionLimit := cLimit;
      lEvent.EventPlan := PlanAtLimit(lExecutionLimit);
      lEvent.Run;
    finally
      lThread.Free;
    end;
  end;

  procedure Step(const aAction: TAction);
  var
    lBefore: Integer;
    lRaised, lHookRan: Boolean;
    lCharges: UInt64;
    lNextBefore: TDateTime;
    lContext: string;
  begin
    Inc(lStep);
    lContext := Context(aAction);
    lBefore := fCount;
    case aAction of
      acTick:
        begin
          Inc(lSecond);
          AtSecond(lSecond);
        end;
      acPause: lEvent.Pause;
      acResume: lEvent.Resume;
      acRunNow: lEvent.RunNow;
      acReset: lEvent.Run;
      acToggleEnabled: lEvent.Enabled := not lEvent.Enabled;
      acExpire: lEvent.ValidTo := Due(lSecond - 1);
      acClearBounds: lEvent.ValidTo := 0;
      acRoundTrip: CompareRestore(lContext, False);
      acRoundTripResume: CompareRestore(lContext, True);
      acMixedQueueReset: QueueAndReset(lContext);
      acFailLaunch:
        begin
          lCharges := GetMaxCronExecutionChargesForTests(lEvent);
          if lEvent.Enabled and (lEvent.ValidTo = 0) and (lCharges < lExecutionLimit) then
          begin
            lNextBefore := lEvent.NextSchedule;
            lHookRan := False;
            lRaised := False;
            SetMaxCronBeforeDispatchHook(
              procedure(const aMode: TmaxCronInvokeMode)
              begin
                if lHookRan then Exit;
                lHookRan := True;
                Inc(lSecond);
                AtSecond(lSecond);
                raise EStartFailure.Create('generated launch failure');
              end);
            try
              try
                lEvent.RunNow;
              except
                on EStartFailure do lRaised := True;
              end;
            finally
              SetMaxCronBeforeDispatchHook(nil);
            end;
            Assert.IsTrue(lRaised, 'injected launch failure ' + lContext);
            Assert.IsTrue(lEvent.Enabled, 'failed launch leaves the schedule enabled ' + lContext);
            // The nested pass can spend a separate available charge.
            Assert.AreEqual<UInt64>(lCharges + UInt64(fCount - lBefore),
              GetMaxCronExecutionChargesForTests(lEvent), 'failed launch refunded ' + lContext);
            if not lEvent.Paused and (lCharges = lExecutionLimit - 1) and (lNextBefore <= Due(lSecond)) then
              Assert.AreEqual<TDateTime>(lNextBefore, lEvent.NextSchedule, 'provisional charge preserves due ' + lContext);
            if not lEvent.Paused and (fCount = lBefore) and (lEvent.NextSchedule <= Due(lSecond)) then
            begin
              AtSecond(lSecond);
              Assert.AreEqual(lBefore + 1, fCount, 'deferred due runs after refund ' + lContext);
            end;
          end;
        end;
      acResetDuringLaunch:
        begin
          SetMaxCronBeforeDispatchHook(
            procedure(const aMode: TmaxCronInvokeMode)
            begin
              lEvent.Run;
            end);
          try
            Assert.IsTrue(lEvent.RunNow, 'reset during admitted launch ' + lContext);
          finally
            SetMaxCronBeforeDispatchHook(nil);
          end;
          Assert.AreEqual(lBefore + 1, fCount, lContext);
          Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed, lContext);
        end;
      acPauseInCatchUp:
        begin
          lPauseAccepted := False;
          lPauseAtCallback := True;
          Inc(lSecond, 3);
          AtSecond(lSecond);
          Assert.IsTrue(lPauseAccepted, 'callback paused during catch-up ' + lContext);
          Assert.AreEqual(lBefore + 1, fCount, 'catch-up stops after pause ' + lContext);
        end;
    end;
    CheckState(lContext);
  end;

begin
  for lMode := Low(TMaxCronOverlapMode) to High(TMaxCronOverlapMode) do
    for lReplace := False to True do
      for lSeed := 0 to 1 do
      begin
        Start;
        try
          fCron.DefaultMisfireCatchUpLimit := 4;
          lExecutionLimit := cLimit;
          lEvent := AddEvent(PlanAtLimit(lExecutionLimit));
          lEvent.OverlapMode := lMode;
          lPauseAtCallback := False;
          lScheduledWhilePaused := False;
          lLiveDues := nil;
          lEvent.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lRun: TMaxCronRunInfo;
            begin
              if not TryGetCurrentCronRun(lRun) then Exit;
              if lRun.Kind = TmaxCronRunKind.rkScheduled then
              begin
                lLiveDues := lLiveDues + [lRun.ScheduledUtcUs];
                lScheduledWhilePaused := lScheduledWhilePaused or aSender.Paused;
                if lPauseAtCallback then
                begin
                  lPauseAtCallback := False;
                  lPauseAccepted := aSender.Pause;
                end;
              end;
            end;
          lSecond := 0;
          lStep := 0;
          Step(acReset);
          Step(acTick);
          Step(acRunNow);
          Step(acFailLaunch);
          Step(acReset);
          Step(acResetDuringLaunch);
          Step(acMixedQueueReset);
          Step(acPause);
          Step(acTick);
          Step(acExpire);
          Step(acRoundTrip);
          Step(acClearBounds);
          if not lEvent.Enabled then Step(acToggleEnabled);
          Step(acReset);
          Step(acPauseInCatchUp);
          Step(acRoundTrip);
          Step(acRoundTripResume);
          Step(acRoundTrip);

          // Expand each prerequisite sequence with a reproducible mix of public actions.
          lState := 17 + 3 * aKind + 13 * Ord(lMode) + 77 * Ord(lReplace) + 101 * lSeed;
          lLastStep := lStep + cGeneratedSteps;
          while lStep < lLastStep do
          begin
            lState := (73 * lState + 41) mod 997;
            Step(TAction(lState mod (Ord(acFailLaunch) + 1)));
          end;
        finally
          Finish;
        end;
      end;
end;

end.
