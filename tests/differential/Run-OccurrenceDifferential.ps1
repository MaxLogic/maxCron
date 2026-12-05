#Requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateSet('Win32', 'Win64', 'FpcWin64')]
    [string[]] $Platform = @('Win32', 'Win64', 'FpcWin64'),
    [ValidateSet('default', 'long')]
    [Alias('Profile')]
    [string] $ScenarioProfile = 'default',
    [ValidateRange(1, [long]::MaxValue)]
    [long] $SeedFrom = 1,
    [ValidateRange(0, [int]::MaxValue)]
    [int] $Count = 0,
    [string] $Base,
    [switch] $ReferenceOnly,
    [switch] $Repeat,
    [ValidateSet('All', 'M1', 'M2', 'M3', 'M4', 'M5', 'M6', 'M7', 'M8', 'M9', 'M10')]
    [string] $Mutant,
    [string] $MutantFile = (Join-Path $PSScriptRoot 'OccurrenceMutants.txt'),
    [string] $RunRoot = 'F:\dev-artifacts\runs\maxCron',
    [string] $BuildRoot = 'F:\dev-artifacts\builds\maxCron-differential',
    [string] $DelphiRoot = 'C:\Program Files (x86)\Embarcadero\Studio\23.0',
    [string] $FpcRoot = 'F:\Tools\fpc-trunk-47b02384'
)

function Invoke-DiffProcess {
    param([string] $Exe, [string[]] $Arguments, [string] $WorkingDirectory, [string] $Label, [string] $HeapLog)
    $info = [Diagnostics.ProcessStartInfo]::new($Exe)
    $info.WorkingDirectory = $WorkingDirectory
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.Environment['MAXLOGIC_MADEXCEPT_AI'] = '1'
    if ($HeapLog) { $info.Environment['HEAPTRC'] = "log=$HeapLog" }
    foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $output = $stdout.GetAwaiter().GetResult()
        $errors = $stderr.GetAwaiter().GetResult()
        $log = Join-Path $run "$Label.log"
        [IO.File]::WriteAllText($log, $output + $errors)
        @{
            exe = $Exe; arguments = $Arguments; cwd = $WorkingDirectory
            exit = $proc.ExitCode; seconds = $timer.Elapsed.TotalSeconds; log = $log
        } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $run "$Label.json")
        if ($proc.ExitCode -ne 0) { throw "$Label exited $($proc.ExitCode). See $log`n$output$errors" }
        return $output
    } finally {
        $proc.Dispose()
    }
}

function Export-DiffTree {
    param([string] $Name)
    $dest = [IO.Directory]::CreateDirectory((Join-Path $run $Name)).FullName
    $foundation = [IO.Directory]::CreateDirectory((Join-Path $dest 'lib/MaxLogicFoundation')).FullName
    $submodule = Join-Path $repository 'lib/MaxLogicFoundation'
    $sourceZip = Join-Path $run "$Name-source.zip"
    $libraryZip = Join-Path $run "$Name-library.zip"
    $null = Invoke-DiffProcess -Exe git -Arguments @('archive', '--format=zip', "-o$sourceZip", $baseCommit) -WorkingDirectory $repository -Label "$Name-archive"
    $null = Invoke-DiffProcess -Exe git -Arguments @('archive', '--format=zip', "-o$libraryZip", $libraryCommit) -WorkingDirectory $submodule -Label "$Name-library"
    [IO.Compression.ZipFile]::ExtractToDirectory($sourceZip, $dest)
    [IO.Compression.ZipFile]::ExtractToDirectory($libraryZip, $foundation)
    return $dest
}

