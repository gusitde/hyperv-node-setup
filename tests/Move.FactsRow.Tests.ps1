# Phase 5, the row of a VM and where an id is (Move/Facts.ps1): Add-MoveRowFacts, Get-MoveRow, Get-MoveRows, Find-MoveVM,
# Get-MovePlaces, Get-MoveRoleState and Wait-MoveUnclustered. What cannot be read goes into factsWhy and is never taken as fine.
# All reads: no changing command ever runs. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Add-MoveRowFacts and Get-MoveRow' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'Add-MoveRowFacts: the folder, the cards, the start action, the status text, statusOk, the files and the reasons' {
        $vm = [pscustomobject]@{ Path = 'C:\x\VM'; AutomaticStartAction = 'Nothing'; Status = 'Operating normally'; OperationalStatus = @('Ok') }
        $row = Add-MoveRowFacts -Row ([pscustomobject]@{ name = 'A' }) -Vm $vm -Cards @(@{ Name = 'c' }) -Files @(@{ Path = 'p' }) -Why @('one', '', 'two')
        $row.path | Should -Be 'C:\x\VM'
        $row.startAction | Should -Be 'Nothing'
        $row.status | Should -Be 'Operating normally'
        $row.statusOk | Should -BeTrue
        @($row.cards).Count | Should -Be 1
        @($row.files).Count | Should -Be 1
        $row.factsWhy | Should -Be @('one', 'two')
    }
    It 'Add-MoveRowFacts: only the first OperationalStatus counts, and it must be Ok' {
        $row = [pscustomobject]@{ name = 'A' }
        $a = Add-MoveRowFacts -Row $row -Vm ([pscustomobject]@{ OperationalStatus = @('Ok', 'Merging') })
        $a.statusOk | Should -BeTrue
        $b = Add-MoveRowFacts -Row $row -Vm ([pscustomobject]@{ OperationalStatus = @('Merging', 'Ok'); Status = 'Merging disks' })
        $b.statusOk | Should -BeFalse
        $c = Add-MoveRowFacts -Row $row -Vm ([pscustomobject]@{ OperationalStatus = @() })
        $c.statusOk | Should -BeFalse
    }
    It 'Get-MoveRow: the facts of the list plus folder, cards, start action, status and files; the memory it needs is set' {
        $row = Get-HVEngRow -Name 'APP-WEB01'
        $row.name | Should -Be 'APP-WEB01'
        $row.computer | Should -Be 'AZL-N1'
        $row.side | Should -Be 'cluster'
        $row.state | Should -Be 'Running'
        $row.clustered | Should -BeTrue
        $row.memNeedGB | Should -BeGreaterThan 0
        $row.usedGB | Should -Be 96
        $row.path | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01'
        $row.startAction | Should -Be 'StartIfRunning'
        $row.statusOk | Should -BeTrue
        @($row.cards).Count | Should -Be 1
        @($row.files).Count | Should -Be 1
        @($row.factsWhy).Count | Should -Be 0
    }
    It 'Get-MoveRow: a row of this server says "this server" in its reasons, and its id is the id of the VM' {
        $row = Get-HVEngRow -Name 'VM01' -Where 'host'
        $row.side | Should -Be 'host'
        $row.id | Should -Be "$((Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01').VMId)"
        Mock Get-MoveCards { throw 'no cards for you' }
        $again = Get-HVEngRow -Name 'VM01' -Where 'host'
        $again.factsWhy | Should -Be @('the cards of it could not be read on this server: no cards for you')
    }
    It 'Get-MoveRow: cards that cannot be read are not an empty list: they are a reason, and the row is still made' {
        Mock Get-MoveCards { throw "the VM service does not answer`nsecond line" }
        $row = Get-HVEngRow -Name 'APP-WEB01'
        @($row.cards).Count | Should -Be 0
        $row.factsWhy | Should -Be @('the cards of it could not be read on AZL-N1: the VM service does not answer')
    }
    It 'Get-MoveRow: a port profile that cannot be read is a reason of its own' {
        $script:W.PortFeatureFails = 'the extension is not bound'
        $row = Get-HVEngRow -Name 'APP-WEB01'
        $row.factsWhy | Should -Be @('the network controller settings of its cards could not be read on AZL-N1: the extension is not bound')
    }
    It 'Get-MoveRow: disk files that cannot be read are a reason of their own' {
        $vm = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-SQL01'
        $script:W.Vhds.Remove("$($vm.TestDrives[0].Path)")
        $row = Get-HVEngRow -Name 'APP-SQL01'
        @($row.files).Count | Should -Be 0
        $row.factsWhy.Count | Should -Be 1
        $row.factsWhy[0] | Should -BeLike 'the files of its disks could not be read on AZL-N1: *'
    }
    It 'Get-MoveRow: Hyper-V reports something for the VM: statusOk is false and the text is kept' {
        $vm = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-SQL01'
        $vm.OperationalStatus = @('Backing up')
        $vm.Status = 'Backing up'
        $row = Get-HVEngRow -Name 'APP-SQL01'
        $row.statusOk | Should -BeFalse
        $row.status | Should -Be 'Backing up'
    }
}

