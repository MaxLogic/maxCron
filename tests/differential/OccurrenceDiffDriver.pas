unit OccurrenceDiffDriver;

{$I maxCron.inc}

interface

uses
  Classes,
  OccurrenceDiffScenarios;

procedure TraceScenario(const aTrace: TStream; const aSeed: string; const aScenario: TScenario);
procedure TraceLine(const aTrace: TStream; const aLine: string);
procedure CheckPumpBound(const aSeed: string);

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

  TCallbackArm = record
    Remaining: Integer;
    Behavior: TCallbackBehavior;
  end;

  TJournalObservation = record
    EventName: string;
    IsDetachedOnly, Interrupted, AllowInlineFirst: Boolean;
    Step, InlineCount: Integer;
    Predicted, Delivered: TArray<Int64>;
  end;

  TScenarioDriver = class
  private
    fCron: TmaxCron;
    fStore: TMemoryStore;
    fStoreRef: IMaxCronScheduleStore;
    fUtc, fMono, fWallOffset: Int64;
    fScenario: TScenario;
    fArms: array of TCallbackArm;
    fStep, fSavePoint: Integer;
    fOperation: TOperationKind;
    fSaveEvent, fEligibilityEvent: string;
    fEligibilityOffset: Int64;
    fFailStart: Boolean;
    fObservation: TJournalObservation;
    fCallbacks, fSeed: string;
    fCounts: TMaxCronExecutionCountsForTests;
    {$IFNDEF FPC}
    fPreviousExceptionHandler: TNotifyEvent;
    fExceptionHandlerSet: Boolean;
    procedure HandleQueuedException(Sender: TObject);
    {$ENDIF}
    procedure TraceException(const aError: TObject);
    function HasQueuedWork: Boolean;
    function WallTime(const aUtcUs: Int64): TDateTime;
    procedure Admission(const aEvent: IMaxCronEvent; const aPoint: Integer);
    procedure Eligibility(const aEvent: IMaxCronEvent; const aPass: Integer);
    procedure BeforeDispatch(const aMode: TmaxCronInvokeMode);
    procedure FinishObservation(const aTrace: TStream; const aComplete: Boolean);
    procedure SeedJournal(const aCount: Integer);
    procedure EditEvent(const aEvent: IMaxCronEvent; const aEdit: TEditKind; const aValue: Int64);
    procedure Callback(Sender: IMaxCronEvent);
    procedure DeadLetter(Sender: IMaxCronEvent; const aErrorText: string; const aAttemptCount: Integer);
    procedure Bind(const aEvent: IMaxCronEvent);
    function Execute(const aOp: TOperation): string;
    function Restore: Integer;
    function Snapshot: string;
    {$IFDEF DIFF_CANDIDATE}
    procedure CheckLedgers(const aOp: string);
    {$ENDIF}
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

function EventPlanAt(const aIndex: Integer): string;
const
  cPeriods: array[0..2] of Integer = (200, 500, 1000);
begin
  if aIndex = 6 then
    Exit('* * * * * * * 0');
  Result := IntervalPlan(cPeriods[aIndex mod 3], 0, aIndex >= 3);
end;

function EventName(const aIndex: Integer): string;
begin
  Result := 'e' + IntToStr(aIndex);
end;

procedure TScenarioDriver.Callback(Sender: IMaxCronEvent);
var
  lUtc, lDue: Int64;
  lRun: TMaxCronRunInfo;
  lOccurrence, lPlanChanged: Boolean;
  lArm: TCallbackArm;
  lLast: Integer;
  lIndex: Integer;
  lActionResult: string;
