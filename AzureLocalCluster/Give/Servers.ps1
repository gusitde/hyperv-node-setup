# Task 8.7 for real: administrator on the servers. It makes the account in Active Directory of the person who does the
# work a member of the group Administrators of this server and of each node of the old cluster that task 7.6 named,
# where it is not one yet, and gives it full control of that cluster when no entry of the cluster gives it that:
# pausing a node, taking it out and taking the cluster down are the work of an administrator of the cluster and of its
# nodes. A cluster gives the administrators of its nodes full control unless that entry was taken away: then the
# account gets no entry of its own. The rights are read first, as task 7.6 reads them, and only what is missing is
# given; the head of the task lists it, server by server. The sign-in name of the account is typed to do it. Each
# change is noted in the record at once. Then every right is read back from the servers and the cluster themselves.

# The task, from its texts in the data file. Its question, its word and its command are set when it is prepared.
function New-ChapterTwoRealStep8x7 {
    param($Data)
    $own = @{ Reads = "$($Data.Reads)"; Plan = @(); Given = @(); Lines = @(); Account = '' }
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Risk = @($Data.Risk); Changes = 'server'; Ask = 'Give the rights that are missing?'; Command = "$($Data.Command)"; Data = $own; Again = $true }
    $step.Ready = { param($c, $s) Set-GiveServersPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-GiveServersStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveServersStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it gives with the accounts of task 8.1 of this run, to another account
# than the one that gives, on the old cluster that task 7.6 named.
function Get-GiveServersLeftOut {
    param($Ctx)
    if (-not $Ctx.Give) { return 'task 8.1 did not run this time: it signs in to Azure and reads the two accounts' }
    if ($Ctx.Give.Both) { return 'one account gives the rights and does the work: this step makes that account an administrator nowhere' }
    if ("$((Read-ChapterTwoParameters).oldCluster.name)") { return '' }
    return 'task 7.6 has not named the old cluster yet: it asks which cluster is the old one'
}

# The old cluster that task 7.6 named, read again through the node that it was read through: @{ Found; Problem }, as
# task 7.6 keeps it. The node must still be a node of that cluster: the work frees a node of the old cluster and
# builds the new cluster on it, so a node that answers as another cluster is never taken for the old one.
function Read-GiveServersCluster {
    $old = (Read-ChapterTwoParameters).oldCluster
    try { $cluster = Get-ChapterTwoDrainCluster -Node "$($old.node)" }
    catch { return @{ Found = $null; Problem = "the old cluster $($old.name) was not read: $(Get-ServersWhy $_)" } }
    $other = "$($old.node) is a node of the cluster $($cluster.Name) now, not of $($old.name): task 7.6 names the old cluster again"
    if ("$($cluster.Name)" -ne ("$($old.name)" -split '\.')[0]) { return @{ Found = $null; Problem = $other } }
    return @{ Found = @{ Cluster = $cluster; Via = "$($old.node)" }; Problem = '' }
}

# What the rights of the account read now, as task 7.6 reads them: @{ Name; Who; Facts; Lines }. Facts is $null when
# the account could not be looked up in the directory.
function Read-GiveServers {
    param($Give)
    $who = Get-ServersAccount -Account "$($Give.Worker.Directory.Name)"
    $facts = $null
    if (-not $who.Problem) { $facts = Get-ServersFacts -Who $who -Old (Read-GiveServersCluster) }
    return @{ Name = "$($who.Name)"; Who = $who; Facts = $facts; Lines = @(Get-ServersLines -Who $who -Facts $facts) }
}

# What could not be read, in a few words, or '': the account, the cluster, each server that did not answer (a node
# that is down cannot be read either), the access list of the cluster.
function Get-GiveServersUnread {
    param($Who, $Facts)
    if ($Who.Problem) { return "$($Who.Problem)" }
    if ($Facts.NoCluster) { return "$($Facts.NoCluster)" }
    $open = @()
    foreach ($server in @(@('') + @($Facts.Cluster.Nodes | ForEach-Object { "$($_.Name)" }))) {
        if ($Facts.Admins.ContainsKey($server)) { continue }
        $why = 'it is down'
        if ($Facts.Problems.ContainsKey($server)) { $why = "$($Facts.Problems[$server])" }
        $name = $server
        if (-not $name) { $name = "$env:COMPUTERNAME" }
        $open += "$name ($why)"
    }
    if ($open.Count -gt 0) { return "not read: $($open -join '; ')" }
    if ($Facts.NoAccess) { return "who may manage $($Facts.Cluster.Name) could not be read: $($Facts.NoAccess)" }
    return ''
}

# The same read, for a task that gives by it: throws when a right could not be read, or when the cluster refuses the
# account by an entry: this task gives, it takes no entry away.
function Read-GiveServersWhole {
    param($Give)
    $read = Read-GiveServers -Give $Give
    $unread = Get-GiveServersUnread -Who $read.Who -Facts $read.Facts
    if ($unread) { throw "the rights of $($read.Name) on the servers could not be read ($unread)" }
    $sids = @($read.Facts.Sids)
    $deny = @($read.Facts.Access | Where-Object { "$($_.Type)" -eq 'Deny' -and "$($_.Sid)" -and $sids -contains "$($_.Sid)" })
    $name = "$($read.Facts.Cluster.Name)"
    if ($deny.Count -gt 0) { throw "$name refuses the account by an entry for $($deny[0].Name): an administrator of $name takes it away first" }
    return $read
}

# True when an entry of the access list of the cluster allows full control to the account, to one of its groups, or
# to the administrators of the nodes, which the account is once this task has made it one.
function Test-GiveServersFull {
    param($Facts)
    $full = @($Facts.Access | Where-Object { "$($_.Rights)" -eq 'Full' -and "$($_.Type)" -eq 'Allow' })
    return (@($full | Where-Object { "$($_.Sid)" -eq 'S-1-5-32-544' -or ("$($_.Sid)" -and @($Facts.Sids) -contains "$($_.Sid)") }).Count -gt 0)
}

# What is missing, as the changes that give it: each @{ Key; Kind (member or cluster); On (the server that is
# changed or asked: '' is this server); Name (the server or the cluster) }.
function Get-GiveServersPlan {
    param($Facts)
    $plan = @()
    if (-not (Test-ServersAdmin -Facts $Facts -Server '')) { $plan += @{ Key = 'member:'; Kind = 'member'; On = ''; Name = "$env:COMPUTERNAME" } }
    foreach ($node in @($Facts.Cluster.Nodes | ForEach-Object { "$($_.Name)" })) {
        if (-not (Test-ServersAdmin -Facts $Facts -Server $node)) {
            $plan += @{ Key = "member:$node"; Kind = 'member'; On = $node; Name = $node; Cluster = "$($Facts.Cluster.Name)" }
        }
    }
    $cluster = "$($Facts.Cluster.Name)"
    if (-not (Test-GiveServersFull -Facts $Facts)) { $plan += @{ Key = "cluster:$cluster"; Kind = 'cluster'; On = "$($Facts.Via)"; Name = $cluster } }
    return $plan
}

# One change in words: for the list in the head, the line after it is made, and the reason when it fails.
function Get-GiveServersText {
    param($Item)
    if ($Item.Kind -eq 'cluster') { return "full control of the cluster $($Item.Name), by an entry of its own" }
    if (-not $Item.On) { return "member of the group Administrators of $($Item.Name), this server" }
    return "member of the group Administrators of $($Item.Name), a node of the old cluster $($Item.Cluster)"
}

# The changes to make, for the head of the task: one line each; then what is not given.
function Get-GiveServersList {
    param([object[]]$Plan, [string]$Account)
    $lines = @("To give now, to $Account, and nothing else:")
    foreach ($item in @($Plan)) { $lines += @(Split-ChapterTwoText -Text "- $(Get-GiveServersText -Item $item)." -Width 88) }
    $not = 'Not given: a membership of any other group, and a right on any other server or cluster.'
    return @($lines) + @(Split-ChapterTwoText -Text $not -Width 88)
}

# The command line of the task, for its head: the two commands, each with the account.
function Get-GiveServersCommand {
    param([object[]]$Plan, [string]$Account)
    $parts = @()
    if (@($Plan | Where-Object { $_.Kind -eq 'member' }).Count -gt 0) { $parts += "Add-LocalGroupMember -SID S-1-5-32-544 -Member (the SID of $Account)" }
    if (@($Plan | Where-Object { $_.Kind -eq 'cluster' }).Count -gt 0) { $parts += "Grant-ClusterAccess -User $Account -Full" }
    $command = $parts -join '; '
    if ($command.Length -gt 89) { $command = ($parts | ForEach-Object { ($_ -split ' ')[0] }) -join ' and ' }
    return $command
}

# Prepares the task from what the account holds now, before its head is shown. With nothing to give the task changes
# nothing and asks nothing. Returns why it is left out, or ''.
function Set-GiveServersPlan {
    param($Ctx, $Step)
    $leftOut = Get-GiveServersLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $read = Read-GiveServersWhole -Give $Ctx.Give
    $plan = @(Get-GiveServersPlan -Facts $read.Facts)
    $Step.Data.Plan = $plan
    if ($plan.Count -eq 0) {
        $Step.Changes = ''; $Step.Marks = @(); $Step.Command = '(nothing to give)'
        $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text "Now: $($read.Name) holds every right of the list. Nothing to give." -Width 88)
        return ''
    }
    $account = Get-ChapterTwoAccountName -Sid "$($Ctx.Give.Worker.Directory.Sid)"
    $Step.Data.Account = $account
    $Step.Ask = Get-GiveServersAsk -Plan $plan -Cluster "$($read.Facts.Cluster.Name)" -Name "$($read.Name)"
    $Step.Word = "$($read.Name)"
    $Step.Hint = "the account's sign-in name"
    $Step.Command = Get-GiveServersCommand -Plan $plan -Account $account
    $Step.What = @($Step.What) + @(Get-GiveServersList -Plan $plan -Account $account)
    Set-GiveServersMarks -Step $Step -Plan $plan
    return ''
}

