# The Windows events of a run, for support. Only the logs of this server are read; the logs of a node
# only once, after a step that failed on it (Log/EventsNode.ps1). The logs come from the setting
# EventLogs: names, and * for every enabled log that holds events of the run, less the logs of the
# setting EventLogsSkip (they are read only when EventLogs names them). A read takes at most
# EventMaxPerRead events of one log (Settings/Schema.ps1). A named log that is not on this server, or
# that is switched off, is left out and named once (FACT). Each read is in its own try/catch: a read
# that fails or finds nothing is no error.
#   When a step fails: its Critical, Error and Warning events since the step began, as EVENT lines.
#   At the end of the run (and for the support zip): every event since the start of the run, in
#   HyperV-Node_<stamp>.events.csv next to the detail log.

# Looks up which of the named logs can be read here, once per run, and says in one FACT line what the
# run reads and what it leaves out.
function Initialize-DetailEvents {
    param([string[]]$Names, [string[]]$Skip = @(), [int]$Max)
    if (-not (Test-DetailLogOpen)) { return }
    if ($Max -le 0) { $Max = [int]$script:Defaults.EventMaxPerRead }
    $named = @($Names | Where-Object { $_ -and $_ -ne '*' })
    $found = @()
    if ($named.Count -gt 0) {
        try { $found = @(Get-WinEvent -ListLog $named -ErrorAction SilentlyContinue | Where-Object { $_.IsEnabled }) } catch { $found = @() }
    }
    $usable = @($found | ForEach-Object { "$($_.LogName)" })
    $script:DetailLog.Events = @{ All = (@($Names) -contains '*'); Logs = $usable; Skip = @($Skip | Where-Object { $_ -and $named -notcontains $_ })
        Max = $Max; Left = @($named | Where-Object { $usable -notcontains $_ })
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
        Initialize-DetailEvents -Names @($d.EventLogs) -Skip @($d.EventLogsSkip) -Max ([int]$d.EventMaxPerRead)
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

# The events of one log from $Since to now, at most $Max (the newest), of the levels named (1 Critical,
# 2 Error, 3 Warning; none named: every level). Nothing when the read fails or finds nothing.
function Read-DetailEvents {
    param([string]$Log, [DateTime]$Since, [int]$Max, [int[]]$Level = @())
    $filter = @{ LogName = $Log; StartTime = $Since }
    if (@($Level).Count -gt 0) { $filter.Level = $Level }
    try { return @(Get-WinEvent -FilterHashtable $filter -MaxEvents $Max -ErrorAction Stop) }
    catch { return @() }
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

# The events of the logs of the run since $Since: @{ Rows (in the order of their time); States (the logs
# read); Skipped; Why } (Get-DetailReadLogs).
function Get-DetailEventRead {
    param([DateTime]$Since, [int[]]$Level = @())
    $set = Get-DetailEventSet
    $logs = Get-DetailReadLogs -Set $set -Since $Since
    $rows = @()
    $states = @()
    foreach ($log in @($logs.Read)) {
        $states += $log
        $rows += @(Read-DetailEvents -Log $log -Since $Since -Max $set.Max -Level $Level | ForEach-Object { ConvertTo-DetailEventRow -Record $_ -Log $log })
    }
    return @{ Rows = @($rows | Sort-Object -Property TimeUtc); States = $states; Skipped = @($logs.Skipped); Why = $logs.Why }
}

# After a failed step: its Critical, Error and Warning events since it began, one EVENT line each; and
# a list of the logs that could not be read is said in one FACT line.
function Write-DetailStepEvents {
    if (-not (Test-DetailLogOpen)) { return }
    $since = $script:DetailLog.StepLocal
    if ($null -eq $since) { $since = $script:DetailLog.StartLocal }
    $read = Get-DetailEventRead -Since $since -Level 1, 2, 3
    foreach ($row in @($read.Rows)) { Write-DetailEventLine -Row $row }
    if ($read.Why) { Write-DetailLog -Kind 'FACT' -Text "the events of the step did not all come in: $($read.Why)" }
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
# time, and says in one FACT line how many, which logs were read and which logs with events of the
# run EventLogsSkip left out. A file that cannot be written is said; the log goes on.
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
