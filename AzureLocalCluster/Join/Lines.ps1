# The ten lines of task 16.2, the first five of them: does the server fit the cluster that it joins? They are judged from what
# Join/Read.ps1 read of the server and of a node. A server that differs is refused by the cluster after it has taken part of it in,
# so every line must be OK before step 16 changes anything. A part that could not be read is NOT CHECKED with the reason, never
# OK. The other five lines and the table are in Join/More.ps1.

$script:JoinTexts = [ordered]@{ 'N-1' = 'Its system is of the version that the cluster runs'
    'N-2' = 'It is free: in no cluster, in no domain, and no server of an old cluster'
    'N-3' = 'Its data drives are those that a node gives the pool, healthy and empty'
    'N-4' = 'Its network ports have the names and the speed of those of a node'
    'N-5' = 'Its storage ports are up and carry nothing yet'
    'N-6' = 'Its address is the planned one, on its first management port'
    'N-7' = 'It asks the DNS servers and a time server of the cluster'
    'N-8' = 'It reaches a node on the ports 445 and 5985, and the node reaches it on 5985'
    'N-9' = 'Azure Arc lists it as connected, next to the nodes'
    'N-10' = 'Active Directory has no computer account of its name yet' }

# One line. $Bad: what is wrong, as texts: with none the line is OK and says $Good. -Unsure: nobody can say that it is wrong either.
function New-JoinLine {
    param([string]$Id, [string[]]$Bad = @(), [string]$Good = '', [string]$Do = '', [switch]$Unsure)
    $wrong = @($Bad | Where-Object { $_ })
    if ($wrong.Count -eq 0) { return (New-ChapterTwoLine -Id $Id -Text $script:JoinTexts[$Id] -Result 'OK' -Found $Good) }
    $result = 'MISSING'
    if ($Unsure) { $result = 'NOT CHECKED' }
    return (New-ChapterTwoLine -Id $Id -Text $script:JoinTexts[$Id] -Result $result -Found ($wrong -join '; ') -Do $Do)
}

# The line for a part that could not be read, of the server or of the cluster; nothing when all of these parts were read.
function Get-JoinUnread {
    param($Join, [string]$Id, [string[]]$Parts)
    foreach ($part in $Parts) {
        $why = "$($Join.Problems[$part])$($Join.Cluster.Problems[$part])"
        if ($why) { return (New-JoinLine -Id $Id -Bad "it could not be read: $why" -Do 'Read it again; if it stays so, send the log.' -Unsure) }
    }
}

# An image as a line names it: the file, its size, and the start of its SHA-256. The whole of it stands in the parameters file.
function Get-JoinImageText {
    param($Image)
    if (-not $Image) { return 'an image that nobody has noted' }
    return "$($Image.file) ($(Format-Size ([double]$Image.bytes)), SHA-256 $("$($Image.sha256)".Substring(0, 12))...)"
}

# The images that both sides were installed from, as one text.
function Get-JoinImagesText {
    param($Join)
    $of = 'a node of the cluster'
    if ($Join.Notes) { $of = $Join.Notes.Of }
    $own = Get-JoinImageText -Image $Join.Notes.Server
    return "$($Join.Plan.name) was installed from $own, $of from $(Get-JoinImageText -Image $Join.Notes.Node)"
}

# What shows for certain that the server is of another version than the one that the cluster runs, as texts: the number of its Windows,
# the first three parts of the version in its own file, or the version that was chosen when it was registered.
function Get-JoinVersionOther {
    param($Join)
    $name = "$($Join.Plan.name)"
    $run = "$($Join.Cluster.System.Version)"
    if ("$($Join.Seen.Build)" -ne "$($Join.Cluster.Base.Build)") { "$name runs build $($Join.Seen.Build), the cluster build $($Join.Cluster.Base.Build)" }
    if (-not $run) { return }
    $own = "$($Join.Seen.Version)"
    if ($own -and -not "$run.".StartsWith("$own.")) { "$name says of itself that it is of version $own, and the cluster runs $run" }
    $chosen = "$($Join.Notes.Chosen)"
    if ($chosen -and $chosen -ne $run) { "version $chosen was chosen when it was registered (task 14.9), and the cluster runs $run" }
}

