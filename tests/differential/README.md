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

The default profile runs H1–H11 and seeds 1–3,000. Comparison requires a
complete final trace summary for the requested seed range. The trace records
armed callback exceptions, dead-letter deliveries, and each event's overlap
mode. The script prints oracle findings when a detached-only journal prediction differs from callback
delivery after a tick and pump. The hook can see the saved rows and completed
callbacks. Pending, replaced, and rolled-back admissions have no per-ticket
test export at the base, so the trace marks interrupted checks inconclusive.

Scenarios use `imMainThread` only. Background invoke modes and shared scope
are covered by the scheduler's other fixtures.

Run `-Platform Win64 -Mutant All` to qualify the ten scratch mutants.
The suite passes when M1–M8 and M10 differ and M9 is identical. A single
`-Mutant M1` run exits nonzero on the first difference. The mutant runner
requires each old substring to match exactly once.

Run `Invoke-Pester tests/differential/OccurrenceDifferential.Tests.ps1` for the
comparison regressions. To also check the historical callback trace, pass a
generated reference trace to the Pester container's `Trace` parameter.
