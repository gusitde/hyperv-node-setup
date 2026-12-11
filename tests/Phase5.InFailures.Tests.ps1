BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# Phase 5, flow I: when a step says no or fails. A no at I.2 and at I.4, a move that fails after the role was removed (the WARN line and the
# offer R.1, answered yes and no), a role removal that stops the VM, a second compare that refuses, the cluster that moves the VM, a
# record that cannot be saved, a node that is not fit in the Ready of a step, a twin, a lost MAC address or ping, a repair of the report that
# changes the running VM. Questions of one VM in order: the live question, I.2, I.4, then R.1 when its role is gone and it did not move.

Describe 'Phase 5 flow I: a no' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $script:X = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.111' }
    }

    It 'a no at I.2 leaves everything as it was: stopped by you, exit 2, no command, no entry' {
        Invoke-HVIn -Answers @('y', 'n') | Should -Be 2
        Assert-HVInNoChange
        Assert-HVInStays -Name 'X'
        (Get-HVInEnd 'X').Result | Should -Be 'stopped by you'
        $global:HVAnswers.Count | Should -Be 0
    }

    It 'a no at I.4 after a yes at I.2: the WARN line, the offer R.1 with the old role name, and a yes makes the role again' {
        Invoke-HVIn -Answers @('y', 'y', 'n', 'y') | Should -Be 2
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        $a = (Get-HVInCalls 'Add-ClusterVirtualMachineRole')[0].Args
        $a.Cluster | Should -Be 'azl-old.corp.example'
        $a.VMId | Should -Be "$($script:X.VMId)"
        $a.Name | Should -Be 'X'
        $warn = "X is on AZL-N1 WITHOUT the cluster's care: the cluster does not restart it when its node fails, and an update run does not take it along"
        (Get-HVInLines 'WARN' $warn).Count | Should -Be 1
        Test-HVInOrder @('Move X now?', 'WITHOUT the cluster''s care', "Put X back under the cluster's care?") | Should -BeTrue
        Assert-HVInStays -Name 'X' -Entries 1
        @(Get-HVInEntries 'X')[0].result | Should -Be 'role made again'
        (Get-HVInEnd 'X').Result | Should -Be 'stopped by you; its role was made again'
    }

    It 'R.1 says what it does, names only the values that a new role does not get, and shows the command' {
        Invoke-HVIn -Answers @('y', 'y', 'n', 'y') | Should -Be 2
        Get-HVInAt "puts X under the care of the cluster AZL-OLD again: the cluster makes a role for it, named 'X' as before." | Should -BeGreaterThan 0
        $left = 'The wizard does not set again: failover threshold and period 1 in 6 hours. '
        $left += 'The cluster''s administrator sets them in Failover Cluster Manager.'
        Get-HVInAt $left | Should -BeGreaterThan 0 -Because 'of three nodes a new role gets 2 in 6 hours; Medium, no owners and Prevent are not named'
        Get-HVInAt 'its move did not happen, and a VM on a node that the cluster does not care for stops with its node.' | Should -BeGreaterThan 0
        Get-HVInAt "Command: Add-ClusterVirtualMachineRole -Cluster 'azl-old.corp.example' -VMId '$($script:X.VMId)' -Name 'X'" | Should -BeGreaterThan 0
        (Get-HVInLines 'OK' "the cluster cares for X now: its role 'X' is Online, the VM is Running").Count | Should -Be 1
    }

    It 'a no at I.4 and a no to R.1: the VM is left on the node without the cluster''s care, the table says so, exit 1, the record keeps it open' {
        Invoke-HVIn -Answers @('y', 'y', 'n', 'n') | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1 }
        Get-HVInWhere 'X' | Should -Be 'azl-n1'
        Get-HVInRole 'X' | Should -BeNullOrEmpty
        (Get-HVInEnd 'X').Result | Should -Be "stopped by you; left on AZL-N1 without the cluster's care"
        $e = @(Get-HVInEntries 'X')[0]
        $e.result | Should -Be 'role removed'
        $e.note | Should -Be 'R.1 was not done: declined'
    }
}

