# The entry "Logs" of the first page: one zip for support. It only reads, and writes one zip file,
# HyperV-Node-support_<stamp>.zip, next to the script. It holds the logs of that folder (every log of a
# run, every detail log, every file of Windows events) and the wizard's own files that hold no VM list.
# The files that hold the VM list of the site go in only after a yes. The first file of the zip, CONTENTS.txt,
# lists the others: each with its size, the time it was last written and what it is, and what a reader sees.

# The wizard's files that hold no VM list, each with what it is (CONTENTS.txt says it): the notes of the steps and of
# the helpers, the answers, the records of the moves (step 5 with its copy, step 16), the parameters of the new cluster, the
# record and the commands of the delegation, the names of the ports, the RAID notes.
$script:SupportStateKinds = [ordered]@{ 'HyperV-Node.phases.json' = 'the notes of the steps'
    'HyperV-Node.helpers.json' = 'the notes of the helpers'; 'HyperV-Node.answers.json' = 'the answers'
    'HyperV-Node.moves.json' = 'the record of the moves'; 'HyperV-Node.moves.json.bak' = 'the copy of the record of the moves'
    'HyperV-Node.cluster-moves.json' = 'the record of the moves of step 16'; 'HyperV-Node.newcluster.json' = 'the parameters of the new cluster'
    'HyperV-Node.delegation-record.json' = 'the record of the delegation'; 'HyperV-Node.delegation-commands.txt' = 'the commands of the delegation'
    'HyperV-Node.port-names.json' = 'the names of the ports'; 'HyperV-Node.raid.json' = 'the RAID notes'
}
# The files that name VMs of the site which no move touched, each with what it is: the scan, the VM list, the sizing report, the migration
# report, the page of step 16, the notes of step 11 (every VM of a paused node) and of step 17 (the disk files on the old volumes).
$script:SupportVmListKinds = [ordered]@{ 'HyperV-Node.scan.json' = 'the scan: the VMs of both sides'; 'HyperV-Node.vms.csv' = 'the VM list'
    'HyperV-Node.report.html' = 'the sizing report'; 'HyperV-Node.migration.html' = 'the migration report'
    'HyperV-Node.cluster-move.html' = 'the page of step 16'; 'HyperV-Node.drain.json' = 'the notes of step 11: the VMs of a paused node'
    'HyperV-Node.takedown.json' = 'the notes of step 17: what the old cluster leaves'
}
# The logs, by the end of their names, each with what it is (the detail log first: its name ends in .log as well).
$script:SupportLogKinds = [ordered]@{ '.detail.log' = 'the detail log of a run: every line, question, answer, task and error, with its time'
    '.events.csv' = 'the Windows events of a run'; '.log' = 'the log of a run: what its window showed'
}
# The name of the list of the zip, its first file.
$script:SupportListName = 'CONTENTS.txt'
# Whether the first page named helper L after a failed task in this run (Write-SupportZipHint).
$script:SupportHintSaid = $false

# The files for the zip, as full paths: the logs of the folder, then the wizard's files that are there;
# with $WithVmList the files with the VM list too.
function Get-SupportFiles {
    param([string]$Folder, [bool]$WithVmList)
    $logs = @('HyperV-Node_*.log', 'HyperV-Node_*.events.csv' | ForEach-Object { [System.IO.Directory]::GetFiles($Folder, $_) } |
            Where-Object { $_ -match '(\.log|\.events\.csv)\z' } | Sort-Object)
    $names = @($script:SupportStateKinds.Keys)
    if ($WithVmList) { $names += @($script:SupportVmListKinds.Keys) }
    $state = @($names | ForEach-Object { [System.IO.Path]::Combine($Folder, $_) } | Where-Object { [System.IO.File]::Exists($_) })
    return @($logs + $state)
}

