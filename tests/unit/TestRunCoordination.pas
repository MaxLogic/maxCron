unit TestRunCoordination;
{$I maxCron.inc}

interface

uses
  DUnitX.TestFramework,
  maxCron.Coordination, TestRunCoordinatorFakes;

type
  [TestFixture]
  TTestRunCoordination = class
  private
    fReports: Integer;
    fFailure: TmaxCronCoordinationFailure;
    fReportedInstant: Int64;
    fErrorText: string;
    fGateLeft, fReportSawLeave: Boolean;
    procedure Report(const aFailure: TmaxCronCoordinationFailure; const aScheduledUtcUs: Int64;
      const aErrorText: string);
    procedure AssertReport(aFailure: TmaxCronCoordinationFailure; aInstant: Int64; const aText: string);
    function NewCoordinator: ITestRunCoordinator;
    function Claim(const aCoordinator: IMaxCronRunCoordinator; aInstant: Int64;
      out aClaim: ICronRunClaim; aPolicy: TmaxCronCrashPolicy = cpRerun): TCronRunClaimOutcome;
  public
    [Test] procedure FirstClaimRuns;
    [Test] procedure ClaimWhileHeldIsBusy;
    [Test] procedure CompletedRunIsDone;
    [Test] procedure OlderInstantIsDone;
    [Test] procedure OrphanSameInstantRerun;
    [Test] procedure RecoveryOnlyClaim;
    [Test] procedure OrphanOlderThanTarget;
    [Test] procedure OrphanNewerThanTarget;
    [Test] procedure OrphanSkipPolicy;
    [Test] procedure CorruptStateReportedAndReset;
    [Test] procedure LockFailureReported;
    [Test] procedure StartWriteFailureSkips;
    [Test] procedure CompletionWriteFailureRaisesAndReleases;
    [Test] procedure DroppedClaimKeepsOrphan;
    [Test] procedure NilCoordinatorFails;
    [Test] procedure ReadFailureReported;
    [Test] procedure GateDeclineWritesNothing;
    [Test] procedure GateLeaveFalseRerunIsBusyStateUnchanged;
    [Test] procedure GateLeaveRunsOnWriteFault;
    [Test] procedure GateSeesOrphanInstant;
    [Test] procedure NilGateUnchanged;
  end;

implementation

uses
  {$IFDEF FPC}SysUtils;{$ELSE}System.SysUtils;{$ENDIF}

const
  cKey = 'nightly';
  cInstant: Int64 = 4005165600000000;
  cEarlier: Int64 = 4005079200000000;
  cLater: Int64 = 4005252000000000;

procedure AssertOutcome(aExpected, aActual: TCronRunClaimOutcome);
begin
  Assert.AreEqual<Integer>(Ord(aExpected), Ord(aActual), 'claim outcome (Run, Busy, Done, Failed)');
end;

procedure AssertState(const aCoordinator: IMaxCronRunCoordinator; aStarted, aCompleted: Int64;
  aRead: TmaxCronRunStateRead = srValid);
var
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lLock := aCoordinator.TryLock(cKey);
  Assert.IsTrue(lLock <> nil, 'claim must have released the lock');
  Assert.AreEqual<Integer>(Ord(aRead), Ord(lLock.ReadState(lState)), 'state read result');
  Assert.AreEqual<Int64>(aStarted, lState.StartedUtcUs, 'started');
  Assert.AreEqual<Int64>(aCompleted, lState.CompletedUtcUs, 'completed');
end;

procedure TTestRunCoordination.Report(const aFailure: TmaxCronCoordinationFailure;
  const aScheduledUtcUs: Int64; const aErrorText: string);
begin
  Inc(fReports);
  fReportSawLeave := fGateLeft;
  fFailure := aFailure;
  fReportedInstant := aScheduledUtcUs;
  fErrorText := aErrorText;
end;

procedure TTestRunCoordination.AssertReport(aFailure: TmaxCronCoordinationFailure;
  aInstant: Int64; const aText: string);
begin
  Assert.AreEqual<Integer>(1, fReports, 'report count');
  Assert.AreEqual<Integer>(Ord(aFailure), Ord(fFailure), 'failure category');
  Assert.AreEqual<Int64>(aInstant, fReportedInstant, 'reported instant');
  Assert.IsTrue((fErrorText <> '') and ((aText = '') or (Pos(aText, fErrorText) > 0)), 'report text: ' + fErrorText);
end;

function TTestRunCoordination.NewCoordinator: ITestRunCoordinator;
begin
  fReports := 0;
  fErrorText := '';
  Result := NewTestRunCoordinator;
end;

