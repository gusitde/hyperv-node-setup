# The sums of step 10, judged from what task 10.1 read (Plan/Read.ps1). They use the rules that the wizard already
# has, so that a plan that fits here is not stopped later by another figure: the placement of step 11 for gate A
# (Drain/Lines.ps1: each VM whole on one node, 2 GB kept free), and the sums of the moves of chapter 1 for gate B
# (Move/Budget.ps1: what the disks hold plus 5 percent, plus 10 GB; the memory of the VMs that run plus 2 GB; the
# virtual processors for each logical one and the memory kept for a host, Scan/Capacity.ps1). Gate B also places
# every VM whole on one of its two servers, as a move does. A sum that could not be made whole is NOT CHECKED with
# its reason and what to do, never OK. $Plan is @{ Cluster; Node; Nodes; Problems; Here; First }.

$script:PlanTexts = [ordered]@{ 'GA-1' = 'Gate A: every running VM of the node freed first fits on another node'
    'GB-1' = 'Gate B: this server and the first server hold the memory of the VMs'
    'GB-2' = 'Gate B: they hold the virtual processors of the VMs'
    'GB-3' = 'Gate B: they hold the disks of the VMs'
    'GB-4' = 'Gate B: each VM fits whole on one of the two'
    'FS-1' = 'The data drives of the first server are of one type, NVMe or SSD'
    'FS-2' = 'The first server has two or more data drives of 500 GB or more' }

# Microsoft's figures for a system of one machine, read on 18 December 2026 in "System requirements for Azure
# Local" (updated 15 October 2026: one drive type, NVMe or SSD; at least two data drives of 500 GB or more; 250 GB
# for the infrastructure services) and "Deploy Azure Local using the Azure portal" (updated 23 October 2026: a
# single machine gets a two-way mirror, and one infrastructure volume).
$script:PlanRules = @{ InfrastructureGB = 250; DriveBytes = [int64]500000000000; DriveCount = 2 }

# What stays free on each server of gate B that takes VMs: the margins of the sums of the moves of chapter 1.
$script:PlanKeep = @{ MemoryGB = 2; DiskGB = 10 }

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

# Why the server that starts the new cluster cannot be judged, as @{ Found; Do }, or $null: it is not known, or it
# could not be read.
function Get-PlanFirstOpen {
    param($Plan)
    $first = $Plan.First
    if (-not $first -or -not "$($first.Name)") { return @{ Found = "which server starts the new cluster is not known: $($first.Why)"; Do = "$($first.Do)" } }
    if ($first.Facts) { return $null }
    return @{ Found = "$($first.Name), the server that starts the new cluster, could not be read: $($first.Why)"; Do = "$($first.Do)" }
}

