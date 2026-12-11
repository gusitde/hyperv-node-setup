# The steps that the flows of phase 5 share: the check (I.1, O.1, T.1), out of the cluster's care
# (I.2, T.5), the check again (I.3), the move (I.4, O.2, T.2, T.6), under the cluster's care (O.3,
# R.1, T.3) and the verify (I.5, O.4). The steps of one VM share one context ($Ctx, New-MoveCtx).
# A step that changes something reads the node of the move again in its Ready: a reason leaves it
# out, and the steps after it too.

# The context of one VM's flow.
#   Run, Way             the run, and the way: 'to this server', 'to the cluster', 'test to the cluster'
#   ListRow, Row         the row of the list, and the row read again at the check
#   Id, Name, Node, Vm   the VM by its id and name, the node of the move (its source or destination), the VM object
#   Role, Group          its cluster role as the check read it
#   Plan, Target         the plan and the destination as the check read them
#   Blocked, Halt        the reasons that stop the move, and why the steps that change are left out from now on
#   Answer, Net          the address that answered a ping at the check, and what the verify found
#   StateBefore          the state of the VM right before the step that changes it
#   Entry, Trip          its entry in the record, and the trip of the test VM
#   Touched, Started, Moved   its role removal was started, the move was started, the move command ended
#   Back                 the test VM is back on this server by step T.6 of this run (its check read it here)
#   CareGap              step O.3 was not offered because this server's Windows is older than the cluster's
#   StartAsk             after I.5: ask whether the VM shall start by itself here (Write-MoveStartLine)
function New-MoveCtx {
    param($Run, [string]$Way, $Row, $Node)
    return @{ Exit = $null; Run = $Run; Way = $Way; ListRow = $Row; Row = $Row; Id = (ConvertTo-MoveId -Id "$($Row.id)"); Name = "$($Row.name)"
        Node = $Node; Vm = $null; Role = $null; Group = $null; Plan = $null; Target = $null; Blocked = @(); Halt = ''; Answer = ''; Net = ''
        StateBefore = ''; Entry = $null; Trip = $null; Touched = $false; Started = $false; Moved = $false; Seconds = 0; Place = $null; Folder = ''
        Rows = @(); VerifyText = ''; AnswerText = ''; BackFolder = ''; ProofSaved = $false; Back = $false; CareGap = $false
        StartAsk = $false }
}

# Why a step that changes something is left out now: what the check found, or what left an earlier
# step out for good. '' when it can run.
function Get-MoveStepHalt {
    param($Ctx)
    if ($Ctx.Halt) { return $Ctx.Halt }
    if (@($Ctx.Blocked).Count -gt 0) { return 'the check found what stops the move' }
    return ''
}

# The node of the move as the cluster shows it now: '' when it is Up and not draining, else the
# reason, which also leaves out the steps after this one.
function Test-MoveNodeNow {
    param($Ctx)
    $why = Get-ClusterNodeNow -Cluster $Ctx.Run.ClusterAddress -Name "$($Ctx.Node.Name)"
    if ($why) { $Ctx.Halt = $why }
    return $why
}

# A text as it stands in a command line of a step.
function Get-MoveQuoted {
    param([string]$Text)
    return (ConvertTo-QuotedLiteral $Text)
}

# The end of the What of a check between two editions: Hyper-V is not asked there.
$script:MoveCheckCopyWhat = ('and checks what a move by copy needs (disks that stand alone, their file names, a switch for each card). Hyper-V ' +
    'is not asked: between two editions (Windows Server and Azure Local) it moves no VM directly. It changes nothing.')

# Step I.1, O.1 or T.1: the check. It reads, and changes nothing. I.1 and O.1 do not fail: what stops
# the move is a FAIL line each, kept in Ctx.Blocked, and the steps that change are left out. T.1
# fails when something stops the proof.
function New-MoveCheckStep {
    param([string]$Id, $Ctx)
    $step = @{ Id = $Id; Name = 'Check'; Why = @('everything that stops the move is found here, before anything is changed.') }
    $step.What = @("reads $($Ctx.Name) again by its id, the destination as it is now, the processors of both sides and the folder there, " +
        'and asks Hyper-V whether the move can be made (Compare-VM, the dry run of a move). It changes nothing.')
    if ($Ctx.Node -and $Ctx.Node.TwoEditions) { $step.What = @($step.What[0] -replace 'and asks Hyper-V.+$', $script:MoveCheckCopyWhat) }
    if ($Id -eq 'I.1') { $step.What = @($step.What[0] -replace 'the destination', 'its cluster role, the destination') }
    $step.Action = { param($c, $s) Invoke-MoveCheck -Ctx $c -Id $s.Id }
    $step.Check = { param($c) Get-MoveCheckResult -Ctx $c }
    return (New-FlowStep @step)
}

