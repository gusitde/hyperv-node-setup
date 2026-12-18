# The entry of a run: the banner, the server, the settings, then the first page. A run that names a
# step (or the read-only check) does that one thing and ends: that is for a scheduled run.

# One run. Returns its exit code: 0 done, 1 it cannot go on or is not complete (see the FAIL, WARN
# or STOP line), 2 stopped by the operator, 3 a task failed, 10 Windows must restart first.
function Invoke-HyperVNode {
    param([System.Collections.IDictionary]$Bound)
    $ErrorActionPreference = 'Stop'
    if ($null -eq $Bound) { $Bound = @{} }
    Write-Banner
    if (Get-Preflight) { return 1 }
    $resolved = Resolve-Config -Bound $Bound
    if ($resolved.Code -ne 0) { return $resolved.Code }
    $cfg = $resolved.Cfg
    Write-DetailSettings -Cfg $cfg
    if ($cfg.CheckReady) { return (Invoke-CheckReady -Cfg $cfg) }
    if ([int]$cfg.Phase -gt 0) { return (Invoke-Phase -Number ([int]$cfg.Phase) -Cfg $cfg) }
    if (Test-CanAsk) { return (Invoke-FirstPage -Cfg $cfg) }
    Write-Line 'INFO' 'This session cannot ask: the first page is left out, and step 1 shows its dry run. -Phase 1 to 6 names another step.'
    return (Invoke-Phase -Number 1 -Cfg $cfg)
}

# The path of a new log in a folder: HyperV-Node_<date-time>.log, with -2, -3 ... behind the time
# when a run of the same second has that name already (two scheduled tasks at one trigger).
function Get-NewLogPath {
    param([string]$Folder, [string]$Stamp)
    $path = Join-Path $Folder "HyperV-Node_$Stamp.log"
    for ($n = 2; $n -le 99 -and (Test-Path -LiteralPath $path); $n++) { $path = Join-Path $Folder "HyperV-Node_$Stamp-$n.log" }
    return $path
}

# Starts the log of a run: next to the script, or in TEMP when that folder cannot be written.
# Returns true when a log is being written.
function Start-RunLog {
    $stamp = Get-TimeStamp 'yyyyMMdd-HHmmss'
    foreach ($dir in @((Get-ScriptFolder), [System.IO.Path]::GetTempPath())) {
        if (-not $dir) { continue }
        $script:LogFile = Get-NewLogPath -Folder $dir -Stamp $stamp
        try { $null = Start-Transcript -Path $script:LogFile -ErrorAction Stop; return $true } catch { $script:LogFile = '' }
    }
    Write-Host 'No log file could be written.' -ForegroundColor Yellow
    return $false
}

# The last line of a run, for the log: how it ended, as its exit code and in words. A run that is
# stopped from outside (Ctrl+C, a closed window) gets no such line: a log without it was cut short.
function Write-RunEnd {
    param([int]$ExitCode)
    $words = @{ '0' = 'done'; '1' = 'it cannot go on, or it is not complete: see the FAIL, WARN or STOP line'; '2' = 'stopped by you'
        '3' = 'a task failed'; '10' = 'Windows must restart first'
        '11' = 'this folder holds a new version of the wizard, or the files of an earlier install: start it again' }
    Write-Line 'INFO' "Exit code $ExitCode`: $($words["$ExitCode"])."
}

# An error that nothing else caught, at the top of the wizard: FAILED with its message (shown cleaned:
# it can carry a name from outside), and the full error in the detail log.
function Write-RunFailed {
    param($ErrorRecord)
    $said = 'FAILED: ' + (ConvertTo-ShownText "$($ErrorRecord.Exception.Message)")
    Write-Host $said -ForegroundColor Red
    Write-DetailFailure -What $said -ErrorRecord $ErrorRecord
}

# What Setup-HyperVNode.ps1 calls: one run with a log and its detail log (Log/DetailLog.ps1). $Bound
# holds the parameters that were given, $ScriptRoot the folder of Setup-HyperVNode.ps1. A run that ends
# with a failed task names helper L before its exit line, unless the first page did. Returns the exit
# code of the run.
function Start-HyperVNode {
    param([System.Collections.IDictionary]$Bound, [string]$ScriptRoot)
    $script:ScriptRoot = $ScriptRoot
    $script:EmptyAnswers = 0
    $script:TypedAnswers = 0
    $script:SupportHintSaid = $false
    Reset-PrereqFeatures
    $logging = Start-RunLog
    if ($logging) { Start-DetailLog -LogPath $script:LogFile }
    $exitCode = 3
    $ended = $false
    try { $exitCode = [int]@(Invoke-HyperVNode -Bound $Bound)[-1]; $ended = $true }
    catch { Write-RunFailed -ErrorRecord $_; $exitCode = 3; $ended = $true }
    finally { Close-Run -ExitCode $exitCode -Ended $ended -Logging $logging }
    return $exitCode
}

# The end of a run, in the order that leaves the most behind when the window is closed on the way (that
# ends the process where it is): the exit line (after a failed task the line that names helper L before
# it), the END entry of the detail log, which says that the Windows events of the run follow in their
# file, the close of the run's log, and last the read of the Windows events (it can take a minute: an INFO
# line says so first, so that the wait does not look like a hang), with its FACT entry after END
# (Close-DetailLog). A run stopped from outside ($Ended false) has no exit line.
function Close-Run {
    param([int]$ExitCode, [bool]$Ended, [bool]$Logging)
    if ($Ended) { Write-SupportZipHint -ExitCode $ExitCode -AtEnd; Write-RunEnd -ExitCode $ExitCode }
    Write-DetailEnd -ExitCode $ExitCode -Ended $Ended
    if ($Logging) {
        try { $null = Stop-Transcript -ErrorAction Stop } catch { $null = $_ }
        Write-Host "Log: $script:LogFile"
    }
    if (Test-DetailLogOpen) { Write-Line 'INFO' 'Reading the Windows events of the run for the log: this can take a minute.' }
    Close-DetailLog -ExitCode $ExitCode -Ended $Ended
}
