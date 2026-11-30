unit TestRunContext;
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
  TRunObservation = record
    Found: Boolean;
    EventIdentity: Pointer;
    ScheduledUtcUs: TCronInstantUs;
    ScheduledUtc: TDateTime;
    Attempt: Integer;
    Kind: TmaxCronRunKind;
    ThreadId: TThreadID;
  end;

  [TestFixture]
  TTestRunContext = class
  private
    fUtcUs, fMonoUs: Int64;
    fCron: TmaxCron;
    fRuns: TArray<TRunObservation>;
    fCount: Integer;
    procedure Start;
    procedure Finish;
    procedure Tick(const aDeltaUs: Int64);
    function AddEvent(const aPlan: string): IMaxCronEvent;
    procedure RecordRun(aSender: IMaxCronEvent);
    procedure AssertRuns(const aEvent: IMaxCronEvent; const aExpected: array of Int64);
  public
    [Test] procedure FallBackRunTwiceInstants;
    [Test] procedure CatchUpOldestFirst;
    [Test] procedure FireOnceNowReportsMissedInstant;
    [TestCase('succeeds', '0')]
    [TestCase('dead letter', '1')]
    procedure RetrySeesSameInstant(const aDeadLetter: Integer);
    [Test] procedure OutsideCallbackFalse;
    [Test] procedure ExceptionClearsRun;
    [TestCase('main inline', 'main')]
    [TestCase('main queued', 'queued')]
    [TestCase('ttask', 'ttask')]
    [TestCase('thread', 'thread')]
    [TestCase('thread pooled', 'pooled')]
    [TestCase('maxasync', 'maxasync')]
    [TestCase('maxasync fallback', 'fallback')]
    procedure InvokeModes(const aMode: string);
    [Test] procedure OverlappingCallbacksDistinct;
    [TestCase('serialize', '0')]
    [TestCase('coalesce', '1')]
    procedure SerializedFollowUps(const aCoalesce: Integer);
    [Test] procedure QueuedRunSurvivesLedgerReset;
    [Test] procedure RestoreReplaySeesOriginalInstant;
    [TestCase('fixed rate', '0')]
    [TestCase('fixed delay', '1')]
    procedure IntervalReportsProjectedDue(const aFixedDelay: Integer);
    [Test] procedure NestedTickShutdownAndFree;
  end;

{$IFDEF FPC}
const
  cRunContextChildMode = '--maxcron-run-context-child';

function RunContextChild: Integer;
{$ENDIF}

implementation

uses
  {$IFDEF FPC}
  DateUtils, SysUtils,
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  Process, {$IFDEF MSWINDOWS}ProcessUnicode,{$ENDIF}
  AutoFree,
  {$ELSE}
  System.DateUtils, System.SysUtils, System.Threading,
  {$ENDIF}
  maxCron.Internal.TimeZone, TestEnvironment, TestZoneFakes;

const
  cRunCapacity = 3;
  cSecond = cCronUsPerSecond;
  cMinute = 60 * cSecond;
  cTimeoutMs = 5000;

type
  TRunContextStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fStates: TArray<TMaxCronPersistedEvent>;
  public
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  ERunContextTest = class(Exception);

{$IFDEF FPC}
const
  cHeapTraceSetting = 'HEAPTRC=';
  cHeapTraceDisabled = 'disabled';

function UsesFpcTaskPool(const aMode: string): Boolean;
begin
  Result := (aMode = 'ttask') or (aMode = 'pooled') or (aMode = 'maxasync') or (aMode = 'fallback');
end;

procedure RequireSuccessfulPoolChild(const aChild: TProcess; const aMode: string);
begin
  try
    aChild.Execute;
    Assert.IsTrue(aChild.WaitOnExit(3 * cTimeoutMs), 'FPC pool child timed out: ' + aMode);
    // On Unix ExitCode can report zero when a signal killed the child.
    Assert.AreEqual(0, aChild.ExitStatus, 'FPC pool child failed: ' + aMode);
  finally
    if aChild.Running and not aChild.Terminate(1) then
      raise ERunContextTest.Create('Could not terminate FPC pool child: ' + aMode);
  end;
end;

