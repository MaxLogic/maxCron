unit TestIntervalTiming;
{$I maxCron.inc}
interface
uses
  {$IFDEF FPC}
  Classes, SyncObjs, SysUtils,
  {$ELSE}
  System.Classes, System.Diagnostics, System.SyncObjs, System.SysUtils,
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.Platform, maxCron.Internal.TimeZone, TestEnvironment, TestVirtualTimer;
type
  [TestFixture]
  TTestIntervalTiming = class
  public
    [TestCase('high','high,10')]
    [TestCase('period','period,10')]
    [TestCase('default','default,40')]
    procedure Accuracy(const aResolution: string; const aMedianBound: Integer);
    [Test] procedure TenSecondPooledThread;
    [Test] procedure FixedDelaySpacingAndOverlap;
    [TestCase('thread-allow', '0,0')]
    [TestCase('thread-skip', '0,1')]
    [TestCase('thread-serialize', '0,2')]
    [TestCase('thread-coalesce', '0,3')]
    [TestCase('task-allow', '1,0')]
    [TestCase('task-skip', '1,1')]
    [TestCase('task-serialize', '1,2')]
    [TestCase('task-coalesce', '1,3')]
    [TestCase('maxasync-allow', '2,0')]
    [TestCase('maxasync-skip', '2,1')]
    [TestCase('maxasync-serialize', '2,2')]
    [TestCase('maxasync-coalesce', '2,3')]
    procedure AsyncOverlapAdmission(const aRoute, aPolicy: Integer);
    [Test] procedure WakeAndDisable;
    [Test] procedure WallJumpsDoNotMoveIntervals;
  end;
implementation

type
  TIntervalSample = record
    EntryMonoUs, EntryUtcUs, DueMonoUs, DueUtcUs, EndMonoUs: Int64;
    HasOccurrence: Boolean;
  end;

procedure CheckGrid(const aMode: TmaxCronInvokeMode; const aPeriodMs, aSlots: Integer; const aJumpUs: Int64;
  const aResolution: string = '');
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFirstError: TObject;
  lSamples: TArray<TIntervalSample>;
  lDueUs, lPeriodUs: Int64;
  lTicks, lSpin, lExceptions: UInt64;
  lCount, i: Integer;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cVirtualStartUtcUs);
  lCron := nil;
  lFirstError := nil;
  try
    try
      SetLength(lSamples, aSlots);
      lCount := 0;
      lPeriodUs := Int64(aPeriodMs) * cCronUsPerMs;
      lCron := TmaxCron.Create(ctPortable);
      if aResolution <> '' then
        AssertVirtualTimerResolution(lCron, aResolution);
      lEvent := lCron.AddInterval('virtual fixed-rate slots', aPeriodMs,
        procedure(aSender: IMaxCronEvent)
        var
          lIndex: Integer;
        begin
          lIndex := TInterlocked.Increment(lCount) - 1;
          if lIndex < Length(lSamples) then
          begin
            lSamples[lIndex].EntryMonoUs := lTimer.MonoUs;
            lSamples[lIndex].EntryUtcUs := lTimer.UtcUs;
            lSamples[lIndex].HasOccurrence :=
              CurrentMaxCronOccurrenceForTests(lSamples[lIndex].DueUtcUs, lSamples[lIndex].DueMonoUs);
          end;
        end);
      lEvent.InvokeMode := aMode;
      lEvent.Run;
      lTimer.Start(lCron);
      for i := 1 to aSlots do
      begin
        lDueUs := cVirtualStartMonoUs + i * lPeriodUs;
        if (aJumpUs <> 0) and (i = 2) then
        begin
          lTimer.RunUntil(lDueUs - lPeriodUs div 2);
          lTimer.JumpWall(aJumpUs);
        end;
        if (aJumpUs <> 0) and (i = 4) then
        begin
          lTimer.RunUntil(lDueUs - lPeriodUs div 2);
          lTimer.JumpWall(-aJumpUs);
        end;
        lTimer.RunUntil(lDueUs - 1);
        Assert.AreEqual(i - 1, lCount, 'No callback before interval slot ' + IntToStr(i));
        lTimer.RunUntil(lDueUs);
        Assert.AreEqual(i, lCount, 'Exactly one callback at interval slot ' + IntToStr(i));
        Assert.IsTrue(lSamples[i - 1].HasOccurrence, 'Interval occurrence missing');
        Assert.AreEqual<Int64>(lDueUs, lSamples[i - 1].DueMonoUs, 'Monotonic interval due instant');
        Assert.AreEqual<Int64>(lDueUs, lSamples[i - 1].EntryMonoUs, 'No interval wake lateness');
        Assert.AreEqual<Int64>(lSamples[i - 1].EntryUtcUs, lSamples[i - 1].DueUtcUs, 'UTC projection');
      end;
      lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
      Assert.IsTrue(lTicks <= UInt64(aSlots + (aSlots * lPeriodUs) div cCronUsPerSecond + 2),
        'Portable timer must use computed deadlines');
      Assert.AreEqual<UInt64>(0, lSpin, 'Timer spin guard hits');
      Assert.AreEqual<UInt64>(0, lExceptions, 'Timer tick exceptions');
      Assert.AreEqual(aSlots, lTimer.TimerAdmissions, 'One timer admission per interval slot');
    except
      lFirstError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    FinishVirtualScenario(lTimer, lCron, lFirstError);
  end;
