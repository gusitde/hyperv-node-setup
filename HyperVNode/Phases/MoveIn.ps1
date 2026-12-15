# Phase 5, flow I: VMs from the cluster to this server. The list is read now from every usable node;
# the VMs are marked, never typed; each marked VM is checked, explained and asked on its own, one at
# a time, in the order of the list (steps I.1 to I.5). A VM whose role was removed and that did not
# move is never left without the cluster's care in silence: step R.1 is asked for it at once.

# The ids of the test VM of this server, which the lists do not offer: the VM of its name on this
# server ($HostRows: the VMs of this server), and the VM of a proof of an earlier version that did
# not end (the open trip: "Prove the path" brings it back).
function Get-MoveTestIds {
    param($Run, [object[]]$HostRows)
    $ids = @($HostRows | Where-Object { $_ -and "$($_.name)" -eq "$($Run.Cfg.VMName)" } | ForEach-Object { ConvertTo-MoveId -Id "$($_.id)" })
    $trip = Get-MoveTestTrip -Record $Run.Record
    if ($trip) { $ids += "$($trip.id)" }
    return @($ids | Where-Object { $_ })
}

# True for the test VM, told by its id (Get-MoveTestIds), never by its name: a VM of the cluster
# that carries the test VM's name is an ordinary VM of the list.
function Test-MoveIsTestVM {
    param([string[]]$Ids, $Row)
    $id = ConvertTo-MoveId -Id "$($Row.id)"
    return ([bool]$id -and @($Ids) -contains $id)
}

# What the list's facts already show against a move of a VM of the cluster to this server: the VM,
# the processors, the room, twins and names, the cards, the care rules for a VM with a role, and, on a
# node of the other edition (every move from it is by copy), a disk that stands on another disk. The
# processors are not judged for such a node: a move by copy shuts the VM down and starts it again.
function Get-MoveInReasons {
    param($Run, $Row, $Target)
    $node = @($Run.Nodes | Where-Object { "$($_.Name)" -eq "$($Row.computer)" })[0]
    $cpu = $null
    if (-not ($node -and $node.TwoEditions)) { $cpu = @{ From = (Get-MoveRunCpu -Run $Run -Node $node); To = (Get-MoveRunCpu -Run $Run -Node $null) } }
    $found = @(Get-MoveBlockers -Row $Row -Target $Target -Where $null -FolderState '' -Cpu $cpu -Live 'yes')
    if ($Row.clustered) {
        $found += @(Get-MoveCareBlockers -Group @{ Name = '' } -Proof $Run.Record.Proof -Gap $Run.Gap -Id "$($Row.id)" -Accepted ([bool]$Run.Unproven))
    }
    if ($node -and $node.TwoEditions) { $found += @(Get-MoveCopyParentBlockers -Row $Row) }
    return $found
}

# A card on a switch whose name this server lacks goes on the switch of this server: the target of
# the list says so for each such name, as the check of each VM does later.
function Set-MoveInChosen {
    param($Target, [object[]]$Rows)
    foreach ($name in @($Rows | ForEach-Object { @($_.cards) } | ForEach-Object { "$($_.Switch)" } | Where-Object { $_ } | Select-Object -Unique)) {
        if ($Target.Switch -and @($Target.Switches) -notcontains $name) { $Target.Chosen[$name] = $Target.Switch }
    }
}

# The VMs of the usable nodes, read now, judged against this server. Returns @{ Can; Cannot; Warn;
# Target }: Cannot holds @{ Row; Why } for each VM with a critical finding (Move/Critical.ps1), Warn
# the same for each VM of Can that has a warning. A node whose VMs cannot be read is said.
# A VM with an entry that an earlier run left open is never offered for marking.
function Get-MoveInList {
    param($Run)
    $target = Get-HostMoveTarget -Cfg $Run.Cfg
    $target.NoRepair = Get-MoveNoRepair -Run $Run
    $rows = @()
    foreach ($node in @($Run.Nodes)) {
        try { $rows += @(Get-MoveRows -Fqdn "$($node.Fqdn)" -Side 'cluster' -Label "$($node.Name)") }
        catch { Write-Line 'WARN' "The VMs of $($node.Name) could not be read ($(Get-MoveErrorLine $_)): they are not listed." }
    }
    Set-MoveInChosen -Target $target -Rows $rows
    $out = @{ Can = @(); Cannot = @(); Warn = @(); Target = $target }
    $test = @(Get-MoveTestIds -Run $Run -HostRows @($target.Rows))
    $open = Get-MoveOpenById -Record $Run.Record
    foreach ($row in @($rows | Where-Object { -not (Test-MoveIsTestVM -Ids $test -Row $_) })) {
        $left = "$(Get-MoveOpenBlocker -Open $open -Row $row)"
        $why = @(@($left) + @(Get-MoveInReasons -Run $Run -Row $row -Target $target) | Where-Object { $_ })
        Add-MoveListRow -Out $out -Row $row -Parts (Split-MoveReasons -Row $row -Target $target -Open $left -All $why)
    }
    return $out
}

