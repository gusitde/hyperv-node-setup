# What an earlier run of step 16 began and did not end: its window was closed, or this server restarted, while a VM
# was being moved, and the entry of that VM in the record still says "started" (Across/Record.ps1). By then its
# cluster role may be gone (task V.2), the VM may be shut down (task V.3), and a part of its copy may lie in its folder
# on the other cluster. The scan reads all of that now, and the step says it wherever somebody may look: in lines with the
# commands in task 16.2 (also when no VM is marked after it) and again right before the VMs are marked, at the VM in the
# list, on the page, and in the check of the VM (task V.1).
# Nothing is changed for the VM here: these are words. An entry is closed once nothing is left of it, or by an answer
# (Across/LeftEnd.ps1). What is read for each of them (Across/LeftRead.ps1):
#   Entry, Later   the entry, and whether a later run of this step moved the same VM (Get-MovesCutOff)
#   Closed         its entry was closed in this run
#   At             where its VM is now: source or destination (on a node of the cluster that it was to leave, or of the
#                  one that was to take it), here (on this server), unclear (on two places, or on none), or other (this
#                  run does not read both clusters of the entry)
#   Known          whether it is known where the VM is: every node of both clusters answered, no cluster has a role for it that
#                  no node shows, no planned VM of it is left (a copy that Hyper-V read and never imported), and it is not on
#                  two places, nor on none while the server that it was on is a server of the other cluster by now. Only then is
#                  somebody asked whether its move is settled
#   Clear          whether it is known, and it is on one computer. Only such a VM is offered again: another one may run twice
#   Where, Node, Vm   where it was found (Find-AcrossVm), that node, and the VM as Hyper-V shows it
#   Files          whose files are in the folder that its copy was to fill (Get-AcrossLeftFolder)
#   Old, OldUse, Set   its old disk files, when it had reached the other cluster (Get-AcrossLeftOld), who uses them there now
#                  (Read-AcrossUsers), and what the cluster role that it has now lacks of its old one (Get-AcrossLeftNotSet)
#   Twins          which end of the entry bears a name that the other cluster has too (Get-AcrossTwins): it is said with its cluster
#   Lost           why the server that the VM came from is no running node of its cluster now, or '' (Get-AcrossLeftLost)

# By the id of the VM: why a VM that such a run left is not offered at all. It is not proven to be on exactly one computer
# now: it is on two, on none, a node could not be asked, a copy that was read and never imported is left, or this run does
# not read the two clusters of that move. A VM that is on one node alone is whole there: it is offered again, with a
# warning (Get-AcrossLeftWarn).
function Get-AcrossOpenById {
    param($Scan)
    $open = @{}
    foreach ($now in @($Scan.Left | Where-Object { $_ -and -not $_.Closed -and -not $_.Clear -and ($_.At -ne 'other' -or -not $_.Later) })) {
        $entry = $now.Entry
        $say = (@("it is $(Get-MoveWhereText -Where $now.Where) now") + @(Get-AcrossLeftBlind -Now $now)) -join '; '
        $do = 'Look at it before it is moved again'
        if ($now.At -eq 'other') {
            $say = "it was to go from $($entry.fromCluster) to $($entry.toCluster), and this run does not read both"
            $do = 'Name these two in task 16.2 first: it may be on either of them'
        }
        $open["$($entry.id)"] = "a run of this step began to move it on $($entry.startedAt) and did not end: $say. $do"
    }
    return $open
}

# What lies in the folder that the copy of such a move was to fill, as a text, or '' when nothing there is of this move.
function Get-AcrossLeftFiles {
    param($Now)
    $at = "$($Now.Entry.toFolder) on $(Get-AcrossEnd -Now $Now -End 'To')"
    $more = ''
    if ("$($Now.Files.Say)") { $more = " (not known as a part of it: $($Now.Files.Say))" }
    if ($Now.Files.Of -eq 'copy') { return "a part of its copy lies in $at$more" }
    if ($Now.Files.Of -eq 'unread') { return "$at could not be looked at for a part of its copy" }
    if ($Now.Files.Of -eq 'unknown') { return "files lie in $at, and whose they are is not known: $($Now.Files.Say)" }
    return ''
}

