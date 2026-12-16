# Step 20.2 for real: who and where. It signs in to Azure, asks who does the work and where the new cluster will live,
# offering a list wherever one can be read, and writes the answers into the parameters file. It changes no server, no
# directory and no cloud: it writes one file next to the script.

# The step, from its texts in the data file. Its question marks are its own questions: it asks no yes before them.
function New-ChapterTwoRealStep20x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Answers = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-WhoStepLeftOut -Step $s }
    $step.Action = { param($c, $s) Invoke-WhoStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-WhoStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the step is left out this time, or '': a tool for it is missing, or this session cannot ask.
function Get-WhoStepLeftOut {
    param($Step)
    $null = $Step
    $need = @('Az.Accounts', 'Az.Resources', 'RSAT-AD-PowerShell')
    $missing = @(Get-ChapterTwoToolState | Where-Object { $need -contains $_.Tool.Name -and $_.State -ne 'there' } | ForEach-Object { $_.Tool.Name })
    if ($missing.Count -gt 0) { return "a tool for it is not on this server ($($missing -join ', ')): step 20.1 installs it" }
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this step are asked at the console of the server' }
    return ''
}

# The answers as the sections of the parameters file.
function ConvertTo-WhoSections {
    param($Answers)
    return [ordered]@{
        who = [ordered]@{ directoryAccount = "$($Answers.DirectoryAccount)"; azureAccount = "$($Answers.AzurePerson)"; signedInAs = "$($Answers.SignedIn)" }
        azure = [ordered]@{ tenantId = "$($Answers.Subscription.TenantId)"; subscriptionId = "$($Answers.Subscription.Id)"
            subscriptionName = "$($Answers.Subscription.Name)"; region = "$($Answers.Region.Name)"; regionText = "$($Answers.Region.Text)"
            resourceGroup = "$($Answers.Group.Name)"; resourceGroupIsNew = [bool]$Answers.Group.IsNew }
        directory = [ordered]@{ unitPlace = "$($Answers.UnitPlace)" }
    }
}

# The work of the step: the questions in their order, then the file. An answer that cannot be used throws: nothing is
# written then, and the step can be tried again in place.
function Invoke-WhoStep {
    param($Ctx, $Step)
    $null = $Ctx
    Assert-ChapterTwoParametersWritable
    $a = @{}
    $a.SignedIn = Read-WhoAzureAccount
    $a.Subscription = Read-WhoSubscription
    $a.Region = Read-WhoRegion
    $a.Group = Read-WhoGroup -Region $a.Region
    $a.DirectoryAccount = Read-WhoDirectoryAccount
    $a.AzurePerson = Read-WhoAzurePerson -SignedIn $a.SignedIn
    $a.UnitPlace = Read-WhoUnitPlace
    Save-ChapterTwoParameters -Sections (ConvertTo-WhoSections -Answers $a)
    $Step.Data.Answers = $a
}

# Reads the step back: the file holds the answers, and this window works in the chosen subscription.
function Test-WhoStep {
    param($Ctx, $Step)
    $null = $Ctx
    $a = $Step.Data.Answers
    $saved = Read-ChapterTwoParameters
    $kind = 'there already'
    if ($a.Group.IsNew) { $kind = 'new, not made yet' }
    $good = "Active Directory account $($a.DirectoryAccount); Azure account $($a.AzurePerson); subscription $($a.Subscription.Name); " +
        "group $($a.Group.Name) ($kind) in $($a.Region.Text); the unit will be made in $($a.UnitPlace)"
    $path = Get-ChapterTwoParametersPath
    if ("$($saved.azure.subscriptionId)" -ne "$($a.Subscription.Id)" -or "$($saved.directory.unitPlace)" -ne "$($a.UnitPlace)") {
        return (New-StepCheck -Ok $false -Good $good -Bad "the parameters file $path does not hold the answers")
    }
    $now = "$((Get-AzContext -ErrorAction SilentlyContinue).Subscription.Id)"
    return (New-StepCheck -Ok ($now -eq "$($a.Subscription.Id)") -Good $good -Bad 'this window does not work in the chosen subscription')
}
