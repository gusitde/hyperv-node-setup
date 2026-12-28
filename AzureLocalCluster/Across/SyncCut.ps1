# Option B of step 16: the cut-over (task V.3 of a VM that was copied while it ran). The changes since its copy are copied while it still runs. Then it is
# shut down, its last changes are copied, and the changes are put into the disks on both sides: into the copied ones on the node that takes it, and,
# by deleting the checkpoints of the wizard, into the old ones on the node that it leaves. From there it is the move by copy: the configuration is
# copied, the VM is registered with the same identity, taken off its old node, and started. When anything fails before it is registered, it is
# started again where it was, and the copy is taken away.

# Why a VM is not the one any more that its question was about, or '': for option B, the state and the files that were copied; for a VM that was not
# copied yet, what the move by copy looks at.
function Get-AcrossChanged {
    param($Ctx, $Vm)
    if (-not $Ctx.Sync) { return (Get-MoveCopyChanged -Plan $Ctx.Plan -Vm $Vm) }
    if ("$($Vm.State)" -ne 'Running') { return "$($Ctx.Name) ran while it was copied, and is $($Vm.State) now" }
    $else = @(Get-AcrossElsePoints -Ctx $Ctx -Vm $Vm)
    if ($else.Count -gt 0) { return "$($Ctx.Name) has a checkpoint that is not the wizard's ($($else -join ', ')): delete it first" }
    $other = Get-AcrossSyncOther -Ctx $Ctx -Chains @(Get-AcrossSyncChains -Ctx $Ctx)
    if ($other) { return $other }
    return (Get-AcrossPieceOther -Ctx $Ctx)
}

# Waits until a file can be opened that nobody writes any more: Hyper-V can hold a disk for a moment after its VM went off. A file that stays closed is
# said by the copy itself.
function Wait-AcrossFileFree {
    param($Ctx, [string]$Open)
    $look = { try { [System.IO.File]::Open($Open, 'Open', 'Read', 'Read').Close(); 'free' } catch { 'held' } }
    $null = Wait-ForValue -Read $look -Done { param($a) "$($a[0])" -eq 'free' } -Seconds ([int]$Ctx.Cfg.SettleSeconds) -PollSeconds 1
}

# The last changes of a VM that is off now: the files that it wrote to until then. After this everything that its old disks hold is in the copy.
function Copy-AcrossLastChanges {
    param($Ctx)
    $chains = @(Get-AcrossSyncChains -Ctx $Ctx)
    $other = Get-AcrossSyncOther -Ctx $Ctx -Chains $chains
    if (-not $other) { $other = Get-AcrossPieceOther -Ctx $Ctx -UpTo $script:AcrossSync.Again }
    if ($other) { throw $other }
    foreach ($disk in $chains) { Wait-AcrossFileFree -Ctx $Ctx -Open (ConvertTo-MoveCopyPath -Fqdn "$($Ctx.Plan.From)" -Path $disk.Files[-1]) }
    $null = Copy-AcrossSyncFiles -Ctx $Ctx -Still @($chains | ForEach-Object { Get-AcrossUncopied -Ctx $Ctx -Chain $_ }) -Quick
}

# Makes copied files a chain on the node that takes the VM ($Files: the first disk, then its changes, as paths there). Each file with changes says itself
# which file stands below it; when that is not the copied one, it is told so. Hyper-V compares the two by their identifiers, and refuses a wrong one.
function Set-AcrossChain {
    param([hashtable]$At, [string[]]$Files)
    for ($i = 1; $i -lt $Files.Count; $i++) {
        $below = ''
        try { $below = "$((Get-VHD @At -Path $Files[$i]).ParentPath)" } catch { $null = $_ }
        if ($below -ne $Files[$i - 1]) { Set-VHD @At -Path $Files[$i] -ParentPath $Files[$i - 1] -Confirm:$false }
    }
    if (-not (Test-VHD @At -Path $Files[-1])) { throw "Hyper-V cannot use the copied disk $($Files[-1])" }
}

