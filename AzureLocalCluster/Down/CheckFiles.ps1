# Task 17.1: what the files next to the wizard say. The parameters, the records of the steps 5, 11 and 16, the scan of step 3, the list of
# step 17, and a file that a person can put there: the names of the VMs from before the first move. A file that is there and cannot be
# used, or an entry that the reader of a record leaves out, is never taken for "nothing": it is a doubt, and the VMs are then not all
# known. Everything here only reads.

# The most characters of a name of a VM, and the most names that the file of earlier names may hold.
$script:DownCheckNameMost = 100
$script:DownCheckNamesMost = 2000

# The file of the names of the VMs from before the first move: one name in each line. A person writes it, for example from the list of a
# backup. Returns @{ Path; There; Names; Why }: Why says why a file that is there is not used.
function Read-DownCheckNames {
    $out = @{ Path = (Get-OutputPath -Name 'HyperV-Node.vms-before.txt'); There = $false; Names = @(); Why = '' }
    if (-not [System.IO.File]::Exists($out.Path)) { return $out }
    $out.There = $true
    try { $lines = @([System.IO.File]::ReadAllLines($out.Path) | ForEach-Object { "$_".Trim() } | Where-Object { $_ }) }
    catch { $out.Why = "$($out.Path) cannot be read ($(Get-GuardProblem -Problem $_))"; return $out }
    $odd = @($lines | Where-Object { $_.Length -gt $script:DownCheckNameMost -or $_ -match '[\x00-\x1F]' })
    if ($lines.Count -eq 0) { $out.Why = "$($out.Path) holds no name"; return $out }
    $list = ($odd.Count -eq 0 -and $lines.Count -le $script:DownCheckNamesMost)
    if ($list) { $out.Names = @($lines | Sort-Object -Unique) } else { $out.Why = "$($out.Path) is no list with the name of one VM in each line" }
    return $out
}

# How many entries a file of the wizard holds under one key, or -1 when it cannot be read or has no such key.
function Get-DownCheckCount {
    param([string]$Path, [string]$Key)
    try { $file = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json -ErrorAction Stop } catch { return -1 }
    if (-not $file.PSObject.Properties[$Key]) { return -1 }
    if ($Key -eq 'records') { return @($file.records.PSObject.Properties | Where-Object { $_ }).Count }
    return @($file.$Key | Where-Object { $null -ne $_ }).Count
}

# What a record may hold that its reader does not give, as sentences: entries that it left out ($Read is how many it gave), and entries that are
# gone, because the record keeps only the last ones ($Most). Each could name a VM that nobody looks for then.
function Get-DownCheckDropped {
    param([string]$Path, [string]$Key, [int]$Read, [int]$Most)
    if (-not [System.IO.File]::Exists($Path)) { return }
    $there = Get-DownCheckCount -Path $Path -Key $Key
    if ($there -lt 0) { "the entries of $Path could not be counted" }
    if ($there -gt $Read) { "$($there - $Read) of $there entries of $Path do not read as the wizard writes them" }
    if ($Most -gt 0 -and $there -ge $Most) { "$Path keeps the last $Most entries, and it is full: what was before them is not known" }
}

# What of the two records of moves could not be read, as sentences. The record of step 5 keeps its last 400 entries, that of step 16 its last 500.
function Get-DownCheckMoveDoubts {
    param($Files)
    Get-CatchUpDoubts -Own @{ DrainDoubt = ''; File = @{ State = 'ok' }; Moves = $Files.Moves; Across = $Files.Across }
    if ($Files.Moves.State -eq 'ok') { Get-DownCheckDropped -Path "$($Files.Moves.Path)" -Key 'moves' -Read @($Files.Moves.Moves).Count -Most 400 }
    if (-not $Files.Across.Doubt) { Get-DownCheckDropped -Path "$($Files.Across.Path)" -Key 'moves' -Read @($Files.Across.Moves).Count -Most 500 }
}

