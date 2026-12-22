# The lines of task 11.1: what must hold before a node of the old cluster is paused and emptied, judged from what
# the cluster and its nodes answered (Drain/Read.ps1). A line that is MISSING stops the step there: everything
# that would stop a drain halfway is found before anything is changed. A part that could not be read is NOT
# CHECKED with the reason, never OK. $Drain is @{ Cluster; Node; Via; Nodes; Problems; Placement }: Node is the
# node that is paused, Via the node the cluster is read through, Nodes the facts of each node by its name, and
# Problems why a node could not be read, by its name.

$script:DrainTexts = [ordered]@{ 'D-1' = 'Every node of the cluster is up'
    'D-2' = 'Every volume is online and healthy, and no storage job runs'
    'D-3' = 'The other nodes hold the cluster while this node is paused'
    'D-4' = 'Every running VM of the node fits on another node'
    'D-5' = 'Every VM of the node can move while it runs'
    'D-6' = 'The node that is paused already owns no VM and no role' }

# The memory that stays free on every node that takes VMs, in GB.
$script:DrainKeepFreeGB = 2

# One line with its result.
function Get-DrainLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:DrainTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# The facts of a node of the cluster by its name, whatever the case of the name; $null when it was not read.
function Get-DrainNodeFacts {
    param($Drain, [string]$Name)
    foreach ($key in @($Drain.Nodes.Keys)) { if ("$key" -eq $Name) { return $Drain.Nodes[$key] } }
    return $null
}

# D-1: every node is up; the node that task 11.1 found paused already is not counted.
function Get-DrainNodesLine {
    param($Drain)
    $nodes = @($Drain.Cluster.Nodes)
    $found = ($Drain.Mode -eq 'found')
    $others = @($nodes | Where-Object { -not ($found -and "$($_.Name)" -eq "$($Drain.Node)") })
    $down = @($others | Where-Object { "$($_.State)" -ne 'Up' } | ForEach-Object { "$($_.Name) is $("$($_.State)".ToLower())" })
    $up = "$($nodes.Count) of $($nodes.Count) node(s) are up"
    if ($found) { $up = "the $($others.Count) other node(s) are up; $($Drain.Node) is paused already" }
    if ($down.Count -eq 0) { return (Get-DrainLine -Id 'D-1' -Result 'OK' -Found $up) }
    $do = 'Bring every node up first: a node is paused only in a cluster that is whole.'
    return (Get-DrainLine -Id 'D-1' -Result 'MISSING' -Found ($down -join '; ') -Do $do)
}

# D-2: every volume is online, every virtual disk healthy, and no storage job runs.
function Get-DrainStorageLine {
    param($Drain)
    $cluster = $Drain.Cluster
    $sick = @($cluster.Volumes | Where-Object { "$($_.State)" -ne 'Online' } | ForEach-Object { "the volume $($_.Name) is $("$($_.State)".ToLower())" })
    $sick += @($cluster.Disks | Where-Object { "$($_.Health)" -ne 'Healthy' } | ForEach-Object { "the virtual disk $($_.Name) is $("$($_.Health)".ToLower())" })
    if ([int]$cluster.Jobs -gt 0) { $sick += "$($cluster.Jobs) storage job(s) run" }
    $count = @($cluster.Volumes).Count
    if ($sick.Count -eq 0) { return (Get-DrainLine -Id 'D-2' -Result 'OK' -Found "$count of $count volume(s) are online and healthy; no storage job runs") }
    $do = 'Wait until the storage is healthy and at rest: while a node is paused, every volume has one copy less.'
    return (Get-DrainLine -Id 'D-2' -Result 'MISSING' -Found (Get-FirewallFew -Items $sick -Show 4) -Do $do)
}

