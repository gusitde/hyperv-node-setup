# The Windows events of a run, for support. Only the logs of this server are read; the logs of a node
# only once, after a step that failed on it (Log/EventsNode.ps1). The logs come from the setting
# EventLogs: names, and * for every enabled log that holds events of the run, less the logs of the
# setting EventLogsSkip (they are read only when EventLogs names them). A read takes at most
# EventMaxPerRead events of one log (Settings/Schema.ps1). A named log that is not on this server, or
# that is switched off, is left out and named once (FACT). Each read is in its own try/catch, and each
# log says what its read came to: its events, none in the span, the newest of them only, or not read.
#   When a step fails: its Critical, Error and Warning events since the step began, as EVENT lines.
#   At the end of the run (and for the support zip): every event since the start of the run, in
#   HyperV-Node_<stamp>.events.csv next to the detail log.

# Looks up which of the named logs can be read here, once per run, and says in one FACT line what the
# run reads and what it leaves out.
function Initialize-DetailEvents {
    param([string[]]$Names, [string[]]$Skip = @(), [int]$Max, [int]$NodeSeconds = 0)
    if (-not (Test-DetailLogOpen)) { return }
    if ($Max -le 0) { $Max = [int]$script:Defaults.EventMaxPerRead }
    if ($NodeSeconds -le 0) { $NodeSeconds = [int]$script:Defaults.EventNodeSeconds }
    $named = @($Names | Where-Object { $_ -and $_ -ne '*' })
    $found = @()
    if ($named.Count -gt 0) {
        try { $found = @(Get-WinEvent -ListLog $named -ErrorAction SilentlyContinue | Where-Object { $_.IsEnabled }) } catch { $found = @() }
    }
    $usable = @($found | ForEach-Object { "$($_.LogName)" })
    $script:DetailLog.Events = @{ All = (@($Names) -contains '*'); Logs = $usable; Skip = @($Skip | Where-Object { $_ -and $named -notcontains $_ })
        Max = $Max; NodeSeconds = $NodeSeconds; Left = @($named | Where-Object { $usable -notcontains $_ })
    }
    Write-DetailLog -Kind 'FACT' -Text (Get-DetailEventsSaid -Set $script:DetailLog.Events -Named $named.Count)
}

# The FACT line of the logs of the run: what is read, at most how many events, what is left out.
function Get-DetailEventsSaid {
    param($Set, [int]$Named)
    $text = "Windows event logs read: $(@($Set.Logs).Count) of $Named"
    if ($Set.All) {
        $text = 'Windows event logs read: every enabled log that holds events of the run (EventLogs *)'
        if (@($Set.Logs).Count -gt 0) { $text += ", and $(@($Set.Logs) -join ', ')" }
    }
    $text += ", at most $($Set.Max) events of a log in one read"
    if (@($Set.Left).Count -gt 0) { $text += "; left out (not on this server, or switched off): $(@($Set.Left) -join ', ')" }
    if ($Set.All -and @($Set.Skip).Count -gt 0) { $text += "; never read unless named (EventLogsSkip): $(@($Set.Skip) -join ', ')" }
    return ($text + '. Only the events of this server are read: those of a node only after a step that failed on it.')
}

# The logs of the run: as the settings named them, or, before the settings were read, as their default.
function Get-DetailEventSet {
    if ($null -eq $script:DetailLog.Events) {
        $d = $script:Defaults
        Initialize-DetailEvents -Names @($d.EventLogs) -Skip @($d.EventLogsSkip) -Max ([int]$d.EventMaxPerRead) -NodeSeconds ([int]$d.EventNodeSeconds)
    }
    return $script:DetailLog.Events
}

