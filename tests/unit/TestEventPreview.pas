unit TestEventPreview;
{$I maxCron.inc}

interface

uses
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.TimeZone, TestVirtualTimer;

type
  [TestFixture]
  TTestEventPreview = class
  private
    fCron: TmaxCron;
    fTimer: TVirtualTimer;
    fFired: TArray<TMaxCronPreviewRun>;
    fCount: Integer;
    fZone: ICronZoneRules;
    fReserved, fReservedWindow: TMaxCronPreviewRuns;
    procedure Start(const aUtcUs: Int64);
    procedure Finish(const aError: TObject);
    procedure Observe(aSender: IMaxCronEvent);
    procedure ObserveWithReservedFollower(aSender: IMaxCronEvent);
    procedure CheckReservedCase(const aPlan: string);
    procedure TickAt(const aUtcUs: Int64);
    function AddEvent(const aPlan, aZone: string): IMaxCronEvent;
    procedure Compare(const aEvent: IMaxCronEvent; const aStartUs, aEndUs, aStepUs: Int64;
      const aLabel: string; const aTimerStarted: Boolean = False; const aDrainUs: Int64 = 0);
  public
    [Test] procedure WeekdaysOnlyFriday;
    [Test] procedure WarsawFallBackRunTwice;
    [Test] procedure ValidToBeforeSecond;
    [Test] procedure DisabledOrUnparsedEmpty;
    [Test] procedure FixedDelayOverdue;
    [Test] procedure ReservedRunNowAtLimit;
    [Test] procedure PausedPreview;
    [Test] procedure PreviewDoesNotChangeState;
    [Test] procedure RestoredNeedsResolvePreview;
    [Test] procedure RunsBetweenBounds;
    [Test] procedure ConcurrentEditKeepsOnePlan;
    [Test] procedure FixedRateOverdueWindow;
    [Test] procedure RangeRoundsStartToNearestMillisecond;
    [Test] procedure RangeRoundsEndToNearestMillisecond;
    [Test] procedure LargePreviewRequestsAreCapped;
    [Test] procedure GeneratedCron;
    [Test] procedure GeneratedIntervals;
    [Test] procedure GeneratedOverdue;
  end;

implementation

uses
  {$IFDEF FPC}Classes, SyncObjs, SysUtils;{$ELSE}System.Classes, System.SyncObjs, System.SysUtils;{$ENDIF}

const
  cSecondUs = Int64(1000000);
  cMinuteUs = Int64(60) * cSecondUs;
  cHourUs = Int64(60) * cMinuteUs;
  cDayUs = Int64(24) * cHourUs;
  cEachSecond = '* * * * * * *';

type
  TPreviewStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fEvents: TArray<TMaxCronPersistedEvent>;
  public
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

procedure TPreviewStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  fEvents := Copy(aEvents);
end;

function TPreviewStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(fEvents);
  Result := True;
end;

function UtcUs(const aYear, aMonth, aDay, aHour, aMinute: Word): Int64;
begin
  Result := maxCron.CronDateTimeToInstantUs(EncodeDate(aYear, aMonth, aDay) +
    EncodeTime(aHour, aMinute, 0, 0));
end;

function Wall(const aUtcUs: Int64): TDateTime;
begin
  Result := maxCron.CronMsToDateTime(CronSystemZoneRules.UtcToLocalMs(
    maxCron.CronFloorDiv(aUtcUs, cCronUsPerMs)));
end;

procedure AssertInstants(const aRuns: TMaxCronPreviewRuns; const aExpected: array of Int64;
  const aLabel: string);
var
  i: Integer;
begin
  Assert.AreEqual<Integer>(Length(aExpected), Length(aRuns), aLabel + ' count');
  for i := 0 to High(aExpected) do
  begin
    Assert.AreEqual<Int64>(aExpected[i], aRuns[i].UtcUs, aLabel + ' UTC instant');
    Assert.AreEqual<TDateTime>(maxCron.CronInstantUsToDateTime(aExpected[i]), aRuns[i].Utc,
      aLabel + ' UTC date-time');
  end;
end;

procedure AssertRun(const aExpected, aActual: TMaxCronPreviewRun; const aLabel: string);
begin
  Assert.AreEqual<Int64>(aExpected.UtcUs, aActual.UtcUs, aLabel + ' UTC instant');
  Assert.AreEqual<TDateTime>(aExpected.Utc, aActual.Utc, aLabel + ' UTC date-time');
  Assert.AreEqual<TDateTime>(aExpected.LocalTime, aActual.LocalTime, aLabel + ' local date-time');
