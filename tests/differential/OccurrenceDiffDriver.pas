unit OccurrenceDiffDriver;

{$I maxCron.inc}

interface

uses
  Classes,
  OccurrenceDiffScenarios;

procedure TraceScenario(const aTrace: TStream; const aSeed: string; const aScenario: TScenario);

implementation

uses
  SysUtils,
  Windows,
  maxCron;

type
  TMemoryStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fEvents: TArray<TMaxCronPersistedEvent>;
    fHasSnapshot: Boolean;
  public
    Trace: string;
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  TScenarioDriver = class
  private
    fCron: TmaxCron;
    fStore: TMemoryStore;
    fStoreRef: IMaxCronScheduleStore;
    fUtc, fMono: Int64;
    fCallbacks, fSeed: string;
    fCounts: TMaxCronExecutionCountsForTests;
    procedure Callback(Sender: IMaxCronEvent);
    procedure Bind(const aEvent: IMaxCronEvent);
    function Execute(const aOp: TOperation): string;
    function Restore: Integer;
    function Snapshot: string;
  public
    constructor Create(const aSeed: string; const aScenario: TScenario);
    destructor Destroy; override;
    procedure Run(const aTrace: TStream; const aScenario: TScenario);
  end;

  EHarnessError = class(Exception);

function Number(const aValue: Int64): string;
begin
  Result := IntToStr(aValue) + ',';
end;

function Unsigned(const aValue: UInt64): string;
begin
  Result := UIntToStr(aValue) + ',';
end;

function Bits(const aValue: Double): string;
var
  lBits: UInt64;
begin
  Move(aValue, lBits, SizeOf(lBits));
  Result := IntToHex(lBits, 16) + ',';
end;

function TextField(const aValue: string): string;
var
  lBytes: UTF8String;
  i: Integer;
begin
  // Hex framing keeps every operation on one ASCII line, including multiline errors.
  lBytes := UTF8Encode(aValue);
  Result := IntToStr(Length(lBytes)) + ':';
  for i := 1 to Length(lBytes) do
    Result := Result + IntToHex(Byte(lBytes[i]), 2);
  Result := Result + ',';
end;

function Canonical(const aRow: TMaxCronPersistedEvent): string;
var
  lDue: Int64;
begin
  Result := TextField(aRow.Name) + TextField(aRow.EventPlan) + Number(Ord(aRow.Enabled)) +
    Number(Ord(aRow.InvokeMode)) + Number(Ord(aRow.OverlapMode)) + Number(Ord(aRow.DayMatchMode)) +
    Number(Ord(aRow.Dialect)) + Number(Ord(aRow.MisfirePolicy)) + TextField(aRow.TimeZoneId) +
    Number(Ord(aRow.DstSpringPolicy)) + Number(Ord(aRow.DstFallPolicy)) + Number(Ord(aRow.WeekdaysOnly)) +
    TextField(aRow.ExcludedDatesCsv) + Bits(aRow.BlackoutStartTime) + Bits(aRow.BlackoutEndTime) +
    Bits(aRow.ValidFrom) + Bits(aRow.ValidTo) + Number(aRow.Tag) + Unsigned(aRow.NumOfExecutionsPerformed) +
    Bits(aRow.LastExecution) + Bits(aRow.NextSchedule) + Number(Ord(aRow.NextScheduleNeedsResolve)) +
    Number(aRow.RetryMaxAttempts) + Number(aRow.RetryInitialDelayMs) + Bits(aRow.RetryBackoffMultiplier) +
    Number(aRow.RetryMaxDelayMs) + Bits(aRow.CompletedThrough) + Number(Ord(aRow.Paused)) +
    Number(aRow.PausedRemainingMs) + Number(Ord(aRow.Scope)) + Number(Ord(aRow.CrashPolicy)) +
    TextField(aRow.HolidayCalendarId) + TextField(aRow.ExceptPlan) + Number(aRow.DetachedIntervalJournalVersion) +
    Number(Length(aRow.DetachedIntervalDueUtcMs));
  for lDue in aRow.DetachedIntervalDueUtcMs do
    Result := Result + Number(lDue);
end;

procedure TMemoryStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
var
  i: Integer;
begin
  fEvents := Copy(aEvents);
  fHasSnapshot := True;
  Trace := Trace + '[' + Number(Length(aEvents));
  for i := 0 to High(fEvents) do
  begin
    fEvents[i].DetachedIntervalDueUtcMs := Copy(aEvents[i].DetachedIntervalDueUtcMs);
    Trace := Trace + '{' + Canonical(aEvents[i]) + '}';
  end;
  Trace := Trace + ']';
