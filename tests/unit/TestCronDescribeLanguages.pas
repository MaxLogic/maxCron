unit TestCronDescribeLanguages;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, SysUtils,
  {$ELSE}
  System.Classes, System.SysUtils,
  {$IFDEF MSWINDOWS}
  Winapi.Windows, // FileClose is inlined only with Winapi.Windows in scope.
  {$ENDIF}
  {$IFDEF LINUX}
  Posix.Stdio, Posix.Stdlib, Posix.Unistd,
  {$ENDIF}
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron.Plan, maxCron.Plan.Language;

type
  TDescribeCorpusRow = record
    Id: string;
    Dialect: TmaxCronDialect;
    DayMatchMode: TmaxCronDayMatchMode;
    Plan: string;
    ExceptPlan: string;
    /// Optional sixth column: 'dow=hour:<data>' assigns a parsed hour part as the day-of-week part.
    PartOverride: string;
  end;
  TDescribeCorpus = TArray<TDescribeCorpusRow>;

  TDescribeKind = (dkPlain, dkLanguage, dkTag, dkTable);

  [TestFixture]
  TTestCronDescribeLanguages = class
  private
    function FindRepoRootDir: string;
    function DataDir: string;
    function DataFileName(const aName: string): string;
    function ReadLines(const aFileName: string): TArray<string>;
    function LoadCorpus: TDescribeCorpus;
    function DescribeRow(const aRow: TDescribeCorpusRow; const aKind: TDescribeKind; const aLanguage: TCronLanguage;
      const aTable: TCronLanguageTable): string;
    procedure LoadGolden(const aTag: string; out aIds, aTexts: TArray<string>);
    procedure WriteActual(const aExportDir, aFixtureDir, aTag: string; const aCorpus: TDescribeCorpus;
      const aTexts: TArray<string>);
    function MarkerTable: TCronLanguageTable;
    procedure CheckTemplate(const aContext, aEnglish, aValue: string; var aErrors: string);
  public
    [Test]
    procedure Goldens_AllLanguages;
    [Test]
    procedure English_DefaultIsByteIdentical;
    [Test]
    procedure Tables_Complete;
    [Test]
    procedure Inventory_EveryEntryUsedByCorpus;
    [Test]
    procedure PluralCategories;
    [Test]
    procedure Polish_MinuteForms;
    [Test]
    procedure LanguageTags;
    [Test]
    procedure InvalidLanguage_FallsBackToEnglish;
    [Test]
    procedure TableCopy_LeavesSharedTableUnchanged;
    [Test]
    procedure ActualExport_NeverTargetsFixtures;
    [Test]
    procedure ActualExport_HardLinkKeepsGolden;
    [Test]
    procedure ActualExport_DirectoryLinkRejected;
    [Test]
    procedure ReadLines_NonAsciiPath;
  end;

implementation

const
  cCorpusFile = 'corpus.txt';
  cActualDirVariable = 'MAXCRON_DESCRIBE_ACTUAL_DIR';
  cMaxReportedMismatches = 12;
  cDowHourOverride = 'dow=hour:';
  cInvalidHandle = THandle(-1);

// FPC's IntToStr returns an AnsiString; the explicit conversion keeps the unit free of implicit conversions.
function IntText(const aValue: Int64): string;
begin
  Result := string(IntToStr(aValue));
end;

function ReadFileBytes(const aFileName: string): TBytes;
var
  lHandle: THandle;
  lStream: THandleStream;
begin
  Result := nil;
  // FileOpen has a UnicodeString overload on FPC; TFileStream converts the name to the ANSI code page there.
  lHandle := FileOpen(aFileName, fmOpenRead or fmShareDenyWrite);
  if lHandle = cInvalidHandle then
    Assert.Fail('Cannot open ' + aFileName);
  try
    lStream := THandleStream.Create(lHandle);
    try
      SetLength(Result, lStream.Size);
      if Length(Result) > 0 then
        lStream.ReadBuffer(Result[0], Length(Result));
    finally
      lStream.Free;
    end;
  finally
    FileClose(lHandle);
  end;
end;

procedure WriteFileBytes(const aFileName: string; const aBytes: TBytes);
var
  lHandle: THandle;
  lStream: THandleStream;
begin
  lHandle := FileCreate(aFileName);
  if lHandle = cInvalidHandle then
    Assert.Fail('Cannot create ' + aFileName);
  try
    lStream := THandleStream.Create(lHandle);
    try
      if Length(aBytes) > 0 then
        lStream.WriteBuffer(aBytes[0], Length(aBytes));
    finally
      lStream.Free;
    end;
  finally
    FileClose(lHandle);
  end;
end;

function TempRoot: string;
begin
  {$IFDEF MSWINDOWS}
  Result := ExcludeTrailingPathDelimiter({$IFDEF FPC}SysUtils.{$ENDIF}GetEnvironmentVariable('TEMP'));
  {$ELSE}
  Result := '/tmp';
  {$ENDIF}
  if Result = '' then
    Assert.Fail('No temporary directory');
end;

function UniqueTempDir(const aPrefix: string): string;
var
  lGuid: TGUID;
begin
  if CreateGUID(lGuid) <> 0 then
    Assert.Fail('CreateGUID failed');
  Result := TempRoot + PathDelim + aPrefix + string(GUIDToString(lGuid));
  if not ForceDirectories(Result) then
    Assert.Fail('Cannot create ' + Result);
end;

// Winapi.Windows also declares DeleteFile and RemoveDir (PChar parameters); these use the SysUtils routines.
procedure DeleteTestFile(const aFileName: string);
begin
  {$IFDEF FPC}SysUtils.DeleteFile(aFileName){$ELSE}System.SysUtils.DeleteFile(aFileName){$ENDIF};
end;

procedure DeleteTestDir(const aDir: string);
begin
  {$IFDEF FPC}SysUtils.RemoveDir(aDir){$ELSE}System.SysUtils.RemoveDir(aDir){$ENDIF};
end;

// Path identity for the export guard. A lexical comparison misses junctions, symbolic links and hard links,
// so the guard resolves the real directory and the export replaces the directory entry of its output file
// instead of writing into an existing file (which could be a hard link to a golden).
{$IFDEF MSWINDOWS}
const
  cFileShareAll = $00000007;
  cOpenExisting = 3;
  cGenericWrite = $40000000;
  cFlagBackupSemantics = $02000000;
  cFlagOpenReparsePoint = $00200000;
  cMoveReplaceExisting = $00000001;
  cReparseTagMountPoint = $A0000003;
  cFsctlSetReparsePoint = $000900A4;

