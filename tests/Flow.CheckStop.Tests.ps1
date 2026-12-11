# A check step that found what stops the work (Flow/Run.ps1, Flow/Step.ps1; the check of phase 5 in Phases/MoveCheckLines.ps1):
# its line and its row read STOP, not OK, and the flow goes on so that every later step says why it is left out. Fictional
# names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A check that found what stops the move' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # S-STOP-1 A check that found a reason that stops the move reads STOP, and the run goes on as before.
    #   Given   the check step O.1 of a flow found one reason that stops the move of a VM,
    #   When    the flow runs,
    #   Then    the check's line reads "STOP checked: 1 reason(s) stop the move" and its row in the table reads STOP; the next
    #           step is still reached and left out with its reason (SKIP), and the flow ends without an exit code of its own,
    #           so the run goes on to the next VM; a check that found nothing still reads OK,
    #   So that a check that stops a move never looks like a check that passed,
    #   As measured by the lines of the check, the rows of the table, and the exit of the flow.
    It 'S-STOP-1: O.1 with a reason reads STOP in its line and its row; O.2 is left out with its reason; the flow goes on' {
        $ctx = @{ Exit = $null; Blocked = @('it has a virtual TPM') }
        $check = @{ Id = 'O.1'; Name = 'Check'; Action = { param($c) $null }; Check = { param($c) Get-MoveCheckResult -Ctx $c } }
        $move = @{ Id = 'O.2'; Name = 'Move'; Changes = 'vm'; Ready = { param($c) Get-MoveStepHalt -Ctx $c }; Action = { param($c) throw 'never' } }
        $flow = Invoke-FlowSteps -Title 'Move APP-TPM01 to the cluster' -Steps @((New-FlowStep @check), (New-FlowStep @move)) -Ctx $ctx
        $flow.Exit | Should -Be 0
        @($flow.Rows | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('O.1 STOP', 'O.2 SKIP')
        (Get-HVLineMatch '^STOP checked: 1 reason\(s\) stop the move$').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: ').Count | Should -Be 0
        (Get-HVLineMatch '^INFO O\.2 Move: not done, the check found what stops the move\.').Count | Should -Be 1
        (Get-HVConsoleMatch '  O\.1 +Check +STOP').Count | Should -Be 1

        Clear-HVRun
        $ctx = @{ Exit = $null; Blocked = @() }
        $flow = Invoke-FlowSteps -Title 'Move APP-OK01 to the cluster' -Steps @(New-FlowStep @check) -Ctx $ctx
        @($flow.Rows | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('O.1 OK')
        (Get-HVLineMatch '^OK checked: nothing stops the move$').Count | Should -Be 1
    }
}
