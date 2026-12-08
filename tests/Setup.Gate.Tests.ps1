# Phase 1, between the dry run and the steps (Setup/Gate.ps1): Close-SetupPlan ends a session that cannot ask after the dry run
# (exit 0, or 1 when something is missing or blocked) and prints the reasons that stop the phase; Test-SetupChanges ends the
# phase before any step on a missing setting, a blocked reason or a port the switch cannot use, and when only the restart is left.
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Close-SetupPlan: a session that cannot ask ends after the dry run' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:State = New-SetupState
        $script:Dry = 'INFO DRY RUN: nothing was changed\. This session cannot ask: to make the changes, start Setup-HyperVNode\.ps1 at the console'
    }

    It 'with something to do: exit 0 and the DRY RUN sentence that says how to make the changes' {
        Set-HVCanAsk $false
        $script:State.Todo = 3
        Close-SetupPlan -State $script:State
        $script:State.Exit | Should -Be 0
        (Get-HVLineMatch ('^' + $script:Dry + ' of the server and choose phase 1\.$')).Count | Should -Be 1
    }
    It 'with nothing left to do: exit 0 and the sentence that phase 1 has nothing left' {
        Set-HVCanAsk $false
        Close-SetupPlan -State $script:State
        $script:State.Exit | Should -Be 0
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed, and phase 1 has nothing left to do\.$').Count | Should -Be 1
        (Get-HVLineMatch 'This session cannot ask').Count | Should -Be 0
    }
    It 'with a setting missing: exit 1 and the ordinary DRY RUN sentence, also when nothing else is to do' {
        Set-HVCanAsk $false
        $script:State.Missing = @('IsoPath')
        Close-SetupPlan -State $script:State
        $script:State.Exit | Should -Be 1
        (Get-HVLineMatch $script:Dry).Count | Should -Be 1
        (Get-HVLineMatch 'nothing left to do').Count | Should -Be 0
    }
    It 'with a reason to stop: its FAIL line is printed and the exit is 1' {
        Set-HVCanAsk $false
        $script:State.Blocked = @('CpuCount 16 is more than the 8 logical processors of this host')
        $script:State.Todo = 1
        Close-SetupPlan -State $script:State
        $script:State.Exit | Should -Be 1
        (Get-HVLineMatch '^FAIL CpuCount 16 is more than the 8 logical processors of this host$').Count | Should -Be 1
        (Get-HVLineMatch $script:Dry).Count | Should -Be 1
    }
    It 'a session that can ask prints the reasons but does not end the phase here' {
        $script:State.Blocked = @('MemoryGB 100 is not less than the 64 GB of this host')
        Close-SetupPlan -State $script:State
        $script:State.Exit | Should -BeNullOrEmpty
        (Get-HVLineMatch '^FAIL MemoryGB 100').Count | Should -Be 1
        (Get-HVLineMatch 'DRY RUN').Count | Should -Be 0
    }
    It 'through Invoke-HyperVNode on a host with work to do: exit 0, the DRY RUN sentence, zero changes' {
        Set-HVCanAsk $false
        $given = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = (New-HVIso -Dir $TestDrive) }
        @(Invoke-HyperVNode -Bound $given)[0] | Should -Be 0
        (Get-HVLineMatch ('^' + $script:Dry)).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'through Invoke-HyperVNode on a finished host: exit 0 and "nothing left to do"' {
        Reset-HV -Kind 'ended'
        Set-HVCanAsk $false
        $given = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); MigrationNetwork = '10.10.50.0/24' }
        @(Invoke-HyperVNode -Bound $given)[0] | Should -Be 0
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed, and phase 1 has nothing left to do\.$').Count | Should -Be 1
    }
}

Describe 'Test-SetupChanges: what ends the phase before any step' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:State = New-SetupState
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
    }

    It 'a reason to stop ends it with exit 1 and prints nothing more' {
        $script:State.Blocked = @('x')
        Test-SetupChanges -Cfg $script:Cfg -State $script:State
        $script:State.Exit | Should -Be 1
        $global:HVLines.Count | Should -Be 0
    }
    It 'a missing setting ends it with exit 1 and names it, with the way to give it' {
        $script:State.Missing = @('DataTarget', 'IsoPath')
        Test-SetupChanges -Cfg $script:Cfg -State $script:State
        $script:State.Exit | Should -Be 1
        (Get-HVLineMatch '^FAIL Missing setting\(s\): DataTarget, IsoPath\. Put them in the JSON file, or start the wizard without -ConfigFile').Count |
            Should -Be 1
    }
    It 'only the restart is left: exit 10 and the RESTART section, with no question when RestartIfNeeded is not set' {
        $script:State.Role = 'RestartPending'
        Test-SetupChanges -Cfg $script:Cfg -State $script:State
        $script:State.Exit | Should -Be 10
        (Get-HVConsoleMatch '^==== RESTART ').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'a restart that is pending with work left is not the end: the phase goes on' {
        $script:State.Role = 'RestartPending'
        $script:State.Todo = 2
        Test-SetupChanges -Cfg $script:Cfg -State $script:State
        $script:State.Exit | Should -BeNullOrEmpty
    }
    It 'a missing setting in a phase on a real host: exit 1 before the go question and before any step' {
        $cfg = New-HVCfg
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        (Get-HVLineMatch '^FAIL Missing setting\(s\): IsoPath\.').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a port that another switch already uses: the FAIL line of step 1.6, exit 1, before the go question' {
        $other = [pscustomobject]@{ Name = 'Other'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Intel X710 #1') }
        $global:HVWorld.Switches = @($other)
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 1
        (Get-HVLineMatch "^FAIL 1\.6 Switch: Port1 is already used by the virtual switch 'Other'").Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