function LinkCreateFile(aName: PWideChar; aAccess, aShare: Cardinal; aSecurity: Pointer;
  aDisposition, aFlags: Cardinal; aTemplate: THandle): THandle; stdcall; external 'kernel32.dll' name 'CreateFileW';
function LinkCloseHandle(aHandle: THandle): LongBool; stdcall; external 'kernel32.dll' name 'CloseHandle';
function LinkFinalPathName(aFile: THandle; aPath: PWideChar; aLength, aFlags: Cardinal): Cardinal; stdcall;
  external 'kernel32.dll' name 'GetFinalPathNameByHandleW';
function LinkCreateHardLink(aNewName, aExisting: PWideChar; aSecurity: Pointer): LongBool; stdcall;
  external 'kernel32.dll' name 'CreateHardLinkW';
function LinkDeviceIoControl(aDevice: THandle; aCode: Cardinal; aInput: Pointer; aInputSize: Cardinal;
  aOutput: Pointer; aOutputSize: Cardinal; out aReturned: Cardinal; aOverlapped: Pointer): LongBool; stdcall;
  external 'kernel32.dll' name 'DeviceIoControl';
function LinkMoveFile(aExisting, aNewName: PWideChar; aFlags: Cardinal): LongBool; stdcall;
  external 'kernel32.dll' name 'MoveFileExW';
{$ELSE}
{$IFDEF FPC}
function LinkRealPath(aPath, aResolved: PAnsiChar): PAnsiChar; cdecl; external 'c' name 'realpath';
function LinkHardLink(aExisting, aNewName: PAnsiChar): Integer; cdecl; external 'c' name 'link';
function LinkSymLink(aTarget, aLinkName: PAnsiChar): Integer; cdecl; external 'c' name 'symlink';
function LinkRename(aOldName, aNewName: PAnsiChar): Integer; cdecl; external 'c' name 'rename';
{$ELSE}
function LinkRealPath(aPath, aResolved: PAnsiChar): PAnsiChar;
begin
  Result := Posix.Stdlib.realpath(aPath, aResolved);
end;

function LinkHardLink(aExisting, aNewName: PAnsiChar): Integer;
begin
  Result := Posix.Unistd.link(aExisting, aNewName);
end;

function LinkSymLink(aTarget, aLinkName: PAnsiChar): Integer;
begin
  Result := Posix.Unistd.symlink(aTarget, aLinkName);
end;

function LinkRename(aOldName, aNewName: PAnsiChar): Integer;
begin
  Result := Posix.Stdio.__rename(aOldName, aNewName);
end;
{$ENDIF}

function Utf8Path(const aPath: string): UTF8String;
begin
  Result := UTF8String(aPath);
end;
{$ENDIF}

// The directory as the file system resolves it (junctions, symbolic links and '..' followed).
function RealPath(const aPath: string): string;
{$IFDEF MSWINDOWS}
var
  lHandle: THandle;
  lLength: Cardinal;
begin
  Result := '';
  lHandle := LinkCreateFile(PWideChar(aPath), 0, cFileShareAll, nil, cOpenExisting, cFlagBackupSemantics, 0);
  if lHandle = cInvalidHandle then
    Assert.Fail('Cannot open ' + aPath);
  try
    lLength := LinkFinalPathName(lHandle, nil, 0, 0);
    if lLength = 0 then
      Assert.Fail('Cannot resolve ' + aPath);
    SetLength(Result, lLength);
    lLength := LinkFinalPathName(lHandle, PWideChar(Result), lLength, 0);
    SetLength(Result, lLength);
  finally
    LinkCloseHandle(lHandle);
  end;
  if Copy(Result, 1, 8) = '\\?\UNC\' then
    Result := '\\' + Copy(Result, 9, MaxInt)
  else if Copy(Result, 1, 4) = '\\?\' then
    Result := Copy(Result, 5, MaxInt);
end;
{$ELSE}
var
  lPath: UTF8String;
  lBuffer: array[0..4096] of AnsiChar;
begin
  lPath := Utf8Path(aPath);
  if LinkRealPath(PAnsiChar(lPath), @lBuffer[0]) = nil then
    Assert.Fail('Cannot resolve ' + aPath);
  Result := string(UTF8String(PAnsiChar(@lBuffer[0])));
end;
{$ENDIF}

function IsSameOrInside(const aPath, aRoot: string): Boolean;
var
  lPath, lRoot: string;
begin
  lPath := IncludeTrailingPathDelimiter(aPath);
  lRoot := IncludeTrailingPathDelimiter(aRoot);
  {$IFDEF MSWINDOWS}
  lPath := LowerCase(lPath);
  lRoot := LowerCase(lRoot);
  {$ENDIF}
  Result := Copy(lPath, 1, Length(lRoot)) = lRoot;
end;

// Moves a new file over aTarget. Only the directory entry of aTarget is replaced; when it was a hard or symbolic
// link, the file it pointed to keeps its bytes.
procedure ReplaceFile(const aSource, aTarget: string);
{$IFNDEF MSWINDOWS}
var
  lSource, lTarget: UTF8String;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  if not LinkMoveFile(PWideChar(aSource), PWideChar(aTarget), cMoveReplaceExisting) then
    Assert.Fail('Cannot replace ' + aTarget);
  {$ELSE}
  lSource := Utf8Path(aSource);
  lTarget := Utf8Path(aTarget);
  if LinkRename(PAnsiChar(lSource), PAnsiChar(lTarget)) <> 0 then
    Assert.Fail('Cannot replace ' + aTarget);
  {$ENDIF}
end;

function TryCreateHardLink(const aLinkName, aExisting: string): Boolean;
{$IFNDEF MSWINDOWS}
var
  lLink, lExisting: UTF8String;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  Result := LinkCreateHardLink(PWideChar(aLinkName), PWideChar(aExisting), nil);
  {$ELSE}
  lLink := Utf8Path(aLinkName);
  lExisting := Utf8Path(aExisting);
  Result := LinkHardLink(PAnsiChar(lExisting), PAnsiChar(lLink)) = 0;
  {$ENDIF}
end;

// A directory junction on Windows (no privilege needed), a symbolic link elsewhere.
function TryCreateDirectoryLink(const aLinkName, aTarget: string): Boolean;
{$IFDEF MSWINDOWS}
var
  lHandle: THandle;
  lSubstitute, lPrint: string;
  lBuffer: TBytes;
  lSubstituteBytes, lPrintBytes, lPathBytes: Integer;
  lReturned: Cardinal;
