# Hooks of the stand-in world for the tests of flow I (Phase5.In*.Tests.ps1): things that happen to the servers while the wizard runs and that
# the world of the moves cannot do by itself. They are NEW mocks in this file; the world files of the others are not changed. A test sets
# a hook in $global:HVInHook and calls Install-HVInHooks (Initialize-HVIn does). Without a hook every mock does what the world does. ASCII only.
#
#   HVInHook.StartAfterMarking  VM names that are Running as soon as the marking ends (they were Off when the list was read)
#   HVInHook.GoneAfterMarking   VM names that are gone from the cluster as soon as the marking ends (deleted, or taken away)
#   HVInHook.MovesAfterMarking   VM name -> node (full name): the cluster moves the VM there as soon as the marking ends
#   HVInHook.NodeFlip           @{ Node = 'azl-n1'; After = n; State = 'Paused'; Drain = 'NotInitiated' }: after n reads of Get-ClusterNode
#                               the cluster shows that node in that state
#   HVInHook.RemoveMovesTo      a node (full name): the cluster moves the VM to it as its role is removed
#   HVInHook.NodesFailAfterMove  nodes (full names) that cannot be asked for their VMs once Move-VM ran
#   HVInHook.RoleStateAfterRead  @{ After = n; State = 'Pending' }: after n reads of a group by its VM id the role shows that state
#   HVInHook.BlockRecordAfterRemoval  $true: once the role is removed the record cannot be written any more
#   HVInHook.StateAfterMove     @{ VM name = 'Off' }: the VM has that state once Move-VM ran
#   HVInHook.RemoveDoesNothing  $true: Remove-ClusterGroup ends without an error and the role stays
#   HVInHook.MoveDoesNothing    VM names for which Move-VM ends without an error and moves nothing
#   HVInHook.MacAfterMove       VM names whose first card has another MAC address once Move-VM moved them
#   HVInSeen                    command name -> the entries of the record ("vm|way|result") as they were when the command was called

$global:HVInHook = @{}
$global:HVInSeen = @{}

# The entries of the record file as text, one per entry: "vm|way|result". Empty when there is no record.
function global:Get-HVInEntryTexts {
    $record = Get-HVInRecord
    if (-not $record) { return @() }
    return @(@($record.moves) | ForEach-Object { "$($_.vm)|$($_.way)|$($_.result)" })
}

# Keeps what the record said at the moment a command was called (the first call of that command only).
function global:Save-HVInSeen {
    param([string]$Command)
    if ($global:HVInSeen.ContainsKey($Command)) { return }
    $global:HVInSeen[$Command] = @(Get-HVInEntryTexts)
}

# The marking is over: the VMs of the hook are gone from their node, or the cluster moved them to another node.
function global:Step-HVInAfterMarking {
    foreach ($name in @($global:HVInHook.GoneAfterMarking)) {
        $vm = Get-HVInVm -Name "$name"
        if (-not $vm) { continue }
        foreach ($place in @($global:HVWorld.Nodes.Keys)) {
            Set-HVMoveList -Where $place -List @(Get-HVMoveList -Where $place | Where-Object { -not [object]::ReferenceEquals($_, $vm) })
        }
        $global:HVWorld.ClusterRoles.Remove("$($vm.VMId)".ToLower())
    }
    $moves = $global:HVInHook.MovesAfterMarking
    if (-not $moves) { return }
    foreach ($name in @($moves.Keys)) {
        $found = Get-HVMoveClusterVm -Id "$((Get-HVInVm -Name "$name").VMId)"
        if ($found) { Move-HVMoveBetweenNodes -Found $found -To "$($moves[$name])" }
    }
}

# The marking is over: the VMs of the hook are running now, and so are their cluster roles.
function global:Start-HVInVmsAfterMarking {
    Step-HVInAfterMarking
    foreach ($name in @($global:HVInHook.StartAfterMarking)) {
        $vm = Get-HVInVm -Name "$name"
        if (-not $vm) { continue }
        $vm.State = 'Running'
        $role = Get-HVInRole -Name "$name"
        if ($role) { $role.State = 'Online' }
    }
}

# One read of Get-ClusterNode more: after the number of reads that the hook names, the node is shown in another state.
function global:Step-HVInNodeFlip {
    $flip = $global:HVInHook.NodeFlip
    if (-not $flip) { return }
    $flip.Reads = [int]$flip.Reads + 1
    if ($flip.Reads -le [int]$flip.After) { return }
    $global:HVWorld.NodeNow[$flip.Node] = @{ State = "$($flip.State)"; Drain = "$($flip.Drain)" }
}

