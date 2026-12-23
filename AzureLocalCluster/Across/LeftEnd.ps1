# The end of a move that an earlier run of step 16 began and did not end (Across/Left.ps1): when its entry in the record
# is closed, and with which words. It is closed by itself once nothing is left of the move but old disk files, which are
# named then, as task V.7 names those that it leaves. What only a person can know closes it by an answer: that the VM was
# deleted, or is to stay off. An entry that nobody can close would be said for ever, and then nobody reads it any more.
# Nothing is changed for the VM here.

# What a yes and a no to that question mean.
$script:AcrossEndedWords = @('Yes: its entry in the record is closed, and no run and no page names it again. Nothing else is changed.',
    'No (Enter): the VM is still to be moved, started or put back, or you do not know.')

# The old disk files of a VM that had reached the other cluster when its run was cut off, as they are now on the node that
# it came from ($From): those that are there, or that could not be looked at. None after a later run of the step: that run
# asked for them (task V.7).
function Get-AcrossLeftOld {
    param($Now, $From)
    if ($Now.Later -or $Now.At -ne 'destination') { return }
    foreach ($path in @($Now.Entry.disks | Where-Object { $_ })) {
        $state = 'unread'
        if ($From) { $state = "$((Get-MoveKeptFile -Fqdn "$($From.Fqdn)" -Path "$path").State)" }
        if ($state -ne 'gone') { @{ Path = "$path"; State = $state } }
    }
}

# These files as a sentence, or '' when none is left. An entry of an earlier version does not name them.
function Get-AcrossOldSaid {
    param($Now)
    $entry = $Now.Entry
    if ($Now.Later -or $Now.At -ne 'destination') { return '' }
    $see = 'once you have seen the VM work'
    if (@($entry.disks | Where-Object { $_ }).Count -eq 0) {
        return "Its old disk files may still lie in $($entry.fromFolder) on $($entry.fromNode): look there $see."
    }
    $old = @($Now.Old | Where-Object { $_ })
    if ($old.Count -eq 0) { return '' }
    $are = 'are still'
    if (@($old | Where-Object { $_.State -eq 'unread' }).Count -gt 0) { $are = 'could not be looked at, and may still be' }
    return "Its old disk files $are on $($entry.fromNode): $(@($old | ForEach-Object { $_.Path }) -join '; '). Delete them $see."
}

# Closes the entry of a move of which nothing is left, and says so in one line. A record that cannot be written leaves the
# entry open, and the line says that.
function Close-AcrossLeft {
    param($Now, [string]$Head)
    $where = Get-MoveWhereText -Where $Now.Where
    $old = Get-AcrossOldSaid -Now $Now
    $kept = @($Now.Old | Where-Object { $_ } | ForEach-Object { $_.Path })
    $result = "cut off; nothing of it is left: it is $where"
    $rest = 'nothing of that move is left'
    if ($old) { $rest = 'nothing else of that move is left' }
    if ($kept.Count -gt 0) { $result = "cut off once it was moved: it is $where; its old disk files stay on $($Now.Entry.fromNode): $($kept -join '; ')" }
    $Now.Closed = [bool](Close-AcrossEntry -Entry $Now.Entry -Result $result -Kept $kept)
    $end = 'its entry in the record is closed'
    if (-not $Now.Closed) { $end = 'its entry in the record stays open' }
    Write-Line 'WARN' "$Head It is $where now, and ${rest}: $end. $old".TrimEnd()
}

# Asks for each move that is still open after it was said whether it is settled as it is, and closes the entry after a
# yes. Enter is no. Task 16.2 is left out in a session that cannot ask.
function Confirm-AcrossLeftEnded {
    param($Scan)
    foreach ($now in @($Scan.Left | Where-Object { $_ -and -not $_.Closed -and ($_.At -ne 'other' -or -not $_.Later) })) {
        $entry = $now.Entry
        $ask = "Is the move of $($entry.name) that began on $($entry.startedAt) settled as it is?"
        if (-not (Read-YesNo -Question $ask -Why $script:AcrossEndedWords)) { continue }
        $said = ''
        if ($now.At -ne 'other') { $said = ": $(Get-AcrossLeftSaid -Now $now)" }
        $kept = @($now.Old | Where-Object { $_ } | ForEach-Object { $_.Path })
        $now.Closed = [bool](Close-AcrossEntry -Entry $entry -Result "cut off; settled by an answer$said" -Kept $kept)
        if ($now.Closed) { Write-Line 'OK' "The entry of $($entry.name) in the record is closed." }
    }
}
