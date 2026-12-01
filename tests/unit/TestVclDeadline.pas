unit TestVclDeadline;

{$IF Defined(MAXCRON_TESTS) and not Defined(MAXCRON_REALTIME_TIMING)}
  {$DEFINE CRON_VCL_VIRTUAL_TIME}
{$IFEND}

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestVclDeadline = class
  public
    [Test] procedure AlignedMainThread;
    [Test] procedure IntervalMainThread;
    [Test] procedure BlockedMainThreadDoesNotSpin;
  end;

implementation

uses
  System.Classes,
  {$IFDEF CRON_VCL_VIRTUAL_TIME}
  System.SyncObjs,
  {$ELSE}
  System.DateUtils, System.Diagnostics,
  {$ENDIF}
  System.SysUtils,
  Winapi.Windows,
  Vcl.Forms,
  maxCron, maxCron.Internal.Platform
  {$IFDEF CRON_VCL_VIRTUAL_TIME}
  , maxCron.Internal.TimeZone, maxCron.Plan, TestVirtualTimer
  {$ENDIF};

{$IFDEF CRON_VCL_VIRTUAL_TIME}

const
  cStartUtcUs = cVirtualStartUtcUs + 499000;
  cFirstDueUtcUs = cStartUtcUs + cCronUsPerSecond div 2;
  cIntervalMs = 50;
  cIntervalUs = cIntervalMs * cCronUsPerMs;
  cIntervalSlots = 20;

procedure PumpVcl;
begin
  Application.ProcessMessages;
end;

procedure AssertTickWaitsForPump(const aCron: TmaxCron; const aTimer: TVirtualTimer;
  const aBeforeDueUs: Int64; var aCount: Integer);
var
  lTicksBefore, lSpinBefore, lErrorsBefore: UInt64;
  lTicks, lSpin, lErrors: UInt64;
  lBefore: Integer;
begin
  lBefore := TInterlocked.CompareExchange(aCount, 0, 0);
  aTimer.RunUntil(aBeforeDueUs);
  Assert.AreEqual(lBefore, TInterlocked.CompareExchange(aCount, 0, 0), 'No callback before the due tick');
  aCron.GetTimerDiagnosticsForTests(lTicksBefore, lSpinBefore, lErrorsBefore);
  aTimer.StepWithoutPumping;
  aCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lErrors);
  Assert.AreEqual(lBefore, TInterlocked.CompareExchange(aCount, 0, 0), 'No callback without the VCL pump');
  Assert.AreEqual<UInt64>(lTicksBefore + 1, lTicks, 'Only the due tick may run before the timer waits');
  Assert.AreEqual<UInt64>(lSpinBefore, lSpin, 'No spin guard hit with a tick queued');
  Assert.AreEqual<UInt64>(lErrorsBefore, lErrors, 'No timer exception with a tick queued');
  Assert.AreEqual<Int64>(cCronUsPerSecond, aTimer.ParkDeadlineUs - aTimer.MonoUs,
    'The queued tick leaves the timer in its full idle wait');

  aTimer.Settle(vsAll);
  Assert.AreEqual(lBefore + 1, TInterlocked.CompareExchange(aCount, 0, 0),
    'The VCL pump delivers the queued tick once');
end;

