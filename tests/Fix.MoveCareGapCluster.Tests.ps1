# Phase 5 while this server's Windows is older than the cluster's (the build gap): the cluster's care counts as proven only by a proof
# made for this cluster. A proof for another cluster with its care proven does not let the page offer "Finish what was left", and
# step R.1 leaves itself out with the sentence that names the command for the node while this server makes no cluster role, so
# that no caller reaches Add-ClusterVirtualMachineRole from here then. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-Choices { return @($global:HVConsole | ForEach-Object { if ("$_" -match '^\s+(\d)\) (.+)$') { $Matches[2] } }) }
    $script:Four = @('Prove the path: make a test VM in the cluster and move it to this server', 'Move VMs from the cluster to this server',
        'Move VMs from this server to the cluster', 'Back to the first page')
    $script:Why = ("this server's Windows is older than AZL-N1's, and the cluster's care was not proven from here: on AZL-N1, run " +
        "Add-ClusterVirtualMachineRole -VMId '$($global:HVFixId)'")
    # A run for a test of one function: the build gap, and a proof for the cluster named with the care given.
    function script:New-GapRun {
        param([string]$ProofCluster, [string]$Care = 'proven')
        $run = New-HVFixRun
        $run.Gap = @{ Here = '20348'; Node = 'AZL-N1'; Build = '25398' }
        $run.Record.Proof = @{ cluster = $ProofCluster; care = $Care }
        return $run
    }
    # Flow O under the build gap, and APP-NEW01 is Off on the node once Move-VM moved it: the check of O.2 fails there.
    function script:Invoke-GapRun {
        Initialize-HVOut -Care 'skipped'
        $global:HVWorld.HostBuild = '20348'
        Set-HVOutAfterMove {
            foreach ($fqdn in @($global:HVWorld.Nodes.Keys)) {
                foreach ($vm in @($global:HVWorld.Nodes[$fqdn].VMs)) { if ($vm.Name -eq 'APP-NEW01') { $vm.State = 'Off' } }
            }
        }
        return (Invoke-HVOutRun -Answers @('1', '1', 'y', 'y'))
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Under the build gap, the care of a proof counts only when the proof belongs to this cluster' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }
    It 'a proof for another cluster with its care proven: the gap sentence names the command for the node' {
        $run = New-GapRun -ProofCluster 'AZL-OTHER'
        Test-MoveProof -Record $run.Record -Cluster $run.Cluster | Should -BeFalse
        Get-MoveCareGapText -Run $run -Id $global:HVFixId -Node 'AZL-N1' | Should -Be $script:Why
    }
    It 'a proof for this cluster (its name in other letters) with its care proven: no gap sentence (the control)' {
        Get-MoveCareGapText -Run (New-GapRun -ProofCluster 'azl-old') -Id $global:HVFixId -Node 'AZL-N1' | Should -Be ''
    }
    It 'the page line of a VM left on a node without the care: the command, nothing offered, nothing locked' {
        $row = @{ Entry = (New-HVFixEntry -Way 'to the cluster' -Result 'moving'); Why = ''; Offer = $false; Lock = $false }
        $r = Set-MoveLeftNoCare -Run (New-GapRun -ProofCluster 'AZL-OTHER') -Row $row -Node 'AZL-N1' -Vm ([pscustomobject]@{ State = 'Off' })
        $r.Offer | Should -BeFalse
        $r.Lock | Should -BeFalse
        $want = ("vm1 is on AZL-N1 WITHOUT the cluster's care since its move of 2026-12-08 10:00 (Off): the cluster does not restart it " +
            'when its node fails. ' +
            "This server's Windows is older than AZL-N1's, and the cluster's care was not proven from here: on AZL-N1, run " +
            "Add-ClusterVirtualMachineRole -VMId '$($global:HVFixId)', then choose phase 5 again.")
        $r.Why | Should -Be $want
    }
}