end;

procedure TTestEventPreview.Start(const aUtcUs: Int64);
begin
  SetLength(fFired, 256);
  fCount := 0;
  fTimer := TVirtualTimer.Create(cVirtualStartMonoUs, aUtcUs);
  fCron := TmaxCron.Create(ctPortable);
  fCron.DefaultMisfireCatchUpLimit := 128;
end;

procedure TTestEventPreview.Finish(const aError: TObject);
begin
  try
    FinishVirtualScenario(fTimer, fCron, aError);
  finally
    fReserved := nil;
    fReservedWindow := nil;
    fFired := nil;
    fZone := nil;
  end;
end;

function TTestEventPreview.AddEvent(const aPlan, aZone: string): IMaxCronEvent;
var
  lName, lError: string;
begin
  Result := fCron.Add('preview');
  if aPlan <> '' then
    Result.EventPlan := aPlan;
  Result.TimeZoneId := aZone;
  Result.InvokeMode := imMainThread;
  Result.OnScheduleEvent := Observe;
  if (aZone = 'LOCAL') or (Copy(aPlan, 1, 6) = '@every') then
    fZone := CronSystemZoneRules
  else
    Assert.IsTrue(TryResolveCronZone(aZone, CronZoneDataRoot, fZone, lName, lError), lError);
end;

procedure TTestEventPreview.Observe(aSender: IMaxCronEvent);
var
  lRun: TMaxCronRunInfo;
begin
  if not TryGetCurrentCronRun(lRun) then
    raise Exception.Create('missing run context');
  if fCount >= Length(fFired) then
    raise Exception.Create('too many scheduled runs');
  fFired[fCount].UtcUs := lRun.ScheduledUtcUs;
  fFired[fCount].Utc := lRun.ScheduledUtc;
  fFired[fCount].LocalTime := maxCron.CronMsToDateTime(fZone.UtcToLocalMs(
    maxCron.CronFloorDiv(lRun.ScheduledUtcUs, cCronUsPerMs)));
  Inc(fCount);
end;

procedure TTestEventPreview.TickAt(const aUtcUs: Int64);
begin
  fTimer.Advance(aUtcUs - fTimer.UtcUs);
  fCron.TickAtUtcUs(aUtcUs);
end;

procedure TTestEventPreview.WeekdaysOnlyFriday;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 10, 29, 0, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.WeekdaysOnly := True;
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(3), [lBaseUs + 12 * cHourUs,
      lBaseUs + 3 * cDayUs + 12 * cHourUs, lBaseUs + 4 * cDayUs + 12 * cHourUs], 'Friday through Tuesday');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.WarsawFallBackRunTwice;
var
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
  lBaseUs: Int64;
  lLocal: TDateTime;
begin
  lBaseUs := UtcUs(2027, 10, 31, 0, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('30 2 * * *', 'Europe/Warsaw');
    lEvent.DstFallPolicy := dfpRunTwice;
    lEvent.Run;
    lRuns := lEvent.GetUpcomingRuns(2);
    AssertInstants(lRuns, [lBaseUs + 30 * cMinuteUs, lBaseUs + 90 * cMinuteUs], 'Warsaw fold');
    lLocal := EncodeDate(2027, 10, 31) + EncodeTime(2, 30, 0, 0);
    Assert.AreEqual<TDateTime>(lLocal, lRuns[0].LocalTime);
    Assert.AreEqual<TDateTime>(lLocal, lRuns[1].LocalTime);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ValidToBeforeSecond;
var
  lEvent: IMaxCronEvent;
  lBaseUs, lFirstUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  lFirstUs := lBaseUs + 12 * cHourUs;
  Start(lBaseUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.ValidTo := Wall(lFirstUs);
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(3), [lFirstUs], 'inclusive ValidTo');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.DisabledOrUnparsedEmpty;
var
  lEvent, lUnparsed: IMaxCronEvent;
  lBase: TDateTime;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  lBase := maxCron.CronInstantUsToDateTime(lBaseUs);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [lBaseUs + cSecondUs], 'enabled control');
    lEvent.Stop;
    Assert.AreEqual<Integer>(0, Length(lEvent.GetUpcomingRuns(1)), 'disabled');
    lUnparsed := fCron.Add('unparsed');
    Assert.AreEqual<Integer>(0, Length(lUnparsed.GetUpcomingRuns(1)), 'unparsed');
    lEvent.Run;
    Assert.AreEqual<Integer>(0, Length(lEvent.GetUpcomingRuns(0)), 'zero count');
    Assert.AreEqual<Integer>(0, Length(lEvent.GetRunsBetween(lBase, lBase)), 'empty range');
    Assert.AreEqual<Integer>(0, Length(lEvent.GetRunsBetween(lBase, lBase + 1, 0)), 'zero limit');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.FixedDelayOverdue;
