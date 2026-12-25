# The results table of a step: every task with its result and its time.

# One row per task of the step, in order: the row of its run, DONE for a task that was not needed
# (the server was already so), LEFT for a needed task that the run did not reach. A task that does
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

# Seconds as mm:ss, from an hour on as h:mm:ss (355:12 reads like hours); a task that did not run has no time.
function Format-StepTime {
    param([int]$Seconds)
    if ($Seconds -lt 0) { return '-' }
    $short = '{0:00}:{1:00}' -f ([math]::Floor($Seconds / 60) % 60), ($Seconds % 60)
    if ($Seconds -lt 3600) { return $short }
    return ('{0}:{1}' -f [math]::Floor($Seconds / 3600), $short)
}

# One row of the table. The name of a task may hold a name from outside (step 5 names the VM in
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
# (STOP with Found), a task stopped by an answer (STOP, and a SKIP that a no or a session that cannot ask
# gave: Answered), left out (any other SKIP: the task did not run), not reached (LEFT).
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

# The tasks that were shown as a dry run (DRY, chapter 2), in words, or '' when there is none: such a task was shown
# and asked, and nothing was changed by it. It is no task done and no task open, so it has its own count. When a real
# task ran in the same table (done or failed), the sentence speaks of the dry tasks only: the real one may have changed
# something.
function Get-FlowDryText {
    param([object[]]$Rows)
    $dry = @($Rows | Where-Object { $_.Result -eq 'DRY' }).Count
    if ($dry -eq 0) { return '' }
    $worked = @($Rows | Where-Object { @('OK', 'FAIL', 'GAPS') -contains $_.Result }).Count
    if ($worked -gt 0) { return "; $dry shown as a dry run: those changed nothing" }
    return "; $dry shown as a dry run: nothing was changed"
}

# The tasks that read everything and found a line missing or not checked (GAPS), in words, or '' when there is none.
# Such a task is no task done: what it read is not all there. It has not failed either: it did its reading.
function Get-FlowGapsText {
    param([object[]]$Rows)
    $gaps = @($Rows | Where-Object { $_.Result -eq 'GAPS' }).Count
    if ($gaps -eq 0) { return '' }
    return "; $gaps with gaps (a line is missing or was not checked)"
}

# The title of the table, as the lines to show. $Kind says what kind of run it was ('dry run', or which tasks were
# real): it stands in brackets after the title, on the same line as long as that fits the console, else on a line of
# its own under it. No line of the table breaks in a word.
function Get-FlowTitleLines {
    param([string]$Title, [string]$Kind = '')
    if (-not $Kind) { return @($Title) }
    if ("  $Title ($Kind)".Length -le 100) { return @("$Title ($Kind)") }
    return @($Title, "($Kind)")
}

# The totals of the table, as the lines to show: one line as long as it fits the console. A longer one keeps its
# counts on the first line, and what it says of the tasks with gaps and of the dry tasks stands under it, each on a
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
# The totals say what "not done" holds (Get-FlowOpenText): a task left out has not failed.
# The title may hold a name from outside (a VM's name in step 5): it is shown cleaned.
function Write-FlowSummary {
    param([string]$Title, [object[]]$Rows, [string]$Kind = '')
    $head = @(Get-FlowTitleLines -Title $Title -Kind $Kind)
    Write-Host ''
    Write-Host ('  ' + ('=' * 72)) -ForegroundColor DarkCyan
    foreach ($line in $head) { Write-Host ('  ' + (ConvertTo-ShownText $line)) -ForegroundColor Cyan }
    Write-DetailLog -Kind 'LINE' -Text "results: $($head -join ' ')"
    Write-Host ('  {0,-5} {1,-48} {2,-6} {3}' -f 'Task', 'Name', 'Result', 'Time') -ForegroundColor Cyan
    foreach ($row in @($Rows)) { Write-FlowSummaryRow -Row $row }
    Write-Host ('  ' + ('-' * 72)) -ForegroundColor DarkCyan
    foreach ($line in @(Get-FlowTotalsLines -Rows @($Rows))) { Write-Host $line }
    if ($script:LogFile) { Write-Host "  log   : $script:LogFile" -ForegroundColor DarkGray }
}
