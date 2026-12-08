# The stand-in world of phase 5 (Move VMs), part 6: the storage of the cluster over CIM (virtual disks, the pool, its disks), the shared
# volumes (also the one of Azure Local itself and one that is offline), and the reads of this server and of the nodes (processor,
# build, services, links in a folder). Three tests read the world with the product's own readers (Get-NodePoolRoom, Get-ClusterVolumes,
# Get-ClusterStorageHealth) to show that the shapes fit.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the virtual disks, the pool and its disks over CIM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Space = 'root\Microsoft\Windows\Storage'
    }
    It 'every node lists a fixed virtual disk for each shared volume, named as the volume names it' {
        $disks = @(Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_VirtualDisk)
        @($disks | ForEach-Object { $_.FriendlyName } | Sort-Object) | Should -Be @('Vol1', 'Vol2')
        @($disks | ForEach-Object { $_.ProvisioningType } | Sort-Object -Unique) | Should -Be @(2)
        $disks[0].HealthStatus | Should -Be 0
        @(Get-CimInstance -ComputerName 'azl-n3.corp.example' -Namespace $script:Space -ClassName MSFT_VirtualDisk).Count | Should -Be 2
    }
    It 'a thin volume has allocated what it uses; its footprint on the pool is three times that, a three way mirror' {
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Thin1' -SizeGB 4000 -FreeGB 1000 -Thin
        $vd = @(Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_VirtualDisk | Where-Object { $_.FriendlyName -eq 'Thin1' })[0]
        $vd.ProvisioningType | Should -Be 1
        $vd.AllocatedSize | Should -Be ([int64](3000GB))
        $vd.FootprintOnPool | Should -Be ([int64](9000GB))
        $vd.NumberOfDataCopies | Should -Be 3
        $vd.ResiliencySettingName | Should -Be 'Mirror'
    }
    It '-FootprintRatio 1.5 is a parity disk with one data copy; -Disk names the virtual disk when the volume name holds none' {
        Add-HVMoveVolume -W $script:W -Name 'Volume without parentheses' -Path 'C:\ClusterStorage\P1' -Thin -FootprintRatio 1.5 -Disk 'Parity1'
        $vd = Get-HVMoveVDisk -W $script:W -Node 'azl-n2' -Name 'Parity1'
        $vd.NumberOfDataCopies | Should -Be 1
        $vd.ResiliencySettingName | Should -Be 'Parity'
        Add-HVMoveVolume -W $script:W -Name 'No disk at all' -Path 'C:\ClusterStorage\P2'
        @($script:W.Nodes[$script:N1].VDisks).Count | Should -Be 3
    }
    It 'the pool: size, allocated, the alert thresholds, and a journal disk that is bigger than a capacity disk' {
        Add-HVMovePool -W $script:W -SizeGB 10000 -AllocatedGB 4000 -Alert @(60, 80) -DiskGB 1000 -DiskCount 3
        $pool = @(Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_StoragePool)
        $pool.Count | Should -Be 1
        $pool[0].Size | Should -Be ([int64](10000GB))
        $pool[0].AllocatedSize | Should -Be ([int64](4000GB))
        @($pool[0].ThinProvisioningAlertThresholds) | Should -Be @(60, 80)
        $pool[0].IsPrimordial | Should -BeFalse
        $disks = @(Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_PhysicalDisk)
        $disks.Count | Should -Be 4
        @($disks | Where-Object { $_.Usage -eq 5 }).Count | Should -Be 1
        ($disks | Where-Object { $_.Usage -eq 5 }).Size | Should -BeGreaterThan (($disks | Where-Object { $_.Usage -ne 5 } | Select-Object -First 1).Size)
    }
    It 'Get-CimAssociatedInstance goes from a virtual disk to its pool and from the pool to its physical disks' {
        $vd = @(Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_VirtualDisk)[0]
        $pool = @(Get-CimAssociatedInstance -InputObject $vd -ResultClassName MSFT_StoragePool)
        $pool.Count | Should -Be 1
        $pool[0].FriendlyName | Should -Be 'S2D on AZL-OLD'
        @(Get-CimAssociatedInstance -InputObject $pool[0] -ResultClassName MSFT_PhysicalDisk).Count | Should -Be 5
    }
    It 'a pool for one node only, and a second pool with -Append; the PoolName of a virtual disk picks its pool' {
        Add-HVMovePool -W $script:W -Node 'azl-n2' -Name 'Second' -Append
        @($script:W.Nodes[$script:N1].Pools).Count | Should -Be 1
        @($script:W.Nodes['azl-n2.corp.example'].Pools).Count | Should -Be 2
        $vd = @(Get-CimInstance -ComputerName 'azl-n2.corp.example' -Namespace $script:Space -ClassName MSFT_VirtualDisk)[0]
        @(Get-CimAssociatedInstance -InputObject $vd -ResultClassName MSFT_StoragePool).Count | Should -Be 2
        $script:W.Nodes['azl-n2.corp.example'].VDisks[0].PoolName = 'Second'
        $vd = @(Get-CimInstance -ComputerName 'azl-n2.corp.example' -Namespace $script:Space -ClassName MSFT_VirtualDisk)[0]
        @(Get-CimAssociatedInstance -InputObject $vd -ResultClassName MSFT_StoragePool)[0].FriendlyName | Should -Be 'Second'
    }
    It 'VDiskCimThrow, PoolCimThrow and StorageCimThrow make those reads throw, per node' {
        $script:W.Nodes[$script:N1].PoolCimThrow = 'the pool cannot be read'
        $vd = @(Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_VirtualDisk)[0]
        { Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_StoragePool } | Should -Throw '*pool cannot be read*'
        { Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_PhysicalDisk } | Should -Throw '*pool cannot be read*'
        { Get-CimAssociatedInstance -InputObject $vd -ResultClassName MSFT_StoragePool } | Should -Throw '*pool cannot be read*'
        @(Get-CimInstance -ComputerName 'azl-n2.corp.example' -Namespace $script:Space -ClassName MSFT_StoragePool).Count | Should -Be 1
        $script:W.Nodes[$script:N1].VDiskCimThrow = 'the virtual disks cannot be read'
        { Get-CimInstance -ComputerName $script:N1 -Namespace $script:Space -ClassName MSFT_VirtualDisk } | Should -Throw '*virtual disks cannot*'
        $script:W.StorageCimThrow = $true
        { Get-CimInstance -ComputerName 'azl-n3.corp.example' -Namespace $script:Space -ClassName MSFT_VirtualDisk } | Should -Throw '*no storage namespace*'
    }
}

