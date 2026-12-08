# Phase 1, step 1.6 on a switch that exists: the VLAN move that an earlier run left half done is shown in the dry run and
# finished by the step (the host's card gets the VLAN, the drivers lose it). The ports are not resolved again.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1, step 1.6: a switch that exists, the VLAN move to finish' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Add-HVEndState -W $global:HVWorld
        Set-HVHalfDoneVlanMove
        $script:Move = @{ MigrationNetwork = '10.10.50.0/24' }
    }

    It 'a dry run shows TODO finish the VLAN move and changes nothing' {
        Invoke-HVPortsDry $script:Move | Should -Be 0
        (Get-HVLineMatch '^TODO 1\.6 Switch: finish the VLAN move: VLAN 20 still set in the drivers of Port1').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'with a host card: card VLAN, then driver VLAN 0, exit 0, no new switch' {
        Invoke-HVPortsPhase $script:Move | Should -Be 0
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter {
            $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $VlanId -eq 20
        }
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 0 }
        Get-HVCallCount 'New-VMSwitch' | Should -Be 0
        (Get-HVLineMatch 'VLAN move finished').Count | Should -Be 1
    }
    It 'without a host card on the switch: only the driver VLAN is cleared' {
        $global:HVWorld.HostCards = @()
        $global:HVWorld.VirtAdapters = @()
        Invoke-HVPortsPhase $script:Move | Should -Be 0
        Get-HVCallCount 'Set-VMNetworkAdapterVlan' | Should -Be 0
        Get-HVCallCount 'Set-NetAdapterAdvancedProperty' | Should -Be 1
    }
    It 'the port selection is not resolved once the switch exists (an old token does not fail)' {
        Invoke-HVPortsDry ($script:Move + @{ NetAdapterName = @('9') }) | Should -Be 0
        (Get-HVLineMatch 'FAIL NetAdapterName').Count | Should -Be 0
    }
}
