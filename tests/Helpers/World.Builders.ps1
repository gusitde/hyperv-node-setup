# Small builders for the world of a test. ASCII only.

# A config for a direct call of a phase or of Get-ReadinessReport. Source stays 'command line and defaults'
# (anything but 'questions', so the wizard does not run).
function global:New-HVCfg {
    param([hashtable]$Extra = @{})
    # VMInstallOS is n here: step 1.9 (Windows onto the disk of the test VM) is left out, as for a system that is installed by hand.
    # A test of step 1.9 itself passes VMInstallOS and VMImageName in -Extra.
    $v = [ordered]@{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); VMName = 'VM01'; VMInstallOS = $false }
    foreach ($k in $Extra.Keys) { $v[$k] = $Extra[$k] }
    return (New-NodeConfig -Values $v)
}

# A real file of the size given, as a stand-in for the installation ISO.
function global:New-HVIso {
    param([string]$Dir, [string]$Name = 'WS2022.iso', [int]$Bytes = 2MB)
    $p = Join-Path $Dir $Name
    [System.IO.File]::WriteAllBytes($p, (New-Object byte[] $Bytes))
    return $p
}

# Hides one command from Get-Command (a missing PowerShell module command).
function global:Hide-HVCommand {
    param([string]$Name)
    Mock Get-Command { & $global:RealGetCommand -Name $Name -ErrorAction SilentlyContinue }
    Mock Get-Command { $null } -ParameterFilter { $Name -eq $global:HVHidden }
    $global:HVHidden = $Name
}

# The questions that are marked with keys (the console list): the STORAGE list comes first in the wizard
# (one candidate: the RAW disk), then the ports. -NoStorage leaves the storage keys out.
function global:Enable-HVMarking {
    param([string[]]$Keys = @('1', 'Enter'), [switch]$NoStorage)
    $global:HVCanReadKey = $true
    if (-not $NoStorage) { Set-HVKeys @('1', 'Enter') }
    Set-HVKeys $Keys
}

# Only Port1 carries a host address (two ports with an address cannot share one switch).
function global:Set-HVOneIp { $global:HVWorld.IPs = @($global:HVWorld.IPs | Where-Object { [int]$_.InterfaceIndex -ne 6 }) }

# A partition with its volume on a disk of the world (letter '' = no letter).
function global:Add-HVPart {
    param($W, [int]$Disk, [int]$Num, [string]$Letter = '', [int64]$Size = 500GB, [int64]$Offset = 1MB, [string]$Type = 'Basic',
        [bool]$Boot = $false, [bool]$Sys = $false, [string]$FS = 'NTFS', [int64]$Free = 400GB, [string]$Label = 'Data')
    $key = "$($Disk):$Num"
    $dl = [char]0
    if ($Letter) { $dl = [char]$Letter }
    $part = [pscustomobject]@{ Type = $Type; PartitionNumber = $Num; DriveLetter = $dl; Offset = $Offset; Size = $Size
        IsBoot = $Boot; IsSystem = $Sys; VolumeKey = $key; DiskNumber = $Disk }
    $old = @()
    if ($W.DiskParts.ContainsKey($Disk)) { $old = @($W.DiskParts[$Disk]) }
    $W.DiskParts[$Disk] = $old + $part
    $vol = [pscustomobject]@{ DriveType = 'Fixed'; Size = $Size; SizeRemaining = $Free; FileSystem = $FS; FileSystemLabel = $Label }
    if ($Letter) { $W.Volumes[$Letter] = $vol; $W.LetterDisk[$Letter] = $Disk } else { $W.PartVols[$key] = $vol }
    return $part
}

function global:Get-HVCands { return @(Get-StorageCandidates -Disks @(Get-Disk) -Protected (Get-ProtectedDisks -Disks @(Get-Disk))) }

# Kind: volume (D: on disk 1), free (6 TB free on GPT disk 1), disk (the RAW disk 1, the default)
function global:Set-HVStorage {
    param([string]$Kind)
    $W = $global:HVWorld
    if ($Kind -eq 'volume') { $W.Disks[1].PartitionStyle = 'GPT'; $W.DiskParts[1] = @(); $null = Add-HVPart -W $W -Disk 1 -Num 2 -Letter 'D' }
    if ($Kind -eq 'free') { $W.Disks[1].PartitionStyle = 'GPT'; $W.DiskParts[1] = @(); $W.Disks[1].LargestFreeExtent = [int64]6TB }
}

# Windows has restarted after the Hyper-V role was installed: the role runs.
function global:Complete-HVRestart {
    if ($global:HVWorld.RoleNotStarted) { $global:HVHidden = '' }
    $global:HVWorld.FeatureState = 'Installed'; $global:HVWorld.Hypervisor = $true; $global:HVWorld.RoleNotStarted = $false
}
