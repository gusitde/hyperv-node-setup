# The steps of a phase, run one by one: each is announced, explained, asked when it changes
# something, done, and checked. The results table at the end is the phase's proof.

# After a dry run that found changes to make: asks whether to go through the steps. Returns $null
# to go on, or the exit code that ends the phase: 0 in a session that cannot ask (the dry run is
# all it does there), 2 after a no.
function Confirm-PhaseSteps {
    param([int]$Phase)
    if (-not (Test-CanAsk)) {
        Write-Line 'INFO' ('DRY RUN: nothing was changed. This session cannot ask: to make the changes, start Setup-HyperVNode.ps1 ' +
            "at the console of the server and choose phase $Phase.")
        return 0
    }
    $go = 'Go through the steps now? Each change is explained and asked on its own before it is made.'
    if (Read-YesNo -Question $go) { return $null }
    Write-Line 'INFO' 'Nothing was changed.'
    return 2
}

# Asks before a step that changes something. Returns $true to go on. A step that only reads is
# not asked.
function Confirm-FlowStep {
    param($Step)
    if (-not $Step.Changes) { return $true }
    if ($Step.Typed) { return (Read-TypedYes -Question $Step.Ask) }
    return (Read-YesNo -Question $Step.Ask)
}

# Reads the result of a step back. Returns the check's text; throws when the result is not there.
function Get-StepCheck {
    param($Step, $Ctx)
    if (-not $Step.Check) { return '' }
    $check = & $Step.Check $Ctx $Step
    if (-not $check.Ok) { throw "the step ran, but its result is not there: $($check.Text)" }
    Write-Line 'OK' "checked: $($check.Text)"
    return "$($check.Text)"
}

# A step that is not done: left out by its own Ready (with the reason), or declined. Says so and
# returns its row: SKIP when the phase goes on without it, STOP when the phase ends there.
function Close-FlowStepUndone {
    param($Step, $Row, [string]$LeftOut)
    $Row.Result = 'STOP'
    if ($LeftOut -or $Step.OnNo -eq 'skip') { $Row.Result = 'SKIP' }
    $why = 'by your answer'
    if (-not (Test-CanAsk)) { $why = 'nobody can answer' }
    if ($LeftOut) { $why = $LeftOut; $Row.Detail = $LeftOut }
    Write-Line 'INFO' "$($Step.Id) $($Step.Name): not done, $why. Nothing was changed by this step."
    return $Row
}

# A step that failed: its row gets FAIL and the reason, and the FAIL line is printed. For an extra
# (OnFail continue) the line says that the phase goes on. Returns the row.
function Set-FlowStepFailed {
    param($Step, $Row, [string]$Message)
    $Row.Result = 'FAIL'
    $Row.Detail = ("$Message" -split "`r?`n")[0]
    $said = "Step $($Step.Id) $($Step.Name) failed: $($Row.Detail)"
    if ($Step.OnFail -eq 'continue') { $said = $said.TrimEnd('.') + '. The phase goes on without it.' }
    Write-Line 'FAIL' $said
    return $Row
}

# Runs one step. Returns its row of the results table: Id, Name, Result, Seconds, Detail.
# Result: OK, FAIL, SKIP (declined or left out, the phase goes on) or STOP (declined, the phase ends).
# A Ready that throws fails the step like an action that throws: the step is not asked and not done.
function Invoke-FlowStep {
    param($Step, [int]$Number, [int]$Total, $Ctx)
    $row = [pscustomobject]@{ Id = $Step.Id; Name = $Step.Name; Result = 'OK'; Seconds = 0; Detail = '' }
    $leftOut = ''
    $unready = ''
    try { if ($Step.Ready) { $leftOut = "$(& $Step.Ready $Ctx $Step)" } }
    catch { $unready = "it could not be prepared: $($_.Exception.Message)" }
    Write-StepHead -Step $Step -Number $Number -Total $Total
    if ($unready) { return (Set-FlowStepFailed -Step $Step -Row $row -Message $unready) }
    if ($leftOut -or -not (Confirm-FlowStep -Step $Step)) { return (Close-FlowStepUndone -Step $Step -Row $row -LeftOut $leftOut) }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $null = & $Step.Action $Ctx $Step
        $row.Detail = Get-StepCheck -Step $Step -Ctx $Ctx
    }
    catch { $null = Set-FlowStepFailed -Step $Step -Row $row -Message $_.Exception.Message }
    $row.Seconds = [int]$watch.Elapsed.TotalSeconds
    return $row
}

# Whether the run ends after this step: the exit code, or $null to go on. A failed step ends it
# with 3 (unless the step is an extra: OnFail continue), a declined one with 2 (1 when nobody could
# answer the question: nobody stopped it), and a step can end it itself through Ctx.Exit (the
# restart that Hyper-V needs gives 10).
function Get-FlowEnd {
    param($Row, $Ctx, $Step = $null)
    if ($Row.Result -eq 'FAIL' -and $Step -and $Step.OnFail -eq 'continue') { return $Ctx.Exit }
    if ($Row.Result -eq 'FAIL') { return 3 }
    if ($Row.Result -eq 'STOP' -and -not (Test-CanAsk)) { return 1 }
    if ($Row.Result -eq 'STOP') { return 2 }
    return $Ctx.Exit
}

# Runs the needed steps in order and prints the results table of all steps.
# Returns @{ Exit; Rows }: Exit is 0 when every needed step is done.
function Invoke-FlowSteps {
    param([string]$Title, [object[]]$Steps, $Ctx)
    $todo = @($Steps | Where-Object { $_.Needed })
    $rows = @()
    $exit = 0
    for ($i = 0; $i -lt $todo.Count; $i++) {
        $row = Invoke-FlowStep -Step $todo[$i] -Number ($i + 1) -Total $todo.Count -Ctx $Ctx
        $rows += $row
        $end = Get-FlowEnd -Row $row -Ctx $Ctx -Step $todo[$i]
        if ($null -ne $end) { $exit = [int]$end; break }
    }
    $all = @(Get-FlowRows -Steps $Steps -Rows $rows)
    Write-FlowSummary -Title $Title -Rows $all
    return @{ Exit = $exit; Rows = $all }
}
