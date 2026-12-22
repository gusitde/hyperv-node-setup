# The work and the read-back of the tasks V.1 to V.5 of one VM (Across/VmSteps.ps1). The move itself is the move by
# copy of chapter 1 (Move/CopyRun.ps1), with a plan that names two nodes (a direct plan): the VM is shut down, its
# files are copied through this server from the administrative share of one node to that of the other, each copy
# is compared with what was read (SHA-256), the copy is registered with the same identity, and only then is the
# VM taken off the node it was on. The cluster commands run on this server, with -Cluster, never in a remote session.

# Every node of both clusters that takes part: the nodes that are asked where a VM is.
function Get-AcrossAllNodes {
    param($Scan)
    return @(Get-AcrossUsable -Cluster $Scan.From) + @(Get-AcrossUsable -Cluster $Scan.To)
}

# The plan of the move of one VM: from its node to the node that takes it, into its folder on the volume, by copy.
# Refused holds what stops a move by copy (a disk that stands on another disk, two disks of one file name, a card
# that needs a switch and has none), and Hard says that the VM runs and takes no shut-down from outside. The move
# keeps the old disk files where they are (Keep): task V.7 deletes them, after the typed word yes, once task V.5 saw
# the VM where it should be.
function New-AcrossPlan {
    param($Ctx, $Vm)
    $scan = $Ctx.Scan
    $ends = @{ From = "$($Ctx.Node.Fqdn)"; FromLabel = "$($Ctx.Node.Name)"; To = "$($scan.Node.Fqdn)"; ToLabel = "$($scan.Node.Name)" }
    $plan = New-MovePlan -Row $Ctx.Row -Vm $Vm @ends -Folder (Get-AcrossFolder -Scan $scan -Row $Ctx.Row) -Switches $Ctx.Chosen
    $plan.Direct = $true
    $plan.Keep = $true
    $plan.KeepWords = 'its old disk files stay there until task V.7, which deletes them only after the typed word yes'
    $plan.KeepNote = "Task V.7 deletes them only after the typed word yes, once task V.5 has seen $($Ctx.Name) on $($ends.ToLabel)."
    $plan.Volume = $scan.Volume
    $plan.Root = "$($scan.Volume.Path)"
    $plan.Have = @($scan.Node.Facts.Switches | Where-Object { $_ } | ForEach-Object { "$_" })
    Set-MoveCopyPlan -Plan $plan
    return $plan
}

# Everything that stops the move of the VM now, as sentences: both nodes as their clusters show them now, what the
# move engine holds against the VM at the place (read now, with the folder there and with every node asked for a
# twin), its cluster role, and what stops a move by copy.
function Get-AcrossCheckReasons {
    param($Ctx, $Plan)
    $scan = $Ctx.Scan
    $fqdn = "$($scan.Node.Fqdn)"
    $found = @((Get-ClusterNodeNow -Cluster "$($scan.From.Address)" -Name "$($Ctx.Node.Name)"),
        (Get-ClusterNodeNow -Cluster "$($scan.To.Address)" -Name "$($scan.Node.Name)"))
    if (-not "$($Plan.Folder)") { return @(@($found) + @('no folder can be named for it on the volume') | Where-Object { $_ }) }
    $files = Get-NodeFolderFiles -Fqdn $fqdn -Path "$($Plan.Folder)"
    $trust = @()
    if (@('none', 'empty') -contains $files.State) { $trust = @(Get-MoveFolderTrust -Fqdn $fqdn -Path "$($Plan.Folder)" -Root "$($Plan.Root)") }
    $ask = @{ Where = (Find-MoveVM -Id $Ctx.Id -Nodes @(Get-AcrossAllNodes -Scan $scan)); FolderState = "$($files.State)"
        FolderFiles = @($files.Files); FolderTrust = $trust; Cpu = $null; Live = 'yes' }
    $found += @(Get-MoveBlockers -Row $Ctx.Row -Target (Get-AcrossTarget -Scan $scan -Chosen $Ctx.Chosen) @ask)
    $found += @(Get-AcrossSideReasons -Side (Get-AcrossSide -Scan $scan) -Row $Ctx.Row)
    if ("$($Ctx.Role.State)" -eq 'unknown') { $found += "whether $($scan.From.Name) cares for it could not be read: $($Ctx.Role.Why)" }
    if (-not $Ctx.Shut -and "$($Ctx.Row.state)" -eq 'Running') { $found += 'it runs now, and this run has a no to the shut-down of running VMs' }
    $found += @(Get-MoveRoleBlockers -Group $Ctx.Role.Group -Row $Ctx.Row)
    return @(@($found) + @($Plan.Refused) | Where-Object { $_ } | Select-Object -Unique)
}

