# Task CU.3: the old cluster. It asks which one it is, or takes the answer that there is none any more, and reads every one of its
# servers and every VM on them, also on a server that its cluster shows as paused. Azure Local's own VMs are not counted: nobody
# moves them. A server that is down is explained when step 11 took it out, or when it is a server of the new cluster by now. What
# could not be read is said, and never counts as empty. Everything here reads.

$script:CatchUpOldTexts = @{ 'K-1' = 'Every server of the old cluster is up, or its absence is explained'
    'K-2' = 'Every VM of the old cluster is read' }

# One line of the catch-up with its result.
function Get-CatchUpLine {
    param([string]$Id, [string]$Text, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $Text -Result $Result -Found $Found -Do $Do)
}

# Which cluster is the old one: @{ Name; Place }, Name '' when there is none any more. The new cluster is not in the list.
function Read-CatchUpOldChoice {
    param($Ctx)
    $new = "$($Ctx.CatchUp.New.Name)"
    $asked = @{ Question = 'Which cluster is the old one, that the VMs leave?'; Ask = 'The name of the old cluster'
        First = $Ctx.CatchUp.Own.Old.Name; None = 'there is no old cluster any more' }
    $choice = Read-ClusterChoice @asked -Without @($new | Where-Object { $_ })
    if ("$($choice.Name)" -and (Get-CatchUpShort "$($choice.Name)") -eq $new) { throw "$new is the new cluster: the old one is asked here" }
    return $choice
}

# The names under which a server of an old cluster could answer, as @{ Names; Whole }: the one that the parameters note, the ones that the
# record of step 11 and the list of step 17 name, and the computers next to the name of the cluster in the directory. Whole is false
# when one of these sources could not be read: the others are asked all the same, but nobody can say then that every server was asked.
function Get-CatchUpGoneGuesses {
    param($Own, [string]$Cluster)
    $names = @(Read-DrainRecordsOf -Cluster $Cluster | ForEach-Object { "$($_.Node)" })
    if ("$($Own.Sections.oldCluster.name)" -eq $Cluster) { $names += "$($Own.Sections.oldCluster.node)" }
    if ("$($Own.Listed.Name)" -eq $Cluster) { $names += @($Own.Listed.Nodes) }
    $whole = -not "$($Own.DrainDoubt)$($Own.Listed.Doubt)"
    try {
        $place = "$(@(Get-ChapterTwoClusterNames | Where-Object { "$($_.Name)" -eq $Cluster })[0].Place)"
        if ($place) { $names += @(Get-ChapterTwoClusterNodeGuesses -Place $place) }
    }
    catch {
        $whole = $false
        Write-ChapterTwoWrapped -Status 'WARN' -Text ("The directory could not be asked for the servers of ${Cluster}: $(Get-CatchUpWhy -Problem $_). " +
            'What step 11 and step 17 noted of it stays as it is, and steps 13 and 14 go by it.')
    }
    return @{ Names = @($names | Where-Object { $_ } | Select-Object -Unique); Whole = $whole }
}

# "There is no old cluster any more" is an answer that frees its servers for the steps after it. A cluster that this wizard knows as the
# old one, and that still answers, is therefore not gone: the task says so and asks again. Own.Gone gets the clusters of which every
# server that is known was asked and none answered: only their end is noted later (CatchUp/Ends.ps1). $New: the new cluster.
function Assert-CatchUpOldGone {
    param($Own, [string]$New)
    $Own.Gone = @()
    foreach ($name in @(Get-CatchUpOldNames -Own $Own -New $New)) {
        $known = Get-CatchUpGoneGuesses -Own $Own -Cluster $name
        $door = Find-ChapterTwoClusterNode -Cluster $name -Guesses $known.Names
        if ($door) { throw "$name still answers, through its server ${door}: it is not gone. Name it here, or take it down first (step 17)" }
        if ($known.Whole) { $Own.Gone += $name }
    }
}

