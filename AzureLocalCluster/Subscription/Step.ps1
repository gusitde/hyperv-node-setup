# Task 7.3 for real: the Azure subscription. It reads, with the sign-in of task 7.2, whether the subscription that
# task chose is ready for a new Azure Local system: every requirement is one line, OK, MISSING or NOT CHECKED. It
# changes nothing and asks nothing. A line that is not OK does not stop the step: the tasks after it read on, and
# the row of this task reads GAPS.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep7x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-SubscriptionStepLeftOut -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-SubscriptionStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-SubscriptionStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it reads with the sign-in and the choices of task 7.2 of this run. A
# sign-in that happens to be on this server is never used without that task.
function Get-SubscriptionStepLeftOut {
    param($Ctx, $Step)
    $null = $Step
    if ($Ctx.Who) { return '' }
    return 'task 7.2 did not run this time: it signs in to Azure and says which subscription is read'
}

# The work of the task: the reads, then the lines. What it could not read here yet is said.
function Invoke-SubscriptionStep {
    param($Ctx, $Step)
    $azure = (Read-ChapterTwoParameters).azure
    if (-not $azure -or -not "$($azure.subscriptionId)") { throw 'the parameters file names no subscription: task 7.2 writes it' }
    $Step.Data.Lines = @(Get-SubscriptionLines -Azure $azure)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Add-ResultPart -Ctx $Ctx -Key 'subscription' -Lines $Step.Data.Lines -Note "The subscription $($azure.subscriptionName), read with the sign-in of task 7.2."
    Write-Line 'INFO' 'Not read here yet: the name of the vault and the account of the witness. Step 9 asks them.'
    Write-Line 'INFO' 'To know: the subscription cannot be changed later. Another one means a new deployment.'
}

# Reads the task back: every line is OK, or the task has gaps and says which lines.
function Test-SubscriptionStep {
    param($Ctx, $Step)
    $null = $Ctx
    $lines = @($Step.Data.Lines)
    $text = Get-ChapterTwoLinesText -Lines $lines
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($open -gt 0))
}
