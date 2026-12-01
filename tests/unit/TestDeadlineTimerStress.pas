unit TestDeadlineTimerStress;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, SysUtils, System.Diagnostics,
    {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  SyncObjs,
  {$ELSE}
  System.Classes, System.Diagnostics, System.SyncObjs, System.SysUtils,
  {$ENDIF}
  AutoFree, DUnitX.TestFramework,
  maxCron, maxCron.Internal.Platform, TestRestartCatchUp;

type
  [TestFixture]
  TTestDeadlineTimerStress = class
  public
    [Test] procedure ShutdownAndLifetime;
    [Test] procedure IntervalLifetime;
    {$IFDEF MAXCRON_REALTIME_TIMING}
    [Test] procedure IntervalLifetimeRealTime;
    {$ENDIF}
    [Test] procedure RestoreBinderBeforePortableDispatch;
  end;

implementation

procedure TTestDeadlineTimerStress.RestoreBinderBeforePortableDispatch;
var
  lCron: TmaxCron;
  lStore: IMaxCronScheduleStore;
  lState: TMaxCronPersistedEvent;
  lFired: TEvent;
  lBound, lUnbound: Integer;
begin
  lStore := TRestartStore.Create;
  lState := Default(TMaxCronPersistedEvent);
  lState.Name := 'portable restore';
  lState.EventPlan := '* * * * * * * 0';
  lState.Enabled := True;
  lState.TimeZoneId := 'UTC';
  lState.Dialect := cdMaxCron;
  lState.InvokeMode := imThread;
  lState.CompletedThrough := CronInstantUsToDateTime(CronPreciseUtcNowUs - 2000000);
  lStore.Save([lState]);
  lFired := TEvent.Create(nil, True, False, '');
  lBound := 0; lUnbound := 0;
  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.ScheduleStore := lStore;
    lCron.StartTimerForTests(1);
    lCron.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aSaved: TMaxCronPersistedEvent)
      begin
        Assert.IsFalse(aEvent.Enabled, 'binder runs before enabling');
        aEvent.OnScheduleProc := procedure(aSender: IMaxCronEvent)
          begin
            if TInterlocked.CompareExchange(lBound, 0, 0) <> 1 then TInterlocked.Increment(lUnbound);
            lFired.SetEvent;
          end;
        TInterlocked.Exchange(lBound, 1);
      end);
    Assert.IsTrue(lFired.WaitFor(3000) = wrSignaled, 'real portable timer dispatched bound callback');
    Assert.IsTrue(lCron.Shutdown(3000, spWait));
    Assert.AreEqual(0, lUnbound);
  finally
    lCron.Free;
    lFired.Free;
  end;
end;

procedure TTestDeadlineTimerStress.ShutdownAndLifetime;
var
  g: TGarbos;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lEntered, lRelease: TEvent;
  lTicks, lAfter, lSpin, lExceptions: UInt64;
  lStartedUs, lWallUs: Int64;
  lReads, lCallbacks: Integer;
  i: Integer;
  lWatch: TStopwatch;
