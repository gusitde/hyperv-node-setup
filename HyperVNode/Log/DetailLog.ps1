# The detail log of a run, for support: HyperV-Node_<stamp>.detail.log, next to the log of the run
# (the transcript HyperV-Node_<stamp>.log) and with its stamp. One entry per line:
#     2026-01-31T10:15:02.123Z | +00:03:11.4 | KIND   | text
# the time in UTC, the time since the start of the run, the kind and the text; a text of several lines
# goes on in lines that start with four spaces. The kinds: FACT (the head of the run, Log/Facts.ps1),
# LINE (what the wizard wrote to the console through its own writers), ASK and ANSWER (every question
# and how it was answered; a secret answer is "(not shown)"), TASK (the begin and the end of every
# task), ERROR (the full error, Log/Errors.ps1), EVENT (what Windows logged while a task failed,
# Log/Events.ps1) and END (the exit code and the total time). END is not the last entry: after it come
# the LINE that says the Windows events of the run are read, and the FACT of that read (Close-Run).
# The log never stops, slows or changes a run: every part of it is in try/catch, the first part that
# fails is said once (WARN) and nothing more is written in that run. Without an open detail log (the
# tests, a part used alone) every function of these files returns at once and touches nothing.

$script:DetailLog = $null

# True when a detail log is open and is still written.
function Test-DetailLogOpen {
    return ($null -ne $script:DetailLog -and -not $script:DetailLog.Dead)
}

# The path of the open detail log, or ''.
function Get-DetailLogPath {
    if (-not (Test-DetailLogOpen)) { return '' }
    return "$($script:DetailLog.Path)"
}

# Opens the detail log of the transcript at $LogPath: the same folder and stamp, .detail.log for .log.
# Nothing is written yet. Without a transcript no detail log is opened.
function Open-DetailLog {
    param([string]$LogPath)
    $script:DetailLog = $null
    if (-not $LogPath) { return }
    $script:DetailLog = @{ Path = [System.IO.Path]::ChangeExtension($LogPath, '.detail.log'); Watch = [System.Diagnostics.Stopwatch]::StartNew()
        StartLocal = [DateTime]::Now; Dead = $false; StepUtc = $null; StepLocal = $null; Events = $null; EndSaid = $false
    }
}

# Opens the detail log and writes its head (the facts). Whatever fails here leaves no detail log open.
function Start-DetailLog {
    param([string]$LogPath)
    try { Open-DetailLog -LogPath $LogPath; Write-DetailFacts }
    catch { $script:DetailLog = $null }
}

# An error in one line: its type and the first line of its message.
function Get-DetailWhy {
    param($ErrorRecord)
    return ("$($ErrorRecord.Exception.GetType().Name): " + ("$($ErrorRecord.Exception.Message)" -split '\r?\n')[0])
}

# After the first part that fails: nothing more is written in this run, and that is said once.
function Stop-DetailLog {
    param([string]$Why)
    if ($null -eq $script:DetailLog -or $script:DetailLog.Dead) { return }
    $script:DetailLog.Dead = $true
    Write-Line 'WARN' ("The detail log $($script:DetailLog.Path) is not written any more ($Why). The run goes on, and its log " +
        '(the transcript) is still written.')
}

# A time span as hours:minutes:seconds.tenths; the hours go on past 24.
function Format-DetailSince {
    param([TimeSpan]$Span)
    $rest = $Span.ToString('mm\:ss\.f', [System.Globalization.CultureInfo]::InvariantCulture)
    return ('{0:00}:{1}' -f [int][math]::Floor($Span.TotalHours), $rest)
}

# A time in UTC, as every entry and every event of the detail log carries it (now by default).
function Get-DetailUtcText {
    param([DateTime]$Time = [DateTime]::UtcNow)
    return $Time.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", [System.Globalization.CultureInfo]::InvariantCulture)
}

# One entry as text: the head, the first line of the text, every further line behind four spaces. Every
# line is cleaned as the console cleans it (ConvertTo-ShownText): a name from outside moves no cursor.
function Format-DetailLine {
    param([string]$Kind, [string]$Text)
    $lines = @("$Text".TrimEnd("`r", "`n") -split '\r?\n')
    $head = '{0} | +{1} | {2,-6} | ' -f (Get-DetailUtcText), (Format-DetailSince $script:DetailLog.Watch.Elapsed), $Kind
    $out = New-Object System.Text.StringBuilder
    $null = $out.Append($head + (ConvertTo-ShownText $lines[0])).Append("`r`n")
    foreach ($more in @($lines | Select-Object -Skip 1)) { $null = $out.Append('    ' + (ConvertTo-ShownText $more)).Append("`r`n") }
    return $out.ToString()
}

