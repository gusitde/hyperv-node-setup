# The mark of a move by copy in the record of the moves (key copies). It is written, and read back,
# before the VM is shut down for its copy, and closed when the move ends, however it ends. A mark
# that stays open says that a copy was broken off (the window closed, or Ctrl+C): the next start
# names it from what the servers show then, and offers the two repairs (Phases/MoveBroken.ps1).
#   at, vm, id        when the copy began, the VM and its id
#   way               'to the cluster' (from this server to a node) or 'to this server' (from a node)
#   node, nodeLabel   the full name of the node of the move, and the name shown for it
#   folder            the folder at the destination; files: the files the copy writes there, as paths
#                     below that folder ('Virtual Machines\<leaf>', 'Virtual Hard Disks\<leaf>')
#   state, startAction   the state of the VM and its automatic start action before the move
#   ended, result     when and how the move ended ('' while it is open)

# The two folders below the folder of a copy that the copy writes into (Get-MoveCopyList).
$script:MoveCopySubs = @('Virtual Machines', 'Virtual Hard Disks')

# The path of a file of the copy list below the folder of the copy.
function Get-MoveCopyMarkPath {
    param($Item)
    $sub = 'Virtual Machines'
    if ("$($Item.Kind)" -eq 'disk') { $sub = 'Virtual Hard Disks' }
    return "$sub\$($Item.Leaf)"
}

# A new mark for the plan of a move by copy and its list of files (Get-MoveCopyList).
function New-MoveCopyMark {
    param($Plan, [object[]]$List)
    $way = 'to the cluster'; $node = "$($Plan.To)"; $label = "$($Plan.ToLabel)"
    if ("$($Plan.From)") { $way = 'to this server'; $node = "$($Plan.From)"; $label = "$($Plan.FromLabel)" }
    $files = @($List | Where-Object { $_ } | ForEach-Object { Get-MoveCopyMarkPath -Item $_ })
    return [ordered]@{ at = (Get-TimeStamp); vm = "$($Plan.Row.name)"; id = (ConvertTo-MoveId -Id "$($Plan.Row.id)"); way = $way; node = $node
        nodeLabel = $label; folder = "$($Plan.Folder)"; files = $files; state = "$($Plan.Vm.State)"; startAction = "$($Plan.Row.startAction)"
        ended = ''; result = '' }
}

# True when a text is a file of a mark as the record takes it: below one of the two folders of a
# copy, one name deep, with no way out of the folder.
function Test-MoveCopyMarkFile {
    param([string]$Path)
    $parts = @("$Path" -split '\\')
    if ($parts.Count -ne 2 -or $script:MoveCopySubs -cnotcontains $parts[0]) { return $false }
    return ($parts[1] -and $parts[1] -notmatch '[\\/:*?"<>|]' -and $parts[1] -ne '.' -and $parts[1] -ne '..')
}

# One mark of the record as it is kept, every field checked; $null when it does not fit (its id is no
# GUID, its way is neither of the two, its folder is no path the record takes).
function ConvertTo-MoveCopyMark {
    param($Mark)
    if ($null -eq $Mark) { return $null }
    $id = ConvertTo-MoveId -Id (Get-RecordText -Value $Mark.id -Max 40)
    $way = Get-RecordText -Value $Mark.way -Max 40
    $folder = Get-RecordFolder $Mark.folder
    if (-not $id -or @('to the cluster', 'to this server') -cnotcontains $way -or -not $folder) { return $null }
    $files = @(@($Mark.files) | ForEach-Object { Get-RecordText -Value $_ -Max 200 } | Where-Object { Test-MoveCopyMarkFile -Path $_ } |
            Select-Object -Unique)
    $words = @{}
    foreach ($key in 'state', 'startAction') {
        $words[$key] = Get-RecordText -Value $Mark.$key -Max 30
        if ($words[$key] -notmatch '\A[A-Za-z]*\z') { $words[$key] = '' }
    }
    return [ordered]@{ at = (Get-RecordStamp $Mark.at); vm = (Get-RecordText $Mark.vm); id = $id; way = $way; node = (Get-RecordComputer $Mark.node)
        nodeLabel = (Get-RecordText -Value $Mark.nodeLabel -Max 64); folder = $folder; files = $files; state = $words.state
        startAction = $words.startAction; ended = (Get-RecordStamp $Mark.ended); result = (Get-RecordText -Value $Mark.result -Max 300) }
}

# The marks of the record that are open: copies that began and did not end.
function Get-MoveCopyOpen {
    param($Record)
    return @(@($Record.Copies) | Where-Object { $_ -and -not "$($_.ended)" })
}

