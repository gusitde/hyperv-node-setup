# Mocks of the operating system: CIM (also its sessions), the server roles, the restart, the edition of PowerShell, the
# folder's permissions.
# World key Build: the build number of this host's Windows (20348 when not set).
# World key Sku: the edition number of this host's Windows (OperatingSystemSKU; 8, Datacenter, when not set). A node's Cap.Sku is its
#   own; not set, it is this host's: both sides run one edition unless a test says otherwise (Set-HVTwoEditions in World.Cluster.ps1).
#   Install-WindowsFeature  with RestartNeeded 'Yes' (world key, the default) the feature state becomes 'InstallPending';
#                           with 'No' it becomes 'Installed' and the hypervisor is present. For the name
#                           Hyper-V-PowerShell nothing changes: the call is recorded.
#                           World key InstalledBeforeRestart (a Windows that runs a hypervisor before the role does, as
#                           Windows Server 2025): with RestartNeeded 'Yes' the feature state becomes 'Installed' at once and
#                           the world key RoleNotStarted is set: the service of the role (vmms) is not there before the restart,
#                           and neither is the command Get-VMHost (in a test that called Hide-HVCommand before: it sets the mocks).
#   Win32_Service           the world's Services, the cluster service, and the service of the Hyper-V role (vmms) when the
#                           feature is installed and Windows has restarted since (world key RoleNotStarted not set).
# ASCII only.

# The facts of this host, or of a node of the cluster when ComputerName names one.
function global:Get-HVCimOs {
    param($Node)
    $W = $global:HVWorld
    $sku = [uint32]8
    if ($W.Sku) { $sku = [uint32]$W.Sku }
    if ($Node) {
        if ($Node.Cap.Sku) { $sku = [uint32]$Node.Cap.Sku }
        return [pscustomobject]@{ Caption = $Node.Cap.Os; BuildNumber = $Node.Cap.Build; FreePhysicalMemory = [int64]($Node.Cap.Free / 1KB); ProductType = 3
            OperatingSystemSKU = $sku }
    }
    $build = '20348'
    if ($W.Build) { $build = "$($W.Build)" }
    return [pscustomobject]@{ Caption = Get-HVCaptionOf -Build $build; BuildNumber = $build; ProductType = $W.ProductType
        FreePhysicalMemory = [int64]($W.Ram / 2KB); OperatingSystemSKU = $sku }
}

# The Windows name that goes with a build: 20348 is Server 2022, 26100 is Server 2025, any other build has the plain name.
function global:Get-HVCaptionOf {
    param([string]$Build)
    if ($Build -eq '20348') { return 'Windows Server 2022 Datacenter' }
    if ($Build -eq '26100') { return 'Windows Server 2025 Datacenter' }
    return 'Windows Server Datacenter'
}

# Win32_ComputerSystem of this host, or of a node ($Node, its full name $Fqdn). A node gives its computer name (Name) and its
# host name (DNSHostName): the first part of its full name, or its world key ComputerName (a network name of a cluster role
# that a node of another name answers); its host name is that name in small letters, or its world key HostName.
function global:Get-HVCimComputer {
    param($Node, [string]$Fqdn = '')
    $W = $global:HVWorld
    if ($Node) {
        $name = ($Fqdn -split '\.')[0].ToUpper()
        if ($Node.ComputerName) { $name = "$($Node.ComputerName)" }
        $dns = $name.ToLower()
        if ($Node.HostName) { $dns = "$($Node.HostName)" }
        return [pscustomobject]@{ Manufacturer = 'Dell Inc.'; Model = 'PowerEdge R760'; PartOfDomain = $true; Domain = 'corp.example'
            HypervisorPresent = $true; NumberOfLogicalProcessors = $Node.Cap.Lp; TotalPhysicalMemory = $Node.Cap.Mem
            Name = $name; DNSHostName = $dns }
    }
    return [pscustomobject]@{ Manufacturer = 'Dell Inc.'; Model = 'PowerEdge R740'; PartOfDomain = $W.PartOfDomain; Domain = 'corp.example'
        HypervisorPresent = $W.Hypervisor; NumberOfLogicalProcessors = $W.Cpus; TotalPhysicalMemory = $W.Ram }
}

