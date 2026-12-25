# Gate B, line GB-4: every VM that needs a place, placed whole on this server or on the first server of the new
# cluster, as a move carries it. A place is one of the two servers with what it can still take: memory, disk space
# and virtual processors, with the margins of the moves of chapter 1 kept free on each (2 GB of memory, 10 GB of
# disk space), and the most virtual processors one VM may have there: its logical processors (a larger VM does not
# start there, as chapter 1 says, Scan/VMFit.ps1). MISSING is said only where no placement can exist: a VM that
# fits on neither server alone, or sums that the two cannot hold together. When the two orders of the wizard (the
# largest first by memory, then by disk space) find no placement and nothing proves that none exists, the line is
# NOT CHECKED: a placement may still exist. Drives of the first server that are not known (Plan/Drives.ps1) can
# only change its disk space: they turn a shortfall of disk space into NOT CHECKED, never one of memory or processors.
# Where a placement that finds a place for every VM puts each VM is kept with the plan, for the plan page of task 10.5.

# The two places, each with what it can still take. Open names the resource of a place that may be larger than it
# was read: the disk space of the first server when some of its drives are not known. Side names the place for the
# plan page (loaner: this server; new: the first server of the new cluster), and Placed holds the VMs that a
# placement gives it.
function Get-PlanPlaces {
    param($Plan, $Room)
    $memory = [double]$script:PlanKeep.MemoryGB
    $disk = [double]$script:PlanKeep.DiskGB
    $open = @('', 'Disk')[[int](@(Get-PlanUnknownDrives -Drives @($Plan.First.Drives)).Count -gt 0)]
    $hereCpu = [math]::Floor([double]$Plan.Here.Logical * $Room.Ratio) - [int]$Plan.Here.CpuNow
    $here = @{ Name = "$($Plan.Here.Name)"; Memory = $Room.HereMemory - $memory; Disk = [double]$Room.HereDisk - $disk; Cpu = $hereCpu
        Logical = [int]$Plan.Here.Logical; Vms = 0; Open = ''; Side = 'loaner'; Placed = @() }
    $firstCpu = [math]::Floor([double]$Plan.First.Facts.Logical * $Room.Ratio)
    $first = @{ Name = "$($Plan.First.Name)"; Memory = $Room.FirstMemory - $memory; Disk = [double]$Room.FirstDisk - $disk; Cpu = $firstCpu
        Logical = [int]$Plan.First.Facts.Logical; Vms = 0; Open = $open; Side = 'new'; Placed = @() }
    return @($here, $first)
}

# What one VM takes of the place it goes to: what its disks hold plus 5 percent, and, when it runs, its memory and
# its virtual processors. Size: its virtual processors, whether it runs or not.
function Get-PlanNeed {
    param($Row)
    $need = @{ Memory = [double]0; Disk = [double]0; Cpu = 0; Size = [int]$Row.cpu }
    if ($null -ne $Row.usedGB) { $need.Disk = [math]::Round([double]$Row.usedGB * 1.05, 1) }
    if ($Row.running) { $need.Memory = [double]$Row.memNeedGB; $need.Cpu = [int]$Row.cpu }
    return $need
}

# True when a place takes what one VM needs: the VM is no larger than its logical processors, and each resource that
# the VM needs is there. -Doubt: the open resource of a place is not held against the VM.
function Test-PlanFits {
    param($Place, $Need, [switch]$Doubt)
    if ([int]$Need.Size -gt [int]$Place.Logical) { return $false }
    foreach ($key in 'Memory', 'Disk', 'Cpu') {
        if ([double]$Need[$key] -le 0 -or ($Doubt -and $key -eq "$($Place.Open)")) { continue }
        if ([double]$Need[$key] -gt [double]$Place[$key]) { return $false }
    }
    return $true
}

# True when one of the places takes the VM alone.
function Test-PlanFitsAlone {
    param([object[]]$Places, $Row, [switch]$Doubt)
    $need = Get-PlanNeed -Row $Row
    return (@($Places | Where-Object { Test-PlanFits -Place $_ -Need $need -Doubt:$Doubt }).Count -gt 0)
}