Describe 'Get-MoveRows: the VMs of one computer' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'every VM of the node, sorted by name, each with its facts' {
        $rows = @(Get-MoveRows -Fqdn 'azl-n1.corp.example' -Side 'cluster' -Label 'AZL-N1')
        $rows.name | Should -Be @('APP-SQL01', 'APP-WEB01')
        $rows[0].path | Should -Be 'C:\ClusterStorage\Volume1\APP-SQL01'
        $rows[0].computer | Should -Be 'AZL-N1'
    }
    It 'a computer whose list cannot be read: the error goes to the caller' {
        $script:W.VmRowsFail = @('azl-n2.corp.example')
        { Get-MoveRows -Fqdn 'azl-n2.corp.example' -Side 'cluster' -Label 'AZL-N2' } | Should -Throw '*cannot reach*'
    }
    It 'a computer with many VMs says that the reading goes on, every 25 VMs, and not at the end' {
        1..25 | ForEach-Object { $null = Add-HVEngVm -Name ('BULK{0:D2}' -f $_) -Where 'azl-n2' }
        $rows = @(Get-MoveRows -Fqdn 'azl-n2.corp.example' -Side 'cluster' -Label 'AZL-N2')
        $rows.Count | Should -Be 26
        @(Get-HVLineMatch '^INFO AZL-N2: 25 of 26 VMs read \.\.\.').Count | Should -Be 1
    }
}

Describe 'Find-MoveVM and Get-MovePlaces: where an id is registered' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Nodes = @((Get-HVEngNodes).Usable)
        $script:Web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
    }
    It 'a VM on a node: not here, on that node, nothing unread' {
        $w = Find-MoveVM -Id "$($script:Web.VMId)" -Nodes $script:Nodes
        $w.Here | Should -BeFalse
        $w.Nodes | Should -Be @('AZL-N1')
        @($w.Unread).Count | Should -Be 0
        Get-MovePlaces -Where $w | Should -Be @('AZL-N1')
    }
    It 'the test VM on this server: here, on no node' {
        $test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $w = Find-MoveVM -Id "$($test.VMId)" -Nodes $script:Nodes
        $w.Here | Should -BeTrue
        @($w.Nodes).Count | Should -Be 0
        Get-MovePlaces -Where $w | Should -Be @('this server')
    }
    It 'an id on this server and on a node (a twin): both are named, here first' {
        $copy = $script:Web.PSObject.Copy()
        $script:W.HostVMs = @($script:W.HostVMs) + $copy
        $w = Find-MoveVM -Id "$($script:Web.VMId)" -Nodes $script:Nodes
        Get-MovePlaces -Where $w | Should -Be @('this server', 'AZL-N1')
    }
    It 'an id on two nodes is on both' {
        $script:W.Nodes['azl-n2.corp.example'].VMs = @($script:W.Nodes['azl-n2.corp.example'].VMs) + $script:Web.PSObject.Copy()
        (Find-MoveVM -Id "$($script:Web.VMId)" -Nodes $script:Nodes).Nodes | Should -Be @('AZL-N1', 'AZL-N2')
    }
    It 'an id on no computer: Here false, no nodes, nothing unread, and no places; with the answer "nothing" too' {
        $id = [guid]::NewGuid().ToString()
        $w = Find-MoveVM -Id $id -Nodes $script:Nodes
        $w.Here | Should -BeFalse
        @($w.Nodes).Count + @($w.Unread).Count | Should -Be 0
        @(Get-MovePlaces -Where $w).Count | Should -Be 0
        $script:W.MoveNotFound = 'empty'
        $w = Find-MoveVM -Id $id -Nodes $script:Nodes
        @($w.Nodes).Count + @($w.Unread).Count | Should -Be 0
        $w.Here | Should -BeFalse
    }
    It 'a node that cannot be asked is named in Unread: a twin cannot be ruled out there; the other nodes are still asked' {
        $script:W.VmRowsFail = @('azl-n2.corp.example')
        $w = Find-MoveVM -Id "$($script:Web.VMId)" -Nodes $script:Nodes
        $w.Unread | Should -Be @('AZL-N2')
        $w.Nodes | Should -Be @('AZL-N1')
    }
    It 'this server that cannot be asked is named "this server"' {
        Mock Get-VM -ParameterFilter { -not $ComputerName } { throw 'the Hyper-V service is stopped' }
        $w = Find-MoveVM -Id "$($script:Web.VMId)" -Nodes $script:Nodes
        $w.Unread | Should -Contain 'this server'
        $w.Here | Should -BeFalse
    }
    It 'Get-MovePlaces: nothing asked for gives no places' {
        @(Get-MovePlaces -Where $null).Count | Should -Be 0
    }
}

