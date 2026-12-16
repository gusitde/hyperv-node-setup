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
# not asked. A step that names what it acts on (Word) has that name typed: the wrong one cannot be meant.
function Confirm-FlowStep {
    param($Step)
    if (-not $Step.Changes) { return $true }
    if ("$($Step.Word)") { return (Read-TypedWord -Question $Step.Ask -Hint "$($Step.Hint)" -Word "$($Step.Word)") }
    if ($Step.Typed) { return (Read-TypedYes -Question $Step.Ask) }
    return (Read-YesNo -Question $Step.Ask)
}

# Reads the result of a step back. Returns @{ Text; Stops; Gaps }: Stops when the check found what stops
# the work (a check step of phase 5: its line then reads STOP); Gaps when the step read everything and a
# line of it is missing or was not checked (its line reads WARN, never OK); throws when the result is
# not there.
function Get-StepCheck {
    param($Step, $Ctx)
    if (-not $Step.Check) { return @{ Text = ''; Stops = $false; Gaps = $false } }
    $check = & $Step.Check $Ctx $Step
    if (-not $check.Ok) { throw "the step ran, but its result is not there: $($check.Text)" }
    $word = 'OK'
    if ($check.Gaps) { $word = 'WARN' }
    if ($check.Stops) { $word = 'STOP' }
    Write-Line $word "checked: $($check.Text)"
    return @{ Text = "$($check.Text)"; Stops = [bool]$check.Stops; Gaps = [bool]$check.Gaps }
}

# A step that is not done: left out by its own Ready (with the reason), or declined. Says so and
# returns its row: SKIP when the phase goes on without it, STOP when the phase ends there.
function Close-FlowStepUndone {
    param($Step, $Row, [string]$LeftOut)
    $Row.Result = 'STOP'
    if ($LeftOut -or $Step.OnNo -eq 'skip') { $Row.Result = 'SKIP' }
    $why = 'by your answer'
    if (-not (Test-CanAsk)) { $why = 'nobody can answer' }
    if ($LeftOut) { $why = $LeftOut; $Row.Detail = $LeftOut } else { $Row.Answered = $true }
    Write-Line 'INFO' "$($Step.Id) $($Step.Name): not done, $why. Nothing was changed by this step."
    return $Row
}

# The node a step works on, for the detail log: Ctx.Node of phase 5 (Name, Fqdn) when it names one,
# else $null.
function Get-FlowStepNode {
    param($Ctx)
    if ($Ctx -isnot [System.Collections.IDictionary] -or -not $Ctx.Contains('Node') -or $null -eq $Ctx.Node) { return $null }
    if ($Ctx.Node -is [string] -or -not "$($Ctx.Node.Fqdn)") { return $null }
    return $Ctx.Node
}

# A step that failed: its row gets FAIL and the reason, and the FAIL line is printed. For an extra
# (OnFail continue) the line says that the phase goes on. The detail log gets the full error and what
# Windows logged since the step began, and the console one line that names the detail log. Returns the row.
function Set-FlowStepFailed {
    param($Step, $Row, [string]$Message, $ErrorRecord = $null, $Node = $null)
    $Row.Result = 'FAIL'
    $Row.Detail = ("$Message" -split "`r?`n")[0]
    $said = "Step $($Step.Id) $($Step.Name) failed: $($Row.Detail)"
    if ($Step.OnFail -eq 'continue') { $said = $said.TrimEnd('.') + '. The phase goes on without it.' }
    Write-Line 'FAIL' $said
    Write-DetailFailure -What $said -ErrorRecord $ErrorRecord -Message $Message -Events -Node $Node
    return $Row
}

# True when a failed step can be tried again in place: somebody is there to say so, and the step only
# reads, or its action can be repeated as it is (Again). Any other step is tried again by choosing
# its phase again: the phase then reads the server first, and a step that is half done is seen.
function Test-FlowStepAgain {
    param($Step)
    if (-not (Test-CanAsk)) { return $false }
    return ((-not $Step.Changes) -or [bool]$Step.Again)
}

# Asks after a failed step whether to try it again here. Only the letter r does: Enter, and any other
# answer, leaves the step as failed. Returns $true to try again.
function Read-FlowAgain {
    param($Step)
    Clear-PendingInput
    Write-Host ''
    Write-Host (ConvertTo-ShownText "  Step $($Step.Id) $($Step.Name) can be tried again here: nothing before it runs again.") -ForegroundColor White
    if ("$(Read-Answer '  > r = try this step again, Enter = stop here')".Trim() -ine 'r') { return $false }
    Write-Line 'INFO' "$($Step.Id) $($Step.Name): trying again."
    return $true
}

