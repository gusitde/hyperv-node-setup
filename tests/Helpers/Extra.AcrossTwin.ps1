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
