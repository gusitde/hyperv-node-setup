# What an earlier run of step 16 that was cut off means for the next move of the same VM. That run had shut the VM down and
# removed its cluster role, so the VM is off and without a role now: neither was meant. The next run goes on with what the
# record holds of it. The role that it makes gets the old name, what it lacks of the old one is named, a VM that is not moved is
# offered back to the care of its cluster, and the new entry of the record says again that the VM ran and had a role: when
# this run is cut off too, the one after it still knows.
#   Ctx.Cut        what such runs left (Get-AcrossCut), or $null
#   Ctx.RoleLost   the VM has no role now, for such a run removed it. Ctx.Role.Group then holds the role from the record
#   Ctx.Runs       task V.6 has started the VM on the node that took it

# What the runs that began to move this VM between these two clusters and did not end left of it, or $null: At (when the last
# of them began), Off (when the one began that shut it down, or ''), Role and Group (its cluster role and what that carried), and
# RoleAt (when the one began that removed it). There can be two of them: version 2.7.0 noted what the first one had left, the
# VM off and without a role, as if it had been so before. So each is taken from an entry that holds it.
function Get-AcrossCut {
    param($Ctx)
    $mine = @($Ctx.Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq $Ctx.Id -and -not $_.Later -and -not $_.Closed -and $_.At -ne 'other' })
    if ($mine.Count -eq 0) { return $null }
    $ran = @($mine | Where-Object { "$($_.Entry.state)" -eq 'Running' })
    $with = @($mine | Where-Object { "$($_.Entry.role)" })
    $cut = @{ At = "$($mine[-1].Entry.startedAt)"; Off = ''; Role = ''; Group = $null; RoleAt = '' }
    if ($ran.Count -gt 0) { $cut.Off = "$($ran[0].Entry.startedAt)" }
    if ($with.Count -gt 0) {
        $cut.Role = "$($with[-1].Entry.role)"
        $cut.Group = $with[-1].Entry.group
        $cut.RoleAt = "$($with[-1].Entry.startedAt)"
    }
    return $cut
}

# When the run began that shut a VM down for its copy and was cut off then, or '': nobody meant that VM to be off, and
# task V.6 says so before it asks whether the VM is started. Not for a move that an answer has settled: it is off on purpose.
function Get-AcrossOffSince {
    param($Ctx)
    return "$((Get-AcrossCut -Ctx $Ctx).Off)"
}

# What stops the move of a VM in what task V.1 read of where it is, besides two places and a computer that did not answer (the
# move engine names these), as sentences. A cluster that has a role for it and shows it on no node: its files lie there. A
# planned VM of it on another node than the one that takes it, where task V.3 asks for it. And, for a VM of a move that was cut
# off, a node that was not asked: that run may have registered it there, and it may run there. For any other VM task V.1 only
# names that node.
function Get-AcrossWhereReasons {
    param($Ctx, $Where)
    Get-AcrossHeldSaid -Held $Where.Held
    foreach ($name in @($Where.Planned | Where-Object { $_ -and "$_" -ne "$($Ctx.Scan.Node.Name)" })) {
        $node = @(@($Ctx.Scan.From.Nodes) + @($Ctx.Scan.To.Nodes) | Where-Object { "$($_.Name)" -eq "$name" })[0]
        "a planned VM of its id is on $name (a copy that Hyper-V read and never imported). To discard it: " +
        (Get-MovePlannedHandText -Id $Ctx.Id -Fqdn "$($node.Fqdn)")
    }
    $cut = Get-AcrossCut -Ctx $Ctx
    $blind = @(Get-AcrossUnaskedSaid -Unasked $Where.Unasked)
    if ($cut -and $blind.Count -gt 0) { "the run of $($cut.At) was cut off while it moved this VM, and $($blind -join ', and ')" }
}

# Takes over what such runs left, once task V.1 has read the VM and its role as they are now.
function Set-AcrossCarried {
    param($Ctx)
    $Ctx.Cut = Get-AcrossCut -Ctx $Ctx
    $Ctx.RoleLost = ("$($Ctx.Role.State)" -eq 'none' -and [bool]"$($Ctx.Cut.Role)")
    if (-not $Ctx.RoleLost) { return }
    $group = $Ctx.Cut.Group
    if (-not $group) { $group = [ordered]@{ name = "$($Ctx.Cut.Role)" } }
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
    if ("$($Ctx.Cut.Off)") { return 'Running' }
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
    if ($Ctx.RoleLost) { return "its role was removed by the run of $($Ctx.Cut.RoleAt), which was cut off" }
    return 'its role was removed for a move that did not happen'
}

# The end of the line of a VM that is still off because of that run, moved or not, or ''. A later run takes that move as
# open for as long as this stands in the record (Test-MoveSettled in Start/ChapterTwo.ps1 knows these words).
function Get-AcrossOffEnd {
    param($Ctx)
    if (-not "$($Ctx.Cut.Off)" -or "$($Ctx.StateBefore)" -eq 'Running' -or $Ctx.Runs) { return '' }
    return "; it is still $("$($Ctx.StateBefore)".ToLowerInvariant()): it ran until the run of $($Ctx.Cut.Off) was cut off"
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
        $move = "from $(Get-AcrossEnd -Now $now -End 'From') to $(Get-AcrossEnd -Now $now -End 'To')"
        $text = "The move of $($entry.name) $move that began on $($entry.startedAt) has ended"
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
