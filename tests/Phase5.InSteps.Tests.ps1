BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# Phase 5, flow I: the single steps. How the steps are marked and worded, what I.3 says, what the record does when it cannot be written after the
# role was removed, a move that ends in another state or does not move at all, a role that changes state while the wizard looks at it, a node that is
# not fit in the Ready of R.1, and that phase 5 opens no remote session. Each test is one VM X with a cluster role, running, on AZL-N1.

Describe 'Phase 5 flow I: the steps and their words' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'marks the step that changes the cluster and the step that moves, and counts five steps' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.141' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Get-HVInAt "STEP 2/5  I.2  Out of the cluster's care  [CHANGES THE CLUSTER]" | Should -BeGreaterThan 0
        Get-HVInAt 'STEP 3/5  I.3  Check again' | Should -BeGreaterThan 0
        Get-HVInAt 'STEP 4/5  I.4  Move  [MOVES A VM]' | Should -BeGreaterThan 0
        Get-HVInAt 'STEP 5/5  I.5  Verify' | Should -BeGreaterThan 0
    }

    It 'says at I.3 that it waits and asks Hyper-V again, with the command, and that Hyper-V has no objection now' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.142' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $waits = 'waits until Hyper-V on AZL-N1 shows X as no longer clustered (at most 120 seconds), '
        Get-HVInAt ($waits + 'then asks Hyper-V again whether the move can be made (Compare-VM).') | Should -BeGreaterThan 0
        $get = "Command: Get-VM -Id '$((Get-HVInVm 'X').VMId)' -ComputerName 'azl-n1.corp.example'; "
        Get-HVInAt ($get + "Compare-VM -VM `$vm -DestinationHost 'hv-node-01.corp.example'") | Should -BeGreaterThan 0
        (Get-HVInLines 'OK' 'checked: Hyper-V has no objection now').Count | Should -Be 1
    }

    It 'names at I.3 the card that gets another switch' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = @(New-HVMoveCard -Switch 'ClusterSwitch' -Ips @('10.20.30.143')) }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'OK' "checked: Hyper-V has no objection now (card 'Network Adapter' goes on 'ExtSwitch')").Count | Should -Be 1
    }

    It 'writes the VLAN of each card into the record in words' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = @(New-HVMoveCard -Vlan 30 -Ips @('10.20.30.144')) }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.145' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y', 'y') | Should -Be 0
        @(Get-HVInEntries 'X')[0].cards[0].vlan | Should -Be 'VLAN 30'
        @(Get-HVInEntries 'Y')[0].cards[0].vlan | Should -Be 'untagged'
    }

    It 'takes the VM, the destination and the folder by their names as values of parameters: Compare-VM and Move-VM get the id' {
        $x = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.146' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        foreach ($call in @(Get-HVInCalls 'Compare-VM') + @(Get-HVInCalls 'Move-VM')) {
            $call.Args.Id | Should -Be "$($x.VMId)"
            $call.Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\X'
            $call.Args.IncludeStorage | Should -BeTrue
        }
    }

    It 'opens no remote session at all: the cluster commands run on this server' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.147' }
        foreach ($cmd in 'Invoke-Command', 'New-PSSession', 'Enter-PSSession') {
            Mock -CommandName $cmd -MockWith { Add-HVCall 'remote session'; throw 'phase 5 opens no remote session' }
        }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Get-HVCallCount 'remote session' | Should -Be 0
        Assert-HVInArrived -Name 'X'
        @(Get-HVInCalls 'Remove-ClusterGroup')[0].Args.Cluster | Should -Be 'azl-old.corp.example'
    }
}