Describe 'the health of a virtual disk' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'the health read of phase 3 sees a healthy storage by default' {
        $h = Get-ClusterStorageHealth -Fqdn $script:N1
        $h.known | Should -BeTrue
        $h.virtualDisks | Should -Be 2
        @($h.unhealthy).Count | Should -Be 0
    }
    It 'a status on the virtual disk of the node, or on the old table of the world, makes it unhealthy' {
        (Get-HVMoveVDisk -W $script:W -Node $script:N1 -Name 'Vol2').HealthStatus = 1
        @((Get-ClusterStorageHealth -Fqdn $script:N1).unhealthy) | Should -Be @('Vol2')
        @((Get-ClusterStorageHealth -Fqdn 'azl-n2.corp.example').unhealthy).Count | Should -Be 0
        $script:W.VDisks[0].HealthStatus = 2
        @((Get-ClusterStorageHealth -Fqdn 'azl-n2.corp.example').unhealthy) | Should -Be @('Vol1')
        $script:W.VDisks = @($script:W.VDisks) + [pscustomobject]@{ FriendlyName = 'Extra'; HealthStatus = 1 }
        (Get-ClusterStorageHealth -Fqdn 'azl-n3.corp.example').virtualDisks | Should -Be 3
    }
    It 'a read that throws leaves the health unknown' {
        $script:W.Nodes[$script:N1].VDiskCimThrow = 'no answer'
        (Get-ClusterStorageHealth -Fqdn $script:N1).known | Should -BeFalse
    }
}

