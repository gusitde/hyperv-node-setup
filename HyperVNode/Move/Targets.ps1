# The destination of a move, read now: this server, or a node with a shared volume. What could not
# be read is kept with the first line of its error: a blocker that needs it stops the move.

# The destination of a move as the blockers judge it.
#   Side, Label, Fqdn   host (this server, Fqdn '') or cluster (a node)
#   Versions            the configuration versions that run there
#   FreeGB              the room for the disks (for a thin volume the smaller of the volume and its pool)
#   FreeMemoryGB        free memory
#   Rows                the VMs that are there already (id, name, state, macs)
#   Switches, Switch    the switches there ($null: not read) and the one for a card whose switch is missing
#   Wishes              MAC address -> the switch a card was on before it left that side (the record)
#   Chosen              switch name at the source -> switch chosen for it there
#   Unread              @( @{ What; Why; Only } ): what could not be read; Only 'running' for a fact
#                       that only a running VM needs (the memory)
#   Stops               whole sentences of what is wrong there
#   Unhealthy, Jobs     virtual disks of the cluster that are not healthy, and running storage jobs
#   Limit               'volume' or 'pool': which of the two set FreeGB
#   AlertPct, AlertRoomGB   the lowest alert line of a thin pool, and the room below it
#   NoRepair            the time when repairing a report changed a running VM on this cluster, or ''
#   Volume, VolumeFreeGB, PoolRoomGB, Thin   the volume as read now, its own free space, the pool's room
function New-MoveTarget {
    param([string]$Side, [string]$Label, [string]$Fqdn, [string[]]$Versions, $FreeGB, $FreeMemoryGB, [object[]]$Rows)
    return @{ Side = $Side; Label = $Label; Fqdn = $Fqdn; Versions = @($Versions | Where-Object { $_ }); FreeGB = $FreeGB
        FreeMemoryGB = $FreeMemoryGB; Rows = @($Rows | Where-Object { $_ }); Switches = $null; Switch = ''; Wishes = @{}; Chosen = @{}
        Unread = @(); Stops = @(); Unhealthy = @(); Jobs = 0; Limit = 'volume'; AlertPct = $null; AlertRoomGB = $null; NoRepair = ''
        PoolSizeGB = $null; PoolUsedGB = $null; Ratio = 1
        Volume = $null; VolumeFreeGB = $null; PoolRoomGB = $null; Thin = $false }
}

# Notes a fact of a destination that could not be read.
function Add-MoveUnread {
    param($Target, [string]$What, [string]$Why, [string]$Only = '')
    $Target.Unread = @($Target.Unread) + @(@{ What = $What; Why = $Why; Only = $Only })
}

# Runs one read for a destination. Returns what the read gives; when it throws, the fact is noted as
# unread with the first line of the error, and nothing is returned.
function Invoke-MoveRead {
    param($Target, [string]$What, [scriptblock]$Read, [string]$Only = '')
    try { return (& $Read) }
    catch { Add-MoveUnread -Target $Target -What $What -Why (Get-MoveErrorLine $_) -Only $Only }
}

# The switch of this server for a card whose switch this server lacks: the switch of the settings
# when this server has it, else its only switch, else ''.
function Get-HostMoveSwitch {
    param($Cfg, [string[]]$Have)
    $have = @($Have | Where-Object { $_ })
    if ("$($Cfg.SwitchName)" -and $have -contains "$($Cfg.SwitchName)") { return "$($Cfg.SwitchName)" }
    if ($have.Count -eq 1) { return "$($have[0])" }
    return ''
}

# This server as the destination of a move, read now: the versions it runs, the free space of its
# data volume, its free memory, the VMs it holds (with their fixed MAC addresses) and its switches.
function Get-HostMoveTarget {
    param($Cfg)
    $t = New-MoveTarget -Side 'host' -Label "$env:COMPUTERNAME".ToUpperInvariant() -Fqdn '' -Versions @() -FreeGB $null -FreeMemoryGB $null -Rows @()
    $before = @($t.Unread).Count
    $t.Versions = @(Invoke-MoveRead -Target $t -What 'the configuration versions it runs' -Read {
            Get-VMHostSupportedVersion -ErrorAction Stop | ForEach-Object { "$($_.Version)" } } | Where-Object { $_ })
    if ($t.Versions.Count -eq 0 -and @($t.Unread).Count -eq $before) {
        Add-MoveUnread -Target $t -What 'the configuration versions it runs' -Why 'Hyper-V named none'
    }
    $letter = "$($Cfg.DriveLetter)"
    $t.FreeGB = Invoke-MoveRead -Target $t -What "the free space of the data volume ${letter}:" -Read {
        [math]::Round([double](Get-Volume -DriveLetter $letter -ErrorAction Stop).SizeRemaining / 1GB, 1) }
    $memory = Get-NodeFreeMemoryGB -Fqdn ''
    $t.FreeMemoryGB = $memory.GB
    if ($null -eq $memory.GB) { Add-MoveUnread -Target $t -What 'the free memory' -Why $memory.Why -Only 'running' }
    $t.Rows = @(Invoke-MoveRead -Target $t -What 'the list of its VMs' -Read { Get-MoveNames -Fqdn '' })
    $before = @($t.Unread).Count
    $names = @(Invoke-MoveRead -Target $t -What 'its virtual switches' -Read { Get-VMSwitch -ErrorAction Stop | ForEach-Object { "$($_.Name)" } })
    if (@($t.Unread).Count -eq $before) { $t.Switches = @($names | Where-Object { $_ }) }
    $t.Switch = Get-HostMoveSwitch -Cfg $Cfg -Have @($t.Switches)
    return $t
}

