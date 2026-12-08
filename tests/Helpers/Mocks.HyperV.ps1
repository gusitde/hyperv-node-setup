# Mocks of the Hyper-V host: its settings, live migration, the versions it can make. The commands that change
# something change the world (Set-VMHost, Enable-VMMigration, Add-VMMigrationNetwork). ASCII only.

# The node of the cluster that ComputerName names, or $null for this host.
function global:Get-HVNodeOf {
    param($ComputerName)
    $cn = "$ComputerName".ToLower()
    if ($cn -and $global:HVWorld.Nodes.ContainsKey($cn)) { return $global:HVWorld.Nodes[$cn] }
    return $null
}

function global:Install-HVMocksHostSettings {
    Mock Get-VMHost {
        Add-HVCall 'Get-VMHost'
        $node = Get-HVNodeOf -ComputerName $ComputerName
        if ($node) { $node.Host } else { $global:HVWorld.VMHost }
    }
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
}

function global:Install-HVMocksMigration {
    Mock Get-VMMigrationNetwork {
        Add-HVCall 'Get-VMMigrationNetwork'
        $node = Get-HVNodeOf -ComputerName $ComputerName
        if ($node) { foreach ($n in @($node.MigNets)) { $n } } else { foreach ($n in @($global:HVWorld.MigNets)) { $n } }
    }
    Mock Add-VMMigrationNetwork {
        Add-HVCall 'Add-VMMigrationNetwork'
        $global:HVWorld.MigNets = @($global:HVWorld.MigNets) + [pscustomobject]@{ Subnet = $Subnet }
    }
    Mock Get-VMHostSupportedVersion {
        Add-HVCall 'Get-VMHostSupportedVersion'
        $node = Get-HVNodeOf -ComputerName $ComputerName
        $versions = $global:HVWorld.Versions
        if ($node) { $versions = $node.Versions }
        foreach ($v in $versions) { [pscustomobject]@{ Version = [version]$v } }
    }
}

function global:Install-HVMocksHyperV {
    Install-HVMocksHostSettings
    Install-HVMocksMigration
}
