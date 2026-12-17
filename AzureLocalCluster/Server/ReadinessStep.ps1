# Step 26.3 for real: the readiness check. Microsoft's own checker judges the hardware of the server that step 26.1
# named, from this server, through a remote session. Azure runs the same checks before it forms the cluster. The
# servers that start the cluster together are judged together when entry 26 knows their names of today: the checker
# is stricter with a server alone than with the servers of one cluster. It changes nothing and asks nothing. A
# critical finding makes the line MISSING and the row GAPS; a warning is shown and counted; the entry goes on.

# The step, from its texts in the data file.
function New-ChapterTwoRealStep26x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-HardwareStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-ReadinessStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# The one line of the step, from the rows of the checker.
function Get-ReadinessLine {
    param([string[]]$Servers)
    $text = 'Microsoft''s checker passes the hardware'
    if (-not (Get-Command -Name Invoke-AzStackHciHardwareValidation -ErrorAction SilentlyContinue)) {
        $none = @{ Result = 'NOT CHECKED'; Found = 'Microsoft''s checker is not on this server'; Do = 'Step 20.1 installs it.' }
        return (New-ChapterTwoLine -Id 'M-1' -Text $text @none)
    }
    try { $rows = @(ConvertTo-CheckerRows -Results (Invoke-ChapterTwoChecker -Servers $Servers -Kind 'hardware')) }
    catch { return (New-ChapterTwoLineUnread -Id 'M-1' -Text $text -Problem $_) }
    $empty = @{ Result = 'NOT CHECKED'; Found = 'Microsoft''s checker gave no result'; Do = 'Run it again.' }
    if ($rows.Count -eq 0) { return (New-ChapterTwoLine -Id 'M-1' -Text $text @empty) }
    $open = @($rows | Where-Object { -not $_.Ok })
    Write-CheckerOpen -Rows $rows
    $counts = "Microsoft's checker over $($Servers -join ' and '): $(Get-CheckerCountsText -Rows $rows)"
    $critical = @($open | Where-Object { $_.Severity -eq 'critical' } | ForEach-Object { $_.Name })
    if ($critical.Count -eq 0) { return (New-ChapterTwoLine -Id 'M-1' -Text $text -Result 'OK' -Found $counts) }
    $do = 'Set right what the checker names; Azure refuses the deployment on the same finding.'
    return (New-ChapterTwoLine -Id 'M-1' -Text $text -Result 'MISSING' -Found "$counts; critical: $($critical -join ', ')" -Do $do)
}

# The work of the step: which servers are judged together, then the line.
function Invoke-ReadinessStep {
    param($Ctx, $Step)
    $others = Get-FirewallOthers -File (Read-ChapterTwoParameters) -Index ([int]$Ctx.Server.Index)
    $servers = @("$($Ctx.Server.Name)") + @($others.Names)
    if ($others.Wanted -gt @($others.Names).Count) {
        Write-Line 'INFO' "$($Ctx.Server.Name) is judged alone: the name of today of another server of the start is not known yet."
        Write-Line 'INFO' 'The checker is stricter with a server alone. Choose this entry for the other server too, then again for this one.'
    }
    Write-Line 'INFO' "Microsoft's checker reads $($servers -join ' and '): this takes a minute or two."
    $Step.Data.Lines = @(Get-ReadinessLine -Servers $servers)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
}
