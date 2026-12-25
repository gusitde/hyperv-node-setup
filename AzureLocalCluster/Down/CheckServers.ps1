# Task 17.1: the servers of the old cluster, and its lines T-1 and T-2. Which kind of cluster it is, by what its servers and the cluster
# itself say. And whether every server of it was read: one that is down is no reason to stop when it is a server of the new cluster by
# now, which shows by its service tag alone. Its name proves nothing, for a server can be installed again under any name.

# The form of a service tag of the maker of these servers. A BIOS without a serial number names a word instead: that is no tag.
$script:DownCheckTagForm = '\A[A-Za-z0-9]{7}\z'

# The first number of the Windows of an Azure Local system that is deployed from Azure (23H2), and the oldest one of the kind before it.
$script:DownCheckBuilds = @{ Azure = 25398; Old = 17784 }

# What the servers and the cluster say of its kind: @{ Kind; Wrong; Open; Good }. Kind: 22H2, azure, or '' when it is not one of the two
# or not known. Wrong and Open: what is against it, and what could not be read, as sentences.
function Get-DownCheckKind {
    param($Old)
    $say = @{ Kind = ''; Wrong = @(); Open = @(); Good = '' }
    $read = @($Old.Servers | Where-Object { $_.Read })
    $why = @("$($Old.Why)", "$($Old.SystemWhy)", "$($Old.InsideWhy)" | Where-Object { $_ })
    if ($why.Count -eq 0 -and $read.Count -eq 0) { $why = @('none of its servers was read') }
    if ($why.Count -gt 0) { $say.Open = @("what kind of cluster $($Old.Name) is could not be read: $($why -join '; ')"); return $say }
    $runs = @($read | ForEach-Object { "$($_.Name) runs $($_.Facts.Windows), build $($_.Facts.Build)" }) -join '; '
    $builds = @($read | ForEach-Object { "$($_.Facts.Build)" -replace '\..*\z', '' } | Select-Object -Unique)
    $new = "$($builds[0])" -match '\A\d+\z' -and [int]$builds[0] -ge $script:DownCheckBuilds.Azure
    $aged = "$($builds[0])" -match '\A\d+\z' -and [int]$builds[0] -ge $script:DownCheckBuilds.Old -and -not $new
    $system = "$($Old.System.Version)"
    $keeper = @($Old.Inside.Roles | Where-Object { "$($_.Name)" -match '\A(Azure Stack HCI|Azure Local) Orchestrator' }).Count -gt 0
    if (@($read | Where-Object { "$($_.Facts.Sku)" -ne $script:AzureLocalSku }).Count -gt 0) {
        $say.Wrong = @("$runs. Not all of that is an edition of Azure Stack HCI or Azure Local")
    }
    elseif ($builds.Count -gt 1) { $say.Wrong = @("${runs}: an upgrade of its Windows was begun and has not ended") }
    elseif ($new -and $system) { $say.Kind = 'azure'; $say.Good = "$($Old.Name) is an Azure Local system of version $system, managed from Azure; $runs" }
    elseif ($new -and -not $keeper) { $say.Wrong = @("${runs}: its Windows was raised, and no Azure Local system is on it. Its upgrade has not ended") }
    elseif ($aged -and -not $system -and -not $keeper) { $say.Kind = '22H2'; $say.Good = "$($Old.Name) is of the older kind, before 23H2: $runs" }
    else { $say.Open = @("$runs, and its system says '$system': the two do not fit each other") }
    return $say
}

# T-1.
function Get-DownCheckKindLine {
    param($Look)
    $kind = Get-DownCheckKind -Old $Look.Old
    $do = 'A cluster whose upgrade has not ended is taken down neither the old way nor the new one: end the upgrade, or ask Microsoft Support.'
    if ($kind.Open.Count -gt 0) { $do = 'Read it again: its servers must answer, and your account must be an administrator of them.' }
    return (Get-DownCheckLine -Id 'T-1' -Wrong $kind.Wrong -Open $kind.Open -Good $kind.Good -Do $do)
}

# The service tags that are known of each old server, by its name. A server that was read says its own. Of any other: what the cluster
# names for it, what step 12 or 13 noted when it read a server under that name, the list of step 17, and what a person said in this run.
function Get-DownCheckTags {
    param($Look, $Check)
    $tags = @{}
    foreach ($server in @($Look.Old.Servers)) {
        if ($server.Read) { $tags[$server.Name] = @("$($server.Facts.Tag)" | Where-Object { $_ }); continue }
        try { $noted = Get-GuardTagOfName -Name $server.Name } catch { $noted = '' }
        $listed = @()
        if ("$($Look.Files.List['cluster'].name)" -eq $Look.Old.Name) {
            $listed = @($Look.Files.List['nodes'] | Where-Object { $_ -and "$($_.name)" -eq $server.Name } | ForEach-Object { "$($_.tag)" })
        }
        $all = @("$($server.Serial)", "$noted", "$($Check.Said[$server.Name].Tag)") + $listed
        $tags[$server.Name] = @($all | Where-Object { $_ -match $script:DownCheckTagForm } | ForEach-Object { $_.ToUpperInvariant() } | Select-Object -Unique)
    }
    return $tags
}

