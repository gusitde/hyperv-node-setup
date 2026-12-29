# The tasks of one VM in task 16.4, V.1 to V.7: check, out of the care of the cluster it leaves, the move by copy,
# under the care of the cluster that takes it, verify, start a VM that was off (V.6), and the old disk files (V.7;
# both in Across/VmLast.ps1). Each is explained, asked when it changes something, done, and read back, like every
# task of the wizard. The context of a VM ($Ctx) holds what its tasks share:
#   Scan, Row, Node   what task 16.2 read, the row of the VM in the list, and the node it is on (Name, Fqdn)
#   Cfg, Chosen       the settings of the move engine, and the switches chosen for this run
#   Plan, Role        the plan of the move and the cluster role of the VM, both read by task V.1
#   Reasons, Unasked  what task V.1 found against the move (the VM is then not moved), and the nodes that it could not ask
#   PlannedHere       task V.1 found a planned VM of its id on the node that takes it: task V.3 asks for it
#   Entry             the entry of the record, written before the first change
#   RoleRemoved, Started, Moved, CareOn          what was done so far. RoleRemoved is set before the order to remove the role: it can be
#                                                carried out although its answer is lost. RoleGone: the cluster took that order
#   NotSet                                       what its new cluster role lacks of what the old one carried
#   Seconds, StateBefore, Where                  how long the VM was away, the state it had, and where task V.5 found it
#   BeatBefore, FromFolder                       its heartbeat and its folder before the move, as task V.1 read them
#   Verified, KeptLeft, Folders                  task V.5 saw it as it should be; the old disk files still there ($null
#                                                until a task read them); the folders that task V.7 deleted
#   OldDark, OldAt                               what the question of task V.7 named as not known about these files; the old cluster, once the
#                                                server that they were on is not known as a node of it any more (Get-AcrossOldDoubt), else ''
#   Shut                                         the run's answer to the shut-down of running VMs (Confirm-AcrossRows)
#   OneYes, Listed                               one typed yes covers the whole run (Across/OneYes.ps1); the state that the VM had in its list
#   IpsBefore, Answer, NetLost                   its addresses before the move, the one that answered a ping then, and
#                                                what task V.5 found wrong with its network, or '' (Across/VmNet.ps1)
#   Door, Unproven                               where it took a connection before the move when it answered no ping ('ip:port'); neither was there
#   Cut, RoleLost                                what an earlier run of this step that was cut off left (Across/Carry.ps1)
#   WhileOn, Sync, Paths                         option B: the VM is copied while it runs, what was copied so far, and its files (Across/SyncRead.ps1)

# The context of one VM.
function New-AcrossVmCtx {
    param($Run, $Row)
    $node = Get-AcrossRowNode -Scan $Run.Scan -Row $Row
    return @{ Exit = $null; Scan = $Run.Scan; Row = $Row; Node = @{ Name = "$($node.Name)"; Fqdn = "$($node.Fqdn)" }; Cfg = $Run.Cfg
        Chosen = $Run.Chosen; Plan = $null; Role = $null; Reasons = @(); Unasked = @(); Entry = $null
        RoleRemoved = $false; RoleGone = $false; Started = $false; Seconds = 0
        StateBefore = "$($Row.state)"; Name = "$($Row.name)"; Id = "$($Row.id)"; Moved = $false; CareOn = $false; Where = $null
        BeatBefore = ''; FromFolder = ''; Verified = $false; KeptLeft = $null; Folders = @(); Shut = ($Run.Shut -ne $false); NotSet = @()
        IpsBefore = @(); Answer = ''; Door = ''; Unproven = $false; NetLost = ''; Cut = $null; RoleLost = $false; Runs = $false
        PlannedHere = $false; OldDark = @()
        OldAt = ''; OneYes = [bool]$Run.OneYes; Listed = "$($Row.state)"; WhileOn = [bool]$Run.WhileOn; Sync = $null
        Paths = @{} }
}

# Why a task after V.1 is left out, or '': task V.1 did not read the VM, or it found what stops the move.
function Get-AcrossVmHalt {
    param($Ctx)
    if (-not $Ctx.Plan) { return 'task V.1 has not read the VM' }
    if (@($Ctx.Reasons).Count -gt 0) { return 'task V.1 found what stops this move' }
    return ''
}

