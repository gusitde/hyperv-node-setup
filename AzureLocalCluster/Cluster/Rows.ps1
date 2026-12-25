# What task 18.1 shows of a cluster: the table of what one of its nodes answered, and the table of what a new
# server must match, taken from the same answers. A part of the cluster that could not be read is one row that says
# so. The values are shown as they were read.

# One row of a table: what was read, and its value.
function Get-ClusterRow {
    param([string]$Read, [string]$Value)
    return [pscustomobject]@{ Read = $Read; Value = $Value }
}

# The rows of the nodes and the witness.
function Get-ClusterNodeRows {
    param($Cluster)
    $number = 0
    foreach ($node in @($Cluster.Base.Nodes)) {
        $number++
        Get-ClusterRow -Read "Node $number" -Value "$($node.Name): $("$($node.State)".ToLower()), $($node.Model), service tag $($node.Serial)"
    }
    $witness = 'none'
    if ("$($Cluster.Base.Witness.Kind)") { $witness = "$($Cluster.Base.Witness.Kind), $("$($Cluster.Base.Witness.State)".ToLower())" }
    Get-ClusterRow -Read 'Witness' -Value $witness
}

# The rows of Azure: the state, the four values that a new server is registered with, and the extensions of Azure
# Arc on the node with their versions. The name of an extension is shown by its last part.
function Get-ClusterAzureRows {
    param($Cluster)
    if ($Cluster.Problems.Azure) { return (Get-ClusterRow -Read 'Azure' -Value "not read: $($Cluster.Problems.Azure)") }
    $azure = $Cluster.Azure
    Get-ClusterRow -Read 'Azure' -Value "$("$($azure.Registration)".ToLower()), $("$($azure.Connection)".ToLower()); region $($azure.Region)"
    Get-ClusterRow -Read 'Subscription' -Value "$($azure.Subscription)"
    Get-ClusterRow -Read 'Resource group' -Value "$($azure.ResourceGroup)"
    Get-ClusterRow -Read 'Tenant' -Value "$($azure.Tenant)"
    foreach ($extension in @($azure.Extensions)) {
        Get-ClusterRow -Read 'Extension' -Value "$(("$($extension.Name)" -split '\.')[-1]) $($extension.Version)"
    }
}

# The rows of the networks: every intent with its ports and what it carries, and the management network.
function Get-ClusterNetworkRows {
    param($Cluster)
    if ($Cluster.Problems.Network) { return (Get-ClusterRow -Read 'Networks' -Value "not read: $($Cluster.Problems.Network)") }
    $cabled = @{ True = ', cabled server to server'; False = ', through switches' }["$($Cluster.System.Switchless)"]
    foreach ($intent in @($Cluster.Network.Intents)) {
        $text = "$(@($intent.Ports) -join ', '): $(@($intent.Kinds) -join ', ')"
        $vlans = @($intent.Vlans | Where-Object { "$_" }) -join ', '
        if ($vlans) { $text += ", VLANs $vlans" }
        if ($intent.Storage) { $text += "$cabled" }
        Get-ClusterRow -Read "Network $($intent.Name)" -Value $text
    }
    $network = $Cluster.Network
    Get-ClusterRow -Read 'Management' -Value "$($network.Address)/$($network.Prefix), gateway $($network.Gateway), DNS $(@($network.Dns) -join ', ')"
}

# The rows of the storage: the pool, the volumes, the jobs, and the drives that each node gives to the pool.
function Get-ClusterStorageRows {
    param($Cluster)
    if ($Cluster.Problems.Storage) { return (Get-ClusterRow -Read 'Storage' -Value "not read: $($Cluster.Problems.Storage)") }
    $storage = $Cluster.Storage
    $state = "the pool $($storage.Pool) is $("$($storage.PoolHealth)".ToLower()); $(@($storage.Volumes).Count) volume(s)"
    $state += "; $([int]$storage.Jobs) storage job(s) run"
    Get-ClusterRow -Read 'Storage' -Value $state
    foreach ($node in @($storage.Drives.Keys | Sort-Object)) {
        Get-ClusterRow -Read "Drives of $node" -Value (@($storage.Drives[$node]) -join '; ')
    }
}

# The table of the cluster.
function Get-ClusterRows {
    param($Cluster)
    $base = $Cluster.Base
    Get-ClusterRow -Read 'Cluster' -Value "$($Cluster.Name) in the domain $($base.Domain), read on its node $($Cluster.Node)"
    $system = "$($base.Windows) ($($base.Build))"
    if ($Cluster.Problems.System) { $system += "; its version was not read: $($Cluster.Problems.System)" }
    if ("$($Cluster.System.Version)") { $system += ", version $($Cluster.System.Version)" }
    $first = "$($Cluster.System.Initial)"
    if ($first -and $first -ne "$($Cluster.System.Version)") { $system += "; it was formed with version $first" }
    Get-ClusterRow -Read 'System' -Value $system
    Get-ClusterNodeRows -Cluster $Cluster
    Get-ClusterAzureRows -Cluster $Cluster
    Get-ClusterNetworkRows -Cluster $Cluster
    Get-ClusterStorageRows -Cluster $Cluster
}

# What a new server must match, from what was read: the image, the registration with Azure Arc, the names of its
# network ports, its drives, its address, and a service tag that is not a node's. A part that was not read gives
# no row.
function Get-ClusterNeedsRows {
    param($Cluster)
    if ("$($Cluster.System.Version)") { Get-ClusterRow -Read 'Image' -Value "Azure Local of version $($Cluster.System.Version), the version of the cluster" }
    if (-not $Cluster.Problems.Azure) { Get-ClusterRow -Read 'Azure Arc' -Value 'the subscription, resource group, region and tenant of the nodes (above)' }
    if (-not $Cluster.Problems.Network) {
        $ports = @($Cluster.Network.Intents | ForEach-Object { $_.Ports }) -join ', '
        Get-ClusterRow -Read 'Network ports' -Value "named as on the nodes: $ports"
        Get-ClusterRow -Read 'Address' -Value "one of the network of $($Cluster.Network.Address)/$($Cluster.Network.Prefix) that nothing uses"
    }
    if (-not $Cluster.Problems.Storage) {
        $first = @($Cluster.Storage.Drives.Keys | Sort-Object)[0]
        if ($first) { Get-ClusterRow -Read 'Drives' -Value "as many and as large as $first gives the pool: $(@($Cluster.Storage.Drives[$first]) -join '; ')" }
    }
    $tags = @($Cluster.Base.Nodes | ForEach-Object { "$($_.Serial)" } | Where-Object { $_ }) -join ', '
    Get-ClusterRow -Read 'Service tag' -Value "none of ${tags}: a node is never added to its own cluster"
}