# A free name for the zip: HyperV-Node-support_<stamp>.zip, with -2, -3 ... when it is taken.
function Get-SupportZipPath {
    param([string]$Folder)
    $stamp = Get-TimeStamp 'yyyyMMdd-HHmmss'
    $path = [System.IO.Path]::Combine($Folder, "HyperV-Node-support_$stamp.zip")
    for ($n = 2; $n -le 99 -and [System.IO.File]::Exists($path); $n++) { $path = [System.IO.Path]::Combine($Folder, "HyperV-Node-support_$stamp-$n.zip") }
    return $path
}

# After an entry or a run that ended with a failed task (exit code 3): one INFO line that names helper L. At the
# first page it says so after each such entry. $AtEnd (the run ends): it says to start the wizard again, and only
# when the first page did not say it in this run already.
function Write-SupportZipHint {
    param([int]$ExitCode, [switch]$AtEnd)
    if ($ExitCode -ne 3 -or ($AtEnd -and $script:SupportHintSaid)) { return }
    $how = 'choose L on the first page'
    if ($AtEnd) { $how = 'start the wizard again and choose L on the first page' }
    Write-Line 'INFO' "A task failed. To send its logs to support, $how`: it collects them in one zip (it only reads, and writes one zip file)."
    $script:SupportHintSaid = $true
}

# What a file of the zip is, in words, by its name.
function Get-SupportFileKind {
    param([string]$Name)
    foreach ($map in @($script:SupportStateKinds, $script:SupportVmListKinds)) { if ($map.Contains($Name)) { return $map[$Name] } }
    foreach ($end in @($script:SupportLogKinds.Keys)) {
        if ($Name.EndsWith($end, [System.StringComparison]::OrdinalIgnoreCase)) { return $script:SupportLogKinds[$end] }
    }
    return 'a file of the wizard'
}

