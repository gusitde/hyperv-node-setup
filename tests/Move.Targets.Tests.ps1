# Phase 5, the destination of a move read now (Move/Targets.ps1): this server and a node with a shared volume. What could not be read
# is kept with the first line of its error, so that a blocker that needs it stops the move; a volume is read again each time, so that
# the second of two VMs sees what the first one used. All reads: no changing command ever runs. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'New-MoveTarget, Add-MoveUnread and Invoke-MoveRead' {
    It 'New-MoveTarget: the table with its defaults; versions and rows without empty items' {
        $t = New-MoveTarget -Side 'cluster' -Label 'AZL-N1' -Fqdn 'azl-n1.corp.example' -Versions @('9.0', '', '10.0') -FreeGB 100 -FreeMemoryGB 32 `
            -Rows @($null, [pscustomobject]@{ id = 'x' })
        $t.Side | Should -Be 'cluster'
        $t.Label | Should -Be 'AZL-N1'
        $t.Fqdn | Should -Be 'azl-n1.corp.example'
        $t.Versions | Should -Be @('9.0', '10.0')
        $t.FreeGB | Should -Be 100
        $t.FreeMemoryGB | Should -Be 32
        @($t.Rows).Count | Should -Be 1
        $t.Switches | Should -BeNullOrEmpty
        $t.Chosen | Should -BeOfType [hashtable]
        $t.Wishes | Should -BeOfType [hashtable]
        $t.Limit | Should -Be 'volume'
        $t.Jobs | Should -Be 0
        $t.NoRepair | Should -Be ''
        @($t.Unread).Count + @($t.Stops).Count + @($t.Unhealthy).Count | Should -Be 0
    }
    It 'Add-MoveUnread keeps what, why and only; Invoke-MoveRead gives the value of a read that works and notes nothing' {
        $t = New-MoveTarget -Side 'host' -Label 'HV' -Fqdn '' -Versions @() -FreeGB $null -FreeMemoryGB $null -Rows @()
        Add-MoveUnread -Target $t -What 'the free memory' -Why 'denied' -Only 'running'
        $t.Unread[0].What | Should -Be 'the free memory'
        $t.Unread[0].Why | Should -Be 'denied'
        $t.Unread[0].Only | Should -Be 'running'
        Invoke-MoveRead -Target $t -What 'a number' -Read { 42 } | Should -Be 42
        @($t.Unread).Count | Should -Be 1
    }
    It 'Invoke-MoveRead: a read that throws returns nothing and is noted with the first line of the error' {
        $t = New-MoveTarget -Side 'host' -Label 'HV' -Fqdn '' -Versions @() -FreeGB $null -FreeMemoryGB $null -Rows @()
        Invoke-MoveRead -Target $t -What 'the list' -Read { throw "RPC unavailable`nsecond line" } | Should -BeNullOrEmpty
        $t.Unread.Count | Should -Be 1
        $t.Unread[0].What | Should -Be 'the list'
        $t.Unread[0].Why | Should -Be 'RPC unavailable'
        $t.Unread[0].Only | Should -Be ''
    }
    It 'Get-HostMoveSwitch: the switch of the settings when this server has it, else its only switch, else none' {
        Get-HostMoveSwitch -Cfg ([pscustomobject]@{ SwitchName = 'ExtSwitch' }) -Have @('Other', 'ExtSwitch') | Should -Be 'ExtSwitch'
        Get-HostMoveSwitch -Cfg ([pscustomobject]@{ SwitchName = 'Gone' }) -Have @('Only') | Should -Be 'Only'
        Get-HostMoveSwitch -Cfg ([pscustomobject]@{ SwitchName = 'Gone' }) -Have @('A', 'B') | Should -Be ''
        Get-HostMoveSwitch -Cfg ([pscustomobject]@{ SwitchName = 'Gone' }) -Have @() | Should -Be ''
    }
}