# The question of the task: it names where the rights are given, on this server, on the old cluster, or on both.
function Get-GiveServersAsk {
    param([object[]]$Plan, [string]$Cluster, [string]$Name)
    $where = @()
    if (@($Plan | Where-Object { -not $_.On }).Count -gt 0) { $where += 'this server' }
    if (@($Plan | Where-Object { $_.On }).Count -gt 0) { $where += "the old cluster $Cluster" }
    return "Give these $(@($Plan).Count) right(s) on $($where -join ' and ') to ${Name}?"
}

# The marks of the head, from what the plan changes: this server, the nodes of the old cluster (and its access list).
# Changes stays set whenever there is something to give, since the flow asks only a task that changes something: with
# the nodes alone it is 'oldcluster', which has no mark of its own, and the mark of the nodes says what is changed.
function Set-GiveServersMarks {
    param($Step, [object[]]$Plan)
    $Step.Changes = 'oldcluster'
    $Step.Marks = @()
    if (@($Plan | Where-Object { -not $_.On }).Count -gt 0) { $Step.Changes = 'server' }
    if (@($Plan | Where-Object { $_.On }).Count -gt 0) { $Step.Marks = @("CHANGES THE OLD CLUSTER'S NODES") }
}

# Makes one change and notes it in the record at once. Throws, with the change and the reason that the server gave,
# when it refuses.
function Add-GiveServersRight {
    param($Give, $Item, [string]$Account)
    try {
        if ($Item.Kind -eq 'cluster') { Grant-ChapterTwoClusterFull -Node "$($Item.On)" -Account $Account }
        else { Add-ChapterTwoServerAdmin -Server "$($Item.On)" -Sid "$($Give.Worker.Directory.Sid)" }
    }
    catch { throw "'$(Get-GiveServersText -Item $Item)' was not given: $(Get-ServersWhy $_)" }
    $note = @{ What = 'server right'; Name = 'member of the group Administrators'; Where = "$($Item.Name)"; To = $Account; Id = 'S-1-5-32-544' }
    if ($Item.Kind -eq 'cluster') { $note.Name = 'full control of the cluster'; $note.Id = 'Grant-ClusterAccess -Full' }
    try { Add-ChapterTwoGiven @note -By "$($Give.Administrator.DirectoryAccount)" }
    catch {
        $why = Get-ServersWhy $_
        throw "'$(Get-GiveServersText -Item $Item)' was given, and the record could not be written ($why): note it in HyperV-Node.rights-given.json by hand"
    }
    Write-Line 'OK' "given: $(Get-GiveServersText -Item $Item)"
}

