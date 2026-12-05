program OccurrenceDifferential;

{$I maxCron.inc}
{$IFNDEF FPC}{$APPTYPE CONSOLE}{$ENDIF}

uses
  Classes, SysUtils,
  OccurrenceDiffDriver, OccurrenceDiffScenarios;

function Argument(const aName, aDefault: string): string;
var
  i: Integer;
begin
  for i := 1 to ParamCount - 1 do
    if ParamStr(i) = aName then
      Exit(ParamStr(i + 1));
  Result := aDefault;
end;

procedure Run;
var
  lProfile, lTracePath: string;
  lSeed, lFirst, lCount: Int64;
  i: Integer;
  lTrace: TFileStream;
begin
  lProfile := Argument('--profile', 'default');
  if lProfile = 'default' then
    lCount := 3000
  else if lProfile = 'long' then
    lCount := 50000
  else
    raise Exception.Create('Unknown profile ' + lProfile);
  lFirst := StrToInt64(Argument('--seed-from', '1'));
  lCount := StrToInt64(Argument('--count', IntToStr(lCount)));
  if Argument('--check-pump-bound', '') <> '' then
  begin
    CheckPumpBound(Argument('--check-pump-bound', ''));
    raise Exception.Create('Pump bound self-check unexpectedly returned');
  end;
  lTracePath := Argument('--trace', '');
  if (lFirst < 1) or (lCount < 1) or (lFirst > High(Int64) - lCount) or (lTracePath = '') then
    raise Exception.Create('Expected a positive seed range and --trace <path>');
  Writeln('Profile ', lProfile, ', seeds ', lFirst, '..', lFirst + lCount - 1);
  TFileStream.Create(lTracePath, fmCreate).Free;
  lTrace := TFileStream.Create(lTracePath, fmOpenWrite or fmShareDenyWrite);
  try
    for i := 1 to cHistoricalCount do
      TraceScenario(lTrace, 'H' + IntToStr(i), HistoricalScenario(i));
    for lSeed := lFirst to lFirst + lCount - 1 do
      TraceScenario(lTrace, IntToStr(lSeed), GenerateScenario(UInt64(lSeed)));
    TraceLine(lTrace, 'PASS|seeds=' + IntToStr(lFirst) + '..' + IntToStr(lFirst + lCount - 1) +
      '|generated=' + IntToStr(lCount));
  finally
    lTrace.Free;
  end;
  Writeln('PASS ', cHistoricalCount, ' historical and ', lCount, ' generated scenarios');
end;

begin
  try
    Run;
  except
    on E: Exception do
    begin
      Writeln(ErrOutput, E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
