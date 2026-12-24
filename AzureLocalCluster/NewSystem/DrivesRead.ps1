# What task 14.7 reads in the new system before it clears a drive, and what it clears. The read tells whether the
# system is one that was just installed: a system that is a node of a cluster, that is a member of a domain, or
# that carries the database of a cluster is never cleared. The drives that are cleared are the ones that are not
# the system and that are on a bus of a data drive: never the disk the system started from, never the mirror of the
# boot card, never a USB drive, never a virtual drive of the iDRAC and never a disk that another system lends to this
# one. The clearing is Microsoft's own procedure for drives that held Storage Spaces before: what an old cluster left on
# them (its pool, its virtual disks) is removed first, and only a pool that lies on these drives alone.

# The buses that a data drive of a server is on. What is on another bus (iSCSI, Fibre Channel) can belong to others.
$script:NewDrivesBuses = @('SAS', 'SATA', 'NVMe', 'SCM', 'RAID')

# The read: the disks, the pools and virtual disks that the drives still carry, and the marks of a system that
# is more than a fresh install. Windows does not name a drive that is in a pool among its disks (Get-Disk names the
# virtual disks of the pool there): it is read among the physical drives, with the name of its pool. The drives of
# that pool that stayed in the other servers are named there too, without a number: they are left out. A read of the
# drives of a pool that fails ends the script: a drive that is not named would be taken for a drive that is not there.
$script:NewDrivesRead = {
    Update-StorageProviderCache -DiscoveryLevel Full -ErrorAction SilentlyContinue
    $drives = @(Get-PhysicalDisk -ErrorAction Stop)
    $here = @($drives | Where-Object { "$($_.DeviceId)" -match '\A\d+\z' })
    $disks = @()
    foreach ($disk in @(Get-Disk -ErrorAction Stop | Where-Object { $null -ne $_.Number } | Sort-Object Number)) {
        $one = @{ Number = [int]$disk.Number; Model = "$($disk.FriendlyName)"; Bus = "$($disk.BusType)"; GB = [math]::Round($disk.Size / 1GB) }
        $one += @{ Style = "$($disk.PartitionStyle)"; Boot = [bool]$disk.IsBoot; System = [bool]$disk.IsSystem; Parts = [int]$disk.NumberOfPartitions }
        $same = @($here | Where-Object { [int]$_.DeviceId -eq [int]$disk.Number })[0]
        $one += @{ Id = "$($same.UniqueId)"; Pool = '' }
        if (-not $one.Id) { $one.Id = "$($disk.UniqueId)" }
        $disks += $one
    }
    $pools = @()
    foreach ($pool in @(Get-StoragePool -ErrorAction Stop | Where-Object { -not $_.IsPrimordial })) {
        $held = @($pool | Get-PhysicalDisk -ErrorAction Stop | ForEach-Object { "$($_.UniqueId)" })
        $mine = @($here | Where-Object { $held -contains "$($_.UniqueId)" })
        $pools += @{ Name = "$($pool.FriendlyName)"; Numbers = @($mine | ForEach-Object { [int]$_.DeviceId }) }
        foreach ($drive in $mine) {
            $one = @($disks | Where-Object { $_.Number -eq [int]$drive.DeviceId })[0]
            if ($one) { $one.Pool = "$($pool.FriendlyName)"; continue }
            $one = @{ Number = [int]$drive.DeviceId; Id = "$($drive.UniqueId)"; Model = "$($drive.FriendlyName)"; Bus = "$($drive.BusType)" }
            $one += @{ GB = [math]::Round($drive.Size / 1GB); Style = ''; Boot = $false; System = $false; Parts = 0; Pool = "$($pool.FriendlyName)" }
            $disks += $one
        }
    }
    $spaces = @(); $unread = ''
    try { $spaces = @(Get-VirtualDisk -ErrorAction Stop | ForEach-Object { "$($_.FriendlyName)" }) } catch { $unread = "$($_.Exception.Message)" }
    $cluster = ''
    try { $cluster = "$((Get-Cluster -ErrorAction Stop -WarningAction SilentlyContinue).Name)" } catch { $cluster = '' }
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='ClusSvc'" -ErrorAction SilentlyContinue
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    @{ Disks = @($disks | Sort-Object { $_.Number }); Pools = $pools; Spaces = $spaces; SpacesUnread = $unread; Cluster = $cluster
        Service = "$($service.State)"; Start = "$($service.StartMode)"; Domain = [bool]$computer.PartOfDomain
        Database = [bool](Get-Item -LiteralPath (Join-Path $env:windir 'Cluster\CLUSDB') -Force -ErrorAction SilentlyContinue)
        CanPool = @($drives | Where-Object { $_.CanPool }).Count }
}