# D-3: the nodes that are left hold the cluster. Two or more hold it; one alone holds it with a witness that is
# online; none is a cluster of one node, which cannot be emptied.
function Get-DrainQuorumLine {
    param($Drain)
    $left = @($Drain.Cluster.Nodes | Where-Object { "$($_.Name)" -ne "$($Drain.Node)" -and "$($_.State)" -eq 'Up' } | ForEach-Object { "$($_.Name)" })
    $alone = @{ Result = 'MISSING'; Found = "$($Drain.Node) is the only node that is up: its workloads have no other node to go to" }
    if ($left.Count -eq 0) { return (Get-DrainLine -Id 'D-3' @alone -Do 'A cluster needs another node that is up before one is paused.') }
    if ($left.Count -ge 2) { return (Get-DrainLine -Id 'D-3' -Result 'OK' -Found "$($left.Count) nodes are left: $($left -join ', ')") }
    $witness = $Drain.Cluster.Witness
    $with = "$($left[0]) is left, with the witness ($($witness.Kind), $("$($witness.State)".ToLower()))"
    if ("$($witness.Kind)" -and "$($witness.State)" -eq 'Online') { return (Get-DrainLine -Id 'D-3' -Result 'OK' -Found $with) }
    $none = @{ Result = 'MISSING'; Found = "$($left[0]) is left alone, and the cluster has no witness that is online" }
    return (Get-DrainLine -Id 'D-3' @none -Do 'Give the cluster a witness first: one node alone, with no witness, stops when anything else fails.')
}

# Places VMs on nodes, the largest first, each whole on the node that has the most room for it. $Room: by the name
# of a node, the memory in GB that may be used there. Returns @{ Left; Rooms }: the VMs that fit nowhere, and the
# room that is left on each node.
function Get-DrainFit {
    param([object[]]$Vms, [hashtable]$Room)
    $rooms = @{}
    foreach ($name in @($Room.Keys)) { $rooms[$name] = [double]$Room[$name] }
    $left = @()
    foreach ($vm in @($Vms | Sort-Object { [double]$_.MemoryGB } -Descending)) {
        $target = @($rooms.Keys | Where-Object { $rooms[$_] -ge [double]$vm.MemoryGB } | Sort-Object { $rooms[$_] } -Descending)[0]
        if (-not $target) { $left += $vm; continue }
        $rooms[$target] = $rooms[$target] - [double]$vm.MemoryGB
    }
    return @{ Left = $left; Rooms = $rooms }
}

# The other nodes that are up, with the memory that is free on each: as @{ Room; Text; Unread }. Unread names the
# nodes whose memory could not be read.
function Get-DrainTargets {
    param($Drain)
    $room = @{}
    $texts = @()
    $unread = @()
    foreach ($node in @($Drain.Cluster.Nodes | Where-Object { "$($_.Name)" -ne "$($Drain.Node)" -and "$($_.State)" -eq 'Up' })) {
        $facts = Get-DrainNodeFacts -Drain $Drain -Name "$($node.Name)"
        if (-not $facts) { $unread += "$($node.Name)"; continue }
        # the zero is a double: with a whole number Windows PowerShell rounds the free memory to whole GB first
        $room["$($node.Name)"] = [math]::Max([double]0, [double]$facts.FreeGB - [double]$script:DrainKeepFreeGB)
        $texts += "$($node.Name) has $($facts.FreeGB) GB free"
    }
    return @{ Room = $room; Text = ($texts -join ', '); Unread = $unread }
}

# D-4: every running VM of the node fits on another node, whole. A drain moves each VM to one node: a sum over all
# nodes can say yes where no node has room for the largest VM.
function Get-DrainFitLine {
    param($Drain)
    $mine = Get-DrainNodeFacts -Drain $Drain -Name "$($Drain.Node)"
    $why = "$($Drain.Problems["$($Drain.Node)"])"
    if (-not $mine) { return (Get-DrainLine -Id 'D-4' -Result 'NOT CHECKED' -Found "the VMs of $($Drain.Node) could not be read: $why" -Do 'Read it again.') }
    $running = @($mine.Vms | Where-Object { "$($_.State)" -eq 'Running' })
    if ($running.Count -eq 0) { return (Get-DrainLine -Id 'D-4' -Result 'OK' -Found "no VM runs on $($Drain.Node)") }
    $targets = Get-DrainTargets -Drain $Drain
    $unread = @{ Result = 'NOT CHECKED'; Found = "the memory of $($targets.Unread -join ', ') could not be read" }
    if (@($targets.Unread).Count -gt 0) { return (Get-DrainLine -Id 'D-4' @unread -Do 'Read it again: a drain is not started on a guess.') }
    $sum = [math]::Round((@($running | ForEach-Object { [double]$_.MemoryGB }) | Measure-Object -Sum).Sum, 1)
    $fit = Get-DrainFit -Vms $running -Room $targets.Room
    $kept = "$($script:DrainKeepFreeGB) GB stay free on each node"
    $all = "the $($running.Count) running VM(s) of $($Drain.Node) ($sum GB) fit: $($targets.Text); $kept"
    if (@($fit.Left).Count -eq 0) { return (Get-DrainLine -Id 'D-4' -Result 'OK' -Found $all) }
    $names = @($fit.Left | ForEach-Object { "$($_.Name) ($($_.MemoryGB) GB)" })
    $found = "$($running.Count - @($fit.Left).Count) of $($running.Count) running VM(s) of $($Drain.Node) ($sum GB) fit; no node has room for "
    $found += "$(Get-FirewallFew -Items $names -Show 5): $($targets.Text); $kept"
    $do = 'Free memory on the other nodes first, or move a VM of this node away, by your own decision: a drain moves each VM whole to one node.'
    return (Get-DrainLine -Id 'D-4' -Result 'MISSING' -Found $found -Do $do)
}

