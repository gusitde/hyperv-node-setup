# The notes that steps 12 to 14 keep of a server, when task 9.2 is answered again with other servers (S-PARAM-11), and
# when step 14 and task 9.2 work at the same time in two windows (S-PARAM-12 to S-PARAM-15). The notes stand in the
# parameters file under the number of the server in the plan, and belong to the server with its service tag. The test goes
# the whole way: the notes, the questions of task 9.2, and what step 14 then does to the server that took the place. The
# stand-ins: Helpers/Extra.Server.ps1, Extra.Idrac.ps1 and Extra.Install.ps1: no test reaches a real server or a real
# iDRAC. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Task 9.2 answered again: every value stays but the servers, which are typed in the order of these numbers.
    function script:Set-NotesServers {
        param([int[]]$Numbers)
        $typed = @($Numbers | ForEach-Object { "azn-0$_"; "abc123$_"; "10.10.60.1$_"; "10.10.50.1$_" })
        $global:HVAnswers.Clear()
        return (Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (@('1', '2', '', '', '', '', '') + $typed + @('', '1', '', '', '', '', '', '', '', '')))
    }
    # What task 9.2 in another window saves meanwhile: the plan with these servers, in this order, and the notes that go
    # with them.
    function script:Set-NotesOtherWindow {
        param([int[]]$Numbers)
        $servers = @($Numbers | ForEach-Object { [ordered]@{ name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" } })
        for ($i = 0; $i -lt $servers.Count; $i++) { $servers[$i].order = $i + 1 }
        $sections = [ordered]@{ servers = $servers }
        $notes = Get-ParametersMovedNotes -File (Read-ChapterTwoParameters) -Servers $servers
        foreach ($name in @($notes.Keys)) { $sections[$name] = $notes[$name] }
        Save-ChapterTwoParameters -Sections $sections
    }
    # The lists of the notes as one text: what each holds for server 1 and for server 2 of the plan.
    function script:Get-NotesText {
        $file = Read-ChapterTwoParameters
        $lists = @($file.prepare.namesToday, $file.install.bootDisks, $file.install.readBefore, $file.install.started, $file.install.done)
        return (@($lists | ForEach-Object { "$($_.'1')+$($_.'2')" }) -join '|')
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVServers, HVServerReads, HVKnown, HVEnded, HVSwap, HVGone -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Task 9.2 answered again: what is noted of a server goes with its service tag' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 2
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        $net = @{ Address = '10.10.50.20'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2', '10.10.50.3') }
        $global:HVKnown = @{ Domain = 'corp.example'; Network = $net; TimeZone = 'W. Europe Standard Time'; TimeServers = @('dc01.corp.example')
            None = @(); Unread = @() }
        Mock Get-ChapterTwoKnown { $global:HVKnown }
        Mock Get-ChapterTwoUnitsBelow { @() }
        Mock Test-ChapterTwoAzureWindow { $false }
    }

    # Given the first server of the plan, on which an install of this wizard began and broke off within the last day,
    # and notes of both servers; When task 9.2 is answered again with the two servers the other way round, and later
    # with a new server in place of the one whose install broke off; Then each note stands under the new number of its
    # own server, that it was installed too, and the notes of the server that left are gone; and When task 14.3 runs for the server that is first
    # now, which does not answer; Then nobody says that its old system is gone, it is asked to shut down, and nothing is
    # forced; So that a server which may carry workloads is never taken for another one and switched off hard; As
    # measured by the lists in the file, the words of the question and the changes that the iDRAC got.
    It 'S-PARAM-11: the notes of a server go with its service tag: a server that takes a place in the plan never gets the notes of the one before' {
        $when = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm') + ' UTC'
        $install = [ordered]@{ bootDisks = [ordered]@{ '1' = 5; '2' = 3 }; readBefore = [ordered]@{ '1' = "OLD-N1, $when" }
            started = [ordered]@{ '1' = $when } }
        $names = [ordered]@{ '1' = 'OLD-N1'; '2' = 'OLD-N2' }
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = $names }; install = $install })
        (Set-NotesServers -Numbers 1, 2).Rows[0].Result | Should -Be 'OK'
        Get-NotesText | Should -Be "OLD-N1+OLD-N2|5+3|OLD-N1, $when+|$when+|+"
        (Set-NotesServers -Numbers 2, 1).Rows[0].Result | Should -Be 'OK'
        (@((Read-ChapterTwoParameters).servers | ForEach-Object { $_.serviceTag }) -join '+') | Should -Be 'ABC1232+ABC1231'
        Get-NotesText | Should -Be "OLD-N2+OLD-N1|3+5|+OLD-N1, $when|+$when|+"
        # neither system answers: the one is being installed, and the other cannot be reached
        $global:HVServers = @{}
        Set-HVIdrac -Number 2
        $global:HVInstall.ShutsDown = $false
        $global:HVAnswers.Clear()
        $global:HVPrompts.Clear()
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3' -Answers '1', 'y', 'root', 'ABC1232'
        $row = @($run.Rows | Where-Object { $_.Id -eq '14.3' })[0]
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Match 'Nothing was forced\. Nobody could read it'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
        $said = (@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join ' ' -replace '\s+', ' '
        $said | Should -Match 'Shut down AZN-02 \(service tag ABC1232\) now\? Nobody could read what runs on it\.'
        $said | Should -Not -Match 'An install of this wizard has not ended there'
        Save-InstallServerDone -Index '1'
        $done = "$((Get-InstallKept).done.'1')"
        (Set-NotesServers -Numbers 2, 3).Rows[0].Result | Should -Be 'OK'
        Get-NotesText | Should -Be "OLD-N2+|3+|+|+|$done+"
        (Set-NotesServers -Numbers 3, 2).Rows[0].Result | Should -Be 'OK'
        Get-NotesText | Should -Be "+OLD-N2|+3|+|+|+$done"
    }

    # Given two windows of the wizard on one folder: an install of server 1 that runs in the first, and task 9.2 in the second;
    # When the install ends while the questions of task 9.2 stand open, and its answers are saved after that, with the servers in
    # the same places and then in other ones; Then the note that the server is installed stays with it, and the note that its
    # install has not ended is gone; and When step 14 is chosen again for it and its old name does not answer; Then task 14.3 is
    # left out and its iDRAC gets nothing; So that a server that is finished, and may be a node of the new cluster by then, is
    # never switched off on a note that is out of date; As measured by the lists in the file, the row and what the iDRAC got.
    It 'S-PARAM-12: an install that ends while the questions of task 9.2 stand open stays noted, and the server is not switched off' {
        $when = [DateTime]::UtcNow.AddMinutes(-50).ToString('yyyy-MM-dd HH:mm') + ' UTC'
        $begun = { [ordered]@{ bootDisks = [ordered]@{ '1' = 5 }; readBefore = [ordered]@{ '1' = "OLD-N1, $when" }; started = [ordered]@{ '1' = $when } } }
        $names = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } }
        Mock Test-ChapterTwoAzureWindow { $global:HVEnded++; if ($global:HVEnded -eq 1) { Save-InstallServerDone -Index '1' }; $false }
        foreach ($case in @(@(2, 1, '+OLD-N1|+5|+|+|+{0}'), @(1, 2, 'OLD-N1+|5+|+|+|{0}+'))) {
            $global:HVEnded = 0
            Set-HVPlanFile -Servers 2
            Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = $names; install = (& $begun) })
            (Set-NotesServers -Numbers $case[0], $case[1]).Rows[0].Result | Should -Be 'OK'
            $global:HVEnded | Should -BeGreaterThan 0
            $done = "$(@((Get-InstallKept).done.Values)[0])"
            $done | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
            Get-NotesText | Should -Be ($case[2] -f $done)
        }
        $global:HVServers = @{}
        $global:HVInstall.Answers = $true
        $global:HVInstall.ShutsDown = $false
        $global:HVAnswers.Clear()
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3' -Answers '1', 'y', 'root', 'ABC1231'
        $row = @($run.Rows | Where-Object { $_.Id -eq '14.3' })[0]
        "$($row.Result): $($row.Detail)" | Should -Match '\ASKIP: AZN-01 was installed by this wizard \(.* UTC\), and its new system answers at 10\.10\.50\.11'
        @($global:HVInstall.Sent) | Should -BeNullOrEmpty
    }

    # Given server 1, which this wizard installed, and task 9.2 open in this window; When task 9.2 in another window takes that
    # server out of the plan meanwhile, and this window then saves its answers with it; Then the file says again that it was
    # installed and how it was called, beside what it says of the other server; and task 14.3 is left out for it; So that two
    # windows with two answers never offer to shut a finished server down; As measured by the lists in the file and the row.
    It 'S-PARAM-14: a server that another window took out of the plan, and this one puts back, keeps what was noted of it' {
        $names = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1'; '2' = 'OLD-N2' } }
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = $names; install = [ordered]@{ bootDisks = [ordered]@{ '1' = 5; '2' = 3 } } })
        Save-InstallServerDone -Index '1'
        $done = "$((Get-InstallKept).done.'1')"
        $global:HVSwap = @(2)
        Mock Test-ChapterTwoAzureWindow { if ($global:HVSwap) { Set-NotesOtherWindow -Numbers $global:HVSwap; $global:HVSwap = $null }; $false }
        (Set-NotesServers -Numbers 1, 2).Rows[0].Result | Should -Be 'OK'
        $global:HVSwap | Should -BeNullOrEmpty -Because 'the other window saved its plan meanwhile'
        Get-NotesText | Should -Be "OLD-N1+OLD-N2|5+3|+|+|$done+"
        $global:HVServers = @{}
        $global:HVInstall.Answers = $true
        $global:HVAnswers.Clear()
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3' -Answers '1', 'y', 'root', 'ABC1231'
        "$(@($run.Rows | Where-Object { $_.Id -eq '14.3' })[0].Result)|$(@($global:HVInstall.Sent).Count)" | Should -Be 'SKIP|0'
    }

    # Given an install of server 1 that this wizard began, and task 9.2 in which the two servers change places; When the file
    # cannot be read at the moment before it is written, for another window is putting its own text in its place; Then the notes
    # go with their server all the same, from what the file held before the questions, and step 14 names no install for the
    # server that took the place; So that no server is switched off hard on a note of another one; As measured by the lists in
    # the file.
    It 'S-PARAM-15: a file that cannot be read for a moment, before task 9.2 writes it, leaves no note in the wrong place' {
        $when = [DateTime]::UtcNow.AddMinutes(-50).ToString('yyyy-MM-dd HH:mm') + ' UTC'
        $names = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } }
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = $names; install = [ordered]@{ started = [ordered]@{ '1' = $when } } })
        $global:HVGone = 0
        $script:Asked = ${function:Read-ParametersAll}
        $script:State = ${function:Get-ChapterTwoFileState}
        Mock Read-ParametersAll { & $script:Asked -Bag $Bag; $global:HVGone = 1 }
        Mock Get-ChapterTwoFileState {
            if ($global:HVGone -eq 1) { $global:HVGone = 2; return @{ State = 'none'; Sections = [ordered]@{}; Why = '' } }
            return (& $script:State -Path $Path)
        }
        (Set-NotesServers -Numbers 2, 1).Rows[0].Result | Should -Be 'OK'
        $global:HVGone | Should -Be 2 -Because 'one read after the questions found no file'
        Get-NotesText | Should -Be "+OLD-N1|+|+|+$when|+"
        "$([bool](Get-InstallServerStarted -Index '1'))|$([bool](Get-InstallServerStarted -Index '2'))" | Should -Be 'False|True'
    }

    # Given an install of server 1 that runs in one window; When task 9.2 is answered in another window meanwhile, so that the two
    # servers change places, or that another server takes the place of the one that is installed; and the install then ends, or
    # breaks off; Then its note stands under the new number of its own server, and nowhere when the plan does not hold it any more;
    # the server that took the place has no note; So that a server which may carry workloads is never taken for one whose install
    # broke off, and switched off hard; As measured by the lists in the file and what task 14.3 reads of the server in the place.
    It 'S-PARAM-13: a note of step 14 goes to the server that it worked on, also when task 9.2 gave its place to another one meanwhile' {
        Mock Save-ChapterTwoScreen {
            if ($global:HVSwap) { Set-NotesOtherWindow -Numbers $global:HVSwap; $global:HVSwap = $null }
            $false
        }
        foreach ($case in @(@('AZN-01', @(2, 1), 'done'), @('WIN-A1B2C3', @(2, 1), 'started'), @('WIN-A1B2C3', @(3, 2), ''))) {
            Set-HVPlanFile -Servers 2
            Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } }; install = [ordered]@{} })
            Set-HVIdrac
            Set-HVInstall
            $global:HVInstall.SignHost = $case[0]
            $global:HVSwap = $case[1]
            $global:HVAnswers.Clear()
            $null = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3', '14.4', '14.5' -Answers '1', 'y', 'root', 'ABC1231', 'y', '1', '', 'ABC1231'
            $global:HVSwap | Should -BeNullOrEmpty -Because 'the plan was changed while the install ran'
            $global:HVInstall.Minute | Should -BeGreaterThan 2
            $kept = Get-InstallKept
            foreach ($list in 'started', 'done') {
                $want = ''
                if ($case[2] -eq $list) { $want = '2' }
                @($kept[$list].Keys) -join ',' | Should -Be $want -Because "$($case[0]), servers $($case[1] -join '+'): $list"
            }
            Get-InstallServerStarted -Index '1' | Should -BeNullOrEmpty
        }
    }
}
