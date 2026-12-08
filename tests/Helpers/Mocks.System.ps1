# Mocks of the operating system: CIM, the server roles, the restart.
#   Install-WindowsFeature  with RestartNeeded 'Yes' (world key, the default) the feature state becomes 'InstallPending';
#                           with 'No' it becomes 'Installed' and the hypervisor is present. For the name
#                           Hyper-V-PowerShell nothing changes: the call is recorded.
# ASCII only.

# The facts of this host, or of a node of the cluster when ComputerName names one.
function global:Get-HVCimOs {
    param($Node)
    $W = $global:HVWorld
    if ($Node) {
        return [pscustomobject]@{ Caption = $Node.Cap.Os; BuildNumber = $Node.Cap.Build; FreePhysicalMemory = [int64]($Node.Cap.Free / 1KB); ProductType = 3 }
    }
    return [pscustomobject]@{ Caption = 'Windows Server 2022 Datacenter'; BuildNumber = '20348'; ProductType = $W.ProductType
        FreePhysicalMemory = [int64]($W.Ram / 2KB) }
}

function global:Get-HVCimComputer {
    param($Node)
    $W = $global:HVWorld
    if ($Node) {
        return [pscustomobject]@{ Manufacturer = 'Dell Inc.'; Model = 'PowerEdge R760'; PartOfDomain = $true; Domain = 'corp.example'
            HypervisorPresent = $true; NumberOfLogicalProcessors = $Node.Cap.Lp; TotalPhysicalMemory = $Node.Cap.Mem }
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

# The answer of Get-CimInstance for one class.
function global:Get-HVCim {
    param([string]$ClassName, [string]$ComputerName)
    $W = $global:HVWorld
    $cn = "$ComputerName".ToLower()
    $node = $null
    if ($cn -and $W.Nodes.ContainsKey($cn)) { $node = $W.Nodes[$cn] }
    switch ($ClassName) {
        'Win32_OperatingSystem' { Get-HVCimOs -Node $node }
        'Win32_ComputerSystem' { Get-HVCimComputer -Node $node }
        'Win32_Processor' { Get-HVCimProcessor -Node $node }
        'MSFT_NetAdapter' {
            if ($node) { [pscustomobject]@{ ConnectorPresent = $true; Virtual = $false; MediaConnectState = 1; Speed = $node.Cap.Nic } }
            else { foreach ($x in @($W.HostNics)) { $x } }
        }
        default { Get-HVCimOther -ClassName $ClassName }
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

# The classes that are not about a node.
function global:Get-HVCimOther {
    param([string]$ClassName)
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
        'Win32_Service' { if ($W.ServicesThrow) { throw $W.ServicesThrow }; foreach ($x in @($W.Services)) { $x }; Get-HVClusterServiceRow }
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
    else { $W.FeatureState = 'InstallPending' }
}

function global:Install-HVMocksSystem {
    Mock Get-CimInstance { Add-HVCall 'Get-CimInstance'; Get-HVCim -ClassName $ClassName -ComputerName $ComputerName }
    Mock Get-WindowsFeature { Add-HVCall 'Get-WindowsFeature'; [pscustomobject]@{ InstallState = $global:HVWorld.FeatureState } }
    Mock Install-WindowsFeature {
        Add-HVCall 'Install-WindowsFeature'
        Set-HVFeatureInstalled -Name $Name
        [pscustomobject]@{ Success = $true; RestartNeeded = $global:HVWorld.RestartNeeded }
    }
    Mock Restart-Computer { Add-HVCall 'Restart-Computer' }
}
