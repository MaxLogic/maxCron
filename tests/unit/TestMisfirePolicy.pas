unit TestMisfirePolicy;

interface

uses
  System.Classes, System.DateUtils, System.Diagnostics, System.SyncObjs, System.SysUtils,
  DUnitX.TestFramework,
  maxCron;

type
  [TestFixture]
  TTestMisfirePolicy = class
  public
    [Test]
    procedure Misfire_Skip_SkipsExecution;

    [Test]
    procedure Misfire_FireOnceNow_OverridesDefault;

    [Test]
    procedure Misfire_CatchUpAll_Bounded;

    [Test]
    procedure DefaultMisfirePolicy_ImDefault_NormalizesToCatchUpAll;

    [Test]
    procedure DefaultMisfirePolicy_ImDefault_UsesConfiguredCatchUpLimit;

    [TestCase('Bounded', '4,4')]
    [TestCase('AllMissed', '12,10')]
    procedure ExplicitCatchUpAllUsesSchedulerLimit(const aLimit, aExpected: Integer);
  end;

implementation

procedure TTestMisfirePolicy.Misfire_Skip_SkipsExecution;
var
  lCron: TmaxCron;
  lEvt: IMaxCronEvent;
  lCount: Integer;
  lTickTime: TDateTime;
  lSw: TStopwatch;
begin
  lCount := 0;
  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpSkip;

    lEvt := lCron.Add('MisfireSkip');
    lEvt.EventPlan := '* * * * * * * 0';
    lEvt.InvokeMode := imThread;
    lEvt.OnScheduleProc :=
      procedure(Sender: IMaxCronEvent)
      begin
        TInterlocked.Increment(lCount);
      end;
    lEvt.Run;

    lTickTime := IncSecond(lEvt.NextSchedule, 10);
    lCron.TickAt(lTickTime);

    lSw := TStopwatch.StartNew;
    while (lSw.ElapsedMilliseconds < 300) do
      TThread.Sleep(10);

    Assert.AreEqual(0, TInterlocked.CompareExchange(lCount, 0, 0));
    Assert.IsTrue(lEvt.NextSchedule > lTickTime);
  finally
    lCron.Free;
  end;
end;

procedure TTestMisfirePolicy.Misfire_FireOnceNow_OverridesDefault;
var
  lCron: TmaxCron;
  lEvt: IMaxCronEvent;
  lCount: Integer;
  lTickTime: TDateTime;
  lHit: TEvent;
  lWaitRes: TWaitResult;
begin
  lCount := 0;
  lCron := TmaxCron.Create(ctPortable);
  lHit := TEvent.Create(nil, True, False, '');
  try
    lCron.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpSkip;

    lEvt := lCron.Add('MisfireOnce');
    lEvt.EventPlan := '* * * * * * * 0';
    lEvt.InvokeMode := imThread;
    lEvt.MisfirePolicy := TmaxCronMisfirePolicy.mpFireOnceNow;
    lEvt.OnScheduleProc :=
      procedure(Sender: IMaxCronEvent)
      begin
        TInterlocked.Increment(lCount);
        lHit.SetEvent;
      end;
    lEvt.Run;

    lTickTime := IncSecond(lEvt.NextSchedule, 10);
    lCron.TickAt(lTickTime);

    lWaitRes := lHit.WaitFor(2000);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes);
    Assert.AreEqual(1, TInterlocked.CompareExchange(lCount, 0, 0));
    Assert.IsTrue(lEvt.NextSchedule > lTickTime);
  finally
    lHit.Free;
    lCron.Free;
  end;
end;

procedure TTestMisfirePolicy.Misfire_CatchUpAll_Bounded;
var
  lCron: TmaxCron;
  lEvt: IMaxCronEvent;
  lCount: Integer;
  lTickTime: TDateTime;
  lDone: TEvent;
  lWaitRes: TWaitResult;
