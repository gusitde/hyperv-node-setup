# The check of rights, the cluster's side: what the signed-in account may do on the nodes and on the
# cluster. Read only. The link is what step 2 reads (Get-ClusterLink): a node that is not up, or
# that could not be asked, gives NOT KNOWN for what depends on it, never a PASS.

# How the rights on the nodes are given, and what the row of the cluster says when the cluster's
# access list gives full control to the Administrators group of the nodes and to no other name of the account.
$script:RightsNodeGroupDo = "Have the cluster's administrator put the account into the Administrators group of each node."
$script:RightsClusterByGroup = "the cluster's access list gives full control to the Administrators group of its nodes, " +
    'and the account is not shown to be in that group on every node'

# True when the administrators' share of a computer opens for the signed-in account: only an
# administrator of that computer opens it. A function of its own so that the tests can stand in.
function Test-NodeAdminShare {
    param([string]$Fqdn)
    return [bool](Test-Path -LiteralPath "\\$Fqdn\ADMIN$")
}

# One row from what was found per node: $No (tested, not there) gives FAIL, $Unread (not tested)
# gives NOT KNOWN, else PASS with $Good.
function Get-RightsNodeRow {
    param([string]$Key, [string[]]$No, [string[]]$Unread, [string]$Good, [string]$Do)
    if (@($No).Count -gt 0) { return (New-RightsRow -Key $Key -Result 'FAIL' -Found (@($No) -join '; ') -Do $Do) }
    if (@($Unread).Count -gt 0) { return (New-RightsRow -Key $Key -Result 'NOT KNOWN' -Found (@($Unread) -join '; ') -Do $Do) }
    return (New-RightsRow -Key $Key -Result 'PASS' -Found $Good)
}

# Every node answered the signed-in account over a session that demands Kerberos (step 2 asks each
# node that way). A node that is up and did not answer is a FAIL; one that is not up is NOT KNOWN.
function Get-RightsSessionRow {
    param($Link)
    $no = @($Link.Nodes | Where-Object { $_.Unasked -and $_.State -eq 'Up' } | ForEach-Object { "$($_.Name): $($_.Unasked)" })
    $unread = @($Link.Nodes | Where-Object { $_.Unasked -and $_.State -ne 'Up' } | ForEach-Object { "$($_.Name) is $($_.State)" })
    $do = 'The account must be an administrator of the node, and the node must answer under its full name with Kerberos: step 2 says what to check.'
    $good = "every node answered: $(@($Link.Nodes | ForEach-Object { $_.Name }) -join ', ')"
    return (Get-RightsNodeRow -Key 'Session' -No $no -Unread $unread -Good $good -Do $do)
}

# The signed-in account is an administrator of every node: the administrators' share of each opens.
function Get-RightsNodeAdminRow {
    param($Link)
    $no = @(); $unread = @()
    foreach ($node in @($Link.Nodes)) {
        if ($node.Unasked) { $unread += "$($node.Name) was not tested (it did not answer the wizard)"; continue }
        $open = $false
        try { $open = Test-NodeAdminShare -Fqdn "$($node.Fqdn)" } catch { $open = $false }
        if (-not $open) { $no += "the administrators' share of $($node.Name) does not open" }
    }
    $good = 'the administrators'' share of every node opens'
    return (Get-RightsNodeRow -Key 'NodeAdmin' -No $no -Unread $unread -Good $good -Do $script:RightsNodeGroupDo)
}

# Hyper-V on every node can be read by the signed-in account ($Running: Hyper-V runs on this server;
# without it the commands that read a node are not here yet).
function Get-RightsHyperVRow {
    param($Link, [bool]$Running)
    if (-not $Running) {
        $later = 'Step 1 brings them: check the rights again after it.'
        return (New-RightsRow -Key 'HyperV' -Result 'NOT KNOWN' -Found "Hyper-V's commands are not on this server yet" -Do $later)
    }
    $up = @($Link.Nodes | Where-Object { $_.State -eq 'Up' })
    $no = @($up | Where-Object { -not $_.Facts.Known } | ForEach-Object { "$($_.Name): $($_.Facts.Error)" })
    $unread = @($Link.Nodes | Where-Object { $_.State -ne 'Up' } | ForEach-Object { "$($_.Name) is $($_.State)" })
    $do = 'The account must be an administrator of the node (or in its group Hyper-V Administrators), and the node must answer on Windows Remote Management.'
    return (Get-RightsNodeRow -Key 'HyperV' -No $no -Unread $unread -Good 'Hyper-V was read on every node' -Do $do)
}

# The cluster's own access list, read with the cluster commands of this server. A function of its
# own so that the tests can stand in. Throws when it cannot be read.
function Get-ClusterAccessRows {
    param([string]$Address)
    return @(Get-ClusterAccess -Cluster $Address -ErrorAction Stop)
}

# The SID behind one row of the cluster's access list, or '' when its name cannot be resolved here.
function Get-RightsRowSid {
    param($Row)
    try {
        $name = New-Object System.Security.Principal.NTAccount("$($Row.IdentityReference)")
        return "$($name.Translate([System.Security.Principal.SecurityIdentifier]).Value)"
    }
    catch { return '' }
}

