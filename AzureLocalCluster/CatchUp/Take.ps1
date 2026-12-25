# Task CU.5: what was read takes the place of what was planned. The task shows every value that would change, says which planned values
# stay because the cluster does not say them, and asks. After a yes the files as they were are kept next to the script, the parameters
# file gets the real values with the note that the cluster is formed, and the steps that lead to a cluster which stands (7 to 10 and 12
# to 15) are marked as done without this wizard: a first page that says "not run yet" or "not complete" there would send the reader back
# to work that nobody has to do any more. A step that this wizard finished itself keeps its own note, and so does one that it ran for a
# server which still joins. An old cluster that is gone is noted as taken down (CatchUp/Ends.ps1). Without anything new the task asks
# nothing.

# The steps that a cluster which stands has behind it: what had to be checked, given and planned for it, and what built it. Step 11 is not
# one of them: it pauses a node of the old cluster.
$script:CatchUpSteps = @(7..10) + @(12..15)

# The values that ConvertTo-ParametersFlat has no words for, and those of the sections that it does not know.
$script:CatchUpTexts = @{ 'network.switches' = 'storage through switches' }

# Every value of the file by the words that name it, to compare two states of it.
function Get-CatchUpFlat {
    param($Sections)
    $flat = [ordered]@{}
    $values = ConvertTo-ParametersFlat -Sections $Sections
    foreach ($key in @($values.Keys | Sort-Object)) {
        $text = "$(Get-ParametersKeyText -Key $key)$($script:CatchUpTexts[$key])"
        if ($text) { $flat[$text] = "$($values[$key])" }
    }
    $cluster = $Sections.cluster
    $azure = $Sections.azure
    $more = [ordered]@{ 'the domain' = $cluster.domain; 'the place of the unit' = $cluster.unitPath; 'the subscription' = $azure.subscriptionId
        'the resource group' = $azure.resourceGroup; 'the region' = $azure.region; 'the tenant' = $azure.tenantId
        'noted as formed' = $Sections.formed.cluster; 'the old cluster' = $Sections.oldCluster.name
        'the old cluster is read through' = $Sections.oldCluster.node }
    foreach ($text in @($more.Keys)) { if ("$($more[$text])") { $flat[$text] = "$($more[$text])" } }
    return $flat
}

# The values that change, as the rows of a table.
function Get-CatchUpChanges {
    param($Before, $After)
    foreach ($key in @(@($After.Keys) + @($Before.Keys) | Select-Object -Unique)) {
        $was = "$($Before[$key])"
        $now = "$($After[$key])"
        if ($was -eq $now) { continue }
        if (-not $was) { $was = '(nothing)' }
        if (-not $now) { $now = '(taken out)' }
        [pscustomobject][ordered]@{ Value = $key; 'In the file' = $was; 'Read now' = $now }
    }
}

# The values that the file will hold although nobody read them in this run, by the words that name them: a cluster does not say them, or
# their part could not be read. Not among them: the servers that join later, a witness that the cluster does not have (that was read, and
# Get-CatchUpNoWitness says it), and what this wizard notes itself. $Want: the values as they will be.
function Get-CatchUpKept {
    param($Seen, $File, $Want)
    $read = Get-CatchUpFlat -Sections (Get-CatchUpSections -Seen $Seen -File ([ordered]@{}))
    $not = @('noted as formed', 'the old cluster', 'the old cluster is read through', (Get-ParametersKeyText -Key 'cluster.image'))
    $all = @(Get-CatchUpServers -File $File -New $Seen.New).Count
    for ($place = @($Seen.New.Base.Nodes).Count + 1; $place -le $all; $place++) {
        $not += @('name', 'tag', 'idrac', 'address' | ForEach-Object { Get-ParametersKeyText -Key "servers.$place.$_" })
    }
    if (Get-CatchUpNoWitness -File $File -New $Seen.New) { $not += Get-ParametersKeyText -Key 'cluster.witness' }
    foreach ($text in @($Want.Keys)) { if (-not "$($read[$text])" -and $not -notcontains $text) { $text } }
}

# What the file lacks as the parameters of a cluster, or holds wrongly, as step 9 says it. $Want: the file as it will be.
function Get-CatchUpOpen {
    param($Want)
    return @(Get-ParametersDoubts -Flat (ConvertTo-ParametersFlat -Sections $Want))
}

