# What step 15 reads and makes in Azure before the cluster is formed, as Microsoft's own template for a deployment
# makes it: the vault for the secrets of the deployment, the secrets in it (the local administrator of the servers
# and the deployment account, each as name and password; the key of the witness when two servers start the cluster,
# Form/Witness.ps1), and four roles on the resource group: three for the identity of each server that forms the
# cluster, one for Azure Local's own service. This part holds the reads and the calls that change Azure; the task is
# Form/AzureStep.ps1.

# Azure Local's own service: the application that Microsoft registers in every tenant. Its object there takes a role.
$script:FormServiceApp = '1412d89f-b8a8-4111-b4fd-e82905cbd85d'

# The roles of a deployment, by the name that Azure gives them. For: the identity of a server, or the service.
$script:FormRoles = @(
    @{ For = 'server'; Name = 'Azure Stack HCI Device Management Role'; Lets = 'the server registers itself as a device of Azure Local' }
    @{ For = 'server'; Name = 'Key Vault Secrets User'; Lets = 'the server reads the secrets of the deployment' }
    @{ For = 'server'; Name = 'Azure Stack HCI Connected InfraVMs'; Lets = "the server runs the cluster's own VMs of Azure" }
    @{ For = 'service'; Name = 'Azure Connected Machine Resource Manager'; Lets = "Azure Local's service manages the registered servers" }
)

# Where the cluster lives in Azure and which servers form it, from the parameters file: @{ Tenant; Subscription;
# SubscriptionName; Group; Region; Scope; Cluster; Vault; Servers; Witness }. Servers: the servers that start the
# cluster, in their order, each @{ order; name; address; serviceTag }. Witness: the storage account of the witness,
# '' when one server starts the cluster. '' for a value that is not there yet.
function Get-FormPlace {
    $file = Read-ChapterTwoParameters
    $azure = $file.azure
    $place = @{ Tenant = "$($azure.tenantId)"; Subscription = "$($azure.subscriptionId)"; SubscriptionName = "$($azure.subscriptionName)"
        Group = "$($azure.resourceGroup)"; Region = "$($azure.region)"; Cluster = "$($file.cluster.name)"; Vault = "$($file.cluster.vault)" }
    $place.Scope = "/subscriptions/$($place.Subscription)/resourceGroups/$($place.Group)"
    $start = [math]::Max(1, [int]$file.cluster.serversAtStart)
    $place.Servers = @($file.servers | Where-Object { $_ } | Sort-Object { [int]$_.order } | Select-Object -First $start)
    $place.Witness = ''
    if ($start -ge 2) { $place.Witness = "$($file.cluster.witness)" }
    return $place
}

# Why a task of step 15 that works in Azure is left out, or '': a tool for it is not on this server ($Need names
# the modules), or the parameters file does not say yet where the cluster lives in Azure and how it is named.
function Get-FormBasicsLeftOut {
    param($Place, [string[]]$Need)
    $gone = @(Get-ChapterTwoToolState | Where-Object { $Need -contains $_.Tool.Name -and $_.State -ne 'there' } | ForEach-Object { "$($_.Tool.Name)" })
    if ($gone.Count -gt 0) { return "a tool for it is not on this server ($($gone -join ', ')): task 7.1 installs it" }
    if (@('Tenant', 'Subscription', 'Group', 'Region' | Where-Object { -not $Place[$_] }).Count -gt 0) {
        return 'task 7.2 has not said yet where the new cluster lives in Azure'
    }
    $named = ($Place.Cluster -and $Place.Vault -and @($Place.Servers).Count -gt 0)
    if (-not $named) { return 'task 9.2 has not named the cluster, its vault and its servers yet' }
    return ''
}

# This window signed in to Azure and working in the subscription of the new cluster: the sign-in that an earlier
# task made in this window, or a sign-in with a code now. Returns the account that is signed in.
function Open-FormAzure {
    param($Place)
    if (-not (Test-ChapterTwoAzureWindow -Subscription "$($Place.Subscription)")) {
        if (-not (Get-ChapterTwoAzureAccount)) { $null = Connect-ChapterTwoAzure -Tenant "$($Place.Tenant)" }
        $null = Set-AzContext -Subscription "$($Place.Subscription)" -Tenant "$($Place.Tenant)" -Scope Process -ErrorAction Stop
    }
    return (Get-ChapterTwoAzureAccount)
}

# The machine of a server as Azure lists it: @{ Name; Id; Region; Status; Identity }, or $null when Azure does not list it.
# Identity: the id of the identity that Azure gave the server at its registration.
function Get-FormMachine {
    param($Place, [string]$Name)
    $path = "$($Place.Scope)/providers/Microsoft.HybridCompute/machines/$($Name)?api-version=2024-07-10"
    if (-not (Test-ChapterTwoAzureThere -Path $path)) { return $null }
    $read = Get-ChapterTwoAzureJson -Path $path
    return @{ Name = $Name; Id = "$($read.id)"; Region = "$($read.location)"; Status = "$($read.properties.status)"
        Identity = "$($read.identity.principalId)" }
}

# The id of the object of Azure Local's own service in this tenant. Throws when the tenant does not show it.
function Get-FormServiceId {
    $found = @(Get-AzADServicePrincipal -ApplicationId $script:FormServiceApp -ErrorAction Stop)[0]
    if (-not $found -or -not "$($found.Id)") { throw "this tenant does not show Azure Local's own service (application $script:FormServiceApp)" }
    return "$($found.Id)"
}

