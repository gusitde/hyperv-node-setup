# Step 16 of chapter 2, task 16.7 for real: the storage after a join (S-ADD-20, S-ADD-27 to S-ADD-31). The task waits until the storage is
# at rest and says which volumes would be lost with one server. Read on two real systems on 23 December 2026; the volumes that no
# real system showed stand here. No test reaches a server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:New-RestVolume {
        param([string]$Name, [string]$Health = 'Healthy', [int]$Copies = 2, [int]$Loss = 1, [string]$Spread = 'StorageScaleUnit')
        return @{ Name = $Name; Health = $Health; Kind = 'Mirror'; Copies = $Copies; Loss = $Loss; Spread = $Spread; Path = "C:\ClusterStorage\$Name"
            Used = [long]107374182400 }
    }
    function script:New-RestLook {
        param([int]$Jobs = 0, [int]$Nodes = 2, [object[]]$Volumes = @((New-RestVolume 'UserStorage_1'), (New-RestVolume 'UserStorage_2')))
        $list = @(1..$Nodes | ForEach-Object { @{ Name = "RUN-N$_"; State = 'Up' } })
        return @{ Nodes = $list; Volumes = $Volumes; Pool = 'SU1_Pool'; Free = [long]1099511627776; Jobs = $Jobs }
    }
    # Runs the task alone, for a cluster that task 16.1 has read; the looks of the world come one after the other, the last one stays.
    function script:Invoke-RestRun {
        param([object[]]$Looks, [string]$JoinedAt = '')
        $global:HVRest.Looks = $Looks
        $step = New-ChapterTwoRealStep16x7 -Data @{ Id = '16.7'; Name = 'Storage'; What = @('w'); Why = @('y'); Command = 'c'; Reads = 'r' }
        $ctx = @{ Cluster = @{ Name = 'AZL-RUN'; Node = 'RUN-N1' }; JoinedAt = $JoinedAt }
        $flow = Invoke-FlowSteps -Title 't' -Steps @($step) -Ctx $ctx
        return @{ Row = @($flow.Rows)[0]; Ctx = $ctx }
    }
    function script:Get-RestText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVRest -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16, task 16.7: the storage after a join' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVRest = @{ Looks = @(); Reads = 0; Slept = 0; Vms = @{ 'RUN-N1' = @(@{ Name = 'APP-VM-01'; On = @('UserStorage_1') })
                'RUN-N2' = @(@{ Name = 'APP-VM-02'; On = @('UserStorage_2', 'UserStorage_1') }) } }
        Mock Start-Sleep { $global:HVRest.Slept += $Seconds }
        Mock Get-JoinStorage {
            $look = $global:HVRest.Looks[[math]::Min($global:HVRest.Reads, $global:HVRest.Looks.Count - 1)]
            $global:HVRest.Reads++
            if ($look -is [string]) { throw $look }
            return $look
        }
        Mock Get-JoinVmDisks {
            if ($global:HVRest.Vms[$Node] -is [string]) { throw "$($global:HVRest.Vms[$Node])" }
            return $global:HVRest.Vms[$Node]
        }
    }

    # Given a first look without a storage job, a later one with jobs, and one healthy volume whose copies lie in one server; When
    # task 16.7 waits; Then it goes on after the first quiet look, ends after two quiet looks in a row some minutes apart, and names that
    # volume NOT PROTECTED with its VMs and the room that a new one needs; So that nobody takes VMs for safe while they are not; As
    # measured by the number of looks and the waits between them, the row, the line and what is kept for the next join.
    It 'S-ADD-20: the wait ends after two quiet looks in a row, and a volume that is lost with one server is named with its VMs' {
        $volumes = @((New-RestVolume 'UserStorage_1' -Spread 'PhysicalDisk'), (New-RestVolume 'UserStorage_2'))
        $run = Invoke-RestRun -Looks (New-RestLook -Volumes $volumes), (New-RestLook -Volumes $volumes -Jobs 2), (New-RestLook -Volumes $volumes)
        $global:HVRest.Reads | Should -Be 4
        $global:HVRest.Slept | Should -Be 900
        $run.Row.Result | Should -Be 'GAPS'
        $run.Row.Detail | Should -Be '2 of 3 lines are OK; MISSING: Q-3'
        $text = Get-RestText
        $text | Should -Match ('FAIL Q-3 MISSING: UserStorage_1 is NOT PROTECTED AGAINST THE LOSS OF A SERVER \(on it: APP-VM-01, APP-VM-02; a new volume ' +
            'with 2 copies takes at least 200 GB of the pool\)\. The pool has 1\.00 TB free\. Make a new volume')
        $text | Should -Not -Match 'UserStorage_2 is NOT PROTECTED'
        @($run.Ctx.JoinStorage.Volumes | Where-Object { $_.Open -eq 'server' } | ForEach-Object { $_.Name }) | Should -Be @('UserStorage_1')
    }

    # Given a volume that is not healthy, a cluster that names no volume, and a storage whose jobs never end; When the task waits; Then
    # none of them reads as at rest, the wait ends after its hours, and the lines say it; So that no other node is paused into a storage
    # that still works; As measured by the lines and the time that was waited.
    It 'S-ADD-27: a sick volume, no volume at all, and jobs that never end are never rest' {
        $sick = New-RestLook -Volumes @((New-RestVolume 'UserStorage_1' -Health 'Warning'))
        (Invoke-RestRun -Looks $sick).Row.Detail | Should -Be '1 of 3 lines are OK; MISSING: Q-1, Q-2'
        $global:HVRest.Slept | Should -Be (12 * 3600 - 300)
        Get-RestText | Should -Match 'FAIL Q-1 MISSING: after 12 hours it is not at rest: 0 storage job\(s\) run; UserStorage_1 warning\. Pause and restart no'
        $global:HVRest.Reads = 0
        $none = Invoke-RestRun -Looks (New-RestLook -Volumes @())
        $none.Row.Detail | Should -Be '0 of 3 lines are OK; MISSING: Q-1; NOT CHECKED: Q-2, Q-3'
        $global:HVRest.Reads = 0
        (Invoke-RestRun -Looks (New-RestLook -Jobs 1)).Row.Detail | Should -Be '2 of 3 lines are OK; MISSING: Q-1'
    }

    # Given a server that joined five minutes ago and a storage that is still quiet; When the task waits; Then the looks of the first
    # quarter of an hour do not count; So that the work that begins later is not missed; As measured by the number of looks.
    It 'S-ADD-28: right after a join a quiet storage is not taken for rest' {
        Mock Get-JoinRestLeft { [math]::Max(0, 10 - $global:HVRest.Slept / 60) }
        $run = Invoke-RestRun -Looks (New-RestLook) -JoinedAt '2026-12-20T10:00:00Z'
        $global:HVRest.Reads | Should -Be 4
        $run.Row.Result | Should -Be 'OK'
        Get-RestText | Should -Match 'INFO The server joined less than 15 minutes ago: the storage is judged after that\.'
    }

    # Given looks that fail; When they are fewer than six in a row; Then the wait goes on; and at six the task fails with the reason;
    # Given a node whose VMs cannot be read; Then the line of the volume names that node; So that a short break ends nothing, and a VM
    # that was not seen is not kept back; As measured by the rows and the lines.
    It 'S-ADD-29: a look that fails is no end and no rest, and VMs that were not read are said' {
        (Invoke-RestRun -Looks 'The connection was closed.', (New-RestLook)).Row.Result | Should -Be 'OK'
        Get-RestText | Should -Match 'WARN The storage could not be read \(The connection was closed\.\)\. It is read again\.'
        $global:HVRest.Reads = 0
        $five = @('The connection was closed.') * 5
        (Invoke-RestRun -Looks ($five + @((New-RestLook)) + $five + @((New-RestLook)))).Row.Result | Should -Be 'OK' -Because 'a good look starts the count anew'
        $global:HVRest.Reads = 0
        $bad = Invoke-RestRun -Looks 'The connection was closed.'
        $bad.Row.Result | Should -Be 'FAIL'
        $bad.Row.Detail | Should -Match 'the storage could not be read 6 times in a row: The connection was closed\.'
        $global:HVRest.Reads = 0
        $global:HVRest.Vms['RUN-N2'] = 'Access is denied.'
        $null = Invoke-RestRun -Looks (New-RestLook -Volumes @((New-RestVolume 'UserStorage_1' -Copies 1 -Loss 0)))
        Get-RestText | Should -Match 'on it: APP-VM-01; .*the VMs of these nodes were not read: RUN-N2: Access is denied\.'
    }

    # Given three servers and a volume with two copies on different servers; When the volumes are judged; Then Q-3 reads OK and Q-4 names
    # the volume; and Given one server alone; Then every volume is named, with the advice for that; and Given two servers; Then there is
    # no line Q-4; So that a finding fits the size of the cluster; As measured by the lines.
    It 'S-ADD-30: what a volume must stand fits the number of servers' {
        $three = @((New-RestVolume 'UserStorage_1'), (New-RestVolume 'UserStorage_2' -Copies 3 -Loss 2))
        (Invoke-RestRun -Looks (New-RestLook -Nodes 3 -Volumes $three)).Row.Detail | Should -Be '3 of 4 lines are OK; MISSING: Q-4'
        Get-RestText | Should -Match 'FAIL Q-4 MISSING: these do not: UserStorage_1\.'
        $global:HVRest.Reads = 0
        $one = New-RestLook -Nodes 1 -Volumes @((New-RestVolume 'UserStorage_1' -Spread 'PhysicalDisk'))
        (Invoke-RestRun -Looks $one).Row.Detail | Should -Be '2 of 3 lines are OK; MISSING: Q-3'
        Get-RestText | Should -Match 'The cluster has one server: every volume is lost with it\.'
        $global:HVRest.Reads = 0
        (Invoke-RestRun -Looks (New-RestLook)).Row.Detail | Should -Be '3 of 3 lines are OK'
    }
}

