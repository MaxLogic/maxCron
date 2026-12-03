unit TestChildMain;
{$I maxCron.inc}

interface

const
  cCoordChildMode = '--maxcron-coord-child';
  cSharedChildMode = '--maxcron-shared-child';
  cSleeperChildMode = '--maxcron-coord-sleeper';
  cSleeperLifeKey = 'sleeper-life';

function IsTestChildMode: Boolean;
function RunTestChild: Integer;

implementation

uses
  {$IFDEF FPC}
  Classes, SysUtils, TypInfo,
  {$ELSE}
  System.Classes, System.SysUtils, System.TypInfo,
  {$ENDIF}
  {$IFDEF MSWINDOWS}
    {$IFDEF FPC}Windows,{$ELSE}Winapi.Windows,{$ENDIF}
  {$ELSE}
    {$IFDEF FPC}BaseUnix,{$ELSE}Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron, maxCron.Coordination, maxCron.Coordination.FileLock, maxCron.Internal.TimeZone,
  TestChildProcess, TestZoneFakes;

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
    (ParamStr(1) = cSharedChildMode);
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

