# The stand-in world of step 16: two clusters, AZL-OLD (AZL-N1, AZL-N2) that the VMs leave and AZL-NEW (AZN-01) that
# takes them, in the domain corp.example. $global:HVAcross holds it: the clusters, where each VM is, the cluster roles,
# the volume, and every change in the order it was made (Calls). The mocks stand in for what the product reads and
# changes through chapter 1's move engine; the move by copy itself is one stand-in (Invoke-MoveCopySteps): it puts the VM
# on the other node, or fails when the world says so. Fictional names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8 in Chapter2.DryRun.Tests.ps1), which names every command with a changing verb
# that a part of chapter 2 may call. Own: the wizard's own functions of step 16 and of chapter 1 that carry such a verb
# and change nothing on a server themselves (they read, build a task, a plan or a row, or write the step's own record).
$global:HVAcrossOwn = @('Set-MoveCopyAsked',
    'Invoke-AcrossScanStep', 'Set-AcrossPlace', 'New-AcrossNode', 'New-MoveTarget', 'Invoke-MoveRead', 'Invoke-AcrossPageStep',
    'Invoke-AcrossMoveStep', 'Invoke-AcrossVm', 'Invoke-FlowSteps', 'Add-MoveListRow', 'Add-AcrossEntry', 'Add-AcrossResult', 'Set-AcrossEntry',
    'Set-AcrossGoText', 'New-AcrossVmCtx', 'New-AcrossCheckStep', 'New-AcrossCareOffStep', 'New-AcrossGoStep', 'New-AcrossCareOnStep',
    'New-AcrossVerifyStep', 'New-AcrossPutBackStep', 'New-AcrossPlan', 'New-MovePlan', 'Set-MoveCopyPlan', 'Invoke-AcrossCheck',
    'Invoke-AcrossCareOff', 'Invoke-AcrossGo', 'Invoke-AcrossCareOn', 'New-AcrossStartStep', 'New-AcrossOldStep', 'Set-AcrossOldText',
    'Add-AcrossFolderHint', 'Set-AcrossCarried', 'Set-AcrossStartRisk', 'Set-AcrossLeftPlace', 'Set-AcrossNames', 'Set-AcrossNow')
# May: the four parts of step 16 that call what changes something, each call after the question of its task: the
# cluster commands are installed on this server (task 16.1); the cluster role of a VM is removed in the cluster it
# leaves (task V.2), the VM is moved by the move by copy (task V.3), and a role is made for it in the cluster that
# takes it (task V.4), or again in the cluster it did not leave (task R.1), each through the wizard's own functions of
# chapter 1; and the old disk files that the move kept are deleted, with the folders of the VM that they leave empty,
# after the typed word yes of task V.7.
$global:HVAcrossMay = @{ 'Across/ScanStep.ps1' = @('Install-ClusterTools')
    'Across/VmWork.ps1' = @('Add-ClusterVMRole', 'Invoke-MoveCopySteps', 'Remove-ClusterVMGroup'); 'Across/VmEnd.ps1' = @('Add-ClusterVMRole')
    'Across/VmLast.ps1' = @('Remove-AcrossEmptyFolders', 'Remove-AcrossOldFiles', 'Remove-Item') }

