# Task 16.5 for real: option B, the moves with a short stop. The VMs are marked in the list, as in task 16.4. One question covers their way out of the
# care of the old cluster and the copy while they run; that is done for every marked VM, one after the other. Then each is cut over after a question of
# its own: only then it goes off, for its last changes. After a VM whose copy failed no further copy is begun; the ones that were copied are still offered.

# What is said under the question that covers the first tasks of the marked VMs.
$script:AcrossSyncWords = @('A VM leaves the care of its old cluster first: from then on it is not started again by itself when its node fails, until it is',
    'under the care of the new one. Then it is copied, while it runs. One after the other, with no further question.',
    'After that you are asked for each VM when it is cut over. It goes off only then: for a minute or two, and longer when it writes a lot.')

# Task 16.5, from its texts in the data file.
function New-ChapterTwoRealStep16x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Changes = 'both clusters'; Ask = "$($Data.Ask)"; OnNo = 'skip'; Data = @{ Reads = "$($Data.Reads)"; Run = $null } }
    $step.Ready = { param($c, $s) Get-AcrossMoveLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-AcrossSyncStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-AcrossMoveStep -Step $s }
    return (New-FlowStep @step)
}

# How long the copies take, when this step has measured a move on this way, and that the VMs run meanwhile.
function Write-AcrossSyncPace {
    param($Scan, [object[]]$Rows)
    $size = [double](($Rows | ForEach-Object { [double]$_.usedGB } | Measure-Object -Sum).Sum)
    $long = 'How long that takes is not known yet: this step has moved no VM of 1 GB or more on this way.'
    $pace = Get-AcrossPace -Scan $Scan
    if ($pace) { $long = "That takes $(Get-AcrossAbout -Seconds ($size * 1GB / $pace.Rate)), told from the last move(s) on this way." }
    Write-Line 'INFO' "The $(@($Rows).Count) VM(s) that are marked have $(Format-GB $size) on disk. They are copied while they run. $long"
}

# The lists of the scan without the VMs that moved in this run already, what earlier runs left, and the marking. Returns the marked VMs.
function Select-AcrossSyncRows {
    param($Run)
    $scan = $Run.Scan
    $can = @($scan.List.Can | Where-Object { $_ -and @($scan.Moved) -notcontains "$($_.id)" })
    Write-MoveLists -Can $can -Cannot $scan.List.Cannot -Warn $scan.List.Warn
    $scan.Left = @(Read-AcrossLeft -Scan $scan)
    Write-AcrossLeft -Scan $scan
    Confirm-AcrossSyncLeft -Scan $scan
    if ($can.Count -eq 0) { Write-Line 'INFO' 'Every VM that can move has moved in this run.'; return }
    $mark = @{ Rows = $can; Blocked = @($scan.List.Cannot); Warn = @($scan.List.Warn) }
    $pick = Select-MoveVMs @mark -Title "Option B: move VMs from $($scan.From.Name) to $($scan.To.Name), copied while they run"
    if ([int]$pick.Code -ne 0) { return }
    Write-AcrossSyncPace -Scan $scan -Rows @($pick.Rows)
    return @($pick.Rows)
}

# The marked VMs that go on: none with an account whose sign-in ends after four hours, none that is not confirmed as not made in Azure where Azure
# Local's cloud layer runs, and none after a no to the one question of the run. Each VM that is left gets its line in the results.
function Confirm-AcrossSyncRows {
    param($Run, [object[]]$Rows)
    $scan = $Run.Scan
    $stop = Get-MoveSignInStop
    $go = @()
    foreach ($row in @($Rows | Where-Object { $_ })) {
        $left = ''
        if ($stop) { $left = "not moved: $stop" }
        elseif ("$($scan.Cloud)" -ne 'no' -and -not (Confirm-AcrossNotAzure -Scan $scan -Row $row)) { $left = 'not moved: not confirmed' }
        if ($left) { Add-AcrossResult -Run $Run -Name "$($row.name)" -On "$($row.computer)" -Kind 'no' -Text $left } else { $go += $row }
    }
    if ($go.Count -eq 0) { return }
    $ask = "Take $(@($go | ForEach-Object { "$($_.name)" }) -join ', ') out of the care of $($scan.From.Name), and copy to $($scan.Node.Name) while running?"
    if (Read-YesNo -Question $ask -Why $script:AcrossSyncWords) { return $go }
    foreach ($row in $go) { Add-AcrossResult -Run $Run -Name "$($row.name)" -On "$($row.computer)" -Kind 'no' -Text 'not moved: by your answer' }
}

# Ends the tasks of one VM: a copy that was not used is taken away, checkpoints that could not be deleted before are tried once more, then its place decides
# (Complete-AcrossVmSurely).
function Close-AcrossSyncVm {
    param($Run, $Ctx, [object[]]$Rows)
    if (-not $Ctx.Moved) { Clear-AcrossSync -Ctx $Ctx }
    if ($Ctx.Sync.Stuck) { $null = Clear-AcrossSyncPoints -Ctx $Ctx }
    Complete-AcrossVmSurely -Run $Run -Ctx $Ctx -Flow @{ Rows = @($Rows | Where-Object { $_ }) }
}

