# The tasks of step 5 that put a VM under the cluster's care: T.3 (the test VM, for a moment), O.3
# (a VM that arrived on the cluster) and R.1 (a VM whose role was removed and that did not move, or
# that arrived without it). The role gets its old name where the record holds one; the rest of what
# the role carried is not set again, and the task says so.

# The role a VM had on the cluster before, from the record: for O.3 the entry of its way here, for
# R.1 the entry that is finished. $null when the record holds none (and for T.3).
function Get-MoveOldRole {
    param($Ctx, [string]$Id)
    if ($Id -eq 'R.1') { return $Ctx.Group }
    if ($Id -eq 'O.3') { return (Get-MoveOrigin -Record $Ctx.Run.Record -Id $Ctx.Id).group }
    return $null
}

# Two lists of names as one text to compare them: the names that are set, in upper case, sorted.
function Get-MoveListKey {
    param([object[]]$Items)
    return (@($Items | Where-Object { "$_" } | ForEach-Object { "$_".ToUpperInvariant() } | Sort-Object) -join ',')
}

# What the wizard does not set again when a role is made anew: each fact of the old role ($Old, as the
# record holds it) that the new role, read back after the task ($New, Get-ClusterVMGroup), does not
# carry over. No value of Windows is assumed: the new role says what it has. Empty when it has them all.
function Get-MoveNotSetItems {
    param($Old, $New)
    $items = @()
    if ("$($Old.priority)" -and "$($Old.priority)" -ne "$($New.Priority)") { $items += "priority $(Format-MovePriority $Old.priority)" }
    if ((Get-MoveListKey $Old.preferred) -ne (Get-MoveListKey $New.Preferred)) { $items += "preferred owners $(Format-MoveList $Old.preferred)" }
    if ((Get-MoveListKey $Old.antiAffinity) -ne (Get-MoveListKey $New.AntiAffinity)) {
        $items += "anti-affinity classes $(Format-MoveList $Old.antiAffinity)"
    }
    $failover = Format-MoveFailover -Threshold "$($Old.failoverThreshold)" -Period "$($Old.failoverPeriod)"
    if ("$($Old.failoverThreshold)" -and $failover -ne (Format-MoveFailover "$($New.FailoverThreshold)" "$($New.FailoverPeriod)")) {
        $items += "failover threshold and period $failover"
    }
    if ("$($Old.autoFailback)" -and "$($Old.autoFailback)" -ne "$($New.AutoFailback)") { $items += "failback $($Old.autoFailback)" }
    return $items
}

# The same as one line, or '' when the new role has every fact of the old one.
function Get-MoveNotSetLine {
    param($Old, $New)
    $items = @(Get-MoveNotSetItems -Old $Old -New $New)
    if ($items.Count -eq 0) { return '' }
    return "The wizard does not set again: $($items -join ', '). The cluster's administrator sets them in Failover Cluster Manager."
}

# Task R.1 when it comes up: the VM by its id on exactly one usable node (Ctx.Node, Ctx.Vm), without a
# cluster role. Returns '' or the reason to leave the task out (also while this server makes no
# cluster role: Get-MoveCareGapText); throws when the role cannot be read.
function Find-MoveFinishVM {
    param($Ctx)
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    if (@($where.Unread).Count -gt 0) { return "$(@($where.Unread) -join ', ') could not be asked where $($Ctx.Name) is now" }
    $on = @($where.Nodes)
    if ($where.Here -or $on.Count -ne 1) { return "$($Ctx.Name) is $(Get-MoveWhereText -Where $where), not on one usable node alone" }
    $gap = Get-MoveCareGapText -Run $Ctx.Run -Id $Ctx.Id -Node $on[0]
    if ($gap) { return $gap }
    $Ctx.Node = @($Ctx.Run.Nodes | Where-Object { "$($_.Name)" -eq $on[0] })[0]
    $Ctx.Vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    $role = Get-MoveRoleState -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id -Vm $Ctx.Vm
    if ($role.State -eq 'unknown') { throw "whether the cluster cares for $($Ctx.Name) could not be read: $($role.Why)" }
    if ($role.State -eq 'role') { return "it has a cluster role again ('$($role.Group.Name)')" }
    return ''
}

# Why this server makes no cluster role, or '': its Windows is older than the cluster's and the
# cluster's care was not proven from here (a proof made for another cluster does not count). The
# sentence names the command to run on the node ($Node) for the VM ($Id).
function Get-MoveCareGapText {
    param($Run, [string]$Id, [string]$Node)
    $gap = $Run.Gap
    $proven = ((Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster) -and "$($Run.Record.Proof.care)" -eq 'proven')
    if (-not $gap -or $proven) { return '' }
    return ("this server's Windows is older than $($gap.Node)'s, and the cluster's care was not proven from here: on $Node, run " +
        "Add-ClusterVirtualMachineRole -VMId $(Get-MoveQuoted $Id)")
}

