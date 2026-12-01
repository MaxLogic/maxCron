unit maxCron.Coordination.FileLock;
{$I maxCron.inc}
{$IF not (defined(MSWINDOWS) or defined(LINUX))}
  {$MESSAGE FATAL 'maxCron.Coordination.FileLock supports Windows and Linux only'}
{$IFEND}

interface

uses
  {$IFDEF FPC}SysUtils,{$ELSE}System.SysUtils,{$ENDIF}
  maxCron.Coordination;

type
  /// Coordinates processes on one host through OS locks in an absolute local folder path.
  /// The constructor raises EArgumentException for an empty or relative path and performs no I/O.
  TmaxCronFileRunCoordinator = class(TInterfacedObject, IMaxCronRunCoordinator)
  private
    fLockFolder: string;
  public
    constructor Create(const aLockFolder: string);
    function TryLock(const aKey: string): IMaxCronRunLock;
    property LockFolder: string read fLockFolder;
  end;

/// File name stem for aKey (tests and diagnostics).
function MaxCronRunKeyFileStem(const aKey: string): string;

implementation

{$IFDEF MSWINDOWS}
uses
  {$IFDEF FPC}Windows;{$ELSE}Winapi.Windows;{$ENDIF}
{$ELSE}
uses
  {$IFDEF FPC}
  BaseUnix, Unix;
  {$ELSE}
  Posix.Base, Posix.Errno, Posix.Fcntl, Posix.Stdio, Posix.Unistd;
  {$ENDIF}
{$ENDIF}

type
  TRunFileHandle = {$IFDEF MSWINDOWS}THandle{$ELSE}Integer{$ENDIF};

  TCronFileRunLock = class(TInterfacedObject, IMaxCronRunLock)
  private
    fHandle: TRunFileHandle;
    fStatePath: string;
    fTempPath: string;
    fEncodedKey: AnsiString;
  public
    constructor Create(aHandle: TRunFileHandle; const aStatePath: string; const aEncodedKey: AnsiString);
    destructor Destroy; override;
    function ReadState(out aState: TmaxCronRunState): TmaxCronRunStateRead;
    procedure WriteState(const aState: TmaxCronRunState);
  end;

const
  cStateHeader: AnsiString = 'maxCron-run-state 1';
  cKeyPrefix: AnsiString = 'key=';
  cStartedPrefix: AnsiString = 'started=';
  cCompletedPrefix: AnsiString = 'completed=';
  cCheckPrefix: AnsiString = 'check=';
  cPidPrefix: AnsiString = 'pid=';
  cMaxStateBytes = 4096;
  cMaxPrefixChars = 40;
  cFnvOffset: UInt64 = UInt64($CBF29CE484222325);
  cFnvPrime: UInt64 = $100000001B3;
  cChecksumDigits = 16;
  cHexUpper: AnsiString = '0123456789ABCDEF';
  cHexLower: string = '0123456789abcdef';
  cInvalidRunFile = {$IFDEF MSWINDOWS}INVALID_HANDLE_VALUE{$ELSE}-1{$ENDIF};
  cInvalidFolder = 'The run lock folder must be absolute: "%s"';
  cEmptyKey = 'The run key must not be empty';
  cIoError = '%s "%s": %s (OS error %d)';
  cInvalidState = 'Invalid run state for "%s"';
  cStateTooLarge = 'Run state for "%s" exceeds %d bytes';

{$IFDEF MSWINDOWS}
const
  cShareAll = FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE;
  cMissingFolder = ERROR_PATH_NOT_FOUND;
  cMissingFile = ERROR_FILE_NOT_FOUND;
  cShortWrite = ERROR_WRITE_FAULT;
  cLockOffset = $7FFFFFFF;
  cMoveRetryCount = 5;
  cMoveRetryDelayMs = 10;
{$ELSE}
const
  cCreateMode = 438; // 0666, restricted by the process umask.
  cLockExclusive = 2;
  cLockNonBlocking = 4;
  cLockUnlock = 8;
  {$IFDEF FPC}
  cCloseOnExec = BaseUnix.O_CLOEXEC;
  cInterrupted = ESysEINTR;
  cMissingFolder = ESysENOENT;
  cAlreadyExists = ESysEEXIST;
  cWouldBlock = ESysEWOULDBLOCK;
  cShortWrite = ESysEIO;
  {$ELSE}
  cCloseOnExec = $80000; // O_CLOEXEC on Linux.
  cInterrupted = EINTR;
  cMissingFolder = ENOENT;
  cAlreadyExists = EEXIST;
  cWouldBlock = EWOULDBLOCK;
  cShortWrite = EIO;
  {$ENDIF}
  cMissingFile = cMissingFolder;

