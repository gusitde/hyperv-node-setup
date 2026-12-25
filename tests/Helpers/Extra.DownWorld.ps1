# The world around the list of step 17: what Azure, the directory and DNS answer about the old cluster AZL-OLD (AZL-N1 to AZL-N3) and the
# new cluster AZL-NEW (AZN-01 to AZN-03). It stands in for the commands of Microsoft, so the functions of the wizard that read run as they
# are. No test asks a real Azure, a real directory or a real DNS server. Fictional names only. ASCII only.

$global:HVDownSub = '/subscriptions/11111111-1111-1111-1111-111111111111'
$global:HVDownLab = '/subscriptions/33333333-3333-3333-3333-333333333333'
$global:HVDownOld = "$global:HVDownSub/resourceGroups/rg-azl-old"
$global:HVDownNew = "$global:HVDownSub/resourceGroups/rg-azl-new"
$global:HVDownId = 'cccccccc-0000-0000-0000-00000000001d'

# The world afresh. Things: everything in Azure, each with its exact id. Names: what a list below a thing holds, by its path. Fail: what a
# read of a path answers instead, a number (the answer of Azure) or a text (an error). Rights: what the account may do in a subscription.
# Page: how many entries Azure puts on one page of a list. Reads: every path that was read. Accounts: the computers in the directory. Dns:
# the addresses of each name. Objects: the objects of the witness container of a storage account. Apps: the applications in Entra ID.
function global:Set-HVDownWorld {
    Set-HVPlanFile -Servers 3
    $where = [ordered]@{ tenantId = 'aaaaaaaa-0000-0000-0000-000000000001'; subscriptionId = ($global:HVDownSub -split '/')[-1]; resourceGroup = 'rg-azl-new'
        subscriptionName = 'Production'; region = 'eastus'; regionText = 'East US' }
    Save-ChapterTwoParameters -Sections ([ordered]@{ azure = $where; formed = [ordered]@{ cluster = 'AZL-NEW'; at = '2026-12-22 09:00 UTC' } })
    $global:HVDown = @{ Things = [ordered]@{}; Names = @{}; Fail = @{}; Rights = @{}; Page = 0; Reads = [System.Collections.Generic.List[string]]::new()
        Accounts = @(); Dns = [ordered]@{}; DnsFails = ''; Zone = 'corp.example'; DirectoryFails = ''; Objects = @{}; ObjectsFail = ''; Apps = @() }
    $global:HVWho.Account = 'helper@partner.example'
    $global:HVWho.Chosen = ($global:HVDownSub -split '/')[-1]
    Add-HVDownNew
    Add-HVDownOld
}

# One thing in Azure. $With: what its record says on top of the id, the name and the type.
function global:Add-HVDownThing {
    param([string]$Id, [hashtable]$With = @{})
    $parts = @($Id -split '/providers/')
    $kind = @($parts[-1] -split '/')
    $type = @($kind[0]) + @(for ($i = 1; $i -lt $kind.Count; $i += 2) { $kind[$i] })
    if ($parts.Count -eq 1) { $type = @('Microsoft.Resources/subscriptions/resourceGroups') }
    $thing = [ordered]@{ id = $Id; name = ($Id -split '/')[-1]; type = ($type -join '/'); properties = @{} }
    foreach ($key in $With.Keys) { $thing[$key] = $With[$key] }
    $global:HVDown.Things[$Id] = $thing
}

# The id of a machine, a cluster, a vault or a storage account in a resource group.
function global:Get-HVDownIdOf {
    param([string]$Group, [string]$Kind, [string]$Name)
    $types = @{ machine = 'Microsoft.HybridCompute/machines'; cluster = 'Microsoft.AzureStackHCI/clusters'; vault = 'Microsoft.KeyVault/vaults'
        witness = 'Microsoft.Storage/storageAccounts' }
    return "$Group/providers/$($types[$Kind])/$Name"
}

