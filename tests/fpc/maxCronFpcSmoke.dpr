program maxCronFpcSmoke;
{$I maxCron.inc}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Classes, SyncObjs, System.Diagnostics, SysUtils,
  maxCron,
  maxCron.Internal.Platform in '..\..\maxCron.Internal.Platform.pas',
  TestRoster in '..\TestRoster.pas';

var
  gFound, gPassed: Integer;

procedure Check(const aCondition: Boolean; const aName: string);
begin
  RecordRosterTest('smoke.' + aName);
  Inc(gFound);
  if aCondition then Inc(gPassed)
  else WriteLn('FAIL  smoke.', aName);
end;

procedure PumpFor(const aMilliseconds: Int64);
var
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  while lWatch.ElapsedMilliseconds < aMilliseconds do CheckSynchronize(10);
end;

procedure SmokeMode(const aMode: TmaxCronInvokeMode);
const
  cIntervalMs = 50;
  cUsPerMs = 1000;
  cIntervalUs = cIntervalMs * cUsPerMs;
  cStartFractionUs = 437;
  cObservationUs = 3500000;
  cExpectedIntervals = cObservationUs div cIntervalUs;
  cTimeoutUs = 10000000;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lCallback, lIntervalCallback: TmaxCronNotifyProc;
  lCount, lIntervals, lAfterFree, lIntervalsObserved, lInvalidSlots: Integer;
  lSlots: array[1..cExpectedIntervals] of Integer;
  lStartedUs, lStartUtcUs, lSlotOriginUs, lEndUs, lDeadlineUs: Int64;
  lTicksAtEnd, lTicks, lSpinGuardHits, lTickExceptions: UInt64;
  lArmed, lWindowDrained, lExactSlots: Boolean;
  lPrefix: string;
  i: Integer;
