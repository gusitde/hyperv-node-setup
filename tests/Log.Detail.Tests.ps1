# The detail log of a run (HyperVNode/Log/DetailLog.ps1, Log/Facts.ps1): it starts with the transcript and its facts, takes every
# line of the console writers with the time in UTC and the time since the start, never stops a run when it cannot be written,
# and touches nothing when none is open. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The real writer, taken before anything is mocked (as Console.Asking.Tests.ps1 takes Read-Answer).
    $global:HVRealWriteLine = (Get-Command -Name Write-Line -CommandType Function).ScriptBlock
}
AfterAll {
    Close-DetailLog
    Restore-HVEnvironment
}

Describe 'The detail log: its start, its lines, a write that fails, and no detail log at all' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
    }
    AfterEach { Close-DetailLog }

    It 'S-LOG-1: the run log starts: a detail log with the stamp of the transcript, one FACT per fact; a read that throws is "not read (<type>)"' {
        # Given: the wizard starts (its transcript goes to the folder of the test), and the read of the BIOS throws
        Mock Get-NewLogPath { & $global:RealJoinPath -Path (Get-HVFolder) -ChildPath "HyperV-Node_$Stamp.log" }
        Mock Start-Transcript { Add-HVCall 'Start-Transcript'; $Path }
        Mock Stop-Transcript { }
        Mock Invoke-HyperVNode { 0 }
        Mock Get-CimInstance { throw (New-Object System.UnauthorizedAccessException('access denied')) } -ParameterFilter { $ClassName -eq 'Win32_BIOS' }
        # When: the run log starts (one run of Start-HyperVNode)
        Start-HyperVNode -Bound @{} -ScriptRoot '' | Should -Be 0
        # Then: a detail log with the stamp of the transcript exists and holds the facts
        $found = @([System.IO.Directory]::GetFiles((Get-HVFolder), 'HyperV-Node_*.detail.log'))
        $found.Count | Should -Be 1
        $detail = $found[0]
        $detail | Should -Match 'HyperV-Node_\d{8}-\d{6}\.detail\.log$'
        $global:HVTranscriptWant = $detail -replace '\.detail\.log$', '.log'
        Should -Invoke Start-Transcript -Times 1 -Exactly -ParameterFilter { $Path -eq $global:HVTranscriptWant }
        $facts = @(Get-HVDetailKind -Path $detail -Kind 'FACT')
        foreach ($fact in @(Get-DetailFactList)) {
            @($facts | Where-Object { $_.StartsWith("$($fact.Name): ") }).Count | Should -Be 1 -Because "one FACT line for $($fact.Name)"
        }
        $facts | Should -Contain 'BIOS: not read (UnauthorizedAccessException)'
        $facts | Should -Contain "wizard version: $script:ScriptVersion"
        @($facts | Where-Object { $_ -match '^kit(, chapter 2)?: \d+ part files, SHA-256 [0-9a-f]{64} ' }).Count | Should -Be 2
        @(Get-HVDetailKind -Path $detail -Kind 'END') | Should -Match '^exit code 0 \(0x00000000\), total time \d\d:\d\d:\d\d\.\d; the Windows events '
    }

    # S-LOG-18 The detail log tells two builds apart that differ in chapter 2 alone.
    #   Given   the folder of a chapter 2 with its list of two parts; then one part with one byte more; then the parts in another order;
    #           and a folder without chapter 2,
    #   When    the fact of its build is read each time,
    #   Then    each build has a line of its own, with the count of its parts; the same files give the same line; without chapter 2 it
    #           says that it is not there,
    #   So that the log of a move between two clusters proves which build made it,
    #   As measured by the lines.
    It 'S-LOG-18: a build that differs in one part of chapter 2 has another line in the detail log' {
        $module = [System.IO.Path]::Combine((Get-HVFolder), 'two')
        $null = [System.IO.Directory]::CreateDirectory($module)
        $write = { param($Name, $Text) [System.IO.File]::WriteAllText([System.IO.Path]::Combine($module, $Name), $Text) }
        Get-DetailKitTwoIdentity -Module $module | Should -BeExactly 'not there'
        & $write 'Parts.psd1' "@{ Parts = @('A.ps1', 'B.ps1') }"
        & $write 'AzureLocalCluster.psm1' 'the module'
        & $write 'A.ps1' 'part a'
        & $write 'B.ps1' 'part b'
        $first = Get-DetailKitTwoIdentity -Module $module
        $first | Should -Match '^2 part files, SHA-256 [0-9a-f]{64} \(AzureLocalCluster\.psm1, then the parts in the order of AzureLocalCluster\\Parts\.psd1\)$'
        Get-DetailKitTwoIdentity -Module $module | Should -BeExactly $first
        & $write 'B.ps1' 'part b2'
        $second = Get-DetailKitTwoIdentity -Module $module
        & $write 'Parts.psd1' "@{ Parts = @('B.ps1', 'A.ps1') }"
        @($first, $second, (Get-DetailKitTwoIdentity -Module $module) | Sort-Object -Unique).Count | Should -Be 3
    }

    It 'S-LOG-2: a console line of any status: the same status and text, with the UTC time and the time since the start; many lines stay lines' {
        # Given: a detail log is open, and the console writers are the real ones (only Write-Host is a stand-in)
        $path = Open-HVDetailLog
        $real = $global:HVRealWriteLine
        $before = [DateTime]::UtcNow.AddSeconds(-1)
        # When: a line of every status is written, then one of two lines
        foreach ($status in 'OK', 'PASS', 'TODO', 'ASK', 'WARN', 'FAIL', 'SKIP', 'INFO') { & $real $status "the text of $status" }
        & $real 'INFO' "first line`nsecond line"
        # Then: the same status and text, in the line format
        $lines = @(Get-HVDetailLines -Path $path)
        $lines.Count | Should -Be 10
        foreach ($status in 'OK', 'PASS', 'TODO', 'ASK', 'WARN', 'FAIL', 'SKIP', 'INFO') {
            $text = [regex]::Escape(('{0,-5} the text of {0}' -f $status))
            $want = '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z \| \+\d\d:\d\d:\d\d\.\d \| LINE   \| ' + $text + '$'
            @($lines | Where-Object { $_ -match $want }).Count | Should -Be 1 -Because $status
        }
        $lines[8] | Should -Match '\| LINE   \| INFO  first line$'
        $lines[9] | Should -BeExactly '    second line'
        $time = [DateTime]::ParseExact($lines[0].Substring(0, 24), "yyyy-MM-dd'T'HH:mm:ss.fff'Z'", [CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal)
        $time | Should -BeGreaterOrEqual $before
        $time | Should -BeLessOrEqual ([DateTime]::UtcNow)
    }

    It 'S-LOG-6: the detail log cannot be written: nothing throws, one WARN says so and why, and no further write is tried' {
        # Given: a detail log is open, and its file cannot be written
        $null = Open-HVDetailLog
        Mock Add-DetailLogText { throw (New-Object System.IO.IOException('there is not enough space on the disk')) }
        # When: the wizard writes lines and entries
        { foreach ($i in 1..5) { Write-DetailLog -Kind 'LINE' -Text "line $i" }; Write-DetailFailure -What 'a task failed' -Message 'x' } | Should -Not -Throw
        # Then: one WARN, the write was tried once, and the detail log counts as closed
        $warn = @(Get-HVLineMatch '^WARN The detail log ')
        $warn.Count | Should -Be 1
        $warn[0] | Should -Match 'is not written any more \(IOException: there is not enough space on the disk\)\. The run goes on'
        Should -Invoke Add-DetailLogText -Times 1 -Exactly
        Test-DetailLogOpen | Should -BeFalse
        (Get-HVLineMatch '^INFO The full error is in').Count | Should -Be 0
    }

    It 'S-LOG-16: the head of the log names the groups of the account by their SIDs and asks nobody; only -Names names them' {
        # Given: the fact list of the head, and a stand-in for the one function that asks Windows for the name of a group
        Mock Get-DetailGroupName { "named $($Sid.Value)" }
        # When: the fact is read as the head of the log reads it
        $fact = @(Get-DetailFactList | Where-Object { $_.Name -eq 'groups of the account (SIDs)' })
        $fact.Count | Should -Be 1
        $text = Read-DetailFact -Read $fact[0].Read
        # Then: SIDs only, and no name was asked for; with -Names each group is named
        $text | Should -Match '^S-1-[0-9-]+(; S-1-[0-9-]+)*$'
        Should -Invoke Get-DetailGroupName -Times 0 -Exactly
        Get-DetailAccountGroups -Names | Should -Match '^named S-1-'
    }

    It 'S-LOG-8: no detail log is open: every function of the detail log returns at once, writes no file and throws nothing' {
        # Given: no detail log is open
        Mock Add-DetailLogText { }
        Mock Get-WinEvent { }
        $step = New-FlowStep -Id '9.1' -Name 'A task'
        $row = [pscustomobject]@{ Id = '9.1'; Name = 'A task'; Result = 'FAIL'; Seconds = 1; Detail = 'x' }
        $answer = @{ Indexes = @(0); Cancelled = $false; Shown = $true }
        # When: each of them is called
        {
            Write-DetailLog -Kind 'LINE' -Text 'x'; Write-DetailFacts; Write-DetailSettings -Cfg (New-HVCfg)
            Write-DetailSettingGiven -Cfg (New-HVCfg) -Key 'VMName'; Write-DetailAnswer -Prompt '> [y/N]' -Answer 'y'
            Write-DetailChoice -Question 'q' -Options @('a') -From 1; Write-DetailStepBegin -Step $step; Write-DetailStepEnd -Step $step -Row $row
            Write-DetailStepRows -Rows @($row); Write-DetailFailure -What 'w' -Message 'm' -Events; Write-DetailStepEvents
            Initialize-DetailEvents -Names @('System') -Max 10; Save-DetailEvents; Close-DetailLog -ExitCode 0
        } | Should -Not -Throw
        (Write-DetailMarked -Lines @('one') -Answer $answer).Indexes | Should -Be @(0)
        # Then: no file, no write, no read of the events
        @([System.IO.Directory]::GetFiles((Get-HVFolder))).Count | Should -Be 0
        Should -Invoke Add-DetailLogText -Times 0 -Exactly
        Should -Invoke Get-WinEvent -Times 0 -Exactly
        Get-DetailLogPath | Should -BeExactly ''
        @($global:HVLines).Count | Should -Be 0
    }
}
