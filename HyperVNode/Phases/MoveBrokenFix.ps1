# The two repairs of a broken copy on the page of step 5 (Phases/MoveBroken.ps1), each asked on its
# own: the start of the VM at its source, and the removal of the files of the copy. Nothing else is
# changed, and a session that cannot ask only reads. A VM of flow I is on its node without its
# cluster role (I.2 took it off before the copy): when the page offers its role back ('Finish what was
# left', task R.1), the role comes first, and its start and then the removal are asked right after it,
# in the same pass (Request-MoveBrokenStartAfterRole), in the order of the WARN lines of the break.

# True when the VM of a mark is to be started again at its source: it is registered there and not at
# the destination (whole: the copy never took it off its source), it is off, and it ran before.
function Test-MoveBrokenStartDue {
    param($Now)
    return (-not $Now.Why -and $Now.Src -and -not $Now.Dst -and "$($Now.Src.State)" -eq 'Off' -and "$($Now.Mark.state)" -eq 'Running')
}

# True when the VM of a mark is on its node without its cluster role (flow I took it off at I.2, before
# the copy) and this page offers task R.1 for it ('Finish what was left', $Left: Get-MoveLeftRows).
function Test-MoveBrokenRoleOffered {
    param($Now, [object[]]$Left = @())
    if (-not $Now.Role -or @('role', 'unknown') -contains "$($Now.Role.State)") { return $false }
    return (@($Left | Where-Object { $_ -and $_.Offer -and "$($_.Entry.id)" -eq "$($Now.Mark.id)" }).Count -gt 0)
}

# True when something of a broken copy is left at its destination: a planned VM of its id, or a file.
function Test-MoveBrokenFilesLeft {
    param($Now)
    return ([bool]$Now.Planned -or @($Now.Files | Where-Object { $_.State -eq 'there' }).Count -gt 0)
}

# What comes first for a VM on a node without its cluster role, in the order it will be asked: its role
# by task R.1 when this page offers it (then its start, then the removal, in the same pass); else why its
# start is not offered now (a role that cannot be read, or no R.1 on this page: the removal is asked now).
function Get-MoveBrokenRoleFirst {
    param($Now, [object[]]$Left = @())
    $m = $Now.Mark; $s = $Now.Sides
    if ($Now.Role.State -eq 'unknown') {
        return "$($m.vm) is not offered a start on $($s.FromText) while its cluster role cannot be read: choose step 5 again once it can be read."
    }
    if (-not (Test-MoveBrokenRoleOffered -Now $Now -Left $Left)) {
        return ("$($m.vm) is started again on $($s.FromText) only once its cluster role is back: this page does not offer task R.1 for it now; " +
            'the lines above say what stands in the way.')
    }
    $after = @()
    if (Test-MoveBrokenStartDue -Now $Now) { $after += "to start $($m.vm) again on $($s.FromText)" }
    if (Test-MoveBrokenFilesLeft -Now $Now) { $after += "to remove what is left of its broken copy on $($s.ToText)" }
    return ("The cluster role of $($m.vm) comes back first: choose 'Finish what was left: put $($m.vm) back under the cluster's care' (task " +
        "R.1). Right after it, the same pass asks $($after -join ', then ').")
}

# The command that starts the VM of a mark again: the cluster starts a VM that has its role
# (Start-ClusterGroup, its group named), Hyper-V one without (Start-VM).
function Get-MoveBrokenStartText {
    param($Now, [string]$Cluster, [string]$Group)
    if ($Group) { return "Start-ClusterGroup -Cluster $(ConvertTo-QuotedLiteral $Cluster) -Name $(ConvertTo-QuotedLiteral $Group)" }
    $get = "Get-VM -Id $(ConvertTo-QuotedLiteral "$($Now.Mark.id)")"
    if ($Now.Sides.From) { $get += " -ComputerName $(ConvertTo-QuotedLiteral $Now.Sides.From)" }
    return "$get | Start-VM"
}