# The work of the task. The rights are read once more right before the giving, so that a second try gives only what
# is still missing, and never more than the question named.
function Invoke-GiveServersStep {
    param($Ctx, $Step)
    if (@($Step.Data.Plan).Count -eq 0) { return }
    Assert-ChapterTwoGivenWritable
    $now = @(Get-GiveServersPlan -Facts (Read-GiveServersWhole -Give $Ctx.Give).Facts | ForEach-Object { "$($_.Key)" })
    foreach ($item in @($Step.Data.Plan | Where-Object { $now -contains "$($_.Key)" })) {
        Add-GiveServersRight -Give $Ctx.Give -Item $item -Account "$($Step.Data.Account)"
        $Step.Data.Given = @($Step.Data.Given) + @("$($item.Key)")
    }
}

# Reads the task back: every right of the list reads as held, from the servers and the cluster themselves.
function Test-GiveServersStep {
    param($Ctx, $Step)
    $lines = @((Read-GiveServers -Give $Ctx.Give).Lines)
    $Step.Data.Lines = $lines
    Write-ChapterTwoLines -Lines $lines
    $text = Get-ChapterTwoLinesText -Lines $lines
    if (@($lines | Where-Object { $_.Result -ne 'OK' }).Count -gt 0) {
        return (New-StepCheck -Ok $false -Bad "after the giving, not every right reads as held: $text")
    }
    $did = "$(@($Step.Data.Given).Count) right(s) given"
    if (@($Step.Data.Plan).Count -eq 0) { $did = 'nothing to give' }
    return (New-StepCheck -Ok $true -Good "$did; all are held: $text")
}

