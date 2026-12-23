# The watch of a run of Azure: its validation of the plan, or its deployment. Azure works alone and reports its
# parts in the deployment settings; the task looks every minute, writes one line at every look (the time, what Azure
# says, how far the parts are), shows each part when its state changes, and ends when Azure names an end state. The
# watch never sends anything. A window that is closed does not stop Azure: a later run of the task finds the run
# and goes on watching.

# The parts of a run as Azure reports them, as flat rows: @{ Name; Status; Said; Level }. A part (level 1) is
# followed by its own parts (level 2), and each of those by its own (level 3). Azure reports a validation as about
# twenty parts, and a deployment as one part with about fifty parts of its own. Said: Azure's own words for a part
# that failed.
function Get-FormParts {
    param($Status)
    $row = { param($part, $level) @{ Name = "$($part.name)"; Status = "$($part.status)"; Level = $level
            Said = ((@($part.exception | Where-Object { "$_".Trim() }) -join ' ') -replace '\s+', ' ').Trim() } }
    $rows = @()
    foreach ($part in @($Status.steps | Where-Object { $_ })) {
        $rows += & $row $part 1
        foreach ($inner in @($part.steps | Where-Object { $_ })) {
            $rows += & $row $inner 2
            $rows += @($inner.steps | Where-Object { $_ } | ForEach-Object { & $row $_ 3 })
        }
    }
    return $rows
}

# True for a state of a part that says it failed.
function Test-FormPartFailed {
    param([string]$Status)
    return ($Status -match 'Error|Fail')
}

# Shows each part whose state changed since the last look. A part has a line of its own. A part of a part has
# one when it failed, or when the run is one part alone (a deployment): its parts are then what the run does. A
# part that has not started, or that Azure left out, is not shown. $Seen keeps what was shown.
function Write-FormPartsNew {
    param($Status, [hashtable]$Seen)
    $rows = @(Get-FormParts -Status $Status)
    $alone = (@($rows | Where-Object { $_.Level -eq 1 }).Count -eq 1)
    foreach ($row in $rows) {
        $key = "$($row.Level)|$($row.Name)"
        $failed = Test-FormPartFailed -Status $row.Status
        $shown = ($row.Level -eq 1 -or $failed -or ($alone -and $row.Level -eq 2))
        $quiet = (-not $shown -or $row.Status -in '', 'NotStarted', 'Skipped' -or "$($Seen[$key])" -eq $row.Status)
        if ($quiet) { continue }
        $Seen[$key] = $row.Status
        $kind = @('INFO', 'WARN')[[int]$failed]
        $text = "Azure: $($row.Name): $($row.Status)"
        Write-Line $kind $text.Substring(0, [math]::Min(100, $text.Length))
    }
}

# How far the parts of a run are, in words: how many of them are done, and which run now. The parts are the ones of
# the first level, or of the second when the run is one part alone (a deployment).
function Get-FormProgressText {
    param($Status)
    $rows = @(Get-FormParts -Status $Status)
    $level = 1
    if (@($rows | Where-Object { $_.Level -eq 1 }).Count -eq 1) { $level = 2 }
    $parts = @($rows | Where-Object { $_.Level -eq $level })
    if ($parts.Count -eq 0) { return 'no parts reported yet' }
    $done = @($parts | Where-Object { $_.Status -in 'Success', 'Succeeded', 'Skipped' }).Count
    $running = @($parts | Where-Object { $_.Status -eq 'InProgress' } | ForEach-Object { $_.Name })
    $text = "$done of $($parts.Count) parts done"
    if ($running.Count -gt 0) { $text += "; now: $($running -join ', ')" }
    return $text
}

