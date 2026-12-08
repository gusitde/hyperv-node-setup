# Step 1.6 on a switch that exists: the VLAN move that an earlier run left half done is finished (the host card
# gets the VLAN, the drivers lose it), and the host card rules around it. A session that can ask says yes.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch: finishing the VLAN move on a switch that exists' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Add-HVEndState -W $global:HVWorld
        $W = $global:HVWorld
        $W.Vlan = @{ Port1 = '20' }
        $W.HostCards = @([pscustomobject]@{ Name = 'ExtSwitch' })
        $card = New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 99 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-99' -Pnp 'ROOT\VMS_MP'
        $W.VirtAdapters = @($card)
        $W.IPs = @($W.IPs) + [pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 99 }
        $W.Routes = @($W.Routes) + [pscustomobject]@{ InterfaceIndex = 99; NextHop = '10.10.50.1'; RouteMetric = 10 }
        $script:Move = @{ MigrationNetwork = '10.10.50.0/24' }
    }

    It 'a switch with a host card and drivers still on VLAN 20: the card VLAN, then the drivers cleared, exit 0' {
        Invoke-HVSwitchPhase $script:Move | Should -Be 0
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter {
            $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $VlanId -eq 20
        }
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 0 }
        (Get-HVLineMatch '^OK 1\.6 Switch done \(VLAN move finished\)').Count | Should -Be 1
        (Get-HVLineMatch "^INFO The driver VLAN is 0 now on Port1 \(was 20\); the switch carries the VLANs: VLAN 20 on the host's virtual card").Count |
            Should -Be 1
        $global:HVWorld.Vlan['Port1'] | Should -Be '0'
    }
    It 'a host card that already carries a VLAN: nothing to finish, no change' {
        $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 20 })
        Invoke-HVSwitchPhase $script:Move | Should -Be 0
        (Get-HVLineMatch 'finish the VLAN move').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the gateway does not come back: the host card is untagged again, the driver VLAN put back, exit 3' {
        $global:HVWorld.GwBreaksOnVlan = $true
        Invoke-HVSwitchPhase $script:Move | Should -Be 3
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -ParameterFilter { $ManagementOS -and $Untagged }
        $global:HVWorld.Vlan['Port1'] | Should -Be '20'
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
        $said = 'finishing the VLAN move did not work \(the gateway .* does not answer through the switch after 120 s\)\. ' +
            'The VLAN is back in the drivers of the ports\. Check that the physical switch ports carry VLAN 20 tagged'
        (Get-HVLineMatch $said).Count | Should -Be 1
    }
    It 'the gateway is tested before the move' {
        $null = Invoke-HVSwitchPhase $script:Move
        $c = @($global:HVCalls)
        [array]::IndexOf($c, 'Test-Connection') | Should -BeLessThan ([array]::IndexOf($c, 'Set-VMNetworkAdapterVlan'))
    }
    It 'over a remote session with no host card on the switch the finish is not refused' {
        $global:HVRemote = $true; $global:HVWorld.HostCards = @(); $global:HVWorld.VirtAdapters = @()
        Invoke-HVSwitchPhase $script:Move | Should -Be 0
        Get-HVCallCount 'Set-NetAdapterAdvancedProperty' | Should -Be 1
    }
    It 'file mode, VMVlanId not given: it is taken from the host card access VLAN with an INFO line' {
        $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 20 })
        $cfg = Get-HVSwitchCfg $script:Move
        $null = Get-HVExit (Invoke-PhaseSetup -Cfg $cfg)
        $cfg.VMVlanId | Should -Be 20
        (Get-HVLineMatch "^INFO VMVlanId: VLAN 20 of the host's card on 'ExtSwitch'").Count | Should -Be 1
    }
    It 'a given VMVlanId (also 0) is kept' {
        $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 20 })
        $cfg = Get-HVSwitchCfg ($script:Move + @{ VMVlanId = 0 })
        $null = Get-HVExit (Invoke-PhaseSetup -Cfg $cfg)
        $cfg.VMVlanId | Should -Be 0
        (Get-HVLineMatch 'VMVlanId: VLAN').Count | Should -Be 0
    }
}

Describe 'Switch: Complete-SwitchVlan' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'Vlan 0 still clears driver VLANs; no host card says the VMs only; nothing is printed when nothing was cleared' {
        $global:HVWorld.Vlan = @{ Port1 = '125'; Port2 = '0' }
        $rows = @(Get-PortPlan)
        $cfg = New-HVCfg
        Complete-SwitchVlan -Cfg $cfg -Rows $rows -Vlan 0 -HostCard $false
        Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 0 }
        Get-HVCallCount 'Set-VMNetworkAdapterVlan' | Should -Be 0
        $info = '^INFO The driver VLAN is 0 now on Port1 \(was 125\); the switch carries the VLANs: the VMs only \(no host card on this switch\)\.$'
        (Get-HVLineMatch $info).Count | Should -Be 1
        $global:HVLines.Clear()
        Complete-SwitchVlan -Cfg $cfg -Rows $rows -Vlan 125 -HostCard $true
        (Get-HVLineMatch '^INFO The driver VLAN').Count | Should -Be 0
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $ManagementOS -and $VlanId -eq 125 }
    }
    It 'Undo-NodeSwitch has no -Vlan parameter' {
        (Get-Command Undo-NodeSwitch).Parameters.ContainsKey('Vlan') | Should -BeFalse
    }
}
