# Occurrence lifecycle differential tests

Run from the checkout with PowerShell 7 and an initialized MaxLogicFoundation
submodule. Delphi 12 Win32, Delphi 12 Win64 and FPC Win64 are the defaults.

```powershell
pwsh -NoProfile -File tests/differential/Run-OccurrenceDifferential.ps1 -Base c8c4484
```

The runner archives the reference and compiles the same harness against the
archive and the current checkout. It prints the output roots and the first
differing operation with its seed and complete scenario. Pass
`-ReferenceOnly -Repeat` to verify separate exports and repeatability.
Use `-Platform Win64 -SeedFrom 123 -Count 1` to replay a seed or
`-Profile long` for 50,000 generated scenarios. Set `-RunRoot` and
`-BuildRoot` to override the external artifact roots.

The default profile runs H1â€“H11 and seeds 1â€“3,000. Comparison requires a
complete final trace summary for the requested seed range. The trace records
armed callback exceptions, dead-letter deliveries, and each event's overlap
mode. The script prints oracle findings when a detached-only journal prediction differs from callback
delivery after a tick and pump. The hook observes the saved rows and the
continuing live scheduler's callbacks; it does not run a separate restart.

The journal lists occurrences in settle-ring sequence (`CollectDetachedIntervalDueUtcMsLocked`).
For `omAllowOverlap` with `imMainThread`, a main-thread tick dispatches new
selected work inline (`DispatchScheduledCallbacks`, `cesClaimed`, `ExecuteOnce`),
while earlier worker-tick callbacks await `TCronExecution.PublishQueued`'s
`ForceQueue` work to be drained by `Pump`. The expected live delivery order
is the journal suffix of the number of inline callbacks, then its queued
prefix, with settle order preserved within both groups. This rule explains
seeds 5805 and 26442. Other complete observations use journal order directly.
All comparisons preserve timestamp multiplicity and require exact ordered
agreement, including within each delivery phase.

A dispatch-start failure actually injected after the observed save, or an
armed callback that explicitly disables the observed event or replaces its
plan after that save, can invalidate the journal prediction. The oracle
marks such observations inconclusive. A failure consumed before the save,
an unused arm, or a same-plan assignment does not exclude a check. Pending,
replaced, and rolled-back admissions have no per-ticket test export at the
base, so observations interrupted by another operation are also inconclusive.

Scenarios use `imMainThread` only. Background invoke modes and shared scope
are covered by the scheduler's other fixtures.

Run `-Platform Win64 -Mutant All` to qualify the ten scratch mutants.
The suite passes when M1â€“M8 and M10 differ and M9 is identical. A single
`-Mutant M1` run exits nonzero on the first difference. The mutant runner
requires each old substring to match exactly once.

Run `Invoke-Pester tests/differential/OccurrenceDifferential.Tests.ps1` for the
comparison regressions. To also check the historical callback trace, pass a
generated reference trace to the Pester container's `Trace` parameter.
Pass a long-profile trace as `OracleTrace` to check the two delivery-order
seeds and the before/after-save interruption regressions.
