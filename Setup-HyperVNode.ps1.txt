#Requires -Version 5.1

<#
.SYNOPSIS
    Turns a Dell server (C: drive plus one PERC RAID virtual disk of about 7 TB) into a
    Hyper-V host with one Generation 2 VM that is ready for a shared-nothing live
    migration to a Windows Server 2022 (or later) cluster.

.DESCRIPTION
    Run it on the Dell server itself, in PowerShell as Administrator.

    WITHOUT -Apply THE SCRIPT CHANGES NOTHING: it shows the plan (dry run).

    THE SETTINGS COME FROM ONE OF TWO PLACES
      1 Questions (wizard): with -Apply the script asks every setting that is not
        given on the command line, the default in [brackets] (Enter keeps it). The
        answers are saved next to the script in HyperV-Node.answers.json; after the
        Hyper-V restart the next run offers to use them again.
      2 A JSON file: -ConfigFile <file>. Start from HyperV-Node.example.json. Nothing
        is asked except the final yes. A setting missing from the file takes its
        default; a required one missing stops the run.
      A value given on the command line wins over the file.

    Setup (default mode). Each step is skipped when it is already done, so the script
    can be run again at any time, and it must be run again after the restart that the
    Hyper-V role needs.
      0 PORTS      every physical network port is renamed Port1, Port2 ... in hardware
                   order (PCI segment, bus, device, function), so names have no spaces
                   and the switch ports are chosen by number. The iDRAC USB card and
                   other USB cards keep their names.
      1 STORAGE    the place for the VMs gets the drive letter (V: by default), and
                   Hyper-V's default folders go there (V:\Hyper-V). While V: does not exist,
                   every run lists the places in a STORAGE list, each with a key:
                     D: or Disk1Part3  an existing NTFS or ReFS volume: it gets the new
                                       letter; nothing on it is erased
                     keep D:           the same volume used as it is: it keeps its letter
                                       and is the data volume (the only line for a volume
                                       in use: a share, a service, SQL Server, the page
                                       file, this script, its log or TEMP ...)
                     Disk0Free         the free space on a GPT disk, also on the disk of
                                       C:: a new volume (NTFS, 64 KB clusters) is made
                                       there; the other partitions stay as they are
                     Disk2             a RAW disk: ERASED, then GPT with one NTFS volume
                   PERC virtual disks and Storage Spaces disks are listed. Way 1 marks one
                   place in a window with check boxes, or in a console check list; it is
                   never typed. Way 2 names it with DataTarget (for a keep line: DataTarget
                   empty and DriveLetter set to its letter). Never listed: C:, the Windows,
                   boot, system, EFI, reserved, recovery and hidden partitions, USB/SD/
                   virtual/iSCSI/Fibre Channel disks, clustered, offline (they may belong
                   to another host) and read-only disks, and places under 100 GB; a line
                   "Not listed: ..." under the list says why for each big disk, and what
                   to do. Right before the change the script checks again that the place
                   is the one of the plan. Without DataTarget, way 2 takes the one empty
                   PERC virtual disk (bus RAID, at least -MinDiskTB) by itself, or the
                   empty disk given by DiskNumber.
      2 FIREWALL   two inbound rules of its own (TCP 6600 live migration, TCP 445 SMB),
                   Domain and Private profiles, by fixed names, so the language of
                   Windows does not matter.
      3 HYPER-V    installs the Hyper-V role with its tools. Windows must restart:
                   the script ends with exit code 10; restart and run it again.
      4 HOST       VM and disk folders on V:\Hyper-V, live migration on, sign-in
                   Kerberos, transport SMB, MaxMigrations at a time, the migration
                   network (empty = any network).
      5 SWITCH     an external virtual switch. Its name MUST be exactly the name of the
                   switch on the destination cluster nodes, on the port(s) chosen by
                   number (2 at most; two ports always make one team, SET). The host's
                   virtual card on the switch gets the VLAN ID that the driver of the
                   port with the host's address carried, and every driver VLAN goes to
                   0. When both ports carry an address, the second one moves to its own
                   host card, named after its port. The network on those ports drops
                   for a few seconds: run the script from the iDRAC console, not over
                   RDP on that card.
      6 ISO        the installation ISO (asked: a file window when the server has a
                   desktop, a typed path otherwise), checked and copied to V:\ISO.
      7 VM         a Generation 2 VM at configuration version TargetVersion (10.0 =
                   Windows Server 2022, the oldest destination it can move to), with
                   processor compatibility for migration on, Secure Boot, its disk on
                   V:, the ISO in the DVD drive and the DVD drive first in the boot
                   order, and the VLAN ID asked for its network card (0 = none). No
                   virtual TPM (its keys would have to move with the VM).
      8 REPORT     the 12 readiness checks of -CheckReady, for information: a finished
                   setup ends with exit code 0 even while the ISO is still attached.

    -PrepareMove   after the OS is installed in the VM: removes the ISO from the VM
                   (an attached ISO stops the move with error 0xC03A0014) and, when the
                   VM is off, puts its disk first in the boot order. Needs -Apply and yes.
    -CheckReady    read-only: 12 checks, PASS / WARN / FAIL. WARN does not block the
                   move; FAIL does.
    Both use VMName and SwitchName from -ConfigFile, or from the saved answers.

    NOT done by this script, by design: constrained delegation (on this host and on
    the destination), joining the domain, anything on the destination cluster, the
    move itself, the OS inside the VM.

    With Kerberos and no constrained delegation yet, a move stops with a sign-in
    error. When delegation is set (later), the move is, from this host:
      Move-VM -Name VM01 -DestinationHost <node>.<domain> -IncludeStorage `
              -DestinationStoragePath 'C:\ClusterStorage\<volume>\VM01'
      then, on the destination cluster: Add-ClusterVirtualMachineRole -VMName VM01

    A log of every run is written next to the script, or to the TEMP folder when that
    is not writable (HyperV-Node_<time>.log).
    Exit codes: 0 done / dry run OK / -CheckReady without FAIL, 1 cannot go on
    (see the FAIL line), 2 cancelled, 3 a change failed, 10 restart, then run again.

.PARAMETER Apply
    Make the changes. Without it nothing is changed. You are asked to type yes first (in any case: YES, Yes or yes).
.PARAMETER CheckReady
    Only print the 12 readiness checks. Changes nothing.
.PARAMETER PrepareMove
    Remove the ISO from the VM before the move (with -Apply).
.PARAMETER ConfigFile
    A JSON file with the settings (see HyperV-Node.example.json). Nothing is asked.
.PARAMETER DataTarget
    Where the VMs go: a key of the STORAGE list that every run prints. D: = the existing volume D:
    (it gets the drive letter DriveLetter, nothing on it is erased), Disk0Free = the free space on
    disk 0 (a new volume there), Disk2 = the RAW disk 2 (erased), Disk1Part3 = a volume without a
    letter. For a "keep D:" line, leave DataTarget empty and set DriveLetter to D. In way 1 the
    place is marked in a list instead.
.PARAMETER DiskNumber
    Older way to name an empty disk for the data volume (DataTarget Disk<N> does the same).
.PARAMETER DriveLetter
    Drive letter of the data volume. Default V.
.PARAMETER VolumeLabel
    Label of the data volume. Default HyperV-Data.
.PARAMETER MinDiskTB
    Smallest disk (in TB, 1 TB = 10^12 bytes) that may become the data volume. Default 5.
    A safety limit: never asked, command line only.
.PARAMETER SwitchName
    Name of the external virtual switch. Must equal the switch name on the destination.
.PARAMETER NetAdapterName
    Port(s) for the switch: numbers from the PORTS list (1, 2 ...) or port names (Port1 ...).
.PARAMETER MigrationNetwork
    Subnet that carries the live migration, e.g. 10.10.50.0/24. Empty: any network.
.PARAMETER MaxMigrations
    Live migrations at the same time. Default 2.
.PARAMETER VMName
    Name of the VM. Default VM01.
.PARAMETER CpuCount
    Virtual processors. Default 4.
.PARAMETER MemoryGB
    Memory in GB (static). Default 8.
.PARAMETER DiskGB
    Size of the VM's system disk in GB (dynamic VHDX). Default 127.
.PARAMETER GuestOS
    Windows (default) or Linux: chooses the Secure Boot template.
.PARAMETER VMVlanId
    VLAN ID of the VM's network card. Default: the VLAN ID set in the chosen ports' drivers (or
    of the host's card on an existing switch); 0 = no VLAN (untagged).
.PARAMETER TargetVersion
    VM configuration version. Default 10.0 (Windows Server 2022 destination).
    8.0 = Windows Server 2016, 9.0 = Windows Server 2019, 10.0 = Windows Server 2022,
    11.0 = newer Windows 11 and Azure Local builds, 12.0 = Windows Server 2025.
.PARAMETER IsoPath
    The installation ISO.
.PARAMETER RestartIfNeeded
    Restart Windows by itself after the Hyper-V role is installed.
.PARAMETER DestinationHost
    With -CheckReady: also test that this destination node answers on TCP 6600 and 445.

.EXAMPLE
    .\Setup-HyperVNode.ps1
    Dry run: shows the disks and the plan. Changes nothing, asks nothing.
.EXAMPLE
    .\Setup-HyperVNode.ps1 -Apply
    Way 1: asks the settings, then does it.
.EXAMPLE
    .\Setup-HyperVNode.ps1 -Apply -ConfigFile .\HyperV-Node.json
    Way 2: takes the settings from the JSON file.
.EXAMPLE
    .\Setup-HyperVNode.ps1 -PrepareMove -Apply
.EXAMPLE
    .\Setup-HyperVNode.ps1 -CheckReady
#>
[CmdletBinding()]
param(
    [switch]$Apply,
    [switch]$CheckReady,
    [switch]$PrepareMove,
    [string]$ConfigFile,
    [ValidateRange(-1, 999)]
    [int]$DiskNumber,
    [ValidatePattern('^([D-Zd-z]:|[Dd]isk\d+([Pp]art\d+|[Ff]ree)?)$')]
    [string]$DataTarget,
    [ValidatePattern('^[D-Zd-z]$')]
    [string]$DriveLetter,
    [ValidatePattern('^[A-Za-z0-9 _-]{1,32}$')]
    [string]$VolumeLabel,
    [ValidateRange(1, 1000)]
    [int]$MinDiskTB,
    [ValidatePattern('^[^\s\\/:*?"<>|\[\]]([^\\/:*?"<>|\[\]]{0,98}[^\s\\/:*?"<>|\[\]])?$')]
    [string]$SwitchName,
    [string[]]$NetAdapterName,
    [string]$MigrationNetwork,
    [ValidateRange(1, 16)]
    [int]$MaxMigrations,
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$')]
    [string]$VMName,
    [ValidateRange(1, 240)]
    [int]$CpuCount,
    [ValidateRange(1, 4096)]
    [int]$MemoryGB,
    [ValidateRange(20, 65536)]
    [int]$DiskGB,
    [ValidateSet('Windows', 'Linux')]
    [string]$GuestOS,
    [ValidateRange(0, 4094)]
    [int]$VMVlanId,
    [ValidateSet('8.0', '9.0', '10.0', '11.0', '12.0')]
    [string]$TargetVersion,
    [string]$IsoPath,
    [switch]$RestartIfNeeded,
    [string]$DestinationHost
)

$script:ScriptVersion = '1.3.2'

# The settings, one row each: the wizard asks them in this order, the JSON file holds
# the same keys, and both check a value with Test-SettingValue.
$script:Settings = @(
    @{ Key = 'DiskNumber'; Type = 'int'; Min = -1; Max = 999; Default = -1; Required = $true
        Ask = 'Disk for the data volume (a USE number of the DISKS table)' }
    @{ Key = 'DiskUniqueId'; Type = 'text'; Default = ''; Required = $false
        Ask = 'UniqueId of the chosen disk (written by the questions, not asked)' }
    @{ Key = 'DataTargetId'; Type = 'text'; Default = ''; Required = $false
        Ask = 'Identity of the marked place (written by the questions, not asked)' }
    @{ Key = 'DataTarget'; Type = 'target'; Default = ''; Required = $false
        Ask = 'Where the VMs go (a key of the STORAGE list: D:, Disk0Free, Disk2 ...)' }
    @{ Key = 'DriveLetter'; Type = 'letter'; Default = 'V'; Required = $true
        Ask = 'Drive letter of the data volume (the place you mark gets it)' }
    @{ Key = 'VolumeLabel'; Type = 'label'; Default = 'HyperV-Data'; Required = $true
        Ask = 'Label of the data volume' }
    @{ Key = 'MigrationNetwork'; Type = 'cidr'; Default = ''; Required = $false
        Ask = 'Subnet for the live-migration traffic, e.g. 10.10.50.0/24 (Enter = any network)' }
    @{ Key = 'MaxMigrations'; Type = 'int'; Min = 1; Max = 16; Default = 2; Required = $true
        Ask = 'Live migrations at the same time' }
    @{ Key = 'SwitchName'; Type = 'switchname'; Default = ''; Required = $true
        Ask = 'Name of the virtual switch: EXACTLY the switch name on the destination cluster nodes' }
    @{ Key = 'NetAdapterName'; Type = 'adapters'; Default = @(); Required = $true
        Ask = 'Ports for the switch, by number from the list (e.g. 1 or 1,2)' }
    @{ Key = 'VMName'; Type = 'vmname'; Default = 'VM01'; Required = $true
        Ask = 'Name of the VM' }
    @{ Key = 'CpuCount'; Type = 'int'; Min = 1; Max = 240; Default = 4; Required = $true
        Ask = 'Virtual processors' }
    @{ Key = 'MemoryGB'; Type = 'int'; Min = 1; Max = 4096; Default = 8; Required = $true
        Ask = 'Memory in GB' }
    @{ Key = 'DiskGB'; Type = 'int'; Min = 20; Max = 65536; Default = 127; Required = $true
        Ask = 'System disk of the VM in GB' }
    @{ Key = 'GuestOS'; Type = 'choice'; Choices = @('Windows', 'Linux'); Default = 'Windows'; Required = $true
        Ask = 'Guest OS, Windows or Linux (chooses the Secure Boot template)' }
    @{ Key = 'VMVlanId'; Type = 'int'; Min = 0; Max = 4094; Default = 0; Required = $true
        Ask = 'VLAN ID for the VM network card (0 = no VLAN, untagged)' }
    @{ Key = 'TargetVersion'; Type = 'choice'; Choices = @('8.0', '9.0', '10.0', '11.0', '12.0'); Default = '10.0'; Required = $true
        Ask = 'Destination version: 9.0 = Windows Server 2019, 10.0 = 2022, 12.0 = 2025' }
    @{ Key = 'IsoPath'; Type = 'iso'; Default = ''; Required = $true
        Ask = 'Full path of the installation ISO (e.g. D:\ISO\WS2022.iso or \\server\share\WS2022.iso)' }
    @{ Key = 'RestartIfNeeded'; Type = 'bool'; Default = $false; Required = $true
        Ask = 'Restart Windows by itself after Hyper-V is installed? (y/n)' }
)
$script:Defaults = [ordered]@{
    Apply = $false; CheckReady = $false; PrepareMove = $false; ConfigFile = ''
    MinDiskTB = 5; DestinationHost = ''
}
foreach ($s in $script:Settings) { $script:Defaults[$s.Key] = $s.Default }
$script:ModeKeys = @('Apply', 'CheckReady', 'PrepareMove', 'ConfigFile', 'MinDiskTB', 'DestinationHost')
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
    'NetTCPIP'      = @('Get-NetIPAddress', 'New-NetIPAddress', 'Get-NetRoute', 'New-NetRoute', 'Get-NetIPInterface', 'Set-NetIPInterface', 'Test-NetConnection')
    'DnsClient'     = @('Get-DnsClientServerAddress', 'Set-DnsClientServerAddress')
    'NetSecurity'   = @('Get-NetFirewallRule', 'New-NetFirewallRule', 'Enable-NetFirewallRule', 'Get-NetFirewallPortFilter', 'Get-NetFirewallProfile')
    'NetConnection' = @('Get-NetConnectionProfile')
    'CimCmdlets'    = @('Get-CimInstance')
    'ServerManager' = @('Get-WindowsFeature', 'Install-WindowsFeature')
}
$script:MaxSwitchPorts = 2
# The smallest place the STORAGE list offers for the VMs (a VM disk grows, the ISO needs room).
$script:MinTargetBytes = [int64]100GB
$script:NoPlaceText = 'No place for the VMs: no NTFS or ReFS volume, free space or empty disk of 100 GB or more qualifies (the "Not listed" lines above say why for each big disk, and what to do). Make a place (iDRAC: Storage > Virtual Disks, or Disk Management), then run again.'
$script:HyperVCommands = @('Get-VMHost', 'Set-VMHost', 'Enable-VMMigration', 'Get-VMSwitch', 'New-VMSwitch', 'Remove-VMSwitch', 'Get-VMNetworkAdapter', 'New-VM', 'Set-VMProcessor',
    'Set-VMFirmware', 'Add-VMDvdDrive', 'Set-VMDvdDrive', 'Get-VMNetworkAdapterVlan', 'Set-VMNetworkAdapterVlan', 'Get-VMHostSupportedVersion')

# ======================================================================== small helpers

function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host ('==== {0} ' -f $Title).PadRight(78, '=') -ForegroundColor Cyan
}

function Write-Line {
    param([string]$Status, [string]$Text)
    $colors = @{ OK = 'Green'; PASS = 'Green'; TODO = 'Cyan'; ASK = 'Yellow'; WARN = 'Yellow'; FAIL = 'Red'; SKIP = 'DarkGray'; INFO = 'Gray' }
    $color = 'Gray'
    if ($colors.ContainsKey($Status)) { $color = $colors[$Status] }
    Write-Host ('  {0,-5} {1}' -f $Status, $Text) -ForegroundColor $color
}

function Write-Table {
    param($Rows)
    if (@($Rows).Count -gt 0) { Write-Host (($Rows | Format-Table -AutoSize -Wrap | Out-String -Width 220).TrimEnd()) }
}

function Format-Size {
    param([double]$Bytes)
    if ($Bytes -ge 1e12) { return '{0:N2} TB' -f ($Bytes / 1e12) }
    return '{0:N0} GB' -f ($Bytes / 1e9)
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-CanAsk {
    return [Environment]::UserInteractive
}

# The word that confirms a change: yes in English, in any case, with spaces around it allowed.
# Nothing else confirms: not y, not ja, not an empty line.
function Test-Yes {
    param([string]$Answer)
    return ("$Answer".Trim() -ieq 'yes')
}

function Read-Answer {
    param([string]$Prompt)
    try { return (Read-Host -Prompt $Prompt) }
    catch {
        Write-Line 'INFO' "This session cannot answer questions ($($_.Exception.Message)): taken as no answer."
        return ''
    }
}

function ConvertTo-CleanPath {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return $Text.Trim().Trim('"', "'").Trim()
}

# IPv4 "a.b.c.d/n" -> "network/n", or '' when it is not a valid subnet.
function ConvertTo-SubnetCidr {
    param([string]$Text)
    if ("$Text".Trim() -notmatch '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})/(\d{1,2})$') { return '' }
    $octets = @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], [int]$Matches[4])
    $prefix = [int]$Matches[5]
    foreach ($o in $octets) { if ($o -gt 255) { return '' } }
    if ($prefix -lt 1 -or $prefix -gt 32) { return '' }
    $ip = [uint64]$octets[0] * 16777216 + [uint64]$octets[1] * 65536 + [uint64]$octets[2] * 256 + [uint64]$octets[3]
    $block = [uint64][math]::Pow(2, 32 - $prefix)
    $net = $ip - ($ip % $block)
    $parts = @(
        ([math]::Floor($net / 16777216) % 256), ([math]::Floor($net / 65536) % 256),
        ([math]::Floor($net / 256) % 256), ($net % 256))
    return ('{0}.{1}.{2}.{3}/{4}' -f $parts[0], $parts[1], $parts[2], $parts[3], $prefix)
}

function Test-IpInSubnet {
    param([string]$Ip, [string]$Cidr)
    $net = ConvertTo-SubnetCidr $Cidr
    if (-not $net -or "$Ip" -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { return $false }
    $prefix = $net.Split('/')[1]
    return ((ConvertTo-SubnetCidr ('{0}/{1}' -f $Ip, $prefix)) -eq $net)
}

# ======================================================================== settings

function Get-SettingSpec {
    param([string]$Key)
    return ($script:Settings | Where-Object { $_.Key -eq $Key } | Select-Object -First 1)
}

function Test-IsoFile {
    param([string]$Path)
    if (-not $Path) { return 'no path was given' }
    if ($Path -match '[\p{Cc}"<>|]') { return 'the path holds a character that a Windows path cannot have (" < > | or a tab)' }
    if ([System.IO.Path]::GetExtension($Path) -ne '.iso') { return 'the file name does not end in .iso' }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return 'the file was not found, or this account cannot read it' }
    if ((Get-Item -LiteralPath $Path).Length -lt 1MB) { return 'the file is smaller than 1 MB: it is not an installation image' }
    return ''
}

# Returns @{ Ok; Value (normalized); Reason }.
function Test-SettingValue {
    param($Spec, $Value)
    $bad = { param($why) return @{ Ok = $false; Value = $null; Reason = "$($Spec.Key): $why" } }
    $text = "$Value".Trim()
    switch ($Spec.Type) {
        'int' {
            $n = 0
            if ($Value -is [double] -and $Value -ne [math]::Floor($Value)) { return (& $bad 'a whole number is needed') }
            if (-not [int]::TryParse(($text -replace '\.0+$', ''), [ref]$n)) { return (& $bad 'a whole number is needed') }
            if ($n -lt $Spec.Min -or $n -gt $Spec.Max) { return (& $bad "between $($Spec.Min) and $($Spec.Max)") }
            return @{ Ok = $true; Value = $n; Reason = '' }
        }
        'letter' {
            $l = $text.TrimEnd(':', '\')
            if ($l -notmatch '^[D-Zd-z]$') { return (& $bad 'one letter from D to Z') }
            return @{ Ok = $true; Value = $l.ToUpper(); Reason = '' }
        }
        'target' {
            if ($text -match '^([D-Zd-z]):?$') { return @{ Ok = $true; Value = ($Matches[1].ToUpper() + ':'); Reason = '' } }
            if ($text -match '^[Dd]isk(\d+)$') { return @{ Ok = $true; Value = "Disk$([int]$Matches[1])"; Reason = '' } }
            if ($text -match '^[Dd]isk(\d+)[Ff]ree$') { return @{ Ok = $true; Value = "Disk$([int]$Matches[1])Free"; Reason = '' } }
            if ($text -match '^[Dd]isk(\d+)[Pp]art(\d+)$') { return @{ Ok = $true; Value = "Disk$([int]$Matches[1])Part$([int]$Matches[2])"; Reason = '' } }
            return (& $bad "a key of the STORAGE list, like D:, Disk0Free, Disk2 or Disk1Part3; for a 'keep X:' line leave DataTarget empty and set DriveLetter to X")
        }
        'text' {
            if ($text.Length -gt 300) { return (& $bad 'at most 300 characters') }
            return @{ Ok = $true; Value = $text; Reason = '' }
        }
        'label' {
            if ($text -notmatch '^[A-Za-z0-9 _-]{1,32}$') { return (& $bad 'letters, digits, space, _ or -, at most 32') }
            return @{ Ok = $true; Value = $text; Reason = '' }
        }
        'cidr' {
            if (-not $text) { return @{ Ok = $true; Value = ''; Reason = '' } }
            $net = ConvertTo-SubnetCidr $text
            if (-not $net) { return (& $bad "'$text' is not an IPv4 subnet like 10.10.50.0/24") }
            return @{ Ok = $true; Value = $net; Reason = '' }
        }
        'switchname' {
            if (-not $text -or $text.Length -gt 100 -or $text -match '[\\/:*?"<>|\[\]]') { return (& $bad 'a name of 1 to 100 characters, without \ / : * ? " < > | [ ]') }
            return @{ Ok = $true; Value = $text; Reason = '' }
        }
        'adapters' {
            $list = @(@($Value) | ForEach-Object {
                    $one = "$_"
                    if ($one -match '^[\d\s,;]+$') { $one -split '[\s,;]+' } else { $one.Split(',') }
                } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            if ($list.Count -eq 0) { return (& $bad 'at least one port number or name') }
            if ($list.Count -gt $script:MaxSwitchPorts) { return (& $bad "at most $($script:MaxSwitchPorts) ports (a team of two)") }
            return @{ Ok = $true; Value = $list; Reason = '' }
        }
        'vmname' {
            if ($text -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$') { return (& $bad 'letters, digits, . _ -, starting with a letter or digit, at most 63') }
            return @{ Ok = $true; Value = $text; Reason = '' }
        }
        'choice' {
            if ($Value -is [double] -or $Value -is [decimal] -or $Value -is [int] -or $Value -is [long]) {
                $text = [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0:0.0}', [double]$Value)
            }
            $text = $text -replace ',', '.'
            $hit = @($Spec.Choices | Where-Object { $_ -eq $text }) | Select-Object -First 1
            if (-not $hit) { return (& $bad ('one of ' + ($Spec.Choices -join ', '))) }
            return @{ Ok = $true; Value = $hit; Reason = '' }
        }
        'iso' {
            $p = ConvertTo-CleanPath $text
            $why = Test-IsoFile $p
            if ($why) { return (& $bad "'$p': $why") }
            return @{ Ok = $true; Value = $p; Reason = '' }
        }
        'bool' {
            if ($Value -is [bool]) { return @{ Ok = $true; Value = $Value; Reason = '' } }
            if ($text -match '^(y|yes|j|ja|true|1)$') { return @{ Ok = $true; Value = $true; Reason = '' } }
            if ($text -match '^(n|no|nein|false|0)$') { return @{ Ok = $true; Value = $false; Reason = '' } }
            return (& $bad 'y or n')
        }
    }
    return (& $bad "unknown type $($Spec.Type)")
}

function Format-SettingValue {
    param($Spec, $Value)
    if ($Spec.Type -eq 'bool') { if ($Value) { return 'y' } else { return 'n' } }
    if ($Spec.Key -eq 'DiskNumber' -and [int]$Value -lt 0) { return '' }
    return (@($Value) -join ', ')
}

function Update-Derived {
    param($Cfg)
    $Cfg.Root = '{0}:\Hyper-V' -f $Cfg.DriveLetter
    $Cfg.IsoDir = '{0}:\ISO' -f $Cfg.DriveLetter
    $Cfg.MinBytes = [int64]$Cfg.MinDiskTB * 1000000000000
}

# Values: the settings from the JSON file and the command line (command line last, so it wins).
function New-NodeConfig {
    param([System.Collections.IDictionary]$Values)
    $c = [ordered]@{}
    foreach ($k in $script:Defaults.Keys) { $c[$k] = $script:Defaults[$k] }
    $given = @()
    if ($Values) {
        foreach ($k in $Values.Keys) {
            $v = $Values[$k]
            if ($v -is [System.Management.Automation.SwitchParameter]) { $v = $v.IsPresent }
            $c[$k] = $v
            if ($script:ModeKeys -notcontains $k) { $given += $k }
        }
    }
    $c.DriveLetter = "$($c.DriveLetter)".ToUpper()
    $c.NetAdapterName = @(@($c.NetAdapterName) | ForEach-Object { "$_" -split '[,;]' } | Where-Object { "$_".Trim() } | ForEach-Object { "$_".Trim() })
    if ("$($c.DataTarget)".Trim()) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value $c.DataTarget
        if ($t.Ok) { $c.DataTarget = $t.Value }
    }
    $c['Given'] = $given
    $c['Source'] = 'command line and defaults'
    $c['Root'] = ''; $c['IsoDir'] = ''; $c['MinBytes'] = [int64]0
    $cfg = [pscustomobject]$c
    Update-Derived $cfg
    return $cfg
}

# Returns @{ Error; Values } from a JSON settings file. Keys starting with _ are notes.
function Read-ConfigFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @{ Error = "The settings file $Path was not found."; Values = $null } }
    try { $obj = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { return @{ Error = "$Path is not valid JSON: $($_.Exception.Message) (in JSON every \ of a path is written \\)"; Values = $null } }
    $values = [ordered]@{}
    $errors = @()
    foreach ($p in @($obj.PSObject.Properties)) {
        if ($p.Name.StartsWith('_')) { continue }
        $spec = Get-SettingSpec $p.Name
        if (-not $spec) { $errors += "unknown setting '$($p.Name)'"; continue }
        if ($p.Name -eq 'MigrationNetwork' -and $p.Value -is [string] -and -not $p.Value.Trim()) { $values[$p.Name] = ''; continue }   # any network
        if ($null -eq $p.Value -or (@($p.Value).Count -eq 0) -or ($p.Value -is [string] -and -not $p.Value.Trim())) { continue }
        if ($spec.Type -eq 'iso') { $values[$p.Name] = ConvertTo-CleanPath "$($p.Value)"; continue }   # checked when the VM is built
        $t = Test-SettingValue -Spec $spec -Value $p.Value
        if ($t.Ok) { $values[$p.Name] = $t.Value } else { $errors += $t.Reason }
    }
    if ($errors.Count -gt 0) { return @{ Error = "$Path`: " + ($errors -join '; '); Values = $null } }
    return @{ Error = ''; Values = $values }
}

