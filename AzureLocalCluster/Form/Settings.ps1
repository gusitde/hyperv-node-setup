# The deployment settings of the new cluster as Azure takes them, built from the parameters file and from the
# ports that task 15.3 asked: the shape of Microsoft's own template for a deployment. This part builds and shows;
# it asks nothing and sends nothing. No password is in the settings: they name the secrets of the vault, and Azure
# Local reads those itself. A cluster is formed from one server or from two. From one it has no witness; from two its
# witness is a storage account in Azure, and its storage traffic goes through switches, on two networks of its own.
# Further servers join it in step 16.

# What every deployment sets the same way: the protections of the system, as Microsoft proposes them.
$script:FormSecurity = [ordered]@{ hvciProtection = $true; drtmProtection = $true; driftControlEnforced = $true; credentialGuardEnforced = $true
    smbSigningEnforced = $true; smbClusterEncryption = $false; sideChannelMitigationEnforced = $true; bitlockerBootVolume = $true
    bitlockerDataVolumes = $true; wdacEnforced = $true }

# The mask of a network of that size, as four numbers (24 gives 255.255.255.0).
function ConvertTo-FormMask {
    param([int]$Prefix)
    $bits = ('1' * [math]::Max(0, [math]::Min(32, $Prefix))).PadRight(32, '0')
    return (@(0, 8, 16, 24 | ForEach-Object { [Convert]::ToInt32($bits.Substring($_, 8), 2) }) -join '.')
}

