# The What of the check tasks of step 5 (T.1, I.1, O.1; Phases/MoveSteps.ps1) between two editions: Hyper-V is not asked
# there, and the text says what is checked instead. The top of the page is read in Phase5.Page.Tests.ps1. Fictional names
# only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The check tasks between two editions' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # S-EDIT-1 The check of a move says what it does for the pair it is made for.
    #   Given   a node that runs Azure Local and this server that runs Windows Server (two editions), or a node of one edition,
    #   When    the check task T.1, I.1 or O.1 of a flow is made,
    #   Then    between two editions its What says that a move by copy is checked (disks that stand alone, their file names,
    #           a switch for each card) and that Hyper-V is not asked, and it names no Compare-VM; for one edition it names
    #           Hyper-V's own check (Compare-VM) as before,
    #   So that what the operator reads is what the wizard does,
    #   As measured by the What of each of the three tasks for both pairs.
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

Describe 'The failover threshold of a cluster role' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # S-MOVEWORDS-1 A threshold that nobody set is said in words.
    #   Given   a cluster role with the failover threshold 4294967295 (it is left to the cluster), or with one that somebody set (3),
    #   When    the plan of a move and task I.2 (out of the cluster's care) say what the role carries,
    #   Then    the first reads "the cluster's default in 6 hours" and the number stands nowhere, the second "3 in 6 hours",
    #   So that a reader is not asked to understand a number that Windows keeps for "not set",
    #   As measured by the line of the plan and the What of task I.2 for both roles.
    It 'S-MOVEWORDS-1: 4294967295 is the cluster''s default, any other number stays a number' {
        foreach ($case in @{ Set = '4294967295'; Says = "the cluster's default in 6 hours" }, @{ Set = '3'; Says = '3 in 6 hours' }) {
            $group = @{ Name = 'VM01'; Owner = 'node1'; Priority = 2000; Preferred = @(); AntiAffinity = @(); FailoverThreshold = $case.Set
                FailoverPeriod = '6'; AutoFailback = '0' }
            $ctx = @{ Name = 'VM01'; Group = $group; StateBefore = 'Running'; Node = @{ Name = 'node1' }; Run = @{ Record = @{}; Cluster = 'AZL-OLD' } }
            foreach ($text in (Get-MoveGroupLine -Group $group), ((Get-MoveCareOffWhat -Ctx $ctx) -join ' ')) {
                $text | Should -Match "failover threshold and period:? \(?$($case.Says)"
                $text | Should -Not -Match '4294967295'
            }
        }
    }
}
