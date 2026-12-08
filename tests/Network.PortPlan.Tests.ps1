# The port plan (Get-PortPlan): every physical port with its number and the name it gets, in the order of the hardware.
# USB and Remote NDIS cards are left out; a port that is named PortN keeps its number.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-PortPlan: numbers, names and order' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'orders by PCI location, names Port1..N, leaves out USB and Remote NDIS cards' {
        $W = $global:HVWorld
        $W.Adapters = @(
            (New-HVNic -Name 'Ethernet A' -Index 11 -Desc 'Card A' -Mac '00-00-00-00-00-0A'),
            (New-HVNic -Name 'Ethernet B' -Index 12 -Desc 'Card B' -Mac '00-00-00-00-00-0B'),
            (New-HVNic -Name 'iDRAC' -Index 13 -Desc 'Remote NDIS Compatible Device' -Mac '00-00-00-00-00-0C' -Pnp 'USB\VID_413C'),
            (New-HVNic -Name 'USB Eth' -Index 14 -Desc 'Some USB Ethernet' -Mac '00-00-00-00-00-0D' -Pnp 'USB\VID_0BDA'),
            (New-HVNic -Name 'Ethernet NoHw2' -Index 15 -Desc 'NoHw 2' -Mac '00-00-00-00-00-F2'),
            (New-HVNic -Name 'Ethernet NoHw1' -Index 16 -Desc 'NoHw 1' -Mac '00-00-00-00-00-F1'))
        $W.HwInfo = @((New-HVHwRow -Desc 'Card A' -Bus 5 -Dev 0 -Fn 0), (New-HVHwRow -Desc 'Card B' -Bus 2 -Dev 0 -Fn 1))
        $W.IPs = @([pscustomobject]@{ IPAddress = '10.0.0.9'; InterfaceIndex = 12 })
        $W.Vlan = @{ 'Ethernet B' = '20' }
        $W.Switches = @([pscustomobject]@{ Name = 'OldSw'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Card A') })
        $p = @(Get-PortPlan)
        $p.Count | Should -Be 4
        ($p | ForEach-Object Current) | Should -Be @('Ethernet B', 'Ethernet A', 'Ethernet NoHw1', 'Ethernet NoHw2')
        ($p | ForEach-Object Target) | Should -Be @('Port1', 'Port2', 'Port3', 'Port4')
        ($p | ForEach-Object Number) | Should -Be @(1, 2, 3, 4)
        $p[0].Vlan | Should -Be 20
        $p[0].IPv4 | Should -Be '10.0.0.9'
        $p[0].Location | Should -Be 'PCI 2:0:1'
        $p[1].Bound | Should -Be 'OldSw'
        $p[1].Vlan | Should -Be 0
    }
    It 'ports that already carry PortN names keep them (stable numbers), even when the PCI order differs' {
        $W = $global:HVWorld
        $W.Adapters = @((New-HVNic -Name 'Port2' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'),
            (New-HVNic -Name 'Port1' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
        $p = @(Get-PortPlan)
        (@($p | Where-Object Card -eq 'Intel X710 #1'))[0].Target | Should -Be 'Port2'
        (@($p | Where-Object Card -eq 'Intel X710 #2'))[0].Target | Should -Be 'Port1'
        @($p | Where-Object { $_.Current -ne $_.Target }).Count | Should -Be 0
    }
    It 'a kept PortN name leaves its number out: the others get the free numbers in PCI order' {
        $W = $global:HVWorld
        $W.Adapters = @(
            (New-HVNic -Name 'Port2' -Index 5 -Desc 'Card K' -Mac '00-00-00-00-00-01'),
            (New-HVNic -Name 'Ethernet X' -Index 6 -Desc 'Card X' -Mac '00-00-00-00-00-02'),
            (New-HVNic -Name 'Ethernet Y' -Index 7 -Desc 'Card Y' -Mac '00-00-00-00-00-03'))
        $W.HwInfo = @((New-HVHwRow -Desc 'Card K' -Bus 9), (New-HVHwRow -Desc 'Card X' -Bus 2), (New-HVHwRow -Desc 'Card Y' -Bus 4))
        $p = @(Get-PortPlan)
        (@($p | Where-Object Card -eq 'Card K'))[0].Target | Should -Be 'Port2'
        (@($p | Where-Object Card -eq 'Card X'))[0].Target | Should -Be 'Port1'
        (@($p | Where-Object Card -eq 'Card Y'))[0].Target | Should -Be 'Port3'
    }
    It 'a port with an empty PCI field sorts by MAC after the others; rows carry Mac, IfIndex, Old, Team, VlanKeyword' {
        $W = $global:HVWorld
        $W.Adapters = @(
            (New-HVNic -Name 'E1' -Index 21 -Desc 'Card P' -Mac '00-00-00-00-00-09'),
            (New-HVNic -Name 'E2' -Index 22 -Desc 'Card Q' -Mac '00-00-00-00-00-01'),
            (New-HVNic -Name 'E3' -Index 23 -Desc 'Card R' -Mac '00-00-00-00-00-05'))
        $W.HwInfo = @((New-HVHwRow -Desc 'Card P' -Bus 3 -Dev 0 -Fn 0), (New-HVHwRow -Desc 'Card Q' -Bus 1 -Dev $null -Fn 0))
        $W.Team = @([pscustomobject]@{ InterfaceDescription = 'Card R'; Team = 'Team1' })
        $p = @(Get-PortPlan)
        ($p | ForEach-Object Current) | Should -Be @('E1', 'E2', 'E3')
        $p[0].Mac | Should -Be '00-00-00-00-00-09'
        $p[0].IfIndex | Should -Be 21
        $p[0].Old | Should -BeExactly ''
        $p[0].VlanKeyword | Should -Be 'VlanID'
        $p[2].Team | Should -Be 'Team1'
        Get-AdapterProblem -Names @('Port3') -Plan $p -SwitchName 'S' | Should -Match "NIC team 'Team1'"
    }
}

Describe 'Set-PortRenameHolds: a name held by an adapter that is not a port' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVOldNames
    }

    It 'the port that wants the name keeps its own name with a warning; the other ports are not touched' {
        $held = New-HVNic -Name 'Port1' -Index 40 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-01' -Pnp 'ROOT\VMS_MP'
        $global:HVWorld.VirtAdapters = @($held)
        $plan = @(Get-PortPlan)
        $warn = @(Set-PortRenameHolds -Plan $plan)
        $warn.Count | Should -Be 1
        $warn[0] | Should -Match "^Ethernet 1 keeps its name: 'Port1' is held by 'Hyper-V Virtual Ethernet Adapter'"
        (@($plan | Where-Object Number -eq 1))[0].Target | Should -Be 'Ethernet 1'
        (@($plan | Where-Object Number -eq 2))[0].Target | Should -Be 'Port2'
    }
    It 'no other adapter holds a name: no warning' {
        @(Set-PortRenameHolds -Plan @(Get-PortPlan)).Count | Should -Be 0
    }
}