Describe 'Step 16, task 16.7: what the reads give back from a node' {
    # Given a node of a cluster with a mirrored volume that was renamed on one side, a volume made of two tiers of which one keeps
    # its copies in one server, and a volume without a folder; When the storage and the VMs are read there; Then each volume has its
    # own folder and use, the weakest tier speaks for the tiered one, a volume without a folder has no use, a finished job does not
    # count, and a VM is on every volume that holds a disk of it; So that no volume is judged by the words of another; As measured by
    # what the two reads give back.
    It 'S-ADD-31: each volume gets its own folder, the weakest tier speaks, and a VM is on every volume that holds its disks' {
        function Get-ClusterNode { [CmdletBinding()] param() foreach ($n in 'RUN-N2', 'RUN-N1') { [pscustomobject]@{ Name = $n; State = 'Up' } } }
        function Get-ClusterSharedVolume { [CmdletBinding()] param()
            foreach ($n in 1, 2) {
                $part = [pscustomobject]@{ UsedSpace = [long]($n * 1GB) }
                $info = [pscustomobject]@{ FriendlyVolumeName = "C:\ClusterStorage\Folder_$n"; Partition = $part }
                [pscustomobject]@{ Name = "CSV $n"; Key = "id-$n"; SharedVolumeInfo = @($info) }
            } }
        function Get-ClusterParameter { [CmdletBinding()] param([Parameter(ValueFromPipeline)]$InputObject, [string]$Name)
            process { if ($Name -eq 'VirtualDiskId') { [pscustomobject]@{ Value = $InputObject.Key } } } }
        function New-ReadDisk { param([string]$Name, [string]$Id, [string]$Spread = 'StorageScaleUnit', [int]$Copies = 2, [int]$Loss = 1)
            [pscustomobject]@{ FriendlyName = $Name; ObjectId = "{1}\\RUN\VD:{$Id}"; HealthStatus = 'Healthy'; ResiliencySettingName = 'Mirror'
                NumberOfDataCopies = $Copies; PhysicalDiskRedundancy = $Loss; FaultDomainAwareness = $Spread } }
        function Get-VirtualDisk { [CmdletBinding()] param()
            New-ReadDisk 'Renamed' 'id-2'; New-ReadDisk 'Tiered' 'id-1' '' 0 0; New-ReadDisk 'History' 'id-9' }
        function Get-StorageTier { [CmdletBinding()] param($VirtualDisk)
            New-ReadDisk 'fast' 'x' 'StorageScaleUnit' 3 2; New-ReadDisk 'slow' 'x' 'PhysicalDisk' 2 1 }
        function Get-StoragePool { [CmdletBinding()] param([bool]$IsPrimordial)
            [pscustomobject]@{ FriendlyName = 'SU1_Pool'; Size = 10TB; AllocatedSize = 4TB } }
        function Get-StorageJob { [CmdletBinding()] param() foreach ($s in 'Completed', 'Running', 'Suspended') { [pscustomobject]@{ JobState = $s } } }
        function Get-VM { [CmdletBinding()] param() foreach ($n in 'APP-VM-01', 'APP-VM-02') { [pscustomobject]@{ Name = $n } } }
        function Get-VMHardDiskDrive { [CmdletBinding()] param($VM)
            $at = @('C:\ClusterStorage\Folder_1\a.vhdx', 'c:\clusterstorage\Folder_2\b.vhdx', 'C:\ClusterStorage\Folder_1\c.vhdx')
            if ($VM.Name -eq 'APP-VM-02') { $at = @('D:\VMs\d.vhdx', '') }
            foreach ($path in $at) { [pscustomobject]@{ Path = $path } } }
        $look = & $script:JoinStorageScript
        @($look.Nodes | ForEach-Object { $_.Name }) | Should -Be @('RUN-N1', 'RUN-N2')
        @($look.Volumes | ForEach-Object { "$($_.Name)|$($_.Path)|$($_.Used)|$($_.Copies)|$($_.Loss)|$($_.Spread)" }) | Should -Be @(
            'Renamed|C:\ClusterStorage\Folder_2|2147483648|2|1|StorageScaleUnit', 'Tiered|C:\ClusterStorage\Folder_1|1073741824|2|1|PhysicalDisk',
            'History|||2|1|StorageScaleUnit')
        "$($look.Jobs) $($look.Pool) $($look.Free)" | Should -Be "2 SU1_Pool $([long]6TB)"
        @(& $script:JoinVmDisksScript | ForEach-Object { "$($_.Name): $($_.On -join ',')" }) | Should -Be @('APP-VM-01: Folder_1,Folder_2', 'APP-VM-02: ')
    }
}
