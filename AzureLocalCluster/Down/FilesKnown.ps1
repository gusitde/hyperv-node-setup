# Which old files a record of a move explains, for task 17.2. A VM that was moved by copy leaves its disk files where it was, and two records
# name them: the one of step 5 (HyperV-Node.moves.json, kept) and the one of step 16 (HyperV-Node.cluster-moves.json, kept and disks). A file is
# explained by its path alone, and only while nobody wrote to it after its move: one that was written later is in use, or was, and stands
# among the files that nobody explains. A record that cannot be read explains nothing, and the page says so.

# Until how many minutes after the time of its move an old file counts as untouched since. A record gives a time shortly before the VM was shut down
# for its move, or a later one, and the disks of a VM are written to until it is off. A later date says that something used the file since.
$script:DownFileMoveMinutes = 60

# A time that a record, the list or a server gives, as a date in UTC; $null when the text is none. The record of step 5 writes its times with
# the zone of this server, an older one without: those are taken as the time of this server.
function ConvertTo-DownFileTime {
    param([string]$Text)
    $when = [DateTime]::MinValue
    $forms = [string[]]@('yyyy-MM-dd HH:mm', 'yyyy-MM-dd HH:mm:ss', 'yyyy-MM-dd HH:mm \U\T\Czzz', 'yyyy-MM-ddTHH:mm:ssK')
    $style = [System.Globalization.DateTimeStyles]'AssumeLocal, AdjustToUniversal'
    if (-not [DateTime]::TryParseExact($Text, $forms, [System.Globalization.CultureInfo]::InvariantCulture, $style, [ref]$when)) { return $null }
    return $when
}

# The short names under which servers of the old cluster stand in the records: those of the cluster now, and those that left it: the list of
# step 17, the record of step 11, the proof of step 5 and the parameters file each name some.
function Get-DownFileOldNames {
    param($Ctx, $Proof)
    $down = Get-DownRun -Ctx $Ctx
    $cluster = "$($down.Name)"
    $names = @($down.Nodes | ForEach-Object { "$($_.Name)" })
    $list = Read-GuardFile -Kind 'takedown'
    if ("$($list['cluster'].name)" -eq $cluster) { $names += @($list['nodes'] | ForEach-Object { "$($_.name)" }) }
    $names += @(Read-DrainRecordsOf -Cluster $cluster | ForEach-Object { "$($_.Node)" })
    if (("$($Proof.cluster)" -split '\.')[0] -eq $cluster) { $names += "$($Proof.node)" }
    $noted = (Read-ChapterTwoParameters).oldCluster
    if ("$($noted.name)" -eq $cluster) { $names += "$($noted.node)" }
    return @($names | Where-Object { $_ } | ForEach-Object { ($_ -split '\.')[0] } | Sort-Object -Unique)
}

# One file that a record names: Path; Server, the short name of the server on whose drive it lies, or '' for a file of a shared volume, which
# every server of the cluster names the same; Vm; At, the time of the move as the record writes it; Until, the last date with which the file
# counts as untouched since, or $null when the record gives no time: then it explains nothing.
function Get-DownFileNamed {
    param([string]$Path, [string]$Server, [string]$Vm, [string]$At)
    if ($Path -match '\A[A-Za-z]:\\ClusterStorage\\') { $Server = '' }
    $until = ConvertTo-DownFileTime -Text $At
    if ($until) { $until = $until.AddMinutes($script:DownFileMoveMinutes) }
    return @{ Path = $Path; Server = $Server; Vm = $Vm; At = $At; Until = $until }
}

