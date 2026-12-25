# The lines of task 18.1, and what it shows: what must hold on a cluster before a new server joins it, judged from
# what one of its nodes answered (Cluster/Read.ps1). The rules are Microsoft's, from its page on adding a node to an
# Azure Local system and its planning pages: one node at a time, 16 at most, every node up, and no node for a
# cluster of two nodes or more whose storage is cabled server to server (switchless). A part of the cluster that
# could not be read is NOT CHECKED with the reason, never OK.
# $Cluster is @{ Name; Node; Base; System; Azure; Network; Storage; Problems }: Problems holds, by the name of a
# part, why that part could not be read.

$script:ClusterTexts = [ordered]@{ 'C-1' = 'The cluster answers, and it is an Azure Local system'
    'C-2' = 'Every node of the cluster is up'
    'C-3' = 'The cluster has room for one more node'
    'C-4' = 'The system is registered with Azure, and connected'
    'C-5' = 'The storage of the cluster is healthy, and no storage job runs'
    'C-6' = 'The storage network takes one more node' }

# The most nodes that an Azure Local system has (Microsoft's page on adding a node).
$script:ClusterMostNodes = 16

# One line with its result.
function Get-ClusterLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:ClusterTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# A line whose part of the cluster could not be read.
function Get-ClusterUnreadLine {
    param([string]$Id, [string]$Why)
    return (Get-ClusterLine -Id $Id -Result 'NOT CHECKED' -Found "it could not be read: $Why" -Do 'Read it again; if it stays so, send the log.')
}

# C-1: it is an Azure Local system, with the version of the system that a new server is installed from.
function Get-ClusterSystemLine {
    param($Cluster)
    if ($Cluster.Problems.System) { return (Get-ClusterUnreadLine -Id 'C-1' -Why $Cluster.Problems.System) }
    $what = "$($Cluster.Name) in the domain $($Cluster.Base.Domain) runs $($Cluster.Base.Windows) ($($Cluster.Base.Build))"
    $other = @{ Result = 'MISSING'; Found = "${what}: it is no Azure Local system" }
    $do = 'This step adds a server the way of Azure Local. A cluster of Windows Server takes a node by its own means.'
    if (-not $Cluster.System.Version) { return (Get-ClusterLine -Id 'C-1' @other -Do $do) }
    return (Get-ClusterLine -Id 'C-1' -Result 'OK' -Found "$what; its system is of version $($Cluster.System.Version)")
}

# C-2: every node is up. A node that is down or paused is named with its state.
function Get-ClusterNodesLine {
    param($Cluster)
    $nodes = @($Cluster.Base.Nodes)
    $down = @($nodes | Where-Object { "$($_.State)" -ne 'Up' } | ForEach-Object { "$($_.Name) is $("$($_.State)".ToLower())" })
    $names = @($nodes | ForEach-Object { "$($_.Name)" }) -join ', '
    if ($down.Count -eq 0) { return (Get-ClusterLine -Id 'C-2' -Result 'OK' -Found "$($nodes.Count) of $($nodes.Count) node(s) are up: $names") }
    $do = 'Bring every node up first: a cluster with a node that is down or paused takes no new node.'
    return (Get-ClusterLine -Id 'C-2' -Result 'MISSING' -Found ($down -join '; ') -Do $do)
}

# C-3: one more node fits.
function Get-ClusterRoomLine {
    param($Cluster)
    $count = @($Cluster.Base.Nodes).Count
    $most = $script:ClusterMostNodes
    $full = @{ Result = 'MISSING'; Found = "it has $count nodes: Microsoft takes $most at most" }
    if ($count -ge $most) { return (Get-ClusterLine -Id 'C-3' @full -Do 'A system of that size takes no more node.') }
    $room = "it has $count node(s): the new server becomes node $($count + 1) (Microsoft: $most at most, one at a time)"
    return (Get-ClusterLine -Id 'C-3' -Result 'OK' -Found $room)
}

# C-4: the system is registered with Azure and connected, and so is Azure Arc on the node.
function Get-ClusterAzureLine {
    param($Cluster)
    if ($Cluster.Problems.Azure) { return (Get-ClusterUnreadLine -Id 'C-4' -Why $Cluster.Problems.Azure) }
    $azure = $Cluster.Azure
    $state = "the system is $("$($azure.Registration)".ToLower()) and $("$($azure.Connection)".ToLower())"
    $state += "; Azure Arc on $($Cluster.Node) is $("$($azure.Agent)".ToLower())"
    $good = "$($azure.Registration)" -eq 'Registered' -and "$($azure.Connection)" -eq 'Connected' -and "$($azure.Agent)" -eq 'Connected'
    $where = "region $($azure.Region), resource group $($azure.ResourceGroup)"
    if ($good) { return (Get-ClusterLine -Id 'C-4' -Result 'OK' -Found "$state; $where") }
    $do = 'A new server is registered in Azure next to the cluster: the system must be registered and connected first.'
    return (Get-ClusterLine -Id 'C-4' -Result 'MISSING' -Found $state -Do $do)
}

