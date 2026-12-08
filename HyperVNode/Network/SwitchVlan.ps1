# Step 1.6, the VLAN move: the host's VLAN goes from the drivers of the ports to the host's card on
# the switch, for a new switch and for a move that an earlier run left half done, and back again
# when it does not end well.

# The VLAN ID of the host's card on the switch when that card carries one (mode Access), else 0.
function Get-HostCardVlanId {
    param($Cfg)
    $rows = @(Get-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -ErrorAction SilentlyContinue |
            Where-Object { "$($_.OperationMode)" -eq 'Access' -and [int]$_.AccessVlanId -gt 0 })
    if ($rows.Count -gt 0) { return [int]$rows[0].AccessVlanId }
    return 0
}

# The VLAN move: the host's card on the switch gets the VLAN, then the ports' driver VLAN goes to 0.
# Also finishes a move that an earlier run left half done.
function Complete-SwitchVlan {
    param($Cfg, [object[]]$Rows, [int]$Vlan, [bool]$HostCard)
    if ($HostCard -and $Vlan -gt 0) {
        $null = Set-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -Access -VlanId $Vlan -ErrorAction Stop
    }
    $cleared = @()
    foreach ($r in $Rows) {
        $now = (Get-PortVlanInfo $r.Current).Vlan
        if ($now -gt 0) {
            $null = Set-NetAdapterAdvancedProperty -Name $r.Current -RegistryKeyword $r.VlanKeyword -RegistryValue 0 -ErrorAction Stop
            $cleared += "$($r.Current) (was $now)"
        }
    }
    if ($cleared.Count -eq 0) { return }
    $to = 'the VMs only (no host card on this switch)'
    if ($HostCard -and $Vlan -gt 0) { $to = "VLAN $Vlan on the host's virtual card on '$($Cfg.SwitchName)'" }
    Write-Line 'INFO' "The driver VLAN is 0 now on $($cleared -join ', '); the switch carries the VLANs: $to."
}

# Puts the driver VLAN back on the ports that carried one and lost it, and reads it back. A port
# that still carries its VLAN is not written to: writing a driver setting restarts the port.
# Returns the ports where the VLAN is not back.
function Restore-PortVlan {
    param([object[]]$Rows)
    $left = @()
    foreach ($r in @($Rows | Where-Object { [int]$_.Vlan -gt 0 })) {
        if ([int](Get-PortVlanInfo $r.Current).Vlan -eq [int]$r.Vlan) { continue }
        Set-NetAdapterAdvancedProperty -Name $r.Current -RegistryKeyword $r.VlanKeyword -RegistryValue ([int]$r.Vlan) -ErrorAction SilentlyContinue
        if ([int](Get-PortVlanInfo $r.Current).Vlan -ne [int]$r.Vlan) { $left += "$($r.Current) (VLAN $($r.Vlan))" }
    }
    return $left
}

# The undo of a VLAN move that did not end well: the host's card loses the VLAN, the drivers of the
# ports get it back, and it is read back there before it is said. After Ctrl+C it is printed here.
function Undo-SetupVlanMove {
    param($Cfg, $Rows, $Run)
    Set-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -Untagged -ErrorAction SilentlyContinue
    $left = @(Restore-PortVlan -Rows $Rows)
    $Run.Undo = 'The VLAN is back in the drivers of the ports.'
    if ($left.Count -gt 0) { $Run.Undo = "The VLAN is NOT back on $($left -join ', '): set it from the iDRAC console." }
    if (-not $Run.Why) { Write-Line 'WARN' "Finishing the VLAN move was stopped on the way. $($Run.Undo)" }
}

# Finishes the VLAN move on a switch that exists: the host's card gets the VLAN, the drivers of the
# ports lose it. When the gateway answered before and does not answer after, when a change fails, or
# when the step is stopped with Ctrl+C, the VLAN is put back on the ports (in the finally block).
function Complete-SetupVlanMove {
    param($Cfg, $FinishRows, $FinishCard)
    $fv = [int]$FinishRows[0].Vlan
    $gw = ''
    if ($FinishCard) {
        $gw = Get-PortGateway -Index @(Get-HostCardIndex $Cfg)
        if ($gw -and -not (Test-Gateway $gw)) { $gw = '' }
    }
    $run = @{ Done = $false; Why = ''; Undo = '' }
    try {
        Complete-SwitchVlan -Cfg $Cfg -Rows $FinishRows -Vlan $fv -HostCard $FinishCard
        $why = ''
        if ($FinishCard -and $gw) { $why = Wait-HostNetwork -Cfg $Cfg -Ips @() -Gateway $gw }
        if ($why) { throw $why }
        $run.Done = $true
    }
    catch { $run.Why = ("$($_.Exception.Message)" -split "`r?`n")[0] }
    finally {
        if (-not $run.Done) { Undo-SetupVlanMove -Cfg $Cfg -Rows $FinishRows -Run $run }
    }
    if ($run.Done) { return }
    throw "finishing the VLAN move did not work ($($run.Why)). $($run.Undo) Check that the physical switch ports carry VLAN $fv tagged (trunk)."
}