begin
  Result := False;
  if not CreateDir(aLinkName) then
    Exit;
  lHandle := LinkCreateFile(PWideChar(aLinkName), cGenericWrite, cFileShareAll, nil, cOpenExisting,
    cFlagBackupSemantics or cFlagOpenReparsePoint, 0);
  if lHandle <> cInvalidHandle then
  try
    lPrint := ExcludeTrailingPathDelimiter(ExpandFileName(aTarget));
    lSubstitute := '\??\' + lPrint;
    lSubstituteBytes := Length(lSubstitute) * SizeOf(WideChar);
    lPrintBytes := Length(lPrint) * SizeOf(WideChar);
    lPathBytes := lSubstituteBytes + SizeOf(WideChar) + lPrintBytes + SizeOf(WideChar);
    // REPARSE_DATA_BUFFER for a mount point: tag, data length, reserved, then four name offsets and lengths.
    SetLength(lBuffer, 16 + lPathBytes);
    FillChar(lBuffer[0], Length(lBuffer), 0);
    PCardinal(@lBuffer[0])^ := cReparseTagMountPoint;
    PWord(@lBuffer[4])^ := Word(8 + lPathBytes);
    PWord(@lBuffer[10])^ := Word(lSubstituteBytes);
    PWord(@lBuffer[12])^ := Word(lSubstituteBytes + SizeOf(WideChar));
    PWord(@lBuffer[14])^ := Word(lPrintBytes);
    Move(lSubstitute[1], lBuffer[16], lSubstituteBytes);
    Move(lPrint[1], lBuffer[16 + lSubstituteBytes + SizeOf(WideChar)], lPrintBytes);
    Result := LinkDeviceIoControl(lHandle, cFsctlSetReparsePoint, @lBuffer[0], Length(lBuffer), nil, 0, lReturned,
      nil);
  finally
    LinkCloseHandle(lHandle);
  end;
  if not Result then
    DeleteTestDir(aLinkName);
end;
{$ELSE}
var
  lLink, lTarget: UTF8String;
begin
  lLink := Utf8Path(aLinkName);
  lTarget := Utf8Path(aTarget);
  Result := LinkSymLink(PAnsiChar(lTarget), PAnsiChar(lLink)) = 0;
end;
{$ENDIF}

// Removes the link itself, never the directory it points to.
procedure DeleteDirectoryLink(const aLinkName: string);
begin
  {$IFDEF MSWINDOWS}
  DeleteTestDir(aLinkName);
  {$ELSE}
  DeleteTestFile(aLinkName);
  {$ENDIF}
end;

function TTestCronDescribeLanguages.FindRepoRootDir: string;
var
  lDir: string;
  i: Integer;
begin
  lDir := ExcludeTrailingPathDelimiter({$IFDEF FPC}SysUtils.{$ENDIF}GetEnvironmentVariable('MAXCRON_TEST_ROOT'));
  if lDir <> '' then
  begin
    if not FileExists(lDir + PathDelim + 'maxCron.pas') or not FileExists(lDir + PathDelim + 'README.md') then
      Assert.Fail('Invalid MAXCRON_TEST_ROOT (expected maxCron.pas + README.md).');
    Exit(lDir);
  end;
  lDir := ExcludeTrailingPathDelimiter(ExtractFilePath(string(ParamStr(0))));
  for i := 0 to 8 do
  begin
    if FileExists(lDir + PathDelim + 'maxCron.pas') and FileExists(lDir + PathDelim + 'README.md') then
      Exit(lDir);
    lDir := ExcludeTrailingPathDelimiter(ExtractFileDir(lDir));
  end;
  lDir := ExcludeTrailingPathDelimiter(string(GetCurrentDir));
  for i := 0 to 8 do
  begin
    if FileExists(lDir + PathDelim + 'maxCron.pas') and FileExists(lDir + PathDelim + 'README.md') then
      Exit(lDir);
    lDir := ExcludeTrailingPathDelimiter(ExtractFileDir(lDir));
  end;
  Assert.Fail('Unable to locate repo root (expected maxCron.pas + README.md).');
end;

function TTestCronDescribeLanguages.DataDir: string;
begin
  Result := FindRepoRootDir + PathDelim + 'tests' + PathDelim + 'data' + PathDelim + 'describe';
end;

function TTestCronDescribeLanguages.DataFileName(const aName: string): string;
begin
  Result := DataDir + PathDelim + aName;
end;

// Reads UTF-8 (a BOM is tolerated), splits at LF and strips a trailing CR.
function TTestCronDescribeLanguages.ReadLines(const aFileName: string): TArray<string>;
var
  lBytes: TBytes;
  lText, lLine: string;
  lStart, i, lCount: Integer;
