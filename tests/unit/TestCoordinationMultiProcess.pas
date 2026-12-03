unit TestCoordinationMultiProcess;
{$I maxCron.inc}

interface

uses
  DUnitX.TestFramework,
  TestChildProcess;

type
  TCoordinationCase = procedure of object;
  TChildTeardownCase = (tcNormalExit, tcBlockedExit, tcMissingSpawnAck, tcHangGuard, tcWrongPid);

  [TestFixture]
  TTestCoordinationMultiProcess = class
  private
    fRoot, fLocks, fSleeperDirectory, fBlockedExit: string;
    fHolder, fSibling, fSleeperExit: TTestChildProcess;
    fSleeper: TTestChildCommands;
    fCheckSleeperReleased: Boolean;
    {$IFDEF MSWINDOWS}
    fSleeperSpawnRequested: Boolean;
    {$ENDIF}
    procedure SetUp;
    procedure TearDown;
    procedure RunCase(const aTest: TCoordinationCase);
    procedure StartPair(const aLockFolder: string; aReapDescendants: Boolean = False);
    procedure StartLockInheritanceCase;
    procedure StartSleeper;
    function SendSleeperSpawn(const aCommand: string): Integer;
    procedure ObserveSleeperExit;
    function SleeperLifeLockHeld: Boolean;
    procedure CheckChildTeardown(aCase: TChildTeardownCase);
    procedure KillClaimHolder;
    procedure CheckLockExcludesOtherProcess;
    procedure CheckKilledHolderReleasesLock;
    procedure CheckLockNotInheritedByChildProcess;
    procedure CheckOverlappingClaimsRunOnce;
    procedure CheckCompletedClaimIsDone;
    procedure CheckKilledClaimRerunsOriginalInstant;
    procedure CheckKilledClaimSkipsToNextInstant;
    procedure CheckUnwritableFolderFailsBothClaims;
    procedure CheckCorruptStateIsReportedAndReset;
  public
    [Test] procedure LockExcludesOtherProcess;
    [Test] procedure KilledHolderReleasesLock;
    [Test] procedure LockNotInheritedByChildProcess;
    [Test] procedure ExitPublicationFailureLeavesNoChild;
    [Test] procedure ChildTeardownPreservesUnrelatedProcess;
    [Test] procedure OverlappingClaimsRunOnce;
    [Test] procedure CompletedClaimIsDone;
    [Test] procedure KilledClaimRerunsOriginalInstant;
    [Test] procedure KilledClaimSkipsToNextInstant;
    [Test] procedure UnwritableFolderFailsBothClaims;
    [Test] procedure CorruptStateIsReportedAndReset;
  end;

implementation

uses
  {$IFDEF FPC}
  Classes, SysUtils,
  {$ELSE}
  System.Classes, System.IOUtils, System.SysUtils,
  {$ENDIF}
  {$IF Defined(LINUX) and not Defined(FPC)}
  Posix.Unistd,
  {$IFEND}
  maxCron.Coordination, maxCron.Coordination.FileLock, TestChildMain;

const
  cKey = 'nightly';
  cInstant = '4005165600000000';
  cNextInstant = '4005252000000000';
  cClaim = 'claim ' + cKey;
  cLock = 'lock ' + cKey;
  cState = 'state ' + cKey;
  cAwaitFree = 'await-free ' + cKey;
  cSpawnedPrivate = 'spawned private pid=';
  cFaultAckGuardMs = 300;

procedure MakeFolder(const aPath: string);
begin
  if not CreateDir(aPath) then
    RaiseLastOSError;
end;

procedure RemoveFlatFolder(const aPath: string);
var
  lEntry: TSearchRec;
  lStatus: Integer;
