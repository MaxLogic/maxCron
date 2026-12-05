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
