# The last question of the guard (Guard/Guard.ps1): does an old cluster still need this server? The old clusters are the ones that
# step 11 has a record of, the one in the list of step 17, and, once the new cluster is formed, the one that the parameters name.
# The node that step 11 holds paused was emptied for this work, and is taken while the new cluster is not formed. Every other node
# needs a release of step 17, and so does a server that could be such a node because the old cluster, or the tag of a node, cannot
# be read. A release alone is not enough either: it can be days old, so every other old node, and the server itself, is read again.
# An old cluster that is gone needs no server any more: it was closed as taken down (by task 17.9, or by a person in the catch-up), or
# every server of it in the list of step 17 is cleared or runs the new cluster. Everything here reads; one time is written: when a
# released server was last read without a VM.

# For how many hours the last read of a released server without a VM holds, when it does not answer any more.
$script:GuardReadHours = 24

# What an error says, as one short line: the cause itself, without the words of PowerShell around it.
function Get-GuardProblem {
    param($Problem)
    return (("$($Problem.Exception.GetBaseException().Message)" -split "`r?`n")[0]).Trim().TrimEnd('.')
}

# True when the list of step 17 says of its cluster that it is taken down ($Section: its section cluster), and task 17.3 has not read that
# cluster again since: a cluster that answers is not gone, whoever said so before.
function Test-GuardListEnded {
    param($Section)
    $ended = ConvertTo-DrainTime $Section.takenDownAt
    return [bool]($ended -and [string]::CompareOrdinal($ended, (ConvertTo-DrainTime $Section.readAt)) -ge 0)
}

# True when the list of step 17 is that of this cluster, and every server in it is no old server any more: its release says cleared, or it
# is a node of the new cluster ($NewTags: their service tags, read now). One server whose tag is not known is enough for false.
function Test-GuardAllCleared {
    param([string]$Cluster, [string[]]$NewTags)
    $list = Read-GuardFile -Kind 'takedown'
    $nodes = @($list['nodes'] | Where-Object { $_ })
    if ("$($list['cluster'].name)" -ne $Cluster -or $nodes.Count -eq 0) { return $false }
    foreach ($node in $nodes) {
        $tag = "$($node.tag)"
        if (-not $tag) { return $false }
        if ($NewTags -contains $tag) { continue }
        if ("$((Get-GuardRelease -Tag $tag).State)" -ne 'cleared') { return $false }
    }
    return $true
}

# What the list of step 17 says of the old cluster that it names: @{ Name; Ended; Cleared; Proven }, Name '' without a list. Ended: it is
# noted as taken down. Cleared: every server of it is cleared, or runs the new cluster. Proven: the servers show that it is gone (they are
# cleared, or task 17.9 noted the end when they were). Without that proof a person said it, and a note that names the cluster as the
# old one again after that (task 7.6, the catch-up) counts.
function Get-GuardListed {
    param([string[]]$NewTags)
    $section = (Read-GuardFile -Kind 'takedown')['cluster']
    $name = "$($section.name)"
    if (-not $name) { return @{ Name = ''; Ended = $false; Cleared = $false; Proven = $false } }
    $ended = Test-GuardListEnded -Section $section
    $cleared = Test-GuardAllCleared -Cluster $name -NewTags $NewTags
    return @{ Name = $name; Ended = $ended; Cleared = $cleared; Proven = ($cleared -or ($ended -and "$($section.takenDownBy)" -eq 'task 17.9')) }
}

