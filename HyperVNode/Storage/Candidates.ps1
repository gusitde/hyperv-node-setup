# The STORAGE list: every place the VMs could go, disk by disk.

# Every place the VMs can go, each with a key for the STORAGE list and DataTarget:
#   volume  an existing NTFS or ReFS volume (D:, or Disk1Part3 without a letter): it gets the drive
#           letter of the settings; nothing on it is erased
#   asis    "keep D:": an existing volume with a letter, used as it is under that letter (then it is
#           the data volume); the only choice for a volume that something uses by its letter (a share,
#           a service, SQL Server, the page file, this script ...)
#   free    the largest free space on a GPT disk (Disk0Free), also on the disk of C:: a new volume there
#   disk    a RAW disk (Disk2): ERASED and set up whole
# Never listed: C:, the Windows, boot, system, EFI, reserved, recovery and hidden partitions, USB/SD/
# virtual/iSCSI/Fibre Channel disks, clustered, offline or read-only disks, and places under 100 GB.
# Storage Spaces virtual disks are listed. Every disk or partition of 100 GB or more that gives no
# place leaves a line in $script:StorageWhyNot that says why and how to change that.
function Get-StorageCandidates {
    param([object[]]$Disks, [hashtable]$Protected)
    $min = $script:MinTargetBytes
    $letters = Get-ProtectedLetters
    $script:StorageWhyNot = @()
    $rows = @()
    foreach ($d in @($Disks | Sort-Object Number)) {
        $rows += @(Get-StorageDiskRows -Disk $d -Protected $Protected -Letters $letters -Min $min)
    }
    return $rows
}

# The rows one disk gives to the STORAGE list (none for a disk that is never used). $Letters are
# the protected drive letters, $Min the smallest place in bytes.
function Get-StorageDiskRows {
    param($Disk, [hashtable]$Protected, $Letters, $Min)
    $n = [int]$Disk.Number
    $big = ([int64]$Disk.Size -ge $Min)
    $head = 'disk {0} {1} ({2}, {3})' -f $n, "$($Disk.FriendlyName)", (Format-Size $Disk.Size), "$($Disk.BusType)"
    $skip = Get-StorageSkipReason -Disk $Disk -Number $n
    if ($skip) {
        if ($big) { Add-StorageWhyNot -Text "${head}: $skip." -OnlyWhenEmpty $false }
        return @()
    }
    $info = Get-StorageDiskInfo -Disk $Disk -Number $n -Protected $Protected
    if ($info.Style -eq 'RAW') {
        if (-not $Protected.ContainsKey($n) -and $big) {
            return (Get-StorageSpaceRow -Kind 'disk' -Bytes ([int64]$Disk.Size) -OnlyMsr $false -DiskInfo $info)
        }
        return @()
    }
    return @(Get-StoragePartitionedRows -Disk $Disk -Head $head -Big $big -DiskInfo $info -Letters $Letters -Min $Min)
}

# What the rows of one disk share: its number, its text in the list, its identity (UniqueId and
# serial number) and its partition style.
function Get-StorageDiskInfo {
    param($Disk, [int]$Number, [hashtable]$Protected)
    $style = "$($Disk.PartitionStyle)"
    $serial = "$($Disk.SerialNumber)".Trim()
    $sn = ''
    if ($serial) { $sn = ", serial $serial" }
    $text = 'disk {0} {1} ({2}, {3}{4})' -f $Number, "$($Disk.FriendlyName)", (Format-Size $Disk.Size), "$($Disk.BusType)", $sn
    if ($Protected.ContainsKey($Number)) { $text += ', with Windows' }
    return @{ DiskNumber = $Number; Disk = $text; DiskUniqueId = "$($Disk.UniqueId)"; Serial = $serial; Style = $style }
}

# The rows of a disk with a partition table: its volumes, then its largest free space. $Head is
# the disk's text for the "Not listed" lines, $Big says the disk has 100 GB or more: a big disk
# that holds C: and gives no row leaves its line.
function Get-StoragePartitionedRows {
    param($Disk, [string]$Head, [bool]$Big, [hashtable]$DiskInfo, $Letters, $Min)
    $parts = @(Get-Partition -DiskNumber $DiskInfo.DiskNumber -ErrorAction SilentlyContinue)
    $onlyMsr = (@($parts | Where-Object { "$($_.Type)" -ne 'Reserved' }).Count -eq 0)
    $rows = @()
    $holdsC = $false
    foreach ($p in $parts) {
        $letter = Get-PartLetter $p
        if ($letter -eq 'C') { $holdsC = $true }
        else { $rows += @(Get-StoragePartitionRows -Partition $p -Letter $letter -DiskInfo $DiskInfo -Letters $Letters -Min $Min) }
    }
    $rows += @(Get-StorageFreeRows -Disk $Disk -Head $Head -OnlyMsr $onlyMsr -DiskInfo $DiskInfo -Min $Min)
    if ($holdsC -and $Big -and $rows.Count -eq 0) {
        Add-StorageWhyNot -Text (Get-StorageHoldsCText -Head $Head -Style $DiskInfo.Style) -OnlyWhenEmpty $true
    }
    return $rows
}
