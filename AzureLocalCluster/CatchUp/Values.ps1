# What the catch-up writes into the parameters file, made from what it read (task CU.5): the sections cluster, servers, network, azure,
# directory, oldCluster and formed. A value that was read takes the place of the planned one; a value that was not read leaves the
# planned one as it is, and is named (Get-CatchUpKept). One planned value goes away: the range of the six addresses for the services of
# the cluster, when the cluster's own address does not lie in it. The cluster does not say its range, and a wrong one is worse than none.

# A section of the file with new values on top of its own. A new value that is empty leaves the old one.
function Join-CatchUpSection {
    param($Old, [System.Collections.IDictionary]$New)
    $out = [ordered]@{}
    foreach ($p in @($Old.PSObject.Properties | Where-Object { $_ })) { $out[$p.Name] = $p.Value }
    foreach ($key in @($New.Keys)) { if ("$($New[$key])" -ne '') { $out[$key] = $New[$key] } }
    return $out
}

# Whether the file says already that this cluster is formed.
function Test-CatchUpNoted {
    param($File, $New)
    return ("$($File.formed.cluster)" -eq "$($New.Name)")
}

# The unit of the cluster from its place in the directory: @{ Name; Place; Path }. Name is '' when the place is no unit.
function Get-CatchUpUnit {
    param([string]$Path)
    if ($Path -notmatch '\AOU=((?:\\.|[^,\\])+),(.+)\z') { return @{ Name = ''; Place = ''; Path = '' } }
    return @{ Name = ($Matches[1] -replace '\\(.)', '$1'); Place = $Matches[2]; Path = $Path }
}

# The section cluster. The count of the servers at the start stays when the file knows this cluster as formed: a server may have joined.
function Get-CatchUpClusterSection {
    param($File, $New)
    $count = @($New.Base.Nodes).Count
    $start = $count
    if ((Test-CatchUpNoted -File $File -New $New) -and [int]$File.cluster.serversAtStart -gt 0) { $start = [int]$File.cluster.serversAtStart }
    $values = [ordered]@{ name = "$($New.Name)"; serversAtStart = $start; domain = "$($New.Base.Domain)"; witness = "$($New.More.Witness)" }
    $unit = Get-CatchUpUnit -Path "$($New.Place)"
    if ($unit.Name) { $values.unit = $unit.Name; $values.unitPath = $unit.Path; $values.unitExisting = $true }
    return (Join-CatchUpSection -Old $File.cluster -New $values)
}

# The planned server that a server of the cluster is: the one with its service tag, else the one with its name; $null when the plan has
# neither.
function Get-CatchUpPlanned {
    param([object[]]$Planned, $Node)
    $tag = "$($Node.Serial)"
    $same = @($Planned | Where-Object { $_ -and $tag -and "$($_.serviceTag)" -eq $tag })
    if ($same.Count -eq 0) { $same = @($Planned | Where-Object { $_ -and "$($_.name)" -eq "$($Node.Name)" }) }
    return @($same | Select-Object -First 1)[0]
}

# The servers: first the ones that the cluster has, with their real names, tags and addresses, then the planned ones that join later. A
# server of the cluster that the plan does not know takes the place of a planned server that was to start the cluster.
function Get-CatchUpServers {
    param($File, $New)
    $planned = @($File.servers | Where-Object { $_ })
    $real = @(); $known = @(); $strange = 0
    foreach ($node in @($New.Base.Nodes)) {
        $plan = Get-CatchUpPlanned -Planned $planned -Node $node
        if ($plan) { $known += $plan } else { $strange++ }
        $one = [ordered]@{ order = 0; name = "$($node.Name)"; serviceTag = "$($plan.serviceTag)"; idrac = "$($plan.idrac)"; address = "$($plan.address)" }
        if ("$($node.Serial)") { $one.serviceTag = "$($node.Serial)" }
        if ("$($New.Address["$($node.Name)"])") { $one.address = "$($New.Address["$($node.Name)"])" }
        $real += $one
    }
    $start = @($planned | Select-Object -First ([int]$File.cluster.serversAtStart) | Where-Object { $known -notcontains $_ })
    $gone = @()
    if (-not (Test-CatchUpNoted -File $File -New $New)) { $gone = @($start | Select-Object -First $strange) }
    foreach ($plan in @($planned | Where-Object { $known -notcontains $_ -and $gone -notcontains $_ })) {
        $real += [ordered]@{ order = 0; name = "$($plan.name)"; serviceTag = "$($plan.serviceTag)"; idrac = "$($plan.idrac)"; address = "$($plan.address)" }
    }
    for ($i = 0; $i -lt $real.Count; $i++) { $real[$i].order = $i + 1 }
    return $real
}