{$IFDEF UNIX}
procedure AssertSignalChildRejected;
var
  g: TGarbos;
  lChild: TProcess;
begin
  GC(lChild, TProcess.Create(nil), g);
  lChild.Executable := '/bin/sh';
  lChild.Parameters.Add('-c');
  lChild.Parameters.Add('kill -KILL "$$"');
  try
    RequireSuccessfulPoolChild(lChild, 'SIGKILL probe');
  except
    on E: ETestFailure do
    begin
      Assert.AreEqual<Integer>(SIGKILL, lChild.ExitStatus, 'probe child died from SIGKILL');
      Exit;
    end;
  end;
  Assert.Fail('Signal-terminated FPC pool child was accepted');
end;
{$ENDIF}

procedure RunInFpcTaskPoolChild(const aMode: string);
var
  g: TGarbos;
  lChild: TProcess;
  lExecutable, lSetting: string;
  {$IFDEF UNIX}
  lQemu, lSysroot: string;
  {$ENDIF}
  i: Integer;
begin
  // The FPC RTL task pool can double-free a worker during heaptrc shutdown.
  // Run the real dispatch mode in an untraced child, as in the FPC smoke gate.
  GC(lChild, TProcess.Create(nil), g);
  lExecutable := ExpandFileName(ParamStr(0));
  lChild.Executable := lExecutable;
  lChild.Options := [poNoConsole];
  {$IFDEF UNIX}
  lQemu := GetEnvironmentVariable('MAXCRON_TEST_QEMU');
  if lQemu <> '' then
  begin
    lSysroot := GetEnvironmentVariable('MAXCRON_TEST_QEMU_SYSROOT');
    Assert.IsTrue(lSysroot <> '', 'MAXCRON_TEST_QEMU_SYSROOT is required with MAXCRON_TEST_QEMU');
    lChild.Executable := lQemu;
    lChild.Parameters.Add('-L');
    lChild.Parameters.Add(lSysroot);
    lChild.Parameters.Add(lExecutable);
  end;
  {$ENDIF}
  lChild.Parameters.Add(cRunContextChildMode);
  lChild.Parameters.Add(aMode);
  for i := 1 to GetEnvironmentVariableCount do
  begin
    lSetting := string(GetEnvironmentString(i));
    if not SameText(Copy(lSetting, 1, Length(cHeapTraceSetting)), cHeapTraceSetting) then
      lChild.Environment.Add(lSetting);
  end;
  lChild.Environment.Add(cHeapTraceSetting + cHeapTraceDisabled);
  RequireSuccessfulPoolChild(lChild, aMode);
end;

function RunContextChild: Integer;
var
  g: TGarbos;
  lFixture: TTestRunContext;
  lMode: string;
begin
  try
    lMode := ParamStr(2);
    Assert.IsTrue((ParamCount = 2) and UsesFpcTaskPool(lMode), 'expected a pooled dispatch mode');
    Assert.AreEqual(cHeapTraceDisabled, string(GetEnvironmentVariable('HEAPTRC')), 'child heaptrc setting');
    GC(lFixture, TTestRunContext.Create, g);
    lFixture.InvokeModes(lMode);
    Result := 0;
  except
    on E: Exception do
    begin
      WriteLn('FPC run context child ', string(lMode), ': ', E.Message);
      Result := 1;
    end;
  end;
end;
{$ENDIF}

procedure TRunContextStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  fStates := Copy(aEvents);
end;

function TRunContextStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(fStates);
  Result := True;
end;

function ObserveRun: TRunObservation;
var
  lRun: TMaxCronRunInfo;
begin
  lRun.ScheduledUtcUs := -1;
  lRun.ScheduledUtc := -1;
  lRun.Attempt := -1;
  lRun.Kind := TmaxCronRunKind.rkRunNow;
  Result.Found := TryGetCurrentCronRun(lRun);
  Result.EventIdentity := Pointer(lRun.Event);
  Result.ScheduledUtcUs := lRun.ScheduledUtcUs;
  Result.ScheduledUtc := lRun.ScheduledUtc;
  Result.Attempt := lRun.Attempt;
  Result.Kind := lRun.Kind;
  Result.ThreadId := TThread.CurrentThread.ThreadID;
