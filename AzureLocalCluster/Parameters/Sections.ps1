# The answers of task 9.2 and the parameters file. The task keeps its answers by their key (cluster.name,
# servers.1.name, network.gateway ...); the file holds them in three sections of its own: cluster, servers and
# network. The sections of task 7.2 (who, azure, directory) are never written here, and task 7.2 never writes
# these. No password and no token is in any of them.

# The management network as its section of the file. The last of the six addresses is the first plus five. The
# storage networks are there for a cluster of two servers or more.
function ConvertTo-ParametersNetwork {
    param($Now)
    $last = ConvertTo-ParametersAddress ((ConvertTo-ParametersNumber "$($Now['network.first'])") + 5)
    $network = [ordered]@{ gateway = "$($Now['network.gateway'])"; prefixLength = [int]$Now['network.prefix']
        dnsServers = @("$($Now['network.dns'])" -split ','); servicesFirst = "$($Now['network.first'])"; servicesLast = $last }
    if ("$($Now['network.time'])") { $network.timeServers = @("$($Now['network.time'])" -split ',') }
    if ("$($Now['network.switches'])") {
        $network.storageThroughSwitches = ("$($Now['network.switches'])" -eq 'yes')
        $network.storageVlans = @([int]$Now['network.vlan1'], [int]$Now['network.vlan2'])
    }
    return $network
}

# The answers as the sections of the parameters file. The domain is the one of this server; the path of the unit is
# its name in the place that task 7.2 named.
function ConvertTo-ParametersSections {
    param($Bag)
    $n = $Bag.Now
    $count = [int]$n['cluster.servers']
    $cluster = [ordered]@{ name = "$($n['cluster.name'])"; serversAtStart = [int]$n['cluster.start']; serversInTheEnd = $count
        domain = "$($Bag.Known.Domain)"; unit = "$($n['cluster.unit'])"; unitPath = "OU=$($n['cluster.unit']),$($Bag.File.directory.unitPlace)"
        unitExisting = ("$($n['cluster.unitThere'])" -eq 'yes'); accountExisting = ("$($n['cluster.accountThere'])" -eq 'yes')
        deploymentAccount = "$($n['cluster.deployAccount'])"; vault = "$($n['cluster.vault'])"; witness = "$($n['cluster.witness'])"
        installImage = "$($n['cluster.image'])"; timeZone = "$($n['cluster.timeZone'])" }
    $servers = @()
    for ($i = 1; $i -le $count; $i++) {
        $one = [ordered]@{ order = $i; name = "$($n["servers.$i.name"])"; serviceTag = "$($n["servers.$i.tag"])" }
        $one.idrac = "$($n["servers.$i.idrac"])"
        $one.address = "$($n["servers.$i.address"])"
        $servers += $one
    }
    return [ordered]@{ cluster = $cluster; servers = $servers; network = (ConvertTo-ParametersNetwork -Now $n) }
}

# What later steps noted of a server stands in the file under the number of the server in the plan: the name under
# which it is reached today (step 13), and what step 14 read and did on it. A note belongs to the server with its
# service tag, not to a place in the list. When the answers put another server in a place, each note goes with its
# server to its new place, and the notes of a server that left the plan go away: else step 14 would take a server that
# does not answer for the one before it, whose install this wizard began, and switch it off hard. Returns the two
# sections, prepare and install, as they are written with the new list of servers.
function Get-ParametersMovedNotes {
    param($File, [object[]]$Servers)
    $places = @{}
    $order = 0
    foreach ($old in @($File.servers | Where-Object { $_ })) {
        $order++
        $now = @($Servers | Where-Object { "$($_.serviceTag)" -and "$($_.serviceTag)" -eq "$($old.serviceTag)" })[0]
        if ($now) { $places["$order"] = "$($now.order)" }
    }
    $moved = [ordered]@{}
    foreach ($name in @('prepare', 'install' | Where-Object { $File.$_ })) {
        $moved[$name] = [ordered]@{}
        foreach ($list in @($File.$name.PSObject.Properties | Where-Object { $_ })) {
            $kept = [ordered]@{}
            foreach ($note in @($list.Value.PSObject.Properties | Where-Object { $_ -and $places[$_.Name] })) { $kept[$places[$note.Name]] = $note.Value }
            $moved[$name][$list.Name] = $kept
        }
    }
    return $moved
}

# The same from the file as it is now, right before it is written again. A server that the file does not name now keeps what
# the file held of it when the questions began ($Before): another window took it out of the plan meanwhile, or is putting
# its own text in the place of the file at this moment, so that nothing can be read there.
function Get-ParametersNotesNow {
    param($Before, [object[]]$Servers)
    $now = Read-ChapterTwoParameters
    $tags = @($now.servers | Where-Object { $_ } | ForEach-Object { "$($_.serviceTag)" })
    $notes = Get-ParametersMovedNotes -File $now -Servers $Servers
    $old = Get-ParametersMovedNotes -File $Before -Servers @($Servers | Where-Object { $tags -notcontains "$($_.serviceTag)" })
    foreach ($name in @($old.Keys)) {
        if (-not $notes[$name]) { $notes[$name] = [ordered]@{} }
        foreach ($list in @($old[$name].Keys)) {
            if (-not $notes[$name][$list]) { $notes[$name][$list] = [ordered]@{} }
            foreach ($place in @($old[$name][$list].Keys)) { $notes[$name][$list][$place] = $old[$name][$list][$place] }
        }
    }
    return $notes
}

