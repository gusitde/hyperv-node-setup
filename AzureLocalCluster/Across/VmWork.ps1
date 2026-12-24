# The work and the read-back of the tasks V.1 to V.5 of one VM (Across/VmSteps.ps1). The move itself is the move by
# copy of chapter 1 (Move/CopyRun.ps1), with a plan that names two nodes (a direct plan): the VM is shut down, its
# files are copied through this server from the administrative share of one node to that of the other, each copy
# is compared with what was read (SHA-256), the copy is registered with the same identity, and only then is the
# VM taken off the node it was on. The cluster commands run on this server, with -Cluster, never in a remote session.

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
# twin), its cluster role, and what stops a move by copy. A folder that holds files is said with whose files they are
# (Across/Folder.ps1). The nodes that were not asked are kept (Unasked), and a planned VM on the node that takes it (PlannedHere).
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
    $where = Find-AcrossVm -Scan $scan -Id $Ctx.Id
    $where.Held = @(Get-AcrossHeld -Scan $scan -Id $Ctx.Id -Where $where)
    $Ctx.Unasked = @($where.Unasked)
    $Ctx.PlannedHere = (@($where.Planned) -contains "$($scan.Node.Name)")
    $ask = @{ Where = $where; FolderState = "$($files.State)"; FolderFiles = @($files.Files); FolderTrust = $trust; Cpu = $null; Live = 'yes' }
    $found += @(Get-MoveBlockers -Row $Ctx.Row -Target (Get-AcrossTarget -Scan $scan -Chosen $Ctx.Chosen) @ask)
    $found += @(Get-AcrossSideReasons -Side (Get-AcrossSide -Scan $scan) -Row $Ctx.Row)
    if ("$($Ctx.Role.State)" -eq 'unknown') { $found += "whether $($scan.From.Name) cares for it could not be read: $($Ctx.Role.Why)" }
    if (-not $Ctx.Shut -and "$($Ctx.Row.state)" -eq 'Running') { $found += 'it runs now, and this run has a no to the shut-down of running VMs' }
    $found += @(Get-MoveRoleBlockers -Group $Ctx.Role.Group -Row $Ctx.Row) + @(Get-AcrossWhereReasons -Ctx $Ctx -Where $where)
    if ("$($files.State)" -eq 'files') { $found = @(Add-AcrossFolderHint -Reasons $found -Hint (Get-AcrossFolderHint -Ctx $Ctx -Plan $Plan -Where $where)) }
    return @(@($found) + @($Plan.Refused) | Where-Object { $_ } | Select-Object -Unique)
}

# What task V.1 shows: the folder, each card and what becomes of it, the cluster role with all that it carries (a
# role is removed with that, and the role that is made for the VM later has none of it), and every reason that stops
# the move.
function Write-AcrossPlan {
    param($Ctx)
    $plan = $Ctx.Plan
    Write-Line 'INFO' "The folder on $($plan.ToLabel): $($plan.Folder)"
    foreach ($line in @(Get-MoveCardLines -Plan $plan)) { Write-Line 'INFO' "$line" }
    $role = "it has no cluster role in $($Ctx.Scan.From.Name)"
    $carries = 'That role carries'
    if ($Ctx.RoleLost) { $role += ": $(Get-AcrossRoleWhy -Ctx $Ctx)"; $carries = 'That role carried' }
    if ("$($Ctx.Role.State)" -eq 'role') { $role = "its cluster role in $($Ctx.Scan.From.Name) is '$($Ctx.Role.Group.Name)' ($($Ctx.Role.Group.State))" }
    Write-Line 'INFO' "$($Ctx.Name) is $("$($Ctx.Row.state)".ToLowerInvariant()) on $($Ctx.Node.Name); $role."
    if (Test-AcrossRoleFacts -Group $Ctx.Role.Group) { Write-Line 'INFO' "${carries}: $(Get-MoveGroupCarries -Group $Ctx.Role.Group)." }
    elseif ($Ctx.Role.Group) { Write-Line 'INFO' 'What its old role carried is not in the record: only its name was noted.' }
    if ($Ctx.PlannedHere) {
        Write-Line 'WARN' ("A planned VM of its id is on $($plan.ToLabel) (a copy that Hyper-V read and never imported): task V.3 asks whether it is " +
            'discarded, before the VM is touched. After a no the VM is not moved.')
    }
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
    Set-MoveCopyAsked -Plan $plan -State $Ctx.StateBefore
    Set-AcrossCarried -Ctx $Ctx
    Write-AcrossPlan -Ctx $Ctx
    if ($Ctx.Reasons.Count -eq 0) { Read-AcrossNetBefore -Ctx $Ctx }
}

