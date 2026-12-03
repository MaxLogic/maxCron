unit TestChildProcess;
{$I maxCron.inc}

interface

const
  cChildMaxLifeMs = 120000;
  cChildPollMs = 5;
  cAckTimeoutMs = 30000;

type
  TTestChildCommands = class
  private
    fSequence: Integer;
  protected
    fDirectory: string;
    fExitCode: Integer;
    function TryExited: Boolean; virtual;
    function Diagnostic: string;
  public
    constructor Create(const aDirectory: string);
    function NextCommandPath: string;
    function Send(const aCommand: string): Integer;
    function AwaitAck(aSequence: Integer; aTimeoutMs: UInt64 = cAckTimeoutMs): string;
    function Request(const aCommand: string): string;
  end;

  TTestChildProcess = class(TTestChildCommands)
  private
    fHandle: NativeUInt;
    fProcessId: Cardinal;
    fScopeOwnsLifetime: Boolean;
    {$IFDEF MSWINDOWS}
    fJob: NativeUInt;
    fInJob: Boolean;
    {$ELSE}
    fHasGroup, fRestoreSubreaper: Boolean;
    {$ENDIF}
    procedure Launch(const aMode, aLockFolder: string; aSentinel: NativeUInt;
      aInheritScope, aReapDescendants: Boolean);
    function WaitUntilExited(aTimeoutMs: UInt64): Boolean;
    procedure TerminateScope;
    procedure DrainScope;
    procedure Stop;
  protected
    function TryExited: Boolean; override;
  public
    destructor Destroy; override;
    procedure Start(const aMode, aLockFolder: string; aReapDescendants: Boolean = False);
    procedure StartInParentScope(const aMode, aLockFolder: string; aSentinel: NativeUInt);
    procedure LeaveToParentScope;
    function ObserveDescendant(const aDirectory: string; const aProcessId: Cardinal): TTestChildProcess;
    procedure VerifyDescendantLaunchIdentity(const aDescendant: TTestChildProcess;
      const aLaunchIdentity: NativeUInt);
    function WaitForExit: Integer;
    procedure Terminate;
    property ProcessId: Cardinal read fProcessId;
    property LaunchIdentity: NativeUInt read fHandle;
  end;

function TestChildPath(const aDirectory, aName: string): string;
function TestChildClockMs: UInt64;
procedure RemoveTestChildDirectory(const aPath: string);
function TestChildProcessExists(aProcessId: Cardinal): Boolean;
procedure PublishChildAck(const aDirectory: string; aSequence: Integer; const aPayload: string);
function ReadChildCommand(const aDirectory: string; aSequence: Integer; out aCommand: string): Boolean;
procedure WriteChildLog(const aDirectory, aLine: string);

implementation

uses
  {$IFDEF FPC}
  Classes, SysUtils,
  {$ELSE}
  System.Classes, System.Diagnostics, System.SysUtils,
  {$ENDIF}
  {$IFDEF MSWINDOWS}
    {$IFDEF FPC}JwaWinNT, Windows;{$ELSE}Winapi.Windows;{$ENDIF}
  {$ELSEIF Defined(FPC)}
  BaseUnix;
  {$ELSE}
  Posix.Base, Posix.Errno, Posix.Signal, Posix.Stdio, Posix.SysWait;
  {$IFEND}

const
  cChildRunning = -1;
  cExitGraceMs = 1000;
  {$IFDEF MSWINDOWS}
  cChildKilledExit = 137;
  cDirectoryReleaseGraceMs = 250;
  cBasicAccounting = 1;
  cExtendedLimits = 9;
  {$ENDIF}
  {$IFDEF LINUX}
  cChildExecFailed = 127;
  cSetChildSubreaper = 36;
  cGetChildSubreaper = 37;
  cChildExited = 1; // CLD_EXITED
  {$IFDEF FPC}
  cWaitPid = 1; // P_PID
  cWaitExited = 4; // WEXITED
  cWaitNoReap = $01000000; // WNOWAIT
  {$ENDIF}
  {$ENDIF}

