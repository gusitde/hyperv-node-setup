# Chapter 2 with an account that has its rights in Azure on the resource group of the new cluster alone, as step 8 gives
# them (S-NARROW-1 to S-NARROW-4). Azure refuses such an account what is asked of the whole subscription: whether a name
# is free, and the definition of a role at the subscription. The wizard reads the same at the resource group where it can
# be read there, says what it could not ask, and goes on. The stand-ins are Helpers/Extra.Form.ps1 and the answers below:
# no test reaches a real cloud. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Rg = '/subscriptions/sub-1/resourceGroups/rg-azl-new'
    $script:File = @{ azure = @{ subscriptionId = 'sub-1'; resourceGroup = 'rg-azl-new' } }
    $script:Deploy = 'Deploy-Account-Pw-9$'
    # What Azure answers: a status and a text. Every question is kept, as it was sent, in $global:HVAsked.
    function global:Get-HVNarrowAnswer { param([int]$Status, [string]$Text = '{}') return [pscustomobject]@{ StatusCode = $Status; Content = $Text } }
    function script:Invoke-NarrowForm {
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $script:Deploy, $script:Deploy, 'Local-Admin-Pass-1!'
        $run = Invoke-HVEntryRun -Key 15 -Ids '15.1', '15.2' -Answers 'y', 'y'
        return @($run.Rows | Where-Object { $_.Id -eq '15.2' })[0]
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm, HVAsked, HVNarrow -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -Path Function:\Get-HVNarrowAnswer -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Chapter 2 with an account that has its rights on the resource group alone' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVAsked = @()
        $global:HVNarrow = @{ Question = 403; Group = 200 }
    }

    # Given Azure refuses the account the question whether a name is free (403), and the resource group holds the vault
    # kv-ours; When kv-ours, a vault and a storage account that the group does not have are asked for, in task 9.3 and as a
    # name that is typed in task 9.2; Then kv-ours reads as there already and P-8 is OK, each of the others reads NOT
    # CHECKED with why and with what to do and is never said to be free, a typed name is taken with a line that says so,
    # and an answer of another kind (503) still throws; So that such an account can go on with a vault that was made
    # beforehand, and knows what nobody could ask; As measured by the states, the lines and the questions to Azure.
    It 'S-NARROW-1: a vault of the resource group is found without the question to the subscription; a name that could not be asked is NOT CHECKED' {
        Mock Test-ChapterTwoAzureWindow { $true }
        Mock Invoke-AzRestMethod {
            $global:HVAsked += "$Method $Path"
            if ("$Method" -eq 'POST') { return (Get-HVNarrowAnswer -Status $global:HVNarrow.Question -Text '{"error":{"code":"AuthorizationFailed"}}') }
            if ("$Path" -notlike '*/vaults/kv-ours?*') { return (Get-HVNarrowAnswer -Status 404) }
            Get-HVNarrowAnswer -Status 200 -Text '{"properties":{"enableRbacAuthorization":true}}'
        }
        $with = @{ Subscription = 'sub-1'; Group = 'rg-azl-new' }
        Get-ChapterTwoAzureNameState @with -Kind 'vault' -Name 'kv-ours' | Should -Be 'ours'
        Get-ChapterTwoAzureNameState @with -Kind 'vault' -Name 'kv-new' | Should -Be 'unasked'
        $global:HVAsked[-1] | Should -BeLike "GET $($script:Rg)/providers/Microsoft.KeyVault/vaults/kv-new?api-version=*"
        (Get-CheckAzureLine -Id 'P-8' -File $script:File -Kind 'vault' -What 'vault' -Name 'kv-ours').Result | Should -Be 'OK'
        foreach ($one in @(@('P-8', 'vault', 'vault', 'kv-new'), @('P-9', 'storage', 'storage account', 'azlnewwitness'))) {
            $line = Get-CheckAzureLine -Id $one[0] -File $script:File -Kind $one[1] -What $one[2] -Name $one[3]
            $line.Result | Should -Be 'NOT CHECKED' -Because $one[0]
            $line.Found | Should -Be "your account may not ask Azure whether the name $($one[3]) is free: that is a question to the whole subscription"
            $line.Do | Should -BeLike "Azure refuses a name that is taken when the $($one[2]) is made. *"
        }
        Get-ParametersAzureDoubt -Bag @{ File = $script:File } -Key 'cluster.vault' -Value 'kv-new' | Should -Be ''
        @(Get-HVLineMatch '^INFO Your account may not ask Azure whether kv-new is free; task 9\.3 says what to do\.$').Count | Should -Be 1
        $global:HVNarrow.Question = 503
        { Get-ChapterTwoAzureNameState @with -Kind 'vault' -Name 'kv-ours' } | Should -Throw '*Azure answered 503*'
    }

    # Given a role that holds on the resource group, whose definition Azure refuses to the account at the subscription, where
    # its id lies, and gives at the resource group; When the roles that hold are read; Then the role comes back with its name
    # and its rights, read at the resource group; an account that may read it at the subscription is asked once and there
    # only; and when both are refused the read throws; So that tasks 7.4, 8.5 and 15.2 judge the roles of such an account,
    # and a role is never called missing because it could not be read; As measured by the role and the questions to Azure.
    It 'S-NARROW-2: the definition of a role that is refused at the subscription is read at the resource group' {
        Mock Invoke-AzRestMethod {
            $global:HVAsked += "$Path"
            $role = '/providers/Microsoft.Authorization/roleDefinitions/00000000-0000-0000-0000-0000000000a1'
            $given = '{"value":[{"properties":{"roleDefinitionId":"/subscriptions/sub-1' + $role + '","scope":"' + $script:Rg + '","principalType":"User"}}]}'
            $data = '"dataActions":["Microsoft.KeyVault/vaults/secrets/getSecret/action"]'
            $text = '{"properties":{"roleName":"Key Vault Secrets User","permissions":[{"actions":[],' + $data + '}]}}'
            if ("$Path" -like '*/roleAssignments?*') { return (Get-HVNarrowAnswer -Status 200 -Text $given) }
            if ("$Path" -like "/subscriptions/sub-1$($role)?*") { return (Get-HVNarrowAnswer -Status $global:HVNarrow.Question -Text $text) }
            if ("$Path" -like "$($script:Rg)$($role)?*") { return (Get-HVNarrowAnswer -Status $global:HVNarrow.Group -Text $text) }
            throw "test guard: a read that the stand-in does not know: $Path"
        }
        $held = @(Get-ChapterTwoHeldRoles -Scope $script:Rg -ObjectId 'aaaaaaaa-0000-0000-0000-000000000001')
        $held.Count | Should -Be 1
        $held[0].Name | Should -Be 'Key Vault Secrets User'
        @($held[0].Sets[0].dataActions) | Should -Be @('Microsoft.KeyVault/vaults/secrets/getSecret/action')
        $global:HVAsked.Count | Should -Be 3
        $global:HVAsked[2] | Should -BeLike "$($script:Rg)/providers/Microsoft.Authorization/roleDefinitions/*"
        $global:HVAsked = @()
        $global:HVNarrow.Question = 200
        @(Get-ChapterTwoHeldRoles -Scope $script:Rg -ObjectId 'aaaaaaaa-0000-0000-0000-000000000001')[0].Name | Should -Be 'Key Vault Secrets User'
        $global:HVAsked.Count | Should -Be 2
        $global:HVNarrow = @{ Question = 403; Group = 403 }
        { Get-ChapterTwoHeldRoles -Scope $script:Rg -ObjectId 'aaaaaaaa-0000-0000-0000-000000000001' } | Should -Throw '*Azure answered 403*'
    }

    # Given task 15.1 ran, no vault, and an account that may not ask whether the name of the vault is free; When task 15.2
    # runs and its question is answered with yes; Then its head says that the name could not be asked and that Azure refuses
    # one that is taken, the vault is made and the row reads OK; and when Azure refuses the name at the making, the row
    # fails with Azure's own words, and no role is given and no secret is written; So that the work of such an account does
    # not stop at a question, and a name that is taken still stops it before anything else is made; As measured by the head,
    # the calls and the rows.
    It 'S-NARROW-3: task 15.2 makes a vault whose name could not be asked, and stops with the words of Azure when the name is taken' {
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
        $global:HVForm.Azure.Vault.State = 'unasked'
        (Invoke-NarrowForm).Result | Should -Be 'OK'
        @($global:HVForm.Azure.Calls | Where-Object { $_ -eq 'PUT vault' }).Count | Should -Be 1
        $said = 'the vault azl-new-kv: it is made now \(your account may not ask whether that name is free: Azure refuses a name that is taken\)'
        ((@($global:HVLines) + @($global:HVConsole) -join ' ') -replace '\s+', ' ') | Should -Match $said
        @(@($global:HVLines) + @($global:HVPrompts) | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
        Set-HVForm
        $global:HVForm.Azure.Vault.State = 'unasked'
        $global:HVNarrow.Taken = '{"error":{"message":"The vault name azl-new-kv is already in use."}}'
        Mock Invoke-AzRestMethod { Get-HVNarrowAnswer -Status 409 -Text $global:HVNarrow.Taken } -ParameterFilter { $Method -eq 'PUT' }
        $row = Invoke-NarrowForm
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Match 'Azure did not make the vault azl-new-kv \(it answered 409\): The vault name azl-new-kv is already in use\.'
        @($global:HVForm.Azure.Calls).Count | Should -Be 0
    }

    # Given an account that owns the resource group and has nothing at the subscription, where Azure refuses it every read; When
    # task 7.4 reads the eight roles and task 8.5 asks which ones are missing; Then each role is looked up by its name at the
    # resource group, the seven that the owner's rights cover read OK, the one with rights on data reads MISSING and is the one
    # that task 8.5 would give; an account that may read them at the subscription is asked there alone; and when the group refuses
    # them too, all eight read NOT CHECKED and task 8.5 gives nothing; So that an account whose rights lie on the group alone is
    # told what it lacks; As measured by the lines, the names of the roles and the questions to Azure.
    It 'S-NARROW-4: a role that is not given by its name is looked up at the resource group when the subscription refuses' {
        Mock Invoke-AzRestMethod {
            $global:HVAsked += "$Path"
            $role = '/providers/Microsoft.Authorization/roleDefinitions'
            $given = '{"value":[{"properties":{"roleDefinitionId":"/subscriptions/sub-1' + $role + '/r-owner",'
            $given += '"scope":"' + $script:Rg + '","principalType":"User"}}]}'
            if ("$Path" -like "$($script:Rg)/*/roleAssignments?*") { return (Get-HVNarrowAnswer -Status 200 -Text $given) }
            $owner = '{"properties":{"roleName":"Owner","permissions":[{"actions":["*"]}]}}'
            if ("$Path" -like "$($script:Rg)$role/r-owner?*") { return (Get-HVNarrowAnswer -Status 200 -Text $owner) }
            $sets = '{"actions":["Microsoft.Example/things/read"]}'
            if ("$Path" -like '*Secrets%20Officer*') { $sets = '{"actions":[],"dataActions":["Microsoft.KeyVault/vaults/secrets/*"]}' }
            $text = '{"value":[{"properties":{"roleName":"one of the list","permissions":[' + $sets + ']}}]}'
            if ("$Path" -like "/subscriptions/sub-1$($role)?*filter=*") { return (Get-HVNarrowAnswer -Status $global:HVNarrow.Question -Text $text) }
            if ("$Path" -like "$($script:Rg)$($role)?*filter=*") { return (Get-HVNarrowAnswer -Status $global:HVNarrow.Group -Text $text) }
            return (Get-HVNarrowAnswer -Status 403 -Text '{"error":{"code":"AuthorizationFailed"}}')
        }
        $who = 'aaaaaaaa-0000-0000-0000-000000000001'
        $read = { @(Get-RightsAzureLines -Azure $script:File.azure -ObjectId $who -There $true) }
        $give = @{ Azure = $script:File.azure; Worker = @{ Azure = @{ Id = $who; Name = 'worker@corp.example' } } }
        $byName = { @($global:HVAsked | Where-Object { $_ -like '*filter=*' -and $_ -like '*roleDefinitions?*' }) }
        $lines = & $read
        @($lines | ForEach-Object { "$($_.Id) $($_.Result)" }) -join ', ' |
            Should -Be 'Z-1 OK, Z-2 OK, Z-3 OK, Z-4 MISSING, Z-5 OK, Z-6 OK, Z-7 OK, Z-8 OK'
        $lines[0].Found | Should -Be 'not given by name; its rights are covered by: Owner'
        $lines[3].Found | Should -Match 'not covered by Owner \(first right that is missing: Microsoft\.KeyVault/vaults/secrets/\* \(a right on data\)\)'
        @(& $byName).Count | Should -Be 16
        @(& $byName)[1] | Should -BeLike "$($script:Rg)/providers/Microsoft.Authorization/roleDefinitions?*roleName*"
        Get-GiveRolesMissing -Give $give | Should -Be 'Key Vault Secrets Officer'
        $global:HVAsked = @()
        $global:HVNarrow.Question = 200
        @(& $read | Where-Object { $_.Result -eq 'MISSING' }).Count | Should -Be 1
        @(& $byName).Count | Should -Be 8
        $global:HVNarrow = @{ Question = 403; Group = 403 }
        @(& $read | Where-Object { $_.Result -eq 'NOT CHECKED' }).Count | Should -Be 8
        { Get-GiveRolesMissing -Give $give } | Should -Throw '*could not be read*'
    }
}
