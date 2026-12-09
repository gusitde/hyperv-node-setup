# What one node says about the cluster's storage, and how far away a computer is.

# The health of the cluster's storage as one node reports it: virtual disks that are not healthy, and
# storage jobs (repairs, rebalancing) that still run. Read only. When it cannot be read, known is
# false and error holds the first line of the error ('' when it was read).
function Get-ClusterStorageHealth {
    param([string]$Fqdn)
    $h = [ordered]@{ known = $false; virtualDisks = 0; unhealthy = @(); jobs = 0; error = '' }
    $space = 'root\Microsoft\Windows\Storage'
    try {
        $disks = @(Get-CimInstance -ComputerName $Fqdn -Namespace $space -ClassName MSFT_VirtualDisk -ErrorAction Stop)
        $h.virtualDisks = $disks.Count
        $sick = @($disks | Where-Object { (Get-CimNumber -Object $_ -Name 'HealthStatus' -Names $script:CimHealthNames) -ne 0 })
        $h.unhealthy = @($sick | ForEach-Object { "$($_.FriendlyName)" })
        $jobs = @(Get-CimInstance -ComputerName $Fqdn -Namespace $space -ClassName MSFT_StorageJob -ErrorAction SilentlyContinue)
        $h.jobs = @($jobs | Where-Object { $s = Get-CimNumber -Object $_ -Name 'JobState' -Names $script:CimJobStateNames; $null -eq $s -or $s -lt 7 }).Count
        $h.known = $true
    }
    catch {
        $h.known = $false
        $h.error = ("$($_.Exception.Message)" -split "`r?`n")[0].Trim()
        if ($h.error.Length -gt 300) { $h.error = $h.error.Substring(0, 300) }
        if (-not $h.error) { $h.error = 'the node gave no reason' }
    }
    return $h
}

# The round-trip time to a computer in milliseconds (four pings), or $null when it does not answer.
function Get-PathLatency {
    param([string]$ComputerName)
    try {
        $ping = New-Object System.Net.NetworkInformation.Ping
        $times = @()
        for ($i = 0; $i -lt 4; $i++) {
            $reply = $ping.Send($ComputerName, 2000)
            if ("$($reply.Status)" -eq 'Success') { $times += [double]$reply.RoundtripTime }
        }
        if ($times.Count -eq 0) { return $null }
        $sum = 0.0
        foreach ($t in $times) { $sum += $t }
        return [math]::Round($sum / $times.Count, 1)
    }
    catch { return $null }
}
