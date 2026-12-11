# The What of the check steps of phase 5 (T.1, I.1, O.1; Phases/MoveSteps.ps1) between two editions: Hyper-V is not asked
# there, and the text says what is checked instead. The top of the page is read in Phase5.Page.Tests.ps1. Fictional names
# only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The check steps between two editions' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # S-EDIT-1 The check of a move says what it does for the pair it is made for.
    #   Given   a node that runs Azure Local and this server that runs Windows Server (two editions), or a node of one edition,
    #   When    the check step T.1, I.1 or O.1 of a flow is made,
    #   Then    between two editions its What says that a move by copy is checked (disks that stand alone, their file names,
    #           a switch for each card) and that Hyper-V is not asked, and it names no Compare-VM; for one edition it names
    #           Hyper-V's own check (Compare-VM) as before,
    #   So that what the operator reads is what the wizard does,
    #   As measured by the What of each of the three steps for both pairs.
    It 'S-EDIT-1: between two editions the check names the copy check and not Compare-VM; for one edition Compare-VM' {
        foreach ($id in 'T.1', 'I.1', 'O.1') {
            $two = (New-MoveCheckStep -Id $id -Ctx @{ Name = 'VM01'; Node = @{ Name = 'node1'; TwoEditions = $true } }).What -join ' '
            $two | Should -Match 'checks what a move by copy needs \(disks that stand alone, their file names, a switch for each card\)\. Hyper-V is not asked:'
            $two | Should -Not -Match 'Compare-VM'
            $one = (New-MoveCheckStep -Id $id -Ctx @{ Name = 'VM01'; Node = @{ Name = 'node1'; TwoEditions = $false } }).What -join ' '
            $one | Should -Match 'asks Hyper-V whether the move can be made \(Compare-VM, the dry run of a move\)'
        }
    }
}
