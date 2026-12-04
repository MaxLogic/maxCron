program maxCronTimingChecks;

{$APPTYPE CONSOLE}

{$IFNDEF MAXCRON_REALTIME_TIMING}
  {$MESSAGE ERROR 'Build with MAXCRON_TESTS and MAXCRON_REALTIME_TIMING'}
{$ENDIF}

uses
  System.SysUtils,
  DUnitX.FilterBuilder, DUnitX.Loggers.Console, DUnitX.TestFramework,
  maxCron in '..\maxCron.pas',
  maxCron.Internal.DeadlineQueue in '..\maxCron.Internal.DeadlineQueue.pas',
  maxCron.Internal.Platform in '..\maxCron.Internal.Platform.pas',
  maxCron.Internal.Text in '..\maxCron.Internal.Text.pas',
  maxCron.Internal.TimeZone in '..\maxCron.Internal.TimeZone.pas',
  maxCron.Internal.TZif in '..\maxCron.Internal.TZif.pas',
  maxCron.Plan in '..\maxCron.Plan.pas',
  maxCron.Plan.Language in '..\maxCron.Plan.Language.pas',
  maxCron.Store.Json in '..\maxCron.Store.Json.pas',
  TestChildMain in 'unit\TestChildMain.pas',
  TestChildProcess in 'unit\TestChildProcess.pas',
  TestDeadlineTimer in 'unit\TestDeadlineTimer.pas',
  TestDeadlineTimerStress in 'unit\TestDeadlineTimerStress.pas',
  TestEnvironment in 'unit\TestEnvironment.pas',
  TestIntervalTiming in 'unit\TestIntervalTiming.pas',
  TestRestartCatchUp in 'unit\TestRestartCatchUp.pas',
  TestVirtualTimer in 'unit\TestVirtualTimer.pas',
  TestZoneFakes in 'unit\TestZoneFakes.pas';

const
  cModes: array[0..2] of string = ('high', 'period', 'default');
var
  lMode: string;
  lRunner: ITestRunner;
  lResults: IRunResults;
begin
  ReportMemoryLeaksOnShutdown := True;
  TDUnitX.RegisterTestFixture(TTestDeadlineTimer);
  TDUnitX.RegisterTestFixture(TTestDeadlineTimerStress);
  TDUnitX.RegisterTestFixture(TTestIntervalTiming);
  for lMode in cModes do
  begin
    TDUnitX.Options.Run.Add('TestDeadlineTimer.TTestDeadlineTimer.CronAlignment.' + lMode);
    TDUnitX.Options.Run.Add('TestIntervalTiming.TTestIntervalTiming.Accuracy.' + lMode);
  end;
  TDUnitX.Options.Run.Add('TestIntervalTiming.TTestIntervalTiming.TenSecondPooledThread');
  TDUnitX.Options.Run.Add('TestIntervalTiming.TTestIntervalTiming.FixedDelaySpacingAndOverlap');
  TDUnitX.Options.Run.Add('TestDeadlineTimerStress.TTestDeadlineTimerStress.IntervalLifetimeRealTime');
  TDUnitX.Filter := TDUnitXFilterBuilder.BuildFilter(TDUnitX.Options);
  lRunner := TDUnitX.CreateRunner;
  lRunner.UseRTTI := False;
  lRunner.AddLogger(TDUnitXConsoleLogger.Create(True));
  lResults := lRunner.Execute;
  if not lResults.AllPassed or (lResults.PassCount <> 2 * Length(cModes) + 3) or
    (lResults.IgnoredCount <> 0) or (lResults.MemoryLeakCount <> 0) then
    ExitCode := 1;
end.
