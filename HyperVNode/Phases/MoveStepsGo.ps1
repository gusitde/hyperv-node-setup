# The tasks of step 5 that move a VM (I.4, O.2, T.2, T.6) and the check again before a move from
# the cluster (I.3). A move onto the cluster (O.2, T.2) writes its entry FIRST, saved and read back:
# when that fails nothing is moved. Every move is read back by where the VM is afterwards.

# What a move task says of a move by copy: from where to where, what the copy means for the VM
# (Get-MoveCopyWords), and what becomes of each card.
function Get-MoveCopyGoWhat {
    param($Ctx)
    $plan = $Ctx.Plan
    $to = Get-MoveSideText -Plan $plan -Side 'to'
    $first = "moves $($Ctx.Name) from $(Get-MoveSideText -Plan $plan -Side 'from') to $to, into $($plan.Folder)."
    return @($first) + @(Get-MoveCopyWords -Plan $plan) + @(Get-MoveGoCardLines -Plan $plan -There "on $to")
}

# The lines of a move task for the cards: the switch each card gets at the destination, or that it
# stays unconnected.
function Get-MoveGoCardLines {
    param($Plan, [string]$There)
    $lines = @()
    foreach ($card in @($Plan.Row.cards | Where-Object { $_ })) {
        $to = Get-MoveCardTarget -Plan $Plan -Card $card
        $none = Get-MoveNotConnectedText -Card $card -Plan $Plan -Stays 'not connected, and it stays so'
        if (-not "$($card.Switch)") { $lines += "card '$($card.Name)': $none"; continue }
        if ("$to" -eq '') { $lines += "card '$($card.Name)': $(Get-MoveUnconnectedText -Card $card -Plan $Plan)"; continue }
        $lines += "card '$($card.Name)': on the switch '$to' $There"
    }
    return $lines
}

# What a move task says (What, Why, Ask), made from the plan as the tasks before left it.
function Get-MoveGoText {
    param($Ctx, [string]$Id)
    $plan = $Ctx.Plan
    $n = "$($Ctx.Node.Name)"
    $size = Format-GB $plan.Row.usedGB
    $runs = 'It keeps running.'
    if (-not $plan.Row.running) { $runs = 'It is off and is moved as it is.' }
    if ($Id -eq 'T.2') {
        $what = "moves $($Ctx.Name) with its disk from this server to the node $n, into $($plan.Folder). The VM keeps running during the move."
        $why = ('this proves the way to the cluster before a VM that matters travels it: the sign-in between the two sides, the network of the ' +
            'move, and the storage there.')
        return @{ What = @($what); Why = @($why); Ask = "Move $($Ctx.Name) to $n now?" }
    }
    if ($Id -eq 'T.6') {
        $what = "moves $($Ctx.Name) back to this server, into $($plan.Folder) (where it was before task T.2), each card back on the switch it was on."
        return @{ What = @($what); Why = @('this is the way the VMs of the cluster will come.'); Ask = "Move $($Ctx.Name) back to this server now?" }
    }
    if ($Id -eq 'O.2') {
        $what = @("moves $($Ctx.Name) with its disks ($size) from this server to the node $n, into $($plan.Folder).", $runs) +
            @(Get-MoveGoCardLines -Plan $plan -There "on $n") + @('Hyper-V removes the VM''s own files on this server when the move is done.')
        return @{ What = $what; Why = @('this is the move itself.'); Ask = "Move $($Ctx.Name) to $n now?" }
    }
    $last = "Hyper-V removes the VM's own files on the cluster volume when the move is done; a parent disk that is not the VM's own is copied and stays there."
    $what = @("moves $($Ctx.Name) with its disks ($size) from $n to this server, into $($plan.Folder).", $runs)
    $what += @(Get-MoveGoCardLines -Plan $plan -There 'here')
    return @{ What = @($what) + @($last); Why = @('this is the move itself.'); Ask = "Move $($Ctx.Name) now?" }
}