function TTestRunCoordination.Claim(const aCoordinator: IMaxCronRunCoordinator;
  aInstant: Int64; out aClaim: ICronRunClaim; aPolicy: TmaxCronCrashPolicy): TCronRunClaimOutcome;
begin
  Result := CronTryClaimRun(aCoordinator, cKey, aInstant, aPolicy, Report, aClaim);
end;

procedure TTestRunCoordination.FirstClaimRuns;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsTrue(lClaim <> nil, 'Run gives caller a claim');
  Assert.AreEqual<Int64>(cInstant, lClaim.ScheduledUtcUs);
  Assert.IsFalse(lClaim.IsRecovery);
  lClaim := nil;
  AssertState(lCoordinator, cInstant, 0);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  lClaim.Complete;
  AssertState(lCoordinator, cInstant, cInstant);
  lCoordinator.SetFault(rfWrite);
  lClaim.Complete;
  Assert.AreEqual<Integer>(0, fReports);
end;

procedure TTestRunCoordination.ClaimWhileHeldIsBusy;
var
  lCoordinator: ITestRunCoordinator;
  lLock: IMaxCronRunLock;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lLock := lCoordinator.TryLock(cKey);
  Assert.IsTrue(lLock <> nil);
  lCoordinator.SetFault(rfRead);
  AssertOutcome(TCronRunClaimOutcome.Busy, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsTrue(lClaim = nil);
  Assert.AreEqual<Integer>(2, lCoordinator.TryLockCalls);
  Assert.AreEqual<Integer>(0, fReports);
end;

procedure TTestRunCoordination.CompletedRunIsDone;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cInstant, cInstant);
  lCoordinator.SetFault(rfWrite);
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsTrue(lClaim = nil);
  AssertState(lCoordinator, cInstant, cInstant);
end;

procedure TTestRunCoordination.OlderInstantIsDone;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cLater, cLater);
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsTrue(lClaim = nil);
  AssertState(lCoordinator, cLater, cLater);
end;

procedure TTestRunCoordination.OrphanSameInstantRerun;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cInstant, cEarlier);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsFalse(lClaim.IsRecovery, 'same instant resumes the requested occurrence');
  Assert.AreEqual<Int64>(cInstant, lClaim.ScheduledUtcUs);
  lClaim.Complete;
  AssertState(lCoordinator, cInstant, cInstant);
end;

procedure TTestRunCoordination.RecoveryOnlyClaim;
var
  lCoordinator: ITestRunCoordinator;
  lHeld, lRecovered: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, 0, lRecovered));
  AssertState(lCoordinator, 0, 0, srMissing);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lHeld));
  AssertOutcome(TCronRunClaimOutcome.Busy, Claim(lCoordinator, 0, lRecovered));
  lCoordinator.ForceRelease(cKey);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, 0, lRecovered));
  Assert.IsTrue(lRecovered.IsRecovery);
  Assert.AreEqual<Int64>(cInstant, lRecovered.ScheduledUtcUs);
  try
    lHeld.Complete;
    Assert.Fail('force-released holder returned success');
  except
    on E: EMaxCronCoordinationError do
      Assert.IsTrue(Pos('force-released', E.Message) > 0, E.Message);
  end;
  AssertOutcome(TCronRunClaimOutcome.Busy, Claim(lCoordinator, 0, lHeld));
  lRecovered.Complete;
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, 0, lRecovered));
end;

procedure TTestRunCoordination.OrphanOlderThanTarget;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cEarlier, 0);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  Assert.AreEqual<Int64>(cEarlier, lClaim.ScheduledUtcUs);
  Assert.IsTrue(lClaim.IsRecovery);
  lClaim.Complete;
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  Assert.AreEqual<Int64>(cInstant, lClaim.ScheduledUtcUs);
  Assert.IsFalse(lClaim.IsRecovery);
  lClaim := nil;
  AssertState(lCoordinator, cInstant, cEarlier);
end;

procedure TTestRunCoordination.OrphanNewerThanTarget;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cLater, 0);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  Assert.AreEqual<Int64>(cLater, lClaim.ScheduledUtcUs);
  Assert.IsTrue(lClaim.IsRecovery);
  lClaim.Complete;
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, cInstant, lClaim));
  AssertState(lCoordinator, cLater, cLater);
end;

procedure TTestRunCoordination.OrphanSkipPolicy;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cInstant, cEarlier);
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, cInstant, lClaim, cpSkip));
  AssertState(lCoordinator, cInstant, cInstant);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cLater, lClaim, cpSkip));
  Assert.IsFalse(lClaim.IsRecovery);
  Assert.AreEqual<Int64>(cLater, lClaim.ScheduledUtcUs);
  lClaim.Complete;
  AssertState(lCoordinator, cLater, cLater);
