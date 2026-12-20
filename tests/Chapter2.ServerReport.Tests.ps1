# Step 13 of chapter 2, task 13.6 for real: the reports of the assessment (S-SRPT-1 to S-SRPT-7). What the tasks of
# the step read in a run is written as pages next to the script: the readiness report, the firewall report, and the
# report on the cables and the switch. A page is written for what was read; the part about the switch is not
# mandatory. The task reads no server and changes none. The stand-in for the servers: Helpers/Extra.Server.ps1.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Get-RptPath { param([string]$Name) return [System.IO.Path]::Combine((Get-HVFolder), $Name) }
    function script:Get-RptPage { param([string]$Name) return [System.IO.File]::ReadAllText((Get-RptPath $Name)) }
    function script:Get-RptRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '13.6' })[0] }
    function script:New-RptLine {
        param($Id, $Result, $Found)
        return (New-ChapterTwoLine -Id $Id -Text "Requirement $Id" -Result $Result -Found $Found -Do "Do for $Id")
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, task 13.6: what the step read is written as report pages' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVServers
        Install-HVServerMocks
    }

    # Given a run of step 13 in which the server and its hardware were read; When task 13.6 runs; Then the readiness
    # report of that server is next to the script, named after the server in the new cluster, with every line of the
    # hardware (its id, its result, what was found) and the rows that the task showed; no firewall page and no switch
    # page is written, and the task says so; So that a report never shows what was not read; As measured by the
    # files, the text of the page, the row and the lines.
    It 'S-SRPT-1: the readiness report holds every line that was read; a part that was not read gets no page' {
        Set-HVPlanFile
        $run = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.2', '13.6' -Answers @('1', 'old-n1')
        (Get-RptRow $run).Result | Should -Be 'OK'
        (Get-RptRow $run).Detail | Should -Be '1 report page(s) written: HyperV-Node.readiness-AZN-01.html'
        $page = Get-RptPage 'HyperV-Node.readiness-AZN-01.html'
        $page | Should -Match 'HYPER-V NODE SETUP &middot; READINESS REPORT'
        $page | Should -Match '<h1>Is AZN-01 ready for Azure Local\?</h1>'
        $page | Should -Match 'reached today as old-n1, service tag ABC1231\. Nothing was changed\.'
        foreach ($id in 'H-1', 'H-2', 'H-3', 'H-4') { $page | Should -Match "<td class=`"num`">$id</td>" }
        @([regex]::Matches($page, '<span class="pill ok">OK</span>')).Count | Should -Be 4
        $page | Should -Match '<h2>Hardware</h2>'
        [System.IO.File]::Exists((Get-RptPath 'HyperV-Node.firewall-AZN-01.html')) | Should -BeFalse
        [System.IO.File]::Exists((Get-RptPath 'HyperV-Node.switch-AZN-01.html')) | Should -BeFalse
        @($global:HVLines | Where-Object { $_ -eq 'INFO No firewall report: its part of the step was not read in this run.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO No switch and cables report: its part of the step was not read in this run.' }).Count | Should -Be 1
    }

    # Given a run of step 13 in which no task read the server (task 13.1 alone names it); When task 13.6 comes up;
    # Then it is left out with the reason, and no page is written; So that an empty report is never made; As measured
    # by the row and the files.
    It 'S-SRPT-2: with nothing read in the run the task is left out, and no page is written' {
        Set-HVPlanFile
        $run = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.6' -Answers @('1', 'old-n1')
        (Get-RptRow $run).Result | Should -Be 'SKIP'
        (Get-RptRow $run).Detail | Should -Match '^no task of this step read the server in this run: there is nothing to report'
        @([System.IO.Directory]::GetFiles((Get-HVFolder), 'HyperV-Node.*-AZN-01.html')).Count | Should -Be 0
    }

    # Given parts of all three kinds, with a line that is missing and a line that was not checked, and texts that a
    # server or a switch sent which look like parts of a page; When the pages are written; Then three pages are there,
    # each with its own parts only; the verdict of a page with a missing line is not ready, of one with a line that
    # was not checked is open; and every such text stands in the page as text; So that a page says what was read and
    # nothing a device sent can change it; As measured by the files and their text.
    It 'S-SRPT-3: three pages, each with its parts; a missing line makes not ready; a text from a device is written as text' {
        $ctx = @{ Server = @{ Name = 'old-n1'; Plan = @{ name = 'AZN-01'; serviceTag = 'ABC1231' } } }
        Add-ServerReportPart -Ctx $ctx -Key 'hardware' -Title 'Hardware' -Lines @((New-RptLine 'H-1' 'OK' 'the firmware is UEFI'))
        Add-ServerReportPart -Ctx $ctx -Key 'checker' -Title 'Checker' -Lines @((New-RptLine 'M-1' 'MISSING' '1 critical: AllFlash'))
        Add-ServerReportPart -Ctx $ctx -Key 'firewall' -Title 'The way to Azure' -Lines @((New-RptLine 'W-1' 'NOT CHECKED' 'no answer'))
        $ports = @([pscustomobject]@{ Port = 'NIC1'; Hears = '<script>alert(1)</script> switch-a' })
        Add-ServerReportPart -Ctx $ctx -Key 'cables' -Title 'Cables' -Lines @((New-RptLine 'N-1' 'OK' 'hears <b>switch-a</b>')) -Rows $ports
        $step = @{ Data = @{ Pages = @() } }
        Invoke-ServerReportStep -Ctx $ctx -Step $step
        @($step.Data.Pages).Count | Should -Be 3
        (Test-ServerReportStep -Step $step).Ok | Should -BeTrue
        $ready = Get-RptPage 'HyperV-Node.readiness-AZN-01.html'
        $ready | Should -Match '<span class="pill warn">not ready</span>'
        $ready | Should -Match 'Do for M-1'
        $ready | Should -Not -Match 'W-1|N-1'
        (Get-RptPage 'HyperV-Node.firewall-AZN-01.html') | Should -Match '<span class="pill info">open</span>'
        $switch = Get-RptPage 'HyperV-Node.switch-AZN-01.html'
        $switch | Should -Match 'hears &lt;b&gt;switch-a&lt;/b&gt;'
        $switch | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt; switch-a'
        $switch | Should -Not -Match '<script'
        $switch | Should -Match '<th>HEARS</th>'
    }

    # Given a run in which the hardware was read and Microsoft's checker was not; When the readiness page is written;
    # Then the part of the checker stands in it as one line that reads NOT CHECKED and names task 13.3, and the page
    # reads open; and with both parts read and every line OK the page reads ready; So that a server never reads as
    # ready on the half of the assessment that was run; As measured by the text of the page.
    It 'S-SRPT-5: a part that no task read stands in its page as not checked, and the page never reads ready on a half' {
        $ctx = @{ Server = @{ Name = 'old-n1'; Plan = @{ name = 'AZN-01'; serviceTag = 'ABC1231' } } }
        Add-ServerReportPart -Ctx $ctx -Key 'hardware' -Title 'Hardware' -Lines @((New-RptLine 'H-1' 'OK' 'the firmware is UEFI'))
        Invoke-ServerReportStep -Ctx $ctx -Step @{ Data = @{ Pages = @() } }
        $half = Get-RptPage 'HyperV-Node.readiness-AZN-01.html'
        $half | Should -Match '<span class="pill info">open</span>'
        $half | Should -Not -Match '<span class="pill ok">ready</span>'
        $half | Should -Match "<h2>Microsoft&#39;s readiness checker</h2>|<h2>Microsoft's readiness checker</h2>"
        $half | Should -Match '<td class="num">T-13\.3</td><td>Task 13\.3 has read the server</td><td><span class="pill info">NOT CHECKED</span>'
        $half | Should -Match 'Choose this step again, with task 13\.3\.'
        Add-ServerReportPart -Ctx $ctx -Key 'checker' -Title 'Checker' -Lines @((New-RptLine 'M-1' 'OK' '27 of 27 passed'))
        Invoke-ServerReportStep -Ctx $ctx -Step @{ Data = @{ Pages = @() } }
        $whole = Get-RptPage 'HyperV-Node.readiness-AZN-01.html'
        $whole | Should -Match '<span class="pill ok">ready</span>'
        $whole | Should -Not -Match 'T-13\.3'
    }

    # Given a run of step 13 that read the hardware and wrote the readiness page, and then a context that still
    # holds a part which another server's cables task read; When the step is chosen again with tasks 13.1 and 13.6
    # only, and when task 13.1 names the server in that context; Then task 13.6 is left out both times and no switch
    # page is written: nothing of another run or another server is carried over; So that a page never holds what
    # this run did not read on this server; As measured by the rows and the files.
    It 'S-SRPT-6: nothing read in another run, or on another server, reaches a page' {
        Set-HVPlanFile
        $first = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.2', '13.6' -Answers @('1', 'old-n1')
        (Get-RptRow $first).Result | Should -Be 'OK'
        $again = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.6' -Answers @('1', 'old-n1')
        (Get-RptRow $again).Result | Should -Be 'SKIP'
        $ctx = @{ Exit = $null; Restart = $false; Report = @{} }
        Add-ServerReportPart -Ctx $ctx -Key 'cables' -Title 'Cables' -Lines @((New-RptLine 'N-1' 'OK' 'read on another server'))
        Set-HVAnswers @('1', 'old-n1')
        $data = @((Get-ChapterTwoEntry -Key 13).Tasks | Where-Object { "$($_.Id)" -in '13.1', '13.6' })
        $run = Invoke-ChapterTwoSteps -Steps @($data | ForEach-Object { New-ChapterTwoFlowStep -Data $_ }) -Ctx $ctx
        (Get-RptRow $run).Result | Should -Be 'SKIP'
        @($ctx.Report.Keys).Count | Should -Be 0
        [System.IO.File]::Exists((Get-RptPath 'HyperV-Node.switch-AZN-01.html')) | Should -BeFalse
    }

    # Given a server whose name in the plan gives no file name (it is empty, or holds no letter, digit or hyphen);
    # When its pages are named and written; Then the page takes the service tag, then the name of today, and only
    # with none of them the word SERVER; So that the pages of two servers never replace each other; As measured by
    # the names and the file.
    It 'S-SRPT-7: a name that gives no file name falls back to the service tag, so two servers never share a page' {
        Get-ServerReportName -File 'readiness' -Names @('azn-01', 'ABC1231', 'old-n1') | Should -Be 'HyperV-Node.readiness-AZN-01.html'
        Get-ServerReportName -File 'readiness' -Names @('', 'ABC1231', 'old-n1') | Should -Be 'HyperV-Node.readiness-ABC1231.html'
        Get-ServerReportName -File 'switch' -Names @('***', ' ', 'old-n1') | Should -Be 'HyperV-Node.switch-OLD-N1.html'
        Get-ServerReportName -File 'firewall' -Names @('..', '', '') | Should -Be 'HyperV-Node.firewall-SERVER.html'
        $ctx = @{ Server = @{ Name = 'old-n1'; Plan = @{ name = '..'; serviceTag = 'ABC1231' } } }
        Add-ServerReportPart -Ctx $ctx -Key 'firewall' -Title 'The way to Azure' -Lines @((New-RptLine 'W-1' 'OK' 'answers'))
        $step = @{ Data = @{ Pages = @() } }
        Invoke-ServerReportStep -Ctx $ctx -Step $step
        @($step.Data.Pages | ForEach-Object { [System.IO.Path]::GetFileName("$_") }) | Should -Be @('HyperV-Node.firewall-ABC1231.html')
        (Get-RptPage 'HyperV-Node.firewall-ABC1231.html') | Should -Match '<span class="pill ok">ready</span>'
    }

    # Given the step in a session that cannot ask; When its page is shown; Then task 13.6 is named as a real task
    # that writes files and reads no server; So that the operator knows what the step leaves behind; As measured by
    # the lines of the page.
    It 'S-SRPT-4: the step names task 13.6 as real: it writes files, and every task of the step is real' {
        Set-HVPlanFile
        Set-HVCanAsk $false
        $global:HVLines.Clear()
        $null = Invoke-ChapterTwoEntry -Key 13
        @(Get-HVLineMatch '^WARN IN THIS VERSION every task of this step does its work for real').Count | Should -Be 1
        $said = 'INFO 13.6 The reports (real in this version): it writes files of its own, and changes nothing else'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
    }
}
