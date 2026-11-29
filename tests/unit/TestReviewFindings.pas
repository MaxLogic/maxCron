unit TestReviewFindings;

interface

uses
  System.Classes, System.SyncObjs, System.SysUtils,
  DUnitX.TestFramework,
  maxCron;

type
  [TestFixture]
  TTestReviewFindings = class
  public
    [Test]
    procedure Free_FromOwnCallback_ShouldNotDeadlock;

    [Test]
    procedure Free_FromOtherThreadWhileCallbackRunning_ShouldFailFast;

    [Test]
    procedure QueuedMainThread_DeleteBeforeAcquire_ShouldNotAccessFreedEvent;

    [Test]
    procedure FailedFree_ShouldNotDetachSharedStateDefaults;

    [Test]
    procedure QueuedMainThread_DeleteBeforeAcquire_Stress_NoDanglingAccess;
  end;

implementation

procedure TTestReviewFindings.Free_FromOwnCallback_ShouldNotDeadlock;
var
  lCron: TmaxCron;
  lCronToFree: TmaxCron;
  lEvent: IMaxCronEvent;
  lCallbackEntered: TEvent;
  lCallbackFinished: TEvent;
  lWaitRes: TWaitResult;
  lFreeRaised: Integer;
begin
  lCron := nil;
  lCronToFree := nil;
  lCallbackEntered := TEvent.Create(nil, True, False, '');
  lCallbackFinished := TEvent.Create(nil, True, False, '');
  lFreeRaised := 0;
  try
    lCron := TmaxCron.Create(ctPortable);
    lCronToFree := lCron;

    lEvent := lCron.Add('SelfFreeDeadlock');
    lEvent.EventPlan := '* * * * * * * 0';
    lEvent.InvokeMode := imThread;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lCallbackEntered.SetEvent;
        try
          lCronToFree.Free;
        except
          on Exception do
            TInterlocked.Exchange(lFreeRaised, 1);
        end;
        lCallbackFinished.SetEvent;
      end;
    lEvent.Run;

    lCron.TickAt(lEvent.NextSchedule);

    lWaitRes := lCallbackEntered.WaitFor(2000);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'Callback did not start');

    lWaitRes := lCallbackFinished.WaitFor(1500);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes,
      'Free called from callback should fail fast instead of deadlocking');
    Assert.AreEqual(1, TInterlocked.CompareExchange(lFreeRaised, 0, 0),
      'Expected re-entrant free protection when freeing from own callback');
  finally
    if lCron <> nil then
      lCron.Free;
    lCallbackFinished.Free;
    lCallbackEntered.Free;
  end;
end;

procedure TTestReviewFindings.Free_FromOtherThreadWhileCallbackRunning_ShouldFailFast;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lCallbackEntered: TEvent;
  lCallbackGate: TEvent;
  lFreeDone: TEvent;
  lFreeRaised: Integer;
  lFreeSucceeded: Integer;
  lFreeReturned: Integer;
  lWaitRes: TWaitResult;
  lFreeThread: TThread;
begin
  lCron := nil;
  lCallbackEntered := TEvent.Create(nil, True, False, '');
  lCallbackGate := TEvent.Create(nil, True, False, '');
  lFreeDone := TEvent.Create(nil, True, False, '');
  lFreeRaised := 0;
  lFreeSucceeded := 0;
  lFreeReturned := 0;
  try
    lCron := TmaxCron.Create(ctPortable);

    lEvent := lCron.Add('CrossThreadFree');
    lEvent.EventPlan := '* * * * * * * 1';
    lEvent.InvokeMode := imThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lCallbackEntered.SetEvent;
        lCallbackGate.WaitFor(3000);
      end;
    lEvent.Run;

    lCron.TickAt(lEvent.NextSchedule);

    lWaitRes := lCallbackEntered.WaitFor(2000);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'Callback did not start');

    lFreeThread := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          lCron.Free;
          TInterlocked.Exchange(lFreeSucceeded, 1);
        except
          on Exception do
            TInterlocked.Exchange(lFreeRaised, 1);
        end;
        TInterlocked.Exchange(lFreeReturned, 1);
        lFreeDone.SetEvent;
      end);
    lFreeThread.FreeOnTerminate := True;
    lFreeThread.Start;

    TThread.Sleep(100);
    lCallbackGate.SetEvent;

    lWaitRes := lFreeDone.WaitFor(3000);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'Free did not return in time');
    Assert.AreEqual(1, TInterlocked.CompareExchange(lFreeRaised, 0, 0),
      'Expected fail-fast re-entrant free protection while callback is active');
  finally
    lCallbackGate.SetEvent;
    lFreeDone.WaitFor(3000);
    if (lCron <> nil) and
      (TInterlocked.CompareExchange(lFreeSucceeded, 0, 0) = 0) and
      (TInterlocked.CompareExchange(lFreeReturned, 0, 0) = 1) then
      lCron.Free;
    lFreeDone.Free;
    lCallbackGate.Free;
    lCallbackEntered.Free;
  end;
