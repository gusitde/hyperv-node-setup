# The stand-in world of phase 5, part 4: the cluster commands (run on this server with -Cluster) and Install-HVMocksMove. ASCII only.
# The commands answer for the cluster of the world when -Cluster names it (its short name or its full name, any case) and throw as the
# real ones do for any other name. With the world key ClusterTools $false the commands do not exist (Get-Command finds nothing)
# and a call throws that the term is not recognized. There is no stub of Invoke-Command: a product that calls it fails the test.

$global:HVClusterCommandNames = @('Get-ClusterGroup', 'Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole', 'Get-ClusterSharedVolume',
    'Get-ClusterResource', 'Get-ClusterParameter', 'Get-ClusterOwnerNode', 'Get-ClusterNode')

# The check that every cluster command makes first: the tools are here, the cluster is the one of the world, nothing fails to read.
function global:Assert-HVMoveCluster {
    param([string]$Cluster, [string]$Command, [switch]$Read)
    $W = $global:HVWorld
    if ($W.ClusterTools -eq $false) { throw "The term '$Command' is not recognized as the name of a cmdlet, function, script file, or operable program." }
    $known = @("$($W.Cluster.Name)", "$($W.Cluster.Fqdn)")
    if (-not $Cluster -or $known -notcontains $Cluster) { throw "An error occurred while opening cluster '$Cluster'. The cluster was not found." }
    if ($Read -and $W.ClusterReadFails) { throw "$($W.ClusterReadFails)" }
}

# A name that shows as text and has a Name, as the owner node and the group of a cluster object do.
function global:New-HVMoveNamed {
    param([string]$Name)
    $o = [pscustomobject]@{ Name = $Name }
    $o | Add-Member -MemberType ScriptMethod -Name ToString -Value { "$($this.Name)" } -Force
    return $o
}

# The cluster group of a role as Get-ClusterGroup returns it.
function global:New-HVMoveGroup {
    param($Role)
    return [pscustomobject]@{ Name = "$($Role.Name)"; State = "$($Role.State)"; OwnerNode = (New-HVMoveNamed -Name "$($Role.Owner)")
        Priority = [int]$Role.Priority; GroupType = 'VirtualMachine'; VMId = [guid]"$($Role.VMId)"
        AntiAffinityClassNames = @($Role.AntiAffinity); FailoverThreshold = [uint32]$Role.FailoverThreshold
        FailoverPeriod = [uint32]$Role.FailoverPeriod; AutoFailbackType = "$($Role.AutoFailback)" }
}

# The role of a VM id, or the role of a group name; $null when there is none.
function global:Get-HVMoveRole {
    param([string]$Id = '', [string]$Name = '')
    $roles = $global:HVWorld.ClusterRoles
    if ($Id) { return $roles["$Id".ToLower()] }
    foreach ($k in @($roles.Keys | Sort-Object)) { if ($roles[$k].Name -eq $Name) { return $roles[$k] } }
    return $null
}

# The VM of a role on a node of the cluster: @{ Where; Vm } or $null.
function global:Get-HVMoveClusterVm {
    param([string]$Id)
    return (@(Get-HVMoveWhere -Id $Id | Where-Object { $_.Where -ne 'host' }) | Select-Object -First 1)
}

function global:Get-HVMoveGroups {
    param($Name, $VMId)
    if ($VMId) {
        $role = Get-HVMoveRole -Id "$(@($VMId)[0])"
        if ($role) { New-HVMoveGroup -Role $role }
        return
    }
    $roles = $global:HVWorld.ClusterRoles
    foreach ($k in @($roles.Keys | Sort-Object)) {
        if ($null -eq $Name -or $roles[$k].Name -eq "$Name") { New-HVMoveGroup -Role $roles[$k] }
    }
}

# Remove-ClusterGroup: the role is gone, the VM stays where it is (and is Off afterwards when the world key says the cluster stops it).
function global:Remove-HVMoveRole {
    param($Name, $VMId, [bool]$Resources, [bool]$Force)
    $W = $global:HVWorld
    if ($W.ClusterRemoveFails) { throw "$($W.ClusterRemoveFails)" }
    $role = $null
    if ($VMId) { $role = Get-HVMoveRole -Id "$(@($VMId)[0])" } else { $role = Get-HVMoveRole -Name "$Name" }
    if (-not $role) { throw 'The cluster group was not found.' }
    if (-not $Force) { throw 'Confirmation is needed and this session cannot ask: -Force is missing.' }
    if (-not $Resources) { throw "The group '$($role.Name)' is not empty: use -RemoveResources." }
    $W.ClusterRoles.Remove("$($role.VMId)".ToLower())
    $found = Get-HVMoveClusterVm -Id "$($role.VMId)"
    if (-not $found) { return }
    if ([int]$W.UnclusterPolls -gt 0) { $found.Vm | Add-Member -NotePropertyName PollsLeft -NotePropertyValue ([int]$W.UnclusterPolls) -Force }
    else { $found.Vm.IsClustered = $false }
    if ($W.RoleRemovalStops) { $found.Vm.State = 'Off' }
}

