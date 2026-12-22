# Task 15.3 for real: Azure validates the plan. The task shows the plan in words, and after its question it reads
# the ports of the new system and asks which of them the cluster uses, reads that everything a deployment needs
# is there (Form/Ready.ps1): each server registered in the resource group, its roles, the secrets, the witness of two
# servers, six free addresses. Then, in the order of Microsoft's create-cluster template, it adds each server (its
# device record), waits until Azure has installed its four extensions there (minutes: Azure refuses a plan before), has
# Azure bring them to one version where the servers differ (Form/Alike.ps1), makes the empty record of the cluster, and
# sends the deployment settings in validate mode. Azure then runs its own
# validation on the servers: the task writes a line at every look, shows each part as Azure reports it, and what
# Azure refuses in Azure's own words. On the way Azure joins the servers to the domain, restarts them and runs its
# tests once more (measured 22 December 2026: about 40 minutes for two servers, 18 for a second one). It makes no
# cluster, no pool and no switch. What it refuses, the deployment would refuse hours later.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep15x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'azure'; Ask = 'Let Azure validate the plan?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Place = $null; End = $null; Kept = ''; Failed = 0 }; Again = $true }
    $step.Ready = { param($c, $s) Set-FormValidatePlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-FormValidateStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FormValidateStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or ''. This version forms a cluster from one server or from two; two exchange
# their storage traffic through switches.
function Get-FormValidateLeftOut {
    param($Place, $Plan)
    $leftOut = Get-FormBasicsLeftOut -Place $Place -Need 'Az.Accounts', 'Az.Resources'
    if ($leftOut) { return $leftOut }
    $count = @($Place.Servers).Count
    $many = "this version forms a cluster from one server or from two, and the parameters start it with $($Plan.Start)"
    if ([int]$Plan.Start -gt 2) { return "$($many): task 9.2 sets that; more join in step 16" }
    if ($count -lt [int]$Plan.Start) { return "the parameters start the cluster with $($Plan.Start) servers and name $($count): task 9.2 asks it" }
    $gaps = @(Get-FormPlanGaps -Plan $Plan)
    if ($gaps.Count -gt 0) { return "the parameters file does not hold $($gaps -join ', ') yet: task 9.2 asks it" }
    if ($count -eq 1) { return '' }
    if (-not "$($Place.Witness)") { return 'a cluster that starts with two servers needs a witness, and task 9.2 has not named its storage account yet' }
    if (-not $Plan.Switches) { return 'this version forms a cluster from two servers with storage through switches, and the parameters have a direct cable' }
    return ''
}

# Prepares the task before its head is shown. Returns why it is left out, or ''. A window that is signed in to
# Azure reads what Azure holds: a plan that is taken for the deployment already is not validated again, and a
# plan that passed asks whether it is validated once more (a no then lets the next task go on).
function Set-FormValidatePlan {
    param($Ctx, $Step)
    Assert-FormUnitAnswers
    $place = Get-FormPlace
    $plan = Get-FormDeployPlan
    $leftOut = Get-FormValidateLeftOut -Place $place -Plan $plan
    if ($leftOut) { return $leftOut }
    $Step.Data.Place = $place
    $Step.Ask = "Let Azure validate the plan for $($place.Cluster)?"
    $servers = @($place.Servers | ForEach-Object { "$($_.name)" }) -join ', '
    $Step.Command = "the device record of $servers, the record of $($place.Cluster), its settings in validate mode"
    if ($Step.Command.Length -gt 89) { $Step.Command = 'the device record of each server, the cluster record, its settings in validate mode' }
    $Step.What = @($Step.What) + @(Get-FormPlanLines -Place $place -Plan $plan)
    if (-not (Test-ChapterTwoAzureWindow -Subscription "$($place.Subscription)")) { return '' }
    $now = Get-FormSettings -Place $place
    if ($now.Mode -eq 'Deploy') { return "Azure took the plan of $($place.Cluster) for the deployment already (it says $($now.State)): task 15.4 goes on" }
    if ($now.Mode -ne 'Validate' -or $now.State -ne 'Succeeded') { return '' }
    $Step.Ask = "Azure validated a plan for $($place.Cluster) already. Validate again (20 to 45 minutes)?"
    $Step.OnNo = 'skip'
    return ''
}

# Everything before the watch, in its order: the ports, what must be there, the device record of the server, the
# wait for its four extensions and for one version of each on every server, the record of the cluster, and the settings
# sent in validate mode. $Was: the settings as the task read them. Returns the operation that Azure names for the request.
function Send-FormValidation {
    param($Ctx, $Place, $Was, [string]$By)
    $plan = Get-FormDeployPlan
    $plan.Ports = Read-FormPortsPlan -Ctx $Ctx -Place $Place -Plan $plan
    $ready = Assert-FormReady -Place $Place -Plan $plan
    $plan.VaultUri = "$($ready.VaultUri)"
    Initialize-FormDevices -Place $Place -By $By
    Wait-FormExtensions -Place $Place
    Sync-FormExtensions -Place $Place -Was $Was
    Initialize-FormCluster -Place $Place -By $By
    $body = New-FormSettingsBody -Place $Place -Plan $plan -Machines @($ready.Machines) -Mode 'Validate'
    Clear-FormPortsTag -Ctx $Ctx -Place $Place -Was $Was -Names @($plan.Ports.Storage)
    $operation = Send-FormSettings -Place $Place -Was $Was -Body $body -Mode 'Validate'
    Write-Line 'OK' "Azure took the plan of $($Place.Cluster) and validates it: 20 to 45 minutes, each server restarts once."
    return $operation
}

# The work of the task: the sign-in, then the plan is sent, or a validation that runs already is watched. A plan
# that Azure holds for the deployment is left as it is. What failed is shown in Azure's own words.
function Invoke-FormValidateStep {
    param($Ctx, $Step)
    $place = $Step.Data.Place
    $by = Open-FormAzure -Place $place
    Assert-ChapterTwoGivenWritable
    Assert-ChapterTwoParametersWritable
    $now = Get-FormSettings -Place $place
    if ($now.Mode -eq 'Deploy') { $Step.Data.Kept = "$($now.State)"; return }
    $operation = ''
    $runs = ($now.There -and -not (Test-FormEndState -State $now.State))
    if ($runs) { Write-Line 'INFO' "A validation of $($place.Cluster) runs in Azure already (it says $($now.State)): nothing is sent, the task watches it." }
    else { $operation = Send-FormValidation -Ctx $Ctx -Place $place -Was $now -By $by }
    $Step.Data.End = Wait-FormRun -Place $place -Mode 'Validate' -Operation $operation -Minutes ([int]$script:FormWatch.Validate) -Found $runs
    if ($Step.Data.End.Ended -and $Step.Data.End.State -ne 'Succeeded') { $Step.Data.Failed = Write-FormFailed -Now $Step.Data.End }
}

# Reads the task back from Azure: the settings stand in validate mode and Azure reports the validation as
# Succeeded. A validation that has not ended is not taken for one that passed.
function Test-FormValidateStep {
    param($Ctx, $Step)
    $place = $Step.Data.Place
    if ($Step.Data.Kept) { return (New-StepCheck -Ok $true -Good "Azure holds the plan for the deployment already ($($Step.Data.Kept)): nothing to validate") }
    $end = $Step.Data.End
    $late = "Azure's validation has not ended after $($end.Minutes) minutes here (it says $($end.State)): choose this step again, the task goes on watching"
    if (-not $end.Ended) { return (New-StepCheck -Ok $false -Bad $late) }
    $now = Get-FormSettingsEnded -Place $place -Mode 'Validate'
    $state = "$($now.State)"
    if ($end.State -ne 'Succeeded') { $state = "$($end.State)" }
    $bad = "Azure's validation ended as $($state): $($Step.Data.Failed) part(s) failed, Azure's own words are above. Mend the cause and choose this step again"
    if ($state -ne 'Succeeded' -or $now.Mode -ne 'Validate') { return (New-StepCheck -Ok $false -Bad $bad) }
    $parts = @(Get-FormParts -Status $now.Validation | Where-Object { $_.Level -eq 1 }).Count
    return (New-StepCheck -Ok $true -Good "Azure's validation of $($place.Cluster): Succeeded, $parts part(s) reported")
}
