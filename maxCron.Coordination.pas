unit maxCron.Coordination;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  SysUtils
  {$ELSE}
  System.SysUtils
  {$ENDIF};

type
  /// What a process does when it finds a shared run that started but never
  /// completed (the process running it died while holding the run lock).
  TmaxCronCrashPolicy = (
    cpRerun, // default: run that occurrence once more
    cpSkip   // record it as finished; the next occurrence runs normally
    );

  TmaxCronCoordinationFailure = (
    cfClaimFailed,          // coordinator or state failed; this process skipped the run
    cfStateCorrupt,         // the key's state was unreadable; it was reset and the claim continued
    cfCompletionNotRecorded // the run finished, its completion was not written; it may run again
    );

  EMaxCronCoordinationError = class(Exception);

  /// Per-key state. UTC microseconds since 1899-12-30 (TCronInstantUs scale); 0 = none.
  /// Invariant kept by every writer: CompletedUtcUs <= StartedUtcUs.
  TmaxCronRunState = record
    StartedUtcUs: Int64;
    CompletedUtcUs: Int64;
  end;

  TmaxCronRunStateRead = (srMissing, srValid, srCorrupt);

  /// Exclusive run lock for one key. The lock is released when the last
  /// reference is released, and by the OS when the process dies.
  IMaxCronRunLock = interface
    ['{D52F6C98-B65C-4E57-BB10-A9C765BA3C74}']
    /// srMissing: no state yet. srCorrupt: content exists but is invalid. Raises on I/O failure.
    function ReadState(out aState: TmaxCronRunState): TmaxCronRunStateRead;
    /// Replaces the state all-or-nothing. Raises on failure; the previous state then remains.
    procedure WriteState(const aState: TmaxCronRunState);
  end;

  IMaxCronRunCoordinator = interface
    ['{35D9FB5B-428E-46D0-980F-531EEAC5F768}']
    /// Takes the exclusive lock for aKey without waiting. Returns nil when any
    /// holder (this or another process, any thread) has it. Raises on any other
    /// failure. Must be thread-safe.
    function TryLock(const aKey: string): IMaxCronRunLock;
  end;

  // Internal claim protocol used by the scheduler.
  {$SCOPEDENUMS ON}
  TCronRunClaimOutcome = (Run, Busy, Done, Failed);
  {$SCOPEDENUMS OFF}

  /// Method pointer, not a reference: avoids FPC anonymous-function issues.
  TCronCoordinationReport = procedure(const aFailure: TmaxCronCoordinationFailure;
    const aScheduledUtcUs: Int64; const aErrorText: string) of object;

  ICronRunClaim = interface
    ['{EFD7D1EC-64A0-4FD9-A6E6-C8D1EA7CDDBC}']
    function GetScheduledUtcUs: Int64;
    function GetIsRecovery: Boolean;
    /// Writes Started = Completed = ScheduledUtcUs, then releases the lock (also
    /// on failure). Raises when the write fails. A second call does nothing.
    procedure Complete;
    property ScheduledUtcUs: Int64 read GetScheduledUtcUs;
    property IsRecovery: Boolean read GetIsRecovery;
  end;

  /// Internal gate for resolving an unfinished run while the key lock is held.
  ICronRecoveryGate = interface
    ['{BA641C9E-3FCD-4337-8A13-2B1999F32A3C}']
    /// False leaves the state untouched and returns Busy.
    function TryEnter(const aStartedUtcUs: Int64; out aCrashPolicy: TmaxCronCrashPolicy): Boolean;
    /// Called once after admission, including on a failed write.
    /// False means an invalidation began before the rerun could start.
    function Leave: Boolean;
  end;

/// aScheduledUtcUs > 0: claim that occurrence. 0: recovery only (orphans).
/// Run: aClaim holds the lock; run aClaim.ScheduledUtcUs. Dropping aClaim
/// without Complete releases the lock and leaves the state unchanged.
function CronTryClaimRun(const aCoordinator: IMaxCronRunCoordinator; const aKey: string;
  const aScheduledUtcUs: Int64; const aCrashPolicy: TmaxCronCrashPolicy;
  const aReport: TCronCoordinationReport; out aClaim: ICronRunClaim): TCronRunClaimOutcome; overload;

function CronTryClaimRun(const aCoordinator: IMaxCronRunCoordinator; const aKey: string;
  const aScheduledUtcUs: Int64; const aCrashPolicy: TmaxCronCrashPolicy;
  const aReport: TCronCoordinationReport; const aGate: ICronRecoveryGate;
  out aClaim: ICronRunClaim): TCronRunClaimOutcome; overload;

implementation

