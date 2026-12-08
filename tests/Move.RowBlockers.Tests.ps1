# Phase 5, rows and destinations as the world gives them, judged by the blockers: the facts that Move/Facts.ps1 and Move/Targets.ps1 read
# go into the sentences of Move/Blockers.ps1 (a network controller card, two disks with one file name, what Hyper-V reports, a fixed MAC
# address, the pool under a thin volume). Every refusal here proves that no changing command ran. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Use-ThinVolume {
        param([double]$PoolGB = 20000, [double]$AllocatedGB = 15000, [double]$SizeGB = 10000, [double]$FreeGB = 8000)
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB $PoolGB -AllocatedGB $AllocatedGB -DiskGB 500
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (T1)' -Path 'C:\ClusterStorage\T1' -SizeGB $SizeGB -FreeGB $FreeGB -Thin
        $v = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]
        $v.Cluster = 'AZL-OLD'
        return $v
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A row of the world judged by the blockers' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Dest = Get-HostMoveTarget -Cfg (New-HVCfg)
    }
    It 'a VM that is fine, read from a node, has no reason to stay' {
        $where = @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() }
        $found = @(Get-MoveBlockers -Row (Get-HVEngRow -Name 'APP-WEB01') -Target $script:Dest -Where $where -FolderState 'none' -Live 'yes')
        $found.Count | Should -Be 0
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'a card that the network controller manages is a reason, and so is a profile that cannot be read' {
        $card = New-HVMoveCard -Name 'SDN' -Profile '0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d'
        $null = Add-HVEngVm -Name 'SDNVM' -Cards @($card)
        @(Get-MoveVMBlockers -Row (Get-HVEngRow -Name 'SDNVM') -Target $script:Dest)[0] |
            Should -BeLike "its card 'SDN' is managed by the cluster's network controller (SDN)*"
        $script:W.PortFeatureFails = 'the extension is not bound'
        $found = @(Get-MoveVMBlockers -Row (Get-HVEngRow -Name 'SDNVM') -Target $script:Dest)
        $found | Should -Be @('the network controller settings of its cards could not be read on AZL-N1: the extension is not bound')
    }
    It 'two disks of one file name in two folders are a reason, with the name' {
        $disks = @(@{ Path = 'C:\ClusterStorage\Volume1\TWIN\disk.vhdx' }, @{ Path = 'C:\ClusterStorage\Volume1\TWIN\data\disk.vhdx' })
        $null = Add-HVEngVm -Name 'TWIN' -Disks $disks
        @(Get-MoveVMBlockers -Row (Get-HVEngRow -Name 'TWIN') -Target $script:Dest) |
            Should -Be @('two of its disks have the same file name (disk.vhdx): one folder cannot hold both')
    }
    It 'a parent disk that two disks share is not a clash, and it is listed once in the paths' {
        $parent = 'C:\ClusterStorage\Volume1\Golden\base.vhdx'
        $disks = @(@{ Path = 'C:\ClusterStorage\Volume1\KIDS\a.avhdx'; Parent = $parent },
            @{ Path = 'C:\ClusterStorage\Volume1\KIDS\b.avhdx'; Parent = $parent })
        $null = Add-HVEngVm -Name 'KIDS' -Disks $disks
        $row = Get-HVEngRow -Name 'KIDS'
        @(Get-MoveVMBlockers -Row $row -Target $script:Dest).Count | Should -Be 0
        @(Get-MoveRowPaths -Row $row).Count | Should -Be 3
    }
    It 'Hyper-V reports a backup running: the reason names what it reports, not "Operating normally"' {
        $vm = Add-HVEngVm -Name 'BUSY'
        $vm.OperationalStatus = @('Backing up')
        $vm.Status = 'Backing up'
        @(Get-MoveVMBlockers -Row (Get-HVEngRow -Name 'BUSY') -Target $script:Dest)[0] |
            Should -Be "Hyper-V reports 'Backing up' for it, not 'Operating normally': a backup, a merge or a move may be running"
    }
    It 'a VM whose files lie on the volume of Azure Local itself is treated as one of its own, by its files' {
        $dir = 'C:\ClusterStorage\Infrastructure_1'
        $null = Add-HVEngVm -Name 'CUSTOMER-LOOKING' -Dir $dir
        @(Get-MoveVMBlockers -Row (Get-HVEngRow -Name 'CUSTOMER-LOOKING') -Target $script:Dest)[0] |
            Should -BeLike "its files lie on C:\ClusterStorage\Infrastructure_1*Azure Local's own volume*"
    }
    It 'a VM with the name of a VM of Azure Local itself is treated as one, by its name' {
        $row = Get-HVEngRow -Name 'azl-old-arcbridge-control-plane-0-7f3c' -Where 'azl-n3'
        $row.platform | Should -BeTrue
        @(Get-MoveVMBlockers -Row $row -Target $script:Dest)[0] | Should -BeLike '*(by its name): such a VM is never moved or stopped by hand'
    }
    It 'a fixed MAC address that a VM on this server has is named; the static MACs of the VMs there are read by the target' {
        $mac = '00155D00DEAD'
        $null = Add-HVEngVm -Name 'LOCALCLASH' -Where 'host' -Cards @(New-HVMoveCard -Mac $mac)
        $null = Add-HVEngVm -Name 'REMOTECLASH' -Cards @(New-HVMoveCard -Mac '00-15-5d-00-de-ad')
        $row = Get-HVEngRow -Name 'REMOTECLASH'
        $where = @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() }
        $found = @(Get-MoveTwinBlockers -Row $row -Target (Get-HostMoveTarget -Cfg (New-HVCfg)) -Where $where)
        $found | Should -Be @("its card 'Network Adapter' has the fixed MAC address 00155D00DEAD, and LOCALCLASH on this server has it too")
    }
    It 'an id found on this server and on the node: both are named, nothing is moved' {
        $row = Get-HVEngRow -Name 'APP-WEB01'
        $web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
        $script:W.HostVMs = @($script:W.HostVMs) + $web.PSObject.Copy()
        $where = Find-MoveVM -Id "$($row.id)" -Nodes @((Get-HVEngNodes).Usable)
        @(Get-MoveTwinBlockers -Row $row -Target $script:Dest -Where $where)[0] | Should -BeLike 'its id is found on this server and AZL-N1*'
    }
}

