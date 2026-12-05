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
  lTracePath := Argument('--trace', '');
  if (lFirst < 1) or (lCount < 1) or (lFirst > High(Int64) - lCount) or (lTracePath = '') then
    raise Exception.Create('Expected a positive seed range and --trace <path>');
  Writeln('Profile ', lProfile, ', seeds ', lFirst, '..', lFirst + lCount - 1);
  lTrace := TFileStream.Create(lTracePath, fmCreate);
  try
    for lSeed := lFirst to lFirst + lCount - 1 do
      TraceScenario(lTrace, IntToStr(lSeed), GenerateScenario(UInt64(lSeed)));
  finally
    lTrace.Free;
  end;
  Writeln('PASS ', lCount, ' generated scenarios');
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
