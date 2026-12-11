# Phase 5 (Move VMs), the order of the questions of flow O "from this server to the cluster" as the design fixes it: the marking, the place
# once for all marked VMs (the node, the volume, the switch for each switch name that the node lacks), the live question (once, when a
# marked VM runs), then for each VM in the order of the list the questions of O.2 and O.3; and what each no does. Every answer is scripted.
# Counted: Move-VM, Connect-VMNetworkAdapter, Add-ClusterVirtualMachineRole with their values; read back: where each VM is on both sides,
# its role, the record. APP-NEW01 (running) and APP-OFF01 (off) are on this server, in this order. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Page = 'What would you like to do?'
    $script:Node = 'Which node of the cluster?'
    $script:Volume = 'Which volume of the cluster?'
    $script:Live = 'Move running VMs although Microsoft does not support it?'
    $script:MoveNew = 'Move APP-NEW01 to AZL-N1 now?'
    $script:CareNew = "Put APP-NEW01 under the cluster's care?"
    $script:MoveOff = 'Move APP-OFF01 to AZL-N1 now?'
    $script:CareOff = "Put APP-OFF01 under the cluster's care?"
    $script:Both = @('1', '2', 'Enter')
}
AfterAll { Restore-HVEnvironment }

Describe 'Flow O: the order of the questions' {
    BeforeEach { Initialize-HVP5 -Proof 'proven'; Add-HVP5HostVms }

    It 'two VMs marked, every answer yes: page, marking, node, volume, live, then O.2 and O.3 of each VM in the order of the list' {
        Invoke-HVP5 -Answers @('3', '1', '1', 'y', 'y', 'y', 'y', 'y') -Keys $script:Both | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Node, $script:Volume, $script:Live, $script:MoveNew, $script:CareNew,
            $script:MoveOff, $script:CareOff)
        $global:HVAnswers.Count | Should -Be 0
        Get-HVP5Changes | Should -Be 'Move-VM=2 Add-ClusterVirtualMachineRole=2'
        $moves = @(Get-HVMoveCalls -Name 'Move-VM')
        $moves[0].Args.DestinationHost | Should -Be 'azl-n1.corp.example'
        $moves[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01'
        $moves[1].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-OFF01'
        $add = @(Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')
        $add[0].Args.VMId | Should -Be "$((Get-HVP5Vm 'APP-NEW01').VMId)"
        $add[0].Args.Cluster | Should -Be 'azl-old.corp.example'
        $add[1].Args.VMId | Should -Be "$((Get-HVP5Vm 'APP-OFF01').VMId)"
    }
    It 'afterwards both VMs are on the node under the cluster care in the state they had, and the record says so' {
        $null = Invoke-HVP5 -Answers @('3', '1', '1', 'y', 'y', 'y', 'y', 'y') -Keys $script:Both
        Get-HVP5Where -Name 'APP-NEW01' | Should -Be 'AZL-N1'
        Get-HVP5Where -Name 'APP-OFF01' | Should -Be 'AZL-N1'
        Get-HVP5Where -Name 'VM01' | Should -Be 'host'
        (Get-HVP5Vm 'APP-NEW01').State | Should -Be 'Running'
        (Get-HVP5Vm 'APP-OFF01').State | Should -Be 'Off'
        (Get-HVP5Role -Name 'APP-NEW01').State | Should -Be 'Online'
        (Get-HVP5Role -Name 'APP-OFF01').State | Should -Be 'Offline'
        @((Read-HVP5Record).moves | ForEach-Object { "$($_.vm):$($_.way):$($_.result)" }) |
            Should -Be @('APP-NEW01:to the cluster:role made', 'APP-OFF01:to the cluster:role made')
        (Get-HVP5Entry 'APP-NEW01').live | Should -Not -BeNullOrEmpty
        (Get-HVP5Entry 'APP-OFF01').live | Should -Be ''
    }
    It 'the answers of the place go to the commands: node 3 and volume 2 are the destination and the folder of each VM' {
        Invoke-HVP5 -Answers @('3', '3', '2', 'y', 'y', 'y', 'y', 'y') -Keys $script:Both | Should -Be 0
        (Get-HVP5Questions)[5] | Should -Be 'Move APP-NEW01 to AZL-N3 now?'
        $moves = @(Get-HVMoveCalls -Name 'Move-VM')
        $moves[0].Args.DestinationHost | Should -Be 'azl-n3.corp.example'
        $moves[1].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume2\APP-OFF01'
        Get-HVP5Where -Name 'APP-OFF01' | Should -Be 'AZL-N3'
    }
    It 'one usable node and one volume: no question for them, the INFO lines say so' {
        Set-HVP5OnePlace
        Invoke-HVP5 -Answers @('3', 'y', 'y', 'y', 'y', 'y') -Keys $script:Both | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, $script:MoveNew, $script:CareNew, $script:MoveOff, $script:CareOff)
        (Get-HVLineMatch '^INFO The node: AZL-N1 .*\(the only one, so it is taken without a question\)$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO The volume: C:\\ClusterStorage\\Volume1 .*\(the only one, so it is taken without a question\)$').Count | Should -Be 1
    }
    It 'a node without the switch of the cards: the switch is asked once for both VMs, after the volume and before the live question' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @('Alpha', 'Beta')
        Invoke-HVP5 -Answers @('3', '1', '1', '2', 'y', 'y', 'y', 'y', 'y') -Keys $script:Both | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Node, $script:Volume, "Which switch of AZL-N1 for the cards on 'ExtSwitch'?",
            $script:Live, $script:MoveNew, $script:CareNew, $script:MoveOff, $script:CareOff)
        $connect = @(Get-HVMoveCalls -Name 'Connect-VMNetworkAdapter')
        $connect.Count | Should -Be 2
        @($connect | ForEach-Object { $_.Args.SwitchName }) | Should -Be @('Beta', 'Beta')
        Get-HVP5Changes | Should -Be 'Move-VM=2 Connect-VMNetworkAdapter=2 Add-ClusterVirtualMachineRole=2'
    }
    It 'only a VM that is off is marked: no live question' {
        Invoke-HVP5 -Answers @('3', '1', '1', 'y', 'y') -Keys @('2', 'Enter') | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Node, $script:Volume, $script:MoveOff, $script:CareOff)
        (Get-HVP5Entry 'APP-OFF01').live | Should -Be ''
    }
    It 'the place is asked after the marking: a marking that is cancelled asks for no node, exit 2, nothing is changed' {
        $before = Get-HVP5Snapshot
        Invoke-HVP5 -Answers @('3') -Keys @('Esc') | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK')
        (Get-HVLineMatch '^INFO No VM was marked\. Nothing was moved\.$').Count | Should -Be 1
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $before
    }
    It 'no usable answer for the node: INFO that nothing was moved, exit 2, nothing is changed' {
        $before = Get-HVP5Snapshot
        Invoke-HVP5 -Answers @('3', 'x', 'x', 'x') -Keys $script:Both | Should -Be 2
        (Get-HVLineMatch '^INFO No choice was made\. Nothing was moved\.$').Count | Should -Be 1
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $before
    }
}

