# Mocks of the test VM and of the VMs of the cluster nodes. New-VM records Generation and Version; Set-VMFirmware
# records the first boot device in the world (BootFirst) and Get-VMFirmware gives it back as BootOrder[0].Device
# (the disk of the VM while nothing was set). ASCII only.

function global:Install-HVMocksVMReads {
    Mock Get-VM {
        Add-HVCall 'Get-VM'
        $W = $global:HVWorld
        if ($ComputerName) { Get-HVNodeVMs -ComputerName $ComputerName -Name $Name; return }
        if ($null -ne $W.HostVMs) { foreach ($x in @($W.HostVMs)) { if ($null -eq $Name -or $x.Name -eq $Name) { $x } }; return }
        if ($W.VM -and ($null -eq $Name -or $W.VM.Name -eq $Name)) { $W.VM }
    }
    Mock Get-VMProcessor {
        Add-HVCall 'Get-VMProcessor'
        if ($VM -and $VM.PSObject.Properties['TestCompat']) {
            if ($null -eq $VM.TestCompat) { throw 'cannot read the processor' }
            return [pscustomobject]@{ CompatibilityForMigrationEnabled = $VM.TestCompat }
        }
        [pscustomobject]@{ CompatibilityForMigrationEnabled = $global:HVWorld.ProcCompat }
    }
    Mock Get-VMSecurity { Add-HVCall 'Get-VMSecurity'; [pscustomobject]@{ TpmEnabled = [bool]$VM.TestTpm } }
    Mock Get-VHD {
        Add-HVCall 'Get-VHD'
        $W = $global:HVWorld
        if ($W.Vhds.ContainsKey("$Path")) { $W.Vhds["$Path"] } else { throw "cannot read $Path" }
    }
}

# Get-VM -ComputerName: the VMs of a node (world key VmRowsFail: the node cannot be reached).
function global:Get-HVNodeVMs {
    param([string]$ComputerName, $Name)
    $W = $global:HVWorld
    $cn = "$ComputerName".ToLower()
    if ($W.VmRowsFail -contains $cn) { throw "cannot reach $ComputerName (WinRM)" }
    if (-not $W.Nodes.ContainsKey($cn)) { return }
    foreach ($x in @($W.Nodes[$cn].VMs)) { if ($null -eq $Name -or $x.Name -eq $Name) { $x } }
}

# New-VM: the VM is there afterwards, off, with its new disk and its card on the switch.
function global:Add-HVNewVM {
    param([string]$Name, [string]$Version, [int]$Generation, [string]$Path, [string]$NewVHDPath, [string]$SwitchName)
    $W = $global:HVWorld
    $W.VM = [pscustomobject]@{ Name = $Name; Version = $Version; Generation = $Generation; State = 'Off'
        ConfigurationLocation = $Path; SnapshotFileLocation = $Path; SmartPagingFilePath = $Path }
    $W.HardDisks = @([pscustomobject]@{ Path = $NewVHDPath; DiskNumber = $null })
    $W.VMNics = @([pscustomobject]@{ SwitchName = $SwitchName })
    $W.Dvds = @(); $W.Snaps = @(); $W.ProcCompat = $false; $W.VhdExists = $true; $W.BootFirst = $null
}

function global:Install-HVMocksVM {
    Install-HVMocksVMReads
    Mock New-VM {
        Add-HVCall 'New-VM'
        Add-HVNewVM -Name $Name -Version $Version -Generation $Generation -Path $Path -NewVHDPath $NewVHDPath -SwitchName $SwitchName
    }
    Mock Set-VM { Add-HVCall 'Set-VM' }
    Mock Remove-VM { Add-HVCall 'Remove-VM'; $global:HVWorld.VM = $null }
    Mock Set-VMProcessor { Add-HVCall 'Set-VMProcessor'; if ($CompatibilityForMigrationEnabled) { $global:HVWorld.ProcCompat = $true } }
}