Describe 'Get-HostMoveTarget: this server as the destination, read now' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Cfg = New-HVCfg
    }
    It 'versions, free space of the data volume, free memory, the VMs here with their fixed MACs, and the switches' {
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        $t.Side | Should -Be 'host'
        $t.Label | Should -Be 'HV-NODE-01'
        $t.Fqdn | Should -Be ''
        $t.Versions | Should -Contain '10.0'
        $t.FreeGB | Should -Be ([math]::Round([double](Get-Volume -DriveLetter 'V').SizeRemaining / 1GB, 1))
        $t.FreeMemoryGB | Should -Be 128
        @($t.Rows).name | Should -Be @('VM01')
        $t.Switches | Should -Be @('ExtSwitch')
        $t.Switch | Should -Be 'ExtSwitch'
        @($t.Unread).Count | Should -Be 0
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'the fixed MAC addresses of the VMs here are in the rows (a twin check by MAC needs them)' {
        $null = Add-HVEngVm -Name 'LOCAL' -Where 'host' -Cards @(New-HVMoveCard -Mac '00155D0000AA')
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        (@($t.Rows) | Where-Object { $_.name -eq 'LOCAL' }).macs | Should -Be @('00155D0000AA')
    }
    It 'versions that Hyper-V does not name are an unread fact, in Hyper-V own words: it named none' {
        Mock Get-VMHostSupportedVersion { @() }
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        @($t.Versions).Count | Should -Be 0
        $t.Unread[0].What | Should -Be 'the configuration versions it runs'
        $t.Unread[0].Why | Should -Be 'Hyper-V named none'
    }
    It 'versions that cannot be read: the first line of the error' {
        Mock Get-VMHostSupportedVersion { throw "The Hyper-V service does not answer`nmore" }
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        $t.Unread.Count | Should -Be 1
        $t.Unread[0].Why | Should -Be 'The Hyper-V service does not answer'
    }
    It 'a data volume that cannot be read: the free space is unread, with the drive letter named' {
        Mock Get-Volume { throw 'no such volume' }
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        $t.FreeGB | Should -BeNullOrEmpty
        $t.Unread[0].What | Should -Be 'the free space of the data volume V:'
        $t.Unread[0].Why | Should -Be 'no such volume'
    }
    It 'a memory that cannot be read is unread and only a running VM needs it' {
        $script:W.HostCimFails = @{ Win32_OperatingSystem = 'access denied' }
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        $t.FreeMemoryGB | Should -BeNullOrEmpty
        $u = @($t.Unread | Where-Object { $_.What -eq 'the free memory' })
        $u.Count | Should -Be 1
        $u[0].Why | Should -Be 'access denied'
        $u[0].Only | Should -Be 'running'
    }
    It 'a list of VMs that cannot be read is unread; the other facts are still read' {
        Mock Get-MoveNames { throw 'the VM service does not answer' }
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        @($t.Rows).Count | Should -Be 0
        $t.Unread[0].What | Should -Be 'the list of its VMs'
        $t.Unread[0].Why | Should -Be 'the VM service does not answer'
        $t.FreeMemoryGB | Should -Be 128
    }
    It 'switches that cannot be read: the switches are not known ($null, never an empty list) and there is no switch chosen for a card' {
        Mock Get-VMSwitch { throw 'no switch service' }
        $t = Get-HostMoveTarget -Cfg $script:Cfg
        $t.Switches | Should -BeNullOrEmpty
        $null -eq $t.Switches | Should -BeTrue
        $t.Unread[0].What | Should -Be 'its virtual switches'
        $t.Switch | Should -Be ''
    }
}

Describe 'Read-MoveVolumeNow and Get-MoveVolumeNow: a volume read again' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:V1 = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]
        $script:V1.Cluster = 'AZL-OLD'
    }
    It 'a volume with no cluster name is taken as it is' {
        $v = @{ Name = 'x'; Path = 'C:\x' }
        (Read-MoveVolumeNow -Volume $v).Volume | Should -Be $v
        Get-MoveVolumeNow -Volume $v | Should -Be $v
    }
    It 'a volume of the cluster: read again by its name, any case, with the cluster name kept and the figures of now' {
        $script:W.ClusterVolumes[0].FreeGB = 1000
        $script:V1.Name = $script:V1.Name.ToUpper()
        $r = Read-MoveVolumeNow -Volume $script:V1
        $r.Why | Should -Be ''
        $r.Volume.FreeGB | Should -Be 1000
        $r.Volume.Cluster | Should -Be 'AZL-OLD'
        $r.Volume.Path | Should -Be 'C:\ClusterStorage\Volume1'
        Get-MoveVolumeNow -Volume $script:V1 | Should -Not -BeNullOrEmpty
    }
    It 'a volume that the cluster does not list any more: no volume and a reason' {
        $script:W.ClusterVolumes = @($script:W.ClusterVolumes | Where-Object { $_.Path -ne 'C:\ClusterStorage\Volume1' })
        $r = Read-MoveVolumeNow -Volume $script:V1
        $r.Volume | Should -BeNullOrEmpty
        $r.Why | Should -Be 'the cluster does not list it now'
        Get-MoveVolumeNow -Volume $script:V1 | Should -BeNullOrEmpty
    }
    It 'a list that cannot be read: no volume and the first line of the error' {
        $script:W.ClusterReadFails = "The cluster does not answer`nmore"
        $r = Read-MoveVolumeNow -Volume $script:V1
        $r.Volume | Should -BeNullOrEmpty
        $r.Why | Should -Be 'The cluster does not answer'
    }
}

