# The six phases, and what the first page knows about them: the result of the last run of each,
# kept next to the script. It is a note for the operator, not a proof: a phase reads the real
# state of the server every time it runs.

$script:Phases = @(
    @{ Number = 1; Title = 'Set up this node'; Run = { param($Cfg) Invoke-PhaseSetup -Cfg $Cfg } }
    @{ Number = 2; Title = 'Link with the cluster'; Run = { param($Cfg) Invoke-PhaseLink -Cfg $Cfg } }
    @{ Number = 3; Title = 'Scan both sides'; Run = { param($Cfg) Invoke-PhaseScan -Cfg $Cfg } }
    @{ Number = 4; Title = 'Create the report'; Run = { param($Cfg) Invoke-PhaseReport -Cfg $Cfg } }
    @{ Number = 5; Title = 'Move VMs'; Run = { param($Cfg) Invoke-PhaseMove -Cfg $Cfg } }
    @{ Number = 6; Title = 'Migration report'; Run = { param($Cfg) Invoke-PhaseMigration -Cfg $Cfg } }
)
$script:PhaseResultWords = @{ 0 = 'done'; 1 = 'not complete'; 2 = 'stopped by you'; 3 = 'a step failed'; 10 = 'waits for the restart of Windows' }

function Get-PhaseStatePath {
    return (Get-OutputPath -Name 'HyperV-Node.phases.json')
}

# Reads the notes. Returns a table by phase number ('1' to '6'): empty when there is no file,
# when it cannot be read, or when another server wrote it.
function Read-PhaseState {
    $state = @{}
    $path = Get-PhaseStatePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $state }
    try { $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { return $state }
    if ("$($saved._computer)" -ne "$env:COMPUTERNAME") { return $state }
    foreach ($p in @($saved.PSObject.Properties | Where-Object { $_.Name -match '\A[1-6]\z' })) { $state[$p.Name] = $p.Value }
    return $state
}

# Notes the result of a phase that just ran. A note that cannot be written is left out: the first
# page then says "not run yet", and the phase itself still reads the truth.
function Save-PhaseResult {
    param([int]$Phase, [int]$Code)
    $state = Read-PhaseState
    $state["$Phase"] = [pscustomobject]@{ code = $Code; at = (Get-TimeStamp) }
    $out = [ordered]@{ _note = 'The result of the last run of each phase, as the first page of Setup-HyperVNode shows it.' }
    $out['_computer'] = "$env:COMPUTERNAME"
    foreach ($key in @($state.Keys | Sort-Object)) { $out[$key] = $state[$key] }
    try { ConvertTo-Json -InputObject $out -Depth 3 | Set-Content -LiteralPath (Get-PhaseStatePath) -Encoding UTF8 -ErrorAction Stop }
    catch { $null = $_ }
}

# What the first page says after the name of a phase.
function Get-PhaseStateText {
    param([hashtable]$State, [int]$Phase)
    $note = $State["$Phase"]
    if (-not $note) { return 'not run yet' }
    $word = $script:PhaseResultWords[[int]$note.code]
    if (-not $word) { $word = "ended with code $($note.code)" }
    return "$word ($($note.at))"
}

# The phase the first page offers: the first of the phases 1 to 4 that is not done, or whose line
# says it has work again ($Live). Phase 5 moves VMs: it is never offered, its number is typed. Phase
# 6 reports what phase 5 moved: its number is typed too.
function Get-NextPhase {
    param([hashtable]$State, [hashtable]$Live = @{})
    foreach ($n in 1..4) {
        if (-not $State["$n"] -or [int]$State["$n"].code -ne 0 -or $Live.ContainsKey("$n")) { return $n }
    }
    return 4
}

# Phase 1 noted done while the test VM is not on this server (its dry run would build it again): the
# line for it, or ''. One read of this server's VMs, only then; when Hyper-V's commands are not here
# or the read fails, the note stands.
function Get-PhaseLiveTest {
    param($Cfg, [hashtable]$State)
    $note = $State['1']
    if (-not $note -or [int]$note.code -ne 0 -or -not "$($Cfg.VMName)") { return '' }
    if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) { return '' }
    try { $vms = @(Get-VM -ErrorAction Stop | Where-Object { "$($_.Name)" -eq "$($Cfg.VMName)" }) } catch { return '' }
    if ($vms.Count -eq 0) { return "has work again: the test VM $($Cfg.VMName) is not on this server (done $($note.at))" }
    return ''
}

# Phase 5 when the record of the moves holds a move by copy that began and did not end: the line for
# it, or ''. The record is a file next to the script; the servers are read by the lines of the page.
function Get-PhaseLiveMoves {
    try { $open = @(Get-MoveCopyOpen -Record (Read-MoveRecord)) } catch { return '' }
    if ($open.Count -eq 0) { return '' }
    return "broken off: the move by copy of $(@($open | ForEach-Object { "$($_.vm) ($($_.at))" }) -join ', ') did not end"
}

# What the first page reads now, beyond the notes (Get-PhaseLiveTest, Get-PhaseLiveMoves). Returns a
# table by phase number with the line to show instead of the note.
function Get-PhaseLive {
    param($Cfg, [hashtable]$State)
    $live = @{}
    $test = Get-PhaseLiveTest -Cfg $Cfg -State $State
    if ($test) { $live['1'] = $test }
    $moves = Get-PhaseLiveMoves
    if ($moves) { $live['5'] = $moves }
    return $live
}

# Runs one phase and notes its result. A run of phase 1, 2 or 5 in a session that cannot ask, or that
# stopped being able to ask on the way, is not noted: it says nothing about the phase. The phases 3, 4
# and 6 only read and write their own file: their result is noted in every session.
# Returns the exit code.
function Invoke-Phase {
    param([int]$Number, $Cfg)
    $phase = @($script:Phases | Where-Object { $_.Number -eq $Number })[0]
    $couldChange = (Test-CanAsk)
    $code = [int]@(& $phase.Run $Cfg)[-1]
    if (($couldChange -and (Test-CanAsk)) -or $Number -in 3, 4, 6) { Save-PhaseResult -Phase $Number -Code $code }
    return $code
}
