# Step 2 when nothing of it is needed (S-NOTNEEDED-1 to S-NOTNEEDED-5): this server and every node run two editions of Windows, so VMs
# move by copy and no move needs the link in Active Directory. A person who answers no has nothing left to do there. The step is then
# settled: the first page marks it, says for which cluster it is not needed, and offers the next one. Between servers of one edition a
# no stays what it was: the step was stopped. Fictional names only. ASCII only: the check mark is built from its number.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Check = [string][char]0x221A
    $script:Hint = '^INFO None of this is needed for AZL-OLD: VMs move by copy\. Answer no, and the first page marks step 2 as not needed\.$'
    # Step 2 as the first page runs it, with its result noted. $Answers: what a person types.
    function script:Invoke-StepTwo {
        param([string[]]$Answers)
        Clear-HVRun
        Set-HVAnswers $Answers
        return [int]@(Invoke-Phase -Number 2 -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }))[-1]
    }
    # The first page for the notes that are there, as one text, and the number of the step that Enter would take.
    function script:Get-Page {
        $global:HVConsole.Clear()
        Set-HVAnswers @('X')
        $null = Read-FirstPageChoice -Cfg @{ Source = 'a test source' }
        return ($global:HVConsole -join "`n")
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 2 when no move needs it' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
    }

    # Given a server and a cluster with two editions of Windows; When a person answers the question of step 2 with no, as the line before
    # it says; Then nothing is written, the first page shows the step with a check mark as not needed for this cluster, and Enter goes to
    # step 3; So that nobody is sent back to a step with nothing to do; As measured by the writes in Active Directory, the note, the line
    # of the page and the step that Enter takes.
    It 'S-NOTNEEDED-1: a no between two editions of Windows settles step 2, and the first page marks it as not needed' {
        Set-HVTwoEditions -W $global:HVWorld
        Invoke-StepTwo -Answers 'n' | Should -Be 0
        (Get-HVLineMatch $script:Hint).Count | Should -Be 1
        (Get-HVLineMatch '^OK Step 2 is not needed for AZL-OLD: VMs move by copy between this server and its nodes\.$').Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
        $note = (Read-PhaseState)['2']
        "$($note.code) $($note.notNeeded)" | Should -BeExactly '0 AZL-OLD'
        Save-PhaseResult -Phase 1 -Code 0
        Get-Page | Should -Match "(?m)^ $($script:Check)   2\) Step 2 - .+ not needed for AZL-OLD: VMs move by copy \(step ended "
        Get-NextPhase -State (Read-PhaseState) | Should -Be 3
    }

    # Given a server and a cluster with one edition of Windows; When a person answers no; Then step 2 is stopped, as before, and no line
    # says that it is not needed; So that a link that live migration needs is never shown as settled; As measured by the exit code, the
    # note and the lines.
    It 'S-NOTNEEDED-2: a no between servers of one edition stops step 2, and nothing says that it is not needed' {
        Invoke-StepTwo -Answers 'n' | Should -Be 2
        (Get-HVLineMatch 'not needed').Count | Should -Be 0
        $note = (Read-PhaseState)['2']
        "$($note.code) $($note.notNeeded)" | Should -BeExactly '2 '
        Get-PhaseStateText -State (Read-PhaseState) -Phase 2 | Should -BeLike 'stopped by you (step ended *'
    }

    # Given step 2 noted as not needed, and a domain administrator who has set the link since; When the step is run again and answered
    # with yes; Then this server refreshes its tickets, and the step reads "done"; So that the note of before does not hide what is still
    # to do on this server; As measured by the question that comes, the result of task 2.5 and the note.
    It 'S-NOTNEEDED-3: when the link was set later, step 2 still refreshes the tickets, and reads done' {
        Set-HVTwoEditions -W $global:HVWorld
        Invoke-StepTwo -Answers 'n' | Should -Be 0
        Set-HVLinkDone -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Invoke-StepTwo -Answers 'y' | Should -Be 0
        (Get-HVLineMatch '2\.5').Count | Should -BeGreaterThan 0
        $note = (Read-PhaseState)['2']
        "$($note.code) $($note.notNeeded)" | Should -BeExactly '0 '
        Get-PhaseStateText -State (Read-PhaseState) -Phase 2 | Should -BeLike 'done (step ended *'
    }

    # Given a cluster of which one node runs the edition of this server; When a person answers no; Then the step is stopped, not settled;
    # So that one node of another edition does not speak for all; As measured by the exit code and the note.
    It 'S-NOTNEEDED-4: one node with the edition of this server is enough: a no only stops step 2' {
        Set-HVTwoEditions -W $global:HVWorld
        $global:HVWorld.Nodes[@($global:HVWorld.Nodes.Keys)[0]].Cap.Sku = 79
        Invoke-StepTwo -Answers 'n' | Should -Be 2
        (Get-HVLineMatch $script:Hint).Count | Should -Be 0
        "$((Read-PhaseState)['2'].notNeeded)" | Should -BeExactly ''
    }

    # Given step 1 done and step 2 noted as not needed; When the first page is shown, and again after step 2 ran and ended as done; Then the
    # status line names the step that is not needed apart from the steps that are done, and counts it only after its run; So that the page
    # never says that a step ran which did not; As measured by the status line of the two pages.
    It 'S-NOTNEEDED-5: the status line counts a step that is not needed apart, and as done only when it ran' {
        Save-PhaseResult -Phase 1 -Code 0
        Save-PhaseResult -Phase 2 -Code 0 -NotNeeded 'AZL-OLD'
        Get-Page | Should -Match '(?m)^  Status: chapter 1: 1 of 6 steps done, 1 not needed; chapter 2: 0 of 12 steps done$'
        Save-PhaseResult -Phase 2 -Code 0
        Get-Page | Should -Match '(?m)^  Status: chapter 1: 2 of 6 steps done; chapter 2: 0 of 12 steps done$'
    }
}
