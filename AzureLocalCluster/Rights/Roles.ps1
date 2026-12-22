# The roles in Azure that the person who does the work needs, and how the wizard reads whether an account holds one.
# The list is Microsoft's, from its page on the permissions of an Azure Local deployment: six roles for the deployment
# and two to register the servers with Azure Arc, each on the resource group of the new system. It only reads.

# The roles: Lets is what the role lets the account do, in plain words; Need says which steps of chapter 2 need it.
$script:ChapterTwoRoles = @(
    @{ Id = 'Z-1'; Name = 'Azure Stack HCI Administrator'; Lets = 'deploy and manage the Azure Local system'; Need = 'steps 15, 16' }
    @{ Id = 'Z-2'; Name = 'Reader'; Lets = 'see what is in the resource group'; Need = 'every step' }
    @{ Id = 'Z-3'; Name = 'Key Vault Data Access Administrator'; Lets = 'let the system read its vault'; Need = 'step 15' }
    @{ Id = 'Z-4'; Name = 'Key Vault Secrets Officer'; Lets = 'write and read the secrets in the vault'; Need = 'step 15' }
    @{ Id = 'Z-5'; Name = 'Key Vault Contributor'; Lets = 'make the vault'; Need = 'step 15' }
    @{ Id = 'Z-6'; Name = 'Storage Account Contributor'; Lets = 'make the storage account of the witness'; Need = 'steps 15, 16' }
    @{ Id = 'Z-7'; Name = 'Azure Connected Machine Onboarding'; Lets = 'register a server with Azure Arc'; Need = 'step 14' }
    @{ Id = 'Z-8'; Name = 'Azure Connected Machine Resource Administrator'; Lets = 'manage the registered servers'; Need = 'steps 14, 15' })

# A role as Azure defines it: @{ Name; Sets }. Sets: its sets of rights, each with actions and notActions (what it may
# do with resources) and dataActions and notDataActions (what it may do with the data in them).
function ConvertTo-ChapterTwoRole {
    param($Definition)
    return @{ Name = "$($Definition.properties.roleName)"; Sets = @($Definition.properties.permissions) }
}