begin
  GC(lEntered, TEvent.Create(nil, True, False, ''), g);
  GC(lRelease, TEvent.Create(nil, True, False, ''), g);
  lWallUs := 4000000000000000;
  lCron := nil;
  for i := 1 to 200 do
  begin
    lReads := 0;
    lCallbacks := 0;
    lEntered.ResetEvent;
    lRelease.ResetEvent;
    // Provider read 1 sees the next pass due. Read 2 is inside DoTick after
    // TimerTimer's shutdown guard, before DoTickAt's guard. Stop does not join it.
    SetMaxCronWallClockHook(function: Int64
      begin
        Result := lWallUs;
        if TThread.CurrentThread.ThreadID <> MainThreadID then
        begin
          Result := lWallUs + 1000000;
          if TInterlocked.Increment(lReads) = 2 then
          begin
            lEntered.SetEvent;
            if lRelease.WaitFor(2000) <> wrSignaled then
              raise Exception.Create('Shutdown fixture release timeout');
          end;
        end;
      end);
    lStartedUs := CronMonotonicNowUs;
    try
      lCron := TmaxCron.Create(ctPortable);
      lEvent := lCron.Add('lifetime', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent) begin TInterlocked.Increment(lCallbacks); end);
      lEvent.InvokeMode := imThread;
      lEvent.Run;
      lCron.StartTimerForTests(1);
      Assert.AreEqual<TWaitResult>(wrSignaled, lEntered.WaitFor(2000), 'In-flight tick entered');
      Assert.IsTrue(lCron.Shutdown(2000), 'Shutdown returns while tick is held');
      lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
      Assert.AreEqual<UInt64>(0, lTicks, 'Held tick has not completed');
      lRelease.SetEvent;
      // Synchronize the observation with completion accounting, rather than
      // assuming the non-joining Stop has already accounted for the held tick.
      lWatch := TStopwatch.StartNew;
      repeat
        lCron.GetTimerDiagnosticsForTests(lAfter, lSpin, lExceptions);
        if lAfter = lTicks + 1 then
          Break;
        TThread.Sleep(1);
      until lWatch.ElapsedMilliseconds >= 2000;
      Assert.AreEqual<UInt64>(lTicks + 1, lAfter, 'Exactly the already-entered tick completes');
      lEvent.Stop;
      lEvent.EventPlan := '*/2 * * * * * * 0';
      lEvent.Run;
      lCron.TickAtUs(lWallUs + 10000000);
      TThread.Sleep(1);
      lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
      Assert.AreEqual<UInt64>(lAfter, lTicks, 'No new ticks after held tick completion');
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCallbacks, 0, 0), 'No callback after shutdown');
      Assert.AreEqual<UInt64>(0, lSpin);
      Assert.AreEqual<UInt64>(0, lExceptions);
    finally
      lRelease.SetEvent;
      lEvent := nil;
      lCron.Free;
      lCron := nil;
      SetMaxCronWallClockHook(nil);
    end;
    Assert.IsTrue(CronMonotonicNowUs - lStartedUs < 2000000, 'Bounded join');
  end;
  Writeln('R1-02: 200 barrier-held in-flight ticks, completion +1, no new ticks/callbacks, bounded joins');
end;

const
  cShutdownTimeoutMs = 2000;
  cLifetimeWatchdogMs = 30000;
  cLifetimeStartMonoUs = Int64(10000000);
  cLifetimeStartUtcUs = Int64(4000000000001000);

type
  TIntervalLifetimeTimer = class
  private
    fParked, fResume, fWaitResult, fTickHeld, fReleaseTick: TEvent;
    fMonoUs: Int64;
    fClosing, fHoldTick: Integer;
    fElapsed, fStarted, fJoined: Boolean;
    function OnWait(const aDelayUs: Int64; const aTakeWake: TCronTestTakeWake;
      out aWoken: Boolean): Boolean;
    procedure OnTerminate(aSender: TObject);
    function ReadWallUs: Int64;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Start(const aCron: TmaxCron);
    procedure BeginPass;
    procedure WaitParked;
    procedure HoldNextPass;
    procedure ReleaseHeldTick;
    procedure ReleaseWait(const aPhase: Integer);
    procedure Finish;
    property Joined: Boolean read fJoined;
  end;

constructor TIntervalLifetimeTimer.Create;
begin
  inherited Create;
  fMonoUs := cLifetimeStartMonoUs;
  fParked := TEvent.Create(nil, False, False, '');
  fResume := TEvent.Create(nil, False, False, '');
  fWaitResult := TEvent.Create(nil, False, False, '');
  fTickHeld := TEvent.Create(nil, False, False, '');
  fReleaseTick := TEvent.Create(nil, True, False, '');
  SetMaxCronMonotonicClockHook(
    function: Int64 begin Result := TInterlocked.Read(fMonoUs); end);
  SetMaxCronUtcClockHook(
    function: Int64 begin Result := cLifetimeStartUtcUs + TInterlocked.Read(fMonoUs) - cLifetimeStartMonoUs; end);
  SetMaxCronWallClockHook(ReadWallUs);
end;

destructor TIntervalLifetimeTimer.Destroy;
begin
  fReleaseTick.Free;
  fTickHeld.Free;
  fWaitResult.Free;
  fResume.Free;
  fParked.Free;
  inherited;
end;

function TIntervalLifetimeTimer.OnWait(const aDelayUs: Int64; const aTakeWake: TCronTestTakeWake;
  out aWoken: Boolean): Boolean;
