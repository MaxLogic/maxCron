unit TestRunCoordinatorFakes;
{$I maxCron.inc}

interface

uses
  maxCron.Coordination;

type
  TTestRunFault = (rfNone, rfLock, rfRead, rfWrite);

  ITestRunCoordinator = interface(IMaxCronRunCoordinator)
    ['{094E669B-74CE-42BD-8C01-FFB3C28064D3}']
    procedure Seed(const aKey: string; aStarted, aCompleted: Int64;
      aRead: TmaxCronRunStateRead = srValid);
    procedure ForceRelease(const aKey: string);
    procedure SetFault(aValue: TTestRunFault);
    function TryLockCalls: Integer;
  end;

function NewTestRunCoordinator: ITestRunCoordinator;

implementation

uses
  {$IFDEF FPC}
  Generics.Collections, Generics.Defaults, SyncObjs;
  {$ELSE}
  System.Generics.Collections, System.Generics.Defaults, System.SyncObjs;
  {$ENDIF}

type
  TTestRunEntry = record
    State: TmaxCronRunState;
    Status: TmaxCronRunStateRead;
    Token: Int64;
  end;

  ITestRunStore = interface
    ['{B9EBB20B-E78F-4923-84F6-3C01A60A11BF}']
    function ReadEntry(const aKey: string; aToken: Int64; out aState: TmaxCronRunState): TmaxCronRunStateRead;
    procedure WriteEntry(const aKey: string; aToken: Int64; const aState: TmaxCronRunState);
    procedure ReleaseEntry(const aKey: string; aToken: Int64);
  end;

  TTestRunCoordinator = class(TInterfacedObject, IMaxCronRunCoordinator, ITestRunCoordinator, ITestRunStore)
  private
    fEntries: TDictionary<string, TTestRunEntry>;
    fGuard: TCriticalSection;
    fCalls: Integer;
    fFault: TTestRunFault;
    fLastToken: Int64;
    function CheckedEntry(const aKey: string; aToken: Int64; aFault: TTestRunFault): TTestRunEntry;
  public
    constructor Create;
    destructor Destroy; override;
    function TryLock(const aKey: string): IMaxCronRunLock;
    procedure Seed(const aKey: string; aStarted, aCompleted: Int64;
      aRead: TmaxCronRunStateRead = srValid);
    procedure ForceRelease(const aKey: string);
    procedure SetFault(aValue: TTestRunFault);
    function TryLockCalls: Integer;
    function ReadEntry(const aKey: string; aToken: Int64; out aState: TmaxCronRunState): TmaxCronRunStateRead;
    procedure WriteEntry(const aKey: string; aToken: Int64; const aState: TmaxCronRunState);
    procedure ReleaseEntry(const aKey: string; aToken: Int64);
  end;

  TTestRunLock = class(TInterfacedObject, IMaxCronRunLock)
  private
    fStore: ITestRunStore;
    fKey: string;
    fToken: Int64;
  public
    constructor Create(const aStore: ITestRunStore; const aKey: string; aToken: Int64);
    destructor Destroy; override;
    function ReadState(out aState: TmaxCronRunState): TmaxCronRunStateRead;
    procedure WriteState(const aState: TmaxCronRunState);
  end;

const
  cLockFault = 'Injected lock failure';
  cStateFault = 'Injected state I/O failure';
  cStaleLock = 'The fake lock was force-released';

function NewTestRunCoordinator: ITestRunCoordinator;
begin
  Result := TTestRunCoordinator.Create;
end;

constructor TTestRunCoordinator.Create;
begin
  inherited Create;
  fGuard := TCriticalSection.Create;
  fEntries := TDictionary<string, TTestRunEntry>.Create({$IFDEF FPC}TUnicodeStringComparer{$ELSE}TStringComparer{$ENDIF}.Ordinal);
end;

destructor TTestRunCoordinator.Destroy;
begin
  fEntries.Free;
  fGuard.Free;
  inherited;
end;

function TTestRunCoordinator.TryLock(const aKey: string): IMaxCronRunLock;
var
  lEntry: TTestRunEntry;
