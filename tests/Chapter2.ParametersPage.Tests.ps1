# Step 9 of chapter 2, task 9.4 for real: the parameters page (S-PPAGE-1 to S-PPAGE-3). The task writes
# HyperV-Node.newcluster.html: every value of the new cluster that the parameters file holds, as task 9.2 shows them,
# and the lines that task 9.3 read in the same run, each OK, MISSING or NOT CHECKED with what sets it right. Task 9.3
# runs for real here with its reads stood in (Get-CheckLines, and Get-ChapterTwoToolState for its tools): what it hands
# to task 9.4 is its own. No server, no directory and no cloud is asked. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The parameters file as tasks 7.2 and 9.2 leave it: a cluster of two servers.
    function script:Set-PageFile {
        Set-HVGiveFile
        $cluster = [ordered]@{ name = 'AZL-NEW'; serversAtStart = 1; serversInTheEnd = 2; domain = 'corp.example'; unit = 'AZL-NEW'
            unitPath = 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example'; deploymentAccount = 'azl-new-deploy'; vault = 'azl-new-kv'
            witness = 'azlnewwitness'; installImage = 'D:\Images\AzureLocal24H2.26100.32230.LCM.12.2610.0.3098.x64.en-us.iso'
            timeZone = 'W. Europe Standard Time' }
        $list = @(1, 2 | ForEach-Object {
                [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" } })
        $network = [ordered]@{ gateway = '10.10.50.1'; prefixLength = 24; dnsServers = @('10.10.50.2', '10.10.50.3'); servicesFirst = '10.10.50.60'
            servicesLast = '10.10.50.65'; storageThroughSwitches = $true; storageVlans = @(711, 712); timeServers = @('dc01.corp.example') }
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster; servers = $list; network = $network })
    }
    # The lines that task 9.3 reads, as the test sets them.
    function script:Install-PageMocks {
        Mock Get-ChapterTwoToolState { @(@{ Tool = @{ Name = 'RSAT-AD-PowerShell' }; State = 'there'; Text = 'there' }) }
        Mock Get-CheckLines { @($global:HVPageLines) }
    }
    function script:New-PageLine {
        param([string]$Id, [string]$Result = 'OK', [string]$Do = '')
        New-ChapterTwoLine -Id $Id -Text "value $Id" -Result $Result -Found "read $Id" -Do $Do
    }
    # The rows of the values that task 9.2 shows for that file, written out here: the test does not make them with the
    # code of the wizard.
    $script:PageRows = @('Cluster name|AZL-NEW', 'Servers|1 at the start, 2 in the end',
        'Server 1 (starts the cluster)|AZN-01, tag ABC1231, iDRAC 10.10.60.11, 10.10.50.11',
        'Server 2 (joins later)|AZN-02, tag ABC1232, iDRAC 10.10.60.12, 10.10.50.12',
        'Gateway, network size, DNS|10.10.50.1, /24, 10.10.50.2 and 10.10.50.3', 'Time servers|dc01.corp.example',
        "Addresses for the cluster's services|10.10.50.60 to 10.10.50.65 (six, in a row)", 'Storage|through switches, VLANs 711 and 712',
        'Domain|corp.example', 'OU in Active Directory|OU=AZL-NEW,OU=Servers,DC=corp,DC=example (new: step 15 makes it)',
        'Deployment account|azl-new-deploy (new: step 15 makes it)',
        'Azure subscription|Production', 'Resource group and region|rg-azl-old, East US', 'Vault for the secrets|azl-new-kv',
        'Witness (from two servers on)|a storage account, azlnewwitness',
        'Install image|D:\Images\AzureLocal24H2.26100.32230.LCM.12.2610.0.3098.x64.en-us.iso', 'Time zone|W. Europe Standard Time')
    # The rows of the page with two cells, as "parameter|value": the values (a line of task 9.3 has five cells).
    function script:Get-PageValueRows {
        param([string]$Html)
        return @([regex]::Matches($Html, '<tr><td>([^<]*)</td><td>([^<]*)</td></tr>') | ForEach-Object {
                [System.Net.WebUtility]::HtmlDecode("$($_.Groups[1].Value)|$($_.Groups[2].Value)") })
    }
    function script:Get-PageHtml { return [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.html')) }
    function script:Get-PageRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '9.4' })[0] }
}
AfterAll {
    Remove-Variable -Name HVWho, HVPageLines -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9, task 9.4: the parameters page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-PageMocks
        $global:HVPageLines = @(1..3 | ForEach-Object { New-PageLine -Id "P-$_" })
    }

    # Given the parameters that task 9.2 wrote, and task 9.3 reading every line OK in the same run; When task 9.4
    # runs; Then it writes HyperV-Node.newcluster.html with the 17 rows of values as task 9.2 shows them, in their
    # order, and every line of task 9.3; the page reads ready, nothing is asked, and the row is OK with the rows and
    # lines counted; So that the people who own the addresses and the names have one page to agree on; As measured
    # by the rows and lines of the page, the row and the questions.
    It 'S-PPAGE-1: every value and every line of task 9.3 stand in the page; with all lines OK it reads ready' {
        Set-PageFile
        $run = Invoke-HVEntryRun -Key 9 -Ids '9.3', '9.4'
        $row = Get-PageRow $run
        $row.Result | Should -Be 'OK'
        $row.Detail | Should -Be 'the page is there: 17 rows of values; 3 lines, 3 OK, 0 MISSING, 0 NOT CHECKED'
        $html = Get-PageHtml
        $html | Should -Match '<h1>The new cluster AZL-NEW: every value, and what was checked</h1>'
        $html | Should -Match '<span class="pill ok">ready</span>'
        Get-PageValueRows -Html $html | Should -Be $script:PageRows
        foreach ($id in 'P-1', 'P-2', 'P-3') { $html | Should -Match "<td class=`"num`">$id</td><td>value $id</td>.*<td>read $id</td>" }
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
    }

    # Given task 9.3 reading one value as MISSING and one as NOT CHECKED; When task 9.4 runs; Then both lines stand in
    # the page with what sets them right, and the page reads not ready; the row of task 9.3 reads GAPS, and the row of
    # task 9.4 reads OK with the lines counted, as task 7.8 does: a line is judged once, by the task that read it; So
    # that nobody agrees to a page with a value that is not right; As measured by the page and the two rows.
    It 'S-PPAGE-2: a line that is MISSING or NOT CHECKED makes the page not ready; the row of task 9.3 judges it' {
        Set-PageFile
        $global:HVPageLines = @((New-PageLine -Id 'P-1'), (New-PageLine -Id 'P-2' -Result 'MISSING' -Do 'Choose another name.'),
            (New-PageLine -Id 'P-3' -Result 'NOT CHECKED' -Do 'Read it again.'))
        $run = Invoke-HVEntryRun -Key 9 -Ids '9.3', '9.4'
        @($run.Rows | Where-Object { $_.Id -eq '9.3' })[0].Result | Should -Be 'GAPS'
        $row = Get-PageRow $run
        $row.Result | Should -Be 'OK'
        $row.Detail | Should -Be 'the page is there: 17 rows of values; 3 lines, 1 OK, 1 MISSING, 1 NOT CHECKED'
        $html = Get-PageHtml
        $html | Should -Match '<span class="pill warn">not ready</span>'
        $html | Should -Match 'Choose another name\.'
        $html | Should -Match 'Read it again\.'
    }

    # Given task 9.4 alone, without task 9.3 in the run; and then no parameters at all; When task 9.4 comes up; Then
    # the first writes the page with one line NOT CHECKED that says task 9.3 did not check, the page does not read
    # ready and the row reads GAPS; and the second is left out with the reason and writes no page; So that a page is
    # never ready on values that were not checked; As measured by the page, the rows and the files.
    It 'S-PPAGE-3: without task 9.3 the page says so in a line NOT CHECKED; without parameters the task is left out' {
        Set-PageFile
        $run = Invoke-HVEntryRun -Key 9 -Ids '9.4'
        (Get-PageRow $run).Result | Should -Be 'GAPS'
        (Get-PageRow $run).Detail | Should -Be 'the page is there: 17 rows of values; 1 lines, 0 OK, 0 MISSING, 1 NOT CHECKED; not read in this run: task 9.3'
        (Get-PageHtml) | Should -Match 'task 9\.3 did not check the values in this run'
        (Get-PageHtml) | Should -Match '<span class="pill info">open</span>'
        Reset-HV
        Install-HVMocks
        Install-PageMocks
        $none = Invoke-HVEntryRun -Key 9 -Ids '9.4'
        (Get-PageRow $none).Result | Should -Be 'SKIP'
        (Get-PageRow $none).Detail | Should -Be 'task 9.2 has not written the parameters of the new cluster yet: they are what this page shows'
        [System.IO.File]::Exists((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.html')) | Should -BeFalse
    }
}