Describe 'Step R.1 leaves itself out while this server makes no cluster role' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Save-MoveRecord { $true }
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() } }
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Off'; IsClustered = $false; OperationalStatus = @('Ok') } }
        Mock Get-MoveRoleState { @{ State = 'none'; Group = $null; Why = '' } }
        Mock Add-ClusterVMRole { }
    }
    It 'the care was not proven for this cluster (<Name>): R.1 returns the gap sentence' -ForEach @(
        @{ Name = 'a proof for another cluster, care proven'; Cluster = 'AZL-OTHER'; Care = 'proven' }
        @{ Name = 'a proof for this cluster, care skipped'; Cluster = 'AZL-OLD'; Care = 'skipped' }
    ) {
        $entry = New-HVFixEntry -Way 'to the cluster' -Result 'moved'
        $ctx = New-MoveFinishCtx -Run (New-GapRun -ProofCluster $Cluster -Care $Care) -Entry $entry
        Find-MoveFinishVM -Ctx $ctx | Should -Be $script:Why
    }
    It 'the care proven for this cluster: R.1 is not left out for the gap (the control)' {
        $ctx = New-MoveFinishCtx -Run (New-GapRun -ProofCluster 'AZL-OLD') -Entry (New-HVFixEntry -Way 'to the cluster' -Result 'moved')
        Find-MoveFinishVM -Ctx $ctx | Should -Be ''
        $ctx.Node.Name | Should -Be 'AZL-N1'
    }
    It 'flow F under the gap: R.1 is not done, no role is made, the entry keeps its result and notes why; exit 1' {
        $run = New-GapRun -ProofCluster 'AZL-OTHER'
        $entry = New-HVFixEntry -Way 'to the cluster' -Result 'moved'
        Add-MoveEntry -Record $run.Record -Entry $entry
        Invoke-MoveFinish -Run $run -Entry $entry | Should -Be 1
        Should -Invoke Add-ClusterVMRole -Times 0 -Exactly
        $entry.result | Should -Be 'moved'
        $entry.note | Should -Be "R.1 was not done: $($script:Why)"
        $info = "INFO R.1 Put vm1 back under the cluster's care: not done, $($script:Why). Nothing was changed by this step."
        @($global:HVLines | Where-Object { $_ -eq $info }).Count | Should -Be 1
    }
}

Describe 'The page under the build gap, with an open entry and a proof for another cluster whose care is proven' {
    BeforeAll {
        $null = Invoke-GapRun
        $path = Get-HVMoveRecordPath
        $record = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        @($record.moves)[-1].result = 'moving'
        $record.proof.cluster = 'AZL-OTHER'
        $record.proof.care = 'proven'
        [System.IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $record -Depth 8))
        $script:Id = "$(@($record.moves)[-1].id)"
        Clear-HVOutRun
        $script:Code = Invoke-HVOutRun -Pick '4'
    }
    It 'the WARN line names the command for the node, and the path is not proven for this cluster' {
        $warn = ("^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care since .+ \(Off\): the cluster does not restart it when its node " +
            "fails\. This server's Windows is older than AZL-N1's, and the cluster's care was not proven from here: on AZL-N1, run " +
            "Add-ClusterVirtualMachineRole -VMId '$($script:Id)', then choose phase 5 again\.$")
        @(Get-HVLineMatch $warn).Count | Should -Be 1
        $info = ("^INFO The path is not proven yet for AZL-OLD \(the record proves it for AZL-OTHER, another cluster\): 'Prove the path' makes " +
            'a test VM in the cluster and moves it to this server\.$')
        @(Get-HVLineMatch $info).Count | Should -Be 1
    }
    It 'nothing is offered for the VM and nothing is locked: the four choices, Back gives 2, no role is made, the entry stays as it was' {
        Get-Choices | Should -Be $script:Four
        @(Get-HVConsoleMatch 'Finish what was left').Count | Should -Be 0
        $script:Code | Should -Be 2
        @(Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole').Count | Should -Be 0
        @((Read-HVOutRecord).moves)[-1].result | Should -Be 'moving'
    }
}
