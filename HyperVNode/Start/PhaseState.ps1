# The six phases, and what the first page knows about them: the result of the last run of each,
# kept next to the script. It is a note for the operator, not a proof: a phase reads the real
# state of the server every time it runs. The entries of chapter 2 (Start/ChapterTwo.ps1) are noted in
# the same file, under their numbers: the first page marks both from it (Get-PhaseMark).

$script:Phases = @(
    @{ Number = 1; Title = 'Set up this node'; Run = { param($Cfg) Invoke-PhaseSetup -Cfg $Cfg } }
    @{ Number = 2; Title = 'Link with the cluster'; Run = { param($Cfg) Invoke-PhaseLink -Cfg $Cfg } }
    @{ Number = 3; Title = 'Scan both sides'; Run = { param($Cfg) Invoke-PhaseScan -Cfg $Cfg } }
    @{ Number = 4; Title = 'Create the report'; Run = { param($Cfg) Invoke-PhaseReport -Cfg $Cfg } }
    @{ Number = 5; Title = 'Move VMs'; Run = { param($Cfg) Invoke-PhaseMove -Cfg $Cfg } }
    @{ Number = 6; Title = 'Migration report'; Run = { param($Cfg) Invoke-PhaseMigration -Cfg $Cfg } }
)
$script:PhaseResultWords = @{ 0 = 'done'; 1 = 'not complete'; 2 = 'stopped by you'; 3 = 'a step failed'; 10 = 'waits for the restart of Windows' }

# What phase 5 notes for the result of its run (Set-PhaseNoCare): the number of VMs it left on a node
# without the cluster's care by a plain no at step O.3, when nothing else stayed undone. The first
# page then says "done; <n> VM(s) left without the cluster's care" for its exit code 1. 0 = no note.
$script:PhaseNoCare = 0

function Set-PhaseNoCare {
    param([int]$Count)
    $script:PhaseNoCare = $Count
}

# What phase 5 notes when its page repaired broken copies (Set-PhaseRepaired): their number. The first
# page then adds "repaired: <n> broken copy" to the result, whatever it is ("done; repaired: 1 broken
# copy", "stopped by you; repaired: 1 broken copy"). 0 = no note.
$script:PhaseRepaired = 0

function Set-PhaseRepaired {
    param([int]$Count)
    $script:PhaseRepaired = $Count
}

function Get-PhaseStatePath {
    return (Get-OutputPath -Name 'HyperV-Node.phases.json')
}

# Reads the notes. Returns a table by number: the phases ('1' to '6') and the entries of chapter 2
# ('20' and up, the list of Start/ChapterTwo.ps1). It is empty when there is no file, when it cannot
# be read, or when another server wrote it.
function Read-PhaseState {
    $state = @{}
    $path = Get-PhaseStatePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $state }
    try { $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { return $state }
    if ("$($saved._computer)" -ne "$env:COMPUTERNAME") { return $state }
    $known = @(@(1..6) + @($script:ChapterTwoKeys) | ForEach-Object { "$_" })
    foreach ($p in @($saved.PSObject.Properties | Where-Object { $known -contains $_.Name })) { $state[$p.Name] = $p.Value }
    return $state
}

# Notes the result of a phase, or of an entry of chapter 2, that just ran. A note that cannot be
# written is left out: the first page then says "not run yet", and the phase itself still reads the
# truth. $Dry: an entry of chapter 2 only showed its steps: the first page never marks it as done.
function Save-PhaseResult {
    param([int]$Phase, [int]$Code, [int]$NoCare = 0, [int]$Repaired = 0, [switch]$Dry)
    $state = Read-PhaseState
    $one = [ordered]@{ code = $Code; at = (Get-TimeStamp) }
    if ($NoCare -gt 0) { $one['noCare'] = $NoCare }
    if ($Repaired -gt 0) { $one['repaired'] = $Repaired }
    if ($Dry) { $one['dry'] = $true }
    $state["$Phase"] = [pscustomobject]$one
    $said = 'The result of the last run of each phase and of each entry of chapter 2, as the first page of Setup-HyperVNode shows it.'
    $out = [ordered]@{ _note = $said }
    $out['_computer'] = "$env:COMPUTERNAME"
    foreach ($key in @($state.Keys | Sort-Object)) { $out[$key] = $state[$key] }
    try { ConvertTo-Json -InputObject $out -Depth 3 | Set-Content -LiteralPath (Get-PhaseStatePath) -Encoding UTF8 -ErrorAction Stop }
    catch { $null = $_ }
}

