# The other lines of task 18.2: the address, the names and the clock, the way between the two computers, Azure and the directory;
# and the table that shows both sides next to each other. The first five lines are in Join/Lines.ps1.

# N-6: the address of the plan on the first port of the management network, and none that the cluster's own services use.
function Get-JoinAddressLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-6' -Parts 'Network', 'Services'
    if ($unread) { return $unread }
    $address = "$($Join.Plan.address)"
    $first = "$(@(@($Join.Cluster.Network.Intents | Where-Object { @($_.Kinds) -contains 'management' })[0].Ports)[0])"
    $none = @{ Bad = 'no network of the cluster names a port for its management'; Do = 'Read the networks on the node (Get-NetIntent).' }
    if (-not $first) { return (New-JoinLine -Id 'N-6' @none -Unsure) }
    $where = @($Join.Seen.Ports | Where-Object { @($_.Addresses) -contains $address } | ForEach-Object { "$($_.Name)" }) -join ', '
    if (-not $where) { $where = 'no port' }
    $bad = @()
    if ($where -ne $first) { $bad += "its address $address is on $where, and the first management port is $first" }
    $range = "$($Join.Services.First) to $($Join.Services.Last)"
    if (@($Join.Services.All) -contains $address) { $bad += "$address lies in the range of the services of the cluster ($range)" }
    $do = 'Azure Local takes the address of the first management port. Task 9.2 names another address, step 14 sets it.'
    return (New-JoinLine -Id 'N-6' -Bad $bad -Good "$address is on $first, outside of the range of the services ($range)" -Do $do)
}

# Texts as one text in one order, or the word none.
function Get-JoinListText {
    param([object[]]$List)
    $all = @($List | Where-Object { $_ } | ForEach-Object { "$_" } | Sort-Object -Unique)
    if ($all.Count -eq 0) { return 'none' }
    return ($all -join ', ')
}

# N-7: the same DNS servers, and a time server that the node uses too, by its name or by its address: a clock that runs apart breaks
# every sign-in.
function Get-JoinNamesLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-7' -Parts 'Node'
    if ($unread) { return $unread }
    $own = Get-JoinListText -List $Join.Seen.Dns
    $there = Get-JoinListText -List $Join.Node.Dns
    $bad = @()
    if ($own -ne $there) { $bad += "its DNS servers: $own; those of $($Join.On): $there" }
    $both = @($Join.Seen.Time | Where-Object { @($Join.Node.Time) -contains $_ })
    if ($both.Count -eq 0) { $both = @($Join.Seen.TimeAt | Where-Object { @($Join.Node.TimeAt) -contains $_ }) }
    $times = "its time servers: $(Get-JoinListText -List $Join.Seen.Time); those of $($Join.On): $(Get-JoinListText -List $Join.Node.Time)"
    if ($both.Count -eq 0) { $bad += $times }
    $do = 'Task 9.2 names both for the servers. Task 14.6 sets the time servers again, and an install (step 14) the DNS servers.'
    return (New-JoinLine -Id 'N-7' -Bad $bad -Good "DNS $own; time from $(Get-JoinListText -List $both), as on $($Join.On)" -Do $do)
}

# N-8: the server reaches the node on both ports, the node reaches the server on 5985. That the port 445 of the server is closed is
# no fault: a fresh system keeps it closed, and the forming of a cluster opened it by itself, in its first minute (read on
# 22 December 2026 in the log of the firewall of two servers).
function Get-JoinWayLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-8' -Parts 'Node'
    if ($unread) { return $unread }
    $name = "$($Join.Plan.name)"
    $ports = @(@{ Port = '445'; Open = $Join.Seen.Files }, @{ Port = '5985'; Open = $Join.Seen.Remote })
    $shut = @($ports | Where-Object { -not $_.Open } | ForEach-Object { $_.Port })
    $bad = @()
    if ($shut.Count -gt 0) { $bad += "$name does not reach $($Join.On) on port $($shut -join ' and ')" }
    if (-not $Join.Node.Remote) { $bad += "$($Join.On) does not reach $name on port 5985" }
    $do = 'Open these ports between the servers of the cluster: in the firewall between them, and in that of Windows.'
    return (New-JoinLine -Id 'N-8' -Bad $bad -Good "$name reaches $($Join.On) on 445 and 5985, and $($Join.On) reaches it on 5985" -Do $do)
}

