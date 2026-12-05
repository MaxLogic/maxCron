unit TestChildMain;
{$I maxCron.inc}

interface

const
  cCoordChildMode = '--maxcron-coord-child';
  cSharedChildMode = '--maxcron-shared-child';
  cSleeperChildMode = '--maxcron-coord-sleeper';
  cAllocChildMode = '--maxcron-alloc-child';
  cSleeperLifeKey = 'sleeper-life';

function IsTestChildMode: Boolean;
function RunTestChild: Integer;

implementation

uses
  {$IFDEF FPC}
  Classes, SyncObjs, SysUtils, TypInfo,
  {$ELSE}
  System.Classes, System.SyncObjs, System.SysUtils, System.TypInfo,
  {$ENDIF}
  {$IFDEF MSWINDOWS}
    {$IFDEF FPC}Windows,{$ELSE}Winapi.Windows,{$ENDIF}
  {$ELSE}
    {$IFDEF FPC}BaseUnix,{$ELSE}Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron, maxCron.Coordination, maxCron.Coordination.FileLock, maxCron.Internal.TimeZone,
  TestChildProcess, TestEnvironment, TestZoneFakes;

type
  TCoordChild = class
  private
    fDirectory: string;
    fCoordinator: IMaxCronRunCoordinator;
    fLock, fSleeperLife: IMaxCronRunLock;
    fClaim: ICronRunClaim;
    fSleeper: TTestChildProcess;
    fReport: string;
    procedure Report(const aFailure: TmaxCronCoordinationFailure;
      const aScheduledUtcUs: Int64; const aErrorText: string);
    function Claim(const aKey, aPolicy: string; aInstant: Int64): string;
    function Execute(const aCommand: string): string;
    function SpawnSleeper(const aReportedPid: string): string;
  public
    constructor Create(const aDirectory, aLockFolder: string);
    destructor Destroy; override;
    function Run(aLifetimeMs: Integer; aSleeper: Boolean): Integer;
  end;

  TSharedChild = class
  private
    fDirectory: string;
    fCoordinator: IMaxCronRunCoordinator;
    fCron: TmaxCron;
    fEvent: IMaxCronEvent;
    fUtcUs, fMonoUs: Int64;
    fDeadline: UInt64;
    fSequence: Integer;
    fBlocked, fArmBlock: Boolean;
    fErrors, fDeadLetters: Integer;
    fCallbackError: string;
    procedure Configure(const aWords: TStringList);
    procedure RecordRun(aSender: IMaxCronEvent);
    procedure RecordDeadLetter(aSender: IMaxCronEvent; const aError: string; const aAttempts: Integer);
    function Execute(const aCommand: string): string;
  public
    constructor Create(const aDirectory, aLockFolder: string);
    destructor Destroy; override;
    function Run(aLifetimeMs: Integer): Integer;
  end;

const
  cAwaitFreeTimeoutMs = 20000;

function IsTestChildMode: Boolean;
begin
  Result := (ParamStr(1) = cCoordChildMode) or (ParamStr(1) = cSleeperChildMode) or
    (ParamStr(1) = cSharedChildMode) or (ParamStr(1) = cAllocChildMode);
end;

constructor TCoordChild.Create(const aDirectory, aLockFolder: string);
begin
  inherited Create;
  fDirectory := aDirectory;
  fCoordinator := TmaxCronFileRunCoordinator.Create(aLockFolder);
end;

destructor TCoordChild.Destroy;
begin
  try
    fSleeper.Free;
  finally
    inherited Destroy;
  end;
end;

procedure TCoordChild.Report(const aFailure: TmaxCronCoordinationFailure;
  const aScheduledUtcUs: Int64; const aErrorText: string);
begin
  WriteChildLog(fDirectory, aErrorText);
  fReport := fReport + ' ' + GetEnumName(TypeInfo(TMaxCronCoordinationFailure), Ord(aFailure)) +
    ' ' + IntToStr(aScheduledUtcUs);
end;

procedure AwaitFree(const aCoordinator: IMaxCronRunCoordinator; const aKey: string);
var
  lDeadline: UInt64;
  lLock: IMaxCronRunLock;
begin
  lDeadline := TestChildClockMs + cAwaitFreeTimeoutMs;
  repeat
    lLock := aCoordinator.TryLock(aKey);
    if lLock <> nil then
      Exit;
    if TestChildClockMs >= lDeadline then
      raise Exception.Create('Timed out waiting for the OS lock to be released');
    Sleep(cChildPollMs);
  until False;
end;

function TCoordChild.Claim(const aKey, aPolicy: string; aInstant: Int64): string;
var
  lPolicy: TmaxCronCrashPolicy;
begin
  if fClaim <> nil then
    raise Exception.Create('Child already holds a claim');
  if aPolicy = 'rerun' then
    lPolicy := cpRerun
  else if aPolicy = 'skip' then
    lPolicy := cpSkip
  else
    raise Exception.Create('Unknown crash policy: ' + aPolicy);
  fReport := '';
  case CronTryClaimRun(fCoordinator, aKey, aInstant, lPolicy, Report, fClaim) of
    TCronRunClaimOutcome.Run: Result := 'run ' + IntToStr(fClaim.ScheduledUtcUs);
    TCronRunClaimOutcome.Busy: Result := 'busy';
    TCronRunClaimOutcome.Done: Result := 'done';
    TCronRunClaimOutcome.Failed: Result := 'failed';
  end;
  Result := Result + fReport;
end;

function TCoordChild.SpawnSleeper(const aReportedPid: string): string;
var
  lSleeperDirectory: string;
  lSentinel: NativeUInt;
  lLaunchState, lReportedPid: string;
  {$IFDEF MSWINDOWS}
  lSecurity: TSecurityAttributes;
  {$ENDIF}
begin
  if fSleeper <> nil then
    raise Exception.Create('Child already spawned a sleeper');
  lSleeperDirectory := TestChildPath(ExtractFileDir(fDirectory), 'sleeper');
  fSleeper := TTestChildProcess.Create(lSleeperDirectory);
  lLaunchState := 'private';
  {$IFDEF MSWINDOWS}
  lSecurity := Default(TSecurityAttributes);
  lSecurity.nLength := SizeOf(lSecurity);
  lSecurity.bInheritHandle := True;
  lSentinel := NativeUInt(CreateEventW(@lSecurity, True, False, nil));
  if lSentinel = 0 then
    RaiseLastOSError;
  {$ELSE}
  lSentinel := 0;
  {$ENDIF}
  try
    fSleeper.StartInParentScope(cSleeperChildMode, lSleeperDirectory, lSentinel);
    if fSleeper.AwaitAck(0) <> 'ready' then
      raise Exception.Create('Unexpected sleeper readiness acknowledgment');
    {$IFDEF MSWINDOWS}
    case WaitForSingleObject(THandle(lSentinel), 0) of
      WAIT_OBJECT_0: lLaunchState := 'inherited';
      WAIT_TIMEOUT: lLaunchState := 'private';
    else
      RaiseLastOSError;
    end;
    {$ENDIF}
    lReportedPid := aReportedPid;
    if lReportedPid = '' then
      lReportedPid := IntToStr(fSleeper.ProcessId);
    Result := 'spawned ' + lLaunchState + ' pid=' + lReportedPid;
    fSleeper.LeaveToParentScope;
  finally
    {$IFDEF MSWINDOWS}
    CloseHandle(THandle(lSentinel));
    {$ENDIF}
  end;
end;

function TCoordChild.Execute(const aCommand: string): string;
var
  lWords: TStringList;
  lState: TmaxCronRunState;
  lLock: IMaxCronRunLock;
begin
  lWords := TStringList.Create;
  try
    lWords.Delimiter := ' ';
    lWords.StrictDelimiter := True;
    lWords.DelimitedText := aCommand;
    if (lWords.Count = 2) and (lWords[0] = 'lock') then
    begin
      if fLock <> nil then
        raise Exception.Create('Child already holds a lock');
      fLock := fCoordinator.TryLock(lWords[1]);
      if fLock = nil then
        Exit('busy');
      Exit('held');
    end;
    if (lWords.Count = 3) and (lWords[0] = 'write') then
    begin
      if fLock = nil then
        raise Exception.Create('Child cannot write without a lock');
      lState.StartedUtcUs := StrToInt64(lWords[1]);
      lState.CompletedUtcUs := StrToInt64(lWords[2]);
      fLock.WriteState(lState);
      Exit('written');
    end;
    if aCommand = 'drop' then
    begin
      fLock := nil;
      Exit('dropped');
    end;
    if (lWords.Count = 2) and (lWords[0] = 'await-free') then
    begin
      AwaitFree(fCoordinator, lWords[1]);
      Exit('free');
    end;
    if (aCommand = 'spawn-sleeper') or (aCommand = 'spawn-sleeper-without-ack') then
      Exit(SpawnSleeper(''));
    if (lWords.Count = 2) and (lWords[0] = 'spawn-sleeper-reporting-pid') then
      Exit(SpawnSleeper(lWords[1]));
    if aCommand = 'sleeper-launch-identity' then
    begin
      if fSleeper = nil then
        raise Exception.Create('Child has not spawned a sleeper');
      Exit(UIntToStr(fSleeper.LaunchIdentity));
    end;
    if (lWords.Count = 4) and (lWords[0] = 'claim') then
      Exit(Claim(lWords[1], lWords[2], StrToInt64(lWords[3])));
    if aCommand = 'complete' then
    begin
      if fClaim = nil then
        raise Exception.Create('Child cannot complete without a claim');
      fClaim.Complete;
      fClaim := nil;
      Exit('completed');
    end;
    if (lWords.Count = 2) and (lWords[0] = 'state') then
    begin
      lLock := fCoordinator.TryLock(lWords[1]);
      if (lLock = nil) or (lLock.ReadState(lState) <> srValid) then
        raise Exception.Create('Child could not read valid state');
      Exit('state ' + IntToStr(lState.StartedUtcUs) + ' ' + IntToStr(lState.CompletedUtcUs));
    end;
    raise Exception.Create('Unknown child command: ' + aCommand);
  finally
    lWords.Free;
  end;
end;

function TCoordChild.Run(aLifetimeMs: Integer; aSleeper: Boolean): Integer;
var
  lDeadline: UInt64;
  lSequence: Integer;
  lCommand, lReply: string;
  lHoldCommands: Boolean;
begin
  lDeadline := TestChildClockMs + UInt64(aLifetimeMs);
  lHoldCommands := False;
  if aSleeper then
  begin
    // A separate OS lock witnesses the actual sleeper, independent of the
    // diagnostic PID in the holder's acknowledgment.
    fSleeperLife := fCoordinator.TryLock(cSleeperLifeKey);
    if fSleeperLife = nil then
      raise Exception.Create('Could not lock the sleeper lifetime file');
  end;
  PublishChildAck(fDirectory, 0, 'ready');
  lSequence := 1;
  while TestChildClockMs < lDeadline do
  begin
    if lHoldCommands or not ReadChildCommand(fDirectory, lSequence, lCommand) then
    begin
      Sleep(cChildPollMs);
      Continue;
    end;
    if lCommand = 'exit' then
    begin
      fLock := nil;
      fClaim := nil;
      PublishChildAck(fDirectory, lSequence, 'exiting');
      Exit(0);
    end;
    if lCommand = 'hold-commands' then
    begin
      lHoldCommands := True;
      lReply := 'holding commands';
    end else if aSleeper then
    begin
      if lCommand = 'process-id' then
        lReply := UIntToStr(Cardinal(
          {$IFDEF MSWINDOWS}GetCurrentProcessId{$ELSEIF Defined(FPC)}fpGetPid{$ELSE}getpid{$IFEND}))
      else if lCommand = 'ping' then
        lReply := 'alive'
      else
        raise Exception.Create('Unexpected sleeper command: ' + lCommand);
    end else begin
      lReply := Execute(lCommand);
    end;
    if lCommand <> 'spawn-sleeper-without-ack' then
      PublishChildAck(fDirectory, lSequence, lReply);
    Inc(lSequence);
  end;
  raise Exception.Create('Child lifetime expired');
