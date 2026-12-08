# The end of a run and its log: the last line "Exit code n: words.", the name of a log that is taken, and the date and time that
# every file of the wizard carries, written with the invariant culture on a server of any language.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Write-RunEnd: how the run ended, in numbers and in words' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'exit code <Code> is written as: <Words>' -ForEach @(
        @{ Code = 0; Words = 'done' }
        @{ Code = 1; Words = 'it cannot go on, or it is not complete: see the FAIL or WARN line' }
        @{ Code = 2; Words = 'stopped by you' }
        @{ Code = 3; Words = 'a step failed' }
        @{ Code = 10; Words = 'Windows must restart first' }
    ) {
        Write-RunEnd -ExitCode $Code
        (Get-HVLineMatch ('^INFO Exit code ' + $Code + ': ' + [regex]::Escape($Words) + '\.$')).Count | Should -Be 1
        @($global:HVLines).Count | Should -Be 1
    }
}

Describe 'Start-HyperVNode: the exit line is the last line before the log is closed' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Start-Transcript { Add-HVCall 'Start-Transcript'; $Path }
        Mock Stop-Transcript { Add-HVCall 'Stop-Transcript' }
        $script:Folder = Get-HVFolder
    }

    It 'a run that ends by itself with exit code <Code> prints the line last, then the log name' -ForEach @(
        @{ Code = 0; Words = 'done' }, @{ Code = 2; Words = 'stopped by you' }, @{ Code = 10; Words = 'Windows must restart first' }
    ) {
        Mock Invoke-HyperVNode { Write-Line 'INFO' 'the run'; $Code }
        Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder | Should -Be $Code
        $end = @($global:HVLines | Where-Object { $_ -match '^INFO ' })
        $end[-1] | Should -Be "INFO Exit code $Code`: $Words."
        (Get-HVLineMatch '^INFO Exit code').Count | Should -Be 1
        (Get-HVConsoleMatch '^Log: ').Count | Should -Be 1
        Get-HVCallCount 'Stop-Transcript' | Should -Be 1
    }
    It 'a run that throws prints FAILED and then "Exit code 3: a step failed."' {
        Mock Invoke-HyperVNode { throw 'boom' }
        Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder | Should -Be 3
        (Get-HVConsoleMatch '^FAILED: boom$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO Exit code 3: a step failed\.$').Count | Should -Be 1
        $all = @($global:HVConsole)
        [array]::FindIndex($all, [Predicate[string]] { param($l) $l -match 'Exit code 3' }) |
            Should -BeGreaterThan ([array]::FindIndex($all, [Predicate[string]] { param($l) $l -match '^FAILED: boom$' }))
    }
    It 'the end line is already in the log when Stop-Transcript is called' {
        Mock Invoke-HyperVNode { 0 }
        $script:Seen = -1
        Mock Stop-Transcript { Add-HVCall 'Stop-Transcript'; $script:Seen = @($global:HVLines | Where-Object { $_ -match 'Exit code 0: done' }).Count }
        $null = Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder
        $script:Seen | Should -Be 1
    }
}