# The prefix that Azure Local puts in front of names it makes: the letters and digits of the cluster's name, in
# small letters, eight at most.
function Get-FormNamingPrefix {
    param([string]$Cluster)
    $plain = ("$Cluster" -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
    if (-not $plain) { return 'hci' }
    return $plain.Substring(0, [math]::Min(8, $plain.Length))
}

# What the settings take from the parameters file: @{ Domain; UnitPath; Gateway; Mask; Dns; First; Last; Vlans;
# Start; Switches; Prefix; Location; Ports; VaultUri }. Ports: @{ Management; Storage }, the answers of an earlier run
# of task 15.3 (empty lists when there is none). Location: the name of the cluster's place in Azure for its VMs.
# VaultUri is read from Azure by the task. Vlans: the two of the file. One server at the start takes the two that
# Azure Local proposes when the file has none; two servers never do: their switches carry the VLANs of the file alone,
# and another cluster on the same switches may use the proposed ones.
function Get-FormDeployPlan {
    $file = Read-ChapterTwoParameters
    $w = $file.network
    $text = { param($list) @($list | Where-Object { "$_" } | ForEach-Object { "$_" }) }
    $plan = @{ Domain = "$($file.cluster.domain)"; UnitPath = "$($file.cluster.unitPath)"; Gateway = "$($w.gateway)"; Mask = ''
        Dns = @(& $text $w.dnsServers); First = "$($w.servicesFirst)"; Last = "$($w.servicesLast)"; Vlans = @(& $text $w.storageVlans)
        Start = [int]$file.cluster.serversAtStart; Switches = [bool]$w.storageThroughSwitches
        Prefix = (Get-FormNamingPrefix -Cluster "$($file.cluster.name)")
        Location = "$($file.cluster.name)-cl".ToLowerInvariant(); Ports = @{ Management = @(); Storage = @() }; VaultUri = '' }
    if ("$($w.prefixLength)") { $plan.Mask = ConvertTo-FormMask -Prefix ([int]$w.prefixLength) }
    if ($plan.Vlans.Count -lt 2 -and $plan.Start -lt 2) { $plan.Vlans = @('711', '712') }
    $kept = $file.deployment
    if ($kept) { $plan.Ports = @{ Management = @(& $text $kept.managementPorts); Storage = @(& $text $kept.storagePorts) } }
    return $plan
}

# What the parameters file does not hold yet of what the settings need, in words; empty when all of it is there.
function Get-FormPlanGaps {
    param($Plan)
    $range = ''
    if ($Plan.First -and $Plan.Last) { $range = 'there' }
    $need = [ordered]@{ 'the domain' = $Plan.Domain; 'the unit' = $Plan.UnitPath; 'the gateway' = $Plan.Gateway
        'the size of the network' = $Plan.Mask; 'the DNS servers' = (@($Plan.Dns) -join ','); 'the addresses of the services' = $range }
    $lanes = @($Plan.Vlans | Where-Object { [int]$_ -gt 0 } | Sort-Object -Unique).Count
    if ([int]$Plan.Start -ge 2) { $need['two VLANs for storage'] = $(if ($lanes -eq 2) { 'there' } else { '' }) }
    return @($need.Keys | Where-Object { -not "$($need[$_])" })
}

# The addresses for the cluster's own services, each one from the first to the last.
function Get-FormServiceAddresses {
    param($Plan)
    $first = ConvertTo-ParametersNumber -Address "$($Plan.First)"
    $last = ConvertTo-ParametersNumber -Address "$($Plan.Last)"
    $all = @()
    for ($number = $first; $number -le $last -and $all.Count -lt 64; $number++) { $all += (ConvertTo-ParametersAddress -Number $number) }
    return $all
}

# One group of ports with the traffic it carries, as Azure takes it. The ports for management and the VMs carry no
# storage traffic, so their fast storage protocol is switched off; the ports for storage keep what Azure sets.
function New-FormIntent {
    param([string]$Name, [string[]]$Traffic, [string[]]$Ports, [bool]$Storage)
    $adapter = [ordered]@{ jumboPacket = '1514'; networkDirect = 'Disabled'; networkDirectTechnology = '' }
    if ($Storage) { $adapter = [ordered]@{ jumboPacket = '1514'; networkDirect = 'Enabled'; networkDirectTechnology = 'RoCEv2' } }
    return [ordered]@{ name = $Name; trafficType = @($Traffic); adapter = @($Ports); overrideVirtualSwitchConfiguration = $false
        virtualSwitchConfigurationOverrides = [ordered]@{ enableIov = ''; loadBalancingAlgorithm = '' }; overrideQosPolicy = $false
        qosPolicyOverrides = [ordered]@{ priorityValue8021Action_Cluster = '7'; priorityValue8021Action_SMB = '3'; bandwidthPercentage_SMB = '50' }
        overrideAdapterProperty = (-not $Storage); adapterPropertyOverrides = $adapter }
}

# The network of the servers: the ports for management and the VMs and, when ports for storage were named, those
# with their two networks. Storage ports go through switches: a cluster that may grow cannot be cabled directly.
function New-FormHostNetwork {
    param($Plan)
    $intents = @(New-FormIntent -Name 'Compute_Management' -Traffic 'Management', 'Compute' -Ports @($Plan.Ports.Management) -Storage $false)
    $networks = @()
    foreach ($port in @($Plan.Ports.Storage)) {
        $order = $networks.Count + 1
        $networks += [ordered]@{ name = "StorageNetwork$order"; networkAdapterName = "$port"; vlanId = "$(@($Plan.Vlans)[$order - 1])" }
    }
    if ($networks.Count -gt 0) { $intents += New-FormIntent -Name 'Storage' -Traffic 'Storage' -Ports @($Plan.Ports.Storage) -Storage $true }
    return [ordered]@{ intents = @($intents); storageNetworks = @($networks); storageConnectivitySwitchless = $false; enableStorageAutoIp = $true }
}

# The names that Azure Local knows the secrets of a deployment by.
$script:FormSecretKinds = @{ Local = 'LocalAdminCredential'; Deploy = 'AzureStackLCMUserCredential'; Witness = 'WitnessStorageKey' }

# The secrets as the settings name them: the name in the vault, the name that Azure Local knows, the place.
function Get-FormSecretList {
    param($Place, $Plan)
    $names = Get-FormSecretNames -Place $Place
    $at = "$("$($Plan.VaultUri)".TrimEnd('/'))/secrets"
    return @($names.Keys | ForEach-Object {
            [ordered]@{ secretName = $names[$_]; eceSecretName = $script:FormSecretKinds[$_]; secretLocation = "$at/$($names[$_])" } })
}

# The cluster and its witness as the settings name them: a storage account for two servers, nothing for one.
function New-FormClusterData {
    param($Place)
    $cluster = [ordered]@{ name = "$($Place.Cluster)"; witnessType = ''; witnessPath = ''; cloudAccountName = ''; azureServiceEndpoint = '' }
    if (-not "$($Place.Witness)") { return $cluster }
    $cluster.witnessType = 'Cloud'
    $cluster.cloudAccountName = "$($Place.Witness)"
    $cluster.azureServiceEndpoint = 'core.windows.net'
    return $cluster
}

# The data of the deployment, in the order of Microsoft's template. Storage: Azure makes the pool and the volumes
# itself (Express). Diagnostic data stays in the EU for a region in Europe.
function New-FormDeploymentData {
    param($Place, $Plan)
    $watch = [ordered]@{ streamingDataClient = $true; euLocation = ("$($Place.Region)" -match 'europe'); episodicDataUpload = $true }
    $cluster = New-FormClusterData -Place $Place
    $pool = @([ordered]@{ startingAddress = "$($Plan.First)"; endingAddress = "$($Plan.Last)" })
    $network = [ordered]@{ subnetMask = "$($Plan.Mask)"; gateway = "$($Plan.Gateway)"; ipPools = $pool; dnsServers = @($Plan.Dns); useDhcp = $false }
    $nodes = @($Place.Servers | ForEach-Object { [ordered]@{ name = "$($_.name)"; ipv4Address = "$($_.address)" } })
    return [ordered]@{ securitySettings = $script:FormSecurity; observability = $watch; cluster = $cluster
        storage = [ordered]@{ configurationMode = 'Express' }; namingPrefix = "$($Plan.Prefix)"; domainFqdn = "$($Plan.Domain)"
        infrastructureNetwork = @($network); physicalNodes = $nodes; hostNetwork = (New-FormHostNetwork -Plan $Plan)
        adouPath = "$($Plan.UnitPath)"; secrets = @(Get-FormSecretList -Place $Place -Plan $Plan)
        optionalServices = [ordered]@{ customLocation = "$($Plan.Location)" } }
}

# The settings as the text that is sent to Azure. $Machines: the ids of the registered servers in Azure. $Mode:
# Validate (Azure checks the plan on the servers) or Deploy (Azure forms the cluster).
function New-FormSettingsBody {
    param($Place, $Plan, [string[]]$Machines, [string]$Mode)
    $unit = [ordered]@{ deploymentData = (New-FormDeploymentData -Place $Place -Plan $Plan) }
    $properties = [ordered]@{ arcNodeResourceIds = @($Machines); deploymentMode = $Mode
        deploymentConfiguration = [ordered]@{ version = '10.0.0.0'; scaleUnits = @($unit) } }
    return ([ordered]@{ properties = $properties } | ConvertTo-Json -Depth 14 -Compress)
}

# The keys of the settings that a deployment is asked with: the ones of Microsoft's template, which the function
# above writes. Azure adds keys of its own to the settings that it holds (what it found of the hardware, its own
# packages, the partner's extension): those are Azure's, and they are not sent back.
$script:FormDataKeys = @('securitySettings', 'observability', 'cluster', 'storage', 'namingPrefix', 'domainFqdn', 'infrastructureNetwork',
    'physicalNodes', 'hostNetwork', 'adouPath', 'secrets', 'optionalServices')
$script:FormClusterKeys = @('name', 'witnessType', 'witnessPath', 'cloudAccountName', 'azureServiceEndpoint')
$script:FormLaneKeys = @('name', 'networkAdapterName', 'vlanId')

# The values of the named keys of an object, in their order. A text that was sent empty and that Azure answers as null goes
# out empty again: a null was never validated.
function Select-FormKeys {
    param($From, [string[]]$Keys)
    $out = [ordered]@{}
    foreach ($key in $Keys) { $out[$key] = $(if ($null -eq $From.$key) { '' } else { , $From.$key }) }
    return $out
}

# The settings that Azure holds after the validation, as the text that is sent in deploy mode: every value of the
# template's keys as Azure holds it, the mode changed, and nothing else. $Held: the properties that Azure answers.
function New-FormDeployBody {
    param($Held)
    $data = Select-FormKeys -From @($Held.deploymentConfiguration.scaleUnits)[0].deploymentData -Keys $script:FormDataKeys
    $data.cluster = Select-FormKeys -From $data.cluster -Keys $script:FormClusterKeys
    $lanes = @($data.hostNetwork.storageNetworks | Where-Object { $_ })
    $data.hostNetwork.storageNetworks = @($lanes | ForEach-Object { Select-FormKeys -From $_ -Keys $script:FormLaneKeys })
    $unit = [ordered]@{ deploymentData = $data }
    $properties = [ordered]@{ arcNodeResourceIds = @($Held.arcNodeResourceIds); deploymentMode = 'Deploy'
        deploymentConfiguration = [ordered]@{ version = "$($Held.deploymentConfiguration.version)"; scaleUnits = @($unit) } }
    return ([ordered]@{ properties = $properties } | ConvertTo-Json -Depth 20 -Compress)
}

# The plan in words, for the head of task 15.3: what Azure is asked to validate. No line breaks in a word.
function Get-FormPlanLines {
    param($Place, $Plan)
    $servers = @($Place.Servers | ForEach-Object { "$($_.name) ($($_.address))" }) -join ', '
    $texts = @("the cluster $($Place.Cluster) from $servers, in the domain $($Plan.Domain), unit $($Plan.UnitPath)")
    $texts += "six addresses for its services: $($Plan.First) to $($Plan.Last); gateway $($Plan.Gateway), mask $($Plan.Mask), DNS $(@($Plan.Dns) -join ' and ')"
    $witness = 'no witness (one server)'
    $lanes = "storage through switches, VLANs $(@($Plan.Vlans) -join ' and ')"
    if ("$($Place.Witness)") { $witness = "its witness: the storage account $($Place.Witness); $lanes" }
    $texts += "$witness; Azure makes the pool and the volumes on the data drives; all protections of the system on"
    $texts += "its secrets from the vault $($Place.Vault); its place for VMs in Azure: $($Plan.Location)"
    $lines = @('The plan that Azure validates, from the parameters file:')
    foreach ($text in $texts) {
        $parts = @(Split-ChapterTwoText -Text $text -Width 88)
        $lines += "- $($parts[0])"
        $lines += @($parts | Select-Object -Skip 1 | ForEach-Object { "  $_" })
    }
    $where = $(if (@($Place.Servers).Count -gt 1) { 'on every server' } else { 'on the server' })
    return ($lines + "The ports are asked after your yes: the task reads them $where first.")
}
