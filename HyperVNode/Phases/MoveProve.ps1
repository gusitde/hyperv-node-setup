# Step 5, flow T: prove the path. The proof shows one thing: that a VM can be moved from the
# cluster to this server. The wizard makes a small test VM in the cluster for it (on a node and a
# volume that the operator chooses; off, without an operating system, with a cluster role as the VMs
# of the cluster have one), and moves it to this server with the tasks of flow I (I.1 to I.5), as it
# moves any VM of the cluster. Nothing goes back to the cluster. When the test VM is on this server,
# the proof is written into the record of the moves. Before anything is made, the rights that this
# needs are said and the signed-in account is read against them (Rights/Scope.ps1). A proof of an
# earlier version that did not end is finished its own way first (Phases/MoveTest.ps1), or that
# flow says why it cannot be; only a trip that can never be finished lets the new proof go on.

# True when a name can be the name of the test VM of the proof: a plain name (the rule of
# Get-MoveFolderName: it becomes a folder on the cluster's volume, the name of a disk file and the
# name of a cluster role), and no name that step 5 takes for a VM of Azure Local itself, which it
# never moves (Test-PlatformVMName).
function Test-MoveProveName {
    param([string]$Name)
    return ([bool](Get-MoveFolderName -Name $Name -Id '') -and -not (Test-PlatformVMName -Name $Name))
}

# The name of the test VM of the proof: the name of the test VM of the settings with '-path', and a
# number after it when a VM of that name is on this server or on the node already. The name of the
# settings is data from outside: it is taken only when the name it gives can be the name of the
# test VM, with a number of three digits after it too (Test-MoveProveName). Otherwise the test VM
# is named HVNode-test-path.
function Get-MoveProveName {
    param([string]$Base, [string[]]$Taken)
    $first = "$Base-path"
    if (-not (Test-MoveProveName -Name $first) -or -not (Test-MoveProveName -Name "$first-999")) { $first = 'HVNode-test-path' }
    $name = $first
    for ($n = 2; @($Taken) -contains $name; $n++) { $name = "$first-$n" }
    return $name
}

# The place of the test VM: the node and the workload volume of the cluster (each asked when there
# is more than one), its name, the folder <volume>\HVNode-PathTest that holds its folder, and the
# switch of its card: the node's switch that carries the name of this server's switch, else none.
# Returns @{ Code; Node; Root; Name; Switch }: Code 0, or the exit code after a FAIL or no choice.
function Select-MoveProvePlace {
    param($Run)
    $nodes = @($Run.Nodes | Where-Object { $_ })
    $texts = @($nodes | ForEach-Object { "$($_.Name) ($($_.Fqdn))" })
    $node = Select-MoveOne -What 'The node' -Question 'On which node of the cluster is the test VM made?' -Values $nodes -Texts $texts
    if ($node.Code -eq 1) { Write-Line 'FAIL' 'No node of the cluster can be used. Nothing was made.' }
    if ($node.Code -ne 0) { return @{ Code = $node.Code } }
    $volume = Select-MoveVolume -Fqdn "$($node.Value.Fqdn)" -Cluster $Run.ClusterAddress -Nodes @($Run.Link.Nodes).Count
    if ($volume.Code -ne 0) { return @{ Code = $volume.Code } }
    try { $taken = @(@(Get-MoveNames -Fqdn '') + @(Get-MoveNames -Fqdn "$($node.Value.Fqdn)") | ForEach-Object { "$($_.name)" }) }
    catch {
        Write-Line 'FAIL' "The VMs of this server and of $($node.Value.Name) could not be read ($(Get-MoveErrorLine $_)). Nothing was made."
        return @{ Code = 1 }
    }
    $switch = ''
    if (@($node.Value.Facts.Switches) -contains "$($Run.Cfg.SwitchName)") { $switch = "$($Run.Cfg.SwitchName)" }
    return @{ Code = 0; Node = $node.Value; Root = "$("$($volume.Value.Path)".TrimEnd('\'))\HVNode-PathTest"; Switch = $switch
        Name = (Get-MoveProveName -Base "$($Run.Cfg.VMName)" -Taken $taken) }
}

