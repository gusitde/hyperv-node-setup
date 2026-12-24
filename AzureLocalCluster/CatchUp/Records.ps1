# Task CU.1: what this wizard wrote itself, read from the files next to the script: the settings, the record of step 11 (which servers
# were taken out of the old cluster), the list of step 17, the parameters of the new cluster, the marks of the steps, and the records of
# the VMs that were moved. No server is asked. A file that cannot be read is named in Doubts, and nothing that it could hold is taken
# for empty.

# The files that can be in doubt, by the names that this part gives them.
$script:CatchUpFiles = @('drain', 'step17', 'parameters', 'step5', 'step16', 'marks')

# The record of step 11, as @{ All; Doubt }.
function Get-CatchUpDrains {
    try { $doubt = Get-ChapterTwoDrainFileDoubt } catch { $doubt = Get-CatchUpWhy -Problem $_ }
    if ($doubt) { return @{ All = @{}; Doubt = $doubt } }
    return @{ All = (Read-ChapterTwoDrainRecords); Doubt = '' }
}

# The servers that step 11 took out of a cluster and did not give back: every record of a pause that is open, the latest first. A cluster
# that is noted as taken down has none.
function Get-CatchUpPauses {
    param($Drains)
    $open = @($Drains.All.Values | Where-Object { Test-DrainRecordOpen -Record $_ })
    return @($open | Sort-Object { "$($_.PausedAt)" } -Descending)
}

# The cluster that a record of step 11 belongs to. A record that was set aside carries its server after a slash.
function Get-CatchUpDrainCluster {
    param($Record)
    return (Get-CatchUpShort ("$($Record.Cluster)" -split '/')[0])
}

# What the list of step 17 says of the old cluster: @{ Name; Nodes; Doubt }. Name: the cluster of the list, '' when there is no list or it
# notes that this cluster is taken down. Nodes: the names of its servers. Doubt: why the list could not be read, or ''.
function Get-CatchUpListed {
    try { $list = Read-GuardFile -Kind 'takedown' }
    catch { return @{ Name = ''; Nodes = @(); Doubt = (Get-CatchUpWhy -Problem $_) } }
    if (Test-GuardListEnded -Section $list['cluster']) { return @{ Name = ''; Nodes = @(); Doubt = '' } }
    $nodes = @($list['nodes'] | Where-Object { $_ } | ForEach-Object { "$($_.name)" })
    return @{ Name = (Get-CatchUpShort "$($list['cluster'].name)"); Nodes = $nodes; Doubt = '' }
}

# Every cluster that the files know as an old one: @{ Name; Sure; From; Node }, the likeliest first, each once. A server that is still
# out of its cluster (step 11), the note of the parameters and the list of step 17 name it for sure. A pause that was ended, a move of
# step 16 and the settings (they name the cluster of the steps 2 to 5) make it likely. The cluster that is noted as formed is never an
# old one, and a record that was closed as taken down names none. Node: a server of it, when the file names one.
function Get-CatchUpOldNames {
    param($Own, $Cfg)
    $step11 = { param($r, [bool]$sure) @{ Name = (Get-CatchUpDrainCluster -Record $r); Sure = $sure; From = 'the record of step 11'; Node = "$($r.Node)" } }
    $was = $Own.Sections.oldCluster
    $ended = @($Own.Drains.All.Values | Where-Object { $_ -and -not "$($_.TakenDownAt)" } | Sort-Object { "$($_.RecordedAt)" } -Descending)
    $all = @($Own.Pauses | Where-Object { $_ } | ForEach-Object { & $step11 $_ $true })
    $all += @{ Name = "$($was.name)"; Sure = $true; From = 'the parameters file'; Node = "$($was.node)" }
    $all += @{ Name = $Own.Listed.Name; Sure = $true; From = 'the list of step 17'; Node = "$(@($Own.Listed.Nodes)[0])" }
    $all += @($ended | ForEach-Object { & $step11 $_ $false })
    $all += @($Own.Across.Moves | Where-Object { $_ } |
            ForEach-Object { @{ Name = "$($_.fromCluster)"; Sure = $false; From = 'the record of step 16'; Node = "$($_.fromNode)" } })
    $all += @{ Name = "$($Cfg.ClusterName)"; Sure = $false; From = 'the settings'; Node = '' }
    $seen = @('', (Get-CatchUpShort "$($Own.Sections.formed.cluster)"))
    foreach ($one in $all) {
        $one.Name = Get-CatchUpShort $one.Name
        if ($seen -contains $one.Name) { continue }
        $seen += $one.Name
        $one
    }
}

# The likeliest old cluster of that list that is not the new one ($New), or an entry without a name.
function Select-CatchUpOld {
    param([object[]]$Names, [string]$New)
    $first = @($Names | Where-Object { $_ -and $_.Name -ne $New })[0]
    if ($first) { return $first }
    return @{ Name = ''; Sure = $false; From = ''; Node = '' }
}