end;

procedure TTestReviewFindings.QueuedMainThread_DeleteBeforeAcquire_ShouldNotAccessFreedEvent;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lWorker: TThread;
  lWorkerDone: TEvent;
  lNextAt: TDateTime;
  lWaitRes: TWaitResult;
begin
  lCron := TmaxCron.Create(ctPortable);
  lWorkerDone := TEvent.Create(nil, True, False, '');
  try
    lEvent := lCron.Add('QueuedAcquireRace');
    lEvent.EventPlan := '* * * * * * * 0';
    lEvent.InvokeMode := imMainThread;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
      end;
    lEvent.Run;
    lNextAt := lEvent.NextSchedule;

    SetMaxCronBeforeQueuedAcquireHook(
      procedure(const aEvent: IMaxCronEvent)
      begin
        if aEvent = lEvent then
          lCron.Delete(lEvent);
      end);

    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        lCron.TickAt(lNextAt);
        lWorkerDone.SetEvent;
      end);
    lWorker.FreeOnTerminate := True;
    lWorker.Start;

    lWaitRes := lWorkerDone.WaitFor(2000);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes, 'Worker did not queue callback');
    CheckSynchronize(500);
    Assert.AreEqual<NativeInt>(0, Length(lCron.Snapshot));
  finally
    SetMaxCronBeforeQueuedAcquireHook(nil);
    lCron.Free;
    lWorkerDone.Free;
  end;
end;

procedure TTestReviewFindings.FailedFree_ShouldNotDetachSharedStateDefaults;
var
  lCron: TmaxCron;
  lBlockingEvent, lDefaultProbe: IMaxCronEvent;
  lBlockEntered, lBlockGate, lFreeDone: TEvent;
  lFreeRaised, lCallbackThreadId: Integer;
  lFreeThread: TThread;
  lNextUtcMs: Int64;