begin
  // The scheduler swallows callback exceptions: trace every one, also from the reads below.
  try
    lOccurrence := CurrentMaxCronOccurrenceForTests(lUtc, lDue);
    TryGetCurrentCronRun(lRun);
    fCallbacks := fCallbacks + '{' + TextField(Sender.Name) + Number(Ord(lOccurrence)) +
      Number(lUtc) + Number(lDue) + Number(Ord(lRun.Kind)) + Number(lRun.Attempt) + '}';
    if lOccurrence and (lRun.Kind = rkScheduled) and (Sender.Name = fObservation.EventName) then
    begin
      lLast := Length(fObservation.Delivered);
      SetLength(fObservation.Delivered, lLast + 1);
      fObservation.Delivered[lLast] := lUtc div cCronUsPerMs;
    end;
    lIndex := StrToInt(Copy(Sender.Name, 2, MaxInt));
    lArm := fArms[lIndex];
    if lArm.Remaining = 0 then
      Exit;
    Dec(fArms[lIndex].Remaining);
    fCallbacks := fCallbacks + 'arm=' + Number(Ord(lArm.Behavior));
    case lArm.Behavior of
      cbNormal: Exit;
      cbRaise: raise Exception.Create('Armed callback failure');
      cbRunNow: lActionResult := 'RunNow=' + Number(Ord(Sender.RunNow));
      cbPause: lActionResult := 'Pause=' + Number(Ord(Sender.Pause));
      cbDisable:
        begin
          Sender.Enabled := False;
          // Even an automatically disabled event can still owe detached work.
          if Sender.Name = fObservation.EventName then
            fObservation.Interrupted := True;
        end;
      cbValidTo: Sender.ValidTo := WallTime(fUtc - cCronUsPerMs);
      cbOverlap: Sender.OverlapMode := omSerializeCoalesce;
      cbPlan:
        begin
          lPlanChanged := Sender.EventPlan <> EventPlanAt(3);
          Sender.EventPlan := EventPlanAt(3);
          if lPlanChanged and (Sender.Name = fObservation.EventName) then
            fObservation.Interrupted := True;
        end;
      cbSave: lActionResult := 'Save=' + Number(fCron.SaveScheduleState);
    end;
    // RunNow can append a nested callback before returning to this call.
    fCallbacks := fCallbacks + lActionResult;
  except
    TraceException(ExceptObject);
    raise;
  end;
end;

procedure TScenarioDriver.DeadLetter(Sender: IMaxCronEvent; const aErrorText: string;
  const aAttemptCount: Integer);
var
  lName: string;
begin
  // A failing Name getter must not hide the delivery: the scheduler swallows handler exceptions.
  try
    lName := Sender.Name;
  except
    on E: Exception do
      lName := '<' + E.ClassName + ': ' + E.Message + '>';
  end;
  fCallbacks := fCallbacks + 'dead-letter,' + TextField(lName) + TextField(aErrorText) +
    Number(aAttemptCount);
end;

procedure TScenarioDriver.Bind(const aEvent: IMaxCronEvent);
begin
  aEvent.InvokeMode := imMainThread;
  aEvent.OnDeadLetterEvent := DeadLetter;
  if not fScenario.Events[StrToInt(Copy(aEvent.Name, 2, MaxInt))].WithoutCallback then
    aEvent.OnScheduleEvent := Callback;
end;

constructor TScenarioDriver.Create(const aSeed: string; const aScenario: TScenario);
var
  i: Integer;
  lEvent: IMaxCronEvent;
  lUtcStamp, lWallStamp: TSystemTime;
  lDate: TDateTime;
  lSpec: TEventSpec;