# The old clusters: @{ Name; Paused; Gone }. Paused: the names of the nodes that step 11 holds paused there; none when it gave the node
# back, and that cluster then carries VMs on all of them. A record that was set aside carries the name of its cluster before a slash.
# $Formed: the new cluster is formed. The cluster that the parameters name as the old one counts from then on, also without a record of
# step 11: a server of it was emptied by hand then. Gone: what to do when that cluster does not exist any more. A cluster that was taken
# down is not among them. $NewTags: the service tags of the nodes of the new cluster, when the caller has read them.
function Get-GuardOldClusters {
    param([switch]$Formed, [string[]]$NewTags = @())
    $doubt = Get-ChapterTwoDrainFileDoubt
    if ($doubt) { throw $doubt }
    $all = [ordered]@{}
    $say = 'say so in the catch-up (letter C on the first page)'
    $gone = "move its record aside ($(Get-ChapterTwoDrainRecordPath))"
    if ($Formed) { $gone = $say }
    $list = Get-GuardListed -NewTags $NewTags
    if ($list.Name -and -not $list.Ended -and -not $list.Cleared) { $all[$list.Name] = @{ Name = $list.Name; Paused = @(); Gone = $gone } }
    foreach ($record in @((Read-ChapterTwoDrainRecords).Values | Where-Object { -not "$($_.TakenDownAt)" })) {
        $name = ("$($record.Cluster)" -split '/')[0]
        if ($name -eq $list.Name -and $list.Cleared) { continue }
        if (-not $all.Contains($name)) { $all[$name] = @{ Name = $name; Paused = @(); Gone = $gone } }
        if (Test-DrainRecordOpen -Record $record) { $all[$name].Paused += "$($record.Node)" }
    }
    $file = Read-ChapterTwoParameters
    $noted = "$($file.oldCluster.name)"
    $over = ($noted -eq $list.Name -and $list.Proven)
    if (-not $Formed -or -not $noted -or $over -or $all.Contains($noted) -or $noted -eq "$($file.cluster.name)") { return @($all.Values) }
    return @($all.Values) + @(@{ Name = $noted; Paused = @(); Gone = $say })
}

# The first part of the name under which the server with that service tag was reached when step 12 or 13 read it, or ''.
function Get-GuardNameToday {
    param([string]$Tag)
    $file = Read-ChapterTwoParameters
    $number = (Get-ChapterTwoTagNumbers -Servers @($file.servers))[$Tag]
    if (-not $number) { return '' }
    return ("$($file.prepare.namesToday.$number)" -split '\.')[0]
}

# The service tag of the server that was reached under this name when step 12 or 13 read it, or ''.
function Get-GuardTagOfName {
    param([string]$Name)
    $tags = @((Read-ChapterTwoParameters).servers | ForEach-Object { "$($_.serviceTag)" } | Where-Object { $_ })
    return "$(@($tags | Where-Object { (Get-GuardNameToday -Tag $_) -eq $Name })[0])"
}

# The nodes of an old cluster, each @{ Name; Tag }: from the list of step 17, which was written while the cluster still answered, or else
# from the cluster itself, read now through a node that answers. Throws when neither says them. Tag is '' when the cluster does
# not name it and step 12 or 13 has not noted it.
function Get-GuardOldNodes {
    param([string]$Cluster)
    $list = Read-GuardFile -Kind 'takedown'
    if ("$($list['cluster'].name)" -eq $Cluster) {
        return @($list['nodes'] | Where-Object { $_ } | ForEach-Object { @{ Name = "$($_.name)"; Tag = "$($_.tag)" } })
    }
    $place = "$(@(Get-ChapterTwoClusterNames | Where-Object { "$($_.Name)" -eq $Cluster })[0].Place)"
    if (-not $place) { throw 'the directory holds no account of that name' }
    $known = @((Read-ChapterTwoParameters).prepare.namesToday.PSObject.Properties | Where-Object { $_ -and "$($_.Value)" } | ForEach-Object { "$($_.Value)" })
    $door = Find-ChapterTwoClusterNode -Cluster $Cluster -Guesses (@($known) + @(Get-ChapterTwoClusterNodeGuesses -Place $place))
    if (-not $door) { throw 'none of its nodes answers' }
    $nodes = @((Get-ChapterTwoClusterBase -Node $door).Nodes | ForEach-Object { @{ Name = "$($_.Name)"; Tag = "$($_.Serial)" } })
    foreach ($node in @($nodes | Where-Object { -not $_.Tag })) { $node.Tag = Get-GuardTagOfName -Name $node.Name }
    return $nodes
}

