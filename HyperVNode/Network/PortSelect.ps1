# The ports marked for the switch: selection, order, problems, the team.

# The row of the plan that one given number or name stands for, or nothing. A name is looked up as
# the new name first, then as the present name, then as an old name of a renamed port (by its MAC).
function Resolve-PortToken {
    param([string]$Token, [object[]]$Plan, [object[]]$Map)
    if ("$Token" -match '^\d+$') { $row = @($Plan | Where-Object { $_.Number -eq [int]"$Token" }) | Select-Object -First 1 }
    else {
        $row = @($Plan | Where-Object { $_.Target -eq "$Token" }) | Select-Object -First 1
        if (-not $row) { $row = @($Plan | Where-Object { $_.Current -eq "$Token" }) | Select-Object -First 1 }
        if (-not $row) {
            $was = @($Map | Where-Object { "$($_.Old)" -eq "$Token" -or "$($_.New)" -eq "$Token" }) | Select-Object -First 1
            if ($was) { $row = @($Plan | Where-Object { $_.Mac -eq "$($was.Mac)" }) | Select-Object -First 1 }
        }
    }
    return $row
}

# Ports given by number (1, 2 ...) or by name -> their port names. A name is looked up as the new
# name first, then as the present name, then as an old name of a renamed port (by its MAC).
function Resolve-PortSelection {
    param([string[]]$Tokens, [object[]]$Plan, [object[]]$Map)
    $targets = @()
    foreach ($t in @($Tokens)) {
        $row = Resolve-PortToken -Token $t -Plan $Plan -Map $Map
        if (-not $row) { return @{ Targets = @(); Error = ("'{0}' is not a port of this server: choose numbers from the PORTS list" -f $t) } }
        if ($targets -notcontains $row.Target) { $targets += $row.Target }
    }
    if ($targets.Count -gt $script:MaxSwitchPorts) {
        return @{ Targets = @(); Error = "at most $($script:MaxSwitchPorts) ports (a team of two), not $($targets.Count)" }
    }
    return @{ Targets = $targets; Error = '' }
}

function Format-PortLine {
    param($Row)
    $vlan = 'no VLAN'
    if ([int]$Row.Vlan -gt 0) { $vlan = "VLAN $($Row.Vlan)" }
    $ip = '-'
    if ($Row.IPv4) { $ip = $Row.IPv4 }
    return ('{0,-6} now {1,-20} {2,-12} {3,-9} {4,-9} {5,-15} {6}' -f $Row.Target, $Row.Current, $Row.Status, $Row.Speed, $vlan, $ip, $Row.Card)
}

# Way 1 picks the ports by marking them, never by typing: a window with check boxes when the server
# has a desktop, a check list in the console otherwise. Returns @{ Picked; Cancelled; Shown }.
function Select-Ports {
    param([object[]]$Plan, [int]$Max)
    $lines = @($Plan | ForEach-Object { Format-PortLine $_ })
    $label = "Mark 1 or $Max ports for the switch (two make a teamed switch). The network on them drops for a few seconds."
    $r = Show-MarkDialog -Title 'Ports for the virtual switch' -Label $label -Lines $lines -Max $Max
    if (-not $r.Shown) { $r = Show-MarkList -Lines $lines -Keys @($Plan | ForEach-Object { Get-PortKey $_.Number }) -Max $Max }
    return @{ Picked = @($r.Indexes | ForEach-Object { $Plan[[int]$_].Target }); Cancelled = $r.Cancelled; Shown = $r.Shown }
}

function Get-ChosenPorts {
    param($Cfg, [object[]]$Plan)
    return @($Plan | Where-Object { @($Cfg.NetAdapterName) -contains $_.Target })
}

# Why a port that is a member of a Windows NIC team (LBFO) cannot go on the switch, and what to do.
function Get-LbfoTeamProblem {
    param([string]$Port, [string]$Team)
    return ("$Port is in the Windows NIC team '$Team' (LBFO), which a Hyper-V switch cannot use on Windows Server 2022: " +
        "from the iDRAC console remove the team (Remove-NetLbfoTeam -Name '$Team'), give its address back to one of its ports, " +
        'then choose phase 1 again; the switch makes its own team (SET) of the two ports')
}

function Get-AdapterProblem {
    param([string[]]$Names, [object[]]$Plan, [string]$SwitchName)
    if (@($Names).Count -eq 0) { return 'no port was given' }
    if (@($Names).Count -gt $script:MaxSwitchPorts) { return "at most $($script:MaxSwitchPorts) ports (a team of two)" }
    $rows = @()
    foreach ($name in $Names) {
        $row = @($Plan | Where-Object { $_.Target -eq $name }) | Select-Object -First 1
        if (-not $row) { return "'$name' is not a port of this server" }
        if ($row.Bound -and $row.Bound -ne $SwitchName) { return "$name is already used by the virtual switch '$($row.Bound)'" }
        if ($row.Team) { return (Get-LbfoTeamProblem -Port $name -Team $row.Team) }
        $rows += $row
    }
    return ''
}

# Two marked ports that are not the same card model and speed: Microsoft supports a SET team only on
# identical ports. A warning, not a stop: Hyper-V refuses what it cannot team.
function Get-TeamWarning {
    param([object[]]$Rows)
    if (@($Rows).Count -lt 2) { return '' }
    $models = @($Rows | ForEach-Object { ("$($_.Card)" -replace '\s*#\d+$', '').Trim() } | Sort-Object -Unique)
    $speeds = @($Rows | Where-Object { "$($_.Status)" -eq 'Up' } | ForEach-Object { "$($_.Speed)" } | Sort-Object -Unique)
    if ($models.Count -le 1 -and $speeds.Count -le 1) { return '' }
    return ('the team ports are not the same card model and speed (' +
        (($Rows | ForEach-Object { "$($_.Target): $($_.Card), $($_.Speed)" }) -join '; ') +
        '); Microsoft supports a SET team only on identical ports')
}

# The marked ports in the order the switch takes them: the port with the host's address first, and of
# two such ports the one with the default gateway (Windows moves the first port's address to the
# host's card on the switch).
function Get-SwitchRows {
    param($Cfg, [object[]]$Plan)
    $rows = @(Get-ChosenPorts -Cfg $Cfg -Plan $Plan)
    $withoutAddress = @{ Expression = { -not $_.IPv4 } }
    $withoutGateway = @{ Expression = { -not ($_.IPv4 -and (Get-PortGateway -Index @([int]$_.IfIndex))) } }
    return @($rows | Sort-Object $withoutAddress, $withoutGateway, Number)
}

# The VLAN ID of the host's own network: the driver VLAN of the port that carries the host's address
# (the first of Get-SwitchRows). Without a host address on the ports: the highest driver VLAN of the
# marked ports (the default for the VM's card), or 0.
function Get-HostVlan {
    param($Cfg, [object[]]$Plan)
    $rows = @(Get-SwitchRows -Cfg $Cfg -Plan $Plan)
    if ($rows.Count -eq 0) { return 0 }
    if ($rows[0].IPv4) { return [int]$rows[0].Vlan }
    return [int](@($rows | ForEach-Object { [int]$_.Vlan } | Sort-Object -Descending)[0])
}
