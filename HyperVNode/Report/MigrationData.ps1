# The data of the migration report (phase 6): one row for every entry of the record of the moves,
# and what this server knows now about each of those VMs. It reads the record and this server only:
# no other server is asked, and nothing is changed.

# The disk files of a VM on this server, added up in bytes. A file that cannot be read counts as 0.
function Get-MigrationDiskBytes {
    param($Vm)
    $sum = [double]0
    foreach ($drive in @(Get-VMHardDiskDrive -VM $Vm -ErrorAction SilentlyContinue | Where-Object { $_ -and "$($_.Path)" })) {
        try { $sum += [double](Get-Item -LiteralPath "$($drive.Path)" -ErrorAction Stop).Length } catch { $null = $_ }
    }
    return $sum
}

# What this server knows now about one VM of the record, by its id:
#   Here    it is registered on this server
#   State, Beat, Start   its state, its heartbeat and its automatic start action as Hyper-V says them
#   Bytes   its disk files on this server, added up
#   Why     why this server could not be read ('' when it was read)
function Get-MigrationNow {
    param([string]$Id)
    $now = @{ Here = $false; State = ''; Beat = ''; Start = ''; Bytes = [double]0; Why = '' }
    try { $vm = Get-MoveVM -Id $Id -Fqdn '' }
    catch { $now.Why = Get-MoveErrorLine $_; return $now }
    if (-not $vm) { return $now }
    $now.Here = $true
    $now.State = "$($vm.State)"; $now.Beat = "$($vm.Heartbeat)"; $now.Start = "$($vm.AutomaticStartAction)"
    $now.Bytes = Get-MigrationDiskBytes -Vm $vm
    return $now
}

# True for an entry that says the VM arrived: moved, role made, or moved without the cluster's care.
function Test-MigrationMoved {
    param($Entry)
    $result = "$($Entry.result)"
    return ($result -in 'moved', 'role made' -or $result -like 'moved, without*')
}

# True for a move of a test VM (the proof of the path), which is no workload: the move of the test VM
# that the proof made in the cluster, or a trip of this server's test VM in a proof of an earlier version.
function Test-MigrationTrip {
    param($Entry)
    return ("$($Entry.way)" -like 'test *' -or $Entry.test -eq $true)
}

# The rows of the report from the record, in the order the moves were made. Each row:
#   Entry   the entry of the record
#   Moved   the entry says the VM arrived
#   Last    it is the last entry of its VM: only that row says where the VM is now
#   Now     what this server knows about the VM (Set-MigrationNow fills it)
function Get-MigrationData {
    param($Record)
    $rows = @($Record.Moves | Where-Object { $_ } | ForEach-Object { @{ Entry = $_; Moved = (Test-MigrationMoved -Entry $_); Last = $false; Now = $null } })
    $last = @{}
    foreach ($row in $rows) { $last["$($row.Entry.id)"] = $row }
    foreach ($row in @($last.Values)) { $row.Last = $true }
    $moved = @($rows | Where-Object { $_.Moved })
    $work = @($moved | Where-Object { -not (Test-MigrationTrip -Entry $_.Entry) })
    return @{ Rows = $rows; Moved = $moved; Other = @($rows | Where-Object { -not $_.Moved }); Work = $work
        Vms = @($work | ForEach-Object { "$($_.Entry.id)" } | Select-Object -Unique); Proof = $Record.Proof
        Made = (Get-TimeStamp); Computer = "$env:COMPUTERNAME"; Unread = '' }
}

# Reads this server once for every VM of the rows and notes it on each row. Unread keeps the reason
# when this server could not be read.
function Set-MigrationNow {
    param($Data)
    $seen = @{}
    foreach ($row in @($Data.Rows)) {
        $id = "$($row.Entry.id)"
        if (-not $seen.ContainsKey($id)) { $seen[$id] = Get-MigrationNow -Id $id }
        $row.Now = $seen[$id]
        if ($row.Now.Why -and -not $Data.Unread) { $Data.Unread = "$($row.Now.Why)" }
    }
    $Data.Here = @($seen.Keys | Where-Object { $seen[$_].Here }).Count
    $Data.Read = $seen.Count
}

# The time a VM was away, from seconds: 04:54, or 1:02:07 from an hour on.
function Format-MigrationAway {
    param($Seconds)
    $s = [int]$Seconds
    if ($s -ge 3600) { return ('{0}:{1:00}:{2:00}' -f [int][math]::Floor($s / 3600), [int][math]::Floor(($s % 3600) / 60), ($s % 60)) }
    return ('{0:00}:{1:00}' -f [int][math]::Floor($s / 60), ($s % 60))
}

# Where the VM of a row is now, in words, and how sure that is: @{ Text; Kind } with Kind ok, info
# or warn. Only the last row of a VM says it; an earlier row points to the later one.
function Get-MigrationNowText {
    param($Row)
    $entry = $Row.Entry
    if (-not $Row.Last) { return @{ Text = 'moved again later: see its last row'; Kind = 'info' } }
    $now = $Row.Now
    if (-not $now -or $now.Why) { return @{ Text = "this server could not be read ($($now.Why))"; Kind = 'warn' } }
    $toHere = ("$($entry.way)" -in 'to this server', 'test back')
    if ($now.Here) {
        $text = "on this server, $($now.State)"
        if ($now.Beat -like 'Ok*') { $text += ', it answers (heartbeat)' }
        if ($Row.Moved -and -not $toHere) { return @{ Text = "$text, although the record says it went to $($entry.to)"; Kind = 'warn' } }
        return @{ Text = $text; Kind = 'ok' }
    }
    if ($Row.Moved -and $toHere) { return @{ Text = 'NOT on this server now, although the record says it came here: look for it'; Kind = 'warn' } }
    if ($Row.Moved) { return @{ Text = "not on this server: the record says it went to $($entry.to) (that server was not asked)"; Kind = 'info' } }
    return @{ Text = "not on this server; the record names $($entry.from) as its source (that server was not asked)"; Kind = 'info' }
}

# What to look at after a move, from the record and from this server: one sentence each.
function Get-MigrationNotes {
    param($Row)
    $entry = $Row.Entry
    $notes = @()
    if ("$($entry.result)" -like 'moved, without*') { $notes += "$($entry.result)" }
    if ("$($entry.note)") { $notes += "$($entry.note)" }
    if ("$($entry.net)" -eq 'no answer after the move') { $notes += 'it answered a ping before the move and not after it: look at its network' }
    if ("$($entry.net)" -eq 'not checked') { $notes += 'its network was not checked (it answered no ping before the move)' }
    $now = $Row.Now
    if ($Row.Last -and $now -and $now.Here -and $now.State -eq 'Running' -and $now.Start -eq 'Nothing') {
        $notes += 'it does not start by itself when this server restarts (its automatic start action is Nothing)'
    }
    if ($entry.group -and "$($entry.way)" -eq 'to this server' -and $Row.Moved) {
        $notes += "it had the cluster role '$($entry.group.name)': on this server no cluster restarts or moves it"
    }
    $kept = @($entry.kept | Where-Object { $_ })
    if ($kept.Count -gt 0 -and "$($entry.keptGone)") { $notes += "old files kept at the source ($($entry.from)) were removed on $($entry.keptGone)" }
    elseif ($kept.Count -gt 0) { $notes += "old files kept at the source ($($entry.from)): $($kept -join '; '). Phase 5 removes them when you choose it" }
    return $notes
}
