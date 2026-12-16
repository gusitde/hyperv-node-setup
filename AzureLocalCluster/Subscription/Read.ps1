# What step 20.3 reads in the Azure subscription that step 20.2 chose: is it ready for a new Azure Local system? It only
# reads: nothing is made, registered or changed. Each read gives one line of the requirements (Requirements/Lines.ps1).
# The requirements are Microsoft's, from its deployment checklist and its page on the permissions of a deployment.

# The 13 resource providers that Microsoft names for an Azure Local deployment.
$script:ChapterTwoProviders = @('Microsoft.HybridCompute', 'Microsoft.GuestConfiguration', 'Microsoft.HybridConnectivity',
    'Microsoft.AzureStackHCI', 'Microsoft.Kubernetes', 'Microsoft.KubernetesConfiguration', 'Microsoft.ExtendedLocation',
    'Microsoft.ResourceConnector', 'Microsoft.HybridContainerService', 'Microsoft.Attestation', 'Microsoft.Storage',
    'Microsoft.Insights', 'Microsoft.KeyVault')

# The kinds of resource that a deployment makes, each with a version of its interface: Azure is asked whether a policy
# of the subscription would refuse one of them in the region.
$script:ChapterTwoResourceKinds = @(
    @{ Type = 'Microsoft.AzureStackHCI/clusters'; Version = '2024-04-01' }
    @{ Type = 'Microsoft.HybridCompute/machines'; Version = '2024-07-10' }
    @{ Type = 'Microsoft.HybridCompute/machines/extensions'; Version = '2024-07-10' }
    @{ Type = 'Microsoft.KeyVault/vaults'; Version = '2023-07-01' }
    @{ Type = 'Microsoft.Storage/storageAccounts'; Version = '2023-05-01' }
    @{ Type = 'Microsoft.ExtendedLocation/customLocations'; Version = '2021-08-15' }
    @{ Type = 'Microsoft.ResourceConnector/appliances'; Version = '2022-10-27' })

# A-1: the subscription is there, enabled, and in the tenant that was named. The subscriptions of the tenant are read
# as a list and this one is looked for in it: one that the account does not see any more is then MISSING, and only a
# read that fails is NOT CHECKED.
function Get-SubscriptionLineEnabled {
    param($Azure)
    $text = 'The subscription is enabled'
    try { $sub = @(Get-AzSubscription -TenantId "$($Azure.tenantId)" -ErrorAction Stop | Where-Object { "$($_.Id)" -eq "$($Azure.subscriptionId)" })[0] }
    catch { return (New-ChapterTwoLineUnread -Id 'A-1' -Text $text -Problem $_) }
    $do = 'The owner of the subscription enables it, or step 20.2 chooses another.'
    if (-not $sub) { return (New-ChapterTwoLine -Id 'A-1' -Text $text -Result 'MISSING' -Found 'the account does not see it any more' -Do $do) }
    if ("$($sub.State)" -ne 'Enabled') { return (New-ChapterTwoLine -Id 'A-1' -Text $text -Result 'MISSING' -Found "$($sub.Name) is $($sub.State)" -Do $do) }
    return (New-ChapterTwoLine -Id 'A-1' -Text $text -Result 'OK' -Found "$($sub.Name) is enabled, in the tenant that was named")
}

# A-2: the 13 resource providers are registered. $All: every provider of the subscription, as Azure lists them.
function Get-SubscriptionLineProviders {
    param([object[]]$All)
    $need = @($script:ChapterTwoProviders)
    $text = "The $($need.Count) resource providers are registered"
    $ready = @($All | Where-Object { $need -contains "$($_.ProviderNamespace)" -and "$($_.RegistrationState)" -eq 'Registered' } |
            ForEach-Object { "$($_.ProviderNamespace)" })
    $not = @($need | Where-Object { $ready -notcontains $_ })
    if ($not.Count -eq 0) { return (New-ChapterTwoLine -Id 'A-2' -Text $text -Result 'OK' -Found "$($need.Count) of $($need.Count) are registered") }
    $do = 'Entry 21 registers them: an owner or a contributor of the subscription does that once.'
    return (New-ChapterTwoLine -Id 'A-2' -Text $text -Result 'MISSING' -Found "$($not.Count) of $($need.Count) are not registered: $($not -join ', ')" -Do $do)
}