# Does the work of one step once: its action, then its check. Returns $true when the result is there.
# A failure is said, and written to the row.
function Invoke-FlowStepWork {
    param($Step, $Row, $Ctx)
    try {
        $null = & $Step.Action $Ctx $Step
        $checked = Get-StepCheck -Step $Step -Ctx $Ctx
        $Row.Detail = $checked.Text
        $Row.Result = 'OK'
        if ($checked.Gaps) { $Row.Result = 'GAPS' }
        if ($checked.Stops) { $Row.Result = 'STOP'; $Row.Found = $true }
        return $true
    }
    catch { $null = Set-FlowStepFailed -Step $Step -Row $Row -Message $_.Exception.Message -ErrorRecord $_ -Node (Get-FlowStepNode -Ctx $Ctx) }
    return $false
}

# Runs one step, between its begin and its end in the detail log (STEP). Returns its row of the
# results table: Id, Name, Result, Seconds, Detail (Invoke-FlowStepRun). $AfterStop: an earlier step
# of the run found what stops the work.
function Invoke-FlowStep {
    param($Step, [int]$Number, [int]$Total, $Ctx, [bool]$AfterStop = $false)
    Write-DetailStepBegin -Step $Step
    $row = Invoke-FlowStepRun -Step $Step -Number $Number -Total $Total -Ctx $Ctx -AfterStop $AfterStop
    Write-DetailStepEnd -Step $Step -Row $row
    return $row
}

# The run of one step. Result: OK, FAIL, SKIP (declined or left out, the phase goes on) or STOP (declined,
# the phase ends; or a check that found what stops the work: Found, and the flow goes on, its later steps
# say why they are left out; after such a check ($AfterStop) the head of a step that is left out is shown
# without What, Why and Command, as it does not run). A Ready that throws fails the step like an action
# that throws: the step is not asked and not done. A step that failed can be tried again in place when
# Test-FlowStepAgain says so: as often as the answer is r. Its time leaves out the seconds that questions
# asked inside it waited for an answer (Get-AnswerSeconds).
function Invoke-FlowStepRun {
    param($Step, [int]$Number, [int]$Total, $Ctx, [bool]$AfterStop = $false)
    $row = [pscustomobject]@{ Id = $Step.Id; Name = $Step.Name; Result = 'OK'; Seconds = 0; Detail = ''; Found = $false; Answered = $false }
    $leftOut = ''
    $unready = ''
    try { if ($Step.Ready) { $leftOut = "$(& $Step.Ready $Ctx $Step)" } }
    catch { $unready = "it could not be prepared: $($_.Exception.Message)"; $unreadyError = $_ }
    Write-StepHead -Step $Step -Number $Number -Total $Total -Short:([bool]$leftOut -and $AfterStop)
    if ($unready) { return (Set-FlowStepFailed -Step $Step -Row $row -Message $unready -ErrorRecord $unreadyError -Node (Get-FlowStepNode -Ctx $Ctx)) }
    if ($leftOut -or -not (Confirm-FlowStep -Step $Step)) { return (Close-FlowStepUndone -Step $Step -Row $row -LeftOut $leftOut) }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $asked = Get-AnswerSeconds
    $done = Invoke-FlowStepWork -Step $Step -Row $row -Ctx $Ctx
    while (-not $done -and (Test-FlowStepAgain -Step $Step) -and (Read-FlowAgain -Step $Step)) {
        $done = Invoke-FlowStepWork -Step $Step -Row $row -Ctx $Ctx
    }
    $row.Seconds = [int][math]::Max(0, $watch.Elapsed.TotalSeconds - ((Get-AnswerSeconds) - $asked))
    return $row
}

# Whether the run ends after this step: the exit code, or $null to go on. A failed step ends it
# with 3 (unless the step is an extra: OnFail continue), a declined one with 2 (1 when nobody could
# answer the question: nobody stopped it), and a step can end it itself through Ctx.Exit (the
# restart that Hyper-V needs gives 10).
function Get-FlowEnd {
    param($Row, $Ctx, $Step = $null)
    if ($Row.Result -eq 'STOP' -and $Row.PSObject.Properties['Found'] -and $Row.Found) { return $Ctx.Exit }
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
    $todo = @($Steps | Where-Object { $_.Needed -and $false -ne $_.Applies })
    $rows = @()
    $exit = 0
    $found = $false
    for ($i = 0; $i -lt $todo.Count; $i++) {
        $row = Invoke-FlowStep -Step $todo[$i] -Number ($i + 1) -Total $todo.Count -Ctx $Ctx -AfterStop $found
        $rows += $row
        if ($row.Result -eq 'STOP' -and $row.Found) { $found = $true }
        $end = Get-FlowEnd -Row $row -Ctx $Ctx -Step $todo[$i]
        if ($null -ne $end) { $exit = [int]$end; break }
    }
    $all = @(Get-FlowRows -Steps $Steps -Rows $rows)
    Write-DetailStepRows -Rows $all
    Write-FlowSummary -Title $Title -Rows $all
    return @{ Exit = $exit; Rows = $all }
}