# What is left of such a move, one text for each thing: the VM is off and ran before, its cluster role is gone, a computer
# that could not be asked for it, a part of its copy in the folder that it was to fill. None when nothing is left. After a
# later run that moved the same VM the VM itself is not judged: that run said the rest. A VM that is on this server now has
# no cluster role to miss.
function Get-AcrossLeftItems {
    param($Now)
    $entry = $Now.Entry
    $items = @()
    if (-not $Now.Later -and @('source', 'destination', 'here') -contains $Now.At) {
        $state = "$($Now.Vm.State)"
        if (-not $state) { $state = 'in a state that could not be read' }
        if ("$($entry.state)" -eq 'Running' -and $state -ne 'Running') { $items += "it is $($state.ToLowerInvariant()) (it ran before)" }
        $role = "it has no cluster role in $($entry.toCluster)"
        if ($Now.At -eq 'source') { $role = "its cluster role in $($entry.fromCluster) is gone (that run removed it)" }
        if ($Now.At -ne 'here' -and "$($entry.role)" -and -not $Now.Vm.IsClustered) { $items += $role }
    }
    $items += @(Get-AcrossLeftBlind -Now $Now)
    return @(@($items) + @(Get-AcrossLeftFiles -Now $Now) | Where-Object { $_ })
}

# The warning for a VM of the list that such a run left: what it began, and what is left of that. The VM can be marked.
function Get-AcrossLeftWarn {
    param($Scan, $Row)
    foreach ($now in @($Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq "$($Row.id)" -and -not $_.Closed -and $_.Clear })) {
        $items = @(Get-AcrossLeftItems -Now $now)
        if ($items.Count -eq 0) { continue }
        "an earlier run began to move it to $(Get-AcrossEnd -Now $now -End 'To') on $($now.Entry.startedAt) and did not end: $($items -join '; ')"
    }
}

# The commands that make such a VM whole where it is now: its start when it ran before, and its cluster role when it had
# one. They are printed for whoever repairs it by hand; the wizard runs none of them here.
function Get-AcrossLeftCommands {
    param($Scan, $Now)
    $id = ConvertTo-QuotedLiteral "$($Now.Entry.id)"
    $run = @()
    if ("$($Now.Entry.state)" -eq 'Running' -and "$($Now.Vm.State)" -ne 'Running') {
        $on = ''
        if ($Now.At -ne 'here') { $on = " -ComputerName $(ConvertTo-QuotedLiteral "$($Now.Node.Fqdn)")" }
        $run += "Start-VM -VM (Get-VM -Id $id$on)"
    }
    if ($Now.At -eq 'here') { return $run }
    $name = "$($Now.Entry.fromCluster)"
    if ($Now.At -eq 'destination') { $name = "$($Now.Entry.toCluster)" }
    $cluster = @(@($Scan.From, $Scan.To) | Where-Object { "$($_.Name)" -eq $name })[0]
    if ("$($Now.Entry.role)" -and -not $Now.Vm.IsClustered) {
        $run += "Add-ClusterVirtualMachineRole -Cluster $(ConvertTo-QuotedLiteral "$($cluster.Address)") -VMId $id"
    }
    return $run
}

# How such a VM is moved after all, when it is still on the cluster that it was to leave: in the list of this run, or of
# one that names the two clusters the other way round, or of one in which its node takes part again. Nothing is said of files
# whose owner is not known, and nobody is told to delete a file that is not known as a part of the copy.
function Get-AcrossLeftGo {
    param($Scan, $Now)
    $entry = $Now.Entry
    if ($Now.At -ne 'source' -or -not $Now.Clear -or $Now.Files.Of -eq 'unknown') { return }
    $go = 'To move it now: '
    $stops = 'its check stops a move into a folder that holds files'
    if ($Now.Files.Of -eq 'copy' -and -not "$($Now.Files.Say)") {
        $go += "delete the part of its copy in $($entry.toFolder) on $(Get-AcrossEnd -Now $Now -End 'To') first ($stops), then "
    }
    elseif (@('copy', 'other', 'kept', 'foreign') -contains "$($Now.Files.Of)") {
        $go += "choose another volume in task 16.2 than that of $($entry.toFolder) ($stops), then "
    }
    if ("$($Now.Node.Why)") { return "${go}start this step again once $($Now.Node.Name) takes part in it ($($Now.Node.Why))." }
    if ("$($Scan.From.Name)" -eq "$($entry.fromCluster)") { return "${go}mark it in the list." }
    return "${go}start this step again, and name $($entry.fromCluster) as the cluster that the VMs leave."
}

