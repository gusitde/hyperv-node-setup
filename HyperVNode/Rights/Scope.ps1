# The rights of a task, scoped and then scanned. First the rights the task needs are said in exact
# words, place by place: in the domain, on the cluster, on this server. Then the signed-in Windows
# account is read against each of them (the rows of the check of rights, helper R of the first page).
# The result is shown and written into the log of the run with the groups of the account, so that a
# task that fails later can be read against it. A right that is missing is named with its place,
# with what was found and with how it is given. It only reads: nothing is changed.

# Where each right of a move lies, and the right in exact words.
$script:RightsScope = [ordered]@{
    Domain    = @('In the domain', 'an account of the domain of this server and of the cluster is signed in (a plain domain user: no domain administrator)')
    Acted     = @('In the domain', "the account is not marked 'sensitive and cannot be delegated' and is not a member of the group Protected Users")
    Session   = @('On the cluster', 'every node answers the account on Windows Remote Management with Kerberos')
    NodeAdmin = @('On the cluster', 'the account is a member of the local group Administrators of every node')
    HyperV    = @('On the cluster', 'the account may manage Hyper-V on every node (the Administrators group of the node gives that)')
    Cluster   = @('On the cluster', 'the account has full control in the access list of the cluster (Grant-ClusterAccess -User <account> -Full)')
    Admin     = @('On this server', 'the account is a member of the local group Administrators, and this window was started as administrator')
}

# The place of a row ('In the domain', 'On the cluster', 'On this server'), and its right in exact words.
function Get-RightsPlace { param($Row) return "$($script:RightsScope["$($Row.Key)"][0])" }
function Get-RightsNeed { param($Row) return "$($script:RightsScope["$($Row.Key)"][1])" }

# The rights that a move between the cluster and this server needs, read now for the signed-in
# account from a link that was read: one row each, in the order of the places. None of them needs a
# domain administrator. -NoActing leaves out the right that a server may act for the account: a move
# from this server to the cluster (flow O) runs here in the account's own name, and no node acts for it.
function Get-RightsMoveRows {
    param($Link, [switch]$NoActing)
    $admin = Get-RightsNodeAdminRow -Link $Link
    $rows = @((Get-RightsDomainRow -Here (Get-ClusterLinkHostDomain)))
    if (-not $NoActing) { $rows += Get-RightsActedRow }
    return @($rows) + @((Get-RightsSessionRow -Link $Link), $admin, (Get-RightsHyperVRow -Link $Link -Running $true),
        (Get-RightsClusterRow -Link $Link -NodeAdmin "$($admin.Result)"), (Get-RightsAdminRow))
}

# The scope: what the task needs, one line for each right, place by place.
function Write-RightsNeeds {
    param([object[]]$Rows)
    Write-Section 'THE RIGHTS THIS NEEDS'
    foreach ($row in @($Rows)) { Write-Line 'INFO' "$(Get-RightsPlace $row): $(Get-RightsNeed $row)." }
}

# The scope of a move without a scan, for a cluster that refuses the account outright: what the
# account needs, place by place, and where it is read one by one once the nodes let it in. The log
# of the run gets the groups of the account by name.
function Write-RightsMoveNeeds {
    Write-RightsNeeds -Rows @($script:RightsScope.Keys | ForEach-Object { @{ Key = $_ } })
    Write-DetailLog -Kind 'FACT' -Text "the cluster refused $(Get-CurrentAccount); its groups: $(Get-DetailAccountGroups -Names)"
    Write-Line 'INFO' ("The cluster refused your account $(Get-CurrentAccount) before these could be read one by one: the rights on the cluster are " +
        'missing. Helper R of the first page reads your account against each of them. A domain administrator is not needed.')
}

# The scan in the log of the run: the groups of the account by name, and every right as it was read.
function Write-RightsLog {
    param([object[]]$Rows)
    Write-DetailLog -Kind 'FACT' -Text "rights read for $(Get-CurrentAccount); its groups: $(Get-DetailAccountGroups -Names)"
    foreach ($row in @($Rows)) { Write-DetailLog -Kind 'FACT' -Text "right '$($row.Right)' ($(Get-RightsPlace $row)): $($row.Result): $($row.Found)" }
}