# The resources that the VMs need more of than the two places hold together: Memory, Disk, Cpu.
function Get-PlanOverSums {
    param([object[]]$Rows, [object[]]$Places)
    $over = @()
    foreach ($key in 'Memory', 'Disk', 'Cpu') {
        $need = [double]0; foreach ($row in $Rows) { $need += [double](Get-PlanNeed -Row $row)[$key] }
        $have = [double]0; foreach ($place in $Places) { $have += [math]::Max([double]0, [double]$place[$key]) }
        if ($need -gt $have) { $over += $key }
    }
    return $over
}

# Places every VM whole, one after the other, the largest first by $By (Memory or Disk), each on the place that has
# the most of that room left for it. Returns the VMs that found no place. Each place keeps the VMs that it takes, in
# Placed.
function Get-PlanPlacement {
    param([object[]]$Rows, [object[]]$Places, [string]$By)
    $other = @{ Memory = 'Disk'; Disk = 'Memory' }[$By]
    $order = @($Rows | Sort-Object { (Get-PlanNeed -Row $_)[$By] }, { (Get-PlanNeed -Row $_)[$other] } -Descending)
    $left = @()
    foreach ($row in $order) {
        $need = Get-PlanNeed -Row $row
        $fit = @($Places | Where-Object { Test-PlanFits -Place $_ -Need $need } | Sort-Object { [double]$_[$By] } -Descending)
        if ($fit.Count -eq 0) { $left += $row; continue }
        foreach ($key in 'Memory', 'Disk', 'Cpu') { $fit[0][$key] = [double]$fit[0][$key] - [double]$need[$key] }
        $fit[0].Vms += 1
        $fit[0].Placed += $row
    }
    return $left
}

# Where a placement that found a place for every VM put each one: @{ Row; To; Side } each, To the name of its server.
function Get-PlanPlacedVms {
    param([object[]]$Places)
    foreach ($place in $Places) {
        foreach ($row in @($place.Placed)) { @{ Row = $row; To = "$($place.Name)"; Side = "$($place.Side)" } }
    }
}

# One VM in words: what it needs.
function Get-PlanNeedText {
    param($Row)
    $need = Get-PlanNeed -Row $Row
    $cpu = "$($need.Size) virtual processors"
    if (-not $Row.running) { return "$($Row.name) (off; $($need.Disk) GB of disk space; $cpu)" }
    return "$($Row.name) ($($need.Memory) GB of memory, $($need.Disk) GB of disk space, $cpu)"
}

# What stays free on each place, in words.
function Get-PlanKeptText {
    return "$($script:PlanKeep.MemoryGB) GB of memory and $($script:PlanKeep.DiskGB) GB of disk space stay free on each"
}

# The line when no placement can exist, or when only drives of the first server that are not known could change
# that; $null when a placement may exist.
function Get-PlanPlaceShort {
    param($Plan, [object[]]$Rows, [object[]]$Places)
    $do = 'A move carries a VM whole to one server: free room on this server, add a server to the new cluster first (step 18), or decide which VMs stay.'
    $names = "$($Places[0].Name) ($($Places[0].Logical) logical processors) and $($Places[1].Name) ($($Places[1].Logical))"
    $big = @($Rows | Where-Object { -not (Test-PlanFitsAlone -Places $Places -Row $_ -Doubt) })
    $texts = @($big | ForEach-Object { Get-PlanNeedText -Row $_ })
    $found = "no server has room for $(Get-FirewallFew -Items $texts -Show 3) alone: $names; $(Get-PlanKeptText)"
    $most = [int](@($Places | ForEach-Object { [int]$_.Logical } | Sort-Object)[-1])
    $size = 'A VM with more virtual processors than a server has logical processors does not start there: give it fewer, or start on a larger server.'
    if (@($big | Where-Object { [int]$_.cpu -gt $most }).Count -gt 0) { $do = $size }
    if ($big.Count -gt 0) { return (Get-PlanLine -Id 'GB-4' -Result 'MISSING' -Found $found -Do $do) }
    $over = @(Get-PlanOverSums -Rows $Rows -Places $Places)
    $sums = @{ Memory = 'memory'; Disk = 'disk space'; Cpu = 'virtual processors' }
    $more = @($over | ForEach-Object { $sums[$_] }) -join ' and '
    $found = "the VMs need more $more than $($Places[0].Name) and $($Places[1].Name) hold together; $(Get-PlanKeptText)"
    if ($over -contains 'Memory' -or $over -contains 'Cpu') { return (Get-PlanLine -Id 'GB-4' -Result 'MISSING' -Found $found -Do $do) }
    $maybe = @($Rows | Where-Object { -not (Test-PlanFitsAlone -Places $Places -Row $_) })
    if ($maybe.Count -eq 0 -and $over.Count -eq 0) { return $null }
    $alone = @($maybe | ForEach-Object { Get-PlanNeedText -Row $_ })
    if ($maybe.Count -gt 0) { $found = "no server has room for $(Get-FirewallFew -Items $alone -Show 3) alone; $(Get-PlanKeptText)" }
    return (Get-PlanDiskShort -Plan $Plan -Id 'GB-4' -Found $found -Do $do)
}

