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
            'now \(70\.0%\), the alert line is at 70% \(42,?000\.0 GB\); the move adds 31\.0 GB of disks, and the pool keeps (one copy|\d+ copies) ' +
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
        $warn = '^WARN the storage pool is past its alert line already \(75\.0% used, the line is at 70%\); this move adds 31\.0 GB\. ' +
            'The move itself has room: [\d,.]+ GB are free for it\.$'
        Get-HVOutSaid $warn | Should -Be 1
        Get-HVOutSaid 'passes its alert line with this move' | Should -Be 0
        Get-HVOutSaid '^FAIL' | Should -Be 0
    }
}