# N-9: the machine in Azure: connected, and in the subscription, resource group, region and tenant of the nodes.
function Get-JoinAzureLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-9' -Parts 'Azure', 'Machine'
    if ($unread) { return $unread }
    $nodes = $Join.Cluster.Azure
    $do = 'Task 14.9 registers the server with Azure Arc, in the place that task 7.2 said.'
    $gone = "Azure lists no machine $($Join.Plan.name) in the resource group $($Join.Place.Group)"
    if (-not $Join.Machine) { return (New-JoinLine -Id 'N-9' -Bad $gone -Do $do) }
    $bad = @()
    if ("$($Join.Machine.Status)" -ne 'Connected') { $bad += "Azure says that it is $("$($Join.Machine.Status)".ToLower())" }
    $pairs = @(@('subscription', $Join.Place.Subscription, $nodes.Subscription), @('resource group', $Join.Place.Group, $nodes.ResourceGroup),
        @('region', $Join.Machine.Region, $nodes.Location), @('tenant', $Join.Place.Tenant, $nodes.Tenant))
    foreach ($pair in $pairs) { if ("$($pair[1])" -ne "$($pair[2])") { $bad += "its $($pair[0]) is $($pair[1]), that of the nodes $($pair[2])" } }
    return (New-JoinLine -Id 'N-9' -Bad $bad -Good "it is connected, in the resource group $($nodes.ResourceGroup), $($nodes.Location), as the nodes" -Do $do)
}

# N-10: an account of its name that an older system left would stop the join: a server joins the domain with a new one.
function Get-JoinAccountLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-10' -Parts 'Account'
    if ($unread) { return $unread }
    $name = "$($Join.Plan.name)"
    $bad = @()
    if ($Join.Account) { $bad += "Active Directory has a computer account $name already, and a server joins with a new one" }
    $do = 'Task 17.8 removes the accounts that an old cluster left. Another one is removed by a person who knows it.'
    if (-not (Test-ChapterTwoTaskReal -Id '17.8')) { $do = 'A person who knows it removes it from the directory, once nobody needs it any more.' }
    return (New-JoinLine -Id 'N-10' -Bad $bad -Good "it knows no computer $name" -Do $do)
}

# The ten lines, in their order.
function Get-JoinLines {
    param($Join)
    foreach ($line in 'Version', 'Free', 'Drives', 'Ports', 'Storage', 'Address', 'Names', 'Way', 'Azure', 'Account') { & "Get-Join$($line)Line" -Join $Join }
}

# One row of the table: what is compared, and both sides.
function Get-JoinRow {
    param([string]$What, [string]$Node, [string]$Server)
    return [pscustomobject]@{ What = $What; 'The node' = $Node; 'The new server' = $Server }
}

# The rows of a list of both sides: one for each place of the longer list.
function Get-JoinListRows {
    param([string]$What, $Node, $Server)
    $there = @($Node | Where-Object { $_ })
    $own = @($Server | Where-Object { $_ })
    for ($i = 0; $i -lt [math]::Max($there.Count, $own.Count); $i++) { Get-JoinRow -What "$What $($i + 1)" -Node "$($there[$i])" -Server "$($own[$i])" }
}

