# Step 21.5 for real: rights in Azure. It gives the account in Azure of the person who does the work the roles of a
# deployment that it does not hold yet, on the resource group of the new cluster, and nothing else. The roles are read
# first, as step 20.4 reads them; the ones to give are listed in the head of the step, with what each lets the account
# do. The sign-in name of the account is typed to do it. Each role is noted in the record at once when it is given.
# Then all the roles are read back: the giving is validated by a read, never taken on trust.

# The step, from its texts in the data file. Its question, its word and its command are set when it is prepared: they
# name the real account and the real roles, not the examples of the data file.
function New-ChapterTwoRealStep21x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'azure'; Ask = 'Give the account of the person who does the work the roles that it does not hold?'
        Command = 'New-AzRoleAssignment'; Data = @{ Reads = "$($Data.Reads)"; Plan = @(); Given = @(); Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Set-GiveRolesPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-GiveRolesStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveRolesStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# The roles of the list that the account does not hold now, as their names. Throws when a role could not be read:
# nothing is given on a guess.
function Get-GiveRolesMissing {
    param($Give)
    $lines = @(Get-RightsAzureLines -Azure $Give.Azure -ObjectId "$($Give.Worker.Azure.Id)" -There $true)
    $unread = @($lines | Where-Object { $_.Result -eq 'NOT CHECKED' })
    if ($unread.Count -gt 0) { throw "the roles of $($Give.Worker.Azure.Name) could not be read ($($unread[0].Found))" }
    return @($lines | Where-Object { $_.Result -eq 'MISSING' } | ForEach-Object { "$($_.Requirement)" })
}

# The roles to give, for the head of the step: one line each, with what it lets the account do.
function Get-GiveRolesList {
    param([string[]]$Missing, [string]$Group)
    $lines = @("To give now, on the resource group $Group, and nowhere else:")
    foreach ($role in @($script:ChapterTwoRoles | Where-Object { $Missing -contains $_.Name })) { $lines += "- $($role.Name): $($role.Lets)" }
    return $lines
}

# Why the step is left out this time, or '': it gives with the sign-in and the accounts of step 21.1 of this run, on a
# resource group that is there. Throws when the group could not be read: that says nothing about the group.
function Get-GiveRolesLeftOut {
    param($Ctx)
    if (-not $Ctx.Give) { return 'step 21.1 did not run this time: it signs in to Azure and reads the two accounts' }
    $group = Get-SubscriptionLineGroup -Azure $Ctx.Give.Azure
    if ("$($group.Line.Result)" -eq 'NOT CHECKED') { throw "the resource group could not be read ($($group.Line.Found))" }
    if (-not $group.There) { return "the resource group $($Ctx.Give.Azure.resourceGroup) is not there: step 21.4 makes it" }
    return ''
}

# Prepares the step from what the account holds now, before its head is shown. With nothing to give the step changes
# nothing and asks nothing. Returns why it is left out, or ''.
function Set-GiveRolesPlan {
    param($Ctx, $Step)
    $leftOut = Get-GiveRolesLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $name = "$($Ctx.Give.Worker.Azure.Name)"
    $group = "$($Ctx.Give.Azure.resourceGroup)"
    $missing = @(Get-GiveRolesMissing -Give $Ctx.Give)
    $Step.Data.Plan = $missing
    if ($missing.Count -eq 0) {
        $Step.Changes = ''; $Step.Marks = @(); $Step.Command = '(nothing to give)'
        $now = "Now: $name holds every role on the resource group $group. Nothing to give."
        $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $now -Width 88)
        return ''
    }
    $Step.Ask = "Give these $($missing.Count) role(s) to $($name)?"
    $Step.Word = $name
    $Step.Hint = "the account's sign-in name"
    $Step.Command = "New-AzRoleAssignment -RoleDefinitionName <each> -ResourceGroupName $group"
    if ($Step.Command.Length -gt 89) { $Step.Command = 'New-AzRoleAssignment -RoleDefinitionName <each> -ResourceGroupName <the group>' }
    $Step.What = @($Step.What) + @(Get-GiveRolesList -Missing $missing -Group $group)
    return ''
}

# Gives one role and notes it in the record at once. Returns $true when it was given now, $false when Azure says that
# the account has it already (a second try, while Azure's own list was not up to date). Throws, with the role and the
# reason, when Azure refuses.
function Add-GiveRole {
    param($Give, [string]$Role)
    $azure = $Give.Azure
    $with = @{ ObjectId = "$($Give.Worker.Azure.Id)"; ObjectType = 'User'; RoleDefinitionName = $Role; ResourceGroupName = "$($azure.resourceGroup)" }
    try { $given = New-AzRoleAssignment @with -ErrorAction Stop -WarningAction SilentlyContinue }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        if ($why -notmatch 'already exists') { throw "the role $Role was not given: $why" }
        Write-Line 'INFO' "is there already: $Role"
        return $false
    }
    $where = "resource group $($azure.resourceGroup) of the subscription $($azure.subscriptionName) ($($azure.subscriptionId))"
    $note = @{ What = 'role'; Name = $Role; Where = $where; To = "$($Give.Worker.Azure.Name)"; Id = "$($given.RoleAssignmentId)" }
    Add-ChapterTwoGiven @note -By "$($Give.Administrator.AzureAccount)"
    Write-Line 'OK' "given: $Role"
    return $true
}

# The work of the step. The roles are read once more right before the giving, so that a second try gives only what is
# still missing: a role that is there is never given twice, and never more is given than the question named.
function Invoke-GiveRolesStep {
    param($Ctx, $Step)
    if (@($Step.Data.Plan).Count -eq 0) { return }
    Assert-ChapterTwoGivenWritable
    $now = @(Get-GiveRolesMissing -Give $Ctx.Give)
    foreach ($role in @($Step.Data.Plan | Where-Object { $now -contains $_ })) {
        if (Add-GiveRole -Give $Ctx.Give -Role "$role") { $Step.Data.Given = @($Step.Data.Given) + @("$role") }
    }
}

# Reads the step back: every role of the list reads as held. Azure can need a moment until a new role shows in its
# answer: the read is made again, up to four times. The lines are shown: they are the validation.
function Test-GiveRolesStep {
    param($Ctx, $Step)
    $give = $Ctx.Give
    $lines = @()
    foreach ($try in 1..4) {
        $lines = @(Get-RightsAzureLines -Azure $give.Azure -ObjectId "$($give.Worker.Azure.Id)" -There $true)
        if (@($lines | Where-Object { $_.Result -ne 'OK' }).Count -eq 0) { break }
        if ($try -lt 4) { Start-Sleep -Seconds 5 }
    }
    $Step.Data.Lines = $lines
    Write-ChapterTwoLines -Lines $lines
    $text = Get-ChapterTwoLinesText -Lines $lines
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    if ($open -gt 0) { return (New-StepCheck -Ok $false -Bad "after the giving, not every role reads as held: $text") }
    $did = "$(@($Step.Data.Given).Count) role(s) given now"
    if (@($Step.Data.Plan).Count -eq 0) { $did = 'nothing to give' }
    return (New-StepCheck -Ok $true -Good "$did; the account holds every role: $text")
}
