# What an earlier run of step 16 began and did not end: its window was closed, or this server restarted, while a VM
# was being moved, and the entry of that VM in the record still says "started" (Across/Record.ps1). By then its
# cluster role may be gone (task V.2), the VM may be shut down (task V.3), and a part of its copy may lie in its folder
# on the other cluster. The scan reads all of that now, and the step says it in three places: at the VM in the list and
# on the page, in the check of the VM (task V.1), and in lines with the commands right before the VMs are marked.
# Nothing is changed for the VM here: these are words. An entry is closed once nothing is left of it.
#   Entry, Later   the entry, and whether a later run of this step ended a move of the same VM (Get-MovesCutOff)
#   At             where its VM is now: source or destination (whole on a node of the cluster that it was to leave, or
#                  of the one that was to take it), here (on this server), unclear (on two places, on none, or a
#                  computer could not be asked), or other (this run does not read both clusters of the entry)
#   Where, Node, Vm, Files   where it was found, that node, the VM as Hyper-V shows it, and the folder that its copy
#                  was to fill: none (no file that is not the VM's own), files, or unread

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
    $now = @{ Entry = $entry; Later = [bool]$Open.Later; At = 'other'; Where = $null; Node = $null; Vm = $null; Files = 'none' }
    $side = @{ "$($Scan.From.Name)" = $Scan.From; "$($Scan.To.Name)" = $Scan.To }
    $from = $side["$($entry.fromCluster)"]
    $to = $side["$($entry.toCluster)"]
    if (-not $from -or -not $to) { return $now }
    $nodes = @(Get-AcrossUsable -Cluster $from) + @(Get-AcrossUsable -Cluster $to)
    $now.Where = Find-MoveVM -Id "$($entry.id)" -Nodes $nodes
    $places = @(Get-MovePlaces -Where $now.Where)
    $now.At = 'unclear'
    if ($places.Count -eq 1 -and @($now.Where.Unread).Count -eq 0 -and @($now.Where.Planned).Count -eq 0) {
        $now.At = 'here'
        $now.Node = @($nodes | Where-Object { "$($_.Name)" -eq "$($places[0])" })[0]
        if ($now.Node) { $now.At = 'source' }
        if ($now.Node -and @($to.Nodes | ForEach-Object { "$($_.Name)" }) -contains "$($now.Node.Name)") { $now.At = 'destination' }
        $now.Vm = Get-MoveVM -Id "$($entry.id)" -Fqdn "$($now.Node.Fqdn)"
    }
    $now.Files = Get-AcrossLeftFolder -Now $now -To (@($nodes | Where-Object { "$($_.Name)" -eq "$($entry.toNode)" })[0])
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
    foreach ($now in @($Scan.Left | Where-Object { $_ -and $_.At -eq 'unclear' })) {
        $open["$($now.Entry.id)"] = ("a run of this step began to move it on $($now.Entry.startedAt) and did not end: it is " +
            "$(Get-MoveWhereText -Where $now.Where) now. Look at it before it is moved again")
    }
    return $open
}

# What is left of such a move, one text for each thing: the VM is off and ran before, its cluster role is gone, a part
# of its copy lies in the folder that it was to fill. None when nothing is left. After a later run that ended a move
# of the same VM only the folder counts: that run said the rest.
function Get-AcrossLeftItems {
    param($Now)
    $entry = $Now.Entry
    $items = @()
    if (-not $Now.Later -and @('source', 'destination') -contains $Now.At) {
        $state = "$($Now.Vm.State)"
        if ("$($entry.state)" -eq 'Running' -and $state -ne 'Running') { $items += "it is $($state.ToLowerInvariant()) (it ran before)" }
        $role = "it has no cluster role in $($entry.toCluster)"
        if ($Now.At -eq 'source') { $role = "its cluster role in $($entry.fromCluster) is gone (that run removed it)" }
        if ("$($entry.role)" -and -not $Now.Vm.IsClustered) { $items += $role }
    }
    if ($Now.Files -eq 'files') { $items += "a part of its copy lies in $($entry.toFolder) on $($entry.toNode)" }
    if ($Now.Files -eq 'unread') { $items += "$($entry.toFolder) on $($entry.toNode) could not be looked at for a part of its copy" }
    return $items
}

# The warning for a VM of the list that such a run left: what it began, and what is left of that. The VM can be marked.
function Get-AcrossLeftWarn {
    param($Scan, $Row)
    foreach ($now in @($Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq "$($Row.id)" -and $_.At -ne 'unclear' })) {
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
        $run += "Start-VM -VM (Get-VM -Id $id -ComputerName $(ConvertTo-QuotedLiteral "$($Now.Node.Fqdn)"))"
    }
    $name = "$($Now.Entry.fromCluster)"
    if ($Now.At -eq 'destination') { $name = "$($Now.Entry.toCluster)" }
    $cluster = @(@($Scan.From, $Scan.To) | Where-Object { "$($_.Name)" -eq $name })[0]
    if ("$($Now.Entry.role)" -and -not $Now.Vm.IsClustered) {
        $run += "Add-ClusterVirtualMachineRole -Cluster $(ConvertTo-QuotedLiteral "$($cluster.Address)") -VMId $id"
    }
    return $run
}