end;

{$IFDEF MAXCRON_REALTIME_TIMING}
procedure TTestIntervalTiming.Accuracy(const aResolution: string; const aMedianBound: Integer);
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lLock: TCriticalSection;
  lStart, lStartUtcUs, lPhaseOrigin, lNow, lTemp: Int64;
  lValues: array[0..63] of Int64;
  lCount,lBad,i,j: Integer;
  lSavedTimerMode: TTestEnvSnapshot;
  lTicks,lSpin,lExceptions: UInt64;
begin
  lSavedTimerMode := SaveTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION');
  lCron := nil;
  lLock := nil;
  try
    SetTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION', aResolution);
    lLock := TCriticalSection.Create; lCron := TmaxCron.Create(ctPortable);
    lCount := 0; lBad := 0; lStart := 0;
    lEvent := lCron.AddInterval('accuracy',20,
      procedure(aSender: IMaxCronEvent)
      var lAt: Int64;
      begin
        lAt := CronMonotonicNowUs - lPhaseOrigin;
        lLock.Acquire;
        try
          Inc(lCount);
          if lCount>lAt div 20000+1 then Inc(lBad);
          if lCount<=Length(lValues) then lValues[lCount-1] := lAt mod 20000;
        finally lLock.Release; end;
      end);
    lEvent.InvokeMode := imTTask;
    // Measure modulo the installed phase. A callback just before the unrounded
    // start phase would otherwise appear almost a whole period late.
    lStart := CronMonotonicNowUs;
    lStartUtcUs := CronPreciseUtcNowUs;
    lPhaseOrigin := lStart - (lStartUtcUs mod cCronUsPerMs);
    SetMaxCronMonotonicClockHook(function: Int64 begin Result := lStart; end);
    SetMaxCronUtcClockHook(function: Int64 begin Result := lStartUtcUs; end);
    try
      lEvent.Run;
    finally
      SetMaxCronUtcClockHook(nil);
      SetMaxCronMonotonicClockHook(nil);
    end;
    lCron.StartTimerForTests(1000);
    TThread.Sleep(1000); lEvent.Stop;
    Assert.IsTrue(lCron.Shutdown(5000));
    lNow := CronMonotonicNowUs-lStart;
    Assert.AreEqual(0,lBad,'never early');
    Assert.IsTrue((lCount>=45) and (lCount<=51),'20ms count '+IntToStr(lCount)+' duration '+IntToStr(lNow));
    for i := 0 to lCount-2 do
      for j := i+1 to lCount-1 do
        if lValues[i]>lValues[j] then
        begin lTemp := lValues[i]; lValues[i] := lValues[j]; lValues[j] := lTemp; end;
    Assert.IsTrue(lValues[lCount div 2]<=Int64(aMedianBound)*1000,'phase median');
    lCron.GetTimerDiagnosticsForTests(lTicks,lSpin,lExceptions);
    Assert.AreEqual<UInt64>(0,lSpin); Assert.AreEqual<UInt64>(0,lExceptions);
  finally
    lEvent := nil; lCron.Free; lLock.Free;
    RestoreTestEnvironmentVariable(lSavedTimerMode);
  end;
