unit OccurrenceDiffScenarios;

{$I maxCron.inc}
{$Q-}

interface

uses
  SysUtils,
  maxCron;

const
  cHistoricalCount = 11;
  cHistoricalPeriodUs = 200000;

type
  TOperationKind = (TickMain, TickWorker, Pump, RunNow, Pause, Resume, Save, Restore,
    SetEnabled, StopEvent, RunEvent, Edit, ArmCallback, SaveAtSelection, SaveBeforeExecution,
    SaveDuringEligibilityEval, StartFailure, RemoveEvent, SeedJournal);

  TEditKind = (edOverlap, edValidFrom, edValidTo, edPlan, edMisfire);
  TCallbackBehavior = (cbNormal, cbRaise, cbRunNow, cbPause, cbDisable, cbValidTo,
    cbOverlap, cbPlan, cbSave);

  TOperation = record
    Kind: TOperationKind;
    EventIndex: Integer;
    Value: Int64;
    Detail: Integer;
    function Describe: string;
  end;

  TEventSpec = record
    Plan: string;
    Overlap: TmaxCronOverlapMode;
    Misfire: TmaxCronMisfirePolicy;
    ValidFromOffsetUs, ValidToOffsetUs: Int64;
    WithoutCallback: Boolean;
  end;

  TScenario = record
    Events: TArray<TEventSpec>;
    Operations: TArray<TOperation>;
  end;

function GenerateScenario(const aSeed: UInt64): TScenario;
function HistoricalScenario(const aCase: Integer): TScenario;
function IntervalPlan(const aMs, aLimit: Integer; const aFixedDelay: Boolean): string;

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
  Result := string(GetEnumName(TypeInfo(TOperationKind), Ord(Kind))) + '(' +
    IntToStr(EventIndex) + ',' + IntToStr(Value) + ',' + IntToStr(Detail) + ')';
end;

function IntervalPlan(const aMs, aLimit: Integer; const aFixedDelay: Boolean): string;
begin
  Result := '@every ' + IntToStr(aMs) + 'ms';
  if aFixedDelay then
    Result := Result + ' fixed-delay';
  if aLimit > 0 then
    Result := Result + ' limit ' + IntToStr(aLimit);
end;

function GenerateScenario(const aSeed: UInt64): TScenario;
const
  cIntervals: array[0..2] of Integer = (200, 500, 1000);
  cWeights: array[TOperationKind] of Integer =
    (20, 15, 15, 6, 4, 4, 6, 3, 4, 2, 2, 6, 6, 4, 2, 1, 2, 1, 0);
  cTotalWeight = 103;
var
  lRandom: TXorshift64Star;
  lPeriods: array[0..2] of Int64;
  lTicket, lMs, lLimit, i: Integer;
  lKind: TOperationKind;
  lInterval: Int64;
  lOp: TOperation;
begin
  Result := Default(TScenario);
  lRandom.State := aSeed;
  SetLength(Result.Events, 1 + lRandom.Choose(3));
  for i := 0 to High(Result.Events) do
  begin
    lMs := cIntervals[lRandom.Choose(3)];
    lPeriods[i] := Int64(lMs) * 1000;
    lLimit := 0;
    if lRandom.Choose(2) = 0 then
      lLimit := 1 + lRandom.Choose(6);
    Result.Events[i].Plan := IntervalPlan(lMs, lLimit, lRandom.Choose(2) = 0);
    if lRandom.Choose(4) = 0 then
    begin
      Result.Events[i].Plan := '* * * * * * * 0';
      lPeriods[i] := cCronUsPerSecond;
    end;
    Result.Events[i].Overlap := TmaxCronOverlapMode(lRandom.Choose(4));
    Result.Events[i].Misfire := TmaxCronMisfirePolicy(lRandom.Choose(4));
    if lRandom.Choose(3) = 0 then
      Result.Events[i].ValidFromOffsetUs := lPeriods[i] * (1 + lRandom.Choose(3));
    if lRandom.Choose(3) = 0 then
      Result.Events[i].ValidToOffsetUs := lPeriods[i] * (4 + lRandom.Choose(10));
    Result.Events[i].WithoutCallback := lRandom.Choose(6) = 0;
  end;
  SetLength(Result.Operations, 10 + lRandom.Choose(31));
  for i := 0 to High(Result.Operations) do
  begin
    lTicket := lRandom.Choose(cTotalWeight);
    for lKind := Low(TOperationKind) to High(TOperationKind) do
    begin
      Dec(lTicket, cWeights[lKind]);
      if lTicket < 0 then
        Break;
    end;
    lOp := Default(TOperation);
    lOp.Kind := lKind;
    lOp.EventIndex := lRandom.Choose(Length(Result.Events));
    lInterval := lPeriods[lOp.EventIndex];
    case lKind of
      TickMain, TickWorker:
        case lRandom.Choose(6) of
          0: lOp.Value := 0;
          1: lOp.Value := 1000;
          2: lOp.Value := lInterval div 2;
          3: lOp.Value := lInterval;
          4: lOp.Value := 3 * lInterval;
          5: lOp.Value := 10 * lInterval;
        end;
      SetEnabled: lOp.Value := lRandom.Choose(2);
      Edit:
        begin
          lOp.Detail := lRandom.Choose(Ord(High(TEditKind)) + 1);
          case TEditKind(lOp.Detail) of
            edOverlap, edMisfire: lOp.Value := lRandom.Choose(4);
            edValidFrom, edValidTo: lOp.Value := Int64(Integer(lRandom.Choose(8)) - 3) * lInterval;
            edPlan: lOp.Value := lRandom.Choose(7);
          end;
        end;
      ArmCallback:
        begin
          lOp.Detail := lRandom.Choose(Ord(High(TCallbackBehavior)) + 1);
          lOp.Value := 1 + lRandom.Choose(3);
        end;
      SaveDuringEligibilityEval: lOp.Value := (1 + lRandom.Choose(4)) * lInterval;
    else
      // Only the operations above need a generated argument.
    end;
    Result.Operations[i] := lOp;
  end;