# One VM as the move engine reads it (Get-MoveRows): the facts that its rules judge, all fit for a move unless changed.
function global:New-HVAcrossRow {
    param([string]$Name, [string]$Id, [string]$On = 'AZL-N1', [string]$State = 'Running', [double]$UsedGB = 20, [bool]$Clustered = $true)
    $card = @{ Name = 'Network Adapter'; Switch = 'ConvergedSwitch(compute)'; Mac = '00155D010203'; DynamicMac = $true; Ips = @(); Vlan = 'untagged'
        Profile = ''; ProfileWhy = '' }
    $folder = "C:\ClusterStorage\UserStorage_1\$Name"
    return [pscustomobject]@{ side = 'cluster'; computer = $On; name = $Name; id = $Id; state = $State; running = ($State -eq 'Running')
        version = '11.0'; generation = 2; memoryGB = 4; memNeedGB = 4; usedGB = $UsedGB; passThrough = 0; sharedDisk = $false; devices = 0; iso = 0
        tpm = $false; replication = ''; checkpoints = 0; clustered = $Clustered; compat = $true; platform = $false; path = $folder
        cards = @($card); startAction = 'StartIfRunning'; startDelay = '0'; status = 'Operating normally'; statusOk = $true
        files = @(@{ Path = "$folder\Virtual Hard Disks\$Name.vhdx"; Parents = @() }); factsWhy = @() }
}

# A cluster as Find-Cluster answers: its name, its full name, and its nodes, all up.
function global:New-HVAcrossCluster {
    param([string]$Name, [string[]]$Nodes)
    $list = @($Nodes | ForEach-Object { [pscustomobject]@{ Name = $_; Fqdn = "$($_.ToLowerInvariant()).corp.example"; State = 'Up' } })
    return @{ Error = ''; Name = $Name; Fqdn = "$($Name.ToLowerInvariant()).corp.example"; Domain = 'corp.example'; AdDomain = 'corp.example'; Nodes = $list }
}

# The world: APP-VM-01 runs on AZL-N1 with a cluster role, APP-VM-02 is off on AZL-N2 without one; AZL-NEW has one
# workload volume with room. Ask holds the names that the two questions of the scan are answered with, Mark the
# names of the VMs that are marked, Sum what the copy of a VM came to (as Copy-MoveFiles returns it; none: not measured).
function global:Set-HVAcross {
    $one = '11111111-1111-4111-8111-111111111111'
    $two = '22222222-2222-4222-8222-222222222222'
    $volume = @{ Name = 'Cluster Virtual Disk (UserStorage_1)'; Disk = 'UserStorage_1'; Path = 'C:\ClusterStorage\UserStorage_1'; State = 'Online'
        FreeGB = 500; SizeGB = 1000; Infra = $false }
    $global:HVAcross = @{ Ask = @('AZL-OLD', 'AZL-NEW'); Asked = 0; Mark = @('APP-VM-01'); Calls = (New-Object System.Collections.ArrayList)
        Clusters = @{ 'AZL-OLD' = (New-HVAcrossCluster -Name 'AZL-OLD' -Nodes 'AZL-N1', 'AZL-N2')
            'AZL-NEW' = (New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01') }
        Rows = @((New-HVAcrossRow -Name 'APP-VM-01' -Id $one), (New-HVAcrossRow -Name 'APP-VM-02' -Id $two -On 'AZL-N2' -State 'Off' -Clustered $false))
        Roles = @{ 'AZL-OLD' = @{ $one = 'APP-VM-01' }; 'AZL-NEW' = @{} }; Volumes = @($volume); Sku = @{}; Closed445 = @(); Unknown = @()
        Cloud = 'no'; CopyFails = ''; FolderState = 'none'; FolderFiles = @(); Switches = @('ConvergedSwitch(compute)'); NodeSwitches = @{}
        Tools = $true; Seconds = 95; Refuse = @(); Place = ''; Guesses = @(); Controllers = @('dc-01.corp.example'); DcFails = $false
        Old = @{}; OldBlind = $false; Silent = @(); StaysOff = @(); FailsAfter = ''; Carries = @{}; Address = @{}; Folders = @{}
        NewIps = @(); Pings = @(); Mute = @(); Searched = @() }
}

# The cluster that a -Cluster value means: its own name, or a node of it when the world names that as its address.
function global:Get-HVAcrossKey {
    param([string]$Cluster)
    if ($global:HVAcross.Roles.ContainsKey($Cluster)) { return $Cluster }
    return (Get-HVAcrossClusterOf -Node (Get-HVAcrossNodeName $Cluster))
}

# What a cluster role carries: the defaults of a cluster, changed by what the world says of it (Carries, by the
# cluster and the VM: @{ 'AZL-OLD <id>' = @{ Priority = 3000 } }). A role that is made anew has the defaults alone.
function global:Get-HVAcrossCarries {
    param([string]$Cluster, [string]$Id)
    $facts = @{ Priority = 2000; Preferred = @(); AntiAffinity = @(); FailoverThreshold = '4294967295'; FailoverPeriod = '6'; AutoFailback = '0' }
    $set = $global:HVAcross.Carries["$Cluster $Id"]
    if ($set) { foreach ($key in $set.Keys) { $facts[$key] = $set[$key] } }
    return $facts
}

# The node of a full name, and the cluster of a node.
function global:Get-HVAcrossNodeName { param([string]$Fqdn) return ("$Fqdn" -split '\.')[0].ToUpperInvariant() }
function global:Get-HVAcrossClusterOf {
    param([string]$Node)
    $has = { param($name) @($global:HVAcross.Clusters[$name].Nodes | ForEach-Object { $_.Name }) -contains $Node }
    return "$(@($global:HVAcross.Clusters.Keys | Where-Object { & $has $_ })[0])"
}

# A VM as Hyper-V returns it on one node: there only when the world has it on that node.
function global:Get-HVAcrossVm {
    param([string]$Id, [string]$Fqdn)
    $row = @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq $Id -and "$($_.computer)" -eq (Get-HVAcrossNodeName $Fqdn) })[0]
    if (-not $row) { return $null }
    $cluster = Get-HVAcrossClusterOf -Node "$($row.computer)"
    $role = $global:HVAcross.Roles[$cluster].ContainsKey($Id)
    $beat = ''
    if ($row.running) { $beat = 'OkApplicationsHealthy' }
    if ($row.running -and "$($row.computer)" -eq 'AZN-01' -and $global:HVAcross.Silent -contains "$($row.name)") { $beat = 'NoContact' }
    return [pscustomobject]@{ Name = "$($row.name)"; VMId = [guid]$Id; State = "$($row.state)"; IsClustered = $role; Heartbeat = $beat
        Path = "$($row.path)" }
}

