# What step 10 reads for its sums, as things are now: every node of the old cluster with its memory, its
# processors and its VMs (each with its memory, its processors and what its disks hold), this server (the loaner)
# with its data volume, and the server that starts the new cluster with its drives. Each node is read through a
# remote session of its own, from this server. For the plan page, the domain controllers of the domain, from its
# directory. Every script here only reads. A read that fails throws: nothing is taken as read.

# What the disks of a VM hold, in GB: every virtual disk file with every parent it stands on, as a move carries
# them. A disk of the node itself (pass-through) is no file and is not counted. A disk that a guest cluster shares
# (a VHD Set, or one that takes persistent reservations, as chapter 1 tells it, Scan/VMDisks.ps1) throws: it is no
# part of one VM alone, and a move does not carry it so. Run on the node itself.
$script:PlanDisksScript = {
    param($Vm)
    $sum = [int64]0
    foreach ($drive in @(Get-VMHardDiskDrive -VM $Vm -ErrorAction Stop | Where-Object { $_.Path -and $null -eq $_.DiskNumber })) {
        $shared = "a disk that a guest cluster shares ($($drive.Path)): it moves with its cluster, not with this VM alone"
        if ("$($drive.Path)" -like '*.vhds' -or $drive.SupportPersistentReservations) { throw $shared }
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
# processors, and its VMs. UsedGB is $null for a VM whose disks could not be read, with the reason in DiskWhy: it
# is then in no disk sum. $Bare: the server may be a Windows without the role Hyper-V (a server that is no node
# yet): it then has no VM, told as step 13 tells it (Server/Read.ps1), by the namespace of Hyper-V. A node of the
# old cluster is never read so: there a list of VMs that cannot be read is a failure, never "no VM".
$script:PlanNodeScript = {
    param([string]$DisksText, [bool]$Bare)
    $disks = [scriptblock]::Create($DisksText)
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $hyper = $true
    if ($Bare) {
        try { $null = Get-CimInstance -Namespace 'root\virtualization\v2' -ClassName Msvm_VirtualSystemManagementService -ErrorAction Stop }
        catch { if ("$($_.Exception.NativeErrorCode)" -ne 'InvalidNamespace') { throw }; $hyper = $false }
    }
    $list = @()
    if ($hyper) { $list = @(Get-VM -ErrorAction Stop | Sort-Object Name) }
    $vms = @()
    foreach ($vm in $list) {
        $one = @{ Name = "$($vm.Name)"; Id = "$($vm.VMId)"; State = "$($vm.State)"; Clustered = [bool]$vm.IsClustered; UsedGB = $null; DiskWhy = '' }
        $one += @{ MemoryGB = [math]::Round($vm.MemoryAssigned / 1GB, 1); StartupGB = [math]::Round($vm.MemoryStartup / 1GB, 1) }
        $one += @{ Dynamic = [bool]$vm.DynamicMemoryEnabled; Processors = [int]$vm.ProcessorCount }
        try { $one.UsedGB = & $disks $vm } catch { $one.DiskWhy = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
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

# The letter of the data volume of this server, where chapter 1 keeps the VMs that it moves: the letter of its
# saved answers when a volume has it; else the drive where Hyper-V keeps its virtual disks, unless that is the
# Windows drive (the rule of the report of chapter 1, Report/HostSide.ps1). '' when neither is known.
function Get-ChapterTwoPlanLetter {
    $saved = Find-SavedAnswersFile
    $letter = ''
    if ($saved) { $letter = "$((Read-ConfigFile -Path $saved -Saved).Values.DriveLetter)".ToUpperInvariant() }
    if ($letter -and (Get-Volume -DriveLetter $letter -ErrorAction SilentlyContinue)) { return $letter }
    $path = "$((Get-VMHost -ErrorAction Stop).VirtualHardDiskPath)"
    if ($path -notmatch '^([A-Za-z]):' -or "$($Matches[1]):" -ieq "$env:SystemDrive") { return '' }
    return $Matches[1].ToUpperInvariant()
}

# The data volume of this server as @{ Letter; FreeGB; Why }. FreeGB is $null, with the reason, when no data
# volume is known or the volume is not there: the disk sum of this server is then not made.
function Get-ChapterTwoPlanVolume {
    $letter = Get-ChapterTwoPlanLetter
    $why = 'no data volume of chapter 1 is known on this server, and Hyper-V keeps its virtual disks on the Windows drive'
    if (-not $letter) { return @{ Letter = ''; FreeGB = $null; Why = $why } }
    $volume = Get-Volume -DriveLetter $letter -ErrorAction SilentlyContinue
    if (-not $volume) { return @{ Letter = $letter; FreeGB = $null; Why = "no volume has the letter ${letter}:" } }
    return @{ Letter = $letter; FreeGB = [math]::Round([double]$volume.SizeRemaining / 1GB, 1); Why = '' }
}

# This server: its free memory, its logical processors, the virtual processors of the VMs that run on it now, how
# many VMs it has, and its data volume.
function Get-ChapterTwoPlanHere {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $vms = @(Get-VM -ErrorAction Stop)
    $now = 0
    foreach ($vm in @($vms | Where-Object { "$($_.State)" -eq 'Running' })) { $now += [int]$vm.ProcessorCount }
    return @{ Name = "$env:COMPUTERNAME"; FreeMemoryGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1); CpuNow = $now; Vms = $vms.Count
        Logical = [int](Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).NumberOfLogicalProcessors
        Volume = (Get-ChapterTwoPlanVolume) }
}

# The drives of a server that can carry data, read on the server itself: never the disk that the system started
# from (told by its serial number or its unique id, which both lists name alike), never a USB drive or a virtual
# drive, and no disk reached over iSCSI or Fibre Channel. A node of a cluster names the drives of every node: only
# those of its own storage node, found by its exact name, are taken, from the view of it that names the most drives
# (a node may show in two views, and the view of its cluster leaves out drives that the cluster does not claim),
# each once (by its unique id, else its serial number, else its number). Nothing is guessed: no storage node of
# that name, or a system disk that names neither mark, throws. A drive on any other bus is kept, so that what it is
# can be judged. Each drive: its name, its kind (SSD, HDD, SCM or Unspecified), its bus (RAID behind a RAID
# controller) and its size in bytes.
$script:PlanDrivesScript = {
    $me = "$env:COMPUTERNAME"
    $boot = @(Get-Disk -ErrorAction Stop | Where-Object { $_.IsBoot -or $_.IsSystem })
    $marks = @($boot | ForEach-Object { "$($_.SerialNumber)".Trim(); "$($_.UniqueId)".Trim() } | Where-Object { $_ })
    if ($boot.Count -gt 0 -and $marks.Count -eq 0) { throw 'the disk that the system started from names no serial number and no unique id' }
    $own = @(Get-StorageNode -ErrorAction Stop | Where-Object { "$($_.Name)" -eq $me -or "$($_.Name)" -like "$me.*" })
    if ($own.Count -eq 0) { throw "the storage of this server names no node called ${me}: its own drives cannot be told apart" }
    $all = @()
    foreach ($node in $own) {
        $view = @($node | Get-PhysicalDisk -PhysicallyConnected -ErrorAction Stop)
        if ($view.Count -gt $all.Count) { $all = $view }
    }
    $drives = @(); $seen = @{}
    foreach ($disk in @($all | Sort-Object { "$($_.DeviceId)".PadLeft(6, '0') })) {
        $ids = @("$($disk.SerialNumber)".Trim(), "$($disk.UniqueId)".Trim() | Where-Object { $_ })
        $key = @(@("device $($disk.DeviceId)") + $ids)[-1]
        if ($seen.ContainsKey($key) -or @($ids | Where-Object { $marks -contains $_ }).Count -gt 0) { continue }
        if ("$($disk.BusType)" -in 'USB', 'SD', 'MMC', 'Virtual', 'File Backed Virtual', 'iSCSI', 'Fibre Channel') { continue }
        $seen[$key] = $true
        $drives += @{ Name = "$($disk.FriendlyName)"; Kind = "$($disk.MediaType)"; Bus = "$($disk.BusType)"; Bytes = [int64]$disk.Size }
    }
    return $drives
}

# The data drives of a server, through a remote session.
function Get-ChapterTwoPlanDrives {
    param([string]$Server)
    return @(Invoke-ChapterTwoOnServer -Server $Server -Script $script:PlanDrivesScript 3>$null 4>$null)
}

# The domain controllers of the domain of this server, by the full names that its directory gives them
# (dc01.corp.example). Throws when this server is in no domain, or when its directory does not answer.
function Get-ChapterTwoPlanControllers {
    $domain = [System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()
    return @($domain.DomainControllers | ForEach-Object { "$($_.Name)" } | Where-Object { $_ } | Sort-Object)
}
