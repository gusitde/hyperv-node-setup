# Task 16.4 for real: the moves. It works from what task 16.2 read in this run. The VMs are marked in the list and
# never typed; one question covers the shut-down of the running ones; on a cluster where Azure Local's cloud layer
# runs, each VM is confirmed on its own with the typed word yes; the switch for a switch name that the node lacks is
# chosen once. Then the VMs move one at a time, in the order of the list, each through its own tasks V.1 to V.7
# (Across/VmSteps.ps1). After a VM that failed no further VM is started. Once a VM has moved on this way, one typed yes
# can stand for all these questions (Across/OneYes.ps1).

# What is said under the question about the running VMs.
$script:AcrossShutWords = @('A VM moves from one Azure Local system to the other by copy: it is shut down by its own shut-down, its files are',
    'copied and compared, and it is started again on the other side. It is away for as long as its copy takes.',
    'The move of a VM that is shut down is the way that Microsoft names onto Azure Local.',
    'A no leaves every running VM of this run where it is; a VM that is off is moved as it is.')

# Task 16.4, from its texts in the data file.
function New-ChapterTwoRealStep16x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Changes = 'both clusters'; Ask = "$($Data.Ask)"; OnNo = 'skip'; Data = @{ Reads = "$($Data.Reads)"; Run = $null } }
    $step.Ready = { param($c, $s) Get-AcrossMoveLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-AcrossMoveStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-AcrossMoveStep -Step $s }
    return (New-FlowStep @step)
}

# Why task 16.4 is left out, or '': the scan was not made in this run, nobody can answer, a line of the scan that
# a move stands on reads MISSING (the two systems, the cluster commands, the place, the storage), or no VM of the
# scan can move to the place as it is (seen on a real run: the mark was asked over an empty list).
function Get-AcrossMoveLeftOut {
    param($Ctx)
    $left = Get-AcrossScanLeftOut -Ctx $Ctx
    if ($left) { return $left }
    if (-not (Test-CanAsk)) { return 'this session cannot ask: no VM is moved in it' }
    $needed = @('X-1', 'X-2', 'X-4', 'X-5', 'X-6')
    $stop = @(Get-AcrossLines -Scan $Ctx.Across | Where-Object { $_.Result -eq 'MISSING' -and $needed -contains "$($_.Id)" })[0]
    if ($stop) { return "line $($stop.Id) of the scan reads MISSING ($($stop.Found)): no VM is moved until it is set right" }
    if (@($Ctx.Across.List.Can | Where-Object { $_ }).Count -eq 0) {
        return 'no VM can move to the place that task 16.2 read as it is (its lines V-1 on say why): there is nothing to mark'
    }
    return ''
}

# The risk of a VM that was made in Azure, in Microsoft's words, and what a yes says about these VMs ($Name).
function Get-AcrossAzureWords {
    param($Scan, [string]$Name)
    return @("Azure Local's cloud layer runs on $($Scan.From.Name): a VM there may have been made in Azure (an Azure Local VM).",
        "Microsoft lists as unsupported for such a VM: 'Live migrate a VM from one cluster to another'.",
        "Microsoft: 'Performing these operations can lead to Azure Local VMs becoming unmanageable from the Azure portal.'",
        "Microsoft: 'Currently, conversion of an Azure Arc-enabled server or an unmanaged VM to an Azure Local VM isn't supported.'",
        "On $($Scan.To.Name) the VM is a plain Hyper-V VM: Azure does not show it. This server cannot see which VMs were made in Azure.",
        "Type yes only when you know that $Name was.")
}

# The typed yes for one VM on a cluster where Azure Local's cloud layer runs: that it was not made in Azure. Returns $true for yes.
function Confirm-AcrossNotAzure {
    param($Scan, $Row)
    $name = "$($Row.name)"
    $why = @(Get-AcrossAzureWords -Scan $Scan -Name $name) -replace ' was\.$', ' was not.'
    return (Read-TypedYes -Question "$name was NOT made in Azure: move it?" -Why $why)
}

# The marked VMs that go on to their tasks: none after a no to an account whose sign-in ends after four hours (Get-MoveSignInStop);
# a running VM is left where it is after a no to the shut-down of running VMs, and so is a VM that is not confirmed as not made in
# Azure. Each VM that is left gets its line in the results. One yes for the whole list (Confirm-AcrossOneYes) stands for both.
function Confirm-AcrossRows {
    param($Run, [object[]]$Rows)
    $stop = Get-MoveSignInStop
    if ($stop) {
        foreach ($row in @($Rows)) { Add-AcrossResult -Run $Run -Name "$($row.name)" -On "$($row.computer)" -Kind 'no' -Text "not moved: $stop" }
        return @()
    }
    $Run.OneYes = Confirm-AcrossOneYes -Run $Run -Rows $Rows
    if ($Run.OneYes) { Set-AcrossOneYesCfg -Run $Run; return @($Rows) }
    $shut = $true
    if (@($Rows | Where-Object { "$($_.state)" -eq 'Running' }).Count -gt 0) {
        $shut = [bool](Read-YesNo -Question 'Shut running VMs down for their move?' -Why $script:AcrossShutWords)
    }
    # kept for task V.1 of each VM: a VM that runs by then is not shut down after a no
    $Run.Shut = $shut
    $out = @()
    foreach ($row in @($Rows)) {
        $left = ''
        if (-not $shut -and "$($row.state)" -eq 'Running') { $left = 'not moved: the shut-down of running VMs was declined' }
        elseif ("$($Run.Scan.Cloud)" -ne 'no' -and -not (Confirm-AcrossNotAzure -Scan $Run.Scan -Row $row)) { $left = 'not moved: not confirmed' }
        if ($left) { Add-AcrossResult -Run $Run -Name "$($row.name)" -On "$($row.computer)" -Kind 'no' -Text $left; continue }
        $out += $row
    }
    return $out
}

