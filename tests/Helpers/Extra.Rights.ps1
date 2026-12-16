# The stand-in for the roles of Azure that step 20.4 of chapter 2 reads: the definitions of the roles (each with its
# rights), and the roles that hold for an account at a scope. It adds to the stand-ins of steps 20.2 and 20.3
# (Extra.Who.ps1, Extra.Subscription.ps1) and answers the reads (GET) of Azure's own interface. The rights of the roles
# are shortened to what the tests need. Fictional names only. ASCII only.

# Sets the roles as Azure defines them, and an account that holds none.
function global:Set-HVRights {
    $write = 'Microsoft.Authorization/roleAssignments/write'
    $global:HVWho.Roles = @{
        'Azure Stack HCI Administrator' = @{ actions = @('Microsoft.AzureStackHCI/*', $write) }
        'Reader' = @{ actions = @('*/read') }
        'Key Vault Data Access Administrator' = @{ actions = @($write, 'Microsoft.KeyVault/vaults/*/read') }
        'Key Vault Secrets Officer' = @{ actions = @('Microsoft.KeyVault/vaults/read'); dataActions = @('Microsoft.KeyVault/vaults/secrets/*') }
        'Key Vault Contributor' = @{ actions = @('Microsoft.KeyVault/*') }
        'Storage Account Contributor' = @{ actions = @('Microsoft.Storage/storageAccounts/*') }
        'Azure Connected Machine Onboarding' = @{ actions = @('Microsoft.HybridCompute/machines/read', 'Microsoft.HybridCompute/machines/write') }
        'Azure Connected Machine Resource Administrator' = @{ actions = @('Microsoft.HybridCompute/machines/*') }
        'Owner' = @{ actions = @('*') }
        'Contributor' = @{ actions = @('*'); notActions = @('Microsoft.Authorization/*/Write', 'Microsoft.Authorization/*/Delete') } }
    $global:HVWho.Held = @()
    $global:HVWho.RolesUnread = $false
}

# Gives the account one role: $At is where (a scope), $Type whether it is given to the account itself or to a group.
function global:Add-HVHeldRole {
    param([string]$Role, [string]$At, [string]$Type = 'User')
    $global:HVWho.Held += @{ Role = $Role; At = $At; Type = $Type }
}

# A role as Azure answers it, by its name. The id is the name with its spaces taken out.
function global:Get-HVRoleAnswer {
    param([string]$Name)
    $id = "/providers/Microsoft.Authorization/roleDefinitions/$($Name -replace '\s', '')"
    return @{ id = $id; properties = @{ roleName = $Name; permissions = @($global:HVWho.Roles[$Name]) } }
}

# What Azure answers to one read: the roles that hold for an account, a role by its name, or a role by its id.
function global:Get-HVAzureRead {
    param([string]$Path)
    $global:HVWho.Asked.Add("read $([uri]::UnescapeDataString($Path))")
    if ($global:HVWho.RolesUnread) { return [pscustomobject]@{ StatusCode = 403; Content = '{}' } }
    $body = @{ value = @() }
    $asked = [uri]::UnescapeDataString($Path)
    $byName = [regex]::Match($asked, "roleName eq '([^']+)'").Groups[1].Value
    $byId = [regex]::Match($asked, '/roleDefinitions/([^?/]+)\?').Groups[1].Value
    if ($asked -match '/roleAssignments\?') {
        $one = { param($h) @{ properties = @{ roleDefinitionId = (Get-HVRoleAnswer -Name $h.Role).id; scope = $h.At; principalType = $h.Type } } }
        $body = @{ value = @($global:HVWho.Held | ForEach-Object { & $one $_ }) }
    }
    if ($byName -and $global:HVWho.Roles.ContainsKey($byName)) { $body = @{ value = @(Get-HVRoleAnswer -Name $byName) } }
    if ($byId) { $body = Get-HVRoleAnswer -Name @($global:HVWho.Roles.Keys | Where-Object { ($_ -replace '\s', '') -eq $byId })[0] }
    return [pscustomobject]@{ StatusCode = 200; Content = ($body | ConvertTo-Json -Depth 8 -Compress) }
}

# Steps 20.2 and 20.4 as the entry builds them, run one after the other with the typed answers: @{ Exit; Rows }.
# The row of step 20.4 is the second one.
function global:Invoke-HVRightsRun {
    param([string[]]$Answers)
    Set-HVAnswers $Answers
    $data = @((Get-ChapterTwoEntry -Key 20).Steps)
    return (Invoke-ChapterTwoSteps -Steps @((New-ChapterTwoFlowStep -Data $data[1]), (New-ChapterTwoFlowStep -Data $data[3])))
}