# Every file, read: @{ Why; Sections; Drains; Moves; Across; Scan; Names; List; Doubts }. Why: why the parameters file cannot be used. List: the
# sections of the list of step 17. Doubts: what of the files that name VMs could not be read, as sentences; MoveDoubts: those of them that are
# about the two records of moves.
function Read-DownCheckFiles {
    $state = Get-ChapterTwoParametersState
    $path = Get-ChapterTwoParametersPath
    $files = @{ Why = ''; Sections = $state.Sections; Drains = (Get-CatchUpDrains); Moves = (Read-MoveRecord); Across = (Read-AcrossRecord)
        Scan = (Read-ScanFile); Names = (Read-DownCheckNames); List = @{}; Doubts = @(); MoveDoubts = @() }
    if ($state.State -eq 'broken') { $files.Why = "the parameters file $path cannot be read ($($state.Why))" }
    if ($state.State -eq 'other') { $files.Why = "the parameters file $path was written by another server ($($state.Why))" }
    $files.MoveDoubts = @(Get-DownCheckMoveDoubts -Files $files)
    $drains = @{ Path = (Get-ChapterTwoDrainRecordPath); Key = 'records'; Read = $files.Drains.All.Count; Most = 0 }
    $files.Doubts = @($files.MoveDoubts) + @("$($files.Drains.Doubt)", "$($files.Names.Why)" | Where-Object { $_ })
    if (-not $files.Drains.Doubt) { $files.Doubts += @(Get-DownCheckDropped @drains) }
    try { $files.List = Read-GuardFile -Kind 'takedown' }
    catch { $files.Doubts += "the list of step 17 cannot be used ($(Get-GuardProblem -Problem $_))" }
    return $files
}

# The cluster that the scan of step 3 is of, or '' when there is no scan, or it is one of this server alone.
function Get-DownCheckScanOf {
    param($Files)
    return (Get-CatchUpShort "$($Files.Scan.Scan.Cluster.name)")
}

# A time of one of the files, as UTC, or $null for a text that is none: 2026-12-20T10:30:00Z, 2026-12-20 11:30 UTC+01:00, 2026-12-20 10:30 UTC,
# or without a zone, which is the time of this server.
function ConvertTo-DownCheckTime {
    param([string]$Text)
    $plain = "$Text".Trim() -replace 'T(\d{2}:\d{2}:\d{2})Z\z', ' $1 +00:00' -replace ' UTC([+-]\d{2}:\d{2})\z', ' $1' -replace ' UTC\z', ' +00:00'
    $forms = [string[]]@('yyyy-MM-dd HH:mm:ss zzz', 'yyyy-MM-dd HH:mm zzz', 'yyyy-MM-dd HH:mm')
    $style = [System.Globalization.DateTimeStyles]'AssumeLocal, AdjustToUniversal'
    $when = [DateTimeOffset]::MinValue
    if (-not [DateTimeOffset]::TryParseExact($plain, $forms, [System.Globalization.CultureInfo]::InvariantCulture, $style, [ref]$when)) { return $null }
    return $when.UtcDateTime
}

# The moves of both records in one form: @{ Step; Id; Name; At; Left; From; FromCluster; To; ToCluster; Test }. Left: the VM left a cluster with
# this move. The record of step 5 names no cluster, only servers. Test: it was the test VM of the wizard, and no VM of the customer.
function Get-DownCheckMoves {
    param($Files)
    foreach ($one in @($Files.Moves.Moves | Where-Object { $_ })) {
        @{ Step = 5; Id = (ConvertTo-MoveId -Id "$($one.id)"); Name = "$($one.vm)"; At = "$($one.at)"; Left = ("$($one.way)" -eq 'to this server')
            From = (Get-CatchUpShort "$($one.from)"); FromCluster = ''; To = (Get-CatchUpShort "$($one.to)"); ToCluster = ''
            Test = ([bool]$one.test -or "$($one.way)" -like 'test *') }
    }
    foreach ($one in @($Files.Across.Moves | Where-Object { $_ })) {
        @{ Step = 16; Id = (ConvertTo-MoveId -Id "$($one.id)"); Name = "$($one.name)"; At = "$($one.startedAt)"; Left = $true
            From = (Get-CatchUpShort "$($one.fromNode)"); FromCluster = (Get-CatchUpShort "$($one.fromCluster)")
            To = (Get-CatchUpShort "$($one.toNode)"); ToCluster = (Get-CatchUpShort "$($one.toCluster)"); Test = $false }
    }
}

# The pauses that step 11 wrote down for a cluster, those that were set aside too: @{ Node; At; Open; Vms } each.
function Get-DownCheckPauses {
    param($Files, [string]$Old)
    foreach ($one in @($Files.Drains.All.Values | Where-Object { ("$($_.Cluster)" -split '/')[0] -eq $Old })) {
        @{ Node = (Get-CatchUpShort "$($one.Node)"); At = "$($one.PausedAt)"; Open = ("$($one.PausedAt)" -and -not "$($one.ResumedAt)"); Vms = @($one.Vms) }
    }
}
