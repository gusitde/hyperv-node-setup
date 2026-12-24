# From what the old servers say of their volumes (Down/FilesRead.ps1) to the places that the walk reads (Down/FilesWalk.ps1), for task 17.2.
# A place is one volume: a cluster disk that is no shared volume, a shared volume, or a drive of one server. What cannot be read gets a
# sentence in Unread and makes line U-1 NOT CHECKED; what is not looked at on purpose gets one in Out, and the page names both.

# Files that count as those of a person wherever they lie, also in a folder of a program: virtual disks and images of discs.
$script:DownFilePicks = '\.(vhdx?|avhdx?|vhds|iso)\z'

# The folders and files that Windows makes on every volume. What is in such a folder is counted and not listed.
$script:DownFileOwn = '\A(System Volume Information)\\'
$script:DownFileOwnFiles = '\A(pagefile|hiberfil|swapfile)\.sys\z|(\A|\\)desktop\.ini\z'

# The folders of Windows and of programs on the drive that Windows starts from, without the Windows folder, which is not read. System: those
# that the system of Azure Local makes there for itself. And the files of Windows at the top of that drive and of the folder of an account.
$script:DownFileDriveOwn = 'Program Files(?: \(x86\))?|ProgramData|System Volume Information|Recovery|Boot|EFI|Config\.Msi|PerfLogs|\$WinREAgent|' +
    '\$SysReset|\$Windows\.~\w+|Users\\Default|Users\\[^\\]+\\AppData'
$script:DownFileDriveSystem = 'Agents|CloudContent|CloudDeployment|DeploymentPackage|EceStore|GMACache|ImageComposition|MASLogs|NugetStore|Observability|' +
    'Packages|WindowsAzure'
$script:DownFileDriveFiles = '\A(DumpStack\.log(\.tmp)?|bootmgr|BOOTNXT|BOOTSECT\.BAK|bootTel\.dat)\z|\AUsers\\[^\\]+\\ntuser(\.[^\\]*)?\z'

# The partitions that hold no file of a person, by the type that the disk names: they are read, and when that fails they are only named.
# Quiet: partitions that never carry a volume, or whose volume Windows names elsewhere.
$script:DownFileParts = @{ '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}' = 'the start partition (EFI)'
    '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}' = 'the recovery partition' }
$script:DownFilePartsQuiet = @('{e3c9e316-0b5c-4db8-817d-f92df00215ae}', '{5808c8aa-7e8f-42e0-85d2-e1e90434cfb3}', '{af9b60a0-1431-4f62-bc68-3311714a69ad}')

# A place, with what is the same for most of them; $With brings the rest. Key: the name by which a later run finds the same volume again. At: the
# servers that can read it, in this order. Root: where the walk begins; Prefix: the same as a person writes it. System: what it is when it
# belongs to the system itself: then all of it is counted only, and a read that fails does not hold the work up. The others: Down/FilesWalk.ps1.
function Get-DownFilePlace {
    param([hashtable]$With)
    $place = @{ Key = ''; Kind = 'local'; Name = ''; On = ''; At = @(); Root = ''; Prefix = ''; Leave = @(); Enter = @(); Own = $script:DownFileOwn
        OwnFiles = $script:DownFileOwnFiles; Picks = $script:DownFilePicks; Huge = [long]1GB; Whole = $false; Loose = $false; System = '' }
    foreach ($key in $With.Keys) { $place[$key] = $With[$key] }
    if ($place.System) { $place.Whole = $true; $place.Picks = '(?!)'; $place.Huge = [long]::MaxValue }
    return $place
}

# The servers through which something shared can be read, the one that owns it first: @{ Name; Fqdn } each.
function Get-DownFileDoors {
    param($Map, [string]$First)
    $doors = @($Map.Nodes | Where-Object { $_ } | ForEach-Object { @{ Name = $_.Name; Fqdn = $_.Fqdn } })
    return @($doors | Where-Object { $_.Name -eq $First }) + @($doors | Where-Object { $_.Name -ne $First })
}

# Two ids of a disk are the same, whether they stand in brackets or not. An empty one is the same as none.
function Test-DownFileSameId {
    param([string]$One, [string]$Other)
    return ($One -and $One.Trim('{', '}') -eq $Other.Trim('{', '}'))
}

# How a person names a volume of a server: by its letter, else by its label and size.
function Get-DownFileVolumeName {
    param($Volume)
    if ("$($Volume.Letter)") { return "$($Volume.Letter):" }
    $label = 'no label'
    if ("$($Volume.Label)") { $label = "label $($Volume.Label)" }
    return "a volume without a letter ($label, $(Format-MoveFileSize -Bytes $Volume.Size))"
}

