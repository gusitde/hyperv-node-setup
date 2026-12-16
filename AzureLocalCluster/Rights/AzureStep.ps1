# Step 20.4 for real: the rights of the Azure account. It reads, with the sign-in of step 20.2, whether the account in
# Azure of the person who does the work holds the eight roles that Microsoft names for a deployment, on the resource
# group of the new system. It changes nothing and asks nothing: entry 21 gives what is missing. A role that is not
# held does not stop the entry, and the row of this step then reads GAPS.

# The step, from its texts in the data file.
function New-ChapterTwoRealStep20x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-RightsStepLeftOut -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-RightsStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-RightsStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the step is left out this time, or '': it reads with the sign-in and the answers of step 20.2 of this run.
function Get-RightsStepLeftOut {
    param($Ctx, $Step)
    $null = $Step
    if ($Ctx.Who) { return '' }
    return 'step 20.2 did not run this time: it signs in to Azure and says whose rights are read'
}

# The account whose rights are read: @{ Name; Id }. The person who does the work, as step 20.2 wrote it; when that
# person sits at this console, the account that signed in. An id that step 20.2 could not read is read again here.
function Get-RightsStepAccount {
    param($Who)
    $name = "$($Who.worker.azureAccount)"
    $id = "$($Who.worker.azureObjectId)"
    if (-not $id -and "$($Who.answeredBy)" -eq 'worker') { $id = Get-ChapterTwoAzureOwnId }
    if (-not $id) { $id = "$((Get-ChapterTwoAzureUser -SignIn $name).Id)" }
    return @{ Name = $name; Id = $id }
}

# The work of the step: whose rights, where, then the lines.
function Invoke-RightsStep {
    param($Ctx, $Step)
    $null = $Ctx
    $file = Read-ChapterTwoParameters
    $account = Get-RightsStepAccount -Who $file.who
    if (-not $account.Id) { throw "the account $($account.Name) could not be found in the tenant: its rights cannot be read" }
    $there = [bool](Get-SubscriptionLineGroup -Azure $file.azure).There
    $place = "the resource group $($file.azure.resourceGroup)"
    if (-not $there) { $place = "the subscription $($file.azure.subscriptionName) (the resource group is not made yet)" }
    Write-Line 'INFO' "The rights of $($account.Name) are read."
    Write-Line 'INFO' "Where: $place."
    $Step.Data.Lines = @(Get-RightsAzureLines -Azure $file.azure -ObjectId $account.Id -There $there)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
}

# Reads the step back: every role is held, or the step has gaps and says which lines.
function Test-RightsStep {
    param($Ctx, $Step)
    $null = $Ctx
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good (Get-ChapterTwoLinesText -Lines $lines) -Gaps:($open -gt 0))
}
