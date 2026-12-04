unit TestDispatchStartFailures;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, DateUtils, SyncObjs, SysUtils,
  {$ELSE}
  System.Classes, System.DateUtils, System.Diagnostics, System.IOUtils, System.SyncObjs, System.SysUtils,
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron, TestChildMain, TestChildProcess, TestEnvironment;

type
  [TestFixture]
  TTestDispatchStartFailures = class
  private
    procedure RunDispatchStartFailureRecovery(const aInvokeMode: TmaxCronInvokeMode);
    procedure RunDispatchStartFailureExecutionLimitRetry(const aInvokeMode: TmaxCronInvokeMode);
    procedure RunQueuedMainThreadAcquireFailureExecutionLimitRetry;
    procedure RunSerializeChainDispatchStartFailureRetry(const aInvokeMode: TmaxCronInvokeMode);
    procedure RunIsolatedAllocChild(const aSpec: string);
  public
    [Test]
    procedure DispatchStartFailure_TTask_ReleasesOverlapState;

    [Test]
    procedure DispatchStartFailure_Thread_ReleasesOverlapState;

    [Test]
    procedure DispatchStartFailure_ExecutionLimitRetry_TTask;

    [Test]
    procedure DispatchStartFailure_ExecutionLimitRetry_Thread;

    [Test]
    procedure QueuedMainThread_PreAcquireFailure_ExecutionLimitRetry;

    [Test]
    procedure SerializeChain_DispatchStartFailure_RetriesAfterRollback;

    [Test]
    procedure SerializeChain_DispatchStartFailure_RetriesAfterRollback_Repeated;

    [TestCase('ScanOnce', 'scan,1')]
    [TestCase('HeapOnce', 'heap,1')]
    [TestCase('ShadowOnce', 'shadow,1')]
    [TestCase('ScanRepeated', 'scan,3')]
    [TestCase('HeapRepeated', 'heap,3')]
    [TestCase('ShadowRepeated', 'shadow,3')]
    procedure OtherDueJobsSurviveStartFailure(const aEngine: string; const aFailThrough: Integer);

    [TestCase('Scan', 'scan')]
    [TestCase('Heap', 'heap')]
    [TestCase('Shadow', 'shadow')]
    procedure DueJobStartFailuresAcrossSchedules(const aEngine: string);

    [TestCase('Scan', 'scan')]
    [TestCase('Heap', 'heap')]
    [TestCase('Shadow', 'shadow')]
    procedure AdmissionFailureRecoveryAcrossSchedules(const aEngine: string);

    [TestCase('Serialize', 'False')]
    [TestCase('Coalesce', 'True')]
    procedure FollowerPublicationFailurePreservesQueue(const aCoalesce: Boolean);

    [TestCase('QueueControl', 'queue,0')]
    [TestCase('QueueAlloc1', 'queue,1')]
    [TestCase('QueueAlloc2', 'queue,2')]
    [TestCase('PoolControl', 'pool,0')]
    [TestCase('PoolAlloc1', 'pool,1')]
    [TestCase('PoolAlloc2', 'pool,2')]
    [TestCase('ThreadControl', 'thread,0')]
    [TestCase('ThreadAlloc1', 'thread,1')]
    [TestCase('ThreadAlloc2', 'thread,2')]
    procedure DispatchLaunchAllocationFailureReleasesExecution(const aMode: string; const aOrdinal: Integer);

    [Test]
    procedure QueuedMainThread_CallbackWinsBeforePublishRollback;

    [Test]
    procedure QueuedMainThread_RollbackWinsDuringQueuedAcquire;

    [Test]
    procedure IntervalTickAllocationFailureRestoresTickDepth;

  end;

implementation

uses
  {$IFDEF LINUX}
  {$IFNDEF FPC}
  Posix.Unistd,
  {$ENDIF}
  {$ENDIF}
  maxCron.Coordination, maxCron.Internal.TimeZone, TestZoneFakes;

procedure TTestDispatchStartFailures.RunDispatchStartFailureRecovery(const aInvokeMode: TmaxCronInvokeMode);
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFired: TEvent;
  lRaised: Boolean;
  lTriggered: Integer;
  lInjectOnce: Integer;
  lFirstAt: TDateTime;
  lSecondAt: TDateTime;
begin
  lCron := TmaxCron.Create(ctPortable);
  lFired := TEvent.Create(nil, True, False, '');
  lRaised := False;
  lTriggered := 0;
  lInjectOnce := 0;
  try
    lEvent := lCron.Add('DispatchStartFailure');
    lEvent.EventPlan := '* * * * * * * 0';
    lEvent.InvokeMode := aInvokeMode;
    lEvent.OverlapMode := omSkipIfRunning;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        TInterlocked.Increment(lTriggered);
        lFired.SetEvent;
      end;
    lEvent.Run;
    lFirstAt := lEvent.NextSchedule;

    SetMaxCronBeforeDispatchHook(
      procedure(const aDispatchMode: TmaxCronInvokeMode)
      begin
        if (aDispatchMode = aInvokeMode) and (TInterlocked.CompareExchange(lInjectOnce, 1, 0) = 0) then
          raise Exception.Create('injected dispatch-start failure');
      end);
    try
      try
        lCron.TickAt(lFirstAt);
      except
        on Exception do
          lRaised := True;
      end;
    finally
      SetMaxCronBeforeDispatchHook(nil);
    end;

    Assert.IsTrue(lRaised, 'Expected injected dispatch-start failure');

    lSecondAt := lEvent.NextSchedule;
    lCron.TickAt(lSecondAt);
    Assert.AreEqual(TWaitResult.wrSignaled, lFired.WaitFor(1500),
      'Event remained locked after dispatch-start failure');
    Assert.AreEqual(1, TInterlocked.CompareExchange(lTriggered, 0, 0),
      'Expected one successful callback after recovery tick');
  finally
    SetMaxCronBeforeDispatchHook(nil);
    lFired.Free;
    // Pre-fix behavior can wedge overlap state and block destructor forever.
    // Keep the failing test bounded; once fixed, callbacks fire and teardown runs.
    if TInterlocked.CompareExchange(lTriggered, 0, 0) > 0 then
      lCron.Free;
  end;
end;

procedure TTestDispatchStartFailures.RunDispatchStartFailureExecutionLimitRetry(const aInvokeMode: TmaxCronInvokeMode);
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFired: TEvent;
  lRaised: Boolean;
  lDispatchCount: Integer;
  lFirstAt: TDateTime;
  lSecondAt: TDateTime;
  lWaitRes: TWaitResult;
begin
  lCron := TmaxCron.Create(ctPortable);
  lFired := TEvent.Create(nil, True, False, '');
  lRaised := False;
  lDispatchCount := 0;
  try
    lEvent := lCron.Add('DispatchStartFailureLimit');
    lEvent.EventPlan := '* * * * * * * 1';
    lEvent.InvokeMode := aInvokeMode;
    lEvent.OverlapMode := omSkipIfRunning;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lFired.SetEvent;
      end;
    lEvent.Run;
    lFirstAt := lEvent.NextSchedule;

    SetMaxCronBeforeDispatchHook(
      procedure(const aDispatchMode: TmaxCronInvokeMode)
      begin
        if (aDispatchMode = aInvokeMode) and (TInterlocked.Increment(lDispatchCount) = 1) then
          raise Exception.Create('injected dispatch-start failure');
      end);
    try
      try
        lCron.TickAt(lFirstAt);
      except
        on Exception do
          lRaised := True;
      end;
    finally
      SetMaxCronBeforeDispatchHook(nil);
    end;

    Assert.IsTrue(lRaised, 'Expected injected dispatch-start failure');

    lSecondAt := IncSecond(lFirstAt, 5);
    lCron.TickAt(lSecondAt);
    lWaitRes := lFired.WaitFor(1500);
    if lWaitRes <> TWaitResult.wrSignaled then
    begin
      lCron.TickAt(IncSecond(lSecondAt, 5));
      lWaitRes := lFired.WaitFor(1500);
    end;
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes,
      'ExecutionLimit should count only actual callback executions');
    Assert.AreEqual(UInt64(1), lEvent.NumOfExecutionsPerformed,
      'Expected exactly one successful callback execution after retry');
  finally
    SetMaxCronBeforeDispatchHook(nil);
    lFired.Free;
    lCron.Free;
  end;
end;

procedure TTestDispatchStartFailures.RunQueuedMainThreadAcquireFailureExecutionLimitRetry;
var
  lCron: TmaxCron;
  lCronToFree: TmaxCron;
  lEvent: IMaxCronEvent;
  lFired: TEvent;
  lWorkerDone: TEvent;
  lFreeDone: TEvent;
  lHookInjectCount: Integer;
  lDispatchCount: Integer;
  lFirstAt: TDateTime;
  lSecondAt: TDateTime;
  lWaitRes: TWaitResult;
  lWorker: TThread;
  lFreeThread: TThread;
  lCanFreeCron: Boolean;
begin
  lCron := TmaxCron.Create(ctPortable);
  lCronToFree := nil;
  lFired := TEvent.Create(nil, True, False, '');
  lWorkerDone := TEvent.Create(nil, True, False, '');
  lFreeDone := TEvent.Create(nil, True, False, '');
  lHookInjectCount := 0;
  lDispatchCount := 0;
  lCanFreeCron := False;
  try
    lEvent := lCron.Add('QueuedPreAcquireFailure');
    lEvent.EventPlan := '* * * * * * * 1';
    lEvent.InvokeMode := imMainThread;
    lEvent.OverlapMode := omSkipIfRunning;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        TInterlocked.Increment(lDispatchCount);
        lFired.SetEvent;
      end;
    lEvent.Run;
    lFirstAt := lEvent.NextSchedule;

    SetMaxCronBeforeQueuedAcquireHook(
      procedure(const aEvent: IMaxCronEvent)
      begin
        if (aEvent = lEvent) and (TInterlocked.CompareExchange(lHookInjectCount, 1, 0) = 0) then
          raise Exception.Create('injected queued pre-acquire failure');
      end);
    try
      lWorkerDone.ResetEvent;
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lCron.TickAt(lFirstAt);
          finally
            lWorkerDone.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := True;
      lWorker.Start;

      lWaitRes := lWorkerDone.WaitFor(2000);
      Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'Worker did not run first tick');

      try
        CheckSynchronize(500);
      except
        on Exception do
          ;
      end;
    finally
      SetMaxCronBeforeQueuedAcquireHook(nil);
    end;

    Assert.AreEqual(1, TInterlocked.CompareExchange(lHookInjectCount, 0, 0),
      'Expected exactly one injected queued pre-acquire failure');

    lSecondAt := IncSecond(lFirstAt, 5);
    lWorkerDone.ResetEvent;
    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          lCron.TickAt(lSecondAt);
        finally
          lWorkerDone.SetEvent;
        end;
      end);
    lWorker.FreeOnTerminate := True;
    lWorker.Start;

    lWaitRes := lWorkerDone.WaitFor(2000);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'Worker did not run second tick');

    CheckSynchronize(500);
    lWaitRes := lFired.WaitFor(1500);
    if lWaitRes <> TWaitResult.wrSignaled then
    begin
      lWorkerDone.ResetEvent;
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lCron.TickAt(IncSecond(lSecondAt, 5));
          finally
            lWorkerDone.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := True;
      lWorker.Start;
      Assert.AreEqual(TWaitResult.wrSignaled, lWorkerDone.WaitFor(2000), 'Worker did not run retry tick');
      CheckSynchronize(500);
      lWaitRes := lFired.WaitFor(1500);
    end;

    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes,
      'ExecutionLimit should not be consumed by queued pre-acquire failure');
    Assert.AreEqual(UInt64(1), lEvent.NumOfExecutionsPerformed,
      'Expected one successful callback execution after queued failure retry');
    Assert.AreEqual(1, TInterlocked.CompareExchange(lDispatchCount, 0, 0),
      'Expected one successful callback execution after queued failure retry');
    lCanFreeCron := True;
  finally
    SetMaxCronBeforeQueuedAcquireHook(nil);
    lWorkerDone.Free;
    lFired.Free;
    if lCanFreeCron then
    begin
      lCronToFree := lCron;
      lCron := nil;
      lFreeDone.ResetEvent;
      lFreeThread := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lCronToFree.Free;
          finally
            lFreeDone.SetEvent;
          end;
        end);
      lFreeThread.FreeOnTerminate := True;
      lFreeThread.Start;
      lWaitRes := lFreeDone.WaitFor(3000);
      Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes,
        'TmaxCron.Free should not hang after queued pre-acquire failure path');
    end;
    lFreeDone.Free;
  end;
end;

procedure TTestDispatchStartFailures.RunSerializeChainDispatchStartFailureRetry(const aInvokeMode: TmaxCronInvokeMode);
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFirstStarted: TEvent;
  lFirstFinished: TEvent;
  lFirstGate: TEvent;
  lSecondStarted: TEvent;
  lDispatchAttempts: Integer;
  lCallbackCount: Integer;
  lFirstAt: TDateTime;
  lSecondAt: TDateTime;
  lThirdAt: TDateTime;
  lRetryAt: TDateTime;
  lRetryIndex: Integer;
  lWaitRes: TWaitResult;
  lCanFreeCron: Boolean;
  lWaitSw: TStopwatch;
begin
  lCron := TmaxCron.Create(ctPortable);
  lFirstStarted := TEvent.Create(nil, True, False, '');
  lFirstFinished := TEvent.Create(nil, True, False, '');
  lFirstGate := TEvent.Create(nil, True, False, '');
  lSecondStarted := TEvent.Create(nil, True, False, '');
  lDispatchAttempts := 0;
  lCallbackCount := 0;
  lCanFreeCron := False;
  try
    lEvent := lCron.Add('SerializeFinalizeDispatchFailure');
    lEvent.EventPlan := '* * * * * * * 0';
    lEvent.InvokeMode := aInvokeMode;
    lEvent.OverlapMode := omSerialize;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lRunNo: Integer;
      begin
        lRunNo := TInterlocked.Increment(lCallbackCount);
        if lRunNo = 1 then
        begin
          lFirstStarted.SetEvent;
          lFirstGate.WaitFor(3000);
          lFirstFinished.SetEvent;
        end else begin
          lSecondStarted.SetEvent;
        end;
      end;
    lEvent.Run;
    lFirstAt := lEvent.NextSchedule;

    SetMaxCronBeforeDispatchHook(
      procedure(const aDispatchMode: TmaxCronInvokeMode)
      begin
        if (aDispatchMode = aInvokeMode) and (TInterlocked.Increment(lDispatchAttempts) = 2) then
          raise Exception.Create('injected serialize-chain dispatch-start failure');
      end);
    try
      lCron.TickAt(lFirstAt);
      lWaitRes := lFirstStarted.WaitFor(2000);
      Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'First serialized callback did not start');

      lSecondAt := lEvent.NextSchedule;
      lCron.TickAt(lSecondAt);
      lThirdAt := lEvent.NextSchedule;
      lFirstGate.SetEvent;
      lWaitRes := lFirstFinished.WaitFor(2000);
      Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'First serialized callback did not finish');

      lWaitSw := TStopwatch.StartNew;
      while (TInterlocked.CompareExchange(lDispatchAttempts, 0, 0) < 2) and
        (lWaitSw.ElapsedMilliseconds < 2000) do
        TThread.Sleep(10);
    finally
      SetMaxCronBeforeDispatchHook(nil);
    end;

    if TInterlocked.CompareExchange(lDispatchAttempts, 0, 0) < 2 then
      lCanFreeCron := True;
    Assert.IsTrue(TInterlocked.CompareExchange(lDispatchAttempts, 0, 0) >= 2,
      'Expected injected dispatch-start failure in serialized finalize chain');
    lRetryAt := lThirdAt;
    for lRetryIndex := 0 to 5 do
    begin
      lCron.TickAt(lRetryAt);
      lWaitRes := lSecondStarted.WaitFor(500);
      if lWaitRes = TWaitResult.wrSignaled then
        Break;
      lRetryAt := IncSecond(lRetryAt, 1);
    end;
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes,
      'Serialized chain should recover after dispatch-start rollback');
    Assert.AreEqual(2, TInterlocked.CompareExchange(lCallbackCount, 0, 0),
      'Expected exactly two callback executions after retry');
    lCanFreeCron := True;
  finally
    SetMaxCronBeforeDispatchHook(nil);
    lFirstGate.SetEvent;
    lSecondStarted.Free;
    lFirstGate.Free;
    lFirstFinished.Free;
    lFirstStarted.Free;
    if lCanFreeCron then
      lCron.Free;
  end;
end;

procedure TTestDispatchStartFailures.DispatchStartFailure_TTask_ReleasesOverlapState;
begin
  RunDispatchStartFailureRecovery(imTTask);
end;

procedure TTestDispatchStartFailures.DispatchStartFailure_Thread_ReleasesOverlapState;
begin
  RunDispatchStartFailureRecovery(imThread);
end;

procedure TTestDispatchStartFailures.DispatchStartFailure_ExecutionLimitRetry_TTask;
begin
  RunDispatchStartFailureExecutionLimitRetry(imTTask);
end;

procedure TTestDispatchStartFailures.DispatchStartFailure_ExecutionLimitRetry_Thread;
begin
  RunDispatchStartFailureExecutionLimitRetry(imThread);
end;

procedure TTestDispatchStartFailures.QueuedMainThread_PreAcquireFailure_ExecutionLimitRetry;
begin
  RunQueuedMainThreadAcquireFailureExecutionLimitRetry;
end;

procedure TTestDispatchStartFailures.SerializeChain_DispatchStartFailure_RetriesAfterRollback;
begin
  RunSerializeChainDispatchStartFailureRetry(imThread);
end;

procedure TTestDispatchStartFailures.SerializeChain_DispatchStartFailure_RetriesAfterRollback_Repeated;
var
  lIndex: Integer;
begin
  for lIndex := 1 to 10 do
    RunSerializeChainDispatchStartFailureRetry(imThread);
end;


procedure TTestDispatchStartFailures.OtherDueJobsSurviveStartFailure(const aEngine: string; const aFailThrough: Integer);
const
  cFailure = 'injected start failure for the first due job';
var
  lCron: TmaxCron;
  lFirst, lSecond: IMaxCronEvent;
  lSavedEngine: TTestEnvSnapshot;
  lStartUs: Int64;
  lFirstCalls, lSecondCalls, lAttempts: Integer;
  lSawFailure: Boolean;
  i: Integer;
begin
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  lCron := nil;
  lFirstCalls := 0;
  lSecondCalls := 0;
  lAttempts := 0;
  lStartUs := CronDateTimeToInstantUs(EncodeDate(2035, 1, 1));
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    SetMaxCronUtcClockHook(
      function: Int64
      begin
        Result := lStartUs;
      end);
    lCron := TmaxCron.Create(ctPortable);
    lFirst := lCron.Add('first', '* * * * * * * 0',
      procedure(aEvent: IMaxCronEvent)
      begin
        Inc(lFirstCalls);
      end);
    lSecond := lCron.Add('second', '* * * * * * * 0',
      procedure(aEvent: IMaxCronEvent)
      begin
        Inc(lSecondCalls);
      end);
    lFirst.TimeZoneId := 'UTC';
    lSecond.TimeZoneId := 'UTC';
    lFirst.InvokeMode := imMainThread;
    lSecond.InvokeMode := imMainThread;
    lFirst.OverlapMode := omSkipIfRunning;
    lSecond.OverlapMode := omSkipIfRunning;
    lFirst.Run;
    lSecond.Run;

    for i := 1 to aFailThrough + 2 do
    begin
      lAttempts := 0;
      lSawFailure := False;
      if i <= aFailThrough then
        SetMaxCronBeforeDispatchHook(
          procedure(const aMode: TmaxCronInvokeMode)
          begin
            Inc(lAttempts);
            if lAttempts = 1 then
              raise EInvalidOp.Create(cFailure);
          end)
      else
        SetMaxCronBeforeDispatchHook(nil);

      try
        lCron.TickAtUtcUs(lStartUs + Int64(i) * cCronUsPerSecond);
      except
        on E: EInvalidOp do
        begin
          if E.Message <> cFailure then
            raise;
          lSawFailure := True;
        end;
      end;

      Assert.AreEqual(i <= aFailThrough, lSawFailure, 'The tick must still report the dispatch-start failure');
      Assert.AreEqual(i, lSecondCalls, Format('The second job must fire in pass %d', [i]));
      if i <= aFailThrough then
      begin
        Assert.AreEqual(2, lAttempts, 'Both due jobs must be attempted');
        Assert.AreEqual(0, lFirstCalls, 'A failed start cannot invoke the first job');
      end else begin
        Assert.AreEqual(i - aFailThrough, lFirstCalls, 'The first job must remain scheduled after rollback');
      end;
    end;
  finally
    SetMaxCronBeforeDispatchHook(nil);
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

procedure TTestDispatchStartFailures.DueJobStartFailuresAcrossSchedules(const aEngine: string);
const
  cSeed = $105A1F2;
  cJobs = 3;
  cFailure = 'generated dispatch-start failure';
var
  lCron: TmaxCron;
  lEvents: array[1..cJobs] of IMaxCronEvent;
  lCalls, lExpectedCalls, lOrder: array[1..cJobs] of Integer;
  lSavedEngine: TTestEnvSnapshot;
  lClockUs, lMonoUs: Int64;
  lRandom: UInt32;
  lKinds, lIntervalIndex, lFailurePosition, lFailThrough, lPass, lAttempts: Integer;
  lCallIndex, lOrderCount, lPattern: Integer;
  lFailedJob: Boolean;
  lReportedStart: string;
  lFailures, lCase: string;
  lCallback: TmaxCronNotifyProc;
  lFault: TmaxCronBeforeDispatchHook;

  function NextRandom: UInt32;
  begin
    lRandom := lRandom xor (lRandom shl 13);
    lRandom := lRandom xor (lRandom shr 17);
    lRandom := lRandom xor (lRandom shl 5);
    Result := lRandom;
  end;

  function ShouldFail(const aPosition: Integer): Boolean;
  begin
    Result := (lPass <= lFailThrough) and
      ((lFailurePosition = cJobs + 1) or (aPosition = lFailurePosition));
  end;

  procedure RunCase;
  var
    i, lPassIndex, lFirstFailurePosition: Integer;
  begin
    lCron := TmaxCron.Create(ctPortable);
    try
      lClockUs := CronDateTimeToInstantUs(EncodeDate(2035, 1, 1));
      lMonoUs := 10000000;
      lOrderCount := 0;
      lIntervalIndex := Integer(NextRandom mod cJobs) + 1;
      for i := 1 to cJobs do
      begin
        lCalls[i] := 0;
        lExpectedCalls[i] := 0;
        if (lKinds = 1) or ((lKinds = 2) and (i = lIntervalIndex)) or
          ((lKinds = 3) and (i <> lIntervalIndex)) then
          lEvents[i] := lCron.AddInterval(IntToStr(i), 1000, lCallback)
        else begin
          lEvents[i] := lCron.Add(IntToStr(i), '* * * * * * * 0', lCallback);
          lEvents[i].TimeZoneId := 'UTC';
        end;
        lEvents[i].InvokeMode := imMainThread;
        lEvents[i].OverlapMode := omSkipIfRunning;
        lEvents[i].Run;
      end;

      for lPassIndex := 0 to lFailThrough + 2 do
      begin
        lPass := lPassIndex;
        lAttempts := 0;
        lReportedStart := '';
        if lPass > 0 then
          SetMaxCronBeforeDispatchHook(lFault);
        Inc(lMonoUs, cCronUsPerSecond);
        Inc(lClockUs, cCronUsPerSecond);
        try
          lCron.TickAtUtcUs(lClockUs);
        except
          on E: EInvalidOp do
          begin
            if not E.Message.StartsWith(cFailure) then
              raise;
            lReportedStart := E.Message;
          end;
        end;

        if lPass = 0 then
        begin
          Assert.AreEqual(cJobs, lOrderCount, lCase + ' warmup count');
          for i := 1 to cJobs do
            Assert.AreEqual(1, lCalls[i], lCase + ' warmup per-job count');
          lExpectedCalls := lCalls;
          Continue;
        end;

        lFirstFailurePosition := lFailurePosition;
        if lFailurePosition = cJobs + 1 then
          lFirstFailurePosition := 1;
        if lPass <= lFailThrough then
          Assert.AreEqual(cFailure + IntToStr(lFirstFailurePosition), lReportedStart, lCase)
        else
          Assert.AreEqual('', lReportedStart, lCase);
        if lAttempts <> cJobs then
          lFailures := lFailures + Format('%s pass %d attempted %d of %d jobs. ',
            [lCase, lPass, lAttempts, cJobs]);
        for i := 1 to cJobs do
        begin
          lFailedJob := ShouldFail(i);
          lCallIndex := lOrder[i];
          if not lFailedJob then
            Inc(lExpectedCalls[lCallIndex]);
          if lCalls[lCallIndex] <> lExpectedCalls[lCallIndex] then
            lFailures := lFailures + Format('%s pass %d job %d expected %d got %d. ',
              [lCase, lPass, lCallIndex, lExpectedCalls[lCallIndex], lCalls[lCallIndex]]);
        end;
      end;
    finally
      SetMaxCronBeforeDispatchHook(nil);
      lCron.Free;
    end;
  end;

begin
  lCallback :=
    procedure(aEvent: IMaxCronEvent)
    begin
      lCallIndex := Integer(aEvent.Id - lEvents[1].Id + 1);
      Inc(lCalls[lCallIndex]);
      if lPass = 0 then
      begin
        Inc(lOrderCount);
        lOrder[lOrderCount] := lCallIndex;
      end;
    end;
  lFault :=
    procedure(const aMode: TmaxCronInvokeMode)
    begin
      Inc(lAttempts);
      if (lPass <= lFailThrough) and
        ((lFailurePosition = cJobs + 1) or (lAttempts = lFailurePosition)) then
        raise EInvalidOp.Create(cFailure + IntToStr(lAttempts));
    end;
  lRandom := cSeed;
  lFailures := '';
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    SetMaxCronUtcClockHook(
      function: Int64
      begin
        Result := lClockUs;
      end);
    SetMaxCronMonotonicClockHook(
      function: Int64
      begin
        Result := lMonoUs;
      end);

    for lKinds := 0 to 3 do
      for lFailurePosition := 1 to cJobs + 1 do
        for lPattern := 0 to 1 do
        begin
          lFailThrough := 1;
          if lPattern = 1 then
            lFailThrough := 2 + Integer(NextRandom mod 3);
          lCase := Format('%s seed=%x kinds=%d position=%d duration=%d',
            [aEngine, cSeed, lKinds, lFailurePosition, lFailThrough]);
          RunCase;
        end;
  finally
    SetMaxCronMonotonicClockHook(nil);
    SetMaxCronUtcClockHook(nil);
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
  Assert.AreEqual('', lFailures);
end;

type
  EAdmissionFailure = class(Exception);

  TAdmissionWake = class
    Previous: TNotifyEvent;
    procedure Wake(aSender: TObject);
  end;

threadvar
  gFailPublishedWake: Boolean;
  {$IFNDEF FPC}
  gKeepUnpublishedProc: Boolean;
  {$ENDIF}

procedure TAdmissionWake.Wake(aSender: TObject);
begin
  if gFailPublishedWake then
  begin
    gFailPublishedWake := False;
    raise EAdmissionFailure.Create('published wake');
  end;
  if Assigned(Previous) then
    Previous(aSender);
end;

function RetainAdmissionMarker(const aMarker: IInterface): TmaxCronDeadLetterProc;
begin
  Result :=
    procedure(aEvent: IMaxCronEvent; const aError: string; const aAttempts: Integer)
    begin
      Assert.IsTrue(aMarker <> nil, 'dead-letter handler owns its marker');
    end;
end;

procedure TTestDispatchStartFailures.AdmissionFailureRecoveryAcrossSchedules(const aEngine: string);
const
  cJobs = 3;
  cWakeAfterPublish = 5;
  {$IFNDEF FPC}
  cRetainedQueue = 6;
  {$ENDIF}