begin
  aWoken := False;
  if TInterlocked.CompareExchange(fClosing, 0, 0) <> 0 then
    Exit(False);

  // The portable thread synchronizes OnTerminate before the join returns.
  TThread.CurrentThread.OnTerminate := OnTerminate;
  fParked.SetEvent;
  if fResume.WaitFor(cLifetimeWatchdogMs) <> wrSignaled then
    raise Exception.Create('Interval lifetime wait was not released');
  if TInterlocked.CompareExchange(fClosing, 0, 0) <> 0 then
    Exit(False);

  aWoken := aTakeWake();
  fElapsed := not aWoken;
  if fElapsed then
    TInterlocked.Add(fMonoUs, aDelayUs);
  fWaitResult.SetEvent;
  Result := True;
end;

procedure TIntervalLifetimeTimer.OnTerminate(aSender: TObject);
begin
  fJoined := True;
end;

function TIntervalLifetimeTimer.ReadWallUs: Int64;
begin
  // With the UTC hook installed, DoTick is the first timer-side wall read
  // after a wait. Hold it after the timer's and DoTick's shutdown checks.
  if (TThread.CurrentThread.ThreadID <> MainThreadID) and
    (TInterlocked.Exchange(fHoldTick, 0) <> 0) then
  begin
    fTickHeld.SetEvent;
    if fReleaseTick.WaitFor(cLifetimeWatchdogMs) <> wrSignaled then
      raise Exception.Create('Interval lifetime tick was not released');
  end;
  Result := cLifetimeStartUtcUs + TInterlocked.Read(fMonoUs) - cLifetimeStartMonoUs;
end;

procedure TIntervalLifetimeTimer.Start(const aCron: TmaxCron);
begin
  aCron.SetTimerWaitHookForTests(OnWait);
  SetMaxCronDestroyDrainHook(ReleaseWait);
  fStarted := True;
  aCron.StartTimerForTests(1000);
  WaitParked;
end;

procedure TIntervalLifetimeTimer.BeginPass;
var
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  repeat
    fResume.SetEvent;
    Assert.IsTrue(fWaitResult.WaitFor(cLifetimeWatchdogMs) = wrSignaled, 'Portable timer resumed');
    if fElapsed then
      Exit;
    WaitParked;
  until lWatch.ElapsedMilliseconds >= cLifetimeWatchdogMs;
  Assert.Fail('Portable timer did not reach an elapsed wait');
end;

procedure TIntervalLifetimeTimer.WaitParked;
begin
  Assert.IsTrue(fParked.WaitFor(cLifetimeWatchdogMs) = wrSignaled, 'Portable timer parked');
end;

procedure TIntervalLifetimeTimer.HoldNextPass;
begin
  TInterlocked.Exchange(fHoldTick, 1);
  BeginPass;
  Assert.IsTrue(fTickHeld.WaitFor(cLifetimeWatchdogMs) = wrSignaled, 'Due interval pass entered DoTick');
end;

procedure TIntervalLifetimeTimer.ReleaseHeldTick;
begin
  fReleaseTick.SetEvent;
end;

procedure TIntervalLifetimeTimer.ReleaseWait(const aPhase: Integer);
begin
  if aPhase = 1 then
  begin
    TInterlocked.Exchange(fClosing, 1);
    fResume.SetEvent;
    ReleaseHeldTick;
  end;
end;

procedure TIntervalLifetimeTimer.Finish;
begin
  SetMaxCronDestroyDrainHook(nil);
  SetMaxCronWallClockHook(nil);
  SetMaxCronUtcClockHook(nil);
  SetMaxCronMonotonicClockHook(nil);
  // Keep the wait events and OnTerminate target alive if the timer escaped Free.
  if not fStarted or fJoined then
    Free;
end;

procedure CheckIntervalLifetimeJoin;
var
  lTimer: TIntervalLifetimeTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  lTimer := TIntervalLifetimeTimer.Create;
  try
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('interval lifetime', 1,
        procedure(aSender: IMaxCronEvent) begin end);
      lEvent.InvokeMode := imTTask;
      lEvent.Run;
      lTimer.Start(lCron);
    finally
      lEvent := nil;
      lCron.Free;
    end;
    Assert.IsTrue(lTimer.Joined, 'Free returned before the portable timer terminated');
    Assert.IsTrue(lWatch.ElapsedMilliseconds < cLifetimeWatchdogMs, 'Interval lifetime join watchdog expired');
  finally
    lTimer.Finish;
  end;