# A-3: the region takes Azure Local. Read from the provider's own list of places, not from a list kept in the wizard.
function Get-SubscriptionLineRegion {
    param([object[]]$All, $Azure)
    $text = "$($Azure.regionText) takes Azure Local"
    $provider = @($All | Where-Object { "$($_.ProviderNamespace)" -eq 'Microsoft.AzureStackHCI' })[0]
    $kind = @($provider.ResourceTypes | Where-Object { "$($_.ResourceTypeName)" -eq 'clusters' })[0]
    if (-not $kind) {
        return (New-ChapterTwoLine -Id 'A-3' -Text $text -Result 'NOT CHECKED' -Found 'Azure listed no places for Azure Local' -Do 'Read it again.')
    }
    $places = @($kind.Locations | ForEach-Object { "$_" })
    $same = { param($name) ("$name" -replace '\s', '').ToLowerInvariant() }
    if (@($places | Where-Object { (& $same $_) -eq (& $same $Azure.regionText) }).Count -gt 0) {
        return (New-ChapterTwoLine -Id 'A-3' -Text $text -Result 'OK' -Found "it is one of the $($places.Count) places that Azure lists for Azure Local")
    }
    $do = 'Step 20.2 chooses the region: this version of the wizard works in the regions it names.'
    return (New-ChapterTwoLine -Id 'A-3' -Text $text -Result 'MISSING' -Found "Azure lists $($places.Count) places for Azure Local, and not this one" -Do $do)
}

# A-4: the resource group is there in the region, or its name is free. Returns @{ Line; There }. The groups are read as
# a list and the name is looked for in it: a read that fails is then never taken for "the name is free".
function Get-SubscriptionLineGroup {
    param($Azure)
    $name = "$($Azure.resourceGroup)"
    $text = 'The resource group is there, or its name is free'
    try { $group = @(Get-AzResourceGroup -ErrorAction Stop | Where-Object { "$($_.ResourceGroupName)" -eq $name })[0] }
    catch { return @{ Line = (New-ChapterTwoLineUnread -Id 'A-4' -Text $text -Problem $_); There = $false } }
    $again = 'Step 20.2 chooses the group again.'
    if (-not $group -and $Azure.resourceGroupIsNew) {
        return @{ Line = (New-ChapterTwoLine -Id 'A-4' -Text $text -Result 'OK' -Found "the name $name is free: entry 21 makes the group"); There = $false }
    }
    if (-not $group) {
        return @{ Line = (New-ChapterTwoLine -Id 'A-4' -Text $text -Result 'MISSING' -Found "$name is not there any more" -Do $again); There = $false }
    }
    if ("$($group.Location)" -ne "$($Azure.region)") {
        $line = New-ChapterTwoLine -Id 'A-4' -Text $text -Result 'MISSING' -Found "$name lies in $($group.Location), not in $($Azure.regionText)" -Do $again
        return @{ Line = $line; There = $true }
    }
    return @{ Line = (New-ChapterTwoLine -Id 'A-4' -Text $text -Result 'OK' -Found "$name is there, in $($Azure.regionText)"); There = $true }
}

# The policies of the subscription that would refuse one kind of resource in the region, each as the name of its
# assignment, with the reason when Azure gives one. Azure itself answers: the wizard judges no policy. A policy that
# refuses unless something is set (a tag that must be there) refuses too: the deployment makes resources of its own,
# and nobody can set a tag on those. $Group: the resource group when it is there, else ''. Throws when Azure does not
# answer the question.
function Get-SubscriptionRefusals {
    param($Azure, $Kind, [string]$Group)
    $scope = "/subscriptions/$($Azure.subscriptionId)"
    if ($Group) { $scope += "/resourceGroups/$Group" }
    $ask = @{ resourceDetails = @{ apiVersion = "$($Kind.Version)"; resourceContent = @{ type = "$($Kind.Type)"; location = "$($Azure.region)" } }
        pendingFields = @(@{ field = 'location'; values = @("$($Azure.region)") }) }
    $path = "$scope/providers/Microsoft.PolicyInsights/checkPolicyRestrictions?api-version=2024-10-01"
    $answer = Invoke-AzRestMethod -Method POST -Path $path -Payload ($ask | ConvertTo-Json -Depth 6 -Compress) -ErrorAction Stop
    if ([int]$answer.StatusCode -ne 200) { throw "Azure answered $($answer.StatusCode) to the question about its policies" }
    $read = "$($answer.Content)" | ConvertFrom-Json
    $short = { param($id) ("$id" -split '/')[-1] }
    $refusing = @($read.contentEvaluationResult.policyEvaluations | Where-Object { "$($_.effectDetails.policyEffect)" -eq 'Deny' } |
            ForEach-Object { & $short $_.policyInfo.policyAssignmentId })
    $refusing += @($read.fieldRestrictions | ForEach-Object { $_.restrictions } | Where-Object { "$($_.policyEffect)" -eq 'Deny' } |
            ForEach-Object { "$(& $short $_.policy.policyAssignmentId): $($_.reason)".TrimEnd(' ', ':') })
    return @($refusing | Where-Object { $_ } | Sort-Object -Unique)
}