# Step I.2 or T.5: out of the cluster's care. I.2 applies only to a VM that the list showed as
# clustered (else it is not run, not shown and not counted); T.5 reads the role of the test VM when it comes up.
function New-MoveCareOffStep {
    param([string]$Id, $Ctx)
    $command = "Remove-ClusterGroup -Cluster $(Get-MoveQuoted $Ctx.Run.ClusterAddress) -VMId $(Get-MoveQuoted $Ctx.Id) -RemoveResources -Force"
    $step = @{ Id = $Id; Name = "Out of the cluster's care"; Changes = 'cluster'; Command = $command; Ask = "Take $($Ctx.Name) out of the cluster's care again?"
        Why = @('this is the step every VM of the cluster takes before it moves here.') }
    if ($Id -eq 'I.2') {
        $step.Needed = [bool]$Ctx.ListRow.clustered; $step.Applies = $step.Needed
        $step.Ask = "Take $($Ctx.Name) out of the cluster's care?"
        $step.Why = @(('Hyper-V does not move a VM to a server outside the cluster while the cluster cares for it. The move back puts it under ' +
            "the cluster's care again; the wizard then gives the role its old name, but not the rest of what it carried."))
    }
    $step.Ready = { param($c, $s) Initialize-MoveCareOff -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-MoveCareOff -Ctx $c -Id $s.Id }
    $step.Check = { param($c, $s) Test-MoveCareOff -Ctx $c -Id $s.Id }
    return (New-FlowStep @step)
}

# Step I.3: the check again, once the role is gone. It applies only to a VM that the list showed as
# clustered. It reads; when Hyper-V still objects, it fails and the VM's flow ends there.
function New-MoveRecheckStep {
    param([string]$Id, $Ctx)
    $step = @{ Id = $Id; Name = 'Check again'; Needed = [bool]$Ctx.ListRow.clustered; Applies = [bool]$Ctx.ListRow.clustered
        What = @(("waits until Hyper-V on $($Ctx.Node.Name) shows $($Ctx.Name) as no longer clustered (at most 120 seconds), then asks Hyper-V " +
            'again whether the move can be made (Compare-VM).'))
        Why = @(("some of Hyper-V's objections at step I.1 only meant that the cluster still cared for the VM; they are checked here, once the " +
            'role is gone, before anything moves.')) }
    $step.Ready = { param($c, $s) Initialize-MoveRecheck -Ctx $c -Step $s }
    $step.Action = { param($c) Invoke-MoveRecheck -Ctx $c }
    $step.Check = { param($c) New-StepCheck -Ok $true -Good (Get-MoveRecheckText -Ctx $c) }
    return (New-FlowStep @step)
}

# Step I.4, O.2, T.2 or T.6: the move. Its text and its command are made when it comes up, from the
# plan as the steps before left it.
function New-MoveGoStep {
    param([string]$Id, $Ctx)
    $names = @{ 'I.4' = 'Move'; 'O.2' = 'Move'; 'T.2' = 'To the node'; 'T.6' = 'Back to this server' }
    $step = @{ Id = $Id; Name = $names[$Id]; Changes = 'move' }
    if ($Id -eq 'O.2' -or $Id -eq 'T.2') { $step.Marks = @("PLACES A VM ON THE NODE $($Ctx.Node.Name)") }
    $step.Ready = { param($c, $s) Initialize-MoveGo -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-MoveGo -Ctx $c -Id $s.Id }
    $step.Check = { param($c, $s) Test-MoveGoDone -Ctx $c -Id $s.Id }
    return (New-FlowStep @step)
}

# Step O.3, R.1 or T.3: under the cluster's care. A no to O.3 or T.3 lets the flow go on (the VM is
# then without the cluster's care, and the run says so); a no to R.1 ends it.
function New-MoveCareOnStep {
    param([string]$Id, $Ctx)
    $step = @{ Id = $Id; Name = "Under the cluster's care"; Changes = 'cluster'; OnNo = 'skip' }
    if ($Id -eq 'R.1') { $step.Name = "Put $($Ctx.Name) back under the cluster's care"; $step.OnNo = 'stop' }
    $step.Ready = { param($c, $s) Initialize-MoveCareOn -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-MoveCareOn -Ctx $c -Id $s.Id }
    $step.Check = { param($c, $s) Test-MoveCareOn -Ctx $c -Id $s.Id }
    return (New-FlowStep @step)
}

# Step I.5 or O.4: the verify. It reads where the VM is, its MAC addresses, the ping, and the folder
# it left; it fails when the VM is not where it should be, is a twin, or lost its network.
function New-MoveVerifyStep {
    param([string]$Id, $Ctx)
    $step = @{ Id = $Id; Name = 'Verify'; Why = @('a move is done when its result is read back, not when the command ended.')
        What = @(("reads where $($Ctx.Name) is now (this server and every usable node), its MAC addresses, whether it answers a ping where it " +
            'did before the move, and the folder it left. It changes nothing.')) }
    # Nothing to verify when the move did not run (the check stopped it, or the move step was left out).
    $step.Ready = { param($c) if ($c.Moved) { '' } else { 'the move did not happen' } }
    $step.Action = { param($c, $s) Invoke-MoveVerify -Ctx $c -Id $s.Id }
    $step.Check = { param($c) New-StepCheck -Ok $true -Good $c.VerifyText }
    return (New-FlowStep @step)
}
