# The stand-in world of phase 5, part 6: the cluster roles, the shared volumes and the storage pool under them. ASCII only.
# The storage of a node is read over CIM (namespace root\Microsoft\Windows\Storage) from the tables of the node:
#   $W.Nodes[fqdn].VDisks   MSFT_VirtualDisk: FriendlyName, ProvisioningType (1 thin, 2 fixed), AllocatedSize, FootprintOnPool,
#                           NumberOfDataCopies, ResiliencySettingName, HealthStatus, PoolName ('' = the pool of the node)
#   $W.Nodes[fqdn].Pools    MSFT_StoragePool: FriendlyName, Size, AllocatedSize, ThinProvisioningAlertThresholds, IsPrimordial, TestDisks
#   a pool's TestDisks      MSFT_PhysicalDisk: Size, Usage (1 auto, 5 journal)
# Get-CimAssociatedInstance goes from a virtual disk to its pool and from a pool to its disks. The health of a virtual disk is also
# what the old table $W.VDisks says (the health read of phase 3 and of the destination): a status other than 0 in either wins.
# Per node: VDiskCimThrow (text: the virtual disks cannot be read, the health too), PoolCimThrow (text: pools, their disks and
# the association cannot be read).

# The cluster role (group) of a VM on a node. Priority 3000 = High, 2000 = Medium, 1000 = Low, 0 = no auto start. The further
# settings are what Get-ClusterGroup shows: anti-affinity classes, failover threshold, failover period in hours, failback.
function global:Add-HVMoveRole {
    param($W, $Vm, [string]$Node, [string]$Group = '', [int]$Priority = 2000, [string[]]$Preferred = @(), [string[]]$ExtraTypes = @(),
        [string]$State = '', [string[]]$AntiAffinity = @(), [int]$Threshold = 1, [int]$Period = 6, [string]$Failback = 'Prevent')
    if (-not $Group) { $Group = "$($Vm.Name)" }
    if (-not $State) { $State = $(if ("$($Vm.State)" -eq 'Running') { 'Online' } else { 'Offline' }) }
    $types = @('Virtual Machine', 'Virtual Machine Configuration') + @($ExtraTypes)
    $owner = (("$(Resolve-HVMoveWhere $Node)" -split '\.')[0]).ToUpper()
    $W.ClusterRoles["$($Vm.VMId)".ToLower()] = @{ Name = $Group; State = $State; Owner = $owner; Priority = $Priority
        Preferred = @($Preferred); Types = $types; VMId = "$($Vm.VMId)"; AntiAffinity = @($AntiAffinity)
        FailoverThreshold = $Threshold; FailoverPeriod = $Period; AutoFailback = $Failback }
    $Vm.IsClustered = $true
}

# One virtual disk of the storage (MSFT_VirtualDisk). A thin disk has allocated what the volume uses; its footprint on the pool is
# the ratio times that (3 = a three way mirror, which reports 3 data copies).
function global:New-HVMoveVDisk {
    param([string]$Name, [string]$Node, [bool]$Thin, [double]$SizeGB, [double]$FreeGB, [double]$Ratio = 3)
    $used = [math]::Max($SizeGB - $FreeGB, 1)
    $alloc = $(if ($Thin) { $used } else { $SizeGB })
    $mirror = ($Ratio -ge 2)
    return [pscustomobject]@{ FriendlyName = $Name; ProvisioningType = $(if ($Thin) { 1 } else { 2 }); AllocatedSize = [int64]($alloc * 1GB)
        FootprintOnPool = [int64]($alloc * $Ratio * 1GB); NumberOfDataCopies = $(if ($mirror) { [int][math]::Round($Ratio) } else { 1 })
        ResiliencySettingName = $(if ($mirror) { 'Mirror' } else { 'Parity' }); HealthStatus = 0; Size = [int64]($SizeGB * 1GB)
        PoolName = ''; TestNode = $Node }
}

# A shared volume of the cluster (what Get-ClusterSharedVolume lists). Its virtual disk is the name in the parentheses of -Name
# (or -Disk) and is made on every node: fixed, or thin with -Thin. A volume that is not Online has no SharedVolumeInfo.
function global:Add-HVMoveVolume {
    param($W, [string]$Name, [string]$Path, [double]$FreeGB = 2000, [double]$SizeGB = 4000, [string]$State = 'Online', [switch]$Thin,
        [double]$FootprintRatio = 3, [string]$Disk = '')
    $W.ClusterVolumes = @($W.ClusterVolumes) + @(@{ Name = $Name; Path = $Path; State = $State; FreeGB = $FreeGB; SizeGB = $SizeGB })
    if (-not $Disk -and $Name -match '\(([^()]+)\)\s*\z') { $Disk = $Matches[1] }
    if (-not $Disk) { return }
    foreach ($fqdn in @($W.Nodes.Keys)) {
        $vd = New-HVMoveVDisk -Name $Disk -Node $fqdn -Thin ([bool]$Thin) -SizeGB $SizeGB -FreeGB $FreeGB -Ratio $FootprintRatio
        $W.Nodes[$fqdn].VDisks = @($W.Nodes[$fqdn].VDisks) + $vd
    }
}

# The volume that Azure Local keeps for itself (Infrastructure_1 by default).
function global:Add-HVMoveInfraVolume {
    param($W, [string]$Name = 'Infrastructure_1', [double]$FreeGB = 300, [double]$SizeGB = 500)
    Add-HVMoveVolume -W $W -Name "Cluster Virtual Disk ($Name)" -Path "C:\ClusterStorage\$Name" -FreeGB $FreeGB -SizeGB $SizeGB
}

