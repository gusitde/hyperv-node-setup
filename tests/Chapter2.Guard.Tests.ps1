# The guard of the servers (AzureLocalCluster/Guard) in whole runs of steps 13 and 14: an old server that step 17 has not released, or
# whose release does not hold now, is not taken, and one whose release holds is (S-DOWN-09); a node of the new cluster, and a server
# whose join was begun, is never taken (S-DOWN-13); every task asks the guard again (S-GRD-7); and an install that broke off is no dead
# end (S-GRD-8). Every run gives each answer that the tasks would ask for, the service tag included: what stops them is the
# guard alone. Its rules one by one are in
# Chapter2.GuardRules.Tests.ps1. The stand-ins: Helpers/Extra.Guard.ps1, and those of steps 13 and 14: no test reaches a real
# server or a real iDRAC. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Step 14 up to the clearing of the drives, for server $Number: its rows, and their results as one text. With -Blind nobody can
    # read its old system, and task 14.4 asks which disk is its boot mirror.
    function script:Invoke-GuardStep {
        param([int]$Number, [switch]$Blind)
        $global:HVAnswers.Clear()
        $tag = "ABC123$Number"
        $answers = @("$Number", 'y', 'root', $tag, 'y') + @('5' | Where-Object { $Blind }) + @('1', '', $tag, $tag)
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3', '14.4', '14.5', '14.7' -Answers $answers
        return @{ Rows = @($run.Rows); Results = (@($run.Rows | ForEach-Object { $_.Result }) -join ' ') }
    }
    # Task 13.1, then step 14: First is the row of 13.1.
    function script:Invoke-GuardRun {
        param([int]$Number)
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts) { $list.Clear() }
        $first = Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers "$Number", "OLD-N$Number"
        return (@{ First = $first.Rows[0] } + (Invoke-GuardStep -Number $Number))
    }
    # What a run did to the server: requests to its iDRAC, changes sent to it, images made, images offered, drives cleared.
    function script:Get-GuardHarm {
        $w = $global:HVInstall
        return "$($global:HVIdrac.Asked.Count) $($w.Sent.Count) $($w.Built) $($w.Opened) $(@($global:HVNew.Cleared).Count)"
    }
    # A run that is refused: the step ends at task 14.1, before the iDRAC is asked for anything, and says why.
    function script:Assert-GuardRefused {
        param([int]$Number, [string]$Why, [string]$First = 'STOP')
        $run = Invoke-GuardRun -Number $Number
        $run.First.Result | Should -Be $First -Because $Why
        $run.Results | Should -Be 'STOP LEFT LEFT LEFT LEFT' -Because $Why
        $run.Rows[0].Detail | Should -Match $Why
        if ($First -eq 'STOP') { $run.First.Detail | Should -Match $Why }
        Get-GuardHarm | Should -Be '0 0 0 0 0' -Because $Why
    }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Steps 13 and 14 ask the guard before they take a server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 2
        Install-HVIdracMocks
        Install-HVServerMocks
        Install-HVInstallMocks
        Install-HVNewSystemMocks -OldRead
        Install-HVGuardWorld
        Mock Get-ChapterTwoDrainCluster { @{ Volumes = @(@{ Name = 'Volume1'; State = 'Online' }); Disks = @(@{ Name = 'Volume1'; Health = 'Healthy' }) } }
    }

    # Given an old server that is switched off and has no release; one that is on, with its cluster service stopped, and has none;
    # one that is released while a VM is on another old server; one that is released and off, and was last read two days ago;
    # and one that is released and on, while the other old server is cleared; When steps 13 and 14 are chosen for it; Then
    # the first four are refused at the start of the step, and the last one is taken after its service tag was typed; So that no
    # server is erased while it or the old cluster may still carry something, and the last server is no dead end; As
    # measured by the iDRAC that was not asked, the changes, images and cleared drives that are not there, a reason that names the release,
    # the VM or the age of the read, and, in the last run, the release that goes from released to install begun to cleared.
    It 'S-DOWN-09: an old server is taken only with a release that holds now, and the last one is taken too' {
        $no = 'AZN-02 \(service tag ABC1232\) is the node OLD-N2 of the old cluster AZL-OLD, and has no release\. This version releases'
        Set-HVGuardServer -Number 2 -Off
        Assert-GuardRefused -Number 2 -First 'FAIL' -Why $no
        Set-HVGuardServer -Number 2
        $global:HVServers['OLD-N2'].Facts.Cluster = 'Stopped'
        $global:HVServers['OLD-N2'].Facts.Database = $true
        Assert-GuardRefused -Number 2 -Why ($no -replace '\AAZN-02', '')
        Set-HVRelease -States @{ ABC1232 = 'released'; ABC1233 = 'released' }
        $global:HVServers['OLD-N3'].Facts.VMs = 1
        Assert-GuardRefused -Number 2 -Why 'step 17 released .*\(service tag ABC1232\), but the old node OLD-N3 has 1 VM\(s\) now\. No old server is'
        Set-HVRelease -States @{ ABC1232 = 'released'; ABC1233 = 'cleared' } -Hours 49
        Set-HVGuardServer -Number 2 -Off
        $old = 'AZN-02 \(service tag ABC1232\) does not answer, and was last read without a VM too long ago \(\S+ \S+ UTC, 49 hours ago\)\. Switch it on'
        Assert-GuardRefused -Number 2 -First 'FAIL' -Why $old
        (Get-GuardRelease -Tag 'ABC1232').State | Should -Be 'released'

        Set-HVGuardServer -Number 2
        $global:HVNew.OnDrives[1] = { $global:HVGuard.Seen += (Get-GuardRelease -Tag 'ABC1232').State }
        $run = Invoke-GuardRun -Number 2
        "$($run.First.Result): $($run.First.Detail)" | Should -Be 'OK: OLD-N2 (tag ABC1232) is server 2 of the parameters; released by step 17, no VM'
        $run.Results | Should -Be 'OK OK OK OK OK'
        $power = @($global:HVInstall.Sent | Where-Object { $_ -like '*ComputerSystem.Reset*' } | ForEach-Object { ($_ -split ' ')[-1] })
        $power | Should -Be @('GracefulShutdown', 'On')
        "$($global:HVInstall.Built)|$(@($global:HVNew.Cleared) -join ',')" | Should -Be '1|0,1,2,3'
        "$($global:HVGuard.Seen -join '+')|$((Get-GuardRelease -Tag 'ABC1232').State)" | Should -Be 'install begun|cleared'
        $said = (@($global:HVConsole) -join ' ') -replace '\s+', ' '
        $said | Should -Match 'Step 17 released it\. With this install the volumes of the old cluster most likely go offline for good'
        $said | Should -Match 'Step 17 released this server: what these drives hold of the old cluster is given up\.'
    }

    # Given a release is written; the first server, which runs the new cluster, and a freed server that has joined it are each
    # switched off; in a third run the new cluster cannot be read; in a fourth a join record names the server as started;
    # When step 14 is chosen for that server and every question would be answered with its service tag; Then it is refused each time,
    # before the power is read; So that the server that holds the only copy of the VMs is never installed again or cleared; As measured by
    # no request to its iDRAC, no install image, no start from the virtual drive and no cleared drive in any of the runs, and a
    # reason that names the new cluster or the join; before the new cluster is formed, the same server is taken as today.
    It 'S-DOWN-13: a node of the new cluster, or a server whose join was begun, is never installed again or cleared' {
        Set-HVRelease -States @{ ABC1232 = 'cleared'; ABC1233 = 'released' }
        $node = 'is a node of the new cluster AZL-NEW, which carries the VMs\. The repair of a node is work with Microsoft Support'
        $global:HVGuard.Nodes['AZN-02'] = @{ Cluster = 'AZL-NEW'; Tag = 'ABC1232'; On = $true }
        Set-HVGuardServer -Number 1 -Off
        Assert-GuardRefused -Number 1 -First 'FAIL' -Why "AZN-01 \(service tag ABC1231\) $node"
        $global:HVGuard.Nodes['AZN-01'].On = $true
        Set-HVGuardServer -Number 2 -Off
        Assert-GuardRefused -Number 2 -First 'FAIL' -Why "AZN-02 \(service tag ABC1232\) $node"
        $global:HVGuard.Nodes['AZN-01'].On = $false
        $unread = 'the new cluster AZL-NEW counts as formed \(the directory holds an account of that name\), and its nodes could not be read now ' +
            '\(no server of the plan answers as a node of it; letter C of the first page reads its servers into the plan\): ' +
            'nobody knows whether AZN-02 \(service tag ABC1232\) is one of them'
        Assert-GuardRefused -Number 2 -First 'FAIL' -Why $unread
        $global:HVGuard.Nodes['AZN-01'].On = $true
        $global:HVGuard.Nodes.Remove('AZN-02')
        Set-HVJoinNote -Tag 'ABC1232' -State 'started'
        $begun = 'the join of AZN-02 \(service tag ABC1232\) to the cluster AZL-NEW was begun and has not ended \(the record of step 18\)'
        Assert-GuardRefused -Number 2 -First 'FAIL' -Why $begun

        Set-HVGuardEarly
        Set-HVGuardServer -Number 1
        $run = Invoke-GuardRun -Number 1
        "$($run.First.Result) $($run.Results)" | Should -Be 'OK OK OK OK OK OK'
        "$($global:HVInstall.Built)|$(@($global:HVNew.Cleared) -join ',')" | Should -Be '1|0,1,2,3'
    }

    # Given a server that the guard takes when step 14 is chosen; When another window notes that its join has begun, right before
    # the guard is asked for task 14.1, 14.3, 14.4 or 14.5, while the question of 14.5 stands open, before task 14.7, or while
    # the question of 14.7 stands open; Then that task ends the run with the reason, and says that nothing was changed; So that
    # a question that stood open for hours, or a step that took hours, does no harm to a server that became needed meanwhile; As
    # measured by the rows, the start from the virtual drive that was not sent, the image that was not made and the drives.
    It 'S-GRD-7: every task of step 14 asks the guard before it does anything, and again after the typed word' {
        Set-HVGuardEarly
        $global:HVIdrac.Asked.Clear()
        foreach ($case in @(@(1, 'STOP LEFT LEFT LEFT LEFT', '0 0|0|0'), @(2, 'OK FAIL LEFT LEFT LEFT', '0 0|0|0'), @(3, 'OK OK FAIL LEFT LEFT', '1 0|0|0'),
                @(4, 'OK OK OK FAIL LEFT', '1 0|1|0'), @(5, 'OK OK OK FAIL LEFT', '1 0|1|0'), @(6, 'OK OK OK OK FAIL', '1 1|1|0'),
                @(7, 'OK OK OK OK FAIL', '1 1|1|0'), @(8, 'OK OK OK OK OK', '1 1|1|4'))) {
            [System.IO.File]::Delete((Get-GuardFilePath -Kind 'join'))
            Save-ChapterTwoParameters -Sections ([ordered]@{ install = [ordered]@{ done = [ordered]@{} } })
            Set-HVGuardServer -Number 1
            $null = Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers '1', 'OLD-N1'
            $global:HVGuard.Asks = 0
            $global:HVGuard.OnAsk = @{ $case[0] = { Set-HVJoinNote -Tag 'ABC1231' -State 'started' } }
            $run = Invoke-GuardStep -Number 1
            $run.Results | Should -Be $case[1] -Because "the join began before question $($case[0])"
            $sent = @($global:HVInstall.Sent)
            $down = @($sent | Where-Object { $_ -like '*GracefulShutdown' }).Count
            $up = @($sent | Where-Object { $_ -like '*Reset On' }).Count
            $harm = "$down $up|$($global:HVInstall.Built)|$(@($global:HVNew.Cleared).Count)"
            $harm | Should -Be $case[2] -Because "the join began before question $($case[0])"
            if ($case[0] -eq 8) { continue }
            $why = @($run.Rows | Where-Object { $_.Result -in 'STOP', 'FAIL' })[0].Detail
            $why | Should -Match 'the join of AZN-01 \(service tag ABC1231\) to the cluster AZL-NEW was begun and has not ended'
            if ($case[0] -gt 1) { $why | Should -Match '\. Nothing was changed\z' }
        }
        $global:HVGuard.Asks | Should -Be 7
    }

    # Given a released server whose install breaks off after Windows Setup has begun: its new system never calls; When the time of
    # the watch is over, and step 14 is chosen again days later; Then the release says that the install has begun, although the task
    # failed; the server, which answers under no name by then, is taken without a read, and the second install goes through to the
    # clearing of the drives; So that a server without a system is no dead end, and nobody has to change a file by hand; As
    # measured by the state of the release after each run, and the rows.
    It 'S-GRD-8: a released server whose install broke off is taken again, although nobody can read it any more' {
        Set-HVRelease -States @{ ABC1232 = 'released'; ABC1233 = 'cleared' }
        $global:HVInstall.SignAt = 0
        $first = Invoke-GuardStep -Number 2
        "$($first.Results)|$((Get-GuardRelease -Tag 'ABC1232').State)" | Should -Be 'OK OK OK FAIL LEFT|install begun'
        Set-HVRelease -States @{ ABC1232 = 'install begun'; ABC1233 = 'cleared' } -Hours 90
        $global:HVServers.Remove('OLD-N2')
        Set-HVGuardServer -Number 2
        $second = Invoke-GuardStep -Number 2 -Blind
        "$($second.Results)|$((Get-GuardRelease -Tag 'ABC1232').State)" | Should -Be 'OK OK OK OK OK|cleared'
    }
}