# The Service Tag, or '' when the board carries a placeholder serial shared by many machines.
function Get-ServiceTag {
    $tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue).SerialNumber)".Trim()
    if ($tag -match '^(|0+|none|n/a|default string|system serial number|to be filled by o\.e\.m\.|not specified|not applicable|123456789|serial number)$') { return '' }
    return $tag
}

function Get-AnswersPath {
    $dir = $PSScriptRoot
    if (-not $dir) { $dir = [System.IO.Path]::GetTempPath() }
    return (Join-Path $dir 'HyperV-Node.answers.json')
}

function Save-Answers {
    param($Cfg)
    $o = [ordered]@{
        _saved = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        _note  = 'Answers of the Setup-HyperVNode questions. Use them again with -ConfigFile, or edit them.'
        _computer = "$env:COMPUTERNAME"
        _serviceTag = "$(Get-ServiceTag)"
    }
    foreach ($s in $script:Settings) { $o[$s.Key] = $Cfg.($s.Key) }
    $path = Get-AnswersPath
    try {
        $o | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
        Write-Line 'INFO' "Answers saved in $path"
    }
    catch { Write-Line 'WARN' "The answers could not be saved in $path ($($_.Exception.Message))." }
}

# ======================================================================== the questions (way 1)

# True when a window can be shown: a desktop (not Server Core), not a remote session, an STA thread.
function Test-DesktopDialog {
    if (-not $env:windir) { return $false }
    if (-not (Test-Path -LiteralPath (Join-Path $env:windir 'explorer.exe'))) { return $false }
    if ($Host.Name -eq 'ServerRemoteHost' -or (Get-Variable -Name PSSenderInfo -ErrorAction SilentlyContinue)) { return $false }
    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') { return $false }
    return $true
}

function Show-IsoDialog {
    if (-not (Test-DesktopDialog)) { return '' }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = 'Choose the installation ISO for the VM'
        $dialog.Filter = 'ISO images (*.iso)|*.iso'
        $dialog.Multiselect = $false
        $owner = New-Object System.Windows.Forms.Form
        $owner.TopMost = $true
        try {
            if ($dialog.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.FileName }
        }
        finally { $owner.Dispose(); $dialog.Dispose() }
    }
    catch { Write-Line 'INFO' 'No file window could be shown; type the path instead.' }
    return ''
}

# Asks one setting unless it was given. Returns ok | cancelled | invalid.
function Request-Setting {
    param($Cfg, [string]$Key, [switch]$Force)
    if (-not $Force -and $Cfg.Given -contains $Key) { return 'ok' }
    $spec = Get-SettingSpec $Key
    for ($try = 1; $try -le 3; $try++) {
        $shown = Format-SettingValue -Spec $spec -Value $Cfg.$Key
        $prompt = $spec.Ask
        if ($shown) { $prompt = "$prompt [$shown]" } elseif ($spec.Required) { $prompt = "$prompt (Enter cancels)" }
        $answer = "$(Read-Answer $prompt)".Trim()
        if (-not $answer) {
            if ($shown -or -not $spec.Required) { return 'ok' }
            return 'cancelled'
        }
        $t = Test-SettingValue -Spec $spec -Value $answer
        if ($t.Ok) { $Cfg.$Key = $t.Value; return 'ok' }
        Write-Line 'WARN' $t.Reason
    }
    return 'invalid'
}

# True when a setting was given on the command line or in a settings file (way 2): a value of it that
# is refused then ends the run. A value that only the saved answers gave is asked again instead.
function Test-GivenFixed {
    param($Cfg, [string]$Key)
    return ($Cfg.Given -contains $Key -and @($Cfg.FromSaved) -notcontains $Key)
}

function Get-MaxConfigVersion {
    param([bool]$Running)
    if ($Running) {
        return (@(Get-VMHostSupportedVersion | ForEach-Object { [version]"$($_.Version)" }) | Sort-Object -Descending | Select-Object -First 1)
    }
    $build = [int](Get-CimInstance -ClassName Win32_OperatingSystem).BuildNumber
    if ($build -ge 26100) { return [version]'12.0' }
    if ($build -ge 20348) { return [version]'10.0' }
    if ($build -ge 17763) { return [version]'9.0' }
    return [version]'8.0'
}

function Show-Ports {
    param([object[]]$Plan)
    Write-Table (@($Plan) | ForEach-Object {
            $vlan = '-'
            if ([int]$_.Vlan -gt 0) { $vlan = "$($_.Vlan)" }
            [pscustomobject]@{ '#' = $_.Number; 'New name' = $_.Target; Now = $_.Current; Status = $_.Status; Speed = $_.Speed
                VLAN = $vlan; IPv4 = $_.IPv4; Where = $_.Location; Card = $_.Card }
        })
}

# Way 1. Returns 0 (all answered), 1 (no valid answer) or 2 (cancelled).
function Invoke-Wizard {
    param($Cfg, [hashtable]$Protected, [bool]$Running, [object[]]$Ports)
    Write-Section 'QUESTIONS'
    Write-Line 'INFO' 'Enter keeps the value in [brackets]. Where there is none, Enter cancels; nothing is changed then.'
    $result = {
        param($r)
        if ($r -eq 'cancelled') { return 2 }
        if ($r -eq 'invalid') { return 1 }
        return 0
    }

    if ((Get-DataVolumeState -Cfg $Cfg).State -ne 'ready') {
        for ($try = 1; $try -le 3; $try++) {
            $c = & $result (Request-Setting $Cfg 'DriveLetter' -Force:($try -gt 1)); if ($c) { return $c }
            Update-Derived $Cfg
            $state = Get-DataVolumeState -Cfg $Cfg
            if ($state.State -ne 'conflict') { break }
            Write-Line 'WARN' $state.Detail
            if ((Test-GivenFixed $Cfg 'DriveLetter') -or $try -eq 3) { return 1 }
        }
        $chosen = $null
        if ((Get-DataVolumeState -Cfg $Cfg).State -eq 'absent' -and $Cfg.DiskNumber -lt 0) {
            $cands = @(Get-StorageCandidates -Disks @(Get-Disk) -Protected $Protected)
            if ($Cfg.DataTarget -or $Cfg.DataTargetId) {
                $found = Resolve-DataTarget -Cfg $Cfg -Rows $cands
                $chosen = $found.Row
                if ($chosen -and $chosen.Kind -eq 'asis') {
                    $found.Why = "$($chosen.Key) is in use now ($($chosen.Users)) and cannot get a new letter"
                    $chosen = $null
                }
                if ($chosen) { if ($found.Note) { Write-Line 'INFO' $found.Note } }
                else {
                    Write-Line 'WARN' "$($found.Why). Mark the place again."
                    $Cfg.DataTarget = ''; $Cfg.DataTargetId = ''
                }
            }
            if (-not $chosen) {
                if ($cands.Count -eq 0) {
                    Write-StorageWhyNot -Empty $true
                    Write-Line 'FAIL' $script:NoPlaceText
                    return 1
                }
                Write-Line 'ASK' "Mark where the VMs go; Hyper-V's folders go there. A 'keep' line keeps its own drive letter; any other place gets $($Cfg.DriveLetter):."
                Show-Storage $cands
                Write-StorageWhyNot -Empty $false
                $pick = Select-Storage -Rows $cands -Letter $Cfg.DriveLetter
                if ($pick.Cancelled) { return 2 }
                if (-not $pick.Shown) {
                    Write-Line 'FAIL' 'The place for the VMs is marked in a window or a console list, never typed, and neither can be shown here (a remote session or no console). Run the script in the server''s own Windows PowerShell window, or give DataTarget in a JSON file (a key of the STORAGE list).'
                    return 1
                }
                $chosen = @($cands | Where-Object { $_.Key -eq $pick.Key }) | Select-Object -First 1
            }
            if ($chosen.Kind -eq 'asis') {
                # Marked as it is: that volume is the data volume under its own letter; nothing changes on it.
                $Cfg.DriveLetter = $chosen.Letter
                Update-Derived $Cfg
                $Cfg.DataTarget = ''; $Cfg.DataTargetId = ''
                Write-Line 'INFO' "The VMs go to $($Cfg.Root) on $($chosen.Letter):, which keeps its letter."
            }
            else {
                $Cfg.DataTarget = $chosen.Key
                $Cfg.DataTargetId = Get-PlaceId $chosen
            }
        }
        if ((Get-DataVolumeState -Cfg $Cfg).State -eq 'absent' -and (-not $chosen -or $chosen.Kind -ne 'volume')) { $c = & $result (Request-Setting $Cfg 'VolumeLabel'); if ($c) { return $c } }
    }
    foreach ($k in 'MigrationNetwork', 'MaxMigrations') { $c = & $result (Request-Setting $Cfg $k); if ($c) { return $c } }

    if ($Running) {
        $existing = @(Get-VMSwitch -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name) ($($_.SwitchType))" })
        if ($existing.Count -gt 0) { Write-Line 'INFO' ('Switches on this host: ' + ($existing -join ', ')) }
    }
    $c = & $result (Request-Setting $Cfg 'SwitchName'); if ($c) { return $c }
    if ($Running -and (Get-SwitchState $Cfg) -eq 'wrongtype') { Write-Line 'FAIL' "A switch named '$($Cfg.SwitchName)' exists but is not External."; return 1 }
    if (-not $Running -or (Get-SwitchState $Cfg) -eq 'absent') {
        $askAdapters = ($Cfg.Given -notcontains 'NetAdapterName')
        for ($try = 1; $try -le 3; $try++) {
            if ($askAdapters) {
                Write-Line 'ASK' "Mark the port(s) for the switch, at most $($script:MaxSwitchPorts) (two make a teamed switch). The network on them drops for a few seconds:"
                Show-Ports $Ports
                $pick = Select-Ports -Plan $Ports -Max $script:MaxSwitchPorts
                if ($pick.Cancelled) { return 2 }
                if (-not $pick.Shown) {
                    Write-Line 'FAIL' 'The ports are marked in a window or a console check list, never typed, and neither can be shown here (a remote session or no console). Run the script in the server''s own Windows PowerShell window (at the server or from the iDRAC virtual console), or give NetAdapterName in a JSON file.'
                    return 1
                }
                $Cfg.NetAdapterName = @($pick.Picked)
            }
            $sel = Resolve-PortSelection -Tokens $Cfg.NetAdapterName -Plan $Ports -Map @(Read-PortNameMap)
            $why = $sel.Error
            if (-not $why) {
                $Cfg.NetAdapterName = $sel.Targets
                $why = Get-AdapterProblem -Names $Cfg.NetAdapterName -Plan $Ports -SwitchName $Cfg.SwitchName
            }
            if (-not $why) { break }
            Write-Line 'WARN' $why
            if ($try -eq 3) { return 1 }
            if (-not $askAdapters) {
                if (Test-GivenFixed $Cfg 'NetAdapterName') { return 1 }
                $askAdapters = $true   # the saved ports do not fit this host now: they are marked again
            }
        }
    }

    $c = & $result (Request-Setting $Cfg 'VMName'); if ($c) { return $c }
    $vmExists = $Running -and [bool](Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue)
    if ($vmExists) { Write-Line 'INFO' "The VM $($Cfg.VMName) exists: it is kept as it is." }
    else {
        # The ports' driver VLAN tagged the VMs' traffic too: it is the default for the VM's card.
        if ($Cfg.Given -notcontains 'VMVlanId' -and [int]$Cfg.VMVlanId -eq 0) {
            $hv = Get-HostVlan -Cfg $Cfg -Plan $Ports
            if ($hv -eq 0 -and $Running -and (Get-SwitchState $Cfg) -eq 'ready') {
                $hc = @(Get-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -ErrorAction SilentlyContinue | Where-Object { "$($_.OperationMode)" -eq 'Access' -and [int]$_.AccessVlanId -gt 0 })
                if ($hc.Count -gt 0) { $hv = [int]$hc[0].AccessVlanId }
            }
            if ($hv -gt 0) { $Cfg.VMVlanId = $hv }
        }
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem
        for ($try = 1; $try -le 3; $try++) {
            $c = & $result (Request-Setting $Cfg 'CpuCount' -Force:($try -gt 1)); if ($c) { return $c }
            if (-not $cs.NumberOfLogicalProcessors -or $Cfg.CpuCount -le [int]$cs.NumberOfLogicalProcessors) { break }
            Write-Line 'WARN' "This host has $($cs.NumberOfLogicalProcessors) logical processors: give the VM at most that many."
            if ((Test-GivenFixed $Cfg 'CpuCount') -or $try -eq 3) { return 1 }
        }
        for ($try = 1; $try -le 3; $try++) {
            $c = & $result (Request-Setting $Cfg 'MemoryGB' -Force:($try -gt 1)); if ($c) { return $c }
            if (-not $cs.TotalPhysicalMemory -or ([int64]$Cfg.MemoryGB * 1GB) -lt [int64]$cs.TotalPhysicalMemory) { break }
            Write-Line 'WARN' ('This host has {0:N0} GB of memory: give the VM less.' -f ([int64]$cs.TotalPhysicalMemory / 1GB))
            if ((Test-GivenFixed $Cfg 'MemoryGB') -or $try -eq 3) { return 1 }
        }
        foreach ($k in 'DiskGB', 'GuestOS', 'VMVlanId') { $c = & $result (Request-Setting $Cfg $k); if ($c) { return $c } }
        $max = Get-MaxConfigVersion -Running $Running
        for ($try = 1; $try -le 3; $try++) {
            $c = & $result (Request-Setting $Cfg 'TargetVersion' -Force:($try -gt 1)); if ($c) { return $c }
            if ([version]$Cfg.TargetVersion -le $max) { break }
            Write-Line 'WARN' "This host makes VMs up to version $max, not $($Cfg.TargetVersion)."
            if ((Test-GivenFixed $Cfg 'TargetVersion') -or $try -eq 3) { return 1 }
        }
        if ($Cfg.Given -notcontains 'IsoPath') {
            Write-Line 'ASK' 'Where is the installation ISO? A file window opens if this server has a desktop.'
            $picked = Show-IsoDialog
            $t = $null
            if ($picked) { $t = Test-SettingValue -Spec (Get-SettingSpec 'IsoPath') -Value $picked }
            if ($t -and $t.Ok) { $Cfg.IsoPath = $t.Value; Write-Line 'OK' "ISO: $($Cfg.IsoPath)" }
            else {
                if ($t) { Write-Line 'WARN' $t.Reason }
                $c = & $result (Request-Setting $Cfg 'IsoPath' -Force); if ($c) { return $c }
            }
        }
    }
    if (-not $Running) { $c = & $result (Request-Setting $Cfg 'RestartIfNeeded'); if ($c) { return $c } }
    Update-Derived $Cfg
    Save-Answers $Cfg
    return 0
}

