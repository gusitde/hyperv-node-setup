# The plan of a move in words: the INFO lines of a check task, the WARN lines that go with them, and
# the WARN lines after a move (what Hyper-V does not carry over and the wizard does not set).
# Commands that these lines print are never run by the wizard: every name in them is a quoted literal.

# The priority of a cluster role in words (the cluster counts 3000, 2000, 1000 and 0).
function Format-MovePriority {
    param($Priority)
    $words = @{ '3000' = 'High'; '2000' = 'Medium'; '1000' = 'Low'; '0' = 'No Auto Start' }
    if ($words.ContainsKey("$Priority")) { return "$($words["$Priority"]) ($Priority)" }
    return "$Priority"
}

# A list for a sentence, or 'none'.
function Format-MoveList {
    param([object[]]$Items)
    $all = @($Items | Where-Object { "$_" } | ForEach-Object { "$_" })
    if ($all.Count -eq 0) { return 'none' }
    return ($all -join ', ')
}

# The failover threshold and period of a cluster role in words. 4294967295 is no number that somebody set: a role has it
# when the threshold is left to the cluster.
function Format-MoveFailover {
    param([string]$Threshold, [string]$Period)
    if ($Threshold -eq '4294967295') { return "the cluster's default in $Period hours" }
    return "$Threshold in $Period hours"
}

# All that a cluster role carries: priority, preferred owners, anti-affinity classes, failover threshold
# and period, failback.
function Get-MoveGroupCarries {
    param($Group)
    $failover = Format-MoveFailover -Threshold "$($Group.FailoverThreshold)" -Period "$($Group.FailoverPeriod)"
    return ("priority $(Format-MovePriority $Group.Priority), preferred owners: $(Format-MoveList $Group.Preferred), anti-affinity classes: " +
        "$(Format-MoveList $Group.AntiAffinity), failover threshold and period: $failover, failback: $($Group.AutoFailback)")
}

# The cluster role of a VM in one line: its name, where it is, and all that it carries.
function Get-MoveGroupLine {
    param($Group)
    return "its cluster role '$($Group.Name)' (on $($Group.Owner), $(Get-MoveGroupCarries -Group $Group))"
}

# The VLAN of a card for a line of the plan.
function Format-MoveVlan {
    param([string]$Vlan)
    if ($Vlan -eq 'trunk') { return 'trunk (VLANs not read)' }
    if ($Vlan -eq 'not read') { return 'its VLAN could not be read' }
    if (-not $Vlan) { return 'untagged' }
    return $Vlan
}

# What a card gets at the destination of a plan: the switch, '' (it stays unconnected), or $null
# (none is there). What Hyper-V said (Connect, Disconnect) rules; before Hyper-V answered, the names
# of the switches at the destination decide.
function Get-MoveCardTarget {
    param($Plan, $Card)
    $back = Get-MoveBackSwitch -Plan $Plan -Card $Card
    if ($back) { return $back }
    $mac = ConvertTo-MoveMac "$($Card.Mac)"
    if (@($Plan.Disconnect | Where-Object { "$($_.Mac)" -eq $mac }).Count -gt 0) { return '' }
    $said = @($Plan.Connect | Where-Object { "$($_.Mac)" -eq $mac }) | Select-Object -First 1
    if ($said) { return "$($said.To)" }
    return (Get-MoveCardSwitch -Card $Card -Have @($Plan.Have) -Wishes $Plan.Wishes -Chosen $Plan.Switches)
}

