# The check steps of phase 5 (I.1, O.1, T.1): they run the check (MoveCheck.ps1) and say what it
# found: the plan in INFO lines, what to look at in WARN lines, each reason that stops the move in a
# FAIL line. They change nothing.

# The VLANs that this server's own network carries (its management cards), in words; none when
# they cannot be read.
function Get-MoveHostVlans {
    try { $all = @(Get-VMNetworkAdapterVlan -ManagementOS -ErrorAction Stop) } catch { return @() }
    $found = @()
    foreach ($v in $all) {
        if ("$($v.OperationMode)" -eq 'Access' -and [int]$v.AccessVlanId -gt 0) { $found += "VLAN $([int]$v.AccessVlanId)" }
        elseif ("$($v.OperationMode)" -eq 'Untagged' -or "$($v.OperationMode)" -eq 'Access') { $found += 'untagged' }
    }
    return @($found | Select-Object -Unique)
}

# The WARN line for a VLAN of a VM's cards that has not carried a VM to this server yet.
function Get-MoveVlanWarning {
    param([string]$Vlan, [string]$Name)
    $must = 'the switch ports of this server must carry it, or the VM loses its network here.'
    if ($Vlan -eq 'not read') { return "The VLAN of a card of $Name could not be read: whether the switch ports of this server carry it is not known." }
    if ($Vlan -eq 'trunk') { return "A card of $Name is a trunk, and its VLANs are not read: $($must -replace 'carry it', 'carry them')" }
    return "$Vlan, on a card of $Name, has not carried a VM to this server yet: $must"
}

# The notes of a move from the cluster: a VLAN of its cards that has not carried a VM to this
# server yet, and what a start here does to its processor features (a restart, for a VM that runs).
function Write-MoveInNotes {
    param($Ctx)
    $carried = @(Get-MoveCarriedVlans -Record $Ctx.Run.Record) + @(Get-MoveHostVlans)
    $new = @($Ctx.Row.cards | Where-Object { $_ -and "$($_.Switch)" -and $carried -notcontains "$($_.Vlan)" } | ForEach-Object { "$($_.Vlan)" } |
            Select-Object -Unique)
    foreach ($vlan in $new) { Write-Line 'WARN' (Get-MoveVlanWarning -Vlan $vlan -Name $Ctx.Name) }
    if ($Ctx.Row.compat -eq $true -and "$($Ctx.Row.compatMode)" -eq 'MinimumFeatureSet') { return }
    $once = "Once $($Ctx.Name) is started on this server"
    if ("$($Ctx.Row.state)" -eq 'Running') { $once = "Once $($Ctx.Name) is shut down and started again on this server" }
    Write-Line 'INFO' ("$once, it may take processor features the cluster's nodes lack. A move back while it runs is then refused, and it can go " +
        'back only shut down.')
}

# A move by copy: a planned VM of its id at the destination (a copy read there before and never imported)
# is named at the check, with the question that the move step then asks (Confirm-MoveCopyPlanned): before
# the shut-down of a VM that runs, before the copy of a VM that is off.
function Write-MovePlannedNote {
    param($Ctx)
    if ("$($Ctx.Plan.Method)" -ne 'copy') { return }
    $to = Get-MoveSideText -Plan $Ctx.Plan -Side 'to'
    $before = 'before the copy'
    if ("$($Ctx.Plan.Vm.State)" -eq 'Running') { $before = 'before the shut-down' }
    try { $planned = Get-MovePlannedVM -Id "$($Ctx.Id)" -Fqdn (Get-MoveCopyFqdn -Plan $Ctx.Plan -Side 'to') }
    catch {
        Write-Line 'INFO' ("Whether Hyper-V holds a planned VM of $($Ctx.Name) on $to could not be read now ($((Get-MoveErrorLine $_).TrimEnd('.'))): " +
            "the move step reads it again $before.")
        return
    }
    if (-not $planned) { return }
    Write-Line 'INFO' ("A planned VM of $($Ctx.Name) is on $to (a copy read there before and never imported): the move step asks to discard it " +
        "$before.")
}

