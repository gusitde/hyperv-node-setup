# How long the moves of step 16 take, told from its own earlier moves. A VM is off while its files are copied and read back. How fast
# that goes depends on the network and on the disks of both sides, so nobody can say it before a VM was moved on this way. The record
# of the moves (Across/Record.ps1) keeps for each VM how much was copied and in which time. From the first such move on, the scan, its
# page and the marking say what the next ones take. It is an estimate, and the words say "about".

# A move is a measure when it copied at least this much: in a smaller one the opening and closing of its files weighs too much.
$script:AcrossPaceFrom = [int64]1GB

# What the newest moves from the one cluster to the other came to, five at the most: @{ Count; Rate; Rest }, or $null without one.
# Rate: the bytes a second, with the copy and its read back together. Rest: the seconds for which one VM was away beside them (its
# shut-down, its registration and its start).
function Get-AcrossPace {
    param($Scan)
    $sum = @{ Count = 0; Bytes = [double]0; Copy = [double]0; Rest = [double]0 }
    $all = @((Read-AcrossRecord).Moves | Where-Object { "$($_.fromCluster)" -eq "$($Scan.From.Name)" -and "$($_.toCluster)" -eq "$($Scan.To.Name)" })
    foreach ($one in @($all | Where-Object { $_.bytes -ge $script:AcrossPaceFrom -and $_.copySeconds -gt 0 } | Select-Object -Last 5)) {
        $sum.Count++
        $sum.Bytes += $one.bytes
        $sum.Copy += $one.copySeconds
        $sum.Rest += [math]::Max(0, $one.seconds - $one.copySeconds)
    }
    if ($sum.Count -eq 0) { return $null }
    return @{ Count = $sum.Count; Rate = $sum.Bytes / $sum.Copy; Rest = $sum.Rest / $sum.Count }
}

# For how many seconds a VM with this much on disk is away at this pace.
function Get-AcrossTimeOf {
    param($Pace, $GB)
    return ([double]$GB * 1GB / $Pace.Rate + $Pace.Rest)
}

# A time that is an estimate, as words.
function Get-AcrossAbout {
    param([double]$Seconds)
    $text = Format-LongTime -Seconds $Seconds
    if ($text -like 'less*') { return $text }
    return "about $text"
}

# The time of the move of one VM for the page, or that nothing was measured on this way yet.
function Get-AcrossTimeText {
    param($Pace, $GB)
    if ($null -eq $GB) { return 'not known: its size could not be read' }
    if (-not $Pace) { return 'not known yet' }
    return (Get-AcrossAbout -Seconds (Get-AcrossTimeOf -Pace $Pace -GB $GB))
}

# What is said about the time of these VMs, as sentences ($Word: 'can move' or 'are marked'). Without a measure: how to get one. A VM whose
# size could not be read is in no sum: it is named, for it takes its time too.
function Get-AcrossPaceSaid {
    param($Scan, [object[]]$Rows, [string]$Word)
    $list = @($Rows | Where-Object { $_ -and $null -ne $_.usedGB } | ForEach-Object { @{ Name = "$($_.name)"; GB = [double]$_.usedGB } })
    $blind = "$(Get-CatchUpUnsized -Rows $Rows)"
    if ($blind) { $blind = "$($blind.Substring(0, 1).ToUpperInvariant())$($blind.Substring(1)): the time of that move is not told." }
    if ($list.Count -eq 0) { return @($blind | Where-Object { $_ }) }
    $way = "from $($Scan.From.Name) to $($Scan.To.Name)"
    $pace = Get-AcrossPace -Scan $Scan
    if (-not $pace) {
        return @("How long a move $way takes is not known yet: this step has moved no VM of 1 GB or more on that way.",
            'Move one small VM first, then choose this step again: it says the time for every VM then.')
    }
    $long = @($list | Sort-Object { $_.GB } -Descending)[0]
    $size = [double]0
    $time = [double]0
    foreach ($one in $list) { $size += $one.GB; $time += Get-AcrossTimeOf -Pace $pace -GB $one.GB }
    return @("The $($list.Count) VM(s) that $Word have $(Format-GB $size) on disk. One after the other, their moves take $(Get-AcrossAbout -Seconds $time).",
        "Each VM is off during its own move only. The longest: $($long.Name) with $(Format-GB $long.GB), $(Get-AcrossTimeText -Pace $pace -GB $long.GB).",
        "Told from the last $($pace.Count) move(s) $way`: $(Format-Number ($pace.Rate / 1MB)) MB/s for the copy and its read back together.",
        $blind | Where-Object { $_ })
}

# Writes these sentences.
function Write-AcrossPace {
    param($Scan, [object[]]$Rows, [string]$Word)
    foreach ($line in @(Get-AcrossPaceSaid -Scan $Scan -Rows $Rows -Word $Word)) { Write-Line 'INFO' $line }
}