function Build-DiffProgram {
    param([string] $SourceRoot, [string] $Target, [string] $Side, [string] $Delphi, [string] $Fpc, [switch] $Candidate)
    $out = [IO.Directory]::CreateDirectory((Join-Path $build "diff-$Side-$Target")).FullName
    foreach ($sourceFile in @('OccurrenceDifferential.dpr', 'OccurrenceDiffDriver.pas', 'OccurrenceDiffScenarios.pas')) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $sourceFile) -Destination $out
    }
    $library = Join-Path $SourceRoot 'lib/MaxLogicFoundation'
    if ($Target -eq 'FpcWin64') {
        $bin = Join-Path $Fpc 'bin/x86_64-win64'
        $exe = Join-Path $bin 'fpc.exe'
        $rtl = Join-Path $Fpc 'units/x86_64-win64/*'
        $argsForCompiler = @('-n', "@$bin/fpc.cfg", "-FD$bin", "-Fu$rtl", "-Fu$SourceRoot",
            "-Fu$library", "-Fi$SourceRoot", '-B', '-O2', '-gl', '-gh', '-Sew', '-vm4104,4105', '-dMAXCRON_TESTS',
            "-FU$out", "-FE$out")
        if ($Candidate) { $argsForCompiler += '-dDIFF_CANDIDATE' }
    } else {
        $exe = Join-Path $Delphi ('bin/dcc' + $Target.Substring(3) + '.exe')
        $paths = $SourceRoot, $library, (Join-Path $Delphi "lib/$Target/release") -join ';'
        $defines = 'RELEASE;MAXCRON_TESTS;CONSOLE'
        if ($Candidate) { $defines += ';DIFF_CANDIDATE' }
        $argsForCompiler = @('-B', '-Q', "-D$defines", '-$D0', '-$L-', "-U$paths", "-I$paths", "-E$out",
            "-N0$out", '-NSSystem;Xml;Data;Winapi;System.Win;Vcl')
    }
    $compilerOutput = Invoke-DiffProcess -Exe $exe -Arguments ($argsForCompiler + 'OccurrenceDifferential.dpr') -WorkingDirectory $out -Label "build-$Side-$Target"
    if ($compilerOutput -match '(?im)\bWarning:') { throw "Warnings in build-$Side-$Target.log" }
    return (Join-Path $out 'OccurrenceDifferential.exe')
}

function Write-DiffTrace {
    param([string] $Exe, [string] $Target, [string] $Side, [string[]] $ScenarioOptions, [string] $ExpectedSummary)
    $name = "$Side-$Target"
    $trace = Join-Path $run "$name.trace"
    $options = $ScenarioOptions + @('--trace', $trace)
    $heapLog = ''
    if ($Target -eq 'FpcWin64') { $heapLog = Join-Path $run "$name.heaptrc.log" }
    $output = Invoke-DiffProcess -Exe $Exe -Arguments $options -WorkingDirectory (Split-Path -Parent $Exe) -Label "run-$name" -HeapLog $heapLog
    Assert-CompleteTrace -Path $trace -ExpectedSummary $ExpectedSummary
    if ($heapLog -and (-not (Test-Path -LiteralPath $heapLog) -or
        -not ([IO.File]::ReadAllText($heapLog) -match '(?m)^0 unfreed memory blocks\b'))) {
        throw "$name did not report zero unfreed blocks. See $heapLog"
    }
    Write-Information -InformationAction Continue -MessageData $output.Trim()
    return $trace
}

function Assert-CompleteTrace {
    param([string] $Path, [string] $ExpectedSummary)
    if (-not [IO.File]::Exists($Path)) { throw "Missing trace: $Path" }
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($Path))
    try {
        $stream = $reader.BaseStream
        if ($stream.Length -eq 0) { throw "Empty trace: $Path" }
        $ending = "`n$ExpectedSummary`n"
        if ($stream.Length -gt $ending.Length) {
            $stream.Position = $stream.Length - $ending.Length
            $bytes = $reader.ReadBytes($ending.Length)
            if ([Text.Encoding]::ASCII.GetString($bytes) -ceq $ending) { return }
        }
        throw "Trace $Path is missing the expected final summary '$ExpectedSummary'."
    } finally {
        $reader.Dispose()
    }
}

function Test-TraceIdentity {
    param([string] $Reference, [string] $Candidate)
    $left = [IO.BinaryReader]::new([IO.File]::OpenRead($Reference))
    try {
        $right = [IO.BinaryReader]::new([IO.File]::OpenRead($Candidate))
        try {
            if ($left.BaseStream.Length -ne $right.BaseStream.Length) { return $false }
            while ($left.BaseStream.Position -lt $left.BaseStream.Length) {
                if ([Convert]::ToBase64String($left.ReadBytes(65536)) -cne
                    [Convert]::ToBase64String($right.ReadBytes(65536))) { return $false }
            }
            return $true
        } finally {
            $right.Dispose()
        }
    } finally {
        $left.Dispose()
    }
}

function Compare-DiffTrace {
    param([string] $Reference, [string] $Candidate, [string] $ExpectedSummary)
    Assert-CompleteTrace -Path $Reference -ExpectedSummary $ExpectedSummary
    Assert-CompleteTrace -Path $Candidate -ExpectedSummary $ExpectedSummary
    if (Test-TraceIdentity -Reference $Reference -Candidate $Candidate) {
        $expected = (Get-FileHash -LiteralPath $Reference -Algorithm SHA256).Hash
        Write-Information -InformationAction Continue -MessageData "IDENTICAL $Reference $Candidate $expected"
        return
    }
    $left = [IO.File]::OpenText($Reference)
    try {
        $right = [IO.File]::OpenText($Candidate)
        try {
            $operations = ''
            while (-not $left.EndOfStream -or -not $right.EndOfStream) {
                $a = $left.ReadLine()
                $b = $right.ReadLine()
                if ($a -cmatch '^([^|]+)\|ops\|(.*)$') { $operations = $Matches[2] }
                if ($a -cne $b) {
                    $line = $a
                    if ($null -eq $line) { $line = $b }
                    $fields = $line -split '\|', 3
                    return [pscustomobject]@{
                        Seed = $fields[0]; Step = $fields[1]; Reference = $a
                        Candidate = $b; Operations = $operations
                    }
                }
            }
            throw 'Trace bytes differ although decoded lines match'
        } finally {
            $right.Dispose()
        }
    } finally {
        $left.Dispose()
    }
}