# The device the VM boots from first: the one Set-VMFirmware was given, else the first disk. The world key BootEntry can carry a whole
# first boot entry (BootType, Description, FirmwarePath, Device); it wins over BootFirst until Set-VMFirmware sets a device.
function global:Get-HVBootDevice {
    $W = $global:HVWorld
    if ($null -ne $W.BootFirst) { return $W.BootFirst }
    return (@($W.HardDisks) | Select-Object -First 1)
}

# A test device (TestDrives, TestSnaps ...) on the VM object wins over the world, for a VM of a cluster node.
function global:Get-HVVmItems {
    param($VM, [string]$Property, $Default)
    if ($VM -and $VM.PSObject.Properties[$Property]) { return @($VM.$Property) }
    return @($Default)
}

# The same DVD drives without their ISO.
function global:Get-HVEmptyDrives {
    param($Drives)
    return @($Drives | ForEach-Object { [pscustomobject]@{ Path = $null; ControllerNumber = $_.ControllerNumber; ControllerLocation = $_.ControllerLocation } })
}

function global:Install-HVMocksVMDevices {
    Mock Add-VMDvdDrive {
        Add-HVCall 'Add-VMDvdDrive'
        $p = $Path; if ($global:HVWorld.ReadyMode) { $p = $null }
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = $p; ControllerNumber = 0; ControllerLocation = 1 })
    }
    Mock Get-VMDvdDrive { Add-HVCall 'Get-VMDvdDrive'; foreach ($x in @($global:HVWorld.Dvds)) { $x } }
    Mock Set-VMDvdDrive {
        Add-HVCall 'Set-VMDvdDrive'
        $global:HVWorld.Dvds = @(Get-HVEmptyDrives -Drives $global:HVWorld.Dvds)
    }
    Mock Set-VMFirmware {
        Add-HVCall 'Set-VMFirmware'
        if ($null -ne $FirstBootDevice) {
            $global:HVWorld.BootFirst = $FirstBootDevice
            $global:HVWorld.BootEntry = $null
        }   # $PSBoundParameters is empty in a Mock
    }
    Mock Get-VMFirmware {
        Add-HVCall 'Get-VMFirmware'
        $device = Get-HVBootDevice
        $order = @(); if ($device) { $order = @([pscustomobject]@{ Device = $device }) }
        if ($null -ne $global:HVWorld.BootEntry) { $order = @($global:HVWorld.BootEntry) }
        [pscustomobject]@{ BootOrder = $order }
    }
    Install-HVMocksVMLists
}

function global:Install-HVMocksVMLists {
    Mock Get-VMHardDiskDrive {
        Add-HVCall 'Get-VMHardDiskDrive'
        if ($VMSnapshot) { return @($VMSnapshot.TestDrives) } # the disks that a checkpoint holds
        Get-HVVmItems -VM $VM -Property 'TestDrives' -Default $global:HVWorld.HardDisks
    }
    Mock Get-VMSnapshot { Add-HVCall 'Get-VMSnapshot'; Get-HVVmItems -VM $VM -Property 'TestSnaps' -Default $global:HVWorld.Snaps }
    Mock Get-VMAssignableDevice { Add-HVCall 'Get-VMAssignableDevice'; Get-HVVmItems -VM $VM -Property 'TestDevices' -Default $global:HVWorld.Assignable }
    Mock Get-VMGpuPartitionAdapter { Add-HVCall 'Get-VMGpuPartitionAdapter'; Get-HVVmItems -VM $VM -Property 'TestGpu' -Default $global:HVWorld.Gpu }
    Mock Get-VMNetworkAdapter {
        Add-HVCall 'Get-VMNetworkAdapter'
        if ($VM -and $VM.PSObject.Properties['TestNics']) { foreach ($x in @($VM.TestNics)) { $x }; return }
        if ($ManagementOS) { foreach ($x in @($global:HVWorld.HostCards)) { $x } } else { foreach ($x in @($global:HVWorld.VMNics)) { $x } }
    }
}
