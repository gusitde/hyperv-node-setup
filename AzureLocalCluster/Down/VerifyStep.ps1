# Task 17.9 for real: every thing on the list of step 17 is read once more, the list notes what is gone, and the page says what is gone, what is
# still there and what is left to a person. When every old server is cleared, the pause of step 11 and the list are closed: steps 13 and 14 do
# not count the old cluster any more. The task runs at the end of every run of step 17, and asks nothing.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep17x9 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Entries = @(); Servers = @(); Doubts = @(); Kind = '' }; Again = $true }
    $step.Ready = { param($c, $s) $null = $c, $s; Get-DownVerifyLeftOut }
    $step.Action = { param($c, $s) $null = $c; Write-DownVerifyStep -Step $s }
    $step.Check = { param($c, $s) $null = $c; Test-DownVerifyStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or '': without a list there is nothing to read once more. A list that cannot be read is no reason: the page says it.
function Get-DownVerifyLeftOut {
    try { $list = Read-GuardFile -Kind 'takedown' }
    catch { return '' }
    if (@($list['list'] | Where-Object { $_ }).Count -gt 0) { return '' }
    return 'there is no list yet: task 17.3 writes it'
}

# The work of the task: reads the list and everything on it, notes what is gone, closes the old cluster when its servers are, and writes the page.
# A list that cannot be read, and an end that could not be written, are doubts: the page says them.
function Write-DownVerifyStep {
    param($Step)
    $data = $Step.Data
    $data.Entries = @(); $data.Servers = @(); $data.Doubts = @(); $data.Kind = ''
    $closed = $false
    try {
        $data.Kind = "$((Read-GuardFile -Kind 'takedown')['cluster'].kind)"
        $data.Entries = @(Save-DownVerifyNotes -Entries @(Get-DownVerifyRead -Entries @(Get-DownEntries)))
        $data.Servers = @(Get-DownServers)
        $closed = Close-DownVerifyCluster -Servers $data.Servers
    }
    catch { $data.Doubts = @(Get-GuardProblem -Problem $_) }
    $path = Write-DownVerifyPage -Entries $data.Entries -Servers $data.Servers -Doubts $data.Doubts -Closed $closed
    foreach ($text in @(Get-DownVerifyStand -Entries $data.Entries -Servers $data.Servers -Doubts $data.Doubts -Kind $data.Kind)) {
        Write-ChapterTwoWrapped -Status 'INFO' -Text $text
    }
    Show-ReportPages -Paths @($path)
}

# Closes the record of the pause and the list when every server of the old cluster is cleared, or runs the new cluster. True when both say it.
# With one server that is not, or a list without servers, nothing is written.
function Close-DownVerifyCluster {
    param([object[]]$Servers)
    $all = @($Servers | Where-Object { $_ })
    if ($all.Count -eq 0 -or @($all | Where-Object { -not $_.Gone }).Count -gt 0) { return $false }
    $name = "$((Read-GuardFile -Kind 'takedown')['cluster'].name)"
    if (-not $name) { throw 'the list of step 17 does not name its cluster' }
    $pauses = @(Close-DrainRecordsOf -Cluster $name)
    foreach ($one in $pauses) { Write-ChapterTwoWrapped -Status 'OK' -Text "closed: the pause of step 11 of $one" }
    if (Close-DownList -Cluster $name -By 'task 17.9') { Write-ChapterTwoWrapped -Status 'OK' -Text "noted: the old cluster $name is taken down" }
    return $true
}

# Reads the task back: how many things are gone, what is open, and whether every old server is cleared. A take-down that is not finished has
# gaps; what is left to a person is none.
function Test-DownVerifyStep {
    param($Step)
    $data = $Step.Data
    if ($data.Doubts.Count -gt 0) { return (New-StepCheck -Ok $true -Good "NOT CHECKED: $($data.Doubts -join '; ')" -Gaps) }
    $count = Get-DownVerifyCounts -Entries $data.Entries -Kind $data.Kind
    $text = "gone: $($count.gone) of $($count.all)"
    if ($count.open -gt 0) { $text += "; still there for a task of step 17: $($count.open)" }
    if ($count.unread -gt 0) { $text += "; NOT CHECKED: $($count.unread)" }
    if ($count.lost -gt 0) { $text += "; GONE, AND IT HAD TO STAY: $($count.lost)" }
    $text += "; left to you: $($count.yours)"
    $open = @($data.Servers | Where-Object { -not $_.Gone } | ForEach-Object { "$($_.Name)" })
    $cleared = $data.Servers.Count -gt 0 -and $open.Count -eq 0
    if ($cleared) { $text += '; every old server is cleared' } else { $text += "; not cleared: $($open -join ', ')" }
    return (New-StepCheck -Ok $true -Good $text -Gaps:(-not $cleared -or ($count.open + $count.unread + $count.lost) -gt 0))
}