{$IFNDEF FPC}
function flock(aFd, aOperation: Integer): Integer; cdecl; external libc name _PU + 'flock';
{$ENDIF}
{$ENDIF}

{$IFOPT Q+}{$DEFINE CRON_RESTORE_OVERFLOW_CHECKS}{$ENDIF}
{$IFOPT R+}{$DEFINE CRON_RESTORE_RANGE_CHECKS}{$ENDIF}
{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
function Fnv1aByte(aHash: UInt64; aByte: Byte): UInt64; inline;
begin
  Result := (aHash xor aByte) * cFnvPrime;
end;
{$IFDEF CRON_RESTORE_OVERFLOW_CHECKS}{$OVERFLOWCHECKS ON}{$UNDEF CRON_RESTORE_OVERFLOW_CHECKS}{$ENDIF}
{$IFDEF CRON_RESTORE_RANGE_CHECKS}{$RANGECHECKS ON}{$UNDEF CRON_RESTORE_RANGE_CHECKS}{$ENDIF}

function HashKey(const aKey: string): UInt64;
var
  lCode: Word;
  i: Integer;
begin
  Result := cFnvOffset;
  for i := 1 to Length(aKey) do
  begin
    lCode := Ord(aKey[i]);
    Result := Fnv1aByte(Result, Byte(lCode and $FF));
    Result := Fnv1aByte(Result, Byte(lCode shr 8));
  end;
end;

function StateChecksum(const aBytes: AnsiString; aCount: Integer): AnsiString;
var
  lHash: UInt64;
  i: Integer;
begin
  lHash := cFnvOffset;
  for i := 1 to aCount do
    lHash := Fnv1aByte(lHash, Byte(aBytes[i]));
  SetLength(Result, cChecksumDigits);
  for i := cChecksumDigits downto 1 do
  begin
    Result[i] := cHexUpper[Integer(lHash and $F) + 1];
    lHash := lHash shr 4;
  end;
end;

function MaxCronRunKeyFileStem(const aKey: string): string;
var
  lPrefixLength: Integer;
  lHash: UInt64;
  c: Char;
  i: Integer;
begin
  lPrefixLength := Length(aKey);
  if lPrefixLength > cMaxPrefixChars then
    lPrefixLength := cMaxPrefixChars;
  SetLength(Result, lPrefixLength + 17);
  for i := 1 to lPrefixLength do
  begin
    c := aKey[i];
    case c of
      'A'..'Z': Result[i] := Char(Ord(c) + Ord('a') - Ord('A'));
      'a'..'z', '0'..'9', '-', '_': Result[i] := c;
    else
      Result[i] := '_';
    end;
  end;

  Result[lPrefixLength + 1] := '-';
  lHash := HashKey(aKey);
  for i := Length(Result) downto lPrefixLength + 2 do
  begin
    Result[i] := cHexLower[Integer(lHash and $F) + 1];
    lHash := lHash shr 4;
  end;
end;

function EncodeKey(const aKey, aStatePath: string): AnsiString;
var
  lCode: Word;
  lSize, i: Integer;
begin
  // An encoded key larger than the entire state limit can never match readable state.
  if Length(aKey) > cMaxStateBytes then
    raise EMaxCronCoordinationError.CreateFmt(cStateTooLarge, [aStatePath, cMaxStateBytes]);

  SetLength(Result, Length(aKey) * 6);
  lSize := 0;
  for i := 1 to Length(aKey) do
  begin
    lCode := Ord(aKey[i]);
    if (lCode >= $21) and (lCode <= $7E) and (lCode <> Ord('%')) then
    begin
      Inc(lSize);
      Result[lSize] := AnsiChar(lCode);
    end else begin
      Result[lSize + 1] := '%';
      Result[lSize + 2] := 'u';
      Result[lSize + 3] := cHexUpper[(lCode shr 12) + 1];
      Result[lSize + 4] := cHexUpper[((lCode shr 8) and $F) + 1];
      Result[lSize + 5] := cHexUpper[((lCode shr 4) and $F) + 1];
      Result[lSize + 6] := cHexUpper[(lCode and $F) + 1];
      Inc(lSize, 6);
    end;
  end;
  SetLength(Result, lSize);
end;

function IsAbsoluteFolder(const aFolder: string): Boolean;
{$IFDEF MSWINDOWS}
var
  i: Integer;
{$ENDIF}
begin
  if (aFolder = '') or (Pos(#0, aFolder) <> 0) then
    Exit(False);
  {$IFDEF MSWINDOWS}
  if (Length(aFolder) >= 3) and CharInSet(aFolder[1], ['A'..'Z','a'..'z']) and
    (aFolder[2] = ':') and IsPathDelimiter(aFolder, 3) then
    Exit(True);

  // A UNC path has both a server and a share. Extended paths use the same prefix.
  if not (IsPathDelimiter(aFolder, 1) and IsPathDelimiter(aFolder, 2)) or
    IsPathDelimiter(aFolder, 3) then
    Exit(False);
  i := 3;
  while (i <= Length(aFolder)) and not IsPathDelimiter(aFolder, i) do
    Inc(i);
  Result := (i < Length(aFolder)) and not IsPathDelimiter(aFolder, i + 1);
  {$ELSE}
  Result := IsPathDelimiter(aFolder, 1);
  {$ENDIF}
end;

function LastFileError: Cardinal;
begin
  Result := {$IFDEF MSWINDOWS}GetLastError{$ELSEIF Defined(FPC)}Cardinal(fpGetErrno){$ELSE}Cardinal(errno){$IFEND};
end;

procedure RaiseFileError(const aOperation, aPath: string; aError: Cardinal);
begin
  raise EMaxCronCoordinationError.CreateFmt(cIoError,
    [aOperation, aPath, string(SysErrorMessage(aError)), aError]);
end;

function CloseRunFile(aHandle: TRunFileHandle): Boolean;
begin
  {$IFDEF MSWINDOWS}
  Result := CloseHandle(aHandle);
  {$ELSEIF Defined(FPC)}
  Result := fpClose(aHandle) = 0;
  {$ELSE}
  Result := Posix.Unistd.__close(aHandle) = 0;
  {$IFEND}
end;

{$IFDEF MSWINDOWS}

function OpenLockFile(const aPath: string; out aError: Cardinal): TRunFileHandle;
begin
  Result := CreateFileW(PWideChar(aPath), GENERIC_READ or GENERIC_WRITE, cShareAll, nil,
    OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if Result = cInvalidRunFile then
    aError := LastFileError
  else
    aError := 0;
end;

function TryAcquireRunLock(aHandle: TRunFileHandle; const aPath: string): Boolean;
var
  lOffset: TOverlapped;
  lError: Cardinal;
begin
  lOffset := Default(TOverlapped);
  lOffset.Offset := cLockOffset;
  if LockFileEx(aHandle, LOCKFILE_EXCLUSIVE_LOCK or LOCKFILE_FAIL_IMMEDIATELY, 0, 1, 0, lOffset) then
    Exit(True);
  lError := LastFileError;
  if (lError <> ERROR_LOCK_VIOLATION) and (lError <> ERROR_IO_PENDING) then
    RaiseFileError('LockFileEx', aPath, lError);
  Result := False;
end;

procedure ReleaseRunLock(aHandle: TRunFileHandle);
var
  lOffset: TOverlapped;
begin
  lOffset := Default(TOverlapped);
  lOffset.Offset := cLockOffset;
  // Closing the handle also releases the lock.
  UnlockFileEx(aHandle, 0, 1, 0, lOffset);
  CloseRunFile(aHandle);
end;

procedure WriteLockPid(aHandle: TRunFileHandle);
var
  lPid: AnsiString;
  lWritten: DWORD;
begin
  lPid := cPidPrefix + AnsiString(IntToStr(GetCurrentProcessId)) + #10;
  // A newly opened handle points at byte 0. PID text is diagnostic only.
  if SetEndOfFile(aHandle) then
    WriteFile(aHandle, lPid[1], DWORD(Length(lPid)), lWritten, nil);
end;

function OpenStateFile(const aPath: string; aForWrite: Boolean): TRunFileHandle;
var
  lError: Cardinal;
begin
  if not aForWrite then
    Exit(CreateFileW(PWideChar(aPath), GENERIC_READ, cShareAll, nil,
      OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0));

  Result := CreateFileW(PWideChar(aPath), GENERIC_WRITE, cShareAll, nil,
    CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if (Result <> cInvalidRunFile) or (LastFileError <> ERROR_USER_MAPPED_FILE) then
    Exit;

  // The key lock is held and this path is the unpublished temp file.
  // A mapped view can outlive the name even when Windows refuses to truncate it.
  if not DeleteFileW(PWideChar(aPath)) then
  begin
    lError := LastFileError;
    if lError <> cMissingFile then
      RaiseFileError('DeleteFileW', aPath, lError);
  end;
  Result := CreateFileW(PWideChar(aPath), GENERIC_WRITE, cShareAll, nil,
    CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0);
end;

function ReadStateChunk(aHandle: TRunFileHandle; aBuffer: PAnsiChar; aCount: Integer;
  const aPath: string): Integer;
var
  lRead: DWORD;
begin
  if not ReadFile(aHandle, aBuffer^, DWORD(aCount), lRead, nil) then
    RaiseFileError('ReadFile', aPath, LastFileError);
  Result := Integer(lRead);
end;

function WriteStateChunk(aHandle: TRunFileHandle; aBuffer: PAnsiChar; aCount: Integer;
  const aPath: string): Integer;
var
  lWritten: DWORD;
begin
  if not WriteFile(aHandle, aBuffer^, DWORD(aCount), lWritten, nil) then
    RaiseFileError('WriteFile', aPath, LastFileError);
  Result := Integer(lWritten);
end;

procedure FlushStateFile(aHandle: TRunFileHandle; const aPath: string);
begin
  if not FlushFileBuffers(aHandle) then
    RaiseFileError('FlushFileBuffers', aPath, LastFileError);
end;

procedure ReplaceStateFile(const aTempPath, aStatePath: string);
var
  i: Integer;
  lError: Cardinal;
begin
  for i := 0 to cMoveRetryCount do
  begin
    if MoveFileExW(PWideChar(aTempPath), PWideChar(aStatePath),
      MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
      Exit;
    lError := LastFileError;
    if (i = cMoveRetryCount) or ((lError <> ERROR_ACCESS_DENIED) and
      (lError <> ERROR_SHARING_VIOLATION)) then
      RaiseFileError('MoveFileExW', aStatePath, lError);
    Sleep(cMoveRetryDelayMs);
  end;
end;

{$ELSE}

function OpenLinuxFile(aPath: PAnsiChar; aFlags: Integer; out aError: Cardinal): TRunFileHandle;
begin
  repeat
    Result := {$IFDEF FPC}fpOpen(aPath, aFlags, cCreateMode){$ELSE}
      __open(aPath, aFlags, cCreateMode){$ENDIF};
    if Result <> cInvalidRunFile then
    begin
      aError := 0;
      Exit;
    end;
    aError := LastFileError;
  until aError <> cInterrupted;
end;

function OpenLockFile(const aPath: string; out aError: Cardinal): TRunFileHandle;
var
  lPath: UTF8String;
begin
  lPath := UTF8Encode(aPath);
  Result := OpenLinuxFile(PAnsiChar(lPath), O_RDWR or cCloseOnExec, aError);
  if (Result = cInvalidRunFile) and (aError = cMissingFile) then
  begin
    Result := OpenLinuxFile(PAnsiChar(lPath), O_RDWR or O_CREAT or O_EXCL or cCloseOnExec, aError);
    if (Result = cInvalidRunFile) and (aError = cAlreadyExists) then
      Result := OpenLinuxFile(PAnsiChar(lPath), O_RDWR or cCloseOnExec, aError);
  end;
end;

function TryAcquireRunLock(aHandle: TRunFileHandle; const aPath: string): Boolean;
var
  lError: Cardinal;
begin
  repeat
    if {$IFDEF FPC}fpFlock{$ELSE}flock{$ENDIF}(aHandle, cLockExclusive or cLockNonBlocking) = 0 then
      Exit(True);
    lError := LastFileError;
  until lError <> cInterrupted;
  // EWOULDBLOCK and EAGAIN are aliases on Linux.
  if lError <> cWouldBlock then
    RaiseFileError('flock', aPath, lError);
  Result := False;
end;

procedure ReleaseRunLock(aHandle: TRunFileHandle);
begin
  // Closing the descriptor also releases the lock.
  {$IFDEF FPC}fpFlock{$ELSE}flock{$ENDIF}(aHandle, cLockUnlock);
  CloseRunFile(aHandle);
end;

procedure WriteLockPid(aHandle: TRunFileHandle);
var
  lPid: AnsiString;
begin
  lPid := cPidPrefix + AnsiString(IntToStr({$IFDEF FPC}fpGetPid{$ELSE}getpid{$ENDIF})) + #10;
  // Best effort. The PID never participates in ownership or recovery.
  {$IFDEF FPC}
  if (fpFtruncate(aHandle, 0) = 0) and (fpLseek(aHandle, 0, SEEK_SET) = 0) then
    fpWrite(aHandle, PAnsiChar(lPid), Length(lPid));
  {$ELSE}
  if (ftruncate(aHandle, 0) = 0) and (lseek(aHandle, 0, SEEK_SET) = 0) then
    __write(aHandle, PAnsiChar(lPid), Length(lPid));
  {$ENDIF}
end;

function OpenStateFile(const aPath: string; aForWrite: Boolean): TRunFileHandle;
var
  lPath: UTF8String;
  lFlags: Integer;
  lError: Cardinal;
begin
  lPath := UTF8Encode(aPath);
  if aForWrite then
    lFlags := O_WRONLY or O_CREAT or O_TRUNC
  else
    lFlags := O_RDONLY;
  Result := OpenLinuxFile(PAnsiChar(lPath), lFlags or cCloseOnExec, lError);
  if (Result = cInvalidRunFile) and (aForWrite or (lError <> cMissingFile)) then
    RaiseFileError('open', aPath, lError);
end;

function ReadStateChunk(aHandle: TRunFileHandle; aBuffer: PAnsiChar; aCount: Integer;
  const aPath: string): Integer;
var
  lError: Cardinal;
begin
  repeat
    Result := Integer({$IFDEF FPC}fpRead{$ELSE}__read{$ENDIF}(aHandle, aBuffer, aCount));
    if Result >= 0 then
      Exit;
    lError := LastFileError;
  until lError <> cInterrupted;
  RaiseFileError('read', aPath, lError);
end;

function WriteStateChunk(aHandle: TRunFileHandle; aBuffer: PAnsiChar; aCount: Integer;
  const aPath: string): Integer;
var
  lError: Cardinal;
begin
  repeat
    Result := Integer({$IFDEF FPC}fpWrite{$ELSE}__write{$ENDIF}(aHandle, aBuffer, aCount));
    if Result >= 0 then
      Exit;
    lError := LastFileError;
  until lError <> cInterrupted;
  RaiseFileError('write', aPath, lError);
end;

procedure FlushStateFile(aHandle: TRunFileHandle; const aPath: string);
var
  lError: Cardinal;
begin
  repeat
    if {$IFDEF FPC}fpFsync{$ELSE}fsync{$ENDIF}(aHandle) = 0 then
      Exit;
    lError := LastFileError;
  until lError <> cInterrupted;
  RaiseFileError('fsync', aPath, lError);
end;

procedure ReplaceStateFile(const aTempPath, aStatePath: string);
var
  lTempPath, lStatePath: UTF8String;
begin
  lTempPath := UTF8Encode(aTempPath);
  lStatePath := UTF8Encode(aStatePath);
  if {$IFDEF FPC}fpRename{$ELSE}__rename{$ENDIF}(PAnsiChar(lTempPath), PAnsiChar(lStatePath)) <> 0 then
    RaiseFileError('rename', aStatePath, LastFileError);
end;

{$ENDIF}

function ReadStateLine(const aBytes: AnsiString; var aPos: Integer): AnsiString;
var
  lStart: Integer;
begin
  lStart := aPos;
  while (aPos <= Length(aBytes)) and (aBytes[aPos] <> #10) do
    Inc(aPos);
  Result := Copy(aBytes, lStart, aPos - lStart);
  Inc(aPos);
end;

function TryParseInstant(const aLine, aPrefix: AnsiString; out aInstant: Int64): Boolean;
var
  lFirstDigit, lDigit, i: Integer;
begin
  aInstant := 0;
  lFirstDigit := Length(aPrefix) + 1;
  if (Length(aLine) < lFirstDigit) or (Copy(aLine, 1, lFirstDigit - 1) <> aPrefix) or
    ((Length(aLine) > lFirstDigit) and (aLine[lFirstDigit] = '0')) then
    Exit(False);
  for i := lFirstDigit to Length(aLine) do
  begin
    lDigit := Ord(aLine[i]) - Ord('0');
    if (lDigit < 0) or (lDigit > 9) or (aInstant > (High(Int64) - lDigit) div 10) then
      Exit(False);
    aInstant := aInstant * 10 + lDigit;
  end;
  Result := True;
end;

function TryParseState(const aBytes, aEncodedKey: AnsiString; out aState: TmaxCronRunState): Boolean;
var
  lCheck, lLine: AnsiString;
  lPos, lBodyLength: Integer;
  lState: TmaxCronRunState;
begin
  if (Length(aBytes) = 0) or (aBytes[Length(aBytes)] <> #10) then
    Exit(False);
  lPos := 1;
  if ReadStateLine(aBytes, lPos) <> cStateHeader then
    Exit(False);
  if ReadStateLine(aBytes, lPos) <> cKeyPrefix + aEncodedKey then
    Exit(False);
  lLine := ReadStateLine(aBytes, lPos);
  if not TryParseInstant(lLine, cStartedPrefix, lState.StartedUtcUs) then
    Exit(False);
  lLine := ReadStateLine(aBytes, lPos);
  if not TryParseInstant(lLine, cCompletedPrefix, lState.CompletedUtcUs) or
    (lState.CompletedUtcUs > lState.StartedUtcUs) then
    Exit(False);

  lBodyLength := lPos - 1;
  lCheck := ReadStateLine(aBytes, lPos);
  if (lPos <> Length(aBytes) + 1) or
    (lCheck <> cCheckPrefix + StateChecksum(aBytes, lBodyLength)) then
    Exit(False);
  aState := lState;
  Result := True;
end;

constructor TCronFileRunLock.Create(aHandle: TRunFileHandle; const aStatePath: string;
  const aEncodedKey: AnsiString);
begin
  fHandle := cInvalidRunFile;
  inherited Create;
  fStatePath := aStatePath;
  fTempPath := aStatePath + '.tmp';
  fEncodedKey := aEncodedKey;
  fHandle := aHandle;
end;

destructor TCronFileRunLock.Destroy;
begin
  if fHandle <> cInvalidRunFile then
    ReleaseRunLock(fHandle);
  inherited;
end;

function TCronFileRunLock.ReadState(out aState: TmaxCronRunState): TmaxCronRunStateRead;
var
  lHandle: TRunFileHandle;
  lBytes: AnsiString;
  lUsed, lRead: Integer;
  {$IFDEF MSWINDOWS}
  lError: Cardinal;
  {$ENDIF}
begin
  aState := Default(TmaxCronRunState);
  lHandle := OpenStateFile(fStatePath, False);
  if lHandle = cInvalidRunFile then
  begin
    {$IFDEF MSWINDOWS}
    lError := LastFileError;
    if lError <> cMissingFile then
      RaiseFileError('CreateFileW', fStatePath, lError);
    {$ENDIF}
    Exit(srMissing);
  end;

  try
    // Read one extra byte to detect over-sized files without allocating based on file size.
    SetLength(lBytes, cMaxStateBytes + 1);
    lUsed := 0;
    repeat
      lRead := ReadStateChunk(lHandle, PAnsiChar(lBytes) + lUsed, Length(lBytes) - lUsed, fStatePath);
      Inc(lUsed, lRead);
    until (lRead = 0) or (lUsed = Length(lBytes));
  except
    CloseRunFile(lHandle);
    raise;
  end;
  if not CloseRunFile(lHandle) then
    RaiseFileError('close', fStatePath, LastFileError);
  if lUsed > cMaxStateBytes then
    Exit(srCorrupt);
  SetLength(lBytes, lUsed);
  if TryParseState(lBytes, fEncodedKey, aState) then
    Result := srValid
  else
    Result := srCorrupt;
end;

procedure TCronFileRunLock.WriteState(const aState: TmaxCronRunState);
var
  lBytes, lStarted, lCompleted: AnsiString;
  lHandle: TRunFileHandle;
  lOffset, lWritten: Integer;
begin
  if (aState.CompletedUtcUs < 0) or (aState.StartedUtcUs < aState.CompletedUtcUs) then
    raise EMaxCronCoordinationError.CreateFmt(cInvalidState, [fStatePath]);
  lStarted := AnsiString(IntToStr(aState.StartedUtcUs));
  lCompleted := AnsiString(IntToStr(aState.CompletedUtcUs));
  lBytes := cStateHeader + #10 + cKeyPrefix + fEncodedKey + #10 +
    cStartedPrefix + lStarted + #10 + cCompletedPrefix + lCompleted + #10;
  lBytes := lBytes + cCheckPrefix + StateChecksum(lBytes, Length(lBytes)) + #10;
  // A claim may start only if its completion can also fit the v1 format.
  if Length(lBytes) + Length(lStarted) - Length(lCompleted) > cMaxStateBytes then
    raise EMaxCronCoordinationError.CreateFmt(cStateTooLarge, [fStatePath, cMaxStateBytes]);

  lHandle := OpenStateFile(fTempPath, True);
  {$IFDEF MSWINDOWS}
  if lHandle = cInvalidRunFile then
    RaiseFileError('CreateFileW', fTempPath, LastFileError);
  {$ENDIF}
  try
    lOffset := 0;
    while lOffset < Length(lBytes) do
    begin
      lWritten := WriteStateChunk(lHandle, PAnsiChar(lBytes) + lOffset, Length(lBytes) - lOffset, fTempPath);
      if lWritten = 0 then
        RaiseFileError('write', fTempPath, cShortWrite);
      Inc(lOffset, lWritten);
    end;
    FlushStateFile(lHandle, fTempPath);
  except
    // Preserve the write or flush exception. Closing does not publish the temp.
    CloseRunFile(lHandle);
    raise;
  end;
  if not CloseRunFile(lHandle) then
    RaiseFileError('close', fTempPath, LastFileError);
  ReplaceStateFile(fTempPath, fStatePath);
end;

constructor TmaxCronFileRunCoordinator.Create(const aLockFolder: string);
begin
  inherited Create;
  if not IsAbsoluteFolder(aLockFolder) then
    raise EArgumentException.CreateFmt(cInvalidFolder, [aLockFolder]);
  fLockFolder := aLockFolder;
end;

function TmaxCronFileRunCoordinator.TryLock(const aKey: string): IMaxCronRunLock;
var
  lBasePath, lLockPath, lStatePath: string;
  lEncodedKey: AnsiString;
  lHandle: TRunFileHandle;
  lError: Cardinal;
begin
  if aKey = '' then
    raise EArgumentException.Create(cEmptyKey);
  lBasePath := IncludeTrailingPathDelimiter(fLockFolder) + MaxCronRunKeyFileStem(aKey);
  lLockPath := lBasePath + '.lock';
  lStatePath := lBasePath + '.state';
  lEncodedKey := EncodeKey(aKey, lStatePath);
  lHandle := OpenLockFile(lLockPath, lError);
  if (lHandle = cInvalidRunFile) and (lError = cMissingFolder) then
  begin
    // Another process can create the folder concurrently. The retry gives the authoritative error.
    ForceDirectories(fLockFolder);
    lHandle := OpenLockFile(lLockPath, lError);
  end;
  if lHandle = cInvalidRunFile then
    RaiseFileError({$IFDEF MSWINDOWS}'CreateFileW'{$ELSE}'open'{$ENDIF}, lLockPath, lError);
  try
    if not TryAcquireRunLock(lHandle, lLockPath) then
      Exit(nil);
    WriteLockPid(lHandle);
    Result := TCronFileRunLock.Create(lHandle, lStatePath, lEncodedKey);
    lHandle := cInvalidRunFile; // Ownership passed to Result.
  finally
    if lHandle <> cInvalidRunFile then
      CloseRunFile(lHandle);
  end;
end;

end.