end;

procedure AssertRun(const aObservation: TRunObservation; const aEvent: IMaxCronEvent;
  const aDueUs: Int64; const aAttempt: Integer = 1);
begin
  Assert.IsTrue(aObservation.Found, 'callback run context');
  Assert.IsTrue(aObservation.EventIdentity = Pointer(aEvent), 'event interface');
  Assert.AreEqual<Int64>(aDueUs, aObservation.ScheduledUtcUs, 'scheduled instant in microseconds');
  Assert.AreEqual<TDateTime>(CronInstantUsToDateTime(aDueUs), aObservation.ScheduledUtc, 'UTC TDateTime');
  Assert.AreEqual(aAttempt, aObservation.Attempt, 'one-based attempt');
  Assert.AreEqual(Ord(TmaxCronRunKind.rkScheduled), Ord(aObservation.Kind), 'scheduled run kind');
end;

procedure AssertOutside(const aObservation: TRunObservation);
begin
  Assert.IsFalse(aObservation.Found, 'outside a callback');
  Assert.IsTrue(aObservation.EventIdentity = nil, 'default event');
  Assert.AreEqual<Int64>(0, aObservation.ScheduledUtcUs, 'default instant');
  Assert.AreEqual<TDateTime>(0, aObservation.ScheduledUtc, 'default UTC TDateTime');
  Assert.AreEqual(0, aObservation.Attempt, 'default attempt');
  Assert.AreEqual<Integer>(0, Ord(aObservation.Kind), 'default kind');
end;

procedure TTestRunContext.Start;
begin
  SetLength(fRuns, cRunCapacity);
  fCount := 0;
  fUtcUs := CronDateTimeToInstantUs(EncodeDateTime(2027, 10, 31, 0, 29, 0, 0));
  fMonoUs := 100 * cSecond;
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('run context UTC', TCronFixedZoneSource.Create(0))));
  SetMaxCronUtcClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMonoUs; end);
  fCron := TmaxCron.Create(ctPortable);
end;

procedure TTestRunContext.Finish;
begin
  try
    FreeAndNil(fCron);
  finally
    fRuns := nil;
    SetMaxCronAsyncCallHook(nil);
    SetMaxCronRetrySleepHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetMaxCronUtcClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
  end;
end;

procedure TTestRunContext.Tick(const aDeltaUs: Int64);
begin
  Inc(fUtcUs, aDeltaUs);
  Inc(fMonoUs, aDeltaUs);
  fCron.TickAtUtcUs(fUtcUs);
end;

function TTestRunContext.AddEvent(const aPlan: string): IMaxCronEvent;
begin
  Result := fCron.Add('run context');
  Result.EventPlan := aPlan;
  Result.TimeZoneId := 'UTC';
  Result.InvokeMode := imMainThread;
  Result.OnScheduleEvent := RecordRun;
end;

procedure TTestRunContext.RecordRun(aSender: IMaxCronEvent);
var
  i: Integer;
begin
  i := fCount;
  Inc(fCount);
  if i <= High(fRuns) then
    fRuns[i] := ObserveRun;
end;

procedure TTestRunContext.AssertRuns(const aEvent: IMaxCronEvent; const aExpected: array of Int64);
var
  i: Integer;
begin
  Assert.AreEqual<Integer>(Length(aExpected), fCount, 'callback count');
  for i := Low(aExpected) to High(aExpected) do
    AssertRun(fRuns[i], aEvent, aExpected[i]);
  AssertOutside(ObserveRun);
end;

procedure TTestRunContext.FallBackRunTwiceInstants;
var
  lEvent: IMaxCronEvent;
  lFirstUs: Int64;
begin
  Start;
  try
    lFirstUs := fUtcUs + cMinute;
    lEvent := AddEvent('30 2 * * *');
    lEvent.TimeZoneId := 'Europe/Warsaw';
    lEvent.DstFallPolicy := dfpRunTwice;
    lEvent.Run;
    Tick(cMinute);
    Tick(Int64(60) * cMinute);
    AssertRuns(lEvent, [lFirstUs, lFirstUs + Int64(60) * cMinute]);
  finally
    Finish;
  end;
