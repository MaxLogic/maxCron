unit maxCron.Store.Json;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}SysUtils,{$ELSE}System.SysUtils,{$ENDIF}
  maxCron;

type
  EMaxCronJsonStoreError = class(Exception);

  {$IFDEF MAXCRON_TESTS}
  TMaxCronJsonBeforePublish = procedure(const aTempPath, aFileName: string);

threadvar
  gMaxCronJsonBeforePublish: TMaxCronJsonBeforePublish;
  {$ENDIF}

/// The parent directory must exist. TryLoad returns False for a missing file.
/// Malformed or unsupported documents and file I/O failures raise EMaxCronJsonStoreError.
function CreateMaxCronJsonScheduleStore(const aFileName: string): IMaxCronScheduleStore;

implementation

uses
  {$IFDEF FPC}
  Classes, fpjson, jsonparser, jsonscanner,
  {$ELSE}
  System.Classes, System.Generics.Collections, System.Generics.Defaults, System.JSON,
  {$ENDIF}
  {$IFDEF MSWINDOWS}
    {$IFDEF FPC}Windows,{$ELSE}Winapi.Windows,{$ENDIF}
  {$ELSE}
    {$IFDEF FPC}BaseUnix, Unix,{$ELSE}Posix.Base, Posix.Errno, Posix.Fcntl, Posix.Stdio, Posix.Unistd,{$ENDIF}
  {$ENDIF}
  maxCron.Internal.Text;

type
  TJsonNode = {$IFDEF FPC}TJSONData{$ELSE}TJSONValue{$ENDIF};
  TScheduleFileHandle = {$IFDEF MSWINDOWS}THandle{$ELSE}Integer{$ENDIF};

  // Each object is owned by the document. The location is used in schema errors.
  TScheduleJsonObject = record
    fObject: TJSONObject;
    fLocation: string;
    procedure Bind(aNode: TJsonNode; const aLocation: string);
    procedure Invalid(const aReason: string);
    procedure InvalidField(const aName: string);
    function Value(const aName: string): TJsonNode;
    procedure PutText(const aName, aValue: string);
    procedure PutInteger(const aName: string; aValue: Integer);
    procedure PutBoolean(const aName: string; aValue: Boolean);
    procedure PutBinary64(const aName: string; const aValue);
    procedure PutSignedArray(const aName: string; const aValues: TArray<Int64>);
    function ReadText(const aName: string; aRequired: Boolean = False): string;
    function ReadInteger(const aName: string; aMin, aMax: Integer; aRequired: Boolean = False): Integer;
    function ReadBoolean(const aName: string): Boolean;
    function ReadSigned(const aName: string): Int64;
    function ReadUnsigned(const aName: string; aMax: UInt64): UInt64;
    procedure ReadBinary64(const aName: string; out aValue);
    function ReadSignedArray(const aName: string; const aMin, aMax: Int64): TArray<Int64>;
  end;

  TmaxCronJsonScheduleStore = class(TInterfacedObject, IMaxCronScheduleStore)
  private
    fFileName: string;
  public
    constructor Create(const aFileName: string);
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

const
  cVersion = 1;
  cVersionDetachedJournal = 2;
  cMaxDetachedDueUtcMs = High(Int64) div 1000;
  cMaxJsonDepth = 256;
  cInvalidFile = {$IFDEF MSWINDOWS}INVALID_HANDLE_VALUE{$ELSE}-1{$ENDIF};
  cReadChunkSize = 65536;
  {$IFDEF MSWINDOWS}
  cShareAll = FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE;
  cMissingFile = ERROR_FILE_NOT_FOUND;
  cMissingFolder = ERROR_PATH_NOT_FOUND;
  cShortWrite = ERROR_WRITE_FAULT;
  cMoveRetryCount = 5;
  cMoveRetryDelayMs = 10;
  {$ELSE}
  cCreateMode = 384; // 0600, restricted further by the process umask.
    {$IFDEF FPC}
  cCloseOnExec = BaseUnix.O_CLOEXEC;
  cInterrupted = ESysEINTR;
  cMissingFile = ESysENOENT;
  cShortWrite = ESysEIO;
    {$ELSE}
  cCloseOnExec = $80000; // O_CLOEXEC on Linux.
  cInterrupted = EINTR;
  cMissingFile = ENOENT;
  cShortWrite = EIO;
    {$ENDIF}
  {$ENDIF}

resourcestring
  rsIoError = '%s "%s": %s (OS error %d)';
  rsInvalidJson = 'Invalid schedule JSON in %s: %s';
  rsInvalidField = 'missing or invalid "%s"';
  rsExpectedObject = 'expected an object';
  {$IFNDEF FPC}
  rsDuplicateMember = 'duplicate object member "%s"';
  {$ENDIF}
  rsExpectedEvents = 'expected an "events" array';
  rsInvalidDocument = 'could not parse the UTF-8 document';
  rsUnsupportedVersion = 'unsupported version %d';
  rsInvalidPath = 'The schedule file name must not be empty or contain a NUL character';
  rsTempIdError = 'CreateGUID for "%s" failed (status %d)';
  rsFileTooLarge = 'Schedule file "%s" exceeds the JSON parser size limit';
  rsRowLocation = '"%s", event %d';

function FormatText(const aPattern: string; const aArgs: array of const): string;
begin
  Result := {$IFDEF FPC}UnicodeFormat{$ELSE}Format{$ENDIF}(aPattern, aArgs);
end;

