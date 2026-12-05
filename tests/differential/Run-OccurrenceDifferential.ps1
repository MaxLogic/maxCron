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
    [string] $RunRoot = 'F:\dev-artifacts\runs\maxCron',
    [string] $BuildRoot = 'F:\dev-artifacts\builds\maxCron-differential',
    [string] $DelphiRoot = 'C:\Program Files (x86)\Embarcadero\Studio\23.0',
    [string] $FpcRoot = 'F:\Tools\fpc-trunk-47b02384'
)

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$program = Join-Path $PSScriptRoot 'OccurrenceDifferential.dpr'
$runId = 'diff-' + [Guid]::NewGuid().ToString('N').Substring(0, 12)
$run = [IO.Directory]::CreateDirectory((Join-Path $RunRoot $runId)).FullName
$build = [IO.Directory]::CreateDirectory((Join-Path $BuildRoot $runId)).FullName
Write-Information -InformationAction Continue -MessageData "Proof $run"
Write-Information -InformationAction Continue -MessageData "Build $build"

function Invoke-DiffProcess {
    param([string] $Exe, [string[]] $Arguments, [string] $WorkingDirectory, [string] $Label)
    $info = [Diagnostics.ProcessStartInfo]::new($Exe)
    $info.WorkingDirectory = $WorkingDirectory
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.Environment['MAXLOGIC_MADEXCEPT_AI'] = '1'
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
    $null = Invoke-DiffProcess git @('archive', '--format=zip', "-o$sourceZip", $baseCommit) $repository "$Name-archive"
    $null = Invoke-DiffProcess git @('archive', '--format=zip', "-o$libraryZip", $libraryCommit) $submodule "$Name-library"
    [IO.Compression.ZipFile]::ExtractToDirectory($sourceZip, $dest)
    [IO.Compression.ZipFile]::ExtractToDirectory($libraryZip, $foundation)
    return $dest
}

function Build-DiffProgram {
    param([string] $SourceRoot, [string] $Target, [string] $Side, [string] $Delphi, [string] $Fpc)
    $out = [IO.Directory]::CreateDirectory((Join-Path $build "diff-$Side-$Target")).FullName
    $library = Join-Path $SourceRoot 'lib/MaxLogicFoundation'
    if ($Target -eq 'FpcWin64') {
        $bin = Join-Path $Fpc 'bin/x86_64-win64'
        $exe = Join-Path $bin 'fpc.exe'
        $rtl = Join-Path $Fpc 'units/x86_64-win64/*'
        $argsForCompiler = @('-n', "@$bin/fpc.cfg", "-FD$bin", "-Fu$rtl", "-Fu$SourceRoot",
            "-Fu$library", "-Fi$SourceRoot", '-B', '-O2', '-gl', '-Sew', '-vm4104,4105', '-dMAXCRON_TESTS',
            "-FU$out", "-FE$out")
        if ($Side -eq 'cand') { $argsForCompiler += '-dDIFF_CANDIDATE' }
    } else {
        $exe = Join-Path $Delphi ('bin/dcc' + $Target.Substring(3) + '.exe')
        $paths = $SourceRoot, $library, (Join-Path $Delphi "lib/$Target/release") -join ';'
        $defines = 'RELEASE;MAXCRON_TESTS;CONSOLE'
        if ($Side -eq 'cand') { $defines += ';DIFF_CANDIDATE' }
        $argsForCompiler = @('-B', '-Q', "-D$defines", '-$D0', '-$L-', "-U$paths", "-I$paths", "-E$out",
            "-N0$out", '-NSSystem;Xml;Data;Winapi;System.Win;Vcl')
    }
    $compilerOutput = Invoke-DiffProcess $exe ($argsForCompiler + $program) $out "build-$Side-$Target"
    if ($compilerOutput -match '(?im)\bWarning:') { throw "Warnings in build-$Side-$Target.log" }
    return (Join-Path $out 'OccurrenceDifferential.exe')
}

function Write-DiffTrace {
    param([string] $Exe, [string] $Target, [string] $Side, [string[]] $ScenarioOptions)
    $name = "$Side-$Target"
    $trace = Join-Path $run "$name.trace"
    $options = $ScenarioOptions + @('--trace', $trace)
    $output = Invoke-DiffProcess $Exe $options (Split-Path -Parent $Exe) "run-$name"
    Write-Information -InformationAction Continue -MessageData $output.Trim()
    return $trace
}

function Test-TraceBytes {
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
    param([string] $Reference, [string] $Candidate)
    if (Test-TraceBytes -Reference $Reference -Candidate $Candidate) {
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
                    throw "Difference at seed $($fields[0]), step $($fields[1])`nReference: $a`nCandidate: $b`nOperations: $operations"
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

if (-not $Base) {
    $branchName = (Invoke-DiffProcess git @('branch', '--show-current') $repository 'branch').Trim()
    $baseTip = (Invoke-DiffProcess git @('reflog', 'show', '--format=%H', "refs/heads/$branchName") $repository 'branch-reflog').Trim()
    $Base = ($baseTip -split '\r?\n')[-1]
    if (-not $Base) { throw 'Pass -Base with the commit from which the lane was created' }
}
$baseCommit = (Invoke-DiffProcess git @('rev-parse', '--verify', "$Base^{commit}") $repository 'base').Trim()
$libraryCommit = (Invoke-DiffProcess git @('rev-parse', "$($baseCommit):lib/MaxLogicFoundation") $repository 'submodule').Trim()
$referenceRoot = Export-DiffTree 'ref'
$candidateRoot = $repository
if ($ReferenceOnly) { $candidateRoot = Export-DiffTree 'ref2' }
$scenarioOptions = @('--profile', $ScenarioProfile, '--seed-from', "$SeedFrom")
if ($Count -gt 0) { $scenarioOptions += @('--count', "$Count") }
foreach ($target in $Platform) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $referenceExe = Build-DiffProgram -SourceRoot $referenceRoot -Target $target -Side 'ref' -Delphi $DelphiRoot -Fpc $FpcRoot
    $candidateExe = Build-DiffProgram -SourceRoot $candidateRoot -Target $target -Side 'cand' -Delphi $DelphiRoot -Fpc $FpcRoot
    $referenceTrace = Write-DiffTrace -Exe $referenceExe -Target $target -Side 'ref' -ScenarioOptions $scenarioOptions
    $candidateTrace = Write-DiffTrace -Exe $candidateExe -Target $target -Side 'cand' -ScenarioOptions $scenarioOptions
    Compare-DiffTrace $referenceTrace $candidateTrace
    if ($Repeat) {
        $repeatTrace = Write-DiffTrace -Exe $referenceExe -Target $target -Side 'repeat' -ScenarioOptions $scenarioOptions
        Compare-DiffTrace $referenceTrace $repeatTrace
    }
    Write-Information -InformationAction Continue -MessageData "$target completed in $($timer.Elapsed.TotalSeconds) seconds"
}
