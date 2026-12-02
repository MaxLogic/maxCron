unit TestSharedJobsMultiProcess;
{$I maxCron.inc}

interface

uses
  DUnitX.TestFramework,
  TestChildProcess;

type
  TSharedChildSlot = (scHolder, scSibling, scThird);
  TSharedCase = procedure of object;

  [TestFixture]
  TTestSharedJobsMultiProcess = class
  private
    fRoot, fLocks: string;
    fChildren: TArray<TTestChildProcess>;
    fKilledHolder: Boolean;
    function ChildDirectory(aSlot: TSharedChildSlot): string;
    procedure RunCase(const aCase: TSharedCase);
    procedure StartChild(aSlot: TSharedChildSlot; const aPolicy: string = 'rerun';
      aStartSecond: Integer = -1; const aPlan: string = '0 2 * * *');
    procedure Tick(aSlot: TSharedChildSlot; aSecond: Integer);
    procedure BlockHolder;
    procedure KillHolder;
    procedure AssertState(const aStarted, aCompleted: Int64);
    procedure AssertTrace(aSlot: TSharedChildSlot; const aExpected: array of string);
    procedure AssertStats(aSlot: TSharedChildSlot; aExecutions: Integer; aErrors: Integer = 0);
    procedure CheckThreeProcessesOneRun;
    procedure CheckFastFinishSiblingSkips;
    procedure CheckKilledHolderRerunAtCheck;
    procedure CheckKilledHolderRerunAtStartup;
    procedure CheckKilledHolderSkipPolicy;
    procedure CheckKilledHolderRerunsOnlyOccurrenceAtDue;
    procedure CheckKilledHolderRerunsLastOccurrenceAfterExpiry;
    procedure CheckUnwritableFolderSkipsEverywhere;
    procedure CheckCorruptStateRecovers;
  public
    [Test] procedure ThreeProcessesOneRun;
    [Test] procedure FastFinishSiblingSkips;
    [Test] procedure KilledHolderRerunAtCheck;
    [Test] procedure KilledHolderRerunAtStartup;
    [Test] procedure KilledHolderSkipPolicy;
    [Test] procedure KilledHolderRerunsOnlyOccurrenceAtDue;
    [Test] procedure KilledHolderRerunsLastOccurrenceAfterExpiry;
    [Test] procedure UnwritableFolderSkipsEverywhere;
    [Test] procedure CorruptStateRecovers;
  end;

implementation

uses
  {$IFDEF FPC}
  Classes, SysUtils,
  {$ELSE}
  System.Classes, System.IOUtils, System.SysUtils,
  {$IFDEF LINUX}Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron, maxCron.Coordination, maxCron.Coordination.FileLock, TestChildMain;

const
  cKey = 'nightly';
  cOnlyPlan = '0 2 30 11 * 2026 0 1';
  cLastPlan = '0 2 30 11 * 2026';
  cInstant = Int64(4005165600000000); // 2026-11-30 02:00:00 UTC
  cSecond = cCronUsPerSecond;
  cDay = 86400;
  cNextInstant = cInstant + cDay * Int64(cSecond);
  cMonoBase = 1000000000;
  cDirectories: array[TSharedChildSlot] of string = ('holder', 'sibling', 'third');

function UtcAndMono(aSecond: Integer): string;
var
  lOffset: Int64;
begin
  lOffset := Int64(aSecond) * cSecond;
  Result := IntToStr(cInstant + lOffset) + ' ' + IntToStr(cMonoBase + lOffset);
end;

function RunLine(const aInstant: Int64): string;
begin
  Result := 'run ' + IntToStr(aInstant) + ' 1';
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
            raise Exception.Create('Unexpected directory in shared fixture: ' + lEntry.Name);
          if not DeleteFile(TestChildPath(aPath, lEntry.Name)) then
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

function TTestSharedJobsMultiProcess.ChildDirectory(aSlot: TSharedChildSlot): string;
begin
  Result := TestChildPath(fRoot, cDirectories[aSlot]);
end;

procedure TTestSharedJobsMultiProcess.RunCase(const aCase: TSharedCase);
var
  lId: TGUID;
  lRoot: string;
  lSlot: TSharedChildSlot;
