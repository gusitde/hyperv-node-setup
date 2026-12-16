# The stand-in for step 20.3 of chapter 2 (the Azure subscription): what Azure answers about the subscription that step
# 20.2 chose. It adds to the stand-in of step 20.2 (Extra.Who.ps1): the resource providers and their state, the places
# that take Azure Local, the locks, and the policies that refuse a kind of resource. Fictional names only. ASCII only.

# Sets a subscription that is ready: every provider registered, East US among the places, no lock, no refusing policy.
function global:Set-HVSubscription {
    $global:HVWho.Providers = @{}
    foreach ($name in @($script:ChapterTwoProviders)) { $global:HVWho.Providers[$name] = 'Registered' }
    $global:HVWho.Places = @('East US', 'West Europe')
    $global:HVWho.Locks = @()
    $global:HVWho.Refusals = @{}
    $global:HVWho.Demands = @{}
    $global:HVWho.GroupsUnread = $false
    $global:HVWho.PolicyStatus = 200
    $global:HVWho.Asked = [System.Collections.Generic.List[string]]::new()
}

# The mocks of the step: the providers (each with the places of its kind "clusters"), the locks of the subscription or
# of one resource group, and the question to Azure about its policies for one kind of resource: a policy that refuses
# it (Refusals), or one that refuses it unless a tag is set (Demands). A read (GET) is answered by the stand-in of the
# roles (Extra.Rights.ps1).
function global:Install-HVSubscriptionMocks {
    Mock Get-AzResourceProvider {
        $global:HVWho.Asked.Add('providers')
        $kinds = @([pscustomobject]@{ ResourceTypeName = 'clusters'; Locations = @($global:HVWho.Places) })
        $one = { param($name) [pscustomobject]@{ ProviderNamespace = $name; RegistrationState = $global:HVWho.Providers[$name]; ResourceTypes = $kinds } }
        return @($global:HVWho.Providers.Keys | Sort-Object | ForEach-Object { & $one $_ })
    }
    Mock Get-AzResourceLock {
        $global:HVWho.Asked.Add("locks $ResourceGroupName".Trim())
        $one = { param($lock) [pscustomobject]@{ Name = $lock.Name; Properties = [pscustomobject]@{ level = $lock.Level } } }
        return @($global:HVWho.Locks | Where-Object { "$($_.Group)" -eq "$ResourceGroupName" } | ForEach-Object { & $one $_ })
    }
    Mock Invoke-AzRestMethod {
        if ("$Method" -eq 'GET') { return (Get-HVAzureRead -Path $Path) }
        $global:HVWho.Asked.Add("policies $Path")
        $kind = "$(("$Payload" | ConvertFrom-Json).resourceDetails.resourceContent.type)"
        $found = @()
        $by = @{ policyAssignmentId = "$($global:HVWho.Refusals[$kind])" }
        if ($global:HVWho.Refusals.ContainsKey($kind)) { $found = @(@{ effectDetails = @{ policyEffect = 'Deny' }; policyInfo = $by }) }
        $fields = @()
        $from = @{ policyAssignmentId = "$($global:HVWho.Demands[$kind])" }
        $ask = @{ policyEffect = 'Deny'; result = 'Required'; reason = 'tags.owner is required'; policy = $from }
        if ($global:HVWho.Demands.ContainsKey($kind)) { $fields = @(@{ field = 'tags.owner'; restrictions = @($ask) }) }
        $content = @{ contentEvaluationResult = @{ policyEvaluations = $found }; fieldRestrictions = $fields } | ConvertTo-Json -Depth 8 -Compress
        return [pscustomobject]@{ StatusCode = $global:HVWho.PolicyStatus; Content = $content }
    }
}

# Steps 20.2 and 20.3 as the entry builds them, run one after the other with the typed answers: @{ Exit; Rows }.
# The row of step 20.3 is the second one.
function global:Invoke-HVSubscriptionRun {
    param([string[]]$Answers)
    Set-HVAnswers $Answers
    $data = @((Get-ChapterTwoEntry -Key 20).Steps)
    return (Invoke-ChapterTwoSteps -Steps @((New-ChapterTwoFlowStep -Data $data[1]), (New-ChapterTwoFlowStep -Data $data[2])))
}