# The first tasks of one marked VM. Returns @{ Ctx; Rows } when it can be cut over, else nothing: its result is noted then.
function Start-AcrossSyncVm {
    param($Run, $Row, [string]$Place)
    $stop = Get-AcrossRunStop -Run $Run
    if ($stop) { Add-AcrossResult -Run $Run -Name "$($Row.name)" -On "$($Row.computer)" -Kind 'no' -Text "not started: $stop"; return }
    $ctx = New-AcrossVmCtx -Run $Run -Row $Row
    Write-Section "${Place}: $($ctx.Name)"
    $flow = Invoke-FlowSteps -Title "Copy $($ctx.Name) to $($Run.Scan.Node.Name) while it runs" -Steps @(Get-AcrossFirstSteps -Ctx $ctx) -Ctx $ctx
    if ([int]$flow.Exit -eq 0 -and -not (Get-AcrossVmHalt -Ctx $ctx)) { return @{ Ctx = $ctx; Rows = @($flow.Rows) } }
    Close-AcrossSyncVm -Run $Run -Ctx $ctx -Rows @($flow.Rows)
}

# How a VM stands at its old place while its cut-over waits, in words. One that went off after all (its shut-down took too long) is not started again by
# itself: that is a line of its own.
function Get-AcrossStandsText {
    param($Ctx)
    $on = "$($Ctx.Name) on $($Ctx.Node.Name)"
    try { $state = "$((Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)").State)" }
    catch { return "Whether $($Ctx.Name) runs could not be read just now: look at $on in Hyper-V Manager." }
    if ($state -eq 'Running') { return "$($Ctx.Name) runs on meanwhile." }
    if (-not $state) { $state = 'not there' }
    Write-Line 'WARN' "$($Ctx.Name) is $state on $($Ctx.Node.Name), and nobody starts it again by itself."
    return "Start $on first: until then it stays $state."
}

# The tasks from the cut-over on. When it did not come to the shut-down (a no, or a fault before it), the copy of hours is still there: it is thrown away only
# after a yes. Anything else leaves the VM as it is and copied, and the cut-over is asked again. The rows of every try count for the end.
function Invoke-AcrossCutFlow {
    param($Run, $Ctx)
    $scan = $Run.Scan
    $rows = @()
    while ($true) {
        $flow = Invoke-FlowSteps -Title "Cut $($Ctx.Name) over to $($scan.Node.Name) of $($scan.To.Name)" -Steps @(Get-AcrossLastSteps -Ctx $Ctx) -Ctx $Ctx
        if (-not (Test-AcrossCopyThere -Ctx $Ctx)) { return @($flow.Rows) }
        $rows += @($flow.Rows)
        if (-not (Test-CanAsk)) { return $rows }
        $why = @("With n, or Enter, its copy stays, and you are asked again whether it is cut over. $(Get-AcrossStandsText -Ctx $Ctx)")
        if (Read-YesNo -Question "Leave $($Ctx.Name) on $($scan.From.Name), and take its copy on $($scan.Node.Name) away?" -Why $why) { return $rows }
    }
}

# Waits for a person before the first cut-over: the copies can end in the night, and a question alone looks at nothing. Until Enter, or a letter, is pressed the
# room of the old volumes is looked at once a minute; Alt or another key that only changes the window is none. Left out where no key can be read.
function Wait-AcrossPerson {
    param($Scan)
    $wait = { @($Scan.Standing | Where-Object { $_ -and -not $_.Sync.Gone }).Count -gt 0 }
    if (-not (& $wait) -or -not (Test-CanAsk) -or -not (Test-CanReadKey)) { return }
    Clear-PendingInput
    Write-Section 'THE COPIES ARE MADE'
    Write-Line 'INFO' 'Press Enter in this window when you want to cut the VMs over. Until then they run on, and the room of their old volumes is looked at.'
    for ($seconds = 1; (& $wait); $seconds++) {
        if ((Read-PendingKeys) -match '[\r\n \w]') { return }
        if ($seconds % 60 -eq 0) { Watch-AcrossRooms -Scan $Scan }
        Start-Sleep -Seconds 1
    }
}

# The work of task 16.5.
function Invoke-AcrossSyncStep {
    param($Ctx, $Step)
    $scan = $Ctx.Across
    $run = @{ Scan = $scan; Cfg = (Get-AcrossSettings); Chosen = @{}; Results = @(); OneYes = $false; Switched = $false; Stop = ''; WhileOn = $true }
    $Step.Data.Run = $run
    $run.Cfg.Places = @(Get-AcrossSearchPlaces -Scan $scan)
    $rows = @(Confirm-AcrossSyncRows -Run $run -Rows @(Select-AcrossSyncRows -Run $run) | Where-Object { $_ })
    if ($rows.Count -gt 0) { $run.Chosen = Select-AcrossSwitches -Scan $scan -Rows $rows }
    $ready = @()
    for ($i = 0; $i -lt $rows.Count; $i++) { $ready += @(Start-AcrossSyncVm -Run $run -Row $rows[$i] -Place "VM $($i + 1) OF $($rows.Count)") }
    Wait-AcrossPerson -Scan $scan
    foreach ($one in @($ready | Where-Object { $_ })) {
        Write-Section "CUT OVER: $($one.Ctx.Name)"
        $last = @(Invoke-AcrossCutFlow -Run $run -Ctx $one.Ctx)
        Close-AcrossSyncVm -Run $run -Ctx $one.Ctx -Rows (@($one.Rows) + $last)
    }
    if ($run.Results.Count -gt 0) { Write-AcrossEndTable -Run $run }
}
