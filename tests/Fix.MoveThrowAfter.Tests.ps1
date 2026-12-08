# Phase 5: a move step whose Move-VM fails is judged by where the VM is afterwards, never by the error alone. The trip of the test VM
# (T.2) and its way back (T.6) say 'moved' when the VM stands at its destination alone, 'not moved: <first line of the error>' when it
# stands at its source alone, and stay open otherwise. After a T.2 that failed, the end of the proof says where the test VM is now,
# and names a node that could not be asked.
# Flow O (O.2) and flow I (I.4) write their entries once the flow has read where the VM is: they are shown as they were. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1d2c3b-4a59-4e7d-8c21-0a1b2c3d4e5f'
    $script:Stayed = "WARN The test VM stayed on this server: choose 'Prove the path' again for a new proof."
    $script:OnN1 = "WARN The test VM is still on AZL-N1: choose 'Prove the path' again to bring it back."
    $script:Again = "WARN The test VM is on this server again, but the proof did not end: choose 'Prove the path' again for a new proof."
    # The latest trip of the test VM in the record file, and every entry of its way back.
    function script:Get-Trip { return @((Get-HVProofRecord).moves | Where-Object { $_.way -eq 'test to the cluster' })[-1] }
    function script:Get-Backs { return @((Get-HVProofRecord).moves | Where-Object { $_.way -eq 'test back' }) }
    function script:Get-Said { param([string]$Line) return @($global:HVLines | Where-Object { $_ -eq $Line }).Count }
    # A context of flow T after its steps, for the end line alone: the proof went to AZL-N1.
    function script:New-EndCtx {
        $nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' })
        $run = @{ Nodes = $nodes; Others = @(); Record = @{ Proof = $null } }
        return @{ Id = $script:Id; Name = 'VM01'; Node = $nodes[0]; Trip = @{ id = $script:Id }; Run = $run; Moved = $false }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'T.2: Move-VM moves the test VM to the node, then fails' {
    BeforeAll {
        Initialize-HVProofTest
        Set-HVOutAfterMove { throw 'The remote procedure call failed.' }
        $script:One = Invoke-HVProof
        $script:Places = @(Get-HVProofPlaces)
        $script:Trip = Get-Trip
        $script:Backs = @(Get-Backs)
        $script:WarnCount = @(Get-HVLineMatch '^WARN The test VM').Count
        $script:EndSaid = Get-Said $script:OnN1
        $script:Two = Invoke-HVProof -Answers @('4')
    }
    It 'the step fails with the error, exit 3, only Move-VM ran, the VM runs on AZL-N1, and the trip says moved with no time and no way back' {
        $script:One.Exit | Should -Be 3
        @($script:One.Text | Where-Object { $_ -match '^\s+FAIL\s+Step T\.2 To the node failed: The remote procedure call failed\.$' }).Count | Should -Be 1
        $script:One.Calls | Should -Be @('Move-VM')
        $script:Places | Should -Contain 'VM01@azl-n1=Running'
        @($script:Places | Where-Object { $_ -like 'VM01@host*' }).Count | Should -Be 0
        $script:Trip.result | Should -Be 'moved'
        $script:Trip.seconds | Should -Be 0
        $script:Backs.Count | Should -Be 0
    }
    It 'the end says where the test VM is and what brings it back, in one WARN line; the next page finds the proof that did not end' {
        $script:EndSaid | Should -Be 1
        $script:WarnCount | Should -Be 1
        $script:Two.Exit | Should -Be 2
        @(Get-HVLineMatch "^INFO The test VM is on AZL-N1 since .+, a proof that did not end: 'Prove the path' brings it back\.$").Count | Should -Be 1
    }
}

Describe 'T.2 failed and the test VM never left this server' {
    BeforeEach { Initialize-HVProofTest }
    It 'Move-VM fails before it moves: the trip says not moved with the error, and the end says the test VM stayed here' {
        $global:HVWorld.MoveFails = 'The migration failed: 0x8009030E'
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $run.Calls | Should -Be @('Move-VM')
        (Get-Trip).result | Should -Be 'not moved: The migration failed: 0x8009030E'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-Said $script:Stayed | Should -Be 1
        @(Get-HVLineMatch 'on this server again').Count | Should -Be 0
    }
    It 'Move-VM ends without an error and moves nothing: the end says the test VM stayed here, never that it is here again' {
        Mock Move-VM { Add-HVMoveCall 'Move-VM' @{} }
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $fail = 'FAIL Step T.2 To the node failed: the step ran, but its result is not there: VM01 is not on AZL-N1: it is on this server'
        Get-Said $fail | Should -Be 1
        (Get-Trip).result | Should -Be 'not moved: VM01 is not on AZL-N1: it is on this server'
        Get-Said $script:Stayed | Should -Be 1
        @(Get-HVLineMatch 'on this server again').Count | Should -Be 0
    }
}

Describe 'T.2: Move-VM leaves a twin of the test VM, then fails' {
    It 'the trip stays open as it was written before the move, and the end names the twin' {
        Initialize-HVProofTest
        $global:HVWorld.MoveLeavesTwin = @('VM01')
        Set-HVOutAfterMove { throw 'The remote procedure call failed.' }
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        (Get-Trip).result | Should -Be 'moving'
        @(Get-Backs).Count | Should -Be 0
        Get-Said 'WARN The test VM is registered on this server and on AZL-N1: a twin. Two copies of one VM must never run.' | Should -Be 1
        @(Get-HVLineMatch '^WARN The test VM').Count | Should -Be 1
    }
}

Describe 'T.6: Move-VM moves the test VM back to this server, then fails' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVFixMoves = 0
        Set-HVOutAfterMove {
            $global:HVFixMoves = [int]$global:HVFixMoves + 1
            if ($global:HVFixMoves -eq 2) { throw 'The remote procedure call failed.' }
        }
        $script:One = Invoke-HVProof
        $script:Lines1 = @($global:HVLines)
        $script:Places = @(Get-HVProofPlaces)
        $script:Rec = Get-HVProofRecord
        $script:Backs = @(Get-Backs)
        $script:Open = Get-MoveTestTrip -Record (Read-MoveRecord)
        $script:Two = Invoke-HVProof -Answers @('4')
    }
    It 'the step fails with the error, exit 3, no proof is written, and the way back says moved with no time: the trip is closed' {
        $script:One.Exit | Should -Be 3
        @($script:Lines1 | Where-Object { $_ -eq 'FAIL Step T.6 Back to this server failed: The remote procedure call failed.' }).Count | Should -Be 1
        $script:One.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Move-VM')
        $script:Places | Should -Contain 'VM01@host=Running'
        @($script:Places | Where-Object { $_ -like 'VM01@azl-n*' }).Count | Should -Be 0
        $script:Rec.proof | Should -BeNullOrEmpty
        $script:Backs.Count | Should -Be 1
        $script:Backs[0].result | Should -Be 'moved'
        $script:Backs[0].seconds | Should -Be 0
        $script:Open | Should -BeNullOrEmpty
    }
    It 'the end says the test VM is on this server again and the proof did not end; the next page has it on this server (the control)' {
        @($script:Lines1 | Where-Object { $_ -eq $script:Again }).Count | Should -Be 1
        @($script:Lines1 | Where-Object { $_ -match '^WARN The test VM' }).Count | Should -Be 1
        $script:Two.Exit | Should -Be 2
        @(Get-HVLineMatch '^INFO The test VM VM01 is on this server\.$').Count | Should -Be 1
        @(Get-HVLineMatch 'a proof that did not end').Count | Should -Be 0
    }
}

