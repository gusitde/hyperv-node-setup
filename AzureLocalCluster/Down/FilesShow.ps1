# What task 17.2 shows of the files that are still stored on the old servers. What somebody may miss stands first: the cluster disks that are no
# shared volume, and the files that no record of a move explains. Then the old files that moves kept, every volume with its sums, the file
# shares, the keys of encrypted volumes, and what was not read or not looked at. A name of a file is a name that somebody gave: it is
# shown, and never run.

# How many of the old files that moves kept are listed one by one.
$script:DownFileKeptRows = 100

# Numbers of files with their size, as a person reads them: 1,204 files, 3.4 GB.
function Get-DownFileCount {
    param([long]$Files, [long]$Bytes)
    $word = 'files'
    if ($Files -eq 1) { $word = 'file' }
    return "$(Format-Number $Files) $word, $(Format-MoveFileSize -Bytes $Bytes)"
}

# A time that a server gave (UTC), without its seconds, or 'no date'.
function Get-DownFileWhen {
    param([string]$Text)
    $when = ConvertTo-DownFileTime -Text $Text
    if (-not $when) { return 'no date' }
    return $when.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
}

# The sums of one place: Files and Bytes, what no record explains (with the files that a record names but that were written later); Kept and
# KeptBytes, the old files that moves kept; Own and OwnBytes, what belongs to Windows, to programs and to the system. All 0 when it was not read.
function Get-DownFilePlaceSums {
    param($One)
    $out = @{ Files = [long]0; Bytes = [long]0; Kept = [long]0; KeptBytes = [long]0; Own = [long]0; OwnBytes = [long]0 }
    if (-not $One.Seen) { return $out }
    $out.Files = [long]$One.Seen.Files + @($One.Late).Count
    $out.Bytes = [long]$One.Seen.Bytes
    $out.Kept = [long]@($One.Kept).Count
    $out.Own = [long]$One.Seen.Own.Files
    $out.OwnBytes = [long]$One.Seen.Own.Bytes
    foreach ($file in @($One.Late)) { $out.Bytes += $file.Bytes }
    foreach ($file in @($One.Kept)) { $out.KeptBytes += $file.Bytes }
    return $out
}

# The same sums over every place, and three numbers: Read, the volumes that were read; Servers, the servers that were read; Disks, the cluster
# disks that are no shared volume and do not belong to the cluster itself.
function Get-DownFileSums {
    param($Found)
    $all = Get-DownFilePlaceSums -One $null
    foreach ($one in @($Found.Places | Where-Object { $_ })) {
        $sums = Get-DownFilePlaceSums -One $one
        foreach ($key in @($sums.Keys)) { $all[$key] += $sums[$key] }
    }
    $all.Read = @($Found.Places | Where-Object { $_.Seen }).Count
    $all.Servers = @($Found.Map.Nodes).Count
    $disks = @($Found.Places | Where-Object { $_.Place.Kind -eq 'disk' -and -not $_.Place.System })
    $all.Disks = @($disks | ForEach-Object { $_.Place.Name } | Sort-Object -Unique).Count
    return $all
}

# One file as a row of a table.
function Get-DownFileRow {
    param($File, [string]$On, [string]$Before = '')
    return [pscustomobject]@{ Size = (Format-MoveFileSize -Bytes $File.Bytes); 'Written (UTC)' = (Get-DownFileWhen -Text $File.Written); On = $On
        File = "$Before$($File.Path)" }
}

# The rows of the files that nobody explains: first those that a record names but that were written after their move, then the biggest and
# the newest of every place, in the order of the places. A big file in a folder of a program is listed with that word.
function Get-DownFileStrangeRows {
    param($Found)
    foreach ($one in $Found.Places) { foreach ($file in $one.Late) { Get-DownFileRow -File $file -On $one.Place.On } }
    foreach ($one in $Found.Places) {
        foreach ($file in @($one.Seen.List | Where-Object { $_ })) {
            $on = $one.Place.On
            if ($file.Own) { $on = "$on, a program" }
            Get-DownFileRow -File $file -On $on -Before $one.Place.Prefix
        }
    }
}

# One folder at the top of a place as a row of a table: how many files lie in it and below it, their size, and the date of the newest.
function Get-DownFileFolderRow {
    param($Folder, [string]$Prefix)
    $name = "$Prefix$($Folder.Name)"
    if (-not "$($Folder.Name)") { $name = "$Prefix itself, in no folder" }
    return [pscustomobject]@{ Files = (Format-Number $Folder.Files); Size = (Format-MoveFileSize -Bytes $Folder.Bytes)
        'Newest (UTC)' = (Get-DownFileWhen -Text $Folder.Newest); Folder = $name }
}

