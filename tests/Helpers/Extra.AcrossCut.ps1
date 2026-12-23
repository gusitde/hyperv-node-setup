# The world of step 16 (Helpers/Extra.Across.ps1) after a run that was cut off while it moved APP-VM-01 from AZL-N1 of
# AZL-OLD to AZN-01 of AZL-NEW: its entry in the record, the record itself, and what that run left of the VM. Fictional
# names only. ASCII only.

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
