# Step 11 of chapter 2 for real: one node of the old cluster is paused with drain, and resumed (S-DRN-1 to
# S-DRN-13). The stand-ins: Helpers/Extra.Drain.ps1 for the cluster, Helpers/Extra.AddNode.ps1 for the directory.
# No test reaches a real cluster. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Step 11 with the answers of the person: the second cluster of the list, its first node, then what a test adds.
    function script:Invoke-DrnRun {
        param([string[]]$Answers = @('2', '1', 'RUN-N1', 'y'), [string[]]$Ids = @('11.1', '11.2', '11.3', '11.4', '11.5', '11.6'))
        return (Invoke-HVEntryRun -Key 11 -Ids $Ids -Answers $Answers)
    }
    function script:Get-DrnText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-DrnRecord {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.drain.json'
        if (-not [System.IO.File]::Exists($path)) { return $null }
        return ([System.IO.File]::ReadAllText($path) | ConvertFrom-Json).records.'AZL-RUN'
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 11: one node of the old cluster is paused with drain, and resumed' {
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

    # Given a cluster of two nodes that is healthy, where the VMs of the first node fit on the second; When step 11
    # runs, the node is chosen, its name is typed and the VM placement is answered with yes; Then five lines read
    # OK, the record is written before anything is changed, the node is paused from the other node, it is taken out
    # of the VM placement, every VM is seen running on the other node, and the way back is left out; So that a node
    # is emptied without a VM being stopped; As measured by the rows, the calls in their order, the record and the lines.
    It 'S-DRN-1: a healthy cluster: check, record, pause, VM placement and verify, in that order; the way back is left out' {
        $run = Invoke-DrnRun
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK', 'OK', 'SKIP')
        $run.Rows[0].Detail | Should -Be 'nothing stops the drain of RUN-N1: 5 of 5 lines are OK'
        $run.Rows[1].Detail | Should -Be 'the record is there: RUN-N1 of AZL-RUN, 2 VM(s), 1 role(s)'
        $run.Rows[2].Detail | Should -Be 'RUN-N1 is paused and owns no VM and no role'
        $run.Rows[3].Detail | Should -Be 'RUN-N1 is out of the VM placement of Azure Local; it holds RUN-N2'
        $run.Rows[4].Detail | Should -Be '2 of 2 VM(s) that ran on RUN-N1 run on another node; 2 of 2 volume(s) are online'
        $run.Rows[5].Detail | Should -Be 'this run pauses RUN-N1: to resume it, choose this step again'
        @($global:HVDrain.Calls) | Should -Be @('pause RUN-N1 on RUN-N2', 'placement out RUN-N1 on RUN-N2')
        $text = Get-DrnText
        $text | Should -Match 'OK D-1 2 of 2 node\(s\) are up\.'
        $text | Should -Match 'OK D-2 2 of 2 volume\(s\) are online and healthy; no storage job runs\.'
        $text | Should -Match 'OK D-3 RUN-N2 is left, with the witness \(Cloud Witness, online\)\.'
        $text | Should -Match 'OK D-4 the 2 running VM\(s\) of RUN-N1 \(12 GB\) fit: RUN-N2 has 80 GB free; 2 GB stay free on each node\.'
        $text | Should -Match 'OK D-5 the 2 VM\(s\) of RUN-N1 are roles of the cluster, and none is tied to the node\.'
        $record = Get-DrnRecord
        $record.node | Should -Be 'RUN-N1'
        "$($record.pausedAt)" | Should -Not -BeNullOrEmpty
        "$($record.resumedAt)" | Should -BeNullOrEmpty
        $record.inPlacement | Should -BeTrue
        @($record.vms | ForEach-Object { $_.name }) | Should -Be @('vm-a', 'vm-b')
        @($record.roles | ForEach-Object { $_.name }) | Should -Be @('Cloud Management')
        $console = $global:HVConsole -join "`n"
        $console | Should -Match '(?m)^Node RUN-N1\s+up; 160 GB of memory, 110 GB free; 2 VM\(s\) with 12 GB\s*$'
        $console | Should -Match '(?m)^To pause\s+RUN-N1\s*$'
        $console | Should -Match 'Pause RUN-N1 and move its workloads to the other nodes\?'
        $console | Should -Match 'Command: Suspend-ClusterNode -Name RUN-N1 -Drain -Wait \(on RUN-N2\)'
        $console | Should -Match '(?m)^vm-a\s+on RUN-N2, running, heartbeat OkApplicationsHealthy\s*$'
        # A task that is left out says so in one line of the task engine, which holds its name and the reason: it is not counted.
        @($global:HVLines | Where-Object { $_.Length -gt 100 -and $_ -notlike '*: not done, *' }).Count | Should -Be 0
        @($console -split "`r?`n" | Where-Object { $_.Length -gt 104 -and $_ -notlike '*: not done, *' }) | Should -BeNullOrEmpty
    }

    # Given a node whose VMs need more memory than the other node has free; When task 11.1 reads the cluster; Then
    # line D-4 is MISSING with the figures and the VM that fits nowhere, the step ends there, and nothing is
    # recorded or changed; So that a drain is never started that cannot finish; As measured by the row, the exit,
    # the calls and the record.
    It 'S-DRN-2: VMs that do not fit on another node stop the step before anything is changed' {
        $global:HVDrain.Nodes['RUN-N2'].FreeGB = 9.0
        $run = Invoke-DrnRun
        # The check of the task stopped the step, nobody did: it is "not complete" (1), not "stopped by you" (2).
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'STOP'
        $run.Rows[0].Detail | Should -Be 'RUN-N1 is not paused: 4 of 5 lines are OK; MISSING: D-4'
        $text = Get-DrnText
        $text | Should -Match 'FAIL D-4 MISSING: 1 of 2 running VM\(s\) of RUN-N1 \(12 GB\) fit; no node has room for vm-a \(8 GB\): RUN-N2 has'
        $text | Should -Match 'RUN-N2 has 9 GB free; 2 GB stay'
        $text | Should -Match 'a drain moves each VM whole to one node\.'
        @($global:HVDrain.Calls).Count | Should -Be 0
        (Get-DrnRecord) | Should -BeNullOrEmpty
    }

    # Given a VM that has a device of the node assigned to it, and a VM that is no role of the cluster; When task
    # 11.1 reads the cluster; Then line D-5 is MISSING and names each with its reason, and the step ends there; So
    # that no VM is stopped, or left behind, by a pause; As measured by the line and the calls.
    It 'S-DRN-3: a VM that is tied to its node, and a VM that is no role of the cluster, stop the step' {
        $global:HVDrain.Vms[0].Ties = @('a device of the node is assigned to it')
        $global:HVDrain.Vms[1].Clustered = $false
        $run = Invoke-DrnRun
        $run.Rows[0].Result | Should -Be 'STOP'
        $run.Rows[0].Detail | Should -Be 'RUN-N1 is not paused: 4 of 5 lines are OK; MISSING: D-5'
        $text = Get-DrnText
        $text | Should -Match 'FAIL D-5 MISSING: vm-a: a device of the node is assigned to it; vm-b: it is no role of the cluster, so a drain does not move'
        @($global:HVDrain.Calls).Count | Should -Be 0
    }

    # Given a cluster with a node that is paused by somebody, a volume that is not healthy while a job runs, and no
    # witness; When task 11.1 reads it; Then lines D-1, D-2 and D-3 are MISSING, each with what was found; So that a
    # node is paused only in a cluster that is whole and that holds without it; As measured by the lines.
    It 'S-DRN-4: a node that is not up, storage that is not at rest and a missing witness are each MISSING' {
        $global:HVDrain.Nodes['RUN-N2'].State = 'Paused'
        $global:HVDrain.Disks[1].Health = 'Warning'
        $global:HVDrain.Jobs = 3
        $global:HVDrain.Witness = @{ Kind = ''; State = '' }
        $run = Invoke-DrnRun
        $run.Rows[0].Result | Should -Be 'STOP'
        $text = Get-DrnText
        $text | Should -Match 'FAIL D-1 MISSING: RUN-N2 is paused\. Bring every node up first: a node is paused only in a cluster that is whole\.'
        $text | Should -Match 'FAIL D-2 MISSING: the virtual disk UserStorage_1 is warning; 3 storage job\(s\) run\. Wait until the storage is healthy'
        $text | Should -Match 'FAIL D-3 MISSING: RUN-N1 is the only node that is up: its workloads have no other node to go to\.'
        $global:HVLines.Clear()
        Set-HVDrain
        $global:HVDrain.Witness = @{ Kind = ''; State = '' }
        $null = Invoke-DrnRun
        (Get-DrnText) | Should -Match 'FAIL D-3 MISSING: RUN-N2 is left alone, and the cluster has no witness that is online\. Give the cluster a witness first'
    }

    # Given a node that cannot be read; When task 11.1 runs; Then the lines that need it are NOT CHECKED with the
    # reason, the row reads GAPS, and the record and the pause are left out; So that a drain is never started on a
    # guess; As measured by the rows and the calls.
    It 'S-DRN-5: a node that cannot be read is NOT CHECKED: the row reads GAPS, and the pause is left out' {
        $global:HVDrain.Unread['RUN-N2'] = 'Access is denied.'
        $run = Invoke-DrnRun
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be 'nothing stops the drain of RUN-N1: 4 of 5 lines are OK; NOT CHECKED: D-4'
        (Get-DrnText) | Should -Match 'WARN D-4 NOT CHECKED: the memory of RUN-N2 could not be read\. Read it again: a drain is not started on a guess\.'
        $run.Rows[1].Result | Should -Be 'SKIP'
        $run.Rows[2].Result | Should -Be 'SKIP'
        $run.Rows[2].Detail | Should -Be 'task 11.1 did not read everything as it must be (D-4 NOT CHECKED): a drain is not started on a guess'
        $run.Rows[3].Detail | Should -Be 'RUN-N1 was not paused in this run: task 11.3 pauses it first'
        @($global:HVDrain.Calls).Count | Should -Be 0
        ($global:HVConsole -join "`n") | Should -Match '(?m)^Node RUN-N2\s+up; not read: Access is denied\.\s*$'
    }

    # Given a healthy cluster; When the question of the pause is answered with another word than the name of the
    # node; Then nothing is paused and the step ends there, with the record written and no change made; So that a
    # node is paused only by the person who names it; As measured by the row and the calls.
    It 'S-DRN-6: the pause needs the name of the node: any other word pauses nothing' {
        $run = Invoke-DrnRun -Answers @('2', '1', 'yes')
        $run.Exit | Should -Be 2
        $run.Rows[2].Result | Should -Be 'STOP'
        @($global:HVDrain.Calls).Count | Should -Be 0
        $global:HVDrain.Nodes['RUN-N1'].State | Should -Be 'Up'
        "$((Get-DrnRecord).pausedAt)" | Should -BeNullOrEmpty
    }

    # Given a pause that the cluster does not end as it must, because one VM does not move; When task 11.3 runs;
    # Then it fails and says what the node still owns, and the record says that the node is paused; and when the
    # step is chosen again and "resume" is chosen, the node is resumed after its name was typed, what moved comes
    # home, and the record says when; So that a pause that went wrong has a sure way back; As measured by the rows,
    # the calls, the record and the world.
    It 'S-DRN-7: a pause that fails halfway leaves a record, and the step resumes the node when it is chosen again' {
        $global:HVDrain.Stuck = @('vm-a')
        $global:HVDrain.PauseFails = 'The drain could not move every role.'
        $run = Invoke-DrnRun
        $run.Exit | Should -Be 3
        $run.Rows[2].Result | Should -Be 'FAIL'
        $run.Rows[2].Detail | Should -Match 'the pause did not end as it must \(The drain could not move every role\.\)\. RUN-N1 is paused'
        $run.Rows[2].Detail | Should -Match 'RUN-N1 is paused now and owns 1 role\(s\)'
        "$((Get-DrnRecord).pausedAt)" | Should -Not -BeNullOrEmpty
        $global:HVDrain.PauseFails = ''
        $global:HVLines.Clear()
        $again = Invoke-DrnRun -Answers @('2', '2', 'RUN-N1')
        @($again.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'SKIP', 'SKIP', 'SKIP', 'SKIP', 'OK')
        $again.Rows[0].Detail | Should -Match '\ARUN-N1 is paused by this wizard since \S+: task 11\.6 resumes it\z'
        $again.Rows[1].Detail | Should -Match '\ARUN-N1 is paused by this wizard since \S+ \(the record of step 11\)\z'
        $again.Rows[5].Detail | Should -Be 'RUN-N1 is up and owns 3 role(s); the storage is healthy and at rest'
        @($global:HVDrain.Calls) | Should -Be @('pause RUN-N1 on RUN-N2', 'resume RUN-N1 on RUN-N2')
        @($global:HVDrain.Vms | Where-Object { $_.On -eq 'RUN-N1' } | ForEach-Object { $_.Name }) | Should -Be @('vm-a', 'vm-b')
        "$((Get-DrnRecord).resumedAt)" | Should -Not -BeNullOrEmpty
        $said = 'RUN-N1 was paused by this wizard on \S+\. Its record names 2 VM\(s\)\. It is still paused\.'
        ($global:HVConsole -join "`n") | Should -Match $said
    }

    # Given a node that this wizard paused and took out of the VM placement; When the step is chosen again and the
    # node is resumed while the storage still catches up at the end of the wait; Then the node is resumed, it is put
    # into the VM placement again, the jobs are shown while they run, and the row reads GAPS and says that no other
    # node is paused until the storage is done; So that the way back restores what the way in changed, and says
    # when it is safe to go on; As measured by the calls, the placement, the lines and the row.
    It 'S-DRN-8: the way back puts the node into the VM placement again, and waits for the storage' {
        $null = Invoke-DrnRun
        $global:HVLines.Clear()
        foreach ($jobs in 4, 4, 2, 2) { $global:HVDrain.JobsAfter.Enqueue($jobs) }
        $global:HVDrain.Jobs = 2
        $again = Invoke-DrnRun -Answers @('2', '2', 'RUN-N1')
        $again.Rows[5].Result | Should -Be 'GAPS'
        $again.Rows[5].Detail | Should -Match 'RUN-N1 is up and owns 3 role\(s\); the storage still catches up \(2 storage job\(s\) run\)'
        $again.Rows[5].Detail | Should -Match 'pause no other node until it is done\z'
        $calls = @('pause RUN-N1 on RUN-N2', 'placement out RUN-N1 on RUN-N2', 'resume RUN-N1 on RUN-N2', 'placement in RUN-N1 on RUN-N2')
        @($global:HVDrain.Calls) | Should -Be $calls
        @($global:HVDrain.Placement.Nodes | Sort-Object) | Should -Be @('RUN-N1', 'RUN-N2')
        @($global:HVLines | Where-Object { $_ -like 'INFO The storage catches up: * storage job(s) run.' }).Count | Should -BeGreaterThan 0
        $back = 'INFO RUN-N1 goes back into the VM placement of Azure Local (New-MocPhysicalNode).'
        @($global:HVLines | Where-Object { $_ -eq $back }).Count | Should -Be 1
    }

    # Given a node that this wizard paused; When the step is chosen again and the node is left paused; Then nothing
    # is paused or resumed, the VMs of the record are read where they run, and the way back is left out with the
    # reason; So that looking at a paused node changes nothing; As measured by the rows and the calls.
    It 'S-DRN-9: a paused node that is left paused is only read: its VMs are verified, and nothing is changed' {
        $null = Invoke-DrnRun
        $calls = @($global:HVDrain.Calls).Count
        $again = Invoke-DrnRun -Answers @('2', '1')
        @($again.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'SKIP', 'SKIP', 'SKIP', 'OK', 'SKIP')
        $again.Rows[0].Detail | Should -Match '\ARUN-N1 is paused by this wizard since \S+: it stays paused\z'
        $again.Rows[3].Detail | Should -Be 'RUN-N1 is not in the VM placement of Azure Local: nothing to do'
        $again.Rows[4].Detail | Should -Be '2 of 2 VM(s) that ran on RUN-N1 run on another node; 2 of 2 volume(s) are online'
        $again.Rows[5].Detail | Should -Be 'you chose to leave RUN-N1 paused'
        @($global:HVDrain.Calls).Count | Should -Be $calls
    }

    # Given a cluster that has no VM placement of Azure Local, and a VM that the drain left without a heartbeat;
    # When step 11 runs; Then the task of the VM placement is left out with the reason, and the verification reads
    # GAPS and names the VM; So that a cluster of another kind is paused the same way, and a VM that does not
    # answer is seen; As measured by the rows.
    It 'S-DRN-10: a cluster without a VM placement leaves that task out; a VM without a heartbeat makes the verification read GAPS' {
        $global:HVDrain.Placement = @{ Known = $false; Nodes = @() }
        $global:HVDrain.Vms[1].Heartbeat = 'NoContact'
        $run = Invoke-DrnRun -Answers @('2', '1', 'RUN-N1')
        $run.Rows[3].Result | Should -Be 'SKIP'
        $run.Rows[3].Detail | Should -Be 'this cluster has no VM placement of Azure Local: there is nothing to take the node out of'
        $run.Rows[4].Result | Should -Be 'GAPS'
        $run.Rows[4].Detail | Should -Match 'no heartbeat that says OK: vm-b\z'
        @($global:HVDrain.Calls) | Should -Be @('pause RUN-N1 on RUN-N2')
        ($global:HVConsole -join "`n") | Should -Match '(?m)^VM placement\s+this cluster has no VM placement of Azure Local\s*$'
    }

    # Given a record of a node that is down now, because its server serves the new cluster; and a session that
    # cannot ask; When step 11 is chosen; Then the first fails and says that nothing is paused or resumed there,
    # and the second leaves the task out; So that the step never tries to bring back a server that is gone; As
    # measured by the rows.
    It 'S-DRN-11: a node of the record that is down is neither paused nor resumed; without a person the step is left out' {
        $null = Invoke-DrnRun
        $global:HVDrain.Nodes['RUN-N1'].State = 'Down'
        $gone = Invoke-DrnRun -Answers @('2')
        $gone.Rows[0].Result | Should -Be 'FAIL'
        $gone.Rows[0].Detail | Should -Match 'RUN-N1 was paused by this wizard on \S+ and is down now: nothing is paused or resumed here'
        Set-HVCanAsk $false
        $mute = Invoke-DrnRun -Answers @()
        $mute.Rows[0].Result | Should -Be 'SKIP'
        $mute.Rows[0].Detail | Should -Be 'this session cannot ask: the cluster is chosen at the console of the server'
    }

    # Given a record of a node that this wizard paused in another cluster, and that is still paused there; When a
    # node of this cluster is paused; Then the record of this cluster is written next to the other, which stands as
    # it was; So that the pause of one cluster never takes the way back of another; As measured by the file.
    It 'S-DRN-12: each cluster has a record of its own: a pause here never writes over the record of a node paused elsewhere' {
        $other = @{ Cluster = 'AZL-OLD'; Node = 'OLD-N1'; RecordedAt = '2026-01-10T08:00:00Z'; PausedAt = '2026-01-10T08:05:00Z'; ResumedAt = ''
            InPlacement = $true; Vms = @(@{ Name = 'vm-x'; Id = 'id-vm-x'; State = 'Running'; MemoryGB = 4 }); Roles = @() }
        Save-ChapterTwoDrainRecord -Record $other
        $run = Invoke-DrnRun
        $run.Rows[2].Result | Should -Be 'OK'
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.drain.json'
        $file = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json
        @($file.records.PSObject.Properties.Name) | Should -Be @('AZL-OLD', 'AZL-RUN')
        $file.records.'AZL-OLD'.node | Should -Be 'OLD-N1'
        "$($file.records.'AZL-OLD'.resumedAt)" | Should -BeNullOrEmpty
        @($file.records.'AZL-OLD'.vms | ForEach-Object { $_.name }) | Should -Be @('vm-x')
        $file.records.'AZL-RUN'.node | Should -Be 'RUN-N1'
        (Read-ChapterTwoDrainRecord -Cluster 'azl-old').Node | Should -Be 'OLD-N1'
    }

    # Given a file of the records that cannot be read as what this wizard wrote; When step 11 runs for a healthy
    # cluster; Then the record task fails and says that the file is not written over, the file is as it was, and
    # nothing is paused; So that a record of another cluster that may be in it is never lost; As measured by the
    # row, the file and the calls.
    It 'S-DRN-13: a file of the records that cannot be read is never written over, and then nothing is paused' {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.drain.json'
        [System.IO.File]::WriteAllText($path, '{ "node": "OLD-N1", "cluster": "AZL-OLD" ')
        $run = Invoke-DrnRun
        $run.Exit | Should -Be 3
        $run.Rows[1].Result | Should -Be 'FAIL'
        $run.Rows[1].Detail | Should -Match 'HyperV-Node\.drain\.json cannot be read as the records of this wizard, and is not written over'
        [System.IO.File]::ReadAllText($path) | Should -Be '{ "node": "OLD-N1", "cluster": "AZL-OLD" '
        @($global:HVDrain.Calls).Count | Should -Be 0
        $global:HVDrain.Nodes['RUN-N1'].State | Should -Be 'Up'
    }
}
