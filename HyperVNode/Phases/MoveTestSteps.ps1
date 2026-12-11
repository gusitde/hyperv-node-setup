# Phase 5, flow T: the steps of the path proof. The test VM goes to a node (T.2), is put under the
# cluster's care for a moment (T.3), Hyper-V is asked about it while the cluster cares for it
# (T.4), it leaves the cluster's care again (T.5), comes back (T.6), and the proof is written (T.7).
# A proof that did not end runs only the steps still to do.

# When step T.4 comes up: the test VM must have a cluster role; the folder of the way back is named.
# It is left out for a pair of servers that moves VMs by copy: Hyper-V's check of a move cannot be
# made between them, with or without the cluster's care.
function Initialize-MoveTestAnswer {
    param($Ctx, $Step)
    $halt = Get-MoveStepHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if ("$($Ctx.Run.Method)" -eq 'copy') { return 'these two servers move VMs by copy: Hyper-V gives no answer about a move between them' }
    $none = Read-MoveTestRole -Ctx $Ctx
    if ($none) { return $none }
    $Ctx.BackFolder = Get-HostMoveFolder -Cfg $Ctx.Run.Cfg -Row @{ name = $Ctx.Name; id = $Ctx.Id } -Wish "$($Ctx.Trip.fromFolder)"
    $Step.Command = ("Compare-VM -VM (Get-VM -Id $(Get-MoveQuoted $Ctx.Id) -ComputerName $(Get-MoveQuoted "$($Ctx.Node.Fqdn)")) -DestinationHost " +
        "$(Get-MoveQuoted $Ctx.Run.HostFqdn) -IncludeStorage -DestinationStoragePath $(Get-MoveQuoted $Ctx.BackFolder)")
    return ''
}

# Hyper-V's answer as it is noted: the message ids of the report, or the first line of an error.
# Returns @{ Answer; Text }.
function Get-MoveTestAnswer {
    param($Ctx, $Vm)
    try {
        $report = Compare-VM -VM $Vm -DestinationHost $Ctx.Run.HostFqdn -IncludeStorage -DestinationStoragePath $Ctx.BackFolder -ErrorAction Stop
        $found = @($report.Incompatibilities | Where-Object { $_ })
        $ids = @($found | Where-Object { "$($_.MessageId)" -match '\A\d{1,6}\z' } | ForEach-Object { [int]"$($_.MessageId)" })
        $said = @($found | ForEach-Object { "$($_.MessageId): $((Get-MoveErrorLine "$($_.Message)").TrimEnd('.'))" }) -join '; '
        if (-not $said) { $said = 'nothing' }
        return @{ Answer = [ordered]@{ ids = $ids; error = '' }; Text = "Hyper-V says for a VM under the cluster's care: $said" }
    }
    catch {
        $line = Get-MoveErrorLine $_
        return @{ Answer = [ordered]@{ ids = @(); error = $line }; Text = "Compare-VM did not run for it: $line" }
    }
}

# Step T.4: asks Hyper-V whether the test VM could move to this server while the cluster cares for it
# (Compare-VM, the dry run of a move), and notes the answer on the trip. It never throws: an answer
# that could not be had is said, and nothing is noted.
function Invoke-MoveTestAnswer {
    param($Ctx)
    if (-not $Ctx.BackFolder) { $Ctx.AnswerText = 'no folder on this server could be named for the test VM; no answer was noted'; return }
    try { $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)" }
    catch { $Ctx.AnswerText = "the test VM could not be read on $($Ctx.Node.Name) ($(Get-MoveErrorLine $_)); no answer was noted"; return }
    if (-not $vm) { $Ctx.AnswerText = "the test VM is not on $($Ctx.Node.Name); no answer was noted"; return }
    $got = Get-MoveTestAnswer -Ctx $Ctx -Vm $vm
    $Ctx.AnswerText = $got.Text
    $Ctx.Trip.clustered = $got.Answer
    if (-not (Save-MoveRecord -Record $Ctx.Run.Record)) { $Ctx.AnswerText += ' (the record could not be saved: see the WARN line)' }
}

# Step T.4: Hyper-V's answer under the cluster's care. It reads; it is left out when the test VM has
# no cluster role.
function New-MoveTestAnswerStep {
    param($Ctx)
    $step = @{ Id = 'T.4'; Name = "Hyper-V's answer under the cluster's care"
        What = @(('asks Hyper-V whether the test VM could move to this server while the cluster cares for it (Compare-VM, the dry run of a move: ' +
            'it changes nothing). The answer is noted with the proof.'))
        Why = @(("a VM of the cluster is checked at step I.1 while it still has its role; this answer tells which of Hyper-V's objections there " +
            "only mean 'it is clustered'. Those are checked again once the role is gone (step I.3).")) }
    $step.Ready = { param($c, $s) Initialize-MoveTestAnswer -Ctx $c -Step $s }
    $step.Action = { param($c) Invoke-MoveTestAnswer -Ctx $c }
    $step.Check = { param($c) New-StepCheck -Ok $true -Good $c.AnswerText }
    return (New-FlowStep @step)
}

