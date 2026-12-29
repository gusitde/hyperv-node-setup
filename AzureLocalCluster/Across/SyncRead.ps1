# Option B of step 16 (task 16.5): a VM is copied while it runs, and is off only while its last changes are copied. A checkpoint makes its disks
# stand still: from then on the VM writes its changes to new files. The disks are copied and compared, another checkpoint makes the changes stand
# still, these are copied too, and so on until little is left. Then the VM is cut over (Across/SyncCut.ps1).
# Hyper-V's own replication is not used. On a node of a cluster it takes only a VM that this cluster cares for (its message 29410), and here the VM
# leaves its cluster first. It would also need a broker role in both clusters, each with a name and an address of its own.
#
# What the copy of one VM is made of is in $Ctx.Sync:
#   List     its disks as the move by copy lists them (Get-MoveCopyReady)
#   Disks    @{ Base (its file before the first checkpoint); Pieces (the files of it that were copied, the oldest first) } for each disk
#   Files    every file that was copied, or was about to be: whoever takes the copy away again finds them here
#   Points   the names of the checkpoints that the wizard ordered
#   Changes  the paths of all its files with changes at its old place, the one that it writes to now among them
#   Sum      what the copies came to: @{ Bytes; Copy; Back }; Last: the bytes of the last round
#   Gone     the copy was taken away again, or is the VM now
#   Full     why its copy was given up for want of room at its old place: nothing is tried again then; Shown: the seconds off that its question named
#   Stuck    its checkpoints could not be deleted: it still writes to its changes, so its volume is looked at on; Known: the bytes of its changes when they
#            were read last, and Unread: that this failed since

# Name: the checkpoints of the wizard bear it, with a number. Small: changes of this size are copied while the VM is off. Long: a VM that would be off for
# more seconds than these, and for much longer than its question said, is asked about once more. Rounds: how often the changes are copied at most while it
# runs. RoomGB: what the old volume must have free for them, beside the memory of the VM and a twentieth of its size. MergeMinutes: how long Hyper-V may
# take to put changes into the old disks, beside the time that MergeRate (bytes a second, as slow disks do it) gives for their size. Again: the largest file
# that is read once more while the VM is off. Tries and Wait: how often the copy of a file is tried while the VM runs, and the seconds between two tries.
$script:AcrossSync = @{ Name = 'HyperV-Node copy'; Small = 256MB; Long = 300; Rounds = 5; RoomGB = 20; MergeMinutes = 15; MergeRate = 50MB
    PollSeconds = 2; Again = 4GB; Tries = 10; Wait = 60 }

# The path of a file of the VM as the VM itself had it ($Ctx.Paths, by the names of the files): the file above it can name it in another way.
function Get-AcrossKnownPath {
    param($Ctx, [string]$Path)
    $known = "$($Ctx.Paths[[System.IO.Path]::GetFileName($Path)])"
    if ($known) { return $known }
    return $Path
}

# The disks of the VM as they stand now on its node, each as the chain of its files: @{ Base; Files }, from the first one to the one that it writes to.
function Get-AcrossSyncChains {
    param($Ctx)
    $fqdn = "$($Ctx.Node.Fqdn)"
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn $fqdn
    if (-not $vm) { throw "$($Ctx.Name) is not on $($Ctx.Node.Name) any more" }
    foreach ($disk in @(Get-MoveDiskFiles -Vm $vm -Fqdn $fqdn)) {
        $Ctx.Paths[[System.IO.Path]::GetFileName("$($disk.Path)")] = "$($disk.Path)"
        $files = @(@("$($disk.Path)") + @($disk.Parents | Where-Object { $_ }) | ForEach-Object { Get-AcrossKnownPath -Ctx $Ctx -Path "$_" })
        [array]::Reverse($files)
        @{ Base = $files[0]; Files = $files }
    }
}

# Whether a chain ($Now) begins with these files ($Want), in this order, and has at least one more on top.
function Test-AcrossMore {
    param([string[]]$Now, [string[]]$Want)
    $below = @($Now | Select-Object -First @($Want).Count)
    return (@($Now).Count -gt @($Want).Count -and ($below -join '|') -eq (@($Want) -join '|'))
}

# The checkpoints of the VM that are not the wizard's, by their names.
function Get-AcrossElsePoints {
    param($Ctx, $Vm)
    $all = @(Get-VMSnapshot -VM $Vm -ErrorAction Stop | Where-Object { $_ })
    return @($all | Where-Object { @($Ctx.Sync.Points) -notcontains "$($_.Name)" } | ForEach-Object { "'$($_.Name)'" })
}