# One marked VM: its heading with its place in the list ($Place: 'VM 2 OF 4'), its tasks, then where it is and how
# it ended. After a VM that ends the run (Get-AcrossRunStop), a VM is not started.
function Invoke-AcrossVm {
    param($Run, $Row, [string]$Place)
    $stop = Get-AcrossRunStop -Run $Run
    if ($stop) {
        Add-AcrossResult -Run $Run -Name "$($Row.name)" -On "$($Row.computer)" -Kind 'no' -Text "not started: $stop"
        return
    }
    $ctx = New-AcrossVmCtx -Run $Run -Row $Row
    $title = "Move $($ctx.Name) to $($Run.Scan.Node.Name) of $($Run.Scan.To.Name)"
    Write-Section "${Place}: $($ctx.Name)"
    if ($Run.OneYes) { Write-Line 'INFO' 'Your one yes covers this run. To end it after this VM, press S in this window.' }
    $flow = Invoke-FlowSteps -Title $title -Steps @(Get-AcrossVmSteps -Ctx $ctx) -Ctx $ctx
    Complete-AcrossVmSurely -Run $Run -Ctx $ctx -Flow $flow
    Set-AcrossRunStop -Run $Run -Ctx $ctx
}

# The lines at the end of a run: each VM, where it is now, how it ended, and below a VM that its check stopped each
# reason, so that nobody has to look for them further up.
function Write-AcrossEndTable {
    param($Run)
    Write-Section 'THE VMS OF THIS RUN'
    foreach ($r in @($Run.Results | Where-Object { $_ })) {
        Write-Line 'INFO' "$($r.Name) (now on $($r.On)): $($r.Text)"
        foreach ($why in @($r.Why | Where-Object { $_ })) { Write-Line 'INFO' "  $why" }
    }
    Write-Line 'INFO' "The record of these moves: $(Get-AcrossRecordPath)"
}

# The work of task 16.4: the lists, what earlier runs left (read again, for the scan may be some time ago: the last lines before the
# window of the marking opens), the marking, how long the marked ones take, the questions of the run, then each marked VM through its
# tasks, and the lines of the run.
function Invoke-AcrossMoveStep {
    param($Ctx, $Step)
    $scan = $Ctx.Across
    $run = @{ Scan = $scan; Cfg = (Get-AcrossSettings); Chosen = @{}; Results = @(); OneYes = $false; Switched = $false; Stop = '' }
    $Step.Data.Run = $run
    $run.Cfg.Places = @(Get-AcrossSearchPlaces -Scan $scan)
    Write-MoveLists -Can $scan.List.Can -Cannot $scan.List.Cannot -Warn $scan.List.Warn
    $scan.Left = @(Read-AcrossLeft -Scan $scan)
    Write-AcrossLeft -Scan $scan
    $mark = @{ Rows = @($scan.List.Can); Blocked = @($scan.List.Cannot); Warn = @($scan.List.Warn) }
    $pick = Select-MoveVMs @mark -Title "Move VMs from $($scan.From.Name) to $($scan.To.Name)"
    if ([int]$pick.Code -ne 0) { return }
    Write-AcrossPace -Scan $scan -Rows @($pick.Rows) -Word 'are marked'
    $rows = @(Confirm-AcrossRows -Run $run -Rows @($pick.Rows))
    if ($rows.Count -gt 0 -and -not $run.Switched) { $run.Chosen = Select-AcrossSwitches -Scan $scan -Rows $rows }
    try { for ($i = 0; $i -lt $rows.Count; $i++) { Invoke-AcrossVm -Run $run -Row $rows[$i] -Place "VM $($i + 1) OF $($rows.Count)" } }
    finally { $script:MoveSourceAsk.Tries = 20 }
    Write-AcrossEndTable -Run $run
}

# Reads task 16.4 back, from the results of its VMs: how many moved, and which did not. A VM that failed fails the
# task; a VM that was left where it is, or that moved and has no cluster's care or no network, makes the row read GAPS. So does
# a list that was left without a mark: the task runs only when a VM can move, and none did.
function Test-AcrossMoveStep {
    param($Step)
    $results = @($Step.Data.Run.Results | Where-Object { $_ })
    if ($results.Count -eq 0) { return (New-StepCheck -Ok $true -Good 'no VM was marked: nothing was moved' -Gaps) }
    $moved = @($results | Where-Object { @('moved', 'left') -contains $_.Kind })
    $text = "$($moved.Count) of $($results.Count) VM(s) moved"
    if ($moved.Count -gt 0) { $text += " ($(@($moved | ForEach-Object { $_.Name }) -join ', '))" }
    $other = @($results | Where-Object { $_.Kind -ne 'moved' } | ForEach-Object { "$($_.Name): $($_.Text)" })
    if ($other.Count -gt 0) { $text += "; $($other -join '; ')" }
    $failed = @($results | Where-Object { $_.Kind -eq 'failed' }).Count
    return (New-StepCheck -Ok ($failed -eq 0) -Good $text -Bad $text -Gaps:($other.Count -gt 0))
}