var
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
  lBaseUs: Int64;
  lError: TObject;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  Start(lBaseUs);
  lError := nil;
  try
    try
      lEvent := AddEvent('@every 60s fixed-delay', 'LOCAL');
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.Run;
      fTimer.Advance(90 * cSecondUs);
      lRuns := lEvent.GetUpcomingRuns(3);
      AssertInstants(lRuns, [lBaseUs + 60 * cSecondUs, lBaseUs + 150 * cSecondUs,
        lBaseUs + 210 * cSecondUs], 'late fixed-delay');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 90 * cSecondUs),
        maxCron.CronInstantUsToDateTime(lBaseUs + 150 * cSecondUs)), [],
        'overdue due precedes start and the next due equals the exclusive end');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 60 * cSecondUs),
        maxCron.CronInstantUsToDateTime(lBaseUs + 150 * cSecondUs)), [lBaseUs + 60 * cSecondUs],
        'overdue due equals the inclusive start');
      fTimer.Start(fCron);
      fTimer.RunUntil(fTimer.MonoAtUtc(lBaseUs + 210 * cSecondUs));
      Assert.AreEqual<Integer>(3, fCount);
      AssertRun(fFired[0], lRuns[0], 'late fixed-delay first run');
      AssertRun(fFired[1], lRuns[1], 'late fixed-delay second run');
      AssertRun(fFired[2], lRuns[2], 'late fixed-delay third run');
    except
      lError := AcquireExceptionObject;
    end;
  finally
    Finish(lError);
  end;
end;

procedure TTestEventPreview.ObserveWithReservedFollower(aSender: IMaxCronEvent);
var
  lRun: TMaxCronRunInfo;
begin
  if not TryGetCurrentCronRun(lRun) then
    raise Exception.Create('missing run context');
  if lRun.Kind = rkScheduled then
  begin
    Observe(aSender);
    Exit;
  end;
  if not aSender.RunNow then
    raise Exception.Create('manual follower admission failed');
  fReserved := aSender.GetUpcomingRuns(1);
  fReservedWindow := aSender.GetRunsBetween(maxCron.CronInstantUsToDateTime(fTimer.UtcUs),
    maxCron.CronInstantUsToDateTime(fTimer.UtcUs + 2 * cSecondUs));
  TickAt(fTimer.UtcUs + cSecondUs);
end;

