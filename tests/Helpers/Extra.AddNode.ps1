# The stand-in for task 16.1 of chapter 2: the clusters that the directory knows, the computers that lie next to
# their names, and what a node of a cluster answers. No test reaches a real cluster or a real directory: the reads
# answer from the lists below, and the one function that would run a script on a node throws. Fictional names only.
# ASCII only.

# The cluster as its node sees it, with $Nodes nodes: RUN-N1, RUN-N2 ..., all up, with the tags ABC1241, ABC1242 ...
function global:New-HVJoinBase {
    param([int]$Nodes = 2, [string]$Name = 'AZL-RUN')
    $list = @(1..$Nodes | ForEach-Object { @{ Name = "RUN-N$_"; State = 'Up'; Model = 'Server R1'; Serial = "ABC124$_" } })
    return @{ Name = $Name; Domain = 'corp.example'; Nodes = $list; Witness = @{ Kind = 'Cloud Witness'; State = 'Online' }
        Windows = 'Azure Stack HCI 24H2'; Build = '26100.1000' }
}

# Sets the stand-in up afresh. The directory knows two clusters, AZL-OLD and AZL-RUN; next to their names lie four
# computers: OFF-N9 does not answer, OLD-N1 is a node of AZL-OLD, RUN-N1 and RUN-N2 are the nodes of AZL-RUN.
# AZL-RUN is an Azure Local system of two nodes: healthy, registered and connected, its storage through switches.
# Fails: by the name of a part (System, Azure, Network, Storage), the reason why its read fails.
function global:Set-HVJoin {
    $place = 'OU=Clusters,DC=corp,DC=example'
    $intents = @(@{ Name = 'compute_management'; Kinds = @('management', 'the VMs'); Storage = $false; Ports = @('Port1', 'Port2'); Vlans = @() },
        @{ Name = 'storage'; Kinds = @('storage'); Storage = $true; Ports = @('Port3', 'Port4'); Vlans = @('711', '712') })
    $extensions = @(@{ Name = 'Example.Edge.DeviceManagementExtension'; Version = '1.2604.2.3115' },
        @{ Name = 'Example.Orchestration.LcmController'; Version = '30.2604.0.1243' })
    $global:HVJoin = @{
        Known = @(@{ Name = 'AZL-OLD'; Place = $place }, @{ Name = 'AZL-RUN'; Place = $place }); KnownFails = ''
        Guesses = @('OFF-N9', 'OLD-N1', 'RUN-N1', 'RUN-N2'); Of = @{ 'OLD-N1' = 'AZL-OLD'; 'RUN-N1' = 'AZL-RUN'; 'RUN-N2' = 'AZL-RUN' }
        Asked = [System.Collections.Generic.List[string]]::new(); Reads = [System.Collections.Generic.List[string]]::new(); Fails = @{}
        Base = (New-HVJoinBase)
        System = @{ Version = '12.2606.1003.205'; Switchless = 'False' }
        Azure = @{ Connection = 'Connected'; Registration = 'Registered'; Region = 'westeurope'; Agent = 'Connected'
            Subscription = '11111111-1111-1111-1111-111111111111'; ResourceGroup = 'rg-azl-run'; Tenant = '22222222-2222-2222-2222-222222222222'
            Location = 'westeurope'; Extensions = $extensions }
        Network = @{ Intents = $intents; Address = '10.10.50.21'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2', '10.10.50.3') }
        Storage = @{ Pool = 'SU1_Pool'; PoolHealth = 'Healthy'; Jobs = 0
            Volumes = @(@{ Name = 'Infrastructure_1'; Health = 'Healthy' }, @{ Name = 'UserStorage_1'; Health = 'Healthy' })
            Drives = @{ 'RUN-N1' = @('2 x SSD 373 GB', '6 x HDD 1118 GB'); 'RUN-N2' = @('2 x SSD 373 GB', '6 x HDD 1118 GB') } }
    }
}

# One part of the cluster as the stand-in answers it: the read is noted; a part that is set to fail throws its reason.
function global:Get-HVJoinPart {
    param([string]$Part, [string]$Node)
    $global:HVJoin.Reads.Add("$Part $Node")
    if ($global:HVJoin.Fails[$Part]) { throw "$($global:HVJoin.Fails[$Part])" }
    return $global:HVJoin[$Part]
}

# The mocks: the directory and the nodes answer from the stand-in. A computer that is no node of a cluster of the
# stand-in cannot be reached; a node of another cluster answers with the name of its own cluster.
function global:Install-HVJoinMocks {
    Mock Invoke-ChapterTwoOnServer { throw "test guard: a test tried to reach the server $Server" }
    Mock Get-ChapterTwoClusterNames {
        if ($global:HVJoin.KnownFails) { throw "$($global:HVJoin.KnownFails)" }
        return @($global:HVJoin.Known)
    }
    Mock Get-ChapterTwoClusterNodeGuesses { return @($global:HVJoin.Guesses) }
    Mock Get-ChapterTwoClusterOf { $global:HVJoin.Asked.Add("$Server"); return "$($global:HVJoin.Of[$Server])" }
    Mock Get-ChapterTwoClusterBase {
        $global:HVJoin.Reads.Add("Base $Node")
        if (-not $global:HVJoin.Of.ContainsKey($Node)) { throw "Connecting to remote server $Node failed: WinRM cannot complete the operation." }
        if ("$($global:HVJoin.Of[$Node])" -ne "$($global:HVJoin.Base.Name)") { return (New-HVJoinBase -Nodes 1 -Name "$($global:HVJoin.Of[$Node])") }
        return $global:HVJoin.Base
    }
    Mock Get-ChapterTwoClusterSystem { return (Get-HVJoinPart -Part 'System' -Node $Node) }
    Mock Get-ChapterTwoClusterAzure { return (Get-HVJoinPart -Part 'Azure' -Node $Node) }
    Mock Get-ChapterTwoClusterNetwork { return (Get-HVJoinPart -Part 'Network' -Node $Node) }
    Mock Get-ChapterTwoClusterStorage { return (Get-HVJoinPart -Part 'Storage' -Node $Node) }
}