# For a place that holds more files than its list: how many are listed, and the folders at its top with what is in them.
function Show-DownFileRest {
    param($One)
    $listed = @($One.Seen.List | Where-Object { $_ -and -not $_.Own }).Count
    if ([long]$One.Seen.Files -le $listed) { return }
    $said = "$($One.Name): $listed of $(Format-Number $One.Seen.Files) files are listed above, the biggest and the newest. All that were read, by folder:"
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
    Write-Table @($One.Seen.Folders | Where-Object { $_ } | ForEach-Object { Get-DownFileFolderRow -Folder $_ -Prefix $One.Place.Prefix })
    $more = $One.Seen.More
    if ([long]$more.Folders -gt 0) { Write-Line '' "and $($more.Folders) more folders with $(Get-DownFileCount -Files $more.Files -Bytes $more.Bytes)." }
}

# The cluster disks that are no shared volume, and the files that a record names but that something wrote to after their move, each in words.
function Show-DownFileStrangeWords {
    param($Found)
    foreach ($one in @($Found.Places | Where-Object { $_.Place.Kind -eq 'disk' -and -not $_.Place.System })) {
        $holds = 'It was not read'; $least = ''
        if ($one.Hole) { $least = 'at least ' }
        $sums = Get-DownFilePlaceSums -One $one
        $count = Get-DownFileCount -Files ($sums.Files + $sums.Kept) -Bytes ($sums.Bytes + $sums.KeptBytes)
        if ($one.Seen) { $holds = "It holds $least$count, read on $($one.Through)" }
        $said = "$($one.Place.Name) is a cluster disk and no shared volume: a list of the shared volumes does not show it. $holds."
        Write-ChapterTwoWrapped -Status 'WARN' -Text $said
    }
    foreach ($file in @($Found.Places | ForEach-Object { $_.Late } | Where-Object { $_ })) {
        $said = "$($file.Path) was left behind by the move of $($file.Vm) ($($file.At)), but was written to since: something may have used it."
        Write-ChapterTwoWrapped -Status 'WARN' -Text $said
    }
}

# What nobody explains: the cluster disks that are no shared volume, and the files.
function Show-DownFileStrange {
    param($Found)
    Write-Section -Title 'WHAT NO RECORD OF A MOVE EXPLAINS'
    Show-DownFileStrangeWords -Found $Found
    $rows = @(Get-DownFileStrangeRows -Found $Found)
    if ($rows.Count -gt 0) { Write-Table $rows } else { Write-Line 'INFO' 'In what was read there is no such file.' }
    foreach ($one in @($Found.Places | Where-Object { $_.Seen })) { Show-DownFileRest -One $one }
}

# The old files that moves kept, the biggest first, each with its VM and the time of the move.
function Show-DownFileKept {
    param($Found)
    $kept = @($Found.Places | ForEach-Object { $_.Kept } | Where-Object { $_ } | Sort-Object { $_.Bytes } -Descending)
    Write-Section -Title 'OLD FILES THAT MOVES KEPT'
    if ($kept.Count -eq 0) { Write-Line 'INFO' 'In what was read there is no such file.'; return }
    $said = 'A move left each of them behind: the disk of a VM as it was when the VM was moved. By their dates nothing wrote to them later than ' +
        "$script:DownFileMoveMinutes minutes after that."
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
    Write-Table @($kept | Select-Object -First $script:DownFileKeptRows | ForEach-Object {
            [pscustomobject]@{ Size = (Format-MoveFileSize -Bytes $_.Bytes); VM = $_.Vm; Moved = "$($_.At)"; File = $_.Path }
        })
    if ($kept.Count -gt $script:DownFileKeptRows) { Write-Line '' "and $($kept.Count - $script:DownFileKeptRows) more, smaller ones." }
}

# One volume as a row of a table: its sums, and whether it was read to its end (Hole: why not).
function Get-DownFileVolumeRow {
    param($One)
    $sums = Get-DownFilePlaceSums -One $One
    $row = [ordered]@{ Volume = $One.Name; 'Not explained' = ''; 'Kept by moves' = ''; 'Windows and programs' = ''; Read = 'NOT CHECKED' }
    if ($One.Place.System -and -not $One.Seen) { $row.Read = 'not looked at' }
    if ($One.Seen) {
        $row['Not explained'] = Get-DownFileCount -Files $sums.Files -Bytes $sums.Bytes
        $row['Kept by moves'] = Get-DownFileCount -Files $sums.Kept -Bytes $sums.KeptBytes
        $row['Windows and programs'] = Get-DownFileCount -Files $sums.Own -Bytes $sums.OwnBytes
        if (-not $One.Hole) { $row.Read = 'to its end' }
        if (-not $One.Hole -and [int]$One.Seen.ShutCount -gt 0) { $row.Read = "but for $($One.Seen.ShutCount) closed folder(s) of Windows" }
    }
    return [pscustomobject]$row
}

