# Task 17.1: who still uses the old cluster, apart from its VMs. T-4: its roles. T-6: moves that began and did not end. T-8: other computers with
# a file or a session open on its servers. T-10: what belongs to the system itself (the bridge to Azure, AKS): it does not end the step, for
# only the release waits for it.

# The roles that every cluster has for itself, by the number that Windows has for their kind: the cluster, the disks that wait for a role, the
# shared volumes, the storage pool, its own updates, its storage, its users and its store of values. The words are for an older Windows,
# which can leave the number out.
$script:DownCheckOwnKinds = @(1, 2, 4, 5, 117, 123, 124, 125)
$script:DownCheckOwnWords = @('Cluster', 'AvailableStorage', 'ClusterSharedVolume', 'ClusterStoragePool', 'ClusterUpdateAgent', 'CoreSddc')

# Whether a role is a part of the cluster itself. The services that Azure adds are known by the beginning of their name, and only as a service:
# Windows has no kind of their own for them, and a file share with such a name is somebody's file share.
function Test-DownCheckOwnRole {
    param($Role)
    $number = [int]$Role.Number
    if ($script:DownCheckOwnKinds -contains $number -or ($number -eq 0 -and $script:DownCheckOwnWords -contains "$($Role.Kind)")) { return $true }
    $service = $number -in 107, 108, 9999 -or ($number -eq 0 -and "$($Role.Kind)" -in 'GenericApplication', 'GenericService', 'Unknown')
    return ($service -and "$($Role.Name)" -match '\A((Cloud Management|SDDC Group)\z|(Azure Stack HCI|Azure Local) )')
}

# Whether a role is the agent that makes the VMs of Azure Local on this cluster: ca- and an id.
function Test-DownCheckAgent {
    param($Role)
    return ("$($Role.Name)" -match '\Aca-[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\z')
}

# T-4. The role of a VM stands in T-3 with its VM. One without a VM is what is left of a VM that was taken away, and is named here.
function Get-DownCheckRolesLine {
    param($Look)
    $old = $Look.Old
    $why = "$($old.Why)$($old.InsideWhy)"
    $again = 'Read it again: one of its servers must answer.'
    if ($why) { return (Get-DownCheckLine -Id 'T-4' -Open "the roles of $($old.Name) could not be read: $why" -Do $again) }
    $vms = @($old.Inside.Vms | Where-Object { $_ } | ForEach-Object { "$($_.Role)" })
    $wrong = @()
    foreach ($role in @($old.Inside.Roles | Where-Object { $_ })) {
        if ($vms -contains "$($role.Name)" -or (Test-DownCheckOwnRole -Role $role) -or (Test-DownCheckAgent -Role $role)) { continue }
        $kind = "of the kind $($role.Kind)"
        if ([int]$role.Number -eq 111 -or "$($role.Kind)" -eq 'VirtualMachine') { $kind = 'the role of a VM, without a VM' }
        $wrong += "$($role.Name) ($kind, $("$($role.State)".ToLowerInvariant()), on $($role.Owner))"
    }
    $do = 'Move what people use of it to another place, then remove the role (in Failover Cluster Manager, or with Remove-ClusterGroup).'
    return (Get-DownCheckLine -Id 'T-4' -Wrong $wrong -Good "$($old.Name) has only its own roles, and those of the system" -Do $do)
}

# T-6. An entry that a run left open says that a VM can be half here and half there: the step that began the move ends it.
function Get-DownCheckMovesLine {
    param($Look)
    $files = $Look.Files
    $wrong = @()
    foreach ($one in @(Get-MoveLeft -Record $files.Moves)) {
        $wrong += "step 5 has not ended the move of $($one.vm) from $($one.from) to $($one.to), begun $($one.at) (its entry says '$($one.result)')"
    }
    foreach ($one in @(Get-MoveCopyOpen -Record $files.Moves)) { $wrong += "step 5 has not ended the copy of $($one.vm) $($one.way), begun $($one.at)" }
    foreach ($one in @(Get-MovesCutOff -Moves $files.Across.Moves | Where-Object { -not $_.Later } | ForEach-Object { $_.Entry })) {
        $ends = "from $(Get-AcrossEnd -Now @{ Entry = $one } -End 'From') to $(Get-AcrossEnd -Now @{ Entry = $one } -End 'To')"
        $wrong += "step 16 has not ended the move of $($one.name) $ends, begun $($one.startedAt)"
    }
    $do = 'Choose that step again: it shows what is left of the move, and ends it. A record that cannot be used is moved aside when it holds nothing of ' +
        'this work.'
    $good = "no move is open in the records of the steps 5 and 16 ($(@($files.Moves.Moves).Count) and $(@($files.Across.Moves).Count) entries)"
    return (Get-DownCheckLine -Id 'T-6' -Wrong $wrong -Open $files.MoveDoubts -Good $good -Do $do)
}

