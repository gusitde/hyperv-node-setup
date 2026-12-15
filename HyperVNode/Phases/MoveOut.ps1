# Phase 5, flow O: VMs from this server to the cluster. The VMs are marked, never typed; the place
# (node, volume, switches) is chosen once for all of them; each marked VM is checked, explained and
# asked on its own, one at a time (steps O.1 to O.4). A VM that arrives on a node without the
# cluster's care is said so, in the run and in the end table.

# The cluster side as one destination for the list: the VMs of every usable node (twins and names),
# and the configuration versions that any destination node runs. What could not be read is kept.
function Get-MoveClusterSide {
    param($Run)
    $t = New-MoveTarget -Side 'cluster' -Label $Run.Cluster -Fqdn '' -Versions @() -FreeGB $null -FreeMemoryGB $null -Rows @()
    foreach ($node in @($Run.Nodes)) {
        $fqdn = "$($node.Fqdn)"
        $t.Rows = @($t.Rows) + @(Invoke-MoveRead -Target $t -What "the list of the VMs of $($node.Name)" -Read { Get-MoveNames -Fqdn $fqdn })
        if (-not (Get-NodeDestinationWhy -Node $node)) { $t.Versions = @($t.Versions) + @($node.Facts.Versions) }
    }
    $t.Versions = @($t.Versions | Where-Object { $_ } | Select-Object -Unique)
    return $t
}

# The VMs of this server, judged against the cluster side, each with where the record says it came
# from. Returns @{ Code; Can; Cannot; Warn }: Code 1 after the FAIL line when the VMs cannot be read.
# Cannot holds the VMs with a critical finding, Warn the VMs of Can with a warning (Move/Critical.ps1).
# A VM with an entry that an earlier run left open is never offered for marking.
function Get-MoveOutList {
    param($Run)
    try { $rows = @(Get-MoveRows -Fqdn '' -Side 'host' -Label $Run.HostLabel) }
    catch {
        Write-Line 'FAIL' "The VMs of this server could not be read ($(Get-MoveErrorLine $_)). Nothing was moved."
        return @{ Code = 1; Can = @(); Cannot = @(); Warn = @() }
    }
    $side = Get-MoveClusterSide -Run $Run
    Write-Line 'INFO' "The test VM $($Run.Cfg.VMName) of this server is not listed: it is no VM of the cluster."
    $out = @{ Code = 0; Can = @(); Cannot = @(); Warn = @() }
    $test = @(Get-MoveTestIds -Run $Run -HostRows $rows)
    $open = Get-MoveOpenById -Record $Run.Record
    foreach ($row in @($rows | Where-Object { -not (Test-MoveIsTestVM -Ids $test -Row $_) })) {
        $origin = Get-MoveOrigin -Record $Run.Record -Id "$($row.id)"
        if ($origin) { $row | Add-Member -NotePropertyName note -NotePropertyValue "came from $($origin.from), $($origin.fromFolder)" -Force }
        $left = "$(Get-MoveOpenBlocker -Open $open -Row $row)"
        $why = @(@($left) + @(Get-MoveVMBlockers -Row $row -Target $side) + @(Get-MoveRoomBlockers -Row $row -Target $side) | Where-Object { $_ })
        $why += @(Get-MoveTwinBlockers -Row $row -Target $side -Where $null)
        if (Test-ClusterLinkTwoEditions -Link $Run.Link) { $why += @(Get-MoveCopyParentBlockers -Row $row) }
        Add-MoveListRow -Out $out -Row $row -Parts (Split-MoveReasons -Row $row -Target $side -Open $left -All $why)
    }
    return $out
}

# The place on the cluster, once for all marked VMs: the node (one that can take a VM from here), the
# volume (a workload volume), and a switch of that node for each switch name that a card of a marked
# VM wants and the node lacks. Returns @{ Code; Node; Volume; Switches; All }: All is every volume
# that the cluster listed (the folder a VM came from may lie on another workload volume).
function Select-MoveOutPlace {
    param($Run, [object[]]$Rows)
    $node = Select-MoveNode -Nodes $Run.Nodes
    if ($node.Code -ne 0) { return @{ Code = $node.Code } }
    $volume = Select-MoveVolume -Fqdn "$($node.Value.Fqdn)" -Cluster $Run.ClusterAddress -Nodes @($Run.Link.Nodes).Count
    if ($volume.Code -ne 0) { return @{ Code = $volume.Code } }
    $switches = Select-MoveSwitches -Node $node.Value -Wanted @(Get-MoveWantedSwitches -Record $Run.Record -Rows $Rows)
    if ($switches.Code -ne 0) { return @{ Code = $switches.Code } }
    return @{ Code = 0; Node = $node.Value; Volume = $volume.Value; Switches = $switches.Value; All = @($volume.All) }
}