function Copy-IsoToDataVolume {
    param($Cfg, [string]$Source)
    $target = Join-Path $Cfg.IsoDir ([System.IO.Path]::GetFileName($Source))
    if ($Source -ieq $target) { return $target }
    $sourceLength = (Get-Item -LiteralPath $Source).Length
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        if ((Get-Item -LiteralPath $target).Length -eq $sourceLength) { return $target }
        throw "A different file named $target already exists. Rename or remove it, then run the script again."
    }
    if (-not (Test-Path -LiteralPath $Cfg.IsoDir)) { $null = New-Item -ItemType Directory -Path $Cfg.IsoDir }
    $partial = "$target.partial"
    Write-Line 'INFO' ('Copying the ISO ({0}) to {1} ...' -f (Format-Size $sourceLength), $target)
    Copy-Item -LiteralPath $Source -Destination $partial -Force
    if ((Get-Item -LiteralPath $partial).Length -ne $sourceLength) { throw "The copy of the ISO to $partial is incomplete." }
    Rename-Item -LiteralPath $partial -NewName ([System.IO.Path]::GetFileName($target))
    return $target
}

# ======================================================================== disks

# The drive letters whose volumes are never touched: C:, the Windows drive, the page file, this
# script, its log and TEMP. Letter -> reason.
function Get-ProtectedLetters {
    $letters = [ordered]@{ 'C' = 'holds C:' }
    $places = @("$env:SystemDrive", "$PSScriptRoot", "$script:LogFile", "$env:TEMP")
    foreach ($pf in @(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction SilentlyContinue)) { $places += "$($pf.Name)" }
    foreach ($place in $places) {
        if ($place -match '^([A-Za-z]):') {
            $l = $Matches[1].ToUpper()
            if (-not $letters.Contains($l)) { $letters[$l] = "holds $($l): (Windows, page file, this script, its log or TEMP)" }
        }
    }
    return $letters
}

function Get-ProtectedDisks {
    param([object[]]$Disks)
    $protected = @{}
    $add = {
        param([int]$Num, [string]$Why)
        if (-not $protected.ContainsKey($Num)) { $protected[$Num] = $Why }
        elseif ($protected[$Num] -notlike "*$Why*") { $protected[$Num] = $protected[$Num] + "; $Why" }
    }
    foreach ($d in $Disks) {
        if ($d.IsBoot) { & $add ([int]$d.Number) 'boot disk' }
        if ($d.IsSystem) { & $add ([int]$d.Number) 'system disk' }
    }
    $letters = Get-ProtectedLetters
    foreach ($l in @($letters.Keys)) {
        foreach ($p in @(Get-Partition -DriveLetter $l -ErrorAction SilentlyContinue)) { & $add ([int]$p.DiskNumber) $letters[$l] }
    }
    return $protected
}

# Offline disks are never empty here: Windows keeps a shared SAS/SCSI LUN offline because
# another host may own it, and a disk used whole by another OS also reads as RAW.
function Test-DiskIsEmpty {
    param($Disk)
    if ($Disk.IsOffline) { return $false }
    $style = "$($Disk.PartitionStyle)"
    if ($style -eq 'RAW') { return $true }
    if ($style -ne 'GPT') { return $false }
    foreach ($p in @(Get-Partition -DiskNumber $Disk.Number -ErrorAction SilentlyContinue)) {
        if ("$($p.Type)" -ne 'Reserved') { return $false }
    }
    return $true
}

# Do: USE (picked by itself: an empty PERC virtual disk, bus RAID), CHOOSE (empty, other bus:
# used only when its number is given), SKIP (never used; Reason says why).
function Get-DiskRow {
    param($Disk, [hashtable]$Protected, [int64]$MinBytes)
    $n = [int]$Disk.Number
    $reason = ''
    if ($Protected.ContainsKey($n)) { $reason = $Protected[$n] }
    elseif ($Disk.IsBoot -or $Disk.IsSystem) { $reason = 'boot or system disk' }
    elseif ("$($Disk.BusType)" -in $script:SkipBusTypes) { $reason = "bus type $($Disk.BusType) is never used" }
    elseif ($Disk.IsClustered) { $reason = 'belongs to a cluster' }
    elseif ($Disk.IsOffline) { $reason = 'offline: it may belong to another host. If it is yours, bring it online in Disk Management, then run again' }
    elseif ($Disk.IsReadOnly) { $reason = 'read-only: it may belong to another host or be a snapshot. If it is yours, clear read-only in Disk Management (diskpart), then run again' }
    elseif ([int64]$Disk.Size -lt $MinBytes) { $reason = 'smaller than ' + (Format-Size $MinBytes) }
    elseif (-not (Test-DiskIsEmpty $Disk)) { $reason = 'not empty (holds partitions, or MBR): never erased by this script' }
    $do = 'SKIP'
    if (-not $reason) {
        $do = 'USE'
        if ("$($Disk.BusType)" -ne 'RAID') { $do = 'CHOOSE'; $reason = "bus $($Disk.BusType), not a PERC virtual disk: used only when chosen by DiskNumber" }
    }
    return [pscustomobject]@{
        Number = $n; Do = $do; Size = (Format-Size $Disk.Size); Bus = "$($Disk.BusType)"
        Style = "$($Disk.PartitionStyle)"; Name = "$($Disk.FriendlyName)"; Reason = $reason
        UniqueId = "$($Disk.UniqueId)"; Use = ($do -eq 'USE'); Choosable = ($do -ne 'SKIP')
    }
}

function Select-DataDisk {
    param($Cfg, [object[]]$Rows)
    $usable = @($Rows | Where-Object { $_.Use })
    if ($Cfg.DiskNumber -ge 0) {
        $row = @($Rows | Where-Object { $_.Number -eq $Cfg.DiskNumber }) | Select-Object -First 1
        if (-not $row) { return @{ Row = $null; Reason = "disk $($Cfg.DiskNumber) does not exist" } }
        if (-not $row.Choosable) { return @{ Row = $null; Reason = "disk $($Cfg.DiskNumber) cannot be used: $($row.Reason)" } }
        if ($Cfg.DiskUniqueId -and $row.UniqueId -ne $Cfg.DiskUniqueId) {
            return @{ Row = $null; Reason = "disk $($Cfg.DiskNumber) is not the disk that was chosen (its UniqueId differs: the disk numbers changed). Choose the disk again." }
        }
        return @{ Row = $row; Reason = '' }
    }
    if ($usable.Count -eq 1) { return @{ Row = $usable[0]; Reason = '' } }
    $choosable = @($Rows | Where-Object { $_.Choosable })
    if ($usable.Count -eq 0 -and $choosable.Count -gt 0) {
        return @{ Row = $null; Reason = ('no PERC virtual disk qualifies; disk(s) {0} could be used: choose one with DiskNumber.' -f (($choosable | ForEach-Object { $_.Number }) -join ', ')) }
    }
    if ($usable.Count -eq 0) {
        return @{ Row = $null; Reason = ('no empty disk of at least {0} was found. Create the virtual disk in the PERC first (iDRAC: Storage > Virtual Disks), and make sure it holds no partitions.' -f (Format-Size $Cfg.MinBytes)) }
    }
    return @{ Row = $null; Reason = ('{0} disks qualify ({1}): choose one with DiskNumber.' -f $usable.Count, (($usable | ForEach-Object { $_.Number }) -join ', ')) }
}

# The drive letter of a partition, or '' when it has none (Windows reports a NUL character then).
function Get-PartLetter {
    param($Partition)
    $l = "$($Partition.DriveLetter)"
    if ($l -match '^[A-Za-z]$') { return $l.ToUpper() }
    return ''
}

# Every place the VMs can go, each with a key for the STORAGE list and DataTarget:
#   volume  an existing NTFS or ReFS volume (D:, or Disk1Part3 without a letter): it gets the drive
#           letter of the settings; nothing on it is erased
#   asis    "keep D:": an existing volume with a letter, used as it is under that letter (then it is
#           the data volume); the only choice for a volume that something uses by its letter (a share,
#           a service, SQL Server, the page file, this script ...)
#   free    the largest free space on a GPT disk (Disk0Free), also on the disk of C:: a new volume there
#   disk    a RAW disk (Disk2): ERASED and set up whole
# Never listed: C:, the Windows, boot, system, EFI, reserved, recovery and hidden partitions, USB/SD/
# virtual/iSCSI/Fibre Channel disks, clustered, offline or read-only disks, and places under 100 GB.
# Storage Spaces virtual disks are listed. Every disk or partition of 100 GB or more that gives no
# place leaves a line in $script:StorageWhyNot that says why and how to change that.
function Get-StorageCandidates {
    param([object[]]$Disks, [hashtable]$Protected)
    $min = $script:MinTargetBytes
    $letters = Get-ProtectedLetters
    $script:StorageWhyNot = @()
    $rows = @()
    foreach ($d in @($Disks | Sort-Object Number)) {
        $n = [int]$d.Number
        $big = ([int64]$d.Size -ge $min)
        $head = 'disk {0} {1} ({2}, {3})' -f $n, "$($d.FriendlyName)", (Format-Size $d.Size), "$($d.BusType)"
        $skip = ''
        if ("$($d.BusType)" -in $script:SkipPlaceBusTypes) { $skip = 'USB, SD, virtual, iSCSI and Fibre Channel disks are not used for the VMs' }
        elseif ($d.IsClustered) { $skip = 'a disk of a failover cluster is not used' }
        elseif ($d.IsOffline) { $skip = "it is offline. If it belongs to this server only, bring it online (Disk Management: right-click the disk > Online, or Set-Disk -Number $n -IsOffline `$false), then run again" }
        elseif ($d.IsReadOnly) { $skip = "it is read-only. If it belongs to this server only: Set-Disk -Number $n -IsReadOnly `$false, then run again" }
        if ($skip) {
            if ($big) { $script:StorageWhyNot += [pscustomobject]@{ Text = "${head}: $skip."; OnlyWhenEmpty = $false } }
            continue
        }
        $style = "$($d.PartitionStyle)"
        $serial = "$($d.SerialNumber)".Trim()
        $sn = ''
        if ($serial) { $sn = ", serial $serial" }
        $diskText = 'disk {0} {1} ({2}, {3}{4})' -f $n, "$($d.FriendlyName)", (Format-Size $d.Size), "$($d.BusType)", $sn
        if ($Protected.ContainsKey($n)) { $diskText += ', with Windows' }
        $parts = @()
        if ($style -ne 'RAW') { $parts = @(Get-Partition -DiskNumber $n -ErrorAction SilentlyContinue) }
        $onlyMsr = (@($parts | Where-Object { "$($_.Type)" -ne 'Reserved' }).Count -eq 0)
        $before = $rows.Count
        $holdsC = $false
        if ($style -eq 'RAW') {
            if (-not $Protected.ContainsKey($n) -and $big) {
                $rows += [pscustomobject]@{ Key = "Disk$n"; Kind = 'disk'; DiskNumber = $n; PartitionNumber = 0; Letter = ''; Offset = [int64]0
                    SizeBytes = [int64]$d.Size; FreeBytes = [int64]$d.Size; Label = ''; FileSystem = ''; Disk = $diskText; DiskUniqueId = "$($d.UniqueId)"
                    Serial = $serial; OnlyMsr = $false; Users = ''; What = 'RAW disk: ERASED and set up whole (GPT, NTFS 64 KB)' }
            }
            continue
        }
        foreach ($p in $parts) {
            $letter = Get-PartLetter $p
            if ($letter -eq 'C') { $holdsC = $true; continue }
            if ($p.IsBoot -or $p.IsSystem -or "$($p.Type)" -in @('System', 'Reserved')) { continue }
            $partText = 'disk {0} partition {1} ({2}{3})' -f $n, [int]$p.PartitionNumber, $(if ($letter) { "$($letter):, " } else { '' }), (Format-Size $p.Size)
            if ([int64]$p.Size -lt $min) { continue }
            if ($p.IsHidden -or $p.IsShadowCopy -or $p.NoDefaultDriveLetter -or "$($p.Type)" -in @('Recovery', 'Unknown')) {
                $script:StorageWhyNot += [pscustomobject]@{ Text = "${partText}: a hidden, recovery or backup partition is not used."; OnlyWhenEmpty = $false }
                continue
            }
            $vol = $p | Get-Volume -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $vol -or "$($vol.FileSystem)" -notin @('NTFS', 'ReFS')) {
                $fs = 'no file system'
                if ($vol -and "$($vol.FileSystem)") { $fs = "the file system $($vol.FileSystem)" }
                $script:StorageWhyNot += [pscustomobject]@{ Text = "${partText}: it has $fs, not NTFS or ReFS. If it holds nothing you need, format it NTFS in Disk Management, then run again."; OnlyWhenEmpty = $false }
                continue
            }
            # A volume that Windows, this run or another program uses by its letter keeps it: the VMs
            # can go on it as it is (then it is the data volume under its own letter).
            $users = ''
            if ($letter -and $letters.Contains($letter)) { $users = 'Windows, the page file, this script, its log or TEMP' }
            elseif ($letter) { $users = (@(Get-LetterUsers -Letter $letter) -join ', ') }
            $base = @{ DiskNumber = $n; PartitionNumber = [int]$p.PartitionNumber; Letter = $letter; Offset = [int64]$p.Offset
                SizeBytes = [int64]$p.Size; FreeBytes = [int64]$vol.SizeRemaining; Label = "$($vol.FileSystemLabel)"; FileSystem = "$($vol.FileSystem)"
                Disk = $diskText; DiskUniqueId = "$($d.UniqueId)"; Serial = $serial; OnlyMsr = $false; Users = $users }
            if (-not $users) {
                $key = "Disk$($n)Part$([int]$p.PartitionNumber)"
                if ($letter) { $key = "$($letter):" }
                $rows += [pscustomobject](@{ Key = $key; Kind = 'volume'; What = 'existing volume: gets the new letter, nothing is erased' } + $base)
            }
            if ($letter) {
                $what = "keeps $($letter):, the VMs go to $($letter):\Hyper-V; nothing changes"
                if ($users) { $what = "in use, keeps the letter $($letter): ($users)" }
                $rows += [pscustomobject](@{ Key = "keep $($letter):"; Kind = 'asis'; What = $what } + $base)
            }
        }
        $free = [int64]$d.LargestFreeExtent
        if ($style -eq 'GPT' -and $free -ge $min) {
            $rows += [pscustomobject]@{ Key = "Disk$($n)Free"; Kind = 'free'; DiskNumber = $n; PartitionNumber = 0; Letter = ''; Offset = [int64]0
                SizeBytes = $free; FreeBytes = $free; Label = ''; FileSystem = ''; Disk = $diskText
                DiskUniqueId = "$($d.UniqueId)"; Serial = $serial; OnlyMsr = $onlyMsr; Users = ''
                What = 'free space: a new volume there, the other partitions stay' }
        }
        elseif ($style -eq 'MBR' -and $free -ge $min) {
            $script:StorageWhyNot += [pscustomobject]@{ Text = ("{0}: its {1} of free space is not used: it is an MBR disk (a volume on it ends at 2 TB). If the disk holds nothing you need, convert it to GPT (Disk Management: delete its volumes, then right-click the disk > Convert to GPT Disk) and run again." -f $head, (Format-Size $free)); OnlyWhenEmpty = $false }
        }
        if ($holdsC -and $big -and $rows.Count -eq $before) {
            $why = "${head}: it holds C: and has no free space of 100 GB or more, and C: itself is never used for the VMs. Shrink C: to make room (Disk Management: right-click C: > Shrink Volume): the freed space is then listed."
            if ($style -ne 'GPT') { $why = "${head}: it holds C:, and C: itself is never used for the VMs; it is an MBR disk, whose free space is not used. Make a second virtual disk in the PERC (iDRAC: Storage > Virtual Disks), then run again." }
            $script:StorageWhyNot += [pscustomobject]@{ Text = $why; OnlyWhenEmpty = $true }
        }
    }
    return $rows
}

# Why big disks and partitions are not in the STORAGE list, with what to do (see Get-StorageCandidates).
function Write-StorageWhyNot {
    param([bool]$Empty)
    foreach ($w in @($script:StorageWhyNot)) {
        if ($w.OnlyWhenEmpty -and -not $Empty) { continue }
        Write-Line 'INFO' "Not listed: $($w.Text)"
    }
}

