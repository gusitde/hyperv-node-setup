# Option B of step 16: the copy of a VM while it runs (Across/SyncRead.ps1 says how). Nothing here stops the VM.

# One checkpoint of the wizard: the files that the VM wrote to until now stand still, and it writes to new ones. Returns the ones that stand still, one
# for each disk: @{ Base; Path }. Throws when the disks do not stand so afterwards, or when their volume runs out of room.
function New-AcrossSyncPoint {
    param($Ctx)
    $before = @(Get-AcrossSyncChains -Ctx $Ctx)
    $other = Get-AcrossSyncOther -Ctx $Ctx -Chains $before
    if ($other) { throw $other }
    $room = Get-AcrossSyncVolume -Ctx $Ctx
    if ($room -and [double]$room.FreeGB -lt $script:AcrossSync.RoomGB / 2) { throw "$($room.Path) has only $(Format-GB $room.FreeGB) free for its changes" }
    $name = "$($script:AcrossSync.Name) $(@($Ctx.Sync.Points).Count + 1)"
    # noted before the order: it can be carried out although its answer is lost
    $Ctx.Sync.Points = @($Ctx.Sync.Points) + $name
    Checkpoint-VM -VM (Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)") -SnapshotName $name -Confirm:$false -ErrorAction Stop
    $after = @(Get-AcrossSyncChains -Ctx $Ctx)
    foreach ($disk in $before) {
        $now = @($after | Where-Object { $_.Base -eq $disk.Base })[0]
        if (-not (Test-AcrossOneMore -Now $now.Files -Want $disk.Files)) { throw "the checkpoint '$name' did not make $($disk.Files[-1]) stand still" }
        @{ Base = $disk.Base; Path = $disk.Files[-1] }
    }
}

# A file that stands still as the copy takes it: the first file of a disk as the move lists it, a file with changes beside it.
function New-AcrossSyncFile {
    param($Ctx, $Still)
    $first = @($Ctx.Sync.List | Where-Object { "$($_.Source)" -eq $Still.Base })[0]
    if (-not $first) { throw "the disk $($Still.Base) of $($Ctx.Name) is not one that was checked" }
    if ($Still.Path -eq $Still.Base) { $first.Beside = $true; return $first }
    $leaf = [System.IO.Path]::GetFileName($Still.Path)
    return @{ From = (ConvertTo-MoveCopyPath -Fqdn "$($Ctx.Plan.From)" -Path $Still.Path); Leaf = $leaf; Source = $Still.Path; Kind = 'changes'; Beside = $true
        To = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($first.To), $leaf) }
}

# Copies files that stand still ($Still: as New-AcrossSyncPoint returns them), compares each copy, and notes it with its disk. Returns the bytes.
function Copy-AcrossSyncFiles {
    param($Ctx, [object[]]$Still)
    $sync = $Ctx.Sync
    $files = @($Still | ForEach-Object { New-AcrossSyncFile -Ctx $Ctx -Still $_ })
    # noted before the copy: a half one is found too when the copy is taken away
    $sync.Files = @($sync.Files) + $files
    $sum = Copy-MoveFiles -List $files -Cfg $Ctx.Cfg
    for ($i = 0; $i -lt $files.Count; $i++) {
        $disk = @($sync.Disks | Where-Object { $_.Base -eq $Still[$i].Base })[0]
        $disk.Pieces = @($disk.Pieces) + @($files[$i])
    }
    foreach ($key in 'Bytes', 'Copy', 'Back') { $sync.Sum[$key] += $sum[$key] }
    $sync.Last = [int64]$sum.Bytes
    return $sync.Last
}

# Copies the disks, then the changes, round by round, while the VM runs: until the changes of a round are small, and for $Max rounds at most.
function Invoke-AcrossSyncRounds {
    param($Ctx, [int]$Max)
    for ($i = 1; $i -le $Max; $i++) {
        $first = (@($Ctx.Sync.Points).Count -eq 0)
        $bytes = Copy-AcrossSyncFiles -Ctx $Ctx -Still @(New-AcrossSyncPoint -Ctx $Ctx)
        if ($first) { continue }
        Write-Line 'INFO' "What $($Ctx.Name) had written meanwhile is copied too: $(Format-MoveFileSize $bytes)."
        if ($bytes -le $script:AcrossSync.Small) { return }
    }
}

# The work of task V.2b: the entry of the record first (a VM without a role has none yet), a last look, then the copy in rounds. What was copied is kept
# in Ctx.Sync, also when the copy fails: the end of the tasks of this VM takes it away then.
function Invoke-AcrossSync {
    param($Ctx)
    Set-AcrossEntry -Ctx $Ctx
    $list = @(Get-MoveCopyReady -Plan $Ctx.Plan -Cfg $Ctx.Cfg | Where-Object { $_.Kind -eq 'disk' })
    $stop = Get-AcrossGoStop -Ctx $Ctx
    if ($stop) { throw "$stop. Nothing was copied." }
    $Ctx.Sync = @{ List = $list; Disks = @($list | ForEach-Object { @{ Base = "$($_.Source)"; Pieces = @() } }); Files = @(); Points = @(); Last = [int64]0
        Sum = @{ Bytes = [int64]0; Copy = [double]0; Back = [double]0 }; Gone = $false }
    Write-Line 'INFO' "$($Ctx.Name) runs on while it is copied. Until it is cut over, nobody may make, apply or delete a checkpoint of it."
    Write-Line 'INFO' ("If this window closes, $($Ctx.Name) runs on on $($Ctx.Node.Name), on checkpoints named '$($script:AcrossSync.Name)': the next " +
        'run of task 16.5 offers to take them away.')
    Write-Line 'INFO' 'Do not click into this window: Windows holds the copy while text is marked in it. Esc lets it go on.'
    Invoke-AcrossSyncRounds -Ctx $Ctx -Max $script:AcrossSync.Rounds
}

# Reads task V.2b back: the VM runs on its node, and below the file that it writes to stand only files that were copied.
function Test-AcrossSync {
    param($Ctx)
    $sync = $Ctx.Sync
    $state = "$((Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)").State)"
    if ($state -ne 'Running') { return (New-StepCheck -Ok $false -Bad "$($Ctx.Name) is $state on $($Ctx.Node.Name), and it ran when its copy began") }
    $other = Get-AcrossSyncOther -Ctx $Ctx -Chains @(Get-AcrossSyncChains -Ctx $Ctx)
    if ($other) { return (New-StepCheck -Ok $false -Bad $other) }
    $good = "$($Ctx.Name) runs on $($Ctx.Node.Name), and its disks are on $($Ctx.Scan.Node.Name): $(Format-MoveFileSize $sync.Sum.Bytes) copied and compared"
    return (New-StepCheck -Ok $true -Good "$good, $(Format-MoveFileSize $sync.Last) of it in the last round")
}