# The marks the record keeps: every open one (a broken copy is named until it is repaired), and the
# last 400 closed ones, as many as the entries of the moves (Add-MoveEntry). The order stays.
function Limit-MoveCopyMarks {
    param([object[]]$Marks)
    $all = @($Marks | Where-Object { $_ })
    $drop = @($all | Where-Object { "$($_.ended)" }).Count - 400
    $kept = @()
    foreach ($m in $all) {
        if ($drop -gt 0 -and "$($m.ended)") { $drop--; continue }
        $kept += $m
    }
    return $kept
}

# Writes a new mark into the record and reads it back, before the VM is shut down. Throws "the
# record could not be saved in <file>: nothing is changed" when it is not there afterwards; the
# mark is then taken out of the record in memory again.
function Save-MoveCopyMark {
    param($Record, $Mark)
    $Record.Copies = @(Limit-MoveCopyMarks -Marks (@($Record.Copies) + @($Mark)))
    $why = ''
    try { Write-MoveRecordFile -Record $Record } catch { $why = " ($(Get-MoveErrorLine $_))" }
    if (-not $why) {
        $back = Read-MoveRecord
        $key = "$($Mark.id)|$($Mark.at)"
        if ($back.State -eq 'ok' -and @($back.Copies | Where-Object { "$($_.id)|$($_.at)" -eq $key }).Count -gt 0) { return }
    }
    $Record.Copies = @($Record.Copies | Where-Object { -not [object]::ReferenceEquals($_, $Mark) })
    throw "the record could not be saved in $(Get-MoveRecordPath): nothing is changed$why"
}

# Closes a mark: when, and how the move ended. The record is saved (a failed save is a WARN line).
function Close-MoveCopyMark {
    param($Record, $Mark, [string]$Result)
    if (-not $Record -or -not $Mark -or "$($Mark.ended)") { return }
    $Mark.ended = Get-TimeStamp
    $Mark.result = $Result
    $null = Save-MoveRecord -Record $Record
}

# One side of a plan for the line before a copy: a node by its name, and this server by its name too.
function Get-MoveCopyBreakSide {
    param($Plan, [string]$Side)
    $text = Get-MoveSideText -Plan $Plan -Side $Side
    if ($text -ne 'this server') { return $text }
    return "this server ($("$env:COMPUTERNAME".ToUpperInvariant()))"
}

# The line before a move by copy: what a closed window leaves, and what the next start offers, in the
# order of the WARN lines of a break (Get-MoveCopyBrokenOffer): the cluster role first when step I.2
# removed it. Both computers are named; a VM that is off stays off, and no start is offered for it.
function Get-MoveCopyBreakText {
    param($Plan)
    $from = Get-MoveCopyBreakSide -Plan $Plan -Side 'from'
    $to = Get-MoveCopyBreakSide -Plan $Plan -Side 'to'
    $name = "$($Plan.Row.name)"
    $ran = ("$($Plan.Vm.State)" -eq 'Running')
    $now = ''
    if (-not $ran) { $now = ', as it is now' }
    $role = [bool](Get-MoveCopyBrokenRole -Plan $Plan -Mark @{ id = "$($Plan.Row.id)" })
    $files = "to remove the files copied until then, which lie in $($Plan.Folder) on $to"
    $offer = Get-MoveCopyBrokenOffer -Name $name -From $from -Role $role -Ran $ran -Files $true -FilesText $files
    return "If this window closes during the copy, $name stays on $from, whole and off$now. The next start of the wizard names the broken copy$offer"
}

# Where the VM of a broken copy is, by how far the copy got: {0} the source, {1} its state before, {2}
# the destination, {3} how it was stopped (shut down, turned off), {4} how it went off (Get-MoveCopyOffText).
$script:MoveCopyBrokenAt = @{
    stopping  = 'is on {0}, whole: it was being {3} for its copy (it was {1} before), and nothing was copied yet'
    copying   = 'is on {0}, whole and off: {4}'
    importing = ('is on {0}, off ({4}), and it may be registered on {2} as well, or held there as a planned VM (the copy, ' +
        'read and not imported): Hyper-V was taking in the copy there')
    imported  = 'is registered on {2}, and it may still be registered on {0} too (it was {1} before)' }

# How the VM of a broken copy went off: shut down or turned off for its copy when it ran, else it was
# off before the copy.
function Get-MoveCopyOffText {
    param([string]$State, [string]$Off)
    if ($State -eq 'Running') { return "it was $Off for its copy (it was Running before)" }
    return "it was $State before the copy"
}

