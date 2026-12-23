# Task 15.2 for real: what the deployment needs in Azure and is not there yet. The servers that form the cluster
# are registered with Azure Arc since step 14: each has an identity of its own in Azure. That identity gets three
# roles on the resource group of the new cluster, and Azure Local's own service gets one. The vault for the
# secrets is made, and the secrets of the deployment are written into it: the local administrator of the servers and
# the deployment account, each with the password that was typed in this run and proven first (the server takes the
# one, Active Directory took the other in task 15.1). When two servers start the cluster, the storage account of its
# witness is made as well, and its key is the third secret (Form/Witness.ps1). Everything is read back from Azure.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep15x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'azure'; Ask = 'Make what the deployment needs in Azure?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Place = $null; Made = @(); Kept = '' }; Again = $true }
    $step.Ready = { param($c, $s) Set-FormAzurePlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-FormAzureStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FormAzureStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or ''.
function Get-FormAzureLeftOut {
    param($Ctx, $Place)
    $leftOut = Get-FormBasicsLeftOut -Place $Place -Need 'Az.Accounts', 'Az.Resources', 'Az.KeyVault'
    if (-not $leftOut) { $leftOut = Get-FormTakenLeftOut -Place $Place }
    if ($leftOut) { return $leftOut }
    $asked = ($Ctx.Form -and $Ctx.Form.Deploy)
    if (-not $asked) { return 'task 15.1 did not run this time: it asks the password of the deployment account, which is written into the vault here' }
    $bare = (@($Place.Servers).Count -ge 2 -and -not "$($Place.Witness)")
    if ($bare) { return 'a cluster that starts with two servers needs a witness, and task 9.2 has not named its storage account yet' }
    return ''
}

# The names of the secrets, as Microsoft's template names them: the name of the cluster in front. In their order: the
# local administrator, the deployment account, and the key of the witness when the cluster has one.
function Get-FormSecretNames {
    param($Place)
    $names = [ordered]@{ Local = "$($Place.Cluster)-LocalAdminCredential"; Deploy = "$($Place.Cluster)-AzureStackLCMUserCredential" }
    if ("$($Place.Witness)") { $names.Witness = "$($Place.Cluster)-WitnessStorageKey" }
    return $names
}

# What Azure holds now: @{ Machines; Service; Vault; Witness }. Machines: one per server that forms the cluster, with
# the roles its identity lacks. Service: Azure Local's own service, with the role it lacks. Witness: the storage
# account of the witness, $null for a cluster without one. Throws when a server is not registered and connected:
# nothing can be given to an identity that is not there.
function Get-FormAzureNow {
    param($Place)
    $machines = @()
    foreach ($server in @($Place.Servers)) {
        $machine = Get-FormMachine -Place $Place -Name "$($server.name)"
        $said = 'Azure does not list it'
        if ($machine) { $said = "Azure lists it as $($machine.Status)" }
        if (-not $machine -or $machine.Status -ne 'Connected' -or -not $machine.Identity) {
            throw "$($server.name) is not registered with Azure Arc in $($Place.Group) ($said): task 14.9 registers it"
        }
        $machine.Missing = @(Get-FormRolesMissing -Place $Place -Principal $machine.Identity -For 'server')
        $machines += $machine
    }
    $service = @{ Id = (Get-FormServiceId) }
    $service.Missing = @(Get-FormRolesMissing -Place $Place -Principal $service.Id -For 'service')
    return @{ Machines = $machines; Service = $service; Vault = (Get-FormVault -Place $Place); Witness = (Get-FormWitness -Place $Place) }
}

# What the head says of the witness: nothing for a cluster without one, else its account and what is there now.
function Get-FormWitnessLines {
    param($Place, $Now)
    if (-not "$($Place.Witness)") { return @() }
    $state = 'made, or left as it is when it is there'
    if ($Now) { $state = $(if ($Now.Witness.There) { 'it is there' } else { 'it is made now' }) }
    return @("- the storage account $($Place.Witness), for the witness of the two servers: $state",
        "- the secret $((Get-FormSecretNames -Place $Place).Witness), written from the key of that account")
}

# What the head says: the vault, the secrets and the roles, each with what is there now when Azure could be read.
function Get-FormAzureLines {
    param($Place, $Now)
    $names = Get-FormSecretNames -Place $Place
    $lines = @("In the resource group $($Place.Group), and nowhere else:")
    $vault = 'made, or left as it is when it is there'
    if ($Now) { $vault = $(if ($Now.Vault.There) { 'it is there' } else { 'it is made now' }) }
    $lines += "- the vault $($Place.Vault): $vault"
    $unasked = '  (your account may not ask whether that name is free: Azure refuses a name that is taken)'
    if ($Now -and $Now.Vault.State -eq 'unasked') { $lines += $unasked }
    $lines += "- its two secrets, written from what was typed: $($names.Local),"
    $lines += "  $($names.Deploy)"
    $lines += @(Get-FormWitnessLines -Place $Place -Now $Now)
    foreach ($role in $script:FormRoles) {
        $who = "the identity of $(@($Place.Servers | ForEach-Object { "$($_.name)" }) -join ', ')"
        if ($role.For -eq 'service') { $who = "Azure Local's own service" }
        $lines += "- the role $($role.Name), for $who"
    }
    if (-not $Now) { return ($lines + 'This window is not signed in to Azure yet: after your yes the task signs in and reads what is there.') }
    $open = @($Now.Machines | ForEach-Object { @($_.Missing).Count } | Measure-Object -Sum).Sum + @($Now.Service.Missing).Count
    return ($lines + "Now: $open of these roles are still to give.")
}

# Prepares the task before its head is shown. Returns why it is left out, or ''. A window that is signed in to
# Azure reads what is there; one that is not says so, and the task signs in after its question.
function Set-FormAzurePlan {
    param($Ctx, $Step)
    $place = Get-FormPlace
    $leftOut = Get-FormAzureLeftOut -Ctx $Ctx -Place $place
    if ($leftOut) { return $leftOut }
    $now = $null
    if (Test-ChapterTwoAzureWindow -Subscription "$($place.Subscription)") { $now = Get-FormAzureNow -Place $place }
    $taken = "the name $($place.Vault) is taken in Azure: by another vault, or by a deleted vault that Azure still keeps"
    if ($now -and $now.Vault.State -eq 'taken') { throw "$($taken). Task 9.2 names another vault. Nothing is made" }
    if ($now) { Assert-FormWitness -Place $place -Witness $now.Witness }
    $Step.Data.Place = $place
    Set-FormAzureAsk -Step $Step -Place $place
    $Step.What = @($Step.What) + @(Get-FormAzureLines -Place $place -Now $now)
    return ''
}

# The question of the task and its command, for a cluster without a witness and for one with it.
function Set-FormAzureAsk {
    param($Step, $Place)
    $Step.Ask = "Make the vault $($Place.Vault), write its two secrets and give the 4 roles on $($Place.Group)?"
    if ($Step.Ask.Length -gt 96) { $Step.Ask = "Make the vault of $($Place.Cluster), write its two secrets and give the 4 roles in Azure?" }
    $Step.Command = 'the vault and its secrets; New-AzRoleAssignment -RoleDefinitionName <each> (4 roles)'
    if (-not "$($Place.Witness)") { return }
    $Step.Ask = "Make the vault and the witness of $($Place.Cluster), write 3 secrets and give the 4 roles in Azure?"
    $Step.Command = 'the vault, the storage account and 3 secrets; New-AzRoleAssignment (4 roles)'
}

# Proves the password of the local administrator on every server that forms the cluster: the server is opened
# with it and proven by its service tag. Returns the password. Every server of one cluster has the same. A deployment
# that stopped late can have given the account its other name already: that one is tried second.
function Get-FormLocalSecret {
    param($Ctx, $Place)
    foreach ($server in @($Place.Servers)) {
        $Ctx.NewServer = $null
        $Ctx.Idrac = @{ Plan = $server; Index = "$($server.order)"; Session = $null }
        $opened = Open-ChapterTwoNewServer -Ctx $Ctx -Accounts 'Administrator', 'ASBuiltInAdmin'
        Write-Line 'OK' "$($opened.Name) takes the password of its local administrator (service tag $($opened.Tag))."
    }
    return (Get-NewSystemSecret -Ctx $Ctx)
}

# Makes the vault when it is not there, and waits until Azure shows it.
function Initialize-FormVault {
    param($Place, $Step, [string]$By)
    $vault = Get-FormVault -Place $Place
    $taken = "the name $($Place.Vault) is taken in Azure by another vault, or by a deleted one that Azure still keeps"
    if ($vault.State -eq 'taken') { throw "$($taken). Task 9.2 names another" }
    if ($vault.There) { Write-Line 'INFO' "is there already: the vault $($Place.Vault)"; return }
    New-FormVault -Place $Place
    Add-ChapterTwoGiven -What 'vault' -Name "$($Place.Vault)" -Where "resource group $($Place.Group)" -By $By
    foreach ($try in 1..12) {
        if ((Get-FormVault -Place $Place).There) { break }
        Start-Sleep -Seconds 5
    }
    $Step.Data.Made = @($Step.Data.Made) + @("the vault $($Place.Vault)")
    Write-Line 'OK' "made: the vault $($Place.Vault)"
}

# Gives the roles that are missing, and notes each in the record at once.
function Add-FormRoles {
    param($Place, $Now, $Step, [string]$By)
    $todo = @($Now.Machines | ForEach-Object { @{ Id = "$($_.Identity)"; To = "the identity of $($_.Name)"; Roles = @($_.Missing) } })
    $todo += @{ Id = "$($Now.Service.Id)"; To = "Azure Local's own service"; Roles = @($Now.Service.Missing) }
    foreach ($one in $todo) {
        foreach ($role in @($one.Roles)) {
            if (-not (Add-FormRole -Place $Place -Principal $one.Id -Role "$role")) { Write-Line 'INFO' "is there already: $role, for $($one.To)"; continue }
            Add-ChapterTwoGiven -What 'role' -Name "$role" -Where "resource group $($Place.Group)" -To $one.To -Id $one.Id -By $By
            $Step.Data.Made = @($Step.Data.Made) + @("$role")
            Write-Line 'OK' "given: $role, to $($one.To)"
        }
    }
}

# The work of the task: the sign-in, the password of the local administrator proven on the servers, then the
# vault, the roles, the account of the witness and the secrets. What is there already is left as it is; the secrets
# are written anew. A deployment that Azure works on, which a window sees only after its sign-in, is left alone; and Azure
# is asked again right before the secrets are written: another window can have begun one while a password was typed.
function Invoke-FormAzureStep {
    param($Ctx, $Step)
    $place = $Step.Data.Place
    $by = Open-FormAzure -Place $place
    $Step.Data.Kept = Get-FormTakenLeftOut -Place $place
    if ($Step.Data.Kept) { return }
    Assert-ChapterTwoGivenWritable
    $local = Get-FormLocalSecret -Ctx $Ctx -Place $place
    $now = Get-FormAzureNow -Place $place
    Initialize-FormVault -Place $place -Step $Step -By $by
    Add-FormRoles -Place $place -Now $now -Step $Step -By $by
    $names = Get-FormSecretNames -Place $place
    $Ctx.Form.Secrets = @{ $names.Local = (ConvertTo-FormSecretValue -Name 'Administrator' -Secret $local)
        $names.Deploy = (ConvertTo-FormSecretValue -Name "$((Get-FormDirectoryPlan).Account)" -Secret $Ctx.Form.Deploy) }
    if ("$($place.Witness)") {
        Initialize-FormWitness -Place $place -Step $Step -By $by
        $Ctx.Form.Secrets[$names.Witness] = Get-FormWitnessSecret -Place $place
    }
    $Step.Data.Kept = Get-FormTakenLeftOut -Place $place -Late
    if ($Step.Data.Kept) { return }
    foreach ($name in @($names.Values)) {
        Set-FormSecret -Place $place -Name $name -Value $Ctx.Form.Secrets[$name]
        Write-Line 'OK' "written: the secret $name"
    }
}

# Reads the task back from Azure: the vault is there and gives its rights by roles, every secret holds what was
# written, the account of the witness is there and lets the cluster in, and every role is held. Azure can need a moment
# until a new role shows: the roles are read up to four times.
function Test-FormAzureStep {
    param($Ctx, $Step)
    if ($Step.Data.Kept) { return (New-StepCheck -Ok $true -Good "$($Step.Data.Kept)") }
    $place = $Step.Data.Place
    $vault = Get-FormVault -Place $place
    if (-not $vault.There) { return (New-StepCheck -Ok $false -Bad "the vault $($place.Vault) is not there") }
    $policies = "the vault $($place.Vault) does not give its rights by roles: the servers could not read the secrets"
    if (-not $vault.Rbac) { return (New-StepCheck -Ok $false -Bad $policies) }
    $wrong = @($Ctx.Form.Secrets.Keys | Sort-Object | Where-Object { -not (Test-FormSecret -Place $place -Name $_ -Value $Ctx.Form.Secrets[$_]) })
    if ($wrong.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "the vault does not hold what was typed: $($wrong -join ', ')") }
    $witness = Get-FormWitness -Place $place
    $unfit = ($witness -and (-not $witness.There -or $witness.Doubt))
    $not = "the storage account $($place.Witness) does not read back as a witness"
    if ($unfit) { return (New-StepCheck -Ok $false -Bad "$($not): $("$($witness.State) $($witness.Doubt)".Trim())") }
    $open = 1
    foreach ($try in 1..4) {
        $now = Get-FormAzureNow -Place $place
        $open = @($now.Machines | ForEach-Object { @($_.Missing).Count } | Measure-Object -Sum).Sum + @($now.Service.Missing).Count
        if ($open -eq 0) { break }
        if ($try -lt 4) { Start-Sleep -Seconds 5 }
    }
    if ($open -gt 0) { return (New-StepCheck -Ok $false -Bad "after the giving, $open role(s) do not read as held on $($place.Group)") }
    Write-Line 'INFO' "Read back: the vault $($place.Vault) and the roles on $($place.Group), for $(@($place.Servers).Count) server(s) and the service."
    $good = "the vault and $(@($Ctx.Form.Secrets.Keys).Count) secrets are read back; every role is held (3 per server, 1 for the service)"
    if ($witness) { $good = 'the vault, 3 secrets and the witness are read back; every role is held (3 per server)' }
    return (New-StepCheck -Ok $true -Good $good)
}