end;

function TMemoryStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
var
  i: Integer;
begin
  aEvents := Copy(fEvents);
  for i := 0 to High(aEvents) do
    aEvents[i].DetachedIntervalDueUtcMs := Copy(fEvents[i].DetachedIntervalDueUtcMs);
  Result := fHasSnapshot;
end;

function EventName(const aIndex: Integer): string;
begin
  Result := 'e' + IntToStr(aIndex);
end;

procedure TScenarioDriver.Callback(Sender: IMaxCronEvent);
var
  lUtc, lDue: Int64;
  lRun: TMaxCronRunInfo;
  lOccurrence: Boolean;
begin
  lOccurrence := CurrentMaxCronOccurrenceForTests(lUtc, lDue);
  TryGetCurrentCronRun(lRun);
  fCallbacks := fCallbacks + '{' + TextField(Sender.Name) + Number(Ord(lOccurrence)) +
    Number(lUtc) + Number(lDue) + Number(Ord(lRun.Kind)) + Number(lRun.Attempt) + '}';
end;

procedure TScenarioDriver.Bind(const aEvent: IMaxCronEvent);
begin
  aEvent.InvokeMode := imMainThread;
  aEvent.OnScheduleEvent := Callback;
end;

constructor TScenarioDriver.Create(const aSeed: string; const aScenario: TScenario);
var
  i: Integer;
  lEvent: IMaxCronEvent;
begin
  inherited Create;
  fSeed := aSeed;
  fUtc := CronDateTimeToInstantUs(EncodeDate(2026, 11, 21));
  fMono := 100000000;
  fCounts := GetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := fUtc; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := fUtc; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMono; end);
  fStore := TMemoryStore.Create;
  fStoreRef := fStore;
  fCron := TmaxCron.Create(ctPortable);
  fCron.ScheduleStore := fStoreRef;
  for i := 0 to High(aScenario.Events) do
  begin
    lEvent := fCron.Add(EventName(i));
    lEvent.TimeZoneId := 'UTC';
    lEvent.EventPlan := aScenario.Events[i].Plan;
    lEvent.OverlapMode := aScenario.Events[i].Overlap;
    lEvent.MisfirePolicy := aScenario.Events[i].Misfire;
    Bind(lEvent);
    lEvent.Run;
  end;
end;

destructor TScenarioDriver.Destroy;
begin
  try
    if fCron <> nil then
    begin
      fCron.Free;
    end;
  finally
    SetMaxCronUtcClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    inherited Destroy;
  end;
end;

procedure DrainPump;
var
  i: Integer;
begin
  for i := 1 to 10000 do
    if not CheckSynchronize then
      Exit;
  raise EHarnessError.Create('Pump exceeded 10000 iterations');
end;

procedure WorkerTick(const aCron: TmaxCron; const aUtc: Int64);
var
  lThread: TThread;
  lError: TObject;
begin
  lError := nil;
  lThread := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        aCron.TickAtUtcUs(aUtc);
      except
        lError := AcquireExceptionObject;
      end;
    end);
  lThread.FreeOnTerminate := False;
  try
    lThread.Start;
    // TThread.WaitFor on the main thread may run queued callbacks.
    if WaitForSingleObject(lThread.Handle, INFINITE) <> WAIT_OBJECT_0 then
      raise EHarnessError.Create('Failed waiting for worker tick');
  finally
    lThread.Free;
  end;
  if lError <> nil then
    raise lError;
end;

function TScenarioDriver.Restore: Integer;
var
  lNew, lOld: TmaxCron;
begin
  lNew := TmaxCron.Create(ctPortable);
  try
    lNew.ScheduleStore := fStoreRef;
    Result := lNew.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        Bind(aEvent);
      end);
    DrainPump;
    lOld := fCron;
    fCron := lNew;
    lNew := nil;
    lOld.Free;
  finally
    lNew.Free;
  end;
end;

function TScenarioDriver.Execute(const aOp: TOperation): string;
var
  lEvent, lItem: IMaxCronEvent;