# Asks to start the VM again at its source, and starts it after a yes; read back. A VM on a node
# without its cluster role gets its role back first (Get-MoveBrokenRoleFirst). Returns $true when
# nothing is left to do about it (it was not due, or it runs now).
function Request-MoveBrokenStart {
    param($Now, [string]$Cluster = '', [object[]]$Left = @())
    if (-not (Test-MoveBrokenStartDue -Now $Now)) { return $true }
    $m = $Now.Mark; $s = $Now.Sides
    if ($Now.Role -and $Now.Role.State -ne 'role') { Write-Line 'INFO' (Get-MoveBrokenRoleFirst -Now $Now -Left $Left); return $false }
    $group = ''
    if ($Now.Role) { $group = "$($Now.Role.Group.Name)"; if (-not $Cluster) { $Cluster = $s.From } }
    $care = ''
    if ($group) { $care = ", with its cluster role '$group'" }
    $why = @("$($m.vm) was running before its move by copy. It is off on $($s.FromText) now$care, and whole: no VM of its id is on $($s.ToText).",
        "Command: $(Get-MoveBrokenStartText -Now $Now -Cluster $Cluster -Group $group)")
    if (-not (Read-YesNo -Question "Start $($m.vm) again on $($s.FromText)?" -Why $why)) {
        Write-Line 'INFO' "$($m.vm) stays off on $($s.FromText)."
        return $false
    }
    try {
        if ($group) { $null = Start-ClusterGroup -Cluster $Cluster -Name $group -ErrorAction Stop } else { Start-VM -VM $Now.Src -ErrorAction Stop }
        $state = "$((Get-MoveVM -Id "$($m.id)" -Fqdn $s.From).State)"
    }
    catch { Write-Line 'WARN' "$($m.vm) could not be started on $($s.FromText): $(Get-MoveErrorLine $_)"; return $false }
    if ($state -eq 'Running') { Write-Line 'OK' "checked: $($m.vm) runs again on $($s.FromText)."; return $true }
    Write-Line 'WARN' "$($m.vm) is $state on $($s.FromText) after the start."
    return $false
}

