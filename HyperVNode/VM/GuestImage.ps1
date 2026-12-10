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

# True when a disk file that is not small holds nothing all the same: the VM is off, its disk is
# opened read-only without a drive letter, and Windows shows it as not initialized. That is what
# step 1.9 leaves when it fails after the image was put on: Install-GuestImage empties the disk
# again, but the file does not shrink. A disk that cannot be opened is not known to be empty, and
# only a disk that this function opened is closed by it.
function Test-GuestDiskBlank {
    param($Cfg, [string]$Vhd)
    $vm = Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $vm -or "$($vm.State)" -ne 'Off') { return $false }
    $opened = $false
    try {
        $image = Mount-VHD -Path $Vhd -ReadOnly -NoDriveLetter -Passthru -ErrorAction Stop
        $opened = $true
        return ("$(($image | Get-Disk).PartitionStyle)" -eq 'RAW')
    }
    catch { return $false }
    finally { if ($opened) { Dismount-VHD -Path $Vhd -ErrorAction SilentlyContinue } }
}

# True when the disk of the test VM is still empty: its file holds less than an operating system,
# or it is larger and holds no partition (Test-GuestDiskBlank: an installation that did not end).
function Test-GuestDiskEmpty {
    param($Cfg)
    $drive = Get-VMHardDiskDrive -VMName $Cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $drive -or -not $drive.Path) { return $false }
    $vhd = Get-VHD -Path $drive.Path -ErrorAction SilentlyContinue
    if (-not $vhd) { return $false }
    if ([int64]$vhd.FileSize -lt $script:EmptyVhdBytes) { return $true }
    return (Test-GuestDiskBlank -Cfg $Cfg -Vhd "$($drive.Path)")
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

# Runs one bcdboot.exe and returns @{ Code; Said }: its exit code and its lines, also those it
# writes as errors. Both are taken from the program itself, so that none of them lands on the
# screen: with /v bcdboot writes many lines that read like failures also when it ends well (seen on
# a real server). On its own, so that a test can stand in for the program.
function Invoke-BcdBoot {
    param([string]$Exe, [string[]]$With)
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $Exe
    $info.Arguments = ($With -join ' ')
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $run = [System.Diagnostics.Process]::Start($info)
    $errors = $run.StandardError.ReadToEndAsync()
    $text = $run.StandardOutput.ReadToEnd()
    $run.WaitForExit()
    $said = @("$text`n$($errors.Result)" -split "`r?`n" | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    return @{ Code = [int]$run.ExitCode; Said = $said }
}

# Writes the boot files with one bcdboot.exe and returns @{ Code; Why }. It is run with /v: without
# it bcdboot says only that it failed, with it the line that names the cause is there. Why holds
# its lines that name an error or a failure (the last six), or all it said when none does.
function Write-GuestBootFiles {
    param([string]$Exe, $Letters)
    $ran = Invoke-BcdBoot -Exe $Exe -With @("$($Letters.Windows):\Windows", '/s', "$($Letters.System):", '/f', 'UEFI', '/v')
    $why = @($ran.Said | Where-Object { $_ -match 'error|fail' })
    if ($why.Count -eq 0) { $why = @($ran.Said) }
    return @{ Code = [int]$ran.Code; Why = (@($why | Select-Object -Last 6) -join ' | ') }
}

# Puts the image on the Windows partition and writes the boot files to the EFI system partition:
# with the bcdboot of this server, and when that one fails, with the bcdboot of the image itself. A
# newer Windows does not always write the boot files of an older one (it looks for boot files that
# an older image does not hold), and the image's own bcdboot knows its own files. Both failures are
# named in what is thrown, each with what bcdboot said.
function Copy-GuestImage {
    param([string]$ImageFile, [int]$Index, $Letters)
    $null = Expand-WindowsImage -ImagePath $ImageFile -Index $Index -ApplyPath "$($Letters.Windows):\" -ErrorAction Stop
    $first = Write-GuestBootFiles -Exe (Join-Path (Join-Path "$env:SystemRoot" 'System32') 'bcdboot.exe') -Letters $Letters
    if ($first.Code -eq 0) { return }
    $failed = "the boot files could not be written (bcdboot ended with $($first.Code)): $($first.Why)"
    $inImage = "$($Letters.Windows):\Windows\System32\bcdboot.exe"
    if (-not (Test-Path -LiteralPath $inImage -PathType Leaf)) { throw $failed }
    Write-Line 'INFO' ("The bcdboot of this server did not write the boot files (it ended with $($first.Code): $($first.Why)). " +
        'The bcdboot of the image itself is run now.')
    $second = Write-GuestBootFiles -Exe $inImage -Letters $Letters
    if ($second.Code -eq 0) { Write-Line 'OK' 'the boot files are written, with the bcdboot of the image itself'; return }
    throw "$failed. The bcdboot of the image itself ended with $($second.Code): $($second.Why)"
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
