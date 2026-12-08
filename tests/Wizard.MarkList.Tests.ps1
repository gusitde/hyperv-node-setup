# The check list that marks the ports for the switch: the keys are 1 to 9 and then a to z (35 ports at most).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: check list keys 1-9 then a-z' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $global:HVCanReadKey = $true
        $script:Plan12 = @(1..12 | ForEach-Object {
                [pscustomobject]@{ Number = $_; Target = "Port$_"; Current = "Port$_"; Status = 'Up'; Speed = '10 Gbps'; Vlan = 0; IPv4 = ''; Card = "Card $_" }
            })
    }

    It 'Get-PortKey: <N> -> <Key>' -ForEach @(
        @{ N = 1; Key = '1' }, @{ N = 9; Key = '9' }, @{ N = 10; Key = 'a' }, @{ N = 11; Key = 'b' }, @{ N = 35; Key = 'z' }
    ) {
        Get-PortKey $N | Should -BeExactly $Key
    }
    It 'the keys a and B (any case) mark ports 10 and 11' {
        Set-HVKeys @('a', 'B', 'Enter')
        @((Select-Ports -Plan $script:Plan12 -Max 2).Picked) | Should -Be @('Port10', 'Port11')
    }
    It 'up to 35 ports are shown, 36 are not' {
        Set-HVKeys @('1', 'Enter')
        (Select-Ports -Plan $script:Plan12 -Max 2).Shown | Should -BeTrue
        $big = @(1..36 | ForEach-Object {
                [pscustomobject]@{ Number = $_; Target = "Port$_"; Current = "Port$_"; Status = 'Up'; Speed = ''; Vlan = 0; IPv4 = ''; Card = 'c' }
            })
        (Select-Ports -Plan $big -Max 2).Shown | Should -BeFalse
    }
    It 'a key that belongs to no port is ignored' {
        Set-HVKeys @('z', '3', 'Enter')
        @((Select-Ports -Plan $script:Plan12 -Max 2).Picked) | Should -Be @('Port3')
    }
    It 'Escape cancels and nothing is picked' {
        Set-HVKeys @('1', 'Esc')
        $r = Select-Ports -Plan $script:Plan12 -Max 2
        $r.Cancelled | Should -BeTrue
        @($r.Picked).Count | Should -Be 0
    }
}
