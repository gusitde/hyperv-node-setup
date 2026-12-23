# The cluster's side of the report: the cluster, its nodes and their VMs.

# The cluster's side before anything is read: no cluster, no node, no VM, exit code 0.
# Returns @{ Code; Cluster; Nodes; Rows; Volumes }; the functions below fill it.
function New-ReportScan {
    $cluster = [ordered]@{ name = ''; fqdn = ''; error = ''; storage = [ordered]@{ known = $false; virtualDisks = 0; unhealthy = @(); jobs = 0 } }
    return @{ Code = 0; Cluster = $cluster; Nodes = @(); Rows = @(); Volumes = @() }
}

# The entry of one cluster node in the report as the link shows it, before the node itself is read. twoEditions: this
# host and the node run two editions of Windows (Windows Server and Azure Local), and VMs move between them by copy.
function New-ReportNode {
    param($LinkNode, $HostFlag)
    return [ordered]@{
        name = $LinkNode.Name; fqdn = $LinkNode.Fqdn; state = $LinkNode.State; scanned = $false; error = ''
        port6600 = [bool]$LinkNode.Port6600; port445 = [bool]$LinkNode.Port445
        delegationTo = ($LinkNode.ToNodeMissing.Count -eq 0 -and $HostFlag)
        delegationFrom = ($LinkNode.FromNodeMissing.Count -eq 0 -and $LinkNode.NodeFlag)
        twoEditions = [bool]$LinkNode.TwoEditions
        auth = ''; migrationOn = $false; anyNetwork = $true; networks = @(); versions = @(); switches = @(); latencyMs = $null; vms = 0
    }
}

# One cluster shared volume as the report shows it.
function ConvertTo-ReportVolume {
    param($Volume)
    return [ordered]@{
        name = "$($Volume.Name)".TrimEnd('\'); label = "$($Volume.Label)"
        sizeGB = [math]::Round([double]$Volume.Capacity / 1GB, 1); freeGB = [math]::Round([double]$Volume.FreeSpace / 1GB, 1)
    }
}

# Reads the cluster shared volumes from one node into $Scan: none when the node cannot be asked.
function Read-ReportClusterVolumes {
    param($Scan, $Fqdn)
    try {
        $Scan.Volumes = @(Get-CimInstance -ComputerName $Fqdn -ClassName Win32_Volume -Filter "FileSystem='CSVFS'" -ErrorAction Stop |
            Sort-Object Name | ForEach-Object { ConvertTo-ReportVolume -Volume $_ })
    }
    catch { $Scan.Volumes = @() }
}

# Reads the VMs of one node and marks each against this host. A node that cannot be read is
# said so, keeps the error in its entry, and makes the exit code 1.
function Read-ReportNodeVMs {
    param($Scan, $Node, $LinkNode, $HostSide, $Cap)
    try {
        $rows = @(Get-VMRows -ComputerName $LinkNode.Fqdn -Side 'cluster' -Label $LinkNode.Name)
        foreach ($r in $rows) {
            Set-VMFit -Vm $r -HostCap $HostSide.Cap -HostVersions $HostSide.Versions -HostSwitches $HostSide.Switches -Node $Cap
        }
        $Scan.Rows += $rows
        $Node.vms = $rows.Count; $Node.scanned = $true
        Write-Line 'INFO' "$($LinkNode.Name): $($rows.Count) VM(s)"
    }
    catch {
        $Node.error = ("$($_.Exception.Message)" -split "`r?`n")[0]
        Write-Line 'FAIL' "$($LinkNode.Name) could not be scanned ($($Node.error)): its VMs are missing from the scan."
        $Scan.Code = 1
    }
}

# Scans one node that is up: its settings from the link, its hardware, its latency and its VMs;
# and, until a node has given them, the health of the cluster's storage and the cluster volumes.
function Read-ReportNode {
    param($Scan, $Node, $LinkNode, $HostSide)
    if ($LinkNode.Facts.Known) {
        $Node.auth = $LinkNode.Facts.Auth; $Node.migrationOn = [bool]$LinkNode.Facts.MigEnabled
        $Node.versions = @($LinkNode.Facts.Versions); $Node.switches = @($LinkNode.Facts.Switches)
        $Node.anyNetwork = [bool]$LinkNode.Facts.AnyNet; $Node.networks = @($LinkNode.Facts.Nets)
    }
    $cap = Get-ComputerCapacity -ComputerName $LinkNode.Fqdn
    foreach ($k in @($cap.Keys)) { if ($k -ne 'known' -and $k -ne 'error') { $Node[$k] = $cap[$k] } }
    $Node['known'] = [bool]$cap.known
    $Node.latencyMs = Get-PathLatency -ComputerName $LinkNode.Fqdn
    Read-ReportNodeVMs -Scan $Scan -Node $Node -LinkNode $LinkNode -HostSide $HostSide -Cap $cap
    if (-not $Scan.Cluster.storage.known) { $Scan.Cluster.storage = Get-ClusterStorageHealth -Fqdn $LinkNode.Fqdn }
    if ($Scan.Volumes.Count -eq 0) { Read-ReportClusterVolumes -Scan $Scan -Fqdn $LinkNode.Fqdn }
}

# One node of the cluster: its entry in the report, filled from the node itself when it is up.
function Add-ReportNode {
    param($Scan, $LinkNode, $HostFlag, $HostSide)
    $node = New-ReportNode -LinkNode $LinkNode -HostFlag $HostFlag
    if ($LinkNode.State -ne 'Up') { Write-Line 'WARN' "$($LinkNode.Name) is $($LinkNode.State): its VMs are not scanned." }
    elseif ($LinkNode.Facts.Reachable -eq $false) {
        # Up for the cluster, but closed for this host: said once, and none of the reads is tried (each would wait for its time-out).
        $node.error = "$($LinkNode.Facts.Error)"
        Write-Line 'FAIL' "$($LinkNode.Name) could not be scanned ($($node.error)): its VMs are missing from the scan."
        $Scan.Code = 1
    }
    else { Read-ReportNode -Scan $Scan -Node $node -LinkNode $LinkNode -HostSide $HostSide }
    $Scan.Nodes += $node
}

# Reads the cluster and its nodes into $Scan. Its exit code becomes 1 when the cluster, or the
# VMs of one of its nodes, could not be read. Without a cluster name nothing is read.
function Read-ReportCluster {
    param($Scan, $Cfg, $HostSide)
    if (-not $Cfg.ClusterName) { return }
    Write-Line 'INFO' "Reading the cluster that answers as $($Cfg.ClusterName) ..."
    $link = Get-ClusterLink -Cfg $Cfg -Running $true
    if ($link.Error) {
        Write-Line 'FAIL' "The cluster: $($link.Error)"
        $Scan.Cluster.name = "$($Cfg.ClusterName)".ToUpperInvariant(); $Scan.Cluster.error = $link.Error; $Scan.Code = 1
        return
    }
    $Scan.Cluster.name = $link.Cluster.Name; $Scan.Cluster.fqdn = $link.Cluster.Fqdn
    foreach ($n in $link.Nodes) { Add-ReportNode -Scan $Scan -LinkNode $n -HostFlag $link.HostFlag -HostSide $HostSide }
}
