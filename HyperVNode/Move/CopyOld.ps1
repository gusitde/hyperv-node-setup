# The move by copy: the old disk files at the source, once the VM is the copy. They stay unless the run typed yes to delete them
# (Plan.Keep), and after that yes they are deleted only when nothing speaks against it: the VM answers at its new place if it answered
# before, each copy was read back and is the same file, and no other VM of that side uses one of them. Windows itself says nothing about
# that last point: a VM that is off holds no file open, so its disk, or the disk that its own one stands on (a template and its clones),
# would be deleted without a word. Files that stay are named, in a WARN line and in the record of the moves (Plan.Kept).

# Which other VM of the source side uses one of the old files, or why nobody can say it, as the words after "because", or ''. Read now, right
# before the removal: every VM of this server, or of every node of the cluster (a cluster volume is reached from each), with its disks, those
# of its checkpoints and the disks they stand on. The test VM of the proof is the wizard's own and was made in this run: no VM is asked for it.
function Get-MoveOldUsed {
    param($Plan, [object[]]$Old)
    $run = $Plan.Run
    if ($run.Proving) { return '' }
    $onCluster = [bool]"$($Plan.From)"
    $silent = @($run.Others | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    if ($onCluster -and $silent.Count -gt 0) { return "the VMs on $($silent -join ', ') could not be asked whether one of them uses these files" }
    $where = 'this server'
    if ($onCluster) { $where = 'every node of the cluster' }
    Write-Line 'INFO' "Reading the disks of every VM of $where now: an old disk file of $($Plan.Row.name) is deleted only when no other VM uses it."
    $used = Get-MoveKeptUsedNow -Run $run -OnCluster $onCluster
    if ($used.Why) { return "whether another VM uses them could not be read ($($used.Why))" }
    $busy = @($Old | Where-Object { $used.Paths -contains "$($_.Source)".ToLowerInvariant() }) | Select-Object -First 1
    if (-not $busy) { return '' }
    $who = "$($used.By["$($busy.Source)".ToLowerInvariant()])"
    return "the VM $who uses $($busy.Leaf), as a disk of its own or as the one that its disk stands on"
}

# Why the old disk files of a plan stay although their removal got its yes, as the words after "because", or '' when nothing speaks against the
# removal. $Deaf: what the start of the VM at its new place left open (Start-MoveCopyVM). The other VMs are asked last.
function Get-MoveOldStay {
    param($Plan, $Cfg, [object[]]$Old, [string]$Deaf)
    if ($Deaf) { return $Deaf }
    if ("$($Cfg.CopyVerify)" -eq 'size') { return 'the copies were compared by their size only' }
    return (Get-MoveOldUsed -Plan $Plan -Old $Old)
}

# Removes the old disk files at the source after the typed yes and looks for each of them again
# (Get-MoveFileNow). Returns @{ There; Unread }: the files that are still there, and those that could
# not be looked at any more. A node that stops answering must never read as files that are gone.
function Remove-MoveOldFiles {
    param($Plan, [object[]]$Old)
    $left = @{ There = @(); Unread = @() }
    foreach ($file in @($Old)) {
        Remove-Item -LiteralPath $file.From -Force -ErrorAction SilentlyContinue
        $now = Get-MoveFileNow -Fqdn (Get-MoveCopyFqdn -Plan $Plan -Side 'from') -Path "$($file.Source)"
        if ($now.State -eq 'there') { $left.There += $file }
        if ($now.State -eq 'unread') { $left.Unread += $file }
    }
    return $left
}

# The old disk files at the source, once the VM is the copy: kept and named when the run asked for
# it (Plan.Keep: Write-MoveKept; the compare of the copies is the same either way); else removed,
# or left where they are, and named, when something speaks against it (Get-MoveOldStay). A file that is still there,
# or that could not be looked at, stays in the plan (Plan.Kept), so that the record and the migration
# report name it after a yes too.
function Remove-MoveCopyOld {
    param($Plan, $Cfg, [object[]]$List, [string]$Deaf = '')
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $old = @($List | Where-Object { $_.Kind -eq 'disk' })
    if ($Plan.Keep) { Write-MoveKept -Plan $Plan -Old $old; return }
    $why = Get-MoveOldStay -Plan $Plan -Cfg $Cfg -Old $old -Deaf $Deaf
    if ($why) {
        Write-Line 'WARN' ("The old disk files on $from are left where they are, because ${why}: " +
            "$(@($old | ForEach-Object { $_.Source }) -join '; '). $(Get-MoveKeptLater -Plan $Plan -Old $old)")
        return
    }
    $left = Remove-MoveOldFiles -Plan $Plan -Old $old
    Set-MovePlanKept -Plan $Plan -List @($left.There + $left.Unread)
    if ($left.There.Count + $left.Unread.Count -eq 0) { Write-Line 'INFO' "The old disk files on $from are removed: the VM is the copy now."; return }
    $lines = @(@{ Files = $left.There; Said = 'could not be removed' }
        @{ Files = $left.Unread; Said = "could not be looked at after their removal ($from did not answer), so they may still be there" })
    foreach ($line in @($lines | Where-Object { $_.Files.Count -gt 0 })) {
        Write-Line 'WARN' ("The old disk files on $from $($line.Said): $(@($line.Files | ForEach-Object { $_.Source }) -join '; '). " +
            "They are not used any more. $(Get-MoveKeptLater -Plan $Plan -Old $line.Files)")
    }
}
