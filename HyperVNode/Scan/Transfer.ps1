# The transfer test, run only on the administrator's yes: how fast this host's data volume takes
# data, and how fast data travels between this host and one cluster node. It writes one test file
# on each side and deletes both. Nothing else on the node is touched.

$script:RateChunk = 4MB
# FILE_FLAG_NO_BUFFERING: no file cache between the program and the disk or the network. Without
# it a file just written is read back from this host's own memory, and the "rate" is a cache figure.
$script:NoCacheFlag = 0x20000000
$script:TestFilePattern = 'HVNode-speedtest-*.tmp'
# The size of the test file on each side.
$script:TransferSizeMB = 1024

# Opens the test file. $Direct: past the file cache and, for a write, waiting for the disk.
function Open-RateStream {
    param([string]$Path, [string]$Mode, [bool]$Direct)
    $flags = [int][System.IO.FileOptions]::SequentialScan
    if ($Direct) { $flags = $script:NoCacheFlag }
    if ($Direct -and $Mode -eq 'write') { $flags = $flags -bor [int][System.IO.FileOptions]::WriteThrough }
    $options = [System.Enum]::ToObject([System.IO.FileOptions], $flags)
    $how = @([System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
    if ($Mode -eq 'write') { $how = @([System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None) }
    return New-Object System.IO.FileStream($Path, $how[0], $how[1], $how[2], $script:RateChunk, $options)
}

# Moves data through an open stream, in whole blocks, until the size or the time is reached (a
# write past the file cache takes whole blocks only, so a size is rounded up to the next block).
# Returns the bytes moved.
function Copy-RateData {
    param($Stream, [string]$Mode, [int64]$Bytes, [int]$MaxSeconds)
    $buffer = New-Object byte[] $script:RateChunk
    if ($Mode -eq 'write') { (New-Object System.Random).NextBytes($buffer) }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $done = [int64]0
    while ($done -lt $Bytes -and $watch.Elapsed.TotalSeconds -lt $MaxSeconds) {
        $n = $script:RateChunk
        if ($Mode -eq 'write') { $Stream.Write($buffer, 0, $n) } else { $n = $Stream.Read($buffer, 0, $n) }
        if ($n -le 0) { break }
        $done += $n
    }
    return $done
}

# One timed pass over a file, from opening it to closing it. Returns MB per second.
function Measure-FilePass {
    param([string]$Path, [string]$Mode, [int]$SizeMB, [bool]$Direct, [int]$MaxSeconds)
    $stream = $null
    $done = [int64]0
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $stream = Open-RateStream -Path $Path -Mode $Mode -Direct $Direct
        $done = Copy-RateData -Stream $stream -Mode $Mode -Bytes ([int64]$SizeMB * 1MB) -MaxSeconds $MaxSeconds
        if ($Mode -eq 'write') { $stream.Flush($true) }
    }
    finally {
        if ($stream) { $stream.Dispose() }
    }
    $seconds = $watch.Elapsed.TotalSeconds
    if ($done -le 0 -or $seconds -le 0) { return 0.0 }
    return [math]::Round(($done / 1MB) / $seconds, 1)
}

# The rate of one pass: 'write' makes the file with $SizeMB of data, 'read' reads it. It is tried
# past the file cache first. Returns @{ MBps; Direct }: MBps 0 when it could not be done; Direct
# $false when only the cached way worked, so the figure may be a cache figure.
function Measure-FileRate {
    param([string]$Path, [ValidateSet('write', 'read')][string]$Mode, [int]$SizeMB = 1024, [int]$MaxSeconds = 30)
    $result = @{ MBps = 0.0; Direct = $true }
    $pass = @{ Path = $Path; Mode = $Mode; SizeMB = $SizeMB; MaxSeconds = $MaxSeconds }
    try { $result.MBps = Measure-FilePass @pass -Direct $true } catch { $result.MBps = 0.0 }
    if ($result.MBps -gt 0) { return $result }
    $result.Direct = $false
    try { $result.MBps = Measure-FilePass @pass -Direct $false } catch { $result.MBps = 0.0 }
    return $result
}

# The free space on the system drive of a node (its temp folder is there), or $null when unread.
function Get-NodeSystemFreeBytes {
    param([string]$NodeFqdn)
    try {
        $os = Get-CimInstance -ComputerName $NodeFqdn -ClassName Win32_OperatingSystem -ErrorAction Stop
        $filter = "DeviceID='$($os.SystemDrive)'"
        $disk = Get-CimInstance -ComputerName $NodeFqdn -ClassName Win32_LogicalDisk -Filter $filter -ErrorAction Stop
        return [int64]$disk.FreeSpace
    }
    catch { return $null }
}

# What must hold before the test writes anything. Returns '' or the reason it does not run.
function Get-TransferBlock {
    param($Cfg, [string]$NodeFqdn, [int]$SizeMB)
    $letter = "$($Cfg.DriveLetter)"
    if ("$($letter):" -ieq "$env:SystemDrive") { return 'the data volume is the Windows drive: the test never writes there' }
    $volume = Get-Volume -DriveLetter $letter -ErrorAction SilentlyContinue
    if (-not $volume) { return "the data volume $($letter): was not found" }
    if ([int64]$volume.SizeRemaining -lt ([int64]$SizeMB * 2MB)) { return "the data volume $($letter): has less than $($SizeMB * 2) MB free" }
    $free = Get-NodeSystemFreeBytes -NodeFqdn $NodeFqdn
    if ($null -ne $free -and $free -lt 10GB) { return 'the system drive of the node has less than 10 GB free: the test does not write there' }
    return ''
}

# Deletes the test files of this script in a folder, also those an earlier run left. Never throws.
# Returns what may still be there: each file that could not be deleted, and (unless -Quiet) the
# folder itself when it could not be looked into.
function Remove-TransferFiles {
    param([string]$Folder, [switch]$Quiet)
    $left = @()
    try {
        foreach ($f in @(Get-ChildItem -LiteralPath $Folder -Filter $script:TestFilePattern -File -ErrorAction Stop)) {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath $f.FullName)) { continue }
            Write-Line 'WARN' "The test file $($f.FullName) could not be deleted: delete it by hand."
            $left += "$($f.FullName)"
        }
    }
    catch {
        if ($Quiet) { return $left }
        Write-Line 'WARN' "The folder $Folder could not be checked for a test file left behind."
        $left += "$Folder (not checked: look for $script:TestFilePattern there)"
    }
    return $left
}

