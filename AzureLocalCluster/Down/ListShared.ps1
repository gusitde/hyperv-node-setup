# The things of the old cluster that others can share (task 17.3): the storage account or the share of its witness, the vault of its secrets, and its
# resource groups; and what becomes of every entry of the list by what was read of its users. The wizard deletes no such thing. Everything
# here reads.

# The witness of the old cluster, or nothing when it has none of its own. A storage account is found by its name, which it has alone in all of
# Azure. On a file share the folder of this cluster is the thing, and only when it was seen there.
function Get-DownListWitnessEntry {
    param($Old, $World)
    $kind = "$($Old.Witness.Kind)"
    $name = "$($Old.Witness.Name)".TrimEnd('\')
    if ($kind -notin 'Cloud Witness', 'File Share Witness') { return }
    $entry = @{ key = "witness:$name"; kind = 'witness'; name = $name }
    if (-not $name) { $entry.key = "witness:?$kind"; return (Get-DownListUnread -Entry $entry -Why "the cluster did not say where its $kind lies") }
    if ($kind -eq 'File Share Witness') { return (Get-DownListShareEntry -Entry $entry -Old $Old) }
    $found = Find-DownListByName -World $World -Type 'Microsoft.Storage/storageAccounts' -Names $name
    if ($found.Ids.Count -eq 1) {
        $entry.id = $found.Ids[0]
        $entry.where = Get-DownListIdPart -Id $entry.id -After 'resourceGroups'
        return $entry
    }
    $why = "no storage account of this name is in the $(@($World.Subscriptions).Count) subscription(s) that your account can see"
    return (Get-DownListUnread -Entry $entry -Why ((@($why) + @($found.Unread)) -join '; '))
}

# The folder of the old cluster on the share of its witness: it has the id of the cluster as its name.
function Get-DownListShareEntry {
    param($Entry, $Old)
    $Entry.id = $Entry.name
    $Entry.where = $Entry.name
    try {
        $mine = "$($Old.Id)" -replace '[{}]', ''
        $folder = @(Get-DownListShareNames -Path $Entry.name | Where-Object { $mine -and ($_ -replace '[{}]', '') -eq $mine })[0]
        if (-not $folder) { throw "no folder on the share has the id of $($Old.Name) as its name" }
        $Entry.id = "$($Entry.name)\$folder"
    }
    catch { return (Get-DownListUnread -Entry $Entry -Why (Get-GuardProblem -Problem $_)) }
    return $Entry
}

# The vaults that the settings of the deployment of the old cluster name. A cluster of the older kind has none.
function Get-DownListVaultEntries {
    param($Old, $World)
    $mine = @($World.Clusters | Where-Object { $Old.Record.Id -and $_.Id -eq $Old.Record.Id })[0]
    if (-not $mine -and $Old.Kind -ne 'azure') { return }
    if (-not $mine -or $mine.Why) {
        $why = "the settings of the deployment of $($Old.Name) were not read"
        if ($mine) { $why = "$why ($($mine.Why))" }
        Get-DownListUnread -Entry @{ key = "vault:?$($Old.Name)"; kind = 'vault'; name = $Old.Name } -Why $why
        return
    }
    if ($mine.Vaults.Count -eq 0) { return }
    $found = Find-DownListByName -World $World -Type 'Microsoft.KeyVault/vaults' -Names $mine.Vaults
    foreach ($name in $mine.Vaults) {
        $entry = @{ key = "vault:$name"; kind = 'vault'; name = $name }
        $id = @($found.Ids | Where-Object { ($_ -split '/')[-1] -eq $name })[0]
        if ($id) { $entry += @{ id = $id; where = (Get-DownListIdPart -Id $id -After 'resourceGroups') }; $entry; continue }
        $why = "no vault of this name is in the $(@($World.Subscriptions).Count) subscription(s) that your account can see"
        Get-DownListUnread -Entry $entry -Why ((@($why) + @($found.Unread)) -join '; ')
    }
}

# The resource groups that hold the record of the old cluster and its machines.
function Get-DownListGroupEntries {
    param([object[]]$Entries, $World)
    $mine = @($Entries | Where-Object { $_.kind -in 'cluster', 'machine' -and $_.says -in 'remove', 'left to you' })
    $ids = @($mine | ForEach-Object { [regex]::Match("$($_.id)", '(?i)\A/subscriptions/[^/]+/resourceGroups/[^/]+').Value } | Where-Object { $_ })
    foreach ($id in @($ids | Sort-Object -Unique)) {
        $sub = @($World.Subscriptions | Where-Object { $_.Id -eq (Get-DownListIdPart -Id $id -After 'subscriptions') })[0]
        $name = ($id -split '/')[-1]
        @{ key = "group:$name"; kind = 'group'; name = $name; id = $id; where = "subscription $($sub.Name)" }
    }
}

# An entry with what becomes of it, by who else uses the thing now. $World, $Own and $New: what was read for all entries at once. A thing that
# others use is never removed; a shared thing about which something could not be read is not checked; and a thing that no task removes is
# left to a person, with what was looked at.
function Get-DownListJudged {
    param($Entry, $World, $Own, $New)
    if ("$($Entry.says)" -eq 'not checked' -or $Entry.kind -in 'account', 'dns', 'role', 'monitor') { return $Entry }
    $use = Get-DownUsers -Entry $Entry -World $World -Own $Own -New $New
    $Entry.others = @(@($Entry.others) + @($use.Others) | Where-Object { $_ })
    $Entry.looked = $use.Looked
    if ($Entry.kind -eq 'lock' -or "$($Entry.says)" -eq 'keep') { return $Entry }
    if ($Entry.kind -in 'vm', 'bridge', 'location') { $Entry.why = "Microsoft Support first: $($use.Why)"; return $Entry }
    if ($Entry.others.Count -gt 0) {
        $Entry.task = ''
        $Entry.says = 'do not delete'
        $Entry.why = @($Entry.why, $use.Why | Where-Object { $_ }) -join '; '
        return $Entry
    }
    if ($Entry.kind -notin 'vault', 'witness', 'group') {
        if ($use.Why) { $Entry.why = @($Entry.why, "who else uses it was not read as a whole: $($use.Why)" | Where-Object { $_ }) -join '; ' }
        return $Entry
    }
    if ($use.Why) { return (Get-DownListUnread -Entry $Entry -Why $use.Why) }
    $Entry.says = 'left to you'
    $Entry.why = "no other user found in the $($use.Looked) subscription(s) that your account can see"
    return $Entry
}
