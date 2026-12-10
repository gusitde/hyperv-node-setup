# READY TO MOVE? Check 10: how a live migration signs in (domain, Kerberos, constrained delegation).
# Each function adds the row with $Add, the row writer of the report.

# Check 10. With a cluster name the link with the cluster is read for it: that link is returned
# (the report writes one row per node from it), else nothing.
function Add-ReadinessSignInRow {
    param($Cfg, $VMHost, [scriptblock]$Add)
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    $auth = "$($VMHost.VirtualMachineMigrationAuthenticationType)"
    $link = $null
    if (-not $cs.PartOfDomain) { & $Add 'Sign-in' 'FAIL' 'this host is not in a domain: live migration between hosts needs Active Directory' }
    elseif ($auth -ne 'Kerberos') { & $Add 'Sign-in' 'WARN' "$auth`: start the move while signed in on this host" }
    elseif ($Cfg.ClusterName) {
        $link = Get-ClusterLink -Cfg $Cfg -Running $true
        Add-ReadinessClusterSignInRow -Cfg $Cfg -Link $link -Add $Add
    }
    else { Add-ReadinessDelegationRow -Cfg $Cfg -Add $Add }
    return $link
}

# Check 10 with a cluster name: constrained delegation from this host to every node, as the link says.
# When this server and every node run two editions of Windows, VMs move by copy: no delegation is
# needed, and that is the row (Move/Pair.ps1).
function Add-ReadinessClusterSignInRow {
    param($Cfg, $Link, [scriptblock]$Add)
    if ($Link.Error) { & $Add 'Sign-in' 'WARN' "Kerberos; the cluster $($Cfg.ClusterName) could not be checked: $($Link.Error)"; return }
    if (Test-ClusterLinkTwoEditions -Link $Link) { & $Add 'Sign-in' 'PASS' "Kerberos; $($script:MoveEditionsNoLink)"; return }
    $lacking = @($Link.Nodes | Where-Object { $_.ToNodeMissing.Count -gt 0 } | ForEach-Object { $_.Name })
    if ($lacking.Count -gt 0) {
        & $Add 'Sign-in' 'FAIL' "Kerberos; constrained delegation from this host is missing for $($lacking -join ', ') (phase 2 sets it)"
        return
    }
    if (-not $Link.HostFlag) {
        $only = "Kerberos; this host is delegated with 'Kerberos only': live migration needs 'any authentication protocol' (phase 2 sets it)"
        & $Add 'Sign-in' 'FAIL' $only
        return
    }
    $set = "Kerberos; constrained delegation from this host to all $(@($Link.Nodes).Count) node(s) of $($Link.Cluster.Name)"
    $block = Get-AccountDelegationBlock
    if (-not $block) { & $Add 'Sign-in' 'PASS' "$set (any authentication protocol)"; return }
    & $Add 'Sign-in' 'WARN' "$set is set, but the account $(Get-CurrentAccount) $block`: a move that it starts from a third computer fails to sign in"
}

# Check 10 without a cluster name: what the delegation of this computer in Active Directory allows.
function Add-ReadinessDelegationRow {
    param($Cfg, [scriptblock]$Add)
    $deleg = Get-DelegationTargets
    $migHosts = @($deleg.Targets | Where-Object { $_ -like 'Microsoft Virtual System Migration Service/*' } | ForEach-Object { $_.Split('/')[1] })
    $cifsHosts = @($deleg.Targets | Where-Object { $_ -like 'cifs/*' } | ForEach-Object { $_.Split('/')[1] })
    $migShort = @($migHosts | ForEach-Object { $_.Split('.')[0].ToLowerInvariant() } | Sort-Object -Unique)
    $both = @($cifsHosts | ForEach-Object { $_.Split('.')[0].ToLowerInvariant() } | Sort-Object -Unique | Where-Object { $migShort -contains $_ })
    $dest = "$($Cfg.DestinationHost)"
    $destNote = ''
    if ($dest -match '^\d{1,3}(\.\d{1,3}){3}$') { $destNote = ' (DestinationHost is an address; give its name to check the delegation for it)' }
    elseif ($dest) { $both = @($both | Where-Object { $_ -eq $dest.Split('.')[0].ToLowerInvariant() }) }
    if (-not $deleg.Known) { & $Add 'Sign-in' 'WARN' 'Kerberos; the delegation of this computer could not be read from Active Directory' }
    elseif ($both.Count -gt 0) {
        $back = "; check these are the destination nodes, which need the same back$destNote"
        & $Add 'Sign-in' 'PASS' ("Kerberos, constrained delegation (migration and cifs) set for: " + ($both -join ', ') + $back)
    }
    else {
        & $Add 'Sign-in' 'WARN' ('Kerberos; constrained delegation is not set yet: until it is set on both sides, ' +
            'the move stops with a sign-in error. Phase 2 sets it for the cluster you name there.')
    }
}
