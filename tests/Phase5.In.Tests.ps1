BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# Phase 5, flow I (from the cluster to this server): the plain runs. A clustered VM that runs, a VM that is off, a VM without a role.
# What each run shows and asks, which changing commands ran with which values, where the VM is afterwards, and the record read back.

Describe 'Phase 5 flow I: a running VM with a cluster role' {
    BeforeAll {
        $null = Initialize-HVIn
        Clear-HVInVms
        $role = @{ Priority = 3000; Preferred = @('AZL-N2'); AntiAffinity = @('ClassA'); Threshold = 2; Period = 8; Failback = 'Allow' }
        $script:Vm = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.51'; Vlan = 0 } -Role $role
        $script:Id = "$($script:Vm.VMId)"
        $script:Code = Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y')
    }

    It 'ends with 0 and takes every answer: the live question, I.2 and I.4' {
        $script:Code | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
    }

    It 'asks in the order of the design: the choice, the live question, take out of care, move' {
        Test-HVInOrder @('What would you like to do?', 'Move running VMs although Microsoft does not support it?',
            "Take X out of the cluster's care?", 'Move X now?') | Should -BeTrue
        @($global:HVPrompts | Where-Object { $_ -like '*[y/N]*' }).Count | Should -Be 3
    }

    It 'runs the five steps, each as a step of its own with its own title' {
        Get-HVInAt 'Move X to this server' | Should -BeGreaterThan 0
        foreach ($id in 'I.1', 'I.2', 'I.3', 'I.4', 'I.5') { @(Get-HVConsoleMatch "^  $([regex]::Escape($id)) ").Count | Should -Be 1 }
        Get-HVInAt 'totals: 5 done, 0 failed, 0 not done' | Should -BeGreaterThan 0
    }

    It 'changes the cluster once and moves once, and nothing else' {
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }

    It 'removes the role by the id with the exact command' {
        $a = (Get-HVInCalls 'Remove-ClusterGroup')[0].Args
        $a.Cluster | Should -Be 'azl-old.corp.example'
        $a.VMId | Should -Be $script:Id
        $a.RemoveResources | Should -BeTrue
        $a.Force | Should -BeTrue
        Get-HVInAt "Command: Remove-ClusterGroup -Cluster 'azl-old.corp.example' -VMId '$($script:Id)' -RemoveResources -Force" | Should -BeGreaterThan 0
    }

    It 'moves with the report of Hyper-V into the folder here, with the storage' {
        $a = (Get-HVInCalls 'Move-VM')[0].Args
        $a.FromReport | Should -BeTrue
        $a.IncludeStorage | Should -BeTrue
        $a.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $a.DestinationStoragePath | Should -Be 'V:\Hyper-V\X'
        $a.Id | Should -Be $script:Id
    }

    It 'asks Hyper-V three times (I.1, the second compare at I.3, I.4) and the role goes before the second one' {
        $compare = @(Get-HVInCallAt 'Compare-VM')
        $compare.Count | Should -Be 3
        (Get-HVInCallAt 'Remove-ClusterGroup')[0] | Should -BeGreaterThan $compare[0]
        (Get-HVInCallAt 'Remove-ClusterGroup')[0] | Should -BeLessThan $compare[1]
        (Get-HVInCallAt 'Move-VM')[0] | Should -BeGreaterThan $compare[2]
    }

    It 'reads the role again before it is removed: the owner is looked at a second time' {
        $reads = @(Get-HVInCallAt 'Get-ClusterResource')
        $reads.Count | Should -BeGreaterThan 1
        @($reads | Where-Object { $_ -lt (Get-HVInCallAt 'Remove-ClusterGroup')[0] }).Count | Should -BeGreaterThan 1
    }

    It 'notes the role in the record BEFORE it is removed, and says so again when the role is gone' {
        $global:HVInSeen['Remove-ClusterGroup'] | Should -Contain 'X|to this server|removing role'
        $global:HVInSeen['Move-VM'] | Should -Contain 'X|to this server|role removed'
    }

    It 'leaves the VM here alone, running, without a role, on its switch, and the node without it' {
        Assert-HVInArrived -Name 'X'
        @(Get-HVMoveList -Where 'azl-n1.corp.example' | Where-Object { $_.Name -eq 'X' }).Count | Should -Be 0
        $script:Vm.TestNics[0].SwitchName | Should -Be 'ExtSwitch'
        $script:Vm.MoveCount | Should -Be 1
    }

    It 'writes the facts of the move and of the role into the record, and the proof is still there' {
        $record = Get-HVInRecord
        $record.proof.cluster | Should -Be 'AZL-OLD'
        $e = @(Get-HVInEntries 'X')
        $e.Count | Should -Be 1
        $e[0].way | Should -Be 'to this server'
        $e[0].result | Should -Be 'moved'
        $e[0].id | Should -Be $script:Id
        $e[0].from | Should -Be 'AZL-N1'
        $e[0].to | Should -Be 'HV-NODE-01'
        $e[0].folder | Should -Be 'V:\Hyper-V\X'
        $e[0].fromFolder | Should -Be 'C:\ClusterStorage\Volume1\X'
        $e[0].state | Should -Be 'Running'
        $e[0].startAction | Should -Be 'StartIfRunning'
        $e[0].live | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d'
        $e[0].net | Should -Be 'answered'
    }

    It 'keeps in the entry everything that the role carried, and the card with its MAC' {
        $e = @(Get-HVInEntries 'X')[0]
        $e.group.name | Should -Be 'X'
        $e.group.priority | Should -Be 3000
        @($e.group.preferred) | Should -Be @('AZL-N2')
        @($e.group.antiAffinity) | Should -Be @('ClassA')
        $e.group.failoverThreshold | Should -Be '2'
        $e.group.failoverPeriod | Should -Be '8'
        $e.group.autoFailback | Should -Be 'Allow'
        @($e.cards).Count | Should -Be 1
        $e.cards[0].mac | Should -Be $script:Vm.TestNics[0].MacAddress
        $e.cards[0].was | Should -Be 'ExtSwitch'
        $e.cards[0].now | Should -Be 'ExtSwitch'
        $e.cards[0].dynamic | Should -BeFalse
    }

    It 'says in I.2 what the role carries, that the VM keeps running (care proven), and that the cluster no longer cares' {
        Get-HVInAt "its cluster role 'X' is removed, and with it what the role carries: its priority (High (3000)), its preferred owners (AZL-N2)" |
            Should -BeGreaterThan 0
        Get-HVInAt 'its anti-affinity classes (ClassA), its failover threshold and period (2 in 8 hours) and its failback setting (Allow).' |
            Should -BeGreaterThan 0
        Get-HVInAt 'The VM itself is not changed and keeps running on AZL-N1.' | Should -BeGreaterThan 0
        Get-HVInAt 'an update run of the cluster does not take it along: when its node restarts for updates, the VM stops with it.' |
            Should -BeGreaterThan 0
        Get-HVInAt 'It was not tried with the test VM' | Should -Be -1
    }

    It 'shows the plan at I.1 and says that nothing stops the move' {
        (Get-HVInLines 'INFO' 'X moves from AZL-N1 to this server, into the folder V:\Hyper-V\X').Count | Should -Be 1
        (Get-HVInLines 'INFO' 'it is running, and it keeps running during the move').Count | Should -Be 1
        (Get-HVInLines 'INFO' "its cluster role 'X' (on AZL-N1, priority High (3000), preferred owners: AZL-N2").Count | Should -Be 1
        (Get-HVInLines 'INFO' 'is given up before the move').Count | Should -Be 1
        (Get-HVInLines 'INFO' 'X answers a ping at 10.20.30.51 now').Count | Should -Be 1
        (Get-HVInLines 'OK' 'checked: nothing stops the move').Count | Should -Be 1
    }

    It 'explains the move at I.4 with the cards, what Hyper-V does with the files, and the command' {
        Get-HVInAt "moves X with its disks (40 GB) from AZL-N1 to this server, into V:\Hyper-V\X." | Should -BeGreaterThan 0
        Get-HVInAt "card 'Network Adapter': on the switch 'ExtSwitch' here" | Should -BeGreaterThan 0
        $files = "Hyper-V removes the VM's own files on the cluster volume when the move is done; "
        Get-HVInAt ($files + "a parent disk that is not the VM's own is copied and stays there.") | Should -BeGreaterThan 0
        Get-HVInAt 'Move-VM -CompatibilityReport $r' | Should -BeGreaterThan 0
    }

    It 'reads the result back at I.5: the VM is here, on no other server, with its MAC and its answer to a ping' {
        (Get-HVInLines 'OK' 'checked: X is on this server and on no other server that was asked').Count | Should -Be 1
        (Get-HVInLines 'OK' 'it answers a ping at 10.20.30.51').Count | Should -Be 1
        (Get-HVInLines 'INFO' 'the folder C:\ClusterStorage\Volume1\X on AZL-N1 is gone').Count | Should -Be 1
        (Get-HVInLines 'WARN' 'did not answer a ping').Count | Should -Be 0
    }

    It 'ends with a table of the run: moved, now on this server' {
        $row = Get-HVInEnd 'X'
        $row.Result | Should -Be 'moved'
        $row.'Now on' | Should -Be 'this server'
    }
}

