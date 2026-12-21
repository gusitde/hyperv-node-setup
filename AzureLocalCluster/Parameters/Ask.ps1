# The questions of task 9.2, the parameters of the new cluster. Each value is asked once. A question shows a value
# in [ ] when there is one to keep: the answer of a try that broke off, the value of an earlier run, or what task 9.1
# read; Enter keeps it. A value that breaks its rule (Rules.ps1, RulesNetwork.ps1) is said with the reason and asked
# again, three times at most; then the task stops, and nothing is written. Where the answer is one of a few, it is
# chosen from a list by its number.

# The answers as they come in. Now: the answers of this try, by their key (cluster.name, servers.1.name ...); the
# rules compare with these alone. Earlier: the answers of a try that broke off, so that nothing is typed twice.
# Saved: what the parameters file held before. Known: what task 9.1 read. File: the sections of the file (task 7.2).
function New-ParametersBag {
    param($File, $Known, $Before)
    $earlier = @{}
    foreach ($old in @($Before.Earlier, $Before.Now)) {
        foreach ($key in @($old.Keys | Where-Object { $_ })) { $earlier[$key] = "$($old[$key])" }
    }
    return @{ Now = [ordered]@{}; Earlier = $earlier; Saved = (ConvertTo-ParametersFlat -Sections $File); Known = $Known; File = $File }
}

# What a question proposes: the answer of a try that broke off, else the saved value, else $Fallback (what was read,
# or a name made from the name of the cluster).
function Get-ParametersProposal {
    param($Bag, [string]$Key, [string]$Fallback = '')
    foreach ($from in @($Bag.Earlier, $Bag.Saved)) {
        if ("$($from[$Key])") { return "$($from[$Key])" }
    }
    return $Fallback
}

# Says why a typed value cannot be used, on lines that do not break in a word.
function Write-ParametersDoubt {
    param([string]$Typed, [string]$Doubt)
    $parts = @(Split-ChapterTwoText -Text "'$Typed' cannot be used: $Doubt.")
    Write-Line 'WARN' $parts[0]
    foreach ($more in @($parts | Select-Object -Skip 1)) { Write-Line '' $more }
}

# One typed value. Enter takes the value in [ ]. Without one, Enter gives the question up and the task stops; a
# question that may stay open says so ($Open: what Enter then means) and takes Enter as no value: a value of an
# earlier run that breaks the rule by now (a file that is gone) is not proposed for it. $Rule names the rule of the
# value ($script:ParameterRules); $Index is the number of the server, for a value of a server.
function Read-ParametersOne {
    param($Bag, [string]$Key, [string]$Text, [string]$Rule, [string]$Fallback = '', [int]$Index = 0, [string]$Open = '')
    $proposal = Get-ParametersProposal -Bag $Bag -Key $Key -Fallback $Fallback
    $stale = ($Open -and $proposal -and (& $script:ParameterRules[$Rule] -Value $proposal -Bag $Bag -Index $Index).Doubt)
    if ($stale) { $proposal = '' }
    $prompt = "  $Text (Enter cancels)"
    if ($Open) { $prompt = "  $Text (Enter = $Open)" }
    if ($proposal) { $prompt = "  $Text [$proposal]" }
    for ($try = 1; $try -le 3; $try++) {
        $typed = "$(Read-Answer $prompt)".Trim()
        if (-not $typed) { $typed = $proposal }
        if (-not $typed -and $Open) { $Bag.Now[$Key] = ''; return }
        if (-not $typed) { throw "no answer came for: $Text" }
        $check = & $script:ParameterRules[$Rule] -Value $typed -Bag $Bag -Index $Index
        $doubt = "$($check.Doubt)"
        if (-not $doubt) { $doubt = Get-ParametersAzureDoubt -Bag $Bag -Key $Key -Value "$($check.Value)" }
        if (-not $doubt) { $Bag.Now[$Key] = "$($check.Value)"; Write-ParametersTaken -Key $Key -Value "$($check.Value)"; return }
        Write-ParametersDoubt -Typed $typed -Doubt $doubt
    }
    throw "three answers could not be used for: $Text"
}

# The line after an answer that is taken, at once: the value as the wizard keeps it, so that whoever typed it sees that
# its form was right and how it was read (a name in capitals, a list with each of its entries, the six addresses from
# the first to the last). A value in a form that cannot be used is said with the reason instead (Write-ParametersDoubt).
function Write-ParametersTaken {
    param([string]$Key, [string]$Value)
    $said = $Value
    $list = @($Value -split ',' | Where-Object { $_ })
    if ($Key -eq 'network.first') {
        $said = "$Value, so the six addresses are $Value to $(ConvertTo-ParametersAddress ((ConvertTo-ParametersNumber $Value) + 5))"
    }
    elseif ($list.Count -gt 1) { $said = "$($list.Count) entries: $($list -join ', ')" }
    elseif ($Key -eq 'cluster.timeZone') { $said = Get-ParametersZoneText -Id $Value }
    Write-Line 'OK' "Taken: $said"
}