end;

procedure TTestRunContext.CatchUpOldestFirst;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  Start;
  try
    lBaseUs := fUtcUs;
    fCron.DefaultMisfireCatchUpLimit := 3;
    lEvent := AddEvent('* * * * *');
    lEvent.Run;
    Tick(3 * cMinute + cSecond);
    AssertRuns(lEvent, [lBaseUs + cMinute, lBaseUs + 2 * cMinute, lBaseUs + 3 * cMinute]);
  finally
    Finish;
  end;
end;

procedure TTestRunContext.FireOnceNowReportsMissedInstant;
var
  lEvent: IMaxCronEvent;
  lDueUs: Int64;
begin
  Start;
  try
    lDueUs := fUtcUs + cMinute;
    lEvent := AddEvent('* * * * *');
    lEvent.MisfirePolicy := mpFireOnceNow;
    lEvent.Run;
    Tick(3 * cMinute + cSecond);
    AssertRuns(lEvent, [lDueUs]);
  finally
    Finish;
  end;
end;

procedure TTestRunContext.RetrySeesSameInstant(const aDeadLetter: Integer);
var
  lEvent: IMaxCronEvent;
  lDueUs: Int64;
  lDead: TRunObservation;
  lDeadAttempts, i: Integer;
begin
  Start;
  try
    lDueUs := fUtcUs + cSecond;
    lDeadAttempts := 0;
    lEvent := AddEvent('* * * * * * *');
    lEvent.OnScheduleEvent := nil;
    lEvent.RetryMaxAttempts := 2;
    lEvent.RetryInitialDelayMs := 0;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        RecordRun(aSender);
        if (fCount < 3) or (aDeadLetter <> 0) then
          raise ERunContextTest.Create('retry this occurrence');
      end;
    lEvent.OnDeadLetterProc :=
      procedure(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer)
      begin
        lDead := ObserveRun;
        lDeadAttempts := aAttempts;
        raise ERunContextTest.Create('dead letter handler raised');
      end;
    lEvent.Run;
    Tick(cSecond + 250 * cCronUsPerMs);
    Assert.AreEqual(3, fCount, 'attempts');
    AssertOutside(ObserveRun);
    for i := 0 to fCount - 1 do
      AssertRun(fRuns[i], lEvent, lDueUs, i + 1);
    if aDeadLetter = 0 then
      Assert.AreEqual(0, lDeadAttempts)
    else
    begin
      Assert.AreEqual(3, lDeadAttempts);
      AssertRun(lDead, lEvent, lDueUs, lDeadAttempts);
    end;
  finally
    Finish;
  end;
end;

procedure TTestRunContext.OutsideCallbackFalse;
var
  lEvent: IMaxCronEvent;
  lWorkerView, lAfter: TRunObservation;
  lDueUs: Int64;
begin
  Start;
  try
    AssertOutside(ObserveRun);
    lDueUs := fUtcUs + cSecond;
    lEvent := AddEvent('* * * * * * *');
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lThread: TThread;
      begin
        lThread := TThread.CreateAnonymousThread(
          procedure
          begin
            lWorkerView := ObserveRun;
          end);
        lThread.FreeOnTerminate := False;
        try
          lThread.Start;
          lThread.WaitFor;
          lAfter := ObserveRun;
        finally
          lThread.Free;
        end;
      end;
    lEvent.Run;
    Tick(cSecond);
    AssertRuns(lEvent, [lDueUs]);
    AssertRun(lAfter, lEvent, lDueUs);
    AssertOutside(lWorkerView);
    Assert.IsTrue(lWorkerView.ThreadId <> MainThreadID, 'worker actually ran');
  finally
    Finish;
  end;
end;

procedure TTestRunContext.ExceptionClearsRun;
var
  lEvent: IMaxCronEvent;
  lDueUs: Int64;
  lRaised: Boolean;
