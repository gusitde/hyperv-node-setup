# Phase 5, flow T, the end of a path proof that did not finish. The WARN at the end of a path proof that did not
# end names the node the test VM is really on: it is read again by its id, never taken from the node the proof started on, and when
# it is not on one node alone the line says so. The check of T.3 "Under the cluster's care" says plainly when the test VM is not on
# its node any more, and the care it notes in the trip names no empty state. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1d2c3b-4a59-4e7d-8c21-0a1b2c3d4e5f'
    # A context of flow T after its steps, for the end line alone: the proof started on AZL-N1; AZL-N3 is not used by phase 5.
    function script:New-EndCtx {
        $nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' })
        $run = @{ Nodes = $nodes; Others = @(@{ Name = 'AZL-N3'; Why = 'the cluster shows it as Down' }); Record = @{ Proof = $null } }
        return @{ Id = $script:Id; Name = 'VM01'; Node = $nodes[0]; Trip = @{ id = $script:Id }; Run = $run }
    }
    # The rows of a run: T.2 OK, then the result of T.5 and of T.6 ('' leaves the row out).
    function script:New-EndRows {
        param([string]$T5, [string]$T6)
        $rows = @(@{ Id = 'T.2'; Result = 'OK' })
        if ($T5) { $rows += @{ Id = 'T.5'; Result = $T5 } }
        if ($T6) { $rows += @{ Id = 'T.6'; Result = $T6 } }
        return $rows
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'the cluster moves the test VM to another node before T.5 removes its role: the end names where it is' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVWorld.ClusterMovesVm = @{ VM01 = 'azl-n2.corp.example' }
        $global:HVWorld.ClusterMovesAfter = 4
        $script:Run = Invoke-HVProof
    }
    It 'T.5 refuses and changes nothing, and the WARN names AZL-N2, where the test VM is, never AZL-N1' {
        $script:Run.Exit | Should -Be 3
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n2=Running'
        $want = "^WARN The test VM is on AZL-N2 now, not on AZL-N1: choose 'Prove the path' again to bring it back\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVLineMatch '^WARN The test VM is still on AZL-N1').Count | Should -Be 0
    }
}

Describe 'the end line of a proof that did not end, with the place read by its id' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }
    It 'a no at T.5, and the test VM is on AZL-N2 now: the line names AZL-N2 and its care, and where the next proof starts' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N2'); Unread = @() } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows (New-EndRows -T5 'STOP')
        $want = "^WARN The test VM is on AZL-N2 now, not on AZL-N1, under the cluster's care\. The next 'Prove the path' starts at step T\.5\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVLineMatch '^WARN ').Count | Should -Be 1
    }
    It 'a no at T.5, and the test VM is where the proof put it: the line of the design, unchanged' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows (New-EndRows -T5 'STOP')
        $want = "^WARN The test VM stays on AZL-N1 under the cluster's care\. The next 'Prove the path' starts at step T\.5\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'T.6 failed, and the test VM is on this server: the line says so, never that it is still on the node' {
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @() } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows (New-EndRows -T5 'OK' -T6 'FAIL')
        $want = "^WARN The test VM is on this server again, but the proof did not end: choose 'Prove the path' again for a new proof\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVLineMatch 'still on AZL-N1').Count | Should -Be 0
    }
    It 'the test VM is found nowhere: the line says that it was not found, and who was not asked' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @(); Unread = @() } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows (New-EndRows -T5 'FAIL')
        $want = ('^WARN The test VM was not found on one node alone: it is found neither on this server nor on a usable node; not asked: ' +
            "AZL-N3 \(the cluster shows it as Down\)\. 'Prove the path' brings it back once it is on one usable node\.$")
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'a node could not be asked: the line names it too, and names no place it could not see' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @('AZL-N2') } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows (New-EndRows -T5 'FAIL')
        $want = ('^WARN The test VM was not found on one node alone: it is on AZL-N1; not asked: AZL-N3 \(the cluster shows it as Down\), ' +
            "AZL-N2\. 'Prove the path' brings it back once it is on one usable node\.$")
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'a proof that ended: no line about where the test VM is, and nothing is read for it' {
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @() } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows (New-EndRows -T5 'OK' -T6 'OK')
        (Get-HVLineMatch '^WARN ').Count | Should -Be 0
        Should -Invoke Find-MoveVM -Times 0 -Exactly
    }
}

Describe 'the cluster moves the test VM away at once, while T.3 makes its role: the check says so plainly' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVWorld.ClusterMovesVm = @{ VM01 = 'azl-n2.corp.example' }
        $global:HVWorld.ClusterMovesAfter = 2
        $script:Run = Invoke-HVProof
    }
    It 'T.3 fails with a sentence that says the test VM is not on AZL-N1 any more and where it is now; no removal' {
        $script:Run.Exit | Should -Be 3
        $script:Run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        $line = @(Get-HVLineMatch '^FAIL Step T\.3 ')
        $line.Count | Should -Be 1
        $line[0] | Should -Match 'VM01 is not on AZL-N1 any more: it is on AZL-N2 now, and its role is Online$'
        $line[0] | Should -Not -Match 'is  now'
    }
}

Describe 'T.3 notes a failed care in the trip: never with an empty state' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVCareNoted = @()
        Mock Add-ClusterVMRole { }
        Mock Get-ClusterVMGroup { @{ Name = 'VM01'; State = 'Online' } }
        Mock Set-MoveTripCare { $global:HVCareNoted += "$Care|$Why" }
        $script:Ctx = New-EndCtx
    }
    It 'the test VM is not on its node once its role is made: the note says so and names the state of the role' {
        Mock Get-MoveVM { $null }
        Invoke-MoveCareOn -Ctx $script:Ctx -Id 'T.3'
        $global:HVCareNoted | Should -Be @('failed|once its role was made, it was not on AZL-N1 any more (its role is Online)')
    }
    It 'the test VM is off once its role is made: the note names that state, as before' {
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Off' } }
        Invoke-MoveCareOn -Ctx $script:Ctx -Id 'T.3'
        $global:HVCareNoted | Should -Be @('failed|making its role left it Off (its role is Online)')
    }
    It 'the test VM runs and its role is Online: nothing is noted' {
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running' } }
        Invoke-MoveCareOn -Ctx $script:Ctx -Id 'T.3'
        @($global:HVCareNoted).Count | Should -Be 0
    }
}
