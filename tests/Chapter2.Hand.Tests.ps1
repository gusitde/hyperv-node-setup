# Step 12 of chapter 2 for real: hand over the paused node (S-HAND-1 to S-HAND-4). Task 12.1 reads that the old cluster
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
        param([switch]$Resumed)
        $record = @{ Cluster = 'AZL-RUN'; Node = 'RUN-N1'; RecordedAt = '2026-12-20T09:00:00Z'; PausedAt = '2026-12-20T09:05:00Z'; ResumedAt = ''
            InPlacement = $false; Vms = @(); Roles = @() }
        if ($Resumed) { $record.ResumedAt = '2026-12-20T10:00:00Z' }
        Save-ChapterTwoDrainRecord -Record $record
    }
    # The cluster after step 11: RUN-N1 paused, empty and out of the placement; RUN-N2 holds everything.
    function script:Set-HandWorld {
        Set-HVDrain
        $global:HVDrain.Nodes['RUN-N1'].State = 'Paused'
        foreach ($vm in @($global:HVDrain.Vms)) { $vm.On = 'RUN-N2' }
        foreach ($role in @($global:HVDrain.Services)) { $role.Owner = 'RUN-N2' }
        $global:HVDrain.Placement = @{ Known = $true; Nodes = @('RUN-N2') }
        $global:HVHandTag = 'ABC1231'
    }
    function script:Install-HandMocks {
        Install-HVDrainMocks
        Mock Get-ChapterTwoServerFacts { @{ Name = "$Server"; Tag = "$($global:HVHandTag)" } }
    }
    function script:Invoke-HandRun { return (Invoke-HVEntryRun -Key 12 -Ids '12.1', '12.2', '12.3') }
    function script:Get-HandText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-HandName { return "$((Read-ChapterTwoParameters).prepare.namesToday.'1')" }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDrain, HVHandTag -Scope Global -ErrorAction SilentlyContinue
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
        $run.Rows[0].Detail | Should -Match '^RUN-N1 is not handed over: 2 of 5 lines are OK; MISSING: H-2, H-3, H-5$'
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
}
