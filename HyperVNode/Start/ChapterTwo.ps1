# Chapter 2 on the first page. The steps of the wizard are numbered straight through: chapter 1 is the steps 1 to 6,
# chapter 2 (the new cluster) the steps 7 to 18. Chapter 2 is the folder AzureLocalCluster next to the folder
# HyperVNode. This file reads the lines of its steps for a page and starts one of them. A kit without that folder
# shows the first page without chapter 2.

$script:ChapterOneHeading = 'Chapter 1 - The loaner: prepare it, scan the workloads, move the first workloads'
$script:ChapterTwoHeading = 'Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over'

# The folder of chapter 2: AzureLocalCluster, next to the folder HyperVNode.
function Get-ChapterTwoFolder {
    return (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'AzureLocalCluster')
}

# The numbers of the steps of chapter 2. The first page and chapter 2's own page both go by this one list, so
# they can never offer different steps.
$script:ChapterTwoKeys = @(7..18)

# The line of one step of chapter 2 on a page: its number and its name, read from its data file (Step<number>.psd1),
# and how its last run ended ($Said). A file that is missing, that cannot be read, or that is not the file of that
# step gives a line that says so: a page is shown whatever the state of one file is, every step keeps its number,
# and choosing that step then ends with one sentence (Invoke-ChapterTwoFromPage).
function Get-ChapterTwoPageLine {
    param([string]$File, [int]$Key, [string]$Said = '')
    try {
        $data = Import-PowerShellDataFile -LiteralPath $File
        if ([int]$data.Key -eq $Key -and "$($data.Title)") { return (Get-StepPageLine -Number $Key -Title "$($data.Title)" -Said $Said) }
    }
    catch { $null = $_ }
    return "Step $Key of chapter 2: its file cannot be read (copy the folder AzureLocalCluster from the zip again)"
}

# What a run that moved a VM can leave open, in the words of its entry (Across/VmEnd.ps1 writes them): a task that failed
# on the way, a VM that is still off because of a run that was cut off, and one that no cluster cares for.
$script:MoveOpenWords = @('*; task * failed: *', '*; it is still *: it ran until the run of * was cut off*', '*; it is WITHOUT the care of *')

# Whether an entry of the record of step 16 settles an earlier one of the same VM that was cut off ($First): its run moved
# the VM between the same two clusters, for it looked at no other one, and left nothing open. Version 2.7.0 said nothing of
# a VM that was still off because of the first run: it noted Off as the state before its own move, and the first one Running.
function Test-MoveSettled {
    param($Entry, $First)
    $said = "$($Entry.result)"
    if (-not "$($Entry.endedAt)" -or $said -notlike 'moved by copy*') { return $false }
    if ("$($First.state)" -eq 'Running' -and "$($Entry.state)" -ne 'Running') { return $false }
    $read = @("$($Entry.fromCluster)", "$($Entry.toCluster)")
    if ($read -notcontains "$($First.fromCluster)" -or $read -notcontains "$($First.toCluster)") { return $false }
    return (@($script:MoveOpenWords | Where-Object { $said -like $_ }).Count -eq 0)
}

# The entries of the record of step 16 that still say "started": a run that was cut off left them. Each comes with
# whether a later run of that step moved the same VM (Later): what the VM is then, that run left, and it said so. A later
# run that did not move it, that left something open, or that went to another cluster settles nothing (Test-MoveSettled):
# the VM may still be off and without its role because of the first one. $Moves: the entries in the order of the file.
function Get-MovesCutOff {
    param([object[]]$Moves)
    $all = @($Moves | Where-Object { $_ })
    for ($i = 0; $i -lt $all.Count; $i++) {
        if ("$($all[$i].result)" -ne 'started') { continue }
        $id = "$($all[$i].id)"
        $after = @($all | Select-Object -Skip ($i + 1) | Where-Object { "$($_.id)" -eq $id -and (Test-MoveSettled -Entry $_ -First $all[$i]) })
        @{ Entry = $all[$i]; Later = ($after.Count -gt 0) }
    }
}