# How a server of an old cluster gets free, in words: by the release of step 17, or, in a version whose task 17.6 is a dry run, once that cluster
# is gone. $Unread: the cluster could not be read, so it may be gone already.
function Get-GuardFreeDo {
    param($Old, [switch]$Unread)
    if (-not (Test-ChapterTwoTaskReal -Id '17.6')) {
        return "This version releases no server of an old cluster that still stands (task 17.6 is a dry run). Once it is gone for good, $($Old.Gone)"
    }
    $do = 'Step 17 releases it once every VM has left the old cluster'
    if ($Unread) { $do = "$do. If that cluster is gone for good, $($Old.Gone)" }
    return $do
}

# Why a server without a release is refused for one old cluster, or ''. $Ask.Doubt is set when the reason is that nobody can say it.
function Get-GuardNodeStop {
    param($Ask, $Old)
    $name = Get-GuardNameToday -Tag $Ask.Tag
    $free = @($Old.Paused | Where-Object { -not $Ask.Formed })
    if ($name -and $free -contains $name) { return '' }
    $do = Get-GuardFreeDo -Old $Old
    try { $nodes = @(Get-GuardOldNodes -Cluster $Old.Name) }
    catch {
        $Ask.Doubt = $true
        $why = "which could not be read now ($(Get-GuardProblem -Problem $_))"
        return "$($Ask.Who) may be a node of the old cluster $($Old.Name), $why. $(Get-GuardFreeDo -Old $Old -Unread)"
    }
    foreach ($node in $nodes) {
        if ($free -contains $node.Name) { continue }
        if ($node.Tag -and $node.Tag -eq $Ask.Tag) { return "$($Ask.Who) is the node $($node.Name) of the old cluster $($Old.Name), and has no release. $do" }
        if ($node.Tag -or ($name -and $name -ne $node.Name)) { continue }
        $Ask.Doubt = $true
        return "$($Ask.Who) may be the node $($node.Name) of the old cluster $($Old.Name), which does not name the service tag of that node. $do"
    }
    return ''
}

# Why another node of the old cluster holds a released server back, or '': it was not read now without a VM.
function Get-GuardOtherStop {
    param($Node)
    try { $facts = Get-ChapterTwoServerFacts -Server $Node.Name }
    catch { return "could not be read now ($(Get-GuardProblem -Problem $_)), and it is not cleared" }
    if ("$($facts.Tag)" -ne $Node.Tag) { return "could not be read now: its name reaches the server with the service tag $($facts.Tag)" }
    if ([int]$facts.VMs -gt 0) { return "has $($facts.VMs) VM(s) now" }
    return ''
}

# How the last read of a released server without a VM stands: '' when it is not older than GuardReadHours, else its age in words.
function Get-GuardReadAge {
    param([string]$ReadAt)
    $when = [DateTime]::MinValue
    $style = [System.Globalization.DateTimeStyles]'AssumeUniversal, AdjustToUniversal'
    if (-not [DateTime]::TryParse($ReadAt, [System.Globalization.CultureInfo]::InvariantCulture, $style, [ref]$when)) { return 'nobody noted when' }
    $hours = ([DateTime]::UtcNow - $when).TotalHours
    if ($hours -gt -0.1 -and $hours -lt [double]$script:GuardReadHours) { return '' }
    $said = "$([int][math]::Floor($hours)) hours ago"
    if ($hours -lt 0) { $said = 'a time that has not come yet: a clock is wrong' }
    return "$($when.ToString('yyyy-MM-dd HH:mm')) UTC, $said"
}

