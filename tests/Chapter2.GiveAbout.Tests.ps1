# Step 8 of chapter 2, task 8.3 for real: what you are about to give (S-GABT-1 to S-GABT-7). Before a right is
# given the reads of step 7 are made again for the two accounts, and what is missing is listed and written to
# HyperV-Node.rights-to-give.html, with what is NOT given. The task changes nothing. The stand-ins:
# Helpers/Extra.Who.ps1, Extra.Subscription.ps1, Extra.Rights.ps1 and Extra.Give.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Rg = '/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-azl-old'
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    function script:Invoke-AbtRun { param([string[]]$Ids = @('8.1', '8.3')) return (Invoke-HVGrantRun -Answers @('') -Ids $Ids) }
    function script:Get-AbtRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '8.3' })[0] }
    function script:Get-AbtPath { return [System.IO.Path]::Combine((Get-HVFolder), 'HyperV-Node.rights-to-give.html') }
    function script:Get-AbtPage { return [System.IO.File]::ReadAllText((Get-AbtPath)) }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 8, task 8.3: what is given is listed before it is given' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVGiveMocks
        Install-HVDirectoryRightsMocks
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
        Set-HVGiveFile
    }

    # Given an account that holds no role and no right in the directory, in a subscription that is ready; When
    # tasks 8.1 and 8.3 run; Then the eight roles and the right in the directory are listed as to give, each with
    # where it holds, what it lets the account do and which step needs it, what is not given is said, the page is
    # written, and nothing is given; So that the security people can agree before a right is given; As measured by
    # the row, the lines, the page and the changes.
    It 'S-GABT-1: nine rights to give: each is listed with where, what for and which step, and nothing is given' {
        $run = Invoke-AbtRun
        (Get-AbtRow $run).Result | Should -Be 'OK'
        (Get-AbtRow $run).Detail | Should -Be '9 to give, 2 of 11 there already; the list is in HyperV-Node.rights-to-give.html'
        $console = $global:HVConsole -join "`n"
        $console | Should -Match '(?m)^Y-1\s+The \d+ resource providers of Azure Local are registered\s+OK\s*$'
        $console | Should -Match '(?m)^Z-4\s+Key Vault Secrets Officer\s+MISSING\s*$'
        $console | Should -Match '(?m)^R-1\s+Make units in the place that was named\s+MISSING\s*$'
        @($global:HVLines | Where-Object { $_ -eq 'INFO Not given by this step:' }).Count | Should -Be 1
        $page = Get-AbtPage
        $page | Should -Match 'HYPER-V NODE SETUP &middot; RIGHTS TO GIVE'
        $page | Should -Match '<h1>What step 8 gives, and what it does not</h1>'
        $page | Should -Match 'Receives them: CORP\\helper; in Azure helper@partner\.example\.'
        $row = '<td>Key Vault Secrets Officer</td><td>the resource group rg-azl-old</td>'
        $page | Should -Match ($row + '<td>write and read the secrets in the vault</td><td>step 15</td>')
        $page | Should -Match '<td>Make units in the place that was named</td><td>OU=Servers,DC=corp,DC=example</td>'
        $page | Should -Match '<h2>What this step does not give</h2>'
        $page | Should -Match 'Membership of a group, in Azure or in Active Directory'
        @([regex]::Matches($page, '<span class="pill warn">MISSING</span>')).Count | Should -Be 9
        @($global:HVWho.Changes).Count | Should -Be 0
        (Get-HVGiven).Count | Should -Be 0
        @($global:HVLines | Where-Object { $_ -eq 'INFO Read it, or hand it to your security people, before you go on.' }).Count | Should -Be 1
        # the one line that names the folder of the test is as long as that folder: every other line fits the console
        @($console -split "`r?`n" | Where-Object { $_.Length -gt 104 -and $_ -notlike '*HyperV-Node.rights-to-give.html' }) | Should -BeNullOrEmpty
    }

    # Given an account that holds every role and may make units in the place; When the tasks run; Then the task says
    # that there is nothing to give, and the page reads as ready; So that a second run shows at once that the work
    # of step 8 is done; As measured by the row and the page.
    It 'S-GABT-2: an account that holds everything: nothing to give' {
        foreach ($role in @($script:ChapterTwoRoles | ForEach-Object { $_.Name })) { Add-HVHeldRole -Role $role -At $script:Rg }
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        $run = Invoke-AbtRun
        (Get-AbtRow $run).Result | Should -Be 'OK'
        (Get-AbtRow $run).Detail | Should -Be 'nothing to give: all 11 of 11 are there already; the list is in HyperV-Node.rights-to-give.html'
        (Get-AbtPage) | Should -Match '<span class="pill ok">ready</span>'
    }

    # Given roles that cannot be read while the right in the directory is held, and a run without task 8.1; When
    # task 8.3 runs; Then the roles are NOT CHECKED, the task never says "nothing to give", and the step ends
    # there: the task that gives roles is not reached, because it would read again and could give what the list
    # does not name; and without the accounts of task 8.1 the task is left out; So that no right is given on a
    # list that is not whole; As measured by the rows, the exit and the record.
    It 'S-GABT-3: a right that cannot be read ends the step: nothing is given on a list that is not whole' {
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        $global:HVWho.RolesUnread = $true
        $run = Invoke-AbtRun -Ids @('8.1', '8.3', '8.5')
        $run.Exit | Should -Be 1
        (Get-AbtRow $run).Result | Should -Be 'STOP'
        $said = '8 of 11 could not be read: the list is not whole, and no right is given on a list that is not whole. '
        $said += 'The lines above say what sets each right; '
        (Get-AbtRow $run).Detail | Should -Be ($said + 'the list is in HyperV-Node.rights-to-give.html')
        @($run.Rows | Where-Object { $_.Id -eq '8.5' })[0].Result | Should -Be 'LEFT'
        (Get-AbtPage) | Should -Not -Match '<span class="pill ok">ready</span>'
        (Get-HVGiven).Count | Should -Be 0
        $run = Invoke-AbtRun -Ids @('8.3')
        (Get-AbtRow $run).Result | Should -Be 'SKIP'
        (Get-AbtRow $run).Detail | Should -Be 'task 8.1 did not run this time: it signs in to Azure and reads the two accounts'
    }

    # Given a resource group that cannot be read, while the account holds every role on that group; When task 8.3
    # runs; Then the subscription and the eight roles are NOT CHECKED with the reason, and no role is listed as to
    # give: a role that is given on the group would read as missing from anywhere else; So that the page for the
    # people who must agree never lists a right that is there; As measured by the lines and the row.
    It 'S-GABT-4: when the subscription cannot be read, no role is listed as to give' {
        foreach ($role in @($script:ChapterTwoRoles | ForEach-Object { $_.Name })) { Add-HVHeldRole -Role $role -At $script:Rg }
        Mock Get-GiveSubscriptionPlan { throw 'the resource group could not be read (The token has expired)' }
        $run = Invoke-AbtRun
        (Get-AbtRow $run).Result | Should -Be 'STOP'
        (Get-AbtRow $run).Detail | Should -Match '^10 of 11 could not be read: the list is not whole'
        $page = Get-AbtPage
        @([regex]::Matches($page, '<span class="pill warn">MISSING</span>')).Count | Should -Be 1
        $page | Should -Match 'the subscription could not be read \(the resource group could not be read \(The token has expired\)\)'
        $page | Should -Match 'Read it again; task 7\.2 chooses the subscription and the group when they are not right\.'
    }

    # Given one account that gives the rights and does the work, that is no administrator of the domain and may
    # not make units in the place; When task 8.3 runs; Then the right reads MISSING and says that this step does
    # not give it to the account that gives, and who does: it does not name task 8.6, which is left out for one
    # account, and the row counts it apart from what the step gives; So that neither the page nor the row promises
    # what the step does not do; As measured by the line and the row.
    It 'S-GABT-5: for one account that gives and does the work, a missing right is not promised by this step' {
        Set-HVGiveFile -By 'both' -Worker 'CORP\admin' -Azure 'admin@corp.example'
        $run = Invoke-AbtRun
        (Get-AbtRow $run).Result | Should -Be 'GAPS'
        $said = '8 to give, 2 of 11 there already; 1 missing in Active Directory that this step does not give '
        $said += '(one account gives the rights and does the work); the list is in HyperV-Node.rights-to-give.html'
        (Get-AbtRow $run).Detail | Should -Be $said
        # the page of step 7 and the last task of step 8 say the same: no task of this step is promised to that account
        (Get-RightsDirectoryGiver -File (Read-ChapterTwoParameters)) | Should -Match '^An administrator of the domain gives it: '
        $null = Invoke-AbtRun -Ids @('8.1', '8.8')
        $last = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $last | Should -Not -Match 'Task 8\.6 of this step gives it'
        @([regex]::Matches($last, 'This step gives no right to the account that gives them')).Count | Should -BeGreaterThan 1
        # the same account as an administrator of the domain holds the right: nothing is counted apart
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-512') }
        $run = Invoke-AbtRun
        (Get-AbtRow $run).Result | Should -Be 'OK'
        (Get-AbtRow $run).Detail | Should -Match '^8 to give, 3 of 11 there already; the list is in '
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $text | Should -Match 'FAIL R-1 MISSING: .* This step gives no right to the account that gives them: an administrator of the domain gives it\.'
        $text | Should -Not -Match 'Task 8\.6 gives it'
        (Get-AbtPage) | Should -Match 'The roles Owner and User Access Administrator'
        $servers = 'On the servers</h2><div class="meta">Nothing: one account gives the rights and does the work, '
        (Get-AbtPage) | Should -Match ($servers + 'and task 8\.7 is left out for it\.')
    }

    # Given a subscription where one provider is not registered and the resource group is not made yet; When task
    # 8.3 runs; Then both read MISSING with the task that does it, and the row counts them as to give; So that the
    # list holds what task 8.4 will do, too; As measured by the lines and the row.
    It 'S-GABT-6: a provider that is not registered and a group that is not made are listed as what task 8.4 does' {
        Set-HVGiveFile -New
        $name = @($script:ChapterTwoProviders)[0]
        $global:HVWho.Providers[$name] = 'NotRegistered'
        $run = Invoke-AbtRun
        (Get-AbtRow $run).Result | Should -Be 'OK'
        (Get-AbtRow $run).Detail | Should -Match '^11 to give, 0 of 11 there already; the list is in '
        # while the group is not made, the roles are read at the subscription, where task 8.5 will find them: never
        # on a group that Azure does not have yet
        $asked = @($global:HVWho.Asked | Where-Object { $_ -like '*Microsoft.Authorization/roleAssignments*' })
        @($asked | Where-Object { $_ -like 'read /subscriptions/11111111-1111-1111-1111-111111111111/providers/*' }).Count | Should -BeGreaterThan 0
        @($asked | Where-Object { $_ -like '*/resourceGroups/*' }).Count | Should -Be 0
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $text | Should -Match "FAIL Y-1 MISSING: not registered: $([regex]::Escape($name))\. Task 8\.4 does it, after its question\."
        $text | Should -Match 'FAIL Y-2 MISSING: \S+ is not there yet\. Task 8\.4 does it, after its question\.'
    }

    # Given a directory that does not answer, or parameters that name no place in it; When task 8.3 runs; Then the
    # right reads NOT CHECKED, the step ends there and the task that gives it is not reached; So that a right in
    # the directory is never given, or called held, on a guess; As measured by the rows, the line and the changes.
    It 'S-GABT-7: a directory that does not answer, or no place in the parameters, is NOT CHECKED and ends the step' {
        foreach ($role in @($script:ChapterTwoRoles | ForEach-Object { $_.Name })) { Add-HVHeldRole -Role $role -At $script:Rg }
        $global:HVWho.AclUnread = $true
        $run = Invoke-AbtRun -Ids @('8.1', '8.3', '8.6')
        (Get-AbtRow $run).Result | Should -Be 'STOP'
        (Get-AbtRow $run).Detail | Should -Match '^1 of 11 could not be read: the list is not whole'
        @($run.Rows | Where-Object { $_.Id -eq '8.6' })[0].Result | Should -Be 'LEFT'
        @($global:HVWho.Changes).Count | Should -Be 0
        $give = @{ Directory = @{ unitPlace = '' }; Both = $false; Worker = @{ Directory = @{ Name = 'CORP\helper'; Sid = 'SID-helper' } } }
        $line = @(Get-GiveAboutDirectoryLines -Give $give)[0]
        $line.Result | Should -Be 'NOT CHECKED'
        $line.Found | Should -Be 'the parameters name no place in Active Directory'
    }
    # Given two accounts, first with no old cluster named, then with the old cluster that task 7.6 named; When task
    # 8.3 writes its page; Then its part on the servers says that nothing is given yet, and then what task 8.7 gives,
    # on this server and on the nodes of that cluster by name; So that the people who must agree see every change of
    # the step, by its place; As measured by the page.
    It 'S-GABT-8: the page says what task 8.7 gives on the servers, with the old cluster by name, or that nothing is given yet' {
        Set-HVGiveFile
        $null = Invoke-AbtRun
        $part = 'On the servers</h2><div class="meta">'
        (Get-AbtPage) | Should -Match ($part + 'Nothing yet: task 7\.6 has not named the old cluster, and task 8\.7 is left out')
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-RUN'; node = 'RUN-N1' } })
        $null = Invoke-HVGrantRun -Answers @('y') -Ids '8.1', '8.3'
        $gives = 'Task 8\.7 makes CORP\\helper an administrator of this server and of each node of the old cluster AZL-RUN where'
        (Get-AbtPage) | Should -Match ($part + $gives)
    }
}