# What on this server uses a drive letter: shares, service programs, AD DS and SYSVOL, SQL Server,
# DHCP, WSUS, IIS, DFS Replication, the search index, page file settings, crash dumps, VMs. A volume
# that something uses never gets a new letter: those would break. Data that other programs keep on a
# volume is not found here; the CONFIRM step says so.
function Get-LetterUsers {
    param([string]$Letter)
    $root = "$($Letter):\"
    $on = { param($Path) ("$Path".Trim().Trim('"')) -like "$root*" }
    $users = @()
    foreach ($sh in @(Get-CimInstance -ClassName Win32_Share -ErrorAction SilentlyContinue)) {
        if ([int64]$sh.Type -eq 0 -and (& $on $sh.Path)) { $users += "share $($sh.Name)" }
    }
    foreach ($sv in @(Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue)) {
        if (& $on $sv.PathName) { $users += "service $($sv.Name)" }
    }
    $keys = @(
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Parameters'; Names = @('DSA Database file', 'Database log files path'); What = 'the AD DS database' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters'; Names = @('SysVol'); What = 'SYSVOL' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'; Names = @('DumpFile', 'DedicatedDumpFile', 'MinidumpDir'); What = 'the crash dump' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; Names = @('PagingFiles'); What = 'a page file setting' },
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\DHCPServer\Parameters'; Names = @('DatabasePath', 'BackupDatabasePath'); What = 'the DHCP database' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Update Services\Server\Setup'; Names = @('ContentDir'); What = 'the WSUS content' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows Search'; Names = @('DataDirectory'); What = 'the search index' })
    foreach ($inst in @(Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server' -ErrorAction SilentlyContinue | Where-Object { "$($_.PSChildName)" -match '^MSSQL\d+\.' })) {
        $keys += @{ Path = "$($inst.PSPath)\MSSQLServer"; Names = @('DefaultData', 'DefaultLog', 'BackupDirectory'); What = "SQL Server $($inst.PSChildName)" }
        $keys += @{ Path = "$($inst.PSPath)\Setup"; Names = @('SQLDataRoot'); What = "SQL Server $($inst.PSChildName)" }
    }
    foreach ($k in $keys) {
        $item = Get-ItemProperty -LiteralPath $k.Path -ErrorAction SilentlyContinue
        if (-not $item) { continue }
        $hit = $false
        foreach ($name in $k.Names) { foreach ($v in @($item.$name)) { if (& $on $v) { $hit = $true } } }
        if ($hit) { $users += $k.What }
    }
    $iis = ''
    if ($env:windir) { $iis = Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config' }
    if ($iis -and (Test-Path -LiteralPath $iis -PathType Leaf)) {
        if (Select-String -LiteralPath $iis -Pattern ('physicalPath="' + [regex]::Escape($root)) -Quiet) { $users += 'an IIS site' }
    }
    try {
        foreach ($rf in @(Get-CimInstance -Namespace 'root\MicrosoftDfs' -ClassName DfsrReplicatedFolderConfig -ErrorAction Stop)) {
            if (& $on $rf.RootPath) { $users += 'DFS Replication'; break }
        }
    }
    catch { $null = $_ }
    if (Get-Command -Name Get-VM -ErrorAction SilentlyContinue) {
        foreach ($vm in @(Get-VM -ErrorAction SilentlyContinue)) {
            $paths = @($vm.Path, $vm.ConfigurationLocation, $vm.SnapshotFileLocation) + @($vm.HardDrives | ForEach-Object { $_.Path })
            if (@($paths | Where-Object { & $on $_ }).Count -gt 0) { $users += "the VM $($vm.Name)" }
        }
    }
    return @($users | Select-Object -Unique)
}

# The identity of a place, saved with its key: disk and partition numbers can change between runs
# (a virtual disk added in the PERC, a USB stick at boot); the disk's UniqueId (or, without one, its
# serial number), the offset of a partition and the size of a free space do not.
function Get-PlaceId {
    param($Row)
    $diskId = "$($Row.DiskUniqueId)"
    if (-not $diskId -and "$($Row.Serial)") { $diskId = "sn-$($Row.Serial)" }
    if (-not $diskId) { return '' }
    switch ($Row.Kind) {
        'volume' { return ('volume:{0}:{1}' -f $diskId, $Row.Offset) }
        'asis' { return ('asis:{0}:{1}' -f $diskId, $Row.Offset) }
        'free' { return ('free:{0}:{1}' -f $diskId, $Row.SizeBytes) }
        default { return ('raw:{0}' -f $diskId) }
    }
}

# True when the row is the place of the saved identity. A RAW disk that holds only the reserved (MSR)
# partition now (a step 1 that stopped after Initialize-Disk) is listed as its free space: still the
# same empty disk.
function Test-PlaceMatch {
    param($Row, [string]$Id)
    if (-not $Id) { return $false }
    if ((Get-PlaceId $Row) -eq $Id) { return $true }
    if ($Row.Kind -ne 'free' -or -not $Row.OnlyMsr) { return $false }
    return ($Id -eq ((Get-PlaceId ([pscustomobject]@{ Kind = 'disk'; DiskUniqueId = $Row.DiskUniqueId; Serial = $Row.Serial }))))
}

# The marked place in the STORAGE list. With a saved identity, the key and the identity must name the
# same place: an edited key that names another place, or an identity that is gone, is never guessed
# at. Returns @{ Row; Why; Fix; Note } (Why: the reason when there is no row; Fix: what to change in a
# settings file; Note: an INFO line).
function Resolve-DataTarget {
    param($Cfg, [object[]]$Rows)
    $again = 'Mark it again (-Apply, the questions), or set DataTarget to a key of the STORAGE list above and DataTargetId to empty.'
    $byKey = $null
    if ($Cfg.DataTarget) { $byKey = @($Rows | Where-Object { $_.Key -eq $Cfg.DataTarget }) | Select-Object -First 1 }
    if (-not $Cfg.DataTargetId) {
        if ($byKey) { return @{ Row = $byKey; Why = ''; Fix = ''; Note = '' } }
        $keep = @($Rows | Where-Object { $_.Kind -eq 'asis' -and $_.Key -eq "keep $($Cfg.DataTarget)" }) | Select-Object -First 1
        if ($keep) {
            return @{ Row = $null; Why = "$($Cfg.DataTarget) is in use ($($keep.Users)) and keeps its letter"; Fix = "To put the VMs on it as it is, set DriveLetter to $($keep.Letter) and DataTarget to empty."; Note = '' }
        }
        return @{ Row = $null; Why = "DataTarget '$($Cfg.DataTarget)' is not in the STORAGE list"; Fix = 'Set DataTarget to a key of the STORAGE list above.'; Note = '' }
    }
    $byId = @($Rows | Where-Object { Test-PlaceMatch -Row $_ -Id $Cfg.DataTargetId }) | Select-Object -First 1
    if (-not $byId) {
        return @{ Row = $null; Why = "the place marked before (DataTarget '$($Cfg.DataTarget)') is not in the STORAGE list any more: it changed since it was marked"; Fix = $again; Note = '' }
    }
    if ($byKey -and $byKey.Key -ne $byId.Key) {
        return @{ Row = $null; Why = ("DataTarget '{0}' and the saved identity of the place (DataTargetId) name different places: {0} and {1}" -f $Cfg.DataTarget, $byId.Key); Fix = $again; Note = '' }
    }
    $note = ''
    if ($Cfg.DataTarget -and $byId.Key -ne $Cfg.DataTarget) { $note = "The place marked as $($Cfg.DataTarget) is now $($byId.Key) (the disk numbers changed): $($byId.Key) is used." }
    return @{ Row = $byId; Why = ''; Fix = ''; Note = $note }
}

function Format-StorageLine {
    param($Row)
    $now = '-'
    if ($Row.Kind -in @('volume', 'asis')) {
        $now = '{0} {1} {2}, {3} free' -f $(if ($Row.Letter) { "$($Row.Letter):" } else { 'no letter' }), "'$($Row.Label)'", $Row.FileSystem, (Format-Size $Row.FreeBytes)
    }
    return ('{0,-12} {1,-9} {2,-58} {3,-34} {4}' -f $Row.Key, (Format-Size $Row.SizeBytes), $Row.What, $now, $Row.Disk)
}

function Show-Storage {
    param([object[]]$Rows)
    Write-Table (@($Rows) | ForEach-Object {
            $now = '-'
            if ($_.Kind -in @('volume', 'asis')) { $now = '{0} ''{1}'' {2}, {3} free' -f $(if ($_.Letter) { "$($_.Letter):" } else { 'no letter' }), $_.Label, $_.FileSystem, (Format-Size $_.FreeBytes) }
            [pscustomobject]@{ Key = $_.Key; Size = (Format-Size $_.SizeBytes); 'What happens' = $_.What; Now = $now; Where = $_.Disk }
        })
}

# Way 1 marks the place for the VMs, never types it. Returns @{ Key; Cancelled; Shown }.
function Select-Storage {
    param([object[]]$Rows, [string]$Letter)
    $lines = @($Rows | ForEach-Object { Format-StorageLine $_ })
    $label = "Mark the ONE place for the VMs; Hyper-V's folders go there. A 'keep' line keeps its own drive letter; any other place gets $($Letter):. An existing volume keeps its data."
    $r = Show-MarkDialog -Title 'Where the VMs go' -Label $label -Lines $lines -Max 1
    if (-not $r.Shown) {
        $keys = @(for ($i = 1; $i -le $Rows.Count; $i++) { Get-PortKey $i })
        $r = Show-MarkList -Lines $lines -Keys $keys -Max 1
    }
    $key = ''
    if (@($r.Indexes).Count -gt 0) { $key = $Rows[[int]@($r.Indexes)[0]].Key }
    return @{ Key = $key; Cancelled = $r.Cancelled; Shown = $r.Shown }
}

# The chosen place, checked again right before the change: the same partition (offset) or the same disk.
function Assert-TargetStillSafe {
    param($Target)
    $d = Get-Disk -Number $Target.DiskNumber -ErrorAction Stop
    if ("$($d.UniqueId)" -ne $Target.DiskUniqueId -or "$($d.SerialNumber)".Trim() -ne "$($Target.Serial)") {
        throw "disk $($Target.DiskNumber) is no longer the disk of the plan (the disk numbers changed). Nothing was changed."
    }
    if ($Target.Kind -eq 'volume') {
        $p = Get-Partition -DiskNumber $Target.DiskNumber -PartitionNumber $Target.PartitionNumber -ErrorAction Stop
        if ([int64]$p.Offset -ne $Target.Offset) { throw "partition $($Target.PartitionNumber) of disk $($Target.DiskNumber) changed since the plan. Nothing was changed." }
    }
    if ($Target.Kind -eq 'free' -and [int64]$d.LargestFreeExtent -ne [int64]$Target.SizeBytes) {
        throw ('the free space on disk {0} changed since the plan ({1}, now {2}). Nothing was changed.' -f $Target.DiskNumber, (Format-Size $Target.SizeBytes), (Format-Size $d.LargestFreeExtent))
    }
}

# Formats a partition made by this run, tried three times (the new volume may not be visible yet).
function Format-NewPartition {
    param($Cfg, $Partition, [int]$DiskNumber)
    for ($try = 1; $try -le 3; $try++) {
        try {
            $null = Format-Volume -Partition $Partition -FileSystem NTFS -AllocationUnitSize 65536 -NewFileSystemLabel $Cfg.VolumeLabel -Confirm:$false -ErrorAction Stop
            return
        }
        catch {
            if ($try -eq 3) { throw "the partition on disk $DiskNumber was made, but formatting it failed three times: $($_.Exception.Message)" }
            Start-Sleep -Seconds 5
        }
    }
}

# Makes the chosen place the data volume with the drive letter of the settings.
function Set-DataTarget {
    param($Cfg, $Target)
    Assert-TargetStillSafe $Target
    switch ($Target.Kind) {
        'volume' {
            if ($Target.Letter -ne $Cfg.DriveLetter) {
                Set-Partition -DiskNumber $Target.DiskNumber -PartitionNumber $Target.PartitionNumber -NewDriveLetter $Cfg.DriveLetter -ErrorAction Stop
            }
        }
        'free' {
            $part = New-Partition -DiskNumber $Target.DiskNumber -UseMaximumSize -DriveLetter $Cfg.DriveLetter -ErrorAction Stop
            Format-NewPartition -Cfg $Cfg -Partition $part -DiskNumber $Target.DiskNumber
        }
        'disk' {
            if ("$((Get-Disk -Number $Target.DiskNumber -ErrorAction Stop).PartitionStyle)" -ne 'RAW') { throw "disk $($Target.DiskNumber) is no longer empty. Nothing was changed." }
            Initialize-Disk -Number $Target.DiskNumber -PartitionStyle GPT -ErrorAction Stop
            $part = New-Partition -DiskNumber $Target.DiskNumber -UseMaximumSize -DriveLetter $Cfg.DriveLetter -ErrorAction Stop
            Format-NewPartition -Cfg $Cfg -Partition $part -DiskNumber $Target.DiskNumber
        }
    }
}

# Returns @{ State = ready | absent | conflict; Detail }.
function Get-DataVolumeState {
    param($Cfg)
    $l = $Cfg.DriveLetter
    $vol = Get-Volume -DriveLetter $l -ErrorAction SilentlyContinue
    if (-not $vol) {
        if (Get-PSDrive -Name $l -PSProvider FileSystem -ErrorAction SilentlyContinue) {
            return @{ State = 'conflict'; Detail = "$($l): is taken by a network or substituted drive. Choose another drive letter." }
        }
        return @{ State = 'absent'; Detail = '' }
    }
    if ("$($vol.DriveType)" -ne 'Fixed') { return @{ State = 'conflict'; Detail = "$($l): is a $($vol.DriveType) drive. Choose another drive letter." } }
    $part = @(Get-Partition -DriveLetter $l -ErrorAction SilentlyContinue) | Select-Object -First 1
    if ($part -and ($part.IsBoot -or $part.IsSystem)) {
        return @{ State = 'conflict'; Detail = "$($l): is the Windows or system volume. Choose another drive letter." }
    }
    $fs = "$($vol.FileSystem)"
    if (($fs -eq '' -or $fs -eq 'RAW') -and $part) {
        return @{ State = 'conflict'; Detail = ("{0}: has no file system the script can use (disk {1}). If it is the partition this script made and its format failed, format it yourself, then run again:  Format-Volume -DriveLetter {0} -FileSystem NTFS -AllocationUnitSize 65536 -NewFileSystemLabel '{2}'. If you do not know what it is, do not format it." -f $l, $part.DiskNumber, $Cfg.VolumeLabel) }
    }
    if ($fs -notin @('NTFS', 'ReFS')) {
        return @{ State = 'conflict'; Detail = "$($l): has the file system '$fs', not NTFS or ReFS." }
    }
    if ([int64]$vol.Size -lt $script:MinTargetBytes) {
        return @{ State = 'conflict'; Detail = ('{0}: is only {1}. Choose another drive letter.' -f $l, (Format-Size $vol.Size)) }
    }
    return @{ State = 'ready'; Detail = ('{0}: {1}, {2}, {3}, {4} free' -f $l, $vol.FileSystemLabel, (Format-Size $vol.Size), $fs, (Format-Size $vol.SizeRemaining)) }
}

function Assert-DiskStillSafe {
    param($Cfg, $Row)
    $disk = Get-Disk -Number $Row.Number -ErrorAction Stop
    $now = Get-DiskRow -Disk $disk -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -MinBytes $Cfg.MinBytes
    if (-not $now.Choosable -or $now.UniqueId -ne $Row.UniqueId) {
        throw "Disk $($Row.Number) changed since the plan ($($now.Reason)). Nothing was erased."
    }
}

function Initialize-DataDisk {
    param($Cfg, $Row)
    Assert-DiskStillSafe -Cfg $Cfg -Row $Row
    $n = $Row.Number
    $disk = Get-Disk -Number $n -ErrorAction Stop
    # Storage cmdlets are module functions: they do not see this script's Stop preference.
    if ("$($disk.PartitionStyle)" -eq 'RAW') { Initialize-Disk -Number $n -PartitionStyle GPT -ErrorAction Stop }
    $part = New-Partition -DiskNumber $n -UseMaximumSize -DriveLetter $Cfg.DriveLetter -ErrorAction Stop
    # The partition object this run made is formatted, not the letter: the new volume may not
    # be visible under its letter yet ("No MSFT_Volume objects found").
    Format-NewPartition -Cfg $Cfg -Partition $part -DiskNumber $n
}

# ======================================================================== Hyper-V role and host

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
    Set-VMHost -VirtualMachineMigrationAuthenticationType Kerberos -VirtualMachineMigrationPerformanceOption SMB -MaximumVirtualMachineMigrations $Cfg.MaxMigrations
    $have = @(Get-VMMigrationNetwork | ForEach-Object { "$($_.Subnet)" })
    if ($Cfg.MigrationNetwork) {
        if ($have -notcontains $Cfg.MigrationNetwork) { Add-VMMigrationNetwork -Subnet $Cfg.MigrationNetwork }
        Set-VMHost -UseAnyNetworkForMigration $false
    }
    elseif ($have.Count -eq 0) {
        Set-VMHost -UseAnyNetworkForMigration $true
    }
}

function Get-MissingFirewallRules {
    $missing = @()
    foreach ($rule in $script:FirewallRules) {
        $r = Get-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue
        if (-not $r -or "$($r.Enabled)" -ne 'True') { $missing += $rule }
    }
    return $missing
}

function Add-FirewallRules {
    param([object[]]$Rules)
    foreach ($rule in $Rules) {
        if (Get-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue) {
            Enable-NetFirewallRule -Name $rule.Name -ErrorAction Stop
        }
        else {
            $null = New-NetFirewallRule -Name $rule.Name -DisplayName $rule.Display -Direction Inbound -Protocol TCP `
                -LocalPort $rule.Port -Action Allow -Profile Domain, Private -ErrorAction Stop
        }
    }
}

# ======================================================================== switch

# absent | ready | wrongtype | unknown (no name yet)
function Get-SwitchState {
    param($Cfg)
    if (-not $Cfg.SwitchName) { return 'unknown' }
    $sw = @(Get-VMSwitch -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $Cfg.SwitchName }) | Select-Object -First 1
    if (-not $sw) { return 'absent' }
    if ("$($sw.SwitchType)" -ne 'External') { return 'wrongtype' }
    return 'ready'
}

function Get-ObjProp {
    param($Obj, [string[]]$Names)
    foreach ($n in $Names) {
        if ($Obj -and $Obj.PSObject.Properties[$n] -and "$($Obj.$n)" -ne '') { return $Obj.$n }
    }
    return $null
}

# The VLAN ID set in a port's driver, with the advanced property that holds it: @{ Vlan; Keyword }.
# Drivers call it VlanID, VLanID or *VlanID; some only show it by the display name "VLAN ID".
function Get-PortVlanInfo {
    param([string]$Name)
    $props = @(Get-NetAdapterAdvancedProperty -Name $Name -ErrorAction SilentlyContinue | Where-Object {
            "$($_.RegistryKeyword)" -match '^\*?VLanID$' -or "$($_.DisplayName)" -match '^VLAN ?ID$|^VLAN Identifier$' })
    foreach ($p in $props) {
        $v = @(@($p.RegistryValue) | Where-Object { "$_" -match '^\d+$' } | ForEach-Object { [int]"$_" })
        if ($v.Count -gt 0) { return @{ Vlan = $v[0]; Keyword = "$($p.RegistryKeyword)" } }
    }
    return @{ Vlan = 0; Keyword = 'VlanID' }
}

# A real address of the host: not the self-assigned 169.254.x.x a DHCP port gets when no DHCP server
# answers (common on ports meant for VM traffic only), and not a Duplicate or Invalid one. A fixed
# address that is still Tentative (just after boot) counts.
function Test-RealAddress {
    param($Address)
    if ("$($Address.IPAddress)" -like '169.254.*') { return $false }
    return ("$($Address.AddressState)" -notin @('Duplicate', 'Invalid'))
}

# Every physical port of the server with the name it gets. A port already named PortN keeps that
# name, so the numbers stay the same from run to run; the others get the free numbers in hardware
# order (PCI segment, bus, device, function; ports without full PCI data after them, by MAC).
# The iDRAC USB card (Remote NDIS) and other USB cards are left out.
function Get-PortPlan {
    $nics = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object {
            "$($_.PnPDeviceID)" -notlike 'USB\*' -and "$($_.InterfaceDescription)" -notmatch 'Remote NDIS|USB' })
    $hw = @{}
    foreach ($h in @(Get-NetAdapterHardwareInfo -ErrorAction SilentlyContinue)) { $hw["$($h.InterfaceDescription)"] = $h }
    $bound = @{}
    if (Get-Command -Name Get-VMSwitch -ErrorAction SilentlyContinue) {
        foreach ($sw in @(Get-VMSwitch -ErrorAction SilentlyContinue)) {
            foreach ($d in @(@($sw.NetAdapterInterfaceDescriptions) + @($sw.NetAdapterInterfaceDescription) | Where-Object { $_ })) { $bound["$d"] = "$($sw.Name)" }
        }
    }
    $team = @{}
    if (Get-Command -Name Get-NetLbfoTeamMember -ErrorAction SilentlyContinue) {
        foreach ($m in @(Get-NetLbfoTeamMember -ErrorAction SilentlyContinue)) { $team["$($m.InterfaceDescription)"] = "$($m.Team)" }
    }
    $rows = @(foreach ($n in $nics) {
            $h = $hw["$($n.InterfaceDescription)"]
            $key = 'zzzzz-' + "$($n.MacAddress)"
            $loc = ''
            if ($h) {
                $f = @((Get-ObjProp $h @('SegmentNumber', 'Segment')), (Get-ObjProp $h @('BusNumber', 'Bus')),
                    (Get-ObjProp $h @('DeviceNumber', 'Device')), (Get-ObjProp $h @('FunctionNumber', 'Function')))
                if (@($f | Where-Object { $null -eq $_ }).Count -eq 0) {
                    $key = '{0:D5}-{1:D5}-{2:D5}-{3:D5}' -f [int]$f[0], [int]$f[1], [int]$f[2], [int]$f[3]
                    $loc = 'PCI {0}:{1}:{2}' -f $f[1], $f[2], $f[3]
                }
            }
            $ips = @(Get-NetIPAddress -InterfaceIndex $n.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { Test-RealAddress $_ } | ForEach-Object { "$($_.IPAddress)" })
            $vi = Get-PortVlanInfo "$($n.Name)"
            [pscustomobject]@{
                Key = $key; Number = 0; Target = ''; Current = "$($n.Name)"; Old = ''; Card = "$($n.InterfaceDescription)"
                Mac = "$($n.MacAddress)"; IfIndex = [int]$n.ifIndex; Status = "$($n.Status)"; Speed = "$($n.LinkSpeed)"
                Location = $loc; IPv4 = ($ips -join ', '); Vlan = [int]$vi.Vlan; VlanKeyword = $vi.Keyword
                Bound = "$($bound["$($n.InterfaceDescription)"])"; Team = "$($team["$($n.InterfaceDescription)"])"
            }
        })
    $taken = @{}
    foreach ($r in $rows) {
        if ($r.Current -match '^Port([1-9]\d*)$') {
            $num = [int]$Matches[1]
            if (-not $taken.ContainsKey($num)) { $taken[$num] = $true; $r.Number = $num; $r.Target = $r.Current }
        }
    }
    $next = 1
    foreach ($r in @($rows | Where-Object { $_.Number -eq 0 } | Sort-Object Key)) {
        while ($taken.ContainsKey($next)) { $next++ }
        $taken[$next] = $true; $r.Number = $next; $r.Target = 'Port{0}' -f $next
    }
    return @($rows | Sort-Object Number)
}

# A port name held by an adapter that is not a port (a virtual card, a USB card, or a card that is
# no longer present): that port keeps its present name. Returns the warnings.
function Set-PortRenameHolds {
    param([object[]]$Plan)
    $warn = @()
    $cards = @($Plan | ForEach-Object { $_.Card })
    $others = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $cards -notcontains "$($_.InterfaceDescription)" })
    foreach ($r in @($Plan | Where-Object { $_.Current -ne $_.Target })) {
        $holder = @($others | Where-Object { "$($_.Name)" -eq $r.Target }) | Select-Object -First 1
        if ($holder) {
            $warn += "$($r.Current) keeps its name: '$($r.Target)' is held by '$($holder.InterfaceDescription)' (not a port, or no longer present; to free the name: Device Manager > View > Show hidden devices, then uninstall that greyed-out adapter)"
            $r.Target = $r.Current
        }
    }
    return $warn
}

function Get-PortMapPath {
    $dir = $PSScriptRoot
    if (-not $dir) { $dir = [System.IO.Path]::GetTempPath() }
    return (Join-Path $dir 'HyperV-Node.port-names.json')
}

# The old and new names of the renamed ports (Old, New, Mac, Card, At), kept next to the script.
function Read-PortNameMap {
    $path = Get-PortMapPath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @() }
    # The inner parentheses unroll the array: Windows PowerShell 5.1's ConvertFrom-Json hands a JSON array on as one object.
    try { return @((Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json)) } catch { return @() }
}

function Save-PortNameMap {
    param([object[]]$Rows)
    $map = @(Read-PortNameMap)
    foreach ($r in @($Rows | Where-Object { $_.Old -and $_.Old -notlike 'HVTmp-*' -and $_.Target -notlike 'HVTmp-*' -and $_.Current -eq $_.Target -and $_.Old -ne $_.Target })) {
        $map = @($map | Where-Object { "$($_.Mac)" -ne $r.Mac }) + @([pscustomobject]@{ Old = $r.Old; New = $r.Target; Mac = $r.Mac; Card = $r.Card; At = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') })
    }
    $path = Get-PortMapPath
    try {
        ConvertTo-Json -InputObject @($map) -Depth 3 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
        Write-Line 'INFO' "Old and new port names are kept in $path"
    }
    catch { Write-Line 'WARN' "The old and new port names could not be saved in $path ($($_.Exception.Message))." }
}

# Renames in two passes through a temporary name, so that two ports can swap names. A port that
# cannot be renamed keeps (or gets back) its old name with a warning; nothing else is stopped.
function Rename-Ports {
    param([object[]]$Plan)
    $warn = @()
    $todo = @($Plan | Where-Object { $_.Current -ne $_.Target })
    foreach ($r in $todo) { $r.Old = $r.Current }
    foreach ($r in $todo) {
        $tmp = 'HVTmp-' + $r.Number
        if ($r.Current -eq $tmp) { continue }
        try { Rename-NetAdapter -Name $r.Current -NewName $tmp -ErrorAction Stop; $r.Current = $tmp }
        catch { $warn += "$($r.Current) keeps its name ($($_.Exception.Message))"; $r.Target = $r.Current }
    }
    foreach ($r in @($todo | Where-Object { $_.Current -ne $_.Target })) {
        try { Rename-NetAdapter -Name $r.Current -NewName $r.Target -ErrorAction Stop; $r.Current = $r.Target }
        catch {
            $why = $_.Exception.Message
            if ($r.Old -notlike 'HVTmp-*') {
                try { Rename-NetAdapter -Name $r.Current -NewName $r.Old -ErrorAction Stop; $r.Current = $r.Old } catch { $null = $_ }
            }
            $warn += "$($r.Old) could not be named $($r.Target) ($why); it is named $($r.Current)"
            $r.Target = $r.Current
        }
    }
    Save-PortNameMap -Rows $todo
    return $warn
}

# Ports given by number (1, 2 ...) or by name -> their port names. A name is looked up as the new
# name first, then as the present name, then as an old name of a renamed port (by its MAC).
function Resolve-PortSelection {
    param([string[]]$Tokens, [object[]]$Plan, [object[]]$Map)
    $targets = @()
    foreach ($t in @($Tokens)) {
        if ("$t" -match '^\d+$') { $row = @($Plan | Where-Object { $_.Number -eq [int]"$t" }) | Select-Object -First 1 }
        else {
            $row = @($Plan | Where-Object { $_.Target -eq "$t" }) | Select-Object -First 1
            if (-not $row) { $row = @($Plan | Where-Object { $_.Current -eq "$t" }) | Select-Object -First 1 }
            if (-not $row) {
                $was = @($Map | Where-Object { "$($_.Old)" -eq "$t" -or "$($_.New)" -eq "$t" }) | Select-Object -First 1
                if ($was) { $row = @($Plan | Where-Object { $_.Mac -eq "$($was.Mac)" }) | Select-Object -First 1 }
            }
        }
        if (-not $row) { return @{ Targets = @(); Error = ("'{0}' is not a port of this server: choose numbers from the PORTS list" -f $t) } }
        if ($targets -notcontains $row.Target) { $targets += $row.Target }
    }
    if ($targets.Count -gt $script:MaxSwitchPorts) { return @{ Targets = @(); Error = "at most $($script:MaxSwitchPorts) ports (a team of two), not $($targets.Count)" } }
    return @{ Targets = $targets; Error = '' }
}

function Format-PortLine {
    param($Row)
    $vlan = 'no VLAN'
    if ([int]$Row.Vlan -gt 0) { $vlan = "VLAN $($Row.Vlan)" }
    $ip = '-'
    if ($Row.IPv4) { $ip = $Row.IPv4 }
    return ('{0,-6} now {1,-20} {2,-12} {3,-9} {4,-9} {5,-15} {6}' -f $Row.Target, $Row.Current, $Row.Status, $Row.Speed, $vlan, $ip, $Row.Card)
}

# Way 1 picks the ports by marking them, never by typing: a window with check boxes when the server
# has a desktop, a check list in the console otherwise. Returns @{ Picked; Cancelled; Shown }.
function Select-Ports {
    param([object[]]$Plan, [int]$Max)
    $lines = @($Plan | ForEach-Object { Format-PortLine $_ })
    $label = "Mark 1 or $Max ports for the switch (two make a teamed switch). The network on them drops for a few seconds."
    $r = Show-MarkDialog -Title 'Ports for the virtual switch' -Label $label -Lines $lines -Max $Max
    if (-not $r.Shown) { $r = Show-MarkList -Lines $lines -Keys @($Plan | ForEach-Object { Get-PortKey $_.Number }) -Max $Max }
    return @{ Picked = @($r.Indexes | ForEach-Object { $Plan[[int]$_].Target }); Cancelled = $r.Cancelled; Shown = $r.Shown }
}

# A window with one check box per line; OK only with 1 to $Max lines marked. Returns
# @{ Indexes; Cancelled; Shown }.
function Show-MarkDialog {
    param([string]$Title, [string]$Label, [string[]]$Lines, [int]$Max)
    $none = @{ Indexes = @(); Cancelled = $false; Shown = $false }
    if (-not (Test-DesktopDialog)) { return $none }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop
        $form = New-Object System.Windows.Forms.Form
        $form.Text = $Title
        $form.StartPosition = 'CenterScreen'; $form.TopMost = $true; $form.FormBorderStyle = 'FixedDialog'
        $form.MaximizeBox = $false; $form.MinimizeBox = $false; $form.ClientSize = New-Object System.Drawing.Size(900, 320)
        $text = New-Object System.Windows.Forms.Label
        $text.Text = $Label
        $text.SetBounds(12, 10, 876, 22)
        $list = New-Object System.Windows.Forms.CheckedListBox
        $list.CheckOnClick = $true; $list.SetBounds(12, 38, 876, 226)
        $list.Font = New-Object System.Drawing.Font('Consolas', 10)
        foreach ($l in $Lines) { $null = $list.Items.Add($l) }
        $longest = @($Lines | Sort-Object Length -Descending | Select-Object -First 1)
        if ($longest.Count -gt 0) {
            $list.HorizontalScrollbar = $true
            $list.HorizontalExtent = [System.Windows.Forms.TextRenderer]::MeasureText("$($longest[0])", $list.Font).Width + 40
        }
        $ok = New-Object System.Windows.Forms.Button
        $ok.Text = 'OK'; $ok.SetBounds(706, 278, 85, 30); $ok.Enabled = $false; $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $cancel = New-Object System.Windows.Forms.Button
        $cancel.Text = 'Cancel'; $cancel.SetBounds(803, 278, 85, 30); $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $list.Add_ItemCheck({
                param($src, $e)
                if ($Max -eq 1 -and $e.NewValue -eq [System.Windows.Forms.CheckState]::Checked) {
                    foreach ($j in @($src.CheckedIndices)) { if ([int]$j -ne $e.Index) { $src.SetItemChecked([int]$j, $false) } }
                    $ok.Enabled = $true
                    return
                }
                $count = $src.CheckedItems.Count
                if ($e.NewValue -eq [System.Windows.Forms.CheckState]::Checked) { $count++ } else { $count-- }
                if ($count -gt $Max) { $e.NewValue = $e.CurrentValue; $count = $src.CheckedItems.Count }
                $ok.Enabled = ($count -ge 1 -and $count -le $Max)
            }.GetNewClosure())
        $form.Controls.AddRange(@($text, $list, $ok, $cancel))
        $form.AcceptButton = $ok; $form.CancelButton = $cancel
        try {
            if ($form.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return @{ Indexes = @(); Cancelled = $true; Shown = $true } }
            return @{ Indexes = @($list.CheckedIndices | ForEach-Object { [int]$_ }); Cancelled = $false; Shown = $true }
        }
        finally { $form.Dispose() }
    }
    catch {
        Write-Line 'INFO' 'No window could be shown; the console list is used instead.'
        return $none
    }
}

function Test-CanReadKey {
    try { $null = [Console]::KeyAvailable; return $true } catch { return $false }
}

function Read-Key {
    return [Console]::ReadKey($true)
}

# The key that marks port number N: 1-9, then a-z.
function Get-PortKey {
    param([int]$Number)
    if ($Number -le 9) { return "$Number" }
    return [string][char](96 + $Number - 9)
}

# The same list in the console: each line has a key (1-9, then a-z); the key marks or unmarks it,
# Enter takes the marked lines, Esc cancels. Returns @{ Indexes; Cancelled; Shown }.
function Show-MarkList {
    param([string[]]$Lines, [string[]]$Keys, [int]$Max)
    if (@($Lines).Count -gt 35 -or @($Keys).Count -ne @($Lines).Count -or -not (Test-CanReadKey)) { return @{ Indexes = @(); Cancelled = $false; Shown = $false } }
    $marked = New-Object System.Collections.ArrayList
    while ($true) {
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            $box = '[ ]'
            if ($marked -contains $i) { $box = '[x]' }
            Write-Host ('  {0} {1}  {2}' -f $box, $Keys[$i], $Lines[$i])
        }
        Write-Host "  Press a line's key to mark or unmark it (at most $Max), Enter to take the marked lines, Esc to cancel."
        $k = Read-Key
        if ("$($k.Key)" -eq 'Escape') { return @{ Indexes = @(); Cancelled = $true; Shown = $true } }
        if ("$($k.Key)" -eq 'Enter') {
            if ($marked.Count -ge 1) { return @{ Indexes = @($marked | Sort-Object); Cancelled = $false; Shown = $true } }
            Write-Line 'WARN' 'Mark at least one line.'
            continue
        }
        $i = [array]::IndexOf([string[]]$Keys, "$($k.KeyChar)".ToLower())
        if ($i -ge 0) {
            if ($marked -contains $i) { $marked.Remove($i) }
            elseif ($Max -eq 1) { $marked.Clear(); $null = $marked.Add($i) }
            elseif ($marked.Count -ge $Max) { Write-Line 'WARN' "At most $Max can be marked: unmark one first." }
            else { $null = $marked.Add($i) }
        }
    }
}

function Get-ChosenPorts {
    param($Cfg, [object[]]$Plan)
    return @($Plan | Where-Object { @($Cfg.NetAdapterName) -contains $_.Target })
}

function Get-AdapterProblem {
    param([string[]]$Names, [object[]]$Plan, [string]$SwitchName)
    if (@($Names).Count -eq 0) { return 'no port was given' }
    if (@($Names).Count -gt $script:MaxSwitchPorts) { return "at most $($script:MaxSwitchPorts) ports (a team of two)" }
    $rows = @()
    foreach ($name in $Names) {
        $row = @($Plan | Where-Object { $_.Target -eq $name }) | Select-Object -First 1
        if (-not $row) { return "'$name' is not a port of this server" }
        if ($row.Bound -and $row.Bound -ne $SwitchName) { return "$name is already used by the virtual switch '$($row.Bound)'" }
        if ($row.Team) {
            return "$name is in the Windows NIC team '$($row.Team)' (LBFO), which a Hyper-V switch cannot use on Windows Server 2022: from the iDRAC console remove the team (Remove-NetLbfoTeam -Name '$($row.Team)'), give its address back to one of its ports, then run again; the switch makes its own team (SET) of the two ports"
        }
        $rows += $row
    }
    return ''
}

# Two marked ports that are not the same card model and speed: Microsoft supports a SET team only on
# identical ports. A warning, not a stop: Hyper-V refuses what it cannot team.
function Get-TeamWarning {
    param([object[]]$Rows)
    if (@($Rows).Count -lt 2) { return '' }
    $models = @($Rows | ForEach-Object { ("$($_.Card)" -replace '\s*#\d+$', '').Trim() } | Sort-Object -Unique)
    $speeds = @($Rows | Where-Object { "$($_.Status)" -eq 'Up' } | ForEach-Object { "$($_.Speed)" } | Sort-Object -Unique)
    if ($models.Count -le 1 -and $speeds.Count -le 1) { return '' }
    return ('the team ports are not the same card model and speed (' + (($Rows | ForEach-Object { "$($_.Target): $($_.Card), $($_.Speed)" }) -join '; ') + '); Microsoft supports a SET team only on identical ports')
}

# The marked ports in the order the switch takes them: the port with the host's address first, and of
# two such ports the one with the default gateway (Windows moves the first port's address to the
# host's card on the switch).
function Get-SwitchRows {
    param($Cfg, [object[]]$Plan)
    $rows = @(Get-ChosenPorts -Cfg $Cfg -Plan $Plan)
    return @($rows | Sort-Object @{ Expression = { -not $_.IPv4 } }, @{ Expression = { -not ($_.IPv4 -and (Get-PortGateway -Index @([int]$_.IfIndex))) } }, Number)
}

# The VLAN ID of the host's own network: the driver VLAN of the port that carries the host's address
# (the first of Get-SwitchRows). Without a host address on the ports: the highest driver VLAN of the
# marked ports (the default for the VM's card), or 0.
function Get-HostVlan {
    param($Cfg, [object[]]$Plan)
    $rows = @(Get-SwitchRows -Cfg $Cfg -Plan $Plan)
    if ($rows.Count -eq 0) { return 0 }
    if ($rows[0].IPv4) { return [int]$rows[0].Vlan }
    return [int](@($rows | ForEach-Object { [int]$_.Vlan } | Sort-Object -Descending)[0])
}

function Test-RemoteSession {
    if ([bool](Get-Variable -Name PSSenderInfo -ErrorAction SilentlyContinue)) { return $true }
    # The session on the server's own screen (also the iDRAC virtual console) is the "glass" session;
    # a process started over RDP runs in another one. SESSIONNAME only tells how the window was
    # started: it stays RDP-Tcp after a reconnect at the console, and Console after one over RDP.
    $glass = $null
    try { $glass = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name GlassSessionId -ErrorAction Stop).GlassSessionId }
    catch { $glass = $null }
    if ($null -ne $glass -and "$glass" -match '^\d+$') { return ([System.Diagnostics.Process]::GetCurrentProcess().SessionId -ne [int]$glass) }
    return ("$env:SESSIONNAME" -like 'RDP-Tcp*')
}

# The default gateway on the given cards (by interface index), or ''.
function Get-PortGateway {
    param([int[]]$Index)
    $r = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object { @($Index) -contains [int]$_.InterfaceIndex } | Sort-Object RouteMetric) | Select-Object -First 1
    if ($r -and "$($r.NextHop)" -and "$($r.NextHop)" -ne '0.0.0.0') { return "$($r.NextHop)" }
    return ''
}

function Test-Gateway {
    param([string]$Address)
    if (-not $Address) { return $false }
    return [bool](Test-Connection -ComputerName $Address -Count 2 -Quiet -ErrorAction SilentlyContinue)
}

# The interface index of the host's card(s) on the switch ("vEthernet (<switch>)", or "... 2").
function Get-HostCardIndex {
    param($Cfg)
    return @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { "$($_.Name)" -like "vEthernet ($($Cfg.SwitchName))*" } | ForEach-Object { [int]$_.ifIndex })
}

# Waits up to 120 s (a switch port may hold the link for 30 to 50 s after the card restarts) for
# every address of the host on its card and for the gateway (when it answered before).
function Wait-HostNetwork {
    param($Cfg, [string[]]$Ips, [string]$Gateway)
    for ($i = 0; $i -lt 24; $i++) {
        $now = @(Get-HostCardIndex $Cfg | ForEach-Object { Get-NetIPAddress -InterfaceIndex $_ -AddressFamily IPv4 -ErrorAction SilentlyContinue } | ForEach-Object { "$($_.IPAddress)" })
        $ipOk = (@($Ips | Where-Object { $now -notcontains $_ }).Count -eq 0)
        if ($ipOk -and (-not $Gateway -or (Test-Gateway $Gateway))) { return '' }
        Start-Sleep -Seconds 5
    }
    if ($Gateway) { return "the gateway $Gateway does not answer through the switch after 120 s" }
    return "the host's address ($($Ips -join ', ')) is not on its card on the switch after 120 s"
}

# The VLAN move: the host's card on the switch gets the VLAN, then the ports' driver VLAN goes to 0.
# Also finishes a move that an earlier run left half done.
function Complete-SwitchVlan {
    param($Cfg, [object[]]$Rows, [int]$Vlan, [bool]$HostCard)
    if ($HostCard -and $Vlan -gt 0) { $null = Set-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -Access -VlanId $Vlan -ErrorAction Stop }
    $cleared = @()
    foreach ($r in $Rows) {
        $now = (Get-PortVlanInfo $r.Current).Vlan
        if ($now -gt 0) {
            $null = Set-NetAdapterAdvancedProperty -Name $r.Current -RegistryKeyword $r.VlanKeyword -RegistryValue 0 -ErrorAction Stop
            $cleared += "$($r.Current) (was $now)"
        }
    }
    if ($cleared.Count -eq 0) { return }
    $to = 'the VMs only (no host card on this switch)'
    if ($HostCard -and $Vlan -gt 0) { $to = "VLAN $Vlan on the host's virtual card on '$($Cfg.SwitchName)'" }
    Write-Line 'INFO' "The driver VLAN is 0 now on $($cleared -join ', '); the switch carries the VLANs: $to."
}

# A second address on the team (the other port carried one too): it gets its own host card on the
# switch, named after its port, with that port's driver VLAN and its saved IPv4 settings. Throws when
# the address does not come up there.
function Add-PortHostCard {
    param($Cfg, $Row, $Saved)
    $name = "$($Row.Target)"
    if (-not $name) { $name = "$($Row.Current)" }
    $null = Add-VMNetworkAdapter -ManagementOS -Name $name -SwitchName $Cfg.SwitchName -ErrorAction Stop
    if ([int]$Row.Vlan -gt 0) { $null = Set-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $name -Access -VlanId ([int]$Row.Vlan) -ErrorAction Stop }
    $card = $null
    for ($i = 0; $i -lt 12 -and -not $card; $i++) {
        $card = Get-NetAdapter -Name "vEthernet ($name)" -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $card) { Start-Sleep -Seconds 5 }
    }
    if (-not $card) { throw "the host card 'vEthernet ($name)' for the address of $name did not appear" }
    $copy = [pscustomobject]@{ Name = "vEthernet ($name)"; IfIndex = [int]$card.ifIndex; Dhcp = $Saved.Dhcp; Addresses = @($Saved.Addresses); Gateway = $Saved.Gateway; Dns = @($Saved.Dns) }
    $missing = @(Restore-PortIpConfig -Saved @($copy))
    if ($missing.Count -gt 0) { throw "the address $($missing -join ', ') did not come up on its own host card" }
    $how = "$($Row.IPv4)"
    if ($Saved.Dhcp) { $how = 'DHCP (the new card asks for its own lease)' }
    Write-Line 'INFO' "The address of $name ($how) is on its own host card 'vEthernet ($name)' on '$($Cfg.SwitchName)' now."
}

# The IPv4 settings of the ports that carry the host's address: addresses, gateway, DNS, DHCP.
function Save-PortIpConfig {
    param([object[]]$Rows)
    return @(foreach ($r in @($Rows | Where-Object { $_.IPv4 })) {
            $ix = [int]$r.IfIndex
            $dhcp = ("$((Get-NetIPInterface -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction SilentlyContinue).Dhcp)" -eq 'Enabled')
            [pscustomobject]@{
                Name = $r.Current; IfIndex = $ix; Dhcp = $dhcp
                Addresses = @(Get-NetIPAddress -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { Test-RealAddress $_ } | ForEach-Object { [pscustomobject]@{ Ip = "$($_.IPAddress)"; Prefix = [int]$_.PrefixLength } })
                Gateway = (Get-PortGateway -Index @($ix))
                Dns = @((Get-DnsClientServerAddress -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses | Where-Object { $_ })
            }
        })
}

# Puts saved IPv4 settings back on their port where they are missing, trying for up to 30 s (TCP/IP
# binds to the port again only some seconds after the switch is removed). Returns what is still missing.
# Only IPv4 is saved and restored.
function Restore-PortIpConfig {
    param([object[]]$Saved)
    $missing = @()
    for ($try = 1; $try -le 6; $try++) {
        $missing = @(Set-PortIpConfig -Saved $Saved)
        if ($missing.Count -eq 0) { break }
        Start-Sleep -Seconds 5
    }
    return $missing
}

function Set-PortIpConfig {
    param([object[]]$Saved)
    $missing = @()
    foreach ($c in $Saved) {
        if ($c.Dhcp) { Set-NetIPInterface -InterfaceIndex $c.IfIndex -AddressFamily IPv4 -Dhcp Enabled -ErrorAction SilentlyContinue }
        else {
            $have = @(Get-NetIPAddress -InterfaceIndex $c.IfIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.IPAddress)" })
            foreach ($a in $c.Addresses) {
                if ($have -notcontains $a.Ip) { $null = New-NetIPAddress -InterfaceIndex $c.IfIndex -IPAddress $a.Ip -PrefixLength $a.Prefix -ErrorAction SilentlyContinue }
            }
            if ($c.Gateway -and -not (Get-PortGateway -Index @($c.IfIndex))) {
                $null = New-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $c.IfIndex -NextHop $c.Gateway -ErrorAction SilentlyContinue
            }
        }
        # DHCP hands out its own DNS servers: they are written back only on a static port.
        if (-not $c.Dhcp -and @($c.Dns).Count -gt 0) { Set-DnsClientServerAddress -InterfaceIndex $c.IfIndex -ServerAddresses @($c.Dns) -ErrorAction SilentlyContinue }
        if (-not $c.Dhcp) {
            $now = @(Get-NetIPAddress -InterfaceIndex $c.IfIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.IPAddress)" })
            foreach ($a in $c.Addresses) { if ($now -notcontains $a.Ip) { $missing += "$($a.Ip) on $($c.Name)" } }
        }
    }
    return $missing
}

# Takes a switch whose network did not come back away again, gives the ports their VLAN back and
# puts the saved address on its port. Returns the truth of what happened, in one sentence.
function Undo-NodeSwitch {
    param($Cfg, [object[]]$Rows, [object[]]$Saved)
    try { Remove-VMSwitch -Name $Cfg.SwitchName -Force -ErrorAction Stop }
    catch { return "The switch could NOT be removed ($($_.Exception.Message)): from the iDRAC console run Remove-VMSwitch -Name '$($Cfg.SwitchName)' -Force." }
    foreach ($r in $Rows) {
        if ([int]$r.Vlan -gt 0) { Set-NetAdapterAdvancedProperty -Name $r.Current -RegistryKeyword $r.VlanKeyword -RegistryValue ([int]$r.Vlan) -ErrorAction SilentlyContinue }
    }
    $missing = @(Restore-PortIpConfig -Saved $Saved)
    if ($missing.Count -gt 0) { return "The switch was removed and the ports' VLAN put back, but the address $($missing -join ', ') is NOT back: set it from the iDRAC console." }
    return "The switch was removed, the ports' VLAN put back and the host's address restored on its port."
}

# Makes the switch. The host gets a card on it only when the chosen ports carry its address; then
# its VLAN moves to that card and the host's address and gateway must come back within 120 s, or the
# switch is removed again and the VLAN put back (the run stops with the reason). Returns '' or a note.
function New-NodeSwitch {
    param($Cfg, [object[]]$Plan)
    # The port with the host's address goes first: Windows moves the first port's address to the host's card.
    $rows = @(Get-SwitchRows -Cfg $Cfg -Plan $Plan)
    $vlan = Get-HostVlan -Cfg $Cfg -Plan $Plan
    $main = @($rows | Select-Object -First 1 | Where-Object { $_.IPv4 })
    $extra = @($rows | Select-Object -Skip 1 | Where-Object { $_.IPv4 })
    $ips = @($main | ForEach-Object { "$($_.IPv4)".Split(',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $hostCard = ($ips.Count -gt 0)
    $saved = @(Save-PortIpConfig -Rows $rows)
    $gw = ''
    if ($hostCard) {
        $gw = Get-PortGateway -Index @($rows | ForEach-Object { $_.IfIndex })
        if ($gw -and -not (Test-Gateway $gw)) { $gw = '' }
    }
    $p = @{ Name = $Cfg.SwitchName; NetAdapterName = @($rows | ForEach-Object { $_.Current }); AllowManagementOS = $hostCard }
    if ($rows.Count -gt 1) { $p['EnableEmbeddedTeaming'] = $true }
    $null = New-VMSwitch @p -ErrorAction Stop
    try {
        Complete-SwitchVlan -Cfg $Cfg -Rows $rows -Vlan $vlan -HostCard $hostCard
        foreach ($x in $extra) { Add-PortHostCard -Cfg $Cfg -Row $x -Saved (@($saved | Where-Object { [int]$_.IfIndex -eq [int]$x.IfIndex }) | Select-Object -First 1) }
        if ($hostCard) {
            $why = Wait-HostNetwork -Cfg $Cfg -Ips $ips -Gateway $gw
            if ($why) { throw $why }
        }
    }
    catch {
        $msg = $_.Exception.Message
        $undo = Undo-NodeSwitch -Cfg $Cfg -Rows $rows -Saved $saved
        $hint = ''
        $vl = @($rows | ForEach-Object { [int]$_.Vlan } | Where-Object { $_ -gt 0 } | Sort-Object -Unique)
        if ($vl.Count -gt 0) { $hint = " Check that the physical switch ports carry VLAN $($vl -join ' and ') tagged (trunk), then run again." }
        throw "the host's network did not come back through the switch ($msg). $undo$hint"
    }
    if ($hostCard -and -not $gw) { return "the host's network was checked by its address only: no default gateway answered before the switch" }
    return ''
}

# ======================================================================== VM

function Test-VersionSupported {
    param($Cfg)
    $want = [version]$Cfg.TargetVersion
    return (@(Get-VMHostSupportedVersion | Where-Object { [version]"$($_.Version)" -eq $want }).Count -gt 0)
}

function Get-VhdPath {
    param($Cfg)
    return (Join-Path (Join-Path (Join-Path $Cfg.Root $Cfg.VMName) 'Virtual Hard Disks') "$($Cfg.VMName).vhdx")
}

function New-NodeVM {
    param($Cfg, [string]$Iso)
    $vhd = Get-VhdPath $Cfg
    if (Test-Path -LiteralPath $vhd) { throw "$vhd already exists but no VM named $($Cfg.VMName) does. Move or delete the file, then run again." }
    try {
        $vhdDir = $vhd -replace '[\\/][^\\/]+$', ''
        if ($vhdDir -and -not (Test-Path -LiteralPath $vhdDir)) { $null = New-Item -ItemType Directory -Path $vhdDir -Force }
        $null = New-VM -Name $Cfg.VMName -Generation 2 -Version $Cfg.TargetVersion -MemoryStartupBytes ([int64]$Cfg.MemoryGB * 1GB) `
            -Path $Cfg.Root -NewVHDPath $vhd -NewVHDSizeBytes ([uint64]$Cfg.DiskGB * 1GB) -SwitchName $Cfg.SwitchName -ErrorAction Stop
        Set-NodeVMSettings -Cfg $Cfg -Iso $Iso
    }
    catch {
        $why = $_.Exception.Message
        throw ("building the VM failed ($why). " + (Undo-NodeVM -Cfg $Cfg -Vhd $vhd))
    }
}

# Removes a half-made VM and its new disk; says what is really left.
function Undo-NodeVM {
    param($Cfg, [string]$Vhd)
    if (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue) { Remove-VM -Name $Cfg.VMName -Force -ErrorAction SilentlyContinue }
    for ($try = 1; $try -le 5 -and (Test-Path -LiteralPath $Vhd); $try++) {
        Remove-Item -LiteralPath $Vhd -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $Vhd) { Start-Sleep -Seconds 2 }
    }
    $left = @()
    if (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue) { $left += "the VM $($Cfg.VMName)" }
    if (Test-Path -LiteralPath $Vhd) { $left += $Vhd }
    if ($left.Count -eq 0) { return 'The half-made VM and its disk were removed; run the same command again.' }
    return ('Still there, remove by hand before running again: ' + ($left -join ' and '))
}

function Set-NodeVMSettings {
    param($Cfg, [string]$Iso)
    Set-VM -Name $Cfg.VMName -AutomaticCheckpointsEnabled $false -CheckpointType Production -AutomaticStopAction ShutDown
    $proc = @{ VMName = $Cfg.VMName; Count = $Cfg.CpuCount; CompatibilityForMigrationEnabled = $true }
    if ((Get-Command -Name Set-VMProcessor).Parameters.ContainsKey('CompatibilityForMigrationMode')) {
        $proc['CompatibilityForMigrationMode'] = 'MinimumFeatureSet'
    }
    Set-VMProcessor @proc
    Add-VMDvdDrive -VMName $Cfg.VMName -Path $Iso
    $dvd = Get-VMDvdDrive -VMName $Cfg.VMName | Select-Object -First 1
    $template = 'MicrosoftWindows'
    if ($Cfg.GuestOS -eq 'Linux') { $template = 'MicrosoftUEFICertificateAuthority' }
    Set-VMFirmware -VMName $Cfg.VMName -EnableSecureBoot On -SecureBootTemplate $template -FirstBootDevice $dvd
    if ([int]$Cfg.VMVlanId -gt 0) { $null = Set-VMNetworkAdapterVlan -VMName $Cfg.VMName -Access -VlanId ([int]$Cfg.VMVlanId) }
}

# ======================================================================== readiness

# Returns @{ Known = $bool; Targets = string[] } from this computer's AD object.
function Get-DelegationTargets {
    try {
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        $searcher.Filter = "(&(objectCategory=computer)(sAMAccountName=$($env:COMPUTERNAME)`$))"
        $null = $searcher.PropertiesToLoad.Add('msds-allowedtodelegateto')
        $found = $searcher.FindOne()
        if (-not $found) { return @{ Known = $false; Targets = @() } }
        return @{ Known = $true; Targets = @($found.Properties['msds-allowedtodelegateto'] | ForEach-Object { "$_" }) }
    }
    catch { return @{ Known = $false; Targets = @() } }
}

function Test-PortInList {
    param([int]$Port, $List)
    foreach ($item in @($List)) {
        $t = "$item".Trim()
        if ($t -match '^\d+$' -and [int]$t -eq $Port) { return $true }
        if ($t -match '^(\d+)-(\d+)$' -and $Port -ge [int]$Matches[1] -and $Port -le [int]$Matches[2]) { return $true }
    }
    return $false
}

# open | closed | blocked, read from the rules in effect (ActiveStore: local rules and domain
# policy together; when a policy ignores local rules, they are not in it).
# The network cards that carry the live migration: those with an address in the migration
# network, else those with the default route (not every card: an iDRAC USB card is Public).
function Get-MigrationInterfaceIndex {
    param($Cfg)
    $idx = @()
    if ($Cfg.MigrationNetwork) {
        $idx = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { Test-IpInSubnet -Ip "$($_.IPAddress)" -Cidr $Cfg.MigrationNetwork } | ForEach-Object { [int]$_.InterfaceIndex })
    }
    if ($idx.Count -eq 0) {
        $idx = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | ForEach-Object { [int]$_.InterfaceIndex })
    }
    return @($idx | Sort-Object -Unique)
}