# Adds an account, by its security identifier, to the group Administrators of a server: of this server when no server
# is named, else through a remote session. The group is named by its own identifier (S-1-5-32-544), whatever it is
# called in the language of that Windows. With the access list of a cluster below, the one place of chapter 2 that
# changes who administers a server. Throws when the server refuses.
$script:ServerAdminAddScript = {
    param([string]$Sid)
    Add-LocalGroupMember -SID 'S-1-5-32-544' -Member $Sid -ErrorAction Stop
}
function Add-ChapterTwoServerAdmin {
    param([string]$Server = '', [string]$Sid)
    if (-not $Server) { & $script:ServerAdminAddScript -Sid $Sid; return }
    $null = Invoke-ChapterTwoOnServer -Server $Server -Script $script:ServerAdminAddScript -Arguments @($Sid) 3>$null 4>$null
}

# Gives an account full control of a cluster: one entry in the access list of the cluster, made on one of its nodes.
# Throws when the cluster refuses.
$script:ClusterFullScript = {
    param([string]$Account)
    $null = Grant-ClusterAccess -User $Account -Full -ErrorAction Stop
}
function Grant-ChapterTwoClusterFull {
    param([string]$Node, [string]$Account)
    $null = Invoke-ChapterTwoOnServer -Server $Node -Script $script:ClusterFullScript -Arguments @($Account) 3>$null 4>$null
}
