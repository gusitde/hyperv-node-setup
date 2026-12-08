# Who uses a drive letter (shares, services, databases, page file ...).

# What on this server uses a drive letter: shares, service programs, AD DS and SYSVOL, SQL Server,
# DHCP, WSUS, IIS, DFS Replication, the search index, page file settings, crash dumps, VMs. A volume
# that something uses never gets a new letter: those would break. Data that other programs keep on a
# volume is not found here; the explanation of step 1.2 says so.
function Get-LetterUsers {
    param([string]$Letter)
    $root = "$($Letter):\"
    $users = @()
    $users += @(Get-LetterShareUsers -Root $root)
    $users += @(Get-LetterServiceUsers -Root $root)
    $users += @(Get-LetterRegistryUsers -Root $root)
    $users += @(Get-LetterIisUsers -Root $root)
    $users += @(Get-LetterDfsrUsers -Root $root)
    $users += @(Get-LetterVmUsers -Root $root)
    return @($users | Select-Object -Unique)
}

# True when a path lies on the drive of $Root (like E:\). The path is taken as text, with or
# without quotes and spaces around it.
function Test-LetterPath {
    param($Path, [string]$Root)
    return (("$Path".Trim().Trim('"')) -like "$Root*")
}

# The shared folders on the drive (file shares only, not the admin shares like E$).
function Get-LetterShareUsers {
    param([string]$Root)
    $users = @()
    foreach ($sh in @(Get-CimInstance -ClassName Win32_Share -ErrorAction SilentlyContinue)) {
        if ([int64]$sh.Type -eq 0 -and (Test-LetterPath -Path $sh.Path -Root $Root)) { $users += "share $($sh.Name)" }
    }
    return $users
}

# The services whose program lies on the drive.
function Get-LetterServiceUsers {
    param([string]$Root)
    $users = @()
    foreach ($sv in @(Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue)) {
        if (Test-LetterPath -Path $sv.PathName -Root $Root) { $users += "service $($sv.Name)" }
    }
    return $users
}

# The registry values that hold a folder or a file of a Windows role, with what each means: the
# fixed ones, then those of every SQL Server instance (the child keys MSSQLn.name).
function Get-LetterRegistryKeys {
    $keys = @(
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Parameters'
            Names = @('DSA Database file', 'Database log files path'); What = 'the AD DS database' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters'
            Names = @('SysVol'); What = 'SYSVOL' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'
            Names = @('DumpFile', 'DedicatedDumpFile', 'MinidumpDir'); What = 'the crash dump' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
            Names = @('PagingFiles'); What = 'a page file setting' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\DHCPServer\Parameters'
            Names = @('DatabasePath', 'BackupDatabasePath'); What = 'the DHCP database' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Update Services\Server\Setup'
            Names = @('ContentDir'); What = 'the WSUS content' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows Search'
            Names = @('DataDirectory'); What = 'the search index' })
    $sql = 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server'
    $instances = @(Get-ChildItem -LiteralPath $sql -ErrorAction SilentlyContinue | Where-Object { "$($_.PSChildName)" -match '^MSSQL\d+\.' })
    foreach ($inst in $instances) {
        $keys += @{ Path = "$($inst.PSPath)\MSSQLServer"; Names = @('DefaultData', 'DefaultLog', 'BackupDirectory'); What = "SQL Server $($inst.PSChildName)" }
        $keys += @{ Path = "$($inst.PSPath)\Setup"; Names = @('SQLDataRoot'); What = "SQL Server $($inst.PSChildName)" }
    }
    return $keys
}

# What the registry says is kept on the drive: the AD DS database, SYSVOL, crash dumps, page file
# settings, the DHCP database, the WSUS content, the search index, the folders of SQL Server.
function Get-LetterRegistryUsers {
    param([string]$Root)
    $users = @()
    foreach ($k in @(Get-LetterRegistryKeys)) {
        $item = Get-ItemProperty -LiteralPath $k.Path -ErrorAction SilentlyContinue
        if (-not $item) { continue }
        $hit = $false
        foreach ($name in $k.Names) { foreach ($v in @($item.$name)) { if (Test-LetterPath -Path $v -Root $Root) { $hit = $true } } }
        if ($hit) { $users += $k.What }
    }
    return $users
}

# 'an IIS site' when a site or virtual directory of IIS has its folder on the drive.
function Get-LetterIisUsers {
    param([string]$Root)
    $iis = ''
    if ($env:windir) { $iis = Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config' }
    if ($iis -and (Test-Path -LiteralPath $iis -PathType Leaf)) {
        if (Select-String -LiteralPath $iis -Pattern ('physicalPath="' + [regex]::Escape($Root)) -Quiet) { return 'an IIS site' }
    }
    return @()
}

# 'DFS Replication' when a replicated folder lies on the drive. A server without DFS Replication
# has no such namespace: that error is ignored.
function Get-LetterDfsrUsers {
    param([string]$Root)
    try {
        foreach ($rf in @(Get-CimInstance -Namespace 'root\MicrosoftDfs' -ClassName DfsrReplicatedFolderConfig -ErrorAction Stop)) {
            if (Test-LetterPath -Path $rf.RootPath -Root $Root) { return 'DFS Replication' }
        }
    }
    catch { $null = $_ }
    return @()
}

# The VMs of this host that have their configuration, their checkpoints or a virtual disk on the drive.
function Get-LetterVmUsers {
    param([string]$Root)
    $users = @()
    if (Get-Command -Name Get-VM -ErrorAction SilentlyContinue) {
        foreach ($vm in @(Get-VM -ErrorAction SilentlyContinue)) {
            $paths = @($vm.Path, $vm.ConfigurationLocation, $vm.SnapshotFileLocation) + @($vm.HardDrives | ForEach-Object { $_.Path })
            if (@($paths | Where-Object { Test-LetterPath -Path $_ -Root $Root }).Count -gt 0) { $users += "the VM $($vm.Name)" }
        }
    }
    return $users
}
