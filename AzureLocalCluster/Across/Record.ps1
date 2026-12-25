# The record of step 16: the file HyperV-Node.cluster-moves.json next to the script. One entry for each VM that the
# step began to move: which VM, from which node and folder of which cluster, to which node and folder of which
# cluster, when it began and ended, how it ended, how long the VM was away, and the cluster role it had with what that
# role carried (priority, preferred owners, anti-affinity classes, failover settings): once the role is removed, no
# other place holds that. The entry is written and read back BEFORE the VM is shut down, and closed when its move
# ends, however it ends: a run that is cut off leaves an entry that says "started", and the next scan reads what is
# left of it (Across/Left.ps1). The file holds no password. It is the record of this step alone: the record of
# step 5 is another file.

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

# The names of the fields of an entry: all are text, but seconds, bytes and copySeconds, which are whole numbers (for how long the VM was
# away, how much was copied, and how long the copy and its read back took: Across/Pace.ps1), disks, the disk files of the
# VM where it was when its move began, kept, those of them that the move left there (Get-RecordKept: only paths of virtual
# disks), and group, what the cluster role of the VM carried (as the record of step 5 keeps it, ConvertTo-MoveGroup;
# $null without a role, or when only its name is known).
$script:AcrossEntryKeys = @('id', 'name', 'fromCluster', 'fromNode', 'fromFolder', 'toCluster', 'toNode', 'toFolder', 'startedAt', 'endedAt',
    'result', 'state', 'role')

# One entry of the file as the wizard uses it.
function ConvertTo-AcrossEntry {
    param($Entry)
    $out = [ordered]@{}
    foreach ($key in $script:AcrossEntryKeys) { $out[$key] = ConvertTo-AcrossText $Entry.$key }
    $out['seconds'] = 0
    if ("$($Entry.seconds)" -match '\A\d{1,9}\z') { $out['seconds'] = [int]"$($Entry.seconds)" }
    foreach ($key in 'bytes', 'copySeconds') {
        $out[$key] = [int64]0
        if ("$($Entry.$key)" -match '\A\d{1,18}\z') { $out[$key] = [int64]"$($Entry.$key)" }
    }
    foreach ($key in 'disks', 'kept') { $out[$key] = @(Get-RecordKept -Value @($Entry.$key | Where-Object { $_ })) }
    $out['group'] = ConvertTo-MoveGroup -Group $Entry.group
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

# The entries that the file keeps: the last 500, and each older one of a move that did not end and that no later run has settled:
# nothing else says where its VM may still be.
function Select-AcrossEntries {
    param([object[]]$Moves)
    $all = @($Moves | Where-Object { $_ })
    $cut = [math]::Max(0, $all.Count - 500)
    $open = @(Get-MovesCutOff -Moves $all | Where-Object { -not $_.Later } | ForEach-Object { "$($_.Entry.id) $($_.Entry.startedAt)" })
    $old = @($all | Select-Object -First $cut | Where-Object { $open -contains "$($_.id) $($_.startedAt)" })
    return @($old) + @($all | Select-Object -Skip $cut)
}

# Writes the record: the new text is whole before the file is put in its place, with the entries that Select-AcrossEntries keeps.
# Throws when the file that is there cannot be read as the record of this step.
function Save-AcrossRecord {
    param($Record)
    if ("$($Record.Doubt)") { throw "$($Record.Doubt)" }
    $note = 'Every VM that step 16 began to move from one Azure Local system to another, and how its move ended. No password is in it.'
    $text = [ordered]@{ _note = $note; moves = @(Select-AcrossEntries -Moves $Record.Moves) } | ConvertTo-Json -Depth 6
    $path = "$($Record.Path)"
    [System.IO.File]::WriteAllText("$path.new", $text, (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::Copy("$path.new", $path, $true)
    [System.IO.File]::Delete("$path.new")
}

# The entry of a move that is about to begin: written into the record and read back before anything is changed
# for the VM. $Group is its cluster role as the cluster shows it now (Get-ClusterVMGroup), or as an earlier run that was
# cut off noted it, or $null; $State is the state that the VM had before anything was done to it (Across/Carry.ps1). Returns the
# entry as the record holds it. Throws when the record cannot be written or does not hold the entry afterwards: then
# nothing was changed.
function Add-AcrossEntry {
    param($Scan, $Plan, $Group, [string]$State)
    $facts = $null
    if (Test-AcrossRoleFacts -Group $Group) { $facts = ConvertTo-MoveGroupFacts -Group $Group }
    $disks = @($Plan.Row.files | Where-Object { $_ } | ForEach-Object { "$($_.Path)" })
    $from = Get-AcrossOwnName -Cluster $Scan.From -Name "$($Plan.FromLabel)"
    $to = Get-AcrossOwnName -Cluster $Scan.To -Name "$($Plan.ToLabel)"
    $entry = [ordered]@{ id = "$($Plan.Row.id)"; name = "$($Plan.Row.name)"; fromCluster = "$($Scan.From.Name)"; fromNode = $from
        fromFolder = "$($Plan.Row.path)"; toCluster = "$($Scan.To.Name)"; toNode = $to; toFolder = "$($Plan.Folder)"
        startedAt = (Get-AcrossNow); endedAt = ''; result = 'started'; state = $State; role = "$($Group.Name)"; seconds = 0
        bytes = 0; copySeconds = 0; disks = $disks; kept = @(); group = $facts }
    $record = Read-AcrossRecord
    $record.Moves = @($record.Moves) + @($entry)
    Save-AcrossRecord -Record $record
    $back = @((Read-AcrossRecord).Moves | Where-Object { "$($_.id)" -eq $entry.id -and "$($_.startedAt)" -eq $entry.startedAt })
    if ($back.Count -ne 1) { throw "the record $($record.Path) does not hold the entry of $($entry.name) after it was written: nothing was changed" }
    return $entry
}

# Closes the entry of a move: how it ended, when, for how long the VM was away, the old disk files that are still at its
# source, and what its copy came to ($Sum: @{ Bytes; Copy; Back }, as Copy-MoveFiles returns it). Returns whether the record was
# written. When it cannot be written now, a WARN line says so: the move itself is not undone.
function Close-AcrossEntry {
    param($Entry, [string]$Result, [int]$Seconds = 0, [string[]]$Kept = @(), $Sum = @{ Bytes = 0; Copy = 0; Back = 0 })
    try {
        $record = Read-AcrossRecord
        foreach ($one in @($record.Moves | Where-Object { "$($_.id)" -eq "$($Entry.id)" -and "$($_.startedAt)" -eq "$($Entry.startedAt)" })) {
            $one['result'] = $Result; $one['endedAt'] = (Get-AcrossNow); $one['seconds'] = $Seconds; $one['kept'] = @($Kept)
            $one['bytes'] = [int64]$Sum.Bytes; $one['copySeconds'] = [int64]([double]$Sum.Copy + [double]$Sum.Back)
        }
        Save-AcrossRecord -Record $record
        return $true
    }
    catch { Write-Line 'WARN' "The record of the moves could not be written ($(Get-MoveErrorLine $_)): the entry of $($Entry.name) still says 'started'." }
    return $false
}
