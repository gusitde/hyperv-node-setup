# Phase 5, flow O: a role that cannot be made (split from Phase5.OutFailures.Tests.ps1): the cluster refuses the role, the entry of a VM
# left without the cluster's care stays open, a role that stops the VM, a node that is drained after the move. The VM is on the node without
# the cluster's care, said in a WARN line and in the table. Every test says what was shown, which changing commands ran, where each VM is
# afterwards, and what the record file holds.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow O: a role that cannot be made' {
    BeforeEach { Initialize-HVOut }
    It 'the cluster refuses the role: FAIL at O.3, the VM is on the node without the cluster''s care, said in the WARN line and the table; exit 3' {
        $global:HVWorld.ClusterAddFails = 'the cluster refused the role'
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y')
        $code | Should -Be 3
        Get-HVOutSaid '^FAIL Step O\.3 Under the cluster''s care failed: the cluster refused the role$' | Should -Be 1
        Get-HVOutSaid '^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster''s care \(step O\.3 failed: the cluster refused the role\): ' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
        $rows = Get-HVOutEndRows
        $rows[0].Result | Should -Be "failed at O.3: the cluster refused the role; left on AZL-N1 without the cluster's care"
        $rows[0].'Now on' | Should -Be 'AZL-N1'
        $rows[1].Result | Should -Be 'not started: APP-NEW01 failed first' -Because 'the list ends at the VM that failed'
        @(Get-HVOutEntries -Name 'APP-OFF01').Count | Should -Be 0
    }
    # A VM left without the care because O.3 failed or was not offered keeps an OPEN entry (result moved, the
    # reason in its note), so that the next start of phase 5 offers "Finish what was left" for it. Only a plain no of the operator closes it.
    It 'the entry of a VM left without the care stays open as moved, with the reason in its note: <Case>' -ForEach @(
        @{ Case = 'O.3 failed'; Why = 'step O.3 failed: the cluster refused the role' }
        @{ Case = 'O.3 was not offered'; Why = 'step O.3 was not offered: AZL-N1 is being drained now' }
    ) {
        Initialize-HVOut
        if ($Case -eq 'O.3 failed') { $global:HVWorld.ClusterAddFails = 'the cluster refused the role' }
        else { Set-HVOutNodeFlip -After 2 -Node 'AZL-N1' -State 'Up' -Drain 'InProgress' }
        $null = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $entry = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $entry.result | Should -Be 'moved'
        $entry.note | Should -Be "without the cluster's care: $Why"
        $left = @(Get-MoveLeft -Record ([pscustomobject]@{ Moves = @((Read-HVOutRecord).moves) }))
        $left.Count | Should -Be 1
        "$($left[0].vm)" | Should -Be 'APP-NEW01'
    }
    It 'a role that stops the VM: the check names the VM''s state and the command that starts it, which the wizard does not run' {
        $global:HVWorld.RoleAddStops = $true
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        $start = "APP-NEW01 is Off now: Start-ClusterGroup -Cluster 'azl-old.corp.example' -Name 'APP-NEW01' starts it \(the wizard does not run it\)"
        Get-HVOutSaid ('^FAIL Step O\.3 Under the cluster''s care failed: .*' + $start + '$') | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Be 'role made'
        (Get-HVOutEndRows)[0].Result | Should -Match '^failed at O\.3: '
    }
    It 'a node that is drained after the move: O.3 is left out, the VM is on the node without the cluster''s care; exit 1' {
        Set-HVOutNodeFlip -After 2 -Node 'AZL-N1' -State 'Up' -Drain 'InProgress'
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^INFO O\.3 Under the cluster''s care: not done, AZL-N1 is being drained now\. Nothing was changed by this step\.$' | Should -Be 1
        Get-HVOutSaid '^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster''s care \(step O\.3 was not offered: AZL-N1 is being drained now\)' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        (Get-HVOutEndRows)[0].Result | Should -Be "moved; left on AZL-N1 without the cluster's care"
    }
}