# Why the disks of the VM are not the ones that were copied, as a sentence without its full stop, or ''. They begin with the files that were copied, and
# on top of these stands at least one more, the one that it writes to now.
function Get-AcrossSyncOther {
    param($Ctx, [object[]]$Chains)
    $odd = "the disks of $($Ctx.Name) are not the files any more that were copied: a checkpoint was made or deleted, or a disk was added or taken off"
    if (@($Chains).Count -ne @($Ctx.Sync.Disks).Count) { return $odd }
    foreach ($disk in @($Ctx.Sync.Disks)) {
        $now = @($Chains | Where-Object { $_.Base -eq $disk.Base })[0]
        if (-not (Test-AcrossMore -Now $now.Files -Want @($disk.Pieces | ForEach-Object { "$($_.Source)" }))) { return $odd }
    }
    return ''
}

# Why a file that was copied is not the file of then any more, as a sentence without its full stop, or ''. When only its time is another one, it is read
# again and compared, unless it is larger than $UpTo: that would take too long while the VM is off. A file of the last changes is read again whatever its
# size: a share can give an old time for some seconds.
function Get-AcrossPieceOther {
    param($Ctx, [int64]$UpTo = [int64]::MaxValue)
    $poll = [int]$Ctx.Cfg.PollSeconds
    foreach ($file in @($Ctx.Sync.Disks | ForEach-Object { $_.Pieces })) {
        $same = ((Get-MoveFileLength -Path $file.From) -eq [int64]$file.Bytes)
        if ($same -and (Get-MoveFileTime -Path $file.From) -eq $file.Written) { continue }
        $may = $file.Last -or [int64]$file.Bytes -le $UpTo
        if ($same -and $may -and (Test-MoveDiskAsRead -File $file -PollSeconds $poll)) { continue }
        return "$($file.Source) was changed after it was copied"
    }
    return ''
}

# The VMs of this run that stand on checkpoints of the wizard, in the order in which their copies began: those with a copy, and those whose checkpoints could
# not be deleted.
function Get-AcrossStanding {
    param($Scan)
    return @($Scan.Standing | Where-Object { $_ -and $_.Sync -and (-not $_.Sync.Gone -or $_.Sync.Stuck) })
}

# The bytes that a VM has in files with changes now ($Places: in these folders alone). Hyper-V puts them into the old disks in the end, and these can grow
# by as much before the files go. An error goes to the caller.
function Get-AcrossChangesNow {
    param($Ctx, [string[]]$Places)
    $sum = [double]0
    foreach ($path in @($Ctx.Sync.Changes | Where-Object { $_ -and (-not $Places -or (Test-AcrossPathIn -Path $_ -Places $Places)) })) {
        $sum += Get-MoveFileLength -Path (ConvertTo-MoveCopyPath -Fqdn "$($Ctx.Plan.From)" -Path $path)
    }
    return $sum
}

# The same in a look at many VMs: the files of one that cannot be read now (its node is down, say) count as they were last read, and it is named once. So no VM
# keeps the others from being looked at. Its own cut-over reads them itself.
function Get-AcrossChangesKnown {
    param($Ctx, [string[]]$Places)
    try {
        $bytes = Get-AcrossChangesNow -Ctx $Ctx -Places $Places
        $Ctx.Sync.Known = [math]::Max([double]$Ctx.Sync.Known, $bytes)
        $Ctx.Sync.Unread = $false
        return $bytes
    }
    catch { $why = (Get-MoveErrorLine $_).TrimEnd('.') }
    $said = "The changes of $($Ctx.Name) could not be read just now ($why). They count as they were last read."
    if (-not $Ctx.Sync.Unread) { Write-Line 'WARN' $said }
    $Ctx.Sync.Unread = $true
    return [double]$Ctx.Sync.Known
}

# Whether a VM has a disk on a volume.
function Test-AcrossVmOn {
    param($Ctx, [string]$Place)
    return (@($Ctx.Row.files | Where-Object { $_ -and (Test-AcrossPathIn -Path "$($_.Path)" -Places @($Place)) }).Count -gt 0)
}

# The room on a volume at this moment: @{ Path; FreeGB; Pool; Of; Changes }. A thin volume has no more than the storage pool under it: Pool says that this
# counts.
function Get-AcrossRoomNow {
    param([string]$Fqdn, $Volume, [int]$Nodes)
    $room = @{ Path = "$($Volume.Path)"; FreeGB = [double]$Volume.FreeGB; Pool = $false; Of = @(); Changes = [double]0 }
    $pool = Get-NodePoolRoom -Fqdn $Fqdn -Volume $Volume -Nodes $Nodes
    if ($pool.Known -and "$($pool.Limit)" -eq 'pool') { $room.FreeGB = [double]$pool.FreeGB; $room.Pool = $true }
    return $room
}