# A volume of the cluster as it is now, read again from the cluster it was chosen from (the table
# carries that name in Cluster). Returns @{ Volume; Why }: Volume $null with Why when it is not
# listed any more or the list cannot be read. Without a cluster name the table is taken as given.
function Read-MoveVolumeNow {
    param($Volume)
    if (-not "$($Volume.Cluster)") { return @{ Volume = $Volume; Why = '' } }
    try { $all = @(Get-ClusterVolumes -Cluster "$($Volume.Cluster)") }
    catch { return @{ Volume = $null; Why = (Get-MoveErrorLine $_) } }
    $now = @($all | Where-Object { "$($_.Name)" -ieq "$($Volume.Name)" }) | Select-Object -First 1
    if (-not $now) { return @{ Volume = $null; Why = 'the cluster does not list it now' } }
    $now.Cluster = "$($Volume.Cluster)"
    return @{ Volume = $now; Why = '' }
}

# A volume of the cluster as it is now, or $null (see Read-MoveVolumeNow).
function Get-MoveVolumeNow {
    param($Volume)
    return (Read-MoveVolumeNow -Volume $Volume).Volume
}

# The volume of a node target, read now: Online, and its room with the storage pool under it.
function Set-NodeTargetVolume {
    param($Target, $Volume, [int]$Nodes)
    $read = Read-MoveVolumeNow -Volume $Volume
    if (-not $read.Volume) { Add-MoveUnread -Target $Target -What "the volume $($Volume.Path)" -Why $read.Why; return }
    $now = $read.Volume
    $Target.Volume = $now
    if ("$($now.State)" -ne 'Online') { $Target.Stops = @($Target.Stops) + "the volume $($Volume.Path) is $($now.State) now, not Online"; return }
    $Target.VolumeFreeGB = $now.FreeGB
    $room = Get-NodePoolRoom -Fqdn "$($Target.Fqdn)" -Volume $now -Nodes $Nodes
    if (-not $room.Known) { Add-MoveUnread -Target $Target -What "the storage pool of $($now.Path)" -Why $room.Why; return }
    $Target.FreeGB = $room.FreeGB; $Target.Limit = $room.Limit; $Target.Thin = $room.Thin
    $Target.PoolRoomGB = $room.PoolRoomGB; $Target.AlertPct = $room.AlertPct; $Target.AlertRoomGB = $room.AlertRoomGB
    $Target.PoolSizeGB = $room.PoolSizeGB; $Target.PoolUsedGB = $room.PoolUsedGB; $Target.Ratio = $room.Ratio
}

# A node with a volume as the destination of a move, read now: the volume and its pool, the node's
# free memory, the VMs it holds, and the health of the cluster's storage. The versions and the
# switches of the node are those that the link read at the start of phase 5. $Nodes: the number of
# servers in the cluster (for the room the pool keeps for a repair).
function Get-NodeMoveTarget {
    param($Node, $Volume, [int]$Nodes)
    $fqdn = "$($Node.Fqdn)"
    $t = New-MoveTarget -Side 'cluster' -Label "$($Node.Name)" -Fqdn $fqdn -Versions @($Node.Facts.Versions) -FreeGB $null -FreeMemoryGB $null -Rows @()
    if ($t.Versions.Count -eq 0) { Add-MoveUnread -Target $t -What 'the configuration versions it runs' -Why 'it named none when phase 5 started' }
    $t.Switches = @($Node.Facts.Switches | Where-Object { $_ } | ForEach-Object { "$_" })
    Set-NodeTargetVolume -Target $t -Volume $Volume -Nodes $Nodes
    $memory = Get-NodeFreeMemoryGB -Fqdn $fqdn
    $t.FreeMemoryGB = $memory.GB
    if ($null -eq $memory.GB) { Add-MoveUnread -Target $t -What 'the free memory' -Why $memory.Why -Only 'running' }
    $t.Rows = @(Invoke-MoveRead -Target $t -What 'the list of its VMs' -Read { Get-MoveNames -Fqdn $fqdn })
    $health = Get-ClusterStorageHealth -Fqdn $fqdn
    if (-not $health.known) {
        $why = "$($health.error)"
        if (-not $why) { $why = 'its storage gave no answer' }
        Add-MoveUnread -Target $t -What "the health of the cluster's storage" -Why $why
    }
    $t.Unhealthy = @($health.unhealthy | Where-Object { $_ }); $t.Jobs = [int]$health.jobs
    return $t
}
