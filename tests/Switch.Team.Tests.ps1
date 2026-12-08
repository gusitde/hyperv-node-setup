# Step 1.6, a team of two ports (SET): the host's card is tied to each port in turn and the gateway must answer
# through each; the tie is removed again in every case. A port whose physical switch port does not carry the
# host's network is found now, not at the first failover. A session that can ask says yes to every question.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch team: every port is tested by itself' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        Set-HVTeamOneAddress
    }

    It 'both ports answer: the step is OK, the card was tied once to each port and the tie removed once' {
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 2
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 1
        Should -Invoke Set-VMNetworkAdapterTeamMapping -Times 1 -Exactly -ParameterFilter {
            $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $PhysicalNetAdapterName -eq 'Port1'
        }
        Should -Invoke Set-VMNetworkAdapterTeamMapping -Times 1 -Exactly -ParameterFilter {
            $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $PhysicalNetAdapterName -eq 'Port2'
        }
        $global:HVWorld.TeamMapped | Should -Be ''
        (Get-HVLineMatch '^OK 1\.6 Switch done').Count | Should -Be 1
        (Get-HVLineMatch 'not tested one by one').Count | Should -Be 0
        (Get-HVLineMatch '^WARN 1\.6').Count | Should -Be 0
    }
    It 'the test comes after the proof that the address and the gateway are back, and no sleep is spent' {
        $null = Invoke-HVSwitchPhase (Get-HVTeamExtra)
        $c = @($global:HVCalls)
        [array]::IndexOf($c, 'Set-VMNetworkAdapterTeamMapping') | Should -BeGreaterThan ([array]::IndexOf($c, 'New-VMSwitch'))
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
    It 'the gateway does not answer through the second port: the step fails with the sentence that names the port, exit 3' {
        $global:HVWorld.MoveIp = $true
        $global:HVWorld.GwDownOnPort = 'Port2'
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 3
        $fail = '^FAIL Step 1\.6 Switch failed: the host.s network did not come back through the switch '
        $why = '\(the gateway 10\.10\.50\.1 does not answer through Port2 alone: '
        $port = 'the physical switch port of Port2 does not carry the host.s network\)'
        (Get-HVLineMatch ($fail + $why + $port)).Count | Should -Be 1
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 6 -Because 'Wait-Gateway waits 30 s through Port2 only'
        (Get-HVConsoleMatch '^  1\.6 +Switch +FAIL +\d\d:\d\d').Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 0
    }
    It 'the gateway fails through the second port: the switch is removed, the ports are as before, the tie is removed' {
        $global:HVWorld.MoveIp = $true
        $global:HVWorld.GwDownOnPort = 'Port2'
        $null = Invoke-HVSwitchPhase (Get-HVTeamExtra)
        Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 1
        $global:HVWorld.TeamMapped | Should -Be ''
        $global:HVWorld.Vlan['Port1'] | Should -Be '125'
        $global:HVWorld.Vlan['Port2'] | Should -Be '50'
        Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '10.10.50.5' -and $InterfaceIndex -eq 5 }
        @($global:HVWorld.Switches).Count | Should -Be 0
        $undone = 'The switch was removed again\. The ports are as they were before \(driver VLAN and address\)\. '
        (Get-HVLineMatch ($undone + 'Check that the physical switch ports carry VLAN 50 and 125 tagged')).Count | Should -Be 1
    }
    It 'the gateway fails through the first port: the second port is never tried' {
        $global:HVWorld.GwDownOnPort = 'Port1'
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 3
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 1
        (Get-HVLineMatch 'does not answer through Port1 alone').Count | Should -Be 1
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 1
    }
    It 'two addresses on the team: the card of the switch is tested through each port too' {
        Set-HVTeamTwoAddresses
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 2
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 1
    }
}

Describe 'Switch team: when the ports cannot be tested one by one the step goes on with a note' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
        Set-HVTeamOneAddress
        $script:Untested = '^WARN the two ports of the team were not tested one by one \((.*)\): check that both physical switch ports carry the same VLANs$'
    }

    It 'the mapping command throws: the step succeeds with the note, nothing was tied so nothing is untied, no gateway failure' {
        $global:HVWorld.TeamMapFails = $true
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        $w = @(Get-HVLineMatch $script:Untested)
        $w.Count | Should -Be 1
        $w[0] | Should -Match 'The team mapping could not be set on this host card\.'
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 1 -Because 'the first port already shows that it cannot be done'
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 0 -Because 'the host card was never tied to a port'
        Get-HVCallCount 'Remove-VMSwitch' | Should -Be 0
        (Get-HVLineMatch '^OK 1\.6 Switch done').Count | Should -Be 1
    }
    It 'no default gateway before the switch: the note, no tie at all, and the network is checked by the address only' {
        $global:HVWorld.Routes = @()
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        (Get-HVLineMatch '^WARN the two ports of the team were not tested one by one \(no default gateway answered before the switch\)').Count |
            Should -Be 1
        (Get-HVLineMatch "^WARN the host.s network was checked by its address only: no default gateway answered before the switch").Count | Should -Be 1
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 0
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 0
    }
    It 'a gateway that does not answer before the switch counts as none: the same note' {
        $global:HVWorld.GwUp = $false
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        (Get-HVLineMatch 'not tested one by one \(no default gateway answered before the switch\)').Count | Should -Be 1
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 0
    }
    It 'a switch without the host address on its ports (no host card) and two ports: the note says the host has no card' {
        $global:HVWorld.IPs = @()
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        (Get-HVLineMatch 'not tested one by one \(the host has no card on this switch\)').Count | Should -Be 1
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $AllowManagementOS -eq $false -and $EnableEmbeddedTeaming -eq $true }
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 0
        (Get-HVLineMatch 'checked by its address only').Count | Should -Be 0
    }
    It 'a Windows without the mapping command: the note says so' {
        Hide-HVCommand 'Set-VMNetworkAdapterTeamMapping'
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        (Get-HVLineMatch 'not tested one by one \(this Windows has no command for it\)').Count | Should -Be 1
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 0
    }
    It 'one port: no team test at all and no note' {
        Invoke-HVSwitchPhase @{ NetAdapterName = @('Port1') } | Should -Be 0
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 0
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 0
        (Get-HVLineMatch 'not tested one by one').Count | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $null -eq $EnableEmbeddedTeaming -or $EnableEmbeddedTeaming -eq $false }
    }
}
