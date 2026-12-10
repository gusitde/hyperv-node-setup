# Phase 1: the restart that the Hyper-V role needs. Step 1.4 on a blank host ends the pass with exit code 10; with
# RestartIfNeeded Windows is restarted AFTER the results table; when only the restart is left, a typed yes restarts; when only the
# PowerShell commands are missing, no restart is needed and the phase goes on at once. A session that can ask says yes to all.
# Restart-Computer leaves the marker "<<Restart-Computer>>" in the console text (Extra.Disks.ps1). Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:RealReadAnswer = (Get-Command -Name Read-Answer -CommandType Function).ScriptBlock
}
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: step 1.4 on a blank host ends the pass for the restart' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Run = { param([hashtable]$Extra = @{}) Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra))) }
    }

    It 'exit 10, the RESTART section is printed, the steps 1.5 to 1.8 and 1.10 are LEFT, and nothing restarts without RestartIfNeeded' {
        & $script:Run | Should -Be 10
        (Get-HVConsoleMatch '^==== RESTART ').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Windows must restart for Hyper-V\. After the restart start the wizard and choose phase 1 again').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.([5-8]|10) .* LEFT ').Count | Should -Be 5
        (Get-HVConsoleMatch '^  1\.4 +Hyper-V role +OK +\d\d:\d\d').Count | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVLineMatch 'Windows restarts in 15 seconds').Count | Should -Be 0
    }
    It 'the step head says that Windows restarts by itself only when RestartIfNeeded is set' {
        $null = & $script:Run
        (Get-HVConsoleMatch 'RESTARTS by itself 15 seconds after the results table').Count | Should -Be 0
        Reset-HV -Kind 'blank'
        Set-HVDefaultAnswer 'yes'
        $null = & $script:Run @{ RestartIfNeeded = $true }
        (Get-HVConsoleMatch 'RESTARTS by itself 15 seconds after the results table, as the setting RestartIfNeeded says').Count | Should -Be 1
    }
    It 'with RestartIfNeeded Windows is restarted once, after the 15 second wait, and after the results table' {
        & $script:Run @{ RestartIfNeeded = $true } | Should -Be 10
        Get-HVCallCount 'Restart-Computer' | Should -Be 1
        Get-HVCallCount 'Start-Sleep:15' | Should -Be 1
        $text = @($global:HVConsole)
        $at = { param($pattern) @(0..($text.Count - 1) | Where-Object { $text[$_] -match $pattern })[0] }
        $totals = & $at 'totals: 5 done, 0 failed, 5 not done'
        $says = & $at 'Windows restarts in 15 seconds for Hyper-V'
        $restart = & $at '<<Restart-Computer>>'
        $totals | Should -BeGreaterThan 0
        $says | Should -BeGreaterThan $totals
        $restart | Should -BeGreaterThan $says
    }
    It 'after the restart the phase goes on at 1.5: the role is not installed again and the VM is built' {
        $null = & $script:Run
        Complete-HVRestart
        $global:HVCalls.Clear()
        & $script:Run | Should -Be 0
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
}

Describe 'Phase 1: Windows runs a hypervisor before the role does (as Windows Server 2025 with its own protection on)' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        $global:HVWorld.Hypervisor = $true
        $global:HVWorld.InstalledBeforeRestart = $true
        Install-HVMocks
        Install-HVMocksExtraDisks
        # The mocks that can hide a command, with nothing hidden yet: the install hides Get-VMHost until the restart.
        Hide-HVCommand 'Get-VMHost'
        $global:HVHidden = ''
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Run = { param([hashtable]$Extra = @{}) Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra))) }
    }

    It 'after the install the feature shows Installed at once: step 1.4 is OK, not failed, and the pass ends for the restart (exit 10)' {
        & $script:Run | Should -Be 10
        $global:HVWorld.FeatureState | Should -Be 'Installed'
        Get-HyperVRoleState | Should -Be 'RestartPending'
        (Get-HVConsoleMatch '^  1\.4 +Hyper-V role +OK +\d\d:\d\d').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.4 +Hyper-V role +FAIL').Count | Should -Be 0
        (Get-HVLineMatch 'the state of the Hyper-V role is').Count | Should -Be 0
        (Get-HVConsoleMatch '^  1\.([5-8]|10) .* LEFT ').Count | Should -Be 5
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
    }
    It 'with RestartIfNeeded Windows is restarted once, after the results table' {
        & $script:Run @{ RestartIfNeeded = $true } | Should -Be 10
        Get-HVCallCount 'Restart-Computer' | Should -Be 1
        Get-HVCallCount 'Start-Sleep:15' | Should -Be 1
        (Get-HVConsoleMatch 'totals: 5 done, 0 failed, 5 not done').Count | Should -Be 1
    }
    It 'the wizard started again before the restart: nothing is installed again, only the restart is left and the typed yes restarts' {
        $null = & $script:Run
        $global:HVHidden | Should -Be 'Get-VMHost' -Because 'the commands of Hyper-V are not there before the restart'
        $global:HVCalls.Clear()
        & $script:Run @{ RestartIfNeeded = $true } | Should -Be 10
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
        (Get-HVConsoleMatch '^  Restart Windows now\?').Count | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 1
    }
    It 'after the restart the phase goes on at 1.5: the role is not installed again and the VM is built' {
        $null = & $script:Run
        Complete-HVRestart
        $global:HVCalls.Clear()
        & $script:Run | Should -Be 0
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
}