begin
  Start;
  try
    lDueUs := fUtcUs + cSecond;
    lEvent := AddEvent('* * * * * * *');
    lEvent.RetryMaxAttempts := 1;
    lEvent.RetryInitialDelayMs := 1;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        raise ERunContextTest.Create('callback failed');
      end;
    SetMaxCronRetrySleepHook(
      procedure(const aDelayMs: Cardinal)
      begin
        raise ERunContextTest.Create('retry sleep hook failed');
      end);
    lEvent.Run;
    lRaised := False;
    try
      Tick(cSecond);
    except
      on E: ERunContextTest do
        lRaised := E.Message = 'retry sleep hook failed';
    end;
    Assert.IsTrue(lRaised, 'exception escapes callback retry processing');
    AssertOutside(ObserveRun);
    AssertRuns(lEvent, [lDueUs]);
  finally
    Finish;
  end;
end;

{$IFNDEF FPC}
procedure AssertReusedWorkerHasNoRun(const aPool: TThreadPool; const aCallbackThread: TThreadID);
var
  lTask: ITask;
  lAfter: TRunObservation;
  lAccessFault: string;
begin
  lTask := TTask.Run(
    procedure
    begin
      try
        lAfter := ObserveRun;
      except
        on E: Exception do
          lAccessFault := E.ClassName;
      end;
    end, aPool);
  Assert.IsTrue(lTask.Wait(cTimeoutMs), 'unrelated task completed');
  Assert.IsTrue(lAccessFault = '', 'unrelated task reading run context raised ' + lAccessFault);
  Assert.IsTrue(lAfter.ThreadId = aCallbackThread, 'unrelated task reused the callback worker');
  AssertOutside(lAfter);
end;
{$ENDIF}

procedure TTestRunContext.InvokeModes(const aMode: string);
var
  lEvent: IMaxCronEvent;
  lPoolEnv: TTestEnvSnapshot;
  lDueUs: Int64;
  lThread: TThread;
  lDone: TEvent;
  lFallbackCalls: Integer;
  lQueued, lMain: Boolean;
  {$IFNDEF FPC}
  lPool, lPreviousPool: TThreadPool;
  {$ENDIF}
begin
  {$IFDEF FPC}
  if UsesFpcTaskPool(aMode) and (ParamStr(1) <> cRunContextChildMode) then
  begin
    {$IFDEF UNIX}
    if aMode = 'pooled' then
      AssertSignalChildRejected;
    {$ENDIF}
    RunInFpcTaskPoolChild(aMode);
    Exit;
  end;
  {$ENDIF}
  lPoolEnv := SaveTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL');
  if aMode = 'pooled' then
    SetTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL', '1')
  else
    SetTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL', '0');
  lDone := TEvent.Create(nil, True, False, '');
  {$IFNDEF FPC}
  lPool := nil;
  lPreviousPool := nil;
  {$ENDIF}
  try
    {$IFNDEF FPC}
    if aMode = 'pooled' then
    begin
      lPool := TThreadPool.Create;
      lPreviousPool := ExchangeMaxCronThreadDispatchPoolForTests(lPool);
      lPool.SetMinWorkerThreads(1);
      lPool.SetMaxWorkerThreads(1);
      Assert.IsTrue((lPool.MinWorkerThreads = 1) and (lPool.MaxWorkerThreads = 1), 'one-worker pool');
    end;
    {$ENDIF}
    Start;
    try
      lQueued := aMode = 'queued';
      lMain := lQueued or (aMode = 'main');
      lFallbackCalls := 0;
      lDueUs := fUtcUs + cSecond;
      lEvent := AddEvent('* * * * * * *');
      if aMode = 'ttask' then
        lEvent.InvokeMode := imTTask
      else if (aMode = 'thread') or (aMode = 'pooled') then
        lEvent.InvokeMode := imThread
      else if not lMain then
        lEvent.InvokeMode := imMaxAsync;
      if aMode = 'fallback' then
        SetMaxCronAsyncCallHook(
          function(const aProc: TThreadProcedure; const aTaskName: string): IInterface
          begin
            Inc(lFallbackCalls);
            Result := nil;
          end);
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          lDone.SetEvent;
        end;
      lEvent.Run;
      if lQueued then
      begin
        lThread := TThread.CreateAnonymousThread(
          procedure
          begin
            Tick(cSecond);
          end);
        lThread.FreeOnTerminate := False;
        try
          lThread.Start;
          lThread.WaitFor;
          CheckSynchronize(0);
        finally
          lThread.Free;
        end;
      end else
        Tick(cSecond);
      Assert.IsTrue(lDone.WaitFor(cTimeoutMs) = wrSignaled, 'callback delivered');
      Assert.IsTrue(fCron.Shutdown(cTimeoutMs, spWait), 'callback drained');
      AssertRuns(lEvent, [lDueUs]);
      Assert.IsTrue(lMain = (fRuns[0].ThreadId = MainThreadID), 'expected dispatch thread');
      {$IFNDEF FPC}
      if lPool <> nil then
        AssertReusedWorkerHasNoRun(lPool, fRuns[0].ThreadId);
      {$ENDIF}
      if aMode = 'fallback' then
        Assert.AreEqual(1, lFallbackCalls, 'async launch chose fallback');
    finally
      Finish;
    end;
  finally
    {$IFNDEF FPC}
    if lPool <> nil then
    begin
      ExchangeMaxCronThreadDispatchPoolForTests(lPreviousPool);
      lPool.Free;
    end;
    {$ENDIF}
    lDone.Free;
    RestoreTestEnvironmentVariable(lPoolEnv);
  end;