function Get-LiveFirewallProfiles {
    param($Cfg)
    $live = @()
    $idx = @(Get-MigrationInterfaceIndex $Cfg)
    foreach ($c in @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $idx.Count -eq 0 -or $idx -contains [int]$_.InterfaceIndex })) {
        switch ("$($c.NetworkCategory)") { 'DomainAuthenticated' { $live += 'Domain' } 'Private' { $live += 'Private' } 'Public' { $live += 'Public' } }
    }
    if ($live.Count -eq 0) { $live = @('Domain') }
    return ($live | Sort-Object -Unique)
}

function Test-RuleProfileLive {
    param($Rule, [string[]]$Live)
    $prof = "$($Rule.Profile)"
    if (-not $prof -or $prof -eq 'Any') { return $true }
    foreach ($l in $Live) { if ($prof -match "\b$l\b") { return $true } }
    return $false
}

function Test-InboundPortOpen {
    param([int]$Port, $Cfg)
    $live = @(Get-LiveFirewallProfiles $Cfg)
    $filters = @(Get-NetFirewallPortFilter -PolicyStore ActiveStore -Protocol TCP -ErrorAction SilentlyContinue | Where-Object { Test-PortInList -Port $Port -List $_.LocalPort })
    $open = $false
    foreach ($f in $filters) {
        $r = $f | Get-NetFirewallRule -ErrorAction SilentlyContinue
        if ("$($r.Enabled)" -ne 'True' -or "$($r.Direction)" -ne 'Inbound' -or -not (Test-RuleProfileLive -Rule $r -Live $live)) { continue }
        if ("$($r.Action)" -eq 'Block') { return 'blocked' }
        if ("$($r.Action)" -eq 'Allow') { $open = $true }
    }
    if ($open) { return 'open' }
    return 'closed'
}

