# The Windows events of a run, for support. The logs that are read come from the setting EventLogs, and
# a read takes at most EventMaxPerRead events of one log (Settings/Schema.ps1). A log that is not on
# this server, or that is switched off, is left out and named once (FACT). Only the logs of this server
# are read, each in its own try/catch: a read that fails or finds nothing is no error.
#   When a step fails: its Critical, Error and Warning events since the step began, as EVENT lines.
#   At the end of the run (and for the support zip): every event since the start of the run, in
#   HyperV-Node_<stamp>.events.csv next to the detail log.

# Looks up which of the named logs can be read here, once per run, and names the others.
function Initialize-DetailEvents {
    param([string[]]$Names, [int]$Max)
    if (-not (Test-DetailLogOpen)) { return }
    if ($Max -le 0) { $Max = [int]$script:Defaults.EventMaxPerRead }
    $found = @()
    try { $found = @(Get-WinEvent -ListLog $Names -ErrorAction SilentlyContinue | Where-Object { $_.IsEnabled }) }
    catch { $found = @() }
    $usable = @($found | ForEach-Object { "$($_.LogName)" })
    $left = @($Names | Where-Object { $usable -notcontains $_ })
    $script:DetailLog.Events = @{ Logs = $usable; Max = $Max }
    $text = "Windows event logs read: $($usable.Count) of $(@($Names).Count), at most $Max events of a log in one read"
    if ($left.Count -gt 0) { $text += "; left out (not on this server, or switched off): $($left -join ', ')" }
    Write-DetailLog -Kind 'FACT' -Text $text
}

# The logs of the run: as the settings named them, or, before the settings were read, as their default.
function Get-DetailEventSet {
    if ($null -eq $script:DetailLog.Events) {
        Initialize-DetailEvents -Names @($script:Defaults.EventLogs) -Max ([int]$script:Defaults.EventMaxPerRead)
    }
    return $script:DetailLog.Events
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

# The events of every log of the run since $Since, as rows in the order of their time.
function Get-DetailEventRows {
    param([DateTime]$Since, [int[]]$Level = @())
    $set = Get-DetailEventSet
    $rows = @(foreach ($log in @($set.Logs)) {
            foreach ($record in @(Read-DetailEvents -Log $log -Since $Since -Max $set.Max -Level $Level)) { ConvertTo-DetailEventRow -Record $record -Log $log }
        })
    return @($rows | Sort-Object -Property TimeUtc)
}

# After a failed step: its Critical, Error and Warning events since it began, one EVENT line each, with
# the first 400 characters of the message.
function Write-DetailStepEvents {
    if (-not (Test-DetailLogOpen)) { return }
    $since = $script:DetailLog.StepLocal
    if ($null -eq $since) { $since = $script:DetailLog.StartLocal }
    foreach ($row in @(Get-DetailEventRows -Since $since -Level 1, 2, 3)) {
        $message = Limit-DetailText -Text $row.Message -Max 400
        Write-DetailLog -Kind 'EVENT' -Text ('{0} | {1} | {2} | {3} | {4} | {5}' -f $row.TimeUtc, $row.Log, $row.Provider, $row.Id, $row.Level, $message)
    }
}

# The path of the events file of the run: HyperV-Node_<stamp>.events.csv next to the detail log.
function Get-DetailEventsPath {
    $path = "$($script:DetailLog.Path)"
    return ($path.Substring(0, $path.Length - '.detail.log'.Length) + '.events.csv')
}

# Writes every event of the run so far (all levels) to the events file, which is written again each
# time. A file that cannot be written is said in a FACT line; the detail log goes on.
function Save-DetailEvents {
    if (-not (Test-DetailLogOpen)) { return }
    $path = Get-DetailEventsPath
    try {
        $rows = @(Get-DetailEventRows -Since $script:DetailLog.StartLocal)
        $lines = @('"TimeUtc","Log","Provider","Id","Level","Machine","Message"') + @($rows | ConvertTo-Csv -NoTypeInformation | Select-Object -Skip 1)
        [System.IO.File]::WriteAllLines($path, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { Write-DetailLog -Kind 'FACT' -Text "the Windows events of the run were not written to $path ($(Get-DetailWhy $_))"; return }
    Write-DetailLog -Kind 'FACT' -Text "the Windows events of the run: $($rows.Count) written to $path"
}
