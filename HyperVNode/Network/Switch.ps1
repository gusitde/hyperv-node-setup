# Step 1.6: making the virtual switch (a team of two ports), and its undo. The VLAN move is in
# SwitchVlan; what proves the host's network afterwards is in SwitchNetwork.

# The network card that Windows shows for a host card on the switch: found by the device id of the
# card that was just made, or else by its name "vEthernet (<name>)". Waits up to 60 s for it.
function Wait-HostCard {
    param([string]$Name, [string]$DeviceId)
    for ($i = 0; $i -lt 12; $i++) {
        $all = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue)
        $card = @($all | Where-Object { $DeviceId -and "$($_.DeviceID)" -eq $DeviceId }) | Select-Object -First 1
        if (-not $card) { $card = @($all | Where-Object { "$($_.Name)" -eq "vEthernet ($Name)" }) | Select-Object -First 1 }
        if ($card) { return $card }
        Start-Sleep -Seconds 5
    }
    return $null
}

# A second address on the team (the other port carried one too): it gets its own host card on the
# switch, named after its port, with that port's driver VLAN and its saved IPv4 settings. Throws when
# the address does not come up there.
function Add-PortHostCard {
    param($Cfg, $Row, $Saved)
    $name = "$($Row.Target)"
    if (-not $name) { $name = "$($Row.Current)" }
    $made = Add-VMNetworkAdapter -ManagementOS -Name $name -SwitchName $Cfg.SwitchName -PassThru -ErrorAction Stop
    if ([int]$Row.Vlan -gt 0) { $null = Set-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $name -Access -VlanId ([int]$Row.Vlan) -ErrorAction Stop }
    $card = Wait-HostCard -Name $name -DeviceId "$(@($made)[0].DeviceId)"
    if (-not $card) { throw "the host card 'vEthernet ($name)' for the address of $name did not appear" }
    $copy = [pscustomobject]@{
        Name = "$($card.Name)"; IfIndex = [int]$card.ifIndex; Dhcp = $Saved.Dhcp
        Addresses = @($Saved.Addresses); Gateway = $Saved.Gateway; Dns = @($Saved.Dns)
    }
    $missing = @(Restore-PortIpConfig -Saved @($copy))
    if ($missing.Count -gt 0) { throw "the address $($missing -join ', ') did not come up on its own host card" }
    $how = "$($Row.IPv4)"
    if ($Saved.Dhcp) { $how = 'DHCP (the new card asks for its own lease)' }
    Write-Line 'INFO' "The address of $name ($how) is on its own host card '$($card.Name)' on '$($Cfg.SwitchName)' now."
}

# The sentence for ports that are as before. A port with DHCP only had DHCP switched on again: which
# address it gets is not read back, and the sentence says so.
function Get-UndoPortsText {
    param([object[]]$Saved)
    $dhcp = @($Saved | Where-Object { $_.Dhcp } | ForEach-Object { $_.Name })
    if ($dhcp.Count -eq 0) { return ' The ports are as they were before (driver VLAN and address).' }
    return " The driver VLAN is as before, and DHCP is on again on $($dhcp -join ', ') (the address it gets was not checked)."
}

# Takes a switch whose network did not come back away again, gives the ports their VLAN back and
# puts the saved address on its port. Returns what really happened, in sentences: each part is
# read back before it is said.
function Undo-NodeSwitch {
    param($Cfg, [object[]]$Rows, [object[]]$Saved)
    $said = 'No switch was left behind.'
    if ((Get-SwitchState $Cfg) -ne 'absent') {
        try { Remove-VMSwitch -Name $Cfg.SwitchName -Force -ErrorAction Stop }
        catch {
            return "The switch could NOT be removed ($($_.Exception.Message)): from the iDRAC console run Remove-VMSwitch -Name '$($Cfg.SwitchName)' -Force."
        }
        $said = 'The switch was removed again.'
    }
    $vlanLeft = @(Restore-PortVlan -Rows $Rows)
    $missing = @(Restore-PortIpConfig -Saved $Saved)
    if ($vlanLeft.Count -gt 0) { $said += " The driver VLAN is NOT back on $($vlanLeft -join ', '): set it from the iDRAC console." }
    if ($missing.Count -gt 0) { $said += " The address $($missing -join ', ') is NOT back: set it from the iDRAC console." }
    if ($vlanLeft.Count -eq 0 -and $missing.Count -eq 0) { $said += Get-UndoPortsText -Saved $Saved }
    return $said
}

# After a stop while New-VMSwitch itself ran: the stop ends the wait of the command, not the work
# of the Hyper-V service, so the switch can still appear some seconds later. Looks for it for up
# to 30 s. Returns $true when the switch is there.
function Wait-LateSwitch {
    param($Cfg)
    for ($i = 0; $i -lt 6; $i++) {
        if ((Get-SwitchState $Cfg) -ne 'absent') { return $true }
        Start-Sleep -Seconds 5
    }
    return $false
}

