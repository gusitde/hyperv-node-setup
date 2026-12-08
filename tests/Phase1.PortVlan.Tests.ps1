# Phase 1, step 1.6: what the switch does with the VLAN that the ports carry in their drivers. The host's card on the
# switch takes the VLAN, then every port gets driver VLAN 0; when the host's network does not come back the VLAN is put
# back. A session that can ask says yes to every question.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1, step 1.6: the driver VLAN of the ports' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'VLAN 20 on the ports: moved to the switch card, then cleared on each port, in this order' {
        Set-HVOneIp
        $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '20' }
        Invoke-HVPortsPhase @{ NetAdapterName = @('1', '2') } | Should -Be 0
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter {
            $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $Access -and $VlanId -eq 20
        }
        foreach ($p in 'Port1', 'Port2') {
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter {
                $Name -eq $p -and $RegistryKeyword -eq 'VlanID' -and $RegistryValue -eq 0
            }
        }
        $c = @($global:HVCalls)
        [array]::IndexOf($c, 'Set-VMNetworkAdapterVlan') | Should -BeGreaterThan ([array]::IndexOf($c, 'New-VMSwitch'))
        [array]::IndexOf($c, 'Set-NetAdapterAdvancedProperty') | Should -BeGreaterThan ([array]::IndexOf($c, 'Set-VMNetworkAdapterVlan'))
        (Get-HVLineMatch '^TODO 1\.6 Switch: create .*VLAN 20').Count | Should -Be 1
        (Get-HVLineMatch '^WARN the host').Count | Should -Be 0
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
    It 'VLAN 0: no VLAN call at all' {
        Invoke-HVPortsPhase | Should -Be 0
        Get-HVCallCount 'Set-VMNetworkAdapterVlan' | Should -Be 0
        Get-HVCallCount 'Set-NetAdapterAdvancedProperty' | Should -Be 0
    }
    It 'the driver VLAN is cleared with the keyword that was found' {
        $prop = [pscustomobject]@{ RegistryKeyword = '*VLANID'; DisplayName = 'VLAN ID'; RegistryValue = @('20') }
        $global:HVWorld.AdvProps = @{ Port1 = @($prop) }
        $null = Invoke-HVPortsPhase
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'Port1' -and $RegistryKeyword -eq '*VLANID' -and $RegistryValue -eq 0
        }
        Should -Invoke Get-NetAdapterAdvancedProperty -ParameterFilter { $null -ne $Name -and $null -eq $RegistryKeyword }
    }
    It 'the host address does not come back: waited for, the switch removed, the VLAN put back, exit 3' {
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        $global:HVWorld.NoIpBack = $true
        $global:HVWorld.NewIpFails = 10   # Windows does not move the address, and writing it from the saved settings does not help
        Invoke-HVPortsPhase | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -BeGreaterOrEqual 24 -Because 'the wait for the host network alone is 24 times 5 s'
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 20 }
        $global:HVWorld.Vlan['Port1'] | Should -Be '20'
        @($global:HVWorld.Switches).Count | Should -Be 0
        (Get-HVLineMatch "^FAIL Step 1\.6 Switch failed: .*The switch was removed again\. The ports are as they were before").Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 0
    }
}