Describe 'Phase 5 flow I: what changes while the wizard looks' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.148' }
    }

    It 'a role that changes state between the check and the removal: I.2 fails before the removal, nothing is changed' {
        $global:HVInHook.RoleStateAfterRead = @{ After = 1; State = 'Pending' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        Assert-HVInNoChange
        $why = 'its cluster role is Pending now, not Online as at the check (the cluster may be moving or starting it)'
        (Get-HVInLines 'FAIL' "Step I.2 Out of the cluster's care failed: $why`: nothing was changed; choose it again").Count | Should -Be 1
        @(Get-HVInEntries 'X')[0].result | Should -Be "not moved: $why"
        (Get-HVInWhere 'X') | Should -Be 'azl-n1'
    }

    It 'a role removal that ends without an error and leaves the role: the check says the cluster still has it, nothing moves' {
        $global:HVInHook.RemoveDoesNothing = $true
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1 }
        (Get-HVInLines 'FAIL' "the cluster still has the role 'X' for X").Count | Should -Be 1
        Assert-HVInStays -Name 'X' -Entries 1
        @(Get-HVInEntries 'X')[0].result | Should -BeLike 'not moved: *'
    }

    It 'a record that cannot be written once the role is removed is a WARN line: the step does not fail, the VM moves' {
        $global:HVInHook.BlockRecordAfterRemoval = $true
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        @(Get-HVInLines 'WARN' 'The record of the moves could not be saved in').Count | Should -BeGreaterThan 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X'
        (Get-HVInEnd 'X').Result | Should -Be 'moved'
    }

    It 'a VM that is in another state after the move: the move step fails and says both states, the list ends' {
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.149' }
        $global:HVInHook.StateAfterMove = @{ X = 'Off' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y', 'y') | Should -Be 3
        (Get-HVInLines 'FAIL' 'X is on this server, but it is Off now and it was Running right before the move').Count | Should -Be 1
        (Get-HVInEnd 'Y').Result | Should -Be 'not started: X failed first'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }

    It 'a Move-VM that ends without an error and moves nothing is judged by where the VM is: it is not here, R.1 is offered' {
        $global:HVInHook.MoveDoesNothing = @('X')
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        (Get-HVInLines 'FAIL' 'X is not on this server: it is on AZL-N1').Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVInStays -Name 'X' -Entries 1
        @(Get-HVInEntries 'X')[0].result | Should -Be 'role made again'
    }

    It 'a node that is not fit in the Ready of R.1: the step is left out, the VM is left without the cluster''s care, exit 1' {
        $global:HVInHook.NodeFlip = @{ Node = 'azl-n1'; After = 4; State = 'Paused'; Drain = 'NotInitiated' }
        Invoke-HVIn -Answers @('y', 'y', 'n') | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1 }
        (Get-HVInEnd 'X').Result | Should -Be "stopped by you; left on AZL-N1 without the cluster's care"
        @(Get-HVInEntries 'X')[0].note | Should -Be 'R.1 was not done: AZL-N1 is Paused now'
        Get-HVInRole 'X' | Should -BeNullOrEmpty
    }
}

