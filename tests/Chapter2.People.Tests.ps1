# The two people of step 20.2 (S-PEOPLE-1 to S-PEOPLE-4): the administrator, who gives the rights, and the person who
# does the work, on an account that is no administrator. As a rule they are two accounts. Here an administrator sits at the
# console: they say so, and name the two accounts of the other person, in Active Directory and in Azure. The stand-in
# holds Azure and the directory as lists: Helpers/Extra.Who.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of an administrator: the home tenant, the second subscription, the first group, "the administrator",
    # the two accounts of the person who does the work, the first place.
    $script:Admin = @('', '2', '1', '1', 'CORP\helper', 'helper@partner.example', '1')
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 20.2: the two people of the work' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVWho
        Set-HVWhoAdministrator
        Install-HVWhoMocks
    }

    # Given an administrator at the console, signed in to Azure; When they say so and name the two accounts of the person
    # who does the work; Then each is read where it lives and both people are written; So that entry 21 knows who gives
    # and who receives; As measured by the sections who.worker and who.administrator of the parameters file.
    It 'S-PEOPLE-1: an administrator names the two accounts of the person who does the work: each is read, and both people are written' {
        $run = Invoke-HVWhoOnly -Answers $script:Admin
        $run.Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.who.answeredBy | Should -Be 'administrator'
        $file.who.worker.directoryAccount | Should -Be 'CORP\helper'
        $file.who.worker.azureAccount | Should -Be 'helper@partner.example'
        $file.who.worker.azureObjectId | Should -Be 'bbbbbbbb-0000-0000-0000-000000000002'
        $file.who.administrator.directoryAccount | Should -Be 'CORP\admin'
        $file.who.administrator.azureAccount | Should -Be 'admin@corp.example'
        @(Get-HVConsoleMatch 'Who are you in this work\?').Count | Should -Be 1
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^Gives the rights\s+CORP\\admin; in Azure admin@corp\.example\s*$'
        $text | Should -Match '(?m)^Does the work\s+CORP\\helper; in Azure helper@partner\.example\s*$'
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
        $text | Should -Match '(?m)^     1\) The administrator: I give the rights, and another account does the work$'
        $text | Should -Match '(?m)^     2\) The person who does the work: this is my account, and an administrator gives it the rights$'
    }

    # Given an administrator; When the account they name is not there, is disabled or is not named, in the directory or in
    # the tenant; Then the step stops with the sentence; So that no right is ever planned for an account that cannot use
    # it; As measured by the FAIL row and the parameters file that is not there.
    It 'S-PEOPLE-2: an account that is not there or is disabled, in Active Directory or in the tenant, cannot do the work: nothing is written' {
        $cases = @(
            @{ Answers = @('CORP\nobody', ''); Says = 'Active Directory has no account CORP\\nobody' },
            @{ Answers = @('gone', ''); Says = 'the account gone is disabled in Active Directory' },
            @{ Answers = @('', ''); Says = 'the account in Active Directory of the person who does the work was not named' },
            @{ Answers = @('helper', 'not an address', ''); Says = "'not an address' is no sign-in name of Azure" },
            @{ Answers = @('helper', 'nobody@partner.example', ''); Says = 'the tenant has no account nobody@partner\.example: a guest is invited first' },
            @{ Answers = @('helper', 'gone@corp.example', ''); Says = 'the account gone@corp\.example is disabled in the tenant' })
        foreach ($case in $cases) {
            $global:HVWho.Account = ''
            $run = Invoke-HVWhoOnly -Answers (@('', '2', '1', '1') + @($case.Answers))
            $run.Rows[0].Result | Should -Be 'FAIL'
            $run.Rows[0].Detail | Should -Match $case.Says
        }
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }

    # Given an administrator; When they name their own account as the person who does the work, in any way of writing it
    # (in Azure also by a mail address of the account); Then the step refuses it; So that the rights are never given by
    # and to one account; As measured by the sentence of the FAIL row, for the directory and for Azure, and the
    # parameters file that is not there.
    It 'S-PEOPLE-3: the person who does the work is never the administrator: the own account is refused, however it is typed' {
        foreach ($typed in @('CORP\admin', 'admin', 'admin@corp.example')) {
            $global:HVWho.Account = ''
            $run = Invoke-HVWhoOnly -Answers @('', '2', '1', '1', $typed, '')
            $run.Rows[0].Result | Should -Be 'FAIL'
            $run.Rows[0].Detail | Should -Match 'is the account that runs this wizard, your own: the person who does the work has another account'
        }
        $global:HVWho.Account = ''
        $run = Invoke-HVWhoOnly -Answers @('', '2', '1', '1', 'helper', 'ADMIN@corp.example', '')
        $run.Rows[0].Detail | Should -Match 'ADMIN@corp\.example is the account that signed in here, your own: the person who does the work has another'
        # a mail address of the own account is the own account: the id in the tenant tells, not the name that was typed
        $global:HVWho.Account = ''
        $run = Invoke-HVWhoOnly -Answers @('', '2', '1', '1', 'helper', 'boss@corp.example', '')
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'boss@corp\.example is the account that signed in here, your own: the person who does the work has another'
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }

    # Given an administrator who may not read the users of the tenant; When they name the account in Azure; Then it is
    # taken as typed and that is said; and Given nobody says who they are; Then nothing is written; So that the step
    # never guesses a role; As measured by the INFO line, the empty id, and the FAIL row.
    It 'S-PEOPLE-4: a tenant that cannot be asked takes the name as typed and says so; when nobody says who they are, nothing is written' {
        $global:HVWho.TenantUnread = $true
        (Invoke-HVWhoOnly -Answers $script:Admin).Rows[0].Result | Should -Be 'OK'
        $told = 'INFO The tenant could not be asked for helper@partner.example (Insufficient privileges): the name is taken as typed.'
        @($global:HVLines | Where-Object { $_ -eq $told }).Count | Should -Be 1
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.who.worker.azureAccount | Should -Be 'helper@partner.example'
        $file.who.worker.azureObjectId | Should -Be ''
        [System.IO.File]::Delete((Get-ChapterTwoParametersPath))
        $global:HVWho.Account = ''
        $run = Invoke-HVWhoOnly -Answers @('', '2', '1', '', '', '', '', '')
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'it was not said who sits at this console'
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }
}
