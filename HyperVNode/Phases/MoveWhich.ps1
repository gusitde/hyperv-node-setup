# Step 5: which cluster the VMs move to or from. The settings name one cluster: the old one, which the steps 2 to 4 read. Once a new
# cluster is formed (step 15 or the catch-up, helper C, noted it), two can be meant: the VMs that wait on this server go to the new
# one. The question is asked at every run, and its answer counts for that run alone: the settings keep their cluster.

# The cluster that is noted as formed in the parameters of chapter 2, or ''. A file that is not there, that cannot be read, or that
# another server wrote names none.
function Get-MoveFormedCluster {
    $path = Get-OutputPath -Name 'HyperV-Node.newcluster.json'
    if (-not [System.IO.File]::Exists($path)) { return '' }
    try { $file = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop } catch { return '' }
    if ("$($file._computer)" -ne "$env:COMPUTERNAME") { return '' }
    return "$($file.formed.cluster)".Trim()
}

# Asks which cluster this run is for, when a new cluster stands beside the one of the settings. A name of the command line or of a
# settings file is not asked again, and a session that cannot ask takes the settings as they are: a line then says how the new one is
# chosen. Returns $null to go on, or 2 when nothing was chosen.
function Select-MoveCluster {
    param($Run)
    $new = Get-MoveFormedCluster
    $set = "$($Run.Cfg.ClusterName)"
    if (-not $new -or ($set -split '\.')[0] -eq $new) { return $null }
    if ($set -and (-not (Test-CanAsk) -or (Test-GivenFixed -Cfg $Run.Cfg -Key 'ClusterName'))) {
        Write-Line 'INFO' "This run works with $set. For the new cluster: .\Setup-HyperVNode.ps1 -ClusterName $new"
        return $null
    }
    if (-not (Test-CanAsk)) { return $null }
    $other = 'another cluster: its name is asked'
    if ($set) { $other = "$set, the cluster of the settings" }
    $pick = Read-Choice -Question 'Which cluster do the VMs move to or from?' -Options @("$new, the new cluster", $other)
    if ($pick -lt 0) { return 2 }
    if ($pick -gt 0) { return $null }
    $Run.Cfg = $Run.Cfg.PSObject.Copy()
    $Run.Cfg.ClusterName = $new
    Write-Line 'INFO' "This run works with $new. The settings stay as they are."
    return $null
}

# The server of a cluster that an entry of the record names: the one that the VM left, or the one that it went to.
function Get-MoveEntryNode {
    param($Entry)
    if ("$($Entry.way)" -eq 'to this server') { return ("$($Entry.from)" -split '\.')[0] }
    return ("$($Entry.to)" -split '\.')[0]
}

# Why an open entry is not judged in this run, or '': its server is none of the cluster of this run, and is not asked.
function Get-MoveOtherClusterText {
    param($Run, $Entry)
    $node = Get-MoveEntryNode -Entry $Entry
    $nodes = @($Run.Link.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    if (-not $node -or $nodes.Count -eq 0 -or $nodes -contains $node) { return '' }
    return ("$($Entry.vm) was left half done by its move of $($Entry.at) with $node, which is no node of $($Run.Cluster): this run does not " +
        "ask that server. Choose step 5 again and take the cluster of $node.")
}

# The cluster role that a VM of this server had before it came, for the one that it gets now, or $null. When it came from another cluster
# than the one of this run, its preferred owners are servers that this cluster does not have: they are left out.
function Get-MoveOriginRole {
    param($Run, [string]$Id)
    $origin = Get-MoveOrigin -Record $Run.Record -Id $Id
    $role = $origin.group
    if (-not $role -or (Test-MoveFromHere -Run $Run -Entry $origin)) { return $role }
    return [ordered]@{ name = $role.name; priority = $role.priority; preferred = @(); antiAffinity = @($role.antiAffinity)
        failoverThreshold = $role.failoverThreshold; failoverPeriod = $role.failoverPeriod; autoFailback = $role.autoFailback }
}
