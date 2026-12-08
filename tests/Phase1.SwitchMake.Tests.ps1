# Phase 1, step 1.6, making the switch on the ports as the settings give them: the host's card on it, the gateway tested
# before and after, and the ports under the names they have at that moment. A session that can ask says yes to every question.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1, step 1.6: the switch on the chosen ports' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'ports with a host address: the host gets a card, the gateway is tested before, the current name of a port is used' {
        $global:HVWorld.Adapters[1].Name = 'Ethernet 2'
        $global:HVWorld.RenameFail = @('Port2')
        Invoke-HVPortsPhase @{ NetAdapterName = @('2') } | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Ethernet 2' }
    }
    It 'host address on the ports: AllowManagementOS, the gateway is pinged before the switch is made' {
        Invoke-HVPortsPhase | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $AllowManagementOS -eq $true -and $NetAdapterName -contains 'Port1' }
        $c = @($global:HVCalls)
        [array]::IndexOf($c, 'Test-Connection') | Should -BeGreaterThan -1
        [array]::IndexOf($c, 'Test-Connection') | Should -BeLessThan ([array]::IndexOf($c, 'New-VMSwitch'))
    }
    It 'ports without a host address: no host card, and the driver VLAN still goes to 0 (VMs only)' {
        $W = $global:HVWorld
        $W.IPs = @()
        $W.Vlan = @{ Port1 = '20' }
        Invoke-HVPortsPhase | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $AllowManagementOS -eq $false }
        Should -Invoke Set-VMNetworkAdapterVlan -Times 0 -ParameterFilter { $ManagementOS }
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 0 }
        $info = '^INFO The driver VLAN is 0 now on Port1 \(was 20\); the switch carries the VLANs: the VMs only'
        (Get-HVLineMatch $info).Count | Should -Be 1
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
    It 'no gateway answered before the switch: it is not waited for, a note says so, the step ends OK' {
        $global:HVWorld.GwUp = $false
        Invoke-HVPortsPhase | Should -Be 0
        (Get-HVLineMatch 'checked by its address only').Count | Should -Be 1
        Get-HVCallCount 'Remove-VMSwitch' | Should -Be 0
    }
    It 'the gateway answered before but not after: switch removed, VLAN put back, exit 3, the gateway is named' {
        $global:HVWorld.GwBreaks = $true
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        Invoke-HVPortsPhase | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -BeGreaterOrEqual 24
        Get-HVCallCount 'Remove-VMSwitch' | Should -Be 1
        (Get-HVLineMatch 'the gateway 10.10.50.1 does not answer').Count | Should -Be 1
        $global:HVWorld.Vlan['Port1'] | Should -Be '20'
    }
    It 'Get-HostCardIndex finds the card named after the switch and its numbered twin, not the card of another switch' {
        $cards = @((New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 50 -Desc 'v' -Mac '00-15-5D-00-00-50'),
            (New-HVNic -Name 'vEthernet (ExtSwitch) 2' -Index 51 -Desc 'v2' -Mac '00-15-5D-00-00-51'),
            (New-HVNic -Name 'vEthernet (Other)' -Index 52 -Desc 'v3' -Mac '00-15-5D-00-00-52'))
        $global:HVWorld.VirtAdapters = $cards
        @(Get-HostCardIndex (New-HVCfg)) | Should -Be @(50, 51)
    }
}

Describe 'Get-SetupSwitchBits: what the dry run says about the chosen ports' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $global:HVWorld.Vlan = @{ Port1 = '125'; Port2 = '50' }
        $script:Cfg = New-HVCfg -Extra @{ NetAdapterName = @('Port1', 'Port2') }
    }

    It 'two ports: the team sentence comes first and says both physical switch ports must carry the same VLANs' {
        $rows = @(Get-SwitchRows -Cfg $script:Cfg -Plan @(Get-PortPlan))
        $bits = @(Get-SetupSwitchBits -Cfg $script:Cfg -Chosen $rows -HostOnPorts $true -HostVlan 125)
        $bits[0] | Should -Be 'the two ports make one team (SET): both physical switch ports must carry the same VLANs; the gateway is tested through each port'
        $bits[-1] | Should -Be "then the host's address and gateway must answer"
    }
    It 'one port: no team sentence' {
        $cfg = New-HVCfg -Extra @{ NetAdapterName = @('Port1') }
        $rows = @(Get-SwitchRows -Cfg $cfg -Plan @(Get-PortPlan))
        $bits = @(Get-SetupSwitchBits -Cfg $cfg -Chosen $rows -HostOnPorts $true -HostVlan 125)
        @($bits | Where-Object { $_ -match 'same VLANs|tested through each port' }).Count | Should -Be 0
    }
}

