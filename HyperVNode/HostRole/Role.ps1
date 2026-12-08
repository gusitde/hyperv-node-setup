# Steps 1.4 and 1.5: the Hyper-V role and the host settings for live migration.

# Running | RestartPending | Available | NoModule | NoServerManager
function Get-HyperVRoleState {
    if (-not (Get-Command -Name Get-WindowsFeature -ErrorAction SilentlyContinue)) { return 'NoServerManager' }
    $feature = Get-WindowsFeature -Name Hyper-V
    $state = "$($feature.InstallState)"
    if ($state -eq 'InstallPending') { return 'RestartPending' }
    if ($state -ne 'Installed') { return 'Available' }
    if (-not (Get-CimInstance -ClassName Win32_ComputerSystem).HypervisorPresent) { return 'RestartPending' }
    if (@(Get-MissingModules -Required ([ordered]@{ 'Hyper-V' = $script:HyperVCommands })).Count -gt 0) { return 'NoModule' }
    return 'Running'
}

function Install-HyperVRole {
    param([string]$State)
    if ($State -eq 'NoModule') {
        $null = Install-WindowsFeature -Name Hyper-V-PowerShell
        return $false
    }
    $result = Install-WindowsFeature -Name Hyper-V -IncludeManagementTools
    if (-not $result.Success) { throw 'Install-WindowsFeature Hyper-V did not succeed.' }
    return ("$($result.RestartNeeded)" -ne 'No')
}

function Get-HostChanges {
    param($Cfg, $VMHost, [object[]]$Networks)
    $changes = @()
    $vhdPath = "$($Cfg.Root)\Virtual Hard Disks"
    if ("$($VMHost.VirtualMachinePath)".TrimEnd('\') -ne $Cfg.Root) { $changes += "default VM folder -> $($Cfg.Root)" }
    if ("$($VMHost.VirtualHardDiskPath)".TrimEnd('\') -ne $vhdPath) { $changes += "default disk folder -> $vhdPath" }
    if (-not $VMHost.VirtualMachineMigrationEnabled) { $changes += 'live migration on' }
    if ("$($VMHost.VirtualMachineMigrationAuthenticationType)" -ne 'Kerberos') { $changes += 'sign-in for live migration: Kerberos' }
    if ("$($VMHost.VirtualMachineMigrationPerformanceOption)" -ne 'SMB') { $changes += 'live migration transport: SMB' }
    if ([int]$VMHost.MaximumVirtualMachineMigrations -ne $Cfg.MaxMigrations) { $changes += "live migrations at the same time: $($Cfg.MaxMigrations)" }
    $have = @($Networks | ForEach-Object { "$($_.Subnet)" })
    if ($Cfg.MigrationNetwork) {
        if ($have -notcontains $Cfg.MigrationNetwork) { $changes += "migration network: add $($Cfg.MigrationNetwork)" }
        if ($VMHost.UseAnyNetworkForMigration) { $changes += 'live migration only on the migration network(s)' }
    }
    elseif (-not $VMHost.UseAnyNetworkForMigration -and $have.Count -eq 0) {
        $changes += 'live migration on any network (no migration network is set)'
    }
    return $changes
}

function Set-HostMigration {
    param($Cfg)
    $vhdPath = "$($Cfg.Root)\Virtual Hard Disks"
    foreach ($dir in @($Cfg.Root, $vhdPath)) {
        if (-not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Path $dir }
    }
    Set-VMHost -VirtualMachinePath $Cfg.Root -VirtualHardDiskPath $vhdPath
    if (-not (Get-VMHost).VirtualMachineMigrationEnabled) { Enable-VMMigration }
    Set-VMHost -VirtualMachineMigrationAuthenticationType Kerberos -VirtualMachineMigrationPerformanceOption SMB `
        -MaximumVirtualMachineMigrations $Cfg.MaxMigrations
    $have = @(Get-VMMigrationNetwork | ForEach-Object { "$($_.Subnet)" })
    if ($Cfg.MigrationNetwork) {
        if ($have -notcontains $Cfg.MigrationNetwork) { Add-VMMigrationNetwork -Subnet $Cfg.MigrationNetwork }
        Set-VMHost -UseAnyNetworkForMigration $false
    }
    elseif ($have.Count -eq 0) {
        Set-VMHost -UseAnyNetworkForMigration $true
    }
}

# Says so and returns $true when Hyper-V does not run on this host yet: the phases 2 and 3 and the
# entries for the test VM need phase 1 first.
function Test-HyperVMissing {
    if ((Get-HyperVRoleState) -eq 'Running') { return $false }
    Write-Line 'FAIL' 'Hyper-V is not running on this host: phase 1 first.'
    return $true
}