end;

constructor TSharedChild.Create(const aDirectory, aLockFolder: string);
begin
  inherited Create;
  fDirectory := aDirectory;
  fCoordinator := TmaxCronFileRunCoordinator.Create(aLockFolder);
end;

destructor TSharedChild.Destroy;
begin
  try
    fEvent := nil;
    fCron.Free;
  finally
    SetMaxCronMonotonicClockHook(nil);
    SetMaxCronWallClockHook(nil);
    SetMaxCronUtcClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
    inherited Destroy;
  end;
end;

procedure TSharedChild.Configure(const aWords: TStringList);
begin
  if fCron <> nil then
    raise Exception.Create('Shared scheduler is already configured');
  fUtcUs := StrToInt64(aWords[4]);
  fMonoUs := StrToInt64(aWords[5]);
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('shared child UTC', TCronFixedZoneSource.Create(0))));
  SetMaxCronUtcClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := fUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := fMonoUs; end);
  fCron := TmaxCron.Create(ctPortable);
  fCron.RunCoordinator := fCoordinator;
  fCron.OnCoordinationError :=
    procedure(const aEvent: IMaxCronEvent; const aFailure: TmaxCronCoordinationFailure;
      const aScheduledUtc: TDateTime; const aErrorText: string)
    begin
      Inc(fErrors);
      WriteChildLog(fDirectory, 'coord-error ' + GetEnumName(TypeInfo(TMaxCronCoordinationFailure),
        Ord(aFailure)) + ' ' + IntToStr(CronDateTimeToInstantUs(aScheduledUtc)));
      WriteChildLog(fDirectory, 'coord-detail ' + aEvent.Name + ' ' + aErrorText);
    end;
  fEvent := fCron.Add(aWords[1]);
  fEvent.TimeZoneId := 'UTC';
  fEvent.EventPlan := aWords[2];
  fEvent.InvokeMode := imMainThread;
  fEvent.OnScheduleEvent := RecordRun;
  fEvent.OnDeadLetterEvent := RecordDeadLetter;
  fEvent.Scope := esShared;
  if aWords[3] = 'skip' then
    fEvent.CrashPolicy := cpSkip
  else if aWords[3] <> 'rerun' then
    raise Exception.Create('Unknown crash policy: ' + aWords[3]);
  fEvent.Run;
end;

procedure TSharedChild.RecordRun(aSender: IMaxCronEvent);
var
  lCommand: string;
  lRun: TMaxCronRunInfo;
begin
  try
    if not TryGetCurrentCronRun(lRun) then
      raise Exception.Create('Shared run is missing its scheduler context');
    WriteChildLog(fDirectory, 'run ' + IntToStr(lRun.ScheduledUtcUs) + ' ' + IntToStr(lRun.Attempt));
    if not fArmBlock then
      Exit;
    fArmBlock := False;
    PublishChildAck(fDirectory, fSequence, 'blocked');
    fBlocked := True;
    // The test may kill this process while the callback still owns its claim.
    while TestChildClockMs < fDeadline do
    begin
      if ReadChildCommand(fDirectory, fSequence + 1, lCommand) then
      begin
        if lCommand <> 'release' then
          raise Exception.Create('Expected release while shared callback was blocked');
        Exit;
      end;
      Sleep(cChildPollMs);
    end;
    raise Exception.Create('Shared callback release timed out');
  except
    on E: Exception do
    begin
      fCallbackError := E.ClassName + ': ' + E.Message;
      raise;
    end;
  end;
end;

procedure TSharedChild.RecordDeadLetter(aSender: IMaxCronEvent; const aError: string;
  const aAttempts: Integer);
begin
  Inc(fDeadLetters);
end;

function TSharedChild.Execute(const aCommand: string): string;
var
  lWords: TStringList;
begin
  lWords := TStringList.Create;
  try
    lWords.Delimiter := ' ';
    lWords.StrictDelimiter := True;
    lWords.DelimitedText := aCommand;
    if (lWords.Count = 6) and (lWords[0] = 'setup') then
    begin
      Configure(lWords);
      Exit('configured');
    end;
    if fEvent = nil then
      raise Exception.Create('Configure the shared scheduler before sending a command');
    if (lWords.Count = 3) and (lWords[0] = 'tick') then
    begin
      fUtcUs := StrToInt64(lWords[1]);
      fMonoUs := StrToInt64(lWords[2]);
      fCron.TickAtUtcUs(fUtcUs);
      // The scheduler can catch callback exceptions. Surface them to the parent.
      if fCallbackError <> '' then
        raise Exception.Create(fCallbackError);
      Exit('ticked');
    end;
    if aCommand = 'arm-block' then
    begin
      fArmBlock := True;
      Exit('armed');
    end;
    if aCommand = 'stats' then
      Exit('stats executions=' + UIntToStr(fEvent.NumOfExecutionsPerformed) +
        ' deadletters=' + IntToStr(fDeadLetters) + ' errors=' + IntToStr(fErrors));
    if aCommand = 'await-free' then
    begin
      AwaitFree(fCoordinator, fEvent.Name);
      Exit('free');
    end;
    raise Exception.Create('Unknown shared child command: ' + aCommand);
  finally
    lWords.Free;
  end;
end;

function TSharedChild.Run(aLifetimeMs: Integer): Integer;
var
  lCommand, lReply: string;
begin
  fDeadline := TestChildClockMs + UInt64(aLifetimeMs);
  PublishChildAck(fDirectory, 0, 'ready');
  fSequence := 1;
  while TestChildClockMs < fDeadline do
  begin
    if not ReadChildCommand(fDirectory, fSequence, lCommand) then
    begin
      Sleep(cChildPollMs);
      Continue;
    end;
    if lCommand = 'exit' then
    begin
      PublishChildAck(fDirectory, fSequence, 'exiting');
      Exit(0);
    end;
    lReply := Execute(lCommand);
    if fBlocked then
    begin
      fBlocked := False;
      Inc(fSequence);
      lReply := 'released';
    end;
    PublishChildAck(fDirectory, fSequence, lReply);
    Inc(fSequence);
  end;
  raise Exception.Create('Shared child lifetime expired');
end;

type
  TAllocProbeMode = (apmQueue, apmPool, apmThread, apmWinner, apmRollbackWins, apmIntervalTick,
    apmIntervalBatch, apmDetachedTick, apmDetachedHandoff, apmDetachedCapped,
    apmDetachedHandoffRace, apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
    apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
    apmResumeDetached);
  TAllocProbeManager = {$IFDEF FPC}TMemoryManager{$ELSE}TMemoryManagerEx{$ENDIF};
  TAllocProbeSize = {$IFDEF FPC}PtrUInt{$ELSE}NativeInt{$ENDIF};

  TAllocReleaseMarker = class(TInterfacedObject)
  public
    constructor Create;
    destructor Destroy; override;
  end;

  TAllocMemoryStore = class(TInterfacedObject, IMaxCronScheduleStore)
  public
    Saved: TArray<TMaxCronPersistedEvent>;
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  TAllocWakeProbe = class
  public
    procedure Notify(aSender: TObject);
  end;

var
  gAllocPrior: TAllocProbeManager;
  gAllocMode: TAllocProbeMode;
  gAllocUtc, gAllocMono: Int64;
  gAllocCount, gAllocOrdinal, gAllocFailedAt, gAllocCreated, gAllocReleased, gAllocCalls: Integer;
  gAllocDispatchHits: Integer;
  gAllocSeenUtcUs: TArray<Int64>;
  gAllocFired, gAllocWakeEntered, gAllocWakeReturn: TEvent;
  gAllocAcquireEntered, gAllocAcquireRelease: TEvent;
  gAllocCaught, gAllocShutdown, gAllocWonBeforeReturn, gAllocAcquireObserved: Boolean;
  gAllocDispatchEntered, gAllocFailedBeforeDispatch: Boolean;
  gAllocIssue: string;
  {$IFNDEF FPC}
  gAllocCapturedProc: TThreadProcedure;
  gAllocPumpArmed: Boolean;
  {$ENDIF}

threadvar
  gAllocProducer, gAllocObserve: Boolean;

constructor TAllocReleaseMarker.Create;
begin
  inherited Create;
  TInterlocked.Increment(gAllocCreated);
end;

destructor TAllocReleaseMarker.Destroy;
begin
  TInterlocked.Increment(gAllocReleased);
  inherited Destroy;
end;

procedure TAllocMemoryStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
begin
  Saved := Copy(aEvents);
end;

function TAllocMemoryStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
begin
  aEvents := Copy(Saved);
  Result := Length(aEvents) > 0;
end;

function FailAllocProbe(const aSize: TAllocProbeSize): Boolean;
begin
  Result := False;
  if not gAllocObserve then
    Exit;
  Inc(gAllocCount);
  if gAllocCount <> gAllocOrdinal then
    Exit;
  gAllocFailedAt := gAllocCount;
  gAllocFailedBeforeDispatch := not gAllocDispatchEntered;
  gAllocObserve := False;
  {$IFDEF FPC}
  OutOfMemoryError;
  {$ENDIF}
  Result := True;
end;

function AllocFaultGet(aSize: TAllocProbeSize): Pointer;
begin
  if FailAllocProbe(aSize) then
    Exit(nil);
  Result := gAllocPrior.GetMem(aSize);
end;

function AllocFaultAlloc(aSize: TAllocProbeSize): Pointer;
begin
  if FailAllocProbe(aSize) then
    Exit(nil);
  Result := gAllocPrior.AllocMem(aSize);
end;

function AllocFaultRealloc({$IFDEF FPC}var{$ENDIF} aMemory: Pointer; aSize: TAllocProbeSize): Pointer;
begin
  if (aSize <> 0) and FailAllocProbe(aSize) then
    Exit(nil);
  Result := gAllocPrior.ReallocMem(aMemory, aSize);
end;

{$IFNDEF FPC}
function WrapAllocPumpCallback(aProc: TThreadProcedure): TThreadProcedure;
begin
  Result :=
    procedure
    var
      lWasObserving: Boolean;
    begin
      lWasObserving := gAllocObserve;
      gAllocObserve := gAllocPumpArmed and (gAllocFailedAt = 0);
      try
        aProc();
      finally
        gAllocObserve := lWasObserving and (gAllocFailedAt = 0);
      end;
    end;
end;

procedure ObserveAllocPumpCallbacks(aThreadId: TThreadID; var aQueue, aForce: Boolean;
  var aMethod: TThreadMethod; var aProc: TThreadProcedure);
var
  lWasObserving: Boolean;
begin
  if not (aQueue and aForce and Assigned(aProc) and (gAllocProducer or gAllocObserve)) then
    Exit;
  // Wrapping a successor is test setup. The ensuing ForceQueue allocations
  // still run with observation enabled when called by the observed callback.
  lWasObserving := gAllocObserve;
  gAllocObserve := False;
  try
    aProc := WrapAllocPumpCallback(aProc);
  finally
    gAllocObserve := lWasObserving;
  end;
