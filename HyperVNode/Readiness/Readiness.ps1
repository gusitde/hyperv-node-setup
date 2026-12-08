# READY TO MOVE? The rows of the readiness report.

function Get-ReadinessReport {
    param($Cfg)
    $rows = New-Object System.Collections.ArrayList
    $add = { param($c, $r, $d) $null = $rows.Add([pscustomobject]@{ No = $rows.Count + 1; Check = $c; Result = $r; Detail = $d }) }
    $vm = Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    $vmHost = Get-VMHost
    $link = $null
    # 1 to 7: the VM
    Add-ReadinessVMRows -Cfg $Cfg -VM $vm -Add $add
    # 8 to 12: this host. Check 10 (sign-in) reads the link with the cluster when one is named.
    Add-ReadinessMigrationOnRow -VMHost $vmHost -Add $add
    Add-ReadinessTransportRow -VMHost $vmHost -Add $add
    $link = Add-ReadinessSignInRow -Cfg $Cfg -VMHost $vmHost -Add $add
    Add-ReadinessMigrationNetworkRow -VMHost $vmHost -Add $add
    Add-ReadinessFirewallRow -Cfg $Cfg -Add $add
    # optional: the destination answers
    if ($Cfg.DestinationHost) { Add-ReadinessDestinationRow -Cfg $Cfg -Add $add }
    # with a linked cluster: one row per node
    if ($link -and -not $link.Error) { Add-ClusterReadiness -Cfg $Cfg -Link $link -Add $add }
    return $rows.ToArray()
}

function Write-Readiness {
    param([object[]]$Rows)
    Write-Section 'READY TO MOVE?'
    foreach ($r in $Rows) { Write-Line $r.Result ('{0,2}. {1,-26} {2}' -f $r.No, $r.Check, $r.Detail) }
    $fails = @($Rows | Where-Object { $_.Result -eq 'FAIL' }).Count
    $warns = @($Rows | Where-Object { $_.Result -eq 'WARN' }).Count
    Write-Host ''
    if ($fails -eq 0) { Write-Line 'OK' "No FAIL ($warns WARN). WARN does not block the move." }
    else { Write-Line 'FAIL' "$fails FAIL, $warns WARN: fix the FAIL lines before the move." }
    if ($fails -eq 0) { return 0 }
    return 1
}