var
  gExecutable: string;
  {$IFNDEF FPC}
  gClock: TStopwatch;
  {$ENDIF}

{$IFDEF MSWINDOWS}
type
  TChildJobAccounting = record
    TotalUserTime, TotalKernelTime, ThisPeriodTotalUserTime, ThisPeriodTotalKernelTime: Int64;
    TotalPageFaultCount, TotalProcesses, ActiveProcesses, TotalTerminatedProcesses: DWORD;
  end;

function ChildCreateJob(aAttributes, aName: Pointer): THandle; stdcall;
  external 'kernel32.dll' name 'CreateJobObjectW';
function ChildAssignJob(aJob, aProcess: THandle): BOOL; stdcall;
  external 'kernel32.dll' name 'AssignProcessToJobObject';
function ChildSetJob(aJob: THandle; aInfoClass: Integer; aInfo: Pointer;
  aLength: DWORD): BOOL; stdcall;
  external 'kernel32.dll' name 'SetInformationJobObject';
function ChildQueryJob(aJob: THandle; aInfoClass: Integer; aInfo: Pointer;
  aLength: DWORD; aReturnLength: Pointer): BOOL; stdcall;
  external 'kernel32.dll' name 'QueryInformationJobObject';
function ChildIsInJob(aProcess, aJob: THandle; out aInJob: BOOL): BOOL; stdcall;
  external 'kernel32.dll' name 'IsProcessInJob';
function ChildGetProcessId(aProcess: THandle): DWORD; stdcall;
  external 'kernel32.dll' name 'GetProcessId';
function ChildTerminateJob(aJob: THandle; aExitCode: DWORD): BOOL; stdcall;
  external 'kernel32.dll' name 'TerminateJobObject';
{$ELSE}
function ChildPrctl(aOption: Integer; aArg2, aArg3, aArg4, aArg5: NativeUInt): Integer; cdecl;
  external {$IFDEF FPC}'c' name 'prctl'{$ELSE}libc name _PU + 'prctl'{$ENDIF};
function SetChildGroup(aPid, aGroup: Integer): Integer; cdecl;
  external {$IFDEF FPC}'c' name 'setpgid'{$ELSE}libc name _PU + 'setpgid'{$ENDIF};
function GetChildGroup(aPid: Integer): Integer; cdecl;
  external {$IFDEF FPC}'c' name 'getpgid'{$ELSE}libc name _PU + 'getpgid'{$ENDIF};
function ForkChild: Integer; cdecl;
  external {$IFDEF FPC}'c' name 'fork'{$ELSE}libc name _PU + 'fork'{$ENDIF};
function ExecChild(aPath: PAnsiChar; aArgv: PPAnsiChar): Integer; cdecl;
  external {$IFDEF FPC}'c' name 'execv'{$ELSE}libc name _PU + 'execv'{$ENDIF};
function ChangeChildDirectory(aPath: PAnsiChar): Integer; cdecl;
  external {$IFDEF FPC}'c' name 'chdir'{$ELSE}libc name _PU + 'chdir'{$ENDIF};
procedure ExitChild(aCode: Integer); cdecl;
  external {$IFDEF FPC}'c' name '_exit'{$ELSE}libc name _PU + '_exit'{$ENDIF};
function KillChild(aPid, aSignal: Integer): Integer; cdecl;
  external {$IFDEF FPC}'c' name 'kill'{$ELSE}libc name _PU + 'kill'{$ENDIF};
function WaitChild(aPid: Integer; aStatus: PInteger; aOptions: Integer): Integer; cdecl;
  external {$IFDEF FPC}'c' name 'waitpid'{$ELSE}libc name _PU + 'waitpid'{$ENDIF};
{$IFDEF FPC}
function ChildWaitId(aIdType, aId: Integer; aInfo: PSigInfo; aOptions: Integer): Integer; cdecl;
  external 'c' name 'waitid';
{$ENDIF}
function ChildErrno: PInteger; cdecl;
  external {$IFDEF FPC}'c' name '__errno_location'{$ELSE}libc name _PU + '__errno_location'{$ENDIF};
{$ENDIF}

