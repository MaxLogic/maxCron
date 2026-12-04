unit TestPersistenceRecovery;

interface

uses
  System.DateUtils, System.SysUtils,
  DUnitX.TestFramework,
  maxCron;

type
  TInMemoryScheduleStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fEvents: TArray<TMaxCronPersistedEvent>;
  public
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  [TestFixture]
  TTestPersistenceRecovery = class
  private
    function FindEventByName(const aEvents: TArray<IMaxCronEvent>; const aName: string): IMaxCronEvent;
  public
    [Test]
    procedure Restart_RestoresEventsAndSchedules;
    [Test]
    procedure ExceptPlanAndUnion_RoundTrip;
    [Test]
    procedure LegacyRowWithoutExceptPlan;
    [Test]
    procedure InvalidExceptPlan_PrevalidatedBeforeBinding;
    [Test]
    procedure LegacySavedDueRespectsExceptPlan;
  end;

implementation

uses
  maxCron.Internal.TimeZone, TestVirtualTimer;

function PersistenceUtcUs(const aDay, aHour: Word): Int64;
begin
  Result := CronDateTimeToInstantUs(EncodeDateTime(2027, 3, aDay, aHour, 0, 0, 0));
end;

function PersistenceHostWall(const aUtcUs: Int64): TDateTime;
begin
  Result := CronMsToDateTime(CronSystemZoneRules.UtcToLocalMs(aUtcUs div cCronUsPerMs));
end;

procedure TTestPersistenceRecovery.ExceptPlanAndUnion_RoundTrip;
const
  cPlan = '0 9 * * * | 0 11 * * *';
  cExcept = '0 9 1 * * | 0 11 2 * *';
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lStore: IMaxCronScheduleStore;
  lEvent: IMaxCronEvent;
  lRows: TArray<TMaxCronPersistedEvent>;
  lRuns: TMaxCronPreviewRuns;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, PersistenceUtcUs(1, 0));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lStore := TInMemoryScheduleStore.Create;
    lCron.ScheduleStore := lStore;
    lEvent := lCron.Add('Daily union');
    lEvent.TimeZoneId := 'UTC';
    lEvent.EventPlan := cPlan;
    lEvent.ExceptPlan := cExcept;
    lEvent.Run;
    Assert.AreEqual(PersistenceHostWall(PersistenceUtcUs(1, 11)), lEvent.NextSchedule, 0.0);
    Assert.AreEqual(1, lCron.SaveScheduleState);
    Assert.IsTrue(lStore.TryLoad(lRows));
    Assert.AreEqual(cExcept, lRows[0].ExceptPlan);
    Assert.AreEqual(1, lCron.RestoreScheduleState);
    lEvent := FindEventByName(lCron.Snapshot, 'Daily union');
    Assert.IsNotNull(lEvent);
    Assert.AreEqual(cPlan, lEvent.EventPlan);
    Assert.AreEqual(cExcept, lEvent.ExceptPlan);
    Assert.AreEqual(PersistenceHostWall(PersistenceUtcUs(1, 11)), lEvent.NextSchedule, 0.0);
    lRuns := lEvent.GetUpcomingRuns(3);
    Assert.AreEqual(3, Integer(Length(lRuns)));
    Assert.AreEqual(PersistenceUtcUs(1, 11), lRuns[0].UtcUs);
    Assert.AreEqual(PersistenceUtcUs(2, 9), lRuns[1].UtcUs);
    Assert.AreEqual(PersistenceUtcUs(3, 9), lRuns[2].UtcUs);
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;

procedure TTestPersistenceRecovery.LegacyRowWithoutExceptPlan;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lStore: IMaxCronScheduleStore;
  lEvent: IMaxCronEvent;
  lRow: TMaxCronPersistedEvent;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, PersistenceUtcUs(1, 0));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lStore := TInMemoryScheduleStore.Create;
    lCron.ScheduleStore := lStore;
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'Legacy row';
    lRow.EventPlan := '0 9 * * *';
    lRow.TimeZoneId := 'UTC';
    lRow.Enabled := True;
    lStore.Save([lRow]);
    Assert.AreEqual(1, lCron.RestoreScheduleState);
    lEvent := FindEventByName(lCron.Snapshot, lRow.Name);
    Assert.IsNotNull(lEvent);
    Assert.IsTrue(lEvent.Enabled);
    Assert.AreEqual('', lEvent.ExceptPlan);
    Assert.AreEqual(PersistenceHostWall(PersistenceUtcUs(1, 9)), lEvent.NextSchedule, 0.0);
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;