# What is to be done first where it is not known where the VM is: a planned VM is left, a cluster has a role for it that no node
# shows, a computer could not be asked, or the VM is nowhere.
function Get-AcrossLeftFirst {
    param($Scan, $Now)
    $entry = $Now.Entry
    foreach ($name in @($Now.Where.Planned | Where-Object { $_ })) {
        $node = @(@($Scan.From.Nodes) + @($Scan.To.Nodes) | Where-Object { "$($_.Name)" -eq "$name" })[0]
        "To discard the planned VM on ${name}: $(Get-MovePlannedHandText -Id "$($entry.id)" -Fqdn "$($node.Fqdn)")"
        $script:MovePlannedHandAfter
    }
    $held = @($Now.Where.Held | Where-Object { $_ -and -not "$($_.Why)" })
    foreach ($one in $held) {
        $then = 'it may run there'
        if ($one.Stopped) { $then = 'it is there again once that role is started' }
        "Look at its role '$($one.Name)' in $($one.Cluster) first, and do not start $($entry.name) anywhere else: $then."
    }
    if (@(Get-AcrossLeftBlind -Now $Now).Count -gt $held.Count) {
        "Start this step again when every computer answers. Do not start $($entry.name) before: it may run on one that could not be asked. " +
        'A node that is gone for good is taken out of its cluster first: this step asks every node that a cluster names.'
    }
    elseif ($held.Count -eq 0 -and @(Get-MovePlaces -Where $Now.Where).Count -eq 0) { Get-AcrossLeftNowhere -Now $Now }
}

# What is said of a VM that is on no computer: what became of it, and where its files may lie. A VM without a cluster role is known to its
# server alone: when that server was taken out of its cluster and installed again (Lost), nobody names the VM any more, and its files are
# there all the same, on the volumes of that cluster.
function Get-AcrossLeftNowhere {
    param($Now)
    $entry = $Now.Entry
    $from = Get-AcrossEnd -Now $Now -End 'From'
    $copy = "or in $($entry.toFolder) on $(Get-AcrossEnd -Now $Now -End 'To')."
    if (-not $Now.Lost) {
        return "It was deleted, or it was moved to a place that this step does not ask. Its files may lie in $($entry.fromFolder) on $from, $copy"
    }
    return ("It was on $from when that run was cut off, and $($Now.Lost). Unless somebody deleted or moved it, only the list that named it is gone, " +
        "with the system of that server, and its files are there: look in $($entry.fromFolder) on $($entry.fromCluster), through a node that " +
        "it shows as up, $copy")
}

# What is to be looked at where the VM is on two places, and whose the files in the folder of the copy are when they are of a VM.
function Get-AcrossLeftLook {
    param($Now)
    $entry = $Now.Entry
    $two = @(Get-MovePlaces -Where $Now.Where).Count -gt 1
    $move = "from $(Get-AcrossEnd -Now $Now -End 'From') to $(Get-AcrossEnd -Now $Now -End 'To')"
    if ($two) { "Look at each of them before one is started: it was to go $move." }
    if ($Now.Files.Of -eq 'other') { "The files in $($entry.toFolder) belong to $($Now.Files.Say): they are no part of a copy." }
    if ($Now.Files.Of -eq 'foreign') { "The files in $($entry.toFolder) are not known as a part of its copy: $($Now.Files.Say)." }
    if ($two -and $Now.Files.Of -eq 'own') {
        "The files in $($entry.toFolder) belong to the VM that is registered in $($entry.toCluster): they are no part of a copy."
    }
}

