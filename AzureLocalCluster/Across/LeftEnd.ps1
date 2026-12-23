# The end of a move that an earlier run of step 16 began and did not end (Across/Left.ps1): when its entry in the record
# is closed, and with which words. It is closed by itself once nothing is left of the move but old disk files, which are
# named then, as task V.7 names those that it leaves. What only a person can know closes it by an answer: that the VM was
# deleted, or is to stay off. An entry that nobody can close would be said for ever, and then nobody reads it any more: so
# the question also comes for a cluster that does not answer any more. It does not come for a VM that is registered twice:
# nothing about that is settled. Nothing is changed for the VM here.

# What a yes and a no to that question mean.
$script:AcrossEndedWords = @('Yes: its entry in the record is closed, and no run and no page names it again. Nothing else is changed.',
    'No (Enter): the VM is still to be moved, started or put back, or you do not know.')
# What an entry of version 2.7.0 leaves to a person: it does not say what the old role carried.
$script:AcrossOnlyName = ('only the name of its old cluster role was noted: look at the priority, the preferred owners, the anti-affinity and the ' +
    'failover settings of its role')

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

# What the cluster role that the VM has now lacks of what its old one carried, or all that the old one carried when the new
# one cannot be read, or '': the record alone holds that, and with its entry closed nobody says it any more. An entry of an
# earlier version holds only the name of the role. Not after a later run of the step: that run said it.
function Get-AcrossLeftNotSet {
    param($Scan, $Now)
    if ($Now.Later -or -not $Now.Node -or -not "$($Now.Entry.role)") { return '' }
    if (-not $Now.Entry.group) { return $script:AcrossOnlyName }
    $cluster = @(@($Scan.From, $Scan.To) | Where-Object { @($_.Nodes | ForEach-Object { "$($_.Name)" }) -contains "$($Now.Node.Name)" })[0]
    $role = Get-MoveRoleState -Cluster "$($cluster.Address)" -Id "$($Now.Entry.id)" -Vm $Now.Vm
    if ("$($role.State)" -ne 'role') { return "its old cluster role carried: $(Get-MoveGroupCarries -Group $Now.Entry.group)" }
    $items = @(Get-MoveNotSetItems -Old $Now.Entry.group -New $role.Group)
    if ($items.Count -eq 0) { return '' }
    $text = "to be set again on its role by hand: $($items -join ', ')"
    if ($Now.At -ne 'destination' -or @($Now.Entry.group.preferred | Where-Object { $_ }).Count -eq 0) { return $text }
    return "$text (the old owners are nodes of $($Now.Entry.fromCluster))"
}

# How the entry of a move ends of which nothing is left, for the record: where the VM is, where its old disk files are or
# may be, and what is to be set again on its role ($Set).
function Get-AcrossLeftResult {
    param($Now, [string[]]$Kept, [string]$Set)
    $entry = $Now.Entry
    $text = "cut off; nothing of it is left: it is $(Get-MoveWhereText -Where $Now.Where)"
    if (Get-AcrossOldSaid -Now $Now) {
        $old = "its old disk files may still lie in $($entry.fromFolder) on $($entry.fromNode)"
        if ($Kept.Count -gt 0) { $old = "its old disk files stay on $($entry.fromNode): $($Kept -join '; ')" }
        $text = "cut off once it was moved: it is $(Get-MoveWhereText -Where $Now.Where); $old"
    }
    if ($Set) { $text += "; $Set" }
    return $text
}

# Closes the entry of a move of which nothing is left, and says so in one line, with what is still to be done by hand. A
# record that cannot be written leaves the entry open, and the line says that.
function Close-AcrossLeft {
    param($Scan, $Now, [string]$Head)
    $old = Get-AcrossOldSaid -Now $Now
    $set = Get-AcrossLeftNotSet -Scan $Scan -Now $Now
    $kept = @($Now.Old | Where-Object { $_ } | ForEach-Object { $_.Path })
    $rest = 'nothing of that move is left'
    if ($old) { $rest = 'nothing else of that move is left' }
    $Now.Closed = [bool](Close-AcrossEntry -Entry $Now.Entry -Result (Get-AcrossLeftResult -Now $Now -Kept $kept -Set $set) -Kept $kept)
    $end = 'its entry in the record is closed'
    if (-not $Now.Closed) { $end = 'its entry in the record stays open' }
    if ($set) { $end += ". $($set.Substring(0, 1).ToUpperInvariant())$($set.Substring(1))" }
    Write-Line 'WARN' "$Head It is $(Get-MoveWhereText -Where $Now.Where) now, and ${rest}: $end. $old".TrimEnd()
}

# Asks for each move that is still open after it was said whether it is settled as it is, and closes the entry after a
# yes. Enter is no. Not asked for a VM that is registered twice. Task 16.2 is left out in a session that cannot ask.
function Confirm-AcrossLeftEnded {
    param($Scan)
    foreach ($now in @($Scan.Left | Where-Object { $_ -and -not $_.Closed -and ($_.At -ne 'other' -or -not $_.Later) })) {
        if (@(Get-MovePlaces -Where $now.Where).Count -gt 1) { continue }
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

# The same question before task 16.2 ends because a cluster ($Name) cannot be read: for each move to it or from it that an
# earlier run left open. A cluster that was taken down never answers again, and its moves would stay open for ever.
function Confirm-AcrossLeftUnread {
    param([string]$Name)
    $short = ("$Name" -split '\.')[0]
    $open = @(Get-MovesCutOff -Moves @((Read-AcrossRecord).Moves) | Where-Object { -not $_.Later })
    $left = @()
    foreach ($entry in @($open | ForEach-Object { $_.Entry } | Where-Object { @("$($_.fromCluster)", "$($_.toCluster)") -contains $short })) {
        Write-Line 'WARN' ("An earlier run began to move $($entry.name) from $($entry.fromNode) to $($entry.toNode) on $($entry.startedAt) and did " +
            "not end. $short could not be read now, so this step cannot say what is left of it.")
        $left += @{ Entry = $entry; Later = $false; Closed = $false; At = 'other'; Where = $null; Old = @() }
    }
    Confirm-AcrossLeftEnded -Scan @{ Left = $left }
}