# A-5: no policy refuses the kinds of resource of a deployment in the region.
function Get-SubscriptionLinePolicies {
    param($Azure, [string]$Group)
    $kinds = @($script:ChapterTwoResourceKinds)
    $text = 'No policy refuses the resources of a deployment'
    $refused = @()
    try {
        foreach ($kind in $kinds) {
            $by = @(Get-SubscriptionRefusals -Azure $Azure -Kind $kind -Group $Group)
            if ($by.Count -gt 0) { $refused += "$($kind.Type) (by the assignment $($by -join ', '))" }
        }
    }
    catch { return (New-ChapterTwoLineUnread -Id 'A-5' -Text $text -Problem $_) }
    if ($refused.Count -eq 0) {
        $none = "Azure refuses none of the $($kinds.Count) kinds of resource in $($Azure.regionText)"
        return (New-ChapterTwoLine -Id 'A-5' -Text $text -Result 'OK' -Found $none)
    }
    $do = 'The owner of the policy takes the resource group out of it, or changes it: Microsoft asks that no policy blocks these.'
    return (New-ChapterTwoLine -Id 'A-5' -Text $text -Result 'MISSING' -Found "a policy refuses: $($refused -join '; ')" -Do $do)
}

# A-6: no lock refuses new resources: none that makes the subscription, or the resource group when it is there, read
# only. A lock that refuses deletes only is named and does not stop a deployment.
function Get-SubscriptionLineLocks {
    param([string]$Group)
    $text = 'No lock refuses new resources'
    try {
        $locks = @(Get-AzResourceLock -AtScope -ErrorAction Stop)
        if ($Group) { $locks += @(Get-AzResourceLock -ResourceGroupName $Group -AtScope -ErrorAction Stop) }
    }
    catch { return (New-ChapterTwoLineUnread -Id 'A-6' -Text $text -Problem $_) }
    $stop = @($locks | Where-Object { "$($_.Properties.level)" -eq 'ReadOnly' } | ForEach-Object { "$($_.Name)" })
    if ($stop.Count -gt 0) {
        $do = 'The owner of the subscription takes the lock off for the time of the deployment.'
        return (New-ChapterTwoLine -Id 'A-6' -Text $text -Result 'MISSING' -Found "a read-only lock is set: $($stop -join ', ')" -Do $do)
    }
    $found = 'no lock on the subscription'
    if ($Group) { $found = 'no lock on the subscription or on the resource group' }
    $names = @($locks | ForEach-Object { "$($_.Name)" }) -join ', '
    if ($locks.Count -gt 0) { $found = "$($locks.Count) lock(s) that refuse deletes only ($names): new resources are taken" }
    return (New-ChapterTwoLine -Id 'A-6' -Text $text -Result 'OK' -Found $found)
}

# Every line of step 20.3, in its order. $Azure: the section of the parameters file that step 20.2 wrote.
function Get-SubscriptionLines {
    param($Azure)
    $lines = @(Get-SubscriptionLineEnabled -Azure $Azure)
    try {
        $all = @(Get-AzResourceProvider -ListAvailable -ErrorAction Stop)
        $lines += Get-SubscriptionLineProviders -All $all
        $lines += Get-SubscriptionLineRegion -All $all -Azure $Azure
    }
    catch {
        $lines += New-ChapterTwoLineUnread -Id 'A-2' -Text "The $(@($script:ChapterTwoProviders).Count) resource providers are registered" -Problem $_
        $lines += New-ChapterTwoLineUnread -Id 'A-3' -Text "$($Azure.regionText) takes Azure Local" -Problem $_
    }
    $group = Get-SubscriptionLineGroup -Azure $Azure
    $lines += $group.Line
    $name = ''
    if ($group.There) { $name = "$($Azure.resourceGroup)" }
    $lines += Get-SubscriptionLinePolicies -Azure $Azure -Group $name
    $lines += Get-SubscriptionLineLocks -Group $name
    return $lines
}
