# Step 20.3 of chapter 2 for real (S-SUB-1 to S-SUB-8): the Azure subscription. With the sign-in and the choices of step
# 20.2 it reads whether the subscription is ready for a new Azure Local system: six lines, each OK, MISSING or NOT
# CHECKED. It changes nothing. A line that is not OK does not stop the entry, and the row of the step then reads GAPS,
# never OK. The stand-in holds what Azure answers: Helpers/Extra.Who.ps1 and Helpers/Extra.Subscription.ps1.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of step 20.2: the home tenant, the subscription Production, the group that is there, "the person who
    # does the work", the first place. And the same with a new resource group, named rg-azl-new.
    $script:Plain = @('', '2', '1', '2', '1')
    $script:NewGroup = @('', '2', '2', 'rg-azl-new', '2', '1')
    # The lines that the wizard wrote, as one text: a long line is broken at a space, and a sentence may span two.
    function script:Get-SubText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 20.3: the Azure subscription' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVWho
        Set-HVSubscription
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
    }

    # Given a subscription that is ready, and step 20.2 answered; When step 20.3 runs; Then it reads six lines, all OK,
    # and asks nothing; So that the work can start in Azure; As measured by the table, the six OK lines and the row OK.
    It 'S-SUB-1: a subscription that is ready reads six lines OK, asks nothing, and its row is OK' {
        $run = Invoke-HVSubscriptionRun -Answers $script:Plain
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '6 of 6 lines are OK'
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^A-1\s+The subscription is enabled\s+OK\s*$'
        $text | Should -Match '(?m)^A-2\s+The 13 resource providers are registered\s+OK\s*$'
        $text | Should -Match '(?m)^A-3\s+East US takes Azure Local\s+OK\s*$'
        $text | Should -Match '(?m)^A-6\s+No lock refuses new resources\s+OK\s*$'
        @($global:HVLines | Where-Object { $_ -eq 'OK A-1 Production is enabled, in the tenant that was named.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'OK A-2 13 of 13 are registered.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'OK A-4 rg-azl-old is there, in East US.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'OK A-5 Azure refuses none of the 7 kinds of resource in East US.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'OK checked: 6 of 6 lines are OK' }).Count | Should -Be 1
        # the group is there: its policies and its locks are asked at the group, and every kind of resource is asked once
        @($global:HVWho.Asked | Where-Object { $_ -like 'policies /subscriptions/*/resourceGroups/rg-azl-old/providers/*' }).Count | Should -Be 7
        @($global:HVWho.Asked | Where-Object { $_ -eq 'locks rg-azl-old' }).Count | Should -Be 1
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given a provider that is not registered; When step 20.3 runs; Then its line is MISSING, names the provider and says
    # that entry 21 registers it, the row reads GAPS, and the entry is not stopped; So that the scan reads everything
    # and a gap never shows as OK; As measured by the line, the row, the exit code 1 and the totals of the table.
    It 'S-SUB-2: a provider that is not registered is MISSING with what gives it; the row reads GAPS and the entry goes on' {
        $global:HVWho.Providers['Microsoft.Insights'] = 'NotRegistered'
        $global:HVWho.Providers.Remove('Microsoft.Attestation')
        $run = Invoke-HVSubscriptionRun -Answers $script:Plain
        $run.Exit | Should -Be 1
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '5 of 6 lines are OK; MISSING: A-2'
        $said = @(Get-HVLineMatch '^FAIL A-2 MISSING: 2 of 13 are not registered: Microsoft\.Attestation, Microsoft\.Insights\. Entry 21$')
        $said.Count | Should -Be 1
        @(Get-HVLineMatch '^ registers them: an owner or a contributor of the subscription does that once\.$').Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'WARN checked: 5 of 6 lines are OK; MISSING: A-2' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -like 'OK checked: 5 of 6*' }).Count | Should -Be 0
        Write-FlowSummary -Title 'Entry 20' -Rows $run.Rows
        ($global:HVConsole -join "`n") | Should -Match 'totals: 1 done, 0 failed, 0 not done; 1 with gaps \(a line is missing or was not checked\)'
    }

    # Given a region that Azure does not list for Azure Local, and a group that step 20.2 took from the list and that
    # is gone; When step 20.3 runs; Then both lines are MISSING; and Given a new group whose name is free; Then its line
    # is OK and the policies and locks are asked at the subscription; So that a wrong place is found before any work;
    # As measured by the lines and the scopes that were asked.
    It 'S-SUB-3: a region that Azure does not list, or a group that is gone, is MISSING; a new group with a free name is OK' {
        $global:HVWho.Places = @('West Europe', 'UK South')
        $first = Invoke-HVSubscriptionRun -Answers $script:Plain
        $first.Rows[1].Detail | Should -Be '5 of 6 lines are OK; MISSING: A-3'
        @(Get-HVLineMatch '^FAIL A-3 MISSING: Azure lists 2 places for Azure Local, and not this one\.').Count | Should -Be 1
        $global:HVWho.Places = @('East US')
        $global:HVWho.Account = ''
        $global:HVWho.Asked.Clear()
        (Invoke-HVSubscriptionRun -Answers $script:NewGroup).Rows[1].Result | Should -Be 'OK'
        @($global:HVLines | Where-Object { $_ -eq 'OK A-4 the name rg-azl-new is free: entry 21 makes the group.' }).Count | Should -Be 1
        @($global:HVWho.Asked | Where-Object { $_ -like 'policies /subscriptions/11111111-1111-1111-1111-111111111111/providers/*' }).Count | Should -Be 7
        @($global:HVWho.Asked | Where-Object { $_ -like 'locks ?*' }).Count | Should -Be 0
        $global:HVWho.Account = ''
        $global:HVWho.Groups = @($global:HVWho.Groups | Where-Object { $_.ResourceGroupName -ne 'rg-azl-old' })
        $azure = @{ subscriptionId = '11111111-1111-1111-1111-111111111111'; region = 'eastus'; regionText = 'East US'; resourceGroup = 'rg-azl-old'
            resourceGroupIsNew = $false }
        $gone = Get-SubscriptionLineGroup -Azure $azure
        $gone.Line.Result | Should -Be 'MISSING'
        $gone.Line.Found | Should -Be 'rg-azl-old is not there any more'
        $azure.resourceGroup = 'rg-west'
        (Get-SubscriptionLineGroup -Azure $azure).Line.Found | Should -Be 'rg-west lies in westeurope, not in East US'
        # a read of the groups that fails is never taken for "the name is free"
        Mock Get-AzResourceGroup { throw 'The token has expired' }
        $azure.resourceGroup = 'rg-azl-new'
        $azure.resourceGroupIsNew = $true
        $unread = Get-SubscriptionLineGroup -Azure $azure
        $unread.Line.Result | Should -Be 'NOT CHECKED'
        $unread.Line.Found | Should -Be 'it could not be read: The token has expired'
    }

    # Given a policy that refuses a kind of resource of the deployment; When step 20.3 runs; Then the line is MISSING and
    # names the kind and the assignment; and Given Azure does not answer the question; Then the line is NOT CHECKED and
    # never OK; So that a refusal is known before a server is erased; As measured by the lines and the row GAPS.
    It 'S-SUB-4: a policy that refuses a resource of the deployment is MISSING and named; a question that Azure does not answer is NOT CHECKED' {
        $global:HVWho.Refusals['Microsoft.KeyVault/vaults'] = '/subscriptions/1/providers/Microsoft.Authorization/policyAssignments/no-vaults'
        $run = Invoke-HVSubscriptionRun -Answers $script:Plain
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '5 of 6 lines are OK; MISSING: A-5'
        (Get-SubText) | Should -Match 'FAIL A-5 MISSING: a policy refuses: Microsoft\.KeyVault/vaults \(by the assignment no-vaults\)\. The owner of the policy'
        # a policy that refuses unless a tag is set refuses too: nobody can set a tag on what the deployment makes itself
        $global:HVWho.Refusals = @{}
        $global:HVWho.Demands['Microsoft.ResourceConnector/appliances'] = '/subscriptions/1/providers/Microsoft.Authorization/policyAssignments/tag-it'
        $global:HVWho.Account = ''
        (Invoke-HVSubscriptionRun -Answers $script:Plain).Rows[1].Detail | Should -Be '5 of 6 lines are OK; MISSING: A-5'
        (Get-SubText) | Should -Match 'a policy refuses: Microsoft\.ResourceConnector/appliances \(by the assignment tag-it: tags\.owner is required\)'
        $global:HVWho.Demands = @{}
        $global:HVWho.PolicyStatus = 403
        $global:HVWho.Account = ''
        $run = Invoke-HVSubscriptionRun -Answers $script:Plain
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '5 of 6 lines are OK; NOT CHECKED: A-5'
        (Get-SubText) | Should -Match 'WARN A-5 NOT CHECKED: it could not be read: Azure answered 403 to the question about its policies\. Read it again'
        (Get-SubText) | Should -Not -Match 'OK A-5 '
        ($global:HVConsole -join "`n") | Should -Match '(?m)^A-5\s+No policy refuses the resources of a deployment\s+NOT CHECKED\s*$'
    }

    # Given a read-only lock on the resource group; When step 20.3 runs; Then the line is MISSING and names the lock; and
    # Given a lock that refuses deletes only; Then the line is OK and names it; So that a lock stops no deployment
    # half way; As measured by the lines.
    It 'S-SUB-5: a read-only lock is MISSING and named; a lock that refuses deletes only is named and OK' {
        $global:HVWho.Locks = @(@{ Name = 'freeze'; Level = 'ReadOnly'; Group = 'rg-azl-old' })
        $run = Invoke-HVSubscriptionRun -Answers $script:Plain
        $run.Rows[1].Detail | Should -Be '5 of 6 lines are OK; MISSING: A-6'
        (Get-SubText) | Should -Match 'FAIL A-6 MISSING: a read-only lock is set: freeze\. The owner of the subscription takes the lock off'
        $global:HVWho.Locks = @(@{ Name = 'keep'; Level = 'CanNotDelete'; Group = '' })
        $global:HVWho.Account = ''
        (Invoke-HVSubscriptionRun -Answers $script:Plain).Rows[1].Result | Should -Be 'OK'
        @(Get-HVLineMatch '^OK A-6 1 lock\(s\) that refuse deletes only \(keep\): new resources are taken\.$').Count | Should -Be 1
    }

    # Given a session that cannot ask, so that step 20.2 is left out; When the entry reaches step 20.3; Then it is left
    # out with its reason and Azure is not asked; So that a sign-in that happens to be on the server is never used
    # without step 20.2; As measured by the SKIP row, its sentence and no call to Azure.
    It 'S-SUB-6: when step 20.2 did not run, step 20.3 is left out with its reason and asks Azure nothing' {
        Set-HVCanAsk $false
        $global:HVWho.Account = 'consultant@partner.example'
        $run = Invoke-HVSubscriptionRun -Answers @()
        $run.Rows[1].Result | Should -Be 'SKIP'
        $run.Rows[1].Detail | Should -Be 'step 20.2 did not run this time: it signs in to Azure and says which subscription is read'
        $global:HVWho.Asked.Count | Should -Be 0
    }

    # Given a subscription that the account does not see any more, or one that is disabled; When its line is read; Then
    # it is MISSING with what to do; and Given the read fails; Then it is NOT CHECKED; So that "gone" and "not read"
    # are never mixed up; As measured by the three lines.
    It 'S-SUB-8: a subscription that the account does not see any more, or a disabled one, is MISSING; a read that fails is NOT CHECKED' {
        $tenant = 'aaaaaaaa-0000-0000-0000-000000000001'
        $gone = Get-SubscriptionLineEnabled -Azure @{ subscriptionId = '99999999-9999-9999-9999-999999999999'; tenantId = $tenant }
        $gone.Result | Should -Be 'MISSING'
        $gone.Found | Should -Be 'the account does not see it any more'
        $off = Get-SubscriptionLineEnabled -Azure @{ subscriptionId = '22222222-2222-2222-2222-222222222222'; tenantId = $tenant }
        $off.Result | Should -Be 'MISSING'
        $off.Found | Should -Be 'Old one is Disabled'
        Mock Get-AzSubscription { throw 'The token has expired' }
        $unread = Get-SubscriptionLineEnabled -Azure @{ subscriptionId = '11111111-1111-1111-1111-111111111111'; tenantId = $tenant }
        $unread.Result | Should -Be 'NOT CHECKED'
        $unread.Found | Should -Be 'it could not be read: The token has expired'
    }

    # Given the entry as the wizard shows it; When its head and its list are written; Then they name the three real
    # steps; So that nobody takes a dry step for a real one; As measured by the head line and the title of the table.
    It 'S-SUB-7: the entry names step 20.3 among its real steps, and says of it that it reads' {
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 20
        @(Get-HVLineMatch '^WARN IN THIS VERSION steps 20\.1, 20\.2, 20\.3.* do their work for real, each after its own questions\.').Count | Should -Be 1
        ($global:HVConsole -join "`n") | Should -Match 'Entry 20 - Requirements and rights\s+\(steps 20\.1, 20\.2, 20\.3.* real, the others a dry run\)'
        @($global:HVLines | Where-Object { $_ -eq 'INFO 20.3 The Azure subscription (real in this version): it reads' }).Count | Should -Be 1
    }
}