# The one service tag of an old server, or '' when none is known, more than one is, or another old server has the same.
function Get-DownCheckTag {
    param($Tags, [string]$Name)
    $own = @($Tags[$Name])
    if ($own.Count -ne 1) { return '' }
    $others = @($Tags.Keys | Where-Object { $_ -ne $Name -and @($Tags[$_]) -contains $own[0] })
    if ($others.Count -gt 0) { return '' }
    return "$($own[0])"
}

# The server of the new cluster that has this service tag, read there now; nothing when none has, or more than one.
function Get-DownCheckInNew {
    param($Look, [string]$Tag)
    if ($Tag -notmatch $script:DownCheckTagForm) { return }
    $now = @($Look.New.Servers | Where-Object { $_.Read -and $_.Tag -eq $Tag })
    if ($now.Count -eq 1) { $now[0] }
}

# Why the silence of an old server is no reason to stop, or '': it is down, and its service tag is that of a server of the new cluster.
function Get-DownCheckExplained {
    param($Look, $Check, $Server, [string]$Tag)
    $now = Get-DownCheckInNew -Look $Look -Tag $Tag
    if ($Server.Read -or $Server.State -ne 'Down' -or -not $now) { return '' }
    $said = $Check.Said[$Server.Name]
    if ($said) { return "it is $($now.Name) of $($Look.New.Name) by now (service tag $Tag): $($said.By) said so at $($said.At)" }
    return "it is $($now.Name) of $($Look.New.Name) by now: the service tag $Tag was read there"
}

# The servers of the old cluster as the tasks after this one use them (Nodes of $Ctx.Down). VMs is -1 when not all of them are known: the
# server was not read, its VMs could not be, or the cluster did not say which roles are stopped on it.
function Get-DownCheckNodes {
    param($Look, $Check)
    $tags = Get-DownCheckTags -Look $Look -Check $Check
    $hidden = @(Get-DownCheckHidden -Cluster $Look.Old -Shown @($Look.Old.Servers | ForEach-Object { $_.Facts.Vms }))
    foreach ($server in @($Look.Old.Servers)) {
        $tag = Get-DownCheckTag -Tags $tags -Name $server.Name
        $count = -1
        if ($server.Read -and -not $server.Facts.Problems.Vms -and -not $Look.Old.InsideWhy) {
            $count = @($server.Facts.Vms | Where-Object { $_ }).Count + @($hidden | Where-Object { $_.On -eq $server.Name }).Count
        }
        @{ Name = $server.Name; Fqdn = $server.Fqdn; Tag = $tag; State = $server.State; VMs = $count; Read = $server.Read
            Explained = (Get-DownCheckExplained -Look $Look -Check $Check -Server $server -Tag $tag)
            InNew = [bool](Get-DownCheckInNew -Look $Look -Tag $tag) }
    }
}

# Why the silence of an old server is not explained, as a sentence.
function Get-DownCheckSilence {
    param($Look, $Check, $Node)
    $why = @($Look.Old.Servers | Where-Object { $_.Name -eq $Node.Name })[0].Why
    $known = @((Get-DownCheckTags -Look $Look -Check $Check)[$Node.Name])
    $tag = "nothing names its service tag"
    if ($known.Count -gt 1) { $tag = "more than one service tag is known of it ($($known -join ', '))" }
    if ($known.Count -eq 1 -and -not $Node.Tag) { $tag = "another old server is known with the same service tag $($known[0])" }
    if ($Node.Tag) { $tag = "no server of $($Look.New.Name) that was read has its service tag $($Node.Tag)" }
    if ($Node.InNew) { $tag = "a server of $($Look.New.Name) has its service tag $($Node.Tag), and $($Look.Old.Name) still shows it as $($Node.State)" }
    return "$($Node.Name) was not read ($why), and $tag"
}

# T-2. A server that step 11 paused and that is no server of the old cluster any more is said: somebody took it out, and that is no silence.
function Get-DownCheckServersLine {
    param($Look, $Check)
    $nodes = @($Look.Nodes)
    $dark = "$($Look.Old.Name) could not be read: $($Look.Old.Why)"
    if ($Look.Old.Why) { return (Get-DownCheckLine -Id 'T-2' -Open $dark -Do 'One of its servers must answer.') }
    $open = @($nodes | Where-Object { -not $_.Read -and -not $_.Explained } | ForEach-Object { Get-DownCheckSilence -Look $Look -Check $Check -Node $_ })
    $said = @("read: $(@($nodes | Where-Object { $_.Read } | ForEach-Object { $_.Name }) -join ', ')")
    $said += @($nodes | Where-Object { $_.Explained } | ForEach-Object { "$($_.Name) is down, and $($_.Explained)" })
    $names = @($nodes | ForEach-Object { $_.Name })
    $out = @(Get-DownCheckPauses -Files $Look.Files -Old $Look.Old.Name | Where-Object { $names -notcontains $_.Node })
    $said += @($out | ForEach-Object { "$($_.Node), which step 11 paused, is no server of $($Look.Old.Name) any more" } | Select-Object -Unique)
    $do = 'Switch it on, or let your account sign in to it: what is on it must be seen. Its silence is explained when it is a server of ' +
        "$($Look.New.Name) by now, and that shows by its service tag."
    return (Get-DownCheckLine -Id 'T-2' -Open $open -Good ($said -join '; ') -Do $do)
}