begin
  lBytes := ReadFileBytes(aFileName);
  if (Length(lBytes) >= 3) and (lBytes[0] = $EF) and (lBytes[1] = $BB) and (lBytes[2] = $BF) then
    lBytes := Copy(lBytes, 3, Length(lBytes) - 3);
  lText := TEncoding.UTF8.GetString(lBytes);
  Result := nil;
  lCount := 0;
  lStart := 1;
  for i := 1 to Length(lText) + 1 do
    if (i > Length(lText)) or (lText[i] = #10) then
    begin
      lLine := Copy(lText, lStart, i - lStart);
      if (lLine <> '') and (lLine[Length(lLine)] = #13) then
        SetLength(lLine, Length(lLine) - 1);
      if (i <= Length(lText)) or (lLine <> '') then
      begin
        SetLength(Result, lCount + 1);
        Result[lCount] := lLine;
        Inc(lCount);
      end;
      lStart := i + 1;
    end;
end;

function SplitTabs(const aLine: string): TArray<string>;
var
  i, lStart, lCount: Integer;
begin
  Result := nil;
  lCount := 0;
  lStart := 1;
  for i := 1 to Length(aLine) + 1 do
    if (i > Length(aLine)) or (aLine[i] = #9) then
    begin
      SetLength(Result, lCount + 1);
      Result[lCount] := Copy(aLine, lStart, i - lStart);
      Inc(lCount);
      lStart := i + 1;
    end;
end;

function TTestCronDescribeLanguages.LoadCorpus: TDescribeCorpus;
var
  lLines, lFields: TArray<string>;
  lLine: string;
  lCount: Integer;
  lRow: TDescribeCorpusRow;
begin
  lLines := ReadLines(DataFileName(cCorpusFile));
  Result := nil;
  lCount := 0;
  for lLine in lLines do
  begin
    if (lLine = '') or (lLine[1] = '#') then
      Continue;
    lFields := SplitTabs(lLine);
    if (Length(lFields) < 5) or (Length(lFields) > 6) then
      Assert.Fail('Corpus line needs 5 or 6 TAB-separated fields: ' + lLine);
    lRow.Id := lFields[0];
    if lFields[1] = 'standard' then
      lRow.Dialect := cdStandard
    else if lFields[1] = 'maxcron' then
      lRow.Dialect := cdMaxCron
    else if lFields[1] = 'quartz' then
      lRow.Dialect := cdQuartzSecondsFirst
    else
      Assert.Fail('Unknown corpus dialect: ' + lLine);
    if lFields[2] = 'and' then
      lRow.DayMatchMode := dmAnd
    else if lFields[2] = 'or' then
      lRow.DayMatchMode := dmOr
    else
      Assert.Fail('Unknown corpus day match mode: ' + lLine);
    lRow.Plan := lFields[3];
    lRow.ExceptPlan := lFields[4];
    lRow.PartOverride := '';
    if Length(lFields) = 6 then
    begin
      if Copy(lFields[5], 1, Length(cDowHourOverride)) <> cDowHourOverride then
        Assert.Fail('Unknown corpus part override: ' + lLine);
      lRow.PartOverride := Copy(lFields[5], Length(cDowHourOverride) + 1, MaxInt);
    end;
    SetLength(Result, lCount + 1);
    Result[lCount] := lRow;
    Inc(lCount);
  end;
  Assert.IsTrue(lCount >= 200, 'The corpus must hold about 200 plans');
end;

function TTestCronDescribeLanguages.DescribeRow(const aRow: TDescribeCorpusRow; const aKind: TDescribeKind;
  const aLanguage: TCronLanguage; const aTable: TCronLanguageTable): string;
var
  lPlan: TCronSchedulePlan;
  lOriginal, lReplacement: TCronPart;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := aRow.Dialect;
    lPlan.DayMatchMode := aRow.DayMatchMode;
    lPlan.Parse(aRow.Plan);
    if aRow.ExceptPlan <> '' then
      lPlan.ExceptPlan := aRow.ExceptPlan;
    lOriginal := lPlan.Day_of_the_Week;
    lReplacement := nil;
    try
      if aRow.PartOverride <> '' then
      begin
        // Public part assignment stores the reference; the plan's own part is restored before it is freed.
        lReplacement := TCronPart.Create(ckHour);
        lReplacement.Data := aRow.PartOverride;
        lPlan.Day_of_the_Week := lReplacement;
      end;
      case aKind of
        dkPlain:
          Result := lPlan.Describe;
        dkLanguage:
          Result := lPlan.Describe(aLanguage);
        dkTag:
          Result := lPlan.Describe(CronLanguageTag(aLanguage));
      else
        Result := lPlan.DescribeWithTableForTests(aTable);
      end;
    finally
      if lReplacement <> nil then
      begin
        lPlan.Day_of_the_Week := lOriginal;
        lReplacement.Free;
      end;
    end;
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronDescribeLanguages.LoadGolden(const aTag: string; out aIds, aTexts: TArray<string>);
var
  lLines: TArray<string>;
  lTab, i: Integer;
begin
  lLines := ReadLines(DataFileName('describe-' + aTag + '.txt'));
  SetLength(aIds, Length(lLines));
  SetLength(aTexts, Length(lLines));
  for i := 0 to High(lLines) do
  begin
    lTab := Pos(#9, lLines[i]);
    if lTab = 0 then
      Assert.Fail('Golden line without TAB in ' + aTag + ': ' + lLines[i]);
    aIds[i] := Copy(lLines[i], 1, lTab - 1);
    aTexts[i] := Copy(lLines[i], lTab + 1, MaxInt);
  end;
end;

// Writes actual-<tag>.txt. The name never matches a describe-<tag>.txt golden; an export directory that resolves
// to the fixture directory or lies inside it is rejected (junctions and symbolic links are followed); and the
// output is written to a new temporary file that then replaces the directory entry, so an existing actual file
// that is a hard link to a golden is never written through.
procedure TTestCronDescribeLanguages.WriteActual(const aExportDir, aFixtureDir, aTag: string;
  const aCorpus: TDescribeCorpus; const aTexts: TArray<string>);
var
  lText, lTarget, lTemp: string;
  lGuid: TGUID;
  i: Integer;
begin
  if aExportDir = '' then
    Exit;
  if not DirectoryExists(aExportDir) then
    Assert.Fail(cActualDirVariable + ' names a missing directory: ' + aExportDir);
  if IsSameOrInside(RealPath(aExportDir), RealPath(aFixtureDir)) then
    Assert.Fail(cActualDirVariable + ' must not resolve to the golden directory ' + aFixtureDir);
  lText := '';
  for i := 0 to High(aCorpus) do
    lText := lText + aCorpus[i].Id + #9 + aTexts[i] + #10;
  lTarget := IncludeTrailingPathDelimiter(aExportDir) + 'actual-' + aTag + '.txt';
  if CreateGUID(lGuid) <> 0 then
    Assert.Fail('CreateGUID failed');
  lTemp := lTarget + '.' + string(GUIDToString(lGuid)) + '.tmp';
  if FileExists(lTemp) then
    Assert.Fail('Temporary export file exists: ' + lTemp);
  WriteFileBytes(lTemp, TEncoding.UTF8.GetBytes(lText));
  try
    ReplaceFile(lTemp, lTarget);
  except
    DeleteTestFile(lTemp);
    raise;
  end;
end;

procedure TTestCronDescribeLanguages.Goldens_AllLanguages;
var
  lCorpus: TDescribeCorpus;
  lLanguage: TCronLanguage;
  lIds, lGolden, lActual: TArray<string>;
  lEnglish: TCronLanguageTable;
  lTag, lErrors, lByTag, lExportDir: string;
  i, lMismatches: Integer;
begin
  lCorpus := LoadCorpus;
  lEnglish := CronLanguageTable(clEnglish);
  lExportDir := {$IFDEF FPC}SysUtils.{$ENDIF}GetEnvironmentVariable(cActualDirVariable);
  lErrors := '';
  lMismatches := 0;
  for lLanguage := Low(TCronLanguage) to High(TCronLanguage) do
  begin
    lTag := CronLanguageTag(lLanguage);
    LoadGolden(lTag, lIds, lGolden);
    Assert.AreEqual(Length(lCorpus), Length(lIds), lTag + ': golden row count must equal the corpus row count');
    SetLength(lActual, Length(lCorpus));
    for i := 0 to High(lCorpus) do
    begin
      Assert.AreEqual(lCorpus[i].Id, lIds[i], lTag + ': golden ids must follow the corpus order');
      lActual[i] := DescribeRow(lCorpus[i], dkLanguage, lLanguage, lEnglish);
      lByTag := DescribeRow(lCorpus[i], dkTag, lLanguage, lEnglish);
      if (lActual[i] <> lGolden[i]) or (lByTag <> lGolden[i]) then
      begin
        Inc(lMismatches);
        if lMismatches <= cMaxReportedMismatches then
          lErrors := lErrors + sLineBreak + lTag + ' ' + lCorpus[i].Id + ': expected "' + lGolden[i] +
            '", got "' + lActual[i] + '" / by tag "' + lByTag + '"';
      end;
    end;
    WriteActual(lExportDir, DataDir, lTag, lCorpus, lActual);
  end;
  if lMismatches > 0 then
    Assert.Fail(IntText(lMismatches) + ' golden mismatches:' + lErrors);
end;

procedure TTestCronDescribeLanguages.English_DefaultIsByteIdentical;
var
  lCorpus: TDescribeCorpus;
  lIds, lGolden: TArray<string>;
  lEnglish: TCronLanguageTable;
  i: Integer;
begin
  lCorpus := LoadCorpus;
  lEnglish := CronLanguageTable(clEnglish);
  LoadGolden('en', lIds, lGolden);
  Assert.AreEqual(Length(lCorpus), Length(lGolden), 'English golden row count');
  for i := 0 to High(lCorpus) do
  begin
    Assert.AreEqual(lGolden[i], DescribeRow(lCorpus[i], dkPlain, clEnglish, lEnglish), lCorpus[i].Id + ' plain Describe');
    Assert.AreEqual(lGolden[i], DescribeRow(lCorpus[i], dkLanguage, clEnglish, lEnglish),
      lCorpus[i].Id + ' Describe(clEnglish)');
    Assert.AreEqual(lGolden[i], DescribeRow(lCorpus[i], dkTag, clEnglish, lEnglish), lCorpus[i].Id + ' Describe(''en'')');
  end;
end;

// Counts each indexed placeholder %n:s (one digit per index 0..9); False for any other use of '%'.
function PlaceholderCounts(const aText: string; out aCounts: string): Boolean;
var
  i, lIndex: Integer;
begin
  aCounts := string(StringOfChar('0', 10));
  Result := True;
  i := 1;
  while i <= Length(aText) do
  begin
    if aText[i] = '%' then
    begin
      if (i + 3 > Length(aText)) or not CharInSet(aText[i + 1], ['0'..'9']) or (aText[i + 2] <> ':') or
        (aText[i + 3] <> 's') then
        Exit(False);
      lIndex := Ord(aText[i + 1]) - Ord('0') + 1;
      aCounts[lIndex] := Char(Ord(aCounts[lIndex]) + 1);
      Inc(i, 4);
    end else
      Inc(i);
  end;
end;

procedure AppendIfMissing(const aAll, aMarker: string; var aMissing: string);
begin
  if Pos(aMarker, aAll) = 0 then
    aMissing := aMissing + ' ' + aMarker;
end;

// Every template must use exactly the indexed placeholders of its English counterpart, each once.
procedure TTestCronDescribeLanguages.CheckTemplate(const aContext, aEnglish, aValue: string; var aErrors: string);
var
  lEnglish, lValue: string;
begin
  if aValue = '' then
  begin
    aErrors := aErrors + sLineBreak + aContext + ': empty';
    Exit;
  end;
  if not PlaceholderCounts(aEnglish, lEnglish) or not PlaceholderCounts(aValue, lValue) then
    aErrors := aErrors + sLineBreak + aContext + ': malformed placeholder in "' + aValue + '"'
  else if (lEnglish <> lValue) or (Pos('2', lValue) > 0) then
    aErrors := aErrors + sLineBreak + aContext + ': placeholders differ from English in "' + aValue + '"';
end;

procedure TTestCronDescribeLanguages.Tables_Complete;
var
  lLanguage: TCronLanguage;
  lText: TCronText;
  lCount: TCronCountText;
  lCategory: TCronPluralCategory;
  lEnglish, lTable: TCronLanguageTable;
  lTag, lErrors: string;
  i, j: Integer;
begin
  lEnglish := CronLanguageTable(clEnglish);
  lErrors := '';
  for lLanguage := Low(TCronLanguage) to High(TCronLanguage) do
  begin
    lTable := CronLanguageTable(lLanguage);
    lTag := CronLanguageTag(lLanguage);
    for lText := Low(TCronText) to High(TCronText) do
      CheckTemplate(lTag + ' text ' + IntText(Ord(lText)), lEnglish.Texts[lText], lTable.Texts[lText], lErrors);
    for lCount := Low(TCronCountText) to High(TCronCountText) do
      for lCategory := Low(TCronPluralCategory) to High(TCronPluralCategory) do
        CheckTemplate(lTag + ' count ' + IntText(Ord(lCount)) + '/' + IntText(Ord(lCategory)),
          lEnglish.Counts[lCount][pcOther], lTable.Counts[lCount][lCategory], lErrors);
    for i := 1 to 7 do
    begin
      CheckTemplate(lTag + ' weekday ' + IntText(i), '', lTable.Weekdays[i], lErrors);
      CheckTemplate(lTag + ' every weekday ' + IntText(i), '', lTable.EveryWeekdays[i], lErrors);
      CheckTemplate(lTag + ' last weekday ' + IntText(i), '', lTable.LastWeekdays[i], lErrors);
      for j := 1 to 5 do
        CheckTemplate(lTag + ' nth weekday ' + IntText(j) + '/' + IntText(i), '', lTable.NthWeekdays[j, i], lErrors);
    end;
    for i := 1 to 12 do
    begin
      CheckTemplate(lTag + ' month with day ' + IntText(i), '', lTable.MonthsWithDay[i], lErrors);
      CheckTemplate(lTag + ' month alone ' + IntText(i), '', lTable.MonthsAlone[i], lErrors);
    end;
    // Each language has its own wording, not a copy of the English table.
    Assert.IsTrue((lLanguage = clEnglish) or (lTable.Texts[ctEveryDayAt] <> lEnglish.Texts[ctEveryDayAt]),
      lTag + ' must not reuse the English table');
  end;
  if lErrors <> '' then
    Assert.Fail('Incomplete tables:' + lErrors);
end;

// A copy of the English table whose every entry starts with a unique marker; Describe output then shows
// which entries a corpus line used.
function TTestCronDescribeLanguages.MarkerTable: TCronLanguageTable;
var
  lText: TCronText;
  lCount: TCronCountText;
  lCategory: TCronPluralCategory;
  i, j: Integer;
begin
  Result := CronLanguageTable(clEnglish);
  for lText := Low(TCronText) to High(TCronText) do
    Result.Texts[lText] := '{T' + IntText(Ord(lText)) + '}' + Result.Texts[lText];
  for lCount := Low(TCronCountText) to High(TCronCountText) do
    for lCategory := Low(TCronPluralCategory) to High(TCronPluralCategory) do
      Result.Counts[lCount][lCategory] := '{C' + IntText(Ord(lCount)) + '}' + Result.Counts[lCount][lCategory];
  for i := 1 to 7 do
  begin
    Result.Weekdays[i] := '{W' + IntText(i) + '}' + Result.Weekdays[i];
    Result.EveryWeekdays[i] := '{E' + IntText(i) + '}' + Result.EveryWeekdays[i];
    Result.LastWeekdays[i] := '{L' + IntText(i) + '}' + Result.LastWeekdays[i];
    for j := 1 to 5 do
      Result.NthWeekdays[j, i] := '{N' + IntText(j) + IntText(i) + '}' + Result.NthWeekdays[j, i];
  end;
  for i := 1 to 12 do
  begin
    Result.MonthsWithDay[i] := '{D' + IntText(i) + '}' + Result.MonthsWithDay[i];
    Result.MonthsAlone[i] := '{A' + IntText(i) + '}' + Result.MonthsAlone[i];
  end;
end;

procedure TTestCronDescribeLanguages.Inventory_EveryEntryUsedByCorpus;
var
  lCorpus: TDescribeCorpus;
  lMarkers: TCronLanguageTable;
  lAll, lMissing: string;
  lText: TCronText;
  lCount: TCronCountText;
  i, j: Integer;
begin
  lCorpus := LoadCorpus;
  lMarkers := MarkerTable;
  lAll := '';
  for i := 0 to High(lCorpus) do
    lAll := lAll + DescribeRow(lCorpus[i], dkTable, clEnglish, lMarkers) + #10;
  lMissing := '';
  for lText := Low(TCronText) to High(TCronText) do
    AppendIfMissing(lAll, '{T' + IntText(Ord(lText)) + '}', lMissing);
  for lCount := Low(TCronCountText) to High(TCronCountText) do
    AppendIfMissing(lAll, '{C' + IntText(Ord(lCount)) + '}', lMissing);
  for i := 1 to 7 do
  begin
    AppendIfMissing(lAll, '{W' + IntText(i) + '}', lMissing);
    AppendIfMissing(lAll, '{E' + IntText(i) + '}', lMissing);
    AppendIfMissing(lAll, '{L' + IntText(i) + '}', lMissing);
    for j := 1 to 5 do
      AppendIfMissing(lAll, '{N' + IntText(j) + IntText(i) + '}', lMissing);
  end;
  for i := 1 to 12 do
  begin
    AppendIfMissing(lAll, '{D' + IntText(i) + '}', lMissing);
    AppendIfMissing(lAll, '{A' + IntText(i) + '}', lMissing);
  end;
  Assert.AreEqual('', lMissing, 'Inventory entries that no corpus line uses');
end;

procedure TTestCronDescribeLanguages.PluralCategories;
const
  cCounts: array[0..9] of Cardinal = (0, 1, 2, 5, 11, 12, 21, 22, 25, 59);
  // o = one, f = few, m = many, t = other; one letter per count above.
  cExpected: array[TCronPluralRule] of string = (
    'to' + 'tttttttt', // prOneOther: en de nl tr it es es-419
    'oo' + 'tttttttt', // prZeroOneOther: fr pt-BR
    'mofmmmofmm', // prRussian
    'mofmmmmfmm', // prPolish
    'tttttttttt'); // prOtherOnly: ja ko zh-Hans zh-Hant id
  cLetters: array[TCronPluralCategory] of Char = ('o', 'f', 'm', 't');
var
  lRule: TCronPluralRule;
  i: Integer;
begin
  for lRule := Low(TCronPluralRule) to High(TCronPluralRule) do
    for i := Low(cCounts) to High(cCounts) do
      Assert.AreEqual(string(cExpected[lRule][i + 1]), string(cLetters[CronPluralCategory(lRule, cCounts[i])]),
        'Rule ' + IntText(Ord(lRule)) + ', count ' + IntText(cCounts[i]));
  Assert.IsTrue(CronLanguageTable(clPolish).PluralRule = prPolish, 'pl uses the Polish rule');
  Assert.IsTrue(CronLanguageTable(clRussian).PluralRule = prRussian, 'ru uses the Russian rule');
  Assert.IsTrue(CronLanguageTable(clFrench).PluralRule = prZeroOneOther, 'fr uses zero-one-other');
  Assert.IsTrue(CronLanguageTable(clPortugueseBrazil).PluralRule = prZeroOneOther, 'pt-BR uses zero-one-other');
  Assert.IsTrue(CronLanguageTable(clJapanese).PluralRule = prOtherOnly, 'ja uses other only');
  Assert.IsTrue(CronLanguageTable(clEnglish).PluralRule = prOneOther, 'en uses one-other');
end;

procedure TTestCronDescribeLanguages.Polish_MinuteForms;
var
  lPlan: TCronSchedulePlan;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := cdStandard;
    lPlan.Parse('*/2 * * * *');
    Assert.AreEqual('Co 2 minuty', lPlan.Describe(clPolish));
    lPlan.Parse('*/5 * * * *');
    Assert.AreEqual('Co 5 minut', lPlan.Describe(clPolish));
    lPlan.Parse('*/22 * * * *');
    Assert.AreEqual('Co 22 minuty', lPlan.Describe(clPolish));
    lPlan.Parse('* * * * *');
    Assert.AreEqual('Co minutę', lPlan.Describe(clPolish));
    lPlan.Parse('*/5 * * * *');
    Assert.AreEqual('Every 5 minutes', lPlan.Describe);
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronDescribeLanguages.LanguageTags;
const
  cCanonical: array[TCronLanguage] of string = ('en', 'de', 'fr', 'es', 'ru', 'tr', 'it', 'ja', 'ko', 'zh-Hans',
    'zh-Hant', 'pt-BR', 'es-419', 'pl', 'id', 'nl');
  // Subtags after a singleton (private use x, extensions a..w, y, z) are not regions or scripts.
  cMapped: array[0..23] of string = ('de-AT', 'es-MX', 'es-ES', 'pt-PT', 'zh-TW', 'zh', 'EN_us', 'zh-HK',
    'zh-Hant-CN', 'zh-CN', 'es-419', 'ES_ar', 'fr-CA', 'pl-PL', 'ja-JP', 'nl-BE', 'es-x-MX', 'es-Latn-x-US',
    'es-a-mx', 'es-u-rg-419', 'zh-x-tw', 'zh-Hans-x-hant', 'es-MX-x-es', 'zh-TW-u-ca-roc');
  cMappedTo: array[0..23] of string = ('de', 'es-419', 'es', 'pt-BR', 'zh-Hant', 'zh-Hans', 'en', 'zh-Hant',
    'zh-Hant', 'zh-Hans', 'es-419', 'es-419', 'fr', 'pl', 'ja', 'nl', 'es', 'es',
    'es', 'es', 'zh-Hans', 'zh-Hans', 'es-419', 'zh-Hant');
  cRejected: array[0..6] of string = ('xx', '', 'de-', '-de', 'de--AT', 'e n', 'deu');
var
  lLanguage, lParsed: TCronLanguage;
  lPlan: TCronSchedulePlan;
  i: Integer;
begin
  for lLanguage := Low(TCronLanguage) to High(TCronLanguage) do
  begin
    Assert.AreEqual(cCanonical[lLanguage], CronLanguageTag(lLanguage), 'canonical tag');
    Assert.IsTrue(TryCronLanguageFromTag(cCanonical[lLanguage], lParsed), cCanonical[lLanguage] + ' parses');
    Assert.IsTrue(lParsed = lLanguage, cCanonical[lLanguage] + ' round-trips');
  end;
  for i := Low(cMapped) to High(cMapped) do
  begin
    Assert.IsTrue(TryCronLanguageFromTag(cMapped[i], lParsed), cMapped[i] + ' parses');
    Assert.AreEqual(cMappedTo[i], CronLanguageTag(lParsed), cMapped[i] + ' maps');
  end;
  for i := Low(cRejected) to High(cRejected) do
  begin
    Assert.IsFalse(TryCronLanguageFromTag(cRejected[i], lParsed), '"' + cRejected[i] + '" is rejected');
    Assert.IsTrue(lParsed = clEnglish, '"' + cRejected[i] + '" yields English');
  end;
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *');
    Assert.AreEqual('Every day at 09:00', lPlan.Describe('xx'));
    Assert.AreEqual('Every day at 09:00', lPlan.Describe(''));
    Assert.AreEqual('Täglich um 09:00', lPlan.Describe('de-AT'));
    Assert.AreEqual(lPlan.Describe(clSpanishLatinAmerica), lPlan.Describe('es-MX'));
    Assert.AreEqual(lPlan.Describe(clSpanish), lPlan.Describe('es-x-MX'));
  finally
    lPlan.Free;
  end;
end;

// An enum variable can hold any byte (for example after a cast from stored data); every public entry point
// must then return English. The byte is copied with Move, which is defined on both compilers.
procedure TTestCronDescribeLanguages.InvalidLanguage_FallsBackToEnglish;
const
  cInvalid: array[0..2] of Byte = (Ord(High(TCronLanguage)) + 1, 127, 255);
var
  lLanguage: TCronLanguage;
  lPlan: TCronSchedulePlan;
  i: Integer;
begin
  Assert.IsTrue(SizeOf(TCronLanguage) = SizeOf(Byte), 'TCronLanguage is stored in one byte');
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *');
    for i := Low(cInvalid) to High(cInvalid) do
    begin
      lLanguage := clGerman;
      Move(cInvalid[i], lLanguage, SizeOf(Byte));
      Assert.AreEqual('en', CronLanguageTag(lLanguage), 'tag for ordinal ' + IntText(cInvalid[i]));
      Assert.AreEqual('Every day at 09:00', lPlan.Describe(lLanguage), 'Describe for ordinal ' + IntText(cInvalid[i]));
      Assert.AreEqual('Every second', CronLanguageTable(lLanguage).Texts[ctEverySecond],
        'table for ordinal ' + IntText(cInvalid[i]));
    end;
  finally
    lPlan.Free;
  end;
end;

// CronLanguageTable returns a copy; changing it must not change what any later Describe call produces.
procedure TTestCronDescribeLanguages.TableCopy_LeavesSharedTableUnchanged;
var
  lCopy: TCronLanguageTable;
  lPlan: TCronSchedulePlan;
begin
  lCopy := CronLanguageTable(clEnglish);
  lCopy.Texts[ctEveryDayAt] := 'Changed %0:s';
  lCopy.Weekdays[1] := 'Changed';
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('0 9 * * *');
    Assert.AreEqual('Changed 09:00', lPlan.DescribeWithTableForTests(lCopy), 'the copy is usable');
    Assert.AreEqual('Every day at 09:00', lPlan.Describe, 'plain Describe');
    Assert.AreEqual('Every day at 09:00', lPlan.Describe(clEnglish), 'Describe(clEnglish)');
    Assert.AreEqual('Every day at %0:s', CronLanguageTable(clEnglish).Texts[ctEveryDayAt], 'a new copy');
    Assert.AreEqual('Mon', CronLanguageTable(clEnglish).Weekdays[1], 'weekday name');
  finally
    lPlan.Free;
  end;
end;

procedure TTestCronDescribeLanguages.ActualExport_NeverTargetsFixtures;
var
  lRoot, lFixture, lGolden: string;
  lCorpus: TDescribeCorpus;
  lTexts: TArray<string>;
  lBefore, lAfter: TBytes;
  lRejected: Boolean;
begin
  lRoot := UniqueTempDir('maxCron-export-');
  lFixture := lRoot + PathDelim + 'describe';
  lGolden := lFixture + PathDelim + 'describe-en.txt';
  try
    Assert.IsTrue(ForceDirectories(lFixture + PathDelim + 'sub'), 'fixture copy');
    lBefore := TEncoding.UTF8.GetBytes('d001' + #9 + 'expected' + #10);
    WriteFileBytes(lGolden, lBefore);
    SetLength(lCorpus, 1);
    lCorpus[0].Id := 'd001';
    lTexts := TArray<string>.Create('actual');
    // An equivalent spelling of the fixture directory is rejected before anything is written.
    lRejected := False;
    try
      WriteActual(lFixture + PathDelim + 'sub' + PathDelim + '..', lFixture, 'en', lCorpus, lTexts);
    except
      on Exception do
        lRejected := True;
    end;
    Assert.IsTrue(lRejected, 'export into the fixture directory must fail');
    Assert.IsFalse(FileExists(lFixture + PathDelim + 'actual-en.txt'), 'no export file in the fixture directory');
    lAfter := ReadFileBytes(lGolden);
    Assert.AreEqual(TEncoding.UTF8.GetString(lBefore), TEncoding.UTF8.GetString(lAfter), 'golden unchanged');
    // A separate directory receives actual-<tag>.txt, never a describe-<tag>.txt golden name.
    WriteActual(lRoot, lFixture, 'en', lCorpus, lTexts);
    Assert.IsTrue(FileExists(lRoot + PathDelim + 'actual-en.txt'), 'export file written');
    Assert.IsFalse(FileExists(lRoot + PathDelim + 'describe-en.txt'), 'no golden name in the export directory');
  finally
    DeleteTestFile(lRoot + PathDelim + 'actual-en.txt');
    DeleteTestFile(lGolden);
    DeleteTestDir(lFixture + PathDelim + 'sub');
    DeleteTestDir(lFixture);
    DeleteTestDir(lRoot);
  end;
end;

// Creates <root>\describe\describe-en.txt (and an empty sub directory) as a disposable golden directory.
procedure CreateLinkFixture(out aRoot, aFixture, aGolden: string; out aBefore: TBytes);
begin
  aRoot := UniqueTempDir('maxCron-links-');
  aFixture := aRoot + PathDelim + 'describe';
  aGolden := aFixture + PathDelim + 'describe-en.txt';
  Assert.IsTrue(ForceDirectories(aFixture + PathDelim + 'sub'), 'fixture copy');
  aBefore := TEncoding.UTF8.GetBytes('d001' + #9 + 'expected' + #10);
  WriteFileBytes(aGolden, aBefore);
end;

procedure DeleteLinkFixture(const aRoot, aFixture, aGolden: string);
begin
  DeleteTestFile(aFixture + PathDelim + 'actual-en.txt');
  DeleteTestFile(aFixture + PathDelim + 'sub' + PathDelim + 'actual-en.txt');
  DeleteTestFile(aGolden);
  DeleteTestDir(aFixture + PathDelim + 'sub');
  DeleteTestDir(aFixture);
  DeleteTestDir(aRoot);
end;

// An existing actual file that is a hard link to a golden: the export replaces its own directory entry and the
// golden keeps its bytes.
procedure TTestCronDescribeLanguages.ActualExport_HardLinkKeepsGolden;
var
  lRoot, lFixture, lGolden, lExport, lLinked: string;
  lCorpus: TDescribeCorpus;
  lTexts, lLines: TArray<string>;
  lBefore: TBytes;
begin
  CreateLinkFixture(lRoot, lFixture, lGolden, lBefore);
  lExport := lRoot + PathDelim + 'export';
  lLinked := lExport + PathDelim + 'actual-en.txt';
  try
    Assert.IsTrue(ForceDirectories(lExport), 'export directory');
    SetLength(lCorpus, 1);
    lCorpus[0].Id := 'd001';
    lTexts := TArray<string>.Create('actual');
    Assert.IsTrue(TryCreateHardLink(lLinked, lGolden), 'hard link fixture');
    WriteActual(lExport, lFixture, 'en', lCorpus, lTexts);
    Assert.AreEqual(TEncoding.UTF8.GetString(lBefore), TEncoding.UTF8.GetString(ReadFileBytes(lGolden)),
      'golden unchanged after a hard-linked export file');
    lLines := ReadLines(lLinked);
    Assert.IsTrue((Length(lLines) = 1) and (lLines[0] = 'd001' + #9 + 'actual'), 'export file holds the new text');
  finally
    DeleteTestFile(lLinked);
    DeleteTestDir(lExport);
    DeleteLinkFixture(lRoot, lFixture, lGolden);
  end;
end;

// Directory links (a junction on Windows, a symbolic link elsewhere) to the fixture directory or into it are
// rejected under every spelling, and nothing is written there.
procedure TTestCronDescribeLanguages.ActualExport_DirectoryLinkRejected;
var
  lRoot, lFixture, lGolden, lLink, lInnerLink, lDir: string;
  lCorpus: TDescribeCorpus;
  lTexts: TArray<string>;
  lBefore: TBytes;
  lRejected: Boolean;
  i: Integer;
begin
  CreateLinkFixture(lRoot, lFixture, lGolden, lBefore);
  lLink := lRoot + PathDelim + 'link';
  lInnerLink := lRoot + PathDelim + 'inner';
  try
    SetLength(lCorpus, 1);
    lCorpus[0].Id := 'd001';
    lTexts := TArray<string>.Create('actual');
    Assert.IsTrue(TryCreateDirectoryLink(lLink, lFixture), 'directory link to the fixture directory');
    Assert.IsTrue(TryCreateDirectoryLink(lInnerLink, lFixture + PathDelim + 'sub'), 'directory link into the fixture');
    for i := 0 to 2 do
    begin
      case i of
        0:
          lDir := lLink;
        1:
          lDir := lLink + PathDelim + 'sub' + PathDelim + '..';
      else
        lDir := lInnerLink;
      end;
      lRejected := False;
      try
        WriteActual(lDir, lFixture, 'en', lCorpus, lTexts);
      except
        on Exception do
          lRejected := True;
      end;
      Assert.IsTrue(lRejected, 'export through ' + lDir + ' must fail');
      Assert.IsFalse(FileExists(lFixture + PathDelim + 'actual-en.txt'), 'no export file in the fixture directory');
      Assert.IsFalse(FileExists(lFixture + PathDelim + 'sub' + PathDelim + 'actual-en.txt'),
        'no export file inside the fixture directory');
      Assert.AreEqual(TEncoding.UTF8.GetString(lBefore), TEncoding.UTF8.GetString(ReadFileBytes(lGolden)),
        'golden unchanged after ' + lDir);
    end;
  finally
    DeleteDirectoryLink(lInnerLink);
    DeleteDirectoryLink(lLink);
    DeleteLinkFixture(lRoot, lFixture, lGolden);
  end;
end;

// The fixture reader and the export writer must work below a directory whose name is not ASCII.
procedure TTestCronDescribeLanguages.ReadLines_NonAsciiPath;
var
  lRoot, lFile: string;
  lCorpus: TDescribeCorpus;
  lTexts, lLines: TArray<string>;
begin
  lRoot := UniqueTempDir('maxCron-' + #$6E2C#$8A66 + '-');
  lFile := lRoot + PathDelim + 'actual-ja.txt';
  try
    SetLength(lCorpus, 2);
    lCorpus[0].Id := 'd001';
    lCorpus[1].Id := 'd002';
    lTexts := TArray<string>.Create('毎秒', 'Täglich um 09:00');
    WriteActual(lRoot, DataDir, 'ja', lCorpus, lTexts);
    lLines := ReadLines(lFile);
    Assert.IsTrue(Length(lLines) = 2, 'line count');
    Assert.AreEqual('d001' + #9 + '毎秒', lLines[0]);
    Assert.AreEqual('d002' + #9 + 'Täglich um 09:00', lLines[1]);
  finally
    DeleteTestFile(lFile);
    DeleteTestDir(lRoot);
  end;
end;

end.