procedure TTestEventPreview.CheckReservedCase(const aPlan: string);
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  Start(lBaseUs);
  try
    SetMaxCronAdmissionHook(nil);
    lEvent := AddEvent(aPlan, 'UTC');
    lEvent.OverlapMode := omSerializeCoalesce;
    lEvent.OnScheduleEvent := ObserveWithReservedFollower;
    lEvent.Run;
    AssertInstants(lEvent.GetUpcomingRuns(1), [lBaseUs + cSecondUs], 'capacity available before RunNow');
    Assert.IsTrue(lEvent.RunNow, 'start manual head');
    while CheckSynchronize(0) do
      ;
    Assert.AreEqual<Integer>(0, Length(fReserved), 'all capacity reserved');
    Assert.AreEqual<Integer>(0, Length(fReservedWindow), 'range capacity reserved');
    // The coordinator-approved exception is precisely this charged follower.
    Assert.AreEqual<Integer>(1, fCount, 'scheduled run may reuse the queued manual reservation');
    Assert.AreEqual<Int64>(lBaseUs + cSecondUs, fFired[0].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ReservedRunNowAtLimit;
begin
  CheckReservedCase(cEachSecond + ' 2');
end;

procedure TTestEventPreview.PausedPreview;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 0, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('@every 10s', 'LOCAL');
    lEvent.Run;
    fTimer.Advance(3 * cSecondUs);
    Assert.IsTrue(lEvent.Pause);
    fTimer.Advance(20 * cSecondUs);
    AssertInstants(lEvent.GetUpcomingRuns(2), [lBaseUs + 30 * cSecondUs,
      lBaseUs + 40 * cSecondUs], 'frozen interval countdown');
    Assert.IsTrue(lEvent.Paused);
    Assert.IsTrue(lEvent.Resume);
    lEvent.Stop;
    lEvent.EventPlan := cEachSecond;
    lEvent.Run;
    Assert.IsTrue(lEvent.Pause);
    fTimer.Advance(5 * cSecondUs);
    AssertInstants(lEvent.GetUpcomingRuns(2), [lBaseUs + 29 * cSecondUs,
      lBaseUs + 30 * cSecondUs], 'paused cron skips missed occurrences');
    Assert.IsTrue(lEvent.Paused);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.PreviewDoesNotChangeState;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
  lNext, lLast: TDateTime;
  lCalls, lAttempts, lAfterCalls, lAfterAttempts: Integer;
begin
  lBaseUs := UtcUs(2027, 10, 31, 0, 0);
  Start(lBaseUs);
  try
    SetMaxCronAdmissionHook(nil);
    lEvent := AddEvent(cEachSecond + ' 3', 'Europe/Warsaw');
    lEvent.Run;
    TickAt(lBaseUs + cSecondUs);
    lNext := lEvent.NextSchedule;
    lLast := lEvent.LastExecution;
    GetMaxCronNamedSearchForTests(lEvent, lCalls, lAttempts);
    AssertInstants(lEvent.GetUpcomingRuns(5),
      [lBaseUs + 2 * cSecondUs, lBaseUs + 3 * cSecondUs], 'two executions remain');
    AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 3 * cSecondUs),
      maxCron.CronInstantUsToDateTime(lBaseUs + 6 * cSecondUs)), [lBaseUs + 3 * cSecondUs],
      'earlier occurrences still consume capacity');
    GetMaxCronNamedSearchForTests(lEvent, lAfterCalls, lAfterAttempts);
    Assert.AreEqual(lCalls, lAfterCalls);
    Assert.AreEqual(lAttempts, lAfterAttempts);
    Assert.AreEqual<TDateTime>(lNext, lEvent.NextSchedule);
    Assert.AreEqual<TDateTime>(lLast, lEvent.LastExecution);
    Assert.AreEqual<UInt64>(1, lEvent.NumOfExecutionsPerformed);
    TickAt(lBaseUs + 2 * cSecondUs);
    Assert.AreEqual<Integer>(2, fCount);
    Assert.AreEqual<Int64>(lBaseUs + 2 * cSecondUs, fFired[1].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.RestoredNeedsResolvePreview;
var
  lRow: TMaxCronPersistedEvent;
  lRows: TArray<TMaxCronPersistedEvent>;
  lEvent: IMaxCronEvent;
  lStore: IMaxCronScheduleStore;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  try
    SetMaxCronAdmissionHook(nil);
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'pending resolution';
    lRow.EventPlan := cEachSecond;
    lRow.Dialect := cdMaxCron;
    lRow.TimeZoneId := 'UTC';
    lRow.InvokeMode := imMainThread;
    lRow.Enabled := True;
    lRow.NextSchedule := Wall(lBaseUs + 2 * cSecondUs);
    lRow.NextScheduleNeedsResolve := True;
    lStore := TPreviewStore.Create;
    lStore.Save([lRow]);
    fCron.ScheduleStore := lStore;
    Assert.AreEqual<Integer>(1, fCron.RestoreScheduleState);
    lEvent := fCron.Snapshot[0];
    lEvent.OnScheduleEvent := Observe;
    fZone := CreateCronZone('test UTC projection', TCronFixedZoneSource.Create(0));
    AssertInstants(lEvent.GetUpcomingRuns(1), [lBaseUs + 3 * cSecondUs], 'resolve pass is not a run');
    fCron.SaveScheduleState;
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.IsTrue(lRows[0].NextScheduleNeedsResolve, 'preview preserves pending resolution');
    Assert.AreEqual<TDateTime>(lRow.NextSchedule, lRows[0].NextSchedule);
    TickAt(lBaseUs + 2 * cSecondUs);
    Assert.AreEqual<Integer>(0, fCount);
    TickAt(lBaseUs + 3 * cSecondUs);
    Assert.AreEqual<Integer>(1, fCount);
    Assert.AreEqual<Int64>(lBaseUs + 3 * cSecondUs, fFired[0].UtcUs);
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.RunsBetweenBounds;
var
  lEvent: IMaxCronEvent;
  lWalked, lJumped: TMaxCronPreviewRuns;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent('0 12 * * *', 'UTC');
    lEvent.Run;
    lWalked := lEvent.GetUpcomingRuns(100);
    lJumped := lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 99 * cDayUs),
      maxCron.CronInstantUsToDateTime(lBaseUs + 100 * cDayUs));
    AssertInstants(lJumped, [lBaseUs + 99 * cDayUs], 'far inclusive start and exclusive end');
    Assert.AreEqual<Integer>(100, Length(lWalked), 'walked control');
    AssertRun(lWalked[98], lJumped[0], 'jump agrees with walking');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.ConcurrentEditKeepsOnePlan;
