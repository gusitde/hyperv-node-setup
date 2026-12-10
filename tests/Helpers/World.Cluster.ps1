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

# What one node answers when it is asked itself which cluster it is a node of (phase 2 asks every node; the answer is
# given by Get-HVNodeOwnCluster in Mocks.System.ps1). Without this every node confirms: it names the cluster of the world.
#   -Cluster 'X'   it names the cluster X ('' = its answer names no cluster)
#   -NoCluster     it has no failover cluster: the question fails with the error number of a namespace that is not there
#   -Refuses       the question fails: access is refused (its error number), or with the text of -Message and no number
#   -Confirms      back to the default
# A node that does not answer at all is a closed port: $W.Ports['azl-n2.corp.example:5985'] = $false.
function global:Set-HVNodeSays {
    param($W, [string]$Node, [string]$Cluster = '', [switch]$NoCluster, [switch]$Refuses, [string]$Message = '', [switch]$Confirms)
    $entry = $W.Nodes["$($Node.ToLower()).corp.example"]
    $cim = 'Microsoft.Management.Infrastructure.CimCmdlets.GetCimInstanceCommand'
    $entry.Says = $Cluster
    if ($NoCluster) { $entry.Says = New-HVCimError -Message 'Ungueltiger Namespace' -ErrorId "HRESULT 0x8004100e,$cim" }
    if ($Refuses) { $entry.Says = New-HVCimError -Message 'Zugriff verweigert' -ErrorId "HRESULT 0x80070005,$cim" }
    if ($Refuses -and $Message) { $entry.Says = New-HVCimError -Message $Message -ErrorId $cim }
    if ($Confirms) { $entry.Remove('Says') }
}

# The error of a session that demands Kerberos and cannot be made, as WinRM words it, with the number 0x80090322 (the computer
# that answers does not own the name). $First is its first line, the part that phase 2 shows.
function global:New-HVKerberosError {
    param([string]$First = '', [string]$ErrorId = 'HRESULT 0x8033809d,Microsoft.Management.Infrastructure.CimCmdlets.NewCimSessionCommand')
    if (-not $First) {
        $First = 'WinRM cannot process the request. The following error with errorcode 0x80090322 occurred while using Kerberos ' +
            'authentication: An unknown security error occurred.'
    }
    $more = ' Possible causes are:', '  -The user name or password specified are invalid.',
        '  -The Service Principal Name (SPN) for the remote computer name and port does not exist.'
    return (New-HVCimError -Message ((@($First) + $more) -join "`r`n") -ErrorId $ErrorId)
}

# Makes one node a node that phase 2 cannot ask, in one of the ways that happens: Port (it does not answer on TCP 5985),
# Down (the cluster shows it as Down, and it does not answer), Refused (access is refused), TimeOut (the question fails for
# another reason), Empty (its answer names no cluster), NoName (its account carries no full name in Active Directory),
# Kerberos (no session that demands Kerberos can be made to it: world key NoKerberos of the node holds the error that
# New-CimSession then fails with; a session that signs in another way is still made, and the node answers as before),
# DownNo (the cluster shows it as Down, it answers, and it has no failover cluster: a server being built again; its "no" is
# then taken as "could not be asked").
function global:Set-HVNodeUnasked {
    param($W, [string]$Node, [string]$Kind)
    $full = "$($Node.ToLower()).corp.example"
    if ($Kind -in @('Down', 'DownNo')) {
        @($W.Cluster.Nodes | Where-Object { $_.Name -eq $Node })[0].State = 1
        @($W.ClusterResult.Nodes | Where-Object { $_.Name -eq $Node })[0].State = 'Down'
    }
    switch ($Kind) {
        'Port' { $W.Ports["$full`:5985"] = $false }
        'Down' { $W.Ports["$full`:5985"] = $false }
        'DownNo' { $W.Ports.Remove("$full`:5985"); Set-HVNodeSays -W $W -Node $Node -NoCluster }
        'Refused' { Set-HVNodeSays -W $W -Node $Node -Refuses }
        'TimeOut' { Set-HVNodeSays -W $W -Node $Node -Refuses -Message 'The WinRM client cannot complete the operation within the time specified.' }
        'Empty' { Set-HVNodeSays -W $W -Node $Node -Cluster '' }
        'NoName' { $W.AD[$Node].Dns = '' }
        'Kerberos' { $W.Nodes[$full].NoKerberos = New-HVKerberosError }
        default { throw "Set-HVNodeUnasked: there is no kind '$Kind'" }
    }
}

