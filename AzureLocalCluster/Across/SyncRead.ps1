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
#   Sum      what the copies came to: @{ Bytes; Copy; Back }; Last: the bytes of the last round
#   Gone     the copy was taken away again, or is the VM now
#   Full     the old volume had no room any more: nothing is tried again; Watched: its room is looked at while a file is copied (task V.2b)

# Name: the checkpoints of the wizard bear it, with a number. Small: changes of this size are copied while the VM is off. Large: with more than this in the
# last round the VM would be off for long, and that is asked. Rounds: how often the changes are copied at most while it runs. RoomGB: what the old volume
# must have free for them, beside the memory of the VM and a twentieth of its size. MergeMinutes: how long Hyper-V may take to put changes into the old
# disks, beside the time that MergeRate (bytes a second) gives for their size. Again: the largest file that is read once more while the VM is off. Tries and
# Wait: how often the copy of a file is tried while the VM runs, and the seconds between two tries.
$script:AcrossSync = @{ Name = 'HyperV-Node copy'; Small = 256MB; Large = 4GB; Rounds = 5; RoomGB = 20; MergeMinutes = 15; MergeRate = 50MB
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
# again and compared, unless it is larger than $UpTo: that would take too long while the VM is off.
function Get-AcrossPieceOther {
    param($Ctx, [int64]$UpTo = [int64]::MaxValue)
    foreach ($file in @($Ctx.Sync.Disks | ForEach-Object { $_.Pieces })) {
        $same = ((Get-MoveFileLength -Path $file.From) -eq [int64]$file.Bytes)
        if ($same -and (Get-MoveFileTime -Path $file.From) -eq $file.Written) { continue }
        if ($same -and [int64]$file.Bytes -le $UpTo -and (Test-MoveDiskAsRead -File $file -PollSeconds ([int]$Ctx.Cfg.PollSeconds))) { continue }
        return "$($file.Source) was changed after it was copied"
    }
    return ''
}

# The volume of the old cluster that holds disks of the VM and has the least room: @{ Path; FreeGB }, or $null when none is known. A thin volume has no more
# room than the storage pool under it. An error goes to the caller.
function Get-AcrossSyncVolume {
    param($Ctx)
    $files = @($Ctx.Row.files | Where-Object { $_ } | ForEach-Object { "$($_.Path)" })
    $all = @(Get-ClusterVolumes -Cluster "$($Ctx.Scan.From.Address)" | Where-Object { "$($_.Path)" -and $null -ne $_.FreeGB })
    $mine = @($all | Where-Object { $path = "$($_.Path)"; @($files | Where-Object { Test-AcrossPathIn -Path $_ -Places @($path) }).Count -gt 0 })
    foreach ($volume in $mine) {
        $pool = Get-NodePoolRoom -Fqdn "$($Ctx.Node.Fqdn)" -Volume $volume -Nodes @($Ctx.Scan.From.Nodes).Count
        if ($pool.Known -and $null -ne $pool.FreeGB) { $volume.FreeGB = [math]::Min([double]$volume.FreeGB, [double]$pool.FreeGB) }
    }
    return @($mine | Sort-Object { [double]$_.FreeGB })[0]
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
    $why = "while it is copied, its changes are written to its old volume"
    try { $room = Get-AcrossSyncVolume -Ctx $Ctx } catch { "$why, and whose room could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))"; return }
    $need = [math]::Ceiling([double]$script:AcrossSync.RoomGB + [double]$Ctx.Row.memNeedGB + [double]$Ctx.Row.usedGB / 20)
    if (-not $room) { "$why, and no volume of $($Ctx.Scan.From.Name) was found that holds its disks"; return }
    if ([double]$room.FreeGB -lt $need) { "$why, and $($room.Path) has only $(Format-GB $room.FreeGB) free: $(Format-GB $need) are needed" }
}

# Why no further checkpoint of the VM is made now, as a sentence without its full stop, or '': its old volume must have room for changes, and for the
# memory of the VM, which Hyper-V keeps in a checkpoint when Windows in the VM does not help with it.
function Get-AcrossPointStop {
    param($Ctx)
    $room = Get-AcrossSyncVolume -Ctx $Ctx
    $need = [math]::Ceiling($script:AcrossSync.RoomGB / 2 + [double]$Ctx.Row.memNeedGB)
    if (-not $room -or [double]$room.FreeGB -ge $need) { return '' }
    return "$($room.Path) has only $(Format-GB $room.FreeGB) free, and $(Format-GB $need) are needed for another checkpoint of $($Ctx.Name)"
}

# Ends a copy before the old volume is full: Hyper-V would stop every VM there that needs room. What was used on it since the first copy of this run began
# can be needed once more, when the changes are put into the disks, so that much must be free still, and some GB on top. Looked at before each file and once a
# minute while one is copied (MoveReadLook).
function Assert-AcrossSyncRoom {
    param($Ctx)
    $room = Get-AcrossSyncVolume -Ctx $Ctx
    if (-not $room) { return }
    $first = $Ctx.Scan.RoomFirst
    if (-not $first.ContainsKey("$($room.Path)")) { $first["$($room.Path)"] = [double]$room.FreeGB }
    $used = [math]::Max(0, $first["$($room.Path)"] - [double]$room.FreeGB)
    if ([double]$room.FreeGB -ge $used + $script:AcrossSync.RoomGB / 2) { return }
    $Ctx.Sync.Full = $true
    throw ("$($room.Path) on $($Ctx.Scan.From.Name) has only $(Format-GB $room.FreeGB) free, and $(Format-GB $used) were used there since the copy " +
        'began: the copy ends here, before the VMs on that volume stop')
}

# The look at the room while a file is copied. One that fails says nothing about the room, and ends no copy of hours: only a volume without room does.
function Watch-AcrossSyncRoom {
    param($Ctx)
    try { Assert-AcrossSyncRoom -Ctx $Ctx }
    catch {
        if ($Ctx.Sync.Full) { throw }
        Write-Line 'WARN' "The room of the old volume could not be read just now ($((Get-MoveErrorLine $_).TrimEnd('.'))). The copy goes on."
    }
}
