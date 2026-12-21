# Task 11.6 for real: the way back. It runs only when step 11 is chosen again for a node that this wizard paused
# and that is still paused, and the person chose to resume it in task 11.1. After the name of the node was typed,
# the node is resumed and the workloads that the drain moved come home; the node goes back into the VM placement
# of Azure Local when it was in it; and the task waits until the storage has caught up: while the node was paused,
# every volume had one copy less, and what was written meanwhile is copied to it now. These are Microsoft's own
# tasks for resuming a machine of an Azure Local system.

# How often, and every how many seconds, the storage is read while it catches up: half an hour at most.
$script:DrainStorageTries = 120
$script:DrainStorageSeconds = 15

# Task 11.6, from its texts in the data file.
function New-ChapterTwoRealStep11x6 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'old cluster'; Ask = 'Resume the node and bring its workloads home?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Cluster = $null }; Again = $true }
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
    $Step.Ask = "Resume $node and bring the workloads of the record home?"
    $Step.Word = $node
    $Step.Hint = "the name of the node ($node)"
    $Step.Command = "Resume-ClusterNode -Name $node -Failback Immediate (on $($drain.Via))"
    return ''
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

# The work of task 11.6: resume, the VM placement, the wait for the storage, and the record.
function Invoke-DrainResumeStep {
    param($Ctx, $Step)
    $drain = $Ctx.Drain
    $node = "$($drain.Node)"
    $via = "$($drain.Via)"
    Write-Line 'INFO' "$node is resumed, on $via."
    Write-Line 'INFO' 'The workloads that the drain moved come home, one after the other.'
    Invoke-ChapterTwoDrainResume -Via $via -Node $node
    $back = [bool]$drain.Record.InPlacement -and $drain.Placement.Known -and @($drain.Placement.Nodes) -notcontains $node
    if ($back) {
        Write-Line 'INFO' "$node goes back into the VM placement of Azure Local (New-MocPhysicalNode)."
        $drain.Placement.Nodes = @(Invoke-ChapterTwoPlacementIn -Via $via -Node $node)
    }
    $Step.Data.Cluster = Wait-DrainStorage -Via $via
    $record = Read-ChapterTwoDrainRecord -Cluster "$($drain.Cluster.Name)"
    $record.ResumedAt = Get-ChapterTwoDrainNow
    Save-ChapterTwoDrainRecord -Record $record
    $drain.Record = $record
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
    if ($out) { return (New-StepCheck -Ok $false -Bad "$node is up, and not in the VM placement of Azure Local again") }
    $good = "$node is up and owns $(@($state.Owns).Count) role(s)"
    $cluster = $Step.Data.Cluster
    if (Test-DrainStorageAtRest -Cluster $cluster) { return (New-StepCheck -Ok $true -Good "$good; the storage is healthy and at rest") }
    $busy = "$good; the storage still catches up ($($cluster.Jobs) storage job(s) run): pause no other node until it is done"
    return (New-StepCheck -Ok $true -Good $busy -Gaps)
}
