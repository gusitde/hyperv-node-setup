# The first page reads what its notes cannot know (Start/PhaseState.ps1, Get-PhaseLive): phase 1 noted done while the test
# VM is not on this server. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The line of phase 1 on the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Cfg = New-HVCfg
        $script:State = @{ '1' = [pscustomobject]@{ code = 0; at = '2026-12-09 10:00:00' } }
        $script:RecordPath = Join-Path $TestDrive 'HyperV-Node.moves.json'
        if (Test-Path -LiteralPath $script:RecordPath) { Remove-Item -LiteralPath $script:RecordPath -Force }
        Mock Get-MoveRecordPath { $script:RecordPath }
        $script:TestId = '5e4d3c2b-1a09-4f8e-9d7c-6b5a49382716'
        function script:Save-TestRecord {
            param([string]$Way, [string]$Result, $Mark)
            $record = Read-MoveRecord
            $entry = [ordered]@{ at = '2026-12-10 09:00'; vm = 'VM01'; id = $script:TestId; way = $Way; from = ''; to = 'AZL-N1'; result = $Result }
            Add-MoveEntry -Record $record -Entry $entry
            if ($Mark) { $record.Copies = @($Mark) }
            Write-MoveRecordFile -Record $record
        }
    }

    # S-STATE-1 Phase 1 does not read "done" on the first page while its test VM is gone.
    #   Given   the notes say phase 1 is done, and the test VM VM01 is no longer on this server,
    #   When    the first page is shown,
    #   Then    the line of phase 1 says it has work again, names the test VM and when it was done, and Enter takes phase 1;
    #           with the test VM there, or a read of the VMs that fails, the note stands as it is,
    #   So that the first page never calls a phase done that its dry run would find work for,
    #   As measured by the text of the phase 1 entry and the default (Get-NextPhase) in the three cases.
    It 'S-STATE-1: phase 1 done but the test VM gone reads "has work again", and Enter takes phase 1' {
        $global:HVWorld.VM = $null
        $live = Get-PhaseLive -Cfg $script:Cfg -State $script:State
        $entry = @(Get-FirstPageEntries -State $script:State -Live $live) | Where-Object { $_.Phase -eq 1 }
        $entry.Text | Should -Match ('Phase 1 - Set up this node +has work again: the test VM VM01 is not on this server \(done, phase ended ' +
            '2026-12-09 10:00:00\)$')
        Get-NextPhase -State $script:State -Live $live | Should -Be 1

        $global:HVWorld.VM = [pscustomobject]@{ Name = 'VM01'; State = 'Off' }
        $live = Get-PhaseLive -Cfg $script:Cfg -State $script:State
        $live.Count | Should -Be 0
        $entry = @(Get-FirstPageEntries -State $script:State -Live $live) | Where-Object { $_.Phase -eq 1 }
        $entry.Text | Should -Match 'Phase 1 - Set up this node +done \(phase ended 2026-12-09 10:00:00\)$'

        Mock Get-VM { throw 'The operation on computer failed: access denied.' }
        (Get-PhaseLive -Cfg $script:Cfg -State $script:State).Count | Should -Be 0 -Because 'a read that fails leaves the note as it is'
    }
    # S-STATE-1, second case: the wizard's own move took the test VM away.
    #   Given   the notes say phase 1 is done, the test VM VM01 is not on this server, and the record of the moves says that phase 5
    #           moved it to AZL-N1 (its newest entry went to the cluster and arrived), or (third case) that a move by copy of it did
    #           not end,
    #   When    the first page is shown,
    #   Then    the line of phase 1 stays "done" and says where the test VM went and that phase 5 moved it, and phase 1 is not
    #           offered; an entry that did not arrive, or a later entry that brought it back, leaves "has work again",
    #   So that the first page never sends the person to build again a test VM that the wizard itself moved,
    #   As measured by the text of the phase 1 entry and the default (Get-NextPhase).
    It 'S-STATE-1, second case: a test VM that phase 5 moved away keeps "done", says where it is, and phase 1 is not offered' {
        $global:HVWorld.VM = $null
        Save-TestRecord -Way 'to the cluster' -Result 'role made'
        $live = Get-PhaseLive -Cfg $script:Cfg -State $script:State
        $entry = @(Get-FirstPageEntries -State $script:State -Live $live) | Where-Object { $_.Phase -eq 1 }
        $entry.Text | Should -Match ('Phase 1 - Set up this node +done \(phase ended 2026-12-09 10:00:00\); the test VM is on AZL-N1 since 2026-12-10 09:00: ' +
            'phase 5 moved it$')
        Get-NextPhase -State $script:State -Live $live | Should -Be 2

        Save-TestRecord -Way 'test back' -Result 'moved'
        (Get-PhaseLive -Cfg $script:Cfg -State $script:State)['1'] | Should -Match '^has work again: the test VM VM01'
        Save-TestRecord -Way 'test to the cluster' -Result 'not moved: the run ended before the move'
        (Get-PhaseLive -Cfg $script:Cfg -State $script:State)['1'] | Should -Match '^has work again: the test VM VM01'
    }
    It 'S-STATE-1, third case: a test VM in a move by copy that did not end keeps "done", and phase 1 is not offered' {
        $global:HVWorld.VM = $null
        $mark = [ordered]@{ at = '2026-12-10 11:00'; vm = 'VM01'; id = $script:TestId; way = 'to the cluster'; node = 'azl-n1.corp.example'
            nodeLabel = 'AZL-N1'; folder = 'C:\ClusterStorage\Volume1\VM01'; files = @(); state = 'Off'; startAction = 'Nothing'; ended = ''; result = '' }
        Save-TestRecord -Way 'test to the cluster' -Result 'moving' -Mark $mark
        $live = Get-PhaseLive -Cfg $script:Cfg -State $script:State
        $live['1'] | Should -Be 'done (phase ended 2026-12-09 10:00:00); a move by copy of the test VM began 2026-12-10 11:00 and did not end: phase 5 names it'
        Get-NextPhase -State $script:State -Live $live | Should -Be 2
    }
}
