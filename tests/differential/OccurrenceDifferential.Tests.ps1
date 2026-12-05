#Requires -Version 7.0
param([string] $Trace, [string] $OracleTrace)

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

if ($OracleTrace) {
    Describe 'Occurrence differential journal oracle' {
        BeforeAll {
            $script:observations = @{}
            foreach ($line in [IO.File]::ReadLines($OracleTrace)) {
                if ($line -match '^(3241|5805|7843|8495|20302|21176|26442)\|(\d+)\|oracle\|') {
                    $fields = $line.Split('|')
                    $observations["$($fields[0]):$($fields[1])"] = $fields
                }
            }
        }

        It 'checks inline-before-queued delivery at <Key>' -ForEach @(
            @{ Key = '5805:10'; Predicted = '4004380803000,4004380804000,4004380808000,'; Delivered = '4004380808000,4004380803000,4004380804000,' }
            @{ Key = '26442:7'; Predicted = '4004380800800,4004380801000,'; Delivered = '4004380801000,4004380800800,' }
        ) {
            $observations[$Key][4] | Should -BeExactly 'match'
            $observations[$Key][5] | Should -BeExactly $Predicted
            $observations[$Key][6] | Should -BeExactly $Delivered
        }

        It 'excludes actual post-save interruptions at <Key>' -ForEach @(
            @{ Key = '3241:9' }  # Dispatch start failure
            @{ Key = '7843:13' } # Disable
            @{ Key = '20302:5' } # Plan replacement
            @{ Key = '21176:24' } # Disable during queued delivery
        ) {
            $observations[$Key][4] | Should -BeExactly 'inconclusive'
        }

        It 'still checks a nonempty delivery when the start failure occurred before the save' {
            $observations['8495:17'][4] | Should -BeExactly 'match'
            $observations['8495:17'][5] | Should -BeExactly '4004380802250,'
            $observations['8495:17'][6] | Should -BeExactly '4004380802250,'
        }
    }
}