# Why nobody can say that both sides are of one version although the number of their Windows is the same, or ''. It is asked only when
# the version that was chosen for the server is not noted.
function Get-JoinVersionDoubt {
    param($Join)
    $system = $Join.Cluster.System
    if (-not "$($system.Initial)") { return 'the cluster does not say with which version it was formed' }
    if ("$($system.Initial)" -ne "$($system.Version)") { return "the cluster was formed with version $($system.Initial) and runs $($system.Version) now" }
    $same = $Join.Notes.Server -and $Join.Notes.Node -and "$($Join.Notes.Server.sha256)" -eq "$($Join.Notes.Node.sha256)"
    if (-not $same) { return 'nobody knows that both were installed from one image' }
    return ''
}

# N-1: the same version. Another number of Windows decides alone. Two versions can share a number: then the version counts that was
# chosen when the server was registered, for Microsoft's command raises the system to it. When it is not noted, both must be installed
# from the same file, and the cluster must still run the version that it was formed with.
function Get-JoinVersionLine {
    param($Join)
    $run = "$($Join.Cluster.System.Version)"
    $images = Get-JoinImagesText -Join $Join
    $do = 'Install the server again (step 14), from an image of the version that the cluster runs or of an older one, and choose that ' +
        'version where task 14.9 registers it: it is noted then.'
    $other = @(Get-JoinVersionOther -Join $Join)
    if ($other.Count -gt 0) { return (New-JoinLine -Id 'N-1' -Bad ($other + @($images)) -Do $do) }
    $unread = Get-JoinUnread -Join $Join -Id 'N-1' -Parts 'System', 'Notes'
    if ($unread) { return $unread }
    $build = "$($Join.Seen.Build)"
    $chosen = "both run version $run, build ${build}: it was chosen when $($Join.Plan.name) was registered"
    if ($Join.Notes.Chosen) { return (New-JoinLine -Id 'N-1' -Good $chosen) }
    $unread = Get-JoinUnread -Join $Join -Id 'N-1' -Parts 'Node'
    if ($unread) { return $unread }
    $both = "both run build $build"
    $doubt = Get-JoinVersionDoubt -Join $Join
    if ($doubt) { return (New-JoinLine -Id 'N-1' -Bad "$both; $images; $doubt" -Do $do -Unsure) }
    return (New-JoinLine -Id 'N-1' -Good "$both; ${images}: one file; the cluster still runs version $run")
}

# N-2: it is in no cluster and no domain, and no old cluster needs it any more.
function Get-JoinFreeLine {
    param($Join)
    $bad = @(Get-NewDrivesRefusals -Read $Join.Marks)
    if ($bad.Count -gt 0) { return (New-JoinLine -Id 'N-2' -Bad $bad -Do 'A server joins with a fresh system: step 14 installs it again.') }
    $unread = Get-JoinUnread -Join $Join -Id 'N-2' -Parts 'Old'
    if ($unread) { return $unread }
    $do = 'It joins once step 14 has installed it and cleared its drives.'
    $good = "it is in no cluster and in no domain, no old cluster has it, and its service tag $($Join.Plan.serviceTag) is none of the nodes'"
    return (New-JoinLine -Id 'N-2' -Bad "$($Join.Old.Why)" -Good $good -Do $do -Unsure:(-not $Join.Old.Sure))
}

# The drives of the server as one text, in the form of task 16.1: "2 x SSD 373 GB; 6 x HDD 1118 GB".
function Get-JoinDrivesText {
    param([object[]]$Drives)
    $kinds = @($Drives | Where-Object { $_ } | Group-Object { "$($_.Kind)" } | Sort-Object Name | ForEach-Object { "$($_.Count) x $($_.Name)" })
    if ($kinds.Count -eq 0) { return 'no data drive' }
    return ($kinds -join '; ')
}

# N-3: as many drives of each kind and size as the node gives the pool, every one healthy and empty.
function Get-JoinDrivesLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-3' -Parts 'Storage'
    if ($unread) { return $unread }
    $drives = @($Join.Seen.Drives)
    $own = Get-JoinDrivesText -Drives $drives
    $want = @($Join.Cluster.Storage.Drives[$Join.On]) -join '; '
    $bad = @()
    if ($own -ne $want) { $bad += "it has $own, and $($Join.On) gives the pool $want" }
    $sick = @($drives | Where-Object { "$($_.Health)" -ne 'Healthy' }).Count
    $full = @($drives | Where-Object { -not $_.CanPool }).Count
    if ($sick -gt 0) { $bad += "$sick of its $($drives.Count) drives are not healthy" }
    if ($full -gt 0) { $bad += "$full of its $($drives.Count) drives are not empty" }
    $do = 'Azure Local wants the same drives in every node. Drives that are not empty are cleared by task 14.7.'
    return (New-JoinLine -Id 'N-3' -Bad $bad -Good "it has $own, as $($Join.On) gives the pool; all of them are healthy and empty" -Do $do)
}