# The cluster role of a VM as Get-MoveRoleState answers: on the node of that cluster that has the VM, else stopped, on its first node.
function global:Get-HVAcrossRole {
    param([string]$Cluster, [string]$Id)
    $key = Get-HVAcrossKey -Cluster $Cluster
    $name = "$($global:HVAcross.Roles[$key][$Id])"
    if (-not $name) { return @{ State = 'none'; Group = $null; Why = '' } }
    $nodes = @($global:HVAcross.Clusters[$key].Nodes | ForEach-Object { "$($_.Name)" })
    $row = @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq $Id -and $nodes -contains "$($_.computer)" })[0]
    $state = 'Offline'
    if ($row.running) { $state = 'Online' }
    $group = Get-HVAcrossCarries -Cluster $key -Id $Id
    $group += @{ Name = $name; State = $state; Owner = "$(@(@($row.computer) + $nodes | Where-Object { $_ })[0])"
        Types = @('Virtual Machine', 'Virtual Machine Configuration') }
    return @{ State = 'role'; Why = ''; Group = $group }
}

# The stand-in of the move by copy: it fails with the sentence of the world, or puts the VM on the other node.
function global:Invoke-HVAcrossCopy {
    param($Plan, $Cfg)
    $said = "copy $($Plan.Row.name) $($Plan.FromLabel)>$($Plan.ToLabel) direct=$([bool]$Plan.Direct) verify=$($Cfg.CopyVerify)"
    foreach ($key in @($Plan.Switches.Keys | Sort-Object)) { $said += " switch:$key>$($Plan.Switches[$key])" }
    [void]$global:HVAcross.Calls.Add($said)
    $global:HVAcross.Cfg = $Cfg
    $undone = 'Nothing was moved: the copies were removed, and it was started again where it was.'
    if ("$($global:HVAcross.CopyFails)") { throw "$($global:HVAcross.CopyFails). $undone" }
    $row = @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq "$($Plan.Row.id)" })[0]
    $row.computer = "$($Plan.ToLabel)"
    $row.path = "$($Plan.Folder)"
    if ($global:HVAcross.StaysOff -contains "$($row.name)") { $row.state = 'Off'; $row.running = $false }
    if ($Plan.Keep) { $Plan.Kept = @($row.files | ForEach-Object { "$($_.Path)" }) }
    foreach ($kept in @($Plan.Kept)) { $global:HVAcross.Old["$kept"] = [int64]21474836480 }
    $row.files = @($row.files | ForEach-Object { @{ Path = "$($Plan.Folder)\Virtual Hard Disks\$(("$($_.Path)" -split '\\')[-1])"; Parents = @() } })
    if ($Plan.Keep) { Write-MoveKept -Plan $Plan -Old @($Plan.Kept | ForEach-Object { @{ Source = "$_" } }) }
    # FailsAfter: the VM is off its node and on the other one, and the move fails after that (its start, say)
    if ("$($global:HVAcross.FailsAfter)") { throw "$($global:HVAcross.FailsAfter)" }
    return [int]$global:HVAcross.Seconds
}

