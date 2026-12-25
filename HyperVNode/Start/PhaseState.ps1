# The six steps of chapter 1, and what the first page knows about every step: the result of its last
# run, kept next to the script. It is a note for the operator, not a proof: a step reads the real
# state of the server every time it runs. The steps of chapter 2 (Start/ChapterTwo.ps1) are noted in
# the same file, under their numbers: the first page marks both from it (Get-PhaseMark).
# (In the code a step of chapter 1 is still called a phase: the names of the functions follow later.)

$script:Phases = @(
    @{ Number = 1; Title = 'Set up this node'; Run = { param($Cfg) Invoke-PhaseSetup -Cfg $Cfg } }
    @{ Number = 2; Title = 'Link with the cluster'; Run = { param($Cfg) Invoke-PhaseLink -Cfg $Cfg } }
    @{ Number = 3; Title = 'Scan both sides'; Run = { param($Cfg) Invoke-PhaseScan -Cfg $Cfg } }
    @{ Number = 4; Title = 'Create the report'; Run = { param($Cfg) Invoke-PhaseReport -Cfg $Cfg } }
    @{ Number = 5; Title = 'Move VMs'; Run = { param($Cfg) Invoke-PhaseMove -Cfg $Cfg } }
    @{ Number = 6; Title = 'Migration report'; Run = { param($Cfg) Invoke-PhaseMigration -Cfg $Cfg } }
)
$script:PhaseResultWords = @{ 0 = 'done'; 1 = 'not complete'; 2 = 'stopped by you'; 3 = 'a task failed'; 10 = 'waits for the restart of Windows' }

# What step 5 notes for the result of its run (Set-PhaseNoCare): the number of VMs it left on a node
# without the cluster's care by a plain no at task O.3, when nothing else stayed undone. The first
# page then says "done; <n> VM(s) left without the cluster's care" for its exit code 1. 0 = no note.
$script:PhaseNoCare = 0

function Set-PhaseNoCare {
    param([int]$Count)
    $script:PhaseNoCare = $Count
}

# What step 5 notes when its page repaired broken copies (Set-PhaseRepaired): their number. The first
# page then adds "repaired: <n> broken copy" to the result, whatever it is ("done; repaired: 1 broken
# copy", "stopped by you; repaired: 1 broken copy"). 0 = no note.
$script:PhaseRepaired = 0

function Set-PhaseRepaired {
    param([int]$Count)
    $script:PhaseRepaired = $Count
}

# What step 2 notes when a person answers its question with no and nothing of it is needed (Confirm-LinkSteps):
# the name of the cluster. VMs move by copy between this server and that cluster (two editions of Windows,
# Move/Pair.ps1), so there is nothing left to do: the first page marks the step as done and says that it is not
# needed for this cluster. '' = no note.
$script:PhaseNotNeeded = ''

function Set-PhaseNotNeeded {
    param([string]$Cluster)
    $script:PhaseNotNeeded = $Cluster
}

function Get-PhaseStatePath {
    return (Get-OutputPath -Name 'HyperV-Node.phases.json')
}

# The list of steps that a note of today is written for (the key _steps of the file). Up to version 2.7.0 the
# file had no such key, and two steps of chapter 2 stood under each other's number: 16 was Add a server, and 18
# was Move VMs to Azure Local. They are in the order of the work now: move the VMs, take down the old cluster,
# add a server.
$script:PhaseStepList = 2

# The number under which a note counts now, or '' for a note that is none of a step. The steps 1 to 6 and the
# steps of chapter 2 (7 to 18, the list of Start/ChapterTwo.ps1) count under their own number. Earlier versions
# kept the notes of chapter 2 under other numbers: 20 to 30, and later 16 and 18 the other way round ($Before:
# the file is of such a version). A note of them counts under the number that its step has now.
function Get-PhaseStateKey {
    param([string]$Name, [switch]$Before)
    $n = 0
    if (-not [int]::TryParse($Name, [ref]$n)) { return '' }
    if ($n -ge 20 -and $n -le 30) { $n -= 13 }
    if ($Before -and @(16, 18) -contains $n) { $n = 34 - $n }
    if (($n -ge 1 -and $n -le 6) -or @($script:ChapterTwoKeys) -contains $n) { return "$n" }
    return ''
}

