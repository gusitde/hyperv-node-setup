# What an earlier run of step 16 that was cut off means for the next move of the same VM, and for its folder there. That run
# had shut the VM down and removed its cluster role, so the VM is off and without a role now: neither was meant. The next
# run goes on with what the record holds of it. The role that it makes gets the old name, what it lacks of the old one is
# named, a VM that is not moved is offered back to the care of its cluster, and the new entry of the record says again that
# the VM ran and had a role: when this run is cut off too, the one after it still knows.
#   Ctx.Cut        the entry of that run, or $null
#   Ctx.RoleLost   the VM has no role now, for that run removed it. Ctx.Role.Group then holds the role from the record
#   Ctx.Runs       task V.6 has started the VM on the node that took it

# The entry of the last run that began to move this VM between these two clusters and did not end, or $null.
function Get-AcrossCut {
    param($Ctx)
    $mine = @($Ctx.Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq $Ctx.Id -and -not $_.Later -and -not $_.Closed -and $_.At -ne 'other' })
    if ($mine.Count -eq 0) { return $null }
    return $mine[-1].Entry
}

# Why the VM of such a run is not moved while a node could not be asked for it (task V.1), or nothing: that run may have
# registered it there, and it may run there. For a VM of which no move was cut off, task V.1 only names the node.
function Get-AcrossUnaskedReason {
    param($Ctx)
    $cut = Get-AcrossCut -Ctx $Ctx
    $blind = @(Get-AcrossUnaskedSaid -Unasked $Ctx.Unasked)
    if ($cut -and $blind.Count -gt 0) { "the run of $($cut.startedAt) was cut off while it moved this VM, and $($blind -join ', and ')" }
}

# Takes over what that run left, once task V.1 has read the VM and its role as they are now.
function Set-AcrossCarried {
    param($Ctx)
    $Ctx.Cut = Get-AcrossCut -Ctx $Ctx
    $Ctx.RoleLost = ($null -ne $Ctx.Cut -and "$($Ctx.Role.State)" -eq 'none' -and [bool]"$($Ctx.Cut.role)")
    if (-not $Ctx.RoleLost) { return }
    $group = $Ctx.Cut.group
    if (-not $group) { $group = [ordered]@{ name = "$($Ctx.Cut.role)" } }
    $Ctx.Role = @{ State = 'none'; Why = ''; Group = $group }
}

# Whether it is known what a cluster role carried, and not only its name: version 2.7.0 noted the name alone. Every role
# that is read has a priority.
function Test-AcrossRoleFacts {
    param($Group)
    return ($null -ne $Group -and "$($Group.Priority)" -ne '')
}

# The state that the new entry of the record names: the one before anything was done to the VM.
function Get-AcrossStateFirst {
    param($Ctx)
    if ("$($Ctx.Cut.state)" -eq 'Running') { return 'Running' }
    return "$($Ctx.StateBefore)"
}

# The name of the role that is made for the VM: that of its old role, or its own when it had none.
function Get-AcrossRoleName {
    param($Ctx)
    if ($Ctx.Role -and $Ctx.Role.Group -and "$($Ctx.Role.Group.Name)") { return "$($Ctx.Role.Group.Name)" }
    return "$($Ctx.Name)"
}

# Why the VM has no role in the cluster that it is on, for the texts of task R.1.
function Get-AcrossRoleWhy {
    param($Ctx)
    if ($Ctx.RoleLost) { return "its role was removed by the run of $($Ctx.Cut.startedAt), which was cut off" }
    return 'its role was removed for a move that did not happen'
}

# The end of the line of a VM that is still off because of that run, moved or not, or ''. A later run takes that move as
# open for as long as this stands in the record (Test-MoveSettled in Start/ChapterTwo.ps1 knows these words).
function Get-AcrossOffEnd {
    param($Ctx)
    if ("$($Ctx.Cut.state)" -ne 'Running' -or "$($Ctx.StateBefore)" -eq 'Running' -or $Ctx.Runs) { return '' }
    return "; it is still $("$($Ctx.StateBefore)".ToLowerInvariant()): it ran until the run of $($Ctx.Cut.startedAt) was cut off"
}