end;

{$ELSE}
procedure TTestIntervalTiming.Accuracy(const aResolution: string; const aMedianBound: Integer);
var
  lSavedTimerMode: TTestEnvSnapshot;
begin
  lSavedTimerMode := SaveTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION');
  try
    SetTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION', aResolution);
    CheckGrid(imTTask, 20, 50, 0, aResolution);
  finally
    RestoreTestEnvironmentVariable(lSavedTimerMode);
  end;
end;
{$ENDIF}

{$IFDEF MAXCRON_REALTIME_TIMING}
procedure TTestIntervalTiming.TenSecondPooledThread;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lCount: Integer;
  lSavedPool: TTestEnvSnapshot;
begin
  lSavedPool := SaveTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL');
  lCron := nil;
  try
    SetTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL', '1');
    lCron := TmaxCron.Create(ctPortable); lCount := 0;
    lEvent := lCron.AddInterval('ten seconds',100,
      procedure(aSender: IMaxCronEvent) begin TInterlocked.Increment(lCount); end);
    lEvent.InvokeMode := imThread; lEvent.Run; lCron.StartTimerForTests(1000);
    TThread.Sleep(10000); lEvent.Stop;
    Assert.IsTrue(lCron.Shutdown(5000));
    // Allow 10 missed starts on a loaded host, and two boundary races; never hide early firing.
    Assert.IsTrue((lCount>=90) and (lCount<=102),'100ms/10s count '+IntToStr(lCount));
  finally
    lEvent := nil; lCron.Free;
    RestoreTestEnvironmentVariable(lSavedPool);
  end;
end;

procedure TTestIntervalTiming.FixedDelaySpacingAndOverlap;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lPreviousEnd,lAt: Int64;
  lCount,lBad,lActive,lMaxActive: Integer;
  lMode: TmaxCronOverlapMode;
begin
  lCron := TmaxCron.Create(ctPortable); lCount := 0; lBad := 0; lPreviousEnd := 0;
  try
    lEvent := lCron.AddInterval('delay',100,
      procedure(aSender: IMaxCronEvent)
      begin
        lAt := CronMonotonicNowUs;
        if (lPreviousEnd<>0) and (lAt-lPreviousEnd<=100000-cCronUsPerMs) then TInterlocked.Increment(lBad);
        TThread.Sleep(50); lPreviousEnd := CronMonotonicNowUs; TInterlocked.Increment(lCount);
      end,ivFixedDelay);
    lEvent.InvokeMode := imTTask; lEvent.Run; lCron.StartTimerForTests(1000);
    TThread.Sleep(700); lEvent.Stop;
    Assert.IsTrue(lCron.Shutdown(5000)); Assert.AreEqual(0,lBad,'fixed delay spacing');
    Assert.IsTrue((lCount>=3) and (lCount<=5),'delay starts');
  finally lEvent := nil; lCron.Free; end;
  for lMode := omAllowOverlap to omSkipIfRunning do
  begin
    lCron := TmaxCron.Create(ctPortable); lActive := 0; lMaxActive := 0; lCount := 0;
    try
      lEvent := lCron.AddInterval('overlap',100,
        procedure(aSender: IMaxCronEvent)
        var lNowActive,lWas: Integer;
        begin
          lNowActive := TInterlocked.Increment(lActive);
          repeat
            lWas := TInterlocked.CompareExchange(lMaxActive,0,0);
            if lWas>=lNowActive then Break;
          until TInterlocked.CompareExchange(lMaxActive,lNowActive,lWas)=lWas;
          TThread.Sleep(250); TInterlocked.Increment(lCount); TInterlocked.Decrement(lActive);
        end);
      lEvent.InvokeMode := imTTask; lEvent.OverlapMode := lMode; lEvent.Run; lCron.StartTimerForTests(1000);
      TThread.Sleep(1000); lEvent.Stop;
      // Shutdown(spWait) covers currently executing callbacks; Free also drains reserved starts.
      lCron.Shutdown(5000);
    finally lEvent := nil; lCron.Free; end;
    if lMode=omAllowOverlap then Assert.IsTrue(lMaxActive>=2,'allow overlap')
    else Assert.AreEqual(1,lMaxActive,'skip overlap');
  end;