Describe 'Get-NewLogPath: a log whose name is taken gets -2, -3 ...' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Folder = Get-HVFolder
    }

    It 'a free name is HyperV-Node_<stamp>.log' {
        Get-NewLogPath -Folder $script:Folder -Stamp '20261208-094100' | Should -Be (Join-Path $script:Folder 'HyperV-Node_20261208-094100.log')
    }
    It 'the name is taken: -2; both taken: -3' {
        $first = Join-Path $script:Folder 'HyperV-Node_20261208-094100.log'
        Set-Content -LiteralPath $first -Value 'x'
        Get-NewLogPath -Folder $script:Folder -Stamp '20261208-094100' | Should -Be (Join-Path $script:Folder 'HyperV-Node_20261208-094100-2.log')
        Set-Content -LiteralPath (Join-Path $script:Folder 'HyperV-Node_20261208-094100-2.log') -Value 'x'
        Get-NewLogPath -Folder $script:Folder -Stamp '20261208-094100' | Should -Be (Join-Path $script:Folder 'HyperV-Node_20261208-094100-3.log')
    }
    It 'another second is another name even when an earlier log is there' {
        Set-Content -LiteralPath (Join-Path $script:Folder 'HyperV-Node_20261208-094100.log') -Value 'x'
        Get-NewLogPath -Folder $script:Folder -Stamp '20261208-094101' | Should -Be (Join-Path $script:Folder 'HyperV-Node_20261208-094101.log')
    }
    It 'after 99 names it stops counting and gives the last one (an old log is then replaced, the run is never refused)' {
        Set-Content -LiteralPath (Join-Path $script:Folder 'HyperV-Node_S.log') -Value 'x'
        foreach ($n in 2..99) { Set-Content -LiteralPath (Join-Path $script:Folder "HyperV-Node_S-$n.log") -Value 'x' }
        Get-NewLogPath -Folder $script:Folder -Stamp 'S' | Should -Be (Join-Path $script:Folder 'HyperV-Node_S-99.log')
    }
}

Describe 'Get-TimeStamp: the same text on a server of any language' {
    It 'culture <Culture>: the default form is a four-digit year of this year, a dash date and a colon in the time' -ForEach @(
        @{ Culture = 'th-TH' }, @{ Culture = 'fi-FI' }, @{ Culture = 'ar-SA' }, @{ Culture = 'de-DE' }, @{ Culture = 'en-US' }
        @{ Culture = 'fa-IR' }, @{ Culture = 'ja-JP' }
    ) {
        $text = Invoke-HVInCulture -Culture $Culture -Script { Get-TimeStamp }
        $text | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d$'
        $text.Substring(0, 4) | Should -Be (Get-HVThisYear)
        $text.Substring(13, 1) | Should -Be ':'
    }
    It 'culture <Culture>: the file name form and the form with seconds carry digits and colons the same way' -ForEach @(
        @{ Culture = 'th-TH' }, @{ Culture = 'fi-FI' }, @{ Culture = 'ar-SA' }
    ) {
        $name = Invoke-HVInCulture -Culture $Culture -Script { Get-TimeStamp 'yyyyMMdd-HHmmss' }
        $name | Should -Match '^\d{8}-\d{6}$'
        $name.Substring(0, 4) | Should -Be (Get-HVThisYear)
        $secs = Invoke-HVInCulture -Culture $Culture -Script { Get-TimeStamp 'yyyy-MM-dd HH:mm:ss' }
        $secs | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$'
        $secs.Substring(0, 4) | Should -Be (Get-HVThisYear)
    }
    It 'a Thai server really would write another year with its own calendar (so the test above proves something)' {
        $thai = Invoke-HVInCulture -Culture 'th-TH' -Script { (Get-Date).ToString('yyyy') }
        $thai | Should -Not -Be (Get-HVThisYear)
    }
    It 'the date and time that the files carry are written the same way on a Thai server: phase notes, answers, scan, record' {
        Reset-HV
        Install-HVMocks
        Invoke-HVInCulture -Culture 'th-TH' -Script { Save-PhaseResult -Phase 3 -Code 0 }
        $note = Get-Content -LiteralPath (Get-PhaseStatePath) -Raw | ConvertFrom-Json
        $note.'3'.at | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d$'
        $note.'3'.at.Substring(0, 4) | Should -Be (Get-HVThisYear)
        $head = Invoke-HVInCulture -Culture 'th-TH' -Script { New-AnswersHead }
        $head._saved | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$'
        $head._saved.Substring(0, 4) | Should -Be (Get-HVThisYear)
        $hostSide = [pscustomobject]@{ Name = 'H'; Versions = @(); Switches = @(); Rows = @() }
        $found = [pscustomobject]@{ Cluster = $null; Nodes = @(); Volumes = @(); Rows = @() }
        $scan = Invoke-HVInCulture -Culture 'fi-FI' -Script { New-ScanRecord -HostSide $hostSide -Scan $found -Path $null }
        $scan.meta.scannedAt | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d$'
    }
}
