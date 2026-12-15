# The record of the moves: HyperV-Node.moves.json next to the script. It says whether the path is
# proven, and for every VM that moved where it came from (its folder, its cluster role, its cards),
# so that the way back knows. It is a note, not the truth: every run reads the servers again. And
# it steers later runs, so nothing in it is taken as it stands: every name, id and path is checked
# when the record is read, and what does not fit is left out. A record that cannot be read is never
# taken for an empty one and never written over.

# The four ways a VM goes. An entry of another way is not read.
$script:MoveWays = @('test to the cluster', 'test back', 'to this server', 'to the cluster')

function Get-MoveRecordPath {
    return (Get-OutputPath -Name 'HyperV-Node.moves.json')
}

# A text of the record as it is kept: a text of at most $Max characters, shown clean (a control
# character becomes a question mark). Anything else, a number or a list too, gives ''.
function Get-RecordText {
    param($Value, [int]$Max = 200)
    if ($Value -isnot [string] -or $Value.Length -gt $Max) { return '' }
    return (ConvertTo-ShownText $Value)
}

# A computer name of the record (short or full), or '' when the text is none.
function Get-RecordComputer {
    param($Value)
    $name = Get-RecordText -Value $Value -Max 253
    if (Test-MoveComputer -Name $name) { return $name }
    return ''
}

# An account of the record as Windows names it (DOMAIN\name), or '' when the text is none.
function Get-RecordAccount {
    param($Value)
    $name = Get-RecordText -Value $Value -Max 120
    if ($name -match '\A[^\\?]{1,60}\\[^\\?]{1,60}\z') { return $name }
    return ''
}

# A folder path of the record, or '' when Test-MoveFolderPath does not take it.
function Get-RecordFolder {
    param($Value)
    $path = Get-RecordText -Value $Value -Max 240
    if (Test-MoveFolderPath -Path $path) { return $path }
    return ''
}

# A time of the record as the wizard writes it (2026-12-08 09:41 UTC+01:00; an older record has no zone),
# or '' when it holds anything else.
function Get-RecordStamp {
    param($Value)
    $text = Get-RecordText -Value $Value -Max 32
    if ($text -match '\A[0-9][0-9 :.-]{0,31}( UTC[+-][0-9]{2}:[0-9]{2})?\z') { return $text }
    return ''
}

# A whole number of the record (digits only, at most $Digits of them), or $Default.
function Get-RecordNumber {
    param($Value, [int]$Digits = 7, $Default = 0)
    if ($Value -is [bool] -or "$Value" -notmatch "\A\d{1,$Digits}\z") { return $Default }
    return [int]"$Value"
}

# One card of an entry: its name, its MAC address (twelve hex digits, written without separators),
# the switch it was on before the move and the switch it is on after it, whether its MAC address is
# dynamic, and its VLAN in words. $null without a MAC address.
function ConvertTo-MoveCard {
    param($Card)
    $mac = (Get-RecordText -Value $Card.mac -Max 17) -replace '[-:]', ''
    if ($mac -notmatch '\A[0-9A-Fa-f]{12}\z') { return $null }
    $vlan = Get-RecordText -Value $Card.vlan -Max 20
    if ($vlan -notmatch '\A(VLAN \d{1,4}|untagged|trunk|not read|)\z') { $vlan = '' }
    return [ordered]@{ name = (Get-RecordText $Card.name); mac = $mac.ToUpperInvariant(); was = (Get-RecordText $Card.was)
        now = (Get-RecordText $Card.now); dynamic = ($Card.dynamic -is [bool] -and $Card.dynamic); vlan = $vlan }
}

# The cluster role of an entry: its name (at most 200 characters; it goes to the cluster only as the
# value of -Name), its priority, its preferred owners (computer names), its anti-affinity classes,
# its failover threshold and period and its failback. $null when the entry names none that fits.
function ConvertTo-MoveGroup {
    param($Group)
    $name = Get-RecordText -Value $Group.name
    if (-not $name) { return $null }
    $owners = @(@($Group.preferred) | ForEach-Object { Get-RecordComputer $_ } | Where-Object { $_ })
    $classes = @(@($Group.antiAffinity) | ForEach-Object { Get-RecordText $_ } | Where-Object { $_ })
    return [ordered]@{ name = $name; priority = (Get-RecordNumber $Group.priority 5); preferred = $owners; antiAffinity = $classes
        failoverThreshold = (Get-RecordText $Group.failoverThreshold 20); failoverPeriod = (Get-RecordText $Group.failoverPeriod 20)
        autoFailback = (Get-RecordText $Group.autoFailback 20) }
}

