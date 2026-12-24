# Step 5 (Move VMs), two state lines: the VMs of this server that came from the cluster of this run, and apart from them those that
# came from a node which is not in it; and the VMs that the record shows on a node without the cluster's care. The other state lines are
# tested in Phase5.Page.Tests.ps1. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The VMs on this server that came from a cluster' {
    BeforeEach { Initialize-HVP5 -Proof 'proven' }

    # S-STATE-1 A VM of another cluster is not said to come from this one.
    #   Given   a record with two moves to this server, APP-WEB01 from AZL-N1 (a node of the cluster of this run) and APP-DB02 from
    #           HCI-09 (a node that is not in it), and both VMs on this server,
    #   When    step 5 shows its state,
    #   Then    one line names APP-WEB01 as from the cluster, and a line of its own names APP-DB02 with the node HCI-09,
    #   So that nobody takes a VM for one of this cluster and moves it "back" to where it never was,
    #   As measured by the two INFO lines.
    It 'S-STATE-1: a VM from a node that is not in the cluster stands in a line of its own, with that node' {
        $web = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-WEB01'
        $db = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n2' -Name 'APP-DB02'
        $moves = @((New-HVMoveEntry -Vm $web -Way 'to this server' -From 'AZL-N1' -To 'HV-NODE-01'),
            (New-HVMoveEntry -Vm $db -Way 'to this server' -From 'HCI-09' -To 'HV-NODE-01'))
        $null = Set-HVMoveProof -Care 'proven' -Moves $moves
        Move-HVP5Vm -Name 'APP-WEB01' -To 'host'
        Move-HVP5Vm -Name 'APP-DB02' -To 'host'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO On this server from the cluster \(the record says so\): APP-WEB01$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO On this server from a node that is not in AZL-OLD \(the record says so\): APP-DB02 \(HCI-09\)$').Count | Should -Be 1
    }
}

Describe "The VMs that the record shows without the cluster's care" {
    BeforeEach {
        Initialize-HVP5
        $script:Bare = "moved, without the cluster's care: task O.3 was declined"
        $script:Line = "^INFO On a node WITHOUT the cluster's care \(the record says so\): "
        $script:Vm = New-HVMoveVm -Name 'APP-NEW01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $script:Vm
    }

    # S-STATE-2 A VM that got its care back, or left the cluster, is not said to be without it.
    #   Given   a record with two VMs that step 5 moved to nodes of the cluster without a role: APP-NEW01, which stands there so, and
    #           APP-WEB01, which has a role by now (step 16 moved it since, or a person made the role),
    #   When    step 5 shows its state, and once more after APP-NEW01 has left the cluster,
    #   Then    the line names APP-NEW01 alone, and the second time there is no such line,
    #   So that nobody looks for a fault that was repaired long ago,
    #   As measured by the INFO line of both runs.
    It "S-STATE-2: a VM with a role, or one that is on no node any more, is not said to be without the cluster's care" {
        $web = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-WEB01'
        $moves = @((New-HVMoveEntry -Vm $web -Way 'to the cluster' -Result $script:Bare -From 'HV-NODE-01' -To 'AZL-N1'),
            (New-HVMoveEntry -Vm $script:Vm -Way 'to the cluster' -Result $script:Bare -From 'HV-NODE-01' -To 'AZL-N2'))
        $null = Set-HVMoveProof -Care 'proven' -Moves $moves
        Move-HVP5Vm -Name 'APP-NEW01' -To 'azl-n2.corp.example'
        $null = Invoke-HVP5 -Answers @('4')
        @(Get-HVLineMatch $script:Line).Count | Should -Be 1
        @(Get-HVLineMatch "$($script:Line)APP-NEW01 on AZL-N2 since its move of [-0-9]+ [:0-9]+ \(task O\.3 was declined\)$").Count | Should -Be 1

        Move-HVP5Vm -Name 'APP-NEW01' -To 'host'
        $global:HVLines.Clear()
        $null = Invoke-HVP5 -Answers @('4')
        @(Get-HVLineMatch $script:Line).Count | Should -Be 0
    }

    # S-STATE-3 What cannot be asked stays as the record has it.
    #   Given   such an entry, while a node of the cluster does not answer, while its roles cannot be read, while the cluster has a node
    #           that this run cannot use, when the node of the entry is none of this cluster, and when no node of it is known,
    #   When    the state is asked,
    #   Then    the VM still counts as the record has it,
    #   So that a VM without care is never passed over because nobody could look,
    #   As measured by the answer for each case.
    It 'S-STATE-3: a VM without care still counts when <Name>' -ForEach @(
        @{ Name = 'a node does not answer'; Unread = @('AZL-N2') }, @{ Name = 'the roles cannot be read, and it is there'; State = 'unknown'; On = @('AZL-N1') }
        @{ Name = 'a node cannot be used'; Others = @(@{ Name = 'AZL-N3'; Why = 'down' }) }, @{ Name = 'its node is of another cluster'; To = 'HCI-09' }
        @{ Name = 'no node is known'; Nodes = @() }
    ) {
        $script:Case = @{ Unread = @($Unread | Where-Object { $_ }); On = @($On | Where-Object { $_ }); State = $(if ($State) { $State } else { 'none' }) }
        Mock Get-MoveRoleState { @{ State = $script:Case.State; Group = $null; Why = '' } }
        Mock Find-MoveVM { @{ Here = $false; Nodes = $script:Case.On; Unread = $script:Case.Unread; Planned = @() } }
        $all = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' })
        if ($null -ne $Nodes) { $all = $Nodes }
        $run = @{ Nodes = $all; Others = @($Others | Where-Object { $_ }); ClusterAddress = 'azl-old.corp.example' }
        $entry = @{ id = "$($script:Vm.VMId)"; vm = 'APP-NEW01'; to = $(if ($To) { $To } else { 'AZL-N1' }) }
        Test-MoveBareStill -Run $run -Entry $entry | Should -BeTrue
        # the control: everything was asked, and nothing has it
        $script:Case = @{ Unread = @(); On = @(); State = 'none' }
        $entry.to = 'AZL-N1'
        Test-MoveBareStill -Run @{ Nodes = @(@{ Name = 'AZL-N1' }); Others = @(); ClusterAddress = 'x' } -Entry $entry | Should -BeFalse
    }
}
