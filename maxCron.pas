unit maxCron;
{$I maxCron.inc}
{

  Version: 2.3
 NOTE:
}

interface


uses
  {$IFDEF FPC}
  Classes, Generics.Collections, SyncObjs, SysUtils,
  {$ELSE}
  System.Classes, System.Generics.Collections, System.SyncObjs, System.SysUtils,
  {$IFDEF MAXCRON_TESTS}
  System.Threading,
  {$ENDIF}
  {$ENDIF}
  maxCron.Coordination, maxCron.Holidays, maxCron.Internal.DeadlineQueue, maxCron.Internal.Platform,
  maxCron.Internal.TimeZone, maxCron.Plan;

type
  TCronInstantUs = maxCron.Plan.TCronInstantUs;
  TCronIntervalPlan = maxCron.Plan.TCronIntervalPlan;
  TCronLanguage = maxCron.Plan.TCronLanguage;
  TmaxCronDayMatchMode = maxCron.Plan.TmaxCronDayMatchMode;
  TmaxCronDialect = maxCron.Plan.TmaxCronDialect;
  TDates = maxCron.Plan.TDates;
  TWordArray = maxCron.Plan.TWordArray;
  TPartKind = maxCron.Plan.TPartKind;
  TCronDomModifier = maxCron.Plan.TCronDomModifier;
  TCronDowModifier = maxCron.Plan.TCronDowModifier;
  TPlan = maxCron.Plan.TPlan;
  TCronPart = maxCron.Plan.TCronPart;
  TCronSchedulePlan = maxCron.Plan.TCronSchedulePlan;
  TmaxCronCrashPolicy = maxCron.Coordination.TmaxCronCrashPolicy;
  TmaxCronCoordinationFailure = maxCron.Coordination.TmaxCronCoordinationFailure;
  TmaxCronRunState = maxCron.Coordination.TmaxCronRunState;
  TmaxCronRunStateRead = maxCron.Coordination.TmaxCronRunStateRead;
  IMaxCronRunCoordinator = maxCron.Coordination.IMaxCronRunCoordinator;
  IMaxCronRunLock = maxCron.Coordination.IMaxCronRunLock;
  EMaxCronCoordinationError = maxCron.Coordination.EMaxCronCoordinationError;
  IMaxCronHolidayCalendar = maxCron.Holidays.IMaxCronHolidayCalendar;
  TMaxCronHolidays = maxCron.Holidays.TMaxCronHolidays;
  TMaxCronHolidayRule = maxCron.Holidays.TMaxCronHolidayRule;
  TMaxCronHoliday = maxCron.Holidays.TMaxCronHoliday;
  EMaxCronHolidayError = maxCron.Holidays.EMaxCronHolidayError;
  TMaxCronHolidayRuleKind = maxCron.Holidays.TMaxCronHolidayRuleKind;
  TMaxCronHolidayObservance = maxCron.Holidays.TMaxCronHolidayObservance;

const
  cpRerun = maxCron.Coordination.cpRerun;
  cpSkip = maxCron.Coordination.cpSkip;
  cfClaimFailed = maxCron.Coordination.cfClaimFailed;
  cfStateCorrupt = maxCron.Coordination.cfStateCorrupt;
  cfCompletionNotRecorded = maxCron.Coordination.cfCompletionNotRecorded;
  srMissing = maxCron.Coordination.srMissing;
  srValid = maxCron.Coordination.srValid;
  srCorrupt = maxCron.Coordination.srCorrupt;

  hrkFixedDate = maxCron.Holidays.hrkFixedDate;
  hrkEasterOffset = maxCron.Holidays.hrkEasterOffset;
  hrkNthWeekday = maxCron.Holidays.hrkNthWeekday;
  hrkLastWeekday = maxCron.Holidays.hrkLastWeekday;
  hoNone = maxCron.Holidays.hoNone;
  hoNearestWeekday = maxCron.Holidays.hoNearestWeekday;

  clEnglish = maxCron.Plan.clEnglish;
  clGerman = maxCron.Plan.clGerman;
  clFrench = maxCron.Plan.clFrench;
  clSpanish = maxCron.Plan.clSpanish;
  clRussian = maxCron.Plan.clRussian;
  clTurkish = maxCron.Plan.clTurkish;
  clItalian = maxCron.Plan.clItalian;
  clJapanese = maxCron.Plan.clJapanese;
  clKorean = maxCron.Plan.clKorean;
  clChineseSimplified = maxCron.Plan.clChineseSimplified;
  clChineseTraditional = maxCron.Plan.clChineseTraditional;
  clPortugueseBrazil = maxCron.Plan.clPortugueseBrazil;
  clSpanishLatinAmerica = maxCron.Plan.clSpanishLatinAmerica;
  clPolish = maxCron.Plan.clPolish;
  clIndonesian = maxCron.Plan.clIndonesian;
  clDutch = maxCron.Plan.clDutch;

  dmDefault = maxCron.Plan.dmDefault;
  dmAnd = maxCron.Plan.dmAnd;
  dmOr = maxCron.Plan.dmOr;
  cdStandard = maxCron.Plan.cdStandard;
  cdMaxCron = maxCron.Plan.cdMaxCron;
  cdQuartzSecondsFirst = maxCron.Plan.cdQuartzSecondsFirst;
  cCronQueryDefaultLimit = maxCron.Plan.cCronQueryDefaultLimit;
  cExceptPlanIntervalPlan = 'ExceptPlan applies only to cron plans';
  cCronUsPerMs = maxCron.Plan.cCronUsPerMs;
  cCronUsPerSecond = maxCron.Plan.cCronUsPerSecond;
  cCronMsPerSecond = maxCron.Plan.cCronMsPerSecond;
  cCronMsPerDay = maxCron.Plan.cCronMsPerDay;
  cCronSecondsPerDay = maxCron.Plan.cCronSecondsPerDay;
  ckMinute = maxCron.Plan.ckMinute;
  ckHour = maxCron.Plan.ckHour;
  ckDayOfTheMonth = maxCron.Plan.ckDayOfTheMonth;
  ckMonth = maxCron.Plan.ckMonth;
  ckDayOfTheWeek = maxCron.Plan.ckDayOfTheWeek;
  ckYear = maxCron.Plan.ckYear;
  ckSecond = maxCron.Plan.ckSecond;
  cdmNone = maxCron.Plan.cdmNone;
  cdmLastDay = maxCron.Plan.cdmLastDay;
  cdmNearestWeekday = maxCron.Plan.cdmNearestWeekday;
  cdmLastWeekday = maxCron.Plan.cdmLastWeekday;
  cdmLastDayNearestWeekday = maxCron.Plan.cdmLastDayNearestWeekday;
  cdwNone = maxCron.Plan.cdwNone;
  cdwLastWeekday = maxCron.Plan.cdwLastWeekday;
  cdwNthWeekday = maxCron.Plan.cdwNthWeekday;
  cMaxCronDetachedJournalVersion = 1;

type
  // forward declarations
  TmaxCron = class;
  IMaxCronEvent = interface;

  TmaxCronNotifyEvent = procedure(Sender: IMaxCronEvent) of object;
  TmaxCronNotifyProc = reference to procedure(Sender: IMaxCronEvent);
  TmaxCronDeadLetterEvent = procedure(Sender: IMaxCronEvent; const aErrorText: string;
    const aAttemptCount: Integer) of object;
  TmaxCronDeadLetterProc = reference to procedure(Sender: IMaxCronEvent; const aErrorText: string;
    const aAttemptCount: Integer);

  TmaxCronShutdownPolicy = (spWait, spCancel, spForce);

  TmaxCronInvokeMode = (
    imDefault,    // use scheduler DefaultInvokeMode
    imMainThread, // execute on VCL main thread (ForceQueue/Queue when needed)
    imMaxAsync,   // execute via the internal async dispatcher
    imTTask,      // execute via System.Threading.TTask.Run
    imThread      // execute via TThread.CreateAnonymousThread
    );

  TmaxCronOverlapMode = (
    omAllowOverlap,    // schedule fires can overlap
    omSkipIfRunning,   // if previous execution is still running, skip this fire
    omSerialize,       // queue fires and run them one-by-one (per event)
    omSerializeCoalesce // like omSerialize, but coalesces backlog to max 1
    );

  /// <summary>
  /// Misfire handling when the scheduler is delayed or the machine sleeps.
  /// </summary>
  TmaxCronMisfirePolicy = (
    mpDefault,      // use scheduler DefaultMisfirePolicy
    mpSkip,         // skip missed occurrences, advance to next after now
    mpFireOnceNow,  // fire once now, then skip to next after now
    mpCatchUpAll    // fire missed occurrences sequentially (bounded per tick)
    );

  TmaxCronDstSpringPolicy = (
    dspSkip,              // skip invalid local times during spring-forward
    dspRunAtNextValidTime // shift to the next valid local time
    );

  TmaxCronDstFallPolicy = (
    dfpRunOnce,                 // run once (earlier UTC instant)
    dfpRunTwice,                // run both ambiguous local-time instances
    dfpRunOncePreferFirstInstance,
    dfpRunOncePreferSecondInstance
    );

  TmaxCronIntervalMode = (ivFixedRate, ivFixedDelay);

  IMaxCronIntervalEvent = interface
    ['{8DB89F50-5877-4CA7-853B-A5A4AC80CF91}']
    function GetIsInterval: Boolean;
    function GetIntervalMs: Cardinal;
    function GetIntervalMode: TmaxCronIntervalMode;
    property IsInterval: Boolean read GetIsInterval;
    property IntervalMs: Cardinal read GetIntervalMs;
    property IntervalMode: TmaxCronIntervalMode read GetIntervalMode;
  end;

  TmaxCronTimerBackend = (ctAuto, ctVcl, ctPortable);
  TmaxCronTimerResolution = (trHighResolution, trTimerPeriod, trSystemDefault);

  TFindNextScheduleResult = (fnsFound, fnsNotFound, fnsSearchLimitReached);

  /// Shared scope requires a named cron event and a scheduler run coordinator.
  TmaxCronEventScope = (esInstance, esShared);

  TMaxCronPersistedEvent = record
    Name: string;
    EventPlan: string;
    Enabled: Boolean;
    InvokeMode: TmaxCronInvokeMode;
    OverlapMode: TmaxCronOverlapMode;
    DayMatchMode: TmaxCronDayMatchMode;
    Dialect: TmaxCronDialect;
    MisfirePolicy: TmaxCronMisfirePolicy;
    TimeZoneId: string;
    DstSpringPolicy: TmaxCronDstSpringPolicy;
    DstFallPolicy: TmaxCronDstFallPolicy;
    WeekdaysOnly: Boolean;
    ExcludedDatesCsv: string;
    BlackoutStartTime: TDateTime;
    BlackoutEndTime: TDateTime;
    ValidFrom: TDateTime;
    ValidTo: TDateTime;
    Tag: Integer;
    NumOfExecutionsPerformed: UInt64;
    LastExecution: TDateTime;
    NextSchedule: TDateTime;
    NextScheduleNeedsResolve: Boolean;
    RetryMaxAttempts: Integer;
    RetryInitialDelayMs: Cardinal;
    RetryBackoffMultiplier: Double;
    RetryMaxDelayMs: Cardinal;
    /// UTC checkpoint, floored to milliseconds; 0 preserves legacy restore.
    CompletedThrough: TDateTime;
    /// True if the event was paused when saved. Missing fields read as False and 0.
    Paused: Boolean;
    /// Full paused interval countdown in ms, rounded up. May exceed IntervalMs.
    PausedRemainingMs: Int64;
    Scope: TmaxCronEventScope;
    CrashPolicy: TmaxCronCrashPolicy;
    /// Empty for a row without an attached calendar.
    HolidayCalendarId: string;
    /// Empty for a row saved without cron plan exclusions.
    ExceptPlan: string;
    /// Version of the detached interval-occurrence journal (0 = absent; 1 = DetachedIntervalDueUtcMs active).
    DetachedIntervalJournalVersion: Integer;
    /// Ordered UTC due timestamps in whole milliseconds for detached interval occurrences still owed.
    DetachedIntervalDueUtcMs: TArray<Int64>;
  end;

  TmaxCronRestoreBinder = reference to procedure(const aEvent: IMaxCronEvent;
    const aState: TMaxCronPersistedEvent);

  IMaxCronScheduleStore = interface
    ['{502728E8-EFA0-4FE3-AC8D-2F3C7BF8B2D8}']
    procedure Save(const aEvents: TArray<TMaxCronPersistedEvent>);
    function TryLoad(out aEvents: TArray<TMaxCronPersistedEvent>): Boolean;
  end;

  TMaxCronPreviewRun = record
    /// Scheduled UTC instant on the TCronInstantUs scale.
    UtcUs: TCronInstantUs;
    /// Scheduled UTC date and time, floored to a millisecond.
    Utc: TDateTime;
    /// Scheduled wall time in the event zone, or the system zone for intervals.
    LocalTime: TDateTime;
  end;
  TMaxCronPreviewRuns = TArray<TMaxCronPreviewRun>;

  IMaxCronEvent = interface
    ['{FA8F7A40-5E06-4C8A-B908-6CB2D9FC2C89}']
    function Run: IMaxCronEvent;
    procedure Stop;
    function GetEventPlan: string;
    procedure SetEventPlan(const aValue: string);
    function GetNextSchedule: TDateTime;
    function GetId: Int64;
    function GetName: string;
    function GetLastExecution: TDateTime;
    function GetTag: Integer;
    procedure SetTag(const aValue: Integer);
    function GetUserData: Pointer;
    procedure SetUserData(const aValue: Pointer);
    function GetUserDataInterface: IInterface;
    procedure SetUserDataInterface(const aValue: IInterface);
    function GetOnScheduleEvent: TmaxCronNotifyEvent;
    procedure SetOnScheduleEvent(const aValue: TmaxCronNotifyEvent);
    function GetOnScheduleProc: TmaxCronNotifyProc;
    procedure SetOnScheduleProc(const aValue: TmaxCronNotifyProc);
    function GetEnabled: Boolean;
    procedure SetEnabled(const aValue: Boolean);
    function GetInvokeMode: TmaxCronInvokeMode;
    procedure SetInvokeMode(const aValue: TmaxCronInvokeMode);
    function GetOverlapMode: TmaxCronOverlapMode;
    procedure SetOverlapMode(const aValue: TmaxCronOverlapMode);
    function GetDayMatchMode: TmaxCronDayMatchMode;
    procedure SetDayMatchMode(const aValue: TmaxCronDayMatchMode);
    function GetDialect: TmaxCronDialect;
    procedure SetDialect(const aValue: TmaxCronDialect);
    function GetMisfirePolicy: TmaxCronMisfirePolicy;
    procedure SetMisfirePolicy(const aValue: TmaxCronMisfirePolicy);
    function GetRetryMaxAttempts: Integer;
    procedure SetRetryMaxAttempts(const aValue: Integer);
    function GetRetryInitialDelayMs: Cardinal;
    procedure SetRetryInitialDelayMs(const aValue: Cardinal);
    function GetRetryBackoffMultiplier: Double;
    procedure SetRetryBackoffMultiplier(const aValue: Double);
    function GetRetryMaxDelayMs: Cardinal;
    procedure SetRetryMaxDelayMs(const aValue: Cardinal);
    function GetOnDeadLetterEvent: TmaxCronDeadLetterEvent;
    procedure SetOnDeadLetterEvent(const aValue: TmaxCronDeadLetterEvent);
    function GetOnDeadLetterProc: TmaxCronDeadLetterProc;
    procedure SetOnDeadLetterProc(const aValue: TmaxCronDeadLetterProc);
    function GetTimeZoneId: string;
    procedure SetTimeZoneId(const aValue: string);
    function GetDstSpringPolicy: TmaxCronDstSpringPolicy;
    procedure SetDstSpringPolicy(const aValue: TmaxCronDstSpringPolicy);
    function GetDstFallPolicy: TmaxCronDstFallPolicy;
    procedure SetDstFallPolicy(const aValue: TmaxCronDstFallPolicy);
    function GetWeekdaysOnly: Boolean;
    procedure SetWeekdaysOnly(const aValue: Boolean);
    function GetExcludedDatesCsv: string;
    procedure SetExcludedDatesCsv(const aValue: string);
    function GetBlackoutStartTime: TDateTime;
    procedure SetBlackoutStartTime(const aValue: TDateTime);
    function GetBlackoutEndTime: TDateTime;
    procedure SetBlackoutEndTime(const aValue: TDateTime);
    function GetNumOfExecutionsPerformed: UInt64;
    function GetValidFrom: TDateTime;
    procedure SetValidFrom(const aValue: TDateTime);
    function GetValidTo: TDateTime;
    procedure SetValidTo(const aValue: TDateTime);
    function Pause: Boolean;
    function Resume: Boolean;
    function RunNow: Boolean;
    function GetPaused: Boolean;
    /// Up to aCount scheduled occurrences, capped at cCronQueryDefaultLimit.
    function GetUpcomingRuns(const aCount: Integer): TMaxCronPreviewRuns;
    /// Occurrences with scheduled dues in the half-open UTC window, with
    /// start and end normalized to the nearest millisecond.
    function GetRunsBetween(const aStartUtc, aEndUtc: TDateTime;
      const aLimit: Integer = cCronQueryDefaultLimit): TMaxCronPreviewRuns;
    property Paused: Boolean read GetPaused;
    function GetScope: TmaxCronEventScope;
    procedure SetScope(const aValue: TmaxCronEventScope);
    function GetCrashPolicy: TmaxCronCrashPolicy;
    procedure SetCrashPolicy(const aValue: TmaxCronCrashPolicy);
    function GetHolidayCalendar: IMaxCronHolidayCalendar;
    procedure SetHolidayCalendar(const aValue: IMaxCronHolidayCalendar);
    /// Reads the calendar on assignment. Reassign it to refresh the snapshot.
    property HolidayCalendar: IMaxCronHolidayCalendar read GetHolidayCalendar write SetHolidayCalendar;
    function GetExceptPlan: string;
    procedure SetExceptPlan(const aValue: string);
    /// Cron occurrences to subtract from EventPlan. Accepts pipe-separated plans.
    property ExceptPlan: string read GetExceptPlan write SetExceptPlan;

    property EventPlan: string read GetEventPlan write SetEventPlan;
    property NextSchedule: TDateTime read GetNextSchedule;
    property Id: Int64 read GetId;
    property Name: string read GetName;
    property LastExecution: TDateTime read GetLastExecution;
    property Tag: Integer read GetTag write SetTag;
    property UserData: Pointer read GetUserData write SetUserData;
    property UserDataInterface: IInterface read GetUserDataInterface write SetUserDataInterface;
    property OnScheduleEvent: TmaxCronNotifyEvent read GetOnScheduleEvent write SetOnScheduleEvent;
    property OnScheduleProc: TmaxCronNotifyProc read GetOnScheduleProc write SetOnScheduleProc;
    property Enabled: Boolean read GetEnabled write SetEnabled;
    property InvokeMode: TmaxCronInvokeMode read GetInvokeMode write SetInvokeMode;
    property OverlapMode: TmaxCronOverlapMode read GetOverlapMode write SetOverlapMode;
    property DayMatchMode: TmaxCronDayMatchMode read GetDayMatchMode write SetDayMatchMode;
    property Dialect: TmaxCronDialect read GetDialect write SetDialect;
    property MisfirePolicy: TmaxCronMisfirePolicy read GetMisfirePolicy write SetMisfirePolicy;
    property RetryMaxAttempts: Integer read GetRetryMaxAttempts write SetRetryMaxAttempts;
    property RetryInitialDelayMs: Cardinal read GetRetryInitialDelayMs write SetRetryInitialDelayMs;
    property RetryBackoffMultiplier: Double read GetRetryBackoffMultiplier write SetRetryBackoffMultiplier;
    property RetryMaxDelayMs: Cardinal read GetRetryMaxDelayMs write SetRetryMaxDelayMs;
    property OnDeadLetterEvent: TmaxCronDeadLetterEvent read GetOnDeadLetterEvent write SetOnDeadLetterEvent;
    property OnDeadLetterProc: TmaxCronDeadLetterProc read GetOnDeadLetterProc write SetOnDeadLetterProc;
    property TimeZoneId: string read GetTimeZoneId write SetTimeZoneId;
    property DstSpringPolicy: TmaxCronDstSpringPolicy read GetDstSpringPolicy write SetDstSpringPolicy;
    property DstFallPolicy: TmaxCronDstFallPolicy read GetDstFallPolicy write SetDstFallPolicy;
    property WeekdaysOnly: Boolean read GetWeekdaysOnly write SetWeekdaysOnly;
    property ExcludedDatesCsv: string read GetExcludedDatesCsv write SetExcludedDatesCsv;
    property BlackoutStartTime: TDateTime read GetBlackoutStartTime write SetBlackoutStartTime;
    property BlackoutEndTime: TDateTime read GetBlackoutEndTime write SetBlackoutEndTime;
    property NumOfExecutionsPerformed: UInt64 read GetNumOfExecutionsPerformed;
    property ValidFrom: TDateTime read GetValidFrom write SetValidFrom;
    property ValidTo: TDateTime read GetValidTo write SetValidTo;
    property Scope: TmaxCronEventScope read GetScope write SetScope;
    property CrashPolicy: TmaxCronCrashPolicy read GetCrashPolicy write SetCrashPolicy;
  end;

  TmaxCronCoordinationErrorProc = reference to procedure(const aEvent: IMaxCronEvent;
    const aFailure: TmaxCronCoordinationFailure; const aScheduledUtc: TDateTime;
    const aErrorText: string);

  TmaxCronRunKind = (
    rkScheduled, // plan or interval occurrence, including catch-up, retry and restore replay
    rkRunNow     // an extra run requested with IMaxCronEvent.RunNow
    );

  TMaxCronRunInfo = record
    Event: IMaxCronEvent;
    /// Scheduled UTC instant on the TCronInstantUs microsecond scale.
    ScheduledUtcUs: TCronInstantUs;
    /// Scheduled UTC instant as a TDateTime, floored to a millisecond.
    ScheduledUtc: TDateTime;
    /// One-based attempt, or the total number of attempts in a dead-letter handler.
    Attempt: Integer;
    Kind: TmaxCronRunKind;
  end;

  {$IFDEF MAXCRON_TESTS}
  TmaxCronClockHook = reference to function: Int64;
  TmaxCronRetrySleepHook = reference to procedure(const aDelayMs: Cardinal);
  TmaxCronAsyncCallHook = reference to function(const aProc: TThreadProcedure; const aTaskName: string): IInterface;
  TmaxCronBeforeQueuedAcquireHook = reference to procedure(const aEvent: IMaxCronEvent);
  TmaxCronBeforeDispatchHook = reference to procedure(const aInvokeMode: TmaxCronInvokeMode);
  TmaxCronBeforeSaveEventHook = reference to procedure(const aEvent: IMaxCronEvent; const aIndex: Integer);
  {$ENDIF}

  ICronTimer = interface
    ['{4F3B81F6-57F0-4A98-9F65-6B8E7A7A0E41}']
    procedure Start(const aIntervalMs: Cardinal);
    procedure Stop;
    procedure SetOnTimer(const aValue: TNotifyEvent);
  end;

  TMaxCronAutoDiagnostics = record
    ConfiguredEngine: string;
    EffectiveEngine: string;
    AutoState: string;
    LastSwitchReason: string;
    SwitchCount: UInt64;
    EventCountEwma: Double;
    DueDensityEwma: Double;
    DirtyRateEwma: Double;
    ScanTickUsEwma: Double;
    HeapTickUsEwma: Double;
    ScanBaselineUs: Double;
    CooldownTicks: Integer;
    TrialFailLevel: Integer;
    TrialFailCooldownTicks: Integer;
    SwitchBudgetHits: Integer;
    SwitchBudgetCooldownTicks: Integer;
    SwitchBudgetRecentSwitches: Integer;
    SwitchBurstLevel: Integer;
    ScanSampleTicks: Integer;
    HeapSampleTicks: Integer;
    TicksSinceSwitch: Integer;
  end;

  TMaxCronWatchdogDiagnostics = record
    TickLagMs: Cardinal;
    QueueDepth: Integer;
    InFlightCallbacks: Integer;
    SwitchChurn: Integer;
    LastTickElapsedUs: Int64;
    MaxTickLagMs: Cardinal;
    MaxQueueDepth: Integer;
    MaxInFlightCallbacks: Integer;
    MaxSwitchChurn: Integer;
    TickLagBreached: Boolean;
    QueueDepthBreached: Boolean;
    InFlightCallbacksBreached: Boolean;
    SwitchChurnBreached: Boolean;
    AnyThresholdBreached: Boolean;
  end;

  TMaxCronMetricsSnapshot = record
    CapturedAtUtc: TDateTime;
    ConfiguredEngine: string;
    EffectiveEngine: string;
    AutoState: string;
    AutoSwitchCount: UInt64;
    TickEventsVisited: UInt64;
    HeapRebuildCount: UInt64;
    Watchdog: TMaxCronWatchdogDiagnostics;
  end;

  TmaxCron = class(TObject)
  private
    type
      TSchedulerEngine = (seScan, seHeap, seShadow, seAuto);
      TIntervalPassClock = record
        MonoUs, UtcUs, WallUs: Int64;
      end;

      TAutoSchedulerState = (asDisabled, asScanStable, asHeapTrial, asHeapStable);

      TAutoControllerConfig = record
        EwmaAlpha: Double;
        EnterMinEvents: Integer;
        ExitMaxEvents: Integer;
        EnterMaxDueDensity: Double;
        ExitMinDueDensity: Double;
        EnterMaxDirtyRate: Double;
        ExitMinDirtyRate: Double;
        EnterHoldTicks: Integer;
        ExitHoldTicks: Integer;
        TrialTicks: Integer;
        CooldownTicks: Integer;
        TrialFailCooldownBaseTicks: Integer;
        SwitchBudgetWindowTicks: Integer;
        SwitchBudgetMaxSwitches: Integer;
        SwitchBudgetCooldownTicks: Integer;
        PromoteRatio: Double;
        DemoteRatio: Double;
        DiagLogIntervalTicks: Integer;
      end;

      TCronHeapEntry = record
        DueAtUs: Int64;
        EventId: Int64;
      end;
  private
    fRequestedTimerBackend: TmaxCronTimerBackend;
    fActiveTimerBackend: TmaxCronTimerBackend;
    fDefaultInvokeMode: TmaxCronInvokeMode;
    fDefaultDayMatchMode: TmaxCronDayMatchMode;
    fDefaultDialect: TmaxCronDialect;
    fDefaultMisfirePolicy: TmaxCronMisfirePolicy;
    fDefaultMisfireCatchUpLimit: Cardinal;
    fDefaultsLock: TCriticalSection;
    fUsePooledThreadDispatch: Boolean;
    fTimer: ICronTickSource;
    fIntervalWakesDirty: Integer;
    fIntervalQueue: TCronDeadlineQueue;
    fLastCronPassKey: Int64;
    fCronHostZone: ICronZoneRules;
    fCronHostZoneRefreshTarget: ICronZoneRules;
    fCronHostZoneRefreshOwnerRev: Int64;
    fCronHostZoneRefreshOwnerThread: TThreadID;
    fCronHostZoneRefreshDone: TEvent;
    fCronHostZoneRefreshPending: Boolean;
    {$IFDEF MAXCRON_TESTS}
    fWallMapHighUs: Int64;
    {$ENDIF}
    fPreferredTimerResolution: TCronWaitResolution;
    fItems: TList<IMaxCronEvent>;
    fItemsById: TDictionary<Int64, Integer>;
    fItemsByName: TDictionary<string, Integer>;
    fHeapItems: TList<TCronHeapEntry>;
    fHeapIndexById: TDictionary<Int64, Integer>;
    fHeapDirty: Integer;
    fSchedulerEngine: TSchedulerEngine;
    fAutoEffectiveEngine: TSchedulerEngine;
    fAutoState: TAutoSchedulerState;
    fAutoLock: TCriticalSection;
    fAutoMutationCounter: Int64;
    fAutoMutationCursor: Int64;
    fAutoEnterHold: Integer;
    fAutoExitHold: Integer;
    fAutoTrialTicksRemaining: Integer;
    fAutoCooldownTicks: Integer;
    fAutoTrialFailLevel: Integer;
    fAutoTrialFailCooldownTicks: Integer;
    fAutoSwitchBudgetHits: Integer;
    fAutoControllerTick: UInt64;
    fAutoSwitchBudgetUntilTick: UInt64;
    fAutoSwitchHistory: TQueue<UInt64>;
    fAutoSwitchCount: UInt64;
    fAutoEventCountEwma: Double;
    fAutoDueDensityEwma: Double;
    fAutoDirtyRateEwma: Double;
    fAutoScanTickUsEwma: Double;
    fAutoHeapTickUsEwma: Double;
    fAutoScanBaselineUs: Double;
    fAutoScanSampleTicks: Integer;
    fAutoHeapSampleTicks: Integer;
    fAutoTicksSinceSwitch: Integer;
    fAutoSwitchBurstLevel: Integer;
    fAutoLastSwitchReason: string;
    fAutoDiagLogTicksUntilEmit: Integer;
    fAutoConfig: TAutoControllerConfig;
    fTickEventsVisited: UInt64;
    fHeapRebuildCount: UInt64;
    fWatchdogLock: TCriticalSection;
    fWatchdogMaxTickLagMs: Cardinal;
    fWatchdogMaxQueueDepth: Integer;
    fWatchdogMaxInFlightCallbacks: Integer;
    fWatchdogMaxSwitchChurn: Integer;
    fWatchdogSwitchWindowTicks: Integer;
    fWatchdogTickLagMs: Cardinal;
    fWatchdogTickLagUs: TCronInstantUs;
    fWatchdogLastTickElapsedUs: Int64;
    fGlobalDispatchLock: TCriticalSection;
    fGlobalMaxConcurrentCallbacks: Integer;
    fGlobalMaxDispatchPerSecond: Integer;
    fGlobalActiveCallbacks: Integer;
    fGlobalRateWindowStartTick, fGlobalRateWindowGeneration: UInt64;
    fGlobalRateWindowDispatches: Integer;
    fShutdownRequested: Integer;
    fDestroying: Integer;
    fDestroyError: TObject;
    fDestroyErrorAddress: Pointer;
    fItemsLock: TCriticalSection;
    fPendingFree: TList<IMaxCronEvent>;
    fNextId: Int64;
    fTickDepth: Integer;
    fTickQueued: Integer;
    fSharedState: IInterface;
    fScheduleStore, fRunCoordinator: IInterface; // Internal TCronInterfaceReference holders.
    fOnCoordinationError: TmaxCronCoordinationErrorProc;
    fHasRunCoordinator, fSharedRecoveryRequested, fSharedRecoveryBusy: Integer;
    fNextSharedRecoveryMonoUs, fRunCoordinatorGeneration: Int64;
    fAsyncKeepAlive: TList<IInterface>;
    fAsyncLock: TCriticalSection;
    function EventNameKey(const aName: string): string;
    function NormalizeEventName(const aName: string): string;
    function CreateDetachedEvent(const aNormalizedName: string; const aReservedId: Int64 = 0): IMaxCronEvent;
    procedure RegisterEventLocked(const aEvent: IMaxCronEvent);
    function FindIndexByNameLocked(const aName: string): Integer;
    function FindIndexByIdLocked(const aId: Int64): Integer;
    function TryGetEventByIdLocked(const aId: Int64; out aEventItem: IMaxCronEvent): Boolean;
    procedure IndexEventLocked(const aEventItem: IMaxCronEvent; const aIndex: Integer);
    procedure RemoveEventIndexLocked(const aEventItem: IMaxCronEvent);
    procedure ReindexFromLocked(const aStartIndex: Integer);
    procedure ConfigureSchedulerEngine;
    procedure ConfigureWatchdogSettings;
    procedure ConfigureAutoControllerSettings;
    function ClampAutoInt(const aValue, aMin, aMax: Integer): Integer;
    function ClampAutoFloat(const aValue, aMin, aMax: Double): Double;
    function TryReadAutoIntEnv(const aEnvName: string; out aValue: Integer): Boolean;
    function TryReadAutoFloatEnv(const aEnvName: string; out aValue: Double): Boolean;
    procedure MarkHeapDirty;
    function SchedulerEngineToText(const aEngine: TSchedulerEngine): string;
    function AutoStateToText(const aState: TAutoSchedulerState): string;
    function UpdateEwma(const aCurrent, aSample, aAlpha: Double): Double;
    function IsShutdownRequested: Boolean;
    function HasDispatchLimits: Boolean;
    function TryAcquireDispatchPermit(const aTimeoutMs: Cardinal; out aRateWindow: UInt64): Boolean;
    procedure ReleaseDispatchPermit(const aRefundWindow: UInt64);
    function GetWatchdogSwitchChurn: Integer;
    procedure UpdateWatchdogAfterTick(const aTickUs, aWallUs: TCronInstantUs; const aElapsedMicroseconds: Int64);
    procedure PruneAutoSwitchHistoryLocked(const aCurrentTick: UInt64; const aWindowTicks: Integer);
    function IsAutoSwitchBudgetExceededLocked(const aCurrentTick: UInt64; const aWindowTicks,
      aMaxSwitches: Integer): Boolean;
    function GetAutoSwitchBudgetCooldownTicksLocked(const aCurrentTick: UInt64): Integer;
    procedure ApplyAutoTrialFailureBackoff(const aBaseCooldownTicks: Integer);
    procedure SwitchAutoEffectiveEngine(const aEngine: TSchedulerEngine; const aReason: string);
    procedure EvaluateAutoController(const aEngineUsed: TSchedulerEngine; const aEventCount, aDueCount: Integer;
      const aElapsedMicroseconds: Int64);
    procedure RebuildHeapLocked;
    procedure HeapPushLocked(const aDueAtUs: Int64; const aEventId: Int64);
    function HeapPopLocked(out aEntry: TCronHeapEntry): Boolean;
    function HeapPeekLocked(out aEntry: TCronHeapEntry): Boolean;
    procedure HeapSiftUpLocked(const aIndex: Integer);
    procedure HeapSiftDownLocked(const aIndex: Integer);
    function HeapEntryLessThan(const aLeft, aRight: TCronHeapEntry): Boolean;
    procedure DoTickAtScan(const aNowUs: TCronInstantUs; const aHostZone: ICronZoneRules;
      const aHostZoneRev: Int64; out aDueCount: Integer; var aDispatchError: TObject);
    procedure DoTickAtHeap(const aNowUs: TCronInstantUs; const aHostZone: ICronZoneRules;
      const aHostZoneRev: Int64; out aDueCount: Integer; var aDispatchError: TObject);
    procedure ValidateShadowParity(const aNowUs: TCronInstantUs);
    procedure CollectScanDueIdsLocked(const aNowUs: TCronInstantUs; const aIds: TList<Int64>);
    procedure CollectHeapDueIdsLocked(const aNowUs: TCronInstantUs; const aIds: TList<Int64>);
    function Int64ListToText(const aIds: TList<Int64>): string;
    function DeleteLocked(const aIndex: Integer; out aRemoved: IMaxCronEvent): Boolean;
    procedure ClearLocked(out aRemoved: TArray<IMaxCronEvent>);
    procedure CompleteEventRemoval(const aRemoved: array of IMaxCronEvent);
    procedure AwaitRecoveryCommits;
    procedure TimerTimer(Sender: TObject);
    procedure CreateTimer(const aRequestedBackend: TmaxCronTimerBackend);
    procedure RequestSharedRecoveryCheck;
    procedure CheckSharedRecovery(const aMonoUs: Int64);
    procedure DoTick;
    function ComputeNextTickDelayUs: Int64;
    procedure WakeTimer;
    procedure SetIntervalWake(const aEventId, aWakeUs: Int64; const aHasDeadline: Boolean);
    procedure DispatchTickAt(const aClock: TIntervalPassClock; const aCalendarOncePerSecond: Boolean);
    procedure RestoreIntervalWakes(const aSnapshot: TArray<IMaxCronEvent>);
    procedure RestoreIntervalWakesByIds(const aIds: TList<Int64>);
    procedure RepairIntervalWakesIfNeeded;
    procedure MarkIntervalWakesDirty;
    procedure ProcessIntervalSnapshot(const aSnapshot: TArray<IMaxCronEvent>;
      const aClock: TIntervalPassClock; var aDispatchError: TObject);
    procedure RunIntervalSnapshot(const aSnapshot: TArray<IMaxCronEvent>;
      const aClock: TIntervalPassClock; var aDispatchError: TObject);
    procedure ExecuteIntervalTickIds(const aIds: TList<Int64>;
      const aClock: TIntervalPassClock; var aDispatchError: TObject);
    procedure DoIntervalTickAt(const aClock: TIntervalPassClock; var aDispatchError: TObject);
    function GetActiveTimerResolution: TmaxCronTimerResolution;
    procedure DoTickAtUs(const aNowUtcUs: TCronInstantUs; var aDispatchError: TObject);
    function RefreshCronHostZone(const aHostZone: ICronZoneRules;
      const aExpectedPreReadRev: Int64; out aHostZoneRev: Int64): Boolean;
    function SchedulerUtcNowUs: Int64;
    function TryCapturePersistenceClock(out aUtcUs, aMonoUs: Int64): Boolean;
    {$IFDEF MAXCRON_TESTS}
    class function UtcUsToWallUs(const aUtcUs: Int64): Int64; static;
    {$ENDIF}
    procedure QueueTick;
    procedure KeepAsyncAlive(const aAsync: IInterface);
    procedure ReleaseAsyncAlive(const aAsync: IInterface);
    procedure FlushPendingFree;
    procedure LeaveTick;
    procedure CollectPendingFreeLocked(out aReleased: TArray<IMaxCronEvent>);
    procedure SetDefaultInvokeMode(const aValue: TmaxCronInvokeMode);
    procedure SetDefaultDayMatchMode(const Value: TmaxCronDayMatchMode);
    procedure SetDefaultDialect(const Value: TmaxCronDialect);
    procedure SetDefaultMisfirePolicy(const aValue: TmaxCronMisfirePolicy);
    procedure SetDefaultMisfireCatchUpLimit(const Value: Cardinal);
    function SnapshotRunCoordinator(out aGeneration: Int64): IInterface;
    function GetRunCoordination(out aGeneration: Int64): IMaxCronRunCoordinator;
    function GetRunCoordinator: IMaxCronRunCoordinator;
    procedure SetRunCoordinator(const aCoordinator: IMaxCronRunCoordinator);
    function GetOnCoordinationError: TmaxCronCoordinationErrorProc;
    procedure SetOnCoordinationError(const aProc: TmaxCronCoordinationErrorProc);
    function GetScheduleStore: IMaxCronScheduleStore;
    procedure SetScheduleStore(const aStore: IMaxCronScheduleStore);
    function GetGlobalMaxConcurrentCallbacks: Integer;
    procedure SetGlobalMaxConcurrentCallbacks(const aValue: Integer);
    function GetGlobalMaxDispatchPerSecond: Integer;
    procedure SetGlobalMaxDispatchPerSecond(const aValue: Integer);

  public
    constructor Create; overload;
    constructor Create(const aTimerBackend: TmaxCronTimerBackend); overload;
    destructor Destroy; override;
    procedure FreeInstance; override;

    procedure Clear;

    Function Add(const aName: string): IMaxCronEvent; overload;
    Function Add(const aName, aEventPlan: string; const aOnScheduleEvent: TmaxCronNotifyEvent): IMaxCronEvent; overload;
    Function Add(const aName, aEventPlan: string; const aOnScheduleEvent: TmaxCronNotifyProc): IMaxCronEvent; overload;

    function AddInterval(const aName: string; const aIntervalMs: Cardinal;
      const aMode: TmaxCronIntervalMode = ivFixedRate): IMaxCronEvent; overload;
    function AddInterval(const aName: string; const aIntervalMs: Cardinal;
      const aOnScheduleEvent: TmaxCronNotifyEvent;
      const aMode: TmaxCronIntervalMode = ivFixedRate): IMaxCronEvent; overload;
    function AddInterval(const aName: string; const aIntervalMs: Cardinal;
      const aOnScheduleEvent: TmaxCronNotifyProc;
      const aMode: TmaxCronIntervalMode = ivFixedRate): IMaxCronEvent; overload;

    function Delete(const aId: Int64): boolean; overload;
    function Delete(const aName: string): boolean; overload;
    function Delete(event: IMaxCronEvent): boolean; overload;
    function Snapshot: TArray<IMaxCronEvent>;
    function TryGetAutoDiagnostics(out aDiagnostics: TMaxCronAutoDiagnostics): Boolean;
    function TryGetWatchdogDiagnostics(out aDiagnostics: TMaxCronWatchdogDiagnostics): Boolean;
    function GetMetricsSnapshot: TMaxCronMetricsSnapshot;
    function SaveScheduleState: Integer;
    function RestoreScheduleState(const aReplaceExisting: Boolean = True): Integer; overload;
    function RestoreScheduleState(const aReplaceExisting: Boolean;
      const aBinder: TmaxCronRestoreBinder): Integer; overload;
    function Shutdown(const aTimeoutMs: Cardinal; const aPolicy: TmaxCronShutdownPolicy = spWait): Boolean;

    property RequestedTimerBackend: TmaxCronTimerBackend read fRequestedTimerBackend;
    property ActiveTimerResolution: TmaxCronTimerResolution read GetActiveTimerResolution;
    property ActiveTimerBackend: TmaxCronTimerBackend read fActiveTimerBackend;
    property DefaultInvokeMode: TmaxCronInvokeMode read fDefaultInvokeMode write SetDefaultInvokeMode;
    property DefaultDayMatchMode: TmaxCronDayMatchMode read fDefaultDayMatchMode write SetDefaultDayMatchMode;
    property DefaultDialect: TmaxCronDialect read fDefaultDialect write SetDefaultDialect;
    property DefaultMisfirePolicy: TmaxCronMisfirePolicy read fDefaultMisfirePolicy write SetDefaultMisfirePolicy;
    property DefaultMisfireCatchUpLimit: Cardinal read fDefaultMisfireCatchUpLimit write SetDefaultMisfireCatchUpLimit;
    property ScheduleStore: IMaxCronScheduleStore read GetScheduleStore write SetScheduleStore;
    property RunCoordinator: IMaxCronRunCoordinator read GetRunCoordinator write SetRunCoordinator;
    property OnCoordinationError: TmaxCronCoordinationErrorProc read GetOnCoordinationError
      write SetOnCoordinationError;
    property GlobalMaxConcurrentCallbacks: Integer read GetGlobalMaxConcurrentCallbacks
      write SetGlobalMaxConcurrentCallbacks;
    property GlobalMaxDispatchPerSecond: Integer read GetGlobalMaxDispatchPerSecond
      write SetGlobalMaxDispatchPerSecond;

    {$IFDEF MAXCRON_TESTS}
    procedure TickAt(const aNow: TDateTime);
    procedure TickAtUs(const aNowUs: TCronInstantUs);
    procedure TickAtUtcUs(const aUtcUs: TCronInstantUs);
    function WallUsToUtcUsForTests(const aWallUs: Int64): Int64;
    function UtcNowUsForTests: Int64;
    procedure StartTimerForTests(const aIntervalMs: Cardinal);
    procedure SetTimerWaitHookForTests(const aHook: TCronTestWaitHook);
    procedure GetTimerDiagnosticsForTests(out aTicksDelivered, aSpinGuardHits, aTickExceptions: UInt64);
    procedure ResetTickMetricsForTests;
    procedure GetTickMetricsForTests(out aEventsVisited: UInt64; out aHeapRebuilds: UInt64);
    procedure GetEngineStateForTests(out aConfiguredEngine: string; out aEffectiveEngine: string;
      out aAutoState: string; out aSwitchCount: UInt64);
    {$ENDIF}
  end;

  // you can use this to show the user a preview ow what his schedule will look like.
function MakePreview(const SchedulePlan: string; out Dates: TDates; Limit: integer = 100): boolean; overload;
function MakePreview(const SchedulePlan: string; const Dialect: TmaxCronDialect; out Dates: TDates;
  Limit: integer = 100): boolean; overload;

/// Returns the current callback's run on this thread, or False and a default record.
function TryGetCurrentCronRun(out aRun: TMaxCronRunInfo): Boolean;

{$IFDEF MAXCRON_TESTS}
function MaxCronIntervalSelectForTests(const aZone: ICronZoneRules; const aFromLocalMs, aToLocalMs,
  aAnchorUtcMs, aIntervalMs, aLastDueIndex: Int64; const aMode: TmaxCronIntervalMode;
  const aPolicy: TmaxCronMisfirePolicy; const aLimit: Int64;
  out aAfter: Integer; out aNextIndex, aSkipThroughIndex: Int64): TArray<Int64>;
function MaxCronIntervalFirstUtcMsForTests(const aZone: ICronZoneRules; const aFromLocalMs: Int64): Int64;
function CurrentMaxCronOccurrenceForTests(out aUtcUs, aMonoDueUs: Int64): Boolean;
function GetMaxCronPersistenceClockForTests(out aUtcUs, aMonoUs: Int64): Boolean;
function GetMaxCronExcludedDatesForTests(const aEvent: IMaxCronEvent): TArray<Integer>;
procedure SetMaxCronMonotonicClockHook(const aHook: TmaxCronClockHook);
function OpenMaxCronSettleTicketForTests(const aEvent: IMaxCronEvent;
  const aThroughUs: Int64; const aThroughAtSettle: Boolean = False): UInt64;
procedure SettleMaxCronTicketForTests(const aEvent: IMaxCronEvent; const aSeq: UInt64);
procedure MarkMaxCronSettledForTests(const aEvent: IMaxCronEvent; const aThroughUs: Int64);
procedure ResetMaxCronLedgerForTests(const aEvent: IMaxCronEvent; const aThroughUs: Int64);
procedure SetMaxCronUtcClockHook(const aHook: TmaxCronClockHook);
procedure SetMaxCronWallClockHook(const aHook: TmaxCronClockHook);
procedure SetMaxCronAsyncCallHook(const aHook: TmaxCronAsyncCallHook);
procedure SetMaxCronBeforeQueuedAcquireHook(const aHook: TmaxCronBeforeQueuedAcquireHook);
procedure SetMaxCronBeforeDispatchHook(const aHook: TmaxCronBeforeDispatchHook);
procedure SetMaxCronRetrySleepHook(const aHook: TmaxCronRetrySleepHook);
type
  TMaxCronExecutionCountsForTests = record
    Admitted, Completed, RolledBack, Discarded, LostClaims, StaleFinishes, Leaked,
      OrphanedFollowers: Integer;
  end;
  TMaxCronSaveEligibilityCountsForTests = record
    EntriesScanned, SlotsEvaluated, EvalPasses: Int64;
  end;
  TmaxCronDestroyDrainHook = reference to procedure(const aPhase: Integer);
  TmaxCronAdmissionHook = reference to procedure(const aEvent: IMaxCronEvent; const aPoint: Integer);
  TmaxCronAfterResolveHostZoneHook = reference to procedure(const aCron: TmaxCron);
  TmaxCronRefreshWaitHook = reference to procedure(const aCron: TmaxCron; const aPhase: Integer);
  TmaxCronSaveEligibilityEvalHook = reference to procedure(const aEvent: IMaxCronEvent; const aPass: Integer);

const
  cCronBeforeExecutionForTests = 1;
  cCronSlotAcquiredForTests = 2;
  cCronCheckGateForTests = 3;
  cCronBeforePublishForTests = 4;
  cCronBeforePendingPublishForTests = 6;
  cCronPermitWaitForTests = 7;
  cCronWorkerClaimForTests = 8;
  cCronPreviewStepForTests = 9;
  cCronRecoveryGateForTests = 10;
  cCronRecoveryDrainWaitForTests = 11;
  cCronAfterSlotReleaseForTests = 12;
  cCronAfterIntervalSelectForTests = 13;
  cCronRefreshWaitEnterForTests = 0;
  cCronRefreshWaitSignaledForTests = 1;
  cCronRefreshWaitTimedOutForTests = 2;

procedure SetMaxCronAdmissionHook(const aHook: TmaxCronAdmissionHook);
procedure ResetMaxCronExecutionCountsForTests;
function GetMaxCronExecutionCountsForTests: TMaxCronExecutionCountsForTests;
function GetMaxCronLiveExecutionsForTests(const aCron: TmaxCron): Integer;
function GetMaxCronPendingFreeCountForTests(const aCron: TmaxCron): Integer;
function MaxCronLocksAvailableForTests(const aCron: TmaxCron): Boolean;
function MaxCronEventLockAvailableForTests(const aEvent: IMaxCronEvent): Boolean;
function GetMaxCronExecutionChargesForTests(const aEvent: IMaxCronEvent): UInt64;
function GetMaxCronCompletedThroughForTests(const aEvent: IMaxCronEvent): Int64;
function TryGetMaxCronStoredDueUtcUsForTests(const aEvent: IMaxCronEvent;
  out aDueUtcUs: Int64; out aDueHostZoneName: string): Boolean;
function GetMaxCronHostZoneInfoForTests(const aCron: TmaxCron;
  out aHostZoneName: string; out aHostZoneRev: Int64; out aRefreshPending: Boolean): Boolean;
procedure KeepMaxCronAsyncAliveForTests(const aCron: TmaxCron; const aReference: IInterface);
procedure SetMaxCronDestroyDrainHook(const aHook: TmaxCronDestroyDrainHook);
procedure SetMaxCronBeforeSaveEventHook(const aHook: TmaxCronBeforeSaveEventHook);
procedure SetMaxCronSaveEligibilityEvalHook(const aHook: TmaxCronSaveEligibilityEvalHook);
procedure ResetMaxCronSaveEligibilityCountsForTests;
function GetMaxCronSaveEligibilityCountsForTests: TMaxCronSaveEligibilityCountsForTests;
procedure SetMaxCronAfterResolveHostZoneHook(const aHook: TmaxCronAfterResolveHostZoneHook);
procedure SetMaxCronRefreshWaitHook(const aHook: TmaxCronRefreshWaitHook);
procedure SetMaxCronRefreshWaitTimeoutForTests(const aTimeoutMs: Cardinal);
procedure SetMaxCronFailCreatePointForTests(const aPoint: Integer);
procedure SetMaxCronFailHeapRebuildForTests(const aFailOnEntry: Integer);
procedure GetMaxCronHeapCountsForTests(const aCron: TmaxCron; out aHeapCount, aIndexCount: Integer);
{$IFNDEF FPC}
function ExchangeMaxCronThreadDispatchPoolForTests(const aPool: TThreadPool): TThreadPool;
{$ENDIF}
procedure GetMaxCronNamedSearchForTests(const aEvent: IMaxCronEvent; out aCalls, aAttempts: Integer);
procedure SetMaxCronNamedFastPathForTests(const aEnabled: Boolean);
function FindMaxCronNamedInstantForTests(const aEvent: IMaxCronEvent; const aBaseUtcMs: Int64;
  out aUtcMs: Int64): Integer;
function FindMaxCronNamedSearchForTests(const aEvent: IMaxCronEvent; const aBaseUtcMs: Int64;
  out aUtcMs, aProvenUtcMs: Int64; out aSteps: Integer): Integer;
{$ENDIF}

/// Floor / ceiling division for aDivisor > 0, including negative aValue.
function CronFloorDiv(const aValue, aDivisor: Int64): Int64;
function CronCeilDiv(const aValue, aDivisor: Int64): Int64;
/// Nearest millisecond, ties to even. NaN/<=0 => 0; >=2958466 days saturates.
function CronDateTimeToMs(const aValue: TDateTime): Int64;
function CronDateTimeToInstantUs(const aValue: TDateTime): TCronInstantUs;
/// Builds the same Double as EncodeDateTime for the decoded fields.
function CronMsToDateTime(const aMs: Int64): TDateTime;
function CronSecondToDateTime(const aSecond: Int64): TDateTime;
function CronInstantFloorSecond(const aValue: TCronInstantUs): Int64;
/// Display/persistence only: floors to whole milliseconds.
function CronInstantUsToDateTime(const aValue: TCronInstantUs): TDateTime;

implementation

uses
  {$IFDEF FPC}
  DateUtils, Math, StrUtils, System.Diagnostics, System.Threading,
  {$ELSE}
  System.DateUtils, System.Diagnostics, System.Math, System.StrUtils,
  {$IFNDEF MAXCRON_TESTS}
  System.Threading,
  {$ENDIF}
  {$ENDIF}
  maxCron.Internal.Text;

function CronLocalNowDateTime: TDateTime;
begin
  {$IFDEF MSWINDOWS}
  Result := Now;
  {$ELSE}
  Result := CronInstantUsToDateTime(CronPreciseLocalNowUs);
  {$ENDIF}
end;

function CronFloorDiv(const aValue, aDivisor: Int64): Int64;
begin
  Result := maxCron.Plan.CronFloorDiv(aValue, aDivisor);
end;

function CronCeilDiv(const aValue, aDivisor: Int64): Int64;
begin
  Result := maxCron.Plan.CronCeilDiv(aValue, aDivisor);
end;

function CronDateTimeToMs(const aValue: TDateTime): Int64;
begin
  Result := maxCron.Plan.CronDateTimeToMs(aValue);
end;

function CronDateTimeToInstantUs(const aValue: TDateTime): TCronInstantUs;
begin
  Result := maxCron.Plan.CronDateTimeToInstantUs(aValue);
end;

function CronMsToDateTime(const aMs: Int64): TDateTime;
begin
  Result := maxCron.Plan.CronMsToDateTime(aMs);
end;

function CronSecondToDateTime(const aSecond: Int64): TDateTime;
begin
  Result := maxCron.Plan.CronSecondToDateTime(aSecond);
end;

function CronInstantFloorSecond(const aValue: TCronInstantUs): Int64;
begin
  Result := maxCron.Plan.CronInstantFloorSecond(aValue);
end;

function CronInstantUsToDateTime(const aValue: TCronInstantUs): TDateTime;
begin
  Result := maxCron.Plan.CronInstantUsToDateTime(aValue);
end;

{$IFDEF MAXCRON_TESTS}
var
  gMaxCronMonotonicClockHook: TmaxCronClockHook = nil;
  gMaxCronWallClockHook: TmaxCronClockHook = nil;
  gMaxCronUtcClockHook: TmaxCronClockHook = nil;
  gMaxCronRetrySleepHook: TmaxCronRetrySleepHook = nil;
  gMaxCronNamedFastPathForTests: Boolean = True;
  gMaxCronAsyncCallHook: TmaxCronAsyncCallHook = nil;
  gMaxCronBeforeQueuedAcquireHook: TmaxCronBeforeQueuedAcquireHook = nil;
  gMaxCronAdmissionHook: TmaxCronAdmissionHook = nil;
  gMaxCronDestroyDrainHook: TmaxCronDestroyDrainHook = nil;
  gMaxCronExecutionCountsForTests: TMaxCronExecutionCountsForTests;
  gMaxCronSaveEligibilityCountsForTests: TMaxCronSaveEligibilityCountsForTests;
  gMaxCronBeforeDispatchHook: TmaxCronBeforeDispatchHook = nil;
  gMaxCronBeforeSaveEventHook: TmaxCronBeforeSaveEventHook = nil;
  gMaxCronSaveEligibilityEvalHook: TmaxCronSaveEligibilityEvalHook = nil;
  gMaxCronAfterResolveHostZoneHook: TmaxCronAfterResolveHostZoneHook = nil;
  gMaxCronRefreshWaitHook: TmaxCronRefreshWaitHook = nil;
  gMaxCronRefreshWaitTimeoutMs: Cardinal = 50;
  gMaxCronFailCreatePointForTests: Integer = 0;
  gMaxCronFailHeapRebuildForTests: Integer = 0;
  {$IFNDEF FPC}
  gMaxCronThreadDispatchPoolForTests: TThreadPool = nil;
  {$ENDIF}

{$IFNDEF FPC}
function ExchangeMaxCronThreadDispatchPoolForTests(const aPool: TThreadPool): TThreadPool;
begin
  Result := gMaxCronThreadDispatchPoolForTests;
  gMaxCronThreadDispatchPoolForTests := aPool;
end;

function GetMaxCronThreadDispatchPoolForTests: TThreadPool;
begin
  Result := gMaxCronThreadDispatchPoolForTests;
  if Result = nil then
    Result := TThreadPool.Default;
end;
{$ENDIF}

procedure SetMaxCronMonotonicClockHook(const aHook: TmaxCronClockHook);
begin
  gMaxCronMonotonicClockHook := aHook;
end;

procedure SetMaxCronUtcClockHook(const aHook: TmaxCronClockHook);
begin
  gMaxCronUtcClockHook := aHook;
end;

procedure SetMaxCronWallClockHook(const aHook: TmaxCronClockHook);
begin
  gMaxCronWallClockHook := aHook;
end;

procedure SetMaxCronAsyncCallHook(const aHook: TmaxCronAsyncCallHook);
begin
  gMaxCronAsyncCallHook := aHook;
end;

procedure SetMaxCronBeforeQueuedAcquireHook(const aHook: TmaxCronBeforeQueuedAcquireHook);
begin
  gMaxCronBeforeQueuedAcquireHook := aHook;
end;

procedure SetMaxCronBeforeDispatchHook(const aHook: TmaxCronBeforeDispatchHook);
begin
  gMaxCronBeforeDispatchHook := aHook;
end;

procedure SetMaxCronRetrySleepHook(const aHook: TmaxCronRetrySleepHook);
begin
  gMaxCronRetrySleepHook := aHook;
end;

procedure SetMaxCronBeforeSaveEventHook(const aHook: TmaxCronBeforeSaveEventHook);
begin
  gMaxCronBeforeSaveEventHook := aHook;
end;

procedure SetMaxCronSaveEligibilityEvalHook(const aHook: TmaxCronSaveEligibilityEvalHook);
begin
  gMaxCronSaveEligibilityEvalHook := aHook;
end;

procedure ResetMaxCronSaveEligibilityCountsForTests;
begin
  TInterlocked.Exchange(gMaxCronSaveEligibilityCountsForTests.EntriesScanned, 0);
  TInterlocked.Exchange(gMaxCronSaveEligibilityCountsForTests.SlotsEvaluated, 0);
  TInterlocked.Exchange(gMaxCronSaveEligibilityCountsForTests.EvalPasses, 0);
end;

function GetMaxCronSaveEligibilityCountsForTests: TMaxCronSaveEligibilityCountsForTests;
begin
  Result.EntriesScanned := TInterlocked.CompareExchange(gMaxCronSaveEligibilityCountsForTests.EntriesScanned, 0, 0);
  Result.SlotsEvaluated := TInterlocked.CompareExchange(gMaxCronSaveEligibilityCountsForTests.SlotsEvaluated, 0, 0);
  Result.EvalPasses := TInterlocked.CompareExchange(gMaxCronSaveEligibilityCountsForTests.EvalPasses, 0, 0);
end;

procedure SetMaxCronAfterResolveHostZoneHook(const aHook: TmaxCronAfterResolveHostZoneHook);
begin
  gMaxCronAfterResolveHostZoneHook := aHook;
end;

procedure SetMaxCronRefreshWaitHook(const aHook: TmaxCronRefreshWaitHook);
begin
  gMaxCronRefreshWaitHook := aHook;
end;

procedure SetMaxCronRefreshWaitTimeoutForTests(const aTimeoutMs: Cardinal);
begin
  if aTimeoutMs = 0 then
    gMaxCronRefreshWaitTimeoutMs := 50
  else
    gMaxCronRefreshWaitTimeoutMs := aTimeoutMs;
end;

procedure SetMaxCronFailCreatePointForTests(const aPoint: Integer);
begin
  gMaxCronFailCreatePointForTests := aPoint;
end;

procedure SetMaxCronFailHeapRebuildForTests(const aFailOnEntry: Integer);
begin
  TInterlocked.Exchange(gMaxCronFailHeapRebuildForTests, aFailOnEntry);
end;

procedure GetMaxCronHeapCountsForTests(const aCron: TmaxCron; out aHeapCount, aIndexCount: Integer);
begin
  aHeapCount := 0;
  aIndexCount := 0;
  if aCron = nil then
    Exit;
  aCron.fItemsLock.Acquire;
  try
    aHeapCount := aCron.fHeapItems.Count;
    aIndexCount := aCron.fHeapIndexById.Count;
  finally
    aCron.fItemsLock.Release;
  end;
end;
{$ENDIF}

type
  PMaxCronRunInfo = ^TMaxCronRunInfo;

threadvar
  gMaxCronExecutingCron: Pointer;
  gMaxCronRecoveryGate: Pointer;
  gMaxCronCurrentRun: Pointer; // points to the active ExecuteOnce stack frame
  {$IFDEF MAXCRON_TESTS}
  gMaxCronPersistenceClockValid: Boolean;
  gMaxCronPersistenceUtcUs, gMaxCronPersistenceMonoUs: Int64;
  gMaxCronOccurrenceValid: Boolean;
  gMaxCronOccurrenceUtcUs, gMaxCronOccurrenceMonoUs: Int64;
  {$ENDIF}

type
  TCronDispatchTicket = record
    RunGeneration, SettleSeq, ManualSeq, PauseGeneration, ExecutionGeneration: UInt64;
    CronEligibilityRevision: UInt64;
    InlineBatchId: UInt64;
    ScheduledUtcUs: TCronInstantUs;
    Kind: TmaxCronRunKind; // Default(TCronDispatchTicket) describes a scheduled run.
    DetachedInterval: Boolean;
    Recovery: Boolean;
    RecoverySeq, RecoveryScheduleGeneration, RecoveryConfigurationGeneration: UInt64;
    RecoveryCoordinatorGeneration: Int64;
  end;
  {$SCOPEDENUMS ON}
  TCronExecutionState = (cesNew, cesQueued, cesPending, cesLaunching, cesClaimed, cesRunning,
    cesCompleted, cesRolledBack, cesDiscarded);
  TCronAdmission = (cadNotAdmitted, cadAdmitted, cadClosed);
  TCronContinuationKind = (cckNone, cckActive, cckRearm);
  {$SCOPEDENUMS OFF}

  TCronExecution = class;
  ICronExecution = interface
    ['{CEF6CD13-ED87-4A8F-A825-4CA6B65970F5}']
    function AsObject: TCronExecution;
  end;

  TCronScheduleClockKind = (sckNone, sckUtc, sckMonoUtc, sckMonoUtcWall, sckUtcMono,
    sckMono, sckWall, sckWallMono);

  TCronClockState = record
    ScheduleGeneration, EligibilityRevision, RecoveryGeneration, IntervalGeneration: UInt64;
    NumOfDue, NumOfExecutions: UInt64;
    EventId, LastCronDueMs, NextCronDueMs, DueBaseUtcMs, ResolveFromUtcMs: Int64;
    IntervalDueUs, IntervalDueUtcUs, HostZoneRevision: Int64;
    Enabled, PendingDestroy, Paused, IntervalHasDeadline, AwaitingCompletion: Boolean;
    ContinuationKind: TCronContinuationKind;
  end;

  TCronScheduleClock = record
    Kind: TCronScheduleClockKind;
    State: TCronClockState;
    Clock: TmaxCron.TIntervalPassClock;
  end;

  TCronRestoredDue = record
    LastDueUtcMs, NextDueUtcMs, BaseUtcMs, ResolveFromUtcMs: Int64;
    LastExecution, NextSchedule: TDateTime;
    HostZone, SearchZone: ICronZoneRules;
    NeedsResolve: Boolean;
  end;

  TCronTimeZoneKind = (ctzLocal, ctzUtc, ctzFixedOffset, ctzNamed);

  TCronSearchOverrides = record
    Scheduler: TCronSchedulePlan;
    HostZone: ICronZoneRules;
    OverrideValidity: Boolean;
    ValidFrom, ValidTo: TDateTime;
    OverrideWeekdaysOnly: Boolean;
    WeekdaysOnly: Boolean;
    OverrideExcludedDates: Boolean;
    ExcludedDateSerials: TArray<Integer>;
    OverrideHolidayDays: Boolean;
    HolidayDays: TMaxCronHolidayDaySet;
    OverrideBlackoutStart: Boolean;
    BlackoutStartTime: TDateTime;
    OverrideBlackoutEnd: Boolean;
    BlackoutEndTime: TDateTime;
    OverrideDayMatchMode: Boolean;
    DayMatchMode: TmaxCronDayMatchMode;
    OverrideTimeZone: Boolean;
    TimeZoneKind: TCronTimeZoneKind;
    EventZone: ICronZoneRules;
    OverrideDstSpring: Boolean;
    DstSpringPolicy: TmaxCronDstSpringPolicy;
    OverrideDstFall: Boolean;
    DstFallPolicy: TmaxCronDstFallPolicy;
    OverrideExceptPlan: Boolean;
    ExceptPlan: string;
  end;

  TCronSearchOutcome = record
    FindResult: TFindNextScheduleResult;
    NextDueUtcMs, ResolveFromUtcMs, DueBaseUtcMs: Int64;
    NextSchedule: TDateTime;
    ConvertedLocalTime: TDateTime;
    HasNextSchedule: Boolean;
    SetEventZone: Boolean;
    EventZone, DueHostZone: ICronZoneRules;
    SearchCalls, SearchAttempts, FastSearchAttempts: Integer;
  end;

  TCronStagedCronSearch = record
    Ready: Boolean;
    State: TCronClockState;
    BaseUtcMs, RetryBaseUtcMs, ConvertUtcMs: Int64;
    ContinuationKind: TCronContinuationKind;
    UseRearmCursor: Boolean;
    HostZonePtr: Pointer;
    OverrideValidity: Boolean;
    ValidFrom, ValidTo: TDateTime;
    OverrideDayMatchMode: Boolean;
    DayMatchMode: TmaxCronDayMatchMode;
    Outcome: TCronSearchOutcome;
  end;

  TCronStagedIntervalAnchor = record
    Ready: Boolean;
    ValidFrom, ValidTo: TDateTime;
    CandidateUtcUs, AnchorUs, HostZoneRevision: Int64;
  end;

  TCronStagedExpiredTickets = record
    Ready: Boolean;
    ValidFrom, ValidTo: TDateTime;
    RunGeneration, HeadSeq: UInt64;
    HostZoneRevision: Int64;
    IntervalMs: Cardinal;
    EntryCount: Integer;
    Eligible: TArray<Boolean>;
  end;

  TCronStagedTicketEligibility = record
    Ready: Boolean;
    ScheduleGeneration, EligibilityRevision: UInt64;
    ScheduledUtcUs, HostZoneRevision: Int64;
    Eligible: Boolean;
  end;

  PCronDeferredZones = ^TCronDeferredZones;
  TCronDeferredZones = record
    Items: array[0..7] of ICronZoneRules;
    Count: Integer;
    procedure ParkLocked(var aZone: ICronZoneRules); inline;
    procedure MoveIntoLocked(var aDest, aSrc: ICronZoneRules); inline;
    procedure ReleaseAll;
  end;

  TCronSettleEntry = record
    ThroughUs, MonoDueUs, DueUtcUs: Int64;
    IntervalGeneration, BatchInlineId: UInt64;
    IntervalBatchAnchorMs: Int64;
    BatchOverlap: TmaxCronOverlapMode;
    SelectedBeforeExpiry, ExecutionReserved, DetachedReplay, DetachedPending: Boolean;
    Settled, ThroughAtSettle, ExecutionStarted: Boolean;
  end;

  // Logical zero is the first unsettled ticket. The ring makes both ends
  // cheap to remove and leaves all reserved slots available to Add.
  TCronSettleEntries = record
  private
    fItems: TArray<TCronSettleEntry>;
    fHead, fCount: Integer;
    function PhysicalIndex(const aIndex: Integer): Integer; inline;
    function GetCapacity: Integer; inline;
    procedure SetCapacity(const aCapacity: Integer);
    function GetItem(const aIndex: Integer): TCronSettleEntry; inline;
    procedure SetItem(const aIndex: Integer; const aEntry: TCronSettleEntry); inline;
  public
    procedure Reserve(const aRequired: Int64);
    procedure Add(const aEntry: TCronSettleEntry);
    procedure RemoveFirst(const aCount: Integer);
    procedure RemoveLast;
    procedure Clear;
    property Count: Integer read fCount;
    property Capacity: Integer read GetCapacity;
    property Items[const aIndex: Integer]: TCronSettleEntry read GetItem write SetItem; default;
  end;

  // Ring FIFO for pending serialized executions. Vacated slots are always nilled
  // so neither Delphi nor FPC can retain a completed execution or its event.
  TCronExecutionQueue = record
  private
    fItems: TArray<ICronExecution>;
    fHead, fCount: Integer;
    fDeadPrefixCount: Integer;
    function PhysicalIndex(const aIndex: Integer): Integer; inline;
    function GetCapacity: Integer; inline;
    procedure SetCapacity(const aCapacity: Integer);
  public
    procedure Reserve(const aRequired: Int64);
    procedure Enqueue(const aItem: ICronExecution);
    function Dequeue: ICronExecution;
    function PeekObject: TCronExecution;
    function ItemObject(const aIndex: Integer): TCronExecution;
    procedure RotateFrontToBack;
    property Count: Integer read fCount;
    property Capacity: Integer read GetCapacity;
    property DeadPrefixCount: Integer read fDeadPrefixCount write fDeadPrefixCount;
  end;

  TCronPendingSlot = record
    Detached: Boolean;
    SettleSeq: UInt64;
    Reserved: Boolean;
  end;

  TCronPendingSlotQueue = record
  private
    fItems: TArray<TCronPendingSlot>;
    fHead, fCount: Integer;
    function PhysicalIndex(const aIndex: Integer): Integer; inline;
    procedure SetCapacity(const aCapacity: Integer);
  public
    procedure Reserve(const aRequired: Int64);
    procedure Enqueue(const aItem: TCronPendingSlot);
    function Dequeue: TCronPendingSlot;
    function Peek: TCronPendingSlot; inline;
    procedure Clear;
    property Count: Integer read fCount;
  end;

  TCronSaveEligibilityInput = record
    BatchAnchorMs, SlotMs: Int64;
    NeedsCheck: Boolean;
  end;

  // Ring buffer of precomputed interval eligibility results keyed by settle
  // sequence [HeadSeq, EndSeq) so save retries drop drained head entries in O(1)
  // and evaluate only newly appended tail entries.
  TCronSaveEligibilityCache = record
  private
    fItems: TArray<Boolean>;
    fHead, fCount: Integer;
    fHeadSeq: UInt64;
    function PhysicalIndex(const aIndex: Integer): Integer; inline;
    procedure SetCapacity(const aCapacity: Integer);
    function GetItem(const aIndex: Integer): Boolean; inline;
  public
    procedure Reset(const aHeadSeq: UInt64);
    procedure AdvanceHead(const aNewHeadSeq: UInt64);
    procedure Reserve(const aRequired: Int64);
    procedure Append(const aValue: Boolean); inline;
    function EndSeq: UInt64; inline;
    property HeadSeq: UInt64 read fHeadSeq;
    property Count: Integer read fCount;
    property Items[const aIndex: Integer]: Boolean read GetItem; default;
  end;

  ICronSharedState = interface
    ['{6A7A6429-48F6-4F7A-854A-55C8DFA7FC31}']
    procedure Detach;
    function IsAlive: Boolean;
    function TryGetDefaultInvokeMode(out aInvokeMode: TmaxCronInvokeMode): Boolean;
    function TryGetDefaultDayMatchMode(out aDayMatchMode: TmaxCronDayMatchMode): Boolean;
    function TryGetMisfireDefaults(out aMisfirePolicy: TmaxCronMisfirePolicy; out aCatchUpLimit: Cardinal): Boolean;
    function UtcNowUs: Int64;
    function GetInFlightCount: Integer;
    procedure EnterRecoveryCommit;
    procedure LeaveRecoveryCommit;
    procedure AwaitRecoveryCommits(const aEvent: IMaxCronEvent);
    procedure CloseAdmission;
    function IsAdmissionClosed: Boolean;
    function TryEnterLive(out aOwnerPointer: Pointer): Boolean;
    procedure LeaveLive;
    function GetLiveCount: Integer;
    procedure EnterRunning;
    procedure LeaveRunning;
    function GetRunningCount: Integer;
    procedure IncrementCallbackDepth;
    procedure DecrementCallbackDepth;
    function GetCallbackDepth: Integer;
    procedure Attach(const aOwner: TmaxCron);
    procedure MarkHeapDirty;
    procedure MarkIntervalWakesDirty;
    function GetCronHostZoneRevision: Int64;
    function IncrementCronHostZoneRevision: Int64;
    procedure PublishIntervalWake(const aEventId, aWakeUs: Int64; const aHasDeadline: Boolean);
    procedure KeepAsyncAlive(const aAsync: IInterface);
    procedure ReleaseAsyncAlive(const aAsync: IInterface);
    procedure FlushPendingFree;
    procedure ExecuteQueuedTick;
    procedure ResetTickQueued;
    function ShouldUsePooledThreadDispatch: Boolean;
    function HasDispatchLimits: Boolean;
    function AcquireDispatchPermit(const aTimeoutMs: Cardinal; out aRateWindow: UInt64): Boolean;
    procedure ReleaseDispatchPermit(const aRefundWindow: UInt64);
    function IsShutdownRequested: Boolean;
    function GetRunCoordination(out aGeneration: Int64): IMaxCronRunCoordinator;
    function GetRunCoordinatorGeneration: Int64;
    function GetOnCoordinationError: TmaxCronCoordinationErrorProc;
    function HasRunCoordinator: Boolean;
    procedure RequestSharedRecoveryCheck;
  end;

  TCronSharedState = class(TInterfacedObject, ICronSharedState)
  private
    fLock: TCriticalSection;
    fOwner: TmaxCron;
    fInFlight, fRecoveryCommits: Integer;
    fCallbackDepth: Integer;
    fAdmissionClosed: Integer;
    fLiveExecutions: Integer;
    fRunningExecutions: Integer;
    fCronHostZoneRevision: Int64;
    function TryAcquireOwner(out aOwner: TmaxCron): Boolean;
    procedure ReleaseOwner;
  public
    constructor Create(const aOwner: TmaxCron);
    destructor Destroy; override;
    procedure Detach;
    procedure Attach(const aOwner: TmaxCron);
    function IsAlive: Boolean;
    function TryGetDefaultInvokeMode(out aInvokeMode: TmaxCronInvokeMode): Boolean;
    function TryGetDefaultDayMatchMode(out aDayMatchMode: TmaxCronDayMatchMode): Boolean;
    function TryGetMisfireDefaults(out aMisfirePolicy: TmaxCronMisfirePolicy; out aCatchUpLimit: Cardinal): Boolean;
    function UtcNowUs: Int64;
    function GetInFlightCount: Integer;
    procedure EnterRecoveryCommit;
    procedure LeaveRecoveryCommit;
    procedure AwaitRecoveryCommits(const aEvent: IMaxCronEvent);
    procedure CloseAdmission;
    function IsAdmissionClosed: Boolean;
    function TryEnterLive(out aOwnerPointer: Pointer): Boolean;
    procedure LeaveLive;
    function GetLiveCount: Integer;
    procedure EnterRunning;
    procedure LeaveRunning;
    function GetRunningCount: Integer;
    procedure IncrementCallbackDepth;
    procedure DecrementCallbackDepth;
    function GetCallbackDepth: Integer;
    procedure MarkHeapDirty;
    procedure MarkIntervalWakesDirty;
    function GetCronHostZoneRevision: Int64;
    function IncrementCronHostZoneRevision: Int64;
    procedure PublishIntervalWake(const aEventId, aWakeUs: Int64; const aHasDeadline: Boolean);
    procedure KeepAsyncAlive(const aAsync: IInterface);
    procedure ReleaseAsyncAlive(const aAsync: IInterface);
    procedure FlushPendingFree;
    procedure ExecuteQueuedTick;
    procedure ResetTickQueued;
    function ShouldUsePooledThreadDispatch: Boolean;
    function HasDispatchLimits: Boolean;
    function AcquireDispatchPermit(const aTimeoutMs: Cardinal; out aRateWindow: UInt64): Boolean;
    procedure ReleaseDispatchPermit(const aRefundWindow: UInt64);
    function IsShutdownRequested: Boolean;
    function GetRunCoordination(out aGeneration: Int64): IMaxCronRunCoordinator;
    function GetRunCoordinatorGeneration: Int64;
    function GetOnCoordinationError: TmaxCronCoordinationErrorProc;
    function HasRunCoordinator: Boolean;
    procedure RequestSharedRecoveryCheck;
  end;

  TmaxCronEvent = class;

  ICronEventInternal = interface
    ['{E5E7D6F4-98F9-4E4B-8B5C-8A6F9026C8D4}']
    function AsEventObject: TmaxCronEvent;
  end;

  // Snapshot an internal holder under a lock. Access to the actual user
  // interface, including its AddRef and Release, belongs outside the lock.
  ICronInterfaceReference = interface
    function GetValue: IInterface;
    function Identity: Pointer;
  end;

  TCronInterfaceReference = class(TInterfacedObject, ICronInterfaceReference)
  private
    fValue: IInterface;
  public
    constructor Create(const aValue: IInterface);
    function GetValue: IInterface;
    function Identity: Pointer;
    procedure FreeInstance; override;
  end;

  // The event lock only handles references to this library-owned object.
  ICronHolidayReference = interface
    function GetCalendar: IMaxCronHolidayCalendar;
  end;

  TCronHolidayReference = class(TInterfacedObject, ICronHolidayReference)
  private
    fCalendar: IMaxCronHolidayCalendar;
  public
    constructor Create(const aCalendar: IMaxCronHolidayCalendar);
    procedure FreeInstance; override;
    function GetCalendar: IMaxCronHolidayCalendar;
  end;

  TCronCleanupError = record
    Error: TObject;
    Address: Pointer;
    procedure Capture;
    procedure RaiseIfAny;
  end;

  TCronIntervalWindow = record
    Zone: ICronZoneRules;
    FromLocalMs, ToLocalMs: Int64;
  end;

  TCronIntervalPreview = record
    Window: TCronIntervalWindow;
    AnchorUs, LatenessUs: Int64;
    IntervalMs, CatchUpLimit: Cardinal;
    Mode: TmaxCronIntervalMode;
    Policy: TmaxCronMisfirePolicy;
    AlignResumeAnchor: Boolean;
  end;

  TCronPreviewQuery = record
    Runs: TMaxCronPreviewRuns;
    NowUs, StartUs, EndUs, Remaining: Int64;
    ScheduleGeneration: UInt64;
    LimitedExecutions: Boolean;
    Count, Limit: Integer;
    function Full: Boolean;
    function Append(const aDueUs: Int64; const aZone: ICronZoneRules): Boolean;
  end;

  TCronSearchProxy = class;

  TmaxCronEvent = class(TInterfacedObject, IMaxCronEvent, IMaxCronIntervalEvent, ICronEventInternal)
  private
    type
      {$SCOPEDENUMS ON}
      TCronScheduleKind = (Cron, Interval);
      {$SCOPEDENUMS OFF}
  private
    fSharedState: ICronSharedState;
    fRegistered: Boolean;
    fScheduler: TCronSchedulePlan;
    fCachedSearchPlan: TCronSchedulePlan;
    fCompiledPlanRevision: UInt64;
    fCachedSearchPlanRevision: UInt64;
    fScheduleKind: TCronScheduleKind;
    fIntervalMs: Cardinal;
    fIntervalFixedDelay: Boolean;
    fIntervalExecutionLimit: LongWord;
    fIntervalDueUs, fIntervalDueUtcUs: Int64;
    fIntervalWakeUs: Int64;
    fIntervalHasDeadline, fIntervalWakeParked: Boolean;
    fIntervalAwaitingCompletion: Boolean;
    fIntervalRunGeneration: UInt64;
    fDetachedPendingCount: Integer;
    fDetachedUnreservedCount: Integer;
    fDetachedRevocableCount: Integer;
    fFirstDetachedUnreservedSeq: UInt64;
    fDetachedWakeUs: Int64;
    FEventPlan: string;
    fExceptPlan: string;
    fId: Int64;

    FName: string;
    FOnScheduleEvent: TmaxCronNotifyEvent;

    FTag: Integer;
    FUserData: Pointer;
    fUserDataReference: ICronInterfaceReference;

    FEnabled: Boolean;
    fNextSchedule: TDateTime;
    FValidFrom: TDateTime;
    FValidTo: TDateTime;
    FOnScheduleProc: TmaxCronNotifyProc;
    FOnDeadLetterEvent: TmaxCronDeadLetterEvent;
    FOnDeadLetterProc: TmaxCronDeadLetterProc;
    fScope: TmaxCronEventScope;
    fRecoveryConfigurationGeneration, fNextRecoverySeq, fOutstandingRecoverySeq: UInt64;
    fCrashPolicy: TmaxCronCrashPolicy;
    fNumOfExecutions: UInt64;
    fNumOfDue: UInt64;
    fLastExecutionTime: TDateTime;
    fInvokeMode: TmaxCronInvokeMode;
    fLock: TCriticalSection;
    fOverlapMode: TmaxCronOverlapMode;
    fDayMatchMode: TmaxCronDayMatchMode;
    fDialect: TmaxCronDialect;
    fMisfirePolicy: TmaxCronMisfirePolicy;
    fRetryMaxAttempts: Integer;
    fRetryInitialDelayMs: Cardinal;
    fRetryBackoffMultiplier: Double;
    fRetryMaxDelayMs: Cardinal;
    fEventZone: ICronZoneRules;
    fNextDueUtcMs, fLastDueUtcMs, fDueBaseUtcMs: Int64;
    fResolveFromUtcMs: Int64;
    fDueHostZone: ICronZoneRules;
    {$IFDEF MAXCRON_TESTS}
    fNamedPlanLower, fNamedPlanUpper: TDateTime;
    fNamedSearchAttempts, fNamedSearchCalls, fNamedFastSearchAttempts: Integer;
    {$ENDIF}
    fTimeZoneId: string;
    fTimeZoneKind: TCronTimeZoneKind;
    fDstSpringPolicy: TmaxCronDstSpringPolicy;
    fDstFallPolicy: TmaxCronDstFallPolicy;
    fWeekdaysOnly: Boolean;
    fExcludedDatesCsv: string;
    fExcludedDateSerials: TArray<Integer>;
    fHolidayReference: ICronHolidayReference;
    fHolidayCalendarId: string;
    fHolidayDays: TMaxCronHolidayDaySet;
    fBlackoutStartTime: TDateTime;
    fBlackoutEndTime: TDateTime;
    fContinuationKind: TCronContinuationKind;
    fRunning: Integer;
    fSerializedHead: TCronExecution;
    fActiveDetachedHead: TCronExecution;
    fPendingExecutions: TCronExecutionQueue;
    fChainBackground: Boolean;
    fHeadInlineBatchId, fNextIntervalBatchId: UInt64;
    fSettleEntries: TCronSettleEntries;
    fManualReserved: THashSet<UInt64>;
    fManualNextSeq, fCronSelectedSeq, fPauseGeneration, fExecutionGeneration: UInt64;
    fScheduleGeneration: UInt64;
    fCronEligibilityRevision: UInt64;
    fPaused: Boolean;
    fPausedRemainingUs: Int64;
    fSettleHeadSeq, fSettleNextSeq, fUncheckpointedExecutions: UInt64;
    fCompletedThroughUtcUs: Int64;
    fAutomaticallyDisabled, fExpiredInSharedScope: Boolean;
    function UtcNowUs: Int64;
    procedure ResolveScheduleMisfire(const aKind: TCronScheduleKind; var aPolicy: TmaxCronMisfirePolicy;
      out aCatchUpLimit: Cardinal);
    function PreviewRuns(const aStartUs, aEndUs: Int64; const aLimit: Integer): TMaxCronPreviewRuns;
    function CaptureIntervalPreviewLocked(const aNowUs, aMonoUs: Int64;
      out aPreview: TCronIntervalPreview; out aValidFrom, aValidTo: TDateTime): Boolean;
    procedure PreviewCron(const aProxy: TCronSearchProxy; const aHostZone, aPreviewZone: ICronZoneRules;
      var aQuery: TCronPreviewQuery; const aFirstUtcMs: Int64; const aMisfire: TmaxCronMisfirePolicy);
    function OpenSettleTicketLocked(const aThroughUs: Int64;
      const aThroughAtSettle: Boolean = False; const aMonoDueUs: Int64 = Low(Int64);
      const aDueUtcUs: Int64 = Low(Int64); const aIntervalGeneration: UInt64 = 0;
      const aBatchAnchorMs: Int64 = 0; const aSelectedBeforeExpiry: Boolean = False;
      const aDetachedReplay: Boolean = False;
      const aBatchOverlap: TmaxCronOverlapMode = TmaxCronOverlapMode.omAllowOverlap;
      const aBatchInlineId: UInt64 = 0): UInt64;
    function CollectSaveEligibilityInputsLocked(const aStartIndex: Integer;
      out aValidFrom, aValidTo: TDateTime; out aIntervalMs: Cardinal; out aRunGen: UInt64;
      out aInputs: TArray<TCronSaveEligibilityInput>): Boolean;
    function ClassifySettleEntryLocked(const aIndex: Integer;
      const aPrecomputedEligible: TCronSaveEligibilityCache): Byte;
    procedure ClassifySettleEntriesLocked(const aPrecomputedEligible: TCronSaveEligibilityCache;
      out aKinds: TArray<Byte>);
    function HasDetachedPendingLocked: Boolean; inline;
    function HasEarlierDetachedPendingLocked(const aSeq: UInt64): Boolean;
    function HasRevocableDetachedIntervalLocked: Boolean;
    function DetachedTicketEligibleLocked(const aSeq: UInt64): Boolean;
    procedure EnqueueRestoredDetachedLocked(const aDueUtcMs: TArray<Int64>;
      const aAdvanceCheckpoint: Boolean);
    function RequeueDetachedTicketLocked(const aSeq: UInt64; const aWakeMonoUs: Int64): Boolean;
    function RequeuePausedDetachedTicket(const aTicket: TCronDispatchTicket; const aWakeMonoUs: Int64): Boolean;
    procedure RevokeDetachedIntervalTicketsLocked;
    procedure CollectDetachedIntervalDueUtcMsLocked(const aKinds: TArray<Byte>;
      out aDueUtcMs: TArray<Int64>);
    function PersistenceCheckpointLocked(const aClockCoherent: Boolean;
      const aUtcUs, aMonoUs: Int64; const aKinds: TArray<Byte>;
      out aEarliestUtcUs: Int64; out aSkippedSettledStarts: UInt64;
      out aHasNonDetachedUnsettled: Boolean): Int64;
    procedure MarkSettledThroughLocked(const aThroughUs: Int64);
    procedure DrainSettledPrefixLocked;
    procedure UpdateSettleEntryLocked(const aIndex: Integer; const aEntry: TCronSettleEntry); inline;
    procedure MarkExecutionStartedLocked(const aSeq: UInt64);
    procedure ResetExecutionCountsLocked(const aPerformed: UInt64);
    procedure SettleTicket(const aSeq: UInt64; const aCompletionUtcUs: Int64 = 0);
    procedure ResetSettleLedgerLocked(const aThroughUs: Int64);
    procedure FinishDispatch(const aTicket: TCronDispatchTicket; const aAbandoned: Boolean;
      const aRequeueDetached: Boolean = False);
    procedure DisableAutomaticallyLocked(const aDeferred: PCronDeferredZones);
    procedure ClearCronContinuationLocked(const aDeferred: PCronDeferredZones);
    procedure CancelPendingRearmLocked(const aDeferred: PCronDeferredZones);
    function HasCronScheduleWorkLocked: Boolean;
    procedure ApplyCronSearchResultLocked(const aFindResult: TFindNextScheduleResult;
      const aRearmSearch: Boolean; const aDeferred: PCronDeferredZones;
      const aSettleThroughUs: Int64 = Low(Int64));
    function ResolvePendingCronContinuation(const aNowUs, aNowBaseUtcMs: Int64;
      const aHostZone: ICronZoneRules; const aExpectedHostZoneRev: Int64 = 0): Boolean;
  private
    fExecDepth: Integer;
    fAllowDisabledDispatch: Integer;
    fPendingDestroy, fDiscardedUnpublished: Boolean;

    function GetIsInterval: Boolean;
    function GetIntervalMs: Cardinal;
    function GetIntervalMode: TmaxCronIntervalMode;
    function GetExecutionLimitLocked: LongWord;
    function EffectiveDueCountLocked: UInt64;
    procedure MarkSchedulerHeapDirty;
    procedure PublishIntervalWakeLocked;
    procedure ResumeCapacityWakeLocked;
    procedure SetIntervalWakeLocked(const aWakeUs: Int64; const aHasDeadline: Boolean = True);
    procedure SetIntervalDeadlineLocked(const aAnchorUtcUs, aMonoUs, aUtcUs: Int64);
    procedure ResetIntervalScheduleLocked(const aClock: TmaxCron.TIntervalPassClock;
      const aAnchorUs: Int64; const aDeferred: PCronDeferredZones);
    function StageIntervalAnchorLocked(const aCandidateUtcUs: Int64; const aValidFrom, aValidTo: TDateTime;
      var aStaged: TCronStagedIntervalAnchor; const aItemsLock: TCriticalSection = nil): Boolean;
    function StageExpiredIntervalTicketsLocked(const aValidFrom, aValidTo: TDateTime;
      var aStaged: TCronStagedExpiredTickets): Boolean;
    function StageCronSearchLocked(const aBaseUtcMs, aRetryBaseUtcMs: Int64;
      const aContinuationKind: TCronContinuationKind; const aUseRearmCursor: Boolean;
      var aStaged: TCronStagedCronSearch; const aOverrides: TCronSearchOverrides;
      const aItemsLock: TCriticalSection = nil; const aConvertUtcMs: Int64 = Low(Int64)): Boolean; overload;
    function StageCronSearchLocked(const aSchedulerOverride: TCronSchedulePlan;
      const aBaseUtcMs, aRetryBaseUtcMs: Int64; const aContinuationKind: TCronContinuationKind;
      const aUseRearmCursor: Boolean; var aStaged: TCronStagedCronSearch;
      const aOverrideValidity: Boolean = False; const aValidFrom: TDateTime = 0;
      const aValidTo: TDateTime = 0; const aItemsLock: TCriticalSection = nil): Boolean; overload;
    function StageCronTicketEligibleLocked(const aTicket: TCronDispatchTicket;
      var aStaged: TCronStagedTicketEligibility): Boolean;
    function StagePrepareRestoredCronDueLocked(const aNext, aLast: TDateTime;
      const aNeedsResolve: Boolean; var aPrepared: Boolean; var aDueState: TCronClockState;
      var aHasSavedDue: Boolean; var aDue: TCronRestoredDue;
      const aItemsLock: TCriticalSection = nil): Boolean;
    procedure ApplyCronSearchOutcomeLocked(var aOutcome: TCronSearchOutcome;
      var aDeferred: TCronDeferredZones);
    procedure AddActiveDetachedLocked(const aExecution: TCronExecution);
    procedure RemoveActiveDetachedLocked(const aExecution: TCronExecution);
    function HasActiveDetachedOverlapLocked: Boolean;
    function IsSerializedHeadRevokedDetachedLocked: Boolean;
    function HasActivePendingFollowerLocked: Boolean;
    function RestoreExecutionState(const aState: TMaxCronPersistedEvent;
      const aItemsLock: TCriticalSection = nil): Boolean;
    function CompleteIntervalRun(const aRunGeneration: UInt64): Int64;
    procedure ProcessDetachedIntervalDue(const aClock: TmaxCron.TIntervalPassClock; var aDispatchError: TObject);
    procedure ProcessIntervalDue(const aClock: TmaxCron.TIntervalPassClock; var aDispatchError: TObject);
    function GetEventPlan: string;
    function GetExceptPlan: string;
    procedure SetExceptPlan(const aValue: string);
    function BuildCronSchedulerLocked(const aPlan: string; const aDialect: TmaxCronDialect;
      const aParsePlan: Boolean): TCronSchedulePlan;
    procedure InvalidateCachedSearchPlanLocked(out aOldPlan: TCronSchedulePlan);
    procedure ReturnSearchPlanLocked(var aPlan: TCronSchedulePlan; const aRevision: UInt64);
    procedure SwapCronSchedulerLocked(var aPrepared: TCronSchedulePlan; out aOldCachedPlan: TCronSchedulePlan);
    function GetId: Int64;
    function GetName: string;
    function GetTag: Integer;
    function GetUserData: Pointer;
    function GetUserDataInterface: IInterface;
    function GetOnScheduleEvent: TmaxCronNotifyEvent;
    function GetOnScheduleProc: TmaxCronNotifyProc;
    function GetOnDeadLetterEvent: TmaxCronDeadLetterEvent;
    function GetOnDeadLetterProc: TmaxCronDeadLetterProc;
    function GetInvokeMode: TmaxCronInvokeMode;
    function GetDialect: TmaxCronDialect;
    function GetRetryMaxAttempts: Integer;
    function GetRetryInitialDelayMs: Cardinal;
    function GetRetryBackoffMultiplier: Double;
    function GetRetryMaxDelayMs: Cardinal;
    function GetTimeZoneId: string;
    function GetDstSpringPolicy: TmaxCronDstSpringPolicy;
    function GetDstFallPolicy: TmaxCronDstFallPolicy;
    function GetWeekdaysOnly: Boolean;
    function GetExcludedDatesCsv: string;
    function GetHolidayCalendar: IMaxCronHolidayCalendar;
    procedure SetHolidayCalendar(const aValue: IMaxCronHolidayCalendar);
    function GetBlackoutStartTime: TDateTime;
    function GetBlackoutEndTime: TDateTime;
    function GetValidFrom: TDateTime;
    function GetValidTo: TDateTime;

    procedure SetOnScheduleEvent(const Value: TmaxCronNotifyEvent);
    procedure SetOnDeadLetterEvent(const Value: TmaxCronDeadLetterEvent);
    procedure SetTag(const Value: Integer);
    procedure SetUserData(const Value: Pointer);
    procedure SetEventPlan(const aValue: string);
    procedure SetEnabled(const Value: Boolean);
    procedure SetValidFrom(const Value: TDateTime);
    procedure SetValidTo(const Value: TDateTime);
    procedure SetUserDataInterface(const aValue: IInterface);
    procedure SetOnScheduleProc(const aValue: TmaxCronNotifyProc);
    procedure SetOnDeadLetterProc(const aValue: TmaxCronDeadLetterProc);
    procedure SetInvokeMode(const Value: TmaxCronInvokeMode);
    procedure SetOverlapMode(const Value: TmaxCronOverlapMode);
    procedure SetDayMatchMode(const Value: TmaxCronDayMatchMode);
    procedure SetDialect(const aValue: TmaxCronDialect);
    procedure SetMisfirePolicy(const Value: TmaxCronMisfirePolicy);
    procedure SetRetryMaxAttempts(const Value: Integer);
    procedure SetRetryInitialDelayMs(const Value: Cardinal);
    procedure SetRetryBackoffMultiplier(const Value: Double);
    procedure SetRetryMaxDelayMs(const Value: Cardinal);
    procedure SetTimeZoneId(const Value: string);
    procedure SetDstSpringPolicy(const Value: TmaxCronDstSpringPolicy);
    procedure SetDstFallPolicy(const Value: TmaxCronDstFallPolicy);
    procedure SetWeekdaysOnly(const Value: Boolean);
    procedure SetExcludedDatesCsv(const Value: string);
    procedure SetBlackoutStartTime(const Value: TDateTime);
    procedure SetBlackoutEndTime(const Value: TDateTime);
    function GetEnabled: Boolean;
    function GetNextSchedule: TDateTime;
    function GetLastExecution: TDateTime;
    function GetNumOfExecutionsPerformed: UInt64;
    function GetScope: TmaxCronEventScope;
    procedure SetScope(const aValue: TmaxCronEventScope);
    function GetCrashPolicy: TmaxCronCrashPolicy;
    procedure SetCrashPolicy(const aValue: TmaxCronCrashPolicy);
    function GetOverlapMode: TmaxCronOverlapMode;
    function GetDayMatchMode: TmaxCronDayMatchMode;
    function GetMisfirePolicy: TmaxCronMisfirePolicy;
    procedure ValidateSharedEventLocked(const aHasCoordinator: Boolean);
    function CanRecoverSharedLocked: Boolean;
    procedure AwaitRecoveryCommits;
    procedure StopLocked(const aDeferred: PCronDeferredZones);
    function RecoveryConfigurationCurrentLocked(const aTicket: TCronDispatchTicket): Boolean;
    function RecoveryTicketCurrentLocked(const aTicket: TCronDispatchTicket): Boolean;
    procedure ReportCoordination(const aFailure: TmaxCronCoordinationFailure;
      const aScheduledUtcUs: Int64; const aErrorText: string);
    procedure RequestSharedRecoveryCheck;
    procedure ProbeSharedRecovery(const aCoordinator: IMaxCronRunCoordinator;
      const aCoordinatorGeneration: Int64);
    procedure ExecuteOnce(const aExecution: TCronExecution);
    function IntervalTicketBaseEligibleLocked(const aSeq: UInt64;
      out aNeedZoneCheck: Boolean; out aValidFrom, aValidTo: TDateTime;
      out aIntervalMs: Cardinal; out aBatchAnchorMs, aSlotMs: Int64): Boolean;
    function IntervalTicketEligibleLocked(const aSeq: UInt64;
      const aHostZone: ICronZoneRules = nil): Boolean;
    function CronTicketNeedsEligibilityCheckLocked(const aTicket: TCronDispatchTicket): Boolean;
    function TicketReservedLocked(const aTicket: TCronDispatchTicket): Boolean;
    function CanReplaceManualFollowerLocked: Boolean;
    function CronHasExecutionCapacityLocked(const aDeferred: PCronDeferredZones): Boolean;
    function TryReserveExecutionLocked(var aTicket: TCronDispatchTicket;
      const aReplace: TCronDispatchTicket; const aDeferred: PCronDeferredZones;
      const aHasIntervalEligible: Boolean = False; const aIntervalEligible: Boolean = False): Boolean;
    function TryReserveExecution(var aTicket: TCronDispatchTicket;
      const aReplace: TCronDispatchTicket): Boolean;
    function TryAcquireLive(out aOwnerPointer: Pointer): TCronAdmission;
    procedure ReleaseLive;
    procedure RevokeTicketLocked(const aSeq: UInt64; const aSettle: Boolean);
    procedure RevokeIneligibleIntervalTicketsLocked(const aNewRun: Boolean = False;
      const aPrecomputedEligible: TArray<Boolean> = nil);
    procedure ReleaseReservation(const aTicket: TCronDispatchTicket);
    function TakePendingChainLocked: ICronExecution;
    function TakeOrphansChainLocked: ICronExecution;
    function AdmitHead(const aExecution: TCronExecution; const aState: TCronExecutionState;
      const aHoldsSlot: Boolean): TCronAdmission;
    function DispatchScheduledCallbacks(const aInvokeMode: TmaxCronInvokeMode;
      const aOnEvent: TmaxCronNotifyEvent; const aOnProc: TmaxCronNotifyProc;
      const aOverlapMode: TmaxCronOverlapMode; const aTicket: TCronDispatchTicket): TCronAdmission;
    procedure MarkPendingDestroy;
    procedure ReleasePendingDestroy(const aDiscardUnpublished: Boolean = False);
    function CanFreeNow: Boolean;
    function IsWithinValidityWindow(const aSchedule: TDateTime): Boolean;
    {$IFDEF MAXCRON_TESTS}
    procedure GetPlanValidityBounds(const aBaseSystemLocal: TDateTime; out aLower, aUpper: TDateTime);
    function IsTimeInBlackout(const aEventLocalDateTime: TDateTime): Boolean;
    function NextEligibleDay(const aDay: Int64): Int64; inline;
    function IsDateExcluded(const aDay: Int64): Boolean;
    function TryGetExclusionAdvance(const aEventNextMs: Int64; const aCheckDate: Boolean;
      out aAdvanceSecond: Int64): Boolean;
    function FindFirstPlanOccurrence(const aFromLocalMs: Int64;
      out aLocalMs: Int64): TCronInstantSearchResult; inline;
    function NamedCandidateBound(const aFromLocalMs: Int64; out aLocalMs: Int64): TCronInstantSearchResult;
    function FindFirstOccurrence(const aFromLocalMs, aBeforeLocalMs: Int64; const aCheckDate: Boolean;
      out aLocalMs: Int64): TCronInstantSearchResult;
    function NamedFirstOccurrence(const aFromLocalMs: Int64; out aLocalMs: Int64): TCronInstantSearchResult;
    function NamedFirstInRange(const aFromLocalMs, aBeforeLocalMs: Int64; out aLocalMs: Int64): TCronInstantSearchResult;
    function NamedGapFirstOccurrence(const aRange: TCronLocalRange; out aLocalMs: Int64): TCronInstantSearchResult;
    function SearchNextZoneInstant(const aZone: ICronZoneRules; const aBaseUtcMs: Int64;
      const aFall: TCronFallChoice; out aUtcMs, aProvenUtcMs: Int64; out aCalls: Integer): TCronInstantSearchResult;
    function FindNextZoneDue(const aZone, aHostZone: ICronZoneRules; const aBaseUtcMs: Int64;
      const aPlanLower, aPlanUpper: TDateTime; out aUtcMs: Int64): TFindNextScheduleResult;
    function SearchDueUtcLocked(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
      out aUtcMs: Int64; out aZone: ICronZoneRules): TFindNextScheduleResult;
    function QueryDueUtcLocked(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
      out aUtcMs: Int64; out aSteps: Integer): TFindNextScheduleResult;
    function FindNextDueUtc(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
      out aUtcMs: Int64; const aRetryBaseUtcMs: Int64 = Low(Int64)): TFindNextScheduleResult;
    {$ENDIF}
    function SystemLocalToUtcMsEarliest(const aSystemLocal: TDateTime): Int64;
    function TryParseTimeZone(const aValue: string; out aKind: TCronTimeZoneKind;
      out aOffsetMinutes: Integer; out aNormalized: string): Boolean;
    procedure ParseExcludedDatesCsv(const aValue: string; out aDateSerials: TArray<Integer>);
    function GetHashSeed: string;
    function TryGetHeapScheduleSnapshot(out aId: Int64; out aDueAtUs: Int64): Boolean;
    function IsHeapScheduleCurrent(const aDueAtUs: Int64): Boolean;

    function AsEventObject: TmaxCronEvent;
    procedure checkTimer(const aNowUs: TCronInstantUs; const aHostZone: ICronZoneRules;
      const aExpectedHostZoneRev: Int64; var aDispatchError: TObject);
    function IsDueHostZoneStaleLocked(const aHostZone: ICronZoneRules): Boolean;
    procedure RefreshHostZone(const aHostZone: ICronZoneRules; const aExpectedHostZoneRev: Int64 = 0);
    procedure ApplyRestoredCronDueLocked(var aDue: TCronRestoredDue;
      var aDeferred: TCronDeferredZones);
    function CaptureClockStateLocked: TCronClockState;
    function SameClockStateLocked(const aState: TCronClockState): Boolean;
    function ScheduleClockReadyLocked(const aKind: TCronScheduleClockKind;
      var aSample: TCronScheduleClock; const aItemsLock: TCriticalSection = nil): Boolean;
    procedure ApplyDayMatchMode(const aValue: TmaxCronDayMatchMode; const aDefaultOnly: Boolean);
    function CronBootstrapClockLocked(const aReset: Boolean = True): TCronScheduleClockKind;
    function IntervalResetClockLocked(const aEnable: Boolean): TCronScheduleClockKind;
    function ResetClockKindLocked: TCronScheduleClockKind;
    function RestartClockKindLocked: TCronScheduleClockKind;
    function CanResetCronExclusionsLocked: Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    function Run: IMaxCronEvent;
    procedure Stop;
    function Pause: Boolean;
    function Resume: Boolean;
    function RunNow: Boolean;
    function GetPaused: Boolean;
    function GetUpcomingRuns(const aCount: Integer): TMaxCronPreviewRuns;
    function GetRunsBetween(const aStartUtc, aEndUtc: TDateTime;
      const aLimit: Integer = cCronQueryDefaultLimit): TMaxCronPreviewRuns;

    property EventPlan: string read FEventPlan write SetEventPlan;
    property ExceptPlan: string read GetExceptPlan write SetExceptPlan;
    property NextSchedule: TDateTime read GetNextSchedule;
    property Id: Int64 read GetId;
    property Name: string read GetName;
    property LastExecution: TDateTime read GetLastExecution;
    property Tag: Integer read FTag write SetTag;
    property UserData: Pointer read FUserData write SetUserData;
    property UserDataInterface: IInterface read GetUserDataInterface write SetUserDataInterface;
    property OnScheduleEvent: TmaxCronNotifyEvent read FOnScheduleEvent write SetOnScheduleEvent;
    property OnScheduleProc: TmaxCronNotifyProc read FOnScheduleProc write SetOnScheduleProc;
    property OnDeadLetterEvent: TmaxCronDeadLetterEvent read GetOnDeadLetterEvent write SetOnDeadLetterEvent;
    property OnDeadLetterProc: TmaxCronDeadLetterProc read GetOnDeadLetterProc write SetOnDeadLetterProc;
    property Enabled: Boolean read GetEnabled write SetEnabled;
    property InvokeMode: TmaxCronInvokeMode read fInvokeMode write SetInvokeMode;
    property OverlapMode: TmaxCronOverlapMode read GetOverlapMode write SetOverlapMode;
    property DayMatchMode: TmaxCronDayMatchMode read GetDayMatchMode write SetDayMatchMode;
    property Dialect: TmaxCronDialect read fDialect write SetDialect;
    property MisfirePolicy: TmaxCronMisfirePolicy read GetMisfirePolicy write SetMisfirePolicy;
    property RetryMaxAttempts: Integer read GetRetryMaxAttempts write SetRetryMaxAttempts;
    property RetryInitialDelayMs: Cardinal read GetRetryInitialDelayMs write SetRetryInitialDelayMs;
    property RetryBackoffMultiplier: Double read GetRetryBackoffMultiplier write SetRetryBackoffMultiplier;
    property RetryMaxDelayMs: Cardinal read GetRetryMaxDelayMs write SetRetryMaxDelayMs;
    property TimeZoneId: string read fTimeZoneId write SetTimeZoneId;
    property DstSpringPolicy: TmaxCronDstSpringPolicy read fDstSpringPolicy write SetDstSpringPolicy;
    property DstFallPolicy: TmaxCronDstFallPolicy read fDstFallPolicy write SetDstFallPolicy;
    property WeekdaysOnly: Boolean read fWeekdaysOnly write SetWeekdaysOnly;
    property ExcludedDatesCsv: string read fExcludedDatesCsv write SetExcludedDatesCsv;
    property BlackoutStartTime: TDateTime read fBlackoutStartTime write SetBlackoutStartTime;
    property BlackoutEndTime: TDateTime read fBlackoutEndTime write SetBlackoutEndTime;
    property NumOfExecutionsPerformed: UInt64 read GetNumOfExecutionsPerformed;
    property ValidFrom: TDateTime read FValidFrom write SetValidFrom;
    property ValidTo: TDateTime read FValidTo write SetValidTo;
  end;

  TCronRecoveryGate = class(TInterfacedObject, ICronRecoveryGate)
  private
    fEvent: TmaxCronEvent;
    fTicket: TCronDispatchTicket;
    fCoordinatorGeneration: Int64;
    fEnteredStamp: UInt64;
    fPreviousGate: TCronRecoveryGate;
    procedure ReleaseEntry;
  public
    constructor Create(const aEvent: TmaxCronEvent; const aTicket: TCronDispatchTicket;
      const aCoordinatorGeneration: Int64);
    function TryEnter(const aStartedUtcUs: Int64; out aCrashPolicy: TmaxCronCrashPolicy): Boolean;
    function Leave: Boolean;
  end;

  TCronExecution = class(TInterfacedObject, ICronExecution)
  private
    fEventRef: IMaxCronEvent;
    fEvent: TmaxCronEvent;
    fSharedState: ICronSharedState;
    fNextDrain: ICronExecution;
    fOwnerPointer: Pointer;
    fTicket: TCronDispatchTicket;
    fInvokeMode: TmaxCronInvokeMode;
    fOverlapMode: TmaxCronOverlapMode;
    fOnEvent: TmaxCronNotifyEvent;
    fOnProc: TmaxCronNotifyProc;
    fState: Integer;
    fLive: Boolean;
    fHoldsSlot: Boolean;
    fTracksDetachedActive: Boolean;
    fStarted: Boolean;
    fDetachedPrev, fDetachedNext: TCronExecution;
    fPermitHeld: Boolean;
    fProvisionalRateWindow: UInt64;
    fInCallback: Boolean;
    fFromHandoff: Boolean;
    fDetachedRequeued: Boolean;
    function TryMove(const aFrom, aTo: TCronExecutionState): Boolean;
    procedure ApplyTerminal(const aFrom, aTo: TCronExecutionState);
    procedure SettleAndDispatchFollowers(const aTo: TCronExecutionState;
      var aChain: ICronExecution; const aSuccessor: ICronExecution);
    function AcquireOccurrencePermit: Boolean;
    procedure ReleaseOccurrencePermit;
    procedure EnterRunning(const aConsumeRateCharge: Boolean);
    procedure LeaveCallback;
    procedure Launch;
    procedure PublishQueued;
    procedure StartSuccessor;
    procedure RunWorker;
    procedure RunQueued;
  public
    constructor Create(const aEvent: TmaxCronEvent; const aInvokeMode: TmaxCronInvokeMode;
      const aOnEvent: TmaxCronNotifyEvent; const aOnProc: TmaxCronNotifyProc;
      const aOverlapMode: TmaxCronOverlapMode; const aTicket: TCronDispatchTicket);
    destructor Destroy; override;
    function AsObject: TCronExecution;
    procedure Admit(const aState: TCronExecutionState);
    function TryFinish(const aFrom, aTo: TCronExecutionState): Boolean;
    procedure Finish(const aFrom, aTo: TCronExecutionState);
  end;

  {$IFDEF FPC}
  TCronDedicatedDispatchThread = class(TThread)
  private
    fExecution: ICronExecution;
  protected
    procedure Execute; override;
  public
    constructor Create(const aExecution: ICronExecution);
  end;
  {$ENDIF}

  IAsyncKeepAliveEntry = interface
    ['{96E1F117-5C6E-4B10-8D9C-0B8E7B2B0BB2}']
    procedure AttachAsync(const aAsync: IInterface);
    procedure MarkDone;
  end;

  TAsyncKeepAliveEntry = class(TInterfacedObject, IAsyncKeepAliveEntry)
  private
    fLock: TCriticalSection;
    fSharedState: ICronSharedState;
    fAsync: IInterface;
    fDone: Boolean;
  public
    constructor Create(const aSharedState: ICronSharedState);
    destructor Destroy; override;
    procedure AttachAsync(const aAsync: IInterface);
    procedure MarkDone;
  end;

  TCronSearchProxy = class
  private
    fScheduler: TCronSchedulePlan;
    fOwnsScheduler, fCanCacheScheduler: Boolean;
    fCachedPlanRevision: UInt64;
    fPlanText, fEventName, fExceptPlan: string;
    fEventId: Int64;
    fDialect: TmaxCronDialect;
    fDayMatchMode: TmaxCronDayMatchMode;
    fValidFrom, fValidTo, fBlackoutStartTime, fBlackoutEndTime: TDateTime;
    fTimeZoneKind: TCronTimeZoneKind;
    fEventZone: ICronZoneRules;
    fDstSpringPolicy: TmaxCronDstSpringPolicy;
    fDstFallPolicy: TmaxCronDstFallPolicy;
    fWeekdaysOnly: Boolean;
    fExcludedDateSerials: TArray<Integer>;
    fHolidayDays: TMaxCronHolidayDaySet;
    fNamedPlanLower, fNamedPlanUpper: TDateTime;
    fNamedSearchAttempts, fNamedSearchCalls, fNamedFastSearchAttempts: Integer;
    procedure EnsureScheduler;
    function IsWithinValidityWindow(const aSchedule: TDateTime): Boolean;
    procedure GetPlanValidityBounds(const aBaseSystemLocal: TDateTime; out aLower, aUpper: TDateTime);
    function IsTimeInBlackout(const aEventLocalDateTime: TDateTime): Boolean;
    function IsHolidayDue(const aUtcMs: Int64; const aHostZone: ICronZoneRules): Boolean;
    function NextEligibleDay(const aDay: Int64): Int64;
    function IsDateExcluded(const aDay: Int64): Boolean;
    function TryGetExclusionAdvance(const aEventNextMs: Int64; const aCheckDate: Boolean;
      out aAdvanceSecond: Int64): Boolean;
    function FindFirstPlanOccurrence(const aFromLocalMs: Int64; out aLocalMs: Int64): TCronInstantSearchResult;
    function NamedCandidateBound(const aFromLocalMs: Int64; out aLocalMs: Int64): TCronInstantSearchResult;
    function FindFirstOccurrence(const aFromLocalMs, aBeforeLocalMs: Int64; const aCheckDate: Boolean;
      out aLocalMs: Int64): TCronInstantSearchResult;
    function NamedFirstOccurrence(const aFromLocalMs: Int64; out aLocalMs: Int64): TCronInstantSearchResult;
    function NamedFirstInRange(const aFromLocalMs, aBeforeLocalMs: Int64; out aLocalMs: Int64): TCronInstantSearchResult;
    function NamedGapFirstOccurrence(const aRange: TCronLocalRange; out aLocalMs: Int64): TCronInstantSearchResult;
    function SearchNextZoneInstant(const aZone: ICronZoneRules; const aBaseUtcMs: Int64;
      const aFall: TCronFallChoice; out aUtcMs, aProvenUtcMs: Int64; out aCalls: Integer): TCronInstantSearchResult;
    function FindNextZoneDue(const aZone, aHostZone: ICronZoneRules; const aBaseUtcMs: Int64;
      const aPlanLower, aPlanUpper: TDateTime; out aUtcMs: Int64): TFindNextScheduleResult;
    function IsDueWithinValidityWindow(const aUtcMs: Int64; const aHostZone: ICronZoneRules): Boolean;
    function SearchDueUtc(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
      out aUtcMs: Int64; out aZone: ICronZoneRules): TFindNextScheduleResult;
  public
    constructor CreateSnapshotLocked(const aEvent: TmaxCronEvent; const aOverrides: TCronSearchOverrides);
    destructor Destroy; override;
    procedure FreeInstance; override;
    function DetachReusableScheduler(out aRevision: UInt64): TCronSchedulePlan;
    function ExecuteSearch(const aBaseUtcMs, aRetryBaseUtcMs: Int64;
      const aContinuationKind: TCronContinuationKind; const aUseRearmCursor: Boolean;
      const aRearmHostZone: ICronZoneRules; const aRearmResolveFromUtcMs: Int64;
      const aHostZoneOverride: ICronZoneRules = nil;
      const aConvertUtcMs: Int64 = Low(Int64)): TCronSearchOutcome;
    function SearchPreviewDue(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
      out aUtcMs: Int64): Boolean;
    function CheckTicketEligible(const aScheduledUtcUs: Int64): Boolean;
    function ExecutePrepareRestoredDue(const aNext, aLast: TDateTime; const aNeedsResolve: Boolean;
      const aCurrentNextSchedule: TDateTime; const aCurrentContinuationKind: TCronContinuationKind;
      out aDue: TCronRestoredDue): Boolean;
  end;

const
  OneMinute = 1 / 24 / 60;
  OneSecond = OneMinute / 60;
  OneHour = 1 / 24;
  cBackgroundInvokeModes = [TmaxCronInvokeMode.imMaxAsync, TmaxCronInvokeMode.imTTask, TmaxCronInvokeMode.imThread];

procedure Log(const msg: string);
begin
end;

function TryGetCronEvent(const aEvent: IMaxCronEvent; out aCronEvent: TmaxCronEvent): Boolean;
var
  lInternal: ICronEventInternal;
begin
  Result := Supports(aEvent, ICronEventInternal, lInternal);
  if Result then
    aCronEvent := lInternal.AsEventObject
  else
    aCronEvent := nil;
end;


function CallSimpleAsync(const aProc: TThreadProcedure; const aTaskName: string): IInterface;
begin
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronAsyncCallHook) then
    Exit(gMaxCronAsyncCallHook(aProc, aTaskName));
  {$ENDIF}
  Result := CronMaxAsyncCall(aProc, aTaskName);
end;

const
  // Latency offset only; integer due decisions do not depend on this margin.
  cCronPassOffsetUs = 200;
  cCronSharedRecoveryIntervalUs = 30 * cCronUsPerSecond;
  cSharedEventNeedsName = 'A shared event needs a name';
  cSharedEventNeedsCron = 'Only cron events can be shared';
  cSharedEventNeedsCoordinator = 'A shared event needs TmaxCron.RunCoordinator';
  cCronMaxPausedRemainingMs = Int64(10000) * 36525 * cCronMsPerDay div 100;

function TryGetCurrentCronRun(out aRun: TMaxCronRunInfo): Boolean;
begin
  if gMaxCronCurrentRun = nil then
  begin
    aRun := Default(TMaxCronRunInfo);
    Exit(False);
  end;
  aRun := PMaxCronRunInfo(gMaxCronCurrentRun)^;
  Result := True;
end;

{$IFDEF MAXCRON_TESTS}
function CurrentMaxCronOccurrenceForTests(out aUtcUs, aMonoDueUs: Int64): Boolean;
begin
  Result := gMaxCronOccurrenceValid;
  aUtcUs := gMaxCronOccurrenceUtcUs;
  aMonoDueUs := gMaxCronOccurrenceMonoUs;
end;
function GetMaxCronPersistenceClockForTests(out aUtcUs, aMonoUs: Int64): Boolean;
begin
  Result := gMaxCronPersistenceClockValid;
  aUtcUs := gMaxCronPersistenceUtcUs;
  aMonoUs := gMaxCronPersistenceMonoUs;
end;
{$ENDIF}

function TmaxCronEvent.UtcNowUs: Int64;
begin
  if fSharedState <> nil then Result := fSharedState.UtcNowUs
  else Result := CronPreciseUtcNowUs;
end;

procedure TCronDeferredZones.ParkLocked(var aZone: ICronZoneRules);
var
  lEmpty: Pointer;
begin
  if Pointer(aZone) = nil then Exit;
  // Transfer ownership via raw pointer move so _Release never runs under scheduler locks.
  lEmpty := nil;
  Move(aZone, Items[Count], SizeOf(Pointer));
  Move(lEmpty, aZone, SizeOf(Pointer));
  Inc(Count);
end;

procedure TCronDeferredZones.MoveIntoLocked(var aDest, aSrc: ICronZoneRules);
var
  lEmpty: Pointer;
begin
  ParkLocked(aDest);
  lEmpty := nil;
  Move(aSrc, aDest, SizeOf(Pointer));
  Move(lEmpty, aSrc, SizeOf(Pointer));
end;

procedure TCronDeferredZones.ReleaseAll;
var
  i: Integer;
  lError: TCronCleanupError;
begin
  if Count = 0 then Exit;
  lError := Default(TCronCleanupError);
  for i := 0 to Count - 1 do
  begin
    try
      Finalize(Items[i]);
    except
      lError.Capture;
    end;
  end;
  Count := 0;
  lError.RaiseIfAny;
end;

procedure TmaxCronEvent.DisableAutomaticallyLocked(const aDeferred: PCronDeferredZones);
begin
  if FEnabled then
  begin
    fAutomaticallyDisabled := True;
    fExpiredInSharedScope := (fScope = esShared) and (FName <> '');
  end;
  FEnabled := False;
  ClearCronContinuationLocked(aDeferred);
end;

procedure TmaxCronEvent.ClearCronContinuationLocked(const aDeferred: PCronDeferredZones);
begin
  if fContinuationKind = TCronContinuationKind.cckNone then Exit;
  fContinuationKind := TCronContinuationKind.cckNone;
  fNextDueUtcMs := Low(Int64);
  fResolveFromUtcMs := Low(Int64);
  fNextSchedule := 0;
  aDeferred^.ParkLocked(fDueHostZone);
end;

procedure TmaxCronEvent.CancelPendingRearmLocked(const aDeferred: PCronDeferredZones);
begin
  if fContinuationKind <> TCronContinuationKind.cckRearm then Exit;
  Inc(fScheduleGeneration);
  ClearCronContinuationLocked(aDeferred);
  MarkSchedulerHeapDirty;
end;

function TmaxCronEvent.HasCronScheduleWorkLocked: Boolean;
begin
  Result := FEnabled or (fContinuationKind = TCronContinuationKind.cckRearm);
end;

function TCronSettleEntries.PhysicalIndex(const aIndex: Integer): Integer;
var
  lToEnd: Integer;
begin
  lToEnd := Length(fItems) - fHead;
  if aIndex < lToEnd then
    Result := fHead + aIndex
  else
    Result := aIndex - lToEnd;
end;

function TCronSettleEntries.GetCapacity: Integer;
begin
  Result := Length(fItems);
end;

procedure TCronSettleEntries.SetCapacity(const aCapacity: Integer);
var
  lItems: TArray<TCronSettleEntry>;
  lFirstCount, lWrappedCount: Integer;
begin
  Assert(aCapacity >= GetCapacity);
  if aCapacity = GetCapacity then Exit;
  lItems := nil;
  SetLength(lItems, aCapacity);
  // TCronSettleEntry contains only values. Copy the live spans in FIFO order.
  lFirstCount := Min(fCount, Length(fItems) - fHead);
  lWrappedCount := fCount - lFirstCount;
  if lFirstCount > 0 then
    Move(fItems[fHead], lItems[0], NativeInt(lFirstCount) * SizeOf(TCronSettleEntry));
  if lWrappedCount > 0 then
    Move(fItems[0], lItems[lFirstCount], NativeInt(lWrappedCount) * SizeOf(TCronSettleEntry));
  fItems := lItems;
  fHead := 0;
end;

function TCronSettleEntries.GetItem(const aIndex: Integer): TCronSettleEntry;
begin
  Assert((aIndex >= 0) and (aIndex < fCount));
  Result := fItems[PhysicalIndex(aIndex)];
end;

procedure TCronSettleEntries.SetItem(const aIndex: Integer; const aEntry: TCronSettleEntry);
begin
  Assert((aIndex >= 0) and (aIndex < fCount));
  fItems[PhysicalIndex(aIndex)] := aEntry;
end;

procedure TCronSettleEntries.Reserve(const aRequired: Int64);
var
  lCur: Integer;
  lGrow: Int64;
begin
  if aRequired > High(Integer) then OutOfMemoryError;
  lCur := GetCapacity;
  if aRequired <= lCur then Exit;
  lGrow := Int64(lCur) + (Int64(lCur) div 2) + 4;
  if aRequired > lGrow then
    lGrow := aRequired;
  if lGrow > High(Integer) then
    lGrow := High(Integer);
  SetCapacity(Integer(lGrow));
end;

procedure TCronSettleEntries.Add(const aEntry: TCronSettleEntry);
begin
  if fCount = GetCapacity then
    Reserve(Int64(fCount) + 1);
  fItems[PhysicalIndex(fCount)] := aEntry;
  Inc(fCount);
end;

procedure TCronSettleEntries.RemoveFirst(const aCount: Integer);
begin
  Assert((aCount >= 0) and (aCount <= fCount));
  Dec(fCount, aCount);
  if fCount = 0 then
    fHead := 0
  else
    fHead := PhysicalIndex(aCount);
end;

procedure TCronSettleEntries.RemoveLast;
begin
  Assert(fCount > 0);
  Dec(fCount);
  if fCount = 0 then fHead := 0;
end;

procedure TCronSettleEntries.Clear;
begin
  fItems := nil;
  fHead := 0;
  fCount := 0;
end;

function TCronSaveEligibilityCache.PhysicalIndex(const aIndex: Integer): Integer;
var
  lToEnd: Integer;
begin
  lToEnd := Length(fItems) - fHead;
  if aIndex < lToEnd then
    Result := fHead + aIndex
  else
    Result := aIndex - lToEnd;
end;

procedure TCronSaveEligibilityCache.SetCapacity(const aCapacity: Integer);
var
  lItems: TArray<Boolean>;
  lFirstCount, lWrappedCount: Integer;
begin
  Assert(aCapacity >= Length(fItems));
  if aCapacity = Length(fItems) then Exit;
  lItems := nil;
  SetLength(lItems, aCapacity);
  lFirstCount := Min(fCount, Length(fItems) - fHead);
  lWrappedCount := fCount - lFirstCount;
  if lFirstCount > 0 then
    Move(fItems[fHead], lItems[0], NativeInt(lFirstCount) * SizeOf(Boolean));
  if lWrappedCount > 0 then
    Move(fItems[0], lItems[lFirstCount], NativeInt(lWrappedCount) * SizeOf(Boolean));
  fItems := lItems;
  fHead := 0;
end;

function TCronSaveEligibilityCache.GetItem(const aIndex: Integer): Boolean;
begin
  Assert((aIndex >= 0) and (aIndex < fCount));
  Result := fItems[PhysicalIndex(aIndex)];
end;

procedure TCronSaveEligibilityCache.Reset(const aHeadSeq: UInt64);
begin
  fHead := 0;
  fCount := 0;
  fHeadSeq := aHeadSeq;
end;

procedure TCronSaveEligibilityCache.AdvanceHead(const aNewHeadSeq: UInt64);
var
  lDrop: UInt64;
begin
  if aNewHeadSeq <= fHeadSeq then Exit;
  lDrop := aNewHeadSeq - fHeadSeq;
  if lDrop >= UInt64(fCount) then
  begin
    fHead := 0;
    fCount := 0;
    fHeadSeq := aNewHeadSeq;
    Exit;
  end;
  fHead := PhysicalIndex(Integer(lDrop));
  Dec(fCount, Integer(lDrop));
  fHeadSeq := aNewHeadSeq;
end;

procedure TCronSaveEligibilityCache.Reserve(const aRequired: Int64);
var
  lCur: Integer;
  lGrow: Int64;
begin
  if aRequired > High(Integer) then OutOfMemoryError;
  lCur := Length(fItems);
  if aRequired <= lCur then Exit;
  lGrow := Int64(lCur) + (Int64(lCur) div 2) + 4;
  if aRequired > lGrow then
    lGrow := aRequired;
  if lGrow > High(Integer) then
    lGrow := High(Integer);
  SetCapacity(Integer(lGrow));
end;

procedure TCronSaveEligibilityCache.Append(const aValue: Boolean);
begin
  if fCount = Length(fItems) then
    Reserve(Int64(fCount) + 1);
  fItems[PhysicalIndex(fCount)] := aValue;
  Inc(fCount);
end;

function TCronSaveEligibilityCache.EndSeq: UInt64;
begin
  Result := fHeadSeq + UInt64(fCount);
end;

function TCronExecutionQueue.PhysicalIndex(const aIndex: Integer): Integer;
var
  lToEnd: Integer;
begin
  lToEnd := Length(fItems) - fHead;
  if aIndex < lToEnd then
    Result := fHead + aIndex
  else
    Result := aIndex - lToEnd;
end;

function TCronExecutionQueue.GetCapacity: Integer;
begin
  Result := Length(fItems);
end;

procedure TCronExecutionQueue.SetCapacity(const aCapacity: Integer);
var
  lItems: TArray<ICronExecution>;
  i, lFirstCount, lWrappedCount: Integer;
begin
  Assert(aCapacity >= Length(fItems));
  if aCapacity = Length(fItems) then Exit;
  lItems := nil;
  SetLength(lItems, aCapacity);
  if fCount > 0 then
  begin
    lFirstCount := Min(fCount, Length(fItems) - fHead);
    lWrappedCount := fCount - lFirstCount;
    for i := 0 to lFirstCount - 1 do
      lItems[i] := fItems[fHead + i];
    for i := 0 to lWrappedCount - 1 do
      lItems[lFirstCount + i] := fItems[i];
  end;
  // Every live slot is now referenced by lItems (>= 2) and vacated slots are nil,
  // so finalizing the old array never drops a reference count to zero under fLock.
  fItems := lItems;
  fHead := 0;
end;

procedure TCronExecutionQueue.Reserve(const aRequired: Int64);
var
  lCur: Integer;
  lGrow: Int64;
begin
  if aRequired > High(Integer) then OutOfMemoryError;
  lCur := Length(fItems);
  if aRequired <= lCur then Exit;
  lGrow := Int64(lCur) + (Int64(lCur) div 2) + 4;
  if aRequired > lGrow then
    lGrow := aRequired;
  if lGrow > High(Integer) then
    lGrow := High(Integer);
  SetCapacity(Integer(lGrow));
end;

procedure TCronExecutionQueue.Enqueue(const aItem: ICronExecution);
begin
  if fCount = Length(fItems) then
    Reserve(Int64(fCount) + 1);
  fItems[PhysicalIndex(fCount)] := aItem;
  Inc(fCount);
end;

function TCronExecutionQueue.Dequeue: ICronExecution;
var
  lIdx: Integer;
begin
  Assert(fCount > 0);
  lIdx := fHead;
  Result := fItems[lIdx];
  fItems[lIdx] := nil;
  Dec(fCount);
  if fDeadPrefixCount > 0 then
    Dec(fDeadPrefixCount);
  if fCount = 0 then
  begin
    fHead := 0;
    fDeadPrefixCount := 0;
  end else begin
    Inc(fHead);
    if fHead = Length(fItems) then
      fHead := 0;
  end;
end;

function TCronExecutionQueue.PeekObject: TCronExecution;
begin
  Assert(fCount > 0);
  Result := fItems[fHead].AsObject;
end;

function TCronExecutionQueue.ItemObject(const aIndex: Integer): TCronExecution;
begin
  Assert((aIndex >= 0) and (aIndex < fCount));
  Result := fItems[PhysicalIndex(aIndex)].AsObject;
end;

procedure TCronExecutionQueue.RotateFrontToBack;
begin
  if fCount <= 1 then Exit;
  if fCount < Length(fItems) then
  begin
    fItems[PhysicalIndex(fCount)] := fItems[fHead];
    fItems[fHead] := nil;
  end;
  Inc(fHead);
  if fHead = Length(fItems) then
    fHead := 0;
  if fDeadPrefixCount > 0 then
    Dec(fDeadPrefixCount);
end;

function TCronPendingSlotQueue.PhysicalIndex(const aIndex: Integer): Integer;
var
  lToEnd: Integer;
begin
  lToEnd := Length(fItems) - fHead;
  if aIndex < lToEnd then
    Result := fHead + aIndex
  else
    Result := aIndex - lToEnd;
end;

procedure TCronPendingSlotQueue.SetCapacity(const aCapacity: Integer);
var
  lItems: TArray<TCronPendingSlot>;
  lFirstCount, lWrappedCount: Integer;
begin
  Assert(aCapacity >= Length(fItems));
  if aCapacity = Length(fItems) then Exit;
  lItems := nil;
  SetLength(lItems, aCapacity);
  lFirstCount := Min(fCount, Length(fItems) - fHead);
  lWrappedCount := fCount - lFirstCount;
  if lFirstCount > 0 then
    Move(fItems[fHead], lItems[0], NativeInt(lFirstCount) * SizeOf(TCronPendingSlot));
  if lWrappedCount > 0 then
    Move(fItems[0], lItems[lFirstCount], NativeInt(lWrappedCount) * SizeOf(TCronPendingSlot));
  fItems := lItems;
  fHead := 0;
end;

procedure TCronPendingSlotQueue.Reserve(const aRequired: Int64);
var
  lCur: Integer;
  lGrow: Int64;
begin
  if aRequired > High(Integer) then OutOfMemoryError;
  lCur := Length(fItems);
  if aRequired <= lCur then Exit;
  lGrow := Int64(lCur) + (Int64(lCur) div 2) + 4;
  if aRequired > lGrow then
    lGrow := aRequired;
  if lGrow > High(Integer) then
    lGrow := High(Integer);
  SetCapacity(Integer(lGrow));
end;

procedure TCronPendingSlotQueue.Enqueue(const aItem: TCronPendingSlot);
begin
  if fCount = Length(fItems) then
    Reserve(Int64(fCount) + 1);
  fItems[PhysicalIndex(fCount)] := aItem;
  Inc(fCount);
end;

function TCronPendingSlotQueue.Dequeue: TCronPendingSlot;
begin
  Assert(fCount > 0);
  Result := fItems[fHead];
  Dec(fCount);
  if fCount = 0 then
    fHead := 0
  else begin
    Inc(fHead);
    if fHead = Length(fItems) then
      fHead := 0;
  end;
end;

function TCronPendingSlotQueue.Peek: TCronPendingSlot;
begin
  Assert(fCount > 0);
  Result := fItems[fHead];
end;

procedure TCronPendingSlotQueue.Clear;
begin
  fHead := 0;
  fCount := 0;
end;

function CronIsDetachedUnreserved(const aEntry: TCronSettleEntry): Boolean; inline;
begin
  Result := aEntry.DetachedReplay and not aEntry.Settled and
    not aEntry.ExecutionStarted and not aEntry.ExecutionReserved;
end;

function CronIsDetachedRevocable(const aEntry: TCronSettleEntry): Boolean; inline;
begin
  Result := aEntry.DetachedReplay and not aEntry.Settled and not aEntry.ExecutionStarted;
end;

function TmaxCronEvent.OpenSettleTicketLocked(const aThroughUs: Int64;
  const aThroughAtSettle: Boolean; const aMonoDueUs, aDueUtcUs: Int64; const aIntervalGeneration: UInt64;
  const aBatchAnchorMs: Int64; const aSelectedBeforeExpiry: Boolean;
  const aDetachedReplay: Boolean; const aBatchOverlap: TmaxCronOverlapMode;
  const aBatchInlineId: UInt64): UInt64;
var
  lEntry: TCronSettleEntry;
begin
  lEntry := Default(TCronSettleEntry);
  lEntry.ThroughUs := aThroughUs;
  lEntry.IntervalGeneration := aIntervalGeneration;
  lEntry.IntervalBatchAnchorMs := aBatchAnchorMs;
  lEntry.BatchOverlap := aBatchOverlap;
  lEntry.BatchInlineId := aBatchInlineId;
  lEntry.SelectedBeforeExpiry := aSelectedBeforeExpiry;
  lEntry.DetachedReplay := aDetachedReplay;
  lEntry.MonoDueUs := aMonoDueUs;
  lEntry.DueUtcUs := aDueUtcUs;
  if lEntry.DueUtcUs = Low(Int64) then lEntry.DueUtcUs := aThroughUs;
  lEntry.ThroughAtSettle := aThroughAtSettle;
  Result := fSettleNextSeq;
  fSettleEntries.Add(lEntry);
  if CronIsDetachedUnreserved(lEntry) then
  begin
    Inc(fDetachedUnreservedCount);
    if (fFirstDetachedUnreservedSeq = 0) or (Result < fFirstDetachedUnreservedSeq) then
      fFirstDetachedUnreservedSeq := Result;
  end;
  if CronIsDetachedRevocable(lEntry) then
    Inc(fDetachedRevocableCount);
  Inc(fSettleNextSeq);
end;

procedure TmaxCronEvent.UpdateSettleEntryLocked(const aIndex: Integer; const aEntry: TCronSettleEntry);
var
  lWas, lNow, lWasRevocable, lNowRevocable: Boolean;
  lOld: TCronSettleEntry;
  lSeq: UInt64;
begin
  lOld := fSettleEntries[aIndex];
  lWas := CronIsDetachedUnreserved(lOld);
  lNow := CronIsDetachedUnreserved(aEntry);
  lWasRevocable := CronIsDetachedRevocable(lOld);
  lNowRevocable := CronIsDetachedRevocable(aEntry);
  fSettleEntries[aIndex] := aEntry;
  if lWasRevocable <> lNowRevocable then
  begin
    if lNowRevocable then
      Inc(fDetachedRevocableCount)
    else
      Dec(fDetachedRevocableCount);
  end;
  if lWas <> lNow then
  begin
    lSeq := fSettleHeadSeq + UInt64(aIndex);
    if lNow then
    begin
      Inc(fDetachedUnreservedCount);
      if (fFirstDetachedUnreservedSeq = 0) or (lSeq < fFirstDetachedUnreservedSeq) then
        fFirstDetachedUnreservedSeq := lSeq;
    end else begin
      Dec(fDetachedUnreservedCount);
      if fDetachedUnreservedCount = 0 then
        fFirstDetachedUnreservedSeq := 0
      else if lSeq = fFirstDetachedUnreservedSeq then
        Inc(fFirstDetachedUnreservedSeq);
    end;
  end;
end;

procedure TmaxCronEvent.DrainSettledPrefixLocked;
var
  lEntry: TCronSettleEntry;
  lDrained: Integer;
begin
  lDrained := 0;
  while (lDrained < fSettleEntries.Count) and fSettleEntries[lDrained].Settled do
  begin
    lEntry := fSettleEntries[lDrained];
    if lEntry.ThroughUs > fCompletedThroughUtcUs then fCompletedThroughUtcUs := lEntry.ThroughUs;
    if lEntry.ExecutionStarted then Dec(fUncheckpointedExecutions);
    Inc(lDrained);
  end;
  if lDrained = 0 then Exit;
  fSettleEntries.RemoveFirst(lDrained);
  Inc(fSettleHeadSeq, UInt64(lDrained));
  if (fFirstDetachedUnreservedSeq <> 0) and (fFirstDetachedUnreservedSeq < fSettleHeadSeq) then
    fFirstDetachedUnreservedSeq := fSettleHeadSeq;
end;

procedure TmaxCronEvent.MarkExecutionStartedLocked(const aSeq: UInt64);
var
  lEntry: TCronSettleEntry;
  lIndex: Integer;
begin
  lIndex := Integer(aSeq - fSettleHeadSeq);
  lEntry := fSettleEntries[lIndex];
  if lEntry.ExecutionStarted then Exit;
  lEntry.ExecutionReserved := False;
  lEntry.ExecutionStarted := True;
  UpdateSettleEntryLocked(lIndex, lEntry);
  Inc(fUncheckpointedExecutions);
end;

procedure TmaxCronEvent.ResetExecutionCountsLocked(const aPerformed: UInt64);
begin
  Inc(fExecutionGeneration);
  fNumOfExecutions := aPerformed;
  fNumOfDue := aPerformed;
end;

procedure TmaxCronEvent.MarkSettledThroughLocked(const aThroughUs: Int64);
var
  lEntry: TCronSettleEntry;
begin
  if fSettleEntries.Count = 0 then
  begin
    if aThroughUs > fCompletedThroughUtcUs then fCompletedThroughUtcUs := aThroughUs;
    Exit;
  end;
  lEntry := Default(TCronSettleEntry);
  lEntry.ThroughUs := aThroughUs;
  lEntry.Settled := True;
  fSettleEntries.Add(lEntry);
  Inc(fSettleNextSeq);
end;

procedure TmaxCronEvent.SettleTicket(const aSeq: UInt64; const aCompletionUtcUs: Int64);
var
  lEntry: TCronSettleEntry;
  lIndex: Integer;
  lReleasedDetached: Boolean;
begin
  fLock.Acquire;
  try
    if (aSeq = 0) or (aSeq < fSettleHeadSeq) or (aSeq >= fSettleNextSeq) then Exit;
    lIndex := Integer(aSeq - fSettleHeadSeq);
    RevokeTicketLocked(aSeq, False);
    lEntry := fSettleEntries[lIndex];
    if lEntry.Settled then Exit;
    lReleasedDetached := lEntry.DetachedReplay and not lEntry.ExecutionStarted;
    if lEntry.DetachedPending then
    begin
      lEntry.DetachedPending := False;
      Dec(fDetachedPendingCount);
    end;
    lEntry.Settled := True;
    if lEntry.ThroughAtSettle and (aCompletionUtcUs <> Low(Int64)) then
    begin
      if aCompletionUtcUs <> 0 then lEntry.ThroughUs := aCompletionUtcUs
      else lEntry.ThroughUs := UtcNowUs;
    end;
    UpdateSettleEntryLocked(lIndex, lEntry);
    DrainSettledPrefixLocked;
    if lReleasedDetached then
      ResumeCapacityWakeLocked;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.ResetSettleLedgerLocked(const aThroughUs: Int64);
begin
  fSettleEntries.Clear;
  // The execution count these reservations belonged to was replaced.
  fManualReserved.Clear;
  fDetachedPendingCount := 0;
  fDetachedUnreservedCount := 0;
  fDetachedRevocableCount := 0;
  fFirstDetachedUnreservedSeq := 0;
  fDetachedWakeUs := 0;
  fCronSelectedSeq := 0;
  fSettleHeadSeq := fSettleNextSeq;
  fUncheckpointedExecutions := 0;
  fCompletedThroughUtcUs := aThroughUs;
end;

procedure TmaxCronEvent.FinishDispatch(const aTicket: TCronDispatchTicket; const aAbandoned: Boolean;
  const aRequeueDetached: Boolean);
var
  lCompletionUtcUs: Int64;
begin
  if aTicket.Recovery then
  begin
    fLock.Acquire;
    try
      if fOutstandingRecoverySeq = aTicket.RecoverySeq then fOutstandingRecoverySeq := 0;
    finally
      fLock.Release;
    end;
    Exit;
  end;
  if aTicket.ManualSeq <> 0 then
  begin
    ReleaseReservation(aTicket);
    Exit;
  end;
  if aTicket.DetachedInterval then
  begin
    if aRequeueDetached and not aAbandoned then
    begin
      fLock.Acquire;
      try
        RequeueDetachedTicketLocked(aTicket.SettleSeq, 0);
      finally
        fLock.Release;
      end;
      // A rolled-back attempt never started and must never fall through to settle
      // the ticket, even if a subsequent retry has already started or completed.
      Exit;
    end;
    lCompletionUtcUs := Low(Int64);
  end else begin
    lCompletionUtcUs := CompleteIntervalRun(aTicket.RunGeneration);
    // A replaced interval no longer owns the new deadline. Its original due
    // can settle, but a later completion must not cover the replacement's work.
    if (lCompletionUtcUs = 0) and (aTicket.RunGeneration <> 0) then lCompletionUtcUs := Low(Int64);
  end;
  if not aAbandoned then SettleTicket(aTicket.SettleSeq, lCompletionUtcUs);
end;

{$IFDEF MAXCRON_TESTS}
procedure ResetMaxCronExecutionCountsForTests;
begin
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.Admitted, 0);
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.Completed, 0);
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.RolledBack, 0);
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.Discarded, 0);
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.LostClaims, 0);
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.StaleFinishes, 0);
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.Leaked, 0);
  TInterlocked.Exchange(gMaxCronExecutionCountsForTests.OrphanedFollowers, 0);
end;

function GetMaxCronExecutionCountsForTests: TMaxCronExecutionCountsForTests;
begin
  Result.Admitted := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.Admitted, 0, 0);
  Result.Completed := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.Completed, 0, 0);
  Result.RolledBack := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.RolledBack, 0, 0);
  Result.Discarded := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.Discarded, 0, 0);
  Result.LostClaims := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.LostClaims, 0, 0);
  Result.StaleFinishes := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.StaleFinishes, 0, 0);
  Result.Leaked := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.Leaked, 0, 0);
  Result.OrphanedFollowers := TInterlocked.CompareExchange(gMaxCronExecutionCountsForTests.OrphanedFollowers, 0, 0);
end;

function GetMaxCronLiveExecutionsForTests(const aCron: TmaxCron): Integer;
var
  lState: ICronSharedState;
begin
  Result := 0;
  if Supports(aCron.fSharedState, ICronSharedState, lState) then
    Result := lState.GetLiveCount;
end;

procedure SetMaxCronAdmissionHook(const aHook: TmaxCronAdmissionHook);
begin
  gMaxCronAdmissionHook := aHook;
end;

procedure KeepMaxCronAsyncAliveForTests(const aCron: TmaxCron; const aReference: IInterface);
begin
  aCron.KeepAsyncAlive(aReference);
end;

procedure SetMaxCronDestroyDrainHook(const aHook: TmaxCronDestroyDrainHook);
begin
  gMaxCronDestroyDrainHook := aHook;
end;

function GetMaxCronExecutionChargesForTests(const aEvent: IMaxCronEvent): UInt64;
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then
    raise Exception.Create('Expected maxCron event');
  lEvent.fLock.Acquire;
  try
    Result := lEvent.fNumOfDue;
  finally
    lEvent.fLock.Release;
  end;
end;

function GetMaxCronCompletedThroughForTests(const aEvent: IMaxCronEvent): Int64;
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then
    raise Exception.Create('Expected maxCron event');
  lEvent.fLock.Acquire;
  try
    Result := lEvent.fCompletedThroughUtcUs;
  finally
    lEvent.fLock.Release;
  end;
end;

function TryGetMaxCronStoredDueUtcUsForTests(const aEvent: IMaxCronEvent;
  out aDueUtcUs: Int64; out aDueHostZoneName: string): Boolean;
var
  lEvent: TmaxCronEvent;
  lDueZone: ICronZoneRules;
begin
  aDueUtcUs := 0;
  aDueHostZoneName := '';
  if not TryGetCronEvent(aEvent, lEvent) then
    raise Exception.Create('Expected maxCron event');
  lDueZone := nil;
  lEvent.fLock.Acquire;
  try
    if lEvent.fScheduleKind = TmaxCronEvent.TCronScheduleKind.Interval then
    begin
      Result := lEvent.fIntervalHasDeadline;
      if Result then
        aDueUtcUs := lEvent.fIntervalDueUtcUs;
    end else begin
      Result := lEvent.fNextDueUtcMs <> Low(Int64);
      if Result then
        aDueUtcUs := lEvent.fNextDueUtcMs * cCronUsPerMs;
      lDueZone := lEvent.fDueHostZone;
    end;
  finally
    lEvent.fLock.Release;
  end;
  if lDueZone <> nil then
    aDueHostZoneName := lDueZone.GetName;
end;

function GetMaxCronHostZoneInfoForTests(const aCron: TmaxCron;
  out aHostZoneName: string; out aHostZoneRev: Int64; out aRefreshPending: Boolean): Boolean;
var
  lZone: ICronZoneRules;
  lSharedState: ICronSharedState;
begin
  aHostZoneName := '';
  aHostZoneRev := 0;
  aRefreshPending := False;
  lZone := nil;
  lSharedState := nil;
  Supports(aCron.fSharedState, ICronSharedState, lSharedState);
  aCron.fItemsLock.Acquire;
  try
    lZone := aCron.fCronHostZone;
    aRefreshPending := aCron.fCronHostZoneRefreshPending;
    if lSharedState <> nil then
      aHostZoneRev := lSharedState.GetCronHostZoneRevision;
    Result := lZone <> nil;
  finally
    aCron.fItemsLock.Release;
  end;
  if lZone <> nil then
    aHostZoneName := lZone.GetName;
end;

function MaxCronLocksAvailableForTests(const aCron: TmaxCron): Boolean;

  function IsAvailable(const aLock: TCriticalSection): Boolean;
  begin
    Result := aLock.TryEnter;
    if Result then aLock.Release;
  end;

begin
  Result := IsAvailable(aCron.fDefaultsLock) and IsAvailable(aCron.fItemsLock) and
    IsAvailable(aCron.fAsyncLock) and IsAvailable(aCron.fAutoLock) and
    IsAvailable(aCron.fWatchdogLock) and IsAvailable(aCron.fGlobalDispatchLock);
end;

function MaxCronEventLockAvailableForTests(const aEvent: IMaxCronEvent): Boolean;
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then Exit(False);
  Result := lEvent.fLock.TryEnter;
  if Result then lEvent.fLock.Release;
end;

function GetMaxCronPendingFreeCountForTests(const aCron: TmaxCron): Integer;
begin
  aCron.fItemsLock.Acquire;
  try
    Result := aCron.fPendingFree.Count;
  finally
    aCron.fItemsLock.Release;
  end;
end;

function GetMaxCronExcludedDatesForTests(const aEvent: IMaxCronEvent): TArray<Integer>;
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected maxCron event');
  lEvent.fLock.Acquire;
  try
    Result := Copy(lEvent.fExcludedDateSerials);
  finally
    lEvent.fLock.Release;
  end;
end;

function OpenMaxCronSettleTicketForTests(const aEvent: IMaxCronEvent;
  const aThroughUs: Int64; const aThroughAtSettle: Boolean): UInt64;
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected maxCron event');
  lEvent.fLock.Acquire;
  try
    Result := lEvent.OpenSettleTicketLocked(aThroughUs, aThroughAtSettle);
  finally
    lEvent.fLock.Release;
  end;
end;

procedure SettleMaxCronTicketForTests(const aEvent: IMaxCronEvent; const aSeq: UInt64);
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected maxCron event');
  lEvent.SettleTicket(aSeq);
end;

procedure MarkMaxCronSettledForTests(const aEvent: IMaxCronEvent; const aThroughUs: Int64);
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected maxCron event');
  lEvent.fLock.Acquire;
  try
    lEvent.MarkSettledThroughLocked(aThroughUs);
  finally
    lEvent.fLock.Release;
  end;
end;

procedure ResetMaxCronLedgerForTests(const aEvent: IMaxCronEvent; const aThroughUs: Int64);
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected maxCron event');
  lEvent.fLock.Acquire;
  try
    lEvent.ResetSettleLedgerLocked(aThroughUs);
  finally
    lEvent.fLock.Release;
  end;
end;
{$ENDIF}

function SchedulerMonoNowUs: Int64;
begin
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronMonotonicClockHook) then
    Exit(gMaxCronMonotonicClockHook());
  {$ENDIF}
  Result := CronMonotonicNowUs;
end;

function SchedulerWallNowUs: Int64;
begin
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronWallClockHook) then
    Exit(gMaxCronWallClockHook());
  {$ENDIF}
  Result := CronPreciseLocalNowUs;
end;

function TmaxCron.SchedulerUtcNowUs: Int64;
begin
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronUtcClockHook) then Exit(gMaxCronUtcClockHook());
  if Assigned(gMaxCronWallClockHook) then Exit(WallUsToUtcUsForTests(gMaxCronWallClockHook()));
  {$ENDIF}
  Result := CronPreciseUtcNowUs;
end;

function UtcUsToWallUsWithZone(const aUtcUs: Int64; const aZone: ICronZoneRules): Int64;
var
  lUtcMs: Int64;
begin
  lUtcMs := CronFloorDiv(aUtcUs, cCronUsPerMs);
  Result := aUtcUs + aZone.GetPeriod(lUtcMs).OffsetMs * cCronUsPerMs;
end;

{$IFDEF MAXCRON_TESTS}
class function TmaxCron.UtcUsToWallUs(const aUtcUs: Int64): Int64;
begin
  Result := UtcUsToWallUsWithZone(aUtcUs, CronSystemZoneRules);
end;
{$ENDIF}

{$IFDEF MAXCRON_TESTS}
function TmaxCron.WallUsToUtcUsForTests(const aWallUs: Int64): Int64;
var
  lWallMs, lSubUs, lUtcMs: Int64;
  lZone: ICronZoneRules;
  lMap: TCronLocalMapping;
begin
  lWallMs := CronFloorDiv(aWallUs, cCronUsPerMs);
  lSubUs := aWallUs - lWallMs * cCronUsPerMs;
  lZone := CronSystemZoneRules;
  lMap := lZone.MapLocal(lWallMs);
  fDefaultsLock.Acquire;
  try
    lUtcMs := lMap.FirstUtcMs;
    case lMap.Kind of
      clkGap: lUtcMs := lWallMs - lZone.GetPeriod(lMap.FirstUtcMs).OffsetMs;
      clkOverlap:
        if fWallMapHighUs > lMap.FirstUtcMs * cCronUsPerMs + lSubUs then lUtcMs := lMap.SecondUtcMs;
    end;
    Result := lUtcMs * cCronUsPerMs + lSubUs;
    if Result > fWallMapHighUs then fWallMapHighUs := Result;
  finally
    fDefaultsLock.Release;
  end;
end;

function TmaxCron.UtcNowUsForTests: Int64;
begin
  Result := SchedulerUtcNowUs;
end;
{$ENDIF}

type
  TCronIntervalSpan = record
    FirstIndex, Count: Int64;
  end;

  TCronIntervalAfter = (ciaKeep, ciaExpire, ciaRestart, ciaAwait);

  TCronIntervalPick = record
    Spans: TArray<TCronIntervalSpan>;
    Delivered: Int64;
    After: TCronIntervalAfter;
    NextIndex, SkipThroughIndex: Int64;
  end;

const
  cMaxCronExclusionSearchAttempts = 4096;

resourcestring
  rsInvalidIntervalEligibility = 'Invalid interval eligibility arguments.';
  rsHolidayCalendarNotBound = 'Holiday calendar "%s" is not bound to event "%s".';
  rsHolidayCalendarIdRequired = 'A holiday calendar must have a non-blank ID.';

function CronIntervalWindow(const aZone: ICronZoneRules;
  const aValidFrom, aValidTo: TDateTime): TCronIntervalWindow;
begin
  if aZone = nil then
    raise EArgumentException.Create(rsInvalidIntervalEligibility);
  Result.Zone := aZone;
  Result.FromLocalMs := CronDateTimeToMs(aValidFrom);
  Result.ToLocalMs := CronDateTimeToMs(aValidTo);
end;

function CronIntervalFirstUtcMs(const aWindow: TCronIntervalWindow): Int64;
var
  lUtcMs, lCandidate: Int64;
  lPeriod: TCronZonePeriod;
begin
  if aWindow.Zone = nil then
    raise EArgumentException.Create(rsInvalidIntervalEligibility);
  if aWindow.FromLocalMs = 0 then
    Exit(Low(Int64));
  lUtcMs := aWindow.FromLocalMs - cCronZoneMaxAbsOffsetMs;
  repeat
    lPeriod := aWindow.Zone.GetPeriod(lUtcMs);
    lCandidate := Max(lUtcMs, aWindow.FromLocalMs - lPeriod.OffsetMs);
    if (lPeriod.EndUtcMs = cCronZoneUnboundedEnd) or (lCandidate < lPeriod.EndUtcMs) then
      Exit(lCandidate);
    lUtcMs := lPeriod.EndUtcMs;
  until False;
end;

function CronIntervalAnchorUs(const aWindow: TCronIntervalWindow;
  const aCandidateUtcUs: Int64): Int64;
var
  lFirstUtcMs: Int64;
begin
  lFirstUtcMs := CronIntervalFirstUtcMs(aWindow);
  if lFirstUtcMs = Low(Int64) then
    Exit(aCandidateUtcUs);
  Result := Max(aCandidateUtcUs, lFirstUtcMs * cCronUsPerMs);
end;

function CronIntervalNextSpan(const aWindow: TCronIntervalWindow; const aAnchorUtcMs,
  aIntervalMs, aFromIndex: Int64; out aFirst, aCount: Int64): Boolean;
var
  k: Int64;
  lSlot, lEnd, lFrom, lExpiry, lHi, lLowerBound: Int64;
  lPeriod: TCronZonePeriod;
begin
  if (aWindow.Zone = nil) or (aIntervalMs < 1) or (aFromIndex < 0) then
    raise EArgumentException.Create(rsInvalidIntervalEligibility);
  aFirst := aFromIndex;
  aCount := 0;
  if (aWindow.ToLocalMs <> 0) and (aWindow.FromLocalMs > aWindow.ToLocalMs) then
    Exit(False);
  k := aFromIndex;
  lLowerBound := aWindow.FromLocalMs - cCronZoneMaxAbsOffsetMs;
  repeat
    lSlot := aAnchorUtcMs + k * aIntervalMs;
    if (aWindow.FromLocalMs <> 0) and (lSlot < lLowerBound) then
    begin
      Inc(k, CronCeilDiv(lLowerBound - lSlot, aIntervalMs));
      Continue;
    end;

    lPeriod := aWindow.Zone.GetPeriod(lSlot);
    lEnd := High(Int64);
    if lPeriod.EndUtcMs <> cCronZoneUnboundedEnd then
      lEnd := k + CronCeilDiv(lPeriod.EndUtcMs - lSlot, aIntervalMs);
    lExpiry := High(Int64);
    if aWindow.ToLocalMs <> 0 then
      lExpiry := k + Max(Int64(0),
        CronFloorDiv(aWindow.ToLocalMs - lPeriod.OffsetMs - lSlot, aIntervalMs) + 1);
    lFrom := k;
    if aWindow.FromLocalMs <> 0 then
      lFrom := k + Max(Int64(0), CronCeilDiv(aWindow.FromLocalMs - lPeriod.OffsetMs - lSlot, aIntervalMs));

    if (lExpiry <= lFrom) and (lExpiry < lEnd) then
    begin
      aFirst := lExpiry;
      Exit(False);
    end;
    lHi := Min(lExpiry, lEnd);
    if lFrom < lHi then
    begin
      aFirst := lFrom;
      aCount := lHi - lFrom;
      Exit(True);
    end;
    k := lEnd;
  until False;
end;

function CronIntervalSlotEligible(const aWindow: TCronIntervalWindow; const aBatchAnchorMs,
  aSlotMs: Int64; const aIntervalMs: Cardinal): Boolean;
var
  lIndex, lFrom, lFirst, lCount: Int64;
begin
  Result := False;
  if aIntervalMs < 1 then Exit;
  lIndex := (aSlotMs - aBatchAnchorMs) div aIntervalMs;
  lFrom := 0;
  // A tightened upper bound can end the batch before a fold returns a later
  // slot to the window. Walk eligible spans from the original batch deadline.
  while CronIntervalNextSpan(aWindow, aBatchAnchorMs, aIntervalMs, lFrom, lFirst, lCount) do
  begin
    if lFirst > lIndex then Exit;
    if lIndex - lFirst < lCount then Exit(True);
    lFrom := lFirst + lCount;
  end;
end;

procedure AddCronIntervalSpan(var aPick: TCronIntervalPick; const aFirst, aCount: Int64);
var
  lSpanIndex: NativeInt;
begin
  lSpanIndex := Length(aPick.Spans);
  SetLength(aPick.Spans, lSpanIndex + 1);
  aPick.Spans[lSpanIndex].FirstIndex := aFirst;
  aPick.Spans[lSpanIndex].Count := aCount;
  Inc(aPick.Delivered, aCount);
end;

function CronIntervalSelect(const aWindow: TCronIntervalWindow; const aAnchorUtcMs,
  aIntervalMs, aLastDueIndex: Int64; const aMode: TmaxCronIntervalMode;
  const aPolicy: TmaxCronMisfirePolicy; const aLimit: Int64): TCronIntervalPick;
var
  lFirst, lCount, lTake, lLast: Int64;
  lEligible, lSkip: Boolean;
begin
  if (aIntervalMs < 1) or (aLastDueIndex < 0) or (aLimit < 1) or
    (aPolicy = TmaxCronMisfirePolicy.mpDefault) then
    raise EArgumentException.Create(rsInvalidIntervalEligibility);

  Result := Default(TCronIntervalPick);
  Result.SkipThroughIndex := -1;
  lEligible := CronIntervalNextSpan(aWindow, aAnchorUtcMs, aIntervalMs, 0, lFirst, lCount);
  if lFirst > aLastDueIndex then
  begin
    Result.NextIndex := lFirst;
    Exit;
  end;
  if not lEligible then
  begin
    Result.After := TCronIntervalAfter.ciaExpire;
    Exit;
  end;

  lSkip := (aPolicy = TmaxCronMisfirePolicy.mpSkip) and (lFirst < aLastDueIndex);
  if aMode = TmaxCronIntervalMode.ivFixedDelay then
  begin
    if lSkip then
      Result.After := TCronIntervalAfter.ciaRestart
    else begin
      AddCronIntervalSpan(Result, lFirst, 1);
      Result.After := TCronIntervalAfter.ciaAwait;
    end;
    Exit;
  end;

  repeat
    lTake := Min(lCount, aLastDueIndex - lFirst + 1);
    if aPolicy = TmaxCronMisfirePolicy.mpCatchUpAll then
    begin
      lTake := Min(lTake, aLimit - Result.Delivered);
      AddCronIntervalSpan(Result, lFirst, lTake);
    end else if not lSkip and (aPolicy = TmaxCronMisfirePolicy.mpSkip) then
      AddCronIntervalSpan(Result, lFirst, 1);
    lLast := lFirst + lTake - 1;
    lEligible := CronIntervalNextSpan(aWindow, aAnchorUtcMs, aIntervalMs, lLast + 1, lFirst, lCount);
  until not lEligible or (lFirst > aLastDueIndex) or (Result.Delivered >= aLimit);

  if aPolicy = TmaxCronMisfirePolicy.mpFireOnceNow then
    AddCronIntervalSpan(Result, lLast, 1);
  if lSkip then
  begin
    Result.SkipThroughIndex := aLastDueIndex;
    if not lEligible and (lFirst <= aLastDueIndex) then
      Result.SkipThroughIndex := lFirst - 1;
  end;

  if not lEligible and (lFirst <= aLastDueIndex) then
    Result.After := TCronIntervalAfter.ciaExpire
  else
    Result.NextIndex := lFirst;
end;

{$IFDEF MAXCRON_TESTS}
function MaxCronIntervalSelectForTests(const aZone: ICronZoneRules; const aFromLocalMs, aToLocalMs,
  aAnchorUtcMs, aIntervalMs, aLastDueIndex: Int64; const aMode: TmaxCronIntervalMode;
  const aPolicy: TmaxCronMisfirePolicy; const aLimit: Int64;
  out aAfter: Integer; out aNextIndex, aSkipThroughIndex: Int64): TArray<Int64>;
var
  lWindow: TCronIntervalWindow;
  lPick: TCronIntervalPick;
  lSpan: TCronIntervalSpan;
  i, j: NativeInt;
begin
  lWindow.Zone := aZone;
  lWindow.FromLocalMs := aFromLocalMs;
  lWindow.ToLocalMs := aToLocalMs;
  lPick := CronIntervalSelect(lWindow, aAnchorUtcMs, aIntervalMs, aLastDueIndex, aMode, aPolicy, aLimit);
  aAfter := Ord(lPick.After);
  aNextIndex := lPick.NextIndex;
  aSkipThroughIndex := lPick.SkipThroughIndex;
  Result := nil;
  SetLength(Result, NativeInt(lPick.Delivered));
  j := 0;
  for lSpan in lPick.Spans do
    for i := 0 to NativeInt(lSpan.Count) - 1 do
    begin
      Result[j] := lSpan.FirstIndex + i;
      Inc(j);
    end;
end;

function MaxCronIntervalFirstUtcMsForTests(const aZone: ICronZoneRules; const aFromLocalMs: Int64): Int64;
var
  lWindow: TCronIntervalWindow;
begin
  lWindow.Zone := aZone;
  lWindow.FromLocalMs := aFromLocalMs;
  lWindow.ToLocalMs := 0;
  Result := CronIntervalFirstUtcMs(lWindow);
end;
{$ENDIF}

function CronPassKey(const aWallUs: Int64): Int64;
begin
  Result := CronFloorDiv(aWallUs - cCronPassOffsetUs, cCronUsPerSecond);
end;

{ TScheduledEvent }

constructor TCronInterfaceReference.Create(const aValue: IInterface);
begin
  inherited Create;
  fValue := aValue;
end;

function TCronInterfaceReference.GetValue: IInterface;
begin
  Result := fValue;
end;

function TCronInterfaceReference.Identity: Pointer;
begin
  Result := Pointer(fValue);
end;

procedure TCronInterfaceReference.FreeInstance;
var
  lValue: IInterface;
begin
  Pointer(lValue) := Pointer(fValue);
  Pointer(fValue) := nil;
  inherited;
  Finalize(lValue);
end;

constructor TCronHolidayReference.Create(const aCalendar: IMaxCronHolidayCalendar);
begin
  inherited Create;
  fCalendar := aCalendar;
end;

function TCronHolidayReference.GetCalendar: IMaxCronHolidayCalendar;
begin
  Result := fCalendar;
end;

procedure TCronHolidayReference.FreeInstance;
var
  lCalendar: IMaxCronHolidayCalendar;
begin
  // Transfer ownership without running user code until the wrapper is freed.
  Pointer(lCalendar) := Pointer(fCalendar);
  Pointer(fCalendar) := nil;
  inherited;
  Finalize(lCalendar);
end;

procedure TCronCleanupError.Capture;
begin
  if Error = nil then
  begin
    Error := TObject(AcquireExceptionObject);
    Address := ExceptAddr;
  end;
end;

procedure TCronCleanupError.RaiseIfAny;
begin
  if Error <> nil then raise Error at Address;
end;

constructor TmaxCronEvent.Create;
begin
  inherited;
  fNextDueUtcMs := Low(Int64);
  fLastDueUtcMs := Low(Int64);
  fLock := TCriticalSection.Create;
  fId := 0;
  fInvokeMode := TmaxCronInvokeMode.imDefault;
  fOverlapMode := TmaxCronOverlapMode.omAllowOverlap;
  fDayMatchMode := TmaxCronDayMatchMode.dmDefault;
  fDialect := cdMaxCron;
  fMisfirePolicy := TmaxCronMisfirePolicy.mpDefault;
  fRetryMaxAttempts := 0;
  fRetryInitialDelayMs := 0;
  fRetryBackoffMultiplier := 2.0;
  fRetryMaxDelayMs := 30000;
  fTimeZoneId := 'LOCAL';
  fTimeZoneKind := TCronTimeZoneKind.ctzLocal;


  fDstSpringPolicy := TmaxCronDstSpringPolicy.dspSkip;
  fDstFallPolicy := TmaxCronDstFallPolicy.dfpRunOnce;
  fWeekdaysOnly := False;
  fExcludedDatesCsv := '';
  SetLength(fExcludedDateSerials, 0);
  fBlackoutStartTime := 0;
  fBlackoutEndTime := 0;

  fContinuationKind := TCronContinuationKind.cckNone;
  fResolveFromUtcMs := Low(Int64);
  fRunning := 0;
  fSerializedHead := nil;
  fActiveDetachedHead := nil;
  fManualReserved := THashSet<UInt64>.Create;
  fSettleHeadSeq := 1;
  fSettleNextSeq := 1;
  fExecDepth := 0;
  fAllowDisabledDispatch := 0;
  fPendingDestroy := False;
  FValidFrom := 0;
  FValidTo := 0;
  fScheduler := TCronSchedulePlan.Create;
  fScheduler.Dialect := fDialect;
  fScheduler.HashSeed := '';
  FEnabled := false;
end;

destructor TmaxCronEvent.Destroy;
begin
  fManualReserved.Free;
  fCachedSearchPlan.Free;
  fScheduler.Free;
  fLock.Free;
  inherited;
end;

function TmaxCronEvent.AsEventObject: TmaxCronEvent;
begin
  Result := Self;
end;

function TmaxCronEvent.GetIsInterval: Boolean;
begin
  fLock.Acquire;
  try
    Result := fScheduleKind = TCronScheduleKind.Interval;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetIntervalMs: Cardinal;
begin
  fLock.Acquire;
  try
    Result := fIntervalMs;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetIntervalMode: TmaxCronIntervalMode;
begin
  fLock.Acquire;
  try
    if fIntervalFixedDelay then Result := TmaxCronIntervalMode.ivFixedDelay
    else Result := TmaxCronIntervalMode.ivFixedRate;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetExecutionLimitLocked: LongWord;
begin
  if fScheduleKind = TCronScheduleKind.Interval then Result := fIntervalExecutionLimit
  else Result := fScheduler.ExecutionLimit;
end;

function TmaxCronEvent.EffectiveDueCountLocked: UInt64;
begin
  Result := fNumOfDue + UInt64(fDetachedUnreservedCount);
end;

procedure TmaxCronEvent.SetIntervalWakeLocked(const aWakeUs: Int64; const aHasDeadline: Boolean);
begin
  fIntervalWakeUs := aWakeUs;
  fIntervalHasDeadline := aHasDeadline;
  fIntervalWakeParked := False;
  PublishIntervalWakeLocked;
end;

procedure TmaxCronEvent.PublishIntervalWakeLocked;
var
  lHasWake: Boolean;
  lWakeUs: Int64;
begin
  if fRegistered and (fSharedState <> nil) then
  begin
    lHasWake := fIntervalHasDeadline and not fIntervalWakeParked and not fPaused;
    lWakeUs := fIntervalWakeUs;
    if HasDetachedPendingLocked and not fPendingDestroy and not fPaused then
    begin
      if not lHasWake or (fDetachedWakeUs < lWakeUs) then
        lWakeUs := fDetachedWakeUs;
      lHasWake := True;
    end;
    try
      fSharedState.PublishIntervalWake(fId, lWakeUs, lHasWake);
    except
      if lHasWake then
        fSharedState.MarkIntervalWakesDirty;
      raise;
    end;
  end;
end;

procedure TmaxCronEvent.MarkSchedulerHeapDirty;
begin
  if fRegistered and (fSharedState <> nil) then
    fSharedState.MarkHeapDirty;
end;

procedure TmaxCronEvent.ResumeCapacityWakeLocked;
begin
  // A refund permits a new start. A committed last start lets the overdue
  // limit check retire the event. Other outstanding reservations or owed
  // detached retries keep it parked.
  if fIntervalWakeParked and FEnabled and not fPendingDestroy and
    ((EffectiveDueCountLocked < fIntervalExecutionLimit) or (fNumOfExecutions >= fIntervalExecutionLimit)) then
  begin
    fIntervalWakeParked := False;
    try
      PublishIntervalWakeLocked;
    except
      // Never abort a committed start or reservation refund on wake heap growth.
      // The dirty flag triggers a full wake rebuild on the next scheduler pass.
      if fSharedState <> nil then
        fSharedState.MarkIntervalWakesDirty;
    end;
  end;
end;

function TmaxCron.TryCapturePersistenceClock(out aUtcUs, aMonoUs: Int64): Boolean;
const
  cMaxClockAttempts = 8;
  cClockToleranceUs = 2 * cCronUsPerMs;
var
  lAttempt: Integer;
  lBeforeUs, lAfterUs, lUtc1Us, lUtc2Us, lUtcDeltaUs: Int64;
begin
  {$IFDEF MAXCRON_TESTS}
  gMaxCronPersistenceClockValid := False;
  {$ENDIF}
  for lAttempt := 1 to cMaxClockAttempts do
  begin
    lBeforeUs := SchedulerMonoNowUs;
    lUtc1Us := SchedulerUtcNowUs;
    lUtc2Us := SchedulerUtcNowUs;
    lAfterUs := SchedulerMonoNowUs;
    lUtcDeltaUs := lUtc2Us - lUtc1Us;
    if (lAfterUs >= lBeforeUs) and
      (lUtcDeltaUs >= 0) and (lUtcDeltaUs <= lAfterUs - lBeforeUs + cClockToleranceUs) then
    begin
      // P6-02a: let m1/m2 be monotonic times at UTC1/UTC2 and r the net
      // rollback. UTC2-UTC1 = (m2-m1)-r >= 0 implies r <= m2-m1 <= MONO2-m1.
      // Thus UTC1-MONO2 <= the offset at UTC2. This remains conservative
      // only if no further correction occurs after UTC2 (P6-02b boundary).
      // Within that scope, earliest UTC/latest monotonic projects no due late,
      // including a rollback masked by sampling delay. The upper acceptance
      // bound only filters forward jumps; safety uses the nonnegative delta.
      aUtcUs := lUtc1Us;
      aMonoUs := lAfterUs;
      {$IFDEF MAXCRON_TESTS}
      gMaxCronPersistenceUtcUs := aUtcUs; gMaxCronPersistenceMonoUs := aMonoUs;
      gMaxCronPersistenceClockValid := True;
      {$ENDIF}
      Exit(True);
    end;
  end;
  aUtcUs := 0; aMonoUs := 0;
  Result := False;
end;

function IntervalDueAtSample(const aInstalledUtcUs, aMonoDueUs, aUtcUs, aMonoUs: Int64): Int64;
begin
  Result := aUtcUs + (aMonoDueUs - aMonoUs);
  // Keep the installed identity when sampling jitter is below one millisecond.
  // Larger differences retain the clock-correction projection floored to whole UTC
  // milliseconds so live dispatch, preview, and detached replay share one canonical identity.
  if Abs(Result - aInstalledUtcUs) < cCronUsPerMs then
    Result := aInstalledUtcUs
  else
    Result := CronFloorDiv(Result, cCronUsPerMs) * cCronUsPerMs;
end;

const
  cSettleEntryNormal = 0;
  cSettleEntryDetached = 1;
  cSettleEntryExpiredIneligible = 2;

function TmaxCronEvent.CollectSaveEligibilityInputsLocked(const aStartIndex: Integer;
  out aValidFrom, aValidTo: TDateTime; out aIntervalMs: Cardinal; out aRunGen: UInt64;
  out aInputs: TArray<TCronSaveEligibilityInput>): Boolean;
var
  i, lEntryCount, lTailCount: Integer;
  lEntry: TCronSettleEntry;
begin
  Result := False;
  aValidFrom := FValidFrom;
  aValidTo := FValidTo;
  aIntervalMs := fIntervalMs;
  aRunGen := fIntervalRunGeneration;
  lEntryCount := fSettleEntries.Count;
  aInputs := nil;
  if (fScheduleKind <> TCronScheduleKind.Interval) or
    ((aValidFrom = 0) and (aValidTo = 0)) or (aStartIndex >= lEntryCount) then Exit;
  lTailCount := lEntryCount - aStartIndex;
  for i := aStartIndex to lEntryCount - 1 do
  begin
    {$IFDEF MAXCRON_TESTS}
    TInterlocked.Increment(gMaxCronSaveEligibilityCountsForTests.EntriesScanned);
    {$ENDIF}
    lEntry := fSettleEntries[i];
    if lEntry.Settled or lEntry.DetachedReplay or (lEntry.IntervalGeneration = 0) or
      (lEntry.IntervalGeneration <> aRunGen) then Continue;
    if not Result then
    begin
      SetLength(aInputs, lTailCount);
      Result := True;
    end;
    aInputs[i - aStartIndex].NeedsCheck := True;
    aInputs[i - aStartIndex].BatchAnchorMs := lEntry.IntervalBatchAnchorMs;
    aInputs[i - aStartIndex].SlotMs := CronFloorDiv(lEntry.DueUtcUs, cCronUsPerMs);
  end;
end;

function TmaxCronEvent.ClassifySettleEntryLocked(const aIndex: Integer;
  const aPrecomputedEligible: TCronSaveEligibilityCache): Byte;
var
  lEntry: TCronSettleEntry;
  lEligible: Boolean;
begin
  lEntry := fSettleEntries[aIndex];
  if lEntry.Settled then Exit(cSettleEntryNormal);
  if lEntry.DetachedReplay then Exit(cSettleEntryDetached);
  if lEntry.IntervalGeneration = 0 then
  begin
    // Prior-plan cron tickets do not belong to a replacement interval schedule and
    // must not re-enable an expired interval or pull its checkpoint backwards.
    if fScheduleKind = TCronScheduleKind.Interval then
      Exit(cSettleEntryExpiredIneligible);
    Exit(cSettleEntryNormal);
  end;
  if (fScheduleKind <> TCronScheduleKind.Interval) or
    (lEntry.IntervalGeneration <> fIntervalRunGeneration) then Exit(cSettleEntryDetached);
  if fPendingDestroy then
    lEligible := False
  else if (FValidFrom = 0) and (FValidTo = 0) then
    lEligible := True
  else if aIndex < aPrecomputedEligible.Count then
    lEligible := aPrecomputedEligible[aIndex]
  else
    lEligible := False;
  if not FEnabled then
  begin
    if not fAutomaticallyDisabled or lEntry.ExecutionStarted then Exit(cSettleEntryDetached);
    if (lEntry.ExecutionReserved or lEntry.SelectedBeforeExpiry) and lEligible then
      Exit(cSettleEntryDetached);
    Exit(cSettleEntryExpiredIneligible);
  end;
  // Use pre-resolved zone eligibility so a host time-zone shift that moves
  // ValidFrom past a started callback still journals it without calling the zone under fLock.
  if lEntry.ExecutionStarted and not lEligible then
    Exit(cSettleEntryDetached);
  Result := cSettleEntryNormal;
end;

procedure TmaxCronEvent.ClassifySettleEntriesLocked(const aPrecomputedEligible: TCronSaveEligibilityCache;
  out aKinds: TArray<Byte>);
var
  i: Integer;
begin
  SetLength(aKinds, fSettleEntries.Count);
  for i := 0 to fSettleEntries.Count - 1 do
    aKinds[i] := ClassifySettleEntryLocked(i, aPrecomputedEligible);
end;

function TmaxCronEvent.HasDetachedPendingLocked: Boolean;
begin
  Result := fDetachedPendingCount > 0;
end;

function TmaxCronEvent.HasEarlierDetachedPendingLocked(const aSeq: UInt64): Boolean;
var
  i, lLimit: Integer;
  lStartSeq: UInt64;
begin
  Result := False;
  if (fDetachedUnreservedCount = 0) or (aSeq <= fSettleHeadSeq) then Exit;
  lStartSeq := fFirstDetachedUnreservedSeq;
  if lStartSeq < fSettleHeadSeq then
    lStartSeq := fSettleHeadSeq;
  if lStartSeq >= aSeq then Exit;
  lLimit := Integer(aSeq - fSettleHeadSeq);
  if lLimit > fSettleEntries.Count then lLimit := fSettleEntries.Count;
  i := Integer(lStartSeq - fSettleHeadSeq);
  while i < lLimit do
  begin
    // Any earlier detached ticket that has not yet reserved admission (whether still
    // pending or freshly claimed by a retry pass) blocks later serialized detached tickets.
    if CronIsDetachedUnreserved(fSettleEntries[i]) then
    begin
      fFirstDetachedUnreservedSeq := fSettleHeadSeq + UInt64(i);
      Exit(True);
    end;
    Inc(i);
  end;
  fFirstDetachedUnreservedSeq := fSettleHeadSeq + UInt64(lLimit);
end;

function TmaxCronEvent.HasRevocableDetachedIntervalLocked: Boolean;
begin
  Result := fDetachedRevocableCount > 0;
end;

function TmaxCronEvent.DetachedTicketEligibleLocked(const aSeq: UInt64): Boolean;
var
  lEntry: TCronSettleEntry;
begin
  if fPendingDestroy or (aSeq < fSettleHeadSeq) or (aSeq >= fSettleNextSeq) then Exit(False);
  lEntry := fSettleEntries[Integer(aSeq - fSettleHeadSeq)];
  Result := lEntry.DetachedReplay and not lEntry.Settled;
end;

procedure TmaxCronEvent.EnqueueRestoredDetachedLocked(const aDueUtcMs: TArray<Int64>;
  const aAdvanceCheckpoint: Boolean);
var
  i, lOldCount: Integer;
  lOldNextSeq: UInt64;
  lDueUs, lThroughUs: Int64;
  lEntry: TCronSettleEntry;
begin
  if Length(aDueUtcMs) = 0 then Exit;
  fSettleEntries.Reserve(Int64(fSettleEntries.Count) + Length(aDueUtcMs));
  lOldCount := fSettleEntries.Count;
  lOldNextSeq := fSettleNextSeq;
  try
    for i := 0 to High(aDueUtcMs) do
    begin
      lDueUs := aDueUtcMs[i] * cCronUsPerMs;
      // Only a disabled/expired event's detached completion advances the ordinary checkpoint;
      // on an enabled schedule, detached replay must not shift the active interval phase.
      if aAdvanceCheckpoint then lThroughUs := lDueUs else lThroughUs := 0;
      OpenSettleTicketLocked(lThroughUs, False, Low(Int64), lDueUs, 0, 0, False, True);
      lEntry := fSettleEntries[fSettleEntries.Count - 1];
      lEntry.DetachedPending := True;
      UpdateSettleEntryLocked(fSettleEntries.Count - 1, lEntry);
      Inc(fDetachedPendingCount);
    end;
  except
    while fSettleEntries.Count > lOldCount do
    begin
      lEntry := fSettleEntries[fSettleEntries.Count - 1];
      if lEntry.DetachedPending then
        Dec(fDetachedPendingCount);
      if CronIsDetachedRevocable(lEntry) then
        Dec(fDetachedRevocableCount);
      if CronIsDetachedUnreserved(lEntry) then
      begin
        Dec(fDetachedUnreservedCount);
        if fDetachedUnreservedCount = 0 then
          fFirstDetachedUnreservedSeq := 0;
      end;
      fSettleEntries.RemoveLast;
    end;
    fSettleNextSeq := lOldNextSeq;
    raise;
  end;
end;

function TmaxCronEvent.RequeueDetachedTicketLocked(const aSeq: UInt64;
  const aWakeMonoUs: Int64): Boolean;
var
  lIndex: Integer;
  lEntry: TCronSettleEntry;
begin
  Result := False;
  if fPendingDestroy or (aSeq < fSettleHeadSeq) or (aSeq >= fSettleNextSeq) then Exit;
  lIndex := Integer(aSeq - fSettleHeadSeq);
  lEntry := fSettleEntries[lIndex];
  if not lEntry.DetachedReplay or lEntry.Settled or lEntry.ExecutionStarted then Exit;
  try
    RevokeTicketLocked(aSeq, False);
  except
    if fSharedState <> nil then
      fSharedState.MarkIntervalWakesDirty;
  end;
  lEntry := fSettleEntries[lIndex];
  if not lEntry.DetachedPending then
  begin
    lEntry.DetachedPending := True;
    Inc(fDetachedPendingCount);
  end;
  UpdateSettleEntryLocked(lIndex, lEntry);
  if (fDetachedWakeUs = 0) or (aWakeMonoUs < fDetachedWakeUs) then
    fDetachedWakeUs := aWakeMonoUs;
  try
    PublishIntervalWakeLocked;
  except
    if fSharedState <> nil then
      fSharedState.MarkIntervalWakesDirty;
  end;
  Result := True;
end;

function TmaxCronEvent.RequeuePausedDetachedTicket(const aTicket: TCronDispatchTicket;
  const aWakeMonoUs: Int64): Boolean;
begin
  Result := False;
  if not aTicket.DetachedInterval then Exit;
  fLock.Acquire;
  try
    if (fPaused or (aTicket.PauseGeneration <> fPauseGeneration)) and not fPendingDestroy then
      Result := RequeueDetachedTicketLocked(aTicket.SettleSeq, aWakeMonoUs);
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.RevokeDetachedIntervalTicketsLocked;
var
  i: Integer;
  lEntry: TCronSettleEntry;
  lSeq: UInt64;
begin
  fDetachedWakeUs := 0;
  if fDetachedRevocableCount = 0 then Exit;
  for i := 0 to fSettleEntries.Count - 1 do
  begin
    lEntry := fSettleEntries[i];
    if not lEntry.DetachedReplay or lEntry.ExecutionStarted or lEntry.Settled then Continue;
    lSeq := fSettleHeadSeq + UInt64(i);
    RevokeTicketLocked(lSeq, True);
  end;
  DrainSettledPrefixLocked;
end;

procedure TmaxCronEvent.CollectDetachedIntervalDueUtcMsLocked(const aKinds: TArray<Byte>;
  out aDueUtcMs: TArray<Int64>);
var
  lCount, i, lReplacedIndex: Integer;
  lEntry: TCronSettleEntry;
  lLimit, lUnreservedBudget: LongWord;
  lSeq, lReplacedSeq, lHeadInlineId, lEffectiveDue: UInt64;
  lUseLimit, lTransfer, lRunningHead, lSlotBusy, lRevokedDetachedHead, lReplaceFront: Boolean;
  lHasActiveDetachedOverlap: Boolean;
  lKeep: TArray<Boolean>;
  lQueue: TCronPendingSlotQueue;
  lFront, lSlot: TCronPendingSlot;
  lTicket: TCronDispatchTicket;
begin
  aDueUtcMs := nil;
  lLimit := GetExecutionLimitLocked;
  lUseLimit := (fScheduleKind = TCronScheduleKind.Interval) and (lLimit <> 0);
  lEffectiveDue := EffectiveDueCountLocked;
  if lUseLimit and (lEffectiveDue < lLimit) then
    lUnreservedBudget := lLimit - lEffectiveDue
  else
    lUnreservedBudget := 0;

  SetLength(lKeep, fSettleEntries.Count);
  for i := 0 to fSettleEntries.Count - 1 do
    if aKinds[i] = cSettleEntryDetached then
    begin
      lEntry := fSettleEntries[i];
      if lEntry.DetachedReplay or lEntry.ExecutionStarted or lEntry.ExecutionReserved then
        lKeep[i] := True;
    end;

  // Snapshot fPendingExecutions in FIFO order using value fields only; fPendingExecutions
  // keeps owning every ICronExecution so no user reference is released under fLock.
  lQueue := Default(TCronPendingSlotQueue);
  lQueue.Reserve(fPendingExecutions.Count);
  for i := 0 to fPendingExecutions.Count - 1 do
  begin
    lTicket := fPendingExecutions.ItemObject(i).fTicket;
    lSlot.Detached := lTicket.DetachedInterval;
    lSlot.SettleSeq := lTicket.SettleSeq;
    lSlot.Reserved := TicketReservedLocked(lTicket);
    lQueue.Enqueue(lSlot);
  end;

  // Only discount an inline head when the unreserved entry belongs to the exact same
  // inline dispatch batch (which cannot advance to the next slot until its head returns).
  // A RunNow or another batch's inline head still blocks this batch's live admissions.
  lRevokedDetachedHead := IsSerializedHeadRevokedDetachedLocked and not HasActivePendingFollowerLocked;
  lHasActiveDetachedOverlap := HasActiveDetachedOverlapLocked;
  lRunningHead := (TInterlocked.CompareExchange(fRunning, 0, 0) <> 0) or (lQueue.Count > 0);
  lHeadInlineId := fHeadInlineBatchId;

  // Replay unreserved detached entries against the live slot and follower queue using each
  // entry's batch-captured overlap and inline batch identity so head occupancy, follower
  // insertion, coalescing, queue rotation, manual-follower credit transfer, and execution
  // limits match DispatchScheduledCallbacks.
  for i := 0 to fSettleEntries.Count - 1 do
  begin
    if aKinds[i] <> cSettleEntryDetached then Continue;
    lEntry := fSettleEntries[i];
    if lEntry.DetachedReplay or lEntry.ExecutionStarted or lEntry.ExecutionReserved then Continue;
    lSeq := fSettleHeadSeq + UInt64(i);
    if lEntry.BatchOverlap = TmaxCronOverlapMode.omAllowOverlap then
    begin
      if lUseLimit and (lUnreservedBudget = 0) then Continue;
      if lUseLimit then Dec(lUnreservedBudget);
      lKeep[i] := True;
      Continue;
    end;
    if lRunningHead and (lHeadInlineId <> 0) and (lEntry.BatchInlineId = lHeadInlineId) then
    begin
      // This inline batch cannot reach lEntry until its inline head returns and runs
      // ApplyTerminal: promote the front follower (if any) to an async/queued head, or
      // release the slot when the follower queue is empty.
      lHeadInlineId := 0;
      if lQueue.Count > 0 then
        lQueue.Dequeue
      else
        lRunningHead := False;
    end;
    lSlotBusy := ((lQueue.Count > 0) or lRunningHead) and
      not ((lEntry.BatchOverlap = TmaxCronOverlapMode.omSkipIfRunning) and lRevokedDetachedHead);
    if lEntry.BatchOverlap = TmaxCronOverlapMode.omSkipIfRunning then
      lSlotBusy := lSlotBusy or lHasActiveDetachedOverlap;
    if not lSlotBusy then
    begin
      if lUseLimit and (lUnreservedBudget = 0) then Continue;
      if lUseLimit then Dec(lUnreservedBudget);
      lKeep[i] := True;
      if lRevokedDetachedHead then
      begin
        lRevokedDetachedHead := False;
        lQueue.Clear;
        lRunningHead := False;
        lHeadInlineId := 0;
      end;
      if lEntry.BatchInlineId = 0 then
      begin
        lRunningHead := True;
        lHeadInlineId := 0;
      end;
    end else if lEntry.BatchOverlap = TmaxCronOverlapMode.omSkipIfRunning then
    begin
      Continue;
    end else begin
      lTransfer := False;
      lReplaceFront := False;
      if (lEntry.BatchOverlap = TmaxCronOverlapMode.omSerializeCoalesce) and (lQueue.Count > 0) then
      begin
        lFront := lQueue.Peek;
        lReplaceFront := not lFront.Detached;
        lTransfer := lReplaceFront and lFront.Reserved;
      end;
      if not lTransfer then
      begin
        if lUseLimit and (lUnreservedBudget = 0) then Continue;
        if lUseLimit then Dec(lUnreservedBudget);
      end;
      if lReplaceFront then
      begin
        lReplacedSeq := lFront.SettleSeq;
        if (lReplacedSeq <> 0) and (lReplacedSeq >= fSettleHeadSeq) and (lReplacedSeq < fSettleNextSeq) then
        begin
          lReplacedIndex := Integer(lReplacedSeq - fSettleHeadSeq);
          lKeep[lReplacedIndex] := False;
        end;
        lQueue.Dequeue;
      end;
      lSlot.Detached := False;
      lSlot.SettleSeq := lSeq;
      lSlot.Reserved := True;
      lQueue.Enqueue(lSlot);
      lKeep[i] := True;
    end;
  end;

  lCount := 0;
  for i := 0 to fSettleEntries.Count - 1 do
    if lKeep[i] then Inc(lCount);
  if lCount = 0 then Exit;
  SetLength(aDueUtcMs, lCount);
  lCount := 0;
  for i := 0 to fSettleEntries.Count - 1 do
  begin
    if not lKeep[i] then Continue;
    lEntry := fSettleEntries[i];
    // Preserve the exact UTC occurrence identity already captured in the selected ticket.
    aDueUtcMs[lCount] := CronFloorDiv(lEntry.DueUtcUs, cCronUsPerMs);
    Inc(lCount);
  end;
end;

function TmaxCronEvent.PersistenceCheckpointLocked(const aClockCoherent: Boolean;
  const aUtcUs, aMonoUs: Int64; const aKinds: TArray<Byte>;
  out aEarliestUtcUs: Int64; out aSkippedSettledStarts: UInt64;
  out aHasNonDetachedUnsettled: Boolean): Int64;
var
  lDueUs, lPredecessorUs, lBoundUs, lEffectiveThrough: Int64;
  lEntry: TCronSettleEntry;
  i: Integer;
begin
  // Every event uses the one immutable save-wide pair/fallback result.
  // Never resample during serialization: the detectable window ends at UTC2.
  // Low(Int64) requests the absent-checkpoint legacy fallback without using
  // any rejected pair. Live decisions retain their existing pass anchor.
  aSkippedSettledStarts := 0;
  aHasNonDetachedUnsettled := False;
  lEffectiveThrough := fCompletedThroughUtcUs;
  i := 0;
  while (i < fSettleEntries.Count) and (fSettleEntries[i].Settled or (aKinds[i] <> cSettleEntryNormal)) do
  begin
    if fSettleEntries[i].Settled then
    begin
      if fSettleEntries[i].ThroughUs > lEffectiveThrough then
        lEffectiveThrough := fSettleEntries[i].ThroughUs;
      if fSettleEntries[i].ExecutionStarted then
        Inc(aSkippedSettledStarts);
    end;
    Inc(i);
  end;
  // Preserve execution charges for started tickets excluded from both the
  // ordinary checkpoint and the detached journal (for example, an in-flight
  // prior-plan cron callback after switching to a replacement interval).
  for i := 0 to fSettleEntries.Count - 1 do
    if not fSettleEntries[i].Settled and
      (aKinds[i] = cSettleEntryExpiredIneligible) and
      fSettleEntries[i].ExecutionStarted then
      Inc(aSkippedSettledStarts);
  if not aClockCoherent and (fScheduleKind = TCronScheduleKind.Interval) then
  begin
    for i := 0 to fSettleEntries.Count - 1 do
      if not fSettleEntries[i].Settled and (aKinds[i] = cSettleEntryNormal) then
      begin
        aHasNonDetachedUnsettled := True;
        Break;
      end;
    aEarliestUtcUs := Low(Int64);
    Exit(0);
  end;
  aEarliestUtcUs := High(Int64);
  if FEnabled then
  begin
    if (fScheduleKind = TCronScheduleKind.Interval) and fIntervalHasDeadline then
      aEarliestUtcUs := IntervalDueAtSample(fIntervalDueUtcUs, fIntervalDueUs, aUtcUs, aMonoUs)
    else if (fScheduleKind = TCronScheduleKind.Cron) and (fNextDueUtcMs <> Low(Int64)) then
      aEarliestUtcUs := fNextDueUtcMs * cCronUsPerMs;
  end;
  for i := 0 to fSettleEntries.Count - 1 do
  begin
    lEntry := fSettleEntries[i];
    if lEntry.Settled or (aKinds[i] <> cSettleEntryNormal) then Continue;
    aHasNonDetachedUnsettled := True;
    lDueUs := lEntry.DueUtcUs;
    if lEntry.MonoDueUs <> Low(Int64) then
    begin
      if not aClockCoherent then
      begin
        aEarliestUtcUs := Low(Int64);
        Exit(0);
      end;
      lDueUs := IntervalDueAtSample(lEntry.DueUtcUs, lEntry.MonoDueUs, aUtcUs, aMonoUs);
    end;
    if lDueUs < aEarliestUtcUs then aEarliestUtcUs := lDueUs;
  end;
  Result := lEffectiveThrough;
  if not aClockCoherent then Result := 0;
  if aEarliestUtcUs <> High(Int64) then
  begin
    // Derived from restore: interval resumes at C + I, so C <= due - I.
    // Cron searches strictly after C, so C <= due - 1 ms. These are save
    // bounds only; the in-memory ledger remains monotone between resets.
    lPredecessorUs := cCronUsPerMs;
    if fScheduleKind = TCronScheduleKind.Interval then
      lPredecessorUs := Int64(fIntervalMs) * cCronUsPerMs;
    lBoundUs := aEarliestUtcUs - lPredecessorUs;
    if Result > lBoundUs then Result := lBoundUs;
  end;
  if Result <= 0 then Result := 0
  else Result := CronFloorDiv(Result, cCronUsPerMs) * cCronUsPerMs;
end;

function CronIntervalDeadlineUtcUs(const aAnchorUtcUs: Int64): Int64;
begin
  // The checkpoint stores whole UTC milliseconds. Use that same phase live.
  Result := CronFloorDiv(aAnchorUtcUs, cCronUsPerMs) * cCronUsPerMs;
end;

procedure TmaxCronEvent.SetIntervalDeadlineLocked(const aAnchorUtcUs, aMonoUs, aUtcUs: Int64);
begin
  fIntervalDueUtcUs := CronIntervalDeadlineUtcUs(aAnchorUtcUs);
  fIntervalDueUs := aMonoUs + (fIntervalDueUtcUs - aUtcUs);
end;

procedure TmaxCronEvent.ResetIntervalScheduleLocked(const aClock: TmaxCron.TIntervalPassClock;
  const aAnchorUs: Int64; const aDeferred: PCronDeferredZones);
var
  lValidToUs: Int64;
begin
  Inc(fIntervalRunGeneration);
  fIntervalAwaitingCompletion := False;
  fIntervalDueUs := 0;
  if FEnabled then
  begin
    MarkSettledThroughLocked(aClock.UtcUs);
    if not fPendingDestroy then
    begin
      lValidToUs := CronDateTimeToInstantUs(FValidTo);
      if (lValidToUs > 0) and (lValidToUs < aClock.WallUs) then
        DisableAutomaticallyLocked(aDeferred)
      else begin
        SetIntervalDeadlineLocked(aAnchorUs, aClock.MonoUs, aClock.UtcUs);
        if fPaused then
        begin
          fPausedRemainingUs := Max(Int64(0), fIntervalDueUs - aClock.MonoUs);
          fIntervalDueUs := 0;
        end;
      end;
    end;
  end;
  RevokeIneligibleIntervalTicketsLocked;
  SetIntervalWakeLocked(fIntervalDueUs, FEnabled and not fPendingDestroy and not fPaused);
end;

function TmaxCronEvent.StageIntervalAnchorLocked(const aCandidateUtcUs: Int64;
  const aValidFrom, aValidTo: TDateTime; var aStaged: TCronStagedIntervalAnchor;
  const aItemsLock: TCriticalSection): Boolean;
var
  lZone: ICronZoneRules;
  lWindow: TCronIntervalWindow;
  lHostZoneRev: Int64;
  lError: TCronCleanupError;
begin
  if fSharedState <> nil then
    lHostZoneRev := fSharedState.GetCronHostZoneRevision
  else
    lHostZoneRev := 0;
  if aStaged.Ready and (aStaged.ValidFrom = aValidFrom) and (aStaged.ValidTo = aValidTo) and
    (aStaged.CandidateUtcUs = aCandidateUtcUs) and (aStaged.HostZoneRevision = lHostZoneRev) then
    Exit(True);
  aStaged.ValidFrom := aValidFrom;
  aStaged.ValidTo := aValidTo;
  aStaged.CandidateUtcUs := aCandidateUtcUs;
  aStaged.HostZoneRevision := lHostZoneRev;
  lZone := nil;
  lWindow := Default(TCronIntervalWindow);
  lError := Default(TCronCleanupError);
  fLock.Release;
  if aItemsLock <> nil then aItemsLock.Release;
  try
    try
      lZone := CronSystemZoneRules;
      lWindow := CronIntervalWindow(lZone, aStaged.ValidFrom, aStaged.ValidTo);
      aStaged.AnchorUs := CronIntervalAnchorUs(lWindow, aStaged.CandidateUtcUs);
    except
      lError.Capture;
    end;
    try
      Finalize(lWindow.Zone);
    except
      lError.Capture;
    end;
    try
      Finalize(lZone);
    except
      lError.Capture;
    end;
  finally
    if aItemsLock <> nil then aItemsLock.Acquire;
    fLock.Acquire;
  end;
  lError.RaiseIfAny;
  aStaged.Ready := True;
  Result := False;
end;

function TmaxCronEvent.StageExpiredIntervalTicketsLocked(const aValidFrom, aValidTo: TDateTime;
  var aStaged: TCronStagedExpiredTickets): Boolean;
var
  lInputs: TArray<TCronSaveEligibilityInput>;
  lZone: ICronZoneRules;
  lWindow: TCronIntervalWindow;
  lEntry: TCronSettleEntry;
  lCurHostZoneRev: Int64;
  lNeedZone: Boolean;
  lError: TCronCleanupError;
  i: Integer;
begin
  if (aValidFrom = 0) and (aValidTo = 0) then
  begin
    aStaged.Eligible := nil;
    Exit(True);
  end;
  lNeedZone := False;
  for i := 0 to fSettleEntries.Count - 1 do
  begin
    lEntry := fSettleEntries[i];
    if (lEntry.IntervalGeneration = fIntervalRunGeneration) and (lEntry.IntervalGeneration <> 0) and
      not lEntry.ExecutionStarted and not lEntry.Settled and
      (fAutomaticallyDisabled and (lEntry.ExecutionReserved or lEntry.SelectedBeforeExpiry)) then
    begin
      lNeedZone := True;
      Break;
    end;
  end;
  if not lNeedZone then
  begin
    aStaged.Eligible := nil;
    Exit(True);
  end;
  if fSharedState <> nil then
    lCurHostZoneRev := fSharedState.GetCronHostZoneRevision
  else
    lCurHostZoneRev := 0;
  if aStaged.Ready and (aStaged.ValidFrom = aValidFrom) and (aStaged.ValidTo = aValidTo) and
    (aStaged.RunGeneration = fIntervalRunGeneration) and (aStaged.HeadSeq = fSettleHeadSeq) and
    (aStaged.HostZoneRevision = lCurHostZoneRev) and
    (aStaged.IntervalMs = fIntervalMs) and (aStaged.EntryCount = fSettleEntries.Count) then
    Exit(True);

  aStaged.ValidFrom := aValidFrom;
  aStaged.ValidTo := aValidTo;
  aStaged.RunGeneration := fIntervalRunGeneration;
  aStaged.HeadSeq := fSettleHeadSeq;
  aStaged.HostZoneRevision := lCurHostZoneRev;
  aStaged.IntervalMs := fIntervalMs;
  aStaged.EntryCount := fSettleEntries.Count;
  SetLength(lInputs, fSettleEntries.Count);
  for i := 0 to fSettleEntries.Count - 1 do
  begin
    lEntry := fSettleEntries[i];
    lInputs[i].NeedsCheck := (lEntry.IntervalGeneration = fIntervalRunGeneration) and
      (lEntry.IntervalGeneration <> 0) and not lEntry.ExecutionStarted and not lEntry.Settled and
      (fAutomaticallyDisabled and (lEntry.ExecutionReserved or lEntry.SelectedBeforeExpiry));
    if lInputs[i].NeedsCheck then
    begin
      lInputs[i].BatchAnchorMs := lEntry.IntervalBatchAnchorMs;
      lInputs[i].SlotMs := CronFloorDiv(lEntry.DueUtcUs, cCronUsPerMs);
    end;
  end;
  lZone := nil;
  lWindow := Default(TCronIntervalWindow);
  lError := Default(TCronCleanupError);
  fLock.Release;
  try
    try
      lZone := CronSystemZoneRules;
      lWindow := CronIntervalWindow(lZone, aStaged.ValidFrom, aStaged.ValidTo);
      SetLength(aStaged.Eligible, Length(lInputs));
      for i := 0 to High(lInputs) do
        if lInputs[i].NeedsCheck then
          aStaged.Eligible[i] := CronIntervalSlotEligible(
            lWindow, lInputs[i].BatchAnchorMs, lInputs[i].SlotMs, aStaged.IntervalMs)
        else
          aStaged.Eligible[i] := False;
    except
      lError.Capture;
    end;
    try
      Finalize(lWindow.Zone);
    except
      lError.Capture;
    end;
    try
      Finalize(lZone);
    except
      lError.Capture;
    end;
  finally
    fLock.Acquire;
  end;
  lError.RaiseIfAny;
  aStaged.Ready := True;
  Result := False;
end;

function TmaxCronEvent.StageCronSearchLocked(const aBaseUtcMs, aRetryBaseUtcMs: Int64;
  const aContinuationKind: TCronContinuationKind; const aUseRearmCursor: Boolean;
  var aStaged: TCronStagedCronSearch; const aOverrides: TCronSearchOverrides;
  const aItemsLock: TCriticalSection; const aConvertUtcMs: Int64): Boolean;
var
  lProxy: TCronSearchProxy;
  lReusablePlan: TCronSchedulePlan;
  lReusableRevision: UInt64;
  lRearmHostZone: ICronZoneRules;
  lRearmResolveFromUtcMs: Int64;
  lError: TCronCleanupError;
begin
  if aStaged.Ready and SameClockStateLocked(aStaged.State) and
    (aStaged.BaseUtcMs = aBaseUtcMs) and (aStaged.RetryBaseUtcMs = aRetryBaseUtcMs) and
    (aStaged.ConvertUtcMs = aConvertUtcMs) and
    (aStaged.ContinuationKind = aContinuationKind) and (aStaged.UseRearmCursor = aUseRearmCursor) and
    (aStaged.HostZonePtr = Pointer(aOverrides.HostZone)) and
    (aStaged.OverrideValidity = aOverrides.OverrideValidity) and
    (not aOverrides.OverrideValidity or
      ((aStaged.ValidFrom = aOverrides.ValidFrom) and (aStaged.ValidTo = aOverrides.ValidTo))) and
    (aStaged.OverrideDayMatchMode = aOverrides.OverrideDayMatchMode) and
    (not aOverrides.OverrideDayMatchMode or (aStaged.DayMatchMode = aOverrides.DayMatchMode)) then
    Exit(True);

  aStaged.State := CaptureClockStateLocked;
  aStaged.BaseUtcMs := aBaseUtcMs;
  aStaged.RetryBaseUtcMs := aRetryBaseUtcMs;
  aStaged.ConvertUtcMs := aConvertUtcMs;
  aStaged.ContinuationKind := aContinuationKind;
  aStaged.UseRearmCursor := aUseRearmCursor;
  aStaged.HostZonePtr := Pointer(aOverrides.HostZone);
  aStaged.OverrideValidity := aOverrides.OverrideValidity;
  aStaged.ValidFrom := aOverrides.ValidFrom;
  aStaged.ValidTo := aOverrides.ValidTo;
  aStaged.OverrideDayMatchMode := aOverrides.OverrideDayMatchMode;
  aStaged.DayMatchMode := aOverrides.DayMatchMode;
  lRearmHostZone := nil;
  lRearmResolveFromUtcMs := Low(Int64);
  lReusablePlan := nil;
  lReusableRevision := 0;
  // Allocate proxy before taking lRearmHostZone so an OOM in proxy creation never
  // unwinds a retained zone reference while fLock is still held.
  lProxy := TCronSearchProxy.CreateSnapshotLocked(Self, aOverrides);
  if aUseRearmCursor then
  begin
    lRearmHostZone := fDueHostZone;
    lRearmResolveFromUtcMs := fResolveFromUtcMs;
  end;
  lError := Default(TCronCleanupError);
  fLock.Release;
  if aItemsLock <> nil then aItemsLock.Release;
  try
    try
      aStaged.Outcome := lProxy.ExecuteSearch(aBaseUtcMs, aRetryBaseUtcMs, aContinuationKind,
        aUseRearmCursor, lRearmHostZone, lRearmResolveFromUtcMs, aOverrides.HostZone, aConvertUtcMs);
    except
      lError.Capture;
    end;
    try
      Finalize(lRearmHostZone);
    except
      lError.Capture;
    end;
    lReusablePlan := lProxy.DetachReusableScheduler(lReusableRevision);
    try
      lProxy.Free;
    except
      lError.Capture;
    end;
  finally
    if aItemsLock <> nil then aItemsLock.Acquire;
    fLock.Acquire;
  end;
  ReturnSearchPlanLocked(lReusablePlan, lReusableRevision);
  lReusablePlan.Free;
  lError.RaiseIfAny;
  aStaged.Ready := True;
  Result := False;
end;

function TmaxCronEvent.StageCronSearchLocked(const aSchedulerOverride: TCronSchedulePlan;
  const aBaseUtcMs, aRetryBaseUtcMs: Int64; const aContinuationKind: TCronContinuationKind;
  const aUseRearmCursor: Boolean; var aStaged: TCronStagedCronSearch;
  const aOverrideValidity: Boolean; const aValidFrom, aValidTo: TDateTime;
  const aItemsLock: TCriticalSection): Boolean;
var
  lOverrides: TCronSearchOverrides;
begin
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.Scheduler := aSchedulerOverride;
  lOverrides.OverrideValidity := aOverrideValidity;
  lOverrides.ValidFrom := aValidFrom;
  lOverrides.ValidTo := aValidTo;
  Result := StageCronSearchLocked(aBaseUtcMs, aRetryBaseUtcMs, aContinuationKind,
    aUseRearmCursor, aStaged, lOverrides, aItemsLock);
end;

function TmaxCronEvent.StageCronTicketEligibleLocked(const aTicket: TCronDispatchTicket;
  var aStaged: TCronStagedTicketEligibility): Boolean;
var
  lProxy: TCronSearchProxy;
  lReusablePlan: TCronSchedulePlan;
  lReusableRevision: UInt64;
  lCurHostZoneRev: Int64;
  lError: TCronCleanupError;
begin
  if fSharedState <> nil then
    lCurHostZoneRev := fSharedState.GetCronHostZoneRevision
  else
    lCurHostZoneRev := 0;
  if fScheduleKind <> TCronScheduleKind.Cron then
  begin
    aStaged.Ready := True;
    aStaged.ScheduleGeneration := fScheduleGeneration;
    aStaged.EligibilityRevision := fCronEligibilityRevision;
    aStaged.ScheduledUtcUs := aTicket.ScheduledUtcUs;
    aStaged.HostZoneRevision := lCurHostZoneRev;
    aStaged.Eligible := False;
    Exit(True);
  end;
  if aStaged.Ready and (aStaged.ScheduleGeneration = fScheduleGeneration) and
    (aStaged.EligibilityRevision = fCronEligibilityRevision) and
    (aStaged.ScheduledUtcUs = aTicket.ScheduledUtcUs) and
    (aStaged.HostZoneRevision = lCurHostZoneRev) then
    Exit(True);
  aStaged.ScheduleGeneration := fScheduleGeneration;
  aStaged.EligibilityRevision := fCronEligibilityRevision;
  aStaged.ScheduledUtcUs := aTicket.ScheduledUtcUs;
  aStaged.HostZoneRevision := lCurHostZoneRev;
  lReusablePlan := nil;
  lReusableRevision := 0;
  lProxy := TCronSearchProxy.CreateSnapshotLocked(Self, Default(TCronSearchOverrides));
  lError := Default(TCronCleanupError);
  fLock.Release;
  try
    try
      aStaged.Eligible := lProxy.CheckTicketEligible(aStaged.ScheduledUtcUs);
    except
      lError.Capture;
    end;
    lReusablePlan := lProxy.DetachReusableScheduler(lReusableRevision);
    try
      lProxy.Free;
    except
      lError.Capture;
    end;
  finally
    fLock.Acquire;
  end;
  ReturnSearchPlanLocked(lReusablePlan, lReusableRevision);
  lReusablePlan.Free;
  lError.RaiseIfAny;
  aStaged.Ready := True;
  Result := False;
end;

function TmaxCronEvent.StagePrepareRestoredCronDueLocked(const aNext, aLast: TDateTime;
  const aNeedsResolve: Boolean; var aPrepared: Boolean; var aDueState: TCronClockState;
  var aHasSavedDue: Boolean; var aDue: TCronRestoredDue;
  const aItemsLock: TCriticalSection): Boolean;
var
  lProxy: TCronSearchProxy;
  lReusablePlan: TCronSchedulePlan;
  lReusableRevision: UInt64;
  lCurrentNext: TDateTime;
  lCurrentCont: TCronContinuationKind;
  lError: TCronCleanupError;
begin
  if aPrepared and SameClockStateLocked(aDueState) then
    Exit(True);
  aDueState := CaptureClockStateLocked;
  lCurrentNext := fNextSchedule;
  lCurrentCont := fContinuationKind;
  lReusablePlan := nil;
  lReusableRevision := 0;
  lProxy := TCronSearchProxy.CreateSnapshotLocked(Self, Default(TCronSearchOverrides));
  lError := Default(TCronCleanupError);
  fLock.Release;
  if aItemsLock <> nil then aItemsLock.Release;
  try
    try
      aHasSavedDue := lProxy.ExecutePrepareRestoredDue(aNext, aLast, aNeedsResolve,
        lCurrentNext, lCurrentCont, aDue);
    except
      lError.Capture;
    end;
    lReusablePlan := lProxy.DetachReusableScheduler(lReusableRevision);
    try
      lProxy.Free;
    except
      lError.Capture;
    end;
  finally
    if aItemsLock <> nil then aItemsLock.Acquire;
    fLock.Acquire;
  end;
  ReturnSearchPlanLocked(lReusablePlan, lReusableRevision);
  lReusablePlan.Free;
  lError.RaiseIfAny;
  aPrepared := True;
  Result := False;
end;

procedure TmaxCronEvent.ApplyCronSearchOutcomeLocked(var aOutcome: TCronSearchOutcome;
  var aDeferred: TCronDeferredZones);
begin
  {$IFDEF MAXCRON_TESTS}
  fNamedSearchCalls := aOutcome.SearchCalls;
  fNamedSearchAttempts := aOutcome.SearchAttempts;
  fNamedFastSearchAttempts := aOutcome.FastSearchAttempts;
  {$ENDIF}
  fNextDueUtcMs := aOutcome.NextDueUtcMs;
  fResolveFromUtcMs := aOutcome.ResolveFromUtcMs;
  fDueBaseUtcMs := aOutcome.DueBaseUtcMs;
  if aOutcome.HasNextSchedule then
    fNextSchedule := aOutcome.NextSchedule;
  if aOutcome.SetEventZone then
    aDeferred.MoveIntoLocked(fEventZone, aOutcome.EventZone);
  aDeferred.MoveIntoLocked(fDueHostZone, aOutcome.DueHostZone);
end;

procedure TmaxCronEvent.AddActiveDetachedLocked(const aExecution: TCronExecution);
begin
  aExecution.fDetachedPrev := nil;
  aExecution.fDetachedNext := fActiveDetachedHead;
  if fActiveDetachedHead <> nil then
    fActiveDetachedHead.fDetachedPrev := aExecution;
  fActiveDetachedHead := aExecution;
  aExecution.fTracksDetachedActive := True;
end;

procedure TmaxCronEvent.RemoveActiveDetachedLocked(const aExecution: TCronExecution);
begin
  if not aExecution.fTracksDetachedActive then Exit;
  if aExecution.fDetachedPrev <> nil then
    aExecution.fDetachedPrev.fDetachedNext := aExecution.fDetachedNext
  else if fActiveDetachedHead = aExecution then
    fActiveDetachedHead := aExecution.fDetachedNext;
  if aExecution.fDetachedNext <> nil then
    aExecution.fDetachedNext.fDetachedPrev := aExecution.fDetachedPrev;
  aExecution.fDetachedPrev := nil;
  aExecution.fDetachedNext := nil;
  aExecution.fTracksDetachedActive := False;
end;

function TmaxCronEvent.HasActiveDetachedOverlapLocked: Boolean;
var
  lCur, lNext: TCronExecution;
begin
  lCur := fActiveDetachedHead;
  while lCur <> nil do
  begin
    // An already-started detached callback suppresses omSkipIfRunning until ApplyTerminal,
    // while an unstarted detached wrapper stops suppressing as soon as its ticket is revoked.
    if lCur.fStarted or
      (DetachedTicketEligibleLocked(lCur.fTicket.SettleSeq) and TicketReservedLocked(lCur.fTicket)) then
      Exit(True);
    // Once unstarted and ineligible/unreserved, this wrapper can never become active again;
    // unlink it lazily so repeated checks stay O(1) amortized.
    lNext := lCur.fDetachedNext;
    RemoveActiveDetachedLocked(lCur);
    lCur := lNext;
  end;
  Result := False;
end;

function TmaxCronEvent.IsSerializedHeadRevokedDetachedLocked: Boolean;
begin
  Result := (fSerializedHead <> nil) and
    fSerializedHead.fTicket.DetachedInterval and
    not fSerializedHead.fStarted and
    (not DetachedTicketEligibleLocked(fSerializedHead.fTicket.SettleSeq) or
     not TicketReservedLocked(fSerializedHead.fTicket));
end;

function TmaxCronEvent.HasActivePendingFollowerLocked: Boolean;
var
  i: Integer;
  lExec: TCronExecution;
  lNeedZone: Boolean;
  lValidFrom, lValidTo: TDateTime;
  lIntervalMs: Cardinal;
  lBatchAnchorMs, lSlotMs: Int64;
begin
  Result := False;
  for i := fPendingExecutions.DeadPrefixCount to fPendingExecutions.Count - 1 do
  begin
    lExec := fPendingExecutions.ItemObject(i);
    if lExec.fTicket.DetachedInterval then
    begin
      if DetachedTicketEligibleLocked(lExec.fTicket.SettleSeq) and TicketReservedLocked(lExec.fTicket) then
        Exit(True);
    end else if (lExec.fTicket.RunGeneration <> 0) and not lExec.fTicket.Recovery and
      (lExec.fTicket.ManualSeq = 0) then
    begin
      if IntervalTicketBaseEligibleLocked(lExec.fTicket.SettleSeq, lNeedZone,
        lValidFrom, lValidTo, lIntervalMs, lBatchAnchorMs, lSlotMs) and
        TicketReservedLocked(lExec.fTicket) then
        Exit(True);
    end else if lExec.fTicket.Recovery then
    begin
      if RecoveryTicketCurrentLocked(lExec.fTicket) then
        Exit(True);
    end else if TicketReservedLocked(lExec.fTicket) then
      Exit(True);
    // An inactive pending follower can never become active again; advance the dead prefix
    // cursor so repeated checks stay O(1) amortized.
    fPendingExecutions.DeadPrefixCount := i + 1;
  end;
end;

function ClampRestoredIntervalDue(const aSavedUs, aLatestUs: Int64): Int64;
begin
  // A sub-millisecond difference can be entirely due to restore sampling skew.
  if aSavedUs - aLatestUs >= cCronUsPerMs then Result := aLatestUs
  else Result := aSavedUs;
end;

function TmaxCronEvent.CompleteIntervalRun(const aRunGeneration: UInt64): Int64;
var
  lSample: TCronScheduleClock;
  lClockKind: TCronScheduleClockKind;
begin
  lSample := Default(TCronScheduleClock);
  Result := 0;
  fLock.Acquire;
  try
    repeat
      if not fIntervalAwaitingCompletion or (aRunGeneration <> fIntervalRunGeneration) then Exit;
      lClockKind := sckUtc;
      if FEnabled and not fPendingDestroy and (fScheduleKind = TCronScheduleKind.Interval) and
        fIntervalFixedDelay and not fPaused then
        lClockKind := sckUtcMono;
    until ScheduleClockReadyLocked(lClockKind, lSample);
    // The same completion sample supplies both the checkpoint and any rearm.
    Result := lSample.Clock.UtcUs;
    fIntervalAwaitingCompletion := False;
    if FEnabled and not fPendingDestroy and (fScheduleKind = TCronScheduleKind.Interval) and
      fIntervalFixedDelay then
    begin
      // UTC before monotonic is conservative if sampling is delayed. Settlement
      // uses this same UTC sample, never a later read after rearming the due.
      if fPaused then
        fPausedRemainingUs := Int64(fIntervalMs) * cCronUsPerMs
      else begin
        SetIntervalDeadlineLocked(Result + Int64(fIntervalMs) * cCronUsPerMs, lSample.Clock.MonoUs, Result);
        try
          SetIntervalWakeLocked(fIntervalDueUs);
        except
          // Never abort fixed-delay completion settlement on wake heap growth;
          // the dirty flag repairs the newly installed deadline on the next pass.
          if fSharedState <> nil then
            fSharedState.MarkIntervalWakesDirty;
        end;
      end;
    end;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.ResolveScheduleMisfire(const aKind: TCronScheduleKind; var aPolicy: TmaxCronMisfirePolicy;
  out aCatchUpLimit: Cardinal);
var
  lDefault: TmaxCronMisfirePolicy;
begin
  aCatchUpLimit := 1;
  if (aPolicy = mpDefault) or ((aKind = TCronScheduleKind.Cron) and (aPolicy = mpCatchUpAll)) then
  begin
    if (fSharedState = nil) or not fSharedState.TryGetMisfireDefaults(lDefault, aCatchUpLimit) then
    begin
      lDefault := mpCatchUpAll;
      aCatchUpLimit := 1;
    end;
    if aPolicy = mpDefault then
      aPolicy := lDefault;
  end;
  if (aKind = TCronScheduleKind.Interval) and (aCatchUpLimit = 0) then
    aCatchUpLimit := 1;
end;

procedure TmaxCronEvent.ProcessDetachedIntervalDue(const aClock: TmaxCron.TIntervalPassClock;
  var aDispatchError: TObject);
var
  lOnEvent: TmaxCronNotifyEvent;
  lOnProc: TmaxCronNotifyProc;
  lInvokeMode: TmaxCronInvokeMode;
  lOverlap, lDispatchOverlap: TmaxCronOverlapMode;
  lTickets: TArray<TCronDispatchTicket>;
  lEntry: TCronSettleEntry;
  i, j, lCount: Integer;
begin
  lTickets := nil;
  lOnEvent := nil;
  lOnProc := nil;
  fLock.Acquire;
  try
    if fPendingDestroy or fPaused or (fDetachedPendingCount = 0) or
      (aClock.MonoUs < fDetachedWakeUs) then Exit;
    lOnEvent := FOnScheduleEvent;
    lOnProc := FOnScheduleProc;
    lInvokeMode := fInvokeMode;
    lOverlap := fOverlapMode;
    // Allocate ticket list before mutating any pending flags so an OOM leaves state intact.
    SetLength(lTickets, fDetachedPendingCount);
    lCount := 0;
    for i := 0 to fSettleEntries.Count - 1 do
    begin
      lEntry := fSettleEntries[i];
      if not lEntry.DetachedReplay or not lEntry.DetachedPending or lEntry.Settled then Continue;
      lEntry.DetachedPending := False;
      UpdateSettleEntryLocked(i, lEntry);
      Dec(fDetachedPendingCount);
      lTickets[lCount] := Default(TCronDispatchTicket);
      lTickets[lCount].DetachedInterval := True;
      lTickets[lCount].PauseGeneration := fPauseGeneration;
      lTickets[lCount].ScheduledUtcUs := lEntry.DueUtcUs;
      lTickets[lCount].SettleSeq := fSettleHeadSeq + UInt64(i);
      Inc(lCount);
    end;
    fDetachedWakeUs := 0;
    try
      PublishIntervalWakeLocked;
    except
      // Never abandon claimed detached tickets if wake queue growth fails; repair on next tick.
      if aDispatchError = nil then
        aDispatchError := TObject(AcquireExceptionObject);
      if fSharedState <> nil then
        fSharedState.MarkIntervalWakesDirty;
    end;
  finally
    fLock.Release;
  end;
  if lCount = 0 then Exit;
  if lInvokeMode = TmaxCronInvokeMode.imDefault then
    if (fSharedState = nil) or not fSharedState.TryGetDefaultInvokeMode(lInvokeMode) then
      lInvokeMode := TmaxCronInvokeMode.imMainThread;
  // Preserve one-at-a-time execution for serialized jobs while never skipping or
  // coalescing already-owed detached occurrences.
  if lOverlap in [TmaxCronOverlapMode.omSerialize, TmaxCronOverlapMode.omSerializeCoalesce] then
    lDispatchOverlap := TmaxCronOverlapMode.omSerialize
  else
    lDispatchOverlap := TmaxCronOverlapMode.omAllowOverlap;
  for i := 0 to lCount - 1 do
  begin
    try
      case DispatchScheduledCallbacks(lInvokeMode, lOnEvent, lOnProc, lDispatchOverlap, lTickets[i]) of
        TCronAdmission.cadNotAdmitted:
          if not RequeuePausedDetachedTicket(lTickets[i], aClock.MonoUs) then
            FinishDispatch(lTickets[i], False);
        TCronAdmission.cadClosed: FinishDispatch(lTickets[i], True);
      end;
    except
      if aDispatchError = nil then
        aDispatchError := TObject(AcquireExceptionObject);
      // Ticket i itself was atomically re-queued inside FinishDispatch if it rolled back
      // before start; re-queue the unattempted suffix without settling it.
      fLock.Acquire;
      try
        for j := i + 1 to lCount - 1 do
          RequeueDetachedTicketLocked(lTickets[j].SettleSeq, aClock.MonoUs);
      finally
        fLock.Release;
      end;
      Break;
    end;
  end;
end;

procedure TmaxCronEvent.ProcessIntervalDue(const aClock: TmaxCron.TIntervalPassClock; var aDispatchError: TObject);
var
  lOnEvent: TmaxCronNotifyEvent;
  lOnProc: TmaxCronNotifyProc;
  lInvokeMode, lSnapInvokeMode: TmaxCronInvokeMode;
  lOverlap: TmaxCronOverlapMode;
  lMode: TmaxCronIntervalMode;
  lMisfire, lSnapMisfire: TmaxCronMisfirePolicy;
  lCatchUpLimit, lFires, lSnapIntervalMs, i, j: Cardinal;
  lWindow: TCronIntervalWindow;
  lPick: TCronIntervalPick;
  lSpan: TCronIntervalSpan;
  lPeriod: TCronZonePeriod;
  lTickets: TArray<TCronDispatchTicket>;
  lTicketIndex: NativeInt;
  lOldCount: Integer;
  lOldNextSeq, lBatchInlineId, lSnapScheduleGen, lSnapRunGen: UInt64;
  lDueUs, lDueUtcUs, lIntervalUs, lAnchorMs, lLastDueIndex, lReserve: Int64;
  lDeferredZones: TCronDeferredZones;
  lSnapDueUs, lSnapDueUtcUs, lCurHostZoneRev, lSnapHostZoneRev: Int64;
  lSnapValidFrom, lSnapValidTo: TDateTime;
  k: Int64;
  lSlotDeltaUs, lLastUtcUs, lWakeUs: Int64;
  lHasDetached, lHasPick, lSnapFixedDelay: Boolean;

begin
  fLock.Acquire;
  try
    lHasDetached := HasDetachedPendingLocked and (aClock.MonoUs >= fDetachedWakeUs);
    if fPendingDestroy or fPaused or
      (not lHasDetached and ((fScheduleKind <> TCronScheduleKind.Interval) or not FEnabled)) then Exit;
  finally
    fLock.Release;
  end;
  if lHasDetached then
    ProcessDetachedIntervalDue(aClock, aDispatchError);
  lOnEvent := nil;
  lOnProc := nil;
  lTickets := nil;
  lWindow := Default(TCronIntervalWindow);
  lPick := Default(TCronIntervalPick);
  lPeriod := Default(TCronZonePeriod);
  lInvokeMode := TmaxCronInvokeMode.imMainThread;
  lSnapInvokeMode := TmaxCronInvokeMode.imDefault;
  lSnapMisfire := mpDefault;
  lSnapIntervalMs := 0;
  lSnapFixedDelay := False;
  lSnapValidFrom := 0;
  lSnapValidTo := 0;
  lSnapDueUs := 0;
  lSnapDueUtcUs := 0;
  lSnapHostZoneRev := 0;
  lSnapScheduleGen := 0;
  lSnapRunGen := 0;
  lDueUs := 0;
  lDueUtcUs := 0;
  lIntervalUs := 0;
  lAnchorMs := 0;
  lLastDueIndex := 0;
  lLastUtcUs := 0;
  lHasPick := False;
  lDeferredZones := Default(TCronDeferredZones);

  repeat
    fLock.Acquire;
    try
      if (fScheduleKind <> TCronScheduleKind.Interval) or not FEnabled or fPendingDestroy or fPaused or
        fIntervalAwaitingCompletion or not fIntervalHasDeadline or (aClock.MonoUs < fIntervalWakeUs) then Exit;
      if (fIntervalExecutionLimit <> 0) and (EffectiveDueCountLocked >= fIntervalExecutionLimit) and
        not CanReplaceManualFollowerLocked then
      begin
        if fNumOfExecutions >= fIntervalExecutionLimit then
        begin
          DisableAutomaticallyLocked(@lDeferredZones);
          fIntervalDueUs := 0;
          SetIntervalWakeLocked(0, False);
        end else begin
          fIntervalWakeParked := True;
          PublishIntervalWakeLocked;
        end;
        Exit;
      end;
      if fSharedState <> nil then
        lCurHostZoneRev := fSharedState.GetCronHostZoneRevision
      else
        lCurHostZoneRev := 0;
      if not lHasPick or
        (fScheduleGeneration <> lSnapScheduleGen) or
        (fIntervalRunGeneration <> lSnapRunGen) or
        (fIntervalMs <> lSnapIntervalMs) or
        (fIntervalFixedDelay <> lSnapFixedDelay) or
        (FValidFrom <> lSnapValidFrom) or
        (FValidTo <> lSnapValidTo) or
        (fIntervalDueUs <> lSnapDueUs) or
        (fIntervalDueUtcUs <> lSnapDueUtcUs) or
        (lCurHostZoneRev <> lSnapHostZoneRev) or
        (fMisfirePolicy <> lSnapMisfire) or
        (fInvokeMode <> lSnapInvokeMode) then
      begin
        lSnapScheduleGen := fScheduleGeneration;
        lSnapRunGen := fIntervalRunGeneration;
        lSnapIntervalMs := fIntervalMs;
        lSnapFixedDelay := fIntervalFixedDelay;
        lSnapValidFrom := FValidFrom;
        lSnapValidTo := FValidTo;
        lSnapDueUs := fIntervalDueUs;
        lSnapDueUtcUs := fIntervalDueUtcUs;
        lSnapHostZoneRev := lCurHostZoneRev;
        lSnapMisfire := fMisfirePolicy;
        lSnapInvokeMode := fInvokeMode;
      end else begin
        // Snapshot callbacks once on the commit pass while lOnProc is nil so no
        // user closure is ever released under fLock.
        lOnEvent := FOnScheduleEvent;
        lOnProc := FOnScheduleProc;
        lOverlap := fOverlapMode;
        if (lPick.After = TCronIntervalAfter.ciaAwait) and not Assigned(lOnEvent) and not Assigned(lOnProc) then
        begin
          lPick.After := TCronIntervalAfter.ciaRestart;
          lPick.Delivered := 0;
        end;
        lFires := Cardinal(lPick.Delivered);
        // Reserve ticket/ledger storage for every append below (skip marker,
        // tickets or settled marker, restart marker) before mutating any
        // interval state, so an allocation failure leaves no partial commit.
        lReserve := 0;
        if lPick.SkipThroughIndex >= 0 then
          Inc(lReserve);
        if lFires > 0 then
        begin
          if Assigned(lOnEvent) or Assigned(lOnProc) then
          begin
            SetLength(lTickets, lFires);
            Inc(lReserve, Int64(lFires));
          end else
            Inc(lReserve);
        end;
        if lPick.After = TCronIntervalAfter.ciaRestart then
          Inc(lReserve);
        if (lReserve > 0) and ((fSettleEntries.Count > 0) or (Length(lTickets) > 0)) then
          fSettleEntries.Reserve(Int64(fSettleEntries.Count) + lReserve);
        if lPick.After in [TCronIntervalAfter.ciaRestart, TCronIntervalAfter.ciaAwait] then
          Inc(fIntervalRunGeneration);

        if lPick.SkipThroughIndex >= 0 then
          MarkSettledThroughLocked(lDueUtcUs + lPick.SkipThroughIndex * lIntervalUs);
        if lFires > 0 then
        begin
          if not Assigned(lOnEvent) and not Assigned(lOnProc) then
          begin
            // Live dispatch rejects every slot when no callback is attached; settle
            // the interval advance directly so a concurrent save cannot journal them.
            MarkSettledThroughLocked(lLastUtcUs);
            fLastExecutionTime := CronInstantUsToDateTime(lLastUtcUs + lPeriod.OffsetMs * cCronUsPerMs);
            lFires := 0;
          end else begin
            if (lInvokeMode = TmaxCronInvokeMode.imMainThread) and
              (TThread.CurrentThread.ThreadID = MainThreadID) then
            begin
              Inc(fNextIntervalBatchId);
              lBatchInlineId := fNextIntervalBatchId;
            end else
              lBatchInlineId := 0;
            lOldCount := fSettleEntries.Count;
            lOldNextSeq := fSettleNextSeq;
            lTicketIndex := 0;
            try
              for lSpan in lPick.Spans do
                for k := lSpan.FirstIndex to lSpan.FirstIndex + lSpan.Count - 1 do
                begin
                  lSlotDeltaUs := k * lIntervalUs;
                  lLastUtcUs := lDueUtcUs + lSlotDeltaUs;
                  lTickets[lTicketIndex].RunGeneration := fIntervalRunGeneration;
                  lTickets[lTicketIndex].PauseGeneration := fPauseGeneration;
                  lTickets[lTicketIndex].InlineBatchId := lBatchInlineId;
                  lTickets[lTicketIndex].ScheduledUtcUs := lLastUtcUs;
                  lTickets[lTicketIndex].SettleSeq := OpenSettleTicketLocked(
                    lLastUtcUs, fIntervalFixedDelay, lDueUs + lSlotDeltaUs, lLastUtcUs,
                    fIntervalRunGeneration, lAnchorMs, lPick.After = TCronIntervalAfter.ciaExpire,
                    False, lOverlap, lBatchInlineId);
                  Inc(lTicketIndex);
                end;
            except
              while fSettleEntries.Count > lOldCount do
                fSettleEntries.RemoveLast;
              fSettleNextSeq := lOldNextSeq;
              raise;
            end;
            fLastExecutionTime := CronInstantUsToDateTime(lLastUtcUs + lPeriod.OffsetMs * cCronUsPerMs);
          end;
        end;

        try
          case lPick.After of
            TCronIntervalAfter.ciaKeep:
              begin
                Inc(fIntervalDueUtcUs, lPick.NextIndex * lIntervalUs);
                fIntervalDueUs := lDueUs + lPick.NextIndex * lIntervalUs;
                lWakeUs := fIntervalDueUs;
                if lPick.NextIndex <= lLastDueIndex then
                  lWakeUs := aClock.MonoUs + lIntervalUs;
                SetIntervalWakeLocked(lWakeUs);
              end;
            TCronIntervalAfter.ciaExpire:
              begin
                DisableAutomaticallyLocked(@lDeferredZones);
                fIntervalDueUs := 0;
                SetIntervalWakeLocked(0, False);
              end;
            TCronIntervalAfter.ciaRestart:
              begin
                MarkSettledThroughLocked(aClock.UtcUs);
                SetIntervalDeadlineLocked(aClock.UtcUs + lIntervalUs, aClock.MonoUs, aClock.UtcUs);
                SetIntervalWakeLocked(fIntervalDueUs);
              end;
            TCronIntervalAfter.ciaAwait:
              begin
                fIntervalAwaitingCompletion := True;
                fIntervalDueUs := 0;
                SetIntervalWakeLocked(0, False);
              end;
          end;
        except
          // Never abandon opened tickets if wake queue growth fails; repair on next tick.
          if aDispatchError = nil then
            aDispatchError := TObject(AcquireExceptionObject);
          if fSharedState <> nil then
            fSharedState.MarkIntervalWakesDirty;
        end;
        Break;
      end;
    finally
      fLock.Release;
    end;

    lInvokeMode := lSnapInvokeMode;
    if lInvokeMode = TmaxCronInvokeMode.imDefault then
      if (fSharedState = nil) or not fSharedState.TryGetDefaultInvokeMode(lInvokeMode) then
        lInvokeMode := TmaxCronInvokeMode.imMainThread;
    lMisfire := lSnapMisfire;
    ResolveScheduleMisfire(TCronScheduleKind.Interval, lMisfire, lCatchUpLimit);
    lDueUs := lSnapDueUs;
    lIntervalUs := Int64(lSnapIntervalMs) * cCronUsPerMs;
    lDueUtcUs := IntervalDueAtSample(lSnapDueUtcUs, lDueUs, aClock.UtcUs, aClock.MonoUs);
    lAnchorMs := CronFloorDiv(lDueUtcUs, cCronUsPerMs);
    lLastDueIndex := (aClock.MonoUs - lDueUs) div lIntervalUs;
    lWindow := CronIntervalWindow(CronSystemZoneRules, lSnapValidFrom, lSnapValidTo);
    try
      if lSnapFixedDelay then
        lMode := TmaxCronIntervalMode.ivFixedDelay
      else
        lMode := TmaxCronIntervalMode.ivFixedRate;
      lPick := CronIntervalSelect(lWindow, lAnchorMs, lSnapIntervalMs, lLastDueIndex, lMode, lMisfire, lCatchUpLimit);
      lPeriod := Default(TCronZonePeriod);
      lLastUtcUs := lDueUtcUs;
      if lPick.Delivered > 0 then
      begin
        lSpan := lPick.Spans[High(lPick.Spans)];
        lLastUtcUs := lDueUtcUs + (lSpan.FirstIndex + lSpan.Count - 1) * lIntervalUs;
        lPeriod := lWindow.Zone.GetPeriod(CronFloorDiv(lLastUtcUs, cCronUsPerMs));
      end;
    finally
      Finalize(lWindow.Zone);
    end;
    lHasPick := True;
  until False;
  if lDeferredZones.Count > 0 then
  try
    lDeferredZones.ReleaseAll;
  except
    for i := 1 to lFires do
      FinishDispatch(lTickets[i - 1], False);
    raise;
  end;
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronAdmissionHook) then
    gMaxCronAdmissionHook(Self, cCronAfterIntervalSelectForTests);
  {$ENDIF}
  for i := 1 to lFires do
  begin
    try
      case DispatchScheduledCallbacks(lInvokeMode, lOnEvent, lOnProc, lOverlap, lTickets[i - 1]) of
        TCronAdmission.cadNotAdmitted: FinishDispatch(lTickets[i - 1], False);
        TCronAdmission.cadClosed: FinishDispatch(lTickets[i - 1], True);
      end;
    except
      // Preserve the existing rollback for the rest of this job's batch.
      // The pass will still dispatch the other jobs before reporting the error.
      for j := i + 1 to lFires do FinishDispatch(lTickets[j - 1], False);
      if aDispatchError = nil then
        aDispatchError := TObject(AcquireExceptionObject);
      Exit;
    end;
  end;
end;

function TmaxCronEvent.CaptureClockStateLocked: TCronClockState;
begin
  Result.ScheduleGeneration := fScheduleGeneration;
  Result.EligibilityRevision := fCronEligibilityRevision;
  Result.RecoveryGeneration := fRecoveryConfigurationGeneration;
  Result.IntervalGeneration := fIntervalRunGeneration;
  Result.NumOfDue := fNumOfDue;
  Result.NumOfExecutions := fNumOfExecutions;
  Result.EventId := fId;
  Result.LastCronDueMs := fLastDueUtcMs;
  Result.NextCronDueMs := fNextDueUtcMs;
  Result.DueBaseUtcMs := fDueBaseUtcMs;
  Result.ResolveFromUtcMs := fResolveFromUtcMs;
  Result.IntervalDueUs := fIntervalDueUs;
  Result.IntervalDueUtcUs := fIntervalDueUtcUs;
  if fSharedState <> nil then
    Result.HostZoneRevision := fSharedState.GetCronHostZoneRevision
  else
    Result.HostZoneRevision := 0;
  Result.Enabled := FEnabled;
  Result.PendingDestroy := fPendingDestroy;
  Result.Paused := fPaused;
  Result.ContinuationKind := fContinuationKind;
  Result.IntervalHasDeadline := fIntervalHasDeadline;
  Result.AwaitingCompletion := fIntervalAwaitingCompletion;
end;

function TmaxCronEvent.SameClockStateLocked(const aState: TCronClockState): Boolean;
begin
  Result := (aState.ScheduleGeneration = fScheduleGeneration) and
    (aState.EligibilityRevision = fCronEligibilityRevision) and
    (aState.RecoveryGeneration = fRecoveryConfigurationGeneration) and
    (aState.IntervalGeneration = fIntervalRunGeneration) and
    (aState.NumOfDue = fNumOfDue) and (aState.NumOfExecutions = fNumOfExecutions) and
    (aState.EventId = fId) and
    (aState.LastCronDueMs = fLastDueUtcMs) and (aState.NextCronDueMs = fNextDueUtcMs) and
    (aState.DueBaseUtcMs = fDueBaseUtcMs) and (aState.ResolveFromUtcMs = fResolveFromUtcMs) and
    (aState.IntervalDueUs = fIntervalDueUs) and (aState.IntervalDueUtcUs = fIntervalDueUtcUs) and
    ((fSharedState = nil) or (aState.HostZoneRevision = fSharedState.GetCronHostZoneRevision)) and
    (aState.Enabled = FEnabled) and (aState.PendingDestroy = fPendingDestroy) and
    (aState.Paused = fPaused) and (aState.ContinuationKind = fContinuationKind) and
    (aState.IntervalHasDeadline = fIntervalHasDeadline) and
    (aState.AwaitingCompletion = fIntervalAwaitingCompletion);
end;

function TmaxCronEvent.ScheduleClockReadyLocked(const aKind: TCronScheduleClockKind;
  var aSample: TCronScheduleClock; const aItemsLock: TCriticalSection): Boolean;
begin
  if aKind = sckNone then Exit(True);
  if (aSample.Kind = aKind) and SameClockStateLocked(aSample.State) then Exit(True);
  aSample.Kind := aKind;
  aSample.State := CaptureClockStateLocked;

  // Sample before publishing edits. Callers recheck their guards after every
  // sample and take at most one new sample per invalidation. In a quiescent
  // schedule one sample suffices. Continuous edits can keep invalidating it.
  fLock.Release;
  if aItemsLock <> nil then aItemsLock.Release;
  try
    // Preserve the projection order: arm/restore read monotonic before UTC,
    // while fixed-delay completion reads UTC before monotonic.
    if aKind in [sckWall, sckWallMono] then aSample.Clock.WallUs := SchedulerWallNowUs;
    if aKind in [sckMono, sckMonoUtc, sckMonoUtcWall, sckWallMono] then
      aSample.Clock.MonoUs := SchedulerMonoNowUs;
    if aKind in [sckUtc, sckMonoUtc, sckMonoUtcWall, sckUtcMono] then aSample.Clock.UtcUs := UtcNowUs;
    if aKind = sckUtcMono then aSample.Clock.MonoUs := SchedulerMonoNowUs;
    if aKind = sckMonoUtcWall then aSample.Clock.WallUs := SchedulerWallNowUs;
  finally
    if aItemsLock <> nil then aItemsLock.Acquire;
    fLock.Acquire;
  end;
  Result := False;
end;

function TmaxCronEvent.CronBootstrapClockLocked(const aReset: Boolean): TCronScheduleClockKind;
begin
  if aReset and (fLastDueUtcMs = Low(Int64)) then Result := sckUtc
  else Result := sckNone;
end;

function TmaxCronEvent.IntervalResetClockLocked(const aEnable: Boolean): TCronScheduleClockKind;
begin
  if not aEnable then Result := sckNone
  else if fPendingDestroy then Result := sckMonoUtc
  else Result := sckMonoUtcWall;
end;

function TmaxCronEvent.ResetClockKindLocked: TCronScheduleClockKind;
begin
  if fScheduleKind = TCronScheduleKind.Cron then Result := CronBootstrapClockLocked
  else Result := IntervalResetClockLocked(FEnabled);
end;

function TmaxCronEvent.RestartClockKindLocked: TCronScheduleClockKind;
begin
  if fScheduleKind = TCronScheduleKind.Cron then Result := sckUtc
  else Result := IntervalResetClockLocked(True);
end;

procedure TmaxCronEvent.ApplyCronSearchResultLocked(const aFindResult: TFindNextScheduleResult;
  const aRearmSearch: Boolean; const aDeferred: PCronDeferredZones; const aSettleThroughUs: Int64);
var
  lLimit: LongWord;
begin
  case aFindResult of
    fnsFound:
      begin
        fContinuationKind := TCronContinuationKind.cckNone;
        if not aRearmSearch then Exit;
        lLimit := GetExecutionLimitLocked;
        if fPendingDestroy or fPaused or ((lLimit <> 0) and (fNumOfDue >= lLimit)) or
          ((fScope = esShared) and ((FName = '') or (fSharedState = nil) or not fSharedState.HasRunCoordinator)) then
        begin
          fNextDueUtcMs := Low(Int64);
          fResolveFromUtcMs := Low(Int64);
          fNextSchedule := 0;
          aDeferred^.ParkLocked(fDueHostZone);
          Exit;
        end;
        if aSettleThroughUs <> Low(Int64) then MarkSettledThroughLocked(aSettleThroughUs);
        FEnabled := True;
        fAutomaticallyDisabled := False;
        fExpiredInSharedScope := False;
      end;
    fnsNotFound:
      begin
        // Exhausting an existing continuation clears the marker.
        fContinuationKind := TCronContinuationKind.cckNone;
        fResolveFromUtcMs := Low(Int64);
        if aRearmSearch then
          aDeferred^.ParkLocked(fDueHostZone)
        else
          DisableAutomaticallyLocked(aDeferred);
      end;
    fnsSearchLimitReached:
      begin
        if aRearmSearch then
        begin
          if fPendingDestroy or fPaused then
          begin
            fContinuationKind := TCronContinuationKind.cckNone;
            fNextDueUtcMs := Low(Int64);
            fResolveFromUtcMs := Low(Int64);
            fNextSchedule := 0;
            aDeferred^.ParkLocked(fDueHostZone);
            Exit;
          end;
          fContinuationKind := TCronContinuationKind.cckRearm;
          fNextSchedule := 0;
        end else if FEnabled then
          fContinuationKind := TCronContinuationKind.cckActive
        else begin
          // Configuration and restore may search while the event is disabled.
          fContinuationKind := TCronContinuationKind.cckNone;
          fNextDueUtcMs := Low(Int64);
          fResolveFromUtcMs := Low(Int64);
          fNextSchedule := 0;
          aDeferred^.ParkLocked(fDueHostZone);
        end;
      end;
  end;
end;

function TmaxCronEvent.ResolvePendingCronContinuation(const aNowUs, aNowBaseUtcMs: Int64;
  const aHostZone: ICronZoneRules; const aExpectedHostZoneRev: Int64): Boolean;
var
  lRearm: Boolean;
  lSearchBaseUtcMs: Int64;
  lStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
begin
  lStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.HostZone := aHostZone;
  lDeferredZones := Default(TCronDeferredZones);
  fLock.Acquire;
  try
    repeat
      if (aExpectedHostZoneRev <> 0) and (fSharedState <> nil) and
        (fSharedState.GetCronHostZoneRevision <> aExpectedHostZoneRev) then
        Exit(True);
      if (fScheduleKind <> TCronScheduleKind.Cron) or not HasCronScheduleWorkLocked or fPaused or
        (fContinuationKind = TCronContinuationKind.cckNone) then
        Exit(False);
      if aNowUs < fNextDueUtcMs * cCronUsPerMs then
        Exit(True);
      lRearm := fContinuationKind = TCronContinuationKind.cckRearm;
      lSearchBaseUtcMs := Max(aNowBaseUtcMs, fResolveFromUtcMs);
      if not StageCronSearchLocked(lSearchBaseUtcMs, aNowBaseUtcMs, fContinuationKind,
        False, lStaged, lOverrides) then Continue;
      Break;
    until False;
    if not lRearm then MarkSettledThroughLocked(aNowBaseUtcMs * cCronUsPerMs);
    ApplyCronSearchOutcomeLocked(lStaged.Outcome, lDeferredZones);
    ApplyCronSearchResultLocked(lStaged.Outcome.FindResult, lRearm,
      @lDeferredZones, aNowBaseUtcMs * cCronUsPerMs);
    MarkSchedulerHeapDirty;
    Result := True;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lStaged.Outcome.EventZone);
    Finalize(lStaged.Outcome.DueHostZone);
  end;
end;

function TmaxCronEvent.CanResetCronExclusionsLocked: Boolean;
var
  lLimit: LongWord;
begin
  if fScheduleKind <> TCronScheduleKind.Cron then Exit(False);
  if FEnabled then Exit(True);
  if not fAutomaticallyDisabled or fPendingDestroy or fPaused then Exit(False);
  if (fNextDueUtcMs <> Low(Int64)) and (fContinuationKind <> TCronContinuationKind.cckRearm) then Exit(False);
  lLimit := GetExecutionLimitLocked;
  if (lLimit <> 0) and (fNumOfDue >= lLimit) then Exit(False);
  Result := (fScope <> esShared) or
    ((FName <> '') and (fSharedState <> nil) and fSharedState.HasRunCoordinator);
end;

procedure TmaxCronEvent.ApplyRestoredCronDueLocked(var aDue: TCronRestoredDue;
  var aDeferred: TCronDeferredZones);
begin
  fLastDueUtcMs := aDue.LastDueUtcMs;
  fNextDueUtcMs := aDue.NextDueUtcMs;
  fDueBaseUtcMs := aDue.BaseUtcMs;
  fResolveFromUtcMs := aDue.ResolveFromUtcMs;
  fLastExecutionTime := aDue.LastExecution;
  fNextSchedule := aDue.NextSchedule;
  fContinuationKind := TCronContinuationKind.cckNone;
  if FEnabled and aDue.NeedsResolve and (aDue.NextDueUtcMs <> Low(Int64)) then
    fContinuationKind := TCronContinuationKind.cckActive;
  aDeferred.MoveIntoLocked(fDueHostZone, aDue.HostZone);
  if (fTimeZoneKind = TCronTimeZoneKind.ctzLocal) and (Pointer(aDue.SearchZone) <> nil) then
    aDeferred.MoveIntoLocked(fEventZone, aDue.SearchZone);
end;

function TmaxCronEvent.IsDueHostZoneStaleLocked(const aHostZone: ICronZoneRules): Boolean;
begin
  // Validity is expressed in host wall time for named zones as well.
  Result := ((fTimeZoneKind = TCronTimeZoneKind.ctzLocal) or
    (fContinuationKind <> TCronContinuationKind.cckNone)) and
    (fDueHostZone <> aHostZone);
end;

procedure TmaxCronEvent.RefreshHostZone(const aHostZone: ICronZoneRules;
  const aExpectedHostZoneRev: Int64);
var
  lRearm: Boolean;
  lBaseUtcMs: Int64;
  lStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
begin
  lStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.HostZone := aHostZone;
  lDeferredZones := Default(TCronDeferredZones);
  fLock.Acquire;
  try
    repeat
      if (aExpectedHostZoneRev <> 0) and (fSharedState <> nil) and
        (fSharedState.GetCronHostZoneRevision <> aExpectedHostZoneRev) then
        Exit;
      if (fScheduleKind <> TCronScheduleKind.Cron) or not HasCronScheduleWorkLocked or fPaused or
        not IsDueHostZoneStaleLocked(aHostZone) or
        (fNextDueUtcMs = Low(Int64)) then Exit;
      lRearm := fContinuationKind = TCronContinuationKind.cckRearm;
      lBaseUtcMs := fDueBaseUtcMs;
      if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), fContinuationKind,
        False, lStaged, lOverrides) then Continue;
      Break;
    until False;
    Inc(fScheduleGeneration);
    ApplyCronSearchOutcomeLocked(lStaged.Outcome, lDeferredZones);
    ApplyCronSearchResultLocked(lStaged.Outcome.FindResult, lRearm,
      @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
    MarkSchedulerHeapDirty;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lStaged.Outcome.EventZone);
    Finalize(lStaged.Outcome.DueHostZone);
  end;
end;

function TmaxCron.RefreshCronHostZone(const aHostZone: ICronZoneRules;
  const aExpectedPreReadRev: Int64; out aHostZoneRev: Int64): Boolean;
var
  lItems: TArray<IMaxCronEvent>;
  lEvent: TmaxCronEvent;
  lNewZone, lTargetZone, lNilZone: ICronZoneRules;
  lSharedState: ICronSharedState;
  lCurrentRev, lObservedRev: Int64;
  lDeferredZones: TCronDeferredZones;
  lOwnsRefresh, lCommitted, lWaitForOwner: Boolean;
  lCurrentThreadId: TThreadID;
  {$IFDEF MAXCRON_TESTS}
  lWaitRes: TWaitResult;
  {$ENDIF}
  i: Integer;
begin
  Result := False;
  aHostZoneRev := 0;
  lItems := nil;
  lSharedState := nil;
  Supports(fSharedState, ICronSharedState, lSharedState);
  lObservedRev := 0;
  lWaitForOwner := False;
  lOwnsRefresh := False;
  lCommitted := False;
  lCurrentThreadId := TThread.CurrentThread.ThreadID;
  // Start the ownership cleanup guard before publishing the claim so any exception
  // during deferred release of a displaced target still clears ownership and wakes waiters.
  try
    lTargetZone := aHostZone;
    lDeferredZones := Default(TCronDeferredZones);
    fItemsLock.Acquire;
    try
      if lSharedState <> nil then
        lCurrentRev := lSharedState.GetCronHostZoneRevision
      else
        lCurrentRev := 0;
      // Give each host-zone snapshot a single active refresh owner so concurrent ticks
      // observing the same rules wait for the owner instead of invalidating each other.
      if (fCronHostZoneRefreshTarget = aHostZone) and (fCronHostZoneRefreshOwnerRev = lCurrentRev) and
        (fCronHostZoneRefreshOwnerRev <> 0) and (fCronHostZoneRefreshOwnerThread <> lCurrentThreadId) then
      begin
        lWaitForOwner := True;
      end else begin
        // Reject any zone snapshot resolved before a concurrent host-zone revision bump so an
        // older CronSystemZoneRules reading can never receive a newer revision and overwrite fresh state.
        if (lSharedState <> nil) and (lCurrentRev <> aExpectedPreReadRev) then
          Exit(False);
        if (fCronHostZone = aHostZone) and not fCronHostZoneRefreshPending then
        begin
          aHostZoneRev := lCurrentRev;
          Exit(True);
        end;
        // Allocate the event snapshot before mutating ownership state so an OOM cannot
        // leave an orphaned refresh owner or pending revision.
        SetLength(lItems, fItems.Count);
        for i := 0 to fItems.Count - 1 do
          lItems[i] := fItems[i];
        // Claim single ownership for this zone snapshot and bump the host-zone revision before
        // releasing fItemsLock so concurrent staged searches (e.g. Run on a disabled LOCAL event)
        // invalidate and re-stage with the new zone, while genuinely newer snapshots can supersede.
        fCronHostZoneRefreshPending := True;
        if lSharedState <> nil then
          lObservedRev := lSharedState.IncrementCronHostZoneRevision
        else
          lObservedRev := 1;
        lDeferredZones.MoveIntoLocked(fCronHostZoneRefreshTarget, lTargetZone);
        fCronHostZoneRefreshOwnerRev := lObservedRev;
        fCronHostZoneRefreshOwnerThread := lCurrentThreadId;
        lOwnsRefresh := True;
        if fCronHostZoneRefreshDone <> nil then
          fCronHostZoneRefreshDone.ResetEvent;
      end;
    finally
      fItemsLock.Release;
    end;
    // Release displaced target outside the inner finally so a throwing _Release always
    // unwinds through the outer ownership cleanup guard (including under LLVM Linux64).
    lDeferredZones.ReleaseAll;
    Finalize(lTargetZone);

    if lWaitForOwner then
    begin
      {$IFDEF MAXCRON_TESTS}
      if Assigned(gMaxCronRefreshWaitHook) then
        gMaxCronRefreshWaitHook(Self, cCronRefreshWaitEnterForTests);
      {$ENDIF}
      if (fCronHostZoneRefreshDone <> nil) and not IsShutdownRequested then
      begin
        {$IFDEF MAXCRON_TESTS}
        lWaitRes := fCronHostZoneRefreshDone.WaitFor(gMaxCronRefreshWaitTimeoutMs);
        if Assigned(gMaxCronRefreshWaitHook) then
        begin
          if lWaitRes = TWaitResult.wrSignaled then
            gMaxCronRefreshWaitHook(Self, cCronRefreshWaitSignaledForTests)
          else
            gMaxCronRefreshWaitHook(Self, cCronRefreshWaitTimedOutForTests);
        end;
        {$ELSE}
        fCronHostZoneRefreshDone.WaitFor(50);
        {$ENDIF}
      end;
      Exit(False);
    end;

    for i := 0 to High(lItems) do
    begin
      if (lSharedState <> nil) and (lSharedState.GetCronHostZoneRevision <> lObservedRev) then
        Exit(False);
      if TryGetCronEvent(lItems[i], lEvent) then
        lEvent.RefreshHostZone(aHostZone, lObservedRev);
    end;
    lNewZone := aHostZone;
    lNilZone := nil;
    lDeferredZones := Default(TCronDeferredZones);
    fItemsLock.Acquire;
    try
      if (lSharedState = nil) or (lSharedState.GetCronHostZoneRevision = lObservedRev) then
      begin
        lDeferredZones.MoveIntoLocked(fCronHostZone, lNewZone);
        fCronHostZoneRefreshPending := False;
        if fCronHostZoneRefreshOwnerRev = lObservedRev then
        begin
          lDeferredZones.MoveIntoLocked(fCronHostZoneRefreshTarget, lNilZone);
          fCronHostZoneRefreshOwnerRev := 0;
          fCronHostZoneRefreshOwnerThread := Default(TThreadID);
          if fCronHostZoneRefreshDone <> nil then
            fCronHostZoneRefreshDone.SetEvent;
        end;
        aHostZoneRev := lObservedRev;
        Result := True;
      end;
      TInterlocked.Exchange(fHeapDirty, 1);
      lCommitted := True;
    finally
      fItemsLock.Release;
    end;
    lDeferredZones.ReleaseAll;
    Finalize(lNewZone);
  finally
    if lOwnsRefresh and not lCommitted then
    begin
      lNilZone := nil;
      lDeferredZones := Default(TCronDeferredZones);
      fItemsLock.Acquire;
      try
        if fCronHostZoneRefreshOwnerRev = lObservedRev then
        begin
          lDeferredZones.MoveIntoLocked(fCronHostZoneRefreshTarget, lNilZone);
          fCronHostZoneRefreshOwnerRev := 0;
          fCronHostZoneRefreshOwnerThread := Default(TThreadID);
          if fCronHostZoneRefreshDone <> nil then
            fCronHostZoneRefreshDone.SetEvent;
        end;
        TInterlocked.Exchange(fHeapDirty, 1);
      finally
        fItemsLock.Release;
      end;
      lDeferredZones.ReleaseAll;
    end;
  end;
end;

function TmaxCronEvent.Pause: Boolean;
var
  lSample: TCronScheduleClock;
  lKind: TCronScheduleClockKind;
begin
  lSample := Default(TCronScheduleClock);
  fLock.Acquire;
  try
    repeat
      if fPendingDestroy or fPaused or (not FEnabled and not CanRecoverSharedLocked) then Exit(False);
      lKind := sckNone;
      if (fScheduleKind = TCronScheduleKind.Interval) and not fIntervalAwaitingCompletion then
        lKind := sckMono;
    until ScheduleClockReadyLocked(lKind, lSample);
    fPaused := True;
    Inc(fRecoveryConfigurationGeneration);
    Inc(fPauseGeneration);
    Inc(fScheduleGeneration);
    fCronSelectedSeq := 0;
    if fScheduleKind = TCronScheduleKind.Interval then
    begin
      if fIntervalAwaitingCompletion then
        fPausedRemainingUs := -1
      else
        fPausedRemainingUs := Max(Int64(0), fIntervalDueUs - lSample.Clock.MonoUs);
      fIntervalDueUs := 0;
      SetIntervalWakeLocked(0, False);
    end else if HasDetachedPendingLocked then
      PublishIntervalWakeLocked;
    MarkSchedulerHeapDirty;
  finally
    fLock.Release;
    AwaitRecoveryCommits;
  end;
  Result := True;
end;

function TmaxCronEvent.Resume: Boolean;
var
  lBaseUtcMs, lCandidateUs: Int64;
  lRearm, lPublishWake, lHasCronWork: Boolean;
  lDeferredZones: TCronDeferredZones;
  lSample: TCronScheduleClock;
  lClockKind: TCronScheduleClockKind;
  lIntervalAnchor: TCronStagedIntervalAnchor;
  lCronStaged: TCronStagedCronSearch;
begin
  lSample := Default(TCronScheduleClock);
  lIntervalAnchor := Default(TCronStagedIntervalAnchor);
  lCronStaged := Default(TCronStagedCronSearch);
  lDeferredZones := Default(TCronDeferredZones);
  lPublishWake := False;
  lRearm := False;
  lBaseUtcMs := 0;
  lCandidateUs := 0;
  fLock.Acquire;
  try
    repeat
      if not fPaused then Exit(False);
      lClockKind := sckNone;
      if HasCronScheduleWorkLocked then
      begin
        if fScheduleKind = TCronScheduleKind.Cron then lClockKind := sckUtc
        else if fPausedRemainingUs >= 0 then lClockKind := sckMonoUtc;
      end;
      if HasDetachedPendingLocked then
      begin
        if lClockKind = sckNone then lClockKind := sckMono
        else if lClockKind = sckUtc then lClockKind := sckMonoUtc;
      end;
      if not ScheduleClockReadyLocked(lClockKind, lSample) then Continue;
      if HasCronScheduleWorkLocked then
      begin
        if fScheduleKind = TCronScheduleKind.Cron then
        begin
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
          lRearm := fContinuationKind = TCronContinuationKind.cckRearm;
          if not StageCronSearchLocked(nil, lBaseUtcMs, Low(Int64), fContinuationKind,
            lRearm, lCronStaged) then Continue;
        end else if fPausedRemainingUs >= 0 then
        begin
          lCandidateUs := lSample.Clock.UtcUs + fPausedRemainingUs;
          if not StageIntervalAnchorLocked(lCandidateUs, FValidFrom, FValidTo, lIntervalAnchor) then Continue;
        end;
      end;
      Break;
    until False;

    // Stage ledger growth before clearing fPaused so an allocation failure
    // leaves the event paused and retryable.
    lHasCronWork := HasCronScheduleWorkLocked;
    if lHasCronWork and (fSettleEntries.Count > 0) then
      fSettleEntries.Reserve(Int64(fSettleEntries.Count) + 1);

    // Commit point: state updates below do not allocate or call zone providers.
    fPaused := False;
    Inc(fScheduleGeneration);
    if lHasCronWork then
    begin
      if fScheduleKind = TCronScheduleKind.Cron then
      begin
        ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
        if not lRearm then
        begin
          // A later configuration reset must also search after the skipped dues.
          fLastDueUtcMs := lBaseUtcMs;
          MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
        end;
        ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, lRearm,
          @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      end else if fPausedRemainingUs >= 0 then
      begin
        SetIntervalDeadlineLocked(lIntervalAnchor.AnchorUs, lSample.Clock.MonoUs, lSample.Clock.UtcUs);
        MarkSettledThroughLocked(lCandidateUs - Int64(fIntervalMs) * cCronUsPerMs);
        fIntervalWakeUs := fIntervalDueUs;
        fIntervalHasDeadline := True;
        fIntervalWakeParked := False;
        lPublishWake := True;
      end;
    end;
    fPausedRemainingUs := 0;
    if HasDetachedPendingLocked then
    begin
      fDetachedWakeUs := lSample.Clock.MonoUs;
      lPublishWake := True;
    end;
    if lPublishWake then
    try
      PublishIntervalWakeLocked;
    except
      // Resume state is already committed; defer wake queue repair.
      if fSharedState <> nil then
        fSharedState.MarkIntervalWakesDirty;
    end;
    MarkSchedulerHeapDirty;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
  Result := True;
end;

function TmaxCronEvent.RunNow: Boolean;
var
  lOnEvent: TmaxCronNotifyEvent;
  lOnProc: TmaxCronNotifyProc;
  lInvokeMode: TmaxCronInvokeMode;
  lOverlap: TmaxCronOverlapMode;
  lLimit: LongWord;
  lTicket: TCronDispatchTicket;
  lAdmission: TCronAdmission;
  lWallSample, lUtcSample: TCronScheduleClock;
begin
  lWallSample := Default(TCronScheduleClock);
  lUtcSample := Default(TCronScheduleClock);
  fLock.Acquire;
  try
    while True do
    begin
      if not fRegistered or fPendingDestroy or not FEnabled then Exit(False);
      if not ScheduleClockReadyLocked(sckWall, lWallSample) then
      begin
        lUtcSample.Kind := sckNone;
        Continue;
      end;
      if not IsWithinValidityWindow(CronInstantUsToDateTime(lWallSample.Clock.WallUs)) then Exit(False);
      lLimit := GetExecutionLimitLocked;
      if (lLimit <> 0) and (fNumOfDue >= lLimit) then Exit(False);
      if ScheduleClockReadyLocked(sckUtc, lUtcSample) then Break;
    end;
    lOnEvent := FOnScheduleEvent;
    lOnProc := FOnScheduleProc;
    lInvokeMode := fInvokeMode;
    lOverlap := fOverlapMode;
    Inc(fManualNextSeq);
    lTicket := Default(TCronDispatchTicket);
    lTicket.ManualSeq := fManualNextSeq;
    lTicket.Kind := TmaxCronRunKind.rkRunNow;
    lTicket.ScheduledUtcUs := lUtcSample.Clock.UtcUs;
  finally
    fLock.Release;
  end;

  if lInvokeMode = TmaxCronInvokeMode.imDefault then
    if (fSharedState = nil) or not fSharedState.TryGetDefaultInvokeMode(lInvokeMode) then
      lInvokeMode := TmaxCronInvokeMode.imMainThread;
  lAdmission := DispatchScheduledCallbacks(lInvokeMode, lOnEvent, lOnProc, lOverlap, lTicket);
  case lAdmission of
    TCronAdmission.cadNotAdmitted: FinishDispatch(lTicket, False);
    TCronAdmission.cadClosed: FinishDispatch(lTicket, True);
  end;
  Result := lAdmission = TCronAdmission.cadAdmitted;
end;

// Both firing and preview select the same occurrence and continuation base for a pass.
function SelectCronPassDue(const aDueUs, aPassUs: Int64; const aPolicy: TmaxCronMisfirePolicy;
  out aSearchBaseUtcMs: Int64): Boolean;
begin
  if aPolicy = mpCatchUpAll then
    aSearchBaseUtcMs := CronFloorDiv(aDueUs, cCronUsPerMs)
  else
    aSearchBaseUtcMs := CronInstantFloorSecond(aPassUs) * cCronMsPerSecond;
  Result := (aPolicy <> mpSkip) or (aPassUs - aDueUs < cCronUsPerSecond);
end;

function TCronPreviewQuery.Full: Boolean;
begin
  Result := (Count = Limit) or (Remaining = 0);
end;

function TCronPreviewQuery.Append(const aDueUs: Int64; const aZone: ICronZoneRules): Boolean;
begin
  if Full or (aDueUs >= EndUs) then Exit(False);
  Dec(Remaining);
  if aDueUs >= StartUs then
  begin
    if Count = Length(Runs) then
      SetLength(Runs, Min(Int64(Limit), Max(Int64(16), Int64(Count) * 2)));
    Runs[Count].UtcUs := aDueUs;
    Runs[Count].Utc := CronInstantUsToDateTime(aDueUs);
    Runs[Count].LocalTime := CronMsToDateTime(aZone.UtcToLocalMs(CronFloorDiv(aDueUs, cCronUsPerMs)));
    Inc(Count);
  end;
  Result := not Full;
end;

function AppendIntervalPreviewSpan(const aWindow: TCronIntervalWindow; const aAnchorUs, aIntervalUs,
  aFirst, aCount: Int64; var aQuery: TCronPreviewQuery): Boolean;
var
  lDueUs, lSkip, lTake: Int64;
begin
  lDueUs := aAnchorUs + aFirst * aIntervalUs;
  lTake := Min(aCount, aQuery.Remaining);
  if lDueUs < aQuery.StartUs then
  begin
    lSkip := Min(lTake, Max(Int64(0), CronCeilDiv(aQuery.StartUs - lDueUs, aIntervalUs)));
    Dec(aQuery.Remaining, lSkip);
    Dec(lTake, lSkip);
    Inc(lDueUs, lSkip * aIntervalUs);
  end;
  while lTake > 0 do
  begin
    if not aQuery.Append(lDueUs, aWindow.Zone) then Exit(False);
    Inc(lDueUs, aIntervalUs);
    Dec(lTake);
  end;
  Result := not aQuery.Full;
end;

function TmaxCronEvent.CaptureIntervalPreviewLocked(const aNowUs, aMonoUs: Int64;
  out aPreview: TCronIntervalPreview; out aValidFrom, aValidTo: TDateTime): Boolean;
begin
  aValidFrom := 0;
  aValidTo := 0;
  if not (fPaused or fIntervalAwaitingCompletion or fIntervalHasDeadline) then Exit(False);
  aValidFrom := FValidFrom;
  aValidTo := FValidTo;
  aPreview.IntervalMs := fIntervalMs;
  aPreview.AlignResumeAnchor := fPaused and (fPausedRemainingUs >= 0);
  if aPreview.AlignResumeAnchor then
  begin
    aPreview.AnchorUs := aNowUs + fPausedRemainingUs;
    aPreview.LatenessUs := 0;
  end else if fIntervalAwaitingCompletion or fPaused then
  begin
    aPreview.AnchorUs := CronIntervalDeadlineUtcUs(aNowUs + Int64(fIntervalMs) * cCronUsPerMs);
    aPreview.LatenessUs := aNowUs - aPreview.AnchorUs;
  end else begin
    aPreview.AnchorUs := IntervalDueAtSample(fIntervalDueUtcUs, fIntervalDueUs, aNowUs, aMonoUs);
    aPreview.LatenessUs := aMonoUs - fIntervalDueUs;
  end;
  if fIntervalFixedDelay then aPreview.Mode := ivFixedDelay
  else aPreview.Mode := ivFixedRate;
  aPreview.Policy := fMisfirePolicy;
  ResolveScheduleMisfire(TCronScheduleKind.Interval, aPreview.Policy, aPreview.CatchUpLimit);
  Result := True;
end;

// All inputs are captured under the event lock. Work through the snapshot
// without further event reads, even if a setter changes the live schedule.
procedure PreviewInterval(const aPreview: TCronIntervalPreview; var aQuery: TCronPreviewQuery);
var
  lAnchorUs, lLatenessUs, lIntervalUs, lIndex, lFirst, lCount, lLastDue: Int64;
  lPick: TCronIntervalPick;
  lSpan: TCronIntervalSpan;
begin
  lAnchorUs := aPreview.AnchorUs;
  lLatenessUs := aPreview.LatenessUs;
  lIntervalUs := Int64(aPreview.IntervalMs) * cCronUsPerMs;
  if aPreview.AlignResumeAnchor then
  begin
    lAnchorUs := CronIntervalDeadlineUtcUs(CronIntervalAnchorUs(aPreview.Window, lAnchorUs));
    lLatenessUs := aQuery.NowUs - lAnchorUs;
  end;
  lIndex := 0;
  if lLatenessUs >= 0 then
  begin
    lLastDue := lLatenessUs div lIntervalUs;
    lPick := CronIntervalSelect(aPreview.Window, CronFloorDiv(lAnchorUs, cCronUsPerMs),
      aPreview.IntervalMs, lLastDue, aPreview.Mode, aPreview.Policy, aPreview.CatchUpLimit);
    for lSpan in lPick.Spans do
      if not AppendIntervalPreviewSpan(aPreview.Window, lAnchorUs, lIntervalUs, lSpan.FirstIndex,
        lSpan.Count, aQuery) then Exit;
    case lPick.After of
      ciaExpire: Exit;
      ciaKeep: lIndex := lPick.NextIndex;
      ciaRestart: lAnchorUs := CronIntervalDeadlineUtcUs(aQuery.NowUs + lIntervalUs);
      ciaAwait:
        begin
          lFirst := lPick.Spans[0].FirstIndex;
          lAnchorUs := CronIntervalDeadlineUtcUs(Max(aQuery.NowUs, lAnchorUs + lFirst * lIntervalUs) + lIntervalUs);
        end;
    end;
  end;

  while CronIntervalNextSpan(aPreview.Window, CronFloorDiv(lAnchorUs, cCronUsPerMs),
    aPreview.IntervalMs, lIndex, lFirst, lCount) do
  begin
    if (aPreview.Mode = ivFixedDelay) and (lAnchorUs mod cCronUsPerMs <> 0) then
    begin
      // An active deadline projected after a wall correction may have sub-ms
      // precision. Completion of its first run installs a whole-ms deadline.
      if not AppendIntervalPreviewSpan(aPreview.Window, lAnchorUs, lIntervalUs, lFirst, 1, aQuery) then Exit;
      lAnchorUs := CronIntervalDeadlineUtcUs(lAnchorUs + (lFirst + 1) * lIntervalUs);
      lIndex := 0;
    end else begin
      if not AppendIntervalPreviewSpan(aPreview.Window, lAnchorUs, lIntervalUs, lFirst, lCount, aQuery) then Exit;
      lIndex := lFirst + lCount;
    end;
  end;
end;

{$IFDEF MAXCRON_TESTS}
function TmaxCronEvent.QueryDueUtcLocked(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
  out aUtcMs: Int64; out aSteps: Integer): TFindNextScheduleResult;
var
  lZone: ICronZoneRules;
  lLower, lUpper: TDateTime;
  lCalls, lAttempts, lFastAttempts: Integer;
begin
  lLower := fNamedPlanLower;
  lUpper := fNamedPlanUpper;
  lCalls := fNamedSearchCalls;
  lAttempts := fNamedSearchAttempts;
  lFastAttempts := fNamedFastSearchAttempts;
  try
    fNamedSearchAttempts := 0;
    fNamedFastSearchAttempts := 0;
    Result := SearchDueUtcLocked(aBaseUtcMs, aHostZone, aUtcMs, lZone);
    aSteps := fNamedSearchAttempts + fNamedFastSearchAttempts;
  finally
    fNamedPlanLower := lLower;
    fNamedPlanUpper := lUpper;
    fNamedSearchCalls := lCalls;
    fNamedSearchAttempts := lAttempts;
    fNamedFastSearchAttempts := lFastAttempts;
  end;
end;
{$ENDIF}

procedure TmaxCronEvent.PreviewCron(const aProxy: TCronSearchProxy;
  const aHostZone, aPreviewZone: ICronZoneRules; var aQuery: TCronPreviewQuery;
  const aFirstUtcMs: Int64; const aMisfire: TmaxCronMisfirePolicy);
var
  lDueUtcMs, lBaseUtcMs, lDueUs, lPassUs: Int64;
  lStillValid: Boolean;
begin
  lDueUtcMs := aFirstUtcMs;
  while True do
  begin
    fLock.Acquire;
    try
      lStillValid := FEnabled and not fPendingDestroy and (fScheduleGeneration = aQuery.ScheduleGeneration);
    finally
      fLock.Release;
    end;
    if not lStillValid then Exit;
    lDueUs := lDueUtcMs * cCronUsPerMs;
    if lDueUs >= aQuery.EndUs then Exit;
    lPassUs := Max(aQuery.NowUs, lDueUs);
    if SelectCronPassDue(lDueUs, lPassUs, aMisfire, lBaseUtcMs) then
    begin
      if not aQuery.Append(lDueUs, aPreviewZone) then Exit;
    end;
    // An unlimited event can jump past a future window's lower bound.
    // Limited events must count each selected occurrence before that bound.
    if not aQuery.LimitedExecutions and (aQuery.StartUs > lDueUs) then
      lBaseUtcMs := Max(lBaseUtcMs,
        CronCeilDiv(aQuery.StartUs, cCronUsPerSecond) * cCronMsPerSecond - cCronMsPerSecond);
    if not aProxy.SearchPreviewDue(lBaseUtcMs, aHostZone, lDueUtcMs) then Exit;
    {$IFDEF MAXCRON_TESTS}
    if Assigned(gMaxCronAdmissionHook) then gMaxCronAdmissionHook(Self, cCronPreviewStepForTests);
    {$ENDIF}
  end;
end;

function TmaxCronEvent.PreviewRuns(const aStartUs, aEndUs: Int64; const aLimit: Integer): TMaxCronPreviewRuns;
var
  lHostZone, lPreviewZone: ICronZoneRules;
  lProxy: TCronSearchProxy;
  lReusablePlan: TCronSchedulePlan;
  lReusableRevision: UInt64;
  lQuery: TCronPreviewQuery;
  lInterval: TCronIntervalPreview;
  lExecutionLimit, lCatchUpLimit: Cardinal;
  lFirstUtcMs, lFirstBaseUtcMs, lResolveUs: Int64;
  lValidFrom, lValidTo: TDateTime;
  lMisfire: TmaxCronMisfirePolicy;
  lTimeZoneKind: TCronTimeZoneKind;
  lCron, lNeedFirstSearch: Boolean;
  lSample: TCronScheduleClock;
  lKind: TCronScheduleClockKind;
begin
  Result := nil;
  if (aLimit <= 0) or (aEndUs <= aStartUs) then Exit;
  lQuery := Default(TCronPreviewQuery);
  lQuery.StartUs := aStartUs;
  lQuery.EndUs := aEndUs;
  lQuery.Limit := Min(aLimit, cCronQueryDefaultLimit);
  lQuery.Remaining := High(Int64);
  lHostZone := CronSystemZoneRules;
  lPreviewZone := nil;
  lProxy := nil;
  lFirstUtcMs := 0;
  lFirstBaseUtcMs := 0;
  lValidFrom := 0;
  lValidTo := 0;
  lMisfire := mpCatchUpAll;
  lTimeZoneKind := TCronTimeZoneKind.ctzLocal;
  lNeedFirstSearch := False;
  lSample := Default(TCronScheduleClock);
  try
    fLock.Acquire;
    try
      repeat
        if not FEnabled or fPendingDestroy then Exit;
        lExecutionLimit := GetExecutionLimitLocked;
        lQuery.LimitedExecutions := lExecutionLimit <> 0;
        if lQuery.LimitedExecutions and (EffectiveDueCountLocked >= lExecutionLimit) then Exit;
        lCron := fScheduleKind = TCronScheduleKind.Cron;
        lKind := sckUtc;
        if not lCron and not fPaused and not fIntervalAwaitingCompletion and fIntervalHasDeadline then
          lKind := sckUtcMono;
      until ScheduleClockReadyLocked(lKind, lSample);
      lQuery.ScheduleGeneration := fScheduleGeneration;
      if lQuery.LimitedExecutions then lQuery.Remaining := lExecutionLimit - Int64(EffectiveDueCountLocked);
      lQuery.NowUs := lSample.Clock.UtcUs;
      if lCron then
      begin
        if FEventPlan = '' then Exit;
        if fPaused then
        begin
          lNeedFirstSearch := True;
          lFirstBaseUtcMs := CronInstantFloorSecond(lQuery.NowUs) * cCronMsPerSecond;
        end else if fNextDueUtcMs = Low(Int64) then
          Exit
        else if IsDueHostZoneStaleLocked(lHostZone) then
        begin
          lNeedFirstSearch := True;
          lFirstBaseUtcMs := fDueBaseUtcMs;
        end else if fContinuationKind = TCronContinuationKind.cckActive then
        begin
          lResolveUs := Max(lQuery.NowUs, fNextDueUtcMs * cCronUsPerMs);
          if fResolveFromUtcMs <> Low(Int64) then
            lResolveUs := Max(lResolveUs, fResolveFromUtcMs * cCronUsPerMs);
          lNeedFirstSearch := True;
          lFirstBaseUtcMs := CronInstantFloorSecond(lResolveUs) * cCronMsPerSecond;
        end else
          lFirstUtcMs := fNextDueUtcMs;
        lMisfire := fMisfirePolicy;
        ResolveScheduleMisfire(TCronScheduleKind.Cron, lMisfire, lCatchUpLimit);
        lTimeZoneKind := fTimeZoneKind;
        lProxy := TCronSearchProxy.CreateSnapshotLocked(Self, Default(TCronSearchOverrides));
        if fTimeZoneKind <> TCronTimeZoneKind.ctzLocal then
          lPreviewZone := fEventZone;
      end else if not CaptureIntervalPreviewLocked(lQuery.NowUs, lSample.Clock.MonoUs,
        lInterval, lValidFrom, lValidTo) then
        Exit;
    finally
      fLock.Release;
    end;
    if lCron then
    begin
      if lTimeZoneKind = TCronTimeZoneKind.ctzLocal then
        lPreviewZone := lHostZone;
      if lNeedFirstSearch and not lProxy.SearchPreviewDue(lFirstBaseUtcMs, lHostZone, lFirstUtcMs) then
        Exit;
      PreviewCron(lProxy, lHostZone, lPreviewZone, lQuery, lFirstUtcMs, lMisfire);
    end else begin
      lInterval.Window := CronIntervalWindow(lHostZone, lValidFrom, lValidTo);
      PreviewInterval(lInterval, lQuery);
    end;
    SetLength(lQuery.Runs, lQuery.Count);
    Result := lQuery.Runs;
  finally
    if lProxy <> nil then
    begin
      lReusablePlan := lProxy.DetachReusableScheduler(lReusableRevision);
      if lReusablePlan <> nil then
      begin
        fLock.Acquire;
        try
          ReturnSearchPlanLocked(lReusablePlan, lReusableRevision);
        finally
          fLock.Release;
        end;
        lReusablePlan.Free;
      end;
    end;
    lProxy.Free;
    Finalize(lPreviewZone);
  end;
end;

function TmaxCronEvent.GetUpcomingRuns(const aCount: Integer): TMaxCronPreviewRuns;
begin
  Result := PreviewRuns(Low(Int64), High(Int64), aCount);
end;

function TmaxCronEvent.GetRunsBetween(const aStartUtc, aEndUtc: TDateTime;
  const aLimit: Integer): TMaxCronPreviewRuns;
begin
  Result := PreviewRuns(CronDateTimeToInstantUs(aStartUtc), CronDateTimeToInstantUs(aEndUtc), aLimit);
end;

function TmaxCronEvent.GetScope: TmaxCronEventScope;
begin
  fLock.Acquire;
  try
    Result := fScope;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetScope(const aValue: TmaxCronEventScope);
var
  lHasCoordinator, lRequestRecovery, lChanged, lCommitted: Boolean;
  lDeferredZones: TCronDeferredZones;
begin
  lDeferredZones := Default(TCronDeferredZones);
  lRequestRecovery := False;
  lCommitted := False;
  fLock.Acquire;
  try
    lHasCoordinator := (aValue = esShared) and (fSharedState <> nil) and fSharedState.HasRunCoordinator;
    if aValue = esShared then
    begin
      if fScheduleKind = TCronScheduleKind.Interval then
        raise Exception.Create(cSharedEventNeedsCron);
      if FEnabled then ValidateSharedEventLocked(lHasCoordinator);
    end;
    lChanged := fScope <> aValue;
    if lChanged then
    begin
      Inc(fRecoveryConfigurationGeneration);
      fExpiredInSharedScope := False;
    end;
    lRequestRecovery := (aValue = esShared) and lChanged and FEnabled;
    fScope := aValue;
    if (aValue = esShared) and not lHasCoordinator then CancelPendingRearmLocked(@lDeferredZones);
    lCommitted := True;
  finally
    fLock.Release;
    if lCommitted then
    begin
      AwaitRecoveryCommits;
      if lRequestRecovery then RequestSharedRecoveryCheck;
    end;
    lDeferredZones.ReleaseAll;
  end;
end;

function TmaxCronEvent.GetCrashPolicy: TmaxCronCrashPolicy;
begin
  fLock.Acquire;
  try
    Result := fCrashPolicy;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetCrashPolicy(const aValue: TmaxCronCrashPolicy);
begin
  fLock.Acquire;
  try
    if fCrashPolicy <> aValue then Inc(fRecoveryConfigurationGeneration);
    fCrashPolicy := aValue;
  finally
    fLock.Release;
  end;
  AwaitRecoveryCommits;
end;

function TmaxCronEvent.GetPaused: Boolean;
begin
  fLock.Acquire;
  try
    Result := fPaused;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.Run: IMaxCronEvent;
var
  lShared, lCommitted: Boolean;
  lSample: TCronScheduleClock;
  lIntervalAnchor: TCronStagedIntervalAnchor;
  lCronStaged: TCronStagedCronSearch;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs, lValidToUs: Int64;
begin
  lShared := False;
  lCommitted := False;
  lSample := Default(TCronScheduleClock);
  lIntervalAnchor := Default(TCronStagedIntervalAnchor);
  lCronStaged := Default(TCronStagedCronSearch);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  Result := Self;

  fLock.Acquire;
  try
    repeat
      lShared := fScope = esShared;
      if lShared then ValidateSharedEventLocked((fSharedState <> nil) and fSharedState.HasRunCoordinator);
      if fPendingDestroy then Exit;
      if not ScheduleClockReadyLocked(RestartClockKindLocked, lSample) then Continue;
      if fScheduleKind = TCronScheduleKind.Interval then
      begin
        lValidToUs := CronDateTimeToInstantUs(FValidTo);
        if (lValidToUs = 0) or (lValidToUs >= lSample.Clock.WallUs) then
          if not StageIntervalAnchorLocked(lSample.Clock.UtcUs + Int64(fIntervalMs) * cCronUsPerMs,
            FValidFrom, FValidTo, lIntervalAnchor) then Continue;
      end else begin
        lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        if not StageCronSearchLocked(nil, lBaseUtcMs, Low(Int64), TCronContinuationKind.cckNone,
          False, lCronStaged) then Continue;
      end;
      Break;
    until False;
    RevokeIneligibleIntervalTicketsLocked(True);
    fPaused := False;
    fPausedRemainingUs := 0;
    fAutomaticallyDisabled := False;
    fExpiredInSharedScope := False;
    ClearCronContinuationLocked(@lDeferredZones);
    FEnabled := True;
    ResetExecutionCountsLocked(0);
    fLastExecutionTime := 0;
    fLastDueUtcMs := Low(Int64);
    ResetSettleLedgerLocked(0);
    Inc(fScheduleGeneration);
    if fScheduleKind = TCronScheduleKind.Interval then
      ResetIntervalScheduleLocked(lSample.Clock, lIntervalAnchor.AnchorUs, @lDeferredZones)
    else begin
      MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
    end;
    MarkSchedulerHeapDirty;
    lCommitted := True;
  finally
    fLock.Release;
    if lCommitted and lShared then RequestSharedRecoveryCheck;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.SetEnabled(const Value: Boolean);
var
  lShared, lCommitted: Boolean;
  lSample: TCronScheduleClock;
  lClockKind: TCronScheduleClockKind;
  lIntervalAnchor: TCronStagedIntervalAnchor;
  lCronStaged: TCronStagedCronSearch;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs, lValidToUs: Int64;
begin
  lShared := False;
  lCommitted := False;
  lSample := Default(TCronScheduleClock);
  lIntervalAnchor := Default(TCronStagedIntervalAnchor);
  lCronStaged := Default(TCronStagedCronSearch);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  fLock.Acquire;
  try
    repeat
      lShared := fScope = esShared;
      if Value and lShared then ValidateSharedEventLocked((fSharedState <> nil) and fSharedState.HasRunCoordinator);
      if Value and fPendingDestroy then Exit;
      // Reasserting Enabled := True on an already-enabled event must never reset a
      // running schedule or clear Paused; only cancel revocable detached tickets.
      if Value and FEnabled and not fAutomaticallyDisabled then
      begin
        if HasRevocableDetachedIntervalLocked then
        begin
          RevokeDetachedIntervalTicketsLocked;
          try
            PublishIntervalWakeLocked;
          except
            // Revocation is already committed; defer wake queue repair.
            if fSharedState <> nil then
              fSharedState.MarkIntervalWakesDirty;
          end;
        end;
        Exit;
      end;
      if (not Value) and (not FEnabled) and not fAutomaticallyDisabled and
        not HasRevocableDetachedIntervalLocked and not fPaused then Exit;
      lClockKind := sckNone;
      if Value then lClockKind := RestartClockKindLocked;
      if not ScheduleClockReadyLocked(lClockKind, lSample) then Continue;
      if Value then
      begin
        if fScheduleKind = TCronScheduleKind.Interval then
        begin
          lValidToUs := CronDateTimeToInstantUs(FValidTo);
          if (lValidToUs = 0) or (lValidToUs >= lSample.Clock.WallUs) then
            if not StageIntervalAnchorLocked(lSample.Clock.UtcUs + Int64(fIntervalMs) * cCronUsPerMs,
              FValidFrom, FValidTo, lIntervalAnchor) then Continue;
        end else begin
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
          if not StageCronSearchLocked(nil, lBaseUtcMs, Low(Int64), TCronContinuationKind.cckNone,
            False, lCronStaged) then Continue;
        end;
      end;
      Break;
    until False;
    Inc(fRecoveryConfigurationGeneration);
    fPaused := False;
    fPausedRemainingUs := 0;
    fAutomaticallyDisabled := False;
    fExpiredInSharedScope := False;
    ClearCronContinuationLocked(@lDeferredZones);
    if Value then
    begin
      RevokeIneligibleIntervalTicketsLocked(True);
      FEnabled := True;
      ResetExecutionCountsLocked(0);
      fLastExecutionTime := 0;
      fLastDueUtcMs := Low(Int64);
      ResetSettleLedgerLocked(0);
      Inc(fScheduleGeneration);
      if fScheduleKind = TCronScheduleKind.Interval then
        ResetIntervalScheduleLocked(lSample.Clock, lIntervalAnchor.AnchorUs, @lDeferredZones)
      else begin
        MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
        ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
        ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
          @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      end;
    end else begin
      FEnabled := False;
      fResolveFromUtcMs := Low(Int64);
      RevokeDetachedIntervalTicketsLocked;
      if fScheduleKind = TCronScheduleKind.Interval then
      begin
        fIntervalDueUs := 0;
        Inc(fIntervalRunGeneration);
        fIntervalAwaitingCompletion := False;
        SetIntervalWakeLocked(0, False);
        RevokeIneligibleIntervalTicketsLocked;
      end else
        PublishIntervalWakeLocked;
    end;
    MarkSchedulerHeapDirty;
    lCommitted := True;
  finally
    fLock.Release;
    if not Value then AwaitRecoveryCommits;
    if lCommitted and Value and lShared then RequestSharedRecoveryCheck;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

function TmaxCronEvent.BuildCronSchedulerLocked(const aPlan: string; const aDialect: TmaxCronDialect;
  const aParsePlan: Boolean): TCronSchedulePlan;
begin
  Result := TCronSchedulePlan.Create;
  try
    Result.Dialect := aDialect;
    Result.HashSeed := GetHashSeed;
    Result.DayMatchMode := fScheduler.DayMatchMode;
    Result.ExceptPlan := fExceptPlan;
    if aParsePlan then Result.Parse(aPlan);
  except
    Result.Free;
    raise;
  end;
end;

procedure TmaxCronEvent.InvalidateCachedSearchPlanLocked(out aOldPlan: TCronSchedulePlan);
begin
  Inc(fCompiledPlanRevision);
  aOldPlan := fCachedSearchPlan;
  fCachedSearchPlan := nil;
end;

procedure TmaxCronEvent.ReturnSearchPlanLocked(var aPlan: TCronSchedulePlan; const aRevision: UInt64);
begin
  if aPlan = nil then Exit;
  if (fCachedSearchPlan = nil) and (aRevision = fCompiledPlanRevision) and not fPendingDestroy then
  begin
    fCachedSearchPlan := aPlan;
    fCachedSearchPlanRevision := aRevision;
    aPlan := nil;
  end;
end;

procedure TmaxCronEvent.SwapCronSchedulerLocked(var aPrepared: TCronSchedulePlan;
  out aOldCachedPlan: TCronSchedulePlan);
var
  lPrevious: TCronSchedulePlan;
begin
  lPrevious := fScheduler;
  fScheduler := aPrepared;
  aPrepared := lPrevious;
  InvalidateCachedSearchPlanLocked(aOldCachedPlan);
end;

procedure TmaxCronEvent.SetEventPlan(const aValue: string);
var
  lInterval: TCronIntervalPlan;
  lError, lNewPlan: string;
  lIsInterval, lParsedInterval, lIntervalExpired: Boolean;
  lSample: TCronScheduleClock;
  lClockKind: TCronScheduleClockKind;
  lPrepared, lOldCachedPlan: TCronSchedulePlan;
  lPlanState: TCronClockState;
  lBaseUtcMs, lValidToUs: Int64;
  lDeferredZones: TCronDeferredZones;
  lOldContinuationKind, lEffContinuationKind: TCronContinuationKind;
  lIntervalAnchor: TCronStagedIntervalAnchor;
  lCronStaged: TCronStagedCronSearch;
begin
  lSample := Default(TCronScheduleClock);
  lIntervalAnchor := Default(TCronStagedIntervalAnchor);
  lCronStaged := Default(TCronStagedCronSearch);
  lDeferredZones := Default(TCronDeferredZones);
  lIsInterval := IsCronIntervalPlan(aValue);
  lParsedInterval := False;
  lBaseUtcMs := 0;
  lPrepared := nil;
  lOldCachedPlan := nil;
  // Materialize any literal string into a refcounted copy before acquiring fLock
  // because Delphi _UStrAsg copies RefCnt=-1 literals on field assignment.
  lNewPlan := aValue;
  UniqueString(lNewPlan);
  fLock.Acquire;
  try
    repeat
      if FEventPlan = lNewPlan then Exit;
      if lIsInterval then
      begin
        if Trim(fExceptPlan) <> '' then raise Exception.Create(cExceptPlanIntervalPlan);
        if fScope = esShared then raise Exception.Create(cSharedEventNeedsCron);
        if not lParsedInterval then
        begin
          if not TryParseCronIntervalPlan(lNewPlan, lInterval, lError) then raise Exception.Create(lError);
          lParsedInterval := True;
        end;
        lClockKind := IntervalResetClockLocked(FEnabled);
      end else begin
        if (lPrepared = nil) or not SameClockStateLocked(lPlanState) then
        begin
          FreeAndNil(lPrepared);
          lPrepared := BuildCronSchedulerLocked(lNewPlan, fDialect, True);
          lPlanState := CaptureClockStateLocked;
        end;
        lClockKind := CronBootstrapClockLocked;
      end;
      if not ScheduleClockReadyLocked(lClockKind, lSample) then Continue;
      if lIsInterval then
      begin
        if FEnabled and not fPendingDestroy then
        begin
          lValidToUs := CronDateTimeToInstantUs(FValidTo);
          lIntervalExpired := (lValidToUs > 0) and (lValidToUs < lSample.Clock.WallUs);
          if not lIntervalExpired then
            if not StageIntervalAnchorLocked(lSample.Clock.UtcUs + Int64(lInterval.IntervalMs) * cCronUsPerMs,
              FValidFrom, FValidTo, lIntervalAnchor) then Continue;
        end else
          lIntervalExpired := False;
      end else begin
        lIntervalExpired := False;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if lEffContinuationKind = TCronContinuationKind.cckRearm then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lPrepared, lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged) then Continue;
      end;
      Break;
    until False;
    if lIsInterval then
    begin
      // Stage ledger capacity before mutating plan state or revoking detached tickets
      // so an allocation failure leaves the existing plan, wake, and journal intact.
      if fSettleEntries.Count > 0 then
        fSettleEntries.Reserve(Int64(fSettleEntries.Count) + 1);
      // Commit point: zero allocations in state updates below.
      fScheduleKind := TCronScheduleKind.Interval;
      fIntervalMs := lInterval.IntervalMs;
      fIntervalFixedDelay := lInterval.FixedDelay;
      fIntervalExecutionLimit := lInterval.ExecutionLimit;
      fNextSchedule := 0;
      fNextDueUtcMs := Low(Int64);
      fContinuationKind := TCronContinuationKind.cckNone;
      fResolveFromUtcMs := Low(Int64);
      FEventPlan := lNewPlan;
      InvalidateCachedSearchPlanLocked(lOldCachedPlan);
      Inc(fCronEligibilityRevision);
      fAutomaticallyDisabled := False;
      fExpiredInSharedScope := False;
      RevokeDetachedIntervalTicketsLocked;
      Inc(fScheduleGeneration);
      Inc(fIntervalRunGeneration);
      fIntervalAwaitingCompletion := False;
      fIntervalDueUs := 0;
      if FEnabled then
      begin
        MarkSettledThroughLocked(lSample.Clock.UtcUs);
        if not fPendingDestroy then
        begin
          if lIntervalExpired then
            DisableAutomaticallyLocked(@lDeferredZones)
          else begin
            SetIntervalDeadlineLocked(lIntervalAnchor.AnchorUs, lSample.Clock.MonoUs, lSample.Clock.UtcUs);
            if fPaused then
            begin
              fPausedRemainingUs := Max(Int64(0), fIntervalDueUs - lSample.Clock.MonoUs);
              fIntervalDueUs := 0;
            end;
          end;
        end;
      end;
      RevokeIneligibleIntervalTicketsLocked;
      try
        SetIntervalWakeLocked(fIntervalDueUs, FEnabled and not fPendingDestroy and not fPaused);
      except
        // New interval plan is already committed; defer wake queue repair.
        if fSharedState <> nil then
          fSharedState.MarkIntervalWakesDirty;
      end;
      MarkSchedulerHeapDirty;
    end else begin
      // Stage ledger capacity before mutating interval state or revoking detached
      // tickets so an allocation failure leaves the old plan intact.
      if fSettleEntries.Count > 0 then
        fSettleEntries.Reserve(Int64(fSettleEntries.Count) + 1);
      // Commit point: zero allocations and zero zone provider calls below.
      lOldContinuationKind := fContinuationKind;
      if fContinuationKind = TCronContinuationKind.cckRearm then
        ClearCronContinuationLocked(@lDeferredZones);
      SwapCronSchedulerLocked(lPrepared, lOldCachedPlan);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      RevokeDetachedIntervalTicketsLocked;
      SetIntervalWakeLocked(0, False);
      fIntervalDueUs := 0;
      Inc(fIntervalRunGeneration);
      fIntervalAwaitingCompletion := False;
      fScheduleKind := TCronScheduleKind.Cron;
      fIntervalMs := 0;
      fIntervalFixedDelay := False;
      fIntervalExecutionLimit := 0;
      FEventPlan := lNewPlan;
      Inc(fCronEligibilityRevision);
      fAutomaticallyDisabled := False;
      fExpiredInSharedScope := False;
      RevokeIneligibleIntervalTicketsLocked;
      Inc(fScheduleGeneration);
      if lOldContinuationKind = TCronContinuationKind.cckRearm then
        Inc(fScheduleGeneration);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lPrepared.Free;
    lOldCachedPlan.Free;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.ValidateSharedEventLocked(const aHasCoordinator: Boolean);
begin
  if FName = '' then raise Exception.Create(cSharedEventNeedsName);
  if fScheduleKind = TCronScheduleKind.Interval then raise Exception.Create(cSharedEventNeedsCron);
  if not aHasCoordinator or fPendingDestroy then raise Exception.Create(cSharedEventNeedsCoordinator);
end;

procedure TmaxCronEvent.AwaitRecoveryCommits;
begin
  if fSharedState <> nil then fSharedState.AwaitRecoveryCommits(Self);
end;

constructor TCronRecoveryGate.Create(const aEvent: TmaxCronEvent; const aTicket: TCronDispatchTicket;
  const aCoordinatorGeneration: Int64);
begin
  inherited Create;
  fEvent := aEvent;
  fTicket := aTicket;
  fCoordinatorGeneration := aCoordinatorGeneration;
end;

procedure TCronRecoveryGate.ReleaseEntry;
begin
  gMaxCronRecoveryGate := fPreviousGate;
  fEvent.fSharedState.LeaveRecoveryCommit;
end;

function TCronRecoveryGate.TryEnter(const aStartedUtcUs: Int64; out aCrashPolicy: TmaxCronCrashPolicy): Boolean;
begin
  // Publish the commit before reading any generation that can invalidate it.
  fEvent.fSharedState.EnterRecoveryCommit;
  fPreviousGate := TCronRecoveryGate(gMaxCronRecoveryGate);
  gMaxCronRecoveryGate := Self;
  try
    {$IFDEF MAXCRON_TESTS}
    if Assigned(gMaxCronAdmissionHook) then gMaxCronAdmissionHook(fEvent, cCronRecoveryGateForTests);
    {$ENDIF}
    fEvent.fLock.Acquire;
    try
      if fTicket.Recovery then
        Result := (aStartedUtcUs = fTicket.ScheduledUtcUs) and fEvent.RecoveryTicketCurrentLocked(fTicket)
      else
        Result := fEvent.CanRecoverSharedLocked and not fEvent.fSharedState.IsShutdownRequested;
      Result := Result and (fEvent.fSharedState.GetRunCoordinatorGeneration = fCoordinatorGeneration);
      if Result then
      begin
        aCrashPolicy := fEvent.fCrashPolicy;
        fEnteredStamp := fEvent.fRecoveryConfigurationGeneration;
      end;
    finally
      fEvent.fLock.Release;
    end;
  except
    ReleaseEntry;
    raise;
  end;
  if not Result then ReleaseEntry;
end;

function TCronRecoveryGate.Leave: Boolean;
begin
  fEvent.fLock.Acquire;
  try
    Result := (fEvent.fRecoveryConfigurationGeneration = fEnteredStamp) and
      not fEvent.fSharedState.IsShutdownRequested and
      (fEvent.fSharedState.GetRunCoordinatorGeneration = fCoordinatorGeneration);
  finally
    fEvent.fLock.Release;
    ReleaseEntry;
  end;
end;

function TmaxCronEvent.CanRecoverSharedLocked: Boolean;
begin
  // An active shared schedule can exhaust before claiming the peer's orphan.
  // Stop, explicit disable and scope changes revoke that recovery eligibility.
  Result := fRegistered and not fPaused and not fPendingDestroy and
    (FName <> '') and (fScope = esShared) and (fScheduleKind = TCronScheduleKind.Cron) and
    (FEnabled or (fAutomaticallyDisabled and fExpiredInSharedScope and (fCrashPolicy = cpRerun)));
end;

function TmaxCronEvent.RecoveryConfigurationCurrentLocked(const aTicket: TCronDispatchTicket): Boolean;
begin
  Result := CanRecoverSharedLocked and (fScheduleGeneration = aTicket.RecoveryScheduleGeneration) and
    (fRecoveryConfigurationGeneration = aTicket.RecoveryConfigurationGeneration) and
    (fSharedState <> nil) and not fSharedState.IsShutdownRequested and
    (fSharedState.GetRunCoordinatorGeneration = aTicket.RecoveryCoordinatorGeneration);
end;

function TmaxCronEvent.RecoveryTicketCurrentLocked(const aTicket: TCronDispatchTicket): Boolean;
begin
  Result := (aTicket.RecoverySeq = fOutstandingRecoverySeq) and RecoveryConfigurationCurrentLocked(aTicket);
end;

procedure TmaxCronEvent.ReportCoordination(const aFailure: TmaxCronCoordinationFailure;
  const aScheduledUtcUs: Int64; const aErrorText: string);
var
  lHook: TmaxCronCoordinationErrorProc;
begin
  if fSharedState = nil then Exit;
  lHook := fSharedState.GetOnCoordinationError;
  if not Assigned(lHook) then Exit;
  try
    lHook(Self, aFailure, CronInstantUsToDateTime(aScheduledUtcUs), aErrorText);
  except
    // A coordination error hook failure must not stop the scheduler.
  end;
end;

procedure TmaxCronEvent.RequestSharedRecoveryCheck;
begin
  if fSharedState <> nil then fSharedState.RequestSharedRecoveryCheck;
end;

// Keep the TryLock result temporary in this frame so the caller can release
// the last lock reference explicitly before publishing a ticket or a hook.
function TryReadSharedOrphan(const aCoordinator: IMaxCronRunCoordinator; const aKey: string;
  out aLock: IMaxCronRunLock; out aState: TmaxCronRunState): Boolean;
begin
  aLock := aCoordinator.TryLock(aKey);
  Result := (aLock <> nil) and (aLock.ReadState(aState) = srValid) and
    (aState.StartedUtcUs > aState.CompletedUtcUs);
end;

procedure TmaxCronEvent.ProbeSharedRecovery(const aCoordinator: IMaxCronRunCoordinator;
  const aCoordinatorGeneration: Int64);
var
  lOnEvent: TmaxCronNotifyEvent;
  lOnProc: TmaxCronNotifyProc;
  lInvokeMode: TmaxCronInvokeMode;
  lTicket: TCronDispatchTicket;
  lLock: IMaxCronRunLock;
  lState: TmaxCronRunState;
begin
  fLock.Acquire;
  try
    if not CanRecoverSharedLocked or (fOutstandingRecoverySeq <> 0) then Exit;
    if not Assigned(FOnScheduleEvent) and not Assigned(FOnScheduleProc) then Exit;
    lTicket := Default(TCronDispatchTicket);
    lTicket.Recovery := True;
    lTicket.RecoveryScheduleGeneration := fScheduleGeneration;
    lTicket.RecoveryConfigurationGeneration := fRecoveryConfigurationGeneration;
    lTicket.RecoveryCoordinatorGeneration := aCoordinatorGeneration;
  finally
    fLock.Release;
  end;

  if (fSharedState = nil) or fSharedState.IsShutdownRequested then Exit;
  try
    if not TryReadSharedOrphan(aCoordinator, FName, lLock, lState) then Exit;
  except
    on E: Exception do
    begin
      lLock := nil;
      ReportCoordination(cfClaimFailed, 0, E.ClassName + ': ' + CronExceptionText(E));
      Exit;
    end;
  end;
  lLock := nil; // Read-only observation. The actual start takes its own lock.

  fLock.Acquire;
  try
    if (fOutstandingRecoverySeq <> 0) or not RecoveryConfigurationCurrentLocked(lTicket) then Exit;
    lOnEvent := FOnScheduleEvent;
    lOnProc := FOnScheduleProc;
    lInvokeMode := fInvokeMode;
    lTicket.ScheduledUtcUs := lState.StartedUtcUs;
    Inc(fNextRecoverySeq);
    lTicket.RecoverySeq := fNextRecoverySeq;
    fOutstandingRecoverySeq := lTicket.RecoverySeq;
  finally
    fLock.Release;
  end;

  try
    if lInvokeMode = TmaxCronInvokeMode.imDefault then
      fSharedState.TryGetDefaultInvokeMode(lInvokeMode);
    if DispatchScheduledCallbacks(lInvokeMode, lOnEvent, lOnProc, TmaxCronOverlapMode.omAllowOverlap,
      lTicket) <> TCronAdmission.cadAdmitted then FinishDispatch(lTicket, False);
  except
    on E: Exception do
    begin
      FinishDispatch(lTicket, False);
      ReportCoordination(cfClaimFailed, lTicket.ScheduledUtcUs, E.ClassName + ': ' + CronExceptionText(E));
    end;
  end;
end;

procedure TmaxCronEvent.SetOnScheduleEvent(const Value: TmaxCronNotifyEvent);
begin
  fLock.Acquire;
  try
    Inc(fRecoveryConfigurationGeneration);
    Self.FOnScheduleEvent := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetOnDeadLetterEvent(const Value: TmaxCronDeadLetterEvent);
begin
  fLock.Acquire;
  try
    FOnDeadLetterEvent := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetTag(const Value: integer);
begin
  fLock.Acquire;
  try
    FTag := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetUserData(const Value: Pointer);
begin
  fLock.Acquire;
  try
    FUserData := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetUserDataInterface(const aValue: IInterface);
var
  lHold: IInterface;
  lIncoming, lPrevious: ICronInterfaceReference;
begin
  // Also own and release a directly supplied object on allocation failure or rollback rejection.
  lHold := aValue;
  if lHold <> nil then lIncoming := TCronInterfaceReference.Create(lHold);
  fLock.Acquire;
  try
    if not fDiscardedUnpublished then
    begin
      lPrevious := fUserDataReference;
      fUserDataReference := lIncoming;
    end;
  finally
    fLock.Release;
  end;
  Finalize(lPrevious);
  Finalize(lIncoming);
  Finalize(lHold);
end;

procedure TmaxCronEvent.SetValidFrom(const Value: TDateTime);
var
  lSample: TCronScheduleClock;
  lIntervalAnchor: TCronStagedIntervalAnchor;
  lCronStaged: TCronStagedCronSearch;
  lTicketStaged: TCronStagedExpiredTickets;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs, lValidToUs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lIntervalAnchor := Default(TCronStagedIntervalAnchor);
  lCronStaged := Default(TCronStagedCronSearch);
  lTicketStaged := Default(TCronStagedExpiredTickets);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  fLock.Acquire;
  try
    repeat
      if FEnabled then
      begin
        if not ScheduleClockReadyLocked(ResetClockKindLocked, lSample) then Continue;
        if fScheduleKind = TCronScheduleKind.Interval then
        begin
          if not fPendingDestroy then
          begin
            lValidToUs := CronDateTimeToInstantUs(FValidTo);
            if (lValidToUs = 0) or (lValidToUs >= lSample.Clock.WallUs) then
              if not StageIntervalAnchorLocked(lSample.Clock.UtcUs + Int64(fIntervalMs) * cCronUsPerMs,
                Value, FValidTo, lIntervalAnchor) then Continue;
          end;
        end else begin
          lBaseUtcMs := fLastDueUtcMs;
          if lBaseUtcMs = Low(Int64) then
            lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
          lEffContinuationKind := fContinuationKind;
          if lEffContinuationKind = TCronContinuationKind.cckRearm then
            lEffContinuationKind := TCronContinuationKind.cckNone;
          if not StageCronSearchLocked(nil, lBaseUtcMs, Low(Int64), lEffContinuationKind,
            False, lCronStaged, True, Value, FValidTo) then Continue;
        end;
      end else if fScheduleKind = TCronScheduleKind.Interval then
      begin
        if not StageExpiredIntervalTicketsLocked(Value, FValidTo, lTicketStaged) then Continue;
      end;
      Break;
    until False;
    FValidFrom := Value;
    Inc(fCronEligibilityRevision);
    if FEnabled then
    begin
      Inc(fScheduleGeneration);
      if fScheduleKind = TCronScheduleKind.Interval then
        ResetIntervalScheduleLocked(lSample.Clock, lIntervalAnchor.AnchorUs, @lDeferredZones)
      else begin
        CancelPendingRearmLocked(@lDeferredZones);
        MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
        ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
        ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
          @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
        MarkSchedulerHeapDirty;
      end;
    end else begin
      CancelPendingRearmLocked(@lDeferredZones);
      RevokeIneligibleIntervalTicketsLocked(False, lTicketStaged.Eligible);
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.SetValidTo(const Value: TDateTime);
var
  lSample: TCronScheduleClock;
  lIntervalAnchor: TCronStagedIntervalAnchor;
  lCronStaged: TCronStagedCronSearch;
  lTicketStaged: TCronStagedExpiredTickets;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs, lValidToUs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lIntervalAnchor := Default(TCronStagedIntervalAnchor);
  lCronStaged := Default(TCronStagedCronSearch);
  lTicketStaged := Default(TCronStagedExpiredTickets);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  fLock.Acquire;
  try
    repeat
      if FEnabled then
      begin
        if not ScheduleClockReadyLocked(ResetClockKindLocked, lSample) then Continue;
        if fScheduleKind = TCronScheduleKind.Interval then
        begin
          if not fPendingDestroy then
          begin
            lValidToUs := CronDateTimeToInstantUs(Value);
            if (lValidToUs = 0) or (lValidToUs >= lSample.Clock.WallUs) then
              if not StageIntervalAnchorLocked(lSample.Clock.UtcUs + Int64(fIntervalMs) * cCronUsPerMs,
                FValidFrom, Value, lIntervalAnchor) then Continue;
          end;
        end else begin
          lBaseUtcMs := fLastDueUtcMs;
          if lBaseUtcMs = Low(Int64) then
            lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
          lEffContinuationKind := fContinuationKind;
          if lEffContinuationKind = TCronContinuationKind.cckRearm then
            lEffContinuationKind := TCronContinuationKind.cckNone;
          if not StageCronSearchLocked(nil, lBaseUtcMs, Low(Int64), lEffContinuationKind,
            False, lCronStaged, True, FValidFrom, Value) then Continue;
        end;
      end else if fScheduleKind = TCronScheduleKind.Interval then
      begin
        if not StageExpiredIntervalTicketsLocked(FValidFrom, Value, lTicketStaged) then Continue;
      end;
      Break;
    until False;
    FValidTo := Value;
    Inc(fCronEligibilityRevision);
    if FEnabled then
    begin
      Inc(fScheduleGeneration);
      if fScheduleKind = TCronScheduleKind.Interval then
        ResetIntervalScheduleLocked(lSample.Clock, lIntervalAnchor.AnchorUs, @lDeferredZones)
      else begin
        CancelPendingRearmLocked(@lDeferredZones);
        MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
        ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
        ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
          @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
        MarkSchedulerHeapDirty;
      end;
    end else begin
      CancelPendingRearmLocked(@lDeferredZones);
      RevokeIneligibleIntervalTicketsLocked(False, lTicketStaged.Eligible);
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.StopLocked(const aDeferred: PCronDeferredZones);
begin
  Inc(fRecoveryConfigurationGeneration);
  fPaused := False;
  fPausedRemainingUs := 0;
  fAutomaticallyDisabled := False;
  fExpiredInSharedScope := False;
  ClearCronContinuationLocked(aDeferred);
  fResolveFromUtcMs := Low(Int64);
  FEnabled := False;
  RevokeDetachedIntervalTicketsLocked;
  if fScheduleKind = TCronScheduleKind.Interval then
  begin
    fIntervalDueUs := 0;
    Inc(fIntervalRunGeneration);
    fIntervalAwaitingCompletion := False;
    RevokeIneligibleIntervalTicketsLocked;
    SetIntervalWakeLocked(0, False);
  end else
    PublishIntervalWakeLocked;
  MarkSchedulerHeapDirty;
end;

procedure TmaxCronEvent.Stop;
var
  lDeferredZones: TCronDeferredZones;
begin
  lDeferredZones := Default(TCronDeferredZones);
  fLock.Acquire;
  try
    StopLocked(@lDeferredZones);
  finally
    fLock.Release;
    AwaitRecoveryCommits;
    lDeferredZones.ReleaseAll;
  end;
end;

{ TSchEventList }

function TmaxCron.CreateDetachedEvent(const aNormalizedName: string; const aReservedId: Int64): IMaxCronEvent;
var
  lEvent: TmaxCronEvent;
  lDefaultDayMatchMode: TmaxCronDayMatchMode;
  lDefaultDialect: TmaxCronDialect;
begin
  fDefaultsLock.Acquire;
  try
    lDefaultDayMatchMode := fDefaultDayMatchMode;
    lDefaultDialect := fDefaultDialect;
  finally
    fDefaultsLock.Release;
  end;

  lEvent := TmaxCronEvent.Create;
  Result := lEvent as IMaxCronEvent;
  // Detached events use the scheduler clock and defaults. They cannot change
  // either scheduling queue until registered.
  Supports(fSharedState, ICronSharedState, lEvent.fSharedState);
  lEvent.fId := aReservedId;
  lEvent.fScheduler.DayMatchMode := lDefaultDayMatchMode;
  lEvent.fDialect := lDefaultDialect;
  lEvent.fScheduler.Dialect := lDefaultDialect;
  lEvent.FName := aNormalizedName;
  if aNormalizedName <> '' then lEvent.fScheduler.HashSeed := lEvent.GetHashSeed;
end;

procedure TmaxCron.RegisterEventLocked(const aEvent: IMaxCronEvent);
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then
    raise EInvalidCast.Create('Expected a scheduler event');
  lEvent.fLock.Acquire;
  try
    if lEvent.fId = 0 then lEvent.fId := TInterlocked.Increment(fNextId);
    if lEvent.FName = '' then lEvent.fScheduler.HashSeed := lEvent.GetHashSeed;
    fItems.Add(aEvent);
    try
      IndexEventLocked(aEvent, fItems.Count - 1);
    except
      fItems.Delete(fItems.Count - 1);
      raise;
    end;
    lEvent.fRegistered := True;
    if lEvent.fIntervalHasDeadline or lEvent.HasDetachedPendingLocked then
    begin
      try
        lEvent.PublishIntervalWakeLocked;
      except
        // Event is already committed to the registry; defer wake publication
        // to the next scheduler pass rather than failing after commit.
        MarkIntervalWakesDirty;
      end;
    end;
  finally
    lEvent.fLock.Release;
  end;
  MarkHeapDirty;
end;

function TmaxCron.Add(const aName: string): IMaxCronEvent;
var
  lNormalizedName: string;
begin
  lNormalizedName := NormalizeEventName(aName);
  Result := CreateDetachedEvent(lNormalizedName);
  fItemsLock.Acquire;
  try
    if IsShutdownRequested then
      raise Exception.Create('Scheduler is shut down');
    if (lNormalizedName <> '') and (FindIndexByNameLocked(lNormalizedName) >= 0) then
      raise Exception.CreateFmt('Event name "%s" already exists', [lNormalizedName]);
    RegisterEventLocked(Result);
  finally
    fItemsLock.Release;
  end;
end;

function MakeIntervalPlan(const aIntervalMs: Cardinal; const aMode: TmaxCronIntervalMode): string;
var
  lPlan: TCronIntervalPlan;
begin
  lPlan := Default(TCronIntervalPlan);
  lPlan.IntervalMs := aIntervalMs;
  lPlan.FixedDelay := aMode = TmaxCronIntervalMode.ivFixedDelay;
  Result := FormatCronIntervalPlan(lPlan);
end;

function TmaxCron.AddInterval(const aName: string; const aIntervalMs: Cardinal;
  const aMode: TmaxCronIntervalMode): IMaxCronEvent;
var
  lPlan: string;
begin
  lPlan := MakeIntervalPlan(aIntervalMs, aMode);
  Result := Add(aName);
  try
    Result.EventPlan := lPlan;
  except
    Delete(Result);
    raise;
  end;
end;

function TmaxCron.AddInterval(const aName: string; const aIntervalMs: Cardinal;
  const aOnScheduleEvent: TmaxCronNotifyEvent; const aMode: TmaxCronIntervalMode): IMaxCronEvent;
begin
  Result := Add(aName, MakeIntervalPlan(aIntervalMs, aMode), aOnScheduleEvent);
end;

function TmaxCron.AddInterval(const aName: string; const aIntervalMs: Cardinal;
  const aOnScheduleEvent: TmaxCronNotifyProc; const aMode: TmaxCronIntervalMode): IMaxCronEvent;
begin
  Result := Add(aName, MakeIntervalPlan(aIntervalMs, aMode), aOnScheduleEvent);
end;

procedure TmaxCron.AwaitRecoveryCommits;
var
  lSharedState: ICronSharedState;
begin
  if Supports(fSharedState, ICronSharedState, lSharedState) then
    lSharedState.AwaitRecoveryCommits(nil);
end;

procedure ReleaseRemovedEvent(const aRemoved: IMaxCronEvent);
var
  lEvent: TmaxCronEvent;
begin
  if TryGetCronEvent(aRemoved, lEvent) then lEvent.ReleasePendingDestroy;
end;

procedure TmaxCron.ClearLocked(out aRemoved: TArray<IMaxCronEvent>);
var
  lEvent: TmaxCronEvent;
  lEventItem: IMaxCronEvent;
  lCount: Integer;
begin
  SetLength(aRemoved, fItems.Count);
  lCount := 0;
  try
    while fItems.Count > 0 do
    begin
      lEventItem := fItems[0];
      aRemoved[lCount] := lEventItem;
      Inc(lCount);
      if TryGetCronEvent(lEventItem, lEvent) then lEvent.MarkPendingDestroy;
      RemoveEventIndexLocked(lEventItem);
      fPendingFree.Add(fItems.Extract(lEventItem));
    end;
    fItemsById.Clear;
    fItemsByName.Clear;
    MarkHeapDirty;
  finally
    SetLength(aRemoved, lCount);
  end;
end;

procedure TmaxCron.CompleteEventRemoval(const aRemoved: array of IMaxCronEvent);
var
  lError: TCronCleanupError;
  i: Integer;
begin
  lError := Default(TCronCleanupError);
  // Finish all cleanup before propagating the first exception. Explicit
  // handlers also keep a cleanup exception from masking an earlier one.
  for i := 0 to High(aRemoved) do
  begin
    try
      ReleaseRemovedEvent(aRemoved[i]);
    except
      lError.Capture;
    end;
  end;
  try
    FlushPendingFree;
  except
    lError.Capture;
  end;
  try
    AwaitRecoveryCommits;
  except
    lError.Capture;
  end;
  lError.RaiseIfAny;
end;

procedure TmaxCron.Clear;
var
  lRemoved: TArray<IMaxCronEvent>;
begin
  fItemsLock.Acquire;
  try
    ClearLocked(lRemoved);
  finally
    fItemsLock.Release;
    CompleteEventRemoval(lRemoved);
  end;
end;

constructor TmaxCron.Create;
begin
  Create(TmaxCronTimerBackend.ctAuto);
end;

constructor TCronSharedState.Create(const aOwner: TmaxCron);
begin
  inherited Create;
  fLock := TCriticalSection.Create;
  fOwner := aOwner;
  fInFlight := 0;
  fCallbackDepth := 0;
end;

destructor TCronSharedState.Destroy;
begin
  fLock.Free;
  inherited;
end;

function TCronSharedState.TryAcquireOwner(out aOwner: TmaxCron): Boolean;
begin
  fLock.Acquire;
  try
    if fOwner = nil then
    begin
      aOwner := nil;
      Exit(False);
    end;
    aOwner := fOwner;
    Inc(fInFlight);
    Result := True;
  finally
    fLock.Release;
  end;
end;

procedure TCronSharedState.ReleaseOwner;
begin
  fLock.Acquire;
  try
    if fInFlight > 0 then
      Dec(fInFlight);
  finally
    fLock.Release;
  end;
end;

procedure TCronSharedState.Detach;
begin
  fLock.Acquire;
  try
    fOwner := nil;
  finally
    fLock.Release;
  end;
end;

procedure TCronSharedState.Attach(const aOwner: TmaxCron);
begin
  fLock.Acquire;
  try
    fOwner := aOwner;
  finally
    fLock.Release;
  end;
end;

function TCronSharedState.IsAlive: Boolean;
begin
  fLock.Acquire;
  try
    Result := (fOwner <> nil);
  finally
    fLock.Release;
  end;
end;

function TCronSharedState.TryGetDefaultInvokeMode(out aInvokeMode: TmaxCronInvokeMode): Boolean;
var
  lOwner: TmaxCron;
begin
  aInvokeMode := TmaxCronInvokeMode.imMainThread;
  if not TryAcquireOwner(lOwner) then
    Exit(False);
  try
    lOwner.fDefaultsLock.Acquire;
    try
      aInvokeMode := lOwner.fDefaultInvokeMode;
    finally
      lOwner.fDefaultsLock.Release;
    end;
    Result := True;
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.TryGetDefaultDayMatchMode(out aDayMatchMode: TmaxCronDayMatchMode): Boolean;
var
  lOwner: TmaxCron;
begin
  aDayMatchMode := TmaxCronDayMatchMode.dmAnd;
  if not TryAcquireOwner(lOwner) then
    Exit(False);
  try
    lOwner.fDefaultsLock.Acquire;
    try
      aDayMatchMode := lOwner.fDefaultDayMatchMode;
    finally
      lOwner.fDefaultsLock.Release;
    end;
    Result := True;
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.UtcNowUs: Int64;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then Exit(CronPreciseUtcNowUs);
  try
    Result := lOwner.SchedulerUtcNowUs;
  finally
    ReleaseOwner;
  end;
end;


function TCronSharedState.TryGetMisfireDefaults(out aMisfirePolicy: TmaxCronMisfirePolicy;
  out aCatchUpLimit: Cardinal): Boolean;
var
  lOwner: TmaxCron;
begin
  aMisfirePolicy := TmaxCronMisfirePolicy.mpCatchUpAll;
  aCatchUpLimit := 1;
  if not TryAcquireOwner(lOwner) then
    Exit(False);
  try
    lOwner.fDefaultsLock.Acquire;
    try
      aMisfirePolicy := lOwner.fDefaultMisfirePolicy;
      aCatchUpLimit := lOwner.fDefaultMisfireCatchUpLimit;
    finally
      lOwner.fDefaultsLock.Release;
    end;
    Result := True;
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.CloseAdmission;
begin
  fLock.Acquire;
  try
    TInterlocked.Exchange(fAdmissionClosed, 1);
  finally
    fLock.Release;
  end;
end;

function TCronSharedState.IsAdmissionClosed: Boolean;
begin
  Result := TInterlocked.CompareExchange(fAdmissionClosed, 0, 0) <> 0;
end;

function TCronSharedState.TryEnterLive(out aOwnerPointer: Pointer): Boolean;
begin
  fLock.Acquire;
  try
    aOwnerPointer := Pointer(fOwner);
    if IsAdmissionClosed then
      Exit(False);
    TInterlocked.Increment(fLiveExecutions);
    Result := True;
  finally
    fLock.Release;
  end;
end;

procedure TCronSharedState.LeaveLive;
begin
  TInterlocked.Decrement(fLiveExecutions);
end;

function TCronSharedState.GetLiveCount: Integer;
begin
  Result := TInterlocked.CompareExchange(fLiveExecutions, 0, 0);
end;

procedure TCronSharedState.EnterRunning;
begin
  TInterlocked.Increment(fRunningExecutions);
end;

procedure TCronSharedState.LeaveRunning;
begin
  TInterlocked.Decrement(fRunningExecutions);
end;

function TCronSharedState.GetRunningCount: Integer;
begin
  Result := TInterlocked.CompareExchange(fRunningExecutions, 0, 0);
end;

procedure TCronSharedState.IncrementCallbackDepth;
begin
  TInterlocked.Increment(fCallbackDepth);
end;

procedure TCronSharedState.EnterRecoveryCommit;
begin
  TInterlocked.Increment(fRecoveryCommits);
end;

procedure TCronSharedState.LeaveRecoveryCommit;
begin
  TInterlocked.Decrement(fRecoveryCommits);
end;

procedure TCronSharedState.AwaitRecoveryCommits(const aEvent: IMaxCronEvent);
var
  lGate: TCronRecoveryGate;
begin
  if TInterlocked.CompareExchange(fRecoveryCommits, 0, 0) = 0 then Exit;
  // A re-entrant coordinator cannot wait for the recovery it is performing.
  lGate := TCronRecoveryGate(gMaxCronRecoveryGate);
  while lGate <> nil do
  begin
    if lGate.fEvent.fSharedState = (Self as ICronSharedState) then Exit;
    lGate := lGate.fPreviousGate;
  end;
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronAdmissionHook) then gMaxCronAdmissionHook(aEvent, cCronRecoveryDrainWaitForTests);
  {$ENDIF}
  while TInterlocked.CompareExchange(fRecoveryCommits, 0, 0) <> 0 do TThread.Sleep(1);
end;

function TCronSharedState.GetInFlightCount: Integer;
begin
  fLock.Acquire;
  try
    Result := fInFlight;
  finally
    fLock.Release;
  end;
end;

procedure TCronSharedState.DecrementCallbackDepth;
begin
  TInterlocked.Decrement(fCallbackDepth);
end;

function TCronSharedState.GetCallbackDepth: Integer;
begin
  Result := TInterlocked.CompareExchange(fCallbackDepth, 0, 0);
end;

procedure TCronSharedState.MarkHeapDirty;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    lOwner.MarkHeapDirty;
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.MarkIntervalWakesDirty;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    lOwner.MarkIntervalWakesDirty;
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.GetCronHostZoneRevision: Int64;
begin
  Result := TInterlocked.CompareExchange(fCronHostZoneRevision, 0, 0);
end;

function TCronSharedState.IncrementCronHostZoneRevision: Int64;
begin
  Result := TInterlocked.Increment(fCronHostZoneRevision);
end;

procedure TCronSharedState.PublishIntervalWake(const aEventId, aWakeUs: Int64; const aHasDeadline: Boolean);
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then Exit;
  try
    lOwner.SetIntervalWake(aEventId, aWakeUs, aHasDeadline);
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.KeepAsyncAlive(const aAsync: IInterface);
var
  lOwner: TmaxCron;
begin
  if aAsync = nil then
    Exit;
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    lOwner.KeepAsyncAlive(aAsync);
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.ReleaseAsyncAlive(const aAsync: IInterface);
var
  lOwner: TmaxCron;
begin
  if aAsync = nil then
    Exit;
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    lOwner.ReleaseAsyncAlive(aAsync);
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.FlushPendingFree;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    lOwner.FlushPendingFree;
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.ExecuteQueuedTick;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    try
      lOwner.DoTick;
    finally
      TInterlocked.Exchange(lOwner.fTickQueued, 0);
      lOwner.WakeTimer;
    end;
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.ResetTickQueued;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    TInterlocked.Exchange(lOwner.fTickQueued, 0);
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.ShouldUsePooledThreadDispatch: Boolean;
var
  lOwner: TmaxCron;
begin
  Result := False;
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    Result := lOwner.fUsePooledThreadDispatch;
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.HasDispatchLimits: Boolean;
var
  lOwner: TmaxCron;
begin
  Result := False;
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    Result := lOwner.HasDispatchLimits;
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.AcquireDispatchPermit(const aTimeoutMs: Cardinal; out aRateWindow: UInt64): Boolean;
var
  lOwner: TmaxCron;
begin
  Result := False;
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    Result := lOwner.TryAcquireDispatchPermit(aTimeoutMs, aRateWindow);
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.ReleaseDispatchPermit(const aRefundWindow: UInt64);
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then
    Exit;
  try
    lOwner.ReleaseDispatchPermit(aRefundWindow);
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.GetRunCoordination(out aGeneration: Int64): IMaxCronRunCoordinator;
var
  lOwner: TmaxCron;
  lSnapshot: ICronInterfaceReference;
begin
  aGeneration := -1;
  if not TryAcquireOwner(lOwner) then Exit(nil);
  try
    lSnapshot := ICronInterfaceReference(lOwner.SnapshotRunCoordinator(aGeneration));
  finally
    ReleaseOwner;
  end;
  if lSnapshot <> nil then Result := IMaxCronRunCoordinator(lSnapshot.GetValue)
  else Result := nil;
end;

function TCronSharedState.GetRunCoordinatorGeneration: Int64;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then Exit(-1);
  try
    Result := TInterlocked.Read(lOwner.fRunCoordinatorGeneration);
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.GetOnCoordinationError: TmaxCronCoordinationErrorProc;
var
  lOwner: TmaxCron;
  lSnapshot: TmaxCronCoordinationErrorProc;
begin
  if not TryAcquireOwner(lOwner) then Exit(nil);
  try
    lSnapshot := lOwner.OnCoordinationError;
  finally
    ReleaseOwner;
  end;
  Result := lSnapshot;
end;

function TCronSharedState.HasRunCoordinator: Boolean;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then Exit(False);
  try
    Result := TInterlocked.CompareExchange(lOwner.fHasRunCoordinator, 0, 0) <> 0;
  finally
    ReleaseOwner;
  end;
end;

procedure TCronSharedState.RequestSharedRecoveryCheck;
var
  lOwner: TmaxCron;
begin
  if not TryAcquireOwner(lOwner) then Exit;
  try
    lOwner.RequestSharedRecoveryCheck;
  finally
    ReleaseOwner;
  end;
end;

function TCronSharedState.IsShutdownRequested: Boolean;
begin
  Result := IsAdmissionClosed or not IsAlive;
end;

constructor TAsyncKeepAliveEntry.Create(const aSharedState: ICronSharedState);
begin
  inherited Create;
  fLock := TCriticalSection.Create;
  fSharedState := aSharedState;
  fAsync := nil;
  fDone := False;
end;

destructor TAsyncKeepAliveEntry.Destroy;
begin
  fLock.Free;
  inherited;
end;

procedure TAsyncKeepAliveEntry.AttachAsync(const aAsync: IInterface);
var
  lDone: Boolean;
  lPrevious: IInterface;
begin
  fLock.Acquire;
  try
    lDone := fDone;
    if not lDone then
    begin
      lPrevious := fAsync;
      fAsync := aAsync;
    end;
  finally
    fLock.Release;
  end;

  if lDone and (fSharedState <> nil) then fSharedState.ReleaseAsyncAlive(Self);
  lPrevious := nil;
end;

procedure TAsyncKeepAliveEntry.MarkDone;
var
  lPrevious: IInterface;
begin
  fLock.Acquire;
  try
    fDone := True;
    lPrevious := fAsync;
    fAsync := nil; // break the keep-alive cycle
  finally
    fLock.Release;
  end;

  if fSharedState <> nil then
    fSharedState.ReleaseAsyncAlive(Self);
  lPrevious := nil;
end;

constructor TmaxCron.Create(const aTimerBackend: TmaxCronTimerBackend);
var
  lIntValue: Integer;
begin
  inherited Create;

  fIntervalQueue := TCronDeadlineQueue.Create;
  fItems := TList<IMaxCronEvent>.Create;
  fItemsById := TDictionary<Int64, Integer>.Create;
  fItemsByName := TDictionary<string, Integer>.Create;
  fHeapItems := TList<TCronHeapEntry>.Create;
  fHeapIndexById := TDictionary<Int64, Integer>.Create;
  fAutoSwitchHistory := TQueue<UInt64>.Create;
  fAutoLock := TCriticalSection.Create;
  fWatchdogLock := TCriticalSection.Create;
  fGlobalDispatchLock := TCriticalSection.Create;
  fItemsLock := TCriticalSection.Create;
  {$IFDEF MAXCRON_TESTS}
  if gMaxCronFailCreatePointForTests = 1 then
    raise Exception.Create('Injected defaults lock allocation failure');
  {$ENDIF}
  fDefaultsLock := TCriticalSection.Create;
  {$IFDEF MAXCRON_TESTS}
  fWallMapHighUs := Low(Int64);
  if gMaxCronFailCreatePointForTests = 2 then
    raise Exception.Create('Injected pending free allocation failure');
  {$ENDIF}
  fPendingFree := TList<IMaxCronEvent>.Create;
  fNextId := 0;
  fTickDepth := 0;
  fDefaultInvokeMode := TmaxCronInvokeMode.imMainThread;
  fDefaultDayMatchMode := TmaxCronDayMatchMode.dmAnd;
  fDefaultDialect := cdMaxCron;
  fDefaultMisfirePolicy := TmaxCronMisfirePolicy.mpCatchUpAll;
  fDefaultMisfireCatchUpLimit := 1;
  fUsePooledThreadDispatch := CronSameTextAscii(Trim(CronGetEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL')), '1') or
    CronSameTextAscii(Trim(CronGetEnvironmentVariable('MAXCRON_THREAD_DISPATCH_POOL')), 'true');
  fGlobalMaxConcurrentCallbacks := 0;
  fGlobalMaxDispatchPerSecond := 0;
  fGlobalActiveCallbacks := 0;
  fGlobalRateWindowStartTick := 0;
  fGlobalRateWindowDispatches := 0;
  fShutdownRequested := 0;
  fAsyncLock := TCriticalSection.Create;
  fAsyncKeepAlive := TList<IInterface>.Create;
  {$IFDEF MAXCRON_TESTS}
  if gMaxCronFailCreatePointForTests = 3 then
    raise Exception.Create('Injected refresh event allocation failure');
  {$ENDIF}
  fCronHostZoneRefreshDone := TEvent.Create(nil, True, True, '');
  fTickQueued := 0;
  fHeapDirty := 0;
  fAutoEffectiveEngine := TSchedulerEngine.seScan;
  fAutoState := TAutoSchedulerState.asDisabled;
  fAutoMutationCounter := 0;
  fAutoMutationCursor := 0;
  fAutoEnterHold := 0;
  fAutoExitHold := 0;
  fAutoTrialTicksRemaining := 0;
  fAutoCooldownTicks := 0;
  fAutoTrialFailLevel := 0;
  fAutoTrialFailCooldownTicks := 0;
  fAutoSwitchBudgetHits := 0;
  fAutoControllerTick := 0;
  fAutoSwitchBudgetUntilTick := 0;
  fAutoSwitchCount := 0;
  fAutoEventCountEwma := 0;
  fAutoDueDensityEwma := 0;
  fAutoDirtyRateEwma := 0;
  fAutoScanTickUsEwma := 0;
  fAutoHeapTickUsEwma := 0;
  fAutoScanBaselineUs := 0;
  fAutoScanSampleTicks := 0;
  fAutoHeapSampleTicks := 0;
  fAutoTicksSinceSwitch := 0;
  fAutoSwitchBurstLevel := 0;
  fAutoLastSwitchReason := '';
  fAutoDiagLogTicksUntilEmit := 0;
  fTickEventsVisited := 0;
  fHeapRebuildCount := 0;
  fWatchdogTickLagMs := 0;
  fWatchdogTickLagUs := 0;
  fWatchdogLastTickElapsedUs := 0;
  fWatchdogMaxTickLagMs := 2500;
  fWatchdogMaxQueueDepth := 1;
  fWatchdogMaxInFlightCallbacks := 128;
  fWatchdogMaxSwitchChurn := 8;
  fWatchdogSwitchWindowTicks := 256;
  if TryReadAutoIntEnv('MAXCRON_GLOBAL_MAX_CONCURRENT', lIntValue) then
    fGlobalMaxConcurrentCallbacks := ClampAutoInt(lIntValue, 0, High(Integer));
  if TryReadAutoIntEnv('MAXCRON_GLOBAL_MAX_DISPATCH_PER_SECOND', lIntValue) then
    fGlobalMaxDispatchPerSecond := ClampAutoInt(lIntValue, 0, High(Integer));
  ConfigureWatchdogSettings;
  ConfigureSchedulerEngine;
  fSharedState := TCronSharedState.Create(Self);
  fPreferredTimerResolution := TCronWaitResolution.HighResolution;
  if CronSameTextAscii(CronGetEnvironmentVariable('MAXCRON_TIMER_RESOLUTION'), 'period') then
    fPreferredTimerResolution := TCronWaitResolution.TimerPeriod
  else if CronSameTextAscii(CronGetEnvironmentVariable('MAXCRON_TIMER_RESOLUTION'), 'default') then
    fPreferredTimerResolution := TCronWaitResolution.SystemDefault;
  CreateTimer(aTimerBackend);
end;

function TmaxCron.ClampAutoInt(const aValue, aMin, aMax: Integer): Integer;
begin
  if aValue < aMin then
    Exit(aMin);
  if aValue > aMax then
    Exit(aMax);
  Result := aValue;
end;

function TmaxCron.ClampAutoFloat(const aValue, aMin, aMax: Double): Double;
begin
  if aValue < aMin then
    Exit(aMin);
  if aValue > aMax then
    Exit(aMax);
  Result := aValue;
end;

function TmaxCron.TryReadAutoIntEnv(const aEnvName: string; out aValue: Integer): Boolean;
var
  lText: string;
  lParsed: Int64;
begin
  Result := False;
  lText := Trim(CronGetEnvironmentVariable(aEnvName));
  if lText = '' then
    Exit;

  if not CronTryStrToInt64(lText, lParsed) then
    Exit;
  if (lParsed < Low(Integer)) or (lParsed > High(Integer)) then
    Exit;

  aValue := Integer(lParsed);
  Result := True;
end;

function TmaxCron.TryReadAutoFloatEnv(const aEnvName: string; out aValue: Double): Boolean;
var
  lText: string;
  lParsed: Double;
begin
  Result := False;
  lText := Trim(CronGetEnvironmentVariable(aEnvName));
  if lText = '' then
    Exit;

  if not CronTryStrToFloatInvariant(lText, lParsed) then
    Exit;
  if IsNan(lParsed) or IsInfinite(lParsed) then
    Exit;

  aValue := lParsed;
  Result := True;
end;

procedure TmaxCron.ConfigureAutoControllerSettings;
const
  cDefaultEwmaAlpha = 0.125;
  cDefaultEnterMinEvents = 256;
  cDefaultExitMaxEvents = 160;
  cDefaultEnterMaxDueDensity = 0.25;
  cDefaultExitMinDueDensity = 0.60;
  cDefaultEnterMaxDirtyRate = 0.15;
  cDefaultExitMinDirtyRate = 0.40;
  cDefaultEnterHoldTicks = 3;
  cDefaultExitHoldTicks = 3;
  cDefaultTrialTicks = 32;
  cDefaultCooldownTicks = 128;
  cDefaultTrialFailCooldownBaseTicks = 16;
  cDefaultSwitchBudgetWindowTicks = 256;
  cDefaultSwitchBudgetMaxSwitches = 12;
  cDefaultSwitchBudgetCooldownTicks = 64;
  cDefaultPromoteRatio = 0.85;
  cDefaultDemoteRatio = 1.05;
  cDefaultDiagLogIntervalTicks = 0;

  cMinEnterEvents = 1;
  cMaxEnterEvents = 1000000;
  cMinExitEvents = 0;
  cMaxExitEvents = 1000000;
  cMinDueDensity = 0.0;
  cMaxDueDensity = 1.0;
  cMinDirtyRate = 0.0;
  cMaxDirtyRate = 1.0;
  cMinHoldTicks = 1;
  cMaxHoldTicks = 1024;
  cMinTrialTicks = 1;
  cMaxTrialTicks = 4096;
  cMinCooldownTicks = 0;
  cMaxCooldownTicks = 8192;
  cMinTrialFailCooldownBaseTicks = 0;
  cMaxTrialFailCooldownBaseTicks = 8192;
  cMinSwitchBudgetWindowTicks = 0;
  cMaxSwitchBudgetWindowTicks = 65536;
  cMinSwitchBudgetMaxSwitches = 0;
  cMaxSwitchBudgetMaxSwitches = 1024;
  cMinSwitchBudgetCooldownTicks = 0;
  cMaxSwitchBudgetCooldownTicks = 8192;
  cMinRatio = 0.25;
  cMaxRatio = 4.0;
  cMinRatioGap = 0.01;
  cMinDiagLogIntervalTicks = 0;
  cMaxDiagLogIntervalTicks = 1000000;
var
  lIntValue: Integer;
  lDoubleValue: Double;
begin
  fAutoConfig.EwmaAlpha := cDefaultEwmaAlpha;
  fAutoConfig.EnterMinEvents := cDefaultEnterMinEvents;
  fAutoConfig.ExitMaxEvents := cDefaultExitMaxEvents;
  fAutoConfig.EnterMaxDueDensity := cDefaultEnterMaxDueDensity;
  fAutoConfig.ExitMinDueDensity := cDefaultExitMinDueDensity;
  fAutoConfig.EnterMaxDirtyRate := cDefaultEnterMaxDirtyRate;
  fAutoConfig.ExitMinDirtyRate := cDefaultExitMinDirtyRate;
  fAutoConfig.EnterHoldTicks := cDefaultEnterHoldTicks;
  fAutoConfig.ExitHoldTicks := cDefaultExitHoldTicks;
  fAutoConfig.TrialTicks := cDefaultTrialTicks;
  fAutoConfig.CooldownTicks := cDefaultCooldownTicks;
  fAutoConfig.TrialFailCooldownBaseTicks := cDefaultTrialFailCooldownBaseTicks;
  fAutoConfig.SwitchBudgetWindowTicks := cDefaultSwitchBudgetWindowTicks;
  fAutoConfig.SwitchBudgetMaxSwitches := cDefaultSwitchBudgetMaxSwitches;
  fAutoConfig.SwitchBudgetCooldownTicks := cDefaultSwitchBudgetCooldownTicks;
  fAutoConfig.PromoteRatio := cDefaultPromoteRatio;
  fAutoConfig.DemoteRatio := cDefaultDemoteRatio;
  fAutoConfig.DiagLogIntervalTicks := cDefaultDiagLogIntervalTicks;

  if TryReadAutoIntEnv('MAXCRON_AUTO_ENTER_EVENTS', lIntValue) then
    fAutoConfig.EnterMinEvents := ClampAutoInt(lIntValue, cMinEnterEvents, cMaxEnterEvents);
  if TryReadAutoIntEnv('MAXCRON_AUTO_EXIT_EVENTS', lIntValue) then
    fAutoConfig.ExitMaxEvents := ClampAutoInt(lIntValue, cMinExitEvents, cMaxExitEvents);
  if TryReadAutoFloatEnv('MAXCRON_AUTO_ENTER_DUE_DENSITY', lDoubleValue) then
    fAutoConfig.EnterMaxDueDensity := ClampAutoFloat(lDoubleValue, cMinDueDensity, cMaxDueDensity);
  if TryReadAutoFloatEnv('MAXCRON_AUTO_EXIT_DUE_DENSITY', lDoubleValue) then
    fAutoConfig.ExitMinDueDensity := ClampAutoFloat(lDoubleValue, cMinDueDensity, cMaxDueDensity);
  if TryReadAutoFloatEnv('MAXCRON_AUTO_ENTER_DIRTY', lDoubleValue) then
    fAutoConfig.EnterMaxDirtyRate := ClampAutoFloat(lDoubleValue, cMinDirtyRate, cMaxDirtyRate);
  if TryReadAutoFloatEnv('MAXCRON_AUTO_EXIT_DIRTY', lDoubleValue) then
    fAutoConfig.ExitMinDirtyRate := ClampAutoFloat(lDoubleValue, cMinDirtyRate, cMaxDirtyRate);
  if TryReadAutoIntEnv('MAXCRON_AUTO_ENTER_HOLD', lIntValue) then
    fAutoConfig.EnterHoldTicks := ClampAutoInt(lIntValue, cMinHoldTicks, cMaxHoldTicks);
  if TryReadAutoIntEnv('MAXCRON_AUTO_EXIT_HOLD', lIntValue) then
    fAutoConfig.ExitHoldTicks := ClampAutoInt(lIntValue, cMinHoldTicks, cMaxHoldTicks);
  if TryReadAutoIntEnv('MAXCRON_AUTO_TRIAL_TICKS', lIntValue) then
    fAutoConfig.TrialTicks := ClampAutoInt(lIntValue, cMinTrialTicks, cMaxTrialTicks);
  if TryReadAutoIntEnv('MAXCRON_AUTO_COOLDOWN', lIntValue) then
    fAutoConfig.CooldownTicks := ClampAutoInt(lIntValue, cMinCooldownTicks, cMaxCooldownTicks);
  if TryReadAutoIntEnv('MAXCRON_AUTO_TRIAL_FAIL_COOLDOWN', lIntValue) then
    fAutoConfig.TrialFailCooldownBaseTicks :=
      ClampAutoInt(lIntValue, cMinTrialFailCooldownBaseTicks, cMaxTrialFailCooldownBaseTicks);
  if TryReadAutoIntEnv('MAXCRON_AUTO_SWITCH_BUDGET_WINDOW', lIntValue) then
    fAutoConfig.SwitchBudgetWindowTicks :=
      ClampAutoInt(lIntValue, cMinSwitchBudgetWindowTicks, cMaxSwitchBudgetWindowTicks);
  if TryReadAutoIntEnv('MAXCRON_AUTO_SWITCH_BUDGET_MAX', lIntValue) then
    fAutoConfig.SwitchBudgetMaxSwitches :=
      ClampAutoInt(lIntValue, cMinSwitchBudgetMaxSwitches, cMaxSwitchBudgetMaxSwitches);
  if TryReadAutoIntEnv('MAXCRON_AUTO_SWITCH_BUDGET_COOLDOWN', lIntValue) then
    fAutoConfig.SwitchBudgetCooldownTicks :=
      ClampAutoInt(lIntValue, cMinSwitchBudgetCooldownTicks, cMaxSwitchBudgetCooldownTicks);
  if TryReadAutoFloatEnv('MAXCRON_AUTO_PROMOTE_RATIO', lDoubleValue) then
    fAutoConfig.PromoteRatio := ClampAutoFloat(lDoubleValue, cMinRatio, cMaxRatio);
  if TryReadAutoFloatEnv('MAXCRON_AUTO_DEMOTE_RATIO', lDoubleValue) then
    fAutoConfig.DemoteRatio := ClampAutoFloat(lDoubleValue, cMinRatio, cMaxRatio);
  if TryReadAutoIntEnv('MAXCRON_AUTO_DIAG_LOG_INTERVAL', lIntValue) then
    fAutoConfig.DiagLogIntervalTicks := ClampAutoInt(lIntValue, cMinDiagLogIntervalTicks, cMaxDiagLogIntervalTicks);

  if fAutoConfig.ExitMaxEvents > fAutoConfig.EnterMinEvents then
    fAutoConfig.ExitMaxEvents := fAutoConfig.EnterMinEvents;
  if fAutoConfig.ExitMinDueDensity < fAutoConfig.EnterMaxDueDensity then
    fAutoConfig.ExitMinDueDensity := fAutoConfig.EnterMaxDueDensity;
  if fAutoConfig.ExitMinDirtyRate < fAutoConfig.EnterMaxDirtyRate then
    fAutoConfig.ExitMinDirtyRate := fAutoConfig.EnterMaxDirtyRate;
  if fAutoConfig.DemoteRatio <= fAutoConfig.PromoteRatio then
    fAutoConfig.DemoteRatio := ClampAutoFloat(fAutoConfig.PromoteRatio + cMinRatioGap, cMinRatio, cMaxRatio);
  if (fAutoConfig.SwitchBudgetWindowTicks > 0) and (fAutoConfig.SwitchBudgetMaxSwitches > 0) and
    (fAutoConfig.SwitchBudgetMaxSwitches > fAutoConfig.SwitchBudgetWindowTicks) then
    fAutoConfig.SwitchBudgetMaxSwitches := fAutoConfig.SwitchBudgetWindowTicks;
end;

procedure TmaxCron.ConfigureWatchdogSettings;
const
  cDefaultMaxTickLagMs = 2500;
  cDefaultMaxQueueDepth = 1;
  cDefaultMaxInFlightCallbacks = 128;
  cDefaultMaxSwitchChurn = 8;
  cDefaultSwitchWindowTicks = 256;
var
  lIntValue: Integer;
begin
  fWatchdogMaxTickLagMs := cDefaultMaxTickLagMs;
  fWatchdogMaxQueueDepth := cDefaultMaxQueueDepth;
  fWatchdogMaxInFlightCallbacks := cDefaultMaxInFlightCallbacks;
  fWatchdogMaxSwitchChurn := cDefaultMaxSwitchChurn;
  fWatchdogSwitchWindowTicks := cDefaultSwitchWindowTicks;

  if TryReadAutoIntEnv('MAXCRON_WATCHDOG_MAX_TICK_LAG_MS', lIntValue) then
    fWatchdogMaxTickLagMs := Cardinal(ClampAutoInt(lIntValue, 0, High(Integer)));
  if TryReadAutoIntEnv('MAXCRON_WATCHDOG_MAX_QUEUE_DEPTH', lIntValue) then
    fWatchdogMaxQueueDepth := ClampAutoInt(lIntValue, 0, High(Integer));
  if TryReadAutoIntEnv('MAXCRON_WATCHDOG_MAX_INFLIGHT', lIntValue) then
    fWatchdogMaxInFlightCallbacks := ClampAutoInt(lIntValue, 0, High(Integer));
  if TryReadAutoIntEnv('MAXCRON_WATCHDOG_MAX_SWITCH_CHURN', lIntValue) then
    fWatchdogMaxSwitchChurn := ClampAutoInt(lIntValue, 0, High(Integer));
  if TryReadAutoIntEnv('MAXCRON_WATCHDOG_SWITCH_WINDOW', lIntValue) then
    fWatchdogSwitchWindowTicks := ClampAutoInt(lIntValue, 1, High(Integer));
end;

procedure TmaxCron.ConfigureSchedulerEngine;
var
  lValue: string;
begin
  ConfigureAutoControllerSettings;

  lValue := CronLowerAscii(Trim(CronGetEnvironmentVariable('MAXCRON_ENGINE')));
  if lValue = 'heap' then
    fSchedulerEngine := TSchedulerEngine.seHeap
  else if lValue = 'shadow' then
    fSchedulerEngine := TSchedulerEngine.seShadow
  else if lValue = 'auto' then
    fSchedulerEngine := TSchedulerEngine.seAuto
  else
    fSchedulerEngine := TSchedulerEngine.seScan;

  fAutoLock.Acquire;
  try
    fAutoEffectiveEngine := TSchedulerEngine.seScan;
    fAutoState := TAutoSchedulerState.asDisabled;
    fAutoMutationCounter := 0;
    fAutoMutationCursor := 0;
    fAutoEnterHold := 0;
    fAutoExitHold := 0;
    fAutoTrialTicksRemaining := 0;
    fAutoCooldownTicks := 0;
    fAutoTrialFailLevel := 0;
    fAutoTrialFailCooldownTicks := 0;
    fAutoSwitchBudgetHits := 0;
    fAutoControllerTick := 0;
    fAutoSwitchBudgetUntilTick := 0;
    fAutoSwitchHistory.Clear;
    fAutoSwitchCount := 0;
    fAutoEventCountEwma := 0;
    fAutoDueDensityEwma := 0;
    fAutoDirtyRateEwma := 0;
    fAutoScanTickUsEwma := 0;
    fAutoHeapTickUsEwma := 0;
    fAutoScanBaselineUs := 0;
    fAutoScanSampleTicks := 0;
    fAutoHeapSampleTicks := 0;
    fAutoTicksSinceSwitch := 0;
    fAutoSwitchBurstLevel := 0;
    fAutoLastSwitchReason := '';
    if fAutoConfig.DiagLogIntervalTicks > 0 then
      fAutoDiagLogTicksUntilEmit := fAutoConfig.DiagLogIntervalTicks
    else
      fAutoDiagLogTicksUntilEmit := 0;
    if fSchedulerEngine = TSchedulerEngine.seAuto then
      fAutoState := TAutoSchedulerState.asScanStable;
  finally
    fAutoLock.Release;
  end;

  if fSchedulerEngine = TSchedulerEngine.seScan then
    fHeapDirty := 0
  else
    fHeapDirty := 1;
end;

function TmaxCron.SchedulerEngineToText(const aEngine: TSchedulerEngine): string;
begin
  case aEngine of
    TSchedulerEngine.seHeap:
      Result := 'heap';
    TSchedulerEngine.seShadow:
      Result := 'shadow';
    TSchedulerEngine.seAuto:
      Result := 'auto';
  else
    Result := 'scan';
  end;
end;

function TmaxCron.AutoStateToText(const aState: TAutoSchedulerState): string;
begin
  case aState of
    TAutoSchedulerState.asScanStable:
      Result := 'scan-stable';
    TAutoSchedulerState.asHeapTrial:
      Result := 'heap-trial';
    TAutoSchedulerState.asHeapStable:
      Result := 'heap-stable';
  else
    Result := 'disabled';
  end;
end;

function TmaxCron.UpdateEwma(const aCurrent, aSample, aAlpha: Double): Double;
begin
  if aCurrent <= 0 then
    Exit(aSample);
  Result := (aCurrent * (1.0 - aAlpha)) + (aSample * aAlpha);
end;

function TmaxCron.IsShutdownRequested: Boolean;
begin
  Result := TInterlocked.CompareExchange(fShutdownRequested, 0, 0) <> 0;
end;

function TmaxCron.HasDispatchLimits: Boolean;
begin
  Result := (fGlobalMaxConcurrentCallbacks > 0) or (fGlobalMaxDispatchPerSecond > 0);
end;

function TmaxCron.TryAcquireDispatchPermit(const aTimeoutMs: Cardinal; out aRateWindow: UInt64): Boolean;
var
  lStartTick: UInt64;
  lNowTick: UInt64;
  lElapsedTick: UInt64;
  lRemainingTick: UInt64;
  lWindowElapsed: UInt64;
  lWaitMs: Cardinal;
begin
  aRateWindow := 0;
  Result := False;
  if IsShutdownRequested then
    Exit;

  lStartTick := TThread.GetTickCount64;
  while True do
  begin
    if IsShutdownRequested then
      Exit(False);

    fGlobalDispatchLock.Acquire;
    try
      lNowTick := TThread.GetTickCount64;
      if fGlobalMaxDispatchPerSecond > 0 then
      begin
        lWindowElapsed := lNowTick - fGlobalRateWindowStartTick;
        if (fGlobalRateWindowStartTick = 0) or (lWindowElapsed >= 1000) then
        begin
          Inc(fGlobalRateWindowGeneration);
          fGlobalRateWindowStartTick := lNowTick;
          fGlobalRateWindowDispatches := 0;
        end;
      end;

      if (fGlobalMaxConcurrentCallbacks > 0) and
        (fGlobalActiveCallbacks >= fGlobalMaxConcurrentCallbacks) then
        lWaitMs := 1
      else if (fGlobalMaxDispatchPerSecond > 0) and
        (fGlobalRateWindowDispatches >= fGlobalMaxDispatchPerSecond) then
      begin
        lWaitMs := Cardinal(1000 - (lNowTick - fGlobalRateWindowStartTick));
      end else
        lWaitMs := 0;

      if lWaitMs = 0 then
      begin
        Inc(fGlobalActiveCallbacks);
        if fGlobalMaxDispatchPerSecond > 0 then
        begin
          Inc(fGlobalRateWindowDispatches);
          aRateWindow := fGlobalRateWindowGeneration;
        end;
        Exit(True);
      end;
    finally
      fGlobalDispatchLock.Release;
    end;

    {$IFDEF MAXCRON_TESTS}
    if Assigned(gMaxCronAdmissionHook) then gMaxCronAdmissionHook(nil, cCronPermitWaitForTests);
    {$ENDIF}
    if aTimeoutMs <> High(Cardinal) then
    begin
      lNowTick := TThread.GetTickCount64;
      lElapsedTick := lNowTick - lStartTick;
      if lElapsedTick >= UInt64(aTimeoutMs) then
        Exit(False);
      lRemainingTick := UInt64(aTimeoutMs) - lElapsedTick;
      if UInt64(lWaitMs) > lRemainingTick then
        lWaitMs := Cardinal(lRemainingTick);
    end;

    if lWaitMs = 0 then
      lWaitMs := 1;
    TThread.Sleep(lWaitMs);
  end;
end;

procedure TmaxCron.ReleaseDispatchPermit(const aRefundWindow: UInt64);
begin
  fGlobalDispatchLock.Acquire;
  try
    if fGlobalActiveCallbacks > 0 then
      Dec(fGlobalActiveCallbacks);
    // A reset or rollover owns a fresh counter, even within the same clock tick.
    if (aRefundWindow <> 0) and (aRefundWindow = fGlobalRateWindowGeneration) then
      Dec(fGlobalRateWindowDispatches);
  finally
    fGlobalDispatchLock.Release;
  end;
end;

function TmaxCron.GetWatchdogSwitchChurn: Integer;
var
  lWindowTicks: Integer;
begin
  Result := 0;
  if fSchedulerEngine <> TSchedulerEngine.seAuto then
    Exit;

  lWindowTicks := fWatchdogSwitchWindowTicks;
  if lWindowTicks < 1 then
    lWindowTicks := 1;

  fAutoLock.Acquire;
  try
    PruneAutoSwitchHistoryLocked(fAutoControllerTick, lWindowTicks);
    Result := fAutoSwitchHistory.Count;
  finally
    fAutoLock.Release;
  end;
end;

procedure TmaxCron.UpdateWatchdogAfterTick(const aTickUs, aWallUs: TCronInstantUs;
  const aElapsedMicroseconds: Int64);
var
  lLagUs, lLagMs, lElapsedUs: Int64;
begin
  lLagUs := 0;
  if aTickUs < aWallUs then
    lLagUs := aWallUs - aTickUs;
  lLagMs := (lLagUs + 500) div cCronUsPerMs;
  if lLagMs > High(Cardinal) then
    lLagMs := High(Cardinal);
  lElapsedUs := aElapsedMicroseconds;
  if lElapsedUs < 0 then
    lElapsedUs := 0;
  fWatchdogLock.Acquire;
  try
    fWatchdogTickLagMs := Cardinal(lLagMs);
    fWatchdogTickLagUs := lLagUs;
    fWatchdogLastTickElapsedUs := lElapsedUs;
  finally
    fWatchdogLock.Release;
  end;
end;

procedure TmaxCron.PruneAutoSwitchHistoryLocked(const aCurrentTick: UInt64; const aWindowTicks: Integer);
var
  lCutoffTick: UInt64;
begin
  if aWindowTicks <= 0 then
  begin
    fAutoSwitchHistory.Clear;
    Exit;
  end;

  if aCurrentTick > UInt64(aWindowTicks) then
    lCutoffTick := aCurrentTick - UInt64(aWindowTicks)
  else
    lCutoffTick := 0;

  while fAutoSwitchHistory.Count > 0 do
    if fAutoSwitchHistory.Peek < lCutoffTick then
      fAutoSwitchHistory.Dequeue
    else
      Break;
end;

function TmaxCron.IsAutoSwitchBudgetExceededLocked(const aCurrentTick: UInt64; const aWindowTicks,
  aMaxSwitches: Integer): Boolean;
begin
  if (aWindowTicks <= 0) or (aMaxSwitches <= 0) then
    Exit(False);

  PruneAutoSwitchHistoryLocked(aCurrentTick, aWindowTicks);
  Result := (fAutoSwitchHistory.Count >= aMaxSwitches);
end;

function TmaxCron.GetAutoSwitchBudgetCooldownTicksLocked(const aCurrentTick: UInt64): Integer;
var
  lRemainingTicks: UInt64;
begin
  if fAutoSwitchBudgetUntilTick <= aCurrentTick then
    Exit(0);

  lRemainingTicks := fAutoSwitchBudgetUntilTick - aCurrentTick;
  if lRemainingTicks > UInt64(High(Integer)) then
    Exit(High(Integer));
  Result := Integer(lRemainingTicks);
end;

procedure TmaxCron.ApplyAutoTrialFailureBackoff(const aBaseCooldownTicks: Integer);
const
  cAutoMaxTrialFailureLevel = 6;
  cAutoMaxBackoffCooldown = 8192;
var
  lCooldownTicks: Int64;
begin
  if aBaseCooldownTicks <= 0 then
    Exit;

  if fAutoTrialFailLevel < cAutoMaxTrialFailureLevel then
    Inc(fAutoTrialFailLevel);

  lCooldownTicks := aBaseCooldownTicks;
  if fAutoTrialFailLevel > 1 then
    lCooldownTicks := lCooldownTicks shl (fAutoTrialFailLevel - 1);
  if lCooldownTicks > cAutoMaxBackoffCooldown then
    lCooldownTicks := cAutoMaxBackoffCooldown;

  if fAutoTrialFailCooldownTicks < lCooldownTicks then
    fAutoTrialFailCooldownTicks := Integer(lCooldownTicks);
end;

procedure TmaxCron.SwitchAutoEffectiveEngine(const aEngine: TSchedulerEngine; const aReason: string);
const
  cAutoMaxSwitchBurstLevel = 4;
  cAutoMaxBackoffCooldown = 8192;
var
  lBaseCooldown: Integer;
  lCooldownTicks: Integer;
  lFastSwitchThreshold: Integer;
begin
  if aEngine = TSchedulerEngine.seAuto then
    Exit;
  if fAutoEffectiveEngine = aEngine then
    Exit;

  lBaseCooldown := fAutoConfig.CooldownTicks;
  if lBaseCooldown < 0 then
    lBaseCooldown := 0;

  lFastSwitchThreshold := lBaseCooldown;
  if lFastSwitchThreshold < 8 then
    lFastSwitchThreshold := 8;

  if fAutoTicksSinceSwitch <= lFastSwitchThreshold then
    fAutoSwitchBurstLevel := ClampAutoInt(fAutoSwitchBurstLevel + 1, 0, cAutoMaxSwitchBurstLevel)
  else
    fAutoSwitchBurstLevel := 0;

  fAutoEffectiveEngine := aEngine;
  if fAutoConfig.SwitchBudgetWindowTicks > 0 then
  begin
    PruneAutoSwitchHistoryLocked(fAutoControllerTick, fAutoConfig.SwitchBudgetWindowTicks);
    fAutoSwitchHistory.Enqueue(fAutoControllerTick);
  end else
    fAutoSwitchHistory.Clear;
  Inc(fAutoSwitchCount);
  if aReason <> '' then
    fAutoLastSwitchReason := aReason
  else
    fAutoLastSwitchReason := 'unspecified';
  lCooldownTicks := lBaseCooldown * (1 + fAutoSwitchBurstLevel);
  fAutoCooldownTicks := ClampAutoInt(lCooldownTicks, 0, cAutoMaxBackoffCooldown);
  fAutoTicksSinceSwitch := 0;
  if aEngine = TSchedulerEngine.seHeap then
    fAutoHeapSampleTicks := 0
  else
    fAutoScanSampleTicks := 0;
  if aEngine = TSchedulerEngine.seHeap then
    TInterlocked.Exchange(fHeapDirty, 1);
end;

procedure TmaxCron.EvaluateAutoController(const aEngineUsed: TSchedulerEngine; const aEventCount, aDueCount: Integer;
  const aElapsedMicroseconds: Int64);
const
  cAutoMinPerfSamples = 8;
  cAutoDirtyDensityScale = 128.0;
  cAutoDiagLogFormat =
    'maxCron auto diag engineUsed=%s effective=%s state=%s events=%s due=%s dueEwma=%s dirtyEwma=%s scanUs=%s ' +
    'heapUs=%s baselineUs=%s switches=%s cooldown=%s trialFailLevel=%s trialFailCooldown=%s budgetHits=%s ' +
    'budgetCooldown=%s budgetRecent=%s burst=%s reason=%s';
var
  lConfig: TAutoControllerConfig;
  lBudgetUntilTick: UInt64;
  lDueDensitySample: Double;
  lDirtySample: Double;
  lEnterCandidate: Boolean;
  lExitCandidate: Boolean;
  lHasPerfSignal: Boolean;
  lLogLine: string;
  lMinPerfSamples: Integer;
  lMutationDelta: Int64;
  lMutationNow: Int64;
  lPromoteHeap: Boolean;
  lFastPromoteCandidate: Boolean;
  lSwitchBudgetBlocked: Boolean;
  lSwitchBudgetCooldownTicks: Integer;
  lSwitchBudgetEnabled: Boolean;
  lSwitchBudgetExceeded: Boolean;
begin
  if fSchedulerEngine <> TSchedulerEngine.seAuto then
    Exit;

  fAutoLock.Acquire;
  try
    lConfig := fAutoConfig;
    if fAutoControllerTick < High(UInt64) then
      Inc(fAutoControllerTick);
    PruneAutoSwitchHistoryLocked(fAutoControllerTick, lConfig.SwitchBudgetWindowTicks);
    lSwitchBudgetEnabled :=
      (lConfig.SwitchBudgetWindowTicks > 0) and
      (lConfig.SwitchBudgetMaxSwitches > 0) and
      (lConfig.SwitchBudgetCooldownTicks > 0);
    lMinPerfSamples := cAutoMinPerfSamples;
    if lConfig.TrialTicks < lMinPerfSamples then
      lMinPerfSamples := ClampAutoInt(lConfig.TrialTicks, 1, cAutoMinPerfSamples);
    if fAutoTicksSinceSwitch < High(Integer) then
      Inc(fAutoTicksSinceSwitch);

    if aEngineUsed = TSchedulerEngine.seScan then
    begin
      fAutoScanTickUsEwma := UpdateEwma(fAutoScanTickUsEwma, aElapsedMicroseconds, lConfig.EwmaAlpha);
      fAutoScanBaselineUs := UpdateEwma(fAutoScanBaselineUs, aElapsedMicroseconds, lConfig.EwmaAlpha);
      if fAutoScanSampleTicks < High(Integer) then
        Inc(fAutoScanSampleTicks);
    end else if aEngineUsed = TSchedulerEngine.seHeap then
    begin
      fAutoHeapTickUsEwma := UpdateEwma(fAutoHeapTickUsEwma, aElapsedMicroseconds, lConfig.EwmaAlpha);
      if fAutoHeapSampleTicks < High(Integer) then
        Inc(fAutoHeapSampleTicks);
    end;

    lMutationNow := TInterlocked.Read(fAutoMutationCounter);
    lMutationDelta := lMutationNow - fAutoMutationCursor;
    if lMutationDelta < 0 then
      lMutationDelta := 0;
    fAutoMutationCursor := lMutationNow;

    lDirtySample := 0.0;
    if aEventCount > 0 then
      lDirtySample := ClampAutoFloat((Double(lMutationDelta) / aEventCount) * cAutoDirtyDensityScale, 0.0, 1.0)
    else if lMutationDelta > 0 then
      lDirtySample := 1.0;
    lDueDensitySample := 0.0;
    if aEventCount > 0 then
      lDueDensitySample := ClampAutoFloat(aDueCount / aEventCount, 0.0, 1.0);

    fAutoEventCountEwma := UpdateEwma(fAutoEventCountEwma, aEventCount, lConfig.EwmaAlpha);
    fAutoDueDensityEwma := UpdateEwma(fAutoDueDensityEwma, lDueDensitySample, lConfig.EwmaAlpha);
    fAutoDirtyRateEwma := UpdateEwma(fAutoDirtyRateEwma, lDirtySample, lConfig.EwmaAlpha);

    if fAutoCooldownTicks > 0 then
      Dec(fAutoCooldownTicks);
    if fAutoTrialFailCooldownTicks > 0 then
      Dec(fAutoTrialFailCooldownTicks);
    lSwitchBudgetCooldownTicks := GetAutoSwitchBudgetCooldownTicksLocked(fAutoControllerTick);
    lSwitchBudgetBlocked := lSwitchBudgetEnabled and (lSwitchBudgetCooldownTicks > 0);

    if lConfig.DiagLogIntervalTicks > 0 then
    begin
      if fAutoDiagLogTicksUntilEmit <= 0 then
        fAutoDiagLogTicksUntilEmit := lConfig.DiagLogIntervalTicks;
      Dec(fAutoDiagLogTicksUntilEmit);
      if fAutoDiagLogTicksUntilEmit = 0 then
      begin
        lLogLine := Format(cAutoDiagLogFormat,
          [
            SchedulerEngineToText(aEngineUsed),
            SchedulerEngineToText(fAutoEffectiveEngine),
            AutoStateToText(fAutoState),
            CronIntToStr(aEventCount),
            CronIntToStr(aDueCount),
            FloatToStrF(fAutoDueDensityEwma, ffFixed, 18, 6, TFormatSettings.Invariant),
            FloatToStrF(fAutoDirtyRateEwma, ffFixed, 18, 6, TFormatSettings.Invariant),
            FloatToStrF(fAutoScanTickUsEwma, ffFixed, 18, 2, TFormatSettings.Invariant),
            FloatToStrF(fAutoHeapTickUsEwma, ffFixed, 18, 2, TFormatSettings.Invariant),
            FloatToStrF(fAutoScanBaselineUs, ffFixed, 18, 2, TFormatSettings.Invariant),
            CronIntToStr(Int64(fAutoSwitchCount)),
            CronIntToStr(fAutoCooldownTicks),
            CronIntToStr(fAutoTrialFailLevel),
            CronIntToStr(fAutoTrialFailCooldownTicks),
            CronIntToStr(fAutoSwitchBudgetHits),
            CronIntToStr(lSwitchBudgetCooldownTicks),
            CronIntToStr(fAutoSwitchHistory.Count),
            CronIntToStr(fAutoSwitchBurstLevel),
            fAutoLastSwitchReason
          ]);
        CronDebugOutput(lLogLine);
        fAutoDiagLogTicksUntilEmit := lConfig.DiagLogIntervalTicks;
      end;
    end else
      fAutoDiagLogTicksUntilEmit := 0;

    case fAutoState of
      TAutoSchedulerState.asScanStable:
        begin
          lEnterCandidate :=
            (fAutoEventCountEwma >= lConfig.EnterMinEvents) and
            (fAutoDueDensityEwma <= lConfig.EnterMaxDueDensity) and
            (fAutoDirtyRateEwma <= lConfig.EnterMaxDirtyRate) and
            (fAutoCooldownTicks = 0) and
            (not lSwitchBudgetBlocked) and
            (fAutoTrialFailCooldownTicks = 0);

          if lEnterCandidate then
            Inc(fAutoEnterHold)
          else
            fAutoEnterHold := 0;

          if fAutoEnterHold >= lConfig.EnterHoldTicks then
          begin
            lSwitchBudgetExceeded := lSwitchBudgetEnabled and
              IsAutoSwitchBudgetExceededLocked(fAutoControllerTick, lConfig.SwitchBudgetWindowTicks,
              lConfig.SwitchBudgetMaxSwitches);
            if lSwitchBudgetExceeded then
            begin
              if fAutoSwitchBudgetHits < High(Integer) then
                Inc(fAutoSwitchBudgetHits);
              lBudgetUntilTick := fAutoControllerTick + UInt64(lConfig.SwitchBudgetCooldownTicks);
              if lBudgetUntilTick > fAutoSwitchBudgetUntilTick then
                fAutoSwitchBudgetUntilTick := lBudgetUntilTick;
              fAutoEnterHold := 0;
            end else begin
              fAutoEnterHold := 0;
              fAutoExitHold := 0;
              lFastPromoteCandidate :=
                (fAutoEventCountEwma >= (lConfig.EnterMinEvents * 2.0)) and
                (fAutoDueDensityEwma <= (lConfig.EnterMaxDueDensity * 0.5)) and
                (fAutoDirtyRateEwma <= (lConfig.EnterMaxDirtyRate * 0.5)) and
                (fAutoScanSampleTicks >= lMinPerfSamples);

              if lFastPromoteCandidate then
              begin
                fAutoTrialTicksRemaining := 0;
                fAutoHeapTickUsEwma := 0;
                fAutoState := TAutoSchedulerState.asHeapStable;
                fAutoTrialFailLevel := 0;
                fAutoTrialFailCooldownTicks := 0;
                SwitchAutoEffectiveEngine(TSchedulerEngine.seHeap, 'scan-fast-promote');
              end else begin
                fAutoTrialTicksRemaining := lConfig.TrialTicks;
                fAutoHeapTickUsEwma := 0;
                fAutoState := TAutoSchedulerState.asHeapTrial;
                SwitchAutoEffectiveEngine(TSchedulerEngine.seHeap, 'scan-enter-trial');
              end;
            end;
          end;
        end;

      TAutoSchedulerState.asHeapTrial:
        begin
          lExitCandidate :=
            (fAutoEventCountEwma <= lConfig.ExitMaxEvents) or
            (fAutoDueDensityEwma >= lConfig.ExitMinDueDensity) or
            (fAutoDirtyRateEwma >= lConfig.ExitMinDirtyRate);

          if lExitCandidate then
          begin
            ApplyAutoTrialFailureBackoff(lConfig.TrialFailCooldownBaseTicks);
            fAutoEnterHold := 0;
            fAutoExitHold := 0;
            fAutoTrialTicksRemaining := 0;
            fAutoState := TAutoSchedulerState.asScanStable;
            if fAutoDueDensityEwma >= lConfig.ExitMinDueDensity then
              SwitchAutoEffectiveEngine(TSchedulerEngine.seScan, 'heap-trial-exit-density')
            else
              SwitchAutoEffectiveEngine(TSchedulerEngine.seScan, 'heap-trial-exit-churn');
            Exit;
          end;

          if fAutoTrialTicksRemaining > 0 then
            Dec(fAutoTrialTicksRemaining);

          if fAutoTrialTicksRemaining = 0 then
          begin
            lHasPerfSignal := (fAutoScanSampleTicks >= lMinPerfSamples) and
              (fAutoHeapSampleTicks >= lMinPerfSamples);
            lPromoteHeap :=
              lHasPerfSignal and
              (fAutoScanBaselineUs > 0) and
              (fAutoHeapTickUsEwma > 0) and
              (fAutoHeapTickUsEwma <= (fAutoScanBaselineUs * lConfig.PromoteRatio));

            if lPromoteHeap then
            begin
              fAutoState := TAutoSchedulerState.asHeapStable;
              fAutoExitHold := 0;
              fAutoTrialFailLevel := 0;
              fAutoTrialFailCooldownTicks := 0;
            end else begin
              ApplyAutoTrialFailureBackoff(lConfig.TrialFailCooldownBaseTicks);
              fAutoState := TAutoSchedulerState.asScanStable;
              SwitchAutoEffectiveEngine(TSchedulerEngine.seScan, 'heap-trial-fallback-perf');
            end;
          end;
        end;

      TAutoSchedulerState.asHeapStable:
        begin
          lHasPerfSignal := (fAutoScanSampleTicks >= lMinPerfSamples) and
            (fAutoHeapSampleTicks >= lMinPerfSamples);
          lExitCandidate :=
            (fAutoEventCountEwma <= lConfig.ExitMaxEvents) or
            (fAutoDueDensityEwma >= lConfig.ExitMinDueDensity) or
            (fAutoDirtyRateEwma >= lConfig.ExitMinDirtyRate) or
            (lHasPerfSignal and (fAutoScanBaselineUs > 0) and
            (fAutoHeapTickUsEwma > (fAutoScanBaselineUs * lConfig.DemoteRatio)));

          if lExitCandidate then
            Inc(fAutoExitHold)
          else
            fAutoExitHold := 0;

          if fAutoExitHold >= lConfig.ExitHoldTicks then
          begin
            fAutoExitHold := 0;
            fAutoState := TAutoSchedulerState.asScanStable;
            if fAutoDueDensityEwma >= lConfig.ExitMinDueDensity then
              SwitchAutoEffectiveEngine(TSchedulerEngine.seScan, 'heap-stable-exit-density')
            else
              SwitchAutoEffectiveEngine(TSchedulerEngine.seScan, 'heap-stable-exit');
          end;
        end;
    else
      fAutoState := TAutoSchedulerState.asScanStable;
    end;

    if (aEngineUsed = TSchedulerEngine.seScan) and (fAutoEffectiveEngine = TSchedulerEngine.seHeap) then
      TInterlocked.Exchange(fHeapDirty, 1);
  finally
    fAutoLock.Release;
  end;
end;

procedure TmaxCron.SetDefaultInvokeMode(const aValue: TmaxCronInvokeMode);
var
  lMode: TmaxCronInvokeMode;
begin
  if aValue = TmaxCronInvokeMode.imDefault then
    lMode := TmaxCronInvokeMode.imMainThread
  else
    lMode := aValue;

  fDefaultsLock.Acquire;
  try
    fDefaultInvokeMode := lMode;
  finally
    fDefaultsLock.Release;
  end;
end;

procedure TmaxCron.SetDefaultDayMatchMode(const Value: TmaxCronDayMatchMode);
var
  lItem: IMaxCronEvent;
  lEvent: TmaxCronEvent;
  lMode: TmaxCronDayMatchMode;
begin
  if Value = TmaxCronDayMatchMode.dmDefault then
    lMode := TmaxCronDayMatchMode.dmAnd
  else
    lMode := Value;

  fDefaultsLock.Acquire;
  try
    fDefaultDayMatchMode := lMode;
  finally
    fDefaultsLock.Release;
  end;

  // Updating an inherited mode can bootstrap a cron schedule. Retain the
  // events while applying the current default outside the registry lock.
  for lItem in Snapshot do
    if TryGetCronEvent(lItem, lEvent) then
      lEvent.ApplyDayMatchMode(TMaxCronDayMatchMode.dmDefault, True);
end;

procedure TmaxCron.SetDefaultDialect(const Value: TmaxCronDialect);
begin
  fDefaultsLock.Acquire;
  try
    fDefaultDialect := Value;
  finally
    fDefaultsLock.Release;
  end;
end;

procedure TmaxCron.SetDefaultMisfirePolicy(const aValue: TmaxCronMisfirePolicy);
var
  lPolicy: TmaxCronMisfirePolicy;
begin
  if aValue = TmaxCronMisfirePolicy.mpDefault then
    lPolicy := TmaxCronMisfirePolicy.mpCatchUpAll
  else
    lPolicy := aValue;

  fDefaultsLock.Acquire;
  try
    fDefaultMisfirePolicy := lPolicy;
  finally
    fDefaultsLock.Release;
  end;
end;

procedure TmaxCron.SetDefaultMisfireCatchUpLimit(const Value: Cardinal);
var
  lLimit: Cardinal;
begin
  if Value = 0 then
    lLimit := 1
  else
    lLimit := Value;

  fDefaultsLock.Acquire;
  try
    fDefaultMisfireCatchUpLimit := lLimit;
  finally
    fDefaultsLock.Release;
  end;
end;

function TmaxCron.GetRunCoordinator: IMaxCronRunCoordinator;
var
  lGeneration: Int64;
begin
  Result := GetRunCoordination(lGeneration);
end;

function TmaxCron.SnapshotRunCoordinator(out aGeneration: Int64): IInterface;
var
  lSnapshot: IInterface;
begin
  fDefaultsLock.Acquire;
  try
    lSnapshot := fRunCoordinator;
    aGeneration := TInterlocked.Read(fRunCoordinatorGeneration);
  finally
    fDefaultsLock.Release;
  end;
  Result := lSnapshot;
end;

function TmaxCron.GetRunCoordination(out aGeneration: Int64): IMaxCronRunCoordinator;
var
  lSnapshot: ICronInterfaceReference;
begin
  lSnapshot := ICronInterfaceReference(SnapshotRunCoordinator(aGeneration));
  if lSnapshot <> nil then Result := IMaxCronRunCoordinator(lSnapshot.GetValue)
  else Result := nil;
end;

procedure TmaxCron.SetRunCoordinator(const aCoordinator: IMaxCronRunCoordinator);
var
  lPrevious: IInterface;
  lIncoming: ICronInterfaceReference;
  lIdentity: Pointer;
begin
  if aCoordinator <> nil then lIncoming := TCronInterfaceReference.Create(aCoordinator);
  fDefaultsLock.Acquire;
  try
    if TInterlocked.CompareExchange(fDestroying, 0, 0) <> 0 then Exit;
    lIdentity := nil;
    if fRunCoordinator <> nil then lIdentity := ICronInterfaceReference(fRunCoordinator).Identity;
    if lIdentity <> Pointer(aCoordinator) then
    begin
      // Retain the former coordinator until its in-flight writes have left.
      lPrevious := fRunCoordinator;
      TInterlocked.Increment(fRunCoordinatorGeneration);
      fRunCoordinator := lIncoming;
      TInterlocked.Exchange(fHasRunCoordinator, Ord(lIncoming <> nil));
      RequestSharedRecoveryCheck;
    end;
  finally
    fDefaultsLock.Release;
  end;
  AwaitRecoveryCommits;
  Finalize(lPrevious);
end;

function TmaxCron.GetOnCoordinationError: TmaxCronCoordinationErrorProc;
var
  lSnapshot: TmaxCronCoordinationErrorProc;
begin
  fDefaultsLock.Acquire;
  try
    lSnapshot := fOnCoordinationError;
  finally
    fDefaultsLock.Release;
  end;
  Result := lSnapshot;
end;

procedure TmaxCron.SetOnCoordinationError(const aProc: TmaxCronCoordinationErrorProc);
var
  lPrevious: TmaxCronCoordinationErrorProc;
  lIncoming: TmaxCronCoordinationErrorProc;
begin
  lIncoming := aProc;
  fDefaultsLock.Acquire;
  try
    if TInterlocked.CompareExchange(fDestroying, 0, 0) <> 0 then Exit;
    lPrevious := fOnCoordinationError;
    fOnCoordinationError := lIncoming;
  finally
    fDefaultsLock.Release;
  end;
  lPrevious := nil;
end;

function TmaxCron.GetScheduleStore: IMaxCronScheduleStore;
var
  lSnapshot: ICronInterfaceReference;
begin
  fDefaultsLock.Acquire;
  try
    lSnapshot := ICronInterfaceReference(fScheduleStore);
  finally
    fDefaultsLock.Release;
  end;
  if lSnapshot <> nil then Result := IMaxCronScheduleStore(lSnapshot.GetValue)
  else Result := nil;
end;

procedure TmaxCron.SetScheduleStore(const aStore: IMaxCronScheduleStore);
var
  lPrevious: IInterface;
  lIncoming: ICronInterfaceReference;
begin
  if aStore <> nil then lIncoming := TCronInterfaceReference.Create(aStore);
  fDefaultsLock.Acquire;
  try
    if TInterlocked.CompareExchange(fDestroying, 0, 0) <> 0 then Exit;
    lPrevious := fScheduleStore;
    fScheduleStore := lIncoming;
  finally
    fDefaultsLock.Release;
  end;
  Finalize(lPrevious);
end;

function TmaxCron.GetGlobalMaxConcurrentCallbacks: Integer;
begin
  fGlobalDispatchLock.Acquire;
  try
    Result := fGlobalMaxConcurrentCallbacks;
  finally
    fGlobalDispatchLock.Release;
  end;
end;

procedure TmaxCron.SetGlobalMaxConcurrentCallbacks(const aValue: Integer);
begin
  fGlobalDispatchLock.Acquire;
  try
    if aValue < 0 then
      fGlobalMaxConcurrentCallbacks := 0
    else
      fGlobalMaxConcurrentCallbacks := aValue;
  finally
    fGlobalDispatchLock.Release;
  end;
end;

function TmaxCron.GetGlobalMaxDispatchPerSecond: Integer;
begin
  fGlobalDispatchLock.Acquire;
  try
    Result := fGlobalMaxDispatchPerSecond;
  finally
    fGlobalDispatchLock.Release;
  end;
end;

procedure TmaxCron.SetGlobalMaxDispatchPerSecond(const aValue: Integer);
begin
  fGlobalDispatchLock.Acquire;
  try
    if aValue < 0 then
      fGlobalMaxDispatchPerSecond := 0
    else
      fGlobalMaxDispatchPerSecond := aValue;
    Inc(fGlobalRateWindowGeneration);
    fGlobalRateWindowStartTick := 0;
    fGlobalRateWindowDispatches := 0;
  finally
    fGlobalDispatchLock.Release;
  end;
end;

function TmaxCron.NormalizeEventName(const aName: string): string;
begin
  Result := Trim(aName);
end;

function TmaxCron.EventNameKey(const aName: string): string;
begin
  Result := CronUpperAscii(aName);
end;

procedure TmaxCron.IndexEventLocked(const aEventItem: IMaxCronEvent; const aIndex: Integer);
var
  lEvent: TmaxCronEvent;
begin
  if (aEventItem = nil) or (aIndex < 0) then
    Exit;

  if TryGetCronEvent(aEventItem, lEvent) then
  begin
    fItemsById.AddOrSetValue(lEvent.fId, aIndex);
    if lEvent.FName <> '' then
      fItemsByName.AddOrSetValue(EventNameKey(lEvent.FName), aIndex);
    Exit;
  end;

  fItemsById.AddOrSetValue(aEventItem.Id, aIndex);
  if aEventItem.Name <> '' then
    fItemsByName.AddOrSetValue(EventNameKey(aEventItem.Name), aIndex);
end;

procedure TmaxCron.RemoveEventIndexLocked(const aEventItem: IMaxCronEvent);
var
  lEvent: TmaxCronEvent;
begin
  if aEventItem = nil then
    Exit;

  if TryGetCronEvent(aEventItem, lEvent) then
  begin
    fItemsById.Remove(lEvent.fId);
    if lEvent.FName <> '' then
      fItemsByName.Remove(EventNameKey(lEvent.FName));
    Exit;
  end;

  fItemsById.Remove(aEventItem.Id);
  if aEventItem.Name <> '' then
    fItemsByName.Remove(EventNameKey(aEventItem.Name));
end;

procedure TmaxCron.ReindexFromLocked(const aStartIndex: Integer);
var
  i: Integer;
begin
  if aStartIndex < 0 then
    Exit;

  for i := aStartIndex to fItems.Count - 1 do
    IndexEventLocked(fItems[i], i);
end;

function TmaxCron.FindIndexByNameLocked(const aName: string): Integer;
begin
  if aName = '' then
    Exit(-1);

  if not fItemsByName.TryGetValue(EventNameKey(aName), Result) then
    Result := -1
  else if (Result < 0) or (Result >= fItems.Count) then
    Result := -1;
end;

function TmaxCron.FindIndexByIdLocked(const aId: Int64): Integer;
begin
  if aId <= 0 then
    Exit(-1);

  if not fItemsById.TryGetValue(aId, Result) then
    Result := -1
  else if (Result < 0) or (Result >= fItems.Count) then
    Result := -1;
end;

function TmaxCron.TryGetEventByIdLocked(const aId: Int64; out aEventItem: IMaxCronEvent): Boolean;
var
  lIndex: Integer;
  lCronEvent: TmaxCronEvent;
begin
  aEventItem := nil;
  lIndex := FindIndexByIdLocked(aId);
  if lIndex < 0 then
    Exit(False);

  aEventItem := fItems[lIndex];
  if aEventItem = nil then
    Exit(False);

  if TryGetCronEvent(aEventItem, lCronEvent) then
  begin
    if lCronEvent.fId <> aId then
    begin
      aEventItem := nil;
      Exit(False);
    end;
    Exit(True);
  end;

  if aEventItem.Id <> aId then
  begin
    aEventItem := nil;
    Exit(False);
  end;

  Result := True;
end;

procedure TmaxCron.MarkHeapDirty;
begin
  if fSchedulerEngine = TSchedulerEngine.seScan then
    Exit;
  TInterlocked.Exchange(fHeapDirty, 1);
  if fSchedulerEngine = TSchedulerEngine.seAuto then
    TInterlocked.Increment(fAutoMutationCounter);
end;

function TmaxCron.HeapEntryLessThan(const aLeft, aRight: TCronHeapEntry): Boolean;
begin
  if aLeft.DueAtUs < aRight.DueAtUs then
    Exit(True);
  if aLeft.DueAtUs > aRight.DueAtUs then
    Exit(False);
  Result := aLeft.EventId < aRight.EventId;
end;

procedure TmaxCron.HeapSiftUpLocked(const aIndex: Integer);
var
  lChildIndex: Integer;
  lParentIndex: Integer;
  lTemp: TCronHeapEntry;
begin
  lChildIndex := aIndex;
  while lChildIndex > 0 do
  begin
    lParentIndex := (lChildIndex - 1) shr 1;
    if not HeapEntryLessThan(fHeapItems[lChildIndex], fHeapItems[lParentIndex]) then
      Break;
    lTemp := fHeapItems[lChildIndex];
    fHeapItems[lChildIndex] := fHeapItems[lParentIndex];
    fHeapItems[lParentIndex] := lTemp;
    fHeapIndexById.AddOrSetValue(fHeapItems[lChildIndex].EventId, lChildIndex);
    fHeapIndexById.AddOrSetValue(fHeapItems[lParentIndex].EventId, lParentIndex);
    lChildIndex := lParentIndex;
  end;
end;

procedure TmaxCron.HeapSiftDownLocked(const aIndex: Integer);
var
  lCount: Integer;
  lParentIndex: Integer;
  lLeftIndex: Integer;
  lRightIndex: Integer;
  lSmallestIndex: Integer;
  lTemp: TCronHeapEntry;
begin
  lCount := fHeapItems.Count;
  lParentIndex := aIndex;
  while True do
  begin
    lLeftIndex := (lParentIndex shl 1) + 1;
    lRightIndex := lLeftIndex + 1;
    lSmallestIndex := lParentIndex;

    if (lLeftIndex < lCount) and HeapEntryLessThan(fHeapItems[lLeftIndex], fHeapItems[lSmallestIndex]) then
      lSmallestIndex := lLeftIndex;
    if (lRightIndex < lCount) and HeapEntryLessThan(fHeapItems[lRightIndex], fHeapItems[lSmallestIndex]) then
      lSmallestIndex := lRightIndex;

    if lSmallestIndex = lParentIndex then
      Break;

    lTemp := fHeapItems[lParentIndex];
    fHeapItems[lParentIndex] := fHeapItems[lSmallestIndex];
    fHeapItems[lSmallestIndex] := lTemp;
    fHeapIndexById.AddOrSetValue(fHeapItems[lParentIndex].EventId, lParentIndex);
    fHeapIndexById.AddOrSetValue(fHeapItems[lSmallestIndex].EventId, lSmallestIndex);
    lParentIndex := lSmallestIndex;
  end;
end;

procedure TmaxCron.HeapPushLocked(const aDueAtUs: Int64; const aEventId: Int64);
var
  lEntry: TCronHeapEntry;
  lExistingIndex, lNewIndex: Integer;
  lOldDueAtUs: Int64;
begin
  if fHeapIndexById.TryGetValue(aEventId, lExistingIndex) then
  begin
    lEntry := fHeapItems[lExistingIndex];
    if lEntry.DueAtUs = aDueAtUs then
      Exit;
    lOldDueAtUs := lEntry.DueAtUs;
    lEntry.DueAtUs := aDueAtUs;
    fHeapItems[lExistingIndex] := lEntry;
    if aDueAtUs < lOldDueAtUs then
      HeapSiftUpLocked(lExistingIndex)
    else
      HeapSiftDownLocked(lExistingIndex);
    Exit;
  end;
  lEntry.DueAtUs := aDueAtUs;
  lEntry.EventId := aEventId;
  lNewIndex := fHeapItems.Count;
  fHeapItems.Add(lEntry);
  try
    fHeapIndexById.Add(aEventId, lNewIndex);
  except
    fHeapItems.Delete(lNewIndex);
    raise;
  end;
  HeapSiftUpLocked(lNewIndex);
end;

function TmaxCron.HeapPeekLocked(out aEntry: TCronHeapEntry): Boolean;
begin
  Result := (fHeapItems.Count > 0);
  if Result then
    aEntry := fHeapItems[0];
end;

function TmaxCron.HeapPopLocked(out aEntry: TCronHeapEntry): Boolean;
var
  lLastIndex: Integer;
begin
  Result := (fHeapItems.Count > 0);
  if not Result then
    Exit(False);

  aEntry := fHeapItems[0];
  fHeapIndexById.Remove(aEntry.EventId);
  lLastIndex := fHeapItems.Count - 1;
  if lLastIndex = 0 then
  begin
    fHeapItems.Delete(lLastIndex);
    Exit(True);
  end;

  fHeapItems[0] := fHeapItems[lLastIndex];
  fHeapItems.Delete(lLastIndex);
  fHeapIndexById.AddOrSetValue(fHeapItems[0].EventId, 0);
  HeapSiftDownLocked(0);
end;

procedure TmaxCron.RebuildHeapLocked;
var
  lCount: Integer;
  lEntry: TCronHeapEntry;
  lIndex: Integer;
  lEvent: TmaxCronEvent;
begin
  fHeapItems.Clear;
  fHeapIndexById.Clear;
  Inc(fHeapRebuildCount);
  Inc(fTickEventsVisited, fItems.Count);
  try
    for lIndex := 0 to fItems.Count - 1 do
    begin
      if not TryGetCronEvent(fItems[lIndex], lEvent) then
        Continue;
      if lEvent.TryGetHeapScheduleSnapshot(lEntry.EventId, lEntry.DueAtUs) then
      begin
        fHeapItems.Add(lEntry);
        {$IFDEF MAXCRON_TESTS}
        if (TInterlocked.CompareExchange(gMaxCronFailHeapRebuildForTests, 0, 0) > 0) and
          (TInterlocked.Decrement(gMaxCronFailHeapRebuildForTests) = 0) then
          raise Exception.Create('Injected heap rebuild allocation failure');
        {$ENDIF}
        fHeapIndexById.AddOrSetValue(lEntry.EventId, fHeapItems.Count - 1);
      end;
    end;

    lCount := fHeapItems.Count;
    if lCount <= 1 then
      Exit;

    for lIndex := (lCount shr 1) - 1 downto 0 do
    begin
      HeapSiftDownLocked(lIndex);
    end;
  except
    // Keep heap and index map consistent on mid-rebuild failure and force retry.
    fHeapItems.Clear;
    fHeapIndexById.Clear;
    MarkHeapDirty;
    raise;
  end;
end;

procedure TmaxCron.CollectScanDueIdsLocked(const aNowUs: TCronInstantUs; const aIds: TList<Int64>);
var
  lIndex: Integer;
  lEvent: TmaxCronEvent;
  lId: Int64;
  lDueAtUs: Int64;
begin
  aIds.Clear;
  for lIndex := 0 to fItems.Count - 1 do
  begin
    if not TryGetCronEvent(fItems[lIndex], lEvent) then
      Continue;
    if lEvent.TryGetHeapScheduleSnapshot(lId, lDueAtUs) and (lDueAtUs <= aNowUs) then
      aIds.Add(lId);
  end;
  aIds.Sort;
end;

procedure TmaxCron.CollectHeapDueIdsLocked(const aNowUs: TCronInstantUs; const aIds: TList<Int64>);
var
  lIndex: Integer;
  lEntry: TCronHeapEntry;
  lEventItem: IMaxCronEvent;
  lEvent: TmaxCronEvent;
begin
  aIds.Clear;
  for lIndex := 0 to fHeapItems.Count - 1 do
  begin
    lEntry := fHeapItems[lIndex];
    if lEntry.DueAtUs > aNowUs then
      Continue;
    if not TryGetEventByIdLocked(lEntry.EventId, lEventItem) then
      Continue;
    if not TryGetCronEvent(lEventItem, lEvent) then
      Continue;
    if not lEvent.IsHeapScheduleCurrent(lEntry.DueAtUs) then
      Continue;
    if aIds.IndexOf(lEntry.EventId) < 0 then
      aIds.Add(lEntry.EventId);
  end;
  aIds.Sort;
end;

function TmaxCron.Int64ListToText(const aIds: TList<Int64>): string;
var
  lIndex: Integer;
  lBuilder: TStringBuilder;
begin
  lBuilder := TStringBuilder.Create;
  try
    lBuilder.Append('[');
    for lIndex := 0 to aIds.Count - 1 do
    begin
      if lIndex > 0 then
        lBuilder.Append(',');
      lBuilder.Append(CronIntToStr(aIds[lIndex]));
    end;
    lBuilder.Append(']');
    Result := lBuilder.ToString;
  finally
    lBuilder.Free;
  end;
end;

procedure TmaxCron.ValidateShadowParity(const aNowUs: TCronInstantUs);
const
  cDivergenceFormat = 'MAXCRON_ENGINE=shadow divergence at %d us scan=%s heap=%s';
var
  lScanIds: TList<Int64>;
  lHeapIds: TList<Int64>;
  lIndex: Integer;
begin
  lScanIds := TList<Int64>.Create;
  lHeapIds := TList<Int64>.Create;
  try
    fItemsLock.Acquire;
    try
      if TInterlocked.Exchange(fHeapDirty, 0) = 1 then
      try
        RebuildHeapLocked;
      except
        MarkHeapDirty;
        raise;
      end;
      CollectScanDueIdsLocked(aNowUs, lScanIds);
      CollectHeapDueIdsLocked(aNowUs, lHeapIds);
    finally
      fItemsLock.Release;
    end;

    if lScanIds.Count <> lHeapIds.Count then
      raise Exception.CreateFmt(cDivergenceFormat,
        [aNowUs, Int64ListToText(lScanIds), Int64ListToText(lHeapIds)]);

    for lIndex := 0 to lScanIds.Count - 1 do
      if lScanIds[lIndex] <> lHeapIds[lIndex] then
        raise Exception.CreateFmt(cDivergenceFormat,
          [aNowUs, Int64ListToText(lScanIds), Int64ListToText(lHeapIds)]);
  finally
    lHeapIds.Free;
    lScanIds.Free;
  end;
end;

function TmaxCron.DeleteLocked(const aIndex: Integer; out aRemoved: IMaxCronEvent): Boolean;
var
  lEvent: TmaxCronEvent;
  lEventItem: IMaxCronEvent;
begin
  if (aIndex < 0) or (aIndex >= fItems.Count) then
    Exit(False);

  lEventItem := fItems[aIndex];
  aRemoved := lEventItem;
  RemoveEventIndexLocked(lEventItem);
  fItems.Delete(aIndex);
  ReindexFromLocked(aIndex);
  if TryGetCronEvent(lEventItem, lEvent) then
    lEvent.MarkPendingDestroy;
  fPendingFree.Add(lEventItem);
  MarkHeapDirty;
  Result := True;
end;

procedure TmaxCron.KeepAsyncAlive(const aAsync: IInterface);
var
  lIncoming: IInterface;
begin
  lIncoming := aAsync;
  if lIncoming = nil then Exit;
  fAsyncLock.Acquire;
  try
    if TInterlocked.CompareExchange(fDestroying, 0, 0) <> 0 then Exit;
    fAsyncKeepAlive.Add(lIncoming);
  finally
    fAsyncLock.Release;
  end;
end;

procedure TmaxCron.ReleaseAsyncAlive(const aAsync: IInterface);
var
  i: Integer;
  lReleased: IInterface;
begin
  if aAsync = nil then Exit;
  fAsyncLock.Acquire;
  try
    i := fAsyncKeepAlive.IndexOf(aAsync);
    if i >= 0 then
    begin
      lReleased := fAsyncKeepAlive[i];
      fAsyncKeepAlive.Delete(i);
    end;
  finally
    fAsyncLock.Release;
  end;
  lReleased := nil;
end;

procedure TmaxCron.FlushPendingFree;
var
  lReleased: IMaxCronEvent;
  lEvent: TmaxCronEvent;
  lError: TCronCleanupError;
  i: Integer;
begin
  if (fItemsLock = nil) or (fPendingFree = nil) then Exit;
  lError := Default(TCronCleanupError);
  repeat
    lReleased := nil;
    fItemsLock.Acquire;
    try
      if fTickDepth = 0 then
        for i := fPendingFree.Count - 1 downto 0 do
          if TryGetCronEvent(fPendingFree[i], lEvent) and lEvent.CanFreeNow then
          begin
            lReleased := fPendingFree[i];
            fPendingFree.Delete(i);
            Break;
          end;
    finally
      fItemsLock.Release;
    end;
    if lReleased = nil then Break;
    try
      Finalize(lReleased);
    except
      lError.Capture;
    end;
  until False;
  lError.RaiseIfAny;
end;

procedure TmaxCron.LeaveTick;
var
  lReleased: TArray<IMaxCronEvent>;
begin
  fItemsLock.Acquire;
  try
    Dec(fTickDepth);
    CollectPendingFreeLocked(lReleased);
  finally
    fItemsLock.Release;
  end;
  lReleased := nil;
end;

procedure TmaxCron.CollectPendingFreeLocked(out aReleased: TArray<IMaxCronEvent>);
var
  i, lCount: Integer;
  lEvent: TmaxCronEvent;
  lEventItem: IMaxCronEvent;
begin
  if fTickDepth <> 0 then Exit;

  lCount := 0;
  i := fPendingFree.Count - 1;
  while i >= 0 do
  begin
    lEventItem := fPendingFree[i];
    if TryGetCronEvent(lEventItem, lEvent) and lEvent.CanFreeNow then
    begin
      if lCount = 0 then SetLength(aReleased, i + 1);
      aReleased[lCount] := lEventItem;
      Inc(lCount);
      fPendingFree.Delete(i);
    end;
    Dec(i);
  end;
  SetLength(aReleased, lCount);
end;

procedure TmaxCron.CreateTimer(const aRequestedBackend: TmaxCronTimerBackend);
begin
  if (aRequestedBackend = TmaxCronTimerBackend.ctVcl) and
    (TThread.CurrentThread.ThreadID <> MainThreadID) then
    raise Exception.Create('ctVcl backend requires creation on the VCL main thread');

  fRequestedTimerBackend := aRequestedBackend;
  fActiveTimerBackend := aRequestedBackend;

  if fActiveTimerBackend = TmaxCronTimerBackend.ctAuto then
  begin
    if TThread.CurrentThread.ThreadID = MainThreadID then
      fActiveTimerBackend := TmaxCronTimerBackend.ctVcl
    else
      fActiveTimerBackend := TmaxCronTimerBackend.ctPortable;
  end;

  fTimer := CreateCronTickSource(fPreferredTimerResolution);
  fTimer.SetOnTick(TimerTimer);
  fTimer.SetDelayProvider(ComputeNextTickDelayUs);
  {$IFNDEF MAXCRON_TESTS}
  TInterlocked.Exchange(fLastCronPassKey, CronPassKey(SchedulerUtcNowUs));
  fTimer.Start(1000);
  {$ELSE}
  // Tests construct a stopped timer before assigning their synthetic time.
  // StartTimerForTests initializes its UTC pass key when the timer is started.
  TInterlocked.Exchange(fLastCronPassKey, Low(Int64));
  {$ENDIF}
end;

function TmaxCron.Delete(const aId: Int64): boolean;
var
  lIndex: Integer;
  lRemoved: IMaxCronEvent;
  lEvent: IMaxCronEvent;
begin
  fItemsLock.Acquire;
  try
    lIndex := FindIndexByIdLocked(aId);
    if (lIndex >= 0) and (lIndex < fItems.Count) then
    begin
      lEvent := fItems[lIndex];
      if (lEvent = nil) or (lEvent.Id <> aId) then
        lIndex := -1;
    end;
    Result := DeleteLocked(lIndex, lRemoved);
  finally
    fItemsLock.Release;
    CompleteEventRemoval([lRemoved]);
  end;
end;

function TmaxCron.Delete(const aName: string): boolean;
var
  lName: string;
  lIndex: Integer;
  lRemoved: IMaxCronEvent;
  lEvent: IMaxCronEvent;
begin
  lName := NormalizeEventName(aName);
  if lName = '' then
  begin
    AwaitRecoveryCommits;
    Exit(False);
  end;

  fItemsLock.Acquire;
  try
    lIndex := FindIndexByNameLocked(lName);
    if (lIndex >= 0) and (lIndex < fItems.Count) then
    begin
      lEvent := fItems[lIndex];
      if (lEvent = nil) or (not CronSameTextAscii(lEvent.Name, lName)) then
        lIndex := -1;
    end;
    Result := DeleteLocked(lIndex, lRemoved);
  finally
    fItemsLock.Release;
    CompleteEventRemoval([lRemoved]);
  end;
end;

function TmaxCron.Delete(event: IMaxCronEvent): boolean;
var
  lIndex: Integer;
  lRemoved: IMaxCronEvent;
  lCronEvent: TmaxCronEvent;
  lHasId: Boolean;
  lId: Int64;
begin
  if event = nil then
  begin
    AwaitRecoveryCommits;
    Exit(False);
  end;

  lId := 0;
  try
    // A caller-supplied event can run user code during the adapter lookup.
    lHasId := TryGetCronEvent(event, lCronEvent);
    if lHasId then lId := lCronEvent.GetId;
  except
    AwaitRecoveryCommits;
    raise;
  end;

  fItemsLock.Acquire;
  try
    if lHasId then
    begin
      lIndex := FindIndexByIdLocked(lId);
      if (lIndex >= 0) and (lIndex < fItems.Count) and (fItems[lIndex] = event) then
      begin
        Result := DeleteLocked(lIndex, lRemoved);
        Exit;
      end;
    end;

    for lIndex := 0 to fItems.Count - 1 do
      if fItems[lIndex] = event then
      begin
        Result := DeleteLocked(lIndex, lRemoved);
        Exit;
      end;
    Result := False;
  finally
    fItemsLock.Release;
    CompleteEventRemoval([lRemoved]);
  end;
end;

destructor TmaxCron.Destroy;
const
  cCallbackDrainGraceMs = 75;
var
  lSharedState: ICronSharedState;
  lDone: Boolean;
  lDetachedSharedState: Boolean;
  lWait: TStopwatch;
  lStore, lCoordinator: IInterface;
  lErrorProc: TmaxCronCoordinationErrorProc;
  lAsyncEntries: TArray<IInterface>;
  lHadReferences: Boolean;
  lError: TCronCleanupError;
  i: Integer;
begin
  lSharedState := nil;
  Supports(fSharedState, ICronSharedState, lSharedState);

  if (fActiveTimerBackend = TmaxCronTimerBackend.ctVcl) and
    (TThread.CurrentThread.ThreadID <> MainThreadID) then
    raise Exception.Create('TmaxCron.Free for ctVcl backend must be called on the main thread');

  if Pointer(Self) = gMaxCronExecutingCron then
    raise Exception.Create('TmaxCron.Free cannot be called from one of its own callbacks');

  TInterlocked.Exchange(fDestroying, 1);
  TInterlocked.Exchange(fShutdownRequested, 1);
  if fCronHostZoneRefreshDone <> nil then
    fCronHostZoneRefreshDone.SetEvent;

  if lSharedState <> nil then
  begin
    lSharedState.CloseAdmission;
    lSharedState.Detach;
    lDetachedSharedState := True;
    try
      {$IFDEF MAXCRON_TESTS}
      if Assigned(gMaxCronDestroyDrainHook) then
        gMaxCronDestroyDrainHook(1);
      {$ENDIF}
      lWait := TStopwatch.StartNew;
      while (lSharedState.GetInFlightCount > 0) or (lSharedState.GetRunningCount > 0) do
      begin
        if lWait.ElapsedMilliseconds >= cCallbackDrainGraceMs then
          raise Exception.Create('TmaxCron.Free timed out waiting for scheduler work to finish');
        if TThread.CurrentThread.ThreadID = MainThreadID then
          CheckSynchronize(1)
        else
          TThread.Sleep(1);
      end;
    except
      if lDetachedSharedState then
        lSharedState.Attach(Self);
      // Reattaching lets live work finish. A failed Free does not reopen admission.
      raise;
    end;
  end;

  if fTimer <> nil then
    fTimer.Shutdown;
  fTimer := nil;

  lError := Default(TCronCleanupError);
  if (fItemsLock <> nil) and (fItems <> nil) and (fPendingFree <> nil) then
  begin
    try
      Clear;
    except
      lError.Capture;
    end;
  end;
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronDestroyDrainHook) then
    gMaxCronDestroyDrainHook(2);
  {$ENDIF}

  if (fItemsLock <> nil) and (fPendingFree <> nil) then
    repeat
      FlushPendingFree;
      fItemsLock.Acquire;
      try
        lDone := (fPendingFree.Count = 0);
      finally
        fItemsLock.Release;
      end;

      if not lDone then
      begin
        if TThread.CurrentThread.ThreadID = MainThreadID then
          CheckSynchronize(10)
        else
          TThread.Sleep(10);
      end;
    until lDone;

  // Destructors can re-enter. Keep the collections and locks alive until
  // all references have been released, and refuse installs during destruction.
  if (fDefaultsLock <> nil) or ((fAsyncLock <> nil) and (fAsyncKeepAlive <> nil)) then
    repeat
      lStore := nil;
      lErrorProc := nil;
      lCoordinator := nil;
      lAsyncEntries := nil;
      if fDefaultsLock <> nil then
      begin
        fDefaultsLock.Acquire;
        try
          lStore := fScheduleStore;
          fScheduleStore := nil;
          lErrorProc := fOnCoordinationError;
          fOnCoordinationError := nil;
          lCoordinator := fRunCoordinator;
          fRunCoordinator := nil;
          TInterlocked.Exchange(fHasRunCoordinator, 0);
        finally
          fDefaultsLock.Release;
        end;
      end;

      if (fAsyncLock <> nil) and (fAsyncKeepAlive <> nil) then
      begin
        fAsyncLock.Acquire;
        try
          lAsyncEntries := fAsyncKeepAlive.ToArray;
          fAsyncKeepAlive.Clear;
        finally
          fAsyncLock.Release;
        end;
      end;

      lHadReferences := (lStore <> nil) or Assigned(lErrorProc) or (lCoordinator <> nil) or
        (Length(lAsyncEntries) <> 0);
      try
        Finalize(lStore);
      except
        lError.Capture;
      end;
      try
        Finalize(lErrorProc);
      except
        lError.Capture;
      end;
      try
        Finalize(lCoordinator);
      except
        lError.Capture;
      end;
      for i := 0 to High(lAsyncEntries) do
      begin
        try
          Finalize(lAsyncEntries[i]);
        except
          lError.Capture;
        end;
      end;
      lAsyncEntries := nil;
    until not lHadReferences;
  fItems.Free;
  fItemsById.Free;
  fItemsByName.Free;
  fHeapItems.Free;
  fHeapIndexById.Free;
  fIntervalQueue.Free;
  fAutoSwitchHistory.Free;
  fAutoLock.Free;
  fWatchdogLock.Free;
  fGlobalDispatchLock.Free;
  fPendingFree.Free;
  fItemsLock.Free;
  fDefaultsLock.Free;
  fCronHostZoneRefreshTarget := nil;
  fCronHostZoneRefreshDone.Free;
  fAsyncKeepAlive.Free;
  fAsyncLock.Free;
  fDestroyError := lError.Error;
  fDestroyErrorAddress := lError.Address;
  inherited;
end;

procedure TmaxCron.FreeInstance;
var
  lError: TCronCleanupError;
begin
  lError.Error := fDestroyError;
  lError.Address := fDestroyErrorAddress;
  // An exception from Destroy can bypass instance deallocation.
  inherited;
  lError.RaiseIfAny;
end;

function TmaxCron.Snapshot: TArray<IMaxCronEvent>;
var
  i: Integer;
  lSnapshot: TArray<IMaxCronEvent>;
begin
  fItemsLock.Acquire;
  try
    SetLength(lSnapshot, fItems.Count);
    for i := 0 to fItems.Count - 1 do
      lSnapshot[i] := fItems[i];
  finally
    fItemsLock.Release;
  end;
  // A previous snapshot can own the last reference to a removed event.
  Result := lSnapshot;
end;

function TmaxCron.SaveScheduleState: Integer;
var
  lStore: IMaxCronScheduleStore;
  lSnapshot: TArray<IMaxCronEvent>;
  lStates: TArray<TMaxCronPersistedEvent>;
  lState: TMaxCronPersistedEvent;
  lEvent: IMaxCronEvent;
  lCronEvent: TmaxCronEvent;
  lCount: Integer;
  lIndex: Integer;
  lCheckpointUs, lEarliestUtcUs, lSaveUtcUs, lSaveMonoUs, lSaveWallUs, lFallbackUtcUs: Int64;
  lSkippedSettledStarts: UInt64;
  lClockCoherent, lHasNonDetachedUnsettled, lNeedFallbackWall: Boolean;
  lDetachedDueUtcMs: TArray<Int64>;
  lEntryKinds: TArray<Byte>;
  lHostZone: ICronZoneRules;
  lCachedScheduleKind: TmaxCronEvent.TCronScheduleKind;
  lCachedValidFrom, lCachedValidTo: TDateTime;
  lCachedIntervalMs: Cardinal;
  lCachedRunGen: UInt64;
  lStartIndex, lEligIdx: Integer;
  lHasEligibleCache, lConfigChanged, lNeedEligibilityEval, lSkipEvent: Boolean;
  lEligibleInputs: TArray<TCronSaveEligibilityInput>;
  lEligibleCache: TCronSaveEligibilityCache;
  lWindow: TCronIntervalWindow;
  {$IFDEF MAXCRON_TESTS}
  lEvalPass: Integer;
  {$ENDIF}
begin
  Result := 0;
  lStore := GetScheduleStore;
  if lStore = nil then
    Exit;

  lSnapshot := Snapshot;
  SetLength(lStates, Length(lSnapshot));
  lEligibleCache := Default(TCronSaveEligibilityCache);
  // P6-02b: one capture attempt sequence per save, shared by every event.
  // Capture one host-zone snapshot after clock sampling and reuse it across wall
  // projection, eligibility checks, and absent-checkpoint fallback conversion.
  lClockCoherent := TryCapturePersistenceClock(lSaveUtcUs, lSaveMonoUs);
  lHostZone := CronSystemZoneRules;
  lSaveWallUs := 0;
  if lClockCoherent then lSaveWallUs := UtcUsToWallUsWithZone(lSaveUtcUs, lHostZone);
  lCount := 0;
  for lIndex := 0 to Length(lSnapshot) - 1 do
  begin
    lEvent := lSnapshot[lIndex];
    if lEvent = nil then
      Continue;

    {$IFDEF MAXCRON_TESTS}
    if Assigned(gMaxCronBeforeSaveEventHook) then gMaxCronBeforeSaveEventHook(lEvent, lIndex);
    {$ENDIF}
    lState := Default(TMaxCronPersistedEvent);
    if TryGetCronEvent(lEvent, lCronEvent) then
    begin
      lHasEligibleCache := False;
      lCachedScheduleKind := TmaxCronEvent.TCronScheduleKind.Cron;
      lCachedValidFrom := 0;
      lCachedValidTo := 0;
      lCachedIntervalMs := 0;
      lCachedRunGen := 0;
      lEligibleInputs := nil;
      lEligibleCache.Reset(0);
      lSkipEvent := False;
      lNeedFallbackWall := False;
      lFallbackUtcUs := 0;
      {$IFDEF MAXCRON_TESTS}
      lEvalPass := 0;
      {$ENDIF}
      repeat
        lNeedEligibilityEval := False;
        lCronEvent.fLock.Acquire;
        try
          lConfigChanged := not lHasEligibleCache or
            (lCachedScheduleKind <> lCronEvent.fScheduleKind) or
            (lCachedValidFrom <> lCronEvent.FValidFrom) or
            (lCachedValidTo <> lCronEvent.FValidTo) or
            (lCachedIntervalMs <> lCronEvent.fIntervalMs) or
            (lCachedRunGen <> lCronEvent.fIntervalRunGeneration);
          if lConfigChanged then
          begin
            lCachedScheduleKind := lCronEvent.fScheduleKind;
            lEligibleCache.Reset(lCronEvent.fSettleHeadSeq);
            lStartIndex := 0;
          end else begin
            if (lCronEvent.fSettleHeadSeq < lEligibleCache.HeadSeq) or
              (lEligibleCache.EndSeq > lCronEvent.fSettleHeadSeq + UInt64(lCronEvent.fSettleEntries.Count)) then
              lEligibleCache.Reset(lCronEvent.fSettleHeadSeq)
            else
              lEligibleCache.AdvanceHead(lCronEvent.fSettleHeadSeq);
            lStartIndex := lEligibleCache.Count;
          end;
          if lConfigChanged or (lStartIndex < lCronEvent.fSettleEntries.Count) then
          begin
            if lCronEvent.CollectSaveEligibilityInputsLocked(lStartIndex,
              lCachedValidFrom, lCachedValidTo, lCachedIntervalMs, lCachedRunGen,
              lEligibleInputs) then
            begin
              lNeedEligibilityEval := True;
              lHasEligibleCache := False;
            end else
              lHasEligibleCache := True;
          end;
          if not lNeedEligibilityEval then
          begin
            // Capture all configuration, validity bounds, time fields, and detached
            // journal under one event lock without invoking timezone callbacks under fLock.
            lState.Name := lCronEvent.FName;
            if lState.Name = '' then
            begin
              lSkipEvent := True;
              Break;
            end;
            lState.InvokeMode := lCronEvent.fInvokeMode;
            lState.OverlapMode := lCronEvent.fOverlapMode;
            lState.DayMatchMode := lCronEvent.fDayMatchMode;
            lState.MisfirePolicy := lCronEvent.fMisfirePolicy;
            lState.TimeZoneId := lCronEvent.fTimeZoneId;
            lState.DstSpringPolicy := lCronEvent.fDstSpringPolicy;
            lState.DstFallPolicy := lCronEvent.fDstFallPolicy;
            lState.WeekdaysOnly := lCronEvent.fWeekdaysOnly;
            lState.ExcludedDatesCsv := lCronEvent.fExcludedDatesCsv;
            lState.BlackoutStartTime := lCronEvent.fBlackoutStartTime;
            lState.BlackoutEndTime := lCronEvent.fBlackoutEndTime;
            lState.ValidFrom := lCronEvent.FValidFrom;
            lState.ValidTo := lCronEvent.FValidTo;
            lState.Tag := lCronEvent.FTag;
            lState.RetryMaxAttempts := lCronEvent.fRetryMaxAttempts;
            lState.RetryInitialDelayMs := lCronEvent.fRetryInitialDelayMs;
            lState.RetryBackoffMultiplier := lCronEvent.fRetryBackoffMultiplier;
            lState.RetryMaxDelayMs := lCronEvent.fRetryMaxDelayMs;
            lState.LastExecution := lCronEvent.fLastExecutionTime;
            lState.NextSchedule := lCronEvent.fNextSchedule;
            lState.Paused := lCronEvent.fPaused;
            lState.Scope := lCronEvent.fScope;
            lState.CrashPolicy := lCronEvent.fCrashPolicy;
            lState.HolidayCalendarId := lCronEvent.fHolidayCalendarId;
            lState.EventPlan := lCronEvent.FEventPlan;
            lState.ExceptPlan := lCronEvent.fExceptPlan;
            lState.Dialect := lCronEvent.fDialect;
            if lCronEvent.fScheduleKind = TmaxCronEvent.TCronScheduleKind.Interval then
            begin
              lState.NextSchedule := 0;
              if lState.Paused then
              begin
                if lCronEvent.fPausedRemainingUs = -1 then
                  lState.PausedRemainingMs := lCronEvent.fIntervalMs
                else
                  lState.PausedRemainingMs := CronCeilDiv(lCronEvent.fPausedRemainingUs, cCronUsPerMs);
              end;
              if lClockCoherent and lCronEvent.FEnabled and lCronEvent.fIntervalHasDeadline then
                // Preserve the existing Wp(x)=Wall(sample)+(x-Mono(sample))
                // contract, including a deadline spanning a zone-offset change.
                lState.NextSchedule := CronInstantUsToDateTime(
                  (lSaveWallUs - lSaveUtcUs) + IntervalDueAtSample(lCronEvent.fIntervalDueUtcUs,
                    lCronEvent.fIntervalDueUs, lSaveUtcUs, lSaveMonoUs));
            end;
            lState.NextScheduleNeedsResolve := lCronEvent.fContinuationKind = TCronContinuationKind.cckActive;
            if lCronEvent.fContinuationKind = TCronContinuationKind.cckRearm then lState.NextSchedule := 0;
            lCronEvent.ClassifySettleEntriesLocked(lEligibleCache, lEntryKinds);
            lCronEvent.CollectDetachedIntervalDueUtcMsLocked(lEntryKinds, lDetachedDueUtcMs);
            if Length(lDetachedDueUtcMs) > 0 then
            begin
              lState.DetachedIntervalJournalVersion := cMaxCronDetachedJournalVersion;
              lState.DetachedIntervalDueUtcMs := lDetachedDueUtcMs;
            end;
            lCheckpointUs := lCronEvent.PersistenceCheckpointLocked(
              lClockCoherent, lSaveUtcUs, lSaveMonoUs, lEntryKinds, lEarliestUtcUs,
              lSkippedSettledStarts, lHasNonDetachedUnsettled);
            lState.CompletedThrough := CronInstantUsToDateTime(lCheckpointUs);
            if (lCheckpointUs = 0) and (lEarliestUtcUs <> High(Int64)) and
              ((lCronEvent.fCompletedThroughUtcUs > 0) or lHasNonDetachedUnsettled or
              (lEarliestUtcUs = Low(Int64))) then
            begin
              // No safe positive predecessor: use the existing absent-C branch,
              // with its saved deadline set to the earliest unfinished instance
              // (including an in-flight fixed-delay ticket with no live deadline).
              if lEarliestUtcUs = Low(Int64) then
              begin
                // Without any coherent pair, use no projection at all. The first
                // representable positive legacy deadline (or ValidFrom) is no
                // later than valid unfinished work; replay may contain duplicates.
                lState.NextSchedule := CronInstantUsToDateTime(cCronUsPerMs);
                if lState.ValidFrom > lState.NextSchedule then lState.NextSchedule := lState.ValidFrom;
              end else begin
                // Convert fallback UTC timestamp to wall time outside fLock using lHostZone.
                lNeedFallbackWall := True;
                lFallbackUtcUs := lEarliestUtcUs;
              end;
              lState.LastExecution := 0;
            end;
            lState.Enabled := lCronEvent.FEnabled or (lCronEvent.fAutomaticallyDisabled and
              lHasNonDetachedUnsettled);
            lState.NumOfExecutionsPerformed := lCronEvent.fNumOfExecutions -
              (lCronEvent.fUncheckpointedExecutions - lSkippedSettledStarts);
          end;
        finally
          lCronEvent.fLock.Release;
        end;
        if lNeedEligibilityEval then
        begin
          // Resolve zone periods completely outside lCronEvent.fLock.
          {$IFDEF MAXCRON_TESTS}
          TInterlocked.Increment(gMaxCronSaveEligibilityCountsForTests.EvalPasses);
          {$ENDIF}
          lWindow := CronIntervalWindow(lHostZone, lCachedValidFrom, lCachedValidTo);
          try
            lEligibleCache.Reserve(Int64(lEligibleCache.Count) + Length(lEligibleInputs));
            for lEligIdx := 0 to High(lEligibleInputs) do
              if lEligibleInputs[lEligIdx].NeedsCheck then
              begin
                {$IFDEF MAXCRON_TESTS}
                TInterlocked.Increment(gMaxCronSaveEligibilityCountsForTests.SlotsEvaluated);
                {$ENDIF}
                lEligibleCache.Append(CronIntervalSlotEligible(lWindow,
                  lEligibleInputs[lEligIdx].BatchAnchorMs,
                  lEligibleInputs[lEligIdx].SlotMs,
                  lCachedIntervalMs));
              end else
                lEligibleCache.Append(False);
          finally
            Finalize(lWindow.Zone);
          end;
          {$IFDEF MAXCRON_TESTS}
          if Assigned(gMaxCronSaveEligibilityEvalHook) then
            gMaxCronSaveEligibilityEvalHook(lEvent, lEvalPass);
          Inc(lEvalPass);
          {$ENDIF}
          lHasEligibleCache := True;
        end;
      until not lNeedEligibilityEval;
      if lSkipEvent then
        Continue;
      if lNeedFallbackWall then
        lState.NextSchedule := CronInstantUsToDateTime(UtcUsToWallUsWithZone(lFallbackUtcUs, lHostZone));
    end else begin
      // Preserve the existing interface fallback for non-library events.
      lState.Name := lEvent.Name;
      if lState.Name = '' then
        Continue;
      lState.Enabled := lEvent.Enabled;
      lState.InvokeMode := lEvent.InvokeMode;
      lState.OverlapMode := lEvent.OverlapMode;
      lState.DayMatchMode := lEvent.DayMatchMode;
      lState.MisfirePolicy := lEvent.MisfirePolicy;
      lState.TimeZoneId := lEvent.TimeZoneId;
      lState.DstSpringPolicy := lEvent.DstSpringPolicy;
      lState.DstFallPolicy := lEvent.DstFallPolicy;
      lState.WeekdaysOnly := lEvent.WeekdaysOnly;
      lState.ExcludedDatesCsv := lEvent.ExcludedDatesCsv;
      lState.BlackoutStartTime := lEvent.BlackoutStartTime;
      lState.BlackoutEndTime := lEvent.BlackoutEndTime;
      lState.ValidFrom := lEvent.ValidFrom;
      lState.ValidTo := lEvent.ValidTo;
      lState.Tag := lEvent.Tag;
      lState.NumOfExecutionsPerformed := lEvent.NumOfExecutionsPerformed;
      lState.RetryMaxAttempts := lEvent.RetryMaxAttempts;
      lState.RetryInitialDelayMs := lEvent.RetryInitialDelayMs;
      lState.RetryBackoffMultiplier := lEvent.RetryBackoffMultiplier;
      lState.RetryMaxDelayMs := lEvent.RetryMaxDelayMs;
      lState.EventPlan := lEvent.EventPlan;
      lState.ExceptPlan := lEvent.ExceptPlan;
      lState.Dialect := lEvent.Dialect;
      lState.LastExecution := lEvent.LastExecution;
      lState.NextSchedule := lEvent.NextSchedule;
    end;

    lStates[lCount] := lState;
    Inc(lCount);
  end;

  SetLength(lStates, lCount);
  lStore.Save(lStates);
  Result := lCount;
end;

function TmaxCron.RestoreScheduleState(const aReplaceExisting: Boolean): Integer;
begin
  Result := RestoreScheduleState(aReplaceExisting, nil);
end;

function TmaxCronEvent.RestoreExecutionState(const aState: TMaxCronPersistedEvent;
  const aItemsLock: TCriticalSection): Boolean;
var
  lHasSavedDue, lCanEnable, lPrepared, lHasDetached: Boolean;
  lIntervalAnchorReady, lAnchorHasSavedDue, lUseSavedDue, lNeedsAnchor, lHasRestoredLastDue: Boolean;
  lSavedCronDue: TCronRestoredDue;
  lDueState: TCronClockState;
  lLimit: LongWord;
  lCheckUs, lValidToUs, lSavedNextUs, lIntervalUs, lCandidateUtcUs, lCronBaseUtcMs: Int64;
  lIntervalAnchorUtcUs, lAnchorClockUtcUs, lRestoredLastDueUtcMs: Int64;
  lCurHostZoneRev, lAnchorHostZoneRev, lRestoredLastDueHostRev: Int64;
  lAnchorValidFrom, lAnchorValidTo: TDateTime;
  lAnchorIntervalMs: Cardinal;
  lZone: ICronZoneRules;
  lIntervalWindow: TCronIntervalWindow;
  lDeferredZones: TCronDeferredZones;
  lCronStaged: TCronStagedCronSearch;
  lSample: TCronScheduleClock;
  lClockKind: TCronScheduleClockKind;
  lError: TCronCleanupError;
begin
  lSample := Default(TCronScheduleClock);
  lSavedCronDue := Default(TCronRestoredDue);
  lCronStaged := Default(TCronStagedCronSearch);
  lDeferredZones := Default(TCronDeferredZones);
  lPrepared := False;
  lHasSavedDue := False;
  lIntervalAnchorReady := False;
  lAnchorHasSavedDue := False;
  lUseSavedDue := False;
  lHasRestoredLastDue := False;
  lIntervalAnchorUtcUs := 0;
  lAnchorClockUtcUs := 0;
  lCronBaseUtcMs := 0;
  lRestoredLastDueUtcMs := Low(Int64);
  lAnchorHostZoneRev := 0;
  lRestoredLastDueHostRev := 0;
  lAnchorValidFrom := 0;
  lAnchorValidTo := 0;
  lAnchorIntervalMs := 0;
  lHasDetached := (aState.DetachedIntervalJournalVersion = cMaxCronDetachedJournalVersion) and
    (Length(aState.DetachedIntervalDueUtcMs) > 0);
  lCheckUs := CronDateTimeToInstantUs(aState.CompletedThrough);
  if aItemsLock <> nil then aItemsLock.Acquire;
  fLock.Acquire;
  try
    try
    if fPendingDestroy then Exit(False);
    repeat
      if fPendingDestroy then Exit(False);
      if (aState.HolidayCalendarId <> '') and (aState.HolidayCalendarId <> fHolidayCalendarId) then
        raise EMaxCronHolidayError.CreateFmt(rsHolidayCalendarNotBound, [aState.HolidayCalendarId, FName]);

      if aState.Enabled and (fScope = esShared) then
        ValidateSharedEventLocked((fSharedState <> nil) and fSharedState.HasRunCoordinator);
      lClockKind := sckNone;
      if aState.Enabled and not aState.Paused then
      begin
        lLimit := GetExecutionLimitLocked;
        lCanEnable := (lLimit = 0) or (aState.NumOfExecutionsPerformed < lLimit);
        if fScheduleKind = TCronScheduleKind.Interval then
        begin
          if (lCheckUs > 0) or ((CronDateTimeToInstantUs(aState.NextSchedule) > 0) and
            IsWithinValidityWindow(aState.NextSchedule)) then
            lClockKind := sckMonoUtc
          else if (lCheckUs = 0) and lCanEnable then
            lClockKind := IntervalResetClockLocked(True);
        end else if lCheckUs <= 0 then
        begin
          if not StagePrepareRestoredCronDueLocked(aState.NextSchedule, aState.LastExecution,
            aState.NextScheduleNeedsResolve, lPrepared, lDueState, lHasSavedDue, lSavedCronDue,
            aItemsLock) then Continue;
          if (lCheckUs = 0) and lCanEnable and not lHasSavedDue and
            (lSavedCronDue.LastDueUtcMs = Low(Int64)) then lClockKind := sckUtc;
        end;
      end;
      if lHasDetached and not aState.Paused then
      begin
        if lClockKind = sckNone then lClockKind := sckMono
        else if lClockKind = sckUtc then lClockKind := sckMonoUtc;
      end;
      if not ScheduleClockReadyLocked(lClockKind, lSample, aItemsLock) then Continue;
      if fSharedState <> nil then
        lCurHostZoneRev := fSharedState.GetCronHostZoneRevision
      else
        lCurHostZoneRev := 0;
      if aState.Enabled and not aState.Paused and (lCheckUs > 0) and (aState.LastExecution > 0) and
        (not lHasRestoredLastDue or (lRestoredLastDueHostRev <> lCurHostZoneRev)) then
      begin
        lRestoredLastDueHostRev := lCurHostZoneRev;
        fLock.Release;
        if aItemsLock <> nil then aItemsLock.Release;
        try
          lRestoredLastDueUtcMs := SystemLocalToUtcMsEarliest(aState.LastExecution);
        finally
          if aItemsLock <> nil then aItemsLock.Acquire;
          fLock.Acquire;
        end;
        lHasRestoredLastDue := True;
        Continue;
      end;
      if aState.Enabled and not aState.Paused then
      begin
        lLimit := GetExecutionLimitLocked;
        lCanEnable := (lLimit = 0) or (aState.NumOfExecutionsPerformed < lLimit);
        if fScheduleKind = TCronScheduleKind.Interval then
        begin
          lSavedNextUs := CronDateTimeToInstantUs(aState.NextSchedule);
          lUseSavedDue := (lCheckUs <= 0) and (lSavedNextUs > 0) and IsWithinValidityWindow(aState.NextSchedule);
          lValidToUs := CronDateTimeToInstantUs(FValidTo);
          lNeedsAnchor := (lCheckUs > 0) or lUseSavedDue or
            (lCanEnable and ((lValidToUs = 0) or (lValidToUs >= lSample.Clock.WallUs)));
          if lNeedsAnchor and (not lIntervalAnchorReady or
            (lAnchorValidFrom <> FValidFrom) or (lAnchorValidTo <> FValidTo) or
            (lAnchorIntervalMs <> fIntervalMs) or (lAnchorClockUtcUs <> lSample.Clock.UtcUs) or
            (lAnchorHasSavedDue <> lUseSavedDue) or (lAnchorHostZoneRev <> lCurHostZoneRev)) then
          begin
            // Resolve restored interval wall conversion and validity anchor outside both
            // registry and event locks, then loop back to revalidate captured state.
            lAnchorValidFrom := FValidFrom;
            lAnchorValidTo := FValidTo;
            lAnchorIntervalMs := fIntervalMs;
            lAnchorClockUtcUs := lSample.Clock.UtcUs;
            lAnchorHasSavedDue := lUseSavedDue;
            lAnchorHostZoneRev := lCurHostZoneRev;
            lZone := nil;
            lIntervalWindow := Default(TCronIntervalWindow);
            lError := Default(TCronCleanupError);
            fLock.Release;
            if aItemsLock <> nil then aItemsLock.Release;
            try
              try
                lZone := CronSystemZoneRules;
                lIntervalUs := Int64(lAnchorIntervalMs) * cCronUsPerMs;
                if lCheckUs > 0 then
                  lCandidateUtcUs := ClampRestoredIntervalDue(lCheckUs + lIntervalUs, lAnchorClockUtcUs + lIntervalUs)
                else if lAnchorHasSavedDue then
                  // Invert the save's wall projection from one UTC reading using the same zone snapshot.
                  lCandidateUtcUs := lAnchorClockUtcUs + ClampRestoredIntervalDue(
                    lSavedNextUs - UtcUsToWallUsWithZone(lAnchorClockUtcUs, lZone), lIntervalUs)
                else
                  lCandidateUtcUs := lAnchorClockUtcUs + lIntervalUs;
                lIntervalWindow := CronIntervalWindow(lZone, lAnchorValidFrom, lAnchorValidTo);
                lIntervalAnchorUtcUs := CronIntervalAnchorUs(lIntervalWindow, lCandidateUtcUs);
              except
                lError.Capture;
              end;
              try
                Finalize(lIntervalWindow.Zone);
              except
                lError.Capture;
              end;
              try
                Finalize(lZone);
              except
                lError.Capture;
              end;
            finally
              if aItemsLock <> nil then aItemsLock.Acquire;
              fLock.Acquire;
            end;
            lError.RaiseIfAny;
            lIntervalAnchorReady := True;
            Continue;
          end;
        end else if lCheckUs > 0 then
        begin
          lCronBaseUtcMs := CronInstantFloorSecond(lCheckUs) * cCronMsPerSecond;
          if not StageCronSearchLocked(nil, lCronBaseUtcMs, Low(Int64), TCronContinuationKind.cckNone,
            False, lCronStaged, False, 0, 0, aItemsLock) then Continue;
        end else if lCanEnable and not lHasSavedDue then
        begin
          lCronBaseUtcMs := lSavedCronDue.LastDueUtcMs;
          if lCronBaseUtcMs = Low(Int64) then
            lCronBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
          if not StageCronSearchLocked(nil, lCronBaseUtcMs, Low(Int64), TCronContinuationKind.cckNone,
            False, lCronStaged, False, 0, 0, aItemsLock) then Continue;
        end;
      end;
      Break;
    until False;
    // Re-ensure disabled, unpublished state before staging so any concurrent
    // mutation cannot survive if detached journal allocation fails below.
    StopLocked(@lDeferredZones);
    ResetExecutionCountsLocked(aState.NumOfExecutionsPerformed);
    Inc(fScheduleGeneration);
    fLastExecutionTime := aState.LastExecution;
    fPaused := aState.Paused;
    fPausedRemainingUs := 0;
    if fPaused then
    begin
      ResetSettleLedgerLocked(Max(lCheckUs, Int64(0)));
      if lHasDetached then
        EnqueueRestoredDetachedLocked(aState.DetachedIntervalDueUtcMs, not aState.Enabled);
      fAutomaticallyDisabled := False;
      fExpiredInSharedScope := False;
      ClearCronContinuationLocked(@lDeferredZones);
      FEnabled := aState.Enabled and ((GetExecutionLimitLocked = 0) or (fNumOfDue < GetExecutionLimitLocked));
      if fScheduleKind = TCronScheduleKind.Interval then
      begin
        Inc(fIntervalRunGeneration);
        fIntervalAwaitingCompletion := False;
        fPausedRemainingUs := EnsureRange(aState.PausedRemainingMs, Int64(0), cCronMaxPausedRemainingMs) *
          cCronUsPerMs;
        fIntervalDueUs := 0;
        SetIntervalWakeLocked(0, False);
      end else begin
        fLastDueUtcMs := Low(Int64);
        fNextDueUtcMs := Low(Int64);
        fNextSchedule := 0;
        fContinuationKind := TCronContinuationKind.cckNone;
        fResolveFromUtcMs := Low(Int64);
      end;
      MarkSchedulerHeapDirty;
      Exit(True);
    end;

    if not aState.Enabled then
    begin
      ResetSettleLedgerLocked(lCheckUs);
      if lHasDetached then
      begin
        EnqueueRestoredDetachedLocked(aState.DetachedIntervalDueUtcMs, True);
        fDetachedWakeUs := lSample.Clock.MonoUs;
        try
          PublishIntervalWakeLocked;
        except
          // Event and detached journal are already installed; defer wake repair.
          if fSharedState <> nil then
            fSharedState.MarkIntervalWakesDirty;
        end;
      end;
      Exit(True);
    end;

    // A fresh search can be exhausted even when an eligible saved occurrence
    // is overdue. Stage the deadline and detached journal before enabling or
    // publishing any wake so an allocation failure leaves the row disabled.
    fAutomaticallyDisabled := False;
    fExpiredInSharedScope := False;
    ClearCronContinuationLocked(@lDeferredZones);
    lCanEnable := (GetExecutionLimitLocked = 0) or (fNumOfDue < GetExecutionLimitLocked);
    if lCheckUs > 0 then
    begin
      ResetSettleLedgerLocked(lCheckUs);
      fLastExecutionTime := CronMsToDateTime(CronDateTimeToMs(aState.LastExecution));
      fLastDueUtcMs := lRestoredLastDueUtcMs;
      if fScheduleKind = TCronScheduleKind.Interval then
        SetIntervalDeadlineLocked(lIntervalAnchorUtcUs, lSample.Clock.MonoUs, lSample.Clock.UtcUs)
      else begin
        ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
        FEnabled := lCanEnable;
        try
          ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False, @lDeferredZones);
          lCanEnable := FEnabled;
        finally
          FEnabled := False;
        end;
      end;
    end else begin
      // Keep a legacy checkpoint absent until real work settles.
      ResetSettleLedgerLocked(0);
      if fScheduleKind = TCronScheduleKind.Interval then
      begin
        if lUseSavedDue then
          SetIntervalDeadlineLocked(lIntervalAnchorUtcUs, lSample.Clock.MonoUs, lSample.Clock.UtcUs)
        else if lCanEnable then
        begin
          Inc(fScheduleGeneration);
          Inc(fIntervalRunGeneration);
          fIntervalAwaitingCompletion := False;
          lValidToUs := CronDateTimeToInstantUs(FValidTo);
          if (lValidToUs > 0) and (lValidToUs < lSample.Clock.WallUs) then
          begin
            DisableAutomaticallyLocked(@lDeferredZones);
            lCanEnable := False;
          end else
            SetIntervalDeadlineLocked(lIntervalAnchorUtcUs, lSample.Clock.MonoUs, lSample.Clock.UtcUs);
        end;
      end else begin
        FEnabled := lCanEnable;
        try
          ApplyRestoredCronDueLocked(lSavedCronDue, lDeferredZones);
          if FEnabled and not lHasSavedDue then
          begin
            Inc(fScheduleGeneration);
            MarkSettledThroughLocked(lCronBaseUtcMs * cCronUsPerMs);
            ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
            ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
              @lDeferredZones, lCronBaseUtcMs * cCronUsPerMs);
            MarkSchedulerHeapDirty;
          end;
          lCanEnable := FEnabled;
        finally
          FEnabled := False;
        end;
        ResetSettleLedgerLocked(0);
      end;
    end;

    if lHasDetached then
    begin
      EnqueueRestoredDetachedLocked(aState.DetachedIntervalDueUtcMs, False);
      fDetachedWakeUs := lSample.Clock.MonoUs;
    end;
    FEnabled := lCanEnable;
    try
      if fScheduleKind = TCronScheduleKind.Interval then
        SetIntervalWakeLocked(fIntervalDueUs, FEnabled)
      else if lHasDetached then
        PublishIntervalWakeLocked;
    except
      // Event and restored state are already installed; defer wake repair.
      if fSharedState <> nil then
        fSharedState.MarkIntervalWakesDirty;
    end;
    MarkSchedulerHeapDirty;
    Result := True;
    except
      // If preparation or staging fails, unpublish any binder-enabled wake atomically
      // under the held locks before releasing them.
      StopLocked(@lDeferredZones);
      raise;
    end;
  finally
    fLock.Release;
    if aItemsLock <> nil then aItemsLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lSavedCronDue.HostZone);
    Finalize(lSavedCronDue.SearchZone);
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

function TmaxCron.RestoreScheduleState(const aReplaceExisting: Boolean;
  const aBinder: TmaxCronRestoreBinder): Integer;
var
  lStore: IMaxCronScheduleStore;
  lStates: TArray<TMaxCronPersistedEvent>;
  lState: TMaxCronPersistedEvent;
  lEvent: IMaxCronEvent;
  lCronEvent: TmaxCronEvent;
  lIndex: Integer;
  lPrepared, lRemoved: TArray<IMaxCronEvent>;
  lNames: TDictionary<string, Byte>;
  lNewItems, lOldItems: TList<IMaxCronEvent>;
  lNewById, lOldById: TDictionary<Int64, Integer>;
  lNewByName, lOldByName: TDictionary<string, Integer>;
  lReplaced, lNeedRestage: Boolean;
  lName, lKey: string;
  lSharedState: ICronSharedState;
  lPreparedHostRev: TArray<Int64>;
  lCurHostRev: Int64;

  procedure ValidateDetachedJournal(const aState: TMaxCronPersistedEvent);
  var
    lDetachedIndex: Integer;
  begin
    if (aState.DetachedIntervalJournalVersion < 0) or
      (aState.DetachedIntervalJournalVersion > cMaxCronDetachedJournalVersion) then
      raise Exception.CreateFmt('Unsupported detached interval journal version %d',
        [aState.DetachedIntervalJournalVersion]);
    if (aState.DetachedIntervalJournalVersion = 0) and (Length(aState.DetachedIntervalDueUtcMs) > 0) then
      raise Exception.Create('Detached interval occurrences require DetachedIntervalJournalVersion = 1');
    if aState.DetachedIntervalJournalVersion = cMaxCronDetachedJournalVersion then
    begin
      for lDetachedIndex := 0 to High(aState.DetachedIntervalDueUtcMs) do
        if (aState.DetachedIntervalDueUtcMs[lDetachedIndex] <= 0) or
          (aState.DetachedIntervalDueUtcMs[lDetachedIndex] > High(Int64) div cCronUsPerMs) then
          raise Exception.Create('Invalid detached interval occurrence timestamp');
    end;
  end;

  procedure ConfigureEvent(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent);
  var
    lDeferredZones: TCronDeferredZones;
  begin
    ValidateDetachedJournal(aState);
    aEvent.InvokeMode := aState.InvokeMode;
    aEvent.OverlapMode := aState.OverlapMode;
    aEvent.DayMatchMode := aState.DayMatchMode;
    aEvent.Dialect := aState.Dialect;
    aEvent.MisfirePolicy := aState.MisfirePolicy;
    aEvent.RetryMaxAttempts := aState.RetryMaxAttempts;
    aEvent.RetryInitialDelayMs := aState.RetryInitialDelayMs;
    aEvent.RetryBackoffMultiplier := aState.RetryBackoffMultiplier;
    aEvent.RetryMaxDelayMs := aState.RetryMaxDelayMs;
    aEvent.TimeZoneId := aState.TimeZoneId;
    aEvent.DstSpringPolicy := aState.DstSpringPolicy;
    aEvent.DstFallPolicy := aState.DstFallPolicy;
    aEvent.WeekdaysOnly := aState.WeekdaysOnly;
    aEvent.ExcludedDatesCsv := aState.ExcludedDatesCsv;
    aEvent.BlackoutStartTime := aState.BlackoutStartTime;
    aEvent.BlackoutEndTime := aState.BlackoutEndTime;
    aEvent.ValidFrom := aState.ValidFrom;
    aEvent.ValidTo := aState.ValidTo;
    aEvent.Tag := aState.Tag;
    aEvent.ExceptPlan := aState.ExceptPlan;
    if Trim(aState.EventPlan) <> '' then
    begin
      if IsCronIntervalPlan(aState.EventPlan) then
      begin
        if aState.Scope = esShared then raise Exception.Create(cSharedEventNeedsCron);
        // A merge can replace a shared cron plan with an instance interval.
        aEvent.Scope := esInstance;
      end;
      aEvent.EventPlan := aState.EventPlan;
    end;
    if TryGetCronEvent(aEvent, lCronEvent) then
    begin
      lDeferredZones := Default(TCronDeferredZones);
      lCronEvent.fLock.Acquire;
      try
        if aState.Scope = esShared then
        begin
          if lCronEvent.fScheduleKind = TmaxCronEvent.TCronScheduleKind.Interval then
            raise Exception.Create(cSharedEventNeedsCron);
          if aState.Enabled and (TInterlocked.CompareExchange(fHasRunCoordinator, 0, 0) = 0) then
          begin
            lCronEvent.StopLocked(@lDeferredZones);
            raise Exception.Create(cSharedEventNeedsCoordinator);
          end;
        end;
        Inc(lCronEvent.fRecoveryConfigurationGeneration);
        lCronEvent.fScope := aState.Scope;
        lCronEvent.fCrashPolicy := aState.CrashPolicy;
      finally
        lCronEvent.fLock.Release;
        lDeferredZones.ReleaseAll;
      end;
    end;
  end;

  procedure DiscardPrepared;
  var
    lUnpublished: IMaxCronEvent;
    lDetached: TmaxCronEvent;
  begin
    for lUnpublished in lPrepared do
    begin
      if not TryGetCronEvent(lUnpublished, lDetached) or lDetached.fRegistered then Continue;
      try
        // Release binder-owned references even if they retain the detached event.
        lDetached.MarkPendingDestroy;
        lDetached.ReleasePendingDestroy(True);
      except
        // Handle each release in this frame so the restore handler can re-raise
        // its original exception after every unpublished row has been discarded.
      end;
    end;
  end;

begin
  Result := 0;
  lStore := GetScheduleStore;
  if lStore = nil then
    Exit;
  if not lStore.TryLoad(lStates) then
    Exit;

  if aReplaceExisting then
  begin
    if IsShutdownRequested then
      raise Exception.Create('Scheduler is shut down');
    SetLength(lPrepared, Length(lStates));
    try
      // Validate all rows before invoking any user code.
      lNames := TDictionary<string, Byte>.Create;
      try
        for lIndex := 0 to High(lStates) do
        begin
          lName := NormalizeEventName(lStates[lIndex].Name);
          if lName = '' then
          begin
            if (lStates[lIndex].Scope = esShared) and lStates[lIndex].Enabled then
              raise Exception.Create(cSharedEventNeedsName);
            Continue;
          end;
          lKey := EventNameKey(lName);
          if lNames.ContainsKey(lKey) then
            raise Exception.CreateFmt('Event name "%s" already exists', [lName]);
          lNames.Add(lKey, 0);
          lPrepared[lIndex] := CreateDetachedEvent(lName, TInterlocked.Increment(fNextId));
          ConfigureEvent(lPrepared[lIndex], lStates[lIndex]);
        end;
      finally
        lNames.Free;
      end;

      lSharedState := nil;
      Supports(fSharedState, ICronSharedState, lSharedState);
      SetLength(lPreparedHostRev, Length(lStates));
      for lIndex := 0 to High(lStates) do
      begin
        lEvent := lPrepared[lIndex];
        if not TryGetCronEvent(lEvent, lCronEvent) then
          Continue;
        if Assigned(aBinder) then aBinder(lEvent, lStates[lIndex]);
        if lSharedState <> nil then
          lPreparedHostRev[lIndex] := lSharedState.GetCronHostZoneRevision
        else
          lPreparedHostRev[lIndex] := 0;
        lCronEvent.RestoreExecutionState(lStates[lIndex]);
      end;

      // Stage replacement registry structures before touching incumbents so any
      // allocation failure leaves the existing schedule set intact.
      lNewItems := nil;
      lNewById := nil;
      lNewByName := nil;
      lOldItems := nil;
      lOldById := nil;
      lOldByName := nil;
      lReplaced := False;
      try
        lNewItems := TList<IMaxCronEvent>.Create;
        lNewById := TDictionary<Int64, Integer>.Create;
        lNewByName := TDictionary<string, Integer>.Create;
        for lEvent in lPrepared do
        begin
          if not TryGetCronEvent(lEvent, lCronEvent) then Continue;
          lIndex := lNewItems.Add(lEvent);
          lNewById.AddOrSetValue(lCronEvent.fId, lIndex);
          if lCronEvent.FName <> '' then
            lNewByName.AddOrSetValue(EventNameKey(lCronEvent.FName), lIndex);
        end;

        repeat
          lNeedRestage := False;
          lCurHostRev := 0;
          fItemsLock.Acquire;
          try
            if IsShutdownRequested then
              raise Exception.Create('Scheduler is shut down');
            if lSharedState <> nil then
              lCurHostRev := lSharedState.GetCronHostZoneRevision;
            // Revalidate prepared rows against the current host-zone revision before
            // publishing them so a refresh that ran while binders were active cannot
            // leave detached rows with stale deadlines or heap keys.
            for lIndex := 0 to High(lStates) do
              if (lPrepared[lIndex] <> nil) and (lPreparedHostRev[lIndex] <> lCurHostRev) then
              begin
                lNeedRestage := True;
                Break;
              end;
            if not lNeedRestage then
            begin
              if fItems.Count > 0 then
              begin
                // Pre-size removal buffers before mutating either registry.
                if fPendingFree.Capacity < fPendingFree.Count + fItems.Count then
                  fPendingFree.Capacity := Integer(Min(Int64(High(Integer)),
                    Max(Int64(fPendingFree.Count) + Int64(fItems.Count),
                      Int64(fPendingFree.Capacity) + (Int64(fPendingFree.Capacity) div 2) + 4)));
                SetLength(lRemoved, fItems.Count);
                for lIndex := 0 to fItems.Count - 1 do
                begin
                  lEvent := fItems[lIndex];
                  lRemoved[lIndex] := lEvent;
                  if TryGetCronEvent(lEvent, lCronEvent) then lCronEvent.MarkPendingDestroy;
                  fPendingFree.Add(lEvent);
                end;
              end;
              lOldItems := fItems;
              lOldById := fItemsById;
              lOldByName := fItemsByName;
              fItems := lNewItems;
              fItemsById := lNewById;
              fItemsByName := lNewByName;
              lNewItems := nil;
              lNewById := nil;
              lNewByName := nil;
              lReplaced := True;
              for lIndex := 0 to fItems.Count - 1 do
              begin
                lEvent := fItems[lIndex];
                if not TryGetCronEvent(lEvent, lCronEvent) then Continue;
                lCronEvent.fLock.Acquire;
                try
                  lCronEvent.fRegistered := True;
                  if lCronEvent.fIntervalHasDeadline or lCronEvent.HasDetachedPendingLocked then
                  begin
                    try
                      lCronEvent.PublishIntervalWakeLocked;
                    except
                      // Replacement is already committed; defer wake rebuild to the next pass.
                      MarkIntervalWakesDirty;
                    end;
                  end;
                finally
                  lCronEvent.fLock.Release;
                end;
                if lCronEvent.fScope = esShared then RequestSharedRecoveryCheck;
                Inc(Result);
              end;
              MarkHeapDirty;
            end;
          finally
            fItemsLock.Release;
          end;
          if lNeedRestage then
            for lIndex := 0 to High(lStates) do
            begin
              lEvent := lPrepared[lIndex];
              if (lEvent = nil) or (lPreparedHostRev[lIndex] = lCurHostRev) or
                not TryGetCronEvent(lEvent, lCronEvent) then
                Continue;
              if lSharedState <> nil then
                lPreparedHostRev[lIndex] := lSharedState.GetCronHostZoneRevision
              else
                lPreparedHostRev[lIndex] := 0;
              lCronEvent.RestoreExecutionState(lStates[lIndex]);
            end;
        until not lNeedRestage;
      finally
        lNewItems.Free;
        lNewById.Free;
        lNewByName.Free;
        lOldByName.Free;
        lOldById.Free;
        lOldItems.Free;
        if lReplaced then
          CompleteEventRemoval(lRemoved);
      end;
    except
      DiscardPrepared;
      raise;
    end;
    Exit;
  end;

  for lIndex := 0 to High(lStates) do
  begin
    lState := lStates[lIndex];
    if NormalizeEventName(lState.Name) = '' then
    begin
      if (lState.Scope = esShared) and lState.Enabled then raise Exception.Create(cSharedEventNeedsName);
      Continue;
    end;
    ValidateDetachedJournal(lState);
    lEvent := Add(lState.Name);
    ConfigureEvent(lEvent, lState);

    if Assigned(aBinder) then
    begin
      try
        aBinder(lEvent, lState);
      except
        lEvent.Stop;
        raise;
      end;
    end;

    // Serialize the guarded activation with Delete while allowing the clock
    // and zone preparation to run outside both the registry and event locks.
    try
      if TryGetCronEvent(lEvent, lCronEvent) and lCronEvent.RestoreExecutionState(lState, fItemsLock) then
      begin
        if lEvent.Scope = esShared then RequestSharedRecoveryCheck;
        Inc(Result);
      end;
    except
      lEvent.Stop;
      raise;
    end;
  end;
end;

function TmaxCron.Shutdown(const aTimeoutMs: Cardinal; const aPolicy: TmaxCronShutdownPolicy): Boolean;
var
  lSharedState: ICronSharedState;
  lWait: TStopwatch;
begin
  TInterlocked.Exchange(fShutdownRequested, 1);
  if fCronHostZoneRefreshDone <> nil then
    fCronHostZoneRefreshDone.SetEvent;
  Supports(fSharedState, ICronSharedState, lSharedState);
  if lSharedState <> nil then
    lSharedState.CloseAdmission;
  if fTimer <> nil then
    fTimer.Stop;

  if aPolicy in [TMaxCronShutdownPolicy.spCancel, TMaxCronShutdownPolicy.spForce] then
    Clear
  else
    AwaitRecoveryCommits;

  if lSharedState = nil then
    Exit(True);

  if aPolicy = TMaxCronShutdownPolicy.spForce then
    Exit((lSharedState.GetInFlightCount = 0) and (lSharedState.GetCallbackDepth = 0));

  lWait := TStopwatch.StartNew;
  repeat
    if (lSharedState.GetInFlightCount = 0) and
      (((aPolicy = TMaxCronShutdownPolicy.spWait) and (lSharedState.GetLiveCount = 0)) or
      ((aPolicy = TMaxCronShutdownPolicy.spCancel) and (lSharedState.GetCallbackDepth = 0))) then
      Exit(True);
    if lWait.ElapsedMilliseconds >= aTimeoutMs then
      Exit(False);
    if TThread.CurrentThread.ThreadID = MainThreadID then
      CheckSynchronize(1)
    else
      TThread.Sleep(1);
  until False;
end;

function TmaxCron.TryGetAutoDiagnostics(out aDiagnostics: TMaxCronAutoDiagnostics): Boolean;
var
  lAutoState: TAutoSchedulerState;
  lEffectiveEngine: TSchedulerEngine;
begin
  aDiagnostics := Default(TMaxCronAutoDiagnostics);
  aDiagnostics.ConfiguredEngine := SchedulerEngineToText(fSchedulerEngine);
  lEffectiveEngine := fSchedulerEngine;
  lAutoState := TAutoSchedulerState.asDisabled;
  Result := False;

  fAutoLock.Acquire;
  try
    if fSchedulerEngine = TSchedulerEngine.seAuto then
    begin
      Result := True;
      lEffectiveEngine := fAutoEffectiveEngine;
      lAutoState := fAutoState;
      aDiagnostics.LastSwitchReason := fAutoLastSwitchReason;
      aDiagnostics.SwitchCount := fAutoSwitchCount;
      aDiagnostics.EventCountEwma := fAutoEventCountEwma;
      aDiagnostics.DueDensityEwma := fAutoDueDensityEwma;
      aDiagnostics.DirtyRateEwma := fAutoDirtyRateEwma;
      aDiagnostics.ScanTickUsEwma := fAutoScanTickUsEwma;
      aDiagnostics.HeapTickUsEwma := fAutoHeapTickUsEwma;
      aDiagnostics.ScanBaselineUs := fAutoScanBaselineUs;
      aDiagnostics.CooldownTicks := fAutoCooldownTicks;
      aDiagnostics.TrialFailLevel := fAutoTrialFailLevel;
      aDiagnostics.TrialFailCooldownTicks := fAutoTrialFailCooldownTicks;
      PruneAutoSwitchHistoryLocked(fAutoControllerTick, fAutoConfig.SwitchBudgetWindowTicks);
      aDiagnostics.SwitchBudgetHits := fAutoSwitchBudgetHits;
      aDiagnostics.SwitchBudgetCooldownTicks := GetAutoSwitchBudgetCooldownTicksLocked(fAutoControllerTick);
      aDiagnostics.SwitchBudgetRecentSwitches := fAutoSwitchHistory.Count;
      aDiagnostics.SwitchBurstLevel := fAutoSwitchBurstLevel;
      aDiagnostics.ScanSampleTicks := fAutoScanSampleTicks;
      aDiagnostics.HeapSampleTicks := fAutoHeapSampleTicks;
      aDiagnostics.TicksSinceSwitch := fAutoTicksSinceSwitch;
    end;
  finally
    fAutoLock.Release;
  end;

  aDiagnostics.EffectiveEngine := SchedulerEngineToText(lEffectiveEngine);
  aDiagnostics.AutoState := AutoStateToText(lAutoState);
end;

function TmaxCron.TryGetWatchdogDiagnostics(out aDiagnostics: TMaxCronWatchdogDiagnostics): Boolean;
var
  lSharedState: ICronSharedState;
begin
  aDiagnostics := Default(TMaxCronWatchdogDiagnostics);

  fWatchdogLock.Acquire;
  try
    aDiagnostics.TickLagMs := fWatchdogTickLagMs;
    aDiagnostics.TickLagBreached := fWatchdogTickLagUs > Int64(fWatchdogMaxTickLagMs) * cCronUsPerMs;
    aDiagnostics.LastTickElapsedUs := fWatchdogLastTickElapsedUs;
    aDiagnostics.MaxTickLagMs := fWatchdogMaxTickLagMs;
    aDiagnostics.MaxQueueDepth := fWatchdogMaxQueueDepth;
    aDiagnostics.MaxInFlightCallbacks := fWatchdogMaxInFlightCallbacks;
    aDiagnostics.MaxSwitchChurn := fWatchdogMaxSwitchChurn;
  finally
    fWatchdogLock.Release;
  end;

  aDiagnostics.QueueDepth := TInterlocked.CompareExchange(fTickQueued, 0, 0);
  if Supports(fSharedState, ICronSharedState, lSharedState) then
    aDiagnostics.InFlightCallbacks := lSharedState.GetCallbackDepth
  else
    aDiagnostics.InFlightCallbacks := 0;
  aDiagnostics.SwitchChurn := GetWatchdogSwitchChurn;

  aDiagnostics.QueueDepthBreached := aDiagnostics.QueueDepth > aDiagnostics.MaxQueueDepth;
  aDiagnostics.InFlightCallbacksBreached := aDiagnostics.InFlightCallbacks > aDiagnostics.MaxInFlightCallbacks;
  aDiagnostics.SwitchChurnBreached := aDiagnostics.SwitchChurn > aDiagnostics.MaxSwitchChurn;
  aDiagnostics.AnyThresholdBreached :=
    aDiagnostics.TickLagBreached or
    aDiagnostics.QueueDepthBreached or
    aDiagnostics.InFlightCallbacksBreached or
    aDiagnostics.SwitchChurnBreached;

  Result := True;
end;

function TmaxCron.GetMetricsSnapshot: TMaxCronMetricsSnapshot;
var
  lAutoDiagnostics: TMaxCronAutoDiagnostics;
begin
  Result := Default(TMaxCronMetricsSnapshot);
  {$IFDEF MSWINDOWS}
  Result.CapturedAtUtc := CronSystemTimeZone.ToUniversalTime(Now, False);
  {$ELSE}
  Result.CapturedAtUtc := CronInstantUsToDateTime(CronPreciseUtcNowUs);
  {$ENDIF}
  Result.ConfiguredEngine := SchedulerEngineToText(fSchedulerEngine);
  Result.EffectiveEngine := Result.ConfiguredEngine;
  Result.AutoState := AutoStateToText(TAutoSchedulerState.asDisabled);

  if TryGetAutoDiagnostics(lAutoDiagnostics) then
  begin
    Result.EffectiveEngine := lAutoDiagnostics.EffectiveEngine;
    Result.AutoState := lAutoDiagnostics.AutoState;
    Result.AutoSwitchCount := lAutoDiagnostics.SwitchCount;
  end;

  fItemsLock.Acquire;
  try
    Result.TickEventsVisited := fTickEventsVisited;
    Result.HeapRebuildCount := fHeapRebuildCount;
  finally
    fItemsLock.Release;
  end;

  TryGetWatchdogDiagnostics(Result.Watchdog);
end;

procedure TmaxCron.RequestSharedRecoveryCheck;
begin
  TInterlocked.Exchange(fSharedRecoveryRequested, 1);
end;

procedure TmaxCron.CheckSharedRecovery(const aMonoUs: Int64);
var
  lCoordinator: IMaxCronRunCoordinator;
  lCoordinatorGeneration: Int64;
  lEvent: IMaxCronEvent;
  lCronEvent: TmaxCronEvent;
begin
  if (TInterlocked.CompareExchange(fHasRunCoordinator, 0, 0) = 0) or IsShutdownRequested then Exit;
  if TInterlocked.CompareExchange(fSharedRecoveryBusy, 1, 0) <> 0 then Exit;
  try
    if (TInterlocked.Exchange(fSharedRecoveryRequested, 0) = 0) and
      (aMonoUs < fNextSharedRecoveryMonoUs) then Exit;
    fNextSharedRecoveryMonoUs := aMonoUs + cCronSharedRecoveryIntervalUs;
    lCoordinator := GetRunCoordination(lCoordinatorGeneration);
    if lCoordinator = nil then Exit;
    for lEvent in Snapshot do
    begin
      if IsShutdownRequested then Break;
      if TryGetCronEvent(lEvent, lCronEvent) then
        lCronEvent.ProbeSharedRecovery(lCoordinator, lCoordinatorGeneration);
    end;
  finally
    TInterlocked.Exchange(fSharedRecoveryBusy, 0);
  end;
end;

procedure TmaxCron.DoTick;
var
  lClock: TIntervalPassClock;
begin
  if IsShutdownRequested then
    Exit;
  // Capture once before dispatch. Reading UTC before monotonic keeps due-to-UTC
  // projections conservative even when acquiring the sample itself takes time.
  lClock.UtcUs := SchedulerUtcNowUs;
  lClock.WallUs := SchedulerWallNowUs;
  lClock.MonoUs := SchedulerMonoNowUs;
  DispatchTickAt(lClock, True);
end;

procedure TmaxCron.DispatchTickAt(const aClock: TIntervalPassClock; const aCalendarOncePerSecond: Boolean);
var
  lKey: Int64;
  lDispatchError, lErrorToRaise: TObject;
begin
  lDispatchError := nil;
  try
    DoIntervalTickAt(aClock, lDispatchError);
    if aCalendarOncePerSecond then
    begin
      lKey := CronPassKey(aClock.UtcUs);
      if lKey <> TInterlocked.Read(fLastCronPassKey) then
      begin
        TInterlocked.Exchange(fLastCronPassKey, lKey);
        DoTickAtUs(aClock.UtcUs, lDispatchError);
      end;
    end else begin
      DoTickAtUs(aClock.UtcUs, lDispatchError);
    end;

    CheckSharedRecovery(aClock.MonoUs);
    if lDispatchError <> nil then
    begin
      lErrorToRaise := lDispatchError;
      lDispatchError := nil;
      raise lErrorToRaise;
    end;
  finally
    lDispatchError.Free;
  end;
end;

function TmaxCron.ComputeNextTickDelayUs: Int64;
var
  lUtcUs, lKey, lWakeUs, lDelayUs: Int64;
begin
  if IsShutdownRequested or (TInterlocked.CompareExchange(fTickQueued, 0, 0) <> 0) then
    Exit(High(Int64));
  if TInterlocked.CompareExchange(fIntervalWakesDirty, 0, 0) <> 0 then
    Exit(0);
  lUtcUs := SchedulerUtcNowUs;
  lKey := CronPassKey(lUtcUs);
  if lKey <> TInterlocked.Read(fLastCronPassKey) then
    Exit(0);
  Result := (lKey + 1) * cCronUsPerSecond + cCronPassOffsetUs - lUtcUs;
  if fIntervalQueue.TryPeek(lWakeUs) then
  begin
    lDelayUs := lWakeUs - SchedulerMonoNowUs;
    if lDelayUs < 0 then lDelayUs := 0;
    if lDelayUs < Result then Result := lDelayUs;
  end;
end;

procedure TmaxCron.SetIntervalWake(const aEventId, aWakeUs: Int64; const aHasDeadline: Boolean);
var
  lChanged: Boolean;
begin
  if not aHasDeadline then lChanged := fIntervalQueue.Remove(aEventId)
  else lChanged := fIntervalQueue.Upsert(aEventId, aWakeUs);
  if lChanged then WakeTimer;
end;

procedure RestoreIntervalWakeSingle(const aEvent: TmaxCronEvent);
begin
  aEvent.fLock.Acquire;
  try
    if ((aEvent.fScheduleKind = TmaxCronEvent.TCronScheduleKind.Interval) and aEvent.FEnabled) or
      aEvent.HasDetachedPendingLocked then
      aEvent.PublishIntervalWakeLocked;
  finally
    aEvent.fLock.Release;
  end;
end;

procedure TmaxCron.MarkIntervalWakesDirty;
begin
  TInterlocked.Exchange(fIntervalWakesDirty, 1);
  WakeTimer;
end;

procedure TmaxCron.RestoreIntervalWakes(const aSnapshot: TArray<IMaxCronEvent>);
var
  lEvent: TmaxCronEvent;
  lFirstError: TObject;
  i: Integer;
begin
  lFirstError := nil;
  for i := 0 to Length(aSnapshot) - 1 do
    if TryGetCronEvent(aSnapshot[i], lEvent) then
    try
      RestoreIntervalWakeSingle(lEvent);
    except
      TInterlocked.Exchange(fIntervalWakesDirty, 1);
      if lFirstError = nil then
        lFirstError := TObject(AcquireExceptionObject);
    end;
  if lFirstError <> nil then
    raise lFirstError;
end;

procedure TmaxCron.RestoreIntervalWakesByIds(const aIds: TList<Int64>);
var
  lEventIntf: IMaxCronEvent;
  lEvent: TmaxCronEvent;
  lFirstError: TObject;
  i, lIndex: Integer;
begin
  lFirstError := nil;
  for i := 0 to aIds.Count - 1 do
  begin
    lEventIntf := nil;
    fItemsLock.Acquire;
    try
      if fItemsById.TryGetValue(aIds[i], lIndex) then
        lEventIntf := fItems[lIndex];
    finally
      fItemsLock.Release;
    end;
    if (lEventIntf <> nil) and TryGetCronEvent(lEventIntf, lEvent) then
    try
      RestoreIntervalWakeSingle(lEvent);
    except
      TInterlocked.Exchange(fIntervalWakesDirty, 1);
      if lFirstError = nil then
        lFirstError := TObject(AcquireExceptionObject);
    end;
    lEventIntf := nil;
  end;
  if lFirstError <> nil then
    raise lFirstError;
end;

procedure TmaxCron.RepairIntervalWakesIfNeeded;
var
  lSnapshot: TArray<IMaxCronEvent>;
begin
  if TInterlocked.CompareExchange(fIntervalWakesDirty, 0, 1) <> 1 then Exit;
  try
    lSnapshot := Snapshot;
    RestoreIntervalWakes(lSnapshot);
  except
    TInterlocked.Exchange(fIntervalWakesDirty, 1);
    raise;
  end;
end;

procedure TmaxCron.ProcessIntervalSnapshot(const aSnapshot: TArray<IMaxCronEvent>;
  const aClock: TIntervalPassClock; var aDispatchError: TObject);
var
  lEvent: TmaxCronEvent;
  i: Integer;
begin
  try
    for i := 0 to Length(aSnapshot) - 1 do
      if TryGetCronEvent(aSnapshot[i], lEvent) then
        lEvent.ProcessIntervalDue(aClock, aDispatchError);
  finally
    RestoreIntervalWakes(aSnapshot);
  end;
end;

procedure TmaxCron.RunIntervalSnapshot(const aSnapshot: TArray<IMaxCronEvent>;
  const aClock: TIntervalPassClock; var aDispatchError: TObject);
begin
  try
    // Separate nested cleanup routines keep outer finally blocks active if wake reinsertion raises.
    ProcessIntervalSnapshot(aSnapshot, aClock, aDispatchError);
  finally
    LeaveTick;
  end;
end;

procedure TmaxCron.ExecuteIntervalTickIds(const aIds: TList<Int64>;
  const aClock: TIntervalPassClock; var aDispatchError: TObject);
var
  lSnapshot: TArray<IMaxCronEvent>;
  i, lIndex: Integer;
begin
  try
    SetLength(lSnapshot, aIds.Count);
  except
    try
      RestoreIntervalWakesByIds(aIds);
    except
      // Preserve the original snapshot allocation failure after best-effort wake restoration.
    end;
    raise;
  end;
  fItemsLock.Acquire;
  try
    for i := 0 to aIds.Count - 1 do
      if fItemsById.TryGetValue(aIds[i], lIndex) then
        lSnapshot[i] := fItems[lIndex];
    Inc(fTickDepth);
  finally
    fItemsLock.Release;
  end;
  RunIntervalSnapshot(lSnapshot, aClock, aDispatchError);
end;

procedure TmaxCron.DoIntervalTickAt(const aClock: TIntervalPassClock; var aDispatchError: TObject);
var
  lIds: TList<Int64>;
  lWakeUs: Int64;
begin
  if IsShutdownRequested then Exit;
  RepairIntervalWakesIfNeeded;
  if not fIntervalQueue.TryPeek(lWakeUs) or (lWakeUs > aClock.MonoUs) then Exit;
  lIds := TList<Int64>.Create;
  try
    // PopDue releases the leaf queue lock before acquiring fItemsLock.
    fIntervalQueue.PopDue(aClock.MonoUs, lIds);
    ExecuteIntervalTickIds(lIds, aClock, aDispatchError);
  finally
    lIds.Free;
  end;
end;

procedure TmaxCron.WakeTimer;
begin
  if fTimer <> nil then
    fTimer.Wake;
end;

function TmaxCron.GetActiveTimerResolution: TmaxCronTimerResolution;
begin
  case fTimer.GetResolution of
    TCronWaitResolution.HighResolution: Result := trHighResolution;
    TCronWaitResolution.TimerPeriod: Result := trTimerPeriod;
  else
    Result := trSystemDefault;
  end;
end;

procedure TmaxCron.DoTickAtUs(const aNowUtcUs: TCronInstantUs; var aDispatchError: TObject);
var
  lElapsedMicroseconds: Int64;
  lElapsedTicks: Int64;
  lEngineUsed: TSchedulerEngine;
  lEventCount: Integer;
  lDueCount: Integer;
  lStartTicks: Int64;
  lWallUs: TCronInstantUs;
  lHostZone: ICronZoneRules;
  lSharedState: ICronSharedState;
  lPreReadRev, lHostZoneRev: Int64;
begin
  if IsShutdownRequested then
    Exit;

  lSharedState := nil;
  Supports(fSharedState, ICronSharedState, lSharedState);
  CronBeginZonePeriodMemo;
  try
    repeat
      if IsShutdownRequested then
        Exit;
      if lSharedState <> nil then
        lPreReadRev := lSharedState.GetCronHostZoneRevision
      else
        lPreReadRev := 0;
      lHostZone := CronSystemZoneRules;
      {$IFDEF MAXCRON_TESTS}
      if Assigned(gMaxCronAfterResolveHostZoneHook) then
        gMaxCronAfterResolveHostZoneHook(Self);
      {$ENDIF}
    until RefreshCronHostZone(lHostZone, lPreReadRev, lHostZoneRev);
    lDueCount := 0;
    lEventCount := 0;
    lWallUs := SchedulerUtcNowUs;

    if fSchedulerEngine = TSchedulerEngine.seAuto then
    begin
      fAutoLock.Acquire;
      try
        lEngineUsed := fAutoEffectiveEngine;
      finally
        fAutoLock.Release;
      end;

      fItemsLock.Acquire;
      try
        lEventCount := fItems.Count;
      finally
        fItemsLock.Release;
      end;
    end else
      lEngineUsed := fSchedulerEngine;

    lStartTicks := TStopwatch.GetTimeStamp;

    case fSchedulerEngine of
      TSchedulerEngine.seHeap:
        DoTickAtHeap(aNowUtcUs, lHostZone, lHostZoneRev, lDueCount, aDispatchError);
      TSchedulerEngine.seShadow:
        begin
          ValidateShadowParity(aNowUtcUs);
          DoTickAtHeap(aNowUtcUs, lHostZone, lHostZoneRev, lDueCount, aDispatchError);
          lEngineUsed := TSchedulerEngine.seHeap;
        end;
      TSchedulerEngine.seAuto:
        case lEngineUsed of
          TSchedulerEngine.seHeap:
            DoTickAtHeap(aNowUtcUs, lHostZone, lHostZoneRev, lDueCount, aDispatchError);
        else
          DoTickAtScan(aNowUtcUs, lHostZone, lHostZoneRev, lDueCount, aDispatchError);
        end;
    else
      DoTickAtScan(aNowUtcUs, lHostZone, lHostZoneRev, lDueCount, aDispatchError);
    end;

    if aDispatchError <> nil then
      Exit;

    lElapsedTicks := TStopwatch.GetTimeStamp - lStartTicks;
    if lElapsedTicks < 0 then
      lElapsedTicks := 0;
    if TStopwatch.Frequency > 0 then
      lElapsedMicroseconds := (lElapsedTicks * 1000000) div TStopwatch.Frequency
    else
      lElapsedMicroseconds := 0;

    UpdateWatchdogAfterTick(aNowUtcUs, lWallUs, lElapsedMicroseconds);

    if fSchedulerEngine = TSchedulerEngine.seAuto then
      EvaluateAutoController(lEngineUsed, lEventCount, lDueCount, lElapsedMicroseconds);
  finally
    CronEndZonePeriodMemo;
  end;
end;

procedure TmaxCron.DoTickAtScan(const aNowUs: TCronInstantUs; const aHostZone: ICronZoneRules;
  const aHostZoneRev: Int64; out aDueCount: Integer; var aDispatchError: TObject);
var
  x: Integer;
  lSnapshot: TArray<IMaxCronEvent>;
  lDepthIncreased: Boolean;
  lDueAtUs: Int64;
  lEvent: TmaxCronEvent;
  lId: Int64;
begin
  aDueCount := 0;
  lDepthIncreased := False;
  try
    fItemsLock.Acquire;
    try
      Inc(fTickDepth);
      lDepthIncreased := True;
      SetLength(lSnapshot, fItems.Count);
      for x := 0 to fItems.Count - 1 do
        lSnapshot[x] := fItems[x];
      Inc(fTickEventsVisited, Length(lSnapshot));
    finally
      fItemsLock.Release;
    end;

    for x := 0 to Length(lSnapshot) - 1 do
      if TryGetCronEvent(lSnapshot[x], lEvent) then
      begin
        if lEvent.TryGetHeapScheduleSnapshot(lId, lDueAtUs) then
        begin
          if lDueAtUs <= aNowUs then
            Inc(aDueCount);
        end;
        lEvent.checkTimer(aNowUs, aHostZone, aHostZoneRev, aDispatchError);
      end;
  finally
    if lDepthIncreased then
    begin
      LeaveTick;
    end;
  end;
end;

procedure TmaxCron.DoTickAtHeap(const aNowUs: TCronInstantUs; const aHostZone: ICronZoneRules;
  const aHostZoneRev: Int64; out aDueCount: Integer; var aDispatchError: TObject);
type
  THeapRescheduleEntry = record
    Event: TmaxCronEvent;
    EventId: Int64;
    DueAtUs: Int64;
  end;
var
  lDepthIncreased, lPopped, lCompletedBatch: Boolean;
  lDueEvents: TArray<TmaxCronEvent>;
  lDueEventCount: Integer;
  lReschedules: TArray<THeapRescheduleEntry>;
  lRescheduleCount: Integer;
  lEntry: TCronHeapEntry;
  lRescheduleEntry: THeapRescheduleEntry;
  lEventItem: IMaxCronEvent;
  lEvent: TmaxCronEvent;
  lDueEvent: TmaxCronEvent;
  lIndex: Integer;
  lId: Int64;
  lDueAtUs: Int64;
  lCurrentLength: Integer;

  procedure EnsureDueEventsCapacity;
  begin
    if lDueEventCount < Length(lDueEvents) then
      Exit;

    lCurrentLength := Length(lDueEvents);
    if lCurrentLength = 0 then
      SetLength(lDueEvents, 16)
    else
      SetLength(lDueEvents, lCurrentLength * 2);
  end;

  procedure EnsureReschedulesCapacity;
  begin
    if lRescheduleCount < Length(lReschedules) then
      Exit;

    lCurrentLength := Length(lReschedules);
    if lCurrentLength = 0 then
      SetLength(lReschedules, 16)
    else
      SetLength(lReschedules, lCurrentLength * 2);
  end;
begin
  aDueCount := 0;
  lDepthIncreased := False;
  lPopped := False;
  lCompletedBatch := False;
  lDueEventCount := 0;
  lRescheduleCount := 0;
  try
    fItemsLock.Acquire;
    try
      Inc(fTickDepth);
      lDepthIncreased := True;
      if TInterlocked.Exchange(fHeapDirty, 0) = 1 then
      try
        RebuildHeapLocked;
      except
        MarkHeapDirty;
        raise;
      end;

      while HeapPeekLocked(lEntry) and (lEntry.DueAtUs <= aNowUs) do
      begin
        HeapPopLocked(lEntry);
        lPopped := True;
        Inc(fTickEventsVisited);
        if not TryGetEventByIdLocked(lEntry.EventId, lEventItem) then
          Continue;
        if not TryGetCronEvent(lEventItem, lEvent) then
          Continue;
        if not lEvent.IsHeapScheduleCurrent(lEntry.DueAtUs) then
          Continue;
        EnsureDueEventsCapacity;
        lDueEvents[lDueEventCount] := lEvent;
        Inc(lDueEventCount);
      end;
    finally
      fItemsLock.Release;
    end;

    for lIndex := 0 to lDueEventCount - 1 do
    begin
      Inc(aDueCount);
      lDueEvent := lDueEvents[lIndex];
      lDueEvent.checkTimer(aNowUs, aHostZone, aHostZoneRev, aDispatchError);
      if not lDueEvent.TryGetHeapScheduleSnapshot(lId, lDueAtUs) then
        Continue;

      lRescheduleEntry.Event := lDueEvent;
      lRescheduleEntry.EventId := lId;
      lRescheduleEntry.DueAtUs := lDueAtUs;
      EnsureReschedulesCapacity;
      lReschedules[lRescheduleCount] := lRescheduleEntry;
      Inc(lRescheduleCount);
    end;

    if lRescheduleCount > 0 then
    begin
      fItemsLock.Acquire;
      try
        if TInterlocked.CompareExchange(fHeapDirty, 0, 0) = 0 then
        begin
          for lIndex := 0 to lRescheduleCount - 1 do
          begin
            lRescheduleEntry := lReschedules[lIndex];
            lEvent := lRescheduleEntry.Event;
            if lEvent = nil then
              Continue;
            if lEvent.IsHeapScheduleCurrent(lRescheduleEntry.DueAtUs) then
              HeapPushLocked(lRescheduleEntry.DueAtUs, lRescheduleEntry.EventId);
          end;
        end;
      finally
        fItemsLock.Release;
      end;
    end;
    lCompletedBatch := True;
  finally
    if not lCompletedBatch and lPopped then
      MarkHeapDirty;
    if lDepthIncreased then
    begin
      LeaveTick;
    end;
  end;
end;

{$IFDEF MAXCRON_TESTS}
procedure SetMaxCronNamedFastPathForTests(const aEnabled: Boolean);
begin
  gMaxCronNamedFastPathForTests := aEnabled;
end;

function FindMaxCronNamedInstantForTests(const aEvent: IMaxCronEvent; const aBaseUtcMs: Int64;
  out aUtcMs: Int64): Integer;
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected a maxCron event');
  lEvent.fLock.Acquire;
  try
    Result := Ord(lEvent.FindNextDueUtc(aBaseUtcMs, CronSystemZoneRules, aUtcMs));
  finally
    lEvent.fLock.Release;
  end;
end;

function FindMaxCronNamedSearchForTests(const aEvent: IMaxCronEvent; const aBaseUtcMs: Int64;
  out aUtcMs, aProvenUtcMs: Int64; out aSteps: Integer): Integer;
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected a maxCron event');
  lEvent.fLock.Acquire;
  try
    Result := Ord(lEvent.QueryDueUtcLocked(aBaseUtcMs, CronSystemZoneRules, aUtcMs, aSteps));
    aProvenUtcMs := aBaseUtcMs;
    if Result = Ord(fnsSearchLimitReached) then
    begin
      aProvenUtcMs := aUtcMs;
      aUtcMs := 0;
    end;
  finally
    lEvent.fLock.Release;
  end;
end;

procedure GetMaxCronNamedSearchForTests(const aEvent: IMaxCronEvent; out aCalls, aAttempts: Integer);
var
  lEvent: TmaxCronEvent;
begin
  if not TryGetCronEvent(aEvent, lEvent) then raise Exception.Create('Expected a maxCron event');
  lEvent.fLock.Acquire;
  try
    aCalls := lEvent.fNamedSearchCalls;
    aAttempts := lEvent.fNamedSearchAttempts + lEvent.fNamedFastSearchAttempts;
  finally
    lEvent.fLock.Release;
  end;
end;

procedure TmaxCron.TickAtUs(const aNowUs: TCronInstantUs);
var
  lClock: TIntervalPassClock;
begin
  lClock.UtcUs := WallUsToUtcUsForTests(aNowUs);
  lClock.WallUs := aNowUs;
  lClock.MonoUs := SchedulerMonoNowUs;
  DispatchTickAt(lClock, False);
end;

procedure TmaxCron.TickAtUtcUs(const aUtcUs: TCronInstantUs);
var
  lClock: TIntervalPassClock;
begin
  lClock.UtcUs := aUtcUs;
  lClock.WallUs := UtcUsToWallUs(aUtcUs);
  lClock.MonoUs := SchedulerMonoNowUs;
  DispatchTickAt(lClock, False);
end;

procedure TmaxCron.TickAt(const aNow: TDateTime);
begin
  TickAtUs(CronDateTimeToInstantUs(aNow));
end;

procedure TmaxCron.StartTimerForTests(const aIntervalMs: Cardinal);
begin
  if fTimer <> nil then
  begin
    TInterlocked.Exchange(fLastCronPassKey, CronPassKey(SchedulerUtcNowUs));
    fTimer.Start(aIntervalMs);
  end;
end;

procedure TmaxCron.SetTimerWaitHookForTests(const aHook: TCronTestWaitHook);
begin
  if fTimer <> nil then
    fTimer.SetWaitHookForTests(aHook);
end;

procedure TmaxCron.GetTimerDiagnosticsForTests(out aTicksDelivered, aSpinGuardHits, aTickExceptions: UInt64);
var
  lDiagnostics: TCronTickSourceDiagnostics;
begin
  lDiagnostics := fTimer.GetDiagnostics;
  aTicksDelivered := lDiagnostics.TicksDelivered;
  aSpinGuardHits := lDiagnostics.SpinGuardHits;
  aTickExceptions := lDiagnostics.TickExceptions;
end;

procedure TmaxCron.ResetTickMetricsForTests;
begin
  fTickEventsVisited := 0;
  fHeapRebuildCount := 0;
end;

procedure TmaxCron.GetTickMetricsForTests(out aEventsVisited: UInt64; out aHeapRebuilds: UInt64);
begin
  aEventsVisited := fTickEventsVisited;
  aHeapRebuilds := fHeapRebuildCount;
end;

procedure TmaxCron.GetEngineStateForTests(out aConfiguredEngine: string; out aEffectiveEngine: string;
  out aAutoState: string; out aSwitchCount: UInt64);
var
  lEffectiveEngine: TSchedulerEngine;
  lAutoState: TAutoSchedulerState;
begin
  aConfiguredEngine := SchedulerEngineToText(fSchedulerEngine);
  lEffectiveEngine := fSchedulerEngine;
  lAutoState := TAutoSchedulerState.asDisabled;
  aSwitchCount := 0;

  fAutoLock.Acquire;
  try
    if fSchedulerEngine = TSchedulerEngine.seAuto then
    begin
      lEffectiveEngine := fAutoEffectiveEngine;
      lAutoState := fAutoState;
      aSwitchCount := fAutoSwitchCount;
    end;
  finally
    fAutoLock.Release;
  end;

  aEffectiveEngine := SchedulerEngineToText(lEffectiveEngine);
  aAutoState := AutoStateToText(lAutoState);
end;
{$ENDIF}

procedure TmaxCron.QueueTick;
var
  lSharedState: ICronSharedState;
begin
  if IsShutdownRequested then
    Exit;

  if TInterlocked.CompareExchange(fTickQueued, 1, 0) <> 0 then
    Exit;

  if not Supports(fSharedState, ICronSharedState, lSharedState) then
  begin
    TInterlocked.Exchange(fTickQueued, 0);
    Exit;
  end;

  try
    // WARNING: queued main-thread dispatch requires an active main-thread message pump.
    {$IFDEF ForceQueueNotAvailable}
    TThread.Queue(nil,
    {$ELSE}
    TThread.ForceQueue(nil,
    {$ENDIF}
      procedure
      begin
        lSharedState.ExecuteQueuedTick;
      end);
  except
    lSharedState.ResetTickQueued;
    raise;
  end;
end;

procedure TmaxCron.TimerTimer(Sender: TObject);
begin
  if IsShutdownRequested then
    Exit;

  if fActiveTimerBackend = TmaxCronTimerBackend.ctPortable then
  begin
    DoTick;
    Exit;
  end;

  QueueTick;
end;

function MakePreview(const SchedulePlan: string; out Dates: TDates; Limit: integer = 100): boolean;
begin
  Result := MakePreview(SchedulePlan, cdMaxCron, Dates, Limit);
end;

function MakePreview(const SchedulePlan: string; const Dialect: TmaxCronDialect; out Dates: TDates;
  Limit: integer = 100): boolean;
var
  scheduler: TCronSchedulePlan;
begin
  scheduler := TCronSchedulePlan.Create;
  try
    scheduler.Dialect := Dialect;
    scheduler.Parse(SchedulePlan);
    scheduler.GetNextOccurrences(Limit, CronLocalNowDateTime, Dates);
    Result := True;
  finally
    scheduler.Free;
  end;
end;

procedure TmaxCronEvent.SetOnScheduleProc(const aValue: TmaxCronNotifyProc);
var
  lPrevious: TmaxCronNotifyProc;
begin
  fLock.Acquire;
  try
    if fDiscardedUnpublished then Exit;
    Inc(fRecoveryConfigurationGeneration);
    lPrevious := FOnScheduleProc;
    FOnScheduleProc := aValue;
  finally
    fLock.Release;
  end;
  lPrevious := nil;
end;

procedure TmaxCronEvent.SetOnDeadLetterProc(const aValue: TmaxCronDeadLetterProc);
var
  lPrevious: TmaxCronDeadLetterProc;
begin
  fLock.Acquire;
  try
    if fDiscardedUnpublished then Exit;
    lPrevious := FOnDeadLetterProc;
    FOnDeadLetterProc := aValue;
  finally
    fLock.Release;
  end;
  lPrevious := nil;
end;

function TmaxCron.Add(const aName, aEventPlan: string;
  const aOnScheduleEvent: TmaxCronNotifyEvent): IMaxCronEvent;
begin
  Result := Add(aName);
  try
    Result.EventPlan := aEventPlan;
    Result.OnScheduleEvent := aOnScheduleEvent;
  except
    Delete(Result);
    raise;
  end;
end;

function TmaxCron.Add(const aName, aEventPlan: string;
  const aOnScheduleEvent: TmaxCronNotifyProc): IMaxCronEvent;
begin
  Result := Add(aName);
  try
    Result.EventPlan := aEventPlan;
    Result.OnScheduleProc := aOnScheduleEvent;
  except
    Delete(Result);
    raise;
  end;
end;

procedure TmaxCronEvent.SetInvokeMode(const Value: TmaxCronInvokeMode);
begin
  fLock.Acquire;
  try
    if fInvokeMode <> Value then Inc(fRecoveryConfigurationGeneration);
    fInvokeMode := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetOverlapMode(const Value: TmaxCronOverlapMode);
begin
  fLock.Acquire;
  try
    fOverlapMode := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetDayMatchMode(const Value: TmaxCronDayMatchMode);
begin
  ApplyDayMatchMode(Value, False);
end;

procedure TmaxCronEvent.ApplyDayMatchMode(const aValue: TmaxCronDayMatchMode; const aDefaultOnly: Boolean);
var
  lMode: TmaxCronDayMatchMode;
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
  lOldCachedPlan: TCronSchedulePlan;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lOldCachedPlan := nil;
  fLock.Acquire;
  try
    repeat
      if aDefaultOnly and (fPendingDestroy or (fDayMatchMode <> TmaxCronDayMatchMode.dmDefault)) then Exit;
      if not ScheduleClockReadyLocked(
        CronBootstrapClockLocked(FEnabled and (fScheduleKind = TCronScheduleKind.Cron)), lSample) then Continue;
      lMode := aValue;
      if lMode = TmaxCronDayMatchMode.dmDefault then
        if (fSharedState = nil) or not fSharedState.TryGetDefaultDayMatchMode(lMode) then
          lMode := TmaxCronDayMatchMode.dmAnd;
      if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
      begin
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if lEffContinuationKind = TCronContinuationKind.cckRearm then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        lOverrides := Default(TCronSearchOverrides);
        lOverrides.OverrideDayMatchMode := True;
        lOverrides.DayMatchMode := lMode;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;

    fDayMatchMode := aValue;
    fScheduler.DayMatchMode := lMode;
    InvalidateCachedSearchPlanLocked(lOldCachedPlan);
    Inc(fCronEligibilityRevision);
    CancelPendingRearmLocked(@lDeferredZones);
    if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
    begin
      Inc(fScheduleGeneration);
      MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lOldCachedPlan.Free;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.SetMisfirePolicy(const Value: TmaxCronMisfirePolicy);
begin
  fLock.Acquire;
  try
    if fMisfirePolicy = Value then Exit;
    Inc(fScheduleGeneration);
    fMisfirePolicy := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetRetryMaxAttempts(const Value: Integer);
begin
  fLock.Acquire;
  try
    if Value < 0 then
      fRetryMaxAttempts := 0
    else if Value > 1024 then
      fRetryMaxAttempts := 1024
    else
      fRetryMaxAttempts := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetRetryInitialDelayMs(const Value: Cardinal);
begin
  fLock.Acquire;
  try
    fRetryInitialDelayMs := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetRetryBackoffMultiplier(const Value: Double);
begin
  fLock.Acquire;
  try
    if Value < 1.0 then
      fRetryBackoffMultiplier := 1.0
    else if Value > 16.0 then
      fRetryBackoffMultiplier := 16.0
    else
      fRetryBackoffMultiplier := Value;
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.SetRetryMaxDelayMs(const Value: Cardinal);
begin
  fLock.Acquire;
  try
    fRetryMaxDelayMs := Value;
  finally
    fLock.Release;
  end;
end;

procedure SortExcludedDateSerials(var aDates: TArray<Integer>; const aCount: Integer);
var
  lLast, lLargest: Integer;

  procedure SiftDown(const aRoot, aLength: Integer);
  var
    lRoot, lChild, lDate: Integer;
  begin
    lRoot := aRoot;
    lDate := aDates[lRoot];
    while lRoot < aLength div 2 do
    begin
      lChild := 2 * lRoot + 1;
      if (lChild + 1 < aLength) and (aDates[lChild + 1] > aDates[lChild]) then
        Inc(lChild);
      if aDates[lChild] <= lDate then Break;
      aDates[lRoot] := aDates[lChild];
      lRoot := lChild;
    end;
    aDates[lRoot] := lDate;
  end;

begin
  // The Delphi RTL quicksort can take quadratic time on user-supplied orderings.
  for lLast := aCount div 2 - 1 downto 0 do
    SiftDown(lLast, aCount);
  for lLast := aCount - 1 downto 1 do
  begin
    lLargest := aDates[0];
    aDates[0] := aDates[lLast];
    aDates[lLast] := lLargest;
    SiftDown(0, lLast);
  end;
end;

procedure TmaxCronEvent.ParseExcludedDatesCsv(const aValue: string; out aDateSerials: TArray<Integer>);
var
  lDates: TArray<Integer>;
  lStart, lSeparator, lIndex, lCount, lUnique: Integer;

  procedure AppendDate(const aText: string);
  var
    lToken: string;
    lYear, lMonth, lDay, lDash1, lDash2: Integer;
    lDate: TDateTime;
  begin
    lToken := Trim(aText);
    if lToken = '' then Exit;
    lDash1 := Pos('-', lToken);
    lDash2 := LastDelimiter('-', lToken);
    if (Length(lToken) <> 10) or (lDash1 <> 5) or (lDash2 <> 8) then
      raise Exception.Create('Invalid excluded date; expected YYYY-MM-DD');
    lYear := CronStrToInt(Copy(lToken, 1, 4));
    lMonth := CronStrToInt(Copy(lToken, 6, 2));
    lDay := CronStrToInt(Copy(lToken, 9, 2));
    lDate := EncodeDate(lYear, lMonth, lDay);
    if lCount = Length(lDates) then
    begin
      if lCount = 0 then
        SetLength(lDates, 16)
      else
        SetLength(lDates, 2 * lCount);
    end;
    lDates[lCount] := CronFloorDiv(CronDateTimeToMs(lDate), cCronMsPerDay);
    Inc(lCount);
  end;

begin
  SetLength(aDateSerials, 0);
  lCount := 0;
  lStart := 1;
  while lStart <= Length(aValue) do
  begin
    lSeparator := Pos(',', aValue, lStart);
    if lSeparator = 0 then
    begin
      AppendDate(Copy(aValue, lStart, MaxInt));
      Break;
    end;
    AppendDate(Copy(aValue, lStart, lSeparator - lStart));
    if lSeparator = Length(aValue) then Break;
    lStart := lSeparator + 1;
  end;
  if lCount = 0 then Exit;

  SortExcludedDateSerials(lDates, lCount);
  lUnique := 1;
  for lIndex := 1 to lCount - 1 do
    if lDates[lIndex] <> lDates[lUnique - 1] then
    begin
      lDates[lUnique] := lDates[lIndex];
      Inc(lUnique);
    end;
  SetLength(lDates, lUnique);
  aDateSerials := lDates;
  {$IFOPT C+}
  for lIndex := 1 to High(aDateSerials) do
    Assert(aDateSerials[lIndex - 1] < aDateSerials[lIndex]);
  {$ENDIF}
end;


function TmaxCronEvent.TryParseTimeZone(const aValue: string; out aKind: TCronTimeZoneKind;
  out aOffsetMinutes: Integer; out aNormalized: string): Boolean;
var
  lText: string;
  lSign: Integer;
  lOffsetText: string;
  lColonPos: Integer;
  lSecondColonPos: Integer;
  lHoursText: string;
  lMinutesText: string;
  lHours: Integer;
  lMinutes: Integer;
  lIndex: Integer;
begin
  lText := CronUpperAscii(Trim(aValue));
  if (lText = '') or (lText = 'LOCAL') then
  begin
    aKind := TCronTimeZoneKind.ctzLocal;
    aOffsetMinutes := 0;
    aNormalized := 'LOCAL';
    Exit(True);
  end;

  if (lText = 'UTC') or (lText = 'Z') then
  begin
    aKind := TCronTimeZoneKind.ctzUtc;
    aOffsetMinutes := 0;
    aNormalized := 'UTC';
    Exit(True);
  end;

  if (Copy(lText, 1, 3) <> 'UTC') or (Length(lText) < 5) then
    Exit(False);

  if lText[4] = '+' then
    lSign := 1
  else if lText[4] = '-' then
    lSign := -1
  else
    Exit(False);

  lOffsetText := Copy(lText, 5, MaxInt);
  lColonPos := Pos(':', lOffsetText);
  if lColonPos > 0 then
  begin
    lSecondColonPos := PosEx(':', lOffsetText, lColonPos + 1);
    if lSecondColonPos > 0 then
      Exit(False);

    lHoursText := Copy(lOffsetText, 1, lColonPos - 1);
    lMinutesText := Copy(lOffsetText, lColonPos + 1, MaxInt);
    if (Length(lHoursText) < 1) or (Length(lHoursText) > 2) then
      Exit(False);
    if Length(lMinutesText) <> 2 then
      Exit(False);

    for lIndex := 1 to Length(lHoursText) do
      if (lHoursText[lIndex] < '0') or (lHoursText[lIndex] > '9') then
        Exit(False);
    for lIndex := 1 to Length(lMinutesText) do
      if (lMinutesText[lIndex] < '0') or (lMinutesText[lIndex] > '9') then
        Exit(False);

    lHours := CronStrToInt(lHoursText);
    lMinutes := CronStrToInt(lMinutesText);
  end else begin
    if (Length(lOffsetText) < 1) or (Length(lOffsetText) > 2) then
      Exit(False);
    for lIndex := 1 to Length(lOffsetText) do
      if (lOffsetText[lIndex] < '0') or (lOffsetText[lIndex] > '9') then
        Exit(False);

    lHours := CronStrToInt(lOffsetText);
    lMinutes := 0;
  end;

  if (lHours < 0) or (lHours > 14) then
    Exit(False);
  if (lMinutes < 0) or (lMinutes > 59) then
    Exit(False);
  if (lHours = 14) and (lMinutes <> 0) then
    Exit(False);

  aKind := TCronTimeZoneKind.ctzFixedOffset;
  aOffsetMinutes := lSign * (lHours * 60 + lMinutes);
  aNormalized := Format('UTC%s%.2d:%.2d', [IfThen(lSign >= 0, '+', '-'), lHours, lMinutes]);
  Result := True;
end;

procedure TmaxCronEvent.SetTimeZoneId(const Value: string);
var
  lKind: TCronTimeZoneKind;
  lOffsetMinutes: Integer;
  lNormalized, lError, lRoot, lName: string;
  lZone: ICronZoneRules;
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  if not TryParseTimeZone(Value, lKind, lOffsetMinutes, lNormalized) then
  begin
    lName := Trim(Value);
    if not IsCronZoneNameSyntax(lName) then
      raise Exception.CreateFmt('Invalid timezone "%s"; expected LOCAL, UTC, UTC+/-HH[:MM] or an IANA name such as Europe/Warsaw', [Value]);
    lRoot := CronZoneDataRoot;
    if not TryResolveCronZone(lName, lRoot, lZone, lNormalized, lError) then
      raise Exception.CreateFmt('Unknown timezone "%s": %s', [Value, lError]);
    lKind := TCronTimeZoneKind.ctzNamed;
    lOffsetMinutes := 0;
  end;

  if (lKind = TCronTimeZoneKind.ctzUtc) or (lKind = TCronTimeZoneKind.ctzFixedOffset) then
    lZone := CreateCronZone(lNormalized, TCronFixedZoneSource.Create(Int64(lOffsetMinutes) * 60000));
  lOverrides.OverrideTimeZone := True;
  lOverrides.TimeZoneKind := lKind;
  lOverrides.EventZone := lZone;
  fLock.Acquire;
  try
    repeat
      if fTimeZoneId = lNormalized then
        Exit;
      if not ScheduleClockReadyLocked(
        CronBootstrapClockLocked(FEnabled and (fScheduleKind = TCronScheduleKind.Cron)), lSample) then Continue;
      if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
      begin
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if lEffContinuationKind = TCronContinuationKind.cckRearm then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    fTimeZoneId := lNormalized;
    fTimeZoneKind := lKind;
    lDeferredZones.MoveIntoLocked(fEventZone, lZone);
    Inc(fCronEligibilityRevision);
    CancelPendingRearmLocked(@lDeferredZones);
    fNextDueUtcMs := Low(Int64);

    if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
    begin
      Inc(fScheduleGeneration);
      MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
    Finalize(lOverrides.EventZone);
    Finalize(lZone);
  end;
end;

procedure TmaxCronEvent.SetDstSpringPolicy(const Value: TmaxCronDstSpringPolicy);
var
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.OverrideDstSpring := True;
  lOverrides.DstSpringPolicy := Value;
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  fLock.Acquire;
  try
    repeat
      if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
      begin
        if not ScheduleClockReadyLocked(CronBootstrapClockLocked, lSample) then Continue;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if lEffContinuationKind = TCronContinuationKind.cckRearm then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    fDstSpringPolicy := Value;
    Inc(fCronEligibilityRevision);
    CancelPendingRearmLocked(@lDeferredZones);
    if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
    begin
      Inc(fScheduleGeneration);
      MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.SetDstFallPolicy(const Value: TmaxCronDstFallPolicy);
var
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.OverrideDstFall := True;
  lOverrides.DstFallPolicy := Value;
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  fLock.Acquire;
  try
    repeat
      if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
      begin
        if not ScheduleClockReadyLocked(CronBootstrapClockLocked, lSample) then Continue;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if lEffContinuationKind = TCronContinuationKind.cckRearm then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    fDstFallPolicy := Value;
    Inc(fCronEligibilityRevision);
    CancelPendingRearmLocked(@lDeferredZones);

    if FEnabled and (fScheduleKind = TCronScheduleKind.Cron) then
    begin
      Inc(fScheduleGeneration);
      MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.SetWeekdaysOnly(const Value: Boolean);
var
  lReset, lRearm: Boolean;
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.OverrideWeekdaysOnly := True;
  lOverrides.WeekdaysOnly := Value;
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lRearm := False;
  fLock.Acquire;
  try
    repeat
      lReset := CanResetCronExclusionsLocked;
      if not ScheduleClockReadyLocked(CronBootstrapClockLocked(lReset), lSample) then Continue;
      if lReset then
      begin
        lRearm := not FEnabled;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if not lRearm and (lEffContinuationKind = TCronContinuationKind.cckRearm) then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    fWeekdaysOnly := Value;
    Inc(fCronEligibilityRevision);
    if not lReset then
      CancelPendingRearmLocked(@lDeferredZones)
    else begin
      Inc(fScheduleGeneration);
      if not lRearm then CancelPendingRearmLocked(@lDeferredZones);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, lRearm,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.SetExcludedDatesCsv(const Value: string);
var
  lDates: TArray<Integer>;
  lIndex: Integer;
  lReset, lRearm: Boolean;
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lRearm := False;
  ParseExcludedDatesCsv(Value, lDates);
  lOverrides.OverrideExcludedDates := True;
  lOverrides.ExcludedDateSerials := lDates;
  fLock.Acquire;
  try
    repeat
      lReset := CanResetCronExclusionsLocked;
      if not ScheduleClockReadyLocked(CronBootstrapClockLocked(lReset), lSample) then Continue;
      if lReset then
      begin
        lRearm := not FEnabled;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if not lRearm and (lEffContinuationKind = TCronContinuationKind.cckRearm) then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    fExcludedDatesCsv := Trim(Value);
    SetLength(fExcludedDateSerials, Length(lDates));
    for lIndex := 0 to Length(lDates) - 1 do
      fExcludedDateSerials[lIndex] := lDates[lIndex];
    Inc(fCronEligibilityRevision);
    if not lReset then
      CancelPendingRearmLocked(@lDeferredZones)
    else begin
      Inc(fScheduleGeneration);
      if not lRearm then CancelPendingRearmLocked(@lDeferredZones);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, lRearm,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

function TmaxCronEvent.GetHolidayCalendar: IMaxCronHolidayCalendar;
var
  lReference: ICronHolidayReference;
begin
  fLock.Acquire;
  try
    lReference := fHolidayReference;
  finally
    fLock.Release;
  end;
  if lReference <> nil then Result := lReference.GetCalendar
  else Result := nil;
end;

procedure TmaxCronEvent.SetHolidayCalendar(const aValue: IMaxCronHolidayCalendar);
var
  lNewReference, lPrevious: ICronHolidayReference;
  lSource: IMaxCronHolidayDaySetSource;
  lRejected: IMaxCronHolidayCalendar;
  lId: string;
  lDays, lOldDays: TMaxCronHolidayDaySet;
  lDiscarded, lReset, lRearm: Boolean;
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lRearm := False;
  lDays := Default(TMaxCronHolidayDaySet);
  lOldDays := Default(TMaxCronHolidayDaySet);
  if aValue <> nil then
  begin
    fLock.Acquire;
    try
      lDiscarded := fDiscardedUnpublished;
    finally
      fLock.Release;
    end;
    if lDiscarded then
    begin
      // Retire a directly supplied object without evaluating its calendar.
      lRejected := aValue;
      Finalize(lRejected);
      Exit;
    end;
    lId := aValue.Id;
    if Trim(lId) = '' then
      raise EMaxCronHolidayError.Create(rsHolidayCalendarIdRequired);
    if Supports(aValue, IMaxCronHolidayDaySetSource, lSource) then
      lDays := lSource.GetDaySet
    else
      lDays := SnapshotHolidayDays(aValue, lId);
    lNewReference := TCronHolidayReference.Create(aValue);
  end;
  lOverrides.OverrideHolidayDays := True;
  lOverrides.HolidayDays := lDays;
  fLock.Acquire;
  try
    repeat
      if fPendingDestroy then Exit;
      lReset := CanResetCronExclusionsLocked;
      if not ScheduleClockReadyLocked(CronBootstrapClockLocked(lReset), lSample) then Continue;
      if lReset then
      begin
        lRearm := not FEnabled;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if not lRearm and (lEffContinuationKind = TCronContinuationKind.cckRearm) then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    lPrevious := fHolidayReference;
    fHolidayReference := lNewReference;
    fHolidayCalendarId := lId;
    lOldDays := fHolidayDays;
    fHolidayDays := lDays;
    Inc(fCronEligibilityRevision);
    if not lReset then
      CancelPendingRearmLocked(@lDeferredZones)
    else begin
      Inc(fScheduleGeneration);
      if not lRearm then CancelPendingRearmLocked(@lDeferredZones);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, lRearm,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
    Finalize(lOverrides.HolidayDays);
  end;
  Finalize(lOldDays);
  lPrevious := nil;
end;

procedure TmaxCronEvent.SetBlackoutStartTime(const Value: TDateTime);
var
  lReset, lRearm: Boolean;
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.OverrideBlackoutStart := True;
  lOverrides.BlackoutStartTime := Value;
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lRearm := False;
  if (Value < 0) or (Value >= 1) then
    raise Exception.Create('BlackoutStartTime must be in [00:00, 23:59:59]');
  fLock.Acquire;
  try
    repeat
      lReset := CanResetCronExclusionsLocked;
      if not ScheduleClockReadyLocked(CronBootstrapClockLocked(lReset), lSample) then Continue;
      if lReset then
      begin
        lRearm := not FEnabled;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if not lRearm and (lEffContinuationKind = TCronContinuationKind.cckRearm) then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    fBlackoutStartTime := Value;
    Inc(fCronEligibilityRevision);
    if not lReset then
      CancelPendingRearmLocked(@lDeferredZones)
    else begin
      Inc(fScheduleGeneration);
      if not lRearm then CancelPendingRearmLocked(@lDeferredZones);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, lRearm,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

procedure TmaxCronEvent.SetBlackoutEndTime(const Value: TDateTime);
var
  lReset, lRearm: Boolean;
  lSample: TCronScheduleClock;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.OverrideBlackoutEnd := True;
  lOverrides.BlackoutEndTime := Value;
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lRearm := False;
  if (Value < 0) or (Value >= 1) then
    raise Exception.Create('BlackoutEndTime must be in [00:00, 23:59:59]');
  fLock.Acquire;
  try
    repeat
      lReset := CanResetCronExclusionsLocked;
      if not ScheduleClockReadyLocked(CronBootstrapClockLocked(lReset), lSample) then Continue;
      if lReset then
      begin
        lRearm := not FEnabled;
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if not lRearm and (lEffContinuationKind = TCronContinuationKind.cckRearm) then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    fBlackoutEndTime := Value;
    Inc(fCronEligibilityRevision);
    if not lReset then
      CancelPendingRearmLocked(@lDeferredZones)
    else begin
      Inc(fScheduleGeneration);
      if not lRearm then CancelPendingRearmLocked(@lDeferredZones);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, lRearm,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;


function TmaxCronEvent.IsWithinValidityWindow(const aSchedule: TDateTime): Boolean;
var
  lScheduleMs: Int64;
begin
  lScheduleMs := CronDateTimeToMs(aSchedule);
  Result := ((FValidFrom <= 0) or (lScheduleMs >= CronDateTimeToMs(FValidFrom))) and
    ((FValidTo <= 0) or (lScheduleMs <= CronDateTimeToMs(FValidTo)));
end;

{$IFDEF MAXCRON_TESTS}
procedure TmaxCronEvent.GetPlanValidityBounds(const aBaseSystemLocal: TDateTime; out aLower, aUpper: TDateTime);
const
  // Both nominal event time and final system time are within one maximum
  // supported offset of the UTC fire instant, including a nominal gap time.
  cMaxDifferenceMs = 2 * cCronZoneMaxAbsOffsetMs;
var
  lLowerWidenMs, lUpperWidenMs: Int64;
begin
  lLowerWidenMs := cMaxDifferenceMs;
  lUpperWidenMs := cMaxDifferenceMs;
  if fTimeZoneKind = TCronTimeZoneKind.ctzLocal then
  begin
    // LOCAL fires at its nominal wall value, or shifts forward out of a gap.
    // It never maps an above-To nominal value backwards into the window.
    lUpperWidenMs := 0;
    if fDstSpringPolicy = TmaxCronDstSpringPolicy.dspSkip then
      // With gaps skipped, every eligible LOCAL mapping is the identity.
      // Exact pruning avoids enumerating offset-window seconds before From.
      lLowerWidenMs := 0;
  end;
  aLower := 0;
  aUpper := 0;
  // Dropping an obsolete lower plan bound is conservative and avoids work.
  if (FValidFrom > 0) and (CronDateTimeToMs(FValidFrom) > CronDateTimeToMs(aBaseSystemLocal)) then
    aLower := CronMsToDateTime(Max(Int64(0), CronDateTimeToMs(FValidFrom) - lLowerWidenMs));
  if FValidTo > 0 then
    aUpper := CronMsToDateTime(CronDateTimeToMs(FValidTo) + lUpperWidenMs);
end;

function TmaxCronEvent.IsTimeInBlackout(const aEventLocalDateTime: TDateTime): Boolean;
var
  lTimeMs, lStartMs, lEndMs: Int64;
begin
  lStartMs := CronDateTimeToMs(fBlackoutStartTime);
  lEndMs := CronDateTimeToMs(fBlackoutEndTime);
  if lStartMs = lEndMs then
    Exit(False);
  lTimeMs := CronDateTimeToMs(aEventLocalDateTime) mod cCronMsPerDay;
  if lStartMs < lEndMs then
    Exit((lTimeMs >= lStartMs) and (lTimeMs < lEndMs));
  Result := (lTimeMs >= lStartMs) or (lTimeMs < lEndMs);
end;
{$ENDIF}

function SkipWeekend(const aDay: Int64): Int64; inline;
var
  lDow: Integer;
begin
  // ISO Monday = 1. Normalize the remainder for dates before the epoch.
  lDow := (aDay + 5) mod 7;
  if lDow < 0 then Inc(lDow, 7);
  Result := aDay;
  if lDow >= 5 then Inc(Result, 7 - lDow);
end;

{$IFDEF MAXCRON_TESTS}
function TmaxCronEvent.NextEligibleDay(const aDay: Int64): Int64;
var
  lPrevious, lLast: Int64;
begin
  if (Length(fExcludedDateSerials) = 0) and fHolidayDays.IsEmpty then
  begin
    if fWeekdaysOnly then Exit(SkipWeekend(aDay));
    Exit(aDay);
  end;

  Result := aDay;
  repeat
    lPrevious := Result;
    if DaySerialRunLast(fExcludedDateSerials, Result, lLast) then Result := lLast + 1;
    if fHolidayDays.TryRunLast(Result, lLast) then Result := lLast + 1;
    if fWeekdaysOnly then Result := SkipWeekend(Result);
  until Result = lPrevious;
end;

function TmaxCronEvent.IsDateExcluded(const aDay: Int64): Boolean;
begin
  Result := NextEligibleDay(aDay) <> aDay;
end;

function TmaxCronEvent.TryGetExclusionAdvance(const aEventNextMs: Int64; const aCheckDate: Boolean;
  out aAdvanceSecond: Int64): Boolean;
var
  lDay, lNextDay, lNextSecond: Int64;
  lTimeMs, lStartMs, lEndMs, lBlackoutEndMs: Int64;
begin
  lDay := CronFloorDiv(aEventNextMs, cCronMsPerDay);
  if aCheckDate then
  begin
    lNextDay := NextEligibleDay(lDay);
    if lNextDay <> lDay then
    begin
      aAdvanceSecond := lNextDay * cCronSecondsPerDay - 1;
      Exit(True);
    end;
  end;
  if not IsTimeInBlackout(CronMsToDateTime(aEventNextMs)) then Exit(False);

  lStartMs := CronDateTimeToMs(fBlackoutStartTime);
  lEndMs := CronDateTimeToMs(fBlackoutEndTime);
  lTimeMs := aEventNextMs mod cCronMsPerDay;
  lBlackoutEndMs := lDay * cCronMsPerDay + lEndMs;
  if (lStartMs > lEndMs) and (lTimeMs >= lStartMs) then
    Inc(lBlackoutEndMs, cCronMsPerDay);
  // Search is strict-after: start at the second before the first allowed
  // occurrence, including a fractional-ms end such as 06:00:00.500.
  lNextSecond := CronFloorDiv(aEventNextMs, cCronMsPerSecond);
  aAdvanceSecond := Max(lNextSecond, CronCeilDiv(lBlackoutEndMs, cCronMsPerSecond) - 1);
  Result := True;
end;
{$ENDIF}

function TmaxCronEvent.SystemLocalToUtcMsEarliest(const aSystemLocal: TDateTime): Int64;
var
  lLocalMs: Int64;
  lZone: ICronZoneRules;
  lMap: TCronLocalMapping;
begin
  lZone := CronSystemZoneRules;
  lLocalMs := CronDateTimeToMs(aSystemLocal);
  lMap := lZone.MapLocal(lLocalMs);
  while lMap.Kind = clkGap do
  begin
    Inc(lLocalMs, 60000);
    lMap := lZone.MapLocal(lLocalMs);
  end;
  Result := lMap.FirstUtcMs;
end;


{$IFDEF MAXCRON_TESTS}
function TmaxCronEvent.FindFirstPlanOccurrence(const aFromLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
var
  lNext: TDateTime;
begin
  if fNamedSearchAttempts >= cMaxCronExclusionSearchAttempts then
  begin
    aLocalMs := aFromLocalMs;
    Exit(cisLimit);
  end;
  Inc(fNamedSearchAttempts);
  if not fScheduler.FindNextScheduleDate(CronMsToDateTime(aFromLocalMs - cCronMsPerSecond), lNext,
    fNamedPlanLower, fNamedPlanUpper) then
    Exit(cisNotFound);
  aLocalMs := CronDateTimeToMs(lNext);
  Result := cisFound;
end;

function TmaxCronEvent.NamedCandidateBound(const aFromLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
var
  lDay, lNextDay: Int64;
begin
  Result := FindFirstPlanOccurrence(aFromLocalMs, aLocalMs);
  if Result <> cisFound then Exit;
  lDay := CronFloorDiv(aLocalMs, cCronMsPerDay);
  lNextDay := NextEligibleDay(lDay);
  if lNextDay <> lDay then aLocalMs := lNextDay * cCronMsPerDay;
end;

function TmaxCronEvent.FindFirstOccurrence(const aFromLocalMs, aBeforeLocalMs: Int64;
  const aCheckDate: Boolean; out aLocalMs: Int64): TCronInstantSearchResult;
var
  lCursor, lAdvance: Int64;
begin
  lCursor := aFromLocalMs;
  while lCursor < aBeforeLocalMs do
  begin
    Result := FindFirstPlanOccurrence(lCursor, aLocalMs);
    if Result <> cisFound then Exit;
    if aLocalMs >= aBeforeLocalMs then Exit(cisNotFound);
    if not TryGetExclusionAdvance(aLocalMs, aCheckDate, lAdvance) then Exit(cisFound);
    lCursor := (lAdvance + 1) * cCronMsPerSecond;
  end;
  Result := cisNotFound;
end;

function TmaxCronEvent.NamedFirstOccurrence(const aFromLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
begin
  Result := FindFirstOccurrence(aFromLocalMs, High(Int64), True, aLocalMs);
end;

function TmaxCronEvent.NamedFirstInRange(const aFromLocalMs, aBeforeLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
begin
  Result := FindFirstOccurrence(aFromLocalMs, aBeforeLocalMs, True, aLocalMs);
end;

function TmaxCronEvent.NamedGapFirstOccurrence(const aRange: TCronLocalRange;
  out aLocalMs: Int64): TCronInstantSearchResult;
var
  lResolvedDay: Int64;
begin
  aLocalMs := aRange.StartLocalMs;
  lResolvedDay := CronFloorDiv(aRange.InstantUtcMs + aRange.OffsetMs, cCronMsPerDay);
  if not IsDateExcluded(lResolvedDay) then
  begin
    Result := FindFirstOccurrence(aRange.StartLocalMs, aRange.EndLocalMs, False, aLocalMs);
    if Result = cisLimit then aLocalMs := aRange.StartLocalMs;
    Exit;
  end;

  // Charge one attempt for this callback even when the entire gap is excluded.
  if fNamedSearchAttempts >= cMaxCronExclusionSearchAttempts then Exit(cisLimit);
  Inc(fNamedSearchAttempts);
  Result := cisNotFound;
end;

function TmaxCronEvent.SearchNextZoneInstant(const aZone: ICronZoneRules; const aBaseUtcMs: Int64;
  const aFall: TCronFallChoice; out aUtcMs, aProvenUtcMs: Int64; out aCalls: Integer): TCronInstantSearchResult;
var
  lPeriod: TCronZonePeriod;
  lStartUtcMs, lOccurrenceMs, lCandidateMs, lBeforeLocalMs: Int64;
  lWalkCalls, lSavedAttempts: Integer;
  lFastResult: TCronInstantSearchResult;
  lRunInGap: Boolean;
  lResolvedDates: TCronResolvedDateSearch;
  lResolvedDatesPtr: PCronResolvedDateSearch;
begin
  aCalls := 0;
  aProvenUtcMs := aBaseUtcMs;
  lRunInGap := fDstSpringPolicy = TmaxCronDstSpringPolicy.dspRunAtNextValidTime;
  lResolvedDatesPtr := nil;
  if fWeekdaysOnly or (Length(fExcludedDateSerials) <> 0) or not fHolidayDays.IsEmpty or
    (fBlackoutStartTime <> fBlackoutEndTime) then
  begin
    lResolvedDates.FirstInRange := NamedFirstInRange;
    lResolvedDates.FirstInGap := NamedGapFirstOccurrence;
    lResolvedDates.FirstPlanMatch := NamedCandidateBound;
    lResolvedDatesPtr := @lResolvedDates;
  end;
  {$IFDEF MAXCRON_TESTS}
  if gMaxCronNamedFastPathForTests then
  {$ENDIF}
  begin
    lStartUtcMs := aBaseUtcMs + cCronMsPerSecond;
    lPeriod := aZone.GetPeriod(lStartUtcMs);
    if (fNamedFastSearchAttempts < cMaxCronExclusionSearchAttempts) and
      (lPeriod.StartUtcMs + 2 * cCronZoneMaxAbsOffsetMs <= lStartUtcMs) then
    begin
      Inc(aCalls);
      // The speculative query owns a separate bounded budget. A failed
      // shortcut must not consume any of the unchanged walk's attempts.
      lSavedAttempts := fNamedSearchAttempts;
      fNamedSearchAttempts := fNamedFastSearchAttempts;
      try
        lBeforeLocalMs := High(Int64);
        if lResolvedDatesPtr <> nil then lBeforeLocalMs := lPeriod.EndUtcMs + lPeriod.OffsetMs;
        lFastResult := FindFirstOccurrence(lStartUtcMs + lPeriod.OffsetMs, lBeforeLocalMs, True, lOccurrenceMs);
        fNamedFastSearchAttempts := fNamedSearchAttempts;
      finally
        fNamedSearchAttempts := lSavedAttempts;
      end;
      case lFastResult of
        cisFound:
          begin
            lCandidateMs := lOccurrenceMs - lPeriod.OffsetMs;
            // The entire possible instance window lies in one constant-offset
            // period. No overlap role or gap instant can precede this answer.
            if lCandidateMs + 2 * cCronZoneMaxAbsOffsetMs < lPeriod.EndUtcMs then
            begin
              aUtcMs := lCandidateMs;
              Exit(cisFound);
            end;
          end;
      end;
    end;
  end;
  Result := CronZoneFindNextInstant(aZone, aBaseUtcMs, lRunInGap, aFall, NamedFirstOccurrence,
    aUtcMs, aProvenUtcMs, lWalkCalls, lResolvedDatesPtr);
  Inc(aCalls, lWalkCalls);
end;

function TmaxCronEvent.FindNextZoneDue(const aZone, aHostZone: ICronZoneRules; const aBaseUtcMs: Int64;
  const aPlanLower, aPlanUpper: TDateTime; out aUtcMs: Int64): TFindNextScheduleResult;
const
  // Rejected instants lie in the two edge bands around From/To. Even the
  // wider nominal/system bands contain at most 8 * max-offset whole seconds.
  cMaxValidityCandidates = 8 * cCronZoneMaxAbsOffsetMs div cCronMsPerSecond + 8;
var
  lFall: TCronFallChoice;
  lAfterUtcMs, lLastUtcMs, lProvenUtcMs, lRetryAtUtcMs: Int64;
  lFromWallMs, lToWallMs, lCandidateWallMs: Int64;
  lHostPeriod: TCronZonePeriod;
  lCalls, lValidityCandidates: Integer;
begin
  fNamedPlanLower := aPlanLower;
  fNamedPlanUpper := aPlanUpper;
  fNamedSearchAttempts := 0;
  fNamedFastSearchAttempts := 0;
  // The test hook retains the last instant search's callback count.
  fNamedSearchCalls := 0;
  lValidityCandidates := 0;
  lAfterUtcMs := aBaseUtcMs;
  lFromWallMs := Low(Int64);
  if FValidFrom > 0 then lFromWallMs := CronDateTimeToMs(FValidFrom);
  if aPlanLower > 0 then
    // Any fire reaching From must be at least From - max-system-offset UTC.
    lAfterUtcMs := Max(lAfterUtcMs, CronFloorDiv(lFromWallMs -
      cCronZoneMaxAbsOffsetMs - 1, cCronMsPerSecond) * cCronMsPerSecond);
  lToWallMs := High(Int64);
  lLastUtcMs := High(Int64);
  if FValidTo > 0 then
  begin
    lToWallMs := CronDateTimeToMs(FValidTo);
    lLastUtcMs := lToWallMs + cCronZoneMaxAbsOffsetMs;
  end;
  lFall := cfcFirst;
  case fDstFallPolicy of
    TmaxCronDstFallPolicy.dfpRunOncePreferSecondInstance: lFall := cfcSecond;
    TmaxCronDstFallPolicy.dfpRunTwice: lFall := cfcBoth;
  end;
  while True do
  begin
    case SearchNextZoneInstant(aZone, lAfterUtcMs, lFall, aUtcMs, lProvenUtcMs, lCalls) of
      cisFound:
        begin
          fNamedSearchCalls := lCalls;
          // UTC is strictly increasing. Beyond To + max-system-offset,
          // every possible projected system value is above the original To.
          if aUtcMs > lLastUtcMs then Exit(TFindNextScheduleResult.fnsNotFound);
          if (FValidFrom <= 0) and (FValidTo <= 0) then Exit(TFindNextScheduleResult.fnsFound);
          lHostPeriod := aHostZone.GetPeriod(aUtcMs);
          lCandidateWallMs := aUtcMs + lHostPeriod.OffsetMs;
          if (lCandidateWallMs >= lFromWallMs) and (lCandidateWallMs <= lToWallMs) then
            Exit(TFindNextScheduleResult.fnsFound);
          Inc(lValidityCandidates);
          if lValidityCandidates > cMaxValidityCandidates then
            Exit(TFindNextScheduleResult.fnsSearchLimitReached);
          // Local time increases within this host period. Stop the jump
          // at its end, where an offset change can make the window valid again.
          lRetryAtUtcMs := lHostPeriod.EndUtcMs;
          if lCandidateWallMs < lFromWallMs then
            lRetryAtUtcMs := Min(lRetryAtUtcMs, lFromWallMs - lHostPeriod.OffsetMs);
          if lRetryAtUtcMs > lLastUtcMs then Exit(TFindNextScheduleResult.fnsNotFound);
          lAfterUtcMs := Max(aUtcMs, CronFloorDiv(lRetryAtUtcMs - 1, cCronMsPerSecond) * cCronMsPerSecond);
        end;
      cisNotFound:
        begin
          fNamedSearchCalls := lCalls;
          Exit(TFindNextScheduleResult.fnsNotFound);
        end;
    else
      fNamedSearchCalls := lCalls;
      aUtcMs := lProvenUtcMs;
      if aUtcMs >= lLastUtcMs then Exit(TFindNextScheduleResult.fnsNotFound);
      Exit(TFindNextScheduleResult.fnsSearchLimitReached);
    end;
  end;
end;

function TmaxCronEvent.SearchDueUtcLocked(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
  out aUtcMs: Int64; out aZone: ICronZoneRules): TFindNextScheduleResult;
var
  lLower, lUpper, lBaseSystemLocal: TDateTime;
begin
  aUtcMs := 0;
  aZone := nil;
  if (FValidFrom > 0) and (FValidTo > 0) and
    (CronDateTimeToMs(FValidFrom) > CronDateTimeToMs(FValidTo)) then Exit(fnsNotFound);
  if fTimeZoneKind = TCronTimeZoneKind.ctzLocal then
    aZone := aHostZone
  else
    aZone := fEventZone;
  lBaseSystemLocal := 0;
  if FValidFrom > 0 then lBaseSystemLocal := CronMsToDateTime(aHostZone.UtcToLocalMs(aBaseUtcMs));
  GetPlanValidityBounds(lBaseSystemLocal, lLower, lUpper);
  Result := FindNextZoneDue(aZone, aHostZone, aBaseUtcMs, lLower, lUpper, aUtcMs);
end;

function TmaxCronEvent.FindNextDueUtc(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
  out aUtcMs: Int64; const aRetryBaseUtcMs: Int64): TFindNextScheduleResult;
var
  lZone: ICronZoneRules;
begin
  fNextDueUtcMs := Low(Int64);
  fResolveFromUtcMs := Low(Int64);
  Result := SearchDueUtcLocked(aBaseUtcMs, aHostZone, aUtcMs, lZone);
  if (fTimeZoneKind = TCronTimeZoneKind.ctzLocal) and (lZone <> nil) then
    fEventZone := lZone;
  fDueBaseUtcMs := aBaseUtcMs;
  if aRetryBaseUtcMs <> Low(Int64) then fDueBaseUtcMs := aRetryBaseUtcMs;
  if Result = TFindNextScheduleResult.fnsSearchLimitReached then
  begin
    fResolveFromUtcMs := Max(aBaseUtcMs, aUtcMs);
    aUtcMs := fDueBaseUtcMs + cCronMsPerSecond;
  end;
  if Result <> TFindNextScheduleResult.fnsNotFound then
  begin
    fNextDueUtcMs := aUtcMs;
    if (fTimeZoneKind = TCronTimeZoneKind.ctzLocal) or (Result = fnsSearchLimitReached) then
      fDueHostZone := aHostZone
    else
      fDueHostZone := nil;
    fNextSchedule := CronMsToDateTime(aHostZone.UtcToLocalMs(aUtcMs));
  end else if (fContinuationKind <> TCronContinuationKind.cckNone) or (Trim(fExceptPlan) <> '') then
    fNextSchedule := 0;
end;
{$ENDIF}

{ TCronSearchProxy }

constructor TCronSearchProxy.CreateSnapshotLocked(const aEvent: TmaxCronEvent;
  const aOverrides: TCronSearchOverrides);
begin
  inherited Create;
  fScheduler := aOverrides.Scheduler;
  fOwnsScheduler := aOverrides.Scheduler = nil;
  fCanCacheScheduler := fOwnsScheduler and not aOverrides.OverrideDayMatchMode and
    not aOverrides.OverrideExceptPlan;
  fCachedPlanRevision := 0;
  if fOwnsScheduler then
  begin
    fPlanText := aEvent.FEventPlan;
    fEventName := aEvent.FName;
    fEventId := aEvent.fId;
    fDialect := aEvent.fDialect;
    if aOverrides.OverrideDayMatchMode then
      fDayMatchMode := aOverrides.DayMatchMode
    else
      fDayMatchMode := aEvent.fScheduler.DayMatchMode;
  end;
  if aOverrides.OverrideExceptPlan then
    fExceptPlan := aOverrides.ExceptPlan
  else
    fExceptPlan := aEvent.fExceptPlan;
  if aOverrides.OverrideValidity then
  begin
    fValidFrom := aOverrides.ValidFrom;
    fValidTo := aOverrides.ValidTo;
  end else begin
    fValidFrom := aEvent.FValidFrom;
    fValidTo := aEvent.FValidTo;
  end;
  if aOverrides.OverrideBlackoutStart then
    fBlackoutStartTime := aOverrides.BlackoutStartTime
  else
    fBlackoutStartTime := aEvent.fBlackoutStartTime;
  if aOverrides.OverrideBlackoutEnd then
    fBlackoutEndTime := aOverrides.BlackoutEndTime
  else
    fBlackoutEndTime := aEvent.fBlackoutEndTime;
  if aOverrides.OverrideDstSpring then
    fDstSpringPolicy := aOverrides.DstSpringPolicy
  else
    fDstSpringPolicy := aEvent.fDstSpringPolicy;
  if aOverrides.OverrideDstFall then
    fDstFallPolicy := aOverrides.DstFallPolicy
  else
    fDstFallPolicy := aEvent.fDstFallPolicy;
  if aOverrides.OverrideWeekdaysOnly then
    fWeekdaysOnly := aOverrides.WeekdaysOnly
  else
    fWeekdaysOnly := aEvent.fWeekdaysOnly;
  if aOverrides.OverrideExcludedDates then
    fExcludedDateSerials := aOverrides.ExcludedDateSerials
  else
    fExcludedDateSerials := aEvent.fExcludedDateSerials;
  if aOverrides.OverrideHolidayDays then
    fHolidayDays := aOverrides.HolidayDays
  else
    fHolidayDays := aEvent.fHolidayDays;
  // Copy zone kind and interface last so nothing after fEventZone can raise under fLock.
  if aOverrides.OverrideTimeZone then
  begin
    fTimeZoneKind := aOverrides.TimeZoneKind;
    fEventZone := aOverrides.EventZone;
  end else begin
    fTimeZoneKind := aEvent.fTimeZoneKind;
    fEventZone := aEvent.fEventZone;
  end;
  // Check out any compiled search plan last so nothing after ownership transfer can raise.
  if fCanCacheScheduler then
  begin
    fCachedPlanRevision := aEvent.fCompiledPlanRevision;
    if (aEvent.fCachedSearchPlan <> nil) and
      (aEvent.fCachedSearchPlanRevision = aEvent.fCompiledPlanRevision) then
    begin
      fScheduler := aEvent.fCachedSearchPlan;
      aEvent.fCachedSearchPlan := nil;
    end;
  end;
end;

function TCronSearchProxy.DetachReusableScheduler(out aRevision: UInt64): TCronSchedulePlan;
begin
  if fCanCacheScheduler and fOwnsScheduler and (fScheduler <> nil) then
  begin
    Result := fScheduler;
    aRevision := fCachedPlanRevision;
    fScheduler := nil;
    fOwnsScheduler := False;
  end else begin
    Result := nil;
    aRevision := 0;
  end;
end;

destructor TCronSearchProxy.Destroy;
begin
  if fOwnsScheduler then
    fScheduler.Free;
  inherited;
end;

procedure TCronSearchProxy.FreeInstance;
var
  lZone: ICronZoneRules;
begin
  Pointer(lZone) := Pointer(fEventZone);
  Pointer(fEventZone) := nil;
  inherited;
  Finalize(lZone);
end;

procedure TCronSearchProxy.EnsureScheduler;
var
  lPlan: TCronSchedulePlan;
begin
  if fScheduler <> nil then Exit;
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Dialect := fDialect;
    if fEventName <> '' then
      lPlan.HashSeed := fEventName
    else
      lPlan.HashSeed := '#' + CronIntToStr(fEventId);
    lPlan.DayMatchMode := fDayMatchMode;
    lPlan.ExceptPlan := fExceptPlan;
    if fPlanText <> '' then
      lPlan.Parse(fPlanText);
    fScheduler := lPlan;
  except
    lPlan.Free;
    raise;
  end;
end;

function TCronSearchProxy.IsWithinValidityWindow(const aSchedule: TDateTime): Boolean;
var
  lScheduleMs: Int64;
begin
  lScheduleMs := CronDateTimeToMs(aSchedule);
  Result := ((fValidFrom <= 0) or (lScheduleMs >= CronDateTimeToMs(fValidFrom))) and
    ((fValidTo <= 0) or (lScheduleMs <= CronDateTimeToMs(fValidTo)));
end;

procedure TCronSearchProxy.GetPlanValidityBounds(const aBaseSystemLocal: TDateTime;
  out aLower, aUpper: TDateTime);
const
  cMaxDifferenceMs = 2 * cCronZoneMaxAbsOffsetMs;
var
  lLowerWidenMs, lUpperWidenMs: Int64;
begin
  lLowerWidenMs := cMaxDifferenceMs;
  lUpperWidenMs := cMaxDifferenceMs;
  if fTimeZoneKind = TCronTimeZoneKind.ctzLocal then
  begin
    lUpperWidenMs := 0;
    if fDstSpringPolicy = TmaxCronDstSpringPolicy.dspSkip then
      lLowerWidenMs := 0;
  end;
  aLower := 0;
  aUpper := 0;
  if (fValidFrom > 0) and (CronDateTimeToMs(fValidFrom) > CronDateTimeToMs(aBaseSystemLocal)) then
    aLower := CronMsToDateTime(Max(Int64(0), CronDateTimeToMs(fValidFrom) - lLowerWidenMs));
  if fValidTo > 0 then
    aUpper := CronMsToDateTime(CronDateTimeToMs(fValidTo) + lUpperWidenMs);
end;

function TCronSearchProxy.IsTimeInBlackout(const aEventLocalDateTime: TDateTime): Boolean;
var
  lTimeMs, lStartMs, lEndMs: Int64;
begin
  lStartMs := CronDateTimeToMs(fBlackoutStartTime);
  lEndMs := CronDateTimeToMs(fBlackoutEndTime);
  if lStartMs = lEndMs then Exit(False);
  lTimeMs := CronDateTimeToMs(aEventLocalDateTime) mod cCronMsPerDay;
  if lStartMs < lEndMs then
    Exit((lTimeMs >= lStartMs) and (lTimeMs < lEndMs));
  Result := (lTimeMs >= lStartMs) or (lTimeMs < lEndMs);
end;

function TCronSearchProxy.IsHolidayDue(const aUtcMs: Int64; const aHostZone: ICronZoneRules): Boolean;
var
  lZone: ICronZoneRules;
begin
  if fHolidayDays.IsEmpty then Exit(False);
  lZone := fEventZone;
  if fTimeZoneKind = TCronTimeZoneKind.ctzLocal then lZone := aHostZone;
  Result := fHolidayDays.Contains(CronFloorDiv(lZone.UtcToLocalMs(aUtcMs), cCronMsPerDay));
end;

function TCronSearchProxy.NextEligibleDay(const aDay: Int64): Int64;
var
  lPrevious, lLast: Int64;
begin
  if (Length(fExcludedDateSerials) = 0) and fHolidayDays.IsEmpty then
  begin
    if fWeekdaysOnly then Exit(SkipWeekend(aDay));
    Exit(aDay);
  end;
  Result := aDay;
  repeat
    lPrevious := Result;
    if DaySerialRunLast(fExcludedDateSerials, Result, lLast) then Result := lLast + 1;
    if fHolidayDays.TryRunLast(Result, lLast) then Result := lLast + 1;
    if fWeekdaysOnly then Result := SkipWeekend(Result);
  until Result = lPrevious;
end;

function TCronSearchProxy.IsDateExcluded(const aDay: Int64): Boolean;
begin
  Result := NextEligibleDay(aDay) <> aDay;
end;

function TCronSearchProxy.TryGetExclusionAdvance(const aEventNextMs: Int64; const aCheckDate: Boolean;
  out aAdvanceSecond: Int64): Boolean;
var
  lDay, lNextDay, lNextSecond: Int64;
  lTimeMs, lStartMs, lEndMs, lBlackoutEndMs: Int64;
begin
  lDay := CronFloorDiv(aEventNextMs, cCronMsPerDay);
  if aCheckDate then
  begin
    lNextDay := NextEligibleDay(lDay);
    if lNextDay <> lDay then
    begin
      aAdvanceSecond := lNextDay * cCronSecondsPerDay - 1;
      Exit(True);
    end;
  end;
  if not IsTimeInBlackout(CronMsToDateTime(aEventNextMs)) then Exit(False);
  lStartMs := CronDateTimeToMs(fBlackoutStartTime);
  lEndMs := CronDateTimeToMs(fBlackoutEndTime);
  lTimeMs := aEventNextMs mod cCronMsPerDay;
  lBlackoutEndMs := lDay * cCronMsPerDay + lEndMs;
  if (lStartMs > lEndMs) and (lTimeMs >= lStartMs) then
    Inc(lBlackoutEndMs, cCronMsPerDay);
  lNextSecond := CronFloorDiv(aEventNextMs, cCronMsPerSecond);
  aAdvanceSecond := Max(lNextSecond, CronCeilDiv(lBlackoutEndMs, cCronMsPerSecond) - 1);
  Result := True;
end;

function TCronSearchProxy.FindFirstPlanOccurrence(const aFromLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
var
  lNext: TDateTime;
begin
  if fNamedSearchAttempts >= cMaxCronExclusionSearchAttempts then
  begin
    aLocalMs := aFromLocalMs;
    Exit(cisLimit);
  end;
  Inc(fNamedSearchAttempts);
  if not fScheduler.FindNextScheduleDate(CronMsToDateTime(aFromLocalMs - cCronMsPerSecond), lNext,
    fNamedPlanLower, fNamedPlanUpper) then
    Exit(cisNotFound);
  aLocalMs := CronDateTimeToMs(lNext);
  Result := cisFound;
end;

function TCronSearchProxy.NamedCandidateBound(const aFromLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
var
  lDay, lNextDay: Int64;
begin
  Result := FindFirstPlanOccurrence(aFromLocalMs, aLocalMs);
  if Result <> cisFound then Exit;
  lDay := CronFloorDiv(aLocalMs, cCronMsPerDay);
  lNextDay := NextEligibleDay(lDay);
  if lNextDay <> lDay then aLocalMs := lNextDay * cCronMsPerDay;
end;

function TCronSearchProxy.FindFirstOccurrence(const aFromLocalMs, aBeforeLocalMs: Int64;
  const aCheckDate: Boolean; out aLocalMs: Int64): TCronInstantSearchResult;
var
  lCursor, lAdvance: Int64;
begin
  lCursor := aFromLocalMs;
  while lCursor < aBeforeLocalMs do
  begin
    Result := FindFirstPlanOccurrence(lCursor, aLocalMs);
    if Result <> cisFound then Exit;
    if aLocalMs >= aBeforeLocalMs then Exit(cisNotFound);
    if not TryGetExclusionAdvance(aLocalMs, aCheckDate, lAdvance) then Exit(cisFound);
    lCursor := (lAdvance + 1) * cCronMsPerSecond;
  end;
  Result := cisNotFound;
end;

function TCronSearchProxy.NamedFirstOccurrence(const aFromLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
begin
  Result := FindFirstOccurrence(aFromLocalMs, High(Int64), True, aLocalMs);
end;

function TCronSearchProxy.NamedFirstInRange(const aFromLocalMs, aBeforeLocalMs: Int64;
  out aLocalMs: Int64): TCronInstantSearchResult;
begin
  Result := FindFirstOccurrence(aFromLocalMs, aBeforeLocalMs, True, aLocalMs);
end;

function TCronSearchProxy.NamedGapFirstOccurrence(const aRange: TCronLocalRange;
  out aLocalMs: Int64): TCronInstantSearchResult;
var
  lResolvedDay: Int64;
begin
  aLocalMs := aRange.StartLocalMs;
  lResolvedDay := CronFloorDiv(aRange.InstantUtcMs + aRange.OffsetMs, cCronMsPerDay);
  if not IsDateExcluded(lResolvedDay) then
  begin
    Result := FindFirstOccurrence(aRange.StartLocalMs, aRange.EndLocalMs, False, aLocalMs);
    if Result = cisLimit then aLocalMs := aRange.StartLocalMs;
    Exit;
  end;
  if fNamedSearchAttempts >= cMaxCronExclusionSearchAttempts then Exit(cisLimit);
  Inc(fNamedSearchAttempts);
  Result := cisNotFound;
end;

function TCronSearchProxy.SearchNextZoneInstant(const aZone: ICronZoneRules; const aBaseUtcMs: Int64;
  const aFall: TCronFallChoice; out aUtcMs, aProvenUtcMs: Int64; out aCalls: Integer): TCronInstantSearchResult;
var
  lPeriod: TCronZonePeriod;
  lStartUtcMs, lOccurrenceMs, lCandidateMs, lBeforeLocalMs: Int64;
  lWalkCalls, lSavedAttempts: Integer;
  lFastResult: TCronInstantSearchResult;
  lRunInGap: Boolean;
  lResolvedDates: TCronResolvedDateSearch;
  lResolvedDatesPtr: PCronResolvedDateSearch;
begin
  aCalls := 0;
  aProvenUtcMs := aBaseUtcMs;
  lRunInGap := fDstSpringPolicy = TmaxCronDstSpringPolicy.dspRunAtNextValidTime;
  lResolvedDatesPtr := nil;
  if fWeekdaysOnly or (Length(fExcludedDateSerials) <> 0) or not fHolidayDays.IsEmpty or
    (fBlackoutStartTime <> fBlackoutEndTime) then
  begin
    lResolvedDates.FirstInRange := NamedFirstInRange;
    lResolvedDates.FirstInGap := NamedGapFirstOccurrence;
    lResolvedDates.FirstPlanMatch := NamedCandidateBound;
    lResolvedDatesPtr := @lResolvedDates;
  end;
  {$IFDEF MAXCRON_TESTS}
  if gMaxCronNamedFastPathForTests then
  {$ENDIF}
  begin
    lStartUtcMs := aBaseUtcMs + cCronMsPerSecond;
    lPeriod := aZone.GetPeriod(lStartUtcMs);
    if (fNamedFastSearchAttempts < cMaxCronExclusionSearchAttempts) and
      (lPeriod.StartUtcMs + 2 * cCronZoneMaxAbsOffsetMs <= lStartUtcMs) then
    begin
      Inc(aCalls);
      lSavedAttempts := fNamedSearchAttempts;
      fNamedSearchAttempts := fNamedFastSearchAttempts;
      try
        lBeforeLocalMs := High(Int64);
        if lResolvedDatesPtr <> nil then lBeforeLocalMs := lPeriod.EndUtcMs + lPeriod.OffsetMs;
        lFastResult := FindFirstOccurrence(lStartUtcMs + lPeriod.OffsetMs, lBeforeLocalMs, True, lOccurrenceMs);
        fNamedFastSearchAttempts := fNamedSearchAttempts;
      finally
        fNamedSearchAttempts := lSavedAttempts;
      end;
      case lFastResult of
        cisFound:
          begin
            lCandidateMs := lOccurrenceMs - lPeriod.OffsetMs;
            if lCandidateMs + 2 * cCronZoneMaxAbsOffsetMs < lPeriod.EndUtcMs then
            begin
              aUtcMs := lCandidateMs;
              Exit(cisFound);
            end;
          end;
      end;
    end;
  end;
  Result := CronZoneFindNextInstant(aZone, aBaseUtcMs, lRunInGap, aFall, NamedFirstOccurrence,
    aUtcMs, aProvenUtcMs, lWalkCalls, lResolvedDatesPtr);
  Inc(aCalls, lWalkCalls);
end;

function TCronSearchProxy.FindNextZoneDue(const aZone, aHostZone: ICronZoneRules; const aBaseUtcMs: Int64;
  const aPlanLower, aPlanUpper: TDateTime; out aUtcMs: Int64): TFindNextScheduleResult;
const
  cMaxValidityCandidates = 8 * cCronZoneMaxAbsOffsetMs div cCronMsPerSecond + 8;
var
  lFall: TCronFallChoice;
  lAfterUtcMs, lLastUtcMs, lProvenUtcMs, lRetryAtUtcMs: Int64;
  lFromWallMs, lToWallMs, lCandidateWallMs: Int64;
  lHostPeriod: TCronZonePeriod;
  lCalls, lValidityCandidates: Integer;
begin
  fNamedPlanLower := aPlanLower;
  fNamedPlanUpper := aPlanUpper;
  fNamedSearchAttempts := 0;
  fNamedFastSearchAttempts := 0;
  fNamedSearchCalls := 0;
  lValidityCandidates := 0;
  lAfterUtcMs := aBaseUtcMs;
  lFromWallMs := Low(Int64);
  if fValidFrom > 0 then lFromWallMs := CronDateTimeToMs(fValidFrom);
  if aPlanLower > 0 then
    lAfterUtcMs := Max(lAfterUtcMs, CronFloorDiv(lFromWallMs -
      cCronZoneMaxAbsOffsetMs - 1, cCronMsPerSecond) * cCronMsPerSecond);
  lToWallMs := High(Int64);
  lLastUtcMs := High(Int64);
  if fValidTo > 0 then
  begin
    lToWallMs := CronDateTimeToMs(fValidTo);
    lLastUtcMs := lToWallMs + cCronZoneMaxAbsOffsetMs;
  end;
  lFall := cfcFirst;
  case fDstFallPolicy of
    TmaxCronDstFallPolicy.dfpRunOncePreferSecondInstance: lFall := cfcSecond;
    TmaxCronDstFallPolicy.dfpRunTwice: lFall := cfcBoth;
  end;
  while True do
  begin
    case SearchNextZoneInstant(aZone, lAfterUtcMs, lFall, aUtcMs, lProvenUtcMs, lCalls) of
      cisFound:
        begin
          fNamedSearchCalls := lCalls;
          if aUtcMs > lLastUtcMs then Exit(TFindNextScheduleResult.fnsNotFound);
          if (fValidFrom <= 0) and (fValidTo <= 0) then Exit(TFindNextScheduleResult.fnsFound);
          lHostPeriod := aHostZone.GetPeriod(aUtcMs);
          lCandidateWallMs := aUtcMs + lHostPeriod.OffsetMs;
          if (lCandidateWallMs >= lFromWallMs) and (lCandidateWallMs <= lToWallMs) then
            Exit(TFindNextScheduleResult.fnsFound);
          Inc(lValidityCandidates);
          if lValidityCandidates > cMaxValidityCandidates then
            Exit(TFindNextScheduleResult.fnsSearchLimitReached);
          lRetryAtUtcMs := lHostPeriod.EndUtcMs;
          if lCandidateWallMs < lFromWallMs then
            lRetryAtUtcMs := Min(lRetryAtUtcMs, lFromWallMs - lHostPeriod.OffsetMs);
          if lRetryAtUtcMs > lLastUtcMs then Exit(TFindNextScheduleResult.fnsNotFound);
          lAfterUtcMs := Max(aUtcMs, CronFloorDiv(lRetryAtUtcMs - 1, cCronMsPerSecond) * cCronMsPerSecond);
        end;
      cisNotFound:
        begin
          fNamedSearchCalls := lCalls;
          Exit(TFindNextScheduleResult.fnsNotFound);
        end;
    else
      fNamedSearchCalls := lCalls;
      aUtcMs := lProvenUtcMs;
      if aUtcMs >= lLastUtcMs then Exit(TFindNextScheduleResult.fnsNotFound);
      Exit(TFindNextScheduleResult.fnsSearchLimitReached);
    end;
  end;
end;

function TCronSearchProxy.IsDueWithinValidityWindow(const aUtcMs: Int64; const aHostZone: ICronZoneRules): Boolean;
var
  lSystemMs: Int64;
begin
  if (fValidFrom <= 0) and (fValidTo <= 0) then Exit(True);
  lSystemMs := aHostZone.UtcToLocalMs(aUtcMs);
  Result := ((fValidFrom <= 0) or (lSystemMs >= CronDateTimeToMs(fValidFrom))) and
    ((fValidTo <= 0) or (lSystemMs <= CronDateTimeToMs(fValidTo)));
end;

function TCronSearchProxy.SearchDueUtc(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
  out aUtcMs: Int64; out aZone: ICronZoneRules): TFindNextScheduleResult;
var
  lLower, lUpper, lBaseSystemLocal: TDateTime;
begin
  aUtcMs := 0;
  aZone := nil;
  if (fValidFrom > 0) and (fValidTo > 0) and
    (CronDateTimeToMs(fValidFrom) > CronDateTimeToMs(fValidTo)) then Exit(fnsNotFound);
  EnsureScheduler;
  if fTimeZoneKind = TCronTimeZoneKind.ctzLocal then
    aZone := aHostZone
  else
    aZone := fEventZone;
  lBaseSystemLocal := 0;
  if fValidFrom > 0 then lBaseSystemLocal := CronMsToDateTime(aHostZone.UtcToLocalMs(aBaseUtcMs));
  GetPlanValidityBounds(lBaseSystemLocal, lLower, lUpper);
  Result := FindNextZoneDue(aZone, aHostZone, aBaseUtcMs, lLower, lUpper, aUtcMs);
end;

function TCronSearchProxy.ExecuteSearch(const aBaseUtcMs, aRetryBaseUtcMs: Int64;
  const aContinuationKind: TCronContinuationKind; const aUseRearmCursor: Boolean;
  const aRearmHostZone: ICronZoneRules; const aRearmResolveFromUtcMs: Int64;
  const aHostZoneOverride: ICronZoneRules; const aConvertUtcMs: Int64): TCronSearchOutcome;
var
  lHostZone, lZone: ICronZoneRules;
  lSearchBase, lRetryBase, lUtcMs: Int64;
begin
  Result := Default(TCronSearchOutcome);
  Result.NextDueUtcMs := Low(Int64);
  Result.ResolveFromUtcMs := Low(Int64);
  if aHostZoneOverride <> nil then
    lHostZone := aHostZoneOverride
  else
    lHostZone := CronSystemZoneRules;
  if aConvertUtcMs <> Low(Int64) then
    Result.ConvertedLocalTime := CronMsToDateTime(lHostZone.UtcToLocalMs(aConvertUtcMs));
  lSearchBase := aBaseUtcMs;
  lRetryBase := aRetryBaseUtcMs;
  if aUseRearmCursor and (aRearmHostZone = lHostZone) then
  begin
    lSearchBase := Max(aBaseUtcMs, aRearmResolveFromUtcMs);
    lRetryBase := aBaseUtcMs;
  end;
  Result.FindResult := SearchDueUtc(lSearchBase, lHostZone, lUtcMs, lZone);
  Result.SearchCalls := fNamedSearchCalls;
  Result.SearchAttempts := fNamedSearchAttempts;
  Result.FastSearchAttempts := fNamedFastSearchAttempts;
  if (fTimeZoneKind = TCronTimeZoneKind.ctzLocal) and (lZone <> nil) then
  begin
    Result.SetEventZone := True;
    Result.EventZone := lZone;
  end;
  Result.DueBaseUtcMs := lSearchBase;
  if lRetryBase <> Low(Int64) then
    Result.DueBaseUtcMs := lRetryBase;
  if Result.FindResult = TFindNextScheduleResult.fnsSearchLimitReached then
  begin
    Result.ResolveFromUtcMs := Max(lSearchBase, lUtcMs);
    lUtcMs := Result.DueBaseUtcMs + cCronMsPerSecond;
  end;
  if Result.FindResult <> TFindNextScheduleResult.fnsNotFound then
  begin
    Result.NextDueUtcMs := lUtcMs;
    if (fTimeZoneKind = TCronTimeZoneKind.ctzLocal) or (Result.FindResult = fnsSearchLimitReached) then
      Result.DueHostZone := lHostZone
    else
      Result.DueHostZone := nil;
    Result.NextSchedule := CronMsToDateTime(lHostZone.UtcToLocalMs(lUtcMs));
    Result.HasNextSchedule := True;
  end else if (aContinuationKind <> TCronContinuationKind.cckNone) or (Trim(fExceptPlan) <> '') then
  begin
    Result.NextSchedule := 0;
    Result.HasNextSchedule := True;
  end;
end;

function TCronSearchProxy.SearchPreviewDue(const aBaseUtcMs: Int64; const aHostZone: ICronZoneRules;
  out aUtcMs: Int64): Boolean;
var
  lZone: ICronZoneRules;
begin
  Result := (SearchDueUtc(aBaseUtcMs, aHostZone, aUtcMs, lZone) = fnsFound) and (aUtcMs > aBaseUtcMs);
end;

function TCronSearchProxy.CheckTicketEligible(const aScheduledUtcUs: Int64): Boolean;
var
  lHostZone, lZone: ICronZoneRules;
  lDueMs, lFoundMs: Int64;
begin
  lHostZone := CronSystemZoneRules;
  lDueMs := CronFloorDiv(aScheduledUtcUs, cCronUsPerMs);
  // Reuse the instant search so a shifted gap or either allowed fold
  // occurrence is judged by the same rules as when it was selected.
  Result := (SearchDueUtc(lDueMs - cCronMsPerSecond, lHostZone, lFoundMs, lZone) = fnsFound) and
    (lFoundMs = lDueMs);
end;

function TCronSearchProxy.ExecutePrepareRestoredDue(const aNext, aLast: TDateTime;
  const aNeedsResolve: Boolean; const aCurrentNextSchedule: TDateTime;
  const aCurrentContinuationKind: TCronContinuationKind; out aDue: TCronRestoredDue): Boolean;
var
  lHost: ICronZoneRules;
  lMap, lLastMap: TCronLocalMapping;
  lDueUtcMs, lLocalMs: Int64;
  lFindResult: TFindNextScheduleResult;
begin
  Result := False;
  aDue := Default(TCronRestoredDue);
  aDue.ResolveFromUtcMs := Low(Int64);
  aDue.NextDueUtcMs := Low(Int64);
  aDue.BaseUtcMs := Low(Int64);
  aDue.NextSchedule := aCurrentNextSchedule;
  aDue.NeedsResolve := aCurrentContinuationKind = TCronContinuationKind.cckActive;
  lHost := CronSystemZoneRules;
  aDue.LastExecution := CronMsToDateTime(CronDateTimeToMs(aLast));
  aDue.LastDueUtcMs := Low(Int64);
  if aLast > 0 then
  begin
    lLocalMs := CronDateTimeToMs(aLast);
    lLastMap := lHost.MapLocal(lLocalMs);
    while lLastMap.Kind = clkGap do
    begin
      Inc(lLocalMs, 60000);
      lLastMap := lHost.MapLocal(lLocalMs);
    end;
    aDue.LastDueUtcMs := lLastMap.FirstUtcMs;
  end;
  if aNext <= 0 then
  begin
    aDue.NeedsResolve := aNeedsResolve;
    Exit;
  end;
  if not IsWithinValidityWindow(aNext) then Exit;
  lMap := lHost.MapLocal(CronDateTimeToMs(aNext));
  aDue.BaseUtcMs := lMap.FirstUtcMs - cCronMsPerSecond;
  if (lMap.Kind = clkUnique) and (aNeedsResolve or ((Trim(fExceptPlan) = '') and
    not IsHolidayDue(lMap.FirstUtcMs, lHost))) then
    aDue.NextDueUtcMs := lMap.FirstUtcMs
  else begin
    if (lMap.Kind = clkOverlap) and (aDue.LastDueUtcMs <> Low(Int64)) then
    begin
      if (aDue.LastDueUtcMs < lMap.FirstUtcMs) and
        ((fTimeZoneKind <> TCronTimeZoneKind.ctzLocal) or
        (fDstFallPolicy in [dfpRunTwice, dfpRunOncePreferSecondInstance])) then
      begin
        lLastMap := lHost.MapLocal(CronDateTimeToMs(aLast));
        if (lLastMap.Kind = clkOverlap) and (lLastMap.SecondUtcMs >= lMap.FirstUtcMs) and
          (lLastMap.SecondUtcMs < lMap.SecondUtcMs) then
          aDue.LastDueUtcMs := lLastMap.SecondUtcMs;
      end;
      if lMap.FirstUtcMs <= aDue.LastDueUtcMs then aDue.BaseUtcMs := aDue.LastDueUtcMs;
    end;
    lFindResult := SearchDueUtc(aDue.BaseUtcMs, lHost, lDueUtcMs, aDue.SearchZone);
    case lFindResult of
      fnsNotFound:
        begin
          if aDue.NeedsResolve or (Trim(fExceptPlan) <> '') then aDue.NextSchedule := 0;
          Exit;
        end;
      fnsSearchLimitReached:
        begin
          aDue.ResolveFromUtcMs := Max(aDue.BaseUtcMs, lDueUtcMs);
          aDue.NextDueUtcMs := aDue.BaseUtcMs + cCronMsPerSecond;
          aDue.NextSchedule := CronMsToDateTime(lHost.UtcToLocalMs(aDue.NextDueUtcMs));
          aDue.HostZone := lHost;
          aDue.NeedsResolve := True;
          Exit(True);
        end;
    end;
    aDue.NextDueUtcMs := lDueUtcMs;
    aDue.NextSchedule := CronMsToDateTime(lHost.UtcToLocalMs(aDue.NextDueUtcMs));
    if fTimeZoneKind = TCronTimeZoneKind.ctzLocal then aDue.HostZone := lHost;
  end;
  if (aDue.NextDueUtcMs = Low(Int64)) or not IsDueWithinValidityWindow(aDue.NextDueUtcMs, lHost) then Exit;
  aDue.NextSchedule := CronMsToDateTime(lHost.UtcToLocalMs(aDue.NextDueUtcMs));
  aDue.NeedsResolve := aNeedsResolve;
  if (fTimeZoneKind = TCronTimeZoneKind.ctzLocal) or aNeedsResolve then aDue.HostZone := lHost;
  Result := True;
end;

procedure TmaxCronEvent.SetDialect(const aValue: TmaxCronDialect);
var
  lSample: TCronScheduleClock;
  lPrepared, lOldCachedPlan: TCronSchedulePlan;
  lPlanState: TCronClockState;
  lCronStaged: TCronStagedCronSearch;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lPrepared := nil;
  lOldCachedPlan := nil;
  fLock.Acquire;
  try
    repeat
      if fDialect = aValue then Exit;
      if (fScheduleKind = TCronScheduleKind.Cron) and
        ((lPrepared = nil) or not SameClockStateLocked(lPlanState)) then
      begin
        FreeAndNil(lPrepared);
        lPrepared := BuildCronSchedulerLocked(FEventPlan, aValue, FEventPlan <> '');
        lPlanState := CaptureClockStateLocked;
      end;
      if not ScheduleClockReadyLocked(
        CronBootstrapClockLocked((fScheduleKind = TCronScheduleKind.Cron) and (FEventPlan <> '')),
        lSample) then Continue;
      if (fScheduleKind = TCronScheduleKind.Cron) and (FEventPlan <> '') then
      begin
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if lEffContinuationKind = TCronContinuationKind.cckRearm then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        if not StageCronSearchLocked(lPrepared, lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged) then Continue;
      end;
      Break;
    until False;
    if fScheduleKind = TCronScheduleKind.Cron then
      SwapCronSchedulerLocked(lPrepared, lOldCachedPlan)
    else
      InvalidateCachedSearchPlanLocked(lOldCachedPlan);
    fDialect := aValue;
    Inc(fCronEligibilityRevision);
    if (fScheduleKind = TCronScheduleKind.Cron) and (FEventPlan <> '') then
    begin
      Inc(fScheduleGeneration);
      CancelPendingRearmLocked(@lDeferredZones);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lPrepared.Free;
    lOldCachedPlan.Free;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

function TmaxCronEvent.GetEnabled: boolean;
begin
  fLock.Acquire;
  try
    Result := FEnabled;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetExceptPlan: string;
var
  lSnapshot: string;
begin
  fLock.Acquire;
  try
    lSnapshot := fExceptPlan;
  finally
    fLock.Release;
  end;
  Result := lSnapshot;
end;

procedure TmaxCronEvent.SetExceptPlan(const aValue: string);
var
  lSample: TCronScheduleClock;
  lPrepared, lOldCachedPlan: TCronSchedulePlan;
  lPlanState: TCronClockState;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
  lBaseUtcMs: Int64;
  lEffContinuationKind: TCronContinuationKind;
begin
  lSample := Default(TCronScheduleClock);
  lCronStaged := Default(TCronStagedCronSearch);
  lOverrides := Default(TCronSearchOverrides);
  lDeferredZones := Default(TCronDeferredZones);
  lBaseUtcMs := 0;
  lPrepared := nil;
  lOldCachedPlan := nil;
  fLock.Acquire;
  try
    repeat
      if fExceptPlan = aValue then Exit;
      if fScheduleKind = TCronScheduleKind.Interval then
      begin
        if Trim(aValue) <> '' then raise Exception.Create(cExceptPlanIntervalPlan);
        fExceptPlan := aValue;
        InvalidateCachedSearchPlanLocked(lOldCachedPlan);
        Inc(fCronEligibilityRevision);
        Exit;
      end;
      if (lPrepared = nil) or not SameClockStateLocked(lPlanState) then
      begin
        FreeAndNil(lPrepared);
        lPrepared := BuildCronSchedulerLocked(FEventPlan, fDialect, FEventPlan <> '');
        lPrepared.HashSeed := GetHashSeed;
        lPrepared.ExceptPlan := aValue;
        lPlanState := CaptureClockStateLocked;
      end;
      if not ScheduleClockReadyLocked(CronBootstrapClockLocked(FEventPlan <> ''), lSample) then Continue;
      if FEventPlan <> '' then
      begin
        lBaseUtcMs := fLastDueUtcMs;
        if lBaseUtcMs = Low(Int64) then
          lBaseUtcMs := CronInstantFloorSecond(lSample.Clock.UtcUs) * cCronMsPerSecond;
        lEffContinuationKind := fContinuationKind;
        if lEffContinuationKind = TCronContinuationKind.cckRearm then
          lEffContinuationKind := TCronContinuationKind.cckNone;
        lOverrides := Default(TCronSearchOverrides);
        lOverrides.Scheduler := lPrepared;
        lOverrides.OverrideExceptPlan := True;
        lOverrides.ExceptPlan := aValue;
        if not StageCronSearchLocked(lBaseUtcMs, Low(Int64), lEffContinuationKind,
          False, lCronStaged, lOverrides) then Continue;
      end;
      Break;
    until False;
    SwapCronSchedulerLocked(lPrepared, lOldCachedPlan);
    fExceptPlan := aValue;
    Inc(fCronEligibilityRevision);
    if FEventPlan <> '' then
    begin
      Inc(fScheduleGeneration);
      CancelPendingRearmLocked(@lDeferredZones);
      if FEnabled then MarkSettledThroughLocked(lBaseUtcMs * cCronUsPerMs);
      ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
      ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False,
        @lDeferredZones, lBaseUtcMs * cCronUsPerMs);
      MarkSchedulerHeapDirty;
    end;
  finally
    fLock.Release;
    lPrepared.Free;
    lOldCachedPlan.Free;
    lDeferredZones.ReleaseAll;
    Finalize(lCronStaged.Outcome.EventZone);
    Finalize(lCronStaged.Outcome.DueHostZone);
  end;
end;

function TmaxCronEvent.GetEventPlan: string;
var
  lSnapshot: string;
begin
  fLock.Acquire;
  try
    lSnapshot := FEventPlan;
  finally
    fLock.Release;
  end;
  Result := lSnapshot;
end;

function TmaxCronEvent.GetId: Int64;
begin
  fLock.Acquire;
  try
    Result := fId;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetHashSeed: string;
begin
  if FName <> '' then
    Exit(FName);
  Result := '#' + CronIntToStr(fId);
end;

function TmaxCronEvent.TryGetHeapScheduleSnapshot(out aId: Int64; out aDueAtUs: Int64): Boolean;
begin
  fLock.Acquire;
  try
    aId := fId;
    aDueAtUs := 0;
    Result := (fScheduleKind = TCronScheduleKind.Cron) and not fPendingDestroy and
      HasCronScheduleWorkLocked and not fPaused and
      (fNextDueUtcMs <> Low(Int64));
    if Result then aDueAtUs := fNextDueUtcMs * cCronUsPerMs;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.IsHeapScheduleCurrent(const aDueAtUs: Int64): Boolean;
begin
  fLock.Acquire;
  try
    Result := (fScheduleKind = TCronScheduleKind.Cron) and not fPendingDestroy and
      HasCronScheduleWorkLocked and not fPaused and
      (fNextDueUtcMs <> Low(Int64)) and (fNextDueUtcMs * cCronUsPerMs = aDueAtUs);
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetName: string;
var
  lSnapshot: string;
begin
  fLock.Acquire;
  try
    lSnapshot := FName;
  finally
    fLock.Release;
  end;
  Result := lSnapshot;
end;

function TmaxCronEvent.GetTag: Integer;
begin
  fLock.Acquire;
  try
    Result := FTag;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetUserData: Pointer;
begin
  fLock.Acquire;
  try
    Result := FUserData;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetUserDataInterface: IInterface;
var
  lSnapshot: ICronInterfaceReference;
begin
  fLock.Acquire;
  try
    lSnapshot := fUserDataReference;
  finally
    fLock.Release;
  end;
  if lSnapshot <> nil then Result := lSnapshot.GetValue
  else Result := nil;
end;

function TmaxCronEvent.GetOnScheduleEvent: TmaxCronNotifyEvent;
begin
  fLock.Acquire;
  try
    Result := FOnScheduleEvent;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetOnScheduleProc: TmaxCronNotifyProc;
var
  lSnapshot: TmaxCronNotifyProc;
begin
  fLock.Acquire;
  try
    lSnapshot := FOnScheduleProc;
  finally
    fLock.Release;
  end;
  Result := lSnapshot;
end;

function TmaxCronEvent.GetOnDeadLetterEvent: TmaxCronDeadLetterEvent;
begin
  fLock.Acquire;
  try
    Result := FOnDeadLetterEvent;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetOnDeadLetterProc: TmaxCronDeadLetterProc;
var
  lSnapshot: TmaxCronDeadLetterProc;
begin
  fLock.Acquire;
  try
    lSnapshot := FOnDeadLetterProc;
  finally
    fLock.Release;
  end;
  Result := lSnapshot;
end;

function TmaxCronEvent.GetInvokeMode: TmaxCronInvokeMode;
begin
  fLock.Acquire;
  try
    Result := fInvokeMode;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetDialect: TmaxCronDialect;
begin
  fLock.Acquire;
  try
    Result := fDialect;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetRetryMaxAttempts: Integer;
begin
  fLock.Acquire;
  try
    Result := fRetryMaxAttempts;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetRetryInitialDelayMs: Cardinal;
begin
  fLock.Acquire;
  try
    Result := fRetryInitialDelayMs;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetRetryBackoffMultiplier: Double;
begin
  fLock.Acquire;
  try
    Result := fRetryBackoffMultiplier;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetRetryMaxDelayMs: Cardinal;
begin
  fLock.Acquire;
  try
    Result := fRetryMaxDelayMs;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetTimeZoneId: string;
var
  lSnapshot: string;
begin
  fLock.Acquire;
  try
    lSnapshot := fTimeZoneId;
  finally
    fLock.Release;
  end;
  Result := lSnapshot;
end;

function TmaxCronEvent.GetDstSpringPolicy: TmaxCronDstSpringPolicy;
begin
  fLock.Acquire;
  try
    Result := fDstSpringPolicy;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetDstFallPolicy: TmaxCronDstFallPolicy;
begin
  fLock.Acquire;
  try
    Result := fDstFallPolicy;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetWeekdaysOnly: Boolean;
begin
  fLock.Acquire;
  try
    Result := fWeekdaysOnly;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetExcludedDatesCsv: string;
var
  lSnapshot: string;
begin
  fLock.Acquire;
  try
    lSnapshot := fExcludedDatesCsv;
  finally
    fLock.Release;
  end;
  Result := lSnapshot;
end;

function TmaxCronEvent.GetBlackoutStartTime: TDateTime;
begin
  fLock.Acquire;
  try
    Result := fBlackoutStartTime;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetBlackoutEndTime: TDateTime;
begin
  fLock.Acquire;
  try
    Result := fBlackoutEndTime;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetValidFrom: TDateTime;
begin
  fLock.Acquire;
  try
    Result := FValidFrom;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetValidTo: TDateTime;
begin
  fLock.Acquire;
  try
    Result := FValidTo;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetNextSchedule: TDateTime;
var
  lSample: TCronScheduleClock;
begin
  lSample := Default(TCronScheduleClock);
  fLock.Acquire;
  try
    repeat
      if fPaused or (fContinuationKind = TCronContinuationKind.cckRearm) then Exit(0);
      if fScheduleKind <> TCronScheduleKind.Interval then Exit(fNextSchedule);
      if not FEnabled or not fIntervalHasDeadline then Exit(0);
    until ScheduleClockReadyLocked(sckWallMono, lSample);
    Result := CronInstantUsToDateTime(lSample.Clock.WallUs + fIntervalDueUs - lSample.Clock.MonoUs);
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetLastExecution: TDateTime;
begin
  fLock.Acquire;
  try
    Result := fLastExecutionTime;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetNumOfExecutionsPerformed: uint64;
begin
  fLock.Acquire;
  try
    Result := fNumOfExecutions;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetOverlapMode: TmaxCronOverlapMode;
begin
  fLock.Acquire;
  try
    Result := fOverlapMode;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetDayMatchMode: TmaxCronDayMatchMode;
begin
  fLock.Acquire;
  try
    Result := fDayMatchMode;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.GetMisfirePolicy: TmaxCronMisfirePolicy;
begin
  fLock.Acquire;
  try
    Result := fMisfirePolicy;
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.IntervalTicketBaseEligibleLocked(const aSeq: UInt64;
  out aNeedZoneCheck: Boolean; out aValidFrom, aValidTo: TDateTime;
  out aIntervalMs: Cardinal; out aBatchAnchorMs, aSlotMs: Int64): Boolean;
var
  lEntry: TCronSettleEntry;
begin
  Result := False;
  aNeedZoneCheck := False;
  aValidFrom := 0;
  aValidTo := 0;
  aIntervalMs := 0;
  aBatchAnchorMs := 0;
  aSlotMs := 0;
  if (aSeq < fSettleHeadSeq) or (aSeq >= fSettleNextSeq) then Exit;
  lEntry := fSettleEntries[Integer(aSeq - fSettleHeadSeq)];
  if lEntry.Settled or fPendingDestroy or (fScheduleKind <> TCronScheduleKind.Interval) or
    (lEntry.IntervalGeneration <> fIntervalRunGeneration) or
    (not FEnabled and not (fAutomaticallyDisabled and (lEntry.ExecutionReserved or lEntry.SelectedBeforeExpiry))) then Exit;
  Result := True;
  if (FValidFrom = 0) and (FValidTo = 0) then Exit;
  aNeedZoneCheck := True;
  aValidFrom := FValidFrom;
  aValidTo := FValidTo;
  aIntervalMs := fIntervalMs;
  aBatchAnchorMs := lEntry.IntervalBatchAnchorMs;
  aSlotMs := CronFloorDiv(lEntry.DueUtcUs, cCronUsPerMs);
end;

function TmaxCronEvent.IntervalTicketEligibleLocked(const aSeq: UInt64;
  const aHostZone: ICronZoneRules): Boolean;
var
  lWindow: TCronIntervalWindow;
  lNeedZone: Boolean;
  lValidFrom, lValidTo: TDateTime;
  lIntervalMs: Cardinal;
  lBatchAnchorMs, lSlotMs: Int64;
begin
  Result := IntervalTicketBaseEligibleLocked(aSeq, lNeedZone, lValidFrom, lValidTo,
    lIntervalMs, lBatchAnchorMs, lSlotMs);
  if not Result or not lNeedZone then Exit;
  if aHostZone <> nil then
    lWindow := CronIntervalWindow(aHostZone, lValidFrom, lValidTo)
  else
    lWindow := CronIntervalWindow(CronSystemZoneRules, lValidFrom, lValidTo);
  Result := CronIntervalSlotEligible(lWindow, lBatchAnchorMs, lSlotMs, lIntervalMs);
end;

function TmaxCronEvent.CronTicketNeedsEligibilityCheckLocked(const aTicket: TCronDispatchTicket): Boolean;
begin
  Result := (aTicket.CronEligibilityRevision <> fCronEligibilityRevision) and
    (aTicket.RunGeneration = 0) and (aTicket.ManualSeq = 0) and
    not aTicket.Recovery and not aTicket.DetachedInterval;
end;

function TmaxCronEvent.TicketReservedLocked(const aTicket: TCronDispatchTicket): Boolean;
begin
  if aTicket.ManualSeq <> 0 then Exit(fManualReserved.Contains(aTicket.ManualSeq));
  Result := (aTicket.SettleSeq >= fSettleHeadSeq) and (aTicket.SettleSeq < fSettleNextSeq) and
    fSettleEntries[Integer(aTicket.SettleSeq - fSettleHeadSeq)].ExecutionReserved;
end;

function TmaxCronEvent.CanReplaceManualFollowerLocked: Boolean;
var
  lPending: TCronDispatchTicket;
begin
  if (fOverlapMode <> TmaxCronOverlapMode.omSerializeCoalesce) or (fPendingExecutions.Count = 0) then
    Exit(False);
  lPending := fPendingExecutions.PeekObject.fTicket;
  // This due can take the pending manual charge instead of adding a charge.
  Result := (lPending.ManualSeq <> 0) and TicketReservedLocked(lPending);
end;

function TmaxCronEvent.CronHasExecutionCapacityLocked(const aDeferred: PCronDeferredZones): Boolean;
var
  lLimit: LongWord;
begin
  lLimit := fScheduler.ExecutionLimit;
  Result := (lLimit = 0) or (EffectiveDueCountLocked < lLimit) or CanReplaceManualFollowerLocked;
  // Until a reservation starts, a launch failure or discard can return its
  // charge. Keep the due in place so the next pass can retry it.
  if not Result and (fNumOfExecutions >= lLimit) then DisableAutomaticallyLocked(aDeferred);
end;

function TmaxCronEvent.TryReserveExecutionLocked(var aTicket: TCronDispatchTicket;
  const aReplace: TCronDispatchTicket; const aDeferred: PCronDeferredZones;
  const aHasIntervalEligible: Boolean; const aIntervalEligible: Boolean): Boolean;
var
  lEntry: TCronSettleEntry;
  lIndex: Integer;
  lLimit: LongWord;
  lEffectiveDue: UInt64;
  lTransfer: Boolean;
begin
  if aTicket.Recovery then Exit(RecoveryTicketCurrentLocked(aTicket));
  lLimit := GetExecutionLimitLocked;
  if aTicket.ManualSeq <> 0 then
  begin
    if fPendingDestroy or not FEnabled then Exit(False);
    if lLimit <> 0 then
    begin
      lEffectiveDue := EffectiveDueCountLocked;
      if lEffectiveDue >= lLimit then Exit(False);
      // A cron pass has already selected this due. An extra request cannot
      // take its last available slot between selection and dispatch admission.
      if (fCronSelectedSeq <> 0) and (fScheduleKind = TCronScheduleKind.Cron) and
        (lEffectiveDue = lLimit - 1) then Exit(False);
    end;
    fManualReserved.Add(aTicket.ManualSeq);
    aTicket.ExecutionGeneration := fExecutionGeneration;
    Inc(fNumOfDue);
    Exit(True);
  end;
  if aTicket.SettleSeq = fCronSelectedSeq then fCronSelectedSeq := 0;
  // Admitted tickets continue; selection alone does not survive a pause.
  if fPaused or (aTicket.PauseGeneration <> fPauseGeneration) then Exit(False);
  if aTicket.DetachedInterval then
  begin
    if not DetachedTicketEligibleLocked(aTicket.SettleSeq) then Exit(False);
  end else if aTicket.RunGeneration <> 0 then
  begin
    if aHasIntervalEligible then
    begin
      if not aIntervalEligible then Exit(False);
    end else if not IntervalTicketEligibleLocked(aTicket.SettleSeq) then
      Exit(False);
  end else if fPendingDestroy or (not FEnabled and
    (TInterlocked.CompareExchange(fAllowDisabledDispatch, 0, 0) = 0)) then Exit(False);
  if (aTicket.SettleSeq < fSettleHeadSeq) or (aTicket.SettleSeq >= fSettleNextSeq) then Exit(False);
  lIndex := Integer(aTicket.SettleSeq - fSettleHeadSeq);
  lEntry := fSettleEntries[lIndex];
  if lEntry.Settled then Exit(False);
  lTransfer := TicketReservedLocked(aReplace);
  if not aTicket.DetachedInterval and not lTransfer and (lLimit <> 0) and
    (EffectiveDueCountLocked >= lLimit) then
  begin
    if fNumOfExecutions >= lLimit then DisableAutomaticallyLocked(aDeferred);
    Exit(False);
  end;

  lEntry.ExecutionReserved := True;
  UpdateSettleEntryLocked(lIndex, lEntry);
  aTicket.ExecutionGeneration := fExecutionGeneration;
  Inc(fNumOfDue);
  Result := True;
end;

function TmaxCronEvent.TryReserveExecution(var aTicket: TCronDispatchTicket;
  const aReplace: TCronDispatchTicket): Boolean;
var
  lBaseOk, lNeedZone, lHasZone, lZoneEligible: Boolean;
  lValidFrom, lValidTo, lSnapValidFrom, lSnapValidTo: TDateTime;
  lIntervalMs, lSnapIntervalMs: Cardinal;
  lAnchorMs, lSlotMs, lSnapAnchorMs, lSnapSlotMs, lCurHostZoneRev, lSnapHostZoneRev: Int64;
  lWindow: TCronIntervalWindow;
  lDeferredZones: TCronDeferredZones;
begin
  lHasZone := False;
  lZoneEligible := False;
  lSnapValidFrom := 0;
  lSnapValidTo := 0;
  lSnapIntervalMs := 0;
  lSnapAnchorMs := 0;
  lSnapSlotMs := 0;
  lSnapHostZoneRev := 0;
  lDeferredZones := Default(TCronDeferredZones);
  repeat
    fLock.Acquire;
    try
      if not aTicket.Recovery and (aTicket.ManualSeq = 0) and not aTicket.DetachedInterval and
        (aTicket.RunGeneration <> 0) then
      begin
        lBaseOk := IntervalTicketBaseEligibleLocked(aTicket.SettleSeq, lNeedZone,
          lValidFrom, lValidTo, lIntervalMs, lAnchorMs, lSlotMs);
        if not lBaseOk then
          Exit(TryReserveExecutionLocked(aTicket, aReplace, @lDeferredZones, True, False));
        if not lNeedZone then
          Exit(TryReserveExecutionLocked(aTicket, aReplace, @lDeferredZones, True, True));
        if fSharedState <> nil then
          lCurHostZoneRev := fSharedState.GetCronHostZoneRevision
        else
          lCurHostZoneRev := 0;
        if lHasZone and (lValidFrom = lSnapValidFrom) and (lValidTo = lSnapValidTo) and
          (lIntervalMs = lSnapIntervalMs) and (lAnchorMs = lSnapAnchorMs) and (lSlotMs = lSnapSlotMs) and
          (lCurHostZoneRev = lSnapHostZoneRev) then
          Exit(TryReserveExecutionLocked(aTicket, aReplace, @lDeferredZones, True, lZoneEligible));
        lSnapValidFrom := lValidFrom;
        lSnapValidTo := lValidTo;
        lSnapIntervalMs := lIntervalMs;
        lSnapAnchorMs := lAnchorMs;
        lSnapSlotMs := lSlotMs;
        lSnapHostZoneRev := lCurHostZoneRev;
      end else
        Exit(TryReserveExecutionLocked(aTicket, aReplace, @lDeferredZones));
    finally
      fLock.Release;
      lDeferredZones.ReleaseAll;
    end;
    lWindow := CronIntervalWindow(CronSystemZoneRules, lSnapValidFrom, lSnapValidTo);
    try
      lZoneEligible := CronIntervalSlotEligible(lWindow, lSnapAnchorMs, lSnapSlotMs, lSnapIntervalMs);
    finally
      Finalize(lWindow.Zone);
    end;
    lHasZone := True;
  until False;
end;

procedure TmaxCronEvent.RevokeTicketLocked(const aSeq: UInt64; const aSettle: Boolean);
var
  lIndex: Integer;
  lEntry: TCronSettleEntry;
  lRefunded, lReleasedCapacity: Boolean;
begin
  if (aSeq < fSettleHeadSeq) or (aSeq >= fSettleNextSeq) then Exit;
  lIndex := Integer(aSeq - fSettleHeadSeq);
  lEntry := fSettleEntries[lIndex];
  if lEntry.Settled or lEntry.ExecutionStarted then Exit;
  lRefunded := lEntry.ExecutionReserved;
  lReleasedCapacity := lRefunded or (aSettle and lEntry.DetachedReplay);
  if lRefunded then
  begin
    Dec(fNumOfDue);
    lEntry.ExecutionReserved := False;
  end;
  if aSettle then
  begin
    if lEntry.DetachedPending then
    begin
      lEntry.DetachedPending := False;
      Dec(fDetachedPendingCount);
    end;
    lEntry.Settled := True;
  end;
  UpdateSettleEntryLocked(lIndex, lEntry);
  if lReleasedCapacity then
    ResumeCapacityWakeLocked;
end;

procedure TmaxCronEvent.RevokeIneligibleIntervalTicketsLocked(const aNewRun: Boolean;
  const aPrecomputedEligible: TArray<Boolean>);
var
  i: Integer;
  lEntry: TCronSettleEntry;
  lSeq: UInt64;
  lEligible: Boolean;
begin
  if aNewRun then RevokeDetachedIntervalTicketsLocked;
  for i := 0 to fSettleEntries.Count - 1 do
  begin
    lEntry := fSettleEntries[i];
    if (lEntry.IntervalGeneration = 0) or lEntry.ExecutionStarted or lEntry.Settled then Continue;
    lSeq := fSettleHeadSeq + UInt64(i);
    if aNewRun then
      lEligible := False
    else if (Length(aPrecomputedEligible) = fSettleEntries.Count) then
      lEligible := aPrecomputedEligible[i]
    else
      lEligible := IntervalTicketEligibleLocked(lSeq);
    if not lEligible then RevokeTicketLocked(lSeq, True);
  end;
  DrainSettledPrefixLocked;
end;

procedure TmaxCronEvent.ReleaseReservation(const aTicket: TCronDispatchTicket);
begin
  fLock.Acquire;
  try
    if aTicket.ManualSeq <> 0 then
    begin
      if fManualReserved.Remove(aTicket.ManualSeq) then
      begin
        Dec(fNumOfDue);
        ResumeCapacityWakeLocked;
      end;
    end else
      RevokeTicketLocked(aTicket.SettleSeq, False);
  finally
    fLock.Release;
  end;
end;

procedure TmaxCronEvent.MarkPendingDestroy;
begin
  fLock.Acquire;
  try
    fPendingDestroy := True;
    Inc(fRecoveryConfigurationGeneration);
    fOutstandingRecoverySeq := 0;
    fPaused := False;
    fPausedRemainingUs := 0;
    fAutomaticallyDisabled := False;
    fExpiredInSharedScope := False;
    // Clear continuation state without releasing fDueHostZone here because callers
    // (Delete, Clear, replacement RestoreScheduleState) still hold fItemsLock.
    // ReleasePendingDestroy detaches and finalizes fDueHostZone and fEventZone
    // after both locks are released. Preserve fNextSchedule when no continuation
    // was active so retained handles keep their last scheduled timestamp.
    if fContinuationKind <> TCronContinuationKind.cckNone then
    begin
      fContinuationKind := TCronContinuationKind.cckNone;
      fNextSchedule := 0;
    end;
    fNextDueUtcMs := Low(Int64);
    fResolveFromUtcMs := Low(Int64);
    FEnabled := False;
    fIntervalDueUs := 0;
    Inc(fIntervalRunGeneration);
    fIntervalAwaitingCompletion := False;
    RevokeDetachedIntervalTicketsLocked;
    SetIntervalWakeLocked(0, False);
    RevokeIneligibleIntervalTicketsLocked;
  finally
    fLock.Release;
  end;
  MarkSchedulerHeapDirty;
end;

procedure TmaxCronEvent.ReleasePendingDestroy(const aDiscardUnpublished: Boolean);
var
  lPending, lCurrent: ICronExecution;
  lExecution: TCronExecution;
  lScheduleProc: TmaxCronNotifyProc;
  lDeadLetterProc: TmaxCronDeadLetterProc;
  lEmpty: Pointer;
  lUserData: ICronInterfaceReference;
  lHoliday: ICronHolidayReference;
  lHolidayDays: TMaxCronHolidayDaySet;
  lDeferredZones: TCronDeferredZones;
  lError: TCronCleanupError;
begin
  lDeferredZones := Default(TCronDeferredZones);
  fLock.Acquire;
  try
    lPending := TakePendingChainLocked;
    lDeferredZones.ParkLocked(fDueHostZone);
    lDeferredZones.ParkLocked(fEventZone);
    FOnScheduleEvent := nil;
    lEmpty := nil;
    Move(FOnScheduleProc, lScheduleProc, SizeOf(Pointer));
    Move(lEmpty, FOnScheduleProc, SizeOf(Pointer));
    lUserData := fUserDataReference;
    fUserDataReference := nil;
    if aDiscardUnpublished then
    begin
      // Releases can re-enter these setters, including during another row's cleanup.
      fDiscardedUnpublished := True;
      // Unpublished candidates have no live execution that needs dead-letter hooks.
      FOnDeadLetterEvent := nil;
      Move(FOnDeadLetterProc, lDeadLetterProc, SizeOf(Pointer));
      Move(lEmpty, FOnDeadLetterProc, SizeOf(Pointer));
    end;
    lHoliday := fHolidayReference;
    fHolidayReference := nil;
    fHolidayCalendarId := '';
    lHolidayDays := fHolidayDays;
    fHolidayDays := Default(TMaxCronHolidayDaySet);
  finally
    fLock.Release;
  end;

  lError := Default(TCronCleanupError);
  lCurrent := lPending;
  while lCurrent <> nil do
  begin
    try
      lCurrent.AsObject.Finish(TCronExecutionState.cesPending, TCronExecutionState.cesDiscarded);
    except
      lError.Capture;
    end;
    lCurrent := lCurrent.AsObject.fNextDrain;
  end;
  // Clear each local before invoking its final release. FPC interface
  // assignment can leave the destination unchanged if _Release raises.
  try
    lDeferredZones.ReleaseAll;
  except
    lError.Capture;
  end;
  try
    Finalize(lScheduleProc);
  except
    lError.Capture;
  end;
  try
    Finalize(lUserData);
  except
    lError.Capture;
  end;
  try
    Finalize(lHoliday);
  except
    lError.Capture;
  end;
  try
    Finalize(lHolidayDays);
  except
    lError.Capture;
  end;
  try
    Finalize(lDeadLetterProc);
  except
    lError.Capture;
  end;
  while lPending <> nil do
  begin
    // Discarded followers exclusively belong to this removal. Release their
    // callbacks before destroying the execution wrappers.
    lCurrent := lPending;
    lPending := lCurrent.AsObject.fNextDrain;
    lCurrent.AsObject.fNextDrain := nil;
    lExecution := lCurrent.AsObject;
    try
      Finalize(lExecution.fOnProc);
    except
      lError.Capture;
    end;
    try
      Finalize(lCurrent);
    except
      lError.Capture;
    end;
  end;
  lError.RaiseIfAny;
end;

function TmaxCronEvent.CanFreeNow: Boolean;
begin
  fLock.Acquire;
  try
    Result := (fExecDepth = 0);
  finally
    fLock.Release;
  end;
end;

function TmaxCronEvent.TryAcquireLive(out aOwnerPointer: Pointer): TCronAdmission;
begin
  aOwnerPointer := nil;
  if (fSharedState <> nil) and not fSharedState.TryEnterLive(aOwnerPointer) then
    Exit(TCronAdmission.cadClosed);

  fLock.Acquire;
  try
    if not fPendingDestroy then
    begin
      Inc(fExecDepth);
      Exit(TCronAdmission.cadAdmitted);
    end;
  finally
    fLock.Release;
  end;

  if fSharedState <> nil then
    fSharedState.LeaveLive;
  Result := TCronAdmission.cadNotAdmitted;
end;

procedure TmaxCronEvent.ReleaseLive;
begin
  fLock.Acquire;
  try
    Dec(fExecDepth);
  finally
    fLock.Release;
  end;
  if fSharedState <> nil then
    fSharedState.LeaveLive;
end;

procedure DrainExecutionChain(var aHead: ICronExecution; const aTo: TCronExecutionState);
var
  lMember: ICronExecution;
  lError: TCronCleanupError;
begin
  lError := Default(TCronCleanupError);
  while aHead <> nil do
  begin
    lMember := aHead;
    aHead := lMember.AsObject.fNextDrain;
    lMember.AsObject.fNextDrain := nil;
    try
      lMember.AsObject.Finish(TCronExecutionState.cesPending, aTo);
    except
      lError.Capture;
    end;
    try
      // Release the follower's callback before destroying TCronExecution so a
      // throwing callback destructor never leaks the execution wrapper.
      Finalize(lMember.AsObject.fOnProc);
    except
      lError.Capture;
    end;
    try
      // Finalize clears lMember before _Release so a throwing destructor
      // never double-releases on FPC or strands the rest of the follower chain.
      Finalize(lMember);
    except
      lError.Capture;
    end;
  end;
  lError.RaiseIfAny;
end;

function TmaxCronEvent.TakePendingChainLocked: ICronExecution;
var
  lMember, lTail: ICronExecution;
begin
  Result := nil;
  lTail := nil;
  while fPendingExecutions.Count > 0 do
  begin
    lMember := fPendingExecutions.Dequeue;
    lMember.AsObject.fNextDrain := nil;
    if lTail <> nil then
      lTail.AsObject.fNextDrain := lMember
    else
      Result := lMember;
    lTail := lMember;
  end;
end;

function TmaxCronEvent.TakeOrphansChainLocked: ICronExecution;
{$IFDEF MAXCRON_TESTS}
var
  lCount: Integer;
{$ENDIF}
begin
  {$IFDEF MAXCRON_TESTS}
  lCount := fPendingExecutions.Count;
  {$ENDIF}
  Result := TakePendingChainLocked;
  {$IFDEF MAXCRON_TESTS}
  if lCount > 0 then
    TInterlocked.Add(gMaxCronExecutionCountsForTests.OrphanedFollowers, lCount);
  {$ENDIF}
end;

function TmaxCronEvent.AdmitHead(const aExecution: TCronExecution; const aState: TCronExecutionState;
  const aHoldsSlot: Boolean): TCronAdmission;
var
  lStillValid: Boolean;
begin
  if not TryReserveExecution(aExecution.fTicket, Default(TCronDispatchTicket)) then
    Exit(TCronAdmission.cadNotAdmitted);

  try
    {$IFDEF MAXCRON_TESTS}
    if Assigned(gMaxCronAdmissionHook) then
      gMaxCronAdmissionHook(Self, cCronCheckGateForTests);
    {$ENDIF}
    if aState = TCronExecutionState.cesQueued then
    begin
      Result := TCronAdmission.cadAdmitted;
      if (fSharedState <> nil) and fSharedState.IsAdmissionClosed then
        Result := TCronAdmission.cadClosed
      else begin
        fLock.Acquire;
        try
          if aExecution.fTicket.Recovery then
            lStillValid := not fPendingDestroy and RecoveryTicketCurrentLocked(aExecution.fTicket)
          else if aExecution.fTicket.ManualSeq <> 0 then
            lStillValid := not fPendingDestroy and TicketReservedLocked(aExecution.fTicket)
          else
            lStillValid := not fPendingDestroy and not fPaused and
              (aExecution.fTicket.PauseGeneration = fPauseGeneration) and
              TicketReservedLocked(aExecution.fTicket);
          if lStillValid and aExecution.fTicket.DetachedInterval then
            AddActiveDetachedLocked(aExecution);
        finally
          fLock.Release;
        end;
        if not lStillValid then
          Result := TCronAdmission.cadNotAdmitted;
      end;
    end else begin
      Result := TryAcquireLive(aExecution.fOwnerPointer);
      if Result = TCronAdmission.cadAdmitted then
      begin
        fLock.Acquire;
        try
          if aExecution.fTicket.Recovery then
            lStillValid := not fPendingDestroy and RecoveryTicketCurrentLocked(aExecution.fTicket)
          else if aExecution.fTicket.ManualSeq <> 0 then
            lStillValid := not fPendingDestroy and TicketReservedLocked(aExecution.fTicket)
          else
            lStillValid := not fPendingDestroy and not fPaused and
              (aExecution.fTicket.PauseGeneration = fPauseGeneration) and
              TicketReservedLocked(aExecution.fTicket);
          if lStillValid and aExecution.fTicket.DetachedInterval then
            AddActiveDetachedLocked(aExecution);
        finally
          fLock.Release;
        end;
        if not lStillValid then
        begin
          ReleaseLive;
          Result := TCronAdmission.cadNotAdmitted;
        end;
      end;
    end;
  except
    ReleaseReservation(aExecution.fTicket);
    raise;
  end;
  if Result <> TCronAdmission.cadAdmitted then
  begin
    ReleaseReservation(aExecution.fTicket);
    Exit;
  end;
  aExecution.fHoldsSlot := aHoldsSlot;
  aExecution.fLive := aState <> TCronExecutionState.cesQueued;
  aExecution.Admit(aState);
end;

function TmaxCronEvent.DispatchScheduledCallbacks(const aInvokeMode: TmaxCronInvokeMode;
  const aOnEvent: TmaxCronNotifyEvent; const aOnProc: TmaxCronNotifyProc;
  const aOverlapMode: TmaxCronOverlapMode; const aTicket: TCronDispatchTicket): TCronAdmission;
var
  lExecution, lPendingExec: TCronExecution;
  lReference, lOrphans: ICronExecution;
  lHead: TCronExecutionState;
  lReplacement: TCronDispatchTicket;
  lCronElig: TCronStagedTicketEligibility;
  lHeadLive, lNeedHeadLive, lSlotFree, lRevokedDetachedHead: Boolean;
  lNeedIntervalZone, lHasIntervalZone, lIntervalZoneEligible, lHasIntervalEligible, lIntervalEligible: Boolean;
  lIntervalBaseOk, lIntervalNeedZone: Boolean;
  lCheckValidFrom, lCheckValidTo, lSnapValidFrom, lSnapValidTo: TDateTime;
  lCheckIntervalMs, lSnapIntervalMs: Cardinal;
  lCheckAnchorMs, lCheckSlotMs, lSnapAnchorMs, lSnapSlotMs, lCurHostZoneRev, lSnapHostZoneRev: Int64;
  lIntervalWindow: TCronIntervalWindow;
  lDeferredZones: TCronDeferredZones;
  lHeadOwner: Pointer;
  {$IFDEF MAXCRON_TESTS}
  lFiredSlotHook, lFiredPendingHook, lNeedSlotHooks, lNeedPendingHook: Boolean;
  {$ENDIF}
begin
  try
    if not Assigned(aOnEvent) and not Assigned(aOnProc) then
      Exit(TCronAdmission.cadNotAdmitted);
    {$IFDEF MAXCRON_TESTS}
    if Assigned(gMaxCronAdmissionHook) then
      gMaxCronAdmissionHook(Self, cCronBeforeExecutionForTests);
    {$ENDIF}
    if (aInvokeMode = TmaxCronInvokeMode.imMainThread) and (TThread.CurrentThread.ThreadID <> MainThreadID) then
      lHead := TCronExecutionState.cesQueued
    else if aInvokeMode in cBackgroundInvokeModes then
      lHead := TCronExecutionState.cesLaunching
    else
      lHead := TCronExecutionState.cesClaimed;

    lExecution := TCronExecution.Create(Self, aInvokeMode, aOnEvent, aOnProc, aOverlapMode, aTicket);
    lReference := lExecution;
    if aOverlapMode = TmaxCronOverlapMode.omAllowOverlap then
    begin
      Result := AdmitHead(lExecution, lHead, False);
    end else begin
      lCronElig := Default(TCronStagedTicketEligibility);
      lHeadLive := False;
      lHeadOwner := nil;
      lDeferredZones := Default(TCronDeferredZones);
      lHasIntervalZone := False;
      lIntervalZoneEligible := False;
      lSnapValidFrom := 0;
      lSnapValidTo := 0;
      lSnapIntervalMs := 0;
      lSnapAnchorMs := 0;
      lSnapSlotMs := 0;
      lSnapHostZoneRev := 0;
      {$IFDEF MAXCRON_TESTS}
      lFiredSlotHook := False;
      lFiredPendingHook := False;
      {$ENDIF}
      try
        repeat
          lNeedHeadLive := False;
          lNeedIntervalZone := False;
          {$IFDEF MAXCRON_TESTS}
          lNeedSlotHooks := False;
          lNeedPendingHook := False;
          {$ENDIF}
          fLock.Acquire;
          try
            if fPendingDestroy then Exit(TCronAdmission.cadNotAdmitted);
            if aTicket.DetachedInterval and HasEarlierDetachedPendingLocked(aTicket.SettleSeq) then
            begin
              // An earlier detached ticket already rolled back to retry; keep serialized replay in order.
              RequeueDetachedTicketLocked(aTicket.SettleSeq, 0);
              Exit(TCronAdmission.cadAdmitted);
            end;
            lRevokedDetachedHead := (aOverlapMode = TmaxCronOverlapMode.omSkipIfRunning) and
              IsSerializedHeadRevokedDetachedLocked and not HasActivePendingFollowerLocked;
            lSlotFree := ((TInterlocked.CompareExchange(fRunning, 0, 0) = 0) or lRevokedDetachedHead) and
              ((aOverlapMode <> TmaxCronOverlapMode.omSkipIfRunning) or not HasActiveDetachedOverlapLocked);
            lHasIntervalEligible := False;
            lIntervalEligible := False;
            if (lSlotFree or (aOverlapMode <> TmaxCronOverlapMode.omSkipIfRunning)) and
              not aTicket.Recovery and (aTicket.ManualSeq = 0) and not aTicket.DetachedInterval and
              (aTicket.RunGeneration <> 0) then
            begin
              lIntervalBaseOk := IntervalTicketBaseEligibleLocked(aTicket.SettleSeq, lIntervalNeedZone,
                lCheckValidFrom, lCheckValidTo, lCheckIntervalMs, lCheckAnchorMs, lCheckSlotMs);
              if not lIntervalBaseOk then
              begin
                lHasIntervalEligible := True;
                lIntervalEligible := False;
              end else if not lIntervalNeedZone then
              begin
                lHasIntervalEligible := True;
                lIntervalEligible := True;
              end else begin
                if fSharedState <> nil then
                  lCurHostZoneRev := fSharedState.GetCronHostZoneRevision
                else
                  lCurHostZoneRev := 0;
                if not lHasIntervalZone or (lCheckValidFrom <> lSnapValidFrom) or
                  (lCheckValidTo <> lSnapValidTo) or (lCheckIntervalMs <> lSnapIntervalMs) or
                  (lCheckAnchorMs <> lSnapAnchorMs) or (lCheckSlotMs <> lSnapSlotMs) or
                  (lCurHostZoneRev <> lSnapHostZoneRev) then
                begin
                  lSnapValidFrom := lCheckValidFrom;
                  lSnapValidTo := lCheckValidTo;
                  lSnapIntervalMs := lCheckIntervalMs;
                  lSnapAnchorMs := lCheckAnchorMs;
                  lSnapSlotMs := lCheckSlotMs;
                  lSnapHostZoneRev := lCurHostZoneRev;
                  lNeedIntervalZone := True;
                end else begin
                  lHasIntervalEligible := True;
                  lIntervalEligible := lIntervalZoneEligible;
                end;
              end;
            end;
            if not lNeedIntervalZone then
            begin
            if lSlotFree then
            begin
              // Stage head admission hooks and live pin outside fLock so fRunning is
              // never published provisionally and no hook runs under fLock.
              {$IFDEF MAXCRON_TESTS}
              if not lFiredSlotHook and Assigned(gMaxCronAdmissionHook) then
              begin
                lFiredSlotHook := True;
                lNeedSlotHooks := True;
                lNeedHeadLive := (lHead <> TCronExecutionState.cesQueued) and not lHeadLive;
              end else
              {$ENDIF}
              if (lHead <> TCronExecutionState.cesQueued) and not lHeadLive then
              begin
                lNeedHeadLive := True;
              end else begin
                if (lHead = TCronExecutionState.cesQueued) and (fSharedState <> nil) and
                  fSharedState.IsAdmissionClosed then
                  Exit(TCronAdmission.cadClosed);
                // Reserve BEFORE publishing fRunning so OOM in fManualReserved.Add cannot wedge fRunning.
                if not TryReserveExecutionLocked(lExecution.fTicket, Default(TCronDispatchTicket),
                  @lDeferredZones, lHasIntervalEligible, lIntervalEligible) then
                  Exit(TCronAdmission.cadNotAdmitted);
                fChainBackground := lHead = TCronExecutionState.cesLaunching;
                if lHead = TCronExecutionState.cesClaimed then
                  fHeadInlineBatchId := aTicket.InlineBatchId
                else
                  fHeadInlineBatchId := 0;
                if lRevokedDetachedHead then
                begin
                  // Preempt the revoked unstarted detached head by replacing fSerializedHead;
                  // its late ApplyTerminal checks fEvent.fSerializedHead = Self under fLock
                  // and will not touch fRunning or the new head's followers.
                  if fPendingExecutions.Count > 0 then
                    lOrphans := TakePendingChainLocked;
                end else if fPendingExecutions.Count > 0 then
                  lOrphans := TakeOrphansChainLocked;
                fSerializedHead := lExecution;
                lExecution.fHoldsSlot := True;
                lExecution.fLive := lHeadLive;
                lExecution.fOwnerPointer := lHeadOwner;
                lHeadLive := False;
                lExecution.Admit(lHead);
                TInterlocked.Exchange(fRunning, 1);
                Result := TCronAdmission.cadAdmitted;
                Break;
              end;
            end else begin
              if aOverlapMode = TmaxCronOverlapMode.omSkipIfRunning then
                Exit(TCronAdmission.cadNotAdmitted);
              if (fSharedState <> nil) and fSharedState.IsAdmissionClosed then
                Exit(TCronAdmission.cadClosed);
              if (aOverlapMode = TmaxCronOverlapMode.omSerializeCoalesce) and (fPendingExecutions.Count > 0) and
                not fPendingExecutions.PeekObject.fTicket.DetachedInterval then
              begin
                if CronTicketNeedsEligibilityCheckLocked(aTicket) and
                  not StageCronTicketEligibleLocked(aTicket, lCronElig) then
                  Continue;
                begin
                  // An excluded replacement must leave the pending follower and
                  // its reservation intact. The caller settles the selection.
                  if CronTicketNeedsEligibilityCheckLocked(aTicket) and not lCronElig.Eligible then
                    Exit(TCronAdmission.cadNotAdmitted);
                  // Only a still-reserved pending ticket supplies credit for its replacement.
                  lPendingExec := fPendingExecutions.PeekObject;
                  if (aTicket.ManualSeq <> 0) and TicketReservedLocked(lPendingExec.fTicket) then
                  begin
                    // Preserve any scheduled follower so it can still be replayed.
                    if fPendingDestroy or not FEnabled then Exit(TCronAdmission.cadNotAdmitted);
                    Exit(TCronAdmission.cadAdmitted);
                  end;
                  {$IFDEF MAXCRON_TESTS}
                  if (fPendingExecutions.Count > 1) and not lFiredPendingHook and
                    Assigned(gMaxCronAdmissionHook) then
                  begin
                    lFiredPendingHook := True;
                    lNeedPendingHook := True;
                  end else
                  {$ENDIF}
                  begin
                    lReplacement := aTicket;
                    if not TryReserveExecutionLocked(lReplacement, lPendingExec.fTicket,
                      @lDeferredZones, lHasIntervalEligible, lIntervalEligible) then
                      Exit(TCronAdmission.cadNotAdmitted);
                    if fPendingExecutions.Count > 1 then
                      fPendingExecutions.RotateFrontToBack;
                    ReleaseReservation(lPendingExec.fTicket);
                    SettleTicket(lPendingExec.fTicket.SettleSeq);
                    lPendingExec.fTicket := lReplacement;
                    Exit(TCronAdmission.cadAdmitted);
                  end;
                end;
              end else begin
                {$IFDEF MAXCRON_TESTS}
                if not lFiredPendingHook and Assigned(gMaxCronAdmissionHook) then
                begin
                  lFiredPendingHook := True;
                  lNeedPendingHook := True;
                  lNeedHeadLive := fChainBackground and not lHeadLive;
                end else
                {$ENDIF}
                if fChainBackground and not lHeadLive then
                begin
                  lNeedHeadLive := True;
                end else begin
                  // Reserve queue storage before committing reservation or enqueue.
                  fPendingExecutions.Reserve(Int64(fPendingExecutions.Count) + 1);
                  if not TryReserveExecutionLocked(lExecution.fTicket, Default(TCronDispatchTicket),
                    @lDeferredZones, lHasIntervalEligible, lIntervalEligible) then
                    Exit(TCronAdmission.cadNotAdmitted);
                  fPendingExecutions.Enqueue(lReference);
                  if fChainBackground then
                  begin
                    lExecution.fOwnerPointer := lHeadOwner;
                    lExecution.fLive := True;
                    lHeadLive := False;
                  end;
                  lExecution.Admit(TCronExecutionState.cesPending);
                  Exit(TCronAdmission.cadAdmitted);
                end;
              end;
            end;
            end;
          finally
            fLock.Release;
          end;
          lDeferredZones.ReleaseAll;

          if lNeedIntervalZone then
          begin
            lIntervalWindow := CronIntervalWindow(CronSystemZoneRules, lSnapValidFrom, lSnapValidTo);
            try
              lIntervalZoneEligible := CronIntervalSlotEligible(
                lIntervalWindow, lSnapAnchorMs, lSnapSlotMs, lSnapIntervalMs);
            finally
              Finalize(lIntervalWindow.Zone);
            end;
            lHasIntervalZone := True;
          end;
          {$IFDEF MAXCRON_TESTS}
          if lNeedSlotHooks and Assigned(gMaxCronAdmissionHook) then
          begin
            gMaxCronAdmissionHook(Self, cCronSlotAcquiredForTests);
            gMaxCronAdmissionHook(Self, cCronCheckGateForTests);
          end;
          if lNeedPendingHook and Assigned(gMaxCronAdmissionHook) then
            gMaxCronAdmissionHook(Self, cCronBeforePendingPublishForTests);
          {$ENDIF}
          if lNeedHeadLive then
          begin
            Result := TryAcquireLive(lHeadOwner);
            if Result <> TCronAdmission.cadAdmitted then
              Exit;
            lHeadLive := True;
          end;
        until False;
      finally
        if lHeadLive then
          ReleaseLive;
        lDeferredZones.ReleaseAll;
      end;
    end;
  except
    // Until admission succeeds the caller's occurrence has no execution to settle it;
    // detached replay entries return atomically to pending retry instead of settling.
    FinishDispatch(aTicket, False, True);
    raise;
  end;

  if Result <> TCronAdmission.cadAdmitted then
    Exit;
  try
    if lOrphans <> nil then
    try
      DrainExecutionChain(lOrphans, TCronExecutionState.cesDiscarded);
    except
      try
        lExecution.TryFinish(lHead, TCronExecutionState.cesRolledBack);
      except
        // Preserve the original orphan-drain exception after rolling back the admitted head.
      end;
      raise;
    end;
    if lHead = TCronExecutionState.cesQueued then
    begin
      try
        lExecution.PublishQueued;
      except
        lExecution.TryFinish(TCronExecutionState.cesQueued, TCronExecutionState.cesRolledBack);
        raise;
      end;
      Exit;
    end;

    try
      {$IFDEF MAXCRON_TESTS}
      if Assigned(gMaxCronBeforeDispatchHook) then
        gMaxCronBeforeDispatchHook(aInvokeMode);
      {$ENDIF}
      if lHead = TCronExecutionState.cesLaunching then
        lExecution.Launch
      else
        ExecuteOnce(lExecution);
    except
      lExecution.TryFinish(lHead, TCronExecutionState.cesRolledBack);
      raise;
    end;
    if (lHead = TCronExecutionState.cesClaimed) and (fSharedState <> nil) then
      fSharedState.FlushPendingFree;
  finally
    lReference := nil;
  end;
end;

constructor TCronExecution.Create(const aEvent: TmaxCronEvent; const aInvokeMode: TmaxCronInvokeMode;
  const aOnEvent: TmaxCronNotifyEvent; const aOnProc: TmaxCronNotifyProc;
  const aOverlapMode: TmaxCronOverlapMode; const aTicket: TCronDispatchTicket);
begin
  inherited Create;
  fEventRef := aEvent;
  fEvent := aEvent;
  fSharedState := aEvent.fSharedState;
  fTicket := aTicket;
  fInvokeMode := aInvokeMode;
  fOverlapMode := aOverlapMode;
  fOnEvent := aOnEvent;
  fOnProc := aOnProc;
end;

destructor TCronExecution.Destroy;
{$IFDEF MAXCRON_TESTS}
var
  lState: TCronExecutionState;
{$ENDIF}
begin
  {$IFDEF MAXCRON_TESTS}
  lState := TCronExecutionState(TInterlocked.CompareExchange(fState, 0, 0));
  if not (lState in [TCronExecutionState.cesNew, TCronExecutionState.cesCompleted,
    TCronExecutionState.cesRolledBack, TCronExecutionState.cesDiscarded]) then
    TInterlocked.Increment(gMaxCronExecutionCountsForTests.Leaked);
  {$ENDIF}
  fEventRef := nil;
  inherited;
end;

function TCronExecution.AsObject: TCronExecution;
begin
  Result := Self;
end;

function TCronExecution.TryMove(const aFrom, aTo: TCronExecutionState): Boolean;
begin
  Result := TInterlocked.CompareExchange(fState, Ord(aTo), Ord(aFrom)) = Ord(aFrom);
end;

procedure TCronExecution.Admit(const aState: TCronExecutionState);
begin
  if not TryMove(TCronExecutionState.cesNew, aState) then
    raise EInvalidOp.Create('Cron execution admitted twice');
  {$IFDEF MAXCRON_TESTS}
  TInterlocked.Increment(gMaxCronExecutionCountsForTests.Admitted);
  {$ENDIF}
end;

function TCronExecution.TryFinish(const aFrom, aTo: TCronExecutionState): Boolean;
begin
  Result := TryMove(aFrom, aTo);
  if Result then
    ApplyTerminal(aFrom, aTo);
end;

procedure TCronExecution.Finish(const aFrom, aTo: TCronExecutionState);
begin
  if TryFinish(aFrom, aTo) then
    Exit;
  {$IFDEF MAXCRON_TESTS}
  TInterlocked.Increment(gMaxCronExecutionCountsForTests.StaleFinishes);
  {$ENDIF}
end;

function TCronExecution.AcquireOccurrencePermit: Boolean;
begin
  fProvisionalRateWindow := 0;
  if (fSharedState = nil) or not fSharedState.HasDispatchLimits then Exit(True);
  fPermitHeld := fSharedState.AcquireDispatchPermit(High(Cardinal), fProvisionalRateWindow);
  Result := fPermitHeld;
end;

procedure TCronExecution.ReleaseOccurrencePermit;
begin
  if not fPermitHeld then Exit;
  fPermitHeld := False;
  fSharedState.ReleaseDispatchPermit(fProvisionalRateWindow);
end;

procedure TCronExecution.EnterRunning(const aConsumeRateCharge: Boolean);
begin
  if not TryMove(TCronExecutionState.cesClaimed, TCronExecutionState.cesRunning) then
    raise EInvalidOp.Create('Cron execution was not claimed');
  // The recorded start consumes its rate charge. Only an unstarted permit is refundable.
  if aConsumeRateCharge then fProvisionalRateWindow := 0;
  if fSharedState <> nil then
  begin
    fSharedState.EnterRunning;
    fSharedState.IncrementCallbackDepth;
    fInCallback := True;
  end;
end;

procedure TCronExecution.LeaveCallback;
begin
  if fInCallback then
  begin
    fInCallback := False;
    fSharedState.DecrementCallbackDepth;
  end;
  ReleaseOccurrencePermit;
end;

procedure TCronExecution.SettleAndDispatchFollowers(const aTo: TCronExecutionState;
  var aChain: ICronExecution; const aSuccessor: ICronExecution);
begin
  try
    if not fDetachedRequeued then
    begin
      if aTo = TCronExecutionState.cesDiscarded then fEvent.ReleaseReservation(fTicket);
      fEvent.FinishDispatch(fTicket, aTo = TCronExecutionState.cesDiscarded,
        aTo = TCronExecutionState.cesRolledBack);
    end;
  finally
    DrainExecutionChain(aChain, aTo);
    if aSuccessor <> nil then
      aSuccessor.AsObject.StartSuccessor;
  end;
end;

procedure TCronExecution.ApplyTerminal(const aFrom, aTo: TCronExecutionState);
var
  lChain, lSuccessor: ICronExecution;
  lNext, lCur: TCronExecution;
  lPreviousProc, lReplacementProc: TmaxCronNotifyProc;
  lEmpty: Pointer;
  lReleaseError: TCronCleanupError;
begin
  lPreviousProc := nil;
  lReplacementProc := nil;
  lReleaseError := Default(TCronCleanupError);
  try
    {$IFDEF MAXCRON_TESTS}
    case aTo of
      TCronExecutionState.cesCompleted: TInterlocked.Increment(gMaxCronExecutionCountsForTests.Completed);
      TCronExecutionState.cesRolledBack: TInterlocked.Increment(gMaxCronExecutionCountsForTests.RolledBack);
      TCronExecutionState.cesDiscarded: TInterlocked.Increment(gMaxCronExecutionCountsForTests.Discarded);
    end;
    {$ENDIF}
    LeaveCallback;
    if (aFrom = TCronExecutionState.cesRunning) and (fSharedState <> nil) then
      fSharedState.LeaveRunning;
    if fHoldsSlot then
    begin
      // Acquire an extra reference to fOnProc outside fLock so transferring it to a
      // dequeued successor under fLock performs zero _AddRef/_Release calls on user code.
      if aTo = TCronExecutionState.cesCompleted then
        lReplacementProc := fOnProc;
      fEvent.fLock.Acquire;
      try
        if fEvent.fSerializedHead = Self then
        begin
          if (aTo = TCronExecutionState.cesCompleted) and not fEvent.fPendingDestroy and
            (fEvent.fPendingExecutions.Count > 0) then
          begin
            lSuccessor := fEvent.fPendingExecutions.Dequeue;
            lNext := lSuccessor.AsObject;
            lNext.fInvokeMode := fInvokeMode;
            lNext.fOverlapMode := fOverlapMode;
            lNext.fOnEvent := fOnEvent;
            lEmpty := nil;
            Move(lNext.fOnProc, lPreviousProc, SizeOf(Pointer));
            Move(lReplacementProc, lNext.fOnProc, SizeOf(Pointer));
            Move(lEmpty, lReplacementProc, SizeOf(Pointer));
            fEvent.fSerializedHead := lNext;
            lNext.fHoldsSlot := True;
            lNext.fFromHandoff := True;
            fEvent.fHeadInlineBatchId := 0;
          end else begin
            // A removed event's caller owns its pending followers.
            if not fEvent.fPendingDestroy then lChain := fEvent.TakePendingChainLocked;
            if aTo = TCronExecutionState.cesRolledBack then
            begin
              // Mark rolled-back detached tickets pending retry before clearing fRunning
              // so a concurrent producer loop cannot admit a later detached ticket ahead of them,
              // and transfer single ownership so post-release cleanup never mutates a newer retry.
              if fTicket.DetachedInterval then
              begin
                fEvent.RequeueDetachedTicketLocked(fTicket.SettleSeq, 0);
                fDetachedRequeued := True;
              end;
              if lChain <> nil then
                lCur := lChain.AsObject
              else
                lCur := nil;
              while lCur <> nil do
              begin
                if lCur.fTicket.DetachedInterval then
                begin
                  fEvent.RequeueDetachedTicketLocked(lCur.fTicket.SettleSeq, 0);
                  lCur.fDetachedRequeued := True;
                end;
                if lCur.fNextDrain <> nil then
                  lCur := lCur.fNextDrain.AsObject
                else
                  lCur := nil;
              end;
            end;
            fEvent.fSerializedHead := nil;
            fEvent.fHeadInlineBatchId := 0;
            TInterlocked.Exchange(fEvent.fRunning, 0);
          end;
        end;
        fHoldsSlot := False;
      finally
        fEvent.fLock.Release;
      end;
    end else if fTicket.DetachedInterval then
    begin
      fEvent.fLock.Acquire;
      try
        fEvent.RemoveActiveDetachedLocked(Self);
      finally
        fEvent.fLock.Release;
      end;
    end;

    try
      // Finalize clears lPreviousProc before _Release so FPC cannot double-release,
      // and captures any throwing callback destructor until settlement and successor
      // handoff complete.
      Finalize(lPreviousProc);
    except
      lReleaseError.Capture;
    end;
    try
      Finalize(lReplacementProc);
    except
      lReleaseError.Capture;
    end;
    {$IFDEF MAXCRON_TESTS}
    if (aTo = TCronExecutionState.cesRolledBack) and fTicket.DetachedInterval and
      Assigned(gMaxCronAdmissionHook) then
      gMaxCronAdmissionHook(fEventRef, cCronAfterSlotReleaseForTests);
    {$ENDIF}
    // On Delphi Linux64 a raise inside a nested finally can skip the outer
    // finally in the same frame. Keep the handoff in a separate routine.
    try
      SettleAndDispatchFollowers(aTo, lChain, lSuccessor);
    except
      lReleaseError.Capture;
    end;
    lReleaseError.RaiseIfAny;
  finally
    if fLive then
    begin
      fLive := False;
      fEvent.ReleaseLive;
    end;
  end;
end;

// Move the queue's owning interface reference to exactly one caller. The out
// parameter releases any previous value before it receives the transferred pin.
procedure TakeQueuedExecution(var aQueued: ICronExecution; out aTaken: ICronExecution);
begin
  Pointer(aTaken) := TInterlocked.Exchange(Pointer(aQueued), nil);
end;

procedure TCronExecution.PublishQueued;
var
  lQueued, lRevoked: ICronExecution;
begin
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronAdmissionHook) then
    gMaxCronAdmissionHook(fEventRef, cCronBeforePublishForTests);
  {$ENDIF}
  lQueued := Self;
  try
    TThread.ForceQueue(nil,
      procedure
      var
        lExecution: ICronExecution;
      begin
        TakeQueuedExecution(lQueued, lExecution);
        if lExecution <> nil then
          lExecution.AsObject.RunQueued;
      end);
  except
    // The RTL can retain the closure without publishing it. Revoke its pin
    // only if rollback wins the same state transition that RunQueued claims.
    if TryMove(TCronExecutionState.cesQueued, TCronExecutionState.cesRolledBack) then
    begin
      TakeQueuedExecution(lQueued, lRevoked);
      ApplyTerminal(TCronExecutionState.cesQueued, TCronExecutionState.cesRolledBack);
    end;
    raise;
  end;
end;

procedure TCronExecution.StartSuccessor;
var
  lState: TCronExecutionState;
begin
  if fLive then
    lState := TCronExecutionState.cesLaunching
  else
    lState := TCronExecutionState.cesQueued;
  if not TryMove(TCronExecutionState.cesPending, lState) then
    raise EInvalidOp.Create('Cron successor was not pending');
  try
    if lState = TCronExecutionState.cesLaunching then
    begin
      {$IFDEF MAXCRON_TESTS}
      if Assigned(gMaxCronBeforeDispatchHook) then
        gMaxCronBeforeDispatchHook(fInvokeMode);
      {$ENDIF}
      Launch;
    end else begin
      PublishQueued;
    end;
  except
    TryFinish(lState, TCronExecutionState.cesRolledBack);
    raise;
  end;
end;

procedure TCronExecution.RunWorker;
begin
  {$IFDEF MAXCRON_TESTS}
  if Assigned(gMaxCronAdmissionHook) then gMaxCronAdmissionHook(fEventRef, cCronWorkerClaimForTests);
  {$ENDIF}
  if not TryMove(TCronExecutionState.cesLaunching, TCronExecutionState.cesClaimed) then
  begin
    {$IFDEF MAXCRON_TESTS}
    TInterlocked.Increment(gMaxCronExecutionCountsForTests.LostClaims);
    {$ENDIF}
    Exit;
  end;
  try
    fEvent.ExecuteOnce(Self);
  finally
    if fSharedState <> nil then
      fSharedState.FlushPendingFree;
  end;
end;

procedure TCronExecution.RunQueued;
var
  lOwnerPointer: Pointer;
begin
  if TInterlocked.CompareExchange(fState, 0, 0) <> Ord(TCronExecutionState.cesQueued) then
    Exit;
  {$IFDEF MAXCRON_TESTS}
  try
    if Assigned(gMaxCronBeforeQueuedAcquireHook) then
      gMaxCronBeforeQueuedAcquireHook(fEventRef);
  except
    TryFinish(TCronExecutionState.cesQueued, TCronExecutionState.cesDiscarded);
    Exit;
  end;
  {$ENDIF}
  if fEvent.TryAcquireLive(lOwnerPointer) <> TCronAdmission.cadAdmitted then
  begin
    TryFinish(TCronExecutionState.cesQueued, TCronExecutionState.cesDiscarded);
    Exit;
  end;

  // ForceQueue can publish before WakeMainThread raises. A lost claim must
  // release its provisional pin without touching the publisher's holdings.
  if not TryMove(TCronExecutionState.cesQueued, TCronExecutionState.cesClaimed) then
  begin
    fEvent.ReleaseLive;
    Exit;
  end;
  fOwnerPointer := lOwnerPointer;
  fLive := True;
  try
    {$IFDEF MAXCRON_TESTS}
    if fFromHandoff and Assigned(gMaxCronBeforeDispatchHook) then
    begin
      try
        gMaxCronBeforeDispatchHook(fInvokeMode);
      except
        Finish(TCronExecutionState.cesClaimed, TCronExecutionState.cesRolledBack);
        raise;
      end;
    end;
    {$ENDIF}
    fEvent.ExecuteOnce(Self);
  finally
    if fSharedState <> nil then
      fSharedState.FlushPendingFree;
  end;
end;

{$IFDEF FPC}
constructor TCronDedicatedDispatchThread.Create(const aExecution: ICronExecution);
begin
  // Take ownership only after the RTL has allocated the suspended thread.
  inherited Create(True);
  fExecution := aExecution;
end;

procedure TCronDedicatedDispatchThread.Execute;
begin
  fExecution.AsObject.RunWorker;
end;
{$ENDIF}

procedure TCronExecution.Launch;
var
  lSelf: ICronExecution;
  lThread: TThread;
  lKeepAliveEntry: IAsyncKeepAliveEntry;
  lAsync: IInterface;
begin
  lSelf := Self;
  case fInvokeMode of
    TmaxCronInvokeMode.imThread:
      begin
        if (fSharedState <> nil) and fSharedState.ShouldUsePooledThreadDispatch then
        begin
          TTask.Run(
            procedure
            begin
              lSelf.AsObject.RunWorker;
            end
            {$IFDEF MAXCRON_TESTS}
            {$IFNDEF FPC}
            , GetMaxCronThreadDispatchPoolForTests
            {$ENDIF}
            {$ENDIF}
            );
        end else begin
          {$IFDEF FPC}
          lThread := TCronDedicatedDispatchThread.Create(lSelf);
          {$ELSE}
          lThread := TThread.CreateAnonymousThread(
            procedure
            begin
              lSelf.AsObject.RunWorker;
            end);
          {$ENDIF}
          lThread.FreeOnTerminate := True;
          lThread.Start;
        end;
      end;
    TmaxCronInvokeMode.imTTask:
      TTask.Run(
        procedure
        begin
          lSelf.AsObject.RunWorker;
        end);
    TmaxCronInvokeMode.imMaxAsync:
      begin
        if (fSharedState <> nil) and fSharedState.IsAlive then
        begin
          lKeepAliveEntry := TAsyncKeepAliveEntry.Create(fSharedState);
          fSharedState.KeepAsyncAlive(lKeepAliveEntry);
          try
            lAsync := CallSimpleAsync(
              procedure
              begin
                try
                  lSelf.AsObject.RunWorker;
                finally
                  lKeepAliveEntry.MarkDone;
                end;
              end,
              '');
          except
            on E: Exception do
              lKeepAliveEntry.MarkDone;
          end;
          if lAsync <> nil then
          begin
            lKeepAliveEntry.AttachAsync(lAsync);
            Exit;
          end;
          lKeepAliveEntry.MarkDone;
        end;
        {$IFDEF MAXCRON_TESTS}
        if Assigned(gMaxCronBeforeDispatchHook) then
          gMaxCronBeforeDispatchHook(TmaxCronInvokeMode.imTTask);
        {$ENDIF}
        TTask.Run(
          procedure
          begin
            lSelf.AsObject.RunWorker;
          end);
      end;
  end;
end;

procedure TmaxCronEvent.ExecuteOnce(const aExecution: TCronExecution);
var
  lKeep: ICronExecution;
  lRetryMaxAttempts: Integer;
  lCommitGeneration: UInt64;
  lRetryInitialDelayMs, lMaxDelayMs: Cardinal;
  lBackoffMultiplier: Double;
  lDeadLetterEvent: TmaxCronDeadLetterEvent;
  lDeadLetterProc: TmaxCronDeadLetterProc;
  lRunning, lSuppressed, lShared, lRecharged, lTargetStarted: Boolean;
  lRun: TMaxCronRunInfo;
  lPreviousCron: Pointer;
  {$IFDEF MAXCRON_TESTS}
  lOccurrenceValid: Boolean;
  lOccurrenceUtcUs, lOccurrenceMonoUs: Int64;
  {$ENDIF}

  procedure RecordTargetStartLocked;
  {$IFDEF MAXCRON_TESTS}
  var
    lOccurrence: TCronSettleEntry;
  {$ENDIF}
  begin
    Inc(fNumOfExecutions);
    if aExecution.fTicket.ManualSeq <> 0 then
      fManualReserved.Remove(aExecution.fTicket.ManualSeq)
    else if (aExecution.fTicket.SettleSeq >= fSettleHeadSeq) and
      (aExecution.fTicket.SettleSeq < fSettleNextSeq) then
    begin
      MarkExecutionStartedLocked(aExecution.fTicket.SettleSeq);
      {$IFDEF MAXCRON_TESTS}
      lOccurrence := fSettleEntries[Integer(aExecution.fTicket.SettleSeq - fSettleHeadSeq)];
      lOccurrenceValid := True;
      lOccurrenceUtcUs := lOccurrence.DueUtcUs;
      lOccurrenceMonoUs := lOccurrence.MonoDueUs;
      {$ENDIF}
    end;
    ResumeCapacityWakeLocked;
  end;

  function CommitLocalStart: Boolean;
  var
    lLimit: LongWord;
    lNeedsCharge, lRecheckCron: Boolean;
    lIntervalBaseOk, lIntervalNeedZone, lHasIntervalZone, lIntervalZoneEligible, lIntervalEligible: Boolean;
    lNeedIntervalZone: Boolean;
    lCheckValidFrom, lCheckValidTo, lSnapValidFrom, lSnapValidTo: TDateTime;
    lCheckIntervalMs, lSnapIntervalMs: Cardinal;
    lCheckAnchorMs, lCheckSlotMs, lSnapAnchorMs, lSnapSlotMs, lCurHostZoneRev, lSnapHostZoneRev: Int64;
    lZone: ICronZoneRules;
    lIntervalWindow: TCronIntervalWindow;
    lCronElig: TCronStagedTicketEligibility;
    lError: TCronCleanupError;
  begin
    lCronElig := Default(TCronStagedTicketEligibility);
    lHasIntervalZone := False;
    lIntervalZoneEligible := False;
    lIntervalEligible := True;
    lSnapValidFrom := 0;
    lSnapValidTo := 0;
    lSnapIntervalMs := 0;
    lSnapAnchorMs := 0;
    lSnapSlotMs := 0;
    lSnapHostZoneRev := 0;
    fLock.Acquire;
    try
      repeat
        lRecheckCron := CronTicketNeedsEligibilityCheckLocked(aExecution.fTicket);
        if lRecheckCron and not StageCronTicketEligibleLocked(aExecution.fTicket, lCronElig) then
          Continue;
        lNeedIntervalZone := False;
        if (aExecution.fTicket.RunGeneration <> 0) and not aExecution.fTicket.DetachedInterval then
        begin
          lIntervalBaseOk := IntervalTicketBaseEligibleLocked(aExecution.fTicket.SettleSeq, lIntervalNeedZone,
            lCheckValidFrom, lCheckValidTo, lCheckIntervalMs, lCheckAnchorMs, lCheckSlotMs);
          if not lIntervalBaseOk then
            lIntervalEligible := False
          else if not lIntervalNeedZone then
            lIntervalEligible := True
          else begin
            if fSharedState <> nil then
              lCurHostZoneRev := fSharedState.GetCronHostZoneRevision
            else
              lCurHostZoneRev := 0;
            if not lHasIntervalZone or (lCheckValidFrom <> lSnapValidFrom) or
              (lCheckValidTo <> lSnapValidTo) or (lCheckIntervalMs <> lSnapIntervalMs) or
              (lCheckAnchorMs <> lSnapAnchorMs) or (lCheckSlotMs <> lSnapSlotMs) or
              (lCurHostZoneRev <> lSnapHostZoneRev) then
            begin
              lSnapValidFrom := lCheckValidFrom;
              lSnapValidTo := lCheckValidTo;
              lSnapIntervalMs := lCheckIntervalMs;
              lSnapAnchorMs := lCheckAnchorMs;
              lSnapSlotMs := lCheckSlotMs;
              lSnapHostZoneRev := lCurHostZoneRev;
              lNeedIntervalZone := True;
            end else
              lIntervalEligible := lIntervalZoneEligible;
          end;
        end;
        if not lNeedIntervalZone then Break;
        lZone := nil;
        lIntervalWindow := Default(TCronIntervalWindow);
        lError := Default(TCronCleanupError);
        fLock.Release;
        try
          try
            lZone := CronSystemZoneRules;
            lIntervalWindow := CronIntervalWindow(lZone, lSnapValidFrom, lSnapValidTo);
            lIntervalZoneEligible := CronIntervalSlotEligible(
              lIntervalWindow, lSnapAnchorMs, lSnapSlotMs, lSnapIntervalMs);
          except
            lError.Capture;
          end;
          try
            Finalize(lIntervalWindow.Zone);
          except
            lError.Capture;
          end;
          try
            Finalize(lZone);
          except
            lError.Capture;
          end;
        finally
          fLock.Acquire;
        end;
        lError.RaiseIfAny;
        lHasIntervalZone := True;
      until False;
      // Admission and permit acquisition can both precede a schedule edit.
      if aExecution.fTicket.DetachedInterval and
        not DetachedTicketEligibleLocked(aExecution.fTicket.SettleSeq) then
      begin
        RevokeTicketLocked(aExecution.fTicket.SettleSeq, True);
        DrainSettledPrefixLocked;
        Exit(False);
      end;
      if (aExecution.fTicket.RunGeneration <> 0) and not lIntervalEligible then
      begin
        RevokeTicketLocked(aExecution.fTicket.SettleSeq, True);
        DrainSettledPrefixLocked;
        Exit(False);
      end;
      if aExecution.fTicket.Recovery and not RecoveryTicketCurrentLocked(aExecution.fTicket) then Exit(False);
      if lRecheckCron and not lCronElig.Eligible then
      begin
        RevokeTicketLocked(aExecution.fTicket.SettleSeq, True);
        DrainSettledPrefixLocked;
        Exit(False);
      end;

      lShared := (fScope = esShared) and (aExecution.fTicket.Kind = TmaxCronRunKind.rkScheduled) and
        not aExecution.fTicket.DetachedInterval;
      if lShared and fPaused then Exit(False);
      lNeedsCharge := not aExecution.fTicket.Recovery and
        (aExecution.fTicket.ExecutionGeneration <> fExecutionGeneration);
      if lNeedsCharge then
      begin
        lLimit := GetExecutionLimitLocked;
        if (lLimit <> 0) and (fNumOfDue >= lLimit) then Exit(False);
      end;

      // A shared start keeps its local charge while the coordinator runs.
      // Scope changes and count resets after this point cannot revoke the start.
      aExecution.EnterRunning(not lShared);
      aExecution.fStarted := True;
      lRunning := True;
      lCommitGeneration := fExecutionGeneration;
      if lNeedsCharge then Inc(fNumOfDue);
      lRecharged := lNeedsCharge;
      if not lShared then RecordTargetStartLocked;
      lRetryMaxAttempts := fRetryMaxAttempts;
      lRetryInitialDelayMs := fRetryInitialDelayMs;
      lMaxDelayMs := fRetryMaxDelayMs;
      lBackoffMultiplier := fRetryBackoffMultiplier;
      lDeadLetterEvent := FOnDeadLetterEvent;
      lDeadLetterProc := FOnDeadLetterProc;
      Result := True;
    finally
      fLock.Release;
    end;
  end;

  function RecordCompletion(const aClaim: ICronRunClaim): Boolean;
  begin
    try
      if aClaim <> nil then aClaim.Complete;
      Result := True;
    except
      on E: Exception do
      begin
        ReportCoordination(cfCompletionNotRecorded, lRun.ScheduledUtcUs,
          E.ClassName + ': ' + CronExceptionText(E));
        Result := False;
      end;
    end;
  end;

  procedure InvokeAttempts(out aSucceeded: Boolean; out aErrorText: string);
  var
    lAttemptIndex: Integer;
    lCurrentDelayMs, lNextDelayMs: Cardinal;
  begin
    aSucceeded := False;
    aErrorText := '';
    lCurrentDelayMs := lRetryInitialDelayMs;
    if (lMaxDelayMs > 0) and (lCurrentDelayMs > lMaxDelayMs) then
      lCurrentDelayMs := lMaxDelayMs;
    for lAttemptIndex := 0 to lRetryMaxAttempts do
    begin
      lRun.Attempt := lAttemptIndex + 1;
      try
        if Assigned(aExecution.fOnEvent) then aExecution.fOnEvent(Self);
        if Assigned(aExecution.fOnProc) then aExecution.fOnProc(Self);
        aSucceeded := True;
        Exit;
      except
        on E: Exception do
        begin
          aErrorText := E.ClassName + ': ' + CronExceptionText(E);
          if lAttemptIndex >= lRetryMaxAttempts then Exit;

          if lCurrentDelayMs > 0 then
          begin
            {$IFDEF MAXCRON_TESTS}
            if Assigned(gMaxCronRetrySleepHook) then
              gMaxCronRetrySleepHook(lCurrentDelayMs)
            else
            {$ENDIF}
              TThread.Sleep(lCurrentDelayMs);
          end;

          if lBackoffMultiplier > 1.0 then
            lNextDelayMs := Round(lCurrentDelayMs * lBackoffMultiplier)
          else
            lNextDelayMs := lCurrentDelayMs;
          if lNextDelayMs < lCurrentDelayMs then lNextDelayMs := High(Cardinal);
          if (lMaxDelayMs > 0) and (lNextDelayMs > lMaxDelayMs) then
            lNextDelayMs := lMaxDelayMs;
          lCurrentDelayMs := lNextDelayMs;
        end;
      end;
    end;
  end;

  procedure InvokeAndComplete(const aClaim: ICronRunClaim; out aRecorded, aSucceeded: Boolean;
    out aErrorText: string);
  begin
    try
      InvokeAttempts(aSucceeded, aErrorText);
    finally
      if lShared then
        aRecorded := RecordCompletion(aClaim)
      else
        aExecution.LeaveCallback;
    end;
  end;

  function RunOne(const aClaim: ICronRunClaim): Boolean;
  var
    lPreviousRun: Pointer;
    lSucceeded: Boolean;
    lErrorText: string;
    {$IFDEF MAXCRON_TESTS}
    lPreviousOccurrenceValid: Boolean;
    lPreviousOccurrenceUtcUs, lPreviousOccurrenceMonoUs: Int64;
    {$ENDIF}
  begin
    {$IFDEF MAXCRON_TESTS}
    lPreviousOccurrenceValid := gMaxCronOccurrenceValid;
    lPreviousOccurrenceUtcUs := gMaxCronOccurrenceUtcUs;
    lPreviousOccurrenceMonoUs := gMaxCronOccurrenceMonoUs;
    gMaxCronOccurrenceValid := lOccurrenceValid;
    gMaxCronOccurrenceUtcUs := lOccurrenceUtcUs;
    gMaxCronOccurrenceMonoUs := lOccurrenceMonoUs;
    {$ENDIF}
    lRun.Attempt := 0;
    lPreviousRun := gMaxCronCurrentRun;
    gMaxCronCurrentRun := @lRun;
    try
      Result := True;
      InvokeAndComplete(aClaim, Result, lSucceeded, lErrorText);
      if (not lSucceeded) and (lRun.Attempt > 0) then
      begin
        try
          if Assigned(lDeadLetterEvent) then lDeadLetterEvent(Self, lErrorText, lRun.Attempt);
          if Assigned(lDeadLetterProc) then lDeadLetterProc(Self, lErrorText, lRun.Attempt);
        except
          // A dead-letter hook failure must not stop the scheduler.
        end;
      end;
    finally
      gMaxCronCurrentRun := lPreviousRun;
      {$IFDEF MAXCRON_TESTS}
      gMaxCronOccurrenceValid := lPreviousOccurrenceValid;
      gMaxCronOccurrenceUtcUs := lPreviousOccurrenceUtcUs;
      gMaxCronOccurrenceMonoUs := lPreviousOccurrenceMonoUs;
      {$ENDIF}
    end;
  end;

  procedure RunShared;
  var
    lCoordinator: IMaxCronRunCoordinator;
    lClaim: ICronRunClaim;
    lTargetUs, lLastUs, lCoordinatorGeneration: Int64;
    lGate: ICronRecoveryGate;
    lRecorded: Boolean;
  begin
    if fSharedState <> nil then lCoordinator := fSharedState.GetRunCoordination(lCoordinatorGeneration)
    else lCoordinatorGeneration := -1;
    lGate := TCronRecoveryGate.Create(Self, aExecution.fTicket, lCoordinatorGeneration);
    lTargetUs := lRun.ScheduledUtcUs;
    lLastUs := 0;
    repeat
      if CronTryClaimRun(lCoordinator, FName, lTargetUs, cpRerun, ReportCoordination, lGate, lClaim) <>
        TCronRunClaimOutcome.Run then Exit;
      if lClaim.ScheduledUtcUs <= lLastUs then Exit;
      lLastUs := lClaim.ScheduledUtcUs;
      aExecution.fProvisionalRateWindow := 0;
      if (lTargetUs <> 0) and (lLastUs = lTargetUs) then
      begin
        lTargetStarted := True;
        fLock.Acquire;
        try
          // Run/restore can replace the counts after the local commit.
          if fExecutionGeneration = lCommitGeneration then RecordTargetStartLocked;
        finally
          fLock.Release;
        end;
      end;
      lRun.ScheduledUtcUs := lLastUs;
      lRun.ScheduledUtc := CronInstantUsToDateTime(lLastUs);
      lRecorded := RunOne(lClaim);
      lClaim := nil;
      if not lRecorded or (lLastUs >= lTargetUs) then Exit;
      // The next occurrence needs its own rate charge and concurrency slot.
      // Keep the execution live while relinquishing this occurrence's permit.
      aExecution.ReleaseOccurrencePermit;
      if not aExecution.AcquireOccurrencePermit then Exit;
    until False;
  end;

  procedure RunRecovery;
  var
    lCoordinator: IMaxCronRunCoordinator;
    lCoordinatorGeneration: Int64;
    lGate: ICronRecoveryGate;
    lClaim: ICronRunClaim;
  begin
    lCoordinator := fSharedState.GetRunCoordination(lCoordinatorGeneration);
    if (lCoordinator = nil) or
      (lCoordinatorGeneration <> aExecution.fTicket.RecoveryCoordinatorGeneration) then Exit;
    lGate := TCronRecoveryGate.Create(Self, aExecution.fTicket, lCoordinatorGeneration);
    if CronTryClaimRun(lCoordinator, FName, 0, cpRerun, ReportCoordination, lGate, lClaim) <>
      TCronRunClaimOutcome.Run then Exit;
    aExecution.fProvisionalRateWindow := 0;
    RunOne(lClaim);
  end;

  procedure SettleExecution;
  begin
    if lRunning then
    begin
      if lShared and lRecharged and not lTargetStarted then
      begin
        // A post-reset charge has no ledger row to revoke. Normal reservations
        // are refunded by SettleTicket when the declined occurrence settles.
        fLock.Acquire;
        try
          if fExecutionGeneration = lCommitGeneration then
          begin
            Dec(fNumOfDue);
            ResumeCapacityWakeLocked;
          end;
        finally
          fLock.Release;
        end;
      end;
      lKeep.AsObject.Finish(TCronExecutionState.cesRunning, TCronExecutionState.cesCompleted);
    end else if lSuppressed then
      // Settle deliberate suppression and allow the next serial follower to check.
      lKeep.AsObject.Finish(TCronExecutionState.cesClaimed, TCronExecutionState.cesCompleted)
    else
      lKeep.AsObject.Finish(TCronExecutionState.cesClaimed, TCronExecutionState.cesDiscarded);
  end;

  procedure FinishExecution;
  begin
    try
      SettleExecution;
    finally
      lKeep := nil;
    end;
  end;

begin
  lKeep := aExecution;
  lRunning := False;
  lSuppressed := False;
  lShared := False;
  lRecharged := False;
  lTargetStarted := False;
  try
    {$IFDEF MAXCRON_TESTS}
    lOccurrenceValid := False;
    lOccurrenceUtcUs := 0;
    lOccurrenceMonoUs := Low(Int64);
    {$ENDIF}
    if not aExecution.AcquireOccurrencePermit then Exit;

    lRun.Event := aExecution.fEventRef;
    lRun.ScheduledUtcUs := aExecution.fTicket.ScheduledUtcUs;
    lRun.ScheduledUtc := CronInstantUsToDateTime(lRun.ScheduledUtcUs);
    lRun.Kind := aExecution.fTicket.Kind;
    if not CommitLocalStart then
    begin
      lSuppressed := True;
      Exit;
    end;

    lPreviousCron := gMaxCronExecutingCron;
    gMaxCronExecutingCron := aExecution.fOwnerPointer;
    try
      if aExecution.fTicket.Recovery then RunRecovery
      else if lShared then RunShared
      else RunOne(nil);
    finally
      gMaxCronExecutingCron := lPreviousCron;
    end;
  finally
    FinishExecution;
  end;
end;

procedure TmaxCronEvent.checkTimer(const aNowUs: TCronInstantUs; const aHostZone: ICronZoneRules;
  const aExpectedHostZoneRev: Int64; var aDispatchError: TObject);
var
  lOnEvent: TmaxCronNotifyEvent;
  lOnProc: TmaxCronNotifyProc;
  lInvokeMode: TmaxCronInvokeMode;
  lOverlap: TmaxCronOverlapMode;
  lMisfire, lSnapMisfire: TmaxCronMisfirePolicy;
  lHasCallbacks, lNeedRefresh, lHasContinuation, lSelectOk, lShouldExit, lHasMisfire, lDispatched: Boolean;
  lAdmission: TCronAdmission;
  lCatchUpLimit: Cardinal;
  lCatchUpCount: Cardinal;
  lAllowDisabledDispatch: Boolean;
  lNowBaseUtcMs, lSearchBaseUtcMs, lConvertUtcMs: Int64;
  lDueUs: TCronInstantUs;
  lTicket: TCronDispatchTicket;
  lThroughUs: Int64;
  lCronStaged: TCronStagedCronSearch;
  lOverrides: TCronSearchOverrides;
  lDeferredZones: TCronDeferredZones;
begin
  lNowBaseUtcMs := CronInstantFloorSecond(aNowUs) * cCronMsPerSecond;
  lOverrides := Default(TCronSearchOverrides);
  lOverrides.HostZone := aHostZone;
  lDeferredZones := Default(TCronDeferredZones);

  fLock.Acquire;
  try
    if (aExpectedHostZoneRev <> 0) and (fSharedState <> nil) and
      (fSharedState.GetCronHostZoneRevision <> aExpectedHostZoneRev) then
      Exit;
    if (fScheduleKind <> TCronScheduleKind.Cron) or not HasCronScheduleWorkLocked or fPaused then Exit;
    lNeedRefresh := IsDueHostZoneStaleLocked(aHostZone);
  finally
    fLock.Release;
  end;
  if lNeedRefresh then
    RefreshHostZone(aHostZone, aExpectedHostZoneRev);

  if ResolvePendingCronContinuation(aNowUs, lNowBaseUtcMs, aHostZone, aExpectedHostZoneRev) then Exit;

  fLock.Acquire;
  try
    if (aExpectedHostZoneRev <> 0) and (fSharedState <> nil) and
      (fSharedState.GetCronHostZoneRevision <> aExpectedHostZoneRev) then
      Exit;
    if (fScheduleKind <> TCronScheduleKind.Cron) or not HasCronScheduleWorkLocked or fPaused then Exit;
    if fContinuationKind <> TCronContinuationKind.cckNone then Exit;
    if fNextDueUtcMs = Low(Int64) then Exit;

    lDueUs := fNextDueUtcMs * cCronUsPerMs;
    if aNowUs < lDueUs then Exit;

    if not CronHasExecutionCapacityLocked(@lDeferredZones) then Exit;
  finally
    fLock.Release;
    lDeferredZones.ReleaseAll;
  end;

  lCatchUpCount := 0;
  while True do
  begin
    lOnEvent := nil;
    lOnProc := nil;
    lInvokeMode := TmaxCronInvokeMode.imMainThread;
    lOverlap := TmaxCronOverlapMode.omAllowOverlap;
    lHasCallbacks := False;
    lHasMisfire := False;
    lSnapMisfire := mpDefault;
    lMisfire := mpCatchUpAll;
    lCatchUpLimit := 0;
    lCronStaged := Default(TCronStagedCronSearch);
    lDeferredZones := Default(TCronDeferredZones);
    lHasContinuation := False;
    lShouldExit := False;
    lSelectOk := False;
    lAllowDisabledDispatch := False;
    lTicket := Default(TCronDispatchTicket);
    lDispatched := False;
    try
      fLock.Acquire;
      try
        repeat
          if (aExpectedHostZoneRev <> 0) and (fSharedState <> nil) and
            (fSharedState.GetCronHostZoneRevision <> aExpectedHostZoneRev) then
          begin
            lShouldExit := True;
            Break;
          end;
          if (fScheduleKind <> TCronScheduleKind.Cron) or not HasCronScheduleWorkLocked or
            fPaused or (fCronSelectedSeq <> 0) then
          begin
            lShouldExit := True;
            Break;
          end;
          if fContinuationKind <> TCronContinuationKind.cckNone then
          begin
            lHasContinuation := True;
            Break;
          end;
          if fNextDueUtcMs = Low(Int64) then
          begin
            lShouldExit := True;
            Break;
          end;

          lDueUs := fNextDueUtcMs * cCronUsPerMs;
          if aNowUs < lDueUs then
          begin
            lShouldExit := True;
            Break;
          end;

          if not CronHasExecutionCapacityLocked(@lDeferredZones) then
          begin
            lShouldExit := True;
            Break;
          end;

          if not lHasMisfire or (fMisfirePolicy <> lSnapMisfire) then
          begin
            lSnapMisfire := fMisfirePolicy;
            fLock.Release;
            try
              lMisfire := lSnapMisfire;
              ResolveScheduleMisfire(TCronScheduleKind.Cron, lMisfire, lCatchUpLimit);
            finally
              fLock.Acquire;
            end;
            lHasMisfire := True;
            Continue;
          end;

          lSelectOk := SelectCronPassDue(lDueUs, aNowUs, lMisfire, lSearchBaseUtcMs);
          if lSelectOk then
            lConvertUtcMs := fNextDueUtcMs
          else
            lConvertUtcMs := Low(Int64);
          if not StageCronSearchLocked(lSearchBaseUtcMs, Low(Int64), fContinuationKind,
            False, lCronStaged, lOverrides, nil, lConvertUtcMs) then Continue;
          Break;
        until False;

        if not lShouldExit and not lHasContinuation then
        begin
          if not lSelectOk then
          begin
            fLastDueUtcMs := fNextDueUtcMs;
            MarkSettledThroughLocked(lNowBaseUtcMs * cCronUsPerMs);
            ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
            ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False, @lDeferredZones);
            lShouldExit := True;
          end else begin
            // Capture callbacks and dispatch settings on commit while lOnProc is nil
            // so no user closure is released under fLock and concurrent edits are respected.
            lOnEvent := FOnScheduleEvent;
            lOnProc := FOnScheduleProc;
            lInvokeMode := fInvokeMode;
            lOverlap := fOverlapMode;
            lHasCallbacks := Assigned(lOnEvent) or Assigned(lOnProc);
            fLastExecutionTime := lCronStaged.Outcome.ConvertedLocalTime;
            fLastDueUtcMs := fNextDueUtcMs;
            ApplyCronSearchOutcomeLocked(lCronStaged.Outcome, lDeferredZones);
            ApplyCronSearchResultLocked(lCronStaged.Outcome.FindResult, False, @lDeferredZones);
            lAllowDisabledDispatch := lCronStaged.Outcome.FindResult = fnsNotFound;
            lThroughUs := lDueUs;
            if lMisfire <> mpCatchUpAll then lThroughUs := lNowBaseUtcMs * cCronUsPerMs;
            lTicket := Default(TCronDispatchTicket);
            lTicket.ScheduledUtcUs := lDueUs;
            lTicket.PauseGeneration := fPauseGeneration;
            lTicket.CronEligibilityRevision := fCronEligibilityRevision;
            if lHasCallbacks then
            begin
              lTicket.SettleSeq := OpenSettleTicketLocked(lThroughUs, False, Low(Int64), lDueUs);
              fCronSelectedSeq := lTicket.SettleSeq;
            end else
              MarkSettledThroughLocked(lThroughUs);
          end;
        end;
      finally
        fLock.Release;
      end;
      // Release displaced zone references outside the inner finally so a throwing _Release
      // unwinds through the outer ticket/fCronSelectedSeq cleanup guard on all compilers.
      lDeferredZones.ReleaseAll;
      Finalize(lCronStaged.Outcome.EventZone);
      Finalize(lCronStaged.Outcome.DueHostZone);

      if lHasContinuation then
      begin
        ResolvePendingCronContinuation(aNowUs, lNowBaseUtcMs, aHostZone, aExpectedHostZoneRev);
        Exit;
      end;
      if lShouldExit then Exit;

      if not lHasCallbacks then
        Exit;

      if lInvokeMode = TmaxCronInvokeMode.imDefault then
      begin
        if (fSharedState = nil) or (not fSharedState.TryGetDefaultInvokeMode(lInvokeMode)) then
          lInvokeMode := TmaxCronInvokeMode.imMainThread;
      end;

      if lAllowDisabledDispatch then
        TInterlocked.Exchange(fAllowDisabledDispatch, 1);
      try
        try
          lDispatched := True;
          lAdmission := DispatchScheduledCallbacks(lInvokeMode, lOnEvent, lOnProc, lOverlap, lTicket);
        except
          // Report the first start failure after the remaining jobs have been
          // dispatched and their schedules restored. Leave this job's catch-up
          // loop at the failed occurrence, as on an exceptional tick.
          if aDispatchError = nil then
            aDispatchError := TObject(AcquireExceptionObject);
          Exit;
        end;
        case lAdmission of
          TCronAdmission.cadNotAdmitted: FinishDispatch(lTicket, False);
          TCronAdmission.cadClosed: FinishDispatch(lTicket, True);
        end;
      finally
        if lAllowDisabledDispatch then
          TInterlocked.Exchange(fAllowDisabledDispatch, 0);
      end;
    finally
      if lTicket.SettleSeq <> 0 then
      begin
        if not lDispatched then
          FinishDispatch(lTicket, False);
        fLock.Acquire;
        try
          if fCronSelectedSeq = lTicket.SettleSeq then fCronSelectedSeq := 0;
        finally
          fLock.Release;
        end;
      end;
      lDeferredZones.ReleaseAll;
      Finalize(lCronStaged.Outcome.EventZone);
      Finalize(lCronStaged.Outcome.DueHostZone);
    end;

    Inc(lCatchUpCount);
    if lMisfire <> TmaxCronMisfirePolicy.mpCatchUpAll then
      Exit;
    if lCatchUpCount >= lCatchUpLimit then
      Exit;
  end;
end;

end.
