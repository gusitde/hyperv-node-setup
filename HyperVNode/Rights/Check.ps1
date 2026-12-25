# The validation of the first day (helper R of the first page): one table that answers two questions
# before anything is set up, and then every right for every step. Does the signed-in account have
# the rights in the domain? Do this server and the cluster fit together (the Windows of this server
# against the versions of the cluster's VMs)? It only reads, and it can be run again at any time. The
# cluster is asked for when none is named yet, as step 2 asks, and its name is kept.

# The rows that need the cluster: without a link that could be read, none of them was tested.
$script:RightsOfCluster = @('Write', 'Grant', 'Versions', 'Session', 'NodeAdmin', 'HyperV', 'Cluster')

# Why the cluster that is named refuses the signed-in account, or ''. It is asked before anything
# else: a cluster that refuses the account is not one that is not named, and no other name is asked for.
function Get-RightsRefusal {
    param($Cfg)
    if (-not "$($Cfg.ClusterName)") { return '' }
    $found = Find-Cluster -Name "$($Cfg.ClusterName)"
    if ("$($found.Error)" -match 'refuses the account') { return "$($found.Error)".TrimEnd('.') }
    return ''
}

# The rows of the cluster when it refuses the account: the rights on the nodes and on the cluster are
# missing, a FAIL each with the refusal as what was found; what only they let read is NOT KNOWN.
function Get-RightsRefusedRows {
    param([string]$Why)
    $rows = @(Get-RightsUnknownRows -Keys @('Write', 'Grant', 'Versions') -Why 'the cluster refuses the account, so it could not be read' `
            -Do 'Validate again once the account is an administrator of the nodes.')
    $do = "Have the cluster's administrator put the account into the Administrators group of each node of the cluster, then validate again."
    foreach ($key in @('Session', 'NodeAdmin', 'HyperV', 'Cluster')) { $rows += New-RightsRow -Key $key -Result 'FAIL' -Found $Why -Do $do }
    return $rows
}

# Reads the link with the cluster as step 2 reads it, without its stops for a write. Returns
# @{ Link; Why; Refused }: Why says why there is no link (no cluster is named, it could not be read,
# or, with Refused, it refuses the signed-in account).
function Read-RightsLink {
    param($Cfg, [bool]$Running)
    $refused = Get-RightsRefusal -Cfg $Cfg
    if ($refused) { return @{ Link = $null; Why = $refused; Refused = $true } }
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
    $rows += Get-RightsVersionsRow -Link $Link
    $rows += Get-RightsSessionRow -Link $Link
    $rows += $admin
    $rows += Get-RightsHyperVRow -Link $Link -Running $Running
    $rows += Get-RightsClusterRow -Link $Link -NodeAdmin "$($admin.Result)"
    return $rows
}

# The rows in the order of the table (the order of $script:RightsNames).
function Get-RightsSorted {
    param([object[]]$Rows)
    return @(foreach ($key in $script:RightsNames.Keys) { $Rows | Where-Object { $_.Key -eq $key } })
}

# Every row of the table. Without a domain account nothing beyond this server can be tested; without
# a cluster that could be read, nothing on the cluster's side.
function Get-RightsRows {
    param($Cfg)
    return (Get-RightsSorted -Rows @(Get-RightsRowsRead -Cfg $Cfg))
}

# The rows as they are read: this server first, then the domain, then the cluster.
function Get-RightsRowsRead {
    param($Cfg)
    $here = Get-ClusterLinkHostDomain
    $rows = @((Get-RightsOsRow), (Get-RightsAdminRow), (Get-RightsDomainRow -Here $here))
    if ($here.Error) {
        $do = 'Sign in with a domain account, then validate again.'
        return @($rows) + @(Get-RightsUnknownRows -Keys (@('Acted') + $script:RightsOfCluster + @('Path')) -Why 'no domain account is signed in' -Do $do)
    }
    $rows += Get-RightsActedRow
    $running = ((Get-HyperVRoleState) -eq 'Running')
    $read = Read-RightsLink -Cfg $Cfg -Running $running
    if ($read.Link) { $rows += @(Get-RightsClusterRows -Link $read.Link -Running $running) }
    elseif ($read.Refused) { $rows += @(Get-RightsRefusedRows -Why $read.Why) }
    else {
        $do = 'Name the cluster, or see why it could not be read, then validate again.'
        $rows += @(Get-RightsUnknownRows -Keys $script:RightsOfCluster -Why $read.Why -Do $do)
    }
    $rows += Get-RightsPathRow -Cluster $(if ($read.Link) { "$($read.Link.Cluster.Name)" })
    return $rows
}

# The steps of a row, as words.
function Get-RightsPhaseText {
    param([string]$Phase)
    if ($Phase -eq 'all') { return 'every step' }
    if ($Phase -match ' ') { return "steps $Phase" }
    return "step $Phase"
}

# One of the two questions of the first day, answered from its rows: NO when one is a FAIL, NOT KNOWN
# when one could not be tested, NOT NEEDED when one is not needed (never a YES for a right that was
# not tested), else YES.
function Write-RightsAnswer {
    param([object[]]$Rows, [string]$Question, [string[]]$Keys)
    $mine = @($Rows | Where-Object { $Keys -contains $_.Key })
    $answer = 'YES'; $level = 'OK'
    if (@($mine | Where-Object { $_.Result -eq 'NOT NEEDED' }).Count -gt 0) { $answer = 'NOT NEEDED'; $level = 'INFO' }
    if (@($mine | Where-Object { $_.Result -eq 'NOT KNOWN' }).Count -gt 0) { $answer = 'NOT KNOWN'; $level = 'WARN' }
    if (@($mine | Where-Object { $_.Result -eq 'FAIL' }).Count -gt 0) { $answer = 'NO'; $level = 'FAIL' }
    Write-Line $level "$Question $answer."
}

# Shows the two answers of the first day, the table, one line per row that is not a PASS with what
# to do (an INFO line for a row that is not needed), and the count. Returns the exit code of the
# count (Write-RightsCount).
function Write-RightsRows {
    param([object[]]$Rows)
    Write-Section 'THE FIRST DAY: TWO QUESTIONS'
    Write-RightsAnswer -Rows $Rows -Question 'Does the signed-in account have the rights in the domain that step 2 needs?' -Keys 'Domain', 'Write', 'Grant'
    Write-RightsAnswer -Rows $Rows -Question 'Do this server and the cluster fit together (Windows and the versions of the VMs)?' -Keys 'Os', 'Versions'
    Write-Section 'EVERY ROW, FOR EVERY STEP'
    Write-Table @($Rows | Select-Object Phase, Right, Result, Found)
    foreach ($row in @($Rows | Where-Object { $_.Result -ne 'PASS' })) {
        $level = 'WARN'
        if ($row.Result -eq 'FAIL') { $level = 'FAIL' }
        if ($row.Result -eq 'NOT NEEDED') { $level = 'INFO' }
        $where = Get-RightsPhaseText -Phase $row.Phase
        Write-Line $level "$($row.Right) ($where): $($row.Result). $(ConvertTo-SentenceText "$($row.Found)") $($row.Do)".TrimEnd()
    }
    Write-Line 'INFO' "Checked as $(Get-CurrentAccount) at $(Get-TimeStamp). Nothing was changed."
    return (Write-RightsCount -Rows $Rows)
}

# The count under the table. A row that is not needed is neither a PASS nor a failure: it is counted
# on its own. Returns the exit code: 0 when every row that is needed was tested and is a PASS, else 1.
function Write-RightsCount {
    param([object[]]$Rows)
    $fail = @($Rows | Where-Object { $_.Result -eq 'FAIL' }).Count
    $unknown = @($Rows | Where-Object { $_.Result -eq 'NOT KNOWN' }).Count
    $skip = @($Rows | Where-Object { $_.Result -eq 'NOT NEEDED' }).Count
    $pass = $Rows.Count - $fail - $unknown - $skip
    $also = ''
    if ($skip -gt 0) { $also = " Not needed: $skip." }
    if (($fail + $unknown + $skip) -eq 0) { Write-Line 'OK' "Every row was tested and is a PASS: $($Rows.Count) of $($Rows.Count)."; return 0 }
    if (($fail + $unknown) -eq 0) { Write-Line 'OK' "Every row that is needed was tested and is a PASS: $pass of $($Rows.Count).$also"; return 0 }
    Write-Line 'WARN' ("$pass of $($Rows.Count) rows are a PASS. FAIL: $fail. Could not be tested: $unknown.$also " +
        'A row that could not be tested is not counted as a PASS.')
    return 1
}

# The check of rights, then what the wizard needs on this server (Prereq/Show.ps1). Returns its exit code: 0 only
# when both are 0.
function Invoke-CheckRights {
    param($Cfg)
    Write-Title 'Day 0 - Validate this server and this account'
    Write-Explain 'Answers two questions before anything is set up: does the signed-in account have the rights in the domain, and do this',
        'server and the cluster fit together? Then it shows every right for every step: on this server, in Active Directory, on the',
        'nodes and on the cluster, and last what the wizard needs on this server. It only reads: nothing is changed. What cannot be',
        'tested is shown as NOT KNOWN, never as a PASS.'
    $code = Write-RightsRows -Rows @(Get-RightsRows -Cfg $Cfg)
    $needs = Write-PrereqRows -Rows @(Get-PrereqRows) -Cfg $Cfg
    if ($needs -ne 0) { return 1 }
    return $code
}
