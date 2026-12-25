# The entries of the list of step 17 (HyperV-Node.takedown.json, section list): one for each thing that the old cluster leaves behind in
# Active Directory, in DNS and in Azure. Task 17.3 writes them while the old cluster still answers, and the tasks after it note in them
# what is gone. Every entry has the same fields, whatever it is:
#   key      the name of the entry, which never changes: account:AZL-N2. One with a question mark stands for something that could not be read
#   kind     machine, cluster, account, dns, lock, vault, witness, group, app, role, monitor, vm, bridge or location
#   name, where (group, unit or zone), id (the exact id in Azure, or the full place in the directory), sid, address
#   node     the short name of the old server that it belongs to, or '' when it belongs to the cluster
#   task     the task that removes it (17.5, 17.7, 17.8), or '' when nobody but a person does
#   says     remove, left to you, do not delete, keep or not checked
#   why      the reason, in words; others: who else uses it, each a sentence; looked: in how many subscriptions was looked
#   readAt, goneAt, goneBy: when it was read last by task 17.3, when it was found gone, and who removed it
# This part changes that one section, and the end of the old cluster in the section cluster. It asks no server.

$script:DownEntryFields = @('key', 'kind', 'name', 'where', 'id', 'sid', 'address', 'node', 'task', 'says', 'why', 'others', 'looked', 'readAt',
    'goneAt', 'goneBy')

# An entry with every field, from what a task made of it or from what the file holds: every field is text, but others is a list and
# looked a number. A field that is not given is empty.
function ConvertTo-DownEntry {
    param($From)
    $entry = @{}
    foreach ($field in $script:DownEntryFields) {
        $value = $From.$field
        if ($field -eq 'others') { $entry[$field] = @($value | Where-Object { "$_" } | ForEach-Object { "$_" }); continue }
        if ($field -eq 'looked') { $entry[$field] = [int]$value; continue }
        $entry[$field] = ConvertTo-DrainTime $value
    }
    return $entry
}

# The same entry as the file holds it, with its fields in their order.
function ConvertTo-DownEntryRow {
    param($Entry)
    $full = ConvertTo-DownEntry -From $Entry
    $row = [ordered]@{}
    foreach ($field in $script:DownEntryFields) { $row[$field] = $full[$field] }
    return $row
}

# Every entry of the list, each a table with every field above; none when the list has no such section yet. Throws when the file cannot be
# read, or is that of another server.
function Get-DownEntries {
    foreach ($one in @((Read-GuardFile -Kind 'takedown')['list'] | Where-Object { $_ })) { ConvertTo-DownEntry -From $one }
}

# Writes the whole section, and reads it back. $With: further sections that are written in the same go. Throws when the file does not hold
# these entries afterwards.
function Save-DownEntries {
    param([object[]]$Entries, [System.Collections.IDictionary]$With = ([ordered]@{}))
    $rows = @($Entries | Where-Object { $_ } | ForEach-Object { ConvertTo-DownEntryRow -Entry $_ })
    $With['list'] = $rows
    Save-DownSections -Sections $With
    $back = @(Get-DownEntries | ForEach-Object { ConvertTo-DownEntryRow -Entry $_ })
    $same = (ConvertTo-Json -InputObject $back -Depth 4 -Compress) -ceq (ConvertTo-Json -InputObject $rows -Depth 4 -Compress)
    if (-not $same) { throw 'the list of step 17 does not hold what was written into it: look at the file, and choose the task again' }
}

# Changes fields of one entry in the file, and reads it back. $Change: the fields with their new values. Throws when the list has no entry of
# that key, or more than one, when a field is none of an entry (or is the key itself, which never changes), and when the file does not say
# the change afterwards.
function Set-DownEntry {
    param([string]$Key, [System.Collections.IDictionary]$Change)
    $odd = @($Change.Keys | Where-Object { "$_" -eq 'key' -or $script:DownEntryFields -notcontains "$_" })
    if ($odd.Count -gt 0) { throw "an entry of the list of step 17 has no field $($odd -join ', ') that can be changed" }
    Invoke-ChapterTwoAlone -Path (Get-GuardFilePath -Kind 'takedown') {
        $all = @(Get-DownEntries)
        $mine = @($all | Where-Object { $_.key -eq $Key })
        if ($mine.Count -ne 1) { throw "the list of step 17 holds $($mine.Count) entries with the key $Key, and not one" }
        foreach ($field in @($Change.Keys)) { $mine[0]["$field"] = $Change[$field] }
        Save-DownEntries -Entries $all
    }
}

