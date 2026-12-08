# The rows of the STORAGE list: what a partition, a free space and a RAW disk give.

# The rows one partition gives: the volume row and the keep row of a usable volume. $DiskInfo is
# what its disk says (Get-StorageDiskInfo). A partition of 100 GB or more that cannot be used
# leaves a line in $script:StorageWhyNot.
function Get-StoragePartitionRows {
    param($Partition, [string]$Letter, [hashtable]$DiskInfo, $Letters, $Min)
    if ($Partition.IsBoot -or $Partition.IsSystem -or "$($Partition.Type)" -in @('System', 'Reserved')) { return @() }
    $partText = 'disk {0} partition {1} ({2}{3})' -f $DiskInfo.DiskNumber, [int]$Partition.PartitionNumber,
        $(if ($Letter) { "$($Letter):, " } else { '' }), (Format-Size $Partition.Size)
    if ([int64]$Partition.Size -lt $Min) { return @() }
    if ($Partition.IsHidden -or $Partition.IsShadowCopy -or $Partition.NoDefaultDriveLetter -or "$($Partition.Type)" -in @('Recovery', 'Unknown')) {
        Add-StorageWhyNot -Text "${partText}: a hidden, recovery or backup partition is not used." -OnlyWhenEmpty $false
        return @()
    }
    $vol = $Partition | Get-Volume -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $vol -or "$($vol.FileSystem)" -notin @('NTFS', 'ReFS')) {
        $fs = 'no file system'
        if ($vol -and "$($vol.FileSystem)") { $fs = "the file system $($vol.FileSystem)" }
        $why = "${partText}: it has $fs, not NTFS or ReFS. If it holds nothing you need, format it NTFS in Disk Management, then choose phase 1 again."
        Add-StorageWhyNot -Text $why -OnlyWhenEmpty $false
        return @()
    }
    $users = Get-StorageVolumeUsers -Letter $Letter -Letters $Letters
    return @(Get-StorageVolumeRows -Partition $Partition -Volume $vol -Letter $Letter -Users $users -DiskInfo $DiskInfo)
}

# Who uses a volume by its letter, as one text ('' when nobody does, or it has no letter). A volume
# that Windows, this run or another program uses by its letter keeps it: the VMs can go on it as
# it is (then it is the data volume under its own letter).
function Get-StorageVolumeUsers {
    param([string]$Letter, $Letters)
    if ($Letter -and $Letters.Contains($Letter)) { return 'Windows, the page file, this script, its log or TEMP' }
    if ($Letter) { return (@(Get-LetterUsers -Letter $Letter) -join ', ') }
    return ''
}

# The rows of a usable volume: the volume row (it gets the new letter) when nothing uses its
# letter, and the keep row (used as it is) when it has a letter.
function Get-StorageVolumeRows {
    param($Partition, $Volume, [string]$Letter, [string]$Users, [hashtable]$DiskInfo)
    $n = $DiskInfo.DiskNumber
    $base = @{
        DiskNumber = $n; PartitionNumber = [int]$Partition.PartitionNumber; Letter = $Letter; Offset = [int64]$Partition.Offset
        SizeBytes = [int64]$Partition.Size; FreeBytes = [int64]$Volume.SizeRemaining
        Label = "$($Volume.FileSystemLabel)"; FileSystem = "$($Volume.FileSystem)"
        Disk = $DiskInfo.Disk; DiskUniqueId = $DiskInfo.DiskUniqueId; Serial = $DiskInfo.Serial; OnlyMsr = $false; Users = $Users
    }
    $rows = @()
    if (-not $Users) {
        $key = "Disk$($n)Part$([int]$Partition.PartitionNumber)"
        if ($Letter) { $key = "$($Letter):" }
        $rows += [pscustomobject](@{ Key = $key; Kind = 'volume'; What = 'existing volume: gets the new letter, nothing is erased' } + $base)
    }
    if ($Letter) {
        $what = "keeps $($Letter):, the VMs go to $($Letter):\Hyper-V; nothing changes"
        if ($Users) { $what = "in use, keeps the letter $($Letter): ($Users)" }
        $rows += [pscustomobject](@{ Key = "keep $($Letter):"; Kind = 'asis'; What = $what } + $base)
    }
    return $rows
}

# The row for the largest free space of a GPT disk. On an MBR disk free space of 100 GB or more
# is not used: that leaves a line in $script:StorageWhyNot ($Head is the disk's text for it).
function Get-StorageFreeRows {
    param($Disk, [string]$Head, [bool]$OnlyMsr, [hashtable]$DiskInfo, $Min)
    $free = [int64]$Disk.LargestFreeExtent
    if ($DiskInfo.Style -eq 'GPT' -and $free -ge $Min) {
        return (Get-StorageSpaceRow -Kind 'free' -Bytes $free -OnlyMsr $OnlyMsr -DiskInfo $DiskInfo)
    }
    if ($DiskInfo.Style -eq 'MBR' -and $free -ge $Min) {
        $text = '{0}: its {1} of free space is not used: it is an MBR disk (a volume on it ends at 2 TB). ' +
            'If the disk holds nothing you need, convert it to GPT (Disk Management: delete its volumes, ' +
            'then right-click the disk > Convert to GPT Disk) and choose phase 1 again.'
        Add-StorageWhyNot -Text ($text -f $Head, (Format-Size $free)) -OnlyWhenEmpty $false
    }
    return @()
}

# The row of a place that holds no volume yet: a RAW disk (Kind disk) or the largest free space
# of a GPT disk (Kind free). $Bytes is the size of the place.
function Get-StorageSpaceRow {
    param([string]$Kind, [int64]$Bytes, [bool]$OnlyMsr, [hashtable]$DiskInfo)
    $key = "Disk$($DiskInfo.DiskNumber)"
    $what = 'RAW disk: ERASED and set up whole (GPT, NTFS 64 KB)'
    if ($Kind -eq 'free') {
        $key = "Disk$($DiskInfo.DiskNumber)Free"
        $what = 'free space: a new volume there, the other partitions stay'
    }
    return [pscustomobject]@{
        Key = $key; Kind = $Kind; DiskNumber = $DiskInfo.DiskNumber; PartitionNumber = 0; Letter = ''; Offset = [int64]0
        SizeBytes = $Bytes; FreeBytes = $Bytes; Label = ''; FileSystem = ''; Disk = $DiskInfo.Disk
        DiskUniqueId = $DiskInfo.DiskUniqueId; Serial = $DiskInfo.Serial; OnlyMsr = $OnlyMsr; Users = ''; What = $what
    }
}
