# Step 20.4 of chapter 2 for real (S-RIGHT-1 to S-RIGHT-9): the rights of the Azure account. With the sign-in and the
# answers of step 20.2 it reads whether the account in Azure of the person who does the work holds the eight roles that
# Microsoft names for a deployment: one line per role, OK, MISSING or NOT CHECKED. A role is held when it is given, or
# when the roles that are given cover every right of it. It changes nothing. The stand-in holds what Azure answers:
# Helpers/Extra.Who.ps1, Extra.Subscription.ps1 and Extra.Rights.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of step 20.2 by an administrator: the subscription Production, the group that is there, "the
    # administrator", the two accounts of the person who does the work, the first place. And with a new group.
    $script:Admin = @('', '2', '1', '1', 'CORP\helper', 'helper@partner.example', '1')
    $script:AdminNew = @('', '2', '2', 'rg-azl-new', '1', 'CORP\helper', 'helper@partner.example', '1')
    $script:Sub = '/subscriptions/11111111-1111-1111-1111-111111111111'
    $script:Rg = "$($script:Sub)/resourceGroups/rg-azl-old"
    $script:Eight = @($script:ChapterTwoRoles | ForEach-Object { $_.Name })
    function script:Get-RightsText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 20.4: the rights of the Azure account' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVWho
        Set-HVWhoAdministrator
        Set-HVSubscription
        Set-HVRights
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
    }

    # Given the person who does the work holds the eight roles on the resource group; When step 20.4 runs; Then it reads
    # eight lines OK for that person's account, at the resource group; So that the work can start in Azure; As measured
    # by the table, the row OK, and the account and the scope that Azure was asked for.
    It 'S-RIGHT-1: an account that holds the eight roles on the resource group reads eight lines OK' {
        foreach ($name in $script:Eight) { Add-HVHeldRole -Role $name -At $script:Rg }
        $run = Invoke-HVRightsRun -Answers $script:Admin
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '8 of 8 lines are OK'
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^Z-1\s+Azure Stack HCI Administrator\s+OK\s*$'
        $text | Should -Match '(?m)^Z-8\s+Azure Connected Machine Resource Administrator\s+OK\s*$'
        @($global:HVLines | Where-Object { $_ -eq 'OK Z-4 given on the resource group.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO The rights of helper@partner.example are read.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO Where: the resource group rg-azl-old.' }).Count | Should -Be 1
        $asked = @($global:HVWho.Asked | Where-Object { $_ -like 'read */roleAssignments?*' })
        $asked.Count | Should -Be 1
        $asked[0] | Should -BeLike "read $($script:Rg)/providers/*atScope() and assignedTo('bbbbbbbb-0000-0000-0000-000000000002')"
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given the account holds nothing and the resource group is not made yet; When step 20.4 runs; Then every role is
    # MISSING and says that entry 21 gives it, the roles are read at the subscription, the row reads GAPS and the entry
    # goes on; So that the administrator sees what to give; As measured by the lines, the scope, the row and exit code 1.
    It 'S-RIGHT-2: an account that holds nothing reads eight lines MISSING, each with what gives it; the row reads GAPS' {
        $run = Invoke-HVRightsRun -Answers $script:AdminNew
        $run.Exit | Should -Be 1
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '0 of 8 lines are OK; MISSING: Z-1, Z-2, Z-3, Z-4, Z-5, Z-6, Z-7, Z-8'
        $said = 'FAIL Z-7 MISSING: not given\. Entry 21 gives it on the resource group\. It lets the account register a server ' +
            'with Azure Arc: needed by entry 27\.'
        (Get-RightsText) | Should -Match $said
        @($global:HVLines | Where-Object { $_ -eq 'INFO Where: the subscription Production (the resource group is not made yet).' }).Count | Should -Be 1
        @($global:HVWho.Asked | Where-Object { $_ -like "read $($script:Sub)/providers/Microsoft.Authorization/roleAssignments?*" }).Count | Should -Be 1
    }

    # Given an owner of the subscription, through a group; When step 20.4 runs; Then seven roles are OK as covered by
    # Owner, and the role for the secrets of the vault is MISSING, because it is a right on data that an owner does not
    # carry; So that the one role an owner lacks is found before the deployment; As measured by the lines.
    It 'S-RIGHT-3: an owner holds seven of the roles without their names; the role on the data of the vault is MISSING' {
        Add-HVHeldRole -Role 'Owner' -At $script:Sub -Type 'Group'
        Add-HVHeldRole -Role 'Reader' -At $script:Rg -Type 'Group'
        $run = Invoke-HVRightsRun -Answers $script:Admin
        $run.Rows[1].Detail | Should -Be '7 of 8 lines are OK; MISSING: Z-4'
        @($global:HVLines | Where-Object { $_ -eq 'OK Z-1 not given by name; its rights are covered by: Owner, Reader.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'OK Z-2 given on the resource group, through a group.' }).Count | Should -Be 1
        $said = 'FAIL Z-4 MISSING: not given, and not covered by Owner, Reader \(first right that is missing: ' +
            'Microsoft\.KeyVault/vaults/secrets/\* \(a right on data\)\)\.'
        (Get-RightsText) | Should -Match $said
    }

    # Given a contributor of the subscription; When step 20.4 runs; Then the two roles that let the account give roles
    # are MISSING, because a contributor may not write role assignments; So that "contributor" is never taken for
    # enough; As measured by the lines.
    It 'S-RIGHT-4: a contributor does not hold the roles that give roles: what is taken away from a role counts' {
        Add-HVHeldRole -Role 'Contributor' -At $script:Sub
        $run = Invoke-HVRightsRun -Answers $script:Admin
        $run.Rows[1].Detail | Should -Be '5 of 8 lines are OK; MISSING: Z-1, Z-3, Z-4'
        $said = 'FAIL Z-1 MISSING: not given, and not covered by Contributor \(first right that is missing: ' +
            'Microsoft\.Authorization/roleAssignments/write\)'
        (Get-RightsText) | Should -Match $said
        @($global:HVLines | Where-Object { $_ -eq 'OK Z-5 not given by name; its rights are covered by: Contributor.' }).Count | Should -Be 1
    }

    # Given Azure does not answer the reads; When step 20.4 runs; Then every line is NOT CHECKED and none is OK; So that
    # a failed read is never a yes; As measured by the lines and the row GAPS.
    It 'S-RIGHT-5: when Azure does not answer, every line is NOT CHECKED and none is OK' {
        $global:HVWho.RolesUnread = $true
        $run = Invoke-HVRightsRun -Answers $script:Admin
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '0 of 8 lines are OK; NOT CHECKED: Z-1, Z-2, Z-3, Z-4, Z-5, Z-6, Z-7, Z-8'
        (Get-RightsText) | Should -Match 'WARN Z-1 NOT CHECKED: it could not be read: Azure answered 403 to a read of roleAssignments\.'
        @($global:HVLines | Where-Object { $_ -like 'OK Z-*' }).Count | Should -Be 0
    }

    # Given the person who does the work sits at the console; When step 20.4 runs; Then the rights of the account that
    # signed in are read; So that a person can check their own rights; As measured by the account that Azure was asked for.
    It 'S-RIGHT-6: when the person who does the work sits at the console, the rights of the account that signed in are read' {
        $global:HVWho.Runs = 'CORP\consultant'
        $global:HVWho.SignsIn = 'consultant@partner.example'
        $global:HVWho.Tenant['consultant@partner.example'] = @{ Id = 'bbbbbbbb-0000-0000-0000-000000000007'; Enabled = $true; Kind = 'Guest' }
        $run = Invoke-HVRightsRun -Answers @('', '2', '1', '2', '1')
        $run.Rows[1].Result | Should -Be 'GAPS'
        @($global:HVLines | Where-Object { $_ -eq 'INFO The rights of consultant@partner.example are read.' }).Count | Should -Be 1
        @($global:HVWho.Asked | Where-Object { $_ -like "read *assignedTo('bbbbbbbb-0000-0000-0000-000000000007')" }).Count | Should -Be 1
    }

    # Given step 20.2 was left out; When the entry reaches step 20.4; Then it is left out with its reason and Azure is
    # not asked; So that no sign-in is used without step 20.2; As measured by the SKIP row and no read.
    It 'S-RIGHT-7: when step 20.2 did not run, step 20.4 is left out with its reason and asks Azure nothing' {
        Set-HVCanAsk $false
        $global:HVWho.Account = 'admin@corp.example'
        $run = Invoke-HVRightsRun -Answers @()
        $run.Rows[1].Result | Should -Be 'SKIP'
        $run.Rows[1].Detail | Should -Be 'step 20.2 did not run this time: it signs in to Azure and says whose rights are read'
        $global:HVWho.Asked.Count | Should -Be 0
    }

    # Given the account of the person who does the work is not found in the tenant, or the resource group cannot be
    # read; When step 20.4 runs; Then every line is NOT CHECKED with that reason, and the entry is not stopped; So that
    # "nothing could be read" is never shown as a missing role or as a failed step; As measured by the lines and the row.
    It 'S-RIGHT-9: an account that is not found, or a group that cannot be read, gives NOT CHECKED lines and does not stop the entry' {
        $global:HVWho.Runs = 'CORP\consultant'
        $global:HVWho.SignsIn = 'consultant@partner.example'
        $run = Invoke-HVRightsRun -Answers @('', '2', '1', '2', '1')
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '0 of 8 lines are OK; NOT CHECKED: Z-1, Z-2, Z-3, Z-4, Z-5, Z-6, Z-7, Z-8'
        (Get-RightsText) | Should -Match 'WARN Z-1 NOT CHECKED: the account consultant@partner\.example was not found in the tenant\.'
        @($global:HVWho.Asked | Where-Object { $_ -like 'read *roleAssignments*' }).Count | Should -Be 0
        # a tenant that could not be asked says nothing about the account: the reason is the failed read, not "not found"
        $global:HVWho.TenantUnread = $true
        $unread = Get-RightsStepAccount -Who @{ answeredBy = 'administrator'; worker = @{ azureAccount = 'helper@partner.example'; azureObjectId = '' } }
        $unread.Id | Should -Be ''
        $unread.Why | Should -Be 'the tenant could not be asked for the account helper@partner.example (Insufficient privileges)'
        $global:HVWho.TenantUnread = $false
        $file = @{ azure = @{ subscriptionId = '11111111-1111-1111-1111-111111111111'; resourceGroup = 'rg-azl-old'; region = 'eastus' } }
        Mock Get-AzResourceGroup { throw 'The token has expired' }
        $lines = @(Get-RightsStepLines -File $file -Account @{ Name = 'helper@partner.example'; Id = 'bbbbbbbb-0000-0000-0000-000000000002' })
        @($lines | Where-Object { $_.Result -eq 'NOT CHECKED' }).Count | Should -Be 8
        $lines[0].Found | Should -Be 'the resource group could not be read (it could not be read: The token has expired)'
    }

    # Given two patterns of rights; When one is held against the other; Then a wide one covers a narrow one and never
    # the other way round, without regard to capitals; So that "covered" is never claimed too soon; As measured by the
    # answers for each pair.
    It 'S-RIGHT-8: a pattern covers another only when it takes every name the other takes' {
        Test-ChapterTwoPatternCovers -Wide '*' -Narrow 'Microsoft.KeyVault/vaults/write' | Should -BeTrue
        Test-ChapterTwoPatternCovers -Wide 'Microsoft.KeyVault/*' -Narrow 'microsoft.keyvault/vaults/*' | Should -BeTrue
        Test-ChapterTwoPatternCovers -Wide '*/read' -Narrow 'Microsoft.KeyVault/vaults/read' | Should -BeTrue
        Test-ChapterTwoPatternCovers -Wide '*/read' -Narrow 'Microsoft.KeyVault/vaults/*' | Should -BeFalse
        Test-ChapterTwoPatternCovers -Wide 'Microsoft.KeyVault/vaults/read' -Narrow 'Microsoft.KeyVault/*' | Should -BeFalse
        Test-ChapterTwoPatternCovers -Wide 'Microsoft.KeyVault/vaults/read' -Narrow 'Microsoft.KeyVault/vaults/readX' | Should -BeFalse
        $set = @{ actions = @('*'); notActions = @('Microsoft.Authorization/*/Write') }
        Test-ChapterTwoSetAllows -Set $set -Pattern 'Microsoft.Authorization/roleAssignments/write' | Should -BeFalse
        Test-ChapterTwoSetAllows -Set $set -Pattern 'Microsoft.Authorization/*' | Should -BeFalse
        Test-ChapterTwoSetAllows -Set $set -Pattern 'Microsoft.Storage/storageAccounts/*' | Should -BeTrue
        Test-ChapterTwoSetAllows -Set $set -Pattern 'Microsoft.KeyVault/vaults/secrets/*' -Data | Should -BeFalse
        # two patterns that overlap without one covering the other: what is taken away cuts into the right, so it is not all there
        $cut = @{ actions = @('*'); notActions = @('*/write') }
        Test-ChapterTwoSetAllows -Set $cut -Pattern 'Microsoft.KeyVault/*' | Should -BeFalse
        Test-ChapterTwoSetAllows -Set $cut -Pattern 'Microsoft.KeyVault/vaults/read' | Should -BeTrue
        Test-ChapterTwoPatternsMeet -One '*/write' -Other 'Microsoft.KeyVault/*' | Should -BeTrue
        Test-ChapterTwoPatternsMeet -One 'Microsoft.Authorization/*/Write' -Other '*/read' | Should -BeFalse
        Test-ChapterTwoPatternsMeet -One 'Microsoft.Authorization/*/Delete' -Other 'Microsoft.HybridCompute/machines/*' | Should -BeFalse
        Test-ChapterTwoPatternsMeet -One 'Microsoft.Storage/storageAccounts/read' -Other 'Microsoft.Storage/*/write' | Should -BeFalse
    }
}
