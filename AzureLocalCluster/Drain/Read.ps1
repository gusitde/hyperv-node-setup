# What step 11 reads on the old cluster before one of its nodes is paused, and after it: the cluster as one of
# its nodes sees it, and every node with its memory and its VMs. Each node is read through a remote session of its
# own, from this server: a session to one node cannot ask another node. Every script here only reads. A read that
# fails throws: nothing is taken as read.

# The cluster as one of its nodes sees it: its nodes with their state and how far a drain is, its roles with their
# owner, its witness, its volumes, its virtual disks, and the storage jobs that run.
function Get-ChapterTwoDrainCluster {
    param([string]$Node)
    $read = {
        $nodes = @()
        foreach ($node in @(Get-ClusterNode -ErrorAction Stop | Sort-Object Name)) {
            $nodes += @{ Name = "$($node.Name)"; State = "$($node.State)"; Drain = "$($node.DrainStatus)" }
        }
        $roles = @()
        foreach ($role in @(Get-ClusterGroup -ErrorAction Stop | Sort-Object Name)) {
            $roles += @{ Name = "$($role.Name)"; Kind = "$($role.GroupType)"; Owner = "$($role.OwnerNode)"; State = "$($role.State)" }
        }
        $quorum = Get-ClusterQuorum -ErrorAction Stop
        $witness = @{ Kind = ''; State = '' }
        if ($quorum.QuorumResource) { $witness = @{ Kind = "$($quorum.QuorumResource.ResourceType)"; State = "$($quorum.QuorumResource.State)" } }
        $volumes = @(Get-ClusterSharedVolume -ErrorAction Stop | ForEach-Object { @{ Name = "$($_.Name)"; State = "$($_.State)" } })
        $disks = @(Get-VirtualDisk -ErrorAction Stop | ForEach-Object { @{ Name = "$($_.FriendlyName)"; Health = "$($_.HealthStatus)" } })
        $jobs = @(Get-StorageJob -ErrorAction Stop | Where-Object { "$($_.JobState)" -ne 'Completed' }).Count
        @{ Name = "$((Get-Cluster -ErrorAction Stop).Name)"; Nodes = $nodes; Roles = $roles; Witness = $witness
            Volumes = $volumes; Disks = $disks; Jobs = $jobs }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# What ties a VM to the node it runs on, as texts; none when it can move while it runs. Run on the node itself.
$script:DrainTiesScript = {
    param($Vm)
    $shared = { param($path) "$path" -like "$env:SystemDrive\ClusterStorage\*" -or "$path" -like '\\*' }
    $disks = @(Get-VMHardDiskDrive -VM $Vm -ErrorAction Stop)
    $ties = @()
    if (@(Get-VMAssignableDevice -VM $Vm -ErrorAction SilentlyContinue).Count -gt 0) { $ties += 'a device of the node is assigned to it' }
    if (@(Get-VMGpuPartitionAdapter -VM $Vm -ErrorAction SilentlyContinue).Count -gt 0) { $ties += 'it uses a part of a GPU of the node' }
    if (@($disks | Where-Object { $null -ne $_.DiskNumber }).Count -gt 0) { $ties += 'it has a disk of the node itself (pass-through)' }
    $away = @($disks | Where-Object { $_.Path -and -not (& $shared $_.Path) })
    if ($away.Count -gt 0) { $ties += 'a virtual disk of it lies outside the volumes of the cluster' }
    $images = @(Get-VMDvdDrive -VM $Vm -ErrorAction SilentlyContinue | Where-Object { $_.Path -and -not (& $shared $_.Path) })
    if ($images.Count -gt 0) { $ties += 'an image that lies on the node is in its DVD drive' }
    return $ties
}

# One node: its memory (all of it, and what is free now), and its VMs: name, id, state, whether the VM is a role
# of the cluster, the memory it holds now, its heartbeat, and what ties it to this node.
function Get-ChapterTwoDrainNode {
    param([string]$Node)
    $read = {
        param([string]$TiesText)
        $ties = [scriptblock]::Create($TiesText)
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $vms = @()
        foreach ($vm in @(Get-VM -ErrorAction Stop | Sort-Object Name)) {
            $held = [math]::Round($vm.MemoryAssigned / 1GB, 1)
            $one = @{ Name = "$($vm.Name)"; Id = "$($vm.VMId)"; State = "$($vm.State)"; Clustered = [bool]$vm.IsClustered; MemoryGB = $held }
            $one.Heartbeat = "$($vm.Heartbeat)"
            $one.Ties = @(& $ties $vm)
            $vms += $one
        }
        @{ Name = "$env:COMPUTERNAME"; TotalGB = [int][math]::Round($os.TotalVisibleMemorySize / 1MB)
            FreeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1); Vms = $vms }
    }
    return (Invoke-ChapterTwoOnServer -Server $Node -Script $read -Arguments @("$script:DrainTiesScript") 3>$null 4>$null)
}

# The VM placement of Azure Local (MOC), as one node says it: @{ Known; Nodes }. Known is $false on a cluster that
# has no such commands: it is then no Azure Local system, and has no VM placement. Microsoft's module renews its own
# sign-in on the node when that has run out, and says so itself: that is its own doing, on any of its commands.
# The lines that the module writes while it loads are not shown, and the progress box that it opens with every command
# and never closes is not either: that works only here, in the script that runs on the node.
function Get-ChapterTwoDrainPlacement {
    param([string]$Node)
    $read = {
        $WarningPreference = 'SilentlyContinue'; $VerbosePreference = 'SilentlyContinue'; $ProgressPreference = 'SilentlyContinue'
        if (-not (Get-Module -ListAvailable -Name Moc -Verbose:$false)) { return @{ Known = $false; Nodes = @() } }
        Import-Module -Name Moc -DisableNameChecking -Verbose:$false -ErrorAction Stop 3>$null 4>$null
        $names = @((Get-MocNode -Location (Get-MocConfig).cloudLocation -ErrorAction Stop).Name | Where-Object { $_ } | ForEach-Object { "$_" })
        if ($names.Count -eq 0) { throw 'the VM placement names no node' }
        @{ Known = $true; Nodes = $names }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}