# An address in the one form in which two of them are compared: without the brackets and the zone that Windows writes around some, and an address
# of the older kind inside one of the newer kind as itself.
function ConvertTo-DownCheckAddress {
    param([string]$Text)
    $plain = "$Text".Trim().Trim('[', ']') -replace '%.*\z', ''
    $address = $null
    if (-not [System.Net.IPAddress]::TryParse($plain, [ref]$address)) { return $plain.ToLowerInvariant() }
    if ($address.IsIPv4MappedToIPv6) { $address = $address.MapToIPv4() }
    return "$address".ToLowerInvariant()
}

# What other computers have open on the servers of the old cluster, one sentence for each computer, account and server. Only an address that
# was read on an old server now is one of the old cluster: a name or an account proves nothing.
function Get-DownCheckUsers {
    param($Look)
    $own = @('127.0.0.1', '::1') + @($Look.Old.Servers | ForEach-Object { $_.Facts.Addresses } | Where-Object { $_ } |
            ForEach-Object { ConvertTo-DownCheckAddress $_ })
    $here = @($Look.Here.Addresses | Where-Object { $_ } | ForEach-Object { ConvertTo-DownCheckAddress $_ })
    foreach ($server in @($Look.Old.Servers | Where-Object { $_.Read })) {
        $all = @(@($server.Facts.Sessions) + @($server.Facts.Files) | Where-Object { $_ -and $own -notcontains (ConvertTo-DownCheckAddress "$($_.From)") })
        foreach ($group in @($all | Group-Object { "$(ConvertTo-DownCheckAddress "$($_.From)") ($($_.Account))" } | Sort-Object Name)) {
            $files = @($group.Group | Where-Object { "$($_.Path)" } | ForEach-Object { "$($_.Path)" } | Sort-Object -Unique)
            $what = 'a session, and no file'
            if ($files.Count -gt 0) { $what = "$($files.Count) file(s): $(Get-FirewallFew -Items $files -Show 3)" }
            $who = $group.Name
            if ($here -contains (ConvertTo-DownCheckAddress "$($group.Group[0].From)")) { $who = "this server, $who," }
            "$who has open on $($server.Name): $what"
        }
    }
}

# T-8.
function Get-DownCheckUsersLine {
    param($Look)
    $open = @()
    if ($Look.Old.Why) { $open += "$($Look.Old.Name) could not be read ($($Look.Old.Why))" }
    foreach ($server in @($Look.Old.Servers)) {
        $node = @($Look.Nodes | Where-Object { $_.Name -eq $server.Name })[0]
        if (-not $server.Read -and -not $node.Explained) { $open += "$($server.Name) was not read ($($server.Why))" }
        if ($server.Facts.Problems.Shares) { $open += "what is open on $($server.Name) could not be read ($($server.Facts.Problems.Shares))" }
    }
    $do = 'Find out who needs it, and close it there: every share ends with its servers. A program that watches the servers has sessions as well: ' +
        'take them out of it first. A session of this server without a file ends by itself about 15 minutes after its last use: choose this step again then.'
    $good = "only the servers of $($Look.Old.Name) have files or sessions open on each other"
    return (Get-DownCheckLine -Id 'T-8' -Wrong @(Get-DownCheckUsers -Look $Look) -Open $open -Good $good -Do $do)
}

# T-10. The names decide here, and a name can deceive: a VM of the customer that only looks so is told apart by a person.
function Get-DownCheckSystemLine {
    param($Look)
    $wrong = @($Look.Seen | Where-Object { $_.Where -eq 'old' -and (Test-PlatformVMName -Name $_.Name) } | ForEach-Object { "the VM $($_.Name) on $($_.On)" })
    $wrong += @($Look.Old.Inside.Roles | Where-Object { $_ -and (Test-DownCheckAgent -Role $_) } | ForEach-Object { "the agent $($_.Name) on $($_.Owner)" })
    $do = 'By their names they belong to Azure Local or AKS. How they are removed, here and in Azure, is work with Microsoft Support. Only the release ' +
        '(17.6) waits for it. A VM of your own that only has such a name gets another one: then steps 5 and 16 move it.'
    return (Get-DownCheckLine -Id 'T-10' -Wrong $wrong -Open @(Get-DownCheckOldDark -Look $Look) -Good "none is left on $($Look.Old.Name)" -Do $do)
}
