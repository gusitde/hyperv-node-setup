# The watch of a run of Azure: its validation of the plan, or its deployment. Azure works alone and reports its
# parts in the deployment settings; the task looks every minute, shows each part when its state changes, and ends
# when Azure names an end state. The watch never sends anything. A window that is closed does not stop Azure: a
# later run of the task finds the run and goes on watching.

# The parts of a run as Azure reports them, as flat rows: @{ Name; Status; Said; Inner }. A part is followed by
# its own parts (Inner). Said: Azure's own words for a part that failed.
function Get-FormParts {
    param($Status)
    $row = { param($part, $inner) @{ Name = "$($part.name)"; Status = "$($part.status)"; Inner = $inner
            Said = ((@($part.exception | Where-Object { "$_".Trim() }) -join ' ') -replace '\s+', ' ').Trim() } }
    $rows = @()
    foreach ($part in @($Status.steps | Where-Object { $_ })) {
        $rows += & $row $part $false
        $rows += @($part.steps | Where-Object { $_ } | ForEach-Object { & $row $_ $true })
    }
    return $rows
}

# True for a state of a part that says it failed.
function Test-FormPartFailed {
    param([string]$Status)
    return ($Status -match 'Error|Fail')
}

# Shows each part whose state changed since the last look: a part of its own line; a part of a part only when it
# failed. $Seen keeps what was shown.
function Write-FormPartsNew {
    param($Status, [hashtable]$Seen)
    foreach ($row in @(Get-FormParts -Status $Status)) {
        $key = "$($row.Inner)|$($row.Name)"
        $failed = Test-FormPartFailed -Status $row.Status
        $quiet = (-not $row.Status -or $row.Status -eq 'NotStarted' -or "$($Seen[$key])" -eq $row.Status -or ($row.Inner -and -not $failed))
        if ($quiet) { continue }
        $Seen[$key] = $row.Status
        $kind = @('INFO', 'WARN')[[int]$failed]
        $text = "Azure: $($row.Name): $($row.Status)"
        Write-Line $kind $text.Substring(0, [math]::Min(100, $text.Length))
    }
}

# What Azure says now of a run: @{ Settings; State; Parts; Ended; Why }. With an operation of this window, the
# operation says whether the run has ended (the settings can show the end of an earlier run for a moment);
# without one, the settings say it. Why: Azure's words when the operation failed.
function Get-FormRunNow {
    param($Place, [string]$Mode, [string]$Operation)
    $settings = Get-FormSettings -Place $Place
    $now = @{ Settings = $settings; State = "$($settings.State)"; Parts = $settings.Validation; Ended = $false; Why = '' }
    $now.Ended = Test-FormEndState -State $now.State
    if ($Mode -eq 'Deploy') { $now.Parts = $settings.Deployment }
    if (-not $Operation) { return $now }
    try { $asked = Get-ChapterTwoAzureJson -Path $Operation } catch { return $now }
    if (-not "$($asked.status)") { return $now }
    $now.Ended = (Test-FormEndState -State "$($asked.status)")
    if ($now.Ended) { $now.State = "$($asked.status)" }
    if ($now.Ended -and $now.State -ne 'Succeeded') { $now.Why = Get-FormOperationWhy -Operation $asked }
    return $now
}

# Watches a run until Azure names its end, or until the time of this window for it is over. Returns what Azure
# said last (Get-FormRunNow, with Minutes: how long was watched). Throws when Azure cannot be read several times
# in a row.
function Wait-FormRun {
    param($Place, [string]$Mode, [string]$Operation, [int]$Minutes)
    $seen = @{}
    $misses = 0
    $now = @{ Settings = $null; State = 'not read'; Parts = $null; Ended = $false; Why = ''; Minutes = 0 }
    $looks = [math]::Max(1, [int]($Minutes * 60 / [int]$script:FormWatch.Seconds))
    for ($look = 1; $look -le $looks; $look++) {
        Start-Sleep -Seconds ([int]$script:FormWatch.Seconds)
        try { $now = Get-FormRunNow -Place $Place -Mode $Mode -Operation $Operation; $misses = 0 }
        catch {
            $misses++
            $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
            $gone = "Azure could not be read $misses times in a row ($why). What Azure does goes on: choose this step again"
            if ($misses -ge [int]$script:FormWatch.Misses) { throw $gone }
            Write-Line 'WARN' "Azure could not be read this time ($why). The task looks again."
            continue
        }
        $now.Minutes = [int]($look * [int]$script:FormWatch.Seconds / 60)
        Write-FormPartsNew -Status $now.Parts -Seen $seen
        if ($now.Ended) { return $now }
        if ($look % 10 -eq 0) { Write-Line 'INFO' "Minute $($now.Minutes): Azure says $($now.State). The task looks again every minute." }
    }
    return $now
}

# Shows what failed in a run that ended badly, in Azure's own words, on lines that do not break in a word.
# Returns how many parts failed.
function Write-FormFailed {
    param($Now)
    $failed = @(Get-FormParts -Status $Now.Parts | Where-Object { Test-FormPartFailed -Status $_.Status })
    $texts = @($failed | Where-Object { $_.Said } | ForEach-Object { "$($_.Name): $($_.Said)" })
    if ($Now.Why) { $texts += "Azure's answer to the request: $($Now.Why)" }
    foreach ($text in $texts) {
        $parts = @(Split-ChapterTwoText -Text $text.Substring(0, [math]::Min(900, $text.Length)) -Width 92)
        Write-Line 'WARN' $parts[0]
        foreach ($more in @($parts | Select-Object -Skip 1)) { Write-Line '' $more }
    }
    return $failed.Count
}

# The settings as Azure holds them when a run has ended: read up to four times, because the settings can show the
# end a moment after the operation does.
function Get-FormSettingsEnded {
    param($Place, [string]$Mode)
    $now = Get-FormSettings -Place $Place
    foreach ($try in 1..3) {
        if ($now.Mode -eq $Mode -and (Test-FormEndState -State $now.State)) { break }
        Start-Sleep -Seconds 10
        $now = Get-FormSettings -Place $Place
    }
    return $now
}