# The logs one read takes now: the named ones that are here, and with * every enabled log that holds
# events since $Since (its file was written since then), less those of EventLogsSkip. Returns @{ Read;
# Skipped (logs with events that EventLogsSkip left out); Why (the list of the logs could not be read) }.
function Get-DetailReadLogs {
    param($Set, [DateTime]$Since)
    $out = @{ Read = @($Set.Logs); Skipped = @(); Why = '' }
    if (-not $Set.All) { return $out }
    try { $live = @(Get-WinEvent -ListLog * -ErrorAction SilentlyContinue | Where-Object { Test-DetailLogWritten -Log $_ -Since $Since }) }
    catch { $out.Why = "the list of the logs of this server could not be read ($($_.Exception.GetType().Name))"; return $out }
    $names = @($live | ForEach-Object { "$($_.LogName)" })
    $out.Skipped = @($names | Where-Object { $Set.Skip -contains $_ })
    $out.Read = @(@($Set.Logs) + @($names | Where-Object { $Set.Skip -notcontains $_ }) | Select-Object -Unique)
    return $out
}

# True for a log that is switched on and holds events, and whose file Windows wrote since $Since.
function Test-DetailLogWritten {
    param($Log, [DateTime]$Since)
    return ([bool]$Log.IsEnabled -and $Log.RecordCount -gt 0 -and $null -ne $Log.LastWriteTime -and $Log.LastWriteTime -ge $Since)
}

# One read of one log: its events from $Since to now, at most $Max (the newest), of the levels named (1
# Critical, 2 Error, 3 Warning; none named: every level). One more than $Max is asked for, so that a
# log with more is told from one with exactly $Max. Returns @{ Records; State }: State is "1 event",
# "<n> events", "none in the span", "the newest <n>: more were logged" or "not read (<type of the error>)".
# Windows is asked quietly: its "no events were found" is an answer, not an error, and is written
# nowhere (asked with Stop it would put a TerminatingError line into the run's log); any other error
# is "not read", which the FACT lines of the events say.
function Read-DetailEvents {
    param([string]$Log, [DateTime]$Since, [int]$Max, [int[]]$Level = @())
    $filter = @{ LogName = $Log; StartTime = $Since }
    if (@($Level).Count -gt 0) { $filter.Level = $Level }
    $bad = @()
    try { $got = @(Get-WinEvent -FilterHashtable $filter -MaxEvents ($Max + 1) -ErrorAction SilentlyContinue -ErrorVariable bad) }
    catch { $got = @(); $bad = @($_) }
    $real = @($bad | Where-Object { "$($_.FullyQualifiedErrorId)" -notlike 'NoMatchingEventsFound*' }) | Select-Object -First 1
    if ($real) { return @{ Records = @(); State = "not read ($($real.Exception.GetType().Name))" } }
    if ($got.Count -eq 0) { return @{ Records = @(); State = 'none in the span' } }
    if ($got.Count -eq 1) { return @{ Records = $got; State = '1 event' } }
    if ($got.Count -le $Max) { return @{ Records = $got; State = "$($got.Count) events" } }
    return @{ Records = @($got[0..($Max - 1)]); State = "the newest ${Max}: more were logged" }
}

# One event as a row: TimeUtc, Log, Provider, Id, Level, Machine, Message (on one line). A part of the
# event that cannot be read stays empty.
function ConvertTo-DetailEventRow {
    param($Record, [string]$Log)
    $message = ''
    $level = "$($Record.Level)"
    try { $message = ("$($Record.Message)" -replace '\s*\r?\n\s*', ' ').Trim() } catch { $message = '' }
    try { if ("$($Record.LevelDisplayName)") { $level = "$($Record.LevelDisplayName)" } } catch { $level = "$($Record.Level)" }
    $time = ''
    if ($Record.TimeCreated) { $time = Get-DetailUtcText -Time ([DateTime]$Record.TimeCreated) }
    return [pscustomobject]@{ TimeUtc = $time; Log = $Log; Provider = "$($Record.ProviderName)"; Id = $Record.Id; Level = $level
        Machine = "$($Record.MachineName)"; Message = $message }
}