# The notes of a move: no test VM was moved between the node and this server (not said while the
# test VM of the proof itself moves), and whether the VM answers a ping now (Ctx.Answer: the verify
# checks it again after the move).
function Write-MovePathNotes {
    param($Ctx)
    # The record may name a node by its full name or its short one: the short names are compared, case ignored.
    $carried = @(Get-MoveCarriedNodes -Record $Ctx.Run.Record | ForEach-Object { (Get-MoveShortName -Name "$_").ToUpperInvariant() })
    if (-not $Ctx.Run.Proving -and $carried -notcontains (Get-MoveShortName -Name "$($Ctx.Node.Name)").ToUpperInvariant()) {
        Write-Line 'WARN' "No test VM was moved between $($Ctx.Node.Name) and this server yet: the path with it is not proven"
    }
    $Ctx.Answer = Get-MoveGuestAnswer -Row $Ctx.Row
    if ($Ctx.Answer) { Write-Line 'INFO' "$($Ctx.Name) answers a ping at $($Ctx.Answer) now: step Verify asks it again after the move." }
    else { Write-Line 'INFO' "$($Ctx.Name) does not answer a ping now, or reports no address: its network is not checked after the move." }
}

# The lines of a check: the plan (INFO), its warnings (WARN), a planned VM in the way of a copy, and
# the notes of the way.
function Write-MoveCheckLines {
    param($Ctx, [string]$Id)
    if (-not $Ctx.Plan) { return }
    $group = $null
    if ($Id -eq 'I.1') { $group = $Ctx.Group }
    foreach ($line in @(Get-MovePlanLines -Plan $Ctx.Plan -Group $group -Target $Ctx.Target)) { Write-Line 'INFO' $line }
    foreach ($line in @(Get-MovePlanWarnings -Plan $Ctx.Plan -Target $Ctx.Target)) { Write-Line 'WARN' $line }
    Write-MovePlannedNote -Ctx $Ctx
    if ($Id -eq 'I.1') { Write-MoveInNotes -Ctx $Ctx }
    if ($Id -ne 'T.1') { Write-MovePathNotes -Ctx $Ctx }
}

# The proof is of a move while the VM runs: a test VM that is not Running stops it.
function Add-MoveTestRunning {
    param($Ctx)
    if (-not $Ctx.Row -or "$($Ctx.Row.state)" -eq 'Running') { return }
    $Ctx.Blocked = @(@($Ctx.Blocked) + ("$($Ctx.Name) is $($Ctx.Row.state): the proof is of a move while the VM runs. Start it (Start-VM -Name " +
            "$(Get-MoveQuoted $Ctx.Name); it needs no operating system for this) and choose 'Prove the path' again."))
}

# Runs the check of a step (I.1, O.1, T.1) and writes what it found. An error of a read stops the
# move as a reason of its own: the check never passes on what it could not read. T.1 throws when
# something stops the proof.
function Invoke-MoveCheck {
    param($Ctx, [string]$Id)
    try {
        if ($Id -eq 'I.1') { Read-MoveInCheck -Ctx $Ctx -Before (Get-MoveHomeEntry -Record $Ctx.Run.Record -Id $Ctx.Id) -WithRole }
        elseif ($Id -eq 'T.1') { Read-MoveOutCheck -Ctx $Ctx -Folder $Ctx.Folder; Add-MoveTestRunning -Ctx $Ctx }
        else { Read-MoveOutCheck -Ctx $Ctx }
        Write-MoveCheckLines -Ctx $Ctx -Id $Id
    }
    catch { $Ctx.Blocked = @(@($Ctx.Blocked) + "the check could not be completed: $(Get-MoveErrorLine $_)") }
    foreach ($why in @($Ctx.Blocked)) { Write-Line 'FAIL' $why }
    if ($Id -eq 'T.1' -and @($Ctx.Blocked).Count -gt 0) { throw "$(@($Ctx.Blocked).Count) reason(s) stop the proof (the FAIL lines above). Nothing was moved." }
}

# What a check step answers: it is done when it ran; its text says whether something stops the move.
function Get-MoveCheckResult {
    param($Ctx)
    $n = @($Ctx.Blocked).Count
    if ($n -eq 0) { return (New-StepCheck -Ok $true -Good 'nothing stops the move') }
    return (New-StepCheck -Ok $true -Good "$n reason(s) stop the move" -Stops)
}
