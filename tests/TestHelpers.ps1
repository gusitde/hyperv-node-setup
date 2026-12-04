# Shared stubs, world model and mocks for Setup-HyperVNode.Tests.ps1. ASCII only.
# Windows cmdlets do not exist on macOS: every command the script calls is stubbed
# as a global function with the SAME parameter names, so Pester can mock it.

$global:HVChangingCmdlets = @(
    'Set-Disk', 'Initialize-Disk', 'New-Partition', 'Format-Volume', 'Install-WindowsFeature',
    'Set-VMHost', 'Enable-VMMigration', 'Add-VMMigrationNetwork', 'New-NetFirewallRule',
    'Enable-NetFirewallRule', 'New-VMSwitch', 'New-VM', 'Set-VM', 'Set-VMProcessor',
    'Add-VMDvdDrive', 'Set-VMDvdDrive', 'Set-VMFirmware', 'Restart-Computer', 'Copy-IsoToDataVolume',
    'Rename-NetAdapter', 'Set-NetAdapterAdvancedProperty', 'Set-VMNetworkAdapterVlan', 'Remove-VMSwitch',
    'New-NetIPAddress', 'New-NetRoute', 'Set-NetIPInterface', 'Set-DnsClientServerAddress', 'Set-Partition', 'Add-VMNetworkAdapter')

$global:RealJoinPath = Get-Command -Name Join-Path -CommandType Cmdlet
$global:RealNewItem = Get-Command -Name New-Item -CommandType Cmdlet
$global:RealGetCommand = Get-Command -Name Get-Command -CommandType Cmdlet
$global:RealGetChildItem = Get-Command -Name Get-ChildItem -CommandType Cmdlet
$global:RealRemoveItem = Get-Command -Name Remove-Item -CommandType Cmdlet
$global:RealTestPath = Get-Command -Name Test-Path -CommandType Cmdlet

# ---------------------------------------------------------------- stubs
function global:Get-Disk { [CmdletBinding()] param($Number) }
function global:Get-Partition { [CmdletBinding()] param($DriveLetter, $DiskNumber, $PartitionNumber) }
function global:Set-Partition { [CmdletBinding(SupportsShouldProcess)] param($DiskNumber, $PartitionNumber, $NewDriveLetter) }
function global:Get-Volume { [CmdletBinding()] param($DriveLetter, [Parameter(ValueFromPipeline = $true)]$Partition) process { } }
function global:Set-Disk { [CmdletBinding(SupportsShouldProcess)] param([int]$Number, [bool]$IsOffline, [bool]$IsReadOnly) }
function global:Initialize-Disk { [CmdletBinding(SupportsShouldProcess)] param([int]$Number, [string]$PartitionStyle) }
function global:New-Partition { [CmdletBinding(SupportsShouldProcess)] param([int]$DiskNumber, [switch]$UseMaximumSize, [string]$DriveLetter) }
function global:Format-Volume { [CmdletBinding(SupportsShouldProcess)] param([string]$DriveLetter, $Partition, [string]$FileSystem, [int]$AllocationUnitSize, [string]$NewFileSystemLabel) }
function global:Get-CimInstance { [CmdletBinding()] param([string]$ClassName, [string]$Namespace) }
function global:Get-WindowsFeature { [CmdletBinding()] param([string]$Name) }
function global:Install-WindowsFeature { [CmdletBinding()] param([string[]]$Name, [switch]$IncludeManagementTools) }
function global:Get-VMHost { [CmdletBinding()] param() }
function global:Set-VMHost {
    [CmdletBinding()]
    param($VirtualMachinePath, $VirtualHardDiskPath, $VirtualMachineMigrationAuthenticationType,
        $VirtualMachineMigrationPerformanceOption, $MaximumVirtualMachineMigrations, $UseAnyNetworkForMigration)
}
function global:Enable-VMMigration { [CmdletBinding()] param() }
function global:Get-VMMigrationNetwork { [CmdletBinding()] param() }
function global:Add-VMMigrationNetwork { [CmdletBinding()] param([string]$Subnet) }
function global:Get-NetFirewallRule { [CmdletBinding()] param($Name, [Parameter(ValueFromPipeline = $true)]$InputObject) process { } }
function global:Enable-NetFirewallRule { [CmdletBinding()] param([string]$Name) }
function global:New-NetFirewallRule {
    [CmdletBinding()]
    param([string]$Name, [string]$DisplayName, [string]$Direction, [string]$Protocol, [string]$LocalPort, [string]$Action, [string[]]$Profile)
}
function global:Get-NetFirewallPortFilter { [CmdletBinding()] param([string]$PolicyStore, [string]$Protocol) }
function global:Get-NetFirewallProfile { [CmdletBinding()] param([string]$PolicyStore) }
function global:Get-NetAdapterAdvancedProperty { [CmdletBinding()] param($Name, $RegistryKeyword) }
function global:Remove-VM { [CmdletBinding()] param($Name, [switch]$Force) }
function global:Get-VMSwitch { [CmdletBinding()] param($Name) }
function global:New-VMSwitch {
    [CmdletBinding()]
    param([string]$Name, [string[]]$NetAdapterName, [bool]$AllowManagementOS, [bool]$EnableEmbeddedTeaming)
}
function global:Get-NetAdapter { [CmdletBinding()] param([switch]$Physical, [switch]$IncludeHidden, $Name) }
function global:Get-NetLbfoTeamMember { [CmdletBinding()] param() }
function global:Test-Connection { [CmdletBinding()] param($ComputerName, $Count, [switch]$Quiet) }
function global:Remove-VMSwitch { [CmdletBinding()] param($Name, [switch]$Force) }
function global:Get-NetIPAddress { [CmdletBinding()] param($InterfaceIndex, $InterfaceAlias, [string]$AddressFamily) }
function global:Get-NetAdapterHardwareInfo { [CmdletBinding()] param() }
function global:Rename-NetAdapter { [CmdletBinding()] param($Name, $NewName) }
function global:Set-NetAdapterAdvancedProperty { [CmdletBinding()] param($Name, $RegistryKeyword, $RegistryValue) }
function global:Set-VMNetworkAdapterVlan { [CmdletBinding()] param([switch]$ManagementOS, $VMNetworkAdapterName, $VMName, [switch]$Access, [switch]$Untagged, $VlanId) }
function global:Add-VMNetworkAdapter { [CmdletBinding()] param([switch]$ManagementOS, $Name, $SwitchName) }
function global:Get-VMNetworkAdapterVlan { [CmdletBinding()] param($VMName, [switch]$ManagementOS, $VMNetworkAdapterName) }
function global:New-NetIPAddress { [CmdletBinding()] param($InterfaceIndex, $IPAddress, $PrefixLength) }
function global:New-NetRoute { [CmdletBinding()] param($DestinationPrefix, $InterfaceIndex, $NextHop) }
function global:Get-NetIPInterface { [CmdletBinding()] param($InterfaceIndex, $AddressFamily) }
function global:Set-NetIPInterface { [CmdletBinding()] param($InterfaceIndex, $AddressFamily, $Dhcp) }
function global:Get-DnsClientServerAddress { [CmdletBinding()] param($InterfaceIndex, $AddressFamily) }
function global:Set-DnsClientServerAddress { [CmdletBinding()] param($InterfaceIndex, $ServerAddresses) }
function global:Get-VM { [CmdletBinding()] param($Name) }
function global:New-VM {
    [CmdletBinding()]
    param([string]$Name, [int]$Generation, [string]$Version, [int64]$MemoryStartupBytes, [string]$Path,
        [string]$NewVHDPath, [uint64]$NewVHDSizeBytes, [string]$SwitchName)
}
function global:Set-VM { [CmdletBinding()] param([string]$Name, [bool]$AutomaticCheckpointsEnabled, [string]$CheckpointType, [string]$AutomaticStopAction) }
function global:Set-VMProcessor {
    [CmdletBinding()]
    param([string]$VMName, [int]$Count, [bool]$CompatibilityForMigrationEnabled, [string]$CompatibilityForMigrationMode)
}
function global:Get-VMProcessor { [CmdletBinding()] param([string]$VMName) }
function global:Add-VMDvdDrive { [CmdletBinding()] param([string]$VMName, [string]$Path) }
function global:Get-VMDvdDrive { [CmdletBinding()] param([string]$VMName) }
function global:Set-VMDvdDrive { [CmdletBinding()] param([string]$VMName, [int]$ControllerNumber, [int]$ControllerLocation, [string]$Path) }
function global:Set-VMFirmware { [CmdletBinding()] param([string]$VMName, [string]$EnableSecureBoot, [string]$SecureBootTemplate, $FirstBootDevice) }
function global:Get-VMHardDiskDrive { [CmdletBinding()] param([string]$VMName) }
function global:Get-VMSnapshot { [CmdletBinding()] param([string]$VMName) }
function global:Get-VMAssignableDevice { [CmdletBinding()] param([string]$VMName) }
function global:Get-VMGpuPartitionAdapter { [CmdletBinding()] param([string]$VMName) }
function global:Get-VMNetworkAdapter { [CmdletBinding()] param([string]$VMName, [switch]$ManagementOS, $SwitchName) }
function global:Get-VMHostSupportedVersion { [CmdletBinding()] param() }
function global:Get-NetConnectionProfile { [CmdletBinding()] param() }
function global:Get-NetRoute { [CmdletBinding()] param([string]$DestinationPrefix) }
function global:Test-NetConnection { [CmdletBinding()] param([string]$ComputerName, [int]$Port, [string]$InformationLevel) }
function global:Restart-Computer { [CmdletBinding()] param([switch]$Force) }