# The steps that get the mark "done without this wizard". Not one that is done already; not one that this wizard has run while the
# cluster was noted as formed and the plan holds a server that joins later: that run was for this server, and it is still open. Without
# such a server the cluster has these steps behind it, however an earlier run of them ended. Not step 9 while the file lacks something
# ($Open: Get-CatchUpOpen); and none while the notes of the steps cannot be read, for a save would write over them.
function Get-CatchUpMarks {
    param($Seen, $File, [string[]]$Open)
    if (Get-PhaseStateDoubt) { return }
    $state = Read-PhaseState
    $later = (@(Get-CatchUpServers -File $File -New $Seen.New).Count -gt @($Seen.New.Base.Nodes).Count)
    $forLater = ($later -and (Test-CatchUpNoted -File $File -New $Seen.New))
    foreach ($number in $script:CatchUpSteps) {
        if ($number -eq 9 -and @($Open | Where-Object { $_ }).Count -gt 0) { continue }
        $note = $state["$number"]
        if ((Get-PhaseMark -Note $note) -ne 'done' -and -not ($forLater -and $note)) { $number }
    }
}

# The file with the new sections in the place of its own.
function Join-CatchUpFile {
    param($File, $Sections)
    $all = [ordered]@{}
    foreach ($name in @($File.Keys)) { $all[$name] = $File[$name] }
    foreach ($name in @($Sections.Keys)) { $all[$name] = $Sections[$name] }
    return $all
}

# What the task shows before its question: the values that change, the planned ones that stay, a range that is taken out, and the marks.
function Write-CatchUpPlan {
    param($Ctx, $Step, $File)
    $new = $Ctx.CatchUp.New
    if (@($Step.Data.Changes).Count -gt 0) { Write-Table @($Step.Data.Changes) }
    if (-not (Test-CatchUpRange -File $File -New $new)) {
        Write-ChapterTwoWrapped -Status 'WARN' -Text ("The six addresses for the services of the cluster were planned from $($File.network.servicesFirst), " +
            "and the address of $($new.Name) is $($new.More.Address): it was built with another range. A cluster does not say its range, so the " +
            'planned one is taken out. A server that joins is checked against it (task 18.2): task 9.2 asks it then.')
    }
    $kept = @(Get-CatchUpKept -Seen $Ctx.CatchUp -File $File -Want $Step.Data.Want)
    if ($kept.Count -gt 0) {
        Write-ChapterTwoWrapped -Status 'INFO' -Text ("Not read, so they stay as planned: $($kept -join ', '). When one of them is wrong, " +
            'task 9.2 asks it again.')
    }
    $none = Get-CatchUpNoWitness -File $File -New $new
    if ($none) { Write-ChapterTwoWrapped -Status 'INFO' -Text $none }
    $doubt = Get-PhaseStateDoubt
    if ($doubt) { Write-ChapterTwoWrapped -Status 'WARN' -Text "No step is marked as done: $doubt." }
    if ($Step.Data.Open.Count -gt 0) {
        Write-ChapterTwoWrapped -Status 'INFO' -Text ("Step 9 is not marked as done, for the file lacks something: $($Step.Data.Open -join '; '). " +
            'Task 9.2 asks for it. Moving VMs (step 16) does not need it, a server that joins later (step 18) does.')
    }
    if (@($Step.Data.Marks).Count -eq 0) { return }
    Write-ChapterTwoWrapped -Status 'INFO' -Text "After a yes the first page says of step $($Step.Data.Marks -join ', '): done without this wizard."
}

# Prepares the task and shows it. Returns why it is left out, or ''. That nothing could be compared is kept for the list of task CU.6.
function Get-CatchUpTakeLeftOut {
    param($Ctx, $Step)
    $seen = $Ctx.CatchUp
    $seen.LeftOut = ''
    if (-not $seen.New -or $seen.New.Problems.System) { $seen.LeftOut = 'it was not read that the new cluster is an Azure Local system (line C-1)' }
    try { Assert-ChapterTwoParametersWritable } catch { $seen.LeftOut = "$($_.Exception.Message)" }
    if ($seen.LeftOut) { return $seen.LeftOut }
    $file = Read-ChapterTwoParameters
    $Step.Data.Was = Get-CatchUpFlat -Sections $file
    $want = Join-CatchUpFile -File $file -Sections (Get-CatchUpSections -Seen $seen -File $file)
    $Step.Data.Want = Get-CatchUpFlat -Sections $want
    $Step.Data.Open = @(Get-CatchUpOpen -Want $want)
    $Step.Data.Changes = @(Get-CatchUpChanges -Before $Step.Data.Was -After $Step.Data.Want)
    $Step.Data.Marks = @(Get-CatchUpMarks -Seen $seen -File $file -Open $Step.Data.Open)
    $Step.Data.Ends = @(Get-CatchUpEnds -Seen $seen)
    $seen.Changes = $Step.Data.Changes
    $seen.Taken = ($Step.Data.Changes.Count -eq 0)
    $more = $Step.Data.Marks.Count + $Step.Data.Ends.Count
    if ($seen.Taken -and $more -eq 0) { return 'nothing is new: the parameters file says already what was read' }
    Write-CatchUpPlan -Ctx $Ctx -Step $Step -File $file
    Write-CatchUpEnds -Step $Step
    $seen.Asked = $true
    return ''
}

