# What the wizard needs, shown and used: the table of the day-0 validation, the stop at the start of a phase
# when something it needs is not usable and no step of the wizard installs it, and the proof after an install
# that the commands load in this PowerShell window (steps 1.4 and C.1).

# What to do for a row that is not present, in one sentence (or two).
function Get-PrereqDo {
    param($Row, [string]$Why = '', [string]$Feature = '')
    $state = "$($Row.State)"
    if ($state -eq 'present') { return '' }
    if ($state -eq 'installed but its commands do not load') {
        $said = 'Restart Windows, or start PowerShell again (a new window as administrator), then choose it again.'
        if ($Why) { $said = "$Why. $said" }
        return $said
    }
    if ($state -eq 'installed but a restart is pending') { return 'Restart Windows: it is usable after the restart.' }
    if ($Row.By) { return "It is installed by $($Row.By) of the wizard, which asks first." }
    if ($Row.IfMissing) { return "$($Row.IfMissing)" }
    if ($Row.Kind -eq 'PowerShell') { return 'Start "Windows PowerShell" as administrator (powershell.exe) and run the wizard there.' }
    if ($Feature) { return "Install the Windows feature $Feature (Install-WindowsFeature $Feature), then start the wizard again." }
    return 'It comes with Windows Server: this Windows lacks it (a client Windows, or a part removed). Use Windows Server 2022 or 2025.'
}

# True when a row stops the phase: the phase needs it (with its setting on), it is not usable, and no step of the
# wizard installs it. A row that could not be read stops it too: it is never taken as present.
function Test-PrereqBlocks {
    param($Row, [int]$Phase, $Cfg)
    if ($Row.By -or $Row.State -eq 'present' -or @($Row.Phases) -notcontains $Phase) { return $false }
    if ($Row.When -and $Cfg -and -not $Cfg.($Row.When)) { return $false }
    return $true
}

# The rows as FACT lines of the detail log (Log/DetailLog.ps1), one each.
function Write-PrereqFacts {
    param([object[]]$Rows)
    foreach ($row in @($Rows)) {
        $version = ''
        if ($row.Version) { $version = ", version $($row.Version)" }
        Write-DetailLog -Kind 'FACT' -Text "needed: $($row.Name) ($($row.Kind), $($row.Need)): $($row.State)$version"
    }
}

# The start of a phase: reads what the wizard needs and stops the phase, before anything is changed, with one FAIL
# per thing that is not usable. Returns $true when the phase must not start.
function Test-PhaseNeedsMissing {
    param([int]$Number, $Cfg)
    $rows = @(Get-PrereqRows)
    Write-PrereqFacts -Rows $rows
    $stops = @($rows | Where-Object { Test-PrereqBlocks -Row $_ -Phase $Number -Cfg $Cfg })
    foreach ($row in $stops) { Write-Line 'FAIL' "Phase $Number needs $($row.Name) ($($row.Need)): $($row.State). $($row.Do)" }
    if ($stops.Count -gt 0) { Write-Line 'INFO' "Phase $Number did not start: nothing was changed." }
    return ($stops.Count -gt 0)
}

# The level of the line under the table for a row that is not present: FAIL for what stops a phase (with the
# settings in $Cfg), INFO for what a step of the wizard installs (missing, or waiting for a restart), WARN for the
# rest: a thing that could not be read, whose commands do not load, or that no phase needs with these settings.
function Get-PrereqLevel {
    param($Row, $Cfg)
    if (@(@($Row.Phases) | Where-Object { Test-PrereqBlocks -Row $Row -Phase $_ -Cfg $Cfg }).Count -gt 0) { return 'FAIL' }
    if ($Row.By -and $Row.State -in @('missing', 'installed but a restart is pending')) { return 'INFO' }
    return 'WARN'
}

# True when a row that is not present makes the day-0 validation end with exit code 1: it stops a phase, it could
# not be read (never taken as present), or Windows shows it installed and its commands do not load.
function Test-PrereqCounts {
    param($Row, $Cfg)
    if ($Row.State -in @('present')) { return $false }
    if ($Row.State -in @('not known', 'installed but its commands do not load')) { return $true }
    return ((Get-PrereqLevel -Row $Row -Cfg $Cfg) -eq 'FAIL')
}

# The table of the day-0 validation: one row per thing, one line per row that is not present, and the count.
# Returns 0 when no row counts against it (Test-PrereqCounts), else 1.
function Write-PrereqRows {
    param([object[]]$Rows, $Cfg)
    Write-Section 'WHAT THE WIZARD NEEDS ON THIS SERVER'
    Write-Table @($Rows | ForEach-Object { [pscustomobject]@{ Needed = $_.Name; Kind = $_.Kind; By = $_.Need; State = $_.State; Version = $_.Version } })
    foreach ($row in @($Rows | Where-Object { $_.State -ne 'present' })) { Write-Line (Get-PrereqLevel $row $Cfg) "$($row.Name): $($row.State). $($row.Do)" }
    $bad = @($Rows | Where-Object { Test-PrereqCounts -Row $_ -Cfg $Cfg })
    $present = "$(@($Rows | Where-Object { $_.State -eq 'present' }).Count) of $($Rows.Count) are present"
    if ($bad.Count -eq 0) { Write-Line 'OK' "$present; nothing stops a phase (the lines above say what the wizard installs itself, after asking)."; return 0 }
    Write-Line 'WARN' "$present. Not usable now, and not installed by the wizard: $($bad.Count)."
    return 1
}

# After a step installed a module: proves in this PowerShell window that its commands load (an import, then
# Get-Command for one command). Returns @{ Ok; Why }: Why names the error and what is needed when they do not.
function Test-PrereqLoads {
    param([string]$Module, [string]$Probe)
    Reset-PrereqFeatures
    $why = Get-PrereqLoadWhy -Module $Module -Probe $Probe
    if (-not $why) { return @{ Ok = $true; Why = '' } }
    $said = "the commands of $Module do not load in this PowerShell window ($why): start PowerShell again (a new window as administrator)"
    return @{ Ok = $false; Why = $said }
}
