# Step 12 for real: hand over the paused node. Microsoft takes no node out of an Azure Local system, so the node that
# step 11 paused stays a member of the old cluster, paused, and its server is what the new cluster is made on. Task
# 12.1 reads that the old cluster holds without it; task 12.2 finds the server of the plan that it is, by its service
# tag, and writes under which name that server is reached today; task 12.3 says what stays in the old cluster until
# step 17. Nothing is changed on a server: task 12.2 writes the parameters file on this server. Without a node that
# this wizard paused in the old cluster and that is still paused (the record of step 11), there is nothing to hand
# over, and every task is left out with that reason.

$script:HandTexts = [ordered]@{ 'H-1' = 'The node is the one of the record of step 11, and it is still paused'
    'H-2' = 'The node owns no VM and no role'
    'H-3' = 'The node is out of the VM placement'
    'H-4' = 'The other nodes hold the cluster'
    'H-5' = 'Every volume is online' }

# One line with its result.
function Get-HandLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:HandTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# The node to hand over, from the record of step 11 for the old cluster that task 7.6 named: @{ Cluster; Node; Via;
# Record }; or, as a text, why there is none.
function Get-HandNode {
    $old = (Read-ChapterTwoParameters).oldCluster
    if (-not "$($old.name)") { return 'task 7.6 has not named the old cluster yet: it asks which cluster is the old one' }
    $record = Read-ChapterTwoDrainRecord -Cluster "$($old.name)"
    if ($record -and "$($record.PausedAt)" -and -not "$($record.ResumedAt)") {
        return @{ Cluster = "$($old.name)"; Node = "$($record.Node)"; Via = "$($old.node)"; Record = $record }
    }
    return "this wizard paused no node of $($old.name) that is still paused (the record of step 11)$(Get-HandElsewhere -Old "$($old.name)")"
}

# The end of that sentence: a node that this wizard paused in another cluster, and that is still paused there, is named,
# with the task that says which cluster is the old one; without one there is nothing to hand over. (A record that was set
# aside has the name of its cluster before a slash.)
function Get-HandElsewhere {
    param([string]$Old)
    $paused = @((Read-ChapterTwoDrainRecords).Values | Where-Object { "$($_.PausedAt)" -and -not "$($_.ResumedAt)" })
    $others = @($paused | Where-Object { ("$($_.Cluster)" -split '/')[0] -ne $Old })
    if ($others.Count -eq 0) { return ': there is nothing to hand over' }
    $named = Get-FirewallFew -Items @($others | ForEach-Object { "$($_.Node) of $($_.Cluster)" }) -Show 3
    return ". It did pause $named. If that is the old cluster, name it in task 7.6"
}

# Why task 12.1 is left out, or ''. The node it finds is kept for the tasks after it.
function Get-HandLeftOut {
    param($Ctx)
    $hand = Get-HandNode
    if ($hand -is [string]) { return $hand }
    $Ctx.HandNode = $hand
    return ''
}

# H-1: the node of the record is a node of the cluster, and paused.
function Get-HandPausedLine {
    param($Hand, $Cluster)
    $node = @($Cluster.Nodes | Where-Object { "$($_.Name)" -eq $Hand.Node })[0]
    $gone = "$($Hand.Node) is no node of $($Cluster.Name) any more"
    if (-not $node) { return (Get-HandLine -Id 'H-1' -Result 'MISSING' -Found $gone -Do 'Read step 11 again.') }
    $state = "$($node.State)"
    $not = "$($Hand.Node) is $($state.ToLower()), not paused"
    $do = 'Step 11 pauses it again before it is handed over.'
    if ($state -eq 'Down') { $do = Get-HandDownAdvice -Hand $Hand }
    if ($state -ne 'Paused') { return (Get-HandLine -Id 'H-1' -Result 'MISSING' -Found $not -Do $do) }
    return (Get-HandLine -Id 'H-1' -Result 'OK' -Found (Get-DrainSinceText -Record $Hand.Record))
}

