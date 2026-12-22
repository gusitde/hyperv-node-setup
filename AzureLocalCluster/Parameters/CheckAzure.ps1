# The lines of task 9.3 about the names in Azure: the vault (P-8) and the storage account of the witness (P-9). A name is
# free, held by somebody else, or there already in the resource group of the new cluster. What is there already is read
# for what the cluster needs of it, and reads OK only when nothing stands in the way. The reads are in CheckRead.ps1:
# Azure is asked with the sign-in of this window, and nothing is changed.

# P-8 for a vault that is there already, in the resource group of the new cluster: it must give its rights by roles,
# as step 15 gives the servers a role on it (Get-ChapterTwoVaultFacts). A vault that is closed to the public network
# is NOT CHECKED, never OK: whether this server and the servers are let in cannot be read from here.
function Get-CheckVaultLine {
    param([string]$Id, $Azure, [string]$Name, [string]$Ours)
    try { $vault = Get-ChapterTwoVaultFacts -Subscription "$($Azure.subscriptionId)" -Group "$($Azure.resourceGroup)" -Name $Name }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $script:CheckTexts[$Id] -Problem $_) }
    $other = 'in task 9.2'
    if (-not $vault.Rbac) {
        $found = "$Ours, and it gives its rights by access policies: step 15 gives the servers a role on it"
        return (Get-CheckLine -Id $Id -Result 'MISSING' -Found $found -Do "Choose a vault that gives its rights by roles (Azure RBAC), or a new one, $other.")
    }
    if (-not $vault.Closed) { return (Get-CheckLine -Id $Id -Result 'OK' -Found "$Ours; it gives its rights by roles") }
    $found = "$Ours; it gives its rights by roles, and $($vault.Closed): whether step 15 and the servers reach it was not read"
    $do = "Let this server and the servers in (the networking of the vault), or choose another vault, or a new one, $other."
    return (Get-CheckLine -Id $Id -Result 'NOT CHECKED' -Found $found -Do $do)
}

# P-9 for a storage account that is there already, in the resource group of the new cluster: it must let in a call with
# its access key, which is how the witness of a cluster signs in (Get-ChapterTwoStorageFacts). One that is closed to the
# public network is NOT CHECKED, never OK: whether the servers are let in cannot be read from here.
function Get-CheckStorageLine {
    param([string]$Id, $Azure, [string]$Name, [string]$Ours)
    try { $account = Get-ChapterTwoStorageFacts -Subscription "$($Azure.subscriptionId)" -Group "$($Azure.resourceGroup)" -Name $Name }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $script:CheckTexts[$Id] -Problem $_) }
    $other = 'or choose another storage account, or a new name, in task 9.2.'
    if (-not $account.Keys) {
        $found = "$Ours, and it refuses a call with its access key: the witness of a cluster signs in with that key"
        return (Get-CheckLine -Id $Id -Result 'MISSING' -Found $found -Do "Allow the access key (the configuration of the storage account), $other")
    }
    if (-not $account.Closed) { return (Get-CheckLine -Id $Id -Result 'OK' -Found "$Ours; it takes its access key") }
    $found = "$Ours; it takes its access key, and $($account.Closed): whether the servers reach it was not read"
    $do = "Let the servers in (the networking of the storage account), $other"
    return (Get-CheckLine -Id $Id -Result 'NOT CHECKED' -Found $found -Do $do)
}

# One line about a name in Azure, from what Azure says of it (free, ours, taken, unasked). $What: 'vault' or 'storage
# account'.
function Get-CheckAzureLine {
    param([string]$Id, $File, [string]$Kind, [string]$What, [string]$Name)
    $signIn = 'Choose step 7 (task 7.2 signs in), then this step again.'
    $azure = $File.azure
    $noWindow = 'this window is not signed in to the subscription of the new cluster'
    $signedIn = Test-ChapterTwoAzureWindow -Subscription "$($azure.subscriptionId)"
    if (-not $signedIn) { return (Get-CheckLine -Id $Id -Result 'NOT CHECKED' -Found $noWindow -Do $signIn) }
    try { $state = Get-ChapterTwoAzureNameState -Subscription "$($azure.subscriptionId)" -Group "$($azure.resourceGroup)" -Kind $Kind -Name $Name }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $script:CheckTexts[$Id] -Problem $_) }
    if ($state -eq 'free') { return (Get-CheckLine -Id $Id -Result 'OK' -Found "Azure has the name $Name free") }
    $may = "your account may not ask Azure whether the name $Name is free: that is a question to the whole subscription"
    $know = "Azure refuses a name that is taken when the $What is made. An account that is a Reader of the subscription can ask it now."
    if ($state -eq 'unasked') { return (Get-CheckLine -Id $Id -Result 'NOT CHECKED' -Found $may -Do $know) }
    $ours = "the $What $Name is there already, in the resource group of the new cluster"
    if ($state -eq 'ours' -and $Kind -eq 'vault') { return (Get-CheckVaultLine -Id $Id -Azure $azure -Name $Name -Ours $ours) }
    if ($state -eq 'ours') { return (Get-CheckStorageLine -Id $Id -Azure $azure -Name $Name -Ours $ours) }
    $taken = "Azure has the name $Name taken: by another $What, or by a deleted one that still holds its name"
    return (Get-CheckLine -Id $Id -Result 'MISSING' -Found $taken -Do 'Choose another name in task 9.2.')
}
