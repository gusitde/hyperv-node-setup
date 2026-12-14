# Phase 5, flow T (the path proof): a no at each question and what is left where, the unfinished proof (the test VM is on a node), and the
# proof per node. The cases are a fresh and an unfinished proof, steps T.2 to T.7 with their OnNo texts, and a node
# that never carried the test VM.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'a no at each question: nothing is changed by the question, and the page says what is left where' {
    BeforeEach { Initialize-HVProofTest; $script:W = $global:HVWorld }
    It 'a no to T.2 moves nothing: no command, no record, the test VM runs at home' {
        $run = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'n')
        $run.Exit | Should -Be 2
        $run.Calls.Count | Should -Be 0
        (Get-HVLineMatch '^INFO T\.2 To the node: not done, by your answer\. Nothing was changed by this step\.').Count | Should -Be 1
        Get-HVProofRecord | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        $global:HVPrompts.Count | Should -Be 5
    }
    It 'a no to T.5 leaves the test VM on the node under the care of the cluster and says where the next proof starts' {
        $run = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'n')
        $run.Exit | Should -Be 2
        $run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        (Get-HVLineMatch '^WARN The test VM stays on AZL-N1 under the cluster''s care\. The next ''Prove the path'' starts at step T\.5\.').Count |
            Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        $id = "$((Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'VM01').VMId)".ToLower()
        $script:W.ClusterRoles[$id].Owner | Should -Be 'AZL-N1'
        $record = Get-HVProofRecord
        @($record.moves).Count | Should -Be 1
        @($record.moves)[0].result | Should -Be 'moved'
        $record.proof | Should -BeNullOrEmpty
    }
    It 'a no to T.6 leaves the test VM on the node without a role, and the page of the next start says so' {
        $run = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'y', 'n')
        $run.Exit | Should -Be 2
        $run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup')
        (Get-HVLineMatch '^WARN The test VM is still on AZL-N1: choose ''Prove the path'' again to bring it back\.').Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        $script:W.ClusterRoles.Count | Should -Be 4
        @((Get-HVProofRecord).moves | Where-Object { $_.way -eq 'test back' }).Count | Should -Be 0
        $null = Invoke-HVProof -Answers @('4')
        (Get-HVLineMatch '^INFO The test VM is on AZL-N1 since \d{4}-\d\d-\d\d .*, a proof that did not end: ''Prove the path'' brings it back\.').Count |
            Should -Be 1
    }
    It 'Back on the page, and an empty choice of the node, move nothing' {
        (Invoke-HVProof -Answers @('4')).Exit | Should -Be 2
        $run = Invoke-HVProof -Answers @('1', '')
        $run.Exit | Should -Be 2
        (Get-HVLineMatch '^INFO No choice was made\. Nothing was moved\.').Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
        Get-HVProofRecord | Should -BeNullOrEmpty
    }
}

Describe 'the unfinished proof: the test VM is on a node' {
    BeforeEach { Initialize-HVProofTest; $script:W = $global:HVWorld }
    It 'with a role and the answer of Hyper-V noted: T.5, T.6 and T.7 only, the answer is kept, no readiness report, four questions' {
        $first = @{ Message = 'The virtual machine is a cluster role.'; MessageId = 33024 }
        $script:W.MoveClusteredRefusal = @($first)
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'n')
        $script:W.MoveClusteredRefusal = $null
        $script:W.VMHost.VirtualMachineMigrationEnabled = $false
        $run = Invoke-HVProof -Answers @('1', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        $global:HVPrompts.Count | Should -Be 4
        Get-HVProofText | Should -Match 'Prove the path: bring the test VM back'
        Get-HVProofText | Should -Match 'STEP 1/3  T\.5  Out of the cluster''s care'
        (Get-HVConsoleMatch '^  T\.[1-4] ').Count | Should -Be 0
        Get-HVProofText | Should -Not -Match 'READY TO MOVE\?'
        $proof = (Get-HVProofRecord).proof
        @($proof.clustered.ids) | Should -Be @(33024)
        $proof.care | Should -Be 'proven'
        $proof.node | Should -Be 'AZL-N1'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'with a role and no answer of Hyper-V yet: T.4 asks it now, then T.5, T.6 and T.7, and the answer is noted' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'n')
        Edit-HVProofTrip -Set @{ clustered = $null }
        $script:W.MoveClusteredRefusal = @(@{ Message = 'Other.'; MessageId = 33001 })
        $run = Invoke-HVProof -Answers @('1', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        Get-HVProofText | Should -Match 'STEP 1/4  T\.4  Hyper-V''s answer under the cluster''s care'
        Get-HVProofText | Should -Match 'checked: Hyper-V says for a VM under the cluster''s care: 33001: Other'
        @((Get-HVProofRecord).proof.clustered.ids) | Should -Be @(33001)
    }
    It 'without a role and with the care proven: T.6 and T.7 only, the proof keeps the care and the answer of the trip' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'y', 'n')
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Move-VM')
        (Get-HVConsoleMatch '^  T\.[1-7] ').Count | Should -Be 2
        $proof = (Get-HVProofRecord).proof
        $proof.care | Should -Be 'proven'
        $proof.clustered.error | Should -Be ''
        Get-HVProofText | Should -Match 'and the cluster let the test VM go without stopping it'
        @((Get-HVProofRecord).moves)[-1].way | Should -Be 'test back'
        @((Get-HVProofRecord).moves)[-1].result | Should -Be 'moved'
    }
    It 'without a role and without the care steps: T.6 and T.7 only, the proof says the care was skipped' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Move-VM')
        (Get-HVProofRecord).proof.care | Should -Be 'skipped'
        Get-HVProofText | Should -Match "the cluster's care was not tried"
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'asks the live question again when the test VM runs, because the way back moves it live; a no moves nothing' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        $run = Invoke-HVProof -Answers @('1', 'n')
        $run.Exit | Should -Be 2
        $run.Calls.Count | Should -Be 0
        (Get-HVLineMatch '^INFO Nothing was moved\.').Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'only that node must be usable: the others and the readiness of this host do not matter' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        foreach ($n in 'azl-n2', 'azl-n3') { $script:W.Nodes["$n.corp.example"].Host.VirtualMachineMigrationEnabled = $false }
        $script:W.VMHost.VirtualMachineMigrationEnabled = $false
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Move-VM')
        (Get-HVLineMatch '^INFO AZL-N2 is not used by phase 5: live migration is off there\.').Count | Should -Be 1
        Get-HVProofText | Should -Not -Match 'READY TO MOVE\?'
    }
    It 'with that node not usable now: FAIL with the node and the reason, exit 1, nothing was moved, only the page choice was asked' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        $script:W.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 1
        $run.Calls.Count | Should -Be 0
        $said = '^FAIL The test VM went to AZL-N1 in a proof that did not end, and phase 5 cannot use that node now '
        (Get-HVLineMatch ($said + '\(live migration is off there\)\. Nothing was moved\.')).Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'found nowhere: FAIL names where it was looked for and which node was not asked' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        Remove-HVProofVm -Name 'VM01'
        $script:W.VmRowsFail = @('azl-n2.corp.example')
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 1
        $run.Calls.Count | Should -Be 0
        $said = '^FAIL The test VM of a proof that did not end is found neither on this server nor on a usable node; '
        (Get-HVLineMatch ($said + 'it was looked for on this server and on the usable nodes; not asked: AZL-N2\. Nothing was moved\.')).Count |
            Should -Be 1
    }
    It 'on this server and on a node at once (a twin): FAIL naming both places, nothing is moved' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        $orig = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'VM01'
        $copy = New-HVMoveVm -Name 'VM01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 127; UsedGB = 11; Clustered = $false }
        $copy.VMId = $orig.VMId
        $null = Add-HVMoveVm -W $script:W -Where 'host' -Vm $copy
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 1
        $run.Calls.Count | Should -Be 0
        (Get-HVLineMatch '^FAIL The test VM of a proof that did not end is on this server and on AZL-N1; .*Nothing was moved\.').Count | Should -Be 1
    }
}

