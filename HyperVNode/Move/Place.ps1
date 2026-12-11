# The place of a VM on the cluster: the node, the volume, the switch for each switch name that a card
# wants and the node lacks, and the folder. Each is chosen by number from what the cluster shows
# now, never typed; a choice of one is taken with an INFO line and no question. The folder on this
# server is named here too.

# One thing chosen from a list by number. Returns @{ Code; Value }: Code 0 with the chosen value,
# 1 when there is nothing to choose from, 2 when no usable answer came. One choice only is taken
# without a question, and an INFO line says so; $Only says it in other words when a question about
# it follows (Get-MoveOnlySwitchText).
function Select-MoveOne {
    param([string]$What, [string]$Question, [object[]]$Values, [string[]]$Texts, [string]$Only = '')
    $all = @($Values | Where-Object { $_ })
    if ($all.Count -eq 0) { return @{ Code = 1; Value = $null } }
    if (-not $Only) { $Only = 'the only one, so it is taken without a question' }
    if ($all.Count -eq 1) {
        Write-Line 'INFO' "${What}: $(@($Texts)[0]) ($Only)"
        return @{ Code = 0; Value = $all[0] }
    }
    $pick = Read-Choice -Question $Question -Options @($Texts)
    if ($pick -lt 0) {
        Write-Line 'INFO' 'No choice was made. Nothing was moved.'
        return @{ Code = 2; Value = $null }
    }
    return @{ Code = 0; Value = $all[$pick] }
}

# The node of the cluster that VMs go to, chosen from the usable nodes that can take a VM from here
# (Get-NodeDestinationWhy); an INFO line names each other node with its reason. Returns
# @{ Code; Value }: Value is the node's row of the link.
function Select-MoveNode {
    param([object[]]$Nodes)
    $open = @()
    foreach ($node in @($Nodes | Where-Object { $_ })) {
        $why = Get-NodeDestinationWhy -Node $node
        if ($why) { Write-Line 'INFO' "$($node.Name) is not offered as the destination: $why."; continue }
        $open += $node
    }
    $texts = @($open | ForEach-Object { "$($_.Name) ($($_.Fqdn))" })
    $pick = Select-MoveOne -What 'The node' -Question 'Which node of the cluster?' -Values $open -Texts $texts
    if ($pick.Code -eq 1) { Write-Line 'FAIL' 'No node of the cluster can take a VM from here. Nothing was moved.' }
    return $pick
}

# Why a shared volume is not offered as a place: Azure Local keeps it for itself, it is not Online,
# or its path is not a plain drive path. '' for a workload volume that can be offered.
function Get-MoveVolumeWhyNot {
    param($Volume)
    if ($Volume.Infra) { return "it is Azure Local's own volume (it keeps $($Volume.Disk) for itself)" }
    if ("$($Volume.State)" -ne 'Online') { return "it is $($Volume.State), not Online" }
    if (-not (Test-MoveFolderPath -Path "$($Volume.Path)")) { return 'the cluster names a path for it that is not a plain drive path' }
    return ''
}

# One offered volume as its line in the list: its path, its free space, and for a thin volume the
# room of the storage pool under it, read on the node.
function Format-MoveVolumeText {
    param($Volume, [string]$Fqdn, [int]$Nodes)
    $text = '{0}   {1} free of {2}' -f $Volume.Path, (Format-GB $Volume.FreeGB), (Format-GB $Volume.SizeGB)
    $room = Get-NodePoolRoom -Fqdn $Fqdn -Volume $Volume -Nodes $Nodes
    if (-not $room.Known) { return "$text (the storage pool under it could not be read: $($room.Why))" }
    if ($room.Thin) { $text += "; thin: the storage pool has room for $(Format-GB $room.FreeGB) of it" }
    return $text
}

# The shared volumes of the cluster that VMs may go to (Online workload volumes), read under the
# cluster's name. Returns @{ Code; Value }: Code 1 after the FAIL line when they cannot be read.
function Get-MoveWorkVolumes {
    param([string]$Cluster)
    try { $all = @(Get-ClusterVolumes -Cluster $Cluster) }
    catch {
        Write-Line 'FAIL' "The shared volumes of the cluster could not be read ($(Get-MoveErrorLine $_)). Nothing was moved."
        return @{ Code = 1; Value = @() }
    }
    $open = @()
    foreach ($v in $all) {
        $v.Cluster = $Cluster
        $why = Get-MoveVolumeWhyNot -Volume $v
        if ($why) { Write-Line 'INFO' "The volume $($v.Name) is not offered: $why."; continue }
        $open += $v
    }
    return @{ Code = 0; Value = $open; All = $all }
}