# What the zip takes of each file, read now: its name, its bytes, the time it was last written (UTC) and what it
# is. The bytes are read from the open file, so a log that is still written (the log of this run) is counted as it is now.
function Get-SupportFileFacts {
    param([string[]]$Files)
    return @(foreach ($f in @($Files)) {
            $in = [System.IO.File]::Open($f, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try { $bytes = [long]$in.Length } finally { $in.Dispose() }
            $name = [System.IO.Path]::GetFileName($f)
            @{ Path = $f; Name = $name; Bytes = $bytes; Time = [System.IO.File]::GetLastWriteTimeUtc($f); Kind = Get-SupportFileKind -Name $name }
        })
}

# The text of CONTENTS.txt: what the zip is, what a reader sees, and one line per file: its name, its size, when it
# was last written (UTC) and what it is, in the order of the zip.
function Get-SupportListText {
    param([string]$ZipName, $Facts, [bool]$WithVmList)
    $lines = @("$ZipName, written $(Get-DetailUtcText): $(@($Facts).Count) files and this list.",
        (Get-SupportZipSaid -WithVmList $WithVmList -Names @($Facts | ForEach-Object { $_.Name })),
        'Each file is taken as it was when the zip was written. Per file: its name | its size | when it was last written (UTC) | what it is.', '')
    foreach ($f in @($Facts)) { $lines += "$($f.Name) | $(Format-Number $f.Bytes) bytes | $(Get-DetailUtcText -Time $f.Time) | $($f.Kind)" }
    return (($lines -join "`r`n") + "`r`n")
}

# Copies the first $Count bytes of $In to $Out, fewer when the file holds fewer by now.
function Copy-SupportBytes {
    param($In, $Out, [long]$Count)
    $buffer = New-Object byte[] 81920
    $left = $Count
    while ($left -gt 0) {
        $got = $In.Read($buffer, 0, [int][math]::Min([long]$buffer.Length, $left))
        if ($got -le 0) { break }
        $Out.Write($buffer, 0, $got)
        $left -= $got
    }
}

# Puts one file into the zip under its own name: the bytes its facts counted, so that the zip holds what
# CONTENTS.txt says. The file is read while others may still write it: the log of this run is open.
function Add-SupportZipEntry {
    param($Zip, $Fact)
    $entry = $Zip.CreateEntry($Fact.Name, [System.IO.Compression.CompressionLevel]::Optimal)
    $in = [System.IO.File]::Open($Fact.Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    try {
        $out = $entry.Open()
        try { Copy-SupportBytes -In $in -Out $out -Count $Fact.Bytes } finally { $out.Dispose() }
    }
    finally { $in.Dispose() }
}

# Puts the list into the zip as its first file, CONTENTS.txt (UTF-8).
function Add-SupportZipList {
    param($Zip, [string]$Text)
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($Text)
    $out = $Zip.CreateEntry($script:SupportListName, [System.IO.Compression.CompressionLevel]::Optimal).Open()
    try { $out.Write($bytes, 0, $bytes.Length) } finally { $out.Dispose() }
}

# Writes the zip, as a new file: the list first, then the files of $Facts. A zip that could not be finished is
# removed again, and the error is thrown.
function Write-SupportZip {
    param([string]$Path, $Facts, [string]$List)
    Add-Type -AssemblyName System.IO.Compression
    $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::CreateNew)
    $done = $false
    try {
        $zip = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
        try { Add-SupportZipList -Zip $zip -Text $List; foreach ($f in @($Facts)) { Add-SupportZipEntry -Zip $zip -Fact $f } } finally { $zip.Dispose() }
        $done = $true
    }
    finally {
        $stream.Dispose()
        if (-not $done) { try { [System.IO.File]::Delete($Path) } catch { $null = $_ } }
    }
}

# What a reader of the zip sees, in one sentence. $Names: the files of the zip.
function Get-SupportZipSaid {
    param([bool]$WithVmList, [string[]]$Names = @())
    $list = ''
    if ($Names -contains 'HyperV-Node.newcluster.json') { $list = ', the addresses of the new cluster and its place in Azure' }
    if ($WithVmList) { $list += ', and the VM list of both sides with the size of every VM' }
    return ('A reader of the zip sees the names of this server, of the cluster and its nodes, of the accounts that signed in ' +
        "and of the VMs that were touched$list. It holds no password.")
}

# The entry: asks for the VM list (Enter = no), writes the zip with its list and says where, how big, how many
# files and what a reader sees. Returns 0, or 1 when there was nothing to put in or the zip could not be written.
function Invoke-SupportZip {
    param($Cfg)
    Write-Title 'Logs: collect them in one zip for support'
    Write-Line 'INFO' 'It only reads, and writes one zip file next to the script.'
    Save-DetailEvents
    $folder = Split-Path -Parent (Get-OutputPath -Name 'HyperV-Node.phases.json')
    $why = @('The scan, the VM list (HyperV-Node.vms.csv), the reports, and the notes of steps 11 and 17 name the VMs',
        'of both sides, with their size. Without them the zip names the VMs that the logs name: those that were touched.')
    $withList = Read-YesNo -Question 'Put the files with the VM list of this site into the zip as well?' -Why $why
    $files = @(Get-SupportFiles -Folder $folder -WithVmList $withList)
    if ($files.Count -eq 0) { Write-Line 'WARN' "No log and no file of the wizard is in $folder`: no zip was written."; return 1 }
    $path = Get-SupportZipPath -Folder $folder
    try {
        $facts = @(Get-SupportFileFacts -Files $files)
        Write-SupportZip -Path $path -Facts $facts -List (Get-SupportListText -ZipName (Split-Path -Leaf $path) -Facts $facts -WithVmList $withList)
    }
    catch { Write-Line 'FAIL' "The zip $path could not be written: $($_.Exception.Message)"; return 1 }
    $bytes = (New-Object System.IO.FileInfo($path)).Length
    $size = "$(Format-Number ($bytes / 1MB) 1) MB, $(Format-Number $bytes) bytes"
    Write-Line 'OK' "Written: $path ($size, $($files.Count) files and their list $script:SupportListName)."
    Write-Line 'INFO' (Get-SupportZipSaid -WithVmList $withList -Names @($facts | ForEach-Object { $_.Name }))
    return 0
}
