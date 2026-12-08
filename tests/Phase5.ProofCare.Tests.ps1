# Phase 5, flow T (the path proof): the cluster's care. T.3 puts the test VM under the care of the cluster, T.4 notes what Hyper-V answers
# for it, T.5 takes it away again. The proof says what the care came to: proven, skipped or failed with its reason, never "not tried" for
# a care that failed. The steps are T.3 to T.7 of flow T.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the care steps skipped: a no to T.3 leaves the care out and the proof says it was not tried' {
    BeforeAll {
        Initialize-HVProofTest
        $script:Run = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'y')
        $script:Record = Get-HVProofRecord
    }
    It 'goes through with 0: T.3, T.4 and T.5 are SKIP, the others OK, and seven questions were asked' {
        $script:Run.Exit | Should -Be 0
        foreach ($n in 3, 4, 5) { (Get-HVConsoleMatch "^  T\.$n +.* +SKIP +\d\d:\d\d").Count | Should -Be 1 -Because "T.$n" }
        foreach ($n in 1, 2, 6, 7) { (Get-HVConsoleMatch "^  T\.$n +.* +OK +\d\d:\d\d").Count | Should -Be 1 -Because "T.$n" }
        $global:HVPrompts.Count | Should -Be 7
        (Get-HVLineMatch '^INFO T\.3 .*not done, by your answer\. Nothing was changed by this step\.').Count | Should -Be 1
        (Get-HVLineMatch '^INFO T\.4 .*not done, the test VM has no cluster role').Count | Should -Be 1
        (Get-HVLineMatch '^INFO T\.5 .*not done, the test VM has no cluster role').Count | Should -Be 1
    }
    It 'counts two moves and no cluster command: no role was made and none removed' {
        $script:Run.Calls | Should -Be @('Move-VM', 'Move-VM')
        @(Get-HVMoveCalls 'Add-ClusterVirtualMachineRole').Count | Should -Be 0
        @(Get-HVMoveCalls 'Remove-ClusterGroup').Count | Should -Be 0
        $global:HVWorld.ClusterRoles.ContainsKey("$((Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01').VMId)".ToLower()) | Should -BeFalse
    }
    It 'writes care skipped with no reason and no answer of Hyper-V, and the proof sentence says the care was not tried' {
        $script:Record.proof.care | Should -Be 'skipped'
        $script:Record.proof.careWhy | Should -Be ''
        $script:Record.proof.clustered | Should -BeNullOrEmpty
        @($script:Record.moves)[0].care | Should -Be ''
        Get-HVProofText | Should -Match "checked: the path is proven both ways with AZL-N1 \(AZL-OLD\), the cluster's care was not tried"
        Get-HVProofText | Should -Not -Match 'let the test VM go without stopping it'
        Get-HVProofText | Should -Not -Match "Flow I does not take"
    }
    It 'leaves every VM where it was and the test VM running at home' {
        Get-HVProofPlaces | Should -Be @('APP-DB02@azl-n2=Off', 'APP-SQL01@azl-n1=Running', 'APP-WEB01@azl-n1=Running',
            'azl-old-arcbridge-control-plane-0-7f3c@azl-n3=Running', 'VM01@host=Running')
    }
    It 'the next page says the care was not tried with the test VM' {
        $null = Invoke-HVProof -Answers @('4')
        (Get-HVLineMatch "^INFO The path is proven with AZL-N1 \(AZL-OLD\) on .*; the cluster's care was not tried with the test VM\.").Count | Should -Be 1
    }
}

Describe 'the care failed at T.3: the cluster role cannot be made from this server' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVWorld.ClusterAddFails = 'The cluster API refused the role (0x80070005)'
        $script:Run = Invoke-HVProof
        $script:Trip = @((Get-HVProofRecord).moves)[0]
    }
    It 'ends the flow with 3 at T.3, counts the move and the one try, and leaves the test VM running on the node' {
        $script:Run.Exit | Should -Be 3
        $script:Run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        (Get-HVLineMatch '^FAIL Step T\.3 Under the cluster''s care failed: The cluster API refused the role \(0x80070005\)').Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        Get-HVProofPlaces | Should -Not -Contain 'VM01@host=Running'
    }
    It 'writes care failed with the error line into the trip, and no proof yet; never the words "not tried"' {
        $script:Trip.care | Should -Be 'failed'
        $script:Trip.careWhy | Should -Be 'the cluster role could not be made from this server: The cluster API refused the role (0x80070005)'
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
        Get-HVProofText | Should -Not -Match 'not tried'
    }
    It 'says where the test VM is and what to choose to bring it back' {
        (Get-HVLineMatch '^WARN The test VM is still on AZL-N1: choose ''Prove the path'' again to bring it back\.').Count | Should -Be 1
    }
    It 'the way back moves only T.6 and T.7, keeps the failed care and says what flow I does about it' {
        $global:HVWorld.ClusterAddFails = ''
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Move-VM')
        $proof = (Get-HVProofRecord).proof
        $proof.care | Should -Be 'failed'
        $proof.careWhy | Should -Be 'the cluster role could not be made from this server: The cluster API refused the role (0x80070005)'
        Get-HVProofText | Should -Match "but the cluster's care failed: the cluster role could not be made from this server"
        (Get-HVLineMatch '^WARN Flow I does not take a VM''s cluster role away on this cluster: the cluster role could not be made').Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}

