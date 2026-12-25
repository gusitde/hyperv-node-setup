# Tasks 11.3, 11.4 and 11.5 for real: the pause with drain, the VM placement, and the verification. Task 11.3
# pauses the node that task 11.1 checked, after the name of the node was typed: the cluster moves its VMs to the
# other nodes while they run. Task 11.4 takes the node out of the VM placement of Azure Local, as Microsoft's page
# on suspending a machine says, so that no new VM is placed on it. Task 11.5 reads every VM of the record where it
# runs now. The node stays a member of its cluster: it is paused, not removed. Microsoft takes no node out of an
# Azure Local system.

# Task 11.3, from its texts in the data file. Its question names the node, and is answered with the node's name.
function New-ChapterTwoRealStep11x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'old cluster'; Ask = 'Pause the node and move its workloads to the other nodes?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; State = $null }; Again = $true }
    $step.Ready = { param($c, $s) Set-DrainPausePlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-DrainPauseStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-DrainPauseStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Prepares task 11.3 before its head is shown: the question, the word to type and the command name the node.
# Returns why the task is left out, or ''.
function Set-DrainPausePlan {
    param($Ctx, $Step)
    $leftOut = Get-DrainStepLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $drain = $Ctx.Drain
    $node = "$($drain.Node)"
    if ($drain.Mode -eq 'found') { return "$node is paused already, and empty (task 11.1): it is not paused again" }
    $vms = @((Get-DrainNodeFacts -Drain $drain -Name $node).Vms).Count
    $roles = @(Get-DrainServicesOf -Cluster $drain.Cluster -Node $node).Count
    $Step.Ask = "Pause $node and move its workloads to the other nodes?"
    $Step.Word = $node
    $Step.Hint = "the name of the node ($node)"
    $Step.Command = "Suspend-ClusterNode -Name $node -Drain -Wait (on $($drain.Via))"
    $now = "Now: $vms VM(s) and $roles other role(s) are on $node. The cluster moves them, one after the other."
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $now -Width 88)
    return ''
}

# Notes in the record that the node is paused now. A cluster that was closed as taken down is there after all: that note goes.
function Set-DrainRecordPaused {
    param($Drain)
    $record = Read-ChapterTwoDrainRecord -Cluster "$($Drain.Cluster.Name)"
    if (-not $record -or "$($record.Node)" -ne "$($Drain.Node)") { return }
    if (-not "$($record.PausedAt)") { $record.PausedAt = Get-ChapterTwoDrainNow }
    $record.ResumedAt = ''
    $record.TakenDownAt = ''
    Save-ChapterTwoDrainRecord -Record $record
    $Drain.Record = $record
}

