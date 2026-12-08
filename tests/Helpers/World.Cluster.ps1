# The cluster side of the world (fictional names only: corp.example, HV-NODE-01, AZL-OLD, AZL-N1 to AZL-N3). ASCII only.

# The disks of a cluster VM: the system disk (its size is put in the world), the shared disk, pass-through disks.
function global:New-HVClusterVmDrives {
    param([string]$Name, $DiskGB, $UsedGB, [string]$Dir, [bool]$Shared, [int]$Pass)
    $drives = @()
    if ($null -eq $DiskGB) { $drives += [pscustomobject]@{ Path = "$Dir\$Name\unreadable.vhdx"; DiskNumber = $null; SupportPersistentReservations = $false } }
    else {
        $path = "$Dir\$Name\disk0.vhdx"
        if ($Shared) { $path = "$Dir\$Name\shared.vhds" }
        $drives += [pscustomobject]@{ Path = $path; DiskNumber = $null; SupportPersistentReservations = $Shared }
        $global:HVWorld.Vhds[$path] = [pscustomobject]@{ Size = [int64]([double]$DiskGB * 1GB); FileSize = [int64]([double]$UsedGB * 1GB) }
    }
    for ($i = 0; $i -lt $Pass; $i++) { $drives += [pscustomobject]@{ Path = ''; DiskNumber = (3 + $i); SupportPersistentReservations = $false } }
    return $drives
}

# A VM as Hyper-V returns it, with the Test* properties that the mocks of Get-VMNetworkAdapter and friends read.
function global:New-HVClusterVm {
    param([string]$Name, [int]$Cpu = 2, [double]$MemGB = 8, $DiskGB = 100, $UsedGB = 40, [string]$Version = '10.0', [string]$State = 'Running',
        [string]$Switch = 'ExtSwitch', [int]$Vlan = 0, [bool]$Dynamic = $false, [double]$MaxGB = 0, [bool]$Clustered = $true, $Compat = $true,
        [bool]$Tpm = $false, [int]$Devices = 0, [int]$Pass = 0, [bool]$Shared = $false, [int]$Snaps = 0, [string]$Replica = 'Disabled',
        [double]$AssignedGB = -1, [string]$Dir = 'C:\ClusterStorage\Vol1', [int]$Generation = 2)
    $running = ($State -eq 'Running')
    if ($AssignedGB -lt 0) { $AssignedGB = $(if ($running) { $MemGB } else { 0 }) }
    if ($MaxGB -le 0) { $MaxGB = $MemGB }
    $nic = [pscustomobject]@{ SwitchName = $Switch; VlanSetting = $null }
    if ($Vlan -gt 0) { $nic.VlanSetting = [pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = $Vlan } }
    $vm = [pscustomobject]@{
        Name = $Name; VMId = [guid]::NewGuid(); State = $State; Version = $Version; Generation = $Generation; ProcessorCount = $Cpu
        CPUUsage = $(if ($running) { 5 } else { 0 }); MemoryStartup = [int64]($MemGB * 1GB); MemoryAssigned = [int64]($AssignedGB * 1GB)
        MemoryDemand = [int64]($AssignedGB * 0.6 * 1GB); DynamicMemoryEnabled = $Dynamic; MemoryMinimum = [int64]($MemGB * 512MB)
        MemoryMaximum = [int64]($MaxGB * 1GB); IsClustered = $Clustered; ReplicationState = $Replica
        ParentSnapshotId = $(if ($Snaps -gt 0) { [guid]::NewGuid() } else { $null }); ParentCheckpointId = $null
        TestNics = @($nic); TestDrives = (New-HVClusterVmDrives -Name $Name -DiskGB $DiskGB -UsedGB $UsedGB -Dir $Dir -Shared $Shared -Pass $Pass)
        TestCompat = $Compat; TestTpm = $Tpm; TestGpu = @()
        TestDevices = @(if ($Devices -gt 0) { 1..$Devices | ForEach-Object { [pscustomobject]@{ InstanceID = "PCI\DEV_$_" } } })
        TestSnaps = @(if ($Snaps -gt 0) { 1..$Snaps | ForEach-Object { [pscustomobject]@{ Name = "cp$_" } } })
    }
    return $vm
}

# What a node of the cluster answers: hardware, live-migration settings, switches and VMs.
function global:New-HVClusterNode {
    $cap = @{ Os = 'Microsoft Azure Stack HCI'; Build = '25398'; Free = 96GB; Lp = 96; Mem = 384GB
        Cpu = 'Intel(R) Xeon(R) Gold 6248R CPU @ 3.00GHz'; CpuId = 'Intel64 Family 6 Model 85 Stepping 7'; Vendor = 'GenuineIntel'; Cores = 24; Nic = 25e9 }
    $hostSettings = [pscustomobject]@{ VirtualMachineMigrationEnabled = $true; VirtualMachineMigrationAuthenticationType = 'Kerberos'
        UseAnyNetworkForMigration = $true; MaximumVirtualMachineMigrations = 2; MaximumStorageMigrations = 2
        VirtualMachineMigrationPerformanceOption = 'SMB' }
    return @{ Cap = $cap; Host = $hostSettings; MigNets = @(); Versions = @('8.0', '9.0', '10.0', '11.0'); Switches = @('ExtSwitch'); VMs = @() }
}

