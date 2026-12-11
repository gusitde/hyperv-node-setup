# The storage pool under a shared volume of the cluster, read on a node over CIM (namespace
# root\Microsoft\Windows\Storage, as Scan/Health.ps1 reads the health). A thin volume can show more
# free space than its pool has: Azure Local makes thin volumes, and every volume of the cluster takes
# its room from the same pool. So the room for a VM is the smaller of the two. Read only.

$script:StorageSpace = 'root\Microsoft\Windows\Storage'

# The virtual disk of the storage whose FriendlyName is $Name, read on a node. Exactly one must
# carry that name: it is the virtual disk of a shared volume whose resource name holds it. The name
# is compared here, never put into a query. Throws when there is not exactly one, or the read fails.
function Get-NodeVirtualDisk {
    param([string]$Fqdn, [string]$Name)
    if (-not $Name) { throw 'the name of its virtual disk is not known (the resource name of the volume holds none)' }
    $all = @(Get-CimInstance -ComputerName $Fqdn -Namespace $script:StorageSpace -ClassName MSFT_VirtualDisk -ErrorAction Stop)
    $found = @($all | Where-Object { "$($_.FriendlyName)" -ieq $Name })
    if ($found.Count -ne 1) { throw "$($found.Count) virtual disks are named $Name, not one" }
    return $found[0]
}

# The storage pool of a virtual disk (not the primordial one). Throws when there is not exactly one,
# or the read fails. The association is read with the session that the virtual disk came from.
function Get-NodeDiskPool {
    param([string]$Fqdn, $Disk)
    $pools = @(Get-CimAssociatedInstance -InputObject $Disk -ResultClassName MSFT_StoragePool -ErrorAction Stop)
    $found = @($pools | Where-Object { -not $_.IsPrimordial })
    if ($found.Count -ne 1) { throw "the virtual disk lies in $($found.Count) storage pools on $Fqdn, not in one" }
    return $found[0]
}

# The room a pool keeps free for a repair, in GB: the largest of its disks that is no journal disk
# (Usage 5), times the number of servers of the cluster, at most 4 (Microsoft's advice: one capacity
# drive per server, up to 4 drives). Throws when the disks cannot be read or there is none.
function Get-PoolReserveGB {
    param([string]$Fqdn, $Pool, [int]$Nodes)
    $disks = @(Get-CimAssociatedInstance -InputObject $Pool -ResultClassName MSFT_PhysicalDisk -ErrorAction Stop)
    $capacity = @($disks | Where-Object { (Get-CimNumber -Object $_ -Name 'Usage' -Names $script:CimUsageNames) -ne 5 } | ForEach-Object { [double]$_.Size })
    if ($capacity.Count -eq 0) { throw "the storage pool on $Fqdn lists no capacity disk" }
    $largest = ($capacity | Measure-Object -Maximum).Maximum
    return [math]::Round($largest / 1GB * [math]::Min([math]::Max($Nodes, 1), 4), 1)
}

# How much pool a GB of the volume takes: FootprintOnPool / AllocatedSize, never below the number of
# data copies of a mirror (a figure below would make the pool look larger than it is), never below 1.
function Get-PoolRatio {
    param($Disk)
    $ratio = [double]$Disk.FootprintOnPool / [double]$Disk.AllocatedSize
    $copies = [double]$Disk.NumberOfDataCopies
    if ("$($Disk.ResiliencySettingName)" -eq 'Mirror' -and $ratio -lt $copies) { $ratio = $copies }
    return [math]::Max($ratio, 1)
}

# The room of a thin volume's pool, filled into $Out (see Get-NodePoolRoom).
function Set-PoolRoomThin {
    param($Out, [string]$Fqdn, $Disk, [int]$Nodes)
    $pool = Get-NodeDiskPool -Fqdn $Fqdn -Disk $Disk
    $Out.Ratio = Get-PoolRatio -Disk $Disk
    $reserve = Get-PoolReserveGB -Fqdn $Fqdn -Pool $pool -Nodes $Nodes
    $Out.PoolRoomGB = [math]::Round(([double]$pool.Size - [double]$pool.AllocatedSize) / 1GB - $reserve, 1)
    $byPool = [math]::Max([math]::Round($Out.PoolRoomGB / $Out.Ratio, 1), 0)
    $Out.FreeGB = [math]::Min([double]$Out.FsFreeGB, $byPool)
    if ($byPool -lt [double]$Out.FsFreeGB) { $Out.Limit = 'pool' }
    $alerts = @($pool.ThinProvisioningAlertThresholds | Where-Object { $null -ne $_ } | ForEach-Object { [int]$_ })
    $Out.AlertPct = 70
    if ($alerts.Count -gt 0) { $Out.AlertPct = ($alerts | Measure-Object -Minimum).Minimum }
    $Out.AlertRoomGB = [math]::Round(([double]$pool.Size * $Out.AlertPct / 100 - [double]$pool.AllocatedSize) / 1GB / $Out.Ratio, 1)
    $Out.PoolSizeGB = [math]::Round([double]$pool.Size / 1GB, 1)
    $Out.PoolUsedGB = [math]::Round([double]$pool.AllocatedSize / 1GB, 1)
}

# The room for VMs on a shared volume, read now on a node. $Volume is a volume of Get-ClusterVolumes.
# Returns @{ Known; Why; Thin; Ratio; FsFreeGB; PoolRoomGB; FreeGB; Limit; AlertPct; AlertRoomGB }:
# a fixed volume (ProvisioningType 2) has FreeGB = FsFreeGB; a thin one (1) the smaller of the
# volume and its pool, Limit 'pool' when the pool is the smaller. Known is $false, with Why, when
# the virtual disk, its type or its pool could not be read. Never throws.
function Get-NodePoolRoom {
    param([string]$Fqdn, $Volume, [int]$Nodes)
    $out = @{ Known = $false; Why = ''; Thin = $false; Ratio = 1; FsFreeGB = $Volume.FreeGB; PoolRoomGB = $null; FreeGB = $null
        Limit = 'volume'; AlertPct = $null; AlertRoomGB = $null; PoolSizeGB = $null; PoolUsedGB = $null }
    if ($null -eq $Volume.FreeGB) { $out.Why = 'the volume shows no free space (it is not Online)'; return $out }
    try {
        $disk = Get-NodeVirtualDisk -Fqdn $Fqdn -Name "$($Volume.Disk)"
        $type = "$($disk.ProvisioningType)"
        if (@('2', 'Fixed') -contains $type) { $out.FreeGB = $out.FsFreeGB; $out.Known = $true; return $out }
        if (@('1', 'Thin') -notcontains $type) { $out.Why = "its virtual disk is neither thin nor fixed (provisioning type $type)"; return $out }
        if ([double]$disk.AllocatedSize -le 0) { $out.Why = 'its virtual disk shows no allocated size'; return $out }
        $out.Thin = $true
        Set-PoolRoomThin -Out $out -Fqdn $Fqdn -Disk $disk -Nodes $Nodes
        $out.Known = $true
    }
    catch { $out.Why = Get-MoveErrorLine $_ }
    return $out
}