# The work of task 11.3: the pause with drain, then what the cluster says of the node. Right before the pause is
# asked, the record notes that this wizard starts it: a run that ends before the pause is noted (the window closed
# while the cluster drained the node, or the read after it failed) is still known as the wizard's own pause. A pause
# that did not end as it must can still leave the node paused: the record says so, so that the step can resume it. When
# the cluster says that the node is up, no pause of this wizard stands, and the stamp is taken out again: a pause that
# somebody else makes later is never read as this one.
function Invoke-DrainPauseStep {
    param($Ctx, $Step)
    $drain = $Ctx.Drain
    $node = "$($drain.Node)"
    Write-Line 'INFO' "$node is paused with drain, on $($drain.Via)."
    Write-Line 'INFO' 'The cluster moves one VM after the other: this can take long.'
    Write-Line 'INFO' 'The volumes come last: that alone can take minutes, with nothing to see here.'
    $marked = Set-DrainRecordMarks -Cluster "$($drain.Cluster.Name)" -Marks @{ PauseStartedAt = (Get-ChapterTwoDrainNow) }
    if ($marked) { $drain.Record = $marked }
    $failed = ''
    try { Invoke-ChapterTwoDrainPause -Via "$($drain.Via)" -Node $node }
    catch { $failed = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
    $state = Get-ChapterTwoDrainState -Via "$($drain.Via)" -Node $node
    $Step.Data.State = $state
    if ("$($state.State)" -eq 'Paused') { $drain.Paused = $true; Set-DrainRecordPaused -Drain $drain }
    $next = 'resume it'
    if ("$($state.State)" -eq 'Up') {
        $next = 'pause it'
        $drain.Record = Set-DrainRecordMarks -Cluster "$($drain.Cluster.Name)" -Marks @{ PauseStartedAt = '' }
    }
    $after = "$node is $("$($state.State)".ToLower()) now and owns $(@($state.Owns).Count) role(s)"
    if ($failed) { throw "the pause did not end as it must ($failed). ${after}: choose this step again to $next" }
}

# Reads task 11.3 back from the cluster: the node is paused, and owns no VM and no role.
function Test-DrainPauseStep {
    param($Ctx, $Step)
    $node = "$($Ctx.Drain.Node)"
    $state = Get-ChapterTwoDrainState -Via "$($Ctx.Drain.Via)" -Node $node
    if ("$($state.State)" -ne 'Paused') { return (New-StepCheck -Ok $false -Bad "$node is $("$($state.State)".ToLower()), not paused") }
    $still = "$node is paused, and still owns $(Get-FirewallFew -Items @($state.Owns) -Show 6): the drain did not move them"
    if (@($state.Owns).Count -gt 0) { return (New-StepCheck -Ok $false -Bad "$still. Choose this step again to resume the node") }
    return (New-StepCheck -Ok $true -Good "$node is paused and owns no VM and no role")
}

# Task 11.4, from its texts in the data file. A no leaves it out, and the step goes on.
function New-ChapterTwoRealStep11x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'old cluster'; Ask = 'Take the node out of the VM placement of Azure Local?'; OnNo = 'skip'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; After = @(); NoAccount = $false }; Again = $true }
    $step.Ready = { param($c, $s) Set-DrainPlacementPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-DrainPlacementStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-DrainPlacementStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Prepares task 11.4. Returns why it is left out, or '': the node is not paused, the cluster has no VM placement
# of Azure Local, or the node is not in it.
function Set-DrainPlacementPlan {
    param($Ctx, $Step)
    if (-not $Ctx -or -not $Ctx.Drain) { return 'task 11.1 has not read the cluster in this run' }
    $drain = $Ctx.Drain
    $node = "$($drain.Node)"
    if ($drain.Mode -in 'resume', 'placement') { return "$node is resumed in this run, or was in an earlier one (task 11.6)" }
    if (-not $drain.Paused -and $drain.Mode -ne 'keep') { return "$node was not paused in this run: task 11.3 pauses it first" }
    if ($drain.Problems['placement']) { return "the VM placement of Azure Local could not be read ($($drain.Problems['placement']))" }
    if (-not $drain.Placement.Known) { return 'this cluster has no VM placement of Azure Local: there is nothing to take the node out of' }
    if (@($drain.Placement.Nodes) -notcontains $node) { return "$node is not in the VM placement of Azure Local: nothing to do" }
    $Step.Ask = "Take $node out of the VM placement of Azure Local, so that no new VM is placed on it?"
    $Step.Command = "Remove-MocPhysicalNode -nodeName $node (on $($drain.Via))"
    return ''
}

# The work of task 11.4. The record notes first that the node belongs to the placement: a record that was written while
# the placement could not be read does not say so, and the way back (task 11.6) goes by the record. Without an account
# nothing is changed, and the row says so.
function Invoke-DrainPlacementStep {
    param($Ctx, $Step)
    $drain = $Ctx.Drain
    $null = Set-DrainRecordMarks -Cluster "$($drain.Cluster.Name)" -Marks @{ InPlacement = $true }
    $account = Read-PlacementAccount -Via "$($drain.Via)" -Node "$($drain.Node)"
    $Step.Data.NoAccount = ($null -eq $account)
    if (-not $account) { return }
    Write-Line 'INFO' "Microsoft's command runs on $($drain.Via) now: this takes some minutes."
    $Step.Data.After = @(Invoke-DrainPlacementOut -Drain $drain -Account $account)
}

# Reads task 11.4 back: the VM placement no longer holds the node.
function Test-DrainPlacementStep {
    param($Ctx, $Step)
    $node = "$($Ctx.Drain.Node)"
    if ($Step.Data.NoAccount) {
        $good = "no account was typed: $node stays in the VM placement of Azure Local, and Azure could still place a new VM on it"
        return (New-StepCheck -Ok $true -Good "$good. Choose this step again to take it out" -Gaps)
    }
    $after = @($Step.Data.After | Where-Object { "$_" })
    if ($after.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'the VM placement of Azure Local could not be read after the command') }
    if ($after -contains $node) { return (New-StepCheck -Ok $false -Bad "$node is still in the VM placement of Azure Local") }
    $Ctx.Drain.Placement.Nodes = $after
    return (New-StepCheck -Ok $true -Good "$node is out of the VM placement of Azure Local; it holds $($after -join ', ')")
}