# The events of the logs of the run since $Since: @{ Rows (in the order of their time); States ("<log>:
# <what its read came to>", one per log read); Skipped; Why } (Get-DetailReadLogs).
function Get-DetailEventRead {
    param([DateTime]$Since, [int[]]$Level = @())
    $set = Get-DetailEventSet
    $logs = Get-DetailReadLogs -Set $set -Since $Since
    $rows = @()
    $states = @()
    foreach ($log in @($logs.Read)) {
        $one = Read-DetailEvents -Log $log -Since $Since -Max $set.Max -Level $Level
        $states += "${log}: $($one.State)"
        $rows += @($one.Records | ForEach-Object { ConvertTo-DetailEventRow -Record $_ -Log $log })
    }
    return @{ Rows = @($rows | Sort-Object -Property TimeUtc); States = $states; Skipped = @($logs.Skipped); Why = $logs.Why }
}

# What of a read did not come in whole: the list of the logs that could not be read, and each log that
# was cut or not read ('' when every log came in whole or had nothing).
function Get-DetailEventGaps {
    param($Read)
    $gaps = @($Read.States | Where-Object { $_ -notmatch ': (1 event|\d+ events|none in the span)$' })
    if ($Read.Why) { $gaps = @($Read.Why) + $gaps }
    return ($gaps -join '; ')
}

# After a failed step: its Critical, Error and Warning events since it began, one EVENT line each; then
# one FACT line for the logs that were cut or not read.
function Write-DetailStepEvents {
    if (-not (Test-DetailLogOpen)) { return }
    $since = $script:DetailLog.StepLocal
    if ($null -eq $since) { $since = $script:DetailLog.StartLocal }
    $read = Get-DetailEventRead -Since $since -Level 1, 2, 3
    foreach ($row in @($read.Rows)) { Write-DetailEventLine -Row $row }
    $gaps = Get-DetailEventGaps -Read $read
    if ($gaps) { Write-DetailLog -Kind 'FACT' -Text "the events of the step did not all come in: $gaps" }
}

# One EVENT line: the time, the log, the provider, the id, the level, the first 400 characters of the
# message, and the computer when it is not this server ($Machine).
function Write-DetailEventLine {
    param($Row, [string]$Machine = '')
    $message = Limit-DetailText -Text $Row.Message -Max 400
    $log = $Row.Log
    if ($Machine) { $log = "$Machine $log" }
    Write-DetailLog -Kind 'EVENT' -Text ('{0} | {1} | {2} | {3} | {4} | {5}' -f $Row.TimeUtc, $log, $Row.Provider, $Row.Id, $Row.Level, $message)
}

# The path of the events file of the run: HyperV-Node_<stamp>.events.csv next to the detail log.
function Get-DetailEventsPath {
    $path = "$($script:DetailLog.Path)"
    return ($path.Substring(0, $path.Length - '.detail.log'.Length) + '.events.csv')
}

# Writes every event of the run so far (all levels) to the events file, which is written again each
# time, and says in one FACT line how many, what the read of each log came to and which logs with
# events of the run EventLogsSkip left out. A file that cannot be written is said; the log goes on.
function Save-DetailEvents {
    if (-not (Test-DetailLogOpen)) { return }
    $path = Get-DetailEventsPath
    try {
        $read = Get-DetailEventRead -Since $script:DetailLog.StartLocal
        $lines = @('"TimeUtc","Log","Provider","Id","Level","Machine","Message"') + @($read.Rows | ConvertTo-Csv -NoTypeInformation | Select-Object -Skip 1)
        [System.IO.File]::WriteAllLines($path, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { Write-DetailLog -Kind 'FACT' -Text "the Windows events of the run were not written to $path ($(Get-DetailWhy $_))"; return }
    $text = @("the Windows events of the run: $(@($read.Rows).Count) written to $path") + @($read.States | ForEach-Object { "read: $_" })
    if (@($read.Skipped).Count -gt 0) { $text += "left out by EventLogsSkip, with events of the run: $(@($read.Skipped) -join ', ')" }
    if ($read.Why) { $text += $read.Why }
    Write-DetailLog -Kind 'FACT' -Text ($text -join "`n")
}