begin
  lCron := nil;
  lFreeThread := nil;
  lBlockEntered := TEvent.Create(nil, True, False, '');
  lBlockGate := TEvent.Create(nil, True, False, '');
  lFreeDone := TEvent.Create(nil, True, False, '');
  lFreeRaised := 0;
  lCallbackThreadId := MainThreadID;
  try
    lCron := TmaxCron.Create(ctPortable);
    lCron.DefaultInvokeMode := imThread;
    lCron.DefaultDayMatchMode := dmOr;
    lDefaultProbe := lCron.Add('DefaultDayProbe');
    lDefaultProbe.TimeZoneId := 'UTC';
    lDefaultProbe.EventPlan := '0 0 1 * 1';
    lDefaultProbe.DayMatchMode := dmAnd;

    lBlockingEvent := lCron.Add('BlockWhileFreeing');
    lBlockingEvent.EventPlan := '* * * * * * * 1';
    lBlockingEvent.InvokeMode := imDefault;
    lBlockingEvent.OverlapMode := omSerialize;
    lBlockingEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        TInterlocked.Exchange(lCallbackThreadId, TThread.CurrentThread.ThreadID);
        lBlockEntered.SetEvent;
        lBlockGate.WaitFor(3000);
      end;
    lBlockingEvent.Run;

    lCron.TickAt(lBlockingEvent.NextSchedule);
    Assert.AreEqual(TWaitResult.wrSignaled, lBlockEntered.WaitFor(2000), 'Blocking callback did not start');
    Assert.IsTrue(Cardinal(TInterlocked.CompareExchange(lCallbackThreadId, 0, 0)) <> MainThreadID,
      'Existing callback must inherit imThread');

    lFreeThread := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          lCron.Free;
          lCron := nil;
        except
          on Exception do
            TInterlocked.Exchange(lFreeRaised, 1);
        end;
        lFreeDone.SetEvent;
      end);
    lFreeThread.FreeOnTerminate := False;
    lFreeThread.Start;

    Assert.AreEqual(TWaitResult.wrSignaled, lFreeDone.WaitFor(3000), 'Cross-thread free did not return');
    Assert.AreEqual(1, TInterlocked.CompareExchange(lFreeRaised, 0, 0),
      'Expected fail-fast free while callback is active');
    Assert.WillRaiseWithMessage(procedure begin lCron.Add('DefaultInvokeProbe'); end,
      Exception, 'Scheduler is shut down');

    // The day after Sunday, November 15 is a Monday, but is not the first of the month.
    // A detached event falls back to dmAnd when it tries to resolve dmDefault.
    lDefaultProbe.DayMatchMode := dmDefault;
    Assert.AreEqual(Ord(fnsFound), FindMaxCronNamedInstantForTests(lDefaultProbe,
      CronDateTimeToMs(EncodeDate(2026, 11, 15)), lNextUtcMs));
    Assert.AreEqual(CronDateTimeToMs(EncodeDate(2026, 11, 16)), lNextUtcMs,
      'Existing event must still resolve the scheduler day-match default');

    lBlockGate.SetEvent;
    Assert.IsTrue(lCron.Shutdown(3000, spWait), 'Released callback must drain');
    Assert.WillNotRaise(
      procedure
      begin
        lCron.Free;
        lCron := nil;
      end, nil, 'Final Free after callback drain must succeed');
  finally
    lBlockGate.SetEvent;
    lFreeThread.Free;
    try
      lCron.Free;
    finally
      lFreeDone.Free;
      lBlockGate.Free;
      lBlockEntered.Free;
    end;
  end;
end;

procedure TTestReviewFindings.QueuedMainThread_DeleteBeforeAcquire_Stress_NoDanglingAccess;
const
  cIterations = 200;
var
  lAttempt: Integer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lWorker: TThread;
  lWorkerDone: TEvent;
  lNextAt: TDateTime;
  lHookCalls: Integer;
  lWaitRes: TWaitResult;
begin
  lCron := nil;
  lWorkerDone := nil;
  for lAttempt := 1 to cIterations do
  begin
    lHookCalls := 0;
    lCron := TmaxCron.Create(ctPortable);
    lWorkerDone := TEvent.Create(nil, True, False, '');
    try
      lEvent := lCron.Add(Format('QueuedAcquireRaceStress_%d', [lAttempt]));
      lEvent.EventPlan := '* * * * * * * 0';
      lEvent.InvokeMode := imMainThread;
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
        end;
      lEvent.Run;
      lNextAt := lEvent.NextSchedule;

      SetMaxCronBeforeQueuedAcquireHook(
        procedure(const aEvent: IMaxCronEvent)
        begin
          if aEvent = lEvent then
          begin
            TInterlocked.Increment(lHookCalls);
            if (aEvent.Id and 1) = 0 then
              lCron.Delete(aEvent.Id)
            else
              lCron.Delete(lEvent);
          end;
        end);

      lWorker := TThread.CreateAnonymousThread(
        procedure
        begin
          lCron.TickAt(lNextAt);
          lWorkerDone.SetEvent;
        end);
      lWorker.FreeOnTerminate := True;
      lWorker.Start;

      lWaitRes := lWorkerDone.WaitFor(2500);
      Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes,
        Format('Worker did not complete (attempt %d)', [lAttempt]));

      CheckSynchronize(500);
      Assert.IsTrue(TInterlocked.CompareExchange(lHookCalls, 0, 0) > 0,
        Format('Pre-acquire hook did not execute (attempt %d)', [lAttempt]));
      Assert.AreEqual<NativeInt>(0, Length(lCron.Snapshot),
        Format('Deleted event should not survive queued acquire path (attempt %d)', [lAttempt]));
    finally
      SetMaxCronBeforeQueuedAcquireHook(nil);
      lWorkerDone.Free;
      lCron.Free;
      lWorkerDone := nil;
      lCron := nil;
    end;
  end;
end;

end.
