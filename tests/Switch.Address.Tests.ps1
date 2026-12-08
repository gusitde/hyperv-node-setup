# Switch: the addresses of the ports and what the module needs to read and write them: the commands of the
# network modules, the port name map, two chosen ports that both carry an address, which address is real, and
# the saved IPv4 settings.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Address safety: the commands of the network modules' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'NetTCPIP and DnsClient commands exist, are required by the module and are counted as changing commands' {
        $cmds = 'New-NetIPAddress', 'New-NetRoute', 'Get-NetIPInterface', 'Set-NetIPInterface', 'Get-DnsClientServerAddress', 'Set-DnsClientServerAddress'
        foreach ($c in $cmds) {
            Get-Command -Name $c -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because $c
        }
        $script:RequiredCommands.Keys | Should -Contain 'DnsClient'
        $changing = 'New-NetIPAddress', 'New-NetRoute', 'Set-NetIPInterface', 'Set-DnsClientServerAddress'
        foreach ($c in $changing) { $global:HVChangingCmdlets | Should -Contain $c }
    }
    It 'a missing DnsClient command stops the run with exit 1 and the module named' {
        Hide-HVCommand 'Set-DnsClientServerAddress'
        Get-HVExit (Invoke-HyperVNode -Bound @{}) | Should -Be 1
        (Get-HVLineMatch 'DnsClient \(Set-DnsClientServerAddress\)').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Address safety: the port name map with two entries' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'unrolls the array and an old name of the second entry resolves' {
        $json = '[ { "Old": "LAN A", "New": "Port1", "Mac": "00-11-22-33-44-01" }, { "Old": "LAN B", "New": "Port2", "Mac": "00-11-22-33-44-02" } ]'
        Set-Content -LiteralPath $global:HVMapPath -Value $json
        $m = @(Read-PortNameMap)
        $m.Count | Should -Be 2
        (Resolve-PortSelection -Tokens @('LAN B') -Plan @(Get-PortPlan) -Map $m).Targets | Should -Be @('Port2')
    }
    It 'a missing or broken map file gives an empty map' {
        @(Read-PortNameMap).Count | Should -Be 0
        Set-Content -LiteralPath $global:HVMapPath -Value '{ broken'
        @(Read-PortNameMap).Count | Should -Be 0
    }
}

Describe 'Address safety: two chosen ports that carry an address' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'Get-AdapterProblem does not refuse two ports that both carry an address' {
        Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -BeExactly ''
        Set-HVOneIp
        Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -BeExactly ''
    }
    It 'a run with two ports that both carry an address goes on: a team, the second address on its own host card, exit 0' {
        Invoke-HVSwitchPhase @{ NetAdapterName = @('1', '2') } | Should -Be 0
        Get-HVCallCount 'Add-VMNetworkAdapter' | Should -Be 1
    }
    It 'the port with the address goes first on the switch' {
        $global:HVWorld.IPs = @($global:HVWorld.IPs | Where-Object { [int]$_.InterfaceIndex -ne 5 })
        Invoke-HVSwitchPhase @{ NetAdapterName = @('1', '2') } | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter {
            $NetAdapterName[0] -eq 'Port2' -and $NetAdapterName[1] -eq 'Port1' -and $AllowManagementOS -eq $true
        }
    }
}

Describe 'Address safety: which address is a host address' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'Test-RealAddress: <Ip> in state "<State>" is <Want>' -ForEach @(
        @{ Ip = '10.1.1.1'; State = 'Preferred'; Want = $true }
        @{ Ip = '10.1.1.1'; State = ''; Want = $true }
        @{ Ip = '169.254.10.4'; State = 'Preferred'; Want = $false }
        @{ Ip = '10.1.1.1'; State = 'Tentative'; Want = $true }
        @{ Ip = '10.1.1.1'; State = 'Deprecated'; Want = $true }
        @{ Ip = '10.1.1.1'; State = 'Duplicate'; Want = $false }
        @{ Ip = '10.1.1.1'; State = 'Invalid'; Want = $false }
    ) { Test-RealAddress ([pscustomobject]@{ IPAddress = $Ip; AddressState = $State }) | Should -Be $Want }
    It 'a port with only 169.254.10.4 has no IPv4 in the plan; two such ports can team without a host card' {
        $a = [pscustomobject]@{ IPAddress = '169.254.10.4'; InterfaceIndex = 5 }
        $global:HVWorld.IPs = @($a, [pscustomobject]@{ IPAddress = '169.254.10.5'; InterfaceIndex = 6 })
        $p = @(Get-PortPlan)
        $p[0].IPv4 | Should -BeExactly ''
        Get-AdapterProblem -Names @('Port1', 'Port2') -Plan $p -SwitchName 'S' | Should -BeExactly ''
        Invoke-HVSwitchPhase @{ NetAdapterName = @('1', '2') } | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $AllowManagementOS -eq $false -and $EnableEmbeddedTeaming -eq $true }
    }
    It 'a Duplicate address is left out of the plan, a Tentative or Preferred one kept' {
        $dup = [pscustomobject]@{ IPAddress = '10.0.0.7'; InterfaceIndex = 5; AddressState = 'Duplicate' }
        $global:HVWorld.IPs = @($dup, [pscustomobject]@{ IPAddress = '10.0.0.8'; InterfaceIndex = 6; AddressState = 'Tentative' })
        $p = @(Get-PortPlan)
        $p[0].IPv4 | Should -BeExactly ''
        $p[1].IPv4 | Should -Be '10.0.0.8'
    }
    It 'Save-PortIpConfig keeps only real addresses' {
        $W = $global:HVWorld
        $W.IPs = @([pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 5; PrefixLength = 24 },
            [pscustomobject]@{ IPAddress = '169.254.1.1'; InterfaceIndex = 5; PrefixLength = 16 })
        $row = [pscustomobject]@{ IPv4 = '10.10.50.5'; IfIndex = 5; Current = 'Port1' }
        $s = @(Save-PortIpConfig -Rows @($row))
        @($s[0].Addresses).Count | Should -Be 1
        $s[0].Addresses[0].Ip | Should -Be '10.10.50.5'
        $s[0].Addresses[0].Prefix | Should -Be 24
        $s[0].Gateway | Should -Be '10.10.50.1'
        @($s[0].Dns) | Should -Be @('10.10.50.2')
        $s[0].Dhcp | Should -BeFalse
    }
}