# The steps of one VM from this server to the cluster.
function Get-MoveOutSteps {
    param($Ctx)
    return @((New-MoveCheckStep -Id 'O.1' -Ctx $Ctx), (New-MoveGoStep -Id 'O.2' -Ctx $Ctx), (New-MoveCareOnStep -Id 'O.3' -Ctx $Ctx),
        (New-MoveVerifyStep -Id 'O.4' -Ctx $Ctx))
}

# One marked VM: not started when the list has ended, not moved when it ran at the marking and the
# live question was answered no; else its steps, then Complete-MoveOut.
function Invoke-MoveOutVM {
    param($Run, $Row, $Place)
    $name = "$($Row.name)"
    if ($Run.Ended) { Add-MoveResult -Run $Run -Name $name -Result "not started: $($Run.Ended)" -On 'this server' -Kind 'notstarted'; return }
    if ($Row.running -and $Run.Live -eq 'no') {
        Add-MoveResult -Run $Run -Name $name -Result 'not moved: live moves declined' -On 'this server' -Kind 'no'
        return
    }
    $ctx = New-MoveCtx -Run $Run -Way 'to the cluster' -Row $Row -Node $Place.Node
    $ctx.Place = $Place
    $flow = Invoke-FlowSteps -Title "Move $name to the cluster" -Steps (Get-MoveOutSteps -Ctx $ctx) -Ctx $ctx
    $ctx.Rows = @($flow.Rows)
    Complete-MoveOut -Run $Run -Ctx $ctx
}

# Why a VM that arrived on the cluster ($Node: the node it is on) has no role, and whether its entry
# stays open for the next start of phase 5 ('Finish what was left'). @{ Why; Open }. Closed only
# after a plain no to step O.3, and when this server makes no role because its Windows is older than
# the cluster's (O.3 not offered, or not reached: the role is then not made from here at all, and
# the reason names the command for the node); open when O.3 failed, did not run, or the role cannot
# be read.
function Get-MoveOutNoCare {
    param($Ctx, $Role, [string]$Node = '')
    if ($Role.State -eq 'unknown') { return @{ Why = "whether the cluster cares for it could not be read: $($Role.Why)"; Open = $true } }
    $row = @($Ctx.Rows | Where-Object { $_.Id -eq 'O.3' }) | Select-Object -First 1
    $result = "$($row.Result)"
    if (-not $row -or $result -eq 'LEFT') {
        $gap = Get-MoveCareGapText -Run $Ctx.Run -Id $Ctx.Id -Node $Node
        if ($gap) { return @{ Why = "step O.3 did not run; $gap"; Open = $false } }
        return @{ Why = 'step O.3 did not run'; Open = $true }
    }
    if ($result -eq 'FAIL') { return @{ Why = "step O.3 failed: $($row.Detail)"; Open = $true } }
    if ($result -eq 'OK') { return @{ Why = 'step O.3 made its role, but the cluster has no role for it now'; Open = $true } }
    if (-not $row.Detail) { return @{ Why = 'step O.3 was declined'; Open = $false } }
    return @{ Why = "step O.3 was not offered: $($row.Detail)"; Open = (-not $Ctx.CareGap) }
}

# The WARN line for a VM that arrived on a node without the cluster's care, and, when its entry stays
# open, what the next start of phase 5 does about it.
function Write-MoveOutNoCare {
    param($Ctx, [string]$Node, $Care, $Role)
    if ($Role.State -eq 'unknown') { Write-MoveCareUnread -Name $Ctx.Name -Node $Node -Why $Role.Why; return }
    $said = ("$($Ctx.Name) is on $Node WITHOUT the cluster's care ($($Care.Why)): the cluster does not restart it when its node fails, and an " +
        'update run does not take it along')
    if ($Care.Open) { $said += ". Start phase 5 again: it offers 'Finish what was left' for it." }
    Write-Line 'WARN' $said
}

# Flow O, a VM found on one node alone without a cluster role while another computer could not be
# asked: when its entry is closed by Get-MoveOutNoCare (a plain no at O.3, or this server makes no
# role), the WARN line gives that reason and the entry is closed as anywhere else. Returns $true
# then; $false when the entry stays open (the caller says why the role is not made now).
function Close-MoveOutDeclined {
    param($Ctx, [string]$Node, $Role)
    $care = Get-MoveOutNoCare -Ctx $Ctx -Role $Role -Node $Node
    if ($care.Open) { return $false }
    Write-MoveOutNoCare -Ctx $Ctx -Node $Node -Care $care -Role $Role
    if ($Ctx.Entry) { $Ctx.Entry.result = "moved, without the cluster's care: $($care.Why)" }
    return $true
}

