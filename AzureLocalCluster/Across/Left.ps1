# What an earlier run of step 16 began and did not end: its window was closed, or this server restarted, while a VM
# was being moved, and the entry of that VM in the record still says "started" (Across/Record.ps1). By then its
# cluster role may be gone (task V.2), the VM may be shut down (task V.3), and a part of its copy may lie in its folder
# on the other cluster. The scan reads all of that now, and the step says it wherever somebody may look: in lines with the
# commands in task 16.2 (also when no VM is marked after it) and again right before the VMs are marked, at the VM in the
# list, on the page, and in the check of the VM (task V.1).
# Nothing is changed for the VM here: these are words. An entry is closed once nothing is left of it, or by an answer
# (Across/LeftEnd.ps1).
#   Entry, Later   the entry, and whether a later run of this step moved the same VM (Get-MovesCutOff)
#   Closed         its entry was closed in this run
#   At             where its VM is now: source or destination (on a node of the cluster that it was to leave, or of the
#                  one that was to take it), here (on this server), unclear (on two places, or on none), or other (this
#                  run does not read both clusters of the entry)
#   Clear          whether that is all: every computer was asked, and no planned VM of it is left (a copy that Hyper-V
#                  read and never imported). Only such a VM is offered again
#   Where, Node, Vm, Files   where it was found, that node, the VM as Hyper-V shows it, and the folder that its copy
#                  was to fill: none (no file that is not the VM's own), files, or unread
#   Old            its old disk files, when it had reached the other cluster (Get-AcrossLeftOld)