begin
  inherited Create;
  fSeed := aSeed;
  {$IFNDEF FPC}
  fPreviousExceptionHandler := ApplicationHandleException;
  ApplicationHandleException := HandleQueuedException;
  fExceptionHandlerSet := True;
  {$ENDIF}
  fScenario := aScenario;
  SetLength(fArms, Length(aScenario.Events));
  lDate := EncodeDate(2026, 11, 21);
  fUtc := CronDateTimeToInstantUs(lDate);
  DateTimeToSystemTime(lDate, lUtcStamp);
  // Interval validity is in host wall time even for events whose named cron zone is UTC.
  if not SystemTimeToTzSpecificLocalTime(nil, lUtcStamp, lWallStamp) then
    RaiseLastOSError;
  fWallOffset := CronDateTimeToInstantUs(SystemTimeToDateTime(lWallStamp)) - fUtc;
  fMono := 100000000;
  fCounts := GetMaxCronExecutionCountsForTests;
  SetMaxCronUtcClockHook(function: Int64 begin Result := fUtc; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := fUtc + fWallOffset; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMono; end);
  fStore := TMemoryStore.Create;
  fStoreRef := fStore;
  fCron := TmaxCron.Create(ctPortable);
  fCron.ScheduleStore := fStoreRef;
  fCron.DefaultMisfireCatchUpLimit := 32;
  for i := 0 to High(aScenario.Events) do
  begin
    lEvent := fCron.Add(EventName(i));
    lEvent.TimeZoneId := 'UTC';
    lSpec := aScenario.Events[i];
    lEvent.EventPlan := lSpec.Plan;
    lEvent.OverlapMode := lSpec.Overlap;
    lEvent.MisfirePolicy := lSpec.Misfire;
    if lSpec.ValidFromOffsetUs <> 0 then
      EditEvent(lEvent, edValidFrom, lSpec.ValidFromOffsetUs);
    if lSpec.ValidToOffsetUs <> 0 then
      EditEvent(lEvent, edValidTo, lSpec.ValidToOffsetUs);
    Bind(lEvent);
    lEvent.Run;
  end;
  SetMaxCronAdmissionHook(
    procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
    begin
      Admission(aEvent, aPoint);
    end);
  SetMaxCronSaveEligibilityEvalHook(
    procedure(const aEvent: IMaxCronEvent; const aPass: Integer)
    begin
      Eligibility(aEvent, aPass);
    end);
  SetMaxCronBeforeDispatchHook(
    procedure(const aMode: TmaxCronInvokeMode)
    begin
      BeforeDispatch(aMode);
    end);
end;

destructor TScenarioDriver.Destroy;
begin
  SetMaxCronAdmissionHook(nil);
  SetMaxCronSaveEligibilityEvalHook(nil);
  SetMaxCronBeforeDispatchHook(nil);
  try
    fCron.Free;
  finally
    SetMaxCronUtcClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    {$IFNDEF FPC}
    if fExceptionHandlerSet then
      ApplicationHandleException := fPreviousExceptionHandler;
    {$ENDIF}
    inherited Destroy;
  end;
end;

type
  TPumpCheck = reference to function: Boolean;

procedure TScenarioDriver.TraceException(const aError: TObject);
var
  lMessage: string;
begin
  if aError is Exception then
    lMessage := Exception(aError).Message;
  fCallbacks := fCallbacks + 'exception,' + TextField(string(aError.ClassName)) + TextField(lMessage);
end;

{$IFNDEF FPC}
procedure TScenarioDriver.HandleQueuedException(Sender: TObject);
begin
  TraceException(ExceptObject);
end;
{$ENDIF}

function TScenarioDriver.HasQueuedWork: Boolean;
begin
  try
    Result := CheckSynchronize;
  except
    on E: Exception do
    begin
      // FPC propagates queued exceptions from CheckSynchronize.
      TraceException(E);
      Result := True;
    end;
  end;
end;

function AlwaysPending: Boolean;
begin
  Result := True;
end;

procedure DrainPump(const aCheck: TPumpCheck);
var
  i: Integer;
begin
  for i := 1 to 10000 do
    if not aCheck() then
      Exit;
  raise EHarnessError.Create('Pump exceeded 10000 iterations');
end;

