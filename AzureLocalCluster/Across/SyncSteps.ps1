# The tasks of one VM in option B of step 16. They are those of option A (Across/VmSteps.ps1), but for two: task V.2b copies the VM while it runs, and
# task V.3 cuts it over. They run in two flows: V.1, V.2 and V.2b for every marked VM first, and then V.3 to V.7 for each that was copied, when a person
# says so. A VM that is off is not copied in task V.2b: task V.3 copies it as it is, as in option A.

# V.2b: the copy of a VM while it runs.
function New-AcrossSyncVmStep {
    param($Ctx)
    $from = "$($Ctx.Node.Name)"
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    $step = @{ Id = 'V.2b'; Name = 'Copy it while it runs'; Changes = 'clustervm'; Ask = "Copy $($Ctx.Name) to $to while it runs?"
        Command = 'Checkpoint-VM; copy of the disks; Checkpoint-VM; copy of the changes'
        What = @("makes a checkpoint of $($Ctx.Name) on ${from}: its disks stand still from then on, and it writes its changes to new files beside them.",
            "The disks are copied to $to and compared. Then another checkpoint makes the changes stand still, and they are copied too, round by",
            'round, until little is left.')
        Why = @("$($Ctx.Name) stays on the whole time. It is off only for its last changes, in task V.3.")
        Risk = @("until task V.3 is done, $($Ctx.Name) stands on checkpoints of the wizard: nobody may delete or apply them, and no backup should make one.",
            'Its changes take room on its old volume meanwhile, and it can be a little slower.') }
    $step.Ready = { param($c, $s) Get-AcrossSyncLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-AcrossSync -Ctx $c }
    $step.Check = { param($c, $s) Test-AcrossSync -Ctx $c }
    return (New-FlowStep @step)
}

# Why task V.2b is left out, or '': the halt of V.1, its cluster role is still there, or the VM is off.
function Get-AcrossSyncLeftOut {
    param($Ctx)
    $halt = Get-AcrossVmHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if ($Ctx.Role -and "$($Ctx.Role.State)" -eq 'role' -and -not $Ctx.RoleRemoved) { return "it still has its cluster role in $($Ctx.Scan.From.Name)" }
    if ("$($Ctx.StateBefore)" -ne 'Running') { return "$($Ctx.Name) is off: task V.3 copies it as it is" }
    return ''
}

# V.3 of option B: the cut-over.
function New-AcrossCutStep {
    param($Ctx)
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    $step = @{ Id = 'V.3'; Name = 'Cut over'; Changes = 'move'; Again = $true; Ask = "Cut $($Ctx.Name) over to $to now? It goes off for some minutes."
        Command = 'copy of the changes; Stop-VM; copy of the last changes; Merge-VHD; Remove-VMSnapshot; Compare-VM -Register; Import-VM; Remove-VM; Start-VM'
        What = @("copies what $($Ctx.Name) has changed since its copy, while it still runs. Then it is shut down, its last changes are copied, and they are",
            "put into the copied disks. It is registered on $to with the same identity, taken off $($Ctx.Node.Name), and started there. Your yes",
            'covers its new cluster role too (task V.4).')
        Why = @("this is the only time that $($Ctx.Name) is off. The question can wait: until you say y, it runs on where it is.")
        Risk = @("$($Ctx.Name) is off for some minutes. When something fails before it is registered on $to, it is started again where it was, and",
            'the copy is taken away.') }
    $step.Ready = { param($c, $s) Set-AcrossCutText -Ctx $c -Step $s }
    # tried again only while the copy is there: after the shut-down it is the VM, or was taken away
    $step.Action = { param($c, $s) try { Invoke-AcrossCut -Ctx $c } finally { $s.Again = (Test-AcrossCopyThere -Ctx $c) } }
    $step.Check = { param($c, $s) Test-AcrossGo -Ctx $c }
    return (New-FlowStep @step)
}

# Completes task V.3 before its head is shown. A VM that was not copied while it ran moves as in option A, and its text says so. One that takes no shut-down
# from outside can only be turned off, after the typed word yes. Returns why the task is left out, or ''.
function Set-AcrossCutText {
    param($Ctx, $Step)
    if (-not $Ctx.Sync) {
        $Step.Name = 'Move by copy'
        $Step.Ask = "Move $($Ctx.Name) to $($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name) now?"
        return (Set-AcrossGoText -Ctx $Ctx -Step $Step)
    }
    if ($Ctx.Sync.Gone) { return "its copy was given up: $($Ctx.Sync.Full)" }
    Set-AcrossCutTime -Ctx $Ctx -Step $Step
    $Ctx.Plan.Hard = (Test-MoveCopyHard -Plan $Ctx.Plan)
    if (-not $Ctx.Plan.Hard) { return '' }
    $Step.Typed = $true
    $Step.Ask = "TURN $($Ctx.Name) OFF and cut it over now? $(("$($Step.Ask)" -split '\? ')[-1])"
    $Step.Risk = @($script:MoveCopyHardWords) + @($Step.Risk)
    return ''
}

