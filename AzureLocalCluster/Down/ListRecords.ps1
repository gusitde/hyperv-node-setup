# What the old cluster leaves in Azure and nobody else has (task 17.3): the record of the cluster with the applications of its registration, the
# machine of each server, the locks on these things, and the roles and the watch that Azure keeps for a machine. Each stands on the list
# with its exact id. A machine that only bears the name of an old server is not taken for that server. Everything here reads.

# The record of the cluster and the applications with which it signs in: task 17.5 ends them with Microsoft's own command. Nothing for a cluster
# that is not registered, or whose record Azure does not have any more.
function Get-DownListClusterEntries {
    param($Old)
    $record = $Old.Record
    $name = ("$($record.Id)" -split '/')[-1]
    if (-not $name) { $name = $Old.Name }
    $entry = @{ key = "cluster:$name"; kind = 'cluster'; name = $name; id = $record.Id; task = '17.5'; says = 'remove'
        where = (Get-DownListIdPart -Id $record.Id -After 'resourceGroups') }
    if ($record.There) { $entry }
    if ($record.Why -and -not $record.There) { Get-DownListUnread -Entry $entry -Why $record.Why }
    if ($record.Why -and $record.There) {
        $app = @{ key = "app:?$name"; kind = 'app'; name = $name }
        Get-DownListUnread -Entry $app -Why "with which applications $name signs in to Azure could not be read ($($record.Why))"
    }
    foreach ($id in @($record.Apps)) {
        $app = @{ key = "app:$id"; kind = 'app'; name = $name; id = $id; where = 'Entra ID'; task = '17.5'; says = 'remove' }
        $now = Get-DownEntryState -Entry $app
        if ($now.State -eq 'there') { $app }
        if ($now.State -eq 'not checked') { Get-DownListUnread -Entry $app -Why $now.Why }
    }
}

# The machine records of the old servers. The agent of a server, or the record of its cluster, names the exact one; for a server without
# either, every machine with its name in the subscriptions is looked at.
function Get-DownListMachineEntries {
    param($Old, $World)
    $open = @($Old.Servers | Where-Object { -not $_.Machine } | ForEach-Object { $_.Name })
    $named = @{ Ids = @(); Unread = @() }
    if ($open.Count -gt 0) { $named = Find-DownListByName -World $World -Type 'Microsoft.HybridCompute/machines' -Names $open }
    foreach ($server in @($Old.Servers)) {
        foreach ($id in @($server.Machine, $server.Second | Where-Object { $_ })) { Get-DownListMachineEntry -Server $server -Id $id -Known $true }
        if ($server.Machine) { continue }
        $ids = @($named.Ids | Where-Object { ($_ -split '/')[-1] -eq $server.Name })
        foreach ($id in $ids) { Get-DownListMachineEntry -Server $server -Id $id -Known $false }
        $gaps = @(@($server.Why) + @($named.Unread) | Where-Object { $_ })
        if ($ids.Count -gt 0 -or $gaps.Count -eq 0) { continue }
        $entry = @{ key = "machine:$($server.Name)"; kind = 'machine'; name = $server.Name; node = $server.Name }
        Get-DownListUnread -Entry $entry -Why "no machine of this name was found, and not everything was read: $($gaps -join '; ')"
    }
}

# The entry of one machine record: task 17.7 removes it. Nothing when Azure does not have it any more. $Known: the server or its cluster names this
# id. The entry carries the identity of the machine along, for the read of its roles.
function Get-DownListMachineEntry {
    param($Server, [string]$Id, [bool]$Known)
    $entry = @{ key = "machine:$($Server.Name)"; kind = 'machine'; name = $Server.Name; id = $Id; node = $Server.Name; task = '17.7'; says = 'remove'
        where = (Get-DownListIdPart -Id $Id -After 'resourceGroups'); identity = '' }
    $now = Get-DownEntryState -Entry $entry
    if ($now.State -eq 'gone') { return }
    try {
        if ($now.State -ne 'there') { throw $now.Why }
        $read = Get-ChapterTwoAzureJson -Path (Get-DownListPath -Kind 'machine' -Id $Id)
        $entry.identity = "$($read.identity.principalId)"
        $why = Get-DownListMachineDoubt -Server $Server -Id $Id -Read $read.properties -Known $Known
        if ($why) { $entry.task = ''; $entry.says = 'do not delete'; $entry.why = $why }
    }
    catch { return (Get-DownListUnread -Entry $entry -Why (Get-GuardProblem -Problem $_)) }
    if (-not $Server.Former -or $entry.says -ne 'remove') { return $entry }
    $entry.task = ''
    $entry.says = 'left to you'
    $entry.why = "$($Server.Name) is no server of the old cluster any more: look what runs under this record before it goes"
    return $entry
}

# Why a machine in Azure is not that of the old server, or may be in use, or '': it bears another service tag, only its name fits, or it is
# connected although the old server is switched off or taken out, or works under another record.
function Get-DownListMachineDoubt {
    param($Server, [string]$Id, $Read, [bool]$Known)
    $tag = "$($Read.detectedProperties.serialNumber)".Trim()
    if ($tag -and $Server.Tag -and $tag -ne $Server.Tag) { return "Azure shows the service tag $tag for it, and $($Server.Name) has $($Server.Tag)" }
    if (-not $Known -and -not ($tag -and $Server.Tag)) { return "only its name says that it is $($Server.Name): no service tag proves it" }
    if ("$($Read.status)" -ne 'Connected') { return '' }
    $works = 'something works under this record'
    if ($Server.State -notin 'Up', 'Paused') { return "it is connected to Azure while the old cluster has no such server that runs: $works" }
    if ($Server.Machine -and $Id -ne $Server.Machine) { return "it is connected to Azure, and the agent of $($Server.Name) names another one: $works" }
    return ''
}