# What Azure says now of a run: @{ Settings; State; Parts; Ended; Why; Began }. With an operation of this window, the
# operation says whether the run has ended; without one, the settings say it. The settings can show the end of an earlier
# run for a moment: when no operation can be read, an end in the settings counts only when they have shown this run at
# work before ($Began). Why: Azure's words when the operation failed.
function Get-FormRunNow {
    param($Place, [string]$Mode, [string]$Operation, [bool]$Began)
    $settings = Get-FormSettings -Place $Place
    $over = Test-FormEndState -State "$($settings.State)"
    $now = @{ Settings = $settings; State = "$($settings.State)"; Parts = $settings.Validation; Why = ''; Began = ($Began -or -not $over) }
    $now.Ended = ($over -and $Began)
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
# in a row. $Found: the run was at work when the task came, and this window has sent nothing. A run that this window has
# just sent can be hidden behind an earlier one for a moment: from the fourth look on the settings no longer show that.
function Wait-FormRun {
    param($Place, [string]$Mode, [string]$Operation, [int]$Minutes, [bool]$Found)
    $seen = @{}
    $misses = 0
    $now = @{ Settings = $null; State = 'not read'; Parts = $null; Ended = $false; Why = ''; Minutes = 0; Began = $Found }
    $looks = [math]::Max(1, [int]($Minutes * 60 / [int]$script:FormWatch.Seconds))
    for ($look = 1; $look -le $looks; $look++) {
        Start-Sleep -Seconds ([int]$script:FormWatch.Seconds)
        $began = ($now.Began -or $look -gt 3)
        try { $now = Get-FormRunNow -Place $Place -Mode $Mode -Operation $Operation -Began $began; $misses = 0 }
        catch {
            $misses++
            $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
            $gone = "Azure could not be read $misses times in a row ($why). What Azure does goes on: choose this step again"
            if ($misses -ge [int]$script:FormWatch.Misses) { throw $gone }
            Write-ChapterTwoWrapped -Status 'WARN' -Text "$(Get-ChapterTwoClock) Azure could not be read this time ($why). The task looks again."
            continue
        }
        $now.Minutes = [int]($look * [int]$script:FormWatch.Seconds / 60)
        Write-FormPartsNew -Status $now.Parts -Seen $seen
        $said = "$(Get-ChapterTwoClock) minute $($now.Minutes): Azure says $($now.State); $(Get-FormProgressText -Status $now.Parts)"
        Write-ChapterTwoWrapped -Status 'INFO' -Text $said
        if ($now.Ended) { return $now }
    }
    return $now
}

# How many parts failed, counted where Azure names each failure most exactly: a part that failed because one of
# its own parts did is not counted, its failed part is. $Rows: the flat rows of Get-FormParts, a part before its
# own parts.
function Get-FormFailedCount {
    param([object[]]$Rows)
    $count = 0
    for ($i = 0; $i -lt $Rows.Count; $i++) {
        if (-not (Test-FormPartFailed -Status $Rows[$i].Status)) { continue }
        $below = $false
        for ($j = $i + 1; $j -lt $Rows.Count -and [int]$Rows[$j].Level -gt [int]$Rows[$i].Level; $j++) {
            if (Test-FormPartFailed -Status $Rows[$j].Status) { $below = $true; break }
        }
        if (-not $below) { $count++ }
    }
    return $count
}

# Shows what failed in a run that ended badly, in Azure's own words, on lines that do not break in a word.
# Returns how many parts failed (Get-FormFailedCount).
function Write-FormFailed {
    param($Now)
    $rows = @(Get-FormParts -Status $Now.Parts)
    $failed = @($rows | Where-Object { Test-FormPartFailed -Status $_.Status })
    $texts = @($failed | Where-Object { $_.Said } | ForEach-Object { "$($_.Name): $($_.Said)" })
    if ($Now.Why) { $texts += "Azure's answer to the request: $($Now.Why)" }
    foreach ($text in $texts) {
        $parts = @(Split-ChapterTwoText -Text $text.Substring(0, [math]::Min(900, $text.Length)) -Width 92)
        Write-Line 'WARN' $parts[0]
        foreach ($more in @($parts | Select-Object -Skip 1)) { Write-Line '' $more }
    }
    return (Get-FormFailedCount -Rows $rows)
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
