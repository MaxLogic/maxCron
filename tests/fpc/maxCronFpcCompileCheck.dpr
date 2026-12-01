program maxCronFpcCompileCheck;
{$I maxCron.inc}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  maxCron in '..\..\maxCron.pas',
  maxCron.Coordination in '..\..\maxCron.Coordination.pas',
  maxCron.Holidays in '..\..\maxCron.Holidays.pas',
  maxCron.Internal.DeadlineQueue in '..\..\maxCron.Internal.DeadlineQueue.pas',
  maxCron.Internal.Platform in '..\..\maxCron.Internal.Platform.pas',
  maxCron.Internal.Text in '..\..\maxCron.Internal.Text.pas',
  maxCron.Internal.TimeZone in '..\..\maxCron.Internal.TimeZone.pas',
  maxCron.Internal.TZif in '..\..\maxCron.Internal.TZif.pas',
  maxCron.Plan in '..\..\maxCron.Plan.pas',
  maxCron.Plan.Language in '..\..\maxCron.Plan.Language.pas',
  maxCron.Store.Json in '..\..\maxCron.Store.Json.pas';

begin
  WriteLn('maxCron FPC compile check');
end.
