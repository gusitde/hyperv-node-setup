# Task 16.5 for real: option B, the moves with a short stop. The VMs are marked in the list, as in task 16.4. One question covers their way out of the
# care of the old cluster and the copy while they run; that is done for every marked VM, one after the other. Then each is cut over after a question of
# its own: only then it goes off, for its last changes. After a VM whose copy failed no further copy is begun; the ones that were copied are still offered.

# What is said under the question that covers the first tasks of the marked VMs.
$script:AcrossSyncWords = @('A VM leaves the care of its old cluster first: from then on it is not started again by itself when its node fails, until it is',
    'under the care of the new one. Then it is copied, while it runs. One after the other, with no further question.',
    'After that you are asked for each VM when it is cut over. It goes off only then, for some minutes.')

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

# Ends the tasks of one VM: a copy that was not used is taken away, then its place decides (Complete-AcrossVmSurely).
function Close-AcrossSyncVm {
    param($Run, $Ctx, [object[]]$Rows)
    if (-not $Ctx.Moved) { Clear-AcrossSync -Ctx $Ctx }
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

# The tasks from the cut-over on. A no to the cut-over is asked once more, for the copy of hours would be thrown away: anything but a yes there leaves the VM
# running and copied, and the cut-over is asked again.
function Invoke-AcrossCutFlow {
    param($Run, $Ctx)
    $scan = $Run.Scan
    while ($true) {
        $flow = Invoke-FlowSteps -Title "Cut $($Ctx.Name) over to $($scan.Node.Name) of $($scan.To.Name)" -Steps @(Get-AcrossLastSteps -Ctx $Ctx) -Ctx $Ctx
        $cut = @($flow.Rows | Where-Object { "$($_.Id)" -eq 'V.3' })[0]
        if (-not $Ctx.Sync -or -not $cut.Answered -or -not (Test-CanAsk)) { return $flow }
        $why = @("With n, or Enter, $($Ctx.Name) runs on, its copy stays, and you are asked again whether it is cut over: the question can wait.")
        if (Read-YesNo -Question "Leave $($Ctx.Name) on $($scan.From.Name), and take its copy on $($scan.Node.Name) away?" -Why $why) { return $flow }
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
    foreach ($one in @($ready | Where-Object { $_ })) {
        Write-Section "CUT OVER: $($one.Ctx.Name)"
        $flow = Invoke-AcrossCutFlow -Run $run -Ctx $one.Ctx
        Close-AcrossSyncVm -Run $run -Ctx $one.Ctx -Rows (@($one.Rows) + @($flow.Rows))
    }
    if ($run.Results.Count -gt 0) { Write-AcrossEndTable -Run $run }
}