end;

procedure TTestRunCoordination.CorruptStateReportedAndReset;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cLater, cLater, srCorrupt);
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, 0, lClaim));
  AssertReport(cfStateCorrupt, 0, '');
  AssertState(lCoordinator, 0, 0);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  Assert.AreEqual<Integer>(1, fReports, 'reset state reports corruption only once');
end;

procedure TTestRunCoordination.LockFailureReported;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.SetFault(rfLock);
  AssertOutcome(TCronRunClaimOutcome.Failed, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsTrue(lClaim = nil);
  AssertReport(cfClaimFailed, cInstant, 'EMaxCronCoordinationError: Injected lock failure');
end;

procedure TTestRunCoordination.StartWriteFailureSkips;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cEarlier, cEarlier);
  lCoordinator.SetFault(rfWrite);
  AssertOutcome(TCronRunClaimOutcome.Failed, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsTrue(lClaim = nil);
  AssertReport(cfClaimFailed, cInstant, 'Injected state I/O failure');
  AssertState(lCoordinator, cEarlier, cEarlier);
end;

procedure TTestRunCoordination.CompletionWriteFailureRaisesAndReleases;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  lCoordinator.SetFault(rfWrite);
  try
    lClaim.Complete;
    Assert.Fail('completion returned success on write failure');
  except
    on E: EMaxCronCoordinationError do
      Assert.IsTrue(Pos('Injected state I/O failure', E.Message) > 0, E.Message);
  end;
  AssertState(lCoordinator, cInstant, 0);
  lClaim.Complete;
end;

procedure TTestRunCoordination.DroppedClaimKeepsOrphan;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, cInstant, lClaim));
  lClaim := nil;
  AssertState(lCoordinator, cInstant, 0);
  AssertOutcome(TCronRunClaimOutcome.Run, Claim(lCoordinator, 0, lClaim));
  Assert.AreEqual<Int64>(cInstant, lClaim.ScheduledUtcUs);
end;

procedure TTestRunCoordination.NilCoordinatorFails;
var
  lClaim: ICronRunClaim;
begin
  fReports := 0;
  AssertOutcome(TCronRunClaimOutcome.Failed, Claim(nil, cInstant, lClaim));
  Assert.IsTrue(lClaim = nil);
  AssertReport(cfClaimFailed, cInstant, '');
end;

procedure TTestRunCoordination.ReadFailureReported;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cEarlier, cEarlier);
  lCoordinator.SetFault(rfRead);
  AssertOutcome(TCronRunClaimOutcome.Failed, Claim(lCoordinator, cInstant, lClaim));
  Assert.IsTrue(lClaim = nil);
  AssertReport(cfClaimFailed, cInstant, 'Injected state I/O failure');
  lCoordinator.SetFault(rfNone);
  AssertState(lCoordinator, cEarlier, cEarlier);
end;

type
  TGateFake = class(TInterfacedObject, ICronRecoveryGate)
  private
    fEnter, fLeave: Boolean;
    fPolicy: TmaxCronCrashPolicy;
    fStarted: PInt64;
    fLeft: PBoolean;
  public
    constructor Create(const aEnter, aLeave: Boolean; const aPolicy: TmaxCronCrashPolicy;
      var aStarted: Int64; var aLeft: Boolean);
    function TryEnter(const aStartedUtcUs: Int64; out aCrashPolicy: TmaxCronCrashPolicy): Boolean;
    function Leave: Boolean;
  end;

constructor TGateFake.Create(const aEnter, aLeave: Boolean; const aPolicy: TmaxCronCrashPolicy;
  var aStarted: Int64; var aLeft: Boolean);
begin
  inherited Create;
  fEnter := aEnter;
  fLeave := aLeave;
  fPolicy := aPolicy;
  fStarted := @aStarted;
  fLeft := @aLeft;
end;

function TGateFake.TryEnter(const aStartedUtcUs: Int64; out aCrashPolicy: TmaxCronCrashPolicy): Boolean;
begin
  fStarted^ := aStartedUtcUs;
  aCrashPolicy := fPolicy;
  Result := fEnter;
end;

function TGateFake.Leave: Boolean;
begin
  Assert.IsFalse(fLeft^, 'leave runs once');
  fLeft^ := True;
  Result := fLeave;
end;

procedure TTestRunCoordination.GateDeclineWritesNothing;
var
  lCoordinator: ITestRunCoordinator;
  lGate: ICronRecoveryGate;
  lClaim: ICronRunClaim;
  lStarted: Int64;
