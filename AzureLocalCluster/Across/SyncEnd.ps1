# Option B of step 16: a copy that is not used is taken away again. The VM runs on where it was. What the wizard made for the copy goes, and nothing
# else: the files that it copied, and its own checkpoints, whose changes Hyper-V puts back into the disks.

# Deletes the checkpoints of the wizard, and says what became of them, as sentences; '' when there are none. When the room gets short, a server that is
# silent is asked again for some minutes. What could not be deleted is noted (Stuck).
function Clear-AcrossSyncPoints {
    param($Ctx)
    try {
        if ($Ctx.Sync.Full -and -not $Ctx.Sync.Stuck) { $done = Get-MoveSourceAnswer -Plan $Ctx.Plan -Ask { Remove-AcrossSyncPoints -Ctx $Ctx } }
        else { $done = Remove-AcrossSyncPoints -Ctx $Ctx }
        $Ctx.Sync.Stuck = $false
        if (-not $done) { return '' }
        return "The checkpoints of the wizard on $($Ctx.Node.Name) were deleted: Hyper-V puts the changes into the old disks, also while the VM runs."
    }
    catch {
        $Ctx.Sync.Stuck = $true
        return ("The checkpoints of the wizard could not be deleted ($((Get-MoveErrorLine $_).TrimEnd('.'))): delete them in Hyper-V Manager, their " +
            "names begin with '$($script:AcrossSync.Name)'.")
    }
}

# Waits, after its checkpoints were deleted for want of room, until the changes of a VM are back in its disks: the next look at the volume counts only then.
# The VM runs meanwhile.
function Wait-AcrossBack {
    param($Ctx)
    $minutes = Get-AcrossMergeMinutes -Ctx $Ctx
    $wait = @{ Read = { @(Get-AcrossSyncChains -Ctx $Ctx | Where-Object { @($_.Files).Count -gt 1 }).Count }; Done = { param($a) "$($a[0])" -eq '0' }
        Seconds = 60 * $minutes; PollSeconds = 10 }
    try { $left = "$(@(Wait-ForValue @wait -Patient)[0])" } catch { $left = '?' }
    if ($left -ne '0') { Write-Line 'WARN' "Hyper-V has not put all changes of $($Ctx.Name) back into its disks after $minutes minutes." }
}

# The end of the line of a VM that stayed, or '': checkpoints of the wizard that are still there, and that it ran before and does not run now.
function Get-AcrossSyncOffEnd {
    param($Ctx)
    if (-not $Ctx.WhileOn -or "$($Ctx.StateBefore)" -ne 'Running') { return '' }
    $left = ''
    if ($Ctx.Sync.Stuck) { $left = "; its checkpoints '$($script:AcrossSync.Name) ...' are still there: delete them in Hyper-V Manager" }
    try { $state = "$((Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)").State)" } catch { return "$left; whether it runs could not be read" }
    if ($state -eq 'Running') { return $left }
    return "$left; it ran before, and is $state now: start it there"
}

# Takes the copy of a VM away that was not cut over. Files stay when a VM stands on them by now, or can (Get-MoveCopyTakenText). Nothing is done once
# the VM was about to be registered on the other node: the cut-over itself has cleaned up then, or the copy is the VM.
function Clear-AcrossSync {
    param($Ctx)
    if (-not $Ctx.Sync -or $Ctx.Sync.Gone) { return }
    $Ctx.Sync.Gone = $true
    $points = Clear-AcrossSyncPoints -Ctx $Ctx
    $level = 'INFO'
    if ($Ctx.Sync.Stuck) { $level = 'WARN' }
    if ($points) { Write-Line $level $points }
    if ($Ctx.Sync.Full -and -not $Ctx.Sync.Stuck) { Wait-AcrossBack -Ctx $Ctx }
    $taken = Get-MoveCopyTakenText -Plan $Ctx.Plan
    if ($taken) { Write-Line 'WARN' $taken; return }
    $left = @(Remove-MoveCopies -List @($Ctx.Sync.Files))
    if ($left.Count -eq 0) { Write-Line 'INFO' "The copy of $($Ctx.Name) on $($Ctx.Scan.Node.Name) was removed."; return }
    Write-Line 'WARN' "These files of the copy of $($Ctx.Name) could not be removed: $($left -join '; ')"
}

# The VMs of the old cluster that still have checkpoints of the wizard: an earlier run of task 16.5 was cut off while it copied them.
function Get-AcrossSyncLeft {
    param($Scan)
    foreach ($row in @($Scan.Rows | Where-Object { @($_.files | Where-Object { @($_.Parents).Count -gt 0 }).Count -gt 0 })) {
        $node = Get-AcrossRowNode -Scan $Scan -Row $row
        try { $points = @(Get-VMSnapshot -VM (Get-MoveVM -Id "$($row.id)" -Fqdn "$($node.Fqdn)") -ErrorAction Stop | ForEach-Object { "$($_.Name)" }) }
        catch { Write-Line 'WARN' "Whether $($row.name) has checkpoints of the wizard could not be read: $(Get-MoveErrorLine $_)"; continue }
        $mine = @($points | Where-Object { $_ -match "\A$([regex]::Escape($script:AcrossSync.Name)) \d+\z" })
        if ($mine.Count -gt 0) { @{ Row = $row; Node = $node; Points = $mine } }
    }
}

# Offers to delete what such a run left on the old cluster: its checkpoints. The VM is copied anew after the next scan, which finds its disks alone again.
function Confirm-AcrossSyncLeft {
    param($Scan)
    foreach ($one in @(Get-AcrossSyncLeft -Scan $Scan)) {
        $name = "$($one.Row.name)"
        Write-Line 'WARN' ("$name still has $($one.Points.Count) checkpoint(s) of the wizard on $($one.Node.Name): a run of this task was cut off " +
            'while it was copied.')
        $why = @("They are named '$($script:AcrossSync.Name)' and a number. $name stays as it is, also when it runs: Hyper-V puts the changes into its disks.",
            'After that, choose this step again: its scan then shows the VM as one that can move. A no leaves them.')
        if (-not (Read-YesNo -Question "Delete these checkpoints of ${name}?" -Why $why)) { continue }
        $ctx = @{ Id = "$($one.Row.id)"; Name = $name; Node = @{ Name = "$($one.Node.Name)"; Fqdn = "$($one.Node.Fqdn)" }; Sync = @{ Points = $one.Points } }
        Write-Line 'INFO' (Clear-AcrossSyncPoints -Ctx $ctx)
    }
}
