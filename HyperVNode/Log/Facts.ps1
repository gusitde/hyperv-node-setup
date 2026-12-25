# The head of the detail log: the facts support asks for first, each read on its own. A fact whose read
# fails is written as "not read (<type of the error>)", and the start goes on. Only local reads (CIM, the
# registry, the files of the kit): nothing remote, nothing that can hang; together about a second. The
# state of a Windows feature is read from Server Manager's cache in the registry: Get-WindowsFeature
# takes seconds.

# The facts in their order: a name, and the block that reads it and returns its text.
function Get-DetailFactList {
    return @(
        @{ Name = 'wizard version'; Read = { "$script:ScriptVersion" } }
        @{ Name = 'kit'; Read = { Get-DetailKitIdentity } }
        @{ Name = 'kit, chapter 2'; Read = { Get-DetailKitTwoIdentity } }
        @{ Name = 'kit.json'; Read = { Get-DetailKitJson } }
        @{ Name = 'script folder'; Read = { Get-ScriptFolder } }
        @{ Name = 'PowerShell'; Read = { "$($PSVersionTable.PSVersion), edition $($PSVersionTable.PSEdition), host $($Host.Name)" } }
        @{ Name = 'culture'; Read = { "$([CultureInfo]::CurrentCulture.Name), UI culture $([CultureInfo]::CurrentUICulture.Name)" } }
        @{ Name = 'time zone'; Read = { Get-DetailTimeZone } }
        @{ Name = 'Windows'; Read = { Get-DetailWindows } }
        @{ Name = 'Windows build and installation type'; Read = { Get-DetailWindowsBuild } }
        @{ Name = 'hardware'; Read = { Get-DetailHardware } }
        @{ Name = 'BIOS'; Read = { "version $((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SMBIOSBIOSVersion)" } }
        @{ Name = 'domain'; Read = { Get-DetailDomain } }
        @{ Name = 'account'; Read = { "$([System.Security.Principal.WindowsIdentity]::GetCurrent().Name), elevated: $(Test-IsAdmin)" } }
        @{ Name = 'groups of the account (SIDs)'; Read = { Get-DetailAccountGroups } }
        @{ Name = 'session'; Read = { Get-DetailSession } }
        @{ Name = 'Hyper-V role'; Read = { Get-DetailHyperVRole } }
        @{ Name = 'cluster commands (RSAT-Clustering-PowerShell)'; Read = { Get-DetailFeatureCache -Name 'RSAT-Clustering-PowerShell' } }
        @{ Name = 'virtualization-based security'; Read = { Get-DetailDeviceGuard } }
        @{ Name = 'Secure Boot'; Read = { Get-DetailSecureBoot } }
        @{ Name = 'free space of the system drive'; Read = { Get-DetailFreeSpace -Drive "$env:SystemDrive" } }
        @{ Name = 'restart pending'; Read = { Get-DetailRestartPending } }
    )
}

# Reads one fact. Every error of the read stops it, and is written as its type.
function Read-DetailFact {
    param([scriptblock]$Read)
    $ErrorActionPreference = 'Stop'
    try { return "$(& $Read)".Trim() }
    catch { return "not read ($($_.Exception.GetType().Name))" }
}

# Writes the facts, one FACT line each, and how long they took to read.
function Write-DetailFacts {
    if (-not (Test-DetailLogOpen)) { return }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($fact in @(Get-DetailFactList)) { Write-DetailLog -Kind 'FACT' -Text "$($fact.Name): $(Read-DetailFact -Read $fact.Read)" }
    Write-DetailLog -Kind 'FACT' -Text "the facts above were read in $($watch.ElapsedMilliseconds) ms"
}

# One SHA-256 over the bytes of some files, one file after the other.
function Get-DetailFilesHash {
    param([string[]]$Files)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        foreach ($f in $Files) { $bytes = [System.IO.File]::ReadAllBytes($f); $null = $sha.TransformBlock($bytes, 0, $bytes.Length, $null, 0) }
        $null = $sha.TransformFinalBlock((New-Object byte[] 0), 0, 0)
        return (-join @($sha.Hash | ForEach-Object { $_.ToString('x2') }))
    }
    finally { $sha.Dispose() }
}

