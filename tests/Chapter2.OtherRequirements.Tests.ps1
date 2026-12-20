# Step 7 of chapter 2, task 7.7 for real: the other requirements of the work (S-OREQ-1 to S-OREQ-9). The task reads,
# from this server, that the tools of the work are there, that every node of the old cluster answers on port 5985,
# that the iDRAC of every server of the plan answers on its port, that the addresses of Microsoft's list for the
# region answer on theirs, that the clock of this server agrees with a time server of the plan, and that the install
# image of the plan is Microsoft's deployment media. It changes nothing and asks nothing. What is not named yet
# reads NOT CHECKED until it is, never OK and never MISSING. The stand-ins: Helpers/Extra.Drain.ps1 for the old
# cluster, and the world below for what answers. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The parameters file as tasks 7.2, 7.6 and 9.2 leave it. -Bare: as task 7.2 alone leaves it.
    function script:Set-OthFile {
        param([switch]$Bare, [string]$Image = $global:HVOtherImage)
        Set-HVGiveFile
        if (-not $Bare) { Set-HVOtherPlan -Image $Image -Old }
    }
    # The tool state of task 7.1, with the tools of HVOther.Missing not there.
    function script:Get-OthToolState {
        param($Tool)
        if ($global:HVOther.Missing -contains $Tool.Name) { return @{ Tool = $Tool; State = 'missing'; Text = 'MISSING' } }
        if ($global:HVOther.Unknown -contains $Tool.Name) { return @{ Tool = $Tool; State = 'unknown'; Text = 'NOT READ by Windows' } }
        return @{ Tool = $Tool; State = 'there'; Text = 'there' }
    }
    function script:Install-OthToolMock {
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { Get-OthToolState -Tool $_ }) }
    }
    function script:Invoke-OthRun { return (Invoke-HVEntryRun -Key 7 -Ids '7.7') }
    function script:Get-OthText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVOther, HVDrain, HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 7, task 7.7: the other requirements of the work are read from this server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVDrain
        Install-HVDrainMocks
        Set-HVOtherWorld
        Install-HVOtherMocks
        Install-OthToolMock
    }

    # Given a plan with two servers, an old cluster named by task 7.6, and a server where every tool is there, every
    # node, iDRAC and address answers, the clock is 0.2 s off the first time server and the image is Microsoft's;
    # When task 7.7 runs; Then its six lines read OK, everything is tried from this server and nothing is changed;
    # So that the work can begin on what this server needs; As measured by the row, the lines and what was tried.
    It 'S-OREQ-1: what this server needs is all there: six lines OK, all tried from this server' {
        Set-OthFile
        $run = Invoke-OthRun
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be '6 of 6 lines are OK'
        $text = Get-OthText
        $text | Should -Match 'OK OR-2 2 of 2 node\(s\) of AZL-RUN answer on port 5985\.'
        $text | Should -Match 'OK OR-3 2 of 2 iDRAC\(s\) answer on their port\.'
        $text | Should -Match "OK OR-4 \d+ of \d+ addresses of Microsoft's list for East US answer on their port"
        $text | Should -Match 'OK OR-5 the clock of this server is 0\.2 s off dc01\.corp\.example\.'
        $image = 'OK OR-6 AzureLocal24H2\.26100\.32230\.LCM\.12\.2610\.0\.3098\.x64\.en-us\.iso, 7 GB: '
        $text | Should -Match ($image + 'named and sized as Microsoft''s deployment media\.')
        @($global:HVOther.Tried | Where-Object { $_ -notmatch '^\[\] ' }) | Should -BeNullOrEmpty
        @($global:HVOther.Tried) | Should -Contain '[] RUN-N2:5985'
        @($global:HVOther.Tried) | Should -Contain '[] 10.10.60.12:443'
        @($global:HVDrain.Reads) | Should -Be @('cluster RUN-N1')
        @($global:HVDrain.Calls).Count | Should -Be 0
    }

    # Given the parameters file as task 7.2 alone leaves it (no old cluster, no plan); When task 7.7 runs; Then the
    # lines of the old cluster, the iDRACs, the clock and the image read NOT CHECKED with the task that names them,
    # the tools and Azure are still read, and no cluster is read; So that nothing unknown reads OK or MISSING; As
    # measured by the row, the lines and the reads.
    It 'S-OREQ-2: before the old cluster and the plan are named, their lines are NOT CHECKED with the task that names them' {
        Set-OthFile -Bare
        $run = Invoke-OthRun
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '2 of 6 lines are OK; NOT CHECKED: OR-2, OR-3, OR-5, OR-6'
        $text = Get-OthText
        $text | Should -Match 'WARN OR-2 NOT CHECKED: the old cluster is not named yet\. Task 7\.6 asks which cluster is the old one\.'
        $text | Should -Match 'WARN OR-3 NOT CHECKED: the plan names no server yet\. Step 9 names the servers and their iDRACs\.'
        $text | Should -Match 'WARN OR-5 NOT CHECKED: the plan names no time server yet\.'
        $text | Should -Match 'WARN OR-6 NOT CHECKED: the plan names no install image yet\.'
        @($global:HVDrain.Reads).Count | Should -Be 0
    }

    # Given a tool that is not there, a node and an iDRAC that do not answer, a clock 95 s off and an image that is
    # not there; When task 7.7 runs; Then those five lines read MISSING, each with what was read and what sets it
    # right, and Azure still reads OK; So that the person sees every gap at once, before the work; As measured by the
    # row and the lines.
    It 'S-OREQ-3: what is not there reads MISSING, with what was found and what sets it right' {
        Set-OthFile
        $global:HVOther.Missing = @('GPMC')
        $global:HVOther.Closed['RUN-N2:5985'] = 'failed TimedOut'
        $global:HVOther.Closed['10.10.60.12:443'] = 'no answer in 6 seconds'
        $global:HVOther.Offsets['dc01.corp.example'] = -95.5
        $global:HVOther.Image = $null
        $run = Invoke-OthRun
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '1 of 6 lines are OK; MISSING: OR-1, OR-2, OR-3, OR-5, OR-6'
        $text = Get-OthText
        $text | Should -Match 'FAIL OR-1 MISSING: not there: GPMC\. Task 7\.1 installs them'
        $text | Should -Match 'FAIL OR-2 MISSING: 1 of 2 do not answer: RUN-N2, up \(failed TimedOut\)\.'
        $text | Should -Match 'FAIL OR-3 MISSING: 1 of 2 do not answer: the iDRAC of AZN-02 at 10\.10\.60\.12:443 \(no answer in 6 seconds\)\.'
        $text | Should -Match 'FAIL OR-5 MISSING: the clock of this server is 95\.5 s off dc01\.corp\.example\. Set the time source'
        $text | Should -Match 'FAIL OR-6 MISSING: D:\\Images\\AzureLocal24H2\S+ is not there\.'
    }

    # Given an image under a name that is not Microsoft's, then an image of 2 GB, and time servers that do not answer;
    # When task 7.7 runs; Then a name it cannot judge reads NOT CHECKED, never MISSING, an image too small reads
    # MISSING, and silent time servers read NOT CHECKED; So that only what was read as wrong reads MISSING; As measured
    # by the lines of two runs.
    It 'S-OREQ-4: an image under another name and silent time servers are NOT CHECKED; an image of 2 GB is MISSING' {
        Set-OthFile -Image 'D:\Images\renamed.iso'
        $global:HVOther.Image = [pscustomobject]@{ Name = 'renamed.iso'; Length = 7GB }
        $global:HVOther.Offsets = @{}
        $null = Invoke-OthRun
        $text = Get-OthText
        $text | Should -Match 'WARN OR-6 NOT CHECKED: D:\\Images\\renamed\.iso \(7 GB\) is not named as Microsoft names its deployment media'
        $text | Should -Match 'WARN OR-5 NOT CHECKED: no time server answered: dc01\.corp\.example, dc02\.corp\.example\.'
        Reset-HV
        Install-HVMocks
        Install-HVOtherMocks
        Install-OthToolMock
        Set-OthFile
        $global:HVOther.Image = [pscustomobject]@{ Name = (Split-Path $global:HVOtherImage -Leaf); Length = 2GB }
        $null = Invoke-OthRun
        (Get-OthText) | Should -Match 'FAIL OR-6 MISSING: D:\\Images\\AzureLocal24H2\S+ holds 2 GB: too little for a system image\.'
    }

    # Given an old cluster whose node does not answer, and then a node that answers as another cluster than the one
    # task 7.6 named; When task 7.7 runs; Then the line of the old cluster reads NOT CHECKED with the first line of the
    # error, or with both names, and the other five lines are still read; So that one silent node stops nothing else,
    # and the nodes of another cluster are never taken for the old one; As measured by the rows and the lines.
    It 'S-OREQ-5: an old cluster that cannot be read, or another cluster, leaves its line NOT CHECKED; the others are read' {
        Set-OthFile
        Mock Get-ChapterTwoDrainCluster { throw "WinRM cannot complete the operation.`nmore" }
        $run = Invoke-OthRun
        $run.Rows[0].Detail | Should -Be '5 of 6 lines are OK; NOT CHECKED: OR-2'
        (Get-OthText) | Should -Match 'WARN OR-2 NOT CHECKED: it could not be read: WinRM cannot complete the operation\.'
        Mock Get-ChapterTwoDrainCluster { return (Get-HVDrainCluster) }
        $global:HVDrain.Cluster = 'AZL-NEW'
        $global:HVOther.Tried.Clear()
        $other = Invoke-OthRun
        @($global:HVOther.Tried | Where-Object { $_ -like '*:5985' }) | Should -BeNullOrEmpty
        $other.Rows[0].Detail | Should -Be '5 of 6 lines are OK; NOT CHECKED: OR-2'
        (Get-OthText) | Should -Match 'WARN OR-2 NOT CHECKED: RUN-N1 is a node of the cluster AZL-NEW now, not of AZL-RUN\. Task 7\.6 names'
    }
    # Given a plan that names one iDRAC with a port of its own and one with its usual port, then one that names an
    # iDRAC by a text that is no address; When task 7.7 runs; Then each iDRAC is tried on its own port, and the text
    # that is no address reads NOT CHECKED with the server it belongs to; So that an iDRAC is never tried on the wrong
    # port, and never read as silent for a text that step 14 cannot use either; As measured by the tries and the lines.
    It 'S-OREQ-6: an iDRAC is tried on the port the plan names; a text that is no address reads NOT CHECKED' {
        Set-OthFile
        $servers = @(@{ order = 1; name = 'AZN-01'; idrac = '10.10.60.11:8443' }, @{ order = 2; name = 'AZN-02'; idrac = '10.10.60.12' })
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $servers })
        $null = Invoke-OthRun
        @($global:HVOther.Tried | Where-Object { $_ -like '`[`] 10.10.60.1*' }) | Should -Be @('[] 10.10.60.11:8443', '[] 10.10.60.12:443')
        (Get-OthText) | Should -Match 'OK OR-3 2 of 2 iDRAC\(s\) answer on their port\.'
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = @(@{ order = 1; name = 'AZN-01'; idrac = 'idrac-azn-01' }) })
        $global:HVLines.Clear()
        $null = Invoke-OthRun
        $odd = "WARN OR-3 NOT CHECKED: the plan names no address of an iDRAC that can be used for AZN-01 \('idrac-azn-01'\)\. Task 9\.2"
        (Get-OthText) | Should -Match $odd
    }

    # Given this server going out through a proxy; then a direct way, on which some rows of Microsoft's list name no
    # address and port that can be tried; then a proxy that a script chooses; and then a test that gives no answers of
    # its own; When task 7.7 runs;
    # Then the list reads NOT CHECKED behind the proxy and none of its addresses is tried, the rows that cannot be
    # tried are counted in the line, and a test without answers reaches no network; So that a proxy never reads as a
    # closed firewall, and no row is skipped without a word; As measured by the lines and the tries.
    It 'S-OREQ-7: behind a proxy the list is NOT CHECKED and not tried; rows that cannot be tried are counted' {
        Set-OthFile
        $global:HVOther.Proxy = 'http://proxy.corp.example:8080'
        $null = Invoke-OthRun
        $text = Get-OthText
        $text | Should -Match 'WARN OR-4 NOT CHECKED: this server goes out through the proxy http://proxy\.corp\.example:8080: the list is tried on'
        @($global:HVOther.Tried | Where-Object { $_ -notlike '`[`] RUN-N*' -and $_ -notlike '`[`] 10.10.60.1*' }) | Should -BeNullOrEmpty
        $global:HVOther.Proxy = ''
        $global:HVLines.Clear()
        $null = Invoke-OthRun
        $counted = 'OK OR-4 \d+ of \d+ addresses of Microsoft''s list .+; \d+ row\(s\) of it are not tried by address and port: '
        (Get-OthText) | Should -Match ($counted + 'task 13\.4 names them\.')
        $global:HVOther.Script = 'http://wpad.corp.example/proxy.pac'
        $global:HVLines.Clear()
        $null = Invoke-OthRun
        (Get-OthText) | Should -Match 'WARN OR-4 NOT CHECKED: this server goes out through a proxy that a script chooses \(http://wpad\.corp'
        Install-HVMocksNoReach
        $global:HVLines.Clear()
        $null = Invoke-OthRun
        (Get-OthText) | Should -Match 'WARN OR-4 NOT CHECKED: it could not be read: test guard: no test reaches the network\.'
    }

    # Given a tool whose state Windows did not report, an image that cannot be read, and an image that is not found in
    # a folder that this account cannot read (Windows says "not found" for both); When task 7.7 runs; Then those lines
    # read NOT CHECKED with the reason, never MISSING; So that only what was read as wrong reads MISSING; As measured
    # by the lines.
    It 'S-OREQ-8: a tool that Windows did not report and an image that cannot be read are NOT CHECKED, not MISSING' {
        Set-OthFile
        $global:HVOther.Unknown = @('GPMC')
        $global:HVOther.ImageFails = 'Access to the path is denied.'
        $null = Invoke-OthRun
        $text = Get-OthText
        $text | Should -Match 'WARN OR-1 NOT CHECKED: Windows did not say: GPMC\.'
        $text | Should -Match 'WARN OR-6 NOT CHECKED: it could not be read: Access to the path is denied\.'
        $global:HVOther.ImageFails = ''
        $global:HVOther.Image = $null
        $global:HVOther.FolderFails = 'Access to the path is denied.'
        $global:HVLines.Clear()
        $null = Invoke-OthRun
        $gone = 'WARN OR-6 NOT CHECKED: D:\\Images\\AzureLocal24H2\S+ was not found, and its folder cannot be read by this account: '
        (Get-OthText) | Should -Match ($gone + 'Access to the path is denied\.')
    }
}

Describe 'Step 7, task 7.7: the read of the clock' {
    # Given the time tool of Windows, which prints the offset of the two clocks with a point or a comma and with
    # either sign for a server that answers, and an error line for one that does not; When the offset is read; Then
    # each writing gives its number and the error line gives none; So that a clock is judged by what the tool says in
    # any language of Windows; As measured by what the read returns.
    It 'S-OREQ-9: the offset is read with a point or a comma and either sign; an error line gives none' {
        Mock w32tm.exe { @('Tracking dc01.corp.example [10.10.50.2:123].', '00:00:00, +00.0123456s') }
        Get-ChapterTwoClockOffset -Server 'dc01.corp.example' | Should -Be 0.0123456
        Mock w32tm.exe { @('Tracking dc01.corp.example [10.10.50.2:123].', '00:00:00, -95,5000000s') }
        Get-ChapterTwoClockOffset -Server 'dc01.corp.example' | Should -Be -95.5
        Mock w32tm.exe { @('Tracking dc09.corp.example [10.10.50.9:123].', '00:00:00, error: 0x800705B4') }
        Get-ChapterTwoClockOffset -Server 'dc09.corp.example' | Should -BeNullOrEmpty
    }
}