# The cards of the VM of a plan, one line each: its MAC, the switch it is on now, what becomes of it
# at the destination, its VLAN, and whether its MAC address is dynamic.
function Get-MoveCardLines {
    param($Plan)
    $there = Get-MoveSideText -Plan $Plan -Side 'to'
    $lines = @()
    foreach ($card in @($Plan.Row.cards | Where-Object { $_ })) {
        $to = Get-MoveCardTarget -Plan $Plan -Card $card
        $text = "card '$($card.Name)' ($(ConvertTo-MoveMac "$($card.Mac)")): on the switch '$($card.Switch)' now; "
        $head = "card '$($card.Name)' ($(ConvertTo-MoveMac "$($card.Mac)")): "
        if (-not "$($card.Switch)") { $text = $head + (Get-MoveNotConnectedText -Card $card -Plan $Plan) }
        elseif ($null -eq $to) { $text += "$there has no switch of that name, and none is chosen for it" }
        elseif ("$to" -eq '') { $text += (Get-MoveUnconnectedText -Card $card -Plan $Plan) }
        elseif ("$to" -eq "$($card.Switch)") { $text += "it goes on the switch of that name on $there" }
        else { $text += "$there has no switch of that name: it is connected to '$to' there" }
        $text += "; $(Format-MoveVlan "$($card.Vlan)")"
        $none = ($card.DynamicMac -and (Test-MoveNoMac "$($card.Mac)"))
        if ($none) { $text += ' (it has no MAC address yet: Hyper-V gives it one when the VM is first turned on)' }
        elseif ($card.DynamicMac) { $text += ' (its MAC address is dynamic: Hyper-V gives it another one when the VM is next turned on there)' }
        $lines += $text
    }
    return $lines
}

# The parent disks of a VM that lie outside its own folder: Hyper-V copies them, and they stay at
# the source (a parent that other VMs may share is not the VM's own).
function Get-MoveParentLines {
    param($Plan)
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $root = "$($Plan.Row.path)"
    $outside = @(@($Plan.Row.files | Where-Object { $_ }) | ForEach-Object { @($_.Parents) } | Where-Object {
            $_ -and -not (Test-MoveFolderUnder -Path "$_" -Root $root) } | Sort-Object -Unique)
    return @($outside | ForEach-Object { "the parent $_ is copied and stays on $from" })
}

# The room on a volume of the cluster in a line: the free space of the volume and of the pool side by side.
function Get-MoveRoomLine {
    param($Target)
    $line = "room on $($Target.Volume.Path): $(Format-GB $Target.VolumeFreeGB) free on the volume"
    if ($Target.Thin -and $null -ne $Target.PoolRoomGB) {
        $line += ", $(Format-GB $Target.PoolRoomGB) of room in the storage pool that all volumes share (for this volume: $(Format-GB $Target.FreeGB))"
    }
    return $line
}

# The plan in lines, for the INFO lines of a check task: from where to where and into which folder,
# the size, the state, the start action, every card, the cluster role that is given up ($Group, or
# $null), the parent disks that stay, Hyper-V's answers that are checked again at task I.3, and for
# a move onto the cluster the room on the volume and in its pool.
function Get-MovePlanLines {
    param($Plan, $Group, $Target)
    $row = $Plan.Row
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $first = "$($row.name) moves from $from to $(Get-MoveSideText -Plan $Plan -Side 'to'), into the folder $($Plan.Folder)"
    $chosen = "$($Plan.ChosenVolume.Path)"
    if ($Plan.Volume -and $chosen -and "$($Plan.Volume.Path)" -ine $chosen) { $first += " on $($Plan.Volume.Path), where it came from, not to $chosen" }
    $size = "its disks hold $(Format-GB $row.usedGB) now, in $($row.disks) disk(s)"
    $travel = ([int]$row.checkpoints -gt 0 -and "$($Plan.Method)" -ne 'copy')
    if ($travel) { $size += "; its $($row.checkpoints) checkpoint(s) travel with it and make the move longer" }
    $lines = @($first, $size)
    if ("$($Plan.Method)" -eq 'copy') { $lines += @(Get-MoveCopyWords -Plan $Plan | ForEach-Object { "$_".TrimEnd('.') }) }
    elseif ($row.running) { $lines += 'it is running, and it keeps running during the move' }
    else { $lines += "it is $("$($row.state)".ToLowerInvariant()), and it is moved as it is" }
    $lines += "its automatic start action when its server starts: $($row.startAction)"
    $lines += @(Get-MoveCardLines -Plan $Plan)
    if ($Group) { $lines += "$(Get-MoveGroupLine -Group $Group) is given up before the move" }
    $lines += @(Get-MoveParentLines -Plan $Plan) + @($Plan.Deferred | Where-Object { $_ })
    if ($Target -and "$($Target.Side)" -eq 'cluster' -and $Target.Volume) { $lines += Get-MoveRoomLine -Target $Target }
    return $lines
}