function TestChildPath(const aDirectory, aName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(aDirectory) + aName;
end;

function TestChildClockMs: UInt64;
begin
  Result := {$IFDEF FPC}GetTickCount64{$ELSE}UInt64(gClock.ElapsedMilliseconds){$ENDIF};
end;

procedure RemoveTestChildDirectory(const aPath: string);
{$IFDEF MSWINDOWS}
var
  lDeadline: UInt64;
  lError: DWORD;
begin
  lDeadline := TestChildClockMs + cDirectoryReleaseGraceMs;
  repeat
    if RemoveDirectoryW(PWideChar(aPath)) then
      Exit;
    lError := GetLastError;
    // Antivirus or indexing can briefly hold the directory after child exit.
    if (lError <> ERROR_SHARING_VIOLATION) or (TestChildClockMs >= lDeadline) then
      RaiseLastOSError(lError);
    Sleep(cChildPollMs);
  until False;
end;
{$ELSE}
begin
  if not RemoveDir(aPath) then
    RaiseLastOSError;
end;
{$ENDIF}

procedure WriteChildText(const aPath, aText: string; aAppend: Boolean);
var
  lStream: TFileStream;
  lBytes: UTF8String;
begin
  lBytes := UTF8Encode(aText);
  if aAppend and FileExists(aPath) then
    lStream := TFileStream.Create(aPath, fmOpenWrite or fmShareDenyWrite)
  else
    lStream := TFileStream.Create(aPath, fmCreate);
  try
    lStream.Position := lStream.Size;
    lStream.WriteBuffer(lBytes[1], Length(lBytes));
  finally
    lStream.Free;
  end;
end;

function ReadChildText(const aPath: string): string;
var
  lStream: TStream;
  lBytes: UTF8String;
  {$IFDEF MSWINDOWS}
  lFile: THandle;
  {$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  // The renamed file can become visible while the publisher still has a delete handle.
  lFile := CreateFileW(PWideChar(aPath), GENERIC_READ,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil, OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL, 0);
  if lFile = INVALID_HANDLE_VALUE then
    RaiseLastOSError;
  try
    lStream := THandleStream.Create(lFile);
  {$ELSE}
  lStream := TFileStream.Create(aPath, fmOpenRead or fmShareDenyNone);
  {$ENDIF}
    try
      SetLength(lBytes, lStream.Size);
      if lBytes <> '' then
        lStream.ReadBuffer(lBytes[1], Length(lBytes));
      Result := UTF8ToString(lBytes);
    finally
      lStream.Free;
    end;
  {$IFDEF MSWINDOWS}
  finally
    CloseHandle(lFile);
  end;
  {$ENDIF}
end;

procedure PublishLine(const aPath, aLine: string);
var
  lTemp: string;
begin
  lTemp := ChangeFileExt(aPath, '.tmp');
  WriteChildText(lTemp, aLine + #10, False);
  if not RenameFile(lTemp, aPath) then
    RaiseLastOSError;
end;

function TestChildProcessExists(aProcessId: Cardinal): Boolean;
{$IFDEF MSWINDOWS}
var
  lProcess: THandle;
begin
  lProcess := OpenProcess(SYNCHRONIZE, False, aProcessId);
  if lProcess = 0 then
  begin
    if GetLastError <> ERROR_INVALID_PARAMETER then
      RaiseLastOSError;
    Exit(False);
  end;
  try
    case WaitForSingleObject(lProcess, 0) of
      WAIT_OBJECT_0: Result := False;
      WAIT_TIMEOUT: Result := True;
    else
      RaiseLastOSError;
      Result := False;
    end;
  finally
    CloseHandle(lProcess);
  end;
end;
{$ELSE}
begin
  Result := KillChild(Integer(aProcessId), 0) = 0;
  if not Result and (ChildErrno^ <> {$IFDEF FPC}ESysESRCH{$ELSE}ESRCH{$ENDIF}) then
    RaiseLastOSError(ChildErrno^);
end;
{$ENDIF}

procedure WriteChildLog(const aDirectory, aLine: string);
begin
  WriteChildText(TestChildPath(aDirectory, 'out.log'), aLine + #10, True);
end;

procedure PublishChildAck(const aDirectory: string; aSequence: Integer; const aPayload: string);
var
  lNumber, lLine: string;
begin
  lNumber := IntToStr(aSequence);
  lLine := 'ok ' + lNumber + ' ' + aPayload;
  WriteChildLog(aDirectory, lLine);
  PublishLine(TestChildPath(aDirectory, 'ack-' + lNumber + '.txt'), lLine);
end;

function ReadChildCommand(const aDirectory: string; aSequence: Integer; out aCommand: string): Boolean;
var
  lPath: string;
begin
  lPath := TestChildPath(aDirectory, 'cmd-' + IntToStr(aSequence) + '.txt');
  Result := FileExists(lPath);
  if Result then
  begin
    aCommand := ReadChildText(lPath);
    if (aCommand = '') or (aCommand[Length(aCommand)] <> #10) then
      raise Exception.Create('Incomplete child command: ' + lPath);
    SetLength(aCommand, Length(aCommand) - 1);
  end;
end;

constructor TTestChildCommands.Create(const aDirectory: string);
begin
  inherited Create;
  fDirectory := aDirectory;
  fExitCode := cChildRunning;
end;

function TTestChildCommands.TryExited: Boolean;
begin
  Result := False;
end;

destructor TTestChildProcess.Destroy;
begin
  try
    if not fScopeOwnsLifetime then
    begin
      try
        Stop;
      finally
        DrainScope;
      end;
    end;
  finally
    {$IFDEF MSWINDOWS}
    if fHandle <> 0 then
      CloseHandle(THandle(fHandle));
    if fJob <> 0 then
      CloseHandle(THandle(fJob));
    {$ELSE}
    if fRestoreSubreaper and (ChildPrctl(cSetChildSubreaper, 0, 0, 0, 0) <> 0) then
      RaiseLastOSError(ChildErrno^);
    {$ENDIF}
    inherited Destroy;
  end;
end;

procedure TTestChildProcess.Start(const aMode, aLockFolder: string; aReapDescendants: Boolean);
begin
  Launch(aMode, aLockFolder, 0, False, aReapDescendants);
end;

procedure TTestChildProcess.StartInParentScope(const aMode, aLockFolder: string; aSentinel: NativeUInt);
begin
  // The holder is already in the scope. Its sleeper inherits that membership.
  // After launch, test children never change session or process group.
  Launch(aMode, aLockFolder, aSentinel, True, False);
end;

procedure TTestChildProcess.Launch(const aMode, aLockFolder: string; aSentinel: NativeUInt;
  aInheritScope, aReapDescendants: Boolean);
{$IFDEF MSWINDOWS}
var
  lStartup: TStartupInfoW;
  lProcess: TProcessInformation;
  lLimits: TJobObjectExtendedLimitInformation;
  lCommand: string;
  lFlags: DWORD;
begin
  lFlags := CREATE_NO_WINDOW;
  if not aInheritScope then
  begin
    fJob := NativeUInt(ChildCreateJob(nil, nil));
    if fJob = 0 then
      RaiseLastOSError;
    lLimits := Default(TJobObjectExtendedLimitInformation);
    lLimits.BasicLimitInformation.LimitFlags := JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if not ChildSetJob(THandle(fJob), cExtendedLimits, @lLimits, SizeOf(lLimits)) then
      RaiseLastOSError;
    lFlags := lFlags or CREATE_SUSPENDED;
  end;
  lStartup := Default(TStartupInfoW);
  lStartup.cb := SizeOf(lStartup);
  lCommand := '"' + gExecutable + '" ' + aMode + ' --dir "' + fDirectory +
    '" --lock "' + aLockFolder + '" --max-life-ms ' + IntToStr(cChildMaxLifeMs);
  if aSentinel <> 0 then
    lCommand := lCommand + ' --sentinel-handle ' + UIntToStr(aSentinel);
  UniqueString(lCommand);
  if not CreateProcessW(PWideChar(gExecutable), PWideChar(lCommand), nil, nil,
    False, lFlags, nil, PWideChar(fDirectory), lStartup, lProcess) then
    RaiseLastOSError;
  fHandle := NativeUInt(lProcess.hProcess);
  fProcessId := lProcess.dwProcessId;
  try
    if not aInheritScope then
    begin
      if not ChildAssignJob(THandle(fJob), lProcess.hProcess) then
        RaiseLastOSError;
      fInJob := True;
      if ResumeThread(lProcess.hThread) = DWORD(-1) then
        RaiseLastOSError;
    end;
  finally
    CloseHandle(lProcess.hThread);
  end;
end;
{$ELSE}
var
  lArgs: array[0..10] of UTF8String;
  lArgv: array[0..11] of PAnsiChar;
  lDirectory: UTF8String;
  lCount, lPid, lSubreaper, i: Integer;

  procedure Add(const aArgument: string);
  begin
    lArgs[lCount] := UTF8Encode(aArgument);
    lArgv[lCount] := PAnsiChar(lArgs[lCount]);
    Inc(lCount);
  end;

begin
  if aSentinel <> 0 then
    raise Exception.Create('A sentinel handle requires Windows');
  lCount := 0;
  if GetEnvironmentVariable('MAXCRON_TEST_QEMU') <> '' then
  begin
    Add(GetEnvironmentVariable('MAXCRON_TEST_QEMU'));
    Add('-L');
    Add(GetEnvironmentVariable('MAXCRON_TEST_QEMU_SYSROOT'));
    if lArgs[2] = '' then
      raise Exception.Create('MAXCRON_TEST_QEMU_SYSROOT is required with MAXCRON_TEST_QEMU');
  end;
  Add(gExecutable);
  Add(aMode);
  Add('--dir');
  Add(fDirectory);
  Add('--lock');
  Add(aLockFolder);
  Add('--max-life-ms');
  Add(IntToStr(cChildMaxLifeMs));
  lArgv[lCount] := nil;
  lDirectory := UTF8Encode(fDirectory);
  if aReapDescendants then
  begin
    // A killed holder's child reparents here, so this runner can wait for it.
    if ChildPrctl(cGetChildSubreaper, NativeUInt(@lSubreaper), 0, 0, 0) <> 0 then
      RaiseLastOSError(ChildErrno^);
    if lSubreaper = 0 then
    begin
      if ChildPrctl(cSetChildSubreaper, 1, 0, 0, 0) <> 0 then
        RaiseLastOSError(ChildErrno^);
      fRestoreSubreaper := True;
    end;
  end;
  lPid := ForkChild;
  if lPid < 0 then
    RaiseLastOSError(ChildErrno^);
  if lPid = 0 then
  begin
    // No RTL or managed-string operations in the forked child before exec.
    if not aInheritScope and (SetChildGroup(0, 0) <> 0) then
      ExitChild(cChildExecFailed);
    i := ChangeChildDirectory(PAnsiChar(lDirectory));
    if i = 0 then
      ExecChild(lArgv[0], @lArgv[0]);
    ExitChild(cChildExecFailed);
  end;
  fHandle := NativeUInt(lPid);
  fProcessId := Cardinal(lPid);
  if not aInheritScope then
  begin
    // Win the fork/exec race from either side. EACCES means the child
    // successfully crossed exec after setting its group in the fork branch.
    if (SetChildGroup(lPid, lPid) <> 0) and
      (ChildErrno^ <> {$IFDEF FPC}ESysEACCES{$ELSE}EACCES{$ENDIF}) then
      RaiseLastOSError(ChildErrno^);
    fHasGroup := True;
  end;
end;
{$ENDIF}

procedure TTestChildProcess.LeaveToParentScope;
begin
  // The fixture now owns cleanup. Keep the launch identity available for
  // exit observation while the holder is alive.
  fScopeOwnsLifetime := True;
end;

function TTestChildProcess.ObserveDescendant(const aDirectory: string;
  const aProcessId: Cardinal): TTestChildProcess;
{$IFDEF MSWINDOWS}
var
  lHandle: THandle;
  lInJob: BOOL;
{$ENDIF}
begin
  if (aProcessId = 0) or (aProcessId = fProcessId) then
    raise Exception.Create('Expected a descendant process ID');
  Result := TTestChildProcess.Create(aDirectory);
  Result.fScopeOwnsLifetime := True;
  try
    {$IFDEF MSWINDOWS}
    lHandle := OpenProcess(SYNCHRONIZE or PROCESS_QUERY_INFORMATION, False, aProcessId);
    if lHandle = 0 then
      RaiseLastOSError;
    Result.fHandle := NativeUInt(lHandle);
    if not ChildIsInJob(lHandle, THandle(fJob), lInJob) then
      RaiseLastOSError;
    if not lInJob then
      raise Exception.Create('Descendant process handle is outside its launch job');
    {$ELSE}
    // The fixture can wait on the verified child PID after the holder exits.
    if (aProcessId > Cardinal(High(Integer))) or
      (GetChildGroup(Integer(aProcessId)) <> Integer(fHandle)) then
      raise Exception.Create('Descendant PID is outside its launch group');
    Result.fHandle := aProcessId;
    {$ENDIF}
    Result.fProcessId := aProcessId;
  except
    Result.Free;
    raise;
  end;
end;

procedure TTestChildProcess.VerifyDescendantLaunchIdentity(const aDescendant: TTestChildProcess;
  const aLaunchIdentity: NativeUInt);
{$IFDEF MSWINDOWS}
var
  lHandle: THandle;
  lProcessId: Cardinal;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  if not DuplicateHandle(THandle(fHandle), THandle(aLaunchIdentity), GetCurrentProcess,
    @lHandle, PROCESS_QUERY_INFORMATION, False, 0) then
    RaiseLastOSError;
  try
    lProcessId := ChildGetProcessId(lHandle);
    if lProcessId = 0 then
      RaiseLastOSError;
    if lProcessId <> aDescendant.ProcessId then
      raise Exception.Create('Reported launch identity does not match the sleeper process');
  finally
    CloseHandle(lHandle);
  end;
  {$ELSE}
  if aLaunchIdentity <> aDescendant.ProcessId then
    raise Exception.Create('Reported launch identity does not match the sleeper process');
  {$ENDIF}
end;

function TTestChildProcess.TryExited: Boolean;
{$IFDEF MSWINDOWS}
var
  lCode: DWORD;
begin
  if fHandle = 0 then
    Exit(False);
  case WaitForSingleObject(THandle(fHandle), 0) of
    WAIT_TIMEOUT: Exit(False);
    WAIT_OBJECT_0:
      begin
        if not GetExitCodeProcess(THandle(fHandle), lCode) then
          RaiseLastOSError;
        fExitCode := Integer(lCode);
        Result := True;
      end;
  else
    RaiseLastOSError;
    Result := False;
  end;
end;
{$ELSE}
var
  lInfo: {$IFDEF FPC}TSigInfo{$ELSE}siginfo_t{$ENDIF};
  lCode, lStatus: Integer;
begin
  if fExitCode <> cChildRunning then
    Exit(True);
  if fHandle = 0 then
    Exit(False);
  // Keep the leader's PID reserved until after the last group signal. A
  // reaped leader and its last exiting member could otherwise free the PGID.
  lInfo := Default({$IFDEF FPC}TSigInfo{$ELSE}siginfo_t{$ENDIF});
  repeat
    {$IFDEF FPC}
    lCode := ChildWaitId(cWaitPid, Integer(fHandle), @lInfo, WNOHANG or cWaitExited or cWaitNoReap);
    {$ELSE}
    lCode := waitid(P_PID, Integer(fHandle), @lInfo, WNOHANG or WEXITED or WNOWAIT);
    {$ENDIF}
  until (lCode <> -1) or (ChildErrno^ <> {$IFDEF FPC}ESysEINTR{$ELSE}EINTR{$ENDIF});
  if lCode = -1 then
    RaiseLastOSError(ChildErrno^);
  {$IFDEF FPC}
  Result := lInfo._sifields._sigchld._pid <> 0;
  lStatus := lInfo._sifields._sigchld._status;
  {$ELSE}
  Result := lInfo._sifields._sigchld.si_pid <> 0;
  lStatus := lInfo._sifields._sigchld.si_status;
  {$ENDIF}
  if Result then
  begin
    fExitCode := lStatus;
    if lInfo.si_code <> cChildExited then
      Inc(fExitCode, 128);
  end;
end;
{$ENDIF}

function TTestChildCommands.Diagnostic: string;
var
  lPath: string;
begin
  lPath := TestChildPath(fDirectory, 'out.log');
  Result := fDirectory;
  try
    if FileExists(lPath) then
      Result := Result + sLineBreak + ReadChildText(lPath);
  except
    on E: Exception do
      Result := Result + sLineBreak + 'Could not read child log: ' + E.Message;
  end;
end;

function TTestChildCommands.NextCommandPath: string;
begin
  Result := TestChildPath(fDirectory, 'cmd-' + IntToStr(fSequence + 1) + '.txt');
end;

function TTestChildCommands.Send(const aCommand: string): Integer;
begin
  Result := fSequence + 1;
  PublishLine(NextCommandPath, aCommand);
  fSequence := Result;
end;

function TTestChildCommands.AwaitAck(aSequence: Integer; aTimeoutMs: UInt64): string;
var
  lDeadline: UInt64;
  lPath, lPrefix: string;
  lExited: Boolean;
begin
  lDeadline := TestChildClockMs + aTimeoutMs;
  lPath := TestChildPath(fDirectory, 'ack-' + IntToStr(aSequence) + '.txt');
  lPrefix := 'ok ' + IntToStr(aSequence) + ' ';
  repeat
    lExited := TryExited;
    if FileExists(lPath) then
    begin
      Result := ReadChildText(lPath);
      if (Copy(Result, 1, Length(lPrefix)) <> lPrefix) or
        (Result[Length(Result)] <> #10) then
        raise Exception.Create('Malformed child acknowledgment: ' + Diagnostic);
      Result := Copy(Result, Length(lPrefix) + 1, Length(Result) - Length(lPrefix) - 1);
      Exit;
    end;
    if lExited then
      raise Exception.CreateFmt('Child exited (%d) before acknowledgment %d: %s',
        [fExitCode, aSequence, Diagnostic]);
    if TestChildClockMs >= lDeadline then
      raise Exception.CreateFmt('Timed out waiting for child acknowledgment %d: %s',
        [aSequence, Diagnostic]);
    Sleep(cChildPollMs);
  until False;
end;

function TTestChildCommands.Request(const aCommand: string): string;
begin
  Result := AwaitAck(Send(aCommand));
end;

function TTestChildProcess.WaitUntilExited(aTimeoutMs: UInt64): Boolean;
var
  lDeadline: UInt64;
begin
  lDeadline := TestChildClockMs + aTimeoutMs;
  repeat
    if TryExited then
      Exit(True);
    if TestChildClockMs >= lDeadline then
      Exit(False);
    Sleep(cChildPollMs);
  until False;
end;

function TTestChildProcess.WaitForExit: Integer;
begin
  if not WaitUntilExited(cAckTimeoutMs) then
    raise Exception.Create('Timed out waiting for child exit: ' + Diagnostic);
  Result := fExitCode;
end;

procedure TTestChildProcess.Stop;
begin
  if (fHandle = 0) or TryExited then
    Exit;
  try
    Send('exit');
  except
    // A failed publication leaves cleanup to the scope rather than the command.
    TerminateScope;
    Exit;
  end;
  if not WaitUntilExited(cExitGraceMs) then
    TerminateScope;
end;

procedure TTestChildProcess.TerminateScope;
{$IFDEF MSWINDOWS}
var
  lInfo: TChildJobAccounting;
begin
  if not fInJob then
  begin
    // Roll back a launch failure before assignment, or a failed in-job launch
    // in the holder. This handle was obtained directly from CreateProcess.
    Terminate;
    Exit;
  end;
  if not ChildQueryJob(THandle(fJob), cBasicAccounting, @lInfo, SizeOf(lInfo), nil) then
    RaiseLastOSError;
  if (lInfo.ActiveProcesses <> 0) and not ChildTerminateJob(THandle(fJob), cChildKilledExit) then
    RaiseLastOSError;
end;
{$ELSE}
begin
  if not fHasGroup then
  begin
    Terminate;
    Exit;
  end;
  if (KillChild(-Integer(fHandle), SIGKILL) <> 0) and
    (ChildErrno^ <> {$IFDEF FPC}ESysESRCH{$ELSE}ESRCH{$ENDIF}) then
    RaiseLastOSError(ChildErrno^);
end;
{$ENDIF}

procedure TTestChildProcess.DrainScope;
var
  lDeadline: UInt64;
  {$IFDEF MSWINDOWS}
  lInfo: TChildJobAccounting;
  {$ELSE}
  lStatus, lCode: Integer;
  {$ENDIF}
begin
  if fHandle = 0 then
    Exit;
  if not TryExited then
  begin
    TerminateScope;
    WaitForExit;
  end;
  // The root cannot race this signal by starting another child. Its exit has
  // been observed and, on Linux, its unreaped PID still pins the group.
  TerminateScope;
  {$IFDEF LINUX}
  repeat
    lCode := WaitChild(Integer(fHandle), @lStatus, WNOHANG);
  until (lCode <> -1) or (ChildErrno^ <> {$IFDEF FPC}ESysEINTR{$ELSE}EINTR{$ENDIF});
  if lCode <> Integer(fHandle) then
    raise Exception.Create('Could not reap the exited child: ' + Diagnostic);
  fHandle := 0;
  if not fHasGroup then
    Exit;
  {$ELSE}
  if not fInJob then
    Exit;
  {$ENDIF}

  lDeadline := TestChildClockMs + cAckTimeoutMs;
  repeat
    {$IFDEF MSWINDOWS}
    if not ChildQueryJob(THandle(fJob), cBasicAccounting, @lInfo, SizeOf(lInfo), nil) then
      RaiseLastOSError;
    if lInfo.ActiveProcesses = 0 then
      Exit;
    {$ELSE}
    // The kernel selects adopted descendants in this group during cleanup.
    // There are no further signals after reaping.
    lCode := WaitChild(-Integer(fProcessId), @lStatus, WNOHANG);
    if lCode = -1 then
      case ChildErrno^ of
        {$IFDEF FPC}ESysECHILD{$ELSE}ECHILD{$ENDIF}: Exit;
        {$IFDEF FPC}ESysEINTR{$ELSE}EINTR{$ENDIF}: Continue;
      else
        RaiseLastOSError(ChildErrno^);
      end;
    if lCode > 0 then
      Continue;
    {$ENDIF}
    if TestChildClockMs >= lDeadline then
      raise Exception.Create('Timed out waiting for child descendants to exit: ' + Diagnostic);
    Sleep(cChildPollMs);
  until False;
end;

procedure TTestChildProcess.Terminate;
{$IFDEF MSWINDOWS}
var
  lError: DWORD;
{$ENDIF}
begin
  if fScopeOwnsLifetime then
    raise Exception.Create('Process termination belongs to the fixture scope');
  if (fHandle = 0) or TryExited then
    Exit;
  {$IFDEF MSWINDOWS}
  if not TerminateProcess(THandle(fHandle), cChildKilledExit) then
  begin
    lError := GetLastError;
    // An exiting process can reject termination before its handle is signaled.
    if (lError = ERROR_ACCESS_DENIED) and WaitUntilExited(cAckTimeoutMs) then
      Exit;
    RaiseLastOSError(lError);
  end;
  {$ELSE}
  if KillChild(Integer(fHandle), SIGKILL) <> 0 then
  begin
    if TryExited then
      Exit;
    RaiseLastOSError(ChildErrno^);
  end;
  {$ENDIF}
  WaitForExit;
end;

initialization
  gExecutable := ExpandFileName(ParamStr(0));
  {$IFNDEF FPC}
  gClock := TStopwatch.StartNew;
  {$ENDIF}
end.

