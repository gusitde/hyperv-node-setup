# The world of step 16 (Helpers/Extra.Across.ps1, Extra.AcrossCut.ps1) when one server stands in both clusters: AZL-OLD still lists AZL-N3
# as down, and that server was installed again and is a node of AZL-NEW now, under the same name or under another one. Fictional names
# only. ASCII only.

# The world: the nodes of both clusters, AZL-N3 of AZL-OLD down, and the service tag that a cluster names for a node (@{ node = tag }).
# A full name leads to the one of two namesakes that is not down: the stand-in of the other files takes the first cluster that has it.
function global:Reset-HVTwin {
    param([string[]]$New = @('AZL-N3'), [string[]]$Old = @('AZL-N3', 'AZL-N1', 'AZL-N2'), [hashtable]$OldTags = @{}, [hashtable]$NewTags = @{})
    Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
    Set-Item -Path 'function:global:Get-HVAcrossClusterOf' -Value (Get-Item -Path 'function:Get-HVTwinClusterOf').ScriptBlock
    $all = $global:HVAcross.Clusters
    $all['AZL-OLD'] = New-HVAcrossCluster -Name 'AZL-OLD' -Nodes $Old
    $all['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes $New
    foreach ($node in @($all['AZL-OLD'].Nodes | Where-Object { $_.Name -eq 'AZL-N3' })) { $node.State = 'Down' }
    foreach ($node in $all['AZL-OLD'].Nodes) { $node | Add-Member -NotePropertyName Serial -NotePropertyValue "$($OldTags[$node.Name])" }
    foreach ($node in $all['AZL-NEW'].Nodes) { $node | Add-Member -NotePropertyName Serial -NotePropertyValue "$($NewTags[$node.Name])" }
}

# The cluster of a node by its name, for that world.
function global:Get-HVTwinClusterOf {
    param([string]$Node)
    $found = foreach ($name in $global:HVAcross.Clusters.Keys) {
        foreach ($one in @($global:HVAcross.Clusters[$name].Nodes | Where-Object { $_.Name -eq $Node })) {
            [pscustomobject]@{ In = "$name"; Down = ($one.State -eq 'Down') }
        }
    }
    return "$(@($found | Sort-Object Down)[0].In)"
}

# The same with the proof: both clusters name one service tag for AZL-N3 of AZL-OLD and for that node of AZL-NEW.
function global:Reset-HVTwinKnown {
    param([string]$New = 'AZL-N3')
    Reset-HVTwin -New $New -OldTags @{ 'AZL-N1' = 'ABC1231'; 'AZL-N2' = 'ABC1232'; 'AZL-N3' = 'abc1233 ' } -NewTags @{ $New = 'ABC1233' }
}

# APP-VM-01 is on a node of AZL-NEW since a move from AZL-N3 of AZL-OLD whose run was cut off then. A file of its old path is on every node.
function global:Set-HVTwinReached {
    param([string]$On)
    $disk = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
    $global:HVAcross.Mark = @()
    $global:HVAcross.Rows[0].computer = $On
    $global:HVAcross.Roles['AZL-OLD'] = @{}
    $global:HVAcross.Roles['AZL-NEW'] = @{ '11111111-1111-4111-8111-111111111111' = 'APP-VM-01' }
    $global:HVAcross.Old[$disk] = [int64]21474836480
    $entry = New-HVAcrossStarted
    $entry.fromNode = 'AZL-N3'; $entry.toNode = $On; $entry.disks = @($disk)
    Save-HVAcrossMoves -Moves @($entry)
}

# A node as a hand-made scan holds it.
function global:New-HVTwinNode {
    param([string]$Name, [string]$State = 'Up', [string]$Domain = 'corp.example')
    return @{ Name = $Name; Own = $Name; Fqdn = "$($Name.ToLowerInvariant()).$Domain"; State = $State; Why = '' }
}

# An open move from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW, as the step holds it once it was read (Across/Left.ps1): the VM is on $Nodes,
# and the files in the folder of its copy are of $Of.
function global:New-HVTwinOpen {
    param([string]$At = 'source', [string[]]$Nodes = @('AZL-N3 of AZL-OLD'), [string]$Of = 'none', [string]$Say = '')
    $entry = New-HVAcrossStarted
    $entry.fromNode = 'AZL-N3'; $entry.toNode = 'AZL-N3'; $entry.disks = @()
    return @{ Entry = $entry; Later = $false; Closed = $false; At = $At; Known = $true; Clear = $true
        Where = @{ Here = $false; Nodes = $Nodes; Unread = @(); Planned = @(); Unasked = @(); Held = @() }
        Node = @{ Name = "$($Nodes | Select-Object -First 1)"; Fqdn = 'azl-n3.corp.example'; Why = '' }
        Vm = [pscustomobject]@{ State = 'Off'; IsClustered = $true }; Files = @{ Of = $Of; Say = $Say }
        Old = @(); OldUse = $null; Set = ''; Twins = @{ From = $true; To = $true } }
}

# A server joins a cluster of the world, or is taken out of it: that cluster lists it no more.
function global:Add-HVTwinNode {
    param([string]$Cluster, [string]$Name, [string]$Domain = 'corp.example')
    $of = $global:HVAcross.Clusters[$Cluster]
    if (@($of.Nodes | Where-Object { $_.Name -eq $Name }).Count -gt 0) { return }
    $of.Nodes = @($of.Nodes) + @([pscustomobject]@{ Name = $Name; Fqdn = "$($Name.ToLowerInvariant()).$Domain"; State = 'Up'; Serial = '' })
}
function global:Remove-HVTwinNode {
    param([string]$Cluster, [string]$Name)
    $of = $global:HVAcross.Clusters[$Cluster]
    $of.Nodes = @($of.Nodes | Where-Object { $_.Name -ne $Name })
}

# AZL-N3 goes over: AZL-OLD lists it no more, or goes on listing it as down (-Listed), and it is a node of AZL-NEW under its old name.
function global:Move-HVTwinOver {
    param([switch]$Listed)
    if ($Listed) { Set-HVAcrossState -Node 'AZL-N3' -State 'Down' } else { Remove-HVTwinNode -Cluster 'AZL-OLD' -Name 'AZL-N3' }
    Add-HVTwinNode -Cluster 'AZL-NEW' -Name 'AZL-N3'
}

# The disk of a path as the server of a full name shows it: on AZL-OLD the old one, and on AZL-NEW, under the same path, the one that the VM
# runs on. A delete is noted with the cluster whose disk it takes. $Then happens right before the look with the number $At (0: never).
function global:Set-HVTwinFiles {
    param([int]$At = 0, [scriptblock]$Then = { })
    $global:HVTwinLook = @{ Count = 0; At = $At; Then = $Then }
    Mock Get-MoveKeptFile {
        $global:HVTwinLook.Count++
        if ($global:HVTwinLook.Count -eq $global:HVTwinLook.At) { & $global:HVTwinLook.Then }
        $open = "the disk of $(Get-HVAcrossClusterOf -Node (Get-HVAcrossNodeName $Fqdn)) at $Path"
        if (@($global:HVAcross.Calls) -contains "delete $open") { return @{ Path = "$Path"; Open = $open; State = 'gone'; Bytes = [int64]0 } }
        $global:HVAcross.Old[$open] = [int64]21474836480
        @{ Path = "$Path"; Open = $open; State = 'there'; Bytes = [int64]21474836480 }
    }
}

# APP-VM-01 is on AZL-N3 of AZL-OLD, which is up, and AZL-NEW has AZN-01 alone. The VM runs, or is off (-Off).
function global:Reset-HVTwinSource {
    param([switch]$Off)
    Reset-HVTwin -New 'AZN-01'
    Set-HVAcrossState -Node 'AZL-N3' -State 'Up'
    $row = $global:HVAcross.Rows[0]
    $row.computer = 'AZL-N3'
    if ($Off) { $row.state = 'Off'; $row.running = $false }
}

# Two servers of one name that are both up, in two domains: azl-n3.old.example is AZL-N3 of AZL-OLD, azl-n3.corp.example AZL-N3 of AZL-NEW, and
# APP-VM-01 is on the first. With -Join AZL-NEW has AZN-01 alone, and APP-VM-01 is on that node of AZL-OLD, whose namesake may join later.
# What the clusters are asked for the state of, and the servers whose files are looked at, are kept (HVTwinAsked).
function global:Reset-HVTwinUp {
    param([string]$Join = '')
    Reset-HVTwin
    $global:HVTwinAsked = @{ States = @(); Files = @(); Late = $Join }
    Set-Item -Path 'function:global:Get-HVAcrossNodeName' -Value (Get-Item -Path 'function:Get-HVTwinNameOf').ScriptBlock
    Set-Item -Path 'function:global:Get-HVAcrossClusterOf' -Value (Get-Item -Path 'function:Get-HVTwinUpOf').ScriptBlock
    Set-Item -Path 'function:global:Get-HVAcrossRole' -Value (Get-Item -Path 'function:Get-HVTwinUpRole').ScriptBlock
    $all = $global:HVAcross.Clusters
    foreach ($node in $all['AZL-OLD'].Nodes) { $node.State = 'Up'; $node.Fqdn = "$($node.Name.ToLowerInvariant()).old.example" }
    $global:HVAcross.Rows[0].computer = 'AZL-N3 of AZL-OLD'
    if ($Join) { $all['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01'; $global:HVAcross.Rows[0].computer = $Join }
    Mock Get-ClusterNodeNow {
        $global:HVTwinAsked.States += "$Cluster $Name"
        if (@($global:HVAcross.Clusters[$Cluster].Nodes | ForEach-Object { $_.Name }) -notcontains $Name) { return "$Name could not be read now: not found" }
        ''
    }
    Mock Get-MoveKeptFile {
        $global:HVTwinAsked.Files += "$Fqdn"
        $state = 'gone'
        if ($global:HVAcross.Old.ContainsKey("$Path")) { $state = 'there' }
        @{ Path = "$Path"; Open = "$Path"; State = $state; Bytes = [int64]$global:HVAcross.Old["$Path"] }
    }
}

# For that world: what step 16 calls the node of a full name, the cluster of a node that it calls so, and the role of a VM on such a node.
function global:Get-HVTwinNameOf {
    param([string]$Fqdn)
    $name = ("$Fqdn" -split '\.')[0].ToUpperInvariant()
    if ($name -eq 'AZL-N3' -and -not $global:HVTwinAsked.Late -and "$Fqdn" -like '*.old.example') { return 'AZL-N3 of AZL-OLD' }
    if ($name -eq $global:HVTwinAsked.Late -and "$Fqdn" -like '*.corp.example') { return "$name of AZL-NEW" }
    return $name
}
function global:Get-HVTwinUpOf {
    param([string]$Node)
    if ($Node -like '* of *') { return ($Node -split ' of ')[1] }
    if ($Node -eq 'AZN-01' -or ($Node -eq 'AZL-N3' -and -not $global:HVTwinAsked.Late)) { return 'AZL-NEW' }
    if ($Node -like 'AZL-N*') { return 'AZL-OLD' }
    return ''
}
function global:Get-HVTwinUpRole {
    param([string]$Cluster, [string]$Id)
    $key = Get-HVAcrossKey -Cluster $Cluster
    $name = "$($global:HVAcross.Roles[$key][$Id])"
    if (-not $name) { return @{ State = 'none'; Group = $null; Why = '' } }
    $row = @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq $Id })[0]
    $state = 'Offline'
    if ($row.running -and (Get-HVTwinUpOf -Node "$($row.computer)") -eq $key) { $state = 'Online' }
    $group = Get-HVAcrossCarries -Cluster $key -Id $Id
    $group += @{ Name = $name; State = $state; Owner = ("$($row.computer)" -split ' of ')[0]; Types = @('Virtual Machine', 'Virtual Machine Configuration') }
    return @{ State = 'role'; Why = ''; Group = $group }
}