Describe 'the care failed at T.3: making the role leaves the test VM stopped' {
    It 'fails the check with the state and the role state, notes care failed with both, and leaves the VM Off on the node' {
        Initialize-HVProofTest
        $global:HVWorld.RoleAddStops = $true
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        (Get-HVLineMatch '^FAIL Step T\.3 .*VM01 is Off now \(its role is Online\)').Count | Should -Be 1
        $run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        @((Get-HVProofRecord).moves)[0].care | Should -Be 'failed'
        @((Get-HVProofRecord).moves)[0].careWhy | Should -Be 'making its role left it Off (its role is Online)'
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Off'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}

Describe 'the care failed at T.5: the cluster stops the test VM when its role goes' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVWorld.RoleRemovalStops = $true
        $script:Run = Invoke-HVProof
    }
    It 'fails the check with the sentence of the design, counts the removal once and leaves the VM Off on the node without a role' {
        $script:Run.Exit | Should -Be 3
        (Get-HVLineMatch '^FAIL Step T\.5 .*VM01 is Off now: this cluster stops a VM that leaves its care').Count | Should -Be 1
        $script:Run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup')
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Off'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        $global:HVWorld.ClusterRoles.ContainsKey("$((Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'VM01').VMId)".ToLower()) | Should -BeFalse
    }
    It 'notes care failed with the state it was left in, in the trip, before anything else' {
        $trip = @((Get-HVProofRecord).moves)[0]
        $trip.care | Should -Be 'failed'
        $trip.careWhy | Should -Be 'the removal of its role left it Off'
        $trip.clustered.error | Should -Be ''
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
    }
    It 'the next run brings the test VM home cold: T.6 and T.7 only, no question about live moves, the failed care kept in the proof' {
        $run = Invoke-HVProof -Answers @('1', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Move-VM')
        Get-HVProofText | Should -Not -Match 'Move running VMs although'
        (Get-HVConsoleMatch '^  T\.[1-7] ').Count | Should -Be 2
        Get-HVProofText | Should -Match "but the cluster's care failed: the removal of its role left it Off; the way back ran with the test VM off"
        (Get-HVLineMatch '^WARN Flow I does not take a VM''s cluster role away on this cluster: the removal of its role left it Off\.').Count | Should -Be 1
        $proof = (Get-HVProofRecord).proof
        $proof.care | Should -Be 'failed'
        $proof.careWhy | Should -Be 'the removal of its role left it Off'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Off'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        @((Get-HVProofRecord).moves)[-1].way | Should -Be 'test back'
        @((Get-HVProofRecord).moves)[-1].state | Should -Be 'Off'
    }
    It 'the page then says the care failed and why' {
        $null = Invoke-HVProof -Answers @('4')
        (Get-HVLineMatch "^INFO The path is proven with AZL-N1 \(AZL-OLD\) on .*; the cluster's care failed: the removal of its role left it Off\.").Count |
            Should -Be 1
    }
}

Describe 'the care failed at T.5: the removal itself throws' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVWorld.ClusterRemoveFails = 'Access is denied'
        $script:Run = Invoke-HVProof
    }
    It 'fails with the error line, leaves the VM running on the node under the care of the cluster, and notes the care as failed' {
        $script:Run.Exit | Should -Be 3
        (Get-HVLineMatch '^FAIL Step T\.5 .*failed: Access is denied').Count | Should -Be 1
        $script:Run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup')
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        @((Get-HVProofRecord).moves)[0].careWhy | Should -Be 'the removal of its role failed: Access is denied'
    }
    It 'the next run starts at T.5 (the answer of Hyper-V is in the trip), and the care stays failed although the removal works now' {
        $global:HVWorld.ClusterRemoveFails = ''
        $run = Invoke-HVProof -Answers @('1', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        (Get-HVConsoleMatch '^  T\.4 ').Count | Should -Be 0
        $proof = (Get-HVProofRecord).proof
        $proof.care | Should -Be 'failed'
        $proof.careWhy | Should -Be 'the removal of its role failed: Access is denied'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}

Describe 'T.4: what Hyper-V answers for the test VM under the cluster''s care is noted' {
    BeforeEach { Initialize-HVProofTest }
    It 'notes the message ids of the report in the trip and the proof and says them in the check' {
        $first = @{ Message = 'The virtual machine is a cluster role.'; MessageId = 33024 }
        $global:HVWorld.MoveClusteredRefusal = @($first, @{ Message = 'Other.'; MessageId = 33001 })
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        Get-HVProofText | Should -Match "checked: Hyper-V says for a VM under the cluster's care: 33024: The virtual machine is a cluster role; 33001: Other"
        $record = Get-HVProofRecord
        @($record.proof.clustered.ids) | Should -Be @(33024, 33001)
        $record.proof.clustered.error | Should -Be ''
        @(@($record.moves)[0].clustered.ids) | Should -Be @(33024, 33001)
        $run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Move-VM')
    }
    It 'notes the first line of the error when Compare-VM throws, never fails the step, and the care is still proven' {
        $global:HVWorld.MoveClusteredRefusal = 'The operation failed with 0x80070005'
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        Get-HVProofText | Should -Match 'checked: Compare-VM did not run for it: The operation failed with 0x80070005'
        $proof = (Get-HVProofRecord).proof
        @($proof.clustered.ids).Count | Should -Be 0
        $proof.clustered.error | Should -Be 'The operation failed with 0x80070005'
        $proof.care | Should -Be 'proven'
    }
    It 'asks Hyper-V between the role made and the role removed, for this server and the folder the VM came from, and changes nothing' {
        $null = Invoke-HVProof
        $names = @($global:HVWorld.MoveCalls | ForEach-Object { $_.Name })
        $add = [array]::IndexOf($names, 'Add-ClusterVirtualMachineRole')
        $remove = [array]::IndexOf($names, 'Remove-ClusterGroup')
        $between = @($global:HVWorld.MoveCalls[($add + 1)..($remove - 1)] | Where-Object { $_.Name -eq 'Compare-VM' })
        $between.Count | Should -Be 1
        $between[0].Args.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $between[0].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\VM01'
        $between[0].Args.IncludeStorage | Should -BeTrue
        $between[0].Args.FromReport | Should -BeFalse
    }
}

Describe 'the cluster moves the test VM to another node before T.5 removes its role' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVWorld.ClusterMovesVm = @{ VM01 = 'azl-n2.corp.example' }
        $global:HVWorld.ClusterMovesAfter = 4
        $script:Run = Invoke-HVProof
    }
    It 'refuses the removal and changes nothing: no Remove-ClusterGroup was counted, the VM is on the other node' {
        $script:Run.Exit | Should -Be 3
        $script:Run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        (Get-HVLineMatch '^FAIL Step T\.5 .*the cluster moved VM01 to AZL-N2 .*nothing was changed').Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n2=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'says where the test VM is now' {
        (Get-HVLineMatch '^WARN The test VM is still on AZL-N1').Count | Should -Be 0
        (Get-HVLineMatch '^WARN .*AZL-N2').Count | Should -BeGreaterThan 0
    }
    It 'the next run finds it on AZL-N2 and goes on from there: the proof is of that node' {
        $global:HVWorld.ClusterMovesVm = @{}
        $run = Invoke-HVProof -Answers @('1', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N2'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}

Describe 'the cluster moves the test VM away at once, while T.3 makes its role' {
    It 'fails the check of T.3 with a sentence that names a state, never an empty one, and counts no removal' {
        Initialize-HVProofTest
        $global:HVWorld.ClusterMovesVm = @{ VM01 = 'azl-n2.corp.example' }
        $global:HVWorld.ClusterMovesAfter = 2
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        $line = @(Get-HVLineMatch '^FAIL Step T\.3 ')
        $line.Count | Should -Be 1
        $line[0] | Should -Not -Match 'VM01 is  now'
        $line[0] | Should -Match 'VM01 is \S+.* now'
    }
}
