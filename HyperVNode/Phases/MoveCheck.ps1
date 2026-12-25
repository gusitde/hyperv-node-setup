# The check of one move in step 5 (tasks I.1, O.1, T.1, and the plan back of T.6): the VM read
# again by its id, the destination read now, the plan, every blocker and Hyper-V's own check (not
# asked when the node and this server run two editions of Windows: Plan.Editions, Move/Pair.ps1). It
# only reads. What it finds is kept in the context of the VM's flow ($Ctx): Vm, Row, Target, Plan,
# Group and Blocked (the reasons that stop the move, as sentences).

# The processor of one side, read once per run ($Node $null: this server), with the name of its
# computer in Name.
function Get-MoveRunCpu {
    param($Run, $Node)
    $key = ''
    $name = 'this server'
    if ($Node) { $key = "$($Node.Fqdn)"; $name = "$($Node.Name)" }
    if (-not $Run.Cpu.ContainsKey($key)) {
        $cpu = Get-MoveProcessor -Fqdn $key
        $cpu.Name = $name
        $Run.Cpu[$key] = $cpu
    }
    return $Run.Cpu[$key]
}

# The time when repairing Hyper-V's report changed a running VM on this cluster, or ''.
function Get-MoveNoRepair {
    param($Run)
    $repair = $Run.Record.Repair
    if ($repair -and [string]::Equals("$($repair.cluster)", "$($Run.Cluster)", [System.StringComparison]::OrdinalIgnoreCase)) { return "$($repair.at)" }
    return ''
}

# The VM of a move from the cluster, read again by its id: on its node, else on the other usable
# nodes (the cluster may have moved it). Sets Ctx.Vm and Ctx.Node. Returns '' or the reason why it
# cannot be moved from here.
function Find-MoveSourceVM {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if ($vm) { $Ctx.Vm = $vm; return '' }
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    $on = @($where.Nodes)
    if ($on.Count -eq 1 -and -not $where.Here -and @($where.Unread).Count -eq 0) {
        $Ctx.Node = @($Ctx.Run.Nodes | Where-Object { "$($_.Name)" -eq $on[0] })[0]
        $Ctx.Vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
        if ($Ctx.Vm) { return '' }
    }
    $asked = ''
    if (@($where.Unread).Count -gt 0) { $asked = "; not asked: $(@($where.Unread) -join ', ')" }
    $places = Get-MoveWhereText -Where $where
    return "it is not on $($Ctx.Node.Name) any more, and it is not on exactly one usable node: it is $places$asked"
}

# This server as the destination of a move from the cluster: read now, with the switches the
# record says the cards were on here ($Before: the entry of its last way to the cluster, or the trip
# of the test VM), and the settings' switch for a card whose switch this server lacks, or '' where
# the run chose to leave such cards not connected (Run.InSwitches, Confirm-MoveInSwitchKinds).
function Get-MoveInTarget {
    param($Ctx, $Before)
    $t = Get-HostMoveTarget -Cfg $Ctx.Run.Cfg
    $t.Wishes = Get-MoveWishes -Origin $Before
    $t.NoRepair = Get-MoveNoRepair -Run $Ctx.Run
    $chosen = $Ctx.Run.InSwitches
    foreach ($card in @($Ctx.Row.cards | Where-Object { $_ -and "$($_.Switch)" })) {
        $name = "$($card.Switch)"
        if (-not $t.Switch -or @($t.Switches) -contains $name) { continue }
        $t.Chosen[$name] = $t.Switch
        $key = "$($Ctx.Node.Name)|$name"
        if ($chosen -and $chosen.ContainsKey($key)) { $t.Chosen[$name] = "$($chosen[$key])" }
    }
    return $t
}

# A node with the volume of the folder as the destination of a move onto the cluster, read now,
# with the switches chosen in the place and the switches the record says the cards were on there.
function Get-MoveOutTarget {
    param($Ctx, $Volume, $Origin)
    $t = Get-NodeMoveTarget -Node $Ctx.Node -Volume $Volume -Nodes @($Ctx.Run.Link.Nodes).Count
    $t.Wishes = Get-MoveWishes -Origin $Origin
    $t.NoRepair = Get-MoveNoRepair -Run $Ctx.Run
    foreach ($key in @($Ctx.Place.Switches.Keys)) { $t.Chosen["$key"] = "$($Ctx.Place.Switches[$key])" }
    return $t
}

