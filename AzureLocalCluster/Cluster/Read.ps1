# What step 18 reads from a cluster that runs, before a new server joins it. From the directory: which clusters
# there are. From one node of the cluster, through a remote session with the account that runs the wizard: the
# cluster itself, its nodes, the version of its system, where it lives in Azure, its networks, its storage and its
# witness. A remote session reaches a node by the node's own name, never a cluster by the cluster's name: the way
# in is a node. Every script here only reads. A read that fails throws: nothing is taken as read.

# The clusters that Active Directory knows, by name: the computer objects that carry a cluster's own service name.
# The name of a role of a cluster carries none, so it is not in the list. Each as @{ Name; Place }: Place is the
# place of the directory that holds the object.
function Get-ChapterTwoClusterNames {
    $found = @(Get-ADComputer -LDAPFilter '(servicePrincipalName=MSServerCluster/*)' -ErrorAction Stop | Sort-Object Name)
    return @($found | ForEach-Object {
            $path = "$($_.DistinguishedName)"
            @{ Name = "$($_.Name)"; Place = $path.Substring($path.IndexOf([char]',') + 1) }
        })
}

# The computers that lie in the same place of the directory as the name of a cluster, and are no name of a cluster
# or of one of its roles: the nodes of the cluster are among them, when they lie where its name lies.
function Get-ChapterTwoClusterNodeGuesses {
    param([string]$Place)
    $nodes = @{ LDAPFilter = '(!(servicePrincipalName=MSClusterVirtualServer/*))'; SearchBase = $Place; SearchScope = 'OneLevel' }
    return @(Get-ADComputer @nodes -ErrorAction Stop | ForEach-Object { "$($_.Name)" } | Sort-Object)
}

# True when a computer takes a connection on the port of the remote sessions within a second and a half: a computer
# that is switched off is then passed quickly.
function Test-ChapterTwoRemotePort {
    param([string]$Server, [int]$Milliseconds = 1500)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $wait = $client.BeginConnect($Server, 5985, $null, $null)
        if (-not $wait.AsyncWaitHandle.WaitOne($Milliseconds)) { return $false }
        $client.EndConnect($wait)
        return $true
    }
    catch { return $false }
    finally { $client.Close() }
}

# The name of the cluster that a server is a node of; '' when it is none, or does not answer.
function Get-ChapterTwoClusterOf {
    param([string]$Server)
    if (-not (Test-ChapterTwoRemotePort -Server $Server)) { return '' }
    try { return "$(Invoke-ChapterTwoOnServer -Server $Server -Script { "$((Get-Cluster -ErrorAction Stop).Name)" })" }
    catch { return '' }
}

# A node of a cluster, found among the guesses: the first that answers and names that cluster. '' when none does.
function Find-ChapterTwoClusterNode {
    param([string]$Cluster, [string[]]$Guesses)
    foreach ($name in @($Guesses)) {
        if ((Get-ChapterTwoClusterOf -Server $name) -eq $Cluster) { return $name }
    }
    return ''
}

# Runs a script that reads on a node. Microsoft's own commands of an Azure Local system write many lines of their
# own while they load: those are not shown, the answer is.
function Get-ChapterTwoFromNode {
    param([string]$Node, [scriptblock]$Script)
    return (Invoke-ChapterTwoOnServer -Server $Node -Script $Script 3>$null 4>$null)
}