# What the record shows of the cluster role of a VM of flow I whose copy was broken off: step I.2
# removed it (its entry says 'role removed'), as a sentence that starts with a blank, or ''. Read from
# the record in memory only, and never throws: it is said in the finally of a copy that was broken off.
function Get-MoveCopyBrokenRole {
    param($Plan, $Mark)
    try {
        $entry = @(@($Plan.Record.Moves) | Where-Object { $_ -and "$($_.id)" -eq "$($Mark.id)" -and "$($_.way)" -eq 'to this server' }) |
            Select-Object -Last 1
        if (-not $entry -or "$($entry.result)" -ne 'role removed') { return '' }
        $named = ''
        if ("$($entry.group.name)") { $named = " '$($entry.group.name)'" }
        return " Its cluster role$named was removed at step I.2 (the record says so)."
    }
    catch { return '' }
}

# What the next start offers for a broken copy, as the end of a sentence, in the order it asks: its role
# back first (when step I.2 removed it), the start (when it ran), the removal of the files (once the copy
# began). When that start cannot offer step R.1 (Invoke-MoveBrokenMark), it asks the removal at once and
# offers the start only once the role is back: the sentence says so.
function Get-MoveCopyBrokenOffer {
    param([string]$Name, [string]$From, [bool]$Role, [bool]$Ran, [bool]$Files, [string]$FilesText = 'to remove these files')
    $offers = @()
    if ($Role) { $offers += 'to put its cluster role back (step R.1)' }
    if ($Ran -and $Role) { $offers += "then to start $Name again on $From" }
    elseif ($Ran) { $offers += "to start $Name again on $From" }
    if ($Files) { $offers += $FilesText }
    if ($offers.Count -eq 0) { return '.' }
    $said = " and offers $($offers[0])"
    if ($offers.Count -gt 1) { $said = " and offers $(@($offers[0..($offers.Count - 2)]) -join ', '), and $($offers[-1])" }
    $otherwise = @()
    if ($Role -and $Files) { $otherwise += 'asks the removal of the files at once' }
    if ($Role -and $Ran) { $otherwise += 'offers the start only once the role is back' }
    if ($otherwise.Count -gt 0) { $said += "; when it cannot offer step R.1, it $($otherwise -join ' and ')" }
    return "$said."
}

# What a copy that was broken off had done, as the end of a sentence (from a colon), or '': the files
# copied whole (read back the same) and the one that was being copied (not whole). Hyper-V takes in a
# copy only once every file is whole. Never throws: it is said in the finally of a copy.
function Get-MoveCopyBrokenDone {
    param([string]$Stage, [object[]]$List)
    try {
        if ($Stage -eq 'stopping') { return '' }
        if ($Stage -ne 'copying') { return ': every file of it was copied whole' }
        $whole = @($List | Where-Object { $_ -and $_.Whole } | ForEach-Object { "$($_.Leaf)" })
        $half = @($List | Where-Object { $_ -and $_.Made -and -not $_.Whole } | ForEach-Object { "$($_.Leaf)" })
        $said = ': no file was copied whole'
        if ($whole.Count -gt 0) { $said = ": copied whole: $($whole -join ', ')" }
        if ($half.Count -gt 0) { $said += "; being copied when it broke (not whole): $($half -join ', ')" }
        return $said
    }
    catch { return '' }
}

# The lines of a copy that was broken off (the finally of Invoke-VMCopyMove), and nothing else: two WARN
# lines (where the VM is and in what state; where the files of the copy lie, which were copied whole and
# which was being copied ($List), what the record shows of its cluster role, and what the next start
# offers), then one INFO line on the lines that PowerShell writes into the log of the console for a stop.
# It comes after the two WARN lines, so it cannot cost them. $Off: how it was stopped.
function Write-MoveCopyBroken {
    param($Plan, $Mark, [string]$Stage, [string]$Off = 'shut down', [object[]]$List = @())
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $name = "$($Plan.Row.name)"
    $state = "$($Mark.state)"
    if (-not $state) { $state = 'in a state that was not read' }
    $how = Get-MoveCopyOffText -State $state -Off $Off
    Write-Line 'WARN' ("The copy was broken off. $name " + ($script:MoveCopyBrokenAt[$Stage] -f $from, $state, $to, $Off, $how) + '.')
    $role = Get-MoveCopyBrokenRole -Plan $Plan -Mark $Mark
    $where = "The files of the broken copy lie in $($Plan.Folder) on $to$(Get-MoveCopyBrokenDone -Stage $Stage -List $List)."
    if ($Stage -eq 'stopping') { $where = "Nothing was copied to $to yet." }
    $offer = Get-MoveCopyBrokenOffer -Name $name -From $from -Role ([bool]$role) -Ran ($state -eq 'Running') -Files ($Stage -ne 'stopping')
    Write-Line 'WARN' "$where$role The next start of the wizard names this copy$offer"
    Write-Line 'INFO' ("The lines 'TerminatingError(): `"The pipeline has been stopped.`"' in the log of the console belong to this stop and are " +
        'not errors: PowerShell writes one for each command the stop runs through.')
}
