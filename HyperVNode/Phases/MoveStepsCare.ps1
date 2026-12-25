# The care tasks of step 5: out of the cluster's care (I.2, T.5) and back under it (O.3, R.1, T.3).
# Nothing else on the cluster is changed, ever. The cluster's name and the VM's id go to the cluster
# commands only as values of their parameters.

# Notes what the cluster's care came to on the trip of the test VM (T.3, T.5), unless the trip holds
# an outcome already: a failure is never written over. A failed save is a WARN line.
function Set-MoveTripCare {
    param($Ctx, [string]$Care, [string]$Why = '')
    if (-not $Ctx.Trip -or "$($Ctx.Trip.care)") { return }
    $Ctx.Trip.care = $Care
    $Ctx.Trip.careWhy = $Why
    $null = Save-MoveRecord -Record $Ctx.Run.Record
}

# The test VM on its node and its cluster role, read now (Ctx.Vm, Ctx.Role, Ctx.Group). Returns ''
# when it has a role, the reason to leave the task out when it has none. Throws when the role
# cannot be read.
function Read-MoveTestRole {
    param($Ctx)
    $Ctx.Vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $Ctx.Vm) { throw "the test VM is not on $($Ctx.Node.Name) any more" }
    $Ctx.Role = Get-MoveRoleState -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id -Vm $Ctx.Vm
    if ($Ctx.Role.State -eq 'unknown') { throw "whether the cluster cares for the test VM could not be read: $($Ctx.Role.Why)" }
    $Ctx.Group = $Ctx.Role.Group
    if ($Ctx.Role.State -eq 'none') { return 'the test VM has no cluster role' }
    return ''
}

# What the proof of the path did not show of the cluster's care, for the task that removes a role:
# nothing after a proof with its care tasks; else that the care was not tried (the proof left it
# out), that it failed in the proof, or that the path was not proven at all ($Care '').
function Get-MoveCareUnshown {
    param([string]$Care, [string]$Why)
    $then = 'if the move fails after this task, the role may have to be made again on a node.'
    if ($Care -eq 'proven') { return @() }
    if ($Care -eq 'skipped') {
        return @("It was not tried with the test VM whether this cluster lets a VM go without stopping it, nor whether this server can give a " +
            "VM its role back: $then")
    }
    if ($Care -eq 'failed') {
        return @("The proof of the path found the cluster's care failing ($Why): this task may fail, or the VM may stop when its role is " +
            "removed; $then")
    }
    return @('The path was not proven with the test VM, so it was not tried whether this cluster lets a VM go without stopping it, nor ' +
        "whether this server can give a VM its role back: $then")
}

# What task I.2 says it does: the role and everything it carries, what the VM does, what the cluster
# no longer does, and what the path proof did not show.
function Get-MoveCareOffWhat {
    param($Ctx)
    $g = $Ctx.Group
    $care = ''
    if (Test-MoveProof -Record $Ctx.Run.Record -Cluster $Ctx.Run.Cluster) { $care = "$($Ctx.Run.Record.Proof.care)" }
    $lines = @(("takes $($Ctx.Name) out of the care of the cluster $($Ctx.Run.Cluster): its cluster role '$($g.Name)' is removed, and with it " +
            "what the role carries: its priority ($(Format-MovePriority $g.Priority)), its preferred owners ($(Format-MoveList $g.Preferred)), its " +
            "anti-affinity classes ($(Format-MoveList $g.AntiAffinity)), its failover threshold and period " +
            "($(Format-MoveFailover "$($g.FailoverThreshold)" "$($g.FailoverPeriod)")) and its failback setting ($($g.AutoFailback))."))
    # What the VM does is said for the state it is in: only a running VM keeps running.
    $state = "$($Ctx.StateBefore)"
    $still = 'The VM itself is not changed.'
    if ($state -eq 'Running' -and $care -eq 'proven') { $still = "The VM itself is not changed and keeps running on $($Ctx.Node.Name)." }
    elseif ($state -and $state -ne 'Running') { $still = "The VM itself is not changed: it stays $($state.ToLowerInvariant()) on $($Ctx.Node.Name)." }
    $lines += $still
    $lines += ('From then on the cluster does not restart it or move it when a node fails, and an update run of the cluster does not take it ' +
        'along: when its node restarts for updates, the VM stops with it.')
    if ($Ctx.Run.Proving) { return ($lines + 'This is the test VM of the proof: whether this cluster lets a VM go is what this task shows.') }
    $lines += @(Get-MoveCareUnshown -Care $care -Why "$($Ctx.Run.Record.Proof.careWhy)")
    return $lines
}

# When task I.2 or T.5 comes up: what stopped the move, the role (T.5 reads it now), the node now.
function Initialize-MoveCareOff {
    param($Ctx, $Step)
    $halt = Get-MoveStepHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if ($Step.Id -eq 'T.5') {
        $none = Read-MoveTestRole -Ctx $Ctx
        if ($none) { return $none }
    }
    elseif ($Ctx.Role.State -ne 'role') { return 'it has no cluster role now' }
    $now = Test-MoveNodeNow -Ctx $Ctx
    if ($now) { return $now }
    $Step.What = @("takes the test VM out of the cluster's care again: its cluster role is removed. The VM itself is not changed; this task " +
        "shows whether it keeps running on $($Ctx.Node.Name).")
    if ($Step.Id -eq 'I.2') { $Step.What = @(Get-MoveCareOffWhat -Ctx $Ctx) }
    return ''
}

# The short name of a computer (the part before the first dot).
function Get-MoveShortName {
    param([string]$Name)
    return ("$Name" -split '\.')[0]
}

