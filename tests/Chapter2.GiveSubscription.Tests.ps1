# Entry 21 of chapter 2, step 21.4 for real: the subscription (S-GSUB-1 to S-GSUB-6). The step registers the resource
# providers that are missing and makes the resource group. It reads first, names exactly what it will do, asks, notes
# each thing in the record at once, and reads it back. The stand-in holds Azure: Helpers/Extra.Who.ps1,
# Extra.Subscription.ps1, Extra.Rights.ps1 and Extra.Give.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Helper = 'helper@partner.example'
    $script:Group = '/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-azl-old'
    function script:Get-GrantRoles { return @($global:HVWho.Changes | Where-Object { $_ -like 'role *' }) }
    function script:Get-GrantText { return ($global:HVConsole -join "`n") }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Entry 21, step 21.4: the subscription is made ready' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVGiveMocks
    }

    # Given a resource group that is not made and two providers that are not registered; When step 21.4 runs and the
    # administrator says yes; Then the question names exactly these things, both providers are registered, the group
    # is made in the region, and each is noted in the record; So that the person who does the work needs no right on
    # the subscription; As measured by the question, the three changes, the three rows of the record and the row.
    It 'S-GSUB-1: the question names what is to do; a yes registers the providers, makes the group and notes each in the record' {
        Set-HVGiveFile -New
        $global:HVWho.Providers['Microsoft.Insights'] = 'NotRegistered'
        $global:HVWho.Providers.Remove('Microsoft.Attestation')
        $run = Invoke-HVGrantRun -Answers @('', 'y') -Ids '21.1', '21.4'
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be 'the resource group rg-azl-new is there, in East US; every provider is registered'
        $text = Get-GrantText
        $text | Should -Match '(?m)^  Register 2 resource provider\(s\) and make the resource group rg-azl-new in East US\?$'
        $text | Should -Match '(?m)^  STEP 2/2  21\.4  The subscription  \[CHANGES AZURE\]$'
        $now = 'Now: not registered: Microsoft\.Attestation, Microsoft\.Insights\. The resource group rg-azl-new is not there\.'
        ($text -replace '\s+', ' ') | Should -Match $now
        $text | Should -Match 'Command: Register-AzResourceProvider <each>; New-AzResourceGroup -Name rg-azl-new -Location eastus'
        @($global:HVWho.Changes) | Should -Be @('register Microsoft.Attestation', 'register Microsoft.Insights', 'group rg-azl-new eastus')
        $given = @(Get-HVGiven)
        @($given | ForEach-Object { "$($_.what) $($_.name)" }) |
            Should -Be @('provider Microsoft.Attestation', 'provider Microsoft.Insights', 'resource group rg-azl-new')
        $given[2].id | Should -Be '/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-azl-new'
        @($given | Where-Object { $_.by -ne 'admin@corp.example' -or -not $_.at -or $_.where -notlike 'subscription Production*' }).Count | Should -Be 0
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given the same subscription; When the administrator does not say yes; Then nothing is registered, nothing is
    # made, no record is written, and the entry stops there; So that a question that is not answered with yes changes
    # nothing; As measured by no change, no record, the row STOP and the exit code 2.
    It 'S-GSUB-2: without a yes nothing is registered, nothing is made and no record is written; the entry stops there' {
        Set-HVGiveFile -New
        $global:HVWho.Providers['Microsoft.Insights'] = 'NotRegistered'
        $run = Invoke-HVGrantRun -Answers @('', '', $script:Helper)
        $run.Exit | Should -Be 2
        $run.Rows[1].Result | Should -Be 'STOP'
        $run.Rows[2].Result | Should -Be 'LEFT'
        @($global:HVWho.Changes).Count | Should -Be 0
        @(Get-HVGiven).Count | Should -Be 0
        $said = 'INFO 21.4 The subscription: not done, by your answer. Nothing was changed by this step.'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
    }

    # Given every provider registered and the group there; When step 21.4 runs; Then it asks nothing and changes
    # nothing, and its head claims no change; So that a step with nothing to do is no question to answer; As measured
    # by the one question of the run (the sign-in of step 21.1), no change, the head and the row.
    It 'S-GSUB-3: with every provider registered and the group there, the step asks nothing, changes nothing and says so' {
        Set-HVGiveFile
        $run = Invoke-HVGrantRun -Answers @('') -Ids '21.1', '21.4'
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be 'nothing to do: every provider is registered, and the resource group is there'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
        @($global:HVWho.Changes).Count | Should -Be 0
        $text = Get-GrantText
        $text | Should -Match '(?m)^  STEP 2/2  21\.4  The subscription$'
        ($text -replace '\s+', ' ') | Should -Match 'Now: every provider is registered\. The resource group rg-azl-old is there\.'
        $text | Should -Match 'Command: \(nothing to do\)'
        @(Get-HVGiven).Count | Should -Be 0
    }

    # Given a provider that Azure is still registering when the step reads back; When step 21.4 has run; Then its row
    # reads GAPS and names the provider, and the group is made; So that "registering" is never shown as registered;
    # As measured by the row, its text and the exit code 1.
    It 'S-GSUB-4: a provider that Azure is still registering reads GAPS, with its name; the group is made' {
        Set-HVGiveFile -New
        $global:HVWho.Providers['Microsoft.Insights'] = 'NotRegistered'
        $global:HVWho.RegistersAs = 'Registering'
        $run = Invoke-HVGrantRun -Answers @('', 'y') -Ids '21.1', '21.4'
        $run.Exit | Should -Be 1
        $run.Rows[1].Result | Should -Be 'GAPS'
        $said = 'the resource group rg-azl-new is there, in East US; Azure is still registering 1 provider(s): Microsoft.Insights. ' +
            'Step 20.3 reads them again'
        $run.Rows[1].Detail | Should -Be $said
        @($global:HVWho.Changes) | Should -Be @('register Microsoft.Insights', 'group rg-azl-new eastus')
    }

    # Given a group that step 20.2 took from the list and that is gone, or that lies in another region, or that cannot
    # be read; When step 21.4 is prepared; Then it fails with what to do and makes nothing; So that the wizard never
    # makes a group that the answers did not ask for; As measured by the FAIL sentence of each case and no change.
    It 'S-GSUB-5: a group that is gone, lies in another region or cannot be read is not made: the step says what to do' {
        $cases = @(
            @{ Do = { $global:HVWho.Groups = @($global:HVWho.Groups | Where-Object { $_.ResourceGroupName -ne 'rg-azl-old' }) }
                Says = 'it could not be prepared: rg-azl-old is not there any more: step 20\.2 chooses the group again' },
            @{ Do = { $global:HVWho.Groups[0].Location = 'westeurope' }
                Says = 'it could not be prepared: rg-azl-old lies in westeurope, not in East US: step 20\.2 chooses the group again' },
            @{ Do = { $global:HVWho.GroupsUnread = $true }
                Says = 'it could not be prepared: the resource group could not be read \(it could not be read: The token has expired\)' })
        Mock Get-AzResourceGroup {
            if ($global:HVWho.GroupsUnread) { throw 'The token has expired' }
            return @($global:HVWho.Groups)
        }
        foreach ($case in $cases) {
            Reset-HVGive; Set-HVGiveFile
            & $case.Do
            $run = Invoke-HVGrantRun -Answers @('', 'y') -Ids '21.1', '21.4'
            $run.Exit | Should -Be 3
            $run.Rows[1].Result | Should -Be 'FAIL'
            $run.Rows[1].Detail | Should -Match $case.Says
            @($global:HVWho.Changes).Count | Should -Be 0
        }
    }

    # Given Azure's own list of the groups is behind a group that was just made; When step 21.4 reads back; Then it
    # reads again until the group shows, and makes it only once; So that a slow list is no false failure and no second
    # change; As measured by the waits, the one change and the row.
    It 'S-GSUB-6: a list of Azure that is behind the new group is read again; the group is made once' {
        Set-HVGiveFile -New
        $global:HVWho.GroupReads = 0
        Mock Get-AzResourceGroup {
            $global:HVWho.GroupReads++
            return @($global:HVWho.Groups | Where-Object { $_.ResourceGroupName -ne 'rg-azl-new' -or $global:HVWho.GroupReads -ge 5 })
        }
        $run = Invoke-HVGrantRun -Answers @('', 'y') -Ids '21.1', '21.4'
        $run.Rows[1].Result | Should -Be 'OK'
        @($global:HVCalls | Where-Object { $_ -eq 'Start-Sleep:5' }).Count | Should -Be 2
        @($global:HVWho.Changes) | Should -Be @('group rg-azl-new eastus')
        Reset-HVGive; Set-HVGiveFile -New
        $global:HVWho.GroupReads = -99
        $never = Invoke-HVGrantRun -Answers @('', 'y', '') -Ids '21.1', '21.4'
        $never.Rows[1].Result | Should -Be 'FAIL'
        $never.Rows[1].Detail | Should -Match 'the step ran, but its result is not there: the resource group rg-azl-new is not there after the step'
        @(Get-HVGiven | ForEach-Object { "$($_.what) $($_.name)" }) | Should -Be @('resource group rg-azl-new')
    }
}
