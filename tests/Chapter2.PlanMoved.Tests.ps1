# Task 9.2 in another window of the wizard, while a task of step 13 or 14 works in this one: the other window gives the place of
# the server to another one (S-PARAM-16, S-PARAM-17, S-PARAM-19, S-PARAM-20). What is noted of a server stands in the parameters
# file under its number in the plan and belongs to the server with its service tag: every task reads and writes it under the
# number that the server has by then. The stand-ins: Helpers/Extra.OtherWindow.ps1, Extra.Server.ps1, Extra.Idrac.ps1,
# Extra.Install.ps1 and Extra.NewSystem.ps1: no test reaches a real server or a real iDRAC. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Step 14 for the server ABC1231, with these notes in the file; the two servers change places right after the sign-in to its
    # iDRAC. Returns the row of the last task.
    function script:Invoke-MovedRun {
        param([string[]]$Ids, [string[]]$Answers, [System.Collections.IDictionary]$Notes)
        [System.IO.File]::Delete((Get-ChapterTwoParametersPath))
        Set-HVPlanFile -Servers 2
        Save-ChapterTwoParameters -Sections $Notes
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVInstall.Sent) { $list.Clear() }
        $global:HVSwap = @(2, 1)
        $run = Invoke-HVEntryRun -Key 14 -Ids $Ids -Answers $Answers
        $global:HVSwap | Should -BeNullOrEmpty -Because 'the other window changed the plan after the sign-in'
        return @($run.Rows | Where-Object { $_.Id -eq $Ids[-1] })[0]
    }
    # Everything that the run showed and asked, as one line.
    function script:Get-MovedText { return (((@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVOldAsked', 'HVSwap'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Task 9.2 in another window gives the place of a server to another one while step 13 or 14 works on it' {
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
        Set-HVNewSystem
        Install-HVNewSystemMocks -OldRead
        # the last thing that task 14.1 does is to show the server that it signed in to: then the other window saves its plan
        $script:Rows = ${function:Get-IdracRows}
        Mock Get-IdracRows { Invoke-HVOtherWindow; & $script:Rows -Idrac $Idrac }
        # the old cluster of the paused node OLD-N1, with a volume that is offline: the drives may hold its last good copy
        $global:HVOldAsked = [System.Collections.Generic.List[string]]::new()
        Mock Get-ChapterTwoClusterNames { @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' } }
        Mock Get-ChapterTwoClusterNodeGuesses { @('OLD-N1', 'OLD-N2') }
        Mock Find-ChapterTwoClusterNode { @($Guesses)[0] }
        Mock Get-ChapterTwoDrainCluster {
            $global:HVOldAsked.Add("$Node")
            return @{ Volumes = @(@{ Name = 'Volume1'; State = 'Offline' }); Disks = @(@{ Name = 'Volume1'; Health = 'Warning' }) }
        }
        $script:When = [DateTime]::UtcNow.AddMinutes(-50).ToString('yyyy-MM-dd HH:mm') + ' UTC'
        $script:Last = 'its drives hold what may be the last good copy\. Nothing is cleared'
    }

    # Given task 13.1 for server 1, ABC1231, which answers to the name OLD-N1 and is the paused node of the old cluster; When
    # task 9.2 in another window gives its place to the other server while the session reads it, or takes it out of the plan;
    # Then the name of today is noted under the number that the server has by then, and nowhere when the plan does not hold it any
    # more: the task fails then and says so; and task 14.7, chosen later for that server, asks the old cluster, whose volume is
    # offline, and clears nothing; So that drives which may hold the last good copy of a volume are never cleared because a name
    # stood in the wrong place; As measured by the rows, the lists in the file, the node that was asked and the drives.
    It 'S-PARAM-16: the name of today goes to the server that task 13.1 read, also when task 9.2 gave its place to another one meanwhile' {
        Set-HVNewPaused
        $global:HVServers['OLD-N1'].Facts.Cluster = 'Running'
        $global:HVServers['OLD-N1'].Facts.Node = 'Paused'
        Mock Get-ChapterTwoServerFacts { Invoke-HVOtherWindow; $global:HVServers[$Server].Facts }
        $global:HVSwap = @(2, 3)
        $row = (Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers '1', 'OLD-N1').Rows[0]
        "$($row.Result): $($row.Detail)" | Should -Match "\AFAIL: .*the service tag 'ABC1231' of OLD-N1 is on no server of the parameters file"
        Get-HVNotesText | Should -Be '+|+|+|+|+'
        Set-HVPlanFile -Servers 2
        $global:HVSwap = @(2, 1)
        $global:HVAnswers.Clear()
        $row = (Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers '1', 'OLD-N1').Rows[0]
        "$($row.Result): $($row.Detail)" | Should -Be ('OK: OLD-N1 (tag ABC1231) is server 2 of the parameters; ' +
            'the node that this wizard paused in AZL-OLD, no VM')
        ($global:HVConsole -join "`n") | Should -Match 'Server\s+OLD-N1 today; AZN-01 in the new cluster \(server 2\)'
        Get-HVNotesText | Should -Be '+OLD-N1|+|+|+|+'
        $global:HVServers = @{}
        $global:HVAnswers.Clear()
        $row = @((Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.7' -Answers '2', 'y', 'root', 'ABC1231').Rows | Where-Object { $_.Id -eq '14.7' })[0]
        "$($row.Result): $($row.Detail)" | Should -Match "\AFAIL: .*this server was the node OLD-N1 of the cluster AZL-OLD .*$($script:Last)"
        "$(@($global:HVOldAsked) -join '+')|$(@($global:HVNew.Cleared) -join ',')" | Should -Be 'OLD-N2|'
    }

    # Given two servers that start the cluster together, the first one read by task 14.2, and an older firmware on an adapter of the
    # second; When the two change places in another window, first right after the sign-in to the second one, then while its
    # firmware is read; Then its firmware is compared with that of the other server, and the older one is MISSING; and a third
    # server, which joins the cluster later, is compared with none of them; So that no server is ever compared with itself and
    # called the same, or held against a start that it has no part in; As measured by the row and the line B-8.
    It 'S-PARAM-17: task 14.2 compares the firmware with the other server, also when the two change places meanwhile' {
        $plan = Get-ChapterTwoParametersPath
        [System.IO.File]::WriteAllText($plan, ([System.IO.File]::ReadAllText($plan) -replace '"serversAtStart":\s*1', '"serversAtStart": 2'))
        $begin = [System.IO.File]::ReadAllText($plan)
        $null = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.2' -Answers '1', 'y', 'root'
        $script:Read = ${function:Get-ChapterTwoFirmware}
        $script:Late = $false
        Mock Get-ChapterTwoFirmware { if ($script:Late) { $global:HVSwap = @(2, 1); Invoke-HVOtherWindow }; & $script:Read -Session $Session }
        foreach ($late in $false, $true) {
            [System.IO.File]::WriteAllText($plan, $begin)
            Set-HVIdrac -Number 2
            $global:HVIdrac.Parts[3].Version = '20.08.04'
            $script:Late = $late
            $global:HVSwap = $null
            if (-not $late) { $global:HVSwap = @(2, 1) }
            $global:HVAnswers.Clear()
            $global:HVLines.Clear()
            $row = (Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.2' -Answers '2', 'y', 'root').Rows[1]
            (@((Read-ChapterTwoParameters).servers | ForEach-Object { $_.serviceTag }) -join '+') | Should -Be 'ABC1232+ABC1231'
            "$($row.Result): $($row.Detail)" | Should -Be 'GAPS: 7 of 8 lines are OK; MISSING: B-8' -Because "swapped during the read: $late"
            (Get-MovedText) | Should -Match 'FAIL B-8 MISSING: 1 part\(s\) differ: Example 25Gb Adapter: 20\.08\.04 and 22\.5\.7 here, 22\.5\.7 on AZN-01 '
        }
        $script:Late = $false
        Set-HVPlanFile -Servers 3
        [System.IO.File]::WriteAllText($plan, ([System.IO.File]::ReadAllText($plan) -replace '"serversAtStart":\s*1', '"serversAtStart": 2'))
        Set-HVIdrac -Number 3
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts) { $list.Clear() }
        $row = (Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.2' -Answers '3', 'y', 'root').Rows[1]
        "$($row.Result): $($row.Detail)" | Should -Be 'OK: 7 of 7 lines are OK'
        (Get-MovedText) | Should -Not -Match '(OK|WARN|FAIL) B-8'
    }

    # Given step 14 for the server ABC1231, and notes of both servers in the file; When the two change places in another window right
    # after the sign-in; Then task 14.3 goes by the notes of ABC1231 alone: an install that has not ended on the other server
    # permits no hard switch-off here; the note that it was installed leaves the task out; and it is read under its own name of
    # today, and what was read is kept under its new number; So that a server which may carry workloads is never switched off on
    # the note of another one; As measured by the rows, what the iDRAC got, the words, and the lists in the file.
    It 'S-PARAM-19: task 14.3 goes by the notes of the server that it is signed in to, also when that server has another number by then' {
        $signed = '1', 'y', 'root', 'ABC1231'
        $names = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1'; '2' = 'OLD-N2' } }
        $both = [ordered]@{ started = [ordered]@{ '1' = $script:When; '2' = $script:When } }
        $row = Invoke-MovedRun -Ids '14.1', '14.3' -Answers $signed -Notes ([ordered]@{ prepare = $names; install = $both })
        "$($row.Result): $($row.Detail)" | Should -Be 'OK: AZN-01 is switched off'
        Get-HVNotesText | Should -Match "\AOLD-N2\+OLD-N1\|\+5\|\+OLD-N1, [^|]+ UTC\|$([regex]::Escape($script:When))\+\|\+\z"
        $global:HVServers = @{}
        $global:HVInstall.ShutsDown = $false
        Set-HVIdrac
        $other = [ordered]@{ started = [ordered]@{ '2' = $script:When } }
        $row = Invoke-MovedRun -Ids '14.1', '14.3' -Answers $signed -Notes ([ordered]@{ install = $other })
        "$($row.Result): $($row.Detail)" | Should -Match '\AFAIL: .*Nothing was forced\. Nobody could read it'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
        (Get-MovedText) | Should -Not -Match 'has not ended there'
        $global:HVInstall.Answers = $true
        $done = [ordered]@{ done = [ordered]@{ '1' = $script:When } }
        $row = Invoke-MovedRun -Ids '14.1', '14.3' -Answers $signed -Notes ([ordered]@{ install = $done })
        "$($row.Result): $($row.Detail)" | Should -Match "\ASKIP: AZN-01 was installed by this wizard \($($script:When)\)"
        @($global:HVInstall.Sent) | Should -BeNullOrEmpty
    }

    # Given the same; When the two change places right after the sign-in; Then task 14.4 proposes the boot disk that was read on
    # ABC1231; task 14.5 says what was read of ABC1231 before, and that nobody read it when only the other one was read; task 14.7
    # asks the old cluster of ABC1231 and clears nothing; and task 14.8, on a system that started from the wrong disk, takes back the note
    # that ABC1231 is installed, and no other; So that nothing is installed, cleared or offered again on the note of another
    # server; As measured by the words, the rows, the node that was asked, the drives and the lists in the file.
    It 'S-PARAM-20: tasks 14.4 to 14.8 go by the notes of the server that they are signed in to, also when that server has another number by then' {
        foreach ($case in @(@('1', 'its system was read as OLD-N1, '), @('2', 'Nobody read what ran on this server'))) {
            Set-HVIdrac
            Set-HVInstall
            $global:HVIdrac.Power = 'Off'
            $global:HVInstall.SignHost = 'AZN-01'
            $kept = [ordered]@{ bootDisks = [ordered]@{ '1' = 5; '2' = 3 }; readBefore = [ordered]@{ $case[0] = "OLD-N$($case[0]), $($script:When)" } }
            $typed = '1', 'y', 'root', 'y', '', '1', '', 'ABC1231'
            $row = Invoke-MovedRun -Ids '14.1', '14.3', '14.4', '14.5' -Answers $typed -Notes ([ordered]@{ install = $kept })
            $row.Result | Should -Be 'OK'
            (Get-MovedText) | Should -Match 'An earlier run read it as disk 5: Enter takes that number'
            (Get-MovedText) | Should -Match $case[1]
        }
        Set-HVIdrac
        Set-HVNewPaused
        $names = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1'; '2' = 'OLD-N2' } }
        $row = Invoke-MovedRun -Ids '14.1', '14.7' -Answers '1', 'y', 'root', 'ABC1231' -Notes ([ordered]@{ prepare = $names })
        "$($row.Result): $($row.Detail)" | Should -Match "\AFAIL: .*this server was the node OLD-N1 of the cluster AZL-OLD .*$($script:Last)"
        "$(@($global:HVOldAsked) -join '+')|$(@($global:HVNew.Cleared) -join ',')" | Should -Be 'OLD-N2|'
        $global:HVNew.Verify.StartModel = 'EXAMPLE SSD 1600'
        $global:HVNew.Verify.StartNumber = '0'
        $both = [ordered]@{ done = [ordered]@{ '1' = 'ours'; '2' = 'the other' } }
        $row = Invoke-MovedRun -Ids '14.1', '14.8' -Answers '1', 'y', 'root' -Notes ([ordered]@{ install = $both })
        "$($row.Result): $($row.Detail)" | Should -Be 'GAPS: 6 of 7 lines are OK; MISSING: V-1'
        Get-HVNotesText | Should -Be '+|+|+|+|the other+'
    }
}