# Why one of the files cannot be used, as a sentence without its full stop, or ''. $File: one of $script:CatchUpFiles.
function Get-CatchUpDoubt {
    param($Own, [string]$File)
    $path = Get-ChapterTwoParametersPath
    $moves = $Own.Moves
    if ($File -eq 'drain') { return "$($Own.Drains.Doubt)" }
    if ($File -eq 'step17') { return "$($Own.Listed.Doubt)" }
    if ($File -eq 'step16') { return "$($Own.Across.Doubt)" }
    if ($File -eq 'marks') { return "$($Own.PhasesDoubt)" }
    $known = @{ State = $Own.File.State; What = "the parameters file $path"; Why = "$($Own.File.Why)"; By = "$($Own.File.Why)" }
    if ($File -eq 'step5') { $known = @{ State = $moves.State; What = "the record of step 5 $($moves.Path)"; Why = $moves.Why; By = $moves.Computer } }
    if ($known.State -eq 'broken') { return "$($known.What) cannot be read ($($known.Why))" }
    if ($known.State -eq 'other') { return "$($known.What) was written by another server ($($known.By)): it is not used" }
    return ''
}

# Everything that the files say, in one table for the tasks after this one.
function Get-CatchUpOwn {
    param($Cfg)
    $file = Get-ChapterTwoParametersState
    $drains = Get-CatchUpDrains
    $own = @{ Drains = $drains; Pauses = @(Get-CatchUpPauses -Drains $drains); File = $file; Sections = $file.Sections; Gone = @()
        Listed = (Get-CatchUpListed); Moves = (Read-MoveRecord); Across = (Read-AcrossRecord); Phases = (Read-PhaseState)
        PhasesDoubt = (Get-PhaseStateDoubt) }
    $own.Olds = @(Get-CatchUpOldNames -Own $own -Cfg $Cfg)
    $own.Old = Select-CatchUpOld -Names $own.Olds -New ''
    $own.Doubts = @($script:CatchUpFiles | ForEach-Object { Get-CatchUpDoubt -Own $own -File $_ } | Where-Object { $_ })
    return $own
}

# What the plan says of the new cluster, in words.
function Get-CatchUpPlanText {
    param($Sections)
    $cluster = $Sections.cluster
    if (-not "$($cluster.name)") { return 'none: step 9 has not written the parameters' }
    $names = @($Sections.servers | Where-Object { $_ } | ForEach-Object { "$($_.name)" }) -join ', '
    return "$($cluster.name), $($cluster.serversAtStart) server(s) at the start and $($cluster.serversInTheEnd) in the end: $names"
}

# How many VMs a record shows as moved: each VM once, however often it moved. A move that failed or was undone does not count.
function Get-CatchUpMoved {
    param([object[]]$Moves)
    $ended = @($Moves | Where-Object { $_ -and -not $_.test -and "$($_.result)" -match '\A(moved|role made)' })
    return @($ended | ForEach-Object { "$($_.id)" } | Select-Object -Unique).Count
}

# One row of the table of the task. What a file says that cannot be used is not known, and never none.
function Get-CatchUpOwnRow {
    param($Own, [string]$File, [string]$Read, [string]$Value)
    if ($File -and (Get-CatchUpDoubt -Own $Own -File $File)) { $Value = 'not known: its file cannot be used (a line below names it)' }
    return (Get-ClusterRow -Read $Read -Value $Value)
}

# What the files say, as the rows of a table.
function Get-CatchUpOwnRows {
    param($Own)
    $old = 'not named in any file: task CU.3 asks'
    if ($Own.Old.Name) { $old = "$($Own.Old.Name) (from $($Own.Old.From))" }
    Get-ClusterRow -Read 'Old cluster' -Value $old
    $out = @($Own.Pauses | Where-Object { $_ } | ForEach-Object { "$($_.Node) of $(Get-CatchUpDrainCluster -Record $_), paused by step 11 on $($_.PausedAt)" })
    if ($out.Count -eq 0) { $out = @('none is noted') }
    Get-CatchUpOwnRow -Own $Own -File 'drain' -Read 'Server taken out of it' -Value ($out -join '; ')
    Get-CatchUpOwnRow -Own $Own -File 'parameters' -Read 'New cluster, as planned' -Value (Get-CatchUpPlanText -Sections $Own.Sections)
    if ("$($Own.Sections.formed.cluster)") { Get-ClusterRow -Read 'Noted as formed' -Value "$($Own.Sections.formed.cluster), $($Own.Sections.formed.at)" }
    $done = @($Own.Phases.Keys | Where-Object { (Get-PhaseMark -Note $Own.Phases[$_]) -eq 'done' } | Sort-Object { [int]$_ }) -join ', '
    if (-not $done) { $done = 'none' }
    Get-CatchUpOwnRow -Own $Own -File 'marks' -Read 'Steps that are done' -Value $done
    Get-CatchUpOwnRow -Own $Own -File 'step5' -Read 'VMs that step 5 moved' -Value "$(Get-CatchUpMoved -Moves $Own.Moves.Moves)"
    Get-CatchUpOwnRow -Own $Own -File 'step16' -Read 'VMs that step 16 moved' -Value "$(Get-CatchUpMoved -Moves $Own.Across.Moves)"
}

# The work of the task: the files, their table, and every file that could not be read.
function Read-CatchUpOwn {
    param($Ctx, $Step)
    $own = Get-CatchUpOwn -Cfg $Ctx.Cfg
    $Ctx.CatchUp.Own = $own
    Write-Table @(Get-CatchUpOwnRows -Own $own)
    foreach ($doubt in @($own.Doubts)) { Write-ChapterTwoWrapped -Status 'WARN' -Text "$doubt." }
    $Step.Data.Said = 'the files of this wizard are read'
    if (@($own.Doubts).Count -eq 0) { return }
    $Step.Data.Gaps = $true
    $Step.Data.Said = "$(@($own.Doubts).Count) file(s) of this wizard could not be used; the others are read"
}
