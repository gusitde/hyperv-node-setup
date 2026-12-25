# Whether the new cluster has room for the VMs that are left to move (lines K-4 and K-5 of task CU.6). The memory: what the VMs that run
# need, against what the servers of the new cluster have free, less what each keeps for itself. The disks: the files of all the VMs,
# against the room on the volumes for workloads. Thin volumes share one storage pool: its room is counted once. One VM has to fit on one
# server and on one volume, whatever the sum is. What could not be read makes a line NOT CHECKED, never OK. When not all of it fits, the
# line says in which order the work goes. Everything here reads.

# The full name of a server of a cluster.
function Get-CatchUpFqdn {
    param($Cluster, [string]$Name)
    $domain = "$($Cluster.Base.Domain)"
    if (-not $domain) { return $Name }
    return "$(Get-CatchUpShort $Name).$domain"
}

# The memory for VMs on the servers of the new cluster that are up, in GB: @{ GB; Most; Why }. Most: that of the roomiest server.
function Get-CatchUpMemoryRoom {
    param($New)
    $room = @{ GB = [double]0; Most = [double]0; Why = '' }
    foreach ($node in @($New.Base.Nodes | Where-Object { "$($_.State)" -eq 'Up' })) {
        $free = Get-NodeFreeMemoryGB -Fqdn (Get-CatchUpFqdn -Cluster $New -Name "$($node.Name)")
        if ($null -eq $free.GB) { $room.Why = "the free memory of $($node.Name) could not be read ($($free.Why))"; continue }
        $one = [math]::Max([double]0, [double]$free.GB - [double]$script:FitPolicy.HostReserveGB)
        $room.GB += $one
        $room.Most = [math]::Max($room.Most, $one)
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

# The room on the volumes for workloads of the new cluster, in GB: @{ GB; Most; Why }. Most: that of the roomiest volume.
function Get-CatchUpDiskRoom {
    param($New)
    $none = @{ GB = [double]0; Most = [double]0; Why = 'the cluster commands are not on this server (task 16.1 installs them)' }
    if (-not (Test-ClusterTools)) { return $none }
    $node = Get-CatchUpFqdn -Cluster $New -Name "$($New.Node)"
    try {
        $volumes = @(Get-ClusterVolumes -Cluster $node | Where-Object { -not (Get-MoveVolumeWhyNot -Volume $_) })
        $none.Why = "$($New.Name) shows no volume for workloads"
        if ($volumes.Count -eq 0) { return $none }
        $rooms = @()
        foreach ($volume in $volumes) {
            $room = Get-NodePoolRoom -Fqdn $node -Volume $volume -Nodes @($New.Base.Nodes).Count
            if (-not $room.Known) { throw "$($volume.Path): $($room.Why)" }
            $rooms += $room
        }
        $most = [double]($rooms | ForEach-Object { [double]$_.FreeGB } | Measure-Object -Maximum).Maximum
        return @{ GB = (Get-CatchUpVolumeRoom -Rooms $rooms); Most = $most; Why = '' }
    }
    catch { $none.Why = "its volumes could not be read ($(Get-CatchUpWhy -Problem $_))"; return $none }
}

# What is left to move and could not be read, as the end of a sentence, or ''. $Rows: the VMs whose size counts for this line, or none.
function Get-CatchUpUnreadText {
    param($Seen, [object[]]$Rows)
    $out = @(Get-CatchUpBlind -Old $Seen.Old) + @(Get-CatchUpHiddenText -Old $Seen.Old)
    if ($Seen.Here.Why) { $out += "the VMs of this server could not be read ($($Seen.Here.Why))" }
    elseif (-not $Seen.Here.Known) { $out += 'the record of the moves of step 5 cannot be used, so nobody knows which VMs of this server wait here' }
    return (@($out + @(Get-CatchUpUnsized -Rows $Rows) | Where-Object { $_ }) -join '; ')
}

# What the sums mean for the order of the work: '' (all of it fits), 'join first' (the VMs of the old cluster fit, or none is left there: a
# server joins before the VMs of this server move), or 'short' (not even those of the old cluster fit).
function Get-CatchUpRoomVerdict {
    param([double]$Old, [double]$Here, [double]$Room)
    if ($Old + $Here -le $Room) { return '' }
    if ($Old -le $Room) { return 'join first' }
    return 'short'
}

# What to do when not all of it fits. $Old and $Here: what the two groups need. $What: 'memory' or 'disk'. A VM that is off needs no
# memory, and its files are on the disk all the same.
function Get-CatchUpOrderText {
    param([double]$Old, [double]$Here, [double]$Room, [string]$What, $Seen)
    $new = "$($Seen.New.Name)"
    $then = "Then choose C again: it says whether the VMs of this server have room (step 5)."
    if ((Get-CatchUpRoomVerdict -Old $Old -Here $Here -Room $Room) -eq 'short') {
        $less = 'switch off the VMs that are not needed now'
        if ($What -eq 'disk') { $less = 'remove the VMs that nobody needs any more' }
        return ("$(Format-GB ([math]::Round($Old + $Here - $Room, 1))) of $What are missing, and the VMs of the old cluster alone do not fit either: " +
            "$less, or let VMs wait on this server where it has room (step 5), until the first server of the old cluster has joined.")
    }
    if ($Seen.Old.None) { return "Let a further server join $new first (steps 13, 14 and 18). $then" }
    if ($Old -le 0) { return "No VM of the old cluster needs room: take it down first (step 17) and add its first server (steps 13, 14 and 18). $then" }
    return ("The VMs of the old cluster fit alone ($(Format-GB $Old) of $What). Move them first (step 16), take the old cluster down (step 17) " +
        "and add its first server (steps 13, 14 and 18). $then")
}

# One line of the room. $Line: its Id and Text, What counts, the Key of that figure of a VM, and the Place on which one VM has to fit.
# $Rows: @{ Old; Here }, the VMs of the two groups that count. What the sums mean for the order of the work is kept in $Seen.Room.
function Get-CatchUpRoomLine {
    param($Line, $Rows, $Room, $Seen, [string]$More = '', [string]$Unread = '')
    $text = @{ Id = $Line.Id; Text = $Line.Text }
    $old = Get-CatchUpSum -Rows $Rows.Old -Key $Line.Key
    $here = Get-CatchUpSum -Rows $Rows.Here -Key $Line.Key
    $said = "the VMs need $(Format-GB ($old + $here)) of $($Line.What) ($(Format-GB $old) on the old cluster, $(Format-GB $here) on this server)$More"
    if ($Room.Why) { return (Get-CatchUpLine @text -Result 'NOT CHECKED' -Found "$said; $($Room.Why)" -Do 'Set that right, then choose C again.') }
    $said += "; $($Seen.New.Name) has $(Format-GB $Room.GB) for them"
    $Seen.Room[$Line.Id] = Get-CatchUpRoomVerdict -Old $old -Here $here -Room $Room.GB
    $large = @(@($Rows.Old) + @($Rows.Here) | Where-Object { $_ -and [double]$_.($Line.Key) -gt [double]$Room.Most } | ForEach-Object { "$($_.name)" })
    $do = @()
    if ($Seen.Room[$Line.Id]) { $do += Get-CatchUpOrderText -Old $old -Here $here -Room $Room.GB -What $Line.What -Seen $Seen }
    if ($large.Count -gt 0) {
        $said += ". No $($Line.Place) of it has room for $(Get-FirewallFew -Items $large) (the roomiest has $(Format-GB $Room.Most))"
        $do += "A VM moves to one $($Line.Place): make room on one for each VM named here, or make the VM smaller."
    }
    if ($Unread) { $said += "; but $Unread" }
    if ($do.Count -gt 0) { return (Get-CatchUpLine @text -Result 'MISSING' -Found $said -Do ($do -join ' ')) }
    if ($Unread) { return (Get-CatchUpLine @text -Result 'NOT CHECKED' -Found $said -Do 'Set that right, then choose C again.') }
    return (Get-CatchUpLine @text -Result 'OK' -Found $said)
}

# What the VMs that are off would need more, once they are started, as the end of a sentence, or ''.
function Get-CatchUpOffText {
    param([object[]]$Rows)
    $off = @($Rows | Where-Object { $_ -and -not $_.running })
    if ($off.Count -eq 0) { return '' }
    return "; the $($off.Count) VM(s) that are off need $(Format-GB (Get-CatchUpSum -Rows $off -Key 'memNeedGB')) more once they are started"
}

# The VMs of this server that are in no sum, because step 5 did not bring them here, as the end of a sentence, or ''. Whether they move too is
# for a person to say. $Key: which figure of a VM counts.
function Get-CatchUpOthersText {
    param([object[]]$Rows, [string]$Key)
    $rows = @($Rows | Where-Object { $_ })
    if ($rows.Count -eq 0) { return '' }
    $size = Format-GB (Get-CatchUpSum -Rows $rows -Key $Key)
    $names = Get-FirewallFew -Items @($rows | ForEach-Object { "$($_.name)" }) -Show 3
    return "; not counted: $($rows.Count) VM(s) of this server that step 5 did not bring here ($size`: $names)"
}

# K-4 and K-5. The memory counts the VMs that run; the disks count them all. A VM that stands on both sides counts once.
function Get-CatchUpRoomLines {
    param($Seen)
    $Seen.Room = @{}
    $twins = @($Seen.Here.Twins | ForEach-Object { $_.Id })
    $all = @{ Old = @($Seen.Old.Rows | Where-Object { $_ }); Here = @($Seen.Here.Came | Where-Object { $_ -and $twins -notcontains "$($_.id)" }) }
    $run = @{ Old = @($all.Old | Where-Object { $_.running }); Here = @($all.Here | Where-Object { $_.running }) }
    $both = @($all.Old) + @($all.Here)
    $memory = @{ Id = 'K-4'; Text = 'The new cluster has the memory for the VMs that run'; What = 'memory'; Key = 'memNeedGB'; Place = 'server' }
    $others = @($Seen.Here.Others | Where-Object { $_ })
    $runs = @($others | Where-Object { $_.running })
    $more = @{ More = "$(Get-CatchUpOffText -Rows $both)$(Get-CatchUpOthersText -Rows $runs -Key 'memNeedGB')"; Unread = (Get-CatchUpUnreadText -Seen $Seen) }
    Get-CatchUpRoomLine -Line $memory -Rows $run -Room (Get-CatchUpMemoryRoom -New $Seen.New) -Seen $Seen @more
    $disk = @{ Id = 'K-5'; Text = 'The volumes of the new cluster have the room for the files of the VMs'; What = 'disk'; Key = 'usedGB'; Place = 'volume' }
    $more = @{ More = (Get-CatchUpOthersText -Rows $others -Key 'usedGB'); Unread = (Get-CatchUpUnreadText -Seen $Seen -Rows $both) }
    Get-CatchUpRoomLine -Line $disk -Rows $all -Room (Get-CatchUpDiskRoom -New $Seen.New) -Seen $Seen @more
}
