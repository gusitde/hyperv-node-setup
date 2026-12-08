# Step 1.3: the two inbound firewall rules of the script.

function Get-MissingFirewallRules {
    $missing = @()
    foreach ($rule in $script:FirewallRules) {
        $r = Get-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue
        if (-not $r -or "$($r.Enabled)" -ne 'True') { $missing += $rule }
    }
    return $missing
}

function Add-FirewallRules {
    param([object[]]$Rules)
    foreach ($rule in $Rules) {
        if (Get-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue) {
            Enable-NetFirewallRule -Name $rule.Name -ErrorAction Stop
            continue
        }
        $null = New-NetFirewallRule -Name $rule.Name -DisplayName $rule.Display -Direction Inbound -Protocol TCP `
            -LocalPort $rule.Port -Action Allow -Profile Domain, Private -ErrorAction Stop
    }
}

# True when a domain policy makes this server ignore its local firewall rules: the rules the wizard
# adds do not count then, and the policy itself must open the ports.
function Test-LocalFirewallRulesIgnored {
    $ignoring = @(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction SilentlyContinue |
            Where-Object { "$($_.AllowLocalFirewallRules)" -eq 'False' })
    return ($ignoring.Count -gt 0)
}
