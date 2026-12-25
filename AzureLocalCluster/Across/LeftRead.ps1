# What an earlier run of step 16 began and did not end (Across/Left.ps1 says it, and holds what each field means): read now, from
# both clusters. Nobody guesses here: a computer that could not be asked, a cluster that has a role for the VM and shows it on no
# node, and a planned VM each leave open where the VM is. Such a VM is not offered, and nobody is asked whether its move is settled.

# Why it is not known whether the VM of such a move is somewhere else too, as sentences: it may be there, and run there.
function Get-AcrossLeftBlind {
    param($Now)
    $too = ' too'
    if (@(Get-MovePlaces -Where $Now.Where).Count -eq 0) { $too = '' }
    foreach ($name in @($Now.Where.Unread | Where-Object { $_ })) { "$name could not be asked whether it is there$too" }
    Get-AcrossUnaskedSaid -Unasked $Now.Where.Unasked
    Get-AcrossHeldSaid -Held $Now.Where.Held
}

# The node of an entry, by the name that its own cluster gives it ($Own), when its files can be looked at now, or $null: a node that
# is down or did not answer, or whose file port is closed, is not waited for. A server of that name in the other cluster is another
# one, also when this cluster lists it no more: what lies there under the same path is not what the entry means.
function Get-AcrossLeftNode {
    param($Now, $Cluster, [string]$Own)
    $node = @($Cluster.Nodes | Where-Object { $_ -and (Get-AcrossOwn -Node $_) -eq $Own })[0]
    $mute = @($Now.Where.Unread) + @($Now.Where.Unasked | ForEach-Object { "$($_.Name)" })
    if (-not $node -or "$($node.State)" -eq 'Down' -or $mute -contains "$($node.Name)") { return $null }
    if ("$($node.State)" -eq 'Up' -and -not $node.Port445) { return $null }
    return $node
}

# Why the server that the VM of an entry came from is no running node of its cluster ($From) now, as the end of a sentence, or '': its files
# are not looked at through it then, and nobody is sent to it for them. Its name can lead to the same machine as a node of the other
# cluster, and a path there is another file, maybe the disk that the VM runs on.
function Get-AcrossLeftLost {
    param($Entry, $From)
    $node = @($From.Nodes | Where-Object { $_ -and (Get-AcrossOwn -Node $_) -eq "$($Entry.fromNode)" })[0]
    if ("$($node.Now)") { return "that server is $($node.Now) by now" }
    if (-not $node -or $node.Gone) { return "$($From.Name) lists that server no more" }
    if ("$($node.State)" -eq 'Down') { return "$($From.Name) shows that server as down" }
    return ''
}

# Asks that server itself whose node it is, when its cluster shows it as up: what the cluster said of it can be hours old. When it is a node
# of another one, or does not say, it is lost all the same, and what was seen through its name counts as not looked at: neither that the
# old files are there, nor that they are gone.
function Set-AcrossLeftDoubt {
    param($Now, $From)
    $node = @($From.Nodes | Where-Object { $_ -and (Get-AcrossOwn -Node $_) -eq "$($Now.Entry.fromNode)" })[0]
    $doubt = Get-AcrossNodeDoubt -Fqdn "$($node.Fqdn)" -Of "$($From.Name)"
    if (-not $doubt) { return }
    $Now.Lost = "that server $doubt"
    $Now.Old = @(Get-AcrossLeftOld -Now $Now -From $null)
}