begin
  SetLength(fChildren, Ord(High(TSharedChildSlot)) + 1);
  if CreateGUID(lId) <> 0 then
    raise Exception.Create('Could not allocate a shared fixture name');
  lRoot := TestChildPath({$IFDEF FPC}GetTempDir(False){$ELSE}TPath.GetTempPath{$ENDIF},
    'maxCron-sj-' + GUIDToString(lId));
  if not CreateDir(lRoot) then
    RaiseLastOSError;
  fRoot := lRoot;
  fLocks := TestChildPath(fRoot, 'locks');
  fKilledHolder := False;
  try
    aCase;
    for lSlot := Low(TSharedChildSlot) to High(TSharedChildSlot) do
    begin
      if (fChildren[Ord(lSlot)] = nil) or ((lSlot = scHolder) and fKilledHolder) then
        Continue;
      Assert.AreEqual('exiting', fChildren[Ord(lSlot)].Request('exit'));
      Assert.AreEqual(0, fChildren[Ord(lSlot)].WaitForExit, cDirectories[lSlot]);
    end;
  finally
    try
      try
        FreeAndNil(fChildren[Ord(scThird)]);
      finally
        FreeAndNil(fChildren[Ord(scSibling)]);
      end;
    finally
      FreeAndNil(fChildren[Ord(scHolder)]);
    end;
    // Every process must have exited before removing any working directory.
    for lSlot := Low(TSharedChildSlot) to High(TSharedChildSlot) do
      RemoveFlatFolder(ChildDirectory(lSlot));
    RemoveFlatFolder(fLocks);
    RemoveFlatFolder(fRoot);
    fRoot := '';
  end;
end;

procedure TTestSharedJobsMultiProcess.StartChild(aSlot: TSharedChildSlot;
  const aPolicy: string; aStartSecond: Integer; const aPlan: string);
var
  lDirectory: string;
begin
  lDirectory := ChildDirectory(aSlot);
  if not CreateDir(lDirectory) then
    RaiseLastOSError;
  fChildren[Ord(aSlot)] := TTestChildProcess.Create(lDirectory);
  fChildren[Ord(aSlot)].Start(cSharedChildMode, fLocks);
  Assert.AreEqual('ready', fChildren[Ord(aSlot)].AwaitAck(0));
  // The common launcher has fixed argv on both OSes. Setup uses its command channel.
  Assert.AreEqual('configured', fChildren[Ord(aSlot)].Request(
    'setup ' + cKey + ' "' + aPlan + '" ' + aPolicy + ' ' + UtcAndMono(aStartSecond)));
end;

procedure TTestSharedJobsMultiProcess.Tick(aSlot: TSharedChildSlot; aSecond: Integer);
begin
  Assert.AreEqual('ticked', fChildren[Ord(aSlot)].Request('tick ' + UtcAndMono(aSecond)),
    cDirectories[aSlot]);
end;

procedure TTestSharedJobsMultiProcess.BlockHolder;
var
  lSequence: Integer;
begin
  Assert.AreEqual('armed', fChildren[Ord(scHolder)].Request('arm-block'));
  lSequence := fChildren[Ord(scHolder)].Send('tick ' + UtcAndMono(1));
  Assert.AreEqual('blocked', fChildren[Ord(scHolder)].AwaitAck(lSequence));
end;

procedure TTestSharedJobsMultiProcess.KillHolder;
begin
  AssertTrace(scHolder, [RunLine(cInstant)]);
  fChildren[Ord(scHolder)].Terminate;
  Assert.AreEqual(137, fChildren[Ord(scHolder)].WaitForExit, 'holder must die inside its callback');
  fKilledHolder := True;
end;

procedure TTestSharedJobsMultiProcess.AssertState(const aStarted, aCompleted: Int64);
var
  lCoordinator: IMaxCronRunCoordinator;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lCoordinator := TmaxCronFileRunCoordinator.Create(fLocks);
  lLock := lCoordinator.TryLock(cKey);
  Assert.IsTrue(lLock <> nil, 'state assertion requires an unheld key');
  Assert.AreEqual(Ord(srValid), Ord(lLock.ReadState(lState)), 'state must be valid');
  Assert.AreEqual<Int64>(aStarted, lState.StartedUtcUs, 'started instant');
  Assert.AreEqual<Int64>(aCompleted, lState.CompletedUtcUs, 'completed instant');
end;

procedure TTestSharedJobsMultiProcess.AssertTrace(aSlot: TSharedChildSlot;
  const aExpected: array of string);
var
  lLines, lTrace: TStringList;
  lLine, lDiagnostic: string;
  i: Integer;
begin
  lLines := TStringList.Create;
  try
    lTrace := TStringList.Create;
    try
      lLines.LoadFromFile(TestChildPath(ChildDirectory(aSlot), 'out.log'));
      for lLine in lLines do
      begin
        if (Pos('run ', lLine) = 1) or (Pos('coord-error ', lLine) = 1) then
          lTrace.Add(lLine);
      end;
      lDiagnostic := cDirectories[aSlot] + ' trace:' + sLineBreak + lLines.Text;
      Assert.AreEqual<Integer>(Length(aExpected), lTrace.Count, lDiagnostic);
      for i := 0 to High(aExpected) do
        Assert.AreEqual(aExpected[i], lTrace[i], lDiagnostic);
    finally
      lTrace.Free;
    end;
  finally
    lLines.Free;
  end;