# Puts the copied changes into the copied disks, on the node that takes the VM. The files with the changes are no disks any more after that.
function Merge-AcrossCopies {
    param($Ctx)
    $at = @{ ComputerName = (Get-MoveCopyFqdn -Plan $Ctx.Plan -Side 'to'); ErrorAction = 'Stop' }
    foreach ($disk in @($Ctx.Sync.Disks | Where-Object { @($_.Pieces).Count -gt 1 })) {
        $files = @($disk.Pieces | ForEach-Object { [System.IO.Path]::Combine("$($Ctx.Plan.Folder)", 'Virtual Hard Disks', $_.Leaf) })
        Write-Line 'INFO' "Putting the changes into $($disk.Pieces[0].Leaf) on $($Ctx.Scan.Node.Name) ..."
        Set-AcrossChain -At $at -Files $files
        Merge-VHD @at -Path $files[-1] -DestinationPath $files[0] -Confirm:$false
        $below = "$((Get-VHD @at -Path $files[0]).ParentPath)"
        if ($below) { throw "$($files[0]) still stands on another disk ($below)" }
    }
}

# Deletes the files whose changes are in a copied disk now, once the VM runs there: nobody waits for that. Hyper-V deletes them itself as a rule (seen on real
# servers: a file that was there a moment before was gone when it was to be deleted). A file that stays is named, and stops nothing: no disk needs it.
function Clear-AcrossMerged {
    param($Ctx)
    foreach ($file in @($Ctx.Sync.Disks | ForEach-Object { $_.Pieces | Select-Object -Skip 1 })) {
        Remove-Item -LiteralPath $file.To -Force -ErrorAction SilentlyContinue
        $gone = @(Wait-ForValue -Read { [string](Test-MoveOpenGone -Open $file.To) } -Done { param($a) "$($a[0])" -eq 'True' } -Seconds 20 -PollSeconds 3)[0]
        if ("$gone" -ne 'True') { Write-Line 'WARN' "$($file.To) could not be deleted. It is not used any more: delete it by hand." }
    }
}

# Deletes the checkpoints of the wizard on the old node, all in one order: Hyper-V keeps the VM as it is now, and puts the changes into its disks. A
# checkpoint that somebody else made is never deleted: with one, this throws. Returns whether there was something to delete.
function Remove-AcrossSyncPoints {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    $mine = @(Get-VMSnapshot -VM $vm -ErrorAction Stop | Where-Object { $_ -and @($Ctx.Sync.Points) -contains "$($_.Name)" })
    if ($mine.Count -eq 0) { return $false }
    $else = @(Get-AcrossElsePoints -Ctx $Ctx -Vm $vm)
    if ($else.Count -gt 0) { throw "$($Ctx.Name) has a checkpoint that is not the wizard's ($($else -join ', ')), and none is deleted" }
    $ids = @($mine | ForEach-Object { "$($_.Id)" })
    $first = @($mine | Where-Object { $ids -notcontains "$($_.ParentSnapshotId)" })[0]
    Remove-VMSnapshot -VMSnapshot $first -IncludeAllChildSnapshots -Confirm:$false -ErrorAction Stop
    return $true
}

# Waits until the old disks stand alone again, as before the first checkpoint: Hyper-V puts the changes into them by itself.
function Wait-AcrossFlat {
    param($Ctx)
    Write-Line 'INFO' "Hyper-V puts the changes into the old disks on $($Ctx.Node.Name) ..."
    $look = { if (@(Get-AcrossSyncChains -Ctx $Ctx | Where-Object { @($_.Files).Count -gt 1 }).Count -eq 0) { 'alone' } else { 'not yet' } }
    $wait = @{ Read = $look; Done = { param($a) "$($a[0])" -eq 'alone' }; Seconds = 60 * $script:AcrossSync.MergeMinutes
        PollSeconds = $script:AcrossSync.PollSeconds }
    if ("$(@(Wait-ForValue @wait -Patient)[0])" -eq 'alone') { return }
    throw "Hyper-V has not put the changes into the old disks of $($Ctx.Name) after $($script:AcrossSync.MergeMinutes) minutes"
}

