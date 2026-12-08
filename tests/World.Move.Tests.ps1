# The stand-in world of phase 5 (Move VMs): every world key and every mock does what the helper notes say. The product is not
# called here: Compare-VM, Move-VM, the cluster commands with -Cluster, Get-VM -Id and the builders are driven directly.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the builders' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'every VM has an id, a path, disk paths and cards with MAC, switch and addresses' {
        $script:Web.VMId | Should -BeOfType ([guid])
        "$($script:Web.Id)" | Should -Be "$($script:Web.VMId)"
        $script:Web.Path | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01'
        $script:Web.TestDrives[0].Path | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01\disk0.vhdx'
        $card = $script:Web.TestNics[0]
        $card.MacAddress | Should -Match '^00155D[0-9A-F]{6}$'
        $card.SwitchName | Should -Be 'ExtSwitch'
        $card.DynamicMacAddressEnabled | Should -BeFalse
        @($card.IPAddresses).Count | Should -Be 1
    }
    It 'the test VM is on this server, running, with its disk on V:' {
        $script:Test.State | Should -Be 'Running'
        $script:Test.IsClustered | Should -BeFalse
        $script:Test.Path | Should -Be 'V:\Hyper-V\VM01'
        @($script:W.HostVMs).Count | Should -Be 1
    }
    It 'the nodes hold their VMs, each with a cluster role of its own (group, state, owner, priority, types)' {
        @($script:W.Nodes[$script:N1].VMs).Count | Should -Be 2
        $role = $script:W.ClusterRoles["$($script:Web.VMId)".ToLower()]
        $role.Name | Should -Be 'APP-WEB01'
        $role.State | Should -Be 'Online'
        $role.Owner | Should -Be 'AZL-N1'
        $role.Priority | Should -Be 2000
        $role.Types | Should -Contain 'Virtual Machine Configuration'
        $db = Get-HVMoveVmOn -W $script:W -Where 'azl-n2' -Name 'APP-DB02'
        $script:W.ClusterRoles["$($db.VMId)".ToLower()].State | Should -Be 'Offline'
    }
    It 'Add-HVMoveRole keeps priority, preferred owners and extra resource types' {
        $vm = New-HVMoveVm -Name 'X1'
        Add-HVMoveRole -W $script:W -Vm $vm -Node 'azl-n3' -Priority 3000 -Preferred @('AZL-N1') -ExtraTypes @('Physical Disk')
        $role = $script:W.ClusterRoles["$($vm.VMId)".ToLower()]
        $role.Priority | Should -Be 3000
        $role.Preferred | Should -Be @('AZL-N1')
        $role.Types | Should -Contain 'Physical Disk'
        $role.Owner | Should -Be 'AZL-N3'
    }
    It 'Get-HVMoveWhere names every place of an id' {
        @(Get-HVMoveWhere -Id "$($script:Web.VMId)").Count | Should -Be 1
        @(Get-HVMoveWhere -Id "$($script:Web.VMId)")[0].Where | Should -Be $script:N1
        @(Get-HVMoveWhere -Id "$($script:Test.VMId)")[0].Where | Should -Be 'host'
        @(Get-HVMoveWhere -Id ([guid]::NewGuid().ToString())).Count | Should -Be 0
    }
    It 'Set-HVMoveProof writes a record the product can read, for this computer' {
        $path = Set-HVMoveProof -Cluster 'AZL-OLD' -Node $script:N1 -Care 'failed' -CareWhy 'the cluster stopped it'
        $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $json.proof.cluster | Should -Be 'AZL-OLD'
        $json.proof.care | Should -Be 'failed'
        $json.proof.careWhy | Should -Be 'the cluster stopped it'
        $json._computer | Should -Be 'HV-NODE-01'
        @($json.moves).Count | Should -Be 0
    }
}