# The reads of the two clusters and their nodes.
function global:Install-HVAcrossReads {
    Mock Test-ClusterTools { [bool]$global:HVAcross.Tools }
    Mock Get-MoveClusterAddress {
        $name = "$($Link.Cluster.Name)"
        if ($global:HVAcross.Address.ContainsKey($name)) { return "$($global:HVAcross.Address[$name])" }
        return $name
    }
    Mock Test-TcpPort { $global:HVAcross.Closed445 -notcontains (Get-HVAcrossNodeName $ComputerName) }
    Mock Get-NodeFacts {
        $node = Get-HVAcrossNodeName $Fqdn
        $sku = '406'
        if ($global:HVAcross.Sku.ContainsKey($node)) { $sku = "$($global:HVAcross.Sku[$node])" }
        $known = ($global:HVAcross.Unknown -notcontains $node)
        $switches = @($global:HVAcross.Switches)
        if ($global:HVAcross.NodeSwitches.ContainsKey($node)) { $switches = @($global:HVAcross.NodeSwitches[$node]) }
        $types = @{}
        foreach ($one in $switches) { $types["$one"] = 'External' }
        @{ Known = $known; Reachable = $known; Error = 'Access is denied.'; Os = 'Microsoft Azure Stack HCI'; Build = '26100'; Sku = $sku
            Versions = @('11.0', '12.0'); Switches = $switches; SwitchTypes = $types }
    }
    Mock Get-MoveRows { @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -eq $Label }) }
    Mock Get-NodeArcAgent { @{ State = "$($global:HVAcross.Cloud)"; Why = '' } }
}

# The VMs of one node as a twin check reads them: id, name, state, and no fixed MAC address.
function global:Get-HVAcrossNames {
    param([string]$Fqdn)
    $there = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -eq (Get-HVAcrossNodeName $Fqdn) })
    return @($there | ForEach-Object { [pscustomobject]@{ id = "$($_.id)"; name = "$($_.name)"; state = "$($_.state)"; macs = @() } })
}

# Where a VM is, as Find-MoveVM answers: only the nodes that it is given are asked (Searched), and one that is mute (Mute)
# does not answer.
function global:Find-HVAcrossVm {
    param([string]$Id, [object[]]$Nodes)
    $asked = @($Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    $global:HVAcross.Searched = @($global:HVAcross.Searched) + $asked
    $mute = @($asked | Where-Object { $global:HVAcross.Mute -contains $_ })
    $at = @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq $Id } | ForEach-Object { "$($_.computer)" })
    return @{ Here = $false; Nodes = @($at | Where-Object { $asked -contains $_ -and $mute -notcontains $_ }); Unread = $mute; Planned = @() }
}