function Get-ReadinessReport {
    param($Cfg)
    $rows = New-Object System.Collections.ArrayList
    $add = { param($c, $r, $d) $null = $rows.Add([pscustomobject]@{ No = $rows.Count + 1; Check = $c; Result = $r; Detail = $d }) }
    $vm = Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    $vmHost = Get-VMHost
    $noVm = "no VM named $($Cfg.VMName) on this host"
    $letter = "$($Cfg.DriveLetter):\"

    # 1 configuration version
    if (-not $vm) { & $add 'Configuration version' 'FAIL' $noVm }
    elseif ([version]"$($vm.Version)" -le [version]$Cfg.TargetVersion) { & $add 'Configuration version' 'PASS' "$($vm.Version) (destination needs $($Cfg.TargetVersion) or lower)" }
    else { & $add 'Configuration version' 'FAIL' "$($vm.Version) is newer than $($Cfg.TargetVersion): the destination cannot run it, and a VM cannot be downgraded" }

    # 2 processor compatibility
    if (-not $vm) { & $add 'Processor compatibility' 'FAIL' $noVm }
    elseif ((Get-VMProcessor -VMName $Cfg.VMName).CompatibilityForMigrationEnabled) { & $add 'Processor compatibility' 'PASS' 'on' }
    else { & $add 'Processor compatibility' 'FAIL' "off. With the VM shut down: Set-VMProcessor -VMName $($Cfg.VMName) -CompatibilityForMigrationEnabled `$true" }

    # 3 every file of the VM on the data volume
    if (-not $vm) { & $add "All files on $letter" 'FAIL' $noVm }
    else {
        $paths = @("$($vm.ConfigurationLocation)", "$($vm.SnapshotFileLocation)", "$($vm.SmartPagingFilePath)") +
        @(Get-VMHardDiskDrive -VMName $Cfg.VMName | ForEach-Object { "$($_.Path)" })
        $outside = @($paths | Where-Object { $_ -and -not $_.StartsWith($letter, [System.StringComparison]::OrdinalIgnoreCase) })
        if ($outside.Count -eq 0) { & $add "All files on $letter" 'PASS' "$(@($paths | Where-Object { $_ }).Count) paths checked" }
        else { & $add "All files on $letter" 'FAIL' ('outside: ' + ($outside -join '; ')) }
    }

    # 4 no ISO attached
    if (-not $vm) { & $add 'No ISO attached' 'FAIL' $noVm }
    else {
        $isos = @(Get-VMDvdDrive -VMName $Cfg.VMName | Where-Object { $_.Path } | ForEach-Object { "$($_.Path)" })
        if ($isos.Count -eq 0) { & $add 'No ISO attached' 'PASS' 'DVD drive empty' }
        else { & $add 'No ISO attached' 'FAIL' ("$($isos -join '; ') (stops the move with 0xC03A0014): run -PrepareMove -Apply") }
    }

    # 5 checkpoints
    if (-not $vm) { & $add 'No checkpoints' 'FAIL' $noVm }
    else {
        $snaps = @(Get-VMSnapshot -VMName $Cfg.VMName -ErrorAction SilentlyContinue).Count
        if ($snaps -eq 0) { & $add 'No checkpoints' 'PASS' 'none' }
        else { & $add 'No checkpoints' 'WARN' "$snaps checkpoint(s): they move too, but make the move longer; delete or apply them first" }
    }

    # 6 no pass-through disks, assigned devices (DDA) or GPU partitions
    if (-not $vm) { & $add 'No pass-through devices' 'FAIL' $noVm }
    else {
        $found = @()
        $found += @(Get-VMHardDiskDrive -VMName $Cfg.VMName | Where-Object { $null -ne $_.DiskNumber } | ForEach-Object { "pass-through disk $($_.DiskNumber)" })
        if (Get-Command -Name Get-VMAssignableDevice -ErrorAction SilentlyContinue) {
            $found += @(Get-VMAssignableDevice -VMName $Cfg.VMName -ErrorAction SilentlyContinue | ForEach-Object { "assigned device $($_.InstanceID)" })
        }
        if (Get-Command -Name Get-VMGpuPartitionAdapter -ErrorAction SilentlyContinue) {
            $found += @(Get-VMGpuPartitionAdapter -VMName $Cfg.VMName -ErrorAction SilentlyContinue | ForEach-Object { 'GPU partition' })
        }
        if ($found.Count -eq 0) { & $add 'No pass-through devices' 'PASS' 'none' }
        else { & $add 'No pass-through devices' 'FAIL' ($found -join '; ') }
    }

    # 7 switch name
    if (-not $vm) { & $add 'Switch name' 'FAIL' $noVm }
    else {
        $nics = @(Get-VMNetworkAdapter -VMName $Cfg.VMName)
        $names = @($nics | ForEach-Object { "$($_.SwitchName)" })
        $vlans = @(Get-VMNetworkAdapterVlan -VMName $Cfg.VMName -ErrorAction SilentlyContinue | ForEach-Object {
                if ("$($_.OperationMode)" -eq 'Access') { [int]$_.AccessVlanId } else { 0 } })
        $vlanText = 'untagged'
        if (@($vlans | Where-Object { $_ -gt 0 }).Count -gt 0) { $vlanText = 'VLAN ' + (($vlans | Sort-Object -Unique) -join ', ') }
        if ($nics.Count -eq 0) { & $add 'Switch name' 'WARN' 'the VM has no network adapter' }
        elseif (@($names | Where-Object { -not $_ }).Count -gt 0) { & $add 'Switch name' 'FAIL' 'a network adapter is not connected to a switch' }
        elseif ($Cfg.SwitchName -and @($names | Where-Object { $_ -ne $Cfg.SwitchName }).Count -gt 0) {
            & $add 'Switch name' 'FAIL' ("connected to '$($names -join "', '")', expected '$($Cfg.SwitchName)'")
        }
        elseif ([int]$Cfg.VMVlanId -gt 0 -and @($vlans | Where-Object { $_ -ne [int]$Cfg.VMVlanId }).Count -gt 0) {
            & $add 'Switch name' 'FAIL' ("$vlanText, expected VLAN $($Cfg.VMVlanId)")
        }
        else { & $add 'Switch name' 'PASS' ("'$(($names | Select-Object -Unique) -join "', '")', $($vlanText): the destination nodes need a switch with exactly this name that carries this VLAN") }
    }

    # 8 live migration on
    if ($vmHost.VirtualMachineMigrationEnabled) { & $add 'Live migration on' 'PASS' "up to $($vmHost.MaximumVirtualMachineMigrations) at a time" }
    else { & $add 'Live migration on' 'FAIL' 'off: run the script with -Apply' }

    # 9 transport
    if ("$($vmHost.VirtualMachineMigrationPerformanceOption)" -eq 'SMB') { & $add 'Transport SMB' 'PASS' 'SMB' }
    else { & $add 'Transport SMB' 'WARN' "$($vmHost.VirtualMachineMigrationPerformanceOption)" }

    # 10 sign-in
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    $auth = "$($vmHost.VirtualMachineMigrationAuthenticationType)"
    if (-not $cs.PartOfDomain) { & $add 'Sign-in' 'FAIL' 'this host is not in a domain: live migration between hosts needs Active Directory' }
    elseif ($auth -ne 'Kerberos') { & $add 'Sign-in' 'WARN' "$auth`: start the move while signed in on this host" }
    else {
        $deleg = Get-DelegationTargets
        $migHosts = @($deleg.Targets | Where-Object { $_ -like 'Microsoft Virtual System Migration Service/*' } | ForEach-Object { $_.Split('/')[1] })
        $cifsHosts = @($deleg.Targets | Where-Object { $_ -like 'cifs/*' } | ForEach-Object { $_.Split('/')[1] })
        $migShort = @($migHosts | ForEach-Object { $_.Split('.')[0].ToLower() } | Sort-Object -Unique)
        $both = @($cifsHosts | ForEach-Object { $_.Split('.')[0].ToLower() } | Sort-Object -Unique | Where-Object { $migShort -contains $_ })
        $dest = "$($Cfg.DestinationHost)"
        $destNote = ''
        if ($dest -match '^\d{1,3}(\.\d{1,3}){3}$') { $destNote = ' (DestinationHost is an address; give its name to check the delegation for it)' }
        elseif ($dest) { $both = @($both | Where-Object { $_ -eq $dest.Split('.')[0].ToLower() }) }
        if (-not $deleg.Known) { & $add 'Sign-in' 'WARN' 'Kerberos; the delegation of this computer could not be read from Active Directory' }
        elseif ($both.Count -gt 0) {
            & $add 'Sign-in' 'PASS' ("Kerberos, constrained delegation (migration and cifs) set for: " + ($both -join ', ') + "; check these are the destination nodes, which need the same back$destNote")
        }
        else { & $add 'Sign-in' 'WARN' 'Kerberos; constrained delegation is not set yet (planned for later): until it is set on both sides, the move stops with a sign-in error' }
    }

    # 11 migration network
    $nets = @(Get-VMMigrationNetwork | ForEach-Object { "$($_.Subnet)" })
    if ($vmHost.UseAnyNetworkForMigration) { & $add 'Migration network' 'WARN' 'any network may carry the move; a MigrationNetwork keeps it on its own network' }
    elseif ($nets.Count -eq 0) { & $add 'Migration network' 'FAIL' 'no network is allowed for live migration' }
    else {
        $ips = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.IPAddress)" })
        $covered = @($nets | Where-Object { $n = $_; @($ips | Where-Object { Test-IpInSubnet -Ip $_ -Cidr $n }).Count -gt 0 })
        if ($covered.Count -gt 0) { & $add 'Migration network' 'PASS' ($nets -join ', ') }
        else { & $add 'Migration network' 'FAIL' ("no address of this host is in $($nets -join ', ')") }
    }

    # 12 firewall
    $ports = @($script:FirewallRules | ForEach-Object { @{ Port = $_.Port; State = (Test-InboundPortOpen -Port $_.Port -Cfg $Cfg) } })
    $closed = @($ports | Where-Object { $_.State -ne 'open' } | ForEach-Object { "TCP $($_.Port) $($_.State)" })
    $migIdx = @(Get-MigrationInterfaceIndex $Cfg)
    $public = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { "$($_.NetworkCategory)" -eq 'Public' -and ($migIdx.Count -eq 0 -or $migIdx -contains [int]$_.InterfaceIndex) } | ForEach-Object { "$($_.InterfaceAlias)" })
    if ($closed.Count -gt 0) {
        $hint = ''
        if (@(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction SilentlyContinue | Where-Object { "$($_.AllowLocalFirewallRules)" -eq 'False' }).Count -gt 0) {
            $hint = '; a domain policy ignores local firewall rules here: the rules must come from the policy'
        }
        & $add 'Firewall' 'FAIL' ("inbound rules in effect: $($closed -join ', ')$hint")
    }
    elseif ($public.Count -gt 0) { & $add 'Firewall' 'WARN' ("TCP 6600 and 445 open; but $($public -join ', ') is on the Public profile, where the rules do not apply") }
    else { & $add 'Firewall' 'PASS' 'TCP 6600 and 445 open (Domain, Private)' }

    # optional: the destination answers
    if ($Cfg.DestinationHost) {
        $shut = @()
        foreach ($port in 6600, 445) {
            if (-not (Test-NetConnection -ComputerName $Cfg.DestinationHost -Port $port -InformationLevel Quiet -WarningAction SilentlyContinue)) { $shut += $port }
        }
        if ($shut.Count -eq 0) { & $add 'Destination answers' 'PASS' "$($Cfg.DestinationHost) on TCP 6600 and 445" }
        else { & $add 'Destination answers' 'WARN' ("$($Cfg.DestinationHost) does not answer on TCP $($shut -join ', ')") }
    }
    return $rows.ToArray()
}

function Write-Readiness {
    param([object[]]$Rows)
    Write-Section 'READY TO MOVE?'
    foreach ($r in $Rows) { Write-Line $r.Result ('{0,2}. {1,-26} {2}' -f $r.No, $r.Check, $r.Detail) }
    $fails = @($Rows | Where-Object { $_.Result -eq 'FAIL' }).Count
    $warns = @($Rows | Where-Object { $_.Result -eq 'WARN' }).Count
    Write-Host ''
    if ($fails -eq 0) { Write-Line 'OK' "No FAIL ($warns WARN). WARN does not block the move." }
    else { Write-Line 'FAIL' "$fails FAIL, $warns WARN: fix the FAIL lines before the move." }
    if ($fails -eq 0) { return 0 }
    return 1
}

# ======================================================================== modes

