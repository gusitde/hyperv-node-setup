# Step 1.6: the host's own network after the switch is made: its address on the card of the switch (and written
# there by the wizard when Windows did not move it), the card found again after Add-VMNetworkAdapter, and the wait.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch: the host address on its card (Restore-HostCardAddress)' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        $global:HVWorld.NoIpBack = $true
        $global:HVWorld.MoveIp = $true
    }

    It 'Windows did not move the address: the saved settings are written to the card, the step is OK with a note' {
        Invoke-HVSwitchPhase | Should -Be 0
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '10.10.50.5' -and $InterfaceIndex -eq 99 }
        Should -Invoke New-NetRoute -Times 1 -Exactly -ParameterFilter { $NextHop -eq '10.10.50.1' -and $InterfaceIndex -eq 99 }
        Should -Invoke Remove-VMSwitch -Times 0 -Exactly
        (Get-HVLineMatch '^OK 1\.6 Switch done').Count | Should -Be 1
        $note = "^WARN Windows did not move the host's address to its card on the switch: it was written there from the saved settings of Port1"
        (Get-HVLineMatch $note).Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: .ExtSwitch. is an External switch on Port1').Count | Should -Be 1
    }
    It 'the wizard waits 20 s for Windows before it writes the address' {
        Invoke-HVSwitchPhase | Should -Be 0
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 4
        $c = @($global:HVCalls)
        [array]::IndexOf($c, 'Start-Sleep:5') | Should -BeLessThan ([array]::IndexOf($c, 'New-NetIPAddress'))
    }
    It 'a DHCP port: the card asks for its lease, no address is written' {
        $global:HVWorld.Dhcp = 'Enabled'
        $null = Invoke-HVSwitchPhase
        Get-HVCallCount 'Set-NetIPInterface' | Should -BeGreaterThan 0
        Get-HVCallCount 'New-NetIPAddress' | Should -Be 0
    }
    It 'the address is on the card by itself: no note, nothing written' {
        $global:HVWorld.NoIpBack = $false
        Invoke-HVSwitchPhase | Should -Be 0
        (Get-HVLineMatch '^WARN Windows did not move').Count | Should -Be 0
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
        Get-HVCallCount 'New-NetIPAddress' | Should -Be 0
    }
    It 'Windows did not move it and the write fails too: the step fails, the switch is removed, the port has its address again' {
        $global:HVWorld.NewIpFails = 6
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.6 Switch failed: the host.s network did not come back through the switch').Count | Should -Be 1
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 34 -Because '4 waiting for Windows, 6 for the write, 24 for the network'
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
        Should -Invoke New-NetIPAddress -ParameterFilter { $IPAddress -eq '10.10.50.5' -and $InterfaceIndex -eq 5 }
        @($global:HVWorld.IPs | Where-Object { [int]$_.InterfaceIndex -eq 5 }).Count | Should -Be 1
        $global:HVWorld.Vlan['Port1'] | Should -Be '20'
        (Get-HVLineMatch 'The ports are as they were before').Count | Should -Be 1
    }
    It 'Windows did not move it, the write works, but the gateway does not answer: failed and undone' {
        $global:HVWorld.GwBreaks = $true
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch 'the gateway 10\.10\.50\.1 does not answer through the switch after 120 s').Count | Should -Be 1
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly
    }
}

Describe 'Switch: Wait-HostCard finds the card of a host card on the switch' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Own = New-HVNic -Name 'vEthernet (Renamed)' -Index 77 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-77' -DeviceId 'DEV-X'
        $script:Named = New-HVNic -Name 'vEthernet (Port2)' -Index 78 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-78'
    }

    It 'found by its DeviceId although the name is another, at once' {
        $global:HVWorld.VirtAdapters = @($script:Own, $script:Named)
        $card = Wait-HostCard -Name 'Port2' -DeviceId 'DEV-X'
        $card.ifIndex | Should -Be 77
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
    It 'found by the name of the card, vEthernet plus the name in brackets, when it has no DeviceId' {
        $global:HVWorld.VirtAdapters = @($script:Own, $script:Named)
        (Wait-HostCard -Name 'Port2' -DeviceId '').ifIndex | Should -Be 78
    }
    It 'the DeviceId wins over a card of the same name' {
        $global:HVWorld.VirtAdapters = @($script:Named, $script:Own)
        (Wait-HostCard -Name 'Port2' -DeviceId 'DEV-X').ifIndex | Should -Be 77
    }
    It 'not found: 12 sleeps of 5 s, then nothing' {
        $global:HVWorld.VirtAdapters = @()
        Wait-HostCard -Name 'Port2' -DeviceId 'DEV-X' | Should -BeNullOrEmpty
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 12
    }
    It 'a card that appears at the 3rd look is found after 2 sleeps' {
        $global:HVWorld.VirtAdapters = @()
        $script:Looks = 0
        Mock Get-NetAdapter { $script:Looks++; if ($script:Looks -ge 3) { $script:Own } }
        (Wait-HostCard -Name 'Port2' -DeviceId 'DEV-X').ifIndex | Should -Be 77
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 2
    }
}

Describe 'Switch: the second host card of a team with two addresses is found by its DeviceId or its name' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        Set-HVTeamTwoAddresses
    }

    It 'the card has another name than expected: the saved address goes to it by its DeviceId' {
        Mock Add-VMNetworkAdapter {
            Add-HVCall 'Add-VMNetworkAdapter'
            $nic = New-HVNic -Name 'vEthernet (Renamed)' -Index 77 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-77' -DeviceId 'DEV-X'
            $global:HVWorld.VirtAdapters = @($global:HVWorld.VirtAdapters) + $nic
            [pscustomobject]@{ Name = $Name; DeviceId = 'DEV-X' }
        }
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '192.168.1.10' -and $InterfaceIndex -eq 77 }
        (Get-HVLineMatch "^INFO The address of Port2 \(192\.168\.1\.10\) is on its own host card 'vEthernet \(Renamed\)' on 'ExtSwitch' now\.").Count |
            Should -Be 1
    }
    It 'the command returns no DeviceId: the card is found by its name' {
        Mock Add-VMNetworkAdapter {
            Add-HVCall 'Add-VMNetworkAdapter'
            $null = Add-HVExtraCard -Name $Name -SwitchName $SwitchName
            [pscustomobject]@{ Name = $Name }
        }
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '192.168.1.10' -and $InterfaceIndex -ge 60 }
    }
    It 'the card is not found at all: the step fails with the sentence about the host card, the switch is removed (exit 3)' {
        $global:HVWorld.NoExtraCard = $true
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 3
        (Get-HVLineMatch "the host card 'vEthernet \(Port2\)' for the address of Port2 did not appear").Count | Should -Be 1
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 12
    }
}

Describe 'Switch: Wait-HostNetwork needs every saved address' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'one of two addresses on the host card is not enough: 24 sleeps, 120 s, the missing address is named' {
        $W = $global:HVWorld
        $W.VirtAdapters = @((New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 99 -Desc 'v' -Mac '00-15-5D-00-00-99'))
        $W.IPs = @([pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 99 })
        Wait-HostNetwork -Cfg (New-HVCfg) -Ips @('10.10.50.5', '10.10.50.6') -Gateway '' | Should -Match 'after 120 s'
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
        $global:HVCalls.Clear()
        Wait-HostNetwork -Cfg (New-HVCfg) -Ips @('10.10.50.5') -Gateway '' | Should -BeExactly ''
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
}
