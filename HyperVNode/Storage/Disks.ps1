# The disks of the server: which are protected, which are empty.

# The drive letters whose volumes are never touched: C:, the Windows drive, the page file, this
# script, its log and TEMP. Letter -> reason.
function Get-ProtectedLetters {
    $letters = [ordered]@{ 'C' = 'holds C:' }
    $places = @("$env:SystemDrive", "$(Get-ScriptFolder)", "$script:LogFile", "$env:TEMP")
    foreach ($pf in @(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction SilentlyContinue)) { $places += "$($pf.Name)" }
    foreach ($place in $places) {
        if ($place -match '^([A-Za-z]):') {
            $l = $Matches[1].ToUpperInvariant()
            if (-not $letters.Contains($l)) { $letters[$l] = "holds $($l): (Windows, page file, this script, its log or TEMP)" }
        }
    }
    return $letters
}

function Get-ProtectedDisks {
    param([object[]]$Disks)
    $protected = @{}
    $add = {
        param([int]$Num, [string]$Why)
        if (-not $protected.ContainsKey($Num)) { $protected[$Num] = $Why }
        elseif ($protected[$Num] -notlike "*$Why*") { $protected[$Num] = $protected[$Num] + "; $Why" }
    }
    foreach ($d in $Disks) {
        if ($d.IsBoot) { & $add ([int]$d.Number) 'boot disk' }
        if ($d.IsSystem) { & $add ([int]$d.Number) 'system disk' }
    }
    $letters = Get-ProtectedLetters
    foreach ($l in @($letters.Keys)) {
        foreach ($p in @(Get-Partition -DriveLetter $l -ErrorAction SilentlyContinue)) { & $add ([int]$p.DiskNumber) $letters[$l] }
    }
    return $protected
}

# Offline disks are never empty here: Windows keeps a shared SAS/SCSI LUN offline because
# another host may own it, and a disk used whole by another OS also reads as RAW.
function Test-DiskIsEmpty {
    param($Disk)
    if ($Disk.IsOffline) { return $false }
    $style = "$($Disk.PartitionStyle)"
    if ($style -eq 'RAW') { return $true }
    if ($style -ne 'GPT') { return $false }
    foreach ($p in @(Get-Partition -DiskNumber $Disk.Number -ErrorAction SilentlyContinue)) {
        if ("$($p.Type)" -ne 'Reserved') { return $false }
    }
    return $true
}

# Do: USE (picked by itself: an empty PERC virtual disk, bus RAID), CHOOSE (empty, other bus:
# used only when its number is given), SKIP (never used; Reason says why).
function Get-DiskRow {
    param($Disk, [hashtable]$Protected, [int64]$MinBytes)
    $n = [int]$Disk.Number
    $readOnly = 'read-only: it may belong to another host or be a snapshot. ' +
        'If it is yours, clear read-only in Disk Management (diskpart), then choose phase 1 again'
    $reason = ''
    if ($Protected.ContainsKey($n)) { $reason = $Protected[$n] }
    elseif ($Disk.IsBoot -or $Disk.IsSystem) { $reason = 'boot or system disk' }
    elseif ("$($Disk.BusType)" -in $script:SkipBusTypes) { $reason = "bus type $($Disk.BusType) is never used" }
    elseif ($Disk.IsClustered) { $reason = 'belongs to a cluster' }
    elseif ($Disk.IsOffline) {
        $reason = 'offline: it may belong to another host. If it is yours, bring it online in Disk Management, then choose phase 1 again'
    }
    elseif ($Disk.IsReadOnly) { $reason = $readOnly }
    elseif ([int64]$Disk.Size -lt $MinBytes) { $reason = 'smaller than ' + (Format-Size $MinBytes) }
    elseif (-not (Test-DiskIsEmpty $Disk)) { $reason = 'not empty (holds partitions, or MBR): never erased by this script' }
    $do = 'SKIP'
    if (-not $reason) {
        $do = 'USE'
        if ("$($Disk.BusType)" -ne 'RAID') { $do = 'CHOOSE'; $reason = "bus $($Disk.BusType), not a PERC virtual disk: used only when chosen by DiskNumber" }
    }
    return [pscustomobject]@{
        Number = $n; Do = $do; Size = (Format-Size $Disk.Size); Bus = "$($Disk.BusType)"
        Style = "$($Disk.PartitionStyle)"; Name = "$($Disk.FriendlyName)"; Reason = $reason
        UniqueId = "$($Disk.UniqueId)"; Use = ($do -eq 'USE'); Choosable = ($do -ne 'SKIP')
    }
}

function Select-DataDisk {
    param($Cfg, [object[]]$Rows)
    $usable = @($Rows | Where-Object { $_.Use })
    if ($Cfg.DiskNumber -ge 0) {
        $row = @($Rows | Where-Object { $_.Number -eq $Cfg.DiskNumber }) | Select-Object -First 1
        if (-not $row) { return @{ Row = $null; Reason = "disk $($Cfg.DiskNumber) does not exist" } }
        if (-not $row.Choosable) { return @{ Row = $null; Reason = "disk $($Cfg.DiskNumber) cannot be used: $($row.Reason)" } }
        if ($Cfg.DiskUniqueId -and $row.UniqueId -ne $Cfg.DiskUniqueId) {
            $why = "disk $($Cfg.DiskNumber) is not the disk that was chosen (its UniqueId differs: the disk numbers changed). Choose the disk again."
            return @{ Row = $null; Reason = $why }
        }
        return @{ Row = $row; Reason = '' }
    }
    if ($usable.Count -eq 1) { return @{ Row = $usable[0]; Reason = '' } }
    $choosable = @($Rows | Where-Object { $_.Choosable })
    if ($usable.Count -eq 0 -and $choosable.Count -gt 0) {
        $numbers = ($choosable | ForEach-Object { $_.Number }) -join ', '
        return @{ Row = $null; Reason = ('no PERC virtual disk qualifies; disk(s) {0} could be used: choose one with DiskNumber.' -f $numbers) }
    }
    if ($usable.Count -eq 0) {
        $why = 'no empty disk of at least {0} was found. Create the virtual disk in the PERC first (iDRAC: Storage > Virtual Disks), ' +
            'and make sure it holds no partitions.'
        return @{ Row = $null; Reason = ($why -f (Format-Size $Cfg.MinBytes)) }
    }
    $numbers = ($usable | ForEach-Object { $_.Number }) -join ', '
    return @{ Row = $null; Reason = ('{0} disks qualify ({1}): choose one with DiskNumber.' -f $usable.Count, $numbers) }
}

# The drive letter of a partition, or '' when it has none (Windows reports a NUL character then).
function Get-PartLetter {
    param($Partition)
    $l = "$($Partition.DriveLetter)"
    if ($l -match '^[A-Za-z]$') { return $l.ToUpperInvariant() }
    return ''
}