Describe 'Phase 5 flow I: a move that fails after the role was removed' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $script:X = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.112' }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.113' }
        $global:HVWorld.MoveFails = @{ X = 'network dropped' }
    }

    It 'R.1 yes: the role is made again by the cluster, the row says both, exit 3' {
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVInLines 'FAIL' 'Step I.4 Move failed: network dropped').Count | Should -Be 1
        Assert-HVInStays -Name 'X' -Entries 1
        @(Get-HVInEntries 'X')[0].result | Should -Be 'role made again'
        (Get-HVInEnd 'X').Result | Should -Be 'failed at I.4: network dropped; its role was made again'
    }

    It 'R.1 no: left on the node without the cluster''s care, and the next VM is not started: no command for it' {
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'n') | Should -Be 3
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        (Get-HVInEnd 'X').Result | Should -Be "failed at I.4: network dropped; left on AZL-N1 without the cluster's care"
        (Get-HVInEnd 'Y').Result | Should -Be 'not started: X failed first'
        Assert-HVInStays -Name 'Y'
        Get-HVInRole 'X' | Should -BeNullOrEmpty
        @(Get-HVInEntries 'X')[0].result | Should -Be 'role removed'
    }

    It 'R.1 fails: the FAIL line, the VM is left without the cluster''s care, exit 3' {
        $global:HVWorld.ClusterAddFails = 'denied'
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        (Get-HVInLines 'FAIL' "Step R.1 Put X back under the cluster's care failed: denied").Count | Should -Be 1
        (Get-HVInEnd 'X').Result | Should -Be "failed at I.4: network dropped; left on AZL-N1 without the cluster's care"
        (Get-HVInEnd 'Y').Result | Should -Be 'not started: X failed first'
        @(Get-HVInEntries 'X')[0].note | Should -Be 'R.1 was not done: denied'
    }

    It 'a VM left without the cluster''s care by a no ends the list: the next one is not started because it was left' {
        $global:HVWorld.MoveFails = @{}
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'n', 'n') | Should -Be 1
        (Get-HVInEnd 'X').Result | Should -Be "stopped by you; left on AZL-N1 without the cluster's care"
        (Get-HVInEnd 'Y').Result | Should -Be "not started: X was left without the cluster's care"
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1 }
    }
}

