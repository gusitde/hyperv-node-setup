# The sums of step 10, judged from what task 10.1 read (Plan/Read.ps1). They use the rules that the wizard already
# has, so that a plan that fits here is not stopped later by another figure: the placement of step 11 for gate A
# (Drain/Lines.ps1: each VM whole on one node, 2 GB kept free), and the sums of the moves of chapter 1 for gate B
# (Move/Budget.ps1: what the disks hold plus 5 percent, plus 10 GB; the memory of the VMs that run plus 2 GB; the
# virtual processors for each logical one and the memory kept for a host, Scan/Capacity.ps1). A sum that could not
# be made whole is NOT CHECKED with the reason, never OK. $Plan is @{ Cluster; Node; Nodes; Problems; Here; First }.

$script:PlanTexts = [ordered]@{ 'GA-1' = 'Gate A: every running VM of the node freed first fits on another node'
    'GB-1' = 'Gate B: this server and the first server hold the memory of the VMs'
    'GB-2' = 'Gate B: they hold the virtual processors of the VMs'
    'GB-3' = 'Gate B: they hold the disks of the VMs'
    'FS-1' = 'The data drives of the first server are of one type, NVMe or SSD'
    'FS-2' = 'The first server has two or more data drives of 500 GB or more' }

# Microsoft's figures for a system of one machine, read on 18 December 2026 in "System requirements for Azure
# Local" (updated 15 October 2026: one drive type, NVMe or SSD; at least two data drives of 500 GB or more; 250 GB
# for the infrastructure services) and "Deploy Azure Local using the Azure portal" (updated 23 October 2026: a
# single machine gets a two-way mirror, and one infrastructure volume).
$script:PlanRules = @{ InfrastructureGB = 250; DriveBytes = [int64]500000000000; DriveCount = 2 }

# One line with its result.
function Get-PlanLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:PlanTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# Gate A: the line of step 11 that places the VMs of the node (D-4), under the name it has in this step. A node
# that this wizard paused and that is down now serves the new cluster: nothing of the old cluster runs on it.
function Get-PlanGateALine {
    param($Plan)
    if ("$($Plan.Gone)") { return (Get-PlanLine -Id 'GA-1' -Result 'OK' -Found "$($Plan.Gone)") }
    $line = Get-DrainFitLine -Drain $Plan
    return (Get-PlanLine -Id 'GA-1' -Result "$($line.Result)" -Found "$($line.Found)" -Do "$($line.Do)")
}

# One VM as a row for the sums of chapter 1: whether it runs, its virtual processors, the memory it needs on a
# host, and what its disks hold ($null when that could not be read).
function Get-PlanVmRow {
    param([string]$Node, $Vm)
    $need = Get-VMMemoryNeedGB @{ memoryGB = [double]$Vm.StartupGB; dynamic = [bool]$Vm.Dynamic; memAssignedGB = [double]$Vm.MemoryGB }
    $row = [ordered]@{ node = $Node; name = "$($Vm.Name)"; running = ("$($Vm.State)" -eq 'Running'); cpu = [int]$Vm.Processors }
    $row += [ordered]@{ memNeedGB = $need; usedGB = $Vm.UsedGB }
    return [pscustomobject]$row
}

# Every VM of the old cluster, of every node that was read, as such rows.
function Get-PlanVmRows {
    param($Plan)
    $rows = @()
    foreach ($name in @($Plan.Nodes.Keys | Sort-Object)) {
        $rows += @($Plan.Nodes[$name].Vms | Where-Object { $_ } | ForEach-Object { Get-PlanVmRow -Node "$name" -Vm $_ })
    }
    return $rows
}

# The flash drives among the data drives of a server: an NVMe drive, an SSD, or storage-class memory.
function Get-PlanFlashDrives {
    param([object[]]$Drives)
    return @($Drives | Where-Object { $_ -and ("$($_.Bus)" -eq 'NVMe' -or "$($_.Kind)" -in 'SSD', 'SCM') })
}

