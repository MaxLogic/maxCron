unit TestFileRunCoordinator;
{$I maxCron.inc}

interface

uses
  DUnitX.TestFramework,
  maxCron.Coordination;

type
  [TestFixture]
  TTestFileRunCoordinator = class
  private
    fReports: Integer;
    fFailure: TmaxCronCoordinationFailure;
    fReportedInstant: Int64;
    fErrorText: string;
    procedure Report(const aFailure: TmaxCronCoordinationFailure;
      const aScheduledUtcUs: Int64; const aErrorText: string);
  public
    [Test] procedure KeyStemVectors;
    [Test] procedure TwoHandlesExclude;
    [Test] procedure DifferentKeysIndependent;
    [Test] procedure StateRoundTripGolden;
    [Test] procedure CorruptStateVariants;
    [Test] procedure TruncatedStateReportsCorruption;
    {$IFDEF MSWINDOWS}
    [Test] procedure MappedStateCanBeCorrupted;
    [Test] procedure MappedStateAndStaleTempCanBeReplaced;
    {$ENDIF}
    [Test] procedure OrphanWriteFailurePreventsClaim;
    [Test] procedure CreatesMissingFolder;
    [Test] procedure FolderPathIsAFile;
    [Test] procedure StateTargetIsDirectory;
    [Test] procedure PidWrittenWhileHeld;
    [Test] procedure RelativeFolderRejected;
    [Test] procedure StaleTempIgnored;
    [Test] procedure InvalidStatePreservesPrevious;
    [Test] procedure StateReadIoFailure;
    [Test] procedure EncodedKeyRoundTrip;
    [Test] procedure OversizedStateWriteFails;
  end;

implementation

uses
  {$IFDEF FPC}Classes, SysUtils,{$ELSE}System.Classes, System.IOUtils, System.SysUtils,{$ENDIF}
  {$IFDEF MSWINDOWS}
    {$IFDEF FPC}Windows,{$ELSE}Winapi.Windows,{$ENDIF}
  {$ELSEIF Defined(FPC)}
    BaseUnix,
  {$ELSE}
    Posix.Fcntl, Posix.Unistd,
  {$IFEND}
  maxCron.Coordination.FileLock;

const
  cKey = 'nightly';
  cStem = 'nightly-072d80d2386380b4';
  cOtherStem = 'nightly-76dabbfaa2877dd4';
  cEncodedKey = 'Za'#$017C#$00F3#$0142#$0107' raport%'#0#$D83D#$DE00;
  cEncodedStem = 'za_____raport____-d33239d350f4f4c7';
  cLargeStem = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-8081e3429499cd55';
  cInstant: Int64 = 4005165600000000;
  cHeader = 'maxCron-run-state 1'#10;
  cGolden: AnsiString = cHeader + 'key=nightly'#10 +
    'started=4005165600000000'#10'completed=4005165600000000'#10'check=F513BA83F471FAAD'#10;

