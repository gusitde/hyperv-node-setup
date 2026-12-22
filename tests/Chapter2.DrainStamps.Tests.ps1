# Step 11 of chapter 2: the stamps of the record and the way back (S-DSTMP-1 to S-DSTMP-9), after the third review
# of 2.6.0. The resume sends the cluster the failback that the record allows; a resume that is noted at once, before
# the node goes back into the VM placement, lets a later run finish only that part, or leave it open and go on with
# another node; and whatever is paused in between, a node that belongs to the placement goes back into it. The stand-in
# is Helpers/Extra.Drain.ps1. No test reaches a real cluster. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-StmRun {
        param([string[]]$Answers)
        return (Invoke-HVEntryRun -Key 11 -Ids @('11.1', '11.2', '11.3', '11.4', '11.5', '11.6') -Answers $Answers)
    }
    function script:Get-StmRecord {
        param([string]$Name = 'AZL-RUN')
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.drain.json'
        return ([System.IO.File]::ReadAllText($path) | ConvertFrom-Json).records.$Name
    }
    # RUN-N1 paused by this wizard, taken out of the VM placement and resumed, while its return into the placement
    # failed: it is up, and the return is open.
    function script:Set-StmOpen {
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1', 'y')
        $global:HVDrain.PlacementInFailsOnce = 'The connection to the VM placement was reset.'
        $null = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
        Clear-StmWorld
    }
    function script:Clear-StmWorld { $global:HVDrain.Calls.Clear(); $global:HVLines.Clear(); $global:HVConsole.Clear() }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 11: what the resume sends to the cluster' {
    # Given the real function that resumes a node, with the one call that reaches a node replaced; When it resumes
    # RUN-N1 with -NoFailback, and then without it; Then the node is sent with NoFailback, and then with Immediate; So
    # that the failback that the record allows is the one the cluster gets; As measured by what the call was handed.
    It 'S-DSTMP-1: the resume hands the cluster NoFailback for a node found paused, and Immediate otherwise' {
        Mock Invoke-ChapterTwoOnServer { $script:Handed = @($Arguments); $script:Text = "$Script" }
        Invoke-ChapterTwoDrainResume -Via 'RUN-N2' -Node 'RUN-N1' -NoFailback
        @($script:Handed) | Should -Be @('RUN-N1', 'NoFailback')
        $script:Text | Should -Match 'Resume-ClusterNode -Name \$Name -Failback \$How'
        Invoke-ChapterTwoDrainResume -Via 'RUN-N2' -Node 'RUN-N1'
        @($script:Handed) | Should -Be @('RUN-N1', 'Immediate')
    }
}