Describe 'Flow O: each no' {
    BeforeEach { Initialize-HVP5 -Proof 'proven'; Add-HVP5HostVms; $script:Before = Get-HVP5Snapshot }

    It 'the live question: the running VM stays and says so, the VM that is off is moved and put under the cluster care, exit 2' {
        Invoke-HVP5 -Answers @('3', '1', '1', 'n', 'y', 'y') -Keys $script:Both | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Node, $script:Volume, $script:Live, $script:MoveOff, $script:CareOff)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Add-ClusterVirtualMachineRole=1'
        Get-HVP5Where -Name 'APP-NEW01' | Should -Be 'host'
        Get-HVP5Where -Name 'APP-OFF01' | Should -Be 'AZL-N1'
        (Get-HVConsoleMatch '^  INFO  APP-NEW01 \(now on [^)]*\): not moved: live moves declined').Count | Should -Be 1
        @((Read-HVP5Record).moves | ForEach-Object { $_.vm }) | Should -Be @('APP-OFF01')
    }
    It 'step O.2 for the first VM: it stays on this server, the list goes on with the second, exit 2' {
        Invoke-HVP5 -Answers @('3', '1', '1', 'y', 'n', 'y', 'y') -Keys $script:Both | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Node, $script:Volume, $script:Live, $script:MoveNew, $script:MoveOff, $script:CareOff)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Add-ClusterVirtualMachineRole=1'
        Get-HVP5Where -Name 'APP-NEW01' | Should -Be 'host'
        Get-HVP5Where -Name 'APP-OFF01' | Should -Be 'AZL-N1'
        (Get-HVP5Entry 'APP-NEW01') | Should -BeNullOrEmpty
        (Get-HVConsoleMatch '^  INFO  APP-NEW01 \(now on [^)]*\): stopped by you').Count | Should -Be 1
    }
    It 'step O.2 for every VM: nothing is moved, exit 2, nothing is written' {
        Invoke-HVP5 -Answers @('3', '1', '1', 'y', 'n', 'n') -Keys $script:Both | Should -Be 2
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $script:Before
    }
    It 'step O.3 for the first VM: it is on the node without the cluster care and said so, the list ends, exit 1' {
        Invoke-HVP5 -Answers @('3', '1', '1', 'y', 'y', 'n') -Keys $script:Both | Should -Be 1
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Node, $script:Volume, $script:Live, $script:MoveNew, $script:CareNew)
        Get-HVP5Changes | Should -Be 'Move-VM=1'
        $warn = "^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care \(step O\.3 was declined\): the cluster does not restart it when its node " +
            'fails, and an update run does not take it along$'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        Get-HVP5Where -Name 'APP-NEW01' | Should -Be 'AZL-N1'
        Get-HVP5Role -Name 'APP-NEW01' | Should -BeNullOrEmpty
        Get-HVP5Where -Name 'APP-OFF01' | Should -Be 'host'
        (Get-HVP5Entry 'APP-NEW01').result | Should -Be "moved, without the cluster's care: step O.3 was declined"
        (Get-HVConsoleMatch "^  INFO  APP-NEW01 \(now on [^)]*\): .*left on AZL-N1 without the cluster's care").Count | Should -Be 1
        (Get-HVConsoleMatch "^  INFO  APP-OFF01 \(now on [^)]*\): not started: APP-NEW01 was left without the cluster's care").Count | Should -Be 1
        (Get-HVP5Entry 'APP-OFF01') | Should -BeNullOrEmpty
    }
}
