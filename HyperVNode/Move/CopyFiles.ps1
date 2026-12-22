# The move by copy: the files. The VM's own files are listed from the VM itself (its configuration
# and every disk), copied one by one through a stream that also takes their SHA-256, and the copy
# is compared with what was read. A file on a node is reached through the node's administrative
# share, as everywhere in step 5: no remote session is opened. A file that is there already at
# the destination is never written over.

# The configuration files of a VM: every file named after its id in the folder "Virtual Machines"
# of its configuration (.vmcx its settings, .vmgs the state of its firmware, .vmrs its run state).
function Get-MoveCopyConfigFiles {
    param([string]$ConfigFolder, [string]$Id)
    $dir = Join-Path $ConfigFolder 'Virtual Machines'
    return @(Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction Stop | Where-Object { $_.Name -like "$Id.*" } | ForEach-Object { $_.FullName })
}

# A path of one side of a plan as this server opens it: as it is on this server, through the
# administrative share on a node ($Fqdn). Throws when the path cannot be reached that way.
function ConvertTo-MoveCopyPath {
    param([string]$Fqdn, [string]$Path)
    if (-not $Fqdn) { return $Path }
    $share = ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $Path
    if (-not $share) { throw "the path $Path on $Fqdn cannot be reached through an administrative share" }
    return $share
}

# What a move by copy copies: @{ From; To; Kind; Leaf; Source; Made; Hash } per file. From and To are paths as this
# server opens them. The configuration goes to <Folder>\Virtual Machines, every disk to
# <Folder>\Virtual Hard Disks. $ConfigFolder: the VM's configuration location at the source.
function Get-MoveCopyList {
    param($Plan, [string]$ConfigFolder)
    $toFqdn = Get-MoveCopyFqdn -Plan $Plan -Side 'to'
    $config = ConvertTo-MoveCopyPath -Fqdn "$($Plan.From)" -Path $ConfigFolder
    $base = ConvertTo-MoveCopyPath -Fqdn $toFqdn -Path "$($Plan.Folder)"
    $list = @()
    foreach ($file in @(Get-MoveCopyConfigFiles -ConfigFolder $config -Id "$($Plan.Row.id)")) {
        $leaf = [System.IO.Path]::GetFileName($file)
        $list += @{ From = $file; To = (Join-Path (Join-Path $base 'Virtual Machines') $leaf); Kind = 'configuration'; Leaf = $leaf }
    }
    foreach ($disk in @($Plan.Row.files | Where-Object { $_ })) {
        $leaf = [System.IO.Path]::GetFileName("$($disk.Path)")
        $from = ConvertTo-MoveCopyPath -Fqdn "$($Plan.From)" -Path "$($disk.Path)"
        $list += @{ From = $from; To = (Join-Path (Join-Path $base 'Virtual Hard Disks') $leaf); Kind = 'disk'; Leaf = $leaf; Source = "$($disk.Path)" }
    }
    if (@($list | Where-Object { $_.Kind -eq 'configuration' -and $_.Leaf -like '*.vmcx' }).Count -ne 1) {
        throw "the configuration file of $($Plan.Row.name) was not found in $config\Virtual Machines"
    }
    return $list
}

# The progress of a read, for its bar: what is said, and the percent. The sizes are counted as wide
# numbers: a disk file is larger than a 32-bit number holds (the first copy of a real disk stopped
# on that).
function Get-MoveReadProgress {
    param([int64]$Done, [int64]$Total, [double]$Seconds)
    $rate = Format-Number (([double]$Done / 1MB) / [math]::Max([double]1, $Seconds))
    $percent = 0
    if ($Total -gt 0) { $percent = [int][math]::Floor(100 * ([double]$Done / [double]$Total)) }
    $said = "$(Format-Number ([double]$Done / 1GB) 1) of $(Format-Number ([double]$Total / 1GB) 1) GB, $rate MB/s"
    return @{ Status = $said; Percent = [math]::Min(100, $percent) }
}

# Reads a file to its end through $Each (a script block that gets the buffer and the count of each
# read), with a progress bar that is renewed every $PollSeconds. Returns the bytes read. A file is
# opened so that nobody else writes it meanwhile: a disk that something still writes is not
# copied. -Shared opens it beside a writer: Hyper-V keeps the configuration files of a VM open
# for writing, also while the VM is off (seen on a real server).
function Read-MoveFileStream {
    param([string]$Path, [string]$What, [int]$PollSeconds, [scriptblock]$Each, [switch]$Shared)
    $share = [System.IO.FileShare]::Read
    if ($Shared) { $share = [System.IO.FileShare]::ReadWrite }
    $in = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share, 1MB)
    try {
        $buffer = New-Object byte[] (4MB)
        $done = [int64]0
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $shown = [double]0
        while (($n = $in.Read($buffer, 0, $buffer.Length)) -gt 0) {
            & $Each $buffer $n
            $done += $n
            if ($watch.Elapsed.TotalSeconds - $shown -lt [math]::Max(1, $PollSeconds)) { continue }
            $shown = $watch.Elapsed.TotalSeconds
            $now = Get-MoveReadProgress -Done $done -Total $in.Length -Seconds $shown
            Write-Progress -Activity $What -Status $now.Status -PercentComplete $now.Percent
        }
        return $done
    }
    finally { $in.Close(); Write-Progress -Activity $What -Completed }
}