Describe 'Phase 5 flow I: a VM that is off' {
    BeforeAll {
        $null = Initialize-HVIn
        Clear-HVInVms
        $script:Vm = Add-HVInVm -Name 'X' -Vm @{ State = 'Off' }
        $script:Code = Invoke-HVIn -Marks @('1') -Answers @('y', 'y')
    }

    It 'asks no live question, only I.2 and I.4, and ends with 0' {
        $script:Code | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
        Get-HVInAt 'Move running VMs although Microsoft does not support it?' | Should -Be -1
    }

    It 'takes the role out of the care of the cluster and moves the VM as it is, still off' {
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X' -State 'Off'
    }

    It 'says that it is off and is moved as it is, and it asks no live yes of its record' {
        (Get-HVInLines 'INFO' 'it is off, and it is moved as it is').Count | Should -Be 1
        Get-HVInAt 'It is off and is moved as it is.' | Should -BeGreaterThan 0
        Get-HVInAt 'The VM itself is not changed' | Should -BeGreaterThan 0
        @(Get-HVInEntries 'X')[0].live | Should -Be ''
        @(Get-HVInEntries 'X')[0].state | Should -Be 'Off'
    }

    It 'does not check a ping for a VM that is off: it says that its network was not checked' {
        (Get-HVInLines 'WARN' 'X did not answer a ping before the move: its network was not checked').Count | Should -Be 1
        @(Get-HVInEntries 'X')[0].net | Should -Be 'not checked'
        (Get-HVInEnd 'X').Result | Should -Be 'moved'
    }
}