end;

function Op(const aKind: TOperationKind; const aValue: Int64 = 0;
  const aDetail: Integer = 0): TOperation;
begin
  Result.Kind := aKind;
  Result.EventIndex := 0;
  Result.Value := aValue;
  Result.Detail := aDetail;
end;

function HistoricalScenario(const aCase: Integer): TScenario;
const
  cI = cHistoricalPeriodUs;
var
  lSpec, lNoCallback: TEventSpec;
  i: Integer;
begin
  Result := Default(TScenario);
  lSpec := Default(TEventSpec);
  lSpec.Plan := IntervalPlan(cI div 1000, 0, False);
  lSpec.Misfire := mpDefault;
  lSpec.Overlap := omSerialize;
  case aCase of
    1:
      begin
        lSpec.Plan := IntervalPlan(cI div 1000, 15, False);
        lSpec.ValidToOffsetUs := 16 * cI;
        Result.Operations := [Op(TickWorker, 8 * cI), Op(Edit, Ord(omSerializeCoalesce), Ord(edOverlap)),
          Op(SaveBeforeExecution), Op(TickMain, 9 * cI), Op(Pump), Op(Save)];
      end;
    2:
      Result.Operations := [Op(TickWorker, cI), Op(RunNow), Op(Save), Op(Pump), Op(Save)];
    3:
      begin
        lSpec.Overlap := omSkipIfRunning;
        SetLength(Result.Operations, 20);
        Result.Operations[0] := Op(TickWorker, cI);
        for i := 1 to 16 do
          Result.Operations[i] := Op(TickMain, cI);
        Result.Operations[17] := Op(Save);
        Result.Operations[18] := Op(Pump);
        Result.Operations[19] := Op(Save);
      end;
    4:
      begin
        lSpec.ValidToOffsetUs := 4 * cI;
        Result.Operations := [Op(TickWorker, 5 * cI), Op(Save), Op(Restore), Op(StartFailure),
          Op(TickMain), Op(TickWorker), Op(Pump), Op(Save)];
      end;
    5:
      begin
        lSpec.Plan := IntervalPlan(cI div 1000, 0, True);
        lSpec.ValidFromOffsetUs := cI;
        lSpec.ValidToOffsetUs := 8 * cI;
        Result.Operations := [Op(TickWorker, 3 * cI), Op(SaveDuringEligibilityEval, 3 * cI),
          Op(Save), Op(Pump), Op(TickMain, 3 * cI), Op(Save)];
      end;
    6:
      begin
        // O4: one revoked serialized head and one inline expiry slot after selection.
        lSpec.ValidToOffsetUs := cI;
        Result.Operations := [Op(SeedJournal, 1), Op(Restore), Op(TickWorker),
          Op(Edit, Ord(omSkipIfRunning), Ord(edOverlap)), Op(SetEnabled, 1),
          Op(SaveAtSelection), Op(TickMain, 2 * cI), Op(Pump), Op(Save)];
      end;
    7:
      begin
        lSpec.Plan := IntervalPlan(cI div 1000, 2, False);
        lSpec.Misfire := mpSkip;
        lSpec.Overlap := omSkipIfRunning;
        Result.Operations := [Op(TickMain, 2 * cI + 1000), Op(RunNow), Op(Pause),
          Op(TickWorker, 3 * cI), Op(Resume), Op(TickMain, cI), Op(Pump), Op(Save)];
      end;
    8:
      begin
        lSpec.Overlap := omSkipIfRunning;
        Result.Operations := [Op(SeedJournal, 3), Op(Restore), Op(TickWorker),
          Op(SetEnabled), Op(SetEnabled, 1), Op(TickMain, cI), Op(Pump), Op(Save)];
      end;
    9:
      begin
        // M2: the live inline head completes before the next row of its batch.
        lSpec.Overlap := omSkipIfRunning;
        lSpec.ValidToOffsetUs := 3 * cI;
        Result.Operations := [Op(ArmCallback, 1, Ord(cbSave)), Op(TickMain, 4 * cI), Op(Save)];
      end;
    10:
      begin
        // M7: an already delivered detached row must stop occupying execution budget.
        lSpec.Plan := IntervalPlan(cI div 1000, 2, False);
        Result.Operations := [Op(SeedJournal, 1), Op(Restore), Op(TickWorker), Op(Pump),
          Op(TickMain, cI), Op(Save)];
      end;
    11:
      Result.Operations := [Op(ArmCallback, 1, Ord(cbOverlap)), Op(TickMain, cI),
        Op(ArmCallback, 1, Ord(cbRaise)), Op(TickMain, cI), Op(Save)];
  else
    raise EArgumentOutOfRangeException.Create('Unknown historical case');
  end;
  Result.Events := [lSpec];
  if aCase = 7 then
  begin
    lNoCallback := lSpec;
    lNoCallback.Plan := IntervalPlan(cI div 1000, 0, True);
    lNoCallback.WithoutCallback := True;
    Result.Events := [lSpec, lNoCallback];
  end;
end;

end.
