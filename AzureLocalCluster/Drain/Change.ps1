# What step 11 changes on the old cluster, and nothing else in chapter 2 does: a node is paused with drain, taken
# out of the VM placement of Azure Local, and, on the way back, resumed and put into the VM placement again (the two
# changes of the placement are in Drain/Placement.ps1). These
# are Microsoft's own tasks for suspending and resuming a machine of an Azure Local system, in its order. Each runs
# on a node of the cluster that is not the node itself, through a remote session, and only after the question of
# its task was answered. Each returns what the cluster says after it.

# What the cluster says of a node after a change: its state, how far its drain is, and the roles it still owns
# (the place where the cluster keeps unused storage always has an owner, and is no role that moves).
$script:DrainStateScript = {
    param([string]$Name)
    $node = Get-ClusterNode -Name $Name -ErrorAction Stop
    $owns = @(Get-ClusterGroup -ErrorAction Stop | Where-Object { "$($_.OwnerNode)" -eq $Name -and "$($_.GroupType)" -ne 'AvailableStorage' })
    @{ State = "$($node.State)"; Drain = "$($node.DrainStatus)"; Owns = @($owns | ForEach-Object { "$($_.Name)" }) }
}

# What the cluster says of a node now.
function Get-ChapterTwoDrainState {
    param([string]$Via, [string]$Node)
    return (Invoke-ChapterTwoOnServer -Server $Via -Script $script:DrainStateScript -Arguments @($Node) 3>$null 4>$null)
}

# Pauses a node with drain, and waits until the cluster has moved its workloads: the VMs move while they run.
function Invoke-ChapterTwoDrainPause {
    param([string]$Via, [string]$Node)
    $pause = { param([string]$Name) $null = Suspend-ClusterNode -Name $Name -Drain -Wait -ErrorAction Stop }
    $null = Invoke-ChapterTwoOnServer -Server $Via -Script $pause -Arguments @($Node) 3>$null 4>$null
}

# Resumes a node. The workloads that the drain of this wizard moved away come home (failback at once). With
# -NoFailback the node is up again and nothing is moved to it: for a node that step 11 found paused, by somebody
# else, the record holds nothing that was on it, and what the cluster would bring back is not this wizard's to move.
function Invoke-ChapterTwoDrainResume {
    param([string]$Via, [string]$Node, [switch]$NoFailback)
    $how = 'Immediate'
    if ($NoFailback) { $how = 'NoFailback' }
    $resume = { param([string]$Name, [string]$How) $null = Resume-ClusterNode -Name $Name -Failback $How -ErrorAction Stop }
    $null = Invoke-ChapterTwoOnServer -Server $Via -Script $resume -Arguments @($Node, $how) 3>$null 4>$null
}
