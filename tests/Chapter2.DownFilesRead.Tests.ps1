# Step 17 of chapter 2, task 17.2: which volumes the old servers have, and which server is believed (S-DOWN-44, S-DOWN-45). The two scripts that
# run on a server run here against stand-ins of the commands of Windows, whose answers have the shape of the real ones: a volume without a
# letter has a letter of the number 0, a shared volume stands among the volumes too, a partition names its volume by the path of Windows.
# No test reaches a server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What a command of the server answers. One that is named in $script:Fails writes an error and goes on, as the real ones do.
    function script:Get-ReadAnswer {
        param([string]$Name)
        if ($script:Fails -contains $Name) { Write-Error "$Name said no"; return }
        return $script:Node[$Name]
    }
    foreach ($name in 'Get-Cluster', 'Get-ClusterSharedVolume', 'Get-ClusterResource', 'Get-ClusterQuorum', 'Get-VirtualDisk', 'Get-Disk', 'Get-Partition',
        'Get-Volume', 'Get-SmbShare') {
        Set-Item -Path "function:script:$name" -Value ([scriptblock]::Create("[CmdletBinding()] param() Get-ReadAnswer '$name'"))
    }
    function script:Get-ClusterParameter {
        [CmdletBinding()] param([Parameter(ValueFromPipeline = $true)]$InputObject)
        process {
            if ($script:Fails -contains 'Get-ClusterParameter') { Write-Error 'Get-ClusterParameter said no'; return }
            [pscustomobject]@{ Name = 'DiskIdType'; Value = 5000 }
            [pscustomobject]@{ Name = 'DiskIdGuid'; Value = $InputObject.Id }
        }
    }
    function script:Get-CimInstance {
        [CmdletBinding()] param([string]$ClassName, [string]$Namespace)
        if ($ClassName -eq 'Win32_EncryptableVolume' -and $script:NoLocks) {
            $e = New-Object System.Exception 'Invalid namespace'
            $e | Add-Member -NotePropertyName NativeErrorCode -NotePropertyValue 'InvalidNamespace'
            throw $e
        }
        Get-ReadAnswer $ClassName
    }
    # Objects from texts with a bar between the values; the numbers among them are numbers.
    function script:New-ReadRows {
        param([string[]]$Names, [string[]]$Rows)
        foreach ($row in $Rows) {
            $values = $row -split '\|'; $one = [ordered]@{}
            for ($i = 0; $i -lt $Names.Count; $i++) {
                $one[$Names[$i]] = $values[$i]
                if ($values[$i] -match '\A\d+\z') { $one[$Names[$i]] = [long]$values[$i] }
            }
            [pscustomobject]$one
        }
    }
    # The volumes of the server AZL-N1: those of its boot disk, one on a cluster disk that is no shared volume, a data drive, a locked one, a drive for
    # discs, an empty reader for cards, and the shared volume.
    function script:New-ReadVolumes {
        $volumes = @(New-ReadRows 'Id', 'DriveLetter', 'FileSystem', 'FileSystemType', 'FileSystemLabel', 'DriveType', 'Size' @(
                'efi||FAT32|FAT32|SYSTEM|Fixed|209715200', 'win|C|NTFS|NTFS|OS|Fixed|429496729600', 'rec||NTFS|NTFS|Recovery|Fixed|734003200',
                'disk2|E|NTFS|NTFS|Scans|Fixed|1099511627776', 'tools|D|ReFS|ReFS|Tools|Fixed|1099511627776', 'lock|X||Unknown||Fixed|0',
                'disc|F||||CD-ROM|0', 'card|G||||Removable|0', 'shared1||CSVFS|CSVFS_ReFS|UserStorage_1|Fixed|2199023255552'))
        foreach ($one in $volumes) {
            if (-not $one.DriveLetter) { $one.DriveLetter = [char]0 }
            $one | Add-Member -NotePropertyName Path -NotePropertyValue "\\?\Volume{$($one.Id)}\"
        }
        return $volumes
    }
    # The partitions under them, each with its paths, and two that carry no volume.
    function script:New-ReadParts {
        $parts = @(New-ReadRows 'DiskNumber', 'GptType', 'Size', 'Id' @('0|{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}|209715200|efi',
                '0|{e3c9e316-0b5c-4db8-817d-f92df00215ae}|16777216|', '0|{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}|429496729600|win',
                '0|{de94bba4-06d1-4d40-a16a-bfd50179d6ac}|734003200|rec', '7|{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}|1099511627776|disk2',
                '5|{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}|1099511627776|tools', '5|{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}|1073741824|lock',
                '6|{0fc63daf-8483-4772-8e79-3d69d8477de4}|21474836480|'))
        foreach ($one in $parts) {
            $one | Add-Member -NotePropertyName AccessPaths -NotePropertyValue $null
            if ($one.Id) { $one.AccessPaths = @("Q:\", "\\?\Volume{$($one.Id)}\") }
        }
        return $parts
    }
    # The server AZL-N1: a boot disk, a shared volume, a cluster disk that is none, a data drive, and drives that no volume speaks for.
    function script:Set-ReadNode {
        $script:Fails = @(); $script:NoLocks = $false
        $disks = @(New-ReadRows 'Number', 'FriendlyName', 'Size', 'Guid', 'IsClustered', 'IsOffline' @('0|Boot mirror|480103981056|{b0}||',
                '1|Storage 1|2199023255552|{s1}|1|', '7|Storage 2|1099511627776|{S-2}|1|', '3|Old drive|1099511627776|{d3}||1',
                '4|New drive|1099511627776|||', '5|Data|2199023255552|{d5}||', '6|Other|32212254720|{d6}||'))
        $name = 'Cluster Virtual Disk (UserStorage_1)'
        $info = [pscustomobject]@{ FriendlyVolumeName = 'C:\ClusterStorage\UserStorage_1'; Partition = [pscustomobject]@{ Name = '\\?\Volume{shared1}\' } }
        $script:Node = @{ 'Get-Volume' = @(New-ReadVolumes); 'Get-Partition' = @(New-ReadParts); 'Get-Disk' = $disks
            'Get-Cluster' = [pscustomobject]@{ Name = 'AZL-OLD' }
            'Get-ClusterSharedVolume' = [pscustomobject]@{ Name = $name; State = 'Online'; OwnerNode = 'AZL-N1'; SharedVolumeInfo = @($info) }
            'Get-ClusterResource' = New-ReadRows 'Name', 'ResourceType', 'State', 'OwnerNode', 'Id' @("$name|Physical Disk|Online|AZL-N1|{s1}",
                'Cluster Disk 2|Physical Disk|Online|AZL-N1|s-2', 'Cluster IP Address|IP Address|Online|AZL-N1|')
            'Get-ClusterQuorum' = [pscustomobject]@{ QuorumResource = [pscustomobject]@{ Name = 'Cloud Witness' } }
            'Get-VirtualDisk' = New-ReadRows 'FriendlyName', 'OperationalStatus', 'Size' @('UserStorage_1|OK|2199023255552', 'Archive|Detached|549755813888')
            'Get-SmbShare' = New-ReadRows 'Name', 'Path', 'Special' @('ADMIN$|C:\Windows|1', 'ClusterStorage$|C:\ClusterStorage|', 'Scans|E:\Scans|')
            'Win32_BIOS' = [pscustomobject]@{ SerialNumber = 'ABC1231 ' }
            'Win32_EncryptableVolume' = New-ReadRows 'DeviceID', 'ProtectionStatus', 'EncryptionMethod' @('\\?\Volume{win}\|1|7',
                '\\?\Volume{tools}\|0|0', '\\?\Volume{rec}\|0|7') }
    }
    # The run of step 17 with these servers: 'name|tag|state|explained|in the new cluster'.
    function script:Set-ReadServers {
        param([string[]]$Rows = @('AZL-N1|ABC1231|Up||'))
        $script:Ctx = @{}; $down = Get-DownRun -Ctx $script:Ctx
        $down.Name = 'AZL-OLD'; $down.Node = 'AZL-N1.corp.example'; $down.Kind = '22H2'
        $down.Nodes = @($Rows | ForEach-Object {
                $c = $_ -split '\|'
                @{ Name = $c[0]; Fqdn = "$($c[0]).corp.example"; Tag = $c[1]; State = $c[2]; VMs = 0; Read = $true; Explained = $c[3]; InNew = [bool]$c[4] }
            })
    }
    function script:Get-PlaceKeys { param($All) return @($All.Places | ForEach-Object { "$($_.Key)$(if ($_.System) { " ($($_.System))" })" }) }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 17, task 17.2: which volumes the old servers have' {
    BeforeEach {
        Reset-HV
        Set-ReadNode
        Set-ReadServers
        $script:Asked = @(); $script:Other = @{}
        # A server that is named in $script:Other answers some commands in its own way.
        Mock Invoke-ChapterTwoOnServer {
            $script:Asked += ($Server -split '\.')[0]
            $was = $script:Node; $script:Node = $was.Clone()
            foreach ($key in @($script:Other["$Server"].Keys | Where-Object { $_ })) { $script:Node[$key] = $script:Other["$Server"][$key] }
            try { & ([scriptblock]::Create("$Script")) } finally { $script:Node = $was }
        }
    }

    # Given a server with a boot disk, a shared volume that also stands among its volumes, a cluster disk that is none, a data drive, a locked volume, a
    # drive for discs, an empty reader for cards, a drive that is offline, one without a partition, one of another system, and a virtual disk that
    # nobody can open; When its answers become places; Then each volume is one place, the disk stands first, and all the others are named, each with its
    # reason; So that no drive is left out in silence, and none is read twice; As measured by the places and by the two lists.
    It 'S-DOWN-45: each volume is one place, and a drive that cannot be read, or holds no volume, is named' {
        $map = Read-DownFileMap -Ctx $script:Ctx
        @($map.Unread).Count | Should -Be 0
        $all = Get-DownFilePlaces -Map $map
        Get-PlaceKeys $all | Should -Be @('disk:\\?\Volume{disk2}\', 'shared:C:\ClusterStorage\UserStorage_1',
            'local:AZL-N1:\\?\Volume{efi}\ (the start partition (EFI))', 'local:AZL-N1:\\?\Volume{win}\',
            'local:AZL-N1:\\?\Volume{rec}\ (the recovery partition)', 'local:AZL-N1:\\?\Volume{tools}\')
        @($all.Places | ForEach-Object { $_.Root }) | Should -Be @('\\?\E:\', '\\?\C:\ClusterStorage\UserStorage_1\', '\\?\Volume{efi}\', '\\?\C:\',
            '\\?\Volume{rec}\', '\\?\D:\')
        $all.Unread | Should -Be @('the virtual disk Archive (512.0 GB): no server can open it now (it is detached)',
            'X: of AZL-N1: Windows knows no file system on it (locked by its encryption, never formatted, or of another system)',
            'drive 3 of AZL-N1 (Old drive, 1,024.0 GB): it is offline')
        $all.Out | Should -Be @('drive 4 of AZL-N1 (New drive, 1,024.0 GB): it holds no partition',
            'a partition of 20.0 GB on drive 6 of AZL-N1: Windows names no volume on it', 'C:\Windows of AZL-N1: the Windows folder itself')
        $system = @($all.Places | Where-Object { $_.Root -eq '\\?\C:\' })[0]
        @($system.Leave) | Should -Be @('Windows', 'ClusterStorage\UserStorage_1')
        @($map.Nodes[0].Seen.Shares | ForEach-Object { "$($_.Name)=$($_.Path)" }) | Should -Be @('Scans=E:\Scans')
        @($map.Nodes[0].Seen.Locks) | Should -Be @('\\?\Volume{win}\', '\\?\Volume{rec}\')
    }

    # Given the same server, of which one command after the other fails; When it is read; Then a command that names volumes, disks or the cluster ends its
    # read with its words, file shares that were not read are told apart, and so is the encryption, while a server without the part of Windows for
    # encryption has no encrypted volume; So that a list with a hole in it never passes for the whole; As measured by what is told as not read.
    It 'S-DOWN-45: a command that fails is told, and never makes a shorter list' {
        foreach ($name in 'Get-ClusterSharedVolume', 'Get-ClusterResource', 'Get-ClusterParameter', 'Get-ClusterQuorum', 'Get-VirtualDisk') {
            $script:Fails = @($name)
            $map = Read-DownFileMap -Ctx $script:Ctx
            $map.Unread | Should -Be @("the shared volumes and the cluster disks: they were not read (AZL-N1: $name said no)") -Because $name
            $map.Cluster | Should -BeNullOrEmpty
        }
        foreach ($name in 'Get-Disk', 'Get-Partition', 'Get-Volume', 'Win32_BIOS') {
            $script:Fails = @($name)
            $map = Read-DownFileMap -Ctx $script:Ctx
            $map.Unread | Should -Be @("AZL-N1: its drives were not read ($name said no)") -Because $name
            @($map.Nodes).Count | Should -Be 0
        }
        $script:Fails = @('Get-SmbShare', 'Win32_EncryptableVolume')
        $map = Read-DownFileMap -Ctx $script:Ctx
        $map.Unread | Should -Be @('AZL-N1: its file shares were not read (Get-SmbShare said no)')
        "$($map.Nodes[0].Seen.LocksWhy)" | Should -Be 'Win32_EncryptableVolume said no'
        $script:Fails = @(); $script:NoLocks = $true
        $seen = (Read-DownFileMap -Ctx $script:Ctx).Nodes[0].Seen
        "$(@($seen.Locks).Count)|$($seen.LocksWhy)" | Should -Be '0|'
    }

    # Given a cluster disk whose volume its owner does not show, one whose owner was not read, a shared volume that is not online and one without a folder,
    # the disk with the history of the cluster, and the one that holds its vote; When the answers become places; Then the first four are told as not
    # read, the history is a part of the system, and of the vote only the folder of the cluster is; So that a disk that nobody could look into is
    # never passed over; As
    # measured by the places and by what is told as not read.
    It 'S-DOWN-45: a cluster disk without a volume, and a shared volume that is not online, are told as not read' {
        $more = New-ReadRows 'Name', 'ResourceType', 'State', 'OwnerNode', 'Id' @('Cluster Disk 5|Physical Disk|Online|AZL-N1|{s-9}',
            'Cluster Disk 6|Physical Disk|Failed|AZL-N1|{s-9}', 'Cluster Disk 7|Physical Disk|Online|AZL-N2|{s-9}',
            'Cluster Virtual Disk (ClusterPerformanceHistory)|Physical Disk|Online|AZL-N1|{d5}')
        $script:Node['Get-ClusterResource'] = @($script:Node['Get-ClusterResource']) + @($more)
        $script:Node['Get-ClusterQuorum'] = [pscustomobject]@{ QuorumResource = [pscustomobject]@{ Name = 'Cluster Disk 2' } }
        $script:Node['Get-ClusterSharedVolume'] = @($script:Node['Get-ClusterSharedVolume']) + @(
            [pscustomobject]@{ Name = 'Cluster Virtual Disk (Lost)'; State = 'Offline'; OwnerNode = 'AZL-N1'; SharedVolumeInfo = @() },
            [pscustomobject]@{ Name = 'Cluster Virtual Disk (Bare)'; State = 'Online'; OwnerNode = 'AZL-N1'; SharedVolumeInfo = @() })
        $all = Get-DownFilePlaces -Map (Read-DownFileMap -Ctx $script:Ctx)
        @($all.Unread | Select-Object -First 5) | Should -Be @('the cluster disk Cluster Disk 5: no volume of it was found on its owner AZL-N1',
            "the cluster disk Cluster Disk 6: its state is 'Failed'", "the cluster disk Cluster Disk 7: its owner 'AZL-N2' was not read",
            "the shared volume Cluster Virtual Disk (Lost): its state is 'Offline'",
            'the shared volume Cluster Virtual Disk (Bare): the cluster names no folder of it')
        $history = @($all.Places | Where-Object { $_.System -eq 'the performance history of the cluster' })
        "$($history.Count) $($history[0].Key) $($history[0].Whole)" | Should -Be '2 disk:\\?\Volume{tools}\ True' -Because 'it holds two volumes'
        $vote = @($all.Places | Where-Object { $_.Name -eq 'Cluster Disk 2' })[0]
        'Cluster\0.hive' -match $vote.Own | Should -BeTrue
        'Scans\old.tar' -match $vote.Own | Should -BeFalse
        @($all.Places | Where-Object { $_.Key -like 'local:*tools*' }).Count | Should -Be 0 -Because 'the disk is read once, as a cluster disk'
    }

    # Given two servers that both show a volume of which one has the partition, and one that both show without a partition, on a cluster that Azure
    # deployed; When the answers become places; Then each of the two is read once, the folders and the volume of the system of Azure Local are the
    # system's own, and a virtual disk in that volume is still a file of a person; So that no volume is counted twice and none is lost; As measured
    # by the places.
    It 'S-DOWN-45: a volume that two servers show is read once, and the volume of the system of Azure Local is known' {
        Set-ReadServers -Rows 'AZL-N1|ABC1231|Up||', 'AZL-N2|ABC1232|Up||'
        (Get-DownRun -Ctx $script:Ctx).Kind = 'azure'
        $script:Node['Get-ClusterSharedVolume'].SharedVolumeInfo[0].FriendlyVolumeName = 'C:\ClusterStorage\Infrastructure_1'
        $volumes = @($script:Node['Get-Volume'] | Where-Object { 'win', 'tools' -contains $_.Id }) + @(
            [pscustomobject]@{ Id = 'far'; DriveLetter = [char]0; FileSystem = 'NTFS'; FileSystemType = 'NTFS'; FileSystemLabel = 'Far'; DriveType = 'Fixed'
                Size = [long]1GB; Path = '\\?\Volume{far}\' })
        $script:Node['Get-Volume'] = $volumes
        $parts = $script:Node['Get-Partition']
        $script:Other['AZL-N2.corp.example'] = @{ 'Win32_BIOS' = [pscustomobject]@{ SerialNumber = 'ABC1232' }
            'Get-Partition' = @($parts | Where-Object { $_.Id -ne 'tools' }); 'Get-Volume' = @($volumes | Select-Object *) }
        @($script:Other['AZL-N2.corp.example']['Get-Volume'])[0].Path = '\\?\Volume{win2}\'
        $all = Get-DownFilePlaces -Map (Read-DownFileMap -Ctx $script:Ctx)
        @(Get-PlaceKeys $all | Where-Object { $_ -like 'local:*' }) | Should -Be @('local:AZL-N1:\\?\Volume{win}\', 'local:AZL-N1:\\?\Volume{tools}\',
            'local:AZL-N1:\\?\Volume{far}\', 'local:AZL-N2:\\?\Volume{win2}\')
        $shared = @($all.Places | Where-Object { $_.Kind -eq 'shared' })[0]
        "$($shared.Whole) $($shared.System)|$('Moc\bridge.vhdx' -match $shared.Picks)" | Should -Be 'True |True'
        @($shared.At | ForEach-Object { $_.Name }) | Should -Be @('AZL-N1', 'AZL-N2')
        $drive = @($all.Places | Where-Object { $_.Key -like '*{win}*' })[0]
        "$('CloudDeployment\x' -match $drive.Own) $('Temp\x' -match $drive.Own)" | Should -Be 'True False'
    }

    # Given an old server that answers as a node of the new cluster, one that answers with another service tag, one that is silent without a reason, one
    # whose silence is explained, and one that is a node of the new cluster by now; When the volumes are read; Then nothing of the first two is
    # believed, those two and the silent one are told as not read, the other two are named as not looked at, and the last three are never asked;
    # So that no answer of a wrong server passes for that of an old one; As measured by the lists and by the servers that were asked.
    It 'S-DOWN-44: a wrong server is not believed, a silent one is told, and a node of the new cluster is never asked' {
        Set-ReadServers -Rows 'AZL-N1|ABC1231|Up||', 'AZL-N2|ABC1232|Up||', 'OLD-N1|ABC1233|Paused||', 'OLD-N2|ABC1232|Down||',
            'OLD-N3|ABC1233|Down|a person said that it was sold.|', 'AZL-N3|ABC1233|Down|its tag is on a node of the new cluster|1'
        $script:Other['AZL-N1.corp.example'] = @{ 'Get-Cluster' = [pscustomobject]@{ Name = 'AZL-NEW' } }
        $script:Other['AZL-N2.corp.example'] = @{ 'Win32_BIOS' = [pscustomobject]@{ SerialNumber = 'ABC1232' } }
        $map = Read-DownFileMap -Ctx $script:Ctx
        @($map.Nodes | ForEach-Object { $_.Name }) | Should -Be @('AZL-N2')
        "$($map.Cluster.Name)" | Should -Be 'AZL-OLD' -Because 'the second server speaks for the cluster'
        $map.Unread | Should -Be @('OLD-N2: it does not answer, so its own drives were not read',
            "AZL-N1: its drives were not read (it is a server of the cluster 'AZL-NEW', not of AZL-OLD)",
            'OLD-N1: its drives were not read (its name reaches the server with the service tag ABC1231, not ABC1233)')
        $map.Out | Should -Be @('OLD-N3: a person said that it was sold', 'AZL-N3: it is a node of the new cluster now, so it is not asked')
        $script:Asked | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N1', 'AZL-N2', 'OLD-N1')
        Set-ReadServers -Rows 'AZL-N3|ABC1233|Up||1'
        $none = Read-DownFileMap -Ctx $script:Ctx
        $none.Unread | Should -Be @('task 17.1 named no server of the old cluster that can be read',
            'the shared volumes and the cluster disks: they were not read (no server of the old cluster answers)')
    }
}
