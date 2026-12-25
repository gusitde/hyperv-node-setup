# The names of the nodes of both clusters in step 16. A server that was freed and installed again can stand in both: the cluster that
# the VMs leave goes on listing it, as down, and it is a node of the cluster that takes them, maybe under the same name (a cluster that
# was made in the portal can bear any). A node is told by its cluster and its name, never by its name alone: what is asked of the one
# must not be taken for an answer of the other, and a path on the one is another file than the same path on the other. So a node has,
# besides what Across/Read.ps1 reads of it:
#   Name       what this step calls it for the whole run: no two nodes of the two clusters have the same. Of two namesakes, the one
#              that is down is called '<its name> of <its cluster>', or else the one of the cluster that the VMs leave. When one of
#              them joins during a run, that one is called so: a node that is known keeps its name
#   Own        its name in its own cluster: a command of that cluster is given this one, and the record holds it
#   Twin       a node of the other cluster has the same own name
#   Now, Tag   the server of the other cluster that it is by now, and the service tag that proves it ('' = not proven): both clusters
#              name that tag. The system that it had is gone from it, so nothing is asked of it and nobody waits for its answer
#   Gone       its cluster lists it no more: it was taken out while this step ran, and counts as down
#   Joined     it joined its cluster since the names were given last

# The name of a node in its own cluster.
function Get-AcrossOwn {
    param($Node)
    if ("$($Node.Own)") { return "$($Node.Own)" }
    return "$($Node.Name)"
}

# The name that a cluster gives to the node that this step calls $Name.
function Get-AcrossOwnName {
    param($Cluster, [string]$Name)
    $node = @($Cluster.Nodes | Where-Object { $_ -and "$($_.Name)" -eq $Name })[0]
    if ($node) { return (Get-AcrossOwn -Node $node) }
    return $Name
}

# What this step calls the node that its cluster calls $Own (the owner of a role, a node of the record).
function Get-AcrossNameOf {
    param($Cluster, [string]$Own)
    $node = @($Cluster.Nodes | Where-Object { $_ -and (Get-AcrossOwn -Node $_) -eq $Own })[0]
    if ($node) { return "$($node.Name)" }
    return $Own
}

# Gives each of two namesakes a name of its own. Called once both clusters are read, and each time their states are read again (a node
# can join): two that were told apart before keep their names, and a node that joined is a known one from then on.
function Set-AcrossNames {
    param($Scan)
    foreach ($from in @($Scan.From.Nodes | Where-Object { $_ })) {
        $own = Get-AcrossOwn -Node $from
        $to = @($Scan.To.Nodes | Where-Object { $_ -and (Get-AcrossOwn -Node $_) -eq $own })[0]
        if (-not $to -or $from.Twin) { continue }
        $turn = ("$($to.State)" -eq 'Down' -and "$($from.State)" -ne 'Down')
        if ([bool]$to.Joined -ne [bool]$from.Joined) { $turn = [bool]$to.Joined }
        if ($turn) { $to.Name = "$own of $($Scan.To.Name)" } else { $from.Name = "$own of $($Scan.From.Name)" }
        $from.Twin = $true
        $to.Twin = $true
    }
    foreach ($node in @(@($Scan.From.Nodes) + @($Scan.To.Nodes) | Where-Object { $_ })) { $node.Joined = $false }
}

# The service tags that a cluster names for its nodes, by the names of these: only what has the form of one (Down/CheckServers.ps1) and
# holds a digit (a BIOS can say a word instead), and stands at one node alone. None when the cluster does not say it.
function Read-AcrossTags {
    param($Cluster)
    $tags = @{}
    try { $nodes = @(Get-ClusterNode -Cluster "$($Cluster.Address)" -ErrorAction Stop) } catch { return $tags }
    $all = @($nodes | ForEach-Object { "$($_.SerialNumber)".Trim().ToUpperInvariant() })
    foreach ($node in $nodes) {
        $tag = "$($node.SerialNumber)".Trim().ToUpperInvariant()
        if ($tag -notmatch $script:DownCheckTagForm -or $tag -notmatch '[0-9]') { continue }
        if (@($all | Where-Object { $_ -eq $tag }).Count -eq 1) { $tags["$($node.Name)"] = $tag }
    }
    return $tags
}

# Marks each node of a cluster that is down and is a server of the other cluster by now: the other one shows a node as up, or as paused,
# that has its service tag. Its name proves nothing: a server can be installed again under any.
function Set-AcrossNow {
    param($Cluster, $Other)
    $down = @($Cluster.Nodes | Where-Object { $_ -and "$($_.State)" -eq 'Down' })
    if ($down.Count -eq 0) { return }
    $tags = Read-AcrossTags -Cluster $Cluster
    $there = Read-AcrossTags -Cluster $Other
    $live = @($Other.Nodes | Where-Object { $_ -and @('Up', 'Paused') -contains "$($_.State)" })
    foreach ($node in $down) {
        $tag = "$($tags[(Get-AcrossOwn -Node $node)])"
        $now = @($live | Where-Object { $tag -and "$($there[(Get-AcrossOwn -Node $_)])" -eq $tag })[0]
        if (-not $now) { continue }
        $node.Now = "$(Get-AcrossOwn -Node $now) of $($Other.Name)"
        $node.Tag = $tag
        $node.Why = Get-AcrossNodeWhy -Node $node
    }
}

# What stands against the two nodes of the move of a VM now, as their clusters show them (Get-ClusterNodeNow), as sentences. Each cluster
# is asked for its node by the name that it gives it, and a node that this step calls otherwise is named so in front: else the sentence
# would seem to be about its namesake.
function Get-AcrossEndsNow {
    param($Ctx)
    $scan = $Ctx.Scan
    foreach ($end in @(@{ In = $scan.From; Node = "$($Ctx.Node.Name)" }, @{ In = $scan.To; Node = "$($scan.Node.Name)" })) {
        $own = Get-AcrossOwnName -Cluster $end.In -Name $end.Node
        $why = Get-ClusterNodeNow -Cluster "$($end.In.Address)" -Name $own
        if (-not $why) { continue }
        if ($own -ne $end.Node) { $why = "$($end.Node): $why" }
        $why
    }
}

# Which end of an open move ($Now: Across/Left.ps1) bears a name that the other cluster has too: From and To, as they are read now.
function Get-AcrossTwins {
    param($From, $To, $Entry)
    $has = { param($cluster, $name) @($cluster.Nodes | Where-Object { $_ } | ForEach-Object { Get-AcrossOwn -Node $_ }) -contains $name }
    return @{ From = (& $has $To "$($Entry.fromNode)"); To = (& $has $From "$($Entry.toNode)") }
}

# A node of an entry of the record, as a sentence names it ($End: From or To): with its cluster when the other cluster has a server of
# that name too. Else whoever looks there looks at the wrong one, and takes the disk that the VM runs on for its old file.
function Get-AcrossEnd {
    param($Now, [string]$End)
    $entry = $Now.Entry
    $node = "$($entry.fromNode)"
    $of = "$($entry.fromCluster)"
    if ($End -eq 'To') { $node = "$($entry.toNode)"; $of = "$($entry.toCluster)" }
    if ("$($entry.fromNode)" -eq "$($entry.toNode)" -or ($Now.Twins -and $Now.Twins[$End])) { return "$node of $of" }
    return $node
}