Describe 'the room of a volume as the product reads it' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'a fixed volume has the room of its file system' {
        $vol = @(Get-ClusterVolumes -Cluster 'AZL-OLD' | Where-Object { $_.Disk -eq 'Vol1' })[0]
        $room = Get-NodePoolRoom -Fqdn $script:N1 -Volume $vol -Nodes 3
        $room.Known | Should -BeTrue
        $room.FreeGB | Should -Be 2600
        $room.Thin | Should -BeFalse
    }
    It 'a thin volume that shows 2 TB free over a pool with little room is limited by the pool' {
        Add-HVMovePool -W $script:W -SizeGB 7000 -AllocatedGB 6000 -DiskGB 100 -DiskCount 4
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Thin1' -SizeGB 4000 -FreeGB 2000 -Thin
        $vol = @(Get-ClusterVolumes -Cluster 'AZL-OLD' | Where-Object { $_.Disk -eq 'Thin1' })[0]
        $room = Get-NodePoolRoom -Fqdn $script:N1 -Volume $vol -Nodes 3
        $room.Known | Should -BeTrue
        $room.Thin | Should -BeTrue
        $room.Limit | Should -Be 'pool'
        $room.FreeGB | Should -BeLessThan 300
        $room.AlertPct | Should -Be 70
    }
    It 'a virtual disk of an unknown type, and a pool that cannot be read, are not known' {
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Odd1)' -Path 'C:\ClusterStorage\Odd1'
        (Get-HVMoveVDisk -W $script:W -Node $script:N1 -Name 'Odd1').ProvisioningType = 0
        $vol = @(Get-ClusterVolumes -Cluster 'AZL-OLD' | Where-Object { $_.Disk -eq 'Odd1' })[0]
        (Get-NodePoolRoom -Fqdn $script:N1 -Volume $vol -Nodes 3).Known | Should -BeFalse
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Thin2)' -Path 'C:\ClusterStorage\Thin2' -Thin
        $script:W.Nodes[$script:N1].PoolCimThrow = 'no pool'
        $thin = @(Get-ClusterVolumes -Cluster 'AZL-OLD' | Where-Object { $_.Disk -eq 'Thin2' })[0]
        $room = Get-NodePoolRoom -Fqdn $script:N1 -Volume $thin -Nodes 3
        $room.Known | Should -BeFalse
        $room.Why | Should -Match 'no pool'
    }
}

Describe 'the shared volumes' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'the volume of Azure Local itself is listed as a volume whose path ends in Infrastructure_1' {
        Add-HVMoveInfraVolume -W $script:W
        $infra = @(Get-ClusterVolumes -Cluster 'AZL-OLD' | Where-Object { $_.Infra })
        $infra.Count | Should -Be 1
        $infra[0].Path | Should -Be 'C:\ClusterStorage\Infrastructure_1'
        $infra[0].Disk | Should -Be 'Infrastructure_1'
        @(Get-CimInstance -ComputerName 'azl-n1.corp.example' -Namespace 'root\Microsoft\Windows\Storage' -ClassName MSFT_VirtualDisk |
            Where-Object { $_.FriendlyName -eq 'Infrastructure_1' }).Count | Should -Be 1
    }
    It 'a VM can have its files on that volume, and the folder is there on every node' {
        Add-HVMoveInfraVolume -W $script:W
        $vm = New-HVMoveVm -Name 'arcbridge01' -Dir 'C:\ClusterStorage\Infrastructure_1'
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        Test-Path -LiteralPath '\\azl-n3.corp.example\C$\ClusterStorage\Infrastructure_1' | Should -BeTrue
        @(Get-ChildItem -LiteralPath '\\azl-n2.corp.example\C$\ClusterStorage\Infrastructure_1\arcbridge01').Count | Should -Be 1
    }
    It 'a volume that is not Online has no SharedVolumeInfo, and the product reads it without a path' {
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Down1)' -Path 'C:\ClusterStorage\Down1' -State 'Offline'
        $raw = @(Get-ClusterSharedVolume -Cluster 'AZL-OLD' | Where-Object { $_.Name -match 'Down1' })[0]
        $raw.State | Should -Be 'Offline'
        $raw.SharedVolumeInfo | Should -BeNullOrEmpty
        $own = @(Get-ClusterVolumes -Cluster 'AZL-OLD' | Where-Object { $_.Disk -eq 'Down1' })[0]
        $own.Path | Should -Be ''
        $own.FreeGB | Should -BeNullOrEmpty
    }
    It 'Clear-HVMoveVolumes takes every volume and every virtual disk away' {
        Clear-HVMoveVolumes -W $script:W
        @(Get-ClusterSharedVolume -Cluster 'AZL-OLD').Count | Should -Be 0
        @($script:W.Nodes['azl-n1.corp.example'].VDisks).Count | Should -Be 0
        Add-HVMoveInfraVolume -W $script:W
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (UserStorage_1)' -Path 'C:\ClusterStorage\UserStorage_1' -FreeGB 500 -SizeGB 1000
        @(Get-ClusterVolumes -Cluster 'AZL-OLD').Count | Should -Be 2
    }
}

