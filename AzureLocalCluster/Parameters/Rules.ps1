# The rules of the values that task 9.2 asks: what a name of the new cluster must look like before it is written
# into the parameters file (the rules of the addresses are in RulesNetwork.ps1). Each rule gets the typed value, the
# answers of this run so far and, for a value of a server, the number of that server; it returns @{ Value; Doubt }:
# the value as it is kept, and '' or why it cannot be used. A rule asks no network, no directory and no cloud:
# whether a name is free is the work of task 9.3. The rules come from Microsoft's pages for the deployment of Azure
# Local (prerequisites, Active Directory) and from Azure's rules for the names of a vault and of a storage account.

# The rule of each kind of value, by the name that a question gives it.
$script:ParameterRules = @{ count = 'Get-ParametersCountCheck'; clusterName = 'Get-ParametersClusterNameCheck'
    serverName = 'Get-ParametersServerNameCheck'; serviceTag = 'Get-ParametersTagCheck'; idrac = 'Get-ParametersIdracCheck'
    gateway = 'Get-ParametersGatewayCheck'; prefix = 'Get-ParametersPrefixCheck'; dns = 'Get-ParametersDnsCheck'; time = 'Get-ParametersTimeCheck'
    serverAddress = 'Get-ParametersServerAddressCheck'; poolFirst = 'Get-ParametersPoolCheck'; vlan = 'Get-ParametersVlanCheck'
    unit = 'Get-ParametersUnitCheck'; deployAccount = 'Get-ParametersDeployCheck'; vault = 'Get-ParametersVaultCheck'
    witness = 'Get-ParametersWitnessCheck'; image = 'Get-ParametersImageCheck'; timeZone = 'Get-ParametersTimeZoneCheck' }

# What a rule answers.
function New-ParametersCheck {
    param([string]$Value, [string]$Doubt = '')
    return @{ Value = $Value; Doubt = $Doubt }
}

# The answers of this run for one value of every other server: the names, the tags, the addresses. $Index 0 gives
# the value of every server.
function Get-ParametersOtherServers {
    param($Bag, [string]$Field, [int]$Index)
    $count = [int]$Bag.Now['cluster.servers']
    return @(for ($i = 1; $i -le $count; $i++) {
            $value = "$($Bag.Now["servers.$i.$Field"])"
            if ($i -ne $Index -and $value) { $value }
        })
}

# How many servers the cluster has in the end: from the servers of the start up to 16, the most that Azure Local takes.
function Get-ParametersCountCheck {
    param([string]$Value, $Bag, [int]$Index)
    $start = [int]$Bag.Now['cluster.start']
    if ($Value -notmatch '\A\d{1,2}\z' -or [int]$Value -lt $start -or [int]$Value -gt 16) {
        return (New-ParametersCheck -Value $Value -Doubt "a number from $start (the servers of the start) to 16")
    }
    return (New-ParametersCheck -Value "$([int]$Value)")
}

# Why a text cannot be a computer name of Windows, or '': $Least to 15 letters, digits or hyphens, not only digits,
# no hyphen at an end.
function Get-ParametersNameDoubt {
    param([string]$Name, [int]$Least = 1)
    $ok = ($Name -match '\A[A-Za-z0-9]([A-Za-z0-9-]{0,13}[A-Za-z0-9])?\z' -and $Name -notmatch '\A\d+\z' -and $Name.Length -ge $Least)
    if ($ok) { return '' }
    return "a name has $Least to 15 letters, digits or hyphens, not only digits, and no hyphen at an end"
}

# The name of the new cluster: 3 to 15 characters. It is kept in capitals, as Windows shows it.
function Get-ParametersClusterNameCheck {
    param([string]$Value, $Bag, [int]$Index)
    $name = $Value.ToUpperInvariant()
    return (New-ParametersCheck -Value $name -Doubt (Get-ParametersNameDoubt -Name $name -Least 3))
}