# The vault as Azure has it: @{ There; Rbac; Uri; State }. State: 'ours' (it lies in the resource group of the new
# cluster), 'free' (the name is free), 'taken' (somebody else holds the name, or Azure still keeps a deleted vault
# of that name), 'unasked' (the account may not ask whether the name is free: Azure says it when the vault is made).
function Get-FormVault {
    param($Place)
    $vault = @{ There = $false; Rbac = $false; Uri = ''; State = '' }
    $vault.State = Get-ChapterTwoAzureNameState -Subscription "$($Place.Subscription)" -Group "$($Place.Group)" -Kind 'vault' -Name "$($Place.Vault)"
    if ($vault.State -ne 'ours') { return $vault }
    $read = Get-ChapterTwoAzureJson -Path "$($Place.Scope)/providers/Microsoft.KeyVault/vaults/$($Place.Vault)?api-version=2023-07-01"
    $vault.There = $true
    $vault.Rbac = [bool]$read.properties.enableRbacAuthorization
    $vault.Uri = "$($read.properties.vaultUri)".TrimEnd('/')
    return $vault
}

# Makes the vault, with the settings of Microsoft's template: rights by roles, deleted secrets kept for 30 days,
# reachable from the servers. It is one of the places of step 15 that change Azure. Throws when Azure refuses.
function New-FormVault {
    param($Place)
    $properties = @{ tenantId = "$($Place.Tenant)"; sku = @{ family = 'A'; name = 'standard' }; enableRbacAuthorization = $true
        enabledForDeployment = $true; enabledForTemplateDeployment = $true; enabledForDiskEncryption = $true
        softDeleteRetentionInDays = 30; publicNetworkAccess = 'Enabled'; accessPolicies = @() }
    $body = @{ location = "$($Place.Region)"; properties = $properties } | ConvertTo-Json -Depth 6 -Compress
    $path = "$($Place.Scope)/providers/Microsoft.KeyVault/vaults/$($Place.Vault)?api-version=2023-07-01"
    $answer = Invoke-AzRestMethod -Method PUT -Path $path -Payload $body -ErrorAction Stop
    if ([int]$answer.StatusCode -in 200, 201) { return }
    throw "Azure did not make the vault $($Place.Vault) (it answered $($answer.StatusCode)): $(Get-FormAzureWhy -Answer $answer)"
}

# What Azure says in an answer that refuses, as one short line.
function Get-FormAzureWhy {
    param($Answer)
    $text = "$($Answer.Content)"
    try { $said = "$(($text | ConvertFrom-Json).error.message)" } catch { $said = '' }
    if (-not $said) { $said = $text }
    $said = (($said -split "`r?`n")[0]).Trim()
    return $said.Substring(0, [math]::Min(220, $said.Length))
}

# The names of the roles of the list that one principal does not hold on the resource group: neither given there
# nor coming down from above. A read that fails throws.
function Get-FormRolesMissing {
    param($Place, [string]$Principal, [string]$For)
    $held = @(Get-ChapterTwoHeldRoles -Scope "$($Place.Scope)" -ObjectId $Principal | ForEach-Object { "$($_.Name)" })
    return @($script:FormRoles | Where-Object { $_.For -eq $For -and $held -notcontains $_.Name } | ForEach-Object { "$($_.Name)" })
}

# Gives one role on the resource group to one principal (the identity of a server, or the service). Returns $true
# when it was given now, $false when Azure says that it is there already. Throws when Azure refuses.
function Add-FormRole {
    param($Place, [string]$Principal, [string]$Role)
    $with = @{ ObjectId = $Principal; ObjectType = 'ServicePrincipal'; RoleDefinitionName = $Role; ResourceGroupName = "$($Place.Group)" }
    try { $given = New-AzRoleAssignment @with -ErrorAction Stop -WarningAction SilentlyContinue }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        if ($why -notmatch 'already exists') { throw "the role $Role was not given: $why" }
        return $false
    }
    return [bool]$given
}

# A secret of the deployment as Azure Local reads it: the name and the password, joined by a colon, in base64.
function ConvertTo-FormSecretValue {
    param([string]$Name, [System.Security.SecureString]$Secret)
    $plain = "$($Name):$(ConvertFrom-GuestSecret -Secret $Secret)"
    $coded = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($plain))
    $plain = $null
    return (ConvertTo-SecureString -String $coded -AsPlainText -Force)
}

# Writes one secret into the vault. It is one of the places of step 15 that change Azure. A vault that was just
# made, or a right that was just given, can refuse for some minutes: the write is tried again, up to $Tries times.
function Set-FormSecret {
    param($Place, [string]$Name, [System.Security.SecureString]$Value, [int]$Tries = 10, [int]$Seconds = 30)
    for ($try = 1; $try -le $Tries; $try++) {
        try { $null = Set-AzKeyVaultSecret -VaultName "$($Place.Vault)" -Name $Name -SecretValue $Value -ContentType 'Secret' -ErrorAction Stop; return }
        catch {
            $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
            $later = ($why -match 'Forbidden|not authorized|does not have secrets|ForbiddenByRbac|Unauthorized')
            if ($try -eq $Tries -or -not $later) { throw "the secret $Name was not written: $why" }
            Write-Line 'INFO' "The vault does not take the secret yet (Azure needs some minutes for a new vault and new rights). Try $try of $Tries."
            Start-Sleep -Seconds $Seconds
        }
    }
}

# True when the vault holds a secret of that name whose content is the one given. The secret is read, compared in
# memory and let go: nothing of it is shown or kept.
function Test-FormSecret {
    param($Place, [string]$Name, [System.Security.SecureString]$Value)
    $kept = Get-AzKeyVaultSecret -VaultName "$($Place.Vault)" -Name $Name -ErrorAction Stop
    if (-not $kept -or -not $kept.SecretValue) { return $false }
    return (Test-GuestSecretSame -One $kept.SecretValue -Other $Value)
}
