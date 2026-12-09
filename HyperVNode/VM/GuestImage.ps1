# Step 1.9, the image: the operating system is put onto the empty disk of the test VM from the
# installation ISO, without the pages of Windows Setup. The image of the chosen edition is copied to
# the disk as it is (Windows Setup does the same), the boot files are written, and an answer file
# tells Windows what it would otherwise ask at its first start (VM/GuestAnswer.ps1).

# A disk file that holds less than this holds no operating system: a new dynamic disk holds a few
# megabytes of its own structures, an installed Windows many gigabytes.
$script:EmptyVhdBytes = [int64]1GB
# The types of the two partitions, as Windows names them on a GPT disk.
$script:GptBasicData = '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}'
$script:GptEfiSystem = '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'

# The image file of a mounted installation ISO (sources\install.wim, or install.esd), or ''.
function Get-IsoImageFile {
    param([string]$Letter)
    foreach ($name in 'install.wim', 'install.esd') {
        $path = "$Letter`:\sources\$name"
        if ($Letter -and (Test-Path -LiteralPath $path -PathType Leaf)) { return $path }
    }
    return ''
}

# Runs $Do with the ISO mounted read-only; $Do gets the path of its image file. The ISO is taken off
# again whatever happens. Throws when the ISO cannot be mounted or holds no Windows image.
function Use-IsoImage {
    param($Cfg, [string]$Iso, [scriptblock]$Do)
    $mounted = Mount-DiskImage -ImagePath $Iso -Access ReadOnly -PassThru -ErrorAction Stop
    try {
        $wait = @{ Read = { "$(($mounted | Get-Volume -ErrorAction SilentlyContinue).DriveLetter)" }; Done = { param($l) "$($l[0])".Trim() }
            Seconds = [int]$Cfg.SettleSeconds; PollSeconds = [int]$Cfg.PollSeconds }
        $file = Get-IsoImageFile -Letter "$(@(Wait-ForValue @wait)[0])".Trim()
        if (-not $file) { throw "the ISO $Iso holds no Windows image (sources\install.wim): it is not an installation ISO of Windows" }
        return (& $Do $file)
    }
    finally { $null = Dismount-DiskImage -ImagePath $Iso -ErrorAction SilentlyContinue }
}

# The editions an ISO holds, each as @{ Index; Name; Bytes }.
function Get-IsoImages {
    param($Cfg, [string]$Iso)
    $read = { param($file) Get-WindowsImage -ImagePath $file -ErrorAction Stop | ForEach-Object {
            @{ Index = [int]$_.ImageIndex; Name = "$($_.ImageName)"; Bytes = [int64]$_.ImageSize } } }
    return @(Use-IsoImage -Cfg $Cfg -Iso $Iso -Do $read)
}

# The language an image starts in (en-US), read from the image itself.
function Get-ImageLanguage {
    param([string]$File, [int]$Index)
    $image = Get-WindowsImage -ImagePath $File -Index $Index -ErrorAction Stop
    $languages = @($image.Languages)
    if ($languages.Count -eq 0) { return '' }
    return "$($languages[[math]::Max(0, [math]::Min([int]$image.DefaultLanguageIndex, $languages.Count - 1))])"
}

# True when the disk of the test VM is still empty: its file holds less than an operating system.
function Test-GuestDiskEmpty {
    param($Cfg)
    $drive = Get-VMHardDiskDrive -VMName $Cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $drive -or -not $drive.Path) { return $false }
    $vhd = Get-VHD -Path $drive.Path -ErrorAction SilentlyContinue
    return ([bool]$vhd -and [int64]$vhd.FileSize -lt $script:EmptyVhdBytes)
}

# True when step 1.9 has work: the settings ask for it, the guest is Windows, and the VM is not
# there yet or its disk is still empty.
function Test-GuestInstallDue {
    param($Cfg, [bool]$VmExists)
    if (-not $Cfg.VMInstallOS -or "$($Cfg.GuestOS)" -ne 'Windows') { return $false }
    if (-not $VmExists) { return $true }
    return (Test-GuestDiskEmpty -Cfg $Cfg)
}

