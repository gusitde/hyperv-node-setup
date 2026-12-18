# What step 10 reads for its sums, as things are now: every node of the old cluster with its memory, its
# processors and its VMs (each with its memory, its processors and what its disks hold), this server (the loaner),
# and the server that starts the new cluster with its drives. Each node is read through a remote session of its
# own, from this server. Every script here only reads. A read that fails throws: nothing is taken as read.

# What the disks of a VM hold, in GB: every virtual disk file with every parent it stands on, as a move carries
# them. A disk of the node itself (pass-through) is no file and is not counted. Run on the node itself.
$script:PlanDisksScript = {
    param($Vm)
    $sum = [int64]0
    foreach ($drive in @(Get-VMHardDiskDrive -VM $Vm -ErrorAction Stop | Where-Object { $_.Path -and $null -eq $_.DiskNumber })) {
        $vhd = Get-VHD -Path "$($drive.Path)" -ErrorAction Stop
        $sum += [int64]$vhd.FileSize
        for ($level = 0; $level -lt 64 -and "$($vhd.ParentPath)"; $level++) {
            $vhd = Get-VHD -Path "$($vhd.ParentPath)" -ErrorAction Stop
            $sum += [int64]$vhd.FileSize
        }
    }
    return [math]::Round($sum / 1GB, 1)
}

# One node, read on the node itself: its service tag, its memory (all of it, and what is free now), its logical
# processors, and its VMs. UsedGB is $null for a VM whose disks could not be read: it is then in no disk sum.
# $Bare: the server may be a Windows without Hyper-V (a server that is no node yet): it then has no VM. A node of
# the old cluster is never read so: there a list of VMs that cannot be read is a failure, never "no VM".
$script:PlanNodeScript = {
    param([string]$DisksText, [bool]$Bare)
    $disks = [scriptblock]::Create($DisksText)
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $list = @()
    if (-not $Bare -or (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) { $list = @(Get-VM -ErrorAction Stop | Sort-Object Name) }
    $vms = @()
    foreach ($vm in $list) {
        $one = @{ Name = "$($vm.Name)"; Id = "$($vm.VMId)"; State = "$($vm.State)"; Clustered = [bool]$vm.IsClustered; UsedGB = $null }
        $one += @{ MemoryGB = [math]::Round($vm.MemoryAssigned / 1GB, 1); StartupGB = [math]::Round($vm.MemoryStartup / 1GB, 1) }
        $one += @{ Dynamic = [bool]$vm.DynamicMemoryEnabled; Processors = [int]$vm.ProcessorCount }
        try { $one.UsedGB = & $disks $vm } catch { $one.UsedGB = $null }
        $vms += $one
    }
    @{ Name = "$env:COMPUTERNAME"; Tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim()
        TotalGB = [int][math]::Round($os.TotalVisibleMemorySize / 1MB); FreeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
        Logical = [int](Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).NumberOfLogicalProcessors; Vms = $vms }
}

# One node of the old cluster, or (with -Bare) a server that is no node of it and starts the new cluster, through
# a remote session.
function Get-ChapterTwoPlanNode {
    param([string]$Node, [switch]$Bare)
    $arguments = @("$script:PlanDisksScript", [bool]$Bare)
    return (Invoke-ChapterTwoOnServer -Server $Node -Script $script:PlanNodeScript -Arguments $arguments 3>$null 4>$null)
}

# The volume of this server where Hyper-V keeps its virtual disks, as @{ Letter; FreeGB }. FreeGB is $null when
# that place is on no volume with a letter: the disk sum of this server is then not made.
function Get-ChapterTwoPlanVolume {
    $path = "$((Get-VMHost -ErrorAction Stop).VirtualHardDiskPath)"
    if ($path -notmatch '^([A-Za-z]):') { return @{ Letter = ''; FreeGB = $null } }
    $letter = $Matches[1].ToUpperInvariant()
    $volume = Get-Volume -DriveLetter $letter -ErrorAction SilentlyContinue
    if (-not $volume) { return @{ Letter = $letter; FreeGB = $null } }
    return @{ Letter = $letter; FreeGB = [math]::Round([double]$volume.SizeRemaining / 1GB, 1) }
}

# This server: its free memory, its logical processors, the virtual processors of the VMs that run on it now, how
# many VMs it has, and the volume for the virtual disks.
function Get-ChapterTwoPlanHere {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $vms = @(Get-VM -ErrorAction Stop)
    $now = 0
    foreach ($vm in @($vms | Where-Object { "$($_.State)" -eq 'Running' })) { $now += [int]$vm.ProcessorCount }
    return @{ Name = "$env:COMPUTERNAME"; FreeMemoryGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1); CpuNow = $now; Vms = $vms.Count
        Logical = [int](Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).NumberOfLogicalProcessors
        Volume = (Get-ChapterTwoPlanVolume) }
}

# The drives of a server that can carry data, read on the server itself: never the disk the system started from,
# never a USB drive and never a virtual drive. A node of a cluster names the drives of every node: only its own
# are taken. Each drive: its name, its kind (SSD, HDD, SCM or Unspecified), its bus and its size in bytes.
$script:PlanDrivesScript = {
    $system = @(Get-Disk -ErrorAction Stop | Where-Object { $_.IsBoot -or $_.IsSystem } | ForEach-Object { "$($_.Number)" })
    $all = @()
    try {
        $own = @(Get-StorageNode -ErrorAction Stop | Where-Object { "$($_.Name)" -like "$env:COMPUTERNAME*" })
        $all = @($own | Get-PhysicalDisk -PhysicallyConnected -ErrorAction Stop)
    }
    catch { $all = @() }
    if ($all.Count -eq 0) { $all = @(Get-PhysicalDisk -ErrorAction Stop) }
    $drives = @()
    foreach ($disk in @($all | Sort-Object { "$($_.DeviceId)".PadLeft(6, '0') })) {
        if ($system -contains "$($disk.DeviceId)" -or "$($disk.BusType)" -notin 'NVMe', 'SAS', 'SATA', 'RAID', 'SCM') { continue }
        $drives += @{ Name = "$($disk.FriendlyName)"; Kind = "$($disk.MediaType)"; Bus = "$($disk.BusType)"; Bytes = [int64]$disk.Size }
    }
    return $drives
}

# The data drives of a server, through a remote session.
function Get-ChapterTwoPlanDrives {
    param([string]$Server)
    return @(Invoke-ChapterTwoOnServer -Server $Server -Script $script:PlanDrivesScript 3>$null 4>$null)
}