# D-5: every VM of the node can move while it runs. A VM that is no role of the cluster is not moved by a drain,
# and a VM that is tied to the node (a device, a GPU, a disk or an image of the node) cannot move while it runs.
function Get-DrainTiesLine {
    param($Drain)
    $mine = Get-DrainNodeFacts -Drain $Drain -Name "$($Drain.Node)"
    $why = "$($Drain.Problems["$($Drain.Node)"])"
    if (-not $mine) { return (Get-DrainLine -Id 'D-5' -Result 'NOT CHECKED' -Found "the VMs of $($Drain.Node) could not be read: $why" -Do 'Read it again.') }
    $held = @()
    foreach ($vm in @($mine.Vms)) {
        $ties = @($vm.Ties)
        if (-not $vm.Clustered) { $ties = @('it is no role of the cluster, so a drain does not move it') + $ties }
        if ($ties.Count -gt 0) { $held += "$($vm.Name): $($ties -join ', ')" }
    }
    $count = @($mine.Vms).Count
    $free = "the $count VM(s) of $($Drain.Node) are roles of the cluster, and none is tied to the node"
    if ($held.Count -eq 0) { return (Get-DrainLine -Id 'D-5' -Result 'OK' -Found $free) }
    $do = 'Such a VM stops, or stays behind, when its node is paused. Move it or stop it first, by your own decision.'
    return (Get-DrainLine -Id 'D-5' -Result 'MISSING' -Found (Get-FirewallFew -Items $held -Show 5) -Do $do)
}

# D-6: a node that was paused already, by somebody else, holds nothing: it owns no role of the cluster (a VM, or a
# service), and no VM that is no role lies on it. A pause without drain leaves roles where they are: the wizard does
# not move them, it says which, and how they move.
function Get-DrainEmptyLine {
    param($Drain)
    $node = "$($Drain.Node)"
    $mine = Get-DrainNodeFacts -Drain $Drain -Name $node
    $why = "$($Drain.Problems[$node])"
    if (-not $mine) { return (Get-DrainLine -Id 'D-6' -Result 'NOT CHECKED' -Found "the VMs of $node could not be read: $why" -Do 'Read it again.') }
    $held = @(Get-DrainRolesOf -Cluster $Drain.Cluster -Node $node | ForEach-Object { "$($_.Name)" })
    $held += @($mine.Vms | Where-Object { -not $_.Clustered } | ForEach-Object { "$($_.Name) (no role of the cluster)" })
    if ($held.Count -eq 0) { return (Get-DrainLine -Id 'D-6' -Result 'OK' -Found "$node is paused already, owns no role, and no VM lies on it") }
    $found = "$node is paused already, and still holds $(Get-FirewallFew -Items $held -Show 5)"
    $do = "Move them to another node first, or resume $node and choose step 11 again: it then pauses the node with drain."
    return (Get-DrainLine -Id 'D-6' -Result 'MISSING' -Found $found -Do $do)
}

# Every line of the task. A node found paused already is not drained: D-6 reads that it is empty, in place of the
# lines of the drain (D-4 and D-5).
function Get-DrainLines {
    param($Drain)
    Get-DrainNodesLine -Drain $Drain
    Get-DrainStorageLine -Drain $Drain
    Get-DrainQuorumLine -Drain $Drain
    if ($Drain.Mode -eq 'found') { Get-DrainEmptyLine -Drain $Drain; return }
    Get-DrainFitLine -Drain $Drain
    Get-DrainTiesLine -Drain $Drain
}