# What a cluster answers itself when it is asked over a session to the full name of its own computer account (phase 2 asks
# it there before any node; Get-HVClusterSelf in Mocks.System.ps1 gives the answer). Without this, the computer of that name
# answers as any computer that is no node: with the world's cluster ($W.Cluster), as under the name that was given.
#   -Fqdn        the full name of the cluster's account (azl-old.corp.example when not given)
#   -Name        the name it gives itself, with -Nodes: its nodes, @(@{ Name; State }) with State 0 = Up, 1 = Down, 2 = Paused
#   -NoKerberos  no session that demands Kerberos can be made to it: New-CimSession fails with this error
#   -Throws      the read over the session fails with this error
function global:Set-HVClusterSelf {
    param($W, [string]$Fqdn = 'azl-old.corp.example', [string]$Name, [object[]]$Nodes = @(), $NoKerberos = $null, $Throws = $null)
    $entry = @{ NoKerberos = $NoKerberos; Throws = $Throws }
    if ($PSBoundParameters.ContainsKey('Name')) { $entry.Name = $Name; $entry.Nodes = @($Nodes) }
    if (-not $W.Clusters) { $W.Clusters = @{} }
    $W.Clusters[$Fqdn.ToLower()] = $entry
}

# The cluster AZL-OLD with three nodes in the domain corp.example, their computer accounts, the cluster's own account (its
# full name azl-old.corp.example), and this host HV-NODE-01.
# States: the state of each node, 0 = Up, 1 = Down, 2 = Paused, 3 = Joining. A node that the cluster shows as Down does not
# answer on Windows Remote Management (TCP 5985 is closed for it), as a server that is switched off: phase 2 cannot ask it.
# Every other node answers and confirms that it is a node of AZL-OLD. The cluster asked itself answers as under its name.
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
        $W.Ports.Remove("$f`:5985")
        if ([int]$States[$i] -eq 1) { $W.Ports["$f`:5985"] = $false }
    }
    $W.AD['HV-NODE-01'] = New-HVAdAccount -Name 'HV-NODE-01' -Dns "hv-node-01.$dom"
    $W.AD['AZL-OLD'] = New-HVAdAccount -Name 'AZL-OLD' -Dns "azl-old.$dom"
    $W.Clusters = @{}
    $W.ClusterResult = @{ Error = ''; Name = 'AZL-OLD'; Fqdn = "azl-old.$dom"; Domain = $dom; AdDomain = $dom; Nodes = $rows }
    $W.Account = 'CORP\hvadmin'
    $W.CsvVolumes = @([pscustomobject]@{ Name = 'C:\ClusterStorage\Vol1\'; Label = 'Vol1'; Capacity = 9000GB; FreeSpace = 2600GB })
    $W.VDisks = @([pscustomobject]@{ FriendlyName = 'Vol1'; HealthStatus = 0 })
}

# This host and every node of the cluster run two editions of Windows: this host Windows Server (edition number 79, Standard
# Evaluation), every node Azure Local (406), as on real servers. The number is what the wizard reads (OperatingSystemSKU); the
# names of the world stay as they are. Without this both sides run one edition (Get-HVCimOs in Mocks.System.ps1).
function global:Set-HVTwoEditions {
    param($W, [int]$HostSku = 79, [int]$NodeSku = 406)
    $W.Sku = $HostSku
    foreach ($fqdn in @($W.Nodes.Keys)) { $W.Nodes[$fqdn].Cap.Sku = $NodeSku }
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
    # Free space: the 7 TB volume (6,519 GB as Windows counts) less the 11 GB that the disk of VM01 holds.
    $W.Volumes['V'] | Add-Member -NotePropertyName SizeRemaining -NotePropertyValue ([int64]6508GB) -Force
    $W.Vhds['V:\Hyper-V\VM01\Virtual Hard Disks\VM01.vhdx'] = [pscustomobject]@{ Size = [int64]127GB; FileSize = [int64]11GB }
    $W.Cpus = 64; $W.Ram = [int64]512GB
}
