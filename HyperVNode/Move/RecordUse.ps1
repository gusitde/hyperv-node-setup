# What the flows of step 5 ask of the record of the moves, and the entries they write into it. The
# record in memory is changed here; Save-MoveRecord or Save-MoveIntent writes it.

# Adds an entry to the record in memory. The entry stays the same object: the flow fills in how the
# move ended. The record keeps the last 400 entries.
function Add-MoveEntry {
    param($Record, $Entry)
    $all = @($Record.Moves | Where-Object { $_ }) + @($Entry)
    if ($all.Count -gt 400) { $all = @($all[($all.Count - 400)..($all.Count - 1)]) }
    $Record.Moves = $all
}

# The entries of one id, in the order they were written.
function Get-MoveEntries {
    param($Record, [string]$Id)
    $want = ConvertTo-MoveId -Id $Id
    if (-not $want) { return @() }
    return @($Record.Moves | Where-Object { $_ -and "$($_.id)" -eq $want })
}

# The latest entry of an id, or $null.
function Get-MoveLast {
    param($Record, [string]$Id)
    $all = @(Get-MoveEntries -Record $Record -Id $Id)
    if ($all.Count -eq 0) { return $null }
    return $all[-1]
}

# Where a VM on this server came from: the latest entry 'to this server' with the result 'moved'
# for its id, or $null when the record holds none.
function Get-MoveOrigin {
    param($Record, [string]$Id)
    $found = @(Get-MoveEntries -Record $Record -Id $Id | Where-Object { "$($_.way)" -eq 'to this server' -and "$($_.result)" -eq 'moved' })
    if ($found.Count -eq 0) { return $null }
    return $found[-1]
}

