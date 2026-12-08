# The VLAN of a port: Get-PortVlanInfo finds it under the keywords that drivers use, and the host network wait ends at
# once when there is nothing to wait for.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-PortVlanInfo and Wait-HostNetwork' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'matches the keyword VlanID, *VlanID (any case) or the display name VLAN ID' {
        $W = $global:HVWorld
        $W.AdvProps = @{
            A = @([pscustomobject]@{ RegistryKeyword = '*VLANID'; DisplayName = 'x'; RegistryValue = @('30') })
            B = @([pscustomobject]@{ RegistryKeyword = 'Odd'; DisplayName = 'VLAN ID'; RegistryValue = @('40') })
            C = @([pscustomobject]@{ RegistryKeyword = 'VlanIDX'; DisplayName = 'Other'; RegistryValue = @('50') })
            D = @([pscustomobject]@{ RegistryKeyword = 'VlanID'; DisplayName = 'VLAN ID'; RegistryValue = @('') })
        }
        $a = Get-PortVlanInfo 'A'
        $a.Vlan | Should -Be 30
        $a.Keyword | Should -Be '*VLANID'
        $b = Get-PortVlanInfo 'B'
        $b.Vlan | Should -Be 40
        $b.Keyword | Should -Be 'Odd'
        (Get-PortVlanInfo 'C').Vlan | Should -Be 0
        (Get-PortVlanInfo 'D').Vlan | Should -Be 0
        $n = Get-PortVlanInfo 'None'
        $n.Vlan | Should -Be 0
        $n.Keyword | Should -Be 'VlanID'
    }
    It 'Wait-HostNetwork with no address to wait for returns at once' {
        Wait-HostNetwork -Cfg (New-HVCfg) -Ips @() | Should -BeExactly ''
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
}