# The WARN lines of a plan: a card that stays unconnected loses Azure verification for VMs, and a
# move that takes a thin pool past its lowest alert line.
function Get-MovePlanWarnings {
    param($Plan, $Target)
    $found = @()
    $lost = 0
    foreach ($card in @($Plan.Row.cards | Where-Object { $_ -and "$($_.Switch)" })) {
        $to = Get-MoveCardTarget -Plan $Plan -Card $card
        if ($null -ne $to -and "$to" -eq '' -and (Test-MovePlatformSwitch -Name "$($card.Switch)")) { $lost++ }
    }
    if ($lost -gt 0) { $found += "$($Plan.Row.name) loses Azure verification for VMs on $(Get-MoveSideText -Plan $Plan -Side 'to')" }
    if ($Target -and $Target.Thin -and $null -ne $Target.AlertRoomGB -and $null -ne $Plan.Row.usedGB) {
        $need = [math]::Round([double]$Plan.Row.usedGB * 1.05 + 10, 1)
        if ($need -gt [double]$Target.AlertRoomGB) { $found += Get-MovePoolWarnText -Target $Target -NeedGB $need -Row $Plan.Row }
    }
    return $found
}

# How many copies of each disk the pool keeps, in words.
function Get-MovePoolCopies {
    param($Target)
    if ([double]$Target.Ratio -eq 1) { return 'one copy' }
    return "$(Format-Number ([double]$Target.Ratio) 0) copies"
}

# What a move adds to a pool, in plain words: what the disks of the VM ($Row) hold now, and up to what
# they can grow (their full size; dynamic disks grow later, in the pool).
function Get-MovePoolAddText {
    param($Row)
    $grow = 'how far they can grow could not be read'
    if ($null -ne $Row.diskGB) { $grow = "they can grow up to $(Format-Number ([double]$Row.diskGB) 1) GB" }
    return "$(Format-Number ([double]$Row.usedGB) 1) GB of disks now, and $grow"
}

# The WARN of a move that takes a thin pool past its lowest alert line, in plain words: the size of
# the pool, what is used of it now, where the line is, what the move adds now and up to what its disks
# can grow (Get-MovePoolAddText), what the check counts for it ($NeedGB), and whether the move itself
# has room on the volume (it may have room and still pass the line). A pool that is past the line
# already before the move is said so: the move does not take it there.
function Get-MovePoolWarnText {
    param($Target, [double]$NeedGB, $Row)
    $size = [double]$Target.PoolSizeGB; $used = [double]$Target.PoolUsedGB
    $pct = 0
    if ($size -gt 0) { $pct = $used / $size * 100 }
    $adds = Get-MovePoolAddText -Row $Row
    $text = ('the storage pool passes its alert line with this move: the pool holds {0} GB, {1} GB of it are used now ({2}%), the alert line ' +
        'is at {3}% ({4} GB); the move adds {5} (the check counts {6} GB for it, with its margin), and the pool keeps {7} of each') -f
    (Format-Number $size 1), (Format-Number $used 1), (Format-Number $pct 1), $Target.AlertPct, (Format-Number ($size * [double]$Target.AlertPct / 100) 1),
    $adds, (Format-Number $NeedGB 1), (Get-MovePoolCopies $Target)
    if ($size -gt 0 -and $pct -ge [double]$Target.AlertPct) {
        $text = 'the storage pool is past its alert line already ({0}% used, the line is at {1}%); this move adds {2}' -f (Format-Number $pct 1),
        $Target.AlertPct, $adds
    }
    $free = "$(Format-Number ([double]$Target.FreeGB) 1) GB are free for it"
    if ($null -ne $Target.FreeGB -and $NeedGB -le [double]$Target.FreeGB) { return "$text. The move itself has room: $free." }
    return "$text. The move itself has no room: $free."
}

