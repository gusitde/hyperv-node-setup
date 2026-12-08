# Step 1.6: the undo of a switch whose network did not come back, and of a switch that could not be made.
# The sentence of the step says what the undo really did, each part read back from the server.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch: undoing a switch whose network did not come back' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        $global:HVWorld.GwBreaks = $true
        $global:HVWorld.MoveIp = $true
    }

    It 'the address, the gateway, DNS and the VLAN are put back on the port; the sentence says so (exit 3)' {
        Invoke-HVSwitchPhase | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '10.10.50.5' -and $InterfaceIndex -eq 5 }
        Should -Invoke New-NetRoute -Times 1 -Exactly -ParameterFilter { $NextHop -eq '10.10.50.1' -and $InterfaceIndex -eq 5 }
        Should -Invoke Set-DnsClientServerAddress -Times 1 -Exactly
        Should -Invoke Set-NetAdapterAdvancedProperty -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 20 }
        $global:HVWorld.Vlan['Port1'] | Should -Be '20'
        (Get-HVLineMatch '^FAIL Step 1\.6 Switch failed: the host.s network did not come back through the switch').Count | Should -Be 1
        (Get-HVLineMatch 'The switch was removed again\. The ports are as they were before \(driver VLAN and address\)\.').Count | Should -Be 1
        (Get-HVLineMatch 'NOT back').Count | Should -Be 0
    }
    It 'the sentence ends with the advice to check that the physical switch ports carry the VLAN' {
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch 'carry VLAN 20 tagged \(trunk\), then choose phase 1 again\.').Count | Should -Be 1
    }
    It 'an address that appears on the 2nd try: one more sleep, no NOT back' {
        $global:HVWorld.NewIpFails = 1
        Invoke-HVSwitchPhase | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 25
        Get-HVCallCount 'New-NetIPAddress' | Should -Be 2
        (Get-HVLineMatch 'NOT back').Count | Should -Be 0
    }
    It 'an address that never comes back: 6 tries, the sentence says the address is NOT back' {
        $global:HVWorld.NewIpFails = 99
        Invoke-HVSwitchPhase | Should -Be 3
        Get-HVCallCount 'New-NetIPAddress' | Should -Be 6
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 30 -Because '24 waiting for the network, 6 for the address (one after each try)'
        (Get-HVLineMatch 'The address 10\.10\.50\.5 on Port1 is NOT back: set it from the iDRAC console\.').Count | Should -Be 1
        (Get-HVLineMatch 'The ports are as they were before').Count | Should -Be 0
    }
    It 'a switch that cannot be removed: the sentence says COULD NOT, nothing is restored' {
        Mock Remove-VMSwitch { Add-HVCall 'Remove-VMSwitch'; throw 'busy' }
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch 'could NOT be removed \(busy\).*Remove-VMSwitch -Name ').Count | Should -Be 1
        Get-HVCallCount 'New-NetIPAddress' | Should -Be 0
        Get-HVCallCount 'Set-DnsClientServerAddress' | Should -Be 0
    }
    It 'a DHCP port gets DHCP back and no DNS written' {
        $global:HVWorld.Dhcp = 'Enabled'
        Invoke-HVSwitchPhase | Should -Be 3
        Get-HVCallCount 'Set-NetIPInterface' | Should -BeGreaterThan 0
        Get-HVCallCount 'Set-DnsClientServerAddress' | Should -Be 0
        Get-HVCallCount 'New-NetIPAddress' | Should -Be 0
    }
}

Describe 'Switch: the undo tells the truth about what is back' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        $global:HVWorld.GwBreaks = $true
        $global:HVWorld.MoveIp = $true
    }

    It 'the driver VLAN does not come back: the sentence says NOT back for that port, the address is fine' {
        $global:HVVlanNoBack = @('Port1')
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch 'The switch was removed again\. The driver VLAN is NOT back on Port1 \(VLAN 20\): set it from the iDRAC console\.').Count |
            Should -Be 1
        (Get-HVLineMatch 'The address .* is NOT back').Count | Should -Be 0
        (Get-HVLineMatch 'The ports are as they were before').Count | Should -Be 0
        $global:HVWorld.Vlan['Port1'] | Should -Be '0'
    }
    It 'the VLAN and the address both not back: both are named' {
        $global:HVVlanNoBack = @('Port1')
        $global:HVWorld.NewIpFails = 99
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch 'The driver VLAN is NOT back on Port1 \(VLAN 20\).* The address 10\.10\.50\.5 on Port1 is NOT back').Count | Should -Be 1
    }
    It 'the sentence of a clean undo has no NOT back and says that the ports are as before' {
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch 'NOT back').Count | Should -Be 0
        (Get-HVLineMatch 'The ports are as they were before \(driver VLAN and address\)\.').Count | Should -Be 1
    }
}

Describe 'Switch: New-VMSwitch itself fails' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        Mock New-VMSwitch { Add-HVCall 'New-VMSwitch'; throw 'switch refused' }
    }

    It 'the step fails with "the switch could not be made", the undo says no switch was left, exit 3' {
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.6 Switch failed: the switch could not be made \(switch refused\)\. No switch was left behind\.').Count |
            Should -Be 1
        (Get-HVLineMatch 'The ports are as they were before \(driver VLAN and address\)\.').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.6 +Switch +FAIL +\d\d:\d\d').Count | Should -Be 1
        (Get-HVConsoleMatch '1\.8 +Test VM +LEFT').Count | Should -Be 1
    }
    It 'nothing else was changed: no switch removed, no host card, the VLAN and the addresses as before' {
        $before = @($global:HVWorld.IPs | ForEach-Object { "$($_.IPAddress)@$($_.InterfaceIndex)" })
        Invoke-HVSwitchPhase | Should -Be 3
        foreach ($n in 'Remove-VMSwitch', 'Set-VMNetworkAdapterVlan', 'Add-VMNetworkAdapter', 'New-VM', 'Copy-IsoToDataVolume', 'New-NetIPAddress') {
            Get-HVCallCount $n | Should -Be 0 -Because $n
        }
        Get-HVCallCount 'New-VMSwitch' | Should -Be 1
        @($global:HVWorld.Switches).Count | Should -Be 0
        $global:HVWorld.Vlan['Port1'] | Should -Be '20'
        @($global:HVWorld.IPs | ForEach-Object { "$($_.IPAddress)@$($_.InterfaceIndex)" }) | Should -Be $before
    }
    It 'the advice names the VLAN of the port' {
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch 'carry VLAN 20 tagged \(trunk\), then choose phase 1 again\.').Count | Should -Be 1
    }
    It 'a switch that was made by New-VMSwitch before it threw is removed again' {
        Mock New-VMSwitch {
            Add-HVCall 'New-VMSwitch'
            $global:HVWorld.Switches = @([pscustomobject]@{ Name = $Name; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() })
            throw 'half made'
        }
        Invoke-HVSwitchPhase | Should -Be 3
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
        (Get-HVLineMatch 'could not be made \(half made\)\. The switch was removed again\.').Count | Should -Be 1
    }
}