# The computer name of a server: a name of its own, not the name of the cluster and not the name of another server.
function Get-ParametersServerNameCheck {
    param([string]$Value, $Bag, [int]$Index)
    $name = $Value.ToUpperInvariant()
    $doubt = Get-ParametersNameDoubt -Name $name
    if (-not $doubt -and $name -eq "$($Bag.Now['cluster.name'])") { $doubt = 'that is the name of the cluster: a server has a name of its own' }
    $others = @(Get-ParametersOtherServers -Bag $Bag -Field 'name' -Index $Index)
    if (-not $doubt -and $others -contains $name) { $doubt = 'another server of the cluster has that name' }
    return (New-ParametersCheck -Value $name -Doubt $doubt)
}

# The service tag of a server: 7 letters and digits, of this server alone. It is kept in capitals.
function Get-ParametersTagCheck {
    param([string]$Value, $Bag, [int]$Index)
    $tag = $Value.ToUpperInvariant()
    $doubt = ''
    if ($tag -notmatch '\A[A-Z0-9]{7}\z') { $doubt = 'a service tag has 7 letters and digits, as the label of the server and its iDRAC show it' }
    $others = @(Get-ParametersOtherServers -Bag $Bag -Field 'tag' -Index $Index)
    if (-not $doubt -and $others -contains $tag) { $doubt = 'another server of the cluster has that service tag' }
    return (New-ParametersCheck -Value $tag -Doubt $doubt)
}

# The name of the unit of the new cluster in Active Directory: one name, not a path. Microsoft's tool for the unit
# takes none of & " ' < >; a comma, an equals sign and the other signs of a path would have to be written in another
# way inside a path, and so would a space at the start or the end: they are not taken either. So the path of the unit
# is its name in its place, sign by sign. The name of an OU that task 9.2 found in that place and cannot take
# (UnitsBusy) is no new one: the directory holds one OU of a name in a place.
function Get-ParametersUnitCheck {
    param([string]$Value, $Bag, [int]$Index)
    $doubt = ''
    if ($Value.Length -gt 64 -or $Value -match '[&"''<>,=+;#\\/\p{Cc}]') {
        $doubt = 'the name of a unit has 1 to 64 characters and none of & " '' < > , = + ; # \ /. It is a name, not a path'
    }
    if ($Value -match '\A\s|\s\z') { $doubt = 'the name of a unit has no space at its start or its end' }
    if (-not $doubt -and @($Bag.UnitsBusy) -contains $Value) {
        $doubt = 'an OU of that name is there already in this place, and cannot be taken: it holds computers or OUs, or could not be read'
    }
    return (New-ParametersCheck -Value $Value -Doubt $doubt)
}

# The name of the deployment account: 1 to 20 letters, digits, hyphens or underscores, not starting with a digit or
# a hyphen, and not a name that Windows keeps for its administrators.
function Get-ParametersDeployCheck {
    param([string]$Value, $Bag, [int]$Index)
    $doubt = ''
    if ($Value -notmatch '\A[A-Za-z_][A-Za-z0-9_-]{0,19}\z') {
        $doubt = 'the name has 1 to 20 letters, digits, hyphens or underscores, and starts with a letter or an underscore'
    }
    if ($Value -match '\A(admin|administrator)\z') { $doubt = 'admin and administrator are not taken: the account has a name of its own' }
    return (New-ParametersCheck -Value $Value -Doubt $doubt)
}

# The name of the vault for the secrets, by Azure's rule for a vault.
function Get-ParametersVaultCheck {
    param([string]$Value, $Bag, [int]$Index)
    $doubt = ''
    if ($Value -notmatch '\A[A-Za-z][A-Za-z0-9-]{1,22}[A-Za-z0-9]\z' -or $Value -match '--') {
        $doubt = 'the name of a vault has 3 to 24 letters, digits or hyphens, starts with a letter, ends with a letter or a digit, no two hyphens in a row'
    }
    return (New-ParametersCheck -Value $Value -Doubt $doubt)
}

# The name of the storage account for the witness, by Azure's rule for a storage account. It is kept in small letters.
function Get-ParametersWitnessCheck {
    param([string]$Value, $Bag, [int]$Index)
    $name = $Value.ToLowerInvariant()
    $doubt = ''
    if ($name -notmatch '\A[a-z0-9]{3,24}\z') { $doubt = 'the name of a storage account has 3 to 24 small letters and digits, and nothing else' }
    return (New-ParametersCheck -Value $name -Doubt $doubt)
}