procedure TTestVclDeadline.AlignedMainThread;
var
  lCron: TmaxCron;
  lTimer: TVirtualTimer;
  lEvent: IMaxCronEvent;
  lFirstError: TObject;
  lDueMonoUs, lDueWallUs, lScheduledUtcUs, lScheduledMonoUs, lEntryUtcUs, lLastExecutionUs: Int64;
  lThreadId: Cardinal;
  lCount: Integer;
  lHasOccurrence: Boolean;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cStartUtcUs);
  lCron := nil;
  lFirstError := nil;
  lCount := 0;
  lThreadId := 0;
  lScheduledUtcUs := 0;
  lEntryUtcUs := 0;
  lLastExecutionUs := 0;
  lHasOccurrence := False;
  try
    try
      lCron := TmaxCron.Create(ctVcl);
      lEvent := lCron.Add('aligned-vcl', '* * * * * * * 1',
        procedure(aSender: IMaxCronEvent)
        begin
          lThreadId := GetCurrentThreadId;
          lEntryUtcUs := lTimer.UtcUs;
          lLastExecutionUs := CronDateTimeToInstantUs(aSender.LastExecution);
          lHasOccurrence := CurrentMaxCronOccurrenceForTests(lScheduledUtcUs, lScheduledMonoUs);
          TInterlocked.Increment(lCount);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.Run;
      lTimer.Start(lCron, PumpVcl);
      lDueMonoUs := lTimer.MonoAtUtc(cFirstDueUtcUs);
      lTimer.RunUntil(lDueMonoUs - 1);
      Assert.AreEqual(0, TInterlocked.CompareExchange(lCount, 0, 0), 'No callback before the due second');
      lTimer.RunUntil(lDueMonoUs + cCronUsPerMs - 1);
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCount, 0, 0), 'One callback in the due second');
      Assert.AreEqual<Cardinal>(MainThreadID, lThreadId, 'Aligned callback on the VCL main thread');
      Assert.IsTrue(lHasOccurrence, 'Aligned callback has a scheduled occurrence');
      Assert.AreEqual<Int64>(cFirstDueUtcUs, lScheduledUtcUs, 'Aligned occurrence UTC');
      lDueWallUs := cFirstDueUtcUs + CronSystemZoneRules.GetPeriod(
        CronFloorDiv(cFirstDueUtcUs, cCronUsPerMs)).OffsetMs * cCronUsPerMs;
      Assert.AreEqual<Int64>(lDueWallUs, lLastExecutionUs, 'LastExecution is the scheduled local instant');
      Assert.IsTrue((lEntryUtcUs >= cFirstDueUtcUs) and (lEntryUtcUs - cFirstDueUtcUs < cCronUsPerMs),
        'Aligned callback must enter in the first millisecond of the due second');
      lTimer.RunUntil(lDueMonoUs + 2 * cCronUsPerSecond);
      Assert.AreEqual(1, TInterlocked.CompareExchange(lCount, 0, 0), 'Aligned execution limit');
      Assert.AreEqual(1, lTimer.TimerAdmissions, 'One admission inside the VCL pump');
    except
      lFirstError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    FinishVirtualScenario(lTimer, lCron, lFirstError);
  end;
end;

procedure TTestVclDeadline.BlockedMainThreadDoesNotSpin;
var
  lCron: TmaxCron;
  lTimer: TVirtualTimer;
  lEvent: IMaxCronEvent;
  lFirstError: TObject;
  lCount: Integer;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cStartUtcUs);
  lCron := nil;
  lFirstError := nil;
  lCount := 0;
  try
    try
      lCron := TmaxCron.Create(ctVcl);
      lEvent := lCron.Add('blocked-vcl', '* * * * * * * 0',
        procedure(aSender: IMaxCronEvent)
        begin
          TInterlocked.Increment(lCount);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.Run;
      lTimer.Start(lCron, PumpVcl);
      AssertTickWaitsForPump(lCron, lTimer, lTimer.MonoAtUtc(cFirstDueUtcUs) - 1, lCount);
      Assert.AreEqual(1, lTimer.TimerAdmissions, 'One admission inside the VCL pump');
    except
      lFirstError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    FinishVirtualScenario(lTimer, lCron, lFirstError);
  end;
end;

procedure TTestVclDeadline.IntervalMainThread;
var
  lCron: TmaxCron;
  lTimer: TVirtualTimer;
  lEvent: IMaxCronEvent;
  lFirstError: TObject;
  lCount, lBadThread: Integer;
  lDueUs, lEntryUs: Int64;
  i: Integer;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cStartUtcUs);
  lCron := nil;
  lFirstError := nil;
  lCount := 0;
  lBadThread := 0;
  lEntryUs := 0;
  try
    try
      lCron := TmaxCron.Create(ctVcl);
      lEvent := lCron.AddInterval('interval vcl', cIntervalMs,
        procedure(aSender: IMaxCronEvent)
        begin
          if GetCurrentThreadId <> MainThreadID then
            TInterlocked.Exchange(lBadThread, 1);
          TInterlocked.Exchange(lEntryUs, lTimer.MonoUs);
          TInterlocked.Increment(lCount);
        end);
      lEvent.InvokeMode := imMainThread;
      lEvent.Run;
      lTimer.Start(lCron, PumpVcl);
      for i := 1 to cIntervalSlots do
      begin
        lDueUs := cVirtualStartMonoUs + i * cIntervalUs;
        lTimer.RunUntil(lDueUs - 1);
        Assert.AreEqual(i - 1, TInterlocked.CompareExchange(lCount, 0, 0), 'No early interval callback');
        lTimer.RunUntil(lDueUs);
        Assert.AreEqual(i, TInterlocked.CompareExchange(lCount, 0, 0), 'Exactly one callback per interval slot');
        Assert.AreEqual<Int64>(lDueUs, TInterlocked.Read(lEntryUs), 'Interval callback deadline');
      end;
      lEvent.Stop;
      lEvent.Run;
      AssertTickWaitsForPump(lCron, lTimer, lTimer.MonoUs + cIntervalUs - 1, lCount);
      Assert.AreEqual(0, TInterlocked.CompareExchange(lBadThread, 0, 0), 'Interval callbacks on the VCL main thread');
      Assert.AreEqual(cIntervalSlots + 1, lTimer.TimerAdmissions, 'One VCL admission per interval slot');
      lEvent.Stop;
    except
      lFirstError := AcquireExceptionObject;
    end;
  finally
    lEvent := nil;
    FinishVirtualScenario(lTimer, lCron, lFirstError);
  end;
