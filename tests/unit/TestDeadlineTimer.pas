unit TestDeadlineTimer;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  SyncObjs, SysUtils,
  {$ELSE}
  System.Classes, System.DateUtils, System.Diagnostics, System.SyncObjs, System.SysUtils,
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.Platform, maxCron.Internal.TimeZone, TestEnvironment, TestVirtualTimer;

type
  [TestFixture]
  TTestDeadlineTimer = class
  public
    [TestCase('high', 'high,10')]
    [TestCase('period', 'period,10')]
    [TestCase('default', 'default,40')]
    procedure CronAlignment(const aMode: string; const aMedianBound: Integer);
    {$IFNDEF FPC}
    [Test] procedure PreciseResetAndTickAt;
    [Test] procedure WallJumps;
    {$ENDIF}

  end;

implementation

{$IFDEF MAXCRON_REALTIME_TIMING}

procedure TTestDeadlineTimer.CronAlignment(const aMode: string; const aMedianBound: Integer);
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lDone: TEvent;
  lCount, lBad: Integer;
  lSamples: array[0..2] of Double;
  lSavedTimerMode: TTestEnvSnapshot;
  lTicks, lSpin, lExceptions: UInt64;
  lTemp: Double;
  i, j: Integer;
  lWatch: TStopwatch;
begin
  // Deliberately start the old one-second timer far from a second boundary.
  lWatch := TStopwatch.StartNew;
  while (MilliSecondOf(Now) < 450) or (MilliSecondOf(Now) > 550) do
  begin
    TThread.Sleep(1);
    Assert.IsTrue(lWatch.ElapsedMilliseconds < 2000, 'Could not select start phase');
  end;
  lSavedTimerMode := SaveTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION');
  lCron := nil;
  lDone := nil;
  try
    SetTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION', aMode);
    lCron := TmaxCron.Create(ctPortable);
    lDone := TEvent.Create(nil, True, False, '');
    lCount := 0;
    lBad := 0;
    lEvent := lCron.Add('alignment', '* * * * * * * 3',
      procedure(aSender: IMaxCronEvent)
      var
        lDelay: Double;
      begin
        lDelay := (CronPreciseLocalNowUs / Double(86400000000.0) - aSender.LastExecution) * MSecsPerDay;
        if (lDelay < 0) or (lDelay >= 250) then
          TInterlocked.Exchange(lBad, 1);
        lSamples[lCount] := lDelay;
        if TInterlocked.Increment(lCount) = 3 then
          lDone.SetEvent;
      end);
    lEvent.InvokeMode := imTTask;
    lEvent.Run;
    lCron.StartTimerForTests(1000);
    Assert.AreEqual(wrSignaled, lDone.WaitFor(5000), 'Three cron callbacks');
    Assert.IsTrue(lCron.Shutdown(3000), 'Callbacks drained');
    Assert.AreEqual(0, TInterlocked.CompareExchange(lBad, 0, 0), 'Cron callback must be in due second and <250ms late');
    Assert.AreEqual(3, lCount);
    for i := 0 to 1 do
      for j := i + 1 to 2 do
        if lSamples[j] < lSamples[i] then
        begin
          lTemp := lSamples[i]; lSamples[i] := lSamples[j]; lSamples[j] := lTemp;
        end;
    Assert.IsTrue(lSamples[1] <= aMedianBound, 'Median firing lateness');
    lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
    Assert.IsTrue(lTicks >= 3);
    Assert.AreEqual(UInt64(0), lSpin);
    Assert.AreEqual(UInt64(0), lExceptions);
    {$IFDEF MSWINDOWS}
    if aMode = 'high' then
      Assert.AreEqual(trHighResolution, lCron.ActiveTimerResolution)
    else if aMode = 'period' then
      Assert.AreEqual(trTimerPeriod, lCron.ActiveTimerResolution)
    else
      Assert.AreEqual(trSystemDefault, lCron.ActiveTimerResolution);
    {$ELSE}
    Assert.AreEqual(trSystemDefault, lCron.ActiveTimerResolution);
    {$ENDIF}
  finally
    lCron.Free;
    lDone.Free;
    RestoreTestEnvironmentVariable(lSavedTimerMode);
  end;
