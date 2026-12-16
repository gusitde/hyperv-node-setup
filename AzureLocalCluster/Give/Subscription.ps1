# Step 21.4 for real: the subscription. The administrator makes ready, once, what the person who does the work shall
# need no right on the whole subscription for: the resource providers that are not registered are registered, and the
# resource group of the new cluster is made when it is not there. The step reads first what is there, names exactly
# what it will do, asks once, does it, notes each thing in the record at once, and reads it back. With nothing to do
# it asks nothing and changes nothing.

# The step, from its texts in the data file. Its question and its command are set when it is prepared: they name
# what is really to do, not the examples of the data file. Until then the question is a short one for the list of
# the steps, which is shown before anything is read.
function New-ChapterTwoRealStep21x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'azure'; Ask = 'Register providers and make the resource group?'
        Command = 'Register-AzResourceProvider; New-AzResourceGroup'; Data = @{ Reads = "$($Data.Reads)"; Plan = $null }; Again = $true }
    $step.Ready = { param($c, $s) Set-GiveSubscriptionPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-GiveSubscriptionStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveSubscriptionStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# What is to do now: @{ Providers (the ones that are not registered); Group ($true when the group is to be made) }.
# Throws when the group cannot be read, lies in another region, or was there when step 20.2 was answered and is gone:
# then nothing is made, and step 20.2 chooses the group again.
function Get-GiveSubscriptionPlan {
    param($Azure)
    $all = @(Get-AzResourceProvider -ListAvailable -ErrorAction Stop)
    $ready = @($all | Where-Object { "$($_.RegistrationState)" -eq 'Registered' } | ForEach-Object { "$($_.ProviderNamespace)" })
    $group = Get-SubscriptionLineGroup -Azure $Azure
    if ("$($group.Line.Result)" -eq 'NOT CHECKED') { throw "the resource group could not be read ($($group.Line.Found))" }
    if ("$($group.Line.Result)" -ne 'OK') { throw "$($group.Line.Found): step 20.2 chooses the group again" }
    return @{ Providers = @($script:ChapterTwoProviders | Where-Object { $ready -notcontains $_ }); Group = (-not $group.There) }
}

# What is there now, as one sentence for the head of the step.
function Get-GiveSubscriptionNow {
    param($Azure, $Plan)
    $now = 'Now: every provider is registered.'
    if ($Plan.Providers.Count -gt 0) { $now = "Now: not registered: $($Plan.Providers -join ', ')." }
    if ($Plan.Group) { return "$now The resource group $($Azure.resourceGroup) is not there." }
    return "$now The resource group $($Azure.resourceGroup) is there."
}

# Prepares the step from what is there now, before its head is shown: the question and the command name exactly what
# will be done. With nothing to do the step changes nothing and asks nothing. Returns why it is left out, or ''.
function Set-GiveSubscriptionPlan {
    param($Ctx, $Step)
    if (-not $Ctx.Give) { return 'step 21.1 did not run this time: it signs in to Azure and reads the two accounts' }
    $azure = $Ctx.Give.Azure
    $plan = Get-GiveSubscriptionPlan -Azure $azure
    $Step.Data.Plan = $plan
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text (Get-GiveSubscriptionNow -Azure $azure -Plan $plan) -Width 88)
    $do = @(); $commands = @()
    if ($plan.Providers.Count -gt 0) { $do += "register $($plan.Providers.Count) resource provider(s)"; $commands += 'Register-AzResourceProvider <each>' }
    if ($plan.Group) { $do += "make the resource group $($azure.resourceGroup) in $($azure.regionText)" }
    if ($plan.Group) { $commands += "New-AzResourceGroup -Name $($azure.resourceGroup) -Location $($azure.region)" }
    if ($do.Count -eq 0) { $Step.Changes = ''; $Step.Marks = @(); $Step.Command = '(nothing to do)'; return '' }
    $text = $do -join ' and '
    $Step.Ask = $text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1) + '?'
    $Step.Command = $commands -join '; '
    if ($Step.Command.Length -gt 89) { $Step.Command = $Step.Command.Replace(" -Name $($azure.resourceGroup) ", ' -Name <the group> ') }
    return ''
}