# The step that moves VMs from one cluster to another, and its line on a page when its record (a file next to the
# script) holds a move that began and did not end, or cannot be read; else ''. No server is asked here: that step reads what is left.
$script:ChapterTwoMoveKey = 16
$script:MoveRecordUnread = 'its record of the moves cannot be read: choose this step, it says why'
function Get-ChapterTwoLiveMoves {
    $path = Get-OutputPath 'HyperV-Node.cluster-moves.json'
    if (-not [System.IO.File]::Exists($path)) { return '' }
    try { $moves = @(([System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop).moves) } catch { return $script:MoveRecordUnread }
    $names = @(Get-MovesCutOff -Moves $moves | Where-Object { -not $_.Later } | ForEach-Object { "$($_.Entry.name)" } | Select-Object -Unique)
    if ($names.Count -eq 0) { return '' }
    if ($names.Count -eq 1) { return "broken off: the move of $($names[0]) did not end" }
    return "broken off: the moves of $($names.Count) VMs did not end"
}

# The steps of chapter 2 for a page, in the order of their numbers: each with its line, its number and its Mark:
# how its last run ended, from the notes of the first page (Get-PhaseMark); a move between two clusters that was cut
# off stands in the line of its step until that step has closed it. None when chapter 2 is not in the kit.
# Every number of the list above has a line, also when its file is not there: no line ever changes its number.
function Get-ChapterTwoPageEntries {
    param([hashtable]$State = $null)
    $steps = Join-Path (Get-ChapterTwoFolder) 'Steps'
    if (-not [System.IO.Directory]::Exists($steps)) { return @() }
    if ($null -eq $State) { $State = Read-PhaseState }
    $out = @()
    foreach ($key in $script:ChapterTwoKeys) {
        $said = Get-PhaseStateText -State $State -Phase $key
        $live = ''
        if ($key -eq $script:ChapterTwoMoveKey) { $live = Get-ChapterTwoLiveMoves }
        if ($live) { $said = $live }
        $text = Get-ChapterTwoPageLine -File (Join-Path $steps "Step$key.psd1") -Key $key -Said $said
        $out += @{ Text = $text; Phase = 0; Action = 'chapter2'; Key = [int]$key; Mark = (Get-PhaseMark -Note $State["$key"] -Live $live) }
    }
    return $out
}

# How far chapter 2 is, for the line under a page: its steps that are done, those that ran and have tasks that are
# a dry run in this version (some or all: such a step is never counted as done, and its real tasks did their work),
# and those that ended any other way, when there are any.
function Get-ChapterTwoStatusText {
    param([object[]]$Entries)
    $count = @{ done = 0; dry = 0; stopped = 0 }
    foreach ($e in @($Entries)) { if ($count.ContainsKey("$($e.Mark)")) { $count["$($e.Mark)"]++ } }
    $said = "$($count.done) of $(@($Entries).Count) steps done"
    if ($count.dry -gt 0) { $said += ", $($count.dry) with dry-run tasks" }
    if ($count.stopped -gt 0) { $said += ", $($count.stopped) not complete" }
    return $said
}

# The part files of chapter 2, by the list in its folder (Parts.psd1), after the same look as the wizard takes at
# its own folder: a part that is missing, or a script in the folder that is not on the list, stops here with a
# plain sentence, before anything of chapter 2 runs.
function Get-ChapterTwoParts {
    $folder = Get-ChapterTwoFolder
    $list = Join-Path $folder 'Parts.psd1'
    if (-not [System.IO.File]::Exists($list)) {
        throw 'the folder AzureLocalCluster is not next to the folder HyperVNode, or its list of parts is missing. Copy the whole folder from the zip again.'
    }
    $wanted = @((Import-PowerShellDataFile -LiteralPath $list).Parts)
    $found = @([System.IO.Directory]::GetFiles($folder, '*.ps1', [System.IO.SearchOption]::AllDirectories) |
        ForEach-Object { $_.Substring($folder.Length + 1).Replace('\', '/') })
    $missing = @($wanted | Where-Object { $found -notcontains $_ })
    $added = @($found | Where-Object { $wanted -notcontains $_ })
    if ($missing.Count -gt 0 -or $added.Count -gt 0) {
        $what = @()
        if ($missing.Count -gt 0) { $what += "missing: $($missing -join ', ')" }
        if ($added.Count -gt 0) { $what += "not a part of the wizard: $($added -join ', ')" }
        throw "the folder AzureLocalCluster is not as the zip holds it ($($what -join '; ')). Copy the whole folder from the zip again. Nothing was run."
    }
    return @($wanted | ForEach-Object { Join-Path $folder $_ })
}

# Runs the catch-up from the first page (helper C), in this run, with the parts of chapter 2 loaded as for one of its steps. A folder or
# a data file that is not as the zip holds it ends here with one FAIL sentence and the exit code 1. It notes no result of its own: it
# marks the steps whose work it found done (CatchUp/Take.ps1). Returns its exit code.
function Invoke-CatchUpFromPage {
    param($Cfg)
    try { $parts = @(Get-ChapterTwoParts) }
    catch { Write-Line 'FAIL' "The catch-up cannot start: $($_.Exception.Message)"; return 1 }
    foreach ($part in $parts) { . $part }
    try { $null = Get-CatchUpEntry }
    catch { Write-Line 'FAIL' "The catch-up cannot start: $($_.Exception.Message)"; return 1 }
    return [int]@(Invoke-CatchUp -Cfg $Cfg)[-1]
}

# Runs one step of chapter 2 from a page, in this run: the same log, the same questions. The parts of chapter 2
# are loaded here, when a step of it is chosen, and not at the start of the wizard: chapter 1 starts and works
# whatever the state of that folder is. A folder that is not as the zip holds it, or a step whose data file
# cannot be read, ends here with one FAIL sentence and the exit code 1. The result of a step that ran is noted
# for the marks of the first page, as the result of a step of chapter 1 is (Save-PhaseResult), when somebody could
# answer its questions: a run in a session that cannot ask says nothing about the step. Returns its exit code.
function Invoke-ChapterTwoFromPage {
    param([int]$Key)
    try { $parts = @(Get-ChapterTwoParts) }
    catch { Write-Line 'FAIL' "Chapter 2 cannot start: $($_.Exception.Message)"; return 1 }
    foreach ($part in $parts) { . $part }
    try { $null = Get-ChapterTwoEntry -Key $Key }
    catch { Write-Line 'FAIL' "Step $Key of chapter 2 cannot start: $($_.Exception.Message)"; return 1 }
    $couldAsk = (Test-CanAsk)
    $code = [int]@(Invoke-ChapterTwoEntry -Key $Key)[-1]
    # a step that still has dry tasks is noted as such (the page marks it ~: it has dry-run tasks, and is never
    # counted as done), unless a real task of it failed (3), read a line that is missing or was not checked, or
    # was stopped by its own check (1): that is noted as it ended, so the page marks the step as not complete. A
    # run in which nobody could answer writes no note: the page keeps what it showed
    $dry = ((Test-ChapterTwoEntryDry -Key $Key) -and $code -notin @(1, 3))
    if ($couldAsk -and (Test-CanAsk)) { Save-PhaseResult -Phase $Key -Code $code -Dry:$dry }
    return $code
}