function StoreError(const aPattern: string; const aArgs: array of const): EMaxCronJsonStoreError;
{$IFDEF FPC}
var
  lEncoded: UTF8String;
  lMessage: AnsiString;
{$ENDIF}
begin
  {$IFDEF FPC}
  // FPC's Exception.Message is AnsiString. Keep its actual code page UTF-8.
  lEncoded := UTF8Encode(FormatText(aPattern, aArgs));
  SetString(lMessage, PAnsiChar(lEncoded), Length(lEncoded));
  SetCodePage(RawByteString(lMessage), CP_UTF8, False);
  Result := EMaxCronJsonStoreError.Create(lMessage);
  {$ELSE}
  Result := EMaxCronJsonStoreError.CreateFmt(aPattern, aArgs);
  {$ENDIF}
end;

procedure RaiseIoError(const aOperation, aPath: string; aError: Cardinal);
begin
  raise StoreError(string(rsIoError), [aOperation, aPath, SysErrorMessage(aError), aError]);
end;

function LastFileError: Cardinal;
begin
  {$IFDEF MSWINDOWS}
  Result := GetLastError;
  {$ELSE}
    {$IFDEF FPC}Result := Cardinal(fpGetErrNo);{$ELSE}Result := Cardinal(errno);{$ENDIF}
  {$ENDIF}
end;

function ScheduleParent(const aFileName: string): string;
{$IFNDEF MSWINDOWS}
var
  i: Integer;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  Result := ExtractFilePath(aFileName);
  {$ELSE}
  // Only "/" separates components on Linux. Keep link/.. for the kernel.
  i := Length(aFileName);
  while (i > 0) and (aFileName[i] <> '/') do
    Dec(i);
  Result := Copy(aFileName, 1, i);
  {$ENDIF}
end;

