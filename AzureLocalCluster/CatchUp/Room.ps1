# Whether the new cluster has room for the VMs that are left to move (lines K-4 and K-5 of task CU.6). The memory: what the VMs that run
# need, against what the servers of the new cluster have free, less what each keeps for itself. The disks: the files of all the VMs,
# against the room on the volumes for workloads. Thin volumes share one storage pool: its room is counted once. What could not be read
# makes a line NOT CHECKED, never OK. When not all of it fits, the line says in which order the work goes. Everything here reads.

# The full name of a server of a cluster.
function Get-CatchUpFqdn {
    param($Cluster, [string]$Name)
    $domain = "$($Cluster.Base.Domain)"
    if (-not $domain) { return $Name }
    return "$(Get-CatchUpShort $Name).$domain"
}

# The memory for VMs on the servers of the new cluster that are up, in GB: @{ GB; Why }.
function Get-CatchUpMemoryRoom {
    param($New)
    $room = @{ GB = [double]0; Why = '' }
    foreach ($node in @($New.Base.Nodes | Where-Object { "$($_.State)" -eq 'Up' })) {
        $free = Get-NodeFreeMemoryGB -Fqdn (Get-CatchUpFqdn -Cluster $New -Name "$($node.Name)")
        if ($null -eq $free.GB) { $room.Why = "the free memory of $($node.Name) could not be read ($($free.Why))"; continue }
        $room.GB += [math]::Max([double]0, [double]$free.GB - [double]$script:FitPolicy.HostReserveGB)
    }
    $room.GB = [math]::Round($room.GB, 1)
    return $room
}

# The room of thin and fixed volumes together, from what each says (Get-NodePoolRoom): thin ones share the pool under them.
function Get-CatchUpVolumeRoom {
    param([object[]]$Rooms)
    $fixed = [double]0; $thin = [double]0; $pool = $null
    foreach ($room in $Rooms) {
        if (-not $room.Thin) { $fixed += [double]$room.FreeGB; continue }
        $thin += [double]$room.FsFreeGB
        $by = [math]::Max([double]$room.PoolRoomGB / [math]::Max([double]$room.Ratio, 1), 0)
        if ($null -eq $pool -or $by -lt $pool) { $pool = $by }
    }
    if ($null -ne $pool -and $pool -lt $thin) { $thin = $pool }
    return [math]::Round($fixed + $thin, 1)
}

# The room on the volumes for workloads of the new cluster, in GB: @{ GB; Why }.
function Get-CatchUpDiskRoom {
    param($New)
    if (-not (Test-ClusterTools)) { return @{ GB = [double]0; Why = 'the cluster commands are not on this server (task 16.1 installs them)' } }
    $node = Get-CatchUpFqdn -Cluster $New -Name "$($New.Node)"
    try {
        $volumes = @(Get-ClusterVolumes -Cluster $node | Where-Object { -not (Get-MoveVolumeWhyNot -Volume $_) })
        if ($volumes.Count -eq 0) { return @{ GB = [double]0; Why = "$($New.Name) shows no volume for workloads" } }
        $rooms = @()
        foreach ($volume in $volumes) {
            $room = Get-NodePoolRoom -Fqdn $node -Volume $volume -Nodes @($New.Base.Nodes).Count
            if (-not $room.Known) { throw "$($volume.Path): $($room.Why)" }
            $rooms += $room
        }
        return @{ GB = (Get-CatchUpVolumeRoom -Rooms $rooms); Why = '' }
    }
    catch { return @{ GB = [double]0; Why = "its volumes could not be read ($(Get-CatchUpWhy -Problem $_))" } }
}

# What is left to move and could not be read, as the end of a sentence, or ''.
function Get-CatchUpUnreadText {
    param($Seen)
    $out = @()
    $old = $Seen.Old
    if ($old.Why) { $out += "$($old.Name) could not be read" }
    foreach ($name in @($old.Problems.Keys | Sort-Object)) { $out += "the VMs of $name could not be read" }
    if (@($old.Hidden).Count -gt 0) { $out += "$(@($old.Hidden).Count) VM(s) of $($old.Name) are hidden by a stopped role" }
    if ($Seen.Here.Why) { $out += 'the VMs of this server could not be read' }
    return ($out -join '; ')
}

# The order in which the work goes when not all the VMs fit at once. $Old and $Here: what the two groups need. $Unit: 'memory' or 'disk'.
function Get-CatchUpOrderText {
    param([double]$Old, [double]$Here, [double]$Room, [string]$What)
    if ($Old -le $Room -and $Old -gt 0) {
        return ("The VMs of the old cluster fit alone ($(Format-GB $Old) of $What). Move them first (step 16), take the old cluster down (step 17) " +
            'and add its first server (steps 13, 14 and 18): then the VMs of this server have room (step 5).')
    }
    $short = [math]::Round($Old + $Here - $Room, 1)
    return ("$(Format-GB $short) of $What are missing, and the VMs of the old cluster alone do not fit either: switch off or remove what is " +
        'not needed, or let VMs wait on this server where it has room (step 5), until the first server of the old cluster has joined.')
}

# One line of the room. $Key: the figure of a VM that counts. $Rows: @{ Old; Here }, the VMs of the two groups that count.
function Get-CatchUpRoomLine {
    param([string]$Id, [string]$Text, [string]$What, [string]$Key, $Rows, $Room, $Seen)
    $old = Get-CatchUpSum -Rows $Rows.Old -Key $Key
    $here = Get-CatchUpSum -Rows $Rows.Here -Key $Key
    $line = @{ Id = $Id; Text = $Text }
    $said = "the VMs need $(Format-GB ($old + $here)) of $What ($(Format-GB $old) on the old cluster, $(Format-GB $here) on this server)"
    if ($Room.Why) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "$said; $($Room.Why)" -Do 'Set that right, then choose C again.') }
    $said += "; $($Seen.New.Name) has $(Format-GB $Room.GB) for them"
    if ($old + $here -gt $Room.GB) {
        return (Get-CatchUpLine @line -Result 'MISSING' -Found $said -Do (Get-CatchUpOrderText -Old $old -Here $here -Room $Room.GB -What $What))
    }
    $unread = Get-CatchUpUnreadText -Seen $Seen
    if ($unread) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "$said; but $unread" -Do 'Set that right, then choose C again.') }
    return (Get-CatchUpLine @line -Result 'OK' -Found $said)
}

# K-4 and K-5. The memory counts the VMs that run; the disks count them all.
function Get-CatchUpRoomLines {
    param($Seen)
    $all = @{ Old = @($Seen.Old.Rows | Where-Object { $_ }); Here = @($Seen.Here.Came | Where-Object { $_ }) }
    $run = @{ Old = @($all.Old | Where-Object { $_.running }); Here = @($all.Here | Where-Object { $_.running }) }
    $memory = @{ Id = 'K-4'; Text = 'The new cluster has the memory for the VMs that run'; What = 'memory'; Key = 'memNeedGB' }
    Get-CatchUpRoomLine @memory -Rows $run -Room (Get-CatchUpMemoryRoom -New $Seen.New) -Seen $Seen
    $disk = @{ Id = 'K-5'; Text = 'The volumes of the new cluster have the room for the files of the VMs'; What = 'disk'; Key = 'usedGB' }
    Get-CatchUpRoomLine @disk -Rows $all -Room (Get-CatchUpDiskRoom -New $Seen.New) -Seen $Seen
}