# The VM at the source of the plan, read now. Returns '' or why the move cannot start: it is not
# there any more, or it runs now while this run has no yes to move running VMs (for a move by
# copy: to shut them down). For a copy plan it also reads whether the VM takes a shut-down from
# outside now (Plan.Hard: it does not, the move can only turn it off), and notes what the question is
# about (Set-MoveCopyAsked): the move compares it with the VM once the answer is there.
function Get-MoveLiveNow {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Plan.From)"
    if (-not $vm) { return "$($Ctx.Name) is not on $(Get-MoveSideText -Plan $Ctx.Plan -Side 'from') any more" }
    $copy = ("$($Ctx.Plan.Method)" -eq 'copy')
    $runs = ("$($vm.State)" -eq 'Running')
    $Ctx.Plan.Vm = $vm
    $Ctx.Plan.Hard = $false
    if ($copy) { Set-MoveCopyAsked -Plan $Ctx.Plan -State "$($vm.State)" }
    if ($runs -and $Ctx.Run.Live -ne 'yes') {
        if ($copy) { return 'it runs now, and this run has no yes to shut running VMs down' }
        return 'it runs now, and this run has no yes to move running VMs'
    }
    if (-not ($copy -and $runs)) { return '' }
    try { $Ctx.Plan.Hard = -not (Test-MoveCopyShutdown -Vm $vm) }
    catch { return "whether it takes a shut-down from outside could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))" }
    return ''
}

# The plan back of the test VM (task T.6): made and checked now, with the folder and the switches the
# trip says it had here. Hyper-V can show the VM as clustered for some seconds after task T.5 removed
# its role, so this waits first until Hyper-V on the node shows it as not clustered (at most 120
# seconds), as task I.3 does. A reason that stops it makes the task fail: nothing is moved.
function Read-MoveTestBack {
    param($Ctx)
    $now = $null
    try { $now = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)" } catch { $now = $null }
    if ($now -and [bool]$now.IsClustered) {
        Write-Line 'INFO' "Hyper-V on $($Ctx.Node.Name) still shows the test VM as clustered: the way back waits until it does not (at most 120 seconds)."
    }
    $wait = Wait-MoveUnclustered -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)" -Name $Ctx.Name
    if ($wait) { throw "the way back cannot be made now: $wait" }
    Read-MoveInCheck -Ctx $Ctx -Before $Ctx.Trip
    $why = @($Ctx.Blocked)
    $Ctx.Blocked = @()
    if ($why.Count -gt 0) { throw "the way back cannot be made now: $($why -join '; ')" }
}

# When a move task comes up: what stopped the move, the plan back (T.6), the node now, the VM now,
# and the task's texts and command from the plan. A move by copy that can only turn the VM off
# asks for the typed word yes.
function Initialize-MoveGo {
    param($Ctx, $Step)
    $halt = Get-MoveStepHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if ($Step.Id -eq 'T.6') { Read-MoveTestBack -Ctx $Ctx }
    $now = Test-MoveNodeNow -Ctx $Ctx
    if ($now) { return $now }
    $live = Get-MoveLiveNow -Ctx $Ctx
    if ($live) { $Ctx.Halt = $live; return $live }
    $text = Get-MoveGoText -Ctx $Ctx -Id $Step.Id
    if ("$($Ctx.Plan.Method)" -eq 'copy') {
        $Ctx.Run.Method = 'copy'
        $text.What = @(Get-MoveCopyGoWhat -Ctx $Ctx); $Step.Typed = [bool]$Ctx.Plan.Hard
    }
    $Step.What = $text.What; $Step.Why = $text.Why; $Step.Ask = $text.Ask
    $Step.Command = Get-MoveCommandText -Plan $Ctx.Plan
    return ''
}

# The entry of a move onto the cluster (O.2) or of the trip of the test VM (T.2), result 'moving',
# saved and read back before anything is moved: Save-MoveIntent throws otherwise.
function Save-MoveGoIntent {
    param($Ctx, [string]$Id)
    $way = 'to the cluster'
    if ($Id -eq 'T.2') { $way = 'test to the cluster' }
    $old = $null
    if ($Id -eq 'O.2') { $old = Get-MoveOriginRole -Run $Ctx.Run -Id $Ctx.Id }
    $entry = New-MoveEntry -Plan $Ctx.Plan -Way $way -Group $old -Live $Ctx.Run.LiveAt
    $entry.result = 'moving'
    Save-MoveIntent -Record $Ctx.Run.Record -Entry $entry
    $Ctx.Entry = $entry
    if ($Id -eq 'T.2') { $Ctx.Trip = $entry }
}

# After a move that failed: a repair that changed the running VM is noted for this cluster (no card
# is repaired there any more). The trip of the test VM (T.2) and its way back (T.6) are written by
# where the VM is now, as after a check that did not pass (Write-MoveGoResult): Move-VM can fail
# after it moved the VM. Such a move has no known time (0 seconds). O.2 and I.4 are written once the
# flow has read where the VM is (Complete-MoveOut, Complete-MoveIn).
function Close-MoveGoFault {
    param($Ctx, [string]$Id, [string]$Line)
    $record = $Ctx.Run.Record
    if ($Ctx.Plan.SourceChanged) { Set-MoveRepairUnsafe -Record $record -Cluster $Ctx.Run.Cluster -Node "$($Ctx.Node.Name)" }
    if ($Id -eq 'T.2' -or $Id -eq 'T.6') {
        $Ctx.Seconds = 0
        Write-MoveGoResult -Ctx $Ctx -Id $Id -Check @{ Ok = $false; Text = $Line } -NoSave
    }
    $null = Save-MoveRecord -Record $record
}