# Right before a role is removed: the role is read again. Returns '' when its owner is still the
# node of the plan (short name, case ignored), its state is as at the check, and the node is Up,
# not paused and not draining; else what changed.
function Get-MoveRoleMoved {
    param($Ctx)
    try { $now = Get-ClusterVMGroup -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id }
    catch { return "its cluster role could not be read again ($(Get-MoveErrorLine $_))" }
    if (-not $now) { return 'its cluster role is not there any more' }
    $owner = Get-MoveShortName -Name "$($now.Owner)"
    if ($owner -ine "$($Ctx.Node.Name)") { return "the cluster moved $($Ctx.Name) to $owner (or is moving it)" }
    if ($Ctx.Group -and "$($now.State)" -ne "$($Ctx.Group.State)") {
        return "its cluster role is $($now.State) now, not $($Ctx.Group.State) as at the check (the cluster may be moving or starting it)"
    }
    return (Get-ClusterNodeNow -Cluster $Ctx.Run.ClusterAddress -Name "$($Ctx.Node.Name)")
}

# Task I.2: the entry with the role's facts is saved and read back FIRST; the role is read again
# right before the removal; then the role is removed, and the entry says so.
function Invoke-MoveCareOffIn {
    param($Ctx)
    $record = $Ctx.Run.Record
    $entry = New-MoveEntry -Plan $Ctx.Plan -Way 'to this server' -Group $Ctx.Group -Live $Ctx.Run.LiveAt -Test ([bool]$Ctx.Run.Proving)
    $entry.result = 'removing role'
    try { Save-MoveIntent -Record $record -Entry $entry }
    catch { throw "the facts of its cluster role could not be saved in $(Get-MoveRecordPath): nothing is changed" }
    $Ctx.Entry = $entry
    $moved = Get-MoveRoleMoved -Ctx $Ctx
    if ($moved) {
        $entry.result = "not moved: $moved"
        $null = Save-MoveRecord -Record $record
        throw "$moved`: nothing was changed; choose it again"
    }
    $Ctx.Touched = $true
    Remove-ClusterVMGroup -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id
    $entry.result = 'role removed'
    $null = Save-MoveRecord -Record $record
}

# Task T.5: the role is read again (its owner must be the node of the proof); the test VM is read on
# its node, and the task fails with nothing changed when it does not run: T.5 shows whether a running
# VM keeps running, so the role stays and the care of the trip is left as it was (Ctx.CareKept says
# why: 'gone' or 'off'; the end of the proof reads it). Then the role is removed, the test VM is read
# once and the trip notes what the cluster's care came to.
function Invoke-MoveCareOffTest {
    param($Ctx)
    $moved = Get-MoveRoleMoved -Ctx $Ctx
    if ($moved) { throw "$moved`: nothing was changed" }
    $node = "$($Ctx.Node.Name)"
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { $Ctx.CareKept = 'gone'; throw "the test VM is not on $node any more: nothing was changed" }
    if ("$($vm.State)" -ne 'Running') {
        $Ctx.CareKept = 'off'
        throw ("the test VM is $($vm.State) on ${node}: this task shows whether a running VM keeps running. Start it on $node (Start-VM), then " +
            "choose 'Prove the path' again; nothing was changed")
    }
    try { Remove-ClusterVMGroup -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id }
    catch {
        Set-MoveTripCare -Ctx $Ctx -Care 'failed' -Why "the removal of its role failed: $(Get-MoveErrorLine $_)"
        throw
    }
    $state = "$((Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)").State)"
    $left = Get-ClusterVMGroup -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id
    if (-not $left -and $state -eq 'Running') { Set-MoveTripCare -Ctx $Ctx -Care 'proven'; return }
    Set-MoveTripCare -Ctx $Ctx -Care 'failed' -Why "the removal of its role left it $state"
}

# Task I.2 or T.5: what it does.
function Invoke-MoveCareOff {
    param($Ctx, [string]$Id)
    if ($Id -eq 'T.5') { Invoke-MoveCareOffTest -Ctx $Ctx } else { Invoke-MoveCareOffIn -Ctx $Ctx }
}

# Reads task I.2 or T.5 back: no cluster role for the id any more, and the VM, looked for by its id on
# every usable node, on the node of the plan in the state it had (the test VM: Running).
function Test-MoveCareOff {
    param($Ctx, [string]$Id)
    $left = Get-ClusterVMGroup -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id
    if ($left) { return (New-StepCheck -Ok $false -Bad "the cluster still has the role '$($left.Name)' for $($Ctx.Name)") }
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    if (@($where.Unread).Count -gt 0) { return (New-StepCheck -Ok $false -Bad "$(@($where.Unread) -join ', ') could not be asked where $($Ctx.Name) is now") }
    $on = @($where.Nodes)
    $places = Get-MoveWhereText -Where $where
    if ($where.Here -or $on.Count -ne 1) { return (New-StepCheck -Ok $false -Bad "$($Ctx.Name) is $places") }
    if ($on[0] -ine "$($Ctx.Node.Name)") {
        return (New-StepCheck -Ok $false -Bad "the cluster moved it to $($on[0]) before its role was removed; it runs there without the cluster's care")
    }
    $state = "$((Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)").State)"
    $want = $Ctx.StateBefore
    if ($Id -eq 'T.5') { $want = 'Running' }
    $bad = "$($Ctx.Name) is $state now: the cluster stopped it when its role was removed"
    if ($Id -eq 'T.5') { $bad = "$($Ctx.Name) is $state now: this cluster stops a VM that leaves its care" }
    $good = "$($Ctx.Name) has no cluster role any more and is $("$state".ToLowerInvariant()) on $($Ctx.Node.Name), as before"
    return (New-StepCheck -Ok ($state -eq $want) -Good $good -Bad $bad)
}
