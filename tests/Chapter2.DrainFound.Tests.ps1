# Step 11 of chapter 2 with a node that is paused already, by somebody else (S-DFND-1 to S-DFND-2), on the owner's
# word of 21 December 2026: "if the node is already paused we need to detect that and move on". Task 11.1 finds the
# node paused and reads that it is empty; task 11.2 notes it in the record as found paused; it is not paused again;
# the VM placement, the verification and step 12 go on from there. A node found paused that still holds a role or a
# VM of its own stops the step: nothing is moved for it. The stand-in is Helpers/Extra.Drain.ps1. No test reaches a
# real cluster. Fictional names only. ASCII only.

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
        (Get-FndText) | Should -Match 'INFO RUN-N1 was found paused on \S+ \(not by this wizard\), with 0 VM\(s\) on it then\. It is still paused\.'
    }
}