# Why gate B cannot be judged, as @{ Found; Do }, or $null: the server that starts the new cluster is not known or
# was not read, or a node of the old cluster was not read (its VMs would be missing from every sum).
function Get-PlanGateBOpen {
    param($Plan)
    $open = Get-PlanFirstOpen -Plan $Plan
    if ($open) { return $open }
    $unread = @($Plan.Problems.Keys | Sort-Object | ForEach-Object { "$_ ($($Plan.Problems[$_]))" })
    if ($unread.Count -eq 0) { return $null }
    $do = 'Run task 10.1 again when every node of the old cluster answers: a sum that misses VMs is never taken for a yes.'
    return @{ Found = "the VMs of $($unread -join '; ') could not be read: the sums would not be whole"; Do = $do }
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

# Why the disk space of the two servers is not known, as @{ Found; Do }, or $null: the data volume of this server
# is not known, or the drives of the first server were not read.
function Get-PlanDiskOpen {
    param($Plan, $Room)
    $do = 'Let step 1 of chapter 1 name and prepare the data volume of this server, which takes the VMs; then run task 10.1 again.'
    if ($null -eq $Room.HereDisk) { return @{ Found = "the data volume of $($Plan.Here.Name) is not known: $($Plan.Here.Volume.Why)"; Do = $do } }
    return (Get-PlanDrivesOpen -Plan $Plan)
}

# A sum of the disks that does not fit: MISSING, or NOT CHECKED when drives of the first server that are not known
# (behind a RAID controller, or not saying what they are) were left out of its room.
function Get-PlanDiskShort {
    param($Plan, [string]$Id, [string]$Found, [string]$Do)
    $unknown = @(Get-PlanUnknownDrives -Drives @($Plan.First.Drives)).Count
    if ($unknown -eq 0) { return (Get-PlanLine -Id $Id -Result 'MISSING' -Found $Found -Do $Do) }
    $found = "$Found; $unknown drive(s) of $($Plan.First.Name) are not known and give no room here"
    return (Get-PlanLine -Id $Id -Result 'NOT CHECKED' -Found $found -Do (Get-PlanHbaDo -Name "$($Plan.First.Name)"))
}

# GB-3: what the disks of every VM hold (plus 5 percent, plus 10 GB), against the free space of the data volume of
# this server and the mirror of the first server. A part that could not be read, or a VM without a known size,
# leaves it NOT CHECKED when the rest fits: it is never OK on a sum that is not whole.
function Get-PlanDiskLine {
    param($Plan, $Sum, $Room)
    $open = Get-PlanDiskOpen -Plan $Plan -Room $Room
    if ($open) { return (Get-PlanLine -Id 'GB-3' -Result 'NOT CHECKED' -Found $open.Found -Do $open.Do) }
    $have = [math]::Round([double]$Room.HereDisk + [double]$Room.FirstDisk, 1)
    $found = "the disks of the VMs need $($Sum.DiskGB) GB (what they hold plus 5 percent, plus 10 GB); $($Plan.Here.Name) has $($Room.HereDisk) GB free on "
    $mirror = 'its flash drives as a two-way mirror'
    if (Test-PlanDrivesUneven -Drives @($Plan.First.Drives)) { $mirror += ', as far as the other drives can mirror the largest' }
    $found += "$($Plan.Here.Volume.Letter): and $($Plan.First.Name) gives $($Room.FirstDisk) GB ($mirror, less "
    $found += "$($script:PlanRules.InfrastructureGB) GB for the infrastructure volume): $have GB"
    $do = 'Free space on this server, add a server to the new cluster first (step 16), or decide which VMs are not moved.'
    if ([double]$Sum.DiskGB -gt $have) { return (Get-PlanDiskShort -Plan $Plan -Id 'GB-3' -Found $found -Do $do) }
    if ([int]$Sum.NoSize -eq 0) { return (Get-PlanLine -Id 'GB-3' -Result 'OK' -Found $found) }
    $found += "; $($Sum.NoSize) VM(s) have disks whose size could not be read and are not in the sum"
    return (Get-PlanLine -Id 'GB-3' -Result 'NOT CHECKED' -Found $found -Do (Get-PlanNoSizeDo))
}

# What to do about VMs whose disks could not be read.
function Get-PlanNoSizeDo {
    return 'Run task 10.1 again: the disks of each VM are read on its node, and a sum that is not whole is never taken for a yes.'
}

# The two servers of gate B as places for the VMs, each with what it can still take: memory, disk space and
# virtual processors, with the margins of chapter 1 kept free on each.
function Get-PlanPlaces {
    param($Plan, $Room)
    $memory = [double]$script:PlanKeep.MemoryGB
    $disk = [double]$script:PlanKeep.DiskGB
    $hereCpu = [math]::Floor([double]$Plan.Here.Logical * $Room.Ratio) - [int]$Plan.Here.CpuNow
    $firstCpu = [math]::Floor([double]$Plan.First.Facts.Logical * $Room.Ratio)
    $here = @{ Name = "$($Plan.Here.Name)"; Memory = $Room.HereMemory - $memory; Disk = [double]$Room.HereDisk - $disk; Cpu = $hereCpu; Vms = 0 }
    $first = @{ Name = "$($Plan.First.Name)"; Memory = $Room.FirstMemory - $memory; Disk = [double]$Room.FirstDisk - $disk; Cpu = $firstCpu; Vms = 0 }
    return @($here, $first)
}

# What one VM takes of the place it goes to: what its disks hold plus 5 percent, and, when it runs, its memory
# and its virtual processors. A disk whose size is not known counts nothing here: the line says so.
function Get-PlanNeed {
    param($Row)
    $need = @{ Memory = [double]0; Disk = [double]0; Cpu = 0 }
    if ($null -ne $Row.usedGB) { $need.Disk = [math]::Round([double]$Row.usedGB * 1.05, 1) }
    if ($Row.running) { $need.Memory = [double]$Row.memNeedGB; $need.Cpu = [int]$Row.cpu }
    return $need
}

# One VM that has no place, in words: what it needs.
function Get-PlanNeedText {
    param($Row)
    $need = Get-PlanNeed -Row $Row
    if (-not $Row.running) { return "$($Row.name) (off; $($need.Disk) GB of disk space)" }
    return "$($Row.name) ($($need.Memory) GB of memory, $($need.Disk) GB of disk space, $($need.Cpu) virtual processors)"
}

# Places every VM whole on one of the places, the largest first, each on the place that has the most room for it:
# memory for a VM that runs, disk space for one that is off. Returns the VMs that fit nowhere.
function Get-PlanPlacement {
    param([object[]]$Rows, [object[]]$Places)
    $left = @()
    $order = @($Rows | Where-Object { $_ } | Sort-Object { (Get-PlanNeed -Row $_).Memory }, { (Get-PlanNeed -Row $_).Disk } -Descending)
    foreach ($row in $order) {
        $need = Get-PlanNeed -Row $row
        $by = @('Disk', 'Memory')[[int]($need.Memory -gt 0)]
        $fit = @($Places | Where-Object { $_.Memory -ge $need.Memory -and $_.Disk -ge $need.Disk -and $_.Cpu -ge $need.Cpu })
        $fit = @($fit | Sort-Object { $_[$by] } -Descending)
        if ($fit.Count -eq 0) { $left += $row; continue }
        $fit[0].Memory -= $need.Memory; $fit[0].Disk -= $need.Disk; $fit[0].Cpu -= $need.Cpu; $fit[0].Vms += 1
    }
    return $left
}

# GB-4: every VM fits whole on this server or on the first server. A sum over the two can say yes where neither
# has room for the largest VM: a move carries a VM whole to one server. A VM whose disks could not be read is
# placed with its memory only, and the line is then NOT CHECKED when everything else has a place.
function Get-PlanPlaceLine {
    param($Plan, [object[]]$Rows, $Room)
    $open = Get-PlanDiskOpen -Plan $Plan -Room $Room
    if ($open) { return (Get-PlanLine -Id 'GB-4' -Result 'NOT CHECKED' -Found $open.Found -Do $open.Do) }
    $places = @(Get-PlanPlaces -Plan $Plan -Room $Room)
    $left = @(Get-PlanPlacement -Rows $Rows -Places $places)
    $all = @($Rows | Where-Object { $_ }).Count
    $kept = "$($script:PlanKeep.MemoryGB) GB of memory and $($script:PlanKeep.DiskGB) GB of disk space stay free on each"
    if ($left.Count -gt 0) {
        $names = @($left | ForEach-Object { Get-PlanNeedText -Row $_ })
        $found = "$($all - $left.Count) of $all VM(s) fit whole, the largest first; no server has room for $(Get-FirewallFew -Items $names -Show 3); $kept"
        $do = 'A move carries a VM whole to one server: free room on this server, add a server to the new cluster first (step 16), or decide which VMs stay.'
        return (Get-PlanDiskShort -Plan $Plan -Id 'GB-4' -Found $found -Do $do)
    }
    $found = "each of the $all VM(s) fits whole, the largest first: $($places[0].Vms) on $($places[0].Name), $($places[1].Vms) on $($places[1].Name); $kept"
    $noSize = @($Rows | Where-Object { $_ -and $null -eq $_.usedGB }).Count
    if ($noSize -eq 0) { return (Get-PlanLine -Id 'GB-4' -Result 'OK' -Found $found) }
    $found += "; $noSize VM(s) have disks whose size could not be read and are placed without them"
    return (Get-PlanLine -Id 'GB-4' -Result 'NOT CHECKED' -Found $found -Do (Get-PlanNoSizeDo))
}

# The four lines of gate B.
function Get-PlanGateBLines {
    param($Plan)
    $open = Get-PlanGateBOpen -Plan $Plan
    if ($open) { return @('GB-1', 'GB-2', 'GB-3', 'GB-4' | ForEach-Object { Get-PlanLine -Id $_ -Result 'NOT CHECKED' -Found $open.Found -Do $open.Do }) }
    $rows = @(Get-PlanVmRows -Plan $Plan)
    $sum = Get-MoveBudgetSum -Rows $rows
    $room = Get-PlanRoom -Plan $Plan
    Get-PlanMemoryLine -Plan $Plan -Sum $sum -Room $room
    Get-PlanCpuLine -Plan $Plan -Sum $sum -Room $room
    Get-PlanDiskLine -Plan $Plan -Sum $sum -Room $room
    Get-PlanPlaceLine -Plan $Plan -Rows $rows -Room $room
}