# The port of that name among the ports of a computer, or nothing.
function Get-JoinPort {
    param($Ports, [string]$Name)
    return @($Ports | Where-Object { $_ -and "$($_.Name)" -eq $Name })[0]
}

# What is wrong with one port of the server that the networks of the cluster name, or ''.
function Get-JoinPortWhy {
    param($Join, [string]$Name)
    $own = Get-JoinPort -Ports $Join.Seen.Ports -Name $Name
    $there = Get-JoinPort -Ports $Join.Node.Ports -Name $Name
    if (-not $own) { return "it has no port of the name $Name" }
    if (-not $own.Up) { return "its port $Name has no link" }
    if (-not $there.Up) { return "the port $Name of $($Join.On) has no link, so its speed is not known" }
    if ([long]$own.Speed -eq [long]$there.Speed) { return '' }
    return "its port $Name runs at $(Get-FormPortSpeed -Port $own), that of $($Join.On) at $(Get-FormPortSpeed -Port $there)"
}

# N-4: every port that a network of the cluster names is there under that name, with a link, and as fast as on the node.
function Get-JoinPortsLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-4' -Parts 'Network', 'Node'
    if ($unread) { return $unread }
    $names = @($Join.Cluster.Network.Intents | ForEach-Object { $_.Ports } | Where-Object { $_ } | Select-Object -Unique)
    $none = @{ Bad = 'the networks of the cluster name no port'; Do = 'Read them on the node (Get-NetIntent).' }
    if ($names.Count -eq 0) { return (New-JoinLine -Id 'N-4' @none -Unsure) }
    $bad = @($names | ForEach-Object { Get-JoinPortWhy -Join $Join -Name "$_" })
    $good = @($names | ForEach-Object { "$_ $(Get-FormPortSpeed -Port (Get-JoinPort -Ports $Join.Seen.Ports -Name "$_"))" }) -join ', '
    $do = 'The networks of the cluster go by the names of the ports: rename a port on the server (Rename-NetAdapter), or cable it as on the node.'
    return (New-JoinLine -Id 'N-4' -Bad $bad -Good "$good, as on $($Join.On)" -Do $do)
}

# What a storage port of the server carries that it must not carry before the join, or ''.
function Get-JoinStorageWhy {
    param($Join, [string]$Name)
    $port = Get-JoinPort -Ports $Join.Seen.Ports -Name $Name
    if (-not $port) { return "it has no port of the name $Name" }
    $has = @()
    if (-not $port.Up) { $has += 'has no link' }
    if (@($port.Addresses).Count -gt 0) { $has += "holds the address $(@($port.Addresses) -join ', ')" }
    if ([int]$port.Vlan -gt 0) { $has += "carries the VLAN $($port.Vlan)" }
    if ($port.Route) { $has += 'carries the default route' }
    if ($has.Count -eq 0) { return '' }
    return "its storage port $Name $($has -join ' and ')"
}

# N-5: the ports that carry storage alone. The join gives them their VLAN and their address.
function Get-JoinStorageLine {
    param($Join)
    $unread = Get-JoinUnread -Join $Join -Id 'N-5' -Parts 'Network'
    if ($unread) { return $unread }
    $storage = @($Join.Cluster.Network.Intents | Where-Object { $_.Storage })
    $none = 'the cluster has no storage network yet: task 16.4 names its ports, and this is read again after it'
    if ($storage.Count -eq 0) { return (New-JoinLine -Id 'N-5' -Good $none) }
    $own = @($storage | Where-Object { @($_.Kinds).Count -eq 1 } | ForEach-Object { $_.Ports } | Where-Object { $_ })
    if ($own.Count -eq 0) { return (New-JoinLine -Id 'N-5' -Good 'storage has no ports of its own in this cluster') }
    $bad = @($own | ForEach-Object { Get-JoinStorageWhy -Join $Join -Name "$_" })
    $do = 'The join sets these ports itself: take the address, the VLAN or the gateway off them on the server.'
    return (New-JoinLine -Id 'N-5' -Bad $bad -Good "$($own -join ', '): up, with no address, no VLAN and no default route" -Do $do)
}
