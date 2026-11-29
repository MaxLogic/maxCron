unit TestChildMain;
{$I maxCron.inc}

interface

const
  cCoordChildMode = '--maxcron-coord-child';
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
  {$ENDIF}
  maxCron.Coordination, maxCron.Coordination.FileLock, TestChildProcess;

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
    procedure AwaitFree(const aKey: string);
    function Claim(const aKey, aPolicy: string; aInstant: Int64): string;
    function Execute(const aCommand: string): string;
    function SpawnSleeper(const aReportedPid: string): string;
  public
    constructor Create(const aDirectory, aLockFolder: string);
    destructor Destroy; override;
    function Run(aLifetimeMs: Integer; aSleeper: Boolean): Integer;
  end;

const
  cAwaitFreeTimeoutMs = 20000;

function IsTestChildMode: Boolean;
begin
  Result := (ParamStr(1) = cCoordChildMode) or (ParamStr(1) = cSleeperChildMode);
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

procedure TCoordChild.AwaitFree(const aKey: string);
var
  lDeadline: UInt64;
  lLock: IMaxCronRunLock;
begin
  lDeadline := TestChildClockMs + cAwaitFreeTimeoutMs;
  repeat
    lLock := fCoordinator.TryLock(aKey);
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
      AwaitFree(lWords[1]);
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
      if lCommand <> 'ping' then
        raise Exception.Create('Unexpected sleeper command: ' + lCommand);
      lReply := 'alive';
    end else begin
      lReply := Execute(lCommand);
    end;
    if lCommand <> 'spawn-sleeper-without-ack' then
      PublishChildAck(fDirectory, lSequence, lReply);
    Inc(lSequence);
  end;
  raise Exception.Create('Child lifetime expired');
end;

function RunTestChild: Integer;
var
  {$IFDEF MSWINDOWS}
  lSentinel: UInt64;
  {$ENDIF}
  lChild: TCoordChild;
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