end;

{$ELSE}

// Real-time VCL checks. Use MAXCRON_REALTIME_TIMING for the test build,
// or compile this runner without MAXCRON_TESTS to exercise native auto-start too.
function CpuUs: Int64;
var lCreated, lExited, lKernel, lUser: TFileTime;
begin
  if not GetProcessTimes(GetCurrentProcess, lCreated, lExited, lKernel, lUser) then RaiseLastOSError;
  Result := (Int64(lKernel.dwHighDateTime) shl 32 or lKernel.dwLowDateTime) div 10 +
    (Int64(lUser.dwHighDateTime) shl 32 or lUser.dwLowDateTime) div 10;
end;

procedure TTestVclDeadline.AlignedMainThread;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lCount: Integer;
  lBad: Boolean;
  lClock: TStopwatch;
begin
  lCount := 0; lBad := False;
  lCron := TmaxCron.Create(ctVcl);
  try
    lEvent := lCron.Add('aligned-vcl', '* * * * * * * 1',
      procedure(aSender: IMaxCronEvent)
      var lDelay: Double;
      begin
        lDelay := (CronPreciseLocalNowUs / Double(86400000000.0) - aSender.LastExecution) * MSecsPerDay;
        lBad := (TThread.CurrentThread.ThreadID <> MainThreadID) or (lDelay < 0) or (lDelay >= 250);
        Inc(lCount);
      end);
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    {$IFDEF MAXCRON_TESTS}
    lCron.StartTimerForTests(1000);
    {$ENDIF}
    lClock := TStopwatch.StartNew;
    while (lCount = 0) and (lClock.ElapsedMilliseconds < 2500) do
    begin
      Application.ProcessMessages;
      CheckSynchronize(0);
      TThread.Sleep(1);
    end;
    Assert.AreEqual(1, lCount);
    Assert.IsFalse(lBad, 'Aligned callback on main thread');
  finally lCron.Free;
    end;
end;

procedure TTestVclDeadline.BlockedMainThreadDoesNotSpin;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStartedUs, lCpu: Int64;
  lCount: Integer;
begin
  lCount := 0;
  lCron := TmaxCron.Create(ctVcl);
  try
    lEvent := lCron.Add('blocked-vcl', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent) begin Inc(lCount); end);
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    {$IFDEF MAXCRON_TESTS}
    lCron.StartTimerForTests(1000);
    {$ENDIF}
    // Reach a due boundary without pumping the main thread. The queued tick stays pending.
    lStartedUs := CronPreciseLocalNowUs;
    TThread.Sleep(Cardinal(1100 - (lStartedUs mod 1000000) div 1000));
    lCpu := CpuUs;
    TThread.Sleep(500);
    lCpu := CpuUs - lCpu;
    Assert.AreEqual(0, lCount, 'No callback without pump');
    Assert.IsTrue(lCpu < 50000, 'Queued tick must not spin while main thread is blocked');
    Application.ProcessMessages; CheckSynchronize(0);
    Assert.IsTrue(lCount > 0, 'Queued tick delivered when pumping resumes');
  finally lCron.Free;
    end;
end;

procedure TTestVclDeadline.IntervalMainThread;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lCount: Integer;
  lBad: Boolean;
  lWatch: TStopwatch;
  lCpu: Int64;
begin
  lCron := TmaxCron.Create(ctVcl); lCount := 0; lBad := False;
  try
    lEvent := lCron.AddInterval('interval vcl',50,
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCount);
        if TThread.CurrentThread.ThreadID<>MainThreadID then lBad := True;
      end);
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    {$IFDEF MAXCRON_TESTS}
    lCron.StartTimerForTests(1000);
    {$ENDIF}
    lWatch := TStopwatch.StartNew;
    while lWatch.ElapsedMilliseconds<1000 do
    begin
      Application.ProcessMessages; CheckSynchronize(0); TThread.Sleep(1);
    end;
    lEvent.Stop;
    Assert.IsFalse(lBad);
    Assert.IsTrue((lCount>=15) and (lCount<=21),'VCL interval count '+IntToStr(lCount));
    lEvent.Run; TThread.Sleep(100); lCpu := CpuUs;
    TThread.Sleep(500); lCpu := CpuUs-lCpu;
    Assert.IsTrue(lCpu<50000,'due interval must not spin behind queued VCL tick');
    lEvent.Stop;
  finally lEvent := nil; lCron.Free; end;
end;

{$ENDIF}

end.