# Registers one provider and notes it in the record at once.
function Add-GiveProvider {
    param($Give, [string]$Name)
    $azure = $Give.Azure
    $null = Register-AzResourceProvider -ProviderNamespace $Name -ErrorAction Stop
    $where = "subscription $($azure.subscriptionName) ($($azure.subscriptionId))"
    Add-ChapterTwoGiven -What 'provider' -Name $Name -Where $where -By "$($Give.Administrator.AzureAccount)"
    Write-Line 'OK' "registered: $Name"
}

# Makes the resource group and notes it in the record at once.
function Add-GiveGroup {
    param($Give)
    $azure = $Give.Azure
    $made = New-AzResourceGroup -Name "$($azure.resourceGroup)" -Location "$($azure.region)" -Force -ErrorAction Stop
    $where = "subscription $($azure.subscriptionName) ($($azure.subscriptionId))"
    $note = @{ What = 'resource group'; Name = "$($azure.resourceGroup)"; Where = $where; Id = "$($made.ResourceId)" }
    Add-ChapterTwoGiven @note -By "$($Give.Administrator.AzureAccount)"
    Write-Line 'OK' "made: the resource group $($azure.resourceGroup) in $($azure.regionText)"
}

# The work of the step. What is there is read once more right before the work, so that a second try does only what
# is still to do: a provider that is registered by now is left, and so is a group that is there by now. Never more
# is done than the question named.
function Invoke-GiveSubscriptionStep {
    param($Ctx, $Step)
    $plan = $Step.Data.Plan
    if ($plan.Providers.Count -eq 0 -and -not $plan.Group) { return }
    Assert-ChapterTwoGivenWritable
    $now = Get-GiveSubscriptionPlan -Azure $Ctx.Give.Azure
    foreach ($name in @($plan.Providers | Where-Object { $now.Providers -contains $_ })) { Add-GiveProvider -Give $Ctx.Give -Name "$name" }
    if ($plan.Group -and $now.Group) { Add-GiveGroup -Give $Ctx.Give }
}

# True when the resource group reads as there, in its region. Azure's list can be a moment behind a group that was
# just made: it is read again, up to four times.
function Wait-GiveGroup {
    param($Azure)
    foreach ($try in 1..4) {
        $group = Get-SubscriptionLineGroup -Azure $Azure
        if ($group.There -and "$($group.Line.Result)" -eq 'OK') { return $true }
        if ($try -lt 4) { Start-Sleep -Seconds 5 }
    }
    return $false
}

# Reads the step back: the group is there in the region. A provider that Azure is still registering is said, and the
# row then reads GAPS: step 20.3 reads the providers again.
function Test-GiveSubscriptionStep {
    param($Ctx, $Step)
    $azure = $Ctx.Give.Azure
    $plan = $Step.Data.Plan
    if ($plan.Providers.Count -eq 0 -and -not $plan.Group) {
        return (New-StepCheck -Ok $true -Good 'nothing to do: every provider is registered, and the resource group is there')
    }
    $name = "$($azure.resourceGroup)"
    if (-not (Wait-GiveGroup -Azure $azure)) { return (New-StepCheck -Ok $false -Bad "the resource group $name is not there after the step") }
    $did = "the resource group $name is there, in $($azure.regionText)"
    $still = @()
    if ($plan.Providers.Count -gt 0) { $still = @((Get-GiveSubscriptionPlan -Azure $azure).Providers) }
    if ($still.Count -eq 0) { return (New-StepCheck -Ok $true -Good "$did; every provider is registered") }
    $wait = "Azure is still registering $($still.Count) provider(s): $($still -join ', '). Step 20.3 reads them again"
    return (New-StepCheck -Ok $true -Good "$did; $wait" -Gaps)
}
