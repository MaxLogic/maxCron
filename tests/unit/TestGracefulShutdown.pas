unit TestGracefulShutdown;

interface

uses
  System.Classes, System.DateUtils, System.Diagnostics, System.SyncObjs, System.SysUtils,
  DUnitX.TestFramework,
  maxCron, TestEnvironment;

type
  [TestFixture]
  TTestGracefulShutdown = class
  public
    [Test]
    procedure WaitPolicy_DrainsCallbacksWithinTimeout;

    [Test]
    procedure CancelPolicy_StopsFurtherDispatch;

    [Test]
    procedure ForcePolicy_ReturnsFalseWhenWorkStillRunning;

    [Test]
    procedure WaitPolicy_DiscardsQueuedMainThreadCallback;

    [Test]
    procedure WaitPolicy_DiscardsQueuedSerializedContinuation;

    [Test]
    procedure WaitPolicy_WaitsForRunningMainThreadCallback;

    [Test]
    procedure WaitPolicy_WaitsForDeadLetterHandler;

    [Test]
    procedure WaitPolicy_SucceedsImmediatelyWhenIdle;

    [Test]
    procedure WaitPolicy_DrainsBackgroundDispatchBeforeCallbackStarts;

    [Test]
    procedure FailedOffThreadDestroyKeepsQueuedCallbackDiscarded;

    [TestCase('Wait', 'False')]
    [TestCase('Cancel', 'True')]
    procedure MainThreadShutdownPumpsRunningSynchronization(const aCancel: Boolean);

    [TestCase('Skip', '0')]
    [TestCase('Serialize', '1')]
    [TestCase('Parallel', '2')]
    procedure ExecutionOwnershipSequences(const aOverlapIndex: Integer);

    [TestCase('Idle', '0')]
    [TestCase('Running', '1')]
    [TestCase('DeadLetter', '2')]
    procedure DestroyDrainOwnershipSequences(const aBlockerIndex: Integer);

    [TestCase('W1Wait', '1,0')]
    [TestCase('W1Cancel', '1,1')]
    [TestCase('W1Force', '1,2')]
    [TestCase('W1Free', '1,3')]
    [TestCase('W2Wait', '2,0')]
    [TestCase('W2Cancel', '2,1')]
    [TestCase('W2Force', '2,2')]
    [TestCase('W2Free', '2,3')]
    [TestCase('W3Wait', '3,0')]
    [TestCase('W3Cancel', '3,1')]
    [TestCase('W3Force', '3,2')]
    [TestCase('W3Free', '3,3')]
    [TestCase('W4Wait', '4,0')]
    [TestCase('W4Cancel', '4,1')]
    [TestCase('W4Force', '4,2')]
    [TestCase('W4Free', '4,3')]
    [TestCase('W5Wait', '5,0')]
    [TestCase('W5Cancel', '5,1')]
    [TestCase('W5Force', '5,2')]
    [TestCase('W5Free', '5,3')]
    [TestCase('W6Wait', '6,0')]
    [TestCase('W6Cancel', '6,1')]
    [TestCase('W6Force', '6,2')]
    [TestCase('W6Free', '6,3')]
    [TestCase('W7Wait', '7,0')]
    [TestCase('W7Cancel', '7,1')]
    [TestCase('W7Force', '7,2')]
    [TestCase('W7Free', '7,3')]
    [TestCase('W8Wait', '8,0')]
    [TestCase('W8Cancel', '8,1')]
    [TestCase('W8Force', '8,2')]
    [TestCase('W8Free', '8,3')]
    [TestCase('W9Wait', '9,0')]
    [TestCase('W9Cancel', '9,1')]
    [TestCase('W9Force', '9,2')]
    [TestCase('W9Free', '9,3')]
    [TestCase('W10Wait', '10,0')]
    [TestCase('W10Cancel', '10,1')]
    [TestCase('W10Force', '10,2')]
    [TestCase('W10Free', '10,3')]
    [TestCase('W11Wait', '11,0')]
    [TestCase('W11Cancel', '11,1')]
    [TestCase('W11Force', '11,2')]
    [TestCase('W7bWait', '12,0')]
    [TestCase('W7bCancel', '12,1')]
    [TestCase('W7bForce', '12,2')]
    [TestCase('W7bFree', '12,3')]
    procedure ShutdownOutcomeTable(const aWindow, aPolicyIndex: Integer);


    [TestCase('Parallel', 'False')]
    [TestCase('Serialize', 'True')]
    procedure R3_AdmittedBackgroundRunsAfterShutdown(const aSerialize: Boolean);

    [Test]
    procedure A1R1_02_ObjectRaiseKeepsSecondAdmission;

    [Test]
    procedure A1R2_01_FailedFreeRunsAdmittedLaunch;

    [Test]
    procedure A1R1_03_FailingLaunchCancelParity;


    [Test]
    procedure SerializedHeadRefusalLeavesNoFollower;

    [Test]
    procedure CoalesceAfterCloseKeepsTicket;

    [Test]
    procedure DeletedEventDiscardsQueuedSerializedContinuation;

  end;

implementation

const
  cHandshakeMs = 3000;
  cOwnershipPlan = '* * * * * * * 0';

type
  EInjectedStartFailure = class(Exception);
  EInjectedCallbackFailure = class(Exception);

  TShutdownBlocker = (sbNone, sbCallback, sbDeadLetter, sbSynchronize);
  TShutdownHeld = (shNone, shLaunch, shQueued, shSuccessor, shPermit);

  IWorkerCleanup = interface
    function GetEvent: TEvent;
  end;

  TWorkerCleanup = class(TInterfacedObject, IWorkerCleanup)
  private
    fEvent: TEvent;
  public
    constructor Create;
    destructor Destroy; override;
    function GetEvent: TEvent;
  end;

  // Each background execution retains its callback until worker cleanup returns.
  TWorkerCallback = class(TInterfacedObject, TmaxCronNotifyProc)
  private
    fCallback: TmaxCronNotifyEvent;
    fCleanup: IWorkerCleanup;
  public
    constructor Create(const aCallback: TmaxCronNotifyEvent; const aCleanup: IWorkerCleanup);
    destructor Destroy; override;
    procedure Invoke(aEvent: IMaxCronEvent);
  end;

  TShutdownScenario = class
  private
    fCron: TmaxCron;
    fBlocker, fHeld: IMaxCronEvent;
    fBlockerCleanup, fHeldCleanup: IWorkerCleanup;
    fBlockEntered, fBlockRelease, fLaunchEntered, fLaunchRelease, fSecondCalled: TEvent;
    fTickThread: TThread;
    fTickDone: TEvent;
    fNow, fFirstUs, fHeldDueUs, fHeldThroughUs: Int64;
    fBlockerKind: TShutdownBlocker;
    fBlockCalls, fHeldCalls, fLaunchCalls, fSynchronized, fStartErrors: Integer;
    fReleasePhase: Integer;
    fFailLaunch, fRanDuringDrain, fJoinWorkers: Boolean;
    fCase: string;
    function AddJob(const aName: string; const aMode: TmaxCronInvokeMode;
      const aOverlap: TmaxCronOverlapMode; const aCallback: TmaxCronNotifyEvent;
      out aCleanup: IWorkerCleanup): IMaxCronEvent;
    procedure HoldBlocker;
    procedure OnBlocker(aEvent: IMaxCronEvent);
    procedure OnSynchronized;
    procedure OnDeadLetter(aEvent: IMaxCronEvent; const aError: string; const aAttempts: Integer);
    procedure OnHeld(aEvent: IMaxCronEvent);
    procedure OnDispatch(const aMode: TmaxCronInvokeMode);
    procedure OnDestroyDrain(const aPhase: Integer);
    procedure TickHeld;
    procedure JoinTick;
    procedure JoinCallbackWorkers;
    procedure SetUpWindow(const aWindow: Integer);
    procedure Release;
    function AttemptFree(const aOnMain: Boolean): Boolean;
    procedure CheckQuiescence;
    procedure CheckHeld(const aRuns: Boolean);
  public
    constructor Create(const aCase: string);
    destructor Destroy; override;
    procedure SetUp(const aBlocker: TShutdownBlocker; const aHeld: TShutdownHeld);
    procedure RunFreeSequence(const aBlocker: TShutdownBlocker; const aHeld: TShutdownHeld;
      const aMain: Boolean; const aPhase: Integer; const aProbe: TmaxCronShutdownPolicy);
    procedure RunPolicy(const aWindow: Integer; const aPolicy: TmaxCronShutdownPolicy);
    procedure RunFreeWindow(const aWindow: Integer);
  end;


  TSequenceOutcome = (soSuccess, soRetry, soDeadLetter, soObject);
  TSequenceShutdown = (ssNone, ssWait, ssCancel);

  TExecutionSequence = class
  private
    fCron: TmaxCron;
    fEvent: IMaxCronEvent;
    fBeforeLaunch, fReleaseLaunch, fTickDone, fSecondCalled: TEvent;
    fWorker: TThread;
    fClockUs, fFirstUs: Int64;
    fOverlap: TmaxCronOverlapMode;
    fOutcome: TSequenceOutcome;
    fShutdown: TSequenceShutdown;
    fAttempts, fDeadLetters, fDeadLetterAttempts: Integer;
    fPrematureDrain: Boolean;
    procedure OnCallback(aEvent: IMaxCronEvent);
    procedure OnDeadLetter(aEvent: IMaxCronEvent; const aError: string; const aAttempts: Integer);
    procedure BeforeDispatch(const aInvokeMode: TmaxCronInvokeMode);
    procedure TickSecond;
  public
    procedure Run(const aOverlap: TmaxCronOverlapMode; const aOutcome: TSequenceOutcome;
      const aShutdown: TSequenceShutdown; const aFailStart: Boolean; const aCase: string);
  end;

