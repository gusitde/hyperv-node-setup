# Each of the five phases starts alone and does only its own work: started with -Phase N, and chosen on the first page.
# A host is made for the phase (blank for phase 1, a finished host with a cluster for 2 to 4); the run is read afterwards.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Alone = @{ Flag = 0; Page = 0; Foreign = 0 }
    $script:Scripted = @{ 1 = @('1'); 2 = @('2', 'y', 'y', 'y', 'y', 'y', 'y', '', '8'); 3 = @('3', 'n', '', '8'); 4 = @('4', '', '8') }
    # The host and the settings of a phase, then the run: through -Phase N, or through the first page. Returns the exit code.
    function Start-AloneRun {
        param([int]$Phase, [bool]$FromPage, [string[]]$Answers = @())
        $kind = 'ended'
        if ($Phase -eq 1) { $kind = 'blank' }
        Initialize-HVAloneHost -Kind $kind
        Install-HVMocks
        $iso = New-HVIso -Dir $global:HVTempFolder
        $bound = @{ SwitchName = 'ExtSwitch'; ClusterName = 'AZL-OLD' }
        if ($Phase -eq 1) { $bound = @{ ConfigFile = (New-AloneConfig -Iso $iso) } }
        if ($Phase -eq 4) { $null = Invoke-HyperVNode -Bound (@{ Phase = 3 } + $bound) }
        Clear-HVRun
        Set-HVDefaultAnswer 'yes'
        if ($FromPage) { Set-HVAnswers $script:Scripted[$Phase] } else { $bound.Phase = $Phase; Set-HVAnswers $Answers }
        return (Get-HVExit (Invoke-HyperVNode -Bound $bound))
    }
    # A settings file: no setting is asked, every change still is.
    function New-AloneConfig {
        param([string]$Iso)
        $values = [ordered]@{ DiskNumber = 1; SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $Iso; MigrationNetwork = '10.10.50.0/24' }
        $path = Join-Path (Get-HVFolder) 'alone-settings.json'
        ConvertTo-Json -InputObject $values | Set-Content -LiteralPath $path -Encoding UTF8
        return $path
    }
    function Add-AloneMeasure {
        param([int]$Phase, [bool]$FromPage, [bool]$Ok)
        $key = 'Flag'
        if ($FromPage) { $key = 'Page' }
        if ($Ok) { $script:Alone[$key]++ }
        $script:Alone.Foreign += @(Get-HVForeignChanges -Phase $Phase).Count
    }
    function Test-FileThere { param([string]$Name) return (Test-Path -LiteralPath (Join-Path (Get-HVFolder) $Name)) }
}
AfterAll {
    $a = $script:Alone
    [Console]::WriteLine("MEASURE phases alone: phases that start alone = $($a.Flag) of 4 with -Phase and $($a.Page) of 4 from the first page; " +
        "changes outside the phase's own tasks = $($a.Foreign) (target 0)")
    Remove-HVExtraFlow
    Restore-HVEnvironment
}

Describe 'Phase 1 alone, on a blank host' -ForEach @(@{ Page = $false; Via = '-Phase 1' }, @{ Page = $true; Via = 'the first page' }) {
    It 'through <Via>: only the server changes of phase 1; no Active Directory call, no scan file; Windows must restart (10)' {
        $code = Start-AloneRun -Phase 1 -FromPage $Page
        $chain = 'Initialize-Disk,New-Partition,Format-Volume,New-NetFirewallRule,New-NetFirewallRule,Install-WindowsFeature'
        $ok = ($code -eq 10) -and ((@(Get-HVChangeCalls) -join ',') -eq $chain) -and (@($global:HVAdCalls).Count -eq 0)
        Add-AloneMeasure -Phase 1 -FromPage $Page -Ok $ok
        $code | Should -Be 10
        @(Get-HVChangeCalls) -join ',' | Should -Be $chain
        @(Get-HVForeignChanges -Phase 1).Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        Test-FileThere 'HyperV-Node.scan.json' | Should -BeFalse
        Test-FileThere 'HyperV-Node.vms.csv' | Should -BeFalse
        Test-FileThere 'HyperV-Node.delegation-record.json' | Should -BeFalse
    }
}

