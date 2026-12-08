# The path between the two sides in the report: link speed and live-migration settings.

# The path before any test: the slowest link of this host and the scanned nodes, this host's
# live-migration settings, and no transfer measured.
function New-ReportPath {
    param($HostSide, $Nodes)
    $linkGbps = [double]$HostSide.Cap.nicGbps
    foreach ($n in @($Nodes | Where-Object { $_.scanned -and [double]$_.nicGbps -gt 0 })) {
        if ([double]$n.nicGbps -lt $linkGbps -or $linkGbps -le 0) { $linkGbps = [double]$n.nicGbps }
    }
    $vmHost = $HostSide.VMHost
    return [ordered]@{
        measured = $false; node = ''; sizeMB = 0; diskWriteMBps = 0; uploadMBps = 0; downloadMBps = 0; error = ''
        direct = $true; capped = $false; linkGbps = $linkGbps
        maxMigrations = [int]$vmHost.MaximumVirtualMachineMigrations; maxStorageMigrations = [int]$vmHost.MaximumStorageMigrations
        option = "$($vmHost.VirtualMachineMigrationPerformanceOption)"; auth = "$($vmHost.VirtualMachineMigrationAuthenticationType)"
    }
}
