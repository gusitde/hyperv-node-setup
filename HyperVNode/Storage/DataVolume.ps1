# Step 1.2: makes the chosen place the data volume.

# The chosen place, checked again right before the change: the same partition (offset) or the same disk.
function Assert-TargetStillSafe {
    param($Target)
    $d = Get-Disk -Number $Target.DiskNumber -ErrorAction Stop
    if ("$($d.UniqueId)" -ne $Target.DiskUniqueId -or "$($d.SerialNumber)".Trim() -ne "$($Target.Serial)") {
        throw "disk $($Target.DiskNumber) is no longer the disk of the plan (the disk numbers changed). Nothing was changed."
    }
    if ($Target.Kind -eq 'volume') {
        $p = Get-Partition -DiskNumber $Target.DiskNumber -PartitionNumber $Target.PartitionNumber -ErrorAction Stop
        $why = "partition $($Target.PartitionNumber) of disk $($Target.DiskNumber) changed since the plan. Nothing was changed."
        if ([int64]$p.Offset -ne $Target.Offset) { throw $why }
    }
    if ($Target.Kind -eq 'free' -and [int64]$d.LargestFreeExtent -ne [int64]$Target.SizeBytes) {
        $sizes = @($Target.DiskNumber, (Format-Size $Target.SizeBytes), (Format-Size $d.LargestFreeExtent))
        throw ('the free space on disk {0} changed since the plan ({1}, now {2}). Nothing was changed.' -f $sizes)
    }
}

# Formats a partition made by this run, tried three times (the new volume may not be visible yet).
function Format-NewPartition {
    param($Cfg, $Partition, [int]$DiskNumber)
    $format = @{ Partition = $Partition; FileSystem = 'NTFS'; AllocationUnitSize = 65536; NewFileSystemLabel = $Cfg.VolumeLabel }
    for ($try = 1; $try -le 3; $try++) {
        try {
            $null = Format-Volume @format -Confirm:$false -ErrorAction Stop
            return
        }
        catch {
            if ($try -eq 3) { throw "the partition on disk $DiskNumber was made, but formatting it failed three times: $($_.Exception.Message)" }
            Start-Sleep -Seconds 5
        }
    }
}

# An existing volume gets the drive letter of the settings, unless it has it already.
function Set-TargetLetter {
    param($Cfg, $Target)
    if ($Target.Letter -eq $Cfg.DriveLetter) { return }
    $where = @{ DiskNumber = $Target.DiskNumber; PartitionNumber = $Target.PartitionNumber }
    Set-Partition @where -NewDriveLetter $Cfg.DriveLetter -ErrorAction Stop
}

# Makes the chosen place the data volume with the drive letter of the settings.
function Set-DataTarget {
    param($Cfg, $Target)
    Assert-TargetStillSafe $Target
    switch ($Target.Kind) {
        'volume' { Set-TargetLetter -Cfg $Cfg -Target $Target }
        'free' {
            $part = New-Partition -DiskNumber $Target.DiskNumber -UseMaximumSize -DriveLetter $Cfg.DriveLetter -ErrorAction Stop
            Format-NewPartition -Cfg $Cfg -Partition $part -DiskNumber $Target.DiskNumber
        }
        'disk' {
            $style = "$((Get-Disk -Number $Target.DiskNumber -ErrorAction Stop).PartitionStyle)"
            if ($style -ne 'RAW') { throw "disk $($Target.DiskNumber) is no longer empty. Nothing was changed." }
            Initialize-Disk -Number $Target.DiskNumber -PartitionStyle GPT -ErrorAction Stop
            $part = New-Partition -DiskNumber $Target.DiskNumber -UseMaximumSize -DriveLetter $Cfg.DriveLetter -ErrorAction Stop
            Format-NewPartition -Cfg $Cfg -Partition $part -DiskNumber $Target.DiskNumber
        }
    }
}

# What to tell the administrator about a volume that has the letter but no usable file system.
function Get-RawVolumeText {
    param([string]$Letter, $DiskNumber, [string]$Label)
    $text = '{0}: has no file system the script can use (disk {1}). If it is the partition this script made and its format ' +
        'failed, format it yourself, then choose phase 1 again:  Format-Volume -DriveLetter {0} -FileSystem NTFS -AllocationUnitSize 65536 ' +
        "-NewFileSystemLabel '{2}'. If you do not know what it is, do not format it."
    return ($text -f $Letter, $DiskNumber, $Label)
}

