# The stand-in for the storage of Windows on a system that step 14 has just installed (task 14.7). The scripts of the
# task run for real against it, so what they ask of Windows is tested too. It answers as real systems did, on 22
# December 2026, when they were given drives of the pool of a cluster:
#   - Get-Disk does not name a drive that is in a pool. Get-PhysicalDisk does, and names the drives of that pool that
#     stayed in other servers too, without a number;
#   - Remove-VirtualDisk fails on such a pool ("its configuration is read-only"), Remove-StoragePool removes it all
#     the same, and each of its drives is then a disk again, with one partition;
#   - Reset-PhysicalDisk on a drive that is in a pool says nothing and changes nothing; on a drive that an old pool left
#     half behind (Stale) it is what makes the drive one that can be pooled again.
# The world is $global:HVNew (Extra.NewSystem.ps1): Drives.Disks, .Pools, .Spaces and the marks of the system. A test
# names what Windows refuses: PoolStays (the words for the pool), ClearFails (a disk number and its words), PoolReadFails
# and SpacesFail (the words when the drives of a pool, or the virtual disks, are read), PoolNames (the numbers of the
# drives that a read of a pool names; $null: all); and what happens meanwhile: OnDrives (by the count of the read before
# which it runs) and OnClear (before the clearing). ASCII only.

# The commands of Windows that the scripts call, each with the function that answers for it.
$global:HVNewStoreCommands = @{ 'Get-Disk' = 'Get-HVStoreDisk'; 'Set-Disk' = 'Set-HVStoreDisk'; 'Clear-Disk' = 'Clear-HVStoreDisk'
    'Get-PhysicalDisk' = 'Get-HVStoreDrive'; 'Reset-PhysicalDisk' = 'Reset-HVStoreDrive'; 'Get-StoragePool' = 'Get-HVStorePool'
    'Set-StoragePool' = 'Set-HVStorePool'; 'Remove-StoragePool' = 'Remove-HVStorePool'; 'Get-VirtualDisk' = 'Get-HVStoreSpace'
    'Remove-VirtualDisk' = 'Remove-HVStoreSpace'; 'Update-StorageProviderCache' = 'Update-HVStoreCache'
    'Get-Cluster' = 'Get-HVStoreCluster'; 'Get-CimInstance' = 'Get-HVStoreCim'; 'Get-Item' = 'Get-HVStoreItem' }

# Runs a script of task 14.7 as the new system runs it: in this scope the commands above are those of the stand-in.
function global:Invoke-HVNewStore {
    param([string]$Text, [object[]]$Arguments = @())
    foreach ($name in $global:HVNewStoreCommands.Keys) { Set-Alias -Name $name -Value $global:HVNewStoreCommands[$name] -Scope Local }
    & ([scriptblock]::Create($Text)) @Arguments
}

function global:Get-HVStoreDisk {
    [CmdletBinding()] param()
    foreach ($d in @($global:HVNew.Drives.Disks | Where-Object { -not $_.Pool })) {
        $one = @{ Number = $d.Number; UniqueId = $d.Id; FriendlyName = $d.Model; BusType = $d.Bus; Size = $d.GB * 1GB; PartitionStyle = $d.Style }
        $one += @{ NumberOfPartitions = $d.Parts; IsBoot = $d.Boot; IsSystem = $d.System; IsOffline = [bool]$d.Offline; IsReadOnly = [bool]$d.ReadOnly }
        [pscustomobject]$one
    }
}

function global:Get-HVStoreDrive {
    [CmdletBinding()] param([Parameter(ValueFromPipeline = $true)]$Pool)
    process {
        $w = $global:HVNew
        if ($Pool -and $w.PoolReadFails) { Write-Error "$($w.PoolReadFails)"; return }
        $named = @($w.Drives.Disks | Where-Object { -not $Pool -or "$($_.Pool)" -eq "$($Pool.FriendlyName)" })
        if ($Pool -and $null -ne $w.PoolNames) { $named = @($named | Where-Object { @($w.PoolNames) -contains $_.Number }) }
        foreach ($d in $named) {
            $can = -not $d.Pool -and -not $d.System -and -not $d.Stale -and "$($d.Bus)" -notin 'USB', 'Virtual'
            $one = @{ DeviceId = "$($d.Number)"; UniqueId = $d.Id; FriendlyName = $d.Model; BusType = $d.Bus; Size = $d.GB * 1GB; CanPool = $can }
            [pscustomobject]$one
        }
    }
}

function global:Set-HVStoreDisk {
    [CmdletBinding(SupportsShouldProcess)] param([int]$Number, [bool]$IsOffline, [bool]$IsReadOnly)
    $d = @($global:HVNew.Drives.Disks | Where-Object { "$($_.Number)" -eq "$Number" })[0]
    if ($PSBoundParameters.ContainsKey('IsOffline') -and $PSCmdlet.ShouldProcess("disk $Number")) { $d.Offline = $IsOffline }
    if ($PSBoundParameters.ContainsKey('IsReadOnly') -and $PSCmdlet.ShouldProcess("disk $Number")) { $d.ReadOnly = $IsReadOnly }
}