# The clearing, on the new system. $Ids: the drives that are cleared, each by its unique id, for a number can belong
# to another drive after a restart. A node of a cluster is refused here too, at the last moment. What an old cluster left
# goes first, and only a pool of which every drive in this server is one of $Ids; then each drive is reset, put online
# and writable, and cleared, in the order of Microsoft's page. A pool that misses most of its drives refuses to remove
# its virtual disks one by one (its configuration is read-only) and goes all the same, with them: so nothing stops
# here. What Windows said is given back, for the read that follows.
$script:NewDrivesClear = {
    param([string[]]$Ids)
    $wanted = @($Ids | Where-Object { $_ })
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='ClusSvc'" -ErrorAction SilentlyContinue
    $database = Get-Item -LiteralPath (Join-Path $env:windir 'Cluster\CLUSDB') -Force -ErrorAction SilentlyContinue
    if ("$($service.State)" -eq 'Running' -or $database) { throw 'the server is a node of a cluster now: nothing is cleared' }
    Update-StorageProviderCache -DiscoveryLevel Full -ErrorAction SilentlyContinue
    $here = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.DeviceId)" -match '\A\d+\z' } | ForEach-Object { "$($_.UniqueId)" })
    foreach ($pool in @(Get-StoragePool -ErrorAction SilentlyContinue | Where-Object { -not $_.IsPrimordial })) {
        $held = @($pool | Get-PhysicalDisk -ErrorAction SilentlyContinue | ForEach-Object { "$($_.UniqueId)" })
        $mine = @($here | Where-Object { $held -contains $_ })
        if ($mine.Count -eq 0 -or @($mine | Where-Object { $wanted -notcontains $_ }).Count -gt 0) { continue }
        $pool | Set-StoragePool -IsReadOnly:$false -ErrorAction SilentlyContinue
        $pool | Get-VirtualDisk -ErrorAction SilentlyContinue | Remove-VirtualDisk -Confirm:$false -ErrorAction SilentlyContinue
        $refused = @()
        $pool | Remove-StoragePool -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable refused
        foreach ($no in @($refused)) { "the pool $($pool.FriendlyName): $(("$($no.Exception.Message)" -split "`r?`n")[0])" }
    }
    Update-StorageProviderCache -DiscoveryLevel Full -ErrorAction SilentlyContinue
    $drives = @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { $wanted -contains "$($_.UniqueId)" })
    foreach ($drive in @($drives | Where-Object { -not $_.CanPool })) { $drive | Reset-PhysicalDisk -ErrorAction SilentlyContinue }
    Update-StorageProviderCache -DiscoveryLevel Full -ErrorAction SilentlyContinue
    $numbers = @($drives | ForEach-Object { "$($_.DeviceId)" } | Where-Object { $_ })
    $disks = @(Get-Disk -ErrorAction Stop | Where-Object { $numbers -contains "$($_.Number)" -or $wanted -contains "$($_.UniqueId)" })
    foreach ($disk in @($disks | Where-Object { -not $_.IsBoot -and -not $_.IsSystem })) {
        try {
            if ($disk.IsOffline) { Set-Disk -Number $disk.Number -IsOffline $false -ErrorAction Stop }
            if ($disk.IsReadOnly) { Set-Disk -Number $disk.Number -IsReadOnly $false -ErrorAction Stop }
            if ("$($disk.PartitionStyle)" -ne 'RAW') { Clear-Disk -Number $disk.Number -RemoveData -RemoveOEM -Confirm:$false -ErrorAction Stop }
        }
        catch { "disk $($disk.Number): $(("$($_.Exception.Message)" -split "`r?`n")[0])" }
    }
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

# The disks that task 14.7 may clear: every disk that is not the system and is on a bus of a data drive. Never the disk
# that the system started from or that holds it, never the mirror of a boot card, never a USB drive and never a virtual
# drive, nor a virtual disk of an old pool: that one goes with its pool.
function Get-NewDrivesTargets {
    param($Read)
    return @($Read.Disks | Where-Object {
            -not $_.Boot -and -not $_.System -and $script:NewDrivesBuses -contains "$($_.Bus)" -and
            "$($_.Model)" -notmatch '\A(NVMe )?DELL ?BOSS|Virtual'
        })
}

