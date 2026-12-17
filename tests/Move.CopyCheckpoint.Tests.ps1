# A VM with a checkpoint and a move by copy (Move/CopyPlan.ps1, Move/PlanLines.ps1, Phases/MoveOut.ps1, Phases/MoveIn.ps1): no line says that the
# checkpoints travel, the refusal says what to do, and the list before the pick already shows it when every move will be by
# copy. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A VM with a checkpoint, moved by copy' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Row = [pscustomobject]@{ name = 'APP-CKPT01'; computer = 'HV-NODE-01'; id = '5d4c3b2a-1908-4f7e-8d6c-5b4a39281706'; state = 'Off'
            running = $false; usedGB = 20; disks = 1; checkpoints = 1; startAction = 'Nothing'
            files = @(@{ Path = 'D:\VMs\APP-CKPT01\disk_5D4C.avhdx'; Parents = @('D:\VMs\APP-CKPT01\disk.vhdx') }) }
        foreach ($name in 'Get-MoveClusterSide', 'Get-MoveOrigin') { Mock $name { $null } }
        foreach ($name in 'Get-MoveTestIds', 'Get-MoveOpenBlocker', 'Get-MoveVMBlockers', 'Get-MoveRoomBlockers', 'Get-MoveTwinBlockers') { Mock $name { @() } }
        Mock Get-MoveOpenById { @{} }
        Mock Get-MoveRows { @($script:Row) }
        foreach ($name in 'Get-MoveCopyWords', 'Get-MoveCardLines', 'Get-MoveParentLines') { Mock $name { @() } }
        Mock Get-MoveSideText { 'this server' }
    }

    # S-COPY-1 A VM whose disk stands on a checkpoint is refused for a move by copy, with what to do, and no line contradicts it.
    #   Given   a VM of this server with one checkpoint (its disk stands on another disk), and every node of the cluster runs the
    #           other edition, so every move to the cluster is by copy,
    #   When    the list of flow O and the reasons of flow I are made, and the plan lines of a copy plan and of a live plan are written,
    #   Then    the VM is listed with a warning that names the reason and the task (delete its checkpoints in Hyper-V Manager and
    #           wait for the merge, or merge a differencing disk; then run the move again): a warning keeps no VM out of the list,
    #           and the check of the VM stops the copy; the copy plan has no line that says the checkpoints travel with it, the
    #           live plan still has it; with a node of one edition the VM has no warning,
    #   So that the person reads one consistent answer and what to do about it, before anything is picked,
    #   As measured by the Warn list of Get-MoveOutList and Get-MoveInReasons for both pairs and the plan lines of both ways.
    It 'S-COPY-1: a checkpoint is named with its task before the pick, and the copy plan does not say it travels' {
        $run = @{ Cfg = @{ VMName = 'VM01' }; HostLabel = 'HV-NODE-01'; Record = @{}; Link = @{ Nodes = @(@{ Name = 'node1'; TwoEditions = $true }) } }
        $list = Get-MoveOutList -Run $run
        @($list.Cannot).Count | Should -Be 0 -Because 'a checkpoint is a warning, and a warning keeps no VM out of the list'
        @($list.Can).Count | Should -Be 1
        $why = @($list.Warn[0].Why) -join ' '
        $why | Should -Match '^its disk D:\\VMs\\APP-CKPT01\\disk_5D4C\.avhdx stands on another disk \(a checkpoint or a differencing disk\): a move by copy '
        $why | Should -Match 'To move it: delete its checkpoints in Hyper-V Manager \(that merges them into its disk\) and wait until the merge has ended, '
        $why | Should -Match 'or merge a differencing disk into a disk that stands alone \(Edit Disk, Merge\); then run the move again$'
        @(Get-MoveReasonSteps -Why @($list.Warn[0].Why)).Count | Should -Be 0 -Because 'the reason names its task already'

        $run.Link.Nodes[0].TwoEditions = $false
        @((Get-MoveOutList -Run $run).Warn).Count | Should -Be 0 -Because 'between servers of one edition the checkpoint travels'

        Mock Get-MoveRunCpu { $null }
        Mock Get-MoveBlockers { @() }
        $in = @{ Nodes = @(@{ Name = 'HV-NODE-01'; TwoEditions = $true }); Record = @{} }
        (@(Get-MoveInReasons -Run $in -Row $script:Row -Target @{}) -join ' ') | Should -Match '^its disk .+then run the move again$'
        $in.Nodes[0].TwoEditions = $false
        @(Get-MoveInReasons -Run $in -Row $script:Row -Target @{}).Count | Should -Be 0 -Because 'flow I: a node of one edition'

        $plan = @{ Row = $script:Row; Folder = 'C:\ClusterStorage\Volume1\APP-CKPT01'; Method = 'copy'; Deferred = @() }
        (@(Get-MovePlanLines -Plan $plan -Group $null -Target $null) -join ' ') | Should -Not -Match 'travel with it'
        $plan.Method = 'live'
        (@(Get-MovePlanLines -Plan $plan -Group $null -Target $null) -join ' ') | Should -Match 'its 1 checkpoint\(s\) travel with it'
    }
}
