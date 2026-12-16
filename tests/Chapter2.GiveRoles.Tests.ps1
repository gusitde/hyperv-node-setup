# Entry 21 of chapter 2, step 21.5 for real: rights in Azure (S-GROLE-1 to S-GROLE-7). The step gives the account of the
# person who does the work the roles that it does not hold, on the resource group of the new cluster. It reads first,
# lists what it will give, asks for the sign-in name of the account, notes each role in the record at once, and reads
# all of them back. The stand-in holds Azure: Helpers/Extra.Who.ps1, Extra.Subscription.ps1, Extra.Rights.ps1 and
# Extra.Give.ps1. Fictional names only. ASCII only.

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

Describe 'Entry 21, step 21.5: the roles are given' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVGiveMocks
    }

    # Given an account that holds none of the eight roles, on a group that is there; When step 21.5 runs and the
    # sign-in name of the account is typed; Then the eight roles are listed with what each lets the account do, each
    # is given on the group to that account and noted in the record with the id that Azure gave, and the eight lines
    # are read back as OK; So that the giving is validated, not taken on trust; As measured by the question, the
    # typed word, the eight changes, the eight rows of the record, the lines and the row.
    It 'S-GROLE-1: the typed sign-in name gives the eight roles on the group, notes each in the record, and reads all of them back' {
        Set-HVGiveFile
        $run = Invoke-HVGrantRun -Answers @('', $script:Helper)
        $run.Exit | Should -Be 0
        $run.Rows[2].Result | Should -Be 'OK'
        $run.Rows[2].Detail | Should -Be '8 role(s) given now; the account holds every role: 8 of 8 lines are OK'
        $text = Get-GrantText
        $text | Should -Match '(?m)^  Give these 8 role\(s\) to helper@partner\.example\?$'
        @($global:HVPrompts | Where-Object { $_ -eq "  Type the account's sign-in name to do it (anything else: not done)" }).Count | Should -Be 1
        $text | Should -Match 'To give now, on the resource group rg-azl-old, and nowhere else:'
        $text | Should -Match '- Key Vault Secrets Officer: write and read the secrets in the vault'
        $text | Should -Match 'Command: New-AzRoleAssignment -RoleDefinitionName <each> -ResourceGroupName rg-azl-old'
        $roles = @(Get-GrantRoles)
        $roles.Count | Should -Be 8
        @($roles | Where-Object { $_ -notlike 'role * to bbbbbbbb-0000-0000-0000-000000000002 (User) on rg-azl-old' }).Count | Should -Be 0
        $given = @(Get-HVGiven)
        @($given | ForEach-Object { "$($_.name)" }) | Should -Be @($script:ChapterTwoRoles | ForEach-Object { $_.Name })
        @($given | Where-Object { $_.what -ne 'role' -or $_.to -ne $script:Helper -or $_.by -ne 'admin@corp.example' }).Count | Should -Be 0
        @($given | Where-Object { $_.id -notlike "$($script:Group)/providers/Microsoft.Authorization/roleAssignments/id-*" }).Count | Should -Be 0
        $where = 'resource group rg-azl-old of the subscription Production (11111111-1111-1111-1111-111111111111)'
        @($given | Where-Object { $_.where -ne $where }).Count | Should -Be 0
        $text | Should -Match '(?m)^Z-4\s+Key Vault Secrets Officer\s+OK\s*$'
        @($global:HVLines | Where-Object { $_ -eq 'OK given: Azure Stack HCI Administrator' }).Count | Should -Be 1
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given the same account; When another word is typed (yes, or the administrator's own name), or nothing; Then no
    # role is given, no record is written and the entry stops; So that the wrong account cannot be meant; As measured
    # by no change, no record and the row STOP for each word.
    It 'S-GROLE-2: any other typed word (yes, the administrator''s own name, nothing) gives no role and writes no record' {
        foreach ($word in @('yes', 'admin@corp.example', '')) {
            Reset-HVGive; Set-HVGiveFile
            $run = Invoke-HVGrantRun -Answers @('', $word)
            $run.Exit | Should -Be 2
            $run.Rows[2].Result | Should -Be 'STOP'
            @($global:HVWho.Changes).Count | Should -Be 0
            @(Get-HVGiven).Count | Should -Be 0
        }
    }

    # Given an account that is an owner of the group (its rights cover seven of the roles, and not the one that works
    # with the secrets of the vault); When step 21.5 runs; Then only that one role is given; and Given an account that
    # holds every role; Then nothing is asked and nothing is given; So that no more is given than is missing; As
    # measured by the question, the one change, the rows and the questions that were asked.
    It 'S-GROLE-3: only what is missing is given: an owner of the group gets the one role that its rights do not cover' {
        Set-HVGiveFile
        Add-HVHeldRole -Role 'Owner' -At $script:Group
        $run = Invoke-HVGrantRun -Answers @('', $script:Helper)
        $run.Rows[2].Result | Should -Be 'OK'
        $run.Rows[2].Detail | Should -Be '1 role(s) given now; the account holds every role: 8 of 8 lines are OK'
        (Get-GrantText) | Should -Match '(?m)^  Give these 1 role\(s\) to helper@partner\.example\?$'
        @(Get-GrantRoles) | Should -Be @('role Key Vault Secrets Officer to bbbbbbbb-0000-0000-0000-000000000002 (User) on rg-azl-old')
        $global:HVConsole.Clear(); $global:HVCalls.Clear(); $global:HVWho.Changes.Clear(); $global:HVWho.Account = ''
        $again = Invoke-HVGrantRun -Answers @('')
        $again.Rows[2].Result | Should -Be 'OK'
        $again.Rows[2].Detail | Should -Be 'nothing to give; the account holds every role: 8 of 8 lines are OK'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
        @($global:HVWho.Changes).Count | Should -Be 0
        (Get-GrantText) | Should -Match '(?m)^  STEP 3/3  21\.5  Rights in Azure$'
        $now = 'Now: helper@partner\.example holds every role on the resource group rg-azl-old\. Nothing to give\.'
        ((Get-GrantText) -replace '\s+', ' ') | Should -Match $now
    }

    # Given Azure refuses the fifth role; When step 21.5 runs; Then the step fails with the role and the reason, and
    # the four roles that were given are in the record; and When the step is tried again; Then only the four that are
    # still missing are given; So that a failure in the middle loses no record and gives nothing twice; As measured
    # by the FAIL line, the record after the failure, and the eight changes without a double after the second try.
    It 'S-GROLE-4: a role that Azure refuses fails the step, what was given stays in the record, and a second try gives only the rest' {
        Set-HVGiveFile
        $global:HVWho.RoleFails = 'Key Vault Contributor'
        $run = Invoke-HVGrantRun -Answers @('', $script:Helper, '')
        $run.Exit | Should -Be 3
        $run.Rows[2].Result | Should -Be 'FAIL'
        $run.Rows[2].Detail | Should -Be 'the role Key Vault Contributor was not given: The client is not allowed to do this'
        @(Get-GrantRoles).Count | Should -Be 4
        @(Get-HVGiven | ForEach-Object { "$($_.name)" }) | Should -Be @($script:ChapterTwoRoles[0..3] | ForEach-Object { $_.Name })
        Reset-HVGive; Set-HVGiveFile
        $global:HVWho.RoleFails = 'Key Vault Contributor'
        $again = Invoke-HVGrantRun -Answers @('', $script:Helper, 'r')
        $again.Rows[2].Result | Should -Be 'OK'
        $again.Rows[2].Detail | Should -Be '8 role(s) given now; the account holds every role: 8 of 8 lines are OK'
        $roles = @(Get-GrantRoles)
        $roles.Count | Should -Be 8
        @($roles | Sort-Object -Unique).Count | Should -Be 8
        @(Get-HVGiven).Count | Should -Be 8
    }

    # Given a record that is there and cannot be read, or that another server wrote; When a step that gives runs; Then
    # it fails before its first change and says what to do; So that nothing is given that could not be noted; As
    # measured by the FAIL sentence, no change, and the record as it was.
    It 'S-GROLE-5: a record that cannot be read, or that another server wrote, stops the step before anything is given' {
        Set-HVGiveFile
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.rights-given.json'
        [System.IO.File]::WriteAllText($path, '{ this is not what the wizard wrote')
        $run = Invoke-HVGrantRun -Answers @('', $script:Helper, '')
        $run.Rows[2].Result | Should -Be 'FAIL'
        $run.Rows[2].Detail | Should -Match 'the record of the rights .*HyperV-Node\.rights-given\.json cannot be read'
        $run.Rows[2].Detail | Should -Match 'It is never written over: move it away, or put a good copy in its place, then choose the entry again\.'
        @($global:HVWho.Changes).Count | Should -Be 0
        [System.IO.File]::ReadAllText($path) | Should -Be '{ this is not what the wizard wrote'
        [System.IO.File]::WriteAllText($path, '{ "_computer": "HV-NODE-09", "given": [] }')
        $global:HVWho.Account = ''
        $other = Invoke-HVGrantRun -Answers @('', $script:Helper, '')
        $other.Rows[2].Detail | Should -Match 'the record of the rights .* was written by another server \(HV-NODE-09\)'
        @($global:HVWho.Changes).Count | Should -Be 0
    }

    # Given Azure's own list of the roles is behind after the giving; When step 21.5 reads back; Then it reads again
    # until the roles show, and only a list that stays behind fails the step; and Given Azure says of a role that the
    # account has it already; Then the step goes on and notes no role that it did not give; So that a slow list is
    # neither a false failure nor a false record; As measured by the waits, the rows and the record.
    It 'S-GROLE-6: a list of Azure that is behind is read again; a role that is there already is not noted as given' {
        Set-HVGiveFile
        $global:HVWho.Lag = 2
        $run = Invoke-HVGrantRun -Answers @('', $script:Helper)
        $run.Rows[2].Result | Should -Be 'OK'
        @($global:HVCalls | Where-Object { $_ -eq 'Start-Sleep:5' }).Count | Should -Be 2
        Reset-HVGive; Set-HVGiveFile
        $global:HVWho.Lag = 9
        $late = Invoke-HVGrantRun -Answers @('', $script:Helper, '')
        $late.Rows[2].Result | Should -Be 'FAIL'
        $late.Rows[2].Detail | Should -Match 'after the giving, not every role reads as held: 0 of 8 lines are OK; MISSING: Z-1, Z-2'
        @($global:HVCalls | Where-Object { $_ -eq 'Start-Sleep:5' }).Count | Should -Be 3
        @(Get-HVGiven).Count | Should -Be 8
        Reset-HVGive; Set-HVGiveFile
        $global:HVWho.RoleExists = 'Reader'
        $there = Invoke-HVGrantRun -Answers @('', $script:Helper)
        $there.Rows[2].Detail | Should -Be '7 role(s) given now; the account holds every role: 8 of 8 lines are OK'
        @($global:HVLines | Where-Object { $_ -eq 'INFO is there already: Reader' }).Count | Should -Be 1
        @(Get-HVGiven | Where-Object { $_.name -eq 'Reader' }).Count | Should -Be 0
    }

    # Given step 21.1 did not run, or the group is not there, or the roles cannot be read; When step 21.5 comes up;
    # Then it is left out with the reason, or fails with it, and gives nothing; and the entry names steps 21.4 and
    # 21.5 as real, with a title that does not break in a word; So that nobody takes a dry step for a real one; As
    # measured by the rows, the head, the list and the two lines of the title.
    It 'S-GROLE-7: the steps are left out or fail with the reason when they cannot work; the entry names them as real' {
        Set-HVGiveFile -New
        $none = Invoke-HVGrantRun -Answers @('') -Ids '21.1', '21.5'
        $none.Rows[1].Result | Should -Be 'SKIP'
        $none.Rows[1].Detail | Should -Be 'the resource group rg-azl-new is not there: step 21.4 makes it'
        Reset-HVGive; Set-HVGiveFile
        $global:HVWho.RolesUnread = $true
        $unread = Invoke-HVGrantRun -Answers @('', $script:Helper) -Ids '21.1', '21.5'
        $unread.Rows[1].Result | Should -Be 'FAIL'
        $unread.Rows[1].Detail | Should -Match 'it could not be prepared: the roles of helper@partner\.example could not be read'
        @($global:HVWho.Changes).Count | Should -Be 0
        $global:HVConsole.Clear(); $global:HVLines.Clear()
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 21
        $real = '^WARN IN THIS VERSION steps 21\.1, 21\.2, 21\.4 and 21\.5 do their work for real, each after its own questions\.'
        @(Get-HVLineMatch $real).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -like 'TODO 21.[45] * (real in this version): [GR]* the *' }).Count | Should -Be 2
        @($global:HVConsole | Where-Object { $_ -like '  TODO  21.[1245] *' -and $_.Length -gt 104 }) | Should -BeNullOrEmpty
        $title = '(?m)^  Entry 21 - Give the person who does the work the rights for it\r?\n' +
            '  \(steps 21\.1, 21\.2, 21\.4 and 21\.5 real, the others a dry run\)$'
        (Get-GrantText) | Should -Match $title
        @($global:HVLines | Where-Object { $_ -like 'INFO 21.[45] *: not done, step 21.1 did not run this time*' }).Count | Should -Be 2
    }
}