# Copies one file of the list ($File) and returns the SHA-256 of what was read from the source, as
# hex; the count of the bytes that were read is noted in the file's entry (Bytes). The file at the
# destination must not be there: it is made new, never written over, and only a file that this run
# made is marked so (Made), which is what an undo may remove.
function Copy-MoveFile {
    param($File, [string]$What, [int]$PollSeconds)
    $dir = [System.IO.Path]::GetDirectoryName($File.To)
    if (-not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $out = New-Object System.IO.FileStream($File.To, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None, 1MB)
    $File.Made = $true
    $write = { param($buffer, $n) $out.Write($buffer, 0, $n); $null = $sha.TransformBlock($buffer, 0, $n, $null, 0) }
    $read = @{ Path = $File.From; What = $What; PollSeconds = $PollSeconds; Each = $write; Shared = ($File.Kind -eq 'configuration') }
    try {
        $File.Bytes = [int64](Read-MoveFileStream @read)
        $null = $sha.TransformFinalBlock((New-Object byte[] 0), 0, 0)
    }
    finally { $out.Close() }
    return ([System.BitConverter]::ToString($sha.Hash) -replace '-', '')
}

# The SHA-256 of a file as it is now, read to its end, as hex. -Shared reads it beside a writer (a
# configuration file, which Hyper-V holds open).
function Get-MoveFileHash {
    param([string]$Path, [string]$What, [int]$PollSeconds, [switch]$Shared)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $add = { param($buffer, $n) $null = $sha.TransformBlock($buffer, 0, $n, $null, 0) }
    $null = Read-MoveFileStream -Path $Path -What $What -PollSeconds $PollSeconds -Each $add -Shared:$Shared
    $null = $sha.TransformFinalBlock((New-Object byte[] 0), 0, 0)
    return ([System.BitConverter]::ToString($sha.Hash) -replace '-', '')
}

# The size of a file for a line: in GB as Windows shows them, in MB or KB below that.
function Format-MoveFileSize {
    param([int64]$Bytes)
    if ($Bytes -ge 1GB) { return ((Format-Number ($Bytes / 1GB) 1) + ' GB') }
    if ($Bytes -ge 1MB) { return ((Format-Number ($Bytes / 1MB)) + ' MB') }
    return ((Format-Number ($Bytes / 1KB)) + ' KB')
}

# What a copy came to, in one line: how much, in which time and at which rate, and the time of
# the read back. The rate is the measure of the next stop time on this path.
function Get-MoveCopySumText {
    param($Sum)
    $rate = Format-Number (([double]$Sum.Bytes / 1MB) / [math]::Max([double]1, [double]$Sum.Copy))
    $text = "Copied $(Format-MoveFileSize $Sum.Bytes) in $(Format-StepTime ([int]$Sum.Copy)) ($rate MB/s)"
    if ($Sum.Back -gt 0) { $text += "; the copies were read back and compared in $(Format-StepTime ([int]$Sum.Back))" }
    return "$text."
}

# The size of a file as it is now, asked of the file itself through an open handle. The size that
# a folder lists can be an old one while a program holds the file open: Hyper-V holds the
# configuration files of a VM, and the run state file of a VM that was just shut down on a node was
# listed with the size it had before (seen on real servers: the move back stopped on it).
function Get-MoveFileLength {
    param([string]$Path)
    $share = [System.IO.FileShare]'ReadWrite, Delete'
    $in = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share)
    try { return [int64]$in.Length } finally { $in.Close() }
}

# True when a file is still what was read from it: its size now, and its SHA-256 read again.
function Test-MoveFileAsRead {
    param($File, [int]$PollSeconds)
    if ((Get-MoveFileLength -Path $File.From) -ne [int64]$File.Bytes) { return $false }
    $now = Get-MoveFileHash -Path $File.From -What "Reading $($File.Leaf) again" -PollSeconds $PollSeconds -Shared
    return ($now -eq $File.Hash)
}

