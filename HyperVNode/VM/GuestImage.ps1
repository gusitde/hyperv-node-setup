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

# True when a bcdboot.exe knows the option /offline: asked of the program itself (its help).
function Test-BcdBootOffline {
    param([string]$Exe)
    $help = Invoke-BcdBoot -Exe $Exe -With @('/?')
    return (@($help.Said | Where-Object { $_ -match '^/offline(\s|$)' }).Count -gt 0)
}

# The ways to write the boot files, in the order they are tried: @{ Name; Exe; More; Copy }.
# 1. The bcdboot of this server with /offline, when it knows that option. The disk belongs to
#    another computer. Without /offline a newer bcdboot lets the firmware of THIS server decide
#    which boot files it takes: on a server whose firmware trusts the newer boot manager it asks
#    the image for boot files that an older image does not hold, and ends with 193 (seen on real
#    servers; with /offline the same image was written and started a VM with Secure Boot).
# 2. The bcdboot of this server as it is (an older Windows does not know /offline).
# 3. The bcdboot of the image itself, run from a copy (Copy-GuestBcdBoot).
function Get-GuestBootWays {
    param($Letters)
    $own = Join-Path (Join-Path "$env:SystemRoot" 'System32') 'bcdboot.exe'
    $ways = @()
    if (Test-BcdBootOffline -Exe $own) { $ways += @{ Name = 'with the bcdboot of this server and /offline'; Exe = $own; More = @('/offline') } }
    $ways += @{ Name = 'with the bcdboot of this server'; Exe = $own; More = @() }
    $inImage = "$($Letters.Windows):\Windows\System32\bcdboot.exe"
    if (-not (Test-Path -LiteralPath $inImage -PathType Leaf)) { return $ways }
    $ways += @{ Name = 'with the bcdboot of the image itself'; Exe = $inImage; More = @(); Copy = $true }
    return $ways
}

# The bcdboot of the image, copied alone into a new folder of this server's temp folder; returns
# the path of the copy. Started where it lies in the image it loads the image's own program
# libraries, and a newer Windows ends it at once (0xC0E90002, seen on a real server); the copy
# alone loads the libraries of this server and runs.
function Copy-GuestBcdBoot {
    param([string]$From)
    $folder = Join-Path ([System.IO.Path]::GetTempPath()) ('hvnode-bcdboot-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $folder -ErrorAction Stop
    $exe = Join-Path $folder 'bcdboot.exe'
    Copy-Item -LiteralPath $From -Destination $exe -ErrorAction Stop
    return $exe
}

# Writes the boot files in one way ($Way of Get-GuestBootWays) and returns @{ Code; Why }. bcdboot
# is run with /v: without it bcdboot says only that it failed, with it the line that names the
# cause is there. Why holds its lines that name an error or a failure (the last six; not the lines
# of its sixty tries of one copy), or all it said when none does. A copy of the image's bcdboot is
# removed again with its folder.
function Write-GuestBootFiles {
    param($Way, $Letters)
    $with = @("$($Letters.Windows):\Windows", '/s', "$($Letters.System):", '/f', 'UEFI', '/v') + @($Way.More | Where-Object { $_ })
    $exe = "$($Way.Exe)"
    if ($Way.Copy) { $exe = Copy-GuestBcdBoot -From $exe }
    try { $ran = Invoke-BcdBoot -Exe $exe -With $with }
    finally { if ($Way.Copy) { Remove-Item -LiteralPath (Split-Path -Parent $exe) -Recurse -Force -ErrorAction SilentlyContinue } }
    $why = @($ran.Said | Where-Object { $_ -match 'error|fail' -and $_ -notmatch '\(Attempt \d+ of \d+\)' })
    if ($why.Count -eq 0) { $why = @($ran.Said) }
    return @{ Code = [int]$ran.Code; Why = (@($why | Select-Object -Last 6) -join ' | ') }
}

# Puts the image on the Windows partition and writes the boot files to the EFI system partition,
# in the first way of Get-GuestBootWays that works. Nothing is said when the first way works. When
# a later one does, each way that failed is named in an INFO line with what bcdboot said, and the
# one that worked in an OK line. When none works, what is thrown names every way and its result.
function Copy-GuestImage {
    param([string]$ImageFile, [int]$Index, $Letters)
    $null = Expand-WindowsImage -ImagePath $ImageFile -Index $Index -ApplyPath "$($Letters.Windows):\" -ErrorAction Stop
    $failed = @()
    foreach ($way in @(Get-GuestBootWays -Letters $Letters)) {
        $ran = Write-GuestBootFiles -Way $way -Letters $Letters
        if ($ran.Code -ne 0) { $failed += "$($way.Name) bcdboot ended with $($ran.Code) ($($ran.Why))"; continue }
        foreach ($line in $failed) { Write-Line 'INFO' "The boot files were not written $line." }
        if ($failed.Count -gt 0) { Write-Line 'OK' "the boot files are written $($way.Name)" }
        return
    }
    throw "the boot files could not be written: $($failed -join '; ')"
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
