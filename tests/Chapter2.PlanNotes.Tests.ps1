# The notes that steps 12 to 14 keep of a server, when task 9.2 is answered again with other servers (S-PARAM-11), and
# when step 14 and task 9.2 work at the same time in two windows (S-PARAM-12 to S-PARAM-15, S-PARAM-18, S-PARAM-23). The notes stand in the
# parameters file under the number of the server in the plan, and belong to the server with its service tag. The test goes
# the whole way: the notes, the questions of task 9.2, and what step 14 then does to the server that took the place. The
# stand-ins: Helpers/Extra.Server.ps1, Extra.Idrac.ps1, Extra.Install.ps1 and Extra.OtherWindow.ps1: no test reaches a real
# server or a real iDRAC. Fictional names only. ASCII only.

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
        Get-HVNotesText | Should -Be "OLD-N1+OLD-N2|5+3|OLD-N1, $when+|$when+|+"
        (Set-NotesServers -Numbers 2, 1).Rows[0].Result | Should -Be 'OK'
        (@((Read-ChapterTwoParameters).servers | ForEach-Object { $_.serviceTag }) -join '+') | Should -Be 'ABC1232+ABC1231'
        Get-HVNotesText | Should -Be "OLD-N2+OLD-N1|3+5|+OLD-N1, $when|+$when|+"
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
        Get-HVNotesText | Should -Be "OLD-N2+|3+|+|+|$done+"
        (Set-NotesServers -Numbers 3, 2).Rows[0].Result | Should -Be 'OK'
        Get-HVNotesText | Should -Be "+OLD-N2|+3|+|+|+$done"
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
            Get-HVNotesText | Should -Be ($case[2] -f $done)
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
        Mock Test-ChapterTwoAzureWindow { if ($global:HVSwap) { Set-HVOtherWindow -Numbers $global:HVSwap; $global:HVSwap = $null }; $false }
        (Set-NotesServers -Numbers 1, 2).Rows[0].Result | Should -Be 'OK'
        $global:HVSwap | Should -BeNullOrEmpty -Because 'the other window saved its plan meanwhile'
        Get-HVNotesText | Should -Be "OLD-N1+OLD-N2|5+3|+|+|$done+"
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
        Get-HVNotesText | Should -Be "+OLD-N1|+|+|+$when|+"
        "$([bool](Get-InstallServerStarted -Index '1'))|$([bool](Get-InstallServerStarted -Index '2'))" | Should -Be 'False|True'
    }

    # Given an install of server 1 that ends in one window while the questions of task 9.2 stand open in another; When this
    # window reads the parameters file in the very moment in which the other one puts its new text in the place of the old, so
    # that no file is there, at each of the reads that a write makes; Then it looks again, up to five times, and finds the file: the
    # note of the end is kept, every other note and section stays, and task 14.3, for a server that does not answer, forces nothing;
    # and a file that is not there at all reads as none at once, and one that stays closed is never taken for an empty one; So that a
    # server that is finished is never switched off hard, and no answer is lost, for a read that came a moment too early; As
    # measured by the lists and the sections in the file, the looks, the row and what the iDRAC got.
    It 'S-PARAM-18: a file that another window is just writing is looked at again: no note and no section of it is lost' {
        $when = [DateTime]::UtcNow.AddMinutes(-50).ToString('yyyy-MM-dd HH:mm') + ' UTC'
        $names = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } }
        $notes = { [ordered]@{ bootDisks = [ordered]@{ '2' = 3 }; started = [ordered]@{ '1' = $when } } }
        $begun = { Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = $names; install = (& $notes) }) }
        $global:HVGone = @{ At = 0; Reads = 0; Waits = 0; Back = 3 }
        $script:State = ${function:Get-ChapterTwoFileState}
        Mock Get-ChapterTwoFileState {
            $global:HVGone.Reads++
            if ($global:HVGone.Reads -eq $global:HVGone.At) { [System.IO.File]::Move($Path, "$Path.new") }
            return (& $script:State -Path $Path)
        }
        Mock Start-Sleep -ParameterFilter { $Milliseconds -eq 20 } -MockWith {
            $global:HVGone.Waits++
            $file = Get-ChapterTwoParametersPath
            if ($global:HVGone.Waits -eq $global:HVGone.Back) { [System.IO.File]::Move("$file.new", $file) }
        }
        & $begun
        $sections = @((Read-ChapterTwoParameters).Keys) -join ','
        $sections | Should -Match 'servers.*prepare,install\z'
        foreach ($at in 1, 2, 3) {
            & $begun
            $global:HVGone = @{ At = $at; Reads = 0; Waits = 0; Back = 3 }
            Save-InstallServerDone -Index '1'
            "$($global:HVGone.Reads) reads, $($global:HVGone.Waits) waits" | Should -Be '3 reads, 3 waits' -Because "the file was away at read $at"
            Get-HVNotesText | Should -Be "OLD-N1+|+3|+|+|$((Get-InstallKept).done.'1')+"
            @((Read-ChapterTwoParameters).Keys) -join ',' | Should -Be $sections
        }
        & $begun
        $script:Asked = ${function:Read-ParametersAll}
        Mock Read-ParametersAll { & $script:Asked -Bag $Bag; Save-InstallServerDone -Index '1'; $global:HVGone = @{ At = 1; Reads = 0; Waits = 0; Back = 3 } }
        (Set-NotesServers -Numbers 1, 2).Rows[0].Result | Should -Be 'OK'
        $global:HVGone.Waits | Should -Be 3
        Get-HVNotesText | Should -Be "OLD-N1+|+3|+|+|$((Get-InstallKept).done.'1')+"
        $global:HVServers = @{}
        $global:HVInstall.Answers = $false
        $global:HVInstall.ShutsDown = $false
        $global:HVAnswers.Clear()
        $row = @((Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3' -Answers '1', 'y', 'root', 'ABC1231').Rows | Where-Object { $_.Id -eq '14.3' })[0]
        "$($row.Result): $($row.Detail)" | Should -Match '\AFAIL: .*Nothing was forced'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
        $path = Get-ChapterTwoParametersPath
        $global:HVGone = @{ At = 0; Reads = 0; Waits = 0; Back = 0 }
        $held = [System.IO.File]::Open($path, 'Open', 'Read', 'None')
        try { { Save-ChapterTwoParameters -Sections ([ordered]@{ who = @{} }) } | Should -Throw '*cannot be read (?*). It is never written over*' }
        finally { $held.Close() }
        $global:HVGone.Waits | Should -Be 4
        [System.IO.File]::Move($path, "$path.new")
        (Get-ChapterTwoParametersState).State | Should -Be 'none'
        $global:HVGone.Waits | Should -Be 8 -Because 'a new text whose window ended before it was in its place is waited for, and not for ever'
        [System.IO.File]::Delete("$path.new")
        (Get-ChapterTwoParametersState).State | Should -Be 'none'
        $global:HVGone.Waits | Should -Be 8 -Because 'without a file and without a new text there is nothing to wait for'
    }

    # Given an install of server 1 that ends now; When another window reads the parameters file at the moment at which the end is
    # noted, so that the old text cannot be replaced; Then the note is written as soon as that window lets go of the file, within
    # five tries; and a file that stays held fails the write, and what it says stays whole; and When another window writes at the same
    # moment, takes the new text along, and leaves no file, or its own; Then the file stands there after with every section it had, the
    # note, and what the other window wrote; So that a server that is finished is never taken for one whose install broke off, and no
    # answer is lost; As measured by the notes, the tries and the sections in the file.
    It 'S-PARAM-23: a write that meets another window is done again: the note of the end is kept, and so is the whole file' {
        $path = Get-ChapterTwoParametersPath
        $global:HVGone = @{ Waits = 0; Back = 3; Held = [System.IO.File]::Open($path, 'Open', 'Read', 'Read') }
        Mock Start-Sleep -ParameterFilter { $Milliseconds -eq 20 } -MockWith {
            $global:HVGone.Waits++
            if ($global:HVGone.Waits -eq $global:HVGone.Back) { $global:HVGone.Held.Close() }
        }
        Save-InstallServerDone -Index '1'
        "$((Get-InstallKept).done.'1')" | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
        $global:HVGone.Waits | Should -Be 3
        $text = [System.IO.File]::ReadAllText($path)
        $global:HVGone = @{ Waits = 0; Back = 99; Held = [System.IO.File]::Open($path, 'Open', 'Read', 'Read') }
        try { { Save-ChapterTwoParameters -Sections ([ordered]@{ who = @{} }) } | Should -Throw }
        finally { $global:HVGone.Held.Close() }
        $global:HVGone.Waits | Should -Be 4
        [System.IO.File]::ReadAllText($path) | Should -Be $text
        $had = @((Read-ChapterTwoParameters).Keys)
        Mock Move-Item -ParameterFilter { "$LiteralPath" -like '*.newcluster.json.new' -and -not $global:HVGone.Took } -MockWith {
            $global:HVGone.Took = $true
            $file = [System.IO.File]::ReadAllText($Destination) | ConvertFrom-Json
            foreach ($gone in $LiteralPath, $Destination) { [System.IO.File]::Delete($gone) }
            $file | Add-Member -NotePropertyName theirs -NotePropertyValue 'written by the other window' -Force
            if ($global:HVGone.Theirs) { [System.IO.File]::WriteAllText($Destination, (ConvertTo-Json -InputObject $file -Depth 6)) }
            throw 'the new text is not there'
        }
        foreach ($theirs in $false, $true) {
            $global:HVGone = @{ Waits = 0; Back = 99; Took = $false; Theirs = $theirs }
            Save-InstallServerDone -Index '2'
            "$($global:HVGone.Took), $($global:HVGone.Waits) wait" | Should -Be 'True, 1 wait'
            $now = Read-ChapterTwoParameters
            @($had | Where-Object { @($now.Keys) -notcontains $_ }) | Should -BeNullOrEmpty -Because "the other window left its file: $theirs"
            "$($now.theirs)" | Should -Be @('', 'written by the other window')[[int]$theirs]
            @((Get-InstallKept).done.Keys) -join ',' | Should -Be '1,2'
        }
    }

    # Given an install of server 1 that runs in one window; When task 9.2 is answered in another window meanwhile, so that the two
    # servers change places, or that another server takes the place of the one that is installed; and the install then ends, or
    # breaks off; Then its note stands under the new number of its own server, and nowhere when the plan does not hold it any more;
    # the server that took the place has no note; So that a server which may carry workloads is never taken for one whose install
    # broke off, and switched off hard; As measured by the lists in the file and what task 14.3 reads of the server in the place.
    It 'S-PARAM-13: a note of step 14 goes to the server that it worked on, also when task 9.2 gave its place to another one meanwhile' {
        Mock Save-ChapterTwoScreen {
            if ($global:HVSwap) { Set-HVOtherWindow -Numbers $global:HVSwap; $global:HVSwap = $null }
            $false
        }
        foreach ($case in @(@('AZN-01', @(2, 1), 'done'), @('WIN-A1B2C3', @(2, 1), 'started'), @('WIN-A1B2C3', @(3, 2), ''), @('AZN-01', @(3, 2), ''))) {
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
            # a server that the plan does not hold any more has no number: nothing is kept, not even under an empty one
            [System.IO.File]::ReadAllText((Get-ChapterTwoParametersPath)) | Should -Not -Match '""\s*:'
        }
    }
}