# ---------------------------------------------------------------- call log
function global:Add-HVCall { param([string]$Name) [void]$global:HVCalls.Add($Name) }
function global:Get-HVChangeCalls { return @($global:HVCalls | Where-Object { $global:HVChangingCmdlets -contains $_ }) }
function global:Get-HVCallCount { param([string]$Name) return @($global:HVCalls | Where-Object { $_ -eq $Name }).Count }

# ---------------------------------------------------------------- world model
function global:New-HVNic {
    param([string]$Name, [int]$Index, [string]$Desc, [string]$Mac, [string]$Pnp = 'PCI\VEN_8086&DEV_1572')
    return [pscustomobject]@{ Name = $Name; Status = 'Up'; LinkSpeed = '10 Gbps'; ifIndex = $Index; InterfaceDescription = $Desc; PnPDeviceID = $Pnp; MacAddress = $Mac }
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

function global:Add-HVReadyVM {
    param($W, [string]$SwitchName = 'ExtSwitch')
    $W.VM = [pscustomobject]@{
        Name = 'VM01'; Version = '10.0'; State = 'Off'
        ConfigurationLocation = 'V:\Hyper-V'; SnapshotFileLocation = 'V:\Hyper-V'; SmartPagingFilePath = 'V:\Hyper-V'
    }
    $W.ProcCompat = $true
    $W.HardDisks = @([pscustomobject]@{ Path = 'V:\Hyper-V\VM01\Virtual Hard Disks\VM01.vhdx'; DiskNumber = $null })
    $W.Dvds = @([pscustomobject]@{ Path = $null; ControllerNumber = 0; ControllerLocation = 1 })
    $W.Snaps = @()
    $W.VMNics = @([pscustomobject]@{ SwitchName = $SwitchName })
    $W.VMVlan = @([pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 })
}

function global:Add-HVEndState {
    param($W)
    $W.Disks[1].PartitionStyle = 'GPT'
    $W.LetterDisk['V'] = 1
    $W.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic'; PartitionNumber = 1 })
    $W.Volumes['V'] = [pscustomobject]@{ DriveType = 'Fixed'; Size = 7000000000000; FileSystem = 'NTFS'; FileSystemLabel = 'HyperV-Data' }
    $W.FwRules['HVNode-LiveMigration-TCP-6600'] = [pscustomobject]@{ Enabled = 'True' }
    $W.FwRules['HVNode-SMB-TCP-445'] = [pscustomobject]@{ Enabled = 'True' }
    $W.VMHost.VirtualMachinePath = 'V:\Hyper-V'
    $W.VMHost.VirtualHardDiskPath = 'V:\Hyper-V\Virtual Hard Disks'
    $W.VMHost.VirtualMachineMigrationEnabled = $true
    $W.VMHost.VirtualMachineMigrationAuthenticationType = 'Kerberos'
    $W.VMHost.VirtualMachineMigrationPerformanceOption = 'SMB'
    $W.VMHost.UseAnyNetworkForMigration = $false
    $W.MigNets = @([pscustomobject]@{ Subnet = '10.10.50.0/24' })
    $W.Switches = @([pscustomobject]@{ Name = 'ExtSwitch'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Intel X710 #1') })
    Add-HVReadyVM -W $W
}

# Kind: blank (Hyper-V role not installed), running (Hyper-V runs, nothing else set), ended (everything done)
function global:New-HVWorld {
    param([string]$Kind = 'running')
    $w = @{}
    $w.Disks = @(
        (New-HVDisk -Number 0 -Boot $true -System $true -Style 'GPT' -Size 480000000000 -UniqueId 'UID-BOOT'),
        (New-HVDisk -Number 1 -UniqueId 'UID-DATA'))
    $w.LetterDisk = @{ C = 0 }
    $w.DiskParts = @{ 0 = @([pscustomobject]@{ Type = 'System' }, [pscustomobject]@{ Type = 'Basic' }) }
    $w.Volumes = @{}
    $w.PSDrives = @{}
    $w.PageFile = 'C:\pagefile.sys'
    $w.FeatureState = 'Installed'; $w.Hypervisor = $true; $w.PartOfDomain = $true; $w.RestartNeeded = 'Yes'
    $w.ProductType = 3; $w.Cpus = 32; $w.Ram = [int64]256GB
    $w.PortFilters = @(); $w.Serial = 'ABC1234'; $w.FormatFails = 0; $w.VhdExists = $false; $w.VhdStuck = $false; $w.Vlan = @{}; $w.PortsBlocked = @(); $w.FwProfiles = @()
    $w.VMHost = [pscustomobject]@{
        VirtualMachinePath = 'C:\ProgramData\Microsoft\Windows\Hyper-V'
        VirtualHardDiskPath = 'C:\Users\Public\Documents\Hyper-V\Virtual Hard Disks'
        VirtualMachineMigrationEnabled = $false; VirtualMachineMigrationAuthenticationType = 'CredSSP'
        VirtualMachineMigrationPerformanceOption = 'TCPIP'; MaximumVirtualMachineMigrations = 2; UseAnyNetworkForMigration = $true
    }
    $w.MigNets = @()
    $w.FwRules = @{}
    $w.PortsClosed = @()
    $w.Switches = @()
    $w.Adapters = @(
        (New-HVNic -Name 'Port1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'),
        (New-HVNic -Name 'Port2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
    $w.HwInfo = @(
        [pscustomobject]@{ InterfaceDescription = 'Intel X710 #1'; SegmentNumber = 0; BusNumber = 1; DeviceNumber = 0; FunctionNumber = 0 },
        [pscustomobject]@{ InterfaceDescription = 'Intel X710 #2'; SegmentNumber = 0; BusNumber = 1; DeviceNumber = 0; FunctionNumber = 1 })
    $w.VirtAdapters = @(); $w.Renames = @(); $w.NoIpBack = $false
    $w.VMVlan = @([pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 })
    $w.IPs = @([pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 5 }, [pscustomobject]@{ IPAddress = '192.168.1.10'; InterfaceIndex = 6 })
    $w.Routes = @([pscustomobject]@{ InterfaceIndex = 5; NextHop = '10.10.50.1'; RouteMetric = 10 })
    $w.NoExtraCard = $false; $w.MoveAllIp = $false; $w.ExtraCards = @(); $w.Dfsr = @(); $w.RegChildren = @{}; $w.Shares = @(); $w.Services = @(); $w.Reg = @{}; $w.PartVols = @{}; $w.BootLetters = @(); $w.SetPartitionArgs = ''; $w.MoveIp = $false; $w.NewIpFails = 0; $w.GwBreaksOnVlan = $false; $w.Dhcp = 'Disabled'; $w.HostVlan = @([pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 }); $w.AdvProps = @{}; $w.VlanKeyword = 'VlanID'; $w.Team = @(); $w.HostCards = @(); $w.GwUp = $true; $w.GwBreaks = $false; $w.RenameFail = @()
    $w.Profiles = @()
    $w.Versions = @('8.0', '9.0', '10.0', '11.0', '12.0')
    $w.Delegation = @{ Known = $true; Targets = @('cifs/node1.corp', 'Microsoft Virtual System Migration Service/node1.corp') }
    $w.Reach = $true
    $w.ReadyMode = $false     # true: a fresh VM keeps an empty DVD drive (so a build ends all-PASS)
    $w.VM = $null; $w.ProcCompat = $false; $w.HardDisks = @(); $w.Dvds = @(); $w.Snaps = @(); $w.VMNics = @()
    $w.Assignable = @(); $w.Gpu = @()
    if ($Kind -eq 'blank') { $w.FeatureState = 'Available'; $w.Hypervisor = $false }
    if ($Kind -eq 'ended') { Add-HVEndState -W $w }
    return $w
}

function global:Reset-HV {
    param([string]$Kind = 'running')
    $global:HVCalls = New-Object System.Collections.ArrayList
    $global:HVLines = New-Object System.Collections.ArrayList
    $global:HVPrompts = New-Object System.Collections.ArrayList
    $global:HVAnswers = New-Object System.Collections.Queue
    $global:HVDefaultAnswer = 'YES'
    $global:HVWorld = New-HVWorld -Kind $Kind
    if ($global:HVMapPath -and (Test-Path -LiteralPath $global:HVMapPath)) { [System.IO.File]::Delete($global:HVMapPath) }
    $global:HVMapPath = Join-Path ([System.IO.Path]::GetTempPath()) ('hvmap-' + [guid]::NewGuid().ToString('N') + '.json')
    $global:HVRemote = $false; $global:HVCanReadKey = $false; $global:HVDesktop = $false
    $global:HVKeys = New-Object System.Collections.Queue
}

function global:Set-HVKeys {
    param([string[]]$List)
    foreach ($k in $List) {
        if ($k -eq 'Enter') { $global:HVKeys.Enqueue([pscustomobject]@{ Key = 'Enter'; KeyChar = [char]13 }) }
        elseif ($k -eq 'Esc') { $global:HVKeys.Enqueue([pscustomobject]@{ Key = 'Escape'; KeyChar = [char]27 }) }
        else { $global:HVKeys.Enqueue([pscustomobject]@{ Key = ('D' + $k); KeyChar = [char]$k }) }
    }
}

function global:Set-HVAnswers { param([string[]]$List) foreach ($a in $List) { $global:HVAnswers.Enqueue($a) } }

function global:Get-HVExit { param($Out) return [int]@($Out)[-1] }

# ---------------------------------------------------------------- mocks (called from BeforeEach)
function global:Install-HVMocks {
    # script-internal functions
    Mock Test-IsAdmin { $true }
    Mock Get-ChildItem {
        $a = @{}
        if ($null -ne $Path) { $a.Path = $Path }
        if ($null -ne $LiteralPath) { $a.LiteralPath = $LiteralPath }
        if ($null -ne $Filter) { $a.Filter = $Filter }
        & $global:RealGetChildItem @a
    }
    Mock Get-ChildItem { Add-HVCall 'Get-ChildItem'; if ($global:HVWorld.RegChildren.ContainsKey("$LiteralPath")) { foreach ($x in @($global:HVWorld.RegChildren["$LiteralPath"])) { $x } } } -ParameterFilter { "$LiteralPath" -like 'HKLM:*' }
    Mock Get-ItemProperty { Add-HVCall 'Get-ItemProperty'; if ($global:HVWorld.Reg.ContainsKey("$LiteralPath")) { $global:HVWorld.Reg["$LiteralPath"] } }
    Mock Test-DesktopDialog { $global:HVDesktop }
    Mock Test-CanReadKey { $global:HVCanReadKey }
    Mock Test-RemoteSession { $global:HVRemote }
    Mock Get-PortMapPath { $global:HVMapPath }
    Mock Read-Key { Add-HVCall 'Read-Key'; $global:HVKeys.Dequeue() }
    Mock Test-Connection { Add-HVCall 'Test-Connection'; $global:HVWorld.GwUp }
    Mock Get-NetLbfoTeamMember { Add-HVCall 'Get-NetLbfoTeamMember'; foreach ($x in @($global:HVWorld.Team)) { $x } }
    Mock Remove-VMSwitch {
        Add-HVCall 'Remove-VMSwitch'
        $W = $global:HVWorld
        $W.Switches = @($W.Switches | Where-Object { $_.Name -ne $Name })
        $W.VirtAdapters = @($W.VirtAdapters | Where-Object { $_.Name -notlike "vEthernet ($Name)*" })
        $W.IPs = @($W.IPs | Where-Object { [int]$_.InterfaceIndex -ne 99 })
    }
    Mock Test-CanAsk { $true }
    Mock Show-IsoDialog { Add-HVCall 'Show-IsoDialog'; '' }
    Mock Get-AnswersPath { $global:HVAnswersPath }
    Mock Get-DelegationTargets { $global:HVWorld.Delegation }
    Mock Test-InboundPortOpen {
        Add-HVCall 'Test-InboundPortOpen'
        if ($global:HVWorld.PortsBlocked -contains $Port) { return 'blocked' }
        if ($global:HVWorld.PortsClosed -contains $Port) { return 'closed' }
        return 'open'
    }
    Mock Copy-IsoToDataVolume { Add-HVCall 'Copy-IsoToDataVolume'; 'V:\ISO\' + [System.IO.Path]::GetFileName($Source) }
    Mock Read-Answer {
        Add-HVCall 'Read-Answer'
        [void]$global:HVPrompts.Add($Prompt)
        if ($global:HVAnswers.Count -gt 0) { return [string]$global:HVAnswers.Dequeue() }
        return [string]$global:HVDefaultAnswer
    }
    Mock Write-Line { [void]$global:HVLines.Add("$Status $Text") }
    Mock Write-Section { }
    Mock Write-Table { }
    Mock Write-Host { }
    # macOS cannot join a path on the drive V: (no such PSDrive); Windows can
    Mock Join-Path { & $global:RealJoinPath -Path $Path -ChildPath $ChildPath }
    Mock Join-Path { "$Path\$ChildPath" } -ParameterFilter { "$Path" -match '^[A-Za-z]:\\' }
    Mock Remove-Item { & $global:RealRemoveItem -LiteralPath $LiteralPath -Force:$Force }
    Mock Remove-Item { Add-HVCall 'Remove-Item'; if (-not $global:HVWorld.VhdStuck) { $global:HVWorld.VhdExists = $false } } -ParameterFilter { "$LiteralPath" -match '^[A-Za-z]:\\' }
    Mock Test-Path {
        $a = @{}
        if ($null -ne $LiteralPath) { $a.LiteralPath = $LiteralPath }
        if ($null -ne $Path) { $a.Path = $Path }
        if ($null -ne $PathType) { $a.PathType = $PathType }
        & $global:RealTestPath @a
    }
    Mock Test-Path { $global:HVWorld.VhdExists } -ParameterFilter { "$LiteralPath" -match '^[A-Za-z]:\\.*\.vhdx$' }
    Mock New-Item { & $global:RealNewItem -ItemType $ItemType -Path $Path }
    Mock New-Item { Add-HVCall 'New-Item' } -ParameterFilter { "$Path" -match '^[A-Za-z]:\\' }
    Mock Get-PSDrive { Add-HVCall 'Get-PSDrive'; if ($global:HVWorld.PSDrives.ContainsKey("$Name")) { $global:HVWorld.PSDrives["$Name"] } }

    # disks and volumes
    Mock Get-Disk {
        Add-HVCall 'Get-Disk'
        $d = @($global:HVWorld.Disks)
        if ($null -ne $Number) { $d = @($d | Where-Object { $_.Number -eq $Number }) }
        foreach ($x in $d) { $x }
    }
    Mock Get-Partition {
        Add-HVCall 'Get-Partition'
        $W = $global:HVWorld
        if ($null -ne $DriveLetter) {
            $l = "$DriveLetter".ToUpper()
            if ($W.LetterDisk.ContainsKey($l)) { [pscustomobject]@{ DriveLetter = $l; DiskNumber = [int]$W.LetterDisk[$l]; Type = 'Basic'; PartitionNumber = 1; IsBoot = ($W.BootLetters -contains $l); IsSystem = $false } }
        }
        elseif ($null -ne $DiskNumber) {
            if ($W.DiskParts.ContainsKey([int]$DiskNumber)) {
                foreach ($p in $W.DiskParts[[int]$DiskNumber]) { if ($null -eq $PartitionNumber -or [int]$p.PartitionNumber -eq [int]$PartitionNumber) { $p } }
            }
        }
    }
    Mock Get-Volume {
        Add-HVCall 'Get-Volume'
        if ($null -ne $Partition) {
            $l = "$($Partition.DriveLetter)".ToUpper()
            if ($l -and $global:HVWorld.Volumes.ContainsKey($l)) { $global:HVWorld.Volumes[$l] }
            elseif ($Partition.PSObject.Properties['VolumeKey'] -and $global:HVWorld.PartVols.ContainsKey("$($Partition.VolumeKey)")) { $global:HVWorld.PartVols["$($Partition.VolumeKey)"] }
            return
        }
        $l = "$DriveLetter".ToUpper()
        if ($global:HVWorld.Volumes.ContainsKey($l)) { $global:HVWorld.Volumes[$l] }
    }
    Mock Set-Partition {
        Add-HVCall 'Set-Partition'
        $W = $global:HVWorld
        $W.SetPartitionArgs = "$DiskNumber/$PartitionNumber/$NewDriveLetter"
    }
    Mock Set-Disk { Add-HVCall 'Set-Disk' }
    Mock Initialize-Disk { Add-HVCall 'Initialize-Disk' }
    Mock New-Partition { Add-HVCall 'New-Partition'; [pscustomobject]@{ DiskNumber = $DiskNumber; PartitionNumber = 1; DriveLetter = $DriveLetter } }
    Mock Format-Volume {
        Add-HVCall 'Format-Volume'
        if ($null -ne $Partition) { Add-HVCall 'Format-Volume:Partition' }
        if ($global:HVWorld.FormatFails -gt 0) { $global:HVWorld.FormatFails--; throw 'No MSFT_Volume objects found' }
    }
    Mock Start-Sleep { Add-HVCall "Start-Sleep:$Seconds" }

    # operating system facts
    Mock Get-CimInstance {
        Add-HVCall 'Get-CimInstance'
        $W = $global:HVWorld
        switch ($ClassName) {
            'Win32_OperatingSystem' { [pscustomobject]@{ Caption = 'Windows Server 2022 Datacenter'; BuildNumber = '20348'; ProductType = $W.ProductType } }
            'Win32_ComputerSystem' { [pscustomobject]@{ Manufacturer = 'Dell Inc.'; Model = 'PowerEdge R740'; PartOfDomain = $W.PartOfDomain; Domain = 'corp.example'; HypervisorPresent = $W.Hypervisor; NumberOfLogicalProcessors = $W.Cpus; TotalPhysicalMemory = $W.Ram } }
            'Win32_BIOS' { [pscustomobject]@{ SerialNumber = $W.Serial } }
            'Win32_SCSIController' { [pscustomobject]@{ Name = 'PERC H740P' } }
            'Win32_Processor' { [pscustomobject]@{ VirtualizationFirmwareEnabled = $true; SecondLevelAddressTranslationExtensions = $true } }
            'DfsrReplicatedFolderConfig' { foreach ($x in @($W.Dfsr)) { $x } }
            'Win32_Share' { foreach ($x in @($W.Shares)) { $x } }
            'Win32_Service' { foreach ($x in @($W.Services)) { $x } }
            'Win32_PageFileUsage' { [pscustomobject]@{ Name = $W.PageFile } }
        }
    }

    # Hyper-V role and host
    Mock Get-WindowsFeature { Add-HVCall 'Get-WindowsFeature'; [pscustomobject]@{ InstallState = $global:HVWorld.FeatureState } }
    Mock Install-WindowsFeature { Add-HVCall 'Install-WindowsFeature'; [pscustomobject]@{ Success = $true; RestartNeeded = $global:HVWorld.RestartNeeded } }
    Mock Get-VMHost { Add-HVCall 'Get-VMHost'; $global:HVWorld.VMHost }
    Mock Set-VMHost {
        Add-HVCall 'Set-VMHost'
        $h = $global:HVWorld.VMHost
        if ($null -ne $VirtualMachinePath) { $h.VirtualMachinePath = $VirtualMachinePath }
        if ($null -ne $VirtualHardDiskPath) { $h.VirtualHardDiskPath = $VirtualHardDiskPath }
        if ($null -ne $VirtualMachineMigrationAuthenticationType) { $h.VirtualMachineMigrationAuthenticationType = $VirtualMachineMigrationAuthenticationType }
        if ($null -ne $VirtualMachineMigrationPerformanceOption) { $h.VirtualMachineMigrationPerformanceOption = $VirtualMachineMigrationPerformanceOption }
        if ($null -ne $MaximumVirtualMachineMigrations) { $h.MaximumVirtualMachineMigrations = $MaximumVirtualMachineMigrations }
        if ($null -ne $UseAnyNetworkForMigration) { $h.UseAnyNetworkForMigration = $UseAnyNetworkForMigration }
    }
    Mock Enable-VMMigration { Add-HVCall 'Enable-VMMigration'; $global:HVWorld.VMHost.VirtualMachineMigrationEnabled = $true }
    Mock Get-VMMigrationNetwork { Add-HVCall 'Get-VMMigrationNetwork'; foreach ($n in @($global:HVWorld.MigNets)) { $n } }
    Mock Add-VMMigrationNetwork { Add-HVCall 'Add-VMMigrationNetwork'; $global:HVWorld.MigNets = @($global:HVWorld.MigNets) + [pscustomobject]@{ Subnet = $Subnet } }
    Mock Get-VMHostSupportedVersion { Add-HVCall 'Get-VMHostSupportedVersion'; foreach ($v in $global:HVWorld.Versions) { [pscustomobject]@{ Version = [version]$v } } }

    # firewall and network
    Mock Get-NetFirewallRule {
        Add-HVCall 'Get-NetFirewallRule'
        if ($null -ne $InputObject) { $InputObject.Rule }
        elseif ($global:HVWorld.FwRules.ContainsKey($Name)) { $global:HVWorld.FwRules[$Name] }
    }
    Mock Enable-NetFirewallRule { Add-HVCall 'Enable-NetFirewallRule'; $global:HVWorld.FwRules[$Name] = [pscustomobject]@{ Enabled = 'True' } }
    Mock New-NetFirewallRule { Add-HVCall 'New-NetFirewallRule'; $global:HVWorld.FwRules[$Name] = [pscustomobject]@{ Enabled = 'True' } }
    Mock Get-NetFirewallPortFilter { Add-HVCall 'Get-NetFirewallPortFilter'; foreach ($x in @($global:HVWorld.PortFilters)) { $x } }
    Mock Get-NetFirewallProfile { Add-HVCall 'Get-NetFirewallProfile'; foreach ($x in @($global:HVWorld.FwProfiles)) { $x } }
    Mock Get-NetAdapterAdvancedProperty {
        Add-HVCall 'Get-NetAdapterAdvancedProperty'
        $W = $global:HVWorld
        if ($W.AdvProps.ContainsKey("$Name")) { foreach ($x in @($W.AdvProps["$Name"])) { $x } }
        elseif ($W.Vlan.ContainsKey("$Name")) { [pscustomobject]@{ RegistryKeyword = $W.VlanKeyword; DisplayName = 'VLAN ID'; RegistryValue = @($W.Vlan["$Name"]) } }
    }
    Mock Remove-VM { Add-HVCall 'Remove-VM'; $global:HVWorld.VM = $null }
    Mock Get-NetAdapter {
        Add-HVCall 'Get-NetAdapter'
        $a = @($global:HVWorld.Adapters)
        if (-not $Physical) { $a = $a + @($global:HVWorld.VirtAdapters) }
        if ($null -ne $Name) { $a = @($a | Where-Object { $_.Name -eq $Name }) }
        foreach ($x in $a) { $x }
    }
    Mock Get-NetIPAddress {
        Add-HVCall 'Get-NetIPAddress'
        $a = @($global:HVWorld.IPs)
        if ($null -ne $InterfaceAlias) { $a = @($a | Where-Object { $_.PSObject.Properties['Alias'] -and $_.Alias -eq $InterfaceAlias }) }
        elseif ($null -ne $InterfaceIndex) { $a = @($a | Where-Object { [int]$_.InterfaceIndex -eq [int]$InterfaceIndex }) }
        foreach ($x in $a) { $x }
    }
    Mock Get-NetAdapterHardwareInfo { Add-HVCall 'Get-NetAdapterHardwareInfo'; foreach ($x in @($global:HVWorld.HwInfo)) { $x } }
    Mock Rename-NetAdapter {
        Add-HVCall 'Rename-NetAdapter'
        $W = $global:HVWorld
        $W.Renames = @($W.Renames) + "$Name->$NewName"
        if ($W.RenameFail -contains $NewName) { throw "rename to $NewName refused" }
        foreach ($x in @($W.Adapters)) { if ($x.Name -eq $Name) { $x.Name = $NewName } }
    }
    Mock Set-NetAdapterAdvancedProperty { Add-HVCall 'Set-NetAdapterAdvancedProperty'; $global:HVWorld.Vlan["$Name"] = "$RegistryValue" }
    Mock Set-VMNetworkAdapterVlan {
        Add-HVCall 'Set-VMNetworkAdapterVlan'
        if ($VMName) { $global:HVWorld.VMVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = [int]$VlanId }) }
        elseif ($ManagementOS -and $Untagged) { $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 }) }
        elseif ($ManagementOS) { $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = [int]$VlanId }); if ($global:HVWorld.GwBreaksOnVlan) { $global:HVWorld.GwUp = $false } }
    }
    Mock Get-VMNetworkAdapterVlan {
        Add-HVCall 'Get-VMNetworkAdapterVlan'
        if ($ManagementOS) { foreach ($x in @($global:HVWorld.HostVlan)) { $x } } else { foreach ($x in @($global:HVWorld.VMVlan)) { $x } }
    }
    Mock Add-VMNetworkAdapter {
        Add-HVCall 'Add-VMNetworkAdapter'
        $W = $global:HVWorld
        $W.ExtraCards = @($W.ExtraCards) + "$Name on $SwitchName"
        if (-not $W.NoExtraCard) { $W.VirtAdapters = @($W.VirtAdapters) + (New-HVNic -Name ("vEthernet ($Name)") -Index (60 + @($W.ExtraCards).Count) -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-60' -Pnp 'ROOT\VMS_MP') }
    }
    Mock Get-NetIPInterface { Add-HVCall 'Get-NetIPInterface'; [pscustomobject]@{ Dhcp = $global:HVWorld.Dhcp } }
    Mock Set-NetIPInterface { Add-HVCall 'Set-NetIPInterface'; $global:HVWorld.Dhcp = 'Enabled' }
    Mock New-NetIPAddress { Add-HVCall 'New-NetIPAddress'; if ($global:HVWorld.NewIpFails -gt 0) { $global:HVWorld.NewIpFails--; return }; $global:HVWorld.IPs = @($global:HVWorld.IPs) + [pscustomobject]@{ IPAddress = $IPAddress; InterfaceIndex = [int]$InterfaceIndex } }
    Mock New-NetRoute { Add-HVCall 'New-NetRoute'; $global:HVWorld.Routes = @($global:HVWorld.Routes) + [pscustomobject]@{ InterfaceIndex = [int]$InterfaceIndex; NextHop = $NextHop; RouteMetric = 10 } }
    Mock Get-DnsClientServerAddress { Add-HVCall 'Get-DnsClientServerAddress'; [pscustomobject]@{ ServerAddresses = @('10.10.50.2') } }
    Mock Set-DnsClientServerAddress { Add-HVCall 'Set-DnsClientServerAddress' }
    Mock Get-NetRoute { Add-HVCall 'Get-NetRoute'; foreach ($x in @($global:HVWorld.Routes)) { $x } }
    Mock Get-NetConnectionProfile { Add-HVCall 'Get-NetConnectionProfile'; foreach ($x in @($global:HVWorld.Profiles)) { $x } }
    Mock Test-NetConnection { Add-HVCall 'Test-NetConnection'; $global:HVWorld.Reach }
    Mock Get-VMSwitch {
        Add-HVCall 'Get-VMSwitch'
        $s = @($global:HVWorld.Switches)
        if ($null -ne $Name) { $s = @($s | Where-Object { $_.Name -eq $Name }) }
        foreach ($x in $s) { $x }
    }
    Mock New-VMSwitch {
        Add-HVCall 'New-VMSwitch'
        $W = $global:HVWorld
        $W.Switches = @($W.Switches) + [pscustomobject]@{ Name = $Name; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() }
        if ($AllowManagementOS) {
            $W.VirtAdapters = @($W.VirtAdapters) + (New-HVNic -Name ('vEthernet (' + $Name + ')') -Index 99 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-99' -Pnp 'ROOT\VMS_MP')
            $W.HostCards = @([pscustomobject]@{ Name = $Name })
            if (-not $W.NoIpBack) {
                foreach ($n in @($NetAdapterName)) {
                    $nic = @($W.Adapters | Where-Object { $_.Name -eq $n }) | Select-Object -First 1
                    if ($nic) { foreach ($ip in @($W.IPs | Where-Object { [int]$_.InterfaceIndex -eq [int]$nic.ifIndex })) {
                            $W.IPs = @($W.IPs) + [pscustomobject]@{ IPAddress = $ip.IPAddress; InterfaceIndex = 99 } } }
                }
            }
            if ($W.GwBreaks) { $W.GwUp = $false }
            if ($W.MoveAllIp) {
                foreach ($n2 in @($NetAdapterName)) {
                    $nic2 = @($W.Adapters | Where-Object { $_.Name -eq $n2 }) | Select-Object -First 1
                    if ($nic2) {
                        $W.IPs = @($W.IPs | Where-Object { [int]$_.InterfaceIndex -ne [int]$nic2.ifIndex })
                        $W.Routes = @($W.Routes | Where-Object { [int]$_.InterfaceIndex -ne [int]$nic2.ifIndex })
                    }
                }
            }
            if ($W.MoveIp) {
                $first = @($W.Adapters | Where-Object { $_.Name -eq @($NetAdapterName)[0] }) | Select-Object -First 1
                if ($first) {
                    $W.IPs = @($W.IPs | Where-Object { [int]$_.InterfaceIndex -ne [int]$first.ifIndex })
                    $W.Routes = @($W.Routes | Where-Object { [int]$_.InterfaceIndex -ne [int]$first.ifIndex })
                }
            }
        }
    }

    # the VM
    Mock Get-VM {
        Add-HVCall 'Get-VM'
        $v = $global:HVWorld.VM
        if ($v -and ($null -eq $Name -or $v.Name -eq $Name)) { $v }
    }
    Mock New-VM {
        Add-HVCall 'New-VM'
        $W = $global:HVWorld
        $W.VM = [pscustomobject]@{ Name = $Name; Version = $Version; State = 'Off'; ConfigurationLocation = $Path; SnapshotFileLocation = $Path; SmartPagingFilePath = $Path }
        $W.HardDisks = @([pscustomobject]@{ Path = $NewVHDPath; DiskNumber = $null })
        $W.VMNics = @([pscustomobject]@{ SwitchName = $SwitchName })
        $W.Dvds = @(); $W.Snaps = @(); $W.ProcCompat = $false; $W.VhdExists = $true
    }
    Mock Set-VM { Add-HVCall 'Set-VM' }
    Mock Set-VMProcessor { Add-HVCall 'Set-VMProcessor'; if ($CompatibilityForMigrationEnabled) { $global:HVWorld.ProcCompat = $true } }
    Mock Get-VMProcessor { Add-HVCall 'Get-VMProcessor'; [pscustomobject]@{ CompatibilityForMigrationEnabled = $global:HVWorld.ProcCompat } }
    Mock Add-VMDvdDrive {
        Add-HVCall 'Add-VMDvdDrive'
        $p = $Path; if ($global:HVWorld.ReadyMode) { $p = $null }
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = $p; ControllerNumber = 0; ControllerLocation = 1 })
    }
    Mock Get-VMDvdDrive { Add-HVCall 'Get-VMDvdDrive'; foreach ($x in @($global:HVWorld.Dvds)) { $x } }
    Mock Set-VMDvdDrive {
        Add-HVCall 'Set-VMDvdDrive'
        $global:HVWorld.Dvds = @($global:HVWorld.Dvds | ForEach-Object { [pscustomobject]@{ Path = $null; ControllerNumber = $_.ControllerNumber; ControllerLocation = $_.ControllerLocation } })
    }
    Mock Set-VMFirmware { Add-HVCall 'Set-VMFirmware' }
    Mock Get-VMHardDiskDrive { Add-HVCall 'Get-VMHardDiskDrive'; foreach ($x in @($global:HVWorld.HardDisks)) { $x } }
    Mock Get-VMSnapshot { Add-HVCall 'Get-VMSnapshot'; foreach ($x in @($global:HVWorld.Snaps)) { $x } }
    Mock Get-VMAssignableDevice { Add-HVCall 'Get-VMAssignableDevice'; foreach ($x in @($global:HVWorld.Assignable)) { $x } }
    Mock Get-VMGpuPartitionAdapter { Add-HVCall 'Get-VMGpuPartitionAdapter'; foreach ($x in @($global:HVWorld.Gpu)) { $x } }
    Mock Get-VMNetworkAdapter {
        Add-HVCall 'Get-VMNetworkAdapter'
        if ($ManagementOS) { foreach ($x in @($global:HVWorld.HostCards)) { $x } } else { foreach ($x in @($global:HVWorld.VMNics)) { $x } }
    }
    Mock Restart-Computer { Add-HVCall 'Restart-Computer' }
}

# A config for direct Invoke-Setup / Get-ReadinessReport calls. Source stays 'command line and defaults'
# (anything but 'questions', so the wizard does not run).
function global:New-HVCfg {
    param([hashtable]$Extra = @{})
    $v = [ordered]@{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); VMName = 'VM01' }
    foreach ($k in $Extra.Keys) { $v[$k] = $Extra[$k] }
    return (New-NodeConfig -Values $v)
}