# No shared volume and no virtual disk any more (a test then adds its own).
function global:Clear-HVMoveVolumes {
    param($W)
    $W.ClusterVolumes = @()
    foreach ($fqdn in @($W.Nodes.Keys)) { $W.Nodes[$fqdn].VDisks = @() }
}

# The virtual disk of a node by its name, or $null.
function global:Get-HVMoveVDisk {
    param($W, [string]$Node, [string]$Name)
    return (@($W.Nodes[(Resolve-HVMoveWhere $Node)].VDisks) | Where-Object { $_.FriendlyName -eq $Name } | Select-Object -First 1)
}

# The storage pool of a node (every node when -Node is empty): -SizeGB and -AllocatedGB of the pool, -Alert the thin provisioning
# alert threshold(s) in percent, -DiskGB the size of a capacity disk, -DiskCount how many. A journal disk is made too, twice the
# size of a capacity disk, so that a product that counts it gets a bigger reserve. -Append adds a second pool.
function global:Add-HVMovePool {
    param($W, [string]$Node = '', [double]$SizeGB = 60000, [double]$AllocatedGB = 6000, $Alert = @(70), [double]$DiskGB = 3840,
        [int]$DiskCount = 4, [string]$Name = 'S2D on AZL-OLD', [switch]$Append)
    $targets = @($W.Nodes.Keys)
    if ($Node) { $targets = @(Resolve-HVMoveWhere $Node) }
    foreach ($fqdn in $targets) {
        $disks = @(1..$DiskCount | ForEach-Object { [pscustomobject]@{ Size = [int64]($DiskGB * 1GB); Usage = 1; TestNode = $fqdn } })
        $disks += [pscustomobject]@{ Size = [int64]($DiskGB * 2GB); Usage = 5; TestNode = $fqdn }
        $pool = [pscustomobject]@{ FriendlyName = $Name; Size = [int64]($SizeGB * 1GB); AllocatedSize = [int64]($AllocatedGB * 1GB)
            ThinProvisioningAlertThresholds = @($Alert); IsPrimordial = $false; TestDisks = $disks; TestNode = $fqdn }
        $keep = $(if ($Append) { @($W.Nodes[$fqdn].Pools) } else { @() })
        $W.Nodes[$fqdn].Pools = @($keep) + $pool
    }
}

# The virtual disks of a node as the read answers: the rows of the node, the health of the old table of the world applied.
function global:Get-HVMoveVDiskRows {
    param($Node)
    $old = @($global:HVWorld.VDisks)
    $rows = @()
    foreach ($row in @($Node.VDisks)) {
        $copy = $row.PSObject.Copy()
        $same = @($old | Where-Object { $_.FriendlyName -eq $row.FriendlyName }) | Select-Object -First 1
        if ($same -and "$($row.HealthStatus)" -eq '0') { $copy.HealthStatus = $same.HealthStatus }
        $rows += $copy
    }
    foreach ($o in $old) { if (@($rows | Where-Object { $_.FriendlyName -eq $o.FriendlyName }).Count -eq 0) { $rows += $o } }
    return $rows
}

# The storage classes of a node that has the tables above: @{ Rows } or $null (the old answers stand for any other read).
function global:Get-HVMoveStorageCim {
    param([string]$ClassName, [string]$ComputerName)
    $node = Get-HVNodeOf -ComputerName $ComputerName
    $storage = @('MSFT_VirtualDisk', 'MSFT_StoragePool', 'MSFT_PhysicalDisk')
    if (-not $node -or -not $node.ContainsKey('VDisks') -or $storage -notcontains $ClassName) { return $null }
    if ($ClassName -eq 'MSFT_VirtualDisk') {
        if ($node.VDiskCimThrow) { throw "$($node.VDiskCimThrow)" }
        if ($global:HVWorld.StorageCimThrow) { throw 'no storage namespace' }
        return @{ Rows = @(Get-HVMoveVDiskRows -Node $node) }
    }
    if ($node.PoolCimThrow) { throw "$($node.PoolCimThrow)" }
    if ($ClassName -eq 'MSFT_StoragePool') { return @{ Rows = @($node.Pools) } }
    return @{ Rows = @($node.Pools | ForEach-Object { $_.TestDisks }) }
}

# Get-CimAssociatedInstance: from a virtual disk to its pool (the pool of its PoolName, else every pool of the node), from a pool to
# its physical disks.
function global:Get-HVMoveAssociated {
    param($InputObject, [string]$ResultClassName)
    $node = Get-HVNodeOf -ComputerName "$($InputObject.TestNode)"
    if (-not $node) { throw 'The input object is not a CIM instance that this world knows.' }
    if ($node.PoolCimThrow) { throw "$($node.PoolCimThrow)" }
    if ($ResultClassName -eq 'MSFT_PhysicalDisk') { return @($InputObject.TestDisks) }
    $pools = @($node.Pools)
    if ($InputObject.PoolName) { $pools = @($pools | Where-Object { $_.FriendlyName -eq "$($InputObject.PoolName)" }) }
    return $pools
}

function global:Install-HVMocksMoveStorage {
    Mock Get-CimAssociatedInstance {
        Add-HVCall 'Get-CimAssociatedInstance'
        Get-HVMoveAssociated -InputObject $InputObject -ResultClassName $ResultClassName
    }
}