# Hyper-V's answer for the clustered test VM (step T.4): @{ ids; error } with the message ids as
# numbers and the first line of an error, or $null when the value holds none.
function ConvertTo-MoveClustered {
    param($Value)
    if ($null -eq $Value -or $Value -is [string] -or $Value -is [ValueType]) { return $null }
    $ids = @(@($Value.ids) | Where-Object { $_ -isnot [bool] -and "$_" -match '\A\d{1,6}\z' } | ForEach-Object { [int]"$_" })
    return [ordered]@{ ids = $ids; error = (Get-RecordText -Value $Value.error -Max 300) }
}

# The note that repairing Hyper-V's report changed a running VM on a cluster: @{ cluster; node; at },
# or $null.
function ConvertTo-MoveRepair {
    param($Value)
    if ($null -eq $Value) { return $null }
    $cluster = Get-RecordComputer $Value.cluster
    if (-not $cluster) { return $null }
    return [ordered]@{ cluster = $cluster; node = (Get-RecordComputer $Value.node); at = (Get-RecordStamp $Value.at) }
}

# The care fields of an entry: what the cluster did with the test VM (only on the trip 'test to the
# cluster'): care proven, skipped, failed or '', careWhy, and Hyper-V's answer (clustered).
function Get-MoveEntryCare {
    param($Entry)
    $care = Get-RecordText -Value $Entry.care -Max 10
    if (@('proven', 'skipped', 'failed') -cnotcontains $care) { $care = '' }
    return @{ care = $care; careWhy = (Get-RecordText -Value $Entry.careWhy -Max 300); clustered = (ConvertTo-MoveClustered -Value $Entry.clustered) }
}

# One entry of the record as it is kept, every field checked. $null when the entry does not fit: its
# id is no GUID, or its way is none of the four. A field that does not fit is left empty. kept: the
# old disk files a move by copy left at the source (Get-RecordKept); keptGone: when they were removed;
# test: the entry is the move of the test VM of the proof of the path.
function ConvertTo-MoveEntry {
    param($Entry)
    if ($null -eq $Entry) { return $null }
    $id = ConvertTo-MoveId -Id (Get-RecordText -Value $Entry.id -Max 40)
    $way = Get-RecordText -Value $Entry.way -Max 40
    if (-not $id -or $script:MoveWays -cnotcontains $way) { return $null }
    $words = @{}
    foreach ($key in 'state', 'startAction') {
        $words[$key] = Get-RecordText -Value $Entry.$key -Max 30
        if ($words[$key] -notmatch '\A[A-Za-z]*\z') { $words[$key] = '' }
    }
    $net = Get-RecordText -Value $Entry.net -Max 30
    if (@('answered', 'no answer after the move', 'not checked') -cnotcontains $net) { $net = '' }
    $care = Get-MoveEntryCare -Entry $Entry
    return [ordered]@{ at = (Get-RecordStamp $Entry.at); vm = (Get-RecordText $Entry.vm); id = $id; way = $way
        from = (Get-RecordComputer $Entry.from); to = (Get-RecordComputer $Entry.to); folder = (Get-RecordFolder $Entry.folder)
        fromFolder = (Get-RecordFolder $Entry.fromFolder); state = $words.state; startAction = $words.startAction
        startDelay = (Get-RecordNumber $Entry.startDelay 5 ''); live = (Get-RecordStamp $Entry.live)
        group = (ConvertTo-MoveGroup -Group $Entry.group); cards = @(@($Entry.cards) | ForEach-Object { ConvertTo-MoveCard -Card $_ } | Where-Object { $_ })
        result = (Get-RecordText -Value $Entry.result -Max 300); note = (Get-RecordText -Value $Entry.note -Max 300)
        seconds = (Get-RecordNumber $Entry.seconds 7); net = $net; care = $care.care; careWhy = $care.careWhy; clustered = $care.clustered
        method = (ConvertTo-MoveMethod -Value $Entry.method); kept = @(Get-RecordKept -Value $Entry.kept); keptGone = (Get-RecordStamp $Entry.keptGone)
        test = ($Entry.test -eq $true) }
}

