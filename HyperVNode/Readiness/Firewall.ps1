# What the readiness report reads: delegation targets and the firewall rules in effect.

# Returns @{ Known = $bool; Targets = string[] } from this computer's AD object.
function Get-DelegationTargets {
    try {
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        $searcher.Filter = "(&(objectCategory=computer)(sAMAccountName=$($env:COMPUTERNAME)`$))"
        $null = $searcher.PropertiesToLoad.Add('msds-allowedtodelegateto')
        $found = $searcher.FindOne()
        if (-not $found) { return @{ Known = $false; Targets = @() } }
        return @{ Known = $true; Targets = @($found.Properties['msds-allowedtodelegateto'] | ForEach-Object { "$_" }) }
    }
    catch { return @{ Known = $false; Targets = @() } }
}

function Test-PortInList {
    param([int]$Port, $List)
    foreach ($item in @($List)) {
        $t = "$item".Trim()
        if ($t -match '^\d+$' -and [int]$t -eq $Port) { return $true }
        if ($t -match '^(\d+)-(\d+)$' -and $Port -ge [int]$Matches[1] -and $Port -le [int]$Matches[2]) { return $true }
    }
    return $false
}

# open | closed | blocked, read from the rules in effect (ActiveStore: local rules and domain
# policy together; when a policy ignores local rules, they are not in it).
# The network cards that carry the live migration: those with an address in the migration
# network, else those with the default route (not every card: an iDRAC USB card is Public).
function Get-MigrationInterfaceIndex {
    param($Cfg)
    $idx = @()
    if ($Cfg.MigrationNetwork) {
        $idx = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { Test-IpInSubnet -Ip "$($_.IPAddress)" -Cidr $Cfg.MigrationNetwork } |
            ForEach-Object { [int]$_.InterfaceIndex })
    }
    if ($idx.Count -eq 0) {
        $idx = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | ForEach-Object { [int]$_.InterfaceIndex })
    }
    return @($idx | Sort-Object -Unique)
}

function Get-LiveFirewallProfiles {
    param($Cfg)
    $live = @()
    $idx = @(Get-MigrationInterfaceIndex $Cfg)
    foreach ($c in @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $idx.Count -eq 0 -or $idx -contains [int]$_.InterfaceIndex })) {
        switch ("$($c.NetworkCategory)") { 'DomainAuthenticated' { $live += 'Domain' } 'Private' { $live += 'Private' } 'Public' { $live += 'Public' } }
    }
    if ($live.Count -eq 0) { $live = @('Domain') }
    return ($live | Sort-Object -Unique)
}

function Test-RuleProfileLive {
    param($Rule, [string[]]$Live)
    $prof = "$($Rule.Profile)"
    if (-not $prof -or $prof -eq 'Any') { return $true }
    foreach ($l in $Live) { if ($prof -match "\b$l\b") { return $true } }
    return $false
}

function Test-InboundPortOpen {
    param([int]$Port, $Cfg)
    $live = @(Get-LiveFirewallProfiles $Cfg)
    $filters = @(Get-NetFirewallPortFilter -PolicyStore ActiveStore -Protocol TCP -ErrorAction SilentlyContinue |
        Where-Object { Test-PortInList -Port $Port -List $_.LocalPort })
    $open = $false
    foreach ($f in $filters) {
        $r = $f | Get-NetFirewallRule -ErrorAction SilentlyContinue
        if ("$($r.Enabled)" -ne 'True' -or "$($r.Direction)" -ne 'Inbound' -or -not (Test-RuleProfileLive -Rule $r -Live $live)) { continue }
        if ("$($r.Action)" -eq 'Block') { return 'blocked' }
        if ("$($r.Action)" -eq 'Allow') { $open = $true }
    }
    if ($open) { return 'open' }
    return 'closed'
}