# The scan: what the signed-in account has of them, as a table, and in the log of the run with the
# groups of the account.
function Write-RightsHas {
    param([object[]]$Rows)
    Write-Section 'WHAT YOUR ACCOUNT HAS'
    Write-Table @($Rows | ForEach-Object { [pscustomobject]@{ Where = (Get-RightsPlace $_); Right = $_.Right; Result = $_.Result; Found = $_.Found } })
    Write-RightsLog -Rows $Rows
}

# The scope and the scan of the rights of a task ($For names it, as in 'the proof of the path').
# Returns $true when the scan found every right. A right that it did not find is a WARN line with
# its place, the right, what was found, what is needed and how it is given; a right that could not be
# tested is a WARN line too. Neither is a FAIL: the scan is one reading, and it ends no task by
# itself (Confirm-RightsScope asks). -Brief (the start of a flow that moves VMs): when every right is
# there, the scope and the table are not shown, only the OK line; the log of the run holds the scan
# all the same.
function Test-RightsScope {
    param([object[]]$Rows, [string]$For, [switch]$Brief)
    if ($Brief -and @($Rows | Where-Object { $_.Result -ne 'PASS' }).Count -eq 0) { Write-RightsLog -Rows $Rows }
    else { Write-RightsNeeds -Rows $Rows; Write-RightsHas -Rows $Rows }
    $unknown = @($Rows | Where-Object { $_.Result -eq 'NOT KNOWN' })
    foreach ($row in $unknown) {
        Write-Line 'WARN' "NOT TESTED. $(Get-RightsPlace $row): $($row.Right). $(ConvertTo-SentenceText "$($row.Found)") $($row.Do)".TrimEnd()
    }
    $missing = @($Rows | Where-Object { $_.Result -eq 'FAIL' })
    foreach ($row in $missing) {
        $said = "$(Get-RightsPlace $row): $($row.Right). $(ConvertTo-SentenceText "$($row.Found)")"
        Write-Line 'WARN' "MISSING. $said Needed: $(Get-RightsNeed $row). $($row.Do)".TrimEnd()
    }
    $account = Get-CurrentAccount
    if ($missing.Count -eq 0) {
        Write-Line 'OK' "Your account $account has every right that $For needs and that could be tested ($($Rows.Count - $unknown.Count) of $($Rows.Count))."
        return $true
    }
    Write-Line 'WARN' ("The scan did not find $($missing.Count) of the $($Rows.Count) rights that $For needs for your account $account. Nothing was " +
        'changed. A domain administrator is not needed: the rights named above are.')
    return $false
}

# What a yes means, under the question of Confirm-RightsScope.
$script:RightsGoOnWords = @('The scan reads each right in one way, and for every node of the cluster.',
    "A node that did not answer, or that keeps its administrators' share closed, makes a right look missing that the node you use gives.",
    'A yes goes on: a task that needs a right that is really missing fails and says so, and each VM is still checked, shown and asked on its own.',
    'A no (Enter) ends here: nothing is changed.')

# The scope and the scan of the rights of a task, and the one question after a right that the scan
# did not find. The scan ends no task on its own reading: it warns and asks once. Returns 0 to go on
# (every right was found, or the answer was yes), 2 after a no, 1 in a session that cannot ask.
function Confirm-RightsScope {
    param([object[]]$Rows, [string]$For, [switch]$Brief)
    if (Test-RightsScope -Rows $Rows -For $For -Brief:$Brief) { return 0 }
    if (-not (Test-CanAsk)) {
        Write-Line 'FAIL' "This session cannot ask, so $For does not start without the rights that the scan did not find: run the wizard at the console."
        return 1
    }
    if (-not (Read-YesNo -Question "Go on with $For although the scan did not find these rights?" -Why $script:RightsGoOnWords)) {
        Write-Line 'INFO' "You said no: $For does not start. Nothing was changed."
        return 2
    }
    Write-Line 'INFO' "You said yes ($(Get-TimeStamp)): $For goes on without the rights that the scan did not find."
    return 0
}
