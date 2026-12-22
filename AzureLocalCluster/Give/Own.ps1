# Task 8.2 for real: your own rights. Before anything is given, it reads what the administrator at this console may
# do: give roles in Azure, make the resource group, register resource providers, give rights in Active Directory, and
# act as an administrator of this server. One line each, OK, MISSING or NOT CHECKED. What cannot be given is named,
# with who can. It changes nothing.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep8x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-GiveOwnLeftOut -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-GiveOwnStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveOwnStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it reads with the sign-in and the accounts of task 8.1 of this run.
function Get-GiveOwnLeftOut {
    param($Ctx, $Step)
    $null = $Step
    if ($Ctx.Give) { return '' }
    return 'task 8.1 did not run this time: it signs in to Azure and reads the two accounts'
}

# What the account that signed in may do at a scope of Azure, as its sets of rights. Azure answers for the caller,
# with what comes through groups and from above.
function Get-GiveOwnSets {
    param([string]$Scope)
    return @((Get-ChapterTwoAzureJson -Path "$Scope/providers/Microsoft.Authorization/permissions?api-version=2022-04-01").value)
}

# One line about a right in Azure: OK when one of the sets allows every action of the list, else MISSING.
function Get-GiveAzureLine {
    param([string]$Id, [string]$Text, [object[]]$Sets, [string[]]$Actions, [string]$Where, [string]$Do)
    $not = @($Actions | Where-Object { $action = $_; @($Sets | Where-Object { Test-ChapterTwoSetAllows -Set $_ -Pattern $action }).Count -eq 0 })
    if ($not.Count -eq 0) { return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'OK' -Found "you may, $Where") }
    return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'MISSING' -Found "you may not, $Where (the right $($not[0]) is not yours)" -Do $Do)
}

# The three lines about Azure. $Give: what task 8.1 handed on. With no resource group yet, the rights are read at
# the subscription. A line about something that needs no doing (the group is there, every provider is registered)
# is OK and says so.
function Get-GiveAzureLines {
    param($Give)
    $azure = $Give.Azure
    $group = Get-SubscriptionLineGroup -Azure $azure
    $scope = "/subscriptions/$($azure.subscriptionId)"
    $where = "on the subscription $($azure.subscriptionName)"
    if ($group.There) { $scope += "/resourceGroups/$($azure.resourceGroup)"; $where = "on the resource group $($azure.resourceGroup)" }
    $sets = @(Get-GiveOwnSets -Scope $scope)
    $owner = 'An owner or a user access administrator of the subscription can.'
    $give = @{ Id = 'G-1'; Text = 'You may give roles in Azure'; Actions = 'Microsoft.Authorization/roleAssignments/write' }
    $lines = @(Get-GiveAzureLine @give -Sets $sets -Where $where -Do $owner)
    $make = @{ Id = 'G-2'; Text = 'You may make the resource group' }
    $done = New-ChapterTwoLine @make -Result 'OK' -Found 'the resource group is there: nothing to make'
    $write = 'Microsoft.Resources/subscriptions/resourceGroups/write'
    if (-not $group.There) { $done = Get-GiveAzureLine @make -Sets $sets -Actions $write -Where $where -Do 'An owner or a contributor can.' }
    $lines += $done
    $lines += Get-GiveProvidersLine -Sets $sets -Where $where
    return $lines
}

# The line about the resource providers: the ones that are not registered need the right to register each.
function Get-GiveProvidersLine {
    param([object[]]$Sets, [string]$Where)
    $text = 'You may register resource providers'
    $all = @(Get-AzResourceProvider -ListAvailable -ErrorAction Stop)
    $ready = @($all | Where-Object { "$($_.RegistrationState)" -eq 'Registered' } | ForEach-Object { "$($_.ProviderNamespace)" })
    $not = @($script:ChapterTwoProviders | Where-Object { $ready -notcontains $_ })
    if ($not.Count -eq 0) { return (New-ChapterTwoLine -Id 'G-3' -Text $text -Result 'OK' -Found 'every provider is registered: nothing to register') }
    $actions = @($not | ForEach-Object { "$_/register/action" })
    return (Get-GiveAzureLine -Id 'G-3' -Text $text -Sets $Sets -Actions $actions -Where $Where -Do 'An owner or a contributor of the subscription can.')
}

# The line about Active Directory: a member of the administrators of the domain, or of the forest, may make the unit
# and give the rights. For any other account the wizard cannot say it without trying: the line is NOT CHECKED.
function Get-GiveDirectoryLine {
    $text = 'You may give rights in Active Directory'
    $groups = @(Get-ChapterTwoRunningGroups)
    if (@($groups | Where-Object { $_ -match '-(512|519)\z' }).Count -gt 0) {
        return (New-ChapterTwoLine -Id 'G-4' -Text $text -Result 'OK' -Found 'you are an administrator of the domain')
    }
    $do = 'A domain administrator runs this step, or an account that may change the access list of the place that was named.'
    $found = 'you are no administrator of the domain: it cannot be read without trying'
    return (New-ChapterTwoLine -Id 'G-4' -Text $text -Result 'NOT CHECKED' -Found $found -Do $do)
}

# The line about this server.
function Get-GiveServerLine {
    $text = 'You are an administrator of this server'
    if (Test-IsAdmin) { return (New-ChapterTwoLine -Id 'G-5' -Text $text -Result 'OK' -Found 'this session runs as an administrator') }
    $do = 'Start PowerShell with "Run as administrator".'
    return (New-ChapterTwoLine -Id 'G-5' -Text $text -Result 'MISSING' -Found 'this session does not run as an administrator' -Do $do)
}

# The work of the task: the lines about Azure (NOT CHECKED when Azure does not answer), Active Directory, this server.
function Invoke-GiveOwnStep {
    param($Ctx, $Step)
    try { $lines = @(Get-GiveAzureLines -Give $Ctx.Give) }
    catch {
        $problem = $_
        $texts = [ordered]@{ 'G-1' = 'You may give roles in Azure'; 'G-2' = 'You may make the resource group'; 'G-3' = 'You may register resource providers' }
        $lines = @($texts.Keys | ForEach-Object { New-ChapterTwoLineUnread -Id $_ -Text $texts[$_] -Problem $problem })
    }
    $lines += Get-GiveDirectoryLine
    $lines += Get-GiveServerLine
    $Step.Data.Lines = $lines
    Write-ChapterTwoLines -Lines $lines
}

# Reads the task back: you may give all of it, or the task has gaps and says which lines.
function Test-GiveOwnStep {
    param($Ctx, $Step)
    $null = $Ctx
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    if ($open -eq 0) { return (New-StepCheck -Ok $true -Good "you may give all of it: $(Get-ChapterTwoLinesText -Lines $lines)") }
    return (New-StepCheck -Ok $true -Good (Get-ChapterTwoLinesText -Lines $lines) -Gaps)
}
