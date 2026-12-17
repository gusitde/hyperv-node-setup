# Microsoft's own checker for Azure Local (the module AzStackHci.EnvironmentChecker on this server), run against
# servers that become nodes through remote sessions with the account that runs the wizard. The sessions are opened
# for the checker and closed again when it ends, also when it fails. The checker only reads the servers; its own
# log and report go into the folder HyperV-Node.checker next to the script, not into the profile of the account.

# Runs one validator of the checker against the servers and gives back its results as they come. $Kind: hardware
# or connectivity. Servers that are named together are judged together, as Azure judges the servers of a cluster.
# $Region: the region as the checker names it. Without it the checker tries only the addresses that every region
# shares, and leaves out the addresses of the region itself. $Proxy: the proxy that the server goes out through,
# as an address with http:// in front; the checker then tries the way through it.
function Invoke-ChapterTwoChecker {
    param([string[]]$Servers, [string]$Kind, [string]$Region = '', [string]$Proxy = '')
    $ProgressPreference = 'SilentlyContinue'
    $sessions = @()
    $ask = @{ PassThru = $true; OutputPath = (Get-OutputPath 'HyperV-Node.checker'); ErrorAction = 'Stop' }
    $way = @{ RegionName = $Region }
    if ($Proxy) { $way.Proxy = $Proxy }
    try {
        foreach ($server in $Servers) { $sessions += New-PSSession -ComputerName $server -Authentication Kerberos -ErrorAction Stop }
        if ($Kind -eq 'hardware') { return @(Invoke-AzStackHciHardwareValidation -PsSession $sessions @ask) }
        return @(Invoke-AzStackHciConnectivityValidation -PsSession $sessions @way @ask)
    }
    finally { foreach ($session in $sessions) { Remove-PSSession -Session $session -ErrorAction SilentlyContinue } }
}

# Shows every check that did not pass, each on lines of its own: its name, how severe it is, the server, and what
# the checker says of it. A long text is broken at its spaces.
function Write-CheckerOpen {
    param([object[]]$Rows)
    foreach ($row in @($Rows | Where-Object { -not $_.Ok })) {
        $level = 'WARN'
        if ($row.Severity -eq 'critical') { $level = 'FAIL' }
        $text = "$($row.Name) ($(@($row.Severity, $row.Server | Where-Object { $_ }) -join ', '))"
        if ($row.Detail) { $text += ": $($row.Detail)" }
        $parts = @(Split-ChapterTwoText -Text $text)
        Write-Line $level $parts[0]
        foreach ($more in @($parts | Select-Object -Skip 1)) { Write-Line '' $more }
    }
}

# The results of the checker as plain rows: @{ Name; Title; Ok; Severity; Server; Detail }. The checker writes its
# status as SUCCESS or Succeeded, depending on its version: both are a pass. Severity: critical, warning or
# informational. Detail: what the checker says of a check that did not pass, in one line.
function ConvertTo-CheckerRows {
    param([object[]]$Results)
    $rows = @()
    foreach ($result in @($Results | Where-Object { $_ -and $_.PSObject.Properties['Status'] })) {
        $detail = (@($result.AdditionalData | ForEach-Object { "$($_.Detail)" } | Where-Object { $_ }) -join ' / ') -replace '\s+', ' '
        if ($detail.Length -gt 200) { $detail = $detail.Substring(0, 200) + ' ...' }
        $rows += @{ Name = ("$($result.Name)" -replace '\AAzStackHci_[A-Za-z]+_', ''); Title = "$($result.Title)"
            Ok = ("$($result.Status)" -match '\A(SUCCESS|Succeeded)\z'); Severity = "$($result.Severity)".ToLowerInvariant()
            Server = "$($result.TargetResourceName)"; Detail = $detail }
    }
    return $rows
}

# The counts of the checker's rows in one sentence: how many checks, how many passed, and what did not.
function Get-CheckerCountsText {
    param([object[]]$Rows)
    $open = @($Rows | Where-Object { -not $_.Ok })
    $critical = @($open | Where-Object { $_.Severity -eq 'critical' }).Count
    return "$($Rows.Count) checks, $($Rows.Count - $open.Count) passed, $critical critical, $($open.Count - $critical) warning(s)"
}