# Task 11.5, from its texts in the data file.
function New-ChapterTwoRealStep11x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Found = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-DrainVerifyLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-DrainVerifyStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-DrainVerifyStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why task 11.5 is left out, or '': it reads the VMs of a node that is paused.
function Get-DrainVerifyLeftOut {
    param($Ctx)
    if (-not $Ctx -or -not $Ctx.Drain) { return 'task 11.1 has not read the cluster in this run' }
    $drain = $Ctx.Drain
    if ($drain.Mode -in 'resume', 'placement') { return "$($drain.Node) is resumed in this run, or was in an earlier one (task 11.6)" }
    if (-not $drain.Paused -and $drain.Mode -ne 'keep') { return "$($drain.Node) was not paused in this run: task 11.3 pauses it first" }
    if (-not $drain.Record) { return 'there is no record of what was on the node' }
    return ''
}

# Where every VM of the record is now: read on every node that is up, each by its own session. Returns the rows
# of the record with where each VM was found: @{ Name; Was; Node; State; Heartbeat }.
function Get-DrainVmPlaces {
    param($Drain, $Cluster)
    $seen = @{}
    foreach ($node in @($Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' })) {
        foreach ($vm in @((Get-ChapterTwoDrainNode -Node "$($node.Name)").Vms)) { $seen["$($vm.Id)"] = @{ Node = "$($node.Name)"; Vm = $vm } }
    }
    return @($Drain.Record.Vms | ForEach-Object {
            $now = $seen["$($_.Id)"]
            @{ Name = "$($_.Name)"; Was = "$($_.State)"; Node = "$($now.Node)"; State = "$($now.Vm.State)"; Heartbeat = "$($now.Vm.Heartbeat)" }
        })
}

# The work of task 11.5: every VM of the record, where it is now, and the volumes.
function Invoke-DrainVerifyStep {
    param($Ctx, $Step)
    $drain = $Ctx.Drain
    $cluster = Get-ChapterTwoDrainCluster -Node "$($drain.Via)"
    $places = @(Get-DrainVmPlaces -Drain $drain -Cluster $cluster)
    $Step.Data.Found = @{ Cluster = $cluster; Places = $places }
    $rows = @($places | ForEach-Object {
            $where = 'not found on a node that is up'
            if ($_.Node) { $where = "on $($_.Node), $("$($_.State)".ToLower()), heartbeat $($_.Heartbeat)" }
            [pscustomobject]@{ VM = $_.Name; Now = $where }
        })
    Write-Table $rows
}

# Reads task 11.5 back: every VM of the record that ran runs on another node; the volumes are online. A VM that
# does not run fails the task. A VM that runs without a heartbeat that says OK makes the row read GAPS.
function Test-DrainVerifyStep {
    param($Ctx, $Step)
    $node = "$($Ctx.Drain.Node)"
    $found = $Step.Data.Found
    $ran = @($found.Places | Where-Object { "$($_.Was)" -eq 'Running' })
    $bad = @($ran | Where-Object { "$($_.State)" -ne 'Running' -or "$($_.Node)" -eq $node -or -not $_.Node } | ForEach-Object { "$($_.Name)" })
    if ($bad.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "not running on another node: $(Get-FirewallFew -Items $bad -Show 6)") }
    $offline = @($found.Cluster.Volumes | Where-Object { "$($_.State)" -ne 'Online' } | ForEach-Object { "$($_.Name)" })
    if ($offline.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "not online: the volume(s) $($offline -join ', ')") }
    $quiet = @($ran | Where-Object { "$($_.Heartbeat)" -notlike 'Ok*' } | ForEach-Object { "$($_.Name)" })
    $count = @($found.Cluster.Volumes).Count
    $good = "$($ran.Count) of $($ran.Count) VM(s) that ran on $node run on another node; $count of $count volume(s) are online"
    if ($quiet.Count -gt 0) { $good += "; no heartbeat that says OK: $(Get-FirewallFew -Items $quiet -Show 6)" }
    return (New-StepCheck -Ok $true -Good $good -Gaps:($quiet.Count -gt 0))
}