end;
{$ENDIF}

function AllocClockUtc: Int64;
begin
  Result := gAllocUtc;
end;

function AllocClockMono: Int64;
begin
  Result := gAllocMono;
end;

procedure ArmAllocDispatch(const aMode: TmaxCronInvokeMode);
begin
  if gAllocProducer and (aMode in [imTTask, imThread]) then
    gAllocObserve := True;
end;

procedure ArmAllocQueue(const aEvent: IMaxCronEvent; const aPoint: Integer);
begin
  if gAllocProducer and (gAllocMode = apmQueue) and (aPoint = cCronBeforePublishForTests) then
    gAllocObserve := True;
end;

procedure TriggerInjectedAllocFailure;
var
  lPointer: Pointer;
begin
  gAllocObserve := True;
  GetMem(lPointer, 64);
  try
    if lPointer = nil then
      raise EOutOfMemory.Create('injected allocation failure after publication');
  finally
    if lPointer <> nil then
      FreeMem(lPointer);
  end;
end;

procedure TAllocWakeProbe.Notify(aSender: TObject);
begin
  if not gAllocProducer then
    Exit;
  gAllocWakeEntered.SetEvent;
  if gAllocMode = apmRollbackWins then
  begin
    if gAllocAcquireEntered.WaitFor(5000) <> wrSignaled then
      raise Exception.Create('rollback-wins acquire wait expired');
  end else begin
    if gAllocWakeReturn.WaitFor(5000) <> wrSignaled then
      raise Exception.Create('callback-wins wake wait expired');
  end;
  TriggerInjectedAllocFailure;
end;

function CreateAllocCallback: TmaxCronNotifyProc;
var
  lAnchor: IInterface;
begin
  lAnchor := TAllocReleaseMarker.Create;
  Result :=
    procedure(aEvent: IMaxCronEvent)
    var
      lUtcUs, lMonoUs: Int64;
      lSavedObserve: Boolean;
    begin
      lSavedObserve := gAllocObserve;
      gAllocObserve := False;
      try
        if lAnchor = nil then
          raise Exception.Create('callback lost owning marker');
        if (gAllocMode in [apmIntervalBatch, apmDetachedTick, apmDetachedHandoff,
          apmDetachedCapped, apmDetachedHandoffRace, apmFixedDelayComplete,
          apmRestoreReplace, apmRestoreMerge, apmRestoreMergeEnabled,
          apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval, apmResumeDetached]) and
          CurrentMaxCronOccurrenceForTests(lUtcUs, lMonoUs) then
        begin
          SetLength(gAllocSeenUtcUs, Length(gAllocSeenUtcUs) + 1);
          gAllocSeenUtcUs[High(gAllocSeenUtcUs)] := lUtcUs;
        end;
        TInterlocked.Increment(gAllocCalls);
        gAllocFired.SetEvent;
      finally
        gAllocObserve := lSavedObserve;
      end;
    end;
end;

procedure AddDummyAllocIntervals(const aCron: TmaxCron; const aCount: Integer);
var
  i: Integer;
  lDummy: IMaxCronEvent;
begin
  for i := 1 to aCount do
  begin
    lDummy := aCron.AddInterval('dummy-' + IntToStr(i), 3600000,
      procedure(aEvent: IMaxCronEvent)
      begin
        // Filler event to place the interval deadline queue on a growth boundary.
      end, ivFixedRate);
    lDummy.InvokeMode := imMainThread;
    lDummy.Run;
  end;
end;

function RestoreDetachedAllocEvent(const aCron: TmaxCron;
  const aCallback: TmaxCronNotifyProc): IMaxCronEvent;
var
  lRestored: IMaxCronEvent;
begin
  lRestored := nil;
  if aCron.RestoreScheduleState(True,
    procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
    begin
      lRestored := aTarget;
      aTarget.OnScheduleProc := aCallback;
      aTarget.UserDataInterface := TAllocReleaseMarker.Create;
    end) <> 1 then
    raise Exception.Create('detached-tick restore failed');
  Result := lRestored;
end;

function RestoreReplaceAllocRows(const aCron: TmaxCron;
  const aCallback: TmaxCronNotifyProc): Integer;
begin
  Result := aCron.RestoreScheduleState(True,
    procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
    begin
      aTarget.OnScheduleProc := aCallback;
      aTarget.UserDataInterface := TAllocReleaseMarker.Create;
    end);
end;

function RestoreMergeAllocRow(const aCron: TmaxCron;
  const aCallback: TmaxCronNotifyProc; const aBinderEnable: Boolean): Integer;
begin
  Result := aCron.RestoreScheduleState(False,
    procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
    begin
      aTarget.OnScheduleProc := aCallback;
      aTarget.UserDataInterface := TAllocReleaseMarker.Create;
      if aBinderEnable then
        // Publish an ordinary wake from the merge binder before RestoreExecutionState runs.
        aTarget.Enabled := True;
      // Arm allocation faults right before RestoreExecutionState installs the
      // detached journal and publishes its wake into the deadline queue.
      gAllocObserve := True;
    end);
end;

function RunAllocProbeOnce(const aDirectory, aModeText: string; const aMode: TAllocProbeMode;
  const aOrdinal: Integer): Integer;
var
  lExpectedCalls, lPendingFree, lRestoredCount, i: Integer;
  lBaseUtcUs: Int64;
  lSavedPool: TTestEnvSnapshot;
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lSnap: TArray<IMaxCronEvent>;
  lStoreObj: TAllocMemoryStore;
  lStore: IMaxCronScheduleStore;
  lCallback: TmaxCronNotifyProc;
  lWorker: TThread;
  lWake: TAllocWakeProbe;
  lManager: TAllocProbeManager;
  lPreviousWake: TNotifyEvent;
  {$IFNDEF FPC}
  lPreviousAppException: TNotifyEvent;
  lProcToRun: TThreadProcedure;
  {$ENDIF}
  lCounts: TMaxCronExecutionCountsForTests;
  lSeedRow, lSeedRow2: TMaxCronPersistedEvent;
  lSawRepA, lSawRepB: Boolean;
  lSummary: string;