# The VM is on a node after its flow: 'role made' when the cluster cares for it. Else a WARN line (it
# ends the list), and the entry says 'moved, without the cluster's care: <why>' after a plain no or
# when this server makes no role (its Windows is older than the cluster's), or stays 'moved' (open)
# with the reason in its note, so that the next start offers 'Finish what was left'.
function Close-MoveOutOnNode {
    param($Run, $Ctx, $Out, [string]$Node)
    $role = Read-MoveRoleOnNode -Run $Run -Ctx $Ctx -Node $Node
    $kind = 'moved'; $text = Get-MoveDoneWord -Ctx $Ctx
    if ($Out.Kind -eq 'failed') { $kind = 'failed'; $text = $Out.Text }
    $result = 'role made'; $note = ''
    if ($role.State -ne 'role') {
        $care = Get-MoveOutNoCare -Ctx $Ctx -Role $role -Node $Node
        Write-MoveOutNoCare -Ctx $Ctx -Node $Node -Care $care -Role $role
        $result = "moved, without the cluster's care: $($care.Why)"
        if ($care.Open) { $result = 'moved'; $note = "without the cluster's care: $($care.Why)" }
        if ($kind -ne 'failed') { $kind = 'left' }
        if (-not $care.Open) { $Run.NoCare = @($Run.NoCare) + @($Ctx.Name) }
        $left = "left on $Node without the cluster's care"
        if ($role.State -eq 'unknown') { $left = "left on $Node, perhaps without the cluster's care" }
        $text = "$text; $left"
    }
    if ($Ctx.Entry) {
        $Ctx.Entry.result = $result; $Ctx.Entry.net = $Ctx.Net
        if ($note) { $Ctx.Entry.note = $note }
        $null = Save-MoveRecord -Record $Run.Record
    }
    Add-MoveResult -Run $Run -Name $Ctx.Name -Result $text -On $Node -Seconds $Ctx.Seconds -Kind $kind -Took (Get-MoveTookWords -Ctx $Ctx)
    $Run.CardNotes = @($Run.CardNotes) + @(Get-MoveCardFates -Plan $Ctx.Plan)
}

# After the steps of one VM: where it is now, by its id here and on every usable node, and the final
# result of its entry and of its row in the end table.
function Complete-MoveOut {
    param($Run, $Ctx)
    $out = Get-MoveFlowOutcome -Ctx $Ctx
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Run.Nodes
    $places = @(Get-MovePlaces -Where $where)
    if (@($where.Unread).Count -gt 0 -or $places.Count -ne 1) { Close-MoveInUnclear -Run $Run -Ctx $Ctx -Out $out -Where $where; return }
    if (-not $where.Here) { Close-MoveOutOnNode -Run $Run -Ctx $Ctx -Out $out -Node $places[0]; return }
    $kind = $out.Kind; $text = $out.Text
    if ($kind -eq 'moved') { $kind = 'failed'; $text = 'not moved: it is still on this server' }
    if ($Ctx.Entry) { $Ctx.Entry.result = "not moved: $text"; $null = Save-MoveRecord -Record $Run.Record }
    Add-MoveResult -Run $Run -Name $Ctx.Name -Result $text -On 'this server' -Kind $kind
}

# The lines before the marking of flow O: the account, the cloud layer, and step O.3 when it will not
# be offered.
function Write-MoveOutNotes {
    param($Run)
    if ($Run.Account.Why) {
        Write-Line 'INFO' ("Your account $(Get-CurrentAccount) $($Run.Account.Why). A move that this server starts for a VM of its own does not need " +
            'the node to act for your account: this flow runs.')
    }
    if ($Run.Cloud.State -ne 'no') { Write-Line 'INFO' 'A VM that arrives on this cluster is a plain Hyper-V VM for Azure: Azure does not show it.' }
    if ($Run.Gap -and -not ((Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster) -and "$($Run.Record.Proof.care)" -eq 'proven')) {
        Write-Line 'WARN' ("Step O.3 is not offered: each VM arrives without the cluster's care, and the list ends after the first one. Prove the path " +
            'with its care steps first, or run the command that the step shows on a node.')
    }
}

# Flow O. Returns the exit code of the run over its VMs (Get-MoveRunExit), or the code that ends it
# before the first VM.
function Invoke-MoveOut {
    param($Run)
    Write-Title 'Move VMs from this server to the cluster'
    $gate = Get-MoveFlowStart -Run $Run
    if ($gate -ne 0) { return $gate }
    $list = Get-MoveOutList -Run $Run
    if ($list.Code -ne 0) { return $list.Code }
    Write-MoveLists -Can $list.Can -Cannot $list.Cannot -Warn $list.Warn
    Write-MoveOutNotes -Run $Run
    $pick = Select-MoveVMs -Rows $list.Can -Blocked $list.Cannot -Warn $list.Warn -Title 'Move VMs from this server to the cluster'
    if ($pick.Code -ne 0) { return $pick.Code }
    $place = Select-MoveOutPlace -Run $Run -Rows $pick.Rows
    if ($place.Code -ne 0) { return $place.Code }
    Set-MoveRunLive -Run $Run -Rows $pick.Rows
    foreach ($row in @($pick.Rows)) { Invoke-MoveOutVM -Run $Run -Row $row -Place $place }
    Write-MoveEndTable -Run $Run
    Set-MoveRunNote -Run $Run
    return (Get-MoveRunExit -Run $Run)
}