# The sentence to add to an error that says a right is missing, or '': access was denied, or the
# caller is not authorized. $Needs says what the task needs.
function Get-MoveProveRightsHint {
    param($Problem, [string]$Needs)
    $all = "$($Problem.FullyQualifiedErrorId) $($Problem.Exception.Message) $($Problem.CategoryInfo.Category)"
    if ($all -notmatch '(?i)access (is )?denied|0x80070005|not authorized|unauthorized|required permission|PermissionDenied') { return '' }
    return " The rights of your account $(Get-CurrentAccount) are not enough for this: $Needs."
}

# The configuration version of the test VM, from the versions that its node ($There) and this server
# ($Here) run: the version of the settings when both run it, else the highest one that both run, so
# that the node can make the VM and this server can take it. The version of the settings when
# either list is empty (New-VM then says what the node thinks of it).
function Select-MoveProveVersion {
    param([string]$Wanted, [string[]]$Here, [string[]]$There)
    $both = @($There | Where-Object { $_ -and @($Here) -contains $_ })
    if ($both.Count -eq 0 -or $both -contains $Wanted) { return $Wanted }
    return (Get-HighestVersion -Versions $both)
}

# The versions that the node of the test VM runs, as Hyper-V on it says; none when it cannot be read.
function Get-MoveProveNodeVersions {
    param([string]$Fqdn)
    try { return @(Get-VMHostSupportedVersion -ComputerName $Fqdn -ErrorAction Stop | ForEach-Object { "$($_.Version)" }) }
    catch { return @() }
}

# The parameters of New-VM for the test VM on its node: generation 2; a configuration version that
# both sides run (Select-MoveProveVersion); the memory and the disk size of the settings (the disk is
# new and empty, and it grows: it takes some MB); its folder; its card on the switch, or not connected.
function Get-MoveProveVmParams {
    param($Ctx)
    $cfg = $Ctx.Run.Cfg
    if (-not $Ctx.ContainsKey('Version')) {
        $there = @(Get-MoveProveNodeVersions -Fqdn "$($Ctx.Node.Fqdn)")
        $Ctx.Version = Select-MoveProveVersion -Wanted "$($cfg.TargetVersion)" -Here @((Get-HostVMVersions).Versions) -There $there
    }
    $made = [ordered]@{ ComputerName = "$($Ctx.Node.Fqdn)"; Name = "$($Ctx.Name)"; Generation = 2
        MemoryStartupBytes = ([int64]$cfg.MemoryGB * 1GB); Path = "$($Ctx.Root)"
        NewVHDPath = "$($Ctx.Root)\$($Ctx.Name)\Virtual Hard Disks\$($Ctx.Name).vhdx"; NewVHDSizeBytes = ([uint64]$cfg.DiskGB * 1GB) }
    if ("$($Ctx.Version)") { $made['Version'] = "$($Ctx.Version)" }
    if ($Ctx.Switch) { $made['SwitchName'] = "$($Ctx.Switch)" }
    return $made
}

# Task T.1: makes the test VM on its node and gives it its cluster role. The id of the new VM is
# kept in the context.
function Invoke-MoveProveMake {
    param($Ctx)
    $made = Get-MoveProveVmParams -Ctx $Ctx
    $node = "$($Ctx.Node.Name)"
    try { $vm = New-VM @made -ErrorAction Stop }
    catch {
        $needs = "to make a VM on $node the account must be an administrator of $node, or in its group Hyper-V Administrators with the right "
        $needs += "to write in $($Ctx.Root)"
        throw "$((Get-MoveErrorLine $_).TrimEnd('.')).$(Get-MoveProveRightsHint -Problem $_ -Needs $needs)"
    }
    $Ctx.Id = "$($vm.VMId)"
    try { Add-ClusterVMRole -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id -Name $Ctx.Name }
    catch {
        $needs = "to give a VM a cluster role the account needs full control in the access list of the cluster $($Ctx.Run.Cluster)"
        throw "the VM was made, but its cluster role was not: $((Get-MoveErrorLine $_).TrimEnd('.')).$(Get-MoveProveRightsHint -Problem $_ -Needs $needs)"
    }
}