const
  cPlanA = '* * * * * * 0-29';
  cPlanB = '* * * * * * 30-59';
var
  lEvent: IMaxCronEvent;
  lEditor: TThread;
  lEdit, lEdited: TEvent;
  lRuns: TMaxCronPreviewRuns;
  lRun: TMaxCronPreviewRun;
  lEditRequested, lFirstHalf, lSecondHalf: Boolean;
begin
  Start(UtcUs(2027, 1, 1, 12, 0));
  try
    lEvent := AddEvent(cPlanA, 'UTC');
    lEvent.Run;
    lEdit := TEvent.Create(nil, True, False, '');
    try
      lEdited := TEvent.Create(nil, True, False, '');
      try
        lEditRequested := False;
        lEditor := TThread.CreateAnonymousThread(
          procedure
          begin
            try
              if lEdit.WaitFor(cVirtualWatchdogMs) <> wrSignaled then
                raise Exception.Create('preview never reached the step boundary');
              lEvent.EventPlan := cPlanB;
            finally
              lEdited.SetEvent;
            end;
          end);
        lEditor.FreeOnTerminate := False;
        try
          fTimer.SetScenarioAdmissionHook(
            procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
            begin
              if (aPoint <> cCronPreviewStepForTests) or lEditRequested then Exit;
              lEditRequested := True;
              lEdit.SetEvent;
              Assert.IsTrue(lEdited.WaitFor(cVirtualWatchdogMs) = wrSignaled, 'editor completed between steps');
            end);
          lEditor.Start;
          try
            lRuns := lEvent.GetUpcomingRuns(cCronQueryDefaultLimit);
          finally
            fTimer.SetScenarioAdmissionHook(nil);
            lEdit.SetEvent;
            lEditor.WaitFor;
          end;
          if lEditor.FatalException <> nil then
            raise Exception.Create(Exception(lEditor.FatalException).Message);
          Assert.IsTrue(lEditRequested, 'edit ran during the preview');
          Assert.IsTrue(Length(lRuns) > 0, 'preview returned a coherent nonempty prefix');
          lFirstHalf := False;
          lSecondHalf := False;
          for lRun in lRuns do
            if (lRun.UtcUs div cSecondUs) mod 60 < 30 then lFirstHalf := True
            else lSecondHalf := True;
          Assert.IsFalse(lFirstHalf and lSecondHalf, 'one result cannot contain both plans');
          AssertInstants(lEvent.GetUpcomingRuns(1), [fTimer.UtcUs + 30 * cSecondUs],
            'subsequent query sees the new plan');
        finally
          lEditor.Free;
        end;
      finally
        lEdited.Free;
      end;
    finally
      lEdit.Free;
    end;
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.FixedRateOverdueWindow;
var
  lEvent: IMaxCronEvent;
  lRuns: TMaxCronPreviewRuns;
  lBaseUs, lNowUs: Int64;
  lError: TObject;
  i: Integer;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  lError := nil;
  try
    try
      lEvent := AddEvent('@every 1s limit 4', 'LOCAL');
      lEvent.MisfirePolicy := mpCatchUpAll;
      lEvent.Run;
      fTimer.Start(fCron);
      fTimer.Advance(4 * cSecondUs + 250 * cCronUsPerMs);
      lNowUs := fTimer.UtcUs;
      lRuns := lEvent.GetUpcomingRuns(4);
      AssertInstants(lRuns, [lBaseUs + cSecondUs, lBaseUs + 2 * cSecondUs,
        lBaseUs + 3 * cSecondUs, lBaseUs + 4 * cSecondUs], 'four selected overdue dues');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lNowUs),
        maxCron.CronInstantUsToDateTime(lNowUs + 100 * cCronUsPerMs)), [],
        'overdue callbacks paced into the current window have earlier scheduled dues');
      AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs + 2 * cSecondUs),
        maxCron.CronInstantUsToDateTime(lBaseUs + 2 * cSecondUs + 100 * cCronUsPerMs)),
        [lBaseUs + 2 * cSecondUs], 'a historical window selects the pending due');
      fTimer.RunUntil(fTimer.MonoAtUtc(lNowUs + 4 * cSecondUs));
      Assert.AreEqual<Integer>(Length(lRuns), fCount);
      for i := 0 to High(lRuns) do
        AssertRun(fFired[i], lRuns[i], 'paced callback identity');
    except
      lError := AcquireExceptionObject;
    end;
  finally
    Finish(lError);
  end;
