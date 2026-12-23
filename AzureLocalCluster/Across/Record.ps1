# The record of step 16: the file HyperV-Node.cluster-moves.json next to the script. One entry for each VM that the
# step began to move: which VM, from which node and folder of which cluster, to which node and folder of which
# cluster, when it began and ended, how it ended, how long the VM was away, and the cluster role it had. The entry
# is written and read back BEFORE the VM is shut down, and closed when its move ends, however it ends: a run that
# is cut off leaves an entry that says "started", and the next scan reads where that VM is before it is offered
# again. The file holds no password. It is the record of this step alone: the record of step 5 is another file.

# The file of the record.
function Get-AcrossRecordPath {
    return (Get-OutputPath 'HyperV-Node.cluster-moves.json')
}

# The time of now, as the record keeps it.
function Get-AcrossNow {
    return [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
}

# A value of the file as text: a newer PowerShell hands a time on as a date.
function ConvertTo-AcrossText {
    param($Value)
    if ($Value -is [DateTime]) { return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
    return "$Value"
}

# The names of the fields of an entry: all are text, but seconds, which is a whole number, and kept, the old disk
# files that the move left on the node the VM came from (Get-RecordKept: only paths of virtual disks).
$script:AcrossEntryKeys = @('id', 'name', 'fromCluster', 'fromNode', 'fromFolder', 'toCluster', 'toNode', 'toFolder', 'startedAt', 'endedAt',
    'result', 'state', 'role')

# One entry of the file as the wizard uses it.
function ConvertTo-AcrossEntry {
    param($Entry)
    $out = [ordered]@{}
    foreach ($key in $script:AcrossEntryKeys) { $out[$key] = ConvertTo-AcrossText $Entry.$key }
    $out['seconds'] = 0
    if ("$($Entry.seconds)" -match '\A\d{1,9}\z') { $out['seconds'] = [int]"$($Entry.seconds)" }
    $out['kept'] = @(Get-RecordKept -Value @($Entry.kept | Where-Object { $_ }))
    return $out
}

# The record as it is now: @{ Path; Moves; Doubt }. Moves is empty when there is no file. Doubt says why a file
# that is there cannot be read as what this step wrote: such a file is never taken for an empty record and never
# written over.
function Read-AcrossRecord {
    $record = @{ Path = (Get-AcrossRecordPath); Moves = @(); Doubt = '' }
    if (-not [System.IO.File]::Exists($record.Path)) { return $record }
    try { $file = [System.IO.File]::ReadAllText($record.Path) | ConvertFrom-Json -ErrorAction Stop } catch { $file = $null }
    if (-not $file -or -not $file.PSObject.Properties['moves']) {
        $record.Doubt = "$($record.Path) cannot be read as the record of this step, and is not written over: look at it, and move it aside"
        return $record
    }
    $record.Moves = @($file.moves | Where-Object { $_ -and "$($_.id)" } | ForEach-Object { ConvertTo-AcrossEntry -Entry $_ })
    return $record
}

# Writes the record: the new text is whole before the file is put in its place, and the last 500 entries are kept.
# Throws when the file that is there cannot be read as the record of this step.
function Save-AcrossRecord {
    param($Record)
    if ("$($Record.Doubt)") { throw "$($Record.Doubt)" }
    $note = 'Every VM that step 16 began to move from one Azure Local system to another, and how its move ended. No password is in it.'
    $text = [ordered]@{ _note = $note; moves = @($Record.Moves | Select-Object -Last 500) } | ConvertTo-Json -Depth 4
    $path = "$($Record.Path)"
    [System.IO.File]::WriteAllText("$path.new", $text, (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::Copy("$path.new", $path, $true)
    [System.IO.File]::Delete("$path.new")
}

# The entry of a move that is about to begin: written into the record and read back before anything is changed
# for the VM. Returns the entry as the record holds it. Throws when the record cannot be written or does not
# hold the entry afterwards: then nothing was changed.
function Add-AcrossEntry {
    param($Scan, $Plan, [string]$Role)
    $entry = [ordered]@{ id = "$($Plan.Row.id)"; name = "$($Plan.Row.name)"; fromCluster = "$($Scan.From.Name)"; fromNode = "$($Plan.FromLabel)"
        fromFolder = "$($Plan.Row.path)"; toCluster = "$($Scan.To.Name)"; toNode = "$($Plan.ToLabel)"; toFolder = "$($Plan.Folder)"
        startedAt = (Get-AcrossNow); endedAt = ''; result = 'started'; state = "$($Plan.Row.state)"; role = $Role; seconds = 0; kept = @() }
    $record = Read-AcrossRecord
    $record.Moves = @($record.Moves) + @($entry)
    Save-AcrossRecord -Record $record
    $back = @((Read-AcrossRecord).Moves | Where-Object { "$($_.id)" -eq $entry.id -and "$($_.startedAt)" -eq $entry.startedAt })
    if ($back.Count -ne 1) { throw "the record $($record.Path) does not hold the entry of $($entry.name) after it was written: nothing was changed" }
    return $entry
}

# Closes the entry of a move: how it ended, when, for how long the VM was away, and the old disk files that are
# still at its source. A record that cannot be written now is said in a WARN line: the move itself is not undone.
function Close-AcrossEntry {
    param($Entry, [string]$Result, [int]$Seconds = 0, [string[]]$Kept = @())
    try {
        $record = Read-AcrossRecord
        foreach ($one in @($record.Moves | Where-Object { "$($_.id)" -eq "$($Entry.id)" -and "$($_.startedAt)" -eq "$($Entry.startedAt)" })) {
            $one['result'] = $Result; $one['endedAt'] = (Get-AcrossNow); $one['seconds'] = $Seconds; $one['kept'] = @($Kept)
        }
        Save-AcrossRecord -Record $record
    }
    catch { Write-Line 'WARN' "The record of the moves could not be written ($(Get-MoveErrorLine $_)): the entry of $($Entry.name) still says 'started'." }
}

# What an earlier run of this step left half done, by the id of the VM: an entry that still says "started" whose VM
# is not found on exactly one node now (it is on two, on none, or a node could not be asked, or a copy that was
# read and never imported is left). A VM that is found on one node alone is whole, there: it is offered again.
function Get-AcrossOpenById {
    param($Scan)
    $open = @{}
    $nodes = @(Get-AcrossUsable -Cluster $Scan.From) + @(Get-AcrossUsable -Cluster $Scan.To)
    foreach ($entry in @((Read-AcrossRecord).Moves | Where-Object { "$($_.result)" -eq 'started' })) {
        $where = Find-MoveVM -Id "$($entry.id)" -Nodes $nodes
        $whole = (@(Get-MovePlaces -Where $where).Count -eq 1 -and @($where.Unread).Count -eq 0 -and @($where.Planned).Count -eq 0)
        if ($whole) { continue }
        $open["$($entry.id)"] = ("a run of this step began to move it on $($entry.startedAt) and did not end: it is $(Get-MoveWhereText -Where $where) " +
            'now. Look at it before it is moved again')
    }
    return $open
}