Describe 'The end of a proof whose T.2 failed, read by where the test VM is' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }
    It 'on this server alone, with Ctx.Moved set: the test VM stayed there, and the line never says again' {
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @() } }
        $ctx = New-EndCtx
        $ctx.Moved = $true
        Write-MoveTestEnd -Ctx $ctx -Rows @(@{ Id = 'T.2'; Result = 'FAIL' })
        Get-Said $script:Stayed | Should -Be 1
        @(Get-HVLineMatch '^WARN ').Count | Should -Be 1
    }
    It 'on the node, with Ctx.Moved not set (Move-VM failed): the line names the node and what brings it back' {
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows @(@{ Id = 'T.2'; Result = 'FAIL' })
        Get-Said $script:OnN1 | Should -Be 1
        @(Get-HVLineMatch '^WARN ').Count | Should -Be 1
    }
    It 'T.2 done and T.6 failed with the test VM on this server: the line of a VM that came back, as it was (the control)' {
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @() } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows @(@{ Id = 'T.2'; Result = 'OK' }, @{ Id = 'T.6'; Result = 'FAIL' })
        Get-Said $script:Again | Should -Be 1
    }
    It 'on this server and on no node, and a node could not be asked (Move-VM failed before it moved): the line says both, never that it is away' {
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @('AZL-N2') } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows @(@{ Id = 'T.2'; Result = 'FAIL' })
        Get-Said "WARN The test VM is on this server, and AZL-N2 could not be asked: choose 'Prove the path' again once every node answers." | Should -Be 1
        @(Get-HVLineMatch '^WARN ').Count | Should -Be 1
        @(Get-HVLineMatch 'not found on one node alone|brings it back').Count | Should -Be 0
    }
    It 'T.2 done and T.6 failed, on this server and a node could not be asked: the line of a VM not found on one node alone, as it was (the control)' {
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @('AZL-N2') } }
        Write-MoveTestEnd -Ctx (New-EndCtx) -Rows @(@{ Id = 'T.2'; Result = 'OK' }, @{ Id = 'T.6'; Result = 'FAIL' })
        $want = ("WARN The test VM was not found on one node alone: it is on this server; not asked: AZL-N2. 'Prove the path' brings it back " +
            'once it is on one usable node.')
        Get-Said $want | Should -Be 1
    }
}

Describe 'O.2 and I.4: Move-VM moves the VM, then fails; the entry is written by where the VM is, as it was (the controls)' {
    It 'O.2: the entry stays open as moved with the note, the WARN offers Finish at the next start, no role is made' {
        Initialize-HVOut
        Set-HVOutAfterMove { throw 'The remote procedure call failed.' }
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y') | Should -Be 3
        Get-HVOutSaid '^FAIL Step O\.2 Move failed: The remote procedure call failed\.$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        $entry = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $entry.result | Should -Be 'moved'
        $entry.note | Should -Be "without the cluster's care: step O.3 did not run"
        $warn = ("WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care (step O.3 did not run): the cluster does not restart it when its node fails, " +
            "and an update run does not take it along. Start phase 5 again: it offers 'Finish what was left' for it.")
        Get-Said $warn | Should -Be 1
        $row = @(Get-HVOutEndRows)[0]
        $row.Result | Should -Be "failed at O.2: The remote procedure call failed.; left on AZL-N1 without the cluster's care"
    }
    It 'I.4: the entry says moved, the end row names the failure, and the VM is on this server' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.112' }
        Set-HVOutAfterMove { throw 'The remote procedure call failed.' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Get-HVInWhere 'X' | Should -Be 'host'
        @(Get-HVInEntries 'X')[-1].result | Should -Be 'moved'
        (Get-HVInEnd 'X').Result | Should -Be 'failed at I.4: The remote procedure call failed.'
        (Get-HVInEnd 'X').'Now on' | Should -Be 'this server'
    }
}