# The three passes: this host's data volume takes a file; a file goes to the node; it comes back.
function Invoke-TransferPasses {
    param($Result, [string]$Local, [string]$Remote)
    Write-Line 'INFO' "Transfer test: writing $($Result.sizeMB) MB to $Local"
    $write = Measure-FileRate -Path $Local -Mode write -SizeMB $Result.sizeMB
    Write-Line 'INFO' "Transfer test: sending $($Result.sizeMB) MB to $($Result.node) and reading it back"
    $up = Measure-FileRate -Path $Remote -Mode write -SizeMB $Result.sizeMB
    $down = @{ MBps = 0.0; Direct = $true }
    if ($up.MBps -gt 0) { $down = Measure-FileRate -Path $Remote -Mode read -SizeMB $Result.sizeMB }
    $Result.diskWriteMBps = $write.MBps
    $Result.uploadMBps = $up.MBps
    $Result.downloadMBps = $down.MBps
    $Result.direct = ($write.Direct -and $up.Direct -and $down.Direct)
}

# Closes the result: was anything measured, and no network figure above what the link can carry.
function Complete-TransferResult {
    param($Result, [double]$LinkGbps)
    $Result.measured = ($Result.downloadMBps -gt 0)
    if (-not $Result.measured) {
        $Result.error = "the test file could not be written to or read from $($Result.node) " +
            '(its administrative share ADMIN$ must be open to this account, on TCP 445)'
        return
    }
    $cap = [math]::Round($LinkGbps * $script:MBPerGbps, 1)
    if ($cap -le 0) { return }
    foreach ($key in 'uploadMBps', 'downloadMBps') {
        if ($Result[$key] -gt $cap) { $Result[$key] = $cap; $Result.capped = $true }
    }
}

# The transfer test against one node. $LinkGbps: the slowest link of the two sides. Returns the
# result; its keys keep this order (they become JSON). measured $false: error says why. left: the
# test files that may still be there after the test (the caller says so; it is not part of the scan).
function Measure-TransferPath {
    param($Cfg, [string]$NodeName, [string]$NodeFqdn, [double]$LinkGbps = 0, [int]$SizeMB = $script:TransferSizeMB)
    $result = [ordered]@{
        measured = $false; node = $NodeName; sizeMB = $SizeMB; diskWriteMBps = 0; uploadMBps = 0; downloadMBps = 0
        error = ''; direct = $true; capped = $false; left = @()
    }
    $result.error = Get-TransferBlock -Cfg $Cfg -NodeFqdn $NodeFqdn -SizeMB $SizeMB
    if ($result.error) { return $result }
    $name = 'HVNode-speedtest-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp'
    $localDir = "$($Cfg.DriveLetter):\"
    $remoteDir = "\\$NodeFqdn\ADMIN`$\Temp"
    $null = Remove-TransferFiles -Folder $localDir -Quiet
    $null = Remove-TransferFiles -Folder $remoteDir -Quiet
    try { Invoke-TransferPasses -Result $result -Local ($localDir + $name) -Remote "$remoteDir\$name" }
    finally { $result.left = @(Remove-TransferFiles -Folder $localDir) + @(Remove-TransferFiles -Folder $remoteDir) }
    Complete-TransferResult -Result $result -LinkGbps $LinkGbps
    return $result
}