# The volume of the cluster for a move, chosen from its workload volumes, each shown with its free
# space and the room of its pool. Azure Local's own volumes are never offered, not even as the only
# one. $Fqdn is the node the VMs go to, $Nodes the number of servers of the cluster. Returns
# @{ Code; Value; All }: Value is the volume's table (Get-ClusterVolumes) with the cluster's name in
# Cluster; All every volume the cluster listed.
function Select-MoveVolume {
    param([string]$Fqdn, [string]$Cluster, [int]$Nodes)
    $read = Get-MoveWorkVolumes -Cluster $Cluster
    if ($read.Code -ne 0) { return @{ Code = 1; Value = $null; All = @() } }
    $open = @($read.Value)
    if ($open.Count -eq 0) {
        Write-Line 'FAIL' 'The cluster has no workload volume: create one first (Azure Local keeps Infrastructure_1 for itself). Nothing was moved.'
        return @{ Code = 1; Value = $null; All = @($read.All) }
    }
    $texts = @($open | ForEach-Object { Format-MoveVolumeText -Volume $_ -Fqdn $Fqdn -Nodes $Nodes })
    $pick = Select-MoveOne -What 'The volume' -Question 'Which volume of the cluster?' -Values $open -Texts $texts
    return @{ Code = $pick.Code; Value = $pick.Value; All = @($read.All) }
}

# The switches of a node for the switch names that the cards want there and the node lacks: one
# question per such name ($Wanted). A switch of Azure Local itself is never asked for: its cards
# stay unconnected. A private or internal switch here that would go onto an external one there is
# asked about (Confirm-MoveSwitchKind). Returns @{ Code; Value }: Value is a table wanted name ->
# switch of the node ('' for cards left not connected; empty when nothing is missing); Code 1 when the
# node has no switch, 2 when no choice was made.
function Select-MoveSwitches {
    param($Node, [string[]]$Wanted)
    $have = @($Node.Facts.Switches | Where-Object { $_ } | ForEach-Object { "$_" })
    $lost = @($Wanted | Where-Object { $_ -and $have -notcontains $_ -and -not (Test-MovePlatformSwitch -Name $_) } | Select-Object -Unique)
    $chosen = @{}
    foreach ($name in $lost) {
        Write-Line 'INFO' "$($Node.Name) has no switch named '$name': a card on it needs another switch there."
        $type = Get-MoveHostSwitchType -Name $name
        $ask = @{ What = "The switch on $($Node.Name) for '$name'"; Question = "Which switch of $($Node.Name) for the cards on '$name'?"
            Only = (Get-MoveOnlySwitchText -Node $Node -Name $name -Kind $type -Have $have) }
        $pick = Select-MoveOne @ask -Values $have -Texts $have
        if ($pick.Code -eq 1) { Write-Line 'FAIL' "$($Node.Name) shows no virtual switch: a card that needs one cannot be connected there. Nothing was moved." }
        if ($pick.Code -ne 0) { return @{ Code = $pick.Code; Value = $null } }
        $kind = Confirm-MoveSwitchKind -Node $Node -Name $name -Kind $type -To "$($pick.Value)"
        if ($kind.Code -ne 0) { return @{ Code = $kind.Code; Value = $null } }
        $chosen[$name] = "$($kind.Value)"
    }
    return @{ Code = 0; Value = $chosen }
}