# What the first page says after the name of a phase: its result, broken copies that its page repaired,
# and when the phase ended (a VM's own time, in STATE, is when its move began).
function Get-PhaseStateText {
    param([hashtable]$State, [int]$Phase)
    $note = $State["$Phase"]
    if (-not $note) { return 'not run yet' }
    $word = $script:PhaseResultWords[[int]$note.code]
    if (-not $word) { $word = "ended with code $($note.code)" }
    $n = 0
    if ([int]$note.code -eq 1 -and [int]::TryParse("$($note.noCare)", [ref]$n) -and $n -gt 0) {
        $word = "done; $n VM$(if ($n -ne 1) { 's' }) left without the cluster's care"
    }
    if ([int]::TryParse("$($note.repaired)", [ref]$n) -and $n -gt 0) {
        $word += "; repaired: $n broken $(if ($n -ne 1) { 'copies' } else { 'copy' })"
    }
    return "$word (phase ended $($note.at))"
}

# The mark of a phase, or of an entry of chapter 2, on the first page, from its note: done (it ended
# with nothing left to do: the page shows a check mark), dry (an entry of chapter 2 that only showed
# its steps), stopped (it ended any other way: not complete, stopped by an answer, a step failed,
# Windows must restart), or '' when it has not run. $Live: the line that the page shows instead of the
# note (Get-PhaseLive). It marks the phase as stopped, unless the line only adds where the test VM went
# ($NoWork): then the note stands.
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

# The phase the first page offers: the first of the phases 1 to 4 that is not done, or whose line
# says it has work again ($Live). Phase 5 moves VMs: it is never offered, its number is typed. Phase
# 6 reports what phase 5 moved: its number is typed too.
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
    if ($mark) { return "a move by copy of the test VM began $($mark.at) and did not end: phase 5 names it" }
    $last = @($record.Moves | Where-Object { $_ -and "$($_.vm)" -eq $Name }) | Select-Object -Last 1
    if (-not $last -or @('to the cluster', 'test to the cluster') -notcontains "$($last.way)") { return '' }
    if (@('moved', 'role made') -notcontains "$($last.result)" -and "$($last.result)" -notlike 'moved, without*') { return '' }
    return "the test VM is on $($last.to) since $($last.at): phase 5 moved it"
}

# Phase 1 noted done while the test VM is not on this server: @{ Text; Work } or $null. Its dry run
# would build the VM again (Work: "has work again", and Enter takes phase 1), unless the wizard's own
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
    if ($away) { return @{ Text = "done (phase ended $($note.at)); $away"; Work = $false } }
    return @{ Text = "has work again: the test VM $($Cfg.VMName) is not on this server (done, phase ended $($note.at))"; Work = $true }
}

# Phase 5 when the record of the moves holds a move by copy that began and did not end: the line for
# it, or ''. The record is a file next to the script; the servers are read by the lines of the page.
function Get-PhaseLiveMoves {
    try { $open = @(Get-MoveCopyOpen -Record (Read-MoveRecord)) } catch { return '' }
    if ($open.Count -eq 0) { return '' }
    return "broken off: the move by copy of $(@($open | ForEach-Object { "$($_.vm) (began $($_.at))" }) -join ', ') did not end"
}

# What the first page reads now, beyond the notes (Get-PhaseLiveTest, Get-PhaseLiveMoves). Returns a
# table by phase number with the line to show instead of the note; key NoWork lists the phases whose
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

# Runs one phase and notes its result. A run of phase 1, 2 or 5 in a session that cannot ask, or that
# stopped being able to ask on the way, is not noted: it says nothing about the phase. The phases 3, 4
# and 6 only read and write their own file: their result is noted in every session. A phase that needs
# something that is not usable here, and that no step of the wizard installs, does not start (exit code 1,
# Prereq/Show.ps1). Returns the exit code.
function Invoke-Phase {
    param([int]$Number, $Cfg)
    $phase = @($script:Phases | Where-Object { $_.Number -eq $Number })[0]
    if (Test-PhaseNeedsMissing -Number $Number -Cfg $Cfg) { return 1 }
    $couldChange = (Test-CanAsk)
    $script:PhaseNoCare = 0; $script:PhaseRepaired = 0
    $code = [int]@(& $phase.Run $Cfg)[-1]
    $notes = @{ NoCare = $script:PhaseNoCare; Repaired = $script:PhaseRepaired }
    if (($couldChange -and (Test-CanAsk)) -or $Number -in 3, 4, 6) { Save-PhaseResult -Phase $Number -Code $code @notes }
    return $code
}
