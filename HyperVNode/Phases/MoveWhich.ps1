# Step 5: which cluster the VMs move to or from. The settings name one cluster: the old one, which the steps 2 to 4 read. Once a new
# cluster is formed (step 15 or the catch-up, helper C, noted it), two can be meant: the VMs that wait on this server go to the new
# one. The question is asked at every run, and its answer counts for that run alone: the settings keep their cluster.

# The cluster that is noted as formed in the parameters of chapter 2, as @{ Name; Why }. A file that is not there, or that another
# server wrote, names none. Why: the file cannot be read, so nobody knows whether it names one.
function Get-MoveFormedCluster {
    $path = Get-OutputPath -Name 'HyperV-Node.newcluster.json'
    if (-not [System.IO.File]::Exists($path)) { return @{ Name = ''; Why = '' } }
    try { $file = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop }
    catch { return @{ Name = ''; Why = "$path cannot be read" } }
    if ("$($file._computer)" -ne "$env:COMPUTERNAME") { return @{ Name = ''; Why = '' } }
    return @{ Name = "$($file.formed.cluster)".Trim(); Why = '' }
}

# What a run says when nobody can tell whether a new cluster is noted: which cluster it works with, and how to name another one.
function Write-MoveFormedUnread {
    param([string]$Why, [string]$Set)
    $with = 'the cluster that is asked next'
    if ($Set) { $with = "$Set, the cluster of the settings" }
    Write-Line 'WARN' ("Whether a new cluster is noted is not known: $Why. This run works with $with. For another one: " +
        '.\Setup-HyperVNode.ps1 -ClusterName <its name>')
}

# Asks which cluster this run is for, when a new cluster stands beside the one of the settings. A name of the command line or of a
# settings file is not asked again, and a session that cannot ask takes the settings as they are: a line then says how the new one is
# chosen. Returns $null to go on, or 2 when nothing was chosen. Run.Instead: the cluster of the settings, when this run works with the
# new one in its place.
function Select-MoveCluster {
    param($Run)
    $noted = Get-MoveFormedCluster
    $new = $noted.Name
    $set = "$($Run.Cfg.ClusterName)"
    if ($noted.Why) { Write-MoveFormedUnread -Why $noted.Why -Set $set }
    if (-not $new -or ($set -split '\.')[0] -eq $new) { return $null }
    if ($set -and (-not (Test-CanAsk) -or (Test-GivenFixed -Cfg $Run.Cfg -Key 'ClusterName'))) {
        Write-Line 'INFO' "This run works with $set. For the new cluster: .\Setup-HyperVNode.ps1 -ClusterName $new"
        return $null
    }
    if (-not (Test-CanAsk)) { return $null }
    $other = 'another cluster: its name is asked'
    if ($set) { $other = "$set, the cluster of the settings" }
    $pick = Read-Choice -Question 'Which cluster do the VMs move to or from?' -Options @("$new, the new cluster", $other)
    if ($pick -lt 0) { return 2 }
    if ($pick -gt 0) { return $null }
    $Run.Cfg = $Run.Cfg.PSObject.Copy()
    $Run.Cfg.ClusterName = $new
    $Run.Instead = $set
    Write-Line 'INFO' "This run works with $new. The settings stay as they are."
    return $null
}

# After "no node can be used": a node waits for step 2, and step 2 works with the cluster of the settings, which is another one than the
# cluster of this run. The line says how step 2 is started for the cluster of this run. Nothing when step 2 is not what is missing.
function Write-MoveStepTwoWay {
    param($Run)
    if (-not "$($Run.Instead)") { return }
    if (@($Run.Others | Where-Object { $_ -and "$($_.Why)" -like '*(step 2)*' }).Count -eq 0) { return }
    Write-Line 'INFO' ("Step 2 works with $($Run.Instead), the cluster of the settings. For $($Run.Cluster), start the wizard with " +
        ".\Setup-HyperVNode.ps1 -ClusterName $($Run.Cluster) and choose step 2 there.")
}

# The server of a cluster that an entry of the record names: the one that the VM left, or the one that it went to.
function Get-MoveEntryNode {
    param($Entry)
    if ("$($Entry.way)" -in 'to this server', 'test back') { return ("$($Entry.from)" -split '\.')[0] }
    return ("$($Entry.to)" -split '\.')[0]
}