# The reads of the place, and of one VM right before its move.
function global:Install-HVAcrossPlace {
    Mock Get-ClusterVolumes { @($global:HVAcross.Volumes | ForEach-Object { $_.Clone() }) }
    Mock Get-NodePoolRoom { @{ Known = $true; Why = ''; FreeGB = $Volume.FreeGB; Limit = 'volume'; Thin = $false; PoolRoomGB = $Volume.FreeGB } }
    Mock Get-NodeFreeMemoryGB { @{ GB = 64; Why = '' } }
    Mock Get-MoveNames { @(Get-HVAcrossNames -Fqdn $Fqdn) }
    Mock Get-ClusterStorageHealth { @{ known = $true; unhealthy = @(); jobs = 0; error = '' } }
    Mock Find-MoveVM { Find-HVAcrossVm -Id $Id -Nodes $Nodes }
    Mock Get-MoveVM { Get-HVAcrossVm -Id $Id -Fqdn $Fqdn }
    Mock Get-MoveRow { @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq "$($Vm.VMId)" })[0] }
    Mock Get-MoveRoleState { Get-HVAcrossRole -Cluster $Cluster -Id $Id }
    Mock Get-ClusterNodeNow { '' }
    Mock Get-ClusterNode { Get-HVAcrossStates -Cluster "$Cluster" }
    Mock Get-AcrossNodeVms { Get-HVAcrossUsers -Fqdn $Fqdn }
    Mock Get-NodeFolderFiles {
        # Folders: the files of one folder of one node ('AZN-01 C:\...' = names); any other folder is as FolderState says
        $key = "$(Get-HVAcrossNodeName $Fqdn) $Path"
        if ($global:HVAcross.Folders.ContainsKey($key)) { return @{ State = 'files'; Files = @($global:HVAcross.Folders[$key]) } }
        @{ State = "$($global:HVAcross.FolderState)"; Files = @($global:HVAcross.FolderFiles) }
    }
    Mock Get-MoveFolderTrust { @() }
    Mock Test-MoveCopyHard { $false }
    # The network of a VM after its move: the addresses that it reports then (NewIps), and those that answer a ping (Pings)
    Mock Get-MoveCards { @(@{ Name = 'Network Adapter'; Mac = '00155D0A0B0C'; DynamicMac = $true; Ips = @($global:HVAcross.NewIps) }) }
    Mock Test-MoveGuest { $global:HVAcross.Pings -contains $Ip }
}

# What changes something, each noted in the order it was called, and the marking of the VMs.
function global:Install-HVAcrossChanges {
    Mock Remove-ClusterVMGroup {
        [void]$global:HVAcross.Calls.Add("role-off $Cluster $Id")
        $key = Get-HVAcrossKey -Cluster $Cluster
        $global:HVAcross.Roles[$key].Remove($Id)
        $global:HVAcross.Carries.Remove("$key $Id")
        $global:HVAcross.NotedAtRemoval = @(Get-HVAcrossRecord)
    }
    Mock Wait-MoveUnclustered { '' }
    Mock Get-MoveCopyReady { [void]$global:HVAcross.Calls.Add("ready $($Plan.Row.name)"); @(@{ Kind = 'disk'; Leaf = 'x.vhdx' }) }
    Mock Invoke-MoveCopySteps { $Run.Sum = $global:HVAcross.Sum; Invoke-HVAcrossCopy -Plan $Plan -Cfg $Cfg }
    Mock Add-ClusterVMRole {
        [void]$global:HVAcross.Calls.Add("role-on $Cluster $Name")
        $global:HVAcross.Roles[(Get-HVAcrossKey -Cluster $Cluster)][$Id] = $Name
    }
    Mock Select-MoveVMs {
        $marked = @($Rows | Where-Object { $global:HVAcross.Mark -contains "$($_.name)" })
        if ($marked.Count -eq 0) { return @{ Code = 2; Rows = @() } }
        return @{ Code = 0; Rows = $marked }
    }
    Mock Show-ReportPages { }
    Install-HVAcrossOld
}

