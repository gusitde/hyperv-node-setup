# The firewall (step 1.3): the two inbound rules of the wizard, which are missing, how they are made or turned on, and what
# the step does with them. Fictional names only.
# Covered elsewhere: the rules in effect for the readiness list (Readiness.Firewall), the two rules in order (Phase1.Steps).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Firewall: the rules of the wizard' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:Names = @('HVNode-LiveMigration-TCP-6600', 'HVNode-SMB-TCP-445')
    }

    It 'on a host without the rules both are missing, in order' {
        @(Get-MissingFirewallRules | ForEach-Object { $_.Name }) | Should -Be $script:Names
    }
    It 'a rule that exists but is off counts as missing; one that is on does not' {
        $global:HVWorld.FwRules[$script:Names[0]] = [pscustomobject]@{ Enabled = 'False' }
        $global:HVWorld.FwRules[$script:Names[1]] = [pscustomobject]@{ Enabled = 'True' }
        @(Get-MissingFirewallRules | ForEach-Object { $_.Name }) | Should -Be @($script:Names[0])
    }
    It 'on a finished host no rule is missing' {
        Add-HVEndHost -W $global:HVWorld
        @(Get-MissingFirewallRules).Count | Should -Be 0
    }
    It 'a rule that is not there is made: inbound, TCP, allow, Domain and Private, with its port and its display name' {
        Add-FirewallRules -Rules @($script:FirewallRules[1])
        Should -Invoke New-NetFirewallRule -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'HVNode-SMB-TCP-445' -and $DisplayName -eq 'Hyper-V node: SMB for live migration (TCP 445)' -and
            $Direction -eq 'Inbound' -and $Protocol -eq 'TCP' -and $LocalPort -eq 445 -and $Action -eq 'Allow' -and
            ($Profile -join ',') -eq 'Domain,Private'
        }
        Get-HVCallCount 'Enable-NetFirewallRule' | Should -Be 0
    }
    It 'a rule that exists but is off is turned on, not made again' {
        $global:HVWorld.FwRules[$script:Names[0]] = [pscustomobject]@{ Enabled = 'False' }
        Add-FirewallRules -Rules @(Get-MissingFirewallRules | Where-Object { $_.Name -eq $script:Names[0] })
        Should -Invoke Enable-NetFirewallRule -Times 1 -Exactly -ParameterFilter { $Name -eq 'HVNode-LiveMigration-TCP-6600' }
        Get-HVCallCount 'New-NetFirewallRule' | Should -Be 0
        @(Get-MissingFirewallRules).Count | Should -Be 1 -Because 'only the other rule is still missing'
    }
}

Describe 'Firewall: step 1.3' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
    }

    It 'the step lists the missing rules and is needed; with no rule missing it is not needed' {
        $state = New-SetupState
        $state.FwMissing = @(Get-MissingFirewallRules)
        $step = New-SetupStepFirewall -State $state
        $step.Needed | Should -BeTrue
        @($step.What) | Should -Contain '  HVNode-SMB-TCP-445  (TCP 445)'
        $state.FwMissing = @()
        (New-SetupStepFirewall -State $state).Needed | Should -BeFalse
    }
    It 'with one rule off the phase turns that one on, makes none, and the check passes' {
        Add-HVEndHost -W $global:HVWorld
        $global:HVWorld.FwRules['HVNode-SMB-TCP-445'] = [pscustomobject]@{ Enabled = 'False' }
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Cfg.IsoPath; MigrationNetwork = '10.10.50.0/24' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        Get-HVCallCount 'Enable-NetFirewallRule' | Should -Be 1
        Get-HVCallCount 'New-NetFirewallRule' | Should -Be 0
        (Get-HVLineMatch '^OK checked: both inbound rules are there and on').Count | Should -Be 1
    }
    It 'the step is asked, and a no to it ends the phase at 1.3 without a rule made' {
        Set-HVAnswers @('y', 'yes', 'n')
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 2
        Get-HVCallCount 'New-NetFirewallRule' | Should -Be 0
        (Get-HVConsoleMatch '^  1\.3 +Firewall +STOP').Count | Should -Be 1
    }
}
