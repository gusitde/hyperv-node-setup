# The port plan: every physical port of the server with the number and the name it gets.

# The hardware data (PCI place) of every network card, by the card's description.
function Get-PortPlanHardware {
    $hw = @{}
    foreach ($h in @(Get-NetAdapterHardwareInfo -ErrorAction SilentlyContinue)) { $hw["$($h.InterfaceDescription)"] = $h }
    return $hw
}

# The name of the virtual switch a card is bound to, by the card's description. Empty while the
# Hyper-V commands are not there yet.
function Get-PortPlanSwitches {
    $bound = @{}
    if (Get-Command -Name Get-VMSwitch -ErrorAction SilentlyContinue) {
        foreach ($sw in @(Get-VMSwitch -ErrorAction SilentlyContinue)) {
            $cards = @(@($sw.NetAdapterInterfaceDescriptions) + @($sw.NetAdapterInterfaceDescription) | Where-Object { $_ })
            foreach ($d in $cards) { $bound["$d"] = "$($sw.Name)" }
        }
    }
    return $bound
}

# The name of the Windows NIC team (LBFO) a card is a member of, by the card's description.
function Get-PortPlanTeams {
    $team = @{}
    if (Get-Command -Name Get-NetLbfoTeamMember -ErrorAction SilentlyContinue) {
        foreach ($m in @(Get-NetLbfoTeamMember -ErrorAction SilentlyContinue)) { $team["$($m.InterfaceDescription)"] = "$($m.Team)" }
    }
    return $team
}

# One row of the plan for a physical port, still without its number and new name. Key gives the
# hardware order: the PCI place when the card has full PCI data, otherwise the MAC after all others.
function New-PortPlanRow {
    param($Nic, [hashtable]$Hardware, [hashtable]$Bound, [hashtable]$Team)
    $h = $Hardware["$($Nic.InterfaceDescription)"]
    $key = 'zzzzz-' + "$($Nic.MacAddress)"
    $loc = ''
    if ($h) {
        $f = @((Get-ObjProp $h @('SegmentNumber', 'Segment')), (Get-ObjProp $h @('BusNumber', 'Bus')),
            (Get-ObjProp $h @('DeviceNumber', 'Device')), (Get-ObjProp $h @('FunctionNumber', 'Function')))
        if (@($f | Where-Object { $null -eq $_ }).Count -eq 0) {
            $key = '{0:D5}-{1:D5}-{2:D5}-{3:D5}' -f [int]$f[0], [int]$f[1], [int]$f[2], [int]$f[3]
            $loc = 'PCI {0}:{1}:{2}' -f $f[1], $f[2], $f[3]
        }
    }
    $ips = @(Get-NetIPAddress -InterfaceIndex $Nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { Test-RealAddress $_ } |
            ForEach-Object { "$($_.IPAddress)" })
    $vi = Get-PortVlanInfo "$($Nic.Name)"
    return [pscustomobject]@{
        Key = $key; Number = 0; Target = ''; Current = "$($Nic.Name)"; Old = ''; Card = "$($Nic.InterfaceDescription)"
        Mac = "$($Nic.MacAddress)"; IfIndex = [int]$Nic.ifIndex; Status = "$($Nic.Status)"; Speed = "$($Nic.LinkSpeed)"
        Location = $loc; IPv4 = ($ips -join ', '); Vlan = [int]$vi.Vlan; VlanKeyword = $vi.Keyword
        Bound = "$($Bound["$($Nic.InterfaceDescription)"])"; Team = "$($Team["$($Nic.InterfaceDescription)"])"
    }
}

# Gives every row its number and its new name: a port already named PortN keeps N (of two rows that
# claim the same number the first one keeps it), the others get the free numbers in the order of Key.
function Set-PortPlanNumbers {
    param([object[]]$Rows)
    $taken = @{}
    foreach ($r in $Rows) {
        if ($r.Current -match '^Port([1-9]\d*)$') {
            $num = [int]$Matches[1]
            if (-not $taken.ContainsKey($num)) { $taken[$num] = $true; $r.Number = $num; $r.Target = $r.Current }
        }
    }
    $next = 1
    foreach ($r in @($Rows | Where-Object { $_.Number -eq 0 } | Sort-Object Key)) {
        while ($taken.ContainsKey($next)) { $next++ }
        $taken[$next] = $true; $r.Number = $next; $r.Target = 'Port{0}' -f $next
    }
}

# Every physical port of the server with the name it gets. A port already named PortN keeps that
# name, so the numbers stay the same from run to run; the others get the free numbers in hardware
# order (PCI segment, bus, device, function; ports without full PCI data after them, by MAC).
# The iDRAC USB card (Remote NDIS) and other USB cards are left out.
function Get-PortPlan {
    $nics = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object {
            "$($_.PnPDeviceID)" -notlike 'USB\*' -and "$($_.InterfaceDescription)" -notmatch 'Remote NDIS|USB' })
    $hw = Get-PortPlanHardware
    $bound = Get-PortPlanSwitches
    $team = Get-PortPlanTeams
    $rows = @(foreach ($n in $nics) { New-PortPlanRow -Nic $n -Hardware $hw -Bound $bound -Team $team })
    Set-PortPlanNumbers -Rows $rows
    return @($rows | Sort-Object Number)
}
