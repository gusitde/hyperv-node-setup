# What task 14.7 reads in the new system before it clears a drive, and what it clears. The read tells whether the
# system is one that was just installed: a system that is a node of a cluster, that is a member of a domain, or
# that carries the database of a cluster is never cleared. The drives that are cleared are the ones that are not
# the system: never the disk the system started from, never the mirror of the boot card, never a USB drive and
# never a virtual drive of the iDRAC. The clearing is Microsoft's own procedure for drives that held Storage
# Spaces before: what an old cluster left on them (its pool, its virtual disks) is removed first.

# The read: the disks, the pools and virtual disks that the drives still carry, and the marks of a system that
# is more than a fresh install.
$script:NewDrivesRead = {
    Update-StorageProviderCache -DiscoveryLevel Full -ErrorAction SilentlyContinue
    $disks = @()
    foreach ($disk in @(Get-Disk -ErrorAction Stop | Where-Object { $null -ne $_.Number } | Sort-Object Number)) {
        $one = @{ Number = [int]$disk.Number; Model = "$($disk.FriendlyName)"; Bus = "$($disk.BusType)"; GB = [math]::Round($disk.Size / 1GB) }
        $one += @{ Style = "$($disk.PartitionStyle)"; Boot = [bool]$disk.IsBoot; System = [bool]$disk.IsSystem; Parts = [int]$disk.NumberOfPartitions }
        $disks += $one
    }
    $pools = @(Get-StoragePool -ErrorAction Stop | Where-Object { -not $_.IsPrimordial } | ForEach-Object { "$($_.FriendlyName)" })
    $spaces = @(Get-VirtualDisk -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FriendlyName)" })
    $cluster = ''
    try { $cluster = "$((Get-Cluster -ErrorAction Stop -WarningAction SilentlyContinue).Name)" } catch { $cluster = '' }
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='ClusSvc'" -ErrorAction SilentlyContinue
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    $free = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { $_.CanPool }).Count
    @{ Disks = $disks; Pools = $pools; Spaces = $spaces; Cluster = $cluster; Service = "$($service.State)"; Start = "$($service.StartMode)"
        Database = [bool](Get-Item -LiteralPath (Join-Path $env:windir 'Cluster\CLUSDB') -Force -ErrorAction SilentlyContinue)
        Domain = [bool]$computer.PartOfDomain; CanPool = $free }
}

# The clearing, on the new system. $Numbers: the disks that are cleared, by number. What an old cluster left is
# removed first; then each disk is put online and writable and cleared, as Microsoft's page says it.
$script:NewDrivesClear = {
    param([int[]]$Numbers)
    Update-StorageProviderCache -DiscoveryLevel Full -ErrorAction SilentlyContinue
    foreach ($pool in @(Get-StoragePool -ErrorAction SilentlyContinue | Where-Object { -not $_.IsPrimordial })) {
        $pool | Set-StoragePool -IsReadOnly:$false -ErrorAction SilentlyContinue
        $pool | Get-VirtualDisk -ErrorAction SilentlyContinue | Remove-VirtualDisk -Confirm:$false -ErrorAction SilentlyContinue
        $pool | Remove-StoragePool -Confirm:$false -ErrorAction SilentlyContinue
    }
    foreach ($disk in @(Get-Disk -ErrorAction Stop | Where-Object { $Numbers -contains [int]$_.Number -and -not $_.IsBoot -and -not $_.IsSystem })) {
        if ($disk.IsOffline) { $disk | Set-Disk -IsOffline:$false }
        if ($disk.IsReadOnly) { $disk | Set-Disk -IsReadOnly:$false }
        if ("$($disk.PartitionStyle)" -ne 'RAW') { $disk | Clear-Disk -RemoveData -RemoveOEM -Confirm:$false }
    }
    $held = @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { -not $_.CanPool -and "$($_.BusType)" -in 'SAS', 'SATA', 'NVMe' })
    $held = @($held | Where-Object { ($_.CannotPoolReason -join ',') -notmatch 'In a Pool|In Use by Cluster' })
    foreach ($drive in $held) { $drive | Reset-PhysicalDisk -ErrorAction SilentlyContinue }
    Update-StorageProviderCache -DiscoveryLevel Full -ErrorAction SilentlyContinue
}