# One read of a group by its VM id more: after the number of reads that the hook names, every role shows the other state.
function global:Step-HVInRoleState {
    $flip = $global:HVInHook.RoleStateAfterRead
    if (-not $flip) { return }
    $flip.Reads = [int]$flip.Reads + 1
    if ($flip.Reads -le [int]$flip.After) { return }
    foreach ($role in @($global:HVWorld.ClusterRoles.Values)) { $role.State = "$($flip.State)" }
}

# The cluster moves the VM of a role that was just removed to another node (hook RemoveMovesTo).
function global:Invoke-HVInAfterRemoval {
    param($VMId)
    $to = "$($global:HVInHook.RemoveMovesTo)"
    if ($global:HVInHook.BlockRecordAfterRemoval) { Set-HVMoveRecordBlock -Part 'write' }
    if (-not $to) { return }
    $found = Get-HVMoveClusterVm -Id "$(@($VMId)[0])"
    if ($found) { Move-HVMoveBetweenNodes -Found $found -To $to }
}

# A card of the VM has another MAC address after the move (hook MacAfterMove).
function global:Invoke-HVInAfterMove {
    param($Report)
    $name = "$($Report.VM.Name)"
    $state = $global:HVInHook.StateAfterMove
    if ($state -and $state.ContainsKey($name)) { (Get-HVInVm -Name $name).State = "$($state[$name])" }
    if ($global:HVInHook.NodesFailAfterMove) { $global:HVWorld.VmRowsFail = @($global:HVInHook.NodesFailAfterMove) }
    if (@($global:HVInHook.MacAfterMove) -notcontains $name) { return }
    $found = @(Get-HVMoveWhere -Id "$($Report.VM.VMId)")[0]
    if ($found) { $found.Vm.TestNics[0].MacAddress = '00155DFFFFF1' }
}

function global:Install-HVInHooks {
    Mock Read-Key {
        Add-HVCall 'Read-Key'
        $key = $global:HVKeys.Dequeue()
        if ("$($key.Key)" -eq 'Enter') { Start-HVInVmsAfterMarking }
        $key
    }
    Mock Move-VM {
        $p = @{ Vm = $VM; DestinationHost = $DestinationHost; Storage = [bool]$IncludeStorage; Folder = $DestinationStoragePath }
        Add-HVMoveCall 'Move-VM' (Get-HVMoveArgs @p -Report $CompatibilityReport)
        Save-HVInSeen 'Move-VM'
        if (@($global:HVInHook.MoveDoesNothing) -contains "$($CompatibilityReport.VM.Name)") { return }
        Invoke-HVMoveExecute -Report $CompatibilityReport
        Invoke-HVInAfterMove -Report $CompatibilityReport
    }
    Install-HVInHooksCluster
}

function global:Install-HVInHooksCluster {
    Mock Get-ClusterNode {
        Add-HVMoveCall 'Get-ClusterNode' @{ Cluster = $Cluster; Name = "$Name" }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterNode'
        Step-HVInNodeFlip
        Get-HVMoveClusterNodes -Name $Name
    }
    Mock Remove-ClusterGroup {
        $a = @{ Cluster = $Cluster; VMId = "$VMId"; Name = "$Name"; RemoveResources = [bool]$RemoveResources; Force = [bool]$Force }
        Add-HVMoveCall 'Remove-ClusterGroup' $a
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Remove-ClusterGroup'
        Save-HVInSeen 'Remove-ClusterGroup'
        if ($global:HVInHook.RemoveDoesNothing) { return }
        Remove-HVMoveRole -Name $Name -VMId $VMId -Resources ([bool]$RemoveResources) -Force ([bool]$Force)
        Invoke-HVInAfterRemoval -VMId $VMId
    }
    Mock Get-ClusterGroup {
        Add-HVMoveCall 'Get-ClusterGroup' @{ Cluster = $Cluster; VMId = "$VMId"; Name = "$Name" }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterGroup' -Read
        if ($VMId) { Step-HVInRoleState }
        $groups = @(Get-HVMoveGroups -Name $Name -VMId $VMId)
        if ($VMId -and $groups.Count -eq 0 -and "$($global:HVWorld.MoveNotFound)" -ne 'empty') {
            Write-HVMoveNotFound -Text "No cluster group with the virtual machine ID '$(@($VMId)[0])' was found." -Target "$(@($VMId)[0])"
            return
        }
        if ($VMId) { Invoke-HVMoveClusterMoves -Id "$(@($VMId)[0])" }
        $groups
    }
}