# The steps of one VM from the cluster to this server.
function Get-MoveInSteps {
    param($Ctx)
    return @((New-MoveCheckStep -Id 'I.1' -Ctx $Ctx), (New-MoveCareOffStep -Id 'I.2' -Ctx $Ctx), (New-MoveRecheckStep -Id 'I.3' -Ctx $Ctx),
        (New-MoveGoStep -Id 'I.4' -Ctx $Ctx), (New-MoveVerifyStep -Id 'I.5' -Ctx $Ctx))
}

# One marked VM: not started when the list has ended, not moved when it ran at the marking and the
# live question was answered no, or when the confirmation "not made in Azure" is not the typed yes;
# else its steps, then Complete-MoveIn. $Own: the wizard made this VM itself (the test VM of the
# proof), so it is not asked about Azure. The context of the VM is kept in Run.LastCtx.
function Invoke-MoveInVM {
    param($Run, $Row, [bool]$Own = $false)
    $name = "$($Row.name)"
    if ($Run.Ended) { Add-MoveResult -Run $Run -Name $name -Result "not started: $($Run.Ended)" -On "$($Row.computer)" -Kind 'notstarted'; return }
    if ($Row.running -and $Run.Live -eq 'no') {
        Add-MoveResult -Run $Run -Name $name -Result 'not moved: live moves declined' -On "$($Row.computer)" -Kind 'no'
        return
    }
    if (-not $Own -and $Run.Cloud.State -ne 'no' -and -not (Confirm-NotAzureVM -Row $Row)) {
        Add-MoveResult -Run $Run -Name $name -Result 'not moved: not confirmed' -On "$($Row.computer)" -Kind 'no'
        return
    }
    $node = @($Run.Nodes | Where-Object { "$($_.Name)" -eq "$($Row.computer)" })[0]
    $ctx = New-MoveCtx -Run $Run -Way 'to this server' -Row $Row -Node $node
    $flow = Invoke-FlowSteps -Title "Move $name to this server" -Steps (Get-MoveInSteps -Ctx $ctx) -Ctx $ctx
    $ctx.Rows = @($flow.Rows)
    $Run.LastCtx = $ctx
    Complete-MoveIn -Run $Run -Ctx $ctx
}

# The VM is on this server alone after its flow: when its move was started, the entry says 'moved'
# (a VM without a role gets its entry here); else nothing of this run brought it.
function Close-MoveInHere {
    param($Run, $Ctx, $Out)
    if (-not $Ctx.Started) {
        Add-MoveResult -Run $Run -Name $Ctx.Name -Result "$($Out.Text) (it is on this server)" -On 'this server' -Kind $Out.Kind
        return
    }
    if (-not $Ctx.Entry) {
        $Ctx.Entry = New-MoveEntry -Plan $Ctx.Plan -Way 'to this server' -Group $null -Live $Run.LiveAt -Test ([bool]$Run.Proving)
        Add-MoveEntry -Record $Run.Record -Entry $Ctx.Entry
    }
    $Ctx.Entry.result = 'moved'; $Ctx.Entry.seconds = $Ctx.Seconds; $Ctx.Entry.net = $Ctx.Net
    if (-not $Ctx.Net) { $Ctx.Entry.net = 'not checked' }
    $kind = 'moved'; $text = Get-MoveDoneWord -Ctx $Ctx
    if ($Out.Kind -eq 'failed') { $kind = 'failed'; $text = $Out.Text; $Ctx.Entry.note = $Out.Text }
    $null = Save-MoveRecord -Record $Run.Record
    Add-MoveResult -Run $Run -Name $Ctx.Name -Result $text -On 'this server' -Seconds $Ctx.Seconds -Kind $kind -Took (Get-MoveTookWords -Ctx $Ctx)
    $Run.CardNotes = @($Run.CardNotes) + @(Get-MoveCardFates -Plan $Ctx.Plan)
    if ($kind -eq 'moved') { Request-MoveStartAction -Ctx $Ctx }
}