end;

procedure TTestRunContext.OverlappingCallbacksDistinct;
var
  lEvent: IMaxCronEvent;
  lReady, lRelease: TEvent;
  lAfter: array[0..cRunCapacity - 1] of TRunObservation;
  lPoolEnv: TTestEnvSnapshot;
  lCount, lCaptured, i, j, lSeen: Integer;
  lBaseUs, lDueOffset: Int64;
begin
  lPoolEnv := SaveTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL');
  SetTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL', '0');
  lReady := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  try
    Start;
    try
      lCount := 0;
      lCaptured := 0;
      lBaseUs := fUtcUs;
      fCron.DefaultMisfireCatchUpLimit := 3;
      lEvent := AddEvent('* * * * * * *');
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omAllowOverlap;
      lEvent.OnScheduleEvent := nil;
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        var
          k: Integer;
        begin
          k := TInterlocked.Increment(lCount) - 1;
          if k > High(fRuns) then
            Exit;
          fRuns[k] := ObserveRun;
          if TInterlocked.Increment(lCaptured) = Length(fRuns) then
            lReady.SetEvent;
          if lRelease.WaitFor(cTimeoutMs) = wrSignaled then
            lAfter[k] := ObserveRun;
        end;
      lEvent.Run;
      Tick(3 * cSecond);
      Assert.IsTrue(lReady.WaitFor(cTimeoutMs) = wrSignaled, 'three callbacks concurrently active');
      AssertOutside(ObserveRun);
      lRelease.SetEvent;
      Assert.IsTrue(fCron.Shutdown(cTimeoutMs, spWait), 'overlapping callbacks drained');
      Assert.AreEqual(3, lCount);
      lSeen := 0;
      for i := Low(fRuns) to High(fRuns) do
      begin
        lDueOffset := fRuns[i].ScheduledUtcUs - lBaseUs;
        Assert.IsTrue((lDueOffset >= cSecond) and (lDueOffset <= 3 * cSecond) and
          (lDueOffset mod cSecond = 0), 'one of the three exact scheduled instants');
        lSeen := lSeen or (1 shl (lDueOffset div cSecond));
        AssertRun(fRuns[i], lEvent, lBaseUs + lDueOffset);
        AssertRun(lAfter[i], lEvent, lBaseUs + lDueOffset);
        for j := 0 to i - 1 do
          Assert.IsTrue(fRuns[i].ThreadId <> fRuns[j].ThreadId, 'distinct active worker threads');
      end;
      Assert.AreEqual(14, lSeen, 'all three distinct instants');
      AssertOutside(ObserveRun);
    finally
      lRelease.SetEvent;
      Finish;
    end;
  finally
    lRelease.Free;
    lReady.Free;
    RestoreTestEnvironmentVariable(lPoolEnv);
  end;
end;

procedure TTestRunContext.SerializedFollowUps(const aCoalesce: Integer);
var
  lEvent: IMaxCronEvent;
  lEntered, lRelease, lDone: TEvent;
  lBaseUs: Int64;