# The modules (with the missing commands) this computer lacks; empty when all are there.
function Get-MissingModules {
    param([System.Collections.IDictionary]$Required)
    $missing = @()
    foreach ($m in $Required.Keys) {
        $gone = @($Required[$m] | Where-Object { -not (Get-Command -Name $_ -ErrorAction SilentlyContinue) })
        if ($gone.Count -gt 0) { $missing += "$m ($($gone -join ', '))" }
    }
    return $missing
}

# Returns $true when the run cannot go on.
function Get-Preflight {
    $fail = $false
    Write-Section 'SERVER'
    if (-not (Test-IsAdmin)) { Write-Line 'FAIL' 'Run PowerShell as Administrator.'; return $true }
    $lacking = @(Get-MissingModules -Required $script:RequiredCommands)
    if ($lacking.Count -gt 0) {
        Write-Line 'FAIL' ('PowerShell modules missing on this computer: ' + ($lacking -join '; ') + '.')
        Write-Line 'INFO' 'They come with Windows Server. Run the script in Windows PowerShell 5.1 (Start > Windows PowerShell > Run as administrator), on Windows Server 2022 or 2025, not on a client Windows; ServerManager exists only on Windows Server.'
        return $true
    }
    Write-Line 'OK' ('PowerShell modules present: ' + (@($script:RequiredCommands.Keys) -join ', ') + " (PowerShell $($PSVersionTable.PSVersion))")
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue
    Write-Line 'INFO' ('{0} {1}   Service Tag: {2}   Host: {3}' -f $cs.Manufacturer, $cs.Model, $bios.SerialNumber, $env:COMPUTERNAME)
    Write-Line 'INFO' ('{0} (build {1})' -f $os.Caption, $os.BuildNumber)
    foreach ($c in @(Get-CimInstance -ClassName Win32_SCSIController -ErrorAction SilentlyContinue)) { Write-Line 'INFO' "Storage controller: $($c.Name)" }
    if ("$($cs.Manufacturer)" -notmatch 'Dell') { Write-Line 'WARN' 'This is not a Dell server. The script works the same way.' }
    if ([int]$os.ProductType -eq 1) { Write-Line 'FAIL' 'This is not Windows Server (it is a client Windows). The script needs Windows Server; 2022 or 2025 for a version 10.0 VM.'; $fail = $true }
    if ($cs.PartOfDomain) { Write-Line 'OK' "Member of the domain $($cs.Domain)" }
    else { Write-Line 'WARN' 'Not in a domain. Kerberos live migration needs both hosts in Active Directory: join the domain before the move.' }
    if (-not $cs.HypervisorPresent) {
        $cpu = @(Get-CimInstance -ClassName Win32_Processor)[0]
        if ($cpu -and $cpu.VirtualizationFirmwareEnabled -eq $false) {
            Write-Line 'FAIL' 'Virtualization is off in the BIOS. F2 System Setup > System BIOS > Processor Settings > Virtualization Technology: Enabled.'
            $fail = $true
        }
        if ($cpu -and $cpu.SecondLevelAddressTranslationExtensions -eq $false) {
            Write-Line 'FAIL' 'The processor has no SLAT (EPT/RVI): Hyper-V cannot run on it.'
            $fail = $true
        }
    }
    return $fail
}

function Invoke-PrepareMove {
    param($Cfg)
    Write-Section 'PREPARE THE MOVE'
    if ((Get-HyperVRoleState) -ne 'Running') { Write-Line 'FAIL' 'Hyper-V is not running on this host.'; return 1 }
    $vm = Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $vm) { Write-Line 'FAIL' "No VM named $($Cfg.VMName)."; return 1 }
    $dvds = @(Get-VMDvdDrive -VMName $Cfg.VMName | Where-Object { $_.Path })
    $isOff = ("$($vm.State)" -eq 'Off')
    foreach ($d in $dvds) { Write-Line 'TODO' "remove the ISO $($d.Path)" }
    if ($isOff) { Write-Line 'TODO' 'the VM disk becomes the first boot device' }
    else { Write-Line 'INFO' 'The VM is running: the boot order stays (an empty DVD drive is skipped at start-up).' }
    if ($dvds.Count -eq 0 -and -not $isOff) { Write-Line 'OK' 'Nothing to change.' }
    elseif (-not $Cfg.Apply) {
        Write-Host ''
        Write-Line 'INFO' 'DRY RUN: nothing was changed. Run again with -PrepareMove -Apply.'
        return 0
    }
    else {
        $answer = Read-Answer 'Type yes (in English; YES, Yes or yes) to make these changes to the VM (anything else cancels)'
        if (-not (Test-Yes $answer)) { Write-Line 'INFO' 'Cancelled. Nothing was changed.'; return 2 }
        foreach ($d in $dvds) {
            Set-VMDvdDrive -VMName $Cfg.VMName -ControllerNumber $d.ControllerNumber -ControllerLocation $d.ControllerLocation -Path $null
        }
        if ($isOff) {
            $disk = Get-VMHardDiskDrive -VMName $Cfg.VMName | Select-Object -First 1
            if ($disk) { Set-VMFirmware -VMName $Cfg.VMName -FirstBootDevice $disk }
        }
        Write-Line 'OK' 'Done.'
    }
    return (Write-Readiness (Get-ReadinessReport $Cfg))
}

function Restart-ForHyperV {
    Write-Line 'WARN' 'Windows restarts in 15 seconds for Hyper-V (Ctrl+C stops it). Then run the SAME command again.'
    Start-Sleep -Seconds 15
    Restart-Computer -Force
}

function Write-NextSteps {
    param($Cfg)
    Write-Section 'NEXT'
    Write-Line 'INFO' "1. Start the VM and install its OS:  Start-VM $($Cfg.VMName); vmconnect.exe localhost $($Cfg.VMName)"
    $cf = ''
    if ("$($Cfg.Source)".StartsWith('file ')) { $cf = ' -ConfigFile ' + "$($Cfg.Source)".Substring(5) }
    Write-Line 'INFO' "2. Then remove the ISO:               .\Setup-HyperVNode.ps1 -PrepareMove -Apply$cf"
    Write-Line 'INFO' "3. Check:                             .\Setup-HyperVNode.ps1 -CheckReady$cf"
    Write-Line 'INFO' '4. Later: constrained delegation on both sides, then Move-VM ... -IncludeStorage (see Get-Help .\Setup-HyperVNode.ps1 -Full).'
}