# Add-ClusterVirtualMachineRole: a role for a VM that stands on a node of the cluster.
function global:New-HVMoveRoleFor {
    param($VMId, [string]$Name = '')
    $W = $global:HVWorld
    if ($W.ClusterAddFails) { throw "$($W.ClusterAddFails)" }
    $id = "$(@($VMId)[0])"
    $found = Get-HVMoveClusterVm -Id $id
    if (-not $found) { throw "The virtual machine '$id' was not found on a node of the cluster." }
    if (Get-HVMoveRole -Id $id) { throw "The virtual machine '$($found.Vm.Name)' is clustered already." }
    Add-HVMoveRole -W $W -Vm $found.Vm -Node $found.Where -Group $Name
    if ($W.RoleAddStops) { $found.Vm.State = 'Off' }
    return (New-HVMoveGroup -Role (Get-HVMoveRole -Id $id))
}

# A shared volume as Get-ClusterSharedVolume returns it.
function global:New-HVMoveVolumeObject {
    param($V)
    $part = [pscustomobject]@{ Name = "$($V.Path)"; Size = [int64]([double]$V.SizeGB * 1GB); FreeSpace = [int64]([double]$V.FreeGB * 1GB)
        UsedSpace = [int64](([double]$V.SizeGB - [double]$V.FreeGB) * 1GB); PercentFree = [math]::Round(100 * [double]$V.FreeGB / [double]$V.SizeGB, 1) }
    $info = [pscustomobject]@{ FriendlyVolumeName = "$($V.Path)"; Partition = $part }
    if ("$($V.State)" -ne 'Online') { return [pscustomobject]@{ Name = "$($V.Name)"; State = "$($V.State)"; SharedVolumeInfo = $null } }
    return [pscustomobject]@{ Name = "$($V.Name)"; State = "$($V.State)"; SharedVolumeInfo = @($info) }
}

# The resources of all roles: one row per resource type of a role. Each carries the group it belongs to (as the cluster's own
# objects do) and, for the stand-in of Get-ClusterParameter, the id of the VM that its role cares for.
function global:Get-HVMoveResources {
    $roles = $global:HVWorld.ClusterRoles
    foreach ($k in @($roles.Keys | Sort-Object)) {
        $r = $roles[$k]
        foreach ($type in @($r.Types)) {
            $group = New-HVMoveGroup -Role $r
            # As with the cluster's own object, the text form of a resource's group is the group's name.
            $group | Add-Member -MemberType ScriptMethod -Name ToString -Value { "$($this.Name)" } -Force
            [pscustomobject]@{ Name = "$type $($r.Name)"; ResourceType = "$type"; OwnerGroup = $group; State = 'Online'; HVVmId = "$($r.VMId)" }
        }
    }
}

# Get-ClusterParameter: the private property VmID of a resource, the id of the VM that its role cares for. The product finds the role
# of a VM by it, so a read of it is a read of that VM's group (the world key ClusterMovesVm counts it, as with Get-ClusterGroup -VMId).
function global:Get-HVMoveParameter {
    param($Resource, [string]$Name)
    if ($Name -ne 'VmID') { throw "The stand-in knows only the parameter VmID, not '$Name'." }
    Add-HVMoveCall 'Get-ClusterParameter' @{ Resource = "$($Resource.Name)"; Name = $Name }
    if ("$($Resource.HVVmId)") { Invoke-HVMoveClusterMoves -Id "$($Resource.HVVmId)" }
    return [pscustomobject]@{ ClusterObject = "$($Resource.Name)"; Name = 'VmID'; Value = "$($Resource.HVVmId)" }
}

function global:Install-HVMocksMoveGroups {
    Mock Get-ClusterGroup {
        Add-HVMoveCall 'Get-ClusterGroup' @{ Cluster = $Cluster; VMId = "$VMId"; Name = "$Name" }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterGroup' -Read
        $groups = @(Get-HVMoveGroups -Name $Name -VMId $VMId)
        if ($VMId -and $groups.Count -eq 0 -and "$($global:HVWorld.MoveNotFound)" -ne 'empty') {
            Write-HVMoveNotFound -Text "No cluster group with the virtual machine ID '$(@($VMId)[0])' was found." -Target "$(@($VMId)[0])"
            return
        }
        if ($VMId) { Invoke-HVMoveClusterMoves -Id "$(@($VMId)[0])" }
        $groups
    }
    Mock Remove-ClusterGroup {
        $a = @{ Cluster = $Cluster; VMId = "$VMId"; Name = "$Name"; RemoveResources = [bool]$RemoveResources; Force = [bool]$Force }
        Add-HVMoveCall 'Remove-ClusterGroup' $a
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Remove-ClusterGroup'
        Remove-HVMoveRole -Name $Name -VMId $VMId -Resources ([bool]$RemoveResources) -Force ([bool]$Force)
    }
    Mock Add-ClusterVirtualMachineRole {
        Add-HVMoveCall 'Add-ClusterVirtualMachineRole' @{ Cluster = $Cluster; VMId = "$VMId"; Name = "$Name" }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Add-ClusterVirtualMachineRole'
        New-HVMoveRoleFor -VMId $VMId -Name $Name
    }
}