# The cluster role of a VM that was found on a node after its flow, read now. Hyper-V's word on the
# node is read for it too; when that read fails, the cluster's answer alone decides, and a role that
# cannot be read is 'unknown', never 'none'. Never throws.
function Read-MoveRoleOnNode {
    param($Run, $Ctx, [string]$Node)
    $fqdn = "$(@($Run.Nodes | Where-Object { "$($_.Name)" -eq $Node })[0].Fqdn)"
    $vm = $null
    try { $vm = Get-MoveVM -Id $Ctx.Id -Fqdn $fqdn } catch { $vm = $null }
    return (Get-MoveRoleState -Cluster $Run.ClusterAddress -Id $Ctx.Id -Vm $vm)
}

# The WARN line for a VM whose cluster role could not be read after its flow: it may run without the
# cluster's care, where it was last seen, and what the next start of phase 5 does about it.
function Write-MoveCareUnread {
    param([string]$Name, [string]$Node, [string]$Why)
    Write-Line 'WARN' ("$Name was last seen on $Node, and whether the cluster cares for it could not be read ($Why): it may be WITHOUT the " +
        "cluster's care, and then the cluster does not restart it when its node fails. Start phase 5 again: it reads its role again and offers " +
        "'Finish what was left' when it has none.")
}

# After a flow whose VM cannot be placed for sure: when something was changed for it in this run (its
# role removed, or its move onto the cluster started) and it was found on one node alone, its role is
# read, and a VM without the cluster's care is said so plainly. R.1 is not asked here: a computer that
# could not be asked may hold a second copy of it. In flow O, a plain no at O.3 (or a server that
# makes no role) is the reason, and it closes the entry (Close-MoveOutDeclined). Returns the words for
# the end table, or ''.
function Write-MoveUnclearCare {
    param($Run, $Ctx, $Where)
    $places = @(Get-MovePlaces -Where $Where)
    $changed = ($Ctx.Touched -or ($Ctx.Way -eq 'to the cluster' -and $Ctx.Started))
    if (-not $changed -or $Where.Here -or $places.Count -ne 1) { return '' }
    $role = Read-MoveRoleOnNode -Run $Run -Ctx $Ctx -Node $places[0]
    if ($role.State -eq 'role') { return '' }
    if ($role.State -eq 'unknown') { Write-MoveCareUnread -Name $Ctx.Name -Node $places[0] -Why $role.Why; return ", perhaps without the cluster's care" }
    if ($Ctx.Way -eq 'to the cluster' -and (Close-MoveOutDeclined -Ctx $Ctx -Node $places[0] -Role $role)) { return ", without the cluster's care" }
    $unread = @($Where.Unread) -join ', '
    Write-Line 'WARN' ("$($Ctx.Name) is on $($places[0]) WITHOUT the cluster's care: the cluster does not restart it when its node fails, and an " +
        "update run does not take it along. It is not put under the cluster's care now: $unread could not be asked, and a second copy " +
        "there cannot be ruled out. Start phase 5 again when $unread answers: it offers 'Finish what was left' for it.")
    return ", without the cluster's care"
}

# The VM cannot be placed after its flow: a usable node could not be asked, it is a twin, or it is
# found nowhere. The entry gets the sentence as its note. It stays open, except in flow O after a
# plain no at O.3 or when this server makes no cluster role: Close-MoveOutDeclined closes it then. A
# twin (one VM on two servers) is always a failure, and it ends the list; a VM that could not be asked
# about or is found nowhere is a failure when anything was changed for it in this run, else it keeps
# its kind.
function Close-MoveInUnclear {
    param($Run, $Ctx, $Out, $Where)
    $places = @(Get-MovePlaces -Where $Where)
    $said = "$($Ctx.Name) is $(Get-MoveWhereText -Where $Where)"
    if (@($Where.Unread).Count -gt 0) { $said += "; not asked: $(@($Where.Unread) -join ', ')" }
    Write-Line 'WARN' "$said. Look for it before anything else is done with it."
    $care = Write-MoveUnclearCare -Run $Run -Ctx $Ctx -Where $Where
    if ($Ctx.Entry) { $Ctx.Entry.note = $said; $null = Save-MoveRecord -Record $Run.Record }
    $kind = $Out.Kind
    if ($places.Count -gt 1 -or $Ctx.Touched -or $Ctx.Started -or $kind -eq 'moved') { $kind = 'failed' }
    Add-MoveResult -Run $Run -Name $Ctx.Name -Result "$($Out.Text); $said$care" -On '?' -Kind $kind
}