# The SIDs the cluster's access list may know the signed-in account by: its own and those of its
# groups. The built-in Administrators of that list are the administrators of the nodes, not of this
# server: they count only when the account is an administrator of every node ($NodeAdmin).
function Get-RightsAccountSids {
    param([bool]$NodeAdmin)
    $sids = @("$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)") + @(Get-MoveTokenSids)
    $sids = @($sids | Where-Object { $_ -ne 'S-1-5-32-544' })
    if ($NodeAdmin) { $sids += 'S-1-5-32-544' }
    return $sids
}

# What the cluster's access list gives the account: 'full', 'read' or 'none'. A row that denies wins.
function Get-RightsClusterLevel {
    param([object[]]$Rows, [string[]]$Sids)
    $mine = @($Rows | Where-Object { $Sids -contains (Get-RightsRowSid -Row $_) })
    if (@($mine | Where-Object { "$($_.AccessControlType)" -eq 'Deny' }).Count -gt 0) { return 'none' }
    if (@($mine | Where-Object { "$($_.ClusterRights)" -eq 'Full' }).Count -gt 0) { return 'full' }
    if ($mine.Count -gt 0) { return 'read' }
    return 'none'
}

# Full control of the cluster: step 5 takes a VM out of its cluster role and puts it back. Read from
# the cluster's own access list, which needs the cluster commands on this server (step 5 installs them).
# $NodeAdmin is the result of the row of the nodes' administrators. A list that gives full control to
# the Administrators group of the nodes gives it to the account on each node where it is in that
# group: when that row is not a PASS, this row follows it and says how the group is joined, not how
# the list is changed.
function Get-RightsClusterRow {
    param($Link, [string]$NodeAdmin)
    $do = "Have the cluster's administrator give the account full control of the cluster (Grant-ClusterAccess -Full)."
    if (-not (Test-ClusterTools)) {
        $later = 'the cluster commands are not on this server yet'
        return (New-RightsRow -Key 'Cluster' -Result 'NOT KNOWN' -Found $later -Do 'Step 5 installs them (task C.1): check the rights again after it.')
    }
    $node = @($Link.Nodes | Where-Object { $_.State -eq 'Up' -and -not $_.Unasked }) | Select-Object -First 1
    if (-not $node) { return (New-RightsRow -Key 'Cluster' -Result 'NOT KNOWN' -Found 'no node could be asked' -Do $do) }
    try { $rows = @(Get-ClusterAccessRows -Address "$($node.Fqdn)") }
    catch { return (New-RightsRow -Key 'Cluster' -Result 'NOT KNOWN' -Found "the cluster's access list could not be read" -Do $do) }
    $level = Get-RightsClusterLevel -Rows $rows -Sids @(Get-RightsAccountSids -NodeAdmin ($NodeAdmin -eq 'PASS'))
    if ($level -eq 'full') { return (New-RightsRow -Key 'Cluster' -Result 'PASS' -Found "the cluster's access list gives it full control") }
    if ($NodeAdmin -ne 'PASS' -and (Get-RightsClusterLevel -Rows $rows -Sids @(Get-RightsAccountSids -NodeAdmin $true)) -eq 'full') {
        $as = 'NOT KNOWN'
        if ($NodeAdmin -eq 'FAIL') { $as = 'FAIL' }
        return (New-RightsRow -Key 'Cluster' -Result $as -Found $script:RightsClusterByGroup -Do $script:RightsNodeGroupDo)
    }
    return (New-RightsRow -Key 'Cluster' -Result 'FAIL' -Found "the cluster's access list gives it: $level" -Do $do)
}

# The file path between the two sides, in the operator's name: only a real move proves it ("Prove
# the path" of step 5, after step 2). PASS when this server's record of the moves holds that proof
# for this cluster and the signed-in account made it. A proof that was made with another cluster says
# nothing about this one: NOT KNOWN, with both names. A proof that another account made, or one of an
# earlier version that names no account, proves nothing for this account: NOT KNOWN, with who made it.
function Get-RightsPathRow {
    param([string]$Cluster)
    $do = 'After step 2, choose step 5 and "Prove the path": the wizard makes a test VM in the cluster and moves it to this server.'
    $record = $null
    try { $record = Read-MoveRecord } catch { $record = $null }
    if (-not ($record -and $record.State -eq 'ok' -and $record.Proof)) {
        return (New-RightsRow -Key 'Path' -Result 'NOT KNOWN' -Found 'only the move of a test VM proves it, and none is on record' -Do $do)
    }
    $found = "proved by the move of a test VM on $($record.Proof.at)"
    if (-not (Test-MoveProof -Record $record -Cluster $Cluster)) {
        $not = 'and no cluster was read now'
        if ($Cluster) { $not = "not with $Cluster" }
        return (New-RightsRow -Key 'Path' -Result 'NOT KNOWN' -Found "$found with the cluster $($record.Proof.cluster), $not" -Do $do)
    }
    $by = "$($record.Proof.by)"
    if ($by -and [string]::Equals($by, (Get-CurrentAccount), [System.StringComparison]::OrdinalIgnoreCase)) {
        return (New-RightsRow -Key 'Path' -Result 'PASS' -Found "$found, by this account")
    }
    $who = 'the record does not say by which account'
    if ($by) { $who = "by $by, not by this account" }
    return (New-RightsRow -Key 'Path' -Result 'NOT KNOWN' -Found "$found, $who" -Do $do)
}
