# Step 20.3 for real: the Azure subscription. It reads, with the sign-in of step 20.2, whether the subscription that
# step chose is ready for a new Azure Local system: every requirement is one line, OK, MISSING or NOT CHECKED. It
# changes nothing and asks nothing. A line that is not OK does not stop the entry: the steps after it read on, and
# the row of this step reads GAPS.

# The step, from its texts in the data file.
function New-ChapterTwoRealStep20x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-SubscriptionStepLeftOut -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-SubscriptionStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-SubscriptionStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the step is left out this time, or '': it reads with the sign-in and the choices of step 20.2 of this run. A
# sign-in that happens to be on this server is never used without that step.
function Get-SubscriptionStepLeftOut {
    param($Ctx, $Step)
    $null = $Step
    if ($Ctx.Who) { return '' }
    return 'step 20.2 did not run this time: it signs in to Azure and says which subscription is read'
}

# The work of the step: the reads, then the lines. What it could not read here yet is said.
function Invoke-SubscriptionStep {
    param($Ctx, $Step)
    $null = $Ctx
    $azure = (Read-ChapterTwoParameters).azure
    if (-not $azure -or -not "$($azure.subscriptionId)") { throw 'the parameters file names no subscription: step 20.2 writes it' }
    $Step.Data.Lines = @(Get-SubscriptionLines -Azure $azure)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Write-Line 'INFO' 'Not read here yet: the name of the vault and the account of the witness. Entry 22 asks them.'
    Write-Line 'INFO' 'To know: the subscription cannot be changed later. Another one means a new deployment.'
}

# Reads the step back: every line is OK, or the step has gaps and says which lines.
function Test-SubscriptionStep {
    param($Ctx, $Step)
    $null = $Ctx
    $lines = @($Step.Data.Lines)
    $text = Get-ChapterTwoLinesText -Lines $lines
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($open -gt 0))
}
