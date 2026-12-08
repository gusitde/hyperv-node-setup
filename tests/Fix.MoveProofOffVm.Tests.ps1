# Phase 5, flow T, step T.5 "Out of the cluster's care" with a test VM that does not run. The step shows whether a RUNNING VM keeps
# running when its role is removed, so with a test VM that is off it changes nothing: it reads the state on the node before anything
# is changed and fails with what to do. The role stays, the care of the trip is left as it was, the trip stays open, and the next
# 'Prove the path' starts at step T.5 again. The end line of the proof is then that of a no at T.5. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1d2c3b-4a59-4e7d-8c21-0a1b2c3d4e5f'
    # The state of the test VM wherever the world holds it on a node.
    function script:Set-TestVmState {
        param([string]$State)
        foreach ($fqdn in @($global:HVWorld.Nodes.Keys)) {
            foreach ($vm in @($global:HVWorld.Nodes[$fqdn].VMs)) { if ($vm.Name -eq 'VM01') { $vm.State = $State } }
        }
    }
    function script:Get-Trip { return @((Get-HVProofRecord).moves | Where-Object { $_.way -eq 'test to the cluster' })[-1] }
    function script:Get-Said { param([object[]]$Lines, [string]$Line) return @($Lines | Where-Object { $_ -eq $Line }).Count }
    # What T.5 says when the test VM does not run, for a state.
    function script:Get-OffText {
        param([string]$State)
        return ("the test VM is $State on AZL-N1: this step shows whether a running VM keeps running. Start it on AZL-N1 (Start-VM), then " +
            "choose 'Prove the path' again; nothing was changed")
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A no at T.5, then the test VM is off on the node when the next proof reaches T.5' {
    BeforeAll {
        Initialize-HVProofTest
        $script:One = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'n')
        $script:Lines1 = @($global:HVLines)
        Set-TestVmState -State 'Off'
        $script:Two = Invoke-HVProof -Answers @('1', 'y')
        $script:Lines2 = @($global:HVLines)
        $script:Console2 = @($global:HVConsole)
        $script:Trip2 = Get-Trip
        $script:Rec2 = Get-HVProofRecord
        $script:Role2 = $global:HVWorld.ClusterRoles.ContainsKey("$($script:Trip2.id)".ToLower())
        $script:Places2 = @(Get-HVProofPlaces)
        Set-TestVmState -State 'Running'
        $script:Three = Invoke-HVProof -Answers @('1', 'y', 'y', 'y')
        $script:Console3 = @($global:HVConsole)
        $script:Rec3 = Get-HVProofRecord
    }
    It 'the first proof ends at the no, and its end line says that the next proof starts at step T.5 (the control)' {
        $script:One.Exit | Should -Be 2
        $line = "WARN The test VM stays on AZL-N1 under the cluster's care. The next 'Prove the path' starts at step T.5."
        Get-Said -Lines $script:Lines1 -Line $line | Should -Be 1
    }
    It 'the next proof starts at step T.5, which fails before anything is changed and says what to do; exit 3; the end line is that of a no at T.5' {
        @($script:Console2 | Where-Object { $_ -match '^\s+STEP 1/3\s+T\.5\s+Out of the cluster''s care' }).Count | Should -Be 1
        $script:Two.Exit | Should -Be 3
        $script:Two.Calls.Count | Should -Be 0
        $fail = "FAIL Step T.5 Out of the cluster's care failed: $(Get-OffText -State 'Off')"
        Get-Said -Lines $script:Lines2 -Line $fail | Should -Be 1
        @($script:Lines2 | Where-Object { $_ -match 'this cluster stops a VM that leaves its care' }).Count | Should -Be 0
        $kept = "WARN The test VM stays on AZL-N1 under the cluster's care. The next 'Prove the path' starts at step T.5. Start it there first (Start-VM)."
        Get-Said -Lines $script:Lines2 -Line $kept | Should -Be 1
        @($script:Lines2 | Where-Object { $_ -match '^WARN .*bring it back' }).Count | Should -Be 0
        @($script:Lines2 | Where-Object { $_ -match '^WARN The test VM' }).Count | Should -Be 1
        @($script:Lines2 | Where-Object { $_ -match "^WARN Flow I does not take a VM's cluster role away" }).Count | Should -Be 0
    }
    It 'the role stays, the trip keeps no outcome of the care and stays open, and no proof is written' {
        $script:Role2 | Should -BeTrue
        "$($script:Trip2.care)" | Should -Be ''
        "$($script:Trip2.careWhy)" | Should -Be ''
        @($script:Rec2.moves | Where-Object { $_.way -eq 'test back' }).Count | Should -Be 0
        $script:Rec2.proof | Should -BeNullOrEmpty
        $script:Places2 | Should -Contain 'VM01@azl-n1=Off'
    }
    It 'once the test VM runs again, the next proof starts at step T.5 again and proves the care' {
        @($script:Console3 | Where-Object { $_ -match '^\s+STEP 1/3\s+T\.5\s+Out of the cluster''s care' }).Count | Should -Be 1
        $script:Three.Exit | Should -Be 0
        $script:Three.Calls | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        $script:Rec3.proof.care | Should -Be 'proven'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
    }
}

