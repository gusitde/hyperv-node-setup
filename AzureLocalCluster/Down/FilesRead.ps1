# Which volumes, drives and file shares the servers of the old cluster have, for task 17.2: what the servers share is asked of one of them,
# what is its own of each server. Both scripts run on a server of the old cluster, and only read. A command that fails ends its read:
# nothing is taken as read. The volumes themselves are read by the walk (Down/FilesWalk.ps1).

# What the servers share: the shared volumes with their folders, the cluster disks that are no shared volume (Disk: the id of the disk;
# Witness: it is the disk on which the cluster keeps its vote), and the virtual disks that no server can open now.
$script:DownFileClusterRead = {
    $shared = @(); $disks = @()
    foreach ($one in @(Get-ClusterSharedVolume -ErrorAction Stop)) {
        $paths = @($one.SharedVolumeInfo | Where-Object { $_ } | ForEach-Object { @{ Path = "$($_.FriendlyVolumeName)"; Volume = "$($_.Partition.Name)" } })
        $shared += @{ Name = "$($one.Name)"; State = "$($one.State)"; Owner = "$($one.OwnerNode)"; Paths = $paths }
    }
    $names = @($shared | ForEach-Object { $_.Name })
    $rest = @(Get-ClusterResource -ErrorAction Stop | Where-Object { "$($_.ResourceType)" -eq 'Physical Disk' -and $names -notcontains "$($_.Name)" })
    $witness = ''
    if ($rest.Count -gt 0) { $witness = "$((Get-ClusterQuorum -ErrorAction Stop).QuorumResource.Name)" }
    foreach ($one in $rest) {
        $id = "$(@($one | Get-ClusterParameter -ErrorAction Stop | Where-Object { "$($_.Name)" -eq 'DiskIdGuid' } | ForEach-Object { $_.Value })[0])"
        $disks += @{ Name = "$($one.Name)"; State = "$($one.State)"; Owner = "$($one.OwnerNode)"; Disk = $id; Witness = ("$($one.Name)" -eq $witness) }
    }
    $lost = @(Get-VirtualDisk -ErrorAction Stop | Where-Object { "$($_.OperationalStatus)" -match 'Detached' } |
            ForEach-Object { @{ Name = "$($_.FriendlyName)"; Size = [long]$_.Size } })
    @{ Name = "$((Get-Cluster -ErrorAction Stop).Name)"; Shared = $shared; Disks = $disks; Lost = $lost }
}

# What one server has: the name of its cluster, its service tag, its Windows folder, its volumes (no drive for discs, and no shared volume),
# its disks and their partitions, its file shares (none of those that Windows makes for itself), and its encrypted volumes. The shares and
# the encryption are read apart: SharesWhy and LocksWhy say why one of them could not be read. No key of an encrypted volume is asked for.
$script:DownFileNodeRead = {
    # One disk, as the page needs it.
    function Get-DiskFacts {
        param($Disk)
        return @{ Number = "$($Disk.Number)"; Name = "$($Disk.FriendlyName)"; Size = [long]$Disk.Size; Id = "$($Disk.Guid)"
            Shared = [bool]$Disk.IsClustered; Offline = [bool]$Disk.IsOffline }
    }
    # One volume, with the partition that it lies on: its type and the number of its disk; both are '' when Windows names none on this server.
    function Get-VolumeFacts {
        param($Volume, $Part)
        $system = "$($Volume.FileSystem)"
        if (-not $system) { $system = "$($Volume.FileSystemType)" }
        return @{ Path = "$($Volume.Path)"; Letter = "$($Volume.DriveLetter)".Trim([char]0).Trim(); Label = "$($Volume.FileSystemLabel)"
            FileSystem = $system; Removable = ("$($Volume.DriveType)" -eq 'Removable'); Size = [long]$Volume.Size
            Type = "$($Part.GptType)"; Disk = "$($Part.DiskNumber)" }
    }
    $out = @{ Cluster = "$((Get-Cluster -ErrorAction Stop).Name)"; Tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim()
        Windows = "$env:windir"; Shares = @(); SharesWhy = ''; Locks = @(); LocksWhy = '' }
    $out.Disks = @(Get-Disk -ErrorAction Stop | ForEach-Object { Get-DiskFacts -Disk $_ })
    $parts = @(Get-Partition -ErrorAction Stop)
    $volumes = @(Get-Volume -ErrorAction Stop | Where-Object { "$($_.DriveType)" -ne 'CD-ROM' })
    $out.Volumes = @(foreach ($volume in @($volumes | Where-Object { "$($_.FileSystem) $($_.FileSystemType)" -notmatch 'CSVFS' })) {
            $path = "$($volume.Path)"
            $part = @($parts | Where-Object { @($_.AccessPaths) -contains $path })[0]
            Get-VolumeFacts -Volume $volume -Part $part
        })
    $paths = @($volumes | ForEach-Object { "$($_.Path)" })
    $out.Parts = @($parts | Where-Object { @($_.AccessPaths | Where-Object { $paths -contains $_ }).Count -eq 0 } | ForEach-Object {
            @{ Disk = "$($_.DiskNumber)"; Size = [long]$_.Size; Type = "$($_.GptType)" }
        })
    $out.Used = @($parts | ForEach-Object { "$($_.DiskNumber)" } | Sort-Object -Unique)
    try {
        $shares = @(Get-SmbShare -ErrorAction Stop | Where-Object { -not $_.Special -and "$($_.Name)" -ne 'ClusterStorage$' })
        $out.Shares = @($shares | ForEach-Object { @{ Name = "$($_.Name)"; Path = "$($_.Path)" } })
    }
    catch { $out.SharesWhy = "$($_.Exception.Message)" }
    $ask = @{ Namespace = 'root\cimv2\Security\MicrosoftVolumeEncryption'; ClassName = 'Win32_EncryptableVolume' }
    try {
        $locks = @(Get-CimInstance @ask -ErrorAction Stop | Where-Object { [int]$_.ProtectionStatus -ne 0 -or [int]$_.EncryptionMethod -ne 0 })
        $out.Locks = @($locks | ForEach-Object { "$($_.DeviceID)" })
    }
    catch { if ("$($_.Exception.NativeErrorCode)" -ne 'InvalidNamespace') { $out.LocksWhy = "$($_.Exception.Message)" } }
    $out
}