# The server of an open entry when it is none of the cluster of this run, else ''. It belongs to another cluster, or it left this one (it
# was taken out, or it has another name now). Nobody asks it in this run.
function Get-MoveForeignNode {
    param($Run, $Entry)
    $node = Get-MoveEntryNode -Entry $Entry
    $nodes = @($Run.Link.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    if (-not $node -or $nodes.Count -eq 0 -or $nodes -contains $node) { return '' }
    return $node
}

# The line of an open entry whose VM was found neither on this server nor on a usable node: who was not asked, and what to do. The server
# of its move is named when this run does not ask it: the VM is not lost then, it may stand there.
function Get-MoveLostText {
    param($Run, $Entry)
    $name = "$($Entry.vm)"
    $foreign = Get-MoveForeignNode -Run $Run -Entry $Entry
    $others = @($Run.Others | Where-Object { $_ } | ForEach-Object { "$($_.Name) ($($_.Why))" })
    if ($foreign) { $others += "$foreign (no node of $($Run.Cluster))" }
    if ($others.Count -eq 0) { $others = @('none') }
    $said = "$name was found neither here nor on a usable node; not asked: $($others -join ', ')."
    $find = "ind $name; when it is on a node of $($Run.Cluster), choose step 5 again."
    if (-not $foreign) { return "$said F$find" }
    return "$said Its move of $($Entry.at) was with $foreign`: choose step 5 again and take the cluster of $foreign. If it is in no cluster any more, f$find"
}

# A move by copy that was broken off with a server of another cluster: the line of its mark, or '' when that server is a node of this
# run's cluster. Nobody can judge it from here: whether a VM uses the files of the copy, and whether its VM has a cluster role, is known
# to the other cluster alone. So the mark is named, and nothing is offered for it (Phases/MoveBrokenFix.ps1).
function Get-MoveForeignMarkText {
    param($Run, $Mark)
    $label = "$($Mark.nodeLabel)"
    if (-not $label) { $label = ("$($Mark.node)" -split '\.')[0] }
    $foreign = Get-MoveForeignNode -Run $Run -Entry @{ way = "$($Mark.way)"; from = $label; to = $label }
    if (-not $foreign) { return '' }
    $to = 'this server'
    if ("$($Mark.way)" -eq 'to the cluster') { $to = $foreign }
    return ("The move by copy of $($Mark.vm) to $to, begun $($Mark.at), was broken off. $foreign is no node of $($Run.Cluster), and this run does " +
        "not ask it: nothing is offered for that copy here. Choose step 5 again and take the cluster of $foreign.")
}

# What is said of the test VM of a proof of an earlier version that did not end, when it cannot be found: every node was asked, or the
# server that it went to is no node of this run's cluster ($Foreign), and nobody asked that one.
function Get-MoveOldTripText {
    param($Run, [string]$Foreign)
    if (-not $Foreign) {
        return ('The test VM of a proof of an earlier version that did not end is on no node and not on this server, and every ' +
            'node was asked: that trip cannot be finished. A new proof is made.')
    }
    return ("The test VM of a proof of an earlier version that did not end was with $Foreign, which is no node of $($Run.Cluster) and was not " +
        "asked. A new proof is made with $($Run.Cluster). If that VM is still on $Foreign, remove it there: it holds nothing.")
}

# What is added to the line of an open entry whose VM is on this server, while the server of its move was not asked: '' when it was.
function Get-MoveForeignHint {
    param($Run, $Entry)
    $foreign = Get-MoveForeignNode -Run $Run -Entry $Entry
    if (-not $foreign) { return '' }
    return " $foreign, the server of that move, is no node of $($Run.Cluster) and was not asked: $($Entry.vm) must not be registered there as well."
}

# The cluster role that a VM of this server had before it came, for the one that it gets now, or $null. When it came from another cluster
# than the one of this run, its preferred owners are servers that this cluster does not have: they are left out.
function Get-MoveOriginRole {
    param($Run, [string]$Id)
    $origin = Get-MoveOrigin -Record $Run.Record -Id $Id
    $role = $origin.group
    if (-not $role -or (Test-MoveFromHere -Run $Run -Entry $origin)) { return $role }
    return [ordered]@{ name = $role.name; priority = $role.priority; preferred = @(); antiAffinity = @($role.antiAffinity)
        failoverThreshold = $role.failoverThreshold; failoverPeriod = $role.failoverPeriod; autoFailback = $role.autoFailback }
}