end;

procedure TTestSharedJobsMultiProcess.AssertStats(aSlot: TSharedChildSlot;
  aExecutions, aErrors: Integer);
begin
  Assert.AreEqual('stats executions=' + IntToStr(aExecutions) + ' deadletters=0 errors=' +
    IntToStr(aErrors), fChildren[Ord(aSlot)].Request('stats'), cDirectories[aSlot]);
end;

procedure TTestSharedJobsMultiProcess.ThreeProcessesOneRun;
begin
  RunCase(CheckThreeProcessesOneRun);
end;

procedure TTestSharedJobsMultiProcess.CheckThreeProcessesOneRun;
begin
  StartChild(scHolder);
  StartChild(scSibling);
  StartChild(scThird);
  BlockHolder;
  Tick(scSibling, 4);
  Tick(scThird, 5);
  AssertTrace(scSibling, []);
  AssertTrace(scThird, []);
  Assert.AreEqual('released', fChildren[Ord(scHolder)].Request('release'));
  AssertTrace(scHolder, [RunLine(cInstant)]);
  AssertStats(scHolder, 1);
  AssertStats(scSibling, 0);
  AssertStats(scThird, 0);
  AssertState(cInstant, cInstant);
end;

procedure TTestSharedJobsMultiProcess.FastFinishSiblingSkips;
begin
  RunCase(CheckFastFinishSiblingSkips);
end;

procedure TTestSharedJobsMultiProcess.CheckFastFinishSiblingSkips;
begin
  StartChild(scHolder);
  StartChild(scSibling);
  Tick(scHolder, 1);
  AssertState(cInstant, cInstant);
  Tick(scSibling, 4);
  AssertTrace(scHolder, [RunLine(cInstant)]);
  AssertTrace(scSibling, []);
  AssertStats(scHolder, 1);
  AssertStats(scSibling, 0);
end;

procedure TTestSharedJobsMultiProcess.KilledHolderRerunAtCheck;
begin
  RunCase(CheckKilledHolderRerunAtCheck);
end;

procedure TTestSharedJobsMultiProcess.CheckKilledHolderRerunAtCheck;
begin
  StartChild(scHolder);
  StartChild(scSibling);
  StartChild(scThird);
  BlockHolder;
  Tick(scSibling, 0); // Consume startup recovery while the holder is still alive.
  Tick(scThird, 0);
  AssertTrace(scSibling, []);
  AssertTrace(scThird, []);
  KillHolder;
  Assert.AreEqual('free', fChildren[Ord(scSibling)].Request('await-free'));
  AssertState(cInstant, 0);
  Tick(scSibling, 29);
  AssertTrace(scSibling, []);
  Tick(scSibling, 31);
  AssertTrace(scSibling, [RunLine(cInstant)]);
  Tick(scThird, 32);
  Tick(scSibling, 62);
  AssertTrace(scSibling, [RunLine(cInstant)]);
  AssertTrace(scThird, []);
  AssertStats(scSibling, 0);
  AssertStats(scThird, 0);
  AssertState(cInstant, cInstant);
end;

procedure TTestSharedJobsMultiProcess.KilledHolderRerunAtStartup;
begin
  RunCase(CheckKilledHolderRerunAtStartup);
end;

procedure TTestSharedJobsMultiProcess.CheckKilledHolderRerunAtStartup;
begin
  StartChild(scHolder);
  BlockHolder;
  KillHolder;
  StartChild(scSibling, 'rerun', 1);
  Assert.AreEqual('free', fChildren[Ord(scSibling)].Request('await-free'));
  AssertState(cInstant, 0);
  Tick(scSibling, 2);
  AssertTrace(scSibling, [RunLine(cInstant)]);
  Tick(scSibling, 33);
  AssertTrace(scSibling, [RunLine(cInstant)]);
  AssertStats(scSibling, 0);
  AssertState(cInstant, cInstant);
end;

procedure TTestSharedJobsMultiProcess.KilledHolderRerunsOnlyOccurrenceAtDue;
begin
  RunCase(CheckKilledHolderRerunsOnlyOccurrenceAtDue);
end;

procedure TTestSharedJobsMultiProcess.CheckKilledHolderRerunsOnlyOccurrenceAtDue;
begin
  StartChild(scHolder, 'rerun', -1, cOnlyPlan);
  StartChild(scSibling, 'rerun', -1, cOnlyPlan);
  BlockHolder;
  KillHolder;
  AssertState(cInstant, 0);
  Tick(scSibling, 0);
  AssertTrace(scSibling, [RunLine(cInstant)]);
  AssertStats(scSibling, 1);
  AssertState(cInstant, cInstant);
  Tick(scSibling, 31);
  AssertTrace(scSibling, [RunLine(cInstant)]);
