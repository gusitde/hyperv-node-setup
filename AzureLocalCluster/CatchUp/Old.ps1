# Task CU.3: the old cluster. It asks which one it is, or takes the answer that there is none any more (CatchUp/Gone.ps1), and reads
# every one of its servers and every VM on them, also on a server that its cluster shows as paused. A VM that no server shows is found
# by its role in the cluster. Azure Local's own VMs are not counted: nobody moves them. The two lines of the task are made in
# CatchUp/OldLines.ps1. What could not be read is said, and never counts as empty. Everything here reads.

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

# Every role of a VM in the cluster of a server: @{ Role; State; Owner; Id } each. The role knows its VM by the id, also while it is
# stopped and no server shows the VM.
function Get-CatchUpRoleVms {
    param([string]$Node)
    $read = {
        $groups = @{}
        foreach ($group in @(Get-ClusterGroup -ErrorAction Stop)) { $groups["$($group.Name)"] = $group }
        foreach ($one in @(Get-ClusterResource -ErrorAction Stop | Where-Object { "$($_.ResourceType)" -eq 'Virtual Machine' })) {
            $group = $groups["$($one.OwnerGroup)"]
            $id = "$((Get-ClusterParameter -InputObject $one -Name VmID -ErrorAction Stop).Value)"
            @{ Role = "$($one.OwnerGroup)"; State = "$($group.State)"; Owner = "$($group.OwnerNode)"; Id = $id }
        }
    }
    return @(Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# What one server of the old cluster (Door) says of the whole cluster: the service tag of each server (Tags, by its name), and the roles
# of its VMs (Roles). The two are read apart: TagsWhy and Why say why one of them could not be read.
function Get-CatchUpOldInside {
    param($Cluster)
    $inside = @{ Door = ''; Tags = @{}; TagsWhy = ''; Roles = @(); Why = 'no server of it takes a remote session' }
    $names = @($Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' } | ForEach-Object { "$($_.Name)" })
    try { $inside.Door = "$(Find-ChapterTwoClusterNode -Cluster "$($Cluster.Name)" -Guesses $names)" } catch { $inside.Why = Get-CatchUpWhy -Problem $_ }
    if (-not $inside.Door) { $inside.TagsWhy = $inside.Why; return $inside }
    $inside.Why = ''
    try { foreach ($node in @((Get-ChapterTwoClusterBase -Node $inside.Door).Nodes)) { $inside.Tags["$($node.Name)"] = "$($node.Serial)" } }
    catch { $inside.TagsWhy = Get-CatchUpWhy -Problem $_ }
    try { $inside.Roles = @(Get-CatchUpRoleVms -Node $inside.Door | Where-Object { $_ }) }
    catch { $inside.Why = Get-CatchUpWhy -Problem $_ }
    return $inside
}

# The VMs of every server of the old cluster that is not down. A server whose VMs cannot be read stands in $Problems with the reason.
function Get-CatchUpOldRows {
    param($Cluster, [hashtable]$Problems)
    foreach ($node in @($Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' })) {
        try { Get-MoveRows -Fqdn "$($node.Fqdn)" -Side 'cluster' -Label "$($node.Name)" }
        catch { $Problems["$($node.Name)"] = Get-CatchUpWhy -Problem $_ }
    }
}

# The roles whose VM no server shows, each with its state: "PAYROLL-01 (Failed)". A role is matched to its VM by the id, for two VMs can
# have one name. $All: every VM that was read, Azure Local's own too. The role on a server whose VMs could not be read is not judged:
# that server is named itself.
function Get-CatchUpHidden {
    param($Old, [object[]]$All)
    $shown = @($All | Where-Object { $_ } | ForEach-Object { ConvertTo-MoveId -Id "$($_.id)" })
    foreach ($role in @($Old.Inside.Roles)) {
        if ($Old.Problems["$($role.Owner)"] -or (Test-AcrossOwnVm -Row @{ name = "$($role.Role)" })) { continue }
        $id = ConvertTo-MoveId -Id "$($role.Id)"
        if (-not $id -or $shown -notcontains $id) { "$($role.Role) ($($role.State))" }
    }
}

# Whether a server that is known by a service tag and a name is this one of a cluster: the tags decide when both are known, else the names.
function Test-CatchUpSame {
    param([string]$Tag, [string]$Name, $Node)
    if ($Tag -and "$($Node.Serial)") { return ($Tag -eq "$($Node.Serial)") }
    return ([bool]$Name -and $Name -eq "$($Node.Name)")
}

# The service tag of a server of the old cluster: as the cluster says it, or as this wizard noted it when it read the server, or ''.
function Get-CatchUpOldTag {
    param($Old, [string]$Name)
    if ("$($Old.Inside.Tags[$Name])") { return "$($Old.Inside.Tags[$Name])" }
    return "$(Get-GuardTagOfName -Name $Name)"
}

# Why a server of the old cluster is not up, when this is known, or ''.
function Get-CatchUpGoneWhy {
    param($Seen, $Old, [string]$Name)
    $tag = Get-CatchUpOldTag -Old $Old -Name $Name
    foreach ($node in @($Seen.New.Base.Nodes)) {
        if (Test-CatchUpSame -Tag $tag -Name $Name -Node $node) { return "it is the server $($node.Name) of $($Seen.New.Name) now" }
    }
    foreach ($pause in @($Seen.Own.Pauses | Where-Object { $_ })) {
        $same = ((Get-CatchUpShort "$($pause.Node)") -eq $Name -and (Get-CatchUpDrainCluster -Record $pause) -eq $Old.Name)
        if ($same) { return "step 11 took it out on $($pause.PausedAt)" }
    }
    return ''
}

# The old cluster, read: @{ None; Name; Sure; Why; Cluster; Rows; Problems; Inside; Hidden; Dark }. None: there is no old cluster any more.
# Why: it could not be read at all. Sure: a cluster of that name exists: the directory lists it, or it answered. Dark: the servers that
# are down for no known reason. When its servers had to be named and no name was typed, the task ends: another cluster can be meant.
function Get-CatchUpOld {
    param($Choice, $Seen)
    $old = @{ None = (-not "$($Choice.Name)"); Name = (Get-CatchUpShort "$($Choice.Name)"); Why = ''; Cluster = $null; Rows = @(); Hidden = @(); Dark = @()
        Sure = [bool]"$($Choice.Place)"; Problems = @{}; Inside = @{ Door = ''; Tags = @{}; TagsWhy = ''; Roles = @(); Why = '' } }
    if ($old.None) { return $old }
    try { $old.Cluster = Get-AcrossCluster -Name "$($Choice.Name)" -Place "$($Choice.Place)" }
    catch {
        if ("$($_.Exception.Message)" -eq $script:ClusterNoName) { throw }
        $old.Why = Get-CatchUpWhy -Problem $_
        return $old
    }
    $old.Name = "$($old.Cluster.Name)"
    $old.Sure = $true
    $all = @(Get-CatchUpOldRows -Cluster $old.Cluster -Problems $old.Problems)
    $old.Rows = @($all | Where-Object { $_ -and -not (Test-AcrossOwnVm -Row $_) })
    $old.Inside = Get-CatchUpOldInside -Cluster $old.Cluster
    $old.Hidden = @(Get-CatchUpHidden -Old $old -All $all)
    $down = @($old.Cluster.Nodes | Where-Object { "$($_.State)" -eq 'Down' } | ForEach-Object { "$($_.Name)" })
    $old.Dark = @($down | Where-Object { -not (Get-CatchUpGoneWhy -Seen $Seen -Old $old -Name $_) })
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
            'Service tag' = (Get-CatchUpOldTag -Old $Old -Name $name); VMs = $vms }
    }
}

# The work of the task: the choice, everything that is read of the old cluster, its table and its lines.
function Read-CatchUpOld {
    param($Ctx, $Step)
    $seen = $Ctx.CatchUp
    $choice = Read-CatchUpOldChoice -Ctx $Ctx
    if (-not "$($choice.Name)") { Assert-CatchUpOldGone -Own $seen.Own -New "$($seen.New.Name)" }
    $old = Get-CatchUpOld -Choice $choice -Seen $seen
    $seen.Old = $old
    $Step.Data.Said = 'there is no old cluster any more: no VM is left there'
    if ($old.None) { return }
    if ($old.Cluster) { Write-Table @(Get-CatchUpOldTable -Old $old) }
    $lines = @((Get-CatchUpServersLine -Seen $seen -Old $old), (Get-CatchUpVmsLine -Old $old))
    Write-CatchUpLines -Ctx $Ctx -Step $Step -Lines $lines
    $Step.Data.Said = "$($old.Name) could not be read"
    if ($old.Cluster) { $Step.Data.Said = "$($old.Name) with $(@($old.Cluster.Nodes).Count) server(s): $(Get-CatchUpSumText -Rows $old.Rows)" }
}
