# Fixed lists and limits that several parts share.

$script:SkipBusTypes = @('USB', 'SD', 'MMC', 'Virtual', 'File Backed Virtual', 'iSCSI', 'Fibre Channel', 'Spaces')
# The STORAGE list also takes Storage Spaces virtual disks (a RAID 5 built from single drives is
# one): their volumes and free space are local places. A Spaces disk is still never picked by itself.
$script:SkipPlaceBusTypes = @('USB', 'SD', 'MMC', 'Virtual', 'File Backed Virtual', 'iSCSI', 'Fibre Channel')
$script:StorageWhyNot = @()
$script:FirewallRules = @(
    @{ Name = 'HVNode-LiveMigration-TCP-6600'; Port = 6600; Display = 'Hyper-V node: live migration (TCP 6600)' },
    @{ Name = 'HVNode-SMB-TCP-445'; Port = 445; Display = 'Hyper-V node: SMB for live migration (TCP 445)' }
)
$script:LogFile = ''
# The Windows PowerShell modules the script uses, with the commands it needs from each. They come
# with Windows Server; the Hyper-V module comes with the role (or the Hyper-V-PowerShell feature).
$script:RequiredCommands = [ordered]@{
    'Storage'       = @('Get-Disk', 'Get-Partition', 'Get-Volume', 'Initialize-Disk', 'New-Partition', 'Format-Volume', 'Set-Partition')
    'NetAdapter'    = @('Get-NetAdapter', 'Rename-NetAdapter', 'Get-NetAdapterHardwareInfo', 'Get-NetAdapterAdvancedProperty', 'Set-NetAdapterAdvancedProperty')
    'NetTCPIP'      = @('Get-NetIPAddress', 'New-NetIPAddress', 'Get-NetRoute', 'New-NetRoute', 'Get-NetIPInterface', 'Set-NetIPInterface',
        'Test-NetConnection')
    'DnsClient'     = @('Get-DnsClientServerAddress', 'Set-DnsClientServerAddress')
    'NetSecurity'   = @('Get-NetFirewallRule', 'New-NetFirewallRule', 'Enable-NetFirewallRule', 'Get-NetFirewallPortFilter', 'Get-NetFirewallProfile')
    'NetConnection' = @('Get-NetConnectionProfile')
    'CimCmdlets'    = @('Get-CimInstance', 'New-CimSession', 'Remove-CimSession')
    'ServerManager' = @('Get-WindowsFeature', 'Install-WindowsFeature')
}
$script:MaxSwitchPorts = 2
# The smallest place the STORAGE list offers for the VMs (a VM disk grows, the ISO needs room).
$script:MinTargetBytes = [int64]100GB
$script:NoPlaceText = 'No place for the VMs: no NTFS or ReFS volume, free space or empty disk of 100 GB or more qualifies ' +
    '(the "Not listed" lines above say why for each big disk, and what to do). ' +
    'Make a place (iDRAC: Storage > Virtual Disks, or Disk Management), then choose phase 1 again.'
$script:HyperVCommands = @('Get-VMHost', 'Set-VMHost', 'Enable-VMMigration', 'Get-VMSwitch', 'New-VMSwitch', 'Remove-VMSwitch', 'Get-VMNetworkAdapter',
    'New-VM', 'Set-VMProcessor', 'Set-VMFirmware', 'Add-VMDvdDrive', 'Set-VMDvdDrive', 'Get-VMNetworkAdapterVlan', 'Set-VMNetworkAdapterVlan',
    'Get-VMHostSupportedVersion')
# The names Windows' Storage module shows for numbers of MSFT_* storage classes once it is loaded
# (its type data): read through Get-CimNumber, which takes the number when the instance holds one.
$script:CimHealthNames = @{ 'Healthy' = 0; 'Warning' = 1; 'Unhealthy' = 2; 'Unknown' = 5 }
$script:CimUsageNames = @{ 'Unknown' = 0; 'Auto-Select' = 1; 'Manual-Select' = 2; 'Hot Spare' = 3; 'Retired' = 4; 'Journal' = 5 }
$script:CimJobStateNames = @{ 'New' = 2; 'Starting' = 3; 'Running' = 4; 'Suspended' = 5; 'Shutting Down' = 6; 'Completed' = 7
    'Terminated' = 8; 'Killed' = 9; 'Exception' = 10; 'Service' = 11 }