# What is registered on the other node: the configuration as it is now, copied and compared here, and the disks, which are there already. The old disks
# are noted with their size of now, for Hyper-V has just put the changes into them: when somebody starts the VM at its old place after this, its move
# ends with nothing moved (Get-MoveCopyStale).
function Get-AcrossCutList {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    $config = @(Get-MoveCopyList -Plan $Ctx.Plan -ConfigFolder "$($vm.ConfigurationLocation)" | Where-Object { $_.Kind -eq 'configuration' })
    $Ctx.Sync.Files = @($Ctx.Sync.Files) + $config
    $disks = @($Ctx.Sync.Disks | ForEach-Object { $_.Pieces[0] })
    foreach ($disk in $disks) { $disk.Merged = $true; $disk.Bytes = Get-MoveFileLength -Path $disk.From }
    $null = Copy-MoveFiles -List $config -Cfg $Ctx.Cfg
    $stale = Get-MoveCopyStale -Plan $Ctx.Plan -Cfg $Ctx.Cfg -List $disks
    if ($stale) { throw $stale }
    return @($config) + @($disks)
}

# After a cut-over that failed before the VM was registered on the other node: the VM is started again where it was, the copy is taken away
# (Undo-MoveCopy), and then the checkpoints of the wizard. Returns the end of the error sentence.
function Undo-AcrossCut {
    param($Ctx, $Stop, [switch]$Importing)
    $said = Undo-MoveCopy -Plan $Ctx.Plan -Cfg $Ctx.Cfg -Stop $Stop -List @($Ctx.Sync.Files) -Importing:$Importing
    $points = Clear-AcrossSyncPoints -Ctx $Ctx
    $Ctx.Sync.Gone = $true
    return (@($said, $points) | Where-Object { $_ }) -join ' '
}

# The tasks of the cut-over once the VM may go off. Returns the seconds from its shut-down until it was started on the other node. $Run: as
# Invoke-MoveCopySteps keeps it (Stage, Error, Undo).
function Invoke-AcrossCutSteps {
    param($Ctx, $Run)
    $at = @{ Plan = $Ctx.Plan; Cfg = $Ctx.Cfg }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $stop = Stop-MoveCopyVM @at -Run $Run
    $Run.Stage = 'copying'
    try {
        Copy-AcrossLastChanges -Ctx $Ctx
        Merge-AcrossCopies -Ctx $Ctx
        if (Remove-AcrossSyncPoints -Ctx $Ctx) { Wait-AcrossFlat -Ctx $Ctx }
        $list = @(Get-AcrossCutList -Ctx $Ctx)
        $Run.Stage = 'importing'
        # from here on the copy can be the VM: only the undo below may take it away
        $Ctx.Sync.Gone = $true
        $null = Import-MoveCopy -Plan $Ctx.Plan -List $list
    }
    catch {
        $Run.Error = (Get-MoveErrorLine $_).TrimEnd('.')
        $Run.Undo = Undo-AcrossCut -Ctx $Ctx -Stop $stop -Importing:($Run.Stage -eq 'importing')
        throw "$($Run.Error). $($Run.Undo)"
    }
    $Run.Stage = 'imported'
    Complete-MoveCopy @at -Stop $stop -List $list
    $away = [int]$watch.Elapsed.TotalSeconds
    Clear-AcrossMerged -Ctx $Ctx
    return $away
}

# The work of task V.3 in option B. A VM that was not copied before (it was off) moves as in option A. Else: a last look, the changes since its copy while
# it still runs, a look again (that can have taken a while), and then the cut-over. What fails up to there can be tried again: the copy stays.
function Invoke-AcrossCut {
    param($Ctx)
    if (-not $Ctx.Sync) { Invoke-AcrossGo -Ctx $Ctx; return }
    if ($Ctx.Sync.Gone) { throw 'its copy was taken away again: choose this step once more, and the VM is copied anew' }
    $stop = Get-AcrossGoStop -Ctx $Ctx
    if ($stop) { throw "$stop. Nothing was moved." }
    Invoke-AcrossSyncRounds -Ctx $Ctx -Max $script:AcrossSync.Rounds
    $stop = Get-AcrossGoStop -Ctx $Ctx
    if ($stop) { throw "$stop. Nothing was moved." }
    $run = @{ Stage = 'stopping'; Ended = $false; Error = ''; Undo = ''; Off = 'shut down' }
    $Ctx.Started = $true
    try { $Ctx.Seconds = [int]@(Invoke-AcrossCutSteps -Ctx $Ctx -Run $run)[-1]; $run.Ended = $true }
    catch { $run.Ended = $true; throw }
    finally { if (-not $run.Ended) { Write-AcrossBroken -Ctx $Ctx -Run $run } }
    $Ctx.Sum = $Ctx.Sync.Sum
}