function global:Install-HVMocksMoveCluster {
    Install-HVMocksMoveGroups
    Mock Get-ClusterSharedVolume {
        Add-HVMoveCall 'Get-ClusterSharedVolume' @{ Cluster = $Cluster }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterSharedVolume' -Read
        foreach ($v in @($global:HVWorld.ClusterVolumes)) { New-HVMoveVolumeObject -V $v }
    }
    Mock Get-ClusterResource {
        Add-HVMoveCall 'Get-ClusterResource' @{ Cluster = $Cluster }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterResource' -Read
        Get-HVMoveResources
    }
    Mock Get-ClusterParameter { Get-HVMoveParameter -Resource $InputObject -Name "$Name" }
    Mock Get-ClusterOwnerNode {
        Add-HVMoveCall 'Get-ClusterOwnerNode' @{ Cluster = $Cluster; Group = "$Group" }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterOwnerNode' -Read
        $role = Get-HVMoveRole -Name "$Group"
        if (-not $role) { throw "The cluster group '$Group' was not found." }
        [pscustomobject]@{ ClusterObject = "$Group"; OwnerNodes = @($role.Preferred | ForEach-Object { New-HVMoveNamed -Name "$_" }) }
    }
    Mock Get-Command {
        $a = @{ ErrorAction = 'SilentlyContinue' }
        if ($null -ne $Name) { $a.Name = $Name }
        if ($null -ne $CommandType) { $a.CommandType = $CommandType }
        & $global:RealGetCommand @a
    }
    Mock Get-Command { $null } -ParameterFilter {
        $global:HVWorld.ClusterTools -eq $false -and @(@($Name) | Where-Object { $global:HVClusterCommandNames -contains "$_" }).Count -gt 0 }
}

# Get-VM with -Id (the old answers stay: no Id = the same VMs as before), and the DVD drives of a VM that carries its own (TestDvds).
# An id that the computer does not hold is an error of the category ObjectNotFound (world key MoveNotFound 'error', the default), or
# nothing ('empty'). A node that is not in the world cannot be reached when an id is asked for.
function global:Get-HVMoveVMs {
    param($ComputerName, $Name, $Id)
    $W = $global:HVWorld
    $cn = "$ComputerName".ToLower()
    $where = 'host'
    if ($cn) { $where = Resolve-HVMoveWhere $cn }
    if ($where -ne 'host' -and $W.VmRowsFail -contains $cn) { throw "cannot reach $ComputerName (WinRM)" }
    if ($where -ne 'host' -and $null -ne $Id -and -not $W.Nodes.ContainsKey($where)) { throw "cannot reach $ComputerName (WinRM)" }
    foreach ($x in @(Get-HVMoveList -Where $where)) {
        if ($null -ne $Name -and $x.Name -ne $Name) { continue }
        if ($null -ne $Id -and "$($x.VMId)" -ine "$Id") { continue }
        if ($null -ne $Id) { Step-HVMoveUncluster -Vm $x }
        $x
    }
}

function global:Install-HVMocksMoveReads {
    Mock Get-VM {
        Add-HVCall 'Get-VM'
        $found = @(Get-HVMoveVMs -ComputerName $ComputerName -Name $Name -Id $Id)
        if ($null -ne $Id -and $found.Count -eq 0 -and "$($global:HVWorld.MoveNotFound)" -ne 'empty') {
            Write-HVMoveNotFound -Text "Hyper-V was unable to find a virtual machine with ID '$Id'." -Target "$Id"
            return
        }
        $found
    }
    Mock Get-VMDvdDrive {
        Add-HVCall 'Get-VMDvdDrive'
        if ($VM -and $VM.PSObject.Properties['TestDvds']) { foreach ($x in @($VM.TestDvds)) { $x }; return }
        foreach ($x in @($global:HVWorld.Dvds)) { $x }
    }
}

# Call it last in BeforeEach (after Install-HVMocks and the builders).
# -RealAccount leaves Get-MoveTokenSids and Get-MoveAccountFlag as the product wrote them (a test of those functions).
function global:Install-HVMocksMove {
    param([switch]$RealAccount)
    Install-HVMocksMoveReads
    Install-HVMocksMoveSystem
    Install-HVMocksMoveFiles
    Install-HVMocksMoveCluster
    Install-HVMocksMoveEngine
    Install-HVMocksMoveStorage
    Install-HVMocksMoveNode
    Install-HVMocksMoveRights
    Install-HVMocksMoveBudget
    if (-not $RealAccount) { Install-HVMocksMoveAccount }
}
