unit OccurrenceDiffScenarios;

{$I maxCron.inc}
{$Q-}

interface

uses
  SysUtils,
  maxCron;

type
  TOperationKind = (TickMain, TickWorker, Pump, RunNow, Pause, Resume, Save, Restore);
  TOperation = record
    Kind: TOperationKind;
    EventIndex: Integer;
    Value: Int64;
    function Describe: string;
  end;

  TEventSpec = record
    Plan: string;
    Overlap: TmaxCronOverlapMode;
    Misfire: TmaxCronMisfirePolicy;
  end;

  TScenario = record
    Events: TArray<TEventSpec>;
    Operations: TArray<TOperation>;
  end;

function GenerateScenario(const aSeed: UInt64): TScenario;

implementation

uses
  TypInfo;

type
  TXorshift64Star = record
    State: UInt64;
    function Choose(const aBound: Cardinal): Cardinal;
  end;

function TXorshift64Star.Choose(const aBound: Cardinal): Cardinal;
begin
  State := State xor (State shr 12);
  State := State xor (State shl 25);
  State := State xor (State shr 27);
  Result := (State * UInt64(2685821657736338717)) mod aBound;
end;

function TOperation.Describe: string;
begin
  Result := string(GetEnumName(TypeInfo(TOperationKind), Ord(Kind))) +
    '(' + IntToStr(EventIndex) + ',' + IntToStr(Value) + ')';
end;

function GenerateScenario(const aSeed: UInt64): TScenario;
const
  cIntervals: array[0..2] of Integer = (200, 500, 1000);
  cWeights: array[TOperationKind] of Integer = (20, 15, 15, 6, 4, 4, 6, 3);
var
  lRandom: TXorshift64Star;
  lPeriods: array[0..2] of Int64;
  lTicket, lMs, i: Integer;
  lKind: TOperationKind;
  lInterval: Int64;
begin
  Result := Default(TScenario);
  lRandom.State := aSeed;
  SetLength(Result.Events, 1 + lRandom.Choose(3));
  for i := 0 to High(Result.Events) do
  begin
    lMs := cIntervals[lRandom.Choose(3)];
    lPeriods[i] := Int64(lMs) * 1000;
    Result.Events[i].Plan := '@every ' + IntToStr(lMs) + 'ms';
    if lRandom.Choose(2) = 0 then
      Result.Events[i].Plan := Result.Events[i].Plan + ' fixed-delay';
    if lRandom.Choose(2) = 0 then
      Result.Events[i].Plan := Result.Events[i].Plan + ' limit ' +
        IntToStr(1 + lRandom.Choose(6));
    if lRandom.Choose(4) = 0 then
    begin
      Result.Events[i].Plan := '* * * * * * * 0';
      lPeriods[i] := cCronUsPerSecond;
    end;
    Result.Events[i].Overlap := TmaxCronOverlapMode(lRandom.Choose(4));
    Result.Events[i].Misfire := TmaxCronMisfirePolicy(lRandom.Choose(4));
  end;
  SetLength(Result.Operations, 10 + lRandom.Choose(31));
  for i := 0 to High(Result.Operations) do
  begin
    lTicket := lRandom.Choose(73);
    for lKind := Low(TOperationKind) to High(TOperationKind) do
    begin
      Dec(lTicket, cWeights[lKind]);
      if lTicket < 0 then
        Break;
    end;
    Result.Operations[i].Kind := lKind;
    Result.Operations[i].EventIndex := lRandom.Choose(Length(Result.Events));
    if lKind in [TickMain, TickWorker] then
    begin
      lInterval := lPeriods[Result.Operations[i].EventIndex];
      case lRandom.Choose(6) of
        0: Result.Operations[i].Value := 0;
        1: Result.Operations[i].Value := 1000;
        2: Result.Operations[i].Value := lInterval div 2;
        3: Result.Operations[i].Value := lInterval;
        4: Result.Operations[i].Value := 3 * lInterval;
        5: Result.Operations[i].Value := 10 * lInterval;
      end;
    end;
  end;
end;

end.