begin
  lCount := 0;
  lCron := TmaxCron.Create(ctPortable);
  lDone := TEvent.Create(nil, True, False, '');
  try
    lCron.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpCatchUpAll;
    lCron.DefaultMisfireCatchUpLimit := 3;

    lEvt := lCron.Add('MisfireCatchUp');
    lEvt.EventPlan := '* * * * * * * 0';
    lEvt.InvokeMode := imThread;
    lEvt.OnScheduleProc :=
      procedure(Sender: IMaxCronEvent)
      begin
        if TInterlocked.Increment(lCount) >= 3 then
          lDone.SetEvent;
      end;
    lEvt.Run;

    lTickTime := IncSecond(lEvt.NextSchedule, 5);
    lCron.TickAt(lTickTime);

    lWaitRes := lDone.WaitFor(2000);
    Assert.AreEqual(TWaitResult.wrSignaled, lWaitRes);
    TThread.Sleep(200);
    Assert.AreEqual(3, TInterlocked.CompareExchange(lCount, 0, 0));
    Assert.IsTrue(lEvt.NextSchedule < lTickTime);
  finally
    lDone.Free;
    lCron.Free;
  end;
end;

procedure TTestMisfirePolicy.DefaultMisfirePolicy_ImDefault_NormalizesToCatchUpAll;
var
  lCron: TmaxCron;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpDefault;
    Assert.AreEqual(TmaxCronMisfirePolicy.mpCatchUpAll, lCron.DefaultMisfirePolicy);
  finally
    lCron.Free;
  end;
end;

procedure TTestMisfirePolicy.DefaultMisfirePolicy_ImDefault_UsesConfiguredCatchUpLimit;
var
  lCron: TmaxCron;
  lEvt: IMaxCronEvent;
  lCount: Integer;
  lTickTime: TDateTime;
begin
  lCount := 0;
  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpDefault;
    lCron.DefaultMisfireCatchUpLimit := 3;

    lEvt := lCron.Add('MisfireDefaultPolicyNormalization');
    lEvt.EventPlan := '* * * * * * * 0';
    lEvt.InvokeMode := imMainThread;
    lEvt.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCount);
      end;
    lEvt.Run;

    lTickTime := IncSecond(lEvt.NextSchedule, 5);
    lCron.TickAt(lTickTime);

    Assert.AreEqual(3, lCount, 'Expected catch-up to honor DefaultMisfireCatchUpLimit after normalization');
    Assert.IsTrue(lEvt.NextSchedule < lTickTime);
  finally
    lCron.Free;
  end;
end;


procedure TTestMisfirePolicy.ExplicitCatchUpAllUsesSchedulerLimit(const aLimit, aExpected: Integer);
var
  lCron: TmaxCron;
  lExplicit, lInherited: IMaxCronEvent;
  lExplicitCount, lInheritedCount: Integer;
  lDueUtcUs: Int64;
begin
  lExplicitCount := 0;
  lInheritedCount := 0;
  lDueUtcUs := CronDateTimeToInstantUs(EncodeDateTime(2027, 2, 15, 12, 0, 0, 0));
  SetMaxCronUtcClockHook(function: Int64 begin Result := lDueUtcUs - 1000000; end);
  try
    lCron := TmaxCron.Create(ctPortable);
    try
      lCron.DefaultMisfireCatchUpLimit := aLimit;
      lInherited := lCron.Add('implicit catch-up');
      lInherited.EventPlan := '* * * * * * * 0';
      lInherited.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          Inc(lInheritedCount);
        end;
      lExplicit := lCron.Add('explicit catch-up');
      lExplicit.EventPlan := lInherited.EventPlan;
      lExplicit.MisfirePolicy := mpCatchUpAll;
      lExplicit.OnScheduleProc :=
        procedure(aSender: IMaxCronEvent)
        begin
          Inc(lExplicitCount);
        end;
      lInherited.Run;
      lExplicit.Run;

      lCron.TickAtUtcUs(lDueUtcUs + 9000000);
      Assert.AreEqual(aExpected, lInheritedCount, 'the inherited policy should honor the limit');
      Assert.AreEqual(aExpected, lExplicitCount, 'the explicit policy should honor the same limit');

      lCron.DefaultMisfirePolicy := mpSkip;
      lExplicitCount := 0;
      lInheritedCount := 0;
      lInherited.Stop;
      lExplicit.Stop;
      lInherited.Run;
      lExplicit.Run;
      lCron.TickAtUtcUs(lDueUtcUs + 9000000);
      Assert.AreEqual(0, lInheritedCount, 'an inherited skip policy should stay in effect');
      Assert.AreEqual(aExpected, lExplicitCount, 'an explicit policy should override the default policy only');
    finally
      lInherited := nil;
      lExplicit := nil;
      lCron.Free;
    end;
  finally
    SetMaxCronUtcClockHook(nil);
  end;
end;

end.