# The volumes of the old cluster that hold disks of these VMs, as they are now. Of: the VMs with disks there. Changes: the GB in their files with changes there;
# volumes that their pool limits share it, so what is on all of them counts for each. An error goes to the caller.
function Get-AcrossRooms {
    param($Scan, [object[]]$Of)
    $vms = @($Of | Where-Object { $_ })
    if ($vms.Count -eq 0) { return }
    $all = @(Get-ClusterVolumes -Cluster "$($Scan.From.Address)" | Where-Object { "$($_.Path)" -and $null -ne $_.FreeGB })
    $rooms = @(foreach ($volume in $all) {
            $on = @($vms | Where-Object { Test-AcrossVmOn -Ctx $_ -Place "$($volume.Path)" })
            if ($on.Count -eq 0) { continue }
            $room = Get-AcrossRoomNow -Fqdn "$($on[-1].Node.Fqdn)" -Volume $volume -Nodes @($Scan.From.Nodes).Count
            $room.Of = $on
            $room
        })
    foreach ($room in $rooms) {
        $places = @($room.Path)
        if ($room.Pool) { $places = @($rooms | Where-Object { $_.Pool } | ForEach-Object { $_.Path }) }
        foreach ($vm in @($vms | Where-Object { $_.Sync })) { $room.Changes += (Get-AcrossChangesKnown -Ctx $vm -Places $places) / 1GB }
    }
    return $rooms
}

# Those of them that hold disks of one VM, with the changes of every VM of this run that stands on checkpoints there.
function Get-AcrossRoomsOf {
    param($Ctx)
    $others = @(Get-AcrossStanding -Scan $Ctx.Scan | Where-Object { $_.Id -ne $Ctx.Id })
    return @(Get-AcrossRooms -Scan $Ctx.Scan -Of ($others + @($Ctx)) | Where-Object { @($_.Of | ForEach-Object { $_.Id }) -contains $Ctx.Id })
}

# What is free on a volume of a cluster, as the begin of a sentence.
function Get-AcrossRoomText {
    param([string]$Cluster, $Room)
    if (-not $Room.Pool) { return "$($Room.Path) of $Cluster has only $(Format-GB $Room.FreeGB) free" }
    return "the storage pool under $($Room.Path) of $Cluster has only $(Format-GB $Room.FreeGB) free, beside its reserve for failed drives"
}

# Why the volume of the new cluster has no room for more of a VM, as a sentence without its full stop, or '': these bytes come on top, and some GB stay
# free, for the VMs that moved before run there already.
function Get-AcrossNewStop {
    param($Ctx, [double]$Bytes)
    $to = $Ctx.Scan.To
    $all = @(Get-ClusterVolumes -Cluster "$($to.Address)" | Where-Object { "$($_.Path)" -and $null -ne $_.FreeGB })
    $volume = @($all | Where-Object { Test-AcrossPathIn -Path "$($Ctx.Plan.Folder)" -Places @("$($_.Path)") })[0]
    if (-not $volume) { return '' }
    $room = Get-AcrossRoomNow -Fqdn "$($Ctx.Scan.Node.Fqdn)" -Volume $volume -Nodes @($to.Nodes).Count
    $need = [math]::Ceiling($Bytes / 1GB + $script:AcrossSync.RoomGB / 2)
    if ($room.FreeGB -ge $need) { return '' }
    return "$(Get-AcrossRoomText -Cluster $to.Name -Room $room), and $(Format-GB $need) can be needed there for $($Ctx.Name)"
}

# What stops the copy of a VM while it runs, beside what stops every move, as sentences: its checkpoints are turned off, or its old volume has no room
# for its changes. A VM that is off needs neither: it is copied as it is.
function Get-AcrossSyncReasons {
    param($Ctx, $Vm)
    if (-not $Ctx.WhileOn -or "$($Vm.State)" -ne 'Running') { return }
    if ("$($Vm.CheckpointType)" -eq 'Disabled') {
        ('its checkpoints are turned off, and without one it cannot be copied while it runs. To turn them on: Get-VM -Id ' +
            "$(ConvertTo-QuotedLiteral $Ctx.Id) -ComputerName $(ConvertTo-QuotedLiteral "$($Ctx.Node.Fqdn)") | Set-VM -CheckpointType Production")
    }
    $why = 'while it is copied, its changes are written to its old volume'
    try { $rooms = @(Get-AcrossRoomsOf -Ctx $Ctx) } catch { "$why, and whose room could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))"; return }
    if ($rooms.Count -eq 0) { "$why, and no volume of $($Ctx.Scan.From.Name) was found that holds its disks"; return }
    foreach ($room in $rooms) {
        $need = [math]::Ceiling($script:AcrossSync.RoomGB + [double]$Ctx.Row.memNeedGB + [double]$Ctx.Row.usedGB / 20 + $room.Changes)
        if ($room.FreeGB -lt $need) { "$why, and $(Get-AcrossRoomText -Cluster $Ctx.Scan.From.Name -Room $room): $(Format-GB $need) are needed" }
    }
}