Describe 'Get-VM with -Id' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'finds a VM on a node by its id and by its name, and on this server' {
        (Get-VM -Id $script:Web.VMId -ComputerName $script:N1).Name | Should -Be 'APP-WEB01'
        (Get-VM -Name 'APP-SQL01' -ComputerName $script:N1).Name | Should -Be 'APP-SQL01'
        (Get-VM -Id $script:Test.VMId).Name | Should -Be 'VM01'
    }
    It 'an id that is not on that computer is an error that SilentlyContinue hides' {
        @(Get-VM -Id $script:Web.VMId -ErrorAction SilentlyContinue).Count | Should -Be 0
        @(Get-VM -Id $script:Test.VMId -ComputerName $script:N1 -ErrorAction SilentlyContinue).Count | Should -Be 0
    }
    It 'the old answers stay: no id, all VMs of a node; this server by its own name; a node that cannot be read throws' {
        @(Get-VM -ComputerName $script:N1).Count | Should -Be 2
        @(Get-VM -ComputerName 'hv-node-01.corp.example').Count | Should -Be 1
        $script:W.VmRowsFail = @($script:N1)
        { Get-VM -ComputerName $script:N1 -ErrorAction Stop } | Should -Throw '*WinRM*'
    }
}

Describe 'Compare-VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'a card on a switch the destination has: no entry, and it changes nothing' {
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        @($r.Incompatibilities).Count | Should -Be 0
        Get-HVChangeCalls | Should -Not -Contain 'Move-VM'
        (Get-HVMoveCalls 'Compare-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        (Get-HVMoveCalls 'Compare-VM')[0].Args.Id | Should -Be "$($script:Test.VMId)"
    }
    It 'a switch the destination lacks: one 33012 entry whose Source is the card' {
        $script:W.Nodes[$script:N1].Switches = @('Other')
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1
        @($r.Incompatibilities).Count | Should -Be 1
        $r.Incompatibilities[0].MessageId | Should -Be 33012
        $r.Incompatibilities[0].Message | Should -Match "ExtSwitch"
        $r.Incompatibilities[0].Source.MacAddress | Should -Be $script:Test.TestNics[0].MacAddress
    }
    It 'the repair: Connect-VMNetworkAdapter on the Source, then the report read again is clean; the VM itself is not changed yet' {
        $script:W.Nodes[$script:N1].Switches = @('Other')
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1
        Connect-VMNetworkAdapter -VMNetworkAdapter $r.Incompatibilities[0].Source -SwitchName 'Other'
        $script:Test.TestNics[0].SwitchName | Should -Be 'ExtSwitch'
        $r2 = Compare-VM -CompatibilityReport $r
        @($r2.Incompatibilities).Count | Should -Be 0
        (Get-HVMoveCalls 'Connect-VMNetworkAdapter')[0].Args.SwitchName | Should -Be 'Other'
    }
    It 'MoveIncompat adds entries of Hyper-V by VM name, MoveCompareFails throws, an unknown destination throws' {
        $script:W.MoveIncompat['VM01'] = @(@{ Message = 'The processor is not compatible.'; MessageId = 14420 })
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1
        @($r.Incompatibilities | Where-Object { $_.MessageId -eq 14420 }).Count | Should -Be 1
        $script:W.MoveCompareFails = @{ VM01 = 'Logon failure: 0x8009030E' }
        { Compare-VM -VM $script:Test -DestinationHost $script:N1 } | Should -Throw '*0x8009030E*'
        $script:W.MoveCompareFails = $null
        { Compare-VM -VM $script:Test -DestinationHost 'nobody.corp.example' } | Should -Throw '*Cannot connect*'
        $script:W.Ports["${script:N1}:5985"] = $false
        { Compare-VM -VM $script:Test -DestinationHost $script:N1 } | Should -Throw '*Cannot connect*'
    }
}

