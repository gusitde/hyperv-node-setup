# Mocks of the storage cmdlets. The ones that change something change the world like a real server:
#   Initialize-Disk   the disk's PartitionStyle becomes GPT
#   New-Partition     the partition exists on that disk, with its letter (no volume yet)
#   Format-Volume     the volume of that letter exists as NTFS, with the label given, as big as the disk
#                     (the world flag FormatFails = n makes the next n formats fail: nothing is formatted then)
#   Set-Partition     the volume and the letter move to the new letter
# ASCII only.

# The disk that holds a letter, or $null.
function global:Get-HVDiskOfLetter {
    param([string]$Letter)
    $number = $global:HVWorld.LetterDisk[$Letter]
    if ($null -eq $number) { return $null }
    return @($global:HVWorld.Disks | Where-Object { [int]$_.Number -eq [int]$number })[0]
}

# New-Partition: a partition on the disk, numbered after the ones that are there.
function global:Add-HVNewPartition {
    param([int]$DiskNumber, [string]$DriveLetter)
    $W = $global:HVWorld
    $old = @()
    if ($W.DiskParts.ContainsKey($DiskNumber)) { $old = @($W.DiskParts[$DiskNumber]) }
    $number = $old.Count + 1
    $disk = @($W.Disks | Where-Object { [int]$_.Number -eq $DiskNumber })[0]
    $letter = [char]0
    if ($DriveLetter) { $letter = [char]"$DriveLetter".ToUpper(); $W.LetterDisk["$DriveLetter".ToUpper()] = $DiskNumber }
    $part = [pscustomobject]@{ Type = 'Basic'; PartitionNumber = $number; DriveLetter = $letter; Offset = 1MB; Size = [int64]$disk.Size
        IsBoot = $false; IsSystem = $false; VolumeKey = "$($DiskNumber):$number"; DiskNumber = $DiskNumber }
    $W.DiskParts[$DiskNumber] = $old + $part
    return $part
}

# Format-Volume: the volume of the letter, as big as its disk, almost all free.
function global:Set-HVVolumeFormatted {
    param([string]$Letter, [string]$FileSystem, [string]$Label)
    $W = $global:HVWorld
    if ($W.FormatFails -gt 0) { $W.FormatFails--; throw 'No MSFT_Volume objects found' }
    $size = [int64]7000000000000
    $disk = Get-HVDiskOfLetter -Letter $Letter
    if ($disk) { $size = [int64]$disk.Size }
    $W.Volumes[$Letter] = [pscustomobject]@{ DriveType = 'Fixed'; Size = $size; SizeRemaining = [int64]($size - 10GB)
        FileSystem = $FileSystem; FileSystemLabel = $Label }
}

# Set-Partition -NewDriveLetter: the partition, its volume and the letter move to the new letter.
function global:Move-HVPartitionLetter {
    param([int]$DiskNumber, [int]$PartitionNumber, [string]$NewLetter)
    $W = $global:HVWorld
    $new = "$NewLetter".ToUpper()
    $part = @($W.DiskParts[$DiskNumber] | Where-Object { [int]$_.PartitionNumber -eq $PartitionNumber })[0]
    if (-not $part) { throw "no partition $PartitionNumber on disk $DiskNumber" }
    $old = ''
    if ($part.PSObject.Properties['DriveLetter'] -and [int][char]$part.DriveLetter -ne 0) { $old = "$($part.DriveLetter)".ToUpper() }
    $volume = $null
    if ($old -and $W.Volumes.ContainsKey($old)) { $volume = $W.Volumes[$old]; $W.Volumes.Remove($old); $W.LetterDisk.Remove($old) }
    elseif ($part.PSObject.Properties['VolumeKey'] -and $W.PartVols.ContainsKey("$($part.VolumeKey)")) {
        $volume = $W.PartVols["$($part.VolumeKey)"]; $W.PartVols.Remove("$($part.VolumeKey)")
    }
    if ($volume) { $W.Volumes[$new] = $volume }
    $W.LetterDisk[$new] = $DiskNumber
    $part | Add-Member -NotePropertyName DriveLetter -NotePropertyValue ([char]$new) -Force
}