type
  TCronRunClaim = class(TInterfacedObject, ICronRunClaim)
  private
    fLock: IMaxCronRunLock;
    fScheduledUtcUs: Int64;
    fIsRecovery: Boolean;
    fCompleted: Boolean;
    function GetScheduledUtcUs: Int64;
    function GetIsRecovery: Boolean;
  public
    constructor Create(const aLock: IMaxCronRunLock; const aScheduledUtcUs: Int64; aIsRecovery: Boolean);
    procedure Complete;
  end;

const
  cNoRunCoordinator = 'No run coordinator configured';
  cCorruptRunState = 'Shared run state is corrupt';

constructor TCronRunClaim.Create(const aLock: IMaxCronRunLock; const aScheduledUtcUs: Int64;
  aIsRecovery: Boolean);
begin
  inherited Create;
  fLock := aLock;
  fScheduledUtcUs := aScheduledUtcUs;
  fIsRecovery := aIsRecovery;
end;

function TCronRunClaim.GetScheduledUtcUs: Int64;
begin
  Result := fScheduledUtcUs;
end;

function TCronRunClaim.GetIsRecovery: Boolean;
begin
  Result := fIsRecovery;
end;

procedure TCronRunClaim.Complete;
var
  lState: TmaxCronRunState;
begin
  if fCompleted then
    Exit;
  fCompleted := True;
  lState.StartedUtcUs := fScheduledUtcUs;
  lState.CompletedUtcUs := fScheduledUtcUs;
  try
    fLock.WriteState(lState);
  finally
    fLock := nil;
  end;
end;

function CronTryClaimRun(const aCoordinator: IMaxCronRunCoordinator; const aKey: string;
  const aScheduledUtcUs: Int64; const aCrashPolicy: TmaxCronCrashPolicy;
  const aReport: TCronCoordinationReport; out aClaim: ICronRunClaim): TCronRunClaimOutcome;
begin
  Result := CronTryClaimRun(aCoordinator, aKey, aScheduledUtcUs, aCrashPolicy, aReport, nil, aClaim);
end;

function CronTryClaimRun(const aCoordinator: IMaxCronRunCoordinator; const aKey: string;
  const aScheduledUtcUs: Int64; const aCrashPolicy: TmaxCronCrashPolicy;
  const aReport: TCronCoordinationReport; const aGate: ICronRecoveryGate;
  out aClaim: ICronRunClaim): TCronRunClaimOutcome;
var
  lLock: IMaxCronRunLock;
  lRead: TmaxCronRunStateRead;
  lPolicy: TmaxCronCrashPolicy;
  lCurrent: Boolean;
  lState: TmaxCronRunState;
begin
  aClaim := nil;
  if aCoordinator = nil then
  begin
    if Assigned(aReport) then
      aReport(cfClaimFailed, aScheduledUtcUs, cNoRunCoordinator);
    Exit(TCronRunClaimOutcome.Failed);
  end;

  try
    lLock := aCoordinator.TryLock(aKey);
    if lLock = nil then
      Exit(TCronRunClaimOutcome.Busy);

    lRead := lLock.ReadState(lState);
    if lRead <> srValid then
    begin
      lState := Default(TmaxCronRunState);
      if lRead = srCorrupt then
      begin
        if Assigned(aReport) then
          aReport(cfStateCorrupt, aScheduledUtcUs, cCorruptRunState);
        lLock.WriteState(lState);
      end;
    end;

    if lState.StartedUtcUs > lState.CompletedUtcUs then
    begin
      lPolicy := aCrashPolicy;
      if (aGate <> nil) and not aGate.TryEnter(lState.StartedUtcUs, lPolicy) then
        Exit(TCronRunClaimOutcome.Busy);
      try
        if lPolicy = cpSkip then lState.CompletedUtcUs := lState.StartedUtcUs;
        lLock.WriteState(lState);
      finally
        lCurrent := True;
        if aGate <> nil then lCurrent := aGate.Leave;
      end;
      if lPolicy = cpRerun then
      begin
        if not lCurrent then Exit(TCronRunClaimOutcome.Busy);
        aClaim := TCronRunClaim.Create(lLock, lState.StartedUtcUs, lState.StartedUtcUs <> aScheduledUtcUs);
        Exit(TCronRunClaimOutcome.Run);
      end;
    end;

    if (aScheduledUtcUs = 0) or (aScheduledUtcUs <= lState.CompletedUtcUs) then
      Exit(TCronRunClaimOutcome.Done);

    lState.StartedUtcUs := aScheduledUtcUs;
    lLock.WriteState(lState);
    aClaim := TCronRunClaim.Create(lLock, aScheduledUtcUs, False);
    Result := TCronRunClaimOutcome.Run;
  except
    on E: Exception do
    begin
      aClaim := nil;
      if Assigned(aReport) then
        aReport(cfClaimFailed, aScheduledUtcUs, string(E.ClassName) + ': ' + string(E.Message));
      Result := TCronRunClaimOutcome.Failed;
    end;
  end;
end;

end.