# What sets H-1 right for a node that is down. Task 14.3 shuts the old system of the server down on purpose, after
# the hand-over: when the parameters file names the node as a server already, there is nothing more to hand over.
# Before that, the server is started again: a node is handed over while it runs, paused.
function Get-HandDownAdvice {
    param($Hand)
    $names = (Read-ChapterTwoParameters).prepare.namesToday
    $order = @($names.PSObject.Properties | Where-Object { ("$($_.Value)" -split '\.')[0] -eq $Hand.Node } | ForEach-Object { "$($_.Name)" })[0]
    $done = "The parameters file names it as server $order already: it was handed over, and its old system is down "
    if ($order) { return $done + '(task 14.3 shuts it down for the install). Step 12 has nothing more to do for it.' }
    return 'Start its server and choose step 12 again: a node is handed over while it runs, paused.'
}

# H-2: no role of the cluster, VM or other, has the node as its owner. The roles are those that a drain moves, as
# step 11 counts them: the place where the cluster keeps unused storage always has an owner, and never moves.
function Get-HandOwnedLine {
    param($Hand, $Cluster)
    $owned = @(Get-DrainRolesOf -Cluster $Cluster -Node $Hand.Node | ForEach-Object { "$($_.Name)" })
    if ($owned.Count -eq 0) { return (Get-HandLine -Id 'H-2' -Result 'OK' -Found "$($Hand.Node) owns no VM and no role that a drain moves") }
    $found = "$($Hand.Node) owns $(Get-FirewallFew -Items $owned -Show 4)"
    return (Get-HandLine -Id 'H-2' -Result 'MISSING' -Found $found -Do 'Step 11 moves them away (task 11.3).')
}

# H-3: the node is not in the VM placement of Azure Local. A placement that could not be read is NOT CHECKED.
function Get-HandPlacementLine {
    param($Hand, $Placement)
    if (-not $Placement.Known) { return (Get-HandLine -Id 'H-3' -Result 'NOT CHECKED' -Found 'the VM placement could not be read' -Do 'Read it again.') }
    if (@($Placement.Nodes) -notcontains $Hand.Node) { return (Get-HandLine -Id 'H-3' -Result 'OK' -Found "$($Hand.Node) is out of the VM placement") }
    return (Get-HandLine -Id 'H-3' -Result 'MISSING' -Found "$($Hand.Node) is still in the VM placement" -Do 'Step 11 takes it out (task 11.4).')
}

# H-4: the nodes that are left hold the cluster, as task 11.1 judges it (its line D-3, under the id and text of this
# step). With no other node up there is nothing that holds it, and step 12 says so in its own words.
function Get-HandQuorumLine {
    param($Hand, $Cluster)
    $up = @($Cluster.Nodes | Where-Object { "$($_.Name)" -ne $Hand.Node -and "$($_.State)" -eq 'Up' })
    $none = "no node of $($Cluster.Name) is up besides $($Hand.Node)"
    $do = 'The old cluster needs another node that is up before its paused node is handed over.'
    if ($up.Count -eq 0) { return (Get-HandLine -Id 'H-4' -Result 'MISSING' -Found $none -Do $do) }
    $quorum = Get-DrainQuorumLine -Drain @{ Cluster = $Cluster; Node = $Hand.Node }
    $quorum.Id = 'H-4'
    $quorum.Requirement = $script:HandTexts['H-4']
    return $quorum
}

# H-4 and H-5: the nodes that are left hold the cluster, and every volume is online. A volume that reads degraded is
# no gap here: with the node paused, every volume has one copy less.
function Get-HandHoldLines {
    param($Hand, $Cluster)
    Get-HandQuorumLine -Hand $Hand -Cluster $Cluster
    $off = @($Cluster.Volumes | Where-Object { "$($_.State)" -ne 'Online' } | ForEach-Object { "$($_.Name) is $("$($_.State)".ToLower())" })
    $count = @($Cluster.Volumes).Count
    if ($off.Count -eq 0) { return (Get-HandLine -Id 'H-5' -Result 'OK' -Found "$count of $count volume(s) are online") }
    return (Get-HandLine -Id 'H-5' -Result 'MISSING' -Found ($off -join '; ') -Do 'Bring every volume online before the server is handed over.')
}