# Which servers of the old cluster are read: @{ Ask; Out; Unread }. Ask: those that are up, each @{ Name; Fqdn; Tag }. Out: those that are not
# read, each with the reason in a sentence: one that is a node of the new cluster by now is never asked, and one that is silent needs the
# reason that task 17.1 found for it. Unread: those that are silent without a reason.
function Get-DownFileServers {
    param($Ctx)
    $out = @{ Ask = @(); Out = @(); Unread = @() }
    foreach ($node in @((Get-DownRun -Ctx $Ctx).Nodes | Where-Object { $_ })) {
        $name = "$($node.Name)"; $address = "$($node.Fqdn)"
        if (-not $address) { $address = $name }
        if ($node.InNew) { $out.Out += "${name}: it is a node of the new cluster now, so it is not asked" }
        elseif (@('Up', 'Paused') -contains "$($node.State)") { $out.Ask += @{ Name = $name; Fqdn = $address; Tag = "$($node.Tag)" } }
        elseif ("$($node.Explained)") { $out.Out += "${name}: $("$($node.Explained)".TrimEnd('.'))" }
        else { $out.Unread += "${name}: it does not answer, so its own drives were not read" }
    }
    return $out
}

# What the servers share, from the first server that answers as one of the old cluster. Throws when none does, with what the last one said.
function Read-DownFileCluster {
    param([string]$Cluster, [string]$First, $Servers)
    $order = @($Servers | Where-Object { $_.Fqdn -eq $First }) + @($Servers | Where-Object { $_.Fqdn -ne $First })
    $why = 'no server of the old cluster answers'
    foreach ($server in $order) {
        try {
            $seen = Get-ChapterTwoFromNode -Node $server.Fqdn -Script $script:DownFileClusterRead
            if ("$($seen.Name)" -ne $Cluster) { throw "it is a server of the cluster '$($seen.Name)', not of $Cluster" }
            return $seen
        }
        catch { $why = "$($server.Name): $(Get-GuardProblem -Problem $_)" }
    }
    throw $why
}

# What one server has. Throws when it does not answer, or answers as another server than the old one: the volumes of a wrong server must
# not pass for those of the old one.
function Read-DownFileNode {
    param([string]$Cluster, $Server)
    $seen = Get-ChapterTwoFromNode -Node $Server.Fqdn -Script $script:DownFileNodeRead
    if ("$($seen.Cluster)" -ne $Cluster) { throw "it is a server of the cluster '$($seen.Cluster)', not of $Cluster" }
    if ($Server.Tag -and "$($seen.Tag)" -ne $Server.Tag) { throw "its name reaches the server with the service tag $($seen.Tag), not $($Server.Tag)" }
    if ("$($seen.Windows)" -notmatch '\A[A-Za-z]:\\[^\\]') { throw 'it does not say on which drive its Windows is' }
    return $seen
}

# All of it: @{ Kind; Cluster; Nodes; Unread; Out }. Cluster is $null when nobody said what the servers share. Nodes: one table for each server
# that was read: Name, Fqdn and Seen. Unread: what could not be read, each as a sentence. Out: what is not looked at on purpose. It throws nothing.
function Read-DownFileMap {
    param($Ctx)
    $down = Get-DownRun -Ctx $Ctx
    $servers = Get-DownFileServers -Ctx $Ctx
    $map = @{ Kind = "$($down.Kind)"; Cluster = $null; Nodes = @(); Unread = @($servers.Unread); Out = @($servers.Out) }
    if ($servers.Ask.Count + $servers.Unread.Count -eq 0) { $map.Unread += 'task 17.1 named no server of the old cluster that can be read' }
    try { $map.Cluster = Read-DownFileCluster -Cluster "$($down.Name)" -First "$($down.Node)" -Servers $servers.Ask }
    catch { $map.Unread += "the shared volumes and the cluster disks: they were not read ($(Get-GuardProblem -Problem $_))" }
    foreach ($server in $servers.Ask) {
        try { $seen = Read-DownFileNode -Cluster "$($down.Name)" -Server $server }
        catch { $map.Unread += "$($server.Name): its drives were not read ($(Get-GuardProblem -Problem $_))"; continue }
        $map.Nodes += @{ Name = $server.Name; Fqdn = $server.Fqdn; Seen = $seen }
        if ("$($seen.SharesWhy)") { $map.Unread += "$($server.Name): its file shares were not read ($("$($seen.SharesWhy)".Trim().TrimEnd('.')))" }
    }
    return $map
}
