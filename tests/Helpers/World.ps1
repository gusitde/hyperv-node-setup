# The world: the hashtable that stands in for the server. The mocks read it, and the mocks of the
# commands that change something change it, like a real server would. Fictional names only. ASCII only.
#
# Kind: blank (Hyper-V role not installed), running (Hyper-V runs, nothing else set), ended (all done).

function global:New-HVNic {
    param([string]$Name, [int]$Index, [string]$Desc, [string]$Mac, [string]$Pnp = 'PCI\VEN_8086&DEV_1572', [string]$DeviceId = '')
    return [pscustomobject]@{
        Name = $Name; Status = 'Up'; LinkSpeed = '10 Gbps'; ifIndex = $Index; InterfaceDescription = $Desc; PnPDeviceID = $Pnp; MacAddress = $Mac
        DeviceID = $DeviceId
    }
}

function global:New-HVDisk {
    param([int]$Number, [bool]$Boot = $false, [bool]$System = $false, [string]$Bus = 'RAID', [string]$Style = 'RAW',
        [int64]$Size = 7000000000000, [string]$UniqueId = '')
    if (-not $UniqueId) { $UniqueId = "UID-$Number" }
    return [pscustomobject]@{
        Number = $Number; IsBoot = $Boot; IsSystem = $System; BusType = $Bus; PartitionStyle = $Style
        IsOffline = $false; IsReadOnly = $false; IsClustered = $false; Size = $Size; LargestFreeExtent = [int64]0; SerialNumber = ''
        FriendlyName = "DELL VD$Number"; UniqueId = $UniqueId
    }
}

# Disks, volumes and what the storage commands read.
function global:New-HVWorldStorage {
    $boot = New-HVDisk -Number 0 -Boot $true -System $true -Style 'GPT' -Size 480000000000 -UniqueId 'UID-BOOT'
    $data = New-HVDisk -Number 1 -UniqueId 'UID-DATA'
    return @{
        Disks = @($boot, $data); LetterDisk = @{ C = 0 }
        DiskParts = @{ 0 = @([pscustomobject]@{ Type = 'System' }, [pscustomobject]@{ Type = 'Basic' }) }
        Volumes = @{}; PSDrives = @{}; PageFile = 'C:\pagefile.sys'; PartVols = @{}; BootLetters = @(); SetPartitionArgs = ''
        FormatFails = 0; VhdExists = $false; VhdStuck = $false; StorageCimThrow = $false
        CsvVolumes = @(); VDisks = @(); StorageJobs = @(); Vhds = @{}; Dfsr = @(); RegChildren = @{}; Shares = @(); Services = @(); Reg = @{}
    }
}

# The operating system, the Hyper-V role and the host settings.
function global:New-HVWorldHost {
    $vmHost = [pscustomobject]@{
        VirtualMachinePath = 'C:\ProgramData\Microsoft\Windows\Hyper-V'
        VirtualHardDiskPath = 'C:\Users\Public\Documents\Hyper-V\Virtual Hard Disks'
        VirtualMachineMigrationEnabled = $false; VirtualMachineMigrationAuthenticationType = 'CredSSP'
        VirtualMachineMigrationPerformanceOption = 'TCPIP'; MaximumVirtualMachineMigrations = 2; UseAnyNetworkForMigration = $true
    }
    return @{
        FeatureState = 'Installed'; Hypervisor = $true; PartOfDomain = $true; RestartNeeded = 'Yes'
        InstalledBeforeRestart = $false; RoleNotStarted = $false
        ProductType = 3; Cpus = 32; Ram = [int64]256GB; Serial = 'ABC1234'; Account = 'CORP\hvadmin'
        VMHost = $vmHost; MigNets = @(); Versions = @('8.0', '9.0', '10.0', '11.0', '12.0')
        Delegation = @{ Known = $true; Targets = @('cifs/node1.corp', 'Microsoft Virtual System Migration Service/node1.corp') }
        HostCpu = @{ Cpu = 'Intel(R) Xeon(R) Gold 6430 CPU @ 2.10GHz'; CpuId = 'Intel64 Family 6 Model 143 Stepping 8'; Vendor = 'GenuineIntel'; Cores = 16 }
        HostNics = @([pscustomobject]@{ ConnectorPresent = $true; Virtual = $false; MediaConnectState = 1; Speed = 25e9 })
    }
}

