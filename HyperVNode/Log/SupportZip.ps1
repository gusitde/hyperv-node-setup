# The entry "Logs" of the first page: one zip for support. It only reads, and writes one zip file,
# HyperV-Node-support_<stamp>.zip, next to the script. It holds the logs of that folder (every log of a
# run, every detail log, every file of Windows events) and the wizard's own files that hold no VM list.
# The files that hold the VM list of the site go in only after a yes.

# The wizard's files that hold no VM list: the notes of the phases, the answers, the record of the moves
# and its copy, the record and the commands of the delegation, the names of the ports, the RAID notes.
$script:SupportStateFiles = @('HyperV-Node.phases.json', 'HyperV-Node.answers.json', 'HyperV-Node.moves.json', 'HyperV-Node.moves.json.bak',
    'HyperV-Node.delegation-record.json', 'HyperV-Node.delegation-commands.txt', 'HyperV-Node.port-names.json', 'HyperV-Node.raid.json')
# The files with the VM list of the site: the scan, the VM list, the sizing report, the migration report.
$script:SupportVmListFiles = @('HyperV-Node.scan.json', 'HyperV-Node.vms.csv', 'HyperV-Node.report.html', 'HyperV-Node.migration.html')

# The files for the zip, as full paths: the logs of the folder, then the wizard's files that are there;
# with $WithVmList the files with the VM list too.
function Get-SupportFiles {
    param([string]$Folder, [bool]$WithVmList)
    $logs = @('HyperV-Node_*.log', 'HyperV-Node_*.events.csv' | ForEach-Object { [System.IO.Directory]::GetFiles($Folder, $_) } |
            Where-Object { $_ -match '(\.log|\.events\.csv)\z' } | Sort-Object)
    $names = @($script:SupportStateFiles)
    if ($WithVmList) { $names += $script:SupportVmListFiles }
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

# Puts one file into the zip under its own name. The file is read while others may still write it: the
# log of this run is open.
function Add-SupportZipEntry {
    param($Zip, [string]$File)
    $entry = $Zip.CreateEntry([System.IO.Path]::GetFileName($File), [System.IO.Compression.CompressionLevel]::Optimal)
    $in = [System.IO.File]::Open($File, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    try {
        $out = $entry.Open()
        try { $in.CopyTo($out) } finally { $out.Dispose() }
    }
    finally { $in.Dispose() }
}

# Writes the zip, as a new file. A zip that could not be finished is removed again, and the error is thrown.
function Write-SupportZip {
    param([string]$Path, [string[]]$Files)
    Add-Type -AssemblyName System.IO.Compression
    $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::CreateNew)
    $done = $false
    try {
        $zip = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
        try { foreach ($f in @($Files)) { Add-SupportZipEntry -Zip $zip -File $f } } finally { $zip.Dispose() }
        $done = $true
    }
    finally {
        $stream.Dispose()
        if (-not $done) { try { [System.IO.File]::Delete($Path) } catch { $null = $_ } }
    }
}

# What a reader of the zip sees, in one sentence.
function Get-SupportZipSaid {
    param([bool]$WithVmList)
    $list = ''
    if ($WithVmList) { $list = ', and the VM list of both sides with the size of every VM' }
    return ('A reader of the zip sees the names of this server, of the cluster and its nodes, of the accounts that signed in ' +
        "and of the VMs that were touched$list. It holds no password.")
}

# The entry: asks for the VM list (Enter = no), writes the zip and says where, how big, how many files
# and what a reader sees. Returns 0, or 1 when there was nothing to put in or the zip could not be written.
function Invoke-SupportZip {
    param($Cfg)
    Write-Title 'Logs: collect them in one zip for support'
    Write-Line 'INFO' 'It only reads, and writes one zip file next to the script.'
    Save-DetailEvents
    $folder = Split-Path -Parent (Get-OutputPath -Name 'HyperV-Node.phases.json')
    $why = @('The scan, the VM list (HyperV-Node.vms.csv) and the two reports name every VM of both sides, with its size.',
        'Without them the zip names the VMs that the logs name: those that were touched.')
    $withList = Read-YesNo -Question 'Put the files with the VM list of this site into the zip as well?' -Why $why
    $files = @(Get-SupportFiles -Folder $folder -WithVmList $withList)
    if ($files.Count -eq 0) { Write-Line 'WARN' "No log and no file of the wizard is in $folder`: no zip was written."; return 1 }
    $path = Get-SupportZipPath -Folder $folder
    try { Write-SupportZip -Path $path -Files $files }
    catch { Write-Line 'FAIL' "The zip $path could not be written: $($_.Exception.Message)"; return 1 }
    $bytes = (New-Object System.IO.FileInfo($path)).Length
    Write-Line 'OK' "Written: $path ($(Format-Number ($bytes / 1MB) 1) MB, $(Format-Number $bytes) bytes, $($files.Count) files)."
    Write-Line 'INFO' (Get-SupportZipSaid -WithVmList $withList)
    return 0
}