# Where the VM of a move task is after a check that did not pass: 'there' (at the destination of the
# plan, and nowhere else), 'source' (where it was before, and nowhere else), or '' (a twin, found
# nowhere, or a computer that could not be asked). A twin is never 'there': the way back of the test
# VM would close its trip, and the copy on the node would be forgotten.
function Get-MoveGoArrival {
    param($Ctx)
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    $places = @(Get-MovePlaces -Where $where)
    if (@($where.Unread).Count -gt 0 -or $places.Count -ne 1) { return '' }
    $toHere = [bool]"$($Ctx.Plan.From)"
    if ($toHere -and $where.Here) { return 'there' }
    if (-not $toHere -and @($where.Nodes) -contains "$($Ctx.Plan.ToLabel)") { return 'there' }
    $source = 'this server'
    if ($toHere) { $source = "$($Ctx.Plan.FromLabel)" }
    if ($places[0] -eq $source) { return 'source' }
    return ''
}

# Writes how a move onto the cluster (O.2), the trip of the test VM (T.2) or its way back (T.6) ended,
# once the task's check (or Close-MoveGoFault, after a move that failed) has read where the VM is:
# 'moved' when it is at the destination, 'not moved: <what the check read, or the first line of the
# error>' when it is still at its source. When that cannot be told, the entry of O.2
# and T.2 stays 'moving' and the way back gets no entry: the next start looks for the VM. -NoSave
# leaves the save to the caller (Close-MoveGoFault saves the record once).
function Write-MoveGoResult {
    param($Ctx, [string]$Id, $Check, [switch]$NoSave)
    $at = 'there'
    if (-not $Check.Ok) { $at = Get-MoveGoArrival -Ctx $Ctx }
    if (-not $at) { return }
    $result = "not moved: $($Check.Text)"
    if ($at -eq 'there') { $result = 'moved' }
    $entry = $Ctx.Entry
    if ($Id -eq 'T.6') {
        $Ctx.Back = ($at -eq 'there')
        $entry = New-MoveEntry -Plan $Ctx.Plan -Way 'test back' -Group $null -Live $Ctx.Run.LiveAt
        Add-MoveEntry -Record $Ctx.Run.Record -Entry $entry
    }
    if (-not $entry) { return }
    $entry.result = $result
    if ($at -eq 'there') { $entry.seconds = $Ctx.Seconds }
    if (-not $NoSave) { $null = Save-MoveRecord -Record $Ctx.Run.Record }
}

# Reads task I.4, O.2, T.2 or T.6 back by where the VM is now (Test-VMMoved): Move-VM can end without
# an error and not have moved. Only then is the result written (O.2, T.2, T.6). The entry of a move
# to this server (I.4) is left as it is: Complete-MoveIn writes it once it has read where the VM is.
function Test-MoveGoDone {
    param($Ctx, [string]$Id)
    $check = Test-VMMoved -Plan $Ctx.Plan -Nodes $Ctx.Run.Nodes -State $Ctx.StateBefore -Others $Ctx.Run.Others
    if ($Id -ne 'I.4') { Write-MoveGoResult -Ctx $Ctx -Id $Id -Check $check }
    return $check
}

# Task I.4, O.2, T.2 or T.6: the entry FIRST (O.2, T.2), the state of the VM right before the move,
# then the move (Invoke-VMMove). Ctx.Moved says that the move command ended; where the VM is, and so
# how the move ended, is read by the task's check (Test-MoveGoDone), or by Close-MoveGoFault when the
# move command failed. Old disk files that a move by copy kept go into the entry (Set-MoveEntryKept).
function Invoke-MoveGo {
    param($Ctx, [string]$Id)
    if ($Id -eq 'O.2' -or $Id -eq 'T.2') { Save-MoveGoIntent -Ctx $Ctx -Id $Id }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Plan.From)"
    if (-not $vm) { throw "$($Ctx.Name) is not on $(Get-MoveSideText -Plan $Ctx.Plan -Side 'from') any more. Nothing was moved." }
    $Ctx.StateBefore = "$($vm.State)"
    $Ctx.Plan.Vm = $vm
    $Ctx.Plan.Record = $Ctx.Run.Record
    $Ctx.Started = $true
    try { $Ctx.Seconds = Invoke-VMMove -Plan $Ctx.Plan -Cfg $Ctx.Run.Cfg }
    catch {
        Set-MoveEntryKept -Ctx $Ctx
        Close-MoveGoFault -Ctx $Ctx -Id $Id -Line (Get-MoveErrorLine $_)
        throw
    }
    Set-MoveEntryKept -Ctx $Ctx
    $Ctx.Moved = $true
    if ($Id -eq 'I.4') { Connect-MoveBackCards -Plan $Ctx.Plan }
    if ($Id -in 'I.4', 'O.2') { Write-MoveCardsNow -Plan $Ctx.Plan }
}