# Why the notes of the steps cannot be used, as a sentence without its full stop, or '' when they can, or when there
# are none yet. Who marks a step without having run it asks this first: a save writes over a file that cannot be read.
function Get-PhaseStateDoubt {
    $path = Get-PhaseStatePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    try { $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { $saved = $null }
    if (-not "$($saved._computer)") { return "the notes of the steps $path cannot be read" }
    if ("$($saved._computer)" -eq "$env:COMPUTERNAME") { return '' }
    return "the notes of the steps $path were written by another server ($($saved._computer)): they are not used"
}

# Reads the notes. Returns a table by the number of the step: chapter 1 ('1' to '6') and chapter 2 ('7' to
# '18'). It is empty when there is no file, when it cannot be read, or when another server wrote it. A note under
# a number of today wins over a note that an earlier version kept under an old number (Get-PhaseStateKey): the
# notes are read in the order of their numbers, and the next save writes the numbers of today alone.
function Read-PhaseState {
    $state = @{}
    $path = Get-PhaseStatePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $state }
    try { $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { return $state }
    if ("$($saved._computer)" -ne "$env:COMPUTERNAME") { return $state }
    $before = ("$($saved._steps)" -ne "$script:PhaseStepList")
    foreach ($p in @($saved.PSObject.Properties | Where-Object { $_.Name -match '\A\d+\z' } | Sort-Object { [int]$_.Name })) {
        $key = Get-PhaseStateKey -Name $p.Name -Before:$before
        if ($key -and -not $state.ContainsKey($key)) { $state[$key] = $p.Value }
    }
    return $state
}

# Notes the result of a step that just ran ($Phase: its number, 1 to 18). A note that cannot be
# written is left out: the first page then says "not run yet", and the step itself still reads the
# truth. $Dry: a step of chapter 2 has tasks that are a dry run: the first page never marks it as done.
# $Outside: this wizard did not run the step; the catch-up found its work done (helper C). $NotNeeded: the
# cluster for which step 2 is not needed.
function Save-PhaseResult {
    param([int]$Phase, [int]$Code, [int]$NoCare = 0, [int]$Repaired = 0, [string]$NotNeeded = '', [switch]$Dry, [switch]$Outside)
    $state = Read-PhaseState
    $one = [ordered]@{ code = $Code; at = (Get-TimeStamp) }
    if ($NoCare -gt 0) { $one['noCare'] = $NoCare }
    if ($Repaired -gt 0) { $one['repaired'] = $Repaired }
    if ($Dry) { $one['dry'] = $true }
    if ($Outside) { $one['outside'] = $true }
    if ($NotNeeded) { $one['notNeeded'] = $NotNeeded }
    $state["$Phase"] = [pscustomobject]$one
    $said = 'The result of the last run of each step (chapter 1: 1 to 6, chapter 2: 7 to 18), as the first page of Setup-HyperVNode shows it.'
    $out = [ordered]@{ _note = $said }
    $out['_computer'] = "$env:COMPUTERNAME"
    $out['_steps'] = $script:PhaseStepList
    foreach ($key in @($state.Keys | Sort-Object)) { $out[$key] = $state[$key] }
    try { ConvertTo-Json -InputObject $out -Depth 3 | Set-Content -LiteralPath (Get-PhaseStatePath) -Encoding UTF8 -ErrorAction Stop }
    catch { $null = $_ }
}

# The line of a step on a page: "Step <number> - <name>", then how its last run ended, in one column.
function Get-StepPageLine {
    param([int]$Number, [string]$Title, [string]$Said)
    return ('{0,-36} {1}' -f "Step $Number - $Title", $Said).TrimEnd()
}

# What a page says after the name of a step: its result, broken copies that its page repaired, and when the
# step ended (a VM's own time, in STATE, is when its move began). A step of chapter 2 that has tasks which are
# a dry run says that, and never "done". A step whose work the catch-up found done says since when that is known,
# and step 2 for which cluster it is not needed.
function Get-PhaseStateText {
    param([hashtable]$State, [int]$Phase)
    $note = $State["$Phase"]
    if (-not $note) { return 'not run yet' }
    if ($note.outside) { return "done without this wizard (seen $(("$($note.at)" -split ' ')[0]))" }
    if ("$($note.notNeeded)") { return "not needed for $($note.notNeeded): VMs move by copy (step ended $($note.at))" }
    $word = $script:PhaseResultWords[[int]$note.code]
    if (-not $word) { $word = "ended with code $($note.code)" }
    if ($note.dry) { $word = 'has dry-run tasks' }
    $n = 0
    if ([int]$note.code -eq 1 -and [int]::TryParse("$($note.noCare)", [ref]$n) -and $n -gt 0) {
        $word = "done; $n VM$(if ($n -ne 1) { 's' }) left without the cluster's care"
    }
    if ([int]::TryParse("$($note.repaired)", [ref]$n) -and $n -gt 0) {
        $word += "; repaired: $n broken $(if ($n -ne 1) { 'copies' } else { 'copy' })"
    }
    return "$word (step ended $($note.at))"
}

# The mark of a step on the first page, from its note: done (it ended with nothing left to do: the page
# shows a check mark), dry (a step of chapter 2 that has tasks which are a dry run), stopped (it ended any
# other way: not complete, stopped by an answer, a task failed, Windows must restart), or '' when it has
# not run. $Live: the line that the page shows instead of the note (Get-PhaseLive). It marks the step as
# stopped, unless the line only adds where the test VM went ($NoWork): then the note stands.
function Get-PhaseMark {
    param($Note, [string]$Live = '', [bool]$NoWork = $false)
    if ($Live -and -not $NoWork) { return 'stopped' }
    if (-not $Note) { return '' }
    if ($Note.dry) { return 'dry' }
    $n = 0
    if ([int]$Note.code -eq 0) { return 'done' }
    if ([int]$Note.code -eq 1 -and [int]::TryParse("$($Note.noCare)", [ref]$n) -and $n -gt 0) { return 'done' }
    return 'stopped'
}

# The step the first page offers, as its number: the first of the steps 1 to 4 that is not done, or whose
# line says it has work again ($Live). Step 5 moves VMs: it is never offered, its number is typed. Step
# 6 reports what step 5 moved: its number is typed too.
function Get-NextPhase {
    param([hashtable]$State, [hashtable]$Live = @{})
    foreach ($n in 1..4) {
        $work = ($Live.ContainsKey("$n") -and @($Live['NoWork']) -notcontains "$n")
        if (-not $State["$n"] -or [int]$State["$n"].code -ne 0 -or $work) { return $n }
    }
    return 4
}

# Where the wizard's own move took the test VM, from the record of the moves (the file next to the
# script; no server is asked), or '': a move by copy of it that began and did not end, or its newest
# entry by its name went to the cluster (a move or the trip of a proof) and arrived there; being the
# newest, nothing brought it back.
function Get-PhaseTestAway {
    param([string]$Name)
    try { $record = Read-MoveRecord } catch { return '' }
    $mark = @(Get-MoveCopyOpen -Record $record | Where-Object { "$($_.vm)" -eq $Name }) | Select-Object -Last 1
    if ($mark) { return "a move by copy of the test VM began $($mark.at) and did not end: step 5 names it" }
    $last = @($record.Moves | Where-Object { $_ -and "$($_.vm)" -eq $Name }) | Select-Object -Last 1
    if (-not $last -or @('to the cluster', 'test to the cluster') -notcontains "$($last.way)") { return '' }
    if (@('moved', 'role made') -notcontains "$($last.result)" -and "$($last.result)" -notlike 'moved, without*') { return '' }
    return "the test VM is on $($last.to) since $($last.at): step 5 moved it"
}

# Step 1 noted done while the test VM is not on this server: @{ Text; Work } or $null. Its dry run
# would build the VM again (Work: "has work again", and Enter takes step 1), unless the wizard's own
# move took it away (Get-PhaseTestAway: the note stands, with where it went). One read of this
# server's VMs, only then; when Hyper-V's commands are not here or the read fails, the note stands.
function Get-PhaseLiveTest {
    param($Cfg, [hashtable]$State)
    $note = $State['1']
    if (-not $note -or [int]$note.code -ne 0 -or -not "$($Cfg.VMName)") { return $null }
    if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) { return $null }
    try { $vms = @(Get-VM -ErrorAction Stop | Where-Object { "$($_.Name)" -eq "$($Cfg.VMName)" }) } catch { return $null }
    if ($vms.Count -gt 0) { return $null }
    $away = Get-PhaseTestAway -Name "$($Cfg.VMName)"
    if ($away) { return @{ Text = "done (step ended $($note.at)); $away"; Work = $false } }
    return @{ Text = "has work again: the test VM $($Cfg.VMName) is not on this server (done, step ended $($note.at))"; Work = $true }
}