# The computer account of Active Directory for one machine (no delegation yet).
function global:New-HVAdAccount {
    param([string]$Name, [string]$Dns)
    return @{ Found = $true; Error = ''; Name = $Name; Dns = $Dns; Dn = "CN=$Name,OU=Servers,DC=corp,DC=example"; Uac = [int64]4096; Targets = @() }
}

# The cluster AZL-OLD with three nodes in the domain corp.example, their computer accounts, and this host HV-NODE-01.
# States: the state of each node, 0 = Up, 1 = Down, 2 = Paused, 3 = Joining.
function global:Add-HVCluster {
    param($W, [string[]]$States = @('0', '0', '0'))
    $env:COMPUTERNAME = 'HV-NODE-01'
    $dom = 'corp.example'
    $names = 'AZL-N1', 'AZL-N2', 'AZL-N3'
    $words = @{ '0' = 'Up'; '1' = 'Down'; '2' = 'Paused'; '3' = 'Joining' }
    $W.Cluster = @{ Name = 'AZL-OLD'; Fqdn = "azl-old.$dom"; Nodes = @() }
    $rows = @()
    for ($i = 0; $i -lt 3; $i++) {
        $n = $names[$i]; $f = "$($n.ToLower()).$dom"
        $W.Cluster.Nodes += @{ Name = $n; State = [int]$States[$i] }
        $rows += [pscustomobject]@{ Name = $n; Fqdn = $f; State = $words["$($States[$i])"] }
        $W.AD[$n] = New-HVAdAccount -Name $n -Dns $f
        $W.Nodes[$f] = New-HVClusterNode
    }
    $W.AD['HV-NODE-01'] = New-HVAdAccount -Name 'HV-NODE-01' -Dns "hv-node-01.$dom"
    $W.ClusterResult = @{ Error = ''; Name = 'AZL-OLD'; Fqdn = "azl-old.$dom"; Domain = $dom; AdDomain = $dom; Nodes = $rows }
    $W.Account = 'CORP\hvadmin'
    $W.CsvVolumes = @([pscustomobject]@{ Name = 'C:\ClusterStorage\Vol1\'; Label = 'Vol1'; Capacity = 9000GB; FreeSpace = 2600GB })
    $W.VDisks = @([pscustomobject]@{ FriendlyName = 'Vol1'; HealthStatus = 0 })
}

# Active Directory finished for the link: both ways, every account with the flag.
function global:Set-HVLinkDone {
    param($W)
    $flag = [int64]0x1000000
    foreach ($n in @('AZL-N1', 'AZL-N2', 'AZL-N3')) {
        $W.AD['HV-NODE-01'].Targets = @($W.AD['HV-NODE-01'].Targets) + (Get-MoveSpns -Short $n -Fqdn "$($n.ToLower()).corp.example")
        $W.AD[$n].Targets = @($W.AD[$n].Targets) + (Get-MoveSpns -Short 'HV-NODE-01' -Fqdn 'hv-node-01.corp.example')
        $W.AD[$n].Uac = [int64]$W.AD[$n].Uac -bor $flag
    }
    $W.AD['HV-NODE-01'].Uac = [int64]$W.AD['HV-NODE-01'].Uac -bor $flag
}

# The facts that the scan (phase 3) reads from the test VM and the data volume of a finished host.
function global:Set-HVScanFacts {
    param($W)
    $extra = @{ ProcessorCount = 2; MemoryStartup = [int64]8GB; MemoryAssigned = [int64]0; MemoryDemand = [int64]0; DynamicMemoryEnabled = $false
        MemoryMinimum = [int64]8GB; MemoryMaximum = [int64]8GB; IsClustered = $false; ReplicationState = 'Disabled'; ParentSnapshotId = $null
        ParentCheckpointId = $null; VMId = [guid]::NewGuid(); CPUUsage = 0 }
    foreach ($kv in $extra.GetEnumerator()) { $W.VM | Add-Member -NotePropertyName $kv.Key -NotePropertyValue $kv.Value -Force }
    $W.Volumes['V'] | Add-Member -NotePropertyName SizeRemaining -NotePropertyValue ([int64]6800GB) -Force
    $W.Vhds['V:\Hyper-V\VM01\Virtual Hard Disks\VM01.vhdx'] = [pscustomobject]@{ Size = [int64]127GB; FileSize = [int64]11GB }
    $W.Cpus = 64; $W.Ram = [int64]512GB
}
