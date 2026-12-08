# How the chosen VMs fill this host. The report page does the same sums again when its reader
# ticks VMs on and off, so every rule here has its twin there.

# A percentage as it is shown: rounded up to one decimal, so that a figure over a limit never
# reads as the limit itself. $null when the whole is not known.
function Get-ShownPercent {
    param($Part, $Whole)
    if ([double]$Whole -le 0) { return $null }
    $percent = 100 * [double]$Part / [double]$Whole
    if ($percent -le 0) { return 0.0 }
    return [math]::Ceiling(($percent - 1e-9) * 10) / 10
}

# The memory a VM can grow to: its need, or its dynamic maximum when that is more, but never more
# than this host could give (a maximum left at its default of 1 TB says nothing).
function Get-VMWorstMemoryGB {
    param($Vm, [double]$Usable)
    $need = [double]$Vm.memNeedGB
    $worst = $need
    if ($Vm.dynamic -and [double]$Vm.memMaxGB -gt $worst) { $worst = [double]$Vm.memMaxGB }
    if ($Usable -gt 0 -and $worst -gt $Usable) { $worst = [math]::Max($need, $Usable) }
    return $worst
}

# What is on this host now and what would come in, summed in GB. NoSize counts the incoming VMs
# whose disk size could not be read: their disks are missing from the sums.
function Get-FitTotals {
    param($HostCap, $Volume, [object[]]$HostVMs, [object[]]$Incoming, $Policy)
    $t = @{ MemHost = 0.0; CpuHost = 0; MemIn = 0.0; CpuIn = 0; DiskIn = 0.0; DiskMax = 0.0; MemWorst = 0.0; NoSize = 0 }
    $t.Usable = [math]::Max([double]0, [double]$HostCap.memoryGB - [double]$Policy.HostReserveGB)
    $t.Size = [double]$Volume.sizeGB
    $t.UsedNow = [math]::Max([double]0, $t.Size - [double]$Volume.freeGB)
    foreach ($v in @($HostVMs)) { $t.MemHost += [double]$v.memNeedGB; $t.CpuHost += [int]$v.cpu }
    foreach ($v in @($Incoming)) {
        $t.MemIn += [double]$v.memNeedGB; $t.CpuIn += [int]$v.cpu
        $t.MemWorst += Get-VMWorstMemoryGB -Vm $v -Usable $t.Usable
        if ($null -eq $v.usedGB) { $t.NoSize++; continue }
        $t.DiskIn += [double]$v.usedGB; $t.DiskMax += [double]$v.diskGB
    }
    return $t
}

# What of this host could not be read. The fit is not judged while this list is not empty: an
# unread host must never read as "everything fits".
function Get-FitUnknown {
    param($HostCap, $Totals)
    $unknown = @()
    if (-not $HostCap.known -or [double]$HostCap.memoryGB -le 0) { $unknown += 'memory' }
    if ([int]$HostCap.logical -le 0) { $unknown += 'processors' }
    if ($Totals.Size -le 0) { $unknown += 'data volume' }
    return $unknown
}

# PASS, WARN or FAIL for one resource: FAIL over the whole, WARN over the comfortable share.
function Get-FitLevel {
    param($Used, $Whole, [double]$Comfort)
    if ([double]$Whole -le 0) { return 'UNKNOWN' }
    $share = [double]$Used / [double]$Whole
    if ($share -gt 1 + 1e-9) { return 'FAIL' }
    if ($share -gt $Comfort + 1e-9) { return 'WARN' }
    return 'PASS'
}

# The three levels. The disk is also WARN when the virtual disks can grow past the volume: a full
# volume pauses every VM on it.
function Get-FitLevels {
    param($Totals, $HostCap, $Policy)
    $comfort = [double]$Policy.ComfortPercent / 100
    $levels = @{ Mem = (Get-FitLevel ($Totals.MemHost + $Totals.MemIn) $Totals.Usable $comfort) }
    $levels.Disk = Get-FitLevel ($Totals.UsedNow + $Totals.DiskIn) $Totals.Size $comfort
    if ($levels.Disk -eq 'PASS' -and ($Totals.UsedNow + $Totals.DiskMax) -gt $Totals.Size + 1e-9) { $levels.Disk = 'WARN' }
    $levels.Cpu = 'UNKNOWN'
    if ([int]$HostCap.logical -gt 0) {
        $levels.Cpu = 'PASS'
        $ratio = ($Totals.CpuHost + $Totals.CpuIn) / [double]$HostCap.logical
        if ($ratio -gt [double]$Policy.CpuRatio + 1e-9) { $levels.Cpu = 'WARN' }
    }
    return $levels
}