# The folder that the copy of an entry was to fill, as it is now: @{ Of; Say } ($Now as Read-AcrossLeftOne builds it; $Cluster: the
# one that was to take the VM; $To: its node, when its files can be looked at). Of: none (nothing is in it), own, other or
# unknown (Get-AcrossFolderOwner), copy, kept or foreign (no VM of that cluster has anything there: Get-AcrossLeftSorted), or unread.
function Get-AcrossLeftFolder {
    param($Now, $Cluster, $To)
    $folder = "$($Now.Entry.toFolder)".TrimEnd('\')
    $id = "$($Now.Entry.id)"
    $look = @{ State = 'unread'; Files = @() }
    if ($To) { $look = Get-NodeFolderFiles -Fqdn "$($To.Fqdn)" -Path $folder -Max $script:AcrossFolderMax }
    if (@('none', 'empty') -contains "$($look.State)") { return @{ Of = 'none'; Say = '' } }
    $in = @($Cluster.Nodes | Where-Object { @($Now.Where.Nodes) -contains "$($_.Name)" }).Count -gt 0
    if ("$($look.State)" -ne 'files' -and -not $in) { return @{ Of = 'unread'; Say = '' } }
    $owner = Get-AcrossFolderOwner -Cluster $Cluster -Where $Now.Where -Folder $folder -Id $id
    if ($owner.Of -eq 'own') { return $owner }
    if ("$($look.State)" -ne 'files') { return @{ Of = 'unread'; Say = '' } }
    if ($owner.Of -ne 'nobody') { return $owner }
    return (Get-AcrossLeftSorted -Now $Now -Cluster $Cluster -Files @($look.Files))
}

# The files in that folder, which no VM uses, as Of and Say of it: copy (a part of the copy is there; Say names what else is), kept
# (old disk files that a later move left there on purpose), foreign (none of them is of the copy: Say names them), or unknown (what
# the copy brings is not known, or the files have no names). The check of the VM sorts them alike (Get-AcrossFolderHint).
function Get-AcrossLeftSorted {
    param($Now, $Cluster, [string[]]$Files)
    $entry = $Now.Entry
    $disks = @(Get-AcrossLeftDisks -Now $Now)
    $kept = @(Get-AcrossKeptNames -Cluster $Cluster -Id "$($entry.id)" -Folder "$($entry.toFolder)".TrimEnd('\') -After "$($entry.startedAt)")
    $sort = Split-AcrossFolder -Files $Files -Kept $kept -Disks $disks -Id "$($entry.id)"
    if ($sort.Copy.Count -gt 0) { return @{ Of = 'copy'; Say = (Get-FirewallFew -Items (@($sort.Other) + @($sort.Kept))) } }
    if ($sort.Kept.Count -gt 0) { return @{ Of = 'kept'; Say = (Get-FirewallFew -Items $sort.Other) } }
    if ($sort.Other.Count -eq 0) { return @{ Of = 'unknown'; Say = 'their names could not be read' } }
    $names = Get-FirewallFew -Items $sort.Other
    if ($disks.Count -eq 0) { return @{ Of = 'unknown'; Say = "how the disks of the VM are named is not known: $names" } }
    return @{ Of = 'foreign'; Say = $names }
}

# The names of the disk files that the copy of an entry brings to its folder: from the entry, or, for an entry of version 2.7.0, which
# does not hold them, from the VM itself where it is now. None when nobody can say.
function Get-AcrossLeftDisks {
    param($Now)
    $paths = @($Now.Entry.disks | Where-Object { $_ })
    if ($paths.Count -eq 0 -and $Now.Vm) {
        try { $paths = @(Get-MoveDiskFiles -Vm $Now.Vm -Fqdn "$($Now.Node.Fqdn)" | ForEach-Object { "$($_.Path)" }) } catch { $paths = @() }
    }
    foreach ($path in $paths) { ("$path" -split '\\')[-1] }
}

# The VM of an entry on the one computer where it was found ('' = this server), or $null. One that does not answer any more a
# moment later counts as not asked: where the VM is, is not known then.
function Read-AcrossLeftVm {
    param($Now, [string]$Place, [string]$Fqdn)
    $vm = $null
    try { $vm = Get-MoveVM -Id "$($Now.Entry.id)" -Fqdn $Fqdn } catch { $null = $_ }
    if ($vm) { return $vm }
    $Now.Where.Here = $false
    $Now.Where.Nodes = @()
    $Now.Where.Unread = @($Now.Where.Unread | Where-Object { $_ }) + @($Place)
    return $null
}

# Where the VM of an entry is now, and whether that is all: At, Node, Vm, Known and Clear of $Now ($From, $To: the clusters). A VM that is on
# no computer, while the server that it came from is another one by now, may be lost with the system of that server: nobody is asked then.
function Set-AcrossLeftPlace {
    param($Now, $From, $To)
    $Now.At = 'unclear'
    $places = @(Get-MovePlaces -Where $Now.Where)
    if ($places.Count -eq 1) {
        $Now.Node = @(@($From.Nodes) + @($To.Nodes) | Where-Object { $_ -and "$($_.Name)" -eq "$($places[0])" })[0]
        $Now.Vm = Read-AcrossLeftVm -Now $Now -Place "$($places[0])" -Fqdn "$($Now.Node.Fqdn)"
        if (-not $Now.Vm) { $Now.Node = $null }
    }
    if ($Now.Vm) {
        $Now.At = 'here'
        if ($Now.Node) { $Now.At = 'source' }
        if ($Now.Node -and @($To.Nodes | ForEach-Object { "$($_.Name)" }) -contains "$($Now.Node.Name)") { $Now.At = 'destination' }
    }
    $other = @($From.Nodes | Where-Object { $_ -and "$($_.Now)" -and (Get-AcrossOwn -Node $_) -eq "$($Now.Entry.fromNode)" }).Count -gt 0
    $Now.Known = ($places.Count -lt 2 -and @(Get-AcrossLeftBlind -Now $Now).Count -eq 0 -and @($Now.Where.Planned | Where-Object { $_ }).Count -eq 0)
    if ($places.Count -eq 0 -and $other) { $Now.Known = $false }
    $Now.Clear = ($Now.Known -and $null -ne $Now.Vm)
}

# What both clusters show now of one entry that a run left open (Get-MovesCutOff). The states of the nodes are read anew with the first
# question (Find-AcrossVm). Its two ends (Twins, Lost) are judged when all such entries are read: Read-AcrossLeft.
function Read-AcrossLeftOne {
    param($Scan, $Open)
    $entry = $Open.Entry
    $now = @{ Entry = $entry; Later = [bool]$Open.Later; Closed = $false; At = 'other'; Known = $false; Clear = $false; Where = $null; Node = $null
        Vm = $null; Files = @{ Of = 'none'; Say = '' }; Old = @(); OldUse = $null; Set = ''; Twins = $null; Lost = '' }
    $from, $to = Get-AcrossSidesOf -Scan $Scan -Entry $entry
    if (-not $from -or -not $to) { return $now }
    $now.Where = Find-AcrossVm -Scan $Scan -Id "$($entry.id)"
    $now.Where.Held = @(Get-AcrossHeld -Scan $Scan -Id "$($entry.id)" -Where $now.Where)
    Set-AcrossLeftPlace -Now $now -From $from -To $to
    $now.Files = Get-AcrossLeftFolder -Now $now -Cluster $to -To (Get-AcrossLeftNode -Now $now -Cluster $to -Own "$($entry.toNode)")
    $now.Old = @(Get-AcrossLeftOld -Now $now -From (Get-AcrossLeftNode -Now $now -Cluster $from -Own "$($entry.fromNode)"))
    $there = @($now.Old | Where-Object { $_ -and $_.State -eq 'there' } | ForEach-Object { "$($_.Path)" })
    if ($there.Count -gt 0) { $now.OldUse = Read-AcrossUsers -Cluster $from -Where $now.Where -Places $there }
    $now.Set = Get-AcrossLeftNotSet -Scan $Scan -Now $now
    return $now
}

# The two clusters of an entry as this run read them: the one that the VM was to leave, and the one that was to take it; $null for one that
# this run does not read.
function Get-AcrossSidesOf {
    param($Scan, $Entry)
    $side = @{ "$($Scan.From.Name)" = $Scan.From; "$($Scan.To.Name)" = $Scan.To }
    return $side["$($Entry.fromCluster)"], $side["$($Entry.toCluster)"]
}

# Every move that an earlier run of this step began and did not end, each as both clusters show it now. A record that is
# there and cannot be read may hold such a move: Doubt keeps why, and it is said with these moves. The two ends are judged once all are read:
# a server can go over to the other cluster while a later one is read, and nobody may be sent to it for old files then.
function Read-AcrossLeft {
    param($Scan)
    $record = Read-AcrossRecord
    $Scan.Doubt = "$($record.Doubt)"
    $left = @(Get-MovesCutOff -Moves @($record.Moves) | ForEach-Object { Read-AcrossLeftOne -Scan $Scan -Open $_ })
    foreach ($now in @($left | Where-Object { $_.At -ne 'other' })) {
        $from, $to = Get-AcrossSidesOf -Scan $Scan -Entry $now.Entry
        $now.Twins = Get-AcrossTwins -From $from -To $to -Entry $now.Entry
        $now.Lost = Get-AcrossLeftLost -Entry $now.Entry -From $from
        if (-not $now.Lost) { Set-AcrossLeftDoubt -Now $now -From $from }
    }
    return $left
}