# The one write to the file (UTF-8 without a byte order mark). The file is opened and closed for each
# entry: what is written is on the disk, also when the window is closed the next moment.
function Add-DetailLogText {
    param([string]$Path, [string]$Text)
    [System.IO.File]::AppendAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

# Writes one entry of a kind. Returns at once when no detail log is open.
function Write-DetailLog {
    param([string]$Kind, [string]$Text)
    if (-not (Test-DetailLogOpen)) { return }
    try { Add-DetailLogText -Path $script:DetailLog.Path -Text (Format-DetailLine -Kind $Kind -Text $Text) }
    catch { Stop-DetailLog -Why (Get-DetailWhy $_) }
}

# The END entry of the run: the exit code, the total time, and the file that the Windows events of the
# run follow in. Written once. $Ended is false for a run that was stopped from outside (Ctrl+C, a closed
# window): it has no exit code.
function Write-DetailEnd {
    param([int]$ExitCode, [bool]$Ended = $true)
    if (-not (Test-DetailLogOpen) -or $script:DetailLog.EndSaid) { return }
    $script:DetailLog.EndSaid = $true
    try { Write-DetailLog -Kind 'END' -Text (Get-DetailEndText -ExitCode $ExitCode -Ended $Ended) } catch { $null = $_ }
}

# The close of the detail log: the END entry when it is not written yet, then the Windows events of the
# run go into their file (Log/Events.ps1), with their FACT entry after END, and the detail log is closed.
function Close-DetailLog {
    param([int]$ExitCode, [bool]$Ended = $true)
    if (Test-DetailLogOpen) {
        Write-DetailEnd -ExitCode $ExitCode -Ended $Ended
        try { Save-DetailEvents } catch { $null = $_ }
    }
    $script:DetailLog = $null
}

# The text of the END entry: the exit code and the total time, and the file that the Windows events of the
# run follow in (they are read after it, so a log whose last entry is END, or the LINE that says they are
# read, was closed while they were read).
# A run stopped from outside also says that the lines 'TerminatingError(): "The pipeline has been stopped."'
# of its console log belong to that stop: PowerShell writes one for each command the stop ran through.
function Get-DetailEndText {
    param([int]$ExitCode, [bool]$Ended)
    $total = 'total time ' + (Format-DetailSince $script:DetailLog.Watch.Elapsed)
    $follow = "the Windows events of the run follow in $(Get-DetailEventsPath)"
    if (-not $Ended) {
        return ("the run was stopped from outside (Ctrl+C or a closed window): no exit code, $total; the lines 'TerminatingError(): " +
            "`"The pipeline has been stopped.`"' in the log of the console belong to this stop and are not errors; $follow")
    }
    return "exit code $(Format-DetailCode $ExitCode), $total; $follow"
}

# The answer to a typed question (Read-Answer): what was typed, or Enter with the default the prompt
# showed in [brackets]. Never called for a password: those have their own readers.
function Write-DetailAnswer {
    param([string]$Prompt, [string]$Answer)
    if (-not (Test-DetailLogOpen)) { return }
    $text = "typed: $Answer"
    if (-not "$Answer".Trim()) { $text = 'Enter (nothing typed)' }
    if (-not "$Answer".Trim() -and $Prompt -match '\[([^\]]*)\]') { $text = "Enter: the default [$($Matches[1])]" }
    Write-DetailLog -Kind 'ANSWER' -Text $text
}

# A numbered list as its question (Read-Choice): the question, then every choice with its number or key, in the
# order the list showed them ($KeysFirst: the choices with a key of their own came first).
function Write-DetailChoice {
    param([string]$Question, [string[]]$Options, [int]$From, [string[]]$Key = @(), [string[]]$KeyText = @(), [switch]$KeysFirst)
    if (-not (Test-DetailLogOpen)) { return }
    try {
        $numbered = @(for ($i = 0; $i -lt @($Options).Count; $i++) { '{0,2}) {1}' -f ($i + $From), $Options[$i] })
        $keyed = @(for ($k = 0; $k -lt @($Key).Count; $k++) { '{0,2}) {1}' -f $Key[$k], $KeyText[$k] })
        $lines = @($Question) + $numbered + $keyed
        if ($KeysFirst) { $lines = @($Question) + $keyed + $numbered }
        Write-DetailLog -Kind 'ASK' -Text ($lines -join "`n")
    }
    catch { Stop-DetailLog -Why (Get-DetailWhy $_) }
}

# A list in which lines are marked (a window or the console list): the lines that were marked, or that
# it was cancelled. Returns the answer as it came.
function Write-DetailMarked {
    param([string[]]$Lines, $Answer)
    if (-not (Test-DetailLogOpen)) { return $Answer }
    try {
        $text = 'cancelled: nothing marked'
        if (-not $Answer.Cancelled) { $text = "marked:`n" + (@($Answer.Indexes | ForEach-Object { $Lines[[int]$_] }) -join "`n") }
        Write-DetailLog -Kind 'ANSWER' -Text $text
    }
    catch { Stop-DetailLog -Why (Get-DetailWhy $_) }
    return $Answer
}