# Every volume with its sums, and which folders count as those of Windows and of programs: what somebody keeps there is in a sum, and in no list.
function Show-DownFileVolumes {
    param($Found)
    if (@($Found.Places).Count -eq 0) { return }
    Write-Section -Title 'EVERY VOLUME'
    Write-Table @($Found.Places | ForEach-Object { Get-DownFileVolumeRow -One $_ })
    $read = @($Found.Places | Where-Object { $_.Seen -and -not $_.Place.System })
    $names = @($read | Where-Object { -not $_.Place.Whole } | ForEach-Object { $_.Seen.Own.Names })
    $names += @($read | Where-Object { $_.Place.Whole } | ForEach-Object { "all of $($_.Name)" })
    $names = @($names | Where-Object { $_ } | Sort-Object -Unique)
    if ($names.Count -eq 0) { return }
    $said = "Of Windows and of programs are these folders: $($names -join '; '). What somebody keeps in them is in the sums alone, but for virtual disks " +
        'and the biggest files of more than 1 GB, which are listed.'
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
}

# The file shares, but for those that Windows makes. One that every server names the same is one row.
function Show-DownFileShares {
    param($Found)
    if (@($Found.Map.Nodes).Count -eq 0) { return }
    $rows = [ordered]@{}
    foreach ($node in @($Found.Map.Nodes)) {
        foreach ($share in @($node.Seen.Shares | Where-Object { $_ })) {
            $key = "$($share.Name)|$($share.Path)"
            if ($rows.Contains($key)) { $rows[$key].On += ", $($node.Name)" }
            else { $rows[$key] = [pscustomobject]@{ Share = $share.Name; On = $node.Name; Folder = $share.Path } }
        }
    }
    Write-Section -Title 'FILE SHARES'
    if ($rows.Count -eq 0) { Write-Line 'INFO' 'The servers that were read share no folder, but for the shares that Windows makes.'; return }
    Write-ChapterTwoWrapped -Status 'INFO' -Text 'Other computers can use these folders. Task 17.1 reads who has a file open there now.'
    Write-Table @($rows.Values)
}

# The name of an encrypted volume, from the path that Windows gives it.
function Get-DownFileLockName {
    param($Map, $Node, [string]$Id)
    $volume = @($Node.Seen.Volumes | Where-Object { $_ -and "$($_.Path)" -eq $Id })[0]
    if ($volume) { return "$(Get-DownFileVolumeName -Volume $volume) of $($Node.Name)" }
    $shared = @($Map.Cluster.Shared | ForEach-Object { $_.Paths } | Where-Object { $_ -and "$($_.Volume)" -eq $Id })[0]
    if ($shared) { return "$($shared.Path)" }
    return "$Id of $($Node.Name)"
}

# How the keys of the encrypted volumes are kept, for whoever may still want old data. The wizard never reads one, and shows none.
function Show-DownFileKeys {
    param($Found)
    $names = @()
    foreach ($node in @($Found.Map.Nodes)) {
        foreach ($id in @($node.Seen.Locks | Where-Object { $_ })) { $names += Get-DownFileLockName -Map $Found.Map -Node $node -Id $id }
        if (-not $node.Seen.LocksWhy) { continue }
        $said = "$($node.Name): whether its volumes are encrypted could not be read ($("$($node.Seen.LocksWhy)".Trim().TrimEnd('.')))."
        Write-ChapterTwoWrapped -Status 'WARN' -Text $said
    }
    if ($names.Count -eq 0) { return }
    Write-Section -Title 'ENCRYPTED VOLUMES'
    $said = "Encrypted with BitLocker: $(Get-FirewallFew -Items @($names | Sort-Object -Unique) -Show 12). A drive of them can be read outside of its " +
        'server only with the recovery key of its volume. Whoever may still want old data keeps these keys in a safe place before the servers are ' +
        'erased. They are read at the server itself: this wizard never reads a key, and never writes one down. For each volume:'
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
    Write-Line '' "    (Get-BitLockerVolume -MountPoint 'C:').KeyProtector"
    if ($Found.Map.Kind -eq 'azure') { Write-Line '' 'or, on one server for the whole cluster:'; Write-Line '' '    Get-AsRecoveryKeyInfo' }
}

# What was not read, and what was not looked at on purpose, each in a sentence.
function Show-DownFileGaps {
    param($Found)
    if ($Found.Unread.Count -gt 0) {
        Write-Section -Title 'WHAT WAS NOT READ'
        foreach ($one in $Found.Unread) { Write-ChapterTwoWrapped -Status 'WARN' -Text "NOT CHECKED: $("$one".TrimEnd('.'))." }
    }
    if ($Found.Out.Count + $Found.Doubts.Count -eq 0) { return }
    Write-Section -Title 'WHAT WAS NOT LOOKED AT'
    foreach ($one in $Found.Out) { Write-ChapterTwoWrapped -Status 'INFO' -Text "$("$one".TrimEnd('.'))." }
    foreach ($one in $Found.Doubts) { Write-ChapterTwoWrapped -Status 'WARN' -Text "Mind: $("$one".TrimEnd('.'))." }
}

# Everything that task 17.2 shows, in its order.
function Show-DownFiles {
    param($Found)
    Show-DownFileStrange -Found $Found
    Show-DownFileKept -Found $Found
    Show-DownFileVolumes -Found $Found
    Show-DownFileShares -Found $Found
    Show-DownFileKeys -Found $Found
    Show-DownFileGaps -Found $Found
}
