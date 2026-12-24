# Task 17.1: the line T-9. The scan of step 3 is the one list that holds every VM of the old cluster, but only when it was made before the
# first VM left it, and only when it holds every server. Each later run of step 3 writes over the scan before it. When the scan does not
# count, a person can write the names of the VMs from before the first move into a file: each name is then looked for as well.

# The moves by which a VM left the old cluster. The record of step 5 names only servers: a move from one counts, unless that is a server of
# the new cluster and no server of the old one ever had its name.
function Get-DownCheckLeftMoves {
    param($Look)
    $old = @(Get-DownCheckOldNames -Look $Look)
    $new = @($Look.New.Servers | ForEach-Object { $_.Name } | Where-Object { $old -notcontains $_ })
    foreach ($move in @(Get-DownCheckMoves -Files $Look.Files | Where-Object { $_.Left -and -not $_.Test })) {
        if ($move.Step -eq 5 -and $new -contains $move.From) { continue }
        if ($move.Step -eq 16 -and @('', $Look.Old.Name) -notcontains $move.FromCluster) { continue }
        $move
    }
}

# Every server that is or was one of the old cluster, as the cluster, step 11 and the list of step 17 name them.
function Get-DownCheckOldNames {
    param($Look)
    $names = @($Look.Old.Base.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    $names += @(Get-DownCheckPauses -Files $Look.Files -Old $Look.Old.Name | ForEach-Object { $_.Node })
    $list = $Look.Files.List
    if ("$($list['cluster'].name)" -eq $Look.Old.Name) { $names += @($list['nodes'] | Where-Object { $_ } | ForEach-Object { "$($_.name)" }) }
    return @($names | Where-Object { $_ } | Sort-Object -Unique)
}

# The first of these moves: @{ At; Text; Odd }. At is $null without a move, or when the time of one cannot be read: Odd then names that one.
function Get-DownCheckFirstMove {
    param([object[]]$Moves)
    $first = @{ At = $null; Text = 'no record names a move'; Odd = '' }
    foreach ($move in @($Moves | Where-Object { $_ })) {
        $at = ConvertTo-DownCheckTime -Text $move.At
        if (-not $at) { return @{ At = $null; Text = ''; Odd = "when the move of $($move.Name) by step $($move.Step) began cannot be read ('$($move.At)')" } }
        if ($first.At -and $at -ge $first.At) { continue }
        $first.At = $at
        $first.Text = "the first move began on $($at.ToString('yyyy-MM-dd HH:mm')) UTC ($($move.Name), step $($move.Step))"
    }
    return $first
}

# What speaks against the scan, as sentences: @{ Wrong; Open; Said }. Said: its date and its servers, in words.
function Get-DownCheckScanFaults {
    param($Look, [object[]]$Moves)
    $scan = $Look.Files.Scan; $old = $Look.Old.Name
    $say = @{ Wrong = @(); Open = @(); Said = '' }
    if (-not [System.IO.File]::Exists("$($scan.File)")) { $say.Wrong += "there is no scan of $old from step 3"; return $say }
    if ($scan.Error) { $say.Open += "the scan $($scan.File) cannot be read"; return $say }
    $of = Get-DownCheckScanOf -Files $Look.Files
    if ($of -ne $old) { $say.Wrong += "the scan of $($scan.Meta.scannedAt) is no scan of $old (it names the cluster '$of')"; return $say }
    $held = @($scan.Scan.Nodes | Where-Object { $_ -and $_.scanned } | ForEach-Object { Get-CatchUpShort "$($_.name)" })
    $say.Said = "the scan of $($scan.Meta.scannedAt) holds the VMs of $($held -join ', ')"
    $first = Get-DownCheckFirstMove -Moves $Moves
    $made = ConvertTo-DownCheckTime -Text "$($scan.Meta.scannedAt)"
    if (-not $made) { $say.Open += "when the scan was made cannot be read ('$($scan.Meta.scannedAt)')" }
    if ($first.Odd) { $say.Open += $first.Odd }
    if ($made -and $first.At -and $made.AddMinutes(1) -gt $first.At) { $say.Wrong += "$($say.Said), and it is not older than the first move: $($first.Text)" }
    $must = @(Get-DownCheckOldNames -Look $Look) + @($Moves | ForEach-Object { $_.From } | Where-Object { $_ -and $_ -ne $Look.Here.Name })
    $gone = @($must | Sort-Object -Unique | Where-Object { $held -notcontains $_ })
    if ($gone.Count -gt 0) { $say.Wrong += "$($say.Said), and not those of $($gone -join ', ')" }
    $say.Said += "; $($first.Text)"
    return $say
}

# What speaks against the file of earlier names, or '': it must hold the name of every VM that a record says left the old cluster.
function Get-DownCheckNamesFault {
    param($Look, [object[]]$Moves)
    $names = $Look.Files.Names
    if (-not $names.There) { return 'none' }
    if ($names.Why) { return $names.Why }
    $gone = @($Moves | Where-Object { $_.Name -and $names.Names -notcontains $_.Name } | ForEach-Object { $_.Name } | Sort-Object -Unique)
    if ($gone.Count -eq 0) { return '' }
    return "$($names.Path) does not name every VM that left $($Look.Old.Name): $($gone -join ', ')"
}

# T-9.
function Get-DownCheckScanLine {
    param($Look)
    $files = $Look.Files; $path = $files.Names.Path
    $moves = @(Get-DownCheckLeftMoves -Look $Look)
    $scan = Get-DownCheckScanFaults -Look $Look -Moves $moves
    $open = @($scan.Open) + @($files.MoveDoubts)
    if ($Look.Old.Why) { $open += "$($Look.Old.Name) could not be read, so its servers are not known ($($Look.Old.Why))" }
    if ($scan.Wrong.Count + $open.Count -eq 0) { return (Get-DownCheckLine -Id 'T-9' -Good $scan.Said) }
    $names = Get-DownCheckNamesFault -Look $Look -Moves $moves
    $why = (@($scan.Wrong) + $open) -join '; '
    if (-not $names -and -not $Look.Old.Why) {
        $said = "$path names $($files.Names.Names.Count) VM(s) from before the first move. That these are all is the word of a person"
        return (Get-DownCheckLine -Id 'T-9' -Good "$said. The scan does not count: $why")
    }
    if ($names -ne 'none') { $scan.Wrong += $names }
    $do = "A scan that is made after a move does not help. Write the names of all VMs that $($Look.Old.Name) had before the first move into $path, one " +
        'name in each line (a list of the backup from before that day has them), and choose this step again: each of them is then looked for.'
    if ($moves.Count -eq 0) { $do = "Choose step 3: it scans $($Look.Old.Name). Then choose this step again." }
    return (Get-DownCheckLine -Id 'T-9' -Wrong $scan.Wrong -Open $open -Do $do)
}
