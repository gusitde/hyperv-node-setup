# Step 7 of chapter 2, task 7.8 for real: the result (S-RES-1 to S-RES-3). What the tasks of step 7 read in a run
# is written as one page next to the script, HyperV-Node.rights.html: every right and requirement as one line. The
# task reads no server and changes none. The stand-ins: Helpers/Extra.Who.ps1, Extra.Subscription.ps1,
# Extra.Rights.ps1 and Extra.Give.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of task 7.2 by an administrator: the subscription Production, the group that is there, "the
    # administrator", the two accounts of the person who does the work, the first place.
    $script:Admin = @('', '2', '1', '1', 'CORP\helper', 'helper@partner.example', '1')
    $script:Rg = '/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-azl-old'
    # The first place of the list of task 7.2: where the unit of the new cluster will be made.
    $script:Place = 'OU=Hosts,OU=Servers,DC=corp,DC=example'
    function script:Invoke-ResRun {
        param([string[]]$Ids = @('7.2', '7.3', '7.4', '7.5', '7.8'))
        return (Invoke-HVEntryRun -Key 7 -Ids $Ids -Answers $script:Admin)
    }
    function script:Get-ResRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '7.8' })[0] }
    function script:Get-ResPath { return [System.IO.Path]::Combine((Get-HVFolder), 'HyperV-Node.rights.html') }
    function script:Get-ResPage { return [System.IO.File]::ReadAllText((Get-ResPath)) }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 7, task 7.8: what the step read is written as one page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVDirectoryRightsMocks
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } }) }
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
    }

    # Given an account that holds the eight roles and may make units in the place; When tasks 7.2 to 7.5 and 7.8
    # run; Then the page is written with the answers of task 7.2 and every line of the three reads, it reads as
    # ready, and nothing is changed; So that the administrator and the security people have the result as one
    # document; As measured by the rows, the file, its titles, its lines and the changes.
    It 'S-RES-1: everything is there: the page holds the answers and every line, and reads as ready' {
        foreach ($role in @($script:ChapterTwoRoles | ForEach-Object { $_.Name })) { Add-HVHeldRole -Role $role -At $script:Rg }
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        $run = Invoke-ResRun
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK', 'OK')
        (Get-ResRow $run).Detail | Should -Match '^the page is there: \d+ lines, \d+ OK, 0 MISSING$'
        $page = Get-ResPage
        $page | Should -Match 'HYPER-V NODE SETUP &middot; RIGHTS AND REQUIREMENTS'
        $page | Should -Match '<h1>May the work on the new cluster begin\?</h1>'
        $page | Should -Match 'Who does the work: CORP\\helper; in Azure helper@partner\.example\.'
        $page | Should -Match 'the subscription Production, the resource group rg-azl-old; in Active Directory OU=Hosts,OU=Servers,DC=corp,DC=example\.'
        foreach ($title in 'Who does the work, and where', 'The Azure subscription', 'The rights of the Azure account',
            'The rights of the Active Directory account') { $page | Should -Match "<h2>$([regex]::Escape($title))</h2>" }
        foreach ($id in 'Z-1', 'Z-8', 'R-1') { $page | Should -Match "<td class=`"num`">$id</td>" }
        $page | Should -Match '<span class="pill ok">ready</span>'
        $page | Should -Not -Match 'NOT CHECKED</span>'
        @($global:HVLines | Where-Object { $_ -like 'OK The page of the rights and requirements is in *HyperV-Node.rights.html' }).Count | Should -Be 1
        @($global:HVWho.Changes).Count | Should -Be 0
    }

    # Given an account that holds no role and has no right in the directory; When the tasks run; Then the page
    # reads as not ready, each missing line says what gives it, and the row of the page counts them; So that the
    # page is the list of what step 8 must give; As measured by the page and the row.
    It 'S-RES-2: what is missing stands in the page as MISSING, with what gives it' {
        $run = Invoke-ResRun
        $run.Exit | Should -Be 1
        (Get-ResRow $run).Result | Should -Be 'OK'
        (Get-ResRow $run).Detail | Should -Match '^the page is there: \d+ lines, \d+ OK, 9 MISSING$'
        $page = Get-ResPage
        $page | Should -Match '<span class="pill warn">not ready</span>'
        @([regex]::Matches($page, '<span class="pill warn">MISSING</span>')).Count | Should -Be 9
        $page | Should -Match 'Step 8 gives it \(task 8\.6\)\.'
        $page | Should -Match 'Step 8 gives what is missing \(task 8\.5\)\.'
    }

    # Given a run in which only some tasks read; When task 7.8 runs; Then a part that no task read stands in the
    # page as NOT CHECKED and the row reads GAPS; and with no read at all the task is left out and writes nothing;
    # So that a page never reads as ready on the half that was read; As measured by the page, the rows and the file.
    It 'S-RES-3: a part that no task read is NOT CHECKED in the page, and without any read no page is written' {
        foreach ($role in @($script:ChapterTwoRoles | ForEach-Object { $_.Name })) { Add-HVHeldRole -Role $role -At $script:Rg }
        $run = Invoke-ResRun -Ids @('7.2', '7.4', '7.8')
        (Get-ResRow $run).Result | Should -Be 'GAPS'
        (Get-ResRow $run).Detail | Should -Match '; not read in this run: task 7\.3, 7\.5$'
        $page = Get-ResPage
        $page | Should -Match 'Task 7\.5 has read it'
        $page | Should -Match 'Choose step 7 again, with task 7\.3\.'
        $page | Should -Not -Match '<span class="pill ok">ready</span>'
        [System.IO.File]::Delete((Get-ResPath))
        $run = Invoke-ResRun -Ids @('7.8')
        (Get-ResRow $run).Result | Should -Be 'SKIP'
        (Get-ResRow $run).Detail | Should -Match '^no task of this step read a right or a requirement in this run: there is nothing to write\.'
        [System.IO.File]::Exists((Get-ResPath)) | Should -BeFalse
    }
}