Describe 'Phase 5 flow I: a VM without a cluster role' {
    BeforeAll {
        $null = Initialize-HVIn
        Clear-HVInVms
        $script:Vm = Add-HVInVm -Name 'X' -NoRole -Vm @{ Ip = '10.20.30.52' }
        $script:Code = Invoke-HVIn -Marks @('1') -Answers @('y', 'y')
    }

    It 'leaves out I.2 and I.3 and asks only the live question and I.4' {
        $script:Code | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
        Get-HVInAt "Take X out of the cluster's care?" | Should -Be -1
        Get-HVInAt 'Move X now?' | Should -BeGreaterThan 0
        @(Get-HVConsoleMatch '^  I\.[23] +').Count | Should -Be 0 -Because 'a step that does not apply is not in the results table (S-WORDS-2)'
        @(Get-HVConsoleMatch 'totals: 3 done, 0 failed, 0 not done').Count | Should -Be 1
        Get-HVInAt 'STEP 1/3  I.1  Check' | Should -BeGreaterThan 0
    }

    It 'changes only by the move: no role is removed or made' {
        Assert-HVInCalls @{ 'Move-VM' = 1 }
        Get-HVInCallAt 'Compare-VM' | Should -HaveCount 2
        Assert-HVInArrived -Name 'X'
    }

    It 'writes its entry once, after the move, without role facts' {
        $e = @(Get-HVInEntries 'X')
        $e.Count | Should -Be 1
        $e[0].result | Should -Be 'moved'
        $e[0].group | Should -BeNullOrEmpty
        $e[0].net | Should -Be 'answered'
        $global:HVInSeen['Move-VM'] | Should -Not -Contain 'X|to this server|moved'
        @($global:HVInSeen['Move-VM'] | Where-Object { $_ -like 'X|*' }).Count | Should -Be 0
    }
}