function NewHandshake: TEvent;
begin
  Result := TEvent.Create(nil, True, False, '');
end;

procedure AwaitHandshake(const aEvent: TEvent; const aContext: string);
begin
  Assert.IsTrue(aEvent.WaitFor(cHandshakeMs) = TWaitResult.wrSignaled, aContext);
end;

function StartShutdownWorker(const aWork: {$IFDEF FPC}TThreadProcedure{$ELSE}TProc{$ENDIF}): TThread;
begin
  Result := TThread.CreateAnonymousThread(aWork);
  Result.FreeOnTerminate := False;
  Result.Start;
end;

procedure TExecutionSequence.TickSecond;
begin
  try
    fCron.TickAtUtcUs(fFirstUs + cCronUsPerSecond);
  finally
    fTickDone.SetEvent;
  end;
end;

procedure TExecutionSequence.BeforeDispatch(const aInvokeMode: TmaxCronInvokeMode);
begin
  if aInvokeMode = imThread then
  begin
    fBeforeLaunch.SetEvent;
    AwaitHandshake(fReleaseLaunch, 'release admitted background launch');
  end;
end;

procedure TExecutionSequence.OnCallback(aEvent: IMaxCronEvent);
var
  lAttempt: Integer;
  lShutdownWorker: TThread;
  lShutdownDone: TEvent;
  lPolicy: TmaxCronShutdownPolicy;
begin
  lAttempt := TInterlocked.Increment(fAttempts);
  if lAttempt = 1 then
  begin
    aEvent.InvokeMode := imThread;
    fWorker := StartShutdownWorker(
      procedure
      begin
        TickSecond;
      end);
    if fOverlap = omAllowOverlap then
      AwaitHandshake(fBeforeLaunch, 'background execution admitted')
    else
      AwaitHandshake(fTickDone, 'second tick while first callback is active');

    if fShutdown <> ssNone then
    begin
      lPolicy := spWait;
      if fShutdown = ssCancel then
        lPolicy := spCancel;
      lShutdownDone := NewHandshake;
      lShutdownWorker := nil;
      try
        lShutdownWorker := StartShutdownWorker(
          procedure
          begin
            fPrematureDrain := fCron.Shutdown(0, lPolicy);
            lShutdownDone.SetEvent;
          end);
        AwaitHandshake(lShutdownDone, 'concurrent shutdown returned');
      finally
        lShutdownWorker.Free;
        lShutdownDone.Free;
      end;
    end;
    if fOutcome = soObject then
      raise TObject.Create;
  end;

  if (fOutcome = soDeadLetter) and (lAttempt <= 2) then
    raise EInjectedCallbackFailure.Create('dead letter after retry');
  if (fOutcome = soRetry) and (lAttempt = 1) then
    raise EInjectedCallbackFailure.Create('retry before success');

  if TThread.CurrentThread.ThreadID <> MainThreadID then
    fSecondCalled.SetEvent;
end;

procedure TExecutionSequence.OnDeadLetter(aEvent: IMaxCronEvent; const aError: string; const aAttempts: Integer);
begin
  Inc(fDeadLetters);
  fDeadLetterAttempts := aAttempts;
end;

procedure TExecutionSequence.Run(const aOverlap: TmaxCronOverlapMode; const aOutcome: TSequenceOutcome;
  const aShutdown: TSequenceShutdown; const aFailStart: Boolean; const aCase: string);
var
  lCounts: TMaxCronExecutionCountsForTests;
  lExpectedAdmissions, lExpectedCompleted, lExpectedDiscarded, lExpectedAttempts: Integer;
  lExpectedThroughUs: Int64;
  lRaisedObject, lSawStartFailure, lDrained: Boolean;
begin
  fOverlap := aOverlap;
  fOutcome := aOutcome;
  fShutdown := aShutdown;
  fClockUs := CronDateTimeToInstantUs(EncodeDate(2035, 1, 1));
  fFirstUs := fClockUs + cCronUsPerSecond;
  fBeforeLaunch := NewHandshake;
  fReleaseLaunch := NewHandshake;
  fTickDone := NewHandshake;
  fSecondCalled := NewHandshake;
  lDrained := True;
  SetMaxCronUtcClockHook(
    function: Int64
    begin
      Result := fClockUs;
    end);
  try
    ResetMaxCronExecutionCountsForTests;
    fCron := TmaxCron.Create(ctPortable);
    fEvent := fCron.Add('ownership');
    fEvent.EventPlan := cOwnershipPlan;
    fEvent.TimeZoneId := 'UTC';
    fEvent.InvokeMode := imMainThread;
    fEvent.OverlapMode := aOverlap;
    fEvent.OnScheduleEvent := OnCallback;
    fEvent.RetryMaxAttempts := 1;
    fEvent.OnDeadLetterEvent := OnDeadLetter;
    fEvent.Run;
    lExpectedAdmissions := 1;
    if aFailStart then
    begin
      SetMaxCronBeforeDispatchHook(
        procedure(const aMode: TmaxCronInvokeMode)
        begin
          raise EInjectedStartFailure.Create('before ownership transfer');
        end);
      lSawStartFailure := False;
      try
        fCron.TickAtUtcUs(fFirstUs);
      except
        on E: EInjectedStartFailure do
          lSawStartFailure := True;
      end;
      Assert.IsTrue(lSawStartFailure, aCase + ' start exception');
      Inc(lExpectedAdmissions);
      Inc(fFirstUs, cCronUsPerSecond);
    end;

    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        BeforeDispatch(aMode);
      end);
    lRaisedObject := False;
    try
      fCron.TickAtUtcUs(fFirstUs);
    except
      on E: Exception do
        raise;
      else
        lRaisedObject := ExceptObject.ClassType = TObject;
    end;
    Assert.AreEqual(aOutcome = soObject, lRaisedObject, aCase + ' callback raise');
    Assert.IsFalse(fPrematureDrain, aCase + ' shutdown with first callback live');

    if aOverlap = omAllowOverlap then
    begin
      // The second execution still owns its admission while its launch is held.
      lCounts := GetMaxCronExecutionCountsForTests;
      Assert.AreEqual(fFirstUs, GetMaxCronCompletedThroughForTests(fEvent),
        aCase + ' blocked successor checkpoint');
      Assert.AreEqual(lExpectedAdmissions + 1, lCounts.Admitted, aCase + ' both executions admitted');
      Assert.AreEqual(1, lCounts.Completed, aCase + ' the live successor has not completed');
    end;
    fReleaseLaunch.SetEvent;
    AwaitHandshake(fTickDone, aCase + ' nested tick returned');
    if aOverlap = omAllowOverlap then
      AwaitHandshake(fSecondCalled, aCase + ' admitted background callback ran');

    // Deliver an active continuation, or let its wrapper discard it after shutdown.
    CheckSynchronize;
    lDrained := fCron.Shutdown(cHandshakeMs, spWait);
    Assert.IsTrue(lDrained, aCase + ' terminal shutdown');
    lCounts := GetMaxCronExecutionCountsForTests;
    Inc(lExpectedAdmissions, Ord(aOverlap in [omAllowOverlap, omSerialize]));
    lExpectedCompleted := 1 + Ord(aOverlap = omAllowOverlap) +
      Ord((aOverlap = omSerialize) and (aShutdown = ssNone));
    lExpectedDiscarded := Ord((aOverlap = omSerialize) and (aShutdown <> ssNone));
    lExpectedAttempts := lExpectedCompleted + Ord(aOutcome in [soRetry, soDeadLetter]);
    lExpectedThroughUs := fFirstUs + (1 - lExpectedDiscarded) * cCronUsPerSecond;
    Assert.AreEqual(lExpectedAdmissions, lCounts.Admitted, aCase + ' admission count');
    Assert.AreEqual(Integer(Ord(aFailStart)), lCounts.RolledBack, aCase + ' failed starts');
    Assert.AreEqual(lExpectedCompleted, lCounts.Completed, aCase + ' completed');
    Assert.AreEqual(lExpectedDiscarded, lCounts.Discarded, aCase + ' discarded');
    Assert.AreEqual(0, lCounts.StaleFinishes, aCase + ' unowned releases');
    Assert.AreEqual(0, lCounts.Leaked, aCase + ' unfinished executions');
    Assert.AreEqual(0, lCounts.OrphanedFollowers, aCase + ' orphaned followers');
    Assert.AreEqual(0, GetMaxCronLiveExecutionsForTests(fCron), aCase + ' live executions at quiescence');
    Assert.AreEqual(lExpectedThroughUs, GetMaxCronCompletedThroughForTests(fEvent), aCase + ' completed through');
    Assert.AreEqual(lExpectedAttempts, fAttempts, aCase + ' attempts');
    Assert.AreEqual(Integer(Ord(aOutcome = soDeadLetter)), fDeadLetters, aCase + ' dead letters');
    if aOutcome = soDeadLetter then
      Assert.AreEqual(2, fDeadLetterAttempts, aCase + ' dead-letter attempts');
  finally
    fReleaseLaunch.SetEvent;
    fWorker.Free;
    SetMaxCronBeforeDispatchHook(nil);
    if fCron <> nil then
      lDrained := fCron.Shutdown(cHandshakeMs, spWait);
    if lDrained then
      fCron.Free;
    fEvent := nil;
    SetMaxCronUtcClockHook(nil);
    fSecondCalled.Free;
    fTickDone.Free;
    fReleaseLaunch.Free;
    fBeforeLaunch.Free;
  end;