function global:Get-HVCimProcessor {
    param($Node)
    $W = $global:HVWorld
    if ($Node) {
        $c = $Node.Cap
        return (1..2 | ForEach-Object { [pscustomobject]@{ Name = $c.Cpu; Description = $c.CpuId; Manufacturer = $c.Vendor; NumberOfCores = $c.Cores } })
    }
    $h = $W.HostCpu
    $row = [pscustomobject]@{ VirtualizationFirmwareEnabled = $true; SecondLevelAddressTranslationExtensions = $true
        Name = $h.Cpu; Description = $h.CpuId; Manufacturer = $h.Vendor; NumberOfCores = $h.Cores }
    return @($row, $row)
}

# What one node of the cluster answers when it is asked itself which cluster it is a node of (phase 2 asks every node
# under its full name). World key Says of the node (Set-HVNodeSays in World.Cluster.ps1): not set, it confirms: the answer
# is the cluster of the world, as for any other computer. A text: it names that cluster ('' = it names none). An error
# (New-HVCimError): the question fails with it.
function global:Get-HVNodeOwnCluster {
    param($Node)
    if (-not $Node.ContainsKey('Says')) { return (Get-HVCimOther -ClassName 'MSCluster_Cluster') }
    if ($Node.Says -is [System.Management.Automation.ErrorRecord]) { throw $Node.Says }
    return [pscustomobject]@{ Name = "$($Node.Says)"; Fqdn = '' }
}

# What a cluster answers itself over a session to the full name of its account (Set-HVClusterSelf): the read fails with
# its Throws; an entry without a Name answers with the world's cluster; else MSCluster_Cluster is its Name (and that full
# name), and MSCluster_Node its Nodes.
function global:Get-HVClusterSelf {
    param($Entry, [string]$Fqdn, [string]$ClassName)
    if ($Entry.Throws) { throw $Entry.Throws }
    if (-not $Entry.ContainsKey('Name')) { return (Get-HVCimOther -ClassName $ClassName) }
    if ($ClassName -eq 'MSCluster_Cluster') { return [pscustomobject]@{ Name = $Entry.Name; Fqdn = $Fqdn } }
    foreach ($x in @($Entry.Nodes)) { [pscustomobject]@{ Name = $x.Name; State = [uint32]$x.State } }
}

# Win32_ComputerSystem under the full name of a cluster's account: the node that holds the cluster's name answers with its
# own computer name. Its entry's Owner, else the first node the entry lists, else the first node of the world's cluster.
function global:Get-HVClusterOwner {
    param($Entry)
    $owner = "$($Entry.Owner)"
    if (-not $owner -and @($Entry.Nodes).Count -gt 0) { $owner = "$(@($Entry.Nodes)[0].Name)" }
    if (-not $owner) { $owner = "$(@($global:HVWorld.Cluster.Nodes)[0].Name)" }
    return [pscustomobject]@{ Name = $owner; DNSHostName = $owner.ToLower(); PartOfDomain = $true; Domain = 'corp.example' }
}

# New-CimSession: a session that carries what it was asked for (the computer, the way to sign in, the time-out), kept in
# $W.CimSessions in the order they were made. A session that demands Kerberos cannot be made to a node whose world key
# NoKerberos holds an error (Set-HVNodeUnasked -Kind Kerberos), nor to a cluster whose entry holds one (Set-HVClusterSelf):
# it fails with that error. A session that signs in another way is still made to it, as one that falls back to NTLM would
# be. World key CimSessionGone: no session is handed back.
function global:New-HVCimSession {
    param([string[]]$ComputerName, [string]$Authentication, $OperationTimeoutSec)
    $W = $global:HVWorld
    $name = "$(@($ComputerName)[0])"
    $node = $W.Nodes[$name.ToLower()]
    if (-not $node -and $W.Clusters) { $node = $W.Clusters[$name.ToLower()] }
    if ($node -and $node.NoKerberos -and $Authentication -eq 'Kerberos') { throw $node.NoKerberos }
    $session = [pscustomobject]@{ Id = $W.CimSessions.Count + 1; ComputerName = $name; Authentication = "$Authentication"
        OperationTimeoutSec = $OperationTimeoutSec; Asked = @(); Removed = $false }
    [void]$W.CimSessions.Add($session)
    if ($W.CimSessionGone) { return }
    return $session
}