# Step T.7: the test VM is on this server once and on no usable node, in the state it had right
# before T.6, with the MAC addresses its cards had at T.2; the folder it left on the node is named;
# its start action and start delay of step T.1 are put back (Restore-MoveTestStart); then the proof
# is written with what the cluster's care came to and Hyper-V's answer.
function Invoke-MoveTestVerify {
    param($Ctx)
    if (-not $Ctx.Trip -or -not $Ctx.Back) { throw 'the test VM did not go to the node and back in this run: no proof is written' }
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    if (@($where.Unread).Count -gt 0) { throw "$(@($where.Unread) -join ', ') could not be asked where the test VM is now" }
    if (-not $where.Here -or @($where.Nodes).Count -gt 0) { throw "the test VM is $(Get-MoveWhereText -Where $where)" }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn ''
    if ("$($vm.State)" -ne $Ctx.StateBefore) { throw "the test VM is $($vm.State) now; it was $($Ctx.StateBefore) right before step T.6" }
    $copy = ("$($Ctx.Run.Method)" -eq 'copy' -or "$($Ctx.Plan.Method)" -eq 'copy')
    $now = Get-MoveMacText -Cards @(Get-MoveCards -Vm $vm | Where-Object { -not ($copy -and $_.DynamicMac) })
    $then = (@($Ctx.Trip.cards | Where-Object { -not ($copy -and $_.dynamic) } | ForEach-Object { "$($_.mac)" } | Sort-Object) -join ', ')
    if ($now -ne $then) { throw "the MAC addresses of the test VM are $now now; they were $then at step T.2" }
    Write-MoveLeftFolder -Fqdn "$($Ctx.Node.Fqdn)" -Path "$($Ctx.Trip.folder)" -Where "$($Ctx.Node.Name)" -Copy:$copy
    Restore-MoveTestStart -Ctx $Ctx -Vm $vm
    $care = "$($Ctx.Trip.care)"
    if (-not $care) { $care = 'skipped' }
    $proof = @{ Cluster = $Ctx.Run.Cluster; Node = "$($Ctx.Node.Name)"; Care = $care; CareWhy = "$($Ctx.Trip.careWhy)"; Clustered = $Ctx.Trip.clustered
        Method = $(if ($copy) { 'copy' } else { 'live' }); VmId = "$($Ctx.Id)" }
    Set-MoveProof -Record $Ctx.Run.Record @proof
    $Ctx.ProofSaved = Save-MoveRecord -Record $Ctx.Run.Record
}

# Reads step T.7 back: the proof is in the record. Its text says what the cluster's care came to.
function Test-MoveTestProof {
    param($Ctx)
    if (-not $Ctx.ProofSaved) { return (New-StepCheck -Ok $false -Bad "the proof could not be saved in $(Get-MoveRecordPath)") }
    $proof = $Ctx.Run.Record.Proof
    $text = "the path is proven both ways with $($proof.node) ($($proof.cluster))"
    if ("$($proof.method)" -eq 'copy') { $text += ', by copy with the VM shut down (Windows moves no VM directly between the two)' }
    if ($proof.care -eq 'proven') { $text += ', and the cluster let the test VM go without stopping it' }
    elseif ($proof.care -eq 'failed') { $text += ", but the cluster's care failed: $($proof.careWhy)" }
    else { $text += ", the cluster's care was not tried" }
    if ($Ctx.StateBefore -ne 'Running') { $text += '; the way back ran with the test VM off' }
    $text += Get-MoveOthersText -Others $Ctx.Run.Others
    return (New-StepCheck -Ok $true -Good $text)
}

# Why step T.7 is left out: the test VM did not come back by step T.6 of this run (a step before was
# left out, so it never left or is still on the node). '' when it came back: only a trip that really
# went there and back is verified and written as the proof.
function Get-MoveTestVerifyOut {
    param($Ctx)
    if ($Ctx.Back -and $Ctx.Trip) { return '' }
    $halt = Get-MoveStepHalt -Ctx $Ctx
    if ($halt) { return "$halt; the test VM did not go to the node and back in this run, and no proof is written" }
    return 'the test VM did not go to the node and back in this run, and no proof is written'
}

# Step T.7: the verify of the proof, and the proof itself.
function New-MoveTestVerifyStep {
    param($Ctx)
    $step = @{ Id = 'T.7'; Name = 'Verify'; Why = @('the path is proven when the test VM is back as it was, and the record says so.')
        What = @(('reads where the test VM is now, its state and its MAC addresses, looks at the folder it left on the node, puts back the ' +
            'automatic start action and start delay that step T.1 read when they differ now (the cluster role of step T.3 sets the start ' +
            'action to Nothing, and the way back keeps what the VM had), and writes the proof into the record of the moves.')) }
    $step.Ready = { param($c) Get-MoveTestVerifyOut -Ctx $c }
    $step.Action = { param($c) Invoke-MoveTestVerify -Ctx $c }
    $step.Check = { param($c) Test-MoveTestProof -Ctx $c }
    return (New-FlowStep @step)
}

# The steps of the proof: T.1 to T.7, or, for a proof that did not end ($Resume), only the steps
# still to do: T.4 when the test VM has a role and the trip holds no answer of Hyper-V yet, T.5 when
# it has a role, then T.6 and T.7.
function Get-MoveTestSteps {
    param($Ctx, [bool]$Resume)
    $back = @((New-MoveGoStep -Id 'T.6' -Ctx $Ctx), (New-MoveTestVerifyStep -Ctx $Ctx))
    if (-not $Resume) {
        return @((New-MoveCheckStep -Id 'T.1' -Ctx $Ctx), (New-MoveGoStep -Id 'T.2' -Ctx $Ctx), (New-MoveCareOnStep -Id 'T.3' -Ctx $Ctx),
            (New-MoveTestAnswerStep -Ctx $Ctx), (New-MoveCareOffStep -Id 'T.5' -Ctx $Ctx)) + $back
    }
    $steps = @()
    $role = ($Ctx.Role.State -eq 'role')
    if ($role -and $null -eq $Ctx.Trip.clustered) { $steps += New-MoveTestAnswerStep -Ctx $Ctx }
    if ($role) { $steps += New-MoveCareOffStep -Id 'T.5' -Ctx $Ctx }
    return @($steps) + $back
}