end;

procedure TTestEventPreview.RangeRoundsStartToNearestMillisecond;
var
  lEvent: IMaxCronEvent;
  lBaseUs, lDueUs: Int64;
  lDue: TDateTime;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  lDueUs := lBaseUs + cSecondUs;
  lDue := maxCron.CronInstantUsToDateTime(lDueUs);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    AssertInstants(lEvent.GetRunsBetween(lDue + 250 / 86400000000.0,
      maxCron.CronInstantUsToDateTime(lDueUs + cSecondUs)), [lDueUs], 'rounded start is inclusive');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.RangeRoundsEndToNearestMillisecond;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
  lDue: TDateTime;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  lDue := maxCron.CronInstantUsToDateTime(lBaseUs + cSecondUs);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    AssertInstants(lEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(lBaseUs),
      lDue + 250 / 86400000000.0), [], 'rounded end is exclusive');
  finally
    Finish(nil);
  end;
end;

procedure TTestEventPreview.LargePreviewRequestsAreCapped;
var
  lEvent: IMaxCronEvent;
  lBaseUs: Int64;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  Start(lBaseUs);
  try
    lEvent := AddEvent(cEachSecond, 'UTC');
    lEvent.Run;
    Assert.AreEqual<Integer>(cCronQueryDefaultLimit, Length(lEvent.GetUpcomingRuns(High(Integer))),
      'large upcoming count');
    lEvent.EventPlan := '@every 1ms';
    Assert.AreEqual<Integer>(cCronQueryDefaultLimit, Length(lEvent.GetRunsBetween(
      maxCron.CronInstantUsToDateTime(lBaseUs), maxCron.CronInstantUsToDateTime(lBaseUs + 12 * cSecondUs),
      High(Integer))), 'large interval range limit');
  finally
    Finish(nil);
  end;
end;

// The grid is independent of preview. Use exact virtual deadlines for intervals,
// and visit every possible nominal quarter-hour (including skipped candidates)
// for cron. The final pass catches extra and missing occurrences in the horizon.
procedure TTestEventPreview.Compare(const aEvent: IMaxCronEvent; const aStartUs, aEndUs, aStepUs: Int64;
  const aLabel: string; const aTimerStarted: Boolean; const aDrainUs: Int64);
var
  lAll, lWindow: TMaxCronPreviewRuns;
  lNowUs, lTickUs: Int64;
  lAllIndex, lWindowIndex: Integer;