# Why a system is no fresh install, as texts; none when it is one. Its data drives are cleared only then.
function Get-NewDrivesRefusals {
    param($Read)
    $why = @()
    if ("$($Read.Cluster)") { $why += "it is a node of the cluster $($Read.Cluster)" }
    if ("$($Read.Service)" -and "$($Read.Service)" -ne 'Stopped') { $why += "its cluster service is $("$($Read.Service)".ToLower())" }
    if ("$($Read.Start)" -eq 'Auto') { $why += 'its cluster service starts by itself' }
    if ($Read.Database) { $why += 'it carries the database of a cluster' }
    if ($Read.Domain) { $why += 'it is a member of a domain' }
    return $why
}

# The disks that task 14.7 may clear: every disk that is not the system. Never the disk that the system started
# from or that holds it, never the mirror of a boot card, never a USB drive and never a virtual drive.
function Get-NewDrivesTargets {
    param($Read)
    return @($Read.Disks | Where-Object {
            -not $_.Boot -and -not $_.System -and "$($_.Bus)" -notin 'USB', 'File Backed Virtual', 'Virtual' -and
            "$($_.Model)" -notmatch '\A(NVMe )?DELL ?BOSS|Virtual'
        })
}

# The disk that the system started from and that holds it, as one text: its number, what it is, and its partitions.
# Task 14.7 reads it before and after the clearing: the two texts must be the same.
function Get-NewDrivesSystemText {
    param($Read)
    $own = @($Read.Disks | Where-Object { $_.Boot -or $_.System } | Sort-Object { [int]$_.Number })
    return (@($own | ForEach-Object { "disk $($_.Number), $($_.Model), $($_.Style), $($_.Parts) partition(s)" }) -join '; ')
}

# The targets as rows of a table: what each disk is, and what is on it now.
function Get-NewDrivesRows {
    param([object[]]$Targets)
    return @($Targets | ForEach-Object {
            $now = 'empty'
            if ("$($_.Style)" -ne 'RAW') { $now = "$($_.Style), $($_.Parts) partition(s)" }
            [pscustomobject]@{ Disk = $_.Number; Size = "$($_.GB) GB"; Model = "$($_.Model)"; Bus = "$($_.Bus)"; Now = $now }
        })
}

# The cluster whose paused node this server was, read now through another of its nodes: @{ Name; Volumes; Bad },
# where Bad says why its volumes are not safe on the other nodes. $null when this wizard paused no node under the
# name that the server had. A cluster that cannot be read is not safe: nobody knows that it holds without this
# server's drives.
function Get-NewDrivesOldCluster {
    param([string]$NameBefore)
    $open = @((Read-ChapterTwoDrainRecords).Values | Where-Object { "$($_.PausedAt)" -and -not "$($_.ResumedAt)" })
    $record = @($open | Where-Object { "$($_.Node)" -eq $NameBefore })[0]
    if (-not $NameBefore -or -not $record) { return $null }
    $old = @{ Name = "$($record.Cluster)"; Volumes = 0; Bad = 'none of its other nodes could be read' }
    try {
        $place = "$(@(Get-ChapterTwoClusterNames | Where-Object { "$($_.Name)" -eq $old.Name })[0].Place)"
        $guesses = @(Get-ChapterTwoClusterNodeGuesses -Place $place | Where-Object { $_ -ne $NameBefore })
        $node = Find-ChapterTwoClusterNode -Cluster $old.Name -Guesses $guesses
        if (-not $node) { return $old }
        $now = Get-ChapterTwoDrainCluster -Node $node
    }
    catch { return $old }
    $down = @($now.Volumes | Where-Object { "$($_.State)" -ne 'Online' } | ForEach-Object { "$($_.Name)" })
    $sick = @($now.Disks | Where-Object { "$($_.Health)" -eq 'Unhealthy' } | ForEach-Object { "$($_.Name)" })
    $old.Volumes = @($now.Volumes).Count
    $old.Bad = ''
    if ($down.Count -gt 0) { $old.Bad = "its volume(s) $($down -join ', ') are not online" }
    elseif ($sick.Count -gt 0) { $old.Bad = "its virtual disk(s) $($sick -join ', ') are unhealthy" }
    return $old
}
