# Making the chosen place the data volume (Set-DataTarget), and the check right before the change (Assert-TargetStillSafe).
# The stand-in server reacts: the world shows the result. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage: Set-DataTarget by kind of place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'volume: Set-Partition gives the letter, only when it differs; nothing else is called' {
        Set-HVStorage 'volume'
        $t = @(Get-HVCands | Where-Object Key -eq 'D:')[0]
        Set-DataTarget -Cfg (New-HVCfg) -Target $t
        Should -Invoke Set-Partition -Times 1 -Exactly -ParameterFilter { $NewDriveLetter -eq 'V' -and $DiskNumber -eq 1 -and $PartitionNumber -eq 2 }
        Get-HVCallCount 'New-Partition' | Should -Be 0
        Get-HVCallCount 'Format-Volume' | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 0
    }
    It 'volume: the world shows V: with the data of D:, and D: is gone' {
        Set-HVStorage 'volume'
        $t = @(Get-HVCands | Where-Object Key -eq 'D:')[0]
        Set-DataTarget -Cfg (New-HVCfg) -Target $t
        $global:HVWorld.Volumes.ContainsKey('V') | Should -BeTrue
        $global:HVWorld.Volumes.ContainsKey('D') | Should -BeFalse
        $global:HVWorld.Volumes['V'].FileSystemLabel | Should -Be 'Data'
        (Get-DataVolumeState -Cfg (New-HVCfg)).State | Should -Be 'ready'
    }
    It 'volume that already has the chosen letter: Set-Partition is not called' {
        Set-HVStorage 'volume'
        $t = @(Get-HVCands | Where-Object Key -eq 'D:')[0]
        Set-DataTarget -Cfg (New-HVCfg -Extra @{ DriveLetter = 'D' }) -Target $t
        Get-HVCallCount 'Set-Partition' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'free: New-Partition with the letter, then Format-Volume of that partition; no Initialize-Disk' {
        Set-HVStorage 'free'
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk1Free')[0]
        Set-DataTarget -Cfg (New-HVCfg) -Target $t
        Should -Invoke New-Partition -Times 1 -Exactly -ParameterFilter { $DiskNumber -eq 1 -and $DriveLetter -eq 'V' -and $UseMaximumSize }
        Get-HVCallCount 'Format-Volume:Partition' | Should -Be 1
        Get-HVCallCount 'Initialize-Disk' | Should -Be 0
        Get-HVCallCount 'Set-Partition' | Should -Be 0
    }
    It 'free: the world shows V: formatted NTFS with the label of the settings' {
        Set-HVStorage 'free'
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk1Free')[0]
        Set-DataTarget -Cfg (New-HVCfg -Extra @{ VolumeLabel = 'Lab-Data' }) -Target $t
        $v = $global:HVWorld.Volumes['V']
        $v.FileSystem | Should -Be 'NTFS'
        $v.FileSystemLabel | Should -Be 'Lab-Data'
    }
    It 'disk: Initialize-Disk GPT, New-Partition, Format-Volume of the partition, in this order' {
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk1')[0]
        Set-DataTarget -Cfg (New-HVCfg) -Target $t
        Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 1 -and $PartitionStyle -eq 'GPT' }
        $c = @($global:HVCalls)
        [array]::IndexOf($c, 'Initialize-Disk') | Should -BeLessThan ([array]::IndexOf($c, 'New-Partition'))
        [array]::IndexOf($c, 'New-Partition') | Should -BeLessThan ([array]::IndexOf($c, 'Format-Volume'))
        $global:HVWorld.Disks[1].PartitionStyle | Should -Be 'GPT'
    }
    It 'disk that is no longer RAW: it throws and changes nothing' {
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk1')[0]
        $global:HVWorld.Disks[1].PartitionStyle = 'GPT'
        { Set-DataTarget -Cfg (New-HVCfg) -Target $t } | Should -Throw '*no longer empty*'
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Storage: Format-NewPartition' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'two failures then success (3 calls, two sleeps of 5 s)' {
        $global:HVWorld.FormatFails = 2
        Format-NewPartition -Cfg (New-HVCfg) -Partition ([pscustomobject]@{ x = 1 }) -DiskNumber 1
        Get-HVCallCount 'Format-Volume' | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 2
    }
    It 'three failures throw' {
        $global:HVWorld.FormatFails = 9
        { Format-NewPartition -Cfg (New-HVCfg) -Partition ([pscustomobject]@{ x = 1 }) -DiskNumber 1 } | Should -Throw '*failed three times*'
        Get-HVCallCount 'Format-Volume' | Should -Be 3
    }
}

Describe 'Storage: Assert-TargetStillSafe, the check right before the change' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'a change since the plan: <Case> throws and no change call follows' -ForEach @(
        @{ Case = 'UniqueId changed (volume)'; Kind = 'volume'; Match = 'disk numbers changed' }
        @{ Case = 'UniqueId changed (free)'; Kind = 'free'; Match = 'disk numbers changed' }
        @{ Case = 'UniqueId changed (disk)'; Kind = 'disk'; Match = 'disk numbers changed' }
        @{ Case = 'serial number changed (disk)'; Kind = 'disk'; Match = 'disk numbers changed' }
        @{ Case = 'partition Offset changed'; Kind = 'volume'; Match = 'changed since the plan' }
        @{ Case = 'free space gone'; Kind = 'free'; Match = 'free space on disk 1 changed since the plan' }
    ) {
        Set-HVStorage $Kind
        $key = @{ volume = 'D:'; free = 'Disk1Free'; disk = 'Disk1' }[$Kind]
        $t = @(Get-HVCands | Where-Object Key -eq $key)[0]
        switch ($Case) {
            { $_ -like 'UniqueId*' } { $global:HVWorld.Disks[1].UniqueId = 'OTHER' }
            'serial number changed (disk)' { $global:HVWorld.Disks[1].SerialNumber = 'SN-OTHER' }
            'partition Offset changed' { $global:HVWorld.DiskParts[1][0].Offset = [int64]5MB }
            'free space gone' { $global:HVWorld.Disks[1].LargestFreeExtent = [int64]10GB }
        }
        { Assert-TargetStillSafe $t } | Should -Throw "*$Match*"
        { Set-DataTarget -Cfg (New-HVCfg) -Target $t } | Should -Throw
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'free space that is bigger than in the plan also throws (it must be the same size)' {
        Set-HVStorage 'free'
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk1Free')[0]
        $global:HVWorld.Disks[1].LargestFreeExtent = [int64]7TB
        { Assert-TargetStillSafe $t } | Should -Throw '*changed since the plan (6.60 TB, now 7.70 TB)*'
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'passes when nothing changed' {
        Set-HVStorage 'volume'
        { Assert-TargetStillSafe (@(Get-HVCands | Where-Object Key -eq 'D:')[0]) } | Should -Not -Throw
    }
}
