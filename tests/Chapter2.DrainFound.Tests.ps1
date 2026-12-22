# Step 11 of chapter 2 with a node that is paused already, by somebody else (S-DFND-1 to S-DFND-8), on the owner's
# word of 21 December 2026: "if the node is already paused we need to detect that and move on". Task 11.1 finds the
# node paused and reads that it is empty; task 11.2 notes it in the record as found paused; it is not paused again;
# the VM placement, the verification and step 12 go on from there. A node found paused that still holds a role or a
# VM of its own stops the step: nothing is moved for it. Such a node is resumed without failback; a record of the
# wizard's own that lacks the time of the pause is never read as a node found paused; and a line that could not be
# read never reads as "taken". The stand-in is Helpers/Extra.Drain.ps1. No test reaches a real cluster. Fictional
# names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Step 11 with the answers of the person: the second cluster of the list, its first node, yes to the VM placement.
    function script:Invoke-FndRun {
        param([string[]]$Answers = @('2', '1', 'y'))
        return (Invoke-HVEntryRun -Key 11 -Ids @('11.1', '11.2', '11.3', '11.4', '11.5', '11.6') -Answers $Answers)
    }
    function script:Get-FndText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-FndRecord {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.drain.json'
        if (-not [System.IO.File]::Exists($path)) { return $null }
        return ([System.IO.File]::ReadAllText($path) | ConvertFrom-Json).records.'AZL-RUN'
    }
    # RUN-N1 paused by somebody else, before the wizard: with drain, so that what was on it is on RUN-N2 now.
    function script:Set-FndPausedEmpty {
        $w = $global:HVDrain
        $w.Nodes['RUN-N1'].State = 'Paused'
        foreach ($vm in @($w.Vms | Where-Object { $_.On -eq 'RUN-N1' })) { $vm.On = 'RUN-N2' }
        foreach ($role in @($w.Services | Where-Object { $_.Owner -eq 'RUN-N1' -and $_.Kind -ne 'AvailableStorage' })) { $role.Owner = 'RUN-N2' }
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 11 with a node that is paused already' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoin
        Install-HVJoinMocks
        Set-HVDrain
        Install-HVDrainMocks
        $script:DrainStorageTries = 3
    }

    # Given RUN-N1 paused by somebody else, with drain, so that it holds nothing; When step 11 runs and RUN-N1 is
    # chosen; Then task 11.1 says that it is paused already and reads four lines OK (D-6 in place of D-4 and D-5), task
    # 11.2 notes it in the record as found paused, task 11.3 is left out, the node leaves the VM placement, task 11.5
    # reads the volumes, the way back is left out, no pause is made; and step 12 takes the node of the record; So that
    # a node that was paused beforehand is taken as it is, and the work moves on; As measured by the rows, the calls,
    # the record and the line of step 12.
    It 'S-DFND-1: a node paused already and empty is taken as it is: recorded as found, not paused again, and the step moves on' {
        Set-FndPausedEmpty
        $run = Invoke-FndRun
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'SKIP', 'OK', 'OK', 'SKIP')
        $run.Rows[0].Detail | Should -Be 'RUN-N1 is paused already and empty: it is taken as it is (4 of 4 lines are OK)'
        $run.Rows[1].Detail | Should -Be 'the record is there: RUN-N1 of AZL-RUN, 0 VM(s), 0 role(s); found paused'
        $run.Rows[2].Detail | Should -Be 'RUN-N1 is paused already, and empty (task 11.1): it is not paused again'
        $run.Rows[3].Detail | Should -Be 'RUN-N1 is out of the VM placement of Azure Local; it holds RUN-N2'
        $run.Rows[5].Detail | Should -Be 'this run takes RUN-N1 as it was found, paused: to resume it, choose this step again'
        @($global:HVDrain.Calls) | Should -Be @('placement out RUN-N1 on RUN-N2')
        $text = Get-FndText
        $text | Should -Match 'INFO RUN-N1 is paused already, not by this wizard: it is not paused again\. Task 11\.1 reads that it is empty\.'
        $text | Should -Match 'OK D-1 the 1 other node\(s\) are up; RUN-N1 is paused already\.'
        $text | Should -Match 'OK D-6 RUN-N1 is paused already, owns no role, and no VM lies on it\.'
        $text | Should -Not -Match 'D-4 |D-5 '
        $record = Get-FndRecord
        "$($record.node)|$($record.found)|$([bool]"$($record.pausedAt)")|$([bool]"$($record.resumedAt)")" | Should -Be 'RUN-N1|True|True|False'
        $hand = Get-HandPausedLine -Hand @{ Node = 'RUN-N1'; Record = (Read-ChapterTwoDrainRecord -Cluster 'AZL-RUN') } -Cluster (Get-HVDrainCluster)
        "$($hand.Result)|$($hand.Found)" | Should -Match '\AOK\|RUN-N1 is paused since \S+, when step 11 found it paused \(not by this wizard\)\z'
    }

    # Given RUN-N1 paused by somebody else without drain, so that a VM and a service of the cluster are still on it, and
    # a VM that is no role of the cluster lies on it; When step 11 runs and RUN-N1 is chosen; Then D-6 is MISSING and
    # names each, with how they move, the step stops there, and nothing is recorded or changed; and when the record of
    # a node found paused is read again, the step says so, and asks whether it stays paused; So that a node is never
    # handed over with a workload on it; As measured by the row, the line, the calls, the record and the question.
    It 'S-DFND-2: a node paused already that still holds a role or a VM of its own stops the step; nothing is moved for it' {
        $global:HVDrain.Nodes['RUN-N1'].State = 'Paused'
        $global:HVDrain.Vms[1].Clustered = $false
        $run = Invoke-FndRun
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'STOP'
        $run.Rows[0].Detail | Should -Be 'RUN-N1 is paused already, and is not taken: 3 of 4 lines are OK; MISSING: D-6'
        $text = Get-FndText
        $text | Should -Match 'FAIL D-6 MISSING: RUN-N1 is paused already, and still holds vm-a; Cloud Management; vm-b \(no role of the cluster\)\.'
        $text | Should -Match 'or resume RUN-N1 and choose step 11 again: it then pauses the node with drain\.'
        @($global:HVDrain.Calls).Count | Should -Be 0
        (Get-FndRecord) | Should -BeNullOrEmpty
        # a record of a node found paused, read again: the step says how it came to be paused, and asks what is done
        Set-HVDrain
        Set-FndPausedEmpty
        $null = Invoke-FndRun
        $global:HVLines.Clear()
        $again = Invoke-FndRun -Answers @('2', '1')
        $again.Rows[0].Detail | Should -Match '\ARUN-N1 is paused since \S+, when step 11 found it paused \(not by this wizard\): it stays paused\z'
        (Get-FndText) | Should -Match 'INFO RUN-N1 was found paused on \S+ \(not by this wizard\)\. Its record names 0 VM\(s\)\. It is still paused\.'
    }

    # Given the record of RUN-N1 as a node that step 11 found paused, by somebody else; When step 11 is chosen again
    # and "resume" is answered, with the name of the node typed; Then the choice and the question say that no workload
    # is moved back, the node is resumed without failback, it goes back into the VM placement that the step took it out
    # of, nothing moves to it, and the record notes the resume; So that the wizard never moves workloads that it did
    # not move away, and says so before the yes; As measured by the question, the command, the call, the VMs and the
    # record.
    It 'S-DFND-3: a node that was found paused is resumed without failback, and the question says that nothing is moved' {
        Set-FndPausedEmpty
        $null = Invoke-FndRun
        $global:HVDrain.Calls.Clear(); $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVPrompts.Clear()
        $again = Invoke-FndRun -Answers @('2', '2', 'RUN-N1')
        $again.Exit | Should -Be 0
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2 without failback', 'placement in RUN-N1 on RUN-N2')
        @($global:HVDrain.Vms | Where-Object { $_.On -eq 'RUN-N1' }).Count | Should -Be 0
        $all = ((@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join ' ') -replace '\s+', ' '
        $all | Should -Match '2\) Resume RUN-N1: no workload is moved back to it \(task 11\.6\)'
        $all | Should -Match 'Resume RUN-N1\? Step 11 found it paused: no workload is moved back to it\.'
        $all | Should -Match 'Resume-ClusterNode -Name RUN-N1 -Failback NoFailback \(on RUN-N2\)'
        $all | Should -Match 'INFO No workload is moved: step 11 found the node paused, and moved none away\.'
        $all | Should -Not -Match 'come home'
        [bool]"$((Get-FndRecord).resumedAt)" | Should -BeTrue
    }

    # Given step 11 pausing RUN-N1 itself (task 11.3 answered with the name), the cluster draining it, and the read of
    # the node after the pause failing, so that the end of the pause is not noted; When step 11 is chosen again, the
    # pause is said to be this wizard's, and resume is answered; Then the step says that the end was not noted and asks
    # who paused the node, the record is completed with the time that pause started (not the time the record was
    # written), keeps its two VMs and is not marked found, and the resume brings the workloads home; So that the only
    # list of what was on the node is never written over, and what this wizard moved comes back; As measured by the
    # stamps, the line, the question, the record, the calls and the VMs.
    It 'S-DFND-4: a pause that this wizard started and did not note is read by its stamp, completed from it, and resumed with failback' {
        # a clock that goes on by one second at each stamp: the record and the start of the pause differ
        $script:Tick = 0
        Mock Get-ChapterTwoDrainNow { $script:Tick++; '2026-12-22T10:00:{0:d2}Z' -f $script:Tick }
        $global:HVDrain.StateFailsOnce = 'The RPC server is unavailable.'
        $first = Invoke-FndRun -Answers @('2', '1', 'RUN-N1')
        $first.Rows[2].Result | Should -Be 'FAIL'
        # PowerShell 7 hands a time of the file back as a date, Windows PowerShell as text: both as the wizard writes it
        $was = Get-FndRecord
        $started = ConvertTo-DrainTime $was.pauseStartedAt
        "$($started -gt (ConvertTo-DrainTime $was.recordedAt))|$([bool]"$($was.pausedAt)")" | Should -Be 'True|False'
        # nobody answers who paused the node: nothing is written into the record
        (Invoke-FndRun -Answers @('2')).Rows[0].Result | Should -Be 'FAIL'
        "$((Get-FndRecord).pausedAt)" | Should -BeNullOrEmpty
        $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVDrain.Calls.Clear()
        $again = Invoke-FndRun -Answers @('2', '1', '2', 'RUN-N1')
        $again.Exit | Should -Be 0
        (Get-FndText) | Should -Match ("INFO The record of step 11 names RUN-N1: this wizard started to pause it on $([regex]::Escape($started)), " +
            'and how that ended was not noted\. RUN-N1 is paused now, by that or by somebody else since\.')
        ($global:HVConsole -join ' ') | Should -Match 'Who paused RUN-N1\?.*1\) This wizard: .*2\) Somebody else, or you do not know: '
        $record = Get-FndRecord
        "$($record.node)|$($record.found)|$(@($record.vms).Count)|$(ConvertTo-DrainTime $record.pausedAt)" | Should -Be "RUN-N1|False|2|$started"
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2')
        @($global:HVDrain.Vms | Where-Object { $_.On -eq 'RUN-N1' }).Count | Should -Be 2
    }

    # Given a record of RUN-N1 whose pause never ran here (task 11.3 was answered no), and RUN-N1 paused afterwards by
    # somebody else; When step 11 is chosen again, and then once more to resume; Then a line says that the record holds
    # no start of a pause by this wizard and that the node is read as paused by somebody else, no text calls it paused by
    # this wizard, nothing is written before the node is chosen, it is taken as found paused, and its resume moves
    # nothing back to it; So that the wizard never fails back workloads that it did not move away; As measured by the
    # lines, the record and the calls.
    It 'S-DFND-6: a record whose pause never ran, for a node that somebody else paused, is not read as the wizard own pause' {
        $null = Invoke-FndRun -Answers @('2', '1', 'no')
        "$((Get-FndRecord).pauseStartedAt)" | Should -BeNullOrEmpty
        Set-FndPausedEmpty
        $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVDrain.Calls.Clear()
        $second = Invoke-FndRun
        $second.Rows[0].Detail | Should -Match '\ARUN-N1 is paused already and empty: it is taken as it is'
        $text = Get-FndText
        $says = 'INFO The record of step 11 names RUN-N1, written on \S+, and holds no start of a pause by this wizard: '
        $text | Should -Match "$($says)RUN-N1 is read as paused by somebody else\. The record stays as it is until a node is chosen\."
        $text | Should -Not -Match 'paused by this wizard'
        [bool](Get-FndRecord).found | Should -BeTrue
        $global:HVDrain.Calls.Clear()
        $null = Invoke-FndRun -Answers @('2', '2', 'RUN-N1')
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2 without failback', 'placement in RUN-N1 on RUN-N2')
    }

    # Given step 11 pausing RUN-N1 itself (task 11.3 answered with the name), and a cluster that refuses the pause, so
    # that RUN-N1 stays up; When somebody else pauses RUN-N1 later and step 11 is chosen again, and then once more to
    # resume; Then the failed task says that the node is up and is paused by choosing the step again, the record holds no
    # start of a pause any more, the node is taken as found paused, and its resume moves nothing back to it; So that a
    # pause that failed never stands for the one of somebody else; As measured by the rows, the stamp and the calls.
    It 'S-DFND-7: a pause that failed leaves no start in the record: the node is found paused when somebody else pauses it later' {
        $global:HVDrain.PauseRefused = 'The cluster could not pause the node.'
        $first = Invoke-FndRun -Answers @('2', '1', 'RUN-N1')
        $first.Rows[2].Detail | Should -Be ('the pause did not end as it must (The cluster could not pause the node.). RUN-N1 is up now ' +
            'and owns 3 role(s): choose this step again to pause it')
        "$((Get-FndRecord).pauseStartedAt)|$((Get-FndRecord).pausedAt)" | Should -Be '|'
        $global:HVDrain.PauseRefused = ''
        Set-FndPausedEmpty
        $global:HVDrain.Calls.Clear()
        (Invoke-FndRun).Rows[0].Detail | Should -Match '\ARUN-N1 is paused already and empty: it is taken as it is'
        $global:HVDrain.Calls.Clear()
        $null = Invoke-FndRun -Answers @('2', '2', 'RUN-N1')
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2 without failback', 'placement in RUN-N1 on RUN-N2')
    }

    # Given step 11 asking the cluster to pause RUN-N1, a cluster that refuses it, and the read of the node after it failing
    # too, so that the record keeps the start of a pause that never ran; When somebody else pauses RUN-N1 later, steps 10
    # and 11 are chosen, and "somebody else, or you do not know" is answered; Then neither step says that this wizard paused
    # the node, the record is marked as found paused with the time of now and keeps its two VMs, and the resume moves no
    # workload back; So that the wizard never fails back what it did not move away, also when it cannot know; As measured by
    # the lines, the record and the calls.
    It 'S-DFND-8: a pause whose start alone is noted is never called the wizard own pause before a person said so' {
        $global:HVDrain.PauseRefused = 'The cluster could not pause the node.'
        $global:HVDrain.StateFailsOnce = 'The RPC server is unavailable.'
        (Invoke-FndRun -Answers @('2', '1', 'RUN-N1')).Rows[2].Result | Should -Be 'FAIL'
        "$([bool]"$((Get-FndRecord).pauseStartedAt)")|$((Get-FndRecord).pausedAt)" | Should -Be 'True|'
        $global:HVDrain.PauseRefused = ''
        Set-FndPausedEmpty
        $global:HVLines.Clear(); $global:HVDrain.Calls.Clear()
        Set-PlanNode -Plan @{ Cluster = (Get-HVDrainCluster); Node = ''; Gone = '' }
        (Get-FndText) | Should -Match ('INFO RUN-N1 is the node that is freed first: this wizard started to pause it on \S+, and how that ended was ' +
            'not noted \(step 11 asks\)\.')
        $again = Invoke-FndRun -Answers @('2', '2', '2', 'RUN-N1')
        $again.Rows[0].Detail | Should -Match '\ARUN-N1 is paused since \S+, when step 11 found it paused \(not by this wizard\): task 11\.6 resumes it\z'
        (Get-FndText) | Should -Match 'INFO RUN-N1 was found paused on \S+ \(not by this wizard\)\. Its record names 2 VM\(s\)\. It is still paused\.'
        $record = Get-FndRecord
        "$($record.found)|$(@($record.vms).Count)|$((ConvertTo-DrainTime $record.pausedAt) -ge (ConvertTo-DrainTime $record.pauseStartedAt))" |
            Should -Be 'True|2|True'
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2 without failback')
        (Get-FndText) | Should -Not -Match 'paused by this wizard'
    }

    # Given RUN-N1 paused by somebody else, and its VMs cannot be read; When step 11 runs and RUN-N1 is chosen; Then
    # line D-6 is NOT CHECKED, the row of task 11.1 reads GAPS and says that the node is not taken yet, never that it is
    # empty, and the tasks after it are left out; So that a node is never called empty on a read that failed; As
    # measured by the row, the line and the calls.
    It 'S-DFND-5: a node found paused whose VMs could not be read is not called empty, and is not taken' {
        Set-FndPausedEmpty
        $global:HVDrain.Unread['RUN-N1'] = 'Access is denied'
        $run = Invoke-FndRun
        $run.Rows[0].Result | Should -Be 'GAPS'
        $not = '\ARUN-N1 is paused already; not every line was read, so it is not taken yet: 3 of 4 lines are OK; NOT CHECKED: D-6\z'
        $run.Rows[0].Detail | Should -Match $not
        $run.Rows[0].Detail | Should -Not -Match 'empty'
        (Get-FndText) | Should -Match 'WARN D-6 NOT CHECKED: the VMs of RUN-N1 could not be read: Access is denied'
        $run.Rows[1].Detail | Should -Match 'task 11\.1 did not read everything as it must be \(D-6 NOT CHECKED\): a drain is not started on a guess'
        @($global:HVDrain.Calls).Count | Should -Be 0
    }
}