# The VM that is started by task V.6, and the old disk files that a move kept (Old: path -> bytes), each looked at
# and deleted in the world alone (a path that the world does not hold goes to the real command).
function global:Install-HVAcrossOld {
    Mock Start-MoveCopyVM {
        [void]$global:HVAcross.Calls.Add("start $($Plan.Row.name)")
        $row = @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq "$($Plan.Row.id)" })[0]
        $row.state = 'Running'; $row.running = $true
    }
    Mock Get-MoveKeptFile {
        $state = 'gone'
        if ($global:HVAcross.Old.ContainsKey("$Path")) { $state = 'there' }
        if ($global:HVAcross.OldBlind) { $state = 'unread' }
        @{ Path = "$Path"; Open = "$Path"; State = $state; Bytes = [int64]$global:HVAcross.Old["$Path"] }
    }
    Mock Remove-Item -ParameterFilter { $global:HVAcross.Old.ContainsKey("$LiteralPath") } {
        [void]$global:HVAcross.Calls.Add("delete $LiteralPath"); $global:HVAcross.Old.Remove("$LiteralPath")
    }
}

# The answers to the questions which cluster is meant, in their order (Ask), and what the names answer.
function global:Install-HVAcrossDirectory {
    Mock Read-ClusterChoice {
        $name = $global:HVAcross.Ask[$global:HVAcross.Asked]; $global:HVAcross.Asked++
        @{ Name = "$name"; Place = "$($global:HVAcross.Place)" }
    }
    Install-HVAcrossFind
}

# The clusters by their names and the directory of the domain: the cluster that a name or a node answers for (a name
# in Refuse refuses Kerberos), the computers next to the name of a cluster (each takes a connection), and the domain
# controllers that the directory names, or a directory that does not answer.
function global:Install-HVAcrossFind {
    Mock Find-Cluster {
        $key = "$Name".ToUpperInvariant()
        if ($global:HVAcross.Refuse -contains $key) { return @{ Error = "'$Name' could not be asked with Kerberos (0x80090322)."; Name = ''; Nodes = @() } }
        $found = $global:HVAcross.Clusters[$key]
        $of = Get-HVAcrossClusterOf -Node (Get-HVAcrossNodeName $Name)
        if (-not $found -and $of) { $found = $global:HVAcross.Clusters[$of] }
        if ($found) { return $found }
        return @{ Error = "'$Name' does not answer as a cluster."; Name = ''; Fqdn = ''; Nodes = @() }
    }
    Mock Get-ChapterTwoClusterNodeGuesses { @($global:HVAcross.Guesses) }
    Mock Test-ChapterTwoRemotePort { $true }
    Mock Get-ChapterTwoPlanControllers {
        if ($global:HVAcross.DcFails) { throw 'The specified domain either does not exist or could not be contacted.' }
        @($global:HVAcross.Controllers)
    }
}

# Every stand-in of step 16.
function global:Install-HVAcrossMocks {
    Install-HVAcrossReads; Install-HVAcrossDirectory; Install-HVAcrossPlace
    Install-HVAcrossUse
    Install-HVAcrossChanges
}

# The record of step 16 as the tasks left it: its entries, or none when there is no file.
function global:Get-HVAcrossRecord {
    $path = Join-Path (Get-HVFolder) 'HyperV-Node.cluster-moves.json'
    if (-not [System.IO.File]::Exists($path)) { return @() }
    return @(([System.IO.File]::ReadAllText($path) | ConvertFrom-Json).moves)
}