# The name of a time zone with what Windows shows for it, like: Eastern Standard Time, (UTC-05:00) Eastern Time (US &
# Canada). So the zone that letters stand for is seen at once.
function Get-ParametersZoneText {
    param([string]$Id)
    $zone = @([System.TimeZoneInfo]::GetSystemTimeZones() | Where-Object { $_.Id -eq $Id })[0]
    if (-not $zone) { return $Id }
    return "$Id, $($zone.DisplayName)"
}

# One value chosen from a list by its number. Enter takes the earlier answer when there is one. $Values: what is
# kept for each option.
function Read-ParametersPick {
    param($Bag, [string]$Key, [string]$Question, [string[]]$Options, [string[]]$Values)
    $default = [array]::IndexOf($Values, (Get-ParametersProposal -Bag $Bag -Key $Key))
    $pick = Read-Choice -Question $Question -Options $Options -Default $default
    if ($pick -lt 0) { throw "no answer came for: $Question" }
    $Bag.Now[$Key] = $Values[$pick]
}

# The head of a group of questions: what is asked now, and what is worth knowing before the answer.
function Write-ParametersGroup {
    param([string]$Title, [string[]]$Text = @())
    Write-Host ''
    Write-Line 'INFO' $Title
    Write-Explain $Text
}

# The cluster: with how many servers it starts, how many it has in the end, its name.
function Read-ParametersCluster {
    param($Bag)
    Write-ParametersGroup -Title 'The cluster' -Text @('A cluster can start on one server: the other servers join it later, one by one (step 16).',
        'Or it starts on two servers at once.')
    Read-ParametersPick -Bag $Bag -Key 'cluster.start' -Question 'With how many servers does the new cluster start?' -Values @('1', '2') -Options @(
        'One server: the cluster starts on one, and every other server joins it later', 'Two servers: the cluster starts on two')
    $start = "$($Bag.Now['cluster.start'])"
    Read-ParametersOne -Bag $Bag -Key 'cluster.servers' -Text 'How many servers the cluster has in the end, as a number, like 2' -Rule 'count' -Fallback $start
    Read-ParametersOne -Bag $Bag -Key 'cluster.name' -Text 'The name of the new cluster, like AZL-CLU01' -Rule 'clusterName'
}

# The management network: gateway, size, DNS servers, and the time servers. The network that this server stands in
# is proposed, and for the time servers the clocks of the domain as its directory names them (task 9.1), else the
# DNS servers: in a domain those are its domain controllers. Other names or addresses can be typed.
function Read-ParametersNetwork {
    param($Bag)
    $net = $Bag.Known.Network
    Write-ParametersGroup -Title 'The management network of the new cluster' -Text @(
        'Its gateway, its size and its DNS servers cannot be changed after the deployment.')
    if ($net) { Write-Explain @("Proposed: the network that this server stands in (gateway $($net.Gateway), /$($net.Prefix)).") }
    Read-ParametersOne -Bag $Bag -Key 'network.gateway' -Text 'The gateway: one address, like 10.10.50.1' -Rule 'gateway' -Fallback "$($net.Gateway)"
    $size = 'The size of the network, as its prefix length: a number, like 24 for 255.255.255.0'
    Read-ParametersOne -Bag $Bag -Key 'network.prefix' -Text $size -Rule 'prefix' -Fallback "$($net.Prefix)"
    $text = 'The DNS servers, with commas, like 10.10.50.10,10.10.50.11'
    Read-ParametersOne -Bag $Bag -Key 'network.dns' -Text $text -Rule 'dns' -Fallback (@($net.Dns) -join ',')
    $clocks = @($Bag.Known.TimeServers | Where-Object { $_ }) -join ','
    if (-not $clocks) { $clocks = "$($Bag.Now['network.dns'])" }
    Write-Explain @('The servers take their time from the time servers: Azure and Active Directory refuse a server whose clock is off.')
    $text = 'The time servers, with commas, like 10.10.50.10,10.10.50.11'
    Read-ParametersOne -Bag $Bag -Key 'network.time' -Text $text -Rule 'time' -Fallback $clocks
}

# One server, in the order the servers join: its computer name, its service tag, its iDRAC, its address.
function Read-ParametersServer {
    param($Bag, [int]$Index)
    $role = 'it joins the cluster later'
    if ($Index -le [int]$Bag.Now['cluster.start']) { $role = 'it starts the cluster' }
    Write-ParametersGroup -Title "Server $Index of $($Bag.Now['cluster.servers']): $role"
    $ask = @{ Bag = $Bag; Index = $Index }
    Read-ParametersOne @ask -Key "servers.$Index.name" -Text "Server $($Index): its computer name, like $('AZL-NODE{0:d2}' -f $Index)" -Rule 'serverName'
    Read-ParametersOne @ask -Key "servers.$Index.tag" -Text "Server $($Index): its service tag, 7 letters and digits, like ABC1234" -Rule 'serviceTag'
    $text = "Server $($Index): its iDRAC address, like 10.10.50.$(100 + $Index) or 10.10.50.$(100 + $Index):8443"
    Read-ParametersOne @ask -Key "servers.$Index.idrac" -Text $text -Rule 'idrac'
    $text = "Server $($Index): the address it gets in the management network, like 10.10.50.$(20 + $Index)"
    Read-ParametersOne @ask -Key "servers.$Index.address" -Text $text -Rule 'serverAddress'
}