Describe 'The pool under a thin volume, from the world to the blockers' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Node = Get-HVEngNodeRow 'azl-n1'
    }
    It 'a thin volume that shows 8 TB free over a pool with room for 1.1 TB: a move of 1.2 TB is refused, the sentence names the pool' {
        $thin = Use-ThinVolume
        $target = Get-NodeMoveTarget -Node $script:Node -Volume $thin -Nodes 3
        $row = [pscustomobject]@{ name = 'BIG'; id = [guid]::NewGuid().ToString(); running = $false; usedGB = 1200; memNeedGB = 8 }
        $found = @(Get-MoveRoomBlockers -Row $row -Target $target)
        $want = 'too little free space on AZL-N1: its disks need 1,270.0 GB; the storage pool that all volumes of the cluster share has room for 1,166.7 GB'
        $found | Should -Be @($want)
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'the same VM on a volume in a pool with room is no problem' {
        $thin = Use-ThinVolume -PoolGB 100000 -AllocatedGB 10000
        $target = Get-NodeMoveTarget -Node $script:Node -Volume $thin -Nodes 3
        $row = [pscustomobject]@{ name = 'BIG'; id = [guid]::NewGuid().ToString(); running = $false; usedGB = 1200; memNeedGB = 8 }
        @(Get-MoveRoomBlockers -Row $row -Target $target).Count | Should -Be 0
    }
    It 'a fixed volume in a pool that is 94 percent allocated: no reason, the volume is the limit' {
        Clear-HVMoveVolumes -W $script:W
        Add-HVMovePool -W $script:W -SizeGB 10000 -AllocatedGB 9400 -DiskGB 500
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Fixed1)' -Path 'C:\ClusterStorage\Fixed1' -SizeGB 3000 -FreeGB 2000
        $v = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]
        $v.Cluster = 'AZL-OLD'
        $target = Get-NodeMoveTarget -Node $script:Node -Volume $v -Nodes 3
        $row = [pscustomobject]@{ name = 'MID'; id = [guid]::NewGuid().ToString(); running = $false; usedGB = 500; memNeedGB = 8 }
        @(Get-MoveRoomBlockers -Row $row -Target $target).Count | Should -Be 0
        $target.Limit | Should -Be 'volume'
    }
    It 'a pool that cannot be read is a reason of its own, in the words of the design, and no move is judged fine on the strength of the volume alone' {
        $thin = Use-ThinVolume
        $script:W.Nodes['azl-n1.corp.example'].PoolCimThrow = "The pool service is stopped`nmore"
        $target = Get-NodeMoveTarget -Node $script:Node -Volume $thin -Nodes 3
        $row = [pscustomobject]@{ name = 'MID'; id = [guid]::NewGuid().ToString(); running = $false; usedGB = 500; memNeedGB = 8 }
        $found = @(Get-MoveRoomBlockers -Row $row -Target $target)
        $found | Should -Contain 'the storage pool of C:\ClusterStorage\T1 could not be read on AZL-N1: The pool service is stopped'
    }
    It 'the second of two VMs to one volume sees what the first one used: each read of the target is made again' {
        $thin = Use-ThinVolume -PoolGB 100000 -AllocatedGB 10000
        $row = [pscustomobject]@{ name = 'TB'; id = [guid]::NewGuid().ToString(); running = $false; usedGB = 3000; memNeedGB = 8 }
        @(Get-MoveRoomBlockers -Row $row -Target (Get-NodeMoveTarget -Node $script:Node -Volume $thin -Nodes 3)).Count | Should -Be 0
        $script:W.ClusterVolumes[0].FreeGB = 3000
        @(Get-MoveRoomBlockers -Row $row -Target (Get-NodeMoveTarget -Node $script:Node -Volume $thin -Nodes 3)).Count | Should -Be 1
    }
    It 'the room is read for the volume of the folder that is really used, not for the one that was chosen' {
        $v1 = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]; $v1.Cluster = 'AZL-OLD'
        $v2 = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[1]; $v2.Cluster = 'AZL-OLD'
        $row = [pscustomobject]@{ name = 'APP-WEB01'; id = [guid]::NewGuid().ToString(); cards = @() }
        $spot = Get-MoveFolder -Volume $v1 -Volumes @($v1, $v2) -Row $row -Origin @{ fromFolder = 'C:\ClusterStorage\Volume2\APP-WEB01' } -Fqdn ''
        $target = Get-NodeMoveTarget -Node $script:Node -Volume $spot.Volume -Nodes 3
        $target.Volume.Path | Should -Be 'C:\ClusterStorage\Volume2'
        $target.FreeGB | Should -Be 3000
        (Get-NodeMoveTarget -Node $script:Node -Volume $v1 -Nodes 3).FreeGB | Should -Be 2600
    }
}