# V.1: the check. It only reads.
function New-AcrossCheckStep {
    param($Ctx)
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    $step = @{ Id = 'V.1'; Name = 'Check'; Again = $true; Command = 'Get-VM; Get-ClusterResource; Get-ClusterSharedVolume; Get-ChildItem (reads only)'
        What = @("reads $($Ctx.Name) again on $($Ctx.Node.Name), its cluster role, the place on $to, and the folder there.",
            'Everything that stops the move is listed at once; with one reason nothing is changed for this VM.',
            'The addresses of a VM that runs are noted: task V.5 compares its network with them.')
        Why = @('the list was read some time ago: a VM is judged again, as it is now, right before anything is changed for it.') }
    $step.Action = { param($c, $s) Invoke-AcrossCheck -Ctx $c }
    $step.Check = { param($c, $s) Test-AcrossCheck -Ctx $c }
    return (New-FlowStep @step)
}

# V.2: out of the care of the cluster that the VM leaves. Left out for a VM without a cluster role. Its command names
# the cluster as the wizard asks it (Address): under its own name, or through a node when its name does not answer.
function New-AcrossCareOffStep {
    param($Ctx)
    $from = "$($Ctx.Scan.From.Name)"
    $step = @{ Id = 'V.2'; Name = "Out of the care of $from"; Changes = 'clustervm'; Applies = [bool]$Ctx.Row.clustered
        Ask = "Take $($Ctx.Name) out of the care of ${from}?"
        Command = "Remove-ClusterGroup -Cluster $(ConvertTo-QuotedLiteral "$($Ctx.Scan.From.Address)") -VMId $(ConvertTo-QuotedLiteral $Ctx.Id) " +
            '-RemoveResources -Force'
        What = @("removes the cluster role of $($Ctx.Name) in $from, with the resources in it. The VM itself is not removed, and it is",
            'not stopped by this: it stays on its node as it is. What the role carries (task V.1 names it) is noted in the record first.')
        Why = @("a VM leaves a cluster only without a role of that cluster. $($Ctx.Scan.To.Name) makes a role of its own for it in task V.4.")
        Risk = @("from here until task V.4 no cluster cares for $($Ctx.Name): it is not started again when its node fails.",
            'When the move does not happen, the wizard offers at once to put it back under the care of the cluster it is on.') }
    $step.Ready = { param($c, $s) Get-AcrossCareOffLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-AcrossCareOff -Ctx $c }
    $step.Check = { param($c, $s) Test-AcrossCareOff -Ctx $c }
    return (New-FlowStep @step)
}

# Why task V.2 is left out, or '': the halt of V.1, or the VM has no cluster role now.
function Get-AcrossCareOffLeftOut {
    param($Ctx)
    $halt = Get-AcrossVmHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if (-not $Ctx.Role -or "$($Ctx.Role.State)" -ne 'role') { return "it has no cluster role in $($Ctx.Scan.From.Name) now" }
    return ''
}

# V.3: the move by copy. Its text says what the move means for this VM, from the plan that task V.1 made; a VM
# that runs and takes no shut-down from outside is turned off only after the typed word yes.
function New-AcrossGoStep {
    param($Ctx)
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    $step = @{ Id = 'V.3'; Name = 'Move by copy'; Changes = 'move'; Ask = "Move $($Ctx.Name) to $to now?"
        What = @("shuts $($Ctx.Name) down, copies its files to $to, compares every copy with what was read, registers it there with the",
            'same identity, takes it off the node it was on, and starts it again when it ran before.')
        Why = @('the move of a VM that is shut down is the way that Microsoft names onto Azure Local. The copy goes straight from one',
            'cluster to the other, so the VM is away once, for as long as its copy takes.')
        Risk = @("$($Ctx.Name) is away while its files are copied. Until it is registered on $to nothing is moved: a copy that fails is",
            'removed, and the VM is started again where it was.') }
    $step.Ready = { param($c, $s) Set-AcrossGoText -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-AcrossGo -Ctx $c }
    $step.Check = { param($c, $s) Test-AcrossGo -Ctx $c }
    return (New-FlowStep @step)
}

