# What the list of step 17 reads of Azure, for task 17.3 and for every task that reads the list again: a list that Azure hands out in pages, the
# subscriptions that your account sees, and every cluster in them with what its settings name. A vault or a storage account can serve several
# clusters, and only their settings say so. Every request here is a GET. What could not be read is said, and never counts as empty.

# The version of Azure's interface for each kind of entry of the list, and for the instance of a VM (which names the cluster of the VM).
$script:DownListVersions = @{ machine = '2024-07-10'; cluster = '2024-04-01'; lock = '2016-09-01'; vault = '2023-07-01'; witness = '2023-05-01'
    group = '2021-04-01'; role = '2022-04-01'; monitor = '2022-06-01'; vm = '2024-07-10'; bridge = '2022-10-27'; location = '2021-08-15'
    instance = '2024-01-01' }

# The path of a thing of that kind in Azure, or of something below it ($More), with the version of the interface.
function Get-DownListPath {
    param([string]$Kind, [string]$Id, [string]$More = '')
    return "$Id$($More)?api-version=$($script:DownListVersions[$Kind])"
}

# One part of an exact id of Azure: what stands behind the word $After (subscriptions, resourceGroups, machines), or ''.
function Get-DownListIdPart {
    param([string]$Id, [string]$After)
    $parts = @($Id -split '/')
    for ($i = 0; $i -lt $parts.Count - 1; $i++) { if ($parts[$i] -eq $After) { return $parts[$i + 1] } }
    return ''
}

# True when an id of Azure is that of a thing, or of something below it (a lock on it, an extension of it).
function Test-DownListBelow {
    param([string]$Id, [string]$Of)
    if (-not $Id -or -not $Of) { return $false }
    return ($Id -eq $Of -or $Id.StartsWith("$Of/", [System.StringComparison]::OrdinalIgnoreCase))
}

# Everything that a list of Azure holds. Azure hands out a long list in pages, and each page names the next one. Throws when a page cannot
# be read, when an answer is no list, and after 200 pages: a list that was read halfway is no list.
function Get-DownListAll {
    param([string]$Path)
    $next = $Path
    $all = @()
    foreach ($page in 1..200) {
        $read = Get-ChapterTwoAzureJson -Path $next
        $what = (($next -split '\?')[0] -split '/')[-1]
        if (-not $read -or -not $read.PSObject.Properties['value']) { throw "Azure gave no list for a read of $what (page $page)" }
        $all += @($read.value | Where-Object { $_ })
        if (-not "$($read.nextLink)") { return $all }
        $next = ([Uri]"$($read.nextLink)").PathAndQuery
    }
    throw "Azure did not end its list of $what after 200 pages"
}

# Every resource of one type in a subscription, each with its id, name and kind, as Azure lists them.
function Get-DownListOfType {
    param([string]$Subscription, [string]$Type)
    $filter = [uri]::EscapeDataString("resourceType eq '$Type'")
    return @(Get-DownListAll -Path "/subscriptions/$Subscription/resources?api-version=2021-04-01&`$filter=$filter")
}

# The subscriptions that the account of this window can see, each @{ Id; Name; Why }. Why: that it is not seen as a whole, or ''. Azure leaves
# out of a list, without a word, what an account may not read: a list of a subscription is whole only when the account may read all of it.
function Get-DownListSubscriptions {
    foreach ($one in @(Get-AzSubscription -ErrorAction Stop | Where-Object { $_ -and "$($_.State)" -ne 'Deleted' } | Sort-Object Name)) {
        $sub = @{ Id = "$($one.Id)"; Name = "$($one.Name)"; Why = '' }
        try {
            $sets = @(Get-GiveOwnSets -Scope "/subscriptions/$($sub.Id)" | Where-Object { $_ })
            $all = @($sets | Where-Object { Test-ChapterTwoSetAllows -Set $_ -Pattern '*/read' }).Count
            if ($all -eq 0) { $sub.Why = 'your account may read only a part of it' }
        }
        catch { $sub.Why = Get-GuardProblem -Problem $_ }
        $sub
    }
}

# The name of the vault in the address of a vault or of a secret in it (https://azl-old-kv.vault.azure.net/secrets/one), or ''.
function Get-DownListVaultName {
    param([string]$Address)
    return [regex]::Match($Address, '\A\s*https?://([^./:]+)\.', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase).Groups[1].Value
}

# What the settings of a deployment name: @{ Vaults; Secrets; Witness }, each a list of names. $Parts: the deployment data of the settings.
function Get-DownListSettings {
    param([object[]]$Parts)
    $secrets = @($Parts | ForEach-Object { $_.secrets } | Where-Object { $_ })
    $places = @($Parts | ForEach-Object { "$($_.secretsLocation)" }) + @($secrets | ForEach-Object { "$($_.secretLocation)" })
    $names = @($secrets | ForEach-Object { "$($_.secretName)" })
    $names += @($places | ForEach-Object { [regex]::Match($_, '/secrets/([^/?]+)').Groups[1].Value })
    return @{ Vaults = @($places | ForEach-Object { Get-DownListVaultName -Address $_ } | Where-Object { $_ } | Select-Object -Unique)
        Secrets = @($names | Where-Object { $_ } | Select-Object -Unique)
        Witness = @($Parts | ForEach-Object { "$($_.cluster.cloudAccountName)" } | Where-Object { $_ } | Select-Object -Unique) }
}