Describe 'Get-MoveRoleState: whether the cluster cares for a VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
        $script:Free = Add-HVEngVm -Name 'FREE' -NoRole
    }
    It 'a VM with a role: role, and the group with its facts' {
        $r = Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" -Vm $script:Web
        $r.State | Should -Be 'role'
        $r.Group.Name | Should -Be 'APP-WEB01'
        $r.Why | Should -Be ''
    }
    It 'a VM without a role: none, whether the cluster answers with an error of ObjectNotFound or with nothing' {
        (Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Free.VMId)" -Vm $script:Free).State | Should -Be 'none'
        $script:W.MoveNotFound = 'empty'
        $r = Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Free.VMId)" -Vm $script:Free
        $r.State | Should -Be 'none'
        $r.Group | Should -BeNullOrEmpty
    }
    It 'a read that fails for a VM that Hyper-V shows as not clustered: none, with the first line of the error' {
        $script:W.ClusterReadFails = "the cluster service does not answer`nmore"
        $r = Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Free.VMId)" -Vm $script:Free
        $r.State | Should -Be 'none'
        $r.Why | Should -Be 'the cluster service does not answer'
    }
    It 'a read that fails for a VM that Hyper-V shows as clustered is unknown, never none' {
        $script:W.ClusterReadFails = 'the cluster service does not answer'
        $r = Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" -Vm $script:Web
        $r.State | Should -Be 'unknown'
        $r.Why | Should -Be 'the cluster service does not answer'
    }
    It 'a read that fails with no VM object, or with a VM that does not say whether it is clustered, is unknown' {
        $script:W.ClusterReadFails = 'the cluster service does not answer'
        (Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Free.VMId)" -Vm $null).State | Should -Be 'unknown'
        $script:Free.IsClustered = $null
        (Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Free.VMId)" -Vm $script:Free).State | Should -Be 'unknown'
    }
    It 'asks the cluster by the id of the VM and by the cluster name; changes nothing' {
        $null = Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" -Vm $script:Web
        @(Get-HVMoveCalls 'Get-ClusterGroup')[0].Args.VMId | Should -Be "$($script:Web.VMId)"
        @(Get-HVMoveCalls 'Get-ClusterGroup')[0].Args.Cluster | Should -Be 'AZL-OLD'
        Get-HVChangeCalls | Should -HaveCount 0
    }
}

Describe 'Wait-MoveUnclustered: Hyper-V can show IsClustered for some seconds after the role is gone' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'a VM that is not clustered any more: the answer is empty at once, and nothing is waited for' {
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        Clear-HVRun
        Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 | Should -Be ''
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
    It 'a lag of three reads: it waits three times 5 seconds and then the answer is empty' {
        $script:W.UnclusterPolls = 3
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        Clear-HVRun
        Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 | Should -Be ''
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 3
    }
    It 'IsClustered that never clears: after 120 seconds (24 waits of 5) the reason is a sentence with the node and the seconds' {
        $script:W.UnclusterPolls = 999999
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        Clear-HVRun
        $r = Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 -Name 'APP-WEB01'
        $r | Should -Be 'Hyper-V on azl-n1.corp.example still shows APP-WEB01 as clustered after 120 seconds'
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
    }
    It 'a shorter wait is honoured: 10 seconds are two waits' {
        $script:W.UnclusterPolls = 999999
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        Clear-HVRun
        Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 -Seconds 10 | Should -BeLike '*after 10 seconds'
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 2
    }
    It 'a VM that is not on the node any more, a node that cannot be read, and a VM that does not say: each a reason, no wait' {
        Wait-MoveUnclustered -Id ([guid]::NewGuid().ToString()) -Fqdn $script:N1 -Name 'X' | Should -Be 'X is not on azl-n1.corp.example any more'
        $script:Web.IsClustered = $null
        $said = 'Hyper-V on azl-n1.corp.example does not say whether X is clustered'
        Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 -Name 'X' | Should -Be $said
        $script:W.VmRowsFail = @($script:N1)
        Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 -Name 'X' | Should -BeLike 'X could not be read on azl-n1.corp.example: *'
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
    }
}
