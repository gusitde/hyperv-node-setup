# The two repairs of a broken copy on the page of phase 5 (Phases/MoveBroken.ps1), each asked on its
# own: the start of the VM at its source, and the removal of the files of the copy. Nothing else is
# changed, and a session that cannot ask only reads. A VM of flow I is on its node without its
# cluster role (I.2 took it off before the copy): its role comes back first ('Finish what was left',
# offered on the same page), and its start is offered right after it (Request-MoveBrokenStartAfterRole).

# True when the VM of a mark is to be started again at its source: it is registered there and not at
# the destination (whole: the copy never took it off its source), it is off, and it ran before.
function Test-MoveBrokenStartDue {
    param($Now)
    return (-not $Now.Why -and $Now.Src -and -not $Now.Dst -and "$($Now.Src.State)" -eq 'Off' -and "$($Now.Mark.state)" -eq 'Running')
}

# Why a VM on a node without its cluster role (flow I took it off at I.2, before the copy) is not
# offered its start yet: the role comes back first, by 'Finish what was left' (step R.1) when this
# page offers it for that VM ($Left, Get-MoveLeftRows); a role that cannot be read is said so.
function Get-MoveBrokenRoleFirst {
    param($Now, [object[]]$Left = @())
    $m = $Now.Mark; $s = $Now.Sides
    if ($Now.Role.State -eq 'unknown') {
        return "$($m.vm) is not offered a start on $($s.FromText) while its cluster role cannot be read: choose phase 5 again once it can be read."
    }
    $head = "$($m.vm) is started again on $($s.FromText) only once its cluster role is back"
    if (@($Left | Where-Object { $_ -and $_.Offer -and "$($_.Entry.id)" -eq "$($m.id)" }).Count -eq 0) {
        return "${head}: this page does not offer step R.1 for it now; the lines above say what stands in the way."
    }
    return ("${head}: choose 'Finish what was left: put $($m.vm) back under the cluster's care' (step R.1); its start is offered right " +
        'after it.')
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
# shared volume is reached from each, so a node that phase 5 does not use stops the offer), or
# those VMs cannot be read. An INFO line says before the read what is read and why: on a cluster
# with many VMs the read takes a while.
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
    try { $vms = @($computers | ForEach-Object { Get-MoveBrokenVMs -Fqdn $_ }) }
    catch { return "the VMs of $($Now.Sides.ToText) could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))" }
    $busy = @($vms | Where-Object { @($_.Paths | Where-Object { & $inside $_ }).Count -gt 0 }) | Select-Object -First 1
    if ($busy) { return "the VM $($busy.Name) has its configuration or a disk in $folder" }
    return ''
}

# The VMs of one computer ('' = this server), each with the paths of its configuration and of its
# disks. An error of the read goes to the caller.
function Get-MoveBrokenVMs {
    param([string]$Fqdn)
    $remote = @{}
    if ($Fqdn) { $remote['ComputerName'] = $Fqdn }
    foreach ($vm in @(Get-VM @remote -ErrorAction Stop)) {
        $disks = @(Get-MoveDiskFiles -Vm $vm -Fqdn $Fqdn | ForEach-Object { "$($_.Path)"; @($_.Parents) })
        @{ Name = "$($vm.Name)"; Paths = @("$($vm.ConfigurationLocation)", "$($vm.Path)") + $disks }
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

# The question that removes what is left of a broken copy at its destination, and its lines:
# @{ Question; Why }. A planned VM of its id there (Read-MoveBrokenNow) is discarded first.
function Get-MoveBrokenRemoveAsk {
    param($Now, [object[]]$There)
    $m = $Now.Mark; $s = $Now.Sides
    $ask = "Remove the files of the broken copy of $($m.vm) on $($s.ToText)?"
    $text = @()
    if ($Now.Planned) {
        $ask = "Discard the planned VM and remove the files of the broken copy of $($m.vm) on $($s.ToText)?"
        $text += ("First discards the planned VM of its id that Hyper-V holds on $($s.ToText) (the copy, read and never imported: not a " +
            "VM). Command: $(Get-MovePlannedRunText -Id "$($m.id)" -Fqdn $s.To)")
    }
    $list = @($There | ForEach-Object { "$($_.Path) ($(Format-MoveFileSize $_.Bytes))" })
    if ($list.Count -gt 0) { $text += "Removes only these files of the broken copy on $($s.ToText): $($list -join '; ')." }
    $text += @("Then the folders $($m.folder)\Virtual Machines, $($m.folder)\Virtual Hard Disks and $($m.folder), each only when it is empty.",
        "$($m.vm) itself is not touched: it is on $($s.FromText). It cannot be taken back.")
    return @{ Question = $ask; Why = $text }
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

# One open mark on the page of phase 5: its line, then the two repairs. A VM at the destination alone
# closes the mark (the move ended after all: the files are its own). A VM on both sides, or on
# neither, gets nothing offered: its files may be its only other copy.
function Invoke-MoveBrokenMark {
    param($Run, $Mark)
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
    $started = Request-MoveBrokenStart -Now $now -Cluster "$($Run.ClusterAddress)" -Left @($Run.Left)
    $removed = Request-MoveBrokenRemove -Run $Run -Now $now
    if ($started -and $removed) { Close-MoveBrokenRepaired -Run $Run -Mark $Mark }
}

# Closes the mark of a broken copy that is repaired, and counts it for the note of the phase (Run.Repaired).
function Close-MoveBrokenRepaired {
    param($Run, $Mark)
    Close-MoveCopyMark -Record $Run.Record -Mark $Mark -Result 'repaired after it was broken off'
    $Run.Repaired = [int]$Run.Repaired + 1
}

# After step R.1 gave a VM its cluster role back: the start of the VM of each open mark of its id is
# offered in the same pass, read again now (Request-MoveBrokenStart). The mark is closed when it runs
# (or was not due) and nothing of the copy is left at the destination.
function Request-MoveBrokenStartAfterRole {
    param($Run, [string]$Id)
    foreach ($mark in @(Get-MoveCopyOpen -Record $Run.Record | Where-Object { "$($_.id)" -eq $Id })) {
        $now = Read-MoveBrokenNow -Mark $mark -Cluster "$($Run.ClusterAddress)"
        if ($now.Why -or -not $now.Src -or $now.Dst -or -not (Test-CanAsk)) { continue }
        $left = ($now.Planned -or @($now.Files | Where-Object { $_.State -eq 'there' }).Count -gt 0)
        if ((Request-MoveBrokenStart -Now $now -Cluster "$($Run.ClusterAddress)") -and -not $left) { Close-MoveBrokenRepaired -Run $Run -Mark $mark }
    }
}

# Every copy that began and did not end, on the page of phase 5 (Read-MoveState).
function Invoke-MoveBroken {
    param($Run)
    foreach ($mark in @(Get-MoveCopyOpen -Record $Run.Record)) { Invoke-MoveBrokenMark -Run $Run -Mark $mark }
}
