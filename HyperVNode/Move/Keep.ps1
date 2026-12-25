# A move by copy can leave the old disk files of the VM at its source: a second copy, until the
# operator removes it on purpose. This part holds the question of a run, the lines and the list of
# the files that were kept, what an entry of the record says about them, and what stops a move into
# a folder that still holds them. The removal is a choice of its own on the page of step 5
# (Phases/MoveKept.ps1). The answer changes nothing about the compare of the copies: the setting
# CopyVerify alone says how copies are compared.

# The choice on the page of step 5 that removes kept files. The sentences that name it use this text.
$script:MoveKeepChoice = 'Remove the old files that earlier moves kept'

# What is said under the question of a run.
$script:MoveKeepWords = @(
    'A move by copy can delete the old disk files at the source once the copy is compared, registered at the other side and started.',
    'Type yes for that: the copy at the other side is then the only copy of the VM, apart from your backups.',
    'After a yes they stay all the same when another VM uses one of them, and when a VM that answered before does not answer at its new place.',
    'Any other answer (Enter too) leaves the old disk files of every VM of this run where they are: a second copy, which takes its room there.',
    "The record of the moves names them, and '$script:MoveKeepChoice' on the page of step 5 removes them later.")

# The question of a run that moves by copy, asked once, after the question about running VMs: delete
# the old disk files at the source after each move? Only the typed word yes deletes them: any other
# answer, Enter too, keeps them (owner, 21 December 2026: nothing is deleted without a yes for it).
# Returns whether they are kept. Not asked for a pair of servers that moves VMs live, and when no
# marked VM will move (each of them runs, and the run has a no to shutting running VMs down): they are
# then kept, $true, as a VM of the run can still be moved by copy (a pair that refuses a live move, a
# server with two editions) and nothing is deleted without its yes. The proof of the path never asks it:
# its test VM is the wizard's own and holds nothing, and its old copy goes, as the move task says before
# its question (Run.Proving; the trip of an earlier version: Confirm-MoveTestLive).
function Confirm-KeepOldFiles {
    param($Run, [object[]]$Rows)
    if ($Run.Proving) { return $false }
    if ("$($Run.Method)" -ne 'copy') { return $true }
    $moving = @($Rows | Where-Object { $_ -and -not ("$($_.state)" -eq 'Running' -and "$($Run.Live)" -eq 'no') })
    if ($moving.Count -eq 0) { return $true }
    return (-not [bool](Read-TypedYes -Question 'Delete the old disk files at the source after each move?' -Why $script:MoveKeepWords))
}

# True when a text is the path of a kept file as the record takes it: a drive path that
# Test-MoveFolderPath takes, with the file type of a virtual disk. Nothing else is written into the
# record as kept, and nothing else is read from it: the clean-up deletes what the record names.
function Test-MoveKeptPath {
    param([string]$Path)
    return ((Test-MoveFolderPath -Path $Path) -and "$Path" -match '\.(vhdx|vhd|avhdx|avhd|vhds)\z')
}

# The kept files of an entry as the record is read: a list, of which every text that
# Test-MoveKeptPath takes is kept, each once. Anything else gives none.
function Get-RecordKept {
    param($Value)
    if ($Value -isnot [array]) { return @() }
    return @($Value | ForEach-Object { Get-RecordText -Value $_ -Max 240 } | Where-Object { Test-MoveKeptPath -Path $_ } | Select-Object -Unique)
}

# Notes in the plan which old disk files are still at the source (Plan.Kept): the disks of the copy
# list by their path on the source, as far as the record takes the path. Called once the VM is taken
# off its source, whatever the run answered: from then on the files are a second copy, whatever happens
# after it. Called again with what is left once they were removed (Remove-MoveCopyOld).
function Set-MovePlanKept {
    param($Plan, [object[]]$List)
    $disks = @($List | Where-Object { $_ -and $_.Kind -eq 'disk' } | ForEach-Object { "$($_.Source)" })
    $Plan.Kept = @($disks | Where-Object { Test-MoveKeptPath -Path $_ })
}

# What is said after old disk files that are still at the source were named: the record names them, and
# which choice removes them later. A path that the record cannot name (it is not in the plan, as the
# record would not take it) is removed by hand.
function Get-MoveKeptLater {
    param($Plan, [object[]]$Old)
    $paths = @($Old | Where-Object { $_ } | ForEach-Object { "$($_.Source)" })
    $odd = @($paths | Where-Object { @($Plan.Kept) -notcontains $_ })
    if ($odd.Count -eq $paths.Count) { return 'The record of the moves cannot name them: remove them by hand once the VM is seen working.' }
    $said = "The record of the moves names them: '$script:MoveKeepChoice' on the page of step 5 removes them once the VM is seen working."
    if ($odd.Count -gt 0) { $said += " It cannot name $($odd -join '; '): remove that by hand." }
    return $said
}

# The lines of a move that kept the old disk files: a WARN line names each file, and says so when
# the record cannot name it (its path is not one the record takes: it is then removed by hand).
function Write-MoveKept {
    param($Plan, [object[]]$Old)
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    foreach ($file in @($Old | Where-Object { $_ })) {
        $said = "Kept on ${from}: $($file.Source). It is a second copy of a disk of $($Plan.Row.name)."
        if (@($Plan.Kept) -notcontains "$($file.Source)") { $said += ' The record of the moves cannot name this path: remove the file by hand later.' }
        Write-Line 'WARN' $said
    }
    $note = "The record of the moves names them: '$script:MoveKeepChoice' on the page of step 5 removes them once the VM is seen working."
    if ("$($Plan.KeepNote)") { $note = "$($Plan.KeepNote)" }
    Write-Line 'INFO' $note
}