begin
  lEntered := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lDone := TEvent.Create(nil, True, False, '');
  try
    Start;
    try
      lBaseUs := fUtcUs;
      lEvent := AddEvent('* * * * * * *');
      lEvent.InvokeMode := imThread;
      if aCoalesce = 0 then
        lEvent.OverlapMode := omSerialize
      else
        lEvent.OverlapMode := omSerializeCoalesce;
      lEvent.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          if fCount = 1 then
          begin
            lEntered.SetEvent;
            lRelease.WaitFor(cTimeoutMs);
          end else if fCount = 3 - aCoalesce then
            lDone.SetEvent;
        end;
      lEvent.Run;
      Tick(cSecond);
      Assert.IsTrue(lEntered.WaitFor(cTimeoutMs) = wrSignaled, 'head callback active');
      Tick(cSecond);
      Tick(cSecond);
      lRelease.SetEvent;
      Assert.IsTrue(lDone.WaitFor(cTimeoutMs) = wrSignaled, 'serialized followers ran');
      Assert.IsTrue(fCron.Shutdown(cTimeoutMs, spWait), 'followers drained');
      if aCoalesce = 0 then
        AssertRuns(lEvent, [lBaseUs + cSecond, lBaseUs + 2 * cSecond, lBaseUs + 3 * cSecond])
      else
        AssertRuns(lEvent, [lBaseUs + cSecond, lBaseUs + 3 * cSecond]);
    finally
      lRelease.SetEvent;
      Finish;
    end;
  finally
    lDone.Free;
    lRelease.Free;
    lEntered.Free;
  end;
end;

procedure TTestRunContext.QueuedRunSurvivesLedgerReset;
var
  lEvent: IMaxCronEvent;
  lThread: TThread;
  lDueUs: Int64;
  lLedgerFound: Boolean;
begin
  Start;
  try
    lDueUs := fUtcUs + cSecond;
    lLedgerFound := True;
    lEvent := AddEvent('* * * * * * *');
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      var
        lLedgerUtcUs, lLedgerMonoUs: Int64;
      begin
        lLedgerFound := CurrentMaxCronOccurrenceForTests(lLedgerUtcUs, lLedgerMonoUs);
      end;
    SetMaxCronBeforeQueuedAcquireHook(
      procedure(const aEvent: IMaxCronEvent)
      begin
        ResetMaxCronLedgerForTests(aEvent, lDueUs);
      end);
    lEvent.Run;
    lThread := TThread.CreateAnonymousThread(
      procedure
      begin
        Tick(cSecond);
      end);
    lThread.FreeOnTerminate := False;
    try
      lThread.Start;
      lThread.WaitFor;
      CheckSynchronize(0);
    finally
      lThread.Free;
    end;
    Assert.IsFalse(lLedgerFound, 'queued ticket lost its settle entry before claiming');
    AssertRuns(lEvent, [lDueUs]);
  finally
    SetMaxCronBeforeQueuedAcquireHook(nil);
    Finish;
  end;
end;

procedure TTestRunContext.RestoreReplaySeesOriginalInstant;
var
  lEvent, lRestored: IMaxCronEvent;
  lStore: IMaxCronScheduleStore;
  lCallback: TmaxCronNotifyProc;
  lBinder: TmaxCronRestoreBinder;
  lBefore: TRunObservation;
  lOriginalDueUs, lLedgerDueUs, lLedgerMonoUs: Int64;
  lLedgerFound: Boolean;