begin
  lCoordinator := NewCoordinator;
  fGateLeft := False;
  lCoordinator.Seed(cKey, cEarlier, 0);
  lCoordinator.SetFault(rfWrite);
  lGate := TGateFake.Create(False, True, cpSkip, lStarted, fGateLeft);
  AssertOutcome(TCronRunClaimOutcome.Busy, CronTryClaimRun(lCoordinator, cKey, cInstant, cpRerun,
    Report, lGate, lClaim));
  Assert.AreEqual<Int64>(cEarlier, lStarted);
  Assert.IsFalse(fGateLeft);
  Assert.AreEqual(0, fReports);
  lCoordinator.SetFault(rfNone);
  AssertState(lCoordinator, cEarlier, 0);
end;

procedure TTestRunCoordination.GateLeaveFalseRerunIsBusyStateUnchanged;
var
  lCoordinator: ITestRunCoordinator;
  lGate: ICronRecoveryGate;
  lClaim: ICronRunClaim;
  lStarted: Int64;
begin
  lCoordinator := NewCoordinator;
  fGateLeft := False;
  lCoordinator.Seed(cKey, cEarlier, 0);
  lGate := TGateFake.Create(True, False, cpRerun, lStarted, fGateLeft);
  AssertOutcome(TCronRunClaimOutcome.Busy, CronTryClaimRun(lCoordinator, cKey, cInstant, cpSkip,
    Report, lGate, lClaim));
  Assert.IsTrue(fGateLeft);
  Assert.IsTrue(lClaim = nil);
  Assert.AreEqual(0, fReports);
  AssertState(lCoordinator, cEarlier, 0);
end;

procedure TTestRunCoordination.GateLeaveRunsOnWriteFault;
var
  lCoordinator: ITestRunCoordinator;
  lGate: ICronRecoveryGate;
  lClaim: ICronRunClaim;
  lStarted: Int64;
  lPolicy: TmaxCronCrashPolicy;
begin
  for lPolicy := Low(TMaxCronCrashPolicy) to High(TMaxCronCrashPolicy) do
  begin
    lCoordinator := NewCoordinator;
    fGateLeft := False;
    fReportSawLeave := False;
    lCoordinator.Seed(cKey, cEarlier, 0);
    lCoordinator.SetFault(rfWrite);
    lGate := TGateFake.Create(True, True, lPolicy, lStarted, fGateLeft);
    AssertOutcome(TCronRunClaimOutcome.Failed, CronTryClaimRun(lCoordinator, cKey, cInstant, cpRerun,
      Report, lGate, lClaim));
    AssertReport(cfClaimFailed, cInstant, 'Injected state I/O failure');
    Assert.IsTrue(fGateLeft and fReportSawLeave, 'Leave precedes error reporting');
    Assert.IsTrue(lClaim = nil);
    lCoordinator.SetFault(rfNone);
    AssertState(lCoordinator, cEarlier, 0);
  end;
end;

procedure TTestRunCoordination.GateSeesOrphanInstant;
var
  lCoordinator: ITestRunCoordinator;
  lGate: ICronRecoveryGate;
  lClaim: ICronRunClaim;
  lStarted: Int64;
begin
  lCoordinator := NewCoordinator;
  fGateLeft := False;
  lCoordinator.Seed(cKey, cEarlier, 0);
  lGate := TGateFake.Create(True, True, cpSkip, lStarted, fGateLeft);
  AssertOutcome(TCronRunClaimOutcome.Done, CronTryClaimRun(lCoordinator, cKey, 0, cpRerun,
    Report, lGate, lClaim));
  Assert.AreEqual<Int64>(cEarlier, lStarted);
  Assert.IsTrue(fGateLeft);
  Assert.AreEqual(0, fReports);
  AssertState(lCoordinator, cEarlier, cEarlier);
end;

procedure TTestRunCoordination.NilGateUnchanged;
var
  lCoordinator: ITestRunCoordinator;
  lClaim: ICronRunClaim;
begin
  lCoordinator := NewCoordinator;
  lCoordinator.Seed(cKey, cEarlier, 0);
  AssertOutcome(TCronRunClaimOutcome.Run, CronTryClaimRun(lCoordinator, cKey, 0, cpRerun,
    Report, nil, lClaim));
  Assert.IsTrue(lClaim.IsRecovery);
  Assert.AreEqual<Int64>(cEarlier, lClaim.ScheduledUtcUs);
  lClaim.Complete;
  AssertOutcome(TCronRunClaimOutcome.Done, Claim(lCoordinator, 0, lClaim));
  Assert.AreEqual(0, fReports);
  AssertState(lCoordinator, cEarlier, cEarlier);
end;

end.
