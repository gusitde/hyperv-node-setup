# What task 18.4 reads on the node of a cluster of one server: its ports with everything that uses them, how far its networks are, and
# how they are set, as a text for a file. Everything here only reads. A read that fails throws: a port whose use could not be
# read is never taken for a free one.

# Runs on the node: its ports, each with what uses it (Use): a virtual switch, a team, a network of the cluster, an address, a route or
# a VLAN. One of these alone does not show it: the port of a virtual switch holds no address. What Windows gives every port by
# itself is no use of it: the addresses 169.254 and fe80, and the routes for messages to all.
$script:JoinNetPortsRead = {
    $cards = @(Get-NetAdapter -Physical -ErrorAction Stop | Sort-Object Name)
    $use = @{}
    $held = @{}
    foreach ($card in $cards) { $use["$($card.Name)"] = @(); $held["$($card.Name)"] = @() }
    $note = { param($name, $what) if ($use.ContainsKey("$name") -and $use["$name"] -notcontains $what) { $use["$name"] += $what } }
    foreach ($switch in @(Get-VMSwitch -ErrorAction Stop)) {
        $of = @($switch.NetAdapterInterfaceDescriptions | ForEach-Object { "$_" })
        foreach ($card in @($cards | Where-Object { $of -contains "$($_.InterfaceDescription)" })) { & $note $card.Name "the virtual switch $($switch.Name)" }
    }
    if (Get-Command -Name Get-NetLbfoTeamMember -ErrorAction SilentlyContinue) {
        foreach ($member in @(Get-NetLbfoTeamMember -ErrorAction Stop)) { & $note $member.Name "the team $($member.Team)" }
    }
    foreach ($network in @(Get-NetIntent -ErrorAction Stop)) {
        foreach ($name in @($network.NetAdapterNamesAsList)) { & $note $name "the network $($network.IntentName) of the cluster" }
    }
    $all = '\A(169\.254\.|fe80:|ff[0-9a-f]{2}:|224\.|255\.255\.255\.255)'
    foreach ($ip in @(Get-NetIPAddress -ErrorAction Stop | Where-Object { "$($_.IPAddress)" -notmatch $all })) {
        & $note $ip.InterfaceAlias "the address $($ip.IPAddress)"
        if ($held.ContainsKey("$($ip.InterfaceAlias)")) { $held["$($ip.InterfaceAlias)"] += "$($ip.IPAddress)" }
    }
    foreach ($route in @(Get-NetRoute -ErrorAction Stop | Where-Object { "$($_.DestinationPrefix)" -notmatch $all })) {
        if (@($held["$($route.InterfaceAlias)"]).Count -eq 0) { & $note $route.InterfaceAlias "a route to $($route.DestinationPrefix)" }
    }
    foreach ($card in $cards) {
        if ([int]$card.VlanID -gt 0) { & $note $card.Name "the VLAN $($card.VlanID)" }
        @{ Name = "$($card.Name)"; Kind = "$($card.InterfaceDescription)"; Up = ("$($card.Status)" -eq 'Up'); Speed = [long]$card.Speed
            Addresses = @($held["$($card.Name)"]); Use = @($use["$($card.Name)"]) }
    }
}

# Runs on the node: the names of its networks, which of them carry storage, and one row for each network and node: whether it is
# made (Made, Completed at its end) and whether it is as it should be (State, Success), with the words of an error.
$script:JoinNetStateRead = {
    $networks = @(Get-NetIntent -ErrorAction Stop)
    $rows = @()
    foreach ($row in @(Get-NetIntentStatus -ErrorAction Stop)) {
        $rows += @{ Network = "$($row.IntentName)"; On = "$($row.Host)"; Made = "$($row.ProvisioningStatus)"; State = "$($row.ConfigurationStatus)"
            Error = "$($row.Error)" }
    }
    @{ Names = @($networks | ForEach-Object { "$($_.IntentName)" }); Rows = $rows
        Storage = @($networks | Where-Object { $_.IsStorageIntentSet } | ForEach-Object { "$($_.IntentName)" }) }
}