# Why task O.3 is left out: the move did not happen, or this server makes no cluster role
# (Get-MoveCareGapText; Ctx.CareGap notes it: such an entry is closed, so that the next start does not
# make the role from here either).
function Get-MoveCareOnOut {
    param($Ctx)
    if (-not $Ctx.Moved) { return 'the move did not happen' }
    $gap = Get-MoveCareGapText -Run $Ctx.Run -Id $Ctx.Id -Node "$($Ctx.Node.Name)"
    if ($gap) { $Ctx.CareGap = $true }
    return $gap
}

# The texts of task T.3.
function Set-MoveCareOnTestText {
    param($Ctx, $Step)
    $Step.What = @("puts the test VM under the care of the cluster $($Ctx.Run.Cluster) for a moment: the cluster makes a role for it. Task T.5 " +
        'takes the role away again.')
    $Step.Why = @(("a VM of the cluster must leave the cluster's care before it can move here, and it must keep running while it does. This tries " +
        'exactly that on the test VM, before a VM that matters is touched. It also shows that this server can give a VM its role back.'))
    $Step.Ask = "Put $($Ctx.Name) under the cluster's care for this test?"
}

# The texts and the command of task T.3, O.3 or R.1.
function Set-MoveCareOnText {
    param($Ctx, $Step)
    $old = Get-MoveOldRole -Ctx $Ctx -Id $Step.Id
    $name = "$($old.name)"
    $Step.Command = "Add-ClusterVirtualMachineRole -Cluster $(Get-MoveQuoted $Ctx.Run.ClusterAddress) -VMId $(Get-MoveQuoted $Ctx.Id)"
    if ($name) { $Step.Command += " -Name $(Get-MoveQuoted $name)" }
    $cluster = $Ctx.Run.Cluster
    $stops = 'a VM on a node that the cluster does not care for stops with its node.'
    if ($Step.Id -eq 'T.3') { Set-MoveCareOnTestText -Ctx $Ctx -Step $Step; return }
    $named = ' (the cluster names it)'
    if ($name) { $named = ", named '$name' as before" }
    $Step.Why = @($stops)
    if ($Step.Id -eq 'O.3') {
        $Step.What = @("puts $($Ctx.Name) under the care of the cluster ${cluster}: the cluster makes a role for it$named, restarts it when a node " +
            'fails and may move it between its nodes.')
        $Step.Ask = "Put $($Ctx.Name) under the cluster's care?"
        return
    }
    $Step.What = @("puts $($Ctx.Name) under the care of the cluster $cluster again: the cluster makes a role for it$named.")
    if ($old) {
        $Step.What += ('After the task, the wizard names each fact of the old role that the new role does not carry over (priority, preferred ' +
            'owners, anti-affinity classes, failover threshold and period, failback).')
    }
    if ($Ctx.Way -eq 'to this server') { $Step.Why = @("its move did not happen, and $stops") }
    $Step.Ask = "Put $($Ctx.Name) back under the cluster's care?"
}

# When task T.3, O.3 or R.1 comes up: whether it can run, the node now, the state of the VM right
# before it, and its texts. O.3 never halts the tasks after it: the verify still reads the move.
function Initialize-MoveCareOn {
    param($Ctx, $Step)
    $why = ''
    if ($Step.Id -eq 'O.3') { $why = Get-MoveCareOnOut -Ctx $Ctx }
    elseif ($Step.Id -eq 'R.1') { $why = Find-MoveFinishVM -Ctx $Ctx }
    else { $why = Get-MoveStepHalt -Ctx $Ctx }
    if ($why) { return $why }
    if ($Step.Id -eq 'O.3') { $why = Get-ClusterNodeNow -Cluster $Ctx.Run.ClusterAddress -Name "$($Ctx.Node.Name)" }
    else { $why = Test-MoveNodeNow -Ctx $Ctx }
    if ($why) { return $why }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { throw "$($Ctx.Name) is not on $($Ctx.Node.Name) any more" }
    $Ctx.StateBefore = "$($vm.State)"
    Set-MoveCareOnText -Ctx $Ctx -Step $Step
    return ''
}