# What can be done about such a move, as lines: move the VM now, or leave it where it is, with the commands; and what
# its old cluster role carried, from the record (no other place holds that any more).
function Get-AcrossLeftDo {
    param($Scan, $Now)
    $entry = $Now.Entry
    $clear = "delete the part of its copy in $($entry.toFolder) on $($entry.toNode)"
    if ($Now.At -eq 'source') {
        $first = 'To move it now: '
        if ($Now.Files -eq 'files') { $first += "$clear first (its check stops a move into a folder that holds files), then " }
        "${first}mark it in the list."
    }
    if ($Now.Later -or @('source', 'destination') -notcontains $Now.At) { return }
    $run = @(Get-AcrossLeftCommands -Scan $Scan -Now $Now)
    if ($run.Count -gt 0) { "To leave it on $($Now.Node.Name): $($run -join '; ')" }
    if ($run.Count -gt 0 -and $entry.group) { "Its old cluster role carried: $(Get-MoveGroupCarries -Group $entry.group)." }
    if ($Now.At -eq 'destination') {
        "Its old disk files may still lie in $($entry.fromFolder) on $($entry.fromNode): look there once you have seen the VM work."
    }
}

# The lines of such a move, or none when nothing is left of it: then its entry is closed in the record, and one line
# says so. A move between two other clusters is only named.
function Write-AcrossLeftOne {
    param($Scan, $Now)
    $entry = $Now.Entry
    $head = "An earlier run began to move $($entry.name) from $($entry.fromNode) to $($entry.toNode) on $($entry.startedAt) and did not end."
    if ($Now.At -eq 'other') {
        $say = "Name $($entry.fromCluster) and $($entry.toCluster) in task 16.2, and this step says what is left of it."
        if (-not $Now.Later) { Write-Line 'WARN' "$head $say" }
        return
    }
    $items = @(Get-AcrossLeftItems -Now $Now)
    if ($items.Count -eq 0 -and $Now.At -ne 'unclear') {
        Close-AcrossEntry -Entry $entry -Result "cut off; nothing of it is left: it is $(Get-MoveWhereText -Where $Now.Where)"
        Write-Line 'WARN' "$head It is $(Get-MoveWhereText -Where $Now.Where) now, and nothing of that move is left: its entry in the record is closed."
        return
    }
    $say = "It is $(Get-MoveWhereText -Where $Now.Where) now"
    if ($items.Count -gt 0) { $say += ": $($items -join '; ')" }
    Write-Line 'WARN' "$head $say."
    foreach ($line in @(Get-AcrossLeftDo -Scan $Scan -Now $Now)) { Write-Line 'INFO' "$line" }
}

# What earlier runs of this step began and did not end, right before the VMs are marked.
function Write-AcrossLeft {
    param($Scan)
    foreach ($now in @($Scan.Left | Where-Object { $_ })) { Write-AcrossLeftOne -Scan $Scan -Now $now }
}

# Whose files stop the move of a VM into its folder, as the end of that reason, when a record of the wizard knows them:
# the part of a copy that a run of this step left when it was cut off, or the old disk files that an earlier move of
# this VM kept there (the record of this step, and that of step 5). '' when neither knows them. A file in the folder that is
# not one of these is named: it is not to be deleted with them.
function Get-AcrossFolderHint {
    param($Ctx, $Plan)
    $folder = "$($Plan.Folder)".TrimEnd('\')
    $leaf = { param($path) ("$path" -split '\\')[-1] }
    $cut = @($Ctx.Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq $Ctx.Id -and "$($_.Entry.toFolder)".TrimEnd('\') -eq $folder })[0]
    $who = 'They are old disk files that an earlier move of it kept there'
    $moves = @((Read-AcrossRecord).Moves) + @((Read-MoveRecord).Moves)
    $mine = @($moves | Where-Object { $_ -and "$($_.id)" -eq $Ctx.Id } | ForEach-Object { $_.kept } |
            Where-Object { "$_".StartsWith("$folder\", [StringComparison]::OrdinalIgnoreCase) } | ForEach-Object { & $leaf $_ })
    if ($cut) {
        $who = "They are the part of its copy that the run of $($cut.Entry.startedAt) left when it was cut off"
        $mine += @($Ctx.Row.files | ForEach-Object { & $leaf $_.Path })
    }
    if ($mine.Count -eq 0) { return '' }
    $all = @((Get-NodeFolderFiles -Fqdn "$($Ctx.Scan.Node.Fqdn)" -Path $folder -Max 200).Files)
    $other = @($all | Where-Object { $mine -notcontains "$_" -and "$_" -notlike "$($Ctx.Id).*" })
    if ($other.Count -gt 0) { return "$who, but not $($other -join ', '): delete only what is no longer needed, then run this step again" }
    return "${who}: delete them there, then run this step again"
}

# The reasons of task V.1 with that hint at the end of the one that names the files in the folder.
function Add-AcrossFolderHint {
    param([object[]]$Reasons, [string]$Hint)
    foreach ($why in @($Reasons)) {
        if ($Hint -and "$why" -like 'the folder for it on * holds files*') { "$why. $Hint" } else { $why }
    }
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