end;

procedure TTestGracefulShutdown.ExecutionOwnershipSequences(const aOverlapIndex: Integer);
const
  cSeed = $106A1F2;
  cModes: array[0..2] of TmaxCronOverlapMode = (omSkipIfRunning, omSerialize, omAllowOverlap);
var
  lOutcome: TSequenceOutcome;
  lShutdown: TSequenceShutdown;
  lSequence: TExecutionSequence;
  lRandom: UInt32;
  lStartFailure: Boolean;
  lCase: string;
begin
  lRandom := cSeed xor UInt32(aOverlapIndex);
  for lShutdown := Low(TSequenceShutdown) to High(TSequenceShutdown) do
    for lOutcome := Low(TSequenceOutcome) to High(TSequenceOutcome) do
    begin
      lRandom := lRandom xor (lRandom shl 13);
      lRandom := lRandom xor (lRandom shr 17);
      lRandom := lRandom xor (lRandom shl 5);
      lStartFailure := Odd(lRandom);
      lCase := Format('seed=%x overlap=%d outcome=%d shutdown=%d failstart=%s',
        [cSeed, aOverlapIndex, Ord(lOutcome), Ord(lShutdown), BoolToStr(lStartFailure, True)]);
      lSequence := TExecutionSequence.Create;
      try
        lSequence.Run(cModes[aOverlapIndex], lOutcome, lShutdown, lStartFailure, lCase);
      finally
        lSequence.Free;
      end;
    end;
end;

constructor TWorkerCleanup.Create;
begin
  inherited Create;
  fEvent := NewHandshake;
end;

destructor TWorkerCleanup.Destroy;
begin
  fEvent.Free;
  inherited;
end;

function TWorkerCleanup.GetEvent: TEvent;
begin
  Result := fEvent;
end;

constructor TWorkerCallback.Create(const aCallback: TmaxCronNotifyEvent; const aCleanup: IWorkerCleanup);
begin
  inherited Create;
  fCallback := aCallback;
  fCleanup := aCleanup;
end;

destructor TWorkerCallback.Destroy;
begin
  fCleanup.GetEvent.SetEvent;
  inherited;
end;

procedure TWorkerCallback.Invoke(aEvent: IMaxCronEvent);
begin
  fCallback(aEvent);
end;

constructor TShutdownScenario.Create(const aCase: string);
begin
  inherited Create;
  fCase := aCase;
  fBlockEntered := NewHandshake;
  fBlockRelease := NewHandshake;
  fLaunchEntered := NewHandshake;
  fLaunchRelease := NewHandshake;
  fSecondCalled := NewHandshake;
  fTickDone := NewHandshake;
  fNow := CronDateTimeToInstantUs(EncodeDate(2035, 1, 1));
  fFirstUs := fNow + cCronUsPerSecond;
  SetMaxCronUtcClockHook(
    function: Int64
    begin
      Result := fNow;
    end);
  ResetMaxCronExecutionCountsForTests;
  fCron := TmaxCron.Create(ctPortable);
end;

destructor TShutdownScenario.Destroy;
begin
  Release;
  fTickThread.Free;
  SetMaxCronDestroyDrainHook(nil);
  SetMaxCronBeforeDispatchHook(nil);
  if fCron <> nil then
  begin
    fCron.Shutdown(cHandshakeMs, spWait);
    fCron.Free;
  end;
  SetMaxCronAdmissionHook(nil);
  CheckSynchronize;
  SetMaxCronUtcClockHook(nil);
  fTickDone.Free;
  fSecondCalled.Free;
  fLaunchRelease.Free;
  fLaunchEntered.Free;
  fBlockRelease.Free;
  fBlockEntered.Free;
  inherited;
end;

function TShutdownScenario.AddJob(const aName: string; const aMode: TmaxCronInvokeMode;
  const aOverlap: TmaxCronOverlapMode; const aCallback: TmaxCronNotifyEvent;
  out aCleanup: IWorkerCleanup): IMaxCronEvent;
begin
  Result := fCron.Add(aName);
  Result.EventPlan := cOwnershipPlan;
  if fJoinWorkers and (aMode = imThread) then
  begin
    aCleanup := TWorkerCleanup.Create;
    Result.OnScheduleProc := TWorkerCallback.Create(aCallback, aCleanup);
  end else
    Result.OnScheduleEvent := aCallback;
  Result.InvokeMode := aMode;
  Result.OverlapMode := aOverlap;
  Result.TimeZoneId := 'UTC';
end;

procedure TShutdownScenario.HoldBlocker;
begin
  fBlockEntered.SetEvent;
  Assert.IsTrue(fBlockRelease.WaitFor(5 * cHandshakeMs) = TWaitResult.wrSignaled, fCase + ' release blocker');
end;

procedure TShutdownScenario.OnBlocker(aEvent: IMaxCronEvent);
begin
  if TInterlocked.Increment(fBlockCalls) <> 1 then
  begin
    OnHeld(aEvent);
    Exit;
  end;
  case fBlockerKind of
    sbCallback: HoldBlocker;
    sbDeadLetter: raise EInjectedCallbackFailure.Create('enter dead letter');
    sbSynchronize:
      begin
        fBlockEntered.SetEvent;
        TThread.Synchronize(nil, OnSynchronized);
      end;
  else
    raise EInvalidOp.Create('No shutdown blocker configured');
  end;
end;

procedure TShutdownScenario.OnSynchronized;
begin
  TInterlocked.Increment(fSynchronized);
end;

procedure TShutdownScenario.OnDeadLetter(aEvent: IMaxCronEvent; const aError: string; const aAttempts: Integer);
begin
  HoldBlocker;
end;

procedure TShutdownScenario.OnHeld(aEvent: IMaxCronEvent);
begin
  TInterlocked.Increment(fHeldCalls);
  fSecondCalled.SetEvent;
end;

procedure TShutdownScenario.OnDispatch(const aMode: TmaxCronInvokeMode);
begin
  if aMode <> imThread then
    Exit;
  if TInterlocked.Increment(fLaunchCalls) <> 1 then
    Exit;
  fLaunchEntered.SetEvent;
  AwaitHandshake(fLaunchRelease, fCase + ' release launcher');
  if fFailLaunch then
    raise EInjectedStartFailure.Create('held shutdown launch');
end;

procedure TShutdownScenario.OnDestroyDrain(const aPhase: Integer);
begin
  if aPhase = fReleasePhase then
  begin
    fLaunchRelease.SetEvent;
    JoinTick;
    if fFailLaunch then
      Assert.AreEqual(1, fStartErrors, fCase + ' launch failed during drain')
    else
      fRanDuringDrain := fSecondCalled.WaitFor(1000) = TWaitResult.wrSignaled;
  end;
end;

procedure TShutdownScenario.TickHeld;
begin
  try
    try
      fCron.TickAtUtcUs(fHeldDueUs);
    except
      on E: EInjectedStartFailure do
      begin
        if E.Message <> 'held shutdown launch' then
          raise;
        Inc(fStartErrors);
      end;
    end;
  finally
    fTickDone.SetEvent;
  end;
end;

procedure TShutdownScenario.JoinTick;
begin
  if fTickThread = nil then
    Exit;
  fTickThread.WaitFor;
  Assert.IsTrue(fTickThread.FatalException = nil, fCase + ' tick did not raise unexpectedly');
end;

procedure TShutdownScenario.JoinCallbackWorkers;
begin
  // Drop the configuration references. Each launched worker keeps its own
  // callback reference through FlushPendingFree, even if its permit was denied.
  if fBlockerCleanup <> nil then
    fBlocker.OnScheduleProc := nil;
  if fHeldCleanup <> nil then
    fHeld.OnScheduleProc := nil;
  if fBlockerCleanup <> nil then
    AwaitHandshake(fBlockerCleanup.GetEvent, fCase + ' blocker worker cleanup');
  if fHeldCleanup <> nil then
    AwaitHandshake(fHeldCleanup.GetEvent, fCase + ' held worker cleanup');
end;

procedure TShutdownScenario.SetUp(const aBlocker: TShutdownBlocker; const aHeld: TShutdownHeld);
var
  lOverlap: TmaxCronOverlapMode;