function ChildPath(const aParent, aName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(aParent) + aName;
end;

function NewFolder: string;
var
  lId: TGUID;
begin
  if CreateGUID(lId) <> 0 then
    raise Exception.Create('Could not allocate a coordination test folder name');
  Result := ChildPath({$IFDEF FPC}string(GetTempDir(False)){$ELSE}TPath.GetTempPath{$ENDIF},
    'maxcron-coord-' + string(GUIDToString(lId)));
  if not CreateDir(Result) then
    RaiseLastOSError;
end;

procedure RemoveKnownFiles(const aFolder: string);
const
  cNames: array[0..11] of string = (
    cStem + '.lock', cStem + '.state', cStem + '.state.tmp',
    cOtherStem + '.lock', cEncodedStem + '.lock', cEncodedStem + '.state', cEncodedStem + '.state.tmp',
    cLargeStem + '.lock', cLargeStem + '.state', cLargeStem + '.state.tmp', 'folder-is-file', 'sentinel');
var
  lName, lPath: string;
begin
  for lName in cNames do
  begin
    lPath := ChildPath(aFolder, lName);
    if FileExists(lPath) and not {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lPath) then
      RaiseLastOSError;
  end;
end;

procedure RemoveFolder(const aFolder: string);
begin
  RemoveKnownFiles(aFolder);
  if not RemoveDir(aFolder) then
    RaiseLastOSError;
end;

procedure WriteBytes(const aPath: string; const aBytes: AnsiString);
var
  lHandle: THandle;
  {$IFDEF MSWINDOWS}
  lTempPath: string;
  {$ENDIF}

  procedure WriteAndClose(aHandle: THandle);
  var
    lFile: THandleStream;
  begin
    lFile := nil;
    try
      lFile := THandleStream.Create(aHandle);
      if Length(aBytes) > 0 then
        lFile.WriteBuffer(aBytes[1], Length(aBytes));
    finally
      lFile.Free;
      {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.FileClose(aHandle);
    end;
  end;

begin
  lHandle := {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.FileCreate(aPath);
  if lHandle <> THandle(-1) then
  begin
    WriteAndClose(lHandle);
    Exit;
  end;
  {$IFDEF MSWINDOWS}
  if GetLastError = ERROR_USER_MAPPED_FILE then
  begin
    // A scanner can map an earlier variant. Publish the exact new bytes under the same name.
    lTempPath := aPath + '.fixture';
    lHandle := CreateFileW(PWideChar(lTempPath), GENERIC_WRITE, 0, nil, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0);
    if lHandle = INVALID_HANDLE_VALUE then
      RaiseLastOSError;
    try
      WriteAndClose(lHandle);
      if not MoveFileExW(PWideChar(lTempPath), PWideChar(aPath), MOVEFILE_REPLACE_EXISTING) then
        RaiseLastOSError;
    except
      // Preserve the write or rename exception if removing the fixture temp fails.
      DeleteFileW(PWideChar(lTempPath));
      raise;
    end;
    Exit;
  end;
  {$ENDIF}
  RaiseLastOSError;
end;

{$IFDEF MSWINDOWS}
function MapReadOnly(const aPath: string): Pointer;
var
  lFile, lMapping: THandle;
begin
  lFile := CreateFileW(PWideChar(aPath), GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
  if lFile = INVALID_HANDLE_VALUE then
    RaiseLastOSError;
  try
    lMapping := CreateFileMappingW(lFile, nil, PAGE_READONLY, 0, 0, nil);
    if lMapping = 0 then
      RaiseLastOSError;
    try
      Result := MapViewOfFile(lMapping, FILE_MAP_READ, 0, 0, 0);
      if Result = nil then
        RaiseLastOSError;
    finally
      CloseHandle(lMapping);
    end;
  finally
    CloseHandle(lFile);
  end;
end;
{$ENDIF}

function ReadBytes(const aPath: string): AnsiString;
var
  lHandle: THandle;
  lFile: THandleStream;
begin
  {$IFDEF MSWINDOWS}
  lHandle := FileOpen(aPath, fmOpenRead or fmShareDenyNone);
  {$ELSE}
  // The FPC Linux sharing flags take a flock even for fmShareDenyNone.
  // Use a plain read-only open to observe the diagnostic bytes while held.
  lHandle := THandle({$IFDEF FPC}fpOpen{$ELSE}__open{$ENDIF}(PAnsiChar(UTF8Encode(aPath)), O_RDONLY, 0));
  {$ENDIF}
  if lHandle = THandle(-1) then
    RaiseLastOSError;
  lFile := nil;
  try
    lFile := THandleStream.Create(lHandle);
    SetLength(Result, Integer(lFile.Size));
    if Length(Result) > 0 then
      lFile.ReadBuffer(Result[1], Length(Result));
  finally
    lFile.Free;
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.FileClose(lHandle);
  end;
end;

function TakeLock(const aFolder: string; const aKey: string = cKey): IMaxCronRunLock;
var
  lCoordinator: IMaxCronRunCoordinator;
begin
  lCoordinator := TmaxCronFileRunCoordinator.Create(aFolder);
  Result := lCoordinator.TryLock(aKey);
  Assert.IsTrue(Result <> nil, 'free key must be acquired');
end;

procedure WriteCompleted(const aLock: IMaxCronRunLock; aInstant: Int64);
var
  lState: TmaxCronRunState;
begin
  lState.StartedUtcUs := aInstant;
  lState.CompletedUtcUs := aInstant;
  aLock.WriteState(lState);
end;

procedure AssertRead(aExpected: TmaxCronRunStateRead; aActual: TmaxCronRunStateRead;
  const aMessage: string = '');
begin
  Assert.AreEqual<Integer>(Ord(aExpected), Ord(aActual), aMessage);
end;

procedure TTestFileRunCoordinator.Report(const aFailure: TmaxCronCoordinationFailure;
  const aScheduledUtcUs: Int64; const aErrorText: string);
begin
  Inc(fReports);
  fFailure := aFailure;
  fReportedInstant := aScheduledUtcUs;
  fErrorText := aErrorText;
end;

procedure TTestFileRunCoordinator.KeyStemVectors;
begin
  Assert.AreEqual('-cbf29ce484222325', MaxCronRunKeyFileStem(''));
  Assert.AreEqual('a-089be207b544f1e4', MaxCronRunKeyFileStem('a'));
  Assert.AreEqual('nightly-76dabbfaa2877dd4', MaxCronRunKeyFileStem('Nightly'));
  Assert.AreEqual('nightly-072d80d2386380b4', MaxCronRunKeyFileStem('nightly'));
  Assert.AreEqual('nightly-report-e9fa0312feec1b0f', MaxCronRunKeyFileStem('nightly-report'));
  Assert.AreEqual('con-bc6283ec0a140da7', MaxCronRunKeyFileStem('CON'));
  Assert.AreEqual('za_____raport-592aa1ed83585c39',
    MaxCronRunKeyFileStem('Za'#$017C#$00F3#$0142#$0107' raport'));
  Assert.AreEqual('012345678901234567890123456789012345678_-d54506373693f5df',
    MaxCronRunKeyFileStem('012345678901234567890123456789012345678'#$D83D#$DE00'x'));
end;

procedure TTestFileRunCoordinator.TwoHandlesExclude;
var
  lFolder: string;
  lSibling: IMaxCronRunCoordinator;
  lHeld, lAlias, lSecond: IMaxCronRunLock;
begin
  lFolder := NewFolder;
  try
    lHeld := TakeLock(lFolder);
    lAlias := lHeld;
    lSibling := TmaxCronFileRunCoordinator.Create(lFolder);
    lSecond := lSibling.TryLock(cKey);
    Assert.IsTrue(lSecond = nil, 'a separately opened handle must contend');
    lHeld := nil;
    lSecond := lSibling.TryLock(cKey);
    Assert.IsTrue(lSecond = nil, 'another reference still retains the handle');
    lAlias := nil;
    lSecond := lSibling.TryLock(cKey);
    Assert.IsTrue(lSecond <> nil, 'the last release must free the lock');
  finally
    lSecond := nil;
    lAlias := nil;
    lHeld := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.DifferentKeysIndependent;
var
  lFolder: string;
  lFirst, lSecond: IMaxCronRunLock;
begin
  lFolder := NewFolder;
  try
    lFirst := TakeLock(lFolder);
    lSecond := TakeLock(lFolder, 'Nightly');
    Assert.IsTrue(lFirst <> nil);
    Assert.IsTrue(lSecond <> nil);
  finally
    lSecond := nil;
    lFirst := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.StateRoundTripGolden;
var
  lFolder, lPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.state');
    AssertRead(srMissing, lLock.ReadState(lState));
    WriteCompleted(lLock, cInstant);
    Assert.IsTrue(ReadBytes(lPath) = cGolden, 'golden bytes, including LF and no BOM');
    lLock := nil;
    lLock := TakeLock(lFolder);
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(cInstant, lState.StartedUtcUs);
    Assert.AreEqual<Int64>(cInstant, lState.CompletedUtcUs);
    WriteCompleted(lLock, High(Int64));
    AssertRead(srValid, lLock.ReadState(lState), 'Int64 upper boundary');
    Assert.AreEqual<Int64>(High(Int64), lState.CompletedUtcUs);
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.CorruptStateVariants;
const
  cThreeLines = cHeader + 'key=nightly'#10'started=20'#10;
  cFourLines = cThreeLines + 'completed=10'#10;
  cValid: AnsiString = cFourLines + 'check=877F9102B2460546'#10;
  // Malformed bodies carry their own checksum so that the grammar is tested independently.
  cInvalid: array[0..20] of AnsiString = (
    '',
    'garbage',
    'maxCron-run-state 2'#10'key=nightly'#10'started=20'#10'completed=10'#10'check=537BCBA130AC5329'#10,
    cHeader + 'started=20'#10'completed=10'#10'check=6F1D26D166ED3CBD'#10,
    cHeader + 'key=nightly'#10'completed=10'#10'check=1B25E8F036F6E674'#10,
    cThreeLines + 'check=A3E922D8AEB707A1'#10,
    cFourLines + 'key=nightly'#10'check=4DA8C6B8ED08EC7D'#10,
    cFourLines + 'started=20'#10'check=901699E3F252AD72'#10,
    cFourLines + 'completed=10'#10'check=3FBE45D2258159D3'#10,
    cThreeLines + 'completed=010'#10'check=DAFCF89B66CFDE00'#10,
    cThreeLines + 'completed=+10'#10'check=A2D359DC4F8489EF'#10,
    cThreeLines + 'completed=-1'#10'check=DA45670250291777'#10,
    cThreeLines + 'completed='#10'check=FE986541C1CFCD39'#10,
    cThreeLines + 'completed= 10'#10'check=1C269817DB88C470'#10,
    cHeader + 'key=nightly'#10'started=9223372036854775808'#10'completed=10'#10'check=EDD463EF361679FF'#10,
    cThreeLines + 'completed=21'#10'check=A09F2C02C0426F0E'#10,
    cHeader + 'key=Nightly'#10'started=20'#10'completed=10'#10'check=E2CC1F944CBD1EE6'#10,
    cFourLines + 'garbage'#10'check=6E437AE65D8DBE5D'#10,
    cFourLines + 'future=yes'#10'check=9AA35D1454299D73'#10,
    'maxCron-run-state 1'#13#10'key=nightly'#13#10'started=20'#13#10'completed=10'#13#10'check=8196E43C897718B8'#10,
    cHeader + 'key=nightly'#10'completed=10'#10'started=20'#10'check=A849A91A0ADE135C'#10);
var
  lFolder, lPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
  i: Integer;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.state');
    WriteBytes(lPath, cValid);
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(20, lState.StartedUtcUs);
    Assert.AreEqual<Int64>(10, lState.CompletedUtcUs);
    for i := Low(cInvalid) to High(cInvalid) do
    begin
      WriteBytes(lPath, cInvalid[i]);
      AssertRead(srCorrupt, lLock.ReadState(lState), 'invalid state case ' + IntToStr(i));
    end;
    WriteBytes(lPath, cGolden + 'future=' + AnsiString(StringOfChar('a', 4096)) + #10);
    AssertRead(srCorrupt, lLock.ReadState(lState), 'oversized');
    WriteBytes(lPath, 'maxCron-run-state 1'#13#10'key=nightly'#13#10'future=yes'#13#10 +
      'completed=10'#13#10'started=20'#13#10);
    AssertRead(srCorrupt, lLock.ReadState(lState), 'CRLF, reordered fields, unknown name');
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.TruncatedStateReportsCorruption;
type
  TLineIndices = set of 1..5;
const
  cSuffixes: array[0..7] of AnsiString = ('', 'future=unfinished', 'garbage'#0#10,
    'future=on'#10, 'completed=34'#10, #10, #13#10, #13#10'future=on'#13#10);
var
  lFolder, lPath, lFirstMismatch: string;
  lOriginal, lVariant, lSuffix: AnsiString;
  lLines: array[1..5] of AnsiString;
  lCoordinator: IMaxCronRunCoordinator;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
  lClaim: ICronRunClaim;
  lOutcome: TCronRunClaimOutcome;
  lMismatches, lOffset, lByte, lLineStart, lLineCount: Integer;

  procedure CheckCorrupt(const aBytes: AnsiString; const aCase: string);
  var
    lRead: TmaxCronRunStateRead;
  begin
    WriteBytes(lPath, aBytes);
    lRead := lLock.ReadState(lState);
    if lRead = srCorrupt then
      Exit;
    Inc(lMismatches);
    if lMismatches = 1 then
      lFirstMismatch := Format('%s, result %d, started %d, completed %d',
        [aCase, Ord(lRead), lState.StartedUtcUs, lState.CompletedUtcUs]);
  end;

  procedure CheckLineOrders(const aPrefix: AnsiString; aRemaining: TLineIndices);
  var
    i: Integer;
  begin
    if aRemaining = [] then
    begin
      if aPrefix <> lOriginal then
        CheckCorrupt(aPrefix, 'line permutation');
      Exit;
    end;
    for i := 1 to lLineCount do
      if i in aRemaining then
        CheckLineOrders(aPrefix + lLines[i], aRemaining - [i]);
  end;

begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.state');
    WriteCompleted(lLock, cInstant);
    lOriginal := ReadBytes(lPath);
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(cInstant, lState.StartedUtcUs);
    Assert.AreEqual<Int64>(cInstant, lState.CompletedUtcUs);

    lMismatches := 0;
    // The final offset checks suffix-only appends. Earlier offsets include rewritten terminators.
    for lSuffix in cSuffixes do
      for lOffset := 0 to Length(lOriginal) do
      begin
        lVariant := Copy(lOriginal, 1, lOffset) + lSuffix;
        if lVariant <> lOriginal then
          CheckCorrupt(lVariant, Format('prefix length %d, suffix length %d', [lOffset, Length(lSuffix)]));
      end;

    for lOffset := 1 to Length(lOriginal) do
    begin
      lVariant := lOriginal;
      for lByte := 0 to 255 do
        if lByte <> Ord(lOriginal[lOffset]) then
        begin
          lVariant[lOffset] := AnsiChar(lByte);
          CheckCorrupt(lVariant, Format('byte %d changed to %d', [lOffset, lByte]));
        end;
    end;

    for lOffset := 1 to Length(lOriginal) do
      CheckCorrupt(lOriginal + Copy(lOriginal, lOffset, MaxInt), Format('appended suffix at byte %d', [lOffset]));
    lVariant := lOriginal;
    SetLength(lVariant, Length(lOriginal) + 1);
    for lByte := 0 to 255 do
    begin
      lVariant[Length(lVariant)] := AnsiChar(lByte);
      CheckCorrupt(lVariant, Format('appended byte %d', [lByte]));
    end;

    lLineStart := 1;
    lLineCount := 0;
    for lOffset := 1 to Length(lOriginal) do
      if lOriginal[lOffset] = #10 then
      begin
        Inc(lLineCount);
        Assert.IsTrue(lLineCount <= Length(lLines));
        lLines[lLineCount] := Copy(lOriginal, lLineStart, lOffset - lLineStart + 1);
        lLineStart := lOffset + 1;
      end;
    CheckLineOrders('', [1..lLineCount]);
    Assert.AreEqual<Integer>(0, lMismatches, lFirstMismatch);

    // Keep the old check line while shortening the completion and restoring its LF.
    lVariant := lLines[1] + lLines[2] + lLines[3] +
      Copy(lLines[4], 1, Length(lLines[4]) - 3) + #10 + lLines[5];
    WriteBytes(lPath, lVariant);
    lLock := nil;
    lCoordinator := TmaxCronFileRunCoordinator.Create(lFolder);
    fReports := 0;
    lOutcome := CronTryClaimRun(lCoordinator, cKey, cInstant + 1, cpRerun, Report, lClaim);
    Assert.AreEqual<Integer>(1, fReports);
    Assert.AreEqual<Integer>(Ord(cfStateCorrupt), Ord(fFailure));
    Assert.AreEqual<Int64>(cInstant + 1, fReportedInstant);
    Assert.AreEqual<Integer>(Ord(TCronRunClaimOutcome.Run), Ord(lOutcome));
    Assert.IsTrue(lClaim <> nil);
    Assert.IsFalse(lClaim.IsRecovery);
    Assert.AreEqual<Int64>(cInstant + 1, lClaim.ScheduledUtcUs);
    lClaim.Complete;
    lLock := TakeLock(lFolder);
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(cInstant + 1, lState.StartedUtcUs);
    Assert.AreEqual<Int64>(cInstant + 1, lState.CompletedUtcUs);
  finally
    lClaim := nil;
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

{$IFDEF MSWINDOWS}
procedure TTestFileRunCoordinator.MappedStateCanBeCorrupted;
var
  lFolder, lPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
  lView: Pointer;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.state');
    WriteCompleted(lLock, cInstant);
    lView := MapReadOnly(lPath);
    try
      WriteBytes(lPath, cHeader);
      AssertRead(srCorrupt, lLock.ReadState(lState));
      Assert.IsTrue(ReadBytes(lPath) = cHeader, 'the fixture must publish the exact corrupt bytes');
      Assert.IsTrue(CompareMem(lView, PAnsiChar(cGolden), Length(cGolden)), 'the old view must remain intact');
    finally
      UnmapViewOfFile(lView);
    end;
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.MappedStateAndStaleTempCanBeReplaced;
const
  cStaleTemp: AnsiString = 'unfinished replacement';
var
  lFolder, lPath, lTempPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
  lStateView, lTempView: Pointer;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.state');
    lTempPath := lPath + '.tmp';
    WriteCompleted(lLock, cInstant);
    WriteBytes(lTempPath, cStaleTemp);
    lStateView := MapReadOnly(lPath);
    try
      lTempView := MapReadOnly(lTempPath);
      try
        WriteCompleted(lLock, cInstant + 1);
        AssertRead(srValid, lLock.ReadState(lState));
        Assert.AreEqual<Int64>(cInstant + 1, lState.StartedUtcUs);
        Assert.AreEqual<Int64>(cInstant + 1, lState.CompletedUtcUs);
        Assert.IsFalse(FileExists(lTempPath), 'successful replacement consumes the temp');
        Assert.IsTrue(CompareMem(lStateView, PAnsiChar(cGolden), Length(cGolden)), 'the old state view must remain intact');
        Assert.IsTrue(CompareMem(lTempView, PAnsiChar(cStaleTemp), Length(cStaleTemp)), 'the stale temp view must remain intact');
      finally
        UnmapViewOfFile(lTempView);
      end;
    finally
      UnmapViewOfFile(lStateView);
    end;
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;
{$ENDIF}

procedure TTestFileRunCoordinator.OrphanWriteFailurePreventsClaim;
var
  lFolder, lPath, lTemp: string;
  lOrphan: AnsiString;
  lCoordinator: IMaxCronRunCoordinator;
  lClaim: ICronRunClaim;
  lOutcome: TCronRunClaimOutcome;
  lPolicy: TmaxCronCrashPolicy;
begin
  lFolder := NewFolder;
  lPath := ChildPath(lFolder, cStem + '.state');
  lTemp := ChildPath(lFolder, cStem + '.state.tmp');
  try
    lCoordinator := TmaxCronFileRunCoordinator.Create(lFolder);
    lOutcome := CronTryClaimRun(lCoordinator, cKey, cInstant, cpRerun, Report, lClaim);
    Assert.AreEqual<Integer>(Ord(TCronRunClaimOutcome.Run), Ord(lOutcome));
    Assert.IsTrue(lClaim <> nil);
    lClaim := nil;
    lOrphan := ReadBytes(lPath);

    // Block state publication while leaving the existing lock and state accessible.
    Assert.IsTrue(CreateDir(lTemp));
    for lPolicy := High(TmaxCronCrashPolicy) downto Low(TmaxCronCrashPolicy) do
    begin
      fReports := 0;
      lOutcome := CronTryClaimRun(lCoordinator, cKey, cInstant + 1, lPolicy, Report, lClaim);
      Assert.AreEqual<Integer>(Ord(TCronRunClaimOutcome.Failed), Ord(lOutcome),
        'policy ' + IntToStr(Ord(lPolicy)));
      Assert.IsTrue(lClaim = nil, 'write failure must never offer a callback');
      Assert.AreEqual<Integer>(1, fReports);
      Assert.AreEqual<Integer>(Ord(cfClaimFailed), Ord(fFailure));
      Assert.AreEqual<Int64>(cInstant + 1, fReportedInstant);
      Assert.IsTrue(Pos(lTemp, fErrorText) > 0, fErrorText);
      Assert.IsTrue(ReadBytes(lPath) = lOrphan, 'failed write must preserve the orphan');
    end;
  finally
    lClaim := nil;
    if DirectoryExists(lTemp) then
      RemoveFolder(lTemp);
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.CreatesMissingFolder;
var
  lFolder, lParent, lNested: string;
  lLock: IMaxCronRunLock;
  lCoordinator: IMaxCronRunCoordinator;
begin
  lFolder := NewFolder;
  lParent := ChildPath(lFolder, 'one');
  lNested := ChildPath(lParent, 'two');
  try
    lCoordinator := TmaxCronFileRunCoordinator.Create(lNested);
    Assert.IsFalse(DirectoryExists(lParent), 'constructor performs no I/O');
    lLock := lCoordinator.TryLock(cKey);
    Assert.IsTrue(lLock <> nil, 'retry open after creating missing nested directory');
    Assert.IsTrue(FileExists(ChildPath(lNested, cStem + '.lock')));
  finally
    lLock := nil;
    if DirectoryExists(lNested) then
      RemoveFolder(lNested);
    if DirectoryExists(lParent) then
      RemoveFolder(lParent);
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.FolderPathIsAFile;
var
  lFolder, lPath: string;
  lCoordinator: IMaxCronRunCoordinator;
begin
  lFolder := NewFolder;
  try
    lPath := ChildPath(lFolder, 'folder-is-file');
    WriteBytes(lPath, 'sentinel');
    lCoordinator := TmaxCronFileRunCoordinator.Create(lPath);
    try
      lCoordinator.TryLock(cKey);
      Assert.Fail('opened a lock under a regular file');
    except
      on E: EMaxCronCoordinationError do
      begin
        Assert.IsTrue(Pos(lPath, E.Message) > 0, E.Message);
        Assert.IsTrue(Pos(string(SysErrorMessage(
          {$IFDEF MSWINDOWS}ERROR_PATH_NOT_FOUND{$ELSE}20{$ENDIF})), E.Message) > 0, E.Message);
      end;
    end;
    Assert.IsTrue(ReadBytes(lPath) = 'sentinel');
  finally
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.StateTargetIsDirectory;
var
  lFolder, lPath, lSentinel: string;
  lLock: IMaxCronRunLock;
begin
  lFolder := NewFolder;
  lPath := ChildPath(lFolder, cStem + '.state');
  try
    lLock := TakeLock(lFolder);
    Assert.IsTrue(CreateDir(lPath), 'create a directory at the replace destination');
    lSentinel := ChildPath(lPath, 'sentinel');
    WriteBytes(lSentinel, cGolden);
    try
      WriteCompleted(lLock, cInstant + 1);
      Assert.Fail('rename reported success when the target is a directory');
    except
      on E: EMaxCronCoordinationError do
        Assert.IsTrue(Pos(lPath, E.Message) > 0, E.Message);
    end;
    Assert.IsTrue(ReadBytes(lSentinel) = cGolden, 'the old destination is intact');
  finally
    lLock := nil;
    if DirectoryExists(lPath) then
      RemoveFolder(lPath);
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.PidWrittenWhileHeld;
var
  lFolder, lPath: string;
  lExpected: AnsiString;
  lLock: IMaxCronRunLock;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.lock');
    lExpected := 'pid=' + AnsiString(IntToStr(
      {$IFDEF MSWINDOWS}GetCurrentProcessId{$ELSEIF Defined(FPC)}fpGetPid{$ELSE}getpid{$IFEND})) + #10;
    Assert.IsTrue(ReadBytes(lPath) = lExpected, 'PID must be readable while the byte is locked');
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.RelativeFolderRejected;
const
  cInvalid: array[0..{$IFDEF MSWINDOWS}4{$ELSE}2{$ENDIF}] of string = (
    '', '.', 'relative'{$IFDEF MSWINDOWS}, 'C:relative', '\relative'{$ENDIF});
var
  lPath: string;
  lCoordinator: IMaxCronRunCoordinator;
begin
  for lPath in cInvalid do
  begin
    try
      lCoordinator := TmaxCronFileRunCoordinator.Create(lPath);
      Assert.IsTrue(lCoordinator = nil, 'accepted relative or empty folder: ' + lPath);
    except
      on E: EArgumentException do
        Assert.IsTrue(E.Message <> '');
    end;
  end;
end;

procedure TTestFileRunCoordinator.StaleTempIgnored;
var
  lFolder, lPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.state.tmp');
    WriteBytes(lPath, cGolden);
    AssertRead(srMissing, lLock.ReadState(lState), 'a temp by itself is not committed state');
    WriteCompleted(lLock, cInstant);
    WriteBytes(lPath, 'unfinished replacement');
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(cInstant, lState.CompletedUtcUs);
    WriteCompleted(lLock, cInstant + 1);
    Assert.IsFalse(FileExists(lPath), 'successful replacement consumes the temp');
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(cInstant + 1, lState.CompletedUtcUs);
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.InvalidStatePreservesPrevious;
var
  lFolder, lPath, lTemp: string;
  lState: TmaxCronRunState;
  lLock: IMaxCronRunLock;
begin
  lFolder := NewFolder;
  lTemp := ChildPath(lFolder, cStem + '.state.tmp');
  try
    lLock := TakeLock(lFolder);
    lPath := ChildPath(lFolder, cStem + '.state');
    WriteCompleted(lLock, cInstant);
    lState.StartedUtcUs := 19;
    lState.CompletedUtcUs := 20;
    try
      lLock.WriteState(lState);
      Assert.Fail('accepted completed > started');
    except
      on E: EMaxCronCoordinationError do
        Assert.IsTrue(Pos(lPath, E.Message) > 0, E.Message);
    end;
    Assert.IsTrue(CreateDir(lTemp), 'put a directory at the temp-file destination');
    try
      WriteCompleted(lLock, cInstant + 1);
      Assert.Fail('temp write returned success despite a directory at the temp name');
    except
      on E: EMaxCronCoordinationError do
        Assert.IsTrue(Pos(lTemp, E.Message) > 0, E.Message);
    end;
    Assert.IsTrue(ReadBytes(lPath) = cGolden, 'the prior committed state is intact');
  finally
    lLock := nil;
    if DirectoryExists(lTemp) then
      RemoveFolder(lTemp);
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.StateReadIoFailure;
var
  lFolder, lPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lFolder := NewFolder;
  lPath := ChildPath(lFolder, cStem + '.state');
  try
    lLock := TakeLock(lFolder);
    Assert.IsTrue(CreateDir(lPath), 'put a directory at the state-file path');
    try
      lLock.ReadState(lState);
      Assert.Fail('state I/O failure passed as normal parse result');
    except
      on E: EMaxCronCoordinationError do
        Assert.IsTrue(Pos(lPath, E.Message) > 0, E.Message);
    end;
  finally
    lLock := nil;
    if DirectoryExists(lPath) then
      RemoveFolder(lPath);
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.EncodedKeyRoundTrip;
const
  cEncodedGolden: AnsiString = cHeader +
    'key=Za%u017C%u00F3%u0142%u0107%u0020raport%u0025%u0000%uD83D%uDE00'#10 +
    'started=20'#10'completed=20'#10'check=C75338AF890A94CD'#10;
var
  lFolder, lPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder, cEncodedKey);
    WriteCompleted(lLock, 20);
    lPath := ChildPath(lFolder, cEncodedStem + '.state');
    Assert.IsTrue(ReadBytes(lPath) = cEncodedGolden, 'exact encoded key');
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(20, lState.CompletedUtcUs);
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

procedure TTestFileRunCoordinator.OversizedStateWriteFails;
var
  lFolder, lPath: string;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  lFolder := NewFolder;
  try
    lLock := TakeLock(lFolder, StringOfChar('a', 3996));
    lPath := ChildPath(lFolder, cLargeStem + '.state');
    WriteCompleted(lLock, 20);
    // The start fits in 4096 bytes, but its eventual completion does not.
    lState.StartedUtcUs := High(Int64);
    lState.CompletedUtcUs := 20;
    try
      lLock.WriteState(lState);
      Assert.Fail('writer accepted a start whose completion cannot fit');
    except
      on E: EMaxCronCoordinationError do
        Assert.IsTrue(Pos(lPath, E.Message) > 0, E.Message);
    end;
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(20, lState.CompletedUtcUs);
    Assert.AreEqual<Int64>(20, lState.StartedUtcUs);

    WriteCompleted(lLock, cInstant);
    Assert.AreEqual<Integer>(4096, Length(ReadBytes(lPath)));
    AssertRead(srValid, lLock.ReadState(lState));
    Assert.AreEqual<Int64>(cInstant, lState.StartedUtcUs);
    Assert.AreEqual<Int64>(cInstant, lState.CompletedUtcUs);
  finally
    lLock := nil;
    RemoveFolder(lFolder);
  end;
end;

end.
