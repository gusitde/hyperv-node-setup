BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# S-NOPROOF: the trip of the test VM is a rehearsal, not a condition. Flows I and O without a proof of the path for this cluster, or
# after a proof that found the cluster's care failing, say what was not shown and ask once; after a yes the VMs are listed, checked,
# asked and moved as in any run, and a run between two editions of Windows takes its way (by copy) from the editions.

Describe 'Phase 5: a move without the proof of the path' {
    It 'S-NOPROOF-1: flow I without a proof, a yes: the WARN line, one question, the VM is listed, asked and arrives; exit 0' {
        $null = Initialize-HVIn -NoProof
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.151' }
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'WARN' 'The path is not proven for AZL-OLD: the test VM has not made the trip to a node and back.').Count | Should -Be 1
        (Test-HVInAsked 'Move VMs although the path is not proven?') | Should -BeTrue
        (Get-HVInLines 'INFO' 'this run moves VMs without the proof of the path.').Count | Should -Be 1
        @($global:HVLines | Where-Object { $_.StartsWith('FAIL ') }).Count | Should -Be 0
        Get-HVInAt 'VMS THAT CAN MOVE' | Should -BeGreaterThan -1
        Assert-HVInArrived -Name 'X'
    }

    It 'S-NOPROOF-2: the step that removes the role says that the path was not proven with the test VM' {
        $null = Initialize-HVIn -NoProof
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.152' }
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 0
        (Test-HVInAsked 'The path was not proven with the test VM, so it was not tried whether this cluster lets a VM go') | Should -BeTrue
    }

    It 'S-NOPROOF-3: a proof that found the care failing: asked once; after a yes a VM with a role is offered, not refused' {
        $null = Initialize-HVIn -Care 'failed' -CareWhy 'it stopped'
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.153' }
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 0
        $warn = "The proof of the path found the cluster's care failing (it stopped). The trip of the test VM is a rehearsal"
        (Get-HVInLines 'WARN' $warn).Count | Should -Be 1
        (Test-HVInAsked "The proof of the path found the cluster's care failing (it stopped): this step may fail") | Should -BeTrue
        Assert-HVInArrived -Name 'X'
    }

    It 'S-NOPROOF-4: a proof that found the care failing, a no: exit 2, no list, nothing changed' {
        $null = Initialize-HVIn -Care 'failed' -CareWhy 'it stopped'
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X'
        Invoke-HVIn -Answers @('n') | Should -Be 2
        Get-HVInAt 'VMS THAT CAN MOVE' | Should -Be -1
        Assert-HVInNoChange
        Assert-HVInStays -Name 'X'
    }

    It 'S-NOPROOF-5: an older Windows here and no proof: after the yes the gap is no reason against a VM with a role' {
        $gap = @{ Here = '20348'; Node = 'AZL-N1'; Build = '25398' }
        $group = @{ Name = 'X' }
        @(Get-MoveCareBlockers -Group $group -Proof $null -Gap $gap -Id 'a').Count | Should -Be 1
        @(Get-MoveCareBlockers -Group $group -Proof $null -Gap $gap -Id 'a' -Accepted $true).Count | Should -Be 0
        @(Get-MoveCareBlockers -Group $group -Proof @{ care = 'failed'; careWhy = 'it stopped' } -Gap $null -Id 'a').Count | Should -Be 1
        @(Get-MoveCareBlockers -Group $group -Proof @{ care = 'failed'; careWhy = 'it stopped' } -Gap $null -Id 'a' -Accepted $true).Count | Should -Be 0
    }

    It 'S-NOPROOF-6: two editions and no proof: the run is by copy, so the shut-down question and the keep question are asked' {
        $null = Initialize-HVIn -NoProof
        Set-HVTwoEditions -W $global:HVWorld
        Clear-HVInVms
        $null = Add-HVInVm -Name 'APP-RUN01'
        Invoke-HVIn -Marks @('1') -Answers @('y', 'n', 'n') | Out-Null
        (Get-HVConsoleMatch 'Shut running VMs down for their move\?').Count | Should -Be 1
        (Get-HVConsoleMatch 'Move running VMs although Microsoft does not support it\?').Count | Should -Be 0
        $null = Initialize-HVIn -NoProof
        Set-HVTwoEditions -W $global:HVWorld
        Clear-HVInVms
        $null = Add-HVInVm -Name 'APP-OFF01' -Vm @{ State = 'Off' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'n', 'n') | Out-Null
        (Get-HVConsoleMatch 'Keep the old disk files at the source after each move\?').Count | Should -Be 1
    }

    It 'S-NOPROOF-7: the way of a run without a proof is read from the editions (Test-MoveRunCopy)' {
        $two = [pscustomobject]@{ Name = 'AZL-N1'; TwoEditions = $true }
        $one = [pscustomobject]@{ Name = 'AZL-N2'; TwoEditions = $false }
        $rows = @([pscustomobject]@{ computer = 'AZL-N2' })
        Test-MoveRunCopy -Run @{ Link = @{ Nodes = @($two, $one) }; Nodes = @($two, $one) } -Rows $rows | Should -BeFalse
        Test-MoveRunCopy -Run @{ Link = @{ Nodes = @($two, $one) }; Nodes = @($two, $one) } -Rows @([pscustomobject]@{ computer = 'AZL-N1' }) | Should -BeTrue
        Test-MoveRunCopy -Run @{ Link = @{ Nodes = @($two) }; Nodes = @($two) } -Rows @() | Should -BeTrue
        Test-MoveRunCopy -Run @{ Link = @{ Nodes = @($one) }; Nodes = @($one) } -Rows $rows | Should -BeFalse
    }

    It 'S-NOPROOF-8: flow O without a proof, a yes: the list is shown and the VM is asked' {
        Initialize-HVOut -NoProof
        $null = Invoke-HVOutRun -Answers @('y', '1', '1', 'n')
        @(Get-HVLineMatch '^WARN The path is not proven for AZL-OLD: ').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO You said yes \(.+\): this run moves VMs without the proof of the path\.$').Count | Should -Be 1
        @(Get-HVConsoleMatch 'VMS THAT CAN MOVE').Count | Should -BeGreaterThan 0
    }

    It 'S-NOPROOF-11: flow O after a proof that found the care failing asks nothing: it takes no cluster role away' {
        $run = @{ Cluster = 'AZL-OLD'; Record = @{ Proof = @{ cluster = 'AZL-OLD'; care = 'failed'; careWhy = 'it stopped' } } }
        Get-MoveUnprovenWhy -Run $run | Should -Be ''
        Get-MoveUnprovenWhy -Run $run -Care $true | Should -Be "The proof of the path found the cluster's care failing (it stopped)"
        Get-MoveFlowGate -Run $run | Should -Be 0
        $run.Record.Proof.cluster = 'AZL-OTHER'
        Get-MoveUnprovenWhy -Run $run | Should -BeLike 'The path is not proven for AZL-OLD:*'
    }

    It 'S-NOPROOF-9: without the proof, what Hyper-V says while the cluster cares for the VM does not stop it: a plan line, and I.3 asks again' {
        $null = Initialize-HVIn -NoProof
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.159' }
        $global:HVWorld.MoveClusteredRefusal = @(@{ Message = 'The VM is clustered.'; MessageId = 21026 })
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 0
        $line = "Hyper-V says The VM is clustered (message 21026) while the cluster cares for it; the path was not proven, so it is not known " +
            "whether that only means 'clustered': checked again at step I.3 once the role is gone"
        (Get-HVInLines 'INFO' $line).Count | Should -Be 1
        (Get-HVInLines 'FAIL' 'Prove the path').Count | Should -Be 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X'
    }

    It 'S-NOPROOF-10: a proof made for another cluster gives the plan nothing; a check that could not run is made again at I.3' {
        $proof = @{ cluster = 'AZL-OTHER'; clustered = @{ ids = @(21026); error = '' }; method = 'copy'; care = 'proven' }
        $use = Get-MoveRoleProof -Run @{ Cluster = 'AZL-OLD'; Record = @{ Proof = $proof }; Method = ''; Unproven = '2026-01-01 10:00 UTC+00:00' }
        $use.Clustered | Should -BeNullOrEmpty
        $use.Pair | Should -Be ''
        $use.Unproven | Should -BeTrue
        $own = Get-MoveRoleProof -Run @{ Cluster = 'azl-other'; Record = @{ Proof = $proof }; Method = ''; Unproven = '' }
        @($own.Clustered.ids) | Should -Be @(21026)
        $own.Pair | Should -Be 'copy'
        $own.Unproven | Should -BeFalse
        $problem = try { throw 'The operation failed.' } catch { $_ }
        $plan = @{ Deferred = @(); Refused = @() }
        Set-MovePlanThrow -Plan $plan -Problem $problem -Clustered $null -ForRole $true -Unproven $true
        @($plan.Refused).Count | Should -Be 0
        @($plan.Deferred)[0] | Should -BeLike 'Compare-VM could not run for it while the cluster cares for it (The operation failed); the path was not proven*'
        $plan = @{ Deferred = @(); Refused = @() }
        Set-MovePlanThrow -Plan $plan -Problem $problem -Clustered $null -ForRole $true
        @($plan.Deferred).Count | Should -Be 0
        @($plan.Refused)[0] | Should -BeLike "Hyper-V's own check of the move (Compare-VM) could not run: The operation failed.*Prove the path*"
    }
}