# C-5: the pool and every volume are healthy, and no storage job runs: a new node makes every volume move data.
function Get-ClusterStorageLine {
    param($Cluster)
    if ($Cluster.Problems.Storage) { return (Get-ClusterUnreadLine -Id 'C-5' -Why $Cluster.Problems.Storage) }
    $storage = $Cluster.Storage
    $volumes = @($storage.Volumes)
    $sick = @($volumes | Where-Object { "$($_.Health)" -ne 'Healthy' } | ForEach-Object { "the volume $($_.Name) is $("$($_.Health)".ToLower())" })
    if ("$($storage.PoolHealth)" -ne 'Healthy') { $sick = @("the pool $($storage.Pool) is $("$($storage.PoolHealth)".ToLower())") + $sick }
    if ([int]$storage.Jobs -gt 0) { $sick += "$($storage.Jobs) storage job(s) run" }
    $good = "the pool $($storage.Pool) is healthy; $($volumes.Count) of $($volumes.Count) volume(s) are healthy; no storage job runs"
    if ($sick.Count -eq 0) { return (Get-ClusterLine -Id 'C-5' -Result 'OK' -Found $good) }
    $do = 'Wait until the storage is healthy and at rest: a new node makes every volume move data.'
    return (Get-ClusterLine -Id 'C-5' -Result 'MISSING' -Found (Get-FirewallFew -Items $sick -Show 4) -Do $do)
}

# Where the storage of the cluster runs, in words: "storage runs on Port3, Port4, VLANs 711, 712"; '' when the
# cluster has no storage network yet.
function Get-ClusterStorageWhere {
    param($Cluster)
    $storage = @($Cluster.Network.Intents | Where-Object { $_.Storage })
    if ($storage.Count -eq 0) { return '' }
    $ports = @($storage | ForEach-Object { $_.Ports }) -join ', '
    $vlans = @($storage | ForEach-Object { $_.Vlans } | Where-Object { "$_" }) -join ', '
    if ($vlans) { return "storage runs on $ports, VLANs $vlans" }
    return "storage runs on $ports"
}

# C-6 for a cluster of two nodes or more: Microsoft adds no node to a system whose storage ports are cabled server
# to server (switchless). Its planning page: "Scale out operations aren't supported with switchless deployments";
# its pages on the switchless patterns: "To add an additional node, redeploy the cluster". The system itself says
# whether it is switchless; a system that does not say it is NOT CHECKED.
function Get-ClusterSwitchLine {
    param($Cluster, [string]$Where)
    $count = @($Cluster.Base.Nodes).Count
    $rule = 'Microsoft adds no node to a system whose storage ports are cabled server to server (switchless)'
    $unsaid = @{ Result = 'NOT CHECKED'; Found = "$Where; the system does not say whether these ports are cabled server to server" }
    $say = 'When they go to switches, say it at the console of a node of this cluster: Set-StorageNetworkIntent -Switchless $false (it makes no network).'
    if (-not "$($Cluster.System.Switchless)") { return (Get-ClusterLine -Id 'C-6' @unsaid -Do "Read the cables of the storage ports: $rule. $say") }
    $direct = @{ Result = 'MISSING'; Found = "$Where, cabled server to server (the system says: switchless), and the cluster has $count nodes" }
    $do = "${rule}: to grow, such a cluster is deployed again, with its storage on switches. No node is added to it here."
    if ("$($Cluster.System.Switchless)" -eq 'True') { return (Get-ClusterLine -Id 'C-6' @direct -Do $do) }
    return (Get-ClusterLine -Id 'C-6' -Result 'OK' -Found "$Where, through switches: Microsoft takes one more node so")
}

# C-6: the storage network takes one more node. One node that becomes two is the one case that Microsoft's page on
# adding a node lists with and without a switch; it needs a storage network before the join.
function Get-ClusterStorageNetworkLine {
    param($Cluster)
    if ($Cluster.Problems.Network) { return (Get-ClusterUnreadLine -Id 'C-6' -Why $Cluster.Problems.Network) }
    if ($Cluster.Problems.System) { return (Get-ClusterUnreadLine -Id 'C-6' -Why $Cluster.Problems.System) }
    $where = Get-ClusterStorageWhere -Cluster $Cluster
    $none = @{ Result = 'MISSING'; Found = 'the cluster has no storage network yet' }
    $do = 'A node that was deployed alone gets its storage network before the join: task 18.4.'
    if (@($Cluster.Base.Nodes).Count -ge 2) { $do = 'Its nodes were formed without one: that is work for Microsoft Support, before a node is added.' }
    if (-not $where) { return (Get-ClusterLine -Id 'C-6' @none -Do $do) }
    if (@($Cluster.Base.Nodes).Count -ge 2) { return (Get-ClusterSwitchLine -Cluster $Cluster -Where $where) }
    return (Get-ClusterLine -Id 'C-6' -Result 'OK' -Found "$where; one node becomes two: Microsoft's page takes that with and without a switch")
}

# Every line of the task. A cluster that is no Azure Local system gets its first three lines only: the others
# ask what only such a system has.
function Get-ClusterLines {
    param($Cluster)
    Get-ClusterSystemLine -Cluster $Cluster
    Get-ClusterNodesLine -Cluster $Cluster
    Get-ClusterRoomLine -Cluster $Cluster
    if (-not $Cluster.Problems.System -and -not $Cluster.System.Version) { return }
    Get-ClusterAzureLine -Cluster $Cluster
    Get-ClusterStorageLine -Cluster $Cluster
    Get-ClusterStorageNetworkLine -Cluster $Cluster
}
