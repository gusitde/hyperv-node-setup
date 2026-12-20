# Step 9 of chapter 2, task 9.4 for real: the parameters page (S-PPAGE-1 to S-PPAGE-3). The task writes
# HyperV-Node.newcluster.html: every value of the new cluster that the parameters file holds, as task 9.2 shows them,
# and the lines that task 9.3 read in the same run, each OK, MISSING or NOT CHECKED with what sets it right. Task 9.3
# runs for real here with its reads stood in (Get-CheckLines): what it hands to task 9.4 is its own. No server, no
# directory and no cloud is asked. Fictional names only. ASCII only.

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
    # runs; Then it writes HyperV-Node.newcluster.html with every value as task 9.2 shows it and every line of task 9.3,
    # the page reads ready, nothing is asked, and the row is OK with the count of values and lines; So that the people
    # who own the addresses and the names have one page to agree on; As measured by the page, the row and the questions.
    It 'S-PPAGE-1: every value and every line of task 9.3 stand in the page; with all lines OK it reads ready' {
        Set-PageFile
        $run = Invoke-HVEntryRun -Key 9 -Ids '9.3', '9.4'
        $row = Get-PageRow $run
        $row.Result | Should -Be 'OK'
        $values = @(Get-ParametersRows -Sections (Read-ChapterTwoParameters)).Count
        $row.Detail | Should -Be "the page is there: $values values; 3 of 3 lines are OK"
        $html = Get-PageHtml
        $html | Should -Match '<h1>The new cluster AZL-NEW: every value, and what was checked</h1>'
        $html | Should -Match '<span class="pill ok">ready</span>'
        $shown = 'AZN-01', 'AZN-02', '10\.10\.50\.60', 'azl-new-kv', 'W\. Europe Standard Time', 'read P-1', 'read P-3'
        foreach ($text in $shown) { $html | Should -Match $text }
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
    }

    # Given task 9.3 reading one value as MISSING and one as NOT CHECKED; When task 9.4 runs; Then both lines stand in
    # the page with what sets them right, the page reads not ready, and the row reads GAPS with the lines that are not
    # OK; So that nobody agrees to a page with a value that is not right; As measured by the page and the row.
    It 'S-PPAGE-2: a line that is MISSING or NOT CHECKED makes the page not ready and the row GAPS' {
        Set-PageFile
        $global:HVPageLines = @((New-PageLine -Id 'P-1'), (New-PageLine -Id 'P-2' -Result 'MISSING' -Do 'Choose another name.'),
            (New-PageLine -Id 'P-3' -Result 'NOT CHECKED' -Do 'Read it again.'))
        $run = Invoke-HVEntryRun -Key 9 -Ids '9.3', '9.4'
        $row = Get-PageRow $run
        $row.Result | Should -Be 'GAPS'
        $row.Detail | Should -Match '1 of 3 lines are OK; MISSING: P-2; NOT CHECKED: P-3$'
        $html = Get-PageHtml
        $html | Should -Match '<span class="pill warn">not ready</span>'
        $html | Should -Match 'Choose another name\.'
    }

    # Given task 9.4 alone, without task 9.3 in the run; and then no parameters at all; When task 9.4 comes up; Then
    # the first writes the page with one line NOT CHECKED that says task 9.3 did not check, the page does not read
    # ready and the row reads GAPS; and the second is left out with the reason and writes no page; So that a page is
    # never ready on values that were not checked; As measured by the page, the rows and the files.
    It 'S-PPAGE-3: without task 9.3 the page says so in a line NOT CHECKED; without parameters the task is left out' {
        Set-PageFile
        $run = Invoke-HVEntryRun -Key 9 -Ids '9.4'
        (Get-PageRow $run).Result | Should -Be 'GAPS'
        (Get-PageRow $run).Detail | Should -Match '0 of 1 lines are OK; NOT CHECKED: P-0$'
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