# What of the read does not add up, as a text, or '': then nothing is cleared. A pool of which no drive in this server
# was read; a pool that lies on data drives and on a disk that this task never clears; and data drives without a unique
# id of their own: they are cleared by it, and another drive could be the one that is meant.
function Get-NewDrivesDoubt {
    param($Read, [object[]]$Targets)
    $data = @($Targets | ForEach-Object { [int]$_.Number })
    foreach ($pool in @($Read.Pools)) {
        $mine = @($pool.Numbers | ForEach-Object { [int]$_ })
        if ($mine.Count -eq 0) { return "the pool $($pool.Name) is there, and which drives of this server are in it could not be read" }
        $other = @($mine | Where-Object { $data -notcontains $_ })
        $both = "the pool $($pool.Name) lies on the data drives and on disk $($other -join ', '), which this task never clears"
        if ($other.Count -gt 0 -and $other.Count -lt $mine.Count) { return $both }
    }
    $count = @{}
    foreach ($disk in @($Read.Disks)) { $count["$($disk.Id)"] = 1 + [int]$count["$($disk.Id)"] }
    $odd = @($Targets | Where-Object { -not "$($_.Id)" -or $count["$($_.Id)"] -gt 1 } | ForEach-Object { $_.Number })
    if ($odd.Count -gt 0) { return "Windows gives disk $($odd -join ', ') no unique id of its own, and the drives are cleared by that id" }
    return ''
}

# The disk that the system started from and that holds it, as one text: its number, what it is, and its partitions.
# Task 14.7 reads it before and after the clearing: the two texts must be the same.
function Get-NewDrivesSystemText {
    param($Read)
    $own = @($Read.Disks | Where-Object { $_.Boot -or $_.System } | Sort-Object { [int]$_.Number })
    return (@($own | ForEach-Object { "disk $($_.Number), $($_.Model), $($_.Style), $($_.Parts) partition(s)" }) -join '; ')
}

# Of these disks, the ones that are not empty: in a pool, or with a partition table.
function Get-NewDrivesDirty {
    param([object[]]$Disks)
    return @($Disks | Where-Object { "$($_.Pool)" -or "$($_.Style)" -ne 'RAW' })
}

# The targets as rows of a table: what each disk is, and what is on it now.
function Get-NewDrivesRows {
    param([object[]]$Targets)
    return @($Targets | ForEach-Object {
            $now = 'empty'
            if ("$($_.Style)" -ne 'RAW') { $now = "$($_.Style), $($_.Parts) partition(s)" }
            if ("$($_.Pool)") { $now = "in the pool $($_.Pool)" }
            [pscustomobject]@{ Disk = $_.Number; Size = "$($_.GB) GB"; Model = "$($_.Model)"; Bus = "$($_.Bus)"; Now = $now }
        })
}

# The records of the nodes that this wizard holds paused and that server $Index of the plan may have been: the node
# under whose name step 12 or 13 noted the server; when nobody noted a name for it, every node that is not noted as
# another server of the plan. A cluster that was closed as taken down is asked no more: nothing on it needs the drives of
# this server. Names are compared by their first part: task 13.1 takes a full DNS name too. A file of
# the records that cannot be read throws: nobody knows then whether the server was such a node.
function Get-NewDrivesPauses {
    param([string]$Index)
    $doubt = Get-ChapterTwoDrainFileDoubt
    if ($doubt) { throw "nobody knows whether this server was a node of an old cluster: $doubt. Nothing is cleared" }
    $names = @{}
    foreach ($known in @((Read-ChapterTwoParameters).prepare.namesToday.PSObject.Properties | Where-Object { $_ -and "$($_.Value)" })) {
        $names[$known.Name] = ("$($known.Value)" -split '\.')[0]
    }
    $open = @((Read-ChapterTwoDrainRecords).Values | Where-Object { Test-DrainRecordOpen -Record $_ })
    if ($names[$Index]) { return @($open | Where-Object { ("$($_.Node)" -split '\.')[0] -eq $names[$Index] }) }
    return @($open | Where-Object { @($names.Values) -notcontains ("$($_.Node)" -split '\.')[0] })
}

# The cluster of such a node, read now through another of its nodes: @{ Name; Node; Volumes; Bad }, where Bad says why
# its volumes are not safe on the other nodes. A cluster that cannot be read is not safe: nobody knows that it holds
# without the drives of this server.
function Get-NewDrivesOldCluster {
    param($Pause)
    $node = "$($Pause.Node)"
    $old = @{ Name = "$($Pause.Cluster)"; Node = $node; Volumes = 0; Bad = 'none of its other nodes could be read' }
    try {
        $place = "$(@(Get-ChapterTwoClusterNames | Where-Object { "$($_.Name)" -eq $old.Name })[0].Place)"
        $guesses = @(Get-ChapterTwoClusterNodeGuesses -Place $place | Where-Object { $_ -ne $node })
        $other = Find-ChapterTwoClusterNode -Cluster $old.Name -Guesses $guesses
        if (-not $other) { return $old }
        $now = Get-ChapterTwoDrainCluster -Node $other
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