begin
  fBlockerKind := aBlocker;
  if aBlocker <> sbNone then
  begin
    lOverlap := omSkipIfRunning;
    if aHeld = shSuccessor then
      lOverlap := omSerialize;
    fBlocker := AddJob('shutdown blocker', imThread, lOverlap, OnBlocker, fBlockerCleanup);
    if aBlocker = sbDeadLetter then
      fBlocker.OnDeadLetterEvent := OnDeadLetter;
    fBlocker.Run;
    fCron.TickAtUtcUs(fFirstUs);
    AwaitHandshake(fBlockEntered, fCase + ' blocker is active');
    fNow := fFirstUs;
  end;

  fHeldDueUs := fNow + cCronUsPerSecond;
  case aHeld of
    shNone: Exit;
    shLaunch, shPermit: fHeld := AddJob('held background launch', imThread, omAllowOverlap, OnHeld, fHeldCleanup);
    shQueued: fHeld := AddJob('queued main callback', imMainThread, omAllowOverlap, OnHeld, fHeldCleanup);
    shSuccessor: fHeld := fBlocker;
  end;
  if aHeld <> shSuccessor then
    fHeld.Run;
  fHeldThroughUs := GetMaxCronCompletedThroughForTests(fHeld);
  case aHeld of
    shNone: Exit;
    shLaunch:
      begin
        SetMaxCronBeforeDispatchHook(
          procedure(const aMode: TmaxCronInvokeMode)
          begin
            OnDispatch(aMode);
          end);
        fTickThread := StartShutdownWorker(
          procedure
          begin
            TickHeld;
          end);
        AwaitHandshake(fLaunchEntered, fCase + ' launch is held after admission');
      end;
    shQueued, shSuccessor:
      begin
        fTickThread := StartShutdownWorker(
          procedure
          begin
            TickHeld;
          end);
        AwaitHandshake(fTickDone, fCase + ' queued or pending tick finished');
      end;
    shPermit:
      fCron.TickAtUtcUs(fHeldDueUs);
  end;
end;

procedure TShutdownScenario.Release;
begin
  if fLaunchRelease <> nil then
    fLaunchRelease.SetEvent;
  if fBlockRelease <> nil then
    fBlockRelease.SetEvent;
end;

function TShutdownScenario.AttemptFree(const aOnMain: Boolean): Boolean;
var
  lFreed: Boolean;
  lFreeThread: TThread;
  lFreeDone: TEvent;
  lFree: TThreadProcedure;
begin
  lFreed := False;
  lFree :=
    procedure
    begin
      try
        fCron.Free;
        lFreed := True;
      except
        on E: Exception do
          if E.Message <> 'TmaxCron.Free timed out waiting for scheduler work to finish' then
            raise;
      end;
    end;
  try
    if aOnMain then
      lFree()
    else begin
      lFreeDone := NewHandshake;
      lFreeThread := nil;
      try
        lFreeThread := StartShutdownWorker(
          procedure
          begin
            try
              lFree();
            finally
              lFreeDone.SetEvent;
            end;
          end);
        AwaitHandshake(lFreeDone, fCase + ' off-main Free returned or raised');
        lFreeThread.WaitFor;
        Assert.IsTrue(lFreeThread.FatalException = nil, fCase + ' unexpected Free error');
      finally
        lFreeThread.Free;
        lFreeDone.Free;
      end;
    end;
  finally
    // lFree is captured, so it lives in this method's closure frame and refers to that frame.
    // Clearing it breaks the cycle; otherwise the frame is never released.
    lFree := nil;
  end;
  Result := lFreed;
  if lFreed then
    fCron := nil;
end;

procedure TShutdownScenario.CheckQuiescence;
var
  lCounts: TMaxCronExecutionCountsForTests;
begin
  CheckSynchronize;
  if fCron <> nil then
  begin
    Assert.IsTrue(fCron.Shutdown(cHandshakeMs, spWait), fCase + ' quiescent shutdown');
    Assert.AreEqual(0, GetMaxCronLiveExecutionsForTests(fCron), fCase + ' no live executions');
  end;
  lCounts := GetMaxCronExecutionCountsForTests;
  Assert.AreEqual(lCounts.Admitted, lCounts.Completed + lCounts.RolledBack + lCounts.Discarded,
    fCase + ' every admission has one outcome');
  Assert.AreEqual(0, lCounts.StaleFinishes, fCase + ' no stale finishes');
  Assert.AreEqual(0, lCounts.OrphanedFollowers, fCase + ' no orphaned followers');
  Assert.AreEqual(0, lCounts.Leaked, fCase + ' no unfinished executions');
end;

procedure TShutdownScenario.CheckHeld(const aRuns: Boolean);
var
  lExpectedThrough: Int64;
begin
  Assert.AreEqual(Integer(Ord(aRuns)), fHeldCalls, fCase + ' held callback count');
  if fHeld = nil then
    Exit;
  lExpectedThrough := fHeldThroughUs;
  if aRuns or (fStartErrors > 0) then
    lExpectedThrough := fHeldDueUs
  else if fHeld = fBlocker then
    lExpectedThrough := fFirstUs;
  Assert.AreEqual(lExpectedThrough, GetMaxCronCompletedThroughForTests(fHeld),
    fCase + ' held callback checkpoint');
end;

procedure TShutdownScenario.RunFreeSequence(const aBlocker: TShutdownBlocker; const aHeld: TShutdownHeld;
  const aMain: Boolean; const aPhase: Integer; const aProbe: TmaxCronShutdownPolicy);
var
  lFirstFreed, lProbeResult, lRuns: Boolean;
begin
  fJoinWorkers := aProbe = spCancel;
  SetUp(aBlocker, aHeld);
  fReleasePhase := aPhase;
  SetMaxCronDestroyDrainHook(
    procedure(const aPoint: Integer)
    begin
      OnDestroyDrain(aPoint);
    end);
  lFirstFreed := AttemptFree(aMain);
  SetMaxCronDestroyDrainHook(nil);
  Assert.AreEqual(aBlocker = sbNone, lFirstFreed, fCase + ' first Free result');
  lProbeResult := False;
  if not lFirstFreed then
    lProbeResult := fCron.Shutdown(0, aProbe);
  Release;
  JoinTick;
  lRuns := (aHeld = shLaunch) or ((aHeld = shSuccessor) and (aProbe = spWait));
  if aPhase <> 0 then
    Assert.IsTrue(fRanDuringDrain, fCase + ' admitted callback ran during drain');
  if lRuns then
    AwaitHandshake(fSecondCalled, fCase + ' surviving occurrence started');
  if not lFirstFreed then
  begin
    if fJoinWorkers then
      JoinCallbackWorkers;
    Assert.IsTrue(fCron.Shutdown(cHandshakeMs, aProbe), fCase + ' terminal probe');
    CheckQuiescence;
    Assert.IsTrue(AttemptFree(aMain), fCase + ' second Free returned');
  end;
  CheckQuiescence;
  CheckHeld(lRuns);
  if not lFirstFreed then
    Assert.AreEqual((aBlocker = sbDeadLetter) and (aProbe = spCancel), lProbeResult,
      fCase + ' shutdown probe while blocker was still active');
end;

procedure TShutdownScenario.SetUpWindow(const aWindow: Integer);
begin
  case aWindow of
    1: SetUp(sbNone, shNone);
    2, 3:
      begin
        fFailLaunch := aWindow = 3;
        SetUp(sbNone, shLaunch);
      end;
    4: SetUp(sbCallback, shNone);
    5: SetUp(sbNone, shQueued);
    6: SetUp(sbDeadLetter, shNone);
    7:
      begin
        SetUp(sbCallback, shQueued);
        Assert.IsFalse(AttemptFree(False), fCase + ' precondition Free raises');
      end;
    8: SetUp(sbCallback, shSuccessor);
    9:
      begin
        SetUp(sbCallback, shSuccessor);
        SetMaxCronBeforeDispatchHook(
          procedure(const aMode: TmaxCronInvokeMode)
          begin
            OnDispatch(aMode);
          end);
        fBlockRelease.SetEvent;
        AwaitHandshake(fLaunchEntered, fCase + ' successor reached launch');
      end;
    10:
      begin
        fCron.GlobalMaxConcurrentCallbacks := 1;
        SetMaxCronAdmissionHook(
          procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
          begin
            if aPoint = cCronPermitWaitForTests then fLaunchEntered.SetEvent;
          end);
        SetUp(sbCallback, shPermit);
        AwaitHandshake(fLaunchEntered, fCase + ' worker waiting for the permit');
        Assert.AreEqual(UInt64(0), fHeld.NumOfExecutionsPerformed, fCase + ' waiting worker has not started');
        Assert.AreEqual(0, fHeldCalls, fCase + ' contender has not acquired a permit');
      end;
    11: SetUp(sbSynchronize, shNone);
    12:
      begin
        SetUp(sbDeadLetter, shNone);
        Assert.IsFalse(AttemptFree(False), fCase + ' precondition Free raises');
      end;
  end;
end;

procedure TShutdownScenario.RunPolicy(const aWindow: Integer; const aPolicy: TmaxCronShutdownPolicy);
var
  lSnapshot, lExpected, lRuns: Boolean;
  lTimeout: Cardinal;
  lCallsAfterWait: Integer;
