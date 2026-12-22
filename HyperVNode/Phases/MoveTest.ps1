# Step 5, flow T: prove the path with the test VM before a VM that matters travels it. A fresh proof
# needs the test VM on this server and the readiness rows that matter here without a FAIL; a proof
# that did not end (the test VM is on a node) needs only that node.

# The readiness rows that a fresh proof judges, by their Check name. 'Sign-in' and the 'Node ...'
# rows are not judged here: the rule of a usable node covers them.
$script:MoveTestChecks = @('Configuration version', 'Processor compatibility', 'No ISO attached', 'No checkpoints', 'No pass-through devices',
    'Switch name', 'Live migration on', 'Transport SMB', 'Migration network', 'Firewall', 'Destination answers')

# The readiness report of the test VM and of this server, judged by the rows that matter for the
# proof. Returns $null to go on, or 1 after the rows are shown when one of them is a FAIL.
function Test-MoveTestReady {
    param($Cfg)
    $rows = @(Get-ReadinessReport $Cfg)
    $judged = { param($r) $script:MoveTestChecks -contains "$($r.Check)" -or "$($r.Check)" -like 'All files on *' }
    foreach ($r in @($rows | Where-Object { $_.Result -eq 'FAIL' -and -not (& $judged $_) })) {
        Write-Line 'INFO' "Readiness row '$($r.Check)' says FAIL ($($r.Detail)); step 5 judges the nodes by its own rule."
    }
    if (@($rows | Where-Object { $_.Result -eq 'FAIL' -and (& $judged $_) }).Count -eq 0) { return $null }
    $null = Write-Readiness $rows
    return 1
}

# The context of the proof.
function New-MoveTestCtx {
    param($Run, $Vm, $Node)
    $ctx = New-MoveCtx -Run $Run -Way 'test to the cluster' -Row @{ id = "$($Vm.VMId)"; name = "$($Vm.Name)"; clustered = $false } -Node $Node
    $ctx.Vm = $Vm
    return $ctx
}

# The place of a fresh proof: the node, the volume, a switch for each switch of the test VM's cards
# that the node lacks, and the folder <volume>\HVNode-PathTest\<folder name of the VM>. Returns
# @{ Code; Place; Folder }.
function Select-MoveTestPlace {
    param($Run, $Vm)
    $node = Select-MoveNode -Nodes $Run.Nodes
    if ($node.Code -ne 0) { return @{ Code = $node.Code } }
    $volume = Select-MoveVolume -Fqdn "$($node.Value.Fqdn)" -Cluster $Run.ClusterAddress -Nodes @($Run.Link.Nodes).Count
    if ($volume.Code -ne 0) { return @{ Code = $volume.Code } }
    $wanted = @(Get-MoveCards -Vm $Vm | ForEach-Object { "$($_.Switch)" } | Where-Object { $_ })
    $switches = Select-MoveSwitches -Node $node.Value -Wanted $wanted
    if ($switches.Code -ne 0) { return @{ Code = $switches.Code } }
    $name = Get-MoveFolderName -Name "$($Vm.Name)" -Id "$($Vm.VMId)"
    $place = @{ Node = $node.Value; Volume = $volume.Value; Switches = $switches.Value; All = @($volume.All) }
    return @{ Code = 0; Place = $place; Folder = "$("$($volume.Value.Path)".TrimEnd('\'))\HVNode-PathTest\$name" }
}

# The proof first finds how this pair of servers moves a VM: by copy when the node of the proof
# ($Node) and this server run two editions of Windows (their edition numbers say so: Hyper-V is not
# asked, Move/Pair.ps1), else Hyper-V is asked whether it moves a VM directly at all (the probe:
# Test-MovePairCopy); the answer is kept in the run and written with the proof. Then the live
# question, when the test VM runs, in the words that fit. Returns $null to go on, or 2 after a no.
function Confirm-MoveTestLive {
    param($Run, $Vm, [string]$To, [string]$Folder, $Node = $null)
    # the test VM is the wizard's own: after each leg of its trip its old copy goes, so that the way back is free
    $Run.Keep = $false
    if ($Node -and $Node.TwoEditions) { $Run.Method = 'copy'; Write-Line 'INFO' $script:MoveEditionsCopyLine }
    elseif (Test-MovePairCopy -Vm $Vm -To $To -Folder $Folder) { $Run.Method = 'copy'; Write-Line 'INFO' $script:MovePairCopyLine }
    else { $Run.Method = 'live' }
    $Run.Live = Confirm-LiveMoves -Rows @([pscustomobject]@{ state = "$($Vm.State)" }) -Copy:($Run.Method -eq 'copy')
    if ($Run.Live -eq 'yes') { $Run.LiveAt = Get-TimeStamp }
    if ($Run.Live -ne 'no') { return $null }
    Write-Line 'INFO' 'Nothing was moved.'
    return 2
}