# The proof of the record as it is kept, or $null: the cluster and the node must be computer names.
#   care      proven (the cluster let the running test VM go and this server gave it its role back),
#             skipped (the care steps were not done; also for a care that the record does not name),
#             failed (careWhy says why)
#   clustered what Hyper-V answered for the test VM while the cluster cared for it (step T.4)
#   method    how this pair of servers moves VMs, as the proof found it: live or copy
#   vmId      the id of the test VM that made the trip ('' in a record written before it was kept)
#   by        the account that made the proof ('' in a record written before it was kept)
function ConvertTo-MoveProof {
    param($Proof)
    if ($null -eq $Proof) { return $null }
    $cluster = Get-RecordComputer $Proof.cluster
    $node = Get-RecordComputer $Proof.node
    if (-not $cluster -or -not $node) { return $null }
    $care = Get-RecordText -Value $Proof.care -Max 10
    if (@('proven', 'skipped', 'failed') -cnotcontains $care) { $care = 'skipped' }
    return [ordered]@{ cluster = $cluster; node = $node; at = (Get-RecordStamp $Proof.at); care = $care
        careWhy = (Get-RecordText -Value $Proof.careWhy -Max 300); clustered = (ConvertTo-MoveClustered -Value $Proof.clustered)
        method = (ConvertTo-MoveMethod -Value $Proof.method); vmId = (ConvertTo-MoveId -Id "$($Proof.vmId)"); by = (Get-RecordAccount $Proof.by) }
}

# Reads the record. Returns @{ Proof; Moves; Repair; State; Path; Why; Computer }. State:
#   none    no file: an empty record
#   other   another computer wrote it (Computer names it): an empty record
#   ok      read: Proof is $null while the path is not proven, Moves the entries in the order they
#           were written, Repair the note of a repair that changed a running VM, Copies the marks of
#           the moves by copy (Move/CopyMark.ps1)
#   broken  it cannot be read (Why: the first line): never taken for an empty record
# It writes no line: the phase does.
function Read-MoveRecord {
    $path = Get-MoveRecordPath
    $record = @{ Proof = $null; Moves = @(); Repair = $null; Copies = @(); State = 'none'; Path = $path; Why = ''; Computer = '' }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $record }
    try { $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { $record.State = 'broken'; $record.Why = Get-MoveErrorLine $_; return $record }
    if ($saved -isnot [System.Management.Automation.PSCustomObject]) { $record.State = 'broken'; $record.Why = 'it holds no record'; return $record }
    $record.Computer = Get-RecordText -Value $saved._computer -Max 253
    if ("$($saved._computer)" -ne "$env:COMPUTERNAME") { $record.State = 'other'; return $record }
    $record.State = 'ok'
    $record.Proof = ConvertTo-MoveProof -Proof $saved.proof
    $record.Repair = ConvertTo-MoveRepair -Value $saved.repairUnsafe
    $record.Moves = @(@($saved.moves) | ForEach-Object { ConvertTo-MoveEntry -Entry $_ } | Where-Object { $_ })
    $record.Copies = @(@($saved.copies) | ForEach-Object { ConvertTo-MoveCopyMark -Mark $_ } | Where-Object { $_ })
    return $record
}

# The name of the copy that keeps another computer's record: HyperV-Node.moves.<computer>.json next
# to the record (another-computer when the record names no computer that fits, or a name longer than
# 63 characters, which would make a file name too long), with a number added when that name is taken
# already. A copy is never written over.
function Get-MoveKeepPath {
    param([string]$Path, [string]$Computer)
    $who = 'another-computer'
    if ((Test-MoveComputer -Name $Computer) -and $Computer.Length -le 63) { $who = $Computer }
    $base = $Path -replace '(?i)\.json\z', ''
    for ($n = 1; $n -le 99; $n++) {
        $copy = "$base.$who.json"
        if ($n -gt 1) { $copy = "$base.$who.$n.json" }
        if (-not [System.IO.File]::Exists($copy) -and -not [System.IO.Directory]::Exists($copy)) { return $copy }
    }
    throw "the names for a copy of $Path are all taken"
}

# Keeps the record that another computer wrote (State 'other') before this server writes its own in
# its place: a copy of the file, byte for byte, read back and compared. Once per record (Kept names
# the copy), with an INFO line that says where it is. Throws when the copy cannot be made or does not
# hold what the record holds: the record is then not written over.
function Save-MoveOtherRecord {
    param($Record, [string]$Path)
    if ($Record.State -ne 'other' -or "$($Record.Kept)" -or -not [System.IO.File]::Exists($Path)) { return }
    $who = "$($Record.Computer)"
    if (-not $who) { $who = 'another computer' }
    $copy = Get-MoveKeepPath -Path $Path -Computer "$($Record.Computer)"
    [System.IO.File]::Copy($Path, $copy, $false)
    $was = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($Path))
    if ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes($copy)) -cne $was) {
        throw "the copy $copy of the record that $who wrote does not hold what that record holds"
    }
    $Record.Kept = $copy
    Write-Line 'INFO' "The record of the moves that $who wrote is kept as ${copy}: this server writes its own record in its place."
}