end;

{$ELSE}
procedure TTestDeadlineTimer.CronAlignment(const aMode: string; const aMedianBound: Integer);
const
  cSlots = 3;
  cStartUtcUs = cVirtualStartUtcUs + 499000;
  cFirstDueUs = cStartUtcUs + cCronUsPerSecond div 2;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lFirstError: TObject;
  lCount, i: Integer;
  lDueUs, lExpectedMonoUs: Int64;
  lEntryUtcUs, lDueUtcUs: array[0..cSlots - 1] of Int64;
  lHasOccurrence: array[0..cSlots - 1] of Boolean;
  lSavedTimerMode: TTestEnvSnapshot;
  lTicks, lSpin, lExceptions: UInt64;
begin
  lSavedTimerMode := SaveTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION');
  try
    SetTestEnvironmentVariable('MAXCRON_TIMER_RESOLUTION', aMode);
    lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, cStartUtcUs);
    lCron := nil;
    lFirstError := nil;
    try
      try
        lCount := 0;
        lCron := TmaxCron.Create(ctPortable);
        AssertVirtualTimerResolution(lCron, aMode);
        lEvent := lCron.Add('virtual cron alignment', '* * * * * * * 3',
          procedure(aSender: IMaxCronEvent)
          var
            lIndex: Integer;
            lUnusedMonoUs: Int64;
          begin
            lIndex := TInterlocked.Increment(lCount) - 1;
            if lIndex < cSlots then
            begin
              lEntryUtcUs[lIndex] := lTimer.UtcUs;
              lHasOccurrence[lIndex] := CurrentMaxCronOccurrenceForTests(lDueUtcUs[lIndex], lUnusedMonoUs);
            end;
          end);
        lEvent.InvokeMode := imTTask;
        lEvent.Run;
        lTimer.Start(lCron);
        for i := 0 to cSlots - 1 do
        begin
          lDueUs := cFirstDueUs + i * Int64(cCronUsPerSecond);
          lExpectedMonoUs := lTimer.MonoAtUtc(lDueUs);
          lTimer.RunUntil(lExpectedMonoUs - 1);
          Assert.AreEqual(i, lCount, 'No cron callback before the due second');
          lTimer.RunUntil(lExpectedMonoUs + cCronUsPerMs - 1);
          Assert.AreEqual(i + 1, lCount, 'One cron callback within the first millisecond of the due second');
          Assert.IsTrue(lHasOccurrence[i], 'Cron occurrence missing');
          Assert.AreEqual<Int64>(lDueUs, lDueUtcUs[i], 'Scheduled cron occurrence UTC');
          Assert.IsTrue((lEntryUtcUs[i] >= lDueUs) and (lEntryUtcUs[i] - lDueUs < cCronUsPerMs),
            'Cron timer must wake at the due second');
        end;
        lTimer.RunUntil(cVirtualStartMonoUs + 5 * cCronUsPerSecond);
        Assert.AreEqual(cSlots, lCount, 'Cron execution limit');
        Assert.AreEqual(cSlots, lTimer.TimerAdmissions, 'One timer admission per cron slot');
        lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
        Assert.IsTrue((lTicks >= cSlots) and (lTicks <= 8), 'Cron timer pass count');
        Assert.AreEqual<UInt64>(0, lSpin, 'Timer spin guard hits');
        Assert.AreEqual<UInt64>(0, lExceptions, 'Timer tick exceptions');
      except
        lFirstError := AcquireExceptionObject;
      end;
    finally
      lEvent := nil;
      FinishVirtualScenario(lTimer, lCron, lFirstError);
    end;
  finally
    RestoreTestEnvironmentVariable(lSavedTimerMode);
  end;