# Why the volume under a drive letter cannot hold the VMs because of where it is: the Windows or
# system volume, a disk that is not a local disk of this server (the kinds the STORAGE list never
# offers: USB, iSCSI, Fibre Channel ...), or a disk that belongs to a cluster. '' when it can.
function Get-DataVolumeDiskProblem {
    param([string]$Letter, $Partition)
    if (-not $Partition) { return '' }
    if ($Partition.IsBoot -or $Partition.IsSystem) { return "$($Letter): is the Windows or system volume. Choose another drive letter." }
    if ($null -eq $Partition.DiskNumber) { return '' }
    $disk = Get-Disk -Number $Partition.DiskNumber -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $disk) { return '' }
    if ($script:SkipPlaceBusTypes -contains "$($disk.BusType)") {
        return "$($Letter): is on a $($disk.BusType) disk: the VMs must be on a local disk of this server. Choose another drive letter."
    }
    if ($disk.IsClustered) { return "$($Letter): is on a disk that belongs to a cluster. Choose another drive letter." }
    return ''
}

# Returns @{ State = ready | absent | conflict; Detail }.
function Get-DataVolumeState {
    param($Cfg)
    $l = $Cfg.DriveLetter
    $vol = Get-Volume -DriveLetter $l -ErrorAction SilentlyContinue
    if (-not $vol) {
        if (Get-PSDrive -Name $l -PSProvider FileSystem -ErrorAction SilentlyContinue) {
            return @{ State = 'conflict'; Detail = "$($l): is taken by a network or substituted drive. Choose another drive letter." }
        }
        return @{ State = 'absent'; Detail = '' }
    }
    if ("$($vol.DriveType)" -ne 'Fixed') { return @{ State = 'conflict'; Detail = "$($l): is a $($vol.DriveType) drive. Choose another drive letter." } }
    $part = @(Get-Partition -DriveLetter $l -ErrorAction SilentlyContinue) | Select-Object -First 1
    $unfit = Get-DataVolumeDiskProblem -Letter $l -Partition $part
    if ($unfit) { return @{ State = 'conflict'; Detail = $unfit } }
    $fs = "$($vol.FileSystem)"
    if (($fs -eq '' -or $fs -eq 'RAW') -and $part) {
        return @{ State = 'conflict'; Detail = (Get-RawVolumeText -Letter $l -DiskNumber $part.DiskNumber -Label $Cfg.VolumeLabel) }
    }
    if ($fs -notin @('NTFS', 'ReFS')) {
        return @{ State = 'conflict'; Detail = "$($l): has the file system '$fs', not NTFS or ReFS." }
    }
    if ([int64]$vol.Size -lt $script:MinTargetBytes) {
        return @{ State = 'conflict'; Detail = ('{0}: is only {1}. Choose another drive letter.' -f $l, (Format-Size $vol.Size)) }
    }
    $facts = @($l, $vol.FileSystemLabel, (Format-Size $vol.Size), $fs, (Format-Size $vol.SizeRemaining))
    return @{ State = 'ready'; Detail = ('{0}: {1}, {2}, {3}, {4} free' -f $facts) }
}

function Assert-DiskStillSafe {
    param($Cfg, $Row)
    $disk = Get-Disk -Number $Row.Number -ErrorAction Stop
    $now = Get-DiskRow -Disk $disk -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -MinBytes $Cfg.MinBytes
    if (-not $now.Choosable -or $now.UniqueId -ne $Row.UniqueId) {
        $why = "$($now.Reason)"
        if (-not $why) { $why = 'another disk has this number now' }
        throw "Disk $($Row.Number) changed since the plan ($why). Nothing was erased."
    }
}

function Initialize-DataDisk {
    param($Cfg, $Row)
    Assert-DiskStillSafe -Cfg $Cfg -Row $Row
    $n = $Row.Number
    $disk = Get-Disk -Number $n -ErrorAction Stop
    # Storage cmdlets are module functions: they do not see this script's Stop preference.
    if ("$($disk.PartitionStyle)" -eq 'RAW') { Initialize-Disk -Number $n -PartitionStyle GPT -ErrorAction Stop }
    $part = New-Partition -DiskNumber $n -UseMaximumSize -DriveLetter $Cfg.DriveLetter -ErrorAction Stop
    # The partition object this run made is formatted, not the letter: the new volume may not
    # be visible under its letter yet ("No MSFT_Volume objects found").
    Format-NewPartition -Cfg $Cfg -Partition $part -DiskNumber $n
}
