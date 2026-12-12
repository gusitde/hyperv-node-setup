# The words of phase 5 after kit 11 (S-WORDS-2): what the verify step says of MAC addresses, the cards read back after a move,
# what the time of the end table measures, the labelled question about a planned VM, what STATE says of a failed copy and of a VM without the cluster's care,
# which steps a results table counts, and the first page after a plain no at O.3. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = 'b2c3d4e5-f6a7-4b8c-9d0e-1f2a3b4c5d6e'
    function script:New-WordsPlan {
        $row = [pscustomobject]@{ name = 'APP-OUT02'; id = $script:Id; cards = @() }
        New-MovePlan -Row $row -Vm $null -From '' -FromLabel '' -To 'azl-n1.corp.example' -ToLabel 'AZL-N1' -Folder 'C:\ClusterStorage\Volume1\APP-OUT02'
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The words of phase 5 after kit 11' {
    BeforeEach { Initialize-HVMoveTest }

    # S-WORDS-2 Every line of phase 5 says what it measured, in the words of a step.
    #   Given   cards with a fixed MAC address, with none yet (000000000000) and with a dynamic one, after a live move and a move by
    #           copy; APP-OUT02 on AZL-N1 after its move, one card on a switch there and one not connected; a run by copy whose VM
    #           has a time; a planned VM of APP-OUT02 on AZL-N1; an open entry of a copy to AZL-N1 whose mark ended with an error
    #           while Hyper-V took in the copy; a record whose last entry of APP-OUT03 says it is on AZL-N1 without the cluster's
    #           care (O.3 declined); a flow whose step I.2 does not apply; a flow O whose only VM not done was
    #           left without the cluster's care by a plain no; and the note of phase 5 that says so,
    #   When    phase 5 writes its verify text, its end table, its question, its STATE and its results table, and the first page reads
    #           the note,
    #   Then    "with its MAC addresses" stands only for a card that had one, the others are named; one INFO line per card read
    #           back on AZL-N1 says its switch there or that it is not connected; a line under the end table says
    #           that the time "off for" is how long the VM was off for its copy (since S-WORDS-5 (bb)); the question has the
    #           lines What:, Why: and Command:; STATE says the copy ended with an error while Hyper-V took in the copy, what was
    #           put back and the error; STATE names APP-OUT03 on AZL-N1 without the cluster's care; I.2 is not in the table and
    #           the totals count 1 step; the first page reads "done; 1 VM left without the cluster's care",
    #   So that a person reading the console or the first page is never told more than the wizard read,
    #   As measured by the texts, the lines, the console and the note.
    It 'S-WORDS-2: the verify text, the end table, the question, STATE, the results table and the first page say what was measured' {
        $cards = @(@{ Name = 'Fixed'; Mac = '00155D010203'; DynamicMac = $false }, @{ Name = 'New'; Mac = '000000000000'; DynamicMac = $true },
            @{ Name = 'Dyn'; Mac = '00155D0A0B0C'; DynamicMac = $true })
        Get-MoveMacSaid -Ctx @{ Plan = @{ Method = 'copy' } } -Cards $cards | Should -BeExactly (", with its MAC addresses; no MAC address yet on the " +
            "card 'New' (Hyper-V gives one when the VM is first turned on); the dynamic MAC address of the card 'Dyn' is not compared after a move by copy")
        Get-MoveMacSaid -Ctx @{ Plan = @{ Method = 'live' } } -Cards @($cards[1]) |
            Should -BeExactly "; no MAC address yet on the card 'New' (Hyper-V gives one when the VM is first turned on)"

        $run = @{ Method = 'copy'; CardNotes = @(); Results = @([pscustomobject]@{ VM = 'APP-OUT02'; Result = 'moved'; Time = '00:05'; 'Now on' = 'AZL-N1'
                Took = 'off for' }) }
        Write-MoveEndTable -Run $run
        @(Get-HVLineMatch '^INFO Time: "off for" is how long a VM that ran was off for its move by copy, from its shut-down until it ran again').Count |
            Should -Be 1

        Mock Get-MoveVM { [pscustomobject]@{ Name = 'APP-OUT02' } }
        Mock Get-VMNetworkAdapter { [pscustomobject]@{ Name = 'Front'; SwitchName = 'Lab-External' }; [pscustomobject]@{ Name = 'Back'; SwitchName = '' } }
        Clear-HVRun
        Write-MoveCardsNow -Plan (New-WordsPlan)
        @($global:HVLines) | Should -Be @("INFO card 'Front': on 'Lab-External' on AZL-N1", "INFO card 'Back': not connected on AZL-N1")
        Should -Invoke Get-MoveVM -Times 1 -Exactly -ParameterFilter { $Fqdn -eq 'azl-n1.corp.example' }

        Mock Get-MovePlannedVM {
            [pscustomobject]@{ Name = $script:Id.ToUpper(); CimSystemProperties = [pscustomobject]@{ ClassName = 'Msvm_PlannedComputerSystem' } }
        }
        Mock Read-YesNo { $global:HVWhy = @($Why); $false }
        { Confirm-MoveCopyPlanned -Plan (New-WordsPlan) -Cfg @{ SettleSeconds = 0; PollSeconds = 1 } } |
            Should -Throw '*Nothing was moved. Discard it there by hand: *'
        @($global:HVWhy | ForEach-Object { "$_".Split(':')[0] }) | Should -Be @('What', 'Why', 'Command')

        $entry = [ordered]@{ at = '2026-12-10 11:50'; vm = 'APP-OUT02'; id = $script:Id; way = 'to the cluster'; result = 'moving' }
        $failed = @{ Stage = 'importing'; Error = "Deleting 'APP-OUT02' failed"; Undo = 'Nothing was moved: the copies were removed.' }
        $mark = [ordered]@{ at = '2026-12-10 11:51'; id = $script:Id; way = 'to the cluster'; nodeLabel = 'AZL-N1'; ended = '2026-12-10 11:52'
            result = (Get-MoveCopyEndText -Run $failed) }
        $row = @{ Entry = $entry; Why = ''; Update = '' }
        Set-MoveLeftHere -Run @{ Record = @{ Moves = @($entry); Copies = @($mark) } } -Row $row
        $row.Why | Should -BeExactly ('APP-OUT02 is still on this server. The record shows its copy to AZL-N1 of 2026-12-10 11:51, which ended with an error ' +
            "while Hyper-V took in the copy (its registration and import). Nothing was moved: the copies were removed. The error: Deleting 'APP-OUT02' failed")
        $row.Update | Should -Be 'not moved: its copy ended with an error'

        $bare = [ordered]@{ at = '2026-12-10 12:00'; vm = 'APP-OUT03'; id = 'c3d4e5f6-a7b8-4c9d-8e0f-2a3b4c5d6e7f'; way = 'to the cluster'; to = 'AZL-N1'
            result = "moved, without the cluster's care: step O.3 was declined" }
        Mock Get-MoveNames { @() }
        Clear-HVRun
        Write-MoveVMsState -Run @{ Cfg = @{ VMName = 'HV-TEST' }; Record = @{ Moves = @($bare); Copies = @() }; Nodes = @(); Cluster = 'CL1' }
        @(Get-HVLineMatch ("^INFO On a node WITHOUT the cluster's care \(the record says so\): APP-OUT03 on AZL-N1 since its move of " +
            '2026-12-10 12:00 \(step O\.3 was declined\)$')).Count | Should -Be 1

        $skip = New-HVStep -Id 'I.2' -Changes 'cluster'
        $skip.Needed = $false; $skip.Applies = $false
        $flow = Invoke-FlowSteps -Title 'Move APP-OUT02 to this server' -Steps @((New-HVStep -Id 'I.1' -Changes ''), $skip) -Ctx @{ Exit = $null }
        @($flow.Rows | ForEach-Object { $_.Id }) | Should -Be @('I.1')
        @(Get-HVConsoleMatch 'totals: 1 done, 0 failed, 0 not done').Count | Should -Be 1

        Mock Set-PhaseNoCare { $global:HVNoCare = $Count }
        $global:HVNoCare = 0
        Set-MoveRunNote -Run @{ NoCare = @('APP-OUT03'); Results = @([pscustomobject]@{ VM = 'APP-OUT02'; Kind = 'moved' },
                [pscustomobject]@{ VM = 'APP-OUT03'; Kind = 'left' }) }
        $global:HVNoCare | Should -Be 1
        Get-PhaseStateText -State @{ '5' = [pscustomobject]@{ code = 1; at = '2026-12-10 12:05'; noCare = 1 } } -Phase 5 |
            Should -BeExactly "done; 1 VM left without the cluster's care (phase ended 2026-12-10 12:05)"
    }
}