# A fresh proof: the test VM on this server (exactly one VM of its name), the readiness rows, the
# place and the live question. Returns @{ Code; Resume; Ctx }.
function Get-MoveTestFresh {
    param($Run)
    $name = "$($Run.Cfg.VMName)"
    try { $vms = @(Get-VM -ErrorAction Stop | Where-Object { "$($_.Name)" -eq $name }) }
    catch { Write-Line 'FAIL' "The VMs of this server could not be read ($(Get-MoveErrorLine $_)). Nothing was moved."; return @{ Code = 1 } }
    if ($vms.Count -ne 1) {
        $said = "There is no VM named $name on this server: step 1 builds it."
        if ($vms.Count -gt 1) { $said = "There are $($vms.Count) VMs named $name on this server: the proof needs exactly one." }
        Write-Line 'FAIL' "$said Nothing was moved."
        return @{ Code = 1 }
    }
    $stop = Test-MoveTestReady -Cfg $Run.Cfg
    if ($null -ne $stop) { return @{ Code = $stop } }
    $spot = Select-MoveTestPlace -Run $Run -Vm $vms[0]
    if ($spot.Code -ne 0) { return @{ Code = $spot.Code } }
    $stop = Confirm-MoveTestLive -Run $Run -Vm $vms[0] -To "$($spot.Place.Node.Fqdn)" -Folder "$($spot.Folder)" -Node $spot.Place.Node
    if ($null -ne $stop) { return @{ Code = $stop } }
    $ctx = New-MoveTestCtx -Run $Run -Vm $vms[0] -Node $spot.Place.Node
    $ctx.Place = $spot.Place
    $ctx.Folder = $spot.Folder
    return @{ Code = 0; Resume = $false; Ctx = $ctx }
}

# A proof that did not end: the test VM is on a usable node. Its role is read; the live question is
# asked when it runs (the way back moves it). Returns @{ Code; Resume; Ctx }.
function Get-MoveTestResume {
    param($Run, $Trip, [string]$NodeName)
    $node = @($Run.Nodes | Where-Object { "$($_.Name)" -eq $NodeName })[0]
    $vm = Get-MoveVM -Id "$($Trip.id)" -Fqdn "$($node.Fqdn)"
    $role = Get-MoveRoleState -Cluster $Run.ClusterAddress -Id "$($Trip.id)" -Vm $vm
    if ($role.State -eq 'unknown') {
        Write-Line 'FAIL' "Whether the cluster cares for the test VM could not be read: $($role.Why). Nothing was moved."
        return @{ Code = 1 }
    }
    Write-Line 'INFO' "The test VM is on $NodeName since $($Trip.at), from a proof that did not end: the tasks still to do run now."
    $back = Get-HostMoveFolder -Cfg $Run.Cfg -Row @{ name = "$($vm.Name)"; id = "$($Trip.id)" } -Wish "$($Trip.fromFolder)"
    $stop = Confirm-MoveTestLive -Run $Run -Vm $vm -To $Run.HostFqdn -Folder $back -Node $node
    if ($null -ne $stop) { return @{ Code = $stop } }
    $ctx = New-MoveTestCtx -Run $Run -Vm $vm -Node $node
    $ctx.Trip = $Trip; $ctx.Role = $role; $ctx.Group = $role.Group
    return @{ Code = 0; Resume = $true; Ctx = $ctx }
}

# Closes an open trip whose test VM is on this server alone: in a session that can ask, a trip still
# 'moving' becomes 'not moved: ...' with what the record shows of its copy (Get-MoveCopyHereWords).
function Close-MoveTestTrip {
    param($Run, $Trip)
    if ("$($Trip.result)" -ne 'moving' -or -not (Test-CanAsk)) { return }
    $Trip.result = (Get-MoveCopyHereWords -Record $Run.Record -Id "$($Trip.id)" -Way 'to the cluster' -At "$($Trip.at)").Update
    $null = Save-MoveRecord -Record $Run.Record
}

