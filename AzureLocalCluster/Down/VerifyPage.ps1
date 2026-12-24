# The page of step 17 (HyperV-Node.takedown.html): what the old cluster left behind, what of it is gone, who removed it and when, and what is
# left to a person. Task 17.9 writes it at the end of every run; for an old cluster that was deployed from Azure task 17.3 writes it. The page
# has a closing text of its own: the one of the other pages says that nothing was changed, and here things were. It never says that a
# thing has no other user, and of a record of the system itself it never says to delete it.

# In which order a person removes what is left: a lock keeps the thing under it, and the group goes last.
$script:DownVerifyOrder = @('lock', 'cluster', 'app', 'witness', 'vault', 'machine', 'account', 'dns', 'role', 'monitor', 'vm', 'bridge', 'location', 'group')

# The parts of the page that hold things, each with the note above its table: which of them stand in it says Get-DownVerifyPart. (lost: a name in DNS
# is none, for a server of the new cluster can have a new address by now.)
$script:DownVerifyParts = @(
    @{ Part = 'open'; Title = 'Still there, for a task of step 17'
        Note = 'The task that is named removes each, and a thing of one server only when that server is gone. Choose step 17 again then.' }
    @{ Part = 'unread'; Title = 'Not checked'; Note = 'What could not be read is never called gone. The reason says what stood in the way.' }
    @{ Part = 'you'; Title = 'Left to you'
        Note = 'No task removes these: you decide, by what stands under WHY. Go in this order, and to the witness only when the last old server is erased.' }
    @{ Part = 'ask'; Title = 'Do not delete, ask'; Note = 'Something uses these, or may use them, that the old cluster does not explain. Ask its owner first.' }
    @{ Part = 'support'; Title = 'For Microsoft Support'
        Note = 'This cluster was deployed from Azure. Open a case with Microsoft Support, and name these with their ids. Nothing here says to delete one. ' +
            'The records of its VMs were looked for in its own subscription only.' }
    @{ Part = 'lost'; Title = 'Gone, and it had to stay'
        Note = 'These belong to the new cluster, or to a VM that runs there, and were there when the list was written. Find out who removed them, and why.' }
    @{ Part = 'keep'; Title = 'What stays'; Note = 'These belong to the new cluster, or to a VM that runs there.' }
    @{ Part = 'gone'; Title = 'Gone'; Note = 'Each was read once more, and the same kind of read found what must be there.' })

# In which part of the page an entry stands. $Kind: the kind of the old cluster.
function Get-DownVerifyPart {
    param($Entry, [string]$Kind)
    if ($Entry.State -eq 'gone' -and $Entry.says -eq 'keep' -and $Entry.kind -ne 'dns') { return 'lost' }
    if ($Entry.State -eq 'gone') { return 'gone' }
    if ($Entry.says -eq 'keep') { return 'keep' }
    if ($Entry.State -ne 'there') { return 'unread' }
    if ($Kind -eq 'azure') { return 'support' }
    if ($Entry.says -eq 'remove') { return 'open' }
    if ($Entry.says -eq 'left to you') { return 'you' }
    if ($Entry.says -eq 'not checked') { return 'unread' }
    return 'ask'
}

# One entry as a row of its table: a thing that is gone with who and when, one that is open with its task, every other with its id and the reason.
function Get-DownVerifyRow {
    param($Entry, [string]$Part)
    $row = [ordered]@{ 'What' = "$($script:DownListWords[$Entry.kind]) $(Get-DownListName -Entry $Entry)"; 'Where' = (Get-DownListWhere -Entry $Entry) }
    $when = Get-DownVerifyTime -Text $Entry.goneAt
    if ($Part -eq 'gone') { $row['Removed by'] = $Entry.goneBy; $row['Found gone'] = $when; return [pscustomobject]$row }
    $row['Exact id'] = (@($Entry.id, $Entry.sid, $Entry.address | Where-Object { $_ }) -join ' / ')
    if ($Part -eq 'open') { $row['Task'] = $Entry.task; return [pscustomobject]$row }
    $why = Get-DownListReason -Entry $Entry
    if ($Part -eq 'unread') { $why = (@($Entry.Doubt, $why | Where-Object { $_ } | Select-Object -Unique) -join '; ') }
    $row['Why'] = $why
    $row['Read by task 17.3'] = Get-DownVerifyTime -Text $Entry.readAt
    return [pscustomobject]$row
}

# How many entries stand in each part of the page, and in Yours all that are left to a person.
function Get-DownVerifyCounts {
    param([object[]]$Entries, [string]$Kind)
    $count = @{ all = 0; yours = 0 }
    foreach ($part in $script:DownVerifyParts) { $count[$part.Part] = 0 }
    foreach ($one in @($Entries | Where-Object { $_ })) { $count.all++; $count[(Get-DownVerifyPart -Entry $one -Kind $Kind)]++ }
    $count.yours = $count.you + $count.ask + $count.support
    return $count
}

# A tile with a number, as the other pages have them.
function Get-DownVerifyTile {
    param([string]$Name, [string]$Value, [string]$Text)
    $cells = "<div class=`"k`">$(ConvertTo-PageText $Name)</div><div class=`"v`">$(ConvertTo-PageText $Value)</div>"
    return "<div class=`"tile`">$cells<div class=`"s`">$(ConvertTo-PageText $Text)</div></div>"
}

# Whether the take-down is finished, in sentences: every reason why it is not, each on its own, or that it is.
function Get-DownVerifyStand {
    param([object[]]$Entries, [object[]]$Servers, [string[]]$Doubts, [string]$Kind)
    $open = @($Servers | Where-Object { -not $_.Gone } | ForEach-Object { "$($_.Name): $($_.Why)." })
    $doubts = @($Doubts | Where-Object { $_ } | ForEach-Object { "Not checked: $($_.TrimEnd('.'))." })
    if (@($Servers).Count -eq 0 -and $doubts.Count -eq 0) { $open += 'The list names no server of the old cluster.' }
    $count = Get-DownVerifyCounts -Entries $Entries -Kind $Kind
    if ($count.open -gt 0) { $open += "$($count.open) thing(s) are still there for a task of step 17." }
    if ($count.unread -gt 0) { $open += "$($count.unread) thing(s) were not checked." }
    if ($count.lost -gt 0) { $open += "$($count.lost) thing(s) of the new cluster are gone, and had to stay." }
    if ($Kind -eq 'azure') { $open += 'This cluster was deployed from Azure: Microsoft Support first.' }
    $open += $doubts
    if ($open.Count -gt 0) { return @('THE TAKE-DOWN IS NOT FINISHED.') + $open }
    $text = 'Every old server is cleared, and nothing on the list is left for a task of step 17.'
    if ($count.yours -gt 0) { $text += " $($count.yours) thing(s) are left to you." }
    return @($text)
}