# Why a server is refused although step 17 released it, or ''. Every other old node counts as empty only when it was read now without a
# VM, when its own release says that it is cleared, or when it is a node of the new cluster by now. The server itself is read by its old
# name when the caller has not read it; when it is a node of another cluster than the released one by now, the release does not count.
function Get-GuardReleaseStop {
    param($Ask)
    $list = Read-GuardFile -Kind 'takedown'
    foreach ($node in @(Get-GuardOldNodes -Cluster "$($list['cluster'].name)")) {
        if ($node.Tag -eq $Ask.Tag -or $Ask.NewTags -contains $node.Tag) { continue }
        if ((Get-GuardRelease -Tag $node.Tag).State -eq 'cleared') { continue }
        $why = Get-GuardOtherStop -Node $node
        if ($why) { return "step 17 released $($Ask.Who), but the old node $($node.Name) $why. No old server is erased while another one may carry a VM" }
    }
    $facts = $Ask.Facts
    if (-not $facts) { try { $facts = Get-ChapterTwoServerFacts -Server $Ask.Release.Name } catch { $facts = $null } }
    if ("$($facts.Tag)" -eq $Ask.Tag) {
        if ([int]$facts.VMs -gt 0) { return "$($Ask.Who) has $($facts.VMs) VM(s) now. They are moved or removed first" }
        $of = Get-ChapterTwoClusterOf -Server "$($facts.Name)"
        if ($of -and $of -ne "$($list['cluster'].name)") { return "$($Ask.Who) was released, and is a node of the cluster $of by now, which runs" }
        Set-GuardRelease -Tag $Ask.Tag -Read
        return ''
    }
    if ($Ask.Release.State -eq 'install begun') { return '' }
    $age = Get-GuardReadAge -ReadAt $Ask.Release.ReadAt
    if (-not $age) { return '' }
    return "$($Ask.Who) does not answer, and was last read without a VM too long ago ($age). Switch it on, so that it can be read"
}

# Why a server is refused that the files name for no old cluster, or '': it answers under the name that step 12 or 13 noted for it, and
# says itself that it is a node of a cluster that runs. The cluster of the plan was judged by the first rule; the node that step 11
# holds paused is taken while the new cluster is not formed ($Olds: the old clusters).
function Get-GuardSelfStop {
    param($Ask, [object[]]$Olds)
    $name = Get-GuardNameToday -Tag $Ask.Tag
    if (-not $name) { return '' }
    $of = Get-ChapterTwoClusterOf -Server $name
    if (-not $of -or $of -eq "$((Get-FormPlace).Cluster)") { return '' }
    $held = @($Olds | Where-Object { $_.Name -eq $of -and $_.Paused -contains $name })
    if ($held.Count -gt 0 -and -not $Ask.Formed) { return '' }
    return "$($Ask.Who) answers as $name, a node of the cluster $of, which runs. Step 11 takes a server out of a cluster, and step 17 takes an old cluster down"
}

# Rule 3: the old clusters. The release stays in $Ask for the caller. The release of a cluster that a person closed as taken down is worth
# nothing any more: the server is judged as one that was never released, so that a server of it that still runs is noticed.
function Get-GuardOldStop {
    param($Ask)
    $release = Get-GuardRelease -Tag $Ask.Tag
    if ($release -and $release.State -eq 'cleared') { return '' }
    if ($release -and -not (Get-GuardListed -NewTags $Ask.NewTags).Ended) {
        $Ask.Release = $release
        return (Get-GuardReleaseStop -Ask $Ask)
    }
    $olds = @(Get-GuardOldClusters -Formed:([bool]$Ask.Formed) -NewTags $Ask.NewTags)
    foreach ($old in $olds) {
        $stop = Get-GuardNodeStop -Ask $Ask -Old $old
        if ($stop) { return $stop }
    }
    return (Get-GuardSelfStop -Ask $Ask -Olds $olds)
}