# The computer that a CIM read goes to: the computer of its session (-CimSession), or -ComputerName ('' = this host). The
# class read over a session is noted in it (Asked). A session that was removed fails the read, as a real one does.
function global:Get-HVCimTarget {
    param([string]$ComputerName, $CimSession, [string]$ClassName)
    if ($null -eq $CimSession) { return $ComputerName }
    $session = @($CimSession)[0]
    if ($session.Removed) { throw 'The CIM session was removed.' }
    $session.Asked = @($session.Asked) + $ClassName
    return "$($session.ComputerName)"
}

# Remove-CimSession: the session is marked removed. World key CimRemoveThrow: the removal fails with that text afterwards.
function global:Remove-HVCimSession {
    param($CimSession)
    foreach ($s in @($CimSession)) { $s.Removed = $true }
    if ($global:HVWorld.CimRemoveThrow) { throw $global:HVWorld.CimRemoveThrow }
}

# The answer of Get-CimInstance for one class.
function global:Get-HVCim {
    param([string]$ClassName, [string]$ComputerName, [string]$Filter)
    $W = $global:HVWorld
    $cn = "$ComputerName".ToLower()
    $self = ($cn -and $W.Clusters -and $W.Clusters.ContainsKey($cn))
    if ($self -and $ClassName -like 'MSCluster_*') { return (Get-HVClusterSelf -Entry $W.Clusters[$cn] -Fqdn $cn -ClassName $ClassName) }
    if ($self -and $ClassName -eq 'Win32_ComputerSystem') { return (Get-HVClusterOwner -Entry $W.Clusters[$cn]) }
    $node = $null
    if ($cn -and $W.Nodes.ContainsKey($cn)) { $node = $W.Nodes[$cn] }
    if ($node -and $ClassName -eq 'MSCluster_Cluster') { return (Get-HVNodeOwnCluster -Node $node) }
    switch ($ClassName) {
        'Win32_OperatingSystem' { Get-HVCimOs -Node $node }
        'Win32_ComputerSystem' { Get-HVCimComputer -Node $node -Fqdn $cn }
        'Win32_Processor' { Get-HVCimProcessor -Node $node }
        'MSFT_NetAdapter' {
            if ($node) { [pscustomobject]@{ ConnectorPresent = $true; Virtual = $false; MediaConnectState = 1; Speed = $node.Cap.Nic } }
            else { foreach ($x in @($W.HostNics)) { $x } }
        }
        default { Get-HVCimOther -ClassName $ClassName -Filter $Filter }
    }
}

# The cluster service of this server as Win32_Service shows it, from the world key ClusterService: '' (no such
# service), Running, Stopped (a node whose service is stopped, start mode Auto), StoppedManual (stopped, start mode
# Manual) or Disabled (the feature is there, the server is in no cluster).
function global:Get-HVClusterServiceRow {
    $mode = "$($global:HVWorld.ClusterService)"
    if (-not $mode) { return }
    $state = 'Stopped'
    $start = 'Auto'
    if ($mode -eq 'Running') { $state = 'Running' }
    if ($mode -eq 'Disabled') { $start = 'Disabled' }
    if ($mode -eq 'StoppedManual') { $start = 'Manual' }
    return [pscustomobject]@{ Name = 'ClusSvc'; DisplayName = 'Cluster Service'; State = $state; StartMode = $start
        PathName = 'C:\Windows\Cluster\clussvc.exe' }
}

# The management service of Hyper-V as Win32_Service shows it: there when the feature is installed and Windows has
# restarted since the install (world key RoleNotStarted: the feature shows Installed, the role has not started yet).
# It answers only a read that asks for it by name, as the product reads it: a read of all services (what uses a drive
# letter) sees the services a test names itself.
function global:Get-HVRoleServiceRow {
    $W = $global:HVWorld
    if ("$($W.FeatureState)" -ne 'Installed' -or $W.RoleNotStarted) { return }
    return [pscustomobject]@{ Name = 'vmms'; DisplayName = 'Hyper-V Virtual Machine Management'; State = 'Running'; StartMode = 'Auto'
        PathName = 'C:\Windows\system32\vmms.exe' }
}

