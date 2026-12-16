# One person who is both (S-BOTH-1 to S-BOTH-4): the administrator who gives the rights is the person who does the
# work, with one account. Two accounts stay the rule and the safer way; this is the answer for a person who has one.
# Step 20.2 has a third answer for it, step 20.4 then reads the rights of that account, and entry 21 gives the same
# account only what it still lacks. The stand-in holds Azure and the directory: Helpers/Extra.Who.ps1,
# Extra.Subscription.ps1, Extra.Rights.ps1 and Extra.Give.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of a person who is both: the home tenant, the second subscription, the first group, "both", the first place.
    $script:Both = @('', '2', '1', '3', '1')
    $script:Own = 'admin@corp.example'
    $script:OwnId = 'bbbbbbbb-0000-0000-0000-000000000001'
    $script:Group = '/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-azl-old'
    function script:Get-BothText { return ($global:HVConsole -join "`n") }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'One account that gives the rights and does the work' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVGiveMocks
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-544', 'S-1-5-21-1-2-3-512') }
    }

    # Given an administrator at the console who does the work with the same account; When they give the third answer
    # of step 20.2; Then no account is typed, and the accounts of this window are written as the administrator's and as
    # the worker's; So that one person with one account is served; As measured by the parameters file, the list that
    # the step shows, and the questions that were not asked.
    It 'S-BOTH-1: the third answer of step 20.2 takes the accounts of this window for both people, and nothing is typed' {
        $run = Invoke-HVWhoOnly -Answers $script:Both
        $run.Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.who.answeredBy | Should -Be 'both'
        $file.who.worker.directoryAccount | Should -Be 'CORP\admin'
        $file.who.worker.azureAccount | Should -Be $script:Own
        $file.who.administrator.directoryAccount | Should -Be 'CORP\admin'
        $file.who.administrator.azureAccount | Should -Be $script:Own
        $text = Get-BothText
        $text | Should -Match '(?m)^     3\) Both: I give the rights and I do the work, with this one account$'
        $text | Should -Match '(?m)^Gives the rights\s+CORP\\admin; in Azure admin@corp\.example\s*$'
        $text | Should -Match '(?m)^Does the work \(the same account\)\s+CORP\\admin; in Azure admin@corp\.example\s*$'
        @($global:HVPrompts | Where-Object { $_ -like '*of the person who does the work*' }).Count | Should -Be 0
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given that answer, and an account that is an owner; When step 20.4 runs; Then the rights of the account that
    # signed in are read: seven roles are covered and the role for the secrets of the vault is missing; So that the
    # one account learns what it still lacks; As measured by the row, the account that is named and the id asked of Azure.
    It 'S-BOTH-2: step 20.4 reads the rights of that one account: an owner holds seven roles, the role for the secrets is missing' {
        Add-HVHeldRole -Role 'Owner' -At '/subscriptions/33333333-3333-3333-3333-333333333333'
        $run = Invoke-HVRightsRun -Answers $script:Both
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '7 of 8 lines are OK; MISSING: Z-4'
        @($global:HVLines | Where-Object { $_ -eq "INFO The rights of $($script:Own) are read." }).Count | Should -Be 1
        @($global:HVWho.Asked | Where-Object { $_ -like "read *assignedTo('$($script:OwnId)')*" }).Count | Should -BeGreaterThan 0
    }

    # Given step 20.2 said "both", and the account is an owner of the group; When entry 21 runs; Then step 21.1 shows
    # that the account that gives is the account that receives, and step 21.5 gives that account the one role it
    # lacks, after its own sign-in name was typed, and notes it; So that the person can do the work with one account;
    # As measured by the list of step 21.1, the question, the one change, the record and the rows.
    It 'S-BOTH-3: entry 21 gives that one account only what it lacks: the same account gives and receives, after its name was typed' {
        Set-HVGiveFile -By 'both' -Worker 'CORP\admin' -Azure $script:Own
        Add-HVHeldRole -Role 'Owner' -At $script:Group
        $run = Invoke-HVGrantRun -Answers @('', $script:Own)
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'one account gives the rights and does the work: it is there, enabled, and the account of this window'
        $text = Get-BothText
        $text | Should -Match '(?m)^Gives the rights \(you\)\s+CORP\\admin; in Azure admin@corp\.example\s*$'
        $text | Should -Match '(?m)^Receives the rights\s+the same account: you do the work yourself\s*$'
        $text | Should -Match '(?m)^  Give these 1 role\(s\) to admin@corp\.example\?$'
        $run.Rows[2].Result | Should -Be 'OK'
        $run.Rows[2].Detail | Should -Be '1 role(s) given now; the account holds every role: 8 of 8 lines are OK'
        @($global:HVWho.Changes) | Should -Be @("role Key Vault Secrets Officer to $($script:OwnId) (User) on rg-azl-old")
        $given = @(Get-HVGiven)
        $given.Count | Should -Be 1
        $given[0].to | Should -Be $script:Own
        $given[0].by | Should -Be $script:Own
    }

    # Given step 20.2 said "both" for an account, and this window runs, or is signed in to Azure, as another account;
    # When step 21.1 runs; Then it stops and says what to do, and nothing is given; So that "the same account" is never
    # claimed for two accounts; As measured by the FAIL sentence of each case and no change.
    It 'S-BOTH-4: when this window is not that one account, step 21.1 stops with what to do, and nothing is given' {
        Set-HVGiveFile -By 'both' -Worker 'CORP\helper' -Azure $script:Own
        $run = Invoke-HVGrantRun -Answers @('', $script:Own)
        $run.Exit | Should -Be 3
        $run.Rows[0].Result | Should -Be 'FAIL'
        $said = 'step 20\.2 named CORP\\helper as the one account of the work, and this window runs as another\. ' +
            'Start the wizard as that account and sign in as it, or answer step 20\.2 again'
        $run.Rows[0].Detail | Should -Match $said
        Reset-HVGive
        Set-HVGiveFile -By 'both' -Worker 'CORP\admin' -Azure 'helper@partner.example'
        $other = Invoke-HVGrantRun -Answers @('', 'helper@partner.example')
        $other.Rows[0].Result | Should -Be 'FAIL'
        $said = 'step 20\.2 named helper@partner\.example as the one account of the work, and this window is signed in as another\.'
        $other.Rows[0].Detail | Should -Match $said
        @($global:HVWho.Changes).Count | Should -Be 0
        @(Get-HVGiven).Count | Should -Be 0
    }
}
