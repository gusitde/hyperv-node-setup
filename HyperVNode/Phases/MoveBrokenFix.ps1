# The two repairs of a broken copy on the page of phase 5 (Phases/MoveBroken.ps1), each asked on its
# own: the start of the VM at its source, and the removal of the files of the copy. Nothing else is
# changed, and a session that cannot ask only reads.

# True when the VM of a mark is to be started again at its source: it is registered there and not at
# the destination (whole: the copy never took it off its source), it is off, and it ran before.
function Test-MoveBrokenStartDue {
    param($Now)
    return (-not $Now.Why -and $Now.Src -and -not $Now.Dst -and "$($Now.Src.State)" -eq 'Off' -and "$($Now.Mark.state)" -eq 'Running')
}

# Asks to start the VM again at its source, and starts it after a yes; read back. Returns $true when
# nothing is left to do about it (it was not due, or it runs now).
function Request-MoveBrokenStart {
    param($Now)
    if (-not (Test-MoveBrokenStartDue -Now $Now)) { return $true }
    $m = $Now.Mark; $s = $Now.Sides
    $get = "Get-VM -Id $(ConvertTo-QuotedLiteral "$($m.id)")"
    if ($s.From) { $get += " -ComputerName $(ConvertTo-QuotedLiteral $s.From)" }
    $why = @("$($m.vm) was running before its move by copy. It is off on $($s.FromText) now, and whole: no VM of its id is on $($s.ToText).",
        "Command: $get | Start-VM")
    if (-not (Read-YesNo -Question "Start $($m.vm) again on $($s.FromText)?" -Why $why)) {
        Write-Line 'INFO' "$($m.vm) stays off on $($s.FromText)."
        return $false
    }
    try { Start-VM -VM $Now.Src -ErrorAction Stop; $state = "$((Get-MoveVM -Id "$($m.id)" -Fqdn $s.From).State)" }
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

# Asks to remove the files of the broken copy (the typed word yes), and removes them after it; read
# back. Returns $true when no file of the copy is left.
function Request-MoveBrokenRemove {
    param($Run, $Now)
    $m = $Now.Mark; $s = $Now.Sides
    $there = @($Now.Files | Where-Object { $_.State -eq 'there' })
    if ($there.Count -eq 0) { return $true }
    $why = Get-MoveBrokenUseWhy -Run $Run -Now $Now
    if ($why) { Write-Line 'WARN' "The files of the broken copy of $($m.vm) are not offered for removal: $why."; return $false }
    $list = @($there | ForEach-Object { "$($_.Path) ($(Format-MoveFileSize $_.Bytes))" })
    $text = @("Removes only these files of the broken copy on $($s.ToText): $($list -join '; ').",
        "Then the folders $($m.folder)\Virtual Machines, $($m.folder)\Virtual Hard Disks and $($m.folder), each only when it is empty.",
        "$($m.vm) itself is not touched: it is on $($s.FromText). It cannot be taken back.")
    if (-not (Read-TypedYes -Question "Remove the files of the broken copy of $($m.vm) on $($s.ToText)?" -Why $text)) {
        Write-Line 'INFO' "The files of the broken copy of $($m.vm) stay where they are."
        return $false
    }
    try { Remove-MoveBrokenFiles -Now $Now } catch { Write-Line 'WARN' "Not every file could be removed: $(Get-MoveErrorLine $_)" }
    $left = @(Read-MoveBrokenNow -Mark $m).Files | Where-Object { $_.State -ne 'gone' }
    if (@($left).Count -eq 0) { Write-Line 'OK' "checked: no file of the broken copy of $($m.vm) is left in $($m.folder)."; return $true }
    Write-Line 'WARN' "Still there, or not to be looked at: $(@($left | ForEach-Object { $_.Path }) -join '; ')"
    return $false
}

# One open mark on the page of phase 5: its line, then the two repairs. A VM at the destination alone
# closes the mark (the move ended after all: the files are its own). A VM on both sides, or on
# neither, gets nothing offered: its files may be its only other copy.
function Invoke-MoveBrokenMark {
    param($Run, $Mark)
    $now = Read-MoveBrokenNow -Mark $Mark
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
    $started = Request-MoveBrokenStart -Now $now
    $removed = Request-MoveBrokenRemove -Run $Run -Now $now
    if ($started -and $removed) { Close-MoveCopyMark -Record $Run.Record -Mark $Mark -Result 'repaired after it was broken off' }
}

# Every copy that began and did not end, on the page of phase 5 (Read-MoveState).
function Invoke-MoveBroken {
    param($Run)
    foreach ($mark in @(Get-MoveCopyOpen -Record $Run.Record)) { Invoke-MoveBrokenMark -Run $Run -Mark $mark }
}