begin
  Start;
  try
    lStore := TRunContextStore.Create;
    fCron.ScheduleStore := lStore;
    lOriginalDueUs := fUtcUs + cSecond;
    lEvent := AddEvent('* * * * * * *');
    lEvent.Run;
    Assert.AreEqual(1, fCron.SaveScheduleState);
    Tick(cSecond);
    lBefore := fRuns[0];
    FreeAndNil(fCron);
    fCount := 0;
    fCron := TmaxCron.Create(ctPortable);
    fCron.ScheduleStore := lStore;
    lLedgerFound := False;
    lCallback := procedure(aSender: IMaxCronEvent)
      begin
        lLedgerFound := CurrentMaxCronOccurrenceForTests(lLedgerDueUs, lLedgerMonoUs);
      end;
    lBinder :=
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin
        aEvent.OnScheduleEvent := RecordRun;
        aEvent.OnScheduleProc := lCallback;
      end;
    Assert.AreEqual(1, fCron.RestoreScheduleState(True, lBinder));
    lRestored := fCron.Snapshot[0];
    Tick(250 * cCronUsPerMs);
    AssertRuns(lRestored, [lOriginalDueUs]);
    AssertRun(lBefore, lEvent, lOriginalDueUs);
    Assert.IsTrue(lLedgerFound, 'restored dispatch had a settle ticket');
    Assert.AreEqual<Int64>(lBefore.ScheduledUtcUs, lLedgerDueUs, 'replayed the original occurrence');
  finally
    lCallback := nil;
    Finish;
  end;
end;

procedure TTestRunContext.IntervalReportsProjectedDue(const aFixedDelay: Integer);
const
  cIntervalMs = 1001;
  cLatenessUs = 126 * cCronUsPerMs;
  cWallCorrectionUs = 246 * cCronUsPerMs;
var
  lEvent: IMaxCronEvent;
  lMode: TmaxCronIntervalMode;
  lDueUs: Int64;
begin
  Start;
  try
    Inc(fUtcUs, 321 * cCronUsPerMs);
    if aFixedDelay = 0 then
      lMode := ivFixedRate
    else
      lMode := ivFixedDelay;
    lEvent := fCron.AddInterval('interval run context', cIntervalMs, lMode);
    lEvent.InvokeMode := imMainThread;
    lEvent.OnScheduleEvent := RecordRun;
    lDueUs := fUtcUs + cIntervalMs * cCronUsPerMs + cWallCorrectionUs;
    lEvent.Run;
    Tick((cIntervalMs - 1) * cCronUsPerMs);
    Assert.AreEqual(0, fCount, 'before the integer-ms monotonic deadline');
    Inc(fUtcUs, cWallCorrectionUs);
    Tick(cCronUsPerMs + cLatenessUs);
    AssertRuns(lEvent, [lDueUs]);
  finally
    Finish;
  end;
end;

procedure TTestRunContext.NestedTickShutdownAndFree;
var
  lInnerCron: TmaxCron;
  lOuter, lInner: IMaxCronEvent;
  lInside, lAfterFree: TRunObservation;
  lOuterDue, lInnerDue: Int64;
  lInnerShutdown, lOuterShutdown: Boolean;
begin
  Start;
  lInnerCron := nil;
  try
    lOuterDue := fUtcUs + 2 * cSecond;
    lInnerDue := fUtcUs + cSecond;
    lInnerCron := TmaxCron.Create(ctPortable);
    lInner := lInnerCron.Add('nested');
    lInner.TimeZoneId := 'UTC';
    lInner.EventPlan := '* * * * * * *';
    lInner.InvokeMode := imMainThread;
    lInner.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lInside := ObserveRun;
        lInnerShutdown := lInnerCron.Shutdown(0, spWait);
      end;
    lInner.Run;
    Inc(fUtcUs, cSecond);
    Inc(fMonoUs, cSecond);
    lOuter := AddEvent('* * * * * * *');
    lOuter.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lInnerCron.TickAtUtcUs(lInnerDue);
        FreeAndNil(lInnerCron);
        lOuterShutdown := fCron.Shutdown(0, spWait);
        lAfterFree := ObserveRun;
      end;
    lOuter.Run;
    Tick(cSecond);
    Assert.IsTrue(lInnerCron = nil, 'nested scheduler was freed from the outer callback');
    Assert.IsFalse(lInnerShutdown, 'inner callback still running during its shutdown');
    Assert.IsFalse(lOuterShutdown, 'outer callback still running during its shutdown');
    Assert.IsTrue(fCron.Shutdown(cTimeoutMs, spWait), 'outer scheduler drained after callback exit');
    AssertRuns(lOuter, [lOuterDue]);
    AssertRun(lInside, lInner, lInnerDue);
    AssertRun(lAfterFree, lOuter, lOuterDue);
  finally
    lInnerCron.Free;
    Finish;
  end;
end;

end.