# Step 5 when the record of the moves holds a move by copy that began and did not end, or cannot be
# read: the line for it, or ''. The record is a file next to the script; the servers are read by the
# lines of the page.
function Get-PhaseLiveMoves {
    try {
        $record = Read-MoveRecord
        if ("$($record.State)" -eq 'broken') { return $script:MoveRecordUnread }
        $open = @(Get-MoveCopyOpen -Record $record)
    }
    catch { return $script:MoveRecordUnread }
    if ($open.Count -eq 0) { return '' }
    return "broken off: the move by copy of $(@($open | ForEach-Object { "$($_.vm) (began $($_.at))" }) -join ', ') did not end"
}

# What the first page reads now, beyond the notes (Get-PhaseLiveTest, Get-PhaseLiveMoves). Returns a
# table by step number with the line to show instead of the note; key NoWork lists the steps whose
# line is shown but that have no work again (Get-NextPhase does not offer them for it).
function Get-PhaseLive {
    param($Cfg, [hashtable]$State)
    $live = @{}
    $test = Get-PhaseLiveTest -Cfg $Cfg -State $State
    if ($test) { $live['1'] = $test.Text }
    if ($test -and -not $test.Work) { $live['NoWork'] = @('1') }
    $moves = Get-PhaseLiveMoves
    if ($moves) { $live['5'] = $moves }
    return $live
}

# Runs one step and notes its result. A run of step 1, 2 or 5 in a session that cannot ask, or that
# stopped being able to ask on the way, is not noted: it says nothing about the step. The steps 3, 4
# and 6 only read and write their own file: their result is noted in every session. A step that needs
# something that is not usable here, and that no task of the wizard installs, does not start (exit code 1,
# Prereq/Show.ps1). Returns the exit code.
function Invoke-Phase {
    param([int]$Number, $Cfg)
    $phase = @($script:Phases | Where-Object { $_.Number -eq $Number })[0]
    if (Test-PhaseNeedsMissing -Number $Number -Cfg $Cfg) { return 1 }
    $couldChange = (Test-CanAsk)
    $script:PhaseNoCare = 0; $script:PhaseRepaired = 0; $script:PhaseNotNeeded = ''
    $code = [int]@(& $phase.Run $Cfg)[-1]
    $notes = @{ NoCare = $script:PhaseNoCare; Repaired = $script:PhaseRepaired; NotNeeded = $script:PhaseNotNeeded }
    if (($couldChange -and (Test-CanAsk)) -or $Number -in 3, 4, 6) { Save-PhaseResult -Phase $Number -Code $code @notes }
    return $code
}