Describe 'Get-NodeMoveTarget and Set-NodeTargetVolume: a node with a volume, read now' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Node = Get-HVEngNodeRow 'azl-n1'
        $script:V1 = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]
        $script:V1.Cluster = 'AZL-OLD'
    }
    It 'the facts of the node and of the volume: versions, switches, free space, memory, the VMs there with their MACs, the storage healthy' {
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $t.Side | Should -Be 'cluster'
        $t.Label | Should -Be 'AZL-N1'
        $t.Fqdn | Should -Be 'azl-n1.corp.example'
        $t.Versions | Should -Contain '10.0'
        $t.Switches | Should -Be @('ExtSwitch')
        $t.FreeGB | Should -Be 2600
        $t.VolumeFreeGB | Should -Be 2600
        $t.Limit | Should -Be 'volume'
        $t.Thin | Should -BeFalse
        $t.Volume.Path | Should -Be 'C:\ClusterStorage\Volume1'
        $t.FreeMemoryGB | Should -Be 96
        @($t.Rows).name | Should -Be @('APP-WEB01', 'APP-SQL01')
        @($t.Rows[0].macs).Count | Should -Be 1
        @($t.Unhealthy).Count | Should -Be 0
        $t.Jobs | Should -Be 0
        @($t.Unread).Count + @($t.Stops).Count | Should -Be 0
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'a virtual disk of the cluster that is not healthy is named, and storage jobs are counted' {
        $script:W.VDisks = @([pscustomobject]@{ FriendlyName = 'Vol2'; HealthStatus = 1 })
        $script:W.StorageJobs = @([pscustomobject]@{ JobState = 4 }, [pscustomobject]@{ JobState = 7 })
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $t.Unhealthy | Should -Be @('Vol2')
        $t.Jobs | Should -Be 1
    }
    It 'the volume is read again each time: the second move sees what the first one used' {
        (Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3).FreeGB | Should -Be 2600
        $script:W.ClusterVolumes[0].FreeGB = 2100
        (Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3).FreeGB | Should -Be 2100
    }
    It 'a thin volume: the room is the smaller of the volume and its pool, and the pool figures are kept' {
        Clear-HVMoveVolumes -W $script:W
        Add-HVMovePool -W $script:W -SizeGB 20000 -AllocatedGB 15000 -DiskGB 500
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (T1)' -Path 'C:\ClusterStorage\T1' -SizeGB 10000 -FreeGB 8000 -Thin
        $thin = @(Get-ClusterVolumes -Cluster 'AZL-OLD')[0]
        $thin.Cluster = 'AZL-OLD'
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $thin -Nodes 3
        $t.Limit | Should -Be 'pool'
        $t.Thin | Should -BeTrue
        $t.FreeGB | Should -Be 1166.7
        $t.VolumeFreeGB | Should -Be 8000
        $t.PoolRoomGB | Should -Be 3500
        $t.AlertPct | Should -Be 70
        $t.AlertRoomGB | Should -BeLessThan 0
    }
    It 'a volume that is not Online now is a stop, in one sentence, and the room is not known' {
        $script:W.ClusterVolumes[0].State = 'Offline'
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $t.Stops | Should -Be @('the volume C:\ClusterStorage\Volume1 is Offline now, not Online')
        $t.FreeGB | Should -BeNullOrEmpty
    }
    It 'a volume that the cluster does not list now, and a pool that cannot be read: each an unread fact with its first line' {
        $script:W.ClusterVolumes = @($script:W.ClusterVolumes | Where-Object { $_.Path -ne 'C:\ClusterStorage\Volume1' })
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $t.Unread[0].What | Should -Be 'the volume C:\ClusterStorage\Volume1'
        $t.Unread[0].Why | Should -Be 'the cluster does not list it now'
        $script:W.ClusterVolumes = @(@{ Name = 'Cluster Virtual Disk (Vol1)'; Path = 'C:\ClusterStorage\Volume1'; State = 'Online'
                FreeGB = 2600; SizeGB = 9000 })
        $script:W.Nodes['azl-n1.corp.example'].VDiskCimThrow = "The pool service is stopped`nmore"
        $again = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $pool = @($again.Unread | Where-Object { $_.What -like 'the storage pool of*' })
        $pool.Count | Should -Be 1
        $pool[0].What | Should -Be 'the storage pool of C:\ClusterStorage\Volume1'
        $pool[0].Why | Should -Be 'The pool service is stopped'
    }
    It 'versions that the node did not name when phase 5 started: an unread fact' {
        $script:Node.Facts.Versions = @()
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $t.Unread[0].What | Should -Be 'the configuration versions it runs'
        $t.Unread[0].Why | Should -Be 'it named none when phase 5 started'
    }
    It 'a memory and a list of VMs that cannot be read: unread, with the first line, the memory only for a running VM' {
        $script:W.Nodes['azl-n1.corp.example'].CimFails = @{ Win32_OperatingSystem = "Access denied`nmore" }
        Mock Get-MoveNames { throw 'the VM list is gone' }
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $mem = @($t.Unread | Where-Object { $_.What -eq 'the free memory' })[0]
        $mem.Why | Should -Be 'Access denied'
        $mem.Only | Should -Be 'running'
        $list = @($t.Unread | Where-Object { $_.What -eq 'the list of its VMs' })[0]
        $list.Why | Should -Be 'the VM list is gone'
    }
    It 'the health of the storage that cannot be read: unread, with the first line of the error' {
        $script:W.Nodes['azl-n1.corp.example'].VDiskCimThrow = "The storage service does not answer`nmore"
        $t = Get-NodeMoveTarget -Node $script:Node -Volume $script:V1 -Nodes 3
        $health = @($t.Unread | Where-Object { $_.What -eq "the health of the cluster's storage" })
        $health.Count | Should -Be 1
        $health[0].Why | Should -Be 'The storage service does not answer'
    }
}
