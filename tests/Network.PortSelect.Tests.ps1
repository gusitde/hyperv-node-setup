# Choosing the ports for the switch: the setting NetAdapterName (numbers or names), Resolve-PortSelection, what
# Get-AdapterProblem refuses, and the marking of the ports (a window, or the console check list).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Choosing ports by number or name' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'adapters setting: <Raw> -> <Out>' -ForEach @(
        @{ Raw = '1 2'; Out = @('1', '2') }, @{ Raw = '1,2'; Out = @('1', '2') }, @{ Raw = '1;2'; Out = @('1', '2') },
        @{ Raw = 'Port1, Port2'; Out = @('Port1', 'Port2') }, @{ Raw = '2'; Out = @('2') }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'NetAdapterName') -Value $Raw
        $t.Ok | Should -BeTrue
        @($t.Value) | Should -Be $Out
    }
    It 'JSON [1,2] is read as the numbers 1 and 2' {
        $p = Join-Path (Get-HVFolder) 'ports.json'
        '{ "NetAdapterName": [1,2] }' | Set-Content $p
        @((Read-ConfigFile -Path $p).Values.NetAdapterName) | Should -Be @('1', '2')
    }
    It 'Resolve-PortSelection: numbers, new name, present name, old name from the map (by MAC), at most 2' {
        $W = $global:HVWorld
        $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'),
            (New-HVNic -Name 'Port2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
        $plan = @(Get-PortPlan)
        (Resolve-PortSelection -Tokens @('2') -Plan $plan).Targets | Should -Be @('Port2')
        (Resolve-PortSelection -Tokens @('Port1') -Plan $plan).Targets | Should -Be @('Port1')
        (Resolve-PortSelection -Tokens @('Ethernet 1') -Plan $plan).Targets | Should -Be @('Port1')
        (Resolve-PortSelection -Tokens @('1', 'Port1') -Plan $plan).Targets | Should -Be @('Port1')
        $map = @([pscustomobject]@{ Old = 'Old LAN'; New = 'Port2'; Mac = '00-11-22-33-44-02' })
        (Resolve-PortSelection -Tokens @('Old LAN') -Plan $plan -Map $map).Targets | Should -Be @('Port2')
        (Resolve-PortSelection -Tokens @('Old LAN') -Plan $plan).Error | Should -Match 'not a port'
        (Resolve-PortSelection -Tokens @('9') -Plan $plan).Error | Should -Match 'is not a port of this server'
        Add-HVThirdPort
        (Resolve-PortSelection -Tokens @('1', '2', '3') -Plan @(Get-PortPlan)).Error | Should -Match 'at most 2 ports'
        Get-AdapterProblem -Names @('Port1', 'Port2', 'Port3') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match 'at most 2 ports'
    }
    It 'a current name works before the renaming' {
        $global:HVWorld.Adapters[0].Name = 'Ethernet 1'
        (Resolve-PortSelection -Tokens @('Ethernet 1') -Plan @(Get-PortPlan)).Targets | Should -Be @('Port1')
    }
}

Describe 'Get-AdapterProblem: what is refused' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'refuses a port bound to another switch, allows the switch of the same name' {
        $other = [pscustomobject]@{ Name = 'Other'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Intel X710 #1') }
        $global:HVWorld.Switches = @($other)
        $plan = @(Get-PortPlan)
        Get-AdapterProblem -Names @('Port1') -Plan $plan -SwitchName 'ExtSwitch' | Should -Match "already used by the virtual switch 'Other'"
        Get-AdapterProblem -Names @('Port1') -Plan $plan -SwitchName 'Other' | Should -BeExactly ''
    }
    It 'chosen ports with different VLAN IDs are not refused (a team carries both VLANs)' {
        $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '30' }
        Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -BeExactly ''
        $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '20' }
        Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -BeExactly ''
    }
    It 'unknown port and empty list are refused' {
        Get-AdapterProblem -Names @('Port9') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match 'not a port'
        Get-AdapterProblem -Names @() -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match 'no port'
    }
}

Describe 'Select-Ports: marking the ports (console check list and window)' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $global:HVCanReadKey = $true
    }

    It 'keys 1, 2, Enter mark Port1 and Port2' {
        Set-HVKeys @('1', '2', 'Enter')
        $r = Select-Ports -Plan @(Get-PortPlan) -Max 2
        $r.Shown | Should -BeTrue
        $r.Cancelled | Should -BeFalse
        @($r.Picked) | Should -Be @('Port1', 'Port2')
    }
    It 'a third mark is refused with a WARN; the first two stay' {
        Add-HVThirdPort
        Set-HVKeys @('1', '2', '3', 'Enter')
        @((Select-Ports -Plan @(Get-PortPlan) -Max 2).Picked) | Should -Be @('Port1', 'Port2')
        (Get-HVLineMatch '^WARN At most 2 can be marked').Count | Should -Be 1
    }
    It 'pressing a number again unmarks it, so a third port can be marked' {
        Add-HVThirdPort
        Set-HVKeys @('1', '2', '2', '3', 'Enter')
        @((Select-Ports -Plan @(Get-PortPlan) -Max 2).Picked) | Should -Be @('Port1', 'Port3')
    }
    It 'Enter with nothing marked warns and goes on asking' {
        Set-HVKeys @('Enter', '2', 'Enter')
        @((Select-Ports -Plan @(Get-PortPlan) -Max 2).Picked) | Should -Be @('Port2')
        (Get-HVLineMatch 'Mark at least one line').Count | Should -Be 1
    }
    It 'Esc cancels' {
        Set-HVKeys @('1', 'Esc')
        $r = Select-Ports -Plan @(Get-PortPlan) -Max 2
        $r.Cancelled | Should -BeTrue
        $r.Shown | Should -BeTrue
    }
    It 'no console keys: the list is not shown' {
        $global:HVCanReadKey = $false
        (Select-Ports -Plan @(Get-PortPlan) -Max 2).Shown | Should -BeFalse
    }
    It 'no desktop: Show-MarkDialog is not shown' {
        (Show-MarkDialog -Title 't' -Label 'l' -Lines @('a') -Max 1).Shown | Should -BeFalse
    }
    It 'Select-Ports prefers the window, then the console list' {
        Install-HVMocksExtraPorts -Marked @(1)
        @((Select-Ports -Plan @(Get-PortPlan) -Max 2).Picked) | Should -Be @('Port2')
        Get-HVCallCount 'Read-Key' | Should -Be 0
    }
}