# The undo of a switch step that did not end well, on every way out of it: an error, or the
# operator's Ctrl+C. After Ctrl+C nothing can be said by an error any more, so what is undone is
# printed here: one line before the undo (a second Ctrl+C would cut it short), one line after it.
# A stop while the switch was being made waits for a switch that Hyper-V finishes late, and says
# what to do if one appears even later.
function Undo-NodeSwitchRun {
    param($Cfg, $Facts, $Run)
    $stopped = (-not $Run.Why)
    $late = ''
    $advice = " If a switch named '$($Cfg.SwitchName)' still appears later (Get-VMSwitch), remove it from the iDRAC console: " +
        "Remove-VMSwitch -Name '$($Cfg.SwitchName)' -Force."
    if ($stopped) {
        Write-Line 'WARN' 'The switch step was stopped: it is undone now. Wait for the next line (up to a minute); do not press Ctrl+C again.'
        if (-not $Run.Made -and -not (Wait-LateSwitch -Cfg $Cfg)) { $late = $advice }
    }
    $Run.Undo = Undo-NodeSwitch -Cfg $Cfg -Rows $Facts.Rows -Saved $Facts.Saved
    if ($stopped) { Write-Line 'WARN' "The switch step was stopped before the host's network was proven. $($Run.Undo)$late" }
}

# What New-NodeSwitch reads before it changes anything: the marked ports in the order the switch
# takes them (Rows), the host's VLAN (Vlan), the addresses of the first port (Ips; with one or more
# the host gets a card on the switch: HostCard), the other ports that carry an address (Extra), the
# IPv4 settings kept for the undo (Saved) and the default gateway when it answers now (Gateway).
function Get-NodeSwitchFacts {
    param($Cfg, [object[]]$Plan)
    # The port with the host's address goes first: Windows moves the first port's address to the host's card.
    $rows = @(Get-SwitchRows -Cfg $Cfg -Plan $Plan)
    $vlan = Get-HostVlan -Cfg $Cfg -Plan $Plan
    $main = @($rows | Select-Object -First 1 | Where-Object { $_.IPv4 })
    $extra = @($rows | Select-Object -Skip 1 | Where-Object { $_.IPv4 })
    $ips = @($main | ForEach-Object { "$($_.IPv4)".Split(',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $hostCard = ($ips.Count -gt 0)
    $saved = @(Save-PortIpConfig -Rows $rows)
    $gw = ''
    if ($hostCard) {
        $gw = Get-PortGateway -Index @($rows | ForEach-Object { $_.IfIndex })
        if ($gw -and -not (Test-Gateway $gw)) { $gw = '' }
    }
    return @{ Rows = $rows; Vlan = $vlan; Extra = $extra; Ips = $ips; HostCard = $hostCard; Saved = $saved; Gateway = $gw }
}

# The advice that ends the message when the network did not come back: the driver VLANs of the
# marked ports, which the physical switch ports must carry tagged. '' when no port has a VLAN.
function Get-SwitchTrunkHint {
    param([object[]]$Rows)
    $hint = ''
    $vl = @($Rows | ForEach-Object { [int]$_.Vlan } | Where-Object { $_ -gt 0 } | Sort-Object -Unique)
    if ($vl.Count -gt 0) { $hint = " Check that the physical switch ports carry VLAN $($vl -join ' and ') tagged (trunk), then choose phase 1 again." }
    return $hint
}

# Makes the switch. The host gets a card on it only when the chosen ports carry its address; then
# its VLAN moves to that card, and the host's address and gateway must come back within 120 s,
# through each port of a team. When any of that fails, also the making itself, or when the step is
# stopped with Ctrl+C on the way, the switch is taken away again and the VLAN and the address are
# put back: the undo is in the finally block, which also runs when the step is stopped.
# Returns the notes for the operator (an empty list when there is none).
function New-NodeSwitch {
    param($Cfg, [object[]]$Plan)
    $facts = Get-NodeSwitchFacts -Cfg $Cfg -Plan $Plan
    $run = @{ Done = $false; Made = $false; Stage = 'the switch could not be made'; Why = ''; Undo = ''; Notes = @() }
    try {
        $p = @{ Name = $Cfg.SwitchName; NetAdapterName = @($facts.Rows | ForEach-Object { $_.Current }); AllowManagementOS = $facts.HostCard }
        if ($facts.Rows.Count -gt 1) { $p['EnableEmbeddedTeaming'] = $true }
        $null = New-VMSwitch @p -ErrorAction Stop
        $run.Made = $true
        $run.Stage = "the host's network did not come back through the switch"
        $run.Notes = @(Complete-NodeSwitch -Cfg $Cfg -Facts $facts)
        $run.Done = $true
    }
    catch { $run.Why = ("$($_.Exception.Message)" -split "`r?`n")[0] }
    finally {
        if (-not $run.Done) { Undo-NodeSwitchRun -Cfg $Cfg -Facts $facts -Run $run }
    }
    if (-not $run.Done) { throw "$($run.Stage) ($($run.Why)). $($run.Undo)$(Get-SwitchTrunkHint -Rows $facts.Rows)" }
    return $run.Notes
}