# What a two-way mirror holds on drives of these sizes, in bytes. Each of its two copies lies on another drive: so
# half of all of them, and never more than the drives besides the largest hold. What the largest drive has beyond
# the others has no second drive to mirror to: two drives of 800 GB and 400 GB mirror 400 GB, not 600 GB.
function Get-PlanMirrorBytes {
    param([object[]]$Drives)
    $total = [double]0
    $largest = [double]0
    foreach ($drive in @($Drives | Where-Object { $_ })) {
        $total += [double]$drive.Bytes
        if ([double]$drive.Bytes -gt $largest) { $largest = [double]$drive.Bytes }
    }
    return [math]::Min($total / 2, $total - $largest)
}

# True when the largest flash drive holds more than the other flash drives can mirror.
function Test-PlanDrivesUneven {
    param([object[]]$Drives)
    $flash = @(Get-PlanFlashDrives -Drives $Drives)
    $total = [double]0
    foreach ($drive in $flash) { $total += [double]$drive.Bytes }
    return ((Get-PlanMirrorBytes -Drives $flash) -lt ($total / 2))
}

# What the first server gives the VMs as disk space once it is a system of one machine, in GB: its flash drives as
# a two-way mirror, less the infrastructure volume. $null when no drive was read.
function Get-PlanDrivesRoom {
    param([object[]]$Drives)
    if (@($Drives | Where-Object { $_ }).Count -eq 0) { return $null }
    $mirror = Get-PlanMirrorBytes -Drives @(Get-PlanFlashDrives -Drives $Drives)
    $room = [math]::Round($mirror / 1GB - [double]$script:PlanRules.InfrastructureGB, 1)
    return [math]::Max([double]0, [double]$room)
}

# What this server and the first server of the new cluster give together: memory, virtual processors and disk
# space, each with its two parts. A part of the disk space that could not be read is $null.
function Get-PlanRoom {
    param($Plan)
    $ratio = [double]$script:FitPolicy.CpuRatio
    $reserve = [double]$script:FitPolicy.HostReserveGB
    $facts = $Plan.First.Facts
    $room = @{ Ratio = $ratio; Reserve = $reserve; Logical = [int]$Plan.Here.Logical + [int]$facts.Logical }
    $room.HereMemory = [double]$Plan.Here.FreeMemoryGB
    $room.FirstMemory = [math]::Max([double]0, [double]$facts.TotalGB - $reserve)
    $room.Cpu = [int][math]::Floor([double]$room.Logical * $ratio)
    $room.HereDisk = $Plan.Here.Volume.FreeGB
    $room.FirstDisk = Get-PlanDrivesRoom -Drives @($Plan.First.Drives)
    return $room
}

# Why gate B cannot be judged, or '': the server that starts the new cluster is not known or was not read, or a
# node of the old cluster was not read (its VMs would be missing from every sum).
function Get-PlanGateBOpen {
    param($Plan)
    if (-not $Plan.First -or -not "$($Plan.First.Name)") { return "which server starts the new cluster is not known: $($Plan.First.Why)" }
    if (-not $Plan.First.Facts) { return "$($Plan.First.Name), the server that starts the new cluster, could not be read: $($Plan.First.Why)" }
    $unread = @($Plan.Problems.Keys | Sort-Object | ForEach-Object { "$_ ($($Plan.Problems[$_]))" })
    if ($unread.Count -gt 0) { return "the VMs of $($unread -join '; ') could not be read: the sums would not be whole" }
    return ''
}

# GB-1: the memory of every VM that runs, against what is free on this server and what the first server has.
function Get-PlanMemoryLine {
    param($Plan, $Sum, $Room)
    $have = [math]::Round($Room.HereMemory + $Room.FirstMemory, 1)
    $found = "the VMs that run need $($Sum.MemoryGB) GB; $($Plan.Here.Name) has $($Room.HereMemory) GB free and $($Plan.First.Name) gives "
    $found += "$($Room.FirstMemory) GB (its $($Plan.First.Facts.TotalGB) GB less $($Room.Reserve) GB for its own system): $have GB"
    if ([double]$Sum.MemoryGB -le $have) { return (Get-PlanLine -Id 'GB-1' -Result 'OK' -Found $found) }
    $do = 'The old cluster is taken down only when its workloads have a place: add a server to the new cluster first (step 16), or decide which VMs stay off.'
    return (Get-PlanLine -Id 'GB-1' -Result 'MISSING' -Found $found -Do $do)
}

