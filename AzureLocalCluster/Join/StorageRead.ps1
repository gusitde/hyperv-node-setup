# What task 18.7 reads of the storage of a cluster, through one of its nodes, and of the VMs on each volume, through each node.
# It only reads. A read that fails throws: nothing is taken as read.

# Runs on a node: the nodes, the storage jobs that run, what the pool has free, and every volume: its health, how many copies
# of its data it keeps, how many losses it stands (Loss), across what the copies lie (Spread: StorageScaleUnit is a server,
# PhysicalDisk only a drive), its folder below C:\ClusterStorage and what is used of it ($null for a volume that has no folder).
# A volume that is made of tiers says nothing of its copies itself: its weakest tier speaks for it. The folder is found by the
# id of the volume: a name may have been changed on one side only.
$script:JoinStorageScript = {
    $nodes = @(Get-ClusterNode -ErrorAction Stop | Sort-Object Name | ForEach-Object { @{ Name = "$($_.Name)"; State = "$($_.State)" } })
    $shared = @(Get-ClusterSharedVolume -ErrorAction Stop | ForEach-Object {
            $info = @($_.SharedVolumeInfo)[0]
            $id = $_ | Get-ClusterParameter -Name VirtualDiskId -ErrorAction SilentlyContinue
            @{ Id = [string]$id.Value; Path = [string]$info.FriendlyVolumeName; Used = [long]$info.Partition.UsedSpace } })
    $volumes = @()
    foreach ($disk in @(Get-VirtualDisk -ErrorAction Stop)) {
        $from = @($disk)
        if (-not $disk.FaultDomainAwareness) { $from = @(Get-StorageTier -VirtualDisk $disk -ErrorAction Stop) }
        $mine = @($shared | Where-Object { $_.Id -and "$($disk.ObjectId)" -like "*$($_.Id)*" })[0]
        $used = $null
        if ($mine) { $used = $mine.Used }
        $weak = @($from | Where-Object { "$($_.FaultDomainAwareness)" -eq 'PhysicalDisk' -or -not $_.FaultDomainAwareness })[0]
        if (-not $weak) { $weak = $from[0] }
        $volumes += @{ Name = "$($disk.FriendlyName)"; Health = "$($disk.HealthStatus)"; Kind = "$($weak.ResiliencySettingName)"
            Copies = [int](@($from | ForEach-Object { [int]$_.NumberOfDataCopies }) | Measure-Object -Minimum).Minimum
            Loss = [int](@($from | ForEach-Object { [int]$_.PhysicalDiskRedundancy }) | Measure-Object -Minimum).Minimum
            Spread = "$($weak.FaultDomainAwareness)"; Path = "$($mine.Path)"; Used = $used }
    }
    $pool = @(Get-StoragePool -IsPrimordial $false -ErrorAction Stop)[0]
    @{ Nodes = $nodes; Volumes = $volumes; Pool = "$($pool.FriendlyName)"; Free = [long]($pool.Size - $pool.AllocatedSize)
        Jobs = @(Get-StorageJob -ErrorAction Stop | Where-Object { "$($_.JobState)" -ne 'Completed' }).Count }
}

# Runs on a node: its VMs, each with the folders below C:\ClusterStorage that hold a disk of it.
$script:JoinVmDisksScript = {
    foreach ($vm in @(Get-VM -ErrorAction Stop)) {
        $paths = @(Get-VMHardDiskDrive -VM $vm -ErrorAction Stop | ForEach-Object { [string]$_.Path })
        $on = @($paths | ForEach-Object { [regex]::Match($_, '(?i)\A[a-z]:\\ClusterStorage\\([^\\]+)\\').Groups[1].Value } | Where-Object { $_ })
        @{ Name = "$($vm.Name)"; On = @($on | Select-Object -Unique) }
    }
}

# The storage of the cluster as a node sees it now.
function Get-JoinStorage {
    param([string]$Node)
    return (Get-ChapterTwoFromNode -Node $Node -Script $script:JoinStorageScript)
}

# The VMs of one node, each with the volumes that hold a disk of it.
function Get-JoinVmDisks {
    param([string]$Node)
    return @(Get-ChapterTwoFromNode -Node $Node -Script $script:JoinVmDisksScript)
}

# The names of the VMs on each volume, by the folder of the volume, read on every node that is up; and the nodes whose VMs
# were not read, each with the reason.
function Read-JoinVolumeVms {
    param([object[]]$Nodes)
    $found = @{ On = @{}; Unread = @() }
    foreach ($node in @($Nodes)) {
        if ("$($node.State)" -eq 'Down') { $found.Unread += "$($node.Name): it is down"; continue }
        try { $vms = @(Get-JoinVmDisks -Node "$($node.Name)") }
        catch { $found.Unread += "$($node.Name): $((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim())"; continue }
        foreach ($vm in $vms) {
            foreach ($folder in @($vm.On)) { $found.On["$folder"] = @(@($found.On["$folder"]) + @("$($vm.Name)") | Where-Object { $_ } | Sort-Object -Unique) }
        }
    }
    return $found
}