end;

procedure SettleIntervalLifetimeCallbacks(const aCron: TmaxCron);
var
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  while GetMaxCronLiveExecutionsForTests(aCron) <> 0 do
  begin
    Assert.IsTrue(lWatch.ElapsedMilliseconds < cLifetimeWatchdogMs, 'Interval callbacks settled');
    CheckSynchronize(1);
  end;
end;

procedure TTestDeadlineTimerStress.IntervalLifetime;
var
  lTimer: TIntervalLifetimeTimer;
  lCron: TmaxCron;
  lEvent, lProbe: IMaxCronEvent;
  lTicks, lSpin, lExceptions: UInt64;
  i, lCount, lProbeCount: Integer;
begin
  for i := 1 to 200 do
    CheckIntervalLifetimeJoin;

  lCount := 0;
  lProbeCount := 0;
  lTimer := TIntervalLifetimeTimer.Create;
  try
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('delete self', 1,
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCount);
          lCron.Delete(aSender);
        end, ivFixedDelay);
      lEvent.InvokeMode := imTTask;
      lEvent.Run;
      lTimer.Start(lCron);
      // Give the original deadline and a possible fixed-delay rearm a pass.
      for i := 1 to 2 do
      begin
        lTimer.BeginPass;
        lTimer.WaitParked;
        SettleIntervalLifetimeCallbacks(lCron);
      end;
      Assert.AreEqual(1, lCount, 'Self-deleting fixed-delay interval fired once');
      Assert.AreEqual<NativeInt>(0, Length(lCron.Snapshot));
      Assert.AreEqual<TDateTime>(0, lEvent.NextSchedule);

      // Leave a different enabled interval due in an in-flight timer pass.
      lProbe := lCron.AddInterval('shutdown probe', 1,
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lProbeCount);
        end);
      lProbe.InvokeMode := imTTask;
      lProbe.Run;
      lTimer.HoldNextPass;
      Assert.AreEqual(0, lProbeCount, 'Due pass is held before callback dispatch');
      Assert.IsTrue(lCron.Shutdown(cShutdownTimeoutMs, spWait));
      lEvent.EventPlan := '@every 2ms';
      lEvent.Run;
      lEvent.Enabled := False;
      lTimer.ReleaseHeldTick;
      lTimer.WaitParked;
      SettleIntervalLifetimeCallbacks(lCron);
      Assert.AreEqual(0, lProbeCount, 'No callback from the due pass after Shutdown');
      Assert.AreEqual(1, lCount, 'No callback from the deleted event after Shutdown');
      lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
      Assert.AreEqual<UInt64>(0, lSpin);
      Assert.AreEqual<UInt64>(0, lExceptions);
    finally
      lTimer.ReleaseHeldTick;
      lEvent := nil;
      lProbe := nil;
      lCron.Free;
    end;
  finally
    lTimer.Finish;
  end;
end;

{$IFDEF MAXCRON_REALTIME_TIMING}
procedure TTestDeadlineTimerStress.IntervalLifetimeRealTime;
const
  cJoinBoundUs = 2000000;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStartUs: Int64;
  lSeed: UInt64;
  i: Integer;
begin
  lSeed := 20261115;
  for i := 1 to 200 do
  begin
    lStartUs := CronMonotonicNowUs;
    lCron := TmaxCron.Create(ctPortable);
    try
      lEvent := lCron.AddInterval('interval lifetime', 1,
        procedure(aSender: IMaxCronEvent) begin end);
      lEvent.InvokeMode := imTTask;
      lEvent.Run;
      lCron.StartTimerForTests(1);
      lSeed := (lSeed * 1664525 + 1013904223) and $FFFFFFFF;
      TThread.Sleep(Cardinal(lSeed mod 6));
    finally
      lEvent := nil;
      lCron.Free;
    end;
    Assert.IsTrue(CronMonotonicNowUs - lStartUs < cJoinBoundUs, 'interval lifetime bounded join');
  end;
end;
{$ENDIF}

end.
