# Step 1.6, after the switch is made: the proof that the host's own network is back through it,
# and through each port of a team.

# Windows moves the address of the first port to the host's card when the switch is made. Waits
# up to 20 s for it there. Returns $true when every address is on the card.
function Wait-HostAddress {
    param($Cfg, [string[]]$Ips)
    for ($i = 0; $i -lt 4; $i++) {
        $now = @(Get-HostCardAddresses -Cfg $Cfg)
        if (@($Ips | Where-Object { $now -notcontains $_ }).Count -eq 0) { return $true }
        Start-Sleep -Seconds 5
    }
    return $false
}

# Where Windows did not move the host's address to its card on the switch, the saved settings of
# the first port are written to the card. Returns a note about it, or ''.
function Restore-HostCardAddress {
    param($Cfg, $Facts)
    if (Wait-HostAddress -Cfg $Cfg -Ips $Facts.Ips) { return '' }
    $index = @(Get-HostCardIndex $Cfg) | Select-Object -First 1
    $first = $Facts.Rows[0]
    $main = @($Facts.Saved | Where-Object { [int]$_.IfIndex -eq [int]$first.IfIndex }) | Select-Object -First 1
    if (-not $index -or -not $main) { return '' }
    $copy = [pscustomobject]@{
        Name = "vEthernet ($($Cfg.SwitchName))"; IfIndex = [int]$index; Dhcp = $main.Dhcp
        Addresses = @($main.Addresses); Gateway = $main.Gateway; Dns = @($main.Dns)
    }
    $null = Restore-PortIpConfig -Saved @($copy)
    return "Windows did not move the host's address to its card on the switch: it was written there from the saved settings of $($first.Current)"
}

# Waits up to 30 s for the gateway to answer (the physical switch learns the new path first).
function Wait-Gateway {
    param([string]$Address)
    for ($i = 0; $i -lt 6; $i++) {
        if (Test-Gateway $Address) { return $true }
        Start-Sleep -Seconds 5
    }
    return $false
}

# One port of the team: the host's card is tied to it, and the gateway must answer. Returns ''
# when it does, and 'untested: <why>' when the card could not be tied to the port. Throws when the
# gateway does not answer through this port alone.
function Test-TeamMember {
    param([hashtable]$Card, [string]$Port, [string]$Gateway)
    try { Set-VMNetworkAdapterTeamMapping @Card -PhysicalNetAdapterName $Port -ErrorAction Stop }
    catch { return "untested: $(("$($_.Exception.Message)" -split "`r?`n")[0])" }
    Write-Line 'INFO' "Testing the gateway through $Port alone (up to 30 s)."
    if (Wait-Gateway -Address $Gateway) { return '' }
    throw "the gateway $Gateway does not answer through $Port alone: the physical switch port of $Port does not carry the host's network"
}

# Unties the host's card from the port it was tested on. Returns '' or, when that did not work, the
# note that says how to do it by hand: a card that stays tied to one port does not fail over.
function Remove-TeamMapping {
    param([hashtable]$Card)
    try { Remove-VMNetworkAdapterTeamMapping @Card -ErrorAction Stop; return '' }
    catch {
        $why = ("$($_.Exception.Message)" -split "`r?`n")[0]
        return ("the host's card could not be untied from the port it was tested on ($why): run Remove-VMNetworkAdapterTeamMapping " +
            "-ManagementOS -VMNetworkAdapterName '$($Card.VMNetworkAdapterName)', or the team does not fail over for the host")
    }
}

# A team of two ports: the host's card is tied to each port in turn, and the gateway must answer
# through each. A port whose physical switch port does not carry the host's network is found now,
# not at the first failover. The tie is taken away again in every case.
# Returns the notes: why the ports could not be tested one by one, and a tie that could not be
# taken away. Throws when a port fails.
function Test-TeamMembers {
    param($Cfg, $Facts)
    if (@($Facts.Rows).Count -lt 2) { return @() }
    $untested = 'the two ports of the team were not tested one by one ({0}): check that both physical switch ports carry the same VLANs'
    if (-not $Facts.HostCard) { return @($untested -f 'the host has no card on this switch') }
    if (-not $Facts.Gateway) { return @($untested -f 'no default gateway answered before the switch') }
    if (-not (Get-Command -Name Set-VMNetworkAdapterTeamMapping -ErrorAction SilentlyContinue)) { return @($untested -f 'this Windows has no command for it') }
    $card = @{ ManagementOS = $true; VMNetworkAdapterName = $Cfg.SwitchName }
    $test = @{ Note = ''; Stuck = ''; Tied = 0 }
    try {
        foreach ($r in $Facts.Rows) {
            $result = Test-TeamMember -Card $card -Port $r.Current -Gateway $Facts.Gateway
            if ($result) { $test.Note = ($untested -f $result.Substring(10)); break }
            $test.Tied++
        }
    }
    finally {
        if ($test.Tied -gt 0 -or -not $test.Note) { $test.Stuck = Remove-TeamMapping -Card $card }
    }
    return @(@($test.Note, $test.Stuck) | Where-Object { $_ })
}

# After New-VMSwitch: the VLAN move, a second address on its own host card, then the proof: the
# host's address on its card, the gateway through the switch, and through each port of a team.
# Throws with the reason; returns the notes for the operator.
function Complete-NodeSwitch {
    param($Cfg, $Facts)
    Complete-SwitchVlan -Cfg $Cfg -Rows $Facts.Rows -Vlan $Facts.Vlan -HostCard $Facts.HostCard
    foreach ($x in $Facts.Extra) {
        Add-PortHostCard -Cfg $Cfg -Row $x -Saved (@($Facts.Saved | Where-Object { [int]$_.IfIndex -eq [int]$x.IfIndex }) | Select-Object -First 1)
    }
    $notes = @()
    if ($Facts.HostCard) {
        Write-Line 'INFO' ("The switch is made. The host's network is proven through it now; that can take up to three minutes. " +
            'If it does not come back, or if you stop the wizard now, the switch is removed again by itself.')
        $notes += Restore-HostCardAddress -Cfg $Cfg -Facts $Facts
        $why = Wait-HostNetwork -Cfg $Cfg -Ips $Facts.Ips -Gateway $Facts.Gateway
        if ($why) { throw $why }
    }
    $notes += Test-TeamMembers -Cfg $Cfg -Facts $Facts
    $byAddress = "the host's network was checked by its address only: no default gateway answered before the switch"
    if ($Facts.HostCard -and -not $Facts.Gateway) { $notes += $byAddress }
    return @($notes | Where-Object { $_ })
}
