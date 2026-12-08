# The chosen place: its identity, finding it again, showing and marking it.

# The identity of a place, saved with its key: disk and partition numbers can change between runs
# (a virtual disk added in the PERC, a USB stick at boot); the disk's UniqueId (or, without one, its
# serial number), the offset of a partition and the size of a free space do not.
function Get-PlaceId {
    param($Row)
    $diskId = "$($Row.DiskUniqueId)"
    if (-not $diskId -and "$($Row.Serial)") { $diskId = "sn-$($Row.Serial)" }
    if (-not $diskId) { return '' }
    switch ($Row.Kind) {
        'volume' { return ('volume:{0}:{1}' -f $diskId, $Row.Offset) }
        'asis' { return ('asis:{0}:{1}' -f $diskId, $Row.Offset) }
        'free' { return ('free:{0}:{1}' -f $diskId, $Row.SizeBytes) }
        default { return ('raw:{0}' -f $diskId) }
    }
}

# True when the row is the place of the saved identity. A RAW disk that holds only the reserved (MSR)
# partition now (a step 1.2 that stopped after Initialize-Disk) is listed as its free space: still the
# same empty disk.
function Test-PlaceMatch {
    param($Row, [string]$Id)
    if (-not $Id) { return $false }
    if ((Get-PlaceId $Row) -eq $Id) { return $true }
    if ($Row.Kind -ne 'free' -or -not $Row.OnlyMsr) { return $false }
    return ($Id -eq ((Get-PlaceId ([pscustomobject]@{ Kind = 'disk'; DiskUniqueId = $Row.DiskUniqueId; Serial = $Row.Serial }))))
}

# The marked place in the STORAGE list. With a saved identity, the key and the identity must name the
# same place: an edited key that names another place, or an identity that is gone, is never guessed
# at. Returns @{ Row; Why; Fix; Note } (Why: the reason when there is no row; Fix: what to change in a
# settings file; Note: an INFO line).
function Resolve-DataTarget {
    param($Cfg, [object[]]$Rows)
    $again = 'Mark it again (the questions of phase 1), or set DataTarget to a key of the STORAGE list above and DataTargetId to empty.'
    $byKey = $null
    if ($Cfg.DataTarget) { $byKey = @($Rows | Where-Object { $_.Key -eq $Cfg.DataTarget }) | Select-Object -First 1 }
    if (-not $Cfg.DataTargetId) {
        if ($byKey) { return @{ Row = $byKey; Why = ''; Fix = ''; Note = '' } }
        $keep = @($Rows | Where-Object { $_.Kind -eq 'asis' -and $_.Key -eq "keep $($Cfg.DataTarget)" }) | Select-Object -First 1
        if ($keep) {
            $fix = "To put the VMs on it as it is, set DriveLetter to $($keep.Letter) and DataTarget to empty."
            return @{ Row = $null; Why = "$($Cfg.DataTarget) is in use ($($keep.Users)) and keeps its letter"; Fix = $fix; Note = '' }
        }
        $fix = 'Set DataTarget to a key of the STORAGE list above.'
        return @{ Row = $null; Why = "DataTarget '$($Cfg.DataTarget)' is not in the STORAGE list"; Fix = $fix; Note = '' }
    }
    $byId = @($Rows | Where-Object { Test-PlaceMatch -Row $_ -Id $Cfg.DataTargetId }) | Select-Object -First 1
    if (-not $byId) {
        $why = "the place marked before (DataTarget '$($Cfg.DataTarget)') is not in the STORAGE list any more: it changed since it was marked"
        return @{ Row = $null; Why = $why; Fix = $again; Note = '' }
    }
    if ($byKey -and $byKey.Key -ne $byId.Key) {
        $why = "DataTarget '{0}' and the saved identity of the place (DataTargetId) name different places: {0} and {1}" -f $Cfg.DataTarget, $byId.Key
        return @{ Row = $null; Why = $why; Fix = $again; Note = '' }
    }
    $note = ''
    $moved = "The place marked as $($Cfg.DataTarget) is now $($byId.Key) (the disk numbers changed): $($byId.Key) is used."
    if ($Cfg.DataTarget -and $byId.Key -ne $Cfg.DataTarget) { $note = $moved }
    return @{ Row = $byId; Why = ''; Fix = ''; Note = $note }
}

# What a volume is now, for the STORAGE list: E: 'Data' NTFS, 850 GB free. A place without a volume: -
function Get-StorageNowText {
    param($Row)
    if ($Row.Kind -notin @('volume', 'asis')) { return '-' }
    $letter = 'no letter'
    if ($Row.Letter) { $letter = "$($Row.Letter):" }
    return ('{0} ''{1}'' {2}, {3} free' -f $letter, $Row.Label, $Row.FileSystem, (Format-Size $Row.FreeBytes))
}

function Format-StorageLine {
    param($Row)
    $now = Get-StorageNowText -Row $Row
    return ('{0,-12} {1,-9} {2,-58} {3,-34} {4}' -f $Row.Key, (Format-Size $Row.SizeBytes), $Row.What, $now, $Row.Disk)
}

function Show-Storage {
    param([object[]]$Rows)
    Write-Table (@($Rows) | ForEach-Object {
            $now = Get-StorageNowText -Row $_
            [pscustomobject]@{ Key = $_.Key; Size = (Format-Size $_.SizeBytes); 'What happens' = $_.What; Now = $now; Where = $_.Disk }
        })
}

# Way 1 marks the place for the VMs, never types it. Returns @{ Key; Cancelled; Shown }.
function Select-Storage {
    param([object[]]$Rows, [string]$Letter)
    $lines = @($Rows | ForEach-Object { Format-StorageLine $_ })
    $label = "Mark the ONE place for the VMs; Hyper-V's folders go there. A 'keep' line keeps its own drive letter; " +
        "any other place gets $($Letter):. An existing volume keeps its data."
    $r = Show-MarkDialog -Title 'Where the VMs go' -Label $label -Lines $lines -Max 1
    if (-not $r.Shown) {
        $keys = @(for ($i = 1; $i -le $Rows.Count; $i++) { Get-PortKey $i })
        $r = Show-MarkList -Lines $lines -Keys $keys -Max 1
    }
    $key = ''
    if (@($r.Indexes).Count -gt 0) { $key = $Rows[[int]@($r.Indexes)[0]].Key }
    return @{ Key = $key; Cancelled = $r.Cancelled; Shown = $r.Shown }
}