# The rows of the drives: how many of each kind the node gives the pool, and how many the server has.
function Get-JoinDriveRows {
    param($Join)
    $there = @{}
    $own = @{}
    $pooled = @()
    if ($Join.Cluster.Storage) { $pooled = @($Join.Cluster.Storage.Drives[$Join.On] | Where-Object { $_ }) }
    foreach ($text in $pooled) { $there[("$text" -split ' x ', 2)[1]] = ("$text" -split ' x ', 2)[0] }
    foreach ($kind in @($Join.Seen.Drives | Where-Object { $_ } | Group-Object { "$($_.Kind)" })) { $own["$($kind.Name)"] = $kind.Count }
    foreach ($kind in @(@($there.Keys) + @($own.Keys) | Sort-Object -Unique)) {
        Get-JoinRow -What "Drives $kind" -Node "$($there[$kind])" -Server "$($own[$kind])"
    }
}

# What a side says of the port of that name, in words.
function Get-JoinPortWord {
    param($Ports, [string]$Name)
    $port = Get-JoinPort -Ports $Ports -Name $Name
    if (-not $port) { return 'not there' }
    if (-not $port.Up) { return 'no link' }
    return (Get-FormPortSpeed -Port $port)
}

# The rows of the ports, by their names.
function Get-JoinPortRows {
    param($Join)
    $there = @($Join.Node.Ports | Where-Object { $_ })
    $own = @($Join.Seen.Ports | Where-Object { $_ })
    foreach ($name in @(@($there) + @($own) | ForEach-Object { "$($_.Name)" } | Sort-Object -Unique)) {
        $word = 'not read'
        if ($Join.Node) { $word = Get-JoinPortWord -Ports $there -Name $name }
        Get-JoinRow -What "Port $name" -Node $word -Server (Get-JoinPortWord -Ports $own -Name $name)
    }
}

# Both sides next to each other. The memory and the processors are judged by no line, and the package of the maker comes with the join.
function Get-JoinRows {
    param($Join)
    $node = $Join.Node
    $version = "$($Join.Seen.Version)"
    if ($version) { $version += ' (its last part is not noted)' }
    if ($Join.Notes.Chosen) { $version = "$($Join.Notes.Chosen)" }
    Get-JoinRow -What 'Name' -Node $Join.On -Server "$($Join.Plan.name), service tag $($Join.Who.Tag)"
    Get-JoinRow -What 'Version' -Node $Join.Cluster.System.Version -Server $version
    Get-JoinRow -What 'Build' -Node $Join.Cluster.Base.Build -Server $Join.Seen.Build
    Get-JoinDriveRows -Join $Join
    Get-JoinPortRows -Join $Join
    Get-JoinListRows -What 'DNS server' -Node $node.Dns -Server $Join.Seen.Dns
    Get-JoinListRows -What 'Time server' -Node $node.Time -Server $Join.Seen.Time
    Get-JoinRow -What 'Memory, GB' -Node $node.MemoryGB -Server $Join.Seen.MemoryGB
    Get-JoinRow -What 'Processor cores' -Node $node.Cores -Server $Join.Seen.Cores
    Get-JoinRow -What 'Package of the maker' -Node $Join.Cluster.System.Package -Server 'not compared'
}

# What is said of the size of the server and stops nothing: with less memory or fewer cores than the node it carries less than the
# node when that one fails.
function Write-JoinWarnings {
    param($Join)
    if (-not $Join.Node) { return }
    $less = @()
    if ([int]$Join.Seen.MemoryGB -lt [int]$Join.Node.MemoryGB) { $less += "$($Join.Seen.MemoryGB) GB of memory, $($Join.On) has $($Join.Node.MemoryGB) GB" }
    if ([int]$Join.Seen.Cores -lt [int]$Join.Node.Cores) { $less += "$($Join.Seen.Cores) processor cores, $($Join.On) has $($Join.Node.Cores)" }
    if ($less.Count -eq 0) { return }
    $so = "The join is possible. When $($Join.On) fails, this server carries only as many VMs as it has room for"
    Write-ChapterTwoWrapped -Status 'WARN' -Text "$($Join.Plan.name) has $($less -join '; and '). $so."
}