end;

{$ELSE}

procedure TTestIntervalTiming.TenSecondPooledThread;
var
  lSavedPool: TTestEnvSnapshot;
begin
  lSavedPool := SaveTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL');
  try
    SetTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL', '1');
    CheckGrid(imThread, 100, 100, 0);
  finally
    RestoreTestEnvironmentVariable(lSavedPool);
  end;
end;

procedure CheckFixedDelay(const aMode: TmaxCronInvokeMode);
const
  cPeriodUs = 100 * cCronUsPerMs;
  cWorkUs = 30 * cCronUsPerMs;
  cSlots = 5;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFirstError: TObject;
  lSamples: array[0..cSlots - 1] of TIntervalSample;
  lDueUs: Int64;
  lCount, i: Integer;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cVirtualStartUtcUs);
  lCron := nil;
  lFirstError := nil;
  try
    try
      lCount := 0;
      lCron := TmaxCron.Create(ctPortable);
      lEvent := lCron.AddInterval('virtual fixed delay', 100,
        procedure(aSender: IMaxCronEvent)
        var
          lIndex: Integer;
        begin
          lIndex := TInterlocked.Increment(lCount) - 1;
          if lIndex < Length(lSamples) then
          begin
            lSamples[lIndex].EntryMonoUs := lTimer.MonoUs;
            lSamples[lIndex].HasOccurrence :=
              CurrentMaxCronOccurrenceForTests(lSamples[lIndex].DueUtcUs, lSamples[lIndex].DueMonoUs);
            lTimer.Advance(cWorkUs);
            lSamples[lIndex].EndMonoUs := lTimer.MonoUs;
          end;
        end, ivFixedDelay);
      lEvent.InvokeMode := aMode;
      lEvent.Run;
      lTimer.Start(lCron);
      lDueUs := cVirtualStartMonoUs + cPeriodUs;
      for i := 0 to cSlots - 1 do
      begin
        lTimer.RunUntil(lDueUs - 1);
        Assert.AreEqual(i, lCount, 'No fixed-delay callback before completion plus delay');
        lTimer.RunUntil(lDueUs);
        Assert.AreEqual(i + 1, lCount, 'Exactly one callback at fixed-delay deadline');
        Assert.IsTrue(lSamples[i].HasOccurrence, 'Fixed-delay occurrence missing');
        Assert.AreEqual<Int64>(lDueUs, lSamples[i].DueMonoUs, 'Fixed-delay monotonic due instant');
        Assert.AreEqual<Int64>(lDueUs, lSamples[i].EntryMonoUs, 'No fixed-delay wake lateness');
        lDueUs := lSamples[i].EndMonoUs + cPeriodUs;
      end;
    except
      lFirstError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    FinishVirtualScenario(lTimer, lCron, lFirstError);
  end;
end;

procedure TTestIntervalTiming.FixedDelaySpacingAndOverlap;
var
  lMode: TmaxCronInvokeMode;
begin
  for lMode in [imTTask, imThread, imMaxAsync, imMainThread] do
    CheckFixedDelay(lMode);
  AsyncOverlapAdmission(1, 0); // task, allow
  AsyncOverlapAdmission(1, 1); // task, skip
end;

{$ENDIF}

