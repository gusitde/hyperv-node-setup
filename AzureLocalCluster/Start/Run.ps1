# The run of Setup-AzureLocalCluster.ps1: the banner, then the page of chapter 2, or one entry when -Entry
# names it. The log, the detail log and the end of the run are those of chapter 1 (Start/Entry.ps1 of the
# module HyperVNode): chapter 2 writes into the same folder, with the same file names.

# One run. Returns its exit code: 0 done, 1 it cannot go on (see the FAIL line), 2 stopped by an answer.
function Invoke-AzureLocalCluster {
    param([System.Collections.IDictionary]$Bound)
    $ErrorActionPreference = 'Stop'
    if ($null -eq $Bound) { $Bound = @{} }
    Write-Banner
    Write-Line 'INFO' 'Chapter 2 in this version is a dry run, except the steps that an entry names as real. A dry step changes nothing.'
    if (Test-PreflightWrongEdition) { return 1 }
    if ($Bound.ContainsKey('Entry')) { return (Invoke-ChapterTwoFromPage -Key ([int]$Bound['Entry'])) }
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