# The line when every VM has a place: where they go, OK; NOT CHECKED when VMs whose disks could not be read were
# placed without their disks.
function Get-PlanPlacedLine {
    param([object[]]$Rows, [object[]]$Places)
    $where = "$($Places[0].Vms) on $($Places[0].Name), $($Places[1].Vms) on $($Places[1].Name)"
    $found = "each of the $($Rows.Count) VM(s) fits whole: $where; $(Get-PlanKeptText)"
    $noSize = @($Rows | Where-Object { $null -eq $_.usedGB })
    if ($noSize.Count -eq 0) { return (Get-PlanLine -Id 'GB-4' -Result 'OK' -Found $found) }
    $found += "; $(Get-PlanNoSizeText -Rows $noSize), and are placed without them"
    return (Get-PlanLine -Id 'GB-4' -Result 'NOT CHECKED' -Found $found -Do (Get-PlanNoSizeDo -Rows $noSize))
}

# GB-4: every VM whole on one of the two servers. A sum over the two can say yes where neither has room for the
# largest VM: a move carries a VM whole to one server. Where each VM goes is kept with the plan ($Plan.Placed) when
# every VM has a place, by whichever of the two orders placed them. Each try starts with places that hold no VM.
function Get-PlanPlaceLine {
    param($Plan, [object[]]$Rows, $Room)
    $vms = @($Rows | Where-Object { $_ })
    $open = Get-PlanDiskOpen -Plan $Plan -Room $Room
    if ($open) { return (Get-PlanPlaceOpen -Plan $Plan -Rows $vms -Room $Room -Open $open) }
    $places = @(Get-PlanPlaces -Plan $Plan -Room $Room)
    $short = Get-PlanPlaceShort -Plan $Plan -Rows $vms -Places $places
    if ($short) { return $short }
    foreach ($by in 'Memory', 'Disk') {
        $try = @($places | ForEach-Object { $copy = $_.Clone(); $copy.Placed = @(); $copy })
        if (@(Get-PlanPlacement -Rows $vms -Places $try -By $by).Count -gt 0) { continue }
        $Plan.Placed = @(Get-PlanPlacedVms -Places $try)
        return (Get-PlanPlacedLine -Rows $vms -Places $try)
    }
    $found = "no way to place each of the $($vms.Count) VM(s) whole was found, the largest first by memory and by disk space; one may "
    $found += "still exist: each fits alone, and the sums fit; $(Get-PlanKeptText)"
    $do = 'Decide by hand which server takes which VM, or free room on this server; then run task 10.1 again.'
    $drives = "Decide by hand which server takes which VM, or read the drives of $($places[1].Name) at its controller (some are not known); "
    $drives += 'then run task 10.1 again.'
    if ("$($places[1].Open)") { $do = $drives }
    return (Get-PlanLine -Id 'GB-4' -Result 'NOT CHECKED' -Found $found -Do $do)
}

# GB-4 when the disk space of a server is not known: MISSING when no placement can exist whatever the disk space
# (a VM too large in memory or processors for either server, or sums of memory or processors that the two cannot
# hold); else NOT CHECKED with the reason that the disk space is not known.
function Get-PlanPlaceOpen {
    param($Plan, [object[]]$Rows, $Room, $Open)
    $places = @(Get-PlanPlaces -Plan $Plan -Room $Room | ForEach-Object { $_.Disk = [double]::MaxValue; $_ })
    $short = Get-PlanPlaceShort -Plan $Plan -Rows $Rows -Places $places
    if ($short -and "$($short.Result)" -eq 'MISSING') { return $short }
    return (Get-PlanLine -Id 'GB-4' -Result 'NOT CHECKED' -Found $Open.Found -Do $Open.Do)
}
