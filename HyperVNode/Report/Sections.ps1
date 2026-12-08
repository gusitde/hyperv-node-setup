# What the scan and the sizing write on the console: the VM tables and the sizing lines.

# A figure of the VM tables as a whole number; ? when it is not known.
function Format-ReportWhole {
    param($Value)
    if ($null -eq $Value) { return '?' }
    return (Format-Number $Value)
}

# One line of the table of this host's VMs.
function ConvertTo-ReportHostLine {
    param($Row)
    return [pscustomobject]@{
        Name = $Row.name; State = $Row.state; Version = $Row.version; vCPU = $Row.cpu; 'Mem GB' = (Format-ReportWhole $Row.memoryGB)
        'On disk GB' = (Format-ReportWhole $Row.usedGB); 'Max GB' = (Format-ReportWhole $Row.diskGB)
        Switch = $Row.switches; VLAN = $Row.vlans; 'On the cluster' = $Row.otherSide
    }
}

# One line of the table of the cluster's VMs.
function ConvertTo-ReportClusterLine {
    param($Row)
    return [pscustomobject]@{
        Node = $Row.computer; Name = $Row.name; State = $Row.state; Version = $Row.version; vCPU = $Row.cpu
        'Mem GB' = (Format-ReportWhole $Row.memoryGB); 'On disk GB' = (Format-ReportWhole $Row.usedGB); 'Max GB' = (Format-ReportWhole $Row.diskGB)
        VLAN = $Row.vlans; 'On this host' = $Row.otherSide
    }
}

# The two VM tables: this host's own VMs, and the VMs of a cluster that was read.
function Write-ReportVMTables {
    param($HostSide, $Scan)
    Write-Section "VMS ON THIS HOST ($($HostSide.Name))"
    if ($HostSide.Rows.Count -eq 0) { Write-Line 'INFO' 'No VM.' }
    else { Write-Table ($HostSide.Rows | ForEach-Object { ConvertTo-ReportHostLine -Row $_ }) }
    $cluster = $Scan.Cluster
    if ($cluster.name -and -not $cluster.error) {
        Write-Section "VMS ON THE CLUSTER $($cluster.name)"
        if ($Scan.Rows.Count -eq 0) { Write-Line 'INFO' 'No VM.' }
        else { Write-Table ($Scan.Rows | ForEach-Object { ConvertTo-ReportClusterLine -Row $_ }) }
    }
}

# The two sides in one line each: what this host has, and what the scan found on the cluster.
function Write-ReportSides {
    param($Data)
    $h = $Data.host
    $facts = @($h.logical, (Format-Number $h.memoryGB), $h.volume.letter, (Format-GB $h.volume.sizeGB), (Format-GB $h.volume.freeGB))
    Write-Line 'INFO' ('This host: {0} logical processors, {1} GB memory, {2}: {3} ({4} free)' -f $facts)
    if (-not $Data.cluster.name -or $Data.cluster.error) { return }
    $rows = @($Data.vms | Where-Object { $_.side -eq 'cluster' })
    $counts = @($Data.cluster.name, $rows.Count, @($Data.nodes | Where-Object { $_.scanned }).Count, @($rows | Where-Object { $_.counted }).Count)
    Write-Line 'INFO' ('Cluster {0}: {1} VM(s) on {2} node(s) scanned; {3} are in the fit' -f $counts)
}

# The memory, disk and processor lines of the sizing, taken from the findings of the Checks tab.
function Write-ReportFitLines {
    param($Checks, $Policy)
    $lines = @($Checks | Where-Object { $_.area -in @('Memory', 'Disk', 'Processors') -and $_.title -match '^(Memory|Disk|Processors):' })
    foreach ($c in $lines) {
        $kind = 'OK'
        if ($c.level -in @('WARN', 'FAIL')) { $kind = $c.level }
        $comfort = "$($Policy.ComfortPercent) %"
        if ($c.area -eq 'Processors') { $comfort = "$($Policy.CpuRatio) to 1" }
        Write-Line $kind "$($c.title) (comfortable up to $comfort)"
    }
}

# The fit in one line: how many of the VMs in the fit fit comfortably, or why that cannot be
# said. With a node missing from the scan the line never reads as a plain yes.
function Write-ReportFitVerdict {
    param($Data)
    $fit = $Data.fit
    if (-not $fit.judged) { Write-Line 'FAIL' "Fit: cannot be judged: this host's $($fit.unknown -join ' and ') could not be read"; return }
    if ($fit.vms -eq 0) { Write-Line 'INFO' 'Fit: no VM of the cluster is in the fit'; return }
    $tail = ''
    $missing = [int]$Data.cluster.missingNodes
    if ($missing -gt 0) { $tail += "; $missing node(s) are missing from the scan, so this counts the scanned VMs only" }
    if ($fit.noSize -gt 0) { $tail += "; $($fit.noSize) VM(s) are counted without their disks (size not readable)" }
    if (-not $fit.fitsAll) {
        $limit = "$($fit.limit) runs out first"
        if ("$($fit.limit)" -match 's$') { $limit = "$($fit.limit) run out first" }
        Write-Line 'WARN' "Fit: $($fit.fitCount) of $($fit.vms) VM(s) fit comfortably, the smallest first; $limit$tail"
        return
    }
    $kind = 'OK'
    if ($tail) { $kind = 'WARN' }
    Write-Line $kind "Fit: all $($fit.vms) VM(s) fit comfortably on this host$tail"
}

# The time of the move as words.
function Get-ReportTimeText {
    param($Estimate)
    if ([double]$Estimate.dataGB -le 0) { return 'nothing to transfer' }
    if ($null -eq $Estimate.hours) { return 'time unknown' }
    if ([double]$Estimate.hours -lt 0.1) { return 'a few minutes of transfer' }
    return "about $(Format-Number $Estimate.hours 1) hours of transfer"
}

# The move in one line: how much data, how long, and on which rate that rests.
function Write-ReportMoveLine {
    param($Data)
    $e = $Data.estimate
    $rate = 'no rate known'
    if ($e.basis -eq 'measured') { $rate = "$(Format-Number $e.rateMBps) MB/s, measured with $($Data.path.node)" }
    if ($e.basis -eq 'assumed') { $rate = "$(Format-Number $e.rateMBps) MB/s, assumed from the $(Format-Number $Data.path.linkGbps 1) Gbps link" }
    Write-Line 'INFO' "Move: $(Format-GB $e.dataGB) to transfer for the VMs in the fit; $(Get-ReportTimeText $e) ($rate)"
}

# The findings that stop something, one line each, and how many findings there are of each kind.
function Write-ReportFindings {
    param($Checks)
    $skip = '^(Memory|Disk|Processors):'
    $fails = @($Checks | Where-Object { $_.level -eq 'FAIL' -and $_.title -notmatch $skip })
    foreach ($c in $fails) { Write-Line 'FAIL' "$($c.area): $($c.title)" }
    $count = { param($level) @($Checks | Where-Object { $_.level -eq $level }).Count }
    $counts = "$(& $count 'FAIL') FAIL, $(& $count 'WARN') WARN, $(& $count 'PASS') PASS, $(& $count 'INFO') INFO"
    Write-Line 'INFO' "Findings: $counts. The report shows each with what to do."
}
