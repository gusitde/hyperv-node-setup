# Stubs of the Hyper-V cmdlets (global functions with the real parameter names).

function global:Get-VMHost { [CmdletBinding()] param($ComputerName) }
function global:Set-VMHost {
    [CmdletBinding()]
    param($VirtualMachinePath, $VirtualHardDiskPath, $VirtualMachineMigrationAuthenticationType,
        $VirtualMachineMigrationPerformanceOption, $MaximumVirtualMachineMigrations, $UseAnyNetworkForMigration)
}
function global:Enable-VMMigration { [CmdletBinding()] param() }
function global:Get-VMMigrationNetwork { [CmdletBinding()] param($ComputerName) }
function global:Add-VMMigrationNetwork { [CmdletBinding()] param([string]$Subnet) }
function global:Get-VMHostSupportedVersion { [CmdletBinding()] param($ComputerName) }
function global:Remove-VM { [CmdletBinding()] param($Name, $VM, [switch]$Force) }
function global:Start-VM { [CmdletBinding()] param($Name, $VM, $ComputerName) }
function global:Get-VMSwitch { [CmdletBinding()] param($Name, $ComputerName) }
function global:New-VMSwitch {
    [CmdletBinding()]
    param([string]$Name, [string[]]$NetAdapterName, [bool]$AllowManagementOS, [bool]$EnableEmbeddedTeaming)
}
function global:Remove-VMSwitch { [CmdletBinding()] param($Name, [switch]$Force) }
function global:Set-VMNetworkAdapterVlan {
    [CmdletBinding()]
    param([switch]$ManagementOS, $VMNetworkAdapterName, $VMName, [switch]$Access, [switch]$Untagged, $VlanId)
}
function global:Add-VMNetworkAdapter { [CmdletBinding()] param([switch]$ManagementOS, $Name, $SwitchName, [switch]$PassThru) }
function global:Set-VMNetworkAdapterTeamMapping {
    [CmdletBinding()]
    param([switch]$ManagementOS, $VMNetworkAdapterName, $PhysicalNetAdapterName)
}
function global:Remove-VMNetworkAdapterTeamMapping { [CmdletBinding()] param([switch]$ManagementOS, $VMNetworkAdapterName) }
function global:Get-VMNetworkAdapterVlan { [CmdletBinding()] param($VMName, [switch]$ManagementOS, $VMNetworkAdapterName) }
function global:Get-VM { [CmdletBinding()] param($Name, $ComputerName) }
function global:New-VM {
    [CmdletBinding()]
    param([string]$Name, [int]$Generation, [string]$Version, [int64]$MemoryStartupBytes, [string]$Path,
        [string]$NewVHDPath, [uint64]$NewVHDSizeBytes, [string]$SwitchName, [string]$ComputerName)
}
function global:Set-VM {
    [CmdletBinding()]
    param([string]$Name, [bool]$AutomaticCheckpointsEnabled, [string]$CheckpointType, [string]$AutomaticStopAction, $VM, [string]$AutomaticStartAction,
        $AutomaticStartDelay)
}
function global:Set-VMProcessor {
    [CmdletBinding()]
    param([string]$VMName, [int]$Count, [bool]$CompatibilityForMigrationEnabled, [string]$CompatibilityForMigrationMode)
}
function global:Get-VMProcessor { [CmdletBinding()] param([string]$VMName, $VM) }
function global:Add-VMDvdDrive { [CmdletBinding()] param([string]$VMName, [string]$Path) }
function global:Get-VMDvdDrive { [CmdletBinding()] param([string]$VMName) }
function global:Set-VMDvdDrive { [CmdletBinding()] param([string]$VMName, [int]$ControllerNumber, [int]$ControllerLocation, [string]$Path) }
function global:Set-VMFirmware { [CmdletBinding()] param([string]$VMName, [string]$EnableSecureBoot, [string]$SecureBootTemplate, $FirstBootDevice) }
function global:Get-VMFirmware { [CmdletBinding()] param([string]$VMName) }
function global:Get-VMHardDiskDrive { [CmdletBinding()] param([string]$VMName, $VM, $VMSnapshot) }
function global:Get-VMSnapshot { [CmdletBinding()] param([string]$VMName, $VM) }
function global:Get-VMAssignableDevice { [CmdletBinding()] param([string]$VMName, $VM) }
function global:Get-VMGpuPartitionAdapter { [CmdletBinding()] param([string]$VMName, $VM) }
function global:Get-VMNetworkAdapter { [CmdletBinding()] param([string]$VMName, [switch]$ManagementOS, $SwitchName, $VM) }
function global:Get-VMSecurity { [CmdletBinding()] param($VM) }
function global:Get-VHD { [CmdletBinding()] param($ComputerName, $Path) }