# The locks on the things that are on the list so far, each with its exact id. The one on the machine of an old server goes with it (task 17.7).
# Every other one is left to a person: it protects more than one thing, or a thing that no task removes. Locks on other things in the same
# group are not the old cluster's.
function Get-DownListLockEntries {
    param([object[]]$Entries)
    $things = @($Entries | Where-Object { "$($_.id)" -match '\A/subscriptions/' -and "$($_.key)" -notmatch '\?' })
    $groups = @($things | ForEach-Object { [regex]::Match($_.id, '(?i)\A/subscriptions/[^/]+/resourceGroups/[^/]+').Value } | Where-Object { $_ })
    $ids = @{}
    foreach ($group in @($groups | Sort-Object -Unique)) {
        try { $locks = @(Get-DownListAll -Path (Get-DownListPath -Kind 'lock' -Id $group -More '/providers/Microsoft.Authorization/locks')) }
        catch {
            $entry = @{ key = "lock:?$group"; kind = 'lock'; name = ($group -split '/')[-1]; id = $group; where = ($group -split '/')[-1] }
            Get-DownListUnread -Entry $entry -Why "the locks could not be read ($(Get-GuardProblem -Problem $_))"
            continue
        }
        foreach ($lock in $locks) { $ids["$($lock.id)"] = $true }
    }
    foreach ($id in @($ids.Keys | Sort-Object)) { Get-DownListLockEntry -Id $id -Things $things }
}

# The entry of one lock, or nothing when it protects no thing of the list.
function Get-DownListLockEntry {
    param([string]$Id, [object[]]$Things)
    $of = $Id -replace '(?i)/providers/Microsoft\.Authorization/locks/[^/]+\z', ''
    $thing = @($Things | Where-Object { $_.id -eq $of })[0]
    $whole = $of -match '\A/subscriptions/[^/]+\z'
    if (-not $thing -and -not $whole) { return }
    $entry = @{ key = "lock:$Id"; kind = 'lock'; name = ($Id -split '/')[-1]; id = $Id; where = ($of -split '/')[-1]; node = "$($thing.node)"
        task = ''; says = 'left to you'; why = "it protects $(($of -split '/')[-1]), which can only be deleted when the lock is gone" }
    if ($thing.kind -eq 'machine' -and $thing.says -eq 'remove') { $entry.task = '17.7'; $entry.says = 'remove'; $entry.why = '' }
    if ($thing.kind -eq 'cluster') { $entry.why = 'it protects the record of the cluster: task 17.5 can end that record only when the lock is gone' }
    return $entry
}

# What Azure keeps for the machine of an old server, and what is left to a person: the roles of its identity, which stay when the machine is gone,
# and the rules that collect data of it for the monitoring.
function Get-DownListIdentityEntries {
    param([object[]]$Entries)
    foreach ($machine in @($Entries | Where-Object { $_.kind -eq 'machine' -and $_.says -in 'remove', 'left to you' })) {
        $sub = "/subscriptions/$(Get-DownListIdPart -Id $machine.id -After 'subscriptions')"
        $entry = @{ kind = 'role'; name = $machine.name; node = $machine.node; where = $machine.name; id = $machine.id; key = "role:?$($machine.name)" }
        try {
            if ($machine.identity) { Get-DownListRoles -Machine $machine -Subscription $sub }
        }
        catch { Get-DownListUnread -Entry $entry -Why "the roles of its identity could not be read ($(Get-GuardProblem -Problem $_))" }
        $entry = $entry.Clone()
        $entry.kind = 'monitor'
        $entry.key = "monitor:?$($machine.name)"
        try { Get-DownListRules -Machine $machine }
        catch { Get-DownListUnread -Entry $entry -Why "the rules of the monitoring could not be read ($(Get-GuardProblem -Problem $_))" }
    }
}

# The roles that the identity of a machine holds, each by the id of its assignment. Throws when they cannot be read.
function Get-DownListRoles {
    param($Machine, [string]$Subscription)
    $path = Get-DownListPath -Kind 'role' -Id $Subscription -More '/providers/Microsoft.Authorization/roleAssignments'
    $filter = [uri]::EscapeDataString("principalId eq '$($Machine.identity)'")
    foreach ($one in @(Get-DownListAll -Path "$path&`$filter=$filter")) {
        $role = "$($one.properties.roleDefinitionId)"
        try { $name = "$((Get-ChapterTwoRoleById -Scope $Subscription -Id $role).properties.roleName)" } catch { $name = "the role $(($role -split '/')[-1])" }
        @{ key = "role:$($one.id)"; kind = 'role'; name = $name; id = "$($one.id)"; where = ("$($one.properties.scope)" -split '/')[-1]; node = $Machine.node
            task = ''; says = 'left to you'; why = "the identity of $($Machine.name) holds it, and Azure keeps it when that machine is gone" }
    }
}

# The rules that collect data of a machine. A machine of which Azure has no such list is watched by none. Throws when it cannot be read.
function Get-DownListRules {
    param($Machine)
    $path = Get-DownListPath -Kind 'monitor' -Id $Machine.id -More '/providers/Microsoft.Insights/dataCollectionRuleAssociations'
    if (-not (Test-ChapterTwoAzureThere -Path $path)) { return }
    foreach ($one in @(Get-DownListAll -Path $path)) {
        @{ key = "monitor:$($one.id)"; kind = 'monitor'; name = "$($one.name)"; id = "$($one.id)"; where = $Machine.name; node = $Machine.node
            task = ''; says = 'left to you'; why = "it watches $($Machine.name): what waits for its data reports a loss when that machine is gone" }
    }
}