# For about how many seconds the VM is off when it is cut over now: its last changes are copied, as many as in its last round, and all changes since its first
# checkpoint are put into the disks on both sides. A minute on top for its shut-down and its start. $Short: no further checkpoint can be made, so all that is
# not copied yet is copied while it is off.
function Get-AcrossAway {
    param($Ctx, [string]$Short)
    $sum = $Ctx.Sync.Sum
    $rate = [math]::Max([double]1, [double]$sum.Bytes / [math]::Max([double]1, [double]$sum.Copy + [double]$sum.Back))
    $all = Get-AcrossChangesNow -Ctx $Ctx
    $last = [double]$Ctx.Sync.Last
    if ($Short) {
        $done = @($Ctx.Sync.Disks | ForEach-Object { $_.Pieces | Select-Object -Skip 1 } | ForEach-Object { [double]$_.Bytes })
        $last = [math]::Max([double]0, $all - [double](($done | Measure-Object -Sum).Sum))
    }
    return (60 + $last / $rate + 2 * $all / $script:AcrossSync.MergeRate)
}

# Asks once more when the VM would be off for much longer than its question said: it wrote a lot meanwhile, or nobody could say it then. Returns $true to go on;
# what was written while the question waited is copied first then.
function Confirm-AcrossLonger {
    param($Ctx, [string]$Short)
    $away = Get-AcrossAway -Ctx $Ctx -Short $Short
    if ($away -le [math]::Max([double]$script:AcrossSync.Long, 1.5 * [double]$Ctx.Sync.Shown)) { return $true }
    $size = Format-MoveFileSize (Get-AcrossChangesNow -Ctx $Ctx)
    $why = @("Since its first checkpoint it has written $size, and all of that is put into its disks on both sides while it is off.",
        'With n, or Enter, it runs on and its copy stays: try again when it writes less.')
    if (-not (Read-YesNo -Question "$($Ctx.Name) would be off for about $(Format-LongTime $away). Cut it over all the same?" -Why $why)) { return $false }
    if (-not $Short) { Invoke-AcrossSyncRounds -Ctx $Ctx -Max 1 }
    return $true
}

# How long the VM would be off when it was cut over now, for the question of task V.3, and what it wrote since its first checkpoint: that lies on its old
# volume, and grows for as long as the question waits. When it cannot be read, the texts stay without a time, and the cut-over asks once more
# (Confirm-AcrossLonger).
function Set-AcrossCutTime {
    param($Ctx, $Step)
    $Ctx.Sync.Shown = [double]0
    try { $size = Format-MoveFileSize (Get-AcrossChangesNow -Ctx $Ctx); $Ctx.Sync.Shown = Get-AcrossAway -Ctx $Ctx } catch { return }
    $long = "for about $(Format-LongTime $Ctx.Sync.Shown)"
    $Step.Ask = "$($Step.Ask)" -replace 'for some minutes', $long
    $Step.Risk = @($Step.Risk | ForEach-Object { "$_" -replace 'for some minutes', $long })
    $Step.Why = @($Step.Why) + @("Since its first checkpoint it has written $size. That lies on its old volume until it is cut over, and grows: do not wait",
        'for days.')
}

# The tasks of the first flow: the VM is checked, taken out of the care of its cluster, and copied while it runs. The one question before the first VM
# (Confirm-AcrossSyncRows) covers them.
function Get-AcrossFirstSteps {
    param($Ctx)
    $steps = @((New-AcrossCheckStep -Ctx $Ctx), (New-AcrossCareOffStep -Ctx $Ctx), (New-AcrossSyncVmStep -Ctx $Ctx))
    foreach ($step in $steps) { $step.Covered = $true }
    return $steps
}

# The tasks of the second flow, from the cut-over on. The yes to the cut-over covers the role in the new cluster; each other task asks its own question.
function Get-AcrossLastSteps {
    param($Ctx)
    $care = New-AcrossCareOnStep -Ctx $Ctx
    $care.Covered = $true
    return @((New-AcrossCutStep -Ctx $Ctx), $care, (New-AcrossVerifyStep -Ctx $Ctx), (New-AcrossStartStep -Ctx $Ctx), (New-AcrossOldStep -Ctx $Ctx))
}
