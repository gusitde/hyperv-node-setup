# Phase 5, the storage pool under a shared volume (Move/Pool.ps1): a thin volume can show more free space than its pool has, and every
# volume of the cluster takes its room from one pool. Read over CIM on a node, read only, never throws. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # A thin volume T1 (size 10000 GB, 2000 GB used, so 8000 GB free) of a pool that has -Room GB left after its repair reserve.
    function script:Use-ThinWorld {
        param([double]$PoolGB = 20000, [double]$AllocatedGB = 15000, [double]$DiskGB = 500, $Alert = @(70), [double]$Ratio = 3)
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB $PoolGB -AllocatedGB $AllocatedGB -DiskGB $DiskGB -Alert $Alert
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (T1)' -Path 'C:\ClusterStorage\T1' -SizeGB 10000 -FreeGB 8000 -Thin -FootprintRatio $Ratio
    }
    function script:Get-Room {
        param([int]$Nodes = 3, [string]$Node = 'azl-n1.corp.example')
        $volume = @(Get-ClusterVolumes -Cluster 'AZL-OLD') | Select-Object -First 1
        return (Get-NodePoolRoom -Fqdn $Node -Volume $volume -Nodes $Nodes)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-NodePoolRoom: a fixed volume' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'its room is the free space of the volume, the limit is the volume, and the pool is not even looked at' {
        $v = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]
        $r = Get-NodePoolRoom -Fqdn 'azl-n1.corp.example' -Volume $v -Nodes 3
        $r.Known | Should -BeTrue
        $r.Thin | Should -BeFalse
        $r.FreeGB | Should -Be 2600
        $r.Limit | Should -Be 'volume'
        $r.Why | Should -Be ''
        Get-HVCallCount 'Get-CimAssociatedInstance' | Should -Be 0
    }
    It 'a fixed volume in a pool that is 94 percent allocated is no problem for the volume' {
        Add-HVMovePool -W $script:W -SizeGB 10000 -AllocatedGB 9400 -DiskGB 500
        $r = Get-NodePoolRoom -Fqdn 'azl-n1.corp.example' -Volume (@(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]) -Nodes 3
        $r.Known | Should -BeTrue
        $r.FreeGB | Should -Be 2600
        $r.Limit | Should -Be 'volume'
    }
}

Describe 'Get-NodePoolRoom: a thin volume' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'a pool with room to spare: the volume is the limit and its free space is the room' {
        Use-ThinWorld -PoolGB 100000 -AllocatedGB 10000
        $r = Get-Room
        $r.Known | Should -BeTrue
        $r.Thin | Should -BeTrue
        $r.FreeGB | Should -Be 8000
        $r.Limit | Should -Be 'volume'
        $r.FsFreeGB | Should -Be 8000
        $r.Ratio | Should -Be 3
    }
    It 'a volume that shows 8000 GB free over a pool with 3500 GB of room: the pool is the limit, divided by what a GB takes in the pool' {
        Use-ThinWorld
        $r = Get-Room
        $r.Known | Should -BeTrue
        $r.Limit | Should -Be 'pool'
        $r.PoolRoomGB | Should -Be 3500
        $r.FsFreeGB | Should -Be 8000
        $r.FreeGB | Should -Be 1166.7
        $r.Ratio | Should -Be 3
    }
    It 'the reserve is the largest capacity disk times the servers of the cluster, at most four; a journal disk is no capacity disk' {
        Use-ThinWorld -PoolGB 20000 -AllocatedGB 15000 -DiskGB 500
        (Get-Room -Nodes 1).PoolRoomGB | Should -Be 4500
        (Get-Room -Nodes 2).PoolRoomGB | Should -Be 4000
        (Get-Room -Nodes 4).PoolRoomGB | Should -Be 3000
        (Get-Room -Nodes 6).PoolRoomGB | Should -Be 3000
        (Get-Room -Nodes 0).PoolRoomGB | Should -Be 4500
    }
    It 'a mirror takes at least as many GB of the pool as it has copies, even when the footprint shows less' {
        Use-ThinWorld
        $disk = Get-HVMoveVDisk -W $script:W -Node 'azl-n1' -Name 'T1'
        $disk.FootprintOnPool = [int64]($disk.AllocatedSize * 1.5)
        (Get-Room).Ratio | Should -Be 3
    }
    It 'a ratio that the footprint shows, above the number of copies, is taken as it is' {
        Use-ThinWorld
        $disk = Get-HVMoveVDisk -W $script:W -Node 'azl-n1' -Name 'T1'
        $disk.FootprintOnPool = [int64]($disk.AllocatedSize * 4)
        $r = Get-Room
        $r.Ratio | Should -Be 4
        $r.FreeGB | Should -Be 875
    }
    It 'a volume that is not mirrored (one copy) takes the ratio of its footprint' {
        Use-ThinWorld -Ratio 1.5
        $r = Get-Room
        $r.Ratio | Should -Be 1.5
        $r.FreeGB | Should -Be 2333.3
    }
    It 'the alert line: the lowest threshold of the pool (70 when it lists none) and the room of a volume below that line' {
        Use-ThinWorld -PoolGB 30000 -AllocatedGB 12000 -Alert @(80, 60)
        $r = Get-Room
        $r.AlertPct | Should -Be 60
        $r.AlertRoomGB | Should -Be 2000
        Use-ThinWorld -PoolGB 30000 -AllocatedGB 12000 -Alert @()
        $again = Get-Room
        $again.AlertPct | Should -Be 70
        $again.AlertRoomGB | Should -Be 3000
    }
    It 'a pool already past its alert line has less than nothing below it' {
        Use-ThinWorld -PoolGB 20000 -AllocatedGB 15000
        (Get-Room).AlertRoomGB | Should -BeLessThan 0
    }
    It 'the pool that is the primordial one is not the pool of the volume' {
        Use-ThinWorld -PoolGB 100000 -AllocatedGB 10000
        $pools = @($script:W.Nodes['azl-n1.corp.example'].Pools)
        $primordial = $pools[0].PSObject.Copy()
        $primordial.IsPrimordial = $true
        $primordial.FriendlyName = 'Primordial'
        $script:W.Nodes['azl-n1.corp.example'].Pools = @($primordial) + $pools
        (Get-Room).Known | Should -BeTrue
    }
    It 'reads only, over CIM on the node, and puts no name into a query' {
        Use-ThinWorld
        Clear-HVEngCalls
        $null = Get-Room
        Get-HVChangeCalls | Should -HaveCount 0
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $Filter }
    }
}