# When task I.3 comes up: what stopped the move; it is left out for a VM that had no cluster role at
# task I.1 (nothing was taken from it, and I.1 asked Hyper-V without a role already); its text names
# the node the check found the VM on, and its command comes from the plan. Between two editions of
# Windows (Plan.Editions) the move by copy is checked again without asking Hyper-V (Set-MoveRecheckCopy).
function Initialize-MoveRecheck {
    param($Ctx, $Step)
    $halt = Get-MoveStepHalt -Ctx $Ctx
    if ($halt) { return $halt }
    if ($Ctx.Role.State -ne 'role') { return 'it has no cluster role now' }
    $Step.What = @(("waits until Hyper-V on $($Ctx.Node.Name) shows $($Ctx.Name) as no longer clustered (at most 120 seconds), then asks Hyper-V " +
        'again whether the move can be made (Compare-VM).'))
    $Step.Command =("Get-VM -Id $(Get-MoveQuoted $Ctx.Id) -ComputerName $(Get-MoveQuoted "$($Ctx.Node.Fqdn)"); Compare-VM -VM `$vm -DestinationHost " +
        "$(Get-MoveQuoted $Ctx.Plan.To) -IncludeStorage -DestinationStoragePath $(Get-MoveQuoted $Ctx.Plan.Folder)")
    if ($Ctx.Plan.Editions) { Set-MoveRecheckCopy -Ctx $Ctx -Step $Step }
    return ''
}

# The words and the command of task I.3 between two editions of Windows: the VM is read again and
# its move by copy is checked again by what the wizard reads itself; Hyper-V is not asked.
function Set-MoveRecheckCopy {
    param($Ctx, $Step)
    $Step.What = @(("waits until Hyper-V on $($Ctx.Node.Name) shows $($Ctx.Name) as no longer clustered (at most 120 seconds), then checks " +
        'its move by copy again: this server and the cluster run two editions of Windows, so Hyper-V is not asked.'))
    $Step.Why = @('the copy is checked again once the role is gone, with the VM as it is now, before anything moves.')
    $Step.Command = "Get-VM -Id $(Get-MoveQuoted $Ctx.Id) -ComputerName $(Get-MoveQuoted "$($Ctx.Node.Fqdn)")"
}

# Task I.3: waits until Hyper-V shows the VM as not clustered (at most 120 seconds), reads it again,
# and asks Hyper-V again. Anything Hyper-V refuses now ends the VM's flow: nothing has moved yet.
function Invoke-MoveRecheck {
    param($Ctx)
    $why = Wait-MoveUnclustered -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)" -Name $Ctx.Name
    if ($why) { throw $why }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { throw "$($Ctx.Name) is not on $($Ctx.Node.Name) any more" }
    $Ctx.Plan.Vm = $vm
    Test-MovePlan -Plan $Ctx.Plan
    if (@($Ctx.Plan.Refused).Count -gt 0) { throw "Hyper-V refuses the move now that the role is gone: $(@($Ctx.Plan.Refused) -join '; ')" }
}

# The check text of task I.3: no objection, and the cards that get another switch or are disconnected.
function Get-MoveRecheckText {
    param($Ctx)
    $copy = 'Hyper-V moves no VM directly between the two servers (it is moved by copy), and nothing stops the copy now'
    if ("$($Ctx.Plan.Method)" -eq 'copy') { return $copy }
    $cards = @($Ctx.Plan.Connect | ForEach-Object { "card '$($_.Card)' goes on '$($_.To)'" })
    $cards += @($Ctx.Plan.Disconnect | ForEach-Object { "card '$($_.Card)' stays unconnected" })
    if ($cards.Count -eq 0) { return 'Hyper-V has no objection now' }
    return "Hyper-V has no objection now ($($cards -join '; '))"
}