procedure TTestPersistenceRecovery.InvalidExceptPlan_PrevalidatedBeforeBinding;
var
  lCron: TmaxCron;
  lStore: IMaxCronScheduleStore;
  lOriginal: IMaxCronEvent;
  lFirst, lInvalid: TMaxCronPersistedEvent;
  lBinderCalls: Integer;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lStore := TInMemoryScheduleStore.Create;
    lCron.ScheduleStore := lStore;
    lOriginal := lCron.Add('Already registered');
    lOriginal.EventPlan := '0 9 * * *';
    lOriginal.Run;
    lFirst := Default(TMaxCronPersistedEvent);
    lFirst.Name := 'Bindable row';
    lFirst.Dialect := cdMaxCron;
    lFirst.EventPlan := '0 9 * * *';
    lInvalid := lFirst;
    lInvalid.Name := 'Invalid row';
    lInvalid.ExceptPlan := '0 9 1 * * |';
    lStore.Save([lFirst, lInvalid]);
    lBinderCalls := 0;
    try
      lCron.RestoreScheduleState(True,
        procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
        begin
          Inc(lBinderCalls);
        end);
      Assert.Fail('Restore accepted an invalid exclusion');
    except
      on E: Exception do Assert.AreEqual('Cron plan must have at least 5 fields', E.Message);
    end;
    Assert.AreEqual(0, lBinderCalls);
    Assert.AreEqual(1, Integer(Length(lCron.Snapshot)));
    Assert.IsTrue(lCron.Snapshot[0] = lOriginal);
    Assert.IsTrue(lOriginal.Enabled);
  finally
    lCron.Free;
  end;
end;

procedure TTestPersistenceRecovery.LegacySavedDueRespectsExceptPlan;
var
  lTimer: TVirtualTimer;
  lCron: TmaxCron;
  lStore: IMaxCronScheduleStore;
  lEvent: IMaxCronEvent;
  lRow: TMaxCronPersistedEvent;
begin
  lTimer := TVirtualTimer.Create(cVirtualStartMonoUs, PersistenceUtcUs(1, 0));
  lCron := nil;
  try
    lCron := TmaxCron.Create(ctPortable);
    lStore := TInMemoryScheduleStore.Create;
    lCron.ScheduleStore := lStore;
    lRow := Default(TMaxCronPersistedEvent);
    lRow.Name := 'Saved due';
    lRow.EventPlan := '0 9 * * *';
    lRow.ExceptPlan := '0 9 1 * *';
    lRow.TimeZoneId := 'UTC';
    lRow.Enabled := True;
    lRow.NextSchedule := PersistenceHostWall(PersistenceUtcUs(1, 9));
    lStore.Save([lRow]);
    Assert.AreEqual(1, lCron.RestoreScheduleState);
    lEvent := FindEventByName(lCron.Snapshot, lRow.Name);
    Assert.IsNotNull(lEvent);
    Assert.IsTrue(lEvent.Enabled);
    Assert.AreEqual(PersistenceHostWall(PersistenceUtcUs(2, 9)), lEvent.NextSchedule, 0.0);
  finally
    FinishVirtualScenario(lTimer, lCron, nil);
  end;
end;

procedure TInMemoryScheduleStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
var
  lIndex: Integer;
begin
  SetLength(fEvents, Length(aEvents));
  for lIndex := 0 to Length(aEvents) - 1 do
    fEvents[lIndex] := aEvents[lIndex];
end;

function TInMemoryScheduleStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
var
  lIndex: Integer;
begin
  SetLength(aEvents, Length(fEvents));
  for lIndex := 0 to Length(fEvents) - 1 do
    aEvents[lIndex] := fEvents[lIndex];
  Result := Length(aEvents) > 0;
end;

function TTestPersistenceRecovery.FindEventByName(const aEvents: TArray<IMaxCronEvent>; const aName: string): IMaxCronEvent;
var
  lEvent: IMaxCronEvent;
  lIndex: Integer;
begin
  Result := nil;
  for lIndex := 0 to Length(aEvents) - 1 do
  begin
    lEvent := aEvents[lIndex];
    if (lEvent <> nil) and SameText(lEvent.Name, aName) then
      Exit(lEvent);
  end;
end;

procedure TTestPersistenceRecovery.Restart_RestoresEventsAndSchedules;
var
  lStore: IMaxCronScheduleStore;
  lCron: TmaxCron;
  lRestoredCron: TmaxCron;
  lPrimary: IMaxCronEvent;
  lSecondary: IMaxCronEvent;
  lBefore: TArray<IMaxCronEvent>;
  lAfter: TArray<IMaxCronEvent>;
  lBeforePrimary: IMaxCronEvent;
  lBeforeSecondary: IMaxCronEvent;
  lAfterPrimary: IMaxCronEvent;
  lAfterSecondary: IMaxCronEvent;
  lPrevious: IMaxCronEvent;
  lBeforeNextSchedule: TDateTime;
  lSavedCount: Integer;
  lRestoredCount: Integer;