var
  lSavedEngine: TTestEnvSnapshot;
  lWake: TAdmissionWake;
  lMarker: TInterfacedObject;
  lKeepMarker: IInterface;
  {$IFNDEF FPC}
  lRetainedProc: TThreadProcedure;
  {$ENDIF}
  lUtcUs, lMonoUs: Int64;
  lLayout, lTarget, lPoint: Integer;

  procedure RunCase;
  var
    lCron: TmaxCron;
    lJobs: array[0..cJobs - 1] of IMaxCronEvent;
    lCalls: array[0..cJobs - 1] of Integer;
    lCallback: TmaxCronNotifyProc;
    lDone: TEvent;
    lThread: TThread;
    lCase, lExpectedError, lError: string;
    lPass, lJob, lKind, lExpected: Integer;
  begin
    lCase := Format('%s layout=%d target=%d point=%d', [aEngine, lLayout, lTarget, lPoint]);
    lUtcUs := CronDateTimeToInstantUs(EncodeDate(2035, 1, 1));
    lMonoUs := 10000000;
    lCron := TmaxCron.Create(ctPortable);
    lDone := TEvent.Create(nil, True, False, '');
    try
      lCallback :=
        procedure(aSender: IMaxCronEvent)
        begin
          Inc(lCalls[StrToInt(aSender.Name)]);
        end;
      for lJob := 0 to cJobs - 1 do
      begin
        lCalls[lJob] := 0;
        lKind := lLayout;
        if lLayout = 3 then
          lKind := lJob;
        case lKind of
          0:
            begin
              lJobs[lJob] := lCron.Add(IntToStr(lJob), '* * * * * * * 0', lCallback);
              lJobs[lJob].TimeZoneId := 'UTC';
            end;
          1: lJobs[lJob] := lCron.AddInterval(IntToStr(lJob), 1000, lCallback, ivFixedDelay);
          2: lJobs[lJob] := lCron.AddInterval(IntToStr(lJob), 1000, lCallback, ivFixedRate);
        end;
        if lJob = lTarget then
        begin
          lJobs[lJob].OnDeadLetterProc := RetainAdmissionMarker(lKeepMarker);
          case lKind of
            0: lJobs[lJob].EventPlan := '* * * * * * * 2';
            1: lJobs[lJob].EventPlan := '@every 1s fixed-delay limit 2';
            2: lJobs[lJob].EventPlan := '@every 1s fixed-rate limit 2';
          end;
        end;
        lJobs[lJob].InvokeMode := imMainThread;
        lJobs[lJob].OverlapMode := omSerialize;
        lJobs[lJob].Run;
      end;

      lExpectedError := 'admission point ' + IntToStr(lPoint);
      if lPoint >= cWakeAfterPublish then
        lExpectedError := 'published wake';
      SetMaxCronAdmissionHook(
        procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
        begin
          if aEvent <> lJobs[lTarget] then
            Exit;
          if (lPoint >= cWakeAfterPublish) and (aPoint = cCronBeforePublishForTests) then
          begin
            gFailPublishedWake := True;
            {$IFNDEF FPC}
            gKeepUnpublishedProc := lPoint = cRetainedQueue;
            {$ENDIF}
          end else if aPoint = lPoint then
            raise EAdmissionFailure.Create(lExpectedError);
        end);
      for lPass := 1 to 3 do
      begin
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        if lPass = 1 then
        begin
          lThread := TThread.CreateAnonymousThread(
            procedure
            begin
              try
                try
                  lCron.TickAtUtcUs(lUtcUs);
                except
                  on E: EAdmissionFailure do
                    lError := E.Message;
                end;
              finally
                lDone.SetEvent;
              end;
            end);
          lThread.FreeOnTerminate := False;
          try
            lThread.Start;
            Assert.IsTrue(lDone.WaitFor(5000) = wrSignaled, lCase + ' dispatch timeout');
            Assert.AreEqual(lExpectedError, lError, lCase + ' exact propagated failure');
          finally
            lThread.Free;
            SetMaxCronAdmissionHook(nil);
          end;
          while CheckSynchronize(0) do
          begin
            // Drain every published closure, including the rejected target.
          end;
        end else begin
          lCron.TickAtUtcUs(lUtcUs);
        end;
        for lJob := 0 to cJobs - 1 do
        begin
          lExpected := lPass;
          if lJob = lTarget then
            Dec(lExpected);
          Assert.AreEqual(lExpected, lCalls[lJob], Format('%s pass=%d job=%d', [lCase, lPass, lJob]));
          Assert.IsTrue(GetMaxCronCompletedThroughForTests(lJobs[lJob]) = lUtcUs,
            Format('%s pass=%d job=%d unsettled due', [lCase, lPass, lJob]));
        end;
      end;
    finally
      SetMaxCronAdmissionHook(nil);
      lDone.Free;
      lCron.Free;
      for lJob := 0 to cJobs - 1 do
        lJobs[lJob] := nil;
    end;
  end;

begin
  lMarker := TInterfacedObject.Create;
  lKeepMarker := lMarker;
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  lWake := TAdmissionWake.Create;
  lWake.Previous := WakeMainThread;
  {$IFNDEF FPC}
  var lPreviousSynchronize := TThread.OnSynchronize;
  {$ENDIF}
  try
    {$IFNDEF FPC}
    TThread.OnSynchronize :=
      procedure(aThreadId: TThreadID; var aQueue, aForce: Boolean;
        var aMethod: TThreadMethod; var aProc: TThreadProcedure)
      begin
        if Assigned(lPreviousSynchronize) then
          lPreviousSynchronize(aThreadId, aQueue, aForce, aMethod, aProc);
        if gKeepUnpublishedProc and aQueue and aForce then
        begin
          // Retain the original procedure without delivering it, as the RTL can
          // do on allocation failure. Queue a no-op so the RTL frees its record.
          gKeepUnpublishedProc := False;
          lRetainedProc := aProc;
          aProc :=
            procedure
            begin
              // The original callback was never published.
            end;
        end;
      end;
    {$ENDIF}
    WakeMainThread := lWake.Wake;
    SetTestEnvironmentVariable('MAXCRON_ENGINE', aEngine);
    SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
    for lLayout := 0 to 3 do
      for lTarget := 0 to cJobs - 1 do
        for lPoint := cCronBeforeExecutionForTests to {$IFDEF FPC}cWakeAfterPublish{$ELSE}cRetainedQueue{$ENDIF} do
        begin
          RunCase;
          {$IFNDEF FPC}
          Assert.IsTrue(Assigned(lRetainedProc) = (lPoint = cRetainedQueue), 'retained RTL procedure');
          {$ENDIF}
          Assert.AreEqual(1, lMarker.RefCount, Format('%s layout=%d target=%d point=%d retained event',
            [aEngine, lLayout, lTarget, lPoint]));
          {$IFNDEF FPC}
          lRetainedProc := nil;
          {$ENDIF}
        end;
  finally
    {$IFNDEF FPC}
    TThread.OnSynchronize := lPreviousSynchronize;
    lRetainedProc := nil;
    {$ENDIF}
    WakeMainThread := lWake.Previous;
    SetMaxCronMonotonicClockHook(nil);
    SetMaxCronUtcClockHook(nil);
    RestoreTestEnvironmentVariable(lSavedEngine);
    lWake.Free;
  end;
end;


procedure TTestDispatchStartFailures.FollowerPublicationFailurePreservesQueue(const aCoalesce: Boolean);
var
  lCron: TmaxCron;
  lJob, lPeer: IMaxCronEvent;
  lEntered, lRelease, lDrained: TEvent;
  lCalls, lPeerCalls: Integer;
  lStartUs, lUtcUs: Int64;
  lOrder: string;
  lRaised: Boolean;
  i: Integer;
begin
  lStartUs := CronDateTimeToInstantUs(EncodeDate(2035, 1, 1));
  lUtcUs := lStartUs;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lEntered := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lDrained := TEvent.Create(nil, True, False, '');
  try
    lCalls := 0;
    lPeerCalls := 0;
    lJob := lCron.Add('serialized', '* * * * * * * 5',
      procedure(aSender: IMaxCronEvent)
      var
        lDueUs, lMonoUs: Int64;
      begin
        if CurrentMaxCronOccurrenceForTests(lDueUs, lMonoUs) then
          lOrder := lOrder + IntToStr((lDueUs - lStartUs) div cCronUsPerSecond);
        Inc(lCalls);
        if lCalls = 1 then
        begin
          lEntered.SetEvent;
          lRelease.WaitFor(5000);
        end;
        if lCalls in [3, 5] then
          lDrained.SetEvent;
      end);
    lPeer := lCron.Add('peer', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lPeerCalls);
      end);
    lJob.TimeZoneId := 'UTC';
    lPeer.TimeZoneId := 'UTC';
    lJob.InvokeMode := imThread;
    lPeer.InvokeMode := imMainThread;
    lJob.OverlapMode := omSerialize;
    lJob.Run;
    lPeer.Run;
    for i := 1 to 3 do
    begin
      Inc(lUtcUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      if i = 1 then
        Assert.IsTrue(lEntered.WaitFor(5000) = wrSignaled, 'head callback entered');
    end;
    if aCoalesce then
      lJob.OverlapMode := omSerializeCoalesce;
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aEvent = lJob) and (aPoint = cCronBeforePendingPublishForTests) then
          raise EAdmissionFailure.Create('pending queue publication');
      end);
    lRaised := False;
    Inc(lUtcUs, cCronUsPerSecond);
    try
      lCron.TickAtUtcUs(lUtcUs);
    except
      on E: EAdmissionFailure do
        lRaised := E.Message = 'pending queue publication';
    end;
    Assert.IsTrue(lRaised, 'failed exactly at pending queue publication');
    Assert.AreEqual(4, lPeerCalls, 'peer ran on the failed pass');
    SetMaxCronAdmissionHook(nil);
    lRelease.SetEvent;
    Assert.IsTrue(lDrained.WaitFor(5000) = wrSignaled, 'both earlier followers survived');
    lDrained.ResetEvent;
    lJob.OverlapMode := omSerialize;
    for i := 1 to 2 do
    begin
      Inc(lUtcUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
    end;
    Assert.IsTrue(lDrained.WaitFor(5000) = wrSignaled, 'next two healthy passes fired');
    Assert.IsTrue(lCron.Shutdown(5000, spWait), 'all five callbacks settled');
    Assert.AreEqual('12356', lOrder, 'surviving deadlines in order');
    Assert.AreEqual(6, lPeerCalls, 'peer kept ticking');
    Assert.IsTrue(GetMaxCronCompletedThroughForTests(lJob) = lUtcUs, 'failed ticket settled');
  finally
    SetMaxCronAdmissionHook(nil);
    lRelease.SetEvent;
    try
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'cleanup could not drain serialized executions');
      lCron.Free;
    finally
      SetMaxCronUtcClockHook(nil);
      lEntered.Free;
      lRelease.Free;
      lDrained.Free;
    end;
  end;
end;

procedure TTestDispatchStartFailures.RunIsolatedAllocChild(const aSpec: string);
var
  lBaseTemp, lDir, lLogPath, lDiagnostic: string;
  lId: TGUID;
  lChild: TTestChildProcess;
  lExitCode: Integer;
  lLog: TStringList;
begin
  if CreateGUID(lId) <> 0 then
    raise Exception.Create('Could not create unique temp directory GUID');
  {$IFDEF FPC}
  lBaseTemp := GetTempDir(False);
  {$ELSE}
  lBaseTemp := TPath.GetTempPath;
  {$ENDIF}
  lDir := TestChildPath(ExcludeTrailingPathDelimiter(lBaseTemp),
    'maxcron-alloc-' + StringReplace(StringReplace(GUIDToString(lId), '{', '', [rfReplaceAll]), '}', '', [rfReplaceAll]));
  if not ForceDirectories(lDir) then
    raise Exception.Create('Could not create temp directory: ' + lDir);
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
    Assert.AreEqual(0, lExitCode, Format('Alloc child %s failed (exit=%d): %s', [aSpec, lExitCode, lDiagnostic]));
  finally
    lChild.Free;
    lLogPath := TestChildPath(lDir, 'out.log');
    if FileExists(lLogPath) then
      DeleteFile(lLogPath);
    RemoveTestChildDirectory(lDir);
  end;
end;

procedure TTestDispatchStartFailures.DispatchLaunchAllocationFailureReleasesExecution(
  const aMode: string; const aOrdinal: Integer);
begin
  RunIsolatedAllocChild(aMode + ':' + IntToStr(aOrdinal));
end;

procedure TTestDispatchStartFailures.QueuedMainThread_CallbackWinsBeforePublishRollback;
begin
  RunIsolatedAllocChild('winner:1');
end;

procedure TTestDispatchStartFailures.QueuedMainThread_RollbackWinsDuringQueuedAcquire;
begin
  RunIsolatedAllocChild('rollback-wins:1');
end;

type
  IThrowingFollowerClosure = interface
    ['{D74C52E1-A6F4-4B19-9431-2B79E5C1D204}']
    procedure Invoke(aSender: IMaxCronEvent);
  end;

  TThrowingFollowerClosure = class(TInterfacedObject, IThrowingFollowerClosure)
  private
    fArmed: PInteger;
    fRaised: PInteger;
    fCalls: PInteger;
    fWatchEvent: IMaxCronEvent;
    fLockViolation: PInteger;
  public
    constructor Create(const aArmed, aRaised, aCalls: PInteger;
      const aWatchEvent: IMaxCronEvent = nil; const aLockViolation: PInteger = nil);
    function _Release: Integer; {$IF Defined(FPC) and not Defined(MSWINDOWS)}cdecl;{$ELSE}stdcall;{$ENDIF}
    procedure Invoke(aSender: IMaxCronEvent);
    procedure FreeInstance; override;
  end;

constructor TThrowingFollowerClosure.Create(const aArmed, aRaised, aCalls: PInteger;
  const aWatchEvent: IMaxCronEvent; const aLockViolation: PInteger);
begin
  inherited Create;
  fArmed := aArmed;
  fRaised := aRaised;
  fCalls := aCalls;
  fWatchEvent := aWatchEvent;
  fLockViolation := aLockViolation;
end;

function TThrowingFollowerClosure._Release: Integer;
var
  lThread: TThread;
  lDone: TEvent;
  lFreeNow: Boolean;
  lWatch: IMaxCronEvent;
begin
  if (fWatchEvent <> nil) and (fLockViolation <> nil) and
    (TInterlocked.CompareExchange(fArmed^, 0, 0) <> 0) then
  begin
    lWatch := fWatchEvent;
    lFreeNow := False;
    lDone := TEvent.Create(nil, True, False, '');
    try
      lThread := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lFreeNow := MaxCronEventLockAvailableForTests(lWatch);
          finally
            lDone.SetEvent;
          end;
        end);
      lThread.FreeOnTerminate := False;
      try
        lThread.Start;
        if lDone.WaitFor(3000) = wrSignaled then
          lThread.WaitFor;
      finally
        lThread.Free;
      end;
    finally
      lDone.Free;
      lWatch := nil;
    end;
    if not lFreeNow then
      TInterlocked.Increment(fLockViolation^);
  end;
  Result := inherited _Release;
end;

procedure TThrowingFollowerClosure.Invoke(aSender: IMaxCronEvent);
begin
  TInterlocked.Increment(fCalls^);
end;

procedure TThrowingFollowerClosure.FreeInstance;
var
  lArmed, lRaised: PInteger;
begin
  lArmed := fArmed;
  lRaised := fRaised;
  inherited;
  if TInterlocked.CompareExchange(lArmed^, 0, 0) <> 0 then
  begin
    TInterlocked.Increment(lRaised^);
    raise EAdmissionFailure.Create('follower callback release boom');
  end;
end;

procedure AssignFollowerMarkerCallback(const aEvent: IMaxCronEvent;
  const aArmed, aRaised, aCalls: PInteger; const aLockViolation: PInteger = nil);
var
  lOwner: IThrowingFollowerClosure;
  lProc: TmaxCronNotifyProc;
begin
  if aLockViolation <> nil then
    lOwner := TThrowingFollowerClosure.Create(aArmed, aRaised, aCalls, aEvent, aLockViolation)
  else
    lOwner := TThrowingFollowerClosure.Create(aArmed, aRaised, aCalls);
  // Represent the method reference with an explicit owner so a throwing final
  // release cannot leak a compiler-generated capture object.
  lOwner._AddRef;
  Move(lOwner, lProc, SizeOf(Pointer));
  aEvent.OnScheduleProc := lProc;
end;

procedure VerifyThrowingFollowerReleaseDrainsChain;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lEntered, lRelease, lDrained: TEvent;
  lUtcUs: Int64;
  lCalls, lArmed, lRaised, lReleaseLockViolations: Integer;
  lCounts: TMaxCronExecutionCountsForTests;
  lWaitSw: TStopwatch;
  i: Integer;
begin
  lUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 2, 1));
  lCalls := 0;
  lArmed := 0;
  lRaised := 0;
  ResetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lEntered := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lDrained := TEvent.Create(nil, True, False, '');
  try
    lEvent := lCron.Add('ThrowingFollowerChain', '* * * * * * * 4',
      procedure(aSender: IMaxCronEvent)
      var
        lNo: Integer;
      begin
        lNo := TInterlocked.Increment(lCalls);
        if lNo = 1 then
        begin
          lEntered.SetEvent;
          lRelease.WaitFor(5000);
        end;
        if lNo = 4 then
          lDrained.SetEvent;
      end);
    lEvent.TimeZoneId := 'UTC';
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.Run;

    // 1. Start head on a background thread and hold it open.
    Inc(lUtcUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    Assert.AreEqual(TWaitResult.wrSignaled, lEntered.WaitFor(5000), 'head callback did not start');

    // 2. Queue successor f1 (will roll back on handoff).
    Inc(lUtcUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);

    // 3. Queue follower f2 owning the sole reference to a throwing callback closure,
    //    then replace event.OnScheduleProc before queuing follower f3 so f2 is sole owner.
    AssignFollowerMarkerCallback(lEvent, @lArmed, @lRaised, @lCalls);
    Inc(lUtcUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if TInterlocked.Increment(lCalls) = 4 then
          lDrained.SetEvent;
      end;

    // 4. Queue follower f3 behind f2; all 4 slots (head + f1 + f2 + f3) are now reserved
    //    and every follower holds a background live pin.
    Inc(lUtcUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);

    // 5. Arm f2's callback release failure and inject handoff failure on f1.
    //    DrainExecutionChain must still finish f3 so its reservation and live pin release.
    TInterlocked.Exchange(lArmed, 1);
    SetMaxCronBeforeDispatchHook(
      procedure(const aDispatchMode: TmaxCronInvokeMode)
      begin
        if aDispatchMode = imThread then
          raise EAdmissionFailure.Create('injected handoff failure before f2/f3 drain');
      end);
    lRelease.SetEvent;

    lWaitSw := TStopwatch.StartNew;
    while (lWaitSw.ElapsedMilliseconds < 5000) and
      ((TInterlocked.CompareExchange(lRaised, 0, 0) < 1) or
       (GetMaxCronExecutionCountsForTests.RolledBack < 3)) do
      TThread.Sleep(10);
    SetMaxCronBeforeDispatchHook(nil);

    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(1, TInterlocked.CompareExchange(lRaised, 0, 0),
      'follower f2 callback destructor did not raise during DrainExecutionChain');
    Assert.AreEqual(3, lCounts.RolledBack,
      'all three unstarted executions (f1, f2, f3) must roll back despite f2 release raising');

    // 6. Verify all 3 rolled-back reservations were refunded by running 3 more executions
    //    (reaching execution limit 4) and shutting down cleanly (proving f3 live pin released).
    for i := 1 to 3 do
    begin
      Inc(lUtcUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
    end;
    Assert.AreEqual(TWaitResult.wrSignaled, lDrained.WaitFor(5000),
      'f3 reservation was stranded by f2 throwing during DrainExecutionChain');
    Assert.IsTrue(lCron.Shutdown(5000, spWait),
      'shutdown timed out: f3 live pin was stranded by f2 throwing during DrainExecutionChain');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Leaked, 'execution leaked during throwing follower drain');
    Assert.AreEqual(4, TInterlocked.CompareExchange(lCalls, 0, 0),
      'expected 4 total executions after refunding f1, f2, and f3');
  finally
    TInterlocked.Exchange(lArmed, 0);
    SetMaxCronBeforeDispatchHook(nil);
    lRelease.SetEvent;
    lCron.Shutdown(5000, spWait);
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    lEntered.Free;
    lRelease.Free;
    lDrained.Free;
  end;

  // Part 2: successful serialized handoff where replacing the successor's previous
  // callback throws on final release must still settle the head and start the successor.
  lUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 2, 2));
  lCalls := 0;
  lArmed := 0;
  lRaised := 0;
  lReleaseLockViolations := 0;
  ResetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lEntered := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lDrained := TEvent.Create(nil, True, False, '');
  try
    lEvent := lCron.Add('ThrowingHandoffRelease', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent)
      var
        lNo: Integer;
      begin
        lNo := TInterlocked.Increment(lCalls);
        if lNo = 1 then
        begin
          lEntered.SetEvent;
          lRelease.WaitFor(5000);
        end;
        if lNo in [2, 3] then
          lDrained.SetEvent;
      end);
    lEvent.TimeZoneId := 'UTC';
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.Run;

    // 1. Start head on background thread and hold it open.
    Inc(lUtcUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    Assert.AreEqual(TWaitResult.wrSignaled, lEntered.WaitFor(5000),
      'handoff head callback did not start');

    // 2. Queue successor f1 owning the sole reference to a throwing callback closure,
    //    then replace event.OnScheduleProc before releasing head so ApplyTerminal's
    //    lPreviousProc release raises during successful handoff (and every _Release
    //    verifies fLock is not held).
    AssignFollowerMarkerCallback(lEvent, @lArmed, @lRaised, @lCalls, @lReleaseLockViolations);
    Inc(lUtcUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        if TInterlocked.Increment(lCalls) = 3 then
          lDrained.SetEvent;
      end;

    TInterlocked.Exchange(lArmed, 1);
    lRelease.SetEvent;
    Assert.AreEqual(TWaitResult.wrSignaled, lDrained.WaitFor(5000),
      'successor f1 was stranded when lPreviousProc release raised during serialized handoff');
    lWaitSw := TStopwatch.StartNew;
    while (lWaitSw.ElapsedMilliseconds < 5000) and
      (TInterlocked.CompareExchange(lRaised, 0, 0) < 1) do
      TThread.Sleep(10);
    Assert.AreEqual(1, TInterlocked.CompareExchange(lRaised, 0, 0),
      'successor previous callback release did not raise during handoff');
    Assert.AreEqual(0, TInterlocked.CompareExchange(lReleaseLockViolations, 0, 0),
      'serialized handoff invoked callback _Release while holding fLock');

    // 3. Prove fRunning was released cleanly by firing a third tick and shutting down.
    lDrained.ResetEvent;
    Inc(lUtcUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    Assert.AreEqual(TWaitResult.wrSignaled, lDrained.WaitFor(5000),
      'event remained wedged after throwing handoff callback release');
    Assert.IsTrue(lCron.Shutdown(5000, spWait),
      'shutdown timed out after throwing handoff callback release');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Leaked, 'execution leaked during throwing handoff release');
    Assert.AreEqual(3, TInterlocked.CompareExchange(lCalls, 0, 0),
      'expected head, handed-off successor, and follow-up tick to all complete');
  finally
    TInterlocked.Exchange(lArmed, 0);
    lRelease.SetEvent;
    lCron.Shutdown(5000, spWait);
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    lEntered.Free;
    lRelease.Free;
    lDrained.Free;
  end;
end;

type
  TDispatchMemoryStore = class(TInterfacedObject, IMaxCronScheduleStore)
  public
    Saved: TArray<TMaxCronPersistedEvent>;
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

procedure TDispatchMemoryStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  Saved := Copy(aEvents);
end;

function TDispatchMemoryStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(Saved);
  Result := Length(aEvents) > 0;
end;

procedure VerifyDetachedRollbackDoesNotSettleLiveRetry;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStoreObj: TDispatchMemoryStore;
  lStore: IMaxCronScheduleStore;
  lSeed: TMaxCronPersistedEvent;
  lEntered, lRelease, lWorkerDone: TEvent;
  lWorker: TThread;
  lBaseUtcUs, lUtcUs, lMonoUs: Int64;
  lCalls, lHookHits: Integer;
  lCaught: Boolean;
  lCounts: TMaxCronExecutionCountsForTests;
begin
  // Scenario A: old rolled-back detached execution must not settle a retry that is already running.
  lBaseUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 3, 1));
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  lCalls := 0;
  lHookHits := 0;
  ResetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lEntered := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lStoreObj := TDispatchMemoryStore.Create;
  lStore := lStoreObj;
  try
    lCron.ScheduleStore := lStore;
    lSeed := Default(TMaxCronPersistedEvent);
    lSeed.Name := 'rollback-live-retry';
    lSeed.EventPlan := '@every 1s';
    lSeed.Enabled := False;
    lSeed.InvokeMode := imThread;
    lSeed.OverlapMode := omSerialize;
    lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + cCronUsPerSecond) div cCronUsPerMs];
    lStoreObj.Save([lSeed]);
    Assert.AreEqual(1, lCron.RestoreScheduleState(True,
      procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        lEvent := aTarget;
        aTarget.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
            lEntered.SetEvent;
            lRelease.WaitFor(5000);
          end;
      end), 'Scenario A restore failed');

    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        if aMode = imThread then
          raise EAdmissionFailure.Create('first launch fails before worker starts');
      end);
    SetMaxCronAdmissionHook(
      procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint = cCronAfterSlotReleaseForTests) and (TInterlocked.Increment(lHookHits) = 1) then
        begin
          // Before the rolled-back execution reaches SettleAndDispatchFollowers,
          // claim the requeued ticket and hold its callback running on a new worker.
          SetMaxCronBeforeDispatchHook(nil);
          SetMaxCronAdmissionHook(nil);
          lCron.TickAtUtcUs(lUtcUs);
          Assert.AreEqual(TWaitResult.wrSignaled, lEntered.WaitFor(5000),
            'Scenario A retry callback did not enter before old rollback unwound');
        end;
      end);

    lCaught := False;
    try
      lCron.TickAtUtcUs(lUtcUs);
    except
      on E: EAdmissionFailure do
        lCaught := True;
    end;
    Assert.IsTrue(lCaught, 'Scenario A expected injected launch failure');
    Assert.AreEqual(1, TInterlocked.CompareExchange(lHookHits, 0, 0), 'Scenario A hook did not fire');

    // Old rollback has now completed SettleAndDispatchFollowers while retry is still running.
    // The running occurrence must still be journaled (not settled by the old rollback).
    lCron.SaveScheduleState;
    Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario A saved row count');
    Assert.AreEqual(1, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
      'Old rollback settled the live retry while its callback was still running');
    Assert.IsTrue(lStoreObj.Saved[0].DetachedIntervalDueUtcMs[0] =
      (lBaseUtcUs + cCronUsPerSecond) div cCronUsPerMs, 'Scenario A journaled timestamp');

    lRelease.SetEvent;
    Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario A shutdown timed out');
    lCron.SaveScheduleState;
    Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
      'Scenario A detached journal not empty after retry finished');
    Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0), 'Scenario A call count');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Leaked, 'Scenario A leaked executions');
  finally
    SetMaxCronBeforeDispatchHook(nil);
    SetMaxCronAdmissionHook(nil);
    lRelease.SetEvent;
    lCron.ScheduleStore := nil;
    lCron.Shutdown(5000, spWait);
    lCron.Free;
    lEvent := nil;
    lStore := nil;
    lEntered.Free;
    lRelease.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
  end;

  // Scenario B: old rolled-back detached execution must not refund a newer retry's
  // pending reservation on a capped (limit 1) interval before that retry starts.
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  lCalls := 0;
  lHookHits := 0;
  ResetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lWorkerDone := TEvent.Create(nil, True, False, '');
  lStoreObj := TDispatchMemoryStore.Create;
  lStore := lStoreObj;
  lWorker := nil;
  try
    lCron.ScheduleStore := lStore;
    lSeed := Default(TMaxCronPersistedEvent);
    lSeed.Name := 'rollback-reserved-retry';
    lSeed.EventPlan := '@every 1s limit 1';
    lSeed.Enabled := True;
    lSeed.InvokeMode := imMainThread;
    lSeed.OverlapMode := omSerialize;
    lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + cCronUsPerSecond) div cCronUsPerMs];
    lStoreObj.Save([lSeed]);
    Assert.IsTrue(lCron.RestoreScheduleState(True,
      procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        lEvent := aTarget;
        aTarget.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end;
      end) = 1, 'Scenario B restore failed');

    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);

    SetMaxCronAdmissionHook(
      procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint = cCronBeforePublishForTests) and (TInterlocked.CompareExchange(lHookHits, 0, 0) = 0) then
        begin
          TInterlocked.Exchange(lHookHits, 1);
          raise EAdmissionFailure.Create('first ForceQueue publish fails');
        end;
        if (aPoint = cCronAfterSlotReleaseForTests) and (TInterlocked.CompareExchange(lHookHits, 0, 0) = 1) then
        begin
          TInterlocked.Exchange(lHookHits, 2);
          SetMaxCronAdmissionHook(nil);
          // Re-claim and reserve the detached ticket while old rollback has not yet
          // reached SettleAndDispatchFollowers. Main thread has not pumped CheckSynchronize.
          lCron.TickAtUtcUs(lUtcUs);
        end;
      end);

    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          try
            lCron.TickAtUtcUs(lUtcUs);
          except
            on E: EAdmissionFailure do
              lCaught := True;
          end;
        finally
          lWorkerDone.SetEvent;
        end;
      end);
    lWorker.FreeOnTerminate := False;
    lCaught := False;
    lWorker.Start;
    Assert.AreEqual(TWaitResult.wrSignaled, lWorkerDone.WaitFor(5000), 'Scenario B worker timed out');
    Assert.IsTrue(lCaught, 'Scenario B expected injected publish failure');
    Assert.AreEqual(2, TInterlocked.CompareExchange(lHookHits, 0, 0), 'Scenario B hook sequence mismatch');

    // Old rollback has finished unwinding while retry is still queued (reserved, unstarted).
    // Advancing clock and ticking must NOT admit an ordinary occurrence beyond limit 1.
    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain queued detached retry callback.
    end;
    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain any post-limit check.
    end;
    Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
      'Old rollback refunded retry reservation, allowing a second execution past limit 1');
    Assert.IsFalse(lEvent.Enabled, 'Scenario B capped event did not retire at limit 1');
    lCron.SaveScheduleState;
    Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
      'Scenario B detached journal not empty after retry finished');
    lWorker.WaitFor;
    Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario B shutdown timed out');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Leaked, 'Scenario B leaked executions');
  finally
    SetMaxCronAdmissionHook(nil);
    if lWorker <> nil then
    begin
      lWorker.WaitFor;
      lWorker.Free;
    end;
    lCron.ScheduleStore := nil;
    lCron.Shutdown(5000, spWait);
    lCron.Free;
    lEvent := nil;
    lStore := nil;
    lWorkerDone.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
  end;

  // Scenario C: pre-publication failure on a detached occurrence must not let the
  // same pass's ordinary admission steal the slot on a capped (limit 1) interval.
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  lCalls := 0;
  lHookHits := 0;
  ResetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lWorkerDone := TEvent.Create(nil, True, False, '');
  lStoreObj := TDispatchMemoryStore.Create;
  lStore := lStoreObj;
  lWorker := nil;
  try
    lCron.ScheduleStore := lStore;
    lSeed := Default(TMaxCronPersistedEvent);
    lSeed.Name := 'rollback-same-pass-cap';
    lSeed.EventPlan := '@every 1s limit 1';
    lSeed.Enabled := True;
    lSeed.InvokeMode := imMainThread;
    lSeed.OverlapMode := omSerialize;
    lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + cCronUsPerSecond) div cCronUsPerMs];
    lStoreObj.Save([lSeed]);
    Assert.IsTrue(lCron.RestoreScheduleState(True,
      procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        lEvent := aTarget;
        aTarget.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end;
      end) = 1, 'Scenario C restore failed');

    // Advance so BOTH detached +1s and ordinary +1s are due in the same pass.
    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);

    SetMaxCronAdmissionHook(
      procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint = cCronBeforePublishForTests) and (TInterlocked.Increment(lHookHits) = 1) then
          raise EAdmissionFailure.Create('detached pre-publish failure in same pass');
      end);

    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          try
            lCron.TickAtUtcUs(lUtcUs);
          except
            on E: EAdmissionFailure do
              lCaught := True;
          end;
        finally
          lWorkerDone.SetEvent;
        end;
      end);
    lWorker.FreeOnTerminate := False;
    lCaught := False;
    lWorker.Start;
    Assert.AreEqual(TWaitResult.wrSignaled, lWorkerDone.WaitFor(5000), 'Scenario C worker timed out');
    Assert.IsTrue(lCaught, 'Scenario C expected injected detached pre-publish failure');
    SetMaxCronAdmissionHook(nil);
    lWorker.WaitFor;

    while CheckSynchronize(0) do
    begin
      // Pump any callback that might have been admitted in the failed pass.
    end;
    Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
      'Ordinary admission stole the limit-1 slot after detached pre-publish rollback in same pass');

    // Retry pass must deliver the detached occurrence once, then retire at limit 1.
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain detached retry callback.
    end;
    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain post-limit check.
    end;
    Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
      'Scenario C exceeded execution limit 1 across detached retry and ordinary schedule');
    Assert.IsFalse(lEvent.Enabled, 'Scenario C capped event did not retire at limit 1');
    lCron.SaveScheduleState;
    Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
      'Scenario C detached journal not empty after retry finished');
    Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario C shutdown timed out');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Leaked, 'Scenario C leaked executions');
  finally
    SetMaxCronAdmissionHook(nil);
    if lWorker <> nil then
    begin
      lWorker.WaitFor;
      lWorker.Free;
    end;
    lCron.ScheduleStore := nil;
    lCron.Shutdown(5000, spWait);
    lCron.Free;
    lEvent := nil;
    lStore := nil;
    lWorkerDone.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
  end;

  // Scenario D: settling an unstarted detached retry (e.g. callback cleared before
  // retry) must unpark the ordinary capacity wake so reattaching the callback fires.
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  lCalls := 0;
  lHookHits := 0;
  ResetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lWorkerDone := TEvent.Create(nil, True, False, '');
  lStoreObj := TDispatchMemoryStore.Create;
  lStore := lStoreObj;
  lWorker := nil;
  try
    lCron.ScheduleStore := lStore;
    lSeed := Default(TMaxCronPersistedEvent);
    lSeed.Name := 'rollback-clear-callback-unpark';
    lSeed.EventPlan := '@every 1s limit 1';
    lSeed.Enabled := True;
    lSeed.InvokeMode := imMainThread;
    lSeed.OverlapMode := omSerialize;
    lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + cCronUsPerSecond) div cCronUsPerMs];
    lStoreObj.Save([lSeed]);
    Assert.IsTrue(lCron.RestoreScheduleState(True,
      procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        lEvent := aTarget;
        aTarget.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end;
      end) = 1, 'Scenario D restore failed');

    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);

    SetMaxCronAdmissionHook(
      procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint = cCronBeforePublishForTests) and (TInterlocked.Increment(lHookHits) = 1) then
          raise EAdmissionFailure.Create('detached pre-publish failure before callback clear');
      end);

    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          try
            lCron.TickAtUtcUs(lUtcUs);
          except
            on E: EAdmissionFailure do
              lCaught := True;
          end;
        finally
          lWorkerDone.SetEvent;
        end;
      end);
    lWorker.FreeOnTerminate := False;
    lCaught := False;
    lWorker.Start;
    Assert.AreEqual(TWaitResult.wrSignaled, lWorkerDone.WaitFor(5000), 'Scenario D worker timed out');
    Assert.IsTrue(lCaught, 'Scenario D expected injected detached pre-publish failure');
    SetMaxCronAdmissionHook(nil);
    lWorker.WaitFor;

    // Clear callback before the detached retry: retry settles via cadNotAdmitted
    // without reserving or starting, and must unpark the ordinary capacity wake.
    lEvent.OnScheduleProc := nil;
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain any synchronization items.
    end;
    Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0), 'Scenario D cleared callback ran');
    Assert.IsTrue(lEvent.Enabled, 'Scenario D event should remain enabled with unused limit 1');

    // Reattach callback and advance clock: unparked ordinary wake must fire once, then retire.
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        TInterlocked.Increment(lCalls);
      end;
    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain unparked ordinary callback.
    end;
    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain post-limit check.
    end;
    Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
      'Ordinary interval remained permanently parked after unstarted detached retry settled');
    Assert.IsFalse(lEvent.Enabled, 'Scenario D capped event did not retire after ordinary execution');
    lCron.SaveScheduleState;
    Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
      'Scenario D detached journal not empty');
    Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario D shutdown timed out');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Leaked, 'Scenario D leaked executions');
  finally
    SetMaxCronAdmissionHook(nil);
    if lWorker <> nil then
    begin
      lWorker.WaitFor;
      lWorker.Free;
    end;
    lCron.ScheduleStore := nil;
    lCron.Shutdown(5000, spWait);
    lCron.Free;
    lEvent := nil;
    lStore := nil;
    lWorkerDone.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
  end;