Describe 'Phase 1: only the restart is left (Request-SetupRestart)' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $global:HVWorld.Hypervisor = $false
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Run = { param([hashtable]$Extra = @{}) Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra $Extra)) }
    }

    It 'with RestartIfNeeded the typed yes restarts Windows: one question, exit 10, nothing else changed' {
        & $script:Run @{ RestartIfNeeded = $true } | Should -Be 10
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        $global:HVPrompts[0] | Should -Match 'Type yes'
        (Get-HVConsoleMatch '^  Restart Windows now\?').Count | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 1
        @(Get-HVChangeCalls) | Should -Be @('Restart-Computer')
    }
    It 'the answer "<Answer>" does not restart Windows, and the exit is still 10' -ForEach @(
        @{ Answer = 'no' }, @{ Answer = '' }, @{ Answer = 'y' }, @{ Answer = 'yess' }, @{ Answer = ' ' }
    ) {
        Set-HVDefaultAnswer $Answer
        & $script:Run @{ RestartIfNeeded = $true } | Should -Be 10
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVLineMatch 'Windows restarts in 15 seconds').Count | Should -Be 0
    }
    It 'without RestartIfNeeded nothing is asked, nothing restarts, the RESTART section tells what to do, exit 10' {
        & $script:Run | Should -Be 10
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVConsoleMatch '^==== RESTART ').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Nothing else is left to do before Windows restarts for Hyper-V\. After the restart choose phase 1 again').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Phase 1: only the PowerShell commands of Hyper-V are missing (role state NoModule)' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        Set-HVNoModule
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Run = { param([hashtable]$Extra = @{}) Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra))) }
    }

    It 'the state is NoModule, the step adds the commands without a restart and the phase goes on at once with a second pass' {
        Get-HyperVRoleState | Should -Be 'NoModule'
        & $script:Run | Should -Be 0
        Get-HVCallCount 'Install-WindowsFeature:Hyper-V-PowerShell' | Should -Be 1
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVLineMatch '^INFO Hyper-V runs now, without a restart: the phase goes on with the steps 1\.5 to 1\.10').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.([5-8]|10) .* LEFT ').Count | Should -Be 5 -Because 'the first pass shows them as LEFT'
        (Get-HVConsoleMatch '^  1\.([5-8]|10) .* OK +\d\d:\d\d').Count | Should -Be 5 -Because 'the second pass does them'
        (Get-HVConsoleMatch 'STEP \d/5 +1\.5 +Host settings').Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'the head of the step says that no restart is needed, also with RestartIfNeeded, and Windows is not restarted' {
        & $script:Run @{ RestartIfNeeded = $true } | Should -Be 0
        (Get-HVConsoleMatch 'No restart is needed for them').Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch 'RESTARTS by itself').Count | Should -Be 0
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVConsoleMatch '^==== RESTART ').Count | Should -Be 0
    }
}

Describe 'Phase 1: nobody can answer the go question' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Mock Read-Host { throw 'no console' }
        Mock Read-Answer { Add-HVCall 'Read-Answer'; & $script:RealReadAnswer -Prompt $Prompt }
    }

    It 'a question that cannot be shown is no answer: the phase ends with exit 2, nothing changed' {
        $cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        (Get-HVLineMatch '^INFO This session cannot answer questions \(no console\)').Count | Should -Be 1
    }
}