Describe 'Step T.5 reads the test VM on its node before it changes anything' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVCareNoted = @()
        Mock Get-MoveRoleMoved { '' }
        Mock Remove-ClusterVMGroup { }
        Mock Get-ClusterVMGroup { $null }
        Mock Set-MoveTripCare { $global:HVCareNoted += "$Care|$Why" }
        $node = @{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }
        $script:Ctx = @{ Id = $script:Id; Name = 'VM01'; Node = $node; Trip = @{ id = $script:Id }; Run = @{ ClusterAddress = 'AZL-OLD'; Record = @{} } }
    }
    It 'a test VM that is <State> on its node: the step throws with what to do, removes no role and notes no care' -ForEach @(
        @{ State = 'Off' }
        @{ State = 'Saved' }
    ) {
        $global:HVOffState = $State
        Mock Get-MoveVM { [pscustomobject]@{ State = $global:HVOffState } }
        { Invoke-MoveCareOffTest -Ctx $script:Ctx } | Should -Throw -ExpectedMessage (Get-OffText -State $State)
        Should -Invoke Remove-ClusterVMGroup -Times 0 -Exactly
        @($global:HVCareNoted).Count | Should -Be 0
        $script:Ctx.CareKept | Should -Be 'off'
    }
    It 'the test VM is not on its node: the step throws, removes no role and notes no care' {
        Mock Get-MoveVM { $null }
        { Invoke-MoveCareOffTest -Ctx $script:Ctx } | Should -Throw -ExpectedMessage 'the test VM is not on AZL-N1 any more: nothing was changed'
        Should -Invoke Remove-ClusterVMGroup -Times 0 -Exactly
        @($global:HVCareNoted).Count | Should -Be 0
        $script:Ctx.CareKept | Should -Be 'gone'
    }
    It 'a running test VM: the role is removed and the trip notes the care as proven (the control)' {
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running' } }
        Invoke-MoveCareOffTest -Ctx $script:Ctx
        Should -Invoke Remove-ClusterVMGroup -Times 1 -Exactly
        $global:HVCareNoted | Should -Be @('proven|')
        "$($script:Ctx.CareKept)" | Should -Be ''
    }
}

Describe 'The end line of a proof whose step T.5 failed, read by where the test VM is' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' })
        $run = @{ Nodes = $nodes; Others = @(); Record = @{ Proof = $null } }
        $script:Ctx = @{ Id = $script:Id; Name = 'VM01'; Node = $nodes[0]; Trip = @{ id = $script:Id }; Run = $run }
        $script:Rows = @(@{ Id = 'T.5'; Result = 'FAIL' }, @{ Id = 'T.6'; Result = 'SKIP' }, @{ Id = 'T.7'; Result = 'SKIP' })
    }
    It 'refused because it is off, and still on the node: the line of a no at T.5, and to start it there first' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() } }
        $script:Ctx.CareKept = 'off'
        Write-MoveTestEnd -Ctx $script:Ctx -Rows $script:Rows
        $want = "WARN The test VM stays on AZL-N1 under the cluster's care. The next 'Prove the path' starts at step T.5. Start it there first (Start-VM)."
        Get-Said -Lines $global:HVLines -Line $want | Should -Be 1
        @($global:HVLines | Where-Object { $_ -match '^WARN ' }).Count | Should -Be 1
    }
    It 'refused because it was not on its node, and it is on another node now: the line of a no at T.5, with no word of a start' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N2'); Unread = @() } }
        $script:Ctx.CareKept = 'gone'
        Write-MoveTestEnd -Ctx $script:Ctx -Rows $script:Rows
        $want = "WARN The test VM is on AZL-N2 now, not on AZL-N1, under the cluster's care. The next 'Prove the path' starts at step T.5."
        Get-Said -Lines $global:HVLines -Line $want | Should -Be 1
        @($global:HVLines | Where-Object { $_ -match '^WARN ' }).Count | Should -Be 1
    }
    It 'T.5 failed with no mark (its removal failed): the line that brings it back, as it was (the control)' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() } }
        Write-MoveTestEnd -Ctx $script:Ctx -Rows $script:Rows
        Get-Said -Lines $global:HVLines -Line "WARN The test VM is still on AZL-N1: choose 'Prove the path' again to bring it back." | Should -Be 1
    }
}