# Runs on the node: how its networks, virtual switches, ports, addresses and routes are set now, as one text. Every value is a word: the
# file is for a person.
$script:JoinNetBeforeRead = {
    $rows = { param($list, [string[]]$names)
        foreach ($one in @($list | Where-Object { $_ })) {
            $row = [ordered]@{}
            foreach ($name in $names) { $row[$name] = @($one.$name | ForEach-Object { "$_" }) -join ', ' }
            $row
        } }
    $all = [ordered]@{ At = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss \U\T\C'); Node = "$env:COMPUTERNAME"
        Cluster = "$((Get-Cluster -ErrorAction Stop).Name)" }
    $all.Networks = @(& $rows (Get-NetIntent -ErrorAction Stop) 'IntentName', 'IsManagementIntentSet', 'IsComputeIntentSet', 'IsStorageIntentSet',
        'NetAdapterNamesAsList', 'StorageVLANs')
    $all.States = @(& $rows (Get-NetIntentStatus -ErrorAction Stop) 'IntentName', 'Host', 'ProvisioningStatus', 'ConfigurationStatus', 'Error')
    $all.VirtualSwitches = @(& $rows (Get-VMSwitch -ErrorAction Stop) 'Name', 'SwitchType', 'EmbeddedTeamingEnabled', 'AllowManagementOS',
        'NetAdapterInterfaceDescriptions')
    $all.Ports = @(& $rows (Get-NetAdapter -ErrorAction Stop) 'Name', 'InterfaceDescription', 'Status', 'LinkSpeed', 'MacAddress', 'VlanID', 'MtuSize')
    $all.Addresses = @(& $rows (Get-NetIPAddress -ErrorAction Stop) 'InterfaceAlias', 'IPAddress', 'PrefixLength', 'PrefixOrigin')
    $all.Routes = @(& $rows (Get-NetRoute -ErrorAction Stop) 'DestinationPrefix', 'NextHop', 'InterfaceAlias', 'RouteMetric')
    $all.ClusterNetworks = @(& $rows (Get-ClusterNetwork -ErrorAction Stop) 'Name', 'Address', 'AddressMask', 'Role', 'State')
    $all.VmPorts = @(& $rows (Get-VMNetworkAdapter -All -ErrorAction Stop) 'VMName', 'Name', 'SwitchName', 'MacAddress')
    ConvertTo-Json -InputObject $all -Depth 5
}

# The ports of the node. Microsoft's command takes the names of the ports as one text with commas between them, and looks for each with
# wildcards: a name that holds one of these signs cannot be told to it.
function Get-JoinNetPorts {
    param([string]$Node)
    foreach ($port in @(Get-ChapterTwoFromNode -Node $Node -Script $script:JoinNetPortsRead)) {
        if ("$($port.Name)" -match '[,;\[\]*?]') { $port.Use = @($port.Use) + @('a sign in its name that Microsoft''s command cannot take (, ; [ ] * ?)') }
        $port
    }
}

# The networks of the node now.
function Get-JoinNetState {
    param([string]$Node)
    return (Get-ChapterTwoFromNode -Node $Node -Script $script:JoinNetStateRead)
}

# What is not ready of the networks of these names, as texts: a network is ready when every node says Completed and Success of it. One
# that no node says anything of is not.
function Get-JoinNetOpen {
    param($State, [string[]]$Names)
    foreach ($name in $Names) {
        $rows = @($State.Rows | Where-Object { $_ -and "$($_.Network)" -eq $name })
        if ($rows.Count -eq 0) { "$name says nothing yet"; continue }
        foreach ($row in @($rows | Where-Object { "$($_.Made)" -ne 'Completed' -or "$($_.State)" -ne 'Success' })) {
            $says = @("$($row.Made)", "$($row.State)", "$($row.Error)" | Where-Object { $_ })
            "$name on $("$($row.On)".ToUpperInvariant()) reads $($says -join ', ')"
        }
    }
}

# Writes how the networks of the node are now into a file of its own next to the script, and reads it back. Returns its path.
function Save-JoinNetBefore {
    param($Cluster)
    $text = "$(Get-ChapterTwoFromNode -Node "$($Cluster.Node)" -Script $script:JoinNetBeforeRead)"
    if ($text -notmatch '"Networks"') { throw 'the node said nothing of its networks' }
    $name = "$($Cluster.Name)" -replace '[^A-Za-z0-9.-]', '_'
    $path = Get-OutputPath -Name "HyperV-Node.networks-before-$name-$([DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')).json"
    [System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($true)))
    if ([System.IO.File]::ReadAllText($path) -cne $text) { throw "the file $path does not hold what was written" }
    return $path
}