# The classes that are not about a node.
function global:Get-HVCimOther {
    param([string]$ClassName, [string]$Filter)
    $W = $global:HVWorld
    switch ($ClassName) {
        'MSCluster_Cluster' { if ($W.ClusterCimThrow) { throw $W.ClusterCimThrow }; [pscustomobject]@{ Name = $W.Cluster.Name; Fqdn = $W.Cluster.Fqdn } }
        'MSCluster_Node' { foreach ($x in @($W.Cluster.Nodes)) { [pscustomobject]@{ Name = $x.Name; State = [uint32]$x.State } } }
        'Win32_BIOS' { [pscustomobject]@{ SerialNumber = $W.Serial } }
        'Win32_SCSIController' { [pscustomobject]@{ Name = 'PERC H740P' } }
        'Win32_Volume' { foreach ($x in @($W.CsvVolumes)) { $x } }
        'MSFT_VirtualDisk' { if ($W.StorageCimThrow) { throw 'no storage namespace' }; foreach ($x in @($W.VDisks)) { $x } }
        'MSFT_StorageJob' { foreach ($x in @($W.StorageJobs)) { $x } }
        'DfsrReplicatedFolderConfig' { foreach ($x in @($W.Dfsr)) { $x } }
        'Win32_Share' { foreach ($x in @($W.Shares)) { $x } }
        'Win32_Service' {
            if ($W.ServicesThrow) { throw $W.ServicesThrow }
            foreach ($x in @($W.Services)) { $x }
            Get-HVClusterServiceRow
            if ("$Filter" -match "'vmms'") { Get-HVRoleServiceRow }
        }
        'Win32_PageFileUsage' { [pscustomobject]@{ Name = $W.PageFile } }
        'Win32_LogicalDisk' { [pscustomobject]@{ FreeSpace = [int64]$(if ($null -eq $W.NodeFree) { 200GB } else { $W.NodeFree }) } }
    }
}

# Install-WindowsFeature: what the world looks like afterwards.
function global:Set-HVFeatureInstalled {
    param([string[]]$Name)
    $W = $global:HVWorld
    if (@($Name) -contains 'Hyper-V-PowerShell') { return }
    if ("$($W.RestartNeeded)" -eq 'No') { $W.FeatureState = 'Installed'; $W.Hypervisor = $true }
    elseif ($W.InstalledBeforeRestart) { $W.FeatureState = 'Installed'; $W.RoleNotStarted = $true; $global:HVHidden = 'Get-VMHost' }
    else { $W.FeatureState = 'InstallPending' }
}

function global:Install-HVMocksSystem {
    Mock Get-CimInstance {
        Add-HVCall 'Get-CimInstance'
        $cn = Get-HVCimTarget -ComputerName $ComputerName -CimSession $CimSession -ClassName $ClassName
        Get-HVCim -ClassName $ClassName -ComputerName $cn -Filter $Filter
    }
    Mock New-CimSession {
        Add-HVCall 'New-CimSession'
        New-HVCimSession -ComputerName $ComputerName -Authentication $Authentication -OperationTimeoutSec $OperationTimeoutSec
    }
    Mock Remove-CimSession { Add-HVCall 'Remove-CimSession'; Remove-HVCimSession -CimSession $CimSession }
    Mock Get-WindowsFeature { Add-HVCall 'Get-WindowsFeature'; [pscustomobject]@{ InstallState = $global:HVWorld.FeatureState } }
    Mock Install-WindowsFeature {
        Add-HVCall 'Install-WindowsFeature'
        Set-HVFeatureInstalled -Name $Name
        [pscustomobject]@{ Success = $true; RestartNeeded = $global:HVWorld.RestartNeeded }
    }
    Mock Restart-Computer { Add-HVCall 'Restart-Computer' }
    # The stand-in server runs Windows PowerShell 5.1 (world key Edition = 'Core' for PowerShell 7), and nobody but
    # administrators writes in the folder of the wizard (world key OpenWriters = the names of those who also may).
    Mock Get-PowerShellEdition { if ($global:HVWorld.Edition) { return "$($global:HVWorld.Edition)" }; return 'Desktop' }
    Mock Get-OpenFolderWriters { return @($global:HVWorld.OpenWriters | Where-Object { $_ }) }
}
