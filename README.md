# maxCron

An in-process cron scheduler for Delphi 13 and Free Pascal. You register named
events with a cron expression or a fixed interval, and maxCron calls your
callback on time, on the main thread or a worker thread. It runs on Windows and
Linux; see [Platforms](#platforms) for the tested compilers and targets.

Homepage: https://maxlogic.eu/portfolio/maxcron-scheduler-for-delphi/

## Features

- Unix cron syntax, extended with optional year, seconds and execution-limit fields
- Monotonic interval events (`AddInterval`, `@every 100ms`)
- Multiple cron dialects (standard 5-field, maxCron 5-8 field, Quartz seconds-first)
- Quartz-style DOM/DOW modifiers and cron macros
- Per-event overlap, invoke, and misfire policies
- Optional coordination of shared cron jobs across processes on one host
- Execution limits and ValidFrom/ValidTo ranges
- Per-event time zones (LOCAL, UTC, fixed offsets, IANA names) with DST policies
- Business calendar controls (weekdays-only, holiday list, blackout windows)
- Deterministic hash/jitter syntax (`H`, `H/step`, `H(min-max)/step`)
- Schedule previews, previous-occurrence and range queries, and human-readable descriptions
- Comments and flexible whitespace support
- Pluggable schedule persistence + restore API (`ScheduleStore`, `SaveScheduleState`, `RestoreScheduleState`)
- Per-event retry/backoff controls with dead-letter hooks
- Scheduler-wide global concurrency and dispatch-rate caps
- Explicit graceful shutdown API with timeout policies (wait/cancel/force)
- Optional pooled `imThread` dispatch mode for burst-heavy workloads

## Installation

Clone with submodules, because the Delphi scheduler needs `lib/MaxLogicFoundation`:

```bash
git clone --recursive https://github.com/MaxLogic/maxCron.git
```

Add the repository folder to your project's unit search path, or add these units
to the project:

- `maxCron.pas`, `maxCron.Plan.pas`, `maxCron.Plan.Language.pas`,
  `maxCron.Holidays.pas`, `maxCron.Coordination.pas`
- `maxCron.Internal.DeadlineQueue.pas`, `maxCron.Internal.Platform.pas`,
  `maxCron.Internal.Text.pas`, `maxCron.Internal.TimeZone.pas`,
  `maxCron.Internal.TZif.pas`
- For file-based run coordination, also add `maxCron.Coordination.FileLock.pas`.
- For JSON schedule persistence, add `maxCron.Store.Json.pas`. FPC also needs the
  `fcl-json` package on the unit search path.

On Windows, the file coordinator publishes shared-job state by replacing the
state file after flushing a temporary file. If a reader has mapped an old
`.state.tmp` file and Windows refuses to truncate it, the coordinator removes
that temporary name and tries to create it again once. If Windows blocks the
removal, creation or replacement, the coordination error includes the operation,
path and OS error code. The last committed `.state` stays intact.

Keep `maxCron.inc` and `maxCron.Internal.TimeZoneNames.inc` beside them. For
Delphi, also add `lib/MaxLogicFoundation` to the search path. Free Pascal builds
use only the RTL; see [Free Pascal (FPC)](#free-pascal-fpc).

Your code needs only `uses maxCron`. Code that only parses plans or computes
occurrences can use `maxCron.Plan`, which depends only on the RTL.

## Quick start

A VCL form owns a scheduler and registers a few events:

```delphi
procedure TForm1.FormCreate(Sender: TObject);
var
  lEvent: IMaxCronEvent;
begin
  // create a new TmaxCron scheduler that will hold our events
  CronScheduler := TmaxCron.Create;

  // 5-field plans are minute/hour/day/month/day-of-week in the default cdMaxCron dialect.
  lEvent := CronScheduler.Add('Event1', '*/1 * * * *', OnScheduleEvent1).Run;
  lEvent := CronScheduler.Add('Event2', '*/5 * * * *', OnScheduleEvent2).Run;

  // we can also build the event in steps
  lEvent := CronScheduler.Add('EventWorker');
  lEvent.EventPlan := '0 9 * * 1-5'; // weekdays at 09:00
  lEvent.OnScheduleProc :=
    procedure(aEvent: IMaxCronEvent)
    begin
      OnScheduleTrigger(aEvent);
    end;
  lEvent.Run;

  // using the shorter overload with an anonymous method
  lEvent := CronScheduler.Add('Event4', '0 12 * * 1-5',
    procedure(aEvent: IMaxCronEvent)
    begin
      OnScheduleTrigger(aEvent);
    end).Run;
end;
```

Callbacks run on the main thread by default (`imMainThread`), which needs a
message pump. A console program or service has none, so select a worker-thread
invoke mode:

```delphi
program ConsoleCron;
{$APPTYPE CONSOLE}
uses
  System.SysUtils, maxCron;

var
  lCron: TmaxCron;
begin
  lCron := TmaxCron.Create(ctPortable);
  try
    lCron.DefaultInvokeMode := imThread;
    lCron.Add('nightly', '0 2 * * *',
      procedure(aEvent: IMaxCronEvent)
      begin
        Writeln(FormatDateTime('hh:nn:ss', Now), ' nightly job');
      end).Run;
    lCron.AddInterval('poll', 500,
      procedure(aEvent: IMaxCronEvent)
      begin
        Writeln(FormatDateTime('hh:nn:ss.zzz', Now), ' poll');
      end).Run;
    Readln;
    lCron.Shutdown(5000, spWait);
  finally
    lCron.Free;
  end;
end.
```

Important usage notes:

- `Add(...)` registers an event but does not start it. Call `Run` when the event is fully configured.
- In the default `cdMaxCron` dialect, 5 fields mean `Minute Hour DayOfMonth Month DayOfWeek`.
- If we want a seconds-first Quartz expression, set `Dialect := cdQuartzSecondsFirst` (or `DefaultDialect`) before assigning the plan.
- Callbacks off the main thread must not touch the UI directly.
- Free the scheduler from outside its own callbacks. The full rules are in the
  [usage contract](#usage-contract-required).

## Cron format

Traditional (inherited from Unix) cron format consists of five fields separated by white spaces:

```
<Minute> <Hour> <Day_of_the_Month> <Month_of_the_Year> <Day_of_the_Week>
```

The default `cdMaxCron` dialect accepts up to three more fields after these five:
a sixth `<Year>`, a seventh `<Seconds>` and an eighth `<ExecutionLimit>`:

```
<Minute> <Hour> <Day_of_the_Month> <Month_of_the_Year> <Day_of_the_Week> <Year> <Seconds> <ExecutionLimit>
```

Field ranges and defaults:

```
* * * * * * 0 0
| | | | | | | |
| | | | | | | +-- ExecutionLimit    (range 0-4294967295. Default 0 = unlimited)
| | | | | | +---- Seconds           (range 0 - 59. Default 0)
| | | | | +------ Year              (range: 1900-3000)
| | | | +-------- Day of the Week   (range: 0-7, 0/7 standing for Sunday; 1=Monday..6=Saturday)
| | | +---------- Month of the Year (range: 1-12)
| | +------------ Day of the Month  (range: 1-31)
| +-------------- Hour              (range: 0-23)
+---------------- Minute            (range: 0-59)
```

Any of these 8 fields may be an asterisk (*). This means the entire range of possible values (each minute, each hour, etc.).

### Cron dialects

maxCron parses three cron dialects. The default is `cdMaxCron`.

- `cdStandard` (5-field): `<Minute> <Hour> <DayOfMonth> <Month> <DayOfWeek>`
- `cdMaxCron` (5-8 field): `<Minute> <Hour> <DayOfMonth> <Month> <DayOfWeek> [Year] [Second] [ExecutionLimit]`
- `cdQuartzSecondsFirst` (6/7-field): `<Second> <Minute> <Hour> <DayOfMonth> <Month> <DayOfWeek> [Year]`

Important: Quartz-style expressions are **seconds-first**. If we use `?`, `W`, `LW`, `#`, or any 6/7-field seconds-first plan, set `Dialect := cdQuartzSecondsFirst`. Parsing those expressions in minute-first dialects (`cdStandard`/`cdMaxCron`) will shift fields and produce different results.
Quartz also uses **1-7** for Day-of-Week numbering (`1=Sun .. 7=Sat`). In `cdStandard`/`cdMaxCron` we use `0` or `7` for Sunday and `1..6` for Monday..Saturday.

DefaultDialect applies when we create new events; we can override per event:

```delphi
CronScheduler.DefaultDialect := cdStandard;
NewSchedule := CronScheduler.Add('QuartzStyle');
NewSchedule.Dialect := cdQuartzSecondsFirst;
NewSchedule.EventPlan := '0 15 10 ? * 2#3';
```

For `cdMaxCron`, prefer either:

- 5-field plans for minute-level schedules, or
- full 8-field plans when we want to be explicit about `Year`, `Second`, and `ExecutionLimit`.

That keeps examples readable and avoids confusing minute-first maxCron plans with Quartz seconds-first syntax.

Any field may contain a list of values separated by commas, (e.g. 1,3,7) or a range of values (two integers separated by a hyphen, e.g. 1-5).

After an asterisk (*) or a range of values, you can use character / to specify that values are repeated over and over with a certain interval between them. For example, you can write "0-23/2" in Hour field to specify that some action should be performed every two hours (it will have the same effect as "0,2,4,6,8,10,12,14,16,18,20,22"); value "*/4" in Minute field means that the action should be performed every 4 minutes, "1-30/3" means the same as "1,4,7,10,13,16,19,22,25,28".

In Month and Day of Week fields, you can use names of months or days of weeks abbreviated to first three letters ("Jan,Feb,...,Dec" or "Mon,Tue,...,Sun") instead of their numeric values.

Numbers use decimal digits only; leading zeros are allowed, while hex (`0x1F`,
`$1F`) and signs (`+5`) are rejected. A month or weekday name must be a whole
value or range endpoint, such as `JAN-MAR` or `MON#2`. Steps and the ordinal
after `#` must be numbers.

Wrapped ranges in seconds, minutes, hours and months continue through the field minimum.
Steps count continuously from the range start: `22-2` means hours 22,23,0,1,2;
`22-2/2` means 22,0,2; `22-2/3` means 22,1. Month names work too:
`NOV-FEB` means November through February; `NOV-FEB/2` means November and January.
Day-of-week wraps use the same continuous step rule, in every dialect:
`4-2/2` means Thursday, Saturday and Monday; `1-7/4` means Monday and Friday
in `cdMaxCron` and `cdStandard`. In Quartz numbering, the corresponding ranges
are `5-3/2` and `2-1/4`. Without a step, `FRI-MON` selects Friday through Monday.
Day-of-month, year and `H(...)` ranges do not wrap.

In `cdMaxCron` and `cdStandard`, Sunday may be written as `0` or `7`.
For a range ending in `7`, starts `1` through `6` run forward through Sunday:
`1-7` is Monday through Sunday, and `1-7/4` is Monday and Friday.
`0-7` spans all seven days; `0-7/2` is Sunday, Tuesday, Thursday and Saturday,
`0-7/3` is Sunday, Wednesday and Saturday, and steps of 7 or more select Sunday only.
`7-7` and `SUN-SUN` select Sunday only. A range starting at `7` otherwise starts
at Sunday, so `7-2/2` is Sunday and Tuesday. Lists union the selected days.
Day names use the dialect's numbers before range expansion: `SUN-7` therefore
also spans the week, while `0-SUN` is Sunday only in these zero-based dialects.

Quartz numbering remains `1` = Sunday through `7` = Saturday; `0` is invalid.
`1-7` spans the week and `1-7/2` selects Sunday, Tuesday, Thursday and Saturday.
For any Quartz start `a` from 1 through 7, `a-7/s` steps forward from `a`
through Saturday, without restarting the step; `7-7` is Saturday only.
In either numbering, other ranges advance from the start to the endpoint,
crossing Sunday when needed, and count the step continuously from the start.
An omitted step means 1. Singleton values and `n/s` without a dash keep their meaning.
Steps larger than a range span select only its start, in every field. This also
applies to `*/n`, `n/k` and stepped hash ranges; a hash range starts at its seeded
value. For example, weekday `1-1/2147483647` selects Monday only.

Additional syntax:

- Quartz-style modifiers for Day-of-Month and Day-of-Week:
  - DOM: `L` (last day), `W` (nearest weekday), `LW` (last weekday).
    Offsets `L-n` (n days before the last day), `LW-n` (n weekdays before the last weekday),
    and `L-nW` (nearest weekday to the last day minus n days) accept n from 0 to 30.
    Nearest-weekday adjustments stay within the month. If the target falls before the month,
    that month has no match. `L-0` equals `L`; `LW-0` and `L-0W` match `LW`.
    For example, `L-2` is February 26 in 2027, `LW-2` is May 27 in 2026,
    and `L-30W` is August 3 in 2026. Large `LW-n` offsets can have no match in any month.
    A weekday here is any Monday to Friday. Holiday calendars do not apply: a public holiday
    on a weekday is still selected by `W` and `LW` and counts in `LW-n`.
  - DOW: `?` (no specific value), `nL` (last weekday in month), `n#k` (nth weekday, k=1..5),
    and bare `L` (Saturday every week in all dialects).
  - Day-of-month and day-of-week modifiers can appear in comma lists. A date matches the
    field if any item matches, and duplicate items make no difference. Examples include
    `1W,15W,LW`, `L-3W,5` and `MON#2,WED#1`. Keep `?` as the only item in its field.
    Range or step syntax inside a modifier item, such as `1W-5` or `15W/2`, is invalid.
    For these new forms, the description gives the time first (including seconds in Quartz), then any
    month and year limits, then the days. For example, `0 9 15,16 FEB L,MON` reads "At 09:00 in Feb on
    day 15 and day 16, but only when it is a Mon or a Sat" in AND mode. In OR mode the last clause is
    ", and also on every Mon and every Sat". The February limit applies to both day fields.
- `?` is accepted for Quartz compatibility and matches any value.
- Macros: `@yearly`/`@annually`, `@monthly`, `@weekly`, `@daily`/`@midnight`, `@hourly`, `@reboot` (runs once on the next scheduler tick; `@reboot` is supported only in `cdMaxCron`; `@weekly` uses Sunday in each dialect: `0` in `cdStandard`/`cdMaxCron`, `1` in `cdQuartzSecondsFirst`).
- Comments and whitespace: trailing `# comment` is ignored; extra spaces/tabs and spaces after commas are accepted.

Examples in the default `cdMaxCron` dialect. Plans that restrict both day of
month and day of week use the default `dmAnd` matching, so both must match (see
[day matching](#day-of-month-and-day-of-week-matching)):

```
* * * * * *                         Each minute

59 23 31 12 5 *                     One minute before the end of the year, if December 31 is a Friday

59 23 31 DEC Fri *                  Same as above (different notation)

45 17 7 6 * *                       Every year, on June 7th at 17:45

45 17 7 6 * 2001,2002               On June 7th at 17:45, in 2001 and 2002 only

0,15,30,45 0,6,12,18 1,15,31 * 1-5 *  At 00:00, 00:15, 00:30, 00:45, 06:00, 06:15, 06:30,
                                    06:45, 12:00, 12:15, 12:30, 12:45, 18:00, 18:15,
                                    18:30, 18:45, on the 1st, 15th or 31st of each month, but not on weekends

*/15 */6 1,15,31 * 1-5 *            Same as above (different notation)

0 12 * * 1-5 *                       At midday on weekdays
0 12 * * Mon-Fri *                   Same as above (different notation)

* * * 1,3,5,7,9,11 * *              Each minute in January, March, May, July, September, and November

1,2,3,5,20-25,30-35,59 23 31 12 * * On the last day of the year, at 23:01, 23:02, 23:03, 23:05,
                                    23:20, 23:21, 23:22, 23:23, 23:24, 23:25, 23:30,
                                    23:31, 23:32, 23:33, 23:34, 23:35, 23:59

0 9 1-7 * 1 *                       First Monday of each month, at 9 a.m.

0 0 1 * * *                         At midnight, on the first day of each month

* 0-11 * * *                        Each minute before midday

* * * 1,2,3 * *                     Each minute in January, February or March

* * * Jan,Feb,Mar * *               Same as above (different notation)

0 0 * * * *                         Daily at midnight

0 0 * * 3 *                         Each Wednesday at midnight

0 0 * * * * *                       Every second of the minute after midnight: 60 runs a day

0 0 * * * * 15,30                   Daily, 15 and 30 seconds after midnight

0 0 * * * * * 3                     Every second from midnight, at most 3 runs in total
```

The first five fields are required. You can omit any of the last three: a
missing Year means every year, a missing Seconds field means second 0 (not every
second), and a missing ExecutionLimit means unlimited. `0 12 * * 1-5` is the same
plan as `0 12 * * 1-5 * 0 0`. Plans with fewer than five fields are rejected.

### Hash / jitter tokens

`H` picks deterministic values from a stable hash seed (event name).

```delphi
NewSchedule := CronScheduler.Add('ShardA');
NewSchedule.EventPlan := 'H * * * * * 0 0';         // hashed minute

NewSchedule := CronScheduler.Add('ShardB');
NewSchedule.EventPlan := 'H(0-29)/5 * * * * * 0 0'; // hashed start + step
```

Supported forms:
- `H`
- `H/step`
- `H(min-max)`
- `H(min-max)/step`

For unnamed events, maxCron uses the immutable event `Id` as the hash seed fallback.

In `cdQuartzSecondsFirst`, Day-of-Week hash ranges use Quartz numbering (`1..7`), so `H(1-7)` is valid.

### Day-of-month and day-of-week matching

When **both** Day-of-Month and Day-of-Week are restricted (not `*`), classic crontab typically uses **OR** semantics.
maxCron supports both:

```delphi
CronScheduler.DefaultDayMatchMode := dmAnd; // legacy (both must match)
CronScheduler.DefaultDayMatchMode := dmOr;  // crontab-style (either may match)

NewSchedule.DayMatchMode := dmDefault; // use scheduler default
NewSchedule.DayMatchMode := dmAnd;
NewSchedule.DayMatchMode := dmOr;
```
For standard cron-like behavior in tools, we should set `DayMatchMode := dmOr`.

When we change `DayMatchMode` on an enabled event, or change scheduler `DefaultDayMatchMode` for enabled `dmDefault` events, maxCron recalculates `NextSchedule` immediately.

### Combining cron schedules

Separate plans with a pipe (`|`) to select occurrences from any segment. For
example, `0 9 * * 1-5 | 0 11 * * 6,0` selects weekdays at 09:00 and weekends
at 11:00. If several segments select the same time, that occurrence appears once.

Every segment uses the same dialect. Year and seconds are set independently in
each segment and use that dialect's defaults when omitted. The execution limit
applies to the combined schedule. Any nonzero limit sets it, and all nonzero
limits must agree. Hashed fields share one seed, so identical `H` tokens in
the same field resolve identically. Use `H(range)` to vary a segment.

Whitespace around the pipe is optional. A trailing comment ends the entire plan.
Each segment must be a valid cron plan. `@reboot` must stand alone, and interval
plans cannot be combined with a pipe.

## Interval events

Use `AddInterval('poll', 100, Callback)` or `Add('poll', '@every 100ms', Callback)`
for monotonic intervals from 1 to 4,294,967,295 milliseconds. Events start disabled;
call `Run` or set `Enabled := True`. `Run` restarts the phase and counters.

The grammar is `@every <integer>ms|s|m|h [fixed-rate|fixed-delay] [limit N]`.
Keywords are case-insensitive, whitespace before the unit is allowed, and trailing
`# comments` work. Zero limits mean unlimited. For example,
`@every 1h fixed-delay limit 3` runs at most three callbacks. Interval parse,
canonical format, and description helpers live in `maxCron.Plan`;
`TCronSchedulePlan.Parse`, `Describe`, and `MakePreview` accept cron plans only.

Fixed rate is the default: deadlines retain their original phase. The
misfire policies skip overdue intervals, fire the latest occurrence once, or
catch up in bounded batches, paced by one interval. An occurrence less than one
interval late is on time, including under `mpSkip`. Fixed delay schedules the next
start by adding one interval to the completion time of the final callback attempt
and flooring the deadline to a whole UTC millisecond. For a 1 s interval, a callback
that finishes at 12:00:00.123437 UTC makes the next callback due at 12:00:01.123000 UTC. Use
`AddInterval(..., ivFixedDelay)` or the plan keyword. Callback errors, rejected
dispatches, and overlap skips complete through the same re-arm path. Stop, delete,
or shutdown cancellation ends the event. Overlap, retry, execution-limit,
and global callback-cap policies also apply to intervals.

Setting `ValidFrom` or `ValidTo` on an enabled interval resets its schedule.
Changing its plan or interval has the same effect. A fresh `Run` or re-enabling
the interval also starts a new schedule. Queued catch-up callbacks from the old schedule are
settled without running, even if their slots fall within the new bounds.
The edit releases each unstarted callback's execution-limit reservation immediately.
The new schedule follows the usual interval start rules.

If state is saved while an edit supersedes queued catch-up callbacks, or while
an expired interval batch still has unsettled work (including after widening
`ValidTo`), `SaveScheduleState` records the still-owed detached occurrences in
`TMaxCronPersistedEvent.DetachedIntervalJournalVersion` (`1`) and
`DetachedIntervalDueUtcMs` (ordered UTC millisecond timestamps) alongside the
post-edit checkpoint and enabled state. On restore, those detached occurrences
replay once locally without altering the replacement schedule's phase,
re-arming a replacement fixed-delay deadline, coordinating through a shared-job
run coordinator, or re-enabling an expired event. Explicit post-restore `Stop`,
`Enabled := False`, `Enabled := True`, `Run`, `EventPlan` replacement, or
`Delete` cancels pending detached replay; on an enabled event, `Pause` before
the pending dues are dispatched suspends them until `Resume` (once dispatched
onto a queue, `Pause` drops unadmitted detached callbacks like live catch-up
callbacks). Custom schedule stores must preserve the order and entries of
`DetachedIntervalJournalVersion` and `DetachedIntervalDueUtcMs` for exact
recovery; older snapshots without the journal load with version `0` and use
ordinary checkpoint recovery. Large serialized journals drain without shifting
the remaining tickets after each callback. Saving an expired coalescing batch
rotates queued followers in FIFO order without copying the queue for each slot.

When a catch-up batch reaches automatic expiry, `Enabled` is already false.
Changing a validity bound then keeps the schedule generation. Each queued
callback checks its slot against the current bounds immediately before it starts.
Replacing the plan during expiry drops the old queue and leaves the event disabled.
Explicitly disabling, stopping or deleting the interval drops all queued callbacks.
A callback rejected before it starts releases its global concurrency permit and
its reservation in the current rate window. When queued callbacks reserve an interval's
last available execution, the timer waits for a reservation to resolve before
checking the overdue deadline again.

Query `IMaxCronIntervalEvent` with `Supports` for the read-only `IsInterval`,
`IntervalMs`, and `IntervalMode` properties. Change intervals through `EventPlan`.
`NextSchedule` projects the monotonic deadline onto local wall time and is zero
while a fixed-delay callback is in flight or the event is disabled. `LastExecution`
projects the fired occurrence, rather than the callback completion. Plans and
projected deadlines round-trip through the schedule store. A restored
future deadline is clamped to one interval; past deadlines follow the misfire policy.

`ValidFrom` and `ValidTo` apply. Time zones, DST, dialect, day matching, weekdays,
excluded dates, blackout windows, and cron jitter have no scheduling effect on
intervals; their values are retained and can be changed without restarting the phase.
Wall-clock changes do not move interval deadlines. Elapsed time across system
sleep follows the platform's monotonic clock; QPC sleep behavior is unverified.

For millisecond intervals use `ctPortable` with `imTTask`, or `imThread` with
`MAXCRON_THREAD_DISPATCH_POOL=1`. `imMainThread` and `ctVcl` add message-queue
latency. The default invoke mode is `imMainThread`, which needs a message pump in
console hosts too. Typical wait resolution is about 1 ms with high-resolution
timers, 1-2 ms with the timer-period fallback, and 15.6 ms with system defaults.
Shorter intervals follow their misfire policy or arrive in catch-up bursts.
Windows power throttling and background/minimized applications can coarsen waits;
the scheduler does not promise hard real-time precision. The accepted 1 ms minimum
interval does not guarantee delivery of every occurrence, even with high-resolution
waits. The interval benchmark observed missed occurrences under load at 1 ms;
10 ms and 100 ms runs had no missed occurrences on the measured host. The
measurements are in [DEVELOPMENT.md](DEVELOPMENT.md#linux-x86_64-benchmark).

## Event options

Each event created by `Add` or `AddInterval` can override these settings before `Run`.

### Validity window (ValidFrom / ValidTo)

`ValidFrom` and `ValidTo` limit an event to a time window. This event runs every
second hour on Sundays in January, May and October, during 2027 only:

```delphi
NewSchedule := CronScheduler.Add('Campaign', '0 */2 * 1,5,10 SUN', OnScheduleTrigger);
NewSchedule.ValidFrom := EncodeDate(2027, 1, 1);
NewSchedule.ValidTo := EncodeDateTime(2027, 12, 31, 23, 59, 59, 999);
NewSchedule.Run;
```

`ValidFrom` and `ValidTo` are both inclusive for cron and interval events; `0`
means unbounded. An occurrence exactly at either bound is eligible, including a
single-point window where both bounds are equal. Searches remain strictly after
their base time. Validity comparisons read `TDateTime` at the nearest millisecond,
with ties to even. Cron bounds use system-local time, including for named-zone
events; calendar exclusions and DST policies still apply. These bounds also
apply to shifted spring-gap occurrences and to each eligible repeated-hour instance.
Interval bounds use the local time of each deadline's UTC millisecond. The first
deadline past `ValidTo` ends the event. Deadlines below `ValidFrom` are skipped
without changing the interval phase. Run, reset and restore align to the first
instant at or after `ValidFrom` when it falls later than the candidate deadline.
A `ValidFrom` inside a spring gap aligns to the transition instant. In a repeated
hour it aligns to the first instance. Fire-once delivers the latest eligible
deadline. A deadline at `ValidTo` can still fire after a daylight saving clock change.
Skip measures lateness from the first eligible deadline in the pass and records
suppression only through the last slot before expiry. `NextSchedule` projects
the next eligible deadline or the future deadline at which the event expires.

### Invoke mode

Each event can override how its callback is invoked:

```delphi
CronScheduler.DefaultInvokeMode := imMainThread; // default

NewSchedule := CronScheduler.Add('BackgroundJob', '* * * * * * * 0');
NewSchedule.InvokeMode := imMaxAsync; // or imTTask / imThread / imMainThread
NewSchedule.Run;
```

If we assign `imDefault` to `CronScheduler.DefaultInvokeMode`, maxCron normalizes it to `imMainThread`.

Callbacks that run off the VCL main thread must not touch the UI directly.

Important: `imMainThread` dispatch relies on a live main-thread message pump.
In service/console/non-VCL hosts (or any host without pumping), queued callbacks may never run.
For those hosts we should use `imMaxAsync`, `imTTask`, or `imThread`.

If dispatch startup fails (for example, task/thread launch raises, a queued main-thread callback fails before execution acquire, or a serialized-chain continuation launch fails), maxCron rolls back overlap state and execution reservations so future ticks continue normally and `ExecutionLimit` is not consumed by failed launches. If the main-thread queue runs out of memory before it can publish a callback, rollback also releases the event reference held for that callback.

#### Pooled `imThread` dispatch (burst optimization)

For `imThread`, maxCron can reuse runtime worker threads instead of creating one anonymous thread per fire:

```bash
export MAXCRON_THREAD_DISPATCH_POOL=1
```

```cmd
set MAXCRON_THREAD_DISPATCH_POOL=1
```

Enabled values: `1` or `true` (case-insensitive). Any other value keeps the legacy thread-per-fire path.

### Overlap handling

When a schedule fires again while a previous execution is still running:

```delphi
NewSchedule.OverlapMode := omAllowOverlap;        // default
NewSchedule.OverlapMode := omSkipIfRunning;       // drop overlapping fires
NewSchedule.OverlapMode := omSerialize;           // queue and run 1-by-1
NewSchedule.OverlapMode := omSerializeCoalesce;   // replace the oldest pending run with the latest
```

`NumOfExecutionsPerformed` counts actual callback executions (after overlap rules), not just schedule hits.
If an `omSkipIfRunning` callback is already in progress when you switch to a serialized mode, the queued runs follow it. Switching to `omSerializeCoalesce` with a backlog replaces the oldest pending occurrence and puts the replacement last. Older surviving occurrences keep their order.

`ExecutionLimit` caps actual executions (after overlap rules); skipped/coalesced overlaps do not consume the limit.

### Pause, resume and run now

`Pause` keeps the event enabled and makes `NextSchedule` return 0. Callbacks
already running or queued can finish. `Pause` returns `False` if the event is
disabled or already paused. `Resume` returns `False` if the event is unpaused.
A cron event skips all occurrences through the resume second, regardless of
its misfire policy. An interval keeps its remaining countdown, subject to the
validity window. For a fixed-delay callback still running when paused, the
full interval starts from completion if already resumed, or from the eventual
resume if the callback finishes first. Use `Stop`, `Enabled := False` or `Run`
to clear the pause. Setting `Enabled := True` on an enabled paused event leaves
it paused. Changing a paused interval's plan starts a fresh paused countdown.

`RunNow` requests an extra execution on an enabled event, including while it
is paused. The inclusive validity check compares the current system-local time
at millisecond resolution. One microsecond after a millisecond-aligned
`ValidTo` still compares equal to that bound. The usual invoke mode and global
limits apply. An inline main-thread
callback can finish before `RunNow` returns.

- With `omAllowOverlap`, the extra run can start alongside another run.
- With `omSkipIfRunning`, `RunNow` returns `False` while a run holds the slot.
- With `omSerialize`, it returns `True` when accepted into the queue.
- With `omSerializeCoalesce`, it returns `True` when merged into a pending run
  with a live reservation. That pending run retains its identity. A scheduled
  occurrence can replace a pending manual run.

An admitted manual run uses one execution limit slot. If launch fails or
the run is discarded before starting, the slot becomes available again.
If `Run` or re-enabling resets the execution count before queued work
starts, any surviving scheduled or manual callback needs a slot under the
new count. Resetting an interval still discards its queued scheduled
callbacks. A manual request at the limit returns `False` and leaves
`Enabled` as it was.
`RunNow` also returns `False` when there is no callback, the event is disabled,
the scheduler has shut down, or a replacement restore binder is still
configuring the event. An admitted request can finish after `Pause` or
`Stop`. Deleting the event discards requests that are still queued.

Regular dues continue on their original schedule, and `LastExecution`
reports scheduled runs. During a manual callback, dead-letter handler, or
retry, `TryGetCurrentCronRun` reports
`rkRunNow` and the UTC instant sampled by `RunNow`. A request merged into a
scheduled follower uses that follower's scheduled run context.

### Misfire handling

When the scheduler is delayed or the machine sleeps, we can control how missed occurrences are handled:

```delphi
CronScheduler.DefaultMisfirePolicy := TmaxCronMisfirePolicy.mpCatchUpAll; // default
CronScheduler.DefaultMisfireCatchUpLimit := 1; // max catch-up per tick (min 1)

NewSchedule.MisfirePolicy := TmaxCronMisfirePolicy.mpFireOnceNow; // per-event override
```

Policies:
- `mpSkip`: fire occurrences processed in their due second (less than one second late); skip occurrences one second or more late and advance to the next time after `now`.
- `mpFireOnceNow`: execute once, then advance to the next time after `now`.
- `mpCatchUpAll`: execute missed occurrences sequentially in bounded batches. Cron events use `DefaultMisfireCatchUpLimit` per tick, whether the policy is set on the event or inherited.

If we assign `mpDefault` to `CronScheduler.DefaultMisfirePolicy`, maxCron normalizes it to `mpCatchUpAll`.

When exclusions hide a long stretch of the schedule, maxCron skips consecutive
excluded dates together. If an active schedule's search reaches its step limit,
`NextSchedule` shows a retry one second later. The scheduler continues from
the part of the search it has checked. If the host time zone changes, it
restarts the pending search from its retry base using the new host rules.
The event is disabled if the search finds no eligible occurrence through
year 3000 or its `ValidTo`, whichever comes first.

Re-enable the event or change its exclusions to search again. An exclusion
edit on an exhausted event can continue searching across timer passes.
`Enabled` stays `False` and `NextSchedule` stays zero until the search installs
an eligible future occurrence. A shared event needs a nonempty name and a run
coordinator to rearm after an exclusion edit. An exclusion edit made while an
exhausted shared event is paused leaves it disabled after `Resume`, whereas a
rearm search already pending before `Pause` still resumes.

### Retry/backoff and dead-letter hooks

Each event can retry callback failures and emit a dead-letter callback after retries are exhausted:

```delphi
NewSchedule.RetryMaxAttempts := 3;         // retries after the first attempt
NewSchedule.RetryInitialDelayMs := 50;     // initial delay before first retry
NewSchedule.RetryBackoffMultiplier := 2.0; // exponential factor
NewSchedule.RetryMaxDelayMs := 2000;       // cap per-retry delay

NewSchedule.OnDeadLetterProc :=
  procedure(Sender: IMaxCronEvent; const aErrorText: string; const aAttemptCount: Integer)
  begin
    // log, alert, or enqueue for manual handling
  end;
```

A positive `RetryMaxDelayMs` caps every retry delay, including the first.
Set it to `0` for no delay cap.

### Run context in callbacks

Call `TryGetCurrentCronRun` from a schedule callback or a dead-letter handler
to get the occurrence the handler is processing.

```delphi
NewSchedule.OnScheduleProc :=
  procedure(Sender: IMaxCronEvent)
  var
    lRun: TMaxCronRunInfo;
  begin
    if TryGetCurrentCronRun(lRun) then
      WriteLn(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', lRun.ScheduledUtc), ' UTC');
  end;
```

- `Event` is the event interface. `ScheduledUtcUs` gives the scheduled UTC instant
  on the `TCronInstantUs` microsecond scale. `ScheduledUtc` is the same instant
  as a UTC `TDateTime`, floored to whole milliseconds.
- `Attempt` starts at 1 and increases on each retry of that occurrence. The
  dead-letter handler sees the same scheduled instant and the total attempts made.
  `Kind` is `rkScheduled` for plan and interval occurrences, including retries
  and runs replayed after restore. For `rkRunNow`, the reported instant is
  when the extra execution was requested.
- Cron catch-up reports each original due time. `mpFireOnceNow` reports the
  oldest missed due time. The two sides of a repeated local hour have distinct
  UTC instants. Coalescing reports the due time of the occurrence that replaced
  the pending one.
- Interval callbacks report the UTC projection of the monotonic deadline used
  for that dispatch. The scheduler records the same value for settlement.

The context belongs to the thread executing the callback. A synchronous nested
callback sees its own run and the outer callback's context resumes when it
returns. Outside a callback or dead-letter handler, the accessor returns
`False` and a default record. Work started on another thread can use a copy
captured explicitly by the callback.

### Time zones and DST

Each event can evaluate cron time in its own timezone:

```delphi
NewSchedule.TimeZoneId := 'LOCAL';      // default
NewSchedule.TimeZoneId := 'UTC';
NewSchedule.TimeZoneId := 'UTC+02:30';  // fixed offset
NewSchedule.TimeZoneId := 'Europe/Warsaw'; // IANA zone name
```

On Windows 8 or later, named zones use the OS time zone database through a built-in
CLDR name table, with no data files required. At every whole second, offsets equal
Windows' own conversion. A transition stored at 23:59:59.999 takes effect at the
following midnight. Zone data is cached per UTC year on first use; restart the
process after a Windows time zone update. Delphi and FPC named zones use the same
provider. FPC LOCAL uses Windows' conversion for the active system zone, including
its automatic daylight saving setting. Outside UTC years 1602-9998, the offset at
the nearest edge continues unchanged.

Set `MAXCRON_TZDIR` before assigning a name to select TZif files on Windows or
other platforms. Other platforms otherwise use `TZDIR`, then `/usr/share/zoneinfo`.
TZif versions 1-4 and compatible later versions are supported. No TZif database
is bundled for application use. The reader supports signed and extended POSIX
footer rule times when both rule-local transitions stay at least 2 local days from the year boundaries and both DST and standard parts last at least 28 days throughout a 400-year Gregorian cycle. Fixed-offset and RFC all-year-DST footers are also supported; unsupported footer rules fail when setting the zone and preserve its previous value.
Leap-second (`right/`) files are rejected.

On Linux, LOCAL resolves the host zone in this order.

1. If `TZ` is unset, read `/etc/localtime`, following symlinks. A missing,
   unreadable or invalid file selects UTC.
2. If `TZ` is set, strip one leading colon. An empty result selects UTC.
3. For a value beginning with `/`, try that absolute path as a TZif file.
   Otherwise, for a valid zone name, try its exact, case-sensitive path under
   the first nonempty setting among `MAXCRON_TZDIR` and `TZDIR`, defaulting to
   `/usr/share/zoneinfo`.
4. If no usable TZif file was found for the set value, try it as a POSIX TZ
   rule. If that fails, use UTC.

The next use after the one-second recheck interval looks at the current
settings and compares the selected file's bytes. This detects in-place file
updates and changes to the `/etc/localtime` symlink. LOCAL uses the same gap
and overlap rules as named zones.

glibc may use `posixrules` for a value such as `EST5EDT` when no matching
zone file exists. maxCron falls back to UTC for a DST rule without transition
rules and for a TZif footer or POSIX rule rejected by its validator when no
usable rule remains. The file lookup accepts only valid zone names for
relative values, excluding paths such as `../x`.

The built-in name table is derived from Unicode CLDR 49 data, copyright
2001-2026 Unicode, Inc., under the Unicode License v3. The full notice is retained
in `maxCron.Internal.TimeZoneNames.inc`.
Names match ASCII case-insensitively; the returned name uses the table spelling
on Windows or the file spelling for TZif. Aliases such as `US/Eastern`,
`Asia/Calcutta` and `Etc/UTC` are accepted and kept. Unknown names raise on assignment,
report the cause and leave the previous zone intact. Resolved rules are immutable
and cached; restart the process to pick up data-file changes.

DST behavior is configurable per event:

```delphi
NewSchedule.DstSpringPolicy := dspSkip;              // default
NewSchedule.DstSpringPolicy := dspRunAtNextValidTime;

NewSchedule.DstFallPolicy := dfpRunOnce;             // default
NewSchedule.DstFallPolicy := dfpRunTwice;
NewSchedule.DstFallPolicy := dfpRunOncePreferFirstInstance;
NewSchedule.DstFallPolicy := dfpRunOncePreferSecondInstance;
```

Cron occurrences are selected and dispatched by their UTC instants. During a repeated
hour, `dfpRunOnce` and `dfpRunOncePreferFirstInstance` select the earlier instance,
`dfpRunOncePreferSecondInstance` selects the later one, and `dfpRunTwice` selects
both in UTC order. Each occurrence runs at its own instance, including when a
schedule starts, resumes, resets or is restored during the host's repeated hour.
`UTC` and fixed-offset schedules keep their UTC firing times across host DST changes.
Misfire lateness is measured in UTC, so repeated wall times cannot hide an overdue occurrence.

For both LOCAL and named zones, `dspSkip` omits nonexistent local times.
`dspRunAtNextValidTime` runs a gap occurrence at the transition instant, the first
valid local time: a missing 02:30:30 shifts to 03:00:00. Several occurrences shifted
to that instant fire once. Eligible period ranges keep dense searches bounded
across 30-minute and two-hour changes.

`NextSchedule`, `LastExecution` and persisted schedule values remain host-local
display times. Repeated instances can therefore share one displayed value.
On Windows, LOCAL uses native conversion rules on both compilers and picks up
a host-zone change on the next scheduler pass. On Linux, LOCAL picks up a
host-zone change on the first use after the one-second recheck interval has
elapsed, and uses cached TZif rules until then. UTC, fixed-offset and named occurrences retain
their UTC dues. Interval deadlines remain monotonic.

### Holiday calendars

Use `maxCron.Holidays` to build an immutable calendar from rules, a built-in
profile, or all-day events in an iCalendar file. Create a calendar once and
share it across threads. `IsHoliday` checks the date portion of a wall-clock
value. `GetHolidays` returns unique dates and names in ascending order over an
inclusive range. Calendars cover 1900 through 3000.

```delphi
uses maxCron.Holidays;

// Nationwide Germany plus selected regional holidays.
lCalendar := TMaxCronHolidays.FromRules('DE-BY', Concat(
  TMaxCronHolidays.ProfileRules('DE'),
  [TMaxCronHolidayRule.Fixed(1, 6, 'Epiphany'),
   TMaxCronHolidayRule.Easter(60, 'Corpus Christi'),
   TMaxCronHolidayRule.Fixed(11, 1, 'All Saints'' Day')]));
```

The built-in profiles are scheduling aids. Check applicable legal sources
when using them for compliance or adding regional rules. Historical coverage
starts in 1990 for `PL` (Poland), 1995 for `DE` (nationwide Germany), and 1986
for `US-FED` (nationwide US federal holidays). The rules also generate dates
before those years, with incomplete historical coverage. US fixed-date
holidays include the actual day and the observed weekday when applicable.

Rule constructors cover fixed dates, one-off dates, Gregorian Easter offsets,
and the nth or last weekday of a month. `WithYears` sets the effective years,
`WithDays` sets the consecutive day count, and `WithObservance` can add a
Friday for a Saturday holiday or a Monday for a Sunday holiday.
`OneOff` requires a year from 1900 through 3000.

Expansion starts at most one year before the 1900–3000 calendar window.
Earlier rule anchors are omitted. For example, Easter 1898 plus 365 days
with a 366-day span does not appear on January 1, 1900. Calendar expansion
allows up to 4,194,304 UTF-16 code units of distinct holiday names, including
combined names for overlapping holidays.

`TMaxCronHolidays.FromIcsFile('office', lFileName)` imports a UTF-8 iCalendar
file. Use `FromIcs` for text. Imports accept all-day dates and annual
recurrences on the same month and day, with optional `COUNT` or `UNTIL` and
date-only `EXDATE` exceptions. A `DTEND` date is exclusive. VTIMEZONE blocks
are skipped. Timed events and other recurrence patterns are rejected.
`TryParseIcs` and `TryParseIcsFile` return rules that you can combine with a
profile or custom rules before calling `FromRules`. Errors return an empty
rule array and a diagnostic, with the physical line number for text errors.

### Business calendar exclusions

Set an event's `ExceptPlan` to skip occurrences matched by another cron plan.
The exclusion uses the event's dialect, day matching mode, hash seed and local
schedule time. For example, this event runs at 09:00 daily except on the first
day of each month.

```delphi
NewSchedule.EventPlan := '0 9 * * *';
NewSchedule.ExceptPlan := '0 9 1 * *';
```

`ExceptPlan` accepts pipe-separated plans. A blank string clears it. The plan
and its exclusion share the 12-segment limit described below, and interval
events reject nonblank exclusions with `cExceptPlanIntervalPlan`. A dialect
change must accept both texts. Excluded occurrences are omitted from event
previews and do not spend the execution limit. If the exclusion removes every
remaining occurrence, the scheduler disables the event and `NextSchedule`
returns zero.

Other exclusion filters are also available per event:

```delphi
NewSchedule.WeekdaysOnly := True;                              // skip Sat/Sun
NewSchedule.ExcludedDatesCsv := '2031-01-02,2031-01-03';      // YYYY-MM-DD list
NewSchedule.HolidayCalendar := TMaxCronHolidays.Profile('PL');
NewSchedule.BlackoutStartTime := EncodeTime(9, 0, 0, 0);      // skip 09:00..
NewSchedule.BlackoutEndTime := EncodeTime(17, 0, 0, 0);       // ..until 17:00
```

A scheduled cron run is skipped if any exclusion applies. Holidays, listed
dates, and weekdays use the actual date in the event's `TimeZoneId`, including
when a DST gap moves the run past midnight. If an exclusion changes after a run
is selected, the scheduler checks the occurrence again before it starts or
replaces a pending run in coalescing mode. A newly excluded occurrence does
not spend the execution limit.
Both event preview methods apply
the same exclusions. Interval schedules and explicit `RunNow` requests ignore
`HolidayCalendar`.

Build a calendar once and share it across events. Each assignment reads the
calendar's ID and dates once and updates the event's schedule. Assign the
calendar again to refresh the snapshot, including when you reuse the same
object. Assign `nil` to clear it. A blank calendar ID or a calendar read error
leaves the previous assignment in place.

Blackout windows include the start time and exclude the end time: `[09:00, 17:00)` skips 09:00 and permits 17:00. Windows can cross midnight, such as `[22:00, 06:00)`. Equal start and end times disable the window. Times are interpreted at the nearest millisecond, ties to even.

## Querying plans without a scheduler

`TCronSchedulePlan` and `TPlan` live in `maxCron.Plan`, which depends only on the RTL.

### Building plans with TPlan

`TPlan` is a record with one string property per field (`Minute`, `Hour`,
`DayOfTheMonth`, `Month`, `DayOfTheWeek`, `Year`, `Second`, `ExecutionLimit`).
`Reset` sets every field to its default, and `Text` builds the cron string for
the selected dialect. Assigning `Text` splits a plan back into fields.

```delphi
var
  lPlan: TPlan;
begin
  lPlan.Reset;
  lPlan.Dialect := cdMaxCron; // or cdStandard / cdQuartzSecondsFirst
  lPlan.Second := '30';
  // lPlan.Text is now '* * * * * * 30 0': every minute at second 30
  CronScheduler.Add('EventFromTPlan', lPlan.Text, OnScheduleTrigger).Run;
end;
```

To edit or serialize a union with `TPlan`, call `SplitCronPlanUnion` first.
Assign each returned segment to its own `TPlan.Text` and join the resulting
texts with `' | '`. `TCronSchedulePlan` field properties such as `Minute`
and `parts[]` refer to the first segment.

### Excluding occurrences from plan queries

Set `TCronSchedulePlan.ExceptPlan` to one cron plan or a pipe-separated union.
Every matching occurrence is removed from next, previous, range and count
queries. For example, parse `0 9 * * *` and assign `0 9 1 * *` to
`ExceptPlan` to select 09:00 daily except on the first day of each month.

When ExceptPlan is set, the plan and ExceptPlan together can have at most 12
segments (`cCronExceptPlanMaxSegments`). Assigning a longer ExceptPlan, or
parsing a longer plan while ExceptPlan is set, raises
`A cron plan with ExceptPlan can have at most 12 segments in total` and keeps
the previous texts. Segments that differ in one field can be merged into a
list: `0 9 25 12 * | 0 9 26 12 *` becomes `0 9 25,26 12 *`. For long date
lists, use the event's date exclusions. The limit bounds every Next, Previous
and Count query: each distinct combination of active segments is evaluated
once, and 12 segments allow at most 4,095 such combinations. Plans without
ExceptPlan have no segment limit.

The exclusion shares the plan's dialect, day match mode and hash seed.
It accepts neither `@reboot` nor a nonzero execution limit. A blank value
clears the exclusion. An invalid assignment raises and preserves the previous
value. `Clear` keeps the exclusion when it clears the current schedule.

### Upcoming occurrences

We can fetch the next N fire times from a parsed plan:

```delphi
var
  Plan: TCronSchedulePlan;
  Dates: TDates;
  Count: Integer;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('*/5 * * * * * 0 0');
    Count := Plan.GetNextOccurrences(10, Now, Dates);
    // Dates[0..Count-1] are our upcoming occurrences.
  finally
    Plan.Free;
  end;
end;
```

### Previewing an event's runs

`Event.GetUpcomingRuns(10)` returns up to ten occurrences from the event's
current schedule. `Event.GetRunsBetween(StartUtc, EndUtc)` rounds both UTC
bounds to the nearest millisecond and uses an inclusive start and exclusive
end. Both return arrays of `TMaxCronPreviewRun`.
`UtcUs` gives the scheduled instant in microseconds, `Utc` gives it as a UTC
`TDateTime` at millisecond precision, and `LocalTime` gives the scheduled wall
time in the event's zone. LOCAL and interval events use the system zone.

Preview uses the live occurrence search, including the event's time zone,
DST policies, date exclusions, weekdays-only setting, blackout and validity
window. It leaves the event state unchanged. A paused event previews the
schedule that an immediate `Resume` would produce. Disabled or unparsed
events return an empty array.

Preview starts from the pending due and uses the event's misfire policy to
select overdue occurrences. Entries identify runs by scheduled due, and
windows filter by that due. Preview assumes no edits, manual runs or restarts
and models neither catch-up pacing nor callback duration. Fixed-delay
successors assume instantaneous completion at the later of now and the due.

All reserved executions, including queued `RunNow` calls, count against the
preview's remaining execution limit. With `omSerializeCoalesce`, a scheduled
occurrence can reuse a queued `RunNow` reservation even when preview is empty.

Both methods are capped at `cCronQueryDefaultLimit` (10,000). Pass a third
argument to `GetRunsBetween` for a smaller result limit. For a cron event with
an execution limit, the range query walks earlier occurrences to determine
how much capacity remains at the requested window. A cron preview can return
a partial list if its search reaches its limit or the event is reconfigured
during the query.

### Previous occurrences and range queries

`TCronSchedulePlan` also searches backwards and queries a time window:

```delphi
var
  lPlan: TCronSchedulePlan;
  lDates: TDates;
  lPrevious, lStart, lEnd: TDateTime;
  lCount: Integer;
begin
  lPlan := TCronSchedulePlan.Create;
  try
    lPlan.Parse('*/15 * * * *');
    lStart := EncodeDateTime(2026, 11, 15, 10, 0, 0, 0);
    lEnd := IncHour(lStart, 1);
    if lPlan.FindPreviousScheduleDate(IncMinute(lStart, 7), lPrevious) then
      Writeln(DateTimeToStr(lPrevious)); // 10:00
    lCount := lPlan.GetPreviousOccurrences(3, IncMinute(lStart, 7), lDates);
    // Newest first: 10:00, 09:45, 09:30.
    lCount := lPlan.GetOccurrencesBetween(lStart, lEnd, lDates, 2);
    // Oldest first: 10:00, 10:15. Fetch the next page after the last result.
    if lCount > 0 then
      lCount := lPlan.GetOccurrencesBetween(IncSecond(lDates[lCount - 1], 1), lEnd, lDates, 2);
    lCount := lPlan.CountBetween(lStart, lEnd); // 4
    if lPlan.HasOccurrenceBetween(lStart, lEnd) then
      Writeln(lCount);
  finally
    lPlan.Free;
  end;
end;
```

The example uses `System.DateUtils` and `System.SysUtils`, plus either `maxCron`
or the RTL-only `maxCron.Plan` unit. Previous searches are strictly before the
base time. Ranges include the start and exclude the end: `[start, end)`.
Comparisons read TDateTime inputs at the millisecond nearest to the exact stored
Double, ties to even, using the library conversion helper on Win32 and Win64.
Occurrences are whole seconds:
previous at `10:15:00.000` excludes that occurrence, while `10:15:00.001`
includes it. A range starting at `10:00:00.001` begins with `10:15`.

Queries stay within 1900-01-01 through 3000-12-31. A failed previous search sets
its output to zero. Nonpositive counts or limits return empty results; empty
or reversed windows return zero and `HasOccurrenceBetween` returns False.
`GetOccurrencesBetween` and `CountBetween` default to `cCronQueryDefaultLimit`
(10,000). Lists truncate at the limit; counts saturate there. Pass a larger
limit, up to `High(Integer)`, to count more, with one next-search per occurrence.

Plan queries ignore `ExecutionLimit` and use naive wall-clock time. Event
timezone, DST policy, weekdays-only rules, excluded dates, blackout and event
validity windows are not applied.

### Human-readable descriptions

Use `Describe` to generate a schedule description for logging or UI.
It includes the time and any month, year, or day restrictions. Quartz
descriptions show seconds even when they are zero. Bounded intervals name the
selected values. Short combinations of explicit hours and minutes can read
as clock times, such as "At 06:12, 06:47, 19:12 and 19:47 every day".

```delphi
var
  Plan: TCronSchedulePlan;
  Desc: string;
begin
  Plan := TCronSchedulePlan.Create;
  try
    Plan.Parse('*/5 * * * * * 0 0');
    Desc := Plan.Describe; // "Every 5 minutes"
  finally
    Plan.Free;
  end;
end;
```

A union's description starts with "Any of:" and lists each segment in text
order. An exclusion adds ". Except:" followed by its description.

#### Descriptions in other languages

`Describe` without arguments always returns English. Pass a `TCronLanguage`
value or a language tag to describe the plan in one of 16 languages:

| Tag | Language | Tag | Language |
| --- | --- | --- | --- |
| `en` | English | `ko` | Korean |
| `de` | German | `zh-Hans` | Chinese (Simplified) |
| `fr` | French | `zh-Hant` | Chinese (Traditional) |
| `es` | Spanish (Spain) | `pt-BR` | Portuguese (Brazil) |
| `ru` | Russian | `es-419` | Spanish (Latin America) |
| `tr` | Turkish | `pl` | Polish |
| `it` | Italian | `id` | Indonesian |
| `ja` | Japanese | `nl` | Dutch |

```delphi
Plan.Parse('*/5 * * * *');
Plan.Describe(clGerman);  // "Alle 5 Minuten"
Plan.Describe('pl');      // "Co 5 minut"
Plan.Describe('es-MX');   // "Cada 5 minutos" (Latin American Spanish)
Plan.Describe('xx');      // "Every 5 minutes": unknown tags fall back to English
```

`TCronLanguage`, its `cl...` values, `CronLanguageTag` and
`TryCronLanguageFromTag` are declared in `maxCron.Plan.Language` and re-exported
by `maxCron.Plan`. The `maxCron` unit also exports the type and all 16
`cl...` values. Tags match without regard to ASCII case, and `_` counts as
`-`. A region or script selects the base language (`de-AT` gives `de`).
Exceptions: `zh` gives `zh-Hant` with a `Hant`, `TW`, `HK` or `MO` subtag and
`zh-Hans` otherwise; every `pt` tag gives `pt-BR`; `es` gives `es-419` for region
`419`, a Latin American region or `US`, and `es` otherwise. Script and region
subtags count only before the first extension or private-use subtag, so
`es-x-MX` gives `es`. Use `TryCronLanguageFromTag` to detect an unsupported tag
instead of the English fallback. A `TCronLanguage` value outside the declared
range (for example from an unchecked cast) gives English in `Describe`,
`CronLanguageTag` and `CronLanguageTable`. `CronLanguageTable` returns a copy of
a phrase table; changing the copy does not change any description.

Times keep the `HH:MM[:SS]` form and digits stay ASCII in every language.
Counted words use each language's plural rules (for example Polish "Co 2
minuty", "Co 5 minut" and Russian "Раз в 21 минуту"). The `W` and `LW` day
modifiers are described as a weekday with the range written out, for example
German "am letzten Wochentag (Mo–Fr)". In every language this weekday means any
Monday to Friday: holiday calendars do not apply, so a public holiday on a
weekday still qualifies and counts in `LW-n` offsets. Descriptions do not
depend on the process locale, so concurrent calls on different plan instances
are safe. Interval plans (`DescribeCronIntervalPlan`) and
`TCronPart.DescribeDomSpecial` stay English.

## Scheduler lifecycle

### Usage contract (required)

An invalid cron expression raises `Exception` with a parser diagnostic such as
`Invalid cron token`, `Invalid cron step` or `Cron value out of range`; malformed
numbers raise the same `Exception`, never an RTL `EConvertError`. The
`Add(name, plan, callback)` overloads are atomic: if the plan is invalid, no
event is added.

For safe production use we should follow these lifecycle rules:

- `Add(...)` only registers the event. New events start disabled; call `Run` (preferred) or set `Enabled := True` after configuration.
- `IMaxCronEvent` is an interface handle. Event registration lifetime is managed by `TmaxCron`.
- Every event has an immutable `Id` assigned by `TmaxCron` when we call `Add(...)`.
- Event names are optional. If provided, they are case-insensitive unique and immutable after `Add(...)`.
- We can remove schedules by handle (`Delete(Event)`), by id (`Delete(Event.Id)`), or by name (`Delete('EventName')`).
- `Delete('EventName')` applies to named events only. Unnamed events should be removed by handle or id (or `Clear`).
- `Delete(Event)` queries custom event interfaces outside the registry lock.
- For stable inspection, use `Snapshot` to get an array copy of registered events.
  There is no index-based access (see [migration](#migration-from-the-index-api)).
- We should free `TmaxCron` only from outside its callback context.
- We should avoid long-blocking callbacks during shutdown; if callbacks can block, we should first stop upstream work and let callbacks drain before destroying the scheduler.

If we follow this contract, maxCron stays on the intended ownership and shutdown path.

Snapshot/list example:

```delphi
var
  Events: TArray<IMaxCronEvent>;
begin
  Events := CronScheduler.Snapshot;
  if Length(Events) > 0 then
    CronScheduler.Delete(Events[0].Id);
end;
```

### Global dispatch caps

We can cap aggregate callback throughput across all events:

```delphi
CronScheduler.GlobalMaxConcurrentCallbacks := 32; // 0 = disabled
CronScheduler.GlobalMaxDispatchPerSecond := 200;  // 0 = disabled
```

Environment alternatives (read at scheduler creation):
- `MAXCRON_GLOBAL_MAX_CONCURRENT`
- `MAXCRON_GLOBAL_MAX_DISPATCH_PER_SECOND`

Integer environment settings accept decimal digits after trimming surrounding whitespace.
An empty value counts as unset and uses the default.

### Graceful shutdown API

`Shutdown` lets us stop new dispatch and optionally drain running callbacks:

```delphi
if not CronScheduler.Shutdown(5000, spWait) then
  // timeout reached before full drain
```

Policies:

- `spWait` stops new dispatch and waits up to the timeout for admitted background
  work and running callbacks, including retries and dead-letter handlers. A
  `True` result guarantees that no callback from this scheduler can run afterward.
- `spCancel` clears schedules and waits up to the timeout for running callback
  bodies and scheduler operations.
- `spForce` clears schedules and reports immediately whether those callback bodies
  and operations have finished.

Shutdown of a scheduler with shared events can wait for an in-flight coordinator write.

Both `spCancel` and `spForce` can return `True` while a dead-letter handler is
running or while an admitted background callback is waiting to start. Clearing
schedules discards serialized followers that are still pending. On the main
thread, `spWait` and `spCancel` service `TThread.Synchronize` while waiting.

Every policy discards main-thread callbacks that are still queued when shutdown
starts. Deleting an event also discards its queued main-thread callbacks,
including serialized follow-ups. After shutdown starts, `Add(...)` raises and
timer-driven ticks are ignored.

`Free` raises if a callback or dead-letter handler is still running after a short
grace period. A failed `Free` leaves the scheduler shut down, so queued main-thread
callbacks remain discarded. Call `Free` again after the active handlers return.
When `Free` proceeds past the grace period, it waits for admitted background work
that was already handed to a launcher. Calling `Free` from one of the scheduler's
own callbacks or dead-letter handlers raises immediately.

### Persistent schedule save/restore

Add `maxCron.Store.Json` to your `uses` clause to persist schedules in a
UTF-8 JSON file on Delphi or FPC. The parent directory must exist when saving.

```delphi
CronScheduler.ScheduleStore := CreateMaxCronJsonScheduleStore('schedules.json');
CronScheduler.SaveScheduleState;
CronScheduler.RestoreScheduleState(True); // replace existing events
```

A missing file makes `TryLoad` return `False`. A document with an empty
`events` array loads successfully. The store writes JSON format version `1`
when no row carries a detached interval journal, and upgrades automatically to
format version `2` when any row has `DetachedIntervalJournalVersion = 1` (so
older version-1 readers fail loudly instead of silently dropping detached work).
New readers load both version `1` and version `2` documents. Both versions use
UTF-8 without a BOM and require unique decoded member names in every object.
Malformed files, including documents with a BOM or duplicate members, invalid
detached journal fields, and unsupported format versions raise
`EMaxCronJsonStoreError` before the scheduler changes any events. The format
ignores unrecognized fields and reads absent optional fields as their zero
values. Wide integers and detached UTC millisecond timestamps are decimal
strings. Times and the retry multiplier are stored as decimal strings for their
signed IEEE 754 bit patterns so they round-trip exactly.

The store flushes a uniquely named temporary sibling and replaces the file
atomically. On Windows it retries transient replacement errors for a bounded
period and uses a write-through rename. On Linux the kernel resolves the
path components, including symlinks followed by `..`. The store also flushes
the resolved parent directory after the rename. If that final flush fails, the new complete file
may already be visible and the save raises `EMaxCronJsonStoreError`.
File I/O errors include the operation, path and native error code. Custom
stores can implement `IMaxCronScheduleStore`.

Only named events are persisted. `SaveScheduleState` omits unnamed events and
returns the number of events saved. Both restore modes skip unnamed rows in
older stores. A replacement restore validates the named rows before changing
live events. If a callback reference, user-data interface, or holiday calendar
raises during release, the scheduler finishes releasing the removed events and
waits for pending recovery commits. It then propagates the first exception at
its original address. The restored events are already installed. `Clear` and
`Delete` follow the same cleanup order.

Restore validates and installs an enabled event's saved due before deciding
whether it can run. An eligible overdue cron or interval occurrence follows its
misfire policy even when the plan has ended or `ValidTo` has passed since that
occurrence. Execution limits and inclusive validity bounds still apply to the
saved due. Missing or invalid saved dues use a fresh schedule search.

Persistence captures event configuration and state metadata. Callback handlers are
not serialized. Attach them with the restore binder before restored events start:

```delphi
CronScheduler.RestoreScheduleState(True,
  procedure(const aEvent: IMaxCronEvent; const aState: TMaxCronPersistedEvent)
  begin
    aEvent.OnScheduleProc := MyScheduleProc;
    if aState.HolidayCalendarId <> '' then
      aEvent.HolidayCalendar := MyCalendars[aState.HolidayCalendarId];
  end);
```

During replacement restore, use the supplied `aEvent` to configure the event
before it enters the registry. `Snapshot` and name lookups still see the
existing schedules during binding. If binding fails, replacement restore keeps
the existing schedules, releases the unpublished candidates' callbacks, user data
and calendars, and re-raises the binder exception at its original address even
if a candidate's cleanup also raises. Retained handles to discarded candidates
refuse new owning references. During merge restore, the binder receives
an already registered event.

Stores should persist `ExceptPlan` alongside `EventPlan` and use an empty
string for older rows. Replacement restore validates the plan and exclusion
before it calls any binder.

Stores persist a calendar's ID in `HolidayCalendarId`. Older rows with an empty
ID require no binding. Use a calendar with the same ID in the binder, such as
a shared profile or a calendar from the application's registry. A missing or
different ID raises `EMaxCronHolidayError`. Replacement restore leaves the live
schedules intact. Merge restore stops the affected event. If the rebound
calendar adds a holiday, restore skips a saved cron occurrence on that date.

#### Paused schedules and manual runs

Stores should persist `Paused` and the signed 64-bit `PausedRemainingMs`.
Read missing fields as `False` and 0. An interval stores the full remaining
countdown rounded up to milliseconds. When `ValidFrom` is later, the
remaining countdown can exceed one interval. Both restore modes keep the
pause flag and countdown, including for a disabled event. For an enabled
event, `Resume` starts the countdown or skips missed cron dues. On a disabled
event, `Resume` clears the pause and the event stays disabled. Restore of a
paused event skips unfinished scheduled work from before the save. Detached
interval occurrences persisted in `DetachedIntervalDueUtcMs` (for example, an
occurrence already in flight or selected just before `Pause` on an automatically
disabled interval schedule) are an exception: restore keeps them pending while
the event stays paused, and a later `Resume` replays them on the next tick even
on a disabled event unless `Stop`, `Enabled := False`, or a plan change revokes
them first.

A manual run that has started contributes to the saved execution count, even
if it is still running. Manual runs leave the scheduled checkpoint alone and
are never replayed on restore. A manual request that is still queued is omitted.

#### Restart catch-up

A binder exception aborts replacement restore and leaves the existing schedules unchanged.

`SaveScheduleState` stores `CompletedThrough`, a UTC checkpoint floored to
milliseconds, discarding less than 1 ms. Every policy instance at or before it has reached a final outcome:
the callback returned, retries exhausted, or a policy deliberately suppressed it.
Restore resumes after this checkpoint under the configured plan and policies.
The binder can change the plan before this search.

Interval starts, resets, fixed-delay rearms and restores floor their UTC deadline
to whole milliseconds. This can shorten the delay after completion by less than
1 ms. Each interval keeps the UTC deadline alongside its monotonic deadline.
After restore, interval deadlines match the live schedule to the millisecond.
The restored scheduler maps the saved UTC deadline to its own monotonic clock.
With less than 1 ms of skew, a wake at least 1 ms from every deadline delivers
the same slots. A wake within 1 ms of a deadline may resolve as it would on the
live scheduler with that much clock jitter. The slot keeps its UTC identity and
the same validity bounds apply.

Delivery is at least once. A crash after a callback starts and before a later
save becomes durable can replay that occurrence. Out-of-order completions can
also repeat later occurrences behind an unfinished earlier callback.
**Handlers must be idempotent**: check the target state or use a durable business
operation identifier before applying side effects. For a cron event, a stable
application job identifier together with the callback's `ScheduledUtcUs` can
identify the same occurrence across retries and replay. A save from inside a
callback does not cover that callback yet.

Save periodically, write the store atomically, and save after
`Shutdown(timeout, spWait)` at exit. Save before `spCancel` or `spForce`, which
clear events. Misfire and overlap suppression, execution limits, validity bounds,
reported dispatch-start failures and a search-limit fallback can deliberately
discard work. Callbacks assigned after restore can miss a timer pass; use the
binder for restart catch-up.

Store implementations should persist `CompletedThrough` and read a missing
field as 0. Zero, negative or NaN checkpoints use the `NextSchedule`
restore path. Old stored data loads unchanged. Restoring legacy data and saving again
before a tick keeps the checkpoint absent; only a final scheduling outcome can
certify its pending work. For legacy schedules in a repeated local hour, restore
uses the order of the saved wall times to avoid replaying an earlier occurrence.
When both passes fit that order, restore favors the later one. A pending
occurrence in the earlier pass can be skipped in that case. UTC checkpoints
identify both instances exactly. A future checkpoint after a clock correction
waits for the next cron occurrence after it.

For cron events, `mpSkip` skips occurrences at least one second late,
`mpFireOnceNow` fires once, and `mpCatchUpAll` processes all missed occurrences,
at most `DefaultMisfireCatchUpLimit` per pass. The default limit is 1 and
there is no total catch-up cap. Dense plans after long downtime may need a larger
limit or `mpFireOnceNow`. Interval events use their usual misfire rules.
Fixed-rate resumes at the checkpoint plus one interval, or at the first local
instant at or after `ValidFrom` when that instant is later. Fixed-delay uses the
last settled completion plus one interval, with the same `ValidFrom` alignment.
A future checkpoint's candidate deadline is clamped to one interval ahead of
the current clock before applying the `ValidFrom` floor. A difference below
1 ms stays within the clock-skew allowance and keeps the saved deadline.

In persisted state, `Enabled` means "should still run". Automatic disabling from
plan exhaustion, `ValidTo`, or an execution limit is saved as `True` while tickets
remain unsettled. An explicit `Stop` or `Enabled := False` is always saved as
`False`. Once the tickets settle, an exhausted event saves `False` again.
Disabled events retain their saved execution count, last execution and checkpoint.
The saved execution count covers the settled prefix: executions still behind
an unsettled ticket are excluded, including later callbacks that finished out of
order. Replay can therefore repeat counted but unfinished work while execution
limits and validity bounds continue to apply.

**Clock corrections during a save.** Each `SaveScheduleState` call captures one clock pair for every event, reading
MONO0, UTC1, UTC2 and MONO2. It validates the UTC change against elapsed
monotonic time, then projects unfinished interval deadlines with UTC1/MONO2.
For an interval, a discrepancy of 1 ms or more uses the
conservative projection for that deadline or unfinished ticket. Clock changes
and long sampling delays can therefore cause replay on a different phase.
The saved checkpoint is at most the earliest unfinished due minus one interval;
cron checkpoints stay at least 1 ms before each unfinished UTC occurrence.
The stored checkpoint can move backwards and replay completed work.
Saved interval `NextSchedule` uses that same pair, including legacy records with
no checkpoint. `LastExecution` retains its recorded history without another clock
read. Rejected captures bypass the live interval getters and use the shared fallback.

The detectable correction window is between UTC1 and UTC2. Any correction after
the UTC2 read is outside that guarantee, including between UTC2 and MONO2,
between events being serialized, and after persistence. Interval restore
translates the saved UTC deadline to the restart monotonic clock and clamps a
future deadline to one interval; a rollback after UTC2 can therefore miss
interval occurrences after restart. Cron occurrences retain their UTC identity.

After eight rejected clock samples, the whole save uses absent checkpoints and
conservative legacy deadlines. If a coherent sample has no positive safe
checkpoint, the store receives 0 and the earliest unfinished saved deadline.
These fallbacks can replay additional work.

### Shared jobs across processes (one host)

Set a cron event's `Scope` to `esShared` to coordinate its scheduled runs with
other processes on the same host. At most one process holds the coordinated
claim for a key at a time. The default `esInstance` runs the event
independently in each scheduler.

```delphi
uses maxCron, maxCron.Coordination.FileLock;

procedure ConfigureNightlyReport(const aCron: TmaxCron; const aLockFolder: string;
  const aCallback: TmaxCronNotifyProc);
var
  lEvent: IMaxCronEvent;
begin
  aCron.RunCoordinator := TmaxCronFileRunCoordinator.Create(aLockFolder);
  aCron.OnCoordinationError :=
    procedure(const aEvent: IMaxCronEvent; const aFailure: TmaxCronCoordinationFailure;
      const aScheduledUtc: TDateTime; const aErrorText: string)
    begin
      WriteLn(aEvent.Name, ' ', Ord(aFailure), ' ', aScheduledUtc:0:8, ' ', aErrorText);
    end;
  lEvent := aCron.Add('nightly-report', '0 2 * * *', aCallback);
  lEvent.TimeZoneId := 'UTC';
  lEvent.Scope := esShared;
  lEvent.Run;
end;
```

In every participating process, use the same event name (the case-sensitive
key), cron plan, time zone, crash policy and absolute lock folder path.
Different plans under the same name can suppress each other's runs. Mixing
crash policies for a key is a configuration error that maxCron leaves to the
application to prevent. Shared scope is available for cron events only.

Use a short path on a local file system, such as
`C:\ProgramData\MyApp\cron-locks` on Windows or `/var/lib/myapp/cron-locks`
on Linux. Network shares, NFS, SMB and WSL-mounted Windows drives are
unsupported. The coordinator creates the folder if needed and keeps a
`.lock` file with a diagnostic PID, a `.state` file and a temporary
`.state.tmp` name per key. It leaves the folder and committed files in place.
Keep them intact while any participating process runs. Set folder permissions
so every participating account can read and write it.
On Windows, if another process maps `.state.tmp`, the coordinator attempts
to recreate the temporary file under the key lock. The committed `.state`
stays intact until a flushed replacement is published.

A process that loses the claim skips the occurrence silently. It adds no
execution and fires no failure or dead-letter hook. `LastExecution` and
`NextSchedule` describe the local scheduler. `ExecutionLimit` applies per
process. A fire that finds the key held is skipped, including when a run
holds the key past the next due time. Releasing the key does not replay a
skipped fire. `omSerialize` can still queue work in the holder's own scheduler.

A paused event does not claim runs. `Resume` skips the instants missed during
the pause. `RunNow` runs locally, without claiming a key or recording shared
state. `GetUpcomingRuns` and `GetRunsBetween` preview the schedule without
checking coordination.

With `cpRerun` (the default), a process that finds an unfinished run can
rerun it before its own next run, at startup, or during a recovery check
about every 30 seconds. A schedule that expires while shared can still recover
its final occurrence. After expiry, leaving shared scope ends that eligibility
until the event is activated again in shared scope. Exclusion edits that leave
the schedule disabled do not grant eligibility. Pause, Stop, setting
`Enabled := False`, and Delete suppress recovery. `TryGetCurrentCronRun` reports
the original instant. `cpSkip` marks the unfinished run as settled and skips its
callback. Startup,
periodic and off-target recoveries use neither `ExecutionLimit` nor
`NumOfExecutionsPerformed`. A scheduled ticket that claims its own instant
counts normally. Retries stay inside the claim. A holder that hangs keeps
the key until it releases the lock or its process ends. A completion write
that fails can cause a rerun, so make the callback safe to repeat.

`OnCoordinationError` reports `cfStateCorrupt` when it detects invalid state,
before attempting to reset it. If the reset write fails, `cfClaimFailed`
follows for the same instant, the state bytes remain unchanged, and the callback
is skipped. Other claim errors also report `cfClaimFailed` and skip the run in
that process. A recovery probe that fails before identifying an occurrence
reports a scheduled instant of zero. `cfCompletionNotRecorded` means the
callback finished but the coordinator could not record completion. The hook
runs on the thread doing the coordination work, including the scheduler's
tick thread for recovery probes. Claim and completion writes run on the
execution thread, which is the main thread with `imMainThread`. A normal run
writes and flushes state at both start and completion.

Schedule stores should persist `TMaxCronPersistedEvent.Scope` and
`CrashPolicy`. Configure `RunCoordinator` before restoring an enabled shared
event. Restoration raises if it needs a coordinator and none is set.

The file coordinator supports a single host. Several hosts and mixed
operating systems are up to the application, which can supply an
`IMaxCronRunCoordinator` implementation. The file coordinator has no
heartbeats or lease expiry.

For a custom coordinator, make `TryLock` thread-safe and nonblocking. It
returns an exclusive lock for the key, returns `nil` for a held key, and
raises on error. Keep the key locked until the last lock reference is
released. Under that lock, `ReadState` distinguishes missing, valid and
corrupt state and raises on I/O failure. `WriteState` replaces state
all-or-nothing or raises with the previous state intact. Store UTC
microseconds since 1899-12-30, with zero meaning no instant and completed
never later than started.

The scheduler releases a replaced coordinator outside its internal locks.
Replacement still waits for recovery commits already in progress.

The scheduler's internal `ICronRecoveryGate` admits a recovery write under
the key lock after `ReadState`. A declined admission leaves the unfinished
run untouched. The scheduler rechecks eligibility after the write. If Pause,
Delete, replacement restore or coordinator replacement invalidates the event
during a `cpRerun` write, the scheduler suppresses the callback and leaves the
occurrence unfinished for a later recovery check. `TryLock`, `ReadState` and
`WriteState` must return without calling scheduler APIs, synchronizing with
the main thread or waiting for callbacks. Pause, Stop, disabling the event,
changing its shared settings, Delete, Clear, replacement restore and
coordinator replacement wait for in-flight recovery writes across the scheduler.
Stopping or changing one event can wait for another event's recovery write.
Shutdown can also wait for a coordinator write, including `spForce` and `spCancel`
with a zero timeout. The coordinator call itself has no scheduler timeout.
A write that never returns can block these operations.

## Timers and precision

### Timer backend selection

By default `TmaxCron` uses `ctAuto`:

- If created on the VCL main thread: uses `TTimer` (`ctVcl`)
- Otherwise: uses the threaded portable timer (`ctPortable`)

```delphi
CronScheduler := TmaxCron.Create(ctAuto);
// or force one:
CronScheduler := TmaxCron.Create(ctVcl);
CronScheduler := TmaxCron.Create(ctPortable);
```

`ctVcl` must be created on the VCL main thread; creating it on a worker thread raises an exception.

### Cron timer precision

Each scheduler owns one timing thread. Cron passes run once per wall-clock second,
aligned just after the second boundary, using a precise local wall clock on Windows.
`LastExecution` and `NextSchedule` retain their scheduled wall-clock values.
Cron dispatch interprets these `TDateTime` carriers at the nearest millisecond,
with ties to even. The precise clock stays in integer microseconds through due
and misfire decisions; a pass less than one second late fires under `mpSkip`,
including 999.6-999.999 ms late. Run/reset and late-pass searches use the whole
second containing the precise instant, so a pass just before an occurrence
does not skip it. The `TCronInstantUs` type and `CronDateTimeToMs`,
`CronDateTimeToInstantUs`, `CronMsToDateTime`, `CronSecondToDateTime`,
`CronInstantFloorSecond`, `CronInstantUsToDateTime`, `CronFloorDiv` and
`CronCeilDiv` helpers are available from `maxCron.Plan` and `maxCron`.
`CronInstantUsToDateTime` floors to milliseconds for display or persistence.
`ctPortable` delivers ticks on the timing thread; `ctVcl` posts coalesced ticks to
the main thread through `TThread.ForceQueue` and requires a message pump. Main-thread
load and callback dispatch add latency. The default callback mode is `imMainThread`;
a console application must pump queued work or select `imTTask`/`imThread`.

On Windows, `MAXCRON_TIMER_RESOLUTION` is read when creating the scheduler: `high` (default)
uses a high-resolution waitable timer, `period` requests 1 ms timer resolution only
for the final 20 ms of each wait, and `default` uses the system wait resolution.
If a high-resolution timer is unavailable, maxCron falls back to `period`.
`ActiveTimerResolution` reports `trHighResolution`, `trTimerPeriod`, or
`trSystemDefault`. Timer-period requests can affect the whole system on older
Windows versions. Every wait is bounded to one second so clock jumps are noticed.
Power throttling, battery operation, and background/minimized process policies may
coarsen waits; the published measurements do not cover those environments. QPC
behavior across system sleep remains platform-defined and unverified here.

## Scheduler engine selection (scan / heap / shadow / auto)

`TmaxCron` reads `MAXCRON_ENGINE` once during scheduler creation:

- `scan` (default): scans all registered events each tick.
- `heap`: keeps a min-heap of next-due schedules and processes only due candidates plus rebuilds after schedule/registry changes.
- `shadow`: diagnostic mode that computes both scan and heap due sets and raises on divergence; execution still runs through heap.
- `auto`: adaptive mode that starts in scan and switches between scan/heap using hysteresis and cooldown.

Set the engine before we create the scheduler:

```bash
export MAXCRON_ENGINE=heap
```

```cmd
set MAXCRON_ENGINE=heap
```

```bash
export MAXCRON_ENGINE=auto
```

Engine guidance:

- Use `scan` for smaller event counts or very high churn where almost every tick mutates many schedules.
- Use `heap` for high-cardinality schedules where only a small subset is due per tick.
- Use `shadow` only for CI/test verification because it intentionally does extra work each tick.
- Use `auto` when workload shape is not stable and we want runtime adaptation without hard-coding one engine.

Mode quick guide (production):

| Mode | Best fit | Caveat |
| --- | --- | --- |
| `scan` | Small/medium schedules, churn-heavy workloads, simple deterministic baseline | Work scales with total event count (`O(n)` per tick) |
| `heap` | High-cardinality sparse-due workloads where few events are due each tick | Extra maintenance/rebuild work under frequent mutations |
| `auto` | Mixed or changing workloads where we want adaptive behavior at runtime | Requires observability/tuning when workload oscillates |
| `shadow` | CI and correctness validation of scan-vs-heap parity | Intentionally slower; not for normal production runtime |

`auto` mode policy (internal):

- Enter heap trial when event-count EMA is high, due-density EMA stays low, and mutation/dirty EMA stays low.
- In strongly sparse/high-cardinality low-churn phases, auto mode can fast-promote directly to heap-stable.
- Promote to heap-stable only if measured heap tick cost beats scan baseline by margin.
- Fall back to scan when due density rises, churn rises, event count drops, or heap stops showing benefit.
- Apply hold counters and cooldown to avoid scan/heap thrashing.
- Apply trial-failure re-entry backoff so repeated failed heap trials cannot immediately retrigger.
- Apply rolling switch-budget caps to hard-bound switch rate under adversarial oscillation patterns.
- Require minimum scan/heap performance samples before ratio-based promote/demote checks.
- Increase cooldown adaptively when rapid consecutive switches are detected.
- If explicit `scan`, `heap`, or `shadow` is selected, auto-controller logic is bypassed.

### Auto tuning knobs (`MAXCRON_AUTO_*`)

`auto` mode can be tuned per deployment through environment variables (read once during scheduler creation):

| Variable | Default | Meaning | Bounds |
| --- | --- | --- | --- |
| `MAXCRON_AUTO_ENTER_EVENTS` | `256` | Minimum event-count EMA to enter heap trial | clamped to `[1..1000000]` |
| `MAXCRON_AUTO_EXIT_EVENTS` | `160` | Event-count EMA at or below this exits heap | clamped to `[0..1000000]`, then normalized to `<= ENTER_EVENTS` |
| `MAXCRON_AUTO_ENTER_DUE_DENSITY` | `0.25` | Maximum due-density EMA (`due/visited`) allowed to enter heap trial | clamped to `[0.0..1.0]` |
| `MAXCRON_AUTO_EXIT_DUE_DENSITY` | `0.60` | Due-density EMA at or above this exits heap | clamped to `[0.0..1.0]`, then normalized to `>= ENTER_DUE_DENSITY` |
| `MAXCRON_AUTO_ENTER_DIRTY` | `0.15` | Max dirty/churn EMA allowed to enter heap trial | clamped to `[0.0..1.0]` |
| `MAXCRON_AUTO_EXIT_DIRTY` | `0.40` | Dirty/churn EMA at or above this exits heap | clamped to `[0.0..1.0]`, then normalized to `>= ENTER_DIRTY` |
| `MAXCRON_AUTO_ENTER_HOLD` | `3` | Consecutive enter-candidate ticks required before heap trial | clamped to `[1..1024]` |
| `MAXCRON_AUTO_EXIT_HOLD` | `3` | Consecutive exit-candidate ticks required before leaving heap-stable | clamped to `[1..1024]` |
| `MAXCRON_AUTO_TRIAL_TICKS` | `32` | Heap trial length before promote/fallback decision | clamped to `[1..4096]` |
| `MAXCRON_AUTO_COOLDOWN` | `128` | Cooldown ticks after each engine switch | clamped to `[0..8192]` |
| `MAXCRON_AUTO_TRIAL_FAIL_COOLDOWN` | `16` | Base re-entry backoff ticks after failed heap trials (applies exponentially for consecutive failures; `0` disables) | clamped to `[0..8192]` |
| `MAXCRON_AUTO_SWITCH_BUDGET_WINDOW` | `256` | Rolling window size (ticks) used for switch-rate budgeting (`0` disables) | clamped to `[0..65536]` |
| `MAXCRON_AUTO_SWITCH_BUDGET_MAX` | `12` | Maximum switches allowed inside the budget window (`0` disables) | clamped to `[0..1024]`, normalized to `<= WINDOW` |
| `MAXCRON_AUTO_SWITCH_BUDGET_COOLDOWN` | `64` | Cooldown ticks applied when switch budget is exceeded (`0` disables) | clamped to `[0..8192]` |
| `MAXCRON_AUTO_PROMOTE_RATIO` | `0.85` | Heap promotion threshold (`heap_us <= scan_us * ratio`) | clamped to `[0.25..4.0]` |
| `MAXCRON_AUTO_DEMOTE_RATIO` | `1.05` | Heap demotion threshold (`heap_us > scan_us * ratio`) | clamped to `[0.25..4.0]`, then normalized to `> PROMOTE_RATIO` |
| `MAXCRON_AUTO_DIAG_LOG_INTERVAL` | `0` | Emit periodic auto diagnostics logs every N auto ticks (`0` = disabled) | clamped to `[0..1000000]` |

Parsing rules:

- Missing variables use built-in defaults.
- Invalid numeric text is ignored for that setting (default remains active).
- Out-of-range numeric values are clamped to safe bounds.
- Invalid settings never raise startup exceptions.

### Auto mode tuning by workload archetype

- Sparse due, high cardinality, low churn: lower `ENTER_EVENTS` (for example `128-256`), keep `ENTER_DUE_DENSITY` conservative (`0.15-0.30`), and keep `TRIAL_TICKS` moderate (`16-48`) to enter heap sooner.
- Mixed workload with periodic bursts: keep defaults first, then tune `ENTER_HOLD`/`EXIT_HOLD` upward (`3-6`) if switches are too frequent.
- Dense-due bursts (many events due each tick): lower `EXIT_DUE_DENSITY` so auto mode leaves heap sooner during burst windows.
- Churn-heavy (frequent stop/run or plan edits): raise `ENTER_EVENTS`, raise `ENTER_HOLD`, and tune `TRIAL_FAIL_COOLDOWN` upward if failed heap trials retry too aggressively.
- Adversarial oscillation patterns: tighten `SWITCH_BUDGET_MAX`, shorten `SWITCH_BUDGET_WINDOW`, and raise `SWITCH_BUDGET_COOLDOWN` to enforce a hard switch-rate ceiling.

### Oscillation troubleshooting

If we observe scan/heap oscillation in logs or profiling:

- Increase hysteresis gap: lower `PROMOTE_RATIO` and/or raise `DEMOTE_RATIO`.
- Increase hold counters (`ENTER_HOLD`, `EXIT_HOLD`) so one short burst does not trigger flips.
- Increase `COOLDOWN` so post-switch settling time is longer.
- Increase `TRIAL_FAIL_COOLDOWN` so repeated failed heap trials re-enter less frequently.
- Lower `SWITCH_BUDGET_MAX` and/or raise `SWITCH_BUDGET_COOLDOWN` to clamp maximum switch frequency.
- If churn remains continuously high, pin to `scan` explicitly (`MAXCRON_ENGINE=scan`) for that deployment.

### Auto rollout checklist

1. Run baseline in explicit `scan` mode and capture tick latency/cpu.
2. Canary with `MAXCRON_ENGINE=auto` on a representative subset.
3. Verify switch behavior and callback correctness under peak + churn phases.
4. Tune `MAXCRON_AUTO_*` only when measured behavior is unstable or suboptimal.
5. Roll out broadly with the tuned values and keep `scan` override ready for quick rollback.

### Auto diagnostics snapshot API

We can query the adaptive controller state at runtime:

```delphi
var
  Diag: TMaxCronAutoDiagnostics;
begin
  if CronScheduler.TryGetAutoDiagnostics(Diag) then
    Memo1.Lines.Add(Format('%s -> %s (%s) switches=%d reason=%s',
      [Diag.ConfiguredEngine, Diag.EffectiveEngine, Diag.AutoState, Int64(Diag.SwitchCount), Diag.LastSwitchReason]));
end;
```

`TryGetAutoDiagnostics` returns `True` only when `MAXCRON_ENGINE=auto`; otherwise it returns `False`.
The snapshot includes EWMAs, sample counters, cooldown/backoff state (including trial-failure and switch-budget counters), and last switch reason for tuning/operations visibility.

### Watchdog diagnostics + metrics snapshot API

We can query scheduler watchdog counters and threshold breaches at runtime:

```delphi
var
  Watchdog: TMaxCronWatchdogDiagnostics;
begin
  if CronScheduler.TryGetWatchdogDiagnostics(Watchdog) then
    Memo1.Lines.Add(Format('lagMs=%d inFlight=%d breach=%s',
      [Watchdog.TickLagMs, Watchdog.InFlightCallbacks, BoolToStr(Watchdog.AnyThresholdBreached, True)]));
end;
```

Watchdog thresholds are configured when we create the scheduler:
- `MAXCRON_WATCHDOG_MAX_TICK_LAG_MS` (default `2500`)
- `MAXCRON_WATCHDOG_MAX_QUEUE_DEPTH` (default `1`)
- `MAXCRON_WATCHDOG_MAX_INFLIGHT` (default `128`)
- `MAXCRON_WATCHDOG_MAX_SWITCH_CHURN` (default `8`)
- `MAXCRON_WATCHDOG_SWITCH_WINDOW` (default `256` ticks)

We can also fetch a structured export-friendly snapshot:

```delphi
var
  Snapshot: TMaxCronMetricsSnapshot;
begin
  Snapshot := CronScheduler.GetMetricsSnapshot;
  Memo1.Lines.Add(Format('engine=%s effective=%s visited=%d',
    [Snapshot.ConfiguredEngine, Snapshot.EffectiveEngine, Int64(Snapshot.TickEventsVisited)]));
end;
```

`GetMetricsSnapshot` includes capture timestamp, configured/effective engine state, auto switch count, cumulative tick/rebuild counters, and embedded watchdog fields.

### Auto diagnostics periodic logging (opt-in)

For production/canary operations, we can emit periodic diagnostics without code changes:

```bash
export MAXCRON_ENGINE=auto
export MAXCRON_AUTO_DIAG_LOG_INTERVAL=10
```

`MAXCRON_AUTO_DIAG_LOG_INTERVAL` is read during scheduler creation. When it is greater than `0`, maxCron emits a diagnostics line every N auto-controller ticks via `OutputDebugString`. `0` keeps logging disabled.

## Platforms

| Platform | Compiler | Timers | Status |
| --- | --- | --- | --- |
| Windows x64/x86 | Delphi 12 and 13 | High-resolution waits | Supported |
| Windows x64 | FPC trunk 3.3.1 | High-resolution waits | Supported |
| Linux x86_64 | Delphi 12 and 13 Linux64 | Millisecond waits | Supported |
| Linux x86_64 | FPC trunk 3.3.1 | Millisecond waits | Supported |
| Linux aarch64 | FPC trunk 3.3.1 | Millisecond waits | Supported, tested under qemu-user |

`ctVcl`, `maxCronHlpDlg`, the Windows zone provider and
`MAXCRON_TIMER_RESOLUTION` are Windows-only. Other Delphi targets are untested.

### Linux setup

- Delphi needs the Linux64 SDK on Windows. Cross-compile there and run the
  binary on the Linux target.
- FPC programs must list `cthreads` first in the program's `uses` clause,
  followed by `cwstring` for Unicode conversions.
- Install `tzdata` on the Linux target for LOCAL and named zones.

### Free Pascal (FPC)

Windows x64 and Linux x86_64/aarch64 are supported with FPC trunk 3.3.1, built from
`https://gitlab.com/freepascal.org/fpc/source` main commit
`47b0238476dd4eb2d8f7ff4158626fd8cc379ebc` (2026-11-26). FPC 3.2.x lacks the
anonymous-method support required here. `maxCron.inc` rejects older versions and
targets outside Windows x64 and Linux x86_64/aarch64.

On Windows, build from source with the official FPC 3.2.2 x86_64-win64
bootstrap and its `make`. Replace `<bootstrap-compiler>` and `<fpc-root>` with
your compiler and installation paths.

```bat
make clean all install "PP=<bootstrap-compiler>" "INSTALL_PREFIX=<fpc-root>" OS_TARGET=win64 CPU_TARGET=x86_64
```

The compiler is `<fpc-root>\bin\x86_64-win64\fpc.exe`. Invoke it with the
configuration and units from the same installation.

```bat
"<fpc-root>\bin\x86_64-win64\fpc.exe" -n "@<fpc-root>\bin\x86_64-win64\fpc.cfg" "-FD<fpc-root>\bin\x86_64-win64" "-Fu<fpc-root>\units\x86_64-win64\*" "-Fu<maxCron folder>" "<your program>"
```

On Linux, use the same compiler revision with the units for your target and
follow [Linux setup](#linux-setup).

The units set `delphiunicode`, `anonymousfunctions` and `functionreferences`
through `maxCron.inc`, with real constants kept at Double precision.
Add the same library units listed under Installation,
including `maxCron.Internal.Text.pas`. MaxLogicFoundation is not needed on FPC.
Plan text stays Unicode.

On FPC, `imMaxAsync` runs on the RTL `System.Threading` pool, as does `imTTask`.
The tested FPC build has an RTL pool shutdown race that can double-free a worker
at process exit under `heaptrc`; a program using only `TTask.Run` reproduces it.
If you check leaks with `heaptrc`, expect this report from programs that use
`imMaxAsync` or `imTTask`; it comes from the RTL pool, not from maxCron.

The tested FPC trunk includes the fix for FPC issue #42105 (`474f4bbf`,
2026-11-22). maxCron's `LOCAL` is independent of `TTimeZone.Local` and uses
Windows conversion rules on Windows and maxCron's TZif resolver on Linux.

FPC exception messages are AnsiString, so characters unavailable in the Windows
code page can be replaced in messages.

On Win64, the tested FPC build can raise an internal `EListError` when you
pass a non-capturing anonymous procedure directly to `Add` or `AddInterval`.
A procedure that captures only `Self` can bind to the method-pointer overload.
To select the anonymous-method overload, assign the callback to a local
variable of type `TmaxCronNotifyProc` before calling either method.

```pascal
lCallback := procedure(aSender: IMaxCronEvent) begin HandleSchedule(aSender); end;
lEvent := lCron.Add('job', '* * * * *', lCallback);
```

## Upgrading

Rebuild consumers against the updated library. `IMaxCronEvent` gained 14
methods, a breaking change for custom implementations. Update those classes to
implement `Pause`, `Resume`, `RunNow`, `GetPaused`, `GetUpcomingRuns`,
`GetRunsBetween`, `GetScope`, `SetScope`, `GetCrashPolicy`, `SetCrashPolicy`,
`GetHolidayCalendar`, `SetHolidayCalendar`, `GetExceptPlan` and `SetExceptPlan`.

`TMaxCronPersistedEvent` has a new record layout. Update custom stores to read
and write the two pause fields, using a 64-bit integer for `PausedRemainingMs`
and defaults for older rows. Save `Scope` and `CrashPolicy`, using
`esInstance` and `cpRerun` for older rows. Also round-trip
`DetachedIntervalJournalVersion` (default `0`) and `DetachedIntervalDueUtcMs`
(default empty) for exact interval replay across schedule edits and expiry.

### From 2.3.x

- Add the new units listed under [Installation](#installation), or add the
  repository folder to the search path.
- Cron numbers are decimal only: `$A`, `0xA` and `+10` are rejected. Month and
  weekday names must be whole values or range endpoints.
- Day-of-week ranges `0-7` and stepped ranges that wrap across Sunday select
  different days than before, and `ValidFrom` is now inclusive for cron events.
  The `Changed` section of [CHANGELOG.md](CHANGELOG.md) lists every behavior change.
- Calculation types moved to `maxCron.Plan`. They keep their type identity and
  short RTTI names, but their unit-qualified RTTI names now use `maxCron.Plan`
  (for example, `TCronSchedulePlan.UnitName`). Update reflection that looks up
  the old qualified names.

### Migration from the index API

Versions before 2.3.0 exposed index-based access. Migrate as follows:

- `CronScheduler.Count` -> `Length(CronScheduler.Snapshot)`
- `CronScheduler.Events[i]` -> `CronScheduler.Snapshot[i]`
- `CronScheduler.Delete(i)` -> `CronScheduler.Delete(Event.Id)` (or `Delete(Event)` / `Delete('Name')`)
- `CronScheduler.IndexOf(Event)` -> iterate over `Snapshot` and compare `Id`

Prefer storing event handles (`IMaxCronEvent`) or immutable `Id` values in our app code, instead of relying on collection positions.

## Development

Building, testing and benchmarking maxCron itself is described in [DEVELOPMENT.md](DEVELOPMENT.md).
Release notes are in [CHANGELOG.md](CHANGELOG.md).