end;

procedure VerifyClaimedRetryAndNoCallbackExpiry;
var
  lCron, lRestoredCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStoreObj: TDispatchMemoryStore;
  lStore: IMaxCronScheduleStore;
  lSeed: TMaxCronPersistedEvent;
  lW1Pause, lW1Resume, lW1Done, lW2Pause, lW2Resume, lW2Done: TEvent;
  lW1, lW2: TThread;
  lBaseUtcUs, lUtcUs, lMonoUs: Int64;
  lSeen: TArray<Int64>;
  lHits, lCalls: Integer;
  lFailHandoff: Integer;
  lSavedAtBoundary: Boolean;
  lBoundaryDetached: Integer;
  {$IFNDEF FPC}
  lPreviousAppException: TNotifyEvent;
  {$ENDIF}
  lCounts: TMaxCronExecutionCountsForTests;
begin
  // Scenario E: claimed retry B (DetachedPending cleared, not yet reserved) must block
  // original tick's submission of C so serialized detached replay never runs out of order.
  lBaseUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 4, 1));
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  lHits := 0;
  lFailHandoff := 0;
  lSeen := nil;
  ResetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lW1Pause := TEvent.Create(nil, True, False, '');
  lW1Resume := TEvent.Create(nil, True, False, '');
  lW1Done := TEvent.Create(nil, True, False, '');
  lW2Pause := TEvent.Create(nil, True, False, '');
  lW2Resume := TEvent.Create(nil, True, False, '');
  lW2Done := TEvent.Create(nil, True, False, '');
  lStoreObj := TDispatchMemoryStore.Create;
  lStore := lStoreObj;
  lW1 := nil;
  lW2 := nil;
  try
    lCron.ScheduleStore := lStore;
    lSeed := Default(TMaxCronPersistedEvent);
    lSeed.Name := 'claimed-retry-order';
    lSeed.EventPlan := '@every 1s';
    lSeed.Enabled := False;
    lSeed.InvokeMode := imMainThread;
    lSeed.OverlapMode := omSerialize;
    lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
    lSeed.DetachedIntervalDueUtcMs := [
      (lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs,
      (lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs,
      (lBaseUtcUs + 3 * cCronUsPerSecond) div cCronUsPerMs];
    lStoreObj.Save([lSeed]);
    Assert.IsTrue(lCron.RestoreScheduleState(True,
      procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        lEvent := aTarget;
        aTarget.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          var
            lDueUs, lMonoDueUs: Int64;
          begin
            if CurrentMaxCronOccurrenceForTests(lDueUs, lMonoDueUs) then
            begin
              SetLength(lSeen, Length(lSeen) + 1);
              lSeen[High(lSeen)] := lDueUs;
            end;
          end;
      end) = 1, 'Scenario E restore failed');

    SetMaxCronAdmissionHook(
      procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
      var
        lHit: Integer;
      begin
        if aPoint = cCronBeforeExecutionForTests then
        begin
          lHit := TInterlocked.Increment(lHits);
          if lHit = 3 then
          begin
            // Pause W1 after admitting A and B, before submitting C.
            lW1Pause.SetEvent;
            lW1Resume.WaitFor(5000);
          end else if lHit = 4 then
          begin
            // Pause W2 after claiming B (DetachedPending cleared), before reserving B.
            lW2Pause.SetEvent;
            lW2Resume.WaitFor(5000);
          end;
        end else if (aPoint = cCronBeforePublishForTests) and
          (TInterlocked.CompareExchange(lFailHandoff, 0, 0) = 1) then
        begin
          TInterlocked.Exchange(lFailHandoff, 2);
          raise EAdmissionFailure.Create('handoff publish of B failed');
        end;
      end);

    lW1 := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          lCron.TickAtUtcUs(lUtcUs);
        finally
          lW1Done.SetEvent;
        end;
      end);
    lW1.FreeOnTerminate := False;
    lW1.Start;
    Assert.AreEqual(TWaitResult.wrSignaled, lW1Pause.WaitFor(5000), 'W1 did not pause before C');

    // Pump A on main thread and fail handoff to B so B rolls back and frees fRunning.
    TInterlocked.Exchange(lFailHandoff, 1);
    {$IFNDEF FPC}
    lPreviousAppException := ApplicationHandleException;
    ApplicationHandleException := nil;
    {$ENDIF}
    try
      try
        while CheckSynchronize(0) do
        begin
          // Run A and trigger B handoff rollback.
        end;
      except
        on E: EAdmissionFailure do
        begin
          // Expected on FPC where CheckSynchronize propagates queued exceptions.
        end;
      end;
    finally
      {$IFNDEF FPC}
      ApplicationHandleException := lPreviousAppException;
      {$ENDIF}
    end;
    Assert.AreEqual(2, TInterlocked.CompareExchange(lFailHandoff, 0, 0), 'B handoff failure did not fire');
    Assert.AreEqual(1, Integer(Length(lSeen)), 'Only A should have run so far');

    // Start W2 to claim B (clearing B.DetachedPending) and pause before reserving B.
    lW2 := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          lCron.TickAtUtcUs(lUtcUs);
        finally
          lW2Done.SetEvent;
        end;
      end);
    lW2.FreeOnTerminate := False;
    lW2.Start;
    Assert.AreEqual(TWaitResult.wrSignaled, lW2Pause.WaitFor(5000), 'W2 did not pause after claiming B');

    // Release W1 (submitting C) while W2 holds B claimed-but-unreserved.
    lW1Resume.SetEvent;
    Assert.AreEqual(TWaitResult.wrSignaled, lW1Done.WaitFor(5000), 'W1 did not finish');
    while CheckSynchronize(0) do
    begin
      // Pump any callback W1 might have queued.
    end;
    Assert.AreEqual(1, Integer(Length(lSeen)),
      'C ran ahead of claimed-but-unreserved retry B');

    // Release W2 (submitting B), then run final tick for C.
    SetMaxCronAdmissionHook(nil);
    lW2Resume.SetEvent;
    Assert.AreEqual(TWaitResult.wrSignaled, lW2Done.WaitFor(5000), 'W2 did not finish');
    while CheckSynchronize(0) do
    begin
      // Drain B.
    end;
    lCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain C.
    end;
    Assert.AreEqual(3, Integer(Length(lSeen)), 'Expected A, B, C deliveries');
    Assert.IsTrue(lSeen[0] = lBaseUtcUs + 1 * cCronUsPerSecond, 'Slot 0 must be A');
    Assert.IsTrue(lSeen[1] = lBaseUtcUs + 2 * cCronUsPerSecond, 'Slot 1 must be B');
    Assert.IsTrue(lSeen[2] = lBaseUtcUs + 3 * cCronUsPerSecond, 'Slot 2 must be C');
    lW1.WaitFor;
    lW2.WaitFor;
    Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario E shutdown timed out');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Leaked, 'Scenario E leaked executions');
  finally
    SetMaxCronAdmissionHook(nil);
    lW1Resume.SetEvent;
    lW2Resume.SetEvent;
    if lW1 <> nil then
    begin
      lW1.WaitFor;
      lW1.Free;
    end;
    if lW2 <> nil then
    begin
      lW2.WaitFor;
      lW2.Free;
    end;
    lCron.ScheduleStore := nil;
    lCron.Shutdown(5000, spWait);
    lCron.Free;
    lEvent := nil;
    lStore := nil;
    lW1Pause.Free;
    lW1Resume.Free;
    lW1Done.Free;
    lW2Pause.Free;
    lW2Resume.Free;
    lW2Done.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
  end;

  // Scenario F: fixed-rate interval expiring with no callback must never journal
  // unreserved slots at the selection-to-dispatch boundary or after return.
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  lCalls := 0;
  lSavedAtBoundary := False;
  lBoundaryDetached := -1;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('scenario-f UTC', TCronFixedZoneSource.Create(0))));
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  lCron := TmaxCron.Create(ctPortable);
  lRestoredCron := TmaxCron.Create(ctPortable);
  lStoreObj := TDispatchMemoryStore.Create;
  lStore := lStoreObj;
  try
    lCron.ScheduleStore := lStore;
    lCron.DefaultMisfirePolicy := mpCatchUpAll;
    lCron.DefaultMisfireCatchUpLimit := 10;
    lEvent := lCron.AddInterval('no-callback-expiry', 1000, ivFixedRate);
    lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 3 * cCronUsPerSecond);
    lEvent.InvokeMode := imMainThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.Run;
    Assert.IsTrue(lEvent.Enabled, 'Scenario F event should stay enabled before expiry tick');
    SetMaxCronAdmissionHook(
      procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint = cCronAfterIntervalSelectForTests) and not lSavedAtBoundary then
        begin
          lSavedAtBoundary := True;
          lCron.SaveScheduleState;
          if Length(lStoreObj.Saved) = 1 then
            lBoundaryDetached := Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs);
        end;
      end);
    Inc(lUtcUs, 5 * cCronUsPerSecond);
    Inc(lMonoUs, 5 * cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    SetMaxCronAdmissionHook(nil);
    Assert.IsTrue(lSavedAtBoundary, 'Scenario F must save at selection-to-dispatch boundary');
    Assert.AreEqual(0, lBoundaryDetached,
      'No-callback expired fixed-rate interval journaled detached slots at selection boundary');
    Assert.IsFalse(lEvent.Enabled, 'Scenario F event should have expired');
    Assert.IsTrue(GetMaxCronCompletedThroughForTests(lEvent) = lBaseUtcUs + 3 * cCronUsPerSecond,
      'Scenario F checkpoint should advance through final expired slot');
    lCron.SaveScheduleState;
    Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario F saved row count');
    Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
      'No-callback expired fixed-rate interval journaled detached slots');

    lRestoredCron.ScheduleStore := lStore;
    Assert.IsTrue(lRestoredCron.RestoreScheduleState(True,
      procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aTarget.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end;
      end) = 1, 'Scenario F restore failed');
    lRestoredCron.TickAtUtcUs(lUtcUs);
    while CheckSynchronize(0) do
    begin
      // Drain any unexpected restored callback.
    end;
    Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
      'Restored no-callback expired interval executed phantom callbacks');
    Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario F source shutdown');
    Assert.IsTrue(lRestoredCron.Shutdown(5000, spWait), 'Scenario F restored shutdown');
  finally
    SetMaxCronAdmissionHook(nil);
    lCron.ScheduleStore := nil;
    lRestoredCron.ScheduleStore := nil;
    lCron.Shutdown(5000, spWait);
    lRestoredCron.Shutdown(5000, spWait);
    lCron.Free;
    lRestoredCron.Free;
    lEvent := nil;
    lStore := nil;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

type
  TZoneLockProbeTimeZone = class(TInterfacedObject, ICronTimeZone)
  private
    fOnToLocal: TProc;
    fOnDestroy: TProc;
    fOffsetMinutes: Integer;
  public
    constructor Create(const aOnToLocal: TProc; const aOnDestroy: TProc = nil;
      const aOffsetMinutes: Integer = 0);
    destructor Destroy; override;
    function ToUniversalTime(const aLocal: TDateTime; const aForceDaylight: Boolean): TDateTime;
    function ToLocalTime(const aUtc: TDateTime): TDateTime;
    function IsAmbiguousTime(const aLocal: TDateTime): Boolean;
    function IsInvalidTime(const aLocal: TDateTime): Boolean;
  end;

  TProbingFixedRuleSource = class(TInterfacedObject, ICronZoneRuleSource)
  private
    fOffsetMs, fPeriodMs: Int64;
    fOnGetRawPeriod: TProc<Int64>;
  public
    constructor Create(const aOffsetMinutes: Integer; const aPeriodMs: Int64;
      const aOnGetRawPeriod: TProc<Int64>);
    function GetRawPeriod(const aUtcMs: Int64): TCronZonePeriod;
  end;

  TThrowingReleaseZoneRules = class(TInterfacedObject, ICronZoneRules)
  private
    fInner: ICronZoneRules;
    fShouldThrow: TFunc<Boolean>;
  public
    constructor Create(const aInner: ICronZoneRules; const aShouldThrow: TFunc<Boolean>);
    function _Release: Integer; {$IF Defined(FPC) and not Defined(MSWINDOWS)}cdecl;{$ELSE}stdcall;{$ENDIF}
    function GetName: string;
    function GetPeriod(const aUtcMs: Int64): TCronZonePeriod;
    function UtcToLocalMs(const aUtcMs: Int64): Int64;
    function MapLocal(const aLocalMs: Int64): TCronLocalMapping;
  end;

  TNoOpRunCoordinator = class(TInterfacedObject, IMaxCronRunCoordinator)
  public
    function TryLock(const aKey: string): IMaxCronRunLock;
  end;

constructor TZoneLockProbeTimeZone.Create(const aOnToLocal: TProc; const aOnDestroy: TProc;
  const aOffsetMinutes: Integer);
begin
  inherited Create;
  fOnToLocal := aOnToLocal;
  fOnDestroy := aOnDestroy;
  fOffsetMinutes := aOffsetMinutes;
end;

destructor TZoneLockProbeTimeZone.Destroy;
begin
  if Assigned(fOnDestroy) then
    fOnDestroy();
  inherited;
end;

function TNoOpRunCoordinator.TryLock(const aKey: string): IMaxCronRunLock;
begin
  Result := nil;
end;

constructor TProbingFixedRuleSource.Create(const aOffsetMinutes: Integer; const aPeriodMs: Int64;
  const aOnGetRawPeriod: TProc<Int64>);
begin
  inherited Create;
  fOffsetMs := Int64(aOffsetMinutes) * 60000;
  fPeriodMs := aPeriodMs;
  fOnGetRawPeriod := aOnGetRawPeriod;
end;

function TProbingFixedRuleSource.GetRawPeriod(const aUtcMs: Int64): TCronZonePeriod;
begin
  if Assigned(fOnGetRawPeriod) then
    fOnGetRawPeriod(aUtcMs);
  Result.StartUtcMs := CronFloorDiv(aUtcMs, fPeriodMs) * fPeriodMs;
  Result.EndUtcMs := Result.StartUtcMs + fPeriodMs;
  Result.OffsetMs := fOffsetMs;
end;

constructor TThrowingReleaseZoneRules.Create(const aInner: ICronZoneRules;
  const aShouldThrow: TFunc<Boolean>);
begin
  inherited Create;
  fInner := aInner;
  fShouldThrow := aShouldThrow;
end;

function TThrowingReleaseZoneRules._Release: Integer;
var
  lThrow: Boolean;
begin
  lThrow := Assigned(fShouldThrow) and fShouldThrow();
  Result := inherited _Release;
  if lThrow then
    raise EAdmissionFailure.Create('retired target release boom');
end;

function TThrowingReleaseZoneRules.GetName: string;
begin
  Result := fInner.GetName;
end;

function TThrowingReleaseZoneRules.GetPeriod(const aUtcMs: Int64): TCronZonePeriod;
begin
  Result := fInner.GetPeriod(aUtcMs);
end;

function TThrowingReleaseZoneRules.UtcToLocalMs(const aUtcMs: Int64): Int64;
begin
  Result := fInner.UtcToLocalMs(aUtcMs);
end;

function TThrowingReleaseZoneRules.MapLocal(const aLocalMs: Int64): TCronLocalMapping;
begin
  Result := fInner.MapLocal(aLocalMs);
end;

procedure InstallReleaseProbeSystemZone(const aOnDestroy: TProc);
begin
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronProbeZoneForTests(TZoneLockProbeTimeZone.Create(nil, aOnDestroy))));
end;

function TZoneLockProbeTimeZone.ToUniversalTime(const aLocal: TDateTime;
  const aForceDaylight: Boolean): TDateTime;
begin
  Result := aLocal - (fOffsetMinutes / 1440.0);
end;

function TZoneLockProbeTimeZone.ToLocalTime(const aUtc: TDateTime): TDateTime;
begin
  if Assigned(fOnToLocal) then
    fOnToLocal();
  Result := aUtc + (fOffsetMinutes / 1440.0);
end;

function TZoneLockProbeTimeZone.IsAmbiguousTime(const aLocal: TDateTime): Boolean;
begin
  Result := False;
end;

function TZoneLockProbeTimeZone.IsInvalidTime(const aLocal: TDateTime): Boolean;
begin
  Result := False;
end;

procedure VerifyDetachedLimitPauseRearmAndGateHook;
var
  lCron, lRestoredCron: TmaxCron;
  lStoreObj: TDispatchMemoryStore;
  lStore: IMaxCronScheduleStore;
  lSeed, lSeed2: TMaxCronPersistedEvent;
  lEvent, lEvent2: IMaxCronEvent;
  lBaseUtcUs, lUtcUs, lMonoUs, lStoredDueUs, lHostZoneRev, lExpectedHostRev: Int64;
  lStoredZoneName, lHostZoneName, lWorkerError, lWorkerError2: string;
  lWorkerWaitRes: TWaitResult;
  lSeen: TArray<Int64>;
  lCalls, lCalls2, lHookHits, lModeIndex, lBinderCalls1, lBinderCalls2, lProbeEntries: Integer;
  lWaitSignaledCount, lWaitTimedOutCount, lReleaseThrowArmed: Integer;
  lOwnerThreadId, lTickBThreadId: TThreadID;
  lWaiterEntered: TEvent;
  lSavedEngine: TTestEnvSnapshot;
  lVisited, lRebuilds, lVisitedBefore, lRebuildsBefore: UInt64;
  lPreview: TMaxCronPreviewRuns;
  lSavedCount: Integer;
  lOverlapMode: TmaxCronOverlapMode;
  lWorker, lWorker2: TThread;
  lHeadHold, lHeadEntered, lWorker2Done: TEvent;
  lFollowerArmed, lFollowerRaised, lFollowerCalls, lZoneDestroyCount: Integer;
  lSlotLockFree, lGateLockFree, lPendingLockFree, lGateHit, lSlotHit, lPendingHit, lManualOk: Boolean;
  lHeadMode, lZoneProbeArmed, lZoneProbeHit, lZoneSawLockFree, lZoneSawItemsLockFree, lShiftZoneOnUtc: Boolean;
  lHostRefreshPending, lArmZoneOnMonoRead: Boolean;
  lPendingMonoZone: ICronTimeZone;
  lOrdinaryDone: TEvent;
  lWaitStart: UInt64;
