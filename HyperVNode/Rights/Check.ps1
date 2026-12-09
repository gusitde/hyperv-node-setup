# "Check the rights" of the first page: one table of what the signed-in account may do, for every
# phase, to read on day 0 and again at any time. It only reads. The cluster is asked for when none is
# named yet, as phase 2 asks, and its name is kept.

# The rights that need the cluster: without a link that could be read, none of them was tested.
$script:RightsOfCluster = @('Write', 'Grant', 'Session', 'NodeAdmin', 'HyperV', 'Cluster')

# Reads the link with the cluster as phase 2 reads it, without its stops for a write. Returns
# @{ Link; Why }: Why says why there is no link (no cluster is named, or it could not be read).
function Read-RightsLink {
    param($Cfg, [bool]$Running)
    $code = Request-WizardCluster -Cfg $Cfg
    if ($code -ne 0 -or -not $Cfg.ClusterName) { return @{ Link = $null; Why = 'no cluster is named yet' } }
    $link = Get-ClusterLink -Cfg $Cfg -Running $Running
    if ($link.Error) { return @{ Link = $null; Why = "the cluster $($Cfg.ClusterName) could not be read: $($link.Error)" } }
    if ((Test-AnswersRun $Cfg) -and $Cfg.Given -notcontains 'ClusterName') { Save-Answer -Cfg $Cfg -Key 'ClusterName' }
    return @{ Link = $link; Why = '' }
}

# The rows that need the cluster, from a link that was read.
function Get-RightsClusterRows {
    param($Link, [bool]$Running)
    $admin = Get-RightsNodeAdminRow -Link $Link
    $rows = @(Get-RightsDirectoryRows -Link $Link)
    $rows += Get-RightsSessionRow -Link $Link
    $rows += $admin
    $rows += Get-RightsHyperVRow -Link $Link -Running $Running
    $rows += Get-RightsClusterRow -Link $Link -NodeAdmin ($admin.Result -eq 'PASS')
    return $rows
}

# Every row of the table, in its order. Without a domain account nothing beyond this server can be
# tested; without a cluster that could be read, nothing on the cluster's side.
function Get-RightsRows {
    param($Cfg)
    $here = Get-ClusterLinkHostDomain
    $rows = @((Get-RightsAdminRow), (Get-RightsDomainRow -Here $here))
    if ($here.Error) {
        $do = 'Sign in with a domain account, then check the rights again.'
        return @($rows) + @(Get-RightsUnknownRows -Keys (@('Acted') + $script:RightsOfCluster + @('Path')) -Why 'no domain account is signed in' -Do $do)
    }
    $rows += Get-RightsActedRow
    $running = ((Get-HyperVRoleState) -eq 'Running')
    $read = Read-RightsLink -Cfg $Cfg -Running $running
    if ($read.Link) { $rows += @(Get-RightsClusterRows -Link $read.Link -Running $running) }
    else {
        $do = 'Name the cluster, or see why it could not be read, then check the rights again.'
        $rows += @(Get-RightsUnknownRows -Keys $script:RightsOfCluster -Why $read.Why -Do $do)
    }
    $rows += Get-RightsPathRow
    return $rows
}

# The phases of a row, as words.
function Get-RightsPhaseText {
    param([string]$Phase)
    if ($Phase -eq 'all') { return 'every phase' }
    if ($Phase -match ' ') { return "phases $Phase" }
    return "phase $Phase"
}

# Shows the table, one line per right that is not a PASS with what to do, and the count. Returns the
# exit code: 0 when every right was tested and is there, else 1.
function Write-RightsRows {
    param([object[]]$Rows)
    Write-Section 'RIGHTS OF THE SIGNED-IN ACCOUNT'
    Write-Table @($Rows | Select-Object Phase, Right, Result, Found)
    foreach ($row in @($Rows | Where-Object { $_.Result -ne 'PASS' })) {
        $level = 'WARN'
        if ($row.Result -eq 'FAIL') { $level = 'FAIL' }
        $where = Get-RightsPhaseText -Phase $row.Phase
        Write-Line $level "$($row.Right) ($where): $($row.Result). $(ConvertTo-SentenceText "$($row.Found)") $($row.Do)"
    }
    $fail = @($Rows | Where-Object { $_.Result -eq 'FAIL' }).Count
    $unknown = @($Rows | Where-Object { $_.Result -eq 'NOT KNOWN' }).Count
    Write-Line 'INFO' "Checked as $(Get-CurrentAccount) at $(Get-TimeStamp). Nothing was changed."
    if (($fail + $unknown) -eq 0) {
        Write-Line 'OK' "Every right was tested and is there: $($Rows.Count) of $($Rows.Count)."
        return 0
    }
    Write-Line 'WARN' ("$($Rows.Count - $fail - $unknown) of $($Rows.Count) rights are there. Missing: $fail. Could not be tested: $unknown. " +
        'A right that could not be tested is not counted as there.')
    return 1
}

# The check of rights. Returns its exit code.
function Invoke-CheckRights {
    param($Cfg)
    Write-Title 'Check the rights of this account'
    Write-Explain 'Shows what the signed-in account may do, for every phase: on this server, in Active Directory, on the nodes and on the cluster.',
        'It only reads: nothing is changed. A right that cannot be tested without a change is shown as NOT KNOWN, never as there.'
    return (Write-RightsRows -Rows @(Get-RightsRows -Cfg $Cfg))
}