function Format-DiffMismatch {
    param([pscustomobject] $Difference)
    $lines = @("Difference at seed $($Difference.Seed), step $($Difference.Step)",
        "Reference: $($Difference.Reference)", "Candidate: $($Difference.Candidate)")
    foreach ($side in @('Reference', 'Candidate')) {
        $fields = $Difference.$side -split '\|', 6
        if ($fields.Count -lt 5) { continue }
        foreach ($exception in [regex]::Matches($fields[4], 'exception,\d+:([0-9A-F]+),\d+:([0-9A-F]*),')) {
            $decoded = foreach ($group in $exception.Groups[1..2]) {
                $bytes = [byte[]]@([regex]::Matches($group.Value, '..') | ForEach-Object {
                    [Convert]::ToByte($_.Value, 16)
                })
                [Text.Encoding]::UTF8.GetString($bytes)
            }
            $lines += "$side callback exception: $($decoded -join ': ')"
        }
    }
    return ($lines + "Operations: $($Difference.Operations)") -join "`n"
}

function Install-DiffMutant {
    param([string] $SourceRoot, [string] $Id, [string] $Definitions)
    $text = [IO.File]::ReadAllText($Definitions).Replace("`r`n", "`n")
    $pattern = '(?ms)^@@ ' + $Id + '\n(.*?)\n@@ replacement\n(.*?)\n@@ end(?=\n|\z)'
    $entries = [regex]::Matches($text, $pattern)
    if ($entries.Count -ne 1) { throw "$Id definition must occur exactly once (found $($entries.Count))" }
    $file = Join-Path $SourceRoot 'maxCron.pas'
    $source = [IO.File]::ReadAllText($file)
    $old = $entries[0].Groups[1].Value
    $replacement = $entries[0].Groups[2].Value
    if ($source.Contains("`r`n")) {
        $old = $old.Replace("`n", "`r`n")
        $replacement = $replacement.Replace("`n", "`r`n")
    }
    if ($old.Length -eq 0 -or $old -ceq $replacement) { throw "$Id has an empty or unchanged old substring" }
    $first = $source.IndexOf($old, [StringComparison]::Ordinal)
    if ($first -lt 0 -or $source.IndexOf($old, $first + 1, [StringComparison]::Ordinal) -ge 0) {
        throw "$Id old substring must match exactly once in $file"
    }
    $original = [IO.File]::ReadAllBytes($file)
    $hasBom = $original.Length -ge 3 -and $original[0] -eq 239 -and $original[1] -eq 187 -and $original[2] -eq 191
    [IO.File]::WriteAllText($file, $source.Remove($first, $old.Length).Insert($first, $replacement),
        [Text.UTF8Encoding]::new($hasBom))
}

if ($MyInvocation.InvocationName -eq '.') { return }

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$runId = 'diff-' + [Guid]::NewGuid().ToString('N').Substring(0, 12)
$run = [IO.Directory]::CreateDirectory((Join-Path $RunRoot $runId)).FullName
$build = [IO.Directory]::CreateDirectory((Join-Path $BuildRoot $runId)).FullName
Write-Information -InformationAction Continue -MessageData "Proof $run"
Write-Information -InformationAction Continue -MessageData "Build $build"

