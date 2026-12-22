# Step 11 of chapter 2: the stamps of the record and the way back (S-DSTMP-1 to S-DSTMP-3), after the third review
# of 2.6.0. The resume sends the cluster the failback that the record allows; a resume that is noted at once, before
# the node goes back into the VM placement, lets a later run finish only that part. The stand-in is
# Helpers/Extra.Drain.ps1. No test reaches a real cluster. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-StmRun {
        param([string[]]$Answers)
        return (Invoke-HVEntryRun -Key 11 -Ids @('11.1', '11.2', '11.3', '11.4', '11.5', '11.6') -Answers $Answers)
    }
    function script:Get-StmRecord {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.drain.json'
        return ([System.IO.File]::ReadAllText($path) | ConvertFrom-Json).records.'AZL-RUN'
    }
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
    # placement failing right after the resume; When step 11 is chosen again; Then the record says that the node was
    # resumed and that its return into the placement is open, task 11.1 says so, the tasks of the pause are left out,
    # task 11.6 puts the node back into the placement after its name was typed, without resuming it again, and the
    # record notes it; So that a way back that ended halfway is finished, and nothing is done twice; As measured by
    # the stamps of the record, the line, the rows and the calls.
    It 'S-DSTMP-2: a resume that is noted at once lets a later run put the node back into the VM placement, and only that' {
        $null = Invoke-StmRun -Answers @('2', '1', 'RUN-N1', 'y')
        $global:HVDrain.PlacementInFailsOnce = 'The connection to the VM placement was reset.'
        $back = Invoke-StmRun -Answers @('2', '2', 'RUN-N1')
        $back.Rows[5].Result | Should -Be 'FAIL'
        $record = Get-StmRecord
        "$([bool]"$($record.resumedAt)")|$($record.placementPending)|$([bool]"$($record.placementInAt)")" | Should -Be 'True|True|False'
        $global:HVLines.Clear(); $global:HVDrain.Calls.Clear()
        $rest = Invoke-StmRun -Answers @('2', 'RUN-N1')
        $rest.Exit | Should -Be 0
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $text | Should -Match 'INFO RUN-N1 was resumed by this wizard on \S+, and its return into the VM placement of Azure Local was not noted: task 11\.6'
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
        $back.Rows[5].Detail | Should -Match 'whether it is in the VM placement of Azure Local could not be read: choose this step again\z'
        (Get-StmRecord).placementPending | Should -BeTrue
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2')
        $global:HVDrain.PlacementFails = ''
        $global:HVDrain.Calls.Clear()
        $null = Invoke-StmRun -Answers @('2', 'RUN-N1')
        @($global:HVDrain.Calls) | Should -Be @('placement in RUN-N1 on RUN-N2')
    }
}