# Task T.3, O.3 or R.1: the cluster makes a role for the VM (named as before where the record holds
# a name). T.3 then reads the role and the VM once and notes a failure of the cluster's care on the
# trip; an error is thrown again after that note.
function Invoke-MoveCareOn {
    param($Ctx, [string]$Id)
    $cluster = $Ctx.Run.ClusterAddress
    if ($Id -ne 'T.3') { Add-ClusterVMRole -Cluster $cluster -Id $Ctx.Id -Name "$((Get-MoveOldRole -Ctx $Ctx -Id $Id).name)"; return }
    try { Add-ClusterVMRole -Cluster $cluster -Id $Ctx.Id }
    catch {
        Set-MoveTripCare -Ctx $Ctx -Care 'failed' -Why "the cluster role could not be made from this server: $(Get-MoveErrorLine $_)"
        throw
    }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    $group = $null
    try { $group = Get-ClusterVMGroup -Cluster $cluster -Id $Ctx.Id } catch { $group = $null }
    if ($group -and "$($group.State)" -eq 'Online' -and "$($vm.State)" -eq 'Running') { return }
    $role = 'not there'
    if ($group) { $role = "$($group.State)" }
    $left = "making its role left it $($vm.State)"
    if (-not $vm) { $left = "once its role was made, it was not on $($Ctx.Node.Name) any more" }
    Set-MoveTripCare -Ctx $Ctx -Care 'failed' -Why "$left (its role is $role)"
}

# After O.3 or R.1: what the wizard did not set again (each fact of the old role that the new role, read
# back as $Group, does not carry over); after R.1, whose What promises it, that the new role carries over
# every fact when it does; and after O.3 a start action that differs from the one the VM had when it left
# the cluster.
function Write-MoveCareNotes {
    param($Ctx, $Vm, $Group, [string]$Id)
    $old = Get-MoveOldRole -Ctx $Ctx -Id $Id
    $notSet = ''
    if ($old) { $notSet = Get-MoveNotSetLine -Old $old -New $Group }
    if ($notSet) { Write-Line 'INFO' $notSet }
    elseif ($old -and $Id -eq 'R.1') { Write-Line 'INFO' 'The new role carries over every fact of the old one.' }
    if ($Id -ne 'O.3') { return }
    $origin = Get-MoveOrigin -Record $Ctx.Run.Record -Id $Ctx.Id
    $now = "$($Vm.AutomaticStartAction)"
    if ("$($origin.startAction)" -and $now -ne "$($origin.startAction)") {
        Write-Line 'INFO' "Its start action is $now; it was $($origin.startAction) when it left the cluster."
    }
}

# The check of task T.3, O.3 or R.1 when the VM is not on its node any more: where it is now, read by
# its id on this server and on the usable nodes, and the state of its role.
function Get-MoveCareOnGone {
    param($Ctx, $Group)
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    $said = "$($Ctx.Name) is not on $($Ctx.Node.Name) any more: it is $(Get-MoveWhereText -Where $where) now, and its role is " +
        "$($Group.State)"
    if (@($where.Unread).Count -gt 0) { $said += "; not asked: $(@($where.Unread) -join ', ')" }
    return $said
}

# Reads task T.3, O.3 or R.1 back: a cluster role for the id is there, and the VM is still on its
# node (else the check says plainly where it is now); when the VM ran right before the task (the
# test VM always), the role is Online and the VM Running.
function Test-MoveCareOn {
    param($Ctx, [string]$Id)
    $group = Get-ClusterVMGroup -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id
    if (-not $group) { return (New-StepCheck -Ok $false -Bad "the cluster has no role for $($Ctx.Name)") }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { return (New-StepCheck -Ok $false -Bad (Get-MoveCareOnGone -Ctx $Ctx -Group $group)) }
    $state = "$($vm.State)"
    $ran = ($Id -eq 'T.3' -or $Ctx.StateBefore -eq 'Running')
    $ok = (-not $ran) -or ("$($group.State)" -eq 'Online' -and $state -eq 'Running')
    $bad = "$($Ctx.Name) is $state now (its role is $($group.State))"
    if ($Id -ne 'T.3') {
        $bad = ("$($Ctx.Name) is $state now: Start-ClusterGroup -Cluster $(Get-MoveQuoted $Ctx.Run.ClusterAddress) -Name " +
            "$(Get-MoveQuoted "$($group.Name)") starts it (the wizard does not run it)")
    }
    if ($ok -and $Id -ne 'T.3') { Write-MoveCareNotes -Ctx $Ctx -Vm $vm -Group $group -Id $Id }
    return (New-StepCheck -Ok $ok -Good "the cluster cares for $($Ctx.Name) now: its role '$($group.Name)' is $($group.State), the VM is $state" -Bad $bad)
}