# Steps 6 and 7 of the plan: the ISO and the VM's size, checked before anything is built.
# Returns @{ Missing; Blocked }.
function Test-VMInputs {
    param($Cfg)
    $missing = @(); $blocked = @()
    if (-not $Cfg.IsoPath) { $missing += 'IsoPath'; Write-Line 'ASK' "6 ISO: where the installation ISO is; then it is copied to $($Cfg.IsoDir)" }
    else {
        $why = Test-IsoFile $Cfg.IsoPath
        if ($why) { $blocked += "IsoPath '$($Cfg.IsoPath)': $why"; Write-Line 'FAIL' "6 ISO: $($Cfg.IsoPath): $why" }
        else { Write-Line 'TODO' "6 ISO: copy $($Cfg.IsoPath) to $($Cfg.IsoDir)" }
    }
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    if ($cs.NumberOfLogicalProcessors -and $Cfg.CpuCount -gt [int]$cs.NumberOfLogicalProcessors) {
        $blocked += "CpuCount $($Cfg.CpuCount) is more than the $($cs.NumberOfLogicalProcessors) logical processors of this host"
    }
    if ($cs.TotalPhysicalMemory -and ([int64]$Cfg.MemoryGB * 1GB) -ge [int64]$cs.TotalPhysicalMemory) {
        $blocked += ('MemoryGB {0} is not less than the {1:N0} GB of this host' -f $Cfg.MemoryGB, ([int64]$cs.TotalPhysicalMemory / 1GB))
    }
    $vmVlan = 'no VLAN'
    if ([int]$Cfg.VMVlanId -gt 0) { $vmVlan = "VLAN $($Cfg.VMVlanId)" }
    Write-Line 'TODO' ('7 VM: {0}, Gen 2, version {1}, {2} vCPU, {3} GB, {4} GB disk on {5}:, processor compatibility on, Secure Boot ({6}), {7}' -f `
            $Cfg.VMName, $Cfg.TargetVersion, $Cfg.CpuCount, $Cfg.MemoryGB, $Cfg.DiskGB, $Cfg.DriveLetter, $Cfg.GuestOS, $vmVlan)
    return @{ Missing = $missing; Blocked = $blocked }
}

function Invoke-Setup {
    param($Cfg)
    # ---------------------------------------------------------------- read the state
    $disks = @(Get-Disk)
    $protected = Get-ProtectedDisks -Disks $disks
    $rows = @($disks | Sort-Object Number | ForEach-Object { Get-DiskRow -Disk $_ -Protected $protected -MinBytes $Cfg.MinBytes })
    Write-Section 'DISKS'
    Write-Table ($rows | Select-Object Number, Do, Size, Bus, Style, Name, Reason)
    $role = Get-HyperVRoleState
    if ($role -eq 'NoServerManager') { Write-Line 'FAIL' 'Get-WindowsFeature is missing: this needs Windows Server.'; return 1 }
    $running = ($role -eq 'Running')
    $ports = @(Get-PortPlan)
    # Names held by another adapter are settled first, so the table, the window and the saved
    # answers use the name each port will really have.
    $portWarn = @(Set-PortRenameHolds -Plan $ports)
    Write-Section 'PORTS'
    Show-Ports $ports

    # ---------------------------------------------------------------- way 1: the questions
    # Saved answers of an earlier run count as given: only what they do not hold is asked
    # (for example the place for the VMs, after an update of the script).
    $asked = ($Cfg.Apply -and ($Cfg.Source -eq 'questions' -or "$($Cfg.Source)".StartsWith('saved answers')))
    if ($asked) {
        $code = Invoke-Wizard -Cfg $Cfg -Protected $protected -Running $running -Ports $ports
        if ($code -eq 2) { Write-Line 'INFO' 'Cancelled. Nothing was changed.'; return 2 }
        if ($code -ne 0) { Write-Line 'FAIL' 'No valid answer. Nothing was changed.'; return 1 }
    }

    $swExists = $false
    if ($Cfg.SwitchName -and (Get-Command -Name Get-VMSwitch -ErrorAction SilentlyContinue)) { $swExists = ((Get-SwitchState $Cfg) -eq 'ready') }
    if ($swExists -and -not $asked -and $Cfg.Given -notcontains 'VMVlanId' -and [int]$Cfg.VMVlanId -eq 0 -and (Get-Command -Name Get-VMNetworkAdapterVlan -ErrorAction SilentlyContinue)) {
        $hc = @(Get-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -ErrorAction SilentlyContinue | Where-Object { "$($_.OperationMode)" -eq 'Access' -and [int]$_.AccessVlanId -gt 0 })
        if ($hc.Count -gt 0) {
            $Cfg.VMVlanId = [int]$hc[0].AccessVlanId
            Write-Line 'INFO' "VMVlanId: VLAN $($Cfg.VMVlanId) of the host's card on '$($Cfg.SwitchName)'; set VMVlanId to change it."
        }
    }
    if (@($Cfg.NetAdapterName).Count -gt 0 -and -not $swExists) {
        $sel = Resolve-PortSelection -Tokens $Cfg.NetAdapterName -Plan $ports -Map @(Read-PortNameMap)
        if ($sel.Error) { Write-Line 'FAIL' "NetAdapterName: $($sel.Error)"; return 1 }
        $Cfg.NetAdapterName = $sel.Targets
        $hv = Get-HostVlan -Cfg $Cfg -Plan $ports
        if ($hv -gt 0 -and -not $asked -and $Cfg.Given -notcontains 'VMVlanId' -and [int]$Cfg.VMVlanId -eq 0) {
            $Cfg.VMVlanId = $hv
            Write-Line 'INFO' "VMVlanId: VLAN $hv of the ports (their driver tagged the VMs' traffic too); set VMVlanId to change it."
        }
    }
    $renames = @($ports | Where-Object { $_.Current -ne $_.Target })
    $volume = Get-DataVolumeState -Cfg $Cfg
    $pick = $null
    $target = $null
    if ($volume.State -eq 'conflict') { Write-Line 'FAIL' $volume.Detail; return 1 }
    if ($volume.State -eq 'ready' -and $Cfg.DataTarget) { Write-Line 'INFO' "DataTarget '$($Cfg.DataTarget)' is not used: $($Cfg.DriveLetter): exists and is the place for the VMs." }
    if ($volume.State -eq 'absent') {
        $cands = @(Get-StorageCandidates -Disks $disks -Protected $protected)
        Write-Section 'STORAGE'
        if ($cands.Count -gt 0) { Show-Storage $cands } else { Write-Line 'INFO' 'No volume, free space or empty disk of 100 GB or more qualifies.' }
        Write-StorageWhyNot -Empty ($cands.Count -eq 0)
        if ($Cfg.DataTarget -or $Cfg.DataTargetId) {
            $found = Resolve-DataTarget -Cfg $Cfg -Rows $cands
            $target = $found.Row
            if (-not $target) {
                Write-Line 'FAIL' "$($found.Why). $($found.Fix)"
                return 1
            }
            if ($target.Kind -eq 'asis') {
                Write-Line 'FAIL' ("{0} is in use ({1}) and keeps its letter. To put the VMs on it as it is, set DriveLetter to {2} and DataTarget to empty." -f $target.Key, $target.Users, $target.Letter)
                return 1
            }
            if ($found.Note) { Write-Line 'INFO' $found.Note }
            $Cfg.DataTarget = $target.Key
            $Cfg.DataTargetId = Get-PlaceId $target
        }
        else {
            $pick = Select-DataDisk -Cfg $Cfg -Rows $rows
            if (-not $pick.Row) {
                if ($Cfg.DiskNumber -ge 0) { Write-Line 'FAIL' "DiskNumber: $($pick.Reason)"; return 1 }
                if ($cands.Count -eq 0) { Write-Line 'FAIL' $script:NoPlaceText; return 1 }
                $pick = $null   # nothing chosen yet: the PLAN asks for it
            }
            elseif ($Cfg.DiskNumber -ge 0 -and -not $Cfg.DiskUniqueId) {
                $Cfg.DiskUniqueId = $pick.Row.UniqueId
                if ($asked) { Save-Answers $Cfg }
            }
        }
    }
    $fwMissing = @(Get-MissingFirewallRules)
    $hostChanges = @(); $switchState = 'unknown'; $vmExists = $false
    if ($running) {
        $hostChanges = @(Get-HostChanges -Cfg $Cfg -VMHost (Get-VMHost) -Networks @(Get-VMMigrationNetwork))
        $switchState = Get-SwitchState $Cfg
        $vmExists = [bool](Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue)
        if (-not $vmExists -and -not (Test-VersionSupported $Cfg)) {
            Write-Line 'FAIL' "This host cannot create VMs of configuration version $($Cfg.TargetVersion) (Get-VMHostSupportedVersion)."
            return 1
        }
    }

    # ---------------------------------------------------------------- the plan
    Write-Section 'PLAN'
    Write-Line 'INFO' "Settings from: $($Cfg.Source)"
    $todo = 0
    $missing = @()
    $blocked = @()
    if ($ports.Count -eq 0) { Write-Line 'WARN' '0 Ports: no physical network port was found' }
    elseif ($renames.Count -eq 0) { Write-Line 'OK' ('0 Ports: ' + (($ports | ForEach-Object { $_.Target }) -join ', ')) }
    else {
        $todo++
        Write-Line 'TODO' ('0 Ports: rename ' + (($renames | ForEach-Object { "'$($_.Current)' -> $($_.Target)" }) -join ', '))
    }
    foreach ($w in $portWarn) { Write-Line 'WARN' "0 Ports: $w" }
    $chosen = @(Get-SwitchRows -Cfg $Cfg -Plan $ports)
    $hostOnPorts = (@($chosen | Where-Object { $_.IPv4 }).Count -gt 0)
    $hostVlan = Get-HostVlan -Cfg $Cfg -Plan $ports
    $bits = @()
    if ($chosen.Count -gt 1) { $bits += 'the two ports make one team (SET)' }
    if ($hostOnPorts -and $hostVlan -gt 0) { $bits += "the host's VLAN $hostVlan moves from the driver of $($chosen[0].Target) to its virtual card" }
    $rest = @($chosen | Where-Object { [int]$_.Vlan -gt 0 -and -not ($hostOnPorts -and $_.Target -eq $chosen[0].Target) })
    if ($rest.Count -gt 0) { $bits += ('the driver VLAN of ' + (($rest | ForEach-Object { "$($_.Target) ($($_.Vlan))" }) -join ', ') + " goes to 0 (the VM card carries VLAN $($Cfg.VMVlanId))") }
    foreach ($x in @($chosen | Select-Object -Skip 1 | Where-Object { $_.IPv4 })) {
        $xv = ''
        if ([int]$x.Vlan -gt 0) { $xv = " with VLAN $($x.Vlan)" }
        $bits += "the address of $($x.Target) ($($x.IPv4)) moves to its own host card 'vEthernet ($($x.Target))'$xv"
    }
    if ($hostOnPorts) { $bits += "then the host's address and gateway must answer" }
    $vlanNote = ''
    if ($bits.Count -gt 0) { $vlanNote = '; ' + ($bits -join '; ') }
    $teamWarn = Get-TeamWarning -Rows $chosen
    $portText = @($chosen | ForEach-Object { $ip = ''; if ($_.IPv4) { $ip = ", $($_.IPv4)" }; "$($_.Target) ($($_.Card)$ip)" }) -join ', '
    $remoteWhy = "this server's own network ($portText) moves to the switch: run the script from the iDRAC virtual console or at the server, not over RDP or PowerShell remoting"
    $finishRows = @()
    if ($volume.State -eq 'ready') {
        Write-Line 'OK' "1 Storage: $($volume.Detail); Hyper-V's folders in $($Cfg.Root)"
        $vmThere = [bool]((Get-Command -Name Get-VM -ErrorAction SilentlyContinue) -and (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue))
        $left = [int64](Get-Volume -DriveLetter $Cfg.DriveLetter -ErrorAction SilentlyContinue).SizeRemaining
        if (-not $vmThere -and $left -gt 0 -and $left -lt ([int64]$Cfg.DiskGB * 1GB + 20GB)) {
            Write-Line 'WARN' ("1 Storage: only {0} free on {1}:; the VM disk can grow to {2} GB" -f (Format-Size $left), $Cfg.DriveLetter, $Cfg.DiskGB)
        }
    }
    elseif ($target) {
        $todo++
        switch ($target.Kind) {
            'volume' {
                Write-Line 'TODO' ("1 Storage: the volume {0} ('{1}', {2} {3}, {4} free, {5}) gets the letter {6}:; nothing on it is erased; Hyper-V's folders go to {7}" -f $target.Key, $target.Label, (Format-Size $target.SizeBytes), $target.FileSystem, (Format-Size $target.FreeBytes), $target.Disk, $Cfg.DriveLetter, $Cfg.Root)
                if ($target.Letter -and $target.Letter -ne $Cfg.DriveLetter -and $Cfg.IsoPath -like "$($target.Letter):\*") {
                    $isoNew = $Cfg.DriveLetter + $Cfg.IsoPath.Substring(1)
                    if ($asked) { Write-Line 'INFO' "1 Storage: the ISO on $($target.Letter): is then read as $isoNew (the saved answers change with it)" }
                    else { Write-Line 'WARN' "1 Storage: the ISO on $($target.Letter): is then read as $isoNew. Change IsoPath in the settings file to it for the next runs." }
                }
                if (-not $asked -and $Cfg.ConfigFile -and $target.Letter -and $target.Letter -ne $Cfg.DriveLetter) {
                    $cf = "$((Resolve-Path -LiteralPath $Cfg.ConfigFile -ErrorAction SilentlyContinue).ProviderPath)"
                    if ($cf -like "$($target.Letter):\*") {
                        Write-Line 'WARN' ("1 Storage: the settings file {0} is on {1}:, which becomes {2}:: run the next run with -ConfigFile {2}{3}" -f $cf, $target.Letter, $Cfg.DriveLetter, $cf.Substring(1))
                    }
                }
            }
            'free' { Write-Line 'TODO' ("1 Storage: a new volume {0}: '{1}' (NTFS 64 KB) in the {2} free space of {3}; the other partitions stay as they are; Hyper-V's folders go to {4}" -f $Cfg.DriveLetter, $Cfg.VolumeLabel, (Format-Size $target.SizeBytes), $target.Disk, $Cfg.Root) }
            default { Write-Line 'TODO' ("1 Storage: ERASE the RAW {0} ({1}) and set it up as {2}: '{3}' (GPT, NTFS 64 KB); Hyper-V's folders go to {4}" -f $target.Disk, (Format-Size $target.SizeBytes), $Cfg.DriveLetter, $Cfg.VolumeLabel, $Cfg.Root) }
        }
        $need = [int64]$Cfg.DiskGB * 1GB + 20GB
        if ($target.FreeBytes -lt $need) { Write-Line 'WARN' ("1 Storage: only {0} free on {1}; the VM disk can grow to {2} GB" -f (Format-Size $target.FreeBytes), $target.Key, $Cfg.DiskGB) }
    }
    elseif ($pick) { $todo++; Write-Line 'TODO' ("1 Storage: ERASE disk {0} ({1}, {2}) -> GPT, NTFS 64 KB, {3}: '{4}'" -f $pick.Row.Number, $pick.Row.Name, $pick.Row.Size, $Cfg.DriveLetter, $Cfg.VolumeLabel) }
    else {
        $todo++; $missing += 'DataTarget'
        Write-Line 'ASK' ("1 Storage: the place for the VMs (it gets {0}: and Hyper-V's folders): mark it in the STORAGE list (the questions of -Apply), or set DataTarget to its key in the JSON file" -f $Cfg.DriveLetter)
    }
    if (@(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction SilentlyContinue | Where-Object { "$($_.AllowLocalFirewallRules)" -eq 'False' }).Count -gt 0) {
        Write-Line 'WARN' '2 Firewall: a domain policy ignores local firewall rules on this server: TCP 6600 and 445 must be opened by that policy (check 12 shows the rules in effect)'
    }
    if ($fwMissing.Count -eq 0) { Write-Line 'OK' '2 Firewall: TCP 6600 and 445 rules present' }
    else { $todo++; Write-Line 'TODO' ('2 Firewall: add ' + (($fwMissing | ForEach-Object { $_.Name }) -join ', ')) }
    switch ($role) {
        'Running' { Write-Line 'OK' '3 Hyper-V: installed and running' }
        'RestartPending' { Write-Line 'WARN' '3 Hyper-V: installed, Windows must restart (if it stays like this: virtualization in the BIOS)' }
        'NoModule' { $todo++; Write-Line 'TODO' '3 Hyper-V: add the Hyper-V PowerShell module' }
        default { $todo++; Write-Line 'TODO' '3 Hyper-V: install the role with its tools (restart, then run the script again)' }
    }
    if (-not $running) {
        Write-Line 'INFO' '4-7 Host settings, switch, ISO and VM: after Hyper-V runs (the script is run again then). Their settings are checked now:'
        # A switch or VM made before (Hyper-V installed earlier, hypervisor not started now) is kept.
        $swNow = 'unknown'
        if ($Cfg.SwitchName -and (Get-Command -Name Get-VMSwitch -ErrorAction SilentlyContinue)) { $swNow = Get-SwitchState $Cfg }
        $vmNow = [bool]((Get-Command -Name Get-VM -ErrorAction SilentlyContinue) -and (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue))
        if (-not $Cfg.SwitchName) { $missing += 'SwitchName'; Write-Line 'ASK' '5 Switch: its name (must equal the destination)' }
        if ($swNow -eq 'ready') { Write-Line 'OK' "5 Switch: '$($Cfg.SwitchName)' (External) exists" }
        elseif (@($Cfg.NetAdapterName).Count -eq 0) { $missing += 'NetAdapterName'; Write-Line 'ASK' '5 Switch: its port(s)' }
        else {
            # Only a WARN before Hyper-V runs: the switch is made after the restart, where the
            # same check refuses it. Refusing now would also stop the Hyper-V install.
            $why = Get-AdapterProblem -Names $Cfg.NetAdapterName -Plan $ports -SwitchName $Cfg.SwitchName
            if ($why) { Write-Line 'WARN' "5 Switch (after the restart this stops the run): $why" }
            elseif ($Cfg.SwitchName) {
                Write-Line 'INFO' ("5 Switch: '{0}' on {1}{2}" -f $Cfg.SwitchName, $portText, $vlanNote)
                if ($teamWarn) { Write-Line 'WARN' "5 Switch: $teamWarn" }
            }
            if ($hostOnPorts -and (Test-RemoteSession)) { Write-Line 'WARN' "5 Switch (after the restart): $remoteWhy" }
        }
        if ($vmNow) { Write-Line 'OK' "6-7 VM: $($Cfg.VMName) exists and is kept as it is" }
        else {
            $vmIn = Test-VMInputs $Cfg
            $missing += $vmIn.Missing; $blocked += $vmIn.Blocked
        }
    }
    else {
        if ($hostChanges.Count -eq 0) { Write-Line 'OK' "4 Host: Hyper-V's default folders in $($Cfg.Root), live migration, Kerberos, SMB, networks" }
        else { $todo++; foreach ($c in $hostChanges) { Write-Line 'TODO' "4 Host: $c" } }
        $finishCard = $false
        if ($switchState -eq 'ready') {
            $finishRows = @($ports | Where-Object { $_.Bound -eq $Cfg.SwitchName -and [int]$_.Vlan -gt 0 })
            $finishCard = [bool](Get-VMNetworkAdapter -ManagementOS -SwitchName $Cfg.SwitchName -ErrorAction SilentlyContinue)
            if ($finishRows.Count -gt 0 -and $finishCard) {
                # A host card that already carries a VLAN was set on purpose: nothing to finish.
                $tag = @(Get-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -ErrorAction SilentlyContinue | Where-Object { "$($_.OperationMode)" -eq 'Access' -and [int]$_.AccessVlanId -gt 0 })
                if ($tag.Count -gt 0) { $finishRows = @() }
            }
        }
        switch ($switchState) {
            'ready' {
                if ($finishRows.Count -gt 0) {
                    $todo++
                    Write-Line 'TODO' ("5 Switch: finish the VLAN move: VLAN {0} still set in the drivers of {1}" -f $finishRows[0].Vlan, (($finishRows | ForEach-Object { $_.Current }) -join ', '))
                    if ($finishCard -and (Test-RemoteSession)) { if ($Cfg.Apply) { $blocked += "5 Switch: $remoteWhy" } else { Write-Line 'WARN' "5 Switch: $remoteWhy" } }
                }
                else { Write-Line 'OK' "5 Switch: '$($Cfg.SwitchName)' (External)" }
            }
            'wrongtype' { Write-Line 'FAIL' "5 Switch: '$($Cfg.SwitchName)' exists but is not External"; return 1 }
            'absent' {
                $todo++
                if (@($Cfg.NetAdapterName).Count -eq 0) { $missing += 'NetAdapterName'; Write-Line 'ASK' "5 Switch: create '$($Cfg.SwitchName)' on the port(s) still to be chosen" }
                else {
                    Write-Line 'TODO' ("5 Switch: create '{0}' on {1}{2}" -f $Cfg.SwitchName, $portText, $vlanNote)
                    if ($teamWarn) { Write-Line 'WARN' "5 Switch: $teamWarn" }
                    if ($hostOnPorts -and (Test-RemoteSession)) { if ($Cfg.Apply) { $blocked += "5 Switch: $remoteWhy" } else { Write-Line 'WARN' "5 Switch: $remoteWhy" } }
                }
            }
            default { $todo++; $missing += 'SwitchName'; Write-Line 'ASK' '5 Switch: its name (must equal the destination) and its port(s)' }
        }
        if ($vmExists) { Write-Line 'OK' "6-7 VM: $($Cfg.VMName) exists and is kept as it is" }
        else {
            $todo++
            $vmIn = Test-VMInputs $Cfg
            $missing += $vmIn.Missing; $blocked += $vmIn.Blocked
        }
    }

    foreach ($b in $blocked) { Write-Line 'FAIL' $b }
    if ($todo -eq 0 -and $running) {
        $null = Write-Readiness (Get-ReadinessReport $Cfg)
        Write-NextSteps $Cfg
        Write-Line 'OK' 'Setup is complete. The readiness lines above are for information; -CheckReady gives them as an exit code.'
        return 0
    }
    if (-not $Cfg.Apply) {
        Write-Host ''
        Write-Line 'INFO' 'DRY RUN: nothing was changed. To make the changes: .\Setup-HyperVNode.ps1 -Apply  (or -Apply -ConfigFile <file>)'
        if ($blocked.Count -gt 0) { return 1 }
        return 0
    }
    if ($blocked.Count -gt 0) { return 1 }
    if ($missing.Count -gt 0) {
        Write-Line 'FAIL' ("Missing setting(s): $($missing -join ', '). Put them in the JSON file, pass them as parameters, or run without -ConfigFile to be asked.")
        return 1
    }
    if ($todo -eq 0 -and $role -eq 'RestartPending') {
        Write-Section 'RESTART'
        Write-Line 'WARN' 'Nothing else to do before Windows restarts for Hyper-V. After the restart run the SAME command again.'
        if ($Cfg.RestartIfNeeded) {
            $answer = Read-Answer 'Type yes (in English; YES, Yes or yes) to restart Windows now (anything else: restart later yourself)'
            if (Test-Yes $answer) { Restart-ForHyperV }
        }
        return 10
    }
    if ($running -and $switchState -eq 'absent') {
        $why = Get-AdapterProblem -Names $Cfg.NetAdapterName -Plan $ports -SwitchName $Cfg.SwitchName
        if ($why) { Write-Line 'FAIL' $why; return 1 }
    }

    # ---------------------------------------------------------------- confirm
    Write-Section 'CONFIRM'
    if ($pick) { Write-Line 'WARN' ("Disk {0} ({1}, {2}) will be ERASED and become {3}:" -f $pick.Row.Number, $pick.Row.Name, $pick.Row.Size, $Cfg.DriveLetter) }
    if ($target -and $target.Kind -eq 'volume' -and $target.Letter -and $target.Letter -ne $Cfg.DriveLetter) {
        Write-Line 'WARN' ("{0} on {2} becomes {1}: (its data stays). No share, service program, AD DS, SYSVOL, SQL Server, DHCP, WSUS, IIS, DFS Replication, search index, page file, crash dump or VM setting was found on {0}; data that other programs keep on {0} is not checked: change their paths to {1}:." -f $target.Key, $Cfg.DriveLetter, $target.Disk)
    }
    if ($target -and $target.Kind -eq 'free') { Write-Line 'WARN' ("A new volume {0}: is made in the {1} of free space on {2}; the other partitions there stay as they are." -f $Cfg.DriveLetter, (Format-Size $target.SizeBytes), $target.Disk) }
    if ($target -and $target.Kind -eq 'disk') {
        Write-Line 'WARN' ("The RAW {0} is ERASED and set up as {1}:. RAW means Windows reads no partitions on it: make sure no other system uses it." -f $target.Disk, $Cfg.DriveLetter)
    }
    if ($role -in @('Available', 'RestartPending') -and $Cfg.RestartIfNeeded) { Write-Line 'WARN' 'Windows RESTARTS by itself at the end of this run, for Hyper-V.' }
    if ($renames.Count -gt 0) { Write-Line 'INFO' ("The ports are renamed: " + (($renames | ForEach-Object { "'$($_.Current)' -> $($_.Target)" }) -join ', ')) }
    if ($running -and $switchState -eq 'absent') { Write-Line 'WARN' "The network on $($Cfg.NetAdapterName -join ', ') drops for a few seconds when the switch is created$vlanNote." }
    $answer = Read-Answer 'Type yes (in English; YES, Yes or yes) to make the changes of the PLAN above (anything else cancels)'
    if (-not (Test-Yes $answer)) { Write-Line 'INFO' 'Cancelled. Nothing was changed.'; return 2 }

    # ---------------------------------------------------------------- apply
    $step = ''
    try {
        if ($renames.Count -gt 0) {
            $step = '0 Ports'
            $chosenNums = @(Get-ChosenPorts -Cfg $Cfg -Plan $ports | ForEach-Object { $_.Number })
            foreach ($w in @(Rename-Ports -Plan $ports)) { Write-Line 'WARN' "0 Ports: $w" }
            if ($chosenNums.Count -gt 0) { $Cfg.NetAdapterName = @($ports | Where-Object { $chosenNums -contains $_.Number } | ForEach-Object { $_.Target }) }
            Write-Line 'OK' "$step done"
        }
        if ($target) {
            $step = '1 Storage'
            Set-DataTarget -Cfg $Cfg -Target $target
            Write-Line 'OK' "$step done: $($Cfg.DriveLetter): is the place for the VMs"
            if ($target.Kind -eq 'volume' -and $target.Letter -and $target.Letter -ne $Cfg.DriveLetter -and $Cfg.IsoPath -like "$($target.Letter):\*") {
                $Cfg.IsoPath = $Cfg.DriveLetter + $Cfg.IsoPath.Substring(1)
                Write-Line 'INFO' "IsoPath is now $($Cfg.IsoPath): its volume got the letter $($Cfg.DriveLetter):."
            }
            # V: exists now and is found by its letter: the place's key and identity are not needed any more.
            if ($asked) { $Cfg.DataTarget = ''; $Cfg.DataTargetId = ''; Save-Answers $Cfg }
        }
        elseif ($pick) { $step = '1 Storage'; Initialize-DataDisk -Cfg $Cfg -Row $pick.Row; Write-Line 'OK' "$step done" }
        if ($fwMissing.Count -gt 0) { $step = '2 Firewall'; Add-FirewallRules -Rules $fwMissing; Write-Line 'OK' "$step done" }
        if ($role -in @('Available', 'NoModule')) {
            $step = '3 Hyper-V'
            $restart = Install-HyperVRole -State $role
            Write-Line 'OK' "$step done"
            if ($restart) { $role = 'RestartPending' } else { $role = Get-HyperVRoleState }
        }
        if ($role -eq 'RestartPending') {
            Write-Section 'RESTART'
            Write-Line 'WARN' 'Windows must restart for Hyper-V. After the restart run the SAME command again; it goes on where it stopped.'
            if ($Cfg.RestartIfNeeded) { Restart-ForHyperV }
            return 10
        }
        if (-not $running) {
            Write-Line 'INFO' 'Hyper-V runs now: run the script again for steps 4 to 7.'
            return 0
        }
        if ($hostChanges.Count -gt 0) { $step = '4 Host'; Set-HostMigration $Cfg; Write-Line 'OK' "$step done" }
        if ($switchState -eq 'absent') {
            $step = '5 Switch'
            $warn = New-NodeSwitch -Cfg $Cfg -Plan $ports
            Write-Line 'OK' "$step done"
            if ($warn) { Write-Line 'WARN' $warn }
        }
        elseif ($finishRows.Count -gt 0) {
            $step = '5 Switch'
            $fv = [int]$finishRows[0].Vlan
            $gw = ''
            if ($finishCard) {
                $gw = Get-PortGateway -Index @(Get-HostCardIndex $Cfg)
                if ($gw -and -not (Test-Gateway $gw)) { $gw = '' }
            }
            Complete-SwitchVlan -Cfg $Cfg -Rows $finishRows -Vlan $fv -HostCard $finishCard
            if ($finishCard -and $gw) {
                $why = Wait-HostNetwork -Cfg $Cfg -Ips @() -Gateway $gw
                if ($why) {
                    Set-VMNetworkAdapterVlan -ManagementOS -VMNetworkAdapterName $Cfg.SwitchName -Untagged -ErrorAction SilentlyContinue
                    foreach ($r in $finishRows) { Set-NetAdapterAdvancedProperty -Name $r.Current -RegistryKeyword $r.VlanKeyword -RegistryValue $fv -ErrorAction SilentlyContinue }
                    throw "finishing the VLAN move cut the host's network ($why); the VLAN was put back on the ports. Check that the physical switch ports carry VLAN $fv tagged (trunk)."
                }
            }
            Write-Line 'OK' "$step done (VLAN move finished)"
        }
        if (-not $vmExists) {
            $step = '6 ISO'; $iso = Copy-IsoToDataVolume -Cfg $Cfg -Source $Cfg.IsoPath; Write-Line 'OK' "$step done: $iso"
            $step = '7 VM'; New-NodeVM -Cfg $Cfg -Iso $iso; Write-Line 'OK' "$step done"
        }
    }
    catch {
        Write-Line 'FAIL' "Step $step failed: $($_.Exception.Message)"
        Write-Line 'INFO' 'The steps before it are done. Fix the cause and run the same command again; it goes on where it stopped.'
        return 3
    }
    $null = Write-Readiness (Get-ReadinessReport $Cfg)
    Write-NextSteps $Cfg
    Write-Line 'OK' 'Setup is complete. The readiness lines above are for information (the ISO stays in the VM until -PrepareMove).'
    return 0
}

# Builds the settings: the JSON file (or the saved answers), then the command line on top.
# Returns @{ Cfg; Code } where Code is 0 to go on, or the exit code.
function Resolve-Config {
    param([System.Collections.IDictionary]$Bound)
    $first = New-NodeConfig -Values $Bound
    $file = ''
    $source = 'questions'
    if ($first.ConfigFile) { $file = $first.ConfigFile; $source = "file $file" }
    else {
        $saved = Get-AnswersPath
        $owner = ''
        if (Test-Path -LiteralPath $saved -PathType Leaf) {
            $tag = ''
            try {
                $head = Get-Content -LiteralPath $saved -Raw -Encoding UTF8 | ConvertFrom-Json
                $owner = "$($head._computer)"; $tag = "$($head._serviceTag)"
            }
            catch { $owner = '' }
            $myTag = Get-ServiceTag
            $mine = $true
            if ($tag -and $myTag) { $mine = ($tag -eq $myTag) }
            elseif ($owner) { $mine = ($owner -eq "$env:COMPUTERNAME") }
            if (-not $mine) {
                Write-Line 'INFO' "Saved answers in $saved belong to another server ($owner $tag): not used."
                $saved = ''
            }
        }
        if ($saved -and (Test-Path -LiteralPath $saved -PathType Leaf)) {
            if ($first.CheckReady -or $first.PrepareMove -or -not $first.Apply) { $file = $saved; $source = "saved answers $saved" }
            elseif ($first.Apply -and (Test-CanAsk)) {
                $use = "$(Read-Answer "Use the answers saved in $saved ? [Y/n]")".Trim()
                if ($use -notmatch '^(n|no|nein)$') { $file = $saved; $source = "saved answers $saved" }
            }
        }
    }
    $merged = [ordered]@{}
    if ($file) {
        $read = Read-ConfigFile -Path $file
        if ($read.Error) { Write-Line 'FAIL' $read.Error; return @{ Cfg = $first; Code = 1 } }
        foreach ($k in $read.Values.Keys) { $merged[$k] = $read.Values[$k] }
    }
    foreach ($k in $Bound.Keys) { $merged[$k] = $Bound[$k] }
    if (@($Bound.Keys) -contains 'DiskNumber' -and @($Bound.Keys) -notcontains 'DiskUniqueId') { $merged['DiskUniqueId'] = '' }
    # A place named on the command line is found by its key, not by an identity saved for another one;
    # a disk number on the command line wins over a place from the file.
    if (@($Bound.Keys) -contains 'DataTarget') { $merged['DataTargetId'] = '' }
    elseif (@($Bound.Keys) -contains 'DiskNumber') { $merged['DataTarget'] = ''; $merged['DataTargetId'] = '' }
    $cfg = New-NodeConfig -Values $merged
    # Keys that only the saved answers gave: a value of them that this host refuses is asked again.
    $fromSaved = @()
    if ($file -and "$source".StartsWith('saved answers') -and $read) { $fromSaved = @(@($read.Values.Keys) | Where-Object { @($Bound.Keys) -notcontains $_ }) }
    $cfg | Add-Member -NotePropertyName FromSaved -NotePropertyValue $fromSaved -Force
    if (-not $first.Apply -and -not $file) { $source = 'defaults and command line (the questions come with -Apply)' }
    elseif (-not (Test-CanAsk) -and -not $file) { $source = 'defaults and command line (this session cannot ask)' }
    $cfg.Source = $source
    if ($cfg.MigrationNetwork) {
        $net = ConvertTo-SubnetCidr $cfg.MigrationNetwork
        if (-not $net) { Write-Line 'FAIL' "MigrationNetwork '$($cfg.MigrationNetwork)' is not an IPv4 subnet like 10.10.50.0/24."; return @{ Cfg = $cfg; Code = 1 } }
        $cfg.MigrationNetwork = $net
    }
    $cfg.IsoPath = ConvertTo-CleanPath $cfg.IsoPath
    return @{ Cfg = $cfg; Code = 0 }
}

function Invoke-HyperVNode {
    param([System.Collections.IDictionary]$Bound)
    $ErrorActionPreference = 'Stop'
    if ($null -eq $Bound) { $Bound = @{} }
    $keys = @($Bound.Keys)
    $isCheck = ($keys -contains 'CheckReady') -and [bool]$Bound['CheckReady']
    $isPrepare = ($keys -contains 'PrepareMove') -and [bool]$Bound['PrepareMove']
    $mode = 'setup'
    if ($isCheck) { $mode = 'check' } elseif ($isPrepare) { $mode = 'prepare move' }
    Write-Host ("Setup-HyperVNode {0}   {1:yyyy-MM-dd HH:mm:ss}   mode: {2}" -f $script:ScriptVersion, (Get-Date), $mode)
    if ($isCheck -and $isPrepare) { Write-Line 'FAIL' 'Use -CheckReady or -PrepareMove, not both.'; return 1 }
    if (Get-Preflight) { return 1 }
    $resolved = Resolve-Config -Bound $Bound
    if ($resolved.Code -ne 0) { return $resolved.Code }
    $cfg = $resolved.Cfg
    if ($cfg.CheckReady) {
        if ((Get-HyperVRoleState) -ne 'Running') { Write-Line 'FAIL' 'Hyper-V is not running on this host.'; return 1 }
        Write-Line 'INFO' "Settings from: $($cfg.Source)"
        return (Write-Readiness (Get-ReadinessReport $cfg))
    }
    if ($cfg.PrepareMove) { return (Invoke-PrepareMove $cfg) }
    if (-not $cfg.Apply) { Write-Line 'INFO' 'DRY RUN (no -Apply): nothing will be changed or asked.' }
    return (Invoke-Setup $cfg)
}

# ======================================================================== run with a log
# Dot-sourcing the script (. .\Setup-HyperVNode.ps1) only loads the functions, for the tests.
if ($MyInvocation.InvocationName -eq '.') { return }

$logName = 'HyperV-Node_{0:yyyyMMdd-HHmmss}.log' -f (Get-Date)
$logging = $false
foreach ($dir in @($PSScriptRoot, [System.IO.Path]::GetTempPath())) {
    if (-not $dir) { continue }
    $script:LogFile = Join-Path $dir $logName
    try { $null = Start-Transcript -Path $script:LogFile -ErrorAction Stop; $logging = $true; break } catch { $script:LogFile = '' }
}
if (-not $logging) { Write-Host 'No log file could be written.' -ForegroundColor Yellow }

$exitCode = 3
try { $exitCode = [int]@(Invoke-HyperVNode -Bound $PSBoundParameters)[-1] }
catch { Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red; $exitCode = 3 }
finally {
    if ($logging) { $null = Stop-Transcript; Write-Host "Log: $script:LogFile" }
}
exit $exitCode