begin
  gAllocMode := aMode;
  gAllocOrdinal := aOrdinal;
  gAllocCount := 0;
  gAllocFailedAt := 0;
  gAllocCreated := 0;
  gAllocReleased := 0;
  gAllocCalls := 0;
  gAllocDispatchHits := 0;
  gAllocSeenUtcUs := nil;
  gAllocCaught := False;
  gAllocShutdown := False;
  gAllocWonBeforeReturn := False;
  gAllocAcquireObserved := False;
  gAllocDispatchEntered := False;
  gAllocFailedBeforeDispatch := False;
  gAllocIssue := '';
  {$IFNDEF FPC}
  gAllocCapturedProc := nil;
  {$ENDIF}
  lPendingFree := 0;
  lRestoredCount := 0;
  ResetMaxCronExecutionCountsForTests;

  lSavedPool := SaveTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL');
  gAllocUtc := CronDateTimeToInstantUs(EncodeDate(2036, 1, 1));
  lBaseUtcUs := gAllocUtc;
  gAllocMono := 10000000;
  SetMaxCronUtcClockHook(AllocClockUtc);
  SetMaxCronMonotonicClockHook(AllocClockMono);
  lCron := nil;
  lStoreObj := nil;
  lStore := nil;
  lWorker := nil;
  lWake := nil;
  if gAllocMode in [apmIntervalBatch, apmDetachedTick, apmDetachedHandoff, apmDetachedCapped,
    apmDetachedHandoffRace, apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
    apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
    apmResumeDetached] then
    SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
      CreateCronZone('alloc child UTC', TCronFixedZoneSource.Create(0))));
  lPreviousWake := WakeMainThread;
  {$IFNDEF FPC}
  // Isolated child processes start without an OnSynchronize hook; restore to nil in finally.
  if Assigned(TThread.OnSynchronize) then
    raise Exception.Create('Unexpected TThread.OnSynchronize hook in isolated alloc child');
  {$ENDIF}
  gAllocFired := TEvent.Create(nil, True, False, '');
  gAllocWakeEntered := TEvent.Create(nil, True, False, '');
  gAllocWakeReturn := TEvent.Create(nil, True, False, '');
  gAllocAcquireEntered := TEvent.Create(nil, True, False, '');
  gAllocAcquireRelease := TEvent.Create(nil, True, False, '');
  try
    if gAllocMode = apmThread then
      SetTestEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL', '0');
    lCron := TmaxCron.Create(ctPortable);
    lWake := TAllocWakeProbe.Create;
    lCallback := CreateAllocCallback();
    if gAllocMode in [apmDetachedTick, apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace] then
    begin
      lStoreObj := TAllocMemoryStore.Create;
      lStore := lStoreObj;
      lCron.ScheduleStore := lStore;
      lSeedRow := Default(TMaxCronPersistedEvent);
      lSeedRow.Name := 'allocation';
      if gAllocMode = apmDetachedCapped then
      begin
        lSeedRow.EventPlan := '@every 1s limit 1';
        lSeedRow.Enabled := True;
      end else begin
        lSeedRow.EventPlan := '@every 1s';
        lSeedRow.Enabled := False;
      end;
      lSeedRow.InvokeMode := imMainThread;
      lSeedRow.OverlapMode := omSerialize;
      lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      if gAllocMode = apmDetachedCapped then
        lSeedRow.DetachedIntervalDueUtcMs := [
          (lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs]
      else
        lSeedRow.DetachedIntervalDueUtcMs := [
          (lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs,
          (lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs,
          (lBaseUtcUs + 3 * cCronUsPerSecond) div cCronUsPerMs];
      lStoreObj.Save([lSeedRow]);
      lEvent := RestoreDetachedAllocEvent(lCron, lCallback);
      lCallback := nil;
      if gAllocMode = apmDetachedCapped then
      begin
        // Advance to the ordinary interval's due instant so the worker tick
        // admits the detached occurrence and parks the ordinary wake at capacity.
        Inc(gAllocUtc, cCronUsPerSecond);
        Inc(gAllocMono, cCronUsPerSecond);
      end;
    end else if gAllocMode = apmRestoreReplace then
    begin
      lStoreObj := TAllocMemoryStore.Create;
      lStore := lStoreObj;
      lCron.ScheduleStore := lStore;
      lSeedRow := Default(TMaxCronPersistedEvent);
      lSeedRow.Name := 'rep-a';
      lSeedRow.EventPlan := '@every 1s';
      lSeedRow.Enabled := False;
      lSeedRow.InvokeMode := imMainThread;
      lSeedRow.OverlapMode := omSerialize;
      lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeedRow.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs];
      lSeedRow2 := Default(TMaxCronPersistedEvent);
      lSeedRow2.Name := 'rep-b';
      lSeedRow2.EventPlan := '@every 1s';
      lSeedRow2.Enabled := True;
      lSeedRow2.InvokeMode := imMainThread;
      lSeedRow2.OverlapMode := omSerialize;
      lSeedRow2.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeedRow2.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs];
      lStoreObj.Save([lSeedRow, lSeedRow2]);
      SetLength(lStoreObj.Saved, 5);
      for i := 2 to 4 do
      begin
        lStoreObj.Saved[i] := Default(TMaxCronPersistedEvent);
        lStoreObj.Saved[i].Name := 'rep-pad-' + IntToStr(i);
        lStoreObj.Saved[i].EventPlan := '@every 1h';
        lStoreObj.Saved[i].Enabled := True;
        lStoreObj.Saved[i].InvokeMode := imMainThread;
        lStoreObj.Saved[i].OverlapMode := omSerialize;
      end;
      lEvent := lCron.AddInterval('incumbent', 10000, lCallback, ivFixedRate);
      lEvent.UserDataInterface := TAllocReleaseMarker.Create;
      lEvent.InvokeMode := imMainThread;
      lEvent.Run;
      lEvent := nil;
      lCron.TickAtUtcUs(gAllocUtc);
    end else if gAllocMode in [apmRestoreMerge, apmRestoreMergeEnabled, apmRestoreMergeBinderEnable] then
    begin
      lStoreObj := TAllocMemoryStore.Create;
      lStore := lStoreObj;
      lCron.ScheduleStore := lStore;
      lSeedRow := Default(TMaxCronPersistedEvent);
      lSeedRow.Name := 'merge-a';
      lSeedRow.EventPlan := '@every 1s';
      lSeedRow.Enabled := gAllocMode in [apmRestoreMergeEnabled, apmRestoreMergeBinderEnable];
      lSeedRow.InvokeMode := imMainThread;
      lSeedRow.OverlapMode := omSerialize;
      lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeedRow.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs];
      lStoreObj.Save([lSeedRow]);
      AddDummyAllocIntervals(lCron, 4);
      lCron.TickAtUtcUs(gAllocUtc);
    end else if gAllocMode in [apmPlanEditCron, apmPlanEditInterval] then
    begin
      lStoreObj := TAllocMemoryStore.Create;
      lStore := lStoreObj;
      lCron.ScheduleStore := lStore;
      lSeedRow := Default(TMaxCronPersistedEvent);
      lSeedRow.Name := 'allocation';
      lSeedRow.EventPlan := '@every 1s';
      lSeedRow.Dialect := cdMaxCron;
      lSeedRow.Enabled := True;
      lSeedRow.InvokeMode := imMainThread;
      lSeedRow.OverlapMode := omSerialize;
      lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeedRow.DetachedIntervalDueUtcMs := [(lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs];
      lStoreObj.Save([lSeedRow]);
      lEvent := RestoreDetachedAllocEvent(lCron, lCallback);
      lCallback := nil;
      AddDummyAllocIntervals(lCron, 3);
    end else if gAllocMode = apmResumeDetached then
    begin
      lStoreObj := TAllocMemoryStore.Create;
      lStore := lStoreObj;
      lCron.ScheduleStore := lStore;
      lSeedRow := Default(TMaxCronPersistedEvent);
      lSeedRow.Name := 'allocation';
      lSeedRow.EventPlan := '@every 1s';
      lSeedRow.Dialect := cdMaxCron;
      lSeedRow.Enabled := True;
      lSeedRow.Paused := True;
      lSeedRow.InvokeMode := imMainThread;
      lSeedRow.OverlapMode := omSerialize;
      lSeedRow.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
      lSeedRow.DetachedIntervalDueUtcMs := [
        (lBaseUtcUs + 1 * cCronUsPerSecond) div cCronUsPerMs,
        (lBaseUtcUs + 2 * cCronUsPerSecond) div cCronUsPerMs,
        (lBaseUtcUs + 3 * cCronUsPerSecond) div cCronUsPerMs,
        (lBaseUtcUs + 4 * cCronUsPerSecond) div cCronUsPerMs];
      lStoreObj.Save([lSeedRow]);
      lEvent := RestoreDetachedAllocEvent(lCron, lCallback);
      lCallback := nil;
      AddDummyAllocIntervals(lCron, 4);
    end else begin
      if gAllocMode = apmIntervalBatch then
      begin
        lStoreObj := TAllocMemoryStore.Create;
        lStore := lStoreObj;
        lCron.ScheduleStore := lStore;
        lCron.DefaultMisfirePolicy := mpCatchUpAll;
        lCron.DefaultMisfireCatchUpLimit := 10;
        lEvent := lCron.AddInterval('allocation', 1000, lCallback, ivFixedRate);
        lEvent.ValidTo := CronInstantUsToDateTime(gAllocUtc + 6 * cCronUsPerSecond);
      end else if gAllocMode = apmFixedDelayComplete then
      begin
        lStoreObj := TAllocMemoryStore.Create;
        lStore := lStoreObj;
        lCron.ScheduleStore := lStore;
        lEvent := lCron.AddInterval('allocation', 1000, lCallback, ivFixedDelay);
      end else
        lEvent := lCron.AddInterval('allocation', 1000, lCallback, ivFixedDelay);
      lCallback := nil;
      lEvent.UserDataInterface := TAllocReleaseMarker.Create;
      case gAllocMode of
        apmQueue, apmWinner, apmRollbackWins, apmIntervalTick, apmIntervalBatch,
          apmDetachedTick, apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace,
          apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
          apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
          apmResumeDetached: lEvent.InvokeMode := imMainThread;
        apmPool: lEvent.InvokeMode := imTTask;
        apmThread: lEvent.InvokeMode := imThread;
      end;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      if gAllocMode in [apmIntervalTick, apmIntervalBatch, apmFixedDelayComplete] then
        // Warm up timezone/clock caches before arming allocation faults inside DoIntervalTickAt.
        lCron.TickAtUtcUs(gAllocUtc);
      if gAllocMode = apmIntervalBatch then
      begin
        Inc(gAllocUtc, 5 * cCronUsPerSecond);
        Inc(gAllocMono, 5 * cCronUsPerSecond);
      end else begin
        Inc(gAllocUtc, cCronUsPerSecond);
        Inc(gAllocMono, cCronUsPerSecond);
      end;
    end;

    if gAllocMode = apmQueue then
      SetMaxCronAdmissionHook(ArmAllocQueue);
    if gAllocMode = apmIntervalBatch then
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if aPoint = cCronBeforeExecutionForTests then
            gAllocDispatchEntered := True;
        end);
    if gAllocMode = apmDetachedHandoffRace then
      SetMaxCronAdmissionHook(
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if (aPoint = cCronBeforeExecutionForTests) and (TInterlocked.Increment(gAllocDispatchHits) = 3) then
          begin
            // Pause the producer after admitting 1 and 2, before attempting 3.
            gAllocWakeEntered.SetEvent;
            if gAllocWakeReturn.WaitFor(5000) <> wrSignaled then
              raise Exception.Create('detached-handoff-race resume wait expired');
          end;
        end);
    if gAllocMode in [apmPool, apmThread] then
      SetMaxCronBeforeDispatchHook(ArmAllocDispatch);
    if gAllocMode = apmRollbackWins then
      SetMaxCronBeforeQueuedAcquireHook(
        procedure(const aTarget: IMaxCronEvent)
        begin
          gAllocAcquireObserved := True;
          gAllocAcquireEntered.SetEvent;
          if gAllocAcquireRelease.WaitFor(5000) <> wrSignaled then
            raise Exception.Create('rollback-wins release wait expired');
        end);

    if gAllocMode in [apmWinner, apmRollbackWins] then
    begin
      {$IFDEF FPC}
      WakeMainThread := lWake.Notify;
      {$ELSE}
      TThread.OnSynchronize :=
        procedure(aThreadId: TThreadID; var aQueue, aForce: Boolean;
          var aMethod: TThreadMethod; var aProc: TThreadProcedure)
        begin
          if gAllocProducer and aQueue and aForce then
          begin
            gAllocCapturedProc := aProc;
            aProc :=
              procedure
              begin
                // Handled directly on the main thread before publish unwinds.
              end;
            lWake.Notify(nil);
          end;
        end;
      {$ENDIF}
    end;

    {$IFNDEF FPC}
    if gAllocMode in [apmDetachedHandoff, apmDetachedCapped,
      apmDetachedHandoffRace, apmFixedDelayComplete] then
      TThread.OnSynchronize := ObserveAllocPumpCallbacks;
    {$ENDIF}
    lWorker := TThread.CreateAnonymousThread(
      procedure
      begin
        gAllocProducer := True;
        try
          try
            if gAllocMode in [apmIntervalTick, apmIntervalBatch, apmDetachedTick] then
              gAllocObserve := True;
            lCron.TickAtUtcUs(gAllocUtc);
          except
            on E: EOutOfMemory do
              gAllocCaught := True;
            on E: Exception do
              gAllocIssue := E.ClassName + ': ' + E.Message;
          end;
        finally
          gAllocProducer := False;
          gAllocObserve := False;
          if gAllocMode in [apmDetachedHandoff, apmDetachedCapped, apmFixedDelayComplete] then
            gAllocWakeEntered.SetEvent;
          if gAllocMode = apmRollbackWins then
            gAllocAcquireRelease.SetEvent;
        end;
      end);
    lWorker.FreeOnTerminate := False;

    if gAllocMode in [apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace, apmFixedDelayComplete] then
    begin
      lWorker.Start;
      // Wait via kernel event rather than TThread.WaitFor so main-thread CheckSynchronize
      // stays unpumped until the allocation fault manager is armed below.
      if gAllocWakeEntered.WaitFor(5000) <> wrSignaled then
        gAllocIssue := 'worker queue setup timed out';
      if gAllocMode in [apmDetachedCapped, apmFixedDelayComplete] then
        AddDummyAllocIntervals(lCron, 4);
    end;

    GetMemoryManager(gAllocPrior);
    lManager := gAllocPrior;
    lManager.GetMem := AllocFaultGet;
    lManager.AllocMem := AllocFaultAlloc;
    lManager.ReallocMem := AllocFaultRealloc;
    SetMemoryManager(lManager);
    try
      if gAllocMode in [apmPlanEditCron, apmPlanEditInterval] then
      begin
        gAllocObserve := True;
        try
          try
            if gAllocMode = apmPlanEditCron then
              lEvent.EventPlan := '* * * * * * * 0'
            else
              lEvent.EventPlan := '@every 2s';
          except
            on E: EOutOfMemory do
              gAllocCaught := True;
            on E: Exception do
              gAllocIssue := E.ClassName + ': ' + E.Message;
          end;
        finally
          gAllocObserve := False;
        end;
      end else if gAllocMode = apmResumeDetached then
      begin
        gAllocObserve := True;
        try
          try
            lEvent.Resume;
          except
            on E: EOutOfMemory do
              gAllocCaught := True;
            on E: Exception do
              gAllocIssue := E.ClassName + ': ' + E.Message;
          end;
        finally
          gAllocObserve := False;
        end;
      end else if gAllocMode in [apmRestoreReplace, apmRestoreMerge, apmRestoreMergeEnabled,
        apmRestoreMergeBinderEnable] then
      begin
        if gAllocMode = apmRestoreReplace then
          gAllocObserve := True;
        try
          try
            if gAllocMode = apmRestoreReplace then
              lRestoredCount := RestoreReplaceAllocRows(lCron, lCallback)
            else
              lRestoredCount := RestoreMergeAllocRow(lCron, lCallback,
                gAllocMode = apmRestoreMergeBinderEnable);
          except
            on E: EOutOfMemory do
              gAllocCaught := True;
            on E: Exception do
              gAllocIssue := E.ClassName + ': ' + E.Message;
          end;
        finally
          gAllocObserve := False;
        end;
      end else if gAllocMode in [apmDetachedHandoff, apmDetachedCapped,
        apmDetachedHandoffRace, apmFixedDelayComplete] then
      begin
        {$IFNDEF FPC}
        lPreviousAppException := ApplicationHandleException;
        ApplicationHandleException := nil;
        // A fault in CheckSynchronize's own list cleanup can leave Delphi's
        // ThreadLock held. Count dispatch allocations from inside the callback.
        gAllocPumpArmed := True;
        {$ELSE}
        gAllocObserve := True;
        {$ENDIF}
        try
          try
            while CheckSynchronize(0) do
            begin
              // Pump queued detached callbacks while armed for allocation faults.
            end;
          except
            on E: EOutOfMemory do
              gAllocCaught := True;
            on E: Exception do
              gAllocIssue := E.ClassName + ': ' + E.Message;
          end;
        finally
          gAllocObserve := False;
          {$IFNDEF FPC}
          gAllocPumpArmed := False;
          ApplicationHandleException := lPreviousAppException;
          {$ENDIF}
        end;
      end else begin
        lWorker.Start;
        if gAllocMode in [apmWinner, apmRollbackWins] then
        begin
          if gAllocWakeEntered.WaitFor(5000) = wrSignaled then
          begin
            {$IFDEF FPC}
            CheckSynchronize(0);
            {$ELSE}
            lProcToRun := gAllocCapturedProc;
            gAllocCapturedProc := nil;
            if Assigned(lProcToRun) then
            begin
              lProcToRun();
              lProcToRun := nil;
            end;
            {$ENDIF}
            if gAllocMode = apmWinner then
              gAllocWonBeforeReturn := gAllocFired.WaitFor(0) = wrSignaled;
          end;
          gAllocWakeReturn.SetEvent;
        end;
        lWorker.WaitFor;
      end;
    finally
      SetMemoryManager(gAllocPrior);
      WakeMainThread := lPreviousWake;
      {$IFNDEF FPC}
      TThread.OnSynchronize := nil;
      gAllocCapturedProc := nil;
      {$ENDIF}
    end;
    if gAllocMode = apmDetachedHandoffRace then
    begin
      gAllocWakeReturn.SetEvent;
      lWorker.WaitFor;
      SetMaxCronAdmissionHook(nil);
    end else if gAllocMode in [apmDetachedHandoff, apmDetachedCapped, apmFixedDelayComplete] then
      lWorker.WaitFor;
    if gAllocMode in [apmRestoreReplace, apmRestoreMerge, apmRestoreMergeEnabled,
      apmRestoreMergeBinderEnable] then
      lCallback := nil;

    while CheckSynchronize(0) do
    begin
      // Drain any queued closures after producer completion.
    end;
    if not (gAllocMode in [apmIntervalTick, apmIntervalBatch, apmDetachedTick,
      apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace,
      apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
      apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
      apmResumeDetached]) and not gAllocCaught then
      gAllocFired.WaitFor(3000);
    if gAllocMode in [apmIntervalTick, apmIntervalBatch, apmDetachedTick,
      apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace,
      apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
      apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
      apmResumeDetached] then
    begin
      if gAllocMode = apmIntervalBatch then
        SetMaxCronAdmissionHook(nil);
      if gAllocMode in [apmDetachedTick, apmDetachedHandoff, apmDetachedHandoffRace] then
      begin
        // Verify intermediate save preserves remaining detached slots in exact order before retry.
        lCron.SaveScheduleState;
        if (Length(lStoreObj.Saved) <> 1) and (gAllocIssue = '') then
          gAllocIssue := 'unexpected mid-fault saved row count ' + IntToStr(Length(lStoreObj.Saved))
        else if (Length(lStoreObj.Saved) = 1) and (gAllocIssue = '') then
        begin
          // Also verify already-delivered callbacks are strictly ordered prefix [+1s, ...].
          for i := 0 to High(gAllocSeenUtcUs) do
            if gAllocSeenUtcUs[i] <> lBaseUtcUs + Int64(i + 1) * cCronUsPerSecond then
            begin
              gAllocIssue := 'mid-fault delivered out of order at ' + IntToStr(i);
              Break;
            end;
          if (gAllocIssue = '') and
            (Length(gAllocSeenUtcUs) + Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs) <> 3) then
            gAllocIssue := 'mid-fault delivered+saved count mismatch ' +
              IntToStr(Length(gAllocSeenUtcUs)) + '+' +
              IntToStr(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs))
          else if gAllocIssue = '' then
            for i := 0 to High(lStoreObj.Saved[0].DetachedIntervalDueUtcMs) do
              if lStoreObj.Saved[0].DetachedIntervalDueUtcMs[i] <>
                (lBaseUtcUs + Int64(Length(gAllocSeenUtcUs) + i + 1) * cCronUsPerSecond) div cCronUsPerMs then
              begin
                gAllocIssue := 'mid-fault saved detached order mismatch at ' + IntToStr(i);
                Break;
              end;
        end;
      end else if gAllocMode = apmDetachedCapped then
      begin
        if (Length(gAllocSeenUtcUs) <> 1) and (gAllocIssue = '') then
          gAllocIssue := 'capped detached callback dropped under wake OOM, seen=' +
            IntToStr(Length(gAllocSeenUtcUs))
        else if (Length(gAllocSeenUtcUs) = 1) and
          (gAllocSeenUtcUs[0] <> lBaseUtcUs + cCronUsPerSecond) and (gAllocIssue = '') then
          gAllocIssue := 'unexpected capped detached callback instant';
      end else if gAllocMode = apmFixedDelayComplete then
      begin
        if (Length(gAllocSeenUtcUs) <> 1) and (gAllocIssue = '') then
          gAllocIssue := 'fixed-delay first delivery missing, seen=' + IntToStr(Length(gAllocSeenUtcUs));
        lCron.SaveScheduleState;
        if gAllocIssue = '' then
          for i := 0 to High(lStoreObj.Saved) do
            if (lStoreObj.Saved[i].Name = 'allocation') and
              (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 0) then
            begin
              gAllocIssue := 'completed fixed-delay left unsettled after wake OOM count=' +
                IntToStr(Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs));
              Break;
            end;
      end else if gAllocMode = apmRestoreReplace then
      begin
        lSnap := lCron.Snapshot;
        lSawRepA := False;
        lSawRepB := False;
        for i := 0 to High(lSnap) do
        begin
          if lSnap[i].Name = 'rep-a' then lSawRepA := True;
          if lSnap[i].Name = 'rep-b' then lSawRepB := True;
        end;
        if gAllocCaught then
        begin
          if (Length(lSnap) <> 1) and (gAllocIssue = '') then
            gAllocIssue := 'failed replace modified incumbent count=' + IntToStr(Length(lSnap))
          else if (gAllocIssue = '') and (lSawRepA or lSawRepB) then
            gAllocIssue := 'failed replace left partial registry state';
        end else begin
          if ((lRestoredCount <> 5) or (Length(lSnap) <> 5)) and (gAllocIssue = '') then
            gAllocIssue := 'committed replace row count mismatch restored=' + IntToStr(lRestoredCount) +
              ' snap=' + IntToStr(Length(lSnap))
          else if (gAllocIssue = '') and (not lSawRepA or not lSawRepB) then
            gAllocIssue := 'committed replace missing expected replacement events';
        end;
        lSnap := nil;
      end else if gAllocMode in [apmRestoreMerge, apmRestoreMergeEnabled, apmRestoreMergeBinderEnable] then
      begin
        lCron.SaveScheduleState;
        if gAllocCaught then
        begin
          for i := 0 to High(lStoreObj.Saved) do
            if (lStoreObj.Saved[i].Name = 'merge-a') and
              (lStoreObj.Saved[i].Enabled or (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 0)) and
              (gAllocIssue = '') then
            begin
              gAllocIssue := 'failed merge left runnable/detached work installed';
              Break;
            end;
        end else begin
          if (lRestoredCount <> 1) and (gAllocIssue = '') then
            gAllocIssue := 'committed merge row count mismatch ' + IntToStr(lRestoredCount);
        end;
      end else if gAllocMode in [apmPlanEditCron, apmPlanEditInterval] then
      begin
        lCron.SaveScheduleState;
        if gAllocCaught then
        begin
          for i := 0 to High(lStoreObj.Saved) do
            if (lStoreObj.Saved[i].Name = 'allocation') and
              (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 1) and (gAllocIssue = '') then
              gAllocIssue := 'pre-tick failed plan edit lost detached count=' +
                IntToStr(Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs)) +
                ' plan=' + lEvent.EventPlan;
        end;
      end else if gAllocMode = apmResumeDetached then
      begin
        if gAllocCaught then
        begin
          if not lEvent.Paused and (gAllocIssue = '') then
            gAllocIssue := 'failed Resume cleared Paused flag'
          else if (gAllocIssue = '') and not lEvent.Resume then
            gAllocIssue := 'retry Resume returned False after OOM';
        end else if lEvent.Paused and (gAllocIssue = '') then
          gAllocIssue := 'committed Resume left event paused';
      end;
      // Verify the interval wake was not stranded by the injected allocation failure.
      if gAllocMode in [apmIntervalBatch, apmPlanEditInterval] then
      begin
        Inc(gAllocUtc, 2 * cCronUsPerSecond);
        Inc(gAllocMono, 2 * cCronUsPerSecond);
      end else begin
        Inc(gAllocUtc, cCronUsPerSecond);
        Inc(gAllocMono, cCronUsPerSecond);
      end;
      lCron.TickAtUtcUs(gAllocUtc);
      while CheckSynchronize(0) do
      begin
        // Drain any callback queued by the recovery tick.
      end;
      if not (gAllocMode in [apmRestoreReplace, apmRestoreMerge, apmRestoreMergeEnabled,
        apmRestoreMergeBinderEnable]) and
        (gAllocCalls = 0) and (gAllocIssue = '') then
        gAllocIssue := 'interval wake stranded';
      if gAllocMode = apmIntervalBatch then
      begin
        if lEvent.Enabled and (gAllocIssue = '') then
          gAllocIssue := 'batch event did not expire after recovery tick';
        if ((gAllocFailedAt = 0) or gAllocFailedBeforeDispatch) and (gAllocIssue = '') then
        begin
          if Length(gAllocSeenUtcUs) <> 6 then
            gAllocIssue := 'expected 6 recovered batch deliveries, got ' + IntToStr(Length(gAllocSeenUtcUs))
          else
            for i := 0 to 5 do
              if gAllocSeenUtcUs[i] <> lBaseUtcUs + Int64(i + 1) * cCronUsPerSecond then
              begin
                gAllocIssue := 'unexpected recovered due at slot ' + IntToStr(i);
                Break;
              end;
        end else if (gAllocIssue = '') and
          ((Length(gAllocSeenUtcUs) = 0) or
           (gAllocSeenUtcUs[High(gAllocSeenUtcUs)] <> lBaseUtcUs + 6 * cCronUsPerSecond)) then
          gAllocIssue := 'final +6s slot missing after partial batch fault';
        lCron.SaveScheduleState;
        if (Length(lStoreObj.Saved) <> 1) and (gAllocIssue = '') then
          gAllocIssue := 'unexpected saved row count ' + IntToStr(Length(lStoreObj.Saved))
        else if (Length(lStoreObj.Saved) = 1) and (Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs) <> 0) and
          (gAllocIssue = '') then
          gAllocIssue := 'orphaned detached interval tickets count=' +
            IntToStr(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs));
        lCron.ScheduleStore := nil;
        lStore := nil;
      end else if gAllocMode in [apmDetachedTick, apmDetachedHandoff, apmDetachedHandoffRace] then
      begin
        if (Length(gAllocSeenUtcUs) <> 3) and (gAllocIssue = '') then
          gAllocIssue := 'expected 3 detached deliveries after retry, got ' + IntToStr(Length(gAllocSeenUtcUs))
        else if gAllocIssue = '' then
          for i := 0 to 2 do
            if gAllocSeenUtcUs[i] <> lBaseUtcUs + Int64(i + 1) * cCronUsPerSecond then
            begin
              gAllocIssue := 'unexpected detached delivery at slot ' + IntToStr(i);
              Break;
            end;
        lCron.SaveScheduleState;
        if (Length(lStoreObj.Saved) <> 1) and (gAllocIssue = '') then
          gAllocIssue := 'unexpected saved row count ' + IntToStr(Length(lStoreObj.Saved))
        else if (Length(lStoreObj.Saved) = 1) and (Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs) <> 0) and
          (gAllocIssue = '') then
          gAllocIssue := 'unsettled detached interval tickets count=' +
            IntToStr(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs));
        lCron.ScheduleStore := nil;
        lStore := nil;
      end else if gAllocMode = apmDetachedCapped then
      begin
        if lEvent.Enabled and (gAllocIssue = '') then
          gAllocIssue := 'capped interval event did not retire after wake recovery tick';
        if (Length(gAllocSeenUtcUs) <> 1) and (gAllocIssue = '') then
          gAllocIssue := 'expected 1 capped detached delivery, got ' + IntToStr(Length(gAllocSeenUtcUs));
        lCron.SaveScheduleState;
        if (Length(lStoreObj.Saved) < 1) and (gAllocIssue = '') then
          gAllocIssue := 'unexpected saved row count ' + IntToStr(Length(lStoreObj.Saved))
        else if gAllocIssue = '' then
          for i := 0 to High(lStoreObj.Saved) do
            if (lStoreObj.Saved[i].Name = 'allocation') and
              (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 0) then
            begin
              gAllocIssue := 'unsettled capped detached tickets count=' +
                IntToStr(Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs));
              Break;
            end;
        lCron.ScheduleStore := nil;
        lStore := nil;
      end else if gAllocMode = apmFixedDelayComplete then
      begin
        if (Length(gAllocSeenUtcUs) <> 2) and (gAllocIssue = '') then
          gAllocIssue := 'expected 2 fixed-delay deliveries after wake recovery, got ' +
            IntToStr(Length(gAllocSeenUtcUs))
        else if (gAllocIssue = '') and
          ((gAllocSeenUtcUs[0] <> lBaseUtcUs + 1 * cCronUsPerSecond) or
           (gAllocSeenUtcUs[1] <> lBaseUtcUs + 2 * cCronUsPerSecond)) then
          gAllocIssue := 'unexpected fixed-delay delivery timestamps';
        lCron.SaveScheduleState;
        if gAllocIssue = '' then
          for i := 0 to High(lStoreObj.Saved) do
            if (lStoreObj.Saved[i].Name = 'allocation') and
              (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 0) then
            begin
              gAllocIssue := 'fixed-delay recovery left detached tickets count=' +
                IntToStr(Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs));
              Break;
            end;
        lCron.ScheduleStore := nil;
        lStore := nil;
      end else if gAllocMode = apmRestoreReplace then
      begin
        if not gAllocCaught and (gAllocIssue = '') then
        begin
          lSawRepA := False;
          lSawRepB := False;
          for i := 0 to High(gAllocSeenUtcUs) do
          begin
            if gAllocSeenUtcUs[i] = lBaseUtcUs + 1 * cCronUsPerSecond then
              lSawRepA := True;
            if gAllocSeenUtcUs[i] = lBaseUtcUs + 2 * cCronUsPerSecond then
              lSawRepB := True;
          end;
          if not lSawRepA or not lSawRepB then
            gAllocIssue := 'committed replace missed detached replay after wake recovery';
        end;
        lCron.ScheduleStore := nil;
        lStore := nil;
      end else if gAllocMode in [apmRestoreMerge, apmRestoreMergeEnabled, apmRestoreMergeBinderEnable] then
      begin
        if gAllocCaught then
        begin
          if (gAllocCalls <> 0) and (gAllocIssue = '') then
            gAllocIssue := 'failed merge dispatched callback count=' + IntToStr(gAllocCalls);
        end else begin
          if ((gAllocMode = apmRestoreMerge) and (Length(gAllocSeenUtcUs) <> 1)) or
             ((gAllocMode in [apmRestoreMergeEnabled, apmRestoreMergeBinderEnable]) and
              (Length(gAllocSeenUtcUs) <> 2)) or
             ((Length(gAllocSeenUtcUs) > 0) and (gAllocSeenUtcUs[0] <> lBaseUtcUs + 1 * cCronUsPerSecond)) then
          begin
            if gAllocIssue = '' then
              gAllocIssue := 'committed merge unexpected delivery count=' + IntToStr(Length(gAllocSeenUtcUs));
          end;
          lCron.SaveScheduleState;
          if gAllocIssue = '' then
            for i := 0 to High(lStoreObj.Saved) do
              if (lStoreObj.Saved[i].Name = 'merge-a') and
                (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 0) then
              begin
                gAllocIssue := 'committed merge left unsettled detached tickets';
                Break;
              end;
        end;
        lCron.ScheduleStore := nil;
        lStore := nil;
      end else if gAllocMode in [apmPlanEditCron, apmPlanEditInterval] then
      begin
        lCron.SaveScheduleState;
        if gAllocCaught then
        begin
          if ((lEvent.EventPlan <> '@every 1s') or not lEvent.Enabled or
            (gAllocCalls < 2)) and (gAllocIssue = '') then
            gAllocIssue := 'failed plan edit state plan=' + lEvent.EventPlan + ' en=' +
              BoolToStr(lEvent.Enabled, True) + ' calls=' + IntToStr(gAllocCalls) +
              ' next=' + DateTimeToStr(lEvent.NextSchedule) +
              ' det=' + IntToStr(Length(lStoreObj.Saved[0].DetachedIntervalDueUtcMs));
        end else begin
          if ((gAllocMode = apmPlanEditCron) and ((lEvent.EventPlan <> '* * * * * * * 0') or not lEvent.Enabled)) or
            ((gAllocMode = apmPlanEditInterval) and ((lEvent.EventPlan <> '@every 2s') or not lEvent.Enabled or
              (gAllocCalls <> 1))) then
            if gAllocIssue = '' then
              gAllocIssue := 'committed plan edit state plan=' + lEvent.EventPlan + ' en=' +
                BoolToStr(lEvent.Enabled, True) + ' calls=' + IntToStr(gAllocCalls);
        end;
        if (gAllocIssue = '') and not gAllocCaught then
          for i := 0 to High(lStoreObj.Saved) do
            if (lStoreObj.Saved[i].Name = 'allocation') and
              (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 0) then
            begin
              gAllocIssue := 'committed plan edit retained detached tickets';
              Break;
            end;
        lCron.ScheduleStore := nil;
        lStore := nil;
      end else if gAllocMode = apmResumeDetached then
      begin
        if ((gAllocCalls <> 5) or lEvent.Paused or not lEvent.Enabled) and (gAllocIssue = '') then
          gAllocIssue := 'resumed detached state calls=' + IntToStr(gAllocCalls) +
            ' paused=' + BoolToStr(lEvent.Paused, True) + ' en=' + BoolToStr(lEvent.Enabled, True);
        lCron.SaveScheduleState;
        if gAllocIssue = '' then
          for i := 0 to High(lStoreObj.Saved) do
            if (lStoreObj.Saved[i].Name = 'allocation') and
              (Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs) <> 0) then
            begin
              gAllocIssue := 'resumed detached retained unsettled entries count=' +
                IntToStr(Length(lStoreObj.Saved[i].DetachedIntervalDueUtcMs));
              Break;
            end;
        lCron.ScheduleStore := nil;
        lStore := nil;
      end;
      if gAllocMode in [apmRestoreReplace, apmRestoreMerge, apmRestoreMergeEnabled,
        apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval, apmResumeDetached] then
        lCron.Clear
      else begin
        lCron.Delete(lEvent);
        lEvent := nil;
      end;
      lPendingFree := GetMaxCronPendingFreeCountForTests(lCron);
      if lPendingFree = 0 then
        gAllocShutdown := lCron.Shutdown(5000, spWait)
      else
        gAllocShutdown := False;
    end else
      gAllocShutdown := lCron.Shutdown(5000, spWait);
  finally
    WakeMainThread := lPreviousWake;
    {$IFNDEF FPC}
    TThread.OnSynchronize := nil;
    gAllocCapturedProc := nil;
    {$ENDIF}
    SetMaxCronBeforeQueuedAcquireHook(nil);
    SetMaxCronBeforeDispatchHook(nil);
    SetMaxCronAdmissionHook(nil);
    gAllocWakeReturn.SetEvent;
    lWorker.Free;
    if (lCron <> nil) and (lStore <> nil) then
      lCron.ScheduleStore := nil;
    lStore := nil;
    lSnap := nil;
    if not (gAllocMode in [apmIntervalTick, apmIntervalBatch, apmDetachedTick,
      apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace,
      apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
      apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
      apmResumeDetached]) or (lPendingFree = 0) then
      lCron.Free;
    lEvent := nil;
    lCallback := nil;
    lWake.Free;
    gAllocAcquireRelease.Free;
    gAllocAcquireEntered.Free;
    gAllocWakeReturn.Free;
    gAllocWakeEntered.Free;
    gAllocFired.Free;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    gAllocSeenUtcUs := nil;
    if gAllocMode in [apmIntervalBatch, apmDetachedTick, apmDetachedHandoff, apmDetachedCapped,
      apmDetachedHandoffRace, apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
      apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
      apmResumeDetached] then
      SetCronSystemTimeZoneForTests(nil);
    RestoreTestEnvironmentVariable(lSavedPool);
  end;

  lCounts := GetMaxCronExecutionCountsForTests;
  lSummary := Format('PROBE %s ordinal=%d failedAt=%d caught=%s shutdown=%s calls=%d freed=%d ' +
    'pendingFree=%d won=%s acq=%s admitted=%d completed=%d rolledback=%d discarded=%d leaked=%d issue=%s',
    [aModeText, gAllocOrdinal, gAllocFailedAt, BoolToStr(gAllocCaught, True),
     BoolToStr(gAllocShutdown, True), gAllocCalls, gAllocReleased, lPendingFree,
     BoolToStr(gAllocWonBeforeReturn, True), BoolToStr(gAllocAcquireObserved, True),
     lCounts.Admitted, lCounts.Completed, lCounts.RolledBack, lCounts.Discarded, lCounts.Leaked, gAllocIssue]);
  WriteChildLog(aDirectory, lSummary);

  if gAllocMode in [apmIntervalTick, apmIntervalBatch, apmDetachedTick,
    apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace,
    apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
    apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
    apmResumeDetached] then
  begin
    if (gAllocIssue <> '') or not gAllocShutdown or (lPendingFree <> 0) or
      (gAllocReleased <> gAllocCreated) or (lCounts.Leaked <> 0) or
      ((gAllocFailedAt <> 0) and ((gAllocFailedAt <> gAllocOrdinal) or
        ((gAllocMode in [apmIntervalTick, apmIntervalBatch, apmDetachedTick]) and not gAllocCaught))) then
      Exit(1);
    Exit(0);
  end;

  lExpectedCalls := Ord((gAllocOrdinal = 0) or (gAllocMode = apmWinner));
  if (gAllocIssue <> '') or not gAllocShutdown or (gAllocReleased <> 2) or
    (gAllocCalls <> lExpectedCalls) or (lCounts.Admitted <> 1) or
    (lCounts.Leaked <> 0) or (lCounts.Discarded <> 0) or
    (lCounts.Completed <> lExpectedCalls) or (lCounts.RolledBack <> 1 - lExpectedCalls) or
    (gAllocFailedAt <> gAllocOrdinal) or (gAllocCaught <> (gAllocOrdinal <> 0)) or
    ((gAllocMode = apmWinner) and not gAllocWonBeforeReturn) or
    ((gAllocMode = apmRollbackWins) and not gAllocAcquireObserved) then
    Exit(1);
  Result := 0;
