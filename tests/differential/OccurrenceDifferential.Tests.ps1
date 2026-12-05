#Requires -Version 7.0
param([string] $Trace)

Describe 'Occurrence differential trace comparison' {
    BeforeAll {
        . (Join-Path $PSScriptRoot 'Run-OccurrenceDifferential.ps1')
        $script:reference = Join-Path $TestDrive 'reference.trace'
        $script:candidate = Join-Path $TestDrive 'candidate.trace'
        $summary = 'PASS|seeds=31..31|generated=1'
        $body = "31|ops|TickMain`n31|1|TickMain`n"
        $script:complete = "$body$summary`n"
    }

    It 'rejects two empty traces' {
        [IO.File]::WriteAllText($reference, '')
        [IO.File]::WriteAllText($candidate, '')
        { Compare-DiffTrace $reference $candidate $summary } | Should -Throw '*empty trace*'
    }

    It 'rejects a missing candidate trace' {
        [IO.File]::WriteAllText($reference, $complete)
        $missing = Join-Path $TestDrive 'missing.trace'
        { Compare-DiffTrace $reference $missing $summary } | Should -Throw '*missing trace*missing.trace*'
    }

    It 'rejects identical traces missing a complete final summary' {
        [IO.File]::WriteAllText($reference, "$body$summary")
        [IO.File]::WriteAllText($candidate, "$body$summary")
        { Compare-DiffTrace $reference $candidate $summary } | Should -Throw '*expected final summary*'
    }

    It 'rejects an otherwise complete trace from a different seed range' {
        [IO.File]::WriteAllText($reference, $complete)
        [IO.File]::WriteAllText($candidate, "32|ops|TickMain`n32|1|TickMain`nPASS|seeds=32..32|generated=1`n")
        { Compare-DiffTrace $reference $candidate $summary } | Should -Throw '*candidate.trace*expected final summary*'
    }

    It 'accepts identical complete traces and reports a differing operation' {
        [IO.File]::WriteAllText($reference, $complete)
        [IO.File]::WriteAllText($candidate, $complete)
        Compare-DiffTrace $reference $candidate $summary | Should -BeNullOrEmpty
        [IO.File]::WriteAllText($candidate, $complete.Replace('31|1|TickMain', '31|1|Pump'))
        $difference = Compare-DiffTrace $reference $candidate $summary
        $difference.Seed | Should -BeExactly '31'
        $difference.Step | Should -BeExactly '1'
        $difference.Operations | Should -BeExactly 'TickMain'
    }
}

if ($Trace) {
    Describe 'Occurrence differential callback trace' {
        BeforeAll {
            $script:historical = [IO.File]::ReadLines($Trace) | Where-Object { $_.StartsWith('H11|') }
            function ConvertTo-TraceText([string] $Value) {
                $bytes = [Text.Encoding]::UTF8.GetBytes($Value)
                return "$($bytes.Length):$([BitConverter]::ToString($bytes).Replace('-', '')),"
            }
        }

        It 'records an armed callback exception and its dead-letter delivery' {
            $line = $historical | Where-Object { $_.StartsWith('H11|4|') }
            $exception = (ConvertTo-TraceText 'Exception') + (ConvertTo-TraceText 'Armed callback failure')
            $delivery = (ConvertTo-TraceText 'e0') + (ConvertTo-TraceText 'Exception: Armed callback failure') + '1,'
            ($line -split '\|')[4] | Should -MatchExactly ([regex]::Escape("exception,${exception}dead-letter,$delivery"))
        }

        It 'captures the overlap mode changed by the callback in the same step' {
            $line = $historical | Where-Object { $_.StartsWith('H11|2|') }
            $eventName = ConvertTo-TraceText 'e0'
            ($line -split '\|')[5] | Should -MatchExactly ('^\{' + [regex]::Escape("${eventName}1,0,3,"))
        }
    }
}