Describe 'a trip that the run did not finish and the test VM at home' {
    It 'closes the old trip as not moved and starts a fresh proof that runs through' {
        Initialize-HVProofTest
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01'
        $trip = New-HVMoveEntry -Vm $vm -Way 'test to the cluster' -Result 'moving' -From 'HV-NODE-01' -To 'AZL-N1' `
            -Folder 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01' -FromFolder 'V:\Hyper-V\VM01'
        $null = Set-HVMoveProof -NoProof -Moves @($trip)
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Move-VM')
        $m = @((Get-HVProofRecord).moves)
        $m.Count | Should -Be 3
        $m[0].result | Should -Be 'not moved: the run ended before the move'
        $m[1].result | Should -Be 'moved'
        $m[2].way | Should -Be 'test back'
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N1'
    }
    It 'a proof of another cluster does not count: the page says so and a proof for this cluster replaces it' {
        Initialize-HVProofTest
        $null = Set-HVMoveProof -Cluster 'OTHER'
        $null = Invoke-HVProof -Answers @('4')
        (Get-HVLineMatch '^INFO The path is not proven yet for AZL-OLD \(the record proves it for OTHER, another cluster\)').Count | Should -Be 1
        (Invoke-HVProof).Exit | Should -Be 0
        (Get-HVProofRecord).proof.cluster | Should -Be 'AZL-OLD'
    }
}

Describe 'the proof per node: a move through a node that never carried the test VM is warned about' {
    BeforeEach { Initialize-HVProofTest }
    It 'a node that carried the test VM gets no WARN at the check of a VM that matters; another node does' {
        $null = Invoke-HVProof
        $first = Invoke-HVProofOutCheck -NodeNumber '1'
        $first.Exit | Should -Be 2
        (Get-HVLineMatch '^WARN No test VM was moved between').Count | Should -Be 0
        $second = Invoke-HVProofOutCheck -NodeNumber '2'
        (Get-HVLineMatch '^WARN No test VM was moved between AZL-N2 and this server yet: the path with it is not proven$').Count | Should -Be 1
        $second.Calls.Count | Should -Be 0
    }
    It 'a second proof through another node proves that node too: the first one still counts, a third node does not' {
        $null = Invoke-HVProof
        $null = Invoke-HVProof -Answers @('1', '2', '1', 'y', 'y', 'y', 'y', 'y')
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N2'
        $null = Invoke-HVProofOutCheck -NodeNumber '1'
        (Get-HVLineMatch '^WARN No test VM was moved between').Count | Should -Be 0
        $null = Invoke-HVProofOutCheck -NodeNumber '2'
        (Get-HVLineMatch '^WARN No test VM was moved between').Count | Should -Be 0
        $null = Invoke-HVProofOutCheck -NodeNumber '3'
        (Get-HVLineMatch '^WARN No test VM was moved between AZL-N3 and this server').Count | Should -Be 1
    }
    It 'the page names the node of the proof and when' {
        $null = Invoke-HVProof -Answers @('1', '2', '1', 'y', 'y', 'y', 'y', 'y')
        $null = Invoke-HVProof -Answers @('4')
        (Get-HVLineMatch '^INFO The path is proven with AZL-N2 \(AZL-OLD\) on \d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d;').Count | Should -Be 1
    }
}
