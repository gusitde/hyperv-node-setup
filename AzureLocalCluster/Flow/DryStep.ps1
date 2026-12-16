# One step of chapter 2 in the dry run. The step is shown and asked exactly as it will be: its head with what
# it does, why, what it can cost and the command behind it (the shared head of a step, Flow/Step.ps1 of the
# module HyperVNode), then its question. The work itself is not done: the step says so, and its row in the
# results table reads DRY, never OK. A dry run changes no server, no directory and no cloud.

# A step of the data file as a step of the flow. A step with a question is one that will change something.
function New-ChapterTwoStep {
    param($Data)
    $changes = ''
    if ("$($Data.Ask)") { $changes = 'chapter2' }
    return (New-FlowStep -Id "$($Data.Id)" -Name "$($Data.Name)" -Changes $changes -Marks @($Data.Marks) -What @($Data.What) -Why @($Data.Why) `
            -Risk @($Data.Risk) -Command "$($Data.Command)" -Ask "$($Data.Ask)" -Typed:("$($Data.Word)" -eq 'yes') -Data $Data)
}

# The confirmation of a step that names what it acts on: the name itself is typed (a node, a cluster, a
# service tag, a sign-in name), so that the wrong one cannot be meant. Returns $true for the exact word.
function Read-TypedWord {
    param([string]$Question, [string]$Hint, [string]$Word)
    Clear-PendingInput
    Write-Host ''
    Write-Host ('  ' + (ConvertTo-ShownText $Question)) -ForegroundColor White
    Write-DetailLog -Kind 'ASK' -Text $Question
    return ("$(Read-Answer "  Type $Hint to do it (anything else: not done)")".Trim() -ieq $Word)
}

# Asks the question of a step as the real run will ask it. Returns $true to go on. A step that only reads is
# not asked. In a session that cannot ask, the question is named and the dry run goes on: nothing is changed
# either way, and the whole entry is to be seen.
function Confirm-DryStep {
    param($Step)
    if (-not $Step.Changes) { return $true }
    if (-not (Test-CanAsk)) {
        Write-Line 'INFO' "Not asked, because this session cannot ask: $($Step.Ask)"
        return $true
    }
    $word = "$($Step.Data.Word)"
    if ($word -eq '') { return (Read-YesNo -Question $Step.Ask) }
    if ($word -eq 'yes') { return (Read-TypedYes -Question $Step.Ask) }
    return (Read-TypedWord -Question $Step.Ask -Hint "$($Step.Data.Hint)" -Word $word)
}

# What a step shows before its question (a list, a table), as an example: its lines stand in the data file.
function Write-DryStepShows {
    param($Step)
    $lines = @($Step.Data.Shows)
    if ($lines.Count -eq 0) { return }
    Write-Host ''
    Write-Host '  An example of what this step shows:' -ForegroundColor DarkGray
    foreach ($line in $lines) { Write-Host (ConvertTo-ShownText "$line") }
    Write-DetailLog -Kind 'LINE' -Text ("example shown:`n" + ($lines -join "`n"))
}

# The end of a step in the dry run: it says that nothing was changed, and what the step will have to read
# back before it may say done.
function Write-DryStepEnd {
    param($Step)
    $kind = 'This step only reads.'
    if ($Step.Changes) { $kind = 'The work of this step was not done.' }
    Write-Line 'INFO' "DRY RUN: nothing was changed. $kind"
    Write-Line 'INFO' "In a real run it is done when it reads: $($Step.Data.Reads)"
}

# Runs one step as a dry run, between its begin and its end in the detail log. Returns its row of the results
# table: DRY, or STOP when its question was answered with no (the entry ends there, as it will in a real run).
function Invoke-DryStep {
    param($Step, [int]$Number, [int]$Total)
    $row = [pscustomobject]@{ Id = $Step.Id; Name = $Step.Name; Result = 'DRY'; Seconds = 0; Detail = 'dry run: nothing was changed'
        Found = $false; Answered = $false }
    Write-DetailStepBegin -Step $Step
    Write-StepHead -Step $Step -Number $Number -Total $Total
    Write-DryStepShows -Step $Step
    if (Confirm-DryStep -Step $Step) { Write-DryStepEnd -Step $Step }
    else { $row = Close-FlowStepUndone -Step $Step -Row $row -LeftOut '' }
    Write-DetailStepEnd -Step $Step -Row $row
    return $row
}