Describe 'Phase 5 flow I: what the cluster and Hyper-V do while the VM goes' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $script:X = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.114' }
    }

    It 'a role removal that stops the VM: the check says so, R.1 makes a role for the VM that is off, and nothing is moved' {
        $global:HVWorld.RoleRemovalStops = $true
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        $text = 'X is Off now: the cluster stopped it when its role was removed'
        (Get-HVInLines 'FAIL' "Step I.2 Out of the cluster's care failed: the step ran, but its result is not there: $text").Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVInStays -Name 'X' -State 'Off' -Entries 1
        (Get-HVInLines 'OK' "the cluster cares for X now: its role 'X' is Offline, the VM is Off").Count | Should -Be 1
        @(Get-HVInEntries 'X')[0].result | Should -Be 'role made again'
    }

    It 'a second compare that refuses after the role is gone: I.3 fails, nothing moves, R.1 is offered, exit 3' {
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(24004); error = '' }
        $global:HVWorld.MoveIncompat = @{ X = @(@{ Message = 'Cannot do it.'; MessageId = 24004 }) }
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        $text = 'Step I.3 Check again failed: Hyper-V refuses the move now that the role is gone: Hyper-V says: Cannot do it (message 24004)'
        (Get-HVInLines 'FAIL' $text).Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVInStays -Name 'X' -Entries 1
    }

    It 'IsClustered that lags: I.3 waits (Start-Sleep is counted) and then the VM moves' {
        $global:HVWorld.UnclusterPolls = 6
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -eq 'Start-Sleep:5' }).Count | Should -BeGreaterThan 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X'
    }

    It 'IsClustered that never clears: I.3 fails after 120 seconds (24 waits of 5), nothing moves, R.1 is offered' {
        $global:HVWorld.UnclusterPolls = 999999
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        @($global:HVCalls | Where-Object { $_ -eq 'Start-Sleep:5' }).Count | Should -Be 24
        @(Get-HVLineMatch '^FAIL Step I\.3 Check again failed: Hyper-V on \S+ still shows X as clustered after 120 seconds').Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVInStays -Name 'X' -Entries 1
    }

    It 'the cluster moves the VM between the check and the removal: I.2 fails before the removal, nothing is changed' {
        $global:HVWorld.ClusterMovesVm = @{ X = 'azl-n2' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        Assert-HVInNoChange
        $text = 'Step I.2 Out of the cluster''s care failed: the cluster moved X to AZL-N2 (or is moving it): nothing was changed; choose it again'
        (Get-HVInLines 'FAIL' $text).Count | Should -Be 1
        Assert-HVInStays -Name 'X' -On 'azl-n2' -Entries 1
        @(Get-HVInEntries 'X')[0].result | Should -Be 'not moved: the cluster moved X to AZL-N2 (or is moving it)'
    }

    It 'the cluster moves the VM as its role is removed: the check names the other node and R.1 runs there' {
        $global:HVInHook.RemoveMovesTo = 'azl-n2.corp.example'
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        $text = 'the cluster moved it to AZL-N2 before its role was removed; it runs there without the cluster''s care'
        (Get-HVInLines 'FAIL' $text).Count | Should -BeGreaterThan 0
        (Get-HVInLines 'WARN' "X is on AZL-N2 WITHOUT the cluster's care").Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVInStays -Name 'X' -On 'azl-n2' -Entries 1
        (Get-HVInEnd 'X').'Now on' | Should -Be 'AZL-N2'
    }

    It 'a record that cannot be saved before I.2: the step fails and nothing is changed' {
        Set-HVMoveRecordBlock -Part 'write'
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        Assert-HVInNoChange
        (Get-HVInLines 'FAIL' 'the facts of its cluster role could not be saved in').Count | Should -Be 1
        (Get-HVInLines 'FAIL' ': nothing is changed').Count | Should -Be 1
        Assert-HVInStays -Name 'X'
    }

    It 'a role that cannot be removed: I.2 fails with the line of the error, the role is still there, no R.1' {
        $global:HVWorld.ClusterRemoveFails = 'access denied'
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1 }
        (Get-HVInLines 'FAIL' 'Step I.2 Out of the cluster''s care failed: access denied').Count | Should -Be 1
        Assert-HVInStays -Name 'X' -Entries 1
        @(Get-HVInEntries 'X')[0].result | Should -Be 'not moved: failed at I.2: access denied'
    }

    It 'a node that is not fit in the Ready of I.2: the step is left out with the reason, no command, exit 1' {
        $global:HVInHook.NodeFlip = @{ Node = 'azl-n1'; After = 1; State = 'Paused'; Drain = 'NotInitiated' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInNoChange
        (Get-HVInEnd 'X').Result | Should -Be 'not moved: AZL-N1 is Paused now'
        Assert-HVInStays -Name 'X'
    }

    It 'a node that is not fit in the Ready of I.4 after the role was removed: the move is left out and the VM is left without care' {
        $global:HVInHook.NodeFlip = @{ Node = 'azl-n1'; After = 3; State = 'Paused'; Drain = 'NotInitiated' }
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1 }
        (Get-HVInEnd 'X').Result | Should -BeLike "not moved: AZL-N1 is Paused now; left on AZL-N1 without the cluster's care"
        (Get-HVInLines 'WARN' "X is on AZL-N1 WITHOUT the cluster's care").Count | Should -Be 1
        Get-HVInRole 'X' | Should -BeNullOrEmpty
    }
}

