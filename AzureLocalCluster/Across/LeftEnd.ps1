# The end of a move that an earlier run of step 16 began and did not end (Across/Left.ps1): when its entry in the record
# is closed, and with which words. It is closed by itself once nothing is left of the move but old disk files, which are
# named then, as task V.7 names those that it leaves. What only a person can know closes it by an answer: that the VM was
# deleted, or is to stay off. A VM whose move is closed is offered like any other: so the question comes only when it is known
# where the VM is. It does not come while a node was not asked, nor for a VM that is registered twice: the VM would be moved
# again, and could run twice. A node that is gone for good is taken out of its cluster, and then nobody waits for it. For a
# cluster that does not answer any more the question comes in words of its own, or its moves would stay open for ever: what
# runs there, only a person can know then. Nothing is changed for the VM here.

# What a yes and a no to that question mean.
$script:AcrossEndedWords = @('Yes: its entry in the record is closed, and no run and no page names it again. Nothing else is changed: the VM is one like',
    'any other then, and it can be moved again.', 'No (Enter): the VM is still to be moved, started or put back, or you do not know.')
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

# Where old disk files are said to be: on the node that the VM came from, or, once that server is no running node of its cluster (Lost), on
# that cluster: its volumes hold them, and any node that is up shows them.
function Get-AcrossOldPlace {
    param($Now)
    if ("$($Now.Lost)") { return "$($Now.Entry.fromCluster)" }
    return (Get-AcrossEnd -Now $Now -End 'From')
}

# These files as a sentence, with what may be done with them, or '' when none is left. An entry of an earlier version does not name them.
function Get-AcrossOldSaid {
    param($Now)
    $entry = $Now.Entry
    if ($Now.Later -or $Now.At -ne 'destination') { return '' }
    $see = 'once you have seen the VM work'
    $on = Get-AcrossOldPlace -Now $Now
    if ("$($Now.Lost)") { $see += ", through a node that $on shows as up, and not through $($entry.fromNode): $($Now.Lost)" }
    if (@($entry.disks | Where-Object { $_ }).Count -eq 0) {
        return "Its old disk files may still lie in $($entry.fromFolder) on ${on}: look there $see."
    }
    $old = @($Now.Old | Where-Object { $_ })
    if ($old.Count -eq 0) { return '' }
    $paths = @($old | ForEach-Object { $_.Path }) -join '; '
    if (@($old | Where-Object { $_.State -eq 'unread' }).Count -gt 0) {
        return "Its old disk files could not be looked at, and may still be on ${on}: $paths. Look there $see."
    }
    return "Its old disk files are still on ${on}: $paths. $(Get-AcrossOldUseSaid -Now $Now -See $see)"
}

