# The end of the old cluster in the files of this wizard (task CU.5). In task CU.3 a person says that there is no old cluster any more, and the
# task takes that answer only when no server of the one that these files name answers. The record of step 11 and the list of step 17 go on
# naming that cluster, and the guard of steps 13 and 14 holds its servers back as long (Guard/Old.ps1). After the yes of task CU.5 both get the
# time of the end. Task 17.9 writes the same when every old server is cleared.

# The clusters that the answer ends, by their names: every server of them was asked and none answered (Own.Gone), and the record of step 11
# or the list of step 17 still counts them. None when an old cluster was named. Throws when one of the two files cannot be read.
function Get-CatchUpEnds {
    param($Seen)
    $gone = @($Seen.Own.Gone | Where-Object { $_ })
    if (-not $Seen.Old.None -or $gone.Count -eq 0) { return }
    $section = (Read-GuardFile -Kind 'takedown')['cluster']
    foreach ($name in $gone) {
        $open = @(Read-DrainRecordsOf -Cluster $name | Where-Object { -not "$($_.TakenDownAt)" }).Count
        if ($open -gt 0 -or ("$($section.name)" -eq $name -and -not (Test-GuardListEnded -Section $section))) { $name }
    }
}

# Says before the question what else a yes does, and makes the question and the names of the files fit it.
function Write-CatchUpEnds {
    param($Step)
    $names = @($Step.Data.Ends) -join ' and '
    if (-not $names) { return }
    Write-ChapterTwoWrapped -Status 'WARN' -Text ("You said that there is no old cluster any more, and no server of $names answers. After a yes this end is " +
        'noted in the record of step 11 and in the list of step 17: steps 13 and 14 then take its servers without a release of step 17. Say no ' +
        'when a drive of one of them may still hold something that is needed.')
    $Step.Command = "$($Step.Command), HyperV-Node.drain.json, HyperV-Node.takedown.json"
    $end = "note that $names is taken down"
    if (@($Step.Data.Changes).Count + @($Step.Data.Marks).Count -gt 0) { $Step.Ask = "Write what was read into the parameters file, and $end`?" }
    else { $Step.Ask = "$($end.Substring(0, 1).ToUpperInvariant())$($end.Substring(1))`?" }
}

# Right before the first write: every server of these clusters is asked once more. Throws when one answers by now, or when not every one could be
# asked: the yes was given for clusters that are gone.
function Assert-CatchUpEnds {
    param($Ctx, $Step)
    $ends = @($Step.Data.Ends)
    if ($ends.Count -eq 0) { return }
    Assert-CatchUpOldGone -Own $Ctx.CatchUp.Own -New "$($Ctx.CatchUp.New.Name)"
    $open = @($ends | Where-Object { @($Ctx.CatchUp.Own.Gone) -notcontains $_ })
    if ($open.Count -gt 0) { throw "whether $($open -join ' and ') is gone could not be read again. Nothing was written: choose C again" }
}

# Notes the end of each of these clusters in the record of step 11 and in the list of step 17, and says where. What says it already stays as it
# is.
function Save-CatchUpEnds {
    param($Step)
    foreach ($name in @($Step.Data.Ends)) {
        $where = @()
        $nodes = @(Close-DrainRecordsOf -Cluster $name)
        if ($nodes.Count -gt 0) { $where += "the record of step 11 ($($nodes -join ', '))" }
        if (Close-DownList -Cluster $name -By 'the catch-up') { $where += 'the list of step 17' }
        if ($where.Count -gt 0) { Write-ChapterTwoWrapped -Status 'INFO' -Text "Noted that $name is taken down: $($where -join ' and ')." }
    }
}
