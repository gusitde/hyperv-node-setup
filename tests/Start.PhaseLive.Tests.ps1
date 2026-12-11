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
        $entry.Text | Should -Match 'Phase 1 - Set up this node +has work again: the test VM VM01 is not on this server \(done 2026-12-09 10:00:00\)$'
        Get-NextPhase -State $script:State -Live $live | Should -Be 1

        $global:HVWorld.VM = [pscustomobject]@{ Name = 'VM01'; State = 'Off' }
        $live = Get-PhaseLive -Cfg $script:Cfg -State $script:State
        $live.Count | Should -Be 0
        $entry = @(Get-FirstPageEntries -State $script:State -Live $live) | Where-Object { $_.Phase -eq 1 }
        $entry.Text | Should -Match 'Phase 1 - Set up this node +done \(2026-12-09 10:00:00\)$'

        Mock Get-VM { throw 'The operation on computer failed: access denied.' }
        (Get-PhaseLive -Cfg $script:Cfg -State $script:State).Count | Should -Be 0 -Because 'a read that fails leaves the note as it is'
    }
}
