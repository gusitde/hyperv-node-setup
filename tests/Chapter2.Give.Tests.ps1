# Entry 21 of chapter 2, its first two steps for real (S-GIVE-1 to S-GIVE-8). Entry 21 is the administrator's: one
# account, an administrator's, gives the rights to another account, no administrator, which does the work. Step 21.1
# takes the two accounts of that person from the parameters file and reads them again. Step 21.2 reads what the
# administrator may give, before anything is given. Both change nothing. The stand-in holds what Azure and the
# directory answer: Helpers/Extra.Who.ps1, Extra.Subscription.ps1 and Extra.Rights.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Get-GiveText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Entry 21: the two accounts, and what the administrator may give' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVWho
        Set-HVWhoAdministrator
        Set-HVSubscription
        Set-HVRights
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-544', 'S-1-5-21-1-2-3-512') }
        Mock Test-IsAdmin { $true }
    }

    # Given step 20.2 was answered by an administrator; When step 21.1 runs; Then it signs in, works in the subscription
    # of the file, and reads both accounts of the person who does the work again; So that rights go to accounts that
    # were just read; As measured by the row, the sign-in, the subscription that is set and the two reads.
    It 'S-GIVE-1: the administrator signs in, and the two accounts of the person who does the work are read again' {
        Set-HVGiveFile
        $run = Invoke-HVGiveRun -Answers @('')
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'both accounts of the person who does the work are there, enabled, and no administrators'
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^Gives the rights \(you\)\s+CORP\\admin; in Azure admin@corp\.example\s*$'
        $text | Should -Match '(?m)^Receives the rights\s+CORP\\helper; in Azure helper@partner\.example\s*$'
        @($global:HVWho.Calls | Where-Object { $_ -like 'Connect-AzAccount device=True scope=Process*' }).Count | Should -Be 1
        @($global:HVWho.Calls | Where-Object { $_ -eq 'Set-AzContext 11111111-1111-1111-1111-111111111111 Process' }).Count | Should -Be 1
    }

    # Given step 20.2 was not answered, or was answered by the person who does the work; When step 21.1 runs; Then it
    # stops with what to do and signs in nowhere; So that nobody gives rights to their own account; As measured by the
    # FAIL sentence and no sign-in.
    It 'S-GIVE-2: without the answers of step 20.2, or when the person who does the work gave them, the entry stops before a sign-in' {
        $none = Invoke-HVGiveRun -Answers @('')
        $none.Rows[0].Result | Should -Be 'FAIL'
        $none.Rows[0].Detail | Should -Match 'step 20\.2 has not said yet who does the work and where: choose entry 20 first'
        Set-HVGiveFile -By 'worker'
        $self = Invoke-HVGiveRun -Answers @('')
        $self.Rows[0].Result | Should -Be 'FAIL'
        $self.Rows[0].Detail | Should -Match "step 20\.2 was answered by the person who does the work\. This entry is the administrator's"
        @($global:HVWho.Calls | Where-Object { $_ -like 'Connect-AzAccount*' }).Count | Should -Be 0
    }

    # Given an account of the person who does the work that cannot receive rights; When step 21.1 reads it again; Then
    # it stops and says why; So that no right is given to an account that is gone, disabled, the administrator's own,
    # or an administrator of the directory; As measured by the FAIL sentence of each case.
    It 'S-GIVE-3: an account that is gone, disabled, the administrator''s own or an administrator of the directory receives nothing' {
        $cases = @(
            @{ Worker = 'CORP\nobody'; Azure = 'helper@partner.example'; Says = 'Active Directory has no account CORP\\nobody any more' },
            @{ Worker = 'gone'; Azure = 'helper@partner.example'; Says = 'the account gone is disabled in Active Directory' },
            @{ Worker = 'admin'; Azure = 'helper@partner.example'; Says = 'admin is the account that runs this wizard, your own' },
            @{ Worker = 'guarded'; Azure = 'helper@partner.example'; Says = 'guarded is an administrator of the directory \(a protected account\)' },
            @{ Worker = 'helper'; Azure = 'nobody@partner.example'; Says = 'the tenant has no account nobody@partner\.example' },
            @{ Worker = 'helper'; Azure = 'gone@corp.example'; Says = 'the account gone@corp\.example is disabled in the tenant' },
            @{ Worker = 'helper'; Azure = 'boss@corp.example'; Says = 'boss@corp\.example is the account that signed in here, your own' })
        foreach ($case in $cases) {
            [System.IO.File]::Delete((Get-ChapterTwoParametersPath))
            Set-HVGiveFile -Worker $case.Worker -Azure $case.Azure
            $global:HVWho.Account = ''
            $run = Invoke-HVGiveRun -Answers @('', '')
            $run.Rows[0].Result | Should -Be 'FAIL'
            $run.Rows[0].Detail | Should -Match $case.Says
        }
    }

    # Given an owner of the subscription who is an administrator of the domain and of this server; When step 21.2 runs;
    # Then five lines are OK; So that the giving can start; As measured by the table, the row, and the scope that Azure
    # was asked at.
    It 'S-GIVE-4: an owner who is an administrator of the domain and of this server may give all of it' {
        Set-HVGiveFile
        $run = Invoke-HVGiveRun -Answers @('')
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be 'you may give all of it: 5 of 5 lines are OK'
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^G-1\s+You may give roles in Azure\s+OK\s*$'
        $text | Should -Match '(?m)^G-4\s+You may give rights in Active Directory\s+OK\s*$'
        @($global:HVLines | Where-Object { $_ -eq 'OK G-1 you may, on the resource group rg-azl-old.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'OK G-2 the resource group is there: nothing to make.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'OK G-3 every provider is registered: nothing to register.' }).Count | Should -Be 1
        $at = 'read */resourceGroups/rg-azl-old/providers/Microsoft.Authorization/permissions?*'
        @($global:HVWho.Asked | Where-Object { $_ -like $at }).Count | Should -Be 1
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given an account that may only read the subscription, a group that is not made, and a provider that is not
    # registered; When step 21.2 runs; Then the three lines about Azure are MISSING, each with who can; So that an
    # administrator who cannot give learns it before the first change; As measured by the lines and the row GAPS.
    It 'S-GIVE-5: an account that may only read cannot give roles, make the group or register a provider: each line says who can' {
        Set-HVGiveFile -New
        $global:HVWho.Own = @(@{ actions = @('*/read') })
        $global:HVWho.Providers['Microsoft.Insights'] = 'NotRegistered'
        $run = Invoke-HVGiveRun -Answers @('')
        $run.Exit | Should -Be 1
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '2 of 5 lines are OK; MISSING: G-1, G-2, G-3'
        $said = 'FAIL G-1 MISSING: you may not, on the subscription Production \(the right Microsoft\.Authorization/roleAssignments/write is not yours\)\. ' +
            'An owner or a user access administrator of the subscription can\.'
        (Get-GiveText) | Should -Match $said
        $said = 'FAIL G-3 MISSING: you may not, on the subscription Production \(the right Microsoft\.Insights/register/action is not yours\)'
        (Get-GiveText) | Should -Match $said
        $at = 'read /subscriptions/11111111-1111-1111-1111-111111111111/providers/Microsoft.Authorization/permissions?*'
        @($global:HVWho.Asked | Where-Object { $_ -like $at }).Count | Should -Be 1
    }

    # Given Azure does not answer; When step 21.2 runs; Then the three lines about Azure are NOT CHECKED and the lines
    # about the directory and the server are still read; So that a failed read is never a yes; As measured by the row.
    It 'S-GIVE-6: when Azure does not answer, its three lines are NOT CHECKED and the other two are still read' {
        Set-HVGiveFile
        $global:HVWho.RolesUnread = $true
        $run = Invoke-HVGiveRun -Answers @('')
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '2 of 5 lines are OK; NOT CHECKED: G-1, G-2, G-3'
        @($global:HVLines | Where-Object { $_ -like 'OK G-[123] *' }).Count | Should -Be 0
    }

    # Given an account that is no administrator of the domain, in a session that is not elevated; When step 21.2 runs;
    # Then the line about the directory is NOT CHECKED with what to do, and the line about the server is MISSING; So
    # that the wizard never claims a right in the directory it did not read; As measured by the two lines.
    It 'S-GIVE-7: no administrator of the domain reads NOT CHECKED for the directory; a session that is not elevated reads MISSING' {
        Set-HVGiveFile
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
        Mock Test-IsAdmin { $false }
        $run = Invoke-HVGiveRun -Answers @('')
        $run.Rows[1].Detail | Should -Be '3 of 5 lines are OK; MISSING: G-5; NOT CHECKED: G-4'
        $said = 'WARN G-4 NOT CHECKED: you are no administrator of the domain: it cannot be read without trying\. ' +
            'A domain administrator runs this entry'
        (Get-GiveText) | Should -Match $said
        (Get-GiveText) | Should -Match 'FAIL G-5 MISSING: this session does not run as an administrator\.'
    }

    # Given a session that cannot ask; When entry 21 is shown; Then steps 21.1 and 21.2 are left out with their reasons,
    # and the head of the entry names them as its real steps; So that nobody takes a dry step for a real one; As
    # measured by the two SKIP rows and the head line.
    It 'S-GIVE-8: in a session that cannot ask both steps are left out; the entry names them as its real steps' {
        Set-HVGiveFile
        Set-HVCanAsk $false
        $run = Invoke-HVGiveRun -Answers @()
        $run.Rows[0].Result | Should -Be 'SKIP'
        $run.Rows[1].Result | Should -Be 'SKIP'
        $run.Rows[1].Detail | Should -Be 'step 21.1 did not run this time: it signs in to Azure and reads the two accounts'
        $null = Invoke-ChapterTwoEntry -Key 21
        @(Get-HVLineMatch '^WARN IN THIS VERSION steps 21\.1 and 21\.2 do their work for real, each after its own questions\.').Count | Should -Be 1
    }
}