begin
  fGuard.Acquire;
  try
    Inc(fCalls);
    if fFault = rfLock then
      raise EMaxCronCoordinationError.Create(cLockFault);
    if not fEntries.TryGetValue(aKey, lEntry) then
      lEntry := Default(TTestRunEntry);
    if lEntry.Token <> 0 then
      Exit(nil);
    Inc(fLastToken);
    lEntry.Token := fLastToken;
    fEntries.AddOrSetValue(aKey, lEntry);
    Result := TTestRunLock.Create(Self, aKey, lEntry.Token);
  finally
    fGuard.Release;
  end;
end;

procedure TTestRunCoordinator.Seed(const aKey: string; aStarted, aCompleted: Int64;
  aRead: TmaxCronRunStateRead);
var
  lEntry: TTestRunEntry;
begin
  fGuard.Acquire;
  try
    lEntry := Default(TTestRunEntry);
    fEntries.TryGetValue(aKey, lEntry);
    lEntry.State.StartedUtcUs := aStarted;
    lEntry.State.CompletedUtcUs := aCompleted;
    lEntry.Status := aRead;
    fEntries.AddOrSetValue(aKey, lEntry);
  finally
    fGuard.Release;
  end;
end;

procedure TTestRunCoordinator.ForceRelease(const aKey: string);
var
  lEntry: TTestRunEntry;
begin
  fGuard.Acquire;
  try
    if fEntries.TryGetValue(aKey, lEntry) then
    begin
      lEntry.Token := 0;
      fEntries[aKey] := lEntry;
    end;
  finally
    fGuard.Release;
  end;
end;

procedure TTestRunCoordinator.SetFault(aValue: TTestRunFault);
begin
  fGuard.Acquire;
  try
    fFault := aValue;
  finally
    fGuard.Release;
  end;
end;

function TTestRunCoordinator.TryLockCalls: Integer;
begin
  fGuard.Acquire;
  try
    Result := fCalls;
  finally
    fGuard.Release;
  end;
end;

function TTestRunCoordinator.CheckedEntry(const aKey: string; aToken: Int64;
  aFault: TTestRunFault): TTestRunEntry;
begin
  if not fEntries.TryGetValue(aKey, Result) or (Result.Token <> aToken) then
    raise EMaxCronCoordinationError.Create(cStaleLock);
  if fFault = aFault then
    raise EMaxCronCoordinationError.Create(cStateFault);
end;

function TTestRunCoordinator.ReadEntry(const aKey: string; aToken: Int64;
  out aState: TmaxCronRunState): TmaxCronRunStateRead;
var
  lEntry: TTestRunEntry;
begin
  fGuard.Acquire;
  try
    lEntry := CheckedEntry(aKey, aToken, rfRead);
    aState := lEntry.State;
    Result := lEntry.Status;
  finally
    fGuard.Release;
  end;
end;

procedure TTestRunCoordinator.WriteEntry(const aKey: string; aToken: Int64; const aState: TmaxCronRunState);
var
  lEntry: TTestRunEntry;
begin
  fGuard.Acquire;
  try
    lEntry := CheckedEntry(aKey, aToken, rfWrite);
    lEntry.State := aState;
    lEntry.Status := srValid;
    fEntries[aKey] := lEntry;
  finally
    fGuard.Release;
  end;
end;

procedure TTestRunCoordinator.ReleaseEntry(const aKey: string; aToken: Int64);
var
  lEntry: TTestRunEntry;
begin
  fGuard.Acquire;
  try
    if fEntries.TryGetValue(aKey, lEntry) and (lEntry.Token = aToken) then
    begin
      lEntry.Token := 0;
      fEntries[aKey] := lEntry;
    end;
  finally
    fGuard.Release;
  end;
end;

constructor TTestRunLock.Create(const aStore: ITestRunStore; const aKey: string; aToken: Int64);
begin
  inherited Create;
  fStore := aStore;
  fKey := aKey;
  fToken := aToken;
end;

destructor TTestRunLock.Destroy;
begin
  fStore.ReleaseEntry(fKey, fToken);
  inherited;
end;

function TTestRunLock.ReadState(out aState: TmaxCronRunState): TmaxCronRunStateRead;
begin
  Result := fStore.ReadEntry(fKey, fToken, aState);
end;

procedure TTestRunLock.WriteState(const aState: TmaxCronRunState);
begin
  fStore.WriteEntry(fKey, fToken, aState);
end;

end.