# What one entry is found by, alone in the world: the address of a DNS record, the SID of an account, the id of everything else. '' when it is not
# known.
function Get-DownEntryMark {
    param($Entry)
    $field = @{ dns = 'address'; account = 'sid' }["$($Entry.kind)"]
    if (-not $field) { $field = 'id' }
    return "$($Entry.$field)"
}

# One entry of a run joined with the one that the file held under the same key: what was read now takes the place of what was read then. A
# read that failed now takes no fact away: the id, the place, the SID and the address of the earlier read stay, and it reads not checked.
function Join-DownEntry {
    param($Old, $New)
    if ("$($New.says)" -ne 'not checked' -or -not $Old) { return $New }
    foreach ($field in 'where', 'id', 'sid', 'address', 'node') { if (-not "$($New.$field)") { $New[$field] = "$($Old.$field)" } }
    return $New
}

# The entries of a run joined with the ones that the file held. An entry that did not show this time stays as it was, with its notes: what the
# old cluster named once is still looked for. Another thing with a key that is taken (a second address of a name, an account that was made
# again) gets what it is found by behind its key, so that neither replaces the other. $Looked: the things that this run looked for, each as its
# kind and its name (account:AZL-N2). Two kinds of entries go when this run has none of their key, for they only stood for a read that
# failed: one with a question mark in its key, and one of $Looked for which nothing was ever found.
function Join-DownEntries {
    param([object[]]$Old, [object[]]$New, [string[]]$Looked)
    $before = @{}
    foreach ($one in @($Old | Where-Object { $_ })) { $before["$($one.key)"] = $one }
    $seen = @{}
    foreach ($one in @($New | Where-Object { $_ })) {
        $mark = Get-DownEntryMark -Entry $one
        $was = Get-DownEntryMark -Entry $before["$($one.key)"]
        if ($seen["$($one.key)"] -or ($mark -and $was -and $mark -ne $was)) { $one.key = "$($one.key)#$mark" }
        $seen["$($one.key)"] = $true
        Join-DownEntry -Old $before["$($one.key)"] -New $one
    }
    foreach ($one in @($Old | Where-Object { $_ -and -not $seen["$($_.key)"] -and "$($_.key)" -notmatch '\?' })) {
        if ($Looked -contains "$($one.kind):$($one.name)" -and -not (Get-DownEntryMark -Entry $one)) { continue }
        $one
    }
}

# Notes in the list that the old cluster is taken down, with the time and who said so (task 17.9 when every server of it is cleared, or a
# person in the catch-up): the guard of steps 13 and 14 does not count it from then on (Guard/Old.ps1). Returns true when it was written now;
# false when there is no list, when it is that of another cluster, or when it says so already. Throws when the file does not say it.
function Close-DownList {
    param([string]$Cluster, [string]$By)
    return (Invoke-ChapterTwoAlone -Path (Get-GuardFilePath -Kind 'takedown') {
            $was = (Read-GuardFile -Kind 'takedown')['cluster']
            if (-not $was -or "$($was.name)" -ne $Cluster -or (Test-GuardListEnded -Section $was)) { return $false }
            $now = [ordered]@{}
            foreach ($field in @($was.PSObject.Properties)) { $now[$field.Name] = $field.Value }
            $now.takenDownAt = Get-ChapterTwoDrainNow
            $now.takenDownBy = $By
            Save-DownSections -Sections ([ordered]@{ cluster = $now })
            $back = (Read-GuardFile -Kind 'takedown')['cluster']
            if (-not (Test-GuardListEnded -Section $back)) { throw "the list of step 17 does not say that $Cluster is taken down after it was written" }
            return $true
        })
}
