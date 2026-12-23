# Step 12 of chapter 2 for real: hand over the paused node (S-HAND-1 to S-HAND-7). Task 12.1 reads that the old cluster
# holds without the node that step 11 paused; task 12.2 finds the server of the plan that it is, by its service tag,
# and writes under which name that server is reached today; task 12.3 says what stays in the old cluster. Nothing is
# changed on a server. The stand-ins: Helpers/Extra.Drain.ps1 for the cluster; the record of step 11 is written with
# the wizard's own function. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The parameters as tasks 7.2, 7.6 and 9.2 leave them: the old cluster AZL-RUN read through RUN-N1, two servers.
    function script:Set-HandFile {
        Set-HVGiveFile
        $servers = @(1, 2 | ForEach-Object { [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_" } })
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-RUN'; node = 'RUN-N1' }; servers = $servers })
    }
    # The record of step 11: RUN-N1 paused by this wizard; -Resumed: resumed since.
    function script:Set-HandRecord {
        param([switch]$Resumed, [string]$Cluster = 'AZL-RUN', [string]$Node = 'RUN-N1')
        $record = @{ Cluster = $Cluster; Node = $Node; RecordedAt = '2026-12-20T09:00:00Z'; PausedAt = '2026-12-20T09:05:00Z'; ResumedAt = ''
            InPlacement = $false; Vms = @(); Roles = @() }
        if ($Resumed) { $record.ResumedAt = '2026-12-20T10:00:00Z' }
        Save-ChapterTwoDrainRecord -Record $record
    }
    # The cluster after step 11: RUN-N1 paused, empty and out of the placement; RUN-N2 holds every role that a drain
    # moves. The place where the cluster keeps unused storage stays with RUN-N1: no drain moves it.
    function script:Set-HandWorld {
        Set-HVDrain
        $global:HVDrain.Nodes['RUN-N1'].State = 'Paused'
        foreach ($vm in @($global:HVDrain.Vms)) { $vm.On = 'RUN-N2' }
        foreach ($role in @($global:HVDrain.Services | Where-Object { $_.Kind -ne 'AvailableStorage' })) { $role.Owner = 'RUN-N2' }
        $global:HVDrain.Placement = @{ Known = $true; Nodes = @('RUN-N2') }
        $global:HVHandTag = 'ABC1231'
    }
    function script:Install-HandMocks {
        Install-HVDrainMocks
        Mock Get-ChapterTwoServerFacts { @{ Name = "$Server"; Tag = "$($global:HVHandTag)" } }
        Mock Get-ChapterTwoDrainPlacement {
            $global:HVDrain.Reads.Add("placement $Node")
            return @{ Known = [bool]$global:HVDrain.Placement.Known; Nodes = @($global:HVDrain.Placement.Nodes) }
        }
    }
    function script:Invoke-HandRun { return (Invoke-HVEntryRun -Key 12 -Ids '12.1', '12.2', '12.3') }
    function script:Get-HandText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-HandName { return "$((Read-ChapterTwoParameters).prepare.namesToday.'1')" }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVHandTag -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 12: the paused node is handed over' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Set-HandWorld
        Install-HandMocks
    }

    # Given RUN-N1 paused by this wizard (the record of step 11), owning nothing, out of the placement, RUN-N2 up with
    # the witness, every volume online, and its service tag on server 1 of the plan; When step 12 runs; Then task 12.1
    # reads its five lines OK, task 12.2 writes that server 1 is reached as RUN-N1 and reads it back, task 12.3 says
    # what stays, nothing is asked and nothing is changed in the cluster; So that the steps after it reach the right
    # server; As measured by the rows, the parameters file and the calls to the cluster.
    It 'S-HAND-1: a paused, empty node in a cluster that holds without it is handed over as the server of its tag' {
        Set-HandFile
        Set-HandRecord
        $run = Invoke-HandRun
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK')
        $run.Rows[0].Detail | Should -Be 'RUN-N1 is paused and empty, and its cluster holds without it: 5 of 5 lines are OK'
        $run.Rows[1].Detail | Should -Be 'RUN-N1 (service tag ABC1231) is server 1 of the plan: AZN-01'
        $run.Rows[2].Detail | Should -Be 'the old cluster runs on RUN-N2; RUN-N1 stays its paused node until step 17'
        Get-HandName | Should -Be 'RUN-N1'
        (Get-HandText) | Should -Match 'RUN-N1 stays a member of AZL-RUN, paused, until step 17 takes the old cluster down\.'
        (Get-HandText) | Should -Match 'OK H-2 RUN-N1 owns no VM and no role that a drain moves\.'
        @($global:HVDrain.Reads | Where-Object { $_ -like 'placement *' }) | Should -Be @('placement RUN-N2')
        @($global:HVDrain.Calls).Count | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
    }

    # Given the same node owning a role, still in the placement, and a volume offline; When step 12 runs; Then task 12.1
    # reads those lines MISSING with what sets them right, the step stops there, and nothing is written; So that a
    # server is never handed over while the old cluster needs it; As measured by the rows, the lines and the file.
    It 'S-HAND-2: a node that owns a role or is in the placement, or a volume offline, stops the step before the hand-over' {
        Set-HandFile
        Set-HandRecord
        @($global:HVDrain.Services)[0].Owner = 'RUN-N1'
        $global:HVDrain.Placement = @{ Known = $true; Nodes = @('RUN-N1', 'RUN-N2') }
        @($global:HVDrain.Volumes)[0].State = 'Offline'
        $run = Invoke-HandRun
        $run.Rows[0].Detail | Should -Match '^RUN-N1 is not handed over in this run: 2 of 5 lines are OK; MISSING: H-2, H-3, H-5$'
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('STOP', 'LEFT', 'LEFT')
        $text = Get-HandText
        $text | Should -Match 'FAIL H-2 MISSING: RUN-N1 owns Cluster Group\. Step 11 moves them away'
        $text | Should -Match 'FAIL H-3 MISSING: RUN-N1 is still in the VM placement\. Step 11 takes it out'
        Get-HandName | Should -BeNullOrEmpty
    }

    # Given no record of a paused node, a record of a node that was resumed since, and no old cluster named; When step
    # 12 runs; Then every task is left out with the reason and nothing is read or written; So that nothing is handed
    # over that this wizard did not pause; As measured by the rows, the reads and the file.
    It 'S-HAND-3: without a node that this wizard paused and that is still paused, every task is left out' {
        Set-HandFile
        $none = Invoke-HandRun
        @($none.Rows | ForEach-Object { $_.Result }) | Should -Be @('SKIP', 'SKIP', 'SKIP')
        $none.Rows[0].Detail | Should -Be 'this wizard paused no node of AZL-RUN that is still paused (the record of step 11): there is nothing to hand over'
        Set-HandRecord -Resumed
        (Invoke-HandRun).Rows[0].Result | Should -Be 'SKIP'
        Reset-HVGive
        Set-HVGiveFile
        (Invoke-HandRun).Rows[0].Detail | Should -Be 'task 7.6 has not named the old cluster yet: it asks which cluster is the old one'
        @($global:HVDrain.Reads).Count | Should -Be 0
        Get-HandName | Should -BeNullOrEmpty
    }

    # Given a node that this wizard paused in another cluster than the old cluster of task 7.6; When step 12 runs; Then the
    # reason names that node and its cluster, and the task that says which cluster is the old one; and a node that was
    # resumed, or a record that was set aside, is not named; So that a paused node is never denied; As measured by the row.
    It 'S-HAND-8: a node that this wizard paused in another cluster is named, with the way to hand it over' {
        Set-HandFile
        Set-HandRecord -Cluster 'AZL-OTHER' -Node 'OTH-N1'
        $detail = (Invoke-HandRun).Rows[0].Detail
        $detail | Should -Match 'It did pause OTH-N1 of AZL-OTHER\. If that is the old cluster, name it in task 7\.6\z'
        Set-HandRecord -Cluster 'AZL-OTHER' -Node 'OTH-N1' -Resumed
        Set-HandRecord -Cluster 'AZL-RUN/RUN-N1'
        (Invoke-HandRun).Rows[0].Detail | Should -Match 'the record of step 11\): there is nothing to hand over\z'
    }

    # Given a node whose service tag is on no server of the plan; and then a placement that cannot be read; When step
    # 12 runs; Then the first fails task 12.2 with the tag and writes nothing; and the second leaves task 12.1 with a
    # line NOT CHECKED, so that task 12.2 is left out; So that a server is named only from what was read; As measured
    # by the rows and the file.
    It 'S-HAND-4: a tag on no server of the plan fails 12.2; a placement that cannot be read leaves the hand-over out' {
        Set-HandFile
        Set-HandRecord
        $global:HVHandTag = 'XYZ9999'
        $run = Invoke-HVEntryRun -Key 12 -Ids '12.1', '12.2' -Answers @('')
        $run.Rows[1].Result | Should -Be 'FAIL'
        $run.Rows[1].Detail | Should -Match "the service tag 'XYZ9999' of RUN-N1 is on no server of the parameters file"
        Get-HandName | Should -BeNullOrEmpty
        $global:HVHandTag = 'ABC1231'
        $global:HVDrain.Placement = @{ Known = $false; Nodes = @() }
        $open = Invoke-HandRun
        $open.Rows[0].Result | Should -Be 'GAPS'
        $open.Rows[1].Result | Should -Be 'SKIP'
        $open.Rows[1].Detail | Should -Match '^task 12\.1 did not read the old cluster as holding without the node'
        Get-HandName | Should -BeNullOrEmpty
    }

    # Given a healthy cluster of two nodes; When step 11 pauses RUN-N1 for real, takes it out of the VM placement and
    # verifies, and then step 12 runs; Then step 12 reads its five lines OK and hands RUN-N1 over as server 1; So that
    # the hand-over follows the pause that this wizard made, as it leaves the cluster; As measured by the rows of both
    # steps and the parameters file.
    It 'S-HAND-5: after step 11 paused RUN-N1 for real, step 12 hands it over' {
        Set-HVDrain
        Install-HVWhoMocks; Set-HVJoin; Install-HVJoinMocks
        Set-HandFile
        $drain = Invoke-HVEntryRun -Key 11 -Ids '11.1', '11.2', '11.3', '11.4', '11.5' -Answers @('2', '1', 'RUN-N1', 'y')
        @($drain.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK', 'OK')
        $run = Invoke-HandRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK')
        $run.Rows[0].Detail | Should -Be 'RUN-N1 is paused and empty, and its cluster holds without it: 5 of 5 lines are OK'
        Get-HandName | Should -Be 'RUN-N1'
    }

    # Given the record of step 11 while RUN-N1 is up again, or down; then RUN-N2 left alone with a witness that is
    # offline, or no other node up; and then a node of task 7.6 that answers as another cluster than the one named;
    # When step 12 runs; Then H-1 or H-4 reads MISSING with what sets it right and the step stops, and the other cluster
    # fails task 12.1 with both names; So that a server is never handed over from a state that this wizard did not
    # leave, nor from another cluster; As measured by the rows, the lines and the file.
    It 'S-HAND-6: a node that is not paused, a cluster that does not hold, or another cluster stops the hand-over' {
        Set-HandFile
        Set-HandRecord
        $states = @{ Up = 'Step 11 pauses it again before it is handed over\.'
            Down = 'Start its server and choose step 12 again: a node is handed over while it runs, paused\.' }
        foreach ($state in 'Up', 'Down') {
            $global:HVLines.Clear(); $global:HVDrain.Nodes['RUN-N1'].State = $state
            @((Invoke-HandRun).Rows | ForEach-Object { $_.Result }) | Should -Be @('STOP', 'LEFT', 'LEFT')
            (Get-HandText) | Should -Match "FAIL H-1 MISSING: RUN-N1 is $($state.ToLower()), not paused\. $($states[$state])"
        }
        foreach ($name in 'RUN-N1', 'run-n1.corp.example') {
            Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = $name } } })
            $global:HVLines.Clear()
            $null = Invoke-HandRun
            (Get-HandText) | Should -Match 'FAIL H-1 MISSING: RUN-N1 is down, not paused\. The parameters file names it as server 1 already'
        }
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{} } })
        Set-HandRecord -Node 'RUN-N9'
        $global:HVLines.Clear()
        $null = Invoke-HandRun
        (Get-HandText) | Should -Match 'FAIL H-1 MISSING: RUN-N9 is no node of AZL-RUN any more\.'
        Set-HandRecord
        $global:HVDrain.Nodes['RUN-N1'].State = 'Paused'
        $global:HVDrain.Witness = @{ Kind = 'Cloud Witness'; State = 'Offline' }
        $global:HVLines.Clear()
        (Invoke-HandRun).Rows[0].Detail | Should -Be 'RUN-N1 is not handed over in this run: 4 of 5 lines are OK; MISSING: H-4'
        (Get-HandText) | Should -Match 'FAIL H-4 MISSING: RUN-N2 is left alone, and the cluster has no witness that is online\.'
        $global:HVDrain.Nodes['RUN-N2'].State = 'Down'
        $global:HVLines.Clear()
        $null = Invoke-HandRun
        (Get-HandText) | Should -Match 'FAIL H-4 MISSING: no node of AZL-RUN is up besides RUN-N1\. The old cluster needs another node'
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'RUN-N1' } })
        Set-HandRecord -Cluster 'AZL-OLD'
        $other = Invoke-HandRun
        $other.Rows[0].Result | Should -Be 'FAIL'
        $other.Rows[0].Detail | Should -Match 'RUN-N1 is a node of the cluster AZL-RUN now, not of AZL-OLD: task 7\.6 names the old cluster again'
        Get-HandName | Should -BeNullOrEmpty
    }

    # Given the parameters file naming server 2 already under its name of today; When step 12 hands RUN-N1 over; Then
    # server 1 is named RUN-N1 and server 2 keeps its name; and Given two servers of the plan with the same tag, task
    # 12.2 without task 12.1 in the run, or a file that does not keep what is written; Then task 12.2 fails, or is left
    # out, with the reason; So that a name is written once, for one server, and read back from the file itself; As
    # measured by the rows and the file.
    It 'S-HAND-7: 12.2 keeps the other names, refuses a tag on two servers, needs 12.1, and reads its name back' {
        Set-HandFile
        Set-HandRecord
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '2' = 'HV-OLD-2' } } })
        (Invoke-HandRun).Rows[1].Result | Should -Be 'OK'
        Get-HandName | Should -Be 'RUN-N1'
        "$((Read-ChapterTwoParameters).prepare.namesToday.'2')" | Should -Be 'HV-OLD-2'
        # a list that was changed by hand: the number of a server is its place there, whatever its "order" says
        Reset-HVGive; Set-HandFile; Set-HandRecord
        $turned = @(2, 1 | ForEach-Object { [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_" } })
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $turned })
        (Invoke-HandRun).Rows[1].Detail | Should -Be 'RUN-N1 (service tag ABC1231) is server 2 of the plan: AZN-01'
        ((Read-ChapterTwoParameters).prepare.namesToday | ConvertTo-Json -Compress) | Should -Be '{"2":"RUN-N1"}'
        Reset-HVGive; Set-HandFile; Set-HandRecord
        $twins = @(1, 2 | ForEach-Object { [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = 'ABC1231'; idrac = "10.10.60.1$_" } })
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $twins })
        $twin = Invoke-HVEntryRun -Key 12 -Ids '12.1', '12.2'
        $twin.Rows[1].Result | Should -Be 'FAIL'
        $twin.Rows[1].Detail | Should -Match "the service tag 'ABC1231' of RUN-N1 is on 2 servers of the parameters file \(AZN-01, AZN-02\)"
        $alone = Invoke-HVEntryRun -Key 12 -Ids '12.2'
        $alone.Rows[0].Detail | Should -Be 'task 12.1 did not read the old cluster in this run: the server is not handed over on a guess'
        Reset-HVGive; Set-HandFile; Set-HandRecord
        Mock Save-ChapterTwoParameters { }
        $lost = Invoke-HVEntryRun -Key 12 -Ids '12.1', '12.2'
        $lost.Rows[1].Result | Should -Be 'FAIL'
        $lost.Rows[1].Detail | Should -Be 'the task ran, but its result is not there: the parameters file does not name RUN-N1 for server 1'
        Get-HandName | Should -BeNullOrEmpty
    }
}