# Reads task V.1 back. With a reason the row reads STOP: nothing is changed for this VM, and the tasks after it
# say why they are left out.
function Test-AcrossCheck {
    param($Ctx)
    if (-not $Ctx.Plan) { return (New-StepCheck -Ok $false -Bad "$($Ctx.Name) was not read") }
    $count = @($Ctx.Reasons).Count
    if ($count -gt 0) { return (New-StepCheck -Ok $true -Good "$($Ctx.Name) is not moved: $count reason(s) stop it, each named above" -Stops) }
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    $good = "nothing stops the move of $($Ctx.Name) to ${to}: $(Format-GB $Ctx.Row.usedGB) to copy into $($Ctx.Plan.Folder)"
    return (New-StepCheck -Ok $true -Good "$good$(Get-MoveOthersText -Others $Ctx.Unasked)")
}

# The entry of the record for this VM, written and read back before the first change; once for a VM.
function Set-AcrossEntry {
    param($Ctx)
    if ($Ctx.Entry) { return }
    $group = $null
    if ($Ctx.Role) { $group = $Ctx.Role.Group }
    $Ctx.Entry = Add-AcrossEntry -Scan $Ctx.Scan -Plan $Ctx.Plan -Group $group -State (Get-AcrossStateFirst -Ctx $Ctx)
}