# Which kit runs: the count of its part files and one SHA-256 over the bytes of Setup-HyperVNode.ps1 and
# then of every part, in the order of HyperVNode\Parts.psd1. Two kits that both say the same version
# are told apart by it.
function Get-DetailKitIdentity {
    $root = Get-ScriptFolder
    $module = [System.IO.Path]::Combine($root, 'HyperVNode')
    $parts = @((Import-PowerShellDataFile -LiteralPath ([System.IO.Path]::Combine($module, 'Parts.psd1'))).Parts)
    $files = @([System.IO.Path]::Combine($root, 'Setup-HyperVNode.ps1')) + @($parts | ForEach-Object { [System.IO.Path]::Combine($module, $_) })
    $hex = Get-DetailFilesHash -Files $files
    return "$($parts.Count) part files, SHA-256 $hex (Setup-HyperVNode.ps1, then the parts in the order of HyperVNode\Parts.psd1)"
}

# The same for chapter 2, a module of its own: over AzureLocalCluster.psm1 and then every part of it.
function Get-DetailKitTwoIdentity {
    param([string]$Module = (Get-ChapterTwoFolder))
    $list = [System.IO.Path]::Combine($Module, 'Parts.psd1')
    if (-not [System.IO.File]::Exists($list)) { return 'not there' }
    $parts = @((Import-PowerShellDataFile -LiteralPath $list).Parts)
    $hex = Get-DetailFilesHash -Files @(@('AzureLocalCluster.psm1') + $parts | ForEach-Object { [System.IO.Path]::Combine($Module, $_) })
    return "$($parts.Count) part files, SHA-256 $hex (AzureLocalCluster.psm1, then the parts in the order of AzureLocalCluster\Parts.psd1)"
}

# The plain values of kit.json next to the script (each cut at 80 characters), or that it is not there.
function Get-DetailKitJson {
    $path = [System.IO.Path]::Combine((Get-ScriptFolder), 'kit.json')
    if (-not [System.IO.File]::Exists($path)) { return 'not there' }
    $kit = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json
    $plain = @($kit.PSObject.Properties | Where-Object { $_.Value -is [string] -or $_.Value -is [ValueType] })
    return (@($plain | ForEach-Object { "$($_.Name)=$(Limit-DetailText -Text "$($_.Value)" -Max 80)" }) -join '; ')
}

# A text cut at $Max characters; a cut text ends in "...".
function Limit-DetailText {
    param([string]$Text, [int]$Max)
    if ($Text.Length -le $Max) { return $Text }
    return ($Text.Substring(0, [math]::Max(0, $Max - 3)) + '...')
}

function Get-DetailTimeZone {
    $zone = [TimeZoneInfo]::Local
    $offset = $zone.GetUtcOffset([DateTime]::Now)
    $sign = '+'
    if ($offset -lt [TimeSpan]::Zero) { $sign = '-' }
    return ('{0}, UTC offset {1}{2}' -f $zone.Id, $sign, $offset.Duration().ToString('hh\:mm', [System.Globalization.CultureInfo]::InvariantCulture))
}

function Get-DetailWindows {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    return "$($os.Caption), version $($os.Version), build $($os.BuildNumber), edition number (OperatingSystemSKU) $($os.OperatingSystemSKU)"
}

# The build with its update revision (UBR), and Server or Server Core, from the registry.
function Get-DetailWindowsBuild {
    $nt = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
    $kind = "$($nt.InstallationType)"
    if ($kind -eq 'Server') { $kind = 'Server with desktop' }
    return "build $($nt.CurrentBuild).$($nt.UBR), installation type $kind"
}

function Get-DetailHardware {
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    return "manufacturer $($cs.Manufacturer), model $($cs.Model)"
}

# The name of a group from its SID, or the SID when Windows cannot name it. For a group of the domain
# this asks a domain controller.
function Get-DetailGroupName {
    param($Sid)
    try { return "$($Sid.Translate([System.Security.Principal.NTAccount]).Value)" } catch { return "$($Sid.Value)" }
}