begin
  fJoinWorkers := aPolicy in [spCancel, spForce];
  SetUpWindow(aWindow);
  lTimeout := 0;
  if aWindow = 11 then
    lTimeout := cHandshakeMs;
  lSnapshot := fCron.Shutdown(lTimeout, aPolicy);
  Release;
  JoinTick;
  lRuns := (aWindow in [2, 9]) or ((aWindow = 8) and (aPolicy = spWait));
  if lRuns then
    AwaitHandshake(fSecondCalled, fCase + ' admitted callback ran');
  if aPolicy = spForce then
    Assert.IsTrue(fCron.Shutdown(cHandshakeMs, spWait), fCase + ' drain released callbacks');
  if fJoinWorkers then
    JoinCallbackWorkers;
  Assert.IsTrue(fCron.Shutdown(cHandshakeMs, aPolicy), fCase + ' terminal policy');
  if aPolicy = spWait then
  begin
    lCallsAfterWait := fBlockCalls + fHeldCalls;
    CheckSynchronize;
    Assert.AreEqual(lCallsAfterWait, fBlockCalls + fHeldCalls, fCase + ' no calls after successful wait');
  end;

  if aWindow = 11 then
    Assert.AreEqual(1, fSynchronized, fCase + ' synchronization ran');
  case aWindow of
    1, 5: lExpected := True;
    2, 3, 6, 9, 12: lExpected := aPolicy <> spWait;
    11: lExpected := aPolicy <> spForce;
  else
    lExpected := False;
  end;
  Assert.AreEqual(lExpected, lSnapshot, fCase + ' shutdown snapshot');
  CheckQuiescence;
  CheckHeld(lRuns);
  Assert.AreEqual(Integer(Ord(aWindow = 3)), fStartErrors, fCase + ' start exceptions');
end;

procedure TShutdownScenario.RunFreeWindow(const aWindow: Integer);
var
  lFirstFreed, lShouldReturn, lRuns: Boolean;
begin
  SetUpWindow(aWindow);
  lShouldReturn := aWindow in [1, 2, 3, 5, 9];
  lRuns := aWindow in [2, 8, 9];
  fReleasePhase := 2;
  if aWindow in [2, 3, 9] then
    SetMaxCronDestroyDrainHook(
      procedure(const aPhase: Integer)
      begin
        OnDestroyDrain(aPhase);
      end);
  lFirstFreed := AttemptFree(False);
  SetMaxCronDestroyDrainHook(nil);
  Release;
  JoinTick;
  if lRuns then
    AwaitHandshake(fSecondCalled, fCase + ' surviving callback ran');
  CheckQuiescence;
  CheckHeld(lRuns);
  Assert.AreEqual(Integer(Ord(aWindow = 3)), fStartErrors, fCase + ' start exceptions');
  Assert.AreEqual(lShouldReturn, lFirstFreed, fCase + ' Free outcome before release');
  if not lFirstFreed then
    Assert.IsTrue(AttemptFree(False), fCase + ' Free after release');
end;

procedure TTestGracefulShutdown.ShutdownOutcomeTable(const aWindow, aPolicyIndex: Integer);
var
  lScenario: TShutdownScenario;
begin
  lScenario := TShutdownScenario.Create(Format('W%d policy or Free %d', [aWindow, aPolicyIndex]));
  try
    if aPolicyIndex = 3 then
      lScenario.RunFreeWindow(aWindow)
    else
      lScenario.RunPolicy(aWindow, TmaxCronShutdownPolicy(aPolicyIndex));
  finally
    lScenario.Free;
  end;
end;


procedure TTestGracefulShutdown.DestroyDrainOwnershipSequences(const aBlockerIndex: Integer);
const
  cSeed = $106D0D1;
  cDestroyProbes: array[0..1] of TmaxCronShutdownPolicy = (spWait, spCancel);
var
  lBlocker: TShutdownBlocker;
  lHeld: TShutdownHeld;
  lMain: Boolean;
  lPhase, lFirstPhase, lLastPhase, lProbeIndex, lLastProbe, lCases: Integer;
  lScenario: TShutdownScenario;
begin
  lBlocker := TShutdownBlocker(aBlockerIndex);
  lCases := 0;
  for lHeld := shNone to shSuccessor do
  begin
    if (lBlocker = sbNone) and (lHeld = shSuccessor) then
      Continue;
    lFirstPhase := 0;
    lLastPhase := 0;
    if lHeld = shLaunch then
    begin
      if lBlocker = sbNone then
      begin
        lFirstPhase := 2;
        lLastPhase := 2;
      end else begin
        lLastPhase := 1;
      end;
    end;
    lLastProbe := Ord(lBlocker <> sbNone);
    for lMain := False to True do
      for lPhase := lFirstPhase to lLastPhase do
        for lProbeIndex := 0 to lLastProbe do
        begin
          Inc(lCases);
          lScenario := TShutdownScenario.Create(
            Format('seed=%x family=B blocker=%d held=%d main=%s phase=%d probe=%d',
              [cSeed, aBlockerIndex, Ord(lHeld), BoolToStr(lMain, True), lPhase, lProbeIndex]));
          try
            lScenario.RunFreeSequence(lBlocker, lHeld, lMain, lPhase, cDestroyProbes[lProbeIndex]);
          finally
            lScenario.Free;
          end;
        end;
  end;
  Assert.AreEqual(6 + 14 * Ord(lBlocker <> sbNone), lCases, 'family B generated case count');
end;


function SetShutdownTestClock: Int64;
var
  lNow: Int64;
begin
  lNow := CronDateTimeToInstantUs(EncodeDate(2035, 1, 1));
  SetMaxCronUtcClockHook(
    function: Int64
    begin
      Result := lNow;
    end);
  Result := lNow;
end;

procedure TTestGracefulShutdown.A1R2_01_FailedFreeRunsAdmittedLaunch;
var
  lScenario: TShutdownScenario;
begin
  lScenario := TShutdownScenario.Create('A1-R2-01');
  try
    lScenario.RunFreeSequence(sbCallback, shLaunch, True, 1, spWait);
  finally
    lScenario.Free;
  end;
end;

procedure TTestGracefulShutdown.A1R1_03_FailingLaunchCancelParity;
var
  lScenario: TShutdownScenario;
begin
  lScenario := TShutdownScenario.Create('A1-R1-03');
  try
    lScenario.RunPolicy(3, spCancel);
  finally
    lScenario.Free;
  end;
end;

procedure TTestGracefulShutdown.A1R1_02_ObjectRaiseKeepsSecondAdmission;
var
  lSequence: TExecutionSequence;
begin
  lSequence := TExecutionSequence.Create;
  try
    lSequence.Run(omAllowOverlap, soObject, ssWait, False, 'A1-R1-02');
  finally
    lSequence.Free;
  end;
end;

procedure TTestGracefulShutdown.R3_AdmittedBackgroundRunsAfterShutdown(const aSerialize: Boolean);
var
  lCron: TmaxCron;
  lJob: IMaxCronEvent;
  lFirstEntered, lRelease, lLaunchEntered, lLaunchRelease: TEvent;
  lTick: TThread;
  lAt: Int64;
  lCalls, lLaunches, lBeforeShutdown: Integer;
begin
  lFirstEntered := NewHandshake;
  lRelease := NewHandshake;
  lLaunchEntered := NewHandshake;
  lLaunchRelease := NewHandshake;
  lTick := nil;
  lCalls := 0;
  lLaunches := 0;
  lCron := TmaxCron.Create(ctPortable);
  try
    lAt := SetShutdownTestClock + cCronUsPerSecond;
    lJob := lCron.Add('background kept at shutdown', cOwnershipPlan,
      procedure(aSender: IMaxCronEvent)
      begin
        if TInterlocked.Increment(lCalls) = 1 then
        begin
          lFirstEntered.SetEvent;
          AwaitHandshake(lRelease, 'release first admitted background callback');
        end;
      end);
    lJob.InvokeMode := imThread;
    lJob.TimeZoneId := 'UTC';
    if aSerialize then
      lJob.OverlapMode := omSerialize
    else
      lJob.OverlapMode := omAllowOverlap;
    lJob.Run;
    lCron.TickAtUtcUs(lAt);
    AwaitHandshake(lFirstEntered, 'first admitted callback entered');
    if not aSerialize then
      SetMaxCronBeforeDispatchHook(
        procedure(const aMode: TmaxCronInvokeMode)
        begin
          if TInterlocked.Increment(lLaunches) = 2 then
          begin
            lLaunchEntered.SetEvent;
            AwaitHandshake(lLaunchRelease, 'release third admitted callback launch');
          end;
        end);
    lCron.TickAtUtcUs(lAt + cCronUsPerSecond);
    lTick := StartShutdownWorker(
      procedure
      begin
        try
          lCron.TickAtUtcUs(lAt + 2 * cCronUsPerSecond);
        finally
          if aSerialize then
            lLaunchEntered.SetEvent;
        end;
      end);
    AwaitHandshake(lLaunchEntered, 'all three occurrences reached dispatch');
    lBeforeShutdown := TInterlocked.CompareExchange(lCalls, 0, 0);
    Assert.IsTrue(lBeforeShutdown < 3, 'some admitted work has not started');
    Assert.IsFalse(lCron.Shutdown(0, spWait), 'admitted work keeps shutdown waiting');
    lLaunchRelease.SetEvent;
    lRelease.SetEvent;
    lTick.WaitFor;
    Assert.IsTrue(lTick.FatalException = nil, 'tick completed');
    Assert.IsTrue(lCron.Shutdown(cHandshakeMs, spWait), 'admitted background work drained');
    Assert.AreEqual(3, lCalls, 'all three admitted callbacks ran');
    Assert.AreEqual(lAt + 2 * cCronUsPerSecond, GetMaxCronCompletedThroughForTests(lJob),
      'the checkpoint covers all three completed occurrences');
  finally
    lRelease.SetEvent;
    lLaunchRelease.SetEvent;
    lTick.Free;
    SetMaxCronBeforeDispatchHook(nil);
    lCron.Shutdown(cHandshakeMs, spWait);
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    lLaunchRelease.Free;
    lLaunchEntered.Free;
    lRelease.Free;
    lFirstEntered.Free;
  end;
