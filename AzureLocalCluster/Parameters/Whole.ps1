# The parameters file as a whole, against the rules of its values. Task 9.2 checks each value when it is typed; a
# file can also be written beforehand, or changed by hand afterwards. Task 9.3 therefore reads every value of the
# file through its rule once more before it asks a directory, a network or a cloud about any of them.

# The rule of a value by its key in the file; a value of a server by the last part of its key.
$script:ParameterKeyRules = @{ 'cluster.servers' = 'count'; 'cluster.name' = 'clusterName'; 'network.gateway' = 'gateway'
    'network.prefix' = 'prefix'; 'network.dns' = 'dns'; 'network.time' = 'time'; 'network.first' = 'poolFirst'
    'network.vlan1' = 'vlan'; 'network.vlan2' = 'vlan'
    'cluster.unit' = 'unit'; 'cluster.deployAccount' = 'deployAccount'; 'cluster.vault' = 'vault'; 'cluster.witness' = 'witness'
    'cluster.timeZone' = 'timeZone'; name = 'serverName'; tag = 'serviceTag'; idrac = 'idrac'; address = 'serverAddress' }

# What a key of the file is called in a sentence: 'the name of the cluster', 'the address of server 2'.
$script:ParameterKeyTexts = @{ 'cluster.start' = 'the count of servers at the start'; 'cluster.servers' = 'the count of servers in the end'
    'cluster.name' = 'the name of the cluster'; 'network.gateway' = 'the gateway'; 'network.prefix' = 'the size of the network'
    'network.dns' = 'the DNS servers'; 'network.time' = 'the time servers'; 'network.first' = 'the first of the six addresses'
    'network.vlan1' = 'the VLAN of the first storage network'
    'network.vlan2' = 'the VLAN of the second storage network'; 'cluster.unit' = 'the name of the unit'
    'cluster.deployAccount' = 'the name of the deployment account'; 'cluster.vault' = 'the name of the vault'
    'cluster.witness' = 'the name of the storage account for the witness'; 'cluster.timeZone' = 'the time zone'
    name = 'the name'; tag = 'the service tag'; idrac = 'the iDRAC'; address = 'the address' }

function Get-ParametersKeyText {
    param([string]$Key)
    if ($Key -match '\Aservers\.(\d+)\.(\w+)\z') { return "$($script:ParameterKeyTexts[$Matches[2]]) of server $($Matches[1])" }
    return "$($script:ParameterKeyTexts[$Key])"
}

# The values that every cluster needs, by their key: those of the cluster, and four for each server. The time
# servers are not among them: a file of an earlier version names none, and line P-11 of task 9.3 says so.
function Get-ParametersNeeded {
    param([int]$Servers)
    $need = @('cluster.name', 'network.gateway', 'network.prefix', 'network.dns', 'network.first', 'cluster.unit', 'cluster.deployAccount',
        'cluster.vault', 'cluster.timeZone')
    for ($i = 1; $i -le $Servers; $i++) { $need += @("servers.$i.name", "servers.$i.tag", "servers.$i.idrac", "servers.$i.address") }
    if ($Servers -ge 2) { $need += @('cluster.witness', 'network.vlan1', 'network.vlan2') }
    return $need
}

# Why one value of the file cannot be used, or '': it goes through the rule of its kind, with every other value of
# the file as the answers so far.
function Get-ParametersValueDoubt {
    param($Flat, [string]$Key)
    $rule = $script:ParameterKeyRules[$Key]
    if (-not $rule) { $rule = $script:ParameterKeyRules[($Key -split '\.')[-1]] }
    if (-not $rule) { return '' }
    $index = 0
    if ($Key -match '\Aservers\.(\d+)\.' -or $Key -match 'vlan(\d)\z') { $index = [int]$Matches[1] }
    return "$((& $script:ParameterRules[$rule] -Value "$($Flat[$Key])" -Bag @{ Now = $Flat } -Index $index).Doubt)"
}

# Every value of the file that cannot be used, as "what: why". $Flat: the values by their key
# (ConvertTo-ParametersFlat). The two counts of servers come first: every other rule builds on them, so with one of
# them wrong nothing else is judged. A value that the cluster needs and the file does not hold is named too.
function Get-ParametersDoubts {
    param($Flat)
    $shape = @()
    if ("$($Flat['cluster.start'])" -notin '1', '2') { $shape += "$(Get-ParametersKeyText 'cluster.start'): it is 1 or 2" }
    $count = "$($Flat['cluster.servers'])"
    if ($count -notmatch '\A\d{1,2}\z') { $shape += "$(Get-ParametersKeyText 'cluster.servers'): it is a number" }
    if ($shape.Count -gt 0) { return $shape }
    $doubts = @()
    foreach ($key in @(Get-ParametersNeeded -Servers ([int]$count))) {
        if (-not "$($Flat[$key])") { $doubts += "$(Get-ParametersKeyText $key): it is not set" }
    }
    foreach ($key in @($Flat.Keys | Sort-Object)) {
        $doubt = Get-ParametersValueDoubt -Flat $Flat -Key $key
        if ($doubt) { $doubts += "$(Get-ParametersKeyText $key) ($($Flat[$key])): $doubt" }
    }
    return $doubts
}