# Where the test VM of an open trip is: on this server (the trip is closed: in a session that can ask
# a trip still 'moving' becomes 'not moved: ...' with what the record shows of its copy,
# Get-MoveCopyHereWords), on one usable node (the proof is unfinished), or neither (FAIL). Returns
# @{ Code; Node }: Code 0 with Node '' for a fresh proof, with the node's name for an unfinished one.
function Find-MoveTestTrip {
    param($Run, $Trip)
    $where = Find-MoveVM -Id "$($Trip.id)" -Nodes $Run.Nodes
    $on = @($where.Nodes)
    if (@($where.Unread).Count -eq 0 -and $where.Here -and $on.Count -eq 0) {
        Close-MoveTestTrip -Run $Run -Trip $Trip
        return @{ Code = 0; Node = '' }
    }
    if (@($where.Unread).Count -eq 0 -and -not $where.Here -and $on.Count -eq 1) { return @{ Code = 0; Node = $on[0] } }
    Write-MoveTripLost -Run $Run -Trip $Trip -Where $where
    return @{ Code = 1; Node = '' }
}

# The FAIL line when the test VM of a proof that did not end is neither on this server alone nor on
# one usable node: the node it went to cannot be used now, or where it was looked for and who was
# not asked.
function Write-MoveTripLost {
    param($Run, $Trip, $Where)
    $gone = @($Run.Others | Where-Object { "$($_.Name)" -ieq "$($Trip.to)" }) | Select-Object -First 1
    if ($gone -and -not $Where.Here -and @($Where.Nodes).Count -eq 0) {
        Write-Line 'FAIL' ("The test VM went to $($gone.Name) in a proof that did not end, and step 5 cannot use that node now ($($gone.Why)). " +
            'Nothing was moved.')
        return
    }
    $others = (@($Run.Others | ForEach-Object { "$($_.Name) ($($_.Why))" }) + @($Where.Unread)) -join ', '
    if (-not $others) { $others = 'none' }
    Write-Line 'FAIL' ("The test VM of a proof that did not end is $(Get-MoveWhereText -Where $Where); it was looked for on " +
        "this server and on the usable nodes; not asked: $others. Nothing was moved.")
}

# The start of the proof: the account, then a proof that did not end, else a fresh one. Returns
# @{ Code; Resume; Trip; Vm; Node; Ctx }: Code 0 to run the tasks, else the exit code.
function Get-MoveTestStart {
    param($Run)
    if ($Run.Account.Why) { Write-MoveAccountFail -Run $Run; return @{ Code = 1 } }
    $trip = Get-MoveTestTrip -Record $Run.Record
    $found = @{ Code = 0; Node = '' }
    if ($trip) { $found = Find-MoveTestTrip -Run $Run -Trip $trip }
    if ($found.Code -ne 0) { return @{ Code = $found.Code } }
    $start = $null
    if ($found.Node) { $start = Get-MoveTestResume -Run $Run -Trip $trip -NodeName $found.Node }
    else { $start = Get-MoveTestFresh -Run $Run }
    if ($start.Code -ne 0) { return $start }
    $start.Trip = $start.Ctx.Trip; $start.Vm = $start.Ctx.Vm; $start.Node = $start.Ctx.Node
    return $start
}