# After the move command of a task: the files that the plan kept go into the entry of the move when
# there is one already (a move onto the cluster writes its entry first; a VM whose cluster role was
# removed has one too). An entry that is made later takes them from the plan (New-MoveEntry).
function Set-MoveEntryKept {
    param($Ctx)
    $kept = @($Ctx.Plan.Kept | Where-Object { $_ })
    if ($Ctx.Entry -and $kept.Count -gt 0) { $Ctx.Entry.kept = $kept }
}

# The entries of the record that name kept files which are not removed yet, in the order of the record.
function Get-MoveKeptEntries {
    param($Record)
    if (-not $Record) { return @() }
    return @($Record.Moves | Where-Object { $_ -and -not "$($_.keptGone)" -and @($_.kept | Where-Object { $_ }).Count -gt 0 })
}

# Whether the cluster volume that a path is on answers: its folder below ClusterStorage is there. True for a path on no such volume. A volume
# that is offline takes its folder away with it: nothing on it is known to be gone then. An error of the look goes to the caller.
function Test-MoveVolumeThere {
    param([string]$Open)
    $found = [regex]::Match("$Open", '(?i)\A(?:[A-Z]:|\\\\[^\\]+\\[A-Z]\$)\\ClusterStorage\\[^\\]+')
    if (-not $found.Success) { return $true }
    return [bool](Test-Path -LiteralPath $found.Value -ErrorAction Stop)
}

# True when a path is known not to be there: the cluster volume that it is on answers, the nearest folder above it that is there can be listed,
# and it does not hold the next part of the path. A folder that cannot be seen or listed says nothing: a file in it may be there,
# unseen. Throws when the listing fails.
function Test-MovePathGone {
    param([string]$Open)
    if (-not (Test-MoveVolumeThere -Open $Open)) { return $false }
    $child = $Open
    $parent = [System.IO.Path]::GetDirectoryName($child)
    while ($parent -and -not [System.IO.Directory]::Exists($parent)) { $child = $parent; $parent = [System.IO.Path]::GetDirectoryName($child) }
    if (-not $parent) { return $false }
    $names = @(Get-ChildItem -LiteralPath $parent -Force -ErrorAction Stop | ForEach-Object { "$($_.Name)" })
    return ($names -notcontains [System.IO.Path]::GetFileName($child))
}

# True when no file is known to be at a path as this server opens it (Test-MovePathGone). What cannot be looked at says nothing: false.
function Test-MoveOpenGone {
    param([string]$Open)
    try { return ((-not (Test-Path -LiteralPath $Open -ErrorAction Stop)) -and (Test-MovePathGone -Open $Open)) }
    catch { return $false }
}

# One file as it is now, on this server ($Fqdn '') or on a node through its administrative share:
# @{ Path; Open; State; Bytes }. Open is the path as this server opens it. State is there, gone, or
# unread: the drive (or the share of a path that starts with one) must answer, and the folder above
# the file must be listed without it, before "gone" is said, because a share that cannot be reached,
# or a folder that hides its files, must never look like a file that is gone.
function Get-MoveFileNow {
    param([string]$Fqdn, [string]$Path)
    $out = @{ Path = $Path; Open = ''; State = 'unread'; Bytes = [int64]0 }
    try {
        $out.Open = ConvertTo-MoveCopyPath -Fqdn $Fqdn -Path $Path
        $drive = ConvertTo-MoveCopyPath -Fqdn $Fqdn -Path ([System.IO.Path]::GetPathRoot($Path))
        if (-not (Test-Path -LiteralPath $drive -ErrorAction Stop)) { return $out }
        if (-not (Test-Path -LiteralPath $out.Open -PathType Leaf -ErrorAction Stop)) {
            if (Test-MovePathGone -Open $out.Open) { $out.State = 'gone' }
            return $out
        }
        $out.Bytes = [int64](Get-Item -LiteralPath $out.Open -Force -ErrorAction Stop).Length
        $out.State = 'there'
    }
    catch { $out.State = 'unread' }
    return $out
}

# One kept file as it is now (Get-MoveFileNow). A text that is not a path the record takes is never looked for: it reads unread.
function Get-MoveKeptFile {
    param([string]$Fqdn, [string]$Path)
    if (-not (Test-MoveKeptPath -Path $Path)) { return @{ Path = $Path; Open = ''; State = 'unread'; Bytes = [int64]0 } }
    return (Get-MoveFileNow -Fqdn $Fqdn -Path $Path)
}

# What stops a move into a folder that holds old files which an earlier move kept, as a sentence, or
# ''. $Fqdn is the destination of the move ('' = this server): on this server lie the files that
# moves to the cluster kept, on the cluster those that moves to this server kept. A kept file that
# cannot be looked at counts as there. The sentence names the move that kept them and the choice
# that removes them.
function Get-MoveKeptBlocker {
    param($Record, [string]$Folder, [string]$Fqdn)
    $way = 'to the cluster'
    if ($Fqdn) { $way = 'to this server' }
    foreach ($entry in @(Get-MoveKeptEntries -Record $Record | Where-Object { "$($_.way)" -eq $way })) {
        $under = @($entry.kept | Where-Object { Test-MoveFolderUnder -Path "$_" -Root $Folder })
        $inside = @($under | Where-Object { (Get-MoveKeptFile -Fqdn $Fqdn -Path "$_").State -ne 'gone' })
        if ($inside.Count -eq 0) { continue }
        $names = @($inside | ForEach-Object { [System.IO.Path]::GetFileName("$_") }) -join ', '
        return ("the folder $Folder holds the old disk files that the move of $($entry.vm) on $($entry.at) kept there ($names): they are its " +
            "second copy, and a move never writes into them. Remove them first with '$script:MoveKeepChoice' on the page of step 5, then choose " +
            'the move again')
    }
    return ''
}