# Whether the node that an entry names as the one the VM left is a node of the cluster that this run works with.
# A run that knows no node of its cluster cannot tell: the entry counts then.
function Test-MoveFromHere {
    param($Run, $Entry)
    $nodes = @($Run.Link.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    return ($nodes.Count -eq 0 -or $nodes -contains ("$($Entry.from)" -split '\.')[0])
}

# Where a VM on the cluster was on this server before: the latest entry 'to the cluster' after which
# it was on the cluster (result moved, role made, or moved without the cluster's care), or $null.
# Its fromFolder is the folder it had here, the 'was' of its cards the switches it was on here.
function Get-MoveHomeEntry {
    param($Record, [string]$Id)
    $found = @(Get-MoveEntries -Record $Record -Id $Id | Where-Object {
            "$($_.way)" -eq 'to the cluster' -and ("$($_.result)" -in 'moved', 'role made' -or "$($_.result)" -like 'moved, without*') })
    if ($found.Count -eq 0) { return $null }
    return $found[-1]
}

# The VMs that the record shows on a node without the cluster's care, their entries closed: for each
# id whose latest entry went to the cluster with the result "moved, without the cluster's care: <why>"
# (a plain no at task O.3, or this server makes no role). The entries, oldest first.
function Get-MoveNoCareEntries {
    param($Record)
    $out = @()
    foreach ($id in @($Record.Moves | Where-Object { $_ } | ForEach-Object { "$($_.id)" } | Select-Object -Unique)) {
        $last = Get-MoveLast -Record $Record -Id $id
        if ("$($last.way)" -eq 'to the cluster' -and "$($last.result)" -like "moved, without the cluster's care*") { $out += $last }
    }
    return $out
}

# Whether such a VM can still stand where its entry says. The record does not learn what happened to it since: step 16 moves VMs too, and a
# person can give it a role by hand. False when the cluster of this run has a role for it, or when every node of that cluster was asked and
# none has it. A VM of another cluster is judged by a run for that one. What cannot be asked stays as the record has it.
function Test-MoveBareStill {
    param($Run, $Entry)
    $nodes = @($Run.Nodes | Where-Object { $_ })
    if ($nodes.Count -eq 0) { return $true }
    if ((Get-MoveRoleState -Cluster $Run.ClusterAddress -Id "$($Entry.id)").State -eq 'role') { return $false }
    if (@($nodes | ForEach-Object { "$($_.Name)" }) -notcontains ("$($Entry.to)" -split '\.')[0]) { return $true }
    $where = Find-MoveVM -Id "$($Entry.id)" -Nodes $nodes
    return ($where.Nodes.Count -gt 0 -or $where.Unread.Count -gt 0 -or @($Run.Others | Where-Object { $_ }).Count -gt 0)
}

# What the record shows of the copy of an entry whose VM is still at its source: @{ Copy; Why; Update }.
# Copy is the latest mark of its id on the way given ('to the cluster', 'to this server'), begun at the
# time of the entry or later: open (broken off), ended with an error (Get-MoveCopyEndText), or repaired
# after it was broken off; Why ends the sentence "The record shows its copy to <node> of <at>, which".
# Without such a mark (Copy $null) the run ended before the move.
function Get-MoveCopyHereWords {
    param($Record, [string]$Id, [string]$Way, [string]$At)
    $none = @{ Copy = $null; Why = ''; Update = 'not moved: the run ended before the move' }
    $marks = @(@($Record.Copies) | Where-Object { $_ -and "$($_.id)" -eq $Id -and "$($_.way)" -eq $Way -and
            [string]::CompareOrdinal("$($_.at)", $At) -ge 0 })
    if ($marks.Count -eq 0) { return $none }
    $m = $marks[-1]
    $broken = 'not moved: its copy was broken off'
    if (-not "$($m.ended)") {
        return @{ Copy = $m; Update = $broken
            Why = 'was broken off before it ended (the window closed, or Ctrl+C); what is left of it is named on its own line.' }
    }
    if ("$($m.result)" -like 'ended with an error*') { return @{ Copy = $m; Why = "$($m.result)"; Update = 'not moved: its copy ended with an error' } }
    if ("$($m.result)" -eq 'repaired after it was broken off') {
        return @{ Copy = $m; Why = "was broken off before it ended, and repaired at $($m.ended)."; Update = $broken }
    }
    return $none
}

# True when the record holds the proof of the path for this cluster (its name, case ignored).
function Test-MoveProof {
    param($Record, [string]$Cluster)
    if (-not $Record -or -not $Record.Proof -or -not $Cluster) { return $false }
    return [string]::Equals("$($Record.Proof.cluster)", $Cluster, [System.StringComparison]::OrdinalIgnoreCase)
}

# What the proof of the path gives the plan of a VM that still has its cluster role, as the
# parameters of Test-MovePlan: the way of the pair, and Hyper-V's answer for a clustered test VM
# when the proof is for this cluster and holds one (a proof of an earlier version can; a proof made
# by moving a test VM from the cluster holds none). Without such an answer (Unproven) what Hyper-V
# says under the cluster's care is checked again at task I.3. A proof made for another cluster says
# nothing here: then the way of the run, and whether the operator said yes to a move without the proof.
function Get-MoveRoleProof {
    param($Run)
    if (Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster) {
        $said = $Run.Record.Proof.clustered
        return @{ Clustered = $said; Pair = "$($Run.Record.Proof.method)"; Unproven = ($null -eq $said) }
    }
    return @{ Clustered = $null; Pair = "$($Run.Method)"; Unproven = [bool]$Run.Unproven }
}

# Notes the proof of the path in the record in memory: the cluster, the node the test VM went to
# and came back from, the time, what the cluster's care came to (proven, skipped or failed, with
# careWhy), what Hyper-V answered for the test VM while the cluster cared for it, and the id of the
# test VM that made the trip (vmId: a test VM made again later has another id, and the proof is then
# of an earlier one), and the account that made the proof (by: the rights of the move were read for
# that account, and for no other).
function Set-MoveProof {
    param($Record, [string]$Cluster, [string]$Node, [string]$Care = 'skipped', [string]$CareWhy = '', $Clustered = $null, [string]$Method = 'live',
        [string]$VmId = '')
    if (@('proven', 'skipped', 'failed') -cnotcontains $Care) { $Care = 'skipped' }
    $Record.Proof = [ordered]@{ cluster = $Cluster; node = $Node; at = (Get-TimeStamp); care = $Care; careWhy = $CareWhy
        clustered = (ConvertTo-MoveClustered -Value $Clustered); method = (ConvertTo-MoveMethod -Value $Method); vmId = (ConvertTo-MoveId -Id $VmId)
        by = (Get-CurrentAccount) }
}

# The way a pair of servers moves VMs, as the record keeps it: copy, or live (also for a record
# that names none: it was written before the move by copy existed).
function ConvertTo-MoveMethod {
    param($Value)
    if ("$Value" -ceq 'copy') { return 'copy' }
    return 'live'
}

# Notes that repairing Hyper-V's report changed a running VM on this cluster: from then on the
# wizard repairs no cards there.
function Set-MoveRepairUnsafe {
    param($Record, [string]$Cluster, [string]$Node)
    $Record.Repair = [ordered]@{ cluster = $Cluster; node = $Node; at = (Get-TimeStamp) }
}

# One card of a new entry: the switch it is on now, the switch the plan gives it at the destination
# ('' when it stays unconnected), whether its MAC is dynamic, and its VLAN.
function New-MoveEntryCard {
    param($Plan, $Card)
    $now = "$(Get-MoveCardTarget -Plan $Plan -Card $Card)"
    if (-not "$($Card.Switch)") { $now = Get-MoveBackSwitch -Plan $Plan -Card $Card }
    return [ordered]@{ name = "$($Card.Name)"; mac = (ConvertTo-MoveMac "$($Card.Mac)"); was = "$($Card.Switch)"; now = $now
        dynamic = [bool]$Card.DynamicMac; vlan = "$($Card.Vlan)" }
}

# The facts of a cluster role for an entry (Get-ClusterVMGroup), or $null.
function ConvertTo-MoveGroupFacts {
    param($Group)
    if (-not $Group) { return $null }
    return [ordered]@{ name = "$($Group.Name)"; priority = [int]$Group.Priority; preferred = @($Group.Preferred | Where-Object { $_ } | ForEach-Object { "$_" })
        antiAffinity = @($Group.AntiAffinity | Where-Object { $_ } | ForEach-Object { "$_" }); failoverThreshold = "$($Group.FailoverThreshold)"
        failoverPeriod = "$($Group.FailoverPeriod)"; autoFailback = "$($Group.AutoFailback)" }
}

# A new entry for the record, made from a plan before the move: who, from where to where, into which
# folder, the folder and the state it had, its start action, the time of the run's yes to live moves
# ($Live, for a running VM), its cluster role ($Group, or $null), its cards, and how it is moved
# (method: live or copy; for a move by copy the seconds of the entry are the time the VM was away).
# The result stays empty until the flow says how the move went. kept names the old disk files that
# the move left at the source (from the plan; Set-MoveEntryKept fills an entry made before the move),
# keptGone the time they were removed. test: the VM is the test VM that the proof of the path made
# in the cluster: its move is the proof, and no workload.
function New-MoveEntry {
    param($Plan, [string]$Way, $Group, [string]$Live = '', [bool]$Test = $false)
    $row = $Plan.Row
    $cards = @($row.cards | Where-Object { $_ } | ForEach-Object { New-MoveEntryCard -Plan $Plan -Card $_ })
    if (-not $row.running) { $Live = '' }
    return [ordered]@{ at = (Get-TimeStamp); vm = "$($row.name)"; id = (ConvertTo-MoveId -Id "$($row.id)"); way = $Way
        from = "$($Plan.FromLabel)"; to = "$($Plan.ToLabel)"; folder = "$($Plan.Folder)"; fromFolder = "$($row.path)"; state = "$($row.state)"
        startAction = "$($row.startAction)"; startDelay = "$($row.startDelay)"; live = $Live; group = (ConvertTo-MoveGroupFacts -Group $Group)
        cards = $cards; result = ''; note = ''
        seconds = 0; net = ''; care = ''; careWhy = ''; clustered = $null; method = (ConvertTo-MoveMethod -Value "$($Plan.Method)")
        kept = @($Plan.Kept | Where-Object { $_ } | ForEach-Object { "$_" }); keptGone = ''; test = $Test }
}

# The entries that a run left half done: for each id its latest entry, when it is one of way 'to
# this server' with the result 'removing role' or 'role removed', or of way 'to the cluster' with
# 'moving' or 'moved' (the run ended before its care task). The test VM's trip is not counted.
function Get-MoveLeft {
    param($Record)
    $open = @()
    foreach ($id in @($Record.Moves | Where-Object { $_ } | ForEach-Object { "$($_.id)" } | Select-Object -Unique)) {
        $last = Get-MoveLast -Record $Record -Id $id
        $in = ("$($last.way)" -eq 'to this server' -and "$($last.result)" -in 'removing role', 'role removed')
        $out = ("$($last.way)" -eq 'to the cluster' -and "$($last.result)" -in 'moving', 'moved')
        if ($in -or $out) { $open += $last }
    }
    return $open
}

# The trip of the test VM that a proof left open: the latest entry 'test to the cluster' with no
# later entry 'test back' with the result 'moved' for its id, or $null.
function Get-MoveTestTrip {
    param($Record)
    $all = @($Record.Moves | Where-Object { $_ })
    for ($i = $all.Count - 1; $i -ge 0; $i--) {
        if ("$($all[$i].way)" -ne 'test to the cluster') { continue }
        $id = "$($all[$i].id)"
        $later = @($all[($i + 1)..($all.Count)] | Where-Object { $_ -and "$($_.way)" -eq 'test back' -and "$($_.result)" -eq 'moved' -and "$($_.id)" -eq $id })
        if ($later.Count -gt 0) { return $null }
        return $all[$i]
    }
    return $null
}

# The nodes that carried the test VM: the node of the proof, and the node of every 'test back' entry
# with the result 'moved'.
function Get-MoveCarriedNodes {
    param($Record)
    $names = @()
    if ($Record.Proof) { $names += "$($Record.Proof.node)" }
    $names += @($Record.Moves | Where-Object { $_ -and "$($_.way)" -eq 'test back' -and "$($_.result)" -eq 'moved' } | ForEach-Object { "$($_.from)" })
    return @($names | Where-Object { $_ } | Select-Object -Unique)
}

# The VLANs that carried a VM to this server: the VLAN texts of the cards of entries 'to this server'
# with the result 'moved' whose VM answered a ping after the move.
function Get-MoveCarriedVlans {
    param($Record)
    $done = @($Record.Moves | Where-Object { $_ -and "$($_.way)" -eq 'to this server' -and "$($_.result)" -eq 'moved' -and "$($_.net)" -eq 'answered' })
    return @($done | ForEach-Object { @($_.cards) } | ForEach-Object { "$($_.vlan)" } | Where-Object { $_ } | Select-Object -Unique)
}