begin
  lStore := TInMemoryScheduleStore.Create;

  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.ScheduleStore := lStore;

    lPrimary := lCron.Add('PersistentPrimary');
    lPrimary.EventPlan := '* * * * * * * 0';
    lPrimary.InvokeMode := imMainThread;
    lPrimary.OverlapMode := omSerialize;
    lPrimary.TimeZoneId := 'UTC+01:00';
    lPrimary.RetryMaxAttempts := 2;
    lPrimary.RetryInitialDelayMs := 10;
    lPrimary.RetryBackoffMultiplier := 2.0;
    lPrimary.RetryMaxDelayMs := 40;
    lPrimary.Tag := 101;
    lPrimary.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
      end;
    lPrimary.Run;

    lCron.TickAt(lPrimary.NextSchedule);
    Assert.AreEqual(UInt64(1), lPrimary.NumOfExecutionsPerformed,
      'Expected one execution before persisting');

    lSecondary := lCron.Add('PersistentSecondary');
    lSecondary.EventPlan := '0 0 1 1 * 2099 0 0';
    lSecondary.InvokeMode := imThread;
    lSecondary.OverlapMode := omSkipIfRunning;
    lSecondary.Tag := 202;
    lSecondary.Run;
    lSecondary.Stop;

    lBefore := lCron.Snapshot;
    lBeforePrimary := FindEventByName(lBefore, 'PersistentPrimary');
    lBeforeSecondary := FindEventByName(lBefore, 'PersistentSecondary');
    Assert.IsNotNull(lBeforePrimary, 'Expected primary event in pre-save snapshot');
    Assert.IsNotNull(lBeforeSecondary, 'Expected secondary event in pre-save snapshot');

    // Read the live deadline before retiring the source scheduler and its events.
    lBeforeNextSchedule := lBeforePrimary.NextSchedule;
    Assert.IsTrue(lBeforeNextSchedule > 0, 'Expected a live primary deadline before saving');
    lSavedCount := lCron.SaveScheduleState;
    Assert.AreEqual(2, lSavedCount, 'Expected two events to be saved');
  finally
    lCron.Free;
  end;

  lRestoredCron := TmaxCron.Create(ctPortable);
  try
    lRestoredCron.ScheduleStore := lStore;
    lPrevious := lRestoredCron.Add('PersistentPrimary');
    lPrevious.EventPlan := '0 * * * *';
    lPrevious.Run;
    lRestoredCount := lRestoredCron.RestoreScheduleState;
    Assert.AreEqual(2, lRestoredCount, 'Expected two events to be restored');

    lAfter := lRestoredCron.Snapshot;
    Assert.AreEqual<NativeInt>(2, Length(lAfter), 'Expected restored scheduler to contain two events');

    lAfterPrimary := FindEventByName(lAfter, 'PersistentPrimary');
    lAfterSecondary := FindEventByName(lAfter, 'PersistentSecondary');
    Assert.IsNotNull(lAfterPrimary, 'Expected primary event after restore');
    Assert.IsNotNull(lAfterSecondary, 'Expected secondary event after restore');
    Assert.IsTrue(lAfterPrimary <> lPrevious, 'Replacement installs a new event with the same name');
    Assert.IsFalse(lPrevious.Enabled, 'The old event is retired');
    Assert.IsTrue(lAfterPrimary.Enabled, 'The replacement stays enabled');

    Assert.AreEqual(lBeforePrimary.EventPlan, lAfterPrimary.EventPlan, 'Primary plan should be restored');
    Assert.AreEqual(Integer(lBeforePrimary.InvokeMode), Integer(lAfterPrimary.InvokeMode),
      'Primary invoke mode should be restored');
    Assert.AreEqual(Integer(lBeforePrimary.OverlapMode), Integer(lAfterPrimary.OverlapMode),
      'Primary overlap mode should be restored');
    Assert.AreEqual(lBeforePrimary.TimeZoneId, lAfterPrimary.TimeZoneId, 'Primary timezone should be restored');
    Assert.AreEqual(lBeforePrimary.Tag, lAfterPrimary.Tag, 'Primary tag should be restored');
    Assert.AreEqual(lBeforePrimary.NumOfExecutionsPerformed, lAfterPrimary.NumOfExecutionsPerformed,
      'Primary execution counter should be restored');
    Assert.IsTrue(Abs(lAfterPrimary.NextSchedule - lBeforeNextSchedule) < (1 / (24 * 60 * 60)),
      'Primary next schedule should restore without drift');

    Assert.AreEqual(lBeforeSecondary.EventPlan, lAfterSecondary.EventPlan, 'Secondary plan should be restored');
    Assert.AreEqual(lBeforeSecondary.Tag, lAfterSecondary.Tag, 'Secondary tag should be restored');
    Assert.IsFalse(lAfterSecondary.Enabled, 'Secondary enabled-state should remain disabled after restore');
  finally
    lRestoredCron.Free;
  end;
end;

end.