# The cluster as its node sees it: its name and domain, every node (name, state, model, maker, serial number), the
# witness, and the Windows that runs.
function Get-ChapterTwoClusterBase {
    param([string]$Node)
    $read = {
        $cluster = Get-Cluster -ErrorAction Stop
        $nodes = @()
        foreach ($node in @(Get-ClusterNode -ErrorAction Stop | Sort-Object Name)) {
            $nodes += @{ Name = "$($node.Name)"; State = "$($node.State)"; Model = "$($node.Model)"; Serial = "$($node.SerialNumber)".Trim() }
        }
        $quorum = Get-ClusterQuorum -ErrorAction Stop
        $witness = @{ Kind = ''; State = '' }
        if ($quorum.QuorumResource) { $witness = @{ Kind = "$($quorum.QuorumResource.ResourceType)"; State = "$($quorum.QuorumResource.State)" } }
        $windows = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        @{ Name = "$($cluster.Name)"; Domain = "$($cluster.Domain)"; Nodes = $nodes; Witness = $witness
            Windows = "$($windows.ProductName) $($windows.DisplayVersion)".Trim(); Build = "$($windows.CurrentBuild).$($windows.UBR)" }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# The Azure Local system of the cluster, as its node says it: the version of the system, the version it was formed
# with (Initial), the version of the package of the maker of its servers (Package), and whether the storage ports are
# cabled server to server (switchless). A new server must be of the version that runs. All are read the way Microsoft's
# own commands read them. Version '' says: the node has no module of Microsoft for it, so the cluster is no Azure
# Local system. The lines that those commands write while they load are not shown.
function Get-ChapterTwoClusterSystem {
    param([string]$Node)
    $read = {
        $WarningPreference = 'SilentlyContinue'; $VerbosePreference = 'SilentlyContinue'
        if (-not (Get-Module -ListAvailable -Name ECEClient -Verbose:$false)) { return @{ Version = ''; Initial = ''; Package = ''; Switchless = '' } }
        Import-Module -Name ECEClient -DisableNameChecking -Verbose:$false -ErrorAction Stop 3>$null 4>$null
        $stamp = Get-StampInformation -ErrorAction Stop 3>$null 4>$null
        $switchless = ''
        try {
            $client = Create-ECEClusterServiceClient -Verbose:$false -ErrorAction Stop 3>$null 4>$null
            $cloud = [xml]($client.GetCloudParameters().GetAwaiter().GetResult().CloudDefinitionAsXmlString)
            $network = @($cloud.Parameters.Category | Where-Object { $_.Name -eq 'ATCHostNetwork' })[0].Parameter.Value | ConvertFrom-Json
            if ($null -ne $network.storageConnectivitySwitchless) { $switchless = "$([bool]$network.storageConnectivitySwitchless)" }
        }
        catch { $switchless = '' }
        @{ Version = "$($stamp.StampVersion)"; Initial = "$($stamp.InitialDeployedVersion)"; Package = "$($stamp.OemVersion)"; Switchless = $switchless }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# Where the cluster lives in Azure, as its node says it: whether the system is registered and connected, and the
# subscription, resource group, region and tenant that its nodes are registered with in Azure Arc. A new server is
# registered with the same four. Extensions: what Azure Arc has installed on the node, each with its version (the
# folder of the Arc agent holds one folder per extension, and one per version in it).
function Get-ChapterTwoClusterAzure {
    param([string]$Node)
    $read = {
        $system = Get-AzureStackHCI -ErrorAction Stop
        $agent = & azcmagent show -j 2>$null | ConvertFrom-Json
        $extensions = @()
        foreach ($folder in @(Get-ChildItem -LiteralPath 'C:\Packages\Plugins' -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
            $version = @(Get-ChildItem -LiteralPath $folder.FullName -Directory | Sort-Object Name | Select-Object -Last 1)[0]
            $extensions += @{ Name = "$($folder.Name)"; Version = "$($version.Name)" }
        }
        @{ Connection = "$($system.ConnectionStatus)"; Registration = "$($system.RegistrationStatus)"; Region = "$($system.Region)"
            Agent = "$($agent.status)"; Subscription = "$($agent.subscriptionId)"; ResourceGroup = "$($agent.resourceGroup)"
            Tenant = "$($agent.tenantId)"; Location = "$($agent.location)"; Extensions = $extensions }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# The networks of the cluster: its intents (which ports carry management, the VMs, storage; the storage VLANs), and
# the management network of the node: its address with the length of the prefix, the gateway, the DNS servers. The node
# that carries the cluster has the cluster's own addresses on the same port: those are not the address of the node.
function Get-ChapterTwoClusterNetwork {
    param([string]$Node)
    $read = {
        $intents = @()
        foreach ($intent in @(Get-NetIntent -ErrorAction Stop | Sort-Object IntentName)) {
            $carries = @{ management = $intent.IsManagementIntentSet; 'the VMs' = $intent.IsComputeIntentSet; storage = $intent.IsStorageIntentSet }
            $kinds = @('management', 'the VMs', 'storage' | Where-Object { $carries[$_] })
            $ports = @($intent.NetAdapterNamesAsList | ForEach-Object { "$_" })
            $vlans = @($intent.StorageVLANs | ForEach-Object { "$_" })
            $intents += @{ Name = "$($intent.IntentName)"; Kinds = $kinds; Storage = [bool]$intent.IsStorageIntentSet; Ports = $ports; Vlans = $vlans }
        }
        $route = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Sort-Object RouteMetric)[0]
        $shared = @(Get-ClusterResource -ErrorAction Stop | Where-Object { "$($_.ResourceType)" -eq 'IP Address' })
        $shared = @($shared | ForEach-Object { "$((Get-ClusterParameter -InputObject $_ -Name Address -ErrorAction Stop).Value)" })
        $all = @(Get-NetIPAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 -ErrorAction Stop)
        $address = @($all | Where-Object { $shared -notcontains "$($_.IPAddress)" })[0]
        $dns = @((Get-DnsClientServerAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 -ErrorAction Stop).ServerAddresses)
        @{ Intents = $intents; Address = "$($address.IPAddress)"; Prefix = [int]$address.PrefixLength; Gateway = "$($route.NextHop)"; Dns = $dns }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# The storage of the cluster: its pool, its volumes, the storage jobs that run, and the drives that each node
# gives to the pool, as texts like "6 x HDD 1118 GB".
function Get-ChapterTwoClusterStorage {
    param([string]$Node)
    $read = {
        $pool = @(Get-StoragePool -IsPrimordial $false -ErrorAction Stop)[0]
        $volumes = @(Get-VirtualDisk -ErrorAction Stop | ForEach-Object { @{ Name = "$($_.FriendlyName)"; Health = "$($_.HealthStatus)" } })
        $jobs = @(Get-StorageJob -ErrorAction Stop | Where-Object { "$($_.JobState)" -ne 'Completed' }).Count
        $pooled = @($pool | Get-PhysicalDisk -ErrorAction Stop | ForEach-Object { "$($_.UniqueId)" })
        $drives = @{}
        foreach ($node in @(Get-StorageNode -ErrorAction Stop)) {
            $own = @(Get-PhysicalDisk -StorageNode $node -PhysicallyConnected -ErrorAction Stop | Where-Object { $pooled -contains "$($_.UniqueId)" })
            $kinds = @($own | Group-Object { "$($_.MediaType) $([int]($_.Size / 1GB)) GB" } | Sort-Object Name | ForEach-Object { "$($_.Count) x $($_.Name)" })
            $drives[("$($node.Name)" -split '\.')[0]] = $kinds
        }
        @{ Pool = "$($pool.FriendlyName)"; PoolHealth = "$($pool.HealthStatus)"; Volumes = $volumes; Jobs = $jobs; Drives = $drives }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}