# What can be done about such a move, as lines: what comes first, then move the VM now, or leave it where it is, with the
# commands; and what its old cluster role carried, from the record (no other place holds that any more).
function Get-AcrossLeftDo {
    param($Scan, $Now)
    Get-AcrossLeftFirst -Scan $Scan -Now $Now
    Get-AcrossLeftLook -Now $Now
    Get-AcrossLeftGo -Scan $Scan -Now $Now
    if ($Now.Later -or @('source', 'destination', 'here') -notcontains $Now.At) { return }
    $sure = @(Get-AcrossLeftBlind -Now $Now).Count -eq 0
    $run = @()
    if ($sure) { $run = @(Get-AcrossLeftCommands -Scan $Scan -Now $Now) }
    $there = 'this server'
    if ($Now.Node) { $there = "$($Now.Node.Name)" }
    if ($run.Count -gt 0) { "To leave it on ${there}: $($run -join '; ')" }
    if ($Now.Set) { "$(Get-AcrossSetSaid -Now $Now)." }
    if (-not $sure) { return }
    $old = Get-AcrossOldSaid -Now $Now
    if ($old) { $old }
}

# The lines of such a move. When nothing is left of it, its entry is closed in the record, and one line says so. A move
# between two other clusters is only named.
function Write-AcrossLeftOne {
    param($Scan, $Now)
    $entry = $Now.Entry
    $move = "from $(Get-AcrossEnd -Now $Now -End 'From') to $(Get-AcrossEnd -Now $Now -End 'To')"
    $head = "An earlier run began to move $($entry.name) $move on $($entry.startedAt) and did not end."
    if ($Now.At -eq 'other') {
        $say = "Name $($entry.fromCluster) and $($entry.toCluster) in task 16.2, and this step says what is left of it, also when one of them is gone."
        if (-not $Now.Later) { Write-Line 'WARN' "$head $say" }
        return
    }
    if ($Now.Clear -and @(Get-AcrossLeftItems -Now $Now).Count -eq 0) { Close-AcrossLeft -Now $Now -Head $head; return }
    Write-Line 'WARN' "$head $(Get-AcrossLeftSaid -Now $Now)."
    foreach ($line in @(Get-AcrossLeftDo -Scan $Scan -Now $Now)) { Write-LineCommand 'INFO' "$line" }
}

# Where the VM of such a move is now, and what is left of the move, as a sentence without its full stop.
function Get-AcrossLeftSaid {
    param($Now)
    $say = "It is $(Get-MoveWhereText -Where $Now.Where) now"
    $items = @(Get-AcrossLeftItems -Now $Now)
    if ($items.Count -gt 0) { $say += ": $($items -join '; ')" }
    return $say
}

# What earlier runs of this step began and did not end. An entry that was closed in this run is not said again. A record that
# cannot be read is said first: nothing is known of such moves then, and none can be made (it is never written over).
function Write-AcrossLeft {
    param($Scan)
    if ($Scan.Doubt) { Write-Line 'WARN' "$($Scan.Doubt). Until then no VM is moved, and nobody knows whether an earlier run left one half done." }
    foreach ($now in @($Scan.Left | Where-Object { $_ -and -not $_.Closed })) { Write-AcrossLeftOne -Scan $Scan -Now $now }
}

# The line before the copy of task V.3: what a window that closes during the copy leaves, and where that is said.
function Get-AcrossBreakText {
    param($Ctx)
    $role = ''
    if ($Ctx.RoleRemoved) { $role = ' and without its cluster role' }
    return ("If this window closes during the copy, $($Ctx.Name) stays on $($Ctx.Node.Name), whole, off$role. The next run of this step says " +
        'what is left of the move, and what to do.')
}

# A copy that was broken off with Ctrl+C: where the VM is, by how far the copy was (the words of step 5), and that
# its cluster role is gone. Written while the run is being stopped, so it reads no server.
function Write-AcrossBroken {
    param($Ctx, $Run)
    $how = Get-MoveCopyOffText -State "$($Ctx.StateBefore)" -Off "$($Run.Off)"
    $at = $script:MoveCopyBrokenAt["$($Run.Stage)"] -f "$($Ctx.Node.Name)", "$($Ctx.StateBefore)", "$($Ctx.Scan.Node.Name)", "$($Run.Off)", $how
    Write-Line 'WARN' "The copy was broken off. $($Ctx.Name) $at."
    $role = ''
    if ($Ctx.RoleRemoved) { $role = "Its cluster role in $($Ctx.Scan.From.Name) was removed by task V.2. " }
    Write-Line 'WARN' "${role}Start this step again: it says what is left of the move, and what to do."
}