# Whether the folders of the destination may take the files of the VM (Get-MoveFolderTrust): below
# Hyper-V's folder of the settings on this server, below the volume of the plan on a node. Asked only
# when the folder would take the files ($State none or empty): one that holds files or could not be
# looked at stops the move already. The root is kept in the plan (Plan.Root): the move looks at the
# folder again right before it starts (Assert-MoveFolderNow).
function Get-MoveCheckTrust {
    param($Ctx, [string]$FolderFqdn, [string]$State)
    $root = "$($Ctx.Run.Cfg.Root)"
    if ($FolderFqdn) { $root = "$($Ctx.Plan.Volume.Path)" }
    $Ctx.Plan.Root = $root
    if (@('none', 'empty') -notcontains $State) { return @() }
    return @(Get-MoveFolderTrust -Fqdn $FolderFqdn -Path "$($Ctx.Plan.Folder)" -Root $root)
}

# The blockers of a planned move that do not depend on the cluster role: the VM, the processors of
# both sides, the room, twins, the folder at the destination (its files, and who owns the folders of
# its path and whether one leads elsewhere), the cards, the live answer, and the node of the move as
# the cluster shows it now. A folder that holds old files which an earlier move kept is said first,
# with the choice that removes them (Get-MoveKeptBlocker).
function Get-MoveCheckReasons {
    param($Ctx, $FromNode, $ToNode, [string]$FolderFqdn)
    $run = $Ctx.Run
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $run.Nodes
    $files = Get-NodeFolderFiles -Fqdn $FolderFqdn -Path "$($Ctx.Plan.Folder)"
    $trust = @(Get-MoveCheckTrust -Ctx $Ctx -FolderFqdn $FolderFqdn -State $files.State)
    $cpu = @{ From = (Get-MoveRunCpu -Run $run -Node $FromNode); To = (Get-MoveRunCpu -Run $run -Node $ToNode) }
    # A move by copy shuts the VM down and starts it again at the other side: the processors of the two sides do not stop it.
    if ($Ctx.Node -and $Ctx.Node.TwoEditions) { $cpu = $null }
    $found = @(Get-MoveBlockers -Row $Ctx.Row -Target $Ctx.Target -Where $where -FolderState $files.State -FolderFiles $files.Files -Cpu $cpu -Live $run.Live `
            -FolderTrust $trust)
    $node = $FromNode
    if ($ToNode) { $node = $ToNode }
    $now = Get-ClusterNodeNow -Cluster $run.ClusterAddress -Name "$($node.Name)"
    if ($now) { $found += $now }
    $kept = Get-MoveKeptBlocker -Record $run.Record -Folder "$($Ctx.Plan.Folder)" -Fqdn $FolderFqdn
    if ($kept) { $found = @($kept) + @($found) }
    return $found
}

# The cluster role of a VM on a node, read now (Ctx.Role, Ctx.Group), and what in it, in the path
# proof and in the Windows builds stops the move.
function Get-MoveInRoleReasons {
    param($Ctx)
    $run = $Ctx.Run
    $Ctx.Role = Get-MoveRoleState -Cluster $run.ClusterAddress -Id $Ctx.Id -Vm $Ctx.Vm
    $Ctx.Group = $Ctx.Role.Group
    if ($Ctx.Role.State -eq 'unknown') { return @("whether the cluster cares for it could not be read: $($Ctx.Role.Why)") }
    $found = @(Get-MoveRoleBlockers -Group $Ctx.Group -Row $Ctx.Row)
    $found += @(Get-MoveCareBlockers -Group $Ctx.Group -Proof $run.Record.Proof -Gap $run.Gap -Id $Ctx.Id -Accepted ([bool]$run.Unproven))
    if ($Ctx.Group -and $Ctx.ListRow -and -not $Ctx.ListRow.clustered) {
        $found += 'it was not clustered when the list was read and has a cluster role now: choose it again'
    }
    return $found
}

# The check of a move from a node to this server. $Before is the entry that says where the VM was on
# this server before (its folder and switches), or $null. -WithRole reads the cluster role and its
# blockers (task I.1); without it the VM is taken as having no role (the way back of the test VM).
function Read-MoveInCheck {
    param($Ctx, $Before, [switch]$WithRole)
    $run = $Ctx.Run
    $Ctx.Blocked = @()
    $lost = Find-MoveSourceVM -Ctx $Ctx
    if ($lost) { $Ctx.Blocked = @($lost); return }
    $Ctx.Row = Get-MoveRow -Vm $Ctx.Vm -Fqdn "$($Ctx.Node.Fqdn)" -Side 'cluster' -Label "$($Ctx.Node.Name)"
    $Ctx.StateBefore = "$($Ctx.Row.state)"
    $Ctx.Target = Get-MoveInTarget -Ctx $Ctx -Before $Before
    $folder = Get-HostMoveFolder -Cfg $run.Cfg -Row $Ctx.Row -Wish "$($Before.fromFolder)"
    $plan = New-MovePlan -Row $Ctx.Row -Vm $Ctx.Vm -From "$($Ctx.Node.Fqdn)" -FromLabel "$($Ctx.Node.Name)" -To $run.HostFqdn `
        -ToLabel $Ctx.Target.Label -Folder $folder -Switches $Ctx.Target.Chosen
    $plan.Have = @($Ctx.Target.Switches); $plan.Wishes = $Ctx.Target.Wishes; $plan.Keep = [bool]$run.Keep; $plan.Editions = [bool]$Ctx.Node.TwoEditions
    $plan.Back = Get-MoveInBack -Run $run -Id $Ctx.Id; $plan.Run = $run
    $Ctx.Plan = $plan
    $reasons = @(Get-MoveCheckReasons -Ctx $Ctx -FromNode $Ctx.Node -ToNode $null -FolderFqdn '')
    if ($WithRole) { $reasons += @(Get-MoveInRoleReasons -Ctx $Ctx) }
    if ($WithRole -and $Ctx.Group) { $said = Get-MoveRoleProof -Run $run; Test-MovePlan -Plan $plan @said }
    else { Test-MovePlan -Plan $plan }
    $Ctx.Blocked = @(@($reasons) + @($plan.Refused) | Where-Object { $_ })
}

# The check of a move from this server to a node (Ctx.Node, with the place in Ctx.Place). The
# folder is the one the VM came from when the record says so, the VM left this cluster, and it lies on a
# workload volume, else a new one on the chosen volume ($Folder: given for the test VM). A VM that came from
# another cluster has no place here: the volumes of two clusters have the same paths as a rule (Azure Local
# names them UserStorage_1, UserStorage_2 and so on), and the chosen volume is the one that was meant.
function Read-MoveOutCheck {
    param($Ctx, [string]$Folder = '')
    $run = $Ctx.Run
    $Ctx.Blocked = @()
    $Ctx.Vm = Get-MoveVM -Id $Ctx.Id -Fqdn ''
    if (-not $Ctx.Vm) { $Ctx.Blocked = @('it is not on this server any more'); return }
    $Ctx.Row = Get-MoveRow -Vm $Ctx.Vm -Fqdn '' -Side 'host' -Label $run.HostLabel
    $Ctx.StateBefore = "$($Ctx.Row.state)"
    $origin = Get-MoveOrigin -Record $run.Record -Id $Ctx.Id
    $spot = @{ Folder = $Folder; Volume = $Ctx.Place.Volume }
    $before = $(if (Test-MoveFromHere -Run $run -Entry $origin) { $origin })
    if (-not $Folder) { $spot = Get-MoveFolder -Volume $Ctx.Place.Volume -Volumes $Ctx.Place.All -Row $Ctx.Row -Origin $before -Fqdn "$($Ctx.Node.Fqdn)" }
    $Ctx.Target = Get-MoveOutTarget -Ctx $Ctx -Volume $spot.Volume -Origin $origin
    $plan = New-MovePlan -Row $Ctx.Row -Vm $Ctx.Vm -From '' -FromLabel $run.HostLabel -To "$($Ctx.Node.Fqdn)" -ToLabel "$($Ctx.Node.Name)" `
        -Folder $spot.Folder -Switches $Ctx.Target.Chosen
    $plan.Have = @($Ctx.Target.Switches); $plan.Wishes = $Ctx.Target.Wishes; $plan.Volume = $spot.Volume; $plan.ChosenVolume = $Ctx.Place.Volume
    $plan.Keep = [bool]$run.Keep; $plan.Editions = [bool]$Ctx.Node.TwoEditions; $plan.Run = $run
    $Ctx.Plan = $plan
    $reasons = @(Get-MoveCheckReasons -Ctx $Ctx -FromNode $null -ToNode $Ctx.Node -FolderFqdn "$($Ctx.Node.Fqdn)")
    Test-MovePlan -Plan $plan
    $Ctx.Blocked = @(@($reasons) + @($plan.Refused) | Where-Object { $_ })
}