procedure TTestIntervalTiming.WakeAndDisable;
const
  cShortMs = 20;
  cShortUs = cShortMs * cCronUsPerMs;
  cChangedUs = 30 * cCronUsPerMs;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFirstError: TObject;
  lCount: Integer;
  lAtUs, lDueUs: Int64;
  lTicks, lSpin, lExceptions: UInt64;

  function NextDeadline(const aPeriodUs: Int64): Int64;
  var
    lUtcMs: Int64;
  begin
    // A calendar pass can leave the clock between milliseconds.
    lUtcMs := CronFloorDiv(lTimer.UtcUs, cCronUsPerMs);
    Result := lTimer.MonoAtUtc(lUtcMs * cCronUsPerMs + aPeriodUs);
  end;

  procedure CheckWake(const aDueUs: Int64; const aExpectedCount: Integer; const aAction: string);
  begin
    lTimer.RunUntil(aDueUs - 1);
    Assert.AreEqual(aExpectedCount - 1, lCount, aAction + ' fired early');
    lTimer.RunUntil(aDueUs);
    Assert.AreEqual(aExpectedCount, lCount, aAction + ' wake');
    Assert.AreEqual<Int64>(aDueUs, lAtUs, aAction + ' callback deadline');
    // Consume the wake from rearming the next interval before another operation.
    lTimer.RunUntil(lTimer.MonoUs);
  end;

  procedure CheckCancellation(const aPeriodUs: Int64; const aExpectedCount: Integer;
    const aAction: string);
  var
    lBefore, lAfter, lIgnoredSpin, lIgnoredExceptions: UInt64;
  begin
    lTimer.RunUntil(lTimer.MonoUs);
    Assert.IsTrue(lTimer.ParkDeadlineUs > lDueUs, aAction + ' must cancel the armed interval wake');
    lTimer.RunUntil(lDueUs + 2 * aPeriodUs);
    lCron.GetTimerDiagnosticsForTests(lBefore, lIgnoredSpin, lIgnoredExceptions);
    // Expire the independent calendar wait to exercise dispatch after cancellation.
    lTimer.Step;
    lCron.GetTimerDiagnosticsForTests(lAfter, lIgnoredSpin, lIgnoredExceptions);
    Assert.IsTrue(lAfter > lBefore, aAction + ' must be checked on a later timer pass');
    Assert.AreEqual(aExpectedCount, lCount, aAction + ' must prevent further callbacks');
  end;

begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cVirtualStartUtcUs);
  lCron := nil;
  lFirstError := nil;
  try
    try
      lCount := 0;
      lAtUs := 0;
      lCron := TmaxCron.Create(ctPortable);
      lCron.DefaultInvokeMode := imTTask;
      lTimer.Start(lCron);
      lTimer.RunUntil(lTimer.MonoUs);
      lDueUs := NextDeadline(cShortUs);
      Assert.IsTrue(lTimer.ParkDeadlineUs > lDueUs, 'Timer parked on its calendar wait');

      lEvent := lCron.AddInterval('wake', cShortMs,
        procedure(aSender: IMaxCronEvent)
        begin
          lAtUs := lTimer.MonoUs;
          Inc(lCount);
        end);
      lEvent.Run;
      CheckWake(lDueUs, 1, 'Add/Run');

      lDueUs := lTimer.MonoUs + cShortUs;
      Assert.AreEqual<Int64>(lDueUs, lTimer.ParkDeadlineUs, 'Armed interval wake before Stop');
      lEvent.Stop;
      CheckCancellation(cShortUs, 1, 'Stop');

      lEvent.EventPlan := '@every 10s';
      lEvent.Run;
      lTimer.RunUntil(lTimer.MonoUs);
      lDueUs := NextDeadline(cChangedUs);
      Assert.IsTrue(lTimer.ParkDeadlineUs > lDueUs, 'Old wait extends past the new deadline');
      lEvent.EventPlan := '@every 30ms';
      CheckWake(lDueUs, 2, 'EventPlan');

      lDueUs := lTimer.MonoUs + cChangedUs;
      Assert.AreEqual<Int64>(lDueUs, lTimer.ParkDeadlineUs, 'Armed interval wake before Disable');
      lEvent.Enabled := False;
      CheckCancellation(cChangedUs, 2, 'Disable');

      lDueUs := NextDeadline(cChangedUs);
      Assert.IsTrue(lTimer.ParkDeadlineUs > lDueUs, 'Timer parked before Enable');
      lEvent.Enabled := True;
      CheckWake(lDueUs, 3, 'Enabled');

      lDueUs := lTimer.MonoUs + cChangedUs;
      Assert.AreEqual<Int64>(lDueUs, lTimer.ParkDeadlineUs, 'Armed interval wake before Delete');
      Assert.IsTrue(lCron.Delete(lEvent), 'Delete returns success');
      CheckCancellation(cChangedUs, 3, 'Delete');

      Assert.AreEqual(3, lTimer.TimerAdmissions, 'One timer admission per expected wake');
      lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
      Assert.AreEqual<UInt64>(0, lSpin, 'Timer spin guard hits');
      Assert.AreEqual<UInt64>(0, lExceptions, 'Timer tick exceptions');
    except
      lFirstError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    FinishVirtualScenario(lTimer, lCron, lFirstError);
  end;
