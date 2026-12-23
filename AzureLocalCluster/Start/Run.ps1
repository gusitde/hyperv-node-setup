# The run of Setup-AzureLocalCluster.ps1: the banner, then the page of chapter 2, or one step when -Step
# names it. The log, the detail log and the end of the run are those of chapter 1 (Start/Entry.ps1 of the
# module HyperVNode): chapter 2 writes into the same folder, with the same file names.

# The step that the script was started for, or 0 when none was named: -Step 7 to 18. -Entry is the name that
# parameter had before the steps were numbered straight through, with the numbers 20 to 30: -Entry 27 is -Step 14.
# -Entry 29 is Add a server, which is step 18 now. -Step wins when both are given.
function Get-ChapterTwoStartStep {
    param([System.Collections.IDictionary]$Bound)
    if ($null -eq $Bound) { return 0 }
    # The names are read from the keys. The table of the parameters that a script was started with has no method
    # Contains that PowerShell can call with one argument, in Windows PowerShell 5.1 or in PowerShell 7: the launcher
    # of chapter 2 ended at once with "Cannot find an overload for Contains", with a switch or without one (seen on
    # a real server).
    $given = @($Bound.Keys | ForEach-Object { "$_" })
    if ($given -contains 'Step') { return [int]$Bound['Step'] }
    if ($given -notcontains 'Entry') { return 0 }
    $old = [int]$Bound['Entry']
    if ($old -eq 29) { return 18 }
    return ($old - 13)
}

# One run. Returns its exit code: 0 done, 1 it cannot go on or is not complete (see the FAIL, WARN or STOP line),
# 2 stopped by an answer, 3 a task failed.
function Invoke-AzureLocalCluster {
    param([System.Collections.IDictionary]$Bound)
    $ErrorActionPreference = 'Stop'
    if ($null -eq $Bound) { $Bound = @{} }
    Write-Banner
    Write-Line 'INFO' 'Most tasks of chapter 2 are real. A step names its dry-run tasks: those change nothing.'
    if (Test-PreflightWrongEdition) { return 1 }
    $step = Get-ChapterTwoStartStep -Bound $Bound
    if ($step -gt 0) { return (Invoke-ChapterTwoFromPage -Key $step) }
    if (Test-CanAsk) { return (Invoke-ChapterTwoPage) }
    Write-ChapterTwoList
    return 0
}

# What Setup-AzureLocalCluster.ps1 calls: one run with a log and its detail log. $Bound holds the parameters
# that were given, $ScriptRoot the folder of Setup-AzureLocalCluster.ps1. Returns the exit code of the run.
function Start-AzureLocalCluster {
    param([System.Collections.IDictionary]$Bound, [string]$ScriptRoot)
    $script:ScriptRoot = $ScriptRoot
    $script:EmptyAnswers = 0
    $script:TypedAnswers = 0
    $script:SupportHintSaid = $false
    $logging = Start-RunLog
    if ($logging) { Start-DetailLog -LogPath $script:LogFile }
    $exitCode = 3
    $ended = $false
    try { $exitCode = [int]@(Invoke-AzureLocalCluster -Bound $Bound)[-1]; $ended = $true }
    catch { Write-RunFailed -ErrorRecord $_; $exitCode = 3; $ended = $true }
    finally { Close-Run -ExitCode $exitCode -Ended $ended -Logging $logging }
    return $exitCode
}