begin
  if not DirectoryExists(aPath) then
    Exit;
  lStatus := FindFirst(TestChildPath(aPath, '*'), faAnyFile, lEntry);
  if lStatus = 0 then
  begin
    try
      repeat
        if (lEntry.Name <> '.') and (lEntry.Name <> '..') then
        begin
          if (lEntry.Attr and faDirectory) <> 0 then
            raise Exception.Create('Unexpected directory in child fixture: ' + lEntry.Name);
          if not {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(TestChildPath(aPath, lEntry.Name)) then
            RaiseLastOSError;
        end;
        lStatus := FindNext(lEntry);
      until lStatus <> 0;
    finally
      FindClose(lEntry);
    end;
  end;
  RemoveTestChildDirectory(aPath);
end;

procedure AlterCompletedDigit(const aPath: string);
const
  cLine: AnsiString = 'completed=' + cInstant + #10;
var
  lStream: TFileStream;
  lBytes: AnsiString;
  lPosition: Integer;
begin
  lStream := TFileStream.Create(aPath, fmOpenReadWrite or fmShareExclusive);
  try
    SetLength(lBytes, lStream.Size);
    lStream.ReadBuffer(lBytes[1], Length(lBytes));
    lPosition := Pos(cLine, lBytes);
    Assert.IsTrue(lPosition > 0, 'Fixture must contain the original completed instant');
    // Leave the valid decimal form and all line breaks intact. The old checksum must fail.
    Inc(lPosition, Length('completed='));
    lBytes[lPosition] := '3';
    lStream.Position := lPosition - 1;
    lStream.WriteBuffer(lBytes[lPosition], SizeOf(AnsiChar));
  finally
    lStream.Free;
  end;
end;

procedure ExpectAckTimeout(aChild: TTestChildCommands; aSequence: Integer);
begin
  try
    aChild.AwaitAck(aSequence, cFaultAckGuardMs);
  except
    on E: Exception do
    begin
      if Pos(Format('Timed out waiting for child acknowledgment %d:', [aSequence]), E.Message) <> 1 then
        raise;
      Exit;
    end;
  end;
  Assert.Fail('Expected the child acknowledgment hang guard to fire');
end;

procedure TTestCoordinationMultiProcess.SetUp;
var
  lId: TGUID;
  lRoot: string;
begin
  if CreateGUID(lId) <> 0 then
    raise Exception.Create('Could not allocate a child fixture name');
  lRoot := TestChildPath({$IFDEF FPC}GetTempDir(False){$ELSE}TPath.GetTempPath{$ENDIF},
    'maxCron-sj-' + GUIDToString(lId));
  MakeFolder(lRoot);
  fRoot := lRoot;
  fCheckSleeperReleased := False;
  {$IFDEF MSWINDOWS}
  fSleeperSpawnRequested := False;
  {$ENDIF}
  fSleeperDirectory := TestChildPath(fRoot, 'sleeper');
  fLocks := TestChildPath(fRoot, 'locks');
  MakeFolder(TestChildPath(fRoot, 'holder'));
  MakeFolder(TestChildPath(fRoot, 'sibling'));
  fHolder := TTestChildProcess.Create(TestChildPath(fRoot, 'holder'));
  fSibling := TTestChildProcess.Create(TestChildPath(fRoot, 'sibling'));
end;

procedure TTestCoordinationMultiProcess.TearDown;
var
  lBlocked, lBlockedCommand: string;
  lExitWasBlocked, lSleeperSurvived: Boolean;
begin
  if fRoot = '' then
    Exit;
  lExitWasBlocked := False;
  try
    try
      if fSleeper <> nil then
      begin
        try
          fSleeper.Send('exit');
        except
          // The holder's scope drains the sleeper even if the command cannot be published.
        end;
      end;
    finally
      FreeAndNil(fSleeper);
      try
        FreeAndNil(fHolder);
        {$IFDEF MSWINDOWS}
        // Job accounting can reach zero before the sleeper releases its cwd.
        if fSleeperExit <> nil then
          fSleeperExit.WaitForExit
        else if fSleeperSpawnRequested then
          raise Exception.Create('Cannot clean up sleeper directory without observing child exit');
        {$ENDIF}
      finally
        FreeAndNil(fSleeperExit);
      end;
    end;
  finally
    FreeAndNil(fSibling);
  end;
  lBlockedCommand := fBlockedExit;
  if lBlockedCommand <> '' then
  begin
    lExitWasBlocked := FileExists(ChangeFileExt(fBlockedExit, '.tmp'));
    RemoveTestChildDirectory(fBlockedExit);
    fBlockedExit := '';
  end;
  lSleeperSurvived := fCheckSleeperReleased and SleeperLifeLockHeld;
  RemoveFlatFolder(TestChildPath(fRoot, 'holder'));
  RemoveFlatFolder(TestChildPath(fRoot, 'sibling'));
  RemoveFlatFolder(fSleeperDirectory);
  RemoveFlatFolder(fLocks);
  lBlocked := TestChildPath(fRoot, 'folder-is-file');
  if FileExists(lBlocked) and not {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lBlocked) then
    RaiseLastOSError;
  RemoveTestChildDirectory(fRoot);
  fRoot := '';
  Assert.IsTrue(lExitWasBlocked or (lBlockedCommand = ''), 'Fixture did not attempt to publish the blocked exit');
  Assert.IsFalse(lSleeperSurvived, 'Sleeper lifetime lock survived fixture teardown');
end;

procedure TTestCoordinationMultiProcess.RunCase(const aTest: TCoordinationCase);
begin
  try
    SetUp;
    aTest;
  finally
    TearDown;
  end;
end;

procedure TTestCoordinationMultiProcess.StartPair(const aLockFolder: string;
  aReapDescendants: Boolean);
begin
  fHolder.Start(cCoordChildMode, aLockFolder, aReapDescendants);
  fSibling.Start(cCoordChildMode, aLockFolder);
  Assert.AreEqual('ready', fHolder.AwaitAck(0));
  Assert.AreEqual('ready', fSibling.AwaitAck(0));
end;

procedure TTestCoordinationMultiProcess.KillClaimHolder;
begin
  StartPair(fLocks);
  Assert.AreEqual('run ' + cInstant, fHolder.Request(cClaim + ' rerun ' + cInstant));
  fHolder.Terminate;
  Assert.AreEqual(137, fHolder.WaitForExit);
  Assert.AreEqual('free', fSibling.Request(cAwaitFree));
  Assert.AreEqual('state ' + cInstant + ' 0', fSibling.Request(cState));
end;

procedure TTestCoordinationMultiProcess.LockExcludesOtherProcess;
begin
  RunCase(CheckLockExcludesOtherProcess);
end;

procedure TTestCoordinationMultiProcess.CheckLockExcludesOtherProcess;
begin
  StartPair(fLocks);
  Assert.AreEqual('held', fHolder.Request(cLock));
  Assert.AreEqual('busy', fSibling.Request(cLock));
  Assert.AreEqual('dropped', fHolder.Request('drop'));
  Assert.AreEqual('held', fSibling.Request(cLock));
end;

procedure TTestCoordinationMultiProcess.KilledHolderReleasesLock;
begin
  RunCase(CheckKilledHolderReleasesLock);
end;

procedure TTestCoordinationMultiProcess.CheckKilledHolderReleasesLock;
begin
  StartPair(fLocks);
  Assert.AreEqual('held', fHolder.Request(cLock));
  Assert.AreEqual('written', fHolder.Request('write ' + cInstant + ' 0'));
  Assert.AreEqual('busy', fSibling.Request(cLock));
  fHolder.Terminate;
  Assert.AreEqual(137, fHolder.WaitForExit);
  Assert.AreEqual('free', fSibling.Request(cAwaitFree));
  Assert.AreEqual('state ' + cInstant + ' 0', fSibling.Request(cState));
end;

procedure TTestCoordinationMultiProcess.LockNotInheritedByChildProcess;
begin
  RunCase(CheckLockNotInheritedByChildProcess);
end;

procedure TTestCoordinationMultiProcess.StartSleeper;
begin
  StartPair(fLocks, True);
  Assert.AreEqual('held', fHolder.Request(cLock));
  MakeFolder(fSleeperDirectory);
  fSleeper := TTestChildCommands.Create(fSleeperDirectory);
end;

function TTestCoordinationMultiProcess.SendSleeperSpawn(const aCommand: string): Integer;
begin
  Result := fHolder.Send(aCommand);
  {$IFDEF MSWINDOWS}
  fSleeperSpawnRequested := True;
  // This is a separate command, even when the spawn acknowledgment is withheld.
  ObserveSleeperExit;
  {$ENDIF}
end;

procedure TTestCoordinationMultiProcess.ObserveSleeperExit;
var
  lIdentity: UInt64;
  lSleeperPid: Cardinal;
begin
  // The actual sleeper answers in its own unique command directory. Keep an
  // observer for teardown even if the holder then reports the wrong identity.
  Assert.IsTrue(TryStrToUInt(fSleeper.Request('process-id'), lSleeperPid) and (lSleeperPid <> 0),
    'Invalid process ID from sleeper');
  fSleeperExit := fHolder.ObserveDescendant(fSleeperDirectory, lSleeperPid);
  Assert.IsTrue(TryStrToUInt64(fHolder.Request('sleeper-launch-identity'), lIdentity),
    'Invalid sleeper launch identity');
  {$IF SizeOf(Pointer) = 4}
  Assert.IsTrue(lIdentity <= High(NativeUInt), 'Sleeper launch identity overflow');
  {$IFEND}
  fHolder.VerifyDescendantLaunchIdentity(fSleeperExit, NativeUInt(lIdentity));
end;

function TTestCoordinationMultiProcess.SleeperLifeLockHeld: Boolean;
var
  lCoordinator: IMaxCronRunCoordinator;
begin
  lCoordinator := TmaxCronFileRunCoordinator.Create(fSleeperDirectory);
  Result := lCoordinator.TryLock(cSleeperLifeKey) = nil;
end;

procedure TTestCoordinationMultiProcess.StartLockInheritanceCase;
var
  lSpawn: string;
begin
  StartSleeper;
  lSpawn := fHolder.AwaitAck(SendSleeperSpawn('spawn-sleeper'));
  Assert.AreEqual(cSpawnedPrivate, Copy(lSpawn, 1, Length(cSpawnedPrivate)),
    'Sleeper signaled the inheritable event owned by the launcher');
  Assert.AreEqual('alive', fSleeper.Request('ping'));
  Assert.IsTrue(SleeperLifeLockHeld, 'Sleeper must hold its lifetime lock');
  fCheckSleeperReleased := True;
  {$IFNDEF MSWINDOWS}
  ObserveSleeperExit;
  {$ENDIF}
  fHolder.Terminate;
  Assert.AreEqual(137, fHolder.WaitForExit);
  Assert.AreEqual('free', fSibling.Request(cAwaitFree));
  Assert.AreEqual('held', fSibling.Request(cLock));
  // The sleeper answers while the sibling holds the same lock.
  Assert.AreEqual('alive', fSleeper.Request('ping'));
end;

procedure TTestCoordinationMultiProcess.CheckLockNotInheritedByChildProcess;
begin
  StartLockInheritanceCase;
  Assert.AreEqual('exiting', fSleeper.Request('exit'));
  Assert.AreEqual(0, fSleeperExit.WaitForExit, 'Sleeper native exit code');
  FreeAndNil(fSleeper);
end;

procedure TTestCoordinationMultiProcess.ExitPublicationFailureLeavesNoChild;
var
  lBlock: string;
  lHolderPid, lSiblingPid: Cardinal;
begin
  try
    SetUp;
    StartLockInheritanceCase;
    lHolderPid := fHolder.ProcessId;
    lSiblingPid := fSibling.ProcessId;
    // A directory at the final command path prevents the exit command's rename.
    lBlock := fSleeper.NextCommandPath;
    MakeFolder(lBlock);
    fBlockedExit := lBlock;
  finally
    TearDown;
  end;
  Assert.IsFalse(TestChildProcessExists(lHolderPid), 'Holder survived fixture teardown');
  Assert.IsFalse(TestChildProcessExists(lSiblingPid), 'Sibling survived fixture teardown');
end;

procedure TTestCoordinationMultiProcess.CheckChildTeardown(aCase: TChildTeardownCase);
var
  lControl: TTestChildProcess;
  lControlDir, lSpawn, lReportedPid, lBlock: string;
  lHolderPid, lSiblingPid: Cardinal;
  lSpawnSequence: Integer;
begin
  lControl := nil;
  lControlDir := '';
  try
    try
      SetUp;
      // The control belongs to its own scope and outlives fixture teardown.
      lBlock := fRoot + '-unrelated';
      MakeFolder(lBlock);
      lControlDir := lBlock;
      lControl := TTestChildProcess.Create(lControlDir);
      lControl.Start(cSleeperChildMode, lControlDir);
      Assert.AreEqual('ready', lControl.AwaitAck(0));
      Assert.AreEqual('alive', lControl.Request('ping'));
      StartSleeper;
      lHolderPid := fHolder.ProcessId;
      lSiblingPid := fSibling.ProcessId;
      case aCase of
        tcMissingSpawnAck: lSpawnSequence := SendSleeperSpawn('spawn-sleeper-without-ack');
        tcWrongPid:
          begin
            lReportedPid := UIntToStr(lControl.ProcessId);
            lSpawnSequence := SendSleeperSpawn('spawn-sleeper-reporting-pid ' + lReportedPid);
          end;
      else
        lSpawnSequence := SendSleeperSpawn('spawn-sleeper');
      end;
      Assert.AreEqual('ready', fSleeper.AwaitAck(0));
      Assert.AreEqual('alive', fSleeper.Request('ping'));
      Assert.IsTrue(SleeperLifeLockHeld, 'Sleeper must hold its lifetime lock');
      fCheckSleeperReleased := True;
      if aCase = tcMissingSpawnAck then
        ExpectAckTimeout(fHolder, lSpawnSequence)
      else begin
        lSpawn := fHolder.AwaitAck(lSpawnSequence);
        Assert.AreEqual(cSpawnedPrivate, Copy(lSpawn, 1, Length(cSpawnedPrivate)));
        if aCase = tcWrongPid then
          Assert.AreEqual(cSpawnedPrivate + lReportedPid, lSpawn,
            'The forged diagnostic must report the unrelated process PID');
      end;

      case aCase of
        tcNormalExit:
          begin
            {$IFNDEF MSWINDOWS}
            ObserveSleeperExit;
            {$ENDIF}
            Assert.AreEqual('exiting', fSleeper.Request('exit'));
            FreeAndNil(fSleeper);
            Assert.AreEqual('exiting', fHolder.Request('exit'));
            Assert.AreEqual(0, fHolder.WaitForExit);
            Assert.AreEqual(0, fSleeperExit.WaitForExit, 'Sleeper native exit code');
          end;
        tcBlockedExit, tcMissingSpawnAck, tcWrongPid:
          begin
            if aCase <> tcMissingSpawnAck then
            begin
              fHolder.Terminate;
              Assert.AreEqual(137, fHolder.WaitForExit);
              Assert.AreEqual('alive', fSleeper.Request('ping'));
            end;
            lBlock := fSleeper.NextCommandPath;
            MakeFolder(lBlock);
            fBlockedExit := lBlock;
          end;
        tcHangGuard:
          begin
            Assert.AreEqual('holding commands', fHolder.Request('hold-commands'));
            ExpectAckTimeout(fHolder, fHolder.Send('ping'));
          end;
      end;
    finally
      TearDown;
    end;
    Assert.AreEqual('alive', lControl.Request('ping'), 'Fixture teardown terminated the unrelated process');
    Assert.IsFalse(TestChildProcessExists(lHolderPid), 'Holder survived fixture teardown');
    Assert.IsFalse(TestChildProcessExists(lSiblingPid), 'Sibling survived fixture teardown');
  finally
    try
      lControl.Free;
    finally
      if lControlDir <> '' then
        RemoveFlatFolder(lControlDir);
    end;
  end;
end;

procedure TTestCoordinationMultiProcess.ChildTeardownPreservesUnrelatedProcess;
var
  lCase: TChildTeardownCase;
begin
  for lCase := Low(TChildTeardownCase) to High(TChildTeardownCase) do
  begin
    try
      CheckChildTeardown(lCase);
    except
      on E: Exception do
        raise Exception.CreateFmt('Teardown case %d failed: %s', [Ord(lCase), E.Message]);
    end;
  end;
end;

procedure TTestCoordinationMultiProcess.OverlappingClaimsRunOnce;
begin
  RunCase(CheckOverlappingClaimsRunOnce);
end;

procedure TTestCoordinationMultiProcess.CheckOverlappingClaimsRunOnce;
begin
  StartPair(fLocks);
  Assert.AreEqual('run ' + cInstant, fHolder.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('busy', fSibling.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('completed', fHolder.Request('complete'));
end;

procedure TTestCoordinationMultiProcess.CompletedClaimIsDone;
begin
  RunCase(CheckCompletedClaimIsDone);
end;

procedure TTestCoordinationMultiProcess.CheckCompletedClaimIsDone;
begin
  StartPair(fLocks);
  Assert.AreEqual('run ' + cInstant, fHolder.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('completed', fHolder.Request('complete'));
  Assert.AreEqual('done', fSibling.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('state ' + cInstant + ' ' + cInstant, fSibling.Request(cState));
end;

procedure TTestCoordinationMultiProcess.KilledClaimRerunsOriginalInstant;
begin
  RunCase(CheckKilledClaimRerunsOriginalInstant);
end;

procedure TTestCoordinationMultiProcess.CheckKilledClaimRerunsOriginalInstant;
begin
  KillClaimHolder;
  Assert.AreEqual('run ' + cInstant, fSibling.Request(cClaim + ' rerun ' + cNextInstant));
  Assert.AreEqual('completed', fSibling.Request('complete'));
  Assert.AreEqual('done', fSibling.Request(cClaim + ' rerun ' + cInstant));
end;

procedure TTestCoordinationMultiProcess.KilledClaimSkipsToNextInstant;
begin
  RunCase(CheckKilledClaimSkipsToNextInstant);
end;

procedure TTestCoordinationMultiProcess.CheckKilledClaimSkipsToNextInstant;
begin
  KillClaimHolder;
  Assert.AreEqual('done', fSibling.Request(cClaim + ' skip ' + cInstant));
  Assert.AreEqual('state ' + cInstant + ' ' + cInstant, fSibling.Request(cState));
  Assert.AreEqual('run ' + cNextInstant, fSibling.Request(cClaim + ' skip ' + cNextInstant));
  Assert.AreEqual('completed', fSibling.Request('complete'));
end;

procedure TTestCoordinationMultiProcess.UnwritableFolderFailsBothClaims;
begin
  RunCase(CheckUnwritableFolderFailsBothClaims);
end;

procedure TTestCoordinationMultiProcess.CheckUnwritableFolderFailsBothClaims;
var
  lBlocked: string;
begin
  lBlocked := TestChildPath(fRoot, 'folder-is-file');
  // An ordinary file is unusable as a directory even for an elevated runner.
  TFileStream.Create(lBlocked, fmCreate).Free;
  StartPair(lBlocked);
  Assert.AreEqual('failed cfClaimFailed ' + cInstant, fHolder.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('failed cfClaimFailed ' + cInstant, fSibling.Request(cClaim + ' rerun ' + cInstant));
end;

procedure TTestCoordinationMultiProcess.CorruptStateIsReportedAndReset;
begin
  RunCase(CheckCorruptStateIsReportedAndReset);
end;

procedure TTestCoordinationMultiProcess.CheckCorruptStateIsReportedAndReset;
begin
  StartPair(fLocks);
  Assert.AreEqual('run ' + cInstant, fHolder.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('completed', fHolder.Request('complete'));
  AlterCompletedDigit(TestChildPath(fLocks, MaxCronRunKeyFileStem(cKey) + '.state'));
  Assert.AreEqual('run ' + cInstant + ' cfStateCorrupt ' + cInstant,
    fSibling.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('completed', fSibling.Request('complete'));
  Assert.AreEqual('done', fHolder.Request(cClaim + ' rerun ' + cInstant));
  Assert.AreEqual('state ' + cInstant + ' ' + cInstant, fHolder.Request(cState));
end;

end.