# What task V.1 shows: the folder, each card and what becomes of it, the cluster role, and every reason that stops
# the move.
function Write-AcrossPlan {
    param($Ctx)
    $plan = $Ctx.Plan
    Write-Line 'INFO' "The folder on $($plan.ToLabel): $($plan.Folder)"
    foreach ($line in @(Get-MoveCardLines -Plan $plan)) { Write-Line 'INFO' "$line" }
    $role = "it has no cluster role in $($Ctx.Scan.From.Name)"
    if ("$($Ctx.Role.State)" -eq 'role') { $role = "its cluster role in $($Ctx.Scan.From.Name) is '$($Ctx.Role.Group.Name)' ($($Ctx.Role.Group.State))" }
    Write-Line 'INFO' "$($Ctx.Name) is $("$($Ctx.Row.state)".ToLowerInvariant()) on $($Ctx.Node.Name); $role."
    foreach ($why in @($Ctx.Reasons)) { Write-Line 'WARN' "Stops the move: $why" }
}

# The work of task V.1: the VM, its role and the place are read now, the plan is made, and what stops the move is
# kept for the tasks after it.
function Invoke-AcrossCheck {
    param($Ctx)
    $Ctx.Plan = $null
    $Ctx.Reasons = @()
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { throw "$($Ctx.Name) is not on $($Ctx.Node.Name) any more: run the scan again" }
    $Ctx.Row = Get-MoveRow -Vm $vm -Fqdn "$($Ctx.Node.Fqdn)" -Side 'cluster' -Label "$($Ctx.Node.Name)"
    $Ctx.StateBefore = "$($Ctx.Row.state)"
    $Ctx.BeatBefore = "$($vm.Heartbeat)"
    $Ctx.FromFolder = "$($Ctx.Row.path)"
    $Ctx.Role = Get-MoveRoleState -Cluster "$($Ctx.Scan.From.Address)" -Id $Ctx.Id -Vm $vm
    $plan = New-AcrossPlan -Ctx $Ctx -Vm $vm
    $Ctx.Reasons = @(Get-AcrossCheckReasons -Ctx $Ctx -Plan $plan)
    $Ctx.Plan = $plan
    Write-AcrossPlan -Ctx $Ctx
}

# Reads task V.1 back. With a reason the row reads STOP: nothing is changed for this VM, and the tasks after it
# say why they are left out.
function Test-AcrossCheck {
    param($Ctx)
    if (-not $Ctx.Plan) { return (New-StepCheck -Ok $false -Bad "$($Ctx.Name) was not read") }
    $count = @($Ctx.Reasons).Count
    if ($count -gt 0) { return (New-StepCheck -Ok $true -Good "$($Ctx.Name) is not moved: $count reason(s) stop it, each named above" -Stops) }
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    return (New-StepCheck -Ok $true -Good "nothing stops the move of $($Ctx.Name) to ${to}: $(Format-GB $Ctx.Row.usedGB) to copy into $($Ctx.Plan.Folder)")
}

# The entry of the record for this VM, written and read back before the first change; once for a VM.
function Set-AcrossEntry {
    param($Ctx)
    if ($Ctx.Entry) { return }
    $role = ''
    if ($Ctx.Role -and $Ctx.Role.Group) { $role = "$($Ctx.Role.Group.Name)" }
    $Ctx.Entry = Add-AcrossEntry -Scan $Ctx.Scan -Plan $Ctx.Plan -Role $role
}

# The work of task V.2: the entry of the record first, then the role is removed, and Hyper-V on the node is waited
# for until it shows the VM as no longer clustered.
function Invoke-AcrossCareOff {
    param($Ctx)
    Set-AcrossEntry -Ctx $Ctx
    Remove-ClusterVMGroup -Cluster "$($Ctx.Scan.From.Address)" -Id $Ctx.Id
    $Ctx.RoleRemoved = $true
    $late = Wait-MoveUnclustered -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)" -Name $Ctx.Name
    if ($late) { throw $late }
}

# Reads task V.2 back: the cluster has no role for the VM, and the VM is on its node in the state it had.
function Test-AcrossCareOff {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { return (New-StepCheck -Ok $false -Bad "$($Ctx.Name) is not on $($Ctx.Node.Name) any more") }
    $role = Get-MoveRoleState -Cluster "$($Ctx.Scan.From.Address)" -Id $Ctx.Id -Vm $vm
    if ("$($role.State)" -ne 'none') { return (New-StepCheck -Ok $false -Bad "its cluster role is still there, or could not be read ($($role.Why))") }
    $was = "it was $($Ctx.StateBefore) before its role was removed and is $($vm.State) now"
    if ("$($vm.State)" -ne $Ctx.StateBefore) { return (New-StepCheck -Ok $false -Bad $was) }
    $state = "$($vm.State)".ToLowerInvariant()
    return (New-StepCheck -Ok $true -Good "$($Ctx.Name) has no cluster role in $($Ctx.Scan.From.Name) any more; it is still on $($Ctx.Node.Name), $state")
}

# The work of task V.3: the entry of the record first (a VM without a role has none yet), then the move by copy of
# chapter 1. Up to the registration on the other node nothing is moved: a copy that fails is removed there, and the
# VM is started again where it was.
function Invoke-AcrossGo {
    param($Ctx)
    Set-AcrossEntry -Ctx $Ctx
    $list = @(Get-MoveCopyReady -Plan $Ctx.Plan -Cfg $Ctx.Cfg)
    $run = @{ Stage = 'stopping'; Ended = $false; Error = ''; Undo = ''; Off = 'shut down' }
    $Ctx.Started = $true
    $Ctx.Seconds = [int]@(Invoke-MoveCopySteps -Plan $Ctx.Plan -Cfg $Ctx.Cfg -List $list -Run $run)[-1]
}