# Why the files of a mark are not offered for removal, or '': a VM of the destination side has its
# configuration or a disk in the folder (the VMs of this server, or of every node of the cluster: a
# shared volume is reached from each, so a node that step 5 does not use stops the offer), or
# those VMs cannot be read, or the cluster has a role whose VM no node shows. An INFO line says
# before the read what is read and why: on a cluster with many VMs the read takes a while.
function Get-MoveBrokenUseWhy {
    param($Run, $Now)
    $folder = "$($Now.Mark.folder)".TrimEnd('\')
    $computers = @('')
    $where = 'this server'
    if ($Now.Sides.To) {
        $unasked = @($Run.Others | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
        if ($unasked.Count -gt 0) { return "the VMs on $($unasked -join ', ') could not be asked whether one of them uses $folder" }
        $computers = @($Run.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Fqdn)" })
        if ($computers.Count -eq 0) { return "no node of the cluster can be asked whether one of its VMs uses $folder" }
        $where = "every node of the cluster ($(@($Run.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Name)" }) -join ', '))"
    }
    Write-Line 'INFO' ("Reading every VM of $where now, with its disks: the files of the broken copy of $($Now.Mark.vm) are offered for " +
        "removal only when no VM has its configuration or a disk in $folder.")
    $inside = { param($p) $p -and ("$p".TrimEnd('\') -ieq $folder -or (Test-MoveFolderUnder -Path "$p" -Root $folder)) }
    try {
        $vms = @($computers | ForEach-Object { Get-MoveBrokenVMs -Fqdn $_ })
        if ($Now.Sides.To) { Assert-MoveNoneHidden -Run $Run -Seen @($vms | ForEach-Object { $_.Id }) }
    }
    catch { return "the VMs of $($Now.Sides.ToText) could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))" }
    $busy = @($vms | Where-Object { @($_.Paths | Where-Object { & $inside $_ }).Count -gt 0 }) | Select-Object -First 1
    if ($busy) { return "the VM $($busy.Name) has its configuration or a disk in $folder" }
    return ''
}

# The VMs of one computer ('' = this server), each with its id, the paths of its configuration, and
# those of its disks and of the disks that its checkpoints hold. An error of the read goes to the caller.
function Get-MoveBrokenVMs {
    param([string]$Fqdn)
    $remote = @{}
    if ($Fqdn) { $remote['ComputerName'] = $Fqdn }
    foreach ($vm in @(Get-VM @remote -ErrorAction Stop)) {
        $disks = @(Get-MoveUsedFiles -Vm $vm -Fqdn $Fqdn | ForEach-Object { "$($_.Path)"; @($_.Parents) })
        @{ Id = "$($vm.VMId)"; Name = "$($vm.Name)"; Paths = @("$($vm.ConfigurationLocation)", "$($vm.Path)") + $disks }
    }
}

# Removes the files of a mark that are there now, then each of its two folders and the folder of the
# copy, each only when it is empty then. Throws at the first that cannot be removed.
function Remove-MoveBrokenFiles {
    param($Now)
    foreach ($file in @($Now.Files | Where-Object { $_.State -eq 'there' })) { Remove-Item -LiteralPath $file.Open -Force -ErrorAction Stop }
    $folder = "$($Now.Mark.folder)".TrimEnd('\')
    foreach ($path in @(@($script:MoveCopySubs | ForEach-Object { "$folder\$_" }) + $folder)) {
        $open = Get-MoveBrokenOpen -Fqdn $Now.Sides.To -Path $path
        if (-not (Test-Path -LiteralPath $open -PathType Container)) { continue }
        if (@(Get-ChildItem -LiteralPath $open -Force -ErrorAction Stop).Count -eq 0) { Remove-Item -LiteralPath $open -Force -ErrorAction Stop }
    }
}

# The question that removes what is left of a broken copy at its destination, and its lines with the
# labels of the other questions (What, Why, Command): @{ Question; Why }. A planned VM of its id there
# (Read-MoveBrokenNow) is discarded first. The command names each file and folder as this server opens it.
function Get-MoveBrokenRemoveAsk {
    param($Now, [object[]]$There)
    $m = $Now.Mark; $s = $Now.Sides
    $ask = "Remove the files of the broken copy of $($m.vm) on $($s.ToText)?"
    $what = @(); $run = @()
    if ($Now.Planned) {
        $ask = "Discard the planned VM and remove the files of the broken copy of $($m.vm) on $($s.ToText)?"
        $what += "discards the planned VM of its id that Hyper-V holds on $($s.ToText) (the copy, read and never imported: not a VM)"
        $run += Get-MovePlannedRunText -Id "$($m.id)" -Fqdn $s.To
    }
    $list = @($There | ForEach-Object { "$($_.Path) ($(Format-MoveFileSize $_.Bytes))" })
    if ($list.Count -gt 0) { $what += "removes only these files of the broken copy on $($s.ToText): $($list -join ', ')" }
    $folder = "$($m.folder)".TrimEnd('\')
    $folders = @(@($script:MoveCopySubs | ForEach-Object { "$folder\$_" }) + $folder)
    $what += "removes the folders $($folders -join ', '), each only when it is empty"
    $run += @($There | ForEach-Object { "Remove-Item -LiteralPath $(ConvertTo-QuotedLiteral "$($_.Open)") -Force" })
    $open = @($folders | ForEach-Object { ConvertTo-MoveCopyPath -Fqdn $s.To -Path $_ })
    $run += "then for each folder that is empty: $(@($open | ForEach-Object { "Remove-Item -LiteralPath $(ConvertTo-QuotedLiteral $_) -Force" }) -join '; ')"
    $what = $what -join '; then '
    $what = $what.Substring(0, 1).ToUpperInvariant() + $what.Substring(1)
    $why = "They are what is left of the copy that was broken off. $($m.vm) itself is not touched: it is on $($s.FromText). It cannot be taken back."
    return @{ Question = $ask; Why = @("What:    $what.", "Why:     $why", "Command: $($run -join '; ')") }
}

# Discards the planned VM of a mark at its destination and reads back that none is left (Move/CopyUndo.ps1),
# in a line. Returns $true when none is left; else the files of the copy stay, and the line says how to
# discard it by hand. A discard through WMI (Hyper-V's module of this window did not discard it) adds to
# the OK line that a move that then fails with a delete needs a new start of the wizard.
function Clear-MoveBrokenPlanned {
    param($Run, $Now)
    $m = $Now.Mark; $s = $Now.Sides
    $hand = "the files of the copy stay. Discard it there by hand: $(Get-MovePlannedHandText -Id "$($m.id)" -Fqdn $s.To). $script:MovePlannedHandAfter"
    try { $planned = Get-MovePlannedVM -Id "$($m.id)" -Fqdn $s.To }
    catch { Write-Line 'WARN' "The planned VM of $($m.vm) on $($s.ToText) could not be read ($((Get-MoveErrorLine $_).TrimEnd('.'))): $hand"; return $false }
    $why = ''
    $way = @{ Wmi = $false }
    if ($planned) { $why = Remove-MovePlannedVM -Planned $planned -Fqdn $s.To -Cfg $Run.Cfg -Way $way }
    if ($why) { Write-Line 'WARN' "The planned VM of $($m.vm) on $($s.ToText) could not be discarded ($why): $hand"; return $false }
    $then = ''
    if ($way.Wmi) { $then = ' If the move then fails with a delete, start the wizard again.' }
    Write-Line 'OK' "checked: no planned VM of $($m.vm) is left on $($s.ToText).$then"
    return $true
}

# Asks to remove what is left of the broken copy (the typed word yes): a planned VM of its id at the
# destination, discarded first, and the files; read back. Returns $true when no file of the copy and
# no planned VM of it is left.
function Request-MoveBrokenRemove {
    param($Run, $Now)
    $m = $Now.Mark; $s = $Now.Sides
    $there = @($Now.Files | Where-Object { $_.State -eq 'there' })
    if ($there.Count -eq 0 -and -not $Now.Planned) { return $true }
    $why = Get-MoveBrokenUseWhy -Run $Run -Now $Now
    if ($why) { Write-Line 'WARN' "The files of the broken copy of $($m.vm) are not offered for removal: $why."; return $false }
    $ask = Get-MoveBrokenRemoveAsk -Now $Now -There $there
    if (-not (Read-TypedYes -Question $ask.Question -Why $ask.Why)) {
        $also = ''
        if ($Now.Planned) { $also = ", and so does the planned VM of its id on $($s.ToText)" }
        Write-Line 'INFO' "The files of the broken copy of $($m.vm) stay where they are$also."
        return $false
    }
    if ($Now.Planned -and -not (Clear-MoveBrokenPlanned -Run $Run -Now $Now)) { return $false }
    try { Remove-MoveBrokenFiles -Now $Now } catch { Write-Line 'WARN' "Not every file could be removed: $(Get-MoveErrorLine $_)" }
    $left = @($m.files | Where-Object { $_ } | ForEach-Object { Get-MoveBrokenFile -Fqdn $s.To -Folder "$($m.folder)" -File "$_" }) |
        Where-Object { $_.State -ne 'gone' }
    if (@($left).Count -eq 0) { Write-Line 'OK' "checked: no file of the broken copy of $($m.vm) is left in $($m.folder)."; return $true }
    Write-Line 'WARN' "Still there, or not to be looked at: $(@($left | ForEach-Object { $_.Path }) -join '; ')"
    return $false
}

# One open mark on the page of step 5: its line, then the two repairs. A VM at the destination alone
# closes the mark (the move ended after all: the files are its own). A VM on both sides, or on
# neither, gets nothing offered: its files may be its only other copy. A VM whose cluster role comes
# back first (Test-MoveBrokenRoleOffered) is asked nothing here: one line says what comes after R.1.
# A copy with a server of another cluster is only named (Get-MoveForeignMarkText).
function Invoke-MoveBrokenMark {
    param($Run, $Mark)
    $foreign = Get-MoveForeignMarkText -Run $Run -Mark $Mark
    if ($foreign) { Write-Line 'WARN' $foreign; return }
    $now = Read-MoveBrokenNow -Mark $Mark -Cluster "$($Run.ClusterAddress)"
    Write-Line 'WARN' (Get-MoveBrokenLine -Now $now)
    if ($now.Why -or -not (Test-CanAsk)) { return }
    if ($now.Dst -and -not $now.Src) {
        Close-MoveCopyMark -Record $Run.Record -Mark $Mark -Result "it is on $($now.Sides.ToText): the move ended after all"
        Write-Line 'INFO' "$($Mark.vm) is on $($now.Sides.ToText) alone: the move ended after all, and the record says so now."
        return
    }
    if (-not $now.Src) {
        Write-Line 'WARN' "Nothing is offered for $($Mark.vm): it is on neither side, and the files of the copy may be its only copy."
        return
    }
    if ($now.Dst) { Write-Line 'WARN' "Nothing is offered for $($Mark.vm): it is registered on both sides. Two copies of one VM must never run."; return }
    $due = (Test-MoveBrokenStartDue -Now $now) -or (Test-MoveBrokenFilesLeft -Now $now)
    $left = @($Run.Left)
    if ($due -and (Test-MoveBrokenRoleOffered -Now $now -Left $left)) { Write-Line 'INFO' (Get-MoveBrokenRoleFirst -Now $now -Left $left); return }
    $started = Request-MoveBrokenStart -Now $now -Cluster "$($Run.ClusterAddress)" -Left @($Run.Left)
    $removed = Request-MoveBrokenRemove -Run $Run -Now $now
    if ($started -and $removed) { Close-MoveBrokenRepaired -Run $Run -Mark $Mark }
}

# Closes the mark of a broken copy that is repaired, and counts it for the note of the step (Run.Repaired).
function Close-MoveBrokenRepaired {
    param($Run, $Mark)
    Close-MoveCopyMark -Record $Run.Record -Mark $Mark -Result 'repaired after it was broken off'
    $Run.Repaired = [int]$Run.Repaired + 1
}

# After task R.1 gave a VM its cluster role back: for each open mark of its id, read again now, the
# start of its VM (Request-MoveBrokenStart) and then the removal of what is left of the copy
# (Request-MoveBrokenRemove), in the same pass and in the order of the WARN lines of the break. The mark
# is closed when the VM runs (or was not due) and nothing of the copy is left at the destination. A copy with a
# server of another cluster is left alone.
function Request-MoveBrokenStartAfterRole {
    param($Run, [string]$Id)
    foreach ($mark in @(Get-MoveCopyOpen -Record $Run.Record | Where-Object { "$($_.id)" -eq $Id })) {
        if (Get-MoveForeignMarkText -Run $Run -Mark $mark) { continue }
        $now = Read-MoveBrokenNow -Mark $mark -Cluster "$($Run.ClusterAddress)"
        if ($now.Why -or -not $now.Src -or $now.Dst -or -not (Test-CanAsk)) { continue }
        $started = Request-MoveBrokenStart -Now $now -Cluster "$($Run.ClusterAddress)"
        $removed = Request-MoveBrokenRemove -Run $Run -Now $now
        if ($started -and $removed) { Close-MoveBrokenRepaired -Run $Run -Mark $mark }
    }
}

# Every copy that began and did not end, on the page of step 5 (Read-MoveState).
function Invoke-MoveBroken {
    param($Run)
    foreach ($mark in @(Get-MoveCopyOpen -Record $Run.Record)) { Invoke-MoveBrokenMark -Run $Run -Mark $mark }
}