# Where the walk of a volume begins, and how a person writes that place: by its letter, else by the path that Windows gives every volume.
function Get-DownFileRoot {
    param($Volume)
    if ("$($Volume.Letter)") { return @{ Root = "\\?\$($Volume.Letter):\"; Prefix = "$($Volume.Letter):\" } }
    return @{ Root = "$($Volume.Path)"; Prefix = "$($Volume.Path)" }
}

# The places of the shared volumes. On a cluster that Azure deployed, the volume Infrastructure_1 belongs to the system: it is counted, and
# only a virtual disk in it, or a file of more than 1 GB, is listed.
function Get-DownFileSharedPlaces {
    param($Map, $Out)
    foreach ($one in @($Map.Cluster.Shared | Where-Object { $_ })) {
        $paths = @($one.Paths | Where-Object { $_ -and "$($_.Path)" })
        if ("$($one.State)" -ne 'Online') { $Out.Unread += "the shared volume $($one.Name): its state is '$($one.State)'"; continue }
        if ($paths.Count -eq 0) { $Out.Unread += "the shared volume $($one.Name): the cluster names no folder of it"; continue }
        foreach ($path in $paths) {
            $root = "$($path.Path)".TrimEnd('\')
            $whole = $Map.Kind -eq 'azure' -and $root -match '\\Infrastructure_\d+\z'
            $with = @{ Key = "shared:$root"; Kind = 'shared'; Name = $root; On = 'shared'; Whole = $whole; Root = "\\?\$root\"; Prefix = "$root\" }
            $with.At = @(Get-DownFileDoors -Map $Map -First "$($one.Owner)")
            $Out.Places += Get-DownFilePlace -With $with
        }
    }
}

# The places of the cluster disks that are no shared volume: the volumes that the server which owns such a disk has on it. The disk on which
# the cluster keeps its vote has a folder of the cluster, and the one with its performance history belongs to the cluster as a whole.
function Get-DownFileDiskPlaces {
    param($Map, $Out)
    foreach ($one in @($Map.Cluster.Disks | Where-Object { $_ })) {
        if ("$($one.State)" -ne 'Online') { $Out.Unread += "the cluster disk $($one.Name): its state is '$($one.State)'"; continue }
        $owner = @($Map.Nodes | Where-Object { $_.Name -eq "$($one.Owner)" })[0]
        if (-not $owner) { $Out.Unread += "the cluster disk $($one.Name): its owner '$($one.Owner)' was not read"; continue }
        $numbers = @($owner.Seen.Disks | Where-Object { Test-DownFileSameId -One "$($one.Disk)" -Other "$($_.Id)" } | ForEach-Object { "$($_.Number)" })
        $volumes = @($owner.Seen.Volumes | Where-Object { $_ -and $numbers -contains "$($_.Disk)" })
        if ($volumes.Count -eq 0) { $Out.Unread += "the cluster disk $($one.Name): no volume of it was found on its owner $($one.Owner)"; continue }
        foreach ($volume in $volumes) {
            $with = (Get-DownFileRoot -Volume $volume) + @{ Key = "disk:$($volume.Path)"; Kind = 'disk'; Name = "$($one.Name)"; On = $owner.Name }
            $with.At = @(@{ Name = $owner.Name; Fqdn = $owner.Fqdn })
            if ($one.Witness) { $with.Own = '\A(System Volume Information|Cluster)\\' }
            if ("$($one.Name) $($volume.Label)" -match 'ClusterPerformanceHistory') { $with.System = 'the performance history of the cluster' }
            $Out.Places += Get-DownFilePlace -With $with
        }
    }
}

# Whether a volume that a server names is read elsewhere, or is none: it lies on a cluster disk, it is a shared volume, it is a drive of
# another server that Windows shows here too, or it is an empty reader for cards.
function Test-DownFileElsewhere {
    param($Map, $Node, $Volume, $Out)
    if ($Volume.Removable -and [long]$Volume.Size -eq 0) { return $true }
    if (@($Map.Cluster.Shared | ForEach-Object { $_.Paths } | ForEach-Object { "$($_.Volume)" }) -contains "$($Volume.Path)") { return $true }
    if ("$($Volume.Disk)") {
        $disk = @($Node.Seen.Disks | Where-Object { "$($_.Number)" -eq "$($Volume.Disk)" })[0]
        return (@($Map.Cluster.Disks | Where-Object { $_ -and (Test-DownFileSameId -One "$($_.Disk)" -Other "$($disk.Id)") }).Count -gt 0)
    }
    $same = @($Map.Nodes | ForEach-Object { $_.Seen.Volumes } | Where-Object { "$($_.Path)" -eq "$($Volume.Path)" -and "$($_.Disk)" })
    return ($same.Count -gt 0 -or @($Out.Places | Where-Object { $_.Key -like "local:*:$($Volume.Path)" }).Count -gt 0)
}

# What is special on the drive that Windows starts from: the Windows folder and the folders of the shared volumes are left out.
function Get-DownFileDrive {
    param($Map, $Node)
    $own = $script:DownFileDriveOwn
    if ($Map.Kind -eq 'azure') { $own = "$own|$script:DownFileDriveSystem" }
    $leave = @("$($Node.Seen.Windows)".Substring(3).TrimEnd('\'))
    foreach ($path in @($Map.Cluster.Shared | ForEach-Object { $_.Paths } | Where-Object { "$($_.Path)" })) {
        if ("$($path.Path)".Substring(0, 2) -eq "$($Node.Seen.Windows)".Substring(0, 2)) { $leave += "$($path.Path)".Substring(3).TrimEnd('\') }
    }
    return @{ Leave = $leave; Enter = @('ClusterStorage'); Own = "\A($own)\\"; OwnFiles = "$script:DownFileOwnFiles|$script:DownFileDriveFiles"; Loose = $true }
}

# The places of the drives of one server. A volume whose file system Windows does not know cannot be read: it is named, and never called empty.
function Get-DownFileLocalPlaces {
    param($Map, $Node, $Out)
    $system = "$($Node.Seen.Windows)".Substring(0, 1); $there = $false
    foreach ($volume in @($Node.Seen.Volumes | Where-Object { $_ })) {
        if (Test-DownFileElsewhere -Map $Map -Node $Node -Volume $volume -Out $Out) { continue }
        $name = Get-DownFileVolumeName -Volume $volume
        $with = (Get-DownFileRoot -Volume $volume) + @{ Key = "local:$($Node.Name):$($volume.Path)"; Name = $name; On = $Node.Name
            At = @(@{ Name = $Node.Name; Fqdn = $Node.Fqdn }); System = "$($script:DownFileParts["$($volume.Type)"])" }
        if ($system -eq "$($volume.Letter)") { $there = $true; $with += Get-DownFileDrive -Map $Map -Node $Node }
        elseif (-not $with.System -and @('', 'Unknown', 'RAW') -contains "$($volume.FileSystem)") {
            $Out.Unread += "$name of $($Node.Name): Windows knows no file system on it (locked by its encryption, never formatted, or of another system)"
            continue
        }
        $Out.Places += Get-DownFilePlace -With $with
    }
    if (-not $there) { $Out.Unread += "${system}: of $($Node.Name): the drive that Windows starts from is not among its volumes" }
}

# The disks of one server that no volume speaks for: one that is offline was not read; one without a partition, or a partition without a
# volume, is named. The disks of the cluster are not among them.
function Get-DownFileDrives {
    param($Node, $Out)
    $mine = @($Node.Seen.Disks | Where-Object { $_ -and -not $_.Shared -and [long]$_.Size -gt 0 })
    foreach ($disk in $mine) {
        $name = "drive $($disk.Number) of $($Node.Name) ($($disk.Name), $(Format-MoveFileSize -Bytes $disk.Size))"
        if ($disk.Offline) { $Out.Unread += "${name}: it is offline" }
        elseif (@($Node.Seen.Used) -notcontains "$($disk.Number)") { $Out.Out += "${name}: it holds no partition" }
    }
    $numbers = @($mine | Where-Object { -not $_.Offline } | ForEach-Object { "$($_.Number)" })
    foreach ($part in @($Node.Seen.Parts | Where-Object { $_ -and $numbers -contains "$($_.Disk)" })) {
        if ($script:DownFilePartsQuiet -contains "$($part.Type)") { continue }
        $size = Format-MoveFileSize -Bytes $part.Size
        $Out.Out += "a partition of $size on drive $($part.Disk) of $($Node.Name): Windows names no volume on it"
    }
}

# The virtual disks that no server can open now, but for those that a shared volume or a cluster disk speaks for already.
function Get-DownFileLost {
    param($Map, $Out)
    $names = @(@($Map.Cluster.Shared) + @($Map.Cluster.Disks) | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    foreach ($one in @($Map.Cluster.Lost | Where-Object { $_ })) {
        if (@($names | Where-Object { $_.Contains("($($one.Name))") }).Count -gt 0) { continue }
        $Out.Unread += "the virtual disk $($one.Name) ($(Format-MoveFileSize -Bytes $one.Size)): no server can open it now (it is detached)"
    }
}

# Every place of the old cluster: @{ Places; Unread; Out }, the cluster disks first, then the shared volumes, then the drives of each server.
function Get-DownFilePlaces {
    param($Map)
    $out = @{ Places = @(); Unread = @(); Out = @() }
    Get-DownFileDiskPlaces -Map $Map -Out $out
    Get-DownFileSharedPlaces -Map $Map -Out $out
    Get-DownFileLost -Map $Map -Out $out
    foreach ($node in @($Map.Nodes | Where-Object { $_ })) {
        Get-DownFileLocalPlaces -Map $Map -Node $node -Out $out
        Get-DownFileDrives -Node $node -Out $out
        $out.Out += "$($node.Seen.Windows) of $($node.Name): the Windows folder itself"
    }
    return $out
}