# The work of task V.2: the entry of the record first, then the role is removed, and Hyper-V on the node is waited
# for until it shows the VM as no longer clustered. From the order on, the VM counts as one whose role is removed: when the order
# ends with an error, the end of the VM's tasks reads whether the role is still there (Restore-AcrossCare).
function Invoke-AcrossCareOff {
    param($Ctx)
    Set-AcrossEntry -Ctx $Ctx
    $Ctx.RoleRemoved = $true
    Remove-ClusterVMGroup -Cluster "$($Ctx.Scan.From.Address)" -Id $Ctx.Id
    $Ctx.RoleGone = $true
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

# Why the move is not begun now although task V.1 found nothing against it, or '': the question of a task waits for as long as
# nobody answers it, and both clusters go on. Read right before the VM is shut down: both nodes take part, and the VM is on its
# node, alone, in no cluster's care, in the state and with the disks that task V.1 read (Get-MoveCopyChanged).
function Get-AcrossGoStop {
    param($Ctx)
    $scan = $Ctx.Scan
    $ends = @((Get-ClusterNodeNow -Cluster "$($scan.From.Address)" -Name "$($Ctx.Node.Name)"),
        (Get-ClusterNodeNow -Cluster "$($scan.To.Address)" -Name "$($scan.Node.Name)"))
    $why = @($ends | Where-Object { $_ })
    $where = Find-AcrossVm -Scan $scan -Id $Ctx.Id
    $places = @(Get-MovePlaces -Where $where)
    if ($places.Count -ne 1 -or "$($places[0])" -ne "$($Ctx.Node.Name)" -or @($where.Unread | Where-Object { $_ }).Count -gt 0) {
        return ((@($why) + @("$($Ctx.Name) is $(Get-MoveWhereText -Where $where) now$(Get-AcrossMuteEnd -Where $where)")) -join '; ')
    }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if ([bool]$vm.IsClustered) { $why += "$($Ctx.Name) has a cluster role again" }
    $why += @(Get-MoveCopyChanged -Plan $Ctx.Plan -Vm $vm | Where-Object { $_ })
    return ($why -join '; ')
}

# The work of task V.3: the entry of the record first (a VM without a role has none yet), then the move by copy of
# chapter 1. Up to the registration on the other node nothing is moved: a copy that fails is removed there, and the
# VM is started again where it was. A copy that is broken off (Ctrl+C) says where the VM is; its entry stays open.
function Invoke-AcrossGo {
    param($Ctx)
    Set-AcrossEntry -Ctx $Ctx
    $list = @(Get-MoveCopyReady -Plan $Ctx.Plan -Cfg $Ctx.Cfg)
    $stop = Get-AcrossGoStop -Ctx $Ctx
    if ($stop) { throw "$stop. Nothing was moved." }
    $run = @{ Stage = 'stopping'; Ended = $false; Error = ''; Undo = ''; Off = 'shut down' }
    Write-Line 'INFO' (Get-AcrossBreakText -Ctx $Ctx)
    $Ctx.Started = $true
    try { $Ctx.Seconds = [int]@(Invoke-MoveCopySteps -Plan $Ctx.Plan -Cfg $Ctx.Cfg -List $list -Run $run)[-1]; $run.Ended = $true }
    catch { $run.Ended = $true; throw }
    finally { if (-not $run.Ended) { Write-AcrossBroken -Ctx $Ctx -Run $run } }
    $Ctx.Sum = $run.Sum
}

# Reads task V.3 back: the VM is on the node that takes it, and on no other node of either cluster that was asked.
function Test-AcrossGo {
    param($Ctx)
    $where = Find-AcrossVm -Scan $Ctx.Scan -Id $Ctx.Id
    $places = @(Get-MovePlaces -Where $where)
    $to = "$($Ctx.Scan.Node.Name)"
    $Ctx.Moved = ($places.Count -eq 1 -and "$($places[0])" -eq $to -and @($where.Unread).Count -eq 0)
    if ($Ctx.Moved) { $Ctx.KeptLeft = @($Ctx.Plan.Kept | Where-Object { $_ }) }
    $good = "$($Ctx.Name) is on $to alone, with its copied files in $($Ctx.Plan.Folder); it was away for $(Format-StepTime -Seconds $Ctx.Seconds)"
    $good += Get-MoveOthersText -Others $where.Unasked
    return (New-StepCheck -Ok $Ctx.Moved -Good $good -Bad "$($Ctx.Name) is $(Get-MoveWhereText -Where $where)$(Get-AcrossMuteEnd -Where $where)")
}

# The work of task V.4: the role is made under the name of the old role, or of the VM when it had none.
function Invoke-AcrossCareOn {
    param($Ctx)
    Add-ClusterVMRole -Cluster "$($Ctx.Scan.To.Address)" -Id $Ctx.Id -Name (Get-AcrossRoleName -Ctx $Ctx)
}

# What the new role of the VM ($Group, read back) lacks of what its old role carried, said in one line and kept for
# the line of the VM at the end of the run (Ctx.NotSet): the wizard does not set it. The old owners are nodes of the
# cluster that the VM left, so other nodes take their place. Nothing is said for a VM that had no role.
function Write-AcrossNotSet {
    param($Ctx, $Group)
    $Ctx.NotSet = @()
    if (-not $Ctx.Role -or -not $Ctx.Role.Group) { return }
    if (-not (Test-AcrossRoleFacts -Group $Ctx.Role.Group)) {
        $Ctx.NotSet = @('priority, preferred owners, anti-affinity and failover settings, when its old role had any (only the name of that role was noted)')
        return
    }
    $old = ConvertTo-MoveGroupFacts -Group $Ctx.Role.Group
    $Ctx.NotSet = @(Get-MoveNotSetItems -Old $old -New $Group)
    if ($Ctx.NotSet.Count -eq 0) { Write-Line 'INFO' 'The new role carries over every fact of the old one.'; return }
    $line = Get-MoveNotSetLine -Old $old -New $Group
    if ($Ctx.Moved -and @($old.preferred).Count -gt 0) {
        $line += " The old owners are nodes of $($Ctx.Scan.From.Name): choose nodes of $($Ctx.Scan.To.Name) in their place."
    }
    Write-Line 'INFO' $line
}

# Reads task V.4 back: the cluster that took the VM has a role for it. What that role lacks of the old one is said.
function Test-AcrossCareOn {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Scan.Node.Fqdn)"
    $role = Get-MoveRoleState -Cluster "$($Ctx.Scan.To.Address)" -Id $Ctx.Id -Vm $vm
    $Ctx.CareOn = ("$($role.State)" -eq 'role')
    if ($Ctx.CareOn) { Write-AcrossNotSet -Ctx $Ctx -Group $role.Group }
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
# answering when it answered before (Get-AcrossStateWrong). Without the care of its new cluster, or without its network
# (Read-AcrossNetNow), the row reads GAPS, and the sentence says so. It names each node that was not asked.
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
    $else = "it is on no node of $($Ctx.Scan.From.Name) any more"
    $others = Get-MoveOthersText -Others $where.Unasked
    if ($others) { $else = "it is on no other node that was asked$others" }
    $good = "$($Ctx.Name) is on $to of $($Ctx.Scan.To.Name) alone, $state, $care; $else"
    return (New-StepCheck -Ok $true -Good "$good$(Get-AcrossNetEnd -Ctx $Ctx)" -Gaps:(-not $Ctx.CareOn -or [bool]$Ctx.NetLost))
}
