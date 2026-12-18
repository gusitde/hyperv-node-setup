# Task 7.4 for real: the rights of the Azure account. It reads, with the sign-in of task 7.2, whether the account in
# Azure of the person who does the work holds the eight roles that Microsoft names for a deployment, on the resource
# group of the new system. It changes nothing and asks nothing: step 8 gives what is missing. A role that is not
# held does not stop the step, and the row of this task then reads GAPS.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep7x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-RightsStepLeftOut -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-RightsStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-RightsStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it reads with the sign-in and the answers of task 7.2 of this run.
function Get-RightsStepLeftOut {
    param($Ctx, $Step)
    $null = $Step
    if ($Ctx.Who) { return '' }
    return 'task 7.2 did not run this time: it signs in to Azure and says whose rights are read'
}

# The account whose rights are read: @{ Name; Id; Why }. The person who does the work, as task 7.2 wrote it; when
# that person sits at this console (alone, or as the administrator too), the account that signed in. An id that task
# 7.2 could not read is read again
# here. Why: when there is no id, the reason: the tenant has no such account, or the tenant could not be asked (which
# says nothing about the account).
function Get-RightsStepAccount {
    param($Who)
    $name = "$($Who.worker.azureAccount)"
    $id = "$($Who.worker.azureObjectId)"
    if (-not $id -and "$($Who.answeredBy)" -in 'worker', 'both') { $id = Get-ChapterTwoAzureOwnId }
    if ($id) { return @{ Name = $name; Id = $id; Why = '' } }
    $found = Get-ChapterTwoAzureUser -SignIn $name
    $why = "the account $name was not found in the tenant"
    if ("$($found.State)" -eq 'unread') { $why = "the tenant could not be asked for the account $name ($($found.Reason))" }
    return @{ Name = $name; Id = "$($found.Id)"; Why = $why }
}

# The lines of the task for one account. When the account is not found in the tenant, or the resource group cannot be
# read, nothing can be said of any role: every line is then NOT CHECKED, and the step reads on.
function Get-RightsStepLines {
    param($File, $Account)
    if (-not $Account.Id) { return (Get-RightsUnreadLines -Why "$($Account.Why)") }
    $group = Get-SubscriptionLineGroup -Azure $File.azure
    if ("$($group.Line.Result)" -eq 'NOT CHECKED') { return (Get-RightsUnreadLines -Why "the resource group could not be read ($($group.Line.Found))") }
    $place = "the resource group $($File.azure.resourceGroup)"
    if (-not $group.There) { $place = "the subscription $($File.azure.subscriptionName) (the resource group is not made yet)" }
    Write-Line 'INFO' "Where: $place."
    return (Get-RightsAzureLines -Azure $File.azure -ObjectId $Account.Id -There ([bool]$group.There))
}

# The work of the task: whose rights, where, then the lines.
function Invoke-RightsStep {
    param($Ctx, $Step)
    $file = Read-ChapterTwoParameters
    $account = Get-RightsStepAccount -Who $file.who
    Write-Line 'INFO' "The rights of $($account.Name) are read."
    $Step.Data.Lines = @(Get-RightsStepLines -File $file -Account $account)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    $note = "The roles of $($account.Name) for a deployment, on the resource group $($file.azure.resourceGroup). Step 8 gives what is missing (task 8.5)."
    Add-ResultPart -Ctx $Ctx -Key 'azure' -Lines $Step.Data.Lines -Note $note
}

# Reads the task back: every role is held, or the task has gaps and says which lines.
function Test-RightsStep {
    param($Ctx, $Step)
    $null = $Ctx
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good (Get-ChapterTwoLinesText -Lines $lines) -Gaps:($open -gt 0))
}