Describe 'Step 11: a way back that ended halfway' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-HVJoin; Install-HVJoinMocks; Set-HVDrain; Install-HVDrainMocks
        $script:DrainStorageTries = 3
    }

    # Given RUN-N1 paused by this wizard and taken out of the VM placement, then resumed, and the return into the VM
    # placement failing right after the resume; When step 11 is chosen again and "put it back now" is chosen; Then the
    # record says that the node was resumed and that its return into the placement is open, task 11.1 says so, the tasks
    # of the pause are left out, task 11.6 puts the node back into the placement after its name was typed, without
    # resuming it again, and the record notes it; So that a way back that ended halfway is finished, and nothing is done
    # twice; As measured by the stamps of the record, the line, the rows and the calls.
    It 'S-DSTMP-2: a resume that is noted at once lets a later run put the node back into the VM placement, and only that' {
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1', 'y')
        $global:HVDrain.PlacementInFailsOnce = 'The connection to the VM placement was reset.'
        $back = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
        $back.Rows[5].Result | Should -Be 'FAIL'
        $record = Get-StmRecord
        "$([bool]"$($record.resumedAt)")|$($record.placementPending)|$([bool]"$($record.placementInAt)")" | Should -Be 'True|True|False'
        $global:HVLines.Clear(); $global:HVDrain.Calls.Clear()
        $rest = Invoke-StmRun -Answers @('2', '1', 'RUN-N1')
        $rest.Exit | Should -Be 0
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $text | Should -Match 'INFO RUN-N1 was resumed by this wizard on \S+, and its return into the VM placement of Azure Local is still open: until'
        @($rest.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'SKIP', 'SKIP', 'SKIP', 'SKIP', 'OK')
        $rest.Rows[1].Detail | Should -Be 'RUN-N1 was resumed in an earlier run: only its return into the VM placement is left (task 11.6)'
        @($global:HVDrain.Calls) | Should -Be @('placement in RUN-N1 on RUN-N2')
        $done = Get-StmRecord
        "$($done.placementPending)|$([bool]"$($done.placementInAt)")|$([bool]"$($done.waitEndedAt)")" | Should -Be 'False|True|True'
    }

    # Given RUN-N1 paused by this wizard and taken out of the VM placement, and a VM placement that cannot be read when
    # the node is resumed; When task 11.6 runs, and when step 11 is chosen again with the placement readable; Then the
    # row of the first run reads GAPS and says that the placement could not be read, the record keeps the return open,
    # and the second run offers it; So that a node is never left out of the placement without a word; As measured by
    # the rows, the record and the calls.
    It 'S-DSTMP-3: a VM placement that cannot be read keeps the return of the node open for a later run' {
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1', 'y')
        $global:HVDrain.PlacementFails = 'Access is denied'
        $global:HVDrain.Calls.Clear()
        $back = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
        $back.Rows[5].Result | Should -Be 'GAPS'
        $back.Rows[5].Detail | Should -Match 'whether RUN-N1 is in the VM placement of Azure Local could not be read: choose this step again\z'
        (Get-StmRecord).placementPending | Should -BeTrue
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2')
        # the placement still cannot be read: the check says so, and that task 11.6 is left out, instead of a return that is not made
        $still = Invoke-StmRun -Answers @('2', '1')
        "$($still.Rows[0].Result)|$($still.Rows[5].Result)" | Should -Be 'GAPS|SKIP'
        $still.Rows[0].Detail | Should -Match ('\ARUN-N1 was resumed on \S+; the VM placement of Azure Local could not be read \(Access is denied\): ' +
            'its return stays open, choose this step again\z')
        $global:HVDrain.PlacementFails = ''
        $global:HVDrain.Calls.Clear()
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1')
        @($global:HVDrain.Calls) | Should -Be @('placement in RUN-N1 on RUN-N2')
    }

    # Given RUN-N1 up, and its return into the VM placement still open; When step 11 is chosen again, that is left open,
    # and RUN-N2 is paused, and resumed in the run after it; and RUN-N1 is put back in the run after that; Then each run
    # asks about RUN-N1 first, RUN-N2 is paused and resumed as ever while the record of RUN-N1 is kept beside its own,
    # the return is made when it is chosen, and no later run asks again; So that a return that fails never keeps the
    # step from the other nodes, and is never lost; As measured by the questions, the calls and the two records.
    It 'S-DSTMP-4: an open return may stay open while another node is paused, and is asked again until it is made' {
        Set-StmOpen
        $other = Invoke-StmRun -Answers @('2', '2', '2', 'RUN-N2', 'n')
        @($other.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'SKIP', 'OK', 'SKIP')
        $asked = $global:HVConsole -join ' '
        $asked | Should -Match '1\) Put RUN-N1 back into the VM placement now \(task 11\.6\)'
        $asked | Should -Match '2\) Leave that open and choose a node: this step asks again the next time'
        @($global:HVDrain.Calls) | Should -Be @('pause RUN-N2 on RUN-N1')
        $kept = Get-StmRecord 'AZL-RUN/RUN-N1'
        "$((Get-StmRecord).node)|$($kept.node)|$($kept.placementPending)" | Should -Be 'RUN-N2|RUN-N1|True'
        Clear-StmWorld
        $null = Invoke-StmRun -Answers @('2', '2', '2', 'RUN-N2')
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N2 on RUN-N1')
        Clear-StmWorld
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1')
        @($global:HVDrain.Calls) | Should -Be @('placement in RUN-N1 on RUN-N2')
        "$((Get-StmRecord 'AZL-RUN/RUN-N1').placementPending)|$([bool]"$((Get-StmRecord).resumedAt)")" | Should -Be 'False|True'
        Clear-StmWorld
        $null = Invoke-StmRun -Answers @('2', '1', 'no')
        ($global:HVConsole -join ' ') | Should -Not -Match 'What is done with RUN-N1'
    }

    # Given RUN-N1 up and out of the VM placement, its return still open, in the record of the cluster, and in another
    # try in a record that was set aside for RUN-N2; When that is left open, RUN-N1 itself is paused again, and is
    # resumed in the run after it; Then its new record says that it belongs to the placement, though the placement does
    # not hold it, the resume puts it back, and no later run asks about it; So that a node that is paused twice never
    # stays out of the placement without a word; As measured by the record, the calls and the questions.
    It 'S-DSTMP-5: a node that is paused again while its return is open goes back into the VM placement at the end' {
        foreach ($aside in $false, $true) {
            Set-HVDrain
            Set-StmOpen
            if ($aside) {
                $null = Invoke-StmRun -Answers @('2', '2', '2', 'RUN-N2', 'n')
                $null = Invoke-StmRun -Answers @('2', '2', '2', 'RUN-N2')
                Clear-StmWorld
            }
            $again = Invoke-StmRun -Answers @('2', '2', '1', 'RUN-N1')
            $again.Rows[3].Detail | Should -Be 'RUN-N1 is not in the VM placement of Azure Local: nothing to do'
            "$((Get-StmRecord).node)|$((Get-StmRecord).inPlacement)" | Should -Be 'RUN-N1|True' -Because "set aside: $aside"
            Clear-StmWorld
            $null = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
            @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2', 'placement in RUN-N1 on RUN-N2') -Because "set aside: $aside"
            Clear-StmWorld
            $null = Invoke-StmRun -Answers @('2', '1', 'no')
            ($global:HVConsole -join ' ') | Should -Not -Match 'What is done with RUN-N1' -Because "set aside: $aside"
        }
    }

    # Given RUN-N1 up and out of the VM placement, its return still open; When that is left open, RUN-N1 itself is chosen
    # again, and its pause is answered no, or is refused by the cluster, and the step is chosen once more; Then the step
    # asks about the return again, names the time of the first resume, puts the node back when that is chosen, and asks no
    # more after that; So that a node that is chosen and then not paused never stays out of the placement without a word;
    # As measured by the record, the questions and the calls.
    It 'S-DSTMP-8: an open return is not lost when the same node is chosen again and then is not paused' {
        foreach ($word in 'no', 'RUN-N1') {
            Set-HVDrain
            Set-StmOpen
            $since = ConvertTo-DrainTime (Get-StmRecord).resumedAt
            if ($word -eq 'RUN-N1') { $global:HVDrain.PauseRefused = 'The cluster could not pause the node.' }
            $null = Invoke-StmRun -Answers @('2', '2', '1', $word)
            $record = Get-StmRecord
            "$($record.node)|$($record.pausedAt)|$(ConvertTo-DrainTime $record.returnOpen)" | Should -Be "RUN-N1||$since" -Because $word
            $global:HVDrain.PauseRefused = ''
            Clear-StmWorld
            $rest = Invoke-StmRun -Answers @('2', '1', 'RUN-N1')
            $rest.Rows[0].Detail | Should -Be "RUN-N1 was resumed on ${since}: task 11.6 puts it back into the VM placement of Azure Local" -Because $word
            @($global:HVDrain.Calls) | Should -Be @('placement in RUN-N1 on RUN-N2') -Because $word
            $done = Get-StmRecord
            "$(ConvertTo-DrainTime $done.resumedAt)|$($done.returnOpen)|$([bool]"$($done.placementInAt)")" | Should -Be "$since||True" -Because $word
            Clear-StmWorld
            $null = Invoke-StmRun -Answers @('2', '1', 'no')
            ($global:HVConsole -join ' ') | Should -Not -Match 'What is done with RUN-N1' -Because $word
        }
    }

    # Given RUN-N1 paused by this wizard and taken out of the VM placement; When it is resumed, its return into the placement
    # fails, and the task is tried again at once (r); and when the storage still catches up while the placement cannot be
    # read; Then the node is resumed once, the second try makes only the return, and the row that says that the placement
    # was not read also says that no other node may be paused yet; So that nothing is resumed twice, and one gap never
    # hides another; As measured by the calls and the row.
    It 'S-DSTMP-9: a task 11.6 that is tried again never resumes twice, and its row names every gap' {
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1', 'y')
        $global:HVDrain.PlacementInFailsOnce = 'The connection to the VM placement was reset.'
        Clear-StmWorld
        $back = Invoke-StmRun -Answers @('2', '2', 'RUN-N1', 'r', 'RUN-N1')
        $back.Rows[5].Result | Should -Be 'OK'
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2', 'placement in RUN-N1 on RUN-N2')
        "$([bool]"$((Get-StmRecord).resumedAt)")|$((Get-StmRecord).placementPending)" | Should -Be 'True|False'

        Set-HVDrain
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1', 'y')
        $global:HVDrain.PlacementFails = 'Access is denied'
        $global:HVDrain.Jobs = 2
        $busy = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
        $busy.Rows[5].Result | Should -Be 'GAPS'
        $busy.Rows[5].Detail | Should -Match ('the storage still catches up \(2 storage job\(s\) run\): pause no other node until it is done; ' +
            'whether RUN-N1 is in the VM placement of Azure Local could not be read: choose this step again\z')
    }

    # Given a VM placement that cannot be read when RUN-N1 is recorded and paused; When the step is chosen again with the
    # placement readable, RUN-N1 stays paused, and task 11.4 takes it out of the placement; and a later run resumes it;
    # Then the record says from then on that RUN-N1 belongs to the placement, and the resume puts it back; So that what
    # the wizard took out it also puts back; As measured by the record and the calls.
    It 'S-DSTMP-6: a node that a later run takes out of the VM placement is noted as one of it, and goes back into it' {
        $global:HVDrain.PlacementFails = 'Access is denied'
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1')
        "$((Get-StmRecord).inPlacement)" | Should -Be 'False'
        $global:HVDrain.PlacementFails = ''
        $null = Invoke-StmRun -Answers @('2', '1', 'y')
        "$((Get-StmRecord).inPlacement)" | Should -Be 'True'
        Clear-StmWorld
        $null = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2', 'placement in RUN-N1 on RUN-N2')
    }

    # Given RUN-N1 resumed by this wizard, its return into the VM placement still open, and paused again by somebody
    # else, with drain; When step 11 is chosen again and RUN-N1 is chosen, and it is resumed in the run after it; Then
    # nothing is asked about the return while the node is paused, the node is taken as found paused, the resume moves
    # no workload, and the node goes back into the placement; So that a paused node is never put into the placement,
    # and its return is not lost either; As measured by the questions, the record and the calls.
    It 'S-DSTMP-7: a node with an open return that somebody else paused is taken as found, and goes back when it is resumed' {
        Set-StmOpen
        Invoke-HVDrainPause -Node 'RUN-N1'
        $null = Invoke-StmRun -Answers @('2', '1')
        ($global:HVConsole -join ' ') | Should -Not -Match 'What is done with RUN-N1'
        "$((Get-StmRecord).node)|$((Get-StmRecord).found)|$((Get-StmRecord).inPlacement)" | Should -Be 'RUN-N1|True|True'
        @($global:HVDrain.Calls).Count | Should -Be 0
        $null = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2 without failback', 'placement in RUN-N1 on RUN-N2')
    }
}
