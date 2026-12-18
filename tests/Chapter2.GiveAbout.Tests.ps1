# Step 8 of chapter 2, task 8.3 for real: what you are about to give (S-GABT-1 to S-GABT-3). Before a right is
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

    # Given roles that cannot be read, and a run without task 8.1; When task 8.3 runs; Then a right that could not
    # be read is NOT CHECKED and the row reads GAPS, never "nothing to give"; and without the accounts of task 8.1
    # the task is left out; So that nothing is called given, or not needed, on a guess; As measured by the rows.
    It 'S-GABT-3: a right that cannot be read is never "nothing to give", and without task 8.1 nothing is listed' {
        $global:HVWho.RolesUnread = $true
        $run = Invoke-AbtRun
        (Get-AbtRow $run).Result | Should -Be 'GAPS'
        (Get-AbtRow $run).Detail | Should -Match '; 8 could not be read; the list is in HyperV-Node\.rights-to-give\.html$'
        (Get-AbtRow $run).Detail | Should -Not -Match '^nothing to give'
        $run = Invoke-AbtRun -Ids @('8.3')
        (Get-AbtRow $run).Result | Should -Be 'SKIP'
        (Get-AbtRow $run).Detail | Should -Be 'task 8.1 did not run this time: it signs in to Azure and reads the two accounts'
    }
}
