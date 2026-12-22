# Task 9.2, the names in Azure: the vault for the secrets, and the storage account of the witness. Those that lie in
# the resource group of the new cluster already are listed, each "(there already)", and a new one is typed. A typed
# name is asked of Azure at once, as task 9.3 asks it (checkNameAvailability): a name that somebody else holds, or that
# a deleted vault still holds, is said and asked again. Without the sign-in of this window to the subscription of the
# new cluster, or when Azure does not answer, the name is taken and a line says that task 9.3 asks Azure. Nothing is
# made in Azure here.

# The two kinds: the key of their answer, their place in Azure, and how a sentence calls them.
$script:ParametersAzureKinds = @{
    vault = @{ Key = 'cluster.vault'; Rule = 'vault'; Provider = 'Microsoft.KeyVault/vaults'; Api = '2023-07-01'; What = 'vault'
        Text = 'The name of the vault for the secrets, like azl-clu01-kv' }
    storage = @{ Key = 'cluster.witness'; Rule = 'witness'; Provider = 'Microsoft.Storage/storageAccounts'; Api = '2023-05-01'; What = 'storage account'
        Text = 'The name of the storage account for the witness, like azlclu01witness' } }

# True when this window is signed in to Azure in the subscription of the new cluster (task 7.2).
function Test-ParametersAzureWindow {
    param($Bag)
    return [bool](Test-ChapterTwoAzureWindow -Subscription "$($Bag.File.azure.subscriptionId)")
}

# The names of the vaults (or storage accounts) in the resource group of the new cluster. None when this window is not
# signed in, or the group is not made yet; when Azure does not answer, an INFO line says so and the name is typed. A
# vault that gives its rights by access policies is not offered, and an INFO line names it: step 15 gives the servers
# a role on the vault, and a role holds only in a vault that gives its rights by roles.
function Get-ParametersAzureThere {
    param($Bag, [string]$Kind)
    $azure = $Bag.File.azure
    $k = $script:ParametersAzureKinds[$Kind]
    if (-not (Test-ParametersAzureWindow -Bag $Bag)) { return @() }
    $path = "/subscriptions/$($azure.subscriptionId)/resourceGroups/$($azure.resourceGroup)/providers/$($k.Provider)?api-version=$($k.Api)"
    try { $all = @((Get-ChapterTwoAzureJson -Path $path).value | Where-Object { $_ -and "$($_.name)" }) }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        if ($why -notmatch 'answered 404') { Write-Line 'INFO' "The $($k.What)s of $($azure.resourceGroup) could not be read ($why): a name is typed." }
        return @()
    }
    $policies = @()
    if ($Kind -eq 'vault') { $policies = @($all | Where-Object { -not [bool]$_.properties.enableRbacAuthorization } | ForEach-Object { "$($_.name)" }) }
    $not = "Not offered, as they give their rights by access policies, not by roles: $($policies -join ', ')."
    if ($policies.Count -gt 0) { Write-ChapterTwoWrapped -Status 'INFO' -Text $not }
    return @($all | ForEach-Object { "$($_.name)" } | Where-Object { $policies -notcontains $_ } | Sort-Object)
}

# What Azure says of a typed name, at once, as a doubt: '' when it is free, or is a vault (storage account) of the
# resource group of the new cluster already (each said in an OK line); the reason when somebody else holds it.
function Get-ParametersAzureDoubt {
    param($Bag, [string]$Key, [string]$Value)
    $kind = @(@($script:ParametersAzureKinds.Keys) | Where-Object { $script:ParametersAzureKinds[$_].Key -eq $Key })[0]
    if (-not $kind) { return '' }
    $azure = $Bag.File.azure
    $what = $script:ParametersAzureKinds[$kind].What
    $later = 'task 9.3 asks it'
    if (-not (Test-ParametersAzureWindow -Bag $Bag)) { Write-Line 'INFO' "Azure was not asked about $Value (not signed in here); $later."; return '' }
    try { $state = Get-ChapterTwoAzureNameState -Subscription "$($azure.subscriptionId)" -Group "$($azure.resourceGroup)" -Kind $kind -Name $Value }
    catch { Write-Line 'INFO' "Azure did not answer about $Value ($((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim())); $later."; return '' }
    if ($state -eq 'unasked') { Write-Line 'INFO' "Your account may not ask Azure whether $Value is free; task 9.3 says what to do."; return '' }
    if ($state -eq 'taken') { return "Azure has the name $Value taken, by another $what or by a deleted one that still holds it: choose another" }
    $said = "Azure has the name $Value free"
    $there = "the $what $Value is there already, in the resource group of the new cluster; task 9.3 reads whether it can be used"
    if ($state -eq 'ours') { $said = $there }
    if ($state -eq 'ours' -and $kind -eq 'vault') { $doubt = Get-ParametersVaultDoubt -Azure $azure -Name $Value; if ($doubt) { return $doubt } }
    Write-ChapterTwoWrapped -Status 'OK' -Text "Azure: $said."
    return ''
}

# Why a vault that is there already in the resource group cannot be the vault of the new cluster, or '': it gives its
# rights by access policies. When Azure does not answer, an INFO line says that task 9.3 asks again.
function Get-ParametersVaultDoubt {
    param($Azure, [string]$Name)
    try { $rbac = Test-ChapterTwoVaultRbac -Subscription "$($Azure.subscriptionId)" -Group "$($Azure.resourceGroup)" -Name $Name }
    catch { Write-Line 'INFO' "Azure did not answer about the rights of $Name; task 9.3 asks it."; return '' }
    if ($rbac) { return '' }
    return "the vault $Name gives its rights by access policies, not by roles as step 15 needs: choose another, or a new name"
}

# The vault (or storage account) of the new cluster: one that lies in its resource group already, or a new name,
# typed and asked of Azure at once.
function Read-ParametersAzureName {
    param($Bag, [string]$Kind, [string]$Proposal)
    $k = $script:ParametersAzureKinds[$Kind]
    $there = @(Get-ParametersAzureThere -Bag $Bag -Kind $Kind)
    $chosen = ''
    if ($there.Count -gt 0) {
        $ask = @{ Question = "The $($k.What) of the new cluster"; Names = $there; Earlier = (Get-ParametersProposal -Bag $Bag -Key $k.Key)
            New = "A new $($k.What): its name is typed" }
        $chosen = Read-ParametersThere @ask
    }
    if ($chosen) {
        $Bag.Now[$k.Key] = $chosen
        $said = "Taken: the $($k.What) $chosen, there already in the resource group. Task 9.3 reads whether it can be used."
        Write-ChapterTwoWrapped -Status 'OK' -Text $said
        return
    }
    Read-ParametersOne -Bag $Bag -Key $k.Key -Text $k.Text -Rule $k.Rule -Fallback $Proposal
}