# The groups of the signed-in account as this session holds them: when a task fails for a missing
# right, the log says what the account was a member of. Without -Names they are written as their
# SIDs, which are in the token of this session: nothing is looked up, so the head of the log stays
# local. -Names writes each group by its name; that asks the domain, and is used only where the
# domain is asked anyway (the rights of a task, Rights/Scope.ps1).
function Get-DetailAccountGroups {
    param([switch]$Names)
    $all = @([System.Security.Principal.WindowsIdentity]::GetCurrent().Groups)
    if ($Names) { return (@($all | ForEach-Object { Get-DetailGroupName -Sid $_ } | Sort-Object -Unique) -join '; ') }
    return (@($all | ForEach-Object { "$($_.Value)" } | Sort-Object -Unique) -join '; ')
}

function Get-DetailDomain {
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    if ($cs.PartOfDomain) { return "member of the domain $($cs.Domain)" }
    return "workgroup $($cs.Workgroup) (not in a domain)"
}

# The console of the server (also the iDRAC virtual console), or a remote session: the test the wizard
# uses before the switch task.
function Get-DetailSession {
    if (Test-RemoteSession) { return 'remote (remote desktop or PowerShell remoting)' }
    return "console (the server's own screen or the iDRAC virtual console)"
}

# The state of a Windows feature as Server Manager keeps it: InstallState 0 = available, 1 = installed.
function Get-DetailFeatureCache {
    param([string]$Name)
    $key = "HKLM:\SOFTWARE\Microsoft\ServerManager\ServicingStorage\ServerComponentCache\$Name"
    $state = "$((Get-ItemProperty -LiteralPath $key -Name 'InstallState' -ErrorAction Stop).InstallState)"
    $words = @{ '0' = 'available, not installed'; '1' = 'installed' }
    if ($words.ContainsKey($state)) { return "InstallState $state = $($words[$state])" }
    return "InstallState $state (neither 0 = available nor 1 = installed: Get-WindowsFeature names it)"
}

function Get-DetailHyperVRole {
    $service = @(Get-Service -Name 'vmms' -ErrorAction SilentlyContinue) | Select-Object -First 1
    $said = 'not there'
    if ($service) { $said = "$($service.Status)" }
    return "feature Hyper-V $(Read-DetailFact -Read { Get-DetailFeatureCache -Name 'Hyper-V' }); service vmms $said"
}

function Get-DetailDeviceGuard {
    $guard = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName 'Win32_DeviceGuard' -ErrorAction Stop
    if (-not $guard) { return 'no answer' }
    $states = @{ '0' = 'off'; '1' = 'on, not running'; '2' = 'running' }
    $vbs = $states["$($guard.VirtualizationBasedSecurityStatus)"]
    if (-not $vbs) { $vbs = "state $($guard.VirtualizationBasedSecurityStatus)" }
    return "$vbs; Credential Guard running: $(@($guard.SecurityServicesRunning) -contains 1)"
}

function Get-DetailSecureBoot {
    $state = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -ErrorAction Stop
    if ("$($state.UEFISecureBootEnabled)" -eq '1') { return 'on' }
    return 'off'
}

# The free space of a drive (C: or the data drive), from Windows' list of drives.
function Get-DetailFreeSpace {
    param([string]$Drive)
    $id = $Drive.TrimEnd('\').ToUpperInvariant()
    $disk = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$id'" -ErrorAction Stop) | Select-Object -First 1
    if (-not $disk) { return "$id is not there" }
    return "$id $(Format-Size ([double]$disk.FreeSpace)) free of $(Format-Size ([double]$disk.Size))"
}

# A restart of Windows that is waiting: for the servicing of Windows, for Windows Update, or for files
# to be replaced.
function Get-DetailRestartPending {
    $keys = [ordered]@{ 'servicing' = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
        'Windows Update' = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired' }
    $by = @($keys.Keys | Where-Object { Test-Path -LiteralPath $keys[$_] })
    $rename = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction SilentlyContinue
    if ($rename -and @($rename.PendingFileRenameOperations | Where-Object { "$_" }).Count -gt 0) { $by += 'files to replace' }
    if ($by.Count -eq 0) { return 'no' }
    return "yes ($($by -join ', '))"
}
