# Task 11.6 for real: the way back. It runs only when step 11 is chosen again for a node that this wizard paused
# and that is still paused, and the person chose to resume it in task 11.1. After the name of the node was typed,
# the node is resumed and the workloads that the drain moved come home; the node goes back into the VM placement
# of Azure Local when it was in it; and the task waits until the storage has caught up: while the node was paused,
# every volume had one copy less, and what was written meanwhile is copied to it now. These are Microsoft's own
# tasks for resuming a machine of an Azure Local system. A node that step 11 found paused, by somebody else, is
# resumed without failback: its record holds nothing that was on it, so the task moves nothing, and says so.

# How often, and every how many seconds, the storage is read while it catches up: half an hour at most.
$script:DrainStorageTries = 120
$script:DrainStorageSeconds = 15

# Task 11.6, from its texts in the data file.
function New-ChapterTwoRealStep11x6 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'old cluster'; Ask = 'Resume the node and bring its workloads home?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Cluster = $null; NoAccount = $false }; Again = $true }
    $step.Ready = { param($c, $s) Set-DrainResumePlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-DrainResumeStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-DrainResumeStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Prepares task 11.6. Returns why it is left out, or '': it is the way back, and runs only when it was chosen.
function Set-DrainResumePlan {
    param($Ctx, $Step)
    if (-not $Ctx -or -not $Ctx.Drain) { return 'task 11.1 has not read the cluster in this run' }
    $drain = $Ctx.Drain
    $node = "$($drain.Node)"
    if ($drain.Mode -eq 'pause') { return "this run pauses ${node}: to resume it, choose this step again" }
    if ($drain.Mode -eq 'found') { return "this run takes $node as it was found, paused: to resume it, choose this step again" }
    if ($drain.Mode -eq 'keep') { return "you chose to leave $node paused" }
    $doubt = Get-DrainPlacementDoubt -Drain $drain
    if ($drain.Mode -eq 'placement' -and $doubt) { return "${doubt}: choose this step again" }
    if ($drain.Mode -eq 'placement') { Set-DrainPlacementBack -Step $Step -Node $node -Via "$($drain.Via)"; return '' }
    $Step.Ask = "Resume $node and bring the workloads of the record home?"
    $Step.Word = $node
    $Step.Hint = "the name of the node ($node)"
    $Step.Command = "Resume-ClusterNode -Name $node -Failback Immediate (on $($drain.Via))"
    if ($drain.Record.Found) { Set-DrainResumeFound -Step $Step -Node $node -Via "$($drain.Via)" }
    return ''
}

# Task 11.6 for a node that step 11 found paused, by somebody else: the question, the command and the head say that
# no workload is moved, in place of the texts of the data file. The cluster's own memory of that drain is not this
# wizard's to act on: whoever paused the node moves its workloads back.
function Set-DrainResumeFound {
    param($Step, [string]$Node, [string]$Via)
    $Step.Ask = "Resume ${Node}? Step 11 found it paused: no workload is moved back to it."
    $Step.Command = "Resume-ClusterNode -Name $Node -Failback NoFailback (on $Via)"
    $said = "the way back for a node that step 11 found paused, not by this wizard. $Node is resumed without failback: no " +
        'workload is moved to it, for this wizard moved none away; whoever paused it moves its workloads back. The node ' +
        'goes back into the VM placement of Azure Local when this step took it out, and the task waits, half an hour at ' +
        'most, until no storage job runs and every virtual disk is healthy. The name of the node is typed to do it.'
    $Step.What = @(Split-ChapterTwoText -Text $said -Width 88)
    $Step.Risk = @('no VM is moved. Until the storage has caught up, no other node may be paused.')
}

# Task 11.6 for a node that an earlier run resumed, whose return into the VM placement of Azure Local was not noted:
# the node is not resumed again; it goes back into the VM placement, and the task waits for the storage.
function Set-DrainPlacementBack {
    param($Step, [string]$Node, [string]$Via)
    $Step.Ask = "Put $Node back into the VM placement of Azure Local? It was resumed in an earlier run."
    $Step.Word = $Node
    $Step.Hint = "the name of the node ($Node)"
    $Step.Command = "New-MocPhysicalNode -nodeName $Node (on $Via)"
    $said = "the rest of the way back for a node that an earlier run of this step resumed: $Node is up, and its return into the VM " +
        'placement of Azure Local was not noted. It goes back into the placement when it is not in it, and the task waits, half an ' +
        'hour at most, until no storage job runs and every virtual disk is healthy. The name of the node is typed to do it.'
    $Step.What = @(Split-ChapterTwoText -Text $said -Width 88)
    $Step.Risk = @('no VM is moved. Until the storage has caught up, no other node may be paused.')
}

# True when the storage is at rest: no storage job runs, and every virtual disk is healthy.
function Test-DrainStorageAtRest {
    param($Cluster)
    $sick = @($Cluster.Disks | Where-Object { "$($_.Health)" -ne 'Healthy' }).Count
    return ([int]$Cluster.Jobs -eq 0 -and $sick -eq 0)
}

# Reads the storage until it is at rest, or the time is up. A line is shown when the number of jobs changes.
# Returns what the cluster said last.
function Wait-DrainStorage {
    param([string]$Via)
    $shown = -1
    $cluster = $null
    for ($try = 1; $try -le $script:DrainStorageTries; $try++) {
        $cluster = Get-ChapterTwoDrainCluster -Node $Via
        if (Test-DrainStorageAtRest -Cluster $cluster) { return $cluster }
        if ([int]$cluster.Jobs -ne $shown) { Write-Line 'INFO' "The storage catches up: $($cluster.Jobs) storage job(s) run." }
        $shown = [int]$cluster.Jobs
        if ($try -lt $script:DrainStorageTries) { Start-Sleep -Seconds $script:DrainStorageSeconds }
    }
    return $cluster
}

# The resume itself, with its stamps in the record: right before it, that this wizard starts it, and whether the node still
# has to go back into the VM placement; right after it, the time. A run that ends in between is known by a later run. A call
# that failed can still have resumed the node, for the connection can break after the cluster got the order: the state of
# the node decides then (Assert-DrainResumed).
function Invoke-DrainResumeOnly {
    param($Drain, [bool]$Back)
    $node = "$($Drain.Node)"
    $cluster = "$($Drain.Record.Cluster)"
    $found = [bool]$Drain.Record.Found
    Write-Line 'INFO' "$node is resumed, on $($Drain.Via)."
    if ($found) { Write-Line 'INFO' 'No workload is moved: step 11 found the node paused, and moved none away.' }
    else { Write-Line 'INFO' 'The workloads that the drain moved come home, one after the other.' }
    $marks = @{ ResumeStartedAt = (Get-ChapterTwoDrainNow); PlacementPending = $Back }
    $Drain.Record = Set-DrainRecordMarks -Cluster $cluster -Marks $marks
    try { Invoke-ChapterTwoDrainResume -Via "$($Drain.Via)" -Node $node -NoFailback:$found }
    catch { Assert-DrainResumed -Drain $Drain -Why (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
    $Drain.Record = Set-DrainRecordMarks -Cluster $cluster -Marks @{ ResumedAt = (Get-ChapterTwoDrainNow) }
}

# What the cluster says of the node after a resume whose call failed. Up: the node is resumed, a line says so, and the task
# goes on. Not up: it was not resumed, the start is taken out of the record again, and the task fails with the reason. A
# state that cannot be read leaves the start in the record: the next try, or a later run, settles it.
function Assert-DrainResumed {
    param($Drain, [string]$Why)
    $node = "$($Drain.Node)"
    try { $state = "$((Get-ChapterTwoDrainState -Via "$($Drain.Via)" -Node $node).State)" }
    catch {
        $unread = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        throw "the resume ended with an error ($Why), and the state of $node could not be read after it (${unread}): choose this step again"
    }
    if ($state -eq 'Up') {
        $said = "The call that resumes $node ended with an error ($Why), and $node is up: the task goes on."
        if (-not $Drain.Record.Found) { $said += ' Look in the cluster whether its workloads came home.' }
        Write-ChapterTwoWrapped -Status 'WARN' -Text $said
        return
    }
    $marks = @{ ResumeStartedAt = ''; PlacementPending = $false }
    $Drain.Record = Set-DrainRecordMarks -Cluster "$($Drain.Record.Cluster)" -Marks $marks
    throw "the resume did not end as it must (${Why}): $node is $($state.ToLower()) now. Choose this step again to resume it"
}

# The work of task 11.6: resume (not for a node that this run or an earlier one resumed: a task that is tried again goes
# on after it), the VM placement, the wait for the storage. Each part is noted in the record of the node (the one of the
# cluster, or one that was set aside) as soon as it is done. A placement that cannot be read stays open in the record: a
# later run offers the return. The account for the placement is asked first, so that nobody has to wait at the console;
# without one the node is resumed all the same, and its return stays open in the record.
function Invoke-DrainResumeStep {
    param($Ctx, $Step)
    $drain = $Ctx.Drain
    $node = "$($drain.Node)"
    $via = "$($drain.Via)"
    $was = [bool]$drain.Record.InPlacement
    $back = ($was -and $drain.Placement.Known -and @($drain.Placement.Nodes) -notcontains $node)
    $unread = ($was -and -not $drain.Placement.Known)
    $account = $null
    if ($back) { $account = Read-PlacementAccount -Via $via -Node $node }
    $Step.Data.NoAccount = ($back -and -not $account)
    if ($drain.Mode -ne 'placement' -and -not "$($drain.Record.ResumedAt)") { Invoke-DrainResumeOnly -Drain $drain -Back ($back -or $unread) }
    $marks = @{ PlacementPending = ($unread -or $Step.Data.NoAccount); ReturnOpen = '' }
    if (-not "$($drain.Record.ResumedAt)") { $marks.ResumedAt = Get-DrainReturnTime -Record $drain.Record }
    if ($account) {
        Write-Line 'INFO' "$node goes back into the VM placement of Azure Local (New-MocPhysicalNode)."
        Write-Line 'INFO' "Microsoft's command runs on $via now: this takes some minutes."
        $drain.Placement.Nodes = @(Invoke-ChapterTwoPlacementIn -Via $via -Node $node -Account $account)
        $marks.PlacementInAt = Get-ChapterTwoDrainNow
    }
    $drain.Record = Set-DrainRecordMarks -Cluster "$($drain.Record.Cluster)" -Marks $marks
    $Step.Data.Cluster = Wait-DrainStorage -Via $via
    $drain.Record = Set-DrainRecordMarks -Cluster "$($drain.Record.Cluster)" -Marks @{ WaitEndedAt = (Get-ChapterTwoDrainNow) }
}

# Reads task 11.6 back: the node is up; it is in the VM placement again when it was in it; and the storage is at
# rest. Storage that still catches up makes the row read GAPS: no other node is paused until it is done.
function Test-DrainResumeStep {
    param($Ctx, $Step)
    $drain = $Ctx.Drain
    $node = "$($drain.Node)"
    $state = Get-ChapterTwoDrainState -Via "$($drain.Via)" -Node $node
    if ("$($state.State)" -ne 'Up') { return (New-StepCheck -Ok $false -Bad "$node is $("$($state.State)".ToLower()), not up") }
    $out = [bool]$drain.Record.InPlacement -and $drain.Placement.Known -and @($drain.Placement.Nodes) -notcontains $node
    if ($out -and -not $Step.Data.NoAccount) { return (New-StepCheck -Ok $false -Bad "$node is up, and not in the VM placement of Azure Local again") }
    $good = "$node is up and owns $(@($state.Owns).Count) role(s)"
    $cluster = $Step.Data.Cluster
    $rest = Test-DrainStorageAtRest -Cluster $cluster
    if ($rest) { $good += '; the storage is healthy and at rest' }
    else { $good += "; the storage still catches up ($($cluster.Jobs) storage job(s) run): pause no other node until it is done" }
    $open = [bool]$drain.Record.PlacementPending
    if ($Step.Data.NoAccount) { $good += "; no account was typed: $node is not in the VM placement of Azure Local yet, choose this step again" }
    elseif ($open) { $good += "; whether $node is in the VM placement of Azure Local could not be read: choose this step again" }
    return (New-StepCheck -Ok $true -Good $good -Gaps:($open -or -not $rest))
}