# A cluster that was deployed from Azure, with the settings that name its vault, its witness and its servers.
function global:Add-HVDownCluster {
    param([string]$Group, [string]$Name, [string]$Vault = '', [string]$Witness = '', [string[]]$Machines = @(), [string[]]$Secrets = @(), [string]$App = '')
    $id = Get-HVDownIdOf -Group $Group -Kind 'cluster' -Name $Name
    Add-HVDownThing -Id $id -With @{ properties = @{ aadClientId = $App } }
    if (-not $Vault) { return }
    $list = @($Secrets | ForEach-Object { @{ secretName = $_; eceSecretName = $_; secretLocation = "https://$Vault.vault.azure.net/secrets/$_" } })
    $data = @{ secretsLocation = "https://$Vault.vault.azure.net/"; secrets = $list
        cluster = @{ name = $Name; cloudAccountName = $Witness; witnessType = 'Cloud' } }
    $plan = @{ version = '10.0.0.0'; scaleUnits = @(@{ deploymentData = $data }) }
    $all = @{ arcNodeResourceIds = @($Machines); deploymentMode = 'Deploy'; deploymentConfiguration = $plan }
    Add-HVDownThing -Id "$id/deploymentSettings/default" -With @{ properties = $all }
}

# The new cluster: its group, its record with its settings, its first machine, its vault, and its accounts and names.
function global:Add-HVDownNew {
    Add-HVDownThing -Id $global:HVDownNew
    $machine = Get-HVDownIdOf -Group $global:HVDownNew -Kind 'machine' -Name 'AZN-01'
    Add-HVDownThing -Id $machine -With @{ properties = @{ status = 'Connected' }; identity = @{ principalId = 'eeeeeeee-0000-0000-0000-000000000011' } }
    Add-HVDownThing -Id (Get-HVDownIdOf -Group $global:HVDownNew -Kind 'vault' -Name 'azl-new-kv')
    Add-HVDownCluster -Group $global:HVDownNew -Name 'AZL-NEW' -Vault 'azl-new-kv' -Machines @($machine) -Secrets @('AZL-NEW-LocalAdminCredential')
    foreach ($name in 'AZL-NEW', 'AZN-01') { Add-HVDownAccount -Name $name -Place 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example' }
    $global:HVDown.Dns['AZL-NEW.corp.example'] = @('10.10.50.60')
    $global:HVDown.Dns['AZN-01.corp.example'] = @('10.10.50.11')
}

# The old cluster: its group with its record, three machines and the storage account of its witness, and its accounts and names.
function global:Add-HVDownOld {
    Add-HVDownThing -Id $global:HVDownOld
    Add-HVDownCluster -Group $global:HVDownOld -Name 'AZL-OLD' -App 'dddddddd-0000-0000-0000-0000000000a1'
    $account = Get-HVDownIdOf -Group $global:HVDownOld -Kind 'witness' -Name 'azloldwitness'
    Add-HVDownThing -Id $account
    $global:HVDown.Names["$account/blobServices/default/containers"] = @('msft-cloud-witness')
    $global:HVDown.Objects['azloldwitness'] = @($global:HVDownId)
    foreach ($n in 1..3) {
        # the first server was installed anew for the new cluster: its old record in Azure has no sign of life any more
        $says = @{ status = $(if ($n -eq 1) { 'Disconnected' } else { 'Connected' }); detectedProperties = @{ serialNumber = "ABC123$n" } }
        Add-HVDownThing -Id (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name "AZL-N$n") -With @{ properties = $says
            identity = @{ principalId = "eeeeeeee-0000-0000-0000-0000000000a$n" } }
        Add-HVDownAccount -Name "AZL-N$n"
        $global:HVDown.Dns["AZL-N$n.corp.example"] = @("10.10.50.2$n")
    }
    Add-HVDownAccount -Name 'AZL-OLD'
    $global:HVDown.Dns['AZL-OLD.corp.example'] = @('10.10.50.30')
}

# A computer account in the directory. Its SID follows from its number in the list, and stays the same for a whole test.
function global:Add-HVDownAccount {
    param([string]$Name, [string]$Place = 'OU=Clusters,DC=corp,DC=example', [string]$Sid = '')
    if (-not $Sid) { $Sid = "S-1-5-21-1-2-3-$(3000 + $global:HVDown.Accounts.Count)" }
    $global:HVDown.Accounts += @{ Name = $Name; Place = "CN=$Name,$Place"; Sid = $Sid }
}

# What Azure answers to a read: @{ StatusCode; Content }.
function global:Get-HVDownAnswer {
    param([string]$Path)
    $bare, $query = $Path -split '\?', 2
    $global:HVDown.Reads.Add($bare)
    $fail = $global:HVDown.Fail[$bare]
    if ($fail -is [int]) { return @{ StatusCode = $fail; Content = '{"error":{"code":"AuthorizationFailed"}}' } }
    if ($fail) { throw "$fail" }
    $list = Get-HVDownList -Path $bare -Query ([uri]::UnescapeDataString("$query"))
    if ($list) { return @{ StatusCode = 200; Content = (Get-HVDownPage -Path $bare -Query "$query" -All @($list.All)) } }
    $thing = $global:HVDown.Things[$bare]
    if (@($global:HVWho.Subscriptions | Where-Object { "/subscriptions/$($_.Id)" -eq $bare }).Count -gt 0) { $thing = @{ id = $bare } }
    if (-not $thing) { return @{ StatusCode = 404; Content = '{"error":{"code":"ResourceNotFound"}}' } }
    return @{ StatusCode = 200; Content = (ConvertTo-Json -InputObject $thing -Depth 14) }
}

# One page of a list, with the address of the next page when there is more.
function global:Get-HVDownPage {
    param([string]$Path, [string]$Query, [object[]]$All)
    $size = [int]$global:HVDown.Page
    if ($size -eq 0) { return (ConvertTo-Json -InputObject @{ value = @($All) } -Depth 14) }
    $from = [int][regex]::Match($Query, 'skiptoken=(\d+)').Groups[1].Value
    $page = @{ value = @($All | Select-Object -Skip $from -First $size) }
    $rest = $Query -replace '&\$skiptoken=\d+', ''
    if ($All.Count -gt $from + $size) { $page.nextLink = "https://management.example$Path`?$rest&`$skiptoken=$($from + $size)" }
    return (ConvertTo-Json -InputObject $page -Depth 14)
}

# The locks that Azure lists for a place: those at it and below it, and those of a place above it, which hold there too.
function global:Get-HVDownLocks {
    param([string]$At)
    foreach ($lock in @($global:HVDown.Things.Values | Where-Object { $_.type -like '*/locks' })) {
        $of = ($lock.id -split '/providers/Microsoft.Authorization/')[0]
        if ($lock.id -like "$At/*" -or $At -eq $of -or $At -like "$of/*") { $lock }
    }
}

# What a path holds when it is a list of Azure, as @{ All }; nothing when it is one thing.
function global:Get-HVDownList {
    param([string]$Path, [string]$Query)
    $all = @($global:HVDown.Things.Values)
    if ($global:HVDown.Names.ContainsKey($Path)) { return @{ All = @($global:HVDown.Names[$Path] | ForEach-Object { @{ name = $_ } }) } }
    if ($Path -match '/providers/Microsoft\.Authorization/permissions\z') {
        $may = @('*/read')
        $sub = ($Path -split '/')[2]
        if ($global:HVDown.Rights.ContainsKey($sub)) { $may = @($global:HVDown.Rights[$sub]) }
        return @{ All = @(@{ actions = $may; notActions = @(); dataActions = @(); notDataActions = @() }) }
    }
    if ($Path -match '\A(/subscriptions/[^/]+)/resources\z') {
        $type = [regex]::Match($Query, "resourceType eq '([^']+)'").Groups[1].Value
        if ($type) { return @{ All = @($all | Where-Object { $_.id -like "$($Matches[1])/*" -and $_.type -eq $type }) } }
    }
    if ($Path -match '\A(/subscriptions/[^/]+(/resourceGroups/[^/]+)?)/resources\z') {
        $in = $Matches[1]
        $not = '/(deploymentSettings|arcSettings)/|/providers/.*/providers/'
        return @{ All = @($all | Where-Object { $_.id -like "$in/*" -and $_.id -like '*/providers/*' -and $_.id -notmatch $not }) }
    }
    if ($Path -match '\A(.+)/providers/Microsoft\.Authorization/locks\z') { return @{ All = @(Get-HVDownLocks -At $Matches[1]) } }
    if ($Path -match '\A(.+)/providers/Microsoft\.Authorization/roleAssignments\z') {
        $who = [regex]::Match($Query, "principalId eq '([^']+)'").Groups[1].Value
        return @{ All = @($all | Where-Object { $_.type -like '*/roleAssignments' -and $_.properties.principalId -eq $who }) }
    }
    if ($Path -match '/dataCollectionRuleAssociations\z') { return @{ All = @($all | Where-Object { $_.id -like "$Path/*" }) } }
    if ($Path -match '/(secrets|keys|containers|shares|queues|tables)\z') { return @{ All = @() } }
}

# The mocks: the commands of Microsoft answer from the world.
function global:Install-HVDownMocks {
    Mock Invoke-AzRestMethod { if ($Method -ne 'GET') { throw "test guard: a $Method request to $Path" }; [pscustomobject](Get-HVDownAnswer -Path $Path) }
    Mock Get-ADDomain { @{ DNSRoot = 'corp.example'; NetBIOSName = 'CORP' } }
    Mock Get-ADComputer {
        if ($global:HVDown.DirectoryFails) { throw "$($global:HVDown.DirectoryFails)" }
        $asked = [regex]::Match("$Filter", "\A(\w+) -eq '([^']*)'\z")
        $by = $asked.Groups[1].Value; $what = $asked.Groups[2].Value
        $all = $global:HVDown.Accounts
        if ($by -eq 'SID') { $found = @($all | Where-Object { $_.Sid -eq $what -and -not $_.Hidden }) }
        else { $found = @($all | Where-Object { $_.Name -eq $what.TrimEnd('$') -and -not $_.Hidden }) }
        $found | ForEach-Object { [pscustomobject]@{ Name = $_.Name; DistinguishedName = $_.Place; SID = $_.Sid } }
    }
    Mock Get-ChapterTwoNameSid {
        $short = (("$Name" -split '\\')[-1]).TrimEnd('$')
        if ($short -eq 'krbtgt') { return 'S-1-5-21-1-2-3-502' }
        return "$(@($global:HVDown.Accounts | Where-Object { $_.Name -eq $short })[0].Sid)"
    }
    Mock Resolve-DnsName {
        if ($global:HVDown.DnsFails) { throw "$($global:HVDown.DnsFails)" }
        if ($Type -eq 'SOA') { return [pscustomobject]@{ Name = $global:HVDown.Zone; PrimaryServer = 'dc-01.corp.example'; Section = 'Answer' } }
        $found = @($global:HVDown.Dns["$Name"] | Where-Object { $_ })
        if ($found.Count -eq 0) { throw (New-Object System.ComponentModel.Win32Exception 9003) }
        $found | ForEach-Object { [pscustomobject]@{ Name = $Name; IPAddress = $_; Section = 'Answer'; Type = 'A' } }
    }
    Install-HVDownToolMocks
}

# The commands of Microsoft's modules for storage and Entra ID. They exist here so that no test can run the real ones.
function global:New-AzStorageContext { [CmdletBinding()] param([string]$StorageAccountName, [switch]$UseConnectedAccount) }
function global:Get-AzStorageBlob { [CmdletBinding()] param([string]$Container, $Context) }
function global:Get-AzADApplication { [CmdletBinding()] param([string]$ApplicationId, [int]$First) }
function global:Install-HVDownToolMocks {
    Mock New-AzStorageContext { @{ Account = $StorageAccountName; Signed = [bool]$UseConnectedAccount } }
    Mock Get-AzStorageBlob {
        if ($global:HVDown.ObjectsFail) { throw "$($global:HVDown.ObjectsFail)" }
        @($global:HVDown.Objects[$Context.Account] | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ Name = $_ } })
    }
    Mock Get-AzADApplication {
        $all = @($global:HVDown.Apps | ForEach-Object { [pscustomobject]@{ AppId = $_.Id; DisplayName = $_.Name } })
        if ($ApplicationId) { return @($all | Where-Object { $_.AppId -eq $ApplicationId }) }
        return @($all | Select-Object -First 1)
    }
}

# The servers that answer a session, with the cluster that each is a server of, and what the new cluster says of itself. A server that is not
# in Live cannot be reached. No test runs a script on a real server.
function global:Install-HVDownLiveMocks {
    $global:HVDown.Live = @{ 'AZN-01' = 'AZL-NEW'; 'AZL-N2' = 'AZL-OLD'; 'AZL-N3' = 'AZL-OLD' }
    $global:HVDown.More = @{ Witness = ''; Address = '10.10.50.60'; TimeType = 'NT5DS'; TimeList = '' }
    Mock Invoke-ChapterTwoOnServer { throw "test guard: a test tried to reach the server $Server" }
    Mock Get-ChapterTwoClusterOf { "$($global:HVDown.Live[$Server])" }
    Mock Get-ChapterTwoClusterBase {
        if ($global:HVDown.Live[$Node] -ne 'AZL-NEW') { throw "Connecting to remote server $Node failed: WinRM cannot complete the operation." }
        @{ Name = 'AZL-NEW'; Domain = 'corp.example'; Nodes = @(@{ Name = 'AZN-01'; State = 'Up'; Serial = 'ABC1231' }) }
    }
    Mock Get-CatchUpMore { $global:HVDown.More }
}
