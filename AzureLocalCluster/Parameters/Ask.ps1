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
        if (-not $check.Doubt) { $Bag.Now[$Key] = "$($check.Value)"; return }
        Write-ParametersDoubt -Typed $typed -Doubt "$($check.Doubt)"
    }
    throw "three answers could not be used for: $Text"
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
    Read-ParametersOne -Bag $Bag -Key 'cluster.servers' -Text 'How many servers the cluster has in the end' -Rule 'count' -Fallback $start
    Read-ParametersOne -Bag $Bag -Key 'cluster.name' -Text 'The name of the new cluster' -Rule 'clusterName'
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
    Read-ParametersOne -Bag $Bag -Key 'network.gateway' -Text 'The gateway' -Rule 'gateway' -Fallback "$($net.Gateway)"
    $size = 'The size of the network, as its prefix length (24 for 255.255.255.0)'
    Read-ParametersOne -Bag $Bag -Key 'network.prefix' -Text $size -Rule 'prefix' -Fallback "$($net.Prefix)"
    Read-ParametersOne -Bag $Bag -Key 'network.dns' -Text 'The DNS servers, with commas between them' -Rule 'dns' -Fallback (@($net.Dns) -join ',')
    $clocks = @($Bag.Known.TimeServers | Where-Object { $_ }) -join ','
    if (-not $clocks) { $clocks = "$($Bag.Now['network.dns'])" }
    Write-Explain @('The servers take their time from the time servers: Azure and Active Directory refuse a server whose clock is off.')
    Read-ParametersOne -Bag $Bag -Key 'network.time' -Text 'The time servers, with commas between them' -Rule 'time' -Fallback $clocks
}

# One server, in the order the servers join: its computer name, its service tag, its iDRAC, its address.
function Read-ParametersServer {
    param($Bag, [int]$Index)
    $role = 'it joins the cluster later'
    if ($Index -le [int]$Bag.Now['cluster.start']) { $role = 'it starts the cluster' }
    Write-ParametersGroup -Title "Server $Index of $($Bag.Now['cluster.servers']): $role"
    $ask = @{ Bag = $Bag; Index = $Index }
    Read-ParametersOne @ask -Key "servers.$Index.name" -Text "Server $($Index): its computer name" -Rule 'serverName'
    Read-ParametersOne @ask -Key "servers.$Index.tag" -Text "Server $($Index): its service tag" -Rule 'serviceTag'
    Read-ParametersOne @ask -Key "servers.$Index.idrac" -Text "Server $($Index): the address of its iDRAC" -Rule 'idrac'
    Read-ParametersOne @ask -Key "servers.$Index.address" -Text "Server $($Index): the address it gets in the management network" -Rule 'serverAddress'
}

# The six addresses for the cluster's own services and, for a cluster of two servers or more, how storage is
# connected, with the VLANs of its two networks (711 and 712 are the ones that Azure Local proposes).
function Read-ParametersServices {
    param($Bag)
    Write-ParametersGroup -Title 'The addresses of the cluster''s own services' -Text @(
        'Six free addresses in a row, in the management network. They cannot be changed after the deployment.')
    Read-ParametersOne -Bag $Bag -Key 'network.first' -Text 'The first of the six addresses in a row' -Rule 'poolFirst'
    if ([int]$Bag.Now['cluster.servers'] -lt 2) { return }
    Read-ParametersPick -Bag $Bag -Key 'network.switches' -Question 'How are the storage ports of the servers connected?' -Values @('yes', 'no') -Options @(
        'Through switches', 'Without switches: cabled from server to server')
    Read-ParametersOne -Bag $Bag -Key 'network.vlan1' -Text 'The VLAN of the first storage network' -Rule 'vlan' -Fallback '711' -Index 1
    Read-ParametersOne -Bag $Bag -Key 'network.vlan2' -Text 'The VLAN of the second storage network' -Rule 'vlan' -Fallback '712' -Index 2
}

# The names in Active Directory and in Azure: the unit and its deployment account, the vault and, for a cluster of
# two servers or more, the witness. Where the cluster lives in Azure is the answer of task 7.2: it is shown.
function Read-ParametersNames {
    param($Bag)
    $name = "$($Bag.Now['cluster.name'])"
    $place = "$($Bag.File.directory.unitPlace)"
    Write-ParametersGroup -Title 'Active Directory' -Text @('The unit of the new cluster is made in the place of task 7.2:', $place,
        'The deployment account is made in that unit: Azure deploys the cluster with it.')
    Read-ParametersOne -Bag $Bag -Key 'cluster.unit' -Text 'The name of the unit' -Rule 'unit' -Fallback $name
    $deploy = Get-ParametersNameProposal -Cluster $name -Kind 'deployAccount'
    Read-ParametersOne -Bag $Bag -Key 'cluster.deployAccount' -Text 'The name of the deployment account' -Rule 'deployAccount' -Fallback $deploy
    $azure = $Bag.File.azure
    Write-ParametersGroup -Title 'Azure' -Text @("The cluster lives where task 7.2 said: subscription $($azure.subscriptionName),",
        "resource group $($azure.resourceGroup), $($azure.regionText).")
    $vault = Get-ParametersNameProposal -Cluster $name -Kind 'vault'
    Read-ParametersOne -Bag $Bag -Key 'cluster.vault' -Text 'The name of the vault for the secrets' -Rule 'vault' -Fallback $vault
    if ([int]$Bag.Now['cluster.servers'] -lt 2) { return }
    $witness = Get-ParametersNameProposal -Cluster $name -Kind 'witness'
    Read-ParametersOne -Bag $Bag -Key 'cluster.witness' -Text 'The name of the storage account for the witness' -Rule 'witness' -Fallback $witness
}

# The install: the image and the time zone. The image may stay open until it is on this server.
function Read-ParametersInstall {
    param($Bag)
    Write-ParametersGroup -Title 'The install' -Text @('The install image of Azure Local is an ISO file on this server: step 14 installs the servers from it.')
    Read-ParametersOne -Bag $Bag -Key 'cluster.image' -Text 'The path of the install image' -Rule 'image' -Open 'it is not on this server yet'
    Read-ParametersOne -Bag $Bag -Key 'cluster.timeZone' -Text 'The time zone of the servers' -Rule 'timeZone' -Fallback "$($Bag.Known.TimeZone)"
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