# The sections of the file as answers by their key: what a later run proposes, and what the task reads back. A
# value that the file does not hold has no key. The servers are taken in the order of their list: the number that
# the file gives each one is not trusted, so a file that was written by hand cannot stop the step with it.
function ConvertTo-ParametersFlat {
    param($Sections)
    $c = $Sections.cluster
    $w = $Sections.network
    $map = @{ 'cluster.start' = $c.serversAtStart; 'cluster.servers' = $c.serversInTheEnd; 'cluster.name' = $c.name; 'cluster.unit' = $c.unit
        'cluster.deployAccount' = $c.deploymentAccount; 'cluster.vault' = $c.vault; 'cluster.witness' = $c.witness
        'cluster.image' = $c.installImage; 'cluster.timeZone' = $c.timeZone; 'network.gateway' = $w.gateway
        'network.prefix' = $w.prefixLength; 'network.dns' = (@($w.dnsServers) -join ','); 'network.first' = $w.servicesFirst
        'network.vlan1' = @($w.storageVlans)[0]; 'network.vlan2' = @($w.storageVlans)[1]; 'network.time' = (@($w.timeServers) -join ',') }
    if ($null -ne $w.storageThroughSwitches) { $map['network.switches'] = @('no', 'yes')[[int][bool]$w.storageThroughSwitches] }
    if ($null -ne $c.unitExisting) { $map['cluster.unitThere'] = @('no', 'yes')[[int][bool]$c.unitExisting] }
    if ($null -ne $c.accountExisting) { $map['cluster.accountThere'] = @('no', 'yes')[[int][bool]$c.accountExisting] }
    $order = 0
    foreach ($s in @($Sections.servers | Where-Object { $_ })) {
        $order++
        $at = "servers.$order"
        $map["$at.name"] = $s.name; $map["$at.tag"] = $s.serviceTag; $map["$at.idrac"] = $s.idrac; $map["$at.address"] = $s.address
    }
    $flat = @{}
    foreach ($key in @($map.Keys)) { if ("$($map[$key])") { $flat[$key] = "$($map[$key])" } }
    return $flat
}

# The cluster, its servers and its network as rows of the list that the task shows when it has written the file.
function Get-ParametersClusterRows {
    param($Sections)
    $c = $Sections.cluster
    $w = $Sections.network
    $rows = @([pscustomobject]@{ Parameter = 'Cluster name'; Value = "$($c.name)" })
    $rows += [pscustomobject]@{ Parameter = 'Servers'; Value = "$($c.serversAtStart) at the start, $($c.serversInTheEnd) in the end" }
    $order = 0
    foreach ($s in @($Sections.servers | Where-Object { $_ })) {
        $order++
        $role = 'joins later'
        if ($order -le [int]$c.serversAtStart) { $role = 'starts the cluster' }
        $rows += [pscustomobject]@{ Parameter = "Server $order ($role)"; Value = "$($s.name), tag $($s.serviceTag), iDRAC $($s.idrac), $($s.address)" }
    }
    $rows += [pscustomobject]@{ Parameter = 'Gateway, network size, DNS'; Value = "$($w.gateway), /$($w.prefixLength), $(@($w.dnsServers) -join ' and ')" }
    $clocks = @($w.timeServers | Where-Object { $_ })
    if ($clocks.Count -gt 0) { $rows += [pscustomobject]@{ Parameter = 'Time servers'; Value = ($clocks -join ' and ') } }
    $rows += [pscustomobject]@{ Parameter = 'Addresses for the cluster''s services'; Value = "$($w.servicesFirst) to $($w.servicesLast) (six, in a row)" }
    if ($null -eq $w.storageThroughSwitches) { return $rows }
    $how = 'without switches'
    if ($w.storageThroughSwitches) { $how = 'through switches' }
    $rows += [pscustomobject]@{ Parameter = 'Storage'; Value = "$how, VLANs $(@($w.storageVlans) -join ' and ')" }
    return $rows
}

# The names in Active Directory and in Azure, the image and the time zone as the rows after them.
function Get-ParametersNameRows {
    param($Sections)
    $c = $Sections.cluster
    $a = $Sections.azure
    $rows = @([pscustomobject]@{ Parameter = 'Domain'; Value = "$($c.domain)" })
    $was = @{ $true = ' (there already)'; $false = ' (new: step 15 makes it)' }
    $rows += [pscustomobject]@{ Parameter = 'OU in Active Directory'; Value = "$($c.unitPath)$($was[[bool]$c.unitExisting])" }
    $rows += [pscustomobject]@{ Parameter = 'Deployment account'; Value = "$($c.deploymentAccount)$($was[[bool]$c.accountExisting])" }
    $rows += [pscustomobject]@{ Parameter = 'Azure subscription'; Value = "$($a.subscriptionName)" }
    $rows += [pscustomobject]@{ Parameter = 'Resource group and region'; Value = "$($a.resourceGroup), $($a.regionText)" }
    $rows += [pscustomobject]@{ Parameter = 'Vault for the secrets'; Value = "$($c.vault)" }
    if ("$($c.witness)") { $rows += [pscustomobject]@{ Parameter = 'Witness (from two servers on)'; Value = "a storage account, $($c.witness)" } }
    $image = "$($c.installImage)"
    if (-not $image) { $image = 'not on this server yet: asked again when this step runs again' }
    $rows += [pscustomobject]@{ Parameter = 'Install image'; Value = $image }
    $rows += [pscustomobject]@{ Parameter = 'Time zone'; Value = "$($c.timeZone)" }
    return @($rows | Where-Object { $_.Value })
}

# Every parameter of the new cluster that the file holds, as rows.
function Get-ParametersRows {
    param($Sections)
    return @(Get-ParametersClusterRows -Sections $Sections) + @(Get-ParametersNameRows -Sections $Sections)
}
