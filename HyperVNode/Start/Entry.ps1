# The entry of a run: the banner, the server, the settings, then the first page. A run that names a
# phase (or the read-only check) does that one thing and ends: that is for a scheduled run.

# One run. Returns its exit code: 0 done, 1 it cannot go on (see the FAIL line), 2 stopped by the
# operator, 3 a step failed, 10 Windows must restart first.
function Invoke-HyperVNode {
    param([System.Collections.IDictionary]$Bound)
    $ErrorActionPreference = 'Stop'
    if ($null -eq $Bound) { $Bound = @{} }
    Write-Banner
    if (Get-Preflight) { return 1 }
    $resolved = Resolve-Config -Bound $Bound
    if ($resolved.Code -ne 0) { return $resolved.Code }
    $cfg = $resolved.Cfg
    if ($cfg.CheckReady) { return (Invoke-CheckReady -Cfg $cfg) }
    if ([int]$cfg.Phase -gt 0) { return (Invoke-Phase -Number ([int]$cfg.Phase) -Cfg $cfg) }
    if (Test-CanAsk) { return (Invoke-FirstPage -Cfg $cfg) }
    Write-Line 'INFO' 'This session cannot ask: the first page is left out, and phase 1 shows its dry run. -Phase 1 to 4 names another phase.'
    return (Invoke-Phase -Number 1 -Cfg $cfg)
}

# Starts the log of a run: next to the script, or in TEMP when that folder cannot be written.
# Returns true when a log is being written.
function Start-RunLog {
    $logName = 'HyperV-Node_{0:yyyyMMdd-HHmmss}.log' -f (Get-Date)
    foreach ($dir in @((Get-ScriptFolder), [System.IO.Path]::GetTempPath())) {
        if (-not $dir) { continue }
        $script:LogFile = Join-Path $dir $logName
        try { $null = Start-Transcript -Path $script:LogFile -ErrorAction Stop; return $true } catch { $script:LogFile = '' }
    }
    Write-Host 'No log file could be written.' -ForegroundColor Yellow
    return $false
}

# What Setup-HyperVNode.ps1 calls: one run with a log. $Bound holds the parameters that were given,
# $ScriptRoot the folder of Setup-HyperVNode.ps1. Returns the exit code of the run.
function Start-HyperVNode {
    param([System.Collections.IDictionary]$Bound, [string]$ScriptRoot)
    $script:ScriptRoot = $ScriptRoot
    $script:EmptyAnswers = 0
    $script:TypedAnswers = 0
    $logging = Start-RunLog
    $exitCode = 3
    try { $exitCode = [int]@(Invoke-HyperVNode -Bound $Bound)[-1] }
    catch { Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red; $exitCode = 3 }
    finally {
        if ($logging) { $null = Stop-Transcript; Write-Host "Log: $script:LogFile" }
    }
    return $exitCode
}