Describe 'Get-NodePoolRoom: what could not be read is not known' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        Use-ThinWorld
    }
    It 'a volume that is not Online shows no free space: not known, and it says why' {
        $off = @{ Name = 'x'; Disk = 'T1'; FreeGB = $null; SizeGB = $null; Path = '' }
        $r = Get-NodePoolRoom -Fqdn 'azl-n1.corp.example' -Volume $off -Nodes 3
        $r.Known | Should -BeFalse
        $r.Why | Should -BeLike '*no free space*Online*'
    }
    It 'no virtual disk of that name: not known' {
        $v = @{ Name = 'x'; Disk = 'Nobody'; FreeGB = 100; SizeGB = 200; Path = 'C:\x' }
        $r = Get-NodePoolRoom -Fqdn 'azl-n1.corp.example' -Volume $v -Nodes 3
        $r.Known | Should -BeFalse
        $r.Why | Should -BeLike '0 virtual disks are named Nobody*'
    }
    It 'two virtual disks of that name: not known (exactly one is required)' {
        $node = $script:W.Nodes['azl-n1.corp.example']
        $node.VDisks = @($node.VDisks) + $node.VDisks[0].PSObject.Copy()
        $r = Get-Room
        $r.Known | Should -BeFalse
        $r.Why | Should -BeLike '2 virtual disks are named T1*'
    }
    It 'a name for the virtual disk that is empty (the resource name holds none): not known' {
        $v = @{ Name = 'Volume1'; Disk = ''; FreeGB = 100; SizeGB = 200; Path = 'C:\x' }
        (Get-NodePoolRoom -Fqdn 'azl-n1.corp.example' -Volume $v -Nodes 3).Known | Should -BeFalse
    }
    It 'a provisioning type that is neither thin nor fixed counts as not read' {
        $disk = Get-HVMoveVDisk -W $script:W -Node 'azl-n1' -Name 'T1'
        $disk.ProvisioningType = 0
        $r = Get-Room
        $r.Known | Should -BeFalse
        $r.Why | Should -BeLike '*neither thin nor fixed (provisioning type 0)*'
        $disk.ProvisioningType = 3
        (Get-Room).Known | Should -BeFalse
    }
    It 'a thin disk that shows no allocated size: not known' {
        $disk = Get-HVMoveVDisk -W $script:W -Node 'azl-n1' -Name 'T1'
        $disk.AllocatedSize = 0
        $r = Get-Room
        $r.Known | Should -BeFalse
        $r.Why | Should -BeLike '*no allocated size*'
    }
    It 'no pool at all, and a pool that cannot be read: not known, with the first line of the error' {
        $script:W.Nodes['azl-n1.corp.example'].Pools = @()
        (Get-Room).Why | Should -BeLike '*0 storage pools*'
        Add-HVMovePool -W $script:W -SizeGB 20000 -AllocatedGB 15000 -DiskGB 500
        $script:W.Nodes['azl-n1.corp.example'].PoolCimThrow = "The pool service is stopped`nmore"
        $r = Get-Room
        $r.Known | Should -BeFalse
        $r.Why | Should -Be 'The pool service is stopped'
    }
    It 'a pool with no capacity disk: not known' {
        $pool = $script:W.Nodes['azl-n1.corp.example'].Pools[0]
        $pool.TestDisks = @($pool.TestDisks | Where-Object { [int]$_.Usage -eq 5 })
        $r = Get-Room
        $r.Known | Should -BeFalse
        $r.Why | Should -BeLike '*lists no capacity disk*'
    }
    It 'the virtual disks that cannot be read at all: not known, and Get-NodePoolRoom never throws' {
        $script:W.Nodes['azl-n1.corp.example'].VDiskCimThrow = 'access denied'
        { Get-Room } | Should -Not -Throw
        (Get-Room).Why | Should -Be 'access denied'
    }
    It 'a node that is asked is the node of the volume: another node shows its own pool' {
        $script:W.Nodes['azl-n2.corp.example'].Pools = @()
        (Get-Room -Node 'azl-n2.corp.example').Known | Should -BeFalse
        (Get-Room -Node 'azl-n1.corp.example').Known | Should -BeTrue
    }
}