end;

procedure TTestIntervalTiming.AsyncOverlapAdmission(const aRoute, aPolicy: Integer);
const
  cSlotMs = 100;
  cSlotUs = cSlotMs * cCronUsPerMs;
  cRoutes: array[0..2] of TmaxCronInvokeMode = (imThread, imTTask, imMaxAsync);
  cPolicies: array[0..3] of TmaxCronOverlapMode =
    (omAllowOverlap, omSkipIfRunning, omSerialize, omSerializeCoalesce);
  cExpectedLaunches: array[0..3] of Integer = (3, 1, 1, 1);
  cExpectedPending: array[0..3] of Integer = (0, 0, 2, 1);
  cExpectedTotal: array[0..3] of Integer = (3, 1, 3, 2);
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFirst, lAllStarted, lRelease, lFinished: TEvent;
  lLock: TCriticalSection;
  lTimer: TVirtualTimer;
  lFirstError: TObject;
  lLaunches, lPending, lStarted, lEnded, lActive, lPeak, lTimedOut: Integer;
  lSlots: array[1..3] of Int64;
  lInvokeMode: TmaxCronInvokeMode;
  i: Integer;
begin
  lCron := nil;
  lFirst := nil;
  lAllStarted := nil;
  lRelease := nil;
  lFinished := nil;
  lLock := nil;
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cVirtualStartUtcUs);
  lFirstError := nil;
  lLaunches := 0;
  lPending := 0;
  lStarted := 0;
  lEnded := 0;
  lActive := 0;
  lPeak := 0;
  lTimedOut := 0;
  lInvokeMode := cRoutes[aRoute];
  try
    try
      lFirst := TEvent.Create(nil, True, False, '');
      lTimer.Own(lFirst);
      lAllStarted := TEvent.Create(nil, True, False, '');
      lTimer.Own(lAllStarted);
      lRelease := TEvent.Create(nil, True, False, '');
      lTimer.Own(lRelease);
      lTimer.AddHold(lRelease);
      lFinished := TEvent.Create(nil, True, False, '');
      lTimer.Own(lFinished);
      lLock := TCriticalSection.Create;
      lTimer.Own(lLock);
      SetMaxCronBeforeDispatchHook(
        procedure(const aMode: TmaxCronInvokeMode)
        begin
          // imMaxAsync may make an additional fallback attempt using imTTask.
          if aMode = lInvokeMode then
            TInterlocked.Increment(lLaunches);
        end);
      lTimer.SetScenarioAdmissionHook(
        procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
        begin
          if aPoint = cCronBeforePendingPublishForTests then
            TInterlocked.Increment(lPending);
        end);
      lCron := TmaxCron.Create(ctPortable);
      lEvent := lCron.AddInterval('async overlap slots', cSlotMs,
        procedure(aSender: IMaxCronEvent)
        var
          lUtcUs, lDueUs: Int64;
        begin
          if not CurrentMaxCronOccurrenceForTests(lUtcUs, lDueUs) then
            lDueUs := 0;
          lLock.Acquire;
          try
            Inc(lStarted);
            Inc(lActive);
            if lActive > lPeak then
              lPeak := lActive;
            if lStarted <= Length(lSlots) then
              lSlots[lStarted] := lDueUs;
            if lStarted = 1 then
              lFirst.SetEvent;
            if lStarted = cExpectedLaunches[aPolicy] then
              lAllStarted.SetEvent;
          finally
            lLock.Release;
          end;
          if lRelease.WaitFor(cVirtualWatchdogMs) <> wrSignaled then
            TInterlocked.Increment(lTimedOut);
          lLock.Acquire;
          try
            Dec(lActive);
            Inc(lEnded);
            if lEnded = cExpectedTotal[aPolicy] then
              lFinished.SetEvent;
          finally
            lLock.Release;
          end;
        end);
      lEvent.InvokeMode := lInvokeMode;
      lEvent.OverlapMode := cPolicies[aPolicy];
      lEvent.Run;
      lTimer.Start(lCron);
      lTimer.RunUntil(cVirtualStartMonoUs + cSlotUs, vsAdmission);
      Assert.IsTrue(lFirst.WaitFor(cVirtualWatchdogMs) = wrSignaled, 'First async callback did not start');
      for i := 2 to 3 do
        lTimer.RunUntil(cVirtualStartMonoUs + i * Int64(cSlotUs), vsAdmission);
      // Launch and queue publication happen during the timer pass. An extra
      // admission fails here even if its worker has not been scheduled yet.
      Assert.AreEqual(cExpectedLaunches[aPolicy], TInterlocked.CompareExchange(lLaunches, 0, 0), 'Async launches before release');
      Assert.AreEqual(cExpectedPending[aPolicy], TInterlocked.CompareExchange(lPending, 0, 0), 'Async followers queued before release');
      Assert.IsTrue(lAllStarted.WaitFor(cVirtualWatchdogMs) = wrSignaled, 'Admitted async callbacks did not start');
      lLock.Acquire;
      try
        Assert.AreEqual(cExpectedLaunches[aPolicy], lStarted, 'Async callbacks started before release');
        Assert.AreEqual(cExpectedLaunches[aPolicy], lActive, 'Concurrent async callbacks before release');
      finally
        lLock.Release;
      end;
      lRelease.SetEvent;
      Assert.IsTrue(lFinished.WaitFor(cVirtualWatchdogMs) = wrSignaled, 'Expected async callbacks did not finish');
      lTimer.Settle(vsAll);
      Assert.AreEqual(0, TInterlocked.CompareExchange(lTimedOut, 0, 0), 'Async callback release watchdog');
      Assert.AreEqual(cExpectedTotal[aPolicy], lStarted, 'Final async callback count');
      Assert.AreEqual(cExpectedTotal[aPolicy], lEnded, 'Final async completion count');
      Assert.AreEqual(cExpectedLaunches[aPolicy], lPeak, 'Peak async concurrency');
      Assert.AreEqual<Int64>(cVirtualStartMonoUs + cSlotUs, lSlots[1], 'First async slot');
      case cPolicies[aPolicy] of
        omAllowOverlap:
          begin
            // These two workers can start in either order.
            Assert.IsTrue(
              ((lSlots[2] = cVirtualStartMonoUs + 2 * cSlotUs) and (lSlots[3] = cVirtualStartMonoUs + 3 * cSlotUs)) or
              ((lSlots[2] = cVirtualStartMonoUs + 3 * cSlotUs) and (lSlots[3] = cVirtualStartMonoUs + 2 * cSlotUs)),
              'Allow overlap must deliver both remaining slots');
          end;
        omSerialize:
          begin
            Assert.AreEqual<Int64>(cVirtualStartMonoUs + 2 * cSlotUs, lSlots[2], 'First serialized follower');
            Assert.AreEqual<Int64>(cVirtualStartMonoUs + 3 * cSlotUs, lSlots[3], 'Second serialized follower');
          end;
        omSerializeCoalesce:
          Assert.AreEqual<Int64>(cVirtualStartMonoUs + 3 * cSlotUs, lSlots[2], 'Coalescing keeps the newest slot');
      end;
    except
      lFirstError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    FinishVirtualScenario(lTimer, lCron, lFirstError);
  end;
end;

procedure TTestIntervalTiming.WallJumpsDoNotMoveIntervals;
const
  cHourUs = Int64(3600) * cCronUsPerSecond;
begin
  CheckGrid(imTTask, 50, 6, cHourUs);
  CheckGrid(imTTask, 50, 6, -cHourUs);
end;

end.
