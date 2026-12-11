# Phase 4: create the report. It is made from the saved scan of phase 3: it reads one file and
# writes one page; no server is touched.

# Step 4.1: every VM of the cluster is marked against this host, and the fit is worked out.
function Set-ReportSizing {
    param($Ctx)
    $saved = $Ctx.Saved
    Set-ReportMarks -HostSide $saved.HostSide -Scan $saved.Scan
    $incoming = @($saved.Scan.Rows | Where-Object { $_.counted })
    $parts = @{ Meta = $saved.Meta; HostSide = $saved.HostSide; Scan = $saved.Scan; Path = $saved.Path; Incoming = $incoming }
    $Ctx.Data = New-ReportData @parts -Policy $script:FitPolicy
    Write-ReportSides -Data $Ctx.Data
    Write-ReportFitLines -Checks $Ctx.Data.checks -Policy $script:FitPolicy
    Write-ReportFitVerdict -Data $Ctx.Data
}

# The check of 4.1 says what the sizing found. It cannot fail the step, on purpose: a fit that
# cannot be judged (this host's memory or volume could not be read) is a result the report states,
# not a failed step. A sizing that cannot be made at all throws in the action.
function Test-ReportSizing {
    param($Ctx)
    $fit = $Ctx.Data.fit
    $text = "$($fit.fitCount) of $($fit.vms) VM(s) in the fit fit comfortably"
    if (-not $fit.judged) { $text = "the sizing is made, but the fit is not judged (this host's $($fit.unknown -join ' and '))" }
    return (New-StepCheck -Ok $true -Good $text)
}

# Step 4.2: the data a move carries and the time it takes. The check says the figures. It cannot
# fail the step, on purpose: an estimate without a rate is a result the report states.
function Test-ReportMove {
    param($Ctx)
    $e = $Ctx.Data.estimate
    return (New-StepCheck -Ok $true -Good "$(Format-GB $e.dataGB) to transfer; $(Get-ReportTimeText $e); rate $($e.basis)")
}

# Step 4.3: the findings.
function Test-ReportFindings {
    param($Ctx)
    $count = @($Ctx.Data.checks).Count
    return (New-StepCheck -Ok ($count -gt 0) -Good "$count finding(s) are in the report" -Bad 'the report has no findings: its checks were not made')
}

# Step 4.4: the report page is written and, on a server with a desktop, opened.
function Write-ReportPage {
    param($Ctx)
    $Ctx.Page = Write-SizingReport -Data $Ctx.Data
    if (-not $Ctx.Page) { throw 'the report page could not be written' }
    Write-Line 'OK' "The sizing report is in $($Ctx.Page) (open it in a browser; it needs no internet)"
    # The page is opened only for a person: a scheduled run would leave a browser behind that nobody sees.
    # It is handed to the desktop (explorer.exe) to open: the browser then runs with the rights of the
    # desktop, not with the administrator rights of this window.
    if ((Test-CanAsk) -and (Test-DesktopDialog)) {
        try { Start-Process -FilePath (Join-Path "$env:SystemRoot" 'explorer.exe') -ArgumentList "`"$($Ctx.Page)`"" } catch { $null = $_ }
    }
}

function Test-ReportPage {
    param($Ctx)
    $there = [bool](Test-Path -LiteralPath $Ctx.Page -PathType Leaf)
    return (New-StepCheck -Ok $there -Good "the page is there: $($Ctx.Page)" -Bad "the page is not there: $($Ctx.Page)")
}

# The steps of phase 4.
function Get-ReportSteps {
    $steps = @()
    $one = @{ Id = '4.1'; Name = 'Sizing'; What = "marks every VM of the cluster against this host and adds up memory, disk and processors."
        Why = 'this says how many of the VMs fit comfortably, and what runs out first.' }
    $steps += New-FlowStep @one -Action { param($c) Set-ReportSizing -Ctx $c } -Check { param($c) Test-ReportSizing -Ctx $c }
    $two = @{ Id = '4.2'; Name = 'Move time'; What = 'adds up the data a move carries and divides it by the rate of the path.'
        Why = 'this says how long the move windows must be.' }
    $steps += New-FlowStep @two -Action { param($c) Write-ReportMoveLine -Data $c.Data } -Check { param($c) Test-ReportMove -Ctx $c }
    $three = @{ Id = '4.3'; Name = 'Checks'; What = 'lists what stops a VM, what needs a step first, and what is fine.'
        Why = 'each finding in the report says what to do about it.' }
    $steps += New-FlowStep @three -Action { param($c) Write-ReportFindings -Checks $c.Data.checks } -Check { param($c) Test-ReportFindings -Ctx $c }
    $four = @{ Id = '4.4'; Name = 'Report page'; What = 'writes HyperV-Node.report.html next to the script: six tabs, no internet needed.'
        Why = 'the page is what you read, send and plan with; in it you can tick VMs on and off.' }
    $steps += New-FlowStep @four -Action { param($c) Write-ReportPage -Ctx $c } -Check { param($c) Test-ReportPage -Ctx $c }
    return $steps
}

# The age of a scan in whole days, from the time it names (2026-12-08 09:41, with or without its zone,
# UTC+01:00); -1 when that cannot be read.
function Get-ScanAgeDays {
    param([string]$ScannedAt)
    $at = [datetime]::MinValue
    $plain = [System.Globalization.CultureInfo]::InvariantCulture
    $local = "$ScannedAt" -replace ' UTC[+-][0-9]{2}:[0-9]{2}\z', ''
    $read = [datetime]::TryParseExact($local, 'yyyy-MM-dd HH:mm', $plain, [System.Globalization.DateTimeStyles]::None, [ref]$at)
    if (-not $read) { return -1 }
    return [int][math]::Floor(((Get-Date) - $at).TotalDays)
}

# Which scan the report is made from, in one line; and a warning when that scan is a day old or
# more (a phase 3 that failed leaves the scan of an earlier day in place).
function Write-ReportSource {
    param($Saved)
    $text = "From the scan of $($Saved.Meta.scannedAt): $($Saved.HostSide.Name)"
    $cluster = $Saved.Scan.Cluster
    if ($cluster.name) { $text += " and the cluster $($cluster.name) ($(@($Saved.Scan.Nodes).Count) node(s), $(@($Saved.Scan.Rows).Count) VM(s))" }
    Write-Line 'INFO' $text
    $age = Get-ScanAgeDays -ScannedAt "$($Saved.Meta.scannedAt)"
    if ($age -lt 1) { return }
    Write-Line 'WARN' "This scan is $age day(s) old: the report shows both sides as they were then. Choose phase 3 first for the figures of today."
}

# Phase 4. Returns the exit code: 0 done, 1 there is no usable scan, 3 a step failed.
function Invoke-PhaseReport {
    param($Cfg)
    Write-Title 'Phase 4 - Create the report'
    Write-Explain 'Makes the sizing report from the saved scan. It reads one file and writes one page; no server is touched.'
    $saved = Read-ScanFile
    if ($saved.Error) { Write-Line 'FAIL' "Phase 4: $($saved.Error)."; return 1 }
    Write-ReportSource -Saved $saved
    $ctx = @{ Exit = $null; Cfg = $Cfg; Saved = $saved; Data = $null; Page = '' }
    $run = Invoke-FlowSteps -Title 'Phase 4 - Create the report' -Steps (Get-ReportSteps) -Ctx $ctx
    if ($run.Exit -ne 0) { return $run.Exit }
    Write-Line 'OK' 'Phase 4 is complete. Nothing was moved. Nothing on the cluster was changed.'
    return 0
}