# Reads task T.1 back: the test VM is on its node, off, with its cluster role.
function Test-MoveProveMade {
    param($Ctx)
    if (-not $Ctx.Id) { return (New-StepCheck -Ok $false -Bad 'the test VM was not made') }
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { return (New-StepCheck -Ok $false -Bad "$($Ctx.Name) is not on $($Ctx.Node.Name)") }
    $role = Get-MoveRoleState -Cluster $Ctx.Run.ClusterAddress -Id $Ctx.Id -Vm $vm
    # Hyper-V on the node can show a new role some seconds late: flow I reads it from Hyper-V.
    $id = $Ctx.Id; $fqdn = "$($Ctx.Node.Fqdn)"
    $vm = @(Wait-ForValue -Read { Get-MoveVM -Id $id -Fqdn $fqdn } -Done { param($v) $v[0] -and [bool]$v[0].IsClustered } -Seconds 60 `
            -PollSeconds ([int]$Ctx.Run.Cfg.PollSeconds))[0]
    $ok = ($role.State -eq 'role' -and $vm -and [bool]$vm.IsClustered -and "$($vm.State)" -eq 'Off')
    return (New-StepCheck -Ok $ok -Good "$($Ctx.Name) is on $($Ctx.Node.Name), off, with the cluster role '$($role.Group.Name)'" `
            -Bad "$($Ctx.Name) is $($vm.State) on $($Ctx.Node.Name), and the read of its cluster role says '$($role.State)' $($role.Why)".TrimEnd())
}

# The commands of task T.1 as one line that PowerShell can read: New-VM with the parameters it is
# given (each text as one quoted constant, each number as it is), then the cluster role for the VM
# that New-VM returned.
function Get-MoveProveCommand {
    param($Made, [string]$Cluster)
    $given = @($Made.Keys | ForEach-Object { if ($Made[$_] -is [string]) { "-$_ $(Get-MoveQuoted $Made[$_])" } else { "-$_ $($Made[$_])" } })
    return ("`$vm = New-VM $($given -join ' '); Add-ClusterVirtualMachineRole -Cluster $(Get-MoveQuoted $Cluster) -VMId `$vm.VMId " +
        "-Name $(Get-MoveQuoted $Made.Name)")
}

# What task T.1 says it does, and the commands it runs, for the test VM of a context.
function Get-MoveProveMakeText {
    param($Ctx)
    $made = Get-MoveProveVmParams -Ctx $Ctx
    $card = 'its card is not connected (the node has no switch with the name of the switch of this server)'
    if ($Ctx.Switch) { $card = "its card is on the switch '$($Ctx.Switch)'" }
    $version = ''
    if ("$($Ctx.Version)") { $version = "configuration version $($Ctx.Version) (the node and this server both run it), " }
    $what = "makes the VM $($Ctx.Name) on $($Ctx.Node.Name), in $($Ctx.Root)\$($Ctx.Name): generation 2, $version$($Ctx.Run.Cfg.MemoryGB) GB of memory, "
    $what += "one new empty disk that grows (it takes some MB now, $($Ctx.Run.Cfg.DiskGB) GB at most); $card."
    $more = 'It has no operating system and stays off. Then it gets a cluster role with its own name, as the VMs of the cluster have one.'
    return @{ What = @($what, $more); Command = (Get-MoveProveCommand -Made $made -Cluster "$($Ctx.Run.ClusterAddress)") }
}