# The placement, read through a node that is up and is not the paused one; not known when there is none.
function Get-HandPlacement {
    param($Hand, $Cluster)
    $other = @($Cluster.Nodes | Where-Object { "$($_.Name)" -ne $Hand.Node -and "$($_.State)" -eq 'Up' })[0]
    if (-not $other) { return @{ Known = $false; Nodes = @() } }
    try { return (Get-ChapterTwoDrainPlacement -Node "$($other.Name)") } catch { return @{ Known = $false; Nodes = @() } }
}

# The old cluster, read through the node that task 7.6 named. A node that answers as another cluster than the one
# that task 7.6 named stops the task: a node is never handed over from another cluster.
function Read-HandOldCluster {
    param($Hand)
    $cluster = Get-ChapterTwoDrainCluster -Node $Hand.Via
    $meant = ("$($Hand.Cluster)" -split '\.')[0]
    if ("$($cluster.Name)" -eq $meant) { return $cluster }
    throw "$($Hand.Via) is a node of the cluster $($cluster.Name) now, not of $($Hand.Cluster): task 7.6 names the old cluster again"
}

# The work of task 12.1: the cluster read through the node of task 7.6, then the five lines.
function Invoke-HandCheckStep {
    param($Ctx, $Step)
    $hand = $Ctx.HandNode
    Write-Line 'INFO' "$($hand.Cluster) is read: does it hold without $($hand.Node)? Nothing is changed."
    $cluster = Read-HandOldCluster -Hand $hand
    $placement = Get-HandPlacement -Hand $hand -Cluster $cluster
    $lines = @(Get-HandPausedLine -Hand $hand -Cluster $cluster) + @(Get-HandOwnedLine -Hand $hand -Cluster $cluster)
    $lines += @(Get-HandPlacementLine -Hand $hand -Placement $placement) + @(Get-HandHoldLines -Hand $hand -Cluster $cluster)
    $Step.Data.Lines = $lines
    $Ctx.HandOld = $cluster
    $Ctx.HandOk = (@($lines | Where-Object { $_.Result -ne 'OK' }).Count -eq 0)
    Write-ChapterTwoLines -Lines $lines
}

# Reads task 12.1 back. A line that is MISSING stops the step: the server is not handed over while the old cluster
# needs it. A line that was not checked makes the row read GAPS, and task 12.2 is then left out.
function Test-HandCheckStep {
    param($Step, $Ctx)
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'the old cluster was not read') }
    $text = Get-ChapterTwoLinesText -Lines $lines
    $node = "$($Ctx.HandNode.Node)"
    $not = "$node is not handed over in this run: $text"
    if (@($lines | Where-Object { $_.Result -eq 'MISSING' }).Count -gt 0) { return (New-StepCheck -Ok $true -Good $not -Stops) }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good "$node is paused and empty, and its cluster holds without it: $text" -Gaps:($open -gt 0))
}

# Why task 12.2 is left out, or '': it names the server of a node that task 12.1 read as handed over in this run.
function Get-HandServerLeftOut {
    param($Ctx)
    if (-not $Ctx.HandNode) {
        $hand = Get-HandNode
        if ($hand -is [string]) { return $hand }
        return 'task 12.1 did not read the old cluster in this run: the server is not handed over on a guess'
    }
    if (-not $Ctx.HandOk) { return 'task 12.1 did not read the old cluster as holding without the node: the server is not handed over on a guess' }
    return ''
}