function global:Install-HVMocksDiskReads {
    Mock Get-Disk {
        Add-HVCall 'Get-Disk'
        $d = @($global:HVWorld.Disks)
        if ($null -ne $Number) { $d = @($d | Where-Object { $_.Number -eq $Number }) }
        foreach ($x in $d) { $x }
    }
    Mock Get-Partition {
        Add-HVCall 'Get-Partition'
        $W = $global:HVWorld
        if ($null -ne $DriveLetter) { Get-HVPartitionOfLetter -Letter "$DriveLetter".ToUpper() }
        elseif ($null -ne $DiskNumber -and $W.DiskParts.ContainsKey([int]$DiskNumber)) {
            foreach ($p in $W.DiskParts[[int]$DiskNumber]) { if ($null -eq $PartitionNumber -or [int]$p.PartitionNumber -eq [int]$PartitionNumber) { $p } }
        }
    }
    Mock Get-Volume {
        Add-HVCall 'Get-Volume'
        if ($null -ne $Partition) { Get-HVVolumeOfPartition -Partition $Partition; return }
        $l = "$DriveLetter".ToUpper()
        if ($global:HVWorld.Volumes.ContainsKey($l)) { $global:HVWorld.Volumes[$l] }
    }
}

# Get-Partition -DriveLetter: the partition that holds the letter.
function global:Get-HVPartitionOfLetter {
    param([string]$Letter)
    $W = $global:HVWorld
    if (-not $W.LetterDisk.ContainsKey($Letter)) { return }
    [pscustomobject]@{ DriveLetter = $Letter; DiskNumber = [int]$W.LetterDisk[$Letter]; Type = 'Basic'; PartitionNumber = 1
        IsBoot = ($W.BootLetters -contains $Letter); IsSystem = $false }
}

# Get-Volume on a partition: by its letter, or by the key of a partition without a letter.
function global:Get-HVVolumeOfPartition {
    param($Partition)
    $W = $global:HVWorld
    $l = "$($Partition.DriveLetter)".ToUpper()
    if ($l -and $W.Volumes.ContainsKey($l)) { $W.Volumes[$l] }
    elseif ($Partition.PSObject.Properties['VolumeKey'] -and $W.PartVols.ContainsKey("$($Partition.VolumeKey)")) { $W.PartVols["$($Partition.VolumeKey)"] }
}

function global:Install-HVMocksDiskChanges {
    Mock Set-Disk { Add-HVCall 'Set-Disk' }
    Mock Initialize-Disk {
        Add-HVCall 'Initialize-Disk'
        @($global:HVWorld.Disks | Where-Object { [int]$_.Number -eq [int]$Number }) | ForEach-Object { $_.PartitionStyle = $PartitionStyle }
    }
    Mock New-Partition { Add-HVCall 'New-Partition'; Add-HVNewPartition -DiskNumber $DiskNumber -DriveLetter $DriveLetter }
    Mock Format-Volume {
        Add-HVCall 'Format-Volume'
        if ($null -ne $Partition) { Add-HVCall 'Format-Volume:Partition' }
        $letter = $DriveLetter
        if ($null -ne $Partition) { $letter = "$($Partition.DriveLetter)" }
        Set-HVVolumeFormatted -Letter $letter.ToUpper() -FileSystem $FileSystem -Label $NewFileSystemLabel
    }
    Mock Set-Partition {
        Add-HVCall 'Set-Partition'
        $global:HVWorld.SetPartitionArgs = "$DiskNumber/$PartitionNumber/$NewDriveLetter"
        Move-HVPartitionLetter -DiskNumber $DiskNumber -PartitionNumber $PartitionNumber -NewLetter $NewDriveLetter
    }
}

function global:Install-HVMocksStorage {
    Install-HVMocksDiskReads
    Install-HVMocksDiskChanges
}