begin
  lNowUs := fTimer.UtcUs;
  lAll := aEvent.GetUpcomingRuns(128);
  lWindow := aEvent.GetRunsBetween(maxCron.CronInstantUsToDateTime(aStartUs),
    maxCron.CronInstantUsToDateTime(aEndUs));
  if not aTimerStarted then
    fTimer.Start(fCron);
  if aStepUs = 0 then
    // A catch-up cap paces callback delivery. Flush those tickets before
    // filtering their scheduled instants by the query window.
    fTimer.RunUntil(fTimer.MonoAtUtc(aEndUs - cCronUsPerMs + aDrainUs))
  else begin
    lTickUs := lNowUs;
    while lTickUs < aEndUs do
    begin
      if lTickUs > fTimer.UtcUs then
        fTimer.Advance(lTickUs - fTimer.UtcUs);
      fTimer.Step;
      Inc(lTickUs, aStepUs);
    end;
  end;
  lAllIndex := 0;
  lWindowIndex := 0;
  while (lAllIndex < fCount) and (fFired[lAllIndex].UtcUs < aEndUs) do
  begin
    Assert.IsTrue(lAllIndex < Length(lAll), aLabel + ' missing upcoming occurrence');
    AssertRun(fFired[lAllIndex], lAll[lAllIndex], aLabel + ' upcoming');
    if fFired[lAllIndex].UtcUs >= aStartUs then
    begin
      Assert.IsTrue(lWindowIndex < Length(lWindow), aLabel + ' missing range occurrence');
      AssertRun(fFired[lAllIndex], lWindow[lWindowIndex], aLabel + ' range');
      Inc(lWindowIndex);
    end;
    Inc(lAllIndex);
  end;
  Assert.AreEqual<Integer>(lWindowIndex, Length(lWindow), aLabel + ' extra range occurrence');
  if lAllIndex < Length(lAll) then
    Assert.IsTrue(lAll[lAllIndex].UtcUs >= aEndUs, aLabel + ' extra upcoming occurrence');
end;

function NextSeed(var aSeed: Cardinal): Cardinal;
begin
  aSeed := aSeed xor (aSeed shl 13);
  aSeed := aSeed xor (aSeed shr 17);
  aSeed := aSeed xor (aSeed shl 5);
  Result := aSeed;
end;

procedure TTestEventPreview.GeneratedCron;
const
  cZones: array [0..2] of string = ('LOCAL', 'UTC', 'Europe/Warsaw');
var
  lEvent: IMaxCronEvent;
  lBaseUs, lNowUs: Int64;
  lSeed: Cardinal;
  lSeason, lZoneIndex, lFall, lSpring, lVariant, lCase, lTotalFires: Integer;
  lPlan, lLabel: string;
  lError: TObject;
begin
  lSeed := $61723B9F;
  lCase := 0;
  lTotalFires := 0;
  for lSeason := 0 to 1 do
    for lZoneIndex := 0 to High(cZones) do
      for lFall := 0 to 2 do
        for lSpring := 0 to 1 do
          for lVariant := 0 to 2 do
          begin
            Inc(lCase);
            if lSeason = 0 then
              lBaseUs := UtcUs(2027, 3, 28, 0, 0)
            else
              lBaseUs := UtcUs(2027, 10, 31, 0, 0);
            lNowUs := lBaseUs - 3 * cHourUs;
            if (lVariant = 1) and (lFall = 0) then
              lNowUs := lBaseUs - 51 * cHourUs
            else if (lVariant = 1) and (lFall = 2) then
              lNowUs := lBaseUs - 27 * cHourUs;
            Start(lNowUs);
            lError := nil;
            try
              try
                lPlan := '30 1-4 * * *';
                if lVariant = 1 then
                  lPlan := '0 1-4,22,23 * * * | 30 1-4,22,23 * * *'
                else if lVariant = 2 then
                  lPlan := '0,30 1-4 * * * * 0 ' + IntToStr(2 + NextSeed(lSeed) mod 5);
                lEvent := AddEvent(lPlan, cZones[lZoneIndex]);
                lEvent.DstFallPolicy := TmaxCronDstFallPolicy(lFall);
                lEvent.DstSpringPolicy := TmaxCronDstSpringPolicy(lSpring);
                if (lVariant = 1) and (lSpring = 1) then
                begin
                  lEvent.BlackoutStartTime := EncodeTime(23, 45, 0, 0);
                  lEvent.BlackoutEndTime := EncodeTime(3, 0, 0, 0);
                end;
                if (lVariant = 1) and (lFall = 0) then
                  lEvent.WeekdaysOnly := True;
                if (lVariant = 1) and (lFall = 2) then
                  if lSeason = 0 then
                    lEvent.ExcludedDatesCsv := '2027-03-28'
                  else
                    lEvent.ExcludedDatesCsv := '2027-10-31';
                if lVariant = 2 then
                begin
                  lEvent.ValidFrom := Wall(lBaseUs + 30 * cMinuteUs);
                  lEvent.ValidTo := Wall(lBaseUs + 3 * cHourUs);
                end;
                lEvent.MisfirePolicy := mpCatchUpAll;
                lEvent.Run;
                lLabel := Format('cron case %d (seed 61723B9F, state %x)', [lCase, lSeed]);
                Compare(lEvent, lNowUs + 15 * cMinuteUs, lBaseUs + 7 * cHourUs,
                  15 * cMinuteUs, lLabel);
                Inc(lTotalFires, fCount);
              except
                lError := AcquireExceptionObject;
              end;
            finally
              Finish(lError);
            end;
          end;
  Assert.IsTrue(lTotalFires > 100, 'generated cron exercised real firings');