# The install image: an ISO file that is on this server now (the rule that chapter 1 has for its install images).
function Get-ParametersImageCheck {
    param([string]$Value, $Bag, [int]$Index)
    $path = ConvertTo-CleanPath $Value
    return (New-ParametersCheck -Value $path -Doubt (Test-IsoFile $path))
}

# The time zones by the letters that people type for them (owner, 21 December 2026: the names of Windows are not
# typed by anybody), each as the name of Windows that Azure Local takes. Letters that stand for more than one zone
# are read as the zones of North America, where this version works (East US).
$script:TimeZoneLetters = @{ 'UTC' = 'UTC'; 'GMT' = 'GMT Standard Time'; 'CET' = 'W. Europe Standard Time'; 'CEST' = 'W. Europe Standard Time'
    'EST' = 'Eastern Standard Time'; 'EDT' = 'Eastern Standard Time'; 'ET' = 'Eastern Standard Time'
    'CST' = 'Central Standard Time'; 'CDT' = 'Central Standard Time'; 'CT' = 'Central Standard Time'
    'MST' = 'Mountain Standard Time'; 'MDT' = 'Mountain Standard Time'; 'MT' = 'Mountain Standard Time'
    'PST' = 'Pacific Standard Time'; 'PDT' = 'Pacific Standard Time'; 'PT' = 'Pacific Standard Time'
    'AKST' = 'Alaskan Standard Time'; 'AKDT' = 'Alaskan Standard Time'; 'HST' = 'Hawaiian Standard Time'
    'JST' = 'Tokyo Standard Time'; 'AEST' = 'AUS Eastern Standard Time' }

# The time zone of the servers: its letters (EST, PST, UTC, ...) or a name that Windows knows, in any case; kept as
# Windows writes the name.
function Get-ParametersTimeZoneCheck {
    param([string]$Value, $Bag, [int]$Index)
    $name = "$Value".Trim()
    $letters = $script:TimeZoneLetters[$name.ToUpperInvariant()]
    if ($letters) { $name = $letters }
    $zone = @([System.TimeZoneInfo]::GetSystemTimeZones() | Where-Object { $_.Id -ieq $name })[0]
    if ($zone) { return (New-ParametersCheck -Value "$($zone.Id)") }
    $doubt = 'Windows knows no time zone of that name: type its letters, like EST, CST, MST, PST or UTC, or its name, like Eastern Standard Time'
    return (New-ParametersCheck -Value $Value -Doubt $doubt)
}

# What the wizard proposes for a name that goes with the name of the cluster: the deployment account, the vault and
# the witness. '' when the proposal would break the rule of that name.
function Get-ParametersNameProposal {
    param([string]$Cluster, [string]$Kind)
    $low = $Cluster.ToLowerInvariant()
    $made = @{ deployAccount = "$low-deploy"; vault = "$low-kv"; witness = (($low -replace '[^a-z0-9]', '') + 'witness') }
    $name = "$($made[$Kind])"
    if (-not $Cluster -or (& $script:ParameterRules[$Kind] -Value $name -Bag @{ Now = @{} } -Index 0).Doubt) { return '' }
    return $name
}

# When the cluster gets another name than the earlier answers give it, the names that the wizard made from the earlier
# name are not proposed again: the OU, the account, the vault and the witness of that name may belong to a cluster that
# runs (seen on a real run: the OU of the old cluster was proposed for the new one). They are made from the new name
# instead. A name that was typed otherwise stays proposed.
function Clear-ParametersMadeNames {
    param($Bag)
    $now = "$($Bag.Now['cluster.name'])"
    foreach ($from in @($Bag.Earlier, $Bag.Saved)) {
        $old = "$($from['cluster.name'])"
        if (-not $old -or $old -eq $now) { continue }
        $made = @{ 'cluster.unit' = $old }
        foreach ($kind in 'deployAccount', 'vault', 'witness') { $made["cluster.$kind"] = Get-ParametersNameProposal -Cluster $old -Kind $kind }
        foreach ($key in @($made.Keys | Where-Object { "$($from[$_])" -and "$($from[$_])" -eq "$($made[$_])" })) { $from.Remove($key) }
    }
}