# One cluster as Azure knows it: @{ Id; Name; Group; Settings; Vaults; Secrets; Witness; Machines; Why }. Settings: Azure holds the settings of
# its deployment, and the four after it are what they name (Machines: the ids of its servers). A cluster of the older kind has no
# such settings, and no vault. Why: its settings could not be read, or do not name what they must, or ''.
function Get-DownListCluster {
    param([string]$Id)
    $one = @{ Id = $Id; Name = ($Id -split '/')[-1]; Group = (Get-DownListIdPart -Id $Id -After 'resourceGroups'); Settings = $false
        Vaults = @(); Secrets = @(); Witness = @(); Machines = @(); Why = '' }
    try {
        $path = "$Id/deploymentSettings/default?api-version=$script:FormApi"
        if (-not (Test-ChapterTwoAzureThere -Path $path)) { return $one }
        $all = (Get-ChapterTwoAzureJson -Path $path).properties
        $one.Settings = $true
        $one.Machines = @($all.arcNodeResourceIds | Where-Object { $_ } | ForEach-Object { "$_" })
        $said = Get-DownListSettings -Parts @($all.deploymentConfiguration.scaleUnits | ForEach-Object { $_.deploymentData } | Where-Object { $_ })
        foreach ($key in @($said.Keys)) { $one[$key] = $said[$key] }
        if ($one.Vaults.Count -eq 0) { $one.Why = 'they name no vault' }
    }
    catch { $one.Why = Get-GuardProblem -Problem $_ }
    return $one
}

# What the record of a cluster in Azure names: @{ Tenant; Apps; Servers }. Apps: the applications with which the cluster signs in to Azure, by
# their ids. Servers: the id of the machine in Azure of each of its servers, by the name of the server. Throws when it cannot be read.
function Get-DownListParts {
    param([string]$Id)
    $record = (Get-ChapterTwoAzureJson -Path (Get-DownListPath -Kind 'cluster' -Id $Id)).properties
    $apps = @("$($record.aadClientId)")
    $servers = @{}
    $path = Get-DownListPath -Kind 'cluster' -Id $Id -More '/arcSettings/default'
    if (Test-ChapterTwoAzureThere -Path $path) {
        $arc = (Get-ChapterTwoAzureJson -Path $path).properties
        $apps += "$($arc.arcApplicationClientId)"
        foreach ($node in @($arc.perNodeDetails | Where-Object { "$($_.name)" -and "$($_.arcInstance)" })) {
            $servers[("$($node.name)" -split '\.')[0]] = "$($node.arcInstance)"
        }
    }
    return @{ Tenant = "$($record.aadTenantId)"; Apps = @($apps | Where-Object { $_ } | Select-Object -Unique); Servers = $servers }
}

# Every resource of one type with one of these names, in every subscription of $World (Get-DownListWorld): @{ Ids; Unread }. Unread: a sentence for
# each subscription that was not read as a whole, for the thing can lie there.
function Find-DownListByName {
    param($World, [string]$Type, [string[]]$Names)
    $found = @{ Ids = @(); Unread = @() }
    foreach ($sub in @($World.Subscriptions)) {
        $why = "$($sub.Why)"
        try {
            $all = @(Get-DownListOfType -Subscription $sub.Id -Type $Type | Where-Object { $Names -contains "$($_.name)" })
            $found.Ids += @($all | ForEach-Object { "$($_.id)" })
        }
        catch { $why = Get-GuardProblem -Problem $_ }
        if ($why) { $found.Unread += "the subscription $($sub.Name) was not read as a whole ($why)" }
    }
    return $found
}

# Everybody who can use a thing that several clusters share, read now: @{ Looked; Subscriptions; Clusters; Unread }. Looked: in how many
# subscriptions every cluster was read. Unread: a sentence for each subscription and each cluster that was not read as a whole; what
# showed of them counts all the same. Throws when the account sees no subscription at all.
function Get-DownListWorld {
    $world = @{ Looked = 0; Subscriptions = @(Get-DownListSubscriptions); Clusters = @(); Unread = @() }
    if ($world.Subscriptions.Count -eq 0) { throw 'your account sees no subscription in Azure' }
    foreach ($sub in $world.Subscriptions) {
        try {
            $ids = @(Get-DownListOfType -Subscription $sub.Id -Type 'Microsoft.AzureStackHCI/clusters' | ForEach-Object { "$($_.id)" })
            $world.Clusters += @($ids | ForEach-Object { Get-DownListCluster -Id $_ })
        }
        catch { if (-not $sub.Why) { $sub.Why = Get-GuardProblem -Problem $_ } }
        if ($sub.Why) { $world.Unread += "the subscription $($sub.Name) was not read as a whole ($($sub.Why))" } else { $world.Looked++ }
    }
    foreach ($one in @($world.Clusters | Where-Object { $_.Why })) {
        $world.Unread += "the settings of the cluster $($one.Name) (resource group $($one.Group)) were not read ($($one.Why))"
    }
    return $world
}
