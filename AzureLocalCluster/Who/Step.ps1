# Task 7.2 for real: who and where. It signs in to Azure, asks where the new cluster will live, offering a list wherever
# one can be read, and asks for the people of the work: the administrator who gives the rights and the person who does
# the work, as a rule two accounts; a person who is both, with one account, says so. It writes the answers into the
# parameters file. It changes no server, no directory and no cloud: it writes one file next to the script.

# The task, from its texts in the data file. Its question marks are its own questions: it asks no yes before them.
function New-ChapterTwoRealStep7x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Answers = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-WhoStepLeftOut -Step $s }
    $step.Action = { param($c, $s) Invoke-WhoStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-WhoStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': a tool for it is missing, or this session cannot ask.
function Get-WhoStepLeftOut {
    param($Step)
    $null = $Step
    $need = @('Az.Accounts', 'Az.Resources', 'RSAT-AD-PowerShell')
    $missing = @(Get-ChapterTwoToolState | Where-Object { $need -contains $_.Tool.Name -and $_.State -ne 'there' } | ForEach-Object { $_.Tool.Name })
    if ($missing.Count -gt 0) { return "a tool for it is not on this server ($($missing -join ', ')): task 7.1 installs it" }
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this task are asked at the console of the server' }
    return ''
}

# The answers as the sections of the parameters file.
function ConvertTo-WhoSections {
    param($Answers)
    $worker = $Answers.People.Worker
    $own = $Answers.People.Administrator
    $who = [ordered]@{ answeredBy = "$($Answers.People.Role)" }
    $who.worker = [ordered]@{ directoryAccount = "$($worker.DirectoryAccount)"; azureAccount = "$($worker.AzureAccount)" }
    $who.worker.azureObjectId = "$($worker.AzureId)"
    $who.administrator = [ordered]@{ directoryAccount = "$($own.DirectoryAccount)"; azureAccount = "$($own.AzureAccount)" }
    return [ordered]@{
        who = $who
        azure = [ordered]@{ tenantId = "$($Answers.Subscription.TenantId)"; subscriptionId = "$($Answers.Subscription.Id)"
            subscriptionName = "$($Answers.Subscription.Name)"; region = "$($Answers.Region.Name)"; regionText = "$($Answers.Region.Text)"
            resourceGroup = "$($Answers.Group.Name)"; resourceGroupIsNew = [bool]$Answers.Group.IsNew }
        directory = [ordered]@{ unitPlace = "$($Answers.UnitPlace)"; unitThere = [bool]$Answers.Unit.There; unit = "$($Answers.Unit.Unit)" }
    }
}

# The work of the task: the questions in their order, then the file. An answer that cannot be used throws: nothing is
# written then, and the task can be tried again in place.
function Invoke-WhoStep {
    param($Ctx, $Step)
    Assert-ChapterTwoParametersWritable
    $a = @{}
    $a.SignedIn = Read-WhoAzureAccount
    $a.Subscription = Read-WhoSubscription
    $a.Region = Read-WhoRegion
    $a.Group = Read-WhoGroup -Region $a.Region
    $a.People = Read-WhoPeople -SignedIn $a.SignedIn
    $a.Unit = Read-WhoUnit
    $a.UnitPlace = "$($a.Unit.Place)"
    Save-ChapterTwoParameters -Sections (ConvertTo-WhoSections -Answers $a)
    $Step.Data.Answers = $a
    $Ctx.Who = $a
    Write-Table (Get-WhoAnswerRows -Answers $a)
    Add-ServerReportPart -Ctx $Ctx -Key 'who' -Title 'Who does the work, and where' -Rows (Get-WhoAnswerRows -Answers $a)
}

# The answers as the list that the task shows when it has written the file: the people, then the place in Azure and
# the place in Active Directory.
function Get-WhoAnswerRows {
    param($Answers)
    $kind = 'there already'
    if ($Answers.Group.IsNew) { $kind = 'new, not made yet' }
    $rows = @(Get-WhoPeopleRows -People $Answers.People)
    $rows += [pscustomobject]@{ Answer = 'Subscription'; Value = "$($Answers.Subscription.Name)" }
    $rows += [pscustomobject]@{ Answer = 'Resource group'; Value = "$($Answers.Group.Name) ($kind), in $($Answers.Region.Text)" }
    if ($Answers.Unit.There) { $rows += [pscustomobject]@{ Answer = 'The OU of the cluster'; Value = "$($Answers.Unit.Path) (there already)" } }
    else { $rows += [pscustomobject]@{ Answer = 'The unit will be made in'; Value = "$($Answers.UnitPlace)" } }
    return $rows
}

# Reads the task back: the file holds the answers, and this window works in the chosen subscription.
function Test-WhoStep {
    param($Ctx, $Step)
    $null = $Ctx
    $a = $Step.Data.Answers
    $saved = Read-ChapterTwoParameters
    $good = "the file holds these answers; this window works in the subscription $($a.Subscription.Name)"
    $held = @("$($saved.azure.subscriptionId)", "$($saved.directory.unitPlace)", "$($saved.who.worker.directoryAccount)")
    $asked = @("$($a.Subscription.Id)", "$($a.UnitPlace)", "$($a.People.Worker.DirectoryAccount)")
    if (($held -join '|') -ne ($asked -join '|')) {
        return (New-StepCheck -Ok $false -Good $good -Bad "the parameters file $(Get-ChapterTwoParametersPath) does not hold the answers")
    }
    $now = "$((Get-AzContext -ErrorAction SilentlyContinue).Subscription.Id)"
    return (New-StepCheck -Ok ($now -eq "$($a.Subscription.Id)") -Good $good -Bad 'this window does not work in the chosen subscription')
}
