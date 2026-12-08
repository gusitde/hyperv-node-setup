# The stand-in world of phase 5 (Move VMs), part 4: the state of a node (Get-ClusterNode), the answers for an id that is not there, a
# role that leaves late (UnclusterPolls), a cluster that moves a VM by itself, the settings of a role, and the port profile of a card.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-ClusterNode: the state of a node read again' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'every node is Up and not draining, by short or full name, any case; each read is counted' {
        $n = Get-ClusterNode -Cluster 'AZL-OLD' -Name 'azl-n1.corp.example'
        $n.Name | Should -Be 'AZL-N1'
        $n.State | Should -Be 'Up'
        $n.DrainStatus | Should -Be 'NotInitiated'
        (Get-ClusterNode -Cluster 'azl-old' -Name 'AZL-N3').State | Should -Be 'Up'
        @(Get-ClusterNode -Cluster 'AZL-OLD').Count | Should -Be 3
        (Get-HVMoveCalls 'Get-ClusterNode')[0].Args.Name | Should -Be 'azl-n1.corp.example'
        Get-HVChangeCalls | Should -Not -Contain 'Get-ClusterNode'
    }
    It 'NodeNow says Paused, Down or a drain in progress for one node only' {
        $script:W.NodeNow['azl-n2.corp.example'] = @{ State = 'Paused'; Drain = 'Completed' }
        $script:W.NodeNow['AZL-N3'] = @{ Drain = 'InProgress' }
        $n2 = Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N2'
        $n2.State | Should -Be 'Paused'
        $n2.DrainStatus | Should -Be 'Completed'
        $n3 = Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N3'
        $n3.State | Should -Be 'Up'
        $n3.DrainStatus | Should -Be 'InProgress'
        (Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N1').DrainStatus | Should -Be 'NotInitiated'
    }
    It 'a node that the cluster shows as Down is Down here too' {
        Add-HVCluster -W $script:W -States @('0', '1', '0')
        (Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N2').State | Should -Be 'Down'
    }
    It 'NodeNowFails (a text, or a table by node) makes the read throw' {
        $script:W.NodeNowFails = 'The RPC server is unavailable'
        { Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N1' } | Should -Throw '*RPC*'
        $script:W.NodeNowFails = @{ 'azl-n2.corp.example' = 'the cluster service does not answer' }
        { Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N2' } | Should -Throw '*does not answer*'
        (Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N1').State | Should -Be 'Up'
    }
    It 'a node that the cluster does not have is an ObjectNotFound error; another cluster name throws; without the tools it is not recognized' {
        { Get-ClusterNode -Cluster 'AZL-OLD' -Name 'NOBODY' -ErrorAction Stop } | Should -Throw '*was not found*'
        try { Get-ClusterNode -Cluster 'AZL-OLD' -Name 'NOBODY' -ErrorAction Stop } catch { "$($_.CategoryInfo.Category)" | Should -Be 'ObjectNotFound' }
        { Get-ClusterNode -Cluster 'OTHER' -Name 'AZL-N1' } | Should -Throw '*opening cluster*'
        $script:W.ClusterTools = $false
        { Get-ClusterNode -Cluster 'AZL-OLD' -Name 'AZL-N1' } | Should -Throw '*not recognized*'
        Get-Command -Name Get-ClusterNode -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }
}

Describe 'the ports of a move: TCP 6600 for live migration and 445 for the files' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'every node answers on both ports, and a port of one node can be closed' {
        Test-TcpPort -ComputerName 'azl-n1.corp.example' -Port 6600 | Should -BeTrue
        Test-TcpPort -ComputerName 'azl-n1.corp.example' -Port 445 | Should -BeTrue
        $script:W.Ports['azl-n2.corp.example:6600'] = $false
        Test-TcpPort -ComputerName 'azl-n2.corp.example' -Port 6600 | Should -BeFalse
        Test-TcpPort -ComputerName 'azl-n2.corp.example' -Port 445 | Should -BeTrue
        Test-TcpPort -ComputerName 'azl-n3.corp.example' -Port 6600 | Should -BeTrue
    }
    It 'the link of phase 2 shows the closed port on that node only' {
        $script:W.Ports['azl-n2.corp.example:445'] = $false
        # Since 2.0.1 the link confirms the cluster against the name that was asked: the settings name it, as phase 5's do.
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $link.Error | Should -BeNullOrEmpty
        $n2 = @($link.Nodes | Where-Object { $_.Name -eq 'AZL-N2' })[0]
        $n2.Port445 | Should -BeFalse
        $n2.Port6600 | Should -BeTrue
        @($link.Nodes | Where-Object { $_.Name -eq 'AZL-N1' })[0].Port445 | Should -BeTrue
    }
}

Describe 'an id that is not there (MoveNotFound)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Stranger = [guid]::NewGuid()
    }
    It 'by default Get-VM -Id writes an error of the category ObjectNotFound, and it can be caught by that category' {
        $category = ''
        try { Get-VM -Id $script:Stranger -ComputerName $script:N1 -ErrorAction Stop } catch { $category = "$($_.CategoryInfo.Category)" }
        $category | Should -Be 'ObjectNotFound'
        $category = ''
        try { Get-VM -Id $script:Test.VMId -ComputerName $script:N1 -ErrorAction Stop } catch { $category = "$($_.CategoryInfo.Category)" }
        $category | Should -Be 'ObjectNotFound'
        @(Get-VM -Id $script:Stranger -ErrorAction SilentlyContinue).Count | Should -Be 0
    }
    It 'by default Get-ClusterGroup -VMId for an id without a role writes ObjectNotFound too' {
        $category = ''
        try { Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Test.VMId -ErrorAction Stop } catch { $category = "$($_.CategoryInfo.Category)" }
        $category | Should -Be 'ObjectNotFound'
        { Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Stranger -ErrorAction Stop } | Should -Throw '*was found*'
        @(Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Test.VMId -ErrorAction SilentlyContinue).Count | Should -Be 0
    }
    It "MoveNotFound = 'empty': both commands answer with nothing and no error" {
        $script:W.MoveNotFound = 'empty'
        { Get-VM -Id $script:Stranger -ComputerName $script:N1 -ErrorAction Stop } | Should -Not -Throw
        @(Get-VM -Id $script:Stranger -ComputerName $script:N1 -ErrorAction Stop).Count | Should -Be 0
        { Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Stranger -ErrorAction Stop } | Should -Not -Throw
        @(Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Stranger -ErrorAction Stop).Count | Should -Be 0
    }
    It 'a node that cannot be reached is no ObjectNotFound: it throws something else, also for an unknown node' {
        $script:W.VmRowsFail = @($script:N1)
        $category = ''
        try { Get-VM -Id $script:Stranger -ComputerName $script:N1 -ErrorAction Stop } catch { $category = "$($_.CategoryInfo.Category)" }
        $category | Should -Not -Be 'ObjectNotFound'
        { Get-VM -Id $script:Stranger -ComputerName 'nobody.corp.example' -ErrorAction Stop } | Should -Throw '*WinRM*'
    }
    It 'a listing of the VMs of a computer (no id) is no error' {
        @(Get-VM -ComputerName $script:N1 -ErrorAction Stop).Count | Should -Be 2
    }
}

Describe 'a role that leaves late: UnclusterPolls' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'without the key IsClustered turns false at once' {
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).IsClustered | Should -BeFalse
    }
    It 'UnclusterPolls = 2: two reads by id still say clustered, the third says not clustered' {
        $script:W.UnclusterPolls = 2
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        @(Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -ErrorAction SilentlyContinue).Count | Should -Be 0
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).IsClustered | Should -BeTrue
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).IsClustered | Should -BeTrue
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).IsClustered | Should -BeFalse
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).IsClustered | Should -BeFalse
    }
    It 'a large number never clears; a listing of all VMs does not use up the reads' {
        $script:W.UnclusterPolls = 999999
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        $null = Get-VM -ComputerName $script:N1
        foreach ($i in 1..30) { (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).IsClustered | Should -BeTrue }
    }
}