begin
  lCount := 0;
  lIntervals := 0;
  lInvalidSlots := 0;
  FillChar(lSlots, SizeOf(lSlots), 0);
  lPrefix := string(IntToStr(Ord(aMode))) + '.';
  lCallback := procedure(aSender: IMaxCronEvent)
    begin
      TInterlocked.Increment(lCount);
    end;
  lIntervalCallback := procedure(aSender: IMaxCronEvent)
    var
      lUtcUs, lDueUs, lOffsetUs: Int64;
    begin
      TInterlocked.Increment(lIntervals);
      if CurrentMaxCronOccurrenceForTests(lUtcUs, lDueUs) then
      begin
        lOffsetUs := lDueUs - lSlotOriginUs;
        if (lOffsetUs >= cIntervalUs) and (lDueUs <= lEndUs) and
          (lOffsetUs mod cIntervalUs = 0) then
        begin
          TInterlocked.Increment(lSlots[lOffsetUs div cIntervalUs]);
          Exit;
        end;
      end;
      TInterlocked.Increment(lInvalidSlots);
    end;
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('cron', '* * * * * * *', lCallback);
    lEvent.InvokeMode := aMode;
    lEvent.Run;
    // Inherit the explicit catch-up policy and allow one pass to cover the entire window.
    lCron.DefaultMisfirePolicy := mpCatchUpAll;
    lCron.DefaultMisfireCatchUpLimit := cExpectedIntervals;
    lEvent := lCron.AddInterval('interval', cIntervalMs, lIntervalCallback);
    lEvent.InvokeMode := aMode;
    lStartedUs := CronMonotonicNowUs;
    // Run floors its UTC anchor. The same instant on the monotonic clock
    // precedes the sampled start by the UTC fraction of a millisecond.
    lStartUtcUs := (CronPreciseUtcNowUs div cUsPerMs) * cUsPerMs + cStartFractionUs;
    lSlotOriginUs := lStartedUs - cStartFractionUs;
    lEndUs := lStartedUs + cObservationUs;
    lDeadlineUs := lStartedUs + cTimeoutUs;
    lArmed := False;
    SetMaxCronMonotonicClockHook(
      function: Int64
      begin
        if not lArmed then
          Exit(lStartedUs);
        Result := CronMonotonicNowUs;
        if Result > lEndUs then
          Result := lEndUs;
      end);
    SetMaxCronUtcClockHook(
      function: Int64
      begin
        Result := lStartUtcUs;
      end);
    try
      lEvent.Run;
    finally
      SetMaxCronUtcClockHook(nil);
    end;
    lArmed := True;
    lCron.StartTimerForTests(1000);
    while CronMonotonicNowUs < lEndUs do
      CheckSynchronize(10);
    lCron.GetTimerDiagnosticsForTests(lTicksAtEnd, lSpinGuardHits, lTickExceptions);
    // The first tick may already be in progress at the cutoff. The second
    // must start at the capped time and finish submitting every remaining slot.
    repeat
      CheckSynchronize(10);
      lCron.GetTimerDiagnosticsForTests(lTicks, lSpinGuardHits, lTickExceptions);
      lWindowDrained := lTicks - lTicksAtEnd >= 2;
    until lWindowDrained or (CronMonotonicNowUs >= lDeadlineUs);
    if not lWindowDrained then
      WriteLn('INTERVAL ', Ord(aMode), ' timer drain timed out after the observation window');
    // Pump the final main-thread submissions before closing the event. Free
    // also joins callbacks already submitted to worker threads.
    CheckSynchronize;
    Check(lCron.Shutdown(5000, spWait), lPrefix + 'shutdown');
    lEvent.Stop;
    lEvent := nil;
  finally
    lCron.Free;
    SetMaxCronMonotonicClockHook(nil);
  end;
  lIntervalsObserved := TInterlocked.CompareExchange(lIntervals, 0, 0);
  lAfterFree := TInterlocked.CompareExchange(lCount, 0, 0) + lIntervalsObserved;
  lExactSlots := TInterlocked.CompareExchange(lInvalidSlots, 0, 0) = 0;
  for i := Low(lSlots) to High(lSlots) do
    lExactSlots := lExactSlots and (TInterlocked.CompareExchange(lSlots[i], 0, 0) = 1);
  Check(lAfterFree - lIntervalsObserved >= 2, lPrefix + 'cron-fires');
  Check(lWindowDrained and (lTickExceptions = 0) and lExactSlots and
    (lIntervalsObserved = cExpectedIntervals), lPrefix + 'interval-fires');
  WriteLn('INTERVAL ', Ord(aMode), ' observed=', lIntervalsObserved, ' expected=', cExpectedIntervals);
  PumpFor(300);
  Check(lAfterFree = TInterlocked.CompareExchange(lCount, 0, 0) +
    TInterlocked.CompareExchange(lIntervals, 0, 0), lPrefix + 'post-free-silence');
  lCallback := nil;
  lIntervalCallback := nil;
  WriteLn('MODE ', Ord(aMode), ' cron=', lCount, ' interval=', lIntervals);
end;

begin
  try
    {$IFDEF MAXCRON_FPC_SMOKE_NOPOOL}
    BeginRoster('FpcSmokeHeap');
    {$ELSE}
    BeginRoster('FpcSmoke');
    {$ENDIF}
    SmokeMode(imMainThread);
    {$IFNDEF MAXCRON_FPC_SMOKE_NOPOOL}
    SmokeMode(imMaxAsync);
    SmokeMode(imTTask);
    {$ENDIF}
    SmokeMode(imThread);
  except
    on E: Exception do
    begin
      Halt(ReportRosterFailure(E));
    end;
  end;
  WriteLn('Tests Found   : ', gFound);
  WriteLn('Tests Ignored : 0');
  WriteLn('Tests Passed  : ', gPassed);
  WriteLn('Tests Leaked  : not measured (heaptrc checks the process at exit)');
  WriteLn('Tests Failed  : ', gFound - gPassed);
  WriteLn('Tests Errored : 0');
  try
    EndRoster(gFound, gPassed, gFound - gPassed, 0, 0);
  except
    on E: Exception do
    begin
      Halt(ReportRosterFailure(E));
    end;
  end;
  if (gFound = 0) or (gFound <> gPassed) then ExitCode := 1;
end.
