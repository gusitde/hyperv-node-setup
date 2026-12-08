# Helpers of the switch tests (step 1.6, address safety, undo, team of two ports). ASCII only.
# A world flag of its own: $global:HVVlanNoBack = @('Port1') makes a driver VLAN written back on that port
# (a value above 0) not stick, as when Windows ignores the write; writing 0 still works.

function global:Install-HVMocksExtraSwitch {
    $global:HVVlanNoBack = @()
    Mock Set-NetAdapterAdvancedProperty {
        Add-HVCall 'Set-NetAdapterAdvancedProperty'
        if (@($global:HVVlanNoBack) -contains "$Name" -and [int]$RegistryValue -gt 0) { return }
        $global:HVWorld.Vlan["$Name"] = "$RegistryValue"
    }
}

# The settings of a phase 1 run that goes to the switch step: the ISO is a real file in the test folder.
function global:Get-HVSwitchCfg {
    param([hashtable]$Extra = @{})
    $iso = New-HVIso -Dir (Get-HVFolder)
    return (New-HVCfg -Extra (@{ IsoPath = $iso } + $Extra))
}

# Phase 1 with a session that can ask and says yes to every question; returns the exit code.
function global:Invoke-HVSwitchPhase {
    param([hashtable]$Extra = @{})
    Set-HVDefaultAnswer 'yes'
    return (Get-HVExit (Invoke-PhaseSetup -Cfg (Get-HVSwitchCfg -Extra $Extra)))
}

# The field case of a team: Port1 carries the host address and driver VLAN 125, Port2 has no address and VLAN 50.
function global:Set-HVTeamOneAddress { Set-HVOneIp; $global:HVWorld.Vlan = @{ Port1 = '125'; Port2 = '50' } }

# Both ports carry an address: Port2 has its own address (192.168.1.10) on VLAN 50.
function global:Set-HVTeamTwoAddresses { $global:HVWorld.Vlan = @{ Port1 = '125'; Port2 = '50' } }

# The two ports of a team, as the settings give them.
function global:Get-HVTeamExtra { param([hashtable]$More = @{}) return (@{ NetAdapterName = @('Port1', 'Port2') } + $More) }