procedure CheckPumpBound(const aSeed: string);
begin
  try
    DrainPump(AlwaysPending);
  except
    on E: EHarnessError do
      raise EHarnessError.Create('Seed ' + aSeed + ': ' + E.Message);
  end;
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
  if not fStore.fHasSnapshot then
    fCron.SaveScheduleState;
  lNew := TmaxCron.Create(ctPortable);
  try
    lNew.ScheduleStore := fStoreRef;
    lNew.DefaultMisfireCatchUpLimit := 32;
    Result := lNew.RestoreScheduleState(True,
      procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
      begin
        Bind(aEvent);
      end);
    DrainPump(HasQueuedWork);
    lOld := fCron;
    if not lOld.Shutdown(120000, spWait) then
      raise EHarnessError.Create('Scheduler did not shut down after pumping');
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
    StartFailure: fFailStart := True;
    TOperationKind.SeedJournal: SeedJournal(Integer(aOp.Value));
    TickMain, TickWorker:
      begin
        Inc(fUtc, aOp.Value);
        Inc(fMono, aOp.Value);
        if aOp.Kind = TickMain then
          fCron.TickAtUtcUs(fUtc)
        else
          WorkerTick(fCron, fUtc);
      end;
    Pump: DrainPump(HasQueuedWork);
    Save: Result := IntToStr(fCron.SaveScheduleState);
    TOperationKind.Restore: Result := IntToStr(Restore);
    RunNow, Pause, Resume, SetEnabled, StopEvent, RunEvent, Edit, ArmCallback,
    SaveAtSelection, SaveBeforeExecution, SaveDuringEligibilityEval, TOperationKind.RemoveEvent:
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
          SetEnabled: lEvent.Enabled := aOp.Value <> 0;
          StopEvent: lEvent.Stop;
          RunEvent: lEvent.Run;
          Edit: EditEvent(lEvent, TEditKind(aOp.Detail), aOp.Value);
          ArmCallback:
            begin
              fArms[aOp.EventIndex].Behavior := TCallbackBehavior(aOp.Detail);
              fArms[aOp.EventIndex].Remaining := Integer(aOp.Value);
            end;
          SaveAtSelection, SaveBeforeExecution:
            begin
              fSaveEvent := lEvent.Name;
              if aOp.Kind = SaveAtSelection then
                fSavePoint := cCronAfterIntervalSelectForTests
              else
                fSavePoint := cCronBeforeExecutionForTests;
            end;
          SaveDuringEligibilityEval:
            begin
              fEligibilityEvent := lEvent.Name;
              fEligibilityOffset := aOp.Value;
              try
                Result := IntToStr(fCron.SaveScheduleState);
              finally
                fEligibilityEvent := '';
              end;
            end;
          TOperationKind.RemoveEvent: Result := IntToStr(Ord(fCron.Delete(lEvent)));
        else
          raise EHarnessError.Create('Unexpected event operation');
        end;
      end;
  end;
end;

function TScenarioDriver.WallTime(const aUtcUs: Int64): TDateTime;
begin
  Result := CronInstantUsToDateTime(aUtcUs + fWallOffset);
end;

procedure TScenarioDriver.EditEvent(const aEvent: IMaxCronEvent; const aEdit: TEditKind;
  const aValue: Int64);
var
  lBound: TDateTime;
begin
  lBound := 0;
  if aValue <> 0 then
  begin
    if Supports(aEvent, IMaxCronIntervalEvent) then
      lBound := WallTime(fUtc + aValue)
    else
      lBound := CronInstantUsToDateTime(fUtc + aValue);
  end;
  case aEdit of
    edOverlap: aEvent.OverlapMode := TmaxCronOverlapMode(aValue);
    edValidFrom: aEvent.ValidFrom := lBound;
    edValidTo: aEvent.ValidTo := lBound;
    edPlan: aEvent.EventPlan := EventPlanAt(Integer(aValue));
    edMisfire: aEvent.MisfirePolicy := TmaxCronMisfirePolicy(aValue);
  end;
end;

procedure TScenarioDriver.SeedJournal(const aCount: Integer);
var
  lRow: TMaxCronPersistedEvent;
  lSpec: TEventSpec;
  i: Integer;