# The VM is on a usable node after its flow. When its role was removed in this run and it has none
# now, a WARN line says so and step R.1 is asked at once; the result says where it is left.
function Close-MoveInOnNode {
    param($Run, $Ctx, $Out, [string]$Node)
    $role = Read-MoveRoleOnNode -Run $Run -Ctx $Ctx -Node $Node
    $end = @{ Kind = $Out.Kind; Text = $Out.Text }
    if ($end.Kind -eq 'moved') { $end = @{ Kind = 'failed'; Text = "not moved: it is on $Node" } }
    if ($Ctx.Touched -and $role.State -ne 'role') { $end = Close-MoveInWithoutCare -Run $Run -Ctx $Ctx -Node $Node -Role $role -End $end }
    elseif ($Ctx.Entry -and $role.State -eq 'role' -and "$($Ctx.Entry.result)" -in 'removing role', 'role removed') {
        $Ctx.Entry.result = "not moved: $($end.Text)"
        $null = Save-MoveRecord -Record $Run.Record
    }
    Add-MoveResult -Run $Run -Name $Ctx.Name -Result $end.Text -On $Node -Kind $end.Kind
}

# A VM whose role was removed in this run and that is still on a node without one: the WARN line,
# then step R.1 at once. When its role cannot be read, the WARN line says that it may be without the
# cluster's care (its entry stays open for the next start). Returns the result @{ Kind; Text }: its
# role was made again, or it is left on the node without the cluster's care (that ends the list).
function Close-MoveInWithoutCare {
    param($Run, $Ctx, [string]$Node, $Role, $End)
    $kind = $End.Kind
    $text = $End.Text
    if ($Role.State -eq 'unknown') {
        Write-MoveCareUnread -Name $Ctx.Name -Node $Node -Why $Role.Why
        return @{ Kind = 'failed'; Text = "$text; whether the cluster cares for it on $Node could not be read: $($Role.Why)" }
    }
    Write-Line 'WARN' ("$($Ctx.Name) is on $Node WITHOUT the cluster's care: the cluster does not restart it when its node fails, and an update " +
        'run does not take it along')
    $code = Invoke-MoveFinish -Run $Run -Entry $Ctx.Entry -Title "Put $($Ctx.Name) back under the cluster's care"
    if ($code -eq 0) { return @{ Kind = $kind; Text = "$text; its role was made again" } }
    if ($kind -ne 'failed') { $kind = 'left' }
    if ($code -eq 3) { $kind = 'failed' }
    return @{ Kind = $kind; Text = "$text; left on $Node without the cluster's care" }
}

# After the steps of one VM: where it is now, by its id on this server and on every usable node, and
# the final result of its entry and of its row in the end table.
function Complete-MoveIn {
    param($Run, $Ctx)
    $out = Get-MoveFlowOutcome -Ctx $Ctx
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Run.Nodes
    $places = @(Get-MovePlaces -Where $where)
    if (@($where.Unread).Count -gt 0 -or $places.Count -ne 1) { Close-MoveInUnclear -Run $Run -Ctx $Ctx -Out $out -Where $where; return }
    if ($where.Here) { Close-MoveInHere -Run $Run -Ctx $Ctx -Out $out; return }
    Close-MoveInOnNode -Run $Run -Ctx $Ctx -Out $out -Node $places[0]
}

# Flow I. Returns the exit code of the run over its VMs (Get-MoveRunExit), or 1 or 2 when it ends
# before the first VM.
function Invoke-MoveIn {
    param($Run)
    Write-Title 'Move VMs from the cluster to this server'
    $gate = Get-MoveFlowStart -Run $Run -In $true
    if ($gate -ne 0) { return $gate }
    $list = Get-MoveInList -Run $Run
    Write-MoveLists -Can $list.Can -Cannot $list.Cannot -Warn $list.Warn
    Write-Line 'INFO' 'The list is read now from the cluster: it is the list of the report as it is at this moment.'
    if ($Run.Cloud.State -ne 'no') { Write-Line 'INFO' 'Each VM you mark is confirmed on its own: this server cannot see which VMs were made in Azure.' }
    $mark = @{ Rows = $list.Can; Blocked = $list.Cannot; Warn = $list.Warn; Budget = (New-MoveBudget -Target $list.Target) }
    $pick = Select-MoveVMs @mark -Title 'Move VMs from the cluster to this server'
    if ($pick.Code -ne 0) { return $pick.Code }
    Set-MoveRunLive -Run $Run -Rows $pick.Rows
    $kinds = Confirm-MoveInSwitchKinds -Run $Run -Rows $pick.Rows
    if ($kinds.Code -ne 0) { return $kinds.Code }
    $Run.InSwitches = $kinds.Value
    $back = Confirm-MoveInCardsBack -Run $Run -Rows $pick.Rows
    if ($back.Code -ne 0) { return $back.Code }
    $Run.InBack = $back.Value
    foreach ($row in @($pick.Rows)) { Invoke-MoveInVM -Run $Run -Row $row }
    Write-MoveEndTable -Run $Run
    return (Get-MoveRunExit -Run $Run)
}
