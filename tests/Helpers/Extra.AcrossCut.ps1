# The world of step 16 (Helpers/Extra.Across.ps1) after a run that was cut off while it moved APP-VM-01 from AZL-N1 of
# AZL-OLD to AZN-01 of AZL-NEW: its entry in the record, the record itself, and what that run left of the VM. Fictional
# names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8, see Extra.Across.ps1): two more of the wizard's own functions of step 16 that carry a changing verb and
# change nothing on a server: they note in the run what was read.
$global:HVAcrossOwn = @($global:HVAcrossOwn) + @('Set-AcrossLeftDoubt', 'Set-AcrossRunStop', 'Set-AcrossOneYesCfg')

# An entry of the record for APP-VM-01: as a run that was cut off left it, unless told otherwise.
function global:New-HVAcrossStarted {
    param([string]$StartedAt = '2026-12-20T10:00:00Z', [string]$Result = 'started', [string]$EndedAt = '', [object[]]$Kept = @())
    $folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    return [ordered]@{ id = '11111111-1111-4111-8111-111111111111'; name = 'APP-VM-01'; fromCluster = 'AZL-OLD'; fromNode = 'AZL-N1'; fromFolder = $folder
        toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = $folder; startedAt = $StartedAt; endedAt = $EndedAt; result = $Result
        state = 'Running'; role = 'APP-VM-01'; seconds = 0; kept = @($Kept)
        group = @{ name = 'APP-VM-01'; owner = 'AZL-N1'; priority = '3000'; preferred = @('AZL-N2'); antiAffinity = @(); failoverThreshold = '4294967295'
            failoverPeriod = '6'; autoFailback = '0' } }
}

# The state of a node as its cluster shows it from now on: Up, Paused or Down.
function global:Set-HVAcrossState {
    param([string]$Node, [string]$State)
    foreach ($cluster in @($global:HVAcross.Clusters.Values)) { @($cluster.Nodes | Where-Object { $_.Name -eq $Node }) | ForEach-Object { $_.State = $State } }
}

# One run of the tasks 16.2, 16.3 and 16.4 with these answers alone: one that the run before did not take is not left over. Its lines,
# its questions and the results in the record as texts: the lines and the questions are those of the last run.
function global:Invoke-HVAcrossRun {
    param([string[]]$Answers = @())
    $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVAnswers.Clear(); $global:HVAcross.Asked = 0
    return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers)
}
function global:Get-HVAcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
function global:Get-HVAcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
function global:Get-HVAcrossResults { return (@(Get-HVAcrossRecord | ForEach-Object { "$($_.result)" }) -join ' | ') }

# The nodes of a cluster with the states that it shows now (Get-ClusterNode): a state can change after the scan has read it. The serial
# number is empty unless the world gives a node one (Serial).
function global:Get-HVAcrossStates {
    param([string]$Cluster)
    foreach ($node in @($global:HVAcross.Clusters[(Get-HVAcrossKey -Cluster $Cluster)].Nodes)) {
        [pscustomobject]@{ Name = $node.Name; State = $node.State; SerialNumber = "$($node.Serial)" }
    }
}

# The VMs of one node with the places that each of them uses (Get-AcrossNodeVms), or the error of a node that is mute (Mute).
function global:Get-HVAcrossUsers {
    param([string]$Fqdn)
    $node = Get-HVAcrossNodeName $Fqdn
    if ($global:HVAcross.Mute -contains $node) { throw 'The RPC server is unavailable.' }
    foreach ($row in @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -eq $node })) {
        $paths = @("$($row.path)") + @($row.files | ForEach-Object { @("$($_.Path)") + @($_.Parents) })
        @{ Id = "$($row.id)"; Name = "$($row.name)"; Paths = @($paths | Where-Object { $_ }) }
    }
}

# The roles of a cluster whose VM none of its nodes showed (Get-ClusterHiddenVMs; $Seen: the ids that they showed), or the error of a
# cluster whose roles cannot be read (RolesFail).
function global:Get-HVAcrossHidden {
    param([string]$Cluster, [string[]]$Seen)
    $key = Get-HVAcrossKey -Cluster $Cluster
    if (@($global:HVAcross.RolesFail) -contains $key) { throw 'Access is denied.' }
    foreach ($id in @($global:HVAcross.Roles[$key].Keys | Where-Object { @($Seen) -notcontains "$_" } | Sort-Object)) {
        $role = (Get-HVAcrossRole -Cluster $key -Id $id).Group
        @{ Role = "$($role.Name)"; State = "$($role.State)"; Owner = "$($role.Owner)" }
    }
}

# What tells whose files a folder holds: the roles whose VM no node shows, and the disks of a VM as Hyper-V names them.
function global:Install-HVAcrossUse {
    Mock Get-ClusterHiddenVMs { Get-HVAcrossHidden -Cluster $Cluster -Seen $Seen }
    Mock Get-MoveDiskFiles { @(@($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq "$($Vm.VMId)" })[0].files) }
    # the groups of the account that runs the tests decide nothing
    Mock Get-MoveTokenSids { @($global:HVAcross.Sids | Where-Object { $_ }) }
}

# Writes the record of step 16 with these entries.
function global:Save-HVAcrossMoves {
    param([object[]]$Moves)
    [System.IO.File]::WriteAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-moves.json'), ([ordered]@{ moves = @($Moves) } | ConvertTo-Json -Depth 6))
}

# The world after a run whose window was closed while APP-VM-01 was copied: it is off on AZL-N1, AZL-OLD has no role for
# it, and a part of its copy lies in its folder on AZN-01 (not with -NoFiles: somebody deleted it).
function global:Set-HVAcrossCutOff {
    param([switch]$NoFiles)
    $id = '11111111-1111-4111-8111-111111111111'
    $row = @($global:HVAcross.Rows | Where-Object { $_.id -eq $id })[0]
    $row.state = 'Off'; $row.running = $false; $row.clustered = $false
    $global:HVAcross.Roles['AZL-OLD'] = @{}
    if (-not $NoFiles) { $global:HVAcross.Folders['AZN-01 C:\ClusterStorage\UserStorage_1\APP-VM-01'] = @('APP-VM-01.vhdx', "$id.vmcx") }
    Save-HVAcrossMoves -Moves @(New-HVAcrossStarted)
}
