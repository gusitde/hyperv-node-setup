# Step 1.6, making a team of two ports: with one address (the host card of the switch carries it, both drivers lose
# their VLAN) and with two addresses (the second address gets its own host card). A session that can ask says yes.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch: a team with one address' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        Set-HVTeamOneAddress
    }

    It 'the address port first, EnableEmbeddedTeaming, the host VLAN on the host card, both drivers cleared, INFO says so' {
        Invoke-HVSwitchPhase (Get-HVTeamExtra @{ VMVlanId = 0 }) | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter {
            $NetAdapterName[0] -eq 'Port1' -and $NetAdapterName[1] -eq 'Port2' -and $EnableEmbeddedTeaming -eq $true -and $AllowManagementOS -eq $true
        }
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter {
            $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $VlanId -eq 125
        }
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 0 }
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port2' -and $RegistryValue -eq 0 }
        Get-HVCallCount 'Add-VMNetworkAdapter' | Should -Be 0
        $info = "INFO The driver VLAN is 0 now on Port1 (was 125), Port2 (was 50); " +
        "the switch carries the VLANs: VLAN 125 on the host's virtual card on 'ExtSwitch'."
        @($global:HVLines | Where-Object { $_ -eq $info }).Count | Should -Be 1
    }
    It 'chosen in the other order, the address port is still first' {
        $null = Invoke-HVSwitchPhase @{ NetAdapterName = @('2', '1') }
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName[0] -eq 'Port1' }
    }
    It 'the wait is for the main address only' {
        Mock Wait-HostNetwork { $global:HVWaitIps = @($Ips); '' }
        $null = Invoke-HVSwitchPhase (Get-HVTeamExtra)
        @($global:HVWaitIps) | Should -Be @('10.10.50.5')
    }
}

Describe 'Switch: a team with two addresses (a second host card)' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        Set-HVTeamTwoAddresses
    }

    It 'Add-VMNetworkAdapter, its VLAN, the saved address restored on the card index, INFO' {
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        Should -Invoke Add-VMNetworkAdapter -Times 1 -Exactly -ParameterFilter { $ManagementOS -and $Name -eq 'Port2' -and $SwitchName -eq 'ExtSwitch' }
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $ManagementOS -and $VMNetworkAdapterName -eq 'Port2' -and $VlanId -eq 50 }
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '192.168.1.10' -and $InterfaceIndex -ge 60 }
        Should -Invoke Set-DnsClientServerAddress -Times 1 -ParameterFilter { $InterfaceIndex -ge 60 }
        $info = "INFO The address of Port2 (192.168.1.10) is on its own host card 'vEthernet (Port2)' on 'ExtSwitch' now."
        @($global:HVLines | Where-Object { $_ -eq $info }).Count | Should -Be 1
        $c = @($global:HVCalls)
        [array]::IndexOf($c, 'Add-VMNetworkAdapter') | Should -BeGreaterThan ([array]::IndexOf($c, 'New-VMSwitch'))
    }
    It 'no VLAN on the second port: no VLAN call for its card' {
        $global:HVWorld.Vlan = @{ Port1 = '125' }
        $null = Invoke-HVSwitchPhase (Get-HVTeamExtra)
        Should -Invoke Set-VMNetworkAdapterVlan -Times 0 -ParameterFilter { $VMNetworkAdapterName -eq 'Port2' }
    }
    It 'a DHCP second port: the card asks for its own lease, no address is written' {
        $global:HVWorld.Dhcp = 'Enabled'
        $null = Invoke-HVSwitchPhase (Get-HVTeamExtra)
        (Get-HVLineMatch '^INFO The address of Port2 \(DHCP \(the new card asks for its own lease\)\) is on its own host card').Count | Should -Be 1
        Get-HVCallCount 'New-NetIPAddress' | Should -Be 0
        Get-HVCallCount 'Set-NetIPInterface' | Should -BeGreaterThan 0
    }
    It 'the second card never appears: 12 sleeps, a throw naming it, the switch is undone (exit 3)' {
        $global:HVWorld.NoExtraCard = $true
        $global:HVWorld.MoveAllIp = $true
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 12
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
        (Get-HVLineMatch "the host card 'vEthernet \(Port2\)' for the address of Port2 did not appear").Count | Should -Be 1
    }
    It 'the undo gives each port its own VLAN back and both addresses back, and the hint names both VLANs' {
        $global:HVWorld.NoExtraCard = $true
        $global:HVWorld.MoveAllIp = $true
        $null = Invoke-HVSwitchPhase (Get-HVTeamExtra)
        $W = $global:HVWorld
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 125 }
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port2' -and $RegistryValue -eq 50 }
        $W.Vlan['Port1'] | Should -Be '125'
        $W.Vlan['Port2'] | Should -Be '50'
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '10.10.50.5' -and $InterfaceIndex -eq 5 }
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '192.168.1.10' -and $InterfaceIndex -eq 6 }
        (Get-HVLineMatch ('The ports are as they were before \(driver VLAN and address\)\. ' +
                'Check that the physical switch ports carry VLAN 50 and 125 tagged \(trunk\), then choose phase 1 again\.')).Count | Should -Be 1
    }
    It 'one VLAN only: the hint names that one' {
        $global:HVWorld.Vlan = @{ Port1 = '125' }
        $global:HVWorld.GwBreaks = $true
        $global:HVWorld.MoveIp = $true
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 3
        (Get-HVLineMatch 'carry VLAN 125 tagged \(trunk\)').Count | Should -Be 1
    }
}