begin
  Result := 'ok';
  case aOp.Kind of
    TickMain, TickWorker:
      begin
        Inc(fUtc, aOp.Value);
        Inc(fMono, aOp.Value);
        if aOp.Kind = TickMain then
          fCron.TickAtUtcUs(fUtc)
        else
          WorkerTick(fCron, fUtc);
      end;
    Pump: DrainPump;
    Save: Result := IntToStr(fCron.SaveScheduleState);
    TOperationKind.Restore: Result := IntToStr(Restore);
    RunNow, Pause, Resume:
      begin
        for lItem in fCron.Snapshot do
          if lItem.Name = EventName(aOp.EventIndex) then
          begin
            lEvent := lItem;
            Break;
          end;
        if lEvent = nil then
          Exit('absent');
        case aOp.Kind of
          RunNow: Result := IntToStr(Ord(lEvent.RunNow));
          Pause: Result := IntToStr(Ord(lEvent.Pause));
          Resume: Result := IntToStr(Ord(lEvent.Resume));
        else
          raise EHarnessError.Create('Unexpected event operation');
        end;
      end;
  end;
end;

function TScenarioDriver.Snapshot: string;
var
  lEvent: IMaxCronEvent;
  lCounts: TMaxCronExecutionCountsForTests;
begin
  Result := '';
  for lEvent in fCron.Snapshot do
    Result := Result + '{' + TextField(lEvent.Name) + Number(Ord(lEvent.Enabled)) +
      Number(Ord(lEvent.Paused)) + Unsigned(lEvent.NumOfExecutionsPerformed) +
      Bits(lEvent.NextSchedule) + Bits(lEvent.LastExecution) +
      Unsigned(GetMaxCronExecutionChargesForTests(lEvent)) + Number(GetMaxCronCompletedThroughForTests(lEvent)) + '}';
  lCounts := GetMaxCronExecutionCountsForTests;
  Result := Result + '|' + Number(lCounts.Admitted - fCounts.Admitted) +
    Number(lCounts.Completed - fCounts.Completed) + Number(lCounts.RolledBack - fCounts.RolledBack) +
    Number(lCounts.Discarded - fCounts.Discarded) + Number(lCounts.LostClaims - fCounts.LostClaims) +
    Number(lCounts.StaleFinishes - fCounts.StaleFinishes) + Number(lCounts.Leaked - fCounts.Leaked) +
    Number(lCounts.OrphanedFollowers - fCounts.OrphanedFollowers);
end;

procedure TraceLine(const aTrace: TStream; const aLine: string);
var
  lBytes: UTF8String;
begin
  lBytes := UTF8Encode(aLine + #10);
  aTrace.WriteBuffer(lBytes[1], Length(lBytes));
end;

procedure TScenarioDriver.Run(const aTrace: TStream; const aScenario: TScenario);
var
  lOps, lResult: string;
  lOp: TOperation;
  lSpec: TEventSpec;
  i: Integer;
begin
  lOps := '';
  for lSpec in aScenario.Events do
    lOps := lOps + '[' + lSpec.Plan + ',' + Number(Ord(lSpec.Overlap)) + Number(Ord(lSpec.Misfire)) + ']';
  for lOp in aScenario.Operations do
    lOps := lOps + ' ' + lOp.Describe;
  TraceLine(aTrace, fSeed + '|ops|' + lOps + ' Pump(final)');
  for i := 0 to Length(aScenario.Operations) do
  begin
    if i < Length(aScenario.Operations) then
      lOp := aScenario.Operations[i]
    else begin
      lOp := Default(TOperation);
      lOp.Kind := Pump;
    end;
    fCallbacks := '';
    fStore.Trace := '';
    try
      lResult := Execute(lOp);
    except
      on E: EHarnessError do
        raise;
      on E: Exception do
        lResult := 'exception,' + TextField(string(E.ClassName)) + TextField(E.Message);
    end;
    TraceLine(aTrace, fSeed + '|' + IntToStr(i + 1) + '|' + lOp.Describe + '|' + lResult + '|' +
      fCallbacks + '|' + Snapshot + '|' + fStore.Trace);
  end;
end;

procedure TraceScenario(const aTrace: TStream; const aSeed: string; const aScenario: TScenario);
var
  lDriver: TScenarioDriver;
begin
  try
    lDriver := TScenarioDriver.Create(aSeed, aScenario);
    try
      lDriver.Run(aTrace, aScenario);
    finally
      lDriver.Free;
    end;
  except
    on E: Exception do
      raise EHarnessError.Create('Seed ' + aSeed + ': ' + E.ClassName + ': ' + E.Message);
  end;
end;

end.