# What one server of the old cluster (Door) says of the whole cluster: the service tag of each server (Tags, by its name), and the
# roles of VMs that are stopped (Stopped): such a role hides its VM from Hyper-V. Why: it could not be read.
function Get-CatchUpOldInside {
    param($Cluster)
    $inside = @{ Tags = @{}; Stopped = @(); Why = ''; Door = '' }
    try {
        $names = @($Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' } | ForEach-Object { "$($_.Name)" })
        $door = Find-ChapterTwoClusterNode -Cluster "$($Cluster.Name)" -Guesses $names
        if (-not $door) { throw 'no server of it takes a remote session' }
        $inside.Door = $door
        foreach ($node in @((Get-ChapterTwoClusterBase -Node $door).Nodes)) { $inside.Tags["$($node.Name)"] = "$($node.Serial)" }
        $roles = @((Get-ChapterTwoDrainCluster -Node $door).Roles | Where-Object { "$($_.Kind)" -eq 'VirtualMachine' -and "$($_.State)" -eq 'Offline' })
        $inside.Stopped = @($roles | ForEach-Object { "$($_.Name)" })
    }
    catch { $inside.Why = Get-CatchUpWhy -Problem $_ }
    return $inside
}

# The VMs of every server of the old cluster that is not down, without Azure Local's own. A server whose VMs cannot be read stands in
# $Problems with the reason.
function Get-CatchUpOldRows {
    param($Cluster, [hashtable]$Problems)
    $rows = @()
    foreach ($node in @($Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' })) {
        try { $rows += @(Get-MoveRows -Fqdn "$($node.Fqdn)" -Side 'cluster' -Label "$($node.Name)") }
        catch { $Problems["$($node.Name)"] = Get-CatchUpWhy -Problem $_ }
    }
    return @($rows | Where-Object { -not (Test-AcrossOwnVm -Row $_) })
}

# Why a server of the old cluster is down, when this is known, or ''.
function Get-CatchUpGoneWhy {
    param($Ctx, [string]$Name, [string]$Tag)
    $new = $Ctx.CatchUp.New
    foreach ($node in @($new.Base.Nodes)) {
        if (($Tag -and "$($node.Serial)" -eq $Tag) -or "$($node.Name)" -eq $Name) { return "it is the server $($node.Name) of $($new.Name) now" }
    }
    $paused = $Ctx.CatchUp.Own.Paused
    if ($paused -and (Get-CatchUpShort "$($paused.Node)") -eq $Name) { return "step 11 took it out on $($paused.PausedAt)" }
    return ''
}

# K-1: every server is up, or it is known why it is not.
function Get-CatchUpServersLine {
    param($Ctx, $Old)
    $line = @{ Id = 'K-1'; Text = $script:CatchUpOldTexts['K-1'] }
    if ($Old.Why) {
        $do = 'Set right what the reason says, then choose C again: until then nobody knows what is left on it.'
        return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "$($Old.Name) could not be read: $($Old.Why)" -Do $do)
    }
    $said = @(); $bad = 0
    foreach ($node in @($Old.Cluster.Nodes)) {
        $state = "$("$($node.State)".ToLower())"
        $why = ''
        if ($state -eq 'down') { $why = Get-CatchUpGoneWhy -Ctx $Ctx -Name "$($node.Name)" -Tag "$($Old.Inside.Tags["$($node.Name)"])" }
        if ($state -ne 'up' -and -not $why) { $bad++ }
        if ($why) { $said += "$($node.Name) is ${state}: $why" } else { $said += "$($node.Name) is $state" }
    }
    if ($bad -eq 0) { return (Get-CatchUpLine @line -Result 'OK' -Found ($said -join '; ')) }
    $do = 'Bring it up again, or find out why it is not: a VM that has its files or its role there is not in this list.'
    return (Get-CatchUpLine @line -Result 'MISSING' -Found ($said -join '; ') -Do $do)
}

# What a list of VMs comes to, in words: how many, how many of them run, the memory of those, and their files on disk.
function Get-CatchUpSumText {
    param([object[]]$Rows)
    $all = @($Rows | Where-Object { $_ })
    $run = @($all | Where-Object { $_.running })
    $memory = Format-GB (Get-CatchUpSum -Rows $run -Key 'memNeedGB')
    return "$($all.Count) VM(s), $($run.Count) of them run with $memory of memory; $(Format-GB (Get-CatchUpSum -Rows $all -Key 'usedGB')) on disk"
}

# The sum of one figure over a list of VMs.
function Get-CatchUpSum {
    param([object[]]$Rows, [string]$Key)
    $sum = [double]0
    foreach ($row in @($Rows | Where-Object { $_ })) { $sum += [double]$row.$Key }
    return [math]::Round($sum, 1)
}

# K-2: every VM is read. A role that is stopped, and whose VM no server shows, stands here with its name.
function Get-CatchUpVmsLine {
    param($Old)
    $line = @{ Id = 'K-2'; Text = $script:CatchUpOldTexts['K-2'] }
    if ($Old.Why) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "$($Old.Name) could not be read" -Do 'Read line K-1.') }
    $said = Get-CatchUpSumText -Rows $Old.Rows
    $unread = @($Old.Problems.Keys | Sort-Object | ForEach-Object { "the VMs of $_ could not be read ($($Old.Problems[$_]))" })
    if ($Old.Inside.Why) { $unread += "whether a stopped role hides a VM could not be read ($($Old.Inside.Why))" }
    $again = 'Set right what the reason says, then choose C again.'
    if ($unread.Count -gt 0) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "${said}; $($unread -join '; ')" -Do $again) }
    if (@($Old.Hidden).Count -eq 0) { return (Get-CatchUpLine @line -Result 'OK' -Found $said) }
    $found = "${said}; and $(@($Old.Hidden).Count) role(s) of a VM are stopped, and no server shows the VM: $(@($Old.Hidden) -join ', ')"
    $do = "Start each of these roles on $($Old.Name), so that its VM shows again, then choose C again. A VM that nobody sees is not moved."
    return (Get-CatchUpLine @line -Result 'MISSING' -Found $found -Do $do)
}