if ($ReferenceOnly -and $Mutant) { throw '-ReferenceOnly and -Mutant select different comparison inputs' }
if (-not $Base) {
    $branchName = (Invoke-DiffProcess -Exe git -Arguments @('branch', '--show-current') -WorkingDirectory $repository -Label 'branch').Trim()
    $history = Invoke-DiffProcess -Exe git -Arguments @('reflog', 'show', '--format=%H%x09%gs', "refs/heads/$branchName") -WorkingDirectory $repository -Label 'branch-reflog'
    $creation = $history -split '\r?\n' | Where-Object { $_ -match '^[0-9a-f]+\s+branch: Created from ' } |
        Select-Object -Last 1
    if ($creation) { $Base = ($creation -split '\s+', 2)[0] }
    if (-not $Base) { throw 'Pass -Base with the commit from which the lane was created' }
}
$baseCommit = (Invoke-DiffProcess -Exe git -Arguments @('rev-parse', '--verify', "$Base^{commit}") -WorkingDirectory $repository -Label 'base').Trim()
$libraryCommit = (Invoke-DiffProcess -Exe git -Arguments @('rev-parse', "$($baseCommit):lib/MaxLogicFoundation") -WorkingDirectory $repository -Label 'submodule').Trim()
$referenceRoot = Export-DiffTree -Name 'ref'
$candidateRoot = $repository
if ($ReferenceOnly) { $candidateRoot = Export-DiffTree -Name 'ref2' }
if ($Count -eq 0) { $Count = if ($ScenarioProfile -eq 'long') { 50000 } else { 3000 } }
$scenarioOptions = @('--profile', $ScenarioProfile, '--seed-from', "$SeedFrom", '--count', "$Count")
$expectedSummary = "PASS|seeds=$SeedFrom..$($SeedFrom - 1 + $Count)|generated=$Count"
$mutantRoots = [ordered]@{}
if ($Mutant) {
    $ids = @($Mutant)
    if ($Mutant -eq 'All') { $ids = @(1..10 | ForEach-Object { "M$_" }) }
    foreach ($id in $ids) {
        $mutantRoots[$id] = Export-DiffTree -Name $id
        Install-DiffMutant -SourceRoot $mutantRoots[$id] -Id $id -Definitions $MutantFile
    }
}
$survivors = @()
foreach ($target in $Platform) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $referenceExe = Build-DiffProgram -SourceRoot $referenceRoot -Target $target -Side 'ref' -Delphi $DelphiRoot -Fpc $FpcRoot
    $referenceTrace = Write-DiffTrace -Exe $referenceExe -Target $target -Side 'ref' -ScenarioOptions $scenarioOptions -ExpectedSummary $expectedSummary
    if ($Repeat) {
        $repeatTrace = Write-DiffTrace -Exe $referenceExe -Target $target -Side 'repeat' -ScenarioOptions $scenarioOptions -ExpectedSummary $expectedSummary
        $difference = Compare-DiffTrace -Reference $referenceTrace -Candidate $repeatTrace -ExpectedSummary $expectedSummary
        if ($difference) { throw (Format-DiffMismatch -Difference $difference) }
    }
    if ($Mutant) {
        foreach ($id in $mutantRoots.Keys) {
            $mutatedExe = Build-DiffProgram -SourceRoot $mutantRoots[$id] -Target $target -Side $id -Delphi $DelphiRoot -Fpc $FpcRoot
            $mutatedTrace = Write-DiffTrace -Exe $mutatedExe -Target $target -Side $id -ScenarioOptions $scenarioOptions -ExpectedSummary $expectedSummary
            $difference = Compare-DiffTrace -Reference $referenceTrace -Candidate $mutatedTrace -ExpectedSummary $expectedSummary
            @{ id = $id; target = $target; detected = ($null -ne $difference); firstDifference = $difference } |
                ConvertTo-Json | Set-Content -LiteralPath (Join-Path $run "$id-$target-result.json")
            if ($difference) {
                $detail = Format-DiffMismatch -Difference $difference
                Write-Information -InformationAction Continue -MessageData "$id detected on $target.`n$detail"
                if ($id -eq 'M9') { throw "NEEDS DECISION: M9 was detected on $target at seed $($difference.Seed)." }
                if ($Mutant -ne 'All') { throw "$id detected on $target at seed $($difference.Seed)." }
            } else {
                Write-Information -InformationAction Continue -MessageData "$id undetected on $target"
                if ($id -ne 'M9') { $survivors += "$id on $target" }
            }
        }
    } else {
        $candidateExe = Build-DiffProgram -SourceRoot $candidateRoot -Target $target -Side 'cand' -Delphi $DelphiRoot -Fpc $FpcRoot -Candidate:(-not $ReferenceOnly)
        $candidateTrace = Write-DiffTrace -Exe $candidateExe -Target $target -Side 'cand' -ScenarioOptions $scenarioOptions -ExpectedSummary $expectedSummary
        $difference = Compare-DiffTrace -Reference $referenceTrace -Candidate $candidateTrace -ExpectedSummary $expectedSummary
        if ($difference) { throw (Format-DiffMismatch -Difference $difference) }
    }
    Write-Information -InformationAction Continue -MessageData "$target completed in $($timer.Elapsed.TotalSeconds) seconds"
}
if ($survivors.Count -gt 0) { throw "Expected detectable mutants survived: $($survivors -join ', ')" }