begin
  lBaseUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 6, 1)) + Int64(12) * 3600 * cCronUsPerSecond;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('r16 UTC', TCronFixedZoneSource.Create(0))));
  try
    // Scenario G: saving during a detached retry with limit 3 + 3 selected expiry slots
    // must budget against EffectiveDueCountLocked (max 3 journal entries, never 4).
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lHookHits := 0;
    lSavedCount := -1;
    lArmZoneOnMonoRead := False;
    lPendingMonoZone := nil;
    SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
    lCron := TmaxCron.Create(ctPortable);
    lRestoredCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lCron.DefaultMisfirePolicy := mpCatchUpAll;
      lCron.DefaultMisfireCatchUpLimit := 10;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'limit-save-budget';
      lSeed.EventPlan := '@every 1s limit 3';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 3 * cCronUsPerSecond);
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omAllowOverlap;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      Assert.IsTrue(lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
            end;
        end) = 1, 'Scenario G restore failed');
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aPoint = cCronBeforePublishForTests) and (TInterlocked.Increment(lHookHits) = 1) then
            raise EAdmissionFailure.Create('force detached rollback before expiry batch');
          if (aPoint = cCronBeforeExecutionForTests) and (TInterlocked.CompareExchange(lHookHits, 0, 0) = 1) and
            (lSavedCount < 0) then
          begin
            lCron.SaveScheduleState;
            if Length(lStoreObj.Saved) = 1 then
              lSavedCount := Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs);
          end;
        end);
      Inc(lUtcUs, 5 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * cCronUsPerSecond);
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lCron.TickAtUtcUs(lUtcUs);
          except
            on EAdmissionFailure do
              ; // Expected rollback of detached retry before expiry batch selection.
          end;
        end);
      lWorker.FreeOnTerminate := False;
      try
        lWorker.Start;
        lWorker.WaitFor;
      finally
        lWorker.Free;
      end;
      SetMaxCronAdmissionHook(nil);
      Assert.AreEqual(3, lSavedCount,
        'Save during detached retry exceeded execution limit 3 by budgeting against fNumOfDue');

      lCalls := 0;
      lRestoredCron.ScheduleStore := lStore;
      Assert.IsTrue(lRestoredCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
            end;
        end) = 1, 'Scenario G second restore failed');
      lRestoredCron.TickAtUtcUs(lUtcUs);
      while CheckSynchronize(0) do
      begin
        // Drain restored occurrences.
      end;
      Assert.AreEqual(3, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Restored limit-3 event executed more than 3 occurrences');
      while CheckSynchronize(0) do
      begin
        // Drain source queue before shutdown.
      end;
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario G source shutdown');
      Assert.IsTrue(lRestoredCron.Shutdown(5000, spWait), 'Scenario G restored shutdown');
    finally
      SetMaxCronAdmissionHook(nil);
      lCron.ScheduleStore := nil;
      lRestoredCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lRestoredCron.Shutdown(5000, spWait);
      lCron.Free;
      lRestoredCron.Free;
      lEvent := nil;
      lStore := nil;
    end;

    // Scenario H: calling Pause inside a detached replay callback must preserve the
    // remaining claimed batch for SaveScheduleState and Resume across overlap modes.
    for lModeIndex := 0 to 1 do
    begin
      if lModeIndex = 0 then
        lOverlapMode := omSerialize
      else
        lOverlapMode := omAllowOverlap;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lSeen := nil;
      lCron := TmaxCron.Create(ctPortable);
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      try
        lCron.ScheduleStore := lStore;
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'pause-in-detached';
        lSeed.EventPlan := '@every 1s';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.InvokeMode := imMainThread;
        lSeed.OverlapMode := lOverlapMode;
        lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
        lSeed.DetachedIntervalDueUtcMs := [
          (lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs,
          (lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs,
          (lBaseUtcUs + 3 * cCronUsPerSecond) div cCronUsPerMs];
        lStoreObj.Save([lSeed]);
        Assert.IsTrue(lCron.RestoreScheduleState(True,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
            aTarget.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              var
                lDueUs, lMonoDueUs: Int64;
              begin
                if CurrentMaxCronOccurrenceForTests(lDueUs, lMonoDueUs) then
                begin
                  SetLength(lSeen, Length(lSeen) + 1);
                  lSeen[High(lSeen)] := lDueUs;
                end;
                if Length(lSeen) = 1 then
                  aSender.Pause;
              end;
          end) = 1, 'Scenario H restore failed');
        lCron.TickAtUtcUs(lUtcUs);
        Assert.IsTrue(lEvent.Paused, 'Scenario H event should be paused after first callback');
        Assert.AreEqual(1, Integer(Length(lSeen)),
          'Scenario H should stop dispatching remaining detached occurrences after Pause');
        Assert.AreEqual(lBaseUtcUs + 1 * cCronUsPerSecond, lSeen[0], 'Scenario H first occurrence');

        lCron.SaveScheduleState;
        Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario H paused save row count');
        Assert.AreEqual(2, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
          'Scenario H Pause dropped remaining claimed detached occurrences from journal');
        Assert.AreEqual((lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs,
          lStoreObj.Saved[0].DetachedIntervalDueUtcMs[0], 'Scenario H paused journal slot 0');
        Assert.AreEqual((lBaseUtcUs + 3 * cCronUsPerSecond) div cCronUsPerMs,
          lStoreObj.Saved[0].DetachedIntervalDueUtcMs[1], 'Scenario H paused journal slot 1');

        Assert.IsTrue(lEvent.Resume, 'Scenario H Resume should return True');
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(3, Integer(Length(lSeen)),
          'Scenario H Resume did not replay preserved detached occurrences');
        Assert.AreEqual(lBaseUtcUs + 2 * cCronUsPerSecond, lSeen[1], 'Scenario H resumed slot 1');
        Assert.AreEqual(lBaseUtcUs + 3 * cCronUsPerSecond, lSeen[2], 'Scenario H resumed slot 2');
        lCron.SaveScheduleState;
        Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
          'Scenario H journal should be empty after resumed replay');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario H shutdown');
      finally
        lCron.ScheduleStore := nil;
        lCron.Shutdown(5000, spWait);
        lCron.Free;
        lEvent := nil;
        lStore := nil;
      end;
    end;

    // Scenario I: replacing a cron plan that has a pending cckRearm continuation must
    // preserve the replacement plan's computed NextSchedule instead of erasing it.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.Add('rearm-plan-replace');
      lEvent.EventPlan := '0 0 1 1 * * * 0';
      lEvent.ValidTo := EncodeDate(2036, 5, 1);
      lEvent.Run;
      Assert.IsFalse(lEvent.Enabled, 'Scenario I event should auto-disable when ValidTo is past');
      lEvent.ExceptPlan := '0 0 1 1 * * * 0';
      lEvent.ValidTo := 0;
      Assert.IsFalse(lEvent.Enabled, 'Scenario I excluded rearm should remain disabled in cckRearm');
      Assert.IsTrue(lEvent.NextSchedule = 0, 'Scenario I cckRearm should report NextSchedule = 0');

      lEvent.EventPlan := '* * * * * * * 0';
      Assert.AreEqual('* * * * * * * 0', lEvent.EventPlan, 'Scenario I replacement plan');
      Assert.IsTrue(lEvent.NextSchedule > 0,
        'Scenario I replacing cron plan under cckRearm erased replacement NextSchedule');
      Assert.AreEqual(CronDateTimeToMs(CronInstantUsToDateTime(lBaseUtcUs + cCronUsPerSecond)),
        CronDateTimeToMs(lEvent.NextSchedule),
        'Scenario I replacement NextSchedule should match next second');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario I shutdown');
    finally
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
    end;

    // Scenario J: serialized admission hooks (cCronSlotAcquiredForTests,
    // cCronCheckGateForTests, cCronBeforePendingPublishForTests) must run outside
    // fLock (verified with a non-blocking cross-thread TryEnter witness), and a
    // concurrent RunNow during a provisional head must never be discarded.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lGateHit := False;
    lSlotHit := False;
    lPendingHit := False;
    lSlotLockFree := False;
    lGateLockFree := False;
    lPendingLockFree := False;
    lManualOk := False;
    lHeadMode := False;
    lHeadHold := TEvent.Create(nil, True, False, '');
    lHeadEntered := TEvent.Create(nil, True, False, '');
    lCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'gate-hook-lock';
      lSeed.EventPlan := '@every 1s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omSerialize;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      Assert.IsTrue(lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
              if lHeadMode then
              begin
                lHeadEntered.SetEvent;
                lHeadHold.WaitFor(5000);
              end;
            end;
        end) = 1, 'Scenario J restore failed');
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        var
          lThread: TThread;
          lProbeDone: TEvent;
          lFreeNow: Boolean;
        begin
          if (aPoint <> cCronSlotAcquiredForTests) and (aPoint <> cCronCheckGateForTests) and
            (aPoint <> cCronBeforePendingPublishForTests) then
            Exit;
          if (aPoint = cCronSlotAcquiredForTests) and lSlotHit then Exit;
          if (aPoint = cCronCheckGateForTests) and lGateHit then Exit;
          if (aPoint = cCronBeforePendingPublishForTests) and lPendingHit then Exit;
          if aPoint = cCronSlotAcquiredForTests then lSlotHit := True
          else if aPoint = cCronCheckGateForTests then lGateHit := True
          else lPendingHit := True;
          lFreeNow := False;
          lProbeDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  // Non-blocking cross-thread TryEnter: never hangs even on a lock regression.
                  lFreeNow := MaxCronEventLockAvailableForTests(aTarget);
                  if lFreeNow and (aPoint = cCronCheckGateForTests) then
                  begin
                    lManualOk := aTarget.RunNow;
                    aTarget.Pause;
                  end;
                finally
                  lProbeDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lProbeDone.WaitFor(3000),
                'Scenario J non-blocking lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lProbeDone.Free;
          end;
          if aPoint = cCronSlotAcquiredForTests then lSlotLockFree := lFreeNow
          else if aPoint = cCronCheckGateForTests then lGateLockFree := lFreeNow
          else lPendingLockFree := lFreeNow;
        end);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.IsTrue(lSlotHit, 'Scenario J should observe cCronSlotAcquiredForTests');
      Assert.IsTrue(lGateHit, 'Scenario J should observe cCronCheckGateForTests');
      Assert.IsTrue(lSlotLockFree, 'Scenario J cCronSlotAcquiredForTests ran while fLock was held');
      Assert.IsTrue(lGateLockFree, 'Scenario J cCronCheckGateForTests ran while fLock was held');
      Assert.IsTrue(lManualOk, 'Scenario J concurrent RunNow during gate hook should succeed');
      Assert.IsTrue(lEvent.Paused, 'Scenario J worker pause during gate hook should take effect');
      while CheckSynchronize(0) do
      begin
        // Drain the accepted RunNow callback queued from the worker thread.
      end;
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario J accepted RunNow must execute instead of being discarded when detached head pauses');
      Assert.IsTrue(lEvent.Resume, 'Scenario J Resume after gate-hook pause');
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(2, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario J detached occurrence should replay after Resume');

      // Also verify cCronBeforePendingPublishForTests runs outside fLock on follower enqueue.
      lHeadMode := True;
      lEvent.InvokeMode := imThread;
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario J background head did not enter callback');
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      SetMaxCronAdmissionHook(nil);
      lHeadHold.SetEvent;
      Assert.IsTrue(lPendingHit, 'Scenario J should observe cCronBeforePendingPublishForTests');
      Assert.IsTrue(lPendingLockFree,
        'Scenario J cCronBeforePendingPublishForTests ran while fLock was held');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario J shutdown');
    finally
      SetMaxCronAdmissionHook(nil);
      lHeadHold.SetEvent;
      lCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
      lStore := nil;
      lHeadHold.Free;
      lHeadEntered.Free;
    end;

    // Scenario K: SaveScheduleState must resolve interval zone eligibility outside
    // lCronEvent.fLock so a probe timezone's ToLocalTime callback never sees fLock held.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lZoneProbeArmed := False;
    lZoneProbeHit := False;
    lZoneSawLockFree := True;
    lEvent := nil;
    SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
      procedure
      var
        lThread: TThread;
        lDone: TEvent;
        lFreeNow: Boolean;
      begin
        if not lZoneProbeArmed or (lEvent = nil) then Exit;
        lZoneProbeHit := True;
        lFreeNow := False;
        lDone := TEvent.Create(nil, True, False, '');
        try
          lThread := TThread.CreateAnonymousThread(
            procedure
            begin
              try
                lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
              finally
                lDone.SetEvent;
              end;
            end);
          lThread.FreeOnTerminate := False;
          try
            lThread.Start;
            Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
              'Scenario K zone lock witness timed out');
            lThread.WaitFor;
          finally
            lThread.Free;
          end;
        finally
          lDone.Free;
        end;
        if not lFreeNow then
          lZoneSawLockFree := False;
      end));
    lCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lCron.DefaultMisfirePolicy := mpCatchUpAll;
      lCron.DefaultMisfireCatchUpLimit := 10;
      lEvent := lCron.AddInterval('save-zone-unlocked', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          // Triggered after save probe.
        end, ivFixedRate);
      lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 3 * cCronUsPerSecond);
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aPoint = cCronBeforeExecutionForTests) and not lZoneProbeHit then
          begin
            // Replace system zone with a fresh uncached probe zone so SaveScheduleState
            // must call ToLocalTime during interval eligibility classification.
            SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
              procedure
              var
                lThread: TThread;
                lDone: TEvent;
                lFreeNow: Boolean;
              begin
                if not lZoneProbeArmed or (lEvent = nil) then Exit;
                lZoneProbeHit := True;
                lFreeNow := False;
                lDone := TEvent.Create(nil, True, False, '');
                try
                  lThread := TThread.CreateAnonymousThread(
                    procedure
                    begin
                      try
                        lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                      finally
                        lDone.SetEvent;
                      end;
                    end);
                  lThread.FreeOnTerminate := False;
                  try
                    lThread.Start;
                    Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                      'Scenario K zone lock witness timed out');
                    lThread.WaitFor;
                  finally
                    lThread.Free;
                  end;
                finally
                  lDone.Free;
                end;
                if not lFreeNow then
                  lZoneSawLockFree := False;
              end));
            lZoneProbeArmed := True;
            try
              lCron.SaveScheduleState;
            finally
              lZoneProbeArmed := False;
            end;
          end;
        end);
      Inc(lUtcUs, 5 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      SetMaxCronAdmissionHook(nil);
      Assert.IsTrue(lZoneProbeHit, 'Scenario K SaveScheduleState did not exercise uncached probe zone');
      Assert.IsTrue(lZoneSawLockFree,
        'Scenario K SaveScheduleState invoked timezone ToLocalTime while holding event fLock');
      Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario K saved row count');
      Assert.AreEqual(3, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
        'Scenario K should preserve all 3 expired interval slots');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario K shutdown');
    finally
      lZoneProbeArmed := False;
      SetMaxCronAdmissionHook(nil);
      lCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
      lStore := nil;
    end;

    // Scenario L: SetEventPlan interval staging (with ValidFrom), interval Resume,
    // interval tick (ProcessIntervalDue), merge restore (RestoreScheduleState(False)),
    // and SaveScheduleState absent-checkpoint fallback must all resolve timezone
    // periods outside scheduler locks.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lZoneProbeArmed := False;
    lZoneProbeHit := False;
    lZoneSawLockFree := True;
    lZoneSawItemsLockFree := True;
    lEvent := nil;
    lHeadHold := TEvent.Create(nil, True, False, '');
    lHeadEntered := TEvent.Create(nil, True, False, '');
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('scenario-l UTC', TCronFixedZoneSource.Create(0))));
    lCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lEvent := lCron.AddInterval('plan-and-fallback-zone', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          lHeadEntered.SetEvent;
          lHeadHold.WaitFor(5000);
        end, ivFixedRate);
      lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;

      // Part L1: interval plan edit with nonzero ValidFrom must resolve anchor outside fLock.
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L1 zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        lEvent.EventPlan := '@every 2s';
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L1 SetEventPlan did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L1 SetEventPlan invoked timezone callback under fLock');
      Assert.AreEqual('@every 2s', lEvent.EventPlan, 'Scenario L1 replacement plan');

      // Part L3: interval Resume with nonzero ValidFrom must resolve anchor outside fLock.
      Assert.IsTrue(lEvent.Pause, 'Scenario L3 Pause failed');
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L3 zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        Assert.IsTrue(lEvent.Resume, 'Scenario L3 Resume failed');
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L3 Resume did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L3 interval Resume invoked timezone callback under fLock');

      // Part L4: interval tick (ProcessIntervalDue) must resolve CronIntervalSelect and
      // final zone period outside fLock.
      lCalls := 0;
      lEvent.InvokeMode := imMainThread;
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end;
      Inc(lUtcUs, 2 * cCronUsPerSecond);
      Inc(lMonoUs, 2 * cCronUsPerSecond);
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L4 zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        lCron.TickAtUtcUs(lUtcUs);
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L4 ProcessIntervalDue did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L4 ProcessIntervalDue invoked timezone callback under fLock');
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0), 'Scenario L4 interval tick fired');

      // Part L5: merge restore (RestoreScheduleState(False)) with absent checkpoint and
      // usable NextSchedule must convert wall time and anchor outside both fItemsLock and fLock.
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'merge-restore-zone-unlocked';
      lSeed.EventPlan := '@every 2s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omSerialize;
      lSeed.NextSchedule := CronInstantUsToDateTime(lUtcUs + 2 * cCronUsPerSecond);
      lStoreObj.Save([lSeed]);
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      lZoneSawItemsLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lEventFreeNow, lItemsFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lEventFreeNow := False;
          lItemsFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lEventFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                  lItemsFreeNow := MaxCronLocksAvailableForTests(lCron);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L5 zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lEventFreeNow then
            lZoneSawLockFree := False;
          if not lItemsFreeNow then
            lZoneSawItemsLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        Assert.AreEqual(1, lCron.RestoreScheduleState(False,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
          end), 'Scenario L5 merge restore failed');
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L5 merge restore did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L5 merge restore invoked timezone callback under fLock');
      Assert.IsTrue(lZoneSawItemsLockFree, 'Scenario L5 merge restore invoked timezone callback under fItemsLock');

      // Part L6 & L7: cron SetEventPlan and cron Resume must resolve zone rules outside fLock.
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L6 zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        lEvent.EventPlan := '* * * * * * * 0';
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L6 cron SetEventPlan did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L6 cron SetEventPlan invoked timezone callback under fLock');

      Assert.IsTrue(lEvent.Pause, 'Scenario L7 cron Pause failed');
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L7 zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        Assert.IsTrue(lEvent.Resume, 'Scenario L7 cron Resume failed');
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L7 cron Resume did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L7 cron Resume invoked timezone callback under fLock');

      // Part L8: cron merge restore (both legacy and checkpoint) must resolve zone rules
      // outside both fItemsLock and fLock.
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'merge-cron-legacy-unlocked';
      lSeed.EventPlan := '* * * * * * * 0';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.NextSchedule := CronInstantUsToDateTime(lUtcUs + cCronUsPerSecond);
      lStoreObj.Save([lSeed]);
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      lZoneSawItemsLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lEventFreeNow, lItemsFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lEventFreeNow := False;
          lItemsFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lEventFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                  lItemsFreeNow := MaxCronLocksAvailableForTests(lCron);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L8a zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lEventFreeNow then
            lZoneSawLockFree := False;
          if not lItemsFreeNow then
            lZoneSawItemsLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        Assert.AreEqual(1, lCron.RestoreScheduleState(False,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
          end), 'Scenario L8a legacy cron merge restore failed');
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L8a legacy cron merge restore did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L8a legacy cron merge restore invoked timezone callback under fLock');
      Assert.IsTrue(lZoneSawItemsLockFree, 'Scenario L8a legacy cron merge restore invoked timezone callback under fItemsLock');

      lSeed.Name := 'merge-cron-checkpoint-unlocked';
      lSeed.CompletedThrough := CronInstantUsToDateTime(lUtcUs);
      lStoreObj.Save([lSeed]);
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      lZoneSawItemsLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lEventFreeNow, lItemsFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lEventFreeNow := False;
          lItemsFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lEventFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                  lItemsFreeNow := MaxCronLocksAvailableForTests(lCron);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L8b zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lEventFreeNow then
            lZoneSawLockFree := False;
          if not lItemsFreeNow then
            lZoneSawItemsLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        Assert.AreEqual(1, lCron.RestoreScheduleState(False,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
          end), 'Scenario L8b checkpoint cron merge restore failed');
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L8b checkpoint cron merge restore did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L8b checkpoint cron merge restore invoked timezone callback under fLock');
      Assert.IsTrue(lZoneSawItemsLockFree, 'Scenario L8b checkpoint cron merge restore invoked timezone callback under fItemsLock');

      // Part L9: interval Run/Enabled and ValidTo edit on an expired interval with a
      // queued ticket must resolve zone rules outside fLock.
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('scenario-l9 UTC', TCronFixedZoneSource.Create(0))));
      lCron.Clear;
      lEvent := lCron.AddInterval('interval-run-and-expired-validto', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          lHeadEntered.SetEvent;
          lHeadHold.WaitFor(5000);
        end, ivFixedRate);
      lEvent.ValidFrom := CronInstantUsToDateTime(lUtcUs);
      lEvent.ValidTo := CronInstantUsToDateTime(lUtcUs + 2 * cCronUsPerSecond);
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omSerialize;
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L9a zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        lEvent.Run;
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L9a interval Run did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L9a interval Run invoked timezone callback under fLock');

      // Advance past ValidTo + max host offset so slot 1 holds the serial head while slot 2
      // stays queued on the now-expired interval, then tighten ValidTo on the expired interval.
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('scenario-l9b UTC', TCronFixedZoneSource.Create(0))));
      lCron.DefaultMisfirePolicy := mpCatchUpAll;
      lCron.DefaultMisfireCatchUpLimit := 4;
      Inc(lUtcUs, Int64(24) * 3600 * cCronUsPerSecond);
      Inc(lMonoUs, Int64(24) * 3600 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario L9b head did not enter');
      Assert.IsFalse(lEvent.Enabled, 'Scenario L9b interval should have auto-expired');
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L9b zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        lEvent.ValidTo := CronInstantUsToDateTime(lUtcUs - cCronUsPerSecond);
      finally
        lZoneProbeArmed := False;
      end;
      lHeadHold.SetEvent;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L9b expired ValidTo edit did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario L9b expired ValidTo edit invoked timezone callback under fLock');
      lHeadHold.ResetEvent;
      lHeadEntered.ResetEvent;

      // Part L2: SaveScheduleState absent-checkpoint fallback (unfinished ordinary
      // interval with C=0) must convert fallback UTC timestamp outside fLock.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('scenario-l2 UTC', TCronFixedZoneSource.Create(0))));
      lCron.Clear;
      lEvent := nil;
      lEvent := lCron.AddInterval('fallback-zone-unlocked', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          lHeadEntered.SetEvent;
          lHeadHold.WaitFor(5000);
        end, ivFixedRate);
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      // Restore with absent checkpoint (CompletedThrough = 0) so C remains 0 while first callback is in flight.
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'fallback-zone-unlocked';
      lSeed.EventPlan := '@every 1s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.InvokeMode := imThread;
      lSeed.OverlapMode := omSerialize;
      lSeed.NextSchedule := CronInstantUsToDateTime(lBaseUtcUs + cCronUsPerSecond);
      lStoreObj.Save([lSeed]);
      lEvent := nil;
      Assert.IsTrue(lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              lHeadEntered.SetEvent;
              lHeadHold.WaitFor(5000);
            end;
        end) = 1, 'Scenario L2 restore failed');
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario L2 in-flight callback did not start');
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario L2 zone lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lZoneProbeArmed := True;
      try
        lCron.SaveScheduleState;
      finally
        lZoneProbeArmed := False;
      end;
      lHeadHold.SetEvent;
      Assert.IsTrue(lZoneProbeHit, 'Scenario L2 absent-checkpoint fallback did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree,
        'Scenario L2 SaveScheduleState absent-checkpoint fallback invoked timezone callback under fLock');
      Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario L2 saved row count');
      Assert.IsTrue(lStoreObj.Saved[0].CompletedThrough = 0, 'Scenario L2 expected absent checkpoint');
      Assert.IsTrue(lStoreObj.Saved[0].NextSchedule > 0, 'Scenario L2 fallback NextSchedule should be set');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario L shutdown');
    finally
      lZoneProbeArmed := False;
      lHeadHold.SetEvent;
      lCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
      lStore := nil;
      lHeadHold.Free;
      lHeadEntered.Free;
    end;

    // Scenario M: a host time-zone shift during SaveScheduleState clock capture while
    // a callback is in flight must classify eligibility against the same post-shift
    // host-zone snapshot used for wall projection so the started slot is journaled.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lShiftZoneOnUtc := False;
    lHeadHold := TEvent.Create(nil, True, False, '');
    lHeadEntered := TEvent.Create(nil, True, False, '');
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('scenario-m UTC+0', TCronFixedZoneSource.Create(0))));
    SetMaxCronUtcClockHook(
      function: Int64
      begin
        if lShiftZoneOnUtc then
        begin
          lShiftZoneOnUtc := False;
          // Shift host zone to UTC-2 during TryCapturePersistenceClock so 12:00:01 UTC
          // projects to 10:00:01 local (< ValidFrom 12:00:00).
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('scenario-m UTC-2', TCronFixedZoneSource.Create(-2 * 3600 * 1000))));
        end;
        Result := lUtcUs;
      end);
    lCron := TmaxCron.Create(ctPortable);
    lRestoredCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lEvent := lCron.AddInterval('zone-shift-save', 1000,
        procedure(aSender: IMaxCronEvent)
        begin
          lHeadEntered.SetEvent;
          lHeadHold.WaitFor(5000);
        end, ivFixedRate);
      lEvent.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario M in-flight callback did not start');

      // Trigger the host-zone shift inside SaveScheduleState's clock capture.
      lShiftZoneOnUtc := True;
      lCron.SaveScheduleState;
      lHeadHold.SetEvent;
      Assert.IsFalse(lShiftZoneOnUtc, 'Scenario M host-zone shift hook did not fire during save clock capture');
      Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario M saved row count');
      Assert.AreEqual(1, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
        'Scenario M host-zone shift during save clock capture omitted in-flight occurrence from detached journal');
      Assert.AreEqual((lBaseUtcUs + cCronUsPerSecond) div cCronUsPerMs,
        lStoreObj.Saved[0].DetachedIntervalDueUtcMs[0],
        'Scenario M journaled slot should match in-flight occurrence');

      // Restore in the shifted UTC-2 zone and verify the in-flight slot replays even though
      // ordinary scheduling is pushed forward to 14:00:00 UTC (12:00:00 local).
      lRestoredCron.ScheduleStore := lStore;
      Assert.IsTrue(lRestoredCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          aTarget.InvokeMode := imMainThread;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
            end;
        end) = 1, 'Scenario M restore failed');
      lRestoredCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario M restored event in shifted UTC-2 zone must replay the in-flight occurrence');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario M source shutdown');
      Assert.IsTrue(lRestoredCron.Shutdown(5000, spWait), 'Scenario M restored shutdown');
    finally
      lShiftZoneOnUtc := False;
      lHeadHold.SetEvent;
      lCron.ScheduleStore := nil;
      lRestoredCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lRestoredCron.Shutdown(5000, spWait);
      lCron.Free;
      lRestoredCron.Free;
      lEvent := nil;
      lStore := nil;
      lHeadHold.Free;
      lHeadEntered.Free;
    end;

    // Scenario N: under omSkipIfRunning, every owed detached occurrence replays without
    // skipping each other, while ordinary scheduled due and RunNow skip until all active
    // detached replay executions finish.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lEvent := nil;
    lHeadHold := TEvent.Create(nil, True, False, '');
    lHeadEntered := TEvent.Create(nil, True, False, '');
    lOrdinaryDone := TEvent.Create(nil, True, False, '');
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('scenario-n UTC', TCronFixedZoneSource.Create(0))));
    SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
    lCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'skip-vs-detached-replay';
      lSeed.EventPlan := '@every 1s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.CompletedThrough := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imThread;
      lSeed.OverlapMode := omSkipIfRunning;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [
        (lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs,
        (lBaseUtcUs + 750 * cCronUsPerMs) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      Assert.AreEqual(1, lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lIndex: Integer;
            begin
              lIndex := TInterlocked.Increment(lCalls);
              if lIndex <= 2 then
              begin
                if lIndex = 2 then
                  lHeadEntered.SetEvent;
                lHeadHold.WaitFor(5000);
              end else
                lOrdinaryDone.SetEvent;
            end;
        end), 'Scenario N restore failed');

      // First tick replays both detached occurrences without skipping each other.
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario N both detached occurrences should replay concurrently under omSkipIfRunning');

      // While detached replay is still running, both ordinary due and RunNow must skip.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      lManualOk := lEvent.RunNow;
      Assert.IsFalse(lManualOk, 'Scenario N RunNow must skip while detached replay is active under omSkipIfRunning');
      Assert.AreEqual(2, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario N ordinary replacement due overlapped active detached replay under omSkipIfRunning');

      // Release detached replay callbacks and wait until both detached entries settle
      // (settlement happens strictly after ApplyTerminal decrements fActiveDetachedExecutions).
      lHeadHold.SetEvent;
      lWaitStart := TThread.GetTickCount64;
      repeat
        lCron.SaveScheduleState;
        if (Length(lStoreObj.Saved) = 1) and (Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs) = 0) then
          Break;
        Sleep(1);
      until (TThread.GetTickCount64 - lWaitStart) > 5000;
      Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario N post-drain saved row count');
      Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
        'Scenario N detached replay did not settle');

      // Once detached replay finishes, ordinary scheduled due and RunNow run again.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lOrdinaryDone.WaitFor(5000),
        'Scenario N ordinary due did not run after detached replay completed');
      Assert.AreEqual(3, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario N call count after ordinary due');
      lWaitStart := TThread.GetTickCount64;
      while (GetMaxCronCompletedThroughForTests(lEvent) < lUtcUs) and
        ((TThread.GetTickCount64 - lWaitStart) <= 5000) do
        Sleep(1);
      Assert.IsTrue(GetMaxCronCompletedThroughForTests(lEvent) >= lUtcUs,
        'Scenario N ordinary due did not settle');

      lOrdinaryDone.ResetEvent;
      lManualOk := lEvent.RunNow;
      Assert.IsTrue(lManualOk, 'Scenario N RunNow should run after detached and ordinary runs complete');
      Assert.AreEqual(TWaitResult.wrSignaled, lOrdinaryDone.WaitFor(5000),
        'Scenario N RunNow callback did not complete');
      Assert.AreEqual(4, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario N final call count');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario N shutdown');
    finally
      lHeadHold.SetEvent;
      lCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
      lStore := nil;
      lOrdinaryDone.Free;
      lHeadHold.Free;
      lHeadEntered.Free;
    end;

    // Scenario O: reasserting Enabled := True on an already-enabled event must never
    // reset counts/ledger/schedule when only an already-started detached callback remains,
    // and must keep Paused = True while cancelling genuinely revocable detached tickets.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lEvent := nil;
    lHeadHold := TEvent.Create(nil, True, False, '');
    lHeadEntered := TEvent.Create(nil, True, False, '');
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('scenario-o UTC', TCronFixedZoneSource.Create(0))));
    SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
    lCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      // O1: running enabled event with an already-started detached callback.
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'reenable-started-detached';
      lSeed.EventPlan := '@every 10s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.NumOfExecutionsPerformed := 5;
      lSeed.CompletedThrough := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imThread;
      lSeed.OverlapMode := omAllowOverlap;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      Assert.AreEqual(1, lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
              lHeadEntered.SetEvent;
              lHeadHold.WaitFor(5000);
            end;
        end), 'Scenario O1 restore failed');
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario O1 detached callback did not start');
      // Advance 4s without reaching the 10s ordinary deadline, then reassert Enabled := True.
      Inc(lUtcUs, 4 * cCronUsPerSecond);
      Inc(lMonoUs, 4 * cCronUsPerSecond);
      lEvent.Enabled := True;
      Assert.AreEqual(UInt64(6), lEvent.NumOfExecutionsPerformed,
        'Scenario O1 Enabled := True must not reset NumOfExecutionsPerformed');
      Assert.IsTrue(GetMaxCronCompletedThroughForTests(lEvent) = lBaseUtcUs,
        'Scenario O1 Enabled := True must not reset checkpoint');
      // Advancing +6s (total 10s from base, NOT 10s from reassert) must fire the preserved deadline.
      lHeadHold.SetEvent;
      Inc(lUtcUs, 6 * cCronUsPerSecond);
      Inc(lMonoUs, 6 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario O1 shutdown');
      Assert.AreEqual(2, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario O1 original ordinary deadline should fire at +10s');

      // O2: enabled paused event with a genuinely pending (unstarted) detached ticket.
      lCron.Free;
      lCron := TmaxCron.Create(ctPortable);
      lCron.ScheduleStore := lStore;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'reenable-paused-pending-detached';
      lSeed.EventPlan := '@every 10s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.Paused := True;
      lSeed.PausedRemainingMs := 5000;
      lSeed.NumOfExecutionsPerformed := 3;
      lSeed.CompletedThrough := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omAllowOverlap;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      Assert.AreEqual(1, lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
            end;
        end), 'Scenario O2 restore failed');
      lEvent.Enabled := True;
      Assert.IsTrue(lEvent.Enabled, 'Scenario O2 event must remain enabled');
      Assert.IsTrue(lEvent.Paused, 'Scenario O2 Enabled := True must not clear Paused');
      Assert.AreEqual(UInt64(3), lEvent.NumOfExecutionsPerformed,
        'Scenario O2 Enabled := True must preserve execution count');
      lCron.SaveScheduleState;
      Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
        'Scenario O2 Enabled := True should cancel revocable unstarted detached tickets');
      Assert.IsTrue(lEvent.Resume, 'Scenario O2 Resume after preserved pause');
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario O2 cancelled detached ticket must not replay after Resume');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario O2 shutdown');

      // O3: under omSkipIfRunning, reasserting Enabled := True revokes a queued
      // unstarted detached callback immediately so an arriving ordinary deadline
      // is not suppressed while the cancelled wrapper is still waiting in the queue.
      lCron.Free;
      lCron := TmaxCron.Create(ctPortable);
      lCron.ScheduleStore := lStore;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lSeen := nil;
      lEvent := nil;
      lHeadEntered.ResetEvent;
      ResetMaxCronExecutionCountsForTests;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'reenable-queued-detached-skip';
      lSeed.EventPlan := '@every 1s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.CompletedThrough := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omSkipIfRunning;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      Assert.AreEqual(1, lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lDueUs, lMonoDueUs: Int64;
            begin
              if CurrentMaxCronOccurrenceForTests(lDueUs, lMonoDueUs) then
              begin
                SetLength(lSeen, Length(lSeen) + 1);
                lSeen[High(lSeen)] := lDueUs;
              end;
              TInterlocked.Increment(lCalls);
            end;
        end), 'Scenario O3 restore failed');
      // Queue the detached callback from a worker thread without pumping the main thread yet
      // (avoid TThread.WaitFor before CheckSynchronize because Delphi WaitFor pumps the queue).
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lCron.TickAtUtcUs(lUtcUs);
          finally
            lHeadEntered.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      try
        lWorker.Start;
        Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
          'Scenario O3 worker queue tick timed out');
        // Revoke the queued unstarted detached ticket before pumping CheckSynchronize.
        lEvent.Enabled := True;
        // Ordinary deadline arrives on main thread while the cancelled wrapper is still queued.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario O3 cancelled queued detached callback suppressed ordinary omSkipIfRunning deadline');
        Assert.AreEqual(1, Integer(Length(lSeen)), 'Scenario O3 ordinary occurrence count');
        Assert.AreEqual(lBaseUtcUs + cCronUsPerSecond, lSeen[0],
          'Scenario O3 expected ordinary deadline occurrence');
        while CheckSynchronize(0) do
        begin
          // Drain the revoked detached wrapper from the main-thread queue.
        end;
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario O3 revoked detached wrapper should not execute when drained');
        lWorker.WaitFor;
      finally
        lWorker.Free;
      end;
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario O3 shutdown');
      Assert.AreEqual(0, GetMaxCronExecutionCountsForTests.Leaked, 'Scenario O3 leaked execution');

      // O4: queue an unstarted detached replay in omSerialize (so it holds fRunning as
      // fSerializedHead), switch to omSkipIfRunning, and reassert Enabled := True before
      // pumping CheckSynchronize; both live admission and save-time classification must
      // ignore the revoked serialized detached head immediately.
      lCron.Free;
      lCron := TmaxCron.Create(ctPortable);
      lCron.ScheduleStore := lStore;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lSeen := nil;
      lEvent := nil;
      lSavedCount := -1;
      lHeadEntered.ResetEvent;
      ResetMaxCronExecutionCountsForTests;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'reenable-serialized-detached-head-skip';
      lSeed.EventPlan := '@every 1s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + cCronUsPerSecond);
      lSeed.CompletedThrough := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omSerialize;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      Assert.AreEqual(1, lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            var
              lDueUs, lMonoDueUs: Int64;
            begin
              if CurrentMaxCronOccurrenceForTests(lDueUs, lMonoDueUs) then
              begin
                SetLength(lSeen, Length(lSeen) + 1);
                lSeen[High(lSeen)] := lDueUs;
              end;
              TInterlocked.Increment(lCalls);
            end;
        end), 'Scenario O4 restore failed');
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lCron.TickAtUtcUs(lUtcUs);
          finally
            lHeadEntered.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      try
        lWorker.Start;
        Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
          'Scenario O4 worker queue tick timed out');
        lEvent.OverlapMode := omSkipIfRunning;
        lEvent.Enabled := True;
        // Save right at the selection-to-dispatch boundary so CollectDetachedIntervalDueUtcMsLocked
        // evaluates the unreserved omSkipIfRunning expiry slot against the revoked serialized head.
        SetMaxCronAdmissionHook(
          procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
          begin
            if (aTarget = lEvent) and (aPoint = cCronAfterIntervalSelectForTests) and (lSavedCount < 0) then
            begin
              lCron.SaveScheduleState;
              if Length(lStoreObj.Saved) = 1 then
                lSavedCount := Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs);
            end;
          end);
        try
          Inc(lUtcUs, Int64(24) * 3600 * cCronUsPerSecond);
          Inc(lMonoUs, Int64(24) * 3600 * cCronUsPerSecond);
          lCron.TickAtUtcUs(lUtcUs);
        finally
          SetMaxCronAdmissionHook(nil);
        end;
        Assert.AreEqual(1, lSavedCount,
          'Scenario O4 save-time classification treated revoked serialized detached head as busy');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario O4 revoked serialized detached head suppressed ordinary omSkipIfRunning deadline');
        Assert.AreEqual(1, Integer(Length(lSeen)), 'Scenario O4 ordinary occurrence count');
        Assert.AreEqual(lBaseUtcUs + cCronUsPerSecond, lSeen[0],
          'Scenario O4 expected ordinary deadline occurrence');
        while CheckSynchronize(0) do
        begin
          // Drain the revoked serialized detached head from the main-thread queue.
        end;
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario O4 revoked serialized detached head should not execute when drained');
        lWorker.WaitFor;
      finally
        SetMaxCronAdmissionHook(nil);
        lWorker.Free;
      end;
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario O4 shutdown');
      Assert.AreEqual(0, GetMaxCronExecutionCountsForTests.Leaked, 'Scenario O4 leaked execution');

      // O4b: two detached tickets A and B in omSerialize; fail B once pre-admission,
      // then retry B behind A with a callback whose final release throws. Replace the
      // callback, switch to omSkipIfRunning, reassert Enabled := True, and call RunNow
      // before pumping A. If draining revoked B throws, the admitted RunNow head must
      // roll back cleanly so a later RunNow and Shutdown both succeed.
      lCron.Free;
      lCron := TmaxCron.Create(ctPortable);
      lCron.ScheduleStore := lStore;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lHookHits := 0;
      lFollowerArmed := 0;
      lFollowerRaised := 0;
      lFollowerCalls := 0;
      lEvent := nil;
      lHeadEntered.ResetEvent;
      lWorker2Done := TEvent.Create(nil, True, False, '');
      ResetMaxCronExecutionCountsForTests;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'reenable-throwing-revoked-follower';
      lSeed.EventPlan := '@every 1s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.CompletedThrough := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omSerialize;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [
        (lBaseUtcUs + 200 * cCronUsPerMs) div cCronUsPerMs,
        (lBaseUtcUs + 400 * cCronUsPerMs) div cCronUsPerMs
      ];
      lStoreObj.Save([lSeed]);
      Assert.AreEqual(1, lCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          lEvent := aTarget;
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
            end;
        end), 'Scenario O4b restore failed');
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aTarget = lEvent) and (aPoint = cCronBeforeExecutionForTests) then
          begin
            if TInterlocked.Increment(lHookHits) = 2 then
              raise EAdmissionFailure.Create('Scenario O4b inject B retry');
          end;
        end);
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            try
              lCron.TickAtUtcUs(lUtcUs);
            except
              on EAdmissionFailure do
              begin
                // Expected injected pre-admission failure for detached ticket B.
              end;
            end;
          finally
            lHeadEntered.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      lWorker2 := nil;
      try
        lWorker.Start;
        Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
          'Scenario O4b first worker tick timed out');
        SetMaxCronAdmissionHook(nil);
        // Retry B behind still-queued A using a callback whose final release will throw.
        AssignFollowerMarkerCallback(lEvent, @lFollowerArmed, @lFollowerRaised, @lFollowerCalls);
        lWorker2 := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              lCron.TickAtUtcUs(lUtcUs);
            finally
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker2.FreeOnTerminate := False;
        lWorker2.Start;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
          'Scenario O4b second worker retry tick timed out');
        // Replace event callback so B holds the sole remaining reference to the throwing closure.
        lEvent.OnScheduleProc :=
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end;
        TInterlocked.Exchange(lFollowerArmed, 1);
        lEvent.OverlapMode := omSkipIfRunning;
        lEvent.Enabled := True;
        lManualOk := False;
        try
          lEvent.RunNow;
        except
          on E: EAdmissionFailure do
            lManualOk := E.Message = 'follower callback release boom';
        end;
        Assert.IsTrue(lManualOk, 'Scenario O4b expected throwing revoked follower exception');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lFollowerRaised, 0, 0),
          'Scenario O4b throwing follower release did not fire');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario O4b rolled-back RunNow should not have executed');
        // After rolling back the admitted replacement on drain failure, a later RunNow must succeed.
        Assert.IsTrue(lEvent.RunNow, 'Scenario O4b follow-up RunNow stranded after drain exception');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario O4b follow-up RunNow callback did not run');
        while CheckSynchronize(0) do
        begin
          // Drain revoked detached head A from the main-thread queue.
        end;
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario O4b revoked detached head A should not execute when drained');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lFollowerCalls, 0, 0),
          'Scenario O4b revoked follower B should not execute');
        lWorker.WaitFor;
        lWorker2.WaitFor;
      finally
        SetMaxCronAdmissionHook(nil);
        TInterlocked.Exchange(lFollowerArmed, 0);
        lWorker.Free;
        lWorker2.Free;
        lWorker2Done.Free;
      end;
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario O4b shutdown stranded after drain exception');
      Assert.AreEqual(0, GetMaxCronExecutionCountsForTests.Leaked, 'Scenario O4b leaked execution');
    finally
      lHeadHold.SetEvent;
      lCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
      lStore := nil;
      lHeadHold.Free;
      lHeadEntered.Free;
    end;

    // Scenario P: if a merge restore binder enables an interval and zone preparation then
    // raises, the binder-published ordinary wake must already be unpublished BEFORE
    // preparation throws and must remain disabled after failure.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lEvent := nil;
    lZoneProbeArmed := False;
    lZoneProbeHit := False;
    lCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lSeed := Default(TMaxCronPersistedEvent);
      lSeed.Name := 'merge-binder-zone-fail';
      lSeed.EventPlan := '@every 1s';
      lSeed.Dialect := cdMaxCron;
      lSeed.Enabled := True;
      lSeed.ValidFrom := CronInstantUsToDateTime(lBaseUtcUs);
      lSeed.InvokeMode := imMainThread;
      lSeed.OverlapMode := omAllowOverlap;
      lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
      lStoreObj.Save([lSeed]);
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lSavedUtc, lSavedMono: Int64;
        begin
          if not lZoneProbeArmed then Exit;
          lZoneProbeArmed := False;
          lZoneProbeHit := True;
          // Prove early StopLocked already disabled the binder-enabled row and removed
          // its wake BEFORE preparation fails or the outer exception handler runs.
          Assert.IsFalse(lEvent.Enabled,
            'Scenario P binder-enabled event must already be disabled during merge preparation');
          Assert.IsTrue(lEvent.NextSchedule = 0,
            'Scenario P binder-enabled event must have no deadline during merge preparation');
          lSavedUtc := lUtcUs;
          lSavedMono := lMonoUs;
          try
            Inc(lUtcUs, 2 * cCronUsPerSecond);
            Inc(lMonoUs, 2 * cCronUsPerSecond);
            lCron.TickAtUtcUs(lUtcUs);
          finally
            lUtcUs := lSavedUtc;
            lMonoUs := lSavedMono;
          end;
          Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
            'Scenario P binder-published wake dispatched during merge preparation');
          raise EAdmissionFailure.Create('merge anchor zone boom');
        end));
      lManualOk := False;
      try
        lCron.RestoreScheduleState(False,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
            aTarget.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              begin
                TInterlocked.Increment(lCalls);
              end;
            // Binder prematurely enables the row before RestoreExecutionState prepares the anchor.
            aTarget.Run;
            lZoneProbeArmed := True;
          end);
      except
        on E: EAdmissionFailure do
          lManualOk := E.Message = 'merge anchor zone boom';
      end;
      lZoneProbeArmed := False;
      Assert.IsTrue(lZoneProbeHit, 'Scenario P preparation probe did not run');
      Assert.IsTrue(lManualOk, 'Scenario P expected zone preparation failure');
      Assert.IsNotNull(lEvent, 'Scenario P binder should have captured registered event');
      Assert.IsFalse(lEvent.Enabled, 'Scenario P failed merge restore left binder-enabled event runnable');
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('scenario-p UTC', TCronFixedZoneSource.Create(0))));
      Inc(lUtcUs, 5 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario P binder-published wake survived merge restore preparation failure');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario P shutdown');
    finally
      lZoneProbeArmed := False;
      lCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
      lStore := nil;
    end;

    // Scenario Q: an in-flight prior-plan cron callback must not re-enable an expired
    // replacement interval or pull its checkpoint back to the old cron due on Save/Restore.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lEvent := nil;
    lHeadHold := TEvent.Create(nil, True, False, '');
    lHeadEntered := TEvent.Create(nil, True, False, '');
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('scenario-q UTC', TCronFixedZoneSource.Create(0))));
    lCron := TmaxCron.Create(ctPortable);
    lRestoredCron := TmaxCron.Create(ctPortable);
    lStoreObj := TDispatchMemoryStore.Create;
    lStore := lStoreObj;
    try
      lCron.ScheduleStore := lStore;
      lCron.DefaultMisfirePolicy := mpCatchUpAll;
      lCron.DefaultMisfireCatchUpLimit := 4;
      lEvent := lCron.Add('cron-replaced-by-expired-interval', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          if TInterlocked.Increment(lCalls) = 1 then
          begin
            lHeadEntered.SetEvent;
            lHeadHold.WaitFor(5000);
          end;
        end);
      lEvent.TimeZoneId := 'UTC';
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omAllowOverlap;
      lEvent.Run;
      // 1. Fire the cron event at +1s and hold its callback open.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario Q cron callback did not start');
      // 2. Replace the plan with an interval that expires after one slot, while cron is still running.
      lEvent.InvokeMode := imMainThread;
      lEvent.ValidTo := CronInstantUsToDateTime(lUtcUs + 2 * cCronUsPerSecond);
      lEvent.EventPlan := '@every 1s';
      // 3. Advance past ValidTo + max offset so the replacement interval runs its slots and auto-expires.
      Inc(lUtcUs, Int64(24) * 3600 * cCronUsPerSecond);
      Inc(lMonoUs, Int64(24) * 3600 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.IsFalse(lEvent.Enabled, 'Scenario Q replacement interval should have expired');
      // 4. Save while the old cron callback is still running.
      lCron.SaveScheduleState;
      Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario Q saved row count');
      Assert.IsFalse(lStoreObj.Saved[0].Enabled,
        'Scenario Q prior-plan cron callback re-enabled expired replacement interval on save');
      Assert.IsTrue(CronDateTimeToInstantUs(lStoreObj.Saved[0].CompletedThrough) >=
        lBaseUtcUs + 2 * cCronUsPerSecond,
        'Scenario Q prior-plan cron callback pulled checkpoint backwards');
      Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
        'Scenario Q expired interval with settled runs should have empty detached journal');
      // 5. Restore into a fresh scheduler and verify the expired interval stays disabled and silent.
      lRestoredCron.ScheduleStore := lStore;
      lCalls := 0;
      Assert.AreEqual(1, lRestoredCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          Assert.IsFalse(aRow.Enabled, 'Scenario Q restored row should be disabled');
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lCalls);
            end;
        end), 'Scenario Q restore failed');
      Inc(lUtcUs, 5 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * cCronUsPerSecond);
      lRestoredCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario Q restored expired interval must not run');
      lHeadHold.SetEvent;
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario Q source shutdown');
      Assert.IsTrue(lRestoredCron.Shutdown(5000, spWait), 'Scenario Q restored shutdown');

      // Scenario Q2: capped still-enabled variant of Q. Start and hold a cron callback,
      // replace its plan with "@every 1s limit 1", and save before the first interval
      // deadline. Both live and restored events carry the prior start charge and retire
      // at limit 1 without firing an extra interval callback.
      lCron.ScheduleStore := nil;
      lRestoredCron.ScheduleStore := nil;
      lCron.Free;
      lRestoredCron.Free;
      lCron := TmaxCron.Create(ctPortable);
      lRestoredCron := TmaxCron.Create(ctPortable);
      lCron.ScheduleStore := lStore;
      lRestoredCron.ScheduleStore := lStore;
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lEvent := nil;
      lHeadHold.ResetEvent;
      lHeadEntered.ResetEvent;
      lEvent := lCron.Add('cron-replaced-by-capped-interval', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          if TInterlocked.Increment(lCalls) = 1 then
          begin
            lHeadEntered.SetEvent;
            lHeadHold.WaitFor(5000);
          end;
        end);
      lEvent.TimeZoneId := 'UTC';
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omAllowOverlap;
      lEvent.Run;
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario Q2 cron callback did not start');
      lEvent.InvokeMode := imMainThread;
      lEvent.EventPlan := '@every 1s limit 1';
      Assert.IsTrue(lEvent.Enabled, 'Scenario Q2 replacement interval should still be enabled before deadline');
      // Save while the prior cron callback is open and before the first interval deadline.
      lCron.SaveScheduleState;
      Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario Q2 saved row count');
      Assert.AreEqual(UInt64(1), lStoreObj.Saved[0].NumOfExecutionsPerformed,
        'Scenario Q2 saved row dropped prior-plan cron execution charge');
      Assert.AreEqual(0, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
        'Scenario Q2 saved row should not journal prior-plan cron start as detached interval');
      // Restore into a fresh scheduler and advance both live and restored past the interval deadline.
      lFollowerCalls := 0;
      Assert.AreEqual(1, lRestoredCron.RestoreScheduleState(True,
        procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
        begin
          aTarget.OnScheduleProc :=
            procedure(aSender: IMaxCronEvent)
            begin
              TInterlocked.Increment(lFollowerCalls);
            end;
        end), 'Scenario Q2 restore failed');
      Inc(lUtcUs, 3 * cCronUsPerSecond);
      Inc(lMonoUs, 3 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      lRestoredCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario Q2 live capped interval should not fire beyond limit 1');
      Assert.IsFalse(lEvent.Enabled, 'Scenario Q2 live capped interval should retire at limit 1');
      Assert.AreEqual(0, TInterlocked.CompareExchange(lFollowerCalls, 0, 0),
        'Scenario Q2 restored capped interval executed an extra callback past limit 1');
      lHeadHold.SetEvent;
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario Q2 source shutdown');
      Assert.IsTrue(lRestoredCron.Shutdown(5000, spWait), 'Scenario Q2 restored shutdown');
    finally
      lHeadHold.SetEvent;
      lCron.ScheduleStore := nil;
      lRestoredCron.ScheduleStore := nil;
      lCron.Shutdown(5000, spWait);
      lRestoredCron.Shutdown(5000, spWait);
      lCron.Free;
      lRestoredCron.Free;
      lEvent := nil;
      lStore := nil;
      lHeadHold.Free;
      lHeadEntered.Free;
    end;

    // Scenario R1: event removal (Delete, Clear, replacement RestoreScheduleState) must
    // defer releasing retained host zone references until BOTH fItemsLock and fLock are unlocked.
    for lModeIndex := 0 to 2 do
    begin
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lEvent := nil;
      lZoneDestroyCount := 0;
      lZoneSawItemsLockFree := True;
      lZoneSawLockFree := True;
      lCron := TmaxCron.Create(ctPortable);
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      try
        lCron.ScheduleStore := lStore;
        InstallReleaseProbeSystemZone(
          procedure
          var
            lThread: TThread;
            lDone: TEvent;
            lItemsFreeNow, lEventFreeNow: Boolean;
          begin
            TInterlocked.Increment(lZoneDestroyCount);
            lItemsFreeNow := False;
            lEventFreeNow := False;
            lDone := TEvent.Create(nil, True, False, '');
            try
              lThread := TThread.CreateAnonymousThread(
                procedure
                begin
                  try
                    lItemsFreeNow := MaxCronLocksAvailableForTests(lCron);
                    if lEvent <> nil then
                      lEventFreeNow := MaxCronEventLockAvailableForTests(lEvent)
                    else
                      lEventFreeNow := True;
                  finally
                    lDone.SetEvent;
                  end;
                end);
              lThread.FreeOnTerminate := False;
              try
                lThread.Start;
                Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                  'Scenario R1 release lock witness timed out');
                lThread.WaitFor;
              finally
                lThread.Free;
              end;
            finally
              lDone.Free;
            end;
            if not lItemsFreeNow then
              lZoneSawItemsLockFree := False;
            if not lEventFreeNow then
              lZoneSawLockFree := False;
          end);
        lEvent := lCron.Add('remove-continuation-zone');
        lEvent.EventPlan := '0 12 * * * * 0 0';
        lEvent.BlackoutStartTime := EncodeTime(11, 0, 0, 0);
        lEvent.BlackoutEndTime := EncodeTime(13, 0, 0, 0);
        lEvent.TimeZoneId := 'UTC';
        // Daily 12:00 inside [11:00, 13:00] blackout exhausts cMaxCronExclusionSearchAttempts
        // and leaves a pending cckActive continuation retaining fDueHostZone.
        lEvent.Run;
        // Replace global system zone so lEvent.fDueHostZone holds the sole reference to the probe zone.
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('r1-plain UTC', TCronFixedZoneSource.Create(0))));
        Assert.AreEqual(0, TInterlocked.CompareExchange(lZoneDestroyCount, 0, 0),
          'Scenario R1 probe zone should still be retained by pending continuation');
        case lModeIndex of
          0: Assert.IsTrue(lCron.Delete(lEvent.Id), 'Scenario R1 Delete failed');
          1: lCron.Clear;
          2:
            begin
              lSeed := Default(TMaxCronPersistedEvent);
              lSeed.Name := 'r1-replacement';
              lSeed.EventPlan := '@every 10s';
              lSeed.Dialect := cdMaxCron;
              lStoreObj.Save([lSeed]);
              Assert.AreEqual(1, lCron.RestoreScheduleState(True),
                'Scenario R1 replacement restore failed');
            end;
        end;
        Assert.AreEqual(1, TInterlocked.CompareExchange(lZoneDestroyCount, 0, 0),
          'Scenario R1 removal did not release retained continuation host zone');
        Assert.IsTrue(lZoneSawItemsLockFree,
          'Scenario R1 event removal released retained zone while fItemsLock was held');
        Assert.IsTrue(lZoneSawLockFree,
          'Scenario R1 event removal released retained zone while event fLock was held');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario R1 shutdown');
      finally
        lCron.ScheduleStore := nil;
        lCron.Shutdown(5000, spWait);
        lCron.Free;
        lEvent := nil;
        lStore := nil;
      end;
    end;

    // Scenario R2: exclusion edits must stage cron searches outside fLock and release
    // any cancelled pending-rearm host zone outside fLock.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lEvent := nil;
    lZoneProbeArmed := False;
    lZoneProbeHit := False;
    lZoneSawLockFree := True;
    lZoneDestroyCount := 0;
    lCron := TmaxCron.Create(ctPortable);
    try
      // R2a: enabled cron event exclusion and schedule property edits with uncached probe zone.
      SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          if not lZoneProbeArmed or (lEvent = nil) then Exit;
          lZoneProbeHit := True;
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario R2a lock witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end));
      lEvent := lCron.Add('exclusion-edit-unlocked');
      lEvent.EventPlan := '* * * * * * * 0';
      lEvent.Run;
      lZoneProbeArmed := True;
      try
        lEvent.WeekdaysOnly := True;
        lEvent.ExcludedDatesCsv := '2036-06-02';
        lEvent.BlackoutStartTime := EncodeTime(1, 0, 0, 0);
        lEvent.BlackoutEndTime := EncodeTime(2, 0, 0, 0);
        lEvent.DstSpringPolicy := dspRunAtNextValidTime;
        lEvent.DayMatchMode := dmOr;
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario R2a exclusion edit did not exercise probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario R2a exclusion edit invoked zone callback under fLock');

      // R2b: paused shared cron event with pending cckRearm releases fDueHostZone outside fLock
      // when WeekdaysOnly takes the cancellation route.
      lCron.RunCoordinator := TNoOpRunCoordinator.Create;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('r2b-setup UTC', TCronFixedZoneSource.Create(0))));
      lEvent := lCron.Add('paused-rearm-cancel-zone');
      lEvent.EventPlan := '0 12 * * * * 0 0';
      lEvent.BlackoutStartTime := EncodeTime(11, 0, 0, 0);
      lEvent.BlackoutEndTime := EncodeTime(13, 0, 0, 0);
      lEvent.Scope := esShared;
      lEvent.CrashPolicy := cpRerun;
      lEvent.TimeZoneId := 'UTC';
      lEvent.ValidTo := EncodeDate(2036, 5, 1);
      lEvent.Run;
      Assert.IsFalse(lEvent.Enabled, 'Scenario R2b event should auto-disable when ValidTo is in the past');
      lEvent.ValidTo := 0;
      lZoneDestroyCount := 0;
      lZoneSawLockFree := True;
      InstallReleaseProbeSystemZone(
        procedure
        var
          lThread: TThread;
          lDone: TEvent;
          lFreeNow: Boolean;
        begin
          TInterlocked.Increment(lZoneDestroyCount);
          lFreeNow := False;
          lDone := TEvent.Create(nil, True, False, '');
          try
            lThread := TThread.CreateAnonymousThread(
              procedure
              begin
                try
                  lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                finally
                  lDone.SetEvent;
                end;
              end);
            lThread.FreeOnTerminate := False;
            try
              lThread.Start;
              Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                'Scenario R2b release witness timed out');
              lThread.WaitFor;
            finally
              lThread.Free;
            end;
          finally
            lDone.Free;
          end;
          if not lFreeNow then
            lZoneSawLockFree := False;
        end);
      // Trigger rearm search (hits 4-year horizon -> cckRearm with fDueHostZone retained).
      lEvent.WeekdaysOnly := True;
      // Pause while cckRearm is active (allowed via CanRecoverSharedLocked), then swap system zone
      // so fDueHostZone is the sole reference to the probe zone.
      Assert.IsTrue(lEvent.Pause, 'Scenario R2b Pause with pending rearm failed');
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('r2b-plain UTC', TCronFixedZoneSource.Create(0))));
      Assert.AreEqual(0, TInterlocked.CompareExchange(lZoneDestroyCount, 0, 0),
        'Scenario R2b probe zone should still be retained by pending rearm');
      // Editing WeekdaysOnly on the paused event cancels the pending rearm and releases fDueHostZone.
      lEvent.WeekdaysOnly := False;
      Assert.AreEqual(1, TInterlocked.CompareExchange(lZoneDestroyCount, 0, 0),
        'Scenario R2b paused WeekdaysOnly edit did not release pending rearm zone');
      Assert.IsTrue(lZoneSawLockFree,
        'Scenario R2b paused WeekdaysOnly edit released pending rearm zone under fLock');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario R2 shutdown');
    finally
      lZoneProbeArmed := False;
      lCron.RunCoordinator := nil;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
    end;

    // Scenario S1: cron ticket eligibility recheck in CommitLocalStart (S1a) and
    // omSerializeCoalesce follower replacement (S1b) must call timezone providers
    // outside fLock.
    lUtcUs := lBaseUtcUs;
    lMonoUs := 10000000;
    lCalls := 0;
    lEvent := nil;
    lZoneProbeArmed := False;
    lZoneProbeHit := False;
    lZoneSawLockFree := True;
    lHeadHold := TEvent.Create(nil, True, False, '');
    lHeadEntered := TEvent.Create(nil, True, False, '');
    lCron := TmaxCron.Create(ctPortable);
    try
      // S1a: queue a LOCAL cron callback from a worker thread, bump CronEligibilityRevision
      // via WeekdaysOnly before CheckSynchronize runs CommitLocalStart, and witness fLock.
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s1a-init UTC', TCronFixedZoneSource.Create(0))));
      lEvent := lCron.Add('commit-local-start-cron-elig', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            lCron.TickAtUtcUs(lUtcUs);
          finally
            lHeadEntered.SetEvent;
          end;
        end);
      lWorker.FreeOnTerminate := False;
      try
        lWorker.Start;
        Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
          'Scenario S1a worker tick timed out');
        // Invalidate the queued ticket's CronEligibilityRevision (2036-06-01 is Monday).
        lEvent.WeekdaysOnly := True;
        SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
          procedure
          var
            lThread: TThread;
            lDone: TEvent;
            lFreeNow: Boolean;
          begin
            if not lZoneProbeArmed or (lEvent = nil) then Exit;
            lZoneProbeHit := True;
            lFreeNow := False;
            lDone := TEvent.Create(nil, True, False, '');
            try
              lThread := TThread.CreateAnonymousThread(
                procedure
                begin
                  try
                    lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                  finally
                    lDone.SetEvent;
                  end;
                end);
              lThread.FreeOnTerminate := False;
              try
                lThread.Start;
                Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                  'Scenario S1a lock witness timed out');
                lThread.WaitFor;
              finally
                lThread.Free;
              end;
            finally
              lDone.Free;
            end;
            if not lFreeNow then
              lZoneSawLockFree := False;
          end));
        lZoneProbeArmed := True;
        try
          while CheckSynchronize(0) do
          begin
            // Run queued CommitLocalStart with staged cron eligibility recheck.
          end;
        finally
          lZoneProbeArmed := False;
        end;
        lWorker.WaitFor;
      finally
        lWorker.Free;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario S1a CommitLocalStart did not invoke probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario S1a CommitLocalStart called zone provider under fLock');
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario S1a Sunday occurrence (2036-06-01) should be suppressed after WeekdaysOnly := True');

      // S1b: omSerializeCoalesce follower replacement with invalidated CronEligibilityRevision.
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lCron := TmaxCron.Create(ctPortable);
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lHookHits := 0;
      lEvent := nil;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      lZoneSawLockFree := True;
      lHeadHold.ResetEvent;
      lHeadEntered.ResetEvent;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s1b-init UTC', TCronFixedZoneSource.Create(0))));
      lEvent := lCron.Add('coalesce-replace-cron-elig', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          if TInterlocked.Increment(lCalls) = 1 then
          begin
            lHeadEntered.SetEvent;
            lHeadHold.WaitFor(5000);
          end;
        end);
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omSerializeCoalesce;
      lEvent.Run;
      // 1. Start head and hold it open.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
        'Scenario S1b head callback did not start');
      // 2. Enqueue first pending follower.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      // 3. On next due's admission (before DispatchScheduledCallbacks locks), bump
      //    CronEligibilityRevision and install the uncached lock-probing zone.
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aTarget = lEvent) and (aPoint = cCronBeforeExecutionForTests) and
            (TInterlocked.Increment(lHookHits) = 1) then
          begin
            lEvent.WeekdaysOnly := True;
            SetCronSystemTimeZoneForTests(TZoneLockProbeTimeZone.Create(
              procedure
              var
                lThread: TThread;
                lDone: TEvent;
                lFreeNow: Boolean;
              begin
                if not lZoneProbeArmed or (lEvent = nil) then Exit;
                lZoneProbeHit := True;
                lFreeNow := False;
                lDone := TEvent.Create(nil, True, False, '');
                try
                  lThread := TThread.CreateAnonymousThread(
                    procedure
                    begin
                      try
                        lFreeNow := MaxCronEventLockAvailableForTests(lEvent);
                      finally
                        lDone.SetEvent;
                      end;
                    end);
                  lThread.FreeOnTerminate := False;
                  try
                    lThread.Start;
                    Assert.AreEqual(TWaitResult.wrSignaled, lDone.WaitFor(3000),
                      'Scenario S1b lock witness timed out');
                    lThread.WaitFor;
                  finally
                    lThread.Free;
                  end;
                finally
                  lDone.Free;
                end;
                if not lFreeNow then
                  lZoneSawLockFree := False;
              end));
            lZoneProbeArmed := True;
          end;
        end);
      try
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
      finally
        lZoneProbeArmed := False;
        SetMaxCronAdmissionHook(nil);
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario S1b coalesce replacement did not invoke probe zone');
      Assert.IsTrue(lZoneSawLockFree, 'Scenario S1b coalesce replacement called zone provider under fLock');
      lHeadHold.SetEvent;
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S1b shutdown');
    finally
      lZoneProbeArmed := False;
      SetMaxCronAdmissionHook(nil);
      lHeadHold.SetEvent;
      lCron.Shutdown(5000, spWait);
      lCron.Free;
      lEvent := nil;
      lHeadHold.Free;
      lHeadEntered.Free;
    end;

    // Scenario S2: mid-checkTimer staged search edits (verified AFTER TickDueEventsHeap
    // has popped the due event and entered checkTimer's unlocked search, not during
    // TickAtUtcUs's initial UtcUsToWallUs conversion):
    //   S2a: replacing an enabled cron event with "@every 10s" must not parse it as cron.
    //   S2b: changing mpCatchUpAll to mpSkip must refresh both misfire policy and catch-up
    //        limit on retry and discard the late occurrence.
    lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
    lCron := nil;
    try
      SetTestEnvironmentVariable('MAXCRON_ENGINE', 'heap');
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lEvent := nil;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s2a-probe', TProbingFixedRuleSource.Create(0, cCronMsPerSecond,
          procedure(aUtcMs: Int64)
          var
            lCurVisited, lCurRebuilds: UInt64;
          begin
            if not lZoneProbeArmed or (lEvent = nil) or (lCron = nil) then Exit;
            lCron.GetTickMetricsForTests(lCurVisited, lCurRebuilds);
            if lCurVisited < 1 then Exit;
            lZoneProbeArmed := False;
            lZoneProbeHit := True;
            // Swap the enabled cron event to an interval plan inside checkTimer's staged search.
            lEvent.EventPlan := '@every 10s';
          end))));
      lCron := TmaxCron.Create(ctPortable);
      lEvent := lCron.Add('cron-to-interval-mid-tick', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.Run;
      // Prime heap at lBaseUtcUs (before +1s due) so lVisited counts only popped entries.
      lCron.TickAtUtcUs(lUtcUs);
      lCron.ResetTickMetricsForTests;
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lZoneProbeArmed := True;
      try
        lCron.TickAtUtcUs(lUtcUs);
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario S2a probe did not run inside checkTimer staged search');
      lCron.GetTickMetricsForTests(lVisited, lRebuilds);
      Assert.IsTrue(lVisited >= 1, 'Scenario S2a expected heap event to have been popped');
      Assert.AreEqual('@every 10s', lEvent.EventPlan, 'Scenario S2a plan should be replaced with interval');
      Assert.IsTrue(lEvent.Enabled, 'Scenario S2a replacement interval should remain enabled');
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario S2a old cron occurrence should abort once replaced by interval');
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s2a-plain UTC', TCronFixedZoneSource.Create(0))));
      Inc(lUtcUs, 10 * cCronUsPerSecond);
      Inc(lMonoUs, 10 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario S2a replacement interval should fire after 10s');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S2a shutdown');
      lCron.Free;
      lCron := nil;
      lEvent := nil;

      // S2b: late tick with mpCatchUpAll switched to mpSkip inside checkTimer's staged search.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s2b-probe', TProbingFixedRuleSource.Create(0, cCronMsPerSecond,
          procedure(aUtcMs: Int64)
          var
            lCurVisited, lCurRebuilds: UInt64;
          begin
            if not lZoneProbeArmed or (lEvent = nil) or (lCron = nil) then Exit;
            lCron.GetTickMetricsForTests(lCurVisited, lCurRebuilds);
            if lCurVisited < 1 then Exit;
            lZoneProbeArmed := False;
            lZoneProbeHit := True;
            lEvent.MisfirePolicy := mpSkip;
          end))));
      lCron := TmaxCron.Create(ctPortable);
      lEvent := lCron.Add('cron-misfire-edit-mid-tick', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.Run;
      // Prime heap at lBaseUtcUs (before +1s due) so lVisited counts only popped entries.
      lCron.TickAtUtcUs(lUtcUs);
      lCron.ResetTickMetricsForTests;
      // Advance 5 seconds late (due was +1s, now is +5s).
      Inc(lUtcUs, 5 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * cCronUsPerSecond);
      lZoneProbeArmed := True;
      try
        lCron.TickAtUtcUs(lUtcUs);
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario S2b probe did not run inside checkTimer staged search');
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario S2b retried checkTimer with stale mpCatchUpAll instead of updated mpSkip');
      lPreview := lEvent.GetUpcomingRuns(1);
      Assert.AreEqual(1, Integer(Length(lPreview)), 'Scenario S2b next run preview count');
      Assert.AreEqual(lBaseUtcUs + 6 * cCronUsPerSecond, lPreview[0].UtcUs,
        'Scenario S2b mpSkip retry should advance next due past now');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S2b shutdown');
      lCron.Free;
      lCron := nil;
      lEvent := nil;

      // S2c: late tick with mpSkip switched to mpCatchUpAll inside checkTimer's staged search
      // must refresh BOTH misfire policy and catch-up limit (DefaultMisfireCatchUpLimit = 3).
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s2c-probe', TProbingFixedRuleSource.Create(0, cCronMsPerSecond,
          procedure(aUtcMs: Int64)
          var
            lCurVisited, lCurRebuilds: UInt64;
          begin
            if not lZoneProbeArmed or (lEvent = nil) or (lCron = nil) then Exit;
            lCron.GetTickMetricsForTests(lCurVisited, lCurRebuilds);
            if lCurVisited < 1 then Exit;
            lZoneProbeArmed := False;
            lZoneProbeHit := True;
            lEvent.MisfirePolicy := mpCatchUpAll;
          end))));
      lCron := TmaxCron.Create(ctPortable);
      lCron.DefaultMisfireCatchUpLimit := 3;
      lEvent := lCron.Add('cron-catchup-limit-edit-mid-tick', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.MisfirePolicy := mpSkip;
      lEvent.Run;
      // Prime heap at lBaseUtcUs (before +1s due) so lVisited counts only popped entries.
      lCron.TickAtUtcUs(lUtcUs);
      lCron.ResetTickMetricsForTests;
      // Advance 5 seconds late (+1s..+5s are due); switching mpSkip -> mpCatchUpAll must catch up 3.
      Inc(lUtcUs, 5 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * cCronUsPerSecond);
      lZoneProbeArmed := True;
      try
        lCron.TickAtUtcUs(lUtcUs);
      finally
        lZoneProbeArmed := False;
      end;
      Assert.IsTrue(lZoneProbeHit, 'Scenario S2c probe did not run inside checkTimer staged search');
      Assert.AreEqual(3, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario S2c retried checkTimer with stale catch-up limit instead of refreshed limit 3');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S2c shutdown');
    finally
      lZoneProbeArmed := False;
      if lCron <> nil then
      begin
        lCron.Shutdown(5000, spWait);
        lCron.Free;
      end;
      lEvent := nil;
      RestoreTestEnvironmentVariable(lSavedEngine);
    end;

    // Scenario S3: a failed staged cron search in heap mode (after BOTH due entries have
    // been popped from the heap) must mark the heap dirty rather than stranding events.
    lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
    lCron := nil;
    try
      SetTestEnvironmentVariable('MAXCRON_ENGINE', 'heap');
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lCalls2 := 0;
      lEvent := nil;
      lEvent2 := nil;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s3-probe', TProbingFixedRuleSource.Create(0, cCronMsPerSecond,
          procedure(aUtcMs: Int64)
          var
            lCurVisited, lCurRebuilds: UInt64;
          begin
            if not lZoneProbeArmed or (lCron = nil) then Exit;
            lCron.GetTickMetricsForTests(lCurVisited, lCurRebuilds);
            // Fire ONLY after TickDueEventsHeap has popped BOTH due entries.
            if lCurVisited < 2 then Exit;
            lZoneProbeArmed := False;
            lZoneProbeHit := True;
            raise EAdmissionFailure.Create('heap staged search boom');
          end))));
      lCron := TmaxCron.Create(ctPortable);
      lEvent := lCron.Add('heap-search-fail-1', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.Run;
      lEvent2 := lCron.Add('heap-search-fail-2', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls2);
        end);
      lEvent2.InvokeMode := imMainThread;
      lEvent2.Run;
      // Prime heap at lBaseUtcUs (before +1s due) so lVisited counts only the 2 popped entries.
      lCron.TickAtUtcUs(lUtcUs);
      lCron.ResetTickMetricsForTests;
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lZoneProbeArmed := True;
      lManualOk := False;
      try
        lCron.TickAtUtcUs(lUtcUs);
      except
        on E: EAdmissionFailure do
          lManualOk := E.Message = 'heap staged search boom';
      end;
      lZoneProbeArmed := False;
      Assert.IsTrue(lZoneProbeHit, 'Scenario S3 search probe did not fire after heap pop');
      Assert.IsTrue(lManualOk, 'Scenario S3 expected injected search failure');
      lCron.GetTickMetricsForTests(lVisited, lRebuilds);
      Assert.AreEqual(UInt64(2), lVisited, 'Scenario S3 expected both heap entries popped before failure');
      lCron.ResetTickMetricsForTests;
      // Next tick must rebuild the heap and fire BOTH due events.
      Inc(lUtcUs, cCronUsPerSecond);
      Inc(lMonoUs, cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      lCron.GetTickMetricsForTests(lVisited, lRebuilds);
      Assert.IsTrue(lRebuilds >= 1, 'Scenario S3 failed heap batch did not trigger heap rebuild');
      Assert.IsTrue(TInterlocked.CompareExchange(lCalls, 0, 0) >= 1,
        'Scenario S3 first due event was stranded out of the heap');
      Assert.IsTrue(TInterlocked.CompareExchange(lCalls2, 0, 0) >= 1,
        'Scenario S3 second due event was stranded out of the heap');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S3 shutdown');
    finally
      lZoneProbeArmed := False;
      if lCron <> nil then
      begin
        lCron.Shutdown(5000, spWait);
        lCron.Free;
      end;
      lEvent := nil;
      lEvent2 := nil;
      RestoreTestEnvironmentVariable(lSavedEngine);
    end;

    // Scenario S4a: an interrupted RefreshCronHostZone (verified via stored due & zone
    // AFTER event 1 has committed its refresh and strictly at event 2's refresh boundary)
    // must keep the refresh retryable so event 2's earlier UTC due is reconciled and fires on time.
    lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
    lCron := nil;
    try
      SetTestEnvironmentVariable('MAXCRON_ENGINE', 'heap');
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lCalls2 := 0;
      lEvent := nil;
      lEvent2 := nil;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s4a-utc0', TCronFixedZoneSource.Create(0))));
      lCron := TmaxCron.Create(ctPortable);
      // Event 1: June 1 14:05 LOCAL (June 1 14:05 UTC under UTC+0 -> June 1 12:05 UTC under UTC+2).
      // Event 2: June 20 15:05 LOCAL (June 20 15:05 UTC under UTC+0 -> June 20 13:05 UTC under UTC+2).
      // GetPeriod coalesces up to +3d and CronZonePeriodRanges looks ahead 2*26h + 3d, so Event 1
      // never queries past ~June 11, while Event 2 must probe >= June 15 (14 days ahead).
      lEvent := lCron.Add('host-refresh-1', '5 14 1 6 * * 0 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.MisfirePolicy := mpSkip;
      lEvent.Run;
      lEvent2 := lCron.Add('host-refresh-2', '5 15 20 6 * * 0 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCalls2);
        end);
      lEvent2.InvokeMode := imMainThread;
      lEvent2.MisfirePolicy := mpSkip;
      lEvent2.Run;
      // Prime heap and fCronHostZone under UTC+0 at 2036-06-01 12:00:00 UTC.
      lCron.TickAtUtcUs(lUtcUs);
      // Switch to UTC+2 with 1-day periods: UtcUsToWallUs(June 1) and Event 1 (June 1 14:05)
      // complete well before June 15, then Event 2 (June 20 15:05) probes >= June 15 and faults.
      SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
        CreateCronZone('s4a-utc2', TProbingFixedRuleSource.Create(
          120,
          Int64(86400) * cCronMsPerSecond,
          procedure(aUtcMs: Int64)
          var
            lProbeDueUs: Int64;
            lProbeZone: string;
          begin
            if not lZoneProbeArmed then Exit;
            if aUtcMs < (lBaseUtcUs div cCronUsPerMs) + Int64(14) * 86400 * cCronMsPerSecond then Exit;
            lZoneProbeArmed := False;
            lZoneProbeHit := True;
            // Prove Event 1 has ALREADY committed its stored UTC+2 deadline & zone AND
            // Event 2 is still at its UTC+0 deadline & zone before faulting Event 2.
            Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lProbeDueUs, lProbeZone),
              'Scenario S4a expected Event 1 stored due');
            Assert.AreEqual(lBaseUtcUs + 5 * 60 * cCronUsPerSecond, lProbeDueUs,
              'Scenario S4a expected Event 1 stored UTC due = 12:05 before fault');
            Assert.AreEqual('s4a-utc2', lProbeZone,
              'Scenario S4a expected Event 1 stored host zone = s4a-utc2 before fault');
            Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent2, lProbeDueUs, lProbeZone),
              'Scenario S4a expected Event 2 stored due');
            Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond +
              Int64(3) * 3600 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
              lProbeDueUs, 'Scenario S4a expected Event 2 still on UTC+0 June 20 15:05 before fault');
            Assert.AreEqual('s4a-utc0', lProbeZone,
              'Scenario S4a expected Event 2 still on s4a-utc0 before fault');
            raise EAdmissionFailure.Create('mid-host-refresh boom');
          end))));
      lZoneProbeArmed := True;
      lManualOk := False;
      try
        lCron.TickAtUtcUs(lUtcUs);
      except
        on E: EAdmissionFailure do
          lManualOk := E.Message = 'mid-host-refresh boom';
      end;
      lZoneProbeArmed := False;
      Assert.IsTrue(lZoneProbeHit, 'Scenario S4a mid-refresh probe did not fire on Event 2');
      Assert.IsTrue(lManualOk, 'Scenario S4a expected mid-batch RefreshCronHostZone failure');
      Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent2, lStoredDueUs, lStoredZoneName),
        'Scenario S4a Event 2 stored due after fault');
      Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond +
        Int64(3) * 3600 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
        lStoredDueUs, 'Scenario S4a Event 2 should remain at June 20 15:05 UTC immediately after fault');
      Assert.AreEqual('s4a-utc0', lStoredZoneName,
        'Scenario S4a Event 2 should remain on s4a-utc0 immediately after fault');
      // Advance to June 1 12:05:00 UTC: retryable RefreshCronHostZone reconciles Event 2 and Event 1 fires.
      Inc(lUtcUs, 5 * 60 * cCronUsPerSecond);
      Inc(lMonoUs, 5 * 60 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
        'Scenario S4a first LOCAL event did not fire at refreshed 12:05 UTC due');
      Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent2, lStoredDueUs, lStoredZoneName),
        'Scenario S4a Event 2 stored due after retryable refresh');
      Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond +
        Int64(60) * 60 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
        lStoredDueUs, 'Scenario S4a Event 2 should now store refreshed June 20 13:05 UTC due');
      Assert.AreEqual('s4a-utc2', lStoredZoneName,
        'Scenario S4a Event 2 should now store s4a-utc2 host zone');
      // Advance to June 20 13:05:00 UTC (still 2h before Event 2's old June 20 15:05 UTC heap key): Event 2 must fire.
      Inc(lUtcUs, Int64(19) * 86400 * cCronUsPerSecond + Int64(60) * 60 * cCronUsPerSecond);
      Inc(lMonoUs, Int64(19) * 86400 * cCronUsPerSecond + Int64(60) * 60 * cCronUsPerSecond);
      lCron.TickAtUtcUs(lUtcUs);
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls2, 0, 0),
        'Scenario S4a second LOCAL event missed earlier June 20 13:05 UTC due after interrupted host refresh');
      Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S4a shutdown');
      lCron.Free;
      lCron := nil;
      lEvent := nil;
      lEvent2 := nil;

      // Scenario S4b: Run on a disabled LOCAL event blocks in its unlocked search after capturing
      // UTC+0 while a tick switches the host zone to UTC+2 and publishes UTC+2. On release, Run
      // must detect the bumped host-zone revision, re-stage under UTC+2, and store 12:05 UTC.
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lHeadHold := TEvent.Create(nil, True, False, '');
      lHeadEntered := TEvent.Create(nil, True, False, '');
      lWorker2Done := TEvent.Create(nil, True, False, '');
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4b-utc0', TProbingFixedRuleSource.Create(0, Int64(3600) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              if not lZoneProbeArmed then Exit;
              lZoneProbeArmed := False;
              lZoneProbeHit := True;
              lHeadEntered.SetEvent;
              lWorkerWaitRes := lHeadHold.WaitFor(5000);
            end))));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('run-race-host-refresh', '5 14 * * * * 0 0',
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end);
        lEvent.InvokeMode := imMainThread;
        lEvent.MisfirePolicy := mpSkip;
        // Prime fCronHostZone = UTC+0 while the event is still disabled.
        lCron.TickAtUtcUs(lUtcUs);
        // Start Run on a worker thread and block it inside its unlocked UTC+0 search.
        lZoneProbeArmed := True;
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              try
                lEvent.Run;
              except
                on E: Exception do
                  lWorkerError := E.ClassName + ': ' + E.Message;
              end;
            finally
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S4b worker Run did not enter unlocked UTC+0 search');
          // Switch host zone to UTC+2 and tick while Run is blocked (skips disabled event, publishes UTC+2).
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('s4b-utc2', TCronFixedZoneSource.Create(Int64(120) * 60000))));
          lCron.TickAtUtcUs(lUtcUs);
          // Prove Run is STILL blocked when the UTC+2 refresh completes.
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S4b worker Run exited before hold was released');
          // Release Run; it must detect the host-zone revision change and re-stage under UTC+2.
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S4b worker Run did not finish after release');
          lWorker.WaitFor;
        finally
          lHeadHold.SetEvent;
          lWorker.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S4b worker barrier timed out instead of being signaled');
        Assert.AreEqual('', lWorkerError, 'Scenario S4b worker Run raised: ' + lWorkerError);
        Assert.IsTrue(lZoneProbeHit, 'Scenario S4b Run probe did not fire');
        // Verify stored deadline & host zone directly BEFORE ticking at 12:05 UTC.
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S4b expected stored due after Run');
        Assert.AreEqual(lBaseUtcUs + 5 * 60 * cCronUsPerSecond, lStoredDueUs,
          'Scenario S4b Run committed stale UTC+0 deadline instead of 12:05 UTC');
        Assert.AreEqual('s4b-utc2', lStoredZoneName,
          'Scenario S4b Run committed stale host zone instead of s4b-utc2');
        Inc(lUtcUs, 5 * 60 * cCronUsPerSecond);
        Inc(lMonoUs, 5 * 60 * cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S4b LOCAL event missed 12:05 UTC due after Run/RefreshCronHostZone race');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S4b shutdown');
      finally
        lHeadHold.SetEvent;
        lHeadHold.Free;
        lHeadEntered.Free;
        lWorker2Done.Free;
      end;
      lCron.Free;
      lCron := nil;
      lEvent := nil;

      // Scenario S4c: a superseded RefreshCronHostZone (UTC+1) blocked inside RefreshHostZone
      // while a newer UTC+2 refresh completes must abort without overwriting UTC+2's 12:05 UTC due.
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lHeadHold := TEvent.Create(nil, True, False, '');
      lHeadEntered := TEvent.Create(nil, True, False, '');
      lWorker2Done := TEvent.Create(nil, True, False, '');
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4c-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('superseded-refresh-race', '5 14 20 6 * * 0 0',
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end);
        lEvent.InvokeMode := imMainThread;
        lEvent.MisfirePolicy := mpSkip;
        lEvent.Run;
        // Prime under UTC+0 (June 20 14:05 UTC).
        lCron.TickAtUtcUs(lUtcUs);
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S4c expected primed stored due');
        Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond +
          Int64(2) * 3600 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
          lStoredDueUs, 'Scenario S4c expected initial June 20 14:05 UTC due');
        Assert.AreEqual('s4c-utc0', lStoredZoneName, 'Scenario S4c expected initial s4c-utc0 zone');
        // Switch to UTC+1 with 1-day periods: UtcUsToWallUs(June 1 12:00) stays <= June 5,
        // while RefreshHostZone searches June 20 14:05 (>= June 15) and blocks on barrier.
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4c-utc1', TProbingFixedRuleSource.Create(
            60,
            Int64(86400) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              if not lZoneProbeArmed then Exit;
              if aUtcMs < (lBaseUtcUs div cCronUsPerMs) + Int64(14) * 86400 * cCronMsPerSecond then Exit;
              lZoneProbeArmed := False;
              lZoneProbeHit := True;
              lHeadEntered.SetEvent;
              lWorkerWaitRes := lHeadHold.WaitFor(5000);
            end))));
        lZoneProbeArmed := True;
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
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S4c worker UTC+1 refresh did not enter RefreshHostZone');
          // Supersede with UTC+2 on the main thread and complete its refresh to June 20 12:05 UTC.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('s4c-utc2', TCronFixedZoneSource.Create(Int64(120) * 60000))));
          lCron.TickAtUtcUs(lUtcUs);
          Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
            'Scenario S4c expected UTC+2 stored due');
          Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
            lStoredDueUs, 'Scenario S4c expected June 20 12:05 UTC after UTC+2 refresh');
          Assert.AreEqual('s4c-utc2', lStoredZoneName,
            'Scenario S4c expected s4c-utc2 after UTC+2 refresh');
          Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lExpectedHostRev, lHostRefreshPending),
            'Scenario S4c expected committed scheduler host zone after UTC+2 refresh');
          Assert.AreEqual('s4c-utc2', lHostZoneName,
            'Scenario S4c expected scheduler fCronHostZone = s4c-utc2 after UTC+2 refresh');
          Assert.IsFalse(lHostRefreshPending,
            'Scenario S4c expected fCronHostZoneRefreshPending = False after UTC+2 refresh');
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S4c superseded UTC+1 worker finished before hold release');
          // Release superseded UTC+1 worker; it must NOT overwrite June 20 12:05 UTC / s4c-utc2
          // nor overwrite the scheduler-wide committed host zone or revision.
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S4c worker did not exit after release');
          lWorker.WaitFor;
        finally
          lHeadHold.SetEvent;
          lWorker.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S4c worker barrier timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S4c worker raised: ' + lWorkerError);
        Assert.IsTrue(lZoneProbeHit, 'Scenario S4c UTC+1 refresh probe did not fire');
        // Verify scheduler-wide committed host zone & revision BEFORE any subsequent tick.
        Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lHostZoneRev, lHostRefreshPending),
          'Scenario S4c expected scheduler host zone after superseded worker exit');
        Assert.AreEqual('s4c-utc2', lHostZoneName,
          'Scenario S4c superseded UTC+1 refresh overwrote scheduler fCronHostZone');
        Assert.AreEqual(lExpectedHostRev, lHostZoneRev,
          'Scenario S4c superseded UTC+1 refresh altered scheduler host-zone revision');
        Assert.IsFalse(lHostRefreshPending,
          'Scenario S4c superseded UTC+1 refresh left host-zone refresh pending');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S4c expected stored due after superseded worker exit');
        Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
          lStoredDueUs, 'Scenario S4c superseded UTC+1 refresh overwrote UTC+2 June 20 12:05 UTC due');
        Assert.AreEqual('s4c-utc2', lStoredZoneName,
          'Scenario S4c superseded UTC+1 refresh overwrote s4c-utc2 host zone');
        Inc(lUtcUs, Int64(19) * 86400 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond);
        Inc(lMonoUs, Int64(19) * 86400 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S4c LOCAL event missed June 20 12:05 UTC due after superseded UTC+1 refresh');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S4c shutdown');
      finally
        lHeadHold.SetEvent;
        lHeadHold.Free;
        lHeadEntered.Free;
        lWorker2Done.Free;
      end;
      lCron.Free;
      lCron := nil;
      lEvent := nil;

      // Scenario S4d: interval merge-restore with absent checkpoint and saved wall NextSchedule
      // (14:05) blocking in its UTC+0 anchor computation while a tick switches host zone to UTC+2
      // must invalidate the cached anchor on HostZoneRevision change and store 12:05 UTC.
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lHeadHold := TEvent.Create(nil, True, False, '');
      lHeadEntered := TEvent.Create(nil, True, False, '');
      lWorker2Done := TEvent.Create(nil, True, False, '');
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4d-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lCron.ScheduleStore := lStore;
        // Prime fCronHostZone = UTC+0.
        lCron.TickAtUtcUs(lUtcUs);
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'interval-restore-host-race';
        lSeed.EventPlan := '@every 10800s';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.InvokeMode := imMainThread;
        lSeed.OverlapMode := omAllowOverlap;
        lSeed.CompletedThrough := 0;
        // Saved wall deadline = 14:05:00 local (14:05 UTC under UTC+0, 12:05 UTC under UTC+2).
        lSeed.NextSchedule := CronInstantUsToDateTime(
          lBaseUtcUs + Int64(2) * 3600 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond);
        lStoreObj.Save([lSeed]);
        // Install probing UTC+0 zone that blocks inside RestoreExecutionState's unlocked anchor step.
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4d-utc0-probe', TProbingFixedRuleSource.Create(0, Int64(3600) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              if not lZoneProbeArmed then Exit;
              lZoneProbeArmed := False;
              lZoneProbeHit := True;
              lHeadEntered.SetEvent;
              lWorkerWaitRes := lHeadHold.WaitFor(5000);
            end))));
        lZoneProbeArmed := True;
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              try
                lCron.RestoreScheduleState(False,
                  procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
                  begin
                    lEvent := aTarget;
                    aTarget.OnScheduleProc :=
                      procedure(aSender: IMaxCronEvent)
                      begin
                        TInterlocked.Increment(lCalls);
                      end;
                  end);
              except
                on E: Exception do
                  lWorkerError := E.ClassName + ': ' + E.Message;
              end;
            finally
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S4d restore worker did not enter unlocked UTC+0 interval anchor computation');
          // Switch host zone to UTC+2 and tick to bump HostZoneRevision while restore is blocked.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('s4d-utc2', TCronFixedZoneSource.Create(Int64(120) * 60000))));
          lCron.TickAtUtcUs(lUtcUs);
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S4d restore worker finished before hold release');
          // Release restore; it must invalidate the cached UTC+0 anchor and recompute under UTC+2.
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S4d restore worker did not finish after release');
          lWorker.WaitFor;
        finally
          lHeadHold.SetEvent;
          lWorker.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S4d restore worker barrier timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S4d restore worker raised: ' + lWorkerError);
        Assert.IsTrue(lZoneProbeHit, 'Scenario S4d restore UTC+0 anchor probe did not fire');
        Assert.IsNotNull(lEvent, 'Scenario S4d restored interval event should be bound');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S4d expected restored interval stored due');
        Assert.AreEqual(lBaseUtcUs + 5 * 60 * cCronUsPerSecond, lStoredDueUs,
          'Scenario S4d interval restore committed stale UTC+0 14:05 UTC anchor instead of UTC+2 12:05 UTC');
        Inc(lUtcUs, 5 * 60 * cCronUsPerSecond);
        Inc(lMonoUs, 5 * 60 * cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S4d restored interval missed 12:05 UTC due after concurrent host-zone change');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S4d shutdown');
      finally
        lHeadHold.SetEvent;
        lHeadHold.Free;
        lHeadEntered.Free;
        lWorker2Done.Free;
        lStore := nil;
      end;
      lCron.Free;
      lCron := nil;
      lEvent := nil;

      // Scenario S4e: replacement RestoreScheduleState(True) restores row 1 (LOCAL 14:05) under
      // UTC+0 then blocks in row 2's binder while a UTC+2 tick refreshes incumbents. At registry
      // publication, stale row 1 must be restaged under UTC+2 WITHOUT re-running any binder.
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lCalls2 := 0;
      lBinderCalls1 := 0;
      lBinderCalls2 := 0;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lHeadHold := TEvent.Create(nil, True, False, '');
      lHeadEntered := TEvent.Create(nil, True, False, '');
      lWorker2Done := TEvent.Create(nil, True, False, '');
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4e-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lCron.ScheduleStore := lStore;
        // Prime fCronHostZone = UTC+0 in heap mode.
        lCron.TickAtUtcUs(lUtcUs);
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'replace-row-1';
        lSeed.EventPlan := '5 14 * * * * 0 0';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.InvokeMode := imMainThread;
        lSeed.MisfirePolicy := mpSkip;
        lSeed2 := Default(TMaxCronPersistedEvent);
        lSeed2.Name := 'replace-row-2';
        lSeed2.EventPlan := '5 15 * * * * 0 0';
        lSeed2.Dialect := cdMaxCron;
        lSeed2.Enabled := True;
        lSeed2.InvokeMode := imMainThread;
        lSeed2.MisfirePolicy := mpSkip;
        lStoreObj.Save([lSeed, lSeed2]);
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              try
                lCron.RestoreScheduleState(True,
                  procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
                  begin
                    if aRow.Name = 'replace-row-1' then
                    begin
                      TInterlocked.Increment(lBinderCalls1);
                      lEvent := aTarget;
                      aTarget.OnScheduleProc :=
                        procedure(aSender: IMaxCronEvent)
                        begin
                          TInterlocked.Increment(lCalls);
                        end;
                    end else if aRow.Name = 'replace-row-2' then
                    begin
                      TInterlocked.Increment(lBinderCalls2);
                      lEvent2 := aTarget;
                      aTarget.OnScheduleProc :=
                        procedure(aSender: IMaxCronEvent)
                        begin
                          TInterlocked.Increment(lCalls2);
                        end;
                      lHeadEntered.SetEvent;
                      lWorkerWaitRes := lHeadHold.WaitFor(5000);
                    end;
                  end);
              except
                on E: Exception do
                  lWorkerError := E.ClassName + ': ' + E.Message;
              end;
            finally
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S4e replacement restore did not reach row 2 binder');
          // Switch to UTC+2 and tick while replacement restore is paused in row 2's binder.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('s4e-utc2', TCronFixedZoneSource.Create(Int64(120) * 60000))));
          lCron.TickAtUtcUs(lUtcUs);
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S4e replacement restore finished before binder release');
          // Release row 2's binder; publication must restage row 1 under UTC+2 without re-running binders.
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S4e replacement restore did not finish after release');
          lWorker.WaitFor;
        finally
          lHeadHold.SetEvent;
          lWorker.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S4e binder barrier timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S4e restore raised: ' + lWorkerError);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lBinderCalls1, 0, 0),
          'Scenario S4e row 1 binder must run exactly once');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lBinderCalls2, 0, 0),
          'Scenario S4e row 2 binder must run exactly once');
        Assert.IsNotNull(lEvent, 'Scenario S4e row 1 event should be bound');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S4e expected row 1 stored due immediately after replacement restore');
        Assert.AreEqual(lBaseUtcUs + 5 * 60 * cCronUsPerSecond, lStoredDueUs,
          'Scenario S4e replacement restore published stale UTC+0 14:05 deadline instead of 12:05 UTC');
        Assert.AreEqual('s4e-utc2', lStoredZoneName,
          'Scenario S4e replacement restore published stale host zone instead of s4e-utc2');
        Inc(lUtcUs, 5 * 60 * cCronUsPerSecond);
        Inc(lMonoUs, 5 * 60 * cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S4e replaced LOCAL row missed 12:05 UTC due in heap mode');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S4e shutdown');
      finally
        lHeadHold.SetEvent;
        lHeadHold.Free;
        lHeadEntered.Free;
        lWorker2Done.Free;
        lStore := nil;
      end;
      lCron.Free;
      lCron := nil;
      lEvent := nil;
      lEvent2 := nil;

      // Scenario S4f: Tick A resolves UTC+1 and pauses BEFORE entering RefreshCronHostZone while
      // Tick B installs UTC+2. On release, Tick A must reject its stale UTC+1 snapshot via the
      // pre-read revision check instead of assigning UTC+1 a newer revision and overwriting UTC+2.
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lHeadHold := TEvent.Create(nil, True, False, '');
      lHeadEntered := TEvent.Create(nil, True, False, '');
      lWorker2Done := TEvent.Create(nil, True, False, '');
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4f-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('pre-read-rev-race', '5 14 * * * * 0 0',
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end);
        lEvent.InvokeMode := imMainThread;
        lEvent.MisfirePolicy := mpSkip;
        lEvent.Run;
        // Prime fCronHostZone = UTC+0.
        lCron.TickAtUtcUs(lUtcUs);
        // Switch to UTC+1 and arm the post-resolve hook for Tick A only.
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4f-utc1', TCronFixedZoneSource.Create(Int64(60) * 60000))));
        lZoneProbeArmed := True;
        SetMaxCronAfterResolveHostZoneHook(
          procedure(const aTargetCron: TmaxCron)
          begin
            if not lZoneProbeArmed or (aTargetCron <> lCron) then Exit;
            lZoneProbeArmed := False;
            lZoneProbeHit := True;
            lHeadEntered.SetEvent;
            lWorkerWaitRes := lHeadHold.WaitFor(5000);
          end);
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
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S4f Tick A did not pause after resolving UTC+1');
          SetMaxCronAfterResolveHostZoneHook(nil);
          // Tick B installs UTC+2 and refreshes event to 12:05 UTC.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('s4f-utc2', TCronFixedZoneSource.Create(Int64(120) * 60000))));
          lCron.TickAtUtcUs(lUtcUs);
          Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lExpectedHostRev, lHostRefreshPending),
            'Scenario S4f expected UTC+2 scheduler host zone');
          Assert.AreEqual('s4f-utc2', lHostZoneName, 'Scenario S4f expected s4f-utc2 committed');
          Assert.IsFalse(lHostRefreshPending, 'Scenario S4f expected no pending refresh after Tick B');
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S4f Tick A finished before hold release');
          // Release Tick A; it must detect the pre-read revision mismatch, re-read UTC+2, and keep UTC+2.
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S4f Tick A did not finish after release');
          lWorker.WaitFor;
        finally
          SetMaxCronAfterResolveHostZoneHook(nil);
          lHeadHold.SetEvent;
          lWorker.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S4f Tick A barrier timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S4f Tick A raised: ' + lWorkerError);
        Assert.IsTrue(lZoneProbeHit, 'Scenario S4f post-resolve hook did not fire');
        Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lHostZoneRev, lHostRefreshPending),
          'Scenario S4f expected scheduler host zone after Tick A exit');
        Assert.AreEqual('s4f-utc2', lHostZoneName,
          'Scenario S4f stale Tick A overwrote scheduler fCronHostZone with UTC+1');
        Assert.AreEqual(lExpectedHostRev, lHostZoneRev,
          'Scenario S4f stale Tick A incremented revision for obsolete UTC+1 snapshot');
        Assert.IsFalse(lHostRefreshPending, 'Scenario S4f unexpected pending refresh after Tick A');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S4f expected stored due after Tick A exit');
        Assert.AreEqual(lBaseUtcUs + 5 * 60 * cCronUsPerSecond, lStoredDueUs,
          'Scenario S4f stale Tick A overwrote 12:05 UTC due with 13:05 UTC');
        Assert.AreEqual('s4f-utc2', lStoredZoneName,
          'Scenario S4f stale Tick A overwrote event host zone with s4f-utc1');
        Inc(lUtcUs, 5 * 60 * cCronUsPerSecond);
        Inc(lMonoUs, 5 * 60 * cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S4f LOCAL event missed 12:05 UTC due after stale Tick A');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S4f shutdown');
      finally
        SetMaxCronAfterResolveHostZoneHook(nil);
        lHeadHold.SetEvent;
        lHeadHold.Free;
        lHeadEntered.Free;
        lWorker2Done.Free;
      end;
      lCron.Free;
      lCron := nil;
      lEvent := nil;

      // Scenario S4g: interval selection (ProcessIntervalDue) blocks inside its UTC+2 period
      // lookup where 12:05 UTC (14:05 local) exceeds ValidTo (12:10 local -> ciaExpire), while a
      // second tick switches the host zone to UTC+0 (12:05 local <= 12:10 ValidTo). On release,
      // ProcessIntervalDue must detect HostZoneRevision change, re-select under UTC+0, and fire.
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lZoneProbeArmed := False;
      lZoneProbeHit := False;
      lArmZoneOnMonoRead := False;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lHeadHold := TEvent.Create(nil, True, False, '');
      lHeadEntered := TEvent.Create(nil, True, False, '');
      lWorker2Done := TEvent.Create(nil, True, False, '');
      lOrdinaryDone := TEvent.Create(nil, True, False, '');
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4g-utc0-arm', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('interval-expiry-host-race', '@every 300s',
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
            lOrdinaryDone.SetEvent;
          end);
        lEvent.InvokeMode := imThread;
        lEvent.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 10 * 60 * cCronUsPerSecond); // 12:10 local
        lEvent.Run; // Arms 12:05 UTC due under UTC+0.
        // Switch to plain UTC+2 and prime fCronHostZone = s4g-utc2 at 12:00 UTC.
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s4g-utc2', TCronFixedZoneSource.Create(Int64(120) * 60000))));
        lCron.TickAtUtcUs(lUtcUs);
        // Advance to 12:05 UTC; install a fresh uncached UTC+2 probe zone inside SchedulerMonoNowUs
        // (strictly after TickAtUtcUs's UtcUsToWallUs and strictly before DoIntervalTickAt) so the
        // barrier hits deterministically inside ProcessIntervalDue's CronIntervalSelect lookup.
        Inc(lUtcUs, 5 * 60 * cCronUsPerSecond);
        Inc(lMonoUs, 5 * 60 * cCronUsPerSecond);
        lPendingMonoZone := TZoneAsSystemZone.Create(
          CreateCronZone('s4g-utc2-probe', TProbingFixedRuleSource.Create(120, Int64(3600) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              if not lZoneProbeArmed then Exit;
              lZoneProbeArmed := False;
              lZoneProbeHit := True;
              lHeadEntered.SetEvent;
              lWorkerWaitRes := lHeadHold.WaitFor(5000);
            end)));
        lArmZoneOnMonoRead := True;
        SetMaxCronMonotonicClockHook(
          function: Int64
          begin
            if lArmZoneOnMonoRead then
            begin
              lArmZoneOnMonoRead := False;
              if lPendingMonoZone <> nil then
              begin
                SetCronSystemTimeZoneForTests(lPendingMonoZone);
                lPendingMonoZone := nil;
              end;
              lZoneProbeArmed := True;
            end;
            Result := lMonoUs;
          end);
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
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S4g due tick did not enter ProcessIntervalDue UTC+2 period lookup');
          // Switch host zone to UTC+0 and tick while worker owns the popped wake.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('s4g-utc0', TCronFixedZoneSource.Create(0))));
          lCron.TickAtUtcUs(lUtcUs);
          Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
            'Scenario S4g second tick should not have fired while worker owns popped wake');
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S4g worker finished before hold release');
          // Release worker; ProcessIntervalDue must see HostZoneRevision change and re-select under UTC+0.
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S4g worker did not finish after release');
          lWorker.WaitFor;
        finally
          lArmZoneOnMonoRead := False;
          lZoneProbeArmed := False;
          lHeadHold.SetEvent;
          lWorker.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S4g worker barrier timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S4g worker raised: ' + lWorkerError);
        Assert.IsTrue(lZoneProbeHit, 'Scenario S4g UTC+2 selection probe did not fire');
        Assert.AreEqual(TWaitResult.wrSignaled, lOrdinaryDone.WaitFor(5000),
          'Scenario S4g interval callback did not fire after obsolete UTC+2 expiry retry');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S4g expected 1 interval callback under UTC+0');
        Assert.IsTrue(lEvent.Enabled,
          'Scenario S4g interval should remain enabled (not expired by obsolete UTC+2 selection)');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S4g expected next 12:10 UTC interval due');
        Assert.AreEqual(lBaseUtcUs + 10 * 60 * cCronUsPerSecond, lStoredDueUs,
          'Scenario S4g expected next interval due at 12:10 UTC');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S4g shutdown');
      finally
        SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
        lArmZoneOnMonoRead := False;
        lPendingMonoZone := nil;
        lZoneProbeArmed := False;
        lHeadHold.SetEvent;
        // Drain scheduler callbacks BEFORE freeing lOrdinaryDone so an assertion failure
        // cannot let a delayed imThread callback signal a freed TEvent.
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
        lHeadHold.Free;
        lHeadEntered.Free;
        lWorker2Done.Free;
        lOrdinaryDone.Free;
      end;

      // Scenario S5a: a revoked ordinary interval follower queued behind a revoked unstarted
      // detached head must NOT keep the slot blocked under omSkipIfRunning (both live admission
      // and save-time classification).
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lWorkerError := '';
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      lWorker2Done := TEvent.Create(nil, True, False, '');
      lWorker := nil;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5a-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lCron.ScheduleStore := lStore;
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'revoked-follower-skip';
        lSeed.EventPlan := '@every 1s';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.InvokeMode := imMainThread;
        lSeed.OverlapMode := omSerialize;
        lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
        lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
        lStoreObj.Save([lSeed]);
        Assert.AreEqual(1, lCron.RestoreScheduleState(True,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
            aTarget.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              begin
                TInterlocked.Increment(lCalls);
              end;
          end), 'Scenario S5a restore failed');
        // Advance to T+1s and tick on a worker thread WITHOUT pumping the main-thread queue
        // (wait on TEvent rather than TThread.WaitFor, which pumps CheckSynchronize on MainThread):
        // detached occurrence becomes queued serialized head; ordinary T+1s queues behind it.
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
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker.Start;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
          'Scenario S5a worker tick did not finish');
        Assert.AreEqual('', lWorkerError, 'Scenario S5a worker tick raised: ' + lWorkerError);
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5a main-thread queue has not been pumped yet');
        // Call Run at T+1s to revoke BOTH the unstarted detached head and the queued ordinary
        // follower, switch to omSkipIfRunning, and verify live admission of T+2s.
        lEvent.Run;
        lEvent.OverlapMode := omSkipIfRunning;
        // Advance to T+2s and tick BEFORE pumping the main-thread queue: T+2s MUST fire.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5a revoked ordinary interval follower caused omSkipIfRunning to drop T+2s');
        // Now join the worker and pump the main-thread queue so revoked entries drain cleanly.
        lWorker.WaitFor;
        lWaitStart := TThread.GetTickCount64;
        while TThread.GetTickCount64 - lWaitStart < 100 do
          CheckSynchronize(10);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5a revoked detached head or revoked T+1s follower unexpectedly fired on pump');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5a shutdown');
      finally
        if lWorker <> nil then
        begin
          lWorker.WaitFor;
          lWorker.Free;
        end;
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lWorker2Done.Free;
        lEvent := nil;
        lStore := nil;
      end;

      // Scenario S5a-save: save-time classification (CollectDetachedIntervalDueUtcMsLocked)
      // through cCronAfterIntervalSelectForTests after selecting a still-owed expiring T+2s slot
      // behind a revoked detached head + revoked ordinary T+1s follower under omSkipIfRunning.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lHookHits := 0;
      lWorkerError := '';
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      lWorker2Done := TEvent.Create(nil, True, False, '');
      lWorker := nil;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5a-save-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lCron.ScheduleStore := lStore;
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'revoked-follower-save';
        lSeed.EventPlan := '@every 1s';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.ValidTo := CronInstantUsToDateTime(lBaseUtcUs + 2 * cCronUsPerSecond);
        lSeed.MisfirePolicy := mpCatchUpAll;
        lSeed.InvokeMode := imMainThread;
        lSeed.OverlapMode := omSerialize;
        lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
        lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
        lStoreObj.Save([lSeed]);
        Assert.AreEqual(1, lCron.RestoreScheduleState(True,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
            aTarget.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              begin
                TInterlocked.Increment(lCalls);
              end;
          end), 'Scenario S5a-save restore failed');
        // Tick on a worker at T+1s without pumping: detached head + ordinary T+1s follower queued.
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
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker.Start;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
          'Scenario S5a-save worker tick did not finish');
        Assert.AreEqual('', lWorkerError, 'Scenario S5a-save worker tick raised: ' + lWorkerError);
        // Revoke both old tickets with Run at T+1s, switch to omSkipIfRunning, then tick at T+3s
        // (past ValidTo = T+2s) so ProcessIntervalDue selects owed T+2s with ciaExpire and
        // disables the event before cCronAfterIntervalSelectForTests saves the detached journal.
        lEvent.Run;
        lEvent.OverlapMode := omSkipIfRunning;
        SetMaxCronAdmissionHook(
          procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
          begin
            if (aTarget = lEvent) and (aPoint = cCronAfterIntervalSelectForTests) and
              (TInterlocked.Increment(lHookHits) = 1) then
              lCron.SaveScheduleState;
          end);
        try
          Inc(lUtcUs, 2 * cCronUsPerSecond);
          Inc(lMonoUs, 2 * cCronUsPerSecond);
          lCron.TickAtUtcUs(lUtcUs);
        finally
          SetMaxCronAdmissionHook(nil);
        end;
        Assert.AreEqual(1, TInterlocked.CompareExchange(lHookHits, 0, 0),
          'Scenario S5a-save cCronAfterIntervalSelectForTests hook did not fire');
        Assert.AreEqual(1, Integer(Length(lStoreObj.Saved)), 'Scenario S5a-save row count');
        Assert.AreEqual(1, Integer(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs)),
          'Scenario S5a-save revoked ordinary follower caused save-time classification to drop owed T+2s');
        Assert.AreEqual((lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs,
          lStoreObj.Saved[0].DetachedIntervalDueUtcMs[0],
          'Scenario S5a-save expected exact owed T+2s timestamp in detached journal');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5a-save live T+2s callback should also fire');
        lWorker.WaitFor;
        lWaitStart := TThread.GetTickCount64;
        while TThread.GetTickCount64 - lWaitStart < 100 do
          CheckSynchronize(10);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5a-save revoked tickets should not fire on pump');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5a-save shutdown');
      finally
        SetMaxCronAdmissionHook(nil);
        if lWorker <> nil then
        begin
          lWorker.WaitFor;
          lWorker.Free;
        end;
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lWorker2Done.Free;
        lEvent := nil;
        lStore := nil;
      end;

      // Scenario S5b: concurrent ticks observing the SAME host-zone snapshot must share a single
      // refresh owner without livelocking, wake waiters via signal (not timeout) on both success
      // and owner failure, and clear ownership even if releasing a superseded target throws.
      lUtcUs := lBaseUtcUs; // 2036-06-01 12:00:00 UTC
      lMonoUs := 10000000;
      lCalls := 0;
      lProbeEntries := 0;
      lWaitSignaledCount := 0;
      lWaitTimedOutCount := 0;
      lReleaseThrowArmed := 0;
      lOwnerThreadId := Default(TThreadID);
      lTickBThreadId := Default(TThreadID);
      lZoneProbeArmed := False;
      lWorkerError := '';
      lWorkerError2 := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lHeadHold := TEvent.Create(nil, True, False, '');
      lHeadEntered := TEvent.Create(nil, True, False, '');
      lWaiterEntered := TEvent.Create(nil, True, False, '');
      lWorker2Done := TEvent.Create(nil, True, False, '');
      lOrdinaryDone := TEvent.Create(nil, True, False, '');
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5b-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('same-zone-owner', '5 14 20 6 * * 0 0',
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end);
        lEvent.InvokeMode := imMainThread;
        lEvent.MisfirePolicy := mpSkip;
        lEvent.Run;
        // Prime under UTC+0.
        lCron.TickAtUtcUs(lUtcUs);
        // Switch ONCE to UTC+1 (threshold June 15 so only RefreshHostZone triggers probe).
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5b-utc1', TProbingFixedRuleSource.Create(
            60,
            Int64(86400) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              if not lZoneProbeArmed then Exit;
              if aUtcMs < (lBaseUtcUs div cCronUsPerMs) + Int64(14) * 86400 * cCronMsPerSecond then Exit;
              if TInterlocked.CompareExchange(lProbeEntries, 1, 0) = 0 then
              begin
                lOwnerThreadId := TThread.CurrentThread.ThreadID;
                lHeadEntered.SetEvent;
                lWorkerWaitRes := lHeadHold.WaitFor(5000);
              end else if TThread.CurrentThread.ThreadID <> lOwnerThreadId then
                TInterlocked.Increment(lProbeEntries);
            end))));
        SetMaxCronRefreshWaitHook(
          procedure(const aTargetCron: TmaxCron; const aPhase: Integer)
          begin
            if aTargetCron <> lCron then Exit;
            case aPhase of
              cCronRefreshWaitEnterForTests: lWaiterEntered.SetEvent;
              cCronRefreshWaitSignaledForTests: TInterlocked.Increment(lWaitSignaledCount);
              cCronRefreshWaitTimedOutForTests: TInterlocked.Increment(lWaitTimedOutCount);
            end;
          end);
        lZoneProbeArmed := True;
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
              lOrdinaryDone.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker2 := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              try
                lCron.TickAtUtcUs(lUtcUs);
              except
                on E: Exception do
                  lWorkerError2 := E.ClassName + ': ' + E.Message;
              end;
            finally
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker2.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S5b tick A did not enter UTC+1 RefreshHostZone');
          Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lExpectedHostRev, lHostRefreshPending),
            'Scenario S5b expected primed host zone while tick A owns UTC+1 refresh');
          Assert.IsTrue(lHostRefreshPending, 'Scenario S5b expected refresh pending while tick A owns it');
          // Launch tick B against the exact same UTC+1 rules and wait for deterministic wait-branch handshake.
          lWorker2.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lWaiterEntered.WaitFor(5000),
            'Scenario S5b tick B did not enter RefreshCronHostZone wait branch');
          Assert.AreEqual(1, TInterlocked.CompareExchange(lProbeEntries, 0, 0),
            'Scenario S5b tick B started a competing RefreshHostZone for the same UTC+1 snapshot');
          Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lHostZoneRev, lHostRefreshPending),
            'Scenario S5b expected host zone info while tick B waits');
          Assert.AreEqual(lExpectedHostRev, lHostZoneRev,
            'Scenario S5b tick B bumped HostZoneRevision while tick A already owned UTC+1 refresh');
          Assert.AreEqual(TWaitResult.wrTimeout, lOrdinaryDone.WaitFor(0),
            'Scenario S5b tick A exited before hold release');
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S5b tick B exited before owner finished');
          // Release tick A; tick B must wake via SetEvent signal (not 50ms timeout).
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lOrdinaryDone.WaitFor(5000),
            'Scenario S5b tick A did not finish after release');
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S5b tick B did not finish after tick A committed');
          lWorker.WaitFor;
          lWorker2.WaitFor;
        finally
          SetMaxCronRefreshWaitHook(nil);
          lZoneProbeArmed := False;
          lHeadHold.SetEvent;
          // Shut down scheduler before freeing workers if either is still stuck on failure.
          if (lOrdinaryDone.WaitFor(0) <> TWaitResult.wrSignaled) or
            (lWorker2Done.WaitFor(0) <> TWaitResult.wrSignaled) then
            lCron.Shutdown(5000, spCancel);
          lWorker.Free;
          lWorker2.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes, 'Scenario S5b tick A barrier timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S5b tick A raised: ' + lWorkerError);
        Assert.AreEqual('', lWorkerError2, 'Scenario S5b tick B raised: ' + lWorkerError2);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lProbeEntries, 0, 0),
          'Scenario S5b tick B unexpectedly entered a competing RefreshHostZone pass');
        Assert.IsTrue(TInterlocked.CompareExchange(lWaitSignaledCount, 0, 0) >= 1,
          'Scenario S5b tick B should have woken from owner SetEvent signal');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lWaitTimedOutCount, 0, 0),
          'Scenario S5b tick B woke by timeout instead of owner signal');
        Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lHostZoneRev, lHostRefreshPending),
          'Scenario S5b expected committed UTC+1 host zone');
        Assert.AreEqual('s5b-utc1', lHostZoneName, 'Scenario S5b expected s5b-utc1 committed');
        Assert.AreEqual(lExpectedHostRev, lHostZoneRev, 'Scenario S5b revision should stay at owner rev');
        Assert.IsFalse(lHostRefreshPending, 'Scenario S5b refresh should no longer be pending');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S5b expected stored UTC+1 due');
        Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond +
          Int64(60) * 60 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
          lStoredDueUs, 'Scenario S5b expected June 20 13:05 UTC due');
        Assert.AreEqual('s5b-utc1', lStoredZoneName, 'Scenario S5b expected s5b-utc1 event host zone');

        // Part 2 of S5b: if the active owner fails mid-refresh, waiting tick B must wake via
        // SetEvent signal (NOT 50ms timeout), take ownership, retry UTC+2, and commit June 20 12:05 UTC.
        lProbeEntries := 0;
        lWaitSignaledCount := 0;
        lWaitTimedOutCount := 0;
        lWorkerError := '';
        lWorkerError2 := '';
        lWorkerWaitRes := TWaitResult.wrError;
        lHeadHold.ResetEvent;
        lHeadEntered.ResetEvent;
        lWaiterEntered.ResetEvent;
        lOrdinaryDone.ResetEvent;
        lWorker2Done.ResetEvent;
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5b-utc2', TProbingFixedRuleSource.Create(
            120,
            Int64(86400) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              if not lZoneProbeArmed then Exit;
              if aUtcMs < (lBaseUtcUs div cCronUsPerMs) + Int64(14) * 86400 * cCronMsPerSecond then Exit;
              if TInterlocked.Increment(lProbeEntries) = 1 then
              begin
                lHeadEntered.SetEvent;
                lWorkerWaitRes := lHeadHold.WaitFor(5000);
                raise EAdmissionFailure.Create('s5b owner boom');
              end;
            end))));
        SetMaxCronRefreshWaitHook(
          procedure(const aTargetCron: TmaxCron; const aPhase: Integer)
          begin
            if aTargetCron <> lCron then Exit;
            case aPhase of
              cCronRefreshWaitEnterForTests: lWaiterEntered.SetEvent;
              cCronRefreshWaitSignaledForTests: TInterlocked.Increment(lWaitSignaledCount);
              cCronRefreshWaitTimedOutForTests: TInterlocked.Increment(lWaitTimedOutCount);
            end;
          end);
        lZoneProbeArmed := True;
        lWorker := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              try
                lCron.TickAtUtcUs(lUtcUs);
              except
                on E: Exception do
                  lWorkerError := E.Message;
              end;
            finally
              lOrdinaryDone.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker2 := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              try
                lCron.TickAtUtcUs(lUtcUs);
              except
                on E: Exception do
                  lWorkerError2 := E.ClassName + ': ' + E.Message;
              end;
            finally
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker2.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S5b part 2 owner did not enter UTC+2 RefreshHostZone');
          lWorker2.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lWaiterEntered.WaitFor(5000),
            'Scenario S5b part 2 waiter did not enter RefreshCronHostZone wait branch');
          Assert.AreEqual(TWaitResult.wrTimeout, lWorker2Done.WaitFor(0),
            'Scenario S5b part 2 waiter exited before owner failed');
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lOrdinaryDone.WaitFor(5000),
            'Scenario S5b part 2 failing owner did not exit');
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S5b part 2 waiter did not take over and complete after owner failure');
          lWorker.WaitFor;
          lWorker2.WaitFor;
        finally
          SetMaxCronRefreshWaitHook(nil);
          lZoneProbeArmed := False;
          lHeadHold.SetEvent;
          if (lOrdinaryDone.WaitFor(0) <> TWaitResult.wrSignaled) or
            (lWorker2Done.WaitFor(0) <> TWaitResult.wrSignaled) then
            lCron.Shutdown(5000, spCancel);
          lWorker.Free;
          lWorker2.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes, 'Scenario S5b part 2 barrier timed out');
        Assert.AreEqual('s5b owner boom', lWorkerError, 'Scenario S5b part 2 expected owner failure');
        Assert.AreEqual('', lWorkerError2, 'Scenario S5b part 2 waiter retry raised: ' + lWorkerError2);
        Assert.IsTrue(TInterlocked.CompareExchange(lWaitSignaledCount, 0, 0) >= 1,
          'Scenario S5b part 2 waiter should have woken from failure-path SetEvent signal');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lWaitTimedOutCount, 0, 0),
          'Scenario S5b part 2 waiter woke by timeout instead of failure-path signal');
        Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lHostZoneRev, lHostRefreshPending),
          'Scenario S5b part 2 expected committed UTC+2 host zone');
        Assert.AreEqual('s5b-utc2', lHostZoneName, 'Scenario S5b part 2 expected s5b-utc2 committed');
        Assert.IsFalse(lHostRefreshPending, 'Scenario S5b part 2 refresh should be complete');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S5b part 2 expected stored UTC+2 due');
        Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
          lStoredDueUs, 'Scenario S5b part 2 expected June 20 12:05 UTC due');
        Assert.AreEqual('s5b-utc2', lStoredZoneName, 'Scenario S5b part 2 expected s5b-utc2 event host zone');

        // Part 3 of S5b: if releasing Tick A's retired target throws on superseding Tick B,
        // Tick B's outer ownership cleanup guard must clear ownership and wake waiters so a third
        // tick against Zone B completes cleanly instead of stranding against an exited owner.
        lProbeEntries := 0;
        lReleaseThrowArmed := 0;
        lTickBThreadId := Default(TThreadID);
        lWorkerError := '';
        lWorkerError2 := '';
        lWorkerWaitRes := TWaitResult.wrError;
        lHeadHold.ResetEvent;
        lHeadEntered.ResetEvent;
        lWaiterEntered.ResetEvent;
        lOrdinaryDone.ResetEvent;
        lWorker2Done.ResetEvent;
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          TThrowingReleaseZoneRules.Create(
            CreateCronZone('s5b-zone-a', TProbingFixedRuleSource.Create(
              60,
              Int64(86400) * cCronMsPerSecond,
              procedure(aUtcMs: Int64)
              begin
                if not lZoneProbeArmed then Exit;
                if aUtcMs < (lBaseUtcUs div cCronUsPerMs) + Int64(14) * 86400 * cCronMsPerSecond then Exit;
                if TInterlocked.CompareExchange(lProbeEntries, 1, 0) = 0 then
                begin
                  lHeadEntered.SetEvent;
                  lWorkerWaitRes := lHeadHold.WaitFor(5000);
                end;
              end)),
            function: Boolean
            begin
              Result := (TThread.CurrentThread.ThreadID = lTickBThreadId) and
                (TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 1) = 1);
            end)));
        lZoneProbeArmed := True;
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
              lOrdinaryDone.SetEvent;
            end;
          end);
        lWorker.FreeOnTerminate := False;
        lWorker2 := TThread.CreateAnonymousThread(
          procedure
          begin
            lTickBThreadId := TThread.CurrentThread.ThreadID;
            TInterlocked.Exchange(lReleaseThrowArmed, 1);
            try
              try
                lCron.TickAtUtcUs(lUtcUs);
              except
                on E: Exception do
                  lWorkerError2 := E.Message;
              end;
            finally
              lWorker2Done.SetEvent;
            end;
          end);
        lWorker2.FreeOnTerminate := False;
        try
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lHeadEntered.WaitFor(5000),
            'Scenario S5b part 3 Tick A did not enter Zone A RefreshHostZone');
          // Switch to Zone B and supersede Tick A with Tick B, whose deferred release of Zone A throws.
          SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
            CreateCronZone('s5b-zone-b', TCronFixedZoneSource.Create(Int64(180) * 60000))));
          lWorker2.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S5b part 3 Tick B did not exit on throwing Zone A release');
          lWorker2.WaitFor;
          Assert.AreEqual('retired target release boom', lWorkerError2,
            'Scenario S5b part 3 expected Zone A deferred _Release exception on Tick B');
          // Run Tick C on a third thread against Zone B: must NOT strand on Tick B's exited ownership.
          lWorkerError2 := '';
          lWorker2Done.ResetEvent;
          lWorker2.Free;
          lWorker2 := TThread.CreateAnonymousThread(
            procedure
            begin
              try
                try
                  lCron.TickAtUtcUs(lUtcUs);
                except
                  on E: Exception do
                    lWorkerError2 := E.ClassName + ': ' + E.Message;
                end;
              finally
                lWorker2Done.SetEvent;
              end;
            end);
          lWorker2.FreeOnTerminate := False;
          lWorker2.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S5b part 3 Tick C stranded on exited Tick B ownership');
          lWorker2.WaitFor;
          lHeadHold.SetEvent;
          Assert.AreEqual(TWaitResult.wrSignaled, lOrdinaryDone.WaitFor(5000),
            'Scenario S5b part 3 Tick A did not exit after release');
          lWorker.WaitFor;
        finally
          TInterlocked.Exchange(lReleaseThrowArmed, 0);
          lZoneProbeArmed := False;
          lHeadHold.SetEvent;
          if (lOrdinaryDone.WaitFor(0) <> TWaitResult.wrSignaled) or
            (lWorker2Done.WaitFor(0) <> TWaitResult.wrSignaled) then
            lCron.Shutdown(5000, spCancel);
          lWorker.Free;
          lWorker2.Free;
        end;
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes, 'Scenario S5b part 3 barrier timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S5b part 3 Tick A raised: ' + lWorkerError);
        Assert.AreEqual('', lWorkerError2, 'Scenario S5b part 3 Tick C raised: ' + lWorkerError2);
        Assert.IsTrue(GetMaxCronHostZoneInfoForTests(lCron, lHostZoneName, lHostZoneRev, lHostRefreshPending),
          'Scenario S5b part 3 expected committed Zone B host zone');
        Assert.AreEqual('s5b-zone-b', lHostZoneName, 'Scenario S5b part 3 expected s5b-zone-b committed');
        Assert.IsFalse(lHostRefreshPending, 'Scenario S5b part 3 refresh should be complete');
        Assert.IsTrue(TryGetMaxCronStoredDueUtcUsForTests(lEvent, lStoredDueUs, lStoredZoneName),
          'Scenario S5b part 3 expected stored Zone B due');
        Assert.AreEqual(lBaseUtcUs + Int64(19) * 86400 * cCronUsPerSecond -
          Int64(60) * 60 * cCronUsPerSecond + 5 * 60 * cCronUsPerSecond,
          lStoredDueUs, 'Scenario S5b part 3 expected June 20 11:05 UTC due under UTC+3');
        Assert.AreEqual('s5b-zone-b', lStoredZoneName, 'Scenario S5b part 3 expected s5b-zone-b event zone');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5b shutdown');
      finally
        SetMaxCronRefreshWaitHook(nil);
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        lZoneProbeArmed := False;
        lHeadHold.SetEvent;
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
        lHeadHold.Free;
        lHeadEntered.Free;
        lWaiterEntered.Free;
        lWorker2Done.Free;
        lOrdinaryDone.Free;
      end;

      // Scenario S5c: GetUpcomingRuns must account for owed detached interval occurrences via
      // EffectiveDueCountLocked for BOTH the early capacity check (zero zone probes on limit 1)
      // and remaining budget (1 run on limit 2).
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lProbeEntries := 0;
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5c-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lCron.ScheduleStore := lStore;
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'preview-limit-1-detached';
        lSeed.EventPlan := '@every 10s limit 1';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.NumOfExecutionsPerformed := 0;
        lSeed.InvokeMode := imMainThread;
        lSeed.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
        lSeed.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
        lSeed2 := Default(TMaxCronPersistedEvent);
        lSeed2.Name := 'preview-limit-2-detached';
        lSeed2.EventPlan := '@every 10s limit 2';
        lSeed2.Dialect := cdMaxCron;
        lSeed2.Enabled := True;
        lSeed2.NumOfExecutionsPerformed := 0;
        lSeed2.InvokeMode := imMainThread;
        lSeed2.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
        lSeed2.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 500 * cCronUsPerMs) div cCronUsPerMs];
        lStoreObj.Save([lSeed, lSeed2]);
        Assert.AreEqual(2, lCron.RestoreScheduleState(True,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            if aRow.Name = 'preview-limit-1-detached' then
              lEvent := aTarget
            else if aRow.Name = 'preview-limit-2-detached' then
              lEvent2 := aTarget;
          end), 'Scenario S5c restore failed');
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5c-probe', TProbingFixedRuleSource.Create(0, Int64(3600) * cCronMsPerSecond,
            procedure(aUtcMs: Int64)
            begin
              TInterlocked.Increment(lProbeEntries);
            end))));
        lPreview := lEvent.GetUpcomingRuns(1);
        Assert.AreEqual(0, Integer(Length(lPreview)),
          'Scenario S5c limit-1 event with 1 owed detached run must report 0 ordinary upcoming runs');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lProbeEntries, 0, 0),
          'Scenario S5c limit-1 preview should exit at the early capacity check without zone lookups');
        lPreview := lEvent2.GetUpcomingRuns(5);
        Assert.AreEqual(1, Integer(Length(lPreview)),
          'Scenario S5c limit-2 event with 1 owed detached run must report exactly 1 ordinary upcoming run');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5c shutdown');
      finally
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
        lEvent2 := nil;
        lStore := nil;
      end;

      // Scenario S5d: failure creating fCronHostZoneRefreshDone in TmaxCron.Create must
      // propagate the original exception cleanly and free all previously initialized resources.
      lManualOk := False;
      SetMaxCronFailRefreshEventCreateForTests(True);
      try
        try
          lCron := TmaxCron.Create(ctPortable);
        except
          on E: Exception do
            lManualOk := Pos('Injected refresh event allocation failure', E.Message) > 0;
        end;
      finally
        SetMaxCronFailRefreshEventCreateForTests(False);
      end;
      Assert.IsTrue(lManualOk, 'Scenario S5d expected injected refresh event allocation exception');
      Assert.IsNull(lCron, 'Scenario S5d failed constructor must not leave instance assigned');

      // Scenario S5e: a throwing zone _Release during checkTimer's post-selection cleanup
      // (after fCronSelectedSeq := lTicket.SettleSeq) must settle the ticket and clear
      // fCronSelectedSeq so the following tick delivers callbacks instead of wedging at 0.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lReleaseThrowArmed := 0;
      lEvent := nil;
      lCron := nil;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          TThrowingReleaseZoneRules.Create(
            CreateCronZone('s5e-utc0', TCronFixedZoneSource.Create(0)),
            function: Boolean
            begin
              Result := (lEvent <> nil) and (TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 0) = 1) and
                (lEvent.LastExecution > 0) and
                (TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 1) = 1);
            end)));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('cron-release-throw-selected', '* * * * * * * 0',
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end);
        lEvent.InvokeMode := imMainThread;
        lEvent.MisfirePolicy := mpSkip;
        lEvent.Run;
        // Prime heap at T+0s before T+1s is due.
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(Double(0), Double(lEvent.LastExecution),
          'Scenario S5e expected LastExecution = 0 before first due tick');
        // Advance to T+1s and arm the one-shot zone _Release throw right after fLastExecutionTime
        // and fCronSelectedSeq are set during checkTimer commit.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        TInterlocked.Exchange(lReleaseThrowArmed, 1);
        lManualOk := False;
        try
          lCron.TickAtUtcUs(lUtcUs);
        except
          on E: EAdmissionFailure do
            lManualOk := E.Message = 'retired target release boom';
        end;
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        Assert.IsTrue(lManualOk, 'Scenario S5e expected throwing zone release during checkTimer commit');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5e throwing zone release should abort before T+1s callback runs');
        // Next tick at T+2s must NOT wedge on a stale fCronSelectedSeq; it must deliver 1 callback.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5e throwing zone release left fCronSelectedSeq stuck and blocked T+2s callback');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5e shutdown');
      finally
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
      end;

      // Scenario S5f: a throwing zone _Release during Resume's post-commit deferred cleanup
      // must still leave the heap marked dirty so subsequent due ticks fire (instead of
      // delivering 0 callbacks while reporting Enabled=True and Paused=False); and a
      // throwing zone _Release during unlocked staging must always re-acquire fLock cleanly.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lReleaseThrowArmed := 0;
      lEvent := nil;
      lCron := nil;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          TThrowingReleaseZoneRules.Create(
            CreateCronZone('s5f-utc0', TCronFixedZoneSource.Create(0)),
            function: Boolean
            var
              lMode: Integer;
            begin
              Result := False;
              if lEvent = nil then Exit;
              lMode := TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 0);
              if (lMode = 1) and (not lEvent.Paused) then
                Result := TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 1) = 1
              else if (lMode = 2) and lEvent.Paused then
                Result := TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 2) = 2;
            end)));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('resume-release-throw-heap', '* * * * * * * 0',
          procedure(aSender: IMaxCronEvent)
          begin
            TInterlocked.Increment(lCalls);
          end);
        lEvent.InvokeMode := imMainThread;
        lEvent.MisfirePolicy := mpSkip;
        lEvent.Run;
        // Prime heap at T+0s, pause, then tick at T+1s so heap drops the paused event.
        lCron.TickAtUtcUs(lUtcUs);
        Assert.IsTrue(lEvent.Pause, 'Scenario S5f pause');
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.IsTrue(lEvent.Enabled and lEvent.Paused, 'Scenario S5f expected enabled+paused');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0), 'Scenario S5f paused tick calls');
        // Part 1: trigger throwing _Release in Resume's post-commit deferred cleanup (after fPaused := False).
        TInterlocked.Exchange(lReleaseThrowArmed, 1);
        lManualOk := False;
        try
          lEvent.Resume;
        except
          on E: EAdmissionFailure do
            lManualOk := E.Message = 'retired target release boom';
        end;
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        Assert.IsTrue(lManualOk, 'Scenario S5f Part 1 expected throwing zone release during Resume');
        Assert.IsTrue(lEvent.Enabled and (not lEvent.Paused),
          'Scenario S5f Part 1 expected enabled and unpaused after Resume commit');
        // Three subsequent due ticks must deliver all 3 callbacks in heap mode.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(3, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5f Part 1 missed due callbacks after Resume release exception in heap mode');
        // Part 2: trigger throwing _Release during unlocked StageCronSearchLocked before commit;
        // fLock must be re-acquired cleanly on unwind and a subsequent Resume must succeed.
        Assert.IsTrue(lEvent.Pause, 'Scenario S5f Part 2 pause');
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        TInterlocked.Exchange(lReleaseThrowArmed, 2);
        lManualOk := False;
        try
          lEvent.Resume;
        except
          on E: EAdmissionFailure do
            lManualOk := E.Message = 'retired target release boom';
        end;
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        Assert.IsTrue(lManualOk, 'Scenario S5f Part 2 expected throwing zone release during staging');
        // Second-thread lock probe: verifies fLock was NOT left held by the failing main-thread Resume.
        lZoneSawLockFree := False;
        lWorker2Done := TEvent.Create(nil, True, False, '');
        lWorker := nil;
        try
          lWorker := TThread.CreateAnonymousThread(
            procedure
            begin
              try
                lZoneSawLockFree := MaxCronEventLockAvailableForTests(lEvent);
              finally
                lWorker2Done.SetEvent;
              end;
            end);
          lWorker.FreeOnTerminate := False;
          lWorker.Start;
          Assert.AreEqual(TWaitResult.wrSignaled, lWorker2Done.WaitFor(5000),
            'Scenario S5f Part 2 second-thread lock probe timed out');
          lWorker.WaitFor;
          Assert.IsTrue(lZoneSawLockFree,
            'Scenario S5f Part 2 failing Resume left fLock held');
        finally
          lWorker.Free;
          lWorker2Done.Free;
        end;
        Assert.IsTrue(lEvent.Enabled and lEvent.Paused,
          'Scenario S5f Part 2 expected event to remain paused after pre-commit staging failure');
        Assert.IsTrue(lEvent.Resume, 'Scenario S5f Part 2 retry Resume after staging failure');
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(4, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5f Part 2 expected callback after retry Resume');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5f shutdown');
      finally
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
      end;

      // Scenario S5g:
      // Part 1: SetEventPlan, SetDialect, and SetExceptPlan must free the displaced TCronSchedulePlan
      // even when releasing a displaced zone reference throws, preserving the original release exception.
      // Part 2: Concurrent heap rebuild interleaved with continuation rescheduling must keep heap
      // reinsertion idempotent so a subsequent overdue tick respects the per-tick catch-up limit.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lReleaseThrowArmed := 0;
      lEvent := nil;
      lCron := nil;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          TThrowingReleaseZoneRules.Create(
            CreateCronZone('s5g-utc0', TCronFixedZoneSource.Create(0)),
            function: Boolean
            var
              lMode: Integer;
            begin
              Result := False;
              if lEvent = nil then Exit;
              lMode := TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 0);
              if (lMode = 1) and (lEvent.EventPlan = '* * * * *') then
                Result := TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 1) = 1
              else if (lMode = 2) and (lEvent.Dialect = cdStandard) then
                Result := TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 2) = 2
              else if (lMode = 3) and (lEvent.ExceptPlan = '0 0 1 1 *') then
                Result := TInterlocked.CompareExchange(lReleaseThrowArmed, 0, 3) = 3;
            end)));
        lCron := TmaxCron.Create(ctPortable);
        lEvent := lCron.Add('plan-swap-release-throw', '* * * * * * * 0',
          procedure(aSender: IMaxCronEvent)
          begin
          end);
        lEvent.InvokeMode := imMainThread;
        lEvent.Run;
        // 1) SetEventPlan throwing displaced zone release after SwapCronSchedulerLocked.
        TInterlocked.Exchange(lReleaseThrowArmed, 1);
        lManualOk := False;
        try
          lEvent.EventPlan := '* * * * *';
        except
          on E: EAdmissionFailure do
            lManualOk := E.Message = 'retired target release boom';
        end;
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        Assert.IsTrue(lManualOk, 'Scenario S5g Part 1 expected throwing zone release in SetEventPlan');
        Assert.AreEqual('* * * * *', lEvent.EventPlan, 'Scenario S5g Part 1 EventPlan commit');
        // 2) SetDialect throwing displaced zone release after SwapCronSchedulerLocked.
        TInterlocked.Exchange(lReleaseThrowArmed, 2);
        lManualOk := False;
        try
          lEvent.Dialect := cdStandard;
        except
          on E: EAdmissionFailure do
            lManualOk := E.Message = 'retired target release boom';
        end;
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        Assert.IsTrue(lManualOk, 'Scenario S5g Part 1 expected throwing zone release in SetDialect');
        Assert.AreEqual(cdStandard, lEvent.Dialect, 'Scenario S5g Part 1 Dialect commit');
        // 3) SetExceptPlan throwing displaced zone release after SwapCronSchedulerLocked.
        TInterlocked.Exchange(lReleaseThrowArmed, 3);
        lManualOk := False;
        try
          lEvent.ExceptPlan := '0 0 1 1 *';
        except
          on E: EAdmissionFailure do
            lManualOk := E.Message = 'retired target release boom';
        end;
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        Assert.IsTrue(lManualOk, 'Scenario S5g Part 1 expected throwing zone release in SetExceptPlan');
        Assert.AreEqual('0 0 1 1 *', lEvent.ExceptPlan, 'Scenario S5g Part 1 ExceptPlan commit');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5g Part 1 shutdown');
      finally
        TInterlocked.Exchange(lReleaseThrowArmed, 0);
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
      end;

      // Scenario S5g Part 2: interleave a concurrent heap rebuild with continuation rescheduling.
      // Capture wait result and rebuild counts inside the interleaving callback and assert them
      // outside Tick A so InvokeAttempts cannot swallow any assertion failure.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lFollowerCalls := 0;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lVisitedBefore := 0;
      lRebuildsBefore := 0;
      lVisited := 0;
      lRebuilds := 0;
      lEvent := nil;
      lEvent2 := nil;
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      lCron := nil;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5g-p2-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lCron.ScheduleStore := lStore;
        lCron.DefaultMisfirePolicy := mpCatchUpAll;
        lCron.DefaultMisfireCatchUpLimit := 1;
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'cont-heap-dedup';
        lSeed.EventPlan := '* * * * * * * 0';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.MisfirePolicy := mpCatchUpAll;
        lSeed.InvokeMode := imMainThread;
        lSeed.NextSchedule := CronInstantUsToDateTime(lBaseUtcUs + cCronUsPerSecond);
        lSeed.NextScheduleNeedsResolve := True;
        lStoreObj.Save([lSeed]);
        Assert.AreEqual(1, lCron.RestoreScheduleState(True,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
            aTarget.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              begin
                TInterlocked.Increment(lCalls);
              end;
          end), 'Scenario S5g Part 2 restore failed');
        // Event 2 has higher ID and is due at the same T+1s instant; its callback runs inside
        // Tick A's DoTickAtHeap batch AFTER Event 1 resolves its continuation (marking heap dirty
        // with future due T+2s) and BEFORE Tick A reinserts Event 1 into the heap.
        lEvent2 := lCron.Add('cont-rebuild-interleaver', '* * * * * * * 0',
          procedure(aSender: IMaxCronEvent)
          var
            lTickB: TThread;
            lTickBDone: TEvent;
          begin
            if TInterlocked.Increment(lFollowerCalls) <> 1 then Exit;
            lCron.GetTickMetricsForTests(lVisitedBefore, lRebuildsBefore);
            lTickBDone := TEvent.Create(nil, True, False, '');
            lTickB := nil;
            try
              lTickB := TThread.CreateAnonymousThread(
                procedure
                begin
                  try
                    try
                      // Tick B observes fHeapDirty=1 set by Event 1's ResolvePendingCronContinuation
                      // and runs RebuildHeapLocked, already inserting (T+2s, Event 1) into the heap.
                      lCron.TickAtUtcUs(lBaseUtcUs + cCronUsPerSecond);
                    except
                      on E: Exception do
                        lWorkerError := E.ClassName + ': ' + E.Message;
                    end;
                  finally
                    lTickBDone.SetEvent;
                  end;
                end);
              lTickB.FreeOnTerminate := False;
              lTickB.Start;
              lWorkerWaitRes := lTickBDone.WaitFor(5000);
              lTickB.WaitFor;
              lCron.GetTickMetricsForTests(lVisited, lRebuilds);
            finally
              lTickB.Free;
              lTickBDone.Free;
            end;
          end);
        lEvent2.InvokeMode := imMainThread;
        lEvent2.MisfirePolicy := mpSkip;
        lEvent2.Run;
        // Prime heap at T+0s with both Event 1 (T+1s continuation) and Event 2 (T+1s due).
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0), 'Scenario S5g Part 2 prime calls');
        // Tick A at T+1s: pops both events, resolves Event 1's continuation to T+2s, interleaves
        // Tick B's RebuildHeapLocked inside Event 2's callback, then reinserts Event 1 idempotently.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S5g Part 2 concurrent Tick B timed out');
        Assert.AreEqual('', lWorkerError, 'Scenario S5g Part 2 Tick B error: ' + lWorkerError);
        Assert.AreEqual(lRebuildsBefore + 1, lRebuilds,
          'Scenario S5g Part 2 expected Tick B to execute RebuildHeapLocked during Tick A');
        Assert.IsTrue(lVisited >= lVisitedBefore, 'Scenario S5g Part 2 visited monotonic');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lFollowerCalls, 0, 0),
          'Scenario S5g Part 2 expected Event 2 interleaver to run once');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5g Part 2 continuation resolve at T+1s should not dispatch yet');
        // Advance to overdue T+5s (3 seconds past T+2s); with catch-up limit 1, Event 1 must fire
        // exactly ONCE (a duplicate heap entry would invoke checkTimer twice and fire 2 callbacks).
        lUtcUs := lBaseUtcUs + 5 * cCronUsPerSecond;
        Inc(lMonoUs, 4 * cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5g Part 2 duplicate heap entry caused overdue tick to exceed catch-up limit 1');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5g Part 2 shutdown');
      finally
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
        lEvent2 := nil;
        lStore := nil;
      end;

      // Scenario S5g Part 3: inject a mid-rebuild failure during Tick B's RebuildHeapLocked;
      // Tick A must finish its reschedule phase without an out-of-range index error, and the
      // following overdue tick must recover cleanly and respect catch-up limit 1.
      lUtcUs := lBaseUtcUs;
      lMonoUs := 10000000;
      lCalls := 0;
      lFollowerCalls := 0;
      lWorkerError := '';
      lWorkerWaitRes := TWaitResult.wrError;
      lVisitedBefore := 0;
      lRebuildsBefore := 0;
      lVisited := 0;
      lRebuilds := 0;
      lEvent := nil;
      lEvent2 := nil;
      lStoreObj := TDispatchMemoryStore.Create;
      lStore := lStoreObj;
      lCron := nil;
      try
        SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
          CreateCronZone('s5g-p3-utc0', TCronFixedZoneSource.Create(0))));
        lCron := TmaxCron.Create(ctPortable);
        lCron.ScheduleStore := lStore;
        lCron.DefaultMisfirePolicy := mpCatchUpAll;
        lCron.DefaultMisfireCatchUpLimit := 1;
        lSeed := Default(TMaxCronPersistedEvent);
        lSeed.Name := 'cont-heap-rebuild-fail';
        lSeed.EventPlan := '* * * * * * * 0';
        lSeed.Dialect := cdMaxCron;
        lSeed.Enabled := True;
        lSeed.MisfirePolicy := mpCatchUpAll;
        lSeed.InvokeMode := imMainThread;
        lSeed.NextSchedule := CronInstantUsToDateTime(lBaseUtcUs + cCronUsPerSecond);
        lSeed.NextScheduleNeedsResolve := True;
        lStoreObj.Save([lSeed]);
        Assert.AreEqual(1, lCron.RestoreScheduleState(True,
          procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
          begin
            lEvent := aTarget;
            aTarget.OnScheduleProc :=
              procedure(aSender: IMaxCronEvent)
              begin
                TInterlocked.Increment(lCalls);
              end;
          end), 'Scenario S5g Part 3 restore failed');
        lEvent2 := lCron.Add('cont-rebuild-fail-interleaver', '* * * * * * * 0',
          procedure(aSender: IMaxCronEvent)
          var
            lTickB: TThread;
            lTickBDone: TEvent;
          begin
            if TInterlocked.Increment(lFollowerCalls) <> 1 then Exit;
            lCron.GetTickMetricsForTests(lVisitedBefore, lRebuildsBefore);
            lTickBDone := TEvent.Create(nil, True, False, '');
            lTickB := nil;
            try
              SetMaxCronFailHeapRebuildForTests(True);
              lTickB := TThread.CreateAnonymousThread(
                procedure
                begin
                  try
                    try
                      lCron.TickAtUtcUs(lBaseUtcUs + cCronUsPerSecond);
                    except
                      on E: Exception do
                        lWorkerError := E.ClassName + ': ' + E.Message;
                    end;
                  finally
                    SetMaxCronFailHeapRebuildForTests(False);
                    lTickBDone.SetEvent;
                  end;
                end);
              lTickB.FreeOnTerminate := False;
              lTickB.Start;
              lWorkerWaitRes := lTickBDone.WaitFor(5000);
              lTickB.WaitFor;
              lCron.GetTickMetricsForTests(lVisited, lRebuilds);
            finally
              SetMaxCronFailHeapRebuildForTests(False);
              lTickB.Free;
              lTickBDone.Free;
            end;
          end);
        lEvent2.InvokeMode := imMainThread;
        lEvent2.MisfirePolicy := mpSkip;
        lEvent2.Run;
        // Prime heap at T+0s.
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0), 'Scenario S5g Part 3 prime calls');
        // Tick A at T+1s: Tick B fails mid-RebuildHeapLocked; Tick A's reinsertion must complete cleanly.
        Inc(lUtcUs, cCronUsPerSecond);
        Inc(lMonoUs, cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(TWaitResult.wrSignaled, lWorkerWaitRes,
          'Scenario S5g Part 3 concurrent Tick B timed out');
        Assert.IsTrue(Pos('Injected heap rebuild allocation failure', lWorkerError) > 0,
          'Scenario S5g Part 3 expected Tick B rebuild failure, got: ' + lWorkerError);
        Assert.AreEqual(lRebuildsBefore + 1, lRebuilds,
          'Scenario S5g Part 3 expected Tick B to enter RebuildHeapLocked during Tick A');
        Assert.IsTrue(lVisited >= lVisitedBefore, 'Scenario S5g Part 3 visited monotonic');
        Assert.AreEqual(1, TInterlocked.CompareExchange(lFollowerCalls, 0, 0),
          'Scenario S5g Part 3 expected Event 2 interleaver to run once');
        Assert.AreEqual(0, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5g Part 3 continuation resolve at T+1s should not dispatch yet');
        // Next overdue tick at T+5s must recover cleanly via RebuildHeapLocked and deliver 1 callback.
        lUtcUs := lBaseUtcUs + 5 * cCronUsPerSecond;
        Inc(lMonoUs, 4 * cCronUsPerSecond);
        lCron.TickAtUtcUs(lUtcUs);
        Assert.AreEqual(1, TInterlocked.CompareExchange(lCalls, 0, 0),
          'Scenario S5g Part 3 expected overdue tick to recover with exact catch-up limit 1');
        Assert.IsTrue(lCron.Shutdown(5000, spWait), 'Scenario S5g Part 3 shutdown');
      finally
        SetMaxCronFailHeapRebuildForTests(False);
        if lCron <> nil then
        begin
          lCron.Shutdown(5000, spWait);
          lCron.Free;
          lCron := nil;
        end;
        lEvent := nil;
        lEvent2 := nil;
        lStore := nil;
      end;
    finally
      lZoneProbeArmed := False;
      if lCron <> nil then
      begin
        lCron.Shutdown(5000, spWait);
        lCron.Free;
      end;
      lEvent := nil;
      lEvent2 := nil;
      RestoreTestEnvironmentVariable(lSavedEngine);
    end;
  finally
    SetMaxCronFailHeapRebuildForTests(False);
    SetMaxCronFailRefreshEventCreateForTests(False);
    SetMaxCronRefreshWaitHook(nil);
    SetMaxCronAfterResolveHostZoneHook(nil);
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

procedure TTestDispatchStartFailures.IntervalTickAllocationFailureRestoresTickDepth;
begin
  VerifyThrowingFollowerReleaseDrainsChain;
  VerifyDetachedRollbackDoesNotSettleLiveRetry;
  VerifyClaimedRetryAndNoCallbackExpiry;
  VerifyDetachedLimitPauseRearmAndGateHook;
  RunIsolatedAllocChild('interval-tick:0');
  RunIsolatedAllocChild('interval-batch:0');
  RunIsolatedAllocChild('detached-tick:0');
  RunIsolatedAllocChild('detached-handoff:0');
  RunIsolatedAllocChild('detached-capped:0');
  RunIsolatedAllocChild('detached-handoff-race:0');
  RunIsolatedAllocChild('fixed-delay-complete:0');
  RunIsolatedAllocChild('restore-replace:0');
  RunIsolatedAllocChild('restore-merge:0');
  RunIsolatedAllocChild('restore-merge-enabled:0');
  RunIsolatedAllocChild('restore-merge-binder-enable:0');
  RunIsolatedAllocChild('plan-edit-cron:0');
  RunIsolatedAllocChild('plan-edit-interval:0');
  RunIsolatedAllocChild('resume-detached:0');
end;


end.
