# Step 5 (Move VMs), one state line: the VMs of this server that came from the cluster of this run, and apart from them those that
# came from a node which is not in it. The other state lines are tested in Phase5.Page.Tests.ps1. Fictional names only. ASCII only.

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
