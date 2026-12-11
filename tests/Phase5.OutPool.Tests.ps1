# Phase 5, flow O: a move past the alert line of the storage pool. The pool is counted at the check (O.1): a move that takes the
# pool past its alert line, or one into a pool past it already, is one WARN in plain words and not a refusal; the move is made. The
# facts (the size of the pool, what is used, the volume) are set in the stand-in world. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow O: the alert line of the storage pool' {
    BeforeEach { Initialize-HVOut }
    # S-POOL-1 The WARN of a move past the pool's alert line says it in plain words.
    #   Given   a thin volume of 2 TB free over a pool of 60000 GB with 41990 GB used (in a second case 45000 GB used: past the line
    #           already), and a VM whose disks need 31 GB,
    #   When    the move to the cluster is checked,
    #   Then    one WARN names the pool's size, what is used now, the alert line, what the move adds, and that the move has room; a pool
    #           past the line already is said so, with what is used, the line and what the move adds,
    #   So that the person reads at once that the pool, not the move, is the concern; As measured by the WARN, exit 0, no FAIL.
    It 'S-POOL-1: a move that takes the pool past its alert line is a WARN in plain words, not a refusal' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 41990
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000 -Thin
        $code = Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 0
        $warn = '^WARN the storage pool passes its alert line with this move: the pool holds 60,?000\.0 GB, 41,?990\.0 GB of it are used ' +
            'now \(70\.0%\), the alert line is at 70% \(42,?000\.0 GB\); the move adds [\d,.]+ GB of disks now, and they can grow up to [\d,.]+ GB ' +
            '\(the check counts 31\.0 GB for it, with its margin\), and the pool keeps (one copy|\d+ copies) ' +
            'of each\. The move itself has room: [\d,.]+ GB are free for it\.$'
        Get-HVOutSaid $warn | Should -Be 1
        Get-HVOutSaid '^FAIL' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'S-POOL-1, second case: a pool that is past its alert line before the move is said to be past it already' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 45000
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000 -Thin
        $code = Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 0
        $warn = '^WARN the storage pool is past its alert line already \(75\.0% used, the line is at 70%\); this move adds [\d,.]+ GB of disks ' +
            'now, and they can grow up to [\d,.]+ GB\. ' +
            'The move itself has room: [\d,.]+ GB are free for it\.$'
        Get-HVOutSaid $warn | Should -Be 1
        Get-HVOutSaid 'passes its alert line with this move' | Should -Be 0
        Get-HVOutSaid '^FAIL' | Should -Be 0
    }

    # S-POOLNEED-1 The WARN of the pool says what a move adds now and up to what the disks can grow, never the margin as the size.
    #   Given   a thin pool of 1000 GB with 695 GB used, its alert line at 70%, and a VM whose one dynamic disk holds 4 MB now and can
    #           grow to 10 GB; then the same pool with 750 GB used (past the line already),
    #   When    the warnings of the plan of its move are made,
    #   Then    the WARN says that the move adds 0.0 GB of disks now and that they can grow up to 10.0 GB, and names the 10.0 GB that
    #           the check counts as the check's own; the pool past its line says the same two numbers,
    #   So that nobody takes the margin of the check for the size of a VM,
    #   As measured by the two WARN texts.
    It 'S-POOLNEED-1: the pool WARN says what the move adds now and up to what its disks can grow' {
        $target = @{ Thin = $true; AlertRoomGB = 5; AlertPct = 70; PoolSizeGB = 1000; PoolUsedGB = 695; Ratio = 2; FreeGB = 300 }
        $plan = @{ Row = @{ name = 'APP-SMALL01'; usedGB = 0.004; diskGB = 10; cards = @() } }
        @(Get-MovePlanWarnings -Plan $plan -Target $target) | Should -Be @(('the storage pool passes its alert line with this move: the pool ' +
                'holds 1,000.0 GB, 695.0 GB of it are used now (69.5%), the alert line is at 70% (700.0 GB); the move adds 0.0 GB of disks now, ' +
                'and they can grow up to 10.0 GB (the check counts 10.0 GB for it, with its margin), and the pool keeps 2 copies of each. The ' +
                'move itself has room: 300.0 GB are free for it.'))
        $target.PoolUsedGB = 750
        @(Get-MovePlanWarnings -Plan $plan -Target $target) | Should -Be @(('the storage pool is past its alert line already (75.0% used, the ' +
                'line is at 70%); this move adds 0.0 GB of disks now, and they can grow up to 10.0 GB. The move itself has room: 300.0 GB are ' +
                'free for it.'))
    }
}