# Completes task V.3 before its head is shown: what the move means for this VM as it is now, the command, the risk of
# a VM that is off (it is down already, and a copy that fails starts nothing), and the typed yes for a VM that can
# only be turned off. Returns why the task is left out, or ''.
function Set-AcrossGoText {
    param($Ctx, $Step)
    $halt = Get-AcrossVmHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if ($Ctx.Role -and "$($Ctx.Role.State)" -eq 'role' -and -not $Ctx.RoleRemoved) { return "it still has its cluster role in $($Ctx.Scan.From.Name)" }
    $Step.What = @(Get-MoveCopyWords -Plan $Ctx.Plan)
    $Step.Command = Get-MoveCopyCommandText -Plan $Ctx.Plan
    if ("$($Ctx.StateBefore)" -ne 'Running') {
        $Step.Risk = @("$($Ctx.Name) must stay off while its files are copied. Until it is registered on $($Ctx.Scan.Node.Name) nothing is moved: a copy",
            'that fails is removed, and the VM stays where it was, off.')
    }
    if ($Ctx.Plan.Hard) { $Step.Typed = $true; $Step.Ask = "TURN $($Ctx.Name) OFF and move it now?" }
    return ''
}

# V.4: under the care of the cluster that takes the VM.
function New-AcrossCareOnStep {
    param($Ctx)
    $to = "$($Ctx.Scan.To.Name)"
    $step = @{ Id = 'V.4'; Name = "Under the care of $to"; Changes = 'clustervm'; OnNo = 'skip'; Ask = "Put $($Ctx.Name) under the care of ${to}?"
        Command = "Add-ClusterVirtualMachineRole -Cluster $(ConvertTo-QuotedLiteral "$($Ctx.Scan.To.Address)") -VMId $(ConvertTo-QuotedLiteral $Ctx.Id)"
        What = @("makes a cluster role for $($Ctx.Name) in ${to}: the cluster then starts it again when its node fails, and an update",
            'run takes it along. The VM is not stopped by this.')
        Why = @('a VM on a volume of a cluster belongs under the care of that cluster.')
        Risk = @('the new role has the defaults of the cluster. Priority, preferred owners, anti-affinity classes, failover threshold',
            'and period and the failback setting of the old role are set again by the administrator of the cluster: after the task,',
            'the wizard names each of them that the new role does not carry over.') }
    $step.Ready = { param($c, $s) Get-AcrossCareOnLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-AcrossCareOn -Ctx $c }
    $step.Check = { param($c, $s) Test-AcrossCareOn -Ctx $c }
    return (New-FlowStep @step)
}

# Why task V.4 or V.5 is left out, or '': the halt of V.1, or the move was not made.
function Get-AcrossCareOnLeftOut {
    param($Ctx)
    $halt = Get-AcrossVmHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if (-not $Ctx.Moved) { return 'the VM was not moved' }
    return ''
}

# V.5: verify. It only reads.
function New-AcrossVerifyStep {
    param($Ctx)
    $step = @{ Id = 'V.5'; Name = 'Verify'; Again = $true; Command = 'Get-VM; Get-ClusterResource (reads only)'
        What = @("reads where $($Ctx.Name) is now, on every node of both clusters and on this server, its state, and its cluster role.",
            'A VM that ran must run again, and answer (heartbeat) when it answered before the move; else this task fails.',
            'Then its network: it must have an address again, and answer a ping when it did before. Without it the row reads GAPS.')
        Why = @('one VM on two servers must never happen, and a move is done only when a read shows its result.') }
    $step.Ready = { param($c, $s) Get-AcrossCareOnLeftOut -Ctx $c }
    $step.Action = { param($c, $s) $c.Where = Find-AcrossVm -Scan $c.Scan -Id $c.Id; Read-AcrossNetNow -Ctx $c }
    $step.Check = { param($c, $s) Test-AcrossVerify -Ctx $c }
    return (New-FlowStep @step)
}

# The tasks of one VM, in order. In a run that one yes covers none of them asks, and none waits for an answer after it failed.
function Get-AcrossVmSteps {
    param($Ctx)
    $steps = @((New-AcrossCheckStep -Ctx $Ctx), (New-AcrossCareOffStep -Ctx $Ctx), (New-AcrossGoStep -Ctx $Ctx), (New-AcrossCareOnStep -Ctx $Ctx),
        (New-AcrossVerifyStep -Ctx $Ctx), (New-AcrossStartStep -Ctx $Ctx), (New-AcrossOldStep -Ctx $Ctx))
    foreach ($step in $steps) { $step.Covered = [bool]$Ctx.OneYes }
    return $steps
}
