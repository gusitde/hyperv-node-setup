# Steps 1.4 and 1.5: the Hyper-V role and the host settings for live migration.

# Running | RestartPending | Available | NoModule | NoServerManager
function Get-HyperVRoleState {
    if (-not (Get-Command -Name Get-WindowsFeature -ErrorAction SilentlyContinue)) { return 'NoServerManager' }
    $feature = Get-WindowsFeature -Name Hyper-V
    $state = "$($feature.InstallState)"
    if ($state -eq 'InstallPending') { return 'RestartPending' }
    if ($state -ne 'Installed') { return 'Available' }
    if (-not (Get-CimInstance -ClassName Win32_ComputerSystem).HypervisorPresent) { return 'RestartPending' }
    # A hypervisor can run before the role does: Windows starts one for its own protection (virtualization-based
    # security, which Windows Server 2025 turns on by itself), and it then shows the feature as Installed right
    # after the install. The role runs only after the restart: from then on its management service is there.
    if (-not (Test-HyperVServiceThere)) { return 'RestartPending' }
    if (@(Get-MissingModules -Required ([ordered]@{ 'Hyper-V' = $script:HyperVCommands })).Count -gt 0) { return 'NoModule' }
    return 'Running'
}

# Whether the management service of Hyper-V (vmms) is on this server. Windows adds it at its first start after the
# role is installed. When the services cannot be read, nothing is taken from them: the hypervisor's answer stands.
function Test-HyperVServiceThere {
    try { $services = @(Get-CimInstance -ClassName Win32_Service -Filter "Name='vmms'" -ErrorAction Stop) }
    catch { return $true }
    return (@($services | Where-Object { "$($_.Name)" -eq 'vmms' }).Count -gt 0)
}

# Installs the Hyper-V role, or only its PowerShell module when the role is there without it.
# Returns $true when Windows asks for a restart. A window of the wizard that was shown before in
# this PowerShell window would keep Install-WindowsFeature from ever ending (Reset-WindowContext).
function Install-HyperVRole {
    param([string]$State)
    Reset-WindowContext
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

# The host's settings for live migration as they stand, in one line. Step 1.5 writes it before it
# changes anything: the log then holds the values that were replaced, for an exact undo by hand.
function Get-HostSettingsLine {
    param($VMHost, [object[]]$Networks)
    $nets = @($Networks | ForEach-Object { "$($_.Subnet)" } | Where-Object { $_ })
    $on = 'off'
    if ($VMHost.VirtualMachineMigrationEnabled) { $on = 'on' }
    $where = 'only on the migration network(s)'
    if ($VMHost.UseAnyNetworkForMigration) { $where = 'on any network' }
    $named = 'none'
    if ($nets.Count -gt 0) { $named = $nets -join ', ' }
    return "default VM folder $($VMHost.VirtualMachinePath); default disk folder $($VMHost.VirtualHardDiskPath); live migration $on; " +
        "sign-in $($VMHost.VirtualMachineMigrationAuthenticationType); transport $($VMHost.VirtualMachineMigrationPerformanceOption); " +
        "at most $($VMHost.MaximumVirtualMachineMigrations) at the same time; $where; migration networks: $named"
}

# Step 1.5. Hyper-V's folders on the data volume are not used when they are there already with an
# owner that is not an administrator: the step fails before anything is changed.
function Set-HostMigration {
    param($Cfg)
    $vhdPath = "$($Cfg.Root)\Virtual Hard Disks"
    foreach ($dir in @($Cfg.Root, $vhdPath)) { Assert-FolderOwner -Path $dir }
    Write-Line 'INFO' ('Before this step: ' + (Get-HostSettingsLine -VMHost (Get-VMHost) -Networks @(Get-VMMigrationNetwork)))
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