Describe 'Move-VM moves the VM object between the lists' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'this server to a node with its storage: both sides read afterwards, files and paths follow, the state stays' {
        $folder = 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath $folder
        Move-VM -CompatibilityReport $r
        @(Get-VM -Id $script:Test.VMId -ErrorAction SilentlyContinue).Count | Should -Be 0
        $now = Get-VM -Id $script:Test.VMId -ComputerName $script:N1
        $now.Name | Should -Be 'VM01'
        $now.State | Should -Be 'Running'
        $now.Path | Should -Be $folder
        $now.TestDrives[0].Path | Should -Be "$folder\disk0.vhdx"
        $script:W.Vhds["$folder\disk0.vhdx"] | Should -Not -BeNullOrEmpty
        $script:W.Vhds.ContainsKey('V:\Hyper-V\VM01\disk0.vhdx') | Should -BeFalse
        Test-Path -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1\HVNode-PathTest\VM01" | Should -BeTrue
        Test-Path -LiteralPath 'V:\Hyper-V\VM01' | Should -BeFalse
        (Get-HVMoveCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be $folder
        (Get-HVMoveCalls 'Move-VM')[0].Args.FromReport | Should -BeTrue
        Get-HVChangeCalls | Should -Contain 'Move-VM'
    }
    It 'a node to this server: a running VM keeps running and keeps its MAC addresses; the card is on the switch of the repair' {
        $mac = $script:Web.TestNics[0].MacAddress
        $script:W.Switches = @([pscustomobject]@{ Name = 'HostSwitch' })
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        $r = Compare-VM -VM $script:Web -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\APP-WEB01'
        Connect-VMNetworkAdapter -VMNetworkAdapter $r.Incompatibilities[0].Source -SwitchName 'HostSwitch'
        Move-VM -CompatibilityReport (Compare-VM -CompatibilityReport $r)
        @(Get-VM -Id $script:Web.VMId -ComputerName $script:N1 -ErrorAction SilentlyContinue).Count | Should -Be 0
        $now = Get-VM -Id $script:Web.VMId
        $now.State | Should -Be 'Running'
        $now.TestNics[0].MacAddress | Should -Be $mac
        $now.TestNics[0].SwitchName | Should -Be 'HostSwitch'
        $now.IsClustered | Should -BeFalse
        Test-Path -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1\APP-WEB01" | Should -BeFalse
    }
    It 'with an entry left in the report Move-VM throws and moves nothing' {
        $script:W.Nodes[$script:N1].Switches = @('Other')
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath 'C:\ClusterStorage\Volume1\T'
        { Move-VM -CompatibilityReport $r } | Should -Throw '*switch*'
        @(Get-VM -Id $script:Test.VMId -ErrorAction SilentlyContinue).Count | Should -Be 1
    }
    It 'MoveFails (a text, or by VM name) throws and moves nothing; the call is still counted' {
        $script:W.MoveFails = @{ VM01 = 'The operation failed: 0xC03A0014' }
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath 'C:\ClusterStorage\Volume1\T'
        { Move-VM -CompatibilityReport $r } | Should -Throw '*0xC03A0014*'
        @(Get-VM -Id $script:Test.VMId -ErrorAction SilentlyContinue).Count | Should -Be 1
        Get-HVCallCount 'Move-VM' | Should -Be 1
        $script:W.MoveFails = 'every VM fails'
        { Move-VM -CompatibilityReport $r } | Should -Throw '*every VM fails*'
    }
    It 'MoveLeavesTwin leaves a copy with the same id on the source' {
        $script:W.MoveLeavesTwin = $true
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath 'C:\ClusterStorage\Volume1\T'
        Move-VM -CompatibilityReport $r
        @(Get-HVMoveWhere -Id "$($script:Test.VMId)").Count | Should -Be 2
        (Get-VM -Id $script:Test.VMId).State | Should -Be 'Off'
    }
    It 'a VM that a cluster role holds is refused when it goes to this server' {
        $script:W.Switches = @([pscustomobject]@{ Name = 'ExtSwitch' })
        $r = Compare-VM -VM $script:Web -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\APP-WEB01'
        { Move-VM -CompatibilityReport $r } | Should -Throw '*cluster role*'
        @(Get-VM -Id $script:Web.VMId -ComputerName $script:N1 -ErrorAction SilentlyContinue).Count | Should -Be 1
    }
}