# Whether the planned range of the six addresses can stay: the cluster's own address lies in it, or was not read.
function Test-CatchUpRange {
    param($File, $New)
    $own = "$($New.More.Address)"
    $first = "$($File.network.servicesFirst)"
    if (-not $first -or -not $own) { return $true }
    $from = ConvertTo-ParametersNumber $first
    $at = ConvertTo-ParametersNumber $own
    return ($at -ge $from -and $at -le $from + 5)
}

# The section network. The two VLANs of storage and the switches are taken from a storage network that is there; a cluster of one server
# often has none yet, and the planned ones stay for the task that makes it (18.4).
function Get-CatchUpNetworkSection {
    param($File, $New)
    $net = $New.Network
    $values = [ordered]@{}
    if ($net) { $values.gateway = "$($net.Gateway)"; $values.dnsServers = @($net.Dns | Where-Object { $_ }) }
    if ([int]$net.Prefix -gt 0) { $values.prefixLength = [int]$net.Prefix }
    $storage = @($net.Intents | Where-Object { $_ -and $_.Storage })
    $vlans = @($storage | ForEach-Object { $_.Vlans } | Where-Object { "$_" -match '\A\d+\z' } | ForEach-Object { [int]"$_" })
    if ($vlans.Count -eq 2) { $values.storageVlans = $vlans }
    if ($storage.Count -gt 0 -and "$($New.System.Switchless)") { $values.storageThroughSwitches = ("$($New.System.Switchless)" -eq 'False') }
    $clocks = @(Get-CatchUpTimeServers -More $New.More) -join ','
    if ($clocks -and -not (Get-ParametersValueDoubt -Flat @{ 'network.time' = $clocks } -Key 'network.time')) { $values.timeServers = @($clocks -split ',') }
    $section = Join-CatchUpSection -Old $File.network -New $values
    if (-not (Test-CatchUpRange -File $File -New $New)) { foreach ($key in 'servicesFirst', 'servicesLast') { $section.Remove($key) } }
    return $section
}

# The section azure: where the servers of the cluster are registered. The name of the subscription and the text of the region stay with
# the values that they belong to.
function Get-CatchUpAzureSection {
    param($File, $New)
    $azure = $New.Azure
    $values = [ordered]@{ tenantId = "$($azure.Tenant)"; subscriptionId = "$($azure.Subscription)"; region = "$($azure.Location)"
        resourceGroup = "$($azure.ResourceGroup)" }
    $section = Join-CatchUpSection -Old $File.azure -New $values
    if (-not $azure) { return $section }
    if ("$($section.subscriptionId)" -ne "$($File.azure.subscriptionId)") { $section.subscriptionName = '' }
    if ("$($section.region)" -ne "$($File.azure.region)" -or -not "$($section.regionText)") { $section.regionText = "$($section.region)" }
    $section.resourceGroupIsNew = $false
    return $section
}

# The note of the old cluster, when it has to change, else $null: its name, and a server of it that answers. The server that the file
# names can be the one that was freed: it is a server of the new cluster by now. There is no old cluster any more: the note is emptied.
function Get-CatchUpOldSection {
    param($File, $Old)
    $was = $File.oldCluster
    if ($Old.None -and "$($was.name)") { return [ordered]@{ name = ''; node = '' } }
    if ($Old.None -or -not $Old.Sure) { return $null }
    $up = @($Old.Cluster.Nodes | Where-Object { $_ -and "$($_.State)" -ne 'Down' } | ForEach-Object { "$($_.Name)" })
    $stays = ($up -contains (Get-CatchUpShort "$($was.node)") -or -not $Old.Inside.Door)
    if ("$($was.name)" -eq $Old.Name -and $stays) { return $null }
    return [ordered]@{ name = $Old.Name; node = "$($Old.Inside.Door)" }
}

# Everything that is written: the sections of the file with what was read. $Seen: Own, New and Old of this run.
function Get-CatchUpSections {
    param($Seen, $File)
    $new = $Seen.New
    $out = [ordered]@{ cluster = (Get-CatchUpClusterSection -File $File -New $new); servers = @(Get-CatchUpServers -File $File -New $new)
        network = (Get-CatchUpNetworkSection -File $File -New $new); azure = (Get-CatchUpAzureSection -File $File -New $new) }
    $out.cluster.serversInTheEnd = @($out.servers).Count
    $unit = Get-CatchUpUnit -Path "$($new.Place)"
    $place = [ordered]@{ unitPlace = $unit.Place; unitThere = $true; unit = $unit.Name }
    if ($unit.Name) { $out.directory = Join-CatchUpSection -Old $File.directory -New $place }
    if (-not (Test-CatchUpNoted -File $File -New $new)) {
        $out.formed = [ordered]@{ cluster = "$($new.Name)"; at = "$([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm')) UTC"; by = 'the catch-up' }
    }
    $old = Get-CatchUpOldSection -File $File -Old $Seen.Old
    if ($old) { $out.oldCluster = $old }
    return $out
}