Describe 'Phase 5 flow I: what the verify step finds after the move' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $script:X = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.115' }
    }

    It 'a twin after the move: the step that reads the result fails and names both servers, the list ends, the entry stays open' {
        $global:HVWorld.MoveLeavesTwin = @('X')
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        (Get-HVInLines 'FAIL' 'X is registered on this server and on AZL-N1: a twin. Two copies of one VM must never run').Count | Should -Be 1
        (Get-HVInLines 'WARN' 'X is on this server and on AZL-N1. Look for it before anything else is done with it.').Count | Should -Be 1
        (Get-HVInWhere 'X') | Should -Be 'host azl-n1'
        @(Get-HVInEntries 'X')[0].result | Should -Be 'role removed'
        (Get-HVInEnd 'X').'Now on' | Should -Be '?'
    }

    It 'a usable node that cannot be asked after the move fails the step that reads the result' {
        $null = Add-HVInVm -Name 'Z' -Node 'azl-n2'
        $global:HVInHook.NodesFailAfterMove = @('azl-n2.corp.example')
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        (Get-HVInLines 'FAIL' 'AZL-N2 could not be asked where X is now').Count | Should -Be 1
        (Get-HVInLines 'WARN' 'not asked: AZL-N2').Count | Should -Be 1
    }

    It 'a card with another MAC address after the move fails the verify step and says both' {
        $global:HVInHook.MacAfterMove = @('X')
        $was = $script:X.TestNics[0].MacAddress
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        (Get-HVInLines 'FAIL' 'Step I.5 Verify failed: the MAC addresses of X are 00155DFFFFF1 now; they were').Count | Should -Be 1
        (Get-HVInLines 'FAIL' "they were $was before the move").Count | Should -Be 1
    }

    It 'a VM that answered a ping before and does not now: I.5 fails with the VLAN sentence, the list ends, the record says no answer' {
        $null = Add-HVInVm -Name 'Y'
        $global:HVWorld.GuestLostAfterMove = @('X')
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y', 'y') | Should -Be 3
        $text = 'Step I.5 Verify failed: X answered a ping at 10.20.30.115 before the move and does not now. Most likely the switch ports of this server '
        $text += 'do not carry its VLAN (untagged): the physical switch must allow it tagged. '
        $text += 'To move it back: choose ''Move VMs from this server to the cluster'' and mark it.'
        (Get-HVInLines 'FAIL' $text).Count | Should -Be 1
        Assert-HVInArrived -Name 'X'
        @(Get-HVInEntries 'X')[0].net | Should -Be 'no answer after the move'
        (Get-HVInEnd 'X').'Now on' | Should -Be 'this server'
        (Get-HVInEnd 'Y').Result | Should -Be 'not started: X failed first'
    }

    It 'a repair of the report that changes the running VM: the card is put back, nothing moves, repairUnsafe is written, R.1 is offered' {
        $null = Add-HVInVm -Name 'W' -Vm @{ Cards = @(New-HVMoveCard -Switch 'ClusterSwitch' -Ips @('10.20.30.116')) }
        $global:HVWorld.RepairTouchesSource = $true
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Connect-VMNetworkAdapter' = 2; 'Add-ClusterVirtualMachineRole' = 1 }
        $calls = Get-HVInCalls 'Connect-VMNetworkAdapter'
        $calls[0].Args.SwitchName | Should -Be 'ExtSwitch'
        $calls[1].Args.SwitchName | Should -Be 'ClusterSwitch'
        (Get-HVInVm 'W').TestNics[0].SwitchName | Should -Be 'ClusterSwitch'
        (Get-HVInLines 'FAIL' 'repairing Hyper-V''s report changed the running VM (card Network Adapter); it was put back at once. Nothing was moved.').Count |
            Should -Be 1
        $record = Get-HVInRecord
        $record.repairUnsafe.cluster | Should -Be 'AZL-OLD'
        $record.repairUnsafe.node | Should -Be 'AZL-N1'
        Assert-HVInStays -Name 'W' -Entries 1
    }
}