Describe 'the cluster moves a VM by itself: ClusterMovesVm' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:N2 = 'azl-n2.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'the first read of its group still shows the old owner, then the VM is on the other node' {
        $script:W.ClusterMovesVm['APP-WEB01'] = 'azl-n2'
        (Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId).OwnerNode.Name | Should -Be 'AZL-N1'
        (Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId).OwnerNode.Name | Should -Be 'AZL-N2'
        @(Get-VM -Id $script:Web.VMId -ComputerName $script:N1 -ErrorAction SilentlyContinue).Count | Should -Be 0
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N2).Name | Should -Be 'APP-WEB01'
        $script:Web.TestNics[0].ComputerName | Should -Be $script:N2
        $script:W.ClusterMovesVm.ContainsKey('APP-WEB01') | Should -BeFalse
    }
    It 'the folder of the VM is on the new node too (the storage is shared)' {
        $script:W.ClusterMovesVm['APP-WEB01'] = 'azl-n3'
        $null = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        Test-Path -LiteralPath "\\azl-n3.corp.example\C`$\ClusterStorage\Volume1\APP-WEB01" | Should -BeTrue
    }
    It 'ClusterMovesAfter = 3 moves it at the third read' {
        $script:W.ClusterMovesVm['APP-WEB01'] = 'azl-n2'
        $script:W.ClusterMovesAfter = 3
        foreach ($i in 1..2) { $null = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId }
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).Name | Should -Be 'APP-WEB01'
        $null = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        @(Get-VM -Id $script:Web.VMId -ComputerName $script:N1 -ErrorAction SilentlyContinue).Count | Should -Be 0
    }
    It 'a VM that the key does not name stays; a read of the whole list moves nothing' {
        $script:W.ClusterMovesVm['APP-WEB01'] = 'azl-n2'
        $null = Get-ClusterGroup -Cluster 'AZL-OLD'
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).Name | Should -Be 'APP-WEB01'
        $sql = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-SQL01'
        $null = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $sql.VMId
        (Get-VM -Id $sql.VMId -ComputerName $script:N1).Name | Should -Be 'APP-SQL01'
    }
}