# Reads task V.3 back: the VM is on the node that takes it, and on no other node of either cluster.
function Test-AcrossGo {
    param($Ctx)
    $where = Find-MoveVM -Id $Ctx.Id -Nodes @(Get-AcrossAllNodes -Scan $Ctx.Scan)
    $places = @(Get-MovePlaces -Where $where)
    $to = "$($Ctx.Scan.Node.Name)"
    $Ctx.Moved = ($places.Count -eq 1 -and "$($places[0])" -eq $to -and @($where.Unread).Count -eq 0)
    if ($Ctx.Moved) { $Ctx.KeptLeft = @($Ctx.Plan.Kept | Where-Object { $_ }) }
    $good = "$($Ctx.Name) is on $to alone, with its copied files in $($Ctx.Plan.Folder); it was away for $(Format-StepTime -Seconds $Ctx.Seconds)"
    return (New-StepCheck -Ok $Ctx.Moved -Good $good -Bad "$($Ctx.Name) is $(Get-MoveWhereText -Where $where)")
}

# The work of task V.4: the role is made under the name of the old role, or of the VM when it had none.
function Invoke-AcrossCareOn {
    param($Ctx)
    $name = "$($Ctx.Name)"
    if ($Ctx.Role -and $Ctx.Role.Group -and "$($Ctx.Role.Group.Name)") { $name = "$($Ctx.Role.Group.Name)" }
    Add-ClusterVMRole -Cluster "$($Ctx.Scan.To.Address)" -Id $Ctx.Id -Name $name
}

# Reads task V.4 back: the cluster that took the VM has a role for it.
function Test-AcrossCareOn {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Scan.Node.Fqdn)"
    $role = Get-MoveRoleState -Cluster "$($Ctx.Scan.To.Address)" -Id $Ctx.Id -Vm $vm
    $Ctx.CareOn = ("$($role.State)" -eq 'role')
    $good = "$($Ctx.Scan.To.Name) cares for $($Ctx.Name): its role '$($role.Group.Name)' is $($role.Group.State) on $($role.Group.Owner)"
    return (New-StepCheck -Ok $Ctx.CareOn -Good $good -Bad "$($Ctx.Name) has no cluster role in $($Ctx.Scan.To.Name) ($($role.Why))")
}

# What keeps the VM from being as it should be on the node that took it, as a sentence, or '': it is in the state it
# had before the move, and a VM that answered (heartbeat) before the move answers again: a VM can run and still not
# answer, and a production VM must be seen working, not only switched on.
function Get-AcrossStateWrong {
    param($Ctx, $Vm)
    $to = "$($Ctx.Scan.Node.Name)"
    $state = "$($Vm.State)"
    $want = 'Off'
    if ($Ctx.StateBefore -eq 'Running') { $want = 'Running' }
    if ($state -ne $want) { return "$($Ctx.Name) was $($Ctx.StateBefore) before the move and is $state on $to now" }
    if ($want -ne 'Running' -or "$($Ctx.BeatBefore)" -notlike 'Ok*' -or "$($Vm.Heartbeat)" -like 'Ok*') { return '' }
    return ("$($Ctx.Name) runs on $to, but it does not answer (heartbeat $("$($Vm.Heartbeat)".Trim()); before the move: $($Ctx.BeatBefore)): " +
        'look at its screen')
}

# Reads task V.5 back: the VM is on the node that took it and nowhere else, in the state it had before the move, and
# answering when it answered before (Get-AcrossStateWrong). Without the care of its new cluster the row reads GAPS,
# and the sentence says so.
function Test-AcrossVerify {
    param($Ctx)
    $where = $Ctx.Where
    $to = "$($Ctx.Scan.Node.Name)"
    $places = @(Get-MovePlaces -Where $where)
    $unread = @($where.Unread | Where-Object { $_ })
    if ($unread.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "$($unread -join ', ') could not be asked whether $($Ctx.Name) is there too") }
    if ($places.Count -ne 1 -or "$($places[0])" -ne $to) { return (New-StepCheck -Ok $false -Bad "$($Ctx.Name) is $(Get-MoveWhereText -Where $where)") }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Scan.Node.Fqdn)"
    $wrong = Get-AcrossStateWrong -Ctx $Ctx -Vm $vm
    if ($wrong) { return (New-StepCheck -Ok $false -Bad $wrong) }
    $Ctx.Verified = $true
    $care = "WITHOUT the care of $($Ctx.Scan.To.Name)"
    if ($Ctx.CareOn) { $care = "under the care of $($Ctx.Scan.To.Name)" }
    $state = "$($vm.State)".ToLowerInvariant()
    $good = "$($Ctx.Name) is on $to of $($Ctx.Scan.To.Name) alone, $state, $care; it is on no node of $($Ctx.Scan.From.Name) any more"
    return (New-StepCheck -Ok $true -Good $good -Gaps:(-not $Ctx.CareOn))
}