# Copies one file of the list. A disk is opened so that nobody writes it meanwhile. A configuration
# file is read beside Hyper-V, which may still write it for a moment after the VM went off: when
# the file is not what was read any more, the copy is removed and made again, every PollSeconds and
# for at most the minutes of the setting GuestStopMinutes.
function Copy-MoveFileSettled {
    param($File, $Cfg)
    $poll = [int]$Cfg.PollSeconds
    $until = [DateTime]::UtcNow.AddMinutes([int]$Cfg.GuestStopMinutes)
    while ($true) {
        $File.Hash = Copy-MoveFile -File $File -What "Copying $($File.Leaf)" -PollSeconds $poll
        if ($File.Kind -ne 'configuration' -or (Test-MoveFileAsRead -File $File -PollSeconds $poll)) { return }
        if ([DateTime]::UtcNow -ge $until) { throw "$($File.Leaf) kept changing while it was copied: Hyper-V still writes it" }
        Write-Line 'INFO' "$($File.Leaf) changed while it was copied (Hyper-V still wrote it): it is copied again."
        Remove-Item -LiteralPath $File.To -Force -ErrorAction Stop
        Start-Sleep -Seconds ([math]::Max(1, $poll))
    }
}

# Compares one copy with what was read: by its size (the bytes that were read, not a size from a
# list), and (unless the setting CopyVerify says size) by reading the copy back and comparing its
# SHA-256. Returns the seconds of the read back. Throws when the copy differs.
function Confirm-MoveFileCopy {
    param($File, $Cfg)
    if ((Get-MoveFileLength -Path $File.To) -ne [int64]$File.Bytes) { throw "the copy of $($File.Leaf) has another size than the file" }
    if ("$($Cfg.CopyVerify)" -eq 'size') { return [double]0 }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $back = Get-MoveFileHash -Path $File.To -What "Reading the copy of $($File.Leaf) back" -PollSeconds ([int]$Cfg.PollSeconds)
    if ($back -ne $File.Hash) { throw "the copy of $($File.Leaf) is not the file that was read (its SHA-256 differs)" }
    Write-Line 'OK' "$($File.Leaf): the copy is the same as the file (SHA-256 $($File.Hash.Substring(0, 16))...)"
    return $watch.Elapsed.TotalSeconds
}

# After the disks are copied, which takes the longest: every configuration file is read once more
# at its source. One that Hyper-V wrote meanwhile is copied and compared again, so that the copies
# are the files as they are at the end.
function Update-MoveConfigCopies {
    param([object[]]$List, $Cfg)
    foreach ($file in @($List | Where-Object { $_ -and $_.Kind -eq 'configuration' })) {
        if (Test-MoveFileAsRead -File $file -PollSeconds ([int]$Cfg.PollSeconds)) { continue }
        Write-Line 'INFO' "$($file.Leaf) was written by Hyper-V during the copy of the disks: it is copied again."
        $file.Whole = $false
        Remove-Item -LiteralPath $file.To -Force -ErrorAction Stop
        Copy-MoveFileSettled -File $file -Cfg $Cfg
        $null = Confirm-MoveFileCopy -File $file -Cfg $Cfg
        $file.Whole = $true
    }
}

# Copies every file of the list and compares each copy with what was read (Confirm-MoveFileCopy).
# A file whose copy is the same is marked Whole (for the lines of a copy that is broken off). Throws at
# the first file that differs or cannot be copied; what was copied until then stays for the caller to remove.
function Copy-MoveFiles {
    param([object[]]$List, $Cfg)
    $sum = @{ Bytes = [int64]0; Copy = [double]0; Back = [double]0 }
    foreach ($file in @($List)) {
        Write-Line 'INFO' "Copying the $($file.Kind) $($file.Leaf) ($(Format-MoveFileSize (Get-MoveFileLength -Path $file.From))) ..."
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Copy-MoveFileSettled -File $file -Cfg $Cfg
        $sum.Bytes += [int64]$file.Bytes; $sum.Copy += $watch.Elapsed.TotalSeconds
        $sum.Back += Confirm-MoveFileCopy -File $file -Cfg $Cfg
        $file.Whole = $true
    }
    Update-MoveConfigCopies -List $List -Cfg $Cfg
    Write-Line 'INFO' (Get-MoveCopySumText -Sum $sum)
}

# Removes the copies that this run made (Made: a file that was there before is never touched), and
# the two folders they were put in when those are empty then. Used when a move by copy fails
# before the VM is registered at the destination. Returns what could not be removed; a copy that
# cannot be looked at (the destination does not answer any more) is one of them.
function Remove-MoveCopies {
    param([object[]]$List)
    $left = @()
    foreach ($file in @($List | Where-Object { $_ -and $_.Made })) {
        Remove-Item -LiteralPath $file.To -Force -ErrorAction SilentlyContinue
        if (-not (Test-MoveOpenGone -Open $file.To)) { $left += $file.To }
    }
    foreach ($dir in @($List | Where-Object { $_ -and $_.Made } | ForEach-Object { [System.IO.Path]::GetDirectoryName($_.To) } | Select-Object -Unique)) {
        $empty = ((Test-Path -LiteralPath $dir) -and @(Get-ChildItem -LiteralPath $dir -Force).Count -eq 0)
        if ($empty) { Remove-Item -LiteralPath $dir -Force -ErrorAction SilentlyContinue }
    }
    return $left
}