# GB-2: the virtual processors of every VM that runs, and of the VMs that run on this server now, against what
# both servers take.
function Get-PlanCpuLine {
    param($Plan, $Sum, $Room)
    $need = [int]$Sum.Cpu + [int]$Plan.Here.CpuNow
    $found = "$($Sum.Cpu) virtual processors of the VMs that run and $($Plan.Here.CpuNow) that run on $($Plan.Here.Name) now, of at most "
    $found += "$($Room.Cpu) ($($Room.Ratio) for each of the $($Room.Logical) logical processors of $($Plan.Here.Name) and $($Plan.First.Name))"
    if ($need -le [int]$Room.Cpu) { return (Get-PlanLine -Id 'GB-2' -Result 'OK' -Found $found) }
    $do = 'More virtual processors than that make every VM slow: add a server to the new cluster first (step 16), or decide which VMs stay off.'
    return (Get-PlanLine -Id 'GB-2' -Result 'MISSING' -Found $found -Do $do)
}

# GB-3: what the disks of every VM hold (plus 5 percent, plus 10 GB), against the free space of this server and
# the mirror of the first server. A part that could not be read, or a VM without a known size, leaves it NOT
# CHECKED when the rest fits: it is never OK on a sum that is not whole.
function Get-PlanDiskLine {
    param($Plan, $Sum, $Room)
    $open = @{ Id = 'GB-3'; Result = 'NOT CHECKED'; Do = 'Read it again; a sum that is not whole is never taken for a yes.' }
    $again = $open.Do
    if ($null -eq $Room.HereDisk) { return (Get-PlanLine @open -Found "the volume for the virtual disks of $($Plan.Here.Name) could not be read") }
    $unread = "the drives of $($Plan.First.Name) could not be read: $($Plan.First.DrivesWhy)"
    if ($null -eq $Room.FirstDisk) { return (Get-PlanLine @open -Found $unread) }
    $have = [math]::Round([double]$Room.HereDisk + [double]$Room.FirstDisk, 1)
    $found = "the disks of the VMs need $($Sum.DiskGB) GB (what they hold plus 5 percent, plus 10 GB); $($Plan.Here.Name) has $($Room.HereDisk) GB free on "
    $mirror = 'its flash drives as a two-way mirror'
    if (Test-PlanDrivesUneven -Drives @($Plan.First.Drives)) { $mirror += ', as far as the other drives can mirror the largest' }
    $found += "$($Plan.Here.Volume.Letter): and $($Plan.First.Name) gives $($Room.FirstDisk) GB ($mirror, less "
    $found += "$($script:PlanRules.InfrastructureGB) GB for the infrastructure volume): $have GB"
    $do = 'Free space on this server, add a server to the new cluster first (step 16), or decide which VMs are not moved.'
    if ([double]$Sum.DiskGB -gt $have) { return (Get-PlanLine -Id 'GB-3' -Result 'MISSING' -Found $found -Do $do) }
    if ([int]$Sum.NoSize -eq 0) { return (Get-PlanLine -Id 'GB-3' -Result 'OK' -Found $found) }
    $found += "; $($Sum.NoSize) VM(s) have disks whose size could not be read and are not in the sum"
    return (Get-PlanLine -Id 'GB-3' -Result 'NOT CHECKED' -Found $found -Do $again)
}

# The three lines of gate B.
function Get-PlanGateBLines {
    param($Plan)
    $open = Get-PlanGateBOpen -Plan $Plan
    $do = 'Name the servers in the parameters (task 9.2) and let task 13.1 ask the name of the first one today; then read again.'
    if ($open) { return @('GB-1', 'GB-2', 'GB-3' | ForEach-Object { Get-PlanLine -Id $_ -Result 'NOT CHECKED' -Found $open -Do $do }) }
    $sum = Get-MoveBudgetSum -Rows @(Get-PlanVmRows -Plan $Plan)
    $room = Get-PlanRoom -Plan $Plan
    Get-PlanMemoryLine -Plan $Plan -Sum $sum -Room $room
    Get-PlanCpuLine -Plan $Plan -Sum $sum -Room $room
    Get-PlanDiskLine -Plan $Plan -Sum $sum -Room $room
}