# Cards, addresses, routes, the firewall, switches, VLANs.
function global:New-HVWorldNetwork {
    $nic1 = New-HVNic -Name 'Port1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'
    $nic2 = New-HVNic -Name 'Port2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'
    $hw1 = [pscustomobject]@{ InterfaceDescription = 'Intel X710 #1'; SegmentNumber = 0; BusNumber = 1; DeviceNumber = 0; FunctionNumber = 0 }
    $hw2 = [pscustomobject]@{ InterfaceDescription = 'Intel X710 #2'; SegmentNumber = 0; BusNumber = 1; DeviceNumber = 0; FunctionNumber = 1 }
    $untagged = [pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 }
    return @{
        Adapters = @($nic1, $nic2); HwInfo = @($hw1, $hw2); VirtAdapters = @(); Renames = @(); RenameFail = @(); NoIpBack = $false
        IPs = @([pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 5 }, [pscustomobject]@{ IPAddress = '192.168.1.10'; InterfaceIndex = 6 })
        Routes = @([pscustomobject]@{ InterfaceIndex = 5; NextHop = '10.10.50.1'; RouteMetric = 10 })
        Switches = @(); FwRules = @{}; PortFilters = @(); FwProfiles = @(); PortsBlocked = @(); PortsClosed = @(); Ports = @{}
        Vlan = @{}; VlanKeyword = 'VlanID'; AdvProps = @{}; Team = @(); HostCards = @(); VMVlan = @($untagged); HostVlan = @($untagged)
        NoExtraCard = $false; ExtraCards = @(); MoveAllIp = $false; MoveIp = $false; NewIpFails = 0; GwBreaksOnVlan = $false; GwBreaks = $false
        GwUp = $true; Dhcp = 'Disabled'; Profiles = @(); Reach = $true
        TeamMapped = ''; TeamMapFails = $false; GwDownOnPort = ''
    }
}

# The test VM (none to begin with) and what its commands read.
function global:New-HVWorldVM {
    return @{
        VM = $null; ProcCompat = $false; HardDisks = @(); Dvds = @(); Snaps = @(); VMNics = @(); IsoCopied = $false
        Assignable = @(); Gpu = @(); HostVMs = $null; BootFirst = $null; BootEntry = $null
        ReadyMode = $false     # true: a fresh VM keeps an empty DVD drive (so a build ends all-PASS)
    }
}

# The cluster side: nodes, Active Directory, the transfer test. Empty until Add-HVCluster fills it.
function global:New-HVWorldCluster {
    return @{
        Nodes = @{}; Cluster = @{ Name = 'AZL-OLD'; Fqdn = 'AZL-OLD.corp.example'; Nodes = @() }; ClusterCimThrow = ''
        AD = @{}; AdFail = ''; AdClusterMachines = @(); NodeFacts = @{}; VmRowsFail = @(); Transfer = $null; ClusterResult = $null
        ClusterService = ''; ServicesThrow = ''
        CimSessions = (New-Object System.Collections.ArrayList); CimSessionGone = $false; CimRemoveThrow = ''
    }
}

function global:New-HVWorld {
    param([string]$Kind = 'running')
    $w = @{}
    $parts = @((New-HVWorldStorage), (New-HVWorldHost), (New-HVWorldNetwork), (New-HVWorldVM), (New-HVWorldCluster))
    foreach ($part in $parts) { foreach ($key in $part.Keys) { $w[$key] = $part[$key] } }
    if ($Kind -eq 'blank') { $w.FeatureState = 'Available'; $w.Hypervisor = $false }
    if ($Kind -eq 'ended') { Add-HVEndState -W $w }
    return $w
}
