# The finished host: every phase 1 step is done and the test VM VM01 is built. ASCII only.

# The test VM as phase 1 leaves it: off, version 10.0, its disk on V: with a system on it (11 GB written, so step 1.9 has
# nothing to do), an empty DVD drive, and the DVD drive as its first boot device (step 1.8 sets that).
function global:Add-HVReadyVM {
    param($W, [string]$SwitchName = 'ExtSwitch')
    $W.VM = [pscustomobject]@{
        Name = 'VM01'; Version = '10.0'; Generation = 2; State = 'Off'
        ConfigurationLocation = 'V:\Hyper-V'; SnapshotFileLocation = 'V:\Hyper-V'; SmartPagingFilePath = 'V:\Hyper-V'
    }
    $W.ProcCompat = $true
    $W.HardDisks = @([pscustomobject]@{ Path = 'V:\Hyper-V\VM01\Virtual Hard Disks\VM01.vhdx'; DiskNumber = $null })
    $W.Vhds['V:\Hyper-V\VM01\Virtual Hard Disks\VM01.vhdx'] = [pscustomobject]@{ Size = [int64]127GB; FileSize = [int64]11GB }
    $W.Dvds = @([pscustomobject]@{ Path = $null; ControllerNumber = 0; ControllerLocation = 1 })
    $W.BootFirst = $W.Dvds[0]
    $W.Snaps = @()
    $W.VMNics = @([pscustomobject]@{ SwitchName = $SwitchName })
    $W.VMVlan = @([pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 })
}

# The data volume V: on disk 1, the two firewall rules, the host settings, the switch.
function global:Add-HVEndStorage {
    param($W)
    $W.Disks[1].PartitionStyle = 'GPT'
    $W.LetterDisk['V'] = 1
    $W.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic'; PartitionNumber = 1 })
    $W.Volumes['V'] = [pscustomobject]@{
        DriveType = 'Fixed'; Size = 7000000000000; SizeRemaining = 6990000000000; FileSystem = 'NTFS'; FileSystemLabel = 'HyperV-Data'
    }
}

function global:Add-HVEndHost {
    param($W)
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
}

function global:Add-HVEndState {
    param($W)
    Add-HVEndStorage -W $W
    Add-HVEndHost -W $W
    Add-HVReadyVM -W $W
}