# The old cluster, read: @{ None; Name; Sure; Why; Cluster; Rows; Problems; Inside; Hidden }. None: there is no old cluster any more. Why:
# it could not be read at all. Sure: a cluster of that name exists: the directory lists it, or it answered.
function Get-CatchUpOld {
    param($Choice)
    $old = @{ None = (-not "$($Choice.Name)"); Name = (Get-CatchUpShort "$($Choice.Name)"); Why = ''; Cluster = $null; Rows = @()
        Sure = [bool]"$($Choice.Place)"; Problems = @{}; Inside = @{ Tags = @{}; Stopped = @(); Why = ''; Door = '' }; Hidden = @() }
    if ($old.None) { return $old }
    try { $old.Cluster = Get-AcrossCluster -Name "$($Choice.Name)" -Place "$($Choice.Place)" }
    catch { $old.Why = Get-CatchUpWhy -Problem $_; return $old }
    $old.Name = "$($old.Cluster.Name)"
    $old.Sure = $true
    $old.Rows = @(Get-CatchUpOldRows -Cluster $old.Cluster -Problems $old.Problems)
    $old.Inside = Get-CatchUpOldInside -Cluster $old.Cluster
    $names = @($old.Rows | ForEach-Object { "$($_.name)" })
    $old.Hidden = @($old.Inside.Stopped | Where-Object { $names -notcontains $_ })
    return $old
}

# The servers of the old cluster as a table: the state of each, its Windows, its service tag, and its VMs.
function Get-CatchUpOldTable {
    param($Old)
    foreach ($node in @($Old.Cluster.Nodes)) {
        $name = "$($node.Name)"
        $rows = @($Old.Rows | Where-Object { "$($_.computer)" -eq $name })
        $vms = "$($rows.Count), $(Format-GB (Get-CatchUpSum -Rows @($rows | Where-Object { $_.running }) -Key 'memNeedGB')) of memory"
        if ("$($node.State)" -eq 'Down' -or $Old.Problems[$name]) { $vms = 'not read' }
        [pscustomobject][ordered]@{ Server = $name; State = "$($node.State)"; Windows = "$($node.Facts.Os) $($node.Facts.Build)".Trim()
            'Service tag' = "$($Old.Inside.Tags[$name])"; VMs = $vms }
    }
}

# The work of the task: the choice, everything that is read of the old cluster, its table and its lines.
function Read-CatchUpOld {
    param($Ctx, $Step)
    $choice = Read-CatchUpOldChoice -Ctx $Ctx
    if (-not "$($choice.Name)") { Assert-CatchUpOldGone -Own $Ctx.CatchUp.Own -New "$($Ctx.CatchUp.New.Name)" }
    $old = Get-CatchUpOld -Choice $choice
    $Ctx.CatchUp.Old = $old
    $Step.Data.Said = 'there is no old cluster any more: no VM is left there'
    if ($old.None) { return }
    if ($old.Cluster) { Write-Table @(Get-CatchUpOldTable -Old $old) }
    $lines = @((Get-CatchUpServersLine -Ctx $Ctx -Old $old), (Get-CatchUpVmsLine -Old $old))
    Write-CatchUpLines -Ctx $Ctx -Step $Step -Lines $lines
    $Step.Data.Said = "$($old.Name) could not be read"
    if ($old.Cluster) { $Step.Data.Said = "$($old.Name) with $(@($old.Cluster.Nodes).Count) server(s): $(Get-CatchUpSumText -Rows $old.Rows)" }
}
