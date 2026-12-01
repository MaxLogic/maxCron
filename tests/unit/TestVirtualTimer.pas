unit TestVirtualTimer;
{$I maxCron.inc}

interface

uses
  {$IFDEF FPC}
  Classes, Generics.Collections, SysUtils, System.Diagnostics,
    {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  SyncObjs,
  {$ELSE}
  System.Classes, System.Diagnostics, System.Generics.Collections, System.SyncObjs, System.SysUtils,
  {$ENDIF}
  DUnitX.TestFramework,
  maxCron, maxCron.Internal.Platform, maxCron.Internal.TimeZone;

const
  cVirtualStartMonoUs = Int64(10000000);
  cVirtualStartUtcUs = Int64(4000000000001000);
  cVirtualWatchdogMs = 30000;

type
  TVirtualSettle = (vsAll, vsAdmission);

  TVirtualMainThreadPump = procedure;

  TVirtualTimer = class
  private
    fLock: TCriticalSection;
    fParked: TEvent;
    fResume: TEvent;
    fCron: TmaxCron;
    fMonoUs: Int64;
    fUtcMinusMonoUs: Int64;
    fLocalOffsetUs: Int64;
    fParkMonoUs: Int64;
    fParkDelayUs: Int64;
    fParks: Integer;
    fPollOnly: Boolean;
    fReleased: Integer;
    fInHook: Integer;
    fOwnerThread: TThreadID;
    fMainThreadPump: TVirtualMainThreadPump;
    fPumping: Boolean;
    fTimerAdmissions, fForeignAdmissions: Integer;
    fAdmissionHook: TmaxCronAdmissionHook;
    fHolds: TList<TEvent>;
    fOwned: TObjectList<TObject>;
    procedure OnAdmission(const aEvent: IMaxCronEvent; const aPoint: Integer);
    procedure RestoreHooks;
    procedure Release;
    procedure FailWatchdog(const aMessage: string);
    function OnWait(const aDelayUs: Int64; const aTakeWake: TCronTestTakeWake; out aWoken: Boolean): Boolean;
    procedure WaitParked;
    procedure Resume(const aPollOnly: Boolean);
  public
    constructor Create(const aStartMonoUs, aStartUtcUs: Int64);
    destructor Destroy; override;
    procedure Start(const aCron: TmaxCron; const aMainThreadPump: TVirtualMainThreadPump = nil);
    procedure Settle(const aSettle: TVirtualSettle);
    procedure Step(const aSettle: TVirtualSettle = vsAll);
    procedure StepWithoutPumping;
    procedure RunUntil(const aMonoUs: Int64; const aSettle: TVirtualSettle = vsAll);
    procedure Advance(const aDeltaUs: Int64);
    procedure JumpWall(const aDeltaUs: Int64);
    procedure AddHold(const aHold: TEvent);
    procedure Own(const aResource: TObject);
    procedure SetScenarioAdmissionHook(const aHook: TmaxCronAdmissionHook);
    function ParkDeadlineUs: Int64;
    function MonoAtUtc(const aUtcUs: Int64): Int64;
    function TimerAdmissions: Integer;
    function MonoUs: Int64;
    function UtcUs: Int64;
    function Parks: Integer;
  end;

procedure FinishVirtualScenario(var aTimer: TVirtualTimer; var aCron: TmaxCron;
  const aFirstError: TObject);

procedure AssertVirtualTimerResolution(const aCron: TmaxCron; const aMode: string);

implementation

constructor TVirtualTimer.Create(const aStartMonoUs, aStartUtcUs: Int64);
begin
  inherited Create;
  fLock := TCriticalSection.Create;
  fHolds := TList<TEvent>.Create;
  fOwned := TObjectList<TObject>.Create(True);
  fOwnerThread := TThread.CurrentThread.ThreadID;
  fParked := TEvent.Create(nil, False, False, '');
  fResume := TEvent.Create(nil, False, False, '');
  fMonoUs := aStartMonoUs;
  fUtcMinusMonoUs := aStartUtcUs - aStartMonoUs;
  fLocalOffsetUs := CronSystemZoneRules.GetPeriod(CronFloorDiv(aStartUtcUs, cCronUsPerMs)).OffsetMs * cCronUsPerMs;
  SetMaxCronMonotonicClockHook(function: Int64 begin Result := MonoUs; end);
  SetMaxCronUtcClockHook(function: Int64 begin Result := UtcUs; end);
  SetMaxCronWallClockHook(function: Int64 begin Result := UtcUs + fLocalOffsetUs; end);
  SetMaxCronAdmissionHook(OnAdmission);
end;

procedure TVirtualTimer.RestoreHooks;
begin
  SetMaxCronAdmissionHook(nil);
  SetMaxCronBeforeDispatchHook(nil);
  SetMaxCronWallClockHook(nil);
  SetMaxCronUtcClockHook(nil);
  SetMaxCronMonotonicClockHook(nil);
end;

destructor TVirtualTimer.Destroy;
begin
  fOwned.Free;
  fHolds.Free;
  fResume.Free;
  fParked.Free;
  fLock.Free;
  inherited;
end;

procedure TVirtualTimer.OnAdmission(const aEvent: IMaxCronEvent; const aPoint: Integer);
begin
  if aPoint = cCronBeforeExecutionForTests then
  begin
    if TThread.CurrentThread.ThreadID = fOwnerThread then
    begin
      if fPumping then
        TInterlocked.Increment(fTimerAdmissions)
      else
        TInterlocked.Increment(fForeignAdmissions);
    end else if Assigned(fMainThreadPump) then
      TInterlocked.Increment(fForeignAdmissions)
    else
      TInterlocked.Increment(fTimerAdmissions);
  end;
  if Assigned(fAdmissionHook) then
    fAdmissionHook(aEvent, aPoint);
end;

procedure TVirtualTimer.SetScenarioAdmissionHook(const aHook: TmaxCronAdmissionHook);
begin
  fAdmissionHook := aHook;
end;

procedure TVirtualTimer.Own(const aResource: TObject);
begin
  fOwned.Add(aResource);
end;

procedure TVirtualTimer.AddHold(const aHold: TEvent);
begin
  fHolds.Add(aHold);
end;

function TVirtualTimer.TimerAdmissions: Integer;
begin
  Result := TInterlocked.CompareExchange(fTimerAdmissions, 0, 0);
end;

function TVirtualTimer.MonoAtUtc(const aUtcUs: Int64): Int64;
begin
  fLock.Acquire;
  try
    Result := aUtcUs - fUtcMinusMonoUs;
  finally
    fLock.Release;
  end;
end;

function TVirtualTimer.ParkDeadlineUs: Int64;
begin
  fLock.Acquire;
  try
    Result := fParkMonoUs + fParkDelayUs;
  finally
    fLock.Release;
  end;
end;

procedure TVirtualTimer.FailWatchdog(const aMessage: string);
var
  lLive: Integer;
begin
  lLive := 0;
  if fCron <> nil then
    lLive := GetMaxCronLiveExecutionsForTests(fCron);
  Assert.Fail(Format('Virtual timer: %s (parks=%d, live=%d, mono=%d)',
    [aMessage, Parks, lLive, MonoUs]));
end;

function TVirtualTimer.MonoUs: Int64;
begin
  fLock.Acquire;
  try
    Result := fMonoUs;
  finally
    fLock.Release;
  end;
end;

function TVirtualTimer.UtcUs: Int64;
begin
  fLock.Acquire;
  try
    Result := fMonoUs + fUtcMinusMonoUs;
  finally
    fLock.Release;
  end;
end;

function TVirtualTimer.Parks: Integer;
begin
  fLock.Acquire;
  try
    Result := fParks;
  finally
    fLock.Release;
  end;
end;

procedure TVirtualTimer.Advance(const aDeltaUs: Int64);
begin
  if aDeltaUs < 0 then
    raise Exception.Create('Virtual monotonic time cannot go back');
  fLock.Acquire;
  try
    Inc(fMonoUs, aDeltaUs);
  finally
    fLock.Release;
  end;
end;

procedure TVirtualTimer.JumpWall(const aDeltaUs: Int64);
begin
  fLock.Acquire;
  try
    Inc(fUtcMinusMonoUs, aDeltaUs);
  finally
    fLock.Release;
  end;
end;

function TVirtualTimer.OnWait(const aDelayUs: Int64; const aTakeWake: TCronTestTakeWake;
  out aWoken: Boolean): Boolean;
begin
  aWoken := False;
  TInterlocked.Increment(fInHook);
  try
    if TInterlocked.CompareExchange(fReleased, 0, 0) <> 0 then
      Exit(False);
    fLock.Acquire;
    try
      fParkMonoUs := fMonoUs;
      fParkDelayUs := aDelayUs;
      Inc(fParks);
    finally
      fLock.Release;
    end;
    repeat
      fParked.SetEvent;
      if fResume.WaitFor(cVirtualWatchdogMs) <> wrSignaled then
        TInterlocked.Exchange(fReleased, 1);
      if TInterlocked.CompareExchange(fReleased, 0, 0) <> 0 then
        Exit(False);
      aWoken := aTakeWake();
      if aWoken then
        Exit(True);
      if not fPollOnly then
        Break;
    until False;
    fLock.Acquire;
    try
      if fMonoUs < fParkMonoUs + aDelayUs then
        fMonoUs := fParkMonoUs + aDelayUs;
    finally
      fLock.Release;
    end;
    Result := True;
  finally
    TInterlocked.Decrement(fInHook);
  end;
end;

procedure TVirtualTimer.WaitParked;
begin
  if fParked.WaitFor(cVirtualWatchdogMs) <> wrSignaled then
    FailWatchdog('timer thread did not park');
end;

procedure TVirtualTimer.Resume(const aPollOnly: Boolean);
var
  lTicksBefore, lSpinBefore, lTicks, lSpin, lExceptions: UInt64;
begin
  lTicksBefore := 0;
  lSpinBefore := 0;
  if Assigned(fMainThreadPump) then
    fCron.GetTimerDiagnosticsForTests(lTicksBefore, lSpinBefore, lExceptions);
  fPollOnly := aPollOnly;
  fResume.SetEvent;
  WaitParked;
  if Assigned(fMainThreadPump) then
  begin
    // The main thread cannot clear the queued tick until it pumps messages.
    fCron.GetTimerDiagnosticsForTests(lTicks, lSpin, lExceptions);
    Assert.IsTrue((lTicks - lTicksBefore <= 1) and (lSpin = lSpinBefore),
      'VCL timer repeated a tick or hit the spin guard before pumping');
  end;
end;

procedure TVirtualTimer.Start(const aCron: TmaxCron; const aMainThreadPump: TVirtualMainThreadPump);
begin
  fMainThreadPump := aMainThreadPump;
  fCron := aCron;
  fCron.SetTimerWaitHookForTests(OnWait);
  fCron.StartTimerForTests(1000);
  WaitParked;
  Settle(vsAll);
end;

procedure TVirtualTimer.Settle(const aSettle: TVirtualSettle);
var
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  repeat
    if Assigned(fMainThreadPump) then
    begin
      fPumping := True;
      try
        fMainThreadPump();
      finally
        fPumping := False;
      end;
      if (aSettle = vsAdmission) or (GetMaxCronLiveExecutionsForTests(fCron) = 0) then
        Exit;
      TThread.Sleep(1);
      Continue;
    end;
    while CheckSynchronize(0) do
      ;
    if (aSettle = vsAdmission) or (GetMaxCronLiveExecutionsForTests(fCron) = 0) then
    begin
      // A callback that finished after the last pump may have queued more main-thread work.
      if not CheckSynchronize(0) then
        Exit;
    end else begin
      CheckSynchronize(1);
    end;
  until lWatch.ElapsedMilliseconds >= cVirtualWatchdogMs;
  FailWatchdog('callbacks did not settle');
end;

procedure TVirtualTimer.Step(const aSettle: TVirtualSettle);
begin
  Resume(False);
  Settle(aSettle);
end;

procedure TVirtualTimer.StepWithoutPumping;
begin
  Resume(False);
end;

procedure TVirtualTimer.RunUntil(const aMonoUs: Int64; const aSettle: TVirtualSettle);
const
  cMaxVclStalledCycles = 8;
var
  lGuard, lParks, lAdmissions, lStalledCycles: Integer;
  lDeadline, lPreviousMonoUs: Int64;
begin
  lAdmissions := 0;
  lPreviousMonoUs := 0;
  lStalledCycles := 0;
  for lGuard := 1 to 100000 do
  begin
    if Assigned(fMainThreadPump) then
    begin
      lPreviousMonoUs := MonoUs;
      lAdmissions := TimerAdmissions;
    end;
    fLock.Acquire;
    try
      lDeadline := fParkMonoUs + fParkDelayUs;
      lParks := fParks;
    finally
      fLock.Release;
    end;
    if lDeadline <= aMonoUs then
      Step(aSettle)
    else begin
      // A pending Wake shortens the wait; let the thread recompute before stopping.
      Resume(True);
      if Parks <> lParks then
        Settle(aSettle)
      else begin
        fLock.Acquire;
        try
          if fMonoUs < aMonoUs then
            fMonoUs := aMonoUs;
        finally
          fLock.Release;
        end;
        Exit;
      end;
    end;
    if Assigned(fMainThreadPump) then
    begin
      if (MonoUs > lPreviousMonoUs) or (TimerAdmissions > lAdmissions) then
        lStalledCycles := 0
      else
        Inc(lStalledCycles);
      Assert.IsTrue(lStalledCycles < cMaxVclStalledCycles,
        'VCL timer wake cycles made no clock or callback admission progress');
    end;
  end;
  FailWatchdog('no progress (timer spins)');
end;

procedure TVirtualTimer.Release;
var
  lWatch: TStopwatch;
  lHold: TEvent;
begin
  for lHold in fHolds do
    lHold.SetEvent;
  if fCron <> nil then
    fCron.SetTimerWaitHookForTests(nil);
  TInterlocked.Exchange(fReleased, 1);
  fResume.SetEvent;
  lWatch := TStopwatch.StartNew;
  while TInterlocked.CompareExchange(fInHook, 0, 0) <> 0 do
  begin
    if lWatch.ElapsedMilliseconds >= cVirtualWatchdogMs then
      FailWatchdog('wait hook did not exit');
    TThread.Sleep(1);
  end;
end;

procedure FinishVirtualScenario(var aTimer: TVirtualTimer; var aCron: TmaxCron;
  const aFirstError: TObject);
var
  lTeardown: string;
  lCronFreed: Boolean;
  lForeign: Integer;
begin
  lTeardown := '';
  lCronFreed := aCron = nil;
  try
    try
      aTimer.Release;
      if aCron <> nil then
      begin
        if aCron.Shutdown(10000) then
        begin
          aCron.Free;
          aCron := nil;
          lCronFreed := True;
        end else begin
          lTeardown := 'callbacks did not drain; fixture leaked';
        end;
      end;
    except
      on E: Exception do
        lTeardown := E.ClassName + ': ' + E.Message;
    end;
  finally
    aTimer.RestoreHooks;
    lForeign := TInterlocked.CompareExchange(aTimer.fForeignAdmissions, 0, 0);
    // Callback closures and synchronization objects must survive a failed drain.
    if lCronFreed then
    begin
      aTimer.Free;
      aTimer := nil;
    end;
  end;
  if aFirstError <> nil then
    raise aFirstError;
  if lTeardown <> '' then
    Assert.Fail('Virtual timer teardown: ' + lTeardown);
  Assert.AreEqual(0, lForeign, 'dispatch outside the timer thread or its main-thread pump');
end;

procedure AssertVirtualTimerResolution(const aCron: TmaxCron; const aMode: string);
var
  lExpected: TmaxCronTimerResolution;
begin
  lExpected := trSystemDefault;
  {$IFDEF MSWINDOWS}
  if aMode = 'high' then
    lExpected := trHighResolution
  else if aMode = 'period' then
    lExpected := trTimerPeriod;
  {$ENDIF}
  Assert.AreEqual<TmaxCronTimerResolution>(lExpected, aCron.ActiveTimerResolution);
end;

end.