# The files that the record of step 5 names: those that a move from the old cluster to this server left there and that were not removed since.
# A move from a server that nobody names as one of the old cluster explains nothing: its files lie elsewhere.
function Get-DownFileFromMoves {
    param($Ctx, $Out)
    $record = Read-MoveRecord
    if ($record.State -eq 'broken') { $Out.Doubts += "the record of step 5 cannot be read ($($record.Why)), so it explains no file"; return }
    if ($record.State -eq 'other') { $Out.Doubts += "the record of step 5 is that of $($record.Computer), so it explains no file"; return }
    $old = @(Get-DownFileOldNames -Ctx $Ctx -Proof $record.Proof)
    $strange = @()
    foreach ($entry in @(Get-MoveKeptEntries -Record $record | Where-Object { @('to this server', 'test back') -contains "$($_.way)" })) {
        $from = ("$($entry.from)" -split '\.')[0]
        if ($old -notcontains $from) { $strange += $from; continue }
        $Out.Files += @($entry.kept | Where-Object { $_ } | ForEach-Object { Get-DownFileNamed -Path $_ -Server $from -Vm "$($entry.vm)" -At "$($entry.at)" })
    }
    if ($strange.Count -eq 0) { return }
    $who = @($strange | Sort-Object -Unique) -join ', '
    $Out.Doubts += "the record of step 5 names old files of $who, which nothing names as a server of this cluster: they explain no file here"
}

# The files that the record of step 16 names: what a move from the old cluster left there, and every disk of a VM that did reach the new one.
# A move that did not happen explains nothing: the VM still uses its files.
function Get-DownFileFromAcross {
    param($Ctx, $Out)
    $record = Read-AcrossRecord
    if ("$($record.Doubt)") { $Out.Doubts += "the record of step 16 explains no file: $($record.Doubt)"; return }
    foreach ($entry in @($record.Moves | Where-Object { "$($_.fromCluster)" -eq "$((Get-DownRun -Ctx $Ctx).Name)" })) {
        $paths = @($entry.kept)
        if ("$($entry.result)" -match '\A(moved by copy|cut off once it was moved)') { $paths += @($entry.disks) }
        $with = @{ Server = ("$($entry.fromNode)" -split '\.')[0]; Vm = "$($entry.name)"; At = "$($entry.startedAt)" }
        $Out.Files += @($paths | Where-Object { $_ } | Sort-Object -Unique | ForEach-Object { Get-DownFileNamed -Path $_ @with })
    }
}

# Every file that a record names: @{ Files; Doubts }. Doubts: why a record explains nothing, each as a sentence. It throws nothing.
function Get-DownFileKnown {
    param($Ctx)
    $out = @{ Files = @(); Doubts = @() }
    try { Get-DownFileFromMoves -Ctx $Ctx -Out $out }
    catch { $out.Doubts += "the record of step 5 explains no file: $(Get-GuardProblem -Problem $_)" }
    try { Get-DownFileFromAcross -Ctx $Ctx -Out $out }
    catch { $out.Doubts += "the record of step 16 explains no file: $(Get-GuardProblem -Problem $_)" }
    return $out
}

# Those of them that lie in one place: @{ Short; File } each. Short: the path below the start of the place, as the walk names it. A file on a drive
# is that of the server which the record names, and of no other: another server can have a drive with the same letter.
function Get-DownFileKnownIn {
    param($Place, $Known)
    foreach ($file in @($Known.Files | Where-Object { $_ })) {
        if (-not "$($file.Path)".StartsWith($Place.Prefix, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        if ($file.Server -and $file.Server -ne $Place.On) { continue }
        @{ Short = "$($file.Path)".Substring($Place.Prefix.Length); File = $file }
    }
}

# What the walk found of them, in two lists: @{ Kept; Late }. Kept: files that lie as their move left them. Late: files that a record names, but
# that were written to later, or that have no date, or whose move has none. Each: Path, Bytes, Written, Vm, At.
function Get-DownFileSorted {
    param($Place, $Mine, $Found)
    $out = @{ Kept = @(); Late = @() }
    foreach ($one in @($Found | Where-Object { $_ })) {
        $named = @($Mine | Where-Object { $_.Short -eq "$($one.Path)" } | ForEach-Object { $_.File } | Sort-Object { $_.Until } -Descending)[0]
        $row = @{ Path = "$($Place.Prefix)$($one.Path)"; Bytes = [long]$one.Bytes; Written = "$($one.Written)"; Vm = $named.Vm; At = $named.At }
        $when = ConvertTo-DownFileTime -Text $row.Written
        if ($named.Until -and $when -and $when -le $named.Until) { $out.Kept += $row } else { $out.Late += $row }
    }
    return $out
}