# The figures of the fit, as the report shows them. Its keys keep this order (they become JSON).
function New-FitRecord {
    param($Totals, $HostCap, [int]$Count, $Levels)
    $t = $Totals
    $fit = [ordered]@{
        vms = $Count; memUsableGB = [math]::Round($t.Usable, 1); memHostGB = [math]::Round($t.MemHost, 1); memIncomingGB = [math]::Round($t.MemIn, 1)
        memPercent = (Get-ShownPercent ($t.MemHost + $t.MemIn) $t.Usable); memWorstPercent = (Get-ShownPercent ($t.MemHost + $t.MemWorst) $t.Usable)
        cpuLogical = [int]$HostCap.logical; cpuHost = $t.CpuHost; cpuIncoming = $t.CpuIn; cpuRatio = $null
        diskSizeGB = [math]::Round($t.Size, 1); diskUsedNowGB = [math]::Round($t.UsedNow, 1)
        diskIncomingGB = [math]::Round($t.DiskIn, 1); diskIncomingMaxGB = [math]::Round($t.DiskMax, 1)
        diskPercent = (Get-ShownPercent ($t.UsedNow + $t.DiskIn) $t.Size); diskWorstPercent = (Get-ShownPercent ($t.UsedNow + $t.DiskMax) $t.Size)
        fitsAll = $false; fitCount = 0; limit = ''; judged = $false; unknown = @()
        memLevel = $Levels.Mem; diskLevel = $Levels.Disk; cpuLevel = $Levels.Cpu; noSize = $t.NoSize
    }
    if ([int]$HostCap.logical -gt 0) { $fit.cpuRatio = [math]::Round(($t.CpuHost + $t.CpuIn) / [double]$HostCap.logical, 2) }
    return $fit
}

# The incoming VMs, smallest first: each is sized by the largest share it takes of what is
# comfortable (memory, processors or disk). Equal sizes go by the VM's id, here and in the page.
function Get-FitOrder {
    param([object[]]$Incoming, $Caps)
    $share = { param($part, $cap) if ($cap -le 0) { return 1e9 }; return $part / $cap }
    $scored = @(@($Incoming) | ForEach-Object {
            $disk = 0.0
            if ($null -ne $_.usedGB) { $disk = [double]$_.usedGB }
            $parts = @((& $share ([double]$_.memNeedGB) $Caps.Mem), (& $share ([double]$_.cpu) $Caps.Cpu), (& $share $disk $Caps.Disk))
            [pscustomobject]@{ Vm = $_; Disk = $disk; Score = ($parts | Measure-Object -Maximum).Maximum; Id = "$($_.id)".ToLowerInvariant() }
        })
    return @($scored | Sort-Object Score, Id)
}

# How many of the ordered VMs fit comfortably. One that does not fit is left out and the next is
# tried. Returns @{ Count; Limit }: Limit names what the first VM left out ran out of.
function Get-FitCount {
    param([object[]]$Order, $Totals, $Caps)
    $mem = $Totals.MemHost; $cpu = [double]$Totals.CpuHost; $disk = $Totals.UsedNow
    $fit = @{ Count = 0; Limit = '' }
    # No VM in the fit hands an empty order on as nothing: nothing is counted then.
    foreach ($o in @($Order | Where-Object { $null -ne $_ })) {
        $why = ''
        if (($mem + [double]$o.Vm.memNeedGB) -gt $Caps.Mem + 1e-9) { $why = 'memory' }
        elseif (($disk + $o.Disk) -gt $Caps.Disk + 1e-9) { $why = 'disk' }
        elseif (($cpu + [double]$o.Vm.cpu) -gt $Caps.Cpu + 1e-9) { $why = 'processors' }
        if ($why -and -not $fit.Limit) { $fit.Limit = $why }
        if ($why) { continue }
        $mem += [double]$o.Vm.memNeedGB; $cpu += [double]$o.Vm.cpu; $disk += $o.Disk; $fit.Count++
    }
    return $fit
}

# How the chosen VMs fill this host. $Incoming: the VMs that would move in. When this host could
# not be read (judged is false) nothing is said to fit.
function Get-FitSummary {
    param($HostCap, $Volume, [object[]]$HostVMs, [object[]]$Incoming, $Policy)
    $totals = Get-FitTotals -HostCap $HostCap -Volume $Volume -HostVMs $HostVMs -Incoming $Incoming -Policy $Policy
    $levels = Get-FitLevels -Totals $totals -HostCap $HostCap -Policy $Policy
    $fit = New-FitRecord -Totals $totals -HostCap $HostCap -Count @($Incoming).Count -Levels $levels
    $fit.unknown = @(Get-FitUnknown -HostCap $HostCap -Totals $totals)
    $fit.judged = ($fit.unknown.Count -eq 0)
    if (-not $fit.judged) { return $fit }
    $comfort = [double]$Policy.ComfortPercent / 100
    $caps = @{ Mem = $totals.Usable * $comfort; Cpu = [double]$HostCap.logical * [double]$Policy.CpuRatio; Disk = $totals.Size * $comfort }
    $count = Get-FitCount -Order (Get-FitOrder -Incoming $Incoming -Caps $caps) -Totals $totals -Caps $caps
    $fit.fitCount = $count.Count
    $fit.limit = $count.Limit
    $fit.fitsAll = ($count.Count -eq @($Incoming).Count)
    return $fit
}
