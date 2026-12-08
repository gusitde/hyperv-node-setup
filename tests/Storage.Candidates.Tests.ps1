# The STORAGE list (Get-StorageCandidates): which volumes, free spaces and RAW disks are places for the VMs, and which
# disks and partitions are never listed. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage list: the kinds of place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'an NTFS volume of 100 GB or more is a volume candidate, also on the disk of C:' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' -Size 500GB -Label 'Data' | Out-Null
        $r = @(Get-HVCands | Where-Object Key -eq 'D:')
        $r.Count | Should -Be 1
        $r[0].Kind | Should -Be 'volume'; $r[0].DiskNumber | Should -Be 0; $r[0].PartitionNumber | Should -Be 3
        $r[0].Letter | Should -Be 'D'; $r[0].FileSystem | Should -Be 'NTFS'; $r[0].Label | Should -Be 'Data'
        $r[0].FreeBytes | Should -Be 400GB; $r[0].Offset | Should -Be 1MB; $r[0].DiskUniqueId | Should -Be 'UID-BOOT'
        $r[0].Disk | Should -Match 'with Windows'
    }
    It 'ReFS counts, FAT32 does not' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' -FS 'ReFS' | Out-Null
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 4 -Letter 'E' -FS 'FAT32' | Out-Null
        @(Get-HVCands | ForEach-Object Key) | Should -Contain 'D:'
        @(Get-HVCands | ForEach-Object Key) | Should -Not -Contain 'E:'
    }
    It 'a volume under 100 GB is not listed, one of exactly 100 GB is' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' -Size 99GB | Out-Null
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 4 -Letter 'E' -Size 100GB | Out-Null
        @(Get-HVCands | ForEach-Object Key) | Should -Be @('E:', 'keep E:', 'Disk1')
    }
    It 'never a boot or system partition, never Type System, Reserved, Recovery or Unknown' {
        $W = $global:HVWorld
        Add-HVPart -W $W -Disk 0 -Num 3 -Letter 'D' -Boot $true | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 4 -Letter 'E' -Sys $true | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 5 -Letter 'F' -Type 'System' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 6 -Letter 'G' -Type 'Reserved' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 7 -Letter 'H' -Type 'Recovery' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 8 -Letter 'I' -Type 'Unknown' | Out-Null
        @(Get-HVCands | Where-Object Kind -eq 'volume').Count | Should -Be 0
    }
    It 'never a protected letter: C: and the page file letter' {
        $W = $global:HVWorld
        $W.PageFile = 'D:\pagefile.sys'
        Add-HVPart -W $W -Disk 0 -Num 3 -Letter 'C' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 4 -Letter 'D' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 5 -Letter 'E' | Out-Null
        @(Get-HVCands | Where-Object Kind -eq 'volume' | ForEach-Object Key) | Should -Be @('E:')
        $l = Get-ProtectedLetters
        $l.Contains('C') | Should -BeTrue; $l.Contains('D') | Should -BeTrue; $l.Contains('E') | Should -BeFalse
    }
    It 'a volume without a letter has the key DiskNPartM' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 4 | Out-Null
        $r = @(Get-HVCands | Where-Object Kind -eq 'volume')
        $r[0].Key | Should -Be 'Disk0Part4'; $r[0].Letter | Should -BeExactly ''
    }
    It 'Get-PartLetter: a real letter is upper-cased, [char]0 gives empty' {
        Get-PartLetter ([pscustomobject]@{ DriveLetter = 'd' }) | Should -BeExactly 'D'
        Get-PartLetter ([pscustomobject]@{ DriveLetter = [char]0 }) | Should -BeExactly ''
        Get-PartLetter ([pscustomobject]@{ DriveLetter = '' }) | Should -BeExactly ''
    }
    It 'free space of 100 GB or more on a GPT disk is a free candidate, also on the disk of C:' {
        $W = $global:HVWorld
        $W.Disks[0].LargestFreeExtent = [int64]300GB
        Set-HVStorage 'free'
        $r = @(Get-HVCands | Where-Object Kind -eq 'free')
        ($r | ForEach-Object Key) | Should -Be @('Disk0Free', 'Disk1Free')
        $r[1].SizeBytes | Should -Be 6TB; $r[1].FreeBytes | Should -Be 6TB; $r[1].Offset | Should -Be 0
    }
    It 'free space under 100 GB, or on an MBR disk, is not listed' {
        $W = $global:HVWorld
        $W.Disks[0].LargestFreeExtent = [int64]99GB
        $W.Disks[1].PartitionStyle = 'MBR'; $W.Disks[1].LargestFreeExtent = [int64]6TB
        @(Get-HVCands | Where-Object Kind -eq 'free').Count | Should -Be 0
    }
    It 'a RAW disk of 100 GB or more is a disk candidate, a smaller one or a protected one is not' {
        $r = @(Get-HVCands)
        $r.Count | Should -Be 1
        $r[0].Key | Should -Be 'Disk1'; $r[0].Kind | Should -Be 'disk'; $r[0].SizeBytes | Should -Be 7000000000000
        $global:HVWorld.Disks[1].Size = [int64]50GB
        @(Get-HVCands).Count | Should -Be 0
        $global:HVWorld.Disks = @((New-HVDisk -Number 0 -Boot $true -System $true -Style 'RAW'))
        @(Get-HVCands).Count | Should -Be 0
    }
    It 'a disk that is <Why> gives no candidate' -ForEach @(
        @{ Why = 'USB'; Prop = 'BusType'; Value = 'USB' }
        @{ Why = 'iSCSI'; Prop = 'BusType'; Value = 'iSCSI' }
        @{ Why = 'Fibre Channel'; Prop = 'BusType'; Value = 'Fibre Channel' }
        @{ Why = 'virtual'; Prop = 'BusType'; Value = 'Virtual' }
        @{ Why = 'file backed virtual'; Prop = 'BusType'; Value = 'File Backed Virtual' }
        @{ Why = 'MMC'; Prop = 'BusType'; Value = 'MMC' }
        @{ Why = 'clustered'; Prop = 'IsClustered'; Value = $true }
        @{ Why = 'offline'; Prop = 'IsOffline'; Value = $true }
        @{ Why = 'read-only'; Prop = 'IsReadOnly'; Value = $true }
    ) {
        $d = $global:HVWorld.Disks[1]
        $d.$Prop = $Value
        $d.PartitionStyle = 'GPT'; $d.LargestFreeExtent = [int64]6TB
        $global:HVWorld.DiskParts[1] = @()
        Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Letter 'D' | Out-Null
        @(Get-HVCands).Count | Should -Be 0
    }
    It 'the list is in disk order: volumes of a disk first, then its free space' {
        $W = $global:HVWorld
        $W.Disks[1].PartitionStyle = 'GPT'; $W.DiskParts[1] = @(); $W.Disks[1].LargestFreeExtent = [int64]3TB
        Add-HVPart -W $W -Disk 1 -Num 2 -Letter 'D' | Out-Null
        @(Get-HVCands | ForEach-Object Key) | Should -Be @('D:', 'keep D:', 'Disk1Free')
    }
    It 'Format-StorageLine and Show-Storage show the key, size, what happens and where' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' -Label 'Data' | Out-Null
        $rows = Get-HVCands
        $line = Format-StorageLine ($rows | Where-Object Key -eq 'D:')
        $line | Should -Match '^D:\s+'; $line | Should -Match 'existing volume'; $line | Should -Match "D: 'Data' NTFS"; $line | Should -Match 'disk 0'
        Format-StorageLine ($rows | Where-Object Key -eq 'Disk1') | Should -Match 'RAW disk: ERASED and set up whole'
        Show-Storage $rows
        Should -Invoke Write-Table -Times 1 -Exactly
    }
}
