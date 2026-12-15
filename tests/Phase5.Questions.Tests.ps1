# Phase 5 (Move VMs), the order of the questions of the proof of earlier versions (the trip of this server's test VM to a node and back,
# which the wizard still runs to finish such a trip; Install-HVOldProof leads the choice of the page to it) as the design fixes it: the
# place (the node, the volume, the switch of each card that the node lacks, each asked only when there is more than one choice), the live
# question (when the test VM runs), then the questions of the steps T.2, T.3, T.5 and T.6; and what each no does. Every answer is
# scripted, so an extra or a missing question shows at once (every scripted answer must be taken). Counted: Move-VM, Connect-
# VMNetworkAdapter, Remove-ClusterGroup, Add-ClusterVirtualMachineRole with their values; read back: where the test VM is, its role, the
# record. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Page = 'What would you like to do?'
    $script:Node = 'Which node of the cluster?'
    $script:Volume = 'Which volume of the cluster?'
    $script:Live = 'Move running VMs although Microsoft does not support it?'
    $script:T2 = 'Move VM01 to AZL-N1 now?'
    $script:T3 = "Put VM01 under the cluster's care for this test?"
    $script:T5 = "Take VM01 out of the cluster's care again?"
    $script:T6 = 'Move VM01 back to this server now?'
}
AfterAll { Restore-HVEnvironment }

Describe 'Flow T: the order of the questions' {
    BeforeEach { Initialize-HVP5; Install-HVOldProof; $script:Test = Get-HVP5Vm -Name 'VM01' }

    It 'every answer yes: page, node, volume, live, T.2, T.3, T.5, T.6; each scripted answer is taken; the test VM is back and the path is proven' {
        Invoke-HVP5 -Answers @('1', '1', '1', 'y', 'y', 'y', 'y', 'y') | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume, $script:Live, $script:T2, $script:T3, $script:T5, $script:T6)
        $global:HVAnswers.Count | Should -Be 0
        Get-HVP5Changes | Should -Be 'Move-VM=2 Remove-ClusterGroup=1 Add-ClusterVirtualMachineRole=1'
        $moves = @(Get-HVMoveCalls -Name 'Move-VM')
        $moves[0].Args.DestinationHost | Should -Be 'azl-n1.corp.example'
        $moves[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        $moves[1].Args.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $moves[1].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\VM01'
        Get-HVP5Where -Name 'VM01' | Should -Be 'host'
        $script:Test.State | Should -Be 'Running'
        Get-HVP5Role -Name 'VM01' | Should -BeNullOrEmpty
        $record = Read-HVP5Record
        $record.proof.cluster | Should -Be 'AZL-OLD'
        $record.proof.care | Should -Be 'proven'
        @($record.moves | ForEach-Object { "$($_.way):$($_.result)" }) | Should -Be @('test to the cluster:moved', 'test back:moved')
    }
    It 'the answers of the place go to the commands: node 2 and volume 2 are the destination and the folder of the proof' {
        Invoke-HVP5 -Answers @('1', '2', '2', 'y', 'y', 'y', 'y', 'y') | Should -Be 0
        $q = Get-HVP5Questions
        $q[4] | Should -Be 'Move VM01 to AZL-N2 now?'
        $first = (Get-HVMoveCalls -Name 'Move-VM')[0].Args
        $first.DestinationHost | Should -Be 'azl-n2.corp.example'
        $first.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume2\HVNode-PathTest\VM01'
        (Read-HVP5Record).proof.node | Should -Be 'AZL-N2'
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'one usable node and one volume: no question for them, an INFO line each, the others follow in the same order' {
        Set-HVP5OnePlace
        Invoke-HVP5 -Answers @('1', 'y', 'y', 'y', 'y', 'y') | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, $script:Live, $script:T2, $script:T3, $script:T5, $script:T6)
        (Get-HVLineMatch '^INFO The node: AZL-N1 \(azl-n1\.corp\.example\) \(the only one, so it is taken without a question\)$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO The volume: C:\\ClusterStorage\\Volume1 .* \(the only one, so it is taken without a question\)$').Count | Should -Be 1
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'a node without the switch of the test VM and with two switches: one more question, after the volume and before the live question' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @('Alpha', 'Beta')
        Invoke-HVP5 -Answers @('1', '1', '1', '2', 'y', 'y', 'y', 'y', 'y') | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume, "Which switch of AZL-N1 for the cards on 'ExtSwitch'?",
            $script:Live, $script:T2, $script:T3, $script:T5, $script:T6)
        (Get-HVLineMatch "^INFO AZL-N1 has no switch named 'ExtSwitch': a card on it needs another switch there\.$").Count | Should -Be 1
        $connect = @(Get-HVMoveCalls -Name 'Connect-VMNetworkAdapter')
        $connect.Count | Should -Be 2
        $connect[0].Args.SwitchName | Should -Be 'Beta'
        $connect[1].Args.SwitchName | Should -Be 'ExtSwitch'
        Get-HVP5Changes | Should -Be 'Move-VM=2 Connect-VMNetworkAdapter=2 Remove-ClusterGroup=1 Add-ClusterVirtualMachineRole=1'
        $script:Test.TestNics[0].SwitchName | Should -Be 'ExtSwitch'
    }
    It 'a node with one switch that is not the card''s: no question, an INFO line, the card gets that switch there' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @('Alpha')
        Invoke-HVP5 -Answers @('1', '1', '1', 'y', 'y', 'y', 'y', 'y') | Should -Be 0
        (Get-HVP5Questions).Count | Should -Be 8
        (Get-HVLineMatch '^INFO The switch on AZL-N1 for ''ExtSwitch'': Alpha \(the only one, so it is taken without a question\)$').Count | Should -Be 1
        (Get-HVMoveCalls -Name 'Connect-VMNetworkAdapter')[0].Args.SwitchName | Should -Be 'Alpha'
    }
    It 'a test VM that is off: no live question, T.1 stops the proof with the way to start it, nothing is moved' {
        $script:Test.State = 'Off'
        $before = Get-HVP5Snapshot
        Invoke-HVP5 -Answers @('1', '1', '1') | Should -Be 3
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume)
        $fail = "^FAIL VM01 is Off: the proof is of a move while the VM runs\. Start it \(Start-VM -Name 'VM01'; it needs no operating system for this\) " +
            "and choose 'Prove the path' again\.$"
        (Get-HVLineMatch $fail).Count | Should -Be 1
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $before
    }
}

