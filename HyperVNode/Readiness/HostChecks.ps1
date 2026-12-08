# READY TO MOVE? Checks 8, 9, 11 and 12 and the destination row: what this host needs for a move.
# Each check adds its row with $Add, the row writer of the report.

# Check 8: live migration is on.
function Add-ReadinessMigrationOnRow {
    param($VMHost, [scriptblock]$Add)
    if ($VMHost.VirtualMachineMigrationEnabled) { & $Add 'Live migration on' 'PASS' "up to $($VMHost.MaximumVirtualMachineMigrations) at a time" }
    else { & $Add 'Live migration on' 'FAIL' 'off: phase 1 turns it on (step 1.5)' }
}

# Check 9: a live migration travels over SMB.
function Add-ReadinessTransportRow {
    param($VMHost, [scriptblock]$Add)
    if ("$($VMHost.VirtualMachineMigrationPerformanceOption)" -eq 'SMB') { & $Add 'Transport SMB' 'PASS' 'SMB' }
    else { & $Add 'Transport SMB' 'WARN' "$($VMHost.VirtualMachineMigrationPerformanceOption)" }
}

# Check 11: a network is allowed for live migration and this host has an address in it.
function Add-ReadinessMigrationNetworkRow {
    param($VMHost, [scriptblock]$Add)
    $check = 'Migration network'
    $nets = @(Get-VMMigrationNetwork | ForEach-Object { "$($_.Subnet)" })
    if ($VMHost.UseAnyNetworkForMigration) { & $Add $check 'WARN' 'any network may carry the move; a MigrationNetwork keeps it on its own network' }
    elseif ($nets.Count -eq 0) { & $Add $check 'FAIL' 'no network is allowed for live migration' }
    else {
        $ips = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.IPAddress)" })
        $covered = @($nets | Where-Object { $n = $_; @($ips | Where-Object { Test-IpInSubnet -Ip $_ -Cidr $n }).Count -gt 0 })
        if ($covered.Count -gt 0) { & $Add $check 'PASS' ($nets -join ', ') }
        else { & $Add $check 'FAIL' ("no address of this host is in $($nets -join ', ')") }
    }
}

# Check 12: the firewall rules in effect let TCP 6600 and 445 in, on a profile where they apply.
function Add-ReadinessFirewallRow {
    param($Cfg, [scriptblock]$Add)
    $ports = @($script:FirewallRules | ForEach-Object { @{ Port = $_.Port; State = (Test-InboundPortOpen -Port $_.Port -Cfg $Cfg) } })
    $closed = @($ports | Where-Object { $_.State -ne 'open' } | ForEach-Object { "TCP $($_.Port) $($_.State)" })
    $migIdx = @(Get-MigrationInterfaceIndex $Cfg)
    $public = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue |
        Where-Object { "$($_.NetworkCategory)" -eq 'Public' -and ($migIdx.Count -eq 0 -or $migIdx -contains [int]$_.InterfaceIndex) } |
        ForEach-Object { "$($_.InterfaceAlias)" })
    if ($closed.Count -gt 0) {
        $hint = ''
        if (Test-LocalFirewallRulesIgnored) { $hint = '; a domain policy ignores local firewall rules here: the rules must come from the policy' }
        & $Add 'Firewall' 'FAIL' ("inbound rules in effect: $($closed -join ', ')$hint")
    }
    elseif ($public.Count -gt 0) {
        & $Add 'Firewall' 'WARN' ("TCP 6600 and 445 open; but $($public -join ', ') is on the Public profile, where the rules do not apply")
    }
    else { & $Add 'Firewall' 'PASS' 'TCP 6600 and 445 open (Domain, Private)' }
}

# The optional row after check 12: the destination host answers on TCP 6600 and 445.
function Add-ReadinessDestinationRow {
    param($Cfg, [scriptblock]$Add)
    $shut = @()
    foreach ($port in 6600, 445) {
        if (-not (Test-NetConnection -ComputerName $Cfg.DestinationHost -Port $port -InformationLevel Quiet -WarningAction SilentlyContinue)) {
            $shut += $port
        }
    }
    if ($shut.Count -eq 0) { & $Add 'Destination answers' 'PASS' "$($Cfg.DestinationHost) on TCP 6600 and 445" }
    else { & $Add 'Destination answers' 'WARN' ("$($Cfg.DestinationHost) does not answer on TCP $($shut -join ', ')") }
}