end;


procedure TTestGracefulShutdown.SerializedHeadRefusalLeavesNoFollower;
var
  lCron: TmaxCron;
  lJob: IMaxCronEvent;
  lHead, lRelease, lFollowerDone: TEvent;
  lHeadThread, lFollowerThread: TThread;
  lEngine: TTestEnvSnapshot;
  lAt, lCheckpoint: Int64;
  lCalls, lHeadHooks: Integer;
  lClosed: Boolean;
  lCounts: TMaxCronExecutionCountsForTests;
begin
  lEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  lCron := nil;
  lHeadThread := nil;
  lFollowerThread := nil;
  lHead := NewHandshake;
  lRelease := NewHandshake;
  lFollowerDone := NewHandshake;
  lCalls := 0;
  lHeadHooks := 0;
  try
    SetTestEnvironmentVariable('MAXCRON_ENGINE', 'scan');
    ResetMaxCronExecutionCountsForTests;
    lCron := TmaxCron.Create(ctPortable);
    lJob := lCron.Add('serialized head refusal', cOwnershipPlan,
      procedure(aSender: IMaxCronEvent)
      begin
        TInterlocked.Increment(lCalls);
      end);
    lJob.InvokeMode := imThread;
    lJob.OverlapMode := omSerialize;
    lAt := SetShutdownTestClock + cCronUsPerSecond;
    lJob.TimeZoneId := 'UTC';
    lJob.Run;
    lCheckpoint := GetMaxCronCompletedThroughForTests(lJob);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      begin
        if (aPoint <> cCronSlotAcquiredForTests) or (TInterlocked.Increment(lHeadHooks) <> 1) then
          Exit;
        lHead.SetEvent;
        Assert.IsTrue(lRelease.WaitFor(5 * cHandshakeMs) = TWaitResult.wrSignaled,
          'head released to check the gate');
      end);
    lHeadThread := StartShutdownWorker(
      procedure
      begin
        lCron.TickAtUtcUs(lAt);
      end);
    AwaitHandshake(lHead, 'first occurrence reached the admission gate');
    Assert.AreEqual(lAt + cCronUsPerSecond,
      lCron.WallUsToUtcUsForTests(CronDateTimeToInstantUs(lJob.NextSchedule)),
      'the next occurrence is due at the later tick');
    lFollowerThread := StartShutdownWorker(
      procedure
      begin
        try
          lCron.TickAtUtcUs(lAt + cCronUsPerSecond);
        finally
          lFollowerDone.SetEvent;
        end;
      end);
    // While the first cron selection is undecided, a later tick leaves the
    // occurrence for a future pass and does not publish a serialized follower.
    AwaitHandshake(lFollowerDone, 'later tick returned while the first admission was held');
    Assert.AreEqual(0, GetMaxCronExecutionCountsForTests.Admitted,
      'the later tick cannot admit a follower behind an undecided head');
    lClosed := lCron.Shutdown(0, spWait);
    lRelease.SetEvent;
    lHeadThread.WaitFor;
    lFollowerThread.WaitFor;
    Assert.IsTrue(lHeadThread.FatalException = nil, 'head tick raised');
    Assert.IsTrue(lFollowerThread.FatalException = nil, 'follower tick raised');
    Assert.IsTrue(lClosed, 'no execution is live before the head gate');
    Assert.IsTrue(lCron.Shutdown(0, spWait), 'refused head cannot strand a live follower');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.Admitted, 'neither occurrence was admitted');
    Assert.AreEqual(0, lCounts.OrphanedFollowers, 'the orphan drain was never needed');
    Assert.AreEqual(0, GetMaxCronLiveExecutionsForTests(lCron), 'no live executions remain');
    Assert.AreEqual(0, lCalls, 'neither callback ran');
    Assert.AreEqual(lCheckpoint, GetMaxCronCompletedThroughForTests(lJob), 'both tickets stay open');
  finally
    lRelease.SetEvent;
    lFollowerThread.Free;
    lHeadThread.Free;
    SetMaxCronAdmissionHook(nil);
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    lFollowerDone.Free;
    lRelease.Free;
    lHead.Free;
    RestoreTestEnvironmentVariable(lEngine);
  end;
end;

procedure TTestGracefulShutdown.CoalesceAfterCloseKeepsTicket;
var
  lCron: TmaxCron;
  lJob: IMaxCronEvent;
  lHead, lReleaseHead, lReplacement, lReleaseReplacement: TEvent;
  lReplacementThread: TThread;
  lAt, lSuccessorUs: Int64;
  lCalls: Integer;
  lHasOccurrence: Boolean;
  lCounts: TMaxCronExecutionCountsForTests;
begin
  lHead := NewHandshake;
  lReleaseHead := NewHandshake;
  lReplacement := NewHandshake;
  lReleaseReplacement := NewHandshake;
  lReplacementThread := nil;
  lCalls := 0;
  lSuccessorUs := 0;
  lHasOccurrence := False;
  lCron := TmaxCron.Create(ctPortable);
  try
    ResetMaxCronExecutionCountsForTests;
    lJob := lCron.Add('coalesce after close', cOwnershipPlan,
      procedure(aSender: IMaxCronEvent)
      var
        lMonoUs: Int64;
      begin
        if TInterlocked.Increment(lCalls) = 1 then
        begin
          lHead.SetEvent;
          AwaitHandshake(lReleaseHead, 'release coalescing head');
        end else begin
          lHasOccurrence := CurrentMaxCronOccurrenceForTests(lSuccessorUs, lMonoUs);
        end;
      end);
    lJob.InvokeMode := imThread;
    lJob.OverlapMode := omSerializeCoalesce;
    lAt := SetShutdownTestClock + cCronUsPerSecond;
    lJob.TimeZoneId := 'UTC';
    lJob.Run;
    lCron.TickAtUtcUs(lAt);
    AwaitHandshake(lHead, 'coalescing head active');
    lCron.TickAtUtcUs(lAt + cCronUsPerSecond);
    SetMaxCronAdmissionHook(
      procedure(const aEvent: IMaxCronEvent; const aPoint: Integer)
      begin
        if aPoint <> 1 then
          Exit;
        lReplacement.SetEvent;
        AwaitHandshake(lReleaseReplacement, 'release candidate replacement');
      end);
    lReplacementThread := StartShutdownWorker(
      procedure
      begin
        lCron.TickAtUtcUs(lAt + 2 * cCronUsPerSecond);
      end);
    AwaitHandshake(lReplacement, 'third ticket reached admission');
    Assert.IsFalse(lCron.Shutdown(0, spWait), 'head and pending follower are live');
    lReleaseReplacement.SetEvent;
    lReplacementThread.WaitFor;
    Assert.IsTrue(lReplacementThread.FatalException = nil, 'replacement tick raised');
    lReleaseHead.SetEvent;
    Assert.IsTrue(lCron.Shutdown(cHandshakeMs, spWait), 'head and follower settled');
    Assert.AreEqual(2, lCalls, 'the head and original follower ran');
    Assert.IsTrue(lHasOccurrence, 'the successor carried a scheduled ticket');
    Assert.AreEqual(lAt + cCronUsPerSecond, lSuccessorUs, 'the follower kept its original ticket');
    Assert.AreEqual(lAt + cCronUsPerSecond, GetMaxCronCompletedThroughForTests(lJob),
      'the replacement stays open');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(0, lCounts.OrphanedFollowers, 'no followers were orphaned');
  finally
    lReleaseReplacement.SetEvent;
    lReleaseHead.SetEvent;
    lReplacementThread.Free;
    SetMaxCronAdmissionHook(nil);
    lCron.Shutdown(cHandshakeMs, spWait);
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
    lReleaseReplacement.Free;
    lReplacement.Free;
    lReleaseHead.Free;
    lHead.Free;
  end;
end;


procedure TTestGracefulShutdown.DeletedEventDiscardsQueuedSerializedContinuation;
var
  lCron: TmaxCron;
  lJob: IMaxCronEvent;
  lCalls: Integer;
  lAt: Int64;
  lCounts: TMaxCronExecutionCountsForTests;
begin
  lCalls := 0;
  lCron := TmaxCron.Create(ctPortable);
  try
    ResetMaxCronExecutionCountsForTests;
    lAt := SetShutdownTestClock + cCronUsPerSecond;
    lJob := lCron.Add('queued serialized follow-up', cOwnershipPlan,
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCalls);
        if lCalls = 1 then
          lCron.TickAtUtcUs(lAt + cCronUsPerSecond);
      end);
    lJob.InvokeMode := imMainThread;
    lJob.OverlapMode := omSerialize;
    lJob.TimeZoneId := 'UTC';
    lJob.Run;
    lCron.TickAtUtcUs(lAt);
    Assert.AreEqual(1, lCalls, 'serialized follow-up is queued');
    Assert.IsTrue(lCron.Delete(lJob), 'event deleted while its follow-up is queued');
    CheckSynchronize;
    Assert.AreEqual(1, lCalls, 'deleted event has no further callbacks');
    Assert.AreEqual(lAt, GetMaxCronCompletedThroughForTests(lJob), 'only the head settled');
    lCounts := GetMaxCronExecutionCountsForTests;
    Assert.AreEqual(1, lCounts.Discarded, 'the queued follow-up was discarded');
    Assert.AreEqual(0, lCounts.Leaked, 'all admitted executions reached a terminal state');
  finally
    lCron.Free;
    SetMaxCronUtcClockHook(nil);
  end;
