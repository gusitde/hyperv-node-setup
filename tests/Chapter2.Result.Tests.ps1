# Step 7 of chapter 2, task 7.8 for real: the result (S-RES-1 to S-RES-4). What the tasks of step 7 read in a run
# is written as one page next to the script, HyperV-Node.rights.html: every right and requirement as one line. The
# task reads no server and changes none. The stand-ins: Helpers/Extra.Who.ps1, Extra.Subscription.ps1,
# Extra.Rights.ps1 and Extra.Give.ps1; for the servers Extra.Servers.ps1, Extra.Drain.ps1 and Extra.AddNode.ps1.
# Fictional names only. ASCII only.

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
    # Tasks of step 7 by their ids, in a run of their own. -Tools: task 7.1 runs first, as in a run of the whole
    # step: it reads that every tool is on this server, and keeps its part for the page itself.
    function script:Invoke-ResRun {
        param([string[]]$Ids = @('7.2', '7.3', '7.4', '7.5', '7.6', '7.8'), [switch]$Tools)
        if ($Tools) { $Ids = @('7.1') + @($Ids) }
        # the last answer is for task 7.6: the second cluster of the list is the old one
        Set-HVAnswers (@($script:Admin) + @('2'))
        $data = @((Get-ChapterTwoEntry -Key 7).Tasks | Where-Object { $Ids -contains "$($_.Id)" })
        return (Invoke-ChapterTwoSteps -Steps @($data | ForEach-Object { New-ChapterTwoFlowStep -Data $_ }))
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
        Set-HVJoin
        Install-HVJoinMocks
        Set-HVDrain
        Install-HVDrainMocks
        Set-HVAdmins
        Install-HVAdminsMocks
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } }) }
        Mock Install-ChapterTwoTools { $false }
        Mock Get-ChapterTwoModuleDoubt { '' }
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
    }

    # Given an account that holds the eight roles, may make units in the place and is an administrator of the
    # servers, and every real task of step 7 has read; When task 7.8 runs; Then the page holds the answers of task
    # 7.2 and every line that was read, all OK, and the task that is a dry run in this version stands in it as NOT
    # CHECKED: the page reads "open",
    # never "ready", and nothing is changed; So that the page never says more than the step read; As measured by
    # the rows, the file, its titles, its lines, its verdict and the changes.
    It 'S-RES-1: everything that this version reads is OK: the page holds it, and names what it does not read' {
        foreach ($role in @($script:ChapterTwoRoles | ForEach-Object { $_.Name })) { Add-HVHeldRole -Role $role -At $script:Rg }
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        $global:HVAdmins.Here += 'SID-helper'
        foreach ($node in 'RUN-N1', 'RUN-N2') { $global:HVAdmins.Nodes[$node] += 'SID-helper' }
        $run = Invoke-ResRun -Tools
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK', 'OK', 'OK', 'OK')
        $said = '^the page is there: \d+ lines, \d+ OK, 0 MISSING, 1 NOT CHECKED; not read by this version: task 7\.7$'
        (Get-ResRow $run).Detail | Should -Match $said
        $page = Get-ResPage
        $page | Should -Match 'HYPER-V NODE SETUP &middot; RIGHTS AND REQUIREMENTS'
        $page | Should -Match '<h1>May the work on the new cluster begin\?</h1>'
        $page | Should -Match 'Who does the work: CORP\\helper; in Azure helper@partner\.example\.'
        $page | Should -Match 'the resource group rg-azl-old; in Active Directory OU=Hosts,OU=Servers,DC=corp,DC=example\.'
        foreach ($title in 'Who does the work, and where', 'The tools of this server', 'The Azure subscription',
            'The rights of the Azure account', 'The rights of the Active Directory account',
            'The rights of the account on the servers', 'Other requirements') { $page | Should -Match "<h2>$([regex]::Escape($title))</h2>" }
        foreach ($id in 'TL-1', 'Z-1', 'Z-8', 'R-1', 'SV-1', 'SV-3', 'T-7\.7') { $page | Should -Match "<td class=`"num`">$id</td>" }
        $page | Should -Match 'this version of the wizard does not read it yet: task 7\.7 is a dry run'
        $page | Should -Match '<span class="pill info">open</span>'
        $page | Should -Not -Match '<span class="pill ok">ready</span>'
        @($global:HVLines | Where-Object { $_ -like 'OK The page is in *HyperV-Node.rights.html' }).Count | Should -Be 1
        @($global:HVWho.Changes).Count | Should -Be 0
    }

    # Given an account that holds no role and has no right in the directory; When the tasks run; Then the page
    # reads as not ready, each missing line says what gives it, and the row of the page counts them; So that the
    # page is the list of what step 8 must give; As measured by the page and the row.
    It 'S-RES-2: what is missing stands in the page as MISSING, with what gives it' {
        $run = Invoke-ResRun -Tools
        $run.Exit | Should -Be 1
        (Get-ResRow $run).Result | Should -Be 'OK'
        (Get-ResRow $run).Detail | Should -Match '^the page is there: \d+ lines, \d+ OK, 12 MISSING, 1 NOT CHECKED; not read by this version'
        $page = Get-ResPage
        $page | Should -Match '<span class="pill warn">not ready</span>'
        @([regex]::Matches($page, '<span class="pill warn">MISSING</span>')).Count | Should -Be 12
        # task 8.7 is a dry run in this version: the page names who gives the right, and promises nothing of step 8
        $page | Should -Match 'An administrator of the servers gives it: step 8 does not give it in this version \(task 8\.7 is a dry run\)\.'
        $page | Should -Not -Match 'Step 8 gives it \(task 8\.7\)'
        $page | Should -Match 'Step 8 gives it \(task 8\.6\)\.'
        $page | Should -Match 'Step 8 gives what is missing \(task 8\.5\)\.'
    }

    # Given a run in which a task that does its work in this version did not read (the install of the tools was
    # declined, tasks 7.3 and 7.5 were left out); When task 7.8 runs; Then each of those parts stands in the page as
    # NOT CHECKED and the row reads GAPS; and with no read at all the task is left out and writes nothing; So that
    # a page never reads as ready on the half that was read; As measured by the page, the rows and the file.
    It 'S-RES-3: a part that no task read is NOT CHECKED in the page, and without any read no page is written' {
        foreach ($role in @($script:ChapterTwoRoles | ForEach-Object { $_.Name })) { Add-HVHeldRole -Role $role -At $script:Rg }
        $run = Invoke-ResRun -Ids @('7.2', '7.4', '7.8')
        (Get-ResRow $run).Result | Should -Be 'GAPS'
        (Get-ResRow $run).Detail | Should -Match '; not read in this run: task 7\.1, 7\.3, 7\.5, 7\.6; not read by this version: task 7\.7$'
        $page = Get-ResPage
        foreach ($task in '7\.1', '7\.3', '7\.5', '7\.6') { $page | Should -Match "Choose step 7 again, with task $task\." }
        $page | Should -Match 'no task read this part in this run'
        $page | Should -Not -Match '<span class="pill ok">ready</span>'
        [System.IO.File]::Delete((Get-ResPath))
        $run = Invoke-ResRun -Ids @('7.8')
        (Get-ResRow $run).Result | Should -Be 'SKIP'
        (Get-ResRow $run).Detail | Should -Match '^no task of this step read a right or a requirement in this run: there is nothing to write\.'
        [System.IO.File]::Exists((Get-ResPath)) | Should -BeFalse
    }

    # Given names that hold the signs of markup, and a tool that is not on the server; When the page and the line
    # of the tools are made; Then every name is written as text, never as markup, and the missing tool is named
    # with what installs it; So that a name can never change the page; As measured by the text of the page and
    # the line.
    It 'S-RES-4: a name is written as text, never as markup; a tool that is missing is named' {
        Set-HVGiveFile
        $where = [ordered]@{ tenantId = 't'; subscriptionId = 's'; subscriptionName = 'A&B <one>'; region = 'eastus'; regionText = 'East US'
            resourceGroup = 'rg "x"'; resourceGroupIsNew = $false }
        Save-ChapterTwoParameters -Sections ([ordered]@{ azure = $where })
        $page = Get-ReportPageHtml -Page @{ Kind = 'K'; Title = 'T'; Meta = (Get-ResultMeta) } -Parts @()
        $page | Should -Match 'the subscription A&amp;B &lt;one&gt;, the resource group rg &quot;x&quot;;'
        $page | Should -Not -Match 'A&B <one>'
        $state = @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } })
        $state[0].State = 'missing'
        $line = Get-ToolsResultLine -State $state
        $line.Result | Should -Be 'MISSING'
        $line.Found | Should -Be "not on this server: $($script:ChapterTwoTools[0].Name)"
        $line.Do | Should -Be 'Task 7.1 installs them, after your yes.'
        (Get-ToolsResultLine -State @($state | Select-Object -Skip 1)).Result | Should -Be 'OK'
    }
}
