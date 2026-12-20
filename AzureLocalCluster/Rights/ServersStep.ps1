# Task 7.6 for real: the rights of the account on the servers. It asks which cluster is the old one, keeps that
# answer in the parameters file, and reads whether the account in Active Directory of the person who does the work
# is an administrator of this server and of every node of the old cluster, and may manage the cluster: pausing a
# node and taking the cluster down are the work of an administrator of it. An account counts as an administrator
# when it is in the group Administrators of the server itself, or through one of its groups of the directory. It
# changes nothing. A right that is not held does not stop the step: the row then reads GAPS, and the line says who
# gives it. What cannot be read is no failure of the task either: an account that the directory does not have, a
# cluster that was not chosen or that refuses the account at this console, a node that does not answer. Each leaves
# its lines NOT CHECKED with the reason, never OK and never MISSING, and the step reads on.

$script:ServersTexts = [ordered]@{ 'SV-1' = 'The account is an administrator of this server'
    'SV-2' = 'The account is an administrator of every node of the old cluster'
    'SV-3' = 'The account may manage the old cluster' }

# The task, from its texts in the data file. Its question is its own: it asks no yes before it.
function New-ChapterTwoRealStep7x6 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Servers = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-ServersStepLeftOut }
    $step.Action = { param($c, $s) Invoke-ServersStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it asks which cluster is the old one, looks the account up with the
# commands for Active Directory, and reads the account that task 7.2 wrote.
function Get-ServersStepLeftOut {
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the old cluster is chosen at the console of the server' }
    $tool = @(Get-ChapterTwoToolState | Where-Object { $_.Tool.Name -eq 'RSAT-AD-PowerShell' -and $_.State -ne 'there' })
    if ($tool.Count -gt 0) { return 'a tool for it is not on this server (RSAT-AD-PowerShell): task 7.1 installs it' }
    if ("$((Read-ChapterTwoParameters).who.worker.directoryAccount)") { return '' }
    return 'task 7.2 has not said yet who does the work: it writes the account whose rights are read here'
}

# One line with its result.
function Get-ServersLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:ServersTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# The first line of what a read said when it failed.
function Get-ServersWhy {
    param($Problem)
    return (("$($Problem.Exception.Message)" -split "`r?`n")[0]).Trim()
}

# What gives a right on the servers that is missing: task 8.7 of step 8, for the account of another person. When one
# account gives the rights and does the work, step 8 makes it an administrator nowhere: task 8.7 is then left out.
function Get-ServersGiver {
    param([string]$What = 'it')
    if ("$((Read-ChapterTwoParameters).who.answeredBy)" -ne 'both') { return "Step 8 gives $What (task 8.7)." }
    return "An administrator of the servers gives $($What): for one account that gives the rights and does the work, step 8 gives none here."
}

# The account whose rights are read: @{ Name; Sids; Problem; Do }. Sids: the identifiers under which every server
# knows it. An account that the directory does not have, or a directory that does not answer, is kept with its
# reason in Problem: nothing can be said of its rights then.
function Get-ServersAccount {
    param([string]$Account)
    $who = @{ Name = $Account; Sids = @(); Problem = ''; Do = 'Read it again; if it stays so, send the log.' }
    try {
        $user = Get-ChapterTwoDirectoryUser -SignIn $Account
        if ($user) { $who.Sids = @(Get-ChapterTwoAccountSids -Sid "$($user.Sid)") }
        else { $who.Problem = "Active Directory has no account $Account"; $who.Do = 'Task 7.2 names the account again.' }
    }
    catch { $who.Problem = "the account could not be looked up in Active Directory: $(Get-ServersWhy $_)" }
    return $who
}

# The old cluster, chosen and read through one of its nodes: @{ Found; Problem }. A cluster that was not chosen, or
# that could not be read (its node does not answer, or refuses the account at this console), is kept with its
# reason in Problem. The name of the cluster and the node it was read through are written to the parameters file
# once the node has named the cluster, for the task that gives these rights (8.7).
function Read-ServersCluster {
    $ask = @{ Question = 'Which cluster is the old cluster, whose nodes are read?'; Ask = 'The name of the old cluster' }
    try { $found = Get-DrainClusterOfChoice @ask }
    catch { return @{ Found = $null; Problem = "the old cluster was not read: $(Get-ServersWhy $_)" } }
    Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = "$($found.Cluster.Name)"; node = "$($found.Via)" } })
    return @{ Found = $found; Problem = '' }
}

