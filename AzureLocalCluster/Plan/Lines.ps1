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
# that this wizard paused and that is down now serves the new cluster: nothing of the old cluster runs on it. A
# line that is NOT CHECKED names why each node was not read, and says what to do in this step.
function Get-PlanGateALine {
    param($Plan)
    if ("$($Plan.Gone)") { return (Get-PlanLine -Id 'GA-1' -Result 'OK' -Found "$($Plan.Gone)") }
    $line = Get-DrainFitLine -Drain $Plan
    if ("$($line.Result)" -ne 'NOT CHECKED') { return (Get-PlanLine -Id 'GA-1' -Result "$($line.Result)" -Found "$($line.Found)" -Do "$($line.Do)") }
    $why = @($Plan.Problems.Keys | Where-Object { "$_" -ne "$($Plan.Node)" } | Sort-Object | ForEach-Object { "${_}: $($Plan.Problems[$_])" })
    $found = "$($line.Found)"
    if ($why.Count -gt 0) { $found += " ($($why -join '; '))" }
    return (Get-PlanLine -Id 'GA-1' -Result 'NOT CHECKED' -Found $found -Do (Get-PlanNodesDo))
}

# What to do when a node of the old cluster was not read.
function Get-PlanNodesDo {
    return 'Run task 10.1 again when every node of the old cluster answers: a sum that misses VMs is never taken for a yes.'
}

# One VM as a row for the sums of chapter 1: whether it runs, its virtual processors, the memory it needs on a
# host, and what its disks hold ($null when that could not be read, with the reason in why).
function Get-PlanVmRow {
    param([string]$Node, $Vm)
    $need = Get-VMMemoryNeedGB @{ memoryGB = [double]$Vm.StartupGB; dynamic = [bool]$Vm.Dynamic; memAssignedGB = [double]$Vm.MemoryGB }
    $row = [ordered]@{ node = $Node; name = "$($Vm.Name)"; running = ("$($Vm.State)" -eq 'Running'); cpu = [int]$Vm.Processors }
    $row += [ordered]@{ memNeedGB = $need; usedGB = $Vm.UsedGB; why = "$($Vm.DiskWhy)" }
    return [pscustomobject]$row
}

# The VMs of one server as such rows. A VM of Azure Local itself (the Arc resource bridge or AKS, told by its name
# as chapter 1 tells it, Scan/VMFacts.ps1) is left out: it goes with its cluster and no move carries it.
function Get-PlanNodeVmRows {
    param([string]$Node, [object[]]$Vms)
    return @($Vms | Where-Object { $_ -and -not (Test-PlatformVMName -Name "$($_.Name)") } | ForEach-Object { Get-PlanVmRow -Node $Node -Vm $_ })
}

# True when the first server is one of the nodes of the old cluster that were read: its VMs are counted there.
function Test-PlanFirstIsNode {
    param($Plan)
    $tag = "$($Plan.First.Facts.Tag)"
    foreach ($key in @($Plan.Nodes.Keys)) { if ($tag -and "$($Plan.Nodes[$key].Tag)" -eq $tag) { return $true } }
    return $false
}

# Every VM that needs a place, as such rows: those of every node of the old cluster that was read, and those of the
# first server when it is no such node (they leave it before it is installed, or they run on the new cluster already).
function Get-PlanVmRows {
    param($Plan)
    $rows = @()
    foreach ($name in @($Plan.Nodes.Keys | Sort-Object)) { $rows += @(Get-PlanNodeVmRows -Node "$name" -Vms @($Plan.Nodes[$name].Vms)) }
    $first = $Plan.First
    if (-not $first -or -not $first.Facts -or (Test-PlanFirstIsNode -Plan $Plan)) { return $rows }
    return ($rows + @(Get-PlanNodeVmRows -Node "$($first.Name)" -Vms @($first.Facts.Vms)))
}

# The names of the VMs of Azure Local itself among those that were read: they are left out of every sum.
function Get-PlanPlatformNames {
    param($Plan)
    $vms = @($Plan.Nodes.Values | ForEach-Object { @($_.Vms) })
    if ($Plan.First -and $Plan.First.Facts -and -not (Test-PlanFirstIsNode -Plan $Plan)) { $vms += @($Plan.First.Facts.Vms) }
    return @($vms | Where-Object { $_ -and (Test-PlatformVMName -Name "$($_.Name)") } | ForEach-Object { "$($_.Name)" })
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
    return @{ Found = "the VMs of $($unread -join '; ') could not be read: the sums would not be whole"; Do = (Get-PlanNodesDo) }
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
# both servers take. As in chapter 1 (Move/Budget.ps1), they are judged only when VMs that run add some.
function Get-PlanCpuLine {
    param($Plan, $Sum, $Room)
    if ([int]$Sum.Cpu -eq 0) { return (Get-PlanLine -Id 'GB-2' -Result 'OK' -Found 'no VM that runs adds virtual processors') }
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
    $noSize = @(Get-PlanVmRows -Plan $Plan | Where-Object { $null -eq $_.usedGB })
    $found += "; $(Get-PlanNoSizeText -Rows $noSize), and are not in the sum"
    return (Get-PlanLine -Id 'GB-3' -Result 'NOT CHECKED' -Found $found -Do (Get-PlanNoSizeDo -Rows $noSize))
}

# VMs whose disks could not be read, in words: how many, and the first of them with the reason.
function Get-PlanNoSizeText {
    param([object[]]$Rows)
    $names = @($Rows | ForEach-Object { if ("$($_.why)") { "$($_.name) ($($_.why))" } else { "$($_.name)" } })
    return "$($Rows.Count) VM(s) have disks whose size could not be read: $(Get-FirewallFew -Items $names -Show 3)"
}

# What to do about VMs whose disks could not be read: for a disk that a guest cluster shares, a decision by hand
# (no move carries such a VM alone); else a read on its node, and task 10.1 again.
function Get-PlanNoSizeDo {
    param([object[]]$Rows = @())
    $guest = 'A guest cluster moves as a whole, not as one VM: decide by hand where it goes and with what room; the wizard places no VM whose disk it shares.'
    if (@($Rows | Where-Object { "$($_.why)" -like 'a disk that a guest cluster shares*' }).Count -gt 0) { return $guest }
    return 'Read on its node why the disks of each such VM cannot be read (a file or a parent that is gone); then run task 10.1 again.'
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