{$IFDEF MSWINDOWS}
function OpenFile(const aPath: string; aCreate: Boolean; out aError: Cardinal): TScheduleFileHandle;
begin
  if aCreate then
    Result := CreateFileW(PWideChar(aPath), GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_DELETE, nil,
      CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0)
  else
    Result := CreateFileW(PWideChar(aPath), GENERIC_READ, cShareAll, nil, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
  if Result = cInvalidFile then
    aError := LastFileError
  else
    aError := 0;
end;

function CloseFile(aHandle: TScheduleFileHandle): Boolean;
begin
  Result := CloseHandle(aHandle);
end;

function ReadChunk(aHandle: TScheduleFileHandle; aBuffer: Pointer; aCount: Integer; const aPath: string): Integer;
var
  lCount: DWORD;
begin
  if not ReadFile(aHandle, aBuffer^, DWORD(aCount), lCount, nil) then
    RaiseIoError('ReadFile', aPath, LastFileError);
  Result := Integer(lCount);
end;

function WriteChunk(aHandle: TScheduleFileHandle; aBuffer: Pointer; aCount: Integer; const aPath: string): Integer;
var
  lCount: DWORD;
begin
  if not WriteFile(aHandle, aBuffer^, DWORD(aCount), lCount, nil) then
    RaiseIoError('WriteFile', aPath, LastFileError);
  Result := Integer(lCount);
end;

procedure FlushFile(aHandle: TScheduleFileHandle; const aPath: string);
begin
  if not FlushFileBuffers(aHandle) then
    RaiseIoError('FlushFileBuffers', aPath, LastFileError);
end;

procedure PublishFile(const aTempPath, aPath: string);
var
  i: Integer;
  lError: Cardinal;
begin
  for i := 0 to cMoveRetryCount do
  begin
    if MoveFileExW(PWideChar(aTempPath), PWideChar(aPath),
      MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
      Exit;
    lError := LastFileError;
    if (i = cMoveRetryCount) or ((lError <> ERROR_ACCESS_DENIED) and (lError <> ERROR_SHARING_VIOLATION) and
      (lError <> ERROR_LOCK_VIOLATION) and (lError <> ERROR_USER_MAPPED_FILE)) then
      RaiseIoError('MoveFileExW', aPath, lError);
    Sleep(cMoveRetryDelayMs);
  end;
end;
{$ELSE}
function OpenLinuxFile(const aPath: string; aFlags: Integer; out aError: Cardinal): TScheduleFileHandle;
var
  lPath: UTF8String;
begin
  lPath := UTF8Encode(aPath);
  repeat
    Result := {$IFDEF FPC}fpOpen{$ELSE}open{$ENDIF}(PAnsiChar(lPath), aFlags or cCloseOnExec, cCreateMode);
    if Result <> cInvalidFile then
    begin
      aError := 0;
      Exit;
    end;
    aError := LastFileError;
  until aError <> cInterrupted;
end;

function OpenFile(const aPath: string; aCreate: Boolean; out aError: Cardinal): TScheduleFileHandle;
begin
  if aCreate then
    Result := OpenLinuxFile(aPath, O_WRONLY or O_CREAT or O_EXCL, aError)
  else
    Result := OpenLinuxFile(aPath, O_RDONLY, aError);
end;

function CloseFile(aHandle: TScheduleFileHandle): Boolean;
begin
  // Linux releases the descriptor even when close reports EINTR.
  Result := {$IFDEF FPC}fpClose{$ELSE}Posix.Unistd.__close{$ENDIF}(aHandle) = 0;
end;

function ReadChunk(aHandle: TScheduleFileHandle; aBuffer: Pointer; aCount: Integer; const aPath: string): Integer;
var
  lError: Cardinal;
begin
  repeat
    Result := Integer({$IFDEF FPC}fpRead{$ELSE}__read{$ENDIF}(aHandle, aBuffer, aCount));
    if Result >= 0 then
      Exit;
    lError := LastFileError;
  until lError <> cInterrupted;
  RaiseIoError('read', aPath, lError);
end;

function WriteChunk(aHandle: TScheduleFileHandle; aBuffer: Pointer; aCount: Integer; const aPath: string): Integer;
var
  lError: Cardinal;
begin
  repeat
    Result := Integer({$IFDEF FPC}fpWrite{$ELSE}__write{$ENDIF}(aHandle, aBuffer, aCount));
    if Result >= 0 then
      Exit;
    lError := LastFileError;
  until lError <> cInterrupted;
  RaiseIoError('write', aPath, lError);
end;

procedure FlushFile(aHandle: TScheduleFileHandle; const aPath: string);
var
  lError: Cardinal;
begin
  repeat
    if {$IFDEF FPC}fpFsync{$ELSE}fsync{$ENDIF}(aHandle) = 0 then
      Exit;
    lError := LastFileError;
  until lError <> cInterrupted;
  RaiseIoError('fsync', aPath, lError);
end;

procedure PublishFile(const aTempPath, aPath: string);
var
  lFolder: string;
  lTempPath, lPath: UTF8String;
  lDirHandle: TScheduleFileHandle;
  lError: Cardinal;
begin
  lFolder := ScheduleParent(aPath);
  // Retain the trailing separator so open requires a directory.
  lDirHandle := OpenLinuxFile(lFolder, O_RDONLY, lError);
  if lDirHandle = cInvalidFile then
    RaiseIoError('open', lFolder, lError);
  try
    lTempPath := UTF8Encode(aTempPath);
    lPath := UTF8Encode(aPath);
    if {$IFDEF FPC}fpRename{$ELSE}__rename{$ENDIF}(PAnsiChar(lTempPath), PAnsiChar(lPath)) <> 0 then
      RaiseIoError('rename', aPath, LastFileError);
    FlushFile(lDirHandle, lFolder);
  finally
    CloseFile(lDirHandle);
  end;
end;
{$ENDIF}

function TryReadSchedule(const aPath: string; out aBytes: UTF8String): Boolean;
var
  lHandle: TScheduleFileHandle;
  lError: Cardinal;
  lBuffer: TBytes;
  lData: TMemoryStream;
  lRead: Integer;
begin
  lHandle := OpenFile(aPath, False, lError);
  if lHandle = cInvalidFile then
  begin
    if (lError = cMissingFile) {$IFDEF MSWINDOWS}or (lError = cMissingFolder){$ENDIF} then
      Exit(False);
    RaiseIoError({$IFDEF MSWINDOWS}'CreateFileW'{$ELSE}'open'{$ENDIF}, aPath, lError);
  end;
  try
    lData := TMemoryStream.Create;
    try
      SetLength(lBuffer, cReadChunkSize);
      repeat
        lRead := ReadChunk(lHandle, Pointer(lBuffer), Length(lBuffer), aPath);
        if lData.Size > High(Integer) - lRead then
          raise StoreError(string(rsFileTooLarge), [aPath]);
        lData.WriteBuffer(lBuffer[0], lRead);
      until lRead = 0;
      SetString(aBytes, PAnsiChar(lData.Memory), Integer(lData.Size));
    finally
      lData.Free;
    end;
  finally
    CloseFile(lHandle);
  end;
  Result := True;
end;

procedure WriteSchedule(const aPath: string; const aBytes: UTF8String);
var
  lTempPath: string;
  lId: TGUID;
  lStatus, lOffset, lWritten: Integer;
  lHandle: TScheduleFileHandle;
  lError: Cardinal;
begin
  lStatus := CreateGUID(lId);
  if lStatus <> 0 then
    raise StoreError(string(rsTempIdError), [aPath, lStatus]);

  // A unique, exclusively created sibling avoids both concurrent writers and stale mapped temps.
  lTempPath := ScheduleParent(aPath) + '.maxcron-' + string(GUIDToString(lId)) + '.tmp';
  lHandle := OpenFile(lTempPath, True, lError);
  if lHandle = cInvalidFile then
    RaiseIoError({$IFDEF MSWINDOWS}'CreateFileW'{$ELSE}'open'{$ENDIF}, lTempPath, lError);
  try
    try
      lOffset := 0;
      while lOffset < Length(aBytes) do
      begin
        lWritten := WriteChunk(lHandle, PAnsiChar(aBytes) + lOffset, Length(aBytes) - lOffset, lTempPath);
        if lWritten = 0 then
          RaiseIoError('write', lTempPath, cShortWrite);
        Inc(lOffset, lWritten);
      end;
      FlushFile(lHandle, lTempPath);
    except
      // Preserve the write or flush error. A closed temp is still unpublished.
      CloseFile(lHandle);
      raise;
    end;
    if not CloseFile(lHandle) then
      RaiseIoError('close', lTempPath, LastFileError);
    {$IFDEF MAXCRON_TESTS}
    if Assigned(gMaxCronJsonBeforePublish) then
      gMaxCronJsonBeforePublish(lTempPath, aPath);
    {$ENDIF}
    PublishFile(lTempPath, aPath);
  except
    // A mapped or locked temp can outlive a failed cleanup. Future saves use a different name.
    {$IFDEF FPC}SysUtils{$ELSE}System.SysUtils{$ENDIF}.DeleteFile(lTempPath);
    raise;
  end;
end;

function JsonText(aValue: TJsonNode): string;
begin
  Result := aValue.{$IFDEF FPC}AsUnicodeString{$ELSE}Value{$ENDIF};
end;

procedure TScheduleJsonObject.Bind(aNode: TJsonNode; const aLocation: string);
begin
  fLocation := aLocation;
  if not (aNode is TJSONObject) then
    Invalid(string(rsExpectedObject));
  fObject := TJSONObject(aNode);
end;

procedure TScheduleJsonObject.Invalid(const aReason: string);
begin
  raise StoreError(string(rsInvalidJson), [fLocation, aReason]);
end;

procedure TScheduleJsonObject.InvalidField(const aName: string);
begin
  Invalid(FormatText(string(rsInvalidField), [aName]));
end;

function TScheduleJsonObject.Value(const aName: string): TJsonNode;
begin
  {$IFDEF FPC}
  Result := fObject.Find(UTF8Encode(aName));
  {$ELSE}
  Result := fObject.GetValue(aName);
  {$ENDIF}
end;

procedure TScheduleJsonObject.PutText(const aName, aValue: string);
begin
  {$IFDEF FPC}
  fObject.Add(UTF8Encode(aName), UTF8Encode(aValue));
  {$ELSE}
  fObject.AddPair(aName, TJSONString.Create(aValue));
  {$ENDIF}
end;

procedure TScheduleJsonObject.PutInteger(const aName: string; aValue: Integer);
begin
  {$IFDEF FPC}
  fObject.Add(UTF8Encode(aName), aValue);
  {$ELSE}
  fObject.AddPair(aName, TJSONNumber.Create(aValue));
  {$ENDIF}
end;

procedure TScheduleJsonObject.PutBoolean(const aName: string; aValue: Boolean);
begin
  {$IFDEF FPC}
  fObject.Add(UTF8Encode(aName), aValue);
  {$ELSE}
  fObject.AddPair(aName, TJSONBool.Create(aValue));
  {$ENDIF}
end;

procedure TScheduleJsonObject.PutBinary64(const aName: string; const aValue);
var
  lBits: Int64;
begin
  // TDateTime and Double both use binary64. Write the signed bit image as decimal text.
  Move(aValue, lBits, SizeOf(lBits));
  PutText(aName, CronIntToStr(lBits));
end;

procedure TScheduleJsonObject.PutSignedArray(const aName: string; const aValues: TArray<Int64>);
var
  i: Integer;
  lArray: TJSONArray;
  lItem: TJSONString;
  {$IFNDEF FPC}
  lKey: TJSONString;
  lPair: TJSONPair;
  {$ENDIF}
begin
  lArray := TJSONArray.Create;
  try
    for i := 0 to High(aValues) do
    begin
      lItem := TJSONString.Create({$IFDEF FPC}UTF8Encode({$ENDIF}CronIntToStr(aValues[i]){$IFDEF FPC}){$ENDIF});
      try
        lArray.{$IFDEF FPC}Add{$ELSE}AddElement{$ENDIF}(lItem);
      except
        lItem.Free;
        raise;
      end;
    end;
    {$IFDEF FPC}
    fObject.Add(UTF8Encode(aName), lArray);
    {$ELSE}
    lKey := TJSONString.Create(aName);
    try
      lPair := TJSONPair.Create(lKey, lArray);
    except
      lKey.Free;
      raise;
    end;
    // TJSONPair now owns lKey and lArray; AddPair frees lPair on insertion failure.
    lArray := nil;
    fObject.AddPair(lPair);
    {$ENDIF}
  except
    lArray.Free;
    raise;
  end;
end;

function TScheduleJsonObject.ReadText(const aName: string; aRequired: Boolean): string;
var
  lValue: TJsonNode;
begin
  lValue := Value(aName);
  if (lValue = nil) and not aRequired then
    Exit('');
  if not (lValue is TJSONString) or (lValue is TJSONNumber) then
    InvalidField(aName);
  Result := JsonText(lValue);
end;

function TScheduleJsonObject.ReadInteger(const aName: string; aMin, aMax: Integer; aRequired: Boolean): Integer;
var
  lValue: TJsonNode;
  lText: string;
begin
  lValue := Value(aName);
  if (lValue = nil) and not aRequired then
    Exit(0);
  if not (lValue is TJSONNumber) {$IFDEF FPC}or (lValue is TJSONFloatNumber){$ENDIF} then
    InvalidField(aName);
  lText := JsonText(lValue);
  // FPC represents JSON -0 as 0. Both readers accept it as integer zero.
  if lText = '-0' then
    lText := '0';
  if not TryStrToInt({$IFDEF FPC}AnsiString(lText){$ELSE}lText{$ENDIF}, Result) or (CronIntToStr(Result) <> lText) or (Result < aMin) or (Result > aMax) then
    InvalidField(aName);
end;

function TScheduleJsonObject.ReadBoolean(const aName: string): Boolean;
var
  lValue: TJsonNode;
begin
  lValue := Value(aName);
  if lValue = nil then
    Exit(False);
  if not (lValue is {$IFDEF FPC}TJSONBoolean{$ELSE}TJSONBool{$ENDIF}) then
    InvalidField(aName);
  {$IFDEF FPC}Result := lValue.AsBoolean;{$ELSE}Result := TJSONBool(lValue).AsBoolean;{$ENDIF}
end;

function TScheduleJsonObject.ReadSigned(const aName: string): Int64;
var
  lText: string;
begin
  if Value(aName) = nil then
    Exit(0);
  lText := ReadText(aName, True);
  if not TryStrToInt64({$IFDEF FPC}AnsiString(lText){$ELSE}lText{$ENDIF}, Result) or (CronIntToStr(Result) <> lText) then
    InvalidField(aName);
end;

function TScheduleJsonObject.ReadUnsigned(const aName: string; aMax: UInt64): UInt64;
var
  lText: string;
begin
  if Value(aName) = nil then
    Exit(0);
  lText := ReadText(aName, True);
  if not TryStrToUInt64({$IFDEF FPC}AnsiString(lText){$ELSE}lText{$ENDIF}, Result) or
    (CronUIntToStr(Result) <> lText) or (Result > aMax) then
    InvalidField(aName);
end;

procedure TScheduleJsonObject.ReadBinary64(const aName: string; out aValue);
begin
  PInt64(@aValue)^ := ReadSigned(aName);
end;

function TScheduleJsonObject.ReadSignedArray(const aName: string; const aMin, aMax: Int64): TArray<Int64>;
var
  lValue, lItem: TJsonNode;
  lArray: TJSONArray;
  lText: string;
  lNumber: Int64;
  i: Integer;
begin
  Result := nil;
  lValue := Value(aName);
  if lValue = nil then
    Exit;
  if not (lValue is TJSONArray) then
    InvalidField(aName);
  lArray := TJSONArray(lValue);
  SetLength(Result, lArray.Count);
  for i := 0 to lArray.Count - 1 do
  begin
    lItem := lArray.Items[i];
    if not (lItem is TJSONString) or (lItem is TJSONNumber) then
      InvalidField(aName);
    lText := JsonText(lItem);
    if not TryStrToInt64({$IFDEF FPC}AnsiString(lText){$ELSE}lText{$ENDIF}, lNumber) or
      (CronIntToStr(lNumber) <> lText) or (lNumber < aMin) or (lNumber > aMax) then
      InvalidField(aName);
    Result[i] := lNumber;
  end;
end;

procedure WriteEvent(const aObject: TScheduleJsonObject; const aEvent: TMaxCronPersistedEvent;
  const aVersion: Integer);
begin
  aObject.PutText('Name', aEvent.Name);
  aObject.PutText('EventPlan', aEvent.EventPlan);
  aObject.PutBoolean('Enabled', aEvent.Enabled);
  aObject.PutInteger('InvokeMode', Ord(aEvent.InvokeMode));
  aObject.PutInteger('OverlapMode', Ord(aEvent.OverlapMode));
  aObject.PutInteger('DayMatchMode', Ord(aEvent.DayMatchMode));
  aObject.PutInteger('Dialect', Ord(aEvent.Dialect));
  aObject.PutInteger('MisfirePolicy', Ord(aEvent.MisfirePolicy));
  aObject.PutText('TimeZoneId', aEvent.TimeZoneId);
  aObject.PutInteger('DstSpringPolicy', Ord(aEvent.DstSpringPolicy));
  aObject.PutInteger('DstFallPolicy', Ord(aEvent.DstFallPolicy));
  aObject.PutBoolean('WeekdaysOnly', aEvent.WeekdaysOnly);
  aObject.PutText('ExcludedDatesCsv', aEvent.ExcludedDatesCsv);
  aObject.PutBinary64('BlackoutStartTime', aEvent.BlackoutStartTime);
  aObject.PutBinary64('BlackoutEndTime', aEvent.BlackoutEndTime);
  aObject.PutBinary64('ValidFrom', aEvent.ValidFrom);
  aObject.PutBinary64('ValidTo', aEvent.ValidTo);
  aObject.PutInteger('Tag', aEvent.Tag);
  aObject.PutText('NumOfExecutionsPerformed', CronUIntToStr(aEvent.NumOfExecutionsPerformed));
  aObject.PutBinary64('LastExecution', aEvent.LastExecution);
  aObject.PutBinary64('NextSchedule', aEvent.NextSchedule);
  aObject.PutBoolean('NextScheduleNeedsResolve', aEvent.NextScheduleNeedsResolve);
  aObject.PutInteger('RetryMaxAttempts', aEvent.RetryMaxAttempts);
  aObject.PutText('RetryInitialDelayMs', CronUIntToStr(aEvent.RetryInitialDelayMs));
  aObject.PutBinary64('RetryBackoffMultiplier', aEvent.RetryBackoffMultiplier);
  aObject.PutText('RetryMaxDelayMs', CronUIntToStr(aEvent.RetryMaxDelayMs));
  aObject.PutBinary64('CompletedThrough', aEvent.CompletedThrough);
  aObject.PutBoolean('Paused', aEvent.Paused);
  aObject.PutText('PausedRemainingMs', CronIntToStr(aEvent.PausedRemainingMs));
  aObject.PutInteger('Scope', Ord(aEvent.Scope));
  aObject.PutInteger('CrashPolicy', Ord(aEvent.CrashPolicy));
  aObject.PutText('HolidayCalendarId', aEvent.HolidayCalendarId);
  aObject.PutText('ExceptPlan', aEvent.ExceptPlan);
  if (aVersion >= cVersionDetachedJournal) and (aEvent.DetachedIntervalJournalVersion > 0) then
  begin
    aObject.PutInteger('DetachedIntervalJournalVersion', aEvent.DetachedIntervalJournalVersion);
    aObject.PutSignedArray('DetachedIntervalDueUtcMs', aEvent.DetachedIntervalDueUtcMs);
  end;
end;

procedure ReadEvent(const aObject: TScheduleJsonObject; const aVersion: Integer;
  out aEvent: TMaxCronPersistedEvent);
begin
  aEvent.Name := aObject.ReadText('Name', True);
  aEvent.EventPlan := aObject.ReadText('EventPlan', True);
  aEvent.Enabled := aObject.ReadBoolean('Enabled');
  aEvent.InvokeMode := TmaxCronInvokeMode(aObject.ReadInteger('InvokeMode', Ord(Low(TmaxCronInvokeMode)), Ord(High(TmaxCronInvokeMode))));
  aEvent.OverlapMode := TmaxCronOverlapMode(aObject.ReadInteger('OverlapMode', Ord(Low(TmaxCronOverlapMode)), Ord(High(TmaxCronOverlapMode))));
  aEvent.DayMatchMode := TmaxCronDayMatchMode(aObject.ReadInteger('DayMatchMode', Ord(Low(TmaxCronDayMatchMode)), Ord(High(TmaxCronDayMatchMode))));
  aEvent.Dialect := TmaxCronDialect(aObject.ReadInteger('Dialect', Ord(Low(TmaxCronDialect)), Ord(High(TmaxCronDialect))));
  aEvent.MisfirePolicy := TmaxCronMisfirePolicy(aObject.ReadInteger('MisfirePolicy', Ord(Low(TmaxCronMisfirePolicy)), Ord(High(TmaxCronMisfirePolicy))));
  aEvent.TimeZoneId := aObject.ReadText('TimeZoneId');
  aEvent.DstSpringPolicy := TmaxCronDstSpringPolicy(aObject.ReadInteger('DstSpringPolicy', Ord(Low(TmaxCronDstSpringPolicy)), Ord(High(TmaxCronDstSpringPolicy))));
  aEvent.DstFallPolicy := TmaxCronDstFallPolicy(aObject.ReadInteger('DstFallPolicy', Ord(Low(TmaxCronDstFallPolicy)), Ord(High(TmaxCronDstFallPolicy))));
  aEvent.WeekdaysOnly := aObject.ReadBoolean('WeekdaysOnly');
  aEvent.ExcludedDatesCsv := aObject.ReadText('ExcludedDatesCsv');
  aObject.ReadBinary64('BlackoutStartTime', aEvent.BlackoutStartTime);
  aObject.ReadBinary64('BlackoutEndTime', aEvent.BlackoutEndTime);
  aObject.ReadBinary64('ValidFrom', aEvent.ValidFrom);
  aObject.ReadBinary64('ValidTo', aEvent.ValidTo);
  aEvent.Tag := aObject.ReadInteger('Tag', Low(Integer), High(Integer));
  aEvent.NumOfExecutionsPerformed := aObject.ReadUnsigned('NumOfExecutionsPerformed', High(UInt64));
  aObject.ReadBinary64('LastExecution', aEvent.LastExecution);
  aObject.ReadBinary64('NextSchedule', aEvent.NextSchedule);
  aEvent.NextScheduleNeedsResolve := aObject.ReadBoolean('NextScheduleNeedsResolve');
  aEvent.RetryMaxAttempts := aObject.ReadInteger('RetryMaxAttempts', Low(Integer), High(Integer));
  aEvent.RetryInitialDelayMs := Cardinal(aObject.ReadUnsigned('RetryInitialDelayMs', High(Cardinal)));
  aObject.ReadBinary64('RetryBackoffMultiplier', aEvent.RetryBackoffMultiplier);
  aEvent.RetryMaxDelayMs := Cardinal(aObject.ReadUnsigned('RetryMaxDelayMs', High(Cardinal)));
  aObject.ReadBinary64('CompletedThrough', aEvent.CompletedThrough);
  aEvent.Paused := aObject.ReadBoolean('Paused');
  aEvent.PausedRemainingMs := aObject.ReadSigned('PausedRemainingMs');
  aEvent.Scope := TmaxCronEventScope(aObject.ReadInteger('Scope', Ord(Low(TmaxCronEventScope)), Ord(High(TmaxCronEventScope))));
  aEvent.CrashPolicy := TmaxCronCrashPolicy(aObject.ReadInteger('CrashPolicy', Ord(Low(TmaxCronCrashPolicy)), Ord(High(TmaxCronCrashPolicy))));
  aEvent.HolidayCalendarId := aObject.ReadText('HolidayCalendarId');
  aEvent.ExceptPlan := aObject.ReadText('ExceptPlan');
  aEvent.DetachedIntervalJournalVersion := 0;
  aEvent.DetachedIntervalDueUtcMs := nil;
  if aVersion < cVersionDetachedJournal then
  begin
    if aObject.Value('DetachedIntervalJournalVersion') <> nil then
      aObject.InvalidField('DetachedIntervalJournalVersion');
    if aObject.Value('DetachedIntervalDueUtcMs') <> nil then
      aObject.InvalidField('DetachedIntervalDueUtcMs');
  end else begin
    aEvent.DetachedIntervalJournalVersion := aObject.ReadInteger(
      'DetachedIntervalJournalVersion', 0, cMaxCronDetachedJournalVersion);
    if aEvent.DetachedIntervalJournalVersion = 0 then
    begin
      if aObject.Value('DetachedIntervalDueUtcMs') <> nil then
        aObject.InvalidField('DetachedIntervalDueUtcMs');
    end else
      aEvent.DetachedIntervalDueUtcMs := aObject.ReadSignedArray(
        'DetachedIntervalDueUtcMs', 1, cMaxDetachedDueUtcMs);
  end;
end;

function TryReadJsonHex(const aBytes: UTF8String; var aIndex: Integer; out aCodeUnit: Word): Boolean;
var
  i, lDigit: Integer;
  c: AnsiChar;
begin
  aCodeUnit := 0;
  if Length(aBytes) - aIndex < 3 then
    Exit(False);
  for i := 1 to 4 do
  begin
    c := aBytes[aIndex];
    case c of
      '0'..'9': lDigit := Ord(c) - Ord('0');
      'a'..'f': lDigit := Ord(c) - Ord('a') + 10;
      'A'..'F': lDigit := Ord(c) - Ord('A') + 10;
    else
      Exit(False);
    end;
    aCodeUnit := Word((aCodeUnit shl 4) or lDigit);
    Inc(aIndex);
  end;
  Result := True;
end;

function ConsumeJsonEscape(const aBytes: UTF8String; var aIndex: Integer): Boolean;
var
  lCodeUnit: Word;
begin
  Inc(aIndex); // Skip the backslash.
  if aIndex > Length(aBytes) then
    Exit(False);
  if aBytes[aIndex] in ['"', '\', '/', 'b', 'f', 'n', 'r', 't'] then
  begin
    Inc(aIndex);
    Exit(True);
  end;
  if aBytes[aIndex] <> 'u' then
    Exit(False);
  Inc(aIndex);
  if not TryReadJsonHex(aBytes, aIndex, lCodeUnit) then
    Exit(False);
  if (lCodeUnit >= $DC00) and (lCodeUnit <= $DFFF) then
    Exit(False);
  if (lCodeUnit < $D800) or (lCodeUnit > $DBFF) then
    Exit(True);

  // A high surrogate must be followed by an escaped low surrogate.
  if (aIndex >= Length(aBytes)) or (aBytes[aIndex] <> '\') or (aBytes[aIndex + 1] <> 'u') then
    Exit(False);
  Inc(aIndex, 2);
  Result := TryReadJsonHex(aBytes, aIndex, lCodeUnit) and (lCodeUnit >= $DC00) and (lCodeUnit <= $DFFF);
end;

function IsJsonEncodingValid(const aBytes: UTF8String): Boolean;
var
  i, lDepth: Integer;
  c: AnsiChar;
  lText: string;
  lQuoted: Boolean;
begin
  if (Length(aBytes) >= 3) and (Ord(aBytes[1]) = $EF) and (Ord(aBytes[2]) = $BB) and (Ord(aBytes[3]) = $BF) then
    Exit(False);
  lText := {$IFDEF FPC}UTF8Decode{$ELSE}UTF8ToUnicodeString{$ENDIF}(aBytes);
  if UTF8String(UTF8Encode(lText)) <> aBytes then
    Exit(False);

  // Enforce the same byte and escape rules before either RTL reader sees the document.
  lQuoted := False;
  lDepth := 0;
  i := 1;
  while i <= Length(aBytes) do
  begin
    c := aBytes[i];
    if lQuoted then
    begin
      if c < #32 then
        Exit(False);
      if c = '\' then
      begin
        if not ConsumeJsonEscape(aBytes, i) then
          Exit(False);
        Continue;
      end;
      if c = '"' then
        lQuoted := False;
    end else begin
      case c of
        #0..#8, #11, #12, #14..#31: Exit(False);
        '"': lQuoted := True;
        '-':
          if (i = Length(aBytes)) or not (aBytes[i + 1] in ['0'..'9']) then
            Exit(False);
        '{', '[':
          begin
            Inc(lDepth);
            if lDepth > cMaxJsonDepth then
              Exit(False);
          end;
        '}', ']':
          begin
            Dec(lDepth);
            if lDepth < 0 then
              Exit(False);
          end;
      else
        // Remaining syntax is checked by the JSON parser.
      end;
    end;
    Inc(i);
  end;
  Result := not lQuoted and (lDepth = 0);
end;

{$IFNDEF FPC}
procedure CheckUniqueMembers(aNode: TJSONValue; const aLocation: string);
var
  lObject: TJSONObject;
  lPair: TJSONPair;
  lNames: TDictionary<string, Byte>;
  lName: string;
  lChild: TJSONValue;
begin
  // System.JSON keeps duplicate pairs. Check decoded names before reading any fields.
  if aNode is TJSONObject then
  begin
    lObject := TJSONObject(aNode);
    lNames := TDictionary<string, Byte>.Create(TStringComparer.Ordinal);
    try
      for lPair in lObject do
      begin
        lName := lPair.JsonString.Value;
        if not lNames.TryAdd(lName, 0) then
          raise StoreError(rsInvalidJson, [aLocation, FormatText(rsDuplicateMember, [lName])]);
        CheckUniqueMembers(lPair.JsonValue, aLocation);
      end;
    finally
      lNames.Free;
    end;
  end else if aNode is TJSONArray then
    for lChild in TJSONArray(aNode) do
      CheckUniqueMembers(lChild, aLocation);
end;
{$ENDIF}

function ParseDocument(const aFileName: string; const aBytes: UTF8String): TJsonNode;
var
  {$IFDEF FPC}
  lParser: TJSONParser;
  {$ENDIF}
  lLocation: string;
begin
  lLocation := '"' + aFileName + '"';
  if not IsJsonEncodingValid(aBytes) then
    raise StoreError(string(rsInvalidJson), [lLocation, rsInvalidDocument]);
  try
    {$IFDEF FPC}
    // FPC rejects duplicate decoded object names unless joIgnoreDuplicates is set.
    lParser := TJSONParser.Create(aBytes, [joUTF8, joStrict]);
    try
      Result := lParser.Parse;
    finally
      lParser.Free;
    end;
    {$ELSE}
    Result := TJSONObject.ParseJSONValue(aBytes, True);
    {$ENDIF}
  except
    on E: Exception do
      raise StoreError(string(rsInvalidJson), [lLocation, string(E.Message)]);
  end;
  if Result = nil then
    raise StoreError(string(rsInvalidJson), [lLocation, rsInvalidDocument]);
  {$IFNDEF FPC}
  try
    CheckUniqueMembers(Result, lLocation);
  except
    Result.Free;
    raise;
  end;
  {$ENDIF}
end;

constructor TmaxCronJsonScheduleStore.Create(const aFileName: string);
{$IFNDEF MSWINDOWS}
var
  lDirectory: string;
{$ENDIF}
begin
  inherited Create;
  if (aFileName = '') or (Pos(#0, aFileName) <> 0) then
    raise EArgumentException.Create(rsInvalidPath);
  {$IFDEF MSWINDOWS}
  fFileName := ExpandFileName(aFileName);
  {$ELSE}
  fFileName := aFileName;
  if aFileName[1] <> '/' then
  begin
    lDirectory := string(GetCurrentDir);
    if lDirectory = '' then
      RaiseIoError('getcwd', aFileName, LastFileError);
    if lDirectory[Length(lDirectory)] <> '/' then
      lDirectory := lDirectory + '/';
    fFileName := lDirectory + aFileName;
  end;
  {$ENDIF}
end;

procedure TmaxCronJsonScheduleStore.Save(const aEvents: TArray<TMaxCronPersistedEvent>);
var
  i, j, lVersion: Integer;
  lDueMs: Int64;
  lRoot, lRow: TScheduleJsonObject;
  lEvents: TJSONArray;
begin
  lVersion := cVersion;
  for i := 0 to High(aEvents) do
  begin
    lRow.fLocation := FormatText(string(rsRowLocation), [fFileName, i + 1]);
    if (aEvents[i].DetachedIntervalJournalVersion < 0) or
      (aEvents[i].DetachedIntervalJournalVersion > cMaxCronDetachedJournalVersion) then
      lRow.InvalidField('DetachedIntervalJournalVersion');
    if aEvents[i].DetachedIntervalJournalVersion = 0 then
    begin
      if Length(aEvents[i].DetachedIntervalDueUtcMs) > 0 then
        lRow.InvalidField('DetachedIntervalDueUtcMs');
    end else begin
      lVersion := cVersionDetachedJournal;
      for j := 0 to High(aEvents[i].DetachedIntervalDueUtcMs) do
      begin
        lDueMs := aEvents[i].DetachedIntervalDueUtcMs[j];
        if (lDueMs <= 0) or (lDueMs > cMaxDetachedDueUtcMs) then
          lRow.InvalidField('DetachedIntervalDueUtcMs');
      end;
    end;
  end;
  lRoot.fObject := TJSONObject.Create;
  try
    lRoot.PutInteger('version', lVersion);
    lEvents := TJSONArray.Create;
    lRoot.fObject.{$IFDEF FPC}Add{$ELSE}AddPair{$ENDIF}('events', lEvents);
    for i := 0 to High(aEvents) do
    begin
      lRow.fObject := TJSONObject.Create;
      lEvents.{$IFDEF FPC}Add{$ELSE}AddElement{$ENDIF}(lRow.fObject);
      WriteEvent(lRow, aEvents[i], lVersion);
    end;
    {$IFDEF FPC}
    WriteSchedule(fFileName, lRoot.fObject.AsJSON);
    {$ELSE}
    WriteSchedule(fFileName, UTF8Encode(lRoot.fObject.ToJSON));
    {$ENDIF}
  finally
    lRoot.fObject.Free;
  end;
end;

function TmaxCronJsonScheduleStore.TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
var
  i, lVersion: Integer;
  lBytes: UTF8String;
  lDoc, lEvents: TJsonNode;
  lRoot, lRow: TScheduleJsonObject;
  lRows: TArray<TMaxCronPersistedEvent>;
begin
  aEvents := nil;
  if not TryReadSchedule(fFileName, lBytes) then
    Exit(False);
  lDoc := ParseDocument(fFileName, lBytes);
  try
    lRoot.Bind(lDoc, '"' + fFileName + '"');
    lVersion := lRoot.ReadInteger('version', Low(Integer), High(Integer), True);
    if (lVersion < cVersion) or (lVersion > cVersionDetachedJournal) then
      lRoot.Invalid(FormatText(string(rsUnsupportedVersion), [lVersion]));
    lEvents := lRoot.Value('events');
    if not (lEvents is TJSONArray) then
      lRoot.Invalid(string(rsExpectedEvents));
    SetLength(lRows, TJSONArray(lEvents).Count);
    for i := 0 to High(lRows) do
    begin
      lRow.Bind(TJSONArray(lEvents).Items[i], FormatText(string(rsRowLocation), [fFileName, i + 1]));
      ReadEvent(lRow, lVersion, lRows[i]);
    end;
    aEvents := lRows;
    Result := True;
  finally
    lDoc.Free;
  end;
end;

function CreateMaxCronJsonScheduleStore(const aFileName: string): IMaxCronScheduleStore;
begin
  Result := TmaxCronJsonScheduleStore.Create(aFileName);
end;

end.
