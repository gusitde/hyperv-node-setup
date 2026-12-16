# The results table of a phase: every step with its result and its time.

# One row per step of the phase, in order: the row of its run, DONE for a step that was not needed
# (the server was already so), LEFT for a needed step that the run did not reach. A step that does
# not apply this time (Applies $false) has no row.
function Get-FlowRows {
    param([object[]]$Steps, [object[]]$Rows)
    $out = @()
    foreach ($step in @($Steps | Where-Object { $false -ne $_.Applies })) {
        $ran = @($Rows | Where-Object { $_.Id -eq $step.Id }) | Select-Object -First 1
        if ($ran) { $out += $ran; continue }
        $result = 'LEFT'
        if (-not $step.Needed) { $result = 'DONE' }
        $out += [pscustomobject]@{ Id = $step.Id; Name = $step.Name; Result = $result; Seconds = -1; Detail = '' }
    }
    return $out
}

# Seconds as mm:ss; a step that did not run has no time.
function Format-StepTime {
    param([int]$Seconds)
    if ($Seconds -lt 0) { return '-' }
    return ('{0:00}:{1:00}' -f [math]::Floor($Seconds / 60), ($Seconds % 60))
}

# One row of the table. The name of a step may hold a name from outside (phase 5 names the VM in
# it): it is cleaned before it is cut, so no control character reaches the console.
function Write-FlowSummaryRow {
    param($Row)
    $colors = @{ OK = 'Green'; DONE = 'Green'; FAIL = 'Red'; SKIP = 'Yellow'; STOP = 'Yellow'; LEFT = 'DarkGray'; DRY = 'Cyan'; GAPS = 'Yellow' }
    $name = ConvertTo-ShownText "$($Row.Name)"
    if ($name.Length -gt 48) { $name = $name.Substring(0, 45) + '...' }
    $text = '  {0,-5} {1,-48} {2,-6} {3}' -f $Row.Id, $name, $Row.Result, (Format-StepTime $Row.Seconds)
    Write-Host $text -ForegroundColor $colors["$($Row.Result)"]
    Write-DetailLog -Kind 'LINE' -Text $text.Trim()
}

# What "not done" holds, in words, or '' when nothing is open: a check that found what stops the work
# (STOP with Found), a step stopped by an answer (STOP, and a SKIP that a no or a session that cannot ask
# gave: Answered), left out (any other SKIP: the step did not run), not reached (LEFT).
function Get-FlowOpenText {
    param([object[]]$Rows)
    $found = @($Rows | Where-Object { $_.Result -eq 'STOP' -and $_.PSObject.Properties['Found'] -and $_.Found }).Count
    $answered = @($Rows | Where-Object { $_.Result -eq 'SKIP' -and $_.PSObject.Properties['Answered'] -and $_.Answered }).Count
    $parts = @()
    $stopped = @($Rows | Where-Object { $_.Result -eq 'STOP' }).Count - $found + $answered
    $left = @($Rows | Where-Object { $_.Result -eq 'SKIP' }).Count - $answered
    $counts = [ordered]@{ 'stopped by its check' = $found; 'stopped by an answer' = $stopped; 'left out' = $left
        'not reached' = @($Rows | Where-Object { $_.Result -eq 'LEFT' }).Count }
    foreach ($key in $counts.Keys) { if ($counts[$key] -gt 0) { $parts += "$($counts[$key]) $key" } }
    if ($parts.Count -eq 0) { return '' }
    return " ($($parts -join ', '))"
}

# The steps that were shown as a dry run (DRY, chapter 2), in words, or '' when there is none: such a step was shown
# and asked, and nothing was changed by it. It is no step done and no step open, so it has its own count. When a real
# step ran in the same table (done or failed), the sentence speaks of the dry steps only: the real one may have changed
# something.
function Get-FlowDryText {
    param([object[]]$Rows)
    $dry = @($Rows | Where-Object { $_.Result -eq 'DRY' }).Count
    if ($dry -eq 0) { return '' }
    $worked = @($Rows | Where-Object { @('OK', 'FAIL', 'GAPS') -contains $_.Result }).Count
    if ($worked -gt 0) { return "; $dry shown as a dry run: those changed nothing" }
    return "; $dry shown as a dry run: nothing was changed"
}

# The steps that read everything and found a line missing or not checked (GAPS), in words, or '' when there is none.
# Such a step is no step done: what it read is not all there. It has not failed either: it did its reading.
function Get-FlowGapsText {
    param([object[]]$Rows)
    $gaps = @($Rows | Where-Object { $_.Result -eq 'GAPS' }).Count
    if ($gaps -eq 0) { return '' }
    return "; $gaps with gaps (a line is missing or was not checked)"
}

# The title of the table, as the lines to show. $Kind says what kind of run it was ('dry run', or which steps were
# real): it stands in brackets after the title, on the same line as long as that fits the console, else on a line of
# its own under it. No line of the table breaks in a word.
function Get-FlowTitleLines {
    param([string]$Title, [string]$Kind = '')
    if (-not $Kind) { return @($Title) }
    if ("  $Title ($Kind)".Length -le 100) { return @("$Title ($Kind)") }
    return @($Title, "($Kind)")
}

# The totals of the table, as the lines to show: one line as long as it fits the console. A longer one keeps its
# counts on the first line, and what it says of the steps with gaps and of the dry steps stands under it, each on a
# line of its own.
function Get-FlowTotalsLines {
    param([object[]]$Rows)
    $count = { param($what) @($Rows | Where-Object { $_.Result -eq $what }).Count }
    $done = (& $count 'OK') + (& $count 'DONE')
    $open = (& $count 'SKIP') + (& $count 'STOP') + (& $count 'LEFT')
    $first = "  totals: $done done, $(& $count 'FAIL') failed, $open not done$(Get-FlowOpenText -Rows $Rows)"
    $more = "$(Get-FlowGapsText -Rows $Rows)$(Get-FlowDryText -Rows $Rows)"
    if ("$first$more".Length -le 100) { return @("$first$more") }
    return @($first) + @($more -split '; ' | Where-Object { $_ } | ForEach-Object { (' ' * 10) + $_ })
}

# The table, the totals and where the log is. DONE: the server was already so. LEFT: not reached.
# The totals say what "not done" holds (Get-FlowOpenText): a step left out has not failed.
# The title may hold a name from outside (a VM's name in phase 5): it is shown cleaned.
function Write-FlowSummary {
    param([string]$Title, [object[]]$Rows, [string]$Kind = '')
    $head = @(Get-FlowTitleLines -Title $Title -Kind $Kind)
    Write-Host ''
    Write-Host ('  ' + ('=' * 72)) -ForegroundColor DarkCyan
    foreach ($line in $head) { Write-Host ('  ' + (ConvertTo-ShownText $line)) -ForegroundColor Cyan }
    Write-DetailLog -Kind 'LINE' -Text "results: $($head -join ' ')"
    Write-Host ('  {0,-5} {1,-48} {2,-6} {3}' -f 'Step', 'Name', 'Result', 'Time') -ForegroundColor Cyan
    foreach ($row in @($Rows)) { Write-FlowSummaryRow -Row $row }
    Write-Host ('  ' + ('-' * 72)) -ForegroundColor DarkCyan
    foreach ($line in @(Get-FlowTotalsLines -Rows @($Rows))) { Write-Host $line }
    if ($script:LogFile) { Write-Host "  log   : $script:LogFile" -ForegroundColor DarkGray }
}