Describe 'the processor, the build, the services and the folders that are links' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'this server and a node answer Win32_Processor with maker and description; the product reads both' {
        $mine = Get-MoveProcessor -Fqdn ''
        $mine.Vendor | Should -Be 'GenuineIntel'
        $mine.Id | Should -Be 'Intel64 Family 6 Model 143 Stepping 8'
        $node = Get-MoveProcessor -Fqdn $script:N1
        $node.Id | Should -Be 'Intel64 Family 6 Model 85 Stepping 7'
        $script:W.Nodes[$script:N1].Cap.Vendor = 'AuthenticAMD'
        (Get-MoveProcessor -Fqdn $script:N1).Vendor | Should -Be 'AuthenticAMD'
    }
    It 'HostCimFails and CimFails (class -> text) make one read of this server or of a node throw' {
        $script:W.HostCimFails['Win32_Processor'] = 'WMI is not available'
        (Get-MoveProcessor -Fqdn '').Why | Should -Match 'WMI is not available'
        $script:W.Nodes[$script:N1].CimFails = @{ Win32_Processor = 'access denied' }
        (Get-MoveProcessor -Fqdn $script:N1).Why | Should -Match 'access denied'
        (Get-MoveProcessor -Fqdn 'azl-n2.corp.example').Why | Should -Be ''
        (Get-NodeFreeMemoryGB -Fqdn $script:N1).Why | Should -Be ''
    }
    It 'the build of this server is the build of the nodes (no gap); HostBuild and Cap.Build make a gap' {
        (Get-MoveHostBuild) | Should -Be '25398'
        Get-MoveBuildGap -Nodes @([pscustomobject]@{ Name = 'AZL-N1'; Facts = @{ Build = '25398' } }) | Should -BeNullOrEmpty
        $script:W.HostBuild = '20348'
        (Get-MoveHostBuild) | Should -Be '20348'
        $gap = Get-MoveBuildGap -Nodes @([pscustomobject]@{ Name = 'AZL-N1'; Facts = @{ Build = '25398' } })
        $gap.Here | Should -Be '20348'
        $script:W.HostCimFails['Win32_OperatingSystem'] = 'cannot read'
        Get-MoveHostBuild | Should -Be ''
    }
    It 'the cloud layer service: present on a node, absent, or unread when only that read fails' {
        $script:W.Nodes[$script:N1].Wssd = $true
        (Get-NodeArcAgent -Fqdn $script:N1).State | Should -Be 'yes'
        (Get-NodeArcAgent -Fqdn 'azl-n2.corp.example').State | Should -Be 'no'
        $script:W.Nodes['azl-n2.corp.example'].CimFails = @{ Win32_Service = 'The RPC server is unavailable' }
        $agent = Get-NodeArcAgent -Fqdn 'azl-n2.corp.example'
        $agent.State | Should -Be 'unread'
        $agent.Why | Should -Match 'RPC'
        (Get-NodeFreeMemoryGB -Fqdn 'azl-n2.corp.example').Why | Should -Be ''
    }
    It 'a folder that the node lists in Links is a reparse point; a file is not' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\Elsewhere\inner' -Files @('x.vhdx')
        $script:W.Nodes[$script:N1].Links = @('c:\clusterstorage\volume1\elsewhere')
        $items = @(Get-ChildItem -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1" -Force | Where-Object { $_.Name -eq 'Elsewhere' })
        ([int]$items[0].Attributes -band [int][System.IO.FileAttributes]::ReparsePoint) | Should -Not -Be 0
        $plain = @(Get-ChildItem -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1" -Force | Where-Object { $_.Name -eq 'APP-WEB01' })
        ([int]$plain[0].Attributes -band [int][System.IO.FileAttributes]::ReparsePoint) | Should -Be 0
        $file = @(Get-ChildItem -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1\APP-WEB01" -Force)[0]
        $file.PSIsContainer | Should -BeFalse
        ([int]$file.Attributes -band [int][System.IO.FileAttributes]::ReparsePoint) | Should -Be 0
    }
    It 'the product reads what is left in a folder through the share: names of files at any depth, and none for an empty folder' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n2' -Path 'C:\ClusterStorage\Volume2\Left\deep\er' -Files @('a.vhdx', 'b.avhdx')
        Set-HVMoveFolder -W $script:W -Where 'azl-n2' -Path 'C:\ClusterStorage\Volume2\Empty'
        $left = Get-NodeFolderFiles -Fqdn 'azl-n2.corp.example' -Path 'C:\ClusterStorage\Volume2\Left'
        $left.State | Should -Be 'files'
        @($left.Files | Sort-Object) | Should -Be @('a.vhdx', 'b.avhdx')
        (Get-NodeFolderFiles -Fqdn 'azl-n2.corp.example' -Path 'C:\ClusterStorage\Volume2\Empty').State | Should -Be 'empty'
        (Get-NodeFolderFiles -Fqdn 'azl-n2.corp.example' -Path 'C:\ClusterStorage\Volume2\Gone').State | Should -Be 'none'
        $script:W.Nodes['azl-n2.corp.example'].ShareFails = 'Access is denied'
        (Get-NodeFolderFiles -Fqdn 'azl-n2.corp.example' -Path 'C:\ClusterStorage\Volume2\Left').State | Should -Be 'unread'
    }
}