# Cuts the texts of an entry that the record keeps to at most 300 characters (result and note hold
# sentences built from errors): a longer text would be read back as no text at all.
function Limit-MoveEntryTexts {
    param($Entry)
    foreach ($key in 'result', 'note') {
        $text = "$($Entry.$key)"
        if ($text.Length -gt 300) { $Entry.$key = $text.Substring(0, 297) + '...' }
    }
}

# Writes the record: a temp file in the same folder, then it replaces the record, and the record
# before becomes <record>.bak ([System.IO.File]::Replace). The first save, without a record, moves
# the temp file into place. A cut write never leaves a broken record behind. A record that another
# computer wrote is copied first (Save-MoveOtherRecord). Throws when it fails.
function Write-MoveRecordFile {
    param($Record)
    if ($Record.State -eq 'broken') { throw 'the record on disk cannot be read, and it is never written over' }
    $path = Get-MoveRecordPath
    Save-MoveOtherRecord -Record $Record -Path $path
    # A new list, filled here: Windows PowerShell 5.1 writes a list that came out of a function as an object with "value" and "Count".
    $moves = New-Object System.Collections.ArrayList
    foreach ($entry in @($Record.Moves | Where-Object { $_ })) { Limit-MoveEntryTexts -Entry $entry; $null = $moves.Add($entry) }
    $copies = New-Object System.Collections.ArrayList
    foreach ($mark in @($Record.Copies | Where-Object { $_ })) { $null = $copies.Add($mark) }
    $note = 'The moves that phase 5 of Setup-HyperVNode made, and the proof of the path. A note: the servers are read again at every run.'
    $out = [ordered]@{ _note = $note; _computer = "$env:COMPUTERNAME"; proof = $Record.Proof; repairUnsafe = $Record.Repair; moves = $moves.ToArray()
        copies = $copies.ToArray() }
    $temp = "$path.tmp"
    [System.IO.File]::WriteAllText($temp, (ConvertTo-Json -InputObject $out -Depth 6), (New-Object System.Text.UTF8Encoding $false))
    if ([System.IO.File]::Exists($path)) { [System.IO.File]::Replace($temp, $path, "$path.bak") }
    else { [System.IO.File]::Move($temp, $path) }
    $Record.State = 'ok'
}

# Writes the record. Returns $true when it is written. A record that cannot be written is a WARN
# line and never a failed step: the servers are what counts, and every run reads them again.
function Save-MoveRecord {
    param($Record)
    try {
        Write-MoveRecordFile -Record $Record
        return $true
    }
    catch {
        Write-Line 'WARN' ("The record of the moves could not be saved in $(Get-MoveRecordPath) ($(Get-MoveErrorLine $_)). " +
            'The move itself is not touched by that; a later run then knows less about where a VM came from.')
        return $false
    }
}

# Saves an entry before the change it is about, and reads it back: the entry is added (or kept when
# the record holds it already), the record is written, read from the file again, and the entry is
# looked for there (same id, way, result and time). Throws "the record could not be saved in
# <file>: nothing is changed" otherwise: the step then fails before anything is changed, and an
# entry that this call added is taken out of the record in memory again (a later save must not
# write an entry for a change that was never made).
function Save-MoveIntent {
    param($Record, $Entry)
    $path = Get-MoveRecordPath
    $added = (@($Record.Moves | Where-Object { [object]::ReferenceEquals($_, $Entry) }).Count -eq 0)
    if ($added) { Add-MoveEntry -Record $Record -Entry $Entry }
    $why = ''
    try { Write-MoveRecordFile -Record $Record } catch { $why = " ($(Get-MoveErrorLine $_))" }
    if (-not $why) {
        $back = Read-MoveRecord
        $key = "$($Entry.id)|$($Entry.way)|$($Entry.result)|$($Entry.at)"
        $found = @($back.Moves | Where-Object { "$($_.id)|$($_.way)|$($_.result)|$($_.at)" -eq $key })
        if ($back.State -eq 'ok' -and $found.Count -gt 0) { return }
    }
    if ($added) { $Record.Moves = @($Record.Moves | Where-Object { -not [object]::ReferenceEquals($_, $Entry) }) }
    throw "the record could not be saved in ${path}: nothing is changed$why"
}