Describe 'Phase 2 alone, on a finished host with a cluster' -ForEach @(@{ Page = $false; Via = '-Phase 2' }, @{ Page = $true; Via = 'the first page' }) {
    It 'through <Via>: only the delegation of four accounts and the ticket refresh; no server change of phase 1; no scan' {
        $code = Start-AloneRun -Phase 2 -FromPage $Page
        $own = @(Get-HVChangeCalls)
        $purged = (Get-HVCallCount 'Invoke-TicketPurge') -eq 1
        $ok = ($code -eq 0) -and (@($global:HVAdCalls).Count -eq 4) -and $purged -and (@(Get-HVForeignChanges -Phase 2).Count -eq 0)
        Add-AloneMeasure -Phase 2 -FromPage $Page -Ok $ok
        $code | Should -Be 0
        if ($Page) { $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken' }
        @($own | Select-Object -Unique) | Should -Be @('Add-DirectoryDelegation', 'Invoke-TicketPurge')
        @($global:HVAdCalls).Count | Should -Be 4
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1
        @(Get-HVForeignChanges -Phase 2).Count | Should -Be 0
        Test-FileThere 'HyperV-Node.scan.json' | Should -BeFalse
        Test-FileThere 'HyperV-Node.delegation-record.json' | Should -BeTrue
    }
}

Describe 'Phase 3 alone, on a finished host with a cluster' -ForEach @(@{ Page = $false; Via = '-Phase 3' }, @{ Page = $true; Via = 'the first page' }) {
    It 'through <Via>, answer n to the transfer test: no changing call at all; the scan file and the VM list are written' {
        $code = Start-AloneRun -Phase 3 -FromPage $Page -Answers @('n')
        $ok = ($code -eq 0) -and (@(Get-HVChangeCalls).Count -eq 0) -and (Test-FileThere 'HyperV-Node.scan.json') -and (Test-FileThere 'HyperV-Node.vms.csv')
        Add-AloneMeasure -Phase 3 -FromPage $Page -Ok $ok
        $code | Should -Be 0
        if ($Page) { $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken' }
        @(Get-HVChangeCalls).Count | Should -Be 0
        Test-FileThere 'HyperV-Node.scan.json' | Should -BeTrue
        Test-FileThere 'HyperV-Node.vms.csv' | Should -BeTrue
        Test-FileThere 'HyperV-Node.report.html' | Should -BeFalse
        @($global:HVAdCalls).Count | Should -Be 0
    }
}

Describe 'Phase 3, the transfer test' {
    It 'with the answer y the only changing call is Measure-TransferPath, once' {
        $code = Start-AloneRun -Phase 3 -FromPage $false -Answers @('y')
        $code | Should -Be 0
        @(Get-HVChangeCalls) | Should -Be @('Measure-TransferPath')
        Test-FileThere 'HyperV-Node.scan.json' | Should -BeTrue
        Test-FileThere 'HyperV-Node.vms.csv' | Should -BeTrue
    }
}

Describe 'Phase 4 alone, from a saved scan' -ForEach @(@{ Page = $false; Via = '-Phase 4' }, @{ Page = $true; Via = 'the first page' }) {
    It 'through <Via>: no changing call, no read of the server or the cluster, the report page is written from the saved scan' {
        $code = Start-AloneRun -Phase 4 -FromPage $Page
        $reads = @($global:HVCalls | Where-Object { $_ -ne 'Get-CimInstance' -and $_ -ne 'Read-Answer' })
        $preflight = Get-HVCallCount 'Get-CimInstance'
        $ok = ($code -eq 0) -and (@(Get-HVChangeCalls).Count -eq 0) -and ($reads.Count -eq 0) -and (Test-FileThere 'HyperV-Node.report.html')
        Add-AloneMeasure -Phase 4 -FromPage $Page -Ok $ok
        $code | Should -Be 0
        if ($Page) { $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken' }
        @(Get-HVChangeCalls).Count | Should -Be 0
        $reads | Should -Be @() -Because 'every command that reads the server or the cluster is mocked and logged'
        $preflight | Should -Be 4 -Because 'only the preflight of the run reads the server, before the phase starts'
        Test-FileThere 'HyperV-Node.report.html' | Should -BeTrue
    }
    It 'called directly (without the preflight of a run) it makes no call to the server at all' {
        $null = Start-AloneRun -Phase 4 -FromPage $false
        Remove-Item -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.report.html')
        Clear-HVRun
        Get-HVExit (Invoke-PhaseReport -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' })) | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
        Test-FileThere 'HyperV-Node.report.html' | Should -BeTrue
    }
}

Describe 'Phase 5 alone, on a finished host with a cluster (the stand-in world of the moves)' {
    BeforeEach {
        Initialize-HVMoveTest
        Install-HVNoRemote
        $script:Bound = @{ ClusterName = 'AZL-OLD'; SwitchName = 'ExtSwitch' }
    }

    It 'through -Phase 5 in a session that cannot ask: it reads and reports, moves nothing (exit 0), and notes nothing on the first page' {
        Set-HVCanAsk $false
        $code = Get-HVExit (Invoke-HyperVNode -Bound (@{ Phase = 5 } + $script:Bound))
        $code | Should -Be 0
        (Get-HVConsoleMatch '^-- Phase 5 - Move VMs ').Count | Should -Be 1
        $say = '^INFO This session cannot ask: nothing is moved\. Start Setup-HyperVNode\.ps1 at the console of the server and choose phase 5\.$'
        (Get-HVLineMatch $say).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'REMOTE' | Should -Be 0
        Test-Path -LiteralPath $global:HVPhaseStatePath | Should -BeFalse
        (Get-HVConsoleMatch '^-- First page').Count | Should -Be 0
    }
    It 'through -Phase 5 with the answer "Back to the first page": nothing is moved, exit 2, and the note says "stopped by you"' {
        Set-HVAnswers @('4')
        $code = Get-HVExit (Invoke-HyperVNode -Bound (@{ Phase = 5 } + $script:Bound))
        $code | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Read-PhaseState)['5'].code | Should -Be 2
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'through the first page: choice 5 shows the page of phase 5, "Back" returns to the first page, which shows the result; Exit ends with 2' {
        Set-HVAnswers @('5', '4', '', '10')
        $code = Get-HVExit (Invoke-HyperVNode -Bound $script:Bound)
        $code | Should -Be 2
        $global:HVAnswers.Count | Should -Be 0
        (Get-HVConsoleMatch '^-- Phase 5 - Move VMs ').Count | Should -Be 1
        (Get-HVConsoleMatch '^     5\) Phase 5 - Move VMs +not run yet$').Count | Should -Be 1
        # the second visit: the line of a phase that was stopped carries ! in its margin (the marks of the first page)
        (Get-HVConsoleMatch '^ !   5\) Phase 5 - Move VMs +stopped by you \(phase ended \d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\)$').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'REMOTE' | Should -Be 0
    }
    It 'Enter on the first page never starts phase 5: with the phases 1 to 4 noted as done, Enter offers 4' {
        foreach ($n in 1, 2, 3, 4) { Save-PhaseResult -Phase $n -Code 0 }
        Set-HVAnswers @('10')
        $null = Invoke-HyperVNode -Bound $script:Bound
        @($global:HVPrompts)[0] | Should -Be '    choice # [4]'
        (Get-HVConsoleMatch '^-- Phase 5 - Move VMs ').Count | Should -Be 0
    }
}