# The six addresses for the cluster's own services and, for a cluster of two servers or more, how storage is
# connected, with the VLANs of its two networks (711 and 712 are the ones that Azure Local proposes).
function Read-ParametersServices {
    param($Bag)
    Write-ParametersGroup -Title 'The addresses of the cluster''s own services' -Text @(
        'Six free addresses in a row, in the management network. They cannot be changed after the deployment.',
        'Type one address: the first of the six, like 10.10.50.60. The wizard takes it and the next',
        'five (10.10.50.60 to 10.10.50.65). No range, no mask, no list.')
    Read-ParametersOne -Bag $Bag -Key 'network.first' -Text 'The first of the six addresses: one address, like 10.10.50.60' -Rule 'poolFirst'
    if ([int]$Bag.Now['cluster.servers'] -lt 2) { return }
    Read-ParametersPick -Bag $Bag -Key 'network.switches' -Question 'How are the storage ports of the servers connected?' -Values @('yes', 'no') -Options @(
        'Through switches', 'Without switches: cabled from server to server')
    $text = 'The VLAN of the first storage network: a number from 1 to 4094, like 711'
    Read-ParametersOne -Bag $Bag -Key 'network.vlan1' -Text $text -Rule 'vlan' -Fallback '711' -Index 1
    $text = 'The VLAN of the second storage network: a number from 1 to 4094, like 712'
    Read-ParametersOne -Bag $Bag -Key 'network.vlan2' -Text $text -Rule 'vlan' -Fallback '712' -Index 2
}

# The names in Active Directory and in Azure: the unit and its deployment account, the vault and, for a cluster of
# two servers or more, the witness. Where the cluster lives in Azure is the answer of task 7.2: it is shown.
function Read-ParametersNames {
    param($Bag)
    $name = "$($Bag.Now['cluster.name'])"
    $place = "$($Bag.File.directory.unitPlace)"
    Write-ParametersGroup -Title 'Active Directory' -Text @(
        'The cluster gets an OU (organizational unit) of its own, in the place that task 7.2 chose:', $place,
        'Azure Local puts the computer accounts of its servers and its deployment account into it.',
        'The OUs that are there already in that place are listed: one made for this cluster beforehand',
        'can be chosen, with an account in it; task 9.3 then reads both as Microsoft prepares them.',
        'Or a new OU is typed: the name of the cluster is proposed. Step 15 makes a new OU and account.')
    Read-ParametersUnit -Bag $Bag -Place $place -Name $name
    Read-ParametersAccount -Bag $Bag -Unit "OU=$($Bag.Now['cluster.unit']),$place" -Name $name
    $azure = $Bag.File.azure
    Write-ParametersGroup -Title 'Azure' -Text @("The cluster lives where task 7.2 said: subscription $($azure.subscriptionName),",
        "resource group $($azure.resourceGroup), $($azure.regionText).")
    Read-ParametersAzureName -Bag $Bag -Kind 'vault' -Proposal (Get-ParametersNameProposal -Cluster $name -Kind 'vault')
    if ([int]$Bag.Now['cluster.servers'] -lt 2) { return }
    Read-ParametersAzureName -Bag $Bag -Kind 'storage' -Proposal (Get-ParametersNameProposal -Cluster $name -Kind 'witness')
}

# The install: the image and the time zone. The image may stay open until it is on this server.
function Read-ParametersInstall {
    param($Bag)
    Write-ParametersGroup -Title 'The install' -Text @('The install image of Azure Local is an ISO file on this server: step 14 installs the servers from it.')
    $text = 'The path of the install image, like C:\Images\AzureLocal.iso'
    Read-ParametersOne -Bag $Bag -Key 'cluster.image' -Text $text -Rule 'image' -Open 'it is not on this server yet'
    $text = 'The time zone of the servers, like EST, CST, MST, PST or UTC'
    Read-ParametersOne -Bag $Bag -Key 'cluster.timeZone' -Text $text -Rule 'timeZone' -Fallback "$($Bag.Known.TimeZone)"
}

# The questions in their order: the network before the servers, whose addresses lie in it; the servers before the
# six addresses, which none of them may have.
function Read-ParametersAll {
    param($Bag)
    Read-ParametersCluster -Bag $Bag
    Read-ParametersNetwork -Bag $Bag
    for ($i = 1; $i -le [int]$Bag.Now['cluster.servers']; $i++) { Read-ParametersServer -Bag $Bag -Index $i }
    Read-ParametersServices -Bag $Bag
    Read-ParametersNames -Bag $Bag
    Read-ParametersInstall -Bag $Bag
}
