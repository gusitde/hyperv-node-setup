# Task 7.6 for real: the rights of the account on the servers. It asks which cluster is the old one, keeps that
# answer in the parameters file, and reads whether the account in Active Directory of the person who does the work
# is an administrator of this server and of every node of the old cluster, and may manage the cluster: pausing a
# node and taking the cluster down are the work of an administrator of it. An account counts as an administrator
# when it is in the group Administrators of the server itself, or through one of its groups. It changes nothing: step
# 8 gives what is missing (task 8.7). A right that is not held does not stop the step: the row then reads GAPS. A
# server that cannot be read is NOT CHECKED, never OK.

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

# Why the task is left out this time, or '': it reads the account that task 7.2 wrote, and asks which cluster is
# the old one.
function Get-ServersStepLeftOut {
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the old cluster is chosen at the console of the server' }
    if ("$((Read-ChapterTwoParameters).who.worker.directoryAccount)") { return '' }
    return 'task 7.2 has not said yet who does the work: it writes the account whose rights are read here'
}

# One line with its result.
function Get-ServersLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:ServersTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# What was read for the lines: the account with its identifiers, the old cluster and its nodes, who is an
# administrator of each server, and who may manage the cluster. A read that fails is kept with its reason.
function Get-ServersFacts {
    param([string]$Account, $Cluster, [string]$Via)
    $facts = @{ Account = $Account; Sids = @(); Cluster = $Cluster; Via = $Via; Admins = @{}; Problems = @{}; Access = $null }
    $user = Get-ChapterTwoDirectoryUser -SignIn $Account
    if (-not $user) { throw "Active Directory has no account $($Account): task 7.2 names the account again" }
    $facts.Sids = @(Get-ChapterTwoAccountSids -Sid "$($user.Sid)")
    $why = { param($problem) (("$($problem.Exception.Message)" -split "`r?`n")[0]).Trim() }
    try { $facts.Admins[''] = @((Get-ChapterTwoServerAdmins).Sids) } catch { $facts.Problems[''] = & $why $_ }
    foreach ($node in @($Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' })) {
        try { $facts.Admins["$($node.Name)"] = @((Get-ChapterTwoServerAdmins -Server "$($node.Name)").Sids) }
        catch { $facts.Problems["$($node.Name)"] = & $why $_ }
    }
    try { $facts.Access = @(Get-ChapterTwoClusterAccess -Node $Via) } catch { $facts.Problems['access'] = & $why $_ }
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
    $give = 'Step 8 gives it (task 8.7).'
    $unread = "the group Administrators of this server could not be read: $($Facts.Problems[''])"
    if ($Facts.Problems.ContainsKey('')) { return (Get-ServersLine -Id 'SV-1' -Result 'NOT CHECKED' -Found $unread -Do 'Read it again.') }
    $is = "$($Facts.Account) is an administrator of $env:COMPUTERNAME"
    if (Test-ServersAdmin -Facts $Facts -Server '') { return (Get-ServersLine -Id 'SV-1' -Result 'OK' -Found $is) }
    return (Get-ServersLine -Id 'SV-1' -Result 'MISSING' -Found "$($Facts.Account) is not in the group Administrators of $env:COMPUTERNAME" -Do $give)
}

# SV-2: every node of the old cluster. A node that is down, or that could not be read, leaves the line NOT CHECKED.
function Get-ServersNodesLine {
    param($Facts)
    $nodes = @($Facts.Cluster.Nodes | ForEach-Object { "$($_.Name)" })
    $not = @($nodes | Where-Object { $Facts.Admins.ContainsKey($_) -and -not (Test-ServersAdmin -Facts $Facts -Server $_) })
    $open = @($nodes | Where-Object { -not $Facts.Admins.ContainsKey($_) } | ForEach-Object {
            if ($Facts.Problems.ContainsKey($_)) { "$_ ($($Facts.Problems[$_]))" } else { "$_ (it is down)" }
        })
    $give = 'Step 8 gives it (task 8.7).'
    $none = "$($Facts.Account) is no administrator of $($not -join ', ')"
    if ($not.Count -gt 0) { return (Get-ServersLine -Id 'SV-2' -Result 'MISSING' -Found $none -Do $give) }
    $again = 'Read it again when every node answers.'
    if ($open.Count -gt 0) { return (Get-ServersLine -Id 'SV-2' -Result 'NOT CHECKED' -Found "not read: $($open -join '; ')" -Do $again) }
    $all = "$($Facts.Account) is an administrator of $($nodes.Count) of $($nodes.Count) node(s): $($nodes -join ', ')"
    return (Get-ServersLine -Id 'SV-2' -Result 'OK' -Found $all)
}

# SV-3: full control of the cluster, for the account, for one of its groups, or for the administrators of its nodes
# when the account is one of them. An entry that refuses the account is said first.
function Get-ServersClusterLine {
    param($Facts)
    $name = "$($Facts.Cluster.Name)"
    $unread = "who may manage $name could not be read: $($Facts.Problems['access'])"
    if ($Facts.Problems.ContainsKey('access')) { return (Get-ServersLine -Id 'SV-3' -Result 'NOT CHECKED' -Found $unread -Do 'Read it again.') }
    $mine = @($Facts.Access | Where-Object { "$($_.Sid)" -and @($Facts.Sids) -contains "$($_.Sid)" })
    $refused = @($mine | Where-Object { "$($_.Type)" -eq 'Deny' } | ForEach-Object { "$($_.Name)" })
    $ask = "An administrator of $name takes that entry away first."
    $deny = "$name refuses the account by an entry for $($refused -join ', ')"
    if ($refused.Count -gt 0) { return (Get-ServersLine -Id 'SV-3' -Result 'MISSING' -Found $deny -Do $ask) }
    $full = @($mine | Where-Object { "$($_.Rights)" -eq 'Full' -and "$($_.Type)" -eq 'Allow' } | ForEach-Object { "$($_.Name)" })
    if ($full.Count -gt 0) { return (Get-ServersLine -Id 'SV-3' -Result 'OK' -Found "full control of $name, by the entry for $($full[0])") }
    $group = @($Facts.Access | Where-Object { "$($_.Sid)" -eq 'S-1-5-32-544' -and "$($_.Rights)" -eq 'Full' -and "$($_.Type)" -eq 'Allow' })
    $through = "full control of $name, as an administrator of its node $($Facts.Via)"
    $admin = ($group.Count -gt 0 -and (Test-ServersAdmin -Facts $Facts -Server "$($Facts.Via)"))
    if ($admin) { return (Get-ServersLine -Id 'SV-3' -Result 'OK' -Found $through) }
    $no = "no entry of $name gives $($Facts.Account) full control"
    return (Get-ServersLine -Id 'SV-3' -Result 'MISSING' -Found $no -Do 'Step 8 gives it (task 8.7).')
}

# Every line of the task.
function Get-ServersLines {
    param($Facts)
    Get-ServersHereLine -Facts $Facts
    Get-ServersNodesLine -Facts $Facts
    Get-ServersClusterLine -Facts $Facts
}

# The work of the task: the old cluster, the reads, the lines. The name of the old cluster and the node it was
# read through are kept in the parameters file, for the task that gives these rights (8.7).
function Invoke-ServersStep {
    param($Ctx, $Step)
    Assert-ChapterTwoParametersWritable
    $account = "$((Read-ChapterTwoParameters).who.worker.directoryAccount)"
    $found = Get-DrainClusterOfChoice -Question 'Which cluster is the old cluster, whose nodes are read?' -Ask 'The name of the old cluster'
    Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = "$($found.Cluster.Name)"; node = "$($found.Via)" } })
    Write-Line 'INFO' "The rights of $account are read: on this server and on the nodes of $($found.Cluster.Name)."
    $Step.Data.Servers = Get-ServersFacts -Account $account -Cluster $found.Cluster -Via "$($found.Via)"
    $Step.Data.Lines = @(Get-ServersLines -Facts $Step.Data.Servers)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    $Ctx.Servers = $Step.Data.Servers
    $note = "The rights of $account on this server and on the nodes of $($found.Cluster.Name). Step 8 gives what is missing (task 8.7)."
    Add-ResultPart -Ctx $Ctx -Key 'servers' -Lines $Step.Data.Lines -Note $note
}