# A disk that is offline or read-only is not cleared, as in Windows. With ClearHitsSystem the disk of the system
# loses its partitions too: that must never happen, and the task must see it.
function global:Clear-HVStoreDisk {
    [CmdletBinding(SupportsShouldProcess)] param([int]$Number, [switch]$RemoveData, [switch]$RemoveOEM)
    $w = $global:HVNew
    $d = @($w.Drives.Disks | Where-Object { "$($_.Number)" -eq "$Number" })[0]
    if ($w.ClearFails -and [int]$w.ClearFails.Number -eq $Number) { Write-Error "$($w.ClearFails.Words)"; return }
    if ($d.Offline -or $d.ReadOnly -or -not $RemoveData -or -not $RemoveOEM) { Write-Error "disk $Number cannot be cleared as it is"; return }
    if (-not $PSCmdlet.ShouldProcess("disk $Number")) { return }
    $w.Cleared += $Number
    $d.Style = 'RAW'
    $d.Parts = 0
    if ($w.ClearHitsSystem) { foreach ($own in @($w.Drives.Disks | Where-Object { $_.System })) { $own.Parts = 0 } }
}

function global:Get-HVStorePool {
    [CmdletBinding()] param()
    [pscustomobject]@{ FriendlyName = 'Primordial'; IsPrimordial = $true }
    foreach ($name in @($global:HVNew.Drives.Pools)) { [pscustomobject]@{ FriendlyName = $name; IsPrimordial = $false } }
}

# The pool goes: its drives that are in this server are disks again, with one partition; the others are named no more.
function global:Remove-HVStorePool {
    [CmdletBinding(SupportsShouldProcess)] param([Parameter(ValueFromPipeline = $true)]$Pool)
    process {
        $w = $global:HVNew
        if ($w.PoolStays) { Write-Error "$($w.PoolStays)"; return }
        if (-not $PSCmdlet.ShouldProcess("$($Pool.FriendlyName)")) { return }
        $w.Drives.Disks = @($w.Drives.Disks | Where-Object { "$($_.Pool)" -ne "$($Pool.FriendlyName)" -or "$($_.Number)" })
        foreach ($d in @($w.Drives.Disks | Where-Object { "$($_.Pool)" -eq "$($Pool.FriendlyName)" })) {
            $d.Pool = ''
            $d.Style = 'GPT'
            $d.Parts = 1
            $d.Offline = $true
        }
        $w.Drives.Pools = @($w.Drives.Pools | Where-Object { $_ -ne "$($Pool.FriendlyName)" })
        $w.Drives.Spaces = @()
    }
}

function global:Get-HVStoreSpace {
    [CmdletBinding()] param([Parameter(ValueFromPipeline = $true)]$Pool)
    begin { if ($global:HVNew.SpacesFail) { Write-Error "$($global:HVNew.SpacesFail)" } }
    process { foreach ($name in @($global:HVNew.Drives.Spaces)) { [pscustomobject]@{ FriendlyName = $name; Pool = "$($Pool.FriendlyName)" } } }
}

function global:Remove-HVStoreSpace {
    [CmdletBinding(SupportsShouldProcess)] param([Parameter(ValueFromPipeline = $true)]$Space)
    process { Write-Error 'The storage pool could not complete the operation because its configuration is read-only.' }
}

# Changes nothing here.
function global:Set-HVStorePool { [CmdletBinding(SupportsShouldProcess)] param([Parameter(ValueFromPipeline = $true)]$Pool, [bool]$IsReadOnly) process { } }

# A drive that is in a pool is not freed by its reset; one that an old pool left half behind can be pooled again.
function global:Reset-HVStoreDrive {
    [CmdletBinding(SupportsShouldProcess)] param([Parameter(ValueFromPipeline = $true)]$Drive)
    process {
        if (-not $PSCmdlet.ShouldProcess("$($Drive.UniqueId)")) { return }
        foreach ($d in @($global:HVNew.Drives.Disks | Where-Object { $_.Id -eq "$($Drive.UniqueId)" -and -not $_.Pool })) { $d.Stale = $false }
    }
}
function global:Update-HVStoreCache { [CmdletBinding()] param([string]$DiscoveryLevel) }

# The marks of a system that is more than a fresh install.
function global:Get-HVStoreCluster {
    [CmdletBinding()] param()
    if (-not "$($global:HVNew.Drives.Cluster)") { Write-Error 'The cluster service is not running.'; return }
    [pscustomobject]@{ Name = "$($global:HVNew.Drives.Cluster)" }
}
function global:Get-HVStoreCim {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter)
    if ($ClassName -eq 'Win32_ComputerSystem') { return [pscustomobject]@{ PartOfDomain = [bool]$global:HVNew.Drives.Domain } }
    [pscustomobject]@{ State = "$($global:HVNew.Drives.Service)"; StartMode = "$($global:HVNew.Drives.Start)" }
}
function global:Get-HVStoreItem {
    [CmdletBinding()] param([string]$LiteralPath, [switch]$Force)
    if ($global:HVNew.Drives.Database) { [pscustomobject]@{ FullName = $LiteralPath } }
}