# Task T.1 of the proof: the test VM is made in the cluster.
function New-MoveProveMakeStep {
    param($Ctx)
    $text = Get-MoveProveMakeText -Ctx $Ctx
    $why = 'the path is proven with a VM that is made for it, never with a VM that matters. It is moved to this server next, with the '
    $why += 'same tasks as any VM of the cluster.'
    $step = @{ Id = 'T.1'; Name = 'Make the test VM in the cluster'; Changes = 'cluster'; Marks = @("PLACES A VM ON THE NODE $($Ctx.Node.Name)")
        Ask = "Make the test VM $($Ctx.Name) on $($Ctx.Node.Name)?"; What = $text.What; Why = @($why); Command = $text.Command }
    $step.Action = { param($c) Invoke-MoveProveMake -Ctx $c }
    $step.Check = { param($c) Test-MoveProveMade -Ctx $c }
    return (New-FlowStep @step)
}

# The test VM as a row of the list of flow I, read now on its node, and what stops its move to this
# server: @{ Row; Why }. Row is $null when the VM cannot be read.
function Get-MoveProveRow {
    param($Run, $Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    if (-not $vm) { return @{ Row = $null; Why = @("it could not be read on $($Ctx.Node.Name)") } }
    $row = Get-MoveRow -Vm $vm -Fqdn "$($Ctx.Node.Fqdn)" -Side 'cluster' -Label "$($Ctx.Node.Name)"
    $target = Get-HostMoveTarget -Cfg $Run.Cfg
    $target.NoRepair = Get-MoveNoRepair -Run $Run
    Set-MoveInChosen -Target $target -Rows @($row)
    return @{ Row = $row; Why = @(Get-MoveInReasons -Run $Run -Row $row -Target $target | Where-Object { $_ }) }
}

# Moves the test VM to this server with the tasks of flow I. The run counts as one whose operator
# said yes to a move without the proof (this run is the proof), and the test VM is not asked about
# Azure: the wizard made it itself. Returns 0 when the test VM is on this server, else the exit code.
function Invoke-MoveProveMove {
    param($Run, $Ctx)
    $Run.Unproven = Get-TimeStamp
    $Run.Proving = $true
    $found = Get-MoveProveRow -Run $Run -Ctx $Ctx
    if (@($found.Why).Count -gt 0) {
        Write-Line 'FAIL' "The test VM $($Ctx.Name) cannot be moved to this server as it is: $(@($found.Why) -join '; ')."
        return 1
    }
    Set-MoveRunLive -Run $Run -Rows @($found.Row)
    $kinds = Confirm-MoveInSwitchKinds -Run $Run -Rows @($found.Row)
    if ($kinds.Code -ne 0) { return $kinds.Code }
    $Run.InSwitches = $kinds.Value
    $back = Confirm-MoveInCardsBack -Run $Run -Rows @($found.Row)
    if ($back.Code -ne 0) { return $back.Code }
    $Run.InBack = $back.Value
    Invoke-MoveInVM -Run $Run -Row $found.Row -Own $true
    Write-MoveEndTable -Run $Run
    if ("$(@($Run.Results)[-1].Kind)" -eq 'moved') { return 0 }
    $code = Get-MoveRunExit -Run $Run
    if ($code -eq 0) { $code = 1 }
    return $code
}

# Writes the proof once the test VM is on this server, and says that it stays here. Returns $true
# when the proof is in the record.
function Write-MoveProveProof {
    param($Run, $Ctx)
    $method = 'live'
    if ("$($Run.Method)" -eq 'copy' -or "$($Run.LastCtx.Plan.Method)" -eq 'copy') { $method = 'copy' }
    Set-MoveProof -Record $Run.Record -Cluster $Run.Cluster -Node "$($Ctx.Node.Name)" -Care 'proven' -Method $method
    if (-not (Save-MoveRecord -Record $Run.Record)) {
        Write-Line 'FAIL' "The test VM $($Ctx.Name) is on this server, but the proof could not be saved in $(Get-MoveRecordPath): see the WARN line."
        return $false
    }
    $how = 'directly'
    if ($method -eq 'copy') { $how = 'by copy' }
    Write-Line 'OK' "The path is proven for $($Run.Cluster): the test VM $($Ctx.Name) was made on $($Ctx.Node.Name) and moved to this server, $how."
    Write-Line 'INFO' "The test VM $($Ctx.Name) stays on this server, off. It holds nothing: remove it in Hyper-V Manager when you no longer need it."
    return $true
}

# The line after a proof that did not end: where its test VM is now, and what to do with it.
function Write-MoveProveLeft {
    param($Run, $Ctx)
    if (-not $Ctx.Id) { Write-Line 'INFO' 'No test VM was made. The path is not proven.'; return }
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Run.Nodes
    $do = "move it with 'Move VMs from the cluster to this server', or remove it there (its cluster role first, then the VM and its folder)"
    if ($where.Here -and @($where.Nodes).Count -eq 0) { $do = 'remove it in Hyper-V Manager when you no longer need it' }
    Write-Line 'WARN' "The path is not proven. The test VM $($Ctx.Name) is $(Get-MoveWhereText -Where $where). It holds nothing: $do."
}

# What a proof of an earlier version that did not end means for this run:
#   'none'  there is no such trip, or its test VM is on this server alone (the trip is closed, as
#           that version closed it);
#   'gone'  every node of the cluster is used and was asked, and the test VM is nowhere, or it went
#           to a server that is no node of this cluster: that trip can never be finished in this run;
#   'old'   anything else: its test VM is on a node, or is registered twice, or a node could not be
#           asked or is not used. The flow of that version brings it back, or says why it cannot.
function Get-MoveProveOldTrip {
    param($Run)
    $trip = Get-MoveTestTrip -Record $Run.Record
    if (-not $trip) { return 'none' }
    $where = Find-MoveVM -Id "$($trip.id)" -Nodes $Run.Nodes
    $nowhere = (@($where.Unread).Count -eq 0 -and @($where.Nodes).Count -eq 0)
    if ($nowhere -and $where.Here) { Close-MoveTestTrip -Run $Run -Trip $trip; return 'none' }
    if ($nowhere -and (Get-MoveForeignNode -Run $Run -Entry $trip)) { return 'gone' }
    if ($nowhere -and @($Run.Others | Where-Object { $_ }).Count -eq 0) { return 'gone' }
    return 'old'
}

# Flow T. Returns 0 when the path is proven; else the exit code of what stopped it (2 after a no, 3
# after a task that failed, 1 when a check stopped it or the test VM did not arrive).
function Invoke-MoveProve {
    param($Run)
    $old = Get-MoveProveOldTrip -Run $Run
    if ($old -eq 'old') {
        Write-Line 'INFO' 'A proof of an earlier version did not end. It is finished first, the way that version does it.'
        return (Invoke-MoveTest -Run $Run)
    }
    Write-Title 'Prove the path: a test VM from the cluster to this server'
    if ($old -eq 'gone') {
        $foreign = Get-MoveForeignNode -Run $Run -Entry (Get-MoveTestTrip -Record $Run.Record)
        Write-Line 'INFO' (Get-MoveOldTripText -Run $Run -Foreign $foreign)
    }
    if ($Run.Account.Why) { Write-MoveAccountFail -Run $Run; return 1 }
    $go = Confirm-RightsScope -Rows @(Get-RightsMoveRows -Link $Run.Link) -For 'the proof of the path'
    if ($go -ne 0) { return $go }
    $spot = Select-MoveProvePlace -Run $Run
    if ($spot.Code -ne 0) { return $spot.Code }
    $ctx = @{ Exit = $null; Run = $Run; Node = $spot.Node; Root = $spot.Root; Name = $spot.Name; Switch = $spot.Switch; Id = '' }
    $made = Invoke-FlowSteps -Title "Make the test VM $($ctx.Name) in the cluster" -Steps @(New-MoveProveMakeStep -Ctx $ctx) -Ctx $ctx
    if ($made.Exit -ne 0) { Write-MoveProveLeft -Run $Run -Ctx $ctx; return $made.Exit }
    $code = Invoke-MoveProveMove -Run $Run -Ctx $ctx
    if ($code -eq 0 -and (Write-MoveProveProof -Run $Run -Ctx $ctx)) { return 0 }
    Write-MoveProveLeft -Run $Run -Ctx $ctx
    if ($code -eq 0) { $code = 1 }
    return $code
}
