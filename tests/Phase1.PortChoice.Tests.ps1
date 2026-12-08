# Phase 1: the ports for the switch as the settings give them (numbers or names). A number that is no port stops the
# phase before the go question; numbers 1 and 2 make a teamed switch. A session that can ask says yes to every question.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: the ports named in the settings' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'an unknown number: FAIL NetAdapterName ... is not a port of this server, exit 1, no change, no question' {
        Invoke-HVPortsPhase @{ NetAdapterName = @('9') } | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch "FAIL NetAdapterName: .*is not a port of this server").Count | Should -Be 1
    }
    It 'numbers 1 and 2 make a teamed switch on Port1 and Port2' {
        Set-HVOneIp
        Invoke-HVPortsPhase @{ NetAdapterName = @('1', '2') } | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter {
            $EnableEmbeddedTeaming -eq $true -and $NetAdapterName -contains 'Port1' -and $NetAdapterName -contains 'Port2'
        }
    }
    It 'chosen ports with different VLAN IDs are not refused: the run goes on' {
        Set-HVOneIp
        $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '30' }
        Invoke-HVPortsPhase @{ NetAdapterName = @('1', '2') } | Should -Be 0
        Get-HVCallCount 'New-VMSwitch' | Should -Be 1
    }
    It 'a present name chosen before the renaming ends as the new name on the switch' {
        Set-HVOldNames
        Invoke-HVPortsPhase @{ NetAdapterName = @('Ethernet 2') } | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Port2' -and $NetAdapterName.Count -eq 1 }
    }
    It 'an old name from the map still finds its port in a later run' {
        Set-HVOldNames
        $null = Invoke-HVPortsPhase
        $r = Resolve-PortSelection -Tokens @('Ethernet 2') -Plan @(Get-PortPlan) -Map @(Read-PortNameMap)
        $r.Error | Should -BeExactly ''
        $r.Targets | Should -Be @('Port2')
    }
}