end;


procedure TTestGracefulShutdown.FailedOffThreadDestroyKeepsQueuedCallbackDiscarded;
var
  lCron: TmaxCron;
  lDead, lQueued: IMaxCronEvent;
  lDeadEntered, lReleaseDead, lTickDone, lDestroyDone: TEvent;
  lTickWorker, lDestroyWorker: TThread;
  lTickAt: TDateTime;
  lQueueCalls: Integer;
  lDestroyRaised: Boolean;
begin
  lCron := TmaxCron.Create(ctPortable);
  lDeadEntered := NewHandshake;
  lReleaseDead := NewHandshake;
  lTickDone := NewHandshake;
  lDestroyDone := NewHandshake;
  lTickWorker := nil;
  lDestroyWorker := nil;
  lQueueCalls := 0;
  lDestroyRaised := False;
  try
    lDead := lCron.Add('blocked dead letter', cOwnershipPlan,
      procedure(aEvent: IMaxCronEvent)
      begin
        raise EInjectedCallbackFailure.Create('enter blocked dead letter');
      end);
    lDead.InvokeMode := imThread;
    lDead.OnDeadLetterProc :=
      procedure(aEvent: IMaxCronEvent; const aError: string; const aAttempts: Integer)
      begin
        lDeadEntered.SetEvent;
        lReleaseDead.WaitFor(cHandshakeMs);
      end;
    lQueued := lCron.Add('queued main', cOwnershipPlan,
      procedure(aEvent: IMaxCronEvent)
      begin
        Inc(lQueueCalls);
      end);
    lQueued.InvokeMode := imMainThread;
    lDead.TimeZoneId := 'UTC';
    lQueued.TimeZoneId := 'UTC';
    lDead.Run;
    lQueued.Run;
    lTickAt := lDead.NextSchedule;
    if lQueued.NextSchedule > lDead.NextSchedule then
      lTickAt := lQueued.NextSchedule;
    lTickWorker := StartShutdownWorker(
      procedure
      begin
        lCron.TickAt(lTickAt);
        lTickDone.SetEvent;
      end);
    AwaitHandshake(lTickDone, 'callback queued before shutdown');
    AwaitHandshake(lDeadEntered, 'dead letter is active before shutdown');
    Assert.IsFalse(lCron.Shutdown(0, spWait), 'dead letter blocks shutdown');

    lDestroyWorker := StartShutdownWorker(
      procedure
      begin
        try
          lCron.Free;
          lCron := nil;
        except
          on E: Exception do
            lDestroyRaised := True;
        end;
        lDestroyDone.SetEvent;
      end);
    AwaitHandshake(lDestroyDone, 'off-main destruction attempt returned');
    Assert.IsTrue(lDestroyRaised, 'destroy must refuse while dead letter is active');
    CheckSynchronize;
    Assert.AreEqual(0, lQueueCalls, 'failed destruction must not reopen the queue');
  finally
    lReleaseDead.SetEvent;
    lDestroyWorker.Free;
    lTickWorker.Free;
    if lCron <> nil then
    begin
      lCron.Shutdown(cHandshakeMs, spWait);
      lCron.Free;
    end;
    lDestroyDone.Free;
    lTickDone.Free;
    lReleaseDead.Free;
    lDeadEntered.Free;
  end;
end;

procedure TTestGracefulShutdown.MainThreadShutdownPumpsRunningSynchronization(const aCancel: Boolean);
var
  lCron: TmaxCron;
  lRunning, lQueued: IMaxCronEvent;
  lRunningEntered, lTickDone: TEvent;
  lTickWorker: TThread;
  lPolicy: TmaxCronShutdownPolicy;
  lTickAt: TDateTime;
  lSynchronized, lQueuedCalls: Integer;
  lSynchronize: TThreadProcedure;
begin
  lCron := TmaxCron.Create(ctPortable);
  lRunningEntered := NewHandshake;
  lTickDone := NewHandshake;
  lTickWorker := nil;
  lSynchronized := 0;
  lQueuedCalls := 0;
  try
    lSynchronize :=
      procedure
      begin
        Inc(lSynchronized);
      end;
    lRunning := lCron.Add('synchronizing background', cOwnershipPlan,
      procedure(aEvent: IMaxCronEvent)
      begin
        lRunningEntered.SetEvent;
        TThread.Synchronize(nil, lSynchronize);
      end);
    lRunning.InvokeMode := imThread;
    lQueued := lCron.Add('pending main', cOwnershipPlan,
      procedure(aEvent: IMaxCronEvent)
      begin
        Inc(lQueuedCalls);
      end);
    lQueued.InvokeMode := imMainThread;
    lRunning.Run;
    lQueued.Run;
    lTickAt := lRunning.NextSchedule;
    if lQueued.NextSchedule > lTickAt then
      lTickAt := lQueued.NextSchedule;
    lTickWorker := StartShutdownWorker(
      procedure
      begin
        lCron.TickAt(lTickAt);
        lTickDone.SetEvent;
      end);
    AwaitHandshake(lTickDone, 'main callback queued');
    AwaitHandshake(lRunningEntered, 'running callback entered');
    lPolicy := spWait;
    if aCancel then
      lPolicy := spCancel;
    Assert.IsTrue(lCron.Shutdown(250, lPolicy), 'main-thread shutdown must service Synchronize');
    Assert.AreEqual(1, lSynchronized, 'synchronization finished inside shutdown');
    CheckSynchronize;
    Assert.AreEqual(0, lQueuedCalls, 'queued callback must not run while pumping');
  finally
    CheckSynchronize(1);
    lTickWorker.Free;
    lCron.Free;
    lTickDone.Free;
    lRunningEntered.Free;
    // lSynchronize is captured, so it lives in this method's closure frame and refers to that
    // frame. Clearing it after the scheduler is freed breaks the cycle.
    lSynchronize := nil;
  end;
end;

procedure TTestGracefulShutdown.WaitPolicy_DrainsCallbacksWithinTimeout;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStarted: TEvent;
  lFinished: TEvent;
  lTickAt: TDateTime;
  lShutdownResult: Boolean;
begin
  lCron := TmaxCron.Create(ctPortable);
  lStarted := TEvent.Create(nil, True, False, '');
  lFinished := TEvent.Create(nil, True, False, '');
  try
    lEvent := lCron.Add('ShutdownWait');
    lEvent.EventPlan := '* * * * * * * 0';
    lEvent.InvokeMode := imThread;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lStarted.SetEvent;
        TThread.Sleep(120);
        lFinished.SetEvent;
      end;
    lEvent.Run;

    lTickAt := lEvent.NextSchedule;
    lCron.TickAt(lTickAt);

    Assert.AreEqual(TWaitResult.wrSignaled, lStarted.WaitFor(1500), 'Expected callback to start');

    lShutdownResult := lCron.Shutdown(2000, TmaxCronShutdownPolicy.spWait);
    Assert.IsTrue(lShutdownResult, 'Wait shutdown should drain running callback');
    Assert.AreEqual(TWaitResult.wrSignaled, lFinished.WaitFor(0), 'Callback should be finished after wait shutdown');

    Assert.WillRaise(
      procedure
      begin
        lCron.Add('ShouldFailAfterShutdown');
      end,
      Exception);
  finally
    lFinished.Free;
    lStarted.Free;
    lCron.Free;
  end;
end;

procedure TTestGracefulShutdown.CancelPolicy_StopsFurtherDispatch;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lCount: Integer;
  lFirstTick: TDateTime;
begin
  lCount := 0;
  lCron := TmaxCron.Create(ctPortable);
  try
    lEvent := lCron.Add('ShutdownCancel');
    lEvent.EventPlan := '* * * * * * * 0';
    lEvent.InvokeMode := imMainThread;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCount);
      end;
    lEvent.Run;

    lFirstTick := lEvent.NextSchedule;
    lCron.TickAt(lFirstTick);
    Assert.AreEqual(1, lCount, 'Expected callback to fire before shutdown');

    Assert.IsTrue(lCron.Shutdown(1000, TmaxCronShutdownPolicy.spCancel),
      'Cancel shutdown should complete for idle scheduler');

    lCron.TickAt(IncSecond(lFirstTick, 1));
    Assert.AreEqual(1, lCount, 'No callbacks should run after cancel shutdown');
  finally
    lCron.Free;
  end;
end;

procedure TTestGracefulShutdown.ForcePolicy_ReturnsFalseWhenWorkStillRunning;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStarted: TEvent;
  lRelease: TEvent;
  lFinished: TEvent;
  lTickAt: TDateTime;
  lShutdownResult: Boolean;
  lStopwatch: TStopwatch;