end;

procedure TTestEventPreview.GeneratedIntervals;
var
  lEvent: IMaxCronEvent;
  lBaseUs, lIntervalUs: Int64;
  lSeed: Cardinal;
  lMode, lCase: Integer;
  lPlan, lLabel: string;
  lError: TObject;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0) + 375 * cCronUsPerMs;
  lSeed := $29CA6201;
  for lMode := 0 to 1 do
    for lCase := 0 to 11 do
    begin
      Start(lBaseUs);
      lError := nil;
      try
        try
          lIntervalUs := (137 + NextSeed(lSeed) mod 2020) * cCronUsPerMs;
          lPlan := '@every ' + IntToStr(lIntervalUs div cCronUsPerMs) + 'ms';
          if lMode = 1 then
            lPlan := lPlan + ' fixed-delay';
          if lCase mod 3 = 0 then
            lPlan := lPlan + ' limit ' + IntToStr(2 + NextSeed(lSeed) mod 5);
          lEvent := AddEvent(lPlan, 'LOCAL');
          if lCase mod 2 = 0 then
            lEvent.ValidFrom := Wall(lBaseUs + 2701 * cCronUsPerMs);
          if lCase mod 4 < 2 then
            lEvent.ValidTo := Wall(lBaseUs + 2701 * cCronUsPerMs + 2 * lIntervalUs);
          lEvent.Run;
          lLabel := Format('interval %d/%d (seed 29CA6201, state %x)', [lMode, lCase, lSeed]);
          Compare(lEvent, lBaseUs + 1733 * cCronUsPerMs, lBaseUs + 8 * cSecondUs, 0, lLabel);
        except
          lError := AcquireExceptionObject;
        end;
      finally
        Finish(lError);
      end;
    end;
end;

procedure TTestEventPreview.GeneratedOverdue;
const
  cPolicies: array [0..2] of TmaxCronMisfirePolicy = (mpCatchUpAll, mpFireOnceNow, mpSkip);
  cPlans: array [0..2] of string = (cEachSecond, '@every 1s', '@every 1s fixed-delay');
var
  lEvent: IMaxCronEvent;
  lBaseUs, lNowUs, lDrainUs: Int64;
  lPlanIndex, lPolicyIndex, lCase: Integer;
  lError: TObject;
begin
  lBaseUs := UtcUs(2027, 1, 1, 12, 0);
  for lPlanIndex := 0 to High(cPlans) do
    for lPolicyIndex := 0 to High(cPolicies) do
      for lCase := 0 to 1 do
      begin
        Start(lBaseUs);
        lError := nil;
        try
          try
            lEvent := AddEvent(cPlans[lPlanIndex], 'LOCAL');
            lEvent.MisfirePolicy := cPolicies[lPolicyIndex];
            lEvent.Run;
            fTimer.Start(fCron);
            lNowUs := lBaseUs + (1 + 3 * lCase) * cSecondUs + 500 * cCronUsPerMs;
            fTimer.Advance(lNowUs - lBaseUs);
            lDrainUs := 0;
            if (lPlanIndex = 1) and (cPolicies[lPolicyIndex] = mpCatchUpAll) then
              lDrainUs := lNowUs - lBaseUs + cSecondUs;
            Compare(lEvent, lNowUs, lNowUs + 12 * cSecondUs, 0,
              Format('overdue %d/%d/%d', [lPlanIndex, lPolicyIndex, lCase]), True, lDrainUs);
          except
            lError := AcquireExceptionObject;
          end;
        finally
          Finish(lError);
        end;
      end;
  CheckReservedCase(cEachSecond + ' 2');
  CheckReservedCase('@every 1s limit 2');
end;

end.
