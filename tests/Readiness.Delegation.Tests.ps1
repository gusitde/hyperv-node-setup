# Readiness: check 10 (the sign-in for live migration, read from the delegation of this computer in Active
# Directory) and the setting DestinationHost, whose short name is compared with the delegation targets. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Readiness: check 10 and DestinationHost' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:Check10 = { param([hashtable]$Extra = @{}) @(Get-ReadinessReport (New-HVCfg -Extra (@{ MigrationNetwork = '10.10.50.0/24' } + $Extra)))[9] }
    }

    It 'delegation for another host only: WARN when DestinationHost is node9, PASS for node1 (short name compared)' {
        (& $script:Check10 @{ DestinationHost = 'node9.corp.example' }).Result | Should -Be 'WARN'
        (& $script:Check10 @{ DestinationHost = 'NODE1.other.example' }).Result | Should -Be 'PASS'
    }
    It 'an IP as DestinationHost does not filter, and the detail says so' {
        $r = & $script:Check10 @{ DestinationHost = '10.1.2.3' }
        $r.Result | Should -Be 'PASS'
        $r.Detail | Should -Match 'address'
    }
    It 'migration entry for one host and cifs entry for another: no host in both = WARN' {
        $targets = @('Microsoft Virtual System Migration Service/node1.corp', 'cifs/node2.corp')
        $global:HVWorld.Delegation = @{ Known = $true; Targets = $targets }
        (& $script:Check10).Result | Should -Be 'WARN'
    }
    It 'only the migration service entry (no cifs) is WARN' {
        $global:HVWorld.Delegation = @{ Known = $true; Targets = @('Microsoft Virtual System Migration Service/node1.corp') }
        (& $script:Check10).Result | Should -Be 'WARN'
    }
}