begin
  lCron := TmaxCron.Create(ctPortable);
  lStarted := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lFinished := TEvent.Create(nil, True, False, '');
  try
    lEvent := lCron.Add('ShutdownForce');
    lEvent.EventPlan := '* * * * * * * 0';
    lEvent.InvokeMode := imThread;
    lEvent.OnScheduleProc :=
      procedure(aSender: IMaxCronEvent)
      begin
        lStarted.SetEvent;
        lRelease.WaitFor(5000);
        lFinished.SetEvent;
      end;
    lEvent.Run;

    lTickAt := lEvent.NextSchedule;
    lCron.TickAt(lTickAt);
    Assert.AreEqual(TWaitResult.wrSignaled, lStarted.WaitFor(1500), 'Expected callback to start');

    lStopwatch := TStopwatch.StartNew;
    lShutdownResult := lCron.Shutdown(50, TmaxCronShutdownPolicy.spForce);

    Assert.IsFalse(lShutdownResult, 'Force shutdown should report unfinished work when callback is still running');
    Assert.IsTrue(lStopwatch.ElapsedMilliseconds < 500, 'Force shutdown should return quickly');

    lRelease.SetEvent;
    Assert.AreEqual(TWaitResult.wrSignaled, lFinished.WaitFor(3000), 'Callback should finish after release');
  finally
    lFinished.Free;
    lRelease.Free;
    lStarted.Free;
    lCron.Free;
  end;
end;


procedure TTestGracefulShutdown.WaitPolicy_DiscardsQueuedMainThreadCallback;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lQueued: TEvent;
  lWorker: TThread;
  lTickAt: TDateTime;
  lCalls: Integer;
begin
  lCron := TmaxCron.Create(ctPortable);
  lQueued := TEvent.Create(nil, True, False, '');
  lWorker := nil;
  lCalls := 0;
  try
    lEvent := lCron.Add('QueuedAtShutdown', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCalls);
      end);
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    lTickAt := lEvent.NextSchedule;
    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        lCron.TickAt(lTickAt);
        lQueued.SetEvent;
      end);
    lWorker.FreeOnTerminate := False;
    lWorker.Start;

    Assert.AreEqual(TWaitResult.wrSignaled, lQueued.WaitFor(3000), 'Worker must finish queuing the callback');
    Assert.IsTrue(lEvent.NextSchedule > lTickAt, 'The worker must process the due occurrence');
    Assert.AreEqual(0, lCalls, 'The callback must still be queued');
    Assert.IsTrue(lCron.Shutdown(0, spWait), 'Pending main-thread work must be discarded without pumping');
    CheckSynchronize;
    Assert.AreEqual(0, lCalls, 'Pumping after shutdown must not invoke the callback');
    Assert.AreEqual(UInt64(0), lEvent.NumOfExecutionsPerformed);
  finally
    lWorker.Free;
    lCron.Free;
    lQueued.Free;
  end;
end;

procedure TTestGracefulShutdown.WaitPolicy_DiscardsQueuedSerializedContinuation;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lCalls: Integer;
begin
  lCron := TmaxCron.Create(ctPortable);
  lCalls := 0;
  try
    lEvent := lCron.Add('SerializedAtShutdown', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent)
      begin
        Inc(lCalls);
        if lCalls = 1 then
          lCron.TickAt(aSender.NextSchedule);
      end);
    lEvent.InvokeMode := imMainThread;
    lEvent.OverlapMode := omSerialize;
    lEvent.Run;
    lCron.TickAt(lEvent.NextSchedule);

    Assert.AreEqual(1, lCalls, 'The first callback must leave its serialized successor queued');
    Assert.IsTrue(lCron.Shutdown(0, spWait));
    CheckSynchronize;
    Assert.AreEqual(1, lCalls, 'Pumping after shutdown must not invoke the serialized successor');
    Assert.AreEqual(UInt64(1), lEvent.NumOfExecutionsPerformed);
  finally
    lCron.Free;
  end;
end;

procedure TTestGracefulShutdown.WaitPolicy_WaitsForRunningMainThreadCallback;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lStarted, lShutdownDone: TEvent;
  lWorker: TThread;
  lShutdownResult: Boolean;
  lCallbackWait: TWaitResult;
begin
  lCron := TmaxCron.Create(ctPortable);
  lStarted := TEvent.Create(nil, True, False, '');
  lShutdownDone := TEvent.Create(nil, True, False, '');
  lWorker := nil;
  lShutdownResult := True;
  lCallbackWait := TWaitResult.wrError;
  try
    lEvent := lCron.Add('RunningAtShutdown', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent)
      begin
        lStarted.SetEvent;
        lCallbackWait := lShutdownDone.WaitFor(3000);
      end);
    lEvent.InvokeMode := imMainThread;
    lEvent.Run;
    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        if lStarted.WaitFor(3000) = TWaitResult.wrSignaled then
        begin
          lShutdownResult := lCron.Shutdown(20, spWait);
          lShutdownDone.SetEvent;
        end;
      end);
    lWorker.FreeOnTerminate := False;
    lWorker.Start;

    lCron.TickAt(lEvent.NextSchedule);
    Assert.AreEqual(TWaitResult.wrSignaled, lCallbackWait, 'Shutdown must return while the callback is blocked');
    Assert.IsFalse(lShutdownResult, 'Shutdown must time out while the callback is running');
    Assert.IsTrue(lCron.Shutdown(1000, spWait), 'Shutdown must succeed after the callback returns');
  finally
    lWorker.Free;
    lCron.Free;
    lShutdownDone.Free;
    lStarted.Free;
  end;
end;

procedure TTestGracefulShutdown.WaitPolicy_WaitsForDeadLetterHandler;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lEntered, lRelease, lFinished: TEvent;
begin
  lCron := TmaxCron.Create(ctPortable);
  lEntered := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lFinished := TEvent.Create(nil, True, False, '');
  try
    lEvent := lCron.Add('DeadLetterAtShutdown', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent)
      begin
        raise EInvalidOp.Create('injected callback failure');
      end);
    lEvent.InvokeMode := imThread;
    lEvent.OnDeadLetterProc :=
      procedure(aSender: IMaxCronEvent; const aErrorText: string; const aAttempts: Integer)
      begin
        lEntered.SetEvent;
        lRelease.WaitFor(10000);
        lFinished.SetEvent;
      end;
    lEvent.Run;
    lCron.TickAt(lEvent.NextSchedule);

    Assert.AreEqual(TWaitResult.wrSignaled, lEntered.WaitFor(3000), 'Dead-letter handler must start');
    Assert.IsFalse(lCron.Shutdown(20, spWait), 'Shutdown must time out while the dead-letter handler is blocked');
    lRelease.SetEvent;
    Assert.IsTrue(lCron.Shutdown(3000, spWait), 'Shutdown must succeed after the handler returns');
    Assert.AreEqual(TWaitResult.wrSignaled, lFinished.WaitFor(0), 'The handler must have finished');
  finally
    lRelease.SetEvent;
    if lEntered.WaitFor(0) = TWaitResult.wrSignaled then
      lFinished.WaitFor(3000);
    lCron.Free;
    lFinished.Free;
    lRelease.Free;
    lEntered.Free;
  end;
end;

procedure TTestGracefulShutdown.WaitPolicy_SucceedsImmediatelyWhenIdle;
var
  lCron: TmaxCron;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    Assert.IsTrue(lCron.Shutdown(0, spWait));
  finally
    lCron.Free;
  end;
end;


procedure TTestGracefulShutdown.WaitPolicy_DrainsBackgroundDispatchBeforeCallbackStarts;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lDispatchEntered, lRelease, lCallbackRan: TEvent;
  lWorker: TThread;
  lTickAt: TDateTime;
begin
  lCron := TmaxCron.Create(ctPortable);
  lDispatchEntered := TEvent.Create(nil, True, False, '');
  lRelease := TEvent.Create(nil, True, False, '');
  lCallbackRan := TEvent.Create(nil, True, False, '');
  lWorker := nil;
  try
    lEvent := lCron.Add('BackgroundDispatchAtShutdown', '* * * * * * * 0',
      procedure(aSender: IMaxCronEvent)
      begin
        lCallbackRan.SetEvent;
      end);
    lEvent.InvokeMode := imThread;
    lEvent.Run;
    lTickAt := lEvent.NextSchedule;
    SetMaxCronBeforeDispatchHook(
      procedure(const aMode: TmaxCronInvokeMode)
      begin
        if aMode = imThread then
        begin
          lDispatchEntered.SetEvent;
          if lRelease.WaitFor(10000) <> TWaitResult.wrSignaled then
            raise EInvalidOp.Create('Timed out waiting to start the background dispatch');
        end;
      end);
    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        lCron.TickAt(lTickAt);
      end);
    lWorker.FreeOnTerminate := False;
    lWorker.Start;

    Assert.IsTrue(lDispatchEntered.WaitFor(3000) = TWaitResult.wrSignaled, 'The background dispatch must be admitted');
    Assert.IsFalse(lCron.Shutdown(0, spWait), 'An admitted background dispatch must prevent immediate shutdown');
    lRelease.SetEvent;
    Assert.IsTrue(lCron.Shutdown(3000, spWait), 'Shutdown must drain the admitted dispatch');
    Assert.IsTrue(lCallbackRan.WaitFor(0) = TWaitResult.wrSignaled, 'The admitted background callback must run');
  finally
    lRelease.SetEvent;
    lWorker.Free;
    SetMaxCronBeforeDispatchHook(nil);
    lCron.Free;
    lCallbackRan.Free;
    lRelease.Free;
    lDispatchEntered.Free;
  end;
end;
end.