# The server of the plan that carries a service tag. Throws when no server carries it, or more than one does: task 9.2
# gives each server its own tag, and a name is never written on a guess.
function Get-HandServerOfTag {
    param($File, [string]$Tag, [string]$Node)
    $found = @($File.servers | Where-Object { $_ -and $Tag -and "$($_.serviceTag)".Trim() -eq $Tag })
    if ($found.Count -eq 1) { return $found[0] }
    if ($found.Count -eq 0) { throw "the service tag '$Tag' of $Node is on no server of the parameters file: task 9.2 names the servers by their tags" }
    $names = @($found | ForEach-Object { "$($_.name)" }) -join ', '
    throw "the service tag '$Tag' of $Node is on $($found.Count) servers of the parameters file ($names): task 9.2 gives each server its own tag"
}

# The work of task 12.2: the service tag of the node, read on the node, and the server of the plan that carries it;
# then the name under which that server is reached today, written into the parameters file.
function Invoke-HandServerStep {
    param($Ctx, $Step)
    $hand = $Ctx.HandNode
    $tag = "$((Get-ChapterTwoServerFacts -Server $hand.Node).Tag)".Trim()
    $server = Save-ChapterTwoNameToday -Tag $tag -Node $hand.Node
    $Step.Data.Index = "$($server.order)"
    $Step.Data.Text = "$($hand.Node) (service tag $tag) is server $($server.order) of the plan: $($server.name)"
    $Ctx.HandIndex = $Step.Data.Index
    Write-Line 'OK' $Step.Data.Text
}

# Reads task 12.2 back from the parameters file itself.
function Test-HandServerStep {
    param($Ctx, $Step)
    $saved = "$((Read-ChapterTwoParameters).prepare.namesToday."$($Step.Data.Index)")"
    if ($Step.Data.Index -and $saved -eq "$($Ctx.HandNode.Node)") { return (New-StepCheck -Ok $true -Good "$($Step.Data.Text)") }
    return (New-StepCheck -Ok $false -Bad "the parameters file does not name $($Ctx.HandNode.Node) for server $($Step.Data.Index)")
}

# The work of task 12.3: what stays in the old cluster until step 17. It reads nothing new and changes nothing.
function Invoke-HandStaysStep {
    param($Ctx, $Step)
    $hand = $Ctx.HandNode
    $others = @($Ctx.HandOld.Nodes | Where-Object { "$($_.Name)" -ne $hand.Node } | ForEach-Object { "$($_.Name)" })
    $stays = @("$($hand.Node) stays a member of $($hand.Cluster), paused, until step 17 takes the old cluster down.",
        'Its computer account, its DNS record and its machine record in Azure stay as they are until then.',
        "Its drives stay in the storage pool of $($hand.Cluster), as missing: every volume has one copy less until then.",
        'A paused node, and a volume that reads Warning, are no fault during these days.')
    foreach ($line in $stays) { Write-ChapterTwoWrapped -Status 'INFO' -Text $line }
    $Step.Data.Text = "the old cluster runs on $($others -join ' and '); $($hand.Node) stays its paused node until step 17"
}

# Tasks 12.1, 12.2 and 12.3, from their texts in the data file.
function New-ChapterTwoRealStep12x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-HandLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-HandCheckStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-HandCheckStep -Step $s -Ctx $c }
    return (New-FlowStep @step)
}
function New-ChapterTwoRealStep12x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Index = ''; Text = '' }; Again = $true }
    $step.Ready = { param($c, $s) Get-HandServerLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-HandServerStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-HandServerStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}
function New-ChapterTwoRealStep12x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Text = '' }; Again = $true }
    $step.Ready = { param($c, $s) if ($c.HandIndex) { '' } else { 'task 12.2 did not name the server of the paused node in this run' } }
    $step.Action = { param($c, $s) Invoke-HandStaysStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) New-StepCheck -Ok $true -Good "$($s.Data.Text)" }
    return (New-FlowStep @step)
}