begin
  lSpec := fScenario.Events[0];
  lRow := Default(TMaxCronPersistedEvent);
  lRow.Name := EventName(0);
  lRow.Enabled := True;
  lRow.EventPlan := lSpec.Plan;
  lRow.InvokeMode := imMainThread;
  lRow.OverlapMode := lSpec.Overlap;
  lRow.MisfirePolicy := lSpec.Misfire;
  lRow.TimeZoneId := 'UTC';
  lRow.CompletedThrough := CronInstantUsToDateTime(fUtc);
  if lSpec.ValidToOffsetUs <> 0 then
    lRow.ValidTo := WallTime(fUtc + lSpec.ValidToOffsetUs);
  lRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
  SetLength(lRow.DetachedIntervalDueUtcMs, aCount);
  for i := 0 to aCount - 1 do
    lRow.DetachedIntervalDueUtcMs[i] := (fUtc + (i + 1) * (cHistoricalPeriodUs div 2)) div cCronUsPerMs;
  fStore.Save([lRow]);
end;

procedure TScenarioDriver.Admission(const aEvent: IMaxCronEvent; const aPoint: Integer);
var
  lRow: TMaxCronPersistedEvent;
begin
  if (fSavePoint <> aPoint) or (aEvent = nil) or (aEvent.Name <> fSaveEvent) then
    Exit;
  // Disarm before entering product code. A nested callback can cause more admission hooks.
  fSavePoint := 0;
  fObservation := Default(TJournalObservation);
  fObservation.EventName := aEvent.Name;
  fObservation.Step := fStep;
  fCron.SaveScheduleState;
  for lRow in fStore.fEvents do
    if lRow.Name = fObservation.EventName then
    begin
      fObservation.IsDetachedOnly := not lRow.Enabled;
      fObservation.AllowInlineFirst := (fOperation = TickMain) and
        (lRow.OverlapMode = omAllowOverlap);
      fObservation.Predicted := Copy(lRow.DetachedIntervalDueUtcMs);
      Break;
    end;
end;

procedure TScenarioDriver.Eligibility(const aEvent: IMaxCronEvent; const aPass: Integer);
begin
  if (aPass = 0) and (aEvent.Name = fEligibilityEvent) then
  begin
    fEligibilityEvent := '';
    fCallbacks := fCallbacks + 'eligibility-edit,' + TextField(aEvent.Name);
    EditEvent(aEvent, edValidTo, fEligibilityOffset);
  end;
end;

procedure TScenarioDriver.BeforeDispatch(const aMode: TmaxCronInvokeMode);
begin
  if fFailStart and (aMode = imMainThread) then
  begin
    fFailStart := False;
    if fObservation.EventName <> '' then
      fObservation.Interrupted := True;
    fCallbacks := fCallbacks + 'start-failure,';
    raise Exception.Create('Armed dispatch start failure');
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
      Number(Ord(lEvent.Paused)) + Number(Ord(lEvent.OverlapMode)) + Unsigned(lEvent.NumOfExecutionsPerformed) +
      Bits(lEvent.NextSchedule) + Bits(lEvent.LastExecution) +
      Unsigned(GetMaxCronExecutionChargesForTests(lEvent)) + Number(GetMaxCronCompletedThroughForTests(lEvent)) + '}';
  lCounts := GetMaxCronExecutionCountsForTests;
  Result := Result + '|' + Number(lCounts.Admitted - fCounts.Admitted) +
    Number(lCounts.Completed - fCounts.Completed) + Number(lCounts.RolledBack - fCounts.RolledBack) +
    Number(lCounts.Discarded - fCounts.Discarded) + Number(lCounts.LostClaims - fCounts.LostClaims) +
    Number(lCounts.StaleFinishes - fCounts.StaleFinishes) + Number(lCounts.Leaked - fCounts.Leaked) +
    Number(lCounts.OrphanedFollowers - fCounts.OrphanedFollowers);
end;

{$IFDEF DIFF_CANDIDATE}
procedure TScenarioDriver.CheckLedgers(const aOp: string);
var
  lEvent: IMaxCronEvent;
  lMessage: string;
begin
  for lEvent in fCron.Snapshot do
    if not CheckMaxCronOccurrenceLedgerForTests(lEvent, lMessage) then
      raise EHarnessError.Create('Ledger invariant failed at step ' + IntToStr(fStep) +
        ' (' + aOp + ') event ' + lEvent.Name + ': ' + lMessage);