# Where the test VM of a proof that did not end is, read now by its id (the cluster may have moved it
# to another node), as the WARN line of the end: the node that alone holds it, this server, a twin,
# or that it was not found on one node alone. $Stop: task T.5 was answered no (or refused a test VM
# that does not run or is not on its node), so it keeps its cluster role; $Also ends the line on one
# node then. $Stayed: task T.2 failed, so a test VM on this server never left it.
function Get-MoveTestLeftText {
    param($Ctx, [bool]$Stop, [bool]$Stayed, [string]$Also = '')
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    $on = @($where.Nodes)
    $node = "$($Ctx.Node.Name)"
    $clear = (@($where.Unread).Count -eq 0)
    if ($where.Here -and $on.Count -eq 0 -and ($clear -or $Stayed)) {
        $unread = @($where.Unread) -join ', '
        if (-not $clear) { return "The test VM is on this server, and $unread could not be asked: choose 'Prove the path' again once every node answers." }
        if ($Stayed) { return "The test VM stayed on this server: choose 'Prove the path' again for a new proof." }
        return "The test VM is on this server again, but the proof did not end: choose 'Prove the path' again for a new proof."
    }
    $places = @(Get-MovePlaces -Where $where)
    if ($clear -and $places.Count -gt 1) {
        return "The test VM is registered $(Get-MovePlacesText -Places $places): a twin. Two copies of one VM must never run."
    }
    if (-not $clear -or $where.Here -or $on.Count -ne 1) {
        $others = (@($Ctx.Run.Others | ForEach-Object { "$($_.Name) ($($_.Why))" }) + @($where.Unread)) -join ', '
        if (-not $others) { $others = 'none' }
        return ("The test VM was not found on one node alone: it is $(Get-MoveWhereText -Where $where); not asked: " +
            "$others. 'Prove the path' brings it back once it is on one usable node.")
    }
    $moved = ($on[0] -ne $node)
    $next = "The next 'Prove the path' starts at task T.5.$Also"
    if ($Stop -and $moved) { return "The test VM is on $($on[0]) now, not on $node, under the cluster's care. $next" }
    if ($Stop) { return "The test VM stays on $node under the cluster's care. $next" }
    if ($moved) { return "The test VM is on $($on[0]) now, not on ${node}: choose 'Prove the path' again to bring it back." }
    return "The test VM is still on ${node}: choose 'Prove the path' again to bring it back."
}

# The lines after the tasks of the proof: where the test VM is left when the proof did not end (read
# now, never taken from the node the proof started on; also after a T.2 that failed, whether or not
# Move-VM moved the VM before it failed), and what a failed care means for flow I. A T.5 that refused
# the test VM with nothing changed (Ctx.CareKept) counts as a no at T.5 here.
function Write-MoveTestEnd {
    param($Ctx, [object[]]$Rows)
    $result = @{}
    foreach ($row in @($Rows)) { $result["$($row.Id)"] = "$($row.Result)" }
    $failed = ($result['T.2'] -eq 'FAIL')
    $out = ($result['T.2'] -eq 'OK' -or -not $result.ContainsKey('T.2') -or $failed)
    $kept = ($result['T.5'] -eq 'FAIL' -and "$($Ctx.CareKept)")
    $stop = ($result['T.5'] -eq 'STOP' -or $kept)
    $also = ''
    if ($kept -and "$($Ctx.CareKept)" -eq 'off') { $also = ' Start it there first (Start-VM).' }
    if ($stop -or ($Ctx.Trip -and $out -and "$($result['T.6'])" -ne 'OK')) {
        Write-Line 'WARN' (Get-MoveTestLeftText -Ctx $Ctx -Stop $stop -Stayed $failed -Also $also)
    }
    $proof = $Ctx.Run.Record.Proof
    if ($result['T.7'] -eq 'OK' -and "$($proof.care)" -eq 'failed') {
        Write-Line 'WARN' "Flow I does not take a VM's cluster role away on this cluster: $($proof.careWhy)."
    }
}

# Flow T. Returns the exit code of its tasks (or of its start): 1 when no task failed or was declined
# but the proof was not written (the tasks that move were left out).
function Invoke-MoveTest {
    param($Run)
    Write-Title 'Prove the path with the test VM'
    $start = Get-MoveTestStart -Run $Run
    if ($start.Code -ne 0) { return $start.Code }
    $title = 'Prove the path with the test VM'
    if ($start.Resume) { $title = 'Prove the path: bring the test VM back' }
    $flow = Invoke-FlowSteps -Title $title -Steps (Get-MoveTestSteps -Ctx $start.Ctx -Resume $start.Resume) -Ctx $start.Ctx
    Write-MoveTestEnd -Ctx $start.Ctx -Rows $flow.Rows
    $verify = @($flow.Rows | Where-Object { $_.Id -eq 'T.7' }) | Select-Object -First 1
    if ($flow.Exit -eq 0 -and "$($verify.Result)" -ne 'OK') { return 1 }
    return $flow.Exit
}
