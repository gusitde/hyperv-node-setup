# Option B of step 16: the copy of a VM while it runs (Across/SyncRead.ps1 says how). Nothing here stops the VM.

# One checkpoint of the wizard: the files that the VM wrote to until now stand still, and it writes to new ones. Returns the ones that stand still and are
# not copied yet, the oldest first: @{ Base; Path }. It is one for each disk, and more after a round whose copy failed. Throws when the disks do not
# stand so afterwards, or when their volume runs out of room.
function New-AcrossSyncPoint {
    param($Ctx)
    $before = @(Get-AcrossSyncChains -Ctx $Ctx)
    $other = Get-AcrossSyncOther -Ctx $Ctx -Chains $before
    if ($other) { throw $other }
    $short = Get-AcrossPointStop -Ctx $Ctx
    if ($short) { throw $short }
    $name = "$($script:AcrossSync.Name) $(@($Ctx.Sync.Points).Count + 1)"
    # noted before the order: it can be carried out although its answer is lost
    $Ctx.Sync.Points = @($Ctx.Sync.Points) + $name
    Checkpoint-VM -VM (Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)") -SnapshotName $name -Confirm:$false -ErrorAction Stop
    $after = @(Get-AcrossSyncChains -Ctx $Ctx)
    $Ctx.Sync.Changes = @($after | ForEach-Object { $_.Files | Select-Object -Skip 1 })
    foreach ($disk in $before) {
        $now = @($after | Where-Object { $_.Base -eq $disk.Base })[0]
        if (-not (Test-AcrossMore -Now $now.Files -Want $disk.Files)) { throw "the checkpoint '$name' did not make $($disk.Files[-1]) stand still" }
        Get-AcrossUncopied -Ctx $Ctx -Chain $disk
    }
}

# The files of a chain that are not copied yet, the oldest first.
function Get-AcrossUncopied {
    param($Ctx, $Chain)
    $done = @(@($Ctx.Sync.Disks | Where-Object { $_.Base -eq $Chain.Base })[0].Pieces | ForEach-Object { "$($_.Source)" })
    foreach ($path in @($Chain.Files | Where-Object { $done -notcontains $_ })) { @{ Base = $Chain.Base; Path = $path } }
}

# A file that stands still as the copy takes it: the first file of a disk as the move lists it, a file with changes beside it. One whose copy failed before
# keeps its entry, so that its half copy is found.
function New-AcrossSyncFile {
    param($Ctx, $Still)
    $known = @($Ctx.Sync.Files | Where-Object { $_ -and "$($_.Source)" -eq $Still.Path })[0]
    if ($known) { return $known }
    $first = @($Ctx.Sync.List | Where-Object { "$($_.Source)" -eq $Still.Base })[0]
    if (-not $first) { throw "the disk $($Still.Base) of $($Ctx.Name) is not one that was checked" }
    if ($Still.Path -eq $Still.Base) { $first.Beside = $true; return $first }
    $leaf = [System.IO.Path]::GetFileName($Still.Path)
    return @{ From = (ConvertTo-MoveCopyPath -Fqdn "$($Ctx.Plan.From)" -Path $Still.Path); Leaf = $leaf; Source = $Still.Path; Kind = 'changes'; Beside = $true
        To = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($first.To), $leaf) }
}

# Looks at the room of the old volumes, and at that of the new one for this file. An old one without room ends the copy for good. A new one can count a half
# copy that was just deleted: the next try asks again.
function Assert-AcrossFileRoom {
    param($Ctx, $File)
    Assert-AcrossRooms -Scan $Ctx.Scan -Now $Ctx
    $stop = Get-AcrossNewStop -Ctx $Ctx -Bytes (Get-MoveFileLength -Path $File.From)
    if ($stop) { throw $stop }
}

# One try to copy a file and to compare the copy. A half copy of an earlier try is deleted first. $Look: the room is looked at before it, and that of the
# old volumes once a minute while the file is copied.
function Invoke-AcrossSyncTry {
    param($Ctx, $File, [bool]$Look)
    if ($File.Made) { Remove-Item -LiteralPath $File.To -Force -ErrorAction SilentlyContinue }
    if ($Look) { Assert-AcrossFileRoom -Ctx $Ctx -File $File; $script:MoveReadLook = { Watch-AcrossRooms -Scan $Ctx.Scan -Now $Ctx } }
    try { return (Copy-MoveFiles -List @($File) -Cfg $Ctx.Cfg) } finally { $script:MoveReadLook = $null }
}

# Copies one file, and tries that again when it fails: a network can be gone for a moment in a copy of hours. A volume without room is no such fault.
# Returns what the copy came to (Copy-MoveFiles).
function Copy-AcrossSyncFile {
    param($Ctx, $File, [int]$Tries, [int]$Wait, [bool]$Look)
    for ($try = 1; $true; $try++) {
        try { return (Invoke-AcrossSyncTry -Ctx $Ctx -File $File -Look $Look) }
        catch { if ($try -ge $Tries -or $Ctx.Sync.Full) { throw }; $why = (Get-MoveErrorLine $_).TrimEnd('.') }
        Write-Line 'WARN' "The copy of $($File.Leaf) was broken off ($why). It is begun again in $Wait seconds, try $($try + 1) of $Tries."
        Start-Sleep -Seconds $Wait
    }
}

# Copies files that stand still ($Still: as New-AcrossSyncPoint returns them), and notes each with its disk. $Quick: the VM is off, so a copy that fails is
# not tried for long. Returns the bytes.
function Copy-AcrossSyncFiles {
    param($Ctx, [object[]]$Still, [switch]$Quick)
    $sync = $Ctx.Sync
    $how = @{ Tries = $script:AcrossSync.Tries; Wait = $script:AcrossSync.Wait; Look = $true }
    if ($Quick) { $how = @{ Tries = 3; Wait = 5; Look = $false } }
    $sync.Last = [int64]0
    foreach ($one in @($Still | Where-Object { $_ })) {
        $file = New-AcrossSyncFile -Ctx $Ctx -Still $one
        # noted before the copy: a half one is found too when the copy is taken away
        if (@($sync.Files | Where-Object { [object]::ReferenceEquals($_, $file) }).Count -eq 0) { $sync.Files = @($sync.Files) + @($file) }
        $sum = Copy-AcrossSyncFile -Ctx $Ctx -File $file @how
        $disk = @($sync.Disks | Where-Object { $_.Base -eq $one.Base })[0]
        $disk.Pieces = @($disk.Pieces) + @($file)
        foreach ($key in 'Bytes', 'Copy', 'Back') { $sync.Sum[$key] += $sum[$key] }
        $sync.Last += [int64]$sum.Bytes
    }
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
        Sum = @{ Bytes = [int64]0; Copy = [double]0; Back = [double]0 }; Gone = $false; Full = ''; Changes = @(); Shown = [double]0
        Stuck = $false; Known = [double]0; Unread = $false }
    $Ctx.Scan.Standing = @($Ctx.Scan.Standing) + @($Ctx)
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
