# What the report page shows, as one object, made from a scan.

# This host's part of the data: its name, what it runs, its data volume, its hardware, and what a
# move into it needs of it.
function New-ReportHostData {
    param($HostSide)
    $data = [ordered]@{ name = $HostSide.Name; versions = @($HostSide.Versions); switches = @($HostSide.Switches); volume = $HostSide.Volume }
    foreach ($key in @($HostSide.Cap.Keys)) { $data[$key] = $HostSide.Cap[$key] }
    $data.inbound = $HostSide.Inbound
    return $data
}

# The cluster's part of the data, with the number of nodes whose VMs are missing from the scan.
function New-ReportClusterData {
    param($Scan)
    $data = [ordered]@{}
    foreach ($key in @($Scan.Cluster.Keys)) { $data[$key] = $Scan.Cluster[$key] }
    $data.missingNodes = @($Scan.Nodes | Where-Object { -not $_.scanned }).Count
    return $data
}

# Everything the report page shows: it becomes the JSON inside the page, so its keys keep their
# order. $Incoming: the cluster's VMs that are in the fit. The findings of the Checks tab are made
# from the rest and put in last.
function New-ReportData {
    param($Meta, $HostSide, $Scan, $Path, $Incoming, $Policy)
    $fit = Get-FitSummary -HostCap $HostSide.Cap -Volume $HostSide.Volume -HostVMs $HostSide.Rows -Incoming $Incoming -Policy $Policy
    # The page says "Scanned ... by Setup-HyperVNode <version>": that is the version that made the scan, as the scan names it.
    $scannedBy = "$($Meta.script)"
    if (-not $scannedBy) { $scannedBy = $script:ScriptVersion }
    $data = [ordered]@{
        meta = [ordered]@{ script = $scannedBy; scannedAt = "$($Meta.scannedAt)"; account = "$($Meta.account)"
            accountBlock = "$($Meta.accountBlock)" }
        policy = [ordered]@{
            comfortPercent = $Policy.ComfortPercent; cpuRatio = $Policy.CpuRatio; hostReserveGB = $Policy.HostReserveGB
            rateEfficiency = $Policy.RateEfficiency; assumedLinkPercent = $Policy.AssumedLinkPercent
        }
        host = (New-ReportHostData -HostSide $HostSide); cluster = (New-ReportClusterData -Scan $Scan)
        nodes = @($Scan.Nodes); volumes = @($Scan.Volumes); vms = @(@($Scan.Rows) + @($HostSide.Rows))
        path = $Path; fit = $fit; estimate = (Get-MoveEstimate -Incoming $Incoming -Path $Path -Policy $Policy); checks = @()
    }
    $data.checks = @(Get-ReportChecks -Data $data)
    return $data
}

# Marks every VM of the cluster against this host, from what the scan holds: what stops it, what
# needs a step first, whether it is in the fit.
function Set-ReportMarks {
    param($HostSide, $Scan)
    foreach ($row in @($Scan.Rows)) {
        $node = @($Scan.Nodes | Where-Object { $_.name -eq $row.computer }) | Select-Object -First 1
        Set-VMFit -Vm $row -HostCap $HostSide.Cap -HostVersions $HostSide.Versions -HostSwitches $HostSide.Switches -Node $node
    }
}