end;
{$ENDIF}

procedure TraceLine(const aTrace: TStream; const aLine: string);
var
  lBytes: UTF8String;
begin
  lBytes := UTF8Encode(aLine + #10);
  aTrace.WriteBuffer(lBytes[1], Length(lBytes));
end;

procedure TScenarioDriver.FinishObservation(const aTrace: TStream; const aComplete: Boolean);
var
  lPredicted, lExpected, lDelivered, lLine, lStatus: string;
  lDue: Int64;
  i, lSplit: Integer;
begin
  if fObservation.EventName = '' then
    Exit;
  lPredicted := '';
  lDelivered := '';
  for lDue in fObservation.Predicted do
    lPredicted := lPredicted + Number(lDue);
  for lDue in fObservation.Delivered do
    lDelivered := lDelivered + Number(lDue);
  lStatus := 'inconclusive';
  if aComplete and fObservation.IsDetachedOnly and not fObservation.Interrupted then
  begin
    lExpected := lPredicted;
    // Save lists rows in settle sequence; a main-thread TickMain runs newly
    // selected parallel work inline before Pump drains the older queued prefix.
    // The observed phase length identifies the split, but both groups must
    // deliver their exact predicted timestamps in order, including duplicates.
    if fObservation.AllowInlineFirst and (fObservation.InlineCount > 0) and
      (fObservation.InlineCount < Length(fObservation.Predicted)) then
    begin
      lSplit := Length(fObservation.Predicted) - fObservation.InlineCount;
      lExpected := '';
      for i := lSplit to High(fObservation.Predicted) do
        lExpected := lExpected + Number(fObservation.Predicted[i]);
      for i := 0 to lSplit - 1 do
        lExpected := lExpected + Number(fObservation.Predicted[i]);
    end;
    lStatus := 'match';
    if lExpected <> lDelivered then
    begin
      lStatus := 'finding';
      Writeln('ORACLE finding seed ', fSeed, ' step ', fObservation.Step, ' event ',
        fObservation.EventName, ' predicted [', lPredicted, '] delivered [', lDelivered, ']');
    end;
  end;
  lLine := fSeed + '|' + IntToStr(fObservation.Step) + '|oracle|' + fObservation.EventName + '|' +
    lStatus + '|' + lPredicted + '|' + lDelivered;
  TraceLine(aTrace, lLine);
  fObservation := Default(TJournalObservation);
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
    lOps := lOps + '[' + lSpec.Plan + ',' + Number(Ord(lSpec.Overlap)) + Number(Ord(lSpec.Misfire)) +
      Number(lSpec.ValidFromOffsetUs) + Number(lSpec.ValidToOffsetUs) + Number(Ord(lSpec.WithoutCallback)) + ']';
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
    if lOp.Kind <> Pump then
      FinishObservation(aTrace, False);
    fStep := i + 1;
    fOperation := lOp.Kind;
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
    {$IFDEF DIFF_CANDIDATE}
    CheckLedgers(lOp.Describe);
    {$ENDIF}
    TraceLine(aTrace, fSeed + '|' + IntToStr(i + 1) + '|' + lOp.Describe + '|' + lResult + '|' +
      fCallbacks + '|' + Snapshot + '|' + fStore.Trace);
    if (lOp.Kind = TickMain) and fObservation.AllowInlineFirst then
      fObservation.InlineCount := Length(fObservation.Delivered);
    if lOp.Kind = Pump then
      FinishObservation(aTrace, True)
    else if (lOp.Kind = TickMain) and (fObservation.EventName <> '') and
      (GetMaxCronExecutionCountsForTests.Admitted - fCounts.Admitted =
        GetMaxCronExecutionCountsForTests.Completed - fCounts.Completed +
        GetMaxCronExecutionCountsForTests.RolledBack - fCounts.RolledBack +
        GetMaxCronExecutionCountsForTests.Discarded - fCounts.Discarded) then
      FinishObservation(aTrace, True);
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