Describe 'the cluster role: its name and its further settings' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'Get-ClusterGroup shows anti-affinity classes, failover threshold and period, and the failback setting of the role' {
        Add-HVMoveRole -W $script:W -Vm $script:Web -Node $script:N1 -AntiAffinity @('SQL', 'WEB') -Threshold 3 -Period 12 -Failback 'Allow'
        $g = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        @($g.AntiAffinityClassNames) | Should -Be @('SQL', 'WEB')
        $g.FailoverThreshold | Should -Be 3
        $g.FailoverPeriod | Should -Be 12
        $g.AutoFailbackType | Should -Be 'Allow'
    }
    It 'a role has defaults: no classes, threshold 1 in 6 hours, failback Prevent' {
        $g = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        @($g.AntiAffinityClassNames).Count | Should -Be 0
        $g.FailoverThreshold | Should -Be 1
        $g.FailoverPeriod | Should -Be 6
        $g.AutoFailbackType | Should -Be 'Prevent'
    }
    It 'Add-ClusterVirtualMachineRole -Name gives the role that name and records it; without -Name the role is named after the VM' {
        Add-HVMoveRole -W $script:W -Vm $script:Web -Node $script:N1 -Group 'Role of the web' -Priority 3000 -AntiAffinity @('WEB')
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $script:Web.VMId -Name 'Role of the web'
        $g = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        $g.Name | Should -Be 'Role of the web'
        $g.Priority | Should -Be 2000
        @($g.AntiAffinityClassNames).Count | Should -Be 0
        (Get-HVMoveCalls 'Add-ClusterVirtualMachineRole')[0].Args.Name | Should -Be 'Role of the web'
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        (Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId).Name | Should -Be 'APP-WEB01'
        (Get-HVMoveCalls 'Add-ClusterVirtualMachineRole')[1].Args.Name | Should -Be ''
    }
    It 'the new role is Online for a running VM and Offline for one that is off; its owner is the node of the VM' {
        $db = Get-HVMoveVmOn -W $script:W -Where 'azl-n2' -Name 'APP-DB02'
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $db.VMId -RemoveResources -Force
        Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $db.VMId
        $g = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $db.VMId
        $g.State | Should -Be 'Offline'
        $g.OwnerNode.Name | Should -Be 'AZL-N2'
    }
}

Describe 'the port profile of the network controller' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Id = '9940cd46-8b06-43bb-b9d5-93d50381fd56'
        $script:Guid = '3f2a1c55-0b8e-4d3a-9d6e-1a2b3c4d5e6f'
    }
    It 'a card with a profile answers with its ProfileId; a card without one answers with nothing' {
        $vm = New-HVMoveVm -Name 'SDN01' -Cards @(New-HVMoveCard -Profile $script:Guid)
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        $f = Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[0] -FeatureId $script:Id
        "$($f.SettingData.ProfileId)" | Should -Be $script:Guid
        $f.SettingData.ProfileData | Should -Be 1
        $web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        @(Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $web.TestNics[0] -FeatureId $script:Id).Count | Should -Be 0
    }
    It 'a profile of all zeros is answered as it is (not managed); another feature id gives nothing' {
        $vm = New-HVMoveVm -Name 'ZERO01' -Cards @(New-HVMoveCard -Profile 'zeros')
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        "$((Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[0] -FeatureId $script:Id).SettingData.ProfileId)" |
            Should -Be '00000000-0000-0000-0000-000000000000'
        @(Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[0] -FeatureId ([guid]::NewGuid())).Count | Should -Be 0
    }
    It 'each read is recorded with the host that the card carries; the command has no -ComputerName next to -VMNetworkAdapter' {
        $vm = New-HVMoveVm -Name 'HOST01' -Cards @(New-HVMoveCard -Profile $script:Guid)
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n3' -Vm $vm
        $null = Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[0] -FeatureId $script:Id
        $call = (Get-HVMoveCalls 'Get-VMSwitchExtensionPortFeature')[0].Args
        $call.Host | Should -Be 'azl-n3.corp.example'
        $call.FeatureId | Should -Be $script:Id
        { Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[0] -ComputerName $script:N1 -FeatureId $script:Id } | Should -Throw
    }
    It 'PortFeatureFails (a text, or a table by MAC address) makes the read throw' {
        $vm = New-HVMoveVm -Name 'FAIL01' -Cards @((New-HVMoveCard -Profile $script:Guid), (New-HVMoveCard -Name 'B'))
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n3' -Vm $vm
        $script:W.PortFeatureFails = 'the network controller does not answer'
        { Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[0] -FeatureId $script:Id } | Should -Throw '*does not answer*'
        $script:W.PortFeatureFails = @{ "$($vm.TestNics[1].MacAddress)" = 'access denied' }
        { Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[1] -FeatureId $script:Id } | Should -Throw '*access denied*'
        { Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $vm.TestNics[0] -FeatureId $script:Id } | Should -Not -Throw
    }
}