# A role by its name, or $null when Azure has no role of that name. It is looked up at the subscription; an account with
# rights on the resource group alone may be refused there, and finds the same role at the scope.
function Get-ChapterTwoRole {
    param([string]$Subscription, [string]$Scope, [string]$Name)
    $filter = [uri]::EscapeDataString("roleName eq '$($Name.Replace("'", "''"))'")
    $path = "providers/Microsoft.Authorization/roleDefinitions?api-version=2022-04-01&`$filter=$filter"
    try { $said = Get-ChapterTwoAzureJson -Path "/subscriptions/$Subscription/$path" }
    catch { $said = Get-ChapterTwoAzureJson -Path "$Scope/$path" }
    $found = @($said.value)[0]
    if (-not $found) { return $null }
    return (ConvertTo-ChapterTwoRole -Definition $found)
}

# The definition of a role that was given, by the id that Azure names it with. That id lies at the subscription: an
# account with rights on the resource group alone may be refused there, and reads the same definition at the scope.
function Get-ChapterTwoRoleById {
    param([string]$Scope, [string]$Id)
    try { return (Get-ChapterTwoAzureJson -Path "$($Id)?api-version=2022-04-01") }
    catch { $at = "$Scope/providers/Microsoft.Authorization/roleDefinitions/$(($Id -split '/')[-1])" }
    return (Get-ChapterTwoAzureJson -Path "$($at)?api-version=2022-04-01")
}

# The roles that hold for one account at a scope: its own, those of the groups it is in, and those that come down
# from above the scope. Each: @{ Name; Sets; At (where it was given); Group (it comes through a group) }.
function Get-ChapterTwoHeldRoles {
    param([string]$Scope, [string]$ObjectId)
    $filter = [uri]::EscapeDataString("atScope() and assignedTo('$ObjectId')")
    $given = @((Get-ChapterTwoAzureJson -Path "$Scope/providers/Microsoft.Authorization/roleAssignments?api-version=2022-04-01&`$filter=$filter").value)
    $held = @()
    foreach ($one in $given) {
        $role = ConvertTo-ChapterTwoRole -Definition (Get-ChapterTwoRoleById -Scope $Scope -Id "$($one.properties.roleDefinitionId)")
        $role.At = "$($one.properties.scope)"
        $role.Group = ("$($one.properties.principalType)" -eq 'Group')
        $held += $role
    }
    return $held
}

# True when the pattern $Wide takes every name that the pattern $Narrow takes. Both may hold *, which stands for
# anything; Azure compares the names without regard to capitals.
function Test-ChapterTwoPatternCovers {
    param([string]$Wide, [string]$Narrow)
    $regex = '\A' + ([regex]::Escape($Wide) -replace '\\\*', '.*') + '\z'
    return [regex]::IsMatch(($Narrow -replace '\*', [string][char]1), $regex, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

# True when two patterns may take one and the same name. It is cautious: when it cannot rule that out, it says yes.
# One covers the other; or both hold * and what stands before the first * of each, and after the last * of each, fits
# together (*/write and Microsoft.KeyVault/* both take Microsoft.KeyVault/vaults/write).
function Test-ChapterTwoPatternsMeet {
    param([string]$One, [string]$Other)
    if ((Test-ChapterTwoPatternCovers -Wide $One -Narrow $Other) -or (Test-ChapterTwoPatternCovers -Wide $Other -Narrow $One)) { return $true }
    if ($One -notmatch '\*' -or $Other -notmatch '\*') { return $false }
    $ignore = [System.StringComparison]::OrdinalIgnoreCase
    $a = @($One -split '\*'); $b = @($Other -split '\*')
    $starts = $a[0].StartsWith($b[0], $ignore) -or $b[0].StartsWith($a[0], $ignore)
    $ends = $a[-1].EndsWith($b[-1], $ignore) -or $b[-1].EndsWith($a[-1], $ignore)
    return ($starts -and $ends)
}

# True when one set of rights allows everything that a pattern names: one of its actions covers the pattern, and none
# of its "not" actions may take a name of it (Test-ChapterTwoPatternsMeet): a part taken away is not all of it. In
# doubt it answers no: a role is then read as missing, never as held.
function Test-ChapterTwoSetAllows {
    param($Set, [string]$Pattern, [switch]$Data)
    $yes = @($Set.actions); $no = @($Set.notActions)
    if ($Data) { $yes = @($Set.dataActions); $no = @($Set.notDataActions) }
    if (@($yes | Where-Object { $_ -and (Test-ChapterTwoPatternCovers -Wide "$_" -Narrow $Pattern) }).Count -eq 0) { return $false }
    return (@($no | Where-Object { $_ -and (Test-ChapterTwoPatternsMeet -One "$_" -Other $Pattern) }).Count -eq 0)
}

# The rights of a role that the roles an account holds do not cover, as their names: empty when they cover all of it.
# The rights on data are marked as such: a role like Owner gives none of them.
function Get-ChapterTwoRoleGaps {
    param($Role, [object[]]$Held)
    $sets = @($Held | ForEach-Object { $_.Sets })
    $gaps = @()
    foreach ($set in @($Role.Sets)) {
        foreach ($action in @($set.actions | Where-Object { $_ })) {
            if (@($sets | Where-Object { Test-ChapterTwoSetAllows -Set $_ -Pattern "$action" }).Count -eq 0) { $gaps += "$action" }
        }
        foreach ($action in @($set.dataActions | Where-Object { $_ })) {
            if (@($sets | Where-Object { Test-ChapterTwoSetAllows -Set $_ -Pattern "$action" -Data }).Count -eq 0) { $gaps += "$action (a right on data)" }
        }
    }
    return $gaps
}