# What may be done with old disk files that are still there, as a sentence. A person deletes them by hand after reading it: so it is
# said only when no VM of that cluster uses one of them (as its disk, or as a disk that its own stands on), and when that is known.
# $See: when, and through which nodes, as Get-AcrossOldSaid says it.
function Get-AcrossOldUseSaid {
    param($Now, [string]$See)
    $use = $Now.OldUse
    if (@($use.Vms | Where-Object { $_ }).Count -gt 0) { return "$(Get-AcrossUserText -Vms $use.Vms) still uses one of them: delete none of them." }
    $dark = @(@($use.Dark) + @($use.Held) | Where-Object { $_ })
    if ($dark.Count -gt 0) { return "Whether a VM still uses them is not known: $($dark -join '; '). Delete none of them before you know." }
    return "No VM of $($Now.Entry.fromCluster) uses them. Delete them $See."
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

# That text as the start of a sentence.
function Get-AcrossSetSaid {
    param($Now)
    return "$("$($Now.Set)".Substring(0, 1).ToUpperInvariant())$("$($Now.Set)".Substring(1))"
}

# How the entry of a move ends of which nothing is left, for the record: where the VM is, where its old disk files are or
# may be, and what is to be set again on its role.
function Get-AcrossLeftResult {
    param($Now, [string[]]$Kept)
    $entry = $Now.Entry
    $text = "cut off; nothing of it is left: it is $(Get-MoveWhereText -Where $Now.Where)"
    if (Get-AcrossOldSaid -Now $Now) {
        $on = Get-AcrossOldPlace -Now $Now
        $old = "its old disk files may still lie in $($entry.fromFolder) on $on"
        if ($Kept.Count -gt 0) { $old = "its old disk files stay on ${on}: $($Kept -join '; ')" }
        $text = "cut off once it was moved: it is $(Get-MoveWhereText -Where $Now.Where); $old"
    }
    if ($Now.Set) { $text += "; $($Now.Set)" }
    return $text
}

# Closes the entry of a move of which nothing is left, and says so in one line, with what is still to be done by hand. A
# record that cannot be written leaves the entry open, and the line says that.
function Close-AcrossLeft {
    param($Now, [string]$Head)
    $old = Get-AcrossOldSaid -Now $Now
    $kept = @($Now.Old | Where-Object { $_ } | ForEach-Object { $_.Path })
    $rest = 'nothing of that move is left'
    if ($old) { $rest = 'nothing else of that move is left' }
    $Now.Closed = [bool](Close-AcrossEntry -Entry $Now.Entry -Result (Get-AcrossLeftResult -Now $Now -Kept $kept) -Kept $kept)
    $end = 'its entry in the record is closed'
    if (-not $Now.Closed) { $end = 'its entry in the record stays open' }
    if ($Now.Set) { $end += ". $(Get-AcrossSetSaid -Now $Now)" }
    Write-Line 'WARN' "$Head It is $(Get-MoveWhereText -Where $Now.Where) now, and ${rest}: $end. $old".TrimEnd()
}

# Asks whether the move of an entry is settled, and closes the entry after a yes; $Said goes into its result, with the old disk
# files that are still there ($Kept). Enter is no. Returns whether the entry is closed now.
function Confirm-AcrossSettled {
    param($Entry, [string]$Ask, [string[]]$Why, [string]$Said, [string[]]$Kept = @())
    if (-not (Read-YesNo -Question $Ask -Why $Why)) { return $false }
    if (-not (Close-AcrossEntry -Entry $Entry -Result "cut off; settled by an answer: $Said" -Kept $Kept)) { return $false }
    Write-Line 'OK' "The entry of $($Entry.name) in the record is closed."
    return $true
}

# Asks that for each move that is still open after it was said, when it is known where its VM is (Known: Across/Left.ps1). Task 16.2 is
# left out in a session that cannot ask.
function Confirm-AcrossLeftEnded {
    param($Scan)
    foreach ($now in @($Scan.Left | Where-Object { $_ -and -not $_.Closed -and $_.Known })) {
        $said = Get-AcrossLeftSaid -Now $now
        if ($now.Set) { $said += "; $($now.Set)" }
        $kept = @($now.Old | Where-Object { $_ } | ForEach-Object { $_.Path })
        $ask = "Is the move of $($now.Entry.name) that began on $($now.Entry.startedAt) settled as it is?"
        $now.Closed = Confirm-AcrossSettled -Entry $now.Entry -Ask $ask -Why $script:AcrossEndedWords -Said $said -Kept $kept
    }
}

# The same before task 16.2 ends because a cluster cannot be read ($Name: the cluster, or a node of it): for each move to it or
# from it that an earlier run left open. A cluster that was taken down never answers again, and its moves would stay open for
# ever. Nobody but a person knows what runs there: the question says so. The name of a node asks for both clusters of the move: a server of
# that name can be in either.
function Confirm-AcrossLeftUnread {
    param([string]$Name)
    $short = ("$Name" -split '\.')[0]
    foreach ($entry in @(Get-MovesCutOff -Moves @((Read-AcrossRecord).Moves) | Where-Object { -not $_.Later } | ForEach-Object { $_.Entry })) {
        $both = @("$($entry.fromCluster)", "$($entry.toCluster)")
        $meant = @($both | Where-Object { $_ -eq $short })
        if ($meant.Count -eq 0 -and @("$($entry.fromNode)", "$($entry.toNode)") -contains $short) { $meant = $both }
        if ($meant.Count -eq 0) { continue }
        $cluster = $meant -join ' or '
        $move = "from $(Get-AcrossEnd -Now @{ Entry = $entry } -End 'From') to $(Get-AcrossEnd -Now @{ Entry = $entry } -End 'To')"
        Write-Line 'WARN' ("An earlier run began to move $($entry.name) $move on $($entry.startedAt) and did not end. " +
            "$cluster could not be read now, so this step cannot say what is left of it.")
        $why = @("Yes: $cluster is gone, or you have looked there. The entry in the record is closed, and this step offers the VM again.",
            "No (Enter): $cluster comes back, or you do not know. One VM must never run twice.")
        $ask = "Is it certain that $($entry.name) does not run on $cluster, and is that move settled?"
        $null = Confirm-AcrossSettled -Entry $entry -Ask $ask -Why $why -Said "$cluster could not be read"
    }
}