Describe 'Flow T: each no' {
    BeforeEach { Initialize-HVP5; Install-HVOldProof; $script:Test = Get-HVP5Vm -Name 'VM01'; $script:Before = Get-HVP5Snapshot }

    It 'the live question: INFO that nothing was moved, exit 2, no changing command, nothing written' {
        Invoke-HVP5 -Answers @('1', '1', '1', 'n') | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume, $script:Live)
        (Get-HVLineMatch '^INFO Nothing was moved\.$').Count | Should -Be 1
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $script:Before
    }
    It 'step T.2: nothing is moved, exit 2, no changing command, and no entry of the trip is written' {
        Invoke-HVP5 -Answers @('1', '1', '1', 'y', 'n') | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume, $script:Live, $script:T2)
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $script:Before
    }
    It 'step T.3 (it only skips): the care steps are left out, the test VM goes back, the proof says the care was skipped, exit 0' {
        Invoke-HVP5 -Answers @('1', '1', '1', 'y', 'y', 'n', 'y') | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume, $script:Live, $script:T2, $script:T3, $script:T6)
        Get-HVP5Changes | Should -Be 'Move-VM=2'
        Get-HVP5Where -Name 'VM01' | Should -Be 'host'
        Get-HVP5Role -Name 'VM01' | Should -BeNullOrEmpty
        (Read-HVP5Record).proof.care | Should -Be 'skipped'
        (Get-HVConsoleMatch '^  T\.[45] +.+ +SKIP').Count | Should -Be 2
    }
    It 'step T.5: the test VM stays on the node under the cluster care, the WARN line says where the next proof starts, no proof, exit 2' {
        Invoke-HVP5 -Answers @('1', '1', '1', 'y', 'y', 'y', 'n') | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume, $script:Live, $script:T2, $script:T3, $script:T5)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Add-ClusterVirtualMachineRole=1'
        (Get-HVLineMatch "^WARN The test VM stays on AZL-N1 under the cluster's care\. The next 'Prove the path' starts at step T\.5\.$").Count |
            Should -Be 1
        Get-HVP5Where -Name 'VM01' | Should -Be 'AZL-N1'
        (Get-HVP5Role -Name 'VM01').State | Should -Be 'Online'
        (Read-HVP5Record).proof | Should -BeNullOrEmpty
        (Get-HVP5Entry 'VM01').result | Should -Be 'moved'
    }
    It 'step T.6: the test VM is still on the node without a role, the WARN line says so, no proof, exit 2' {
        Invoke-HVP5 -Answers @('1', '1', '1', 'y', 'y', 'y', 'y', 'n') | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, $script:Node, $script:Volume, $script:Live, $script:T2, $script:T3, $script:T5, $script:T6)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Remove-ClusterGroup=1 Add-ClusterVirtualMachineRole=1'
        (Get-HVLineMatch "^WARN The test VM is still on AZL-N1: choose 'Prove the path' again to bring it back\.$").Count | Should -Be 1
        Get-HVP5Where -Name 'VM01' | Should -Be 'AZL-N1'
        Get-HVP5Role -Name 'VM01' | Should -BeNullOrEmpty
        (Read-HVP5Record).proof | Should -BeNullOrEmpty
    }
    It 'every question takes only yes: a word that is no yes or no is refused (WARN) and asked again, the three refused answers are a no' {
        Invoke-HVP5 -Answers @('1', '1', '1', 'maybe', 'y', 'x', 'x', 'x') | Should -Be 2
        (Get-HVLineMatch '^WARN Answer y or n\.$').Count | Should -Be 4
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $script:Before
    }
}