# The folder for a VM on the cluster. Returns @{ Folder; Volume }. The folder it came from (the
# record: $Origin) is taken when it is a path that fits and lies on a workload volume that the
# cluster lists now ($Volumes: any of them, not only the chosen one); it is then taken as it is:
# when it cannot be looked at or holds files, the check stops the move, it does not fall back. Else
# the folder is <chosen volume path>\<folder name of the VM>. Folder '' when none can be named.
function Get-MoveFolder {
    param($Volume, [object[]]$Volumes, $Row, $Origin, [string]$Fqdn)
    $came = "$($Origin.fromFolder)"
    if ($came -and (Test-MoveFolderPath -Path $came) -and -not (Test-MoveInfraPath -Path $came)) {
        $fits = { param($v) $v -and -not $v.Infra -and "$($v.State)" -eq 'Online' -and "$($v.Path)" -and (Test-MoveFolderUnder -Path $came -Root "$($v.Path)") }
        $there = @($Volumes | Where-Object { & $fits $_ }) | Select-Object -First 1
        if ($there) { return @{ Folder = $came.TrimEnd('\'); Volume = $there } }
    }
    $root = "$($Volume.Path)".TrimEnd('\')
    $name = Get-MoveFolderName -Name "$($Row.name)" -Id "$($Row.id)"
    if (-not $name -or -not $root) { return @{ Folder = ''; Volume = $Volume } }
    return @{ Folder = "$root\$name"; Volume = $Volume }
}

# The folder for a VM on this server: under Hyper-V's folder of the settings (V:\Hyper-V), named
# after the VM. $Wish, the folder it had on this server before, is taken instead when it is a path
# that fits and lies under that same folder: a path from the record never leads anywhere else.
function Get-HostMoveFolder {
    param($Cfg, $Row, [string]$Wish = '')
    $root = "$($Cfg.Root)".TrimEnd('\')
    if ($Wish -and (Test-MoveFolderPath -Path $Wish) -and (Test-MoveFolderUnder -Path $Wish -Root $root)) { return $Wish.TrimEnd('\') }
    $name = Get-MoveFolderName -Name "$($Row.name)" -Id "$($Row.id)"
    if (-not $name -or -not $root) { return '' }
    return "$root\$name"
}

# The folders of a destination path that lie below its root, from the top down: V:\Hyper-V\a\X
# below V:\Hyper-V gives V:\Hyper-V\a and V:\Hyper-V\a\X. A path that does not lie below the root
# gives every folder below its drive. $Path is one that Test-MoveFolderPath took.
function Get-MoveFolderChain {
    param([string]$Path, [string]$Root)
    $path = "$Path".TrimEnd('\')
    $top = "$Root".TrimEnd('\')
    if (-not (Test-MoveFolderUnder -Path $path -Root $top)) { $top = $path.Substring(0, 2) }
    $chain = @()
    foreach ($part in @($path.Substring($top.Length + 1) -split '\\')) { $top = "$top\$part"; $chain += $top }
    return $chain
}

# Notes the owner of a folder that is there (for Get-MoveFolderTrust): Owner (its name), OwnerWhy (why
# it could not be read) and Foreign (the owner is no administrator, Test-TrustedWriter).
function Set-MoveFolderOwnerFacts {
    param($Item, [string]$Fqdn, [string]$Self)
    $look = "$($Item.Path)"
    if ($Fqdn) { $look = ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $look }
    $owner = Get-MoveFolderOwner -Path $look
    $Item.Owner = $owner.Name
    $Item.OwnerWhy = $owner.Why
    $Item.Foreign = (-not $owner.Why) -and -not (Test-TrustedWriter -Sid $owner.Sid -Self $Self)
}

# Whether the folders of a move's destination may take the files of a VM. Each folder of the path
# below $Root that is there already (on a node through its administrative share) must not lead
# elsewhere (a junction or a link) and must be owned by an administrator: the owner of a folder can
# change its permissions, and with them every file put into it. $Root is not looked at: phase 1
# checked Hyper-V's folder of this server, and a shared volume of the cluster is a mount point by
# nature. When the folder itself is there, every folder below it is looked at the same way
# (Get-MoveFolderBelow). Returns @( @{ Path; Why; Leads; Owner; OwnerWhy; Foreign } ): each folder
# that fails, or that could not be looked at (Why). Empty when nothing stops the move there.
function Get-MoveFolderTrust {
    param([string]$Fqdn, [string]$Path, [string]$Root)
    if (-not (Test-MoveFolderPath -Path $Path)) { return @() }
    $drive = "$Path".Substring(0, 3)
    if ($Fqdn) { $drive = ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $drive }
    try { $answers = $drive -and (Test-Path -LiteralPath $drive -ErrorAction Stop) } catch { $answers = $false }
    if (-not $answers) { return @(@{ Path = "$Path".TrimEnd('\'); Why = 'its drive does not answer' }) }
    $self = Get-SelfSid
    $found = @()
    $last = $null
    foreach ($folder in @(Get-MoveFolderChain -Path $Path -Root $Root)) {
        $item = Get-MoveFolderItem -Fqdn $Fqdn -Path $folder
        if ($item.State -eq 'none') { $last = $null; break }
        $item.Path = $folder; $last = $item
        if ($item.State -eq 'there') { Set-MoveFolderOwnerFacts -Item $item -Fqdn $Fqdn -Self $self }
        if ($item.Why -or $item.Leads -or $item.OwnerWhy -or $item.Foreign) { $found += $item }
        if ($item.State -ne 'there' -or $item.Leads) { $last = $null; break }
    }
    if ($last) { $found += @(Get-MoveFolderBelow -Fqdn $Fqdn -Path $last.Path -Self $self) }
    return $found
}

# The folders below a destination folder that is there already, at any depth, at most 200: each
# must be owned by an administrator and must not lead elsewhere, as the folders of its path. Hyper-V
# puts the configuration of a VM into <folder>\Virtual Machines, so a folder there that a user owns,
# or a junction there, would take its files. A folder that leads elsewhere is not entered. Returns
# the folders that fail, as Get-MoveFolderTrust does; a folder that cannot be listed is one of them.
function Get-MoveFolderBelow {
    param([string]$Fqdn, [string]$Path, [string]$Self)
    $found = @()
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue("$Path".TrimEnd('\'))
    for ($seen = 0; $queue.Count -gt 0; $seen++) {
        $folder = $queue.Dequeue()
        if ($seen -ge 200) { return @($found) + @(@{ Path = $folder; Why = 'it holds more than 200 folders, and they were not all looked at' }) }
        $list = Get-MoveSubfolders -Fqdn $Fqdn -Path $folder
        if ($list.Why) { return @($found) + @(@{ Path = $folder; Why = $list.Why }) }
        foreach ($item in @($list.Items)) {
            if (-not $item.Leads) { Set-MoveFolderOwnerFacts -Item $item -Fqdn $Fqdn -Self $Self; $queue.Enqueue($item.Path) }
            if ($item.Leads -or $item.OwnerWhy -or $item.Foreign) { $found += $item }
        }
    }
    return $found
}

# The sentences of what Get-MoveFolderTrust found for one folder ($At: 'this server' or the node).
function Get-MoveTrustBlockers {
    param($Item, [string]$At)
    $folder = "the folder $($Item.Path)"
    if ($Item.Why) { return @("$folder could not be looked at on ${At}: $($Item.Why)") }
    $found = @()
    if ($Item.Leads) {
        $found += ("$folder on $At is there already and leads elsewhere (a junction or a link): Hyper-V would put the files of the VM where it " +
            'points. Remove it, then choose it again')
    }
    if ($Item.OwnerWhy) { $found += "the owner of $folder could not be read on ${At}: $($Item.OwnerWhy)" }
    if ($Item.Foreign) {
        $found += ("$folder on $At is there already and its owner is $($Item.Owner), not an administrator: the files of the VM are not put " +
            'into it. Remove the folder, or have an administrator take it over, then choose it again')
    }
    return $found
}

# The switches that the cards of some VMs want on the cluster: for each card the switch it was on
# there before (the record of the VM, when it has one), else the switch it is on now. A switch of
# Azure Local itself is left out: such a card stays unconnected where that switch is missing.
function Get-MoveWantedSwitches {
    param($Record, [object[]]$Rows)
    $wanted = @()
    foreach ($row in @($Rows | Where-Object { $_ })) {
        $wishes = Get-MoveWishes -Origin (Get-MoveOrigin -Record $Record -Id "$($row.id)")
        foreach ($card in @($row.cards | Where-Object { $_ -and "$($_.Switch)" })) {
            $wish = "$($wishes[(ConvertTo-MoveMac "$($card.Mac)")])"
            if ($wish) { $wanted += $wish } else { $wanted += "$($card.Switch)" }
        }
    }
    return @($wanted | Where-Object { -not (Test-MovePlatformSwitch -Name $_) } | Select-Object -Unique)
}

# MAC address -> the switch a card was on before the VM left that side, from an entry of the record
# ($null: an empty table).
function Get-MoveWishes {
    param($Origin)
    $wishes = @{}
    foreach ($card in @($Origin.cards | Where-Object { $_ -and "$($_.mac)" -and "$($_.was)" })) { $wishes[(ConvertTo-MoveMac "$($card.mac)")] = "$($card.was)" }
    return $wishes
}