Describe 'Phase 5 flow I: what the record and the VM can be' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'takes the name of the cluster in any case: a proof for azl-old is a proof for AZL-OLD' {
        $null = Set-HVMoveProof -Cluster 'azl-old' -Care 'proven' -Clustered @{ ids = @(); error = '' }
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.151' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
    }

    It 'does not use the record of another computer: no proof, the WARN line of the page, the question; a no is exit 2, nothing changed' {
        $null = Set-HVMoveProof -Computer 'OTHER-PC' -Care 'proven' -Clustered @{ ids = @(); error = '' }
        $null = Add-HVInVm -Name 'X'
        Invoke-HVIn -Answers @('n') | Should -Be 2
        (Get-HVInLines 'WARN' 'was written on OTHER-PC: it is not used').Count | Should -Be 1
        $warn = 'The path is not proven for AZL-OLD: the test VM has not made the trip to a node and back. '
        (Get-HVInLines 'WARN' ($warn + 'The trip of the test VM is a rehearsal, not a condition: VMs can be moved without it.')).Count | Should -Be 1
        (Get-HVInLines 'INFO' 'You said no: nothing is moved over a path that is not proven.').Count | Should -Be 1
        Assert-HVInNoChange
        Assert-HVInStays -Name 'X'
    }

    It 'does not list the test VM of a proof that did not end, whatever its name: its trip in the record names it' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.152' }
        $trip = Add-HVInVm -Name 'T1' -Node 'azl-n2'
        $entry = New-HVMoveEntry -Vm $trip -Way 'test to the cluster' -Result 'moving'
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(); error = '' } -Moves @($entry)
        Invoke-HVIn -Marks @('Esc') | Should -Be 2
        @(Get-HVInTable -Column 'Cluster role' | ForEach-Object { $_.VM }) | Should -Be @('X')
        @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'T1' }).Count | Should -Be 0
    }

    It 'a checkpoint does not stop a move: it travels with the VM and the plan says it makes the move longer' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Extra = @{ Snaps = 2 }; Ip = '10.20.30.153' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'INFO' 'its 2 checkpoint(s) travel with it and make the move longer').Count | Should -Be 1
        Assert-HVInArrived -Name 'X'
    }

    It 'a VM without a card moves: it has no ping to check and no switch to choose' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = @() }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
        (Get-HVInLines 'INFO' 'does not answer a ping now, or reports no address: its network is not checked after the move.').Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }

    It 'a step that fails before anything is changed still ends the list: the next VM is not started' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.154' }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.155' }
        $global:HVWorld.ClusterMovesVm = @{ X = 'azl-n2' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y') | Should -Be 3
        (Get-HVInEnd 'X').Result | Should -BeLike 'failed at I.2: the cluster moved X to AZL-N2*'
        (Get-HVInEnd 'Y').Result | Should -Be 'not started: X failed first'
        Assert-HVInNoChange
        Assert-HVInStays -Name 'Y'
    }

    It 'a no at I.4 for a VM without a role changes nothing and writes no entry: there is no role to put back' {
        $null = Add-HVInVm -Name 'X' -NoRole -Vm @{ Ip = '10.20.30.159' }
        Invoke-HVIn -Answers @('y', 'n') | Should -Be 2
        Assert-HVInNoChange
        Assert-HVInStays -Name 'X' -NoRole
        (Get-HVInEnd 'X').Result | Should -Be 'stopped by you'
        Test-HVInAsked 'Put X back under the cluster' | Should -BeFalse
    }

    It 'explains at I.2 why the role must go: Hyper-V does not move a VM out of the care of the cluster, and the old role name comes back' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.156' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $why = 'Hyper-V does not move a VM to a server outside the cluster while the cluster cares for it. The move back puts it under '
        $back = "the cluster's care again; the wizard then gives the role its old name, but not the rest of what it carried."
        Get-HVInAt ($why + $back) | Should -BeGreaterThan 0
    }

    It 'takes a VM by its id and never by its name: two VMs of one name on two nodes, the marked one moves, the other stays' {
        $first = Add-HVInVm -Name 'X' -Node 'azl-n1' -Vm @{ Ip = '10.20.30.157' }
        $second = Add-HVInVm -Name 'X' -Node 'azl-n2' -Vm @{ Ip = '10.20.30.158' }
        Invoke-HVIn -Marks @('2') -Answers @('y', 'y', 'y') | Should -Be 0
        @(Get-HVMoveWhere -Id "$($second.VMId)")[0].Where | Should -Be 'host'
        @(Get-HVMoveWhere -Id "$($first.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
        $global:HVWorld.ClusterRoles.ContainsKey("$($first.VMId)".ToLower()) | Should -BeTrue
        $global:HVWorld.ClusterRoles.ContainsKey("$($second.VMId)".ToLower()) | Should -BeFalse
        (Get-HVInCalls 'Remove-ClusterGroup')[0].Args.VMId | Should -Be "$($second.VMId)"
        (Get-HVInCalls 'Move-VM')[0].Args.Id | Should -Be "$($second.VMId)"
        $e = @(Get-HVInEntries 'X')
        $e.Count | Should -Be 1
        $e[0].id | Should -Be "$($second.VMId)"
        $e[0].from | Should -Be 'AZL-N2'
    }
}