# Why no further checkpoint of the VM is made now, as a sentence without its full stop, or '': its old volume must have room for the end of all changes there,
# and for the memory of the VM, which Hyper-V keeps in a checkpoint when Windows in the VM does not help with it.
function Get-AcrossPointStop {
    param($Ctx)
    foreach ($room in @(Get-AcrossRoomsOf -Ctx $Ctx)) {
        $need = [math]::Ceiling($script:AcrossSync.RoomGB / 2 + [double]$Ctx.Row.memNeedGB + $room.Changes)
        if ($room.FreeGB -ge $need) { continue }
        return "$(Get-AcrossRoomText -Cluster $Ctx.Scan.From.Name -Room $room), and $(Format-GB $need) are needed for another checkpoint of $($Ctx.Name)"
    }
    return ''
}

# Why a cut-over would end on a volume without room, as a sentence without its full stop, or '': the changes of the VM are put into its disks on both sides
# then, and a volume that gets full stops every VM on it. What the other VMs wrote stays where it is meanwhile.
function Get-AcrossMergeStop {
    param($Ctx)
    foreach ($room in @(Get-AcrossRooms -Scan $Ctx.Scan -Of @($Ctx))) {
        $need = [math]::Ceiling($script:AcrossSync.RoomGB / 2 + $room.Changes)
        if ($room.FreeGB -ge $need) { continue }
        return ("$(Get-AcrossRoomText -Cluster $Ctx.Scan.From.Name -Room $room), and Hyper-V can need $(Format-GB $need) there to put the changes of " +
            "$($Ctx.Name) into its old disks: free some room, then try again")
    }
    $new = Get-AcrossNewStop -Ctx $Ctx -Bytes (Get-AcrossChangesNow -Ctx $Ctx)
    if (-not $new) { return '' }
    return "${new}: free some room, then try again"
}

# The VM that has to give up its copy because an old volume gets short of room, as @{ Ctx; Why }, or $null: the one there whose copy began last, and has one
# still. Short: less than Hyper-V can need to put the changes of all of them into the old disks, and some GB.
function Get-AcrossGiveUp {
    param($Scan)
    foreach ($room in @(Get-AcrossRooms -Scan $Scan -Of @(Get-AcrossStanding -Scan $Scan))) {
        if ($room.FreeGB -ge $room.Changes + $script:AcrossSync.RoomGB / 2) { continue }
        $why = "$(Get-AcrossRoomText -Cluster $Scan.From.Name -Room $room), and the copied VMs have $(Format-GB $room.Changes) of changes there"
        $last = @($room.Of | Where-Object { -not $_.Sync.Gone })[-1]
        if ($last) { return @{ Ctx = $last; Why = $why } }
    }
}

# Looks at the old volumes of every VM of this run that stands on checkpoints. Hyper-V would stop every VM on a volume that is full: before that a copy is given
# up, the checkpoints of its VM go, and its changes are back in its disks before the next look. For the VM that is copied now ($Now) that is an error. One
# figure alone ends no copy of hours: a volume can show none for a moment, so a second look must say the same. Checkpoints that could not be deleted before are
# tried again.
function Assert-AcrossRooms {
    param($Scan, $Now)
    if ($Now) { $Now.Sync.Full = '' }
    foreach ($vm in @(Get-AcrossStanding -Scan $Scan | Where-Object { $_.Sync.Stuck })) { $null = Clear-AcrossSyncPoints -Ctx $vm }
    while (Get-AcrossGiveUp -Scan $Scan) {
        Start-Sleep -Seconds 10
        $short = Get-AcrossGiveUp -Scan $Scan
        if (-not $short) { break }
        $short.Ctx.Sync.Full = $short.Why
        if ($Now -and $short.Ctx.Id -eq $Now.Id) { throw "$($short.Why): the copy ends here, before the VMs on that volume stop" }
        Write-Line 'WARN' "The copy of $($short.Ctx.Name) is given up: $($short.Why). $($short.Ctx.Name) runs on where it is."
        Clear-AcrossSync -Ctx $short.Ctx
    }
    $Scan.RoomUnread = $false
}

# The same look while a file is copied, or while nobody answers. One that fails says nothing about the room, and ends no copy of hours: only a volume without
# room does. It is said once.
function Watch-AcrossRooms {
    param($Scan, $Now)
    try { Assert-AcrossRooms -Scan $Scan -Now $Now }
    catch {
        if ($Now -and $Now.Sync.Full) { throw }
        $why = (Get-MoveErrorLine $_).TrimEnd('.')
        if (-not $Scan.RoomUnread) { Write-Line 'WARN' "The room of the old volumes could not be read just now ($why). It is read again." }
        $Scan.RoomUnread = $true
    }
}