# The folder that the copy of an entry was to fill, as it is now ($Now as Read-AcrossLeftOne builds it; $To: the node
# that was to take the VM). The files of a VM that is there, in that folder, are its own.
function Get-AcrossLeftFolder {
    param($Now, $To)
    $folder = "$($Now.Entry.toFolder)".TrimEnd('\')
    if ($Now.At -eq 'destination' -and "$($Now.Vm.Path)".TrimEnd('\') -eq $folder) { return 'none' }
    if (-not $To) { return 'unread' }
    $state = "$((Get-NodeFolderFiles -Fqdn "$($To.Fqdn)" -Path $folder).State)"
    if (@('none', 'empty') -contains $state) { return 'none' }
    return $state
}

# What both clusters show now of one entry that a run left open (Get-MovesCutOff).
function Read-AcrossLeftOne {
    param($Scan, $Open)
    $entry = $Open.Entry
    $now = @{ Entry = $entry; Later = [bool]$Open.Later; Closed = $false; At = 'other'; Clear = $false; Where = $null; Node = $null; Vm = $null
        Files = 'none'; Old = @() }
    $side = @{ "$($Scan.From.Name)" = $Scan.From; "$($Scan.To.Name)" = $Scan.To }
    $from = $side["$($entry.fromCluster)"]
    $to = $side["$($entry.toCluster)"]
    if (-not $from -or -not $to) { return $now }
    $nodes = @(Get-AcrossUsable -Cluster $from) + @(Get-AcrossUsable -Cluster $to)
    $now.Where = Find-MoveVM -Id "$($entry.id)" -Nodes $nodes
    $places = @(Get-MovePlaces -Where $now.Where)
    $now.At = 'unclear'
    $now.Clear = ($places.Count -eq 1 -and @($now.Where.Unread).Count -eq 0 -and @($now.Where.Planned).Count -eq 0)
    if ($places.Count -eq 1) {
        $now.At = 'here'
        $now.Node = @($nodes | Where-Object { "$($_.Name)" -eq "$($places[0])" })[0]
        if ($now.Node) { $now.At = 'source' }
        if ($now.Node -and @($to.Nodes | ForEach-Object { "$($_.Name)" }) -contains "$($now.Node.Name)") { $now.At = 'destination' }
        $now.Vm = Get-MoveVM -Id "$($entry.id)" -Fqdn "$($now.Node.Fqdn)"
    }
    $now.Files = Get-AcrossLeftFolder -Now $now -To (@($nodes | Where-Object { "$($_.Name)" -eq "$($entry.toNode)" })[0])
    $now.Old = @(Get-AcrossLeftOld -Now $now -From (@($nodes | Where-Object { "$($_.Name)" -eq "$($entry.fromNode)" })[0]))
    return $now
}

# Every move that an earlier run of this step began and did not end, each as both clusters show it now.
function Read-AcrossLeft {
    param($Scan)
    return @(Get-MovesCutOff -Moves @((Read-AcrossRecord).Moves) | ForEach-Object { Read-AcrossLeftOne -Scan $Scan -Open $_ })
}

# By the id of the VM: why a VM that such a run left is not offered at all. It is not found on exactly one computer
# now (it is on two, on none, or one could not be asked, or a copy that was read and never imported is left). A VM
# that is on one node alone is whole there: it is offered again, with a warning (Get-AcrossLeftWarn).
function Get-AcrossOpenById {
    param($Scan)
    $open = @{}
    foreach ($now in @($Scan.Left | Where-Object { $_ -and -not $_.Closed -and $_.At -ne 'other' -and -not $_.Clear })) {
        $open["$($now.Entry.id)"] = ("a run of this step began to move it on $($now.Entry.startedAt) and did not end: it is " +
            "$(Get-MoveWhereText -Where $now.Where) now. Look at it before it is moved again")
    }
    return $open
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
    foreach ($name in @($Now.Where.Unread | Where-Object { $_ })) { $items += "$name could not be asked whether it is there too" }
    if ($Now.Files -eq 'files') { $items += "a part of its copy lies in $($entry.toFolder) on $($entry.toNode)" }
    if ($Now.Files -eq 'unread') { $items += "$($entry.toFolder) on $($entry.toNode) could not be looked at for a part of its copy" }
    return $items
}

# The warning for a VM of the list that such a run left: what it began, and what is left of that. The VM can be marked.
function Get-AcrossLeftWarn {
    param($Scan, $Row)
    $mine = @($Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq "$($Row.id)" -and -not $_.Closed })
    foreach ($now in @($mine | Where-Object { $_.Clear -or $_.At -eq 'other' })) {
        $began = "an earlier run began to move it to $($now.Entry.toNode) on $($now.Entry.startedAt) and did not end"
        $items = @(Get-AcrossLeftItems -Now $now)
        if ($items.Count -gt 0) { "${began}: $($items -join '; ')" }
        elseif ($now.At -eq 'other' -and -not $now.Later) { $began }
    }
}

# When the run began that shut a VM down for its copy and was cut off then, or '': nobody meant that VM to be off, and
# task V.6 says so before it asks whether the VM is started.
function Get-AcrossOffSince {
    param($Ctx)
    $cut = @($Ctx.Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq $Ctx.Id -and -not $_.Later -and "$($_.Entry.state)" -eq 'Running' })[0]
    if ($cut) { return "$($cut.Entry.startedAt)" }
    return ''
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
# one that names the two clusters the other way round.
function Get-AcrossLeftGo {
    param($Scan, $Now)
    $entry = $Now.Entry
    if ($Now.At -ne 'source' -or -not $Now.Clear) { return }
    $go = 'To move it now: '
    if ($Now.Files -eq 'files') {
        $go += "delete the part of its copy in $($entry.toFolder) on $($entry.toNode) first (its check stops a move into a folder that holds files), then "
    }
    if ("$($Scan.From.Name)" -eq "$($entry.fromCluster)") { return "${go}mark it in the list." }
    return "${go}start this step again, and name $($entry.fromCluster) as the cluster that the VMs leave."
}

# What is to be done first where a computer could not be asked, a planned VM is left, or the VM is on two places or on none.
function Get-AcrossLeftFirst {
    param($Scan, $Now)
    $entry = $Now.Entry
    $places = @(Get-MovePlaces -Where $Now.Where)
    foreach ($name in @($Now.Where.Planned | Where-Object { $_ })) {
        $node = @(@($Scan.From.Nodes) + @($Scan.To.Nodes) | Where-Object { "$($_.Name)" -eq "$name" })[0]
        "To discard the planned VM on ${name}: $(Get-MovePlannedHandText -Id "$($entry.id)" -Fqdn "$($node.Fqdn)")"
        $script:MovePlannedHandAfter
    }
    if (@($Now.Where.Unread | Where-Object { $_ }).Count -gt 0) {
        "Start this step again when every computer answers. Do not start $($entry.name) before: it may run on one that could not be asked."
    }
    elseif ($places.Count -eq 0) {
        "It was deleted, or it was moved to a place that this step does not ask. Its files may lie in $($entry.fromFolder) on $($entry.fromNode), " +
        "or in $($entry.toFolder) on $($entry.toNode)."
    }
    if ($places.Count -gt 1) { "Look at each of them before one is started: it was to go from $($entry.fromNode) to $($entry.toNode)." }
}

# What can be done about such a move, as lines: what comes first, then move the VM now, or leave it where it is, with the
# commands; and what its old cluster role carried, from the record (no other place holds that any more).
function Get-AcrossLeftDo {
    param($Scan, $Now)
    $entry = $Now.Entry
    Get-AcrossLeftFirst -Scan $Scan -Now $Now
    Get-AcrossLeftGo -Scan $Scan -Now $Now
    if ($Now.Later -or @('source', 'destination', 'here') -notcontains $Now.At) { return }
    if (@($Now.Where.Unread | Where-Object { $_ }).Count -gt 0) { return }
    $run = @(Get-AcrossLeftCommands -Scan $Scan -Now $Now)
    $there = 'this server'
    if ($Now.Node) { $there = "$($Now.Node.Name)" }
    if ($run.Count -gt 0) { "To leave it on ${there}: $($run -join '; ')" }
    if ($Now.At -ne 'here' -and $run.Count -gt 0 -and $entry.group) { "Its old cluster role carried: $(Get-MoveGroupCarries -Group $entry.group)." }
    $old = Get-AcrossOldSaid -Now $Now
    if ($old) { $old }
}

# The lines of such a move. When nothing is left of it, its entry is closed in the record, and one line says so. A move
# between two other clusters is only named.
function Write-AcrossLeftOne {
    param($Scan, $Now)
    $entry = $Now.Entry
    $head = "An earlier run began to move $($entry.name) from $($entry.fromNode) to $($entry.toNode) on $($entry.startedAt) and did not end."
    if ($Now.At -eq 'other') {
        $say = "Name $($entry.fromCluster) and $($entry.toCluster) in task 16.2, and this step says what is left of it."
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

# What earlier runs of this step began and did not end. An entry that was closed in this run is not said again.
function Write-AcrossLeft {
    param($Scan)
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
