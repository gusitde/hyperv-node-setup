# Task CU.1: what this wizard wrote itself, read from the files next to the script: the settings, the record of step 11 (which server
# was taken out of the old cluster), the list of step 17, the parameters of the new cluster, the marks of the steps, and the records of
# the VMs that were moved. No server is asked. A file that cannot be read is named in Doubts, and nothing that it could hold is taken
# for empty.

# The record of step 11, as @{ All; Doubt }.
function Get-CatchUpDrains {
    try { $doubt = Get-ChapterTwoDrainFileDoubt } catch { $doubt = Get-CatchUpWhy -Problem $_ }
    if ($doubt) { return @{ All = @{}; Doubt = $doubt } }
    return @{ All = (Read-ChapterTwoDrainRecords); Doubt = '' }
}

# The server that step 11 took out of its cluster and did not give back: the latest record of a pause, or $null. A cluster that is noted
# as taken down has none.
function Get-CatchUpPaused {
    param($Drains)
    $open = @($Drains.All.Values | Where-Object { Test-DrainRecordOpen -Record $_ } | Sort-Object { "$($_.PausedAt)" })
    return @($open | Select-Object -Last 1)[0]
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

# The old cluster as the files name it: @{ Name; Sure; From }. The record of step 11, the note of step 8 and the list of step 17 name it
# for sure; the settings name the cluster of the steps 2 to 5, which is only the likely one. A cluster that is noted as formed is never
# the old one. A record that was set aside carries the name of its cluster before a slash. $Listed: the cluster of the list.
function Get-CatchUpOldName {
    param($Paused, $Sections, $Cfg, [string]$Listed = '')
    $new = Get-CatchUpShort "$($Sections.formed.cluster)"
    $all = @(@{ Name = ("$($Paused.Cluster)" -split '/')[0]; Sure = $true; From = 'the record of step 11' },
        @{ Name = "$($Sections.oldCluster.name)"; Sure = $true; From = 'the parameters file' },
        @{ Name = $Listed; Sure = $true; From = 'the list of step 17' },
        @{ Name = "$($Cfg.ClusterName)"; Sure = $false; From = 'the settings' })
    foreach ($one in $all) {
        $one.Name = Get-CatchUpShort $one.Name
        if ($one.Name -and $one.Name -ne $new) { return $one }
    }
    return @{ Name = ''; Sure = $false; From = '' }
}

# Every cluster that the files name for sure as an old one, each once: the one whose pause is open in the record of step 11, the one that the
# parameters note, and the one of the list of step 17. $New: the new cluster, which is never among them.
function Get-CatchUpOldNames {
    param($Own, [string]$New)
    $all = @(("$($Own.Paused.Cluster)" -split '/')[0], "$($Own.Sections.oldCluster.name)", "$($Own.Listed.Name)")
    $not = @((Get-CatchUpShort $New), (Get-CatchUpShort "$($Own.Sections.formed.cluster)"))
    return @($all | ForEach-Object { Get-CatchUpShort $_ } | Where-Object { $_ -and $not -notcontains $_ } | Select-Object -Unique)
}

# The files that could not be read, each as a sentence without its full stop. $Own: what was read of them.
function Get-CatchUpDoubts {
    param($Own)
    if ($Own.DrainDoubt) { "$($Own.DrainDoubt)" }
    $path = Get-ChapterTwoParametersPath
    if ($Own.File.State -eq 'broken') { "the parameters file $path cannot be read ($($Own.File.Why))" }
    if ($Own.File.State -eq 'other') { "the parameters file $path was written by another server ($($Own.File.Why)): it is not used" }
    if ($Own.Moves.State -eq 'broken') { "the record of step 5 $($Own.Moves.Path) cannot be read ($($Own.Moves.Why))" }
    if ($Own.Moves.State -eq 'other') { "the record of step 5 $($Own.Moves.Path) was written by another server ($($Own.Moves.Computer)): it is not used" }
    if ("$($Own.Across.Doubt)") { "$($Own.Across.Doubt)" }
    if ("$($Own.Listed.Doubt)") { "$($Own.Listed.Doubt)" }
}

# Everything that the files say, in one table for the tasks after this one.
function Get-CatchUpOwn {
    param($Cfg)
    $drains = Get-CatchUpDrains
    $file = Get-ChapterTwoParametersState
    $own = @{ DrainDoubt = $drains.Doubt; Paused = (Get-CatchUpPaused -Drains $drains); File = $file; Sections = $file.Sections; Gone = @()
        Moves = (Read-MoveRecord); Across = (Read-AcrossRecord); Phases = (Read-PhaseState); Listed = (Get-CatchUpListed) }
    $own.Old = Get-CatchUpOldName -Paused $own.Paused -Sections $own.Sections -Cfg $Cfg -Listed $own.Listed.Name
    $own.Doubts = @(Get-CatchUpDoubts -Own $own)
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

# What the files say, as the rows of a table.
function Get-CatchUpOwnRows {
    param($Own)
    $old = 'not named in any file: task CU.3 asks'
    if ($Own.Old.Name) { $old = "$($Own.Old.Name) (from $($Own.Old.From))" }
    Get-ClusterRow -Read 'Old cluster' -Value $old
    $out = 'none is noted'
    if ($Own.Paused) { $out = "$($Own.Paused.Node), paused by step 11 on $($Own.Paused.PausedAt)" }
    Get-ClusterRow -Read 'Server taken out of it' -Value $out
    Get-ClusterRow -Read 'New cluster, as planned' -Value (Get-CatchUpPlanText -Sections $Own.Sections)
    if ("$($Own.Sections.formed.cluster)") { Get-ClusterRow -Read 'Noted as formed' -Value "$($Own.Sections.formed.cluster), $($Own.Sections.formed.at)" }
    $done = @($Own.Phases.Keys | Where-Object { (Get-PhaseMark -Note $Own.Phases[$_]) -eq 'done' } | Sort-Object { [int]$_ }) -join ', '
    if (-not $done) { $done = 'none' }
    Get-ClusterRow -Read 'Steps that are done' -Value $done
    $here = @($Own.Moves.Moves | Where-Object { -not $_.test } | ForEach-Object { "$($_.id)" } | Select-Object -Unique).Count
    Get-ClusterRow -Read 'VMs that step 5 moved' -Value "$here"
    $across = @($Own.Across.Moves | ForEach-Object { "$($_.id)" } | Select-Object -Unique).Count
    Get-ClusterRow -Read 'VMs that step 16 moved' -Value "$across"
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