# The drive letter that a partition holds now.
function Get-GuestPartLetter {
    param([int]$Disk, [int]$Part)
    return "$((Get-Partition -DiskNumber $Disk -PartitionNumber $Part -ErrorAction Stop).DriveLetter)".Trim([char]0, ' ')
}

# Makes the two partitions of a Windows system disk on the mounted, empty disk: the EFI system
# partition and the Windows partition (Windows adds its own reserved partition when the disk is
# initialized). The system partition is made as a data partition, formatted, and only then given
# its type: Windows does not format a partition of that type. Returns @{ System; Windows }: the
# drive letters the two hold while the image is put on.
function New-GuestDiskLayout {
    param([int]$Number)
    Initialize-Disk -Number $Number -PartitionStyle GPT -ErrorAction Stop
    $efi = New-Partition -DiskNumber $Number -Size 260MB -GptType $script:GptBasicData -ErrorAction Stop
    $null = Format-Volume -Partition $efi -FileSystem FAT32 -NewFileSystemLabel 'System' -Confirm:$false -ErrorAction Stop
    $efi | Set-Partition -GptType $script:GptEfiSystem -ErrorAction Stop
    $efi | Add-PartitionAccessPath -AssignDriveLetter -ErrorAction Stop
    $win = New-Partition -DiskNumber $Number -UseMaximumSize -GptType $script:GptBasicData -ErrorAction Stop
    $null = Format-Volume -Partition $win -FileSystem NTFS -NewFileSystemLabel 'Windows' -Confirm:$false -ErrorAction Stop
    $win | Add-PartitionAccessPath -AssignDriveLetter -ErrorAction Stop
    $letters = @{ System = (Get-GuestPartLetter -Disk $Number -Part $efi.PartitionNumber)
        Windows = (Get-GuestPartLetter -Disk $Number -Part $win.PartitionNumber) }
    if (-not $letters.System -or -not $letters.Windows) { throw 'Windows gave the new partitions of the VM disk no drive letter (no letter is free)' }
    return $letters
}

# Puts the image on the Windows partition and writes the boot files to the EFI system partition.
function Copy-GuestImage {
    param([string]$ImageFile, [int]$Index, $Letters)
    $null = Expand-WindowsImage -ImagePath $ImageFile -Index $Index -ApplyPath "$($Letters.Windows):\" -ErrorAction Stop
    $said = & bcdboot.exe "$($Letters.Windows):\Windows" /s "$($Letters.System):" /f UEFI
    if ($LASTEXITCODE -ne 0) { throw "the boot files could not be written (bcdboot ended with $LASTEXITCODE): $(@($said) -join ' ')" }
}

# Mounts the disk of the VM, makes sure it is empty, makes its partitions, puts the image and the
# answer file on it, and lets go of the disk again whatever happens. When it fails after the
# partitions were made, they are taken off again: the disk was empty before, and it is empty again,
# so the step can be chosen again. $Guest: what Windows is told at its first start (New-GuestPlan).
function Install-GuestImage {
    param([string]$Vhd, [string]$ImageFile, [int]$Index, $Guest)
    $disk = Mount-VHD -Path $Vhd -NoDriveLetter -Passthru -ErrorAction Stop | Get-Disk
    $made = $false
    try {
        if ("$($disk.PartitionStyle)" -ne 'RAW') {
            throw "the disk $Vhd is not empty (it holds partitions): the wizard never puts a system on a disk that holds something"
        }
        $made = $true
        $letters = New-GuestDiskLayout -Number $disk.Number
        $Guest.Language = Get-ImageLanguage -File $ImageFile -Index $Index
        Write-Line 'INFO' "Putting '$($Guest.Image)' on the disk of the VM (some minutes; the bar of Windows shows how far it is) ..."
        Copy-GuestImage -ImageFile $ImageFile -Index $Index -Letters $letters
        Save-GuestAnswer -Windows $letters.Windows -Guest $Guest
        $made = $false
    }
    finally {
        if ($made) { Clear-Disk -Number $disk.Number -RemoveData -RemoveOEM -Confirm:$false -ErrorAction SilentlyContinue }
        Dismount-VHD -Path $Vhd -ErrorAction SilentlyContinue
    }
}