# How a command finds one card of a VM again: by the id that the card keeps on every server. Its MAC address does
# not name it: a dynamic one is another one as soon as the VM is started anew (a move by copy does that), and the
# command would find no card and do nothing.
function Get-MoveCardPick {
    param($Card)
    if ("$($Card.Id)") { return "Get-VMNetworkAdapter | Where-Object { `$_.Id -eq $(ConvertTo-QuotedLiteral "$($Card.Id)") }" }
    return "Get-VMNetworkAdapter | Where-Object { `$_.MacAddress -eq $(ConvertTo-QuotedLiteral (ConvertTo-MoveMac "$($Card.Mac)")) }"
}

# The WARN lines after a move: what the VM does not keep by itself (its start action: Write-MoveStartLine).
# Both ways: a dynamic MAC address (a VM that a
# move by copy started anew has got its new one already; a card that has no MAC address yet has
# none to keep and gets no line). Way 'to the
# cluster': a card that the record says was on a switch of Azure Local itself and is not connected.
function Get-MoveVerifyWarnings {
    param($Row, $Plan, [string]$Way)
    $id = ConvertTo-QuotedLiteral "$($Row.id)"
    $get = "Get-VM -Id $id"
    $range = "this server's range"
    if ($Way -eq 'to the cluster') { $get += " -ComputerName $(ConvertTo-QuotedLiteral "$($Plan.To)")"; $range = "the range of $($Plan.ToLabel)" }
    $found = @()
    $started = ("$($Plan.Method)" -eq 'copy' -and $Row.running)
    foreach ($card in @($Row.cards | Where-Object { $_ -and $_.DynamicMac -and -not (Test-MoveNoMac "$($_.Mac)") })) {
        $m = ConvertTo-MoveMac "$($card.Mac)"
        $said = "keeps the MAC $m while $($Row.name) runs, but gets a new one from $range the next time it is turned on"
        if (-not $Row.running) { $said = "has the MAC $m, and gets another one from $range when $($Row.name) is turned on" }
        if ($started) { $said = "had the MAC ${m}: started anew by the move, it got its MAC from $range (another one, unless the ranges are the same)" }
        $found += ("card '$($card.Name)' $said (DHCP reservations and licences tied to the MAC break). To keep $m, with the VM off: $get | " +
            "$(Get-MoveCardPick -Card $card) | Set-VMNetworkAdapter -StaticMacAddress $(ConvertTo-QuotedLiteral $m)")
    }
    if ($Way -eq 'to the cluster') { $found += @(Get-MoveImdsWarnings -Row $Row -Plan $Plan -Get $get) }
    return $found
}

# For a move onto the cluster: each card that the record says was on a switch of Azure Local itself
# there and is not connected now.
function Get-MoveImdsWarnings {
    param($Row, $Plan, [string]$Get)
    $found = @()
    foreach ($card in @($Row.cards | Where-Object { $_ -and -not "$($_.Switch)" })) {
        $m = ConvertTo-MoveMac "$($card.Mac)"
        $was = "$($Plan.Wishes[$m])"
        if (-not $was -or -not (Test-MovePlatformSwitch -Name $was)) { continue }
        $found += ("card '$($card.Name)' is not connected: Azure verification for VMs needs it on the switch '$was' of $($Plan.ToLabel). The command " +
            "(the wizard does not run it): $Get | $(Get-MoveCardPick -Card $card) | " +
            'Connect-VMNetworkAdapter ' +
            "-SwitchName $(ConvertTo-QuotedLiteral $was)")
    }
    return $found
}
