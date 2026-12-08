# The ports marked for the switch: what is refused, the order of the rows (the address port first), the host's VLAN
# and the warning for a team of different cards.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch ports: Get-AdapterProblem, the order of the rows and the host VLAN' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'different VLANs and two addresses are not refused' {
        Set-HVTeamTwoAddresses
        Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -BeExactly ''
    }
    It 'still refused: nothing, more than 2, an unknown port, a port bound to another switch' {
        $plan = @(Get-PortPlan)
        Get-AdapterProblem -Names @() -Plan $plan -SwitchName 'S' | Should -Match 'no port'
        Get-AdapterProblem -Names @('Port1', 'Port2', 'Port3') -Plan $plan -SwitchName 'S' | Should -Match 'at most 2 ports'
        Get-AdapterProblem -Names @('Port9') -Plan $plan -SwitchName 'S' | Should -Match 'not a port'
        $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'Other'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Intel X710 #1') })
        Get-AdapterProblem -Names @('Port1') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match "already used by the virtual switch 'Other'"
    }
    It 'the LBFO text names the team, the iDRAC console, Remove-NetLbfoTeam and the SET team of the two ports' {
        $global:HVWorld.Team = @([pscustomobject]@{ InterfaceDescription = 'Intel X710 #2'; Team = 'Team1' })
        $t = Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S'
        $t | Should -Be ("Port2 is in the Windows NIC team 'Team1' (LBFO), which a Hyper-V switch cannot use on Windows Server 2022: from the iDRAC console " +
            "remove the team (Remove-NetLbfoTeam -Name 'Team1'), give its address back to one of its ports, then choose phase 1 again; " +
            'the switch makes its own team (SET) of the two ports')
    }
    It 'Get-SwitchRows: the address port first, whatever the order chosen' {
        Set-HVTeamOneAddress
        $plan = @(Get-PortPlan)
        (Get-SwitchRows -Cfg (New-HVCfg -Extra @{ NetAdapterName = @('Port2', 'Port1') }) -Plan $plan | ForEach-Object Target) | Should -Be @('Port1', 'Port2')
        $global:HVWorld.IPs = @($global:HVWorld.IPs | Where-Object { [int]$_.InterfaceIndex -ne 5 })
        $global:HVWorld.IPs = @($global:HVWorld.IPs) + [pscustomobject]@{ IPAddress = '192.168.1.10'; InterfaceIndex = 6 }
        $rows = Get-SwitchRows -Cfg (New-HVCfg -Extra @{ NetAdapterName = @('Port1', 'Port2') }) -Plan @(Get-PortPlan)
        ($rows | ForEach-Object Target) | Should -Be @('Port2', 'Port1')
    }
    It 'Get-SwitchRows: of two address ports the one with the default gateway first, else by number' {
        $plan = @(Get-PortPlan)
        $global:HVWorld.Routes = @([pscustomobject]@{ InterfaceIndex = 6; NextHop = '192.168.1.1'; RouteMetric = 10 })
        $rows = Get-SwitchRows -Cfg (New-HVCfg -Extra @{ NetAdapterName = @('Port1', 'Port2') }) -Plan $plan
        ($rows | ForEach-Object Target) | Should -Be @('Port2', 'Port1')
        $global:HVWorld.Routes = @([pscustomobject]@{ InterfaceIndex = 5; NextHop = '10.10.50.1'; RouteMetric = 10 },
            [pscustomobject]@{ InterfaceIndex = 6; NextHop = '192.168.1.1'; RouteMetric = 10 })
        $rows = Get-SwitchRows -Cfg (New-HVCfg -Extra @{ NetAdapterName = @('Port2', 'Port1') }) -Plan $plan
        ($rows | ForEach-Object Target) | Should -Be @('Port1', 'Port2')
    }
}

Describe 'Switch ports: Get-HostVlan' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Two = New-HVCfg -Extra @{ NetAdapterName = @('Port1', 'Port2') }
    }

    It 'the VLAN of the address port' {
        Set-HVTeamOneAddress
        Get-HostVlan -Cfg $script:Two -Plan @(Get-PortPlan) | Should -Be 125
    }
    It 'the address port is first and carries no VLAN: 0' {
        Set-HVOneIp
        $global:HVWorld.Vlan = @{ Port1 = '0'; Port2 = '50' }
        Get-HostVlan -Cfg $script:Two -Plan @(Get-PortPlan) | Should -Be 0
    }
    It 'no address on the ports: the highest VLAN of the marked ports' {
        $global:HVWorld.IPs = @()
        $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '30' }
        Get-HostVlan -Cfg $script:Two -Plan @(Get-PortPlan) | Should -Be 30
    }
    It 'no address and no VLAN: 0' {
        $global:HVWorld.IPs = @()
        $global:HVWorld.Vlan = @{}
        Get-HostVlan -Cfg $script:Two -Plan @(Get-PortPlan) | Should -Be 0
    }
}

Describe 'Switch ports: Get-TeamWarning' {
    BeforeEach {
        $script:R = @(
            [pscustomobject]@{ Target = 'Port1'; Card = 'Broadcom BCM57414 2x25G PCIe Ethernet NIC'; Status = 'Up'; Speed = '25 Gbps' },
            [pscustomobject]@{ Target = 'Port2'; Card = 'Broadcom BCM57414 2x25G PCIe Ethernet NIC #2'; Status = 'Up'; Speed = '25 Gbps' })
    }

    It 'the same model (a trailing #N is ignored) and the same speed: no warning' {
        Get-TeamWarning -Rows $script:R | Should -BeExactly ''
    }
    It 'fewer than two rows: no warning' {
        Get-TeamWarning -Rows @($script:R[0]) | Should -BeExactly ''
        Get-TeamWarning -Rows @() | Should -BeExactly ''
    }
    It 'another card model: the warning names both ports' {
        $script:R[1].Card = 'Intel E810-XXV'
        $w = Get-TeamWarning -Rows $script:R
        $w | Should -Match ('^the team ports are not the same card model and speed \(Port1: Broadcom BCM57414 2x25G PCIe Ethernet NIC, 25 Gbps; ' +
            'Port2: Intel E810-XXV, 25 Gbps\); Microsoft supports a SET team only on identical ports$')
    }
    It 'another speed on Up ports: the warning; a Down port does not count for the speed' {
        $script:R[1].Speed = '10 Gbps'
        Get-TeamWarning -Rows $script:R | Should -Match 'not the same card model and speed'
        $script:R[1].Status = 'Disconnected'
        Get-TeamWarning -Rows $script:R | Should -BeExactly ''
    }
}