# Keeps the files as they are now next to the script, before the first write. Returns the names of the copies. $Ends: the old clusters whose
# end is noted, which changes two files more.
function Save-CatchUpBefore {
    param([object[]]$Ends)
    $stamp = Get-TimeStamp -Format 'yyyyMMdd-HHmmss'
    $paths = @((Get-ChapterTwoParametersPath), (Get-PhaseStatePath))
    if (@($Ends | Where-Object { $_ }).Count -gt 0) { $paths += (Get-ChapterTwoDrainRecordPath), (Get-GuardFilePath -Kind 'takedown') }
    foreach ($path in $paths) {
        if (-not [System.IO.File]::Exists($path)) { continue }
        $copy = $path -replace '(?i)\.json\z', ".before-catchup-$stamp.json"
        [System.IO.File]::Copy($path, $copy, $false)
        [System.IO.Path]::GetFileName($copy)
    }
}

# The work of the task: the copies, the parameters, the marks, and the end of the old cluster. The file is read once more: a value that
# changed since the question stops the task, for the person saw another plan. So does a server of the old cluster that answers by then.
function Save-CatchUpTaken {
    param($Ctx, $Step)
    $path = Get-ChapterTwoParametersPath
    Assert-CatchUpEnds -Ctx $Ctx -Step $Step
    Invoke-ChapterTwoAlone {
        $file = Read-ChapterTwoParameters
        $moved = @(Get-CatchUpChanges -Before $Step.Data.Was -After (Get-CatchUpFlat -Sections $file)).Count
        if ($moved -gt 0) { throw "$path was changed by somebody else since the question. Nothing was written: choose C again" }
        $Step.Data.Copies = @(Save-CatchUpBefore -Ends $Step.Data.Ends)
        $sections = Get-CatchUpSections -Seen $Ctx.CatchUp -File $file
        $notes = Get-ParametersNotesNow -Before $file -Servers $sections.servers
        foreach ($name in @($notes.Keys)) { $sections[$name] = $notes[$name] }
        Save-ChapterTwoParameters -Sections $sections
    }
    foreach ($name in @($Step.Data.Copies)) { Write-Line 'INFO' "Kept as it was: $name" }
    foreach ($number in @($Step.Data.Marks)) { Save-PhaseResult -Phase $number -Code 0 -Outside }
    $Ctx.CatchUp.Taken = $true
    $Ctx.CatchUp.Asked = $false
    Save-CatchUpEnds -Step $Step
}

# Reads the task back: the file holds every value that was shown, and an old cluster that is gone is closed in the two other files. A mark
# that could not be written leaves the first page as it was.
function Test-CatchUpTaken {
    param($Ctx, $Step)
    $open = @(Get-CatchUpEnds -Seen $Ctx.CatchUp | Where-Object { @($Step.Data.Ends) -contains $_ }) -join ' and '
    if ($open) { return (New-StepCheck -Ok $false -Bad "the record of step 11 or the list of step 17 does not say that $open is taken down") }
    $now = Get-CatchUpFlat -Sections (Read-ChapterTwoParameters)
    $off = @(Get-CatchUpChanges -Before $now -After $Step.Data.Want | ForEach-Object { "$($_.Value)" })
    $state = Read-PhaseState
    $unmarked = @($Step.Data.Marks | Where-Object { (Get-PhaseMark -Note $state["$_"]) -ne 'done' })
    $good = "the parameters file holds what was read of $($Ctx.CatchUp.New.Name)"
    if ($unmarked.Count -gt 0) { $good += "; the marks of the steps $($unmarked -join ', ') could not be written" }
    $bad = "$(Get-ChapterTwoParametersPath) does not hold: $($off -join ', ')"
    return (New-StepCheck -Ok ($off.Count -eq 0) -Good $good -Bad $bad -Gaps:($unmarked.Count -gt 0))
}