Describe 'Phase 5 flow I: each card on its switch here' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'a card on a switch that this server has stays on it: no card command runs' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = @(New-HVMoveCard -Switch 'ExtSwitch' -Ips @('10.20.30.61')) }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        (Get-HVInVm 'X').TestNics[0].SwitchName | Should -Be 'ExtSwitch'
        (Get-HVInLines 'INFO' "on the switch 'ExtSwitch' now; it goes on the switch of that name on this server").Count | Should -Be 1
    }

    It 'a card on a switch that this server lacks is connected to the switch of the settings, and the record says both' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = @(New-HVMoveCard -Switch 'ClusterSwitch' -Ips @('10.20.30.62')) }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1; 'Connect-VMNetworkAdapter' = 1 }
        $c = (Get-HVInCalls 'Connect-VMNetworkAdapter')[0].Args
        $c.SwitchName | Should -Be 'ExtSwitch'
        $c.Was | Should -Be 'ClusterSwitch'
        (Get-HVInVm 'X').TestNics[0].SwitchName | Should -Be 'ExtSwitch'
        (Get-HVInLines 'INFO' "this server has no switch of that name: it is connected to 'ExtSwitch' there").Count | Should -Be 1
        Get-HVInAt "-SwitchName 'ExtSwitch'" | Should -BeGreaterThan 0
        $card = @(Get-HVInEntries 'X')[0].cards[0]
        $card.was | Should -Be 'ClusterSwitch'
        $card.now | Should -Be 'ExtSwitch'
    }

    It 'two cards on two switches: the one that fits stays, the other is connected, and each is said on its own line' {
        $cards = @((New-HVMoveCard -Name 'Nic A' -Switch 'ExtSwitch' -Ips @('10.20.30.63')), (New-HVMoveCard -Name 'Nic B' -Switch 'StorageSw'))
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = $cards }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1; 'Connect-VMNetworkAdapter' = 1 }
        (Get-HVInCalls 'Connect-VMNetworkAdapter')[0].Args.Adapter | Should -Be 'Nic B'
        (Get-HVInVm 'X').TestNics.SwitchName | Should -Be @('ExtSwitch', 'ExtSwitch')
        Get-HVInAt "card 'Nic A': on the switch 'ExtSwitch' here" | Should -BeGreaterThan 0
        Get-HVInAt "card 'Nic B': on the switch 'ExtSwitch' here" | Should -BeGreaterThan 0
    }

    It 'a card on the switch of Azure verification stays unconnected: it is disconnected in the report, with a WARN line' {
        $imds = New-HVMoveCard -Name 'IMDS' -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        $cards = @((New-HVMoveCard -Name 'Nic A' -Switch 'ExtSwitch' -Ips @('10.20.30.64')), $imds)
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = $cards }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1; 'Disconnect-VMNetworkAdapter' = 1 }
        (Get-HVInCalls 'Disconnect-VMNetworkAdapter')[0].Args.Adapter | Should -Be 'IMDS'
        (Get-HVInLines 'WARN' 'X loses Azure verification for VMs on this server').Count | Should -Be 1
        Get-HVInAt "card 'IMDS': stays unconnected: Azure verification for VMs works only on Azure Local" | Should -BeGreaterThan 0
        (Get-HVInVm 'X').TestNics[1].SwitchName | Should -Be ''
        (Get-HVInVm 'X').TestNics[0].SwitchName | Should -Be 'ExtSwitch'
        @(Get-HVInEntries 'X')[0].cards[1].now | Should -Be ''
    }
}