end;
{$ENDIF}

{$IFNDEF FPC}
procedure TTestDeadlineTimer.PreciseResetAndTickAt;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lWallUs: Int64;
  lCount: Integer;
begin
  lWallUs := Round(EncodeDateTime(2026, 6, 15, 10, 0, 0, 0) * 86400000000.0) + 5000;
  SetMaxCronWallClockHook(function: Int64 begin Result := lWallUs; end);
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lCount := 0;
    lEvent := lCron.Add('precise', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent) begin Inc(lCount); end);
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    Assert.AreEqual(EncodeDateTime(2026, 6, 15, 10, 0, 1, 0), lEvent.NextSchedule, 0.0);
    lCron.TickAt(EncodeDateTime(2026, 6, 15, 10, 0, 1, 0));
    Assert.AreEqual(1, lCount, 'TickAt remains an explicit cron pass');
  finally
    lCron.Free;
    SetMaxCronWallClockHook(nil);
  end;
end;

function DatedPlan(const aAfterUs: Int64): string;
var lDue: TDateTime;
begin
  lDue := (CronPreciseLocalNowUs + aAfterUs) / Double(86400000000.0);
  Result := Format('%d %d %d %d * %d %d 1', [MinuteOf(lDue), HourOf(lDue),
    DayOf(lDue), MonthOf(lDue), YearOf(lDue), SecondOf(lDue)]);
end;

procedure TTestDeadlineTimer.WallJumps;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lOffsetUs: Int64;
  lDone: TEvent;
  lTicks, lSpin, lExceptions: UInt64;
begin
  lOffsetUs := 0;
  SetMaxCronWallClockHook(function: Int64
    begin Result := CronPreciseLocalNowUs + TInterlocked.Read(lOffsetUs); end);
  lCron := nil;
  lDone := TEvent.Create(nil, True, False, '');
  try
    lCron := TmaxCron.Create(ctPortable);
    lCron.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpCatchUpAll;
    lEvent := lCron.Add('jumps', DatedPlan(2000000),
      procedure(aSender: IMaxCronEvent) begin lDone.SetEvent; end);
    lEvent.InvokeMode := imTTask;
    lEvent.Run;
    lCron.StartTimerForTests(1000);
    // A backwards wall jump must postpone the occurrence, regardless of QPC.
    TInterlocked.Exchange(lOffsetUs, -Int64(3600) * 1000000);
    Assert.AreEqual(wrTimeout, lDone.WaitFor(3000), 'No fire during backwards jump');
    TInterlocked.Exchange(lOffsetUs, 0);
    Assert.AreEqual(wrSignaled, lDone.WaitFor(1500), 'Returning wall time resumes cron');
    Assert.IsTrue(lCron.Shutdown(3000));
    lCron.Free;
    lCron := nil;
    lDone.ResetEvent;
    lCron := TmaxCron.Create(ctPortable);
    lCron.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpCatchUpAll;
    lEvent := lCron.Add('forward', DatedPlan(3000000),
      procedure(aSender: IMaxCronEvent) begin lDone.SetEvent; end);
    lEvent.InvokeMode := imTTask;
    lEvent.Run;
    lCron.StartTimerForTests(1000);
    TInterlocked.Exchange(lOffsetUs, Int64(3600) * 1000000);
    Assert.AreEqual(wrSignaled, lDone.WaitFor(1500), 'Forward jump noticed within bounded sleep');
    Assert.IsTrue(lCron.Shutdown(3000));
    lCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
    Assert.AreEqual(UInt64(0), lSpin);
    Assert.AreEqual(UInt64(0), lExceptions);
  finally
    lCron.Free;
    lDone.Free;
    SetMaxCronWallClockHook(nil);
  end;
end;


{$ENDIF}

end.