# The moves of earlier runs that are still open between these two clusters, as lines of the page: L-1, L-2, ... A record that
# could not be read is one line.
function Get-AcrossLeftLines {
    param($Scan)
    if ($Scan.Doubt) {
        $do = 'Look at that file and move it aside, then run the scan again: no VM is moved until then.'
        return (New-ChapterTwoLine -Id 'L-1' -Text 'The record of earlier moves was read' -Result 'NOT CHECKED' -Found "$($Scan.Doubt)" -Do $do)
    }
    $n = 0
    foreach ($now in @($Scan.Left | Where-Object { $_ -and -not $_.Closed -and $_.At -ne 'other' })) {
        $n++
        $entry = $now.Entry
        $text = "The move of $($entry.name) from $($entry.fromNode) to $($entry.toNode) that began on $($entry.startedAt) has ended"
        $do = @(Get-AcrossLeftDo -Scan $Scan -Now $now) -join ' '
        New-ChapterTwoLine -Id "L-$n" -Text $text -Result 'MISSING' -Found "It did not end. $(Get-AcrossLeftSaid -Now $now)" -Do $do
    }
}

# The end of the sentence of task 16.2 about these moves, or ''.
function Get-AcrossLeftEnd {
    param($Scan)
    if ($Scan.Doubt) { return '; the record of earlier moves could not be read' }
    $names = @($Scan.Left | Where-Object { $_ -and -not $_.Closed -and $_.At -ne 'other' } | ForEach-Object { "$($_.Entry.name)" } | Select-Object -Unique)
    if ($names.Count -eq 0) { return '' }
    return "; an earlier move did not end, and something is left of it: $($names -join ', ')"
}

# The old disk files of this VM that an earlier move kept in a folder of the cluster that takes it now, by their names: from
# the record of this step (the move left that cluster) and from that of step 5 (it left a node of that cluster). The same
# folder on another cluster holds other files, and may hold the VM of today.
function Get-AcrossKeptNames {
    param($Ctx, [string]$Folder)
    $to = $Ctx.Scan.To
    $nodes = @($to.Nodes | ForEach-Object { "$($_.Name)" })
    $moves = @((Read-AcrossRecord).Moves | Where-Object { "$($_.fromCluster)" -eq "$($to.Name)" })
    $moves += @((Read-MoveRecord).Moves | Where-Object { $nodes -contains ("$($_.from)" -split '\.')[0] })
    $paths = @($moves | Where-Object { "$($_.id)" -eq $Ctx.Id } | ForEach-Object { $_.kept } | Where-Object { $_ })
    return @($paths | Where-Object { "$_".StartsWith("$Folder\", [StringComparison]::OrdinalIgnoreCase) } | ForEach-Object { ("$_" -split '\\')[-1] })
}

# Whose files stop the move of a VM into its folder, as the end of that reason, when a record of the wizard knows them:
# the part of a copy that a run of this step left when it was cut off, or the old disk files that an earlier move of
# this VM kept there. '' when neither knows them. A file in the folder that is not one of these is named: it is not to be
# deleted with them.
function Get-AcrossFolderHint {
    param($Ctx, $Plan)
    $folder = "$($Plan.Folder)".TrimEnd('\')
    $mine = @(Get-AcrossKeptNames -Ctx $Ctx -Folder $folder)
    $who = 'They are old disk files that an earlier move of it kept there'
    $cut = @($Ctx.Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq $Ctx.Id -and "$($_.Entry.toCluster)" -eq "$($Ctx.Scan.To.Name)" } |
            Where-Object { "$($_.Entry.toFolder)".TrimEnd('\') -eq $folder })[0]
    if ($cut) {
        $who = "They are the part of its copy that the run of $($cut.Entry.startedAt) left when it was cut off"
        $mine += @($Ctx.Row.files | ForEach-Object { ("$($_.Path)" -split '\\')[-1] })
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