# What was read for the lines: who is an administrator of this server and of each node that is up, and who may
# manage the cluster. A read that fails is kept with its reason: in Problems by the name of the server ('' is this
# server), in NoAccess for the access list of the cluster, in NoCluster when the cluster itself was not read.
function Get-ServersFacts {
    param($Who, $Old)
    $facts = @{ Account = "$($Who.Name)"; Sids = @($Who.Sids); Cluster = $null; Via = ''; Admins = @{}; Problems = @{}; Access = @()
        NoAccess = ''; NoCluster = "$($Old.Problem)" }
    try { $facts.Admins[''] = @((Get-ChapterTwoServerAdmins).Sids) } catch { $facts.Problems[''] = Get-ServersWhy $_ }
    if (-not $Old.Found) { return $facts }
    $facts.Cluster = $Old.Found.Cluster
    $facts.Via = "$($Old.Found.Via)"
    foreach ($node in @($facts.Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' })) {
        try { $facts.Admins["$($node.Name)"] = @((Get-ChapterTwoServerAdmins -Server "$($node.Name)").Sids) }
        catch { $facts.Problems["$($node.Name)"] = Get-ServersWhy $_ }
    }
    try { $facts.Access = @(Get-ChapterTwoClusterAccess -Node $facts.Via) } catch { $facts.NoAccess = Get-ServersWhy $_ }
    return $facts
}

# True when the account, or one of its groups, is in the list of the administrators of a server.
function Test-ServersAdmin {
    param($Facts, [string]$Server)
    return (@($Facts.Admins[$Server] | Where-Object { @($Facts.Sids) -contains "$_" }).Count -gt 0)
}

# SV-1: this server.
function Get-ServersHereLine {
    param($Facts)
    $unread = "the group Administrators of this server could not be read: $($Facts.Problems[''])"
    if ($Facts.Problems.ContainsKey('')) { return (Get-ServersLine -Id 'SV-1' -Result 'NOT CHECKED' -Found $unread -Do 'Read it again.') }
    $is = "$($Facts.Account) is an administrator of $env:COMPUTERNAME"
    if (Test-ServersAdmin -Facts $Facts -Server '') { return (Get-ServersLine -Id 'SV-1' -Result 'OK' -Found $is) }
    $not = "$($Facts.Account) is not in the group Administrators of $env:COMPUTERNAME"
    return (Get-ServersLine -Id 'SV-1' -Result 'MISSING' -Found $not -Do (Get-ServersGiver))
}

# A line about the old cluster when the cluster itself was not read: NOT CHECKED with the reason.
function Get-ServersUnreadLine {
    param($Facts, [string]$Id)
    $again = 'Run the task again and choose the old cluster, signed in as an administrator of its nodes.'
    return (Get-ServersLine -Id $Id -Result 'NOT CHECKED' -Found "$($Facts.NoCluster)" -Do $again)
}

# SV-2: every node of the old cluster. A node that is down, or that could not be read, leaves the line NOT CHECKED.
function Get-ServersNodesLine {
    param($Facts)
    if ($Facts.NoCluster) { return (Get-ServersUnreadLine -Facts $Facts -Id 'SV-2') }
    $nodes = @($Facts.Cluster.Nodes | ForEach-Object { "$($_.Name)" })
    $not = @($nodes | Where-Object { $Facts.Admins.ContainsKey($_) -and -not (Test-ServersAdmin -Facts $Facts -Server $_) })
    $open = @($nodes | Where-Object { -not $Facts.Admins.ContainsKey($_) } | ForEach-Object {
            if ($Facts.Problems.ContainsKey($_)) { "$_ ($($Facts.Problems[$_]))" } else { "$_ (it is down)" }
        })
    $none = "$($Facts.Account) is no administrator of $($not -join ', ')"
    if ($not.Count -gt 0) { return (Get-ServersLine -Id 'SV-2' -Result 'MISSING' -Found $none -Do (Get-ServersGiver)) }
    $again = 'Read it again when every node answers.'
    if ($open.Count -gt 0) { return (Get-ServersLine -Id 'SV-2' -Result 'NOT CHECKED' -Found "not read: $($open -join '; ')" -Do $again) }
    $all = "$($Facts.Account) is an administrator of $($nodes.Count) of $($nodes.Count) node(s): $($nodes -join ', ')"
    return (Get-ServersLine -Id 'SV-2' -Result 'OK' -Found $all)
}

# SV-3: full control of the cluster, by an entry of its access list for the account or for one of its groups of
# the directory. An entry that refuses the account is said first. Without an entry of its own the account can still
# have it as an administrator of a node (Get-ServersGroupLine).
function Get-ServersClusterLine {
    param($Facts)
    if ($Facts.NoCluster) { return (Get-ServersUnreadLine -Facts $Facts -Id 'SV-3') }
    $name = "$($Facts.Cluster.Name)"
    $unread = "who may manage $name could not be read: $($Facts.NoAccess)"
    if ($Facts.NoAccess) { return (Get-ServersLine -Id 'SV-3' -Result 'NOT CHECKED' -Found $unread -Do 'Read it again.') }
    $mine = @($Facts.Access | Where-Object { "$($_.Sid)" -and @($Facts.Sids) -contains "$($_.Sid)" })
    $refused = @($mine | Where-Object { "$($_.Type)" -eq 'Deny' } | ForEach-Object { "$($_.Name)" })
    $ask = "An administrator of $name takes that entry away first."
    $deny = "$name refuses the account by an entry for $($refused -join ', ')"
    if ($refused.Count -gt 0) { return (Get-ServersLine -Id 'SV-3' -Result 'MISSING' -Found $deny -Do $ask) }
    $full = @($mine | Where-Object { "$($_.Rights)" -eq 'Full' -and "$($_.Type)" -eq 'Allow' } | ForEach-Object { "$($_.Name)" })
    if ($full.Count -gt 0) { return (Get-ServersLine -Id 'SV-3' -Result 'OK' -Found "full control of $name, by the entry for $($full[0])") }
    return (Get-ServersGroupLine -Facts $Facts)
}

# SV-3 through the administrators of the nodes. A cluster gives the group Administrators of its nodes full control:
# that entry (S-1-5-32-544) names a group that every computer has, with other members on each, so it is never
# matched with the groups of the account. It counts only when the account was read as an administrator of a node
# of this cluster: the line names that node. When no node that was read has the account, and a node was not read,
# nothing is known: NOT CHECKED, never MISSING.
function Get-ServersGroupLine {
    param($Facts)
    $name = "$($Facts.Cluster.Name)"
    $no = "no entry of $name gives $($Facts.Account) full control"
    $group = @($Facts.Access | Where-Object { "$($_.Sid)" -eq 'S-1-5-32-544' -and "$($_.Rights)" -eq 'Full' -and "$($_.Type)" -eq 'Allow' })
    if ($group.Count -eq 0) { return (Get-ServersLine -Id 'SV-3' -Result 'MISSING' -Found $no -Do (Get-ServersGiver)) }
    $nodes = @($Facts.Cluster.Nodes | ForEach-Object { "$($_.Name)" })
    $admin = @($nodes | Where-Object { $Facts.Admins.ContainsKey($_) -and (Test-ServersAdmin -Facts $Facts -Server $_) })
    $through = "full control of $name, as an administrator of its node $($admin[0])"
    if ($admin.Count -gt 0) { return (Get-ServersLine -Id 'SV-3' -Result 'OK' -Found $through) }
    $open = @($nodes | Where-Object { -not $Facts.Admins.ContainsKey($_) })
    $guess = "$name gives the administrators of its nodes full control, and the group Administrators of $($open -join ', ') was not read"
    $again = 'Read it again when every node answers.'
    if ($open.Count -gt 0) { return (Get-ServersLine -Id 'SV-3' -Result 'NOT CHECKED' -Found $guess -Do $again) }
    return (Get-ServersLine -Id 'SV-3' -Result 'MISSING' -Found $no -Do (Get-ServersGiver))
}

# Every line of the task. Without the account in the directory nothing can be said: every line is NOT CHECKED
# with the reason, and no server is read.
function Get-ServersLines {
    param($Who, $Facts)
    if ($Who.Problem) {
        return @($script:ServersTexts.Keys | ForEach-Object { Get-ServersLine -Id $_ -Result 'NOT CHECKED' -Found "$($Who.Problem)" -Do "$($Who.Do)" })
    }
    Get-ServersHereLine -Facts $Facts
    Get-ServersNodesLine -Facts $Facts
    Get-ServersClusterLine -Facts $Facts
}

# What the page says over the lines of this task.
function Get-ServersNote {
    param($Who, $Facts)
    if ($Who.Problem) { return "The rights of $($Who.Name) on the servers were not read: $($Who.Problem)." }
    $give = Get-ServersGiver -What 'what is missing'
    if ($Facts.NoCluster) { return "The rights of $($Who.Name) on this server. The old cluster was not read. $give" }
    return "The rights of $($Who.Name) on this server and on the nodes of $($Facts.Cluster.Name). $give"
}

# The work of the task: the account, the old cluster, the reads, the lines. The account is looked up before the
# question: for an account that the directory does not have, nothing is asked, read or written.
function Invoke-ServersStep {
    param($Ctx, $Step)
    Assert-ChapterTwoParametersWritable
    $who = Get-ServersAccount -Account "$((Read-ChapterTwoParameters).who.worker.directoryAccount)"
    $facts = $null
    if (-not $who.Problem) {
        $old = Read-ServersCluster
        $where = 'on this server only (the old cluster was not read)'
        if ($old.Found) { $where = "on this server and on the nodes of $($old.Found.Cluster.Name)" }
        Write-Line 'INFO' "The rights of $($who.Name) are read: $where."
        $facts = Get-ServersFacts -Who $who -Old $old
    }
    $Step.Data.Servers = $facts
    $Ctx.Servers = $facts
    $Step.Data.Lines = @(Get-ServersLines -Who $who -Facts $facts)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Add-ResultPart -Ctx $Ctx -Key 'servers' -Lines $Step.Data.Lines -Note (Get-ServersNote -Who $who -Facts $facts)
}