function global:New-HVIso {
    param([string]$Dir, [string]$Name = 'WS2022.iso', [int]$Bytes = 2MB)
    $p = Join-Path $Dir $Name
    [System.IO.File]::WriteAllBytes($p, (New-Object byte[] $Bytes))
    return $p
}

# Hides one command from Get-Command (a missing PowerShell module command).
function global:Hide-HVCommand {
    param([string]$Name)
    Mock Get-Command { & $global:RealGetCommand -Name $Name -ErrorAction SilentlyContinue }
    Mock Get-Command { $null } -ParameterFilter { $Name -eq $global:HVHidden }
    $global:HVHidden = $Name
}

function global:Enable-HVMarking {
    param([string[]]$Keys = @('1', 'Enter'), [switch]$NoStorage)
    $global:HVCanReadKey = $true
    if (-not $NoStorage) { Set-HVKeys @('1', 'Enter') }   # the STORAGE list comes first in the wizard (one candidate: the RAW disk)
    Set-HVKeys $Keys
}

# Only Port1 carries a host address (two ports with an address cannot share one switch).
function global:Set-HVOneIp { $global:HVWorld.IPs = @($global:HVWorld.IPs | Where-Object { [int]$_.InterfaceIndex -ne 6 }) }

# A partition with its volume on a disk of the world (letter '' = no letter).
function global:Add-HVPart {
    param($W, [int]$Disk, [int]$Num, [string]$Letter = '', [int64]$Size = 500GB, [int64]$Offset = 1MB, [string]$Type = 'Basic',
        [bool]$Boot = $false, [bool]$Sys = $false, [string]$FS = 'NTFS', [int64]$Free = 400GB, [string]$Label = 'Data')
    $key = "$($Disk):$Num"
    $dl = [char]0
    if ($Letter) { $dl = [char]$Letter }
    $part = [pscustomobject]@{ Type = $Type; PartitionNumber = $Num; DriveLetter = $dl; Offset = $Offset; Size = $Size; IsBoot = $Boot; IsSystem = $Sys; VolumeKey = $key; DiskNumber = $Disk }
    $old = @()
    if ($W.DiskParts.ContainsKey($Disk)) { $old = @($W.DiskParts[$Disk]) }
    $W.DiskParts[$Disk] = $old + $part
    $vol = [pscustomobject]@{ DriveType = 'Fixed'; Size = $Size; SizeRemaining = $Free; FileSystem = $FS; FileSystemLabel = $Label }
    if ($Letter) { $W.Volumes[$Letter] = $vol; $W.LetterDisk[$Letter] = $Disk } else { $W.PartVols[$key] = $vol }
    return $part
}

function global:Get-HVCands { return @(Get-StorageCandidates -Disks @(Get-Disk) -Protected (Get-ProtectedDisks -Disks @(Get-Disk))) }

# Kind: volume (D: on disk 1), free (6 TB free on GPT disk 1), disk (the RAW disk 1, the default)
function global:Set-HVStorage {
    param([string]$Kind)
    $W = $global:HVWorld
    if ($Kind -eq 'volume') { $W.Disks[1].PartitionStyle = 'GPT'; $W.DiskParts[1] = @(); $null = Add-HVPart -W $W -Disk 1 -Num 2 -Letter 'D' }
    if ($Kind -eq 'free') { $W.Disks[1].PartitionStyle = 'GPT'; $W.DiskParts[1] = @(); $W.Disks[1].LargestFreeExtent = [int64]6TB }
}