end;

function RunHeapContinuationRebuildProbe(const aDirectory: string;
  const aInjectRebuildFailure: Boolean): Integer;
var
  lSavedEngine: TTestEnvSnapshot;
  lCron: TmaxCron;
  lStoreObj: TAllocMemoryStore;
  lStore: IMaxCronScheduleStore;
  lSeed: TMaxCronPersistedEvent;
  lEvent2: IMaxCronEvent;
  lBaseUtcUs, lUtcUs, lMonoUs: Int64;
  lCalls, lFollowerCalls: Integer;
  lWorkerError: string;
  lWorkerWaitRes: TWaitResult;
  lVisitedBefore, lRebuildsBefore, lVisitedAfter, lRebuildsAfter: UInt64;
  lHeapCountAfterB, lIndexCountAfterB, lHeapCountAfterA, lIndexCountAfterA: Integer;
  lBinder: TmaxCronRestoreBinder;
  lCallback1, lInterleaver: TmaxCronNotifyProc;
begin
  lBaseUtcUs := CronDateTimeToInstantUs(EncodeDate(2036, 6, 1)) + Int64(12) * 3600 * cCronUsPerSecond;
  lUtcUs := lBaseUtcUs;
  lMonoUs := 10000000;
  lCalls := 0;
  lFollowerCalls := 0;
  lWorkerError := '';
  lWorkerWaitRes := TWaitResult.wrError;
  lVisitedBefore := 0;
  lRebuildsBefore := 0;
  lVisitedAfter := 0;
  lRebuildsAfter := 0;
  lHeapCountAfterB := -1;
  lIndexCountAfterB := -1;
  lHeapCountAfterA := -1;
  lIndexCountAfterA := -1;
  lEvent2 := nil;
  lCron := nil;
  lSavedEngine := SaveTestEnvironmentVariable('MAXCRON_ENGINE');
  SetTestEnvironmentVariable('MAXCRON_ENGINE', 'heap');
  SetMaxCronUtcClockHook(function: Int64 begin Result := lUtcUs; end);
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := lMonoUs; end);
  SetCronSystemTimeZoneForTests(TZoneAsSystemZone.Create(
    CreateCronZone('child-heap-cont-utc0', TCronFixedZoneSource.Create(0))));
  try
    lStoreObj := TAllocMemoryStore.Create;
    lStore := lStoreObj;
    lCron := TmaxCron.Create(ctPortable);
    lCron.ScheduleStore := lStore;
    lCron.DefaultMisfirePolicy := mpCatchUpAll;
    lCron.DefaultMisfireCatchUpLimit := 1;
    lSeed := Default(TMaxCronPersistedEvent);
    lSeed.Name := 'cont-heap-interleave';
    lSeed.EventPlan := '* * * * * * * 0';
    lSeed.Dialect := cdMaxCron;
    lSeed.Enabled := True;
    lSeed.MisfirePolicy := mpCatchUpAll;
    lSeed.InvokeMode := imMainThread;
    lSeed.NextSchedule := CronInstantUsToDateTime(lBaseUtcUs + cCronUsPerSecond);
    lSeed.NextScheduleNeedsResolve := True;
    lStoreObj.Save([lSeed]);
    lCallback1 :=
      procedure(aSender: IMaxCronEvent)
      begin
        TInterlocked.Increment(lCalls);
      end;
    lBinder :=
      procedure(const aTarget: IMaxCronEvent; const aRow: TMaxCronPersistedEvent)
      begin
        aTarget.OnScheduleProc := lCallback1;
      end;
    if lCron.RestoreScheduleState(True, lBinder) <> 1 then
    begin
      WriteChildLog(aDirectory, 'restore failed');
      Exit(1);
    end;
    lInterleaver :=
      procedure(aSender: IMaxCronEvent)
      var
        lTickB: TThread;
        lTickBDone: TEvent;
      begin
        if TInterlocked.Increment(lFollowerCalls) <> 1 then Exit;
        lCron.GetTickMetricsForTests(lVisitedBefore, lRebuildsBefore);
        lTickBDone := TEvent.Create(nil, True, False, '');
        lTickB := nil;
        try
          if aInjectRebuildFailure then
            // Fail on the second insertion (between fHeapItems.Add and fHeapIndexById.AddOrSetValue)
            // so the rebuild exception handler must clear both a populated index and partial heap.
            SetMaxCronFailHeapRebuildForTests(2);
          lTickB := TThread.CreateAnonymousThread(
            procedure
            begin
              try
                try
                  lCron.TickAtUtcUs(lBaseUtcUs + cCronUsPerSecond);
                except
                  on E: Exception do
                    lWorkerError := E.ClassName + ': ' + E.Message;
                end;
              finally
                if aInjectRebuildFailure then
                  SetMaxCronFailHeapRebuildForTests(0);
                lTickBDone.SetEvent;
              end;
            end);
          lTickB.FreeOnTerminate := False;
          lTickB.Start;
          lWorkerWaitRes := lTickBDone.WaitFor(5000);
          if lWorkerWaitRes <> TWaitResult.wrSignaled then
          begin
            WriteChildLog(aDirectory, 'Tick B wait timed out (deadlock)');
            Halt(1);
          end;
          lTickB.WaitFor;
          lCron.GetTickMetricsForTests(lVisitedAfter, lRebuildsAfter);
          GetMaxCronHeapCountsForTests(lCron, lHeapCountAfterB, lIndexCountAfterB);
        finally
          if aInjectRebuildFailure then
            SetMaxCronFailHeapRebuildForTests(0);
          lTickB.Free;
          lTickBDone.Free;
        end;
      end;
    lEvent2 := lCron.Add('cont-rebuild-interleaver', '* * * * * * * 0', lInterleaver);
    lEvent2.InvokeMode := imMainThread;
    lEvent2.MisfirePolicy := mpSkip;
    lEvent2.Run;
    // Prime heap at T+0s with both Event 1 (T+1s continuation) and Event 2 (T+1s due).
    lCron.TickAtUtcUs(lUtcUs);
    if TInterlocked.CompareExchange(lCalls, 0, 0) <> 0 then
    begin
      WriteChildLog(aDirectory, Format('unexpected prime calls=%d', [lCalls]));
      Exit(1);
    end;
    // Tick A at T+1s: resolves Event 1's continuation, interleaves Tick B's RebuildHeapLocked
    // inside Event 2's callback, then completes Tick A's reschedule phase.
    Inc(lUtcUs, cCronUsPerSecond);
    Inc(lMonoUs, cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    GetMaxCronHeapCountsForTests(lCron, lHeapCountAfterA, lIndexCountAfterA);
    if lWorkerWaitRes <> TWaitResult.wrSignaled then
    begin
      WriteChildLog(aDirectory, Format('Tick B wait result=%d', [Ord(lWorkerWaitRes)]));
      Exit(1);
    end;
    if aInjectRebuildFailure then
    begin
      if Pos('Injected heap rebuild allocation failure', lWorkerError) <= 0 then
      begin
        WriteChildLog(aDirectory, 'expected Tick B rebuild failure, got: ' + lWorkerError);
        Exit(1);
      end;
      if (lHeapCountAfterB <> 0) or (lIndexCountAfterB <> 0) then
      begin
        WriteChildLog(aDirectory, Format(
          'expected empty heap/index after failed Tick B rebuild, got heap=%d index=%d',
          [lHeapCountAfterB, lIndexCountAfterB]));
        Exit(1);
      end;
      if (lHeapCountAfterA <> 0) or (lIndexCountAfterA <> 0) then
      begin
        WriteChildLog(aDirectory, Format(
          'expected empty heap/index after Tick A dirty reinsertion skip, got heap=%d index=%d',
          [lHeapCountAfterA, lIndexCountAfterA]));
        Exit(1);
      end;
    end else if lWorkerError <> '' then
    begin
      WriteChildLog(aDirectory, 'unexpected Tick B error: ' + lWorkerError);
      Exit(1);
    end;
    if lRebuildsAfter <> lRebuildsBefore + 1 then
    begin
      WriteChildLog(aDirectory, Format('expected rebuilds=%d, got %d', [lRebuildsBefore + 1, lRebuildsAfter]));
      Exit(1);
    end;
    if lVisitedAfter < lVisitedBefore then
    begin
      WriteChildLog(aDirectory, Format('visited regressed: %d -> %d', [lVisitedBefore, lVisitedAfter]));
      Exit(1);
    end;
    if TInterlocked.CompareExchange(lFollowerCalls, 0, 0) <> 1 then
    begin
      WriteChildLog(aDirectory, Format('expected follower calls=1, got %d', [lFollowerCalls]));
      Exit(1);
    end;
    if TInterlocked.CompareExchange(lCalls, 0, 0) <> 0 then
    begin
      WriteChildLog(aDirectory, Format('expected 0 calls at continuation resolve, got %d', [lCalls]));
      Exit(1);
    end;
    // Advance to overdue T+5s (3s past T+2s); with catch-up limit 1, Event 1 must fire once.
    lUtcUs := lBaseUtcUs + 5 * cCronUsPerSecond;
    Inc(lMonoUs, 4 * cCronUsPerSecond);
    lCron.TickAtUtcUs(lUtcUs);
    if TInterlocked.CompareExchange(lCalls, 0, 0) <> 1 then
    begin
      WriteChildLog(aDirectory, Format('expected 1 callback at overdue T+5s, got %d', [lCalls]));
      Exit(1);
    end;
    if not lCron.Shutdown(5000, spWait) then
    begin
      WriteChildLog(aDirectory, 'shutdown failed');
      Exit(1);
    end;
    Result := 0;
  finally
    SetMaxCronFailHeapRebuildForTests(0);
    if lCron <> nil then
    begin
      lCron.Shutdown(5000, spWait);
      lCron.Free;
    end;
    lEvent2 := nil;
    lStore := nil;
    lBinder := nil;
    lCallback1 := nil;
    lInterleaver := nil;
    SetMaxCronUtcClockHook(nil);
    SetMaxCronMonotonicClockHook(nil);
    SetCronSystemTimeZoneForTests(nil);
    RestoreTestEnvironmentVariable(lSavedEngine);
  end;
end;

function RunFollowerEnqueueGrowProbe(const aDirectory: string): Integer;
var
  lCron: TmaxCron;
  lEvent: IMaxCronEvent;
  lHeadEntered, lHeadHold, lPromotedEntered, lPromotedHold: TEvent;
  lManager: TAllocProbeManager;
  lCallback: TmaxCronNotifyProc;
  lHook: TmaxCronAdmissionHook;
  lEnteredCount, lCompletedCount, lOrdinal, lExpectedCalls: Integer;
  lCaught, lShutdownOk: Boolean;
  {$IFDEF FPC}
  lSawFailure: Boolean;
  {$ENDIF}
begin
  {$IFDEF FPC}
  lSawFailure := False;
  {$ENDIF}
  for lOrdinal := 1 to 64 do
  begin
    lCron := nil;
    lEvent := nil;
    lCallback := nil;
    lHook := nil;
    lHeadEntered := TEvent.Create(nil, True, False, '');
    lHeadHold := TEvent.Create(nil, True, False, '');
    lPromotedEntered := TEvent.Create(nil, True, False, '');
    lPromotedHold := TEvent.Create(nil, True, False, '');
    lEnteredCount := 0;
    lCompletedCount := 0;
    lCaught := False;
    try
      lCron := TmaxCron.Create(ctPortable);
      lCallback :=
        procedure(aSender: IMaxCronEvent)
        var
          lSeq: Integer;
        begin
          lSeq := TInterlocked.Increment(lEnteredCount);
          if lSeq = 1 then
          begin
            lHeadEntered.SetEvent;
            lHeadHold.WaitFor(5000);
          end else if lSeq = 2 then
          begin
            lPromotedEntered.SetEvent;
            lPromotedHold.WaitFor(5000);
          end;
          TInterlocked.Increment(lCompletedCount);
        end;
      lEvent := lCron.Add('follower-enqueue-grow', '* * * * * * * 0', lCallback);
      lEvent.InvokeMode := imThread;
      lEvent.OverlapMode := omSerialize;
      lEvent.Run;
      // Call #1 becomes serialized head on a background thread (fChainBackground = True).
      if not lEvent.RunNow then
      begin
        WriteChildLog(aDirectory, Format('ordinal=%d head RunNow returned False', [lOrdinal]));
        Exit(1);
      end;
      if lHeadEntered.WaitFor(5000) <> TWaitResult.wrSignaled then
      begin
        WriteChildLog(aDirectory, Format('ordinal=%d head entry timed out', [lOrdinal]));
        Halt(1);
      end;
      // Fill fPendingExecutions to exact initial ring capacity (0 -> 4, Count = Capacity = 4).
      if not lEvent.RunNow or not lEvent.RunNow or not lEvent.RunNow or not lEvent.RunNow then
      begin
        WriteChildLog(aDirectory, Format('ordinal=%d follower fill RunNow returned False', [lOrdinal]));
        Exit(1);
      end;
      // Release head so Follower #1 dequeues and promotes (fHead = 1, Count = 3),
      // then refill the wrapped slot so the next follower must grow the wrapped ring.
      lHeadHold.SetEvent;
      if lPromotedEntered.WaitFor(5000) <> TWaitResult.wrSignaled then
      begin
        WriteChildLog(aDirectory, Format('ordinal=%d promoted entry timed out', [lOrdinal]));
        Halt(1);
      end;
      if not lEvent.RunNow then
      begin
        WriteChildLog(aDirectory, Format('ordinal=%d wrapped refill RunNow returned False', [lOrdinal]));
        Exit(1);
      end;
      gAllocOrdinal := lOrdinal;
      gAllocCount := 0;
      gAllocFailedAt := 0;
      gAllocDispatchEntered := False;
      gAllocObserve := False;
      lHook :=
        procedure(const aTarget: IMaxCronEvent; const aPoint: Integer)
        begin
          if aPoint = cCronBeforePendingPublishForTests then
            gAllocObserve := True;
        end;
      SetMaxCronAdmissionHook(lHook);
      GetMemoryManager(gAllocPrior);
      lManager := gAllocPrior;
      lManager.GetMem := AllocFaultGet;
      lManager.AllocMem := AllocFaultAlloc;
      lManager.ReallocMem := AllocFaultRealloc;
      SetMemoryManager(lManager);
      try
        try
          lEvent.RunNow;
        except
          on E: EOutOfMemory do
            lCaught := True;
        end;
      finally
        gAllocObserve := False;
        SetMemoryManager(gAllocPrior);
        SetMaxCronAdmissionHook(nil);
      end;
      {$IFDEF FPC}
      if lCaught then
        lSawFailure := True;
      {$ENDIF}
      lPromotedHold.SetEvent;
      lShutdownOk := lCron.Shutdown(5000, spWait);
      if not lShutdownOk then
      begin
        WriteChildLog(aDirectory, Format('ordinal=%d Shutdown(spWait) timed out (leaked live pin)', [lOrdinal]));
        Exit(1);
      end;
      lExpectedCalls := 6 + Ord(not lCaught);
      if TInterlocked.CompareExchange(lCompletedCount, 0, 0) <> lExpectedCalls then
      begin
        WriteChildLog(aDirectory, Format('ordinal=%d expected %d calls, got %d',
          [lOrdinal, lExpectedCalls, lCompletedCount]));
        Exit(1);
      end;
      if gAllocFailedAt = 0 then
        Break;
    finally
      gAllocObserve := False;
      SetMaxCronAdmissionHook(nil);
      lHeadHold.SetEvent;
      lPromotedHold.SetEvent;
      if lCron <> nil then
      begin
        lCron.Shutdown(5000, spWait);
        lCron.Free;
      end;
      lEvent := nil;
      lCallback := nil;
      lHook := nil;
      lHeadEntered.Free;
      lHeadHold.Free;
      lPromotedEntered.Free;
      lPromotedHold.Free;
    end;
  end;
  {$IFDEF FPC}
  if not lSawFailure then
  begin
    WriteChildLog(aDirectory, 'expected wrapped follower queue growth failure after promotion, none observed');
    Exit(1);
  end;
  {$ENDIF}
  Result := 0;
end;

function RunAllocChild(const aDirectory, aSpec: string): Integer;
var
  lColon, lOrdinal, i: Integer;
  lModeText: string;
  lMode: TAllocProbeMode;
begin
  lColon := Pos(':', aSpec);
  if lColon <= 1 then
    raise Exception.Create('Invalid alloc probe spec: ' + aSpec);
  lModeText := Copy(aSpec, 1, lColon - 1);
  if not TryStrToInt(Copy(aSpec, lColon + 1, MaxInt), lOrdinal) or (lOrdinal < 0) then
    raise Exception.Create('Invalid alloc probe ordinal: ' + aSpec);
  if lModeText = 'heap-cont-dedup' then
    Exit(RunHeapContinuationRebuildProbe(aDirectory, False))
  else if lModeText = 'heap-cont-rebuild-fail' then
    Exit(RunHeapContinuationRebuildProbe(aDirectory, True))
  else if lModeText = 'follower-enqueue-grow' then
    Exit(RunFollowerEnqueueGrowProbe(aDirectory));
  if lModeText = 'queue' then
    lMode := apmQueue
  else if lModeText = 'pool' then
    lMode := apmPool
  else if lModeText = 'thread' then
    lMode := apmThread
  else if lModeText = 'winner' then
    lMode := apmWinner
  else if lModeText = 'rollback-wins' then
    lMode := apmRollbackWins
  else if lModeText = 'interval-tick' then
    lMode := apmIntervalTick
  else if lModeText = 'interval-batch' then
    lMode := apmIntervalBatch
  else if lModeText = 'detached-tick' then
    lMode := apmDetachedTick
  else if lModeText = 'detached-handoff' then
    lMode := apmDetachedHandoff
  else if lModeText = 'detached-capped' then
    lMode := apmDetachedCapped
  else if lModeText = 'detached-handoff-race' then
    lMode := apmDetachedHandoffRace
  else if lModeText = 'fixed-delay-complete' then
    lMode := apmFixedDelayComplete
  else if lModeText = 'restore-replace' then
    lMode := apmRestoreReplace
  else if lModeText = 'restore-merge' then
    lMode := apmRestoreMerge
  else if lModeText = 'restore-merge-enabled' then
    lMode := apmRestoreMergeEnabled
  else if lModeText = 'restore-merge-binder-enable' then
    lMode := apmRestoreMergeBinderEnable
  else if lModeText = 'plan-edit-cron' then
    lMode := apmPlanEditCron
  else if lModeText = 'plan-edit-interval' then
    lMode := apmPlanEditInterval
  else if lModeText = 'resume-detached' then
    lMode := apmResumeDetached
  else
    raise Exception.Create('Unknown alloc probe mode: ' + lModeText);

  if (lMode in [apmIntervalTick, apmIntervalBatch, apmDetachedTick,
    apmDetachedHandoff, apmDetachedCapped, apmDetachedHandoffRace,
    apmFixedDelayComplete, apmRestoreReplace, apmRestoreMerge,
    apmRestoreMergeEnabled, apmRestoreMergeBinderEnable, apmPlanEditCron, apmPlanEditInterval,
    apmResumeDetached]) and (lOrdinal = 0) then
  begin
    for i := 1 to 512 do
    begin
      Result := RunAllocProbeOnce(aDirectory, lModeText, lMode, i);
      if Result <> 0 then
        Exit;
      if gAllocFailedAt = 0 then
      begin
        if i <= 1 then
          Exit(1);
        Exit(0);
      end;
    end;
    // Fail closed if the sweep hits its cap without reaching a clean pass.
    Exit(1);
  end;

  Result := RunAllocProbeOnce(aDirectory, lModeText, lMode, lOrdinal);
end;

function RunTestChild: Integer;
var
  {$IFDEF MSWINDOWS}
  lSentinel: UInt64;
  {$ENDIF}
  lChild: TCoordChild;
  lShared: TSharedChild;
  lDirectory: string;
  lLifetime: Integer;
begin
  lDirectory := ParamStr(3);
  try
    {$IFDEF MSWINDOWS}
    if (ParamCount = 9) and (ParamStr(1) = cSleeperChildMode) and
      (ParamStr(8) = '--sentinel-handle') and TryStrToUInt64(ParamStr(9), lSentinel) then
    begin
      // Signal the inherited event, if available, before publishing readiness.
      SetEvent(THandle(lSentinel));
    end else
    {$ENDIF}
    if ParamCount <> 7 then
      raise Exception.Create('Invalid test child argument count');
    if (ParamStr(2) <> '--dir') or (ParamStr(4) <> '--lock') or
      (ParamStr(6) <> '--max-life-ms') or not TryStrToInt(ParamStr(7), lLifetime) or
      (lLifetime <= 0) or (lLifetime > cChildMaxLifeMs) or not DirectoryExists(lDirectory) then
      raise Exception.Create('Invalid test child arguments');
    if ParamStr(1) = cAllocChildMode then
      Exit(RunAllocChild(lDirectory, ParamStr(5)));
    if ParamStr(1) = cSharedChildMode then
    begin
      lShared := TSharedChild.Create(lDirectory, ParamStr(5));
      try
        Exit(lShared.Run(lLifetime));
      finally
        lShared.Free;
      end;
    end;
    lChild := TCoordChild.Create(lDirectory, ParamStr(5));
    try
      Result := lChild.Run(lLifetime, ParamStr(1) = cSleeperChildMode);
    finally
      lChild.Free;
    end;
  except
    on E: Exception do
    begin
      if DirectoryExists(lDirectory) then
        WriteChildLog(lDirectory, E.ClassName + ': ' + E.Message);
      Result := 2;
    end;
  end;
end;

end.