end;

procedure TTestSharedJobsMultiProcess.KilledHolderRerunsLastOccurrenceAfterExpiry;
begin
  RunCase(CheckKilledHolderRerunsLastOccurrenceAfterExpiry);
end;

procedure TTestSharedJobsMultiProcess.CheckKilledHolderRerunsLastOccurrenceAfterExpiry;
begin
  StartChild(scHolder, 'rerun', -1, cLastPlan);
  StartChild(scSibling, 'rerun', -1, cLastPlan);
  StartChild(scThird, 'rerun', -1, cLastPlan);
  BlockHolder;
  Tick(scSibling, 0); // Exhaust both peers while the claim is still held.
  Tick(scThird, 0);
  AssertTrace(scSibling, []);
  AssertTrace(scThird, []);
  KillHolder;
  AssertState(cInstant, 0);
  Tick(scSibling, 29);
  AssertTrace(scSibling, []);
  AssertState(cInstant, 0);
  Tick(scSibling, 31);
  AssertTrace(scSibling, [RunLine(cInstant)]);
  AssertStats(scSibling, 0);
  AssertState(cInstant, cInstant);
  Tick(scThird, 32);
  Tick(scSibling, 62);
  AssertTrace(scThird, []);
  AssertTrace(scSibling, [RunLine(cInstant)]);
end;

procedure TTestSharedJobsMultiProcess.KilledHolderSkipPolicy;
begin
  RunCase(CheckKilledHolderSkipPolicy);
end;

procedure TTestSharedJobsMultiProcess.CheckKilledHolderSkipPolicy;
begin
  StartChild(scHolder, 'skip');
  StartChild(scSibling, 'skip');
  BlockHolder;
  Tick(scSibling, 0);
  KillHolder;
  Assert.AreEqual('free', fChildren[Ord(scSibling)].Request('await-free'));
  AssertState(cInstant, 0);
  Tick(scSibling, 31);
  AssertTrace(scSibling, []);
  AssertStats(scSibling, 0);
  AssertState(cInstant, cInstant);
  Tick(scSibling, cDay + 1);
  AssertTrace(scSibling, [RunLine(cNextInstant)]);
  AssertStats(scSibling, 1);
  AssertState(cNextInstant, cNextInstant);
end;

procedure TTestSharedJobsMultiProcess.UnwritableFolderSkipsEverywhere;
begin
  RunCase(CheckUnwritableFolderSkipsEverywhere);
end;

procedure TTestSharedJobsMultiProcess.CheckUnwritableFolderSkipsEverywhere;
var
  lSlot: TSharedChildSlot;
begin
  // An ordinary file cannot become a writable directory even under elevation.
  TFileStream.Create(fLocks, fmCreate).Free;
  for lSlot := scHolder to scSibling do
  begin
    StartChild(lSlot);
    Tick(lSlot, -1);
    AssertTrace(lSlot, ['coord-error cfClaimFailed 0']);
    AssertStats(lSlot, 0, 1);
    Tick(lSlot, 1);
    AssertTrace(lSlot, ['coord-error cfClaimFailed 0', 'coord-error cfClaimFailed ' + IntToStr(cInstant)]);
    AssertStats(lSlot, 0, 2);
  end;
end;

procedure TTestSharedJobsMultiProcess.CorruptStateRecovers;
begin
  RunCase(CheckCorruptStateRecovers);
end;

procedure TTestSharedJobsMultiProcess.CheckCorruptStateRecovers;
const
  cGarbage: AnsiString = 'invalid shared scheduler state'#10;
var
  lStream: TFileStream;
begin
  if not CreateDir(fLocks) then
    RaiseLastOSError;
  lStream := TFileStream.Create(TestChildPath(fLocks, MaxCronRunKeyFileStem(cKey) + '.state'), fmCreate);
  try
    lStream.WriteBuffer(cGarbage[1], Length(cGarbage));
  finally
    lStream.Free;
  end;
  StartChild(scHolder);
  StartChild(scSibling);
  Tick(scHolder, 1);
  AssertTrace(scHolder, ['coord-error cfStateCorrupt ' + IntToStr(cInstant), RunLine(cInstant)]);
  AssertStats(scHolder, 1, 1);
  AssertState(cInstant, cInstant);
  Tick(scSibling, 4);
  AssertTrace(scSibling, []);
  AssertStats(scSibling, 0);
end;

end.